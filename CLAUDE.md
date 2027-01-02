# Model Train

A cosy, realistic model railway in Godot 4.8 (GDScript), played in the browser at https://leighmurray.github.io/modeltrain/.
Pushing to `master` runs the checks and publishes the site. One unit is one centimetre on the table, at 1:87.

# Keep the beginning

"Elderwick, as first built" stays exactly as it was: the player wants to remember where the project began. The `harbour` check
adds it up and fails if anything has changed it. New things go in the harbour layout or the building tray. The trains on it may be
remodelled, as everywhere else: the old models are in the git history.

# Design rules

- No floating text in the world. Lettering belongs on physical things (signs, number plates, the controls and panels).
- The player is colour-blind. Never tell things apart by colour alone: use shape, movement, position or words as well, and avoid
  red/amber/green pairs. Pale yellow against deep blue is the usual choice.
- No money: no prices, pay, fares or balance. Everything is free to use, and jobs are done for their own sake.
- Look up photos of the real thing before modelling anything, work from them, and show the player which ones they were.
- Realistic, not toy-like or amateur. Controls look like those of a real engine; sounds are lifelike, and recorded where possible.
- Cosy and uncluttered. Things used now and then go in Options. Crews find their own work and drive well.

# Do not build a desktop version

An early Windows build reopened itself without end when closed and crashed the player's computer. The cause was never found.
Do not export or run a Windows app until it is understood. In testing, run Godot `--headless` where possible, and ask first
before opening a game window on the player's own computer.

# Where things are

- `scripts/main.gd` ties everything together: light, layout, saving, camera, buttons, options.
- Land and tables: `terrain.gd`, `boards.gd` (rail, cut edge, legs). The land may have any outline: `out` in `terrain.gd` marks the squares that are not there, and "tables" are only
  the pieces the grid grows by. `outline.gd` sweeps land on and cuts it away ("Add land", "Cut away"); ready-made places keep theirs. Ask `on_board`, never whether a table is there.
  `brushes.gd` is what is swept over it in one go: rivers, lakes, sea, dry land, woods. Painted water has its own level at every point (`pool` in `terrain.gd`, drawn by
  `_stream` in `boards.gd`), and painted ground its kind (`kind`); neither exists until something is painted. Ask `water_at` and `sea_at` (the tide), never a table. Track: `track.gd` (plan), `trackwork.gd` (rails, levers), `turntables.gd`.
- Trains: `vehicle.gd` (every kind, and wheel slip), `train.gd`, `railway.gd` (coupling, crashes), `crew.gd` (crews: choosing work, driving), `dispatch.gd` (who goes where, and when).
- Height: track edges have `up` (height of each point) and `span` (on a bridge). `bridges.gd` builds viaducts, trestles and girders.
- `tunnels.gd` (span 2 in an edge; the land over them is `roof`, `crown` and `cut` in `terrain.gd`), `roads.gd` (lanes, kept in
  `scenery.road` and `scenery.roads`). The first tunnel, at Elderwick, is older and separate: `_first_depth` in `main.gd`.
- Speed: models are exported with their plain surfaces folded into one, "Mix"; `assets/models/slots.json` numbers them and is only
  ever added to, so export every model together. Trees, ballast and fences are drawn in patches, with lighter copies (`_far`) for
  the distance and for shadows. Measure before and after adding anything there is a lot of.
- The harbour tables, town and trains: `harbour.gd`. The city and its terminus: `city.gd`; platforms that share a name are one station
  (`head` in `jobs.gd`). Little clickable scenes: `stories.gd`.
- The mountain: `mountain.gd` (its line, land, village); `alpine.gd` moves the waterfall, cable cars and avalanches. A table marked "alpine" in
  `land.deep` gets dark rock and lasting snow.
- The tidal coast: `coast.gd` (land, line, island); `tide.gd` moves the sea (`land.sea` is where it is now, `land.water` high water) and shuts the
  line while the bank is covered. Crews see it as `SEA` in `crew.gd`.
- The airfield and the works depot: `airfield.gd` (`_fly_in` is the showground); the aeroplanes' routes and flying: `flying.gd`. Maintenance trains wait there on call
  (`duty`, `home` and `called` in `vehicle.gd`; `_standing_by` in `crew.gd`).
- The quarry: `quarry.gd` (land, line, buildings; `near_rails` keeps things off its rails), `quarrymen.gd` (shovel, tipping, ramp, masons, blasting),
  `narrow.gd` (any little railway that runs by itself: a loop, stops, and what is done at each). "quarry" in `land.deep` gives the blue-grey granite.
- The container dock, which is of today (the player said it need not be of the 1960s): `docks.gd` (land, loop of line, `APRON`, the depot in the city), `dockers.gd`
  (the cranes, tractors and reach stacker; every box is in a stack, on a trailer, on a crane or in `v.load.look`). Models in `tools/docks.py`. `jobs.gd` asks
  `serve` instead of `loading.gd` when the cargo is "boxes". Its train has the duty "boxes": it lives under the yard crane and goes out when there are boxes to take.
