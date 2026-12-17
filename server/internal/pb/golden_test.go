package pb

import (
	"encoding/hex"
	"encoding/json"
	"os"
	"testing"

	"google.golang.org/protobuf/proto"
)

// The Godot client has its own protobuf codec (scripts/net/proto_codec.gd). These packets are written to
// tests/fixtures/wire_golden.json; tests/net_tests.gd decodes the same bytes and encodes them back, so the two
// sides provably speak the same wire format. Regenerate with UPDATE_GOLDEN=1 go test ./internal/pb.
const goldenPath = "../../../tests/fixtures/wire_golden.json"

func goldenPackets() map[string]*Packet {
	return map[string]*Packet{
		"login_req": {Id: 7, Body: &Packet_LoginReq{LoginReq: &LoginReq{Username: "galih_01", Password: "rahasia123"}}},
		"enter_world_res": {Id: 9, Body: &Packet_EnterWorldRes{EnterWorldRes: &EnterWorldRes{
			Character: &Character{CharId: 123456789012, Slot: 2, Name: "Galih Satu", Gender: "m", HairStyle: "jabrik", HairColor: "kayu",
				JobId: "fledgling", BaseLevel: 5, JobLevel: 1, Hp: 120, HpMax: 120, Sp: 24, SpMax: 24, Map: "valcrest", X: 36, Y: 36, LastPlayed: 1781000000},
			Progress: &Progress{BaseLevel: 5, Int: -5, Zel: 1 << 40, JobId: "fledgling", ExtraJson: `{"nama":"Zoë"}`,
				Skills: []*Count{{Id: "fl_basic_training", Amount: 2}, {Id: "fl_lie_still", Amount: 0}},
				Items:  []*ItemStack{{ItemId: "red_potion", Amount: 12}, {ItemId: "dagger", Amount: 1, EquippedSlot: "tangan_kanan"}}},
			EntityId: 42, TickHz: 20,
			Nearby: []*Entity{{Id: 77, Name: "Galih Dua", JobId: "vanguard", Gender: "f", HairStyle: "bob", HairColor: "madu", BaseLevel: 9, X: 40, Y: 41,
				Path: []*Cell{{X: 41, Y: 41}}}},
		}}},
		"entity_move": {Body: &Packet_EntityMove{EntityMove: &EntityMove{Id: 77, X: 36, Y: 40, Path: []*Cell{{X: 37, Y: 40}, {X: 38, Y: 41}}, ServerMs: 4000000000}}},
		"leave_world_req": {Id: 3, Body: &Packet_LeaveWorldReq{LeaveWorldReq: &LeaveWorldReq{}}},
		"move_reject":     {Body: &Packet_MoveReject{MoveReject: &MoveReject{Seq: 9, Reason: "blocked", X: -1, Y: 4}}},
		"ping":            {Id: 11, Body: &Packet_Ping{Ping: &Ping{ClientMs: 123456}}},
	}
}

func TestGoldenWire(t *testing.T) {
	got := map[string]string{}
	for name, p := range goldenPackets() {
		b, err := proto.MarshalOptions{Deterministic: true}.Marshal(p)
		if err != nil {
			t.Fatal(err)
		}
		got[name] = hex.EncodeToString(b)
	}
	if os.Getenv("UPDATE_GOLDEN") != "" {
		out, _ := json.MarshalIndent(got, "", "\t")
		if err := os.WriteFile(goldenPath, out, 0o644); err != nil {
			t.Fatal(err)
		}
		return
	}
	raw, err := os.ReadFile(goldenPath)
	if err != nil {
		t.Fatalf("no golden file (run with UPDATE_GOLDEN=1): %v", err)
	}
	var want map[string]string
	if err := json.Unmarshal(raw, &want); err != nil {
		t.Fatal(err)
	}
	for name, h := range got {
		if want[name] != h {
			t.Errorf("%s: the wire bytes changed.\n got %s\nwant %s", name, h, want[name])
		}
		b, _ := hex.DecodeString(want[name])
		var back Packet
		if err := proto.Unmarshal(b, &back); err != nil || !proto.Equal(&back, goldenPackets()[name]) {
			t.Errorf("%s does not decode back to the packet (%v)", name, err)
		}
	}
}
