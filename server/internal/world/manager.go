package world

import (
	"context"
	"sync"
	"sync/atomic"
	"time"

	"eterna/server/internal/gamedata"
)

// Runner is one Instance with the goroutine that owns it: every touch of the instance goes through Do, so the
// instance itself needs no locks.
type Runner struct {
	In      *Instance
	cmds    chan func()
	stopped chan struct{}
	start   time.Time
}

func (r *Runner) now() int64 { return time.Since(r.start).Milliseconds() }

// Do runs fn on the instance's goroutine and waits for it. False means the server is shutting down.
func (r *Runner) Do(fn func(in *Instance, now int64)) bool {
	done := make(chan struct{})
	select {
	case r.cmds <- func() { fn(r.In, r.now()); close(done) }:
	case <-r.stopped:
		return false
	}
	select {
	case <-done:
		return true
	case <-r.stopped:
		return false
	}
}

func (r *Runner) run(ctx context.Context, hz int) {
	defer close(r.stopped)
	tick := time.NewTicker(time.Second / time.Duration(hz))
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case fn := <-r.cmds:
			fn()
		case <-tick.C:
			r.In.Tick(r.now())
		}
	}
}

// Manager holds the instances: one per realm and map, made the first time someone goes there.
type Manager struct {
	Data *gamedata.Data
	Hz   int

	ctx     context.Context
	mu      sync.Mutex
	runners map[string]*Runner
	online  map[string]*atomic.Int32
	nextID  atomic.Uint32
}

func NewManager(ctx context.Context, data *gamedata.Data, hz int) *Manager {
	return &Manager{Data: data, Hz: hz, ctx: ctx, runners: map[string]*Runner{}, online: map[string]*atomic.Int32{}}
}

func (m *Manager) NewEntityID() uint32 { return m.nextID.Add(1) }

func (m *Manager) Runner(realm, mapID string) *Runner {
	gm := m.Data.Maps[mapID]
	if gm == nil {
		return nil
	}
	k := realm + "/" + mapID
	m.mu.Lock()
	defer m.mu.Unlock()
	r := m.runners[k]
	if r == nil {
		r = &Runner{In: NewInstance(realm, gm), cmds: make(chan func(), 256), stopped: make(chan struct{}), start: time.Now()}
		m.runners[k] = r
		go r.run(m.ctx, m.Hz)
	}
	return r
}

func (m *Manager) counter(realm string) *atomic.Int32 {
	m.mu.Lock()
	defer m.mu.Unlock()
	c := m.online[realm]
	if c == nil {
		c = &atomic.Int32{}
		m.online[realm] = c
	}
	return c
}

// Online is how many players stand in the realm's world.
func (m *Manager) Online(realm string) int    { return int(m.counter(realm).Load()) }
func (m *Manager) PlayerEntered(realm string) { m.counter(realm).Add(1) }
func (m *Manager) PlayerLeft(realm string)    { m.counter(realm).Add(-1) }

// Snapshots is the position of every player in every instance.
func (m *Manager) Snapshots() []Position {
	m.mu.Lock()
	rs := make([]*Runner, 0, len(m.runners))
	for _, r := range m.runners {
		rs = append(rs, r)
	}
	m.mu.Unlock()
	var out []Position
	for _, r := range rs {
		r.Do(func(in *Instance, _ int64) { out = append(out, in.Snapshot()...) })
	}
	return out
}
