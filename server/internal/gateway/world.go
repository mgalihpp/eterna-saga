package gateway

import (
	"context"
	"time"

	"eterna/server/internal/char"
	"eterna/server/internal/gamedata"
	"eterna/server/internal/pb"
	"eterna/server/internal/world"
)

func (s *Session) handleEnterWorld(id uint32, r *pb.EnterWorldReq) {
	res := &pb.EnterWorldRes{}
	reply := func() {
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		s.release()
	}
	if !s.needServer() || r.ServerId != s.realm || s.inWorld() {
		res.Error = "no_session"
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		return
	}
	ctx, cancel := s.ctx()
	defer cancel()
	c, err := s.g.Char.Get(ctx, s.account.AccountID, s.realm, r.CharId)
	if err != nil {
		res.Error = s.code(err)
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		return
	}
	s.g.mu.Lock()
	if other, ok := s.g.inWorld[s.account.AccountID]; ok && other != s {
		s.g.mu.Unlock()
		res.Error = "already_online"
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		return
	}
	s.g.inWorld[s.account.AccountID] = s
	s.g.mu.Unlock()

	progress, err := s.g.Char.LoadProgress(ctx, c.ID)
	if err != nil {
		s.unregister()
		res.Error = s.code(err)
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		return
	}
	s.mu.Lock()
	s.ready = false // hold the world pushes until the answer has gone out
	s.mu.Unlock()

	mapID, at := c.Map, gamedata.Cell{X: c.X, Y: c.Y}
	if s.g.Data.Maps[mapID] == nil {
		mapID, at = world0(s.g.Data)
	}
	nearby, eid, ok := s.joinMap(&c, mapID, at)
	if !ok {
		s.unregister()
		res.Error = "map_offline"
		s.mu.Lock()
		s.ready = true
		s.mu.Unlock()
		s.reply(id, &pb.Packet{Body: &pb.Packet_EnterWorldRes{EnterWorldRes: res}})
		return
	}
	s.g.World.PlayerEntered(s.realm)
	s.g.Char.Touch(ctx, c.ID)
	cp := c.Proto()
	cp.Map, cp.X, cp.Y = s.mapID, int32(s.pos().X), int32(s.pos().Y)
	res.Character, res.Progress, res.EntityId, res.TickHz, res.Nearby = cp, progress, eid, int32(s.g.World.Hz), nearby
	reply()
}

func world0(d *gamedata.Data) (string, gamedata.Cell) {
	v := d.Maps["valcrest"]
	return v.ID, v.Spawns[0]
}

// pos is where the server has this session's entity (the last position it joined with or moved to).
func (s *Session) pos() gamedata.Cell {
	s.mu.Lock()
	r, id := s.run_, s.entityID
	s.mu.Unlock()
	var p gamedata.Cell
	if r != nil {
		r.Do(func(in *world.Instance, _ int64) {
			if e := in.Entity(id); e != nil {
				p = e.Pos
			}
		})
	}
	return p
}

// release lets the world pushes that waited go out, in order.
func (s *Session) release() {
	s.mu.Lock()
	held := s.held
	s.held, s.ready = nil, true
	s.mu.Unlock()
	for _, p := range held {
		s.write(p)
	}
}

func (s *Session) unregister() {
	s.g.mu.Lock()
	if s.g.inWorld[s.account.AccountID] == s {
		delete(s.g.inWorld, s.account.AccountID)
	}
	s.g.mu.Unlock()
}

// joinMap puts the session's character on a map instance. It keeps the entity id across maps.
func (s *Session) joinMap(c *char.Character, mapID string, at gamedata.Cell) ([]*pb.Entity, uint32, bool) {
	run := s.g.World.Runner(s.realm, mapID)
	if run == nil {
		return nil, 0, false
	}
	s.mu.Lock()
	eid := s.entityID
	if eid == 0 {
		eid = s.g.World.NewEntityID()
	}
	s.mu.Unlock()
	e := &world.Entity{ID: eid, CharID: c.ID, Name: c.Name, Job: c.Job, Gender: c.Gender, HairStyle: c.HairStyle, HairColor: c.HairColor,
		Level: int32(c.BaseLevel), Sender: s}
	var nearby []*pb.Entity
	ok := run.Do(func(in *world.Instance, now int64) {
		nearby = in.Join(e, in.NearestWalkable(at), now)
	})
	if !ok {
		return nil, 0, false
	}
	s.mu.Lock()
	s.char, s.entityID, s.mapID, s.run_ = c, eid, mapID, run
	s.mu.Unlock()
	return nearby, eid, true
}

// leaveWorld takes the character off its map and saves it: progress the client sent, and the position.
func (s *Session) leaveWorld(ctx context.Context, save bool) {
	s.mu.Lock()
	c, run, eid, mapID := s.char, s.run_, s.entityID, s.mapID
	s.char, s.run_, s.entityID, s.mapID = nil, nil, 0, ""
	s.mu.Unlock()
	if c == nil {
		return
	}
	var pos world.Position
	var had bool
	if run != nil {
		run.Do(func(in *world.Instance, _ int64) { pos, had = in.Leave(eid) })
	}
	s.mu.Lock()
	progress := s.progress
	s.progress = nil
	s.held, s.ready = nil, true
	s.mu.Unlock()
	s.unregister()
	s.g.World.PlayerLeft(s.realm)
	if !save {
		return
	}
	sctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	if progress != nil {
		if err := s.g.Char.SaveProgress(sctx, c.ID, progress); err != nil {
			s.g.Log.Error("save progress on leave", "char", c.ID, "err", err)
		}
	}
	if had {
		if err := s.g.Char.SavePosition(sctx, pos); err != nil {
			s.g.Log.Error("save position on leave", "char", c.ID, "err", err)
		}
	}
	_ = mapID
}

