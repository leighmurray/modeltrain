# modeltrain

A realistic HO-scale (1:87) model railway in Godot 4.8, modelled in Blender. One unit is one centimetre on the baseboard.

## Play

- **Browser:** every push to `master` publishes a build to GitHub Pages (Settings > Pages > Source: GitHub Actions).
- **Desktop:** builds are paused while a report of the Windows version relaunching itself on closing is investigated.

Take hold of the regulator, reverser and brake and swing them, or use the keys. Pull the chain to whistle.
Click a set of points, or the hand lever beside it, to change it. The white arrow shows which way it lies. The dots on the
signal-box diagram do the same.

| Key | |
| --- | --- |
| Up / Down | Regulator |
| Left / Right | Notch the reverser |
| R | Reverse direction, when stopped |
| Space | Vacuum brake |
| H | Whistle, for as long as it is held |
| X | Uncouple the engine (or click any coupling) |
| T | Re-rail after a crash |
| K | Crashes on / off |
| P | Let the crew drive, or take over |
| G, or click a turntable | Turn the nearest turntable |
| B / M | Build / train collection |
| Tab | Drive another engine |
| C / L | Camera (also the plate at the top) / daylight and evening |
| Drag, wheel, WASD | Look around, zoom, move |
| Right-click, or Delete | Put away whatever is under the pointer |
| Click a train | Drive that one |
| Click a little scene | See what happens |
| O, or Esc | Options: the world, the picture, sound, controls (every key here can be changed), the screen, and saving |
| J | Hide or show the jobs |
| U | Hide or show everything on the screen (or point at the top right corner) |

## Work

The board on the left lists what needs moving. Stop a coal wagon beside the colliery, or a van beside the goods shed, and it
loads; a railwayman with a lantern shows where, swinging it until the wagon is in place and then holding it up and still. Take it where the board says and the job is done when the last wagon is emptied. People wait at the stations: stop with
a coach at the platform and they climb in by the doors, find their seats, and get off again at the other end. The guard gets down to see them aboard, then blows his
whistle and waves his flag to the driver.

Open the regulator too far when starting and the driving wheels spin. Ease it until they grip.

The turntable in the south-west corner turns an engine round. Set the points for it, draw right on to the bridge, stop, and click
it. More can be built, and any track laid up to the edge will be joined to it.

Under **Trains** is a catalogue of engines (from a little saddle tank to a crimson express and an articulated 2-6-6-6), coaches and wagons to put on the track, and everything there can be painted and
numbered. All of it is free to use.

An engine can be left to its crew (P, or the **You drive** plate). They keep a steady pace, stop at stations, set
their own points, go round a train that is in the way, and take turns with one coming the other way. With
wagons on, they work through the jobs on the board by themselves. Touch any control to take over. The light plate also has a running clock, with dawn, dusk and night.

## The harbour

A new game starts with Elderwick, the harbour and the city: four tables, with five trains. The line climbs out of Elderwick, crosses the
river on a twelve-arched viaduct, comes down round the bay to the quay at Gull Haven, and runs up the river bank to the mill,
passing under its own viaduct. A branch leaves the long curve above the harbour for the city of Westermere, where four platforms stand
under a glass roof behind a clock tower that tells the time. Under **Build > New** there is also **Elderwick, as first built**, kept just as it was when the
project began. The harbour can be joined on to a layout you already have, with **Tables > Harbour**, and then the city with **Tables > City**.

Some things do something when they are clicked: the angler, the wedding, the lorry in trouble, the harbour crane, the boats, and
one or two that are not so obvious. All of them are in the building tray too.

Under **Options > Picture**, **Lens** softens the picture above and below like a tilt-shift photograph, and under **World**, **Movement** animates
people, animals, road traffic, boats and the little scenes fifteen pictures a second, like stop-motion, or the
wheels, rods and steam of the trains as well, or nothing. The trains themselves always glide, and light, water and weather run smoothly. **Frame rate** shows how many pictures a second the game is managing.

## Looking after the line

