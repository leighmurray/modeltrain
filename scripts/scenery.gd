extends Node3D
## Everything that stands on the land. Each thing is a small dictionary, so it can be placed,
## moved, taken away and saved.

# box: half width, then back and front (front faces the track). snap: distance from the front to
# the centre of the track it belongs beside. flat: levels the ground under it.
const Downtown = preload("res://scripts/downtown.gd")
const KINDS := {
	"station": {"label": "Station", "group": "Railway", "box": [33.0, -12.6, 0.0], "snap": 1.9, "long": 42.0, "role": "station", "reach": 33.0},
	"halt": {"label": "Halt", "group": "Railway", "box": [12.2, -5.0, 0.0], "snap": 1.9, "role": "station", "reach": 12.0},
	"platform": {"label": "Long platform", "group": "Railway", "box": [39.0, -3.2, 0.0], "snap": 1.9, "role": "station", "reach": 39.0},
	"terminus": {"label": "Terminus", "group": "Railway", "box": [22.5, -12.5, 10.4], "flat": true, "lamps": [[-9, 4.2, 8.6, 13.0, 7.0], [9, 4.2, 8.6, 13.0, 7.0], [0, 5.0, 9.6, 10.0, 5.0], [0, 6.0, -9.5, 18.0, 9.0]]},
	"train_shed": {"label": "Station roof", "group": "", "box": [31.2, -18.2, 18.2], "over": true, "lamps": [[-20, 11.0, 0, 26.0, 13.0], [0, 11.0, 0, 26.0, 13.0], [20, 11.0, 0, 26.0, 13.0]]},
	"engine_shed": {"label": "Engine shed", "group": "", "box": [13.4, -9.6, 9.6], "over": true, "lamps": [[-8, 5.6, 0, 14.0, 6.0], [6, 5.6, 0, 14.0, 6.0]]},
	"turntable": {"label": "Turntable", "group": "Railway", "box": [11.6, -11.6, 11.6], "round": true, "level": true},
	"signal_box": {"label": "Signal box", "group": "Railway", "box": [3.6, -2.2, 2.2], "flat": true, "lamps": [[0, 4.4, 0, 7.0, 4.0]]},
	"signal": {"label": "Signal", "group": "Railway", "box": [0.3, -0.3, 0.3]},
	"platform_lamp": {"label": "Lamp", "group": "Railway", "box": [0.3, -0.3, 0.3], "lamps": [[0, 3.4, 0, 13.0, 7.0]]},
	"water_tower": {"label": "Water tower", "group": "Railway", "box": [1.7, -1.7, 1.7], "flat": true},
	"fuel_point": {"label": "Diesel fuel pump", "group": "Railway", "box": [3.3, -3.5, 0.0], "snap": 3.2, "reach": 3.3},
	"water_crane": {"label": "Water crane", "group": "Railway", "box": [0.8, -0.8, 0.0], "snap": 3.3, "reach": 2.0},
	"colliery": {"label": "Colliery", "group": "Industry", "box": [9.0, -7.0, 0.0], "snap": 2.2, "role": "goods", "reach": 9.0, "makes": ["coal"], "wants": ["parcels", "timber"], "lamps": [[2, 3.4, 1.0, 10.0, 5.0]]},
	"merchant": {"label": "Coal merchant", "group": "Industry", "box": [6.9, -5.0, 0.0], "snap": 2.2, "role": "goods", "reach": 7.0, "makes": [], "wants": ["coal", "stone", "timber"], "lamps": [[4, 2.6, 0.6, 8.0, 3.0]]},
	"creamery": {"label": "Creamery", "group": "Industry", "box": [7.2, -6.8, 0.0], "snap": 2.2, "role": "goods", "reach": 7.2, "makes": ["milk"], "wants": ["coal"], "lamps": [[0, 3.6, 0.8, 9.0, 4.0]]},
	"goods_shed": {"label": "Goods shed", "group": "Industry", "box": [6.7, -6.8, 0.0], "snap": 2.2, "role": "goods", "reach": 6.7, "makes": ["parcels"], "wants": ["milk", "parcels", "timber"], "lamps": [[0, 3.8, 0.8, 9.0, 4.0]]},
	"mill": {"label": "Watermill", "group": "Industry", "box": [5.3, -6.3, 0.0], "snap": 2.2, "role": "goods", "reach": 6.0, "makes": ["parcels"], "wants": ["parcels"], "lamps": [[0, 4.2, 0.8, 9.0, 4.0]]},
	"sawmill": {"label": "Sawmill", "group": "Forest", "box": [16.9, -4.8, 6.6], "snap": 8.1, "role": "goods", "reach": 14.0, "makes": ["timber"], "wants": [], "lamps": [[-7, 5.2, 1.0, 11.0, 5.0], [-2, 5.2, 1.0, 11.0, 5.0], [8, 4.0, 6.0, 10.0, 3.0]]},
	"burner": {"label": "Sawdust burner", "group": "Forest", "box": [4.0, -4.0, 4.0], "flat": true, "lamps": [[0, 10.6, 0, 12.0, 5.0], [0, 1.2, 4.6, 6.0, 3.0]]},
	"bunkhouse": {"label": "Bunkhouse", "group": "Forest", "box": [5.0, -2.1, 3.3], "flat": true, "lamps": [[-1.1, 1.8, 2.6, 7.0, 1.8]]},
	"cookhouse": {"label": "Cookhouse", "group": "Forest", "box": [5.2, -2.4, 5.8], "flat": true, "lamps": [[-0.2, 1.8, 2.9, 8.0, 2.2]]},
	"faller": {"label": "Loggers at work", "group": "Forest", "model": "stump", "box": [1.9, -1.9, 1.9]},
	"bear": {"label": "Bear", "group": "Forest", "box": [1.4, -0.6, 0.6]},
	"log_pile": {"label": "Pile of logs", "group": "Forest", "box": [4.0, -2.7, 2.7]},
	"plank_stack": {"label": "Stack of planks", "group": "Forest", "box": [2.5, -1.1, 1.1]},
	"stump": {"label": "Stump", "group": "Forest", "box": [0.8, -0.8, 0.8]},
	"crusher": {"label": "Stone mill", "group": "Industry", "box": [10.6, -12.6, 0.0], "snap": 2.2, "role": "goods", "reach": 7.0, "makes": ["stone"], "wants": ["coal"], "lamps": [[-4, 3.4, 1.0, 10.0, 5.0], [2, 3.4, 1.0, 10.0, 5.0]]},
	"stone_shed": {"label": "Masons' shed", "group": "Industry", "box": [8.7, -3.0, 3.8], "flat": true, "lamps": [[0, 2.4, 2.0, 10.0, 3.0]]},
	"stone_stack": {"label": "Granite blocks", "group": "Industry", "box": [2.0, -0.7, 1.4]},
	"rocks": {"label": "Fallen rock", "group": "Industry", "model": "rock_fall", "box": [2.6, -1.8, 1.8]},
	"caban": {"label": "Quarrymen's hut", "group": "Industry", "box": [2.8, -2.0, 2.6], "flat": true, "lamps": [[-0.9, 2.1, 2.4, 7.0, 1.8]]},
	"drum_house": {"label": "Winding drum", "group": "Industry", "box": [4.0, -2.0, 1.9], "flat": true},
	"fish_market": {"label": "Fish market", "group": "Industry", "box": [6.6, -6.2, 0.0], "snap": 2.2, "role": "goods", "reach": 6.6, "makes": ["parcels"], "wants": ["coal"], "lamps": [[0, 4.0, -1.5, 11.0, 5.0]]},
	"house_brick": {"label": "Brick house", "group": "Village", "box": [4.7, -3.0, 3.2], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"house_stone": {"label": "Stone house", "group": "Village", "box": [3.9, -2.8, 3.0], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"house_white": {"label": "White house", "group": "Village", "box": [4.1, -2.6, 3.7], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"cottage": {"label": "Thatched cottage", "group": "Village", "box": [3.9, -2.6, 2.7], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"terrace": {"label": "Terrace", "group": "Village", "box": [6.8, -2.5, 2.8], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"inn": {"label": "Inn", "group": "Village", "box": [5.6, -3.1, 4.3], "flat": true, "lamps": [[-3.2, 2.2, 4.6, 8.0, 2.4], [3.2, 2.2, 4.6, 8.0, 2.4]]},
	"shop": {"label": "Shop", "group": "Village", "box": [3.5, -2.8, 4.1], "flat": true, "lamps": [[0, 2.0, 4.4, 8.0, 2.4]]},
	"townhouse_red": {"label": "Town house, brick", "group": "Village", "box": [3.7, -3.5, 4.9], "flat": true, "lamps": [[0, 2.2, 4.6, 8.0, 2.4]]},
	"townhouse_stone": {"label": "Town house, stone", "group": "Village", "box": [4.6, -3.5, 3.8], "flat": true, "lamps": [[0, 2.2, 4.6, 8.0, 2.4]]},
	"townhouse_white": {"label": "Town house, white", "group": "Village", "box": [3.3, -3.5, 4.9], "flat": true, "lamps": [[0, 2.2, 4.6, 8.0, 2.4]]},
	"bandstand": {"label": "Bandstand", "group": "Village", "box": [3.1, -3.1, 3.1], "flat": true, "lamps": [[0, 3.2, 0, 8.0, 3.0]]},
	"church": {"label": "Church", "group": "Village", "box": [6.8, -5.8, 5.8], "flat": true, "lamps": [[4.8, 2.4, 3.4, 8.0, 1.6]]},
	"chalet": {"label": "Chalet", "group": "Mountain", "box": [3.9, -3.5, 3.6], "flat": true, "lamps": [[0, 2.6, 4.4, 8.0, 1.8]]},
	"alpine_church": {"label": "Mountain church", "group": "Mountain", "box": [5.7, -5.0, 6.2], "flat": true, "lamps": [[0, 3.0, 5.4, 9.0, 1.8]]},
	"mountain_hut": {"label": "Mountain hut", "group": "Mountain", "box": [4.5, -2.5, 4.4], "flat": true, "lamps": [[0.5, 2.2, 3.4, 9.0, 2.2]]},
	"hay_barn": {"label": "Hay barn", "group": "Mountain", "box": [2.1, -1.9, 1.9], "flat": true},
	"cable_station": {"label": "Cable car station", "group": "Mountain", "box": [3.0, -2.1, 2.1], "flat": true, "lamps": [[0.5, 3.4, 0, 8.0, 2.4]]},
	"summit_cross": {"label": "Summit cross", "group": "Mountain", "box": [0.5, -0.5, 0.5]},
	"castle": {"label": "Castle", "group": "Harbour", "box": [8.5, -4.3, 4.7], "flat": true, "lamps": [[-4.5, 2.0, 3.0, 9.0, 2.0], [4.3, 3.0, 3.2, 9.0, 2.0]]},
	"refuge_box": {"label": "Refuge hut", "group": "Harbour", "box": [1.2, -1.1, 4.8], "lamps": [[0.5, 5.6, 1.1, 6.0, 1.2]]},
	"withy": {"label": "Withy", "group": "Harbour", "box": [0.3, -0.3, 0.3]},
	"seal": {"label": "Seal", "group": "Harbour", "box": [1.2, -0.4, 0.4]},
	"autogiro": {"label": "Autogiro", "group": "Airfield", "box": [4.4, -1.8, 1.8]},
	"balloon": {"label": "Balloon", "group": "Airfield", "box": [1.4, -1.3, 1.3]},
	"landing_circle": {"label": "Landing circle", "group": "Airfield", "box": [9.0, -9.0, 9.0], "flat": true},
	"signals_square": {"label": "Signals square", "group": "Airfield", "box": [3.8, -3.2, 3.2], "flat": true},
	"bowser": {"label": "Fuel bowser", "group": "Airfield", "box": [2.4, -0.9, 0.9]},
	"workshop": {"label": "Aero engines", "group": "Airfield", "box": [5.2, -3.9, 0.9]},
	"garden_palace": {"label": "Palace of arches", "group": "Fair", "box": [13.6, -2.5, 4.0], "flat": true, "bare": 1.0, "lamps": [[-8, 3.0, 5.0, 12.0, 4.0], [0, 4.0, 5.5, 13.0, 4.0], [8, 3.0, 5.0, 12.0, 4.0]]},
	"garden_fountain": {"label": "Garden fountain", "group": "Fair", "box": [4.3, -4.3, 4.3], "flat": true, "round": true, "bare": 1.0, "lamps": [[0, 2.0, 0, 8.0, 4.0]]},
	"garden_gate": {"label": "Garden gate", "group": "Fair", "box": [8.4, -1.7, 1.7], "flat": true, "bare": 1.0, "lamps": [[0, 3.5, 3.0, 11.0, 4.0]]},
	"peacock_theatre": {"label": "Peacock theatre", "group": "Fair", "box": [6.0, -3.0, 8.0], "flat": true, "bare": 0.9, "lamps": [[0, 3.6, 3.6, 10.0, 5.0]]},
	"pagoda": {"label": "Pagoda", "group": "Fair", "box": [5.0, -5.0, 5.6], "flat": true, "bare": 1.0, "lamps": [[0, 3.4, 5.2, 13.0, 5.0]]},
	"coaster": {"label": "Switchback", "group": "Fair", "box": [17.4, -12.4, 14.2], "flat": true, "bare": 0.6, "lamps": [[0, 3.0, 14.0, 12.0, 4.0]]},
	"dragon_boat": {"label": "Dragon boat", "group": "Fair", "box": [2.3, -0.9, 0.9], "above": 0.0, "float": true},
	"parterre": {"label": "Round flower bed", "group": "Fair", "box": [2.7, -2.7, 2.7], "flat": true, "round": true, "bare": 1.0},
	"garden_lamp": {"label": "Garden lamp", "group": "Fair", "box": [0.5, -0.5, 0.5], "lamps": [[0, 3.0, 0, 9.0, 4.0]]},
	"lantern_string": {"label": "Lanterns", "group": "Fair", "box": [5.0, -0.2, 0.2], "run": 10.0, "over": true},
	"gallopers": {"label": "Gallopers", "group": "Fair", "box": [8.0, -8.0, 8.0], "flat": true, "bare": 1.0, "lamps": [[0, 4.6, 6.0, 15.0, 6.0]]},
	"helter_skelter": {"label": "Helter-skelter", "group": "Fair", "box": [3.5, -3.3, 3.5], "flat": true, "bare": 1.0, "lamps": [[0, 6.0, 4.5, 13.0, 4.0]]},
	"big_wheel": {"label": "Big wheel", "group": "Fair", "box": [6.8, -2.2, 3.3], "flat": true, "bare": 0.9, "lamps": [[0, 7.5, 4.0, 16.0, 5.0]]},
	"chair_o_planes": {"label": "Chair-o-planes", "group": "Fair", "box": [7.4, -7.4, 7.4], "flat": true, "bare": 0.7, "lamps": [[0, 5.0, 4.5, 14.0, 4.0]]},
	"swing_boats": {"label": "Swing boats", "group": "Fair", "box": [4.9, -3.2, 3.2], "flat": true, "bare": 0.8, "lamps": [[0, 4.5, 2.5, 11.0, 4.0]]},
	"dodgems": {"label": "Dodgems", "group": "Fair", "box": [9.4, -6.2, 6.2], "flat": true, "bare": 1.0, "lamps": [[-4.5, 4.2, 0, 13.0, 5.0], [4.5, 4.2, 0, 13.0, 5.0]]},
	"coconut_shy": {"label": "Coconut shy", "group": "Fair", "box": [3.1, -2.1, 4.0], "flat": true, "bare": 0.9, "lamps": [[0, 2.2, 1.6, 8.0, 3.0]]},
	"hoopla": {"label": "Hoopla", "group": "Fair", "box": [2.6, -2.6, 3.4], "flat": true, "bare": 0.9, "lamps": [[0, 2.4, 0, 8.0, 3.0]]},
	"shooting_gallery": {"label": "Shooting gallery", "group": "Fair", "box": [3.4, -1.8, 2.8], "flat": true, "bare": 0.9, "lamps": [[0, 2.2, 0.8, 8.0, 3.0]]},
	"striker": {"label": "Strength tester", "group": "Fair", "box": [1.2, -1.0, 2.7], "bare": 0.9},
	"punch_and_judy": {"label": "Punch and Judy", "group": "Fair", "box": [1.8, -1.0, 4.4], "bare": 1.0},
	"toffee_stall": {"label": "Toffee apples", "group": "Fair", "box": [2.2, -1.4, 1.6], "flat": true, "bare": 0.9, "lamps": [[0, 2.1, 0.7, 7.0, 3.0]]},
	"fair_organ": {"label": "Fair organ", "group": "Fair", "box": [3.6, -1.6, 1.5], "flat": true, "bare": 0.9, "lamps": [[0, 3.4, 3.2, 10.0, 4.0]]},
	"showmans_engine": {"label": "Showman's engine", "group": "Fair", "box": [3.4, -1.3, 1.3], "bare": 0.5},
	"living_wagon": {"label": "Living wagon", "group": "Fair", "box": [4.4, -1.4, 1.4], "flat": true, "bare": 0.5, "lamps": [[0, 2.6, 2.2, 7.0, 2.0]]},
	"fair_arch": {"label": "Fair archway", "group": "Fair", "box": [6.0, -1.0, 1.0], "flat": true, "bare": 1.0, "lamps": [[0, 4.6, 2.6, 10.0, 4.0]]},
	"fairy_lights": {"label": "Fairy lights", "group": "Fair", "box": [5.0, -0.2, 0.2], "run": 10.0, "over": true},
	"marquee": {"label": "Tea tent", "group": "Airfield", "box": [5.4, -2.8, 2.8], "flat": true, "lamps": [[0, 2.4, 0, 8.0, 2.0]]},
	"tea_table": {"label": "Tea table", "group": "Airfield", "box": [1.3, -1.3, 1.3]},
	"bunting": {"label": "Bunting", "group": "Airfield", "box": [4.1, -0.1, 0.1]},
	"hangar": {"label": "Hangar", "group": "Airfield", "box": [10.9, -8.3, 9.2], "flat": true, "lamps": [[-5, 4.6, 0, 11.0, 4.0], [5, 4.6, 0, 11.0, 4.0]]},
	"watch_office": {"label": "Watch office", "group": "Airfield", "box": [7.6, -2.5, 3.4], "flat": true, "lamps": [[0, 3.9, 1.0, 9.0, 3.0]]},
	"windsock": {"label": "Windsock", "group": "Airfield", "box": [0.5, -0.5, 0.5]},
	"rapide": {"label": "Airliner", "group": "Airfield", "box": [5.5, -5.0, 5.0]},
	"tiger_moth": {"label": "Biplane", "group": "Airfield", "box": [3.5, -3.5, 3.5]},
	"barn": {"label": "Barn", "group": "Village", "box": [5.4, -3.0, 4.2], "flat": true},
	"car": {"label": "Motor car", "group": "Village", "box": [2.1, -0.9, 0.9]},
	"lorry": {"label": "Lorry", "group": "Village", "box": [3.3, -1.0, 1.0]},
	"broken_lorry": {"label": "Lorry in trouble", "group": "Village", "model": "lorry", "box": [3.4, -1.0, 1.0]},
	"bus": {"label": "Country bus", "group": "Village", "box": [3.8, -1.2, 1.2]},
	"wedding": {"label": "Wedding", "group": "Village", "box": [2.4, -1.4, 3.5], "flat": true},
	"phone_box": {"label": "Telephone box", "group": "Village", "box": [0.6, -0.6, 0.6], "lamps": [[0, 1.9, 0.9, 4.0, 1.5]]},
	"post_box": {"label": "Pillar box", "group": "Village", "box": [0.4, -0.4, 0.4]},
	"bench": {"label": "Bench", "group": "Village", "box": [1.1, -0.4, 0.5]},
	"bicycle": {"label": "Bicycle", "group": "Village", "box": [1.0, -0.3, 0.3]},
	"hoarding": {"label": "Hoarding", "group": "Village", "box": [2.6, -1.3, 0.2]},
	"quay_wall": {"label": "Quay wall", "group": "Harbour", "box": [4.0, -2.3, 0.3], "above": 1.55, "run": 8.0},
	"pier": {"label": "Pier", "group": "Harbour", "box": [21.5, -4.5, 7.5], "above": 1.55, "lamps": [[19.5, 3.0, 0, 9.0, 2.0]]},
	"lighthouse": {"label": "Lighthouse", "group": "Harbour", "box": [6.6, -3.3, 3.3], "flat": true, "lamps": [[0, 13.7, 0, 16.0, 8.0], [4.2, 2.4, 2.6, 7.0, 1.6]]},
	"tower_deco": {"label": "Setback tower", "group": "Downtown", "box": [12.1, -9.6, 9.6], "flat": true, "lamps": [[0, 2.5, 11.5, 16.0, 4.0]]},
	"tower_black": {"label": "Black and gold tower", "group": "Downtown", "box": [7.8, -8.2, 8.2], "flat": true},
	"office_block": {"label": "Bank and offices", "group": "Downtown", "box": [8.5, -8.5, 8.5], "flat": true},
	"walkup_red": {"label": "Walk-up flats, red", "group": "Downtown", "box": [5.3, -7.6, 7.6], "flat": true},
	"walkup_tan": {"label": "Walk-up flats, tan", "group": "Downtown", "box": [5.3, -7.6, 7.6], "flat": true},
	"walkup_brown": {"label": "Walk-up flats, brown", "group": "Downtown", "box": [5.3, -7.6, 7.6], "flat": true},
	"corner_hotel": {"label": "Hotel", "group": "Downtown", "box": [7.6, -7.6, 7.6], "flat": true},
	"picture_palace": {"label": "Picture palace", "group": "Downtown", "box": [7.9, -8.4, 7.4], "flat": true, "lamps": [[0, 3.7, 9.0, 14.0, 5.0]]},
	"mercer_station": {"label": "Mercer Street station", "group": "Downtown", "box": [21.0, -6.1, 6.1], "flat": true, "lamps": [[0, 3.2, 5.7, 15.0, 4.0], [0, 4.2, -5.0, 15.0, 2.5]]},
	"umbrella_canopy": {"label": "Platform canopy", "group": "Downtown", "box": [31.1, -1.95, 1.95], "over": true, "lamps": [[-8.4, 4.3, 0, 12.0, 2.5], [14.0, 4.3, 0, 12.0, 2.5]]},
	"diner": {"label": "Diner", "group": "Downtown", "box": [6.5, -2.8, 2.8], "flat": true, "lamps": [[0, 2.2, 3.6, 9.0, 3.0]]},
	"newsstand": {"label": "Newsstand", "group": "Downtown", "box": [1.7, -1.0, 1.05], "lamps": [[0, 2.2, 0.8, 5.0, 1.4]]},
	"hotdog_cart": {"label": "Hot dog cart", "group": "Downtown", "box": [1.2, -1.1, 1.1]},
	"fire_hydrant": {"label": "Fire hydrant", "group": "Downtown", "box": [0.3, -0.3, 0.3]},
	"street_light": {"label": "Avenue lamp", "group": "Downtown", "box": [0.3, -0.3, 0.3], "lamps": [[0, 8.8, 2.55, 15.0, 4.0]]},
	"subway_entrance": {"label": "Subway entrance", "group": "Downtown", "box": [2.8, -1.4, 1.4], "lamps": [[2.5, 2.9, 1.17, 7.0, 1.6]]},
	"yellow_cab": {"label": "Yellow cab", "group": "Downtown", "box": [2.8, -1.0, 1.0]},
	"container_ship": {"label": "Container ship", "group": "Harbour", "box": [66.0, -9.3, 9.3], "above": 0.0, "float": true, "lamps": [[-45.0, 12.0, 0, 26.0, 4.0]]},
	"tug": {"label": "Harbour tug", "group": "Harbour", "box": [11.6, -4.6, 4.6], "above": 0.0, "float": true, "lamps": [[-1.0, 5.0, 3.0, 10.0, 2.5]]},
	"quay_crane": {"label": "Container crane", "group": "Harbour", "box": [10.6, -11.0, 8.0], "lamps": [[0, 22.0, -3.0, 36.0, 24.0]]},
	"yard_crane": {"label": "Container yard", "group": "Harbour", "box": [10.2, -14.6, 14.6], "snap": 10.5, "role": "goods", "reach": 15.0, "makes": ["boxes"], "wants": ["boxes"], "lamps": [[0, 15.0, 0, 28.0, 16.0]]},
	"reach_stacker": {"label": "Container depot", "group": "Harbour", "box": [7.0, -2.4, 9.0], "snap": 13.6, "role": "goods", "reach": 16.0, "makes": ["boxes"], "wants": ["boxes"]},
	"dock_office": {"label": "Port office", "group": "Harbour", "box": [8.4, -4.0, 5.2], "flat": true, "lamps": [[0, 2.5, 4.6, 10.0, 3.0]]},
	"customs": {"label": "Customs bay", "group": "Harbour", "box": [9.6, -4.3, 4.3], "flat": true, "lamps": [[0, 6.0, 0, 13.0, 4.0]]},
	"light_mast": {"label": "Dock lights", "group": "Harbour", "box": [1.0, -1.0, 1.0], "lamps": [[0, 24.4, 0, 60.0, 60.0]]},
	"box_stack": {"label": "Containers", "group": "Harbour", "box": [7.1, -3.0, 3.0], "flat": true},
	"box_lorry": {"label": "Container lorry", "group": "Harbour", "box": [9.6, -1.5, 1.5]},
	"harbour_crane": {"label": "Harbour crane", "group": "Harbour", "box": [1.9, -1.9, 1.9]},
	"net_loft": {"label": "Net loft", "group": "Harbour", "box": [2.4, -2.3, 3.4], "flat": true},
	"puffer": {"label": "Steam coaster", "group": "Harbour", "box": [11.4, -3.0, 3.0], "above": 0.0, "float": true, "lamps": [[-4.4, 3.6, 0, 8.0, 2.5]]},
	"fishing_boat": {"label": "Fishing boat", "group": "Harbour", "box": [6.9, -1.9, 1.9], "above": 0.0, "float": true, "lamps": [[-1.3, 3.0, 0, 7.0, 2.0]]},
	"rowing_boat": {"label": "Rowing boat", "group": "Harbour", "box": [2.3, -0.8, 0.8], "above": 0.0, "float": true},
	"buoy": {"label": "Buoy", "group": "Harbour", "box": [0.7, -0.7, 0.7], "above": 0.0, "float": true},
	"angler": {"label": "Angler", "group": "Harbour", "box": [0.9, -0.6, 0.7]},
	"crates": {"label": "Crates", "group": "Harbour", "box": [1.9, -0.7, 0.7]},
	"barrels": {"label": "Barrels", "group": "Harbour", "box": [1.8, -0.7, 0.6]},
	"lobster_pots": {"label": "Lobster pots", "group": "Harbour", "box": [2.2, -0.6, 0.6]},
	"tree0": {"label": "Oak", "group": "Country", "box": [1.2, -1.2, 1.2], "many": true},
	"tree1": {"label": "Ash", "group": "Country", "box": [1.2, -1.2, 1.2], "many": true},
	"tree2": {"label": "Fir", "group": "Country", "box": [1.0, -1.0, 1.0], "many": true},
	"tree3": {"label": "Birch", "group": "Country", "box": [0.9, -0.9, 0.9], "many": true},
	"tree4": {"label": "Poplar", "group": "Country", "box": [1.0, -1.0, 1.0], "many": true},
	"tree5": {"label": "Willow", "group": "Country", "box": [1.3, -1.3, 1.3], "many": true},
	"tree6": {"label": "Spruce", "group": "Country", "box": [1.0, -1.0, 1.0], "many": true},
	"weeds": {"label": "Weeds", "group": "Country", "box": [0.9, -0.5, 0.5], "many": true},
	"bush": {"label": "Bush", "group": "Country", "box": [1.0, -0.8, 0.8], "many": true},
	"cow": {"label": "Cow", "group": "Country", "box": [0.7, -0.4, 0.4]},
	"sheep": {"label": "Sheep", "group": "Country", "box": [0.5, -0.3, 0.3]},
	"hay_cart": {"label": "Hay cart", "group": "Country", "box": [3.0, -1.2, 1.2]},
	"churns": {"label": "Milk churns", "group": "Country", "box": [0.9, -0.4, 0.4]},
	"scarecrow": {"label": "Scarecrow", "group": "Country", "box": [0.5, -1.0, 1.0]},
	"figure0": {"label": "Railwayman", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"figure1": {"label": "Traveller", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"figure2": {"label": "Lady", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"fence": {"label": "Fence", "group": "Country", "box": [2.0, -0.2, 0.2], "run": 4.0},
	"drystone_wall": {"label": "Drystone wall", "group": "Country", "box": [2.0, -0.3, 0.3], "run": 4.0},
	"brick_wall": {"label": "Brick wall", "group": "Village", "box": [2.0, -0.3, 0.3], "run": 4.0},
	"hedge": {"label": "Hedge", "group": "Country", "box": [2.0, -0.5, 0.5], "run": 4.0},
	"picket_fence": {"label": "Picket fence", "group": "Village", "box": [2.0, -0.2, 0.2], "run": 4.0},
	"iron_railings": {"label": "Iron railings", "group": "Village", "box": [2.0, -0.2, 0.2], "run": 4.0},
	"field_gate": {"label": "Field gate", "group": "Country", "box": [2.0, -0.2, 0.2]},
	"horse": {"label": "Shire horse", "group": "Country", "box": [1.3, -0.5, 0.5]},
	"pig": {"label": "Pig", "group": "Country", "box": [0.9, -0.4, 0.4]},
	"goat": {"label": "Goat", "group": "Country", "box": [0.7, -0.3, 0.3]},
	"deer": {"label": "Fallow deer", "group": "Country", "box": [0.9, -0.4, 0.4]},
	"dog": {"label": "Dog", "group": "Country", "box": [0.6, -0.3, 0.3], "bare": 0.45},
	"fox": {"label": "Fox", "group": "Country", "box": [0.7, -0.3, 0.3], "bare": 0.45},
	"hens": {"label": "Hens", "group": "Country", "box": [1.1, -0.9, 0.9], "bare": 0.6},
	"ducks": {"label": "Ducks", "group": "Country", "box": [1.1, -0.8, 0.8], "bare": 0.6},
	"henhouse": {"label": "Henhouse", "group": "Country", "box": [1.9, -1.0, 2.6], "flat": true, "bare": 0.8},
	"pigsty": {"label": "Pigsty", "group": "Country", "box": [2.1, -2.0, 2.6], "flat": true, "bare": 0.9},
	"haystack": {"label": "Hayrick", "group": "Country", "box": [3.0, -1.6, 2.1], "flat": true, "bare": 0.6},
	"dutch_barn": {"label": "Dutch barn", "group": "Country", "box": [4.9, -2.9, 2.9], "flat": true, "bare": 0.9},
	"greenhouse": {"label": "Greenhouse", "group": "Country", "box": [2.8, -1.5, 1.5], "flat": true, "lamps": [[0, 1.8, 0, 6.0, 1.2]], "bare": 0.9},
	"allotment": {"label": "Allotment", "group": "Country", "box": [3.9, -2.9, 2.9], "flat": true, "bare": 1.0},
	"beehives": {"label": "Beehives", "group": "Country", "box": [2.0, -0.7, 0.9], "bare": 0.6},
	"trough": {"label": "Water trough", "group": "Country", "box": [1.6, -0.5, 0.5], "bare": 0.7},
	"apple_tree": {"label": "Apple tree", "group": "Country", "box": [1.4, -1.4, 1.4]},
	"flower_bed": {"label": "Flower bed", "group": "Village", "box": [2.1, -0.9, 0.9], "flat": true, "bare": 1.0},
	"reeds": {"label": "Bulrushes", "group": "Country", "box": [1.0, -0.6, 0.6]},
	"swing": {"label": "Garden swing", "group": "Village", "box": [1.4, -1.0, 1.0], "bare": 0.7},
	"garden_pond": {"label": "Lily pond", "group": "Village", "box": [2.4, -1.6, 1.6], "flat": true, "bare": 1.0},
	"dog_walker": {"label": "Walking the dog", "group": "Country", "box": [1.5, -0.7, 0.7], "bare": 0.45},
	"children": {"label": "Children at play", "group": "Country", "box": [1.3, -0.6, 1.0], "bare": 0.6},
	"farmer": {"label": "Farmer", "group": "Country", "box": [0.5, -0.4, 0.4], "bare": 0.45},
	"gardener": {"label": "Gardener", "group": "Country", "box": [1.3, -1.5, 0.5], "bare": 0.45},
	"gas_lamp": {"label": "Gas lamp", "group": "Village", "box": [0.4, -0.3, 0.3], "lamps": [[0, 3.5, 0, 12.0, 5.0]]},
	"village_pump": {"label": "Village pump", "group": "Village", "box": [1.0, -1.0, 1.0], "bare": 0.8},
	"signpost": {"label": "Signpost", "group": "Village", "box": [0.4, -0.4, 0.4], "bare": 0.6},
	"horse_trough": {"label": "Horse trough", "group": "Village", "box": [1.7, -0.6, 0.6], "bare": 0.7},
	"bungalow": {"label": "Bungalow", "group": "Village", "box": [5.1, -3.5, 4.3], "flat": true, "lamps": [[0, 2.2, 4.6, 8.0, 1.6]], "bare": 0.8},
	"semi": {"label": "Pair of houses", "group": "Village", "box": [5.2, -3.3, 3.9], "flat": true, "lamps": [[-4.1, 2.6, 4.0, 7.0, 1.4], [4.1, 2.6, 4.0, 7.0, 1.4]], "bare": 0.8},
	"garage": {"label": "Garage", "group": "Village", "box": [4.7, -3.4, 7.3], "flat": true, "lamps": [[0, 3.4, 5.6, 11.0, 3.0]], "bare": 1.0},
	"forge": {"label": "Forge", "group": "Village", "box": [3.9, -3.0, 4.8], "flat": true, "lamps": [[0, 1.3, 3.2, 7.0, 3.0]], "bare": 1.0},
	"school": {"label": "School", "group": "Village", "box": [5.3, -2.7, 6.0], "flat": true, "lamps": [[-1.5, 2.6, 4.0, 8.0, 1.6]], "bare": 1.0},
	"market_cross": {"label": "Market cross", "group": "Village", "box": [1.8, -1.8, 1.8], "bare": 0.7},
	"cinema": {"label": "Picture house", "group": "Village", "box": [4.8, -5.1, 6.6], "flat": true, "lamps": [[0, 2.5, 6.0, 12.0, 4.0], [0, 7.0, 7.0, 12.0, 2.0]], "bare": 1.0},
	"market_stall": {"label": "Market stall", "group": "Village", "box": [1.7, -1.1, 1.4], "bare": 0.8},
	"windmill": {"label": "Windmill", "group": "Village", "box": [3.8, -3.8, 3.8], "flat": true, "lamps": [[0, 2.4, 3.4, 8.0, 1.6]], "bare": 0.7},
	"fire_station": {"label": "Fire station", "group": "Village", "box": [4.4, -4.2, 7.0], "flat": true, "lamps": [[0, 3.4, 4.8, 9.0, 2.0]], "bare": 1.0},
	"tractor": {"label": "Tractor", "group": "Country", "box": [1.8, -0.8, 0.8], "bare": 0.45},
	"gypsy_caravan": {"label": "Gypsy caravan", "group": "Country", "box": [3.2, -1.2, 2.0], "lamps": [[2.0, 1.8, 0, 5.0, 1.2]], "bare": 0.6},
	"steam_roller": {"label": "Steam roller", "group": "Village", "box": [2.6, -1.1, 1.1], "bare": 0.45},
	"horse_and_cart": {"label": "Horse and cart", "group": "Country", "box": [3.0, -1.0, 1.1], "bare": 0.45},
	"footbridge": {"label": "Footbridge", "group": "Railway", "box": [9.6, -1.0, 0.8], "snap": 2.7, "lamps": [[-0.6, 9.0, -0.3, 11.0, 4.0]]},
	"loading_gauge": {"label": "Loading gauge", "group": "Railway", "box": [0.4, -1.7, 0.2], "snap": 2.9},
	"lineside_hut": {"label": "Platelayers' hut", "group": "Railway", "box": [2.7, -1.4, 2.0], "flat": true, "bare": 0.8},
	"luggage_trolley": {"label": "Luggage trolley", "group": "Railway", "box": [1.6, -0.6, 0.6], "bare": 0.8},
	"coach_body": {"label": "Old coach body", "group": "Railway", "box": [5.7, -1.8, 3.1], "flat": true, "lamps": [[-3.1, 1.9, 2.6, 6.0, 1.4]], "bare": 0.7},
	"coal_stage": {"label": "Coal stage", "group": "Railway", "box": [5.6, -5.0, 0.1], "snap": 2.3, "flat": true, "bare": 1.0},
	"telegraph": {"label": "Telegraph pole", "group": "Country", "box": [0.3, -1.0, 1.0]},
}
const NAMES := ["ELDERWICK", "FERNHOLLOW", "MARLOW END", "STOKE BARTON", "HAZELMERE", "GULL HAVEN", "ASHBOURNE", "THORNLEY", "WREN'S CROSS", "LITTLE DEEPING", "OXBRIDGE"]

const Roads = preload("res://scripts/roads.gd")
const INNS := ["THE SHIP INN", "THE THREE FISHES", "THE GOOD INTENT"]
const SHOPS := ["BAKER & GROCER", "SHIP CHANDLER", "POST OFFICE"]

var game
var items := {}               # id -> { "id", "kind", "x", "z", "turn", "scale", "tint", "name" }
var nodes := {}               # id -> Node3D, for all but trees and bushes
var next_id := 1
var sorted := {}              # kind -> its items, worked out when first asked for
var groves := {}              # kind -> what holds its patches
var leafy := {}               # kind -> its mesh, and a plainer one for the distance and for shadows
var flocks: Node3D            # things there are many of, drawn a patch at a time
var flock_mesh := {}
var trunks: StaticBody3D
var wires: MeshInstance3D
var crossings: Array = []     # { "at", "turn", "edge", "along", "gates": [...] }
var crossing_root: Node3D
var road := PackedVector2Array()      # the lane at Elderwick
var roads: Array = []                 # and those the player has made
var loading := false


func setup(g) -> void:
	game = g
	for k in ["tree0", "tree1", "tree2", "tree3", "tree4", "tree5", "tree6", "bush", "weeds"]:
		var n := Node3D.new()
		add_child(n)
		groves[k] = n
		leafy[k] = [g._mesh_of(k), g._mesh_of(k + "_far") if k.begins_with("tree") else null]
	flocks = Node3D.new()
	add_child(flocks)
	trunks = StaticBody3D.new()
	add_child(trunks)
	crossing_root = Node3D.new()
	add_child(crossing_root)


## Every road there is, the first one first.
func lanes() -> Array:
	return roads if road.is_empty() else [road] + roads


func set_lanes(all: Array) -> void:
	road = PackedVector2Array()
	roads = all


## Everything of one kind.
func of(kind: String) -> Array:
	if not sorted.has(kind):
		sorted[kind] = items.values().filter(func(i): return i.kind == kind)
	return sorted[kind]


static func label(kind: String) -> String:
	return KINDS[kind].label


func clear() -> void:
	for n in nodes.values():
		n.queue_free()
	nodes.clear()
	items.clear()
	sorted.clear()
	next_id = 1


func to_dict() -> Dictionary:
	return {"items": items.values().map(func(i): return i.duplicate(true)), "road": road, "roads": roads.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	clear()
	loading = true
	road = d.road
	roads = d.get("roads", []).duplicate(true)
	for i in d.items:
		add(i.kind, i.x, i.z, i.turn, i)
	loading = false
	refresh()


func load_rows(rows: Array) -> void:
	clear()
	loading = true
	for r in rows:
		var extra := {}
		if r.size() > 5:
			extra = {"scale": r[4], "tint": Color(r[5], r[6], r[7])}
		add(r[0], r[1], r[2], r[3], extra)
	loading = false
	refresh()


## Rebuild what depends on everything at once.
func refresh() -> void:
	if game.land.hush:
		return
	_plant()
	_gather()
	_string_wires()
	find_crossings()


# --- trees and buildings ------------------------------------------------------

## How far the branches reach, and how high.
const SPREAD := {"tree0": [4.6, 11.7], "tree1": [4.8, 7.8], "tree2": [3.0, 13.5], "tree3": [3.4, 10.0], "tree4": [3.3, 20.5], "tree5": [3.7, 7.3], "tree6": [2.9, 16.5]}
var heights := {}             # kind -> how tall it stands


func height(kind: String) -> float:
	if not heights.has(kind):
		var n: Node = load(game.MODELS + KINDS[kind].get("model", kind) + ".glb").instantiate()
		var top := 0.0
		for m in n.find_children("*", "MeshInstance3D", true, false):
			top = maxf(top, m.position.y + m.get_aabb().end.y)
		n.free()
		heights[kind] = top
	return heights[kind]


## Is this something that a tree must not grow through?
func solid(kind: String) -> bool:
	var spec: Dictionary = KINDS[kind]
	return spec.box[0] >= 1.8 and not ["many", "over", "round", "float"].any(func(k): return spec.has(k)) and height(kind) > 3.6


## From the trunk of a tree at `p` to the wall of a building: 0 if it is inside.
func wall(kind: String, x: float, z: float, angle: float, p: Vector2) -> float:
	var b: Array = KINDS[kind].box
	var q := (p - Vector2(x, z)).rotated(angle)
	return Vector2(maxf(absf(q.x) - b[0], 0.0), maxf(maxf(b[1] - q.y, q.y - b[2]), 0.0)).length()


## The building whose walls this tree would grow through, or -1. Branches may brush against one, no more.
func grown_into(tree: String, size: float, p: Vector2) -> int:
	for i in items.values():
		if absf(i.x - p.x) < 25.0 and absf(i.z - p.y) < 25.0 and solid(i.kind) and wall(i.kind, i.x, i.z, i.turn, p) < SPREAD[tree][0] * size * 0.8:
			return i.id
	return -1


## Move any tree that grows through a building to the nearest clear ground, or fell it if there is none. Says how many.
func clear_trees() -> int:
	var n := 0
	for i in items.values():
		if not SPREAD.has(i.kind) or grown_into(i.kind, i.scale, Vector2(i.x, i.z)) < 0:
			continue
		n += 1
		var to := Vector2.INF
		for k in range(1, 150):
			var p := Vector2(i.x, i.z) + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.2
			if game.land.on_board(p, 2.0) and game.plan.nearest(p, 3.4).is_empty() and not game.hidden(p) and game.land.at(p.x, p.y) > game.land.water_at(p) + 0.2 \
					and grown_into(i.kind, i.scale, p) < 0 and items.values().all(func(o): return o.id == i.id or Vector2(o.x, o.z).distance_to(p) > (2.6 if KINDS[o.kind].get("many", false) else 1.5 + KINDS[o.kind].box[0])) \
					and lanes().all(func(l): return Array(l).all(func(q): return q.distance_to(p) > 4.0)):
				to = p
				break
		if to == Vector2.INF:
			items.erase(i.id)
		else:
			i.x = to.x
			i.z = to.y
	if n > 0:
		sorted.clear()
		if not loading:
			replant()
	return n


func add(kind: String, x: float, z: float, turn: float, extra := {}) -> Dictionary:
	var spec: Dictionary = KINDS[kind]
	var i := {"id": extra.get("id", next_id), "kind": kind, "x": x, "z": z, "turn": turn,
		"scale": extra.get("scale", 1.0), "tint": extra.get("tint", Color.WHITE), "name": extra.get("name", ""), "y": extra.get("y", 0.0)}      # y: the level of the track it stands beside
	next_id = maxi(next_id, i.id) + 1
	if spec.get("role", "") == "station" and i.name == "":
		i.name = _new_name()
		for o in items.values():          # a platform beside another belongs to the same station
			if kind == "platform" and o.kind in ["platform", "station"] and Vector2(o.x - x, o.z - z).length() < 50.0:
				i.name = o.name
	items[i.id] = i
	sorted.clear()
	if spec.get("many", false):
		if not loading:
			_plant()
	else:
		_stand(i)
	if kind == "telegraph" and not loading:
		_string_wires()
	return i


func remove(id: int) -> void:
	var kind: String = items[id].kind
	items.erase(id)
	sorted.clear()
	if nodes.has(id):
		nodes[id].queue_free()
		nodes.erase(id)
		if in_flock(kind) and not loading:
			_gather()
	if KINDS[kind].get("many", false) and not loading:
		_plant()
	if kind == "telegraph" and not loading:
		_string_wires()


func _new_name() -> String:
	var used := items.values().map(func(i): return i.name)
	for n in NAMES:
		if not n in used:
			return n
	return "HALT %d" % items.size()


const KEEL := {"fishing_boat": 0.75, "puffer": 1.3, "buoy": 0.1}


func ground(i: Dictionary) -> float:
	if KINDS[i.kind].has("snap"):
		return i.y
	if KINDS[i.kind].has("above"):         # measured from the water
		var b := Vector2(i.x, i.z)
		if KINDS[i.kind].has("float"):       # when the tide goes out, boats are left on the sand
			return maxf(game.land.sea_at(b) + KINDS[i.kind].above, game.land.at(i.x, i.z) + KEEL.get(i.kind, 0.15))
		return game.land.water_at(b) + KINDS[i.kind].above
	if Downtown.PLACE in game.land.boards:
		var paved := Downtown.level(Vector2(i.x, i.z))
		if paved < INF:
			return paved
	return 0.0 if KINDS[i.kind].has("level") else game.land.at(i.x, i.z)


func place(i: Dictionary) -> Transform3D:
	var t := Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, ground(i), i.z))
	if i.kind == "fence":   # a bay follows the slope between its two ends
		var far := t * Vector3(4, 0, 0)
		var x := (Vector3(far.x, game.land.at(far.x, far.z), far.z) - t.origin).normalized()
		var z := x.cross(Vector3.UP).normalized()
		t.basis = Basis(x, z.cross(x), z)
	elif KINDS[i.kind].has("run") and not KINDS[i.kind].has("above"):
		var along: Vector3 = Vector3(cos(i.turn), 0, -sin(i.turn)) * KINDS[i.kind].run / 2.0
		var a: Vector3 = t.origin - along
		var b: Vector3 = t.origin + along
		a.y = game.land.at(a.x, a.z)
		b.y = game.land.at(b.x, b.z)
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		t = Transform3D(Basis(x, z.cross(x), z), (a + b) / 2.0)
	return t


func _stand(i: Dictionary) -> void:
	var spec: Dictionary = KINDS[i.kind]
	var paint := {}
	if i.kind == "car":
		paint = {"Paint": ["27405e", "5c1f1c", "2f4a34", "22232a", "6d6146"][i.id % 5]}
	elif i.kind == "autogiro":
		paint = {"Paint": "1d3566"}
	elif i.kind in ["rapide", "tiger_moth"]:
		paint = {"Paint": (["1b2f57", "a3301f", "1c3d2a"] if i.kind == "rapide" else ["e0a81e", "a3301f", "8d9aa5"])[i.id % 3]}
	elif i.kind == "cow":                  # Swiss browns on the mountain, and a black one here and there below
		if (game.land.deep.get(game.land.table_at(Vector2(i.x, i.z)), []) as Array).has("alpine"):
			paint = {"CowRed": "2c1f15", "CowWhite": "3d2d20"}
		elif i.id % 3 == 0:
			paint = {"CowRed": "1b1a1a"}
	elif i.kind == "bus":
		paint = {"Paint": ["1f4672", "2f4a34", "5c1f1c"][i.id % 3]}
	elif i.kind in ["lorry", "broken_lorry"]:
		paint = {"Paint": ["3a4f2f", "6a3a1e", "2b3d57"][i.id % 3]}
	var n: Node3D = game._put(spec.get("model", i.kind), Vector3.ZERO, 0.0, self, paint)
	if i.kind in ["broken_lorry", "scarecrow"]:      # these rock about inside their place
		var outer := Node3D.new()
		add_child(outer)
		n.reparent(outer, false)
		n = outer
	n.transform = place(i)
	nodes[i.id] = n
	if in_flock(i.kind):
		for m in n.find_children("*", "MeshInstance3D", true, false):
			m.visible = false
		if not loading:
			_gather.call_deferred()
	if spec.group in ["Village", "Harbour"] and spec.box[0] < 2.3:      # too small to see from across the room
		for m in n.find_children("*", "MeshInstance3D", true, false):
			_fine(m, 0.0, 240.0)
	if spec.box[0] > 1.0 and not spec.has("run"):
		game._solid(n)
	for l in spec.get("lamps", []):
		game._lamp(n, Vector3(l[0], l[1], l[2]), l[3], l[4])
	if i.kind == "station":
		_dress_station(n, i.name)
	elif i.kind == "platform":
		for x in [-30.0, 0.0, 30.0]:
			_name_board(n, i.name, Vector3(x, 1.75, -2.7))
		for x in [-34.0, -22.0, -10.0]:
			game._put("platform_lamp", Vector3(x, 1.75, -2.4), 0.0, n)
			game._lamp(n, Vector3(x, 5.0, -2.2), 12.0, 6.0)
	elif i.kind == "terminus":
		game._box(n, Vector3(0, 7.2, 8.36), Vector3(5.5, 1.1, 0.1), "BoatBlue")
		game._sign(n, i.name if i.name != "" else "CENTRAL", Vector3(0, 7.2, 8.43), 0.0152, Color("f6e7b8"))
		for s in [-1.0, 1.0]:
			game._sign(n, "CENTRAL  STATION", Vector3(9.0 * s, 6.05, 6.72), 0.0075, Color("26221d"))
	elif i.kind == "inn":
		game._sign(n, INNS[i.id % INNS.size()], Vector3(0, 3.46, 2.95), 0.0075, Color("f0cf86"))
		for s in [-1.0, 1.0]:
			game._sign(n, INNS[i.id % INNS.size()].replace("THE ", "").replace(" ", "\n"), Vector3(4.8 + 0.07 * s, 3.25, 3.75), 0.0042, Color("f3ecd8")).rotation.y = PI / 2.0 * s
	elif i.kind == "shop":
		game._sign(n, SHOPS[i.id % SHOPS.size()], Vector3(0, 3.17, 2.82), 0.0082, Color("f3ecd8"))
	elif i.kind == "fish_market":
		game._sign(n, "FISH MARKET", Vector3(0, 4.45, -6.05), 0.0105, Color("f3ecd8")).rotation.y = PI
	elif i.kind == "phone_box":
		game._sign(n, "TELEPHONE", Vector3(0, 2.42, 0.585), 0.0026, Color("26221d"))
	elif i.kind == "bus":
		game._sign(n, "GULL HAVEN", Vector3(2.55, 2.6, 0), 0.0032, Color("26221d")).rotation.y = PI / 2.0
	elif i.kind == "hoarding":
		for row in [["GRAND\nFLOWER\nSHOW", -1.65, 1.95, 0.0062, "26221d"], ["GULL\nHAVEN", 0.0, 1.1, 0.0052, "fff6dc"], ["TEA\nat the\nhalt", 1.65, 1.95, 0.0066, "1f3558"]]:
			game._sign(n, row[0], Vector3(row[1], row[2], 0.075), row[3], Color(row[4]))
	elif i.kind == "signpost":
		for row in [[0.88, 2.72, 0.0], [-0.88, 2.72, 0.0], [0.88, 2.36, PI / 2.0]]:
			var name: String = NAMES[(i.id + int(row[1] * 10.0) + int(row[0])) % NAMES.size()]
			for s in [0.0, PI]:
				var at := Vector3(row[0], row[1], 0.0).rotated(Vector3.UP, row[2]) + Vector3(0, 0, 0.036).rotated(Vector3.UP, row[2] + s)
				game._sign(n, name, at, 0.0026, Color("17171a")).rotation.y = row[2] + s
	elif i.kind == "halt":
		_name_board(n, i.name, Vector3(-7.0, 1.75, -4.3))
		_name_board(n, i.name, Vector3(7.0, 1.75, -4.3))
		for x in [-9.5, 0.0, 9.5]:
			game._put("platform_lamp", Vector3(x, 1.75, -3.6), 0.0, n)
			game._lamp(n, Vector3(x, 5.0, -3.4), 12.0, 7.0)


func _dress_station(n: Node3D, title: String) -> void:
	game._sign(n, title, Vector3(0, 4.56, -6.17), 0.0062, Color("f3ecd8"))
	for x in [-19.0, 19.0]:
		_name_board(n, title, Vector3(x, 1.75, -5.9))
	for x in [-28.0, -14.0, 14.0, 28.0]:
		game._put("platform_lamp", Vector3(x, 1.75, -4.6), 0.0, n)
		game._lamp(n, Vector3(x, 5.2, -4.4), 15.0, 9.0)
	for x in [-4.5, 4.5]:
		game._lamp(n, Vector3(x, 4.7, -3.6), 9.0, 5.0)


func _name_board(n: Node3D, title: String, at: Vector3) -> void:
	var board := Node3D.new()
	board.position = at
	n.add_child(board)
	var w := maxf(4.0, title.length() * 0.42)
	for q in [-w / 2.0 + 0.1, w / 2.0 - 0.1]:
		game._box(board, Vector3(q, 1.0, 0), Vector3(0.13, 2.0, 0.13), "White")
	game._box(board, Vector3(0, 1.45, 0.08), Vector3(w, 0.9, 0.06), "DoorPaint")
	game._sign(board, title, Vector3(0, 1.45, 0.115), 0.0125, Color("f3ecd8"))


## Trees and bushes are drawn together, each kind in one go.
var planted := {}             # [kind, square] -> what stands there, added up, and what was made to show it


func _plant() -> void:
	var town: bool = Downtown.PLACE in game.land.boards
	var by_kind := {}
	for kind in groves:
		by_kind[kind] = []
	for i in items.values():
		if by_kind.has(i.kind):
			by_kind[i.kind].append(i)
	var still := {}
	for kind in groves:
		var spots := []
		for i in by_kind[kind]:
			var y: float = game.land.at(i.x, i.z) - 0.1
			if town and Downtown.level(Vector2(i.x, i.z)) < INF:
				y = Downtown.level(Vector2(i.x, i.z)) - 0.05
			spots.append([Transform3D(Basis(Vector3.UP, i.turn).scaled(Vector3.ONE * i.scale), Vector3(i.x, y, i.z)), i.tint])
		for patch in _patches(spots):
			var o: Vector3 = patch[0][0].origin
			var key := [kind, floori(o.x / 48.0), floori(o.z / 48.0)]
			var sum := hash(patch)
			still[key] = true
			if planted.has(key) and planted[key][0] == sum:       # only what has changed is planted again
				continue
			_grub_up(key)
			planted[key] = [sum, _plant_patch(kind, patch)]
	for key in planted.keys():
		if not still.has(key):
			_grub_up(key)


func _grub_up(key: Array) -> void:
	if planted.has(key):
		for n in planted[key][1]:
			n.queue_free()
		planted.erase(key)


func _plant_patch(kind: String, patch: Array) -> Array:
	var made := []
	if not kind in ["bush", "weeds"]:
		for s in patch:
			var c := CollisionShape3D.new()
			c.shape = CylinderShape3D.new()
			c.shape.radius = 0.32
			c.shape.height = 8.0
			c.position = s[0].origin + Vector3(0, 3.9, 0)
			trunks.add_child(c)
			made.append(c)
	var near := _draw_patch(leafy[kind][0], patch, groves[kind])
	made.append(near)
	if leafy[kind][1] == null:
		_fine(near, 0.0, 330.0)
		return made
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fine(near, 0.0, 150.0)
	var far := _draw_patch(leafy[kind][1], patch, groves[kind])
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fine(far, 150.0, 0.0)
	var shade := _draw_patch(leafy[kind][1], patch, groves[kind])
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	made.append_array([far, shade])
	return made


## Sort [transform, colour] into squares of the table, so that only the squares in view need be drawn.
static func _patches(spots: Array) -> Array:
	var by := {}
	for s in spots:
		var k := Vector2i(floori(s[0].origin.x / 48.0), floori(s[0].origin.z / 48.0))
		if not by.has(k):
			by[k] = []
		by[k].append(s)
	return by.values()


func _fine(n: GeometryInstance3D, from: float, until: float) -> void:
	n.set_meta("from", from)
	n.set_meta("until", until)
	n.add_to_group("fine")
	game.settings.fine(n)


func _draw_patch(mesh: Mesh, patch: Array, into: Node3D) -> MultiMeshInstance3D:
	var mid := Vector3.ZERO                      # drawn about its own middle, as distances are measured from there
	for s in patch:
		mid += s[0].origin / patch.size()
	var n := MultiMeshInstance3D.new()
	n.position = mid
	n.multimesh = MultiMesh.new()
	n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	n.multimesh.use_colors = true
	n.multimesh.mesh = mesh
	n.multimesh.instance_count = patch.size()
	for k in patch.size():
		n.multimesh.set_instance_transform(k, patch[k][0].translated(-mid))
		n.multimesh.set_instance_color(k, patch[k][1])
	into.add_child(n)
	return n


## Fences and the like: each still has a node of its own, but they are drawn together.
const FLOCK := ["fence", "telegraph", "quay_wall"]


static func in_flock(kind: String) -> bool:
	return kind in FLOCK or KINDS[kind].has("run")


func _gather() -> void:
	for c in flocks.get_children():
		c.queue_free()
	for kind in KINDS:
		if not in_flock(kind):
			continue
		var spots := []
		for i in of(kind):
			if nodes.has(i.id):
				spots.append([place(i), Color.WHITE])
		if spots.is_empty():
			continue
		if not flock_mesh.has(kind):
			flock_mesh[kind] = game._mesh_of(kind)
		for patch in _patches(spots):
			_draw_patch(flock_mesh[kind], patch, flocks)


## Set everything back on the ground after the land has changed.
## Trees and wires again, after many were added or taken away at once.
func replant() -> void:
	if game.land.hush:
		return
	_plant()
	_string_wires()


func settle() -> void:
	if game.land.hush:
		return
	for id in nodes:
		nodes[id].transform = place(items[id])
	refresh()


func _string_wires() -> void:
	if wires:
		wires.queue_free()
		wires = null
	var tops: Array = items.values().filter(func(i): return i.kind == "telegraph").map(func(i): return place(i))
	var mesh := ArrayMesh.new()
	for i in tops.size() - 1:
		if tops[i].origin.distance_to(tops[i + 1].origin) > 40.0:
			continue
		for y in [7.81, 8.41]:
			for z in [-0.85, 0.85]:
				var a: Vector3 = tops[i] * Vector3(0, y, z)
				var b: Vector3 = tops[i + 1] * Vector3(0, y, z)
				var pts := PackedVector3Array()
				for k in 17:
					var t := k / 16.0
					pts.append(a.lerp(b, t) + Vector3.DOWN * 4.0 * t * (1.0 - t) * 0.75)
				var arr := []
				arr.resize(Mesh.ARRAY_MAX)
				arr[Mesh.ARRAY_VERTEX] = pts
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arr)
	if mesh.get_surface_count() == 0:
		return
	wires = MeshInstance3D.new()
	wires.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.035, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 130.0
	m.distance_fade_max_distance = 45.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wires.material_override = m
	wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wires)


## Put a gated crossing wherever the lane meets the railway.
func find_crossings() -> void:
	for c in crossing_root.get_children():
		c.queue_free()
	crossings.clear()
	var all := lanes()
	for l in all.size():
		_cross(all[l], l)


func _cross(road: PackedVector2Array, lane: int) -> void:
	for k in road.size() - 1:
		var mid := (road[k] + road[k + 1]) / 2.0
		var hit: Array = game.plan.nearest(mid, 3.0)
		if not hit.is_empty() and absf(game.land.at(mid.x, mid.y) - game.plan.up(hit[1], hit[2])) > 2.5:
			continue                      # one goes over the other
		if hit.is_empty() or game.hidden(hit[3]):
			continue
		var e: Dictionary = game.plan.edges[hit[1]]
		var i := clampi(int(hit[2] / e.len * (e.pts.size() - 1)), 6, maxi(6, e.pts.size() - 7))
		for j in range(maxi(i - 8, 0), mini(i + 8, e.pts.size() - 1)):
			var x = Geometry2D.segment_intersects_segment(road[k], road[k + 1], e.pts[j], e.pts[j + 1])
			if x == null or crossings.any(func(c): return c.at.distance_to(x) < 1.0):
				continue
			_make_crossing(x, (e.pts[j + 1] - e.pts[j]).normalized(), (road[k + 1] - road[k]).normalized(), hit[1], e.len * j / (e.pts.size() - 1), road, lane)
			break


func _make_crossing(at: Vector2, rail: Vector2, lane: Vector2, edge: int, along: float, road: PackedVector2Array, which: int) -> void:
	var c := {"at": at, "edge": edge, "along": along, "gates": [], "shut": 0.0, "k": 0, "lane": which}
	var best := INF
	for k in road.size():
		if road[k].distance_to(at) < best:
			best = road[k].distance_to(at)
			c.k = k
	game._put("crossing", Vector3(at.x, game.plan.rail_top + game.plan.up(edge, along), at.y), -rail.angle(), crossing_root)
	for s in [-1.0, 1.0]:   # one gate each side, hinged on the left of the lane
		var post: Vector2 = at + lane * s * 3.4 + lane.orthogonal() * s * 2.3
		var g: Node3D = game._put("gate", Vector3(post.x, game.plan.up(edge, along), post.y), 0.0, crossing_root)
		var closed: float = -(lane.orthogonal() * -s).angle()
		c.gates.append([g, closed, closed - PI / 2.0])
		g.rotation.y = closed - PI / 2.0
	crossings.append(c)


# --- finding things -------------------------------------------------------

func local(i: Dictionary, p: Vector2) -> Vector2:
	return (p - Vector2(i.x, i.z)).rotated(i.turn)


func under(p: Vector2, margin := 0.4) -> int:
	var best := -1
	var least := INF
	var far := 80.0 + margin             # further off than anything reaches
	for i in items.values():
		if absf(i.x - p.x) > far or absf(i.z - p.y) > far or KINDS[i.kind].has("over"):
			continue
		var b: Array = KINDS[i.kind].box
		var q := local(i, p)
		if i.kind == "fence":
			q.x -= 2.0
		if absf(q.x) < b[0] + margin and q.y > b[1] - margin and q.y < b[2] + margin:
			var area: float = b[0] * (b[2] - b[1])
			if area < least:
				least = area
				best = i.id
	return best


## Would a building with this footprint stand clear of track and other buildings?
func fits(kind: String, at: Vector2, turn: float) -> String:
	var b: Array = KINDS[kind].box
	var snap: float = KINDS[kind].get("snap", 0.0)
	if not game.land.on_board(at, 1.0):
		return "That is off the board"
	if KINDS[kind].has("round") and (game.has_hill() and game._first_depth(Vector3(at.x, 1, at.y), 24.0, 24.0) > 0.0 or not game.land.on_board(at, 12.9)):
		return "There is no room for it there"
	if KINDS[kind].has("float") and game.land.at(at.x, at.y) > game.land.water_at(at) - 0.5:
		return "It needs deeper water"
	if KINDS[kind].has("over"):
		return ""
	if game.loggers.near_rails(at, minf(maxf(b[0], b[2]), 4.0) + 1.0):
		return "The loggers' railway is in the way"
	if game.quarrymen.near_rails(at, minf(maxf(b[0], b[2]), 4.0) + 0.8):
		return "The quarry's own railway is in the way"
	if SPREAD.has(kind):
		var by := grown_into(kind, 0.8, at)
		if by >= 0:
			return "%s is in the way" % KINDS[items[by].kind].label
	var big: bool = b[0] > 1.5
	var step := 1.0 if big else 0.5
	var x: float = -b[0]
	while x <= b[0]:
		var z: float = b[1]
		while z <= b[2]:
			if KINDS[kind].has("round") and Vector2(x, z).length() > b[0]:
				z += step
				continue
			var p := at + Vector2(x, z).rotated(-turn)
			var hit: Array = game.plan.nearest(p, 1.55 if snap > 0.0 else 2.4)
			if not hit.is_empty() and not game.hidden(hit[3]):
				return "The track is in the way"
			z += step
		x += step
	if big:
		for i in items.values():
			var o: Array = KINDS[i.kind].box
			if o[0] <= 1.5 or KINDS[i.kind].has("over") or KINDS[kind].has("run") and KINDS[i.kind].has("run"):
				continue
			var other := local(i, at + Vector2(0, (b[1] + b[2]) / 2.0).rotated(-turn))
			if KINDS[kind].has("round"):
				var q := local(i, at)
				var gap := Vector2(maxf(absf(q.x) - o[0], 0.0), maxf(maxf(o[1] - q.y, q.y - o[2]), 0.0)).length()
				if gap < b[0] + 0.3:
					return "%s is in the way" % KINDS[i.kind].label
				continue
			var need: float = minf(b[0], (b[2] - b[1]) / 2.0) + 0.2
			if absf(other.x) < o[0] + need and other.y > o[1] - need and other.y < o[2] + need:
				return "%s is in the way" % KINDS[i.kind].label
	return ""


## Turn a platform or loading dock to face the nearest track: [place, turn], or [] if none is near.
func beside_track(kind: String, p: Vector2) -> Array:
	var hit: Array = game.plan.nearest(p, 12.0)
	if hit.is_empty():
		return []
	var h: Vector2 = game.plan.heading(hit[1], hit[2])
	var out: Vector2 = (p - hit[3]).normalized()
	var side := h.orthogonal()
	if side.dot(out) < 0.0:
		side = -side
	return [hit[3] + side * KINDS[kind].snap, Vector2(-side.x, -side.y).angle_to(Vector2.DOWN), game.plan.up(hit[1], hit[2]), hit]


## Why nothing can be put beside the track here: it has to be level, and on the ground.
func track_unfit(kind: String, hit: Array) -> String:
	for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var d: float = clampf(hit[2] + k * KINDS[kind].reach, 0.0, game.plan.edges[hit[1]].len)
		if game.plan.bridged(hit[1], d):
			return "It cannot stand beside a bridge"
		if game.plan.way(hit[1], d) == 2:
			return "It cannot stand in a tunnel"
		if absf(game.plan.up(hit[1], d) - game.plan.up(hit[1], hit[2])) > 0.12:
			return "The track has to be level there"
	return ""
