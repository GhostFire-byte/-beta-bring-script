--[[
    FLING AIM — LOADER
    ═══════════════════════════════════════════════════════════════
    Setup:
      1. Upload the whole project to a public place (for example a
         GitHub repo). Keep the folder names the same as here.
      2. BASE_URL below is already set to this repo's raw main branch.
         If you fork the repo, change BASE_URL to your fork's raw link.
      3. Run this loader in your executor:

    Copy-paste one-liner:
      loadstring(game:HttpGet("https://raw.githubusercontent.com/GhostFire-byte/-beta-bring-script/main/loader.lua"))()

    Order:
      loader.lua  (this file)
        -> gui.lua                  builds the panel, runs the compatibility check
             -> Core/Config.lua     settings + state
             -> Core/Compat.lua     refuses to load if player collisions are OFF
             -> Core/Shared.lua, Core/Engine.lua, Aim/Bring.lua,
                Downwards fling/Slam.lua, block/Wall.lua, Core/Pipeline.lua

    Note: game:HttpGet and loadstring only exist in executors, not
    in normal Roblox LocalScripts.
]]

-- Raw base link of this repo (must end with "/")
local BASE_URL = "https://raw.githubusercontent.com/GhostFire-byte/-beta-bring-script/main/"

if BASE_URL:sub(-1) ~= "/" then
    BASE_URL = BASE_URL .. "/"
end

local guiUrl = BASE_URL .. "gui.lua"
print("[FlingAIM] Loader: loading " .. guiUrl)

local okDown, source = pcall(function()
    return game:HttpGet(guiUrl)
end)
if not okDown then
    warn("[FlingAIM] Loader: download failed: " .. tostring(source))
    return
end
if type(source) ~= "string" or #source < 20 then
    warn("[FlingAIM] Loader: the link returned no code (check the raw link).")
    return
end

local fn, err = loadstring(source)
if not fn then
    warn("[FlingAIM] Loader: code error in gui.lua: " .. tostring(err))
    return
end

local okRun, runResult = pcall(fn, BASE_URL)
if not okRun then
    warn("[FlingAIM] Loader: run error: " .. tostring(runResult))
    return
end
if runResult == false then
    print("[FlingAIM] Loader: not started (see the message above).")
    return
end

print("[FlingAIM] Loader: done.")
