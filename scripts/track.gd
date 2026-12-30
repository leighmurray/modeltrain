extends RefCounted
## The track plan: edges are curves sampled at even steps, joined end to end.
## Where an end has two ways on, there is a set of points.

var edges: Array = []      # each { "pts": PackedVector2Array, "len": float }
var links := {}            # Vector2i(edge, end) -> Array of Vector2i(edge, end)
var points := {}           # Vector2i(edge, end) -> 0 or 1, the way the points are set
var rail_top := 0.8


func _init(data: Dictionary) -> void:
	rail_top = data.rail_top
	for flat in data.edges:
		var pts := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			pts.append(Vector2(flat[i], flat[i + 1]))
		var l := 0.0
		for i in pts.size() - 1:
			l += pts[i].distance_to(pts[i + 1])
		edges.append({"pts": pts, "len": l})
	for row in data.links:
		var to := []
		for x in row[1]:
			to.append(Vector2i(int(x[0]), int(x[1])))
		var from := Vector2i(int(row[0][0]), int(row[0][1]))
		links[from] = to
		if to.size() > 1:
			points[from] = 0


func at(edge: int, dist: float) -> Vector2:
	var e: Dictionary = edges[edge]
	var f: float = clampf(dist / e.len, 0.0, 1.0) * (e.pts.size() - 1)
	var i := mini(int(f), e.pts.size() - 2)
	return e.pts[i].lerp(e.pts[i + 1], f - i)


func end_pos(end: Vector2i) -> Vector2:
	return at(end.x, 0.0 if end.y == 0 else edges[end.x].len)


## The edge end that a train runs on to when it leaves by `end`; x is -1 at a buffer stop.
func onward(end: Vector2i) -> Vector2i:
	var to: Array = links[end]
	if to.is_empty():
		return Vector2i(-1, -1)
	return to[points.get(end, 0)]


## Points run through from behind are pushed over by the wheels.
func trail(from: Vector2i, to: Vector2i) -> void:
	if points.has(to):
		points[to] = links[to].find(from)
