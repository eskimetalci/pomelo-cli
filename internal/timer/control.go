package timer

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"time"
)

// Command is a control-plane request sent to the owning `pomelo start`
// process from any other terminal. A Unix domain socket (rather than
// PID + POSIX signals) is used specifically because Switch needs to carry
// an arbitrary task string, which signals can't transport.
type Command struct {
	Cmd  string `json:"cmd"`            // pause|resume|stop|skip|switch|status
	Task string `json:"task,omitempty"` // set for "switch"
}

// Response is the reply to a Command.
type Response struct {
	OK      bool   `json:"ok"`
	Error   string `json:"error,omitempty"`
	Message string `json:"message,omitempty"`
}

// Request pairs a decoded Command with a channel the server's owner uses
// to deliver the Response once it has been handled against the live
// Machine (which is not safe to touch from the accept-loop goroutine).
type Request struct {
	Command Command
	RespCh  chan Response
}

const dialTimeout = 2 * time.Second

// Server listens on a Unix domain socket and forwards decoded commands to
// Requests for the owning process's main loop to handle serially.
type Server struct {
	listener net.Listener
	path     string
	Requests chan Request
}

// Listen starts listening on the control socket at path, removing any
// stale socket file left behind by a crashed previous process.
func Listen(path string) (*Server, error) {
	if err := removeStaleSocket(path); err != nil {
		return nil, err
	}
	l, err := net.Listen("unix", path)
	if err != nil {
		return nil, fmt.Errorf("listening on control socket: %w", err)
	}
	return &Server{
		listener: l,
		path:     path,
		Requests: make(chan Request),
	}, nil
}

func removeStaleSocket(path string) error {
	if _, err := os.Stat(path); err != nil {
		if os.IsNotExist(err) {
			return nil
		}
		return err
	}
	return os.Remove(path)
}

// Serve accepts connections until the listener is closed, decoding one
// Command per connection and forwarding it to Requests. Call this in a
// goroutine; it returns when Close is called.
func (s *Server) Serve() {
	for {
		conn, err := s.listener.Accept()
		if err != nil {
			return // listener closed
		}
		go s.handleConn(conn)
	}
}

func (s *Server) handleConn(conn net.Conn) {
	defer conn.Close()

	var cmd Command
	if err := json.NewDecoder(conn).Decode(&cmd); err != nil {
		_ = json.NewEncoder(conn).Encode(Response{OK: false, Error: "invalid command: " + err.Error()})
		return
	}

	respCh := make(chan Response, 1)
	s.Requests <- Request{Command: cmd, RespCh: respCh}
	resp := <-respCh
	_ = json.NewEncoder(conn).Encode(resp)
}

// Close stops accepting new connections and removes the socket file.
func (s *Server) Close() error {
	err := s.listener.Close()
	os.Remove(s.path)
	return err
}

// SendCommand connects to the control socket at path and sends cmd,
// returning the owning process's Response. Callers should treat "no such
// file" / connection-refused as "no session is running."
func SendCommand(path string, cmd Command) (Response, error) {
	ctx, cancel := context.WithTimeout(context.Background(), dialTimeout)
	defer cancel()

	var d net.Dialer
	conn, err := d.DialContext(ctx, "unix", path)
	if err != nil {
		return Response{}, fmt.Errorf("connecting to running session: %w", err)
	}
	defer conn.Close()

	conn.SetDeadline(time.Now().Add(dialTimeout))

	if err := json.NewEncoder(conn).Encode(cmd); err != nil {
		return Response{}, fmt.Errorf("sending command: %w", err)
	}

	var resp Response
	if err := json.NewDecoder(bufio.NewReader(conn)).Decode(&resp); err != nil {
		return Response{}, fmt.Errorf("reading response: %w", err)
	}
	return resp, nil
}
