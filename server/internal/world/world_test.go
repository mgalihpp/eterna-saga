package world

import (
	"testing"

	"eterna/server/internal/gamedata"
	"eterna/server/internal/pb"
)

func loadValcrest(t *testing.T) (*gamedata.Data, *gamedata.Map) {
	t.Helper()
	d, err := gamedata.Load("../../..")
	if err != nil {
		t.Fatal(err)
	}
	return d, d.Maps["valcrest"]
}

// A small hand-made map: a wall with one gap.
func boxMap() *gamedata.Map {
	rows := []string{
		"..........",
		"..........",
		"####.#####",
		"..........",
		"..........",
	}
	m := &gamedata.Map{ID: "box", W: 10, H: len(rows), Walk: make([]bool, 10*len(rows)), Spawns: []gamedata.Cell{{X: 0, Y: 0}}}
	for y, r := range rows {
		for x, ch := range r {
			m.Walk[y*10+x] = ch == '.'
		}
	}
	return m
}

func TestPathGoesThroughTheGapNotTheWall(t *testing.T) {
	m := boxMap()
	p := FindPath(m, gamedata.Cell{X: 0, Y: 0}, gamedata.Cell{X: 0, Y: 4})
	if p == nil {
		t.Fatal("no path")
	}
	through := false
	for _, c := range p {
		if !m.Walkable(c) {
			t.Fatalf("path steps on a wall at %v", c)
		}
		if c.Y == 2 && c.X == 4 {
			through = true
		}
	}
	if !through {
		t.Fatalf("path did not use the gap: %v", p)
	}
	if last := p[len(p)-1]; last != (gamedata.Cell{X: 0, Y: 4}) {
		t.Fatalf("path ends at %v", last)
	}
}

func TestPathNeverCutsACorner(t *testing.T) {
	m := boxMap()
	// From (3,1) to (5,3) the straight diagonal would squeeze between wall tiles (3,2) and (5,2).
	p := FindPath(m, gamedata.Cell{X: 3, Y: 1}, gamedata.Cell{X: 5, Y: 3})
	prev := gamedata.Cell{X: 3, Y: 1}
	for _, c := range p {
		if c.X != prev.X && c.Y != prev.Y {
			if !m.Walkable(gamedata.Cell{X: c.X, Y: prev.Y}) || !m.Walkable(gamedata.Cell{X: prev.X, Y: c.Y}) {
				t.Fatalf("diagonal %v->%v cuts a corner", prev, c)
			}
		}
		prev = c
	}
}

func TestPathRefusesWallsAndUnreachable(t *testing.T) {
	m := boxMap()
	if FindPath(m, gamedata.Cell{X: 0, Y: 0}, gamedata.Cell{X: 1, Y: 2}) != nil {
		t.Error("walked into a wall")
	}
	if FindPath(m, gamedata.Cell{X: -1, Y: 0}, gamedata.Cell{X: 1, Y: 1}) != nil || FindPath(m, gamedata.Cell{X: 0, Y: 0}, gamedata.Cell{X: 99, Y: 1}) != nil {
		t.Error("out of bounds accepted")
	}
	closed := boxMap()
	closed.Walk[2*10+4] = false // seal the gap
	if FindPath(closed, gamedata.Cell{X: 0, Y: 0}, gamedata.Cell{X: 0, Y: 4}) != nil {
		t.Error("found a way through a sealed wall")
	}
}

func TestPathOnRealValcrestIsAlwaysWalkable(t *testing.T) {
	_, v := loadValcrest(t)
	from := v.Spawns[0]
	n := 0
	for y := 0; y < v.H; y += 7 {
		for x := 0; x < v.W; x += 7 {
			to := gamedata.Cell{X: x, Y: y}
			if !v.Walkable(to) {
				continue
			}
			p := FindPath(v, from, to)
			if p == nil {
				continue
			}
			n++
			prev := from
			for _, c := range p {
				if !v.Walkable(c) || Cheb(prev, c) != 1 {
					t.Fatalf("bad step %v -> %v", prev, c)
				}
				prev = c
			}
		}
	}
	if n < 20 {
		t.Fatalf("only %d paths were found", n)
	}
}

type sink struct{ got []*pb.Packet }

