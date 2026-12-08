# Agilancer (game)

A third-person action RPG combat demo in Godot 4.7. The hero is a heavy plate Lancer with a tower shield on his left arm and a 2.9 m lance in his right hand.

## Run

Open this folder in Godot 4.7 (Forward+) and press Play. The main scene is `scenes/game.tscn`. Add `-- --all` to start with every skill unlocked.

## Play in a browser

The game is published at https://agilancer.github.io/agilancers/play/ and plays on a phone (turn it sideways) or a desktop browser.

The first load downloads about 70 MB and then builds the world and compiles its shaders, so give it a minute. Desktop browsers on Windows compile shaders slowly; expect a longer wait there.

`tools/web_build.py` makes that build. It stages a slimmed copy of the project (only the textures, gear and music the game uses, textures downsized and stored as WebP) and exports it single-threaded for the browser renderer:

```
python tools/web_build.py <godot console exe> <out dir>
```

The browser build uses the cheaper phone world and Godot's default font, since browsers have no system serif to borrow.

## The run

A run is ten waves of kobolds in the glade. Each wave must be cleared before the next comes.

- **Waves.** Two raiders to start. Slingers join from wave 3, a chieftain leads wave 5, and the war-chief comes at wave 10; at half health he calls four more kobolds. Each wave past the first adds 10% to the kobolds' health and 6% to their damage. The fight is fenced to the lit meadow, 24 m from its centre.
- **Rewards.** Clearing a wave restores a third of his health and all his mana, offers three skills of which you learn one, and grants three glyph points. A run starts with eight of the thirty skills. If the bar is full, the Skill Book opens so you can choose the slot the new skill replaces.
- **Telegraphs.** Every blow is announced by a glint and a ring of steel 0.3 s before it lands, which is the perfect-block window. No more than three kobolds wind up at once. An arc at the edge of the view marks an attacker you can't see.
- **The red ring.** A chieftain's ground slam can't be blocked; get out of the ring. Only a stun stops a chieftain's blow once it has begun.
- **The shield arm.** Each block costs stamina (20, or 45 for a chieftain's blow) and it returns at 35 per second with the shield lowered. A perfect block costs nothing. Blocking with too little left breaks the guard.
- **Resistance.** A kobold knocked down, stunned or launched twice within six seconds shrugs off the third for four seconds.
- **The end.** Victory or death shows the run's time and stats, and the best run is saved.

`tools/run_test.gd` has a bot play a whole run and checks these rules:

```
godot --path . --script res://tools/run_test.gd -- --out=<dir>
```

## Phones and tablets

The game plays by touch. It switches to the touch layout at the first touch (and back at the first key), and starts in it on Android and iOS.

- **Left thumb.** A stick appears where the thumb lands. Push it part way to walk, to the rim to run.
- **Right thumb.** Drag anywhere that isn't a button to turn the camera. The big button is the lance; the shield button beside it is held to block; the evade sits between them. Six more skills sit on an arc within a thumb's reach, with a pager at its foot for the rest of the bar; the pager lights when a skill on the other page is ready. Every button carries its skill's name. Dragging off a held button also turns the camera.
- **Chains.** When a skill offers a chain, a gold button appears straight above the lance; tap it before its rim burns down.
- **Aim assist.** He turns to the foe he is nearly facing and the blow goes at it. The camera stays put unless that foe is more than 35° off to one side, and then eases at most 25° toward it. Ground-aimed skills land on that foe.
- **Book and menu.** Two buttons at the top left. In the skill book, drag skills onto the bar; drag one back up to clear its slot. Android's back button closes the book or toggles the menu.

On a phone the whole interface is drawn up to 1.35x larger, and the phone tier of the world is used (below).

### The phone and browser tier

A phone, a tablet and any browser get a cheaper picture (`Game.lite`; `--lite` on a desktop): about 0.9 million triangles and 420 things drawn a frame in the glade, where the full picture has several times both.

- **Trees.** The hero never leaves the meadow, so each tree sits in a fixed ring about it. Near trunks keep a sixth of their triangles, far ones a twentieth or less (the importer's own lower-detail meshes, handed to the MultiMeshes); far crowns keep half or a quarter of their leaf cards, drawn larger. Only the near ring casts shadows, through plainer copies.
- **Grass.** About a sixth of the blades, wider, in chunks the camera can cull (on every tier: one MultiMesh for the whole field put every blade through the vertex shader every frame).
- **Shadows.** One 2048 shadow map over the fight in place of four splits over the wood.
- **Shaders.** The world's shaders are built with `LITE` defined (`World.shader`): the ground works its broad noise out per vertex and drops its detail normals, bark and leaves are colour only, stone uses one picture, the clouds stand still.
- **Interface.** Every widget redraws only when what it shows changes, and the touch buttons are drawn into a picture of their own at most twelve times a second (they were 280 things to draw every frame).
- **Frame rate.** The game watches its own frame rate and trims until it holds: the share of the screen's pixels the 3D picture is drawn at, then glow, grass density and shadows. Resolution comes back when there is room. Where it settles is remembered for the next visit.

The pause menu shows the frame rate and the picture's scale. For the full readout (frame rate, milliseconds in scripts, physics and rendering, things drawn, triangles) start with `--perf`, or add `?perf` to the browser build's address. `tools/perf_probe.gd` measures a frame natively and switches parts of the picture off to show what each costs:

```
godot --rendering-method gl_compatibility --path . --script res://tools/perf_probe.gd -- --lite --touch
```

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

All 36 of his moves are authored in Blender on the armour's own skeleton, at game scale, as whole-body clips. That covers locomotion armed and stowed, the guard and its steps, every skill's move, the hit reaction, the fall, and the draw and stow:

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

`tools/anim_review.gd` renders a contact sheet per movement state, from five views, and measures planted-foot slip (the median speed of the sole over the ground through each contact, and the furthest it slides in any one contact):

```
godot --path . --script res://tools/anim_review.gd -- --out=<dir>
```

## Third-party animation

The built library (`assets/anims/lancer_lib.res`) also carries some Mixamo clips: the extra skill motions and the fallbacks. The raw Mixamo FBX files are not in this repository. To rebuild the library from scratch, download those clips from Mixamo into `assets/anims/mixamo/` and `assets/anims/mixamo2/`. The game itself only needs the built library.
