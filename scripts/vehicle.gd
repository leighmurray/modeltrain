extends RefCounted
## One engine, carriage or wagon. On the rails it follows its train; when it comes off, its
## body is handed over to the physics engine. Distances are centimetres, masses are tonnes.

# Overhang from the origin to the buffer faces, pivots, axles, half-length and mass. "solid" is
# the shape used in a wreck: boxes as [x0, x1, half width, y0, y1].
const KINDS := {
	"loco": {"label": "Tank engine", "filler": Vector3(2.05, 3.5, 1.14), "front": 6.63, "rear": 6.11, "pivots": [2.015, -2.015], "axles": [2.015, 0.0, -2.015], "half": 6.0, "mass": 57.0, "pony": 0.555,
		"driver": 0.81, "crank": 0.35, "rod": 2.6, "main": 0.0, "slide": 0.9, "pull": 640.0, "skin": "Paint", "colour": "1d3318", "wheels": "1b1c1d",
		"chimney": Vector3(4.15, 4.35, 0), "whistle": Vector3(-1.98, 4.05, 0), "valves": Vector3(-0.42, 4.12, 0), "lamps": [Vector3(5.07, 3.78, 0), Vector3(-6.1, 3.72, 0)], "plate": Vector3(-4.8, 2.59, 1.462), "eye": Vector3(-2.9, 3.55, 1.75), "cab": Vector3(-3.1, 2.5, 0),
		"solid": [[-5.6, 6.0, 1.42, 0.5, 1.85], [-5.85, 2.5, 1.40, 1.85, 3.5], [2.5, 4.95, 0.82, 1.85, 3.5], [-4.3, -2.2, 1.45, 3.5, 4.3], [3.9, 4.4, 0.3, 3.5, 4.3], [-5.2, 5.6, 0.95, 0.02, 0.5]]},
	"saddle": {"label": "Saddle tank", "filler": Vector3(1.6, 3.63, 0), "tank": 0.7, "front": 4.41, "rear": 4.51, "pivots": [1.75, -1.75], "axles": [1.75, 0.0, -1.75], "half": 3.9, "mass": 30.0,
		"driver": 0.627, "crank": 0.30, "rod": 1.6, "main": 0.0, "slide": 0.82, "pull": 360.0, "skin": "Paint", "colour": "4a1414",
		"chimney": Vector3(2.88, 4.03, 0), "whistle": Vector3(-1.3, 4.0, 0), "valves": Vector3(-0.5, 3.86, 0), "lamps": [Vector3(3.67, 3.32, 0), Vector3(-4.15, 2.52, 0)], "plate": Vector3(-1.97, 2.03, 1.292), "eye": Vector3(-2.65, 3.05, 1.6), "cab": Vector3(-2.5, 2.3, 0),
		"solid": [[-3.9, 3.9, 1.40, 0.62, 1.5], [-1.5, 3.45, 1.07, 2.15, 3.5], [-1.5, 3.45, 0.75, 1.5, 2.15], [-3.9, -1.4, 1.27, 1.5, 3.85], [2.65, 3.1, 0.25, 3.5, 4.0], [-2.4, 2.4, 0.95, 0.02, 0.62]]},
	# "diesel" is the slowest and fastest its engine turns; "gears" is how fast each of them goes, in cm/s
	"shunter": {"label": "Diesel shunter", "diesel": [350.0, 1200.0], "gears": [2.4, 4.4, 6.8, 9.6, 13.0], "horn": "horn_low", "voice": "gardner", "filler": Vector3(-0.2, 1.84, 1.24), "front": 4.23, "rear": 4.90, "pivots": [1.575, -1.575], "axles": [1.575, 0.0, -1.575], "half": 4.3, "mass": 31.0,
		"driver": 0.613, "crank": 0.26, "pull": 430.0, "skin": "Paint", "colour": "1c3d2a", "wheels": "1b1c1d",
		"chimney": Vector3(2.2, 4.30, -0.36), "whistle": Vector3(-0.6, 4.0, -0.5), "lamps": [Vector3(3.22, 3.49, 0), Vector3(-3.92, 3.78, 0)], "plate": Vector3(-1.85, 2.14, 1.436), "eye": Vector3(-1.7, 3.15, 1.75), "cab": Vector3(-2.3, 2.6, 0),
		"solid": [[-4.2, 3.55, 1.42, 0.6, 1.5], [-0.92, 3.2, 0.85, 1.5, 3.25], [-3.72, -0.92, 1.43, 1.5, 4.1], [-3.3, 2.4, 0.95, 0.02, 0.6]]},
	"port_diesel": {"label": "Port diesel", "diesel": [600.0, 1800.0], "gears": [4.0, 8.0, 13.0, 19.0], "horn": "horn_low", "voice": "aec", "filler": Vector3(0.6, 1.0, 1.28), "front": 8.6, "rear": 8.6, "pivots": [4.14, -4.14], "axles": [5.52, 2.76, -2.76, -5.52], "half": 8.0, "mass": 87.0,
		"driver": 0.575, "crank": 0.0, "pull": 900.0, "skin": "Paint", "colour": "1c4a33",
		"chimney": Vector3(1.6, 4.5, 0), "whistle": Vector3(-0.1, 4.85, 0.55), "lamps": [Vector3(7.99, 2.07, 1.1), Vector3(-7.99, 2.07, 1.1)], "plate": Vector3(-5.2, 2.3, 1.05), "eye": Vector3(-0.9, 3.75, 1.1), "cab": Vector3(-0.9, 2.9, 0),
		"solid": [[-7.9, 7.9, 1.45, 0.62, 1.75], [0.6, 7.0, 1.0, 1.75, 4.1], [-2.2, 0.5, 1.48, 1.75, 4.6], [-6.9, -2.2, 1.0, 1.75, 3.55], [-5.5, 5.5, 1.0, 0.02, 0.62]]},
	"railcar": {"label": "Diesel railcar", "diesel": [450.0, 1800.0], "gears": [4.0, 8.0, 14.0, 22.0], "horn": "horn_two", "tail": "horn_tail", "voice": "aec", "filler": Vector3(0.9, 1.1, 1.52), "front": 9.32, "rear": 9.32, "pivots": [5.6, -5.6], "axles": [6.75, 4.45, -4.45, -6.75], "axle": 0.53, "half": 8.9, "mass": 26.0,
		"driver": 0.53, "crank": 0.0, "pull": 300.0, "skin": "Paint", "colour": "24140d", "seats": 16,
		"chimney": Vector3(-2.3, 0.75, 1.5), "low": true, "whistle": Vector3(6.9, 4.36, 0), "lamps": [Vector3(8.73, 1.72, 0), Vector3(-8.73, 1.72, 0)], "plate": Vector3(2.5, 2.2, 1.562), "eye": Vector3(7.05, 3.12, 0.55), "both": true, "cab": Vector3(7.0, 3.4, 0),
		"solid": [[-8.6, 8.6, 1.5, 0.62, 2.4], [-7.6, 7.6, 1.5, 2.4, 3.9], [-6.5, 6.5, 1.0, 3.9, 4.25], [4.4, 6.9, 1.1, 0.02, 0.62], [-6.9, -4.4, 1.1, 0.02, 0.62]]},
	"express": {"label": "Express engine", "tank": 1.5, "with": "tender", "front": 6.64, "rear": 4.45, "pivots": [4.40, -0.85], "axles": [5.54, 3.26, 0.9, -2.6], "half": 6.0, "mass": 54.0,
		"driver": 1.153, "crank": 0.36, "axle": 0.627, "main": 0.9, "pull": 700.0, "skin": "Paint", "colour": "1d3557",
		"chimney": Vector3(4.68, 4.58, 0), "whistle": Vector3(-2.1, 4.2, 0), "valves": Vector3(1.2, 4.65, 0), "lamps": [Vector3(5.67, 4.02, 0), Vector3(-14.25, 3.64, 0)], "plate": Vector3(-3.2, 2.32, 1.342), "eye": Vector3(-3.0, 3.5, 1.65), "cab": Vector3(-3.2, 2.6, 0),
		"solid": [[-4.2, 6.1, 1.40, 0.7, 1.56], [-2.4, 5.6, 0.92, 1.56, 3.8], [-4.1, -2.2, 1.35, 1.56, 4.1], [4.4, 5.0, 0.3, 3.8, 4.55], [-3.5, 5.9, 0.95, 0.02, 0.7]]},
	"tender": {"label": "Tender", "filler": Vector3(-3.75, 3.42, 0), "front": 4.75, "rear": 5.27, "pivots": [2.62, -2.62], "axles": [3.58, 1.66, -1.66, -3.58], "axle": 0.6, "half": 4.7, "mass": 44.0, "skin": "Paint", "colour": "1d3557",
		"solid": [[-4.7, 4.7, 1.40, 0.95, 3.45], [-3.9, 3.9, 1.0, 0.02, 0.95]]},
	# "with" comes coupled on behind, and "train" too if there is room for it
	"hall": {"label": "Hall class express", "tank": 1.7, "with": "hall_tender", "train": ["coach", "coach"], "name": "ELDERWICK HALL", "front": 7.72, "rear": 5.6, "pivots": [4.65, -2.25], "axles": [5.87, 3.43, 1.55, -0.9, -3.6], "half": 7.1, "mass": 75.0,
		"driver": 1.05, "crank": 0.43, "rod": 3.3, "main": -0.9, "slide": 1.05, "pull": 880.0, "skin": "Paint", "colour": "650e19",
		"chimney": Vector3(4.55, 4.66, 0), "whistle": Vector3(-3.35, 4.55, 0), "valves": Vector3(1.1, 4.5, 0), "lamps": [Vector3(5.505, 4.16, 0), Vector3(-13.65, 3.76, 0)], "plate": Vector3(-4.45, 2.5, 1.346), "eye": Vector3(-4.0, 3.65, 1.65), "cab": Vector3(-4.4, 2.7, 0),
		"solid": [[-5.4, 7.1, 1.38, 0.45, 1.98], [-3.5, 5.5, 0.95, 1.98, 4.0], [-5.5, -3.5, 1.35, 1.98, 4.45], [4.2, 4.9, 0.3, 4.0, 4.8], [-4.6, 6.4, 0.95, 0.02, 0.45]]},
	"hall_tender": {"label": "Tender", "filler": Vector3(-3.1, 3.45, 0), "front": 4.0, "rear": 4.42, "pivots": [2.3, -2.3], "axles": [2.62, 0.0, -2.62], "half": 3.85, "mass": 47.0, "skin": "Paint", "colour": "650e19",
		"solid": [[-3.85, 3.85, 1.38, 0.9, 3.55], [-3.2, 3.2, 1.0, 0.02, 0.9]]},
	# Articulated: "units" are the middles of its two driving units and its trailing truck, which
	# each follow the rails while the boiler rides over them.
	"allegheny": {"label": "Allegheny", "tank": 2.4, "with": "long_tender", "front": 11.85, "rear": 10.65, "pivots": [6.4, -6.4], "units": [5.3, -2.4, -7.4], "axles": [7.3, 5.3, 3.3, -0.4, -2.4, -4.4], "half": 10.9, "mass": 150.0,
		"driver": 0.88, "crank": 0.33, "rod": 2.35, "main": 0.0, "slide": 1.2, "pull": 1600.0, "tone": 0.80, "skin": "Paint", "colour": "26272b",
		"chimney": Vector3(8.35, 5.06, 0), "whistle": Vector3(-3.2, 5.0, -0.62), "valves": Vector3(-2.4, 5.0, 0), "lamps": [Vector3(11.02, 2.86, 0), Vector3(-22.1, 4.21, 0)], "plate": Vector3(-9.45, 2.53, 1.508), "board": Vector3(10.235, 4.67, 0), "eye": Vector3(-8.3, 4.1, 2.0), "cab": Vector3(-9.4, 2.8, 0),
		"solid": [[-10.5, 11.0, 1.36, 0.45, 2.3], [-3.5, 10.0, 1.34, 2.3, 4.8], [-10.4, -3.5, 1.45, 2.3, 4.8], [-9.0, 10.0, 0.95, 0.02, 0.45]]},
	"long_tender": {"label": "Long tender", "filler": Vector3(-4.0, 3.95, 0), "front": 5.7, "rear": 5.75, "pivots": [3.0, -3.0], "axles": [4.2, 3.0, 1.8, -1.2, -2.4, -3.6, -4.8], "half": 5.5, "mass": 70.0, "skin": "Paint", "colour": "26272b",
		"solid": [[-5.5, 5.5, 1.38, 1.2, 3.9], [-4.8, 4.8, 0.95, 0.02, 1.2]]},
	"coach": {"label": "Coach", "front": 8.90, "rear": 8.90, "pivots": [5.6, -5.6], "axles": [6.95, 4.25, -4.25, -6.95], "half": 8.3, "mass": 31.0, "skin": "Paint", "colour": "3f0d12", "seats": 16,
		"number": [-6.5, 2.435, 1.557, 0.0034], "solid": [[-8.3, 8.3, 1.55, 1.0, 3.95], [-8.2, 8.2, 1.10, 3.95, 4.5], [4.0, 7.2, 1.1, 0.02, 1.0], [-7.2, -4.0, 1.1, 0.02, 1.0]]},
	"open_wagon": {"label": "Coal wagon", "front": 3.40, "rear": 3.40, "pivots": [1.576, -1.576], "axles": [1.576, -1.576], "half": 2.83, "mass": 9.0, "skin": "WagonGrey", "colour": "434f5a", "carries": "coal",
		"number": [-1.62, 1.62, 1.325, 0.0075], "solid": [[-2.9, 2.9, 1.32, 1.0, 2.8], [-2.1, 2.1, 1.0, 0.02, 1.0]]},
	"box_wagon": {"label": "Container wagon", "front": 8.42, "rear": 8.42, "pivots": [5.3, -5.3], "axles": [6.335, 4.265, -4.265, -6.335], "half": 7.7, "mass": 20.0, "skin": "Paint", "colour": "1c3d2a", "carries": "boxes",
		"number": [-4.6, 1.2, 0.79, 0.0035], "solid": [[-7.75, 7.75, 1.35, 0.9, 1.42], [-7.0, 7.0, 1.38, 1.42, 4.7], [3.8, 6.8, 1.0, 0.02, 0.9], [-6.8, -3.8, 1.0, 0.02, 0.9]]},
	"timber_wagon": {"label": "Timber wagon", "front": 3.62, "rear": 3.62, "pivots": [1.72, -1.72], "axles": [1.72, -1.72], "half": 3.05, "mass": 10.0, "skin": "WagonGrey", "colour": "3f4a44", "carries": "timber",
		"number": [-1.75, 1.26, 1.25, 0.005], "solid": [[-3.1, 3.1, 1.27, 1.05, 1.5], [-2.9, 2.9, 1.1, 1.5, 2.8], [-2.2, 2.2, 1.0, 0.02, 1.05]]},
	"stone_wagon": {"label": "Stone wagon", "front": 3.17, "rear": 3.17, "pivots": [1.43, -1.43], "axles": [1.43, -1.43], "half": 2.6, "mass": 12.0, "skin": "WagonGrey", "colour": "6a3f2a", "carries": "stone",
		"number": [-1.6, 1.98, 1.325, 0.0055], "solid": [[-2.65, 2.65, 1.30, 1.0, 2.3], [-2.0, 2.0, 1.0, 0.02, 1.0]]},
	"van": {"label": "Goods van", "front": 3.37, "rear": 3.37, "pivots": [1.55, -1.55], "axles": [1.55, -1.55], "half": 2.80, "mass": 12.0, "skin": "VanBrown", "colour": "8a4a36", "carries": "parcels",
		"number": [-2.32, 1.53, 1.342, 0.0054], "solid": [[-2.85, 2.85, 1.38, 1.0, 3.6], [-2.85, 2.85, 0.9, 3.6, 4.0], [-2.1, 2.1, 1.0, 0.02, 1.0]]},
	"tank_wagon": {"label": "Milk tank", "front": 4.07, "rear": 4.07, "pivots": [2.275, -2.275], "axles": [2.275, 0.0, -2.275], "half": 3.5, "mass": 11.0, "skin": "TankPaint", "colour": "16294a", "carries": "milk",
		"number": [-1.7, 1.175, 1.205, 0.0045], "solid": [[-3.5, 3.5, 1.28, 1.0, 1.35], [-3.2, 3.2, 1.05, 1.35, 3.5], [-2.8, 2.8, 1.0, 0.02, 1.0]]},
	"snowplough": {"label": "Snowplough", "front": 4.45, "rear": 5.19, "pivots": [1.1, -3.3], "axles": [1.1, -1.3, -3.3], "half": 4.5, "mass": 27.0, "skin": "VanBrown", "colour": "5e2018",
		"solid": [[-4.6, 1.9, 1.5, 0.5, 3.5], [1.9, 3.3, 0.8, 0.5, 3.4], [1.9, 4.3, 1.5, 0.12, 0.7], [-3.6, 1.4, 1.0, 0.02, 0.5]]},
	"ballast_hopper": {"label": "Ballast hopper", "front": 4.32, "rear": 4.32, "pivots": [2.45, -2.45], "axles": [2.45, -2.45], "half": 3.75, "mass": 22.0, "skin": "BrakeGrey", "colour": "434f5a",
		"number": [1.8, 2.66, 1.395, 0.0055], "solid": [[-3.75, 3.75, 1.35, 1.0, 1.5], [-3.3, 2.8, 1.43, 1.5, 3.5], [-2.9, 2.9, 1.0, 0.02, 1.0]]},
	"steam_crane": {"label": "Breakdown crane", "front": 4.77, "rear": 4.77, "pivots": [1.6, -1.6], "axles": [2.25, 0.75, -0.75, -2.25], "half": 4.2, "mass": 48.0, "skin": "PillarRed", "colour": "7a1410",
		"solid": [[-4.2, 4.2, 1.40, 0.6, 1.9], [-3.1, 1.3, 1.20, 1.9, 4.3], [-2.8, 2.8, 1.0, 0.02, 0.6]]},
	"jib_runner": {"label": "Crane runner", "front": 4.97, "rear": 4.97, "pivots": [2.95, -2.95], "axles": [2.95, 0.0, -2.95], "half": 4.4, "mass": 11.0, "skin": "PillarRed", "colour": "7a1410",
		"solid": [[-4.4, 4.4, 1.36, 0.9, 2.1], [-3.5, 3.5, 1.0, 0.02, 0.9]]},
	"grinding_coach": {"label": "Rail grinder", "front": 7.67, "rear": 7.67, "pivots": [4.95, -4.95], "axles": [6.15, 3.75, -3.75, -6.15], "half": 7.0, "mass": 42.0, "skin": "Paint", "colour": "8a6a2a",
		"solid": [[-7.0, 7.0, 1.5, 1.05, 3.8], [-6.9, 6.9, 1.0, 3.8, 4.25], [-6.4, 6.4, 1.05, 0.3, 1.05]]},
	"water_tank": {"label": "Water carrier", "front": 4.87, "rear": 4.87, "pivots": [2.15, -2.15], "axles": [2.95, 1.35, -1.35, -2.95], "half": 4.2, "mass": 38.0, "skin": "TankPaint", "colour": "8b9093",
		"solid": [[-4.2, 4.2, 1.38, 1.0, 1.5], [-4.0, 4.0, 1.34, 1.5, 2.95], [-2.9, 2.9, 1.34, 2.95, 3.7], [-3.5, 3.5, 1.0, 0.02, 1.0]]},
	"brake_van": {"label": "Brake van", "front": 4.77, "rear": 4.77, "pivots": [2.8, -2.8], "axles": [2.8, -2.8], "half": 4.2, "mass": 16.0, "skin": "BrakeGrey", "colour": "56656f",
		"number": [1.05, 2.215, 1.312, 0.0068], "solid": [[-4.25, 4.25, 1.38, 1.0, 2.6], [-0.9, 4.25, 1.35, 2.6, 4.0], [-4.25, -0.9, 1.35, 3.6, 4.0], [-3.3, 3.3, 1.0, 0.02, 1.0]]},
}

