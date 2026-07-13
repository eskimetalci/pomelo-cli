// Package reminders bridges to the macOS Reminders app via JXA
// (osascript -l JavaScript), so a focus session can be started against an
// existing reminder and mark it complete when the session ends.
package reminders

// Reminder is one incomplete reminder fetched from the Reminders app.
type Reminder struct {
	ID       string
	Title    string
	ListName string
}
