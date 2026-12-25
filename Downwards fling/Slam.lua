--[[
    Downwards fling/Slam.lua — PART 3: downwards slam
    Returns { Slam = function(target, gen) -> ok, err }
    gen = run ID from Core/Pipeline.lua (optional).
    I stand centered above the target and spike my velocity straight down.
    The target's client sees the hit and pushes the target down.
    The floor hit then cuts the target's momentum.
    Blocking call.

    Timing (same as Core/Engine.lua):
      PreSimulation/Stepped (before physics) -> I stand above the target
      and set my velocity. Physics runs. Heartbeat (after physics) -> I
      glue back above the target and clear my velocity.

    Hit:
      My root part's CanCollide is on. I stand directly above the
      target's root part at the distance where the two root parts touch
      (H.contactAbove), so the hit lands on my center body, straight down.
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

local function Slam(target, gen)
    if state.active then return false, "already flinging" end
    local busyErr = H.guardBusy(gen)
    if busyErr then return false, busyErr end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    gen = gen or H.beginRun()
    if not H.isCurrent(gen) then return false, "stopped" end

    state.active = true
    state.target = target

    -- Keep my root part collidable so the target hits my center body,
    -- and turn off my Humanoid controller forces so they do not fight
    -- my CFrame and velocity. Both come back when the run ends.
    local oldCanCollide = myHRP.CanCollide
    pcall(function() myHRP.CanCollide = true end)
    pcall(function() myHum.PlatformStand = true end)

    local ok, err = pcall(function()
        local flip = 1
        local deadline = os.clock() + Config.DownDuration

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

            local sLin = Config.DownSpeed * Config.Power
            local sAng = Config.DownSpinSpeed * Config.Power
            flip = -flip

            -- 1) Stand centered directly above the target: my root
            --    part's bottom face touches its root part's top face.
            local above = tr.Position + Vector3.new(0, H.contactAbove(hrp, tr), 0)
            pcall(function()
                hrp.CFrame = CFrame.new(above)
            end)

            -- 2) Velocity spike straight DOWN only.
            --    The physics step of this frame uses this velocity.
            H.setVel(hrp,
                Vector3.new(0, -sLin, 0),
                Vector3.new(sAng * flip, sAng * flip, sAng * flip)
            )

            -- 3) Heartbeat fires AFTER the physics step: the target has
            --    now taken the downward hit.
            RunService.Heartbeat:Wait()

            -- 4) Glue back above the target and clear my velocity.
            --    Always clear my velocity, even after STOP.
            local stillOn = state.active and H.isCurrent(gen) and os.clock() < deadline
            local hrpNow = H.getHRP(H.LocalPlayer.Character)
            if hrpNow then
                if stillOn then
                    local tr2 = H.getHRP(target.Character)
                    if tr2 then
                        local above2 = tr2.Position + Vector3.new(0, H.contactAbove(hrpNow, tr2), 0)
                        pcall(function()
                            hrpNow.CFrame = CFrame.new(above2)
                        end)
                    end
                end
                H.setVel(hrpNow, Vector3.zero, Vector3.zero)
            end
            if not stillOn then break end
        end
    end)

    -- Give my root part its old CanCollide back and my Humanoid control
    -- back (current character, even after STOP)
    local endHRP = H.getHRP(H.LocalPlayer.Character)
    if endHRP then
        pcall(function() endHRP.CanCollide = oldCanCollide end)
    end
    local endHum = H.getHum(H.LocalPlayer.Character)
    if endHum then
        pcall(function() endHum.PlatformStand = false end)
    end

    if H.isCurrent(gen) then
        state.active = false
        H.clearMyState()
    end

    if not ok then
        warn("[FlingAIM] slam error:", err)
        return false, tostring(err)
    end
    if not H.isCurrent(gen) then return false, "stopped" end
    return true
end

return { Slam = Slam }
