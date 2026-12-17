// Package gamedata loads the design data the server needs (maps, jobs, hair, realms) from the game's JSON files.
package gamedata

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
)

type Cell struct{ X, Y int }

type Warp struct {
	ID      string
	Cells   []Cell
	To      string
	ToCell  Cell
	Enabled bool
}

type Map struct {
	ID              string
	Name            string
	W, H            int
	Walk            []bool // y*W + x; true = a character may stand there
	Warps           []Warp
	Spawns          []Cell
	SavePoint       Cell
	TeleportAllowed bool
}

func (m *Map) InBounds(c Cell) bool { return c.X >= 0 && c.Y >= 0 && c.X < m.W && c.Y < m.H }
func (m *Map) Walkable(c Cell) bool { return m.InBounds(c) && m.Walk[c.Y*m.W+c.X] }

type Realm struct {
	ID               string
	Name             string
	Region           string
	Status           string
	Capacity         int
	MaintenanceUntil string
}

type Data struct {
	Maps       map[string]*Map
	Jobs       map[string]bool
	Skills     map[string]bool
	Items      map[string]bool
	HairColors map[string]bool
	Realms     []Realm
}

var MapIDs = []string{"valcrest", "padang_embun", "hutan_getah", "lereng_sabak", "saluran_1", "saluran_2"}

// Hair styles per gender, the same ids as CharacterLook.STYLES in the Godot client.
var HairStyles = map[string][]string{
	"m": {"jabrik", "mangkok", "belah", "ikat"},
	"f": {"lurus", "bob", "kuncirdua", "kuda"},
}

func (d *Data) ValidLook(gender, style, color string) bool {
	styles, ok := HairStyles[gender]
	if !ok || !d.HairColors[color] {
		return false
	}
	for _, s := range styles {
		if s == style {
			return true
		}
	}
	return false
}

func (d *Data) Realm(id string) (Realm, bool) {
	for _, r := range d.Realms {
		if r.ID == id {
			return r, true
		}
	}
	return Realm{}, false
}

func readJSON(path string, v any) error {
	b, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	return json.Unmarshal(b, v)
}

// Load reads data/maps/*.json, data/skills/index.json, data/servers.json and the hair colour list under root.
func Load(root string) (*Data, error) {
	d := &Data{Maps: map[string]*Map{}, Jobs: map[string]bool{}, Skills: map[string]bool{}, Items: map[string]bool{}, HairColors: map[string]bool{}}
	for _, id := range MapIDs {
		m, err := loadMap(filepath.Join(root, "data", "maps", id+".json"))
		if err != nil {
			return nil, fmt.Errorf("map %s: %w", id, err)
		}
		d.Maps[id] = m
	}
	var idx struct {
		Jobs []struct {
			Job string `json:"job"`
		} `json:"jobs"`
	}
	if err := readJSON(filepath.Join(root, "data", "skills", "index.json"), &idx); err != nil {
		return nil, fmt.Errorf("jobs: %w", err)
	}
	for _, j := range idx.Jobs {
		d.Jobs[j.Job] = true
	}
	var skills, items map[string]json.RawMessage
	if err := readJSON(filepath.Join(root, "data", "skills", "skills_all.json"), &skills); err != nil {
		return nil, fmt.Errorf("skills: %w", err)
	}
	for id := range skills {
		d.Skills[id] = true
	}
	if err := readJSON(filepath.Join(root, "data", "items.json"), &items); err != nil {
		return nil, fmt.Errorf("items: %w", err)
	}
	for id := range items {
		d.Items[id] = true
	}
	var hair struct {
		Colors []struct {
			ID string `json:"id"`
		} `json:"colors"`
	}
	if err := readJSON(filepath.Join(root, "ui", "pregame", "hair", "hair_colors.json"), &hair); err != nil {
		return nil, fmt.Errorf("hair colours: %w", err)
	}
	for _, c := range hair.Colors {
		d.HairColors[c.ID] = true
	}
	var rs struct {
		Servers []struct {
			ID               string `json:"id"`
			Name             string `json:"name"`
			Region           string `json:"region"`
			Status           string `json:"status"`
			Capacity         int    `json:"capacity"`
			MaintenanceUntil string `json:"maintenance_until"`
		} `json:"servers"`
	}
	if err := readJSON(filepath.Join(root, "data", "servers.json"), &rs); err != nil {
		return nil, fmt.Errorf("servers: %w", err)
	}
	for _, s := range rs.Servers {
		d.Realms = append(d.Realms, Realm{s.ID, s.Name, s.Region, s.Status, s.Capacity, s.MaintenanceUntil})
	}
	if len(d.Realms) == 0 || len(d.Jobs) == 0 || len(d.HairColors) == 0 {
		return nil, fmt.Errorf("design data is empty (root %q)", root)
	}
	return d, nil
}

func loadMap(path string) (*Map, error) {
	var raw struct {
		ID        string `json:"id"`
		Name      string `json:"name"`
		Size      [2]int `json:"size"`
		Collision struct {
			Rows []string `json:"rows"`
		} `json:"collision"`
		Warps []struct {
			ID      string   `json:"id"`
			Cells   [][2]int `json:"cells"`
			To      string   `json:"to"`
			ToCell  [2]int   `json:"to_cell"`
			Enabled bool     `json:"enabled"`
		} `json:"warps"`
		PlayerSpawns    [][2]int `json:"player_spawns"`
		SavePoint       [2]int   `json:"save_point"`
		TeleportAllowed bool     `json:"teleport_allowed"`
	}
	if err := readJSON(path, &raw); err != nil {
		return nil, err
	}
	m := &Map{ID: raw.ID, Name: raw.Name, W: raw.Size[0], H: raw.Size[1], SavePoint: Cell{raw.SavePoint[0], raw.SavePoint[1]}, TeleportAllowed: raw.TeleportAllowed}
	if len(raw.Collision.Rows) != m.H {
		return nil, fmt.Errorf("collision has %d rows, size says %d", len(raw.Collision.Rows), m.H)
	}
	m.Walk = make([]bool, m.W*m.H)
	for y, row := range raw.Collision.Rows {
		if len(row) != m.W {
			return nil, fmt.Errorf("collision row %d is %d wide, size says %d", y, len(row), m.W)
		}
		for x := 0; x < m.W; x++ {
			m.Walk[y*m.W+x] = row[x] == '.'
		}
	}
	for _, w := range raw.Warps {
		warp := Warp{ID: w.ID, To: w.To, ToCell: Cell{w.ToCell[0], w.ToCell[1]}, Enabled: w.Enabled}
		for _, c := range w.Cells {
			warp.Cells = append(warp.Cells, Cell{c[0], c[1]})
		}
		m.Warps = append(m.Warps, warp)
	}
	for _, s := range raw.PlayerSpawns {
		m.Spawns = append(m.Spawns, Cell{s[0], s[1]})
	}
	if len(m.Spawns) == 0 {
		return nil, fmt.Errorf("no player_spawns")
	}
	return m, nil
}