# Trains that arrive made up, with a crew who know what they are for.
const SETS := {
	"plough": {"label": "Snowplough train", "about": "clears the line", "picture": "snowplough", "cars": [["snowplough", ""], ["loco", "26272b"], ["snowplough", "", -1]]},
	"ballast": {"label": "Ballast train", "about": "mends the track", "picture": "ballast_hopper", "cars": [["saddle", "26272b"], ["ballast_hopper", ""], ["ballast_hopper", ""], ["brake_van", ""]]},
	"grind": {"label": "Rail grinding train", "about": "smooths the rails", "picture": "grinding_coach", "cars": [["loco", "26272b"], ["water_tank", ""], ["grinding_coach", ""]]},
	"breakdown": {"label": "Breakdown train", "about": "goes to crashes", "picture": "steam_crane", "cars": [["jib_runner", ""], ["steam_crane", ""], ["van", "8c1a14"], ["loco", "26272b"]]},
}

static var rail_grip := 1.0   # less in the wet, and less again in snow

var id := 0
var number := 0
var colour := ""            # paint, as a hex string
var load := {}              # what a wagon carries: { "cargo", "job" }
var riders := {}            # who is in a coach: destination -> how many
var crew := false           # an engine driven by its own crew
var duty := ""              # what it is on call for: "plough", "ballast", "breakdown" or "grind"
var home := Vector2.INF     # the end of the road where it waits for that
var called := false         # and whether it is out on a call
var kind := ""
var spec: Dictionary
var title: String:
	get: return "No. %d  %s" % [number, spec.label.to_upper()]