- Downtown (New York in the 1950s, east of the city): `downtown.gd` (land, the main line into Mercer Street, `_join_streets` with the city's, blocks, what stands where; `level` is the height of the paving, which is laid over lower ground, and
  `green` the parks), `metro.gd` (streets, the cutting with the subway in it, the elevated loop, streetcars, cars, people). Each line is a ring of its own (`Line`, from
  `narrow.gd`) and knows nothing of the crews. Models in `tools/metro.py` (trains, iron, tiles) and `tools/downtown.py` (buildings, street things). Only a few lamps
  there: the browser draws so many lights at once (`max_renderable_lights` in `project.godot`) and drops the rest. The player drives any of its trains with `motor.gd`
  (`driving`, `take`, `hand_back` in `metro.gd`). `move` brings it here in layouts saved when it stood south of the city. Nothing tall may stand in front of the station.
  A new place must run on from its neighbours (roads that meet, the same worn colours, small houses before tall ones), or it looks bolted on.
- The forest: `forest.gd` (land, line, mill, camp, the trees; "forest" in `land.deep` gives the dark mossy banks), `loggers.gd` (the geared engine, the
  spar and its cables, the pond, the slide, the saw). Its railway is `narrow.gd` too, which can climb, swing its trucks and stand on trestles.
- Blueprints: a place that can be set down anywhere, any way round and more than once (Tables > Gardens; the gardens are the first). It is measured where it
  first stood, and a frame turns that into where a copy is (`frames`, `set_down`, `best_join` in `fair.gd`); `sites` in `terrain.gd` lists the copies, and
  `claimed` says whose ground is whose. Never use its fixed coordinates without the frame. There is no picking up again: the player wanted it kept simple.
  Holding one over the railway is `_show_place` in `builder.gd`; undoing puts the whole layout back (`snapshot` in `main.gd`).
- The pleasure gardens: `fair.gd` (land, lake, line, `paths`, what stands where), `fairground.gd` (the rides, theatre, boats and stalls: it extends `stories.gd`, and is what
  `main.gd` uses as `Stories`), `fairfolk.gd` (the crowd, drawn in five goes, who walk by `paths`). Models in `tools/fair.py`; horses, cars and chairs are one mesh
  each, drawn many at once. The switchback's rails go through the same points in `tools/fair.py` (`COASTER`) and `fairground.gd` (`SWITCHBACK`). The switchback, fountain, gong, trumpet, rowing and applause are
  recordings, cut by `tools/gardens.py` to fit what is seen; the tunes are our own, in `tools/clatter.py`; the bandmaster's beat must match its `BAR`. A trace of gravel in the land's mask (30) is a mown lawn: see `grass.gdshader`.
- Where trains go: `_wants` in `crew.gd` lists what a train might do, the most pressing first (`_calls` puts first the station longest without a train). `_ways`
  is only for what a crew can see ahead (`_met`). Measure with the whole of `_props` running.
- Dead ends: a path may only end at buffers if there is something to do there, or nobody else rests there. The turntable road is closed to paths.
- Clouds: `clouds.gd` (shells of fibre over the lumps in `cloud0` to `cloud2`); every out-of-doors shader reads their shadows from
  `shaders/clouds.gdshaderinc`.
- The room the tables stand in (attic, shed, spare room; `room` in `settings.gd`): `room.gd`, `shaders/room.gdshader`, `shaders/window.gdshader`. It is
  built to fit the tables, its walls go while the camera is behind them, and its light is reckoned in the shader. Its furniture is `room_*` in `tools/`.
- What people look like: `tools/people.py` (everybody is made from it): cast figures in clean, shiny paint, after the porters sold for toy railways in the 1930s. The
  player asked for that look, and for no chips or dirt. How they walk: `gait.gd` sees how far each has moved and tells `shaders/folk.gdshader` (WALKS in
  `surface.gdshaderinc`), which swings the limbs marked by `hang`; never make anybody hop or sway by hand. `ONLY="figure.|arm"` builds just those models, to look at.
- People and life: `jobs.gd`, `passengers.gd`, `guards.gd`, `life.gd`, `weather.gd`.
- Props (people, traffic, boats, scenes) run through `_props` in `main.gd`, 15 times a second in stop-motion. The browser renderer
  has no depth of field, so `shaders/tiltshift.gdshader` does the lens.
