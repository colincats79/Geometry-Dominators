# Colin-s-game

A game made with [Godot 4.7](https://godotengine.org/).

## Opening the project

1. Run `C:\tools\Godot_v4.7.2-stable_win64.exe`.
2. Click **Import**, pick this folder's `project.godot`, then **Import & Edit**.
3. Press **F5** to run the game.

## How to play

You're a cube that runs forward on its own. Jump over the spikes and reach the green finish line.

- **Jump:** Space, Up arrow, W, or left click. Hold it to keep jumping.
- **Restart after crashing:** the Restart button, R, or Enter.

To change the level, edit the `LEVEL` string in `scripts/main.gd`: `.` is empty ground and `^` is a spike.

## Layout

- `scenes/` – Godot scenes (`.tscn`)
- `scripts/` – GDScript files (`.gd`)
- `assets/` – art, audio, fonts