var train = null            # the train it belongs to, or null when wrecked
var slip := 0.0             # how much faster the driving wheels are going than the rails, cm/s
var spun := 0.0             # distance they have turned for nothing
var turned: float:          # mileage of the driving wheels
	get: return rolled + spun
var rim: float:             # speed of their rims
	get: return speed + slip * signf(reverser)
var water := 1.0           # how full an engine is
var footing := 0.0         # how well the rails hold just here, if anyone has looked
var lift_time := 1.5       # how long it takes to be lowered into place
var face := 1               # 1 when it points towards the front of its train
var rolled := 0.0           # its own mileage, forwards positive
var body: RigidBody3D
var bogies: Array = []
var wheels: Array = []
var rods := {}
var fire: OmniLight3D         # glow of the firebox on the tunnel walls
var headlamp: SpotLight3D     # throws its beam from whichever end is leading
var lenses: Array = []       # front and rear headlamp glasses

# slack in the couplings: the vehicle surges on its buffers after a jolt
var shift := 0.0
var surge := 0.0
var jolts: Array = []       # [seconds from now, push]

# being put back on the track
var lift := 1.0             # 0 at the wreck, 1 when it is down on the rails
var lift_wait := 0.0
var lift_from := Transform3D()

# engines only
var regulator := 0.0
var reverser := 1.0         # 1 full forward gear, 0 mid-gear, -1 full backward gear
var brake := 0.0            # 0..1, how far the brake handle is over
var stoked := 1.0            # how much of a fire there is: banked down to nothing much while it waits at the depot
var pressure := 192.0       # boiler, pounds per square inch
var blowing := false        # safety valves lifting
# and with an engine that burns oil instead
var revs := 0.0             # how fast it is turning, from ticking over (0) to all it can do (1)
var gear := 0
var stopped := false        # a diesel whose driver has pressed the button
var changing := 0.0         # seconds until the next gear is in

