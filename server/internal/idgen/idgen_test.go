package idgen

import (
	"encoding/hex"
	"testing"
)

func TestIdentifierFormat(t *testing.T) {
	seen := make(map[string]bool)
	for range 128 {
		id := New()
		raw, err := hex.DecodeString(id)
		if err != nil || len(raw) != 16 || hex.EncodeToString(raw) != id {
			t.Fatal("expected 16 bytes encoded as lowercase hexadecimal")
		}
		if seen[id] {
			t.Fatal("unexpected duplicate within this sample")
		}
		seen[id] = true
	}
}
