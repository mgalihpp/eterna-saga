// Package gateway is the WebSocket front door. Every client holds one connection; a Session walks it through
// login -> server -> character -> world and hands each packet to the login, char or map module.
package gateway

import (
	"context"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"eterna/server/internal/char"
	"eterna/server/internal/gamedata"
	"eterna/server/internal/login"
	"eterna/server/internal/world"
)

type Deps struct {
	Data  *gamedata.Data
	Login *login.Service
	Char  *char.Service
	World *world.Manager
	Log   *slog.Logger
	// AutosaveEvery is the period of the save of everyone in the world (GDD: 5 minutes).
	AutosaveEvery time.Duration
}

type Gateway struct {
	Deps
	upgrader websocket.Upgrader

	mu       sync.Mutex
	sessions map[*Session]struct{}
	inWorld  map[int64]*Session // account id -> its session in the world
}

func New(d Deps) *Gateway {
	if d.Log == nil {
		d.Log = slog.Default()
	}
	return &Gateway{Deps: d, sessions: map[*Session]struct{}{}, inWorld: map[int64]*Session{},
		upgrader: websocket.Upgrader{ReadBufferSize: 4096, WriteBufferSize: 4096, CheckOrigin: func(*http.Request) bool { return true }}}
}

func (g *Gateway) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", g.serveWS)
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) { w.Write([]byte("ok")) })
	return mux
}

func (g *Gateway) serveWS(w http.ResponseWriter, r *http.Request) {
	conn, err := g.upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	s := newSession(g, conn, r.RemoteAddr)
	g.mu.Lock()
	g.sessions[s] = struct{}{}
	g.mu.Unlock()
	s.run()
	g.mu.Lock()
	delete(g.sessions, s)
	g.mu.Unlock()
}

// SessionCount is how many connections are open (tests, health).
func (g *Gateway) SessionCount() int {
	g.mu.Lock()
	defer g.mu.Unlock()
	return len(g.sessions)
}

// Autosave saves every player in the world: pending progress and where they stand. Run it every AutosaveEvery.
func (g *Gateway) Autosave(ctx context.Context) {
	g.mu.Lock()
	list := make([]*Session, 0, len(g.inWorld))
	for _, s := range g.inWorld {
		list = append(list, s)
	}
	g.mu.Unlock()
	for _, s := range list {
		s.flushProgress(ctx)
	}
	if err := g.Char.SavePositions(ctx, g.World.Snapshots()); err != nil {
		g.Log.Error("autosave positions", "err", err)
	}
}

// RunAutosave calls Autosave on a timer until ctx ends.
func (g *Gateway) RunAutosave(ctx context.Context) {
	if g.AutosaveEvery <= 0 {
		return
	}
	t := time.NewTicker(g.AutosaveEvery)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
			g.Autosave(ctx)
		}
	}
}
