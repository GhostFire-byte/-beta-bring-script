--[[
    Core/Engine.lua — PART 1: directional fling engine
    Returns { Fling = function(target, aimPoint, direction) -> ok, err }
    The target is pushed from its position toward aimPoint (or along
    a fixed direction). Blocking call.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local RunService = H.RunService

local function Fling(target, aimPoint, direction)
    if state.active then return false, "already flinging" end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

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

    local aimPos = aimPoint
    local lastDir = fixedDir

    local ok, err = pcall(function()
        local flip = 1
        local deadline = os.clock() + Config.Duration

        while state.active and os.clock() < deadline do
            RunService.Heartbeat:Wait()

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

            local sLin = Config.SpikeSpeed * Config.Power
            local sAng = Config.SpinSpeed * Config.Power
            flip = -flip

            -- 1) Stand just behind the target (opposite the aim point), facing it
            local behind = tr.Position - dir * Config.ContactOffset
            pcall(function()
                hrp.CFrame = CFrame.lookAt(behind, behind + dir)
            end)

            -- 2) Velocity spike ALONG the aim direction only
            H.setVel(hrp,
                dir * sLin,
                Vector3.new(sAng * flip, sAng * flip, sAng * flip)
            )

            -- 3) Let physics run one step so the target takes the momentum
            RunService.RenderStepped:Wait()

            -- 4) Glue back behind the target and clear my velocity
            if state.active and os.clock() < deadline then
                local tr2 = H.getHRP(target.Character)
                if hrp.Parent and tr2 then
                    local back = tr2.Position - dir * Config.ContactOffset
                    pcall(function()
                        hrp.CFrame = CFrame.lookAt(back, back + dir)
                    end)
                    H.setVel(hrp, Vector3.zero, Vector3.zero)
                end
            end
        end
    end)

    state.active = false
    H.clearMyState()

    if not ok then
        warn("[FlingAIM] fling error:", err)
        return false, tostring(err)
    end
    return true
end

return { Fling = Fling }
