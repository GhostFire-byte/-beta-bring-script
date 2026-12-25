--[[
    gui.lua — FLING AIM entry point (loaded by loader.lua)
    ═══════════════════════════════════════════════════════════════
    Order:
      loader.lua -> gui.lua
        -> Core/Config.lua            settings + state
        -> Core/Compat.lua            compatibility check (player collisions)
        -> Core/Shared.lua            shared helpers
        -> Core/Engine.lua            Part 1: directional fling
        -> Aim/Bring.lua              Part 2: aim + bring
        -> Downwards fling/Slam.lua   Part 3: downwards slam
        -> block/Wall.lua             Part 4: wall
        -> Core/Pipeline.lua          BringAndSlam + Auto
        -> GUI built here and connected to the engine

    If the compatibility check fails, gui.lua refuses to load: no
    panel, no engine. It prints the reason in the console.

    Buttons:  BRING = steps 1 to 5 (bring + slam, no wall),
              AUTO = steps 1 to 6 (same as BRING, then the wall),
              STOP  = stop now (stops the rest of the sequence too),
              MAX POWER (Beta) = off by default
    There are no hotkeys. Use the GUI buttons only.
]]

local BASE = ...
if type(BASE) ~= "string" or BASE == "" then
    warn("[FlingAIM] gui.lua needs the base URL. Run loader.lua instead.")
    return false
end

-- Re-execute guard: if an older copy is still loaded, clean it up first
if _G.FlingAIM_Cleanup or _G.FlingGUI_Cleanup then
    print("[FlingAIM] An old copy is still loaded. Cleaning it up first...")
    if _G.FlingAIM_Cleanup then pcall(_G.FlingAIM_Cleanup) end
    if _G.FlingGUI_Cleanup then pcall(_G.FlingGUI_Cleanup) end
end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local ctx = {
    BaseUrl = BASE,
    API = {},
}

-- ═══════════════════════════════════════════════════════════════
-- MODULE LOADER
-- ═══════════════════════════════════════════════════════════════
local function loadModule(path)
    local url = BASE .. path
    local source = game:HttpGet(url)
    local chunk, err = loadstring(source)
    if not chunk then
        return nil, "bad code in " .. path .. ": " .. tostring(err)
    end
    local ok, result = pcall(chunk, ctx)
    if not ok then
        return nil, "error in " .. path .. ": " .. tostring(result)
    end
    return result
end

local function addApi(api)
    for k, v in pairs(api) do
        ctx.API[k] = v
    end
    return true
end

-- 1) Config + state
local okCfg, cfgMod = pcall(function() return assert(loadModule("Core/Config.lua")) end)
if not okCfg then
    warn("[FlingAIM] could not load Core/Config.lua: " .. tostring(cfgMod))
    return false
end
ctx.Config = cfgMod.Config
ctx.State = cfgMod.State

local Config = ctx.Config
local state = ctx.State

-- 2) Compatibility check: player collisions must be ON
local okCompat, compatMod = pcall(function() return assert(loadModule("Core/Compat.lua")) end)
if not okCompat then
    warn("[FlingAIM] could not load Core/Compat.lua: " .. tostring(compatMod))
    return false
end

print("[FlingAIM] Checking compatibility (player collisions)...")
local compatOk, compatReason = compatMod.Check()
if not compatOk then
    warn("[FlingAIM] REFUSED TO LOAD: " .. tostring(compatReason))
    warn("[FlingAIM] This script needs player-to-player collisions ON. Nothing was started.")
    return false
end
print("[FlingAIM] Compatibility OK: player collisions are ON.")

-- 3) Core modules
local okMods, modErr = pcall(function()
    ctx.Shared = assert(loadModule("Core/Shared.lua"))
    assert(addApi(assert(loadModule("Core/Engine.lua"))))
    assert(addApi(assert(loadModule("Aim/Bring.lua"))))
    assert(addApi(assert(loadModule("Downwards%20fling/Slam.lua"))))
    assert(addApi(assert(loadModule("block/Wall.lua"))))
    assert(addApi(assert(loadModule("Core/Pipeline.lua"))))
end)
if not okMods then
    warn("[FlingAIM] module load failed: " .. tostring(modErr))
    return false
end

local H = ctx.Shared
local API = ctx.API

