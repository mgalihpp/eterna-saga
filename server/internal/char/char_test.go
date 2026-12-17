package char

import (
	"context"
	"strings"
	"testing"

	"eterna/server/internal/gamedata"
	"eterna/server/internal/pb"
	"eterna/server/internal/testdb"
	"eterna/server/internal/world"
)

type fixture struct {
	s    *Service
	acc  int64
	acc2 int64
}

func setup(t *testing.T) fixture {
	t.Helper()
	pool := testdb.Pool(t)
	data, err := gamedata.Load("../../..")
	if err != nil {
		t.Fatal(err)
	}
	f := fixture{s: New(pool, data)}
	ctx := context.Background()
	pool.QueryRow(ctx, `INSERT INTO accounts(username, password_hash) VALUES('akun_satu','x') RETURNING id`).Scan(&f.acc)
	pool.QueryRow(ctx, `INSERT INTO accounts(username, password_hash) VALUES('akun_dua','x') RETURNING id`).Scan(&f.acc2)
	return f
}

func TestCreateListDelete(t *testing.T) {
	ctx := context.Background()
	f := setup(t)
	c, err := f.s.Create(ctx, f.acc, "embun", 0, "Galih Satu", "m", "jabrik", "kayu")
	if err != nil {
		t.Fatal(err)
	}
	if c.Job != "fledgling" || c.BaseLevel != 1 || c.Map != "valcrest" || c.HP != StartHP {
		t.Fatalf("new character = %+v", c)
	}
	v := f.s.data.Maps["valcrest"]
	if !v.Walkable(gamedata.Cell{X: c.X, Y: c.Y}) {
		t.Fatal("a new character must start on a walkable tile")
	}
	list, _ := f.s.List(ctx, f.acc, "embun")
	if len(list) != 1 || list[0].Name != "Galih Satu" || list[0].HairColor != "kayu" || list[0].HairStyle != "jabrik" || list[0].Gender != "m" {
		t.Fatalf("list = %+v", list)
	}
	if other, _ := f.s.List(ctx, f.acc, "fajar"); len(other) != 0 {
		t.Error("characters are per server")
	}
	if other, _ := f.s.List(ctx, f.acc2, "embun"); len(other) != 0 {
		t.Error("characters are per account")
	}
	counts, _ := f.s.Counts(ctx, f.acc)
	if counts["embun"] != 1 {
		t.Errorf("counts = %v", counts)
	}
	if err := f.s.Delete(ctx, f.acc, "embun", c.ID, "Salah"); err != ErrNameMismatch {
		t.Errorf("wrong typed name = %v", err)
	}
	if err := f.s.Delete(ctx, f.acc2, "embun", c.ID, "Galih Satu"); err != ErrNotFound {
		t.Errorf("someone else's character = %v", err)
	}
	if err := f.s.Delete(ctx, f.acc, "embun", c.ID, "Galih Satu"); err != nil {
		t.Fatal(err)
	}
	if list, _ := f.s.List(ctx, f.acc, "embun"); len(list) != 0 {
		t.Error("deleted character still listed")
	}
}

