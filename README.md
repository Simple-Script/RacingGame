# RacingGame — Apex Formula

A Formula 1 style race game for the PC, written in Swift. Three laps against
eight AI drivers on a short, twisty circuit.

It is a normal Swift Package, so you open the folder in VS Code and run it —
no Swift Playgrounds and no Xcode.

## What you get

- **Circuit:** 2000 m, 28 corners, one 420 m main straight and many short
  ones. Most of the lap is short bursts: 38 m to 76 m between corners.
- **Elevation:** mostly flat. 76 % of the lap is under 1 % gradient, with three
  hills and three dips (5.2 m total range, 9.6 % maximum gradient).
- **Drivers:** eight AI cars that brake for the corner ahead, look for traffic,
  hold a lane when blocked and change lane to pass. They keep a gap to the car
  in front instead of piling into it.
- **Cars:** a detailed Formula 1 model: tapered nose, three-element front
  wing, sidepods, engine cover, airbox, halo, beam wing, rain light and four
  round wheels with rims. Each team has its own colour.
- **Scenery:** a real landscape all around the circuit, built from geometry:
  a ring of grassy hills, snow-capped mountains behind them, the sun in the
  sky and a fog-free plain to the horizon. There is no background picture.
- **Cameras:** chase, onboard, TV and trackside. Press `C` to change.
- **Controls:** keyboard and mouse on a PC, touch on a Windows tablet.

## Run it

1. Install the Swift toolchain for Windows (swift.org, "Install Swift on
   Windows"). Check it with `swift --version`.
2. In VS Code, install the **Swift** extension from the Marketplace.
3. Open this folder (`File > Open Folder`).
4. Press `F5`, or use `Terminal > Run Task > Run game (release)`.

From a terminal:

```
swift run -c release RacingGame
```

Always use `-c release`. The game draws every pixel on the CPU, and the debug
build is slow.

## Controls

| Action | Keyboard | Mouse | Touch |
| --- | --- | --- | --- |
| Throttle | `W` or `Up` | — | hold `GAS` |
| Brake | `S` or `Down` | — | hold `BRAKE` |
| Steer | `A` / `D` or `Left` / `Right` | hold `M` first, then move left/right | drag the pad on the left |
| Handbrake | `Space` | — | — |
| Change camera | `C` | — | — |
| Pause | `Esc` | — | — |
| Restart | `R` | — | — |
| Mouse steering on/off | `M` | — | — |
| Touch overlay on/off | `T` | — | — |
| Start race | `Enter` | click | tap |

The touch overlay turns on with `T`. On a tablet Windows sends touch as mouse
input, so the same code drives both.

## Track check

```
swift run -c release RacingSim            # numbers, lap times, contact
swift run -c release RacingSim --shots    # writes the still frames
```

`RacingSim` prints the circuit statistics, runs the eight AI cars for 240
seconds and reports lap times, minimum gap and contact time. It also renders a
map of the circuit.

Measured on this machine:

```
length 1999 m   min racing-line radius 14.6 m
max gradient 9.6 %   flat (<1 %) 76 % of lap   elevation range 5.2 m
corners 28   straights (m): 419, 76, 66, 63, 60, 54, 42, 38
AI: best lap 42.0 s   min gap 4.7 m   contact 0.00 s
Player physics (test autopilot): best lap 44.7 s, stays on the circuit
```

## Files

```
Package.swift              package definition, two executables
Sources/RacingCore/        track model and race simulation (no graphics)
Sources/RacingRender/      renderer, landscape, car model, HUD
Sources/RacingApp/         Win32 window, input, main loop
Sources/RacingSim/         headless check and still frames
.vscode/                   build and run tasks, debug launch entries
```

`RacingCore` has no platform code, so the game logic can be checked without a
window. `RacingRender` turns triangles into pixels with a depth buffer and
blits the result with `SetDIBitsToDevice`.

## Notes

- The window is 1280 x 720 and fixed size.
- The game needs Windows. On another system the core and the simulation still
  build, but the window does not.
