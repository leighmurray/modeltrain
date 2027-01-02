extends VBoxContainer
## The building catalogue: everything there is to put on the table, sorted into drawers, with a search, a drawer of favourites
## and one of what was used last. A thing may lie in more than one drawer. The favourites belong to the computer, not to the layout.

const Scenery = preload("res://scripts/scenery.gd")
const Stories = preload("res://scripts/stories.gd")
const FILE := "user://catalogue.cfg"
const LATELY := 18
const DRAWERS := {
	"Railway": ["station", "halt", "platform", "terminus", "turntable", "signal_box", "signal", "platform_lamp", "water_tower", "water_crane", "fuel_point", "footbridge", "lineside_hut", "coal_stage", "loading_gauge", "luggage_trolley", "coach_body"],
	"Homes": ["cottage", "house_brick", "house_stone", "house_white", "terrace", "townhouse_red", "townhouse_stone", "townhouse_white", "chalet", "bunkhouse", "bungalow", "semi", "gypsy_caravan", "coach_body"],
	"Town": ["shop", "inn", "church", "alpine_church", "bandstand", "marquee", "hoarding", "castle", "school", "garage", "forge", "fire_station", "cinema", "windmill", "market_cross", "market_stall"],
	"Downtown": ["tower_deco", "tower_black", "office_block", "walkup_red", "walkup_tan", "walkup_brown", "corner_hotel", "picture_palace", "mercer_station", "umbrella_canopy", "diner", "newsstand", "hotdog_cart", "fire_hydrant", "street_light", "subway_entrance", "yellow_cab"],
	"Street": ["phone_box", "post_box", "bench", "platform_lamp", "hoarding", "tea_table", "bunting", "telegraph", "gas_lamp", "signpost", "village_pump", "horse_trough", "market_cross", "market_stall", "iron_railings"],
	"Vehicles": ["car", "lorry", "broken_lorry", "bus", "bicycle", "hay_cart", "bowser", "tractor", "steam_roller", "horse_and_cart", "gypsy_caravan"],
	"People": ["figure0", "figure1", "figure2", "angler", "wedding", "faller", "dog_walker", "children", "farmer", "gardener"],
	"Animals": ["cow", "sheep", "bear", "seal", "horse", "pig", "goat", "hens", "ducks", "dog", "deer", "fox"],
	"Farm": ["barn", "hay_barn", "hay_cart", "churns", "scarecrow", "fence", "cow", "sheep", "dutch_barn", "haystack", "henhouse", "pigsty", "trough", "beehives", "field_gate", "tractor", "horse_and_cart", "farmer", "horse", "pig", "goat", "hens", "ducks", "drystone_wall", "hedge", "windmill"],
	"Garden": ["greenhouse", "allotment", "flower_bed", "garden_pond", "swing", "beehives", "apple_tree", "hedge", "picket_fence", "brick_wall", "gardener", "children", "bench", "tea_table", "reeds"],
	"Trees": ["tree0", "tree1", "tree2", "tree3", "tree4", "tree5", "tree6", "bush", "weeds", "stump", "apple_tree", "hedge", "reeds", "flower_bed"],
	"Walls": ["fence", "quay_wall", "hedge", "drystone_wall", "brick_wall", "picket_fence", "iron_railings", "field_gate"],
	"Works": ["colliery", "merchant", "creamery", "goods_shed", "mill", "sawmill", "crusher", "fish_market", "stone_shed", "stone_stack", "rocks", "caban", "drum_house", "crates", "barrels"],
	"Harbour": ["quay_wall", "pier", "lighthouse", "harbour_crane", "net_loft", "fish_market", "puffer", "fishing_boat", "rowing_boat", "buoy", "angler", "crates", "barrels", "lobster_pots", "container_ship", "tug", "quay_crane", "yard_crane", "reach_stacker", "box_stack", "box_lorry", "dock_office", "customs", "light_mast", "castle", "refuge_box", "withy", "seal"],
	"Mountain": ["chalet", "alpine_church", "mountain_hut", "hay_barn", "cable_station", "summit_cross", "rocks"],
	"Forest": ["sawmill", "burner", "bunkhouse", "cookhouse", "faller", "bear", "log_pile", "plank_stack", "stump", "tree6", "tree2", "deer", "fox"],
	"Fair": ["garden_gate", "garden_palace", "garden_fountain", "pagoda", "peacock_theatre", "coaster", "dragon_boat", "parterre", "garden_lamp", "lantern_string", "gallopers", "helter_skelter", "big_wheel", "chair_o_planes", "swing_boats", "dodgems", "fair_organ", "coconut_shy", "hoopla", "shooting_gallery", "striker", "punch_and_judy", "toffee_stall", "showmans_engine", "living_wagon", "fair_arch", "fairy_lights", "marquee", "bunting", "tea_table", "balloon"],
	"Airfield": ["hangar", "watch_office", "windsock", "landing_circle", "signals_square", "bowser", "workshop", "marquee", "tea_table", "bunting", "rapide", "tiger_moth", "autogiro", "balloon"],
}
# other words that somebody might look for a thing by
const WORDS := {
	"tree0": "tree", "tree1": "tree", "tree2": "tree pine christmas", "tree3": "tree", "tree4": "tree", "tree5": "tree", "tree6": "tree pine christmas", "bush": "hedge shrub", "weeds": "grass plants flowers",
	"tower_deco": "skyscraper building city", "tower_black": "skyscraper building city", "office_block": "building city bank", "walkup_red": "apartment building fire escape shop", "walkup_tan": "apartment building fire escape shop", "walkup_brown": "apartment building fire escape shop", "corner_hotel": "building city", "picture_palace": "cinema theatre movie", "mercer_station": "terminal railway building head house clock taxi porter", "umbrella_canopy": "platform roof shelter station", "diner": "cafe restaurant food", "newsstand": "kiosk papers", "hotdog_cart": "food stall", "street_light": "lamp", "subway_entrance": "metro underground stairs", "yellow_cab": "taxi car",
	"container_ship": "boat cargo dock", "tug": "tugboat boat dock", "quay_crane": "ship to shore gantry dock", "yard_crane": "gantry boxes goods dock", "reach_stacker": "boxes goods forklift dock", "box_stack": "shipping boxes", "box_lorry": "truck shipping boxes", "dock_office": "building", "customs": "inspection border building", "light_mast": "floodlight lamp", 
	"inn": "pub hotel", "church": "chapel", "phone_box": "kiosk red", "post_box": "letter mail", "platform_lamp": "light", "puffer": "ship boat", "hangar": "aeroplane shed", "rapide": "aeroplane plane", "tiger_moth": "aeroplane plane",
	"autogiro": "helicopter", "broken_lorry": "truck", "lorry": "truck", "car": "automobile", "bicycle": "bike", "figure0": "man person worker", "figure1": "man person passenger", "figure2": "woman person", "telegraph": "wire post",
	"colliery": "mine pit coal", "mill": "water wheel", "hoarding": "poster advert sign", "bench": "seat", "burner": "chimney", "angler": "fisherman fishing", "wedding": "bride church", "marquee": "fair show", "rocks": "stones boulders",
	"garden_gate": "entrance arch dome tivoli", "garden_palace": "moorish hotel restaurant tivoli", "garden_fountain": "water jets tivoli", "pagoda": "chinese tower tivoli", "peacock_theatre": "pantomime stage tivoli", "coaster": "roller coaster mountain ride tivoli", "dragon_boat": "lake rowing tivoli", "parterre": "tulips flowers garden", "garden_lamp": "street light", "lantern_string": "paper lanterns lights",
	"gallopers": "carousel merry go round roundabout horses ride", "helter_skelter": "slide tower ride", "big_wheel": "ferris wheel ride", "chair_o_planes": "chairoplanes swings ride carousel", "swing_boats": "ride", "dodgems": "bumper cars ride", "fair_organ": "music band", "coconut_shy": "stall game", "hoopla": "stall game rings", "shooting_gallery": "rifles ducks stall game", "striker": "high striker hammer bell game", "punch_and_judy": "puppets show", "toffee_stall": "sweets food stall", "showmans_engine": "traction engine steam dynamo", "living_wagon": "caravan showman", "fair_arch": "entrance gate", "fairy_lights": "lamps bulbs string",
	"horse": "shire pony animal", "pig": "sow animal", "goat": "animal", "deer": "stag buck animal", "dog": "collie animal", "fox": "animal", "hens": "chickens poultry birds animal", "ducks": "ducklings birds animal", "henhouse": "chickens coop", "haystack": "hay straw stack", "dutch_barn": "hay shed", "greenhouse": "glasshouse tomatoes", "allotment": "vegetables shed plot", "beehives": "bees honey", "trough": "horse water", "apple_tree": "fruit orchard", "flower_bed": "flowers border garden", "reeds": "rushes pond", "garden_pond": "water lilies", "swing": "playground", "dog_walker": "man person", "children": "kids boy girl person", "farmer": "man person", "gardener": "man person digging", "gas_lamp": "light street lamp", "village_pump": "water well", "signpost": "fingerpost sign", "bungalow": "house home", "semi": "semi detached house home", "garage": "petrol pumps filling station", "forge": "blacksmith smithy", "school": "bell children", "market_cross": "monument memorial", "cinema": "cinema theatre film regal", "market_stall": "fruit greengrocer shop", "windmill": "flour mill", "fire_station": "fire engine", "gypsy_caravan": "wagon travellers", "steam_roller": "traction engine road", "horse_and_cart": "wagon farm", "footbridge": "bridge crossing", "loading_gauge": "gauge", "lineside_hut": "shed cabin gang", "luggage_trolley": "suitcases barrow", "coach_body": "carriage home", "coal_stage": "coaling", "hedge": "bush", "drystone_wall": "stone", "field_gate": "farm",
}


