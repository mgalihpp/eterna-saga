package gateway

import (
	"context"
	"io"
	"log/slog"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"google.golang.org/protobuf/proto"

	"eterna/server/internal/argon"
	"eterna/server/internal/char"
	"eterna/server/internal/gamedata"
	"eterna/server/internal/login"
	"eterna/server/internal/pb"
	"eterna/server/internal/testdb"
	"eterna/server/internal/world"
)

type rig struct {
	t      *testing.T
	gw     *Gateway
	srv    *httptest.Server
	mgr    *world.Manager
	ch     *char.Service
	cancel context.CancelFunc
}

func newRig(t *testing.T) *rig {
	t.Helper()
	pool := testdb.Pool(t)
	data, err := gamedata.Load("../../..")
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	mgr := world.NewManager(ctx, data, 20)
	ch := char.New(pool, data)
	gw := New(Deps{Data: data, Login: login.New(pool, argon.Fast), Char: ch, World: mgr, Log: slog.New(slog.NewTextHandler(io.Discard, nil))})
	srv := httptest.NewServer(gw.Handler())
	t.Cleanup(func() { srv.Close(); cancel() })
	return &rig{t: t, gw: gw, srv: srv, mgr: mgr, ch: ch, cancel: cancel}
}

type client struct {
	t      *testing.T
	conn   *websocket.Conn
	next   uint32
	inbox  chan *pb.Packet
	pushes []*pb.Packet
}

func (r *rig) dial() *client {
	r.t.Helper()
	url := "ws" + strings.TrimPrefix(r.srv.URL, "http") + "/ws"
	conn, _, err := websocket.DefaultDialer.Dial(url, nil)
	if err != nil {
		r.t.Fatal(err)
	}
	c := &client{t: r.t, conn: conn, inbox: make(chan *pb.Packet, 1024)}
	go func() {
		for {
			_, b, err := conn.ReadMessage()
			if err != nil {
				close(c.inbox)
				return
			}
			var p pb.Packet
			if proto.Unmarshal(b, &p) == nil {
				c.inbox <- &p
			}
		}
	}()
	r.t.Cleanup(func() { conn.Close() })
	return c
}

func (c *client) send(p *pb.Packet) {
	c.t.Helper()
	b, _ := proto.Marshal(p)
	c.conn.WriteMessage(websocket.BinaryMessage, b)
}

// call sends a request and returns the response with the same id; pushes that arrive meanwhile are kept.
func (c *client) call(p *pb.Packet) *pb.Packet {
	c.t.Helper()
	c.next++
	p.Id = c.next
	c.send(p)
	deadline := time.After(5 * time.Second)
	for {
		select {
		case got, ok := <-c.inbox:
			if !ok {
				c.t.Fatal("connection closed while waiting for a reply")
			}
			if got.Id == p.Id {
				return got
			}
			c.pushes = append(c.pushes, got)
		case <-deadline:
			c.t.Fatal("no reply")
		}
	}
}

// waitPush returns the first push (new or already seen) that match says yes to.
func (c *client) waitPush(d time.Duration, match func(*pb.Packet) bool) *pb.Packet {
	c.t.Helper()
	for i, p := range c.pushes {
		if match(p) {
			c.pushes = append(c.pushes[:i], c.pushes[i+1:]...)
			return p
		}
	}
	deadline := time.After(d)
	for {
		select {
		case got, ok := <-c.inbox:
			if !ok {
				return nil
			}
			if match(got) {
				return got
			}
			c.pushes = append(c.pushes, got)
		case <-deadline:
			return nil
		}
	}
}

func (c *client) register(name, pw string) string {
	return c.call(&pb.Packet{Body: &pb.Packet_RegisterReq{RegisterReq: &pb.RegisterReq{Username: name, Password: pw}}}).GetRegisterRes().Error
}

func (c *client) login(name, pw string) *pb.LoginRes {
	return c.call(&pb.Packet{Body: &pb.Packet_LoginReq{LoginReq: &pb.LoginReq{Username: name, Password: pw}}}).GetLoginRes()
}

func (c *client) enterServer(token, server string) *pb.EnterServerRes {
	return c.call(&pb.Packet{Body: &pb.Packet_EnterServerReq{EnterServerReq: &pb.EnterServerReq{Token: token, ServerId: server}}}).GetEnterServerRes()
}

