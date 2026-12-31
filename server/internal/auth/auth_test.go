package auth

import (
	"context"
	"testing"
)

func TestGuestHasNoPrivileges(t *testing.T) {
	var provider Provider = Anonymous{}
	guest, err := provider.Resolve(context.Background(), "Пример", "owner")
	if err != nil {
		t.Fatal(err)
	}
	if !guest.Anonymous || guest.DisplayName != "Пример" || guest.ID != "" {
		t.Fatal("expected a guest carrying only a display name")
	}
	if len(guest.Roles) != 0 || guest.HasRole("owner") {
		t.Fatal("guest input must never grant roles")
	}
}

func TestRoleNamesMustMatchExactly(t *testing.T) {
	user := Principal{Roles: []string{"reader", "editor"}}
	if !user.HasRole("editor") || user.HasRole("Editor") || user.HasRole("edit") {
		t.Fatal("unexpected role match")
	}
}