func TestCreateRules(t *testing.T) {
	ctx := context.Background()
	f := setup(t)
	if _, err := f.s.Create(ctx, f.acc, "embun", 0, "Galih Satu", "m", "jabrik", "kayu"); err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		name          string
		server        string
		slot          int
		nick, g, h, c string
		want          error
	}{
		{"taken, any case", "embun", 1, "galih satu", "m", "jabrik", "kayu", ErrTakenName},
		{"slot used", "embun", 0, "Orang Lain", "m", "jabrik", "kayu", ErrSlotUsed},
		{"slot out of range", "embun", 5, "Orang Lain", "m", "jabrik", "kayu", ErrInvalid},
		{"unknown server", "tidakada", 1, "Orang Lain", "m", "jabrik", "kayu", ErrInvalid},
		{"hair of the other gender", "embun", 1, "Orang Lain", "m", "lurus", "kayu", ErrInvalid},
		{"unknown colour", "embun", 1, "Orang Lain", "m", "jabrik", "neon", ErrInvalid},
		{"unknown gender", "embun", 1, "Orang Lain", "x", "jabrik", "kayu", ErrInvalid},
		{"too short", "embun", 1, "Abc", "m", "jabrik", "kayu", ErrInvalidName},
		{"symbols", "embun", 1, "Aku<script>", "m", "jabrik", "kayu", ErrInvalidName},
		{"double space", "embun", 1, "Aku  Dua", "m", "jabrik", "kayu", ErrInvalidName},
		{"reserved", "embun", 1, "Admin", "m", "jabrik", "kayu", ErrReservedName},
	}
	for _, tc := range cases {
		if _, err := f.s.Create(ctx, f.acc, tc.server, tc.slot, tc.nick, tc.g, tc.h, tc.c); err != tc.want {
			t.Errorf("%s: got %v, want %v", tc.name, err, tc.want)
		}
	}
	// The same name is free on another server and the same slot on another server.
	if _, err := f.s.Create(ctx, f.acc, "fajar", 0, "Galih Satu", "f", "bob", "madu"); err != nil {
		t.Errorf("same name on another server: %v", err)
	}
	if err := f.s.CheckName(ctx, "embun", "GALIH SATU"); err != ErrTakenName {
		t.Errorf("check_name = %v", err)
	}
	if err := f.s.CheckName(ctx, "embun", "Nama Baru"); err != nil {
		t.Errorf("check_name free = %v", err)
	}
}

func progress() *pb.Progress {
	return &pb.Progress{
		BaseLevel: 7, JobLevel: 3, BaseExp: 420, JobExp: 12, Str: 5, Agi: 4, Vit: 3, Int: 2, Dex: 6, Luk: 1,
		StatPoints: 9, SkillPoints: 2, Zel: 1500, Hp: 80, Sp: 20, HpMax: 150, SpMax: 40, JobId: "vanguard",
		SaveMap: "valcrest", SaveX: 32, SaveY: 34,
		Skills:    []*pb.Count{{Id: "vg_blade_discipline", Amount: 3}, {Id: "fl_basic_training", Amount: 1}},
		Items:     []*pb.ItemStack{{ItemId: "red_potion", Amount: 12}, {ItemId: "red_potion", Amount: 1, EquippedSlot: "tangan_kanan"}},
		ExtraJson: `{"quests":{"q1":"done"}}`,
	}
}

func TestProgressRoundTrip(t *testing.T) {
	ctx := context.Background()
	f := setup(t)
	c, _ := f.s.Create(ctx, f.acc, "embun", 0, "Galih Satu", "m", "jabrik", "kayu")
	if p, err := f.s.LoadProgress(ctx, c.ID); err != nil || p != nil {
		t.Fatalf("a new character has no progress yet, got %v %v", p, err)
	}
	if err := f.s.SaveProgress(ctx, c.ID, progress()); err != nil {
		t.Fatal(err)
	}
	got, err := f.s.LoadProgress(ctx, c.ID)
	if err != nil || got == nil {
		t.Fatalf("load = %v %v", got, err)
	}
	if got.BaseLevel != 7 || got.JobId != "vanguard" || got.Zel != 1500 || got.Dex != 6 || got.Hp != 80 || got.SaveX != 32 {
		t.Fatalf("progress = %+v", got)
	}
	if len(got.Skills) != 2 || len(got.Items) != 2 {
		t.Fatalf("skills %d, items %d", len(got.Skills), len(got.Items))
	}
	worn := ""
	for _, it := range got.Items {
		if it.EquippedSlot != "" {
			worn = it.EquippedSlot
		}
	}
	if worn != "tangan_kanan" || !strings.Contains(got.ExtraJson, "q1") {
		t.Fatalf("worn %q extra %q", worn, got.ExtraJson)
	}
	// A second save replaces, it does not pile up.
	p2 := progress()
	p2.Items = p2.Items[:1]
	p2.Skills = nil
	f.s.SaveProgress(ctx, c.ID, p2)
	got, _ = f.s.LoadProgress(ctx, c.ID)
	if len(got.Items) != 1 || len(got.Skills) != 0 {
		t.Fatalf("after the second save: items %d skills %d", len(got.Items), len(got.Skills))
	}
	// The character list shows the new level and job.
	list, _ := f.s.List(ctx, f.acc, "embun")
	if list[0].BaseLevel != 7 || list[0].Job != "vanguard" {
		t.Fatalf("list after save = %+v", list[0])
	}
}

