package cli

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/spf13/cobra"

	"github.com/eskimetalci/pomelo-cli/internal/awake"
	"github.com/eskimetalci/pomelo-cli/internal/config"
	"github.com/eskimetalci/pomelo-cli/internal/gitdetect"
	"github.com/eskimetalci/pomelo-cli/internal/paths"
	"github.com/eskimetalci/pomelo-cli/internal/reminders"
	"github.com/eskimetalci/pomelo-cli/internal/storage"
	"github.com/eskimetalci/pomelo-cli/internal/timer"
)

var (
	startPreset         string
	startFocus          int
	startShortBreak     int
	startLongBreak      int
	startCycle          int
	startReminder       bool
	startNoAutoAdvance  bool
	startNoLongBreak    bool
	startFree           bool
	startRemindAfter    int
	startKeepAwake      bool
	startRepoOverride   string
	startBranchOverride string
)

func init() {
	cmd := &cobra.Command{
		Use:   "start [task]",
		Short: "Start a focus session in the foreground",
		Long: `Start runs a focus session in the foreground of this terminal, with a
live countdown. It auto-detects the current git repo/branch and, if given
a task label (or --reminder), attributes logged time to both.

Control it from any terminal with: pomelo pause|resume|skip|switch|stop`,
		Args: cobra.MaximumNArgs(1),
		RunE: runStart,
	}
	cmd.Flags().StringVarP(&startPreset, "preset", "p", "", "preset name (default: config default_preset)")
	cmd.Flags().IntVar(&startFocus, "focus", 0, "override focus minutes")
	cmd.Flags().IntVar(&startShortBreak, "short-break", 0, "override short break minutes")
	cmd.Flags().IntVar(&startLongBreak, "long-break", 0, "override long break minutes")
	cmd.Flags().IntVar(&startCycle, "cycle", 0, "override number of focus phases before a long break")
	cmd.Flags().BoolVar(&startReminder, "reminder", false, "pick the task from incomplete macOS Reminders")
	cmd.Flags().BoolVar(&startNoAutoAdvance, "no-auto-advance", false, "wait for `pomelo skip` instead of auto-advancing phases")
	cmd.Flags().BoolVar(&startNoLongBreak, "no-long-break", false, "take a short break after every focus phase")
	cmd.Flags().BoolVar(&startFree, "free", false, "count up with no phases or breaks until stopped (8h at most)")
	cmd.Flags().IntVar(&startRemindAfter, "remind-after", 0, "with --free: notify once after this many minutes of focus (0 for never)")
	cmd.Flags().BoolVar(&startKeepAwake, "keep-awake", false, "stop the Mac and its display from sleeping while the session runs")
	cmd.Flags().StringVar(&startRepoOverride, "repo", "", "override the detected repo name")
	cmd.Flags().StringVar(&startBranchOverride, "branch", "", "override the detected branch name")
	rootCmd.AddCommand(cmd)
}

func runStart(cmd *cobra.Command, args []string) error {
	if err := checkNoExistingSession(); err != nil {
		return err
	}

	cfg, err := config.Load()
	if err != nil {
		return fmt.Errorf("loading config: %w", err)
	}

	if err := checkFreeFlags(cmd); err != nil {
		return err
	}

	var (
		presetName  string
		preset      config.Preset
		tcfg        timer.Config
		remindAfter time.Duration
	)
	if startFree {
		presetName = "free"
		tcfg = timer.FreeConfig()
		minutes := cfg.Free.RemindAfterMinutes
		if cmd.Flags().Changed("remind-after") {
			minutes = startRemindAfter
		}
		remindAfter = time.Duration(minutes) * time.Minute
	} else {
		presetName = startPreset
		if presetName == "" {
			presetName = cfg.DefaultPreset
		}
		preset, err = cfg.Preset(presetName)
		if err != nil {
			return err
		}
		if startFocus > 0 {
			preset.Focus = startFocus
		}
		if startShortBreak > 0 {
			preset.ShortBreak = startShortBreak
		}
		if startLongBreak > 0 {
			preset.LongBreak = startLongBreak
		}
		if startCycle > 0 {
			preset.CycleLength = startCycle
		}

		tcfg = timer.ConfigFromPreset(preset, cfg)
		if startNoAutoAdvance {
			tcfg.AutoStartBreak = false
			tcfg.AutoStartFocus = false
		}
		if startNoLongBreak {
			tcfg.LongBreakEnabled = false
		}
	}

	db, err := openDB()
	if err != nil {
		return fmt.Errorf("opening database: %w", err)
	}
	defer db.Close()

	taskID, taskName, reminderID, err := resolveTask(db, args)
	if err != nil {
		return err
	}

	branchID, repoName, branchName, err := resolveBranch(db)
	if err != nil {
		return err
	}

	sessionUID := uuid.NewString()
	now := time.Now()
	if err := db.CreateSession(storage.NewSessionParams{
		SessionUID:        sessionUID,
		PresetName:        presetName,
		FocusMinutes:      preset.Focus,
		ShortBreakMinutes: preset.ShortBreak,
		LongBreakMinutes:  preset.LongBreak,
		CycleLength:       preset.CycleLength,
		StartedAt:         now,
	}); err != nil {
		return fmt.Errorf("creating session: %w", err)
	}

	if cfg.KeepAwake || startKeepAwake {
		if err := awake.Hold(os.Getpid()); err != nil {
			fmt.Fprintf(os.Stderr, "Can't keep the Mac awake: %v\n", err)
		}
	}

	sess := &runningSession{
		db:               db,
		machine:          timer.NewMachineAtCycle(tcfg, sessionUID, now, startingCycle(db, tcfg)),
		remindAfter:      remindAfter,
		done:             make(chan struct{}),
		cfg:              cfg,
		taskID:           taskID,
		taskName:         taskName,
		reminderID:       reminderID,
		branchID:         branchID,
		repoName:         repoName,
		branchName:       branchName,
		presetName:       presetName,
		segmentStartedAt: now,
	}
	return sess.run()
}

