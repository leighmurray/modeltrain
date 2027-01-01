extends RefCounted
## The track plan: edges are curves sampled at even steps, joined end to end.
## Where an end has two ways on, there is a set of points. A lifted edge leaves a null behind,
## so that every other edge keeps its number.

const GRAIN := 0.25
const STEEPEST := 0.042     # one in twenty-four
const CLEARANCE := 6.4       # from one line up to another that crosses over it
const CELL := 4.0

# each { "pts": PackedVector2Array, "len": float, "laid": laid in the game, "up": how high each point is
# above the usual level, or empty if all of it is flat, "span": 1 where a bridge carries it, 2 in a tunnel, or empty }
var edges: Array = []
var links := {}            # Vector2i(edge, end) -> Array of Vector2i(edge, end)
var points := {}           # Vector2i(edge, end) -> 0 or 1, the way the points are set
var rail_top := 0.8
var rims: Array = []       # middles of the turntables, whose edges need no buffer stops
var grid := {}             # Vector2i cell -> Array of [edge, point]


func _init(data: Dictionary = {}) -> void:
	if data.is_empty():
		return
	rail_top = data.rail_top
	for flat in data.edges:
		var pts := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			pts.append(Vector2(flat[i], flat[i + 1]))
		add_edge(pts, false)
	for row in data.links:
		var from := Vector2i(int(row[0][0]), int(row[0][1]))
		for x in row[1]:
			if not Vector2i(int(x[0]), int(x[1])) in links[from]:
				links[from].append(Vector2i(int(x[0]), int(x[1])))
	refresh()


