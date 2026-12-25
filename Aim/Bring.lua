--[[
    Aim/Bring.lua — PART 2: aim + bring
    Returns { Bring = function(optionalTarget, gen) -> ok, err }
    gen = run ID from Core/Pipeline.lua (optional).
    Steps 1 to 3:
      1. Save my position (the point to bring the target to).
      2. Teleport my player to the target.
      3. Fling the target at my saved position.
    Uses ctx.API.Fling (Core/Engine.lua). Blocking call.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local API = ctx.API

local function Bring(optionalTarget, gen)
    if state.active then return false, "already active" end
    local busyErr = H.guardBusy(gen)
    if busyErr then return false, busyErr end

    local target = optionalTarget or H.findTarget()
    if not target or target == H.LocalPlayer then return false, "no target" end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    gen = gen or H.beginRun()
    if not H.isCurrent(gen) then return false, "stopped" end

    -- 1) Mark my position: the point to bring the target to
    local origin = myHRP.Position
    state.origin = origin
    state.target = target
    print(string.format("[FlingAIM] Step 1/6: marked my position (%.1f, %.1f, %.1f)", origin.X, origin.Y, origin.Z))

    -- 2) Teleport my player to the target, on the side opposite my origin
    local dir = H.safeUnit(H.flat(origin - tHRP.Position))
        or H.safeUnit(H.flat(myHRP.CFrame.LookVector))
        or Vector3.new(1, 0, 0)
    local behind = tHRP.Position - dir * H.contactBehind(myHRP, tHRP, dir)
    local okTp, tpErr = pcall(function()
        myHRP.CFrame = CFrame.lookAt(behind, behind + dir)
    end)
    if not okTp then
        warn("[FlingAIM] teleport to the target failed:", tpErr)
    end

    print("[FlingAIM] Step 2/6: teleported to " .. target.Name)

    if Config.TeleportDelay and Config.TeleportDelay > 0 then
        task.wait(Config.TeleportDelay)
    end
    if not H.isCurrent(gen) then return false, "stopped" end

    -- 3) Fling the target at my marked position
    if Config.MaxPowerBeta then
        print("[FlingAIM] MAX power (Beta) is ON: very high fling speed.")
    end
    print("[FlingAIM] Step 3/6: flinging " .. target.Name .. " toward my marked position...")
    local ok, err = API.Fling(target, origin, nil, gen)
    if not H.isCurrent(gen) then return false, "stopped" end
    if ok then
        print("[FlingAIM] Step 3/6 done: " .. target.Name .. " was flung toward the marked point.")
    else
        print("[FlingAIM] Step 3/6 failed: " .. tostring(err))
    end
    return ok, err
end

return { Bring = Bring }