-- ═══════════════════════════════════════════════════════════════
-- GUI
-- ═══════════════════════════════════════════════════════════════
local WARN_TEXT = "Warning: not 100% accurate. Use it on a big floor, preferably with walls."

local selected = nil -- selected Player, or nil
local guiConnections = {}

local gui = Instance.new("ScreenGui")
gui.Name = "FlingGUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.new(0, 300, 0, 308)
panel.Position = UDim2.new(0, 20, 0, 20)
panel.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
panel.BorderSizePixel = 0
panel.Active = true
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel

-- Drag the panel with the mouse or a touch (panel.Draggable is deprecated)
local dragging = false
local dragStart = nil
local dragStartPos = nil
table.insert(guiConnections, panel.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        dragStartPos = panel.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end))
table.insert(guiConnections, UserInputService.InputChanged:Connect(function(input)
    if not dragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(
            dragStartPos.X.Scale, dragStartPos.X.Offset + delta.X,
            dragStartPos.Y.Scale, dragStartPos.Y.Offset + delta.Y
        )
    end
end))

local function addLabel(text, y, height, color, bold)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, height)
    lbl.Position = UDim2.new(0, 10, 0, y)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = color or Color3.fromRGB(200, 210, 220)
    lbl.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.TextWrapped = true
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.Parent = panel
    return lbl
end

local function addButton(text, y, height, bg, click)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, height)
    btn.Position = UDim2.new(0, 10, 0, y)
    btn.BackgroundColor3 = bg
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Text = text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = panel
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn
    if click then
        btn.MouseButton1Click:Connect(click)
    end
    return btn
end

addLabel("FLING AIM", 10, 24, Color3.fromRGB(255, 90, 90), true)

local dropdownBtn = addButton("Player: None  (click to select)", 40, 32, Color3.fromRGB(40, 45, 55))

local statusLabel = addLabel("Select a player to start.", 240, 36, Color3.fromRGB(150, 160, 175))

local function setStatus(text)
    statusLabel.Text = text
end

-- Player list (dropdown)
local listFrame = Instance.new("ScrollingFrame")
listFrame.Name = "PlayerList"
listFrame.Size = UDim2.new(1, -20, 0, 160)
listFrame.Position = UDim2.new(0, 10, 0, 74)
listFrame.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Visible = false
listFrame.ZIndex = 10
listFrame.Parent = panel
local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 6)
listCorner.Parent = listFrame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 2)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = listFrame

local function refreshList()
    for _, child in ipairs(listFrame:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    local others = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            table.insert(others, p)
        end
    end
    table.sort(others, function(a, b) return a.Name:lower() < b.Name:lower() end)

    if #others == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size = UDim2.new(1, -8, 0, 26)
        empty.LayoutOrder = 0
        empty.BackgroundTransparency = 1
        empty.Text = "No other players in this server."
        empty.TextColor3 = Color3.fromRGB(150, 160, 175)
        empty.Font = Enum.Font.Gotham
        empty.TextSize = 11
        empty.Parent = listFrame
        return
    end

    local order = 0
    for _, p in ipairs(others) do
        order = order + 1
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -8, 0, 28)
        btn.LayoutOrder = order
        btn.BackgroundColor3 = (selected == p) and Color3.fromRGB(60, 180, 110) or Color3.fromRGB(35, 40, 50)
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 12
        btn.TextXAlignment = Enum.TextXAlignment.Left
        local label = p.Name
        if p.DisplayName and p.DisplayName ~= "" and p.DisplayName ~= p.Name then
            label = label .. "  (" .. p.DisplayName .. ")"
        end
        btn.Text = "  " .. label
        btn.Parent = listFrame
        btn.MouseButton1Click:Connect(function()
            selected = p
            dropdownBtn.Text = "Player: " .. p.Name .. "  (click to change)"
            listFrame.Visible = false
            setStatus("Selected " .. p.Name .. ". BRING = bring + slam. AUTO = bring + slam + wall.")
        end)
    end
end

dropdownBtn.MouseButton1Click:Connect(function()
    if listFrame.Visible then
        listFrame.Visible = false
    else
        refreshList()
        listFrame.Visible = true
    end
end)

local guiApi = {
    OnBring = nil,
    OnAuto = nil,
    GetSelected = function() return selected end,
    SetStatus = setStatus,
    Refresh = refreshList,
}

