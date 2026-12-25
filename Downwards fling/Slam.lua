--[[
    Downwards fling/Slam.lua — PART 3: downwards slam
    Returns { Slam = function(target, gen) -> ok, err }
    gen = run ID from Core/Pipeline.lua (optional).
    I stand above the target and spike my velocity straight down.
    The target's client sees the hit and pushes the target down.
    The floor hit then cuts the target's momentum.
    Blocking call.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local RunService = H.RunService

local function Slam(target, gen)
    if state.active then return false, "already flinging" end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    gen = gen or H.beginRun()

    state.active = true
    state.target = target

    local ok, err = pcall(function()
        local flip = 1
        local deadline = os.clock() + Config.DownDuration

        while state.active and H.isCurrent(gen) and os.clock() < deadline do
            RunService.Heartbeat:Wait()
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

            -- 1) Stand directly above the target
            local above = tr.Position + Vector3.new(0, Config.DownOffset, 0)
            pcall(function()
                hrp.CFrame = CFrame.new(above)
            end)

            -- 2) Velocity spike straight DOWN only
            H.setVel(hrp,
                Vector3.new(0, -sLin, 0),
                Vector3.new(sAng * flip, sAng * flip, sAng * flip)
            )

            -- 3) Let physics run one step so the target takes the downward hit
            RunService.RenderStepped:Wait()

            -- 4) Glue back above the target and clear my velocity
            if state.active and H.isCurrent(gen) and os.clock() < deadline then
                local tr2 = H.getHRP(target.Character)
                if hrp.Parent and tr2 then
                    local above2 = tr2.Position + Vector3.new(0, Config.DownOffset, 0)
                    pcall(function()
                        hrp.CFrame = CFrame.new(above2)
                    end)
                    H.setVel(hrp, Vector3.zero, Vector3.zero)
                end
            end
        end
    end)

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
