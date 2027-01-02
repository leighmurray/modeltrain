extends Node3D
## Model Train: an HO-scale layout. One unit is one centimetre on the baseboard.

const TrackPlan = preload("res://scripts/track.gd")
const Railway = preload("res://scripts/railway.gd")
const Surfaces = preload("res://scripts/surfaces.gd")
const Sounds = preload("res://scripts/sounds.gd")
const Console = preload("res://scripts/console.gd")
const Vehicle = preload("res://scripts/vehicle.gd")
const Outline = preload("res://scripts/outline.gd")
const Terrain = preload("res://scripts/terrain.gd")
const Trackwork = preload("res://scripts/trackwork.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Builder = preload("res://scripts/builder.gd")
const Studio = preload("res://scripts/studio.gd")
const Plume = preload("res://scripts/plume.gd")
const Jobs = preload("res://scripts/jobs.gd")
const Life = preload("res://scripts/life.gd")
const Crew = preload("res://scripts/crew.gd")
const Shop = preload("res://scripts/shop.gd")
const Tidy = preload("res://scripts/tidy.gd")
const Warmup = preload("res://scripts/warmup.gd")
const Turntables = preload("res://scripts/turntables.gd")
const Boards = preload("res://scripts/boards.gd")
const Weather = preload("res://scripts/weather.gd")
const Guards = preload("res://scripts/guards.gd")
const Passengers = preload("res://scripts/passengers.gd")
const Harbour = preload("res://scripts/harbour.gd")
const Mountain = preload("res://scripts/mountain.gd")
const Alpine = preload("res://scripts/alpine.gd")
const Coast = preload("res://scripts/coast.gd")
const Tide = preload("res://scripts/tide.gd")
const Fair = preload("res://scripts/fair.gd")
const Fairfolk = preload("res://scripts/fairfolk.gd")
const Gait = preload("res://scripts/gait.gd")
const Forest = preload("res://scripts/forest.gd")
const Loggers = preload("res://scripts/loggers.gd")
const Loading = preload("res://scripts/loading.gd")
const Docks = preload("res://scripts/docks.gd")
const Dockers = preload("res://scripts/dockers.gd")
const Downtown = preload("res://scripts/downtown.gd")
const Metro = preload("res://scripts/metro.gd")
const Motor = preload("res://scripts/motor.gd")
const Quarry = preload("res://scripts/quarry.gd")
const Quarrymen = preload("res://scripts/quarrymen.gd")
const Airfield = preload("res://scripts/airfield.gd")
const Flying = preload("res://scripts/flying.gd")
const City = preload("res://scripts/city.gd")
const Stories = preload("res://scripts/fairground.gd")
const Settings = preload("res://scripts/settings.gd")
const Upkeep = preload("res://scripts/upkeep.gd")
const Grinding = preload("res://scripts/grinding.gd")
const Room = preload("res://scripts/room.gd")
const Clouds = preload("res://scripts/clouds.gd")
const Water = preload("res://scripts/water.gd")
const Tunnels = preload("res://scripts/tunnels.gd")

signal ready_to_play

const MODELS := "res://assets/models/"
const SAVE := "user://railway.save"
const VIEWS := ["Orbit", "Follow", "Lineside", "Footplate"]
# Places a photographer would crouch: camera position.
const SPOTS: Array[Vector3] = [
	Vector3(-47, 3.6, 57), Vector3(8, 3.0, 61), Vector3(84, 6.5, 53), Vector3(97, 7, 14), Vector3(42, 7.5, -30),
	Vector3(-8, 4.5, -36), Vector3(-62, 7, -33), Vector3(-94, 5.0, -16), Vector3(-88, 5, 36),
]

var plan: TrackPlan
var surf := Surfaces.new()
var layout: Dictionary
var railway: Railway
var land: Terrain
var works: Trackwork
var scenery: Scenery
var builder: Builder
var studio: Studio
var jobs: Jobs
var life: Life
var crew: Crew
var shop: Shop
var tidy: Tidy
var slip: Label               # what the train under the pointer is doing
var slip_in := 0.0
var tables: Turntables
var boards: Boards
var weather: Weather
var season_button: Button
var sky_button: Button
var spots: Array = []        # where the lineside cameras stand
var guards: Guards
var people: Passengers
var water: ShaderMaterial
var stories: Stories
var upkeep: Upkeep
var grinding: Grinding
var supply: Water
var clouds: Clouds
var room: Room
var alpine: Alpine
var flying: Flying
var quarrymen: Quarrymen
var dockers: Dockers
var metro: Metro
var loggers: Loggers
var fairfolk: Fairfolk
var gait: Gait
var loading: Loading
var tide: Tide
var help_button: Button
var tunnels: Tunnels
var story_under := -1        # the little scene the pointer is on
var table_under := -1        # the turntable the pointer is on
var line_under = null        # one of Downtown's own trains, which can be driven too
var train_under = null       # the engine of the train it is on, if that is not the one being driven
var points_under := Vector2i(-1, -1)   # and the points
var hill_parts: Array = []   # portals and tunnel lining, there only with the hill
var next_vehicle := 1
var saving := true
var warming := false         # behind the loading screen; nothing runs yet
var save_in := -1.0
var engines: Array = []      # the vehicles that can be driven
var current := 0
var web := false

var cam: Camera3D
var attrs: CameraAttributesPractical
var lens: ColorRect           # softens the picture above and below, as a tilt-shift lens does
var tilt_shift := true
const FRAMES := 15.0          # pictures a second for everything animated by hand
var motion := 1               # 0 all smooth, 1 props in stop-motion, 2 wheels, rods and steam as well
var stop_motion: bool:        # props move a picture at a time
	get: return motion > 0
	set(on): motion = maxi(motion, 1) if on else 0
var picture := 0.0            # time since the wheels, rods and steam were last moved
var turning := true           # are they to be moved this time?
var resting := false          # time is stopped, though the camera still moves
var settings: Settings
var frame := 0.0              # time since the last of those pictures
var env: Environment
var sky: PanoramaSkyMaterial
var sun: DirectionalLight3D
var sounds: Sounds
var shake := 0.0
var bore := Vector4.ZERO     # the tunnel's curve: centre x, radius, starting angle, length
var gloom := 0.0             # how dark it is around the engine being driven
var fug := 0.0               # smoke hanging in the tunnel, 0..1
var fug_at := -1             # which tunnel the smoke is in: -1 for the first one, at Elderwick
var plume: Plume
var dust: GPUParticles3D
var night_lights: Array = []  # [light, energy]
var view := 0
var yaw := 0.45
var pitch := 0.30
var distance := 92.0
var focus := Vector3(4, 2, 34)
var spot := 0
var evening := 0.001
var evening_on := false
var drag := ""
var note_time := 0.0

var ui: Control
var note: Label
var view_button: Button
var view_button_back: Button   # and the one that comes up when everything is hidden
var light_button: Button
var crash_button: Button
var rerail_button: Button
var build_button: Button
var crew_button: Button
var jobs_button: Button
var lens_button: Button
var rate_button: Button
var rate: Label               # pictures a second, for anyone who wants to know
var show_rate := false
var rate_in := 0.0
var motion_button: Button
var back: Control            # the way back when everything is hidden
var back_for := 0.0
var consoles: Array = []      # the track diagram and the cab
var wanted := [true, true]   # which of them the player wants to see
var console_buttons: Array = []
var options: PanelContainer
var hook := []               # [train, index] of the coupling under the pointer
var press_at := Vector2.ZERO
var whistling := false
var space_brake := false


func _ready() -> void:
	web = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://assets/layout.json"))
	plan = TrackPlan.new()
	var mouth: Array = layout.portals[0]
	bore = Vector4(66.0, 46.0, atan2(-mouth[1], mouth[0] - 66.0), layout.tunnel[1] - layout.tunnel[0])
	surf.tunnel = bore
	_build_light()
	_build_board()
	settings = Settings.new()
	add_child(settings)
	settings.setup(self)
	railway = Railway.new()
	railway.plan = plan
	railway.game = self
	add_child(railway)
	dust = _make_dust()
	plume = Plume.new()
	add_child(plume)
	plume.setup(self)
	sounds = Sounds.new()
	add_child(sounds)
	railway.said.connect(say)
	railway.clash.connect(func(at, force): sounds.clash(at, near(at), force))
	railway.crash.connect(_on_crash)
	railway.knock.connect(func(at, force): sounds.knock(near(at), force, at))
	tunnels = Tunnels.new()
	add_child(tunnels)
	tunnels.setup(self)
	tables = Turntables.new()
	add_child(tables)
	tables.setup(self)
	people = Passengers.new()
	add_child(people)
	people.setup(self)
	guards = Guards.new()
	add_child(guards)
	guards.setup(self)
	studio = Studio.new()
	add_child(studio)
	studio.setup(self)
	builder = Builder.new()
	add_child(builder)
	builder.setup(self)
	life = Life.new()
	add_child(life)
	life.setup(self)
	supply = Water.new()
	add_child(supply)
	supply.setup(self)
	alpine = Alpine.new()
	add_child(alpine)
	alpine.setup(self)
	flying = Flying.new()
	add_child(flying)
	flying.setup(self)
	quarrymen = Quarrymen.new()
	add_child(quarrymen)
	quarrymen.setup(self)
	dockers = Dockers.new()
	add_child(dockers)
	dockers.setup(self)
	metro = Metro.new()
	add_child(metro)
	metro.setup(self)
	loading = Loading.new()
	add_child(loading)
	loading.setup(self)
	fairfolk = Fairfolk.new()
	add_child(fairfolk)
	fairfolk.setup(self)
	gait = Gait.new()
	add_child(gait)
	gait.setup(self)
	loggers = Loggers.new()
	add_child(loggers)
	loggers.setup(self)
	tide = Tide.new()
	add_child(tide)
	tide.setup(self)
	upkeep = Upkeep.new()
	add_child(upkeep)
	upkeep.setup(self)
	grinding = Grinding.new()
	add_child(grinding)
	grinding.setup(self)
	stories = Stories.new()
	add_child(stories)
	stories.setup(self)
	jobs = Jobs.new()
	add_child(jobs)
	jobs.setup(self)
	crew = Crew.new(self)
	weather = Weather.new()
	add_child(weather)
	weather.setup(self)
	clouds = Clouds.new()
	add_child(clouds)
	clouds.setup(self)
	shop = Shop.new()
	add_child(shop)
	shop.setup(self)
	saving = not OS.has_environment("MODELTRAIN_TEST")
	if OS.has_feature("web") and OS.is_debug_build():
		var room: Node = load("res://scripts/darkroom.gd").new()
		room.game = self
		room.process_priority = 10
		add_child(room)
	var kept := _read_save()
	if kept.is_empty():
		_lay_out("harbour" if saving else "elderwick")
	else:
		from_dict(kept)
	_build_ui()
	_pose_all()
	opening_view()
	if DisplayServer.get_name() != "headless" and not OS.has_environment("MODELTRAIN_QUICK"):
		warming = true
		var w := Warmup.new()
		add_child(w)
		w.setup(self)
		w.finished.connect(func():
			warming = false
			_place_camera(1.0)
			ready_to_play.emit())
		w.run.call_deferred()


# --- the layout -----------------------------------------------------------

func has_hill() -> bool:
	return bore.w > 0.0


func hidden(p: Vector2) -> bool:
	return first_tunnel(p) or tunnels.beneath(p)


## Is it in the tunnel that belongs to the hill at Elderwick?
func first_tunnel(p: Vector2) -> bool:
	return _first_depth(Vector3(p.x, 1, p.y)) > 0.0


## Is the camera underground?
func eye_inside() -> bool:
	return _first_depth(cam.position) > 0.0 and cam.position.y < 7.0 or tunnels.depth(cam.position) > 0.0


func near_tunnel(p: Vector2) -> bool:
	return _first_depth(Vector3(p.x, 1, p.y), 8.5, 9.0) > 0.0


## A point on the tunnel's centre line, 0 at one mouth and 1 at the other.
func in_tunnel(k: float) -> Vector2:
	var d: float = bore.w * k
	var bend: float = bore.y * (PI / 2.0 - bore.z)
	if d < bend:
		var a: float = bore.z + d / bore.y
		return Vector2(bore.x + bore.y * cos(a), -bore.y * sin(a))
	return Vector2(bore.x - (d - bend), -bore.y)


func _set_hill(on: bool) -> void:
	bore.w = layout.tunnel[1] - layout.tunnel[0] if on else 0.0
	surf.set_tunnel(bore)
	for n in hill_parts:
		n.visible = on
		for b in n.find_children("*", "CollisionShape3D", true, false):
			b.disabled = not on


func _lock_hill() -> void:
	if has_hill():
		var o: Vector2i = -land.low * Vector2i(land.ACROSS, land.DEEP)      # the hill is on the first table
		for j in range(o.y, o.y + land.DEEP + 1):
			for i in range(o.x, o.x + land.ACROSS + 1):
				if near_tunnel(Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP)):
					land.locked[j * land.W + i] = 1