Trains wear the track, some places sooner than others, and worn track rocks what goes over it. In time a gang turns out with a hand
trolley to mend it, and stands back to let trains by. Under **Trains** there are also three that come made up, with a crew who know
what they are for: a ballast train, which mends whatever it passes over; a snowplough, which clears lying snow so that the rails hold
better; and a breakdown train, whose crane goes to a crash and lifts everything back on the rails.

## Signals

Trains are kept apart by signals. Each junction is given to one train at a time, and no train is let on to a single line that another
is coming along unless they can pass. Arm level is stop; arm raised is go, and the track diagram shows the same as a bar or an arrow.
Crews always obey. The ones at Elderwick are as they were; the harbour and the city have theirs, and more can be put up under
**Build > Railway**. When you drive, the road is asked for as your points are set, and points that a train has been given are locked.

## Water

Engines boil their water away as they work. The gauge glass in the cab shows how much is left, by how high it stands. Stop with the
regulator shut beside a water tower or a water crane (both are under **Build > Railway**), and the arm swings over and fills the
tank. Crews see to it themselves. If you are driving and let it run dry, the steam goes and the engine stands still: press
**Call for help**, and a rescue engine comes up, couples on, hauls you to water and goes again.

## Seasons and weather

Under **Options** the season can be spring, summer, autumn or winter, or left to turn (about six minutes each), and the weather
fine, misty, wet or stormy, or left to change (mist only comes when it is asked for). Wet or snowy rails are slippery, so start gently.

## Building

Press **Build** (or B). Click to lay track from a loose end, from the middle of existing track, or on open ground; it bends
itself, joins up and makes points where it meets other track. **Higher** and **Lower** set how high the next piece is to finish, no
steeper than 1 in 24. The land is banked up to meet it, and where it would be far above the ground it is carried on a bridge. It
can cross over other track with 7 cm to spare. Place buildings, trees and animals, shape and paint the land,
and take anything away again. Ctrl+Z undoes. Everything is saved in your browser as you go, and **New** starts again.
**Options > Game** downloads a copy of a layout to keep, and brings one back.

Track laid level through a high hill makes a tunnel, portals, lining and all, if it starts and finishes in the open. To cut
through instead, press **High hills**. **Roads** lays a lane in the same way as track: it makes its own gated crossings, can go
under a high bridge, and has traffic of its own. **Tables > Cut one deeper** lowers a table, so that deep valleys can be dug.

**Tables** joins another table on to the one you have, with fields, hills, a lake or a deep river valley on it, up to six. Track can run straight
from one to the next. A table with no track on it can be taken away again.

## Shunting and crashes

Touch another train below about 15 km/h and it couples up. Between that and about 30 km/h the buffers clash and the
vehicles rebound. Any faster and they leave the rails, as they do if an engine takes a curve above about 60 km/h or runs
hard into the buffer stops. The limits are the constants at the top of `scripts/railway.gd`, and `DERAIL_K` in `scripts/train.gd`.

## Rebuild the assets

    pip install bpy numpy scipy pillow
    python tools/textures.py        # material maps
    python tools/build_models.py    # vehicles, buildings, trees; also writes tools/models.blend
    python tools/instruments.py     # gauge faces and brass plate
    python tools/water.py           # the splash
    python tools/audio.py           # sounds, from the recordings in tools/recordings (needs ffmpeg)
    python tools/build_layout.py    # track, terrain, ballast, grass

Edit `tools/models.blend` by hand and re-export it with
`blender --background tools/models.blend --python tools/build_models.py -- export`.

## Checks

    godot --headless --path . --import
    godot --headless --path . --fixed-fps 60 -s tests/check.gd

The workshop lighting images come from the CC0 `@pmndrs/assets` package.

The rolling stock is modelled from photographs of real engines and wagons:

