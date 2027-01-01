# Model Train

A cosy, realistic model railway in Godot 4.8 (GDScript), played in the browser at https://leighmurray.github.io/modeltrain/.
Pushing to `master` runs the checks and publishes the site. One unit is one centimetre on the table, at 1:87.

# Design rules

- No floating text in the world. Lettering belongs on physical things (signs, number plates, the controls and panels).
- The player is colour-blind. Never tell things apart by colour alone: use shape, movement, position or words as well, and avoid
  red/amber/green pairs. Pale yellow against deep blue is the usual choice.
- No money: no prices, pay, fares or balance. Everything is free to use, and jobs are done for their own sake.
- Realistic, not toy-like or amateur. Controls look like those of a real engine; sounds are lifelike, and recorded where possible.
- Cosy and uncluttered. Things used now and then go in Options. Crews find their own work and drive well.

# Do not build a desktop version

An early Windows build reopened itself without end when closed and crashed the player's computer. The cause was never found.
Do not export or run a Windows app until it is understood. In testing, run Godot `--headless` where possible, and ask first
before opening a game window on the player's own computer.

# Where things are

- `scripts/main.gd` ties everything together: light, layout, saving, camera, buttons, options.
- Land and tables: `terrain.gd`, `boards.gd`. Track: `track.gd` (plan), `trackwork.gd` (rails, levers), `turntables.gd`.
- Trains: `vehicle.gd` (every kind, and wheel slip), `train.gd`, `railway.gd` (coupling, crashes), `crew.gd` (crews: planning, passing, jobs).
- People and life: `jobs.gd`, `passengers.gd`, `guards.gd`, `life.gd`, `weather.gd`.
- Screen: `console.gd` (cabs and track diagram), `diagram.gd`, `builder.gd`, `shop.gd`. Sound: `sounds.gd`. Smoke: `plume.gd`.
- `tools/` makes the assets: models with Blender as a Python module, sounds from `tools/recordings`, dials and textures.
  See the README for how to run them. Credit every recording in `tools/recordings/CREDITS.md`.
- `scripts/warmup.gd` draws one of everything behind the loading screen. Add new kinds of thing there, or the game will stall
  when they first appear.

# Checks

Run all three parts before pushing. They can run side by side; `crews` has some luck in it, so run it more than once after
changing how crews behave.

    MODELTRAIN_TEST=1 godot --headless --path . --fixed-fps 60 -s tests/check.gd -- first    (then second, then crews)

Look at pictures of anything visual before calling it done, in the browser renderer (`--rendering-method gl_compatibility`).

# Ideas not yet done

Little scenes to set off by clicking, hidden jokes, a fire engine for crashes, a shunting puzzle, a harbour, viaducts and
bridges (track is all on one level so far), a quarry.
