package store

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"errors"
	"testing"
)

var errOffline = errors.New("test database unavailable")

type unavailable struct{}

func (unavailable) Connect(context.Context) (driver.Conn, error) { return nil, errOffline }
func (unavailable) Driver() driver.Driver                        { return nil }

func TestUnavailableDatabase(t *testing.T) {
	db := sql.OpenDB(unavailable{})
	defer db.Close()
	ctx := context.Background()
	if storage, err := New(ctx, db); storage != nil || !errors.Is(err, errOffline) {
		t.Fatalf("unexpected initialization result: %v", err)
	}
	storage := &SQLiteStore{db: db}
	if _, err := storage.RecentChatMessages(ctx, "room", 10); !errors.Is(err, errOffline) {
		t.Fatalf("history must report a read failure: %v", err)
	}
	if err := storage.SaveBoardSnapshot(ctx, "sheet", 1, "{}"); !errors.Is(err, errOffline) {
		t.Fatalf("snapshot must report a write failure: %v", err)
	}
	if err := storage.AppendBoardOps(ctx, "sheet", 1, nil); err != nil {
		t.Fatalf("an empty batch requires no connection: %v", err)
	}
}
