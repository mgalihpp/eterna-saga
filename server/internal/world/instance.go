// Package world is the map server: one Instance per map and realm. It owns every entity on the map, moves them on
// a fixed tick, and tells each player only about the entities near them (area of interest).
package world

import (
	"errors"
	"sort"

	"eterna/server/internal/gamedata"
	"eterna/server/internal/pb"
)

const (
	// Interest radius in tiles, and how far an entity may drift before the viewer forgets it (hysteresis, so someone
	// standing on the edge does not flicker in and out).
	AppearRadius = 15
	VanishRadius = 16
	// The AOI grid: 16x16 tiles a cell, so the 3x3 cells around a viewer always hold everything within 16 tiles.
	CellSize = 16
	// Move requests a player may send: a bucket of 8, refilled 8 a second.
	moveBurst        = 8
	moveRefillPerSec = 8
)

var (
	ErrNoEntity = errors.New("no_entity")
	ErrBlocked  = errors.New("blocked")
	ErrNoPath   = errors.New("no_path")
	ErrTooFast  = errors.New("too_fast")
)

// Sender is how the instance reaches a player's connection. Send must not block.
type Sender interface{ Send(*pb.Packet) }

type Entity struct {
	ID        uint32
	CharID    int64
	Name      string
	Job       string
	Gender    string
	HairStyle string
	HairColor string
	Level     int32
	Pos       gamedata.Cell
	Sender    Sender // nil for something that is not a player

	path      []gamedata.Cell
	busyUntil int64 // ms; the current step ends here
	stopping  bool  // the last step is under way; an EntityStop follows when it ends
	known     map[uint32]struct{}
	cellKey   int
	tokens    float64
	tokensAt  int64
}

func (e *Entity) proto(withPath bool) *pb.Entity {
	pe := &pb.Entity{Id: e.ID, Name: e.Name, JobId: e.Job, Gender: e.Gender, HairStyle: e.HairStyle, HairColor: e.HairColor,
		BaseLevel: e.Level, X: int32(e.Pos.X), Y: int32(e.Pos.Y)}
	if withPath {
		pe.Path = cellsToProto(e.path)
	}
	return pe
}

func cellsToProto(cs []gamedata.Cell) []*pb.Cell {
	out := make([]*pb.Cell, len(cs))
	for i, c := range cs {
		out[i] = &pb.Cell{X: int32(c.X), Y: int32(c.Y)}
	}
	return out
}

// Position is what the persistence layer stores about a character on this map.
type Position struct {
	CharID int64
	Map    string
	X, Y   int
}

type Instance struct {
	Map    *gamedata.Map
	Realm  string
	ents   map[uint32]*Entity
	cells  map[int]map[uint32]*Entity
	gw, gh int
}

func NewInstance(realm string, m *gamedata.Map) *Instance {
	return &Instance{Map: m, Realm: realm, ents: map[uint32]*Entity{}, cells: map[int]map[uint32]*Entity{},
		gw: (m.W + CellSize - 1) / CellSize, gh: (m.H + CellSize - 1) / CellSize}
}

func (in *Instance) key(c gamedata.Cell) int { return (c.Y/CellSize)*in.gw + c.X/CellSize }

func (in *Instance) PlayerCount() int {
	n := 0
	for _, e := range in.ents {
		if e.Sender != nil {
			n++
		}
	}
	return n
}

func (in *Instance) Entity(id uint32) *Entity { return in.ents[id] }

func (in *Instance) place(e *Entity) {
	e.cellKey = in.key(e.Pos)
	set := in.cells[e.cellKey]
	if set == nil {
		set = map[uint32]*Entity{}
		in.cells[e.cellKey] = set
	}
	set[e.ID] = e
}

func (in *Instance) unplace(e *Entity) {
	delete(in.cells[e.cellKey], e.ID)
}

// Join puts e on the map at `at` (or the nearest spawn when `at` is a wall) and returns the entities it can see.
func (in *Instance) Join(e *Entity, at gamedata.Cell, now int64) []*pb.Entity {
	if !in.Map.Walkable(at) {
		at = in.Map.Spawns[0]
	}
	e.Pos = at
	e.path, e.stopping, e.busyUntil = nil, false, now
	e.known = map[uint32]struct{}{}
	e.tokens, e.tokensAt = moveBurst, now
	in.ents[e.ID] = e
	in.place(e)
	var seen []*pb.Entity
	for _, o := range in.visible(e, AppearRadius) {
		e.known[o.ID] = struct{}{}
		seen = append(seen, o.proto(true))
	}
	in.refreshOthers(e)
	return seen
}

