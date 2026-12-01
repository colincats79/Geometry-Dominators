# Colin-s-game

A game made with [Godot 4.7](https://godotengine.org/).

## Opening the project

1. Run `C:\tools\Godot_v4.7.2-stable_win64.exe`.
2. Click **Import**, pick this folder's `project.godot`, then **Import & Edit**.
3. Press **F5** to run the game.

## How to play

You're a cube that runs forward on its own. Pick a level from the start menu, jump over spikes, land on platforms, and reach the green finish line. There are seven levels, each 30–45 seconds long with its own music. Level 7, Flip Side, shows off **jump pads** (yellow: a bigger jump on touch, kicks the ship up, ignored by the wave; blue: flips gravity on touch) and **gravity portals** (yellow: upside down, blue: back to normal, in any mode). Level 6, Wave Rush, has the **wave**: a cyan portal turns you into a small dart that goes up at 45° while you hold and down at 45° when you let go. Blue orbs flip it; yellow orbs don't affect it. The wave crashes if it touches any block or slope (the ground and its lane's roof and floor are safe). The cube and ship can run up and down slopes at full speed. In level 4, Sky Rider, a pink portal turns you into a ship and a green portal turns you back into a cube. Level 5, Orb Odyssey, shows off orbs: tap jump while touching a **yellow orb** to jump again in mid-air (it kicks the ship upward), or a **blue orb** to flip gravity (the cube falls up and runs on the ceiling; the ship's controls flip too).

- **Jump:** Space, Up arrow, W, or left click. Hold it to keep jumping.
- **Fly (ship):** hold the same button to fly up, let go to fall. You can slide along floors and ceilings, but spikes and block sides still kill you.
- **Restart after crashing:** the Restart button, R, or Enter.
- **Back to level select:** Esc.

You can land on top of blocks, but running into the side of one kills you.

## Level maker

Press **Level maker** on the start menu to build your own level. Pick a tool from the bottom bar (or press 1–6) and left-click or drag to place blocks, spikes, slopes, pads, orbs, and ship, wave, cube and gravity portals. Press **R** (or the Rotate button) to turn spikes and slopes to face any direction, or to move pads between the floor and the ceiling. Right-click to erase. Scroll sideways with A/D or the mouse wheel, and up and down with W/S or Shift + wheel (you can build 30 squares high; the camera follows the cube up). A ship portal gives the ship a lane 9 squares tall with a roof and floor around the portal, shown as pink dashed lines; it ends at the next cube portal. The finish line sits 6 squares after the last thing you placed. Press **Play** to try it; crashing or pressing Esc brings you back to the editor. Your level is saved automatically.

## Editing levels

Levels are in `scripts/levels.gd`. Each level is a list of chunks, and each chunk is drawn as text: `#` block, `^` `>` `v` `<` spikes pointing up / right / down / left, `/` `\` slopes going up / down (`F` and `7` are the upside-down ones), `.` empty, `S` ship portal, `W` wave portal, `C` cube portal, `U` / `N` gravity portals (upside down / normal), `j` / `g` yellow / blue pads (`J` / `G` on a ceiling), `o` yellow orb, `b` blue orb. Stack `S` or `C` in a column to make a taller portal. Ship sections need a ceiling: a full top row of `#`, at most 8 rows up.

After changing a level, check that it can still be beaten:

```powershell
& "C:\tools\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --fixed-fps 60 --script res://tools/verify_levels.gd
```

## Music

The music and sound effects are made from code by `tools/generate_audio.gd`. To remake them (for example after changing a level's length):

```powershell
& "C:\tools\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/generate_audio.gd
```

## Layout

- `scenes/` – Godot scenes (`.tscn`)
- `scripts/` – GDScript files (`.gd`)
- `assets/` – art, audio, fonts
