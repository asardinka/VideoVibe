package ratelimit

import "testing"

func TestBucketBurstThenDeny(t *testing.T) {
	b := NewBucket(3, 1) // burst 3, 1/sec refill
	for i := 0; i < 3; i++ {
		if !b.Allow() {
			t.Fatalf("token %d within burst should be allowed", i)
		}
	}
	if b.Allow() {
		t.Fatal("token past the burst should be denied")
	}
}

func TestKeyedIsolatesKeys(t *testing.T) {
	k := NewKeyed(1, 0) // 1 token, no refill
	if !k.Allow("a") {
		t.Fatal("first request for a should pass")
	}
	if k.Allow("a") {
		t.Fatal("second request for a should be limited")
	}
	if !k.Allow("b") {
		t.Fatal("a different key must have its own bucket")
	}
}
