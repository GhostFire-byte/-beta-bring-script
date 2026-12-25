--[[
    Core/Engine.lua — PART 1: directional fling engine
    Returns { Fling = function(target, aimPoint, direction, gen) -> ok, err }
    The target is pushed from its position toward aimPoint (or along
    a fixed direction). Blocking call.
    gen = run ID from Core/Pipeline.lua or Core/Shared.lua (optional).
    When Config.MaxPowerBeta is true, MAX power (Beta) speed is used.

    Timing:
      PreSimulation/Stepped (before physics) -> I stand behind the target
      and set my velocity. Physics runs. Heartbeat (after physics) -> I
      glue back behind the target and clear my velocity. So the spike is
      never cleared before the physics step.

    Hit:
      My root part's CanCollide is on, I face the target's root part, and
      I stand at the center-to-center distance where the two root parts
      touch (H.contactBehind). The hit lands on my center body, straight
      along the aim direction.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local RunService = H.RunService

-- PreSimulation replaced Stepped. Use Stepped on older clients.
local PreStep = RunService.Stepped
pcall(function()
    if RunService.PreSimulation then PreStep = RunService.PreSimulation end
end)

local function Fling(target, aimPoint, direction, gen)
    if state.active then return false, "already flinging" end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    gen = gen or H.beginRun()

    if aimPoint == nil and direction == nil then
        return false, "no aim given"
    end

    local fixedDir = nil
    if aimPoint == nil then
        fixedDir = H.safeUnit(H.flat(direction))
        if not fixedDir then return false, "direction is zero" end
    end

    state.active = true
    state.target = target

    -- Keep my root part collidable so the target hits my center body.
    local oldCanCollide = myHRP.CanCollide
    pcall(function() myHRP.CanCollide = true end)

    local aimPos = aimPoint
    local lastDir = fixedDir

    local ok, err = pcall(function()
        local flip = 1
        local deadline = os.clock() + Config.Duration

        while state.active and H.isCurrent(gen) and os.clock() < deadline do
            -- Runs BEFORE the physics step of this frame
            PreStep:Wait()
            -- STOP may have happened during the wait: do nothing more
            if not (state.active and H.isCurrent(gen)) then break end

            local hrp = H.getHRP(H.LocalPlayer.Character)
            local hum = H.getHum(H.LocalPlayer.Character)
            if not (hrp and hum) or hum.Health <= 0 then break end

            local tr = H.getHRP(target.Character)
            local th = H.getHum(target.Character)
            if not (tr and th) or th.Health <= 0 then break end

            -- Re-resolve the aim direction every frame (point mode)
            if aimPos then
                local d = H.safeUnit(H.flat(aimPos - tr.Position))
                if d then lastDir = d end
            end
            local dir = lastDir
            if not dir then
                dir = H.safeUnit(H.flat(hrp.CFrame.LookVector)) or Vector3.new(1, 0, 0)
                lastDir = dir
            end

            local baseSpeed = Config.SpikeSpeed
            if Config.MaxPowerBeta then
                baseSpeed = Config.MaxPowerSpeed
            end
            local sLin = baseSpeed * Config.Power
            local sAng = Config.SpinSpeed * Config.Power
            flip = -flip

            -- 1) Stand centered behind the target: my root part's front
            --    face touches the target's root part, facing it.
            local gap = H.contactBehind(hrp, tr, dir)
            local behind = tr.Position - dir * gap
            pcall(function()
                hrp.CFrame = CFrame.lookAt(behind, tr.Position)
            end)

            -- 2) Velocity spike ALONG the aim direction only.
            --    The physics step of this frame uses this velocity.
            H.setVel(hrp,
                dir * sLin,
                Vector3.new(sAng * flip, sAng * flip, sAng * flip)
            )

            -- 3) Heartbeat fires AFTER the physics step: the target has
            --    now taken the hit.
            RunService.Heartbeat:Wait()

            -- 4) Glue back behind the target and clear my velocity.
            --    Always clear my velocity, even after STOP.
            local stillOn = state.active and H.isCurrent(gen) and os.clock() < deadline
            local hrpNow = H.getHRP(H.LocalPlayer.Character)
            if hrpNow then
                if stillOn then
                    local tr2 = H.getHRP(target.Character)
                    if tr2 then
                        local back = tr2.Position - dir * H.contactBehind(hrpNow, tr2, dir)
                        pcall(function()
                            hrpNow.CFrame = CFrame.lookAt(back, tr2.Position)
                        end)
                    end
                end
                H.setVel(hrpNow, Vector3.zero, Vector3.zero)
            end
            if not stillOn then break end
        end
    end)

    -- Give my root part its old CanCollide back (current character)
    local endHRP = H.getHRP(H.LocalPlayer.Character)
    if endHRP then
        pcall(function() endHRP.CanCollide = oldCanCollide end)
    end

    if H.isCurrent(gen) then
        state.active = false
        H.clearMyState()
    end

    if not ok then
        warn("[FlingAIM] fling error:", err)
        return false, tostring(err)
    end
    if not H.isCurrent(gen) then return false, "stopped" end
    return true
end

return { Fling = Fling }
