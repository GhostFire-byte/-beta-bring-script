--[[
    Core/Pipeline.lua — puts the steps together
    Returns:
      BringAndSlam(optionalTarget) -> ok, err        (steps 1 to 5)
      Auto(optionalTarget) -> ok, err, reason        (steps 1 to 6, with wall)
    Blocking calls. Uses ctx.API.Bring, ctx.API.Slam, ctx.API.Wall.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local API = ctx.API

local function doBringAndSlam(target)
    -- Steps 1 to 3: bring the target to my marked position
    local ok, err = API.Bring(target)
    if not ok then return false, err end
    if not Config.SlamAfterBring then return true end

    -- Step 4: wait for the target to be in mid-air (or until the timeout)
    print("[FlingAIM] Step 4/6: waiting for " .. target.Name .. " to be in mid-air...")
    local waitStart = os.clock()
    while os.clock() - waitStart < Config.SlamWaitAirborne do
        local tr = H.getHRP(target.Character)
        local th = H.getHum(target.Character)
        if not (tr and th) or th.Health <= 0 then return true end
        if H.isAirborne(th, tr) then break end
        task.wait(0.02)
    end

    if Config.SlamDelay and Config.SlamDelay > 0 then
        task.wait(Config.SlamDelay)
    end

    -- Step 5: slam the target straight down
    print("[FlingAIM] Step 5/6: slamming " .. target.Name .. " straight down...")
    local ok2, err2 = API.Slam(target)
    if ok2 then
        print("[FlingAIM] Slam done. The floor hit should cut " .. target.Name .. "'s momentum.")
    end
    return ok2, err2
end

local function BringAndSlam(optionalTarget)
    if state.busy then return false, "already busy" end
    local target = optionalTarget or H.findTarget()
    if not target or target == H.LocalPlayer then return false, "no target" end

    state.busy = true
    local ok, r1, r2 = pcall(doBringAndSlam, target)
    state.busy = false
    if not ok then
        warn("[FlingAIM] bring + slam error:", r1)
        return false, tostring(r1)
    end
    return r1, r2
end

local function doAuto(target)
    -- Steps 1 to 5: bring + slam
    local ok, err = doBringAndSlam(target)
    if not ok then return false, err end

    -- Wall only if the target is still valid and I have a saved point
    local tr = H.getHRP(target.Character)
    local th = H.getHum(target.Character)
    if not (tr and th) or th.Health <= 0 then return true end
    if not state.origin then return true end

    -- Step 6: wall
    return API.Wall(target)
end

local function Auto(optionalTarget)
    if state.busy then return false, "already busy" end
    local target = optionalTarget or H.findTarget()
    if not target or target == H.LocalPlayer then return false, "no target" end

    state.busy = true
    local ok, r1, r2, r3 = pcall(doAuto, target)
    state.busy = false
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
