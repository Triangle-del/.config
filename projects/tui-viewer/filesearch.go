package main

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"

	"github.com/sahilm/fuzzy"
)

type FileResult struct {
	Path           string
	RelativePath   string
	Score          int
	MatchedIndexes []int
}

type FileSearcher struct {
	files        []string
	displayPaths []string
	homeDir      string
}

func NewFileSearcher() *FileSearcher {
	home, _ := os.UserHomeDir()
	return &FileSearcher{
		files:   []string{},
		homeDir: home,
	}
}

func (fs *FileSearcher) ScanDirectories() error {
	// Root directories to search (avoid redundant walks)
	searchDirs := []string{
		fs.homeDir,
		"/usr/share/doc",
	}

	fmt.Println("Scanning for PDF and EPUB files...")
	fmt.Println("This may take a moment on first run...")

	// Use a map to track unique files and avoid duplicates
	uniqueFiles := make(map[string]bool)
	files := make([]string, 0)
	var mu sync.Mutex
	var wg sync.WaitGroup

	for _, dir := range searchDirs {
		if _, err := os.Stat(dir); os.IsNotExist(err) {
			continue
		}

		wg.Add(1)
		go func(dir string) {
			defer wg.Done()

			filepath.WalkDir(dir, func(path string, entry os.DirEntry, err error) error {
				if err != nil {
					return nil // Skip errors
				}

				// Skip hidden files and directories
				if strings.HasPrefix(filepath.Base(path), ".") {
					if entry.IsDir() {
						return filepath.SkipDir
					}
					return nil
				}

				// Skip common large directories or system folders that aren't useful
				if entry.IsDir() {
					name := entry.Name()
					if name == "node_modules" || name == "vendor" || name == "Library" ||
						name == ".git" || name == "go" || name == "cache" || name == ".cache" ||
						name == "site-packages" || name == "venv" || name == ".venv" {
						return filepath.SkipDir
					}

					// Skip library documentation subdirectories in /usr/share/doc
					if strings.HasPrefix(path, "/usr/share/doc") {
						if name == "html" || name == "api" || name == "man" || name == "help" {
							return filepath.SkipDir
						}
					}
				}

				// Only collect supported files
				if !entry.IsDir() {
					ext := strings.ToLower(filepath.Ext(path))
					isSupported := ext == ".pdf" || ext == ".epub" || ext == ".docx" || ext == ".html" || ext == ".htm"
					if !isSupported {
						return nil
					}

					// Special rule for system docs: only keep PDFs and EPUBs, skip noisy HTML
					if strings.HasPrefix(path, "/usr/share/doc") {
						if ext == ".html" || ext == ".htm" {
							return nil
						}
					}

					mu.Lock()
					if !uniqueFiles[path] {
						uniqueFiles[path] = true
						files = append(files, path)
					}
					mu.Unlock()
				}

				return nil
			})
		}(dir)
	}
	wg.Wait()

	// Convert map to slice and precompute display paths for performance
	fs.files = files
	fs.displayPaths = make([]string, 0, len(files))
	for _, file := range files {
		fs.displayPaths = append(fs.displayPaths, fs.getDisplayPath(file))
	}

	fmt.Printf("Found %d files\n\n", len(fs.files))
	return nil
}

// ScanDirectory scans a single directory for PDF/EPUB/DOCX files
func (fs *FileSearcher) ScanDirectory(dir string) error {
	absDir, err := filepath.Abs(dir)
	if err != nil {
		return err
	}

	var files []string

	err = filepath.WalkDir(absDir, func(path string, entry os.DirEntry, err error) error {
		if err != nil {
			return nil // Skip errors
		}

		// Skip hidden files and directories
		if strings.HasPrefix(filepath.Base(path), ".") {
			if entry.IsDir() {
				return filepath.SkipDir
			}
			return nil
		}

		ext := strings.ToLower(filepath.Ext(path))
		if ext == ".pdf" || ext == ".epub" || ext == ".docx" || ext == ".html" || ext == ".htm" {
			files = append(files, path)
		}

		return nil
	})
	if err != nil {
		return err
	}

	fs.files = files
	fs.displayPaths = make([]string, len(files))
	for i, file := range files {
		fs.displayPaths[i] = fs.getDisplayPath(file)
	}
	return nil
}

func (fs *FileSearcher) Search(query string) []FileResult {
	if query == "" {
		results := make([]FileResult, 0, len(fs.files))
		for i, file := range fs.files {
			results = append(results, FileResult{
				Path:         file,
				RelativePath: fs.displayPaths[i],
				Score:        0,
			})
		}
		return results
	}

	matches := fuzzy.Find(query, fs.displayPaths)

	results := make([]FileResult, 0, len(matches))
	for _, match := range matches {
		if match.Index < len(fs.files) {
			path := fs.files[match.Index]
			score := match.Score

			// Prioritization Logic:
			// 1. Home directory files are much more relevant
			if strings.HasPrefix(fs.displayPaths[match.Index], "~") {
				score -= 100
			}

			// 2. Exact filenames (without path) matching the query get a huge boost
			filename := strings.ToLower(filepath.Base(path))
			if strings.Contains(filename, strings.ToLower(query)) {
				score -= 50
			}

			// 3. Prefer PDFs and EPUBs over HTML
			ext := strings.ToLower(filepath.Ext(path))
			if ext == ".pdf" || ext == ".epub" {
				score -= 20
			}

			results = append(results, FileResult{
				Path:           path,
				RelativePath:   fs.displayPaths[match.Index],
				Score:          score,
				MatchedIndexes: match.MatchedIndexes,
			})
		}
	}

	sort.Slice(results, func(i, j int) bool {
		return results[i].Score < results[j].Score
	})

	return results
}

func (fs *FileSearcher) getDisplayPath(path string) string {
	if fs.homeDir != "" && strings.HasPrefix(path, fs.homeDir) {
		return "~" + strings.TrimPrefix(path, fs.homeDir)
	}

	return path
}

func (fs *FileSearcher) GetAllFiles() []FileResult {
	results := make([]FileResult, 0, len(fs.files))
	for i, file := range fs.files {
		results = append(results, FileResult{
			Path:         file,
			RelativePath: fs.displayPaths[i],
		})
	}
	return results
}

func (fr *FileResult) HighlightMatches() string {
	if len(fr.MatchedIndexes) == 0 {
		return fr.RelativePath
	}

	var result strings.Builder
	matchSet := make(map[int]bool)
	for _, idx := range fr.MatchedIndexes {
		matchSet[idx] = true
	}

	for i, char := range fr.RelativePath {
		if matchSet[i] {
			result.WriteString("\033[1;33m")
			result.WriteRune(char)
			result.WriteString("\033[0m")
		} else {
			result.WriteRune(char)
		}
	}

	return result.String()
}
