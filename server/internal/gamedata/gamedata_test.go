package gamedata

import "testing"

func load(t *testing.T) *Data {
	t.Helper()
	d, err := Load("../../..")
	if err != nil {
		t.Fatal(err)
	}
	return d
}

func TestLoadRealData(t *testing.T) {
	d := load(t)
	v := d.Maps["valcrest"]
	if v == nil || v.W != 80 || v.H != 80 {
		t.Fatalf("valcrest = %+v", v)
	}
	for _, s := range v.Spawns {
		if !v.Walkable(s) {
			t.Errorf("spawn %v is not walkable", s)
		}
	}
	if v.Walkable(Cell{0, 0}) {
		t.Error("the corner of Valcrest is a wall")
	}
	if !d.Jobs["fledgling"] || !d.Jobs["vanguard"] {
		t.Error("jobs missing")
	}
	if !d.ValidLook("m", "jabrik", "kayu") || d.ValidLook("m", "lurus", "kayu") || d.ValidLook("f", "bob", "neon") {
		t.Error("look validation wrong")
	}
	if len(d.Realms) < 2 {
		t.Error("realms missing")
	}
}

func TestEveryEnabledWarpLandsOnWalkableCell(t *testing.T) {
	d := load(t)
	for id, m := range d.Maps {
		for _, w := range m.Warps {
			if !w.Enabled {
				continue
			}
			to := d.Maps[w.To]
			if to == nil {
				t.Errorf("%s warp %s goes to unknown map %s", id, w.ID, w.To)
				continue
			}
			if !to.Walkable(w.ToCell) {
				t.Errorf("%s warp %s lands on a wall %v in %s", id, w.ID, w.ToCell, w.To)
			}
		}
	}
}
