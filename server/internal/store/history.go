package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
)

type ChatRow struct {
	ID      string
	LobbyID string
	TS      int64
	Data    string
}

type BoardOp struct {
	BoardID string
	Seq     int64
	Data    string
}

type BoardSnapshot struct {
	BoardID string
	Seq     int64
	Data    string
}

var schema = []string{
	`CREATE TABLE IF NOT EXISTS chat_messages (
	id        TEXT PRIMARY KEY,
	lobby_id  TEXT NOT NULL,
	ts        INTEGER NOT NULL,
	data      TEXT NOT NULL
);`,
	`CREATE TABLE IF NOT EXISTS board_ops (
	board_id TEXT NOT NULL,
	seq      INTEGER NOT NULL,
	data     TEXT NOT NULL,
	PRIMARY KEY (board_id, seq)
);`,
	`CREATE TABLE IF NOT EXISTS board_snapshots (
	board_id TEXT PRIMARY KEY,
	seq      INTEGER NOT NULL,
	data     TEXT NOT NULL
);`,
	`CREATE INDEX IF NOT EXISTS idx_chat_lobby ON chat_messages(lobby_id, ts);`,
}

func (s *SQLiteStore) AddChatMessage(ctx context.Context, r *ChatRow) error {
	// INSERT OR REPLACE so a resend with the same id is idempotent.
	_, err := s.db.ExecContext(ctx,
		`INSERT OR REPLACE INTO chat_messages (id, lobby_id, ts, data) VALUES (?, ?, ?, ?)`,
		r.ID, r.LobbyID, r.TS, r.Data)
	if err != nil {
		return fmt.Errorf("add chat message: %w", err)
	}
	return nil
}

func (s *SQLiteStore) UpdateChatMessage(ctx context.Context, id, data string) error {
	_, err := s.db.ExecContext(ctx, `UPDATE chat_messages SET data = ? WHERE id = ?`, data, id)
	return err
}

func (s *SQLiteStore) DeleteChatMessage(ctx context.Context, id string) error {
	_, err := s.db.ExecContext(ctx, `DELETE FROM chat_messages WHERE id = ?`, id)
	return err
}

func (s *SQLiteStore) RecentChatMessages(ctx context.Context, lobbyID string, limit int) ([]ChatRow, error) {
	// Take the newest `limit` rows, then reverse to oldest-first so callers can
	// append them to history in display order.
	rows, err := s.db.QueryContext(ctx,
		`SELECT id, lobby_id, ts, data FROM chat_messages WHERE lobby_id = ? ORDER BY ts DESC, id DESC LIMIT ?`,
		lobbyID, limit)
	if err != nil {
		return nil, fmt.Errorf("recent chat messages: %w", err)
	}
	defer rows.Close()
	var out []ChatRow
	for rows.Next() {
		var r ChatRow
		if err := rows.Scan(&r.ID, &r.LobbyID, &r.TS, &r.Data); err != nil {
			return nil, fmt.Errorf("scan chat message: %w", err)
		}
		out = append(out, r)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i, j := 0, len(out)-1; i < j; i, j = i+1, j-1 {
		out[i], out[j] = out[j], out[i]
	}
	return out, nil
}

func (s *SQLiteStore) DeleteChatByLobby(ctx context.Context, lobbyID string) error {
	_, err := s.db.ExecContext(ctx, `DELETE FROM chat_messages WHERE lobby_id = ?`, lobbyID)
	return err
}

func (s *SQLiteStore) AppendBoardOps(ctx context.Context, boardID string, startSeq int64, ops []string) error {
	if len(ops) == 0 {
		return nil
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("append board ops: %w", err)
	}
	defer func() { _ = tx.Rollback() }()
	stmt, err := tx.PrepareContext(ctx, `INSERT OR REPLACE INTO board_ops (board_id, seq, data) VALUES (?, ?, ?)`)
	if err != nil {
		return fmt.Errorf("append board ops: %w", err)
	}
	defer stmt.Close()
	for i, data := range ops {
		if _, err := stmt.ExecContext(ctx, boardID, startSeq+int64(i), data); err != nil {
			return fmt.Errorf("append board ops: %w", err)
		}
	}
	return tx.Commit()
}

// CountBoardOps counts a board's changes without carrying any of them back.
func (s *SQLiteStore) CountBoardOps(ctx context.Context, boardID string) (int, error) {
	var n int
	err := s.db.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM board_ops WHERE board_id = ?`, boardID).Scan(&n)
	if err != nil {
		return 0, fmt.Errorf("count board ops: %w", err)
	}
	return n, nil
}

func (s *SQLiteStore) BoardOps(ctx context.Context, boardID string, afterSeq int64) ([]BoardOp, error) {
	rows, err := s.db.QueryContext(ctx,
		`SELECT board_id, seq, data FROM board_ops WHERE board_id = ? AND seq > ? ORDER BY seq`, boardID, afterSeq)
	if err != nil {
		return nil, fmt.Errorf("board ops: %w", err)
	}
	defer rows.Close()
	out := []BoardOp{}
	for rows.Next() {
		var op BoardOp
		if err := rows.Scan(&op.BoardID, &op.Seq, &op.Data); err != nil {
			return nil, fmt.Errorf("scan board op: %w", err)
		}
		out = append(out, op)
	}
	return out, rows.Err()
}

// SaveBoardSnapshot replaces the snapshot and drops every op it now covers, in
// one transaction. Separately the two orders are both wrong: dropping first can
// lose the board outright, and writing first can leave a snapshot that the ops
// are replayed on top of, applying the same changes twice.
func (s *SQLiteStore) SaveBoardSnapshot(ctx context.Context, boardID string, seq int64, data string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("save board snapshot: %w", err)
	}
	defer func() { _ = tx.Rollback() }()
	if _, err := tx.ExecContext(ctx,
		`INSERT OR REPLACE INTO board_snapshots (board_id, seq, data) VALUES (?, ?, ?)`, boardID, seq, data); err != nil {
		return fmt.Errorf("save board snapshot: %w", err)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM board_ops WHERE board_id = ? AND seq <= ?`, boardID, seq); err != nil {
		return fmt.Errorf("save board snapshot: %w", err)
	}
	return tx.Commit()
}

func (s *SQLiteStore) GetBoardSnapshot(ctx context.Context, boardID string) (*BoardSnapshot, error) {
	var snap BoardSnapshot
	err := s.db.QueryRowContext(ctx,
		`SELECT board_id, seq, data FROM board_snapshots WHERE board_id = ?`, boardID).
		Scan(&snap.BoardID, &snap.Seq, &snap.Data)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("board snapshot: %w", err)
	}
	return &snap, nil
}
