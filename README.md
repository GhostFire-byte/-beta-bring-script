# FLING AIM — Beta Bring Script (Roblox)

A Lua script for Roblox that runs on your client. It brings a chosen player to
your saved position, slams them down so the floor cuts their momentum, then
holds you as a wall so they cannot pass the saved point.

> **Warning:** this is not 100% accurate. Use it on a big floor, preferably with
> walls. It needs player-to-player collisions to be ON.

> **Anti-cheat warning:** many games have anti-cheat systems, and this script
> can be flagged by them. The script teleports your character, sets very high
> velocities and changes your WalkSpeed. Anti-cheat
> scripts can detect these and may kick, reset your character, or ban your
> account. Use it only where you are allowed to (for example your own place),
> or accept the risk. You are responsible for your own account.

## Copy-paste loadstring

Run this in your executor:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/GhostFire-byte/-beta-bring-script/main/loader.lua"))()
```

The loader downloads `gui.lua`. `gui.lua` runs a compatibility check, then
downloads the core modules from the same repo.

## Requirements

- An executor with `game:HttpGet` and `loadstring` (normal Roblox LocalScripts
  do not have them).
- **Player collisions ON.** If collisions are off, the script refuses to load
  and prints the reason in the console.
- At least one other player with a character in the server (used to test
  collisions).

## How to use

1. Run the loadstring above. You should see:
   `[FlingAIM] Checking compatibility (player collisions)...`
   then `[FlingAIM] Compatibility OK...`, then the panel opens.
2. In the panel, click `Player: None` and pick a target from the list.
3. Click a button:
   - **BRING** — steps 1 to 5 (bring + slam).
   - **AUTO: BRING + SLAM + WALL** — steps 1 to 6 (full process, with wall).
   - **STOP** — stop now. It stops the running step and the rest of the
     AUTO sequence (for example, it stops the slam and the wall from
     starting). You can start a new run right away; the old run stops.
   - **MAX POWER (Beta)** — off by default. Click to turn it on or off.
     It flings with a much higher speed so the target can pass through
     solid objects. It is a Beta feature and may not work in every game.
4. Hover over **BRING** to see the accuracy warning.

There are no hotkeys. Use the GUI buttons only.

### Warnings before a run starts

BRING and AUTO first check the scene. A warning dialog asks you before the
run starts:

- **Target is far away** (more than `MaxDistance` studs): the dialog asks
  if you want to continue. The script teleports me to the target.
- **Not enough open space** around the target: the dialog warns that the
  fling may not work well. It asks if you want to change the fling power
  to MAX (Beta), continue with normal power, or cancel.

### Ending the script

- Press **STOP** to stop everything and get my body size and inputs back.
- To end the script fully, run `_G.FlingAIM_Cleanup()` in the console first.
  This closes the panel, stops all loops, and puts my body size and
  inputs back.
- If you run the loader again while an old copy is loaded, the old copy is
  cleaned up first (re-execute guard).

## What the steps do

1. **Save my position** — this is the "saved point" to bring the target to.
2. **Teleport to the target** — I stand just behind it.
3. **Fling the target** at the saved point (directional fling).
4. **Wait for mid-air** — up to `SlamWaitAirborne` seconds.
5. **Slam straight down** — the floor hit cuts the target's momentum.
6. **Wall** — my X/Z lock slightly behind the saved point, my Y follows the
   target, and my movement inputs are ignored. My normal body is the wall:
   the script does not resize my root part. My root part `CanCollide` is
   forced on while the wall is on. The wall turns off when the target slows
   down, dies, leaves, when `WallMaxTime` ends, or when STOP is pressed.

## Settings

All settings are in `Core/Config.lua`.

| Setting | Default | What it does |
| --- | --- | --- |
| `Target` | `"Nearest"` | `"Nearest"` or an exact player name (case does not matter) |
| `Power` | `1.0` | Multiplies all spike speeds |
| `SpikeSpeed` | `100000` | Horizontal fling spike |
| `ContactOverlap` | `0.1` | Studs my root part overlaps the target's root part so the hit starts in contact |
| `Duration` | `0.35` | Seconds to keep pushing |
| `DownSpeed` | `30000` | Downward slam spike (try 5000..100000) |
| `DownDuration` | `0.25` | Seconds to keep slamming |
| `WallOffset` | `0.5` | Studs behind the saved point; 0.5 puts my body's front on the saved point |
| `WallFollowY` | `true` | Follow the target's Y |
| `WallSlowSpeed` / `WallSlowTime` | `25` / `0.4` | When the target counts as slowed down |
| `WallMaxTime` | `6.0` | Wall safety time limit (seconds) |
| `MaxPowerBeta` | `false` | MAX power (Beta): use `MaxPowerSpeed` for the fling |
| `MaxPowerSpeed` | `1500000` | MAX power fling speed (can force the target through solid objects) |
| `CompatWait` | `3` | Seconds to wait for another player to test collisions |
| `MaxDistance` | `300` | Warn and ask to continue when the target is farther than this (studs) |
| `SpaceCheck` | `true` | Check for open space around the target before a run |
| `SpaceCheckDistance` | `24` | Studs of open space wanted around the target |

Tuning tips:
- Target passes through the floor: lower `DownSpeed`.
- Slam too weak: raise `DownSpeed`.
- Target flies sideways during a fling: keep `ContactOverlap` small (0.05 to 0.2).

## Project structure

```
loader.lua                  downloads gui.lua from this repo
gui.lua                     panel, compatibility check, module loading, warnings
Core/Config.lua             all settings + shared state
Core/Compat.lua             refuses to load if player collisions are OFF
Core/Shared.lua             shared helpers
Core/Engine.lua             Part 1: directional fling
Aim/Bring.lua               Part 2: save point, teleport, fling
Downwards fling/Slam.lua    Part 3: downwards slam
block/Wall.lua              Part 4: wall (locks X/Z, follows Y, input lock)
Core/Pipeline.lua           BringAndSlam + Auto
```

## Notes and limits

- Runs fully on your client. It does not set the target's velocity directly;
  that does not stick because the target's own client owns its physics. The
  fling works by momentum transfer: my body hits the target, and the target's
  client gives the target my velocity.
- Anti-cheat systems can flag the script. The console also prints an
  anti-cheat warning when the script loads.
- The open space check is a simple guess: it casts 5 rays (right, left,
  forward, back, up) from the target. Near walls or a roof, it shows the
  warning and asks you. It cannot know the whole map.
- MAX power (Beta) only raises the fling speed. If the target still hits a
  wall, the game's physics did not let it pass.
- The wall uses my normal body. The script does not resize my root part,
  so there is no wall box that only exists on my screen. (A client cannot
  send a part size change to the server or to other players anyway.)
- During the fling, the slam and the wall, the script turns off my Humanoid
  control (`PlatformStand = true`) and forces my root part's `CanCollide` on,
  so the target hits my center body. Both are set back when the step ends
  or when STOP is pressed. While the wall is on, the wall also keeps my
  root part's `CanCollide` on.
- Ending the wall puts my old WalkSpeed, jump values and PlatformStand back
  only if the script still holds them (0 / true). If a game script changed
  them during the wall, the game value stays.
- On a respawn during the wall, the saved inputs belong to the old
  character, so the script does not put them on the new character.
- Errors in the teleport, CFrame sets, velocity sets, root collision and
  input lock/restore now print a warning in the console instead of passing
  silently.
- While BRING or AUTO is running, direct calls to
  `_G.FlingAIM.Bring/Slam/Wall/Fling` are refused with "already busy".
  Wait for the step to end or press STOP.
- The compatibility check refuses to load when it cannot read the collision
  groups (both the Workspace and the PhysicsService methods are missing).
  It does not guess.
- If the target dies or leaves during the slam wait, the run stops and
  reports it as a failure. If the target is gone before the wall starts,
  AUTO reports that the wall was skipped.
- If your executor force-stops the script, Lua cannot run any cleanup code.
  Press STOP or run `_G.FlingAIM_Cleanup()` before you end the script.
- Logic tests with a fake Roblox API (no Roblox needed) checked: load,
  compatibility gate, BRING and AUTO steps, STOP between steps, STOP in
  the wall (inputs and collision come back), quick restart after STOP, the
  far-target and no-space dialogs, MAX power (Beta) speed, cleanup and
  the re-execute guard. These tests do not prove the in-game result.
- Not testable without Roblox: real momentum transfer, the wall body
  blocking the target on other players' screens, real input lock, and
  MAX power passing through solid objects. Test these in your own place.