-- BRING button: steps 1 to 5 (bring + slam, no wall)
local bringBtn = addButton("BRING + SLAM (no wall)", 82, 38, Color3.fromRGB(200, 60, 60), function()
    if not selected then
        setStatus("Select a player first.")
        return
    end
    if guiApi.OnBring then
        guiApi.OnBring(selected)
    end
end)

-- AUTO button: steps 1 to 6 (bring + slam + wall)
local autoBtn = addButton("AUTO: BRING + SLAM + WALL", 126, 38, Color3.fromRGB(60, 150, 100), function()
    if not selected then
        setStatus("Select a player first.")
        return
    end
    if guiApi.OnAuto then
        guiApi.OnAuto(selected)
    end
end)
autoBtn.TextWrapped = true
autoBtn.TextSize = 12

-- STOP button
addButton("STOP", 170, 30, Color3.fromRGB(85, 65, 40), function()
    H.stop()
    setStatus("Stopped.")
end)

-- MAX power (Beta) toggle: OFF by default
local MAX_TEXT_ON = "MAX POWER (Beta): ON  (click to turn off)"
local MAX_TEXT_OFF = "MAX POWER (Beta): OFF  (click to turn on)"
local maxBtn
local function refreshMaxButton()
    if not maxBtn then return end
    if Config.MaxPowerBeta then
        maxBtn.Text = MAX_TEXT_ON
        maxBtn.BackgroundColor3 = Color3.fromRGB(175, 105, 30)
    else
        maxBtn.Text = MAX_TEXT_OFF
        maxBtn.BackgroundColor3 = Color3.fromRGB(55, 50, 45)
    end
end
maxBtn = addButton(MAX_TEXT_OFF, 206, 28, Color3.fromRGB(55, 50, 45), function()
    Config.MaxPowerBeta = not Config.MaxPowerBeta
    refreshMaxButton()
    if Config.MaxPowerBeta then
        setStatus("MAX power (Beta) ON: flings can force the target through solid objects.")
    else
        setStatus("MAX power (Beta) OFF.")
    end
end)
refreshMaxButton()

-- Hover warning on the BRING button
local tooltip = Instance.new("Frame")
tooltip.Name = "WarningTooltip"
tooltip.Size = UDim2.new(1, -20, 0, 36)
tooltip.Position = UDim2.new(0, 10, 0, 240)
tooltip.BackgroundColor3 = Color3.fromRGB(90, 70, 25)
tooltip.BorderSizePixel = 0
tooltip.Visible = false
tooltip.ZIndex = 20
tooltip.Parent = panel
local tooltipCorner = Instance.new("UICorner")
tooltipCorner.CornerRadius = UDim.new(0, 6)
tooltipCorner.Parent = tooltip

local tooltipText = Instance.new("TextLabel")
tooltipText.Size = UDim2.new(1, -12, 1, -8)
tooltipText.Position = UDim2.new(0, 6, 0, 4)
tooltipText.BackgroundTransparency = 1
tooltipText.Text = WARN_TEXT
tooltipText.TextColor3 = Color3.fromRGB(255, 225, 140)
tooltipText.Font = Enum.Font.Gotham
tooltipText.TextSize = 11
tooltipText.TextWrapped = true
tooltipText.ZIndex = 21
tooltipText.Parent = tooltip

bringBtn.MouseEnter:Connect(function() tooltip.Visible = true end)
bringBtn.MouseLeave:Connect(function() tooltip.Visible = false end)

addLabel("Hover BRING for a warning.", 280, 20, Color3.fromRGB(110, 120, 135))

-- Ask dialog: shows a warning and buttons. Used before a run starts.
local dialog = Instance.new("Frame")
dialog.Name = "AskDialog"
dialog.Size = UDim2.new(1, 0, 1, 0)
dialog.Position = UDim2.new(0, 0, 0, 0)
dialog.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
dialog.BorderSizePixel = 0
dialog.Visible = false
dialog.ZIndex = 100
dialog.Parent = panel
local dialogCorner = Instance.new("UICorner")
dialogCorner.CornerRadius = UDim.new(0, 8)
dialogCorner.Parent = dialog

