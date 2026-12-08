<p align="center">
  <img src="media/gameplay.gif" alt="Swapline gameplay" width="300">
  <img src="media/screenshot.png" alt="Swapline screenshot" width="300">
</p>

# Swapline

A one-thumb arcade dodger for mobile, built with **Godot 4.7** and typed GDScript.
Tap to swap lanes, dodge the falling blocks, grab gems, and chain near misses for bonus points.

**[Play it in the browser](https://manuces.github.io/godot-portfolio-arcade/)** (portrait; works on phones and desktop)

Everything you see is drawn procedurally (`_draw`, StyleBoxes, CPU particles) and every sound is synthesized at startup.
There are no image or audio files in the game.

## Features

- **One-thumb control**: tap anywhere (touch or mouse), or Space / arrow keys / A-D on a keyboard.
- **Difficulty ramp** driven by a designer-editable `Resource` (`data/default_difficulty.tres`): speed, spawn rate, gem chance, ease curve.
- **Scoring**: distance, gems (+10) and near-miss combos (5 x combo, capped), with a **persistent best score** (`ConfigFile` in `user://`).
- **Juice**: screen shake, particle bursts that free themselves, floating score text, squash on lane swap, tweened menus and score count-up.
- **Procedural SFX**: short PCM clips synthesized into `AudioStreamWAV` (sweeps, arpeggios, noise), with a persisted sound toggle.
- **Mobile-ready**: portrait 720x1280 with `canvas_items` stretch + `expand` aspect, safe-area aware UI (notches), pauses when the app goes to background, Android back button (play -> pause -> menu -> quit).
- **Exports**: Web (GitHub Pages, single-threaded so no special headers are needed) and Android (debug APK).

## Architecture

```
autoload/
  event_bus.gd      Global signals. Systems only talk through these.
  save_store.gd     Best score + settings in user://swapline_save.cfg (ConfigFile).
  sfx.gd            Synthesizes clips and plays them in reaction to bus signals.
data/
  difficulty_curve.gd       DifficultyCurve Resource (speed / spawn interval over time).
  default_difficulty.tres   The tuned curve.
game/
  world.gd          Simulation + rendering. All logic lives in step(delta), so tests can drive it.
  score_keeper.gd   Pure scoring rules (RefCounted, no nodes).
  autopilot.gd      Small bot used by the tests and the GIF capture.
  game_flow.gd      MENU / PLAYING / PAUSED / GAME_OVER enum.
  float_text.gd, palette.gd
ui/
  ui_root.gd        Menu, HUD, pause and game-over screens, built in code.
  ui_kit.gd         Theme and widget factory (flat look, pop-in transitions).
main.gd             Game-flow state machine, app lifecycle, Android back.
tests/run_tests.gd  Headless test runner.
tools/capture.py    Records the README GIF with Movie Maker mode + ffmpeg.
```

How the pieces talk:

```
 UI --(start/pause/menu requests)--> EventBus --> Main (state machine)
 Main --(state_changed, run_started, run_ended)--> EventBus --> World, UI
 World --(score_changed, gem_collected, near_miss, player_crashed)--> EventBus --> UI, Sfx, Main
 SaveStore <-- Main (submit_score)      SaveStore --(best_score_changed)--> EventBus --> UI
```

No node reaches into another node's children or parents. The world never knows the UI exists, and the UI never touches the world.

## Running

Open the folder in Godot 4.7+ and press F5. The desktop window opens at phone proportions (405x720).

## Tests

```
godot --headless --path . -s tests/run_tests.gd
```

The runner exits with code 0 when everything passes. A Godot 4.5+ `Logger` counts engine and script errors, so any error printed during a test fails it.

| Test | What it checks |
|---|---|
| `test_difficulty_curve` | Start and end values, clamping, monotonic ramp, worst-case gap is still reactable |
| `test_scoring` | Distance points, gem and near-miss bonuses, combo chain, expiry and cap |
| `test_save_load_best` | Missing file, new best vs. not, persistence across instances, corrupt-file fallback |
| `test_simulated_60s_run` | The bot plays 60 s at a fixed 60 FPS: survives, score and speed grow, obstacles recycle, all FX nodes free themselves |
| `test_crash_flow_saves_best` | Crash -> GAME_OVER -> best score saved -> `run_ended` emitted after the delay -> particles freed |
| `test_lifecycle_pause_and_back` | App backgrounded -> paused; Android back: pause -> menu |

## Building

Export templates for 4.7.1 are required.

```
godot --headless --path . --export-release "Web" docs/index.html
godot --headless --path . --export-debug "Android" builds/swapline-debug.apk
```

The Android preset contains no keystore: debug builds use the debug keystore set in *Editor Settings > Export > Android*. `builds/` and keystores are git-ignored.

To re-record the GIF: `python tools/capture.py path/to/godot`.

## Built with an AI coding agent workflow

This project was built with an AI coding agent (Claude Code) working in a tight loop with a human:

1. **The agent writes the code and the checks together.** Each system came with a headless test or probe: the scoring rules, the difficulty curve, a bot that plays a full minute at a fixed timestep, and lifecycle notifications sent straight to the state machine.
2. **The agent verifies visually, not only with asserts.** It records real frames with Godot's Movie Maker mode and inspects them, and it drives the web build in headless Chrome. That is how it caught a clipped pause button and a menu overlapping the player.
3. **The human playtests and steers**: game feel, what is fun, what reads well on a phone, and what ships.

The agent does the typing and the regression checks. A person decides on the design and the feel.

## License

MIT. See [LICENSE](LICENSE).
