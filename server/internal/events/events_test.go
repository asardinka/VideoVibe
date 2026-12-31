package events

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"testing"
)

func TestResetArchivesBothGenerationsAndKeepsWriting(t *testing.T) {
	for _, live := range []bool{false, true} {
		dir := t.TempDir()
		p := filepath.Join(dir, "events.jsonl")
		previous := []byte("{\"seq\":1}\n")
		if err := os.WriteFile(p+".1", previous, 0o600); err != nil {
			t.Fatal(err)
		}
		l, err := Open(p)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { l.Close() })
		if live {
			l.Log("current", nil)
		}
		first, err := l.Reset()
		if err != nil {
			t.Fatal(err)
		}
		if got, err := l.ReadAll(0); err != nil || len(got) != 0 {
			t.Errorf("post-reset events %d, err=%v (live=%v)", len(got), err, live)
		}
		l.Log("later", nil)
		second, err := l.Reset()
		if err != nil || first == "" || second == "" || second == first {
			t.Errorf("archive collision or missing archive, err=%v", err)
		}
		var saved []byte
		files, _ := filepath.Glob(p + ".archive-*")
		for _, path := range files {
			b, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			saved = append(saved, b...)
		}
		if !bytes.Contains(saved, previous) || !bytes.Contains(saved, []byte("later")) || live && !bytes.Contains(saved, []byte("current")) {
			t.Errorf("missing archive content: %q", saved)
		}
		l.Log("fresh", nil)
		if items, err := l.ReadAll(0); err != nil || len(items) != 1 || !bytes.Contains(items[0], []byte("fresh")) {
			t.Errorf("append after reset, len=%d err=%v", len(items), err)
		}
	}
}

func TestReadAcrossBlocksAndInvalidFinalRecord(t *testing.T) {
	p := filepath.Join(t.TempDir(), "events.jsonl")
	large := append([]byte("{\"payload\":\""), bytes.Repeat([]byte("x"), 180000)...)
	large = append(large, '"', '}')
	for _, end := range []string{"", "\n", "\r\n", "\ninvalid\n"} {
		rows := [][]byte{[]byte(`{"first":0}`), large, []byte(`{"last":1}`)}
		data := append(bytes.Join(rows, []byte("\n")), end...)
		if err := os.WriteFile(p, data, 0o600); err != nil {
			t.Fatal(err)
		}
		l, err := Open(p)
		if err != nil {
			t.Fatal(err)
		}
		for _, limit := range []int{-1, 0, 1, 2, 3, 4} {
			got, err := l.ReadAll(limit)
			want := rows
			if limit > 0 && limit < len(rows) {
				want = rows[len(rows)-limit:]
			}
			if err != nil || len(got) != len(want) {
				t.Fatalf("limit %d, rows=%d, error %v", limit, len(got), err)
			}
			for i, row := range got {
				if !bytes.Equal(bytes.TrimSpace(row), want[i]) {
					t.Fatalf("invalid record %d, limit %d", i, limit)
				}
			}
		}
		l.Close()
	}
}

func TestReaderKeepsCoherentTailWhileWritingAndRotating(t *testing.T) {
	l, err := Open(filepath.Join(t.TempDir(), "events.jsonl"))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	var wg sync.WaitGroup
	wg.Add(1)
	go func() {
		defer wg.Done()
		for i := 1; i <= 200; i++ {
			l.Log("trace", map[string]any{"seq": i})
			if i%50 == 0 {
				l.mu.Lock()
				l.rotate()
				l.mu.Unlock()
			}
		}
	}()
	defer wg.Wait()
	for range 64 {
		got, err := l.ReadAll(20)
		if err != nil {
			t.Fatal(err)
		}
		last := 0
		for _, row := range got {
			var e struct{ Seq int }
			if err := json.Unmarshal(row, &e); err != nil || last != 0 && e.Seq != last+1 {
				t.Fatalf("invalid tail after %d: %s (%v)", last, row, err)
			}
			last = e.Seq
		}
	}
}

func TestReadAllAcrossRotation(t *testing.T) {
	p := filepath.Join(t.TempDir(), "e.jsonl")
	// Simulate a rotated previous generation (.1) with older events plus a live
	// file with newer events, including one corrupt line that must be skipped.
	oldData := `{"type":"visit","seq":1}` + "\n" +
		`not-valid-json` + "\n" +
		`{"type":"visit","seq":2}` + "\n"
	if err := os.WriteFile(p+".1", []byte(oldData), 0o644); err != nil {
		t.Fatal(err)
	}
	newData := `{"type":"visit","seq":3}` + "\n"
	if err := os.WriteFile(p, []byte(newData), 0o644); err != nil {
		t.Fatal(err)
	}
	l, err := Open(p)
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()

	evs, err := l.ReadAll(0)
	if err != nil {
		t.Fatal(err)
	}
	if len(evs) != 3 {
		t.Fatalf("expected 3 valid events across .1 + live, got %d", len(evs))
	}
	seqs := func(list []json.RawMessage) []int {
		out := make([]int, 0, len(list))
		for _, raw := range list {
			var e struct {
				Seq int `json:"seq"`
			}
			_ = json.Unmarshal(raw, &e)
			out = append(out, e.Seq)
		}
		return out
	}
	got := seqs(evs)
	if got[0] != 1 || got[1] != 2 || got[2] != 3 {
		t.Fatalf("expected oldest-first [1 2 3], got %v", got)
	}

	// With limit=2, must return the 2 newest across rotation boundary ([2 3]).
	tail, err := l.ReadAll(2)
	if err != nil {
		t.Fatal(err)
	}
	gotTail := seqs(tail)
	if len(gotTail) != 2 || gotTail[0] != 2 || gotTail[1] != 3 {
		t.Fatalf("expected newest 2 [2 3], got %v", gotTail)
	}
}

func TestNilLoggerSafe(t *testing.T) {
	var l *Logger
	l.Log("x", nil) // must not panic
	if l.Path() != "" {
		t.Fatal("nil logger path should be empty")
	}
	evs, err := l.ReadAll(0)
	if err != nil || evs != nil {
		t.Fatal("nil logger ReadAll should be (nil, nil)")
	}
	if err := l.Close(); err != nil {
		t.Fatal("nil logger Close should be nil")
	}
}
