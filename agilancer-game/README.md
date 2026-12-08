# Agilancer (game)

A third-person action RPG combat demo in Godot 4.7. The hero is a heavy plate Lancer with a tower shield on his left arm and a 2.9 m lance in his right hand.

## Run

Open this folder in Godot 4.7 (Forward+) and press Play. The main scene is `scenes/game.tscn`.

## Phones and tablets

The game plays by touch. It switches to the touch layout at the first touch (and back at the first key), and starts in it on Android and iOS.

- **Left thumb.** A stick appears where the thumb lands. Push it part way to walk, to the rim to run.
- **Right thumb.** Drag anywhere that isn't a button to turn the camera. The big button is the lance; the shield button beside it is held to block. The rest of the bar sits in two arcs round them and a column up the edge. Dragging off a held button also turns the camera.
- **Chains.** When a skill offers a chain, a gold button appears at the bottom; tap it before its rim burns down.
- **Aim assist.** A blow goes at the foe he is nearly facing, and the camera turns with it. Ground-aimed skills land on that foe.
- **Book and menu.** Two buttons at the top left. In the skill book, drag skills onto the bar; drag one back up to clear its slot. Android's back button closes the book or toggles the menu.

On a phone the whole interface is drawn up to 1.35x larger, the world is cheaper (a third of the grass blades, two shadow splits, the 3D picture at 75% scale), and the Mobile renderer is used.

To try it on a desktop, where the mouse stands in for a finger:

```
godot --path . -- --touch --ui-scale=1.35
```

Add `--rendering-method mobile` before `--path` and `--lite` after `--` to see the phone's renderer and quality. `tools/touch_test.gd` works every control with synthetic fingers and checks the result:

```
godot --path . --script res://tools/touch_test.gd -- --touch --out=<dir>
```

`export_presets.cfg` holds an Android preset (arm64, landscape). It needs the Android SDK and a keystore set in the editor. It has not been built or run on a device yet.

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
