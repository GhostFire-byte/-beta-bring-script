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

    Buttons:  BRING = steps 1 to 5,  AUTO = steps 1 to 6 (with wall),
              STOP  = stop now
    Keys:     F = AUTO,  G = slam only
]]

local BASE = ...
if type(BASE) ~= "string" or BASE == "" then
    warn("[FlingAIM] gui.lua needs the base URL. Run loader.lua instead.")
    return
end

if _G.FlingAIM_Cleanup then pcall(_G.FlingAIM_Cleanup) end
if _G.FlingGUI_Cleanup then pcall(_G.FlingGUI_Cleanup) end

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
    return
end
ctx.Config = cfgMod.Config
ctx.State = cfgMod.State

local Config = ctx.Config
local state = ctx.State

-- 2) Compatibility check: player collisions must be ON
local okCompat, compatMod = pcall(function() return assert(loadModule("Core/Compat.lua")) end)
if not okCompat then
    warn("[FlingAIM] could not load Core/Compat.lua: " .. tostring(compatMod))
    return
end

print("[FlingAIM] Checking compatibility (player collisions)...")
local compatOk, compatReason = compatMod.Check()
if not compatOk then
    warn("[FlingAIM] REFUSED TO LOAD: " .. tostring(compatReason))
    warn("[FlingAIM] This script needs player-to-player collisions ON. Nothing was started.")
    return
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
    return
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
panel.Size = UDim2.new(0, 300, 0, 288)
panel.Position = UDim2.new(0, 20, 0, 20)
panel.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel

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

local statusLabel = addLabel("Select a player to start.", 208, 36, Color3.fromRGB(150, 160, 175))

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
            setStatus("Selected " .. p.Name .. ". Press BRING or AUTO.")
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

-- BRING button: steps 1 to 5 (bring + slam)
local bringBtn = addButton("BRING", 82, 38, Color3.fromRGB(200, 60, 60), function()
    if not selected then
        setStatus("Select a player first.")
        return
    end
    setStatus("BRING: working on " .. selected.Name .. "...")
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
    setStatus("AUTO: working on " .. selected.Name .. "...")
    if guiApi.OnAuto then
        guiApi.OnAuto(selected)
    end
end)

-- STOP button
addButton("STOP", 170, 30, Color3.fromRGB(85, 65, 40), function()
    H.stop()
    setStatus("Stopped.")
end)

-- Hover warning on the BRING button
local tooltip = Instance.new("Frame")
tooltip.Name = "WarningTooltip"
tooltip.Size = UDim2.new(1, -20, 0, 36)
tooltip.Position = UDim2.new(0, 10, 0, 208)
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

addLabel("Hover BRING for a warning.", 248, 20, Color3.fromRGB(110, 120, 135))

guiConnections.playerRemoving = Players.PlayerRemoving:Connect(function(p)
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
    state.active = false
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
        if mode == "auto" then
            local ok, err = API.Auto(player)
            if ok then
                print("[FlingAIM] AUTO finished for " .. name)
                guiSetStatus("AUTO finished for " .. name .. ".")
            else
                warn("[FlingAIM] AUTO failed: " .. tostring(err))
                guiSetStatus("AUTO failed: " .. tostring(err))
            end
        else
            local ok, err = API.BringAndSlam(player)
            if ok then
                print("[FlingAIM] BRING finished for " .. name)
                guiSetStatus("BRING finished for " .. name .. ".")
            else
                warn("[FlingAIM] BRING failed: " .. tostring(err))
                guiSetStatus("BRING failed: " .. tostring(err))
            end
        end
    end)
end

guiApi.OnBring = function(player) guiRun(player, "bring") end
guiApi.OnAuto = function(player) guiRun(player, "auto") end

local function fire()
    if H.isWorking() then return end
    task.spawn(function()
        local target = H.findTarget()
        if not target then
            warn("[FlingAIM] no target")
            return
        end
        local ok, err = API.Auto(target)
        if not ok and err then
            warn("[FlingAIM] failed: " .. tostring(err))
        end
    end)
end

local function fireSlam()
    if H.isWorking() then return end
    task.spawn(function()
        local target = H.findTarget()
        if not target then
            warn("[FlingAIM] no target")
            return
        end
        local name = target.Name
        print("[FlingAIM] Slamming " .. name .. " straight down...")
        local ok, err = API.Slam(target)
        if ok then
            print("[FlingAIM] Slam done on " .. name .. ".")
        elseif err then
            warn("[FlingAIM] slam failed: " .. tostring(err))
        end
    end)
end

connections.input = UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.FireKey then
        fire()
    elseif input.KeyCode == Config.SlamKey then
        fireSlam()
    end
end)

connections.charAdded = LocalPlayer.CharacterAdded:Connect(function()
    if state.active then stopAll() end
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
    IsActive = function() return state.active end,
}

_G.FlingGUI_Cleanup = function()
    for _, c in pairs(guiConnections) do
        pcall(function() c:Disconnect() end)
    end
    guiConnections = {}
    if gui and gui.Parent then
        pcall(function() gui:Destroy() end)
    end
    print("[FlingGUI] Closed.")
end

local function cleanup()
    stopAll()
    state.busy = false
    for _, c in pairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    connections = {}
    if _G.FlingGUI_Cleanup then pcall(_G.FlingGUI_Cleanup) end
    print("[FlingAIM] Stopped and cleaned up.")
end

_G.FlingAIM_Cleanup = cleanup

warn("[FlingAIM] Anti-cheat note: this script may be flagged, kicked, or banned in games with anti-cheat. Use it at your own risk.")
print("[FlingAIM] Ready. BRING = steps 1-5, AUTO = steps 1-6 (with wall). Keys: F = AUTO, G = slam only.")
