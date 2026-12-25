--[[
    Core/Compat.lua — compatibility check before the script runs
    Returns { Check = function() -> ok, reason }

    The script needs player-to-player collisions ON. It tests this by
    comparing my character's parts with another player's character:
      - at least one pair of parts must have CanCollide = true, AND
      - their collision groups must be allowed to collide.
    The collision group rules are read-only from a client, so they can
    be read here but not changed.
    If the check cannot run (for example, no other player is in the
    server), the script refuses to load.
]]
local ctx = ...

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local LocalPlayer = Players.LocalPlayer

-- True when two collision groups are allowed to collide.
-- Uses the current Workspace method first, then the older PhysicsService
-- method. If neither exists on this client, return false: the script
-- refuses to load instead of guessing.
local function groupsCollidable(partA, partB)
    local groupA = partA.CollisionGroup
    local groupB = partB.CollisionGroup

    local ok1, res1 = pcall(function()
        return workspace:CollisionGroupsAreCollidable(groupA, groupB)
    end)
    if ok1 and type(res1) == "boolean" then
        return res1
    end

    local ok2, res2 = pcall(function()
        return PhysicsService:CollisionGroupsAreCollidable(groupA, groupB)
    end)
    if ok2 and type(res2) == "boolean" then
        return res2
    end

    return false
end

local function partsOf(char)
    local list = {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(list, d)
        end
    end
    return list
end

-- True if any part of my character can physically hit any part of theirs
local function anyPairCollides(myChar, otherChar)
    local mine = partsOf(myChar)
    local theirs = partsOf(otherChar)
    if #mine == 0 or #theirs == 0 then
        return false
    end
    for _, a in ipairs(mine) do
        if a.CanCollide then
            for _, b in ipairs(theirs) do
                if b.CanCollide and groupsCollidable(a, b) then
                    return true
                end
            end
        end
    end
    return false
end

local function Check()
    local myChar = LocalPlayer.Character
    if not myChar or not myChar.Parent then
        return false, "my character is not loaded yet. Wait and run the loader again."
    end

    -- Wait a little for another player with a character
    local waitTime = ctx.Config.CompatWait or 3
    local deadline = os.clock() + waitTime
    local other = nil
    while true do
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character and p.Character.Parent then
                other = p
                break
            end
        end
        if other then break end
        if os.clock() >= deadline then break end
        task.wait(0.1)
    end

    if not other then
        return false, "no other player with a character to test (join a server with another player)"
    end

    if anyPairCollides(myChar, other.Character) then
        return true
    end

    return false, "player collisions are OFF or could not be checked (" .. other.Name .. "'s character cannot collide with mine)"
end

return { Check = Check }
