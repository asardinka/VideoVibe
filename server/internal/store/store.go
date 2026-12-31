// Package store keeps chat history and ordered board revisions in SQLite.
package store

import (
	"context"
	"database/sql"
)

// SQLiteStore uses an existing connection pool. Its caller owns the pool.
type SQLiteStore struct {
	db *sql.DB
}

// New prepares a separate database for the history example. The caller
// supplies a SQLite driver and a fresh pool. Use one connection for :memory:.
func New(ctx context.Context, db *sql.DB) (*SQLiteStore, error) {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	for _, statement := range schema {
		if _, err := tx.ExecContext(ctx, statement); err != nil {
			return nil, err
		}
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return &SQLiteStore{db: db}, nil
}