- `darkroom.gd` lets you place the camera from the browser console in a debug build, for taking pictures.
- The dispatcher: `dispatch.gd`, from the published work on train and robot routing (prioritised planning over free time, and keeping the planned order).
  Three rules, and every change must keep them: a path is only given if it can be run to the end together with all those given before (`_project`); each piece of
  track keeps an order, and a train goes in when those before it have left (`order`, `authority`), so being late only makes others wait; and every path ends where
  the train is out of the way (`_haven`). Crews ask with `give`, `better` and `make_way`, and never choose a way themselves. Trains not in the hands of a crew
  are `walls` if they stand and `foreign` if they move.
- Signals: `signals.gd` works out the blocks and junctions from the plan and puts up the posts, which only show what the dispatcher has decided (`cleared`).
- Water, filling up and rescues: `water.gd` (`supply` in `main.gd`); `filler` in `vehicle.gd` is where each tank has its lid;
  `_hint` tells whoever is driving why nothing is running.
- Diesels: oil from `fuelling.gd` (`fuel` in `water.gd`; `water` in an engine is how full it is of either), and a desk of their own in `console.gd`
  (`desk_controls`; `_sit` changes places). Where there is no pump on the layout they never run out.
- Filling and emptying wagons: `loading.gd` (chutes, barrows and shovels, sack trucks, planks on shoulders, the milk hose); `jobs.gd` says when. What is
  seen in a wagon is its parts called `Load*`: one heap, or `Load0`, `Load1`... which go in one at a time (`show_load` in `main.gd`).
- Diesels: `diesel`, `gears`, `horn` and `voice` in `vehicle.gd` (`_turn_over` is the engine and gearbox), `Motor` in `sounds.gd`, `_motor` in
  `plume.gd`; `tools/diesel.py` makes the sounds; the railcar's two-tone horn is a recording (`horn_two`, held from `HOLD`, then `horn_tail`). Anything about fires, boilers or water must leave them out (`is_diesel`).
- The ready-made railway has two passenger trains at work and two goods, and the part-time box train at the dock: the player found more passenger trains than that too many.
- Rough rails and the grinding train (duty "grind", its stones, sparks, water and night shift): `grinding.gd`; its siding is in `airfield.gd`.
- Wear, the gang, the plough and the crane: `upkeep.gd`. Trains that come made up: `SETS` in `vehicle.gd`.
- What a train is doing, in words: `orders` in `crew.gd`, shown beside the pointer when it is on a train, and on the right-click card.
- Making up a train: `shop.gd`. Wagons go on behind the train being made up (`target`, `add` in `railway.gd`), which stands on the quietest siding there is
  (`find_siding`), never just anywhere. `_fouls` says whether trains are in each other's way.
- Putting things away: `tidy.gd` (right-click or Delete, and "Bring back").
- Options: `settings.gd`. What belongs to the computer (picture, sound, keys) is in `user://settings.cfg`, not in the layout. Sounds go to
  one of three buses: Trains, World or Hands.
- The building catalogue: `catalogue.gd` (`DRAWERS`, which a thing may be in more than one of; `WORDS` to search by; favourites and last used, kept in
  `user://catalogue.cfg`). Everything in `Scenery.KINDS` with a `group` must be in a drawer. `run` in a kind: pieces that long, laid in a row by dragging.
- The village, farm and garden things that came with the catalogue: models in `tools/places.py` (buildings, road vehicles, railway oddments) and `tools/things.py`
  (walls, animals, people, gardens), built by `build_models.py` with the rest; what they do when clicked is at the end of `stories.gd`. `bare` in a kind is how
  much of the grass wears away round it when it is put down (`wear` in `terrain.gd`).
- Clicking a building must show something being done, with a sound of its own (`tools/clatter.py`): never just a puff of smoke, nor a train's whistle.
- Screen: `console.gd` (cabs and track diagram), `diagram.gd`, `builder.gd`, `shop.gd`. Sound: `sounds.gd`. Smoke: `plume.gd`.
- `tools/` makes the assets: models with Blender as a Python module, sounds from `tools/recordings`, dials and textures.
  See the README for how to run them. Credit every recording in `tools/recordings/CREDITS.md`.
- `scripts/warmup.gd` draws one of everything behind the loading screen. Add new kinds of thing there, or the game will stall
  when they first appear.

# Checks

GitHub runs all but three of the twenty-five parts on every push, and only publishes if they pass. The player asked that traffic and waiting (crews, traffic,
junctions) should not hold up publishing: run those here when the crews or signals are changed. So before pushing, run once just the parts that cover what was
changed, side by side, then push, see how GitHub gets on, and mend at once anything it finds.

    MODELTRAIN_TEST=1 godot --headless --path . --fixed-fps 60 -s tests/check.gd -- first    (then second, third, crews, harbour, tools, outline, brushes, blueprint, city, mountain, airfield, coast, works, water, signals, traffic, junctions, callout, busy, quarry, forest, fair, dock, downtown)

Look at pictures of anything visual before calling it done, in the browser renderer (`--rendering-method gl_compatibility`).

# Ideas not yet done

A shunting puzzle.