static func measure(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l


static func even(pts: PackedVector2Array) -> PackedVector2Array:
	var l := measure(pts)
	var n := maxi(2, roundi(l / GRAIN))
	var out := PackedVector2Array([pts[0]])
	var i := 0
	var gone := 0.0
	for k in range(1, n):
		var want := l * k / n
		while i < pts.size() - 2 and gone + pts[i].distance_to(pts[i + 1]) < want:
			gone += pts[i].distance_to(pts[i + 1])
			i += 1
		out.append(pts[i].lerp(pts[i + 1], (want - gone) / maxf(pts[i].distance_to(pts[i + 1]), 0.00001)))
	out.append(pts[-1])
	return out


func to_dict() -> Dictionary:
	return {"edges": edges.map(func(e): return e.duplicate(true) if e else null), "links": links.duplicate(true), "points": points.duplicate()}


func from_dict(d: Dictionary) -> void:
	edges = d.edges.map(func(e): return e.duplicate(true) if e else null)
	for e in edges:
		if e and not e.has("up"):        # from before there were hills to climb
			e.up = PackedFloat32Array()
			e.span = PackedByteArray()
	links = d.links.duplicate(true)
	points = d.points.duplicate()
	refresh()


func alive() -> Array:
	return range(edges.size()).filter(func(i): return edges[i] != null)


# --- running over it ------------------------------------------------------

func at(edge: int, dist: float) -> Vector2:
	var e: Dictionary = edges[edge]
	var f: float = clampf(dist / e.len, 0.0, 1.0) * (e.pts.size() - 1)
	var i := mini(int(f), e.pts.size() - 2)
	return e.pts[i].lerp(e.pts[i + 1], f - i)


## How high the track is here, above the usual level.
func up(edge: int, dist: float) -> float:
	var e: Dictionary = edges[edge]
	if e.up.is_empty():
		return 0.0
	var f: float = clampf(dist / e.len, 0.0, 1.0) * (e.up.size() - 1)
	var i := mini(int(f), e.up.size() - 2)
	return lerpf(e.up[i], e.up[i + 1], f - i)


## How steeply it climbs along the edge.
func grade(edge: int, dist: float) -> float:
	return 0.0 if edges[edge].up.is_empty() else (up(edge, dist + 1.0) - up(edge, dist - 1.0)) / 2.0


func end_up(end: Vector2i) -> float:
	return up(end.x, 0.0 if end.y == 0 else edges[end.x].len)


## Is it on a bridge here?
func bridged(edge: int, dist: float) -> bool:
	var e: Dictionary = edges[edge]
	return not e.span.is_empty() and e.span[clampi(roundi(dist / e.len * (e.span.size() - 1)), 0, e.span.size() - 1)] == 1


## What carries the track here: 0 the ground, 1 a bridge, 2 a tunnel.
func way(edge: int, dist: float) -> int:
	var e: Dictionary = edges[edge]
	return 0 if e.span.is_empty() else e.span[clampi(roundi(dist / e.len * (e.span.size() - 1)), 0, e.span.size() - 1)]


func heading(edge: int, dist: float) -> Vector2:
	return (at(edge, dist + 0.3) - at(edge, dist - 0.3)).normalized()


func end_pos(end: Vector2i) -> Vector2:
	return at(end.x, 0.0 if end.y == 0 else edges[end.x].len)


## Direction a train is going as it runs off this end.
func end_heading(end: Vector2i) -> Vector2:
	var p: PackedVector2Array = edges[end.x].pts
	return (p[0] - p[2]).normalized() if end.y == 0 else (p[-1] - p[-3]).normalized()


## The edge end that a train runs on to when it leaves by `end`; x is -1 at a buffer stop.
func onward(end: Vector2i) -> Vector2i:
	var to: Array = links[end]
	if to.is_empty():
		return Vector2i(-1, -1)
	return to[clampi(points.get(end, 0), 0, to.size() - 1)]


## Points run through from behind are pushed over by the wheels.
func trail(from: Vector2i, to: Vector2i) -> void:
	if points.has(to):
		points[to] = links[to].find(from)


func open_ends() -> Array:
	return links.keys().filter(func(k): return links[k].is_empty() and not edges[k.x].has("bridge") and not rims.any(func(c): return absf(c.distance_to(end_pos(k)) - 9.9) < 0.3))


# --- changing it ----------------------------------------------------------

func add_edge(pts: PackedVector2Array, laid := true, ups := PackedFloat32Array(), span := PackedByteArray()) -> int:
	edges.append({"pts": pts, "len": measure(pts), "laid": laid, "up": ups, "span": span})
	var id := edges.size() - 1
	links[Vector2i(id, 0)] = []
	links[Vector2i(id, 1)] = []
	return id


func connect_ends(a: Vector2i, b: Vector2i) -> void:
	if not b in links[a]:
		links[a].append(b)
	if not a in links[b]:
		links[b].append(a)


## Cut an edge in two at a distance along it. It keeps the first part; the rest is a new edge.
func split(edge: int, dist: float) -> int:
	var e: Dictionary = edges[edge]
	var k := clampi(roundi(dist / e.len * (e.pts.size() - 1)), 3, e.pts.size() - 4)
	var id := add_edge(e.pts.slice(k), e.laid, e.up.slice(k), e.span.slice(k))
	e.pts = e.pts.slice(0, k + 1)
	e.up = e.up.slice(0, k + 1)
	e.span = e.span.slice(0, k + 1)
	e.len = measure(e.pts)
	var far := Vector2i(edge, 1)
	var new_far := Vector2i(id, 1)
	links[new_far] = links[far]
	for other in links[new_far]:
		var row: Array = links[other]
		row[row.find(far)] = new_far
	if points.has(far):
		points[new_far] = points[far]
		points.erase(far)
	links[far] = []
	connect_ends(far, Vector2i(id, 0))
	refresh()
	return id


func remove(edge: int) -> void:
	for end in [Vector2i(edge, 0), Vector2i(edge, 1)]:
		for other in links[end]:
			if other.x != edge:
				links[other].erase(end)
		links.erase(end)
	edges[edge] = null
	refresh()


## Work out where the points are, and index the track for quick searches.
func refresh() -> void:
	for end in links:
		if links[end].size() > 1:
			if not points.has(end):
				points[end] = 0
		else:
			points.erase(end)
	for end in points.keys():
		if not links.has(end):
			points.erase(end)
	grid.clear()
	for e in alive():
		if edges[e].has("bridge"):
			continue      # it moves about, and nothing may be joined to the middle of it
		var p: PackedVector2Array = edges[e].pts
		for i in range(0, p.size(), 2):
			var c := Vector2i((p[i] / CELL).floor())
			if not grid.has(c):
				grid[c] = []
			grid[c].append([e, i])


## Nearest track to a place: [distance, edge, distance along it, position], or [] beyond `reach`.
## `below` leaves out edges numbered that or higher; `but` leaves out one edge. Given a `level`, track
## more than `slack` above or below it is left out too.
func nearest(p: Vector2, reach := 4.0, below := 1 << 30, but := -1, level := INF, slack := 3.0) -> Array:
	var best := reach * reach
	var hit := []
	var c := Vector2i((p / CELL).floor())
	var r := ceili(reach / CELL)
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			for row in grid.get(Vector2i(x, y), []):
				if row[0] >= below or row[0] == but:
					continue
				if level != INF:
					var ups: PackedFloat32Array = edges[row[0]].up
					if absf((0.0 if ups.is_empty() else ups[row[1]]) - level) > slack:
						continue
				var d := p.distance_squared_to(edges[row[0]].pts[row[1]])
				if d < best:
					best = d
					hit = row
	if hit.is_empty():
		return []
	# refine between the samples
	var e: Dictionary = edges[hit[0]]
	var along := 0.0
	var spot: Vector2 = e.pts[hit[1]]
	var least := INF
	for i in range(maxi(hit[1] - 2, 0), mini(hit[1] + 2, e.pts.size() - 1)):
		var q := Geometry2D.get_closest_point_to_segment(p, e.pts[i], e.pts[i + 1])
		var d := p.distance_to(q)
		if d < least:
			least = d
			spot = q
			along = (i + e.pts[i].distance_to(q) / maxf(e.pts[i].distance_to(e.pts[i + 1]), 0.0001)) * e.len / (e.pts.size() - 1)
	return [least, hit[0], along, spot]


# --- climbing -------------------------------------------------------------

## Heights for a piece of track from one level to another: a steady climb, eased in and out.
## `marks` are [distance, height] in order; before the first and after the last it is level.
static func climb(pts: PackedVector2Array, marks: Array) -> PackedFloat32Array:
	var l := measure(pts)
	var out := PackedFloat32Array()
	const EASE := 7.0
	for i in pts.size():
		var d := l * i / (pts.size() - 1)
		var sum := 0.0
		for k in range(-4, 5):
			sum += _mark(marks, d + minf(EASE, minf(d, l - d)) * k / 4.0)
		out.append(sum / 9.0)
	return out


static func _mark(marks: Array, d: float) -> float:
	if d <= marks[0][0]:
		return marks[0][1]
	for i in marks.size() - 1:
		if d <= marks[i + 1][0]:
			return lerpf(marks[i][1], marks[i + 1][1], (d - marks[i][0]) / maxf(marks[i + 1][0] - marks[i][0], 0.001))
	return marks[-1][1]


static func steepest(ups: PackedFloat32Array, l: float) -> float:
	var most := 0.0
	for i in range(0, ups.size() - 4, 2):
		most = maxf(most, absf(ups[i + 4] - ups[i]) / (4.0 * l / (ups.size() - 1)))
	return most


# --- drawing curves -------------------------------------------------------

static func arc(a: Vector2, h: Vector2, b: Vector2) -> PackedVector2Array:
	var v := b - a
	var side := h.cross(v)
	var out := PackedVector2Array()
	if absf(side) < 0.02 * v.length():
		var n := maxi(2, int(v.length()))
		for i in n + 1:
			out.append(a.lerp(b, float(i) / n))
		return out
	var r := v.length_squared() / (2.0 * side)          # signed: positive bends towards +90 degrees
	var c := a + h.rotated(PI / 2.0) * r
	var sweep := (a - c).angle_to(b - c)
	if r > 0.0 and sweep < 0.0:
		sweep += TAU
	if r < 0.0 and sweep > 0.0:
		sweep -= TAU
	var n := maxi(3, int(absf(sweep * r) / 0.6))
	for i in n + 1:
		out.append(c + (a - c).rotated(sweep * i / n))
	return out


## A smooth run from a to b. Headings may be zero when that end is free.
static func curve(a: Vector2, ha: Vector2, b: Vector2, hb: Vector2) -> PackedVector2Array:
	if ha == Vector2.ZERO and hb == Vector2.ZERO:
		return arc(a, (b - a).normalized(), b)
	if hb == Vector2.ZERO:
		return arc(a, ha, b)
	if ha == Vector2.ZERO:
		var back := arc(b, -hb, a)
		back.reverse()
		return back
	# Two arcs meeting smoothly half way.
	var v := b - a
	var t := ha + hb
	var den := 2.0 * (1.0 - ha.dot(hb))
	var d := 0.0
	if absf(den) < 0.0001:
		var k := v.dot(hb)
		if absf(k) < 0.0001:
			return PackedVector2Array()
		d = v.length_squared() / (4.0 * k)
	else:
		var vt := v.dot(t)
		d = (-vt + sqrt(maxf(vt * vt + den * v.length_squared(), 0.0))) / den
	if d <= 0.0:
		return PackedVector2Array()
	var m := (a + ha * d + b - hb * d) / 2.0
	var first := arc(a, ha, m)
	var second := arc(b, -hb, m)
	second.reverse()
	first.append_array(second.slice(1))
	return first


## Tightest radius along some evenly sampled points.
static func tightest(pts: PackedVector2Array) -> float:
	var least := INF
	for i in range(4, pts.size() - 4, 2):
		var turn := absf((pts[i] - pts[i - 4]).angle_to(pts[i + 4] - pts[i]))
		if turn > 0.0005:
			least = minf(least, pts[i].distance_to(pts[i - 4]) / turn)
	return least