func (s *sink) Send(p *pb.Packet) { s.got = append(s.got, p) }
func (s *sink) count(f func(*pb.Packet) bool) int {
	n := 0
	for _, p := range s.got {
		if f(p) {
			n++
		}
	}
	return n
}
func isAppear(p *pb.Packet) bool { return p.GetEntityAppear() != nil }
func isVanish(p *pb.Packet) bool { return p.GetEntityVanish() != nil }

func newPlayer(id uint32, s *sink) *Entity {
	return &Entity{ID: id, CharID: int64(id), Name: "p", Job: "fledgling", Gender: "m", HairStyle: "jabrik", HairColor: "kayu", Level: 1, Sender: s}
}

func TestWalkSpeedIsExactlyOneStepPer150ms(t *testing.T) {
	in := NewInstance("embun", boxMap())
	s := &sink{}
	e := newPlayer(1, s)
	in.Join(e, gamedata.Cell{X: 0, Y: 0}, 0)
	if err := in.Move(1, gamedata.Cell{X: 9, Y: 0}, 0); err != nil {
		t.Fatal(err)
	}
	// Steps start at 0,150,...,900: by 1000ms seven steps have started (the client's cell moves when a step starts).
	for ms := int64(0); ms <= 1000; ms += 50 {
		in.Tick(ms)
	}
	if e.Pos.X != 7 {
		t.Fatalf("after 1s the entity is at x=%d, want 7 (a step per 150ms)", e.Pos.X)
	}
	// Whatever the client asks for, it cannot outrun the walk: ask again and again, still the same speed.
	for ms := int64(1000); ms <= 2000; ms += 50 {
		in.Move(1, gamedata.Cell{X: 9, Y: 0}, ms)
		in.Tick(ms)
	}
	if e.Pos.X != 9 {
		t.Fatalf("entity at %d", e.Pos.X)
	}
}

func TestDiagonalStepsAreSlower(t *testing.T) {
	in := NewInstance("embun", bigOpen())
	e := newPlayer(1, &sink{})
	in.Join(e, gamedata.Cell{X: 5, Y: 5}, 0)
	in.Move(1, gamedata.Cell{X: 7, Y: 7}, 0) // two diagonal steps
	in.Tick(0)
	in.Tick(200)
	if e.Pos.X != 6 {
		t.Fatalf("at 200ms the diagonal step (210ms) should still be the only one taken, x=%d", e.Pos.X)
	}
	in.Tick(210)
	if e.Pos.X != 7 {
		t.Fatalf("at 210ms the second step should have started, x=%d", e.Pos.X)
	}
}

func TestMoveRefusesWallsAndFloods(t *testing.T) {
	in := NewInstance("embun", boxMap())
	e := newPlayer(1, &sink{})
	in.Join(e, gamedata.Cell{X: 0, Y: 0}, 0)
	if err := in.Move(1, gamedata.Cell{X: 1, Y: 2}, 0); err != ErrBlocked {
		t.Errorf("wall target = %v", err)
	}
	if err := in.Move(1, gamedata.Cell{X: 50, Y: 50}, 0); err != ErrBlocked {
		t.Errorf("outside the map = %v", err)
	}
	flood := 0
	for i := 0; i < 50; i++ {
		if in.Move(1, gamedata.Cell{X: 9, Y: 0}, 0) == ErrTooFast {
			flood++
		}
	}
	if flood < 40 {
		t.Errorf("only %d of 50 instant requests were refused", flood)
	}
	if err := in.Move(99, gamedata.Cell{X: 1, Y: 1}, 0); err != ErrNoEntity {
		t.Errorf("unknown entity = %v", err)
	}
}

func TestEntityNeverEntersAWallWhileWalking(t *testing.T) {
	in := NewInstance("embun", boxMap())
	e := newPlayer(1, &sink{})
	in.Join(e, gamedata.Cell{X: 0, Y: 0}, 0)
	in.Move(1, gamedata.Cell{X: 9, Y: 4}, 0)
	for ms := int64(0); ms < 6000; ms += 50 {
		in.Tick(ms)
		if !in.Map.Walkable(e.Pos) {
			t.Fatalf("entity inside a wall at %v (t=%d)", e.Pos, ms)
		}
	}
	if e.Pos != (gamedata.Cell{X: 9, Y: 4}) {
		t.Fatalf("ended at %v", e.Pos)
	}
}

