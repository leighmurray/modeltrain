extends RefCounted
## Turns the material names used in Blender into weathered PBR materials.

const TEX := "res://assets/textures/"
const SURFACE := preload("res://shaders/surface.gdshader")
const MIXED := preload("res://shaders/mixed.gdshader")
const FOLK := preload("res://shaders/folk.gdshader")          # the same, for people, whose arms and legs swing: see gait.gd
const LAYERS := ["wood", "brick", "stone", "slate", "coal", "ground"]      # as stacked in textures/layers_*.webp
const FOLIAGE := preload("res://shaders/foliage.gdshader")

# name: [colour, roughness, metallic, {extra shader settings}]. "map" names a texture set,
# "tile" its size in centimetres.
const TABLE := {
	"Paint": ["1c3d2a", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.30, "dust": 0.42, "dust_top": 2.6, "scratches": 0.10}],
	"Lining": ["d9b45a", 0.4, 0.0, {"grime": 0.3}], "LiningRed": ["8e2218", 0.4, 0.0, {"grime": 0.3}],
	"Groove": ["0b0b0b", 0.9, 0.0, {}],
	"SmokeboxBlack": ["161617", 0.62, 0.0, {"grime": 0.35, "rust": 0.10, "dust": 0.15}],
	"Black": ["17171a", 0.55, 0.0, {"grime": 0.3, "dust": 0.75, "dust_top": 2.1, "rust": 0.08}],
	"RoofBlack": ["1b1b1d", 0.72, 0.0, {"grime": 0.4, "dust": 0.25}],
	"RoofGrey": ["55585a", 0.78, 0.0, {"grime": 0.75, "dust": 0.1}],
	"Red": ["8c1a12", 0.45, 0.0, {"grime": 0.4, "dust": 0.35, "clearcoat": 0.2}],
	"PlateRed": ["7d1710", 0.4, 0.0, {"grime": 0.2}], "PlateBlue": ["1d3f73", 0.4, 0.0, {}],
	"Brass": ["d1a04a", 0.24, 1.0, {"grime": 0.25}], "Copper": ["b0653f", 0.3, 1.0, {"grime": 0.4}],
	"Steel": ["a9abae", 0.27, 1.0, {"grime": 0.42, "scratches": 0.4}],
	"Tyre": ["6f6d6a", 0.34, 1.0, {"grime": 0.7, "dust": 0.25, "scratches": 0.2}],
	"Wheel": ["1a1a1c", 0.7, 0.0, {"grime": 0.3, "dust": 0.8, "dust_top": 3.0, "rust": 0.15}],
	"WheelPaint": ["1a3827", 0.5, 0.0, {"grime": 0.4, "dust": 0.45, "dust_top": 2.0}],
	"Iron": ["232326", 0.7, 0.1, {"grime": 0.4, "rust": 0.22}],
	"IronPaint": ["1f4436", 0.45, 0.0, {"grime": 0.3, "clearcoat": 0.2}],
	"Rubber": ["101011", 0.85, 0.0, {}],
	"LampBody": ["d8d3c6", 0.5, 0.0, {"grime": 0.45}],
	"Coal": ["2a2a2e", 0.32, 0.0, {"map": "coal", "tile": 1.4, "specular": 0.6}],
	"CoalHeap": ["1c1c1f", 0.6, 0.0, {"map": "coal", "tile": 1.4}],
	"Teak": ["6b4426", 0.5, 0.0, {"map": "wood", "tile": 6.0, "clearcoat": 0.3}],
	"Wood": ["b09a7c", 0.8, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.35}],
	"WoodGrey": ["a39c90", 0.85, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.4}],
	"Varnish": ["c98a55", 0.36, 0.0, {"map": "wood", "tile": 60.0, "clearcoat": 0.5, "normal_depth": 0.4, "grime": 0.05}],
	"WagonGrey": ["9a9c98", 0.75, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.55, "dust": 0.35, "dust_top": 2.6, "rust": 0.06}],
	"VanBrown": ["8a4a36", 0.72, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.45, "dust": 0.35, "dust_top": 2.6}],
	"Seat": ["4a1b22", 0.95, 0.0, {}], "Leather": ["5a3520", 0.5, 0.0, {}], "Trunk": ["243040", 0.6, 0.0, {}],
	"White": ["d3cdbf", 0.55, 0.0, {"grime": 0.4}], "Cream": ["c9b98e", 0.6, 0.0, {"grime": 0.4}],
	"DoorPaint": ["1f4436", 0.4, 0.0, {"clearcoat": 0.3, "grime": 0.3}],
	"Brick": ["d8d2cc", 0.9, 0.0, {"map": "brick", "tile": 5.0, "grime": 0.45, "dust": 0.2, "dust_top": 2.5}],
	"StoneWall": ["d6cfc0", 0.9, 0.0, {"map": "stone", "tile": 6.0, "grime": 0.35}],
	"Stone": ["c4bcac", 0.9, 0.0, {"map": "stone", "tile": 7.0, "grime": 0.5}],
	"Flag": ["9a9284", 0.88, 0.0, {"grime": 0.5}],
	"Asphalt": ["4c4a48", 0.92, 0.0, {"map": "ground", "tile": 6.0, "normal_depth": 0.5, "grime": 0.3}],
	"Slate": ["c9ced4", 0.65, 0.0, {"map": "slate", "tile": 5.0, "grime": 0.4}],
	"WingCloth": ["d9d6cc", 0.5, 0.0, {"grime": 0.2, "clearcoat": 0.2}], "Snow": ["dfe6ee", 0.85, 0.0, {"grime": 0.12}], "Tile": ["b5654a", 0.85, 0.0, {"map": "slate", "tile": 4.0, "grime": 0.5}], "Log": ["5e422c", 0.85, 0.0, {"map": "wood", "tile": 6.0, "grime": 0.45, "normal_depth": 1.3}], "Patina": ["6f9a86", 0.6, 0.0, {"grime": 0.45}],
	"Terracotta": ["9a4f31", 0.85, 0.0, {"grime": 0.5}], "Porcelain": ["e4e2da", 0.15, 0.0, {}],
	"Sleeper": ["7d6b5c", 0.9, 0.0, {"map": "wood", "tile": 4.0, "grime": 0.55, "normal_depth": 1.6}],
	"RailSide": ["38241a", 0.9, 0.0, {"grime": 0.6, "rust": 0.22}],
	"RailHead": ["b9babd", 0.18, 1.0, {"grime": 0.12, "scratches": 0.5}],
	"Ballast": ["6d675f", 0.95, 0.0, {"map": "ground", "tile": 4.0, "grime": 0.4}],
	"BallastStone": ["ffffff", 0.92, 0.0, {"grime": 0.15}],
	"TunnelBrick": ["8f7c6e", 0.95, 0.0, {"map": "brick", "tile": 5.0, "grime": 0.9, "specular": 0.1}],
	"Bore": ["8f7c6e", 0.95, 0.0, {"map": "brick", "tile": 5.0, "grime": 0.9, "specular": 0.1}], "Fascia": ["26352c", 0.6, 0.0, {"grime": 0.15}],
	"SealPale": ["5d5447", 0.35, 0.0, {}], "SealDark": ["2b2824", 0.35, 0.0, {}], "Granite": ["7d7466", 0.92, 0.0, {"grime": 0.5}],
	"QuarryStone": ["565c62", 0.92, 0.0, {"grime": 0.45}], "DryStone": ["8d9195", 0.92, 0.0, {"map": "stone", "tile": 4.0, "grime": 0.5, "normal_depth": 1.5}],
	"Corrugated": ["8d9698", 0.62, 0.15, {"grime": 0.6, "rust": 0.34}], "RoofIron": ["6f6a66", 0.7, 0.1, {"grime": 0.6, "rust": 0.5}], "RustPaint": ["5d4a3e", 0.7, 0.1, {"grime": 0.5, "rust": 0.45}],
	"Scorched": ["2a211c", 0.75, 0.1, {"grime": 0.5, "rust": 0.36}],
	"BearFur": ["3a2415", 1.0, 0.0, {"grime": 0.45, "specular": 0.05}], "BearDark": ["1d120b", 1.0, 0.0, {"grime": 0.3, "specular": 0.05}], "BearSnout": ["4a3322", 0.95, 0.0, {}],
	"Ash": ["2b2a29", 0.95, 0.0, {"grime": 0.4}],
	"AwningBlue": ["2f4a74", 0.85, 0.0, {}],
	"Fleece": ["a99d84", 1.0, 0.0, {}],
	"CowRed": ["5a2714", 0.85, 0.0, {}],
	"CowWhite": ["c9bfab", 0.85, 0.0, {}],
	"Horn": ["b39a70", 0.6, 0.0, {}], "Rock": ["8d8578", 0.95, 0.0, {"map": "rock", "tile": 9.0, "grime": 0.3}], "Sandstone": ["8a5a33", 0.85, 0.0, {"grime": 0.35}], "FairGold": ["b8862f", 0.35, 0.55, {"grime": 0.15}], "FairCream": ["e4d6a8", 0.5, 0.0, {"clearcoat": 0.3, "grime": 0.2}], "FairGreen": ["1f4a33", 0.4, 0.0, {"clearcoat": 0.35, "grime": 0.2}], "FairMaroon": ["4f1018", 0.32, 0.0, {"clearcoat": 0.5, "grime": 0.15}], "Mirror": ["cfd6da", 0.08, 1.0, {}], "PlankPale": ["c9b085", 0.75, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.2}], "TrackPlate": ["7d8284", 0.35, 0.7, {"grime": 0.3, "scratches": 0.4}], "Canvas": ["b3a684", 0.95, 0.0, {"grime": 0.2}], "Teddy": ["9a6a35", 1.0, 0.0, {}], "Coconut": ["4d3019", 1.0, 0.0, {"grime": 0.3}], "Toffee": ["8a1f10", 0.15, 0.0, {"clearcoat": 0.6}], "Planks": ["8a7150", 0.8, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.35}], "HedgeDark": ["0d1508", 1.0, 0.0, {}], "HorseBay": ["43200f", 0.7, 0.0, {}], "HorseGrey": ["8d8a84", 0.8, 0.0, {}], "AwningGreen": ["2f4a2c", 0.95, 0.0, {"grime": 0.4}], "Fawn": ["7d5230", 0.9, 0.0, {}], "FoxRed": ["8a3a12", 0.95, 0.0, {}], "PigPink": ["c29a88", 0.8, 0.0, {"grime": 0.3}],
	"Creosote": ["3d2a1c", 0.9, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.3}], "Cabbage": ["5f8448", 0.8, 0.0, {}], "FlowerBlue": ["4a63b8", 0.9, 0.0, {}], "PondWater": ["182420", 0.06, 0.0, {}],
	"Udder": ["cf9d88", 0.7, 0.0, {}],
	"SlateBlue": ["59636f", 0.8, 0.0, {}],
	# the people: cast in lead, in thick, clean, shiny paint
	"CastSkin": ["c08058", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastWalnut": ["46281a", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastNavy": ["0c1a38", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastTan": ["7d5526", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastGrey": ["474b52", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastRed": ["6e1016", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastBrown": ["33190e", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastBlack": ["0d0e10", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastWhite": ["d2c9b2", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastStraw": ["94621a", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastBlue": ["17407a", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastPink": ["b5606f", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastYellow": ["b57f12", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastGreen": ["153a24", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastScarlet": ["8c130e", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"CastSilver": ["7d8085", 0.34, 0.0, {"clearcoat": 0.55, "grime": 0.0}],
	"Skin": ["b98463", 0.7, 0.0, {}], "CoatNavy": ["1b2438", 0.9, 0.0, {}], "CoatTan": ["8a6d47", 0.9, 0.0, {}],
	"CoatGrey": ["3f4044", 0.9, 0.0, {}], "CoatRed": ["7e2326", 0.9, 0.0, {}], "FlagGreen": ["2f9a58", 0.85, 0.0, {}],
	# the dock, which is of today: boxes, cranes, ships and concrete
	"BoxBlue": ["1c4f86", 0.5, 0.0, {"grime": 0.35, "rust": 0.10}], "BoxRust": ["8a3b26", 0.55, 0.0, {"grime": 0.4, "rust": 0.14}], "BoxWhite": ["cdd0cc", 0.5, 0.0, {"grime": 0.42, "rust": 0.08}],
	"BoxOrange": ["d4651c", 0.5, 0.0, {"grime": 0.3, "rust": 0.08}], "BoxTeal": ["1d6a70", 0.5, 0.0, {"grime": 0.35, "rust": 0.10}], "BoxGrey": ["5f676e", 0.55, 0.0, {"grime": 0.35, "rust": 0.10}],
	"Earth": ["5d4a38", 1.0, 0.0, {"grime": 0.6}], "MetroRed": ["511412", 0.4, 0.0, {"grime": 0.25, "clearcoat": 0.2}], "ElGreen": ["2c3f31", 0.45, 0.0, {"grime": 0.25, "clearcoat": 0.15}], "TramGreen": ["1f5138", 0.35, 0.0, {"grime": 0.15, "clearcoat": 0.35}],
	"ElSteel": ["3d5046", 0.65, 0.0, {"grime": 0.35, "rust": 0.12}], "ElCream": ["c8b88f", 0.7, 0.0, {"grime": 0.25}], "TileJoint": ["9a968c", 0.8, 0.0, {}],
	"CraneBlue": ["1e5a9c", 0.42, 0.0, {"grime": 0.25, "clearcoat": 0.2}], "SafetyYellow": ["e0a912", 0.45, 0.0, {"grime": 0.28}], "HullBlue": ["15335c", 0.4, 0.0, {"grime": 0.3, "rust": 0.06, "clearcoat": 0.2}], "HullRed": ["7c2319", 0.55, 0.0, {"grime": 0.4}],
	"ShipWhite": ["e2e3df", 0.42, 0.0, {"grime": 0.22, "clearcoat": 0.2}], "DeckGreen": ["355a4b", 0.75, 0.0, {"grime": 0.4, "rust": 0.06}], "HatchGrey": ["7d858a", 0.6, 0.0, {"grime": 0.35}], "Concrete": ["86857f", 0.9, 0.0, {"grime": 0.5}],
	# downtown
	"OldConcrete": ["c2b9a6", 0.92, 0.0, {"map": "ground", "tile": 7.0, "normal_depth": 0.3, "grime": 0.8}], "Street": ["959186", 0.94, 0.0, {"map": "ground", "tile": 5.0, "normal_depth": 0.6, "grime": 0.55}], "Sidewalk": ["e6dfd0", 0.92, 0.0, {"map": "stone", "tile": 8.0, "normal_depth": 0.3, "grime": 0.5}],
	"Limestone": ["a8946f", 0.88, 0.0, {"grime": 0.65}], "PaleTerracotta": ["ada089", 0.78, 0.0, {"grime": 0.7}], "BlackBrick": ["46413d", 0.8, 0.0, {"map": "brick", "tile": 5.0, "grime": 0.3}],
	"TanBrick": ["b8935f", 0.9, 0.0, {"grime": 0.5}], "BrownBrick": ["8f6a52", 0.9, 0.0, {"map": "brick", "tile": 5.0, "grime": 0.45}],
	"Bronze": ["5c4427", 0.42, 0.7, {"grime": 0.35}], "Gilt": ["c8962f", 0.3, 0.75, {"grime": 0.15}], "Stainless": ["c3c7ca", 0.24, 0.85, {"grime": 0.12}],
	"NightPane": ["232c35", 0.08, 0.0, {"specular": 0.8}], "SignWhite": ["e9e4d4", 0.6, 0.0, {"glow": Color("ffe2b0"), "night": 1.3}], "NeonGold": ["f0c860", 0.4, 0.0, {"glow": Color("ffc04a"), "night": 5.0}],
	"CabYellow": ["d08400", 0.3, 0.0, {"clearcoat": 0.5, "grime": 0.15}], "PaleYellow": ["eadb8e", 0.8, 0.0, {}],
	"CabBlack": ["2b2d2f", 0.42, 0.0, {"grime": 0.2, "scratches": 0.35, "clearcoat": 0.2}],
	"CabSteel": ["b9bbbd", 0.2, 1.0, {"grime": 0.05, "scratches": 0.35}],
	"CabBrass": ["d3a04c", 0.22, 1.0, {"grime": 0.07, "scratches": 0.25}],
	"CabCopper": ["c4754a", 0.24, 1.0, {"grime": 0.1}],
	"CabWood": ["a35c34", 0.3, 0.0, {"map": "wood", "tile": 14.0, "clearcoat": 0.6, "normal_depth": 0.5, "grime": 0.1}],
	"CabPlate": ["0f1011", 0.35, 0.0, {"grime": 0.1}],
	"TankPaint": ["d9d6cb", 0.3, 0.0, {"clearcoat": 0.4, "grime": 0.35, "dust": 0.35, "dust_top": 2.4}],
	"BrakeGrey": ["8b8f90", 0.72, 0.0, {"map": "wood", "tile": 5.0, "grime": 0.45, "dust": 0.35, "dust_top": 2.6}],
	"BarnRed": ["7a3226", 0.8, 0.0, {"map": "wood", "tile": 6.0, "grime": 0.5}],
	"CreamWall": ["d5c9a8", 0.85, 0.0, {"grime": 0.45}], "Straw": ["b59a55", 0.95, 0.0, {"grime": 0.3}],
	"Sack": ["8d7a58", 0.95, 0.0, {"grime": 0.3}], "Wool": ["d8d1bf", 1.0, 0.0, {"grime": 0.3}],
	"Mown": ["7d9a45", 0.95, 0.0, {"map": "ground", "tile": 5.0, "grime": 0.2}],
	"Limewash": ["e6e1d2", 0.9, 0.0, {"grime": 0.38, "dust": 0.2, "dust_top": 1.8}], "WashBlue": ["8fa9bd", 0.9, 0.0, {"grime": 0.38}],
	"WashYellow": ["dcc27c", 0.9, 0.0, {"grime": 0.38}], "TarBoard": ["2c2a28", 0.8, 0.0, {"map": "wood", "tile": 6.0, "grime": 0.35}],
	"Thatch": ["8f7a50", 1.0, 0.0, {"map": "wood", "tile": 2.2, "grime": 0.7, "normal_depth": 1.8}], "ThatchRidge": ["a58e5c", 1.0, 0.0, {"map": "wood", "tile": 2.0, "grime": 0.5}],
	"BoatBlue": ["1f4672", 0.42, 0.0, {"clearcoat": 0.25, "grime": 0.35}], "PillarRed": ["a51c16", 0.35, 0.0, {"clearcoat": 0.4, "grime": 0.2}],
	"Rope": ["9a8660", 0.95, 0.0, {"grime": 0.3}], "Net": ["46564f", 1.0, 0.0, {"grime": 0.4}], "Wicker": ["a07a45", 0.9, 0.0, {"map": "wood", "tile": 1.0, "grime": 0.4}],
	"FloatOrange": ["d0691f", 0.55, 0.0, {"grime": 0.35}], "FishSilver": ["a9b4bb", 0.22, 0.6, {}], "SeaGreen": ["2b3a33", 0.24, 0.0, {"clearcoat": 0.6, "grime": 0.5}],
	"Hedge": ["3c5426", 0.95, 0.0, {"grime": 0.3}], "FlowerPink": ["c9738f", 0.9, 0.0, {}], "FlowerYellow": ["e2b93b", 0.9, 0.0, {}], "FruitOrange": ["d9832b", 0.7, 0.0, {}],
	"PaperCream": ["ddd2b4", 0.9, 0.0, {"grime": 0.3}], "GullGrey": ["a3abb2", 0.9, 0.0, {}], "BirchBark": ["cfcac0", 0.9, 0.0, {"grime": 0.75}],
	"Bark": ["6d5a49", 0.95, 0.0, {"map": "wood", "tile": 3.0}],
	"Candle": ["f2a545", 0.9, 0.0, {"glow": Color("ff9a3c"), "night": 1.5}],
	"Interior": ["14110e", 0.9, 0.0, {"glow": Color("ffb765"), "night": 1.6}],
	"Lamp": ["f3e6c4", 0.3, 0.0, {"glow": Color("ffc67d"), "night": 7.0}],
	"LampSoft": ["4b5158", 0.15, 0.0, {"glow": Color("ffb45e"), "night": 1.5}],
	"LampRed": ["6e0f0a", 0.2, 0.0, {"glow": Color("ff2a12"), "night": 5.0}],
}

# These carry their own darkness, painted in when the layout was built.
const BAKED := ["Bore"]

# Never out in the weather: the cab, the insides of carriages, people, the table, and bright metal.
const DRY := ["Seat", "Leather", "Skin", "Interior", "Bore", "Varnish", "RailHead", "Tyre", "Steel", "Groove", "PlateRed", "Brass", "Glass", "Lamp", "LampRed", "Fascia"]

var tunnel := Vector4.ZERO
var plain: Array = []       # materials that carry their own darkness
var cache := {}
var night := 0.0
var night_glow: Array = []  # [material, energy] pairs that light up in the evening
var noise: Texture2D = load(TEX + "noise.png")


func tex(name: String) -> Texture2D:
	return load(TEX + name + ".webp")


func get_material(name: String, colour := "") -> Material:
	var key := name + colour
	if cache.has(key):
		return cache[key]
	var m: Material
	if name == "ShedGlass":
		m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0.62, 0.70, 0.72, 0.13)
		m.roughness = 0.12
		m.metallic_specular = 0.8
	elif name == "Glass" or name == "CanopyGlass":
		m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.10, 0.12, 0.12, 0.28) if name == "Glass" else Color(0.45, 0.5, 0.48, 0.42)
		m.roughness = 0.04 if name == "Glass" else 0.3
		m.metallic_specular = 0.9
	elif name in ["Leaves", "Conifer", "Grass"]:
		m = ShaderMaterial.new()
		m.shader = FOLIAGE
		m.set_shader_parameter("noise_map", noise)
		if name != "Grass":
			m.set_shader_parameter("tint", Vector3(0.115, 0.165, 0.042) if name == "Leaves" else Vector3(0.045, 0.085, 0.040))
			m.set_shader_parameter("gradient_height", 9.0)
			m.set_shader_parameter("evergreen", 1.0 if name == "Conifer" else 0.0)
			m.set_shader_parameter("root_shade", 0.55)
			m.set_shader_parameter("up_bias", 0.35)
	else:
		if not TABLE.has(name):
			push_warning("No surface called " + name)
		m = _surface(name, TABLE.get(name, ["ff00ff", 0.5, 0.0, {}]), colour)
	cache[key] = m
	return m


func _surface(name: String, row: Array, colour: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("tint", Color(colour if colour != "" else row[0]))
	m.set_shader_parameter("roughness", row[1])
	m.set_shader_parameter("metallic", row[2])
	m.set_shader_parameter("noise_map", noise)
	if _dry(name):
		m.set_shader_parameter("outdoors", 0.0)
	if not name in BAKED:
		m.set_shader_parameter("tunnel", tunnel)
	else:
		plain.append(m)
	for k in row[3]:
		var v = row[3][k]
		if k == "map":
			m.set_shader_parameter("textured", true)
			m.set_shader_parameter("albedo_map", tex(v + "_albedo"))
			m.set_shader_parameter("normal_map", tex(v + "_normal"))
			m.set_shader_parameter("orm_map", tex(v + "_orm"))
		elif k == "tile":
			m.set_shader_parameter("uv_scale", 1.0 / v)
		elif k == "night":
			night_glow.append([m, v])
		else:
			m.set_shader_parameter(k, v)
	return m


# Models are exported with all their plain surfaces folded into one, "Mix", so that each is drawn in one go.
# Every corner carries the number of its surface, and the shader looks that up in a table made from TABLE.
var slots: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/slots.json"))
var slot_map: ImageTexture
var mixes := {}             # livery -> material
var folk: Array = []        # people just dressed, for gait.gd to take on


func mix(liveries := {}, walks := false) -> Material:
	var key := str(liveries) + ("walks" if walks else "")
	if mixes.has(key):
		return mixes[key]
	if slot_map == null:
		slot_map = _table()
	var m := ShaderMaterial.new()
	m.shader = FOLK if walks else MIXED
	m.set_shader_parameter("slots", slot_map)
	m.set_shader_parameter("noise_map", noise)
	m.set_shader_parameter("tunnel", tunnel)
	m.set_shader_parameter("night", night)
	for k in ["albedo", "normal", "orm"]:
		m.set_shader_parameter(k + "_maps", load(TEX + "layers_%s.webp" % k))
	var rows := [-1, -1]
	var i := 0
	for name in liveries:
		assert(i < 2)
		rows[i] = slots.find(name)
		m.set_shader_parameter(["paint_a", "paint_b"][i], Color(liveries[name]))
		i += 1
	m.set_shader_parameter("livery", Vector2i(rows[0], rows[1]))
	mixes[key] = m
	return m


func _table() -> ImageTexture:
	var img := Image.create(5, slots.size(), false, Image.FORMAT_RGBAF)
	for y in slots.size():
		if not TABLE.has(slots[y]):
			push_warning("No surface called " + slots[y])
		var row: Array = TABLE.get(slots[y], ["ff00ff", 0.5, 0.0, {}])
		var x: Dictionary = row[3]
		# the browser's renderer hands colours to a shader as they are; the other kind makes them linear first
		var c := Color(row[0])
		var g: Color = x.get("glow", Color.BLACK)
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			c = c.srgb_to_linear()
			g = g.srgb_to_linear()
		img.set_pixel(0, y, Color(c.r, c.g, c.b, row[1]))
		img.set_pixel(1, y, Color(row[2], x.get("specular", 0.5), x.get("clearcoat", 0.0), x.get("grime", 0.25)))
		img.set_pixel(2, y, Color(x.get("dust", 0.0), x.get("dust_top", 2.0), x.get("rust", 0.0), x.get("scratches", 0.0)))
		img.set_pixel(3, y, Color(g.r, g.g, g.b, x.get("night", 0.0)))
		img.set_pixel(4, y, Color(LAYERS.find(x.get("map", "")), 1.0 / x.get("tile", 1.0), x.get("normal_depth", 1.0), 0.0 if _dry(slots[y]) else 1.0))
	return ImageTexture.create_from_image(img)


static func _dry(name: String) -> bool:
	return name in DRY or name.begins_with("Cab") or name.begins_with("Cast") or name.begins_with("Coat")


## Replace the plain imported materials below `root`; `liveries` maps a name to a colour.
func dress(root: Node, liveries := {}) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			if src and src.resource_name == "":      # painted already, with a mesh that is shared
				continue
			var name: String = src.resource_name if src else "Black"
			mi.set_surface_override_material(i, mix(liveries, name == "Folk") if name in ["Mix", "Folk"] else get_material(name, liveries.get(name, "")))
			if name == "Folk":
				folk.append(mi)
			if name in ["Glass", "CanopyGlass", "ShedGlass"] and mi.mesh.get_surface_count() == 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func dress_mesh(mesh: Mesh) -> Mesh:
	for i in mesh.get_surface_count():
		var name := mesh.surface_get_material(i).resource_name
		if name == "":                # it has been dressed already, for somebody else
			continue
		mesh.surface_set_material(i, mix({}, name == "Folk") if name in ["Mix", "Folk"] else get_material(name))
	return mesh


func set_tunnel(t: Vector4) -> void:
	tunnel = t
	for m in mixes.values():
		m.set_shader_parameter("tunnel", t)
	for m in cache.values():
		if m is ShaderMaterial and m.shader == SURFACE and not m in plain:
			m.set_shader_parameter("tunnel", t)


func set_night(k: float) -> void:
	night = k
	for m in mixes.values():
		m.set_shader_parameter("night", k)
	for pair in night_glow:
		pair[0].set_shader_parameter("glow_energy", pair[1] * k)