var is_engine: bool:
	get: return spec.has("driver")
var is_diesel: bool:
	get: return spec.has("diesel")
var rpm: float:
	get: return lerpf(spec.diesel[0], spec.diesel[1], revs) * smoothstep(0.0, 0.5, stoked)
var wrecked: bool:
	get: return train == null
## Speed the way the vehicle itself faces, cm/s.
var speed: float:
	get: return train.speed * face if train else 0.0
var vacuum: float:
	get: return train.vacuum if train else 0.0


func _init(k: String) -> void:
	kind = k
	spec = KINDS[k]
	colour = spec.colour


## Tonnes, with whatever is on board.
func weight() -> float:
	return spec.mass + (8.0 if not load.is_empty() else 0.0)


func ahead() -> float:
	return spec.front if face > 0 else spec.rear


func behind() -> float:
	return spec.rear if face > 0 else spec.front


func km_h() -> float:
	return absf(speed) * 0.036 * 87.0


## How hard the engine is working, 0..1. Notching up towards mid-gear uses less steam.
func effort() -> float:
	if is_diesel:               # its lever only says which way, and a governor sees that it does not race
		return regulator * clampf((spec.gears[-1] - absf(speed)) / 1.5, 0.0, 1.0) if train and absf(reverser) > 0.05 else 0.0
	return regulator * pow(absf(reverser), 0.6) if train else 0.0


