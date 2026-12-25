--[[
    Core/Config.lua — all settings and shared state
    Returns { Config = ..., State = ... }
    Loaded first by gui.lua.
]]
local ctx = ...

local Config = {
    Target = "Nearest",                 -- "Nearest" or an exact player name (case does not matter)
    Power = 1.0,                        -- multiplies all spike speeds

    -- Part 1: directional fling
    SpikeSpeed = 100000,                -- horizontal velocity spike
    SpinSpeed = 0,                      -- angular velocity spike (0 = straight hit; above 0 can make the target fly sideways)
    ContactOverlap = 0.1,               -- studs my root part overlaps the target's root part so the hit is in contact from the first physics step
    Duration = 0.35,                    -- seconds to keep pushing
    FlingCheckMinMove = 3,              -- fling check: the target must move at least this many studs (or half the distance to the point) to count as flung
    FlingCheckMinSpeed = 60,            -- fling check: the target moving at least this fast (studs/sec) also counts as flung
    FlingCheckTime = 0.5,               -- base seconds the fling check waits for the target to start moving
    LagExtraScale = 2,                  -- extra wait for the fling check and the mid-air check = ping (seconds) x this (capped at 1 second)

    -- MAX power (Beta): OFF by default. Turn it on in the GUI or here.
    MaxPowerBeta = false,               -- true = use MaxPowerSpeed instead of SpikeSpeed
    MaxPowerSpeed = 1500000,            -- flings so fast the target can pass through solid objects

    -- Part 2: bring
    TeleportDelay = 0,                  -- wait after teleporting to the target (0 = start the fling at once)

    -- Part 3: downwards slam
    SlamAfterBring = true,              -- BRING does the slam after the fling
    SlamWaitAirborne = 0.5,             -- base seconds to wait for the target to be mid-air
    SlamSkipSpeed = 40,                 -- if mid-air is not seen but the target moves at least this fast (studs/sec), slam anyway
    SlamDelay = 0.05,                   -- extra wait after the target is airborne
    DownSpeed = 30000,                  -- velocity spike straight down (try 5000..100000)
    DownSpinSpeed = 0,                  -- angular velocity spike while slamming (0 = straight hit)
    DownDuration = 0.25,                -- seconds to keep slamming

    -- Part 4: wall (my normal body, no size change)
    WallOffset = 0.5,                   -- studs behind the saved point (half of my root depth = front face on the saved point)
    WallFollowY = true,                 -- follow the target's Y (false = keep the saved point's Y)
    WallLeaveDistance = 32,             -- wall turns off when the target is farther than this from the saved point (studs)
    WallMaxTime = 6.0,                  -- safety limit in seconds

    -- Compatibility check (Core/Compat.lua)
    CompatWait = 3,                     -- seconds to wait for another player to test collisions

    -- Safety warnings: the GUI shows a warning and asks before it continues
    MaxDistance = 300,                  -- warn when the target is farther than this (studs)
    SpaceCheck = true,                  -- warn when the target has little open space around it
    SpaceCheckDistance = 24,            -- studs of open space wanted around the target
}

local State = {
    active = false,     -- a fling, slam, or wall loop is running
    busy = false,       -- the whole sequence is running
    busyGen = nil,      -- run ID that owns busy (nil = nobody)
    wallOn = false,     -- the wall is active
    target = nil,       -- current/last target
    origin = nil,       -- last marked position (where to bring the target)
    stopGen = 0,        -- run ID: STOP and each new run increase it
    wallRestoreFn = nil, -- puts my inputs and collision back at once
}

return { Config = Config, State = State }
