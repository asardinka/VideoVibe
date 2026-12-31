// Package ratelimit implements shared and per-key token buckets.
package ratelimit

import (
	"sync"
	"time"
)

// Bucket is a token bucket: up to capacity tokens, refilled at rate tokens/sec.
type Bucket struct {
	mu       sync.Mutex
	tokens   float64
	capacity float64
	rate     float64
	last     time.Time
}

// NewBucket returns a full bucket of the given capacity and refill rate (per sec).
func NewBucket(capacity, ratePerSec float64) *Bucket {
	return &Bucket{tokens: capacity, capacity: capacity, rate: ratePerSec, last: time.Now()}
}

// refill advances the token count to now; caller must hold b.mu.
func (b *Bucket) refill() {
	now := time.Now()
	b.tokens += now.Sub(b.last).Seconds() * b.rate
	if b.tokens > b.capacity {
		b.tokens = b.capacity
	}
	b.last = now
}

// Allow consumes one token, reporting whether it was available.
func (b *Bucket) Allow() bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.refill()
	if b.tokens >= 1 {
		b.tokens--
		return true
	}
	return false
}

// full reports whether the bucket has refilled to capacity (i.e. idle).
func (b *Bucket) full() bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.refill()
	return b.tokens >= b.capacity
}

// Keyed holds one Bucket per key. It prunes idle (refilled) buckets lazily when
// the map grows past maxKeys, without imposing a hard cap on active keys.
type Keyed struct {
	mu       sync.Mutex
	buckets  map[string]*Bucket
	capacity float64
	rate     float64
	maxKeys  int
}

// NewKeyed returns a keyed limiter; each key gets its own bucket.
func NewKeyed(capacity, ratePerSec float64) *Keyed {
	return &Keyed{buckets: make(map[string]*Bucket), capacity: capacity, rate: ratePerSec, maxKeys: 4096}
}

// Allow consumes a token for key.
func (k *Keyed) Allow(key string) bool {
	k.mu.Lock()
	if len(k.buckets) > k.maxKeys {
		for kk, b := range k.buckets {
			if b.full() {
				delete(k.buckets, kk)
			}
		}
	}
	b := k.buckets[key]
	if b == nil {
		b = NewBucket(k.capacity, k.rate)
		k.buckets[key] = b
	}
	k.mu.Unlock()
	return b.Allow()
}