// Leave takes an entity off the map and tells everyone who could see it.
func (in *Instance) Leave(id uint32) (Position, bool) {
	e := in.ents[id]
	if e == nil {
		return Position{}, false
	}
	delete(in.ents, id)
	in.unplace(e)
	for _, o := range in.ents {
		if _, ok := o.known[id]; ok {
			delete(o.known, id)
			o.send(&pb.Packet{Body: &pb.Packet_EntityVanish{EntityVanish: &pb.EntityVanish{Id: id}}})
		}
	}
	return Position{CharID: e.CharID, Map: in.Map.ID, X: e.Pos.X, Y: e.Pos.Y}, true
}

func (e *Entity) send(p *pb.Packet) {
	if e.Sender != nil {
		e.Sender.Send(p)
	}
}

// Move is the client's intent: walk to (x, y). The server finds the path, so a wall can never be crossed, and the
// walk always runs at the character's own speed because only Tick advances it.
func (in *Instance) Move(id uint32, target gamedata.Cell, now int64) error {
	e := in.ents[id]
	if e == nil {
		return ErrNoEntity
	}
	e.refill(now)
	if e.tokens < 1 {
		return ErrTooFast
	}
	e.tokens--
	if !in.Map.Walkable(target) {
		return ErrBlocked
	}
	path := FindPath(in.Map, e.Pos, target)
	if path == nil {
		return ErrNoPath
	}
	if len(path) == 0 { // already there: just stop, once the step in progress ends
		e.path = nil
		if now < e.busyUntil {
			e.stopping = true
		}
		return nil
	}
	e.path = path
	e.stopping = false
	if e.busyUntil < now {
		e.busyUntil = now
	}
	in.broadcastMove(e)
	return nil
}

func (e *Entity) refill(now int64) {
	e.tokens += float64(now-e.tokensAt) / 1000 * moveRefillPerSec
	if e.tokens > moveBurst {
		e.tokens = moveBurst
	}
	e.tokensAt = now
}

func (in *Instance) broadcastMove(e *Entity) {
	start := e.busyUntil
	pkt := &pb.Packet{Body: &pb.Packet_EntityMove{EntityMove: &pb.EntityMove{
		Id: e.ID, X: int32(e.Pos.X), Y: int32(e.Pos.Y), Path: cellsToProto(e.path), ServerMs: uint32(start)}}}
	in.notifyKnowers(e, pkt)
}

// notifyKnowers sends to the entity itself and to every player who currently knows it.
func (in *Instance) notifyKnowers(e *Entity, pkt *pb.Packet) {
	e.send(pkt)
	for _, o := range in.ents {
		if o == e || o.Sender == nil {
			continue
		}
		if _, ok := o.known[e.ID]; ok {
			o.Sender.Send(pkt)
		}
	}
}

// Teleport puts the entity on `to` at once (respawn, a gate jump) and stops its walk. Everyone who sees it is told.
func (in *Instance) Teleport(id uint32, to gamedata.Cell, now int64) error {
	e := in.ents[id]
	if e == nil {
		return ErrNoEntity
	}
	e.refill(now)
	if e.tokens < 1 {
		return ErrTooFast
	}
	e.tokens--
	if !in.Map.Walkable(to) {
		return ErrBlocked
	}
	in.unplace(e)
	e.Pos, e.path, e.stopping, e.busyUntil = to, nil, false, now
	in.place(e)
	in.refreshAll()
	in.notifyKnowers(e, &pb.Packet{Body: &pb.Packet_EntityStop{EntityStop: &pb.EntityStop{Id: e.ID, X: int32(to.X), Y: int32(to.Y)}}})
	return nil
}

