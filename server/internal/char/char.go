// Package char is the char server: the character list, creating and deleting characters, and saving what the
// database keeps about them (progress, skills, items, position). Like login it only needs the database.
package char

import (
	"context"
	"encoding/json"
	"errors"
	"math/rand"
	"regexp"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"eterna/server/internal/gamedata"
	"eterna/server/internal/pb"
	"eterna/server/internal/world"
)

type CodeError string

func (e CodeError) Error() string { return string(e) }

const (
	ErrInvalid      = CodeError("invalid")
	ErrInvalidName  = CodeError("invalid_name")
	ErrReservedName = CodeError("reserved_name")
	ErrTakenName    = CodeError("taken_name")
	ErrSlotUsed     = CodeError("slot_used")
	ErrNameMismatch = CodeError("name_mismatch")
	ErrNotFound     = CodeError("invalid")
	ErrBadProgress  = CodeError("invalid")
)

const (
	Slots   = 5
	NameMin = 4
	NameMax = 16
	// What a new character has before the client sends its first progress.
	StartHP, StartSP = 120, 24
	StartMap         = "valcrest"
	MaxStat          = 99
	MaxLevel         = 99
	MaxJobLevel      = 10
	MaxZel           = 999999999
)

var (
	nameRule = regexp.MustCompile(`^[A-Za-z0-9]+( [A-Za-z0-9]+)*$`)
	idRule   = regexp.MustCompile(`^[a-z0-9_]{1,48}$`)
	reserved = map[string]bool{"admin": true, "gm": true, "moderator": true, "eterna": true, "system": true}
)

type Character struct {
	ID            int64
	AccountID     int64
	ServerID      string
	Slot          int
	Name          string
	Gender        string
	HairStyle     string
	HairColor     string
	Job           string
	BaseLevel     int
	JobLevel      int
	HP, HPMax     int
	SP, SPMax     int
	Map           string
	X, Y          int
	SaveMap       string
	SaveX, SaveY  int
	ProgressSaved bool
	LastPlayed    time.Time
}

func (c Character) Proto() *pb.Character {
	return &pb.Character{CharId: c.ID, Slot: int32(c.Slot), Name: c.Name, Gender: c.Gender, HairStyle: c.HairStyle, HairColor: c.HairColor,
		JobId: c.Job, BaseLevel: int32(c.BaseLevel), JobLevel: int32(c.JobLevel), Hp: int32(c.HP), HpMax: int32(c.HPMax),
		Sp: int32(c.SP), SpMax: int32(c.SPMax), Map: c.Map, X: int32(c.X), Y: int32(c.Y), LastPlayed: c.LastPlayed.Unix()}
}

type Service struct {
	pool *pgxpool.Pool
	data *gamedata.Data
}

func New(pool *pgxpool.Pool, data *gamedata.Data) *Service { return &Service{pool: pool, data: data} }

const cols = `id, account_id, server_id, slot, name, gender, hair_style, hair_color, job, base_level, job_level,
	hp, hp_max, sp, sp_max, map, x, y, save_map, save_x, save_y, progress_saved, last_played`

func scan(row pgx.Row) (Character, error) {
	var c Character
	err := row.Scan(&c.ID, &c.AccountID, &c.ServerID, &c.Slot, &c.Name, &c.Gender, &c.HairStyle, &c.HairColor, &c.Job, &c.BaseLevel, &c.JobLevel,
		&c.HP, &c.HPMax, &c.SP, &c.SPMax, &c.Map, &c.X, &c.Y, &c.SaveMap, &c.SaveX, &c.SaveY, &c.ProgressSaved, &c.LastPlayed)
	return c, err
}