func bigOpen() *gamedata.Map {
	m := &gamedata.Map{ID: "open", W: 80, H: 80, Walk: make([]bool, 6400), Spawns: []gamedata.Cell{{X: 1, Y: 1}}}
	for i := range m.Walk {
		m.Walk[i] = true
	}
	return m
}

func TestAreaOfInterest(t *testing.T) {
	in := NewInstance("embun", bigOpen())
	sa, sb, sc := &sink{}, &sink{}, &sink{}
	a, b, c := newPlayer(1, sa), newPlayer(2, sb), newPlayer(3, sc)
	in.Join(a, gamedata.Cell{X: 10, Y: 10}, 0)
	seen := in.Join(b, gamedata.Cell{X: 25, Y: 10}, 0) // exactly 15 tiles away: inside
	in.Join(c, gamedata.Cell{X: 27, Y: 10}, 0)         // 17 away from a: outside
	if len(seen) != 1 || seen[0].Id != 1 {
		t.Fatalf("b should see only a on joining, saw %v", seen)
	}
	if !in.Knows(1, 2) || !in.Knows(2, 1) {
		t.Error("a and b (15 apart) should see each other")
	}
	if in.Knows(1, 3) || in.Knows(3, 1) {
		t.Error("a and c (17 apart) must not see each other")
	}
	if !in.Knows(2, 3) {
		t.Error("b and c are 2 apart")
	}
	// c walks toward a: appears for a once within 15
	in.Move(3, gamedata.Cell{X: 24, Y: 10}, 0)
	for ms := int64(0); ms <= 1000; ms += 50 {
		in.Tick(ms)
	}
	if !in.Knows(1, 3) {
		t.Error("c walked into a's radius and should now be known")
	}
	if sa.count(isAppear) != 2 {
		t.Errorf("a got %d appears, want 2 (b, then c)", sa.count(isAppear))
	}
	// c walks far away: a forgets it
	in.Move(3, gamedata.Cell{X: 60, Y: 60}, 1000)
	for ms := int64(1000); ms <= 9000; ms += 50 {
		in.Tick(ms)
	}
	if in.Knows(1, 3) || sa.count(isVanish) < 1 {
		t.Error("a should have been told c vanished")
	}
	// leaving tells those who knew
	before := sb.count(isVanish)
	in.Leave(1)
	if sb.count(isVanish) != before+1 {
		t.Error("b should be told a left")
	}
}

func TestGridCellsAre16Tiles(t *testing.T) {
	in := NewInstance("embun", bigOpen())
	e := newPlayer(1, &sink{})
	in.Join(e, gamedata.Cell{X: 15, Y: 15}, 0)
	k1 := e.cellKey
	in.Move(1, gamedata.Cell{X: 17, Y: 15}, 0)
	for ms := int64(0); ms <= 600; ms += 50 {
		in.Tick(ms)
	}
	if e.cellKey == k1 {
		t.Error("crossing x=16 must change the AOI cell")
	}
	if len(in.cells[k1]) != 0 {
		t.Error("old cell should be empty")
	}
}

func TestOnlyWatchersGetMoves(t *testing.T) {
	in := NewInstance("embun", bigOpen())
	sa, sfar := &sink{}, &sink{}
	in.Join(newPlayer(1, sa), gamedata.Cell{X: 5, Y: 5}, 0)
	in.Join(newPlayer(2, sfar), gamedata.Cell{X: 70, Y: 70}, 0)
	in.Move(1, gamedata.Cell{X: 8, Y: 5}, 0)
	if sa.count(func(p *pb.Packet) bool { return p.GetEntityMove() != nil }) != 1 {
		t.Error("the walker should get its own move")
	}
	if sfar.count(func(p *pb.Packet) bool { return p.GetEntityMove() != nil }) != 0 {
		t.Error("someone 70 tiles away must not get the move")
	}
}

func TestSnapshotListsPlayers(t *testing.T) {
	in := NewInstance("embun", boxMap())
	in.Join(newPlayer(7, &sink{}), gamedata.Cell{X: 2, Y: 1}, 0)
	snap := in.Snapshot()
	if len(snap) != 1 || snap[0].CharID != 7 || snap[0].X != 2 || snap[0].Y != 1 || snap[0].Map != "box" {
		t.Fatalf("snapshot = %+v", snap)
	}
}