## Pull towards its own front, before weight is taken into account.
func pull() -> float:
	return signf(reverser) * effort() * spec.pull * pressure / 192.0 * (0.3 if changing > 0.0 else 1.0)


## The pull that reaches the rails. The wheels can only push so hard before they lose their grip,
## and once spinning they push less, until the regulator is eased and they bite again.
func traction(delta: float) -> float:
	var at_rim := pull() * maxf(0.0, 1.0 - (absf(speed) + slip) / 46.0)
	var rail := 1.0 + 0.05 * sin(rolled * 0.13) + 0.03 * sin(rolled * 0.41)     # cleaner here, greasier there
	var holds: float = spec.pull * 0.72 * rail * (footing if footing > 0.0 else rail_grip)
	if slip <= 0.0 and absf(at_rim) <= holds:
		return pull()
	var skid: float = spec.pull * 0.40
	slip = maxf(0.0, slip + (absf(at_rim) - skid) / spec.pull * 85.0 * delta)
	spun += slip * signf(reverser) * delta
	return signf(pull()) * minf(absf(at_rim), skid) if pull() != 0.0 else 0.0


func boiler_ready() -> bool:
	return train != null and lift >= 1.0


func boil(delta: float) -> void:
	if is_diesel:
		_turn_over(delta)
		return
	if wrecked:
		regulator = 0.0
		pressure = move_toward(pressure, 0.0, 14.0 * delta)
		return
	if water <= 0.0:                # nothing left to boil
		pressure = move_toward(pressure, 0.0, 8.0 * delta)
		blowing = false
		return
	if not crew or duty == "":
		stoked = minf(1.0, stoked + delta / 6.0)
	if stoked < 0.5:                # banked: it only keeps warm
		pressure = move_toward(pressure, 150.0, delta * 2.0)
		blowing = false
		return
	# The fireman keeps up with moderate working; hard running draws the boiler down.
	pressure += (0.55 * (200.0 - pressure) / 8.0 - 2.4 * effort() * minf(absf(rim), 40.0) / 32.0) * delta
	if pressure > 198.0:
		blowing = true
	if blowing:
		pressure -= 1.5 * delta
		blowing = pressure > 191.0


