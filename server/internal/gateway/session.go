package gateway

import (
	"context"
	"errors"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"google.golang.org/protobuf/proto"

	"eterna/server/internal/char"
	"eterna/server/internal/gamedata"
	"eterna/server/internal/login"
	"eterna/server/internal/pb"
	"eterna/server/internal/world"
)

const (
	maxPacket    = 512 * 1024
	outQueue     = 512
	readTimeout  = 60 * time.Second
	writeTimeout = 10 * time.Second
	packetBurst  = 80
	packetPerSec = 40
	maxAuthFails = 20
	warpReach    = 3
)

type Session struct {
	g    *Gateway
	conn *websocket.Conn
	addr string
	out  chan []byte
	done chan struct{}
	once sync.Once

	// Only the session's own read goroutine touches these.
	account  login.Session
	authed   bool
	realm    string
	tokens   float64
	tokensAt time.Time
	authFail int

	// Shared with the instance goroutine (Send) and the autosave.
	mu       sync.Mutex
	ready    bool // false while a world entry is under way: world pushes wait in held
	held     []*pb.Packet
	char     *char.Character
	entityID uint32
	mapID    string
	progress *pb.Progress // sanitized, not saved yet
	run_     *world.Runner
}

func newSession(g *Gateway, c *websocket.Conn, addr string) *Session {
	return &Session{g: g, conn: c, addr: addr, out: make(chan []byte, outQueue), done: make(chan struct{}), tokens: packetBurst, tokensAt: time.Now(), ready: true}
}

func (s *Session) close() { s.once.Do(func() { close(s.done); s.conn.Close() }) }

// Send queues a packet for the writer. It never blocks: a client too slow to keep up is dropped.
func (s *Session) Send(p *pb.Packet) {
	s.mu.Lock()
	if !s.ready && p.Id == 0 {
		s.held = append(s.held, p)
		s.mu.Unlock()
		return
	}
	s.mu.Unlock()
	s.write(p)
}

func (s *Session) write(p *pb.Packet) {
	b, err := proto.Marshal(p)
	if err != nil {
		return
	}
	select {
	case s.out <- b:
	case <-s.done:
	default:
		s.g.Log.Warn("client too slow, dropping", "addr", s.addr)
		s.close()
	}
}

func (s *Session) reply(id uint32, body *pb.Packet) {
	body.Id = id
	s.write(body)
}

func (s *Session) writer() {
	for {
		select {
		case b := <-s.out:
			s.conn.SetWriteDeadline(time.Now().Add(writeTimeout))
			if err := s.conn.WriteMessage(websocket.BinaryMessage, b); err != nil {
				s.close()
				return
			}
		case <-s.done:
			return
		}
	}
}

func (s *Session) run() {
	s.conn.SetReadLimit(maxPacket)
	go s.writer()
	defer func() {
		s.close()
		s.leaveWorld(context.Background(), true)
	}()
	for {
		s.conn.SetReadDeadline(time.Now().Add(readTimeout))
		kind, data, err := s.conn.ReadMessage()
		if err != nil {
			return
		}
		if kind != websocket.BinaryMessage {
			continue
		}
		if !s.allow() {
			s.write(&pb.Packet{Body: &pb.Packet_Kick{Kick: &pb.Kick{Reason: "rate_limited"}}})
			time.Sleep(100 * time.Millisecond)
			return
		}
		var p pb.Packet
		if err := proto.Unmarshal(data, &p); err != nil {
			return
		}
		if !s.dispatch(&p) {
			return
		}
	}
}

// allow is the packet rate limit per connection: a flood ends the connection.
func (s *Session) allow() bool {
	now := time.Now()
	s.tokens += now.Sub(s.tokensAt).Seconds() * packetPerSec
	if s.tokens > packetBurst {
		s.tokens = packetBurst
	}
	s.tokensAt = now
	if s.tokens < 1 {
		return false
	}
	s.tokens--
	return true
}

func errCode(err error) string {
	var le login.CodeError
	var ce char.CodeError
	switch {
	case errors.As(err, &le):
		return string(le)
	case errors.As(err, &ce):
		return string(ce)
	}
	return "server_error"
}

// fail answers with err's code, and logs it when it is not one the client is meant to see.
func (s *Session) code(err error) string {
	c := errCode(err)
	if c == "server_error" {
		s.g.Log.Error("request failed", "addr", s.addr, "err", err)
	}
	return c
}

func (s *Session) ctx() (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.Background(), 10*time.Second)
}

func (s *Session) inWorld() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.char != nil
}

