package ratelimit

import (
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestConcurrentRequestsShareOneBudget(t *testing.T) {
	limiter := NewKeyed(4, 0)
	var granted atomic.Int64
	var pending sync.WaitGroup
	for range 32 {
		pending.Add(1)
		go func() {
			defer pending.Done()
			if limiter.Allow("test") {
				granted.Add(1)
			}
		}()
	}
	pending.Wait()
	if granted.Load() != 4 {
		t.Fatalf("allowed %d requests, want 4", granted.Load())
	}
}

func TestRefillStopsAtCapacity(t *testing.T) {
	bucket := NewBucket(2, 1)
	bucket.tokens = 0
	bucket.last = time.Now().Add(-time.Hour)
	if !bucket.full() || bucket.tokens != 2 {
		t.Fatal("a long idle period should refill exactly to capacity")
	}
}
