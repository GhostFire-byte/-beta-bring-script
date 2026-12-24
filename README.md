# FLING AIM — Beta Bring Script (Roblox)

A Lua script for Roblox that runs on your client. It brings a chosen player to
your saved position, slams them down so the floor cuts their momentum, then
holds you as a wall so they cannot pass the saved point.

> **Warning:** this is not 100% accurate. Use it on a big floor, preferably with
> walls. It needs player-to-player collisions to be ON.

> **Anti-cheat warning:** many games have anti-cheat systems, and this script
> can be flagged by them. The script teleports your character, sets very high
> velocities, resizes your root part and changes your WalkSpeed. Anti-cheat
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
   - **STOP** — stop the current step now.
4. Hover over **BRING** to see the accuracy warning.

Keys: `F` = AUTO (full process), `G` = slam only on the nearest target.

## What the steps do

1. **Save my position** — this is the "saved point" to bring the target to.
2. **Teleport to the target** — I stand just behind it.
3. **Fling the target** at the saved point (directional fling).
4. **Wait for mid-air** — up to `SlamWaitAirborne` seconds.
5. **Slam straight down** — the floor hit cuts the target's momentum.
6. **Wall** — my X/Z lock slightly behind the saved point, my Y follows the
   target, my root part becomes a 12 x 16 x 2 box, and my movement inputs are
   ignored. The wall turns off when the target slows down, dies, leaves, when
   `WallMaxTime` ends, or when STOP is pressed.

## Settings

All settings are in `Core/Config.lua`.

| Setting | Default | What it does |
| --- | --- | --- |
| `Target` | `"Nearest"` | `"Nearest"` or an exact player name |
| `Power` | `1.0` | Multiplies all spike speeds |
| `SpikeSpeed` | `100000` | Horizontal fling spike |
| `ContactOffset` | `1.0` | Studs behind the target where I stand (0..2) |
| `Duration` | `0.35` | Seconds to keep pushing |
| `DownSpeed` | `30000` | Downward slam spike (try 5000..100000) |
| `DownOffset` | `1.0` | Studs above the target where I stand (0..2) |
| `DownDuration` | `0.25` | Seconds to keep slamming |
| `WallWidth` / `WallHeight` / `WallDepth` | `12` / `16` / `2` | Wall box size |
| `WallOffset` | `1.0` | Studs behind the saved point; half of `WallDepth` puts the wall face on the saved point |
| `WallFollowY` | `true` | Follow the target's Y |
| `WallSlowSpeed` / `WallSlowTime` | `25` / `0.4` | When the target counts as slowed down |
| `WallMaxTime` | `6.0` | Wall safety time limit (seconds) |
| `CompatWait` | `3` | Seconds to wait for another player to test collisions |
| `FireKey` / `SlamKey` | `F` / `G` | Keys for AUTO and slam only |

Tuning tips:
- Target passes through the floor: lower `DownSpeed`.
- Slam too weak: raise `DownSpeed`.
- Target slips around the wall: raise `WallWidth`.
- Wall hits ceilings: lower `WallHeight`.

## Project structure

```
loader.lua                  downloads gui.lua from this repo
gui.lua                     panel, compatibility check, module loading, keys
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
- The wall needs the root part resize to reach other players' clients.
- Everything was checked for Lua syntax only. Test the behaviour in game.