local dialogText = Instance.new("TextLabel")
dialogText.Size = UDim2.new(1, -20, 0, 120)
dialogText.Position = UDim2.new(0, 10, 0, 10)
dialogText.BackgroundTransparency = 1
dialogText.TextColor3 = Color3.fromRGB(255, 225, 140)
dialogText.Font = Enum.Font.Gotham
dialogText.TextSize = 11
dialogText.TextWrapped = true
dialogText.TextXAlignment = Enum.TextXAlignment.Left
dialogText.TextYAlignment = Enum.TextYAlignment.Top
dialogText.ZIndex = 101
dialogText.Parent = dialog

local dialogButtons = {}

local function hideDialog()
    dialog.Visible = false
    for i = 1, #dialogButtons do
        dialogButtons[i]:Destroy()
    end
    dialogButtons = {}
end

local function showDialog(text, buttons)
    hideDialog()
    dialogText.Text = text
    local y = 136
    for order, b in ipairs(buttons) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -20, 0, 36)
        btn.Position = UDim2.new(0, 10, 0, y)
        btn.BackgroundColor3 = b.color or Color3.fromRGB(60, 65, 75)
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 12
        btn.Text = b.text
        btn.TextWrapped = true
        btn.ZIndex = 101
        btn.Parent = dialog
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 6)
        c.Parent = btn
        btn.MouseButton1Click:Connect(function()
            if b.onClick then b.onClick() end
        end)
        dialogButtons[order] = btn
        y = y + 40
    end
    dialog.Visible = true
end

guiConnections.playerRemoving = Players.PlayerRemoving:Connect(function(p)
    if state.target == p then state.target = nil end
    if p == selected then
        selected = nil
        dropdownBtn.Text = "Player: None  (click to select)"
        setStatus("The selected player left. Select another player.")
    end
end)

_G.FlingGUI = guiApi

-- ═══════════════════════════════════════════════════════════════
-- CONNECT GUI AND KEYS TO THE ENGINE
-- ═══════════════════════════════════════════════════════════════
local connections = {}

local function stopAll()
    -- Stops running loops, steps that have not started yet, and the wall
    H.stop()
end

local function guiSetStatus(text)
    if guiApi and guiApi.SetStatus then guiApi.SetStatus(text) end
end

local function guiRun(player, mode)
    if not player then return end
    if H.isWorking() then
        guiSetStatus("Already working. Press STOP first.")
        return
    end
    task.spawn(function()
        local name = player.Name
        local ok, err
        if mode == "auto" then
            ok, err = API.Auto(player)
            if H.isWorking() then return end -- a newer run owns the status now
            if ok then
                print("[FlingAIM] AUTO finished for " .. name)
                guiSetStatus("AUTO finished for " .. name .. ".")
            elseif tostring(err) == "stopped" then
                guiSetStatus("Stopped.")
            else
                warn("[FlingAIM] AUTO failed: " .. tostring(err))
                guiSetStatus("AUTO failed: " .. tostring(err))
            end
        else
            local note
            ok, err, note = API.BringAndSlam(player)
            if H.isWorking() then return end
            if ok then
                print("[FlingAIM] BRING finished for " .. name)
                if note then
                    guiSetStatus("BRING finished for " .. name .. " (" .. tostring(note) .. ").")
                else
                    guiSetStatus("BRING finished for " .. name .. ".")
                end
            elseif tostring(err) == "stopped" then
                guiSetStatus("Stopped.")
            else
                warn("[FlingAIM] BRING failed: " .. tostring(err))
                guiSetStatus("BRING failed: " .. tostring(err))
            end
        end
    end)
end

local function performRun(player, mode)
    if mode == "auto" then
        setStatus("AUTO: working on " .. player.Name .. "...")
    else
        setStatus("BRING: working on " .. player.Name .. "...")
    end
    guiRun(player, mode)
end

