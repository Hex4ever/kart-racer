# Turbo Trails

An arcade kart racer for Godot 4, in the spirit of Mario Kart. You race 5 CPU drivers for 3 laps around a valley track built on a Terrain3D landscape, with drift boosts, item boxes and dash panels.

## Setup

1. Install Godot 4.5 or newer (standard build, not .NET). On a Mac: `brew install --cask godot`, or download it from godotengine.org.
2. Open Godot, click **Import**, and pick `project.godot` in this folder.
3. Install Terrain3D: open the **AssetLib** tab, search `Terrain3D`, pick the TokisanGames entry for your Godot version, and install only the `addons` folder.
4. Go to **Project > Project Settings > Plugins** and enable Terrain3D. Restart the editor when it asks.
5. Press **F5** to play.

The game still runs without Terrain3D. It falls back to a plain mesh terrain so you can test driving straight away. The Output panel shows which terrain loaded.

On macOS, if Gatekeeper blocks the Terrain3D library, run this from the project folder:

```
xattr -dr com.apple.quarantine addons/terrain_3d/bin
```

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Accelerate | W / Up | A or right trigger |
| Brake / reverse | S / Down | B or left trigger |
| Steer | A D / Left Right | Left stick or d-pad |
| Hop and drift | Space or Shift (hold while steering) | RB |
| Use item | E or Ctrl | LB or X |
| Respawn on track | R | Y |
| Restart race | Enter | Start |

## How it plays

- **Drifting:** hold drift while turning above about 40 km/h. The sparks change from blue to orange to purple as the drift charges, and steering into the turn charges it faster. Let go for a mini-turbo: blue 0.6 s, orange 1.0 s, purple 1.5 s.
- **Off-road:** grass and dirt cap your speed at around 58 km/h unless you're boosting.
- **Item boxes:** four rows around the lap. When you hit one, the item slot spins for about a second before it lands on an item. Your race position decides the odds: the leader mostly gets defensive items, and the back of the pack gets the big catch-up ones.

| Item | What it does |
|---|---|
| Boost | Short burst of speed |
| Boost x3 | Three boosts, one per press |
| Banana | Dropped behind you. Spins out whoever hits it |
| Banana x3 | Three bananas, one per press |
| Shell | Fired forward, homes in on the nearest kart ahead |
| Bomb | Thrown ahead in an arc. Explodes on contact or after 3 seconds and spins out everyone nearby, you included |
| Shield | Bubble that blocks one hit, lasts 10 seconds |
| Star | 7 seconds of invincibility and extra speed, grass doesn't slow you, and you knock over any kart you touch |
| Rocket | Drives for you at high speed for 4 seconds, invincible and knocking karts aside |
| Lightning | Zaps every other racer: they spin out and shrink for a few seconds (slower). Shields don't block it, Star and Rocket do |

To test one item, set `debug_force_item` on the `Main` node and every box will give that item. Set it back to NONE when you're done.
- **Dash panels:** orange chevrons on the road give a free boost.

## Karts

There are three Blender karts in `assets/karts/`. Each racer gets a body colour tint on the "Paint" material.

| Kart | Feel |
|---|---|
| Classic | Balanced all-rounder |
| Speedster | Higher top speed and sharper steering, slower off the line, worse on grass |
| Bruiser | Heavy, so it shoves the others around. Slower to accelerate, best on grass |

Before each race a select screen shows a rotating preview with stat bars. A/D or Left/Right changes the kart, W/S or Up/Down changes the paint, and Enter, Space or gamepad A starts the race. You can also click with the mouse. Your last pick is remembered when you restart. To skip the screen while testing, untick `show_kart_select` on the `Main` node and set `player_kart` and `player_color` there. The CPU drivers rotate through all three karts and never use your paint color.

The Blender source is `assets/source/karts.blend`. It has a `.gdignore` so Godot doesn't import it. If you edit a kart, keep the wheel empties named `..._WheelFL`, `..._WheelFR`, `..._WheelRL` and `..._WheelRR` and keep the body material called `Paint`. Then re-export it as GLB with +Y up over the old file. The game finds the wheels by those names to spin and steer them.

## Project layout

```
scenes/main.tscn          entry scene (everything is built from code)
scripts/main.gd           world setup, race state, positions, item spawning
scripts/track_data.gd     race line curve + heightfield with the road carved in
scripts/terrain_factory.gd Terrain3D setup (textures, collision) + fallback mesh
scripts/track_meshes.gd   road, curbs, centre line, start gate, trees and rocks
scripts/kart.gd           kart physics, drifting, boosts, items, CPU driver
scripts/chase_camera.gd   follow camera
scripts/item_box.gd, banana.gd, shell.gd, bomb.gd, boost_pad.gd
scripts/hud.gd, minimap.gd
scripts/kart_select.gd   pre-race kart and paint picker
scripts/input_setup.gd    key and gamepad bindings
```

## Tuning

- Race settings are on the `Main` node in the Inspector: `laps`, `cpu_count` and `track_seed`. A different seed gives different hills.
- To change the track shape, edit the radius formula in `TrackData._build_curve()`.
- Kart feel is controlled by the constants at the top of `kart.gd`: `MAX_SPEED`, `ACCEL`, `STEER_RATE`, `DRIFT_TIERS` and `DRIFT_BOOSTS`.
- Physics runs on Jolt, which is set in `project.godot`.

## Ideas for what to add next

- Engine and drift sounds
- 2-player split-screen
- A save of the generated terrain to a Terrain3D data folder, so you can hand-sculpt it in the editor