## Everything that has to follow when the tables themselves have changed.
func _tables_changed() -> void:
	boards.rebuild()
	if room.kind >= 0:
		room.fit(room.kind)
	spots = SPOTS.duplicate()
	for b in land.boards:
		if b != Vector2i.ZERO:
			var mid: Vector2 = land.rect(b).get_center()
			for q in [Vector2(-60, -34), Vector2(58, -38), Vector2(-55, 36), Vector2(62, 33)]:
				var p: Vector2 = mid + q
				spots.append(Vector3(p.x, maxf(land.at(p.x, p.y), 0.0) + 5.0, p.y))
	spots = spots.filter(func(p): return land.on_board(Vector2(p.x, p.z), 2.0))
	spot = 0
	var r: Rect2 = land.bounds()
	focus.x = clampf(focus.x, r.position.x + 4.0, r.end.x - 4.0)
	focus.z = clampf(focus.z, r.position.y + 4.0, r.end.y - 4.0)


## Press the track and the turntable pits into land that has just been laid out afresh.
func _press_in() -> void:
	plan.rims.clear()
	for id in tables.ids():
		land.mark(tables.centre(id), true)
		plan.rims.append(tables.centre(id))
	for e in plan.alive():
		if plan.edges[e].laid:
			land.lay(plan.edges[e])
	land.push()
	land.solidify()
	_lock_hill()


## Join another table on.
func add_table(b: Vector2i, style: String) -> void:
	if style == "valley":
		land.deep[b] = [Harbour.FLOOR, Harbour.WATER]
	land.change(land.boards + [b], b, style)
	_press_in()
	_tables_changed()
	# a few trees, so that it is not altogether empty
	scenery.loading = true
	var r: Rect2 = land.rect(b).grow(-6.0)
	for i in 70:
		var clump := r.position + r.size * Vector2(randf(), randf())
		var many := randi_range(1, 4) if i < 16 else 0
		if i >= 16 and i < 46:
			scenery.add("bush", clump.x, clump.y, randf() * TAU, {"scale": randf_range(0.6, 1.2)})
		for k in many:
			var p := clump + Vector2(randf_range(-9, 9), randf_range(-9, 9))
			if land.on_board(p, 3.0) and land.at(p.x, p.y) > land.water_at(p) + 0.35:
				scenery.add("tree%d" % randi_range(0, 2), p.x, p.y, randf() * TAU, {"scale": randf_range(0.72, 1.15), "tint": Color(randf_range(0.8, 1.2), randf_range(0.85, 1.1), randf_range(0.75, 1.05))})
	for i in scenery.items.values():
		if i.kind == "bush" and land.table_at(Vector2(i.x, i.z)) == b and land.at(i.x, i.z) < land.water(b) + 0.35:
			scenery.items.erase(i.id)
	scenery.loading = false
	scenery.sorted.clear()
	scenery.settle()
	scenery.replant()
	changed()


## Join the valley and the harbour on to a layout that is already there.
func add_harbour() -> void:
	var why := Outline.ready(self, Harbour, [Harbour.VALLEY, Harbour.PORT])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Harbour.build(self, false)
	Water.bring_cranes(self)
	crew.signals.plant([Harbour.VALLEY, Harbour.PORT])
	_show_all()
	Harbour.trains(self)
	for e in railway.trains[-1].engines() + railway.trains[-2].engines():
		e.brake = 0.0
	say("The harbour has been joined on")
	sounds.touch("hammer")
	changed()