## An oil engine, and the gearbox behind it. Slipping the drive takes it away from rest; after that the engine
## turns with the wheels, and drops back each time a higher gear goes in.
func _turn_over(delta: float) -> void:
	if crew:
		stopped = false
	if wrecked or stopped or water <= 0.0:
		regulator = 0.0
		stoked = move_toward(stoked, 0.0, delta * 0.8)
	elif not crew or duty == "":
		stoked = minf(1.0, stoked + delta / 2.5)
	pressure = 192.0 if stoked >= 1.0 else 0.0
	var v := absf(speed) + slip
	var tops: Array = spec.gears
	var load := effort()
	changing = maxf(0.0, changing - delta)
	if v < 0.1:
		gear = 0
	elif changing <= 0.0:
		if load > 0.02 and gear < tops.size() - 1 and v > tops[gear] * 0.9:
			gear += 1
			changing = 0.5
		elif gear > 0 and v < tops[gear - 1] * 0.66:
			gear -= 1
			changing = 0.35 if load > 0.02 else 0.0
	var want := 0.0
	if changing <= 0.0:
		var with_wheels: float = v / tops[gear]
		want = maxf(with_wheels * (0.95 if load > 0.02 else 0.35), (0.22 + 0.5 * load) * (1.0 - with_wheels)) if load > 0.02 or v > 0.1 else 0.0
	revs = move_toward(revs, clampf(want, 0.0, 1.0), delta * (0.8 if want > revs else 1.3))


