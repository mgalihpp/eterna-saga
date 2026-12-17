// Package login is the login server: accounts, password checks (Argon2id) and session tokens.
// It only talks to the database, so it can become its own process later.
package login

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"regexp"
	"sync"
	"time"
	"unicode"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"eterna/server/internal/argon"
)

// CodeError is an error the client understands: its text is the same code NetClient.ERRORS knows.
type CodeError string

func (e CodeError) Error() string { return string(e) }

const (
	ErrInvalidID      = CodeError("invalid_id")
	ErrWeakPassword   = CodeError("weak_password")
	ErrTakenAccount   = CodeError("taken_account")
	ErrBadCredentials = CodeError("bad_credentials")
	ErrBanned         = CodeError("banned")
	ErrNoSession      = CodeError("no_session")
	ErrRateLimited    = CodeError("rate_limited")
)

var idRule = regexp.MustCompile(`^[a-z0-9_]{4,16}$`)

const (
	PasswordMin = 8
	PasswordMax = 64
	// A name that fails this many times in FailWindow is locked out until the window passes.
	MaxFailures = 8
	FailWindow  = 5 * time.Minute
	TokenTTL    = 24 * time.Hour
)

type Service struct {
	pool   *pgxpool.Pool
	params argon.Params
	now    func() time.Time

	mu    sync.Mutex
	fails map[string][]time.Time
	dummy string // a real hash to check against when the account does not exist, so both cases take the same time
}

func New(pool *pgxpool.Pool, params argon.Params) *Service {
	s := &Service{pool: pool, params: params, now: time.Now, fails: map[string][]time.Time{}}
	s.dummy, _ = argon.Hash("not a real password", params)
	return s
}

type Session struct {
	Token      string
	AccountID  int64
	Username   string
	LastServer string
}

func PasswordProblem(pw string) error {
	if len(pw) < PasswordMin || len(pw) > PasswordMax {
		return ErrWeakPassword
	}
	letter, digit := false, false
	for _, r := range pw {
		letter = letter || unicode.IsLetter(r)
		digit = digit || unicode.IsDigit(r)
	}
	if !letter || !digit {
		return ErrWeakPassword
	}
	return nil
}

func (s *Service) CheckAccount(ctx context.Context, username string) (bool, error) {
	if !idRule.MatchString(username) {
		return false, ErrInvalidID
	}
	var exists bool
	if err := s.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM accounts WHERE username=$1)`, username).Scan(&exists); err != nil {
		return false, err
	}
	if exists {
		return false, ErrTakenAccount
	}
	return true, nil
}

func (s *Service) Register(ctx context.Context, username, password string) error {
	if !idRule.MatchString(username) {
		return ErrInvalidID
	}
	if err := PasswordProblem(password); err != nil {
		return err
	}
	hash, err := argon.Hash(password, s.params)
	if err != nil {
		return err
	}
	_, err = s.pool.Exec(ctx, `INSERT INTO accounts(username, password_hash) VALUES($1,$2)`, username, hash)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" {
		return ErrTakenAccount
	}
	return err
}

func (s *Service) locked(username string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	cut := s.now().Add(-FailWindow)
	keep := s.fails[username][:0]
	for _, t := range s.fails[username] {
		if t.After(cut) {
			keep = append(keep, t)
		}
	}
	s.fails[username] = keep
	return len(keep) >= MaxFailures
}

func (s *Service) fail(username string) {
	s.mu.Lock()
	s.fails[username] = append(s.fails[username], s.now())
	s.mu.Unlock()
}

// Login checks the password and issues a session token (only its SHA-256 is stored).
func (s *Service) Login(ctx context.Context, username, password string) (Session, error) {
	if s.locked(username) {
		return Session{}, ErrRateLimited
	}
	var (
		id     int64
		hash   string
		banned *time.Time
		last   string
	)
	err := s.pool.QueryRow(ctx, `SELECT id, password_hash, banned_until, last_server FROM accounts WHERE username=$1`, username).Scan(&id, &hash, &banned, &last)
	if errors.Is(err, pgx.ErrNoRows) {
		argon.Verify(password, s.dummy)
		s.fail(username)
		return Session{}, ErrBadCredentials
	}
	if err != nil {
		return Session{}, err
	}
	ok, err := argon.Verify(password, hash)
	if err != nil || !ok {
		s.fail(username)
		return Session{}, ErrBadCredentials
	}
	if banned != nil && banned.After(s.now()) {
		return Session{}, ErrBanned
	}
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return Session{}, err
	}
	token := base64.RawURLEncoding.EncodeToString(raw)
	_, err = s.pool.Exec(ctx, `INSERT INTO sessions(token_hash, account_id, expires_at) VALUES($1,$2,$3)`, hashToken(token), id, s.now().Add(TokenTTL))
	if err != nil {
		return Session{}, err
	}
	return Session{Token: token, AccountID: id, Username: username, LastServer: last}, nil
}

func hashToken(t string) []byte {
	h := sha256.Sum256([]byte(t))
	return h[:]
}

// Validate turns a token back into its account; an unknown or expired token is ErrNoSession.
func (s *Service) Validate(ctx context.Context, token string) (Session, error) {
	var (
		sess    Session
		expires time.Time
		banned  *time.Time
	)
	err := s.pool.QueryRow(ctx, `SELECT a.id, a.username, a.last_server, a.banned_until, s.expires_at
		FROM sessions s JOIN accounts a ON a.id = s.account_id WHERE s.token_hash=$1`, hashToken(token)).
		Scan(&sess.AccountID, &sess.Username, &sess.LastServer, &banned, &expires)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && !expires.After(s.now())) {
		return Session{}, ErrNoSession
	}
	if err != nil {
		return Session{}, err
	}
	if banned != nil && banned.After(s.now()) {
		return Session{}, ErrBanned
	}
	sess.Token = token
	return sess, nil
}

func (s *Service) Logout(ctx context.Context, token string) error {
	_, err := s.pool.Exec(ctx, `DELETE FROM sessions WHERE token_hash=$1`, hashToken(token))
	return err
}

func (s *Service) SetLastServer(ctx context.Context, accountID int64, serverID string) error {
	_, err := s.pool.Exec(ctx, `UPDATE accounts SET last_server=$2 WHERE id=$1`, accountID, serverID)
	return err
}
