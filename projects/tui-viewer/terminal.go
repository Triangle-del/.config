package main

import (
	"bufio"
	"fmt"
	"os"
	"strings"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/term"
)

type KeyType int

const (
	KeyRune KeyType = iota
	KeyUp
	KeyDown
	KeyLeft
	KeyRight
	KeyEsc
	KeyEnter
	KeyBackspace
	KeyTab
	KeyShiftUp
	KeyShiftDown
	KeyShiftLeft
	KeyShiftRight
	KeyCtrlP
	KeyCtrlN
)

type KeyEvent struct {
	Type KeyType
	Rune rune
}

func (d *DocumentViewer) getTerminalSize() (int, int) {
	if width, height, err := term.GetSize(int(os.Stdout.Fd())); err == nil && width > 0 && height > 0 {
		return width, height
	}
	if tty, err := os.OpenFile("/dev/tty", os.O_RDONLY, 0); err == nil {
		defer tty.Close()
		if width, height, err := term.GetSize(int(tty.Fd())); err == nil {
			return width, height
		}
	}
	return 80, 24
}

func (d *DocumentViewer) detectTerminalType() string {
	if termProgram := os.Getenv("TERM_PROGRAM"); termProgram != "" {
		switch termProgram {
		case "WezTerm":
			return "wezterm"
		case "iTerm.app":
			return "iterm2"
		case "Apple_Terminal":
			return "apple_terminal"
		}
	}
	if os.Getenv("KITTY_WINDOW_ID") != "" || os.Getenv("KITTY_PID") != "" {
		return "kitty"
	}
	termStr := os.Getenv("TERM")
	switch {
	case strings.Contains(termStr, "kitty"):
		return "kitty"
	case strings.Contains(termStr, "foot"):
		return "foot"
	case strings.Contains(termStr, "alacritty"):
		return "alacritty"
	case strings.Contains(termStr, "wezterm"):
		return "wezterm"
	case strings.Contains(termStr, "xterm"):
		return "xterm"
	case strings.Contains(termStr, "tmux"):
		return "tmux"
	case strings.Contains(termStr, "screen"):
		return "screen"
	}
	return "unknown"
}

func (d *DocumentViewer) getTerminalCellSize() (float64, float64) {
	cols, rows := d.getTerminalSize()
	if cols != d.lastTermCols || rows != d.lastTermRows {
		d.cellWidth = 0
		d.cellHeight = 0
		d.lastTermCols = cols
		d.lastTermRows = rows
	}

	if d.cellWidth > 0 && d.cellHeight > 0 {
		return d.cellWidth, d.cellHeight
	}

	d.cellWidth, d.cellHeight = d.detectCellSize()
	return d.cellWidth, d.cellHeight
}

func (d *DocumentViewer) refreshCellSize() {
	d.cellWidth = 0
	d.cellHeight = 0
	d.lastTermCols = 0
	d.lastTermRows = 0
}

func (d *DocumentViewer) detectCellSize() (float64, float64) {
	if cellSize := os.Getenv("DOCVIEWER_CELL_SIZE"); cellSize != "" {
		var w, h float64
		if _, err := fmt.Sscanf(cellSize, "%fx%f", &w, &h); err == nil && w > 0 && h > 0 {
			return w, h
		}
	}

	if kw, kh := d.getKittyCellSize(); kw > 0 && kh > 0 {
		return kw, kh
	}

	pixelWidth, pixelHeight := d.getTerminalPixelSize()
	charWidth, charHeight := d.getTerminalSize()

	if pixelWidth > 0 && pixelHeight > 0 && charWidth > 0 && charHeight > 0 {
		cellWidth := float64(pixelWidth) / float64(charWidth)
		cellHeight := float64(pixelHeight) / float64(charHeight)
		if cellWidth > 4 && cellHeight > 8 {
			return cellWidth, cellHeight
		}
	}

	termType := d.detectTerminalType()
	switch termType {
	case "kitty":
		return 18.0, 36.0
	case "foot":
		return 15.0, 25.0
	case "alacritty":
		return 14.0, 28.0
	case "wezterm":
		return 18.0, 36.0
	case "iterm2":
		return 16.0, 32.0
	case "xterm":
		return 7.0, 14.0
	default:
		return 15.0, 30.0
	}
}

