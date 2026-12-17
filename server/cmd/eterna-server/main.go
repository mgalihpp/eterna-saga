// eterna-server is the Eterna Saga game server: login, char and map modules in one process.
package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"eterna/server/internal/argon"
	"eterna/server/internal/char"
	"eterna/server/internal/config"
	"eterna/server/internal/db"
	"eterna/server/internal/gamedata"
	"eterna/server/internal/gateway"
	"eterna/server/internal/login"
	"eterna/server/internal/world"
)

func main() {
	log := slog.New(slog.NewTextHandler(os.Stdout, nil))
	cfg := config.Load()
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	data, err := gamedata.Load(cfg.RepoRoot)
	if err != nil {
		log.Error("design data", "root", cfg.RepoRoot, "err", err)
		os.Exit(1)
	}
	pool, err := db.Open(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Error("database", "err", err)
		os.Exit(1)
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool); err != nil {
		log.Error("migrate", "err", err)
		os.Exit(1)
	}

	mgr := world.NewManager(ctx, data, cfg.TickHz)
	gw := gateway.New(gateway.Deps{Data: data, Login: login.New(pool, argon.Default), Char: char.New(pool, data), World: mgr, Log: log, AutosaveEvery: cfg.AutosaveEvery})
	go gw.RunAutosave(ctx)

	srv := &http.Server{Addr: cfg.ListenAddr, Handler: gw.Handler(), ReadHeaderTimeout: 10 * time.Second}
	go func() {
		<-ctx.Done()
		sctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
		defer cancel()
		srv.Shutdown(sctx)
	}()
	log.Info("eterna-server up", "addr", cfg.ListenAddr, "tick_hz", cfg.TickHz, "maps", len(data.Maps), "realms", len(data.Realms))
	if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Error("listen", "err", err)
		os.Exit(1)
	}
	// Players still in the world: save them before the process ends.
	gw.Autosave(context.Background())
	log.Info("eterna-server stopped")
}
