// Package testdb gives tests a clean, migrated copy of the schema in the local eterna_saga_test database.
package testdb

import (
	"context"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"eterna/server/internal/config"
	"eterna/server/internal/db"
)

// Pool resets the test database (drops every table, runs the migrations) and returns a pool to it.
// The test is skipped when TEST_DATABASE_URL is not set (see server/.env.example).
func Pool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	config.LoadDotEnv("../../.env")
	url := getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("TEST_DATABASE_URL is not set")
	}
	ctx := context.Background()
	pool, err := db.Open(ctx, url)
	if err != nil {
		t.Fatalf("cannot open the test database: %v", err)
	}
	// Test packages run in parallel and share this database: one at a time holds the lock.
	lock, err := pool.Acquire(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := lock.Exec(ctx, `SELECT pg_advisory_lock(7770001)`); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		lock.Exec(context.Background(), `SELECT pg_advisory_unlock(7770001)`)
		lock.Release()
		pool.Close()
	})
	if _, err := pool.Exec(ctx, `DROP TABLE IF EXISTS items, character_skills, characters, sessions, accounts, schema_migrations CASCADE`); err != nil {
		t.Fatal(err)
	}
	if err := db.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	return pool
}

func getenv(k string) string { return os.Getenv(k) }