## A star in the corner of a card: an outline, or filled in when the thing is a favourite.
class Star extends Button:
	var on := false
	func _draw() -> void:
		var pts := PackedVector2Array()
		for k in 10:
			pts.append(size / 2.0 + Vector2.UP.rotated(TAU * k / 10.0) * (10.0 if k % 2 == 0 else 4.3))
		if on:
			draw_colored_polygon(pts, Color("1f3558"))
		pts.append(pts[0])
		draw_polyline(pts, Color("1f3558") if on or is_hovered() else Color("8a744c"), 1.6, true)


var game
var builder
var drawers: GridContainer
var grid: GridContainer
var scroll: ScrollContainer
var search: LineEdit
var hint: Label
var body: HBoxContainer
var none: Label
var drawer := "Railway"
var favourites: Array = []
var lately: Array = []
var plates := {}
var cards := {}                # kind -> its card, of those on show


func setup(g, b) -> void:
	game = g
	builder = b
	var f := ConfigFile.new()
	if not OS.has_environment("MODELTRAIN_TEST") and f.load(FILE) == OK:
		favourites = Array(f.get_value("catalogue", "favourites", [])).filter(func(k): return Scenery.KINDS.has(k))
		lately = Array(f.get_value("catalogue", "lately", [])).filter(func(k): return Scenery.KINDS.has(k))
	add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	search = LineEdit.new()
	search.placeholder_text = "Search"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(348, 38)
	search.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("f6eed9") if state == "focus" else Color("e9dfc6")
		s.border_color = Color("1f3558") if state == "focus" else Color("8a744c")
		s.set_border_width_all(2 if state == "focus" else 1)
		s.set_corner_radius_all(3)
		s.content_margin_left = 10
		s.content_margin_right = 8
		search.add_theme_stylebox_override(state, s)
	search.add_theme_color_override("font_color", Color("2b2115"))
	search.add_theme_color_override("caret_color", Color("2b2115"))
	search.add_theme_color_override("font_placeholder_color", Color("7a6a4c"))
	for c in ["clear_button_color", "clear_button_color_pressed"]:
		search.add_theme_color_override(c, Color("2b2115"))
	search.text_changed.connect(func(_t): show_cards())
	search.text_submitted.connect(func(_t):
		if not cards.is_empty():
			choose(cards.keys()[0])
		search.release_focus())
	top.add_child(search)
	hint = Label.new()
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	hint.add_theme_font_size_override("font_size", 19)
	top.add_child(hint)
	body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	drawers = GridContainer.new()
	drawers.columns = 3
	drawers.add_theme_constant_override("h_separation", 4)
	drawers.add_theme_constant_override("v_separation", 4)
	drawers.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(drawers)
	for name in ["Favourites", "Lately"] + DRAWERS.keys():
		var p: Button = game._plate(drawers, name, func(): open(name), 113)
		p.clip_text = true
		p.custom_minimum_size.y = 33
		p.add_theme_font_size_override("font_size", 16)
		for state in ["normal", "hover", "pressed"]:
			var box: StyleBoxTexture = p.get_theme_stylebox(state).duplicate()
			box.set_texture_margin_all(13)
			box.set_content_margin_all(3)
			p.add_theme_stylebox_override(state, box)
		plates[name] = p
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1112, 248)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var inside := VBoxContainer.new()
	scroll.add_child(inside)
	none = Label.new()
	none.custom_minimum_size = Vector2(1090, 110)
	none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inside.add_child(none)
	grid = GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	inside.add_child(grid)


