--[[
    Core/Shared.lua — shared helpers for all modules
    Loaded first by main.lua. Returns a helper table (ctx.Shared).
    No game actions happen here.
]]
local ctx = ...

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

local H = {}
H.Players = Players
H.RunService = RunService
H.LocalPlayer = LocalPlayer

local function getHRP(char)
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHum(char)
    return char and char:FindFirstChildWhichIsA("Humanoid")
end

function H.getHRP(char) return getHRP(char) end
function H.getHum(char) return getHum(char) end

function H.flat(v)
    return Vector3.new(v.X, 0, v.Z)
end

function H.safeUnit(v)
    local m = v.Magnitude
    if m < 1e-3 then return nil end
    return v / m
end

function H.setVel(part, lin, ang)
    pcall(function()
        part.AssemblyLinearVelocity = lin
        part.AssemblyAngularVelocity = ang
        part.Velocity = lin
        part.RotVelocity = ang
    end)
end

-- True when a humanoid is not standing on a floor
function H.isAirborne(hum, hrp)
    if not hum then return false end
    local okMat, mat = pcall(function() return hum.FloorMaterial end)
    if okMat and mat == Enum.Material.Air then return true end
    local okState, st = pcall(function() return hum:GetState() end)
    if okState and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping) then
        return true
    end
    return false
end

function H.findNearestTarget()
    local myHRP = getHRP(LocalPlayer.Character)
    if not myHRP then return nil end
    local best, bestDist = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local hrp = getHRP(p.Character)
            local hum = getHum(p.Character)
            if hrp and hum and hum.Health > 0 then
                local d = (H.flat(hrp.Position) - H.flat(myHRP.Position)).Magnitude
                if d < bestDist then
                    best, bestDist = p, d
                end
            end
        end
    end
    return best
end

function H.findTarget()
    local cfg = ctx.Config
    if cfg.Target ~= "Nearest" then
        local p = Players:FindFirstChild(cfg.Target)
        if p and p ~= LocalPlayer then
            return p
        end
    end
    return H.findNearestTarget()
end

-- True while any step (fling, slam, wall, sequence) is running
function H.isWorking()
    return ctx.State.active or ctx.State.busy
end

-- Stop any running step
function H.stop()
    ctx.State.active = false
end

-- Clear my velocity and humanoid state after a move loop
function H.clearMyState()
    local hrp = getHRP(LocalPlayer.Character)
    local hum = getHum(LocalPlayer.Character)
    if hrp then H.setVel(hrp, Vector3.zero, Vector3.zero) end
    if hum then
        pcall(function()
            hum.PlatformStand = false
            hum.Sit = false
        end)
    end
end

-- Check that I and the target have live characters.
-- Returns: myHRP, myHum, tHRP, tHum
-- On failure returns: nil, errorText
function H.checkPair(target)
    if not target or target == LocalPlayer then return nil, "bad target" end

    local tHRP = getHRP(target.Character)
    local tHum = getHum(target.Character)
    if not (tHRP and tHum) then return nil, "target has no character" end
    if tHum.Health <= 0 then return nil, "target is dead" end

    local myHRP = getHRP(LocalPlayer.Character)
    local myHum = getHum(LocalPlayer.Character)
    if not (myHRP and myHum) then return nil, "my character is missing" end
    if myHum.Health <= 0 then return nil, "I am dead" end

    return myHRP, myHum, tHRP, tHum
end

return H