func ride(delta: float) -> void:
	for j in jolts:
		j[0] -= delta
		if j[0] <= 0.0:
			surge += j[1]
	jolts = jolts.filter(func(j): return j[0] > 0.0)
	surge += (-190.0 * shift - 11.0 * surge) * delta
	shift = clampf(shift + surge * delta, -0.26, 0.26)


func make_body() -> RigidBody3D:
	body = RigidBody3D.new()
	body.mass = spec.mass
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, 1.55, 0)
	body.angular_damp = 0.5
	body.linear_damp = 0.05
	body.contact_monitor = true
	body.max_contacts_reported = 6
	var m := PhysicsMaterial.new()
	m.friction = 0.62
	m.bounce = 0.06
	body.physics_material_override = m
	body.set_meta("vehicle", self)
	for b in spec.solid:
		var s := BoxShape3D.new()
		s.size = Vector3(b[1] - b[0], b[4] - b[3], b[2] * 2.0)
		s.margin = 0.02
		var c := CollisionShape3D.new()
		c.shape = s
		c.position = Vector3((b[0] + b[1]) / 2.0, (b[3] + b[4]) / 2.0, 0)
		body.add_child(c)
	return body


## Tenders come with an engine and are not chosen by themselves.
static func is_tender(k: String) -> bool:
	return KINDS.values().any(func(s): return s.get("with", "") == k)