func (c *client) create(slot int32, name, gender, style, color string) *pb.CreateCharRes {
	return c.call(&pb.Packet{Body: &pb.Packet_CreateCharReq{CreateCharReq: &pb.CreateCharReq{ServerId: "embun", Slot: slot, Name: name, Gender: gender, HairStyle: style, HairColor: color}}}).GetCreateCharRes()
}

func (c *client) enterWorld(id int64) *pb.EnterWorldRes {
	return c.call(&pb.Packet{Body: &pb.Packet_EnterWorldReq{EnterWorldReq: &pb.EnterWorldReq{ServerId: "embun", CharId: id}}}).GetEnterWorldRes()
}

// player makes an account, logs in, creates one character and enters the world.
func (r *rig) player(account, name string, gender, style, color string) (*client, *pb.EnterWorldRes) {
	r.t.Helper()
	c := r.dial()
	if e := c.register(account, "rahasia123"); e != "" {
		r.t.Fatalf("register: %s", e)
	}
	l := c.login(account, "rahasia123")
	if l.Error != "" {
		r.t.Fatalf("login: %s", l.Error)
	}
	if es := c.enterServer(l.Token, "embun"); es.Error != "" {
		r.t.Fatalf("enter server: %s", es.Error)
	}
	cr := c.create(0, name, gender, style, color)
	if cr.Error != "" {
		r.t.Fatalf("create: %s", cr.Error)
	}
	ew := c.enterWorld(cr.Character.CharId)
	if ew.Error != "" {
		r.t.Fatalf("enter world: %s", ew.Error)
	}
	return c, ew
}

// reachable picks a cell a few tiles from `from` that the character can really walk to.
func (r *rig) reachable(from *pb.Character, minLen int) (int32, int32) {
	r.t.Helper()
	m := r.gw.Data.Maps[from.Map]
	start := gamedata.Cell{X: int(from.X), Y: int(from.Y)}
	for _, d := range [][2]int{{4, 0}, {-4, 0}, {0, 4}, {0, -4}, {5, 2}, {-5, -2}, {3, 3}, {-3, 3}} {
		to := gamedata.Cell{X: start.X + d[0], Y: start.Y + d[1]}
		if p := world.FindPath(m, start, to); len(p) >= minLen {
			return int32(to.X), int32(to.Y)
		}
	}
	r.t.Fatalf("nowhere to walk from %v", start)
	return 0, 0
}

func isEntityMove(id uint32) func(*pb.Packet) bool {
	return func(p *pb.Packet) bool { m := p.GetEntityMove(); return m != nil && m.Id == id }
}
func isEntityStop(id uint32) func(*pb.Packet) bool {
	return func(p *pb.Packet) bool { m := p.GetEntityStop(); return m != nil && m.Id == id }
}

func TestLoginErrorsGoToTheClient(t *testing.T) {
	r := newRig(t)
	c := r.dial()
	if c.register("ab", "rahasia123") != "invalid_id" {
		t.Error("short id")
	}
	if c.register("galih_01", "pendek") != "weak_password" {
		t.Error("weak password")
	}
	c.register("galih_01", "rahasia123")
	if c.register("galih_01", "rahasia123") != "taken_account" {
		t.Error("duplicate")
	}
	if l := c.login("galih_01", "salah12345"); l.Error != "bad_credentials" || l.Token != "" {
		t.Errorf("wrong password = %+v", l)
	}
	l := c.login("galih_01", "rahasia123")
	if l.Error != "" || l.Token == "" || len(l.Servers) != len(r.gw.Data.Realms) {
		t.Fatalf("login = %+v", l)
	}
	if es := c.enterServer("token-palsu", "embun"); es.Error != "no_session" {
		t.Errorf("fake token = %q", es.Error)
	}
	if es := c.enterServer(l.Token, "rembulan"); es.Error != "maintenance" {
		t.Errorf("maintenance realm = %q", es.Error)
	}
	if es := c.enterServer(l.Token, "senja"); es.Error != "server_full" {
		t.Errorf("full realm = %q", es.Error)
	}
	// Without logging in nothing about characters works.
	c2 := r.dial()
	cr := c2.create(0, "Curang Satu", "m", "jabrik", "kayu")
	if cr.Error != "no_session" {
		t.Errorf("creating a character without a session = %q", cr.Error)
	}
	if ew := c2.enterWorld(1); ew.Error != "no_session" {
		t.Errorf("entering the world without a session = %q", ew.Error)
	}
}