// checkFreeFlags rejects flag combinations that make no sense: a free
// session has no phases, and only a free session has a reminder.
func checkFreeFlags(cmd *cobra.Command) error {
	changed := cmd.Flags().Changed
	if !startFree {
		if changed("remind-after") {
			return errors.New("--remind-after only applies with --free")
		}
		return nil
	}
	for _, name := range []string{"preset", "focus", "short-break", "long-break", "cycle", "no-auto-advance", "no-long-break"} {
		if changed(name) {
			return fmt.Errorf("--%s doesn't apply to a free session, which has no phases", name)
		}
	}
	if startRemindAfter < 0 {
		return errors.New("--remind-after can't be negative")
	}
	return nil
}

// startingCycle works out where in the cycle a new Pomodoro session
// begins, from how many focus phases ran to their end earlier today, so
// the long break still comes after the right number of them. This is how
// the Pomelo app carries the position across stops.
func startingCycle(db *storage.DB, tcfg timer.Config) int {
	if tcfg.IsFree() || tcfg.CycleLength < 1 {
		return 1
	}
	since, _ := rangeSince("today") // "today" is always a valid range
	done, err := db.FocusCompletionsSince(since)
	if err != nil {
		return 1
	}
	return done%tcfg.CycleLength + 1
}

// checkNoExistingSession refuses to start a second concurrent session,
// since v1 supports exactly one control socket/state file per user.
func checkNoExistingSession() error {
	statePath, err := paths.StateFile()
	if err != nil {
		return err
	}
	existing, err := timer.ReadState(statePath)
	if errors.Is(err, timer.ErrNoState) {
		return nil
	}
	if err != nil {
		return err
	}
	if timer.ProcessAlive(existing.PID) {
		return fmt.Errorf("a session is already running (pid %d) — use `pomelo status`, `pomelo pause`, or `pomelo stop`", existing.PID)
	}
	cleanupStaleFiles()
	return nil
}

func resolveTask(db *storage.DB, args []string) (taskID *int64, taskName, reminderID string, err error) {
	switch {
	case startReminder:
		picked, err := pickReminder()
		if err != nil {
			return nil, "", "", err
		}
		taskName, reminderID = picked.Title, picked.ID
	case len(args) == 1:
		taskName = strings.TrimSpace(args[0])
	}

	if taskName == "" {
		return nil, "", "", nil
	}
	id, err := db.GetOrCreateTask(taskName, reminderID)
	if err != nil {
		return nil, "", "", err
	}
	return &id, taskName, reminderID, nil
}

func pickReminder() (reminders.Reminder, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	list, err := reminders.FetchIncomplete(ctx)
	if err != nil {
		return reminders.Reminder{}, err
	}
	if len(list) == 0 {
		return reminders.Reminder{}, errors.New("no incomplete reminders found")
	}

	fmt.Println("Incomplete reminders:")
	for i, r := range list {
		fmt.Printf("  %d) %s  [%s]\n", i+1, r.Title, r.ListName)
	}
	fmt.Print("Pick a number: ")

	line, err := bufio.NewReader(os.Stdin).ReadString('\n')
	if err != nil {
		return reminders.Reminder{}, err
	}
	idx, err := strconv.Atoi(strings.TrimSpace(line))
	if err != nil || idx < 1 || idx > len(list) {
		return reminders.Reminder{}, errors.New("invalid selection")
	}
	return list[idx-1], nil
}

func resolveBranch(db *storage.DB) (branchID *int64, repoName, branchName string, err error) {
	cwd, err := os.Getwd()
	if err != nil {
		return nil, "", "", err
	}

	if startBranchOverride != "" {
		branchName = startBranchOverride
		repoName = startRepoOverride
		if repoName == "" {
			repoName = filepath.Base(cwd)
		}
		repoID, err := db.GetOrCreateRepo(cwd, repoName)
		if err != nil {
			return nil, "", "", err
		}
		id, err := db.GetOrCreateBranch(repoID, branchName)
		if err != nil {
			return nil, "", "", err
		}
		return &id, repoName, branchName, nil
	}

	repo, err := gitdetect.Detect(cwd)
	if err != nil {
		return nil, "", "", err
	}
	if repo == nil {
		return nil, "", "", nil
	}

	repoID, err := db.GetOrCreateRepo(repo.Path, repo.Name)
	if err != nil {
		return nil, "", "", err
	}
	id, err := db.GetOrCreateBranch(repoID, repo.Branch)
	if err != nil {
		return nil, "", "", err
	}
	return &id, repo.Name, repo.Branch, nil
}