// dispatch handles one request. False ends the connection.
func (s *Session) dispatch(p *pb.Packet) bool {
	switch b := p.Body.(type) {
	case *pb.Packet_Ping:
		s.reply(p.Id, &pb.Packet{Body: &pb.Packet_Pong{Pong: &pb.Pong{ClientMs: b.Ping.ClientMs, ServerMs: uint32(time.Now().UnixMilli())}}})
	case *pb.Packet_CheckAccountReq:
		return s.handleCheckAccount(p.Id, b.CheckAccountReq)
	case *pb.Packet_RegisterReq:
		return s.handleRegister(p.Id, b.RegisterReq)
	case *pb.Packet_LoginReq:
		return s.handleLogin(p.Id, b.LoginReq)
	case *pb.Packet_EnterServerReq:
		s.handleEnterServer(p.Id, b.EnterServerReq)
	case *pb.Packet_CheckNameReq:
		s.handleCheckName(p.Id, b.CheckNameReq)
	case *pb.Packet_CreateCharReq:
		s.handleCreateChar(p.Id, b.CreateCharReq)
	case *pb.Packet_DeleteCharReq:
		s.handleDeleteChar(p.Id, b.DeleteCharReq)
	case *pb.Packet_EnterWorldReq:
		s.handleEnterWorld(p.Id, b.EnterWorldReq)
	case *pb.Packet_SaveReq:
		s.handleSave(p.Id, b.SaveReq)
	case *pb.Packet_LeaveWorldReq:
		s.handleLeaveWorld(p.Id)
	case *pb.Packet_LogoutReq:
		s.handleLogout(p.Id)
	case *pb.Packet_MoveRequest:
		s.handleMove(b.MoveRequest)
	case *pb.Packet_WarpRequest:
		s.handleWarp(b.WarpRequest)
	case *pb.Packet_TeleportRequest:
		s.handleTeleport(b.TeleportRequest)
	}
	return true
}

func (s *Session) authFailed() bool {
	s.authFail++
	return s.authFail < maxAuthFails
}

func (s *Session) handleCheckAccount(id uint32, r *pb.CheckAccountReq) bool {
	ctx, cancel := s.ctx()
	defer cancel()
	ok, err := s.g.Login.CheckAccount(ctx, r.Username)
	res := &pb.CheckAccountRes{Available: ok}
	if err != nil {
		res.Error = s.code(err)
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_CheckAccountRes{CheckAccountRes: res}})
	return true
}

func (s *Session) handleRegister(id uint32, r *pb.RegisterReq) bool {
	ctx, cancel := s.ctx()
	defer cancel()
	res := &pb.RegisterRes{}
	if err := s.g.Login.Register(ctx, r.Username, r.Password); err != nil {
		res.Error = s.code(err)
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_RegisterRes{RegisterRes: res}})
	return true
}

func (s *Session) serverList(ctx context.Context, accountID int64) []*pb.ServerInfo {
	counts, _ := s.g.Char.Counts(ctx, accountID)
	var out []*pb.ServerInfo
	for _, r := range s.g.Data.Realms {
		online := s.g.World.Online(r.ID)
		status := r.Status
		if status == "online" && online >= r.Capacity {
			status = "full"
		}
		load := 0
		if r.Capacity > 0 {
			load = online * 100 / r.Capacity
		}
		out = append(out, &pb.ServerInfo{Id: r.ID, Name: r.Name, Region: r.Region, Load: int32(load), Status: status,
			MaintenanceUntil: r.MaintenanceUntil, CharCount: int32(counts[r.ID])})
	}
	return out
}

func (s *Session) handleLogin(id uint32, r *pb.LoginReq) bool {
	ctx, cancel := s.ctx()
	defer cancel()
	sess, err := s.g.Login.Login(ctx, r.Username, r.Password)
	res := &pb.LoginRes{}
	keep := true
	if err != nil {
		res.Error = s.code(err)
		if res.Error == string(login.ErrBadCredentials) {
			keep = s.authFailed()
		}
	} else {
		s.account, s.authed = sess, true
		res.Token, res.AccountId, res.LastServerId = sess.Token, sess.Username, sess.LastServer
		res.Servers = s.serverList(ctx, sess.AccountID)
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_LoginRes{LoginRes: res}})
	return keep
}

func (s *Session) handleEnterServer(id uint32, r *pb.EnterServerReq) {
	ctx, cancel := s.ctx()
	defer cancel()
	res := &pb.EnterServerRes{}
	reply := func() { s.reply(id, &pb.Packet{Body: &pb.Packet_EnterServerRes{EnterServerRes: res}}) }
	sess, err := s.g.Login.Validate(ctx, r.Token)
	if err != nil {
		res.Error = s.code(err)
		reply()
		return
	}
	s.account, s.authed = sess, true
	realm, ok := s.g.Data.Realm(r.ServerId)
	if !ok {
		res.Error = "invalid"
		reply()
		return
	}
	chars, err := s.g.Char.List(ctx, sess.AccountID, realm.ID)
	if err != nil {
		res.Error = s.code(err)
		reply()
		return
	}
	res.ServerName = realm.Name
	switch {
	case realm.Status == "maintenance":
		res.Error = "maintenance"
	case realm.Status == "full" || (s.g.World.Online(realm.ID) >= realm.Capacity && len(chars) == 0):
		res.Error = "server_full"
	}
	if res.Error == "" {
		s.realm = realm.ID
		s.g.Login.SetLastServer(ctx, sess.AccountID, realm.ID)
		for _, c := range chars {
			res.Characters = append(res.Characters, c.Proto())
		}
	}
	reply()
}