func TestTwoPlayersSeeEachOtherAndWalkTogether(t *testing.T) {
	r := newRig(t)
	a, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	b, eb := r.player("akun_b2", "Galih Dua", "f", "bob", "madu")
	if ea.EntityId == eb.EntityId || ea.TickHz != 20 {
		t.Fatalf("entity ids %d %d tick %d", ea.EntityId, eb.EntityId, ea.TickHz)
	}
	// b joined second, within a few tiles of a: b gets a in `nearby`, a gets an EntityAppear with the full look.
	if len(eb.Nearby) != 1 || eb.Nearby[0].Name != "Galih Satu" || eb.Nearby[0].HairColor != "kayu" || eb.Nearby[0].JobId != "fledgling" || eb.Nearby[0].HairStyle != "jabrik" {
		t.Fatalf("b's nearby = %+v", eb.Nearby)
	}
	ap := a.waitPush(2*time.Second, func(p *pb.Packet) bool { return p.GetEntityAppear() != nil })
	if ap == nil {
		t.Fatal("a never saw b appear")
	}
	if e := ap.GetEntityAppear().Entity; e.Name != "Galih Dua" || e.Gender != "f" || e.HairStyle != "bob" || e.HairColor != "madu" {
		t.Fatalf("appear = %+v", e)
	}
	// a clicks 5 tiles to the east (all of the plaza around the spawns is open).
	start := ea.Character
	gx, gy := r.reachable(start, 4)
	goal := &pb.MoveRequest{X: gx, Y: gy, Seq: 1}
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: goal}})
	mv := b.waitPush(2*time.Second, isEntityMove(ea.EntityId))
	if mv == nil {
		t.Fatal("b never saw a start walking")
	}
	if p := mv.GetEntityMove().Path; len(p) < 4 || p[len(p)-1].X != goal.X || p[len(p)-1].Y != goal.Y {
		t.Fatalf("path = %v", p)
	}
	if a.waitPush(2*time.Second, isEntityMove(ea.EntityId)) == nil {
		t.Error("a itself should get the confirmation of its own move")
	}
	stop := b.waitPush(3*time.Second, isEntityStop(ea.EntityId))
	if stop == nil {
		t.Fatal("b never saw a stop")
	}
	if s := stop.GetEntityStop(); s.X != goal.X || s.Y != goal.Y {
		t.Fatalf("a stopped at %d,%d, want %d,%d", s.X, s.Y, goal.X, goal.Y)
	}
}

func TestMoveIntoAWallIsRejected(t *testing.T) {
	r := newRig(t)
	a, _ := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: &pb.MoveRequest{X: 0, Y: 0, Seq: 9}}}) // corner tower: a wall
	rej := a.waitPush(2*time.Second, func(p *pb.Packet) bool { return p.GetMoveReject() != nil })
	if rej == nil || rej.GetMoveReject().Reason != "blocked" || rej.GetMoveReject().Seq != 9 {
		t.Fatalf("reject = %v", rej)
	}
}

func TestLogoutThenLoginReturnsToTheSamePlace(t *testing.T) {
	r := newRig(t)
	a, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	gx, gy := r.reachable(ea.Character, 4)
	goal := &pb.MoveRequest{X: gx, Y: gy, Seq: 1}
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: goal}})
	if a.waitPush(5*time.Second, isEntityStop(ea.EntityId)) == nil {
		t.Fatal("never arrived")
	}
	prog := &pb.Progress{BaseLevel: 5, JobLevel: 2, BaseExp: 99, Str: 4, Agi: 3, Vit: 3, Int: 2, Dex: 5, Luk: 1, Zel: 321, Hp: 90, Sp: 10, HpMax: 130, SpMax: 30,
		JobId: "fledgling", Items: []*pb.ItemStack{{ItemId: "red_potion", Amount: 7}}, Skills: []*pb.Count{{Id: "fl_basic_training", Amount: 2}}, ExtraJson: `{"hotbar":[1]}`}
	if res := a.call(&pb.Packet{Body: &pb.Packet_SaveReq{SaveReq: &pb.SaveReq{Progress: prog}}}).GetSaveRes(); res.Error != "" {
		t.Fatal(res.Error)
	}
	a.call(&pb.Packet{Body: &pb.Packet_LogoutReq{LogoutReq: &pb.LogoutReq{}}})
	a.conn.Close()

	// Another connection, same account: the character is where it stopped and progress came back.
	b := r.dial()
	l := b.login("akun_a1", "rahasia123")
	es := b.enterServer(l.Token, "embun")
	if len(es.Characters) != 1 || es.Characters[0].BaseLevel != 5 {
		t.Fatalf("characters = %+v", es.Characters)
	}
	ew := b.enterWorld(es.Characters[0].CharId)
	if ew.Error != "" {
		t.Fatal(ew.Error)
	}
	if ew.Character.X != goal.X || ew.Character.Y != goal.Y || ew.Character.Map != "valcrest" {
		t.Fatalf("came back at %s %d,%d, want valcrest %d,%d", ew.Character.Map, ew.Character.X, ew.Character.Y, goal.X, goal.Y)
	}
	if ew.Progress == nil || ew.Progress.Zel != 321 || ew.Progress.BaseLevel != 5 || len(ew.Progress.Items) != 1 || len(ew.Progress.Skills) != 1 || ew.Progress.ExtraJson != `{"hotbar": [1]}` && ew.Progress.ExtraJson != `{"hotbar":[1]}` {
		t.Fatalf("progress = %+v", ew.Progress)
	}
}

