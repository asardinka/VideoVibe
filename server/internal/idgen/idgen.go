// Package idgen creates random, URL-safe identifiers for lobbies, sessions and
// connections.
package idgen

import (
	"crypto/rand"
	"encoding/hex"
)

// New returns a random 128-bit id as a 32-char hex string.
func New() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		panic("idgen: entropy failure: " + err.Error())
	}
	return hex.EncodeToString(b[:])
}