- Snowplough: North Eastern Railway No. 12 of 1891, in the [Science Museum Group Collection](https://collection.sciencemuseumgroup.org.uk/objects/co206033/snow-plough-north-eastern-railway).
- Tank engine: the Great Western 4500 class of 1906, Nos. 4555 and 4566, on [Wikimedia Commons](https://commons.wikimedia.org/wiki/Category:GWR_4500_Class).
- Saddle tank: Peckett & Sons 0-6-0s, [No. 2000](https://commons.wikimedia.org/wiki/File:Peckett_2000_(5588105957).jpg), [No. 1636 "Fonmon"](https://commons.wikimedia.org/wiki/File:Peckett_0-6-0ST_1636_Fonmon_at_Spa_Valley_Railway.jpg) and No. 1940 "Henbury".
- Coal wagon: the Gloucester company's 1913 photograph of Warwick Gas Light No. 6, whose board gives its measurements, and the [Charles Roberts wagon](https://commons.wikimedia.org/wiki/File:Charles_Roberts_%26_Company_(6136979127).jpg).
- Goods van: Great Western Mink A [No. 101720](https://commons.wikimedia.org/wiki/File:GWR_MInk_A_101720.jpg) at Didcot.
- Milk tank: Southern Railway [No. 4409](https://commons.wikimedia.org/wiki/File:SR_4409_6_Wheeled_Milk_Wagon_Didcot_Railway_Centre.jpg) and Great Western No. 3037.
- Brake van: Great Western Toads [No. 56400](https://commons.wikimedia.org/wiki/File:GWR_wagon_AA3_TOAD_56400.jpg) and No. 68500.
- Coach: Great Western "Toplights" [No. 2434](https://commons.wikimedia.org/wiki/File:GWR_C30_Third_2434_at_Totnes_(2023).JPG), [No. 3930](https://commons.wikimedia.org/wiki/File:GWR_C32_TK_3930_at_Kidderminster.jpg) and No. 9055, shortened by a sixth for the curves.
- Express engine: London & South Western T9 [No. 30120](https://commons.wikimedia.org/wiki/File:LSWR_T9_Class_No_30120_and_5164_(8518145783).jpg) of 1899, with its eight-wheeled tender.
- Hall class: Great Western [No. 4930](https://commons.wikimedia.org/wiki/File:GWR_4900_Class_4930_Hagley_Hall_Severn_Valley_Railway.jpg) and [No. 4953](https://commons.wikimedia.org/wiki/File:Pitchford_Hall_4953_(2620454827).jpg).
- Allegheny: Chesapeake & Ohio H-8 [No. 1601](https://commons.wikimedia.org/wiki/File:Chesapeake_%26_Ohio_H-8_Class_Steam_Locomotive_No._1601_at_Henry_Ford_Museum,_February_2018.jpg) in the Henry Ford Museum, a seventh under scale to fit the tunnels.
- Ballast hopper: British Railways "Dogfish" [No. 983290](https://commons.wikimedia.org/wiki/File:Dogfish_983290_at_Dunster.JPG) and No. 993592.
- Breakdown crane and runner: Ransomes & Rapier cranes, [81S](https://commons.wikimedia.org/wiki/File:Ransomes_%26_Rapier_steam_crane_81S.jpg), at the [Nene Valley Railway](https://commons.wikimedia.org/wiki/File:Nene_Valley_Railway_-_7190325991.jpg) and on the Severn Valley Railway.

The mountain is made up from photographs of several places in the Swiss Alps: the [spiral viaduct at Brusio](https://commons.wikimedia.org/wiki/File:Brusio_mit_Kreisviadukt_der_Rh%C3%A4tischen_Bahn.jpg),
the [Landwasser viaduct](https://commons.wikimedia.org/wiki/File:LandwasserViaduct.jpg) running straight into its cliff, the Matterhorn, and the [church and chalets at Wassen](https://commons.wikimedia.org/wiki/File:Kirche_von_Wassen.jpg),
which the Gotthard line passes three times.

Sound sources and licences are in `tools/recordings/CREDITS.md`. The steam in the drain cocks and safety valves is adapted from
a [Work With Sounds](https://commons.wikimedia.org/wiki/File:WWS_PrussianpassengersteamlocomotiveP-8.ogg) recording, CC BY 4.0, and
the sounds of the controls, tools, bells and whistle are adapted from seven more by the same project, listed there. The typeface is Cabin (SIL Open Font License).