func (s *Session) handleMove(r *pb.MoveRequest) {
	s.mu.Lock()
	run, id := s.run_, s.entityID
	s.mu.Unlock()
	if run == nil {
		return
	}
	run.Do(func(in *world.Instance, now int64) {
		if err := in.Move(id, cellOf(r.X, r.Y), now); err != nil {
			var x, y int32
			if e := in.Entity(id); e != nil {
				x, y = int32(e.Pos.X), int32(e.Pos.Y)
			}
			s.write(&pb.Packet{Body: &pb.Packet_MoveReject{MoveReject: &pb.MoveReject{Seq: r.Seq, Reason: err.Error(), X: x, Y: y}}})
		}
	})
}

// handleWarp moves the character through a warp of its map, but only when it really stands at the warp.
func (s *Session) handleWarp(r *pb.WarpRequest) {
	s.mu.Lock()
	run, id, from := s.run_, s.entityID, s.mapID
	s.mu.Unlock()
	if run == nil {
		return
	}
	gm := s.g.Data.Maps[from]
	var warp *gamedata.Warp
	for i := range gm.Warps {
		if gm.Warps[i].ID == r.WarpId {
			warp = &gm.Warps[i]
		}
	}
	if warp == nil || !warp.Enabled || s.g.Data.Maps[warp.To] == nil {
		s.sendHere(run, id, "no_warp")
		return
	}
	near := false
	run.Do(func(in *world.Instance, _ int64) {
		if e := in.Entity(id); e != nil {
			for _, c := range warp.Cells {
				if world.Cheb(e.Pos, c) <= warpReach {
					near = true
				}
			}
		}
	})
	if !near {
		s.sendHere(run, id, "too_far")
		return
	}
	s.transfer(warp.To, warp.ToCell)
}

func (s *Session) handleTeleport(r *pb.TeleportRequest) {
	s.mu.Lock()
	run, id, cur := s.run_, s.entityID, s.mapID
	s.mu.Unlock()
	if run == nil {
		return
	}
	dest := s.g.Data.Maps[r.Map]
	if dest == nil || !dest.Walkable(cellOf(r.X, r.Y)) {
		s.sendHere(run, id, "blocked")
		return
	}
	if r.Map == cur {
		var ok bool
		run.Do(func(in *world.Instance, now int64) { ok = in.Teleport(id, cellOf(r.X, r.Y), now) == nil })
		if !ok {
			s.sendHere(run, id, "too_fast")
			return
		}
		s.write(&pb.Packet{Body: &pb.Packet_MapChange{MapChange: &pb.MapChange{Map: cur, X: r.X, Y: r.Y}}})
		return
	}
	s.transfer(r.Map, cellOf(r.X, r.Y))
}

// sendHere tells the client a request was refused and where it stands.
func (s *Session) sendHere(run *world.Runner, id uint32, reason string) {
	var x, y int32
	run.Do(func(in *world.Instance, _ int64) {
		if e := in.Entity(id); e != nil {
			x, y = int32(e.Pos.X), int32(e.Pos.Y)
		}
	})
	s.write(&pb.Packet{Body: &pb.Packet_MoveReject{MoveReject: &pb.MoveReject{Reason: reason, X: x, Y: y}}})
}

// transfer moves the character to another map: leave, save, join, and a MapChange for the client.
func (s *Session) transfer(toMap string, at gamedata.Cell) {
	s.mu.Lock()
	c := s.char
	s.mu.Unlock()
	if c == nil {
		return
	}
	s.mu.Lock()
	s.ready = false
	s.mu.Unlock()
	s.g.World.PlayerLeft(s.realm)
	s.leaveForTransfer()
	nearby, _, ok := s.joinMap(c, toMap, at)
	if !ok {
		s.mu.Lock()
		s.ready = true
		s.mu.Unlock()
		return
	}
	s.g.World.PlayerEntered(s.realm)
	p := s.pos()
	s.write(&pb.Packet{Body: &pb.Packet_MapChange{MapChange: &pb.MapChange{Map: toMap, X: int32(p.X), Y: int32(p.Y), Nearby: nearby}}})
	s.release()
	ctx, cancel := s.ctx()
	defer cancel()
	s.flushProgress(ctx)
	s.g.Char.SavePosition(ctx, world.Position{CharID: c.ID, Map: toMap, X: p.X, Y: p.Y})
}

// leaveForTransfer takes the entity off the old map without ending the session's time in the world.
func (s *Session) leaveForTransfer() {
	s.mu.Lock()
	run, eid := s.run_, s.entityID
	s.mu.Unlock()
	if run != nil {
		run.Do(func(in *world.Instance, _ int64) { in.Leave(eid) })
	}
}
