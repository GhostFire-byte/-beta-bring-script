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
    if m ~= m or m == math.huge or m < 1e-3 then return nil end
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
    local ok, err = pcall(function()
        part.AssemblyLinearVelocity = lin
        part.AssemblyAngularVelocity = ang
    end)
    if ok then return end
    -- Older clients use the legacy names
    local okOld, errOld = pcall(function()
        part.Velocity = lin
        part.RotVelocity = ang
    end)
    if not okOld then
        warn("[FlingAIM] could not set velocity:", tostring(err), tostring(errOld))
    end
end

-- Horizontal speed of a part (studs/sec). Returns 0 when it cannot be read.
function H.horizontalSpeed(part)
    if not part then return 0 end
    local ok, v = pcall(function() return part.AssemblyLinearVelocity end)
    if not ok or typeof(v) ~= "Vector3" then
        ok, v = pcall(function() return part.Velocity end)
    end
    if not ok or typeof(v) ~= "Vector3" then return 0 end
    return H.flat(v).Magnitude
end

-- Extra wait (seconds) for the fling check and the mid-air check when the
-- network is slow. Uses the ping from Stats when it is available.
-- The extra wait is capped at 1 second. When the ping cannot be read,
-- it uses 0.25 seconds.
function H.lagExtra()
    local scale = (ctx.Config and ctx.Config.LagExtraScale) or 2
    local pingSec = nil
    local ok, ms = pcall(function()
        local Stats = game:GetService("Stats")
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(ms) == "number" and ms == ms and ms > 0 then
        pingSec = math.min(ms / 1000, 2)
    end
    if not pingSec then
        return 0.25
    end
    return math.min(pingSec * scale, 1.0)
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
    -- Fallback for remote players: cast a short ray down from the target.
    -- No floor hit = in the air. This works even when the remote humanoid
    -- state does not update on this client.
    if hrp then
        local ok, hit = pcall(function()
            local params = RaycastParams.new()
            local okType = pcall(function()
                params.FilterType = Enum.RaycastFilterType.Exclude
            end)
            if not okType then
                pcall(function()
                    params.FilterType = Enum.RaycastFilterType.Blacklist
                end)
            end
            local exclude = {}
            local myChar = LocalPlayer.Character
            if myChar then table.insert(exclude, myChar) end
            if hum.Parent then table.insert(exclude, hum.Parent) end
            params.FilterDescendantsInstances = exclude
            pcall(function() params.IgnoreWater = true end)
            return workspace:Raycast(hrp.Position, Vector3.new(0, -1, 0) * 5, params)
        end)
        if ok and not hit then return true end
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
                local d = (hrp.Position - myHRP.Position).Magnitude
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
    local wanted = tostring(cfg.Target)
    if wanted ~= "Nearest" then
        -- Exact name, but the case does not matter
        local wantLower = wanted:lower()
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Name:lower() == wantLower then
                return p
            end
        end
        warn("[FlingAIM] target '" .. wanted .. "' is not in this server. Using the nearest player.")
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

-- Guard for whole sequences: a direct API call must not start while a
-- sequence (Core/Pipeline.lua) is busy. The sequence passes its own
-- run ID (state.busyGen), so its own steps are allowed.
-- Returns nil when allowed, or an error text when refused.
function H.guardBusy(gen)
    local st = ctx.State
    if st.busy and gen ~= st.busyGen then
        return "already busy (press STOP first)"
    end
    return nil
end

-- Stop everything now: running loops, steps that have not started yet,
-- and the wall (inputs and collision come back at once)
function H.stop()
    local st = ctx.State
    st.active = false
    st.busy = false
    st.busyGen = nil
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
    local okPlayer, isPlayer = pcall(function() return target:IsA("Player") end)
    if not okPlayer or not isPlayer then return nil, "target is not a player" end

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