func _keep() -> void:
	if OS.has_environment("MODELTRAIN_TEST"):
		return
	var f := ConfigFile.new()
	f.set_value("catalogue", "favourites", favourites)
	f.set_value("catalogue", "lately", lately)
	f.save(FILE)


## Open a drawer, and take up the first thing in it unless what is in hand is there too.
func open(name: String) -> void:
	drawer = name
	search.text = ""
	body.visible = true
	show_cards()
	scroll.set_deferred("scroll_vertical", 0)
	if not cards.is_empty() and not cards.has(builder.kind):
		choose(cards.keys()[0])
	elif Scenery.KINDS.has(builder.kind):
		choose(builder.kind)


func showing() -> Array:
	var words := search.text.to_lower().split(" ", false)
	if words.is_empty():
		return favourites if drawer == "Favourites" else lately if drawer == "Lately" else DRAWERS[drawer]
	var found := []
	for k in Scenery.KINDS:
		if Scenery.KINDS[k].group == "":
			continue
		var name: String = Scenery.label(k).to_lower()
		var all: String = name + " " + WORDS.get(k, "")
		for d in DRAWERS:
			if k in DRAWERS[d]:
				all += " " + d.to_lower()
		if Array(words).all(func(w): return all.contains(w)):
			found.append([0 if name.begins_with(words[0]) else 1 if name.contains(words[0]) else 2, name, k])
	found.sort()
	return found.map(func(r): return r[2])