// needServer is true when the connection has logged in and entered a server.
func (s *Session) needServer() bool { return s.authed && s.realm != "" }

func (s *Session) handleCheckName(id uint32, r *pb.CheckNameReq) {
	res := &pb.CheckNameRes{}
	if !s.needServer() || r.ServerId != s.realm {
		res.Error = "no_session"
	} else {
		ctx, cancel := s.ctx()
		defer cancel()
		if err := s.g.Char.CheckName(ctx, s.realm, r.Name); err != nil {
			res.Error = s.code(err)
		} else {
			res.Available = true
		}
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_CheckNameRes{CheckNameRes: res}})
}

func (s *Session) handleCreateChar(id uint32, r *pb.CreateCharReq) {
	res := &pb.CreateCharRes{}
	if !s.needServer() || r.ServerId != s.realm {
		res.Error = "no_session"
	} else {
		ctx, cancel := s.ctx()
		defer cancel()
		c, err := s.g.Char.Create(ctx, s.account.AccountID, s.realm, int(r.Slot), r.Name, r.Gender, r.HairStyle, r.HairColor)
		if err != nil {
			res.Error = s.code(err)
		} else {
			res.Character = c.Proto()
		}
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_CreateCharRes{CreateCharRes: res}})
}

func (s *Session) handleDeleteChar(id uint32, r *pb.DeleteCharReq) {
	res := &pb.DeleteCharRes{}
	if !s.needServer() || r.ServerId != s.realm || s.inWorld() {
		res.Error = "no_session"
	} else {
		ctx, cancel := s.ctx()
		defer cancel()
		if err := s.g.Char.Delete(ctx, s.account.AccountID, s.realm, r.CharId, r.TypedName); err != nil {
			res.Error = s.code(err)
		}
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_DeleteCharRes{DeleteCharRes: res}})
}

func (s *Session) handleSave(id uint32, r *pb.SaveReq) {
	res := &pb.SaveRes{}
	s.mu.Lock()
	in := s.char != nil
	s.mu.Unlock()
	if !in {
		res.Error = "no_session"
	} else if p, err := s.g.Char.Sanitize(r.Progress); err != nil {
		res.Error = s.code(err)
	} else {
		s.mu.Lock()
		s.progress = p
		s.mu.Unlock()
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_SaveRes{SaveRes: res}})
}

// flushProgress writes the progress the client sent since the last save.
func (s *Session) flushProgress(ctx context.Context) {
	s.mu.Lock()
	p, c := s.progress, s.char
	s.progress = nil
	s.mu.Unlock()
	if p == nil || c == nil {
		return
	}
	if err := s.g.Char.SaveProgress(ctx, c.ID, p); err != nil {
		s.g.Log.Error("save progress", "char", c.ID, "err", err)
		s.mu.Lock()
		if s.progress == nil {
			s.progress = p
		}
		s.mu.Unlock()
	}
}

func (s *Session) handleLeaveWorld(id uint32) {
	res := &pb.LeaveWorldRes{}
	if !s.inWorld() {
		res.Error = "no_session"
	} else {
		s.leaveWorld(context.Background(), true)
		ctx, cancel := s.ctx()
		defer cancel()
		if chars, err := s.g.Char.List(ctx, s.account.AccountID, s.realm); err != nil {
			res.Error = s.code(err)
		} else {
			for _, c := range chars {
				res.Characters = append(res.Characters, c.Proto())
			}
		}
	}
	s.reply(id, &pb.Packet{Body: &pb.Packet_LeaveWorldRes{LeaveWorldRes: res}})
}

func (s *Session) handleLogout(id uint32) {
	s.leaveWorld(context.Background(), true)
	if s.authed {
		ctx, cancel := s.ctx()
		s.g.Login.Logout(ctx, s.account.Token)
		cancel()
	}
	s.authed, s.realm, s.account = false, "", login.Session{}
	s.reply(id, &pb.Packet{Body: &pb.Packet_LogoutRes{LogoutRes: &pb.LogoutRes{}}})
}

func cellOf(x, y int32) gamedata.Cell { return gamedata.Cell{X: int(x), Y: int(y)} }
