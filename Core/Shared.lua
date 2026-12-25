--[[
    Core/Shared.lua — shared helpers for all modules
    Loaded by gui.lua before the other core modules.
    Returns a helper table (ctx.Shared).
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

-- Exact half-size of a part along a direction, using the part's rotation
function H.halfExtentAlong(part, dir)
    local sz = part.Size
    local m = dir.Magnitude
    if m < 1e-6 then return (sz.X + sz.Y + sz.Z) / 6 end
    local u = dir / m
    local cf = part.CFrame
    return 0.5 * (
        math.abs(u:Dot(cf.RightVector)) * sz.X +
        math.abs(u:Dot(cf.UpVector)) * sz.Y +
        math.abs(u:Dot(cf.LookVector)) * sz.Z
    )
end

-- Center-to-center distance behind the target so my root part's front
-- face touches the target's root part face along dir. I face the target
-- (CFrame.lookAt), so my depth (Z) faces it. A small overlap
-- (Config.ContactOverlap) keeps the two parts in contact from the first
-- physics step, so the hit lands on my center body.
function H.contactBehind(myHRP, tr, dir)
    local overlap = ctx.Config.ContactOverlap or 0.1
    local myHalf = myHRP.Size.Z * 0.5
    return myHalf + H.halfExtentAlong(tr, dir) - overlap
end

-- Center-to-center distance above the target so my root part's bottom
-- face touches the target's root part top face. I stand upright
-- (CFrame.new), so my height (Y) faces down. The target may be tilted.
function H.contactAbove(myHRP, tr)
    local overlap = ctx.Config.ContactOverlap or 0.1
    local myHalf = myHRP.Size.Y * 0.5
    return myHalf + H.halfExtentAlong(tr, Vector3.new(0, 1, 0)) - overlap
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

-- Start a new run. Returns the run ID.
-- A newer run or STOP makes older run IDs out of date.
function H.beginRun()
    local st = ctx.State
    st.stopGen = (st.stopGen or 0) + 1
    return st.stopGen
end

-- True when the run ID is still the newest one (not stopped or replaced)
function H.isCurrent(gen)
    if gen == nil then return true end
    return ctx.State.stopGen == gen
end

-- Stop everything now: running loops, steps that have not started yet,
-- and the wall (body size and inputs come back at once)
function H.stop()
    local st = ctx.State
    st.active = false
    st.busy = false
    st.stopGen = (st.stopGen or 0) + 1
    if st.wallRestoreFn then
        local fn = st.wallRestoreFn
        st.wallRestoreFn = nil
        pcall(fn)
    end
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

-- Heuristic space check: true when the target has enough open space
-- around it. Casts rays right, left, forward, back and up from the
-- target. If 3 or more hit something close, there is probably no room.
function H.checkSpace(target)
    local tr = getHRP(target.Character)
    if not tr then return false, "target has no character" end

    local dist = ctx.Config.SpaceCheckDistance or 24
    local exclude = {}
    if LocalPlayer.Character then table.insert(exclude, LocalPlayer.Character) end
    if target.Character then table.insert(exclude, target.Character) end

    local params = RaycastParams.new()
    local okType = pcall(function()
        params.FilterType = Enum.RaycastFilterType.Exclude
    end)
    if not okType then
        pcall(function()
            params.FilterType = Enum.RaycastFilterType.Blacklist
        end)
    end
    params.FilterDescendantsInstances = exclude
    pcall(function() params.IgnoreWater = true end)

    local dirs = {
        Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
        Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
        Vector3.new(0, 1, 0),
    }
    local blocked = 0
    for _, d in ipairs(dirs) do
        local ok, hit = pcall(function() return workspace:Raycast(tr.Position, d * dist, params) end)
        if ok and hit then blocked = blocked + 1 end
    end

    if blocked >= 3 then
        return false, "there is not enough open space around " .. target.Name .. " (walls or a roof are close)"
    end
    return true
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
