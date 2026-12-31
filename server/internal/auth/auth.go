// Package auth contains the guest identity provider and role lookup.
package auth

import "context"

// Principal describes the acting user.
type Principal struct {
	ID          string
	DisplayName string
	Anonymous   bool
	Roles       []string
}

// HasRole tests for an exact role name.
func (p Principal) HasRole(role string) bool {
	for _, r := range p.Roles {
		if r == role {
			return true
		}
	}
	return false
}

// Provider resolves an identity for its caller.
type Provider interface {
	Resolve(ctx context.Context, displayName, token string) (Principal, error)
}

// Anonymous creates a guest with no roles.
type Anonymous struct{}

// Resolve keeps only the display name. Guest input never grants privileges.
func (Anonymous) Resolve(_ context.Context, displayName, _ string) (Principal, error) {
	return Principal{DisplayName: displayName, Anonymous: true}, nil
}
