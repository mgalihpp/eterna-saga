package login

import (
	"context"
	"strings"
	"testing"
	"time"

	"eterna/server/internal/argon"
	"eterna/server/internal/testdb"
)

func newService(t *testing.T) *Service {
	return New(testdb.Pool(t), argon.Fast)
}

func TestRegisterThenLogin(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	if err := s.Register(ctx, "galih_01", "rahasia123"); err != nil {
		t.Fatal(err)
	}
	sess, err := s.Login(ctx, "galih_01", "rahasia123")
	if err != nil {
		t.Fatal(err)
	}
	if sess.Token == "" || sess.AccountID == 0 {
		t.Fatalf("session = %+v", sess)
	}
	back, err := s.Validate(ctx, sess.Token)
	if err != nil || back.AccountID != sess.AccountID || back.Username != "galih_01" {
		t.Fatalf("validate = %+v, %v", back, err)
	}
}

func TestWrongPasswordIsRefused(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	s.Register(ctx, "galih_01", "rahasia123")
	if _, err := s.Login(ctx, "galih_01", "salah12345"); err != ErrBadCredentials {
		t.Fatalf("wrong password = %v", err)
	}
	if _, err := s.Login(ctx, "orang_lain", "rahasia123"); err != ErrBadCredentials {
		t.Fatalf("unknown account must look the same as a wrong password, got %v", err)
	}
}

func TestPasswordIsStoredAsArgon2idNotPlain(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	s.Register(ctx, "galih_01", "rahasia123")
	var hash string
	if err := s.pool.QueryRow(ctx, `SELECT password_hash FROM accounts WHERE username='galih_01'`).Scan(&hash); err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(hash, "$argon2id$") || strings.Contains(hash, "rahasia123") {
		t.Fatalf("stored hash = %q", hash)
	}
}

func TestRegisterRules(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	for _, id := range []string{"abc", "UPPER_CASE", "ada spasi", "waytoolongaccountid1", "titik.titik"} {
		if err := s.Register(ctx, id, "rahasia123"); err != ErrInvalidID {
			t.Errorf("id %q = %v", id, err)
		}
	}
	for _, pw := range []string{"pendek1", "hurufsajaaaa", "12345678", strings.Repeat("a1", 40)} {
		if err := s.Register(ctx, "galih_01", pw); err != ErrWeakPassword {
			t.Errorf("password %q = %v", pw, err)
		}
	}
	s.Register(ctx, "galih_01", "rahasia123")
	if err := s.Register(ctx, "galih_01", "rahasia123"); err != ErrTakenAccount {
		t.Errorf("duplicate = %v", err)
	}
	if ok, err := s.CheckAccount(ctx, "galih_01"); ok || err != ErrTakenAccount {
		t.Errorf("check taken = %v %v", ok, err)
	}
	if ok, err := s.CheckAccount(ctx, "baru_baru"); !ok || err != nil {
		t.Errorf("check free = %v %v", ok, err)
	}
}

func TestTokenExpiresAndLogoutKillsIt(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	s.Register(ctx, "galih_01", "rahasia123")
	sess, _ := s.Login(ctx, "galih_01", "rahasia123")
	if err := s.Logout(ctx, sess.Token); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Validate(ctx, sess.Token); err != ErrNoSession {
		t.Errorf("after logout = %v", err)
	}
	sess, _ = s.Login(ctx, "galih_01", "rahasia123")
	s.now = func() time.Time { return time.Now().Add(TokenTTL + time.Minute) }
	if _, err := s.Validate(ctx, sess.Token); err != ErrNoSession {
		t.Errorf("expired = %v", err)
	}
	if _, err := s.Validate(ctx, "bukan-token"); err != ErrNoSession {
		t.Errorf("junk token = %v", err)
	}
}

func TestBannedAccountCannotLogin(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	s.Register(ctx, "galih_01", "rahasia123")
	s.pool.Exec(ctx, `UPDATE accounts SET banned_until = now() + interval '1 day' WHERE username='galih_01'`)
	if _, err := s.Login(ctx, "galih_01", "rahasia123"); err != ErrBanned {
		t.Fatalf("banned = %v", err)
	}
}

func TestBruteForceIsRateLimited(t *testing.T) {
	ctx := context.Background()
	s := newService(t)
	s.Register(ctx, "galih_01", "rahasia123")
	for i := 0; i < MaxFailures; i++ {
		s.Login(ctx, "galih_01", "salah12345")
	}
	if _, err := s.Login(ctx, "galih_01", "rahasia123"); err != ErrRateLimited {
		t.Fatalf("even the right password is refused while locked, got %v", err)
	}
	s.now = func() time.Time { return time.Now().Add(FailWindow + time.Second) }
	if _, err := s.Login(ctx, "galih_01", "rahasia123"); err != nil {
		t.Fatalf("after the window = %v", err)
	}
}
