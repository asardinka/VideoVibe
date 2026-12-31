// Package events is an append-only JSONL logger for usage and error events. The
// file lives next to the binary so it is trivial to copy off the server and
// inspect. All methods are safe on a nil *Logger, so callers can hold an
// optional logger without nil checks.
package events

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"slices"
	"strconv"
	"sync"
	"time"
)

// maxEventsBytes caps the live events file; on overflow it rotates to path+".1"
// (one generation kept), bounding disk use and the dashboard's read cost.
const maxEventsBytes = 16 << 20 // 16 MiB

// Logger appends one JSON object per line to a file.
type Logger struct {
	mu sync.Mutex
	// Readers pin both names across rotation/reset, without blocking appends
	// to the live file. Always acquire mu before generations.
	generations sync.RWMutex
	f           *os.File
	path        string
	size        int64
}

// Open creates or opens the events file for appending.
func Open(path string) (*Logger, error) {
	f, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	if err != nil {
		return nil, err
	}
	var size int64
	if fi, statErr := f.Stat(); statErr == nil {
		size = fi.Size()
	}
	return &Logger{f: f, path: path, size: size}, nil
}

// Log writes one event with an RFC3339 UTC timestamp and the given type and
// fields. Best-effort: write errors are ignored.
func (l *Logger) Log(typ string, fields map[string]any) {
	if l == nil {
		return
	}
	ev := make(map[string]any, len(fields)+2)
	for k, v := range fields {
		ev[k] = v
	}
	ev["ts"] = time.Now().UTC().Format(time.RFC3339)
	ev["type"] = typ
	b, err := json.Marshal(ev)
	if err != nil {
		return
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	n, _ := l.f.Write(append(b, '\n'))
	l.size += int64(n)
	if l.size > maxEventsBytes {
		l.rotate()
	}
}

// rotate moves the current file to path+".1" (replacing the previous generation)
// and starts a fresh one. Caller must hold mu. Best-effort.
func (l *Logger) rotate() {
	l.generations.Lock()
	defer l.generations.Unlock()
	_ = l.f.Close()
	_ = os.Rename(l.path, l.path+".1")
	_ = l.reopen()
}

// Path returns the file path (used by the export endpoint).
func (l *Logger) Path() string {
	if l == nil {
		return ""
	}
	return l.path
}

// Re-read the actual size even if renaming the old file failed.
func (l *Logger) reopen() error {
	next, err := Open(l.path)
	if err == nil {
		l.f, l.size = next.f, next.size
	}
	return err
}

func nonempty(path string) (bool, error) {
	info, err := os.Stat(path)
	if errors.Is(err, os.ErrNotExist) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	if !info.Mode().IsRegular() {
		return false, os.ErrInvalid
	}
	return info.Size() > 0, nil
}

// Keep old archives even on repeated reset in the same clock tick.
func (l *Logger) archiveName() (string, error) {
	base := l.path + ".archive-" + time.Now().UTC().Format("20060102-150405.000000000")
	for i := 0; ; i++ {
		name := base
		if i > 0 {
			name += "-" + strconv.Itoa(i)
		}
		available := true
		for _, path := range []string{name, name + ".1"} {
			if _, err := os.Lstat(path); err == nil {
				available = false
				break
			} else if !errors.Is(err, os.ErrNotExist) {
				return "", err
			}
		}
		if available {
			return name, nil
		}
	}
}

// Reset archives both visible generations. If both have data, the older one
// is archived next to the returned path with suffix ".1".
func (l *Logger) Reset() (string, error) {
	if l == nil {
		return "", nil
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	l.generations.Lock()
	defer l.generations.Unlock()
	live, err := nonempty(l.path)
	if err != nil {
		return "", err
	}
	previous, err := nonempty(l.path + ".1")
	if err != nil || !live && !previous {
		return "", err
	}
	archive, err := l.archiveName()
	if err != nil {
		return "", err
	}
	if previous {
		if !live {
			return archive, os.Rename(l.path+".1", archive)
		}
		if err := os.Rename(l.path+".1", archive+".1"); err != nil {
			return "", err
		}
	}
	_ = l.f.Close()
	if err := os.Rename(l.path, archive); err != nil {
		if previous {
			err = errors.Join(err, os.Rename(archive+".1", l.path+".1"))
		}
		return "", errors.Join(err, l.reopen())
	}
	return archive, l.reopen()
}

// ReadAll parses the rotated previous generation (if present) followed by the
// live file and returns valid JSON events, newest last. limit <= 0 means no
// limit; otherwise only the last `limit` events are returned.
func (l *Logger) ReadAll(limit int) ([]json.RawMessage, error) {
	if l == nil {
		return nil, nil
	}
	l.mu.Lock()
	l.generations.RLock()
	liveSize := l.size
	l.mu.Unlock()
	defer l.generations.RUnlock()

	// Start at the end of the live file, stop after the requested number of
	// valid records. A short query need not even open the older generation.
	capacity := 256
	if limit > 0 {
		capacity = min(limit, 20000, int(liveSize/128)+1)
	}
	out := make([]json.RawMessage, 0, capacity)
	for _, p := range []string{l.path, l.path + ".1"} {
		f, err := os.Open(p)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return nil, err
		}
		size := liveSize
		if p != l.path {
			fi, err := f.Stat()
			if err != nil {
				f.Close()
				return nil, err
			}
			size = fi.Size()
		}
		out, err = readReverse(f, size, out, limit)
		f.Close()
		if err != nil {
			return nil, err
		}
		if limit > 0 && len(out) >= limit {
			break
		}
	}
	slices.Reverse(out)
	return out, nil
}

// Handle arbitrary record sizes without retaining the file or a scanner's
// backing buffer. A line straddling a block is read once by its exact offsets.
func readReverse(f *os.File, size int64, out []json.RawMessage, limit int) ([]json.RawMessage, error) {
	buf := make([]byte, min(size, 64<<10))
	lineEnd := size
	for end := size; end > 0; {
		begin := max(int64(0), end-int64(len(buf)))
		block := buf[:end-begin]
		if _, err := f.ReadAt(block, begin); err != nil {
			return nil, err
		}
		for {
			i := bytes.LastIndexByte(block, '\n')
			if i < 0 && begin > 0 {
				break
			}
			start := begin + int64(i+1)
			if start < lineEnd {
				var line []byte
				if lineEnd <= end {
					line = block[i+1 : lineEnd-begin]
				} else {
					line = make([]byte, lineEnd-start)
					if _, err := f.ReadAt(line, start); err != nil {
						return nil, err
					}
				}
				if json.Valid(line) {
					if lineEnd <= end {
						line = bytes.Clone(line)
					}
					out = append(out, line)
					if limit > 0 && len(out) >= limit {
						return out, nil
					}
				}
			}
			if i < 0 {
				break
			}
			lineEnd = start - 1
			block = block[:i]
		}
		end = begin
	}
	return out, nil
}

// Close closes the file.
func (l *Logger) Close() error {
	if l == nil {
		return nil
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.f.Close()
}
