# modeltrain

A realistic HO-scale (1:87) model railway in Godot 4.7, modelled in Blender. One unit is one centimetre on the baseboard.

## Play

- **Browser:** every push to `master` publishes a build to GitHub Pages (Settings > Pages > Source: GitHub Actions).
- **Desktop:** download `modeltrain-windows` or `modeltrain-linux` from the latest run under Actions. This is the full-quality version, with global illumination, screen-space reflections and depth of field. Browsers can't run Godot's high-end renderer.

| Key | |
| --- | --- |
| Up / Down | Regulator |
| Space | Brake |
| R | Forward / reverse, when stopped |
| C | Camera: orbit, follow, lineside, footplate |
| L | Day / evening |
| H | Whistle |
| Tab | Other train |
| Drag, wheel, WASD | Look around, zoom, move |
| U | Hide the controls |

Click the yellow dots on the diagram to change the points.

## Rebuild the assets

    pip install bpy numpy scipy pillow
    python tools/textures.py        # material maps
    python tools/build_models.py    # vehicles, buildings, trees; also writes tools/models.blend
    python tools/build_layout.py    # track, terrain, ballast, grass

Edit `tools/models.blend` by hand and re-export it with
`blender --background tools/models.blend --python tools/build_models.py -- export`.

## Checks

    godot --headless --path . --import
    godot --headless --path . --fixed-fps 60 -s tests/check.gd

The workshop lighting images come from the CC0 `@pmndrs/assets` package.