func TestSanitizeDoesNotTrustTheClient(t *testing.T) {
	f := setup(t)
	bad := progress()
	bad.BaseLevel, bad.Str, bad.Zel, bad.Hp = 5000, -3, 1<<50, 99999
	bad.Skills = append(bad.Skills, &pb.Count{Id: "hack_all", Amount: 5}, &pb.Count{Id: "vg_blade_discipline", Amount: 400})
	bad.Items = append(bad.Items, &pb.ItemStack{ItemId: "item_haram", Amount: 5}, &pb.ItemStack{ItemId: "red_potion", Amount: -4})
	bad.SaveMap, bad.SaveX, bad.SaveY = "valcrest", 0, 0 // a wall
	got, err := f.s.Sanitize(bad)
	if err != nil {
		t.Fatal(err)
	}
	if got.BaseLevel != MaxLevel || got.Str != 1 || got.Zel != MaxZel || got.Hp != got.HpMax {
		t.Errorf("numbers not clamped: %+v", got)
	}
	for _, sk := range got.Skills {
		if sk.Id == "hack_all" || sk.Amount > 20 {
			t.Errorf("bad skill kept: %v", sk)
		}
	}
	if len(got.Items) != 2 {
		t.Errorf("items = %v", got.Items)
	}
	if got.SaveMap != "" {
		t.Error("a save point inside a wall must be dropped")
	}
	bad2 := progress()
	bad2.JobId = "godmode"
	if _, err := f.s.Sanitize(bad2); err == nil {
		t.Error("unknown job accepted")
	}
	bad3 := progress()
	bad3.ExtraJson = "{not json"
	if _, err := f.s.Sanitize(bad3); err == nil {
		t.Error("broken extra_json accepted")
	}
}

func TestPositionIsSavedAndBatchSaved(t *testing.T) {
	ctx := context.Background()
	f := setup(t)
	a, _ := f.s.Create(ctx, f.acc, "embun", 0, "Galih Satu", "m", "jabrik", "kayu")
	b, _ := f.s.Create(ctx, f.acc, "embun", 1, "Galih Dua", "f", "bob", "madu")
	if err := f.s.SavePosition(ctx, world.Position{CharID: a.ID, Map: "padang_embun", X: 35, Y: 4}); err != nil {
		t.Fatal(err)
	}
	if err := f.s.SavePositions(ctx, []world.Position{{CharID: b.ID, Map: "valcrest", X: 40, Y: 41}}); err != nil {
		t.Fatal(err)
	}
	ga, _ := f.s.Get(ctx, f.acc, "embun", a.ID)
	gb, _ := f.s.Get(ctx, f.acc, "embun", b.ID)
	if ga.Map != "padang_embun" || ga.X != 35 || ga.Y != 4 || gb.X != 40 || gb.Y != 41 {
		t.Fatalf("a=%+v b=%+v", ga, gb)
	}
}

func TestDeleteRemovesSkillsAndItems(t *testing.T) {
	ctx := context.Background()
	f := setup(t)
	c, _ := f.s.Create(ctx, f.acc, "embun", 0, "Galih Satu", "m", "jabrik", "kayu")
	f.s.SaveProgress(ctx, c.ID, progress())
	if err := f.s.Delete(ctx, f.acc, "embun", c.ID, "Galih Satu"); err != nil {
		t.Fatal(err)
	}
	var n int
	f.s.pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM items WHERE owner_id=$1) + (SELECT count(*) FROM character_skills WHERE character_id=$1)`, c.ID).Scan(&n)
	if n != 0 {
		t.Fatalf("%d leftover rows", n)
	}
}
