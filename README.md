# Colin-s-game

A game made with [Godot 4.7](https://godotengine.org/).

## Opening the project

1. Run `C:\tools\Godot_v4.7.2-stable_win64.exe`.
2. Click **Import**, pick this folder's `project.godot`, then **Import & Edit**.
3. Press **F5** to run the game.

## How to play

You're a cube that runs forward on its own. Pick a level from the start menu, jump over spikes, land on platforms, and reach the green finish line. There are three levels (Easy, Medium, Hard), each 30–45 seconds long with its own music.

- **Jump:** Space, Up arrow, W, or left click. Hold it to keep jumping.
- **Restart after crashing:** the Restart button, R, or Enter.
- **Back to level select:** Esc.

You can land on top of blocks, but running into the side of one kills you.

## Editing levels

Levels are in `scripts/levels.gd`. Each level is a list of chunks, and each chunk is drawn as text: `#` block, `^` spike, `v` hanging spike, `.` empty.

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