-- Open space check: warn, then ask before the run starts
local function continueAfterSpaceCheck(player, mode)
    if Config.SpaceCheck then
        local okSpace, spaceReason = H.checkSpace(player)
        if not okSpace then
            if Config.MaxPowerBeta then
                showDialog(
                    "Warning: " .. tostring(spaceReason) .. ".\nMAX power (Beta) is already ON. Continue?",
                    {
                        { text = "Continue", color = Color3.fromRGB(60, 150, 100), onClick = function()
                            hideDialog()
                            performRun(player, mode)
                        end },
                        { text = "Cancel", color = Color3.fromRGB(70, 75, 85), onClick = function()
                            hideDialog()
                            setStatus("Cancelled.")
                        end },
                    })
            else
                showDialog(
                    "Warning: " .. tostring(spaceReason) .. ".\nThe fling may not work well here.\nDo you want to change fling power to MAX (Beta)? MAX flings the target so fast that it can force them through solid objects.",
                    {
                        { text = "Use MAX power (Beta)", color = Color3.fromRGB(180, 110, 35), onClick = function()
                            Config.MaxPowerBeta = true
                            refreshMaxButton()
                            hideDialog()
                            setStatus("MAX power (Beta) is ON.")
                            performRun(player, mode)
                        end },
                        { text = "Continue with normal power", color = Color3.fromRGB(60, 150, 100), onClick = function()
                            hideDialog()
                            performRun(player, mode)
                        end },
                        { text = "Cancel", color = Color3.fromRGB(70, 75, 85), onClick = function()
                            hideDialog()
                            setStatus("Cancelled.")
                        end },
                    })
            end
            return
        end
    end
    performRun(player, mode)
end

-- Checks before a run: target valid, not too far away, then open space
local function requestRun(player, mode)
    if not player then return end
    if H.isWorking() then
        setStatus("Already working. Press STOP first.")
        return
    end

    local myHRP, myHum, tHRP = H.checkPair(player)
    if not myHRP then
        setStatus("Cannot start: " .. tostring(myHum))
        return
    end

    local distance = (H.flat(tHRP.Position) - H.flat(myHRP.Position)).Magnitude
    if Config.MaxDistance and distance > Config.MaxDistance then
        showDialog(
            string.format("Warning: %s is far away (%.0f studs). The script teleports me to the target. Continue?", player.Name, distance),
            {
                { text = "Continue", color = Color3.fromRGB(60, 150, 100), onClick = function()
                    hideDialog()
                    continueAfterSpaceCheck(player, mode)
                end },
                { text = "Cancel", color = Color3.fromRGB(70, 75, 85), onClick = function()
                    hideDialog()
                    setStatus("Cancelled.")
                end },
            })
        return
    end

    continueAfterSpaceCheck(player, mode)
end

guiApi.OnBring = function(player) requestRun(player, "bring") end
guiApi.OnAuto = function(player) requestRun(player, "auto") end

connections.charAdded = LocalPlayer.CharacterAdded:Connect(function()
    if H.isWorking() then stopAll() end
end)

-- ═══════════════════════════════════════════════════════════════
-- GLOBALS + CLEANUP
-- ═══════════════════════════════════════════════════════════════
_G.FlingAIM = {
    Config = Config,
    State = state,
    Fling = API.Fling,
    Bring = API.Bring,
    BringAndSlam = API.BringAndSlam,
    Slam = API.Slam,
    Wall = API.Wall,
    Auto = API.Auto,
    Stop = stopAll,
    IsActive = function() return H.isWorking() end,
}

_G.FlingGUI_Cleanup = function()
    for _, c in pairs(guiConnections) do
        pcall(function() c:Disconnect() end)
    end
    guiConnections = {}
    if gui and gui.Parent then
        pcall(function() gui:Destroy() end)
    end
    _G.FlingGUI = nil
    _G.FlingGUI_Cleanup = nil
    print("[FlingGUI] Closed.")
end

local function cleanup()
    H.stop() -- stops loops, puts wall inputs and collision back
    for _, c in pairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    connections = {}
    if _G.FlingGUI_Cleanup then pcall(_G.FlingGUI_Cleanup) end
    _G.FlingAIM = nil
    _G.FlingAIM_Cleanup = nil
    print("[FlingAIM] Stopped and cleaned up. Inputs and collision restored.")
end

_G.FlingAIM_Cleanup = cleanup

warn("[FlingAIM] Anti-cheat note: this script may be flagged, kicked, or banned in games with anti-cheat. Use it at your own risk.")
print("[FlingAIM] Ready. BRING = bring + slam (no wall). AUTO = bring + slam + wall. No hotkeys: use the GUI buttons.")
print("[FlingAIM] Wall note: the wall is my normal body. The script does not resize me.")
return true