## And the city, on the line from the harbour.
func add_city() -> void:
	var why := Outline.ready(self, City, [City.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	City.build(self)
	Water.bring_cranes(self)
	crew.signals.plant([City.PLACE])
	_show_all()
	City.trains(self)
	say("The city has been joined on")
	sounds.touch("hammer")
	changed()


## The tidal coast, south of Elderwick.
func add_coast() -> void:
	var why := Outline.ready(self, Coast, [Coast.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Coast.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Coast.PLACE])
	_show_all()
	say("The coast has been joined on")
	sounds.touch("hammer")
	changed()


## The airfield, with the depot for the maintenance trains.
func add_airfield() -> void:
	var why := Outline.ready(self, Airfield, [Airfield.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Airfield.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Airfield.PLACE])
	_show_all()
	Airfield.trains(self)
	say("The airfield and the works depot have been joined on")
	sounds.touch("hammer")
	changed()


## The pleasure gardens, west of Elderwick.
func add_fair() -> void:
	var why := Outline.ready(self, Fair, [Fair.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Fair.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Fair.PLACE])
	_show_all()
	say("The gardens have been joined on")
	sounds.touch("hammer")
	changed()


## Everything as it is now, for putting back after something large.
func snapshot() -> Dictionary:
	var d := to_dict().duplicate(true)
	for k in d.land:                     # these would go on changing otherwise
		if typeof(d.land[k]) >= TYPE_PACKED_BYTE_ARRAY:
			d.land[k] = d.land[k].duplicate()
	return d


## Set gardens down here. Says what was wrong, or "".
func set_gardens(at: Transform2D) -> String:
	var why := Fair.why_not_at(self, at)
	if why != "":
		return why
	var was := snapshot()
	Fair.set_down(self, at)
	builder.undos.assign([{"what": "place", "game": was}])
	changed()
	return ""


## The forest, north of Elderwick.
func add_forest() -> void:
	var why := Outline.ready(self, Forest, [Forest.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Forest.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Forest.PLACE])
	_show_all()
	say("The forest has been joined on")
	sounds.touch("hammer")
	changed()


## Downtown, east of the city.
func add_downtown() -> void:
	var why := Outline.ready(self, Downtown, [Downtown.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Downtown.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([City.PLACE, Downtown.PLACE])
	_show_all()
	say("Downtown has been joined on")
	sounds.touch("hammer")
	changed()


## The container dock, south of the harbour.
func add_docks() -> void:
	var why := Outline.ready(self, Docks, [Docks.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Docks.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Docks.PLACE])
	_show_all()
	Docks.trains(self)
	say("The container dock has been joined on")
	sounds.touch("hammer")
	changed()


## The quarry, north of the airfield.
func add_quarry() -> void:
	var why := Outline.ready(self, Quarry, [Quarry.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Quarry.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Quarry.PLACE])
	_show_all()
	say("The quarry has been joined on")
	sounds.touch("hammer")
	changed()


## The mountain, beyond the mill.
func add_mountain() -> void:
	var why := Outline.ready(self, Mountain, [Mountain.PLACE])
	if why != "":
		say(why)
		sounds.touch("refuse")
		return
	land.hush = true
	Mountain.build(self)
	Water.bring_cranes(self)
	scenery.clear_trees()
	crew.signals.plant([Mountain.PLACE])
	_show_all()
	Mountain.trains(self)
	say("The mountain has been joined on")
	sounds.touch("hammer")
	changed()


## Cut a table lower, so that there is room to dig. Any water in it drains away to the new level.
func deepen(b: Vector2i) -> void:
	land.deep[b] = [Harbour.FLOOR, Harbour.WATER]
	table_cut()


func table_cut() -> void:
	for m in land.fitted:
		land.fit(m)
	_tables_changed()
	scenery.settle()
	changed()


## Why this table has to stay, or "".
func why_keep_table(b: Vector2i) -> String:
	if b == Vector2i.ZERO:
		return "The first table has to stay"
	for s in land.sites:
		for p in [Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(0.5, 0.5), Vector2(1, 0.5), Vector2(0, 1), Vector2(0.5, 1), Vector2(1, 1)]:
			if land.rect(b).grow(2.0).has_point(s.at * (s.rect.position + s.rect.size * p)):
				return "The gardens stand on that table"
	if not land.can_spare(b):
		return "Another table is joined on to that one"
	var r: Rect2 = land.rect(b).grow(0.5)
	for e in plan.alive():
		for p in plan.edges[e].pts:
			if r.has_point(p):
				return "There is still track on that table"
	return ""


func take_table(b: Vector2i) -> void:
	scenery.loading = true
	for i in scenery.items.values():
		if land.table_at(Vector2(i.x, i.z)) == b:
			scenery.remove(i.id)
	scenery.loading = false
	var rest: Array = land.boards.duplicate()
	rest.erase(b)
	land.change(rest)
	_press_in()
	_tables_changed()
	scenery.settle()
	scenery.replant()
	changed()


## Build one of the layouts that come with the game.
func _lay_out(which: String) -> void:
	_clear_trains()
	upkeep.reset()
	grinding.reset()
	supply.reset()
	alpine.reset()
	flying.reset()
	quarrymen.reset()
	dockers.reset()
	metro.reset()
	loggers.reset()
	fairfolk.reset()
	tide.reset()
	land.hush = true
	var own := which != "bare"
	_set_hill(own)
	if own:
		plan.from_dict(TrackPlan.new(layout).to_dict())
		land.load_default()
		scenery.road = PackedVector2Array()
		scenery.roads = []
		for i in range(0, layout.road.size(), 2):
			scenery.road.append(Vector2(layout.road[i], layout.road[i + 1]))
		# the works siding, off the back straight
		var hit := plan.nearest(Vector2(14, -46), 2.0)
		var after := plan.split(hit[1], hit[2])
		var from := plan.end_pos(Vector2i(hit[1], 1))
		var pts := TrackPlan.curve(from, Vector2.LEFT, Vector2(from.x - 35.0, -40.8), Vector2.LEFT)
		pts.append(Vector2(-64.0, -40.8))
		var siding := plan.add_edge(TrackPlan.even(pts), false)
		plan.connect_ends(Vector2i(hit[1], 1), Vector2i(siding, 0))
		plan.refresh()
		assert(after == siding - 1)
	else:
		var a := PackedVector2Array([Vector2(-60, 40), Vector2(60, 40)])
		var b := TrackPlan.arc(Vector2(60, 40), Vector2.RIGHT, Vector2(60, -40))
		b.append(Vector2(-60, -40))
		b.append_array(TrackPlan.arc(Vector2(-60, -40), Vector2.LEFT, Vector2(-60, 40)).slice(1))
		plan.from_dict({"edges": [], "links": {}, "points": {}})
		plan.add_edge(TrackPlan.even(a), true)
		plan.add_edge(TrackPlan.even(b), true)
		plan.connect_ends(Vector2i(0, 1), Vector2i(1, 0))
		plan.connect_ends(Vector2i(1, 1), Vector2i(0, 0))
		plan.refresh()
		land.load_bare()
		for e in plan.alive():
			land.lay(plan.edges[e])
		land.push()
		land.solidify()
		scenery.road = PackedVector2Array()
		scenery.roads = []
	_lock_hill()
	_tables_changed()
	works.rebuild()
	scenery.load_rows(layout.items if own else [["halt", 0, 38.1, 0]])
	if own:
		_add_train([["loco", 41], ["coach", 1], ["coach", 2]], 0, 1, 41.0)
		if which != "harbour":               # four trains are enough for the whole railway
			_add_train([["loco", 56, "26272b"], ["open_wagon", 11], ["open_wagon", 12], ["van", 21]], 3, 1, 70.0)
	else:
		_add_train([["loco", 41], ["coach", 1], ["coach", 2]], 0, 1, 70.0)
		_add_train([["saddle", 7], ["open_wagon", 11], ["open_wagon", 12], ["van", 21]], 1, 1, 210.0)
	tables.refresh()
	guards.reset()
	people.reset()
	if own:
		_first_turntable()
	if which in ["harbour", "port"]:          # "port" is the harbour by itself, for the checks
		Harbour.build(self)
		if which == "harbour":
			City.build(self)
			Mountain.build(self)
			Airfield.build(self)
			Quarry.build(self)
			Forest.build(self)
			Coast.build(self)
			Fair.build(self)
			Docks.build(self)
			Downtown.build(self)
		Water.bring_cranes(self)
		scenery.clear_trees()
		crew.signals.plant(land.boards.filter(func(b): return b != Vector2i.ZERO))
		Harbour.trains(self)
		if which == "harbour":
			City.trains(self)
			Airfield.trains(self)
			Docks.trains(self)
		guards.reset()
		people.reset()
	_show_all()
	for e in engines:
		if not e.crew:
			e.regulator = 0.0
	engines[0].crew = true       # something is always running
	for i in engines.size():
		engines[i].water = 0.62 + 0.08 * (i % 5)
	choose(0)
	jobs.reset()
	life.reset()
	life.ticking = false
	evening_on = false


## What was set out quietly, all shown at once.
func _show_all() -> void:
	land.quiet(false)
	for m in land.fitted:                    # which tables have sand or rock is settled while they are built
		land.fit(m)
	_tables_changed()
	works.rebuild()
	scenery.settle()
	tables.refresh()


## The same when only these tables and these pieces of track have changed.
func show_some(which: Array, edges: Array) -> void:
	land.hush = false
	land.recut = false
	land._find_holes()
	land.remake(which)
	land.push()
	land.solidify()
	for m in land.fitted:
		land.fit(m)
	_tables_changed()
	works.touch(edges)
	scenery.settle()
	scenery.replant()


## The layout comes with a turntable in the corner, reached from the west end of the station.
func _first_turntable() -> void:
	var c := Vector2(-101, 50)
	var id: int = scenery.add("turntable", c.x, c.y, 0.0).id
	land.sink(c, true)
	var join := Vector2(-66, 46)
	var out := (join + Vector2(2, 0) - c).normalized()
	tables.add(id, out.angle())
	var hit := plan.nearest(join, 1.0)
	var rim := c + out * tables.R
	builder.lay(TrackPlan.even(TrackPlan.curve(hit[3], Vector2.LEFT, rim, -out)), {"at": hit[3], "edge": hit[1], "along": hit[2]}, {"at": rim, "table": id})
	builder.undos.clear()
	save_in = -1.0


func start_again(which: String) -> void:
	builder.undos.clear()
	_lay_out(which)
	builder.pick("track")
	opening_view()
	changed()


func to_dict() -> Dictionary:
	return {"version": 1, "hill": has_hill(), "land": land.to_dict(), "plan": plan.to_dict(), "scenery": scenery.to_dict(),
		"railway": railway.to_dict(), "current": current, "evening": evening_on, "consoles": wanted.duplicate(),
		"jobs": jobs.to_dict(), "weather": weather.to_dict(), "upkeep": upkeep.to_dict(), "grinding": grinding.to_dict(), "made": 3, "tide": tide.to_dict(), "hour": life.hour, "ticking": life.ticking, "tilt_shift": tilt_shift, "stop_motion": stop_motion, "motion": motion, "show_rate": show_rate}


func from_dict(d: Dictionary) -> void:
	_clear_trains()
	_set_hill(d.hill)
	plan.from_dict(d.plan)
	land.from_dict(d.land)
	plan.rims.clear()
	for i in d.scenery.items:
		if i.kind == "turntable":
			land.mark(Vector2(i.x, i.z), true)
			plan.rims.append(Vector2(i.x, i.z))
	builder.mend_gaps()
	for e in plan.alive():
		if plan.edges[e].laid:
			land.lay(plan.edges[e])
	land.push()
	land.solidify()
	_lock_hill()
	_tables_changed()
	works.rebuild()
	Coast.mend(d.scenery.items)
	scenery.from_dict(d.scenery)
	if land.boards.size() > 1 or not d.hill:      # the first table stays as it was first built
		scenery.clear_trees()
	if Mountain.PLACE in land.boards:
		Alpine.clear_ropes(self)
	tables.refresh()
	var made := []
	for row in d.railway.vehicles:
		var v = make_vehicle(row.kind, row.number, row.colour)
		v.id = row.id
		next_vehicle = maxi(next_vehicle, v.id + 1)
		v.load = row.load
		v.riders = row.riders
		v.crew = row.crew
		v.reverser = row.reverser
		v.pressure = row.pressure
		v.water = row.get("water", 0.9)
		v.face = row.face
		v.duty = row.get("duty", "")
		v.home = row.get("home", Vector2.INF)
		v.called = row.get("called", false)
		made.append(v)
	for row in d.railway.trains:
		var cars: Array = row.cars.map(func(i): return made[i])
		var t = railway.put(cars, row.segs[0][0], row.segs[0][1], 100.0)
		t.segs = row.segs
		t.offset = row.offset
		t.settle()
	# anything saved in mid-wreck is set back on the track
	for v in made:
		if v.wrecked:
			var t = railway.find_room([v], Vector2.ZERO)
			if t:
				railway.trains.append(t)
	for v in made:
		show_load(v)
	evening_on = d.evening
	wanted = d.get("consoles", [true, true]).duplicate()
	_show_consoles()
	evening = 1.0 if evening_on else 0.001
	choose(clampi(d.current, 0, engines.size() - 1))
	jobs.from_dict(d.get("jobs", {}))
	life.reset()
	upkeep.from_dict(d.get("upkeep", {}))
	grinding.from_dict(d.get("grinding", {}))
	tide.reset()
	tide.from_dict(d.get("tide", {}))
	supply.reset()
	alpine.reset()
	flying.reset()
	quarrymen.reset()
	dockers.reset()
	metro.reset()
	loggers.reset()
	fairfolk.reset()
	life.hour = d.get("hour", 9.0)
	tilt_shift = d.get("tilt_shift", true)
	motion = d.get("motion", 1 if d.get("stop_motion", true) else 0)
	show_rate = d.get("show_rate", false)
	life.ticking = d.get("ticking", false)
	weather.from_dict(d.get("weather", {}))
	if d.get("made", 0) < 1 and Airfield.PLACE in land.boards:      # from before there was a rail grinder
		Airfield.bring_grinder(self)
	if d.get("made", 0) < 2:                       # or water where the trains stop
		Water.bring_cranes(self)
	elif d.get("made", 0) < 3:                     # or fuel for the diesels
		Water.bring_cranes(self, "fuel_point")
	Downtown.move(self)


func _clear_trains() -> void:
	for l in railway.links:
		l[0].queue_free()
	railway.links.clear()
	railway.wrecks.clear()
	railway.trains.clear()
	for v in railway.vehicles:
		v.train = null
		night_lights = night_lights.filter(func(l): return is_instance_valid(l[0]) and not v.body.is_ancestor_of(l[0]))
		v.body.queue_free()
	railway.vehicles.clear()
	engines.clear()
	sounds.forget()
	plume.forget()
	crew.forget()
	hook = []
	current = 0


## Note that something worth keeping has changed; it is written a moment later.
func changed() -> void:
	save_in = 2.0


func save_now() -> void:
	save_in = 25.0
	if not saving:
		return
	var f := FileAccess.open_compressed(SAVE, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f:
		f.store_var(to_dict())
		f.close()


func _read_save() -> Dictionary:
	if not saving or not FileAccess.file_exists(SAVE):
		return {}
	var f := FileAccess.open_compressed(SAVE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d = f.get_var()
	return d if d is Dictionary and d.get("version", 0) == 1 else {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and railway:
		save_now()


# --- light ----------------------------------------------------------------

func _build_light() -> void:
	env = Environment.new()
	sky = PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/hdri/workshop.hdr")
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = s
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.4
	env.fog_enabled = true          # always on, at nothing, so that mist does not need new shaders
	env.fog_density = 0.0
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	if web:
		# The browser renderer has no bounced light, so open the lens up instead.
		env.tonemap_exposure = 1.55
		env.ambient_light_sky_contribution = 0.75
		env.ambient_light_color = Color("c9d0d6")
	else:
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 2.6
		env.ssao_power = 1.4
		env.ssil_enabled = true
		env.ssil_radius = 6.0
		env.ssil_intensity = 0.8
		env.ssr_enabled = true
		env.sdfgi_enabled = true
		env.sdfgi_min_cell_size = 0.45
		env.sdfgi_cascades = 4
		env.sdfgi_use_occlusion = true
		env.sdfgi_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	attrs = CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_near_enabled = true
	cam = Camera3D.new()
	cam.near = 0.4
	cam.far = 6000.0
	cam.fov = 32.0
	if not web:  # browsers get no depth of field
		cam.attributes = attrs
	add_child(cam)
	cam.make_current()
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-41, 38, 0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.6
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 1.2
	sun.shadow_bias = 0.04
	add_child(sun)


func _lamp(parent: Node3D, at: Vector3, reach: float, energy: float, colour := Color("ffbd75")) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = reach
	l.omni_attenuation = 1.4
	l.light_color = colour
	l.visible = false
	parent.add_child(l)
	night_lights.append([l, energy])


func _apply_evening() -> void:
	var k := smoothstep(0.0, 1.0, evening)
	# cloud takes the sun away, and mist hangs in what light is left
	var dull: float = weather.cloud if weather else 0.0
	var haze: float = weather.mist if weather else 0.0
	var bolt: float = weather.flash if weather else 0.0
	env.background_energy_multiplier = lerpf(1.0, 0.13, k) * (1.0 - 0.34 * dull) + 0.5 * bolt
	sun.light_energy = lerpf(2.3, 0.32, k) * (1.0 - 0.74 * dull) + 1.6 * bolt
	sun.light_color = Color("fff0d9").lerp(Color("dfe6ee"), dull).lerp(Color("8ea9ff"), k)
	env.fog_density = 0.0042 * haze * haze + 0.0005 * haze
	env.fog_sky_affect = 0.6 * haze
	env.fog_light_color = Color(0.60, 0.64, 0.69).lerp(Color(0.055, 0.065, 0.09), k)
	surf.set_night(k)
	if room:
		room.light()
	if plume:
		plume.light(sun, Color(0.34, 0.38, 0.44).lerp(Color(0.045, 0.052, 0.075), k))
	if web:
		env.ambient_light_energy = lerpf(1.35, 0.35, k) * (1.0 - 0.16 * dull)
		for leaf in ["Leaves", "Conifer", "Grass"]:
			surf.get_material(leaf).set_shader_parameter("lift", lerpf(0.45, 0.03, k) * (1.0 - 0.45 * dull))
	night_lights = night_lights.filter(func(l): return is_instance_valid(l[0]))
	for l in night_lights:
		l[0].visible = k > 0.02
		l[0].light_energy = l[1] * k * 2.4


# --- scenery --------------------------------------------------------------

func _put(model: String, at: Vector3, turn := 0.0, parent: Node = self, liveries := {}) -> Node3D:
	var n: Node3D = load(MODELS + model + ".glb").instantiate()
	surf.dress(n, liveries)
	n.position = at
	n.rotation.y = turn
	parent.add_child(n)
	return n


func scatter_mesh(file: String, mesh: Mesh, keep := 1.0) -> MultiMesh:
	var data := FileAccess.get_file_as_bytes("res://assets/scatter/%s.bin" % file).to_float32_array()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = data.size() / 16
	mm.buffer = data
	mm.visible_instance_count = int(mm.instance_count * keep)
	return mm


func _mesh_of(model: String) -> Mesh:
	var n: Node = load(MODELS + model + ".glb").instantiate()
	var mesh: Mesh = surf.dress_mesh(n.find_children("*", "MeshInstance3D", true, false)[0].mesh)
	n.free()
	return mesh


var solids := {}


## Give scenery a solid surface for wreckage to land on.
func _solid(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if not solids.has(m.mesh):               # the same shape does for every one of a kind
			solids[m.mesh] = m.mesh.create_trimesh_shape()
			solids[m.mesh].backface_collision = true
		var shape: ConcavePolygonShape3D = solids[m.mesh]
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = shape
		b.add_child(c)
		m.add_child(b)


func _build_board() -> void:
	var earth := ShaderMaterial.new()
	earth.shader = preload("res://shaders/terrain.gdshader")
	for k in [["ground_a", "ground_albedo"], ["ground_n", "ground_normal"], ["rock_a", "rock_albedo"], ["rock_n", "rock_normal"]]:
		earth.set_shader_parameter(k[0], surf.tex(k[1]))
	earth.set_shader_parameter("noise_map", surf.noise)
	if web:
		earth.set_shader_parameter("gravel_gain", 0.95)
	land = Terrain.new()
	add_child(land)
	land.setup(earth)
	land.load_default()
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://shaders/grass.gdshader")
	grass.set_shader_parameter("noise_map", surf.noise)
	surf.cache["Grass"] = grass
	land.fit(grass)
	for m in [earth, grass]:
		m.set_shader_parameter("land_h", land.height_tex)
		m.set_shader_parameter("land_m", land.mask_tex)
	grass.set_shader_parameter("land_o", land.out_tex)
	hill_parts.append(_put("bore", Vector3.ZERO))
	for p in layout.portals:
		hill_parts.append(_put("portal", Vector3(p[0], 0.0, p[1]), p[2]))
	for n in hill_parts:
		_solid(n)
	water = ShaderMaterial.new()
	water.shader = preload("res://shaders/water.gdshader")
	water.set_shader_parameter("noise_map", surf.noise)
	boards = Boards.new()
	add_child(boards)
	boards.setup(self)
	works = Trackwork.new()
	add_child(works)
	works.setup(self)
	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup(self)
	_build_floor()


func _build_floor() -> void:
	var f := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	f.mesh = plane
	f.position.y = -92
	var m := StandardMaterial3D.new()
	m.albedo_texture = surf.tex("wood_albedo")
	m.normal_enabled = true
	m.normal_texture = surf.tex("wood_normal")
	m.albedo_color = Color(0.36, 0.29, 0.24)
	m.uv1_scale = Vector3(16, 16, 1)
	m.roughness = 0.55
	f.material_override = m
	add_child(f)
	room = Room.new()
	add_child(room)
	room.setup(self, f)
	var ground := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = WorldBoundaryShape3D.new()
	ground.add_child(c)
	f.add_child(ground)


func _box(parent: Node3D, at: Vector3, size: Vector3, surface: String) -> void:
	var b := MeshInstance3D.new()
	b.mesh = BoxMesh.new()
	b.mesh.size = size
	b.material_override = surf.get_material(surface)
	b.position = at
	parent.add_child(b)


func _sign(parent: Node3D, text: String, at: Vector3, px: float, colour: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.font = preload("res://assets/fonts/Cabin.ttf")
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = colour
	l.shaded = true
	l.double_sided = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.position = at
	parent.add_child(l)
	return l


# --- trains ---------------------------------------------------------------

## Rows of [kind, number, colour], front first.
func _add_train(rows: Array, edge: int, dir: int, front_at: float) -> void:
	railway.put(rows.map(func(row): return make_vehicle(row[0], row[1], row[2] if row.size() > 2 else "")), edge, dir, front_at)


## Build a vehicle, ready to be put on the track.
func make_vehicle(kind: String, number := 0, colour := ""):
	var v := Vehicle.new(kind)
	v.id = next_vehicle
	next_vehicle += 1
	v.number = number
	if colour != "":
		v.colour = colour
	railway.vehicles.append(v)
	var b: RigidBody3D = v.make_body()
	railway.add_child(b)
	b.body_entered.connect(func(other): railway.touched(v, other))
	var n := _put(v.kind, Vector3.ZERO, 0.0, b, paints(v))
	n.name = "Model"
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var id := String(m.name)
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if not id.begins_with("Body") and not id.begins_with("Boiler") and not id.begins_with("Unit") and not id.begins_with("Crane"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF       # wheels and rods stand in the shadow of the rest
		if id.begins_with("Bogie"):
			v.bogies.append(m)
		elif id.begins_with("Drv"):
			v.wheels.append([m, v.spec.driver])
		elif id.begins_with("Pony"):
			v.wheels.append([m, v.spec.get("pony", 0.5)])
		elif id.begins_with("Axle"):
			v.wheels.append([m, v.spec.get("axle", 0.53)])
		elif id.begins_with("Coupling") or id.begins_with("Connecting") or id.begins_with("Crosshead"):
			v.rods[id.get_slice("_", 0).get_slice(".", 0)] = [m, m.position]
	v.bogies.sort_custom(func(a, c): return a.position.x > c.position.x)
	if v.kind in ["coach", "railcar"]:
		for x in [-5.0, 0.0, 5.0]:
			_lamp(n, Vector3(x, 3.5, 0), 6.0, 2.6)
	if v.kind == "grinding_coach":
		_lamp(n, Vector3(0, 3.5, 0), 9.0, 2.2)
	if v.kind == "snowplough":                 # its cast plates
		for s in [-1.0, 1.0]:
			for row in [["SNOW PLOUGH", 2.3, 0.0040, "Plate"], ["", 2.05, 0.0054, "Number"]]:
				var l := _sign(n, row[0], Vector3(-1.15, row[1], s * 1.552), row[2], Color("efeae0"))
				l.rotation.y = 0.0 if s > 0 else PI
				l.name = "%s%d" % [row[3], int(s + 1)]
	if v.spec.has("number"):                   # a wagon's running number, painted on both sides
		var at: Array = v.spec.number
		for s in [-1.0, 1.0]:
			var l := _sign(n, "", Vector3(at[0] * (1.0 if at[0] > 0 else s), at[1], s * at[2]), at[3], Color("efeae0"))
			l.rotation.y = 0.0 if s > 0 else PI
			l.name = "Number%d" % int(s + 1)
	if v.is_engine:
		engines.append(v)
		for s in [-1.0, 1.0]:
			var l := _sign(n, "", Vector3(v.spec.plate.x, v.spec.plate.y, s * v.spec.plate.z), 0.0052, Color("f0cf86"))
			l.rotation.y = 0.0 if s > 0 else PI
			l.name = "Number%d" % int(s + 1)
		if v.spec.has("board"):                # lit from behind, over the front
			var l := _sign(n, "", v.spec.board, 0.0066, Color("f4e6b0"))
			l.rotation.y = PI / 2.0
			l.name = "Number3"
		if v.spec.has("name"):
			_nameplates(n, v.spec.name)
		if not v.is_diesel:
			_lamp(n, v.spec.lamps[0] + Vector3(1.6, -1.6, 0), 10.0, 1.6)
		_lamp(n, v.spec.cab, 3.2, 3.0 if not v.is_diesel else 1.2, Color("ff7a33") if not v.is_diesel else Color("ffd9a0"))
		_fit_headlamps(v, n)
		v.fire = OmniLight3D.new()
		v.fire.position = v.spec.cab + Vector3(1.2, 2.3, 0)
		v.fire.omni_range = 20.0
		v.fire.omni_attenuation = 0.9
		v.fire.light_color = Color("ff9a52")
		v.fire.visible = false
		n.add_child(v.fire)
		sounds.add_engine(v)
	renumber(v)
	show_load(v)
	_apply_evening()
	return v


## Brass letters on a red plate, curving over the middle driving wheel.
func _nameplates(n: Node3D, words: String) -> void:
	for s in [-1.0, 1.0]:
		for i in words.length():
			var a: float = PI / 2.0 - s * (i - (words.length() - 1) / 2.0) * 0.094
			var l := _sign(n, words[i], Vector3(-0.9 + cos(a) * 1.315, 1.05 + sin(a) * 1.315, s * 1.178), 0.0032, Color("f4d48c"))
			l.rotation = Vector3(0, 0.0 if s > 0.0 else PI, (a - PI / 2.0) * s)


func paints(v) -> Dictionary:
	var p := {v.spec.skin: v.colour}
	if v.spec.skin == "Paint":
		p["WheelPaint"] = v.spec.get("wheels", Color(v.colour).darkened(0.12).to_html(false))
	return p


func repaint(v, colour: String) -> void:
	v.colour = colour
	surf.dress(v.body.get_node("Model"), paints(v))


func renumber(v) -> void:
	for l in v.body.find_children("Number*", "Label3D", true, false):
		l.text = str(v.number)


## Coal shows in an open wagon only when there is some. While it is being filled or emptied, `k` says how full it is.
func show_load(v, k := -1.0) -> void:
	if k < 0.0:
		k = 0.0 if v.load.is_empty() else 1.0
	if v.kind == "box_wagon":
		dockers.dress(v, v.load.get("look", 0), k > 0.0 and not v.load.get("gone", false))
		return
	var all: Array = v.body.find_children("Load*", "MeshInstance3D", true, false)
	for m in all:
		var n := String(m.name).trim_prefix("Load")
		if n.is_empty():                     # a heap: it spreads out first and then rises
			m.visible = k > 0.02
			var floor_at := 1.42
			m.scale = Vector3(lerpf(0.35, 1.0, minf(k * 2.2, 1.0)), maxf(k, 0.02), 1.0)
			m.position.y = floor_at * (1.0 - m.scale.y)
		elif n.is_valid_int():               # so many cases, or bundles of planks
			m.visible = int(n) < roundi(k * all.filter(func(o): return String(o.name).trim_prefix("Load").is_valid_int()).size())
		else:                                # chained down when it is all aboard
			m.visible = k >= 1.0


func _fit_headlamps(v, n: Node3D) -> void:
	for at in v.spec.lamps:
		var lens := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.1
		ball.height = 0.08
		ball.radial_segments = 20
		ball.rings = 8
		lens.mesh = ball
		lens.rotation.z = PI / 2.0
		lens.position = at
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("d9dcd4")
		m.roughness = 0.08
		m.emission_enabled = true
		m.emission = Color("ffe0a8")
		m.emission_energy_multiplier = 0.0
		lens.material_override = m
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.visible = absf(at.x) < v.spec.half + 1.0
		n.add_child(lens)
		v.lenses.append(lens)
	v.headlamp = SpotLight3D.new()
	v.headlamp.spot_range = 75.0
	v.headlamp.spot_angle = 42.0
	v.headlamp.spot_angle_attenuation = 2.4
	v.headlamp.spot_attenuation = 0.8
	v.headlamp.light_color = Color("ffe3b0")
	v.headlamp.visible = false
	n.add_child(v.headlamp)


## Lamps are lit at dusk and under the hill; `dim` is how deep the engine is in the tunnel.
func _light_engine(e, dim: float) -> void:
	var lit := 0.0 if e.wrecked else maxf(smoothstep(0.25, 0.8, evening), dim)
	var back: bool = e.reverser < 0.0
	e.headlamp.visible = lit > 0.01
	e.headlamp.position = e.spec.lamps[1 if back else 0] + Vector3(-0.13 if back else 0.13, 0, 0)
	e.headlamp.rotation = Vector3(-0.07, PI / 2.0 if back else -PI / 2.0, 0)
	e.headlamp.light_energy = lit * lerpf(28.0, 210.0, dim)   # sooty brick gives little back
	for i in 2:
		e.lenses[i].material_override.emission_energy_multiplier = lit * (9.0 if (i == 1) == back else 0.6)


## Centimetres inside a tunnel from the nearer mouth; negative in the open.
func depth(p: Vector3) -> float:
	return maxf(_first_depth(p), tunnels.depth(p))


## The same for the tunnel at Elderwick. Matches the shader.
func _first_depth(p: Vector3, aside := 2.9, beyond := 0.0) -> float:
	if p.z > 0.0 or bore.w <= 0.0:
		return -1.0
	var q := Vector2(p.x - bore.x, p.z)
	var bend := q.x > 0.0
	var along := bore.y * (atan2(-q.y, q.x) - bore.z) if bend else bore.y * (PI / 2.0 - bore.z) - q.x
	if absf((q.length() if bend else -q.y) - bore.y) > aside:
		return -1.0
	return minf(along, bore.w - along) + beyond


func _tunnel_smoke(delta: float) -> void:
	var feed := 0.0
	for e in engines:
		if depth(e.body.global_position) > 2.0:
			fug_at = tunnels.which(e.body.global_position)
			feed += (0.05 + 0.42 * e.effort()) * (0.2 if e.is_diesel else 1.0)
	fug = clampf(fug + (feed - 0.10 * fug - 0.012) * delta, 0.0, 1.0)

## A burst of ballast dust, moved to wherever something lands.
func _make_dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.2
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3.ONE * -30.0, Vector3.ONE * 60.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 2.0
	m.direction = Vector3.UP
	m.spread = 80.0
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 9.0
	m.gravity = Vector3(0, -2.0, 0)
	m.damping_min = 3.0
	m.damping_max = 6.0
	m.angle_max = 360.0
	m.scale_min = 1.5
	m.scale_max = 4.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	m.color_ramp = ft
	p.process_material = m
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.46, 0.39, 0.30)
	mat.albedo_texture = _puff_texture()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _on_crash(at: Vector3, force: float) -> void:
	dust.global_position = at - Vector3.UP * 0.8
	dust.restart()
	shake = maxf(shake, clampf(force / 22.0, 0.2, 1.0))
	sounds.crash(near(at), force, at)


## How loud something is from where the camera stands, in decibels.
func near(at: Vector3) -> float:
	return clampf(-7.0 * log(maxf(cam.position.distance_to(at), 1.0) / 34.0) / log(2.0), -26.0, 3.0) + 6.5


func _puff_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = 0.035
	n.fractal_octaves = 4
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var d := Vector2(x - 47.5, y - 47.5).length() / 47.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * clampf(0.55 + n.get_noise_2d(x, y) * 1.3, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _pose_all() -> void:
	for t in railway.trains:
		for j in t.cars.size():
			_pose(t, j)


func _pose(t, j: int) -> void:
	var car = t.cars[j]
	var p: Array = t.pivots(j)
	var f: Vector2 = p[0]
	var r: Vector2 = p[1]
	var mid := (f + r) / 2.0
	var body := (f - r).angle()
	var o: float = t.origins[j] - car.shift
	var high: float = t.place(o - car.face * car.spec.pivots[0]).y
	var low: float = t.place(o - car.face * car.spec.pivots[1]).y
	var place := Transform3D(Basis(Vector3.UP, -body) * Basis(Vector3.BACK, atan2(high - low, f.distance_to(r))), Vector3(mid.x, plan.rail_top + (high + low) / 2.0, mid.y))
	place.origin -= place.basis.x * (car.spec.pivots[0] + car.spec.pivots[1]) / 2.0      # many have their wheels further to one end
	# Vehicles lean out of a curve and dip on their springs when they are jolted.
	place.basis = place.basis * Basis(Vector3.RIGHT, _lean(t, j) * car.face) * Basis(Vector3.BACK, -car.shift * car.face * 0.03)
	if car.lift < 1.0:
		var k := smoothstep(0.0, 1.0, car.lift)
		var q: Transform3D = car.lift_from.interpolate_with(place, k)
		q.origin.y = lerpf(car.lift_from.origin.y, place.origin.y, k) + 13.0 * sin(PI * k)
		place = q
	car.body.global_transform = place
	for b in car.bogies.size():
		var from: Array = car.spec.get("units", car.spec.pivots)
		var at: float = t.origins[j] - car.shift - car.face * from[b]
		var dir: float = (t.behind(at - 1.2 * car.face) - t.behind(at + 1.2 * car.face)).angle()
		car.bogies[b].rotation.y = -wrapf(dir - body, -PI, PI)
		if car.spec.has("units") and car.lift >= 1.0:      # each finds its own place on the rails
			var on: Vector2 = t.behind(at)
			var there: Vector3 = place.affine_inverse() * Vector3(on.x, place.origin.y, on.y)
			car.bogies[b].position = Vector3(there.x, car.bogies[b].position.y, there.z)
	if not turning:
		return
	for w in car.wheels:
		w[0].rotation.z = -(car.turned if w[1] == car.spec.get("driver", 0.0) else car.rolled) / w[1]
	if car.rods.is_empty():
		return
	var radius: float = car.spec.driver
	var crank: float = car.spec.crank
	var reach: float = car.spec.get("rod", 0.0)
	var a: float = car.turned / radius
	for side in (["L", "R", "L2", "R2"] if car.spec.has("units") else ["L", "R"]):
		# Pins start at the bottom on the left and a quarter turn round on the right.
		var start := Vector2(0, -crank) if side[0] == "L" else Vector2(-crank, 0)
		var pin := start.rotated(-a)
		var rod: Array = car.rods["Coupling" + side]
		rod[0].position = rod[1] + Vector3(pin.x, pin.y, 0)
		if not car.rods.has("Connecting" + side):     # its cylinders are between the frames
			continue
		var big := Vector2(car.spec.main + pin.x, radius + pin.y)
		var rise: float = car.spec.slide - big.y
		var cross_x := big.x + sqrt(reach * reach - rise * rise)
		var con: Array = car.rods["Connecting" + side]
		con[0].position = Vector3(big.x, big.y, con[1].z)
		con[0].rotation.z = asin(rise / reach)
		var head: Array = car.rods["Crosshead" + side]
		head[0].position = Vector3(cross_x, car.spec.slide, head[1].z)


func _lean(t, j: int) -> float:
	if absf(t.speed) < 2.0:
		return 0.0
	var d: float = t.origins[j]
	var turn: float = t.heading(d + 1.5).angle_to(t.heading(d - 1.5)) / 3.0
	# worn track rocks whatever goes over it
	var p: Vector3 = t.place(d)
	var rough := smoothstep(0.45, 1.0, upkeep.worn(p)) * 0.022 * sin(t.cars[j].rolled * 1.1 + j) * minf(absf(t.speed) / 9.0, 1.0)
	return -clampf(turn * t.speed * t.speed * 0.0062, -0.06, 0.06) + rough


func engine():
	return engines[current]


func choose(i: int) -> void:
	metro.hand_back(false)
	current = i
	if crew_button:
		_name_plates()


## A crew changing points for itself. False if a train is on them.
func set_points(end: Vector2i, to: int, by = null) -> bool:
	if crew.signals.locked(end, by):
		return false
	var at := plan.end_pos(end)
	for t in railway.trains:
		for p in t.samples():
			if p.distance_to(at) < 3.0:
				return false
	plan.points[end] = to
	sounds.points(Vector3(at.x, 0.5, at.y), near(Vector3(at.x, 0.5, at.y)))
	return true


func throw_points(end: Vector2i) -> void:
	if crew.signals.locked(end, engine().train):
		say("Those points are locked: a train has been given the road")
		sounds.touch("refuse")
		return
	var at := plan.end_pos(end)
	for t in railway.trains:
		for p in t.samples():
			if p.distance_to(at) < 3.0:
				say("A train is standing on those points")
				return
	plan.points[end] = 1 - plan.points[end]
	sounds.clunk()


# --- every frame ----------------------------------------------------------

## People, animals, road traffic, boats and the little scenes, a picture at a time like stop-motion.
func _props(delta: float) -> void:
	if stop_motion:
		frame += delta
		if frame < 1.0 / FRAMES:
			return
		delta = frame - fmod(frame, 1.0 / FRAMES)
		frame -= delta
	life.run(delta)
	stories.run(delta)
	upkeep.run(delta)
	grinding.run(delta)
	supply.run(delta)
	alpine.run(delta)
	flying.run(delta)
	tide.run(delta)
	quarrymen.run(delta)
	dockers.run(delta)
	metro.run(delta)
	loggers.run(delta)
	fairfolk.run(delta)
	people.run(delta)
	guards.run(delta)
	jobs.run(delta)
	gait.run(delta)               # last, when everybody is where they are going to be


## The trains always glide along. With everything in stop-motion their wheels and rods are only moved now
## and then, and the steam with them.
func _take_picture(delta: float) -> void:
	picture += delta
	turning = motion < 2 or picture >= 1.0 / FRAMES
	_pose_all()
	if not turning:
		turning = true
		return
	plume.run(minf(picture, 0.1))
	picture = fmod(picture, 1.0 / FRAMES) if motion == 2 else 0.0


## Time has been stopped: only looking about goes on.
func _still(delta: float) -> void:
	_place_camera(delta)
	clouds.hang(delta)
	_show_way_back(delta)
	note_time -= delta
	note.visible = note_time > 0.0
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	for e in engines:
		sounds.hush(e)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if warming:
		plume.run(0.0)
		return
	_keys(delta)
	if resting:
		_still(delta)
		return
	tables.run(delta)
	works.run(delta)
	crew.run(delta)
	railway.step(delta)
	_take_picture(delta)
	life.pass_time(delta)
	weather.run(delta)
	stories.smooth(delta)
	quarrymen.glide(delta)
	loggers.glide(delta)
	_props(delta)
	metro.glide(delta)
	_show_way_back(delta)
	_write_slip(delta)
	rate_in -= delta
	if show_rate and rate_in <= 0.0:
		rate_in = 0.5
		rate.text = "%d fps" % Engine.get_frames_per_second()
	for e in engines:
		var dim := smoothstep(-0.5, 10.0, depth(e.body.global_position))
		var now := Time.get_ticks_msec() * 0.001
		_light_engine(e, dim)
		e.fire.visible = dim > 0.01 and not e.wrecked and not e.is_diesel
		e.fire.light_energy = dim * (30.0 + 5.0 * sin(now * 11.0) * sin(now * 4.3))
	_tunnel_smoke(delta)
	gloom = lerpf(gloom, smoothstep(2.0, 16.0, depth(engine().body.global_position)), 1.0 - exp(-delta * 5.0))
	var inside := eye_inside()
	for e in engines:
		sounds.run(e, near(e.body.global_position), delta, smoothstep(0.0, 9.0, depth(e.body.global_position)), inside)
	sounds.run_wheels(railway, near, delta)
	rerail_button.visible = railway.is_wrecked()
	help_button.visible = not rerail_button.visible and supply.stranded()
	# A hand shows that a coupling can be parted; the couplings themselves say nothing.
	var parting: bool = not hook.is_empty() and drag == "" and hook[0] in railway.trains and hook[1] < hook[0].cars.size() - 1
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if parting or (train_under != null or line_under != null or table_under >= 0 or points_under.x >= 0 or story_under >= 0 and not builder.open) and drag == "" else Input.CURSOR_ARROW)
	var goal: float = life.dusk() if life.ticking else (1.0 if evening_on else 0.0)
	sun.rotation_degrees.x = lerpf(-41.0, -9.0 - 44.0 * sin(PI * clampf((life.hour - 5.0) / 16.0, 0.12, 0.88)), 1.0) if life.ticking else -41.0
	sun.rotation_degrees.y = lerpf(80.0, -40.0, clampf((life.hour - 5.0) / 16.0, 0.0, 1.0)) if life.ticking else 38.0
	if evening != goal or delta == 0.0:
		evening = move_toward(evening, goal, delta * 0.45)
		_apply_evening()
	elif sun.light_color == Color.WHITE:
		_apply_evening()
	_place_camera(delta)
	clouds.run(delta)
	if save_in > 0.0:
		save_in -= delta
		if save_in <= 0.0:
			save_now()
	else:
		save_in = 25.0
	note_time -= delta
	note.visible = note_time > 0.0


func _place_camera(delta: float) -> void:
	var e = engine()
	var loco: Node3D = metro.driving.engine if metro.driving else e.body
	var nose := Vector2(loco.global_position.x, loco.global_position.z)
	var middle := loco.global_position + Vector3.UP * 2.2
	var target := focus
	var eye: Vector3
	var fov := 32.0
	match VIEWS[view]:
		"Follow":
			focus = focus.lerp(middle, 1.0 - exp(-delta * 14.0))
			target = focus
			eye = target + _orbit()
		"Lineside":
			var best := spot
			for i in spots.size():
				if _spot_cost(i, nose) < _spot_cost(best, nose) - (14.0 if i != spot else 0.0):
					best = i
			spot = best
			eye = spots[spot]
			target = loco.global_position + Vector3.UP * 2.0
			fov = clampf(rad_to_deg(2.0 * atan(9.5 / eye.distance_to(target))), 14.0, 48.0)
		"Footplate":
			# Leaning out of the cab, looking along the boiler.
			fov = 58.0
			if metro.driving:                 # or through the front window of a subway train
				eye = metro.eye()[0]
				target = metro.eye()[1]
			else:
				var side := 1.0 if e.reverser >= 0.0 else -1.0
				var at: Vector3 = e.spec.eye
				if e.spec.has("both"):        # a cab at each end, and the driver is in the leading one
					at = Vector3(at.x * side, at.y, at.z * side)
				eye = loco.to_global(at)
				target = loco.to_global(at + Vector3(14.0 * side, -1.0, 0))
		_:
			eye = target + _orbit()
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 1.1)
		var j := shake * shake * eye.distance_to(target) * 0.012
		eye += Vector3(randf_range(-j, j), randf_range(-j, j), randf_range(-j, j))
	cam.near = 0.1 if VIEWS[view] == "Footplate" else clampf(eye.distance_to(target) * 0.006, 0.4, 5.0)   # the tunnel wall passes very close
	cam.look_at_from_position(eye, target)
	room.run(delta)                  # a wall that is now in the way goes
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-delta * 6.0)) if VIEWS[view] != "Lineside" else fov
	# Close work with a real lens throws the rest of the layout out of focus.
	var d := eye.distance_to(target)
	attrs.dof_blur_far_distance = d * 1.12 + 5.0
	attrs.dof_blur_far_transition = d * 1.4 + 10.0
	attrs.dof_blur_near_distance = d * 0.72
	attrs.dof_blur_near_transition = d * 0.55
	attrs.dof_blur_amount = clampf(7.0 / d, 0.035, 0.11)
	attrs.dof_blur_near_enabled = VIEWS[view] != "Footplate"
	lens.visible = tilt_shift and VIEWS[view] != "Footplate"


func _spot_cost(i: int, p: Vector2) -> float:
	return Vector2(spots[i].x, spots[i].z).distance_to(p)


func _orbit() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance


# --- input ----------------------------------------------------------------

func _keys(delta: float) -> void:
	var t = engine()
	var turn := 0.0
	var ours: bool = metro.driving != null
	if ours:
		metro.keys(delta)
	elif settings.held(KEY_UP): turn += 1.0
	elif settings.held(KEY_DOWN): turn -= 1.0
	if turn != 0.0:
		take_over()
		t.regulator = clampf(t.regulator + turn * delta * 0.5, 0.0, 1.0)
	if settings.held(KEY_SPACE) and not ours:
		take_over()
		t.regulator = move_toward(t.regulator, 0.0, delta * 3.0)
		t.brake = move_toward(t.brake, 1.0, delta * 2.0)
		space_brake = true
	elif space_brake:
		t.brake = 0.0
		space_brake = false
	var move := Vector2.ZERO
	if settings.held(KEY_A): move.x -= 1.0
	if settings.held(KEY_D): move.x += 1.0
	if settings.held(KEY_W): move.y -= 1.0
	if settings.held(KEY_S): move.y += 1.0
	if move != Vector2.ZERO:
		if view != 0:
			set_view(0)
		_pan(move.normalized() * distance * 0.7 * delta)


func _pan(by: Vector2) -> void:
	var v := by.rotated(-yaw)
	var r: Rect2 = land.bounds()
	focus.x = clampf(focus.x + v.x, r.position.x + 4.0, r.end.x - 4.0)
	focus.z = clampf(focus.z + v.y, r.position.y + 4.0, r.end.y - 4.0)


func _unhandled_input(e: InputEvent) -> void:
	if warming:
		return
	if builder.open and builder.input(e):
		return
	# turning the wheel over a panel is for the panel, even when it has nowhere further to go
	var wheel: bool = e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
	if (wheel or e is InputEventMagnifyGesture or e is InputEventPanGesture) and get_viewport().gui_get_hovered_control() != null:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed:
				press_at = e.position
				tidy.close()
			elif e.position.distance_to(press_at) < 6.0 and ui.visible and not (builder.open and builder.tool in ["track", "road", "table"]):
				tidy.ask(e.position)
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				tidy.close()
				press_at = e.position
				_find_hook(e.position)
			elif e.position.distance_to(press_at) < 6.0 and not hook.is_empty():
				uncouple(hook[0], hook[1])
			elif e.position.distance_to(press_at) < 6.0 and train_under != null and train_under in engines:
				choose(engines.find(train_under))
				say(train_under.title)
				sounds.touch("press")
				train_under = null
			elif e.position.distance_to(press_at) < 6.0 and line_under != null and not builder.open:
				metro.take(line_under)
				sounds.touch("press")
				line_under = null
			elif e.position.distance_to(press_at) < 6.0 and points_under.x >= 0:
				throw_points(points_under)
			elif e.position.distance_to(press_at) < 6.0 and table_under >= 0:
				tables.turn(table_under)
			elif e.position.distance_to(press_at) < 6.0 and story_under >= 0 and not builder.open:
				stories.click(story_under)
		match e.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT when e.button_index == MOUSE_BUTTON_RIGHT or not builder.open:
				drag = "orbit" if e.pressed else ""
			MOUSE_BUTTON_MIDDLE:
				drag = "pan" if e.pressed else ""
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(distance * pow(0.9, settings.p.zoom / 100.0), 11.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(distance * pow(1.1, settings.p.zoom / 100.0), farthest())
	elif e is InputEventMouseMotion:
		if not builder.open:
			_find_hook(e.position)
		if drag == "orbit":
			yaw -= e.relative.x * 0.005 * settings.p.look / 100.0
			pitch = clampf(pitch + e.relative.y * 0.004 * settings.p.look / 100.0 * (-1.0 if settings.p.flip else 1.0), 0.03, 1.45)
		elif drag == "pan":
			if view != 0:
				set_view(0)
			_pan(-e.relative * distance * 0.0007)
	elif e is InputEventMagnifyGesture:
		distance = clampf(distance / e.factor, 11.0, 260.0)
	elif e is InputEventKey and settings.meant(e.keycode) == KEY_H and not e.echo:
		blow(e.pressed)
	elif e is InputEventKey and e.pressed and not e.echo:
		match settings.meant(e.keycode):
			KEY_R: reverse()
			KEY_C: next_view()
			KEY_L: toggle_evening()
			KEY_X: _uncouple_engine()
			KEY_T: railway.rerail()
			KEY_G: _turn_nearest()
			KEY_K: toggle_crashes()
			KEY_B: toggle_build()
			KEY_P: toggle_crew()
			KEY_M: toggle_shop()
			KEY_LEFT: _notch(-0.2)
			KEY_RIGHT: _notch(0.2)
			KEY_TAB: choose(current if metro.driving else (current + 1) % engines.size())
			KEY_U: hide_ui(ui.visible)
			KEY_ESCAPE:
				if not ui.visible:
					hide_ui(false)
				elif tidy.visible:
					tidy.close()
				elif shop.panel.visible:
					toggle_shop()
				else:
					toggle_options()
			KEY_O: toggle_options()
			KEY_J: toggle_jobs()
			KEY_E: if metro.driving: metro.doors(not metro.driving.wide)
			KEY_DELETE: tidy.quick(get_viewport().get_mouse_position())


func reverse() -> void:
	if metro.driving:
		say("These trains only go the one way round")
		return
	var t = engine()
	if t.speed != 0.0:
		say("Stop before changing direction")
		return
	take_over()
	t.reverser = -signf(t.reverser) if t.reverser != 0.0 else 1.0
	sounds.notch()


func _notch(by: float) -> void:
	if metro.driving:
		return
	var t = engine()
	var to := clampf(snappedf(t.reverser + by, 0.2), -1.0, 1.0) if not t.is_diesel else clampf(signf(t.reverser) + signf(by), -1.0, 1.0)
	if to != t.reverser:
		take_over()
		t.reverser = to
		sounds.notch()


# --- couplings ------------------------------------------------------------

func _hook_place(t, i: int) -> Vector3:
	return t.place(t.origins[i] + t.cars[i].behind()) + Vector3.UP * (plan.rail_top + 1.3)


## Is the pointer over a coupling?
func _find_hook(at: Vector2) -> void:
	hook = []
	var spot: Vector2 = builder.on_land(at) if not tables.ids().is_empty() else Vector2.INF
	train_under = null if builder.open else _engine_at(at)
	table_under = tables.under(spot) if spot != Vector2.INF else -1
	points_under = works.points_at(cam, at)
	story_under = stories.find(cam, at)
	line_under = metro.find(cam, at) if not builder.open and train_under == null else null
	var best := 20.0
	for t in railway.trains:
		if t.held:
			continue
		for i in t.cars.size() - 1:
			if _fixed(t, i):
				continue
			var p := _hook_place(t, i)
			if cam.is_position_behind(p):
				continue
			var d := cam.unproject_position(p).distance_to(at)
			if d < best:
				best = d
				hook = [t, i]


## An engine and its tender stay together.
func _fixed(t, i: int) -> bool:
	var a = t.cars[i]
	var b = t.cars[i + 1]
	return a.spec.get("with", "") == b.kind and a.face > 0 or b.spec.get("with", "") == a.kind and b.face < 0


func uncouple(t, i: int) -> void:
	if not t in railway.trains or i >= t.cars.size() - 1:
		return
	if absf(t.speed) > 3.0:
		say("Slow down before uncoupling")
		return
	sounds.clash(_hook_place(t, i), near(_hook_place(t, i)), 1.5)
	railway.trains.append(t.cut(i))
	hook = []
	say("Uncoupled")


## The engine of whichever train is at this place on the screen, unless something stands in front of it, or it
## is the one being driven already.
func _engine_at(at: Vector2):
	var from := cam.project_ray_origin(at)
	var ray := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(at) * 1400.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit or not hit.collider.has_meta("vehicle"):
		return null
	var v = hit.collider.get_meta("vehicle")
	if v.train == null or v.wrecked or engine().train == v.train and (v == engine() or not v in engines):
		return null
	if v in engines:
		return v
	var all: Array = v.train.engines()
	return all[0] if not all.is_empty() else null


## Cut the engine off from whatever it is hauling.
func _uncouple_engine() -> void:
	var e = engine()
	if e.wrecked or e.train.cars.size() < 2:
		say("Nothing is coupled to this engine")
		return
	var i: int = e.train.cars.find(e)
	for k in [i, i - 1, i + 1, i - 2]:
		if k >= 0 and k < e.train.cars.size() - 1 and not _fixed(e.train, k):
			uncouple(e.train, k)
			return
	say("Nothing is coupled to this engine")


## Work the turntable nearest to the engine being driven.
func _turn_nearest() -> void:
	var p: Vector3 = engine().body.global_position
	var id: int = tables.nearest(Vector2(p.x, p.z))
	if id < 0:
		say("There is no turntable on this layout")
	else:
		tables.turn(id)


func toggle_crashes() -> void:
	railway.derailing = not railway.derailing
	crash_button.text = "On" if railway.derailing else "Off"


func blow(on: bool) -> void:
	whistling = on
	if metro.driving:
		metro.blow(on)
		return
	sounds.whistle(on, engine())


func next_view() -> void:
	set_view((view + 1) % VIEWS.size())


func set_view(i: int) -> void:
	view = i
	if VIEWS[view] == "Follow":
		distance = minf(distance, 48.0)
	for b in [view_button, view_button_back]:
		b.text = "Camera: " + VIEWS[view]


## Daylight, evening, or let the clock run.
func toggle_evening() -> void:
	if life.ticking:
		life.ticking = false
		evening_on = false
	elif evening_on:
		life.ticking = true
		life.hour = 5.5
	else:
		evening_on = true
	_name_plates()


func _name_plates() -> void:
	crew_button.text = "Crew drives" if engine().crew and metro.driving == null else "You drive"
	rate.visible = show_rate
	if settings.panel:
		settings.show_all()


func toggle_crew() -> void:
	if metro.driving:
		metro.hand_back()
		return
	engine().crew = not engine().crew
	engine().regulator = 0.0
	engine().brake = 0.0
	_name_plates()
	say("The crew is driving. Touch any control to take over" if engine().crew else "You have the engine")


## The player has laid a hand on the controls.
func take_over() -> void:
	if engine().crew:
		engine().crew = false
		_name_plates()


# --- the train collection, and looking about ------------------------------

func toggle_shop() -> void:
	if builder.open:
		toggle_build()
	shop.open(not shop.panel.visible)
	sounds.touch("drawer_open" if shop.panel.visible else "drawer_shut")
	_show_jobs()
	options.visible = false
	_show_consoles()


## Remove a vehicle altogether.
func discard(v) -> void:
	railway.vehicles.erase(v)
	railway.forget(v)
	if v in engines:
		var driving = engine()
		engines.erase(v)
		current = maxi(engines.find(driving), 0)
		sounds.drop(v)
		plume.forget()
	night_lights = night_lights.filter(func(l): return is_instance_valid(l[0]) and not v.body.is_ancestor_of(l[0]))
	v.train = null
	v.body.queue_free()


## Lift a vehicle out of its train, leaving the rest where it stands.
func withdraw(v) -> void:
	var t = v.train
	if t != null:                         # lying beside the track it is in no train
		var i: int = t.cars.find(v)
		if i < t.cars.size() - 1:
			var rest = t.cut(i)
			rest.held = t.held
			railway.trains.append(rest)
		if i > 0:
			t.cut(i - 1)
		else:
			railway.trains.erase(t)
	hook = []
	discard(v)


## Where a game begins, and what you come back to in another room: the whole railway, from the front and a little to one side.
func opening_view() -> void:
	set_view(0)
	yaw = [-0.4, -0.36, -0.45, -0.4][maxi(room.kind, 0)]
	pitch = 0.5
	var all: Rect2 = land.bounds()
	focus = Vector3(all.get_center().x, 0.0, all.get_center().y)
	var back := _orbit().normalized()
	var across := Vector3.UP.cross(back).normalized()
	var up := back.cross(across)
	var screen := get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(16.0))
	var wide := tall * screen.x / screen.y
	distance = 0.0
	for c in [all.position, all.end, Vector2(all.position.x, all.end.y), Vector2(all.end.x, all.position.y)]:
		var q := Vector3(c.x, 0.0, c.y) - focus
		distance = maxf(distance, q.dot(back) + maxf(absf(q.dot(across)) / wide, absf(q.dot(up)) / tall / 0.8))
	distance = clampf(distance, 92.0, farthest())
	focus += Vector3(back.x, 0.0, back.z) * distance * 0.09       # clear of the cab controls
	_place_camera(0.0)
	room.run(10.0)                   # the walls in the way are gone from the first


func farthest() -> float:
	return 420.0 + 130.0 * (land.boards.size() - 1)


func show_spot(p: Vector2) -> void:
	set_view(0)
	focus = Vector3(p.x, 2.0, p.y)
	distance = minf(distance, 70.0)


func look_at_place(id: int) -> void:
	if scenery.items.has(id):
		show_spot(Vector2(scenery.items[id].x, scenery.items[id].z))


func say(text: String) -> void:
	note.text = text
	note_time = 3.0


# --- controls on screen ---------------------------------------------------

func _build_ui() -> void:
	var glass := CanvasLayer.new()
	glass.layer = 0                          # under the buttons and panels, which stay sharp
	add_child(glass)
	lens = ColorRect.new()
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens.material = ShaderMaterial.new()
	lens.material.shader = preload("res://shaders/tiltshift.gdshader")
	glass.add_child(lens)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = preload("res://assets/fonts/Cabin.ttf")
	th.default_font_size = 20
	th.set_color("font_color", "Label", Color("f2ead6"))
	ui.theme = th
	layer.add_child(ui)

	for what in ["frame", "cab"]:
		var c := Console.new()
		c.setup(self, what)
		ui.add_child(c)
		consoles.append(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if what == "frame" else Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
		c.position.x += 14.0 if what == "frame" else -14.0

	metro.panel = Motor.new()                # in the place of the cab, while one of Downtown's trains is driven
	metro.panel.setup(self, "motor")
	metro.panel.visible = false
	ui.add_child(metro.panel)
	metro.panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	metro.panel.position.x -= 14.0

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	ui.add_child(row)
	rate = Label.new()
	rate.add_theme_stylebox_override("normal", enamel(10))
	rate.custom_minimum_size.x = 96
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rate.size_flags_vertical = Control.SIZE_FILL
	rate.visible = false
	row.add_child(rate)
	view_button = _plate(row, "", next_view, 210)
	crew_button = _plate(row, "You drive", toggle_crew)
	_plate(row, "Options", toggle_options, 140)
	rerail_button = _plate(ui, "Re-rail", railway.rerail, 140)
	rerail_button.position = Vector2(300, 18)
	rerail_button.visible = false
	help_button = _plate(ui, "Call for help", supply.call_help, 190)
	help_button.position = Vector2(300, 18)
	help_button.visible = false
	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.position = Vector2(18, 18)
	ui.add_child(left)
	build_button = _plate(left, "Build", toggle_build, 130)
	_plate(left, "Trains", toggle_shop, 130)
	builder.build_ui(ui)
	jobs.build_ui(ui)
	shop.build_ui(ui)
	_build_options()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	note = Label.new()
	note.add_theme_stylebox_override("normal", enamel(16))
	note.add_theme_font_size_override("font_size", 24)
	ui.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.position.y = 26
	note.visible = false
	tidy = Tidy.new()
	tidy.setup(self, ui)
	# what the train under the pointer is doing
	slip = Label.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color("e9dfc6")
	s.border_color = Color("8a744c")
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(9)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 3
	slip.add_theme_stylebox_override("normal", s)
	slip.add_theme_color_override("font_color", Color("2b2115"))
	slip.add_theme_font_size_override("font_size", 18)
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.visible = false
	ui.add_child(slip)
	# The one thing left when everything is hidden. It shows itself only when the pointer goes to the
	# top of the screen, and for a moment at first so that the way back is known.
	back = Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.theme = th
	back.visible = false
	layer.add_child(back)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	back.add_child(b)
	view_button_back = _plate(b, "", next_view, 210)
	_plate(b, "Show controls", func(): hide_ui(false))
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	set_view(view)
	_name_plates()


## Hide everything on the screen but the railway, or bring it back.
func hide_ui(hide: bool) -> void:
	if hide == not ui.visible:
		return
	if hide and builder.open:
		toggle_build()
	if hide and shop.panel.visible:
		toggle_shop()
	options.visible = false
	ui.visible = not hide
	back.visible = hide
	back_for = 4.0
	back.modulate.a = 1.0


func _show_way_back(delta: float) -> void:
	if not back.visible:
		return
	var at := back.get_local_mouse_position()
	if at.y >= 0.0 and at.y < 90.0 and at.x > back.size.x * 0.5:
		back_for = maxf(back_for, 1.0)
	back_for -= delta
	back.modulate.a = move_toward(back.modulate.a, 1.0 if back_for > 0.0 else 0.0, delta * 3.0)


## Everything that is set now and then rather than used all the time.
func _build_options() -> void:
	settings.build(ui)
	options = settings.panel
	settings.apply()


func toggle_options() -> void:
	options.visible = not options.visible
	sounds.touch("drawer_open" if options.visible else "drawer_shut")
	if options.visible and shop.panel.visible:
		shop.open(false)
		_show_jobs()
		_show_consoles()


func toggle_console(i: int) -> void:
	wanted[i] = not wanted[i]
	_show_consoles()
	changed()


func _show_consoles() -> void:
	for i in consoles.size():
		consoles[i].visible = wanted[i] and not shop.panel.visible and not builder.open and not (i == 1 and metro.driving)
		if i < console_buttons.size():
			console_buttons[i].text = "Shown" if wanted[i] else "Hidden"
	if metro.panel:
		metro.panel.visible = metro.driving != null and wanted[1] and not shop.panel.visible and not builder.open


## Point at a train, and a small label beside the pointer says which it is and what it is about.
func _write_slip(delta: float, at := get_viewport().get_mouse_position()) -> void:
	slip_in -= delta
	if slip_in <= 0.0:
		slip_in = 0.2
		var v = null
		if drag == "" and ui.visible and not builder.open and not tidy.visible and get_viewport().gui_get_hovered_control() == null and get_viewport().get_visible_rect().has_point(at):
			v = tidy.vehicle_at(at)
		slip.visible = v != null and v.train != null
		if slip.visible:
			var e = crew._driver(v.train)
			var all: Array = v.train.engines()
			if e == null and not all.is_empty():
				e = all[0]
			var words := "No. %d    %s" % [e.number, crew.orders(v.train)] if e != null else crew.orders(v.train)
			if slip.text != words:
				slip.text = words
				slip.reset_size()
	if slip.visible:
		var p: Vector2 = ui.get_global_transform().affine_inverse() * at
		slip.position = (p + Vector2(18, -slip.size.y - 12)).clamp(Vector2(8, 8), (ui.size - slip.size - Vector2(8, 8)).max(Vector2(8, 8)))


func toggle_jobs() -> void:
	jobs.shown = not jobs.shown
	settings._keep()
	_show_jobs()


func _show_jobs() -> void:
	if jobs.board:
		jobs.board.visible = jobs.shown and not shop.panel.visible
	if jobs_button:
		jobs_button.text = "Shown" if jobs.shown else "Hidden"


## An engraved brass plate that works as a button.
func _plate(parent: Node, text: String, action: Callable, width := 196) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in [["normal", 1.0], ["hover", 1.14], ["pressed", 0.82]]:
		var s := StyleBoxTexture.new()
		s.texture = preload("res://assets/ui/plate.png")
		s.set_texture_margin_all(20)
		s.modulate_color = Color(state[1], state[1], state[1])
		s.set_content_margin_all(12)
		s.content_margin_left = 22
		s.content_margin_right = 22
		b.add_theme_stylebox_override(state[0], s)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("2a1b0a"))
	b.button_down.connect(func(): sounds.touch("press"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func toggle_build() -> void:
	builder.set_open(not builder.open)
	sounds.touch("drawer_open" if builder.open else "drawer_shut")
	build_button.text = "Drive" if builder.open else "Build"
	shop.panel.visible = false
	options.visible = false
	_show_consoles()
	_show_jobs()
	if builder.open:
		set_view(0)
		pitch = maxf(pitch, 0.75)
		distance = maxf(distance, 75.0)


## Varnished board, for trays and cabinets.
func timber(pad: float) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = preload("res://assets/ui/timber.png")
	s.set_texture_margin_all(22)
	s.set_content_margin_all(pad + 8)
	return s


## A printed catalogue card.
func paper(b: Button) -> void:
	b.button_down.connect(func(): sounds.touch("card"))
	for state in [["normal", Color("e9dfc6")], ["hover", Color("f6eed9")], ["pressed", Color("d8c9a4")]]:
		var s := StyleBoxFlat.new()
		s.bg_color = state[1]
		s.border_color = Color("8a744c")
		s.set_border_width_all(1)
		s.set_corner_radius_all(3)
		s.set_content_margin_all(6)
		s.shadow_color = Color(0, 0, 0, 0.4)
		s.shadow_size = 3
		b.add_theme_stylebox_override(state[0], s)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("2b2115"))


## Vitreous enamel, as on a station sign.
func enamel(pad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("173a2c")
	s.border_color = Color("e9e1c8")
	s.set_border_width_all(2)
	s.set_corner_radius_all(5)
	s.set_expand_margin_all(2)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 6
	return s
