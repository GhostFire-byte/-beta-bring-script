--[[
    block/Wall.lua — PART 4: wall
    Returns { Wall = function(target, gen) -> ok, err, reason }
    gen = run ID from Core/Pipeline.lua (optional).
    While the wall is on:
      - My X/Z are locked at my saved point + WallOffset (behind it,
        away from the target), so the wall face sits on the saved point.
      - My Y follows the target's Y (WallFollowY).
      - My root part becomes a box: WallWidth x WallHeight x WallDepth.
      - My movement and jump inputs are ignored (keyboard and mouse).
        The script itself still moves me as the wall.
    The wall turns off when the target slows down, dies, leaves,
    when WallMaxTime ends, or when STOP is pressed.
    Blocking call.
]]
local ctx = ...

local H = ctx.Shared
local Config = ctx.Config
local state = ctx.State
local RunService = H.RunService
local ContextActionService = game:GetService("ContextActionService")

local WALL_ACTION = "FlingAIM_WallInput"
local INPUT_ACTIONS = {
    Enum.PlayerActions.CharacterForward,
    Enum.PlayerActions.CharacterBackward,
    Enum.PlayerActions.CharacterLeft,
    Enum.PlayerActions.CharacterRight,
    Enum.PlayerActions.CharacterJump,
}

local function sinkInput()
    return Enum.ContextActionResult.Sink
end

local function lockMyInput(hum)
    local old = {
        WalkSpeed = nil,
        JumpPower = nil,
        JumpHeight = nil,
        UseJumpPower = nil,
        PlatformStand = nil,
    }
    if hum then
        pcall(function()
            old.WalkSpeed = hum.WalkSpeed
            old.JumpPower = hum.JumpPower
            old.JumpHeight = hum.JumpHeight
            old.UseJumpPower = hum.UseJumpPower
            old.PlatformStand = hum.PlatformStand
            hum.WalkSpeed = 0
            hum.JumpPower = 0
            hum.JumpHeight = 0
            hum.PlatformStand = true
        end)
    end
    pcall(function()
        ContextActionService:BindActionAtPriority(
            WALL_ACTION,
            sinkInput,
            false,
            Enum.ContextActionPriority.High.Value,
            table.unpack(INPUT_ACTIONS)
        )
    end)
    return old
end

local function unlockMyInput(hum, old, restoreValues)
    pcall(function()
        ContextActionService:UnbindAction(WALL_ACTION)
    end)
    if hum and old and restoreValues then
        pcall(function()
            if old.WalkSpeed ~= nil then hum.WalkSpeed = old.WalkSpeed end
            if old.JumpPower ~= nil then hum.JumpPower = old.JumpPower end
            if old.JumpHeight ~= nil then hum.JumpHeight = old.JumpHeight end
            if old.UseJumpPower ~= nil then hum.UseJumpPower = old.UseJumpPower end
            if old.PlatformStand ~= nil then hum.PlatformStand = old.PlatformStand end
        end)
    end
end

