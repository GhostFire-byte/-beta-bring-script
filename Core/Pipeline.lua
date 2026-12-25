--[[
    Core/Pipeline.lua — puts the steps together
    Returns:
      BringAndSlam(optionalTarget) -> ok, err        (steps 1 to 5)
      Auto(optionalTarget) -> ok, err, reason        (steps 1 to 6, with wall)
    Blocking calls. Uses ctx.API.Bring, ctx.API.Slam, ctx.API.Wall.

    Run ID: each sequence gets a new run ID (gen) from H.beginRun().
    STOP and every new run make older IDs out of date. A step with an
    old ID does nothing, and the sequence stops between steps.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local API = ctx.API

local function doBringAndSlam(target, gen)
    -- Steps 1 to 3: bring the target to my marked position
    local ok, err = API.Bring(target, gen)
    if not H.isCurrent(gen) then return false, "stopped" end
    if not ok then return false, err end
    if not Config.SlamAfterBring then return true end

    -- Step 4: wait for the target to be in mid-air (or until the timeout)
    print("[FlingAIM] Step 4/6: waiting for " .. target.Name .. " to be in mid-air...")
    local waitStart = os.clock()
    -- The wait gets longer when the ping is high, so network lag does not
    -- hide a target that is in the air.
    local waitLimit = (Config.SlamWaitAirborne or 0.5) + H.lagExtra()
    local skipSpeed = Config.SlamSkipSpeed or 40
    local airborne = false
    local movingFast = false
    while os.clock() - waitStart < waitLimit do
        if not H.isCurrent(gen) then return false, "stopped" end
        local tr = H.getHRP(target.Character)
        local th = H.getHum(target.Character)
        if not (tr and th) then return false, "target left or lost its character" end
        if th.Health <= 0 then return false, "target died" end
        if H.isAirborne(th, tr) then
            airborne = true
            break
        end
        -- Mid-air not seen yet, but a fast target was flung: do not skip
        if H.horizontalSpeed(tr) >= skipSpeed then
            movingFast = true
            break
        end
        task.wait(0.02)
    end

    if not H.isCurrent(gen) then return false, "stopped" end

    if not airborne and not movingFast then
        -- The target is on the floor and not moving: the slam is skipped.
        print("[FlingAIM] Slam skipped: " .. target.Name .. " was not in mid-air and not moving after the fling.")
        return true, nil, "slam skipped: target was not in mid-air"
    end
    if not airborne then
        print("[FlingAIM] Mid-air was not confirmed for " .. target.Name .. " (network lag), but the target is moving fast. Slamming anyway.")
    end

    if Config.SlamDelay and Config.SlamDelay > 0 then
        task.wait(Config.SlamDelay)
        if not H.isCurrent(gen) then return false, "stopped" end
    end

    -- Step 5: slam the target straight down
    print("[FlingAIM] Step 5/6: slamming " .. target.Name .. " straight down...")
    local ok2, err2 = API.Slam(target, gen)
    if ok2 then
        print("[FlingAIM] Slam done. The floor hit should cut " .. target.Name .. "'s momentum.")
    end
    return ok2, err2
end

local function BringAndSlam(optionalTarget)
    if state.busy then return false, "already busy" end
    local target = optionalTarget or H.findTarget()
    if not target or target == H.LocalPlayer then return false, "no target" end

    local gen = H.beginRun()
    state.busy = true
    state.busyGen = gen
    local ok, r1, r2, r3 = pcall(doBringAndSlam, target, gen)
    -- Only the newest run may clear busy (STOP or a new run may own it now)
    if H.isCurrent(gen) then
        state.busy = false
        state.busyGen = nil
    end
    if not ok then
        warn("[FlingAIM] bring + slam error:", r1)
        return false, tostring(r1)
    end
    return r1, r2, r3
end

local function doAuto(target, gen)
    -- Steps 1 to 5: bring + slam
    local ok, err = doBringAndSlam(target, gen)
    if not H.isCurrent(gen) then return false, "stopped" end
    if not ok then return false, err end

    -- Wall only if the target is still valid and I have a saved point
    local tr = H.getHRP(target.Character)
    local th = H.getHum(target.Character)
    if not (tr and th) or th.Health <= 0 then
        return true, nil, "wall skipped: target is gone"
    end
    if not state.origin then
        return true, nil, "wall skipped: no saved point"
    end

    -- Step 6: wall
    return API.Wall(target, gen)
end

local function Auto(optionalTarget)
    if state.busy then return false, "already busy" end
    local target = optionalTarget or H.findTarget()
    if not target or target == H.LocalPlayer then return false, "no target" end

    local gen = H.beginRun()
    state.busy = true
    state.busyGen = gen
    local ok, r1, r2, r3 = pcall(doAuto, target, gen)
    if H.isCurrent(gen) then
        state.busy = false
        state.busyGen = nil
    end
    if not ok then
        warn("[FlingAIM] auto error:", r1)
        return false, tostring(r1)
    end
    return r1, r2, r3
end

return {
    BringAndSlam = BringAndSlam,
    Auto = Auto,
}