// Tick advances every walking entity by the time that has passed, then refreshes who sees whom.
func (in *Instance) Tick(now int64) {
	moved := false
	var stopped []*Entity
	for _, e := range in.ents {
		for len(e.path) > 0 && e.busyUntil <= now {
			next := e.path[0]
			e.path = e.path[1:]
			e.busyUntil += StepDurationMs(e.Pos, next)
			e.Pos = next
			moved = true
			if k := in.key(e.Pos); k != e.cellKey {
				in.unplace(e)
				in.place(e)
			}
			if len(e.path) == 0 {
				e.stopping = true
			}
		}
		if e.stopping && len(e.path) == 0 && e.busyUntil <= now {
			e.stopping = false
			stopped = append(stopped, e)
		}
	}
	if moved {
		in.refreshAll()
	}
	sort.Slice(stopped, func(i, j int) bool { return stopped[i].ID < stopped[j].ID })
	for _, e := range stopped {
		in.notifyKnowers(e, &pb.Packet{Body: &pb.Packet_EntityStop{EntityStop: &pb.EntityStop{Id: e.ID, X: int32(e.Pos.X), Y: int32(e.Pos.Y)}}})
	}
}

// visible lists the entities within `radius` tiles of e (square, like the client's range checks), found through the
// 3x3 AOI cells around it.
func (in *Instance) visible(e *Entity, radius int) []*Entity {
	cx, cy := e.Pos.X/CellSize, e.Pos.Y/CellSize
	var out []*Entity
	for gy := cy - 1; gy <= cy+1; gy++ {
		for gx := cx - 1; gx <= cx+1; gx++ {
			if gx < 0 || gy < 0 || gx >= in.gw || gy >= in.gh {
				continue
			}
			for _, o := range in.cells[gy*in.gw+gx] {
				if o != e && Cheb(o.Pos, e.Pos) <= radius {
					out = append(out, o)
				}
			}
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out
}

func Cheb(a, b gamedata.Cell) int {
	dx, dy := absInt(a.X-b.X), absInt(a.Y-b.Y)
	if dx > dy {
		return dx
	}
	return dy
}

func (in *Instance) refreshAll() {
	for _, e := range in.ents {
		in.refresh(e)
	}
}

// refreshOthers updates the viewers around e (after it joined).
func (in *Instance) refreshOthers(e *Entity) {
	for _, o := range in.visible(e, VanishRadius) {
		in.refresh(o)
	}
}

// refresh compares what a player sees now with what it was told: appear for the new, vanish for the gone.
func (in *Instance) refresh(v *Entity) {
	if v.Sender == nil {
		return
	}
	near := map[uint32]*Entity{}
	for _, o := range in.visible(v, VanishRadius) {
		near[o.ID] = o
	}
	for id, o := range near {
		if _, ok := v.known[id]; ok {
			continue
		}
		if Cheb(o.Pos, v.Pos) <= AppearRadius {
			v.known[id] = struct{}{}
			v.Sender.Send(&pb.Packet{Body: &pb.Packet_EntityAppear{EntityAppear: &pb.EntityAppear{Entity: o.proto(true)}}})
		}
	}
	for id := range v.known {
		if _, ok := near[id]; !ok {
			delete(v.known, id)
			v.Sender.Send(&pb.Packet{Body: &pb.Packet_EntityVanish{EntityVanish: &pb.EntityVanish{Id: id}}})
		}
	}
}

// Knows reports whether viewer has been told about other (tests).
func (in *Instance) Knows(viewer, other uint32) bool {
	v := in.ents[viewer]
	if v == nil {
		return false
	}
	_, ok := v.known[other]
	return ok
}

// Snapshot is the position of every player, for the periodic save.
func (in *Instance) Snapshot() []Position {
	var out []Position
	for _, e := range in.ents {
		if e.Sender != nil && e.CharID != 0 {
			out = append(out, Position{CharID: e.CharID, Map: in.Map.ID, X: e.Pos.X, Y: e.Pos.Y})
		}
	}
	return out
}

// NearestWalkable finds the closest walkable cell to c (for a save point or arrival cell that turned out blocked).
func (in *Instance) NearestWalkable(c gamedata.Cell) gamedata.Cell {
	if in.Map.Walkable(c) {
		return c
	}
	for r := 1; r < 12; r++ {
		for dy := -r; dy <= r; dy++ {
			for dx := -r; dx <= r; dx++ {
				n := gamedata.Cell{X: c.X + dx, Y: c.Y + dy}
				if in.Map.Walkable(n) {
					return n
				}
			}
		}
	}
	return in.Map.Spawns[0]
}
