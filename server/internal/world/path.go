package world

import (
	"container/heap"
	"math"

	"eterna/server/internal/gamedata"
)

// Walking speed, the same numbers as Unit.ms_per_tile in the client: 150 ms a straight step, 1.4x for a diagonal.
const (
	StraightStepMs = 150
	DiagonalStepMs = 210
	MaxPathLen     = 256
)

func StepDurationMs(from, to gamedata.Cell) int64 {
	if from.X != to.X && from.Y != to.Y {
		return DiagonalStepMs
	}
	return StraightStepMs
}

type node struct {
	idx int32
	f   float32
}
type openHeap []node

func (h openHeap) Len() int            { return len(h) }
func (h openHeap) Less(i, j int) bool  { return h[i].f < h[j].f }
func (h openHeap) Swap(i, j int)       { h[i], h[j] = h[j], h[i] }
func (h *openHeap) Push(x interface{}) { *h = append(*h, x.(node)) }
func (h *openHeap) Pop() interface{} {
	old := *h
	n := old[len(old)-1]
	*h = old[:len(old)-1]
	return n
}

var neighbours = [8][2]int{{0, -1}, {1, 0}, {0, 1}, {-1, 0}, {1, -1}, {1, 1}, {-1, 1}, {-1, -1}}

const sqrt2 = float32(math.Sqrt2)

// FindPath is A* on the tile grid, 8 directions, octile heuristic. A diagonal step needs both tiles it cuts past to be
// free (the client's AStarGrid2D uses DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES). The path leaves out `from`.
// nil means no way there (or farther than MaxPathLen steps).
func FindPath(m *gamedata.Map, from, to gamedata.Cell) []gamedata.Cell {
	if !m.Walkable(from) || !m.Walkable(to) {
		return nil
	}
	if from == to {
		return []gamedata.Cell{}
	}
	w := m.W
	n := m.W * m.H
	g := make([]float32, n)
	for i := range g {
		g[i] = math.MaxFloat32
	}
	parent := make([]int32, n)
	closed := make([]bool, n)
	start, goal := int32(from.Y*w+from.X), int32(to.Y*w+to.X)
	g[start] = 0
	parent[start] = -1
	h := &openHeap{{start, octile(from.X, from.Y, to.X, to.Y)}}
	for h.Len() > 0 {
		cur := heap.Pop(h).(node)
		if closed[cur.idx] {
			continue
		}
		closed[cur.idx] = true
		if cur.idx == goal {
			break
		}
		cx, cy := int(cur.idx)%w, int(cur.idx)/w
		for k, d := range neighbours {
			nx, ny := cx+d[0], cy+d[1]
			if !m.Walkable(gamedata.Cell{X: nx, Y: ny}) {
				continue
			}
			cost := float32(1)
			if k >= 4 {
				if !m.Walkable(gamedata.Cell{X: cx + d[0], Y: cy}) || !m.Walkable(gamedata.Cell{X: cx, Y: cy + d[1]}) {
					continue
				}
				cost = sqrt2
			}
			ni := int32(ny*w + nx)
			if closed[ni] {
				continue
			}
			ng := g[cur.idx] + cost
			if ng < g[ni] {
				g[ni] = ng
				parent[ni] = cur.idx
				heap.Push(h, node{ni, ng + octile(nx, ny, to.X, to.Y)})
			}
		}
	}
	if !closed[goal] {
		return nil
	}
	var rev []gamedata.Cell
	for i := goal; i != start; i = parent[i] {
		rev = append(rev, gamedata.Cell{X: int(i) % w, Y: int(i) / w})
		if len(rev) > MaxPathLen {
			return nil
		}
	}
	path := make([]gamedata.Cell, len(rev))
	for i, c := range rev {
		path[len(rev)-1-i] = c
	}
	return path
}

func octile(x0, y0, x1, y1 int) float32 {
	dx, dy := absInt(x1-x0), absInt(y1-y0)
	lo, hi := dx, dy
	if lo > hi {
		lo, hi = hi, lo
	}
	return float32(hi-lo) + sqrt2*float32(lo)
}

func absInt(a int) int {
	if a < 0 {
		return -a
	}
	return a
}