func (s *Service) List(ctx context.Context, accountID int64, serverID string) ([]Character, error) {
	rows, err := s.pool.Query(ctx, `SELECT `+cols+` FROM characters WHERE account_id=$1 AND server_id=$2 ORDER BY slot`, accountID, serverID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Character
	for rows.Next() {
		c, err := scan(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

// Counts is how many characters the account has on each server.
func (s *Service) Counts(ctx context.Context, accountID int64) (map[string]int, error) {
	rows, err := s.pool.Query(ctx, `SELECT server_id, count(*) FROM characters WHERE account_id=$1 GROUP BY server_id`, accountID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]int{}
	for rows.Next() {
		var id string
		var n int
		if err := rows.Scan(&id, &n); err != nil {
			return nil, err
		}
		out[id] = n
	}
	return out, rows.Err()
}

func (s *Service) Get(ctx context.Context, accountID int64, serverID string, charID int64) (Character, error) {
	c, err := scan(s.pool.QueryRow(ctx, `SELECT `+cols+` FROM characters WHERE id=$1 AND account_id=$2 AND server_id=$3`, charID, accountID, serverID))
	if errors.Is(err, pgx.ErrNoRows) {
		return Character{}, ErrNotFound
	}
	return c, err
}

func NameProblem(name string) error {
	if len(name) < NameMin || len(name) > NameMax || !nameRule.MatchString(name) {
		return ErrInvalidName
	}
	if reserved[strings.ToLower(name)] {
		return ErrReservedName
	}
	return nil
}

func (s *Service) CheckName(ctx context.Context, serverID, name string) error {
	if _, ok := s.data.Realm(serverID); !ok {
		return ErrInvalid
	}
	if err := NameProblem(name); err != nil {
		return err
	}
	var taken bool
	if err := s.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM characters WHERE server_id=$1 AND lower(name)=lower($2))`, serverID, name).Scan(&taken); err != nil {
		return err
	}
	if taken {
		return ErrTakenName
	}
	return nil
}

func (s *Service) Create(ctx context.Context, accountID int64, serverID string, slot int, name, gender, style, color string) (Character, error) {
	if _, ok := s.data.Realm(serverID); !ok || slot < 0 || slot >= Slots || !s.data.ValidLook(gender, style, color) {
		return Character{}, ErrInvalid
	}
	if err := NameProblem(name); err != nil {
		return Character{}, err
	}
	spawns := s.data.Maps[StartMap].Spawns
	at := spawns[rand.Intn(len(spawns))]
	sp := s.data.Maps[StartMap].SavePoint
	row := s.pool.QueryRow(ctx, `INSERT INTO characters(account_id, server_id, slot, name, gender, hair_style, hair_color, map, x, y, save_map, save_x, save_y, hp, hp_max, sp, sp_max)
		VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$8,$11,$12,$13,$13,$14,$14) RETURNING `+cols,
		accountID, serverID, slot, name, gender, style, color, StartMap, at.X, at.Y, sp.X, sp.Y, StartHP, StartSP)
	c, err := scan(row)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" {
		if strings.Contains(pgErr.ConstraintName, "name") {
			return Character{}, ErrTakenName
		}
		return Character{}, ErrSlotUsed
	}
	return c, err
}

// Delete removes the character after the typed name matched, with its skills and items.
func (s *Service) Delete(ctx context.Context, accountID int64, serverID string, charID int64, typedName string) error {
	c, err := s.Get(ctx, accountID, serverID, charID)
	if err != nil {
		return err
	}
	if c.Name != typedName {
		return ErrNameMismatch
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	if _, err := tx.Exec(ctx, `DELETE FROM items WHERE owner_type='char' AND owner_id=$1`, charID); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `DELETE FROM characters WHERE id=$1`, charID); err != nil { // skills go by cascade
		return err
	}
	return tx.Commit(ctx)
}

// LoadProgress is what the client gets back on entering the world; nil when it never saved (a new character).
func (s *Service) LoadProgress(ctx context.Context, charID int64) (*pb.Progress, error) {
	var (
		p     pb.Progress
		saved bool
		extra []byte
	)
	err := s.pool.QueryRow(ctx, `SELECT progress_saved, job, base_level, job_level, base_exp, job_exp, str, agi, vit, "int", dex, luk,
		stat_points, skill_points, zel, hp, sp, hp_max, sp_max, save_map, save_x, save_y, extra FROM characters WHERE id=$1`, charID).
		Scan(&saved, &p.JobId, &p.BaseLevel, &p.JobLevel, &p.BaseExp, &p.JobExp, &p.Str, &p.Agi, &p.Vit, &p.Int, &p.Dex, &p.Luk,
			&p.StatPoints, &p.SkillPoints, &p.Zel, &p.Hp, &p.Sp, &p.HpMax, &p.SpMax, &p.SaveMap, &p.SaveX, &p.SaveY, &extra)
	if err != nil {
		return nil, err
	}
	if !saved {
		return nil, nil
	}
	p.ExtraJson = string(extra)
	rows, err := s.pool.Query(ctx, `SELECT skill_id, level FROM character_skills WHERE character_id=$1 ORDER BY skill_id`, charID)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var c pb.Count
		if err := rows.Scan(&c.Id, &c.Amount); err != nil {
			rows.Close()
			return nil, err
		}
		p.Skills = append(p.Skills, &c)
	}
	rows.Close()
	rows, err = s.pool.Query(ctx, `SELECT item_def_id, amount, COALESCE(equipped_slot,''), refine FROM items WHERE owner_type='char' AND owner_id=$1 ORDER BY id`, charID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var it pb.ItemStack
		if err := rows.Scan(&it.ItemId, &it.Amount, &it.EquippedSlot, &it.Refine); err != nil {
			return nil, err
		}
		p.Items = append(p.Items, &it)
	}
	return &p, rows.Err()
}

func clamp(v, lo, hi int32) int32 {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

// Sanitize makes a client's progress safe to store: ids must exist in the design data, numbers are clamped.
// It returns a copy; it never trusts what came in.
func (s *Service) Sanitize(in *pb.Progress) (*pb.Progress, error) {
	if in == nil {
		return nil, ErrBadProgress
	}
	if !s.data.Jobs[in.JobId] {
		return nil, ErrBadProgress
	}
	out := &pb.Progress{
		BaseLevel: clamp(in.BaseLevel, 1, MaxLevel), JobLevel: clamp(in.JobLevel, 1, MaxJobLevel),
		BaseExp: max64(in.BaseExp, 0), JobExp: max64(in.JobExp, 0),
		Str: clamp(in.Str, 1, MaxStat), Agi: clamp(in.Agi, 1, MaxStat), Vit: clamp(in.Vit, 1, MaxStat),
		Int: clamp(in.Int, 1, MaxStat), Dex: clamp(in.Dex, 1, MaxStat), Luk: clamp(in.Luk, 1, MaxStat),
		StatPoints: clamp(in.StatPoints, 0, 100000), SkillPoints: clamp(in.SkillPoints, 0, 100000),
		Zel:   min64(max64(in.Zel, 0), MaxZel),
		HpMax: clamp(in.HpMax, 1, 1000000), SpMax: clamp(in.SpMax, 0, 1000000), JobId: in.JobId,
	}
	out.Hp = clamp(in.Hp, 0, out.HpMax)
	out.Sp = clamp(in.Sp, 0, out.SpMax)
	if m := s.data.Maps[in.SaveMap]; m != nil && m.Walkable(gamedata.Cell{X: int(in.SaveX), Y: int(in.SaveY)}) {
		out.SaveMap, out.SaveX, out.SaveY = in.SaveMap, in.SaveX, in.SaveY
	}
	if len(in.Skills) > 300 || len(in.Items) > 600 || len(in.ExtraJson) > 256*1024 {
		return nil, ErrBadProgress
	}
	for _, sk := range in.Skills {
		if !idRule.MatchString(sk.Id) || !s.data.Skills[sk.Id] {
			continue
		}
		if sk.Amount > 0 {
			out.Skills = append(out.Skills, &pb.Count{Id: sk.Id, Amount: clamp(sk.Amount, 0, 20)})
		}
	}
	for _, it := range in.Items {
		if !s.data.Items[it.ItemId] || it.Amount <= 0 {
			continue
		}
		slot := it.EquippedSlot
		if slot != "" && !idRule.MatchString(slot) {
			slot = ""
		}
		out.Items = append(out.Items, &pb.ItemStack{ItemId: it.ItemId, Amount: clamp(it.Amount, 1, 999999), EquippedSlot: slot, Refine: clamp(it.Refine, 0, 20)})
	}
	if in.ExtraJson != "" {
		var probe map[string]any
		if err := json.Unmarshal([]byte(in.ExtraJson), &probe); err != nil {
			return nil, ErrBadProgress
		}
		out.ExtraJson = in.ExtraJson
	} else {
		out.ExtraJson = "{}"
	}
	return out, nil
}

func max64(a, b int64) int64 {
	if a > b {
		return a
	}
	return b
}
func min64(a, b int64) int64 {
	if a < b {
		return a
	}
	return b
}

// SaveProgress stores sanitized progress: the character row, its skills and its items, in one transaction.
func (s *Service) SaveProgress(ctx context.Context, charID int64, in *pb.Progress) error {
	p, err := s.Sanitize(in)
	if err != nil {
		return err
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	tag, err := tx.Exec(ctx, `UPDATE characters SET job=$2, base_level=$3, job_level=$4, base_exp=$5, job_exp=$6,
		str=$7, agi=$8, vit=$9, "int"=$10, dex=$11, luk=$12, stat_points=$13, skill_points=$14, zel=$15,
		hp=$16, sp=$17, hp_max=$18, sp_max=$19, extra=$20::jsonb, progress_saved=true,
		save_map = CASE WHEN $21 <> '' THEN $21 ELSE save_map END,
		save_x = CASE WHEN $21 <> '' THEN $22 ELSE save_x END,
		save_y = CASE WHEN $21 <> '' THEN $23 ELSE save_y END
		WHERE id=$1`,
		charID, p.JobId, p.BaseLevel, p.JobLevel, p.BaseExp, p.JobExp, p.Str, p.Agi, p.Vit, p.Int, p.Dex, p.Luk,
		p.StatPoints, p.SkillPoints, p.Zel, p.Hp, p.Sp, p.HpMax, p.SpMax, p.ExtraJson, p.SaveMap, p.SaveX, p.SaveY)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	if _, err := tx.Exec(ctx, `DELETE FROM character_skills WHERE character_id=$1`, charID); err != nil {
		return err
	}
	for _, sk := range p.Skills {
		if _, err := tx.Exec(ctx, `INSERT INTO character_skills(character_id, skill_id, level) VALUES($1,$2,$3)`, charID, sk.Id, sk.Amount); err != nil {
			return err
		}
	}
	if _, err := tx.Exec(ctx, `DELETE FROM items WHERE owner_type='char' AND owner_id=$1`, charID); err != nil {
		return err
	}
	for _, it := range p.Items {
		if _, err := tx.Exec(ctx, `INSERT INTO items(owner_type, owner_id, item_def_id, amount, refine, equipped_slot) VALUES('char',$1,$2,$3,$4,NULLIF($5,''))`,
			charID, it.ItemId, it.Amount, it.Refine, it.EquippedSlot); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}

// SavePosition remembers where a character stands (on logout, a map change, and the periodic save).
func (s *Service) SavePosition(ctx context.Context, p world.Position) error {
	_, err := s.pool.Exec(ctx, `UPDATE characters SET map=$2, x=$3, y=$4, last_played=now() WHERE id=$1`, p.CharID, p.Map, p.X, p.Y)
	return err
}

// SavePositions saves many in one go (the 5 minute save of everyone online).
func (s *Service) SavePositions(ctx context.Context, ps []world.Position) error {
	if len(ps) == 0 {
		return nil
	}
	batch := &pgx.Batch{}
	for _, p := range ps {
		batch.Queue(`UPDATE characters SET map=$2, x=$3, y=$4 WHERE id=$1`, p.CharID, p.Map, p.X, p.Y)
	}
	res := s.pool.SendBatch(ctx, batch)
	defer res.Close()
	for range ps {
		if _, err := res.Exec(); err != nil {
			return err
		}
	}
	return nil
}

func (s *Service) Touch(ctx context.Context, charID int64) error {
	_, err := s.pool.Exec(ctx, `UPDATE characters SET last_played=now() WHERE id=$1`, charID)
	return err
}

// PoolForTest exposes the pool to tests of other packages.
func (s *Service) PoolForTest() *pgxpool.Pool { return s.pool }
