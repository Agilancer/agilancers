# Agilancer (game)

A third-person action RPG combat demo in Godot 4.7. The hero is a heavy plate Lancer with a tower shield on his left arm and a 2.9 m lance in his right hand.

## Run

Open this folder in Godot 4.7 (Forward+) and press Play. The main scene is `scenes/game.tscn`.

## The Lancer's animation

His moves are authored in Blender on the armour's own skeleton, at game scale, as whole-body clips:

- **Source.** `tools/blender/lancer_anims.py` holds the rig, the IK, the clearance solver and the bake. `tools/blender/lancer_moves.py` holds every move.
- **Clearance.** The lance and the board are checked on every frame and never pass through the plate. The lance keeps at least 6 cm of air from the board.
- **Feet.** The foot roll pivots on the sabaton's real toe joint and heel, so planted feet stay still.
- **Gear stowed.** His own idle, walk and run keep the arms swinging out past the tassets.
- **Cloth.** The tabard and skirts are hung at runtime by `scripts/cloth_drape.gd`. Leg capsules keep the cloth outside the legs, a lead thigh carries the tabard over its top, and a floor plane stops the hem from passing through the ground.

### Bake

Each worker bakes the named clips with every frame cleared. Several workers can run side by side:

```
blender -b --factory-startup --python tools/blender/bake_worker.py -- l_walk_loop,l_run_loop <out.blend>
```

Then merge the worker files (later files win) into `tools/blender/anims_lib.blend`:

```
blender -b --factory-startup --python tools/blender/bake_worker.py -- --merge <a.blend,b.blend,...>
```

Export the library to the game's GLB:

```
blender -b --factory-startup --python tools/blender/export_glb.py -- <abs path>/tools/blender/anims_lib.blend <abs path>/assets/anims/custom/lancer_moves.glb anim
```

Finally reimport in Godot (`godot --headless --path . --import`) and rebuild the library:

```
godot --headless --path . --script res://tools/build_library.gd
```

### Review

`tools/anim_review.gd` renders a contact sheet per movement state, from five views, and measures planted-foot slip:

```
godot --path . --script res://tools/anim_review.gd -- --out=<dir>
```

## Third-party animation

The built library (`assets/anims/lancer_lib.res`) also carries some Mixamo clips: the extra skill motions and the fallbacks. The raw Mixamo FBX files are not in this repository. To rebuild the library from scratch, download those clips from Mixamo into `assets/anims/mixamo/` and `assets/anims/mixamo2/`. The game itself only needs the built library.
