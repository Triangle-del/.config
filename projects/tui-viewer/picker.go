package main

import (
	"bufio"
	"fmt"
	"os"
	"strings"
	"unicode"

	"golang.org/x/term"
)

type FilePicker struct {
	searcher      *FileSearcher
	query         []rune
	results       []FileResult
	selectedIndex int
	displayOffset int
	termHeight    int
	termWidth     int
	oldState      *term.State
}

func NewFilePicker(searcher *FileSearcher) *FilePicker {
	width, height, _ := term.GetSize(int(os.Stdout.Fd()))
	return &FilePicker{
		searcher:      searcher,
		query:         []rune{},
		selectedIndex: 0,
		displayOffset: 0,
		termHeight:    height,
		termWidth:     width,
	}
}

func (fp *FilePicker) Run() (string, error) {
	oldState, err := term.MakeRaw(int(os.Stdin.Fd()))
	if err != nil {
		return "", err
	}
	fp.oldState = oldState
	defer term.Restore(int(os.Stdin.Fd()), oldState)
	fmt.Print("\033[?25l")
	defer fmt.Print("\033[?25h") // Show cursor on exit
	fp.updateResults()

	reader := bufio.NewReader(os.Stdin)
	// We can't easily use readKey because FilePicker doesn't have DocumentViewer.
	// But we can just implement the same logic here or move readKey to a global helper.
	// Actually, let's just use a simple rune reader here since we only care about basics.

	for {
		fp.render()
		r, _, err := reader.ReadRune()
		if err != nil {
			return "", err
		}

		switch r {
		case 3: // Ctrl+C
			return "", fmt.Errorf("cancelled")
		case 14:
			if fp.selectedIndex < len(fp.results)-1 {
				fp.selectedIndex++
				fp.ensureSelectedVisible()
			}
		case 16:
			if fp.selectedIndex > 0 {
				fp.selectedIndex--
				fp.ensureSelectedVisible()
			}
		case 27: // ESC or arrow keys
			// Check if more data is available
			if reader.Buffered() > 0 {
				r2, _, _ := reader.ReadRune()
				if r2 == '[' {
					r3, _, _ := reader.ReadRune()
					switch r3 {
					case 'A': // Up arrow
						if fp.selectedIndex > 0 {
							fp.selectedIndex--
							fp.ensureSelectedVisible()
						}
					case 'B': // Down arrow
						if fp.selectedIndex < len(fp.results)-1 {
							fp.selectedIndex++
							fp.ensureSelectedVisible()
						}
					}
				}
			} else {
				return "", fmt.Errorf("cancelled")
			}
		case 127, 8: // Backspace/Delete
			if len(fp.query) > 0 {
				fp.query = fp.query[:len(fp.query)-1]
				fp.updateResults()
			}
		case 21: // Ctrl+U: Clear entire query
			if len(fp.query) > 0 {
				fp.query = []rune{}
				fp.updateResults()
			}
		case 23: // Ctrl+W: Delete last word
			if len(fp.query) > 0 {
				fp.query = deleteLastWord(fp.query)
				fp.updateResults()
			}
		case 13, 10: // Enter
			if len(fp.results) > 0 && fp.selectedIndex < len(fp.results) {
				return fp.results[fp.selectedIndex].Path, nil
			}
		case 9: // Tab
			if len(fp.results) > 0 {
				fp.selectedIndex = (fp.selectedIndex + 1) % len(fp.results)
				fp.ensureSelectedVisible()
			}
		default:
			if r >= 32 {
				fp.query = append(fp.query, r)
				fp.updateResults()
			}
		}
	}
}

func (fp *FilePicker) updateResults() {
	fp.results = fp.searcher.Search(string(fp.query))
	fp.selectedIndex = 0
	fp.displayOffset = 0
}

func (fp *FilePicker) ensureSelectedVisible() {
	visibleLines := max(1, fp.termHeight-9)
	if fp.selectedIndex < fp.displayOffset {
		fp.displayOffset = fp.selectedIndex
	} else if fp.selectedIndex >= fp.displayOffset+visibleLines {
		fp.displayOffset = fp.selectedIndex - visibleLines + 1
	}
}

func (fp *FilePicker) render() {
	fmt.Print("\033[2J\033[H")
	fmt.Print("\033[1;36m╔═══════════════════════════════════════════════════════════════╗\033[0m\r\n")
	fmt.Print("\033[1;36m║\033[0m              \033[1;37mPDF/EPUB File Selector\033[0m                     \033[1;36m║\033[0m\r\n")
	fmt.Print("\033[1;36m╚═══════════════════════════════════════════════════════════════╝\033[0m\r\n")
	fmt.Printf("\033[1;32m>\033[0m %s\033[0m\r\n", string(fp.query))
	fmt.Print(strings.Repeat("─", fp.termWidth))
	fmt.Print("\r\n")

	// Account for: header (3) + query (1) + separator (1) + "Found X files" (2) + footer (2)
	// Total overhead: 9 lines
	visibleLines := max(1, fp.termHeight-9)

	if len(fp.results) == 0 {
		fmt.Print("\033[2m  No files found\033[0m\r\n")
		fmt.Print("\r\n")
		fmt.Print("\033[2m  Try a different search query or press Ctrl+C to exit\033[0m\r\n")
	} else {
		fmt.Printf("\033[2m  Found %d file(s)\033[0m\r\n\r\n", len(fp.results))
		endIndex := min(len(fp.results), fp.displayOffset+visibleLines)
		for i := fp.displayOffset; i < endIndex; i++ {
			result := fp.results[i]
			if i == fp.selectedIndex {
				fmt.Print("\033[7m► ") // Reverse video
				fmt.Print(result.HighlightMatches())
				fmt.Print("\033[0m\r\n") // Use CRLF
			} else {
				fmt.Print("  ")
				fmt.Print(result.HighlightMatches())
				fmt.Print("\r\n") // Use CRLF
			}
		}
		if len(fp.results) > visibleLines {
			fmt.Printf("\r\n\033[2m  [%d-%d of %d]\033[0m", fp.displayOffset+1, endIndex, len(fp.results))
		}
	}
	fmt.Print("\r\n\r\n")
	fmt.Print("\033[2m  ↑/↓: Navigate  Enter: Select  Tab: Next  Backspace: Del  C-u: Clear  C-w: Del Word  Esc: Exit\033[0m")
}

func deleteLastWord(query []rune) []rune {
	i := len(query) - 1
	// Skip trailing whitespace
	for i >= 0 && unicode.IsSpace(query[i]) {
		i--
	}
	// Skip word characters (non-space)
	for i >= 0 && !unicode.IsSpace(query[i]) {
		i--
	}
	return query[:i+1]
}