func TestDroppedConnectionSavesPosition(t *testing.T) {
	r := newRig(t)
	a, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	gx, gy := r.reachable(ea.Character, 3)
	goal := &pb.MoveRequest{X: gx, Y: gy, Seq: 1}
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: goal}})
	a.waitPush(5*time.Second, isEntityStop(ea.EntityId))
	a.conn.Close() // no logout: the cable is pulled
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		var x int
		r.ch.PoolForTest().QueryRow(context.Background(), `SELECT x FROM characters`).Scan(&x)
		var y int
		r.ch.PoolForTest().QueryRow(context.Background(), `SELECT y FROM characters`).Scan(&y)
		if x == int(goal.X) && y == int(goal.Y) {
			return
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatal("the position was not saved after the connection dropped")
}

func TestSecondLoginOfTheSameAccountIsRefusedWhileOnline(t *testing.T) {
	r := newRig(t)
	_, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	b := r.dial()
	l := b.login("akun_a1", "rahasia123")
	b.enterServer(l.Token, "embun")
	if ew := b.enterWorld(ea.Character.CharId); ew.Error != "already_online" {
		t.Fatalf("second entry = %q", ew.Error)
	}
}

func TestWarpNeedsToStandAtTheGate(t *testing.T) {
	r := newRig(t)
	a, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	a.send(&pb.Packet{Body: &pb.Packet_WarpRequest{WarpRequest: &pb.WarpRequest{WarpId: "gate_s"}}}) // 40 tiles away
	if a.waitPush(2*time.Second, func(p *pb.Packet) bool { return p.GetMoveReject() != nil && p.GetMoveReject().Reason == "too_far" }) == nil {
		t.Fatal("a warp from far away must be refused")
	}
	// Walk to the south gate (38..41, 79) and warp for real.
	gate := &pb.MoveRequest{X: 40, Y: 78, Seq: 2}
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: gate}})
	if a.waitPush(20*time.Second, isEntityStop(ea.EntityId)) == nil {
		t.Fatal("never reached the gate")
	}
	a.send(&pb.Packet{Body: &pb.Packet_WarpRequest{WarpRequest: &pb.WarpRequest{WarpId: "gate_s"}}})
	mc := a.waitPush(3*time.Second, func(p *pb.Packet) bool { return p.GetMapChange() != nil })
	if mc == nil || mc.GetMapChange().Map != "padang_embun" {
		t.Fatalf("map change = %v", mc)
	}
}

func TestAutosaveWritesPositionAndProgress(t *testing.T) {
	r := newRig(t)
	a, ea := r.player("akun_a1", "Galih Satu", "m", "jabrik", "kayu")
	gx, gy := r.reachable(ea.Character, 3)
	a.send(&pb.Packet{Body: &pb.Packet_MoveRequest{MoveRequest: &pb.MoveRequest{X: gx, Y: gy, Seq: 1}}})
	a.waitPush(5*time.Second, isEntityStop(ea.EntityId))
	prog := &pb.Progress{BaseLevel: 9, JobLevel: 1, Str: 1, Agi: 1, Vit: 1, Int: 1, Dex: 1, Luk: 1, HpMax: 100, SpMax: 10, Hp: 100, JobId: "fledgling"}
	a.call(&pb.Packet{Body: &pb.Packet_SaveReq{SaveReq: &pb.SaveReq{Progress: prog}}})
	r.gw.Autosave(context.Background()) // what the 5 minute timer calls
	got, _ := r.ch.Get(context.Background(), 1, "embun", ea.Character.CharId)
	if got.X != int(gx) || got.Y != int(gy) || got.BaseLevel != 9 {
		t.Fatalf("after autosave: %+v", got)
	}
}