func (d *DocumentViewer) getTerminalPixelSize() (int, int) {
	ws := struct {
		Row    uint16
		Col    uint16
		Xpixel uint16
		Ypixel uint16
	}{}

	_, _, errno := syscall.Syscall(syscall.SYS_IOCTL,
		uintptr(syscall.Stdout),
		uintptr(syscall.TIOCGWINSZ),
		uintptr(unsafe.Pointer(&ws)))

	if errno == 0 && ws.Xpixel > 0 && ws.Ypixel > 0 {
		return int(ws.Xpixel), int(ws.Ypixel)
	}

	tty, err := os.OpenFile("/dev/tty", os.O_RDONLY, 0)
	if err == nil {
		defer tty.Close()
		_, _, errno := syscall.Syscall(syscall.SYS_IOCTL,
			uintptr(tty.Fd()),
			uintptr(syscall.TIOCGWINSZ),
			uintptr(unsafe.Pointer(&ws)))

		if errno == 0 && ws.Xpixel > 0 && ws.Ypixel > 0 {
			return int(ws.Xpixel), int(ws.Ypixel)
		}
	}

	return 0, 0
}

func (d *DocumentViewer) getKittyCellSize() (float64, float64) {
	if d.detectTerminalType() != "kitty" {
		return 0, 0
	}

	tty, err := os.OpenFile("/dev/tty", os.O_RDWR, 0)
	if err != nil {
		return 0, 0
	}
	defer tty.Close()

	fd := int(tty.Fd())
	oldState, err := term.MakeRaw(fd)
	if err != nil {
		return 0, 0
	}
	defer term.Restore(fd, oldState)

	tty.WriteString("\x1b[16t")
	tty.Sync()

	resultChan := make(chan string, 1)
	go func() {
		buf := make([]byte, 32)
		n, _ := tty.Read(buf)
		if n > 0 {
			resultChan <- string(buf[:n])
		} else {
			resultChan <- ""
		}
	}()

	select {
	case response := <-resultChan:
		if response == "" {
			return 0, 0
		}
		var cellHeight, cellWidth int
		if _, err := fmt.Sscanf(response, "\x1b[6;%d;%dt", &cellHeight, &cellWidth); err == nil {
			if cellWidth > 0 && cellHeight > 0 {
				return float64(cellWidth), float64(cellHeight)
			}
		}
	case <-time.After(100 * time.Millisecond):
	}

	return 0, 0
}

var globalOldState *term.State

func (d *DocumentViewer) setRawMode() (*term.State, error) {
	oldState, err := term.MakeRaw(int(os.Stdin.Fd()))
	if err != nil {
		return nil, err
	}
	d.oldState = oldState
	globalOldState = oldState
	return oldState, nil
}

func RestoreGlobalTerminal() {
	if globalOldState != nil {
		term.Restore(int(os.Stdin.Fd()), globalOldState)
		fmt.Print("\033[?25h") // Show cursor
	}
}

func (d *DocumentViewer) restoreTerminal(old *term.State) {
	if old != nil {
		term.Restore(int(os.Stdin.Fd()), old)
	}
}

func (d *DocumentViewer) readKey(reader *bufio.Reader) KeyEvent {
	r, _, err := reader.ReadRune()
	if err != nil {
		return KeyEvent{}
	}

	if r == 27 {
		if reader.Buffered() == 0 {
			time.Sleep(10 * time.Millisecond)
		}

		if reader.Buffered() > 0 {
			r2, _, _ := reader.ReadRune()
			if r2 == '[' {
				r3, _, _ := reader.ReadRune()
				switch r3 {
				case 'A':
					return KeyEvent{Type: KeyUp}
				case 'B':
					return KeyEvent{Type: KeyDown}
				case 'C':
					return KeyEvent{Type: KeyRight}
				case 'D':
					return KeyEvent{Type: KeyLeft}
				case '1':
					buf := make([]rune, 4)
					for i := 0; i < 4; i++ {
						rr, _, _ := reader.ReadRune()
						buf[i] = rr
					}
					if buf[0] == ';' && buf[1] == '2' {
						switch buf[3] {
						case 'A':
							return KeyEvent{Type: KeyShiftUp}
						case 'B':
							return KeyEvent{Type: KeyShiftDown}
						case 'C':
							return KeyEvent{Type: KeyShiftRight}
						case 'D':
							return KeyEvent{Type: KeyShiftLeft}
						}
					}
				}
			}
			return KeyEvent{Type: KeyEsc}
		}
		return KeyEvent{Type: KeyEsc}
	}

	switch r {
	case 14:
		return KeyEvent{Type: KeyCtrlN}
	case 16:
		return KeyEvent{Type: KeyCtrlP}
	case 13, 10:
		return KeyEvent{Type: KeyEnter}
	case 127, 8:
		return KeyEvent{Type: KeyBackspace}
	case 9:
		return KeyEvent{Type: KeyTab}
	}

	return KeyEvent{Type: KeyRune, Rune: r}
}
