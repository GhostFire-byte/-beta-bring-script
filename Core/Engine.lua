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
    local busyErr = H.guardBusy(gen)
    if busyErr then return false, busyErr end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    if aimPoint ~= nil and typeof(aimPoint) ~= "Vector3" then
        return false, "aimPoint must be a Vector3"
    end
    if direction ~= nil and typeof(direction) ~= "Vector3" then
        return false, "direction must be a Vector3"
    end

    gen = gen or H.beginRun()
    if not H.isCurrent(gen) then return false, "stopped" end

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

    -- Keep my root part collidable so the target hits my center body,
    -- and turn off my Humanoid controller forces so they do not fight
    -- my CFrame and velocity. Both come back when the run ends.
    local oldCanCollide = myHRP.CanCollide
    local okFC, fcErr = pcall(function() myHRP.CanCollide = true end)
    if not okFC then warn("[FlingAIM] could not set my root CanCollide:", fcErr) end
    local okPS, psErr = pcall(function() myHum.PlatformStand = true end)
    if not okPS then warn("[FlingAIM] could not set PlatformStand:", psErr) end

    local aimPos = aimPoint
    local lastDir = fixedDir

    -- Fling check: did the target really move? It compares the target's
    -- position with its start position, and uses the distance to the
    -- marked point so a target that is already very close is not failed.
    local startPos = tHRP.Position
    local aimDist = nil
    if aimPoint ~= nil then
        aimDist = H.flat(aimPoint - startPos).Magnitude
    end
    local maxMoved = 0
    local checkFailed = nil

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

            local movedNow = H.flat(tr.Position - startPos).Magnitude
            if movedNow > maxMoved then maxMoved = movedNow end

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
            local okCf, cfErr = pcall(function()
                hrp.CFrame = CFrame.lookAt(behind, tr.Position)
            end)
            if not okCf then
                warn("[FlingAIM] fling CFrame failed:", cfErr)
            end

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
                        local okCf2, cfErr2 = pcall(function()
                            hrpNow.CFrame = CFrame.lookAt(back, tr2.Position)
                        end)
                        if not okCf2 then
                            warn("[FlingAIM] fling CFrame failed:", cfErr2)
                        end
                    end
                end
                H.setVel(hrpNow, Vector3.zero, Vector3.zero)
            end
            if not stillOn then break end
        end

        -- Fling check: wait for a sign that the target was flung (it moved
        -- or it has speed). The wait gets longer when the ping is high, so
        -- network lag does not cause a false failure.
        if state.active and H.isCurrent(gen) then
            local need = Config.FlingCheckMinMove or 3
            if aimDist then
                need = math.min(need, math.max(1, aimDist * 0.5))
            end
            local minSpeed = Config.FlingCheckMinSpeed or 60
            local waitTime = (Config.FlingCheckTime or 0.5) + H.lagExtra()
            local checkUntil = os.clock() + waitTime
            local gone = nil
            local confirmed = false
            local maxSpeed = 0
            while true do
                local trEnd = H.getHRP(target.Character)
                if trEnd then
                    local moved = H.flat(trEnd.Position - startPos).Magnitude
                    if moved > maxMoved then maxMoved = moved end
                    local sp = H.horizontalSpeed(trEnd)
                    if sp > maxSpeed then maxSpeed = sp end
                    if maxMoved >= need or maxSpeed >= minSpeed then
                        confirmed = true
                        break
                    end
                end
                local thEnd = H.getHum(target.Character)
                if not trEnd or not thEnd then
                    gone = "the target left or lost its character during the fling"
                    break
                end
                if thEnd.Health <= 0 then
                    gone = "the target died during the fling"
                    break
                end
                if os.clock() >= checkUntil then break end
                task.wait(0.05)
            end
            if gone then
                checkFailed = gone
            elseif not confirmed then
                checkFailed = string.format(
                    "the target did not move (%.1f of %.1f studs) and no speed change was seen in %.2f s. The fling failed: the target may be anchored, or player collisions may be off",
                    maxMoved, need, waitTime)
            else
                print(string.format(
                    "[FlingAIM] Fling check OK: %s moved %.0f studs, speed %.0f.",
                    target.Name, maxMoved, maxSpeed))
            end
        end
    end)

    -- Give my root part its old CanCollide back and my Humanoid control
    -- back (current character, even after STOP)
    local endHRP = H.getHRP(H.LocalPlayer.Character)
    if endHRP then
        local okRc, rcErr = pcall(function() endHRP.CanCollide = oldCanCollide end)
        if not okRc then warn("[FlingAIM] could not restore my root CanCollide:", rcErr) end
    end
    local endHum = H.getHum(H.LocalPlayer.Character)
    if endHum then
        local okRp, rpErr = pcall(function() endHum.PlatformStand = false end)
        if not okRp then warn("[FlingAIM] could not restore PlatformStand:", rpErr) end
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
    if checkFailed then
        warn("[FlingAIM] Fling check FAILED: " .. checkFailed)
        return false, checkFailed
    end
    return true
end

return { Fling = Fling }