func show_cards() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	cards.clear()
	for k in showing():
		_card(k)
	for name in plates:                      # marked, as well as lit
		var on: bool = name == drawer and search.text.strip_edges() == ""
		plates[name].text = "› " + name if on else name
		plates[name].self_modulate = Color(1.18, 1.18, 1.1) if on else Color(0.82, 0.82, 0.82)
	none.visible = cards.is_empty()
	none.text = "Nothing is called that" if search.text.strip_edges() != "" else "Click the star on a card to keep it here" if drawer == "Favourites" else "What you put down is kept here, to be found again"
	_mark()


func _card(k: String) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(130, 118)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = true
	b.clip_text = true
	b.text = Scenery.label(k)
	b.add_theme_font_size_override("font_size", 15)
	game.paper(b)
	b.pressed.connect(choose.bind(k))
	b.mouse_entered.connect(func(): hint.text = about(k))
	b.mouse_exited.connect(func(): hint.text = about(builder.kind))
	grid.add_child(b)
	cards[k] = b
	var star := Star.new()
	star.flat = true
	star.focus_mode = Control.FOCUS_NONE
	star.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	star.on = k in favourites
	star.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	star.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	b.add_child(star)
	star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	star.offset_left = -30
	star.offset_bottom = 30
	star.pressed.connect(func():
		like(k)
		star.on = k in favourites
		star.queue_redraw())
	star.mouse_entered.connect(func(): hint.text = "Take it out of your favourites" if star.on else "Keep it with your favourites")
	game.studio.shoot(Scenery.KINDS[k].get("model", k), {}, func(t): if is_instance_valid(b): b.icon = t)


func like(k: String) -> void:
	if k in favourites:
		favourites.erase(k)
	else:
		favourites.append(k)
	game.sounds.touch("card")
	_keep()


## Something has been put down.
func used(k: String) -> void:
	if not lately.is_empty() and lately[0] == k:
		return
	lately.erase(k)
	lately.push_front(k)
	lately = lately.slice(0, LATELY)
	_keep()


func choose(k: String) -> void:
	builder.choose(k)
	hint.text = about(k)
	_mark()


## The card of what is in hand has a heavy edge.
func _mark() -> void:
	for k in cards:
		var s: StyleBoxFlat = cards[k].get_theme_stylebox("normal").duplicate()
		s.border_color = Color("1f3558") if k == builder.kind else Color("8a744c")
		s.set_border_width_all(4 if k == builder.kind else 1)
		cards[k].add_theme_stylebox_override("normal", s)


## What it is for and how it is put down, in a line.
static func about(k: String) -> String:
	var spec: Dictionary = Scenery.KINDS[k]
	var say := []
	if spec.has("about"):
		say.append(spec.about)
	if spec.get("role", "") == "goods":
		var does := []
		if not spec.makes.is_empty():
			does.append("sends out " + " and ".join(spec.makes))
		if not spec.wants.is_empty():
			does.append("takes in " + ", ".join(spec.wants))
		say.append(" and ".join(does).capitalize().left(1) + " and ".join(does).substr(1) + ".")
	elif spec.get("role", "") == "station":
		say.append("Trains call here.")
	if Stories.CAST.has(k):
		say.append("Click it, once you have finished building, to see what it does.")
	if k == "turntable":
		say.append("Q and E turn it. Then lay track up to its edge.")
	elif k == "signal":
		say.append("Goes on the left of the track, for trains coming up to points.")
	elif spec.has("snap"):
		say.append("Goes beside the track.")
	elif spec.has("run"):
		say.append("Press and drag to lay a row.")
	elif spec.get("many", false):
		say.append("Press and drag to scatter them.")
	elif spec.has("float"):
		say.append("Goes on deep water. Q and E turn it.")
	else:
		say.append("Q and E turn it.")
	return "%s.  %s" % [spec.label, " ".join(say)]