local function Wall(target, gen)
    if state.active then return false, "already active" end
    local busyErr = H.guardBusy(gen)
    if busyErr then return false, busyErr end

    local myHRP, myHum, tHRP, tHum = H.checkPair(target)
    if not myHRP then return false, myHum end

    gen = gen or H.beginRun()
    if not H.isCurrent(gen) then return false, "stopped" end

    local origin = state.origin
    if not origin then return false, "no saved point (run bring first)" end

    -- Direction the target is travelling: from the target to my saved point
    local dir = H.safeUnit(H.flat(origin - tHRP.Position))
        or H.safeUnit(H.flat(myHRP.CFrame.LookVector))
        or Vector3.new(1, 0, 0)

    -- Wall center: slightly behind my saved point (away from the target)
    local wallXZ = H.flat(origin) + dir * Config.WallOffset

    -- Remember my normal values so I get my body back when the wall ends
    local myChar = H.LocalPlayer.Character
    local originalSize = myHRP.Size
    local originalCanCollide = myHRP.CanCollide
    local oldInput = lockMyInput(myHum)

    -- Puts my body size, collision and inputs back. Safe to call more
    -- than once. H.stop() and cleanup call it at once, even mid-loop.
    -- On a respawn, the saved values belong to the old character, so they
    -- are not put on the new one.
    local restored = false
    local function restore()
        if restored then return end
        restored = true
        if state.wallRestoreFn == restore then
            state.wallRestoreFn = nil
        end
        local char = H.LocalPlayer.Character
        local sameChar = (char ~= nil and char == myChar)
        local rHRP = H.getHRP(char)
        local rHum = H.getHum(char)
        if rHRP then
            if sameChar then
                pcall(function() rHRP.Size = originalSize end)
                pcall(function() rHRP.CanCollide = originalCanCollide end)
            end
            H.setVel(rHRP, Vector3.zero, Vector3.zero)
        end
        unlockMyInput(rHum, oldInput, sameChar)
    end
    state.wallRestoreFn = restore

    pcall(function()
        myHRP.Size = Vector3.new(Config.WallWidth, Config.WallHeight, Config.WallDepth)
        myHRP.CanCollide = true
    end)

    state.active = true
    state.wallOn = true
    state.target = target

    print(string.format(
        "[FlingAIM] Step 6/6: Wall ON at (%.1f, %.1f, %.1f). Holding X/Z, following %s's Y. Size %g x %g x %g. Inputs locked.",
        wallXZ.X, wallXZ.Y, wallXZ.Z, target.Name,
        Config.WallWidth, Config.WallHeight, Config.WallDepth))
    print("[FlingAIM] Wall note: the wall hitbox only shows on my screen. Other players still see and hit my normal body.")

    local okCall, reason = pcall(function()
        local deadline = os.clock() + Config.WallMaxTime
        local slowSince = nil
        local why = "stopped by user"

        while state.active and H.isCurrent(gen) do
            RunService.Heartbeat:Wait()
            -- STOP may have happened during the wait: do nothing more.
            -- Without this, the wall would re-apply its size after STOP
            -- restored the body.
            if not (state.active and H.isCurrent(gen)) then break end

            local hrp = H.getHRP(H.LocalPlayer.Character)
            local hum = H.getHum(H.LocalPlayer.Character)
            if not (hrp and hum) or hum.Health <= 0 then
                why = "my character is gone or I died"
                break
            end

            local tr = H.getHRP(target.Character)
            local th = H.getHum(target.Character)
            if not tr or not th then
                why = "target left or lost its character"
                break
            end
            if th.Health <= 0 then
                why = "target died"
                break
            end

            if os.clock() > deadline then
                why = "time limit"
                break
            end

            -- Keep the wall size and collision (a game script may reset them)
            local wantSize = Vector3.new(Config.WallWidth, Config.WallHeight, Config.WallDepth)
            if hrp.Size ~= wantSize then
                pcall(function() hrp.Size = wantSize end)
            end
            if not hrp.CanCollide then
                pcall(function() hrp.CanCollide = true end)
            end

            -- 1) Freeze X/Z on the wall line, follow the target's Y
            local y = Config.WallFollowY and tr.Position.Y or origin.Y
            local wallPos = Vector3.new(wallXZ.X, y, wallXZ.Z)

            -- 2) Face the approaching target (level look, no tilt)
            local look = H.flat(tr.Position)
            if (look - wallXZ).Magnitude < 1e-3 then
                look = wallXZ - dir
            end
            pcall(function()
                hrp.CFrame = CFrame.lookAt(wallPos, Vector3.new(look.X, wallPos.Y, look.Z))
            end)

            -- 3) Zero my own velocity so physics does not move me
            H.setVel(hrp, Vector3.zero, Vector3.zero)

            -- 4) Turn off when the target has slowed down for a moment
            local speed = H.flat(tr.AssemblyLinearVelocity).Magnitude
            if speed < Config.WallSlowSpeed then
                if slowSince == nil then slowSince = os.clock() end
                if os.clock() - slowSince >= Config.WallSlowTime then
                    why = "target slowed down"
                    break
                end
            else
                slowSince = nil
            end
        end

        return why
    end)

    if H.isCurrent(gen) then
        state.active = false
    end
    state.wallOn = false

    -- Give my body and my inputs back (no-op if STOP already did it)
    restore()

    if not okCall then
        warn("[FlingAIM] wall error:", reason)
        return false, tostring(reason), "error"
    end
    print("[FlingAIM] Wall OFF: " .. tostring(reason) .. ". Size and inputs restored.")
    if not H.isCurrent(gen) then
        return false, "stopped", "stopped"
    end
    return true, nil, reason
end

return { Wall = Wall }
