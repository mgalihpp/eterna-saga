// Package config reads the server settings from the environment, after loading server/.env when it exists.
package config

import (
	"bufio"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	DatabaseURL string
	ListenAddr  string
	// RepoRoot is the folder that holds data/ and ui/ (the game's JSON design data).
	RepoRoot      string
	AutosaveEvery time.Duration
	TickHz        int
}

// LoadDotEnv sets variables from a KEY=VALUE file without overriding the real environment. A missing file is fine.
func LoadDotEnv(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		k = strings.TrimSpace(k)
		if _, set := os.LookupEnv(k); !set {
			os.Setenv(k, strings.Trim(strings.TrimSpace(v), `"'`))
		}
	}
}

func Load() Config {
	LoadDotEnv(".env")
	LoadDotEnv("server/.env")
	return Config{
		DatabaseURL:   os.Getenv("DATABASE_URL"),
		ListenAddr:    getenv("LISTEN_ADDR", ":8080"),
		RepoRoot:      getenv("REPO_ROOT", ".."),
		AutosaveEvery: time.Duration(getint("AUTOSAVE_SECONDS", 300)) * time.Second,
		TickHz:        getint("TICK_HZ", 20),
	}
}

func getenv(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func getint(k string, def int) int {
	if n, err := strconv.Atoi(os.Getenv(k)); err == nil && n > 0 {
		return n
	}
	return def
}
