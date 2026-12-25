--[[
    BysterHub Menu — standalone UI-only build (extracted from scp_head_silent_aim.lua).
    Menu layer: Window / sidebar / tabs / feature cards / search / active list /
    settings panel / configs. Working in-game runtime is appended at the bottom.
    Run as a LocalScript or via executor loadstring.
]]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local VERSION = "2.0.0-ui"

--==============================================================
-- executor API
--==============================================================
local function getApi(name)
    local ok, genv = pcall(function()
        if type(getgenv) == "function" then return getgenv() end
        return nil
    end)
    if ok and type(genv) == "table" and genv[name] ~= nil then return genv[name] end
    local ok2, value = pcall(function() return _G[name] end)
    if ok2 and value ~= nil then return value end
    return nil
end

local DIRECT_API = {
    gethui = function() return gethui end,
    protect_gui = function() return protect_gui end,
    protectgui = function() return protectgui end,
    writefile = function() return writefile end,
    readfile = function() return readfile end,
    isfile = function() return isfile end,
    isfolder = function() return isfolder end,
    makefolder = function() return makefolder end,
    listfiles = function() return listfiles end,
    delfile = function() return delfile end,
    getcustomasset = function() return getcustomasset end,
    setclipboard = function() return setclipboard end,
}

local function resolveApi(name)
    local value = getApi(name)
    if value ~= nil then return value end
    local direct = DIRECT_API[name]
    if type(direct) == "function" then
        local ok, result = pcall(direct)
        if ok then return result end
    end
    return nil
end

local writefileFn = resolveApi("writefile") or resolveApi("write_file")
local readfileFn = resolveApi("readfile") or resolveApi("read_file")
local isfileFn = resolveApi("isfile") or resolveApi("is_file")
local isfolderFn = resolveApi("isfolder") or resolveApi("is_folder")
local makefolderFn = resolveApi("makefolder") or resolveApi("make_folder")
local listfilesFn = resolveApi("listfiles") or resolveApi("list_files")
local delfileFn = resolveApi("delfile") or resolveApi("delete_file")
local getcustomassetFn = resolveApi("getcustomasset")
local setclipboardFn = resolveApi("setclipboard") or resolveApi("toclipboard")
local gethuiFn = resolveApi("gethui")

local HAS_FILES = type(writefileFn) == "function" and type(readfileFn) == "function"
    and type(isfileFn) == "function" and type(isfolderFn) == "function"
    and type(makefolderFn) == "function"

--==============================================================
-- helpers
--==============================================================
local function noop() end

local function cloneTable(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = deepCopy(x) end
    return out
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

local function jsonEncode(t)
    local ok, s = pcall(function() return HttpService:JSONEncode(t) end)
    return ok and s or nil
end

local function jsonDecode(s)
    if type(s) ~= "string" or s == "" then return nil end
    local ok, t = pcall(function() return HttpService:JSONDecode(s) end)
    if ok and type(t) == "table" then return t end
    return nil
end

--==============================================================
-- defaults / state
--==============================================================
local DEFAULTS = {
    -- appearance
    palette = 1,
    motion = true,
    sparks = true,
    zoom = 85,
    menuNX = -1,
    menuNY = -1,
    opacity = 0.9,
    bgBrightness = 1.35,
    bgSaturation = 1,
    radius = 24,
    glow = 0.6,
    bgEffect = "Gradient",
    screenFx = "None",
    screenFxIntensity = 1,
    screenFxSpeed = 1,
    screenFxWind = 0.35,
    screenFxSize = 1,
    density = "Normal",
    customAccent = false,
    accentHex = "FF9CBD",
    -- configs
    autoLoad = false,
    autoLoadName = "",
    activeConfig = "",
    -- aim lock
    aimlock = false, aimKey = "Right Mouse", aimSmooth = 5,
    -- aim / fov
    fovPx = 200, showFov = false, maxDistance = 900,
    targetPart = "Auto", wallCheck = true, teamCheck = true,
    indicator = true, aimMarker = true,
    -- combat
    triggerbot = false, triggerDelay = 60, triggerRadius = 10,
    noRecoil = false,
    -- render / esp
    esp = false, boxes = false, team = false,
    -- world
    fullbright = false, noFog = false, camFovOn = false, camFov = 70,
    worldTint = false, worldColor = "Default", worldBrightness = 1, worldSaturation = 1,
    cloudsOn = false, cloudCover = 0.6, cloudDensity = 1,
    snowOn = false, snowRate = 40,
    rainOn = false, rainRate = 60,
    -- movement
    speedhack = false, speedMult = 15, antiSlow = false,
    -- extra
    unlockSkins = false, unlockWeapons = false,
}

local state = deepCopy(DEFAULTS)

-- app-level keys: persisted in settings.json, but not baked into config files
local CONFIG_EXCLUDE = { activeConfig = true, autoLoad = true, autoLoadName = true }

local function cleanStateForSave(src, forConfig)
    local out = {}
    for k, v in pairs(src) do
        if type(v) ~= "function" and not (forConfig and CONFIG_EXCLUDE[k]) then
            out[k] = v
        end
    end
    return out
end

local function applyLoadedState(t)
    if type(t) ~= "table" then return end
    for k, v in pairs(t) do
        if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
            state[k] = v
        end
    end
end

local function resetStateDefaults(keepKeys)
    local saved = {}
    if keepKeys then
        for k in pairs(keepKeys) do saved[k] = state[k] end
    end
    for k in pairs(state) do state[k] = nil end
    local fresh = deepCopy(DEFAULTS)
    for k, v in pairs(fresh) do state[k] = v end
    if keepKeys then
        for k, v in pairs(saved) do state[k] = v end
    end
end

--==============================================================
-- palettes (16: lo-fi pastel + cosmic)
--==============================================================
local hex = Color3.fromHex
local white = Color3.new(1, 1, 1)
local black = Color3.new(0, 0, 0)

local RAW_PALETTES = {
    { "Sakura", "FF9CBD", "C4A0FF", "783B5A", "19121F" },
    { "Lilac", "BEA2FF", "F3AFFF", "563F8E", "16112A" },
    { "Mint", "73EECB", "A9E8FF", "226561", "0B201F" },
    { "Ice", "86D9FF", "A6B2FF", "285986", "0C192B" },
    { "Amber", "FFCB70", "FF968B", "8F4D29", "24180F" },
    { "Coral", "FF897E", "FFC898", "823A44", "261217" },
    { "Lime", "BEF17C", "65E8AD", "4B692E", "141F11" },
    { "Graphite", "E5EBFC", "9DAEC6", "495262", "14161D" },
    { "Космос", "6C8CFF", "8F6BFF", "2E3A8A", "0C1030" },
    { "Туманность", "FF6BD5", "5BE7FF", "7A3A8E", "150C22" },
    { "Чёрная дыра", "FFC857", "FF9F43", "8A6A1F", "0A0A0E" },
    { "Северное сияние", "4FFFB0", "A07CFF", "1F7F7A", "08171A" },
    { "Марс", "FF7849", "FF5C6C", "8A3A26", "1E0F0C" },
    { "Океан", "39B8FF", "4FE3D0", "1E5F7A", "081822" },
    { "Неон", "39FF88", "FF4FD8", "2B7A55", "0B1410" },
    { "Закат", "FF9A5A", "FF6F91", "8E3F58", "1D0F1C" },
}

local function buildPalette(entry)
    local a, b, dusk, tint = hex(entry[2]), hex(entry[3]), hex(entry[4]), hex(entry[5])
    local base = Color3.fromRGB(13, 13, 15):Lerp(tint, 0.22)
    local ink = Color3.fromRGB(244, 244, 248):Lerp(a, 0.05)
    local colors = {
        accent = a, secondary = b, warm = a:Lerp(Color3.fromRGB(255, 214, 140), 0.72),
        dusk = dusk, base = base, ink = ink,
        dim = Color3.fromRGB(150, 150, 162), line = base:Lerp(a, 0.22),
        surface = base:Lerp(a, 0.05), raised = base:Lerp(a, 0.11),
        muted = base:Lerp(a, 0.42), shade = base:Lerp(black, 0.35),
        pale = a:Lerp(white, 0.55), branch = base:Lerp(dusk, 0.16),
        bud = b:Lerp(white, 0.5), petal = a:Lerp(dusk, 0.25),
        card = base:Lerp(a, 0.17), cardTop = base:Lerp(a, 0.27),
        field = Color3.fromRGB(16, 16, 18), body = Color3.fromRGB(8, 8, 10),
        onAccent = Color3.fromRGB(20, 14, 24),
        glow = a:Lerp(b, 0.35),
        activeCard = base:Lerp(a, 0.22),
        tint = tint,
        window = base, panel = base, top = base:Lerp(a, 0.08),
    }
    return { name = entry[1], hex = { entry[2], entry[3], entry[4], entry[5] }, colors = colors }
end

local palettes = {}
for i, p in ipairs(RAW_PALETTES) do
    palettes[i] = buildPalette(p)
    palettes[i].num = i
end

local THEME_KEYS = {
    "accent", "secondary", "warm", "dusk", "base", "ink", "dim", "line",
    "surface", "raised", "muted", "shade", "pale", "branch", "bud", "petal",
    "card", "cardTop", "field", "body", "onAccent", "glow", "activeCard",
    "tint", "window", "panel", "top",
}

local function deriveTheme(paletteIndex)
    local p = palettes[paletteIndex] or palettes[1]
    local t = {}
    for _, k in ipairs(THEME_KEYS) do t[k] = p.colors[k] end
    -- custom accent overrides
    if state.customAccent then
        local ok, custom = pcall(hex, tostring(state.accentHex or "FF9CBD"))
        if ok and custom then
            t.accent = custom
            t.secondary = custom:Lerp(p.colors.secondary, 0.35)
            t.glow = custom:Lerp(t.glow, 0.5)
        end
    end
    -- background brightness / saturation
    local bright = math.clamp(tonumber(state.bgBrightness) or 1, 0.6, 1.4)
    local sat = math.clamp(tonumber(state.bgSaturation) or 1, 0, 1.6)
    local function adjust(c)
        local h, s, v = c:ToHSV()
        return Color3.fromHSV(h, math.clamp(s * sat, 0, 1), math.clamp(v * bright, 0, 1))
    end
    t.base, t.window, t.panel, t.top = adjust(t.base), adjust(t.window), adjust(t.panel), adjust(t.top)
    t.surface, t.raised, t.field, t.body = adjust(t.surface), adjust(t.raised), adjust(t.field), adjust(t.body)
    t.card, t.cardTop, t.activeCard = adjust(t.card), adjust(t.cardTop), adjust(t.activeCard)
    t.line = t.base:Lerp(t.accent, 0.22)
    t.dusk = adjust(t.dusk)
    return t
end

local function mixThemes(a, b, t)
    local out = {}
    for _, k in ipairs(THEME_KEYS) do
        out[k] = a[k] and b[k] and a[k]:Lerp(b[k], t) or b[k] or a[k]
    end
    return out
end

--==============================================================
-- icons (image + text fallback)
--==============================================================
local ICON_BASE = "https://img.icons8.com/ios-filled/50/ffffff/"
local ICON_DEFS = {
    combat   = { file = "combat.png",   url = ICON_BASE .. "crosshair.png",     glyph = "⚔" },
    movement = { file = "movement.png", url = ICON_BASE .. "running.png",       glyph = "➤" },
    render   = { file = "render.png",   url = ICON_BASE .. "visible.png",       glyph = "◉" },
    player   = { file = "player.png",   url = ICON_BASE .. "user-male-circle.png", glyph = "☺" },
    teleport = { file = "teleport.png", url = ICON_BASE .. "portal.png",        glyph = "⌖" },
    extra    = { file = "extra.png",    url = ICON_BASE .. "star.png",          glyph = "★" },
    hud      = { file = "hud.png",      url = ICON_BASE .. "window.png",        glyph = "▤" },
    style    = { file = "style.png",    url = ICON_BASE .. "paint-palette.png", glyph = "✦" },
    settings = { file = "settings.png", url = ICON_BASE .. "settings.png",      glyph = "⚙" },
    configs  = { file = "configs.png",  url = ICON_BASE .. "folder-invoices.png", glyph = "☰" },
}

local ICON_DIR = "BysterHub/icons"
local iconAssetCache = {}

local function ensureDir(dir)
    if not HAS_FILES then return false end
    local ok = pcall(function()
        if not isfolderFn("BysterHub") then makefolderFn("BysterHub") end
        if not isfolderFn(dir) then makefolderFn(dir) end
    end)
    return ok
end

local function loadExternalIcon(def)
    if iconAssetCache[def.file] ~= nil then return iconAssetCache[def.file] end
    local canAsset = type(getcustomassetFn) == "function"
        and type(writefileFn) == "function" and type(isfileFn) == "function"
    if not canAsset then
        iconAssetCache[def.file] = false
        return false
    end
    local ok, assetId = pcall(function()
        if not ensureDir(ICON_DIR) then return nil end
        local path = ICON_DIR .. "/" .. def.file
        if not isfileFn(path) then
            local okHttp, body = pcall(function() return game:HttpGet(def.url) end)
            if not okHttp or type(body) ~= "string" or #body < 32 then return nil end
            writefileFn(path, body)
        end
        return getcustomassetFn(path)
    end)
    if ok and assetId and type(assetId) == "string" and assetId ~= "" then
        iconAssetCache[def.file] = assetId
        return assetId
    end
    iconAssetCache[def.file] = false
    return false
end

--==============================================================
-- option lists
--==============================================================
local OPT = {
    targetPartList = { "Auto", "Nearest Hitbox", "Head", "Torso", "HumanoidRootPart" },
    aimKeyList = { "Right Mouse", "Left Mouse", "Always" },
    bgEffectList = { "Gradient", "Stars", "Particles", "None" },
    screenFxList = { "None", "Snow", "Rain", "Sakura", "Stars", "Fireflies", "Embers", "Matrix", "Nebula", "Aurora" },
    densityList = { "Compact", "Normal", "Spacious" },
    worldColorList = { "Default", "Sunset", "Night", "Neon", "Crimson", "Ice", "Toxic", "Void", "Pink", "Gold" },
}


--==============================================================
-- storage paths
--==============================================================
local ROOT_DIR = "BysterHub"
local CONFIG_DIR = ROOT_DIR .. "/configs"
local SETTINGS_FILE = ROOT_DIR .. "/settings.json"
local CONFIG_INDEX_FILE = ROOT_DIR .. "/configs_index.json"

local memorySettings = nil
local memoryConfigs = {}
local configIndex = nil

local function loadConfigIndex()
    if configIndex then return configIndex end
    configIndex = {}
    if HAS_FILES then
        local ok, raw = pcall(function()
            if isfileFn(CONFIG_INDEX_FILE) then return readfileFn(CONFIG_INDEX_FILE) end
            return nil
        end)
        if ok and raw then
            local t = jsonDecode(raw)
            if type(t) == "table" then
                for _, name in ipairs(t) do
                    if type(name) == "string" and #name > 0 and #name <= 64 then configIndex[name] = true end
                end
            end
        end
    end
    return configIndex
end

local function writeConfigIndex()
    if not HAS_FILES or not configIndex then return end
    local list = {}
    for name in pairs(configIndex) do list[#list + 1] = name end
    table.sort(list, function(a, b) return string.lower(a) < string.lower(b) end)
    local raw = jsonEncode(list)
    if not raw then return end
    pcall(function()
        ensureDir(ROOT_DIR)
        writefileFn(CONFIG_INDEX_FILE, raw)
    end)
end

local function loadSettingsFromDisk()
    if not HAS_FILES then
        return memorySettings and deepCopy(memorySettings) or nil
    end
    local ok, raw = pcall(function()
        ensureDir(ROOT_DIR)
        if isfileFn(SETTINGS_FILE) then return readfileFn(SETTINGS_FILE) end
        return nil
    end)
    if ok and raw then
        local t = jsonDecode(raw)
        if t then return t end
    end
    return memorySettings and deepCopy(memorySettings) or nil
end

local function saveSettingsToDisk()
    local data = cleanStateForSave(state, false)
    memorySettings = deepCopy(data)
    if not HAS_FILES then return end
    local raw = jsonEncode(data)
    if not raw then return end
    pcall(function()
        ensureDir(ROOT_DIR)
        writefileFn(SETTINGS_FILE, raw)
    end)
end

local function configsList()
    local names = {}
    if HAS_FILES then
        local ok, files = pcall(function()
            ensureDir(CONFIG_DIR)
            if type(listfilesFn) == "function" then return listfilesFn(CONFIG_DIR) end
            return nil
        end)
        if ok and type(files) == "table" then
            for _, f in ipairs(files) do
                local name = tostring(f):match("([^/\\]+)%.json$")
                if name and name ~= "index" then names[name] = true end
            end
        end
    end
    for name in pairs(memoryConfigs) do names[name] = true end
    -- index fallback: keeps configs visible when the executor has no listfiles()
    for name in pairs(loadConfigIndex()) do
        local present = memoryConfigs[name] ~= nil
        if not present and HAS_FILES then
            local ok, has = pcall(function() return isfileFn(CONFIG_DIR .. "/" .. name .. ".json") end)
            present = ok and has and true or false
        end
        if present then names[name] = true end
    end
    local out = {}
    for name in pairs(names) do out[#out + 1] = name end
    table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
    return out
end

local function validConfigName(name)
    if type(name) ~= "string" then return false end
    name = name:match("^%s*(.-)%s*$")
    local len = #name
    if utf8 and utf8.len then
        local ok, n = pcall(utf8.len, name)
        if not ok or not n then return false end
        len = n
    end
    if len < 1 or len > 24 then return false end
    -- letters (Latin + Cyrillic), digits, underscore, hyphen and space only
    if utf8 and utf8.codes then
        return (pcall(function()
            for _, cp in utf8.codes(name) do
                local allowed = (cp >= 48 and cp <= 57) or (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122)
                    or cp == 95 or cp == 45 or cp == 32
                    or (cp >= 0x0400 and cp <= 0x052F)
                if not allowed then error("invalid config name character") end
            end
        end))
    end
    return name:match("^[A-Za-z0-9_%- ]+$") ~= nil
end

local function trimName(name)
    return (tostring(name or ""):match("^%s*(.-)%s*$"))
end

local function configPath(name)
    return CONFIG_DIR .. "/" .. name .. ".json"
end

local function saveConfig(name, data)
    name = trimName(name)
    if not validConfigName(name) then return false, "Invalid name" end
    local snapshot = cleanStateForSave(data or state, true)
    local raw = jsonEncode(snapshot)
    if not raw then return false, "Encode failed" end
    memoryConfigs[name] = deepCopy(snapshot)
    loadConfigIndex()[name] = true
    writeConfigIndex()
    if HAS_FILES then
        pcall(function()
            ensureDir(CONFIG_DIR)
            writefileFn(configPath(name), raw)
        end)
    end
    return true
end

local function readConfig(name)
    name = trimName(name)
    if not validConfigName(name) then return nil end
    if HAS_FILES then
        local ok, raw = pcall(function()
            if isfileFn(configPath(name)) then return readfileFn(configPath(name)) end
            return nil
        end)
        if ok and raw then
            local t = jsonDecode(raw)
            if t then return t end
        end
    end
    if memoryConfigs[name] then return deepCopy(memoryConfigs[name]) end
    return nil
end

local function deleteConfig(name)
    name = trimName(name)
    memoryConfigs[name] = nil
    loadConfigIndex()[name] = nil
    writeConfigIndex()
    if HAS_FILES and type(delfileFn) == "function" then
        pcall(function()
            if isfileFn(configPath(name)) then delfileFn(configPath(name)) end
        end)
    end
    return true
end

--==============================================================
-- MENU (UI only)
--==============================================================
local function createMenu(onUnloaded)
    local FONT = Enum.Font.Gotham
    local FONT_B = Enum.Font.GothamBold
    local S_BRAND, S_HEAD, S_TITLE, S_CAP = 20, 19, 15, 12
    local center, right = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right

    local W, H = 960, 628
    local SIDEBAR, ACTIVE_W, TOPBAR = 236, 222, 72
    local MAIN_W = W - SIDEBAR - ACTIVE_W
    local PAD = 14
    local ROW_H, ROW_GAP = 52, 8
    local PANEL_W = 316

    local DENSITY = {
        Compact  = { w = 150, h = 58, gap = 12, minW = 140, titleY = 5,  subY = 31 },
        Normal   = { w = 154, h = 66, gap = 6,  minW = 150, titleY = 8,  subY = 36 },
        Spacious = { w = 232, h = 84, gap = 10, minW = 220, titleY = 12, subY = 46 },
    }

    local connections = {}
    local icons = {}
    local iconSets = {}
    local iconFailed = {}
    local menuGui, window, viewport, windowScale, windowBg, bgFx
    local fx = nil
    local opacityTargets = {}
    local menuBuilt = false
    local origin, fitScale = nil, 1
    local channels, activeKeys = {}, {}
    local easeFns = {}

    -- easing: extended set (plan item 5)
    easeFns.outCubic = function(t) local u = 1 - t; return 1 - u * u * u end
    easeFns.inCubic = function(t) return t * t * t end
    easeFns.inOutCubic = function(t)
        if t < 0.5 then return 4 * t * t * t end
        local u = -2 * t + 2
        return 1 - u * u * u / 2
    end
    easeFns.outQuad = function(t) return 1 - (1 - t) * (1 - t) end
    easeFns.outQuart = function(t) local u = 1 - t; return 1 - u * u * u * u end
    easeFns.inQuart = function(t) return t * t * t * t end
    easeFns.inOutSine = function(t) return -(math.cos(math.pi * t) - 1) / 2 end
    easeFns.outBack = function(t)
        local c1 = 1.70158
        local c3 = c1 + 1
        local u = t - 1
        return 1 + c3 * u * u * u + c1 * u * u
    end
    easeFns.linear = function(t) return t end

    local function trackConn(c)
        connections[#connections + 1] = c
        return c
    end

    local function clamp01(v) return math.clamp(v, 0, 1) end
    local function lerp(a, b, t) return a + (b - a) * t end

    local function anim(key, target, dur, easeName, setter, delay, onDone)
        local c = channels[key]
        if not c then
            -- a fresh channel starts idle at 0, so the first show/hover/toggle animates in
            c = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0 }
            channels[key] = c
        end
        if setter then c.set = setter end
        -- always replace the completion callback: an interrupted animation must not fire its old done
        c.done = onDone
        c.from = c.cur
        c.target = target
        c.t = 0
        c.delay = delay or 0
        c.ease = easeFns[easeName or "outCubic"] or easeFns.outCubic
        c.dur = (state.motion and (dur or 0.2)) or 0
        if c.dur <= 0 or (c.from == target and c.delay <= 0) then
            c.cur = target
            c.active = false
            c.delay = 0
            if c.set then c.set(target) end
            local done = c.done
            c.done = nil
            if done then done() end
            for i = #activeKeys, 1, -1 do
                if activeKeys[i] == key then table.remove(activeKeys, i); break end
            end
            return
        end
        if not c.active then
            c.active = true
            activeKeys[#activeKeys + 1] = key
        end
        if c.set and c.delay <= 0 then c.set(c.from) end
    end

    local function stopChannel(key)
        local c = channels[key]
        if not c or not c.active then return end
        c.active = false
        c.done = nil
        for i = #activeKeys, 1, -1 do
            if activeKeys[i] == key then table.remove(activeKeys, i); break end
        end
    end

    local function stepAnim(dt)
        for i = #activeKeys, 1, -1 do
            local key = activeKeys[i]
            local c = key and channels[key]
            if not c then
                table.remove(activeKeys, i)
            elseif c.delay > 0 then
                c.delay -= dt
            else
                c.t += dt
                local p = c.dur > 0 and math.min(c.t / c.dur, 1) or 1
                local v = c.from + (c.target - c.from) * c.ease(p)
                c.cur = v
                if c.set then c.set(v) end
                if p >= 1 then
                    c.cur = c.target
                    c.active = false
                    table.remove(activeKeys, i)
                    local done = c.done
                    c.done = nil
                    if done then done() end
                    -- done() may have unloaded/destroyed the menu
                    if not window then return end
                end
            end
        end
    end

    --========================================================
    -- theme + paint registries
    --========================================================
    local theme = deriveTheme(state.palette)
    local prevTheme, nextTheme = theme, theme
    local paints = {}
    local corners = {}
    local themeVer = 0

    local function radiusFactor()
        return math.clamp((tonumber(state.radius) or 12) / 12, 0.35, 2.2)
    end

    local function paint(obj, prop, value)
        if type(value) == "string" then
            paints[#paints + 1] = { obj, prop, value }
            value = theme[value] or white
        end
        obj[prop] = value
        return obj
    end

    local function round(obj, radius)
        local c = Instance.new("UICorner")
        c.Parent = obj
        local r = (type(radius) == "number" and radius or 12) * radiusFactor()
        c.CornerRadius = UDim.new(0, r)
        corners[#corners + 1] = { corner = c, base = (type(radius) == "number" and radius or 12) }
        return c
    end

    local function new(class, parent, props)
        local object = Instance.new(class)
        if props then
            for k, v in pairs(props) do object[k] = v end
        end
        object.Parent = parent
        return object
    end

    local function stroke(obj, color, thickness, transparency)
        local s = new("UIStroke", obj, {
            Thickness = thickness or 1,
            Transparency = transparency or 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        if color ~= nil then paint(s, "Color", color) end
        return s
    end

    local function rect(parent, x, y, w, h, bg, radius, kind)
        local obj = new(kind or "Frame", parent, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BorderSizePixel = 0, BackgroundTransparency = bg and 0 or 1,
        })
        if bg then paint(obj, "BackgroundColor3", bg) end
        if radius then round(obj, radius) end
        return obj
    end

    local function group(parent, x, y, w, h)
        local ok, obj = pcall(Instance.new, "CanvasGroup")
        if not ok or not obj then obj = Instance.new("Frame") end
        obj.Position, obj.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
        obj.BackgroundTransparency, obj.BorderSizePixel = 1, 0
        obj.ClipsDescendants = true
        obj.Parent = parent
        return obj
    end

    local function fadeGroup(obj, transparency)
        if obj and obj:IsA("CanvasGroup") then obj.GroupTransparency = transparency end
    end

    local function label(parent, text, x, y, w, h, size, color, bold, align)
        local obj = rect(parent, x, y, w, h, nil, nil, "TextLabel")
        obj.Text, obj.TextSize = text, size or S_TITLE
        paint(obj, "TextColor3", color or "ink")
        obj.Font = bold and FONT_B or FONT
        obj.TextXAlignment = align or Enum.TextXAlignment.Left
        obj.TextYAlignment = Enum.TextYAlignment.Center
        obj.TextTruncate = Enum.TextTruncate.AtEnd
        return obj
    end

    local function gradient(obj, c0, c1, rotation)
        return new("UIGradient", obj, {
            Color = ColorSequence.new(c0, c1), Rotation = rotation or 0,
        })
    end

    local function pointer(input)
        return input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
    end

    -- InputObject identity does not survive between InputBegan / InputChanged / InputEnded,
    -- so pointer capture is matched by the pointer type instead of table equality.
    local function moveMatches(start, input)
        if not start or not input then return false end
        if start.itype == Enum.UserInputType.Touch then
            return input.UserInputType == Enum.UserInputType.Touch
        end
        return input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.MouseButton1
    end

    local function endMatches(start, input)
        if not start then return false end
        if input == nil then return true end
        if start.itype == Enum.UserInputType.Touch then
            return input.UserInputType == Enum.UserInputType.Touch
        end
        return input.UserInputType == Enum.UserInputType.MouseButton1
    end

    local function viewSize()
        if viewport then
            local v = viewport.AbsoluteSize
            if v.X >= 1 and v.Y >= 1 then return v end
        end
        local cam = workspace.CurrentCamera
        local vs = cam and cam.ViewportSize
        return Vector2.new(vs and vs.X or 1280, vs and vs.Y or 720)
    end

    -- icon: ImageLabel (downloaded icon) + centered text fallback
    local function makeIcon(parent, iconName, size)
        local def = ICON_DEFS[iconName] or { glyph = "?" }
        local holder = new("Frame", parent, {
            Name = "Icon_" .. iconName, Size = UDim2.fromOffset(size, size),
            BackgroundTransparency = 1, BorderSizePixel = 0,
        })
        local img = new("ImageLabel", holder, {
            Name = "Image", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Fit,
            ImageColor3 = theme.dim, Visible = false,
        })
        local fallback = new("TextLabel", holder, {
            Name = "Fallback", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = def.glyph or "?", TextSize = math.floor(size * 0.82),
            Font = FONT_B, TextColor3 = theme.dim,
            TextXAlignment = center, TextYAlignment = Enum.TextYAlignment.Center,
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            TextTruncate = Enum.TextTruncate.None,
        })
        local icon = { holder = holder, img = img, fallback = fallback, name = iconName }
        function icon.setColor(col)
            img.ImageColor3 = col
            fallback.TextColor3 = col
        end
        icons[iconName] = icons[iconName] or {}
        icons[iconName][#icons[iconName] + 1] = icon
        if iconSets[iconName] then
            img.Image = iconSets[iconName]
            img.Visible = true
            fallback.Visible = false
        elseif not iconFailed[iconName] then
            task.spawn(function()
                local asset = loadExternalIcon(def)
                if asset then
                    iconSets[iconName] = asset
                    for _, ic in ipairs(icons[iconName] or {}) do
                        if ic.holder and ic.holder.Parent then
                            ic.img.Image = asset
                            ic.img.Visible = true
                            ic.fallback.Visible = false
                        end
                    end
                else
                    iconFailed[iconName] = true
                end
            end)
        end
        return icon
    end

    local function menuParent()
        if type(gethuiFn) == "function" then
            local ok, h = pcall(gethuiFn)
            if ok and typeof(h) == "Instance" then return h end
        end
        local okCg, cg = pcall(function() return game:GetService("CoreGui") end)
        if okCg and cg then return cg end
        local ok, pg = pcall(function() return LP:FindFirstChildOfClass("PlayerGui") end)
        if ok and pg then return pg end
        return nil
    end

    local function protectGui(gui)
        for _, name in ipairs({ "protect_gui", "protectgui" }) do
            local fn = resolveApi(name)
            if type(fn) == "function" then
                if pcall(fn, gui) then return end
            end
        end
    end

    local function repaintAll()
        for i = #paints, 1, -1 do
            local b = paints[i]
            if b[1] and b[1].Parent then
                local col = theme[b[3]]
                if col then b[1][b[2]] = col end
            else
                table.remove(paints, i)
            end
        end
        for _, ic in pairs(icons) do
            for _, icon in ipairs(ic) do
                if icon.holder and icon.holder.Parent and icon.tintKey then
                    icon.setColor(theme[icon.tintKey] or theme.dim)
                end
            end
        end
    end

    --========================================================
    -- build
    --========================================================
    local tiles, categoryRows, catButtons = {}, {}, {}
    local cats = {
        { id = 1, name = "Combat",    icon = "combat",   section = 1 },
        { id = 2, name = "Render",    icon = "render",   section = 1 },
        { id = 3, name = "World",     icon = "extra",    section = 1 },
        { id = 4, name = "Extra",     icon = "extra",    section = 1 },
        { id = 5, name = "Settings",  icon = "settings", section = 2 },
    }
    local activeRows, activeMap = {}, {}
    local activeScroll, activeRowW, emptyLabel, countBadge, countGrad, countLabel
    local scroll, mainScroll, gridLayout
    local searchBox, searchCount, magStroke, magHandle
    local tabPill, tabGrad, content, windowBgStroke
    local panelFrame, panelScale, panelContent, closeSettingsNow, closeSettings
    local ensurePanel
    local panelBinds = {}
    local configsFrame, configsScale, configsListFrame, configsStatus, configsInput, configsAutoTarget
    local configsStatusKey = "dim"
    local configsRemoving = {}
    local openSettings, openConfigs, closeConfigsNow
    local refresh, applyFilterInstant, contentShow, switchCategory
    local setMode, fit, place, updatePanelPos, updateConfigsPos, updateCategoryRows, rebuildActive
    local relayoutTiles
    local openConfigsPanelHide
    local unloadMenu, menuTick
    local applyOpen
    local drag, sliderDrag, hoveredScroll = nil, nil, nil
    local unloading = false
    local scrolls = {}
    local mode = "open"
    local activeCat = 1
    local activeClosing = 0
    local wantedCount = 0
    local toastLabel = nil
    local tick = nil

    local activeConfigName = trimName(state.activeConfig)
    local autosaveClock = 0
    local autosaveDirty = false

    local function markDirty()
        autosaveDirty = true
        autosaveClock = 0
    end

    local function addScroll(frame, owner)
        if owner then
            for i = #scrolls, 1, -1 do
                if scrolls[i].owner == owner then
                    if hoveredScroll == scrolls[i] then hoveredScroll = nil end
                    table.remove(scrolls, i)
                end
            end
        end
        local s = { frame = frame, target = 0, pos = 0, max = 0, hover = 0, owner = owner }
        scrolls[#scrolls + 1] = s
        -- scrollbar starts hidden and fades in on hover / wheel
        frame.ScrollBarImageTransparency = 1
        frame.MouseEnter:Connect(function() hoveredScroll = s end)
        frame.MouseLeave:Connect(function()
            if hoveredScroll == s then hoveredScroll = nil end
        end)
        return s
    end

    --========================================================
    -- screen-space effects (snow, rain, sakura, stars, ...)
    --========================================================
    local FX_MAX_DOTS, FX_MAX_TEXTS, FX_MAX_WAVES = 150, 110, 4
    local FX_CHARS = { "0","1","2","3","4","5","6","7","8","9","A","B","C","D","E","F","X","Z","#","$","%","&","@","*","+","=" }

    local function buildScreenFx(parent)
        local ok, layer = pcall(Instance.new, "CanvasGroup")
        if not ok or not layer then layer = Instance.new("Frame") end
        layer.Name = "ScreenFx"
        layer.Size = UDim2.fromScale(1, 1)
        layer.Position = UDim2.fromOffset(0, 0)
        layer.BackgroundTransparency = 1
        layer.BorderSizePixel = 0
        layer.ClipsDescendants = true
        layer.Active = false
        layer.ZIndex = 1
        layer.Parent = parent
        if layer:IsA("CanvasGroup") then layer.GroupTransparency = 1 end
        layer.Visible = false

        local dots = new("Frame", layer, {
            Name = "FxDots", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 1, Active = false,
        })
        local dotsPool = {}
        for i = 1, FX_MAX_DOTS do
            local d = new("Frame", dots, {
                Name = "fxDot" .. i, Size = UDim2.fromOffset(3, 3),
                BackgroundColor3 = white, BackgroundTransparency = 1,
                BorderSizePixel = 0, Visible = false, ZIndex = 2, Rotation = 0,
            })
            d.AnchorPoint = Vector2.new(0.5, 0.5)
            dotsPool[i] = d
        end

        local texts = new("Frame", layer, {
            Name = "FxTexts", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 1, Active = false,
        })
        local textPool = {}
        for i = 1, FX_MAX_TEXTS do
            local t = new("TextLabel", texts, {
                Name = "fxChar" .. i, Size = UDim2.fromOffset(16, 20),
                BackgroundTransparency = 1, BorderSizePixel = 0, Text = "0",
                TextSize = 14, Font = Enum.Font.Code, TextColor3 = theme.accent,
                TextTransparency = 1, Visible = false, ZIndex = 2,
                TextXAlignment = center, TextYAlignment = Enum.TextYAlignment.Center,
            })
            t.AnchorPoint = Vector2.new(0.5, 0.5)
            textPool[i] = t
        end

        local waves = new("Frame", layer, {
            Name = "FxWaves", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 1, Active = false, ClipsDescendants = true,
        })
        local wavePool = {}
        for i = 1, FX_MAX_WAVES do
            local wv = new("Frame", waves, {
                Name = "fxWave" .. i, Size = UDim2.fromScale(1.3, 1.1),
                Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundColor3 = theme.accent, BackgroundTransparency = 0.85,
                BorderSizePixel = 0, Visible = false, ZIndex = 3, Rotation = 0,
            })
            local g = new("UIGradient", wv, {
                Rotation = 0, Color = ColorSequence.new(theme.accent, theme.secondary),
            })
            wavePool[i] = { frame = wv, grad = g }
        end

        return {
            layer = layer, dots = dots, dotsPool = dotsPool, texts = texts, textPool = textPool,
            waves = waves, wavePool = wavePool,
            active = "None", fade = 0, open = 0, t = 0, parts = {},
        }
    end

    local function hideFxPools(f)
        for i = 1, FX_MAX_DOTS do local d = f.dotsPool[i]; d.Visible = false end
        for i = 1, FX_MAX_TEXTS do local t = f.textPool[i]; t.Visible = false end
        for i = 1, FX_MAX_WAVES do local w = f.wavePool[i]; w.frame.Visible = false end
    end

    local function fxRebuild(f, name)
        f.active = name
        f.t = 0
        f.parts = {}
        hideFxPools(f)
        local t = theme
        if name == "None" then return end
        local parts = f.parts
        if name == "Snow" then
            local col = t.pale:Lerp(white, 0.35)
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    depth = 0.45 + math.random() * 0.95,
                    phase = math.random() * 6.283, sway = 0.6 + math.random() * 1.2,
                    vy = 0.045 + math.random() * 0.065,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = col
                d.Rotation = 0
            end
        elseif name == "Rain" then
            local col = t.pale:Lerp(t.accent, 0.25)
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    vy = 0.9 + math.random() * 0.7, w = 1 + math.random() * 0.8,
                    alpha = 0.35 + math.random() * 0.3,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = col
            end
        elseif name == "Sakura" then
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    depth = 0.5 + math.random() * 0.9,
                    phase = math.random() * 6.283, sway = 0.8 + math.random() * 1.4,
                    vy = 0.03 + math.random() * 0.045,
                    rot = math.random() * 360, spin = -110 + math.random() * 220,
                    alpha = 0.25 + math.random() * 0.35,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.accent:Lerp(t.secondary, math.random())
            end
        elseif name == "Stars" then
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    size = 1.5 + math.random() * 2.6,
                    phase = math.random() * 6.283, tw = 0.7 + math.random() * 1.8,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.pale:Lerp(white, math.random())
            end
        elseif name == "Fireflies" then
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    ax = math.random(), ay = math.random(),
                    phase = math.random() * 6.283, depth = 0.5 + math.random() * 0.8,
                    size = 3 + math.random() * 3,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.warm:Lerp(t.accent, math.random() * 0.3)
            end
        elseif name == "Embers" then
            for i = 1, FX_MAX_DOTS do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    vy = 0.05 + math.random() * 0.085,
                    phase = math.random() * 6.283,
                    size = 2 + math.random() * 2.6,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.warm:Lerp(t.accent, math.random() * 0.45)
            end
        elseif name == "Matrix" then
            for i = 1, FX_MAX_TEXTS do
                parts[i] = {
                    x = ((i - 0.5) / FX_MAX_TEXTS) + (math.random() - 0.5) * 0.008,
                    y = math.random() * 1.2 - 0.1,
                    vy = 0.22 + math.random() * 0.5,
                    char = FX_CHARS[math.random(1, #FX_CHARS)],
                    nextAt = math.random() * 0.1,
                    mix = math.random() * 0.45,
                }
                local tl = f.textPool[i]
                tl.TextColor3 = t.accent:Lerp(t.secondary, parts[i].mix)
            end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            for i = 1, FX_MAX_WAVES do
                local pair = (i % 2 == 0)
                parts[i] = {
                    phase = (i - 1) * 1.9 + math.random() * 0.6,
                    dir = (i % 2 == 0) and 1 or -1,
                    baseRot = isAurora and (-14 + i * 9) or (i * 32),
                    colA = (pair and t.secondary or t.accent):Lerp(t.base, 0.25),
                    colB = (pair and t.accent or t.primary or t.accent):Lerp(t.base, 0.4),
                }
                local wv = f.wavePool[i]
                if isAurora then
                    wv.frame.Size = UDim2.fromScale(0.34, 1.5)
                    wv.frame.AnchorPoint = Vector2.new(0.5, 0.5)
                    wv.frame.BackgroundTransparency = 0.25
                    wv.grad.Rotation = 90
                    wv.grad.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 0.96),
                        NumberSequenceKeypoint.new(0.25, 0.35),
                        NumberSequenceKeypoint.new(0.55, 0.5),
                        NumberSequenceKeypoint.new(1, 1),
                    })
                else
                    wv.frame.Size = UDim2.fromScale(1.5, 1.15)
                    wv.frame.AnchorPoint = Vector2.new(0.5, 0.5)
                    wv.frame.BackgroundTransparency = 0.55
                    wv.grad.Rotation = 0
                    wv.grad.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 0.85),
                        NumberSequenceKeypoint.new(0.5, 0.25),
                        NumberSequenceKeypoint.new(1, 0.9),
                    })
                end
            end
        end
    end

    local function applyScreenFxColors(f)
        local t = theme
        local name = f.active
        if name == "Snow" then
            local col = t.pale:Lerp(white, 0.35)
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = col end
        elseif name == "Rain" then
            local col = t.pale:Lerp(t.accent, 0.25)
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = col end
        elseif name == "Sakura" then
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = t.accent:Lerp(t.secondary, (i * 0.37) % 1) end
        elseif name == "Stars" then
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = t.pale:Lerp(white, (i * 0.29) % 1) end
        elseif name == "Fireflies" then
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = t.warm:Lerp(t.accent, (i * 0.13) % 0.3) end
        elseif name == "Embers" then
            for i = 1, FX_MAX_DOTS do f.dotsPool[i].BackgroundColor3 = t.warm:Lerp(t.accent, (i * 0.19) % 0.45) end
        elseif name == "Matrix" then
            for i = 1, FX_MAX_TEXTS do f.textPool[i].TextColor3 = t.accent:Lerp(t.secondary, (i * 0.11) % 0.45) end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            for i = 1, FX_MAX_WAVES do
                local wv = f.wavePool[i]
                local pair = (i % 2 == 0)
                wv.grad.Color = ColorSequence.new(
                    (pair and t.secondary or t.accent):Lerp(t.base, isAurora and 0.2 or 0.4),
                    (pair and t.accent or t.primary or t.accent):Lerp(t.base, isAurora and 0.35 or 0.55)
                )
            end
        end
    end

    local function stepScreenFx(dt)
        local f = fx
        if not f then return end
        local wantOpen = (mode == "open") and 1 or 0
        f.open += (wantOpen - f.open) * (1 - math.exp(-dt * 9))
        if math.abs(wantOpen - f.open) < 0.004 then f.open = wantOpen end

        local requested = tostring(state.screenFx or "None")
        local valid = false
        for _, n in ipairs(OPT.screenFxList) do if n == requested then valid = true; break end end
        if not valid then requested = "None" end

        if requested ~= f.active then
            f.fade = math.max(0, f.fade - dt / 0.15)
            if f.fade <= 0.001 then
                f.fade = 0
                fxRebuild(f, requested)
            end
        elseif f.active ~= "None" then
            f.fade = math.min(1, f.fade + dt / 0.16)
        else
            f.fade = 0
        end

        local eff = f.open * f.fade
        if f.active == "None" and f.fade <= 0.001 then
            f.layer.Visible = false
            if f.layer:IsA("CanvasGroup") then f.layer.GroupTransparency = 1 end
            return
        end
        if f.open <= 0.001 then
            f.layer.Visible = false
            if f.layer:IsA("CanvasGroup") then f.layer.GroupTransparency = 1 end
            return
        end
        if eff <= 0.001 and f.fade <= 0.001 then
            f.layer.Visible = false
            return
        end
        f.layer.Visible = true
        if f.layer:IsA("CanvasGroup") then f.layer.GroupTransparency = 1 - eff end
        if f.open <= 0.001 then return end

        f.t += dt
        local t = f.t
        local intensity = math.clamp(tonumber(state.screenFxIntensity) or 1, 0.2, 2)
        local speed = math.clamp(tonumber(state.screenFxSpeed) or 1, 0.25, 3)
        local wind = math.clamp(tonumber(state.screenFxWind) or 0.35, -1, 1)
        local sizeMul = math.clamp(tonumber(state.screenFxSize) or 1, 0.5, 2)
        local name = f.active
        local parts = f.parts

        if name == "Snow" then
            local count = math.clamp(math.floor(120 * intensity + 0.5), 10, FX_MAX_DOTS)
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    p.x = p.x + (wind * 0.13 + math.sin(t * p.sway + p.phase) * 0.035) * dt * speed * p.depth
                    p.y = p.y + p.vy * p.depth * dt * speed
                    if p.y > 1.06 then p.y = -0.06; p.x = math.random() end
                    if p.x > 1.08 then p.x = p.x - 1.16 elseif p.x < -0.08 then p.x = p.x + 1.16 end
                    local sz = math.max(1, (2 + p.depth * 3.0) * sizeMul)
                    d.Size = UDim2.fromOffset(sz, sz)
                    d.Position = UDim2.fromScale(p.x, p.y)
                    d.BackgroundTransparency = 0.25 + (1 - math.min(1, p.depth * 0.6)) * 0.45
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Rain" then
            local count = math.clamp(math.floor(140 * intensity + 0.5), 10, FX_MAX_DOTS)
            local vx = wind * 0.55 + 0.12
            local rot = -math.deg(math.atan2(vx, 1.0))
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    p.x = p.x + vx * dt * speed
                    p.y = p.y + p.vy * dt * speed
                    if p.y > 1.08 then p.y = -0.08; p.x = math.random() end
                    if p.x > 1.06 then p.x = p.x - 1.12 elseif p.x < -0.06 then p.x = p.x + 1.12 end
                    local h = (12 + p.vy * 9) * sizeMul
                    d.Size = UDim2.fromOffset(math.max(1, 1.3 * sizeMul * p.w), h)
                    d.Position = UDim2.fromScale(p.x, p.y)
                    d.Rotation = rot
                    d.BackgroundTransparency = p.alpha
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Sakura" then
            local count = math.clamp(math.floor(72 * intensity + 0.5), 8, FX_MAX_DOTS)
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    p.x = p.x + (wind * 0.14 + math.sin(t * p.sway + p.phase) * 0.055) * dt * speed * p.depth
                    p.y = p.y + p.vy * dt * speed * p.depth
                    p.rot = (p.rot + p.spin * dt * speed) % 360
                    if p.y > 1.07 then p.y = -0.07; p.x = math.random() end
                    if p.x > 1.09 then p.x = p.x - 1.18 elseif p.x < -0.09 then p.x = p.x + 1.18 end
                    local sz = math.max(2, (5 + p.depth * 5) * sizeMul)
                    d.Size = UDim2.fromOffset(sz, sz * 0.72)
                    d.Position = UDim2.fromScale(p.x, p.y)
                    d.Rotation = p.rot
                    d.BackgroundTransparency = p.alpha
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Stars" then
            local count = math.clamp(math.floor(130 * intensity + 0.5), 10, FX_MAX_DOTS)
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    local sz = math.max(1, p.size * sizeMul)
                    d.Size = UDim2.fromOffset(sz, sz)
                    d.Position = UDim2.fromScale(p.x, p.y)
                    d.BackgroundTransparency = 0.3 + 0.45 * (0.5 + 0.5 * math.sin(t * p.tw * speed + p.phase))
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Fireflies" then
            local count = math.clamp(math.floor(42 * intensity + 0.5), 5, FX_MAX_DOTS)
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    p.ay = p.ay - (0.006 + p.depth * 0.004) * dt * speed
                    if p.ay < -0.06 then p.ay = 1.06; p.ax = math.random() end
                    local x = p.ax + math.sin(t * 0.36 * speed + p.phase) * 0.07 * p.depth
                    local y = p.ay + math.cos(t * 0.28 * speed + p.phase * 1.7) * 0.05 * p.depth
                    local sz = math.max(2, p.size * sizeMul)
                    d.Size = UDim2.fromOffset(sz, sz)
                    d.Position = UDim2.fromScale(x, y)
                    d.BackgroundTransparency = 0.2 + 0.5 * (0.5 + 0.5 * math.sin(t * 2.3 * speed + p.phase * 3))
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Embers" then
            local count = math.clamp(math.floor(84 * intensity + 0.5), 8, FX_MAX_DOTS)
            for i = 1, count do
                local p, d = parts[i], f.dotsPool[i]
                if p and d then
                    p.x = p.x + (wind * 0.08 + math.sin(t * 2 + p.phase) * 0.025) * dt * speed
                    p.y = p.y - p.vy * dt * speed
                    if p.y < -0.06 then p.y = 1.06; p.x = math.random() end
                    if p.x > 1.06 then p.x = p.x - 1.12 elseif p.x < -0.06 then p.x = p.x + 1.12 end
                    local sz = math.max(1.5, p.size * sizeMul)
                    d.Size = UDim2.fromOffset(sz, sz)
                    d.Position = UDim2.fromScale(p.x, p.y)
                    d.BackgroundTransparency = 0.15 + math.clamp(p.y, 0, 1) * 0.55
                    d.Visible = true
                end
            end
            for i = count + 1, FX_MAX_DOTS do f.dotsPool[i].Visible = false end
        elseif name == "Matrix" then
            local count = math.clamp(math.floor(56 * intensity + 0.5), 4, FX_MAX_TEXTS)
            for i = 1, count do
                local p, tl = parts[i], f.textPool[i]
                if p and tl then
                    p.y = p.y + p.vy * dt * speed
                    p.nextAt = p.nextAt - dt * speed
                    if p.y > 1.06 then p.y = -0.06; p.x = ((i - 0.5) / FX_MAX_TEXTS) + (math.random() - 0.5) * 0.008 end
                    if p.nextAt <= 0 then
                        p.nextAt = 0.06 + math.random() * 0.14
                        p.char = FX_CHARS[math.random(1, #FX_CHARS)]
                        tl.Text = p.char
                    end
                    tl.TextSize = math.max(8, math.floor(14 * sizeMul + 0.5))
                    tl.Size = UDim2.fromOffset(18 * sizeMul, 22 * sizeMul)
                    tl.Position = UDim2.fromScale(p.x, p.y)
                    tl.TextTransparency = -0.02 + math.clamp(p.y, 0, 1) * 0.45
                    tl.Visible = true
                end
            end
            for i = count + 1, FX_MAX_TEXTS do f.textPool[i].Visible = false end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            local count = math.clamp(math.floor((isAurora and 3 or 4) * intensity + 0.5), 1, FX_MAX_WAVES)
            for i = 1, count do
                local p, wv = parts[i], f.wavePool[i]
                if p and wv then
                    local ph = p.phase
                    if isAurora then
                        local x = (0.13 + (i - 1) * 0.27) + math.sin(t * 0.19 * speed + ph) * 0.09
                        wv.frame.Position = UDim2.fromScale(x, 0.5 + math.cos(t * 0.13 * speed + ph) * 0.04)
                        wv.frame.Rotation = p.baseRot + math.sin(t * 0.16 * speed + ph) * 7
                        wv.frame.BackgroundTransparency = 0.2 + 0.12 * math.sin(t * 0.4 * speed + ph)
                        wv.grad.Rotation = 90 + math.sin(t * 0.2 * speed + ph) * 12
                    else
                        wv.frame.Position = UDim2.fromScale(
                            0.5 + math.sin(t * 0.055 * speed + ph) * 0.2,
                            0.5 + math.cos(t * 0.04 * speed + ph * 1.3) * 0.14)
                        wv.frame.Rotation = p.baseRot + t * 3.5 * speed * p.dir
                        wv.frame.BackgroundTransparency = 0.5 + 0.1 * math.sin(t * 0.25 * speed + ph)
                        wv.grad.Rotation = (t * 9 * speed * p.dir) % 360
                    end
                    wv.frame.Visible = true
                end
            end
            -- always hide the unused wave slots (count is based on the effect)
            local wantedWaves = (isAurora and 3 or 4)
            for i = 1, FX_MAX_WAVES do
                if i > wantedWaves then f.wavePool[i].frame.Visible = false end
            end
        end
    end

    --========================================================
    -- window shell + background effect
    --========================================================
    local function buildBgFx()
        bgFx = new("Frame", windowBg, {
            Name = "BackgroundFx", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
        })
        bgFx.ZIndex = 1
        local grad = new("Frame", bgFx, {
            Name = "GradientLayer", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0,
        })
        local g = new("UIGradient", grad, {
            Rotation = 35,
            Color = ColorSequence.new(theme.base:Lerp(theme.accent, 0.18), theme.base:Lerp(theme.secondary, 0.10)),
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.55),
                NumberSequenceKeypoint.new(0.5, 0.25),
                NumberSequenceKeypoint.new(1, 0.7),
            }),
        })
        local stars = new("Frame", bgFx, {
            Name = "StarsLayer", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
        })
        local starList = {}
        for i = 1, 22 do
            local dot = new("Frame", stars, {
                Size = UDim2.fromOffset(i % 3 == 0 and 3 or 2, i % 3 == 0 and 3 or 2),
                Position = UDim2.fromScale(math.random(), math.random()),
                BackgroundColor3 = theme.pale, BackgroundTransparency = 0.4 + math.random() * 0.4,
                BorderSizePixel = 0,
            })
            starList[#starList + 1] = { obj = dot, phase = math.random() * math.pi * 2, speed = 0.6 + math.random() * 1.4 }
        end
        local particles = new("Frame", bgFx, {
            Name = "ParticlesLayer", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
        })
        local partList = {}
        for i = 1, 10 do
            local dot = new("Frame", particles, {
                Size = UDim2.fromOffset(4 + (i % 3), 4 + (i % 3)),
                Position = UDim2.fromScale(math.random(), math.random()),
                BackgroundColor3 = theme.accent, BackgroundTransparency = 0.55,
                BorderSizePixel = 0,
            })
            round(dot, 4)
            partList[#partList + 1] = {
                obj = dot, x = math.random(), y = math.random(),
                speed = 0.02 + math.random() * 0.04, phase = math.random() * 6.28,
            }
        end
        return {
            grad = grad, gradGradient = g, stars = stars, starList = starList,
            particles = particles, partList = partList, elapsed = 0,
        }
    end

    local bgState = nil
    local function applyBgEffectFx()
        if not bgState then return end
        local fx = bgState
        local effect = state.bgEffect or "Gradient"
        fx.grad.Visible = effect == "Gradient"
        fx.stars.Visible = effect == "Stars"
        fx.particles.Visible = effect == "Particles"
        local glow = math.clamp(tonumber(state.glow) or 0.6, 0, 1)
        local op = math.clamp(tonumber(state.opacity) or 1, 0.3, 1)
        fx.grad.BackgroundTransparency = 1 - (0.14 + glow * 0.18) * op
        fx.gradGradient.Color = ColorSequence.new(
            theme.base:Lerp(theme.accent, 0.18),
            theme.base:Lerp(theme.secondary, 0.10)
        )
        for _, s in ipairs(fx.starList) do
            s.obj.BackgroundColor3 = theme.pale
        end
        for _, p in ipairs(fx.partList) do
            p.obj.BackgroundColor3 = theme.accent
        end
    end

    local function stepBgFx(dt)
        if not bgState then return end
        if not (state.sparks and mode == "open") then return end
        bgState.elapsed += dt
        local t = bgState.elapsed
        local effect = state.bgEffect or "Gradient"
        if effect == "Gradient" then
            bgState.gradGradient.Rotation = (35 + t * 12) % 360
            bgState.gradGradient.Color = ColorSequence.new(
                theme.base:Lerp(theme.accent, 0.18),
                theme.base:Lerp(theme.secondary, 0.10)
            )
        elseif effect == "Stars" then
            for _, s in ipairs(bgState.starList) do
                s.obj.BackgroundTransparency = 0.35 + 0.45 * (0.5 + 0.5 * math.sin(t * s.speed + s.phase))
            end
        elseif effect == "Particles" then
            for _, p in ipairs(bgState.partList) do
                p.y -= p.speed * dt
                if p.y < -0.05 then p.y = 1.05 end
                local x = p.x + math.sin(t * 0.6 + p.phase) * 0.02
                p.obj.Position = UDim2.fromScale(x, p.y)
            end
        end
    end

    local function updateWindowScale()
        local openE = channels.open and channels.open.cur or 1
        if windowScale then
            windowScale.Scale = fitScale * (0.95 + 0.05 * clamp01(openE))
        end
    end

    local function buildWindow()
        local parent = menuParent()
        if not parent then return false end
        local old = parent:FindFirstChild("BysterSCP")
        if old then pcall(function() old:Destroy() end) end

        menuGui = new("ScreenGui", parent, {
            Name = "BysterSCP", ResetOnSpawn = false, IgnoreGuiInset = true,
            DisplayOrder = 150, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        protectGui(menuGui)
        fx = buildScreenFx(menuGui)
        viewport = new("Frame", menuGui, {
            Name = "Viewport", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 2,
        })

        window = group(viewport, 0, 0, W, H)
        window.Name = "Window"
        windowScale = new("UIScale", window, { Scale = 1 })
        windowBg = rect(window, 0, 0, W, H, "base", 16)
        windowBg.Name = "Background"
        windowBg.ClipsDescendants = true
        opacityTargets[#opacityTargets + 1] = windowBg
        windowBgStroke = stroke(windowBg, "line", 1, 0.1)
        bgState = buildBgFx()

        -- sidebar
        local sidebar = rect(window, 0, 0, SIDEBAR, H, "base", 16)
        sidebar.Name = "Sidebar"
        sidebar.ZIndex = 2
        opacityTargets[#opacityTargets + 1] = sidebar
        rect(sidebar, SIDEBAR - 1, 0, 1, H, "line").BackgroundTransparency = 0.4

        local brand = rect(sidebar, 0, 0, SIDEBAR, 86, nil, nil)
        brand.Name = "Brand"
        brand.ZIndex = 3
        local avatarFrame = rect(brand, 14, 13, 60, 60, "raised", 12)
        avatarFrame.ZIndex = 3
        local avatarFallback = label(avatarFrame, string.upper(string.sub(LP.Name, 1, 1)), 0, 0, 60, 60, S_BRAND, "pale", true, center)
        avatarFallback.ZIndex = 4
        local avatarPhoto = new("ImageLabel", avatarFrame, {
            Name = "Avatar", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 5,
        })
        round(avatarPhoto, 12)
        local avatarStroke = new("UIStroke", avatarFrame, {
            Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        gradient(avatarStroke, theme.accent, theme.secondary, 45)
        task.spawn(function()
            local ok, url = pcall(function()
                return Players:GetUserThumbnailAsync(LP.UserId, Enum.ThumbnailType.AvatarThumbnail, Enum.ThumbnailSize.Size150x150)
            end)
            if ok and url and url ~= "" and avatarPhoto.Parent then
                avatarPhoto.Image = url
                local function loaded() avatarFallback.Visible = not avatarPhoto.IsLoaded end
                avatarPhoto:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
                loaded()
            end
        end)
        if LP.UserId and LP.UserId > 0 then
            pcall(function()
                avatarPhoto.Image = string.format("rbxthumb://type=AvatarThumbnail&id=%d&w=150&h=150", LP.UserId)
            end)
        end
        label(brand, "BysterHub", 84, 20, SIDEBAR - 92, 26, S_BRAND, "ink", true)
        label(brand, "v" .. VERSION .. " · UI preview", 85, 47, SIDEBAR - 92, 16, S_CAP, "dim")

        -- categories
        local ROW_STEP = 46
        local ROW_HH = 42
        local rowTop = 100
        local function rowY(index)
            if index <= 4 then return rowTop + (index - 1) * ROW_STEP end
            return rowTop + 4 * ROW_STEP + 26 + (index - 5) * ROW_STEP
        end

        label(sidebar, "MAIN", 20, 86, 120, 14, S_CAP, "dim", true)
        label(sidebar, "OTHER", 20, rowTop + 4 * ROW_STEP + 8, 120, 14, S_CAP, "dim", true)

        tabPill = rect(sidebar, 12, rowY(1), SIDEBAR - 24, ROW_HH, "accent", 10)
        tabPill.Name = "TabIndicator"
        tabPill.ZIndex = 2
        tabGrad = new("UIGradient", tabPill, { Rotation = 0 })

        for i, cat in ipairs(cats) do
            local row = new("TextButton", sidebar, {
                Position = UDim2.fromOffset(12, rowY(i)), Size = UDim2.fromOffset(SIDEBAR - 24, ROW_HH),
                BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
                Text = "", ZIndex = 4,
            })
            local hover = rect(row, 0, 0, SIDEBAR - 24, ROW_HH, "ink", 10)
            hover.BackgroundTransparency = 1
            hover.ZIndex = 3
            local icon = makeIcon(row, cat.icon, 22)
            icon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            icon.holder.Position = UDim2.fromOffset(22, ROW_HH / 2)
            icon.holder.ZIndex = 5
            icon.img.ZIndex = 5
            icon.fallback.ZIndex = 5
            icon.setColor(theme.dim)
            local title = label(row, cat.name, 46, 0, SIDEBAR - 24 - 52, ROW_HH, S_TITLE, "ink", false)
            title.ZIndex = 5
            local function activeValue()
                local c = channels["catActive" .. i]
                return c and c.cur or ((i == activeCat) and 1 or 0)
            end
            local function applyRow(v)
                local hv = channels["catHover" .. i] and channels["catHover" .. i].cur or 0
                title.TextColor3 = theme.ink:Lerp(theme.accent, hv):Lerp(theme.onAccent, v)
                icon.setColor(theme.dim:Lerp(theme.accent, hv):Lerp(theme.onAccent, v))
                title.Font = (v > 0.45 or (hv > 0.55 and v < 0.1)) and FONT_B or FONT
                hover.Visible = v < 0.5
            end
            local function bindRow()
                applyRow(activeValue())
            end
            local function hoverRow(v)
                hover.BackgroundTransparency = 1 - 0.08 * v
                applyRow(activeValue())
            end
            row.MouseEnter:Connect(function()
                anim("catHover" .. i, 1, 0.12, "outQuart", hoverRow)
            end)
            row.MouseLeave:Connect(function()
                anim("catHover" .. i, 0, 0.14, "outQuart", hoverRow)
            end)
            categoryRows[i] = { row = row, icon = icon, title = title, hover = hover, bind = bindRow, apply = applyRow, cat = cat }
            catButtons[i] = row
            row.Activated:Connect(function()
                if activeCat == i and (searchBox == nil or searchBox.Text == "") then
                    closeSettingsNow()
                    return
                end
                if searchBox then searchBox.Text = "" end
                closeSettingsNow()
                switchCategory(i)
            end)
        end

        rect(sidebar, 14, H - 70, SIDEBAR - 28, 1, "line").BackgroundTransparency = 0.5
        label(sidebar, "R-Ctrl · menu    K · hide", 20, H - 64, SIDEBAR - 32, 16, S_CAP, "dim")
        local exitRow = new("TextButton", sidebar, {
            Position = UDim2.fromOffset(12, H - 44), Size = UDim2.fromOffset(SIDEBAR - 24, 34),
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", ZIndex = 4,
        })
        local exitHover = rect(exitRow, 0, 0, SIDEBAR - 24, 34, "ink", 10)
        exitHover.BackgroundTransparency = 1
        exitHover.ZIndex = 3
        local exitIcon = label(exitRow, "⏻", 8, 0, 28, 34, S_TITLE, "dim", true, center)
        exitIcon.ZIndex = 5
        local exitText = label(exitRow, "Hide menu", 46, 0, 140, 34, S_TITLE, "ink", false)
        exitText.ZIndex = 5
        local exitSc = new("UIScale", exitRow, { Scale = 1 })
        exitRow.MouseEnter:Connect(function()
            anim("exitHover", 1, 0.12, "outQuart", function(v)
                exitHover.BackgroundTransparency = 1 - 0.08 * v
                exitSc.Scale = 1 + 0.02 * v
            end)
        end)
        exitRow.MouseLeave:Connect(function()
            anim("exitHover", 0, 0.14, "outQuart", function(v)
                exitHover.BackgroundTransparency = 1 - 0.08 * v
                exitSc.Scale = 1 + 0.02 * v
            end)
        end)
        exitRow.Activated:Connect(function() setMode("hidden") end)

        -- topbar: search + palette + settings (no FPS)
        local mainRight = SIDEBAR + MAIN_W
        local topBtnSize = 30
        local gearBtnX = mainRight - PAD - topBtnSize
        local paletteBtnX = gearBtnX - topBtnSize - 8
        local searchW = MAIN_W - PAD * 2 - (topBtnSize * 2 + 8) - 10
        local searchFrame = rect(window, SIDEBAR + PAD, 18, searchW, 36, "field", 10)
        searchFrame.Name = "Search"
        searchFrame.ZIndex = 5
        stroke(searchFrame, "line", 1, 0.25)
        local magCircle = new("Frame", searchFrame, {
            Position = UDim2.fromOffset(11, 11), Size = UDim2.fromOffset(11, 11),
            BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5,
        })
        round(magCircle, 6)
        magStroke = new("UIStroke", magCircle, {
            Thickness = 1.4, Color = theme.dim, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        magHandle = new("Frame", searchFrame, {
            Position = UDim2.fromOffset(21, 21), Size = UDim2.fromOffset(5, 1.5),
            BackgroundColor3 = theme.dim, BorderSizePixel = 0, Rotation = 45, ZIndex = 5,
        })
        round(magHandle, 1)
        searchBox = new("TextBox", searchFrame, {
            Position = UDim2.fromOffset(32, 0), Size = UDim2.fromOffset(searchW - 78, 36),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
            PlaceholderText = "Search", PlaceholderColor3 = theme.dim,
            TextColor3 = theme.ink, TextSize = S_TITLE, Font = FONT,
            ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
        })
        searchCount = label(searchFrame, "", searchW - 96, 0, 86, 36, S_CAP, "dim", false, right)
        searchCount.ZIndex = 6
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            if applyFilterInstant then
                applyFilterInstant(true)
                contentShow(8)
            end
        end)

        local function topButton(x, iconName, onClick)
            local btn = new("TextButton", window, {
                Position = UDim2.fromOffset(x, 20), Size = UDim2.fromOffset(topBtnSize, topBtnSize),
                BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                AutoButtonColor = false, ZIndex = 7,
            })
            local bg = rect(btn, 0, 0, topBtnSize, topBtnSize, "raised", 8)
            bg.BackgroundTransparency = 1
            bg.ZIndex = 6
            local bgStroke = stroke(bg, "line", 1, 0.35)
            bgStroke.Transparency = 1
            local icon = makeIcon(btn, iconName, 18)
            icon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            icon.holder.Position = UDim2.fromScale(0.5, 0.5)
            icon.holder.ZIndex = 7
            icon.img.ZIndex = 7
            icon.fallback.ZIndex = 7
            icon.setColor(theme.dim)
            icon.tintKey = "dim"
            local sc = new("UIScale", btn, { Scale = 1 })
            local key = "topBtn" .. x
            btn.MouseEnter:Connect(function()
                anim(key, 1, 0.14, "outQuart", function(v)
                    bg.BackgroundTransparency = 1 - 0.9 * v
                    bgStroke.Transparency = 1 - 0.6 * v
                    icon.setColor(theme.dim:Lerp(theme.ink, v))
                end)
            end)
            btn.MouseLeave:Connect(function()
                anim(key, 0, 0.16, "outQuart", function(v)
                    bg.BackgroundTransparency = 1 - 0.9 * v
                    bgStroke.Transparency = 1 - 0.6 * v
                    icon.setColor(theme.dim:Lerp(theme.ink, v))
                    anim(key .. "p", 1, 0.14, "outBack", function(pv) sc.Scale = 0.94 + 0.06 * pv end)
                end)
            end)
            btn.MouseButton1Down:Connect(function()
                anim(key .. "p", 0, 0.08, "outQuart", function(v) sc.Scale = 0.94 + 0.06 * v end)
            end)
            btn.MouseButton1Up:Connect(function()
                anim(key .. "p", 1, 0.14, "outBack", function(v) sc.Scale = 0.94 + 0.06 * v end)
            end)
            btn.Activated:Connect(onClick)
            return btn
        end

        local paletteBtn = topButton(paletteBtnX, "style", function()
            state.palette = ((tonumber(state.palette) or 1) % #palettes) + 1
            closeSettingsNow()
            closeConfigsNow()
            refresh()
            markDirty()
        end)
        local settingsBtn = topButton(gearBtnX, "settings", function()
            if searchBox then searchBox.Text = "" end
            closeSettingsNow()
            switchCategory(9)
        end)
        paletteBtn.Name, settingsBtn.Name = "PaletteButton", "SettingsButton"

        rect(window, SIDEBAR, TOPBAR - 1, W - SIDEBAR, 1, "line").BackgroundTransparency = 0.35
        rect(window, W - ACTIVE_W, 0, 1, H, "line").BackgroundTransparency = 0.45

        -- content pane
        content = group(window, SIDEBAR, TOPBAR, MAIN_W, H - TOPBAR)
        content.Name = "ContentGroup"
        content.ZIndex = 3
        scroll = new("ScrollingFrame", content, {
            Name = "Content", Position = UDim2.fromOffset(PAD, PAD),
            Size = UDim2.fromOffset(MAIN_W - PAD * 2, H - TOPBAR - PAD * 2),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 3,
            VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        })
        gridLayout = new("UIGridLayout", scroll, {
            CellSize = UDim2.fromOffset(DENSITY.Normal.w, DENSITY.Normal.h),
            CellPadding = UDim2.fromOffset(DENSITY.Normal.gap, DENSITY.Normal.gap),
            SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Left,
            VerticalAlignment = Enum.VerticalAlignment.Top,
        })

        -- active panel
        local activePanel = rect(window, W - ACTIVE_W, 0, ACTIVE_W, H, "base", 16)
        activePanel.Name = "ActivePanel"
        activePanel.BackgroundTransparency = 1
        activePanel.ZIndex = 2
        local activeTitle = label(window, "Active", W - ACTIVE_W + 16, 22, 120, 28, S_HEAD, "ink", true)
        activeTitle.ZIndex = 5
        countBadge = rect(window, W - 16 - 36, 25, 36, 22, "accent", 7)
        countBadge.ZIndex = 5
        countGrad = new("UIGradient", countBadge, { Rotation = 0 })
        countLabel = label(countBadge, "0", 0, 0, 36, 22, S_CAP, "onAccent", true, center)
        countLabel.ZIndex = 6

        activeScroll = new("ScrollingFrame", window, {
            Name = "ActiveList", Position = UDim2.fromOffset(W - ACTIVE_W + PAD, TOPBAR + PAD),
            Size = UDim2.fromOffset(ACTIVE_W - PAD * 2, H - TOPBAR - PAD * 2),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 5,
        })
        activeRowW = ACTIVE_W - PAD * 2
        emptyLabel = label(window, "No active functions", W - ACTIVE_W, TOPBAR + 64, ACTIVE_W, 40, S_CAP, "dim", false, center)
        emptyLabel.TextWrapped = true
        emptyLabel.TextTruncate = Enum.TextTruncate.None
        emptyLabel.ZIndex = 5

        -- toast (bottom center)
        toastLabel = label(window, "", SIDEBAR + PAD, H - 30, MAIN_W - PAD * 2, 20, S_CAP, "pale", true, center)
        toastLabel.ZIndex = 30
        toastLabel.TextTransparency = 1
        toastLabel.Visible = false
        toastLabel.AnchorPoint = Vector2.new(0, 1)
        toastLabel.Position = UDim2.fromOffset(SIDEBAR + PAD, H - 10)

        -- smooth scroll registry
        mainScroll = addScroll(scroll, "main")
        addScroll(activeScroll, "active")

        return true
    end

    if not buildWindow() then
        return nil
    end

    --========================================================
    -- geometry / drag persistence / smooth scroll
    --========================================================
    place = function(x, y)
        local size = viewSize()
        local w, h = W * fitScale, H * fitScale
        x = math.clamp(x, 0, math.max(0, size.X - w))
        y = math.clamp(y, 0, math.max(0, size.Y - h))
        origin = Vector2.new(x, y)
        window.Position = UDim2.fromOffset(math.round(x), math.round(y))
        updatePanelPos()
        if configsFrame and configsFrame.Visible then updateConfigsPos() end
    end

    updatePanelPos = function()
        if not panelFrame then return end
        local size = viewSize()
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local pw = PANEL_W * fitScale
        local ph = (panelFrame:GetAttribute("PanelHeight") or 300) * fitScale
        local px1 = ox - pw - 12
        local side = -1
        if px1 < 8 then
            px1 = ox + W * fitScale + 12
            side = 1
        end
        px1 = math.clamp(px1, 8, math.max(8, size.X - pw - 8))
        local py1 = math.clamp(oy + 16, 8, math.max(8, size.Y - ph - 8))
        panelFrame:SetAttribute("PanelX", px1)
        panelFrame:SetAttribute("PanelY", py1)
        panelFrame:SetAttribute("PanelSide", side)
        local openE = clamp01(channels.panelOpen and channels.panelOpen.cur or 0)
        if panelScale then panelScale.Scale = fitScale * (0.96 + 0.04 * openE) end
        local slide = (1 - easeFns.outQuart(openE)) * 16 * side
        panelFrame.Position = UDim2.fromOffset(math.round(px1 + slide), math.round(py1))
    end

    updateConfigsPos = function()
        if not configsFrame then return end
        local size = viewSize()
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local pw = PANEL_W * fitScale
        local ph = (configsFrame:GetAttribute("PanelHeight") or 360) * fitScale
        local px1 = ox - pw - 12
        local side = -1
        if px1 < 8 then
            px1 = ox + W * fitScale + 12
            side = 1
        end
        px1 = math.clamp(px1, 8, math.max(8, size.X - pw - 8))
        local py1 = math.clamp(oy + 16, 8, math.max(8, size.Y - ph - 8))
        configsFrame:SetAttribute("PanelX", px1)
        configsFrame:SetAttribute("PanelY", py1)
        configsFrame:SetAttribute("PanelSide", side)
        local openE = clamp01(channels.configsOpen and channels.configsOpen.cur or 0)
        if configsScale then configsScale.Scale = fitScale * (0.96 + 0.04 * openE) end
        local slide = (1 - easeFns.outQuart(openE)) * 16 * side
        configsFrame.Position = UDim2.fromOffset(math.round(px1 + slide), math.round(py1))
    end

    fit = function(recenter)
        if not viewport then return end
        local size = viewSize()
        local last = fitScale
        local zoom = tonumber(state.zoom) or 85
        local s = math.max(0.3, math.min(zoom / 100, (size.X - 16) / W, (size.Y - 16) / H))
        fitScale = s
        updateWindowScale()
        if not origin then
            local nx, ny = tonumber(state.menuNX) or -1, tonumber(state.menuNY) or -1
            if nx >= 0 and ny >= 0 then
                place(nx * math.max(0, size.X - W * s), ny * math.max(0, size.Y - H * s))
            else
                place((size.X - W * s) / 2, (size.Y - H * s) / 2)
            end
        elseif recenter then
            place((size.X - W * s) / 2, (size.Y - H * s) / 2)
            state.menuNX, state.menuNY = -1, -1
        else
            place(origin.X + (last - s) * W / 2, origin.Y + (last - s) * H / 2)
        end
        if panelFrame and panelFrame.Visible then updatePanelPos() end
        if configsFrame and configsFrame.Visible then updateConfigsPos() end
        if relayoutTiles then relayoutTiles() end
    end

    local function moveToSavedPosition(animate)
        if not origin then return end
        local nx, ny = tonumber(state.menuNX) or -1, tonumber(state.menuNY) or -1
        if nx < 0 or ny < 0 then return end
        local size = viewSize()
        local spanX = math.max(0, size.X - W * fitScale)
        local spanY = math.max(0, size.Y - H * fitScale)
        local tx, ty = nx * spanX, ny * spanY
        if animate and state.motion and (math.abs(tx - origin.X) > 1 or math.abs(ty - origin.Y) > 1) then
            stopChannel("winSnapX")
            stopChannel("winSnapY")
            anim("winPosX", tx, 0.28, "outQuart", function(v) place(v, origin.Y) end)
            anim("winPosY", ty, 0.28, "outQuart", function(v) place(origin.X, v) end)
        else
            place(tx, ty)
        end
    end

    local function saveWindowPos()
        if not origin then return end
        local size = viewSize()
        local spanX = size.X - W * fitScale
        local spanY = size.Y - H * fitScale
        state.menuNX = spanX > 1 and clamp01(origin.X / spanX) or 0
        state.menuNY = spanY > 1 and clamp01(origin.Y / spanY) or 0
        markDirty()
    end

    local function scrollMax(s)
        local canvasH = s.frame.AbsoluteCanvasSize.Y
        if not canvasH or canvasH <= 0 then canvasH = s.frame.CanvasSize.Y.Offset end
        return math.max(0, canvasH - s.frame.AbsoluteSize.Y)
    end
    local function resetScroll(s)
        if not s then return end
        s.target, s.pos = 0, 0
        s.frame.CanvasPosition = Vector2.new(0, 0)
    end
    local function stepScrolls(dt)
        local k = 1 - math.exp(-dt * 15)
        for _, s in ipairs(scrolls) do
            s.max = scrollMax(s)
            if s.target > s.max then s.target = s.max end
            if s.target < 0 then s.target = 0 end
            if math.abs(s.target - s.pos) > 0.05 then
                s.pos += (s.target - s.pos) * k
                s.frame.CanvasPosition = Vector2.new(0, s.pos)
            elseif s.pos ~= s.target then
                s.pos = s.target
                s.frame.CanvasPosition = Vector2.new(0, s.pos)
            end
            -- scrollbar fade on hover
            local isHover = hoveredScroll == s
            local target = isHover and 1 or 0
            if s.hover ~= target then
                s.hover += (target - s.hover) * math.min(1, dt * 10)
                if math.abs(target - s.hover) < 0.01 then s.hover = target end
                s.frame.ScrollBarThickness = 3 + math.floor(s.hover * 3 + 0.5)
                s.frame.ScrollBarImageTransparency = 1 - 0.85 * s.hover
            end
        end
    end

    --========================================================
    -- active functions panel rows
    --========================================================
    local function styleActiveRow(row)
        local t = theme
        row.title.TextColor3 = t.ink
        row.sub.TextColor3 = t.dim
        row.bar.BackgroundColor3 = t.accent
        row.card.BackgroundColor3 = t.activeCard
        row.cardGrad.Color = ColorSequence.new(t.cardTop, t.activeCard)
        row.stroke.Color = t.line
        row.stroke.Transparency = 0.3
        row.offBg.BackgroundColor3 = t.raised
        row.offGlyph.TextColor3 = t.dim
    end

    local function removeRow(row)
        if row.frame then row.frame:Destroy() end
        if activeMap[row.key] == row then activeMap[row.key] = nil end
    end

    local function makeActiveRow(def, animateIn)
        local key = def.key
        local row = { def = def, key = key, p = 0, y = nil, closing = false, dead = false }
        local frame = rect(activeScroll, 0, 0, activeRowW, 0, nil, nil)
        frame.ClipsDescendants = true
        frame.ZIndex = 5
        local card = rect(frame, 0, 0, activeRowW, ROW_H, "card", 10)
        card.ZIndex = 5
        local cardGrad = new("UIGradient", card, { Rotation = 90, Color = ColorSequence.new(theme.cardTop, theme.card) })
        local st = new("UIStroke", card, {
            Thickness = 1, Transparency = 0.3, Color = theme.line,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        local bar = rect(card, 0, 9, 3, ROW_H - 18, "accent", 2)
        bar.ZIndex = 6
        local title = label(card, def.title, 12, 6, activeRowW - 46, 20, S_TITLE, "ink", true)
        title.ZIndex = 6
        local catName = cats[def.cat] and cats[def.cat].name or "Function"
        local sub = label(card, catName, 12, 27, activeRowW - 46, 16, S_CAP, "dim")
        sub.ZIndex = 6
        local off = new("TextButton", card, {
            Position = UDim2.fromOffset(activeRowW - 30, 15), Size = UDim2.fromOffset(22, 22),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
            AutoButtonColor = false, ZIndex = 7,
        })
        local offBg = rect(off, 0, 0, 22, 22, "raised", 6)
        offBg.ZIndex = 6
        local offGlyph = label(off, "×", 0, 0, 22, 22, S_TITLE + 2, "dim", true, center)
        offGlyph.ZIndex = 7
        row.frame, row.card, row.cardGrad, row.stroke, row.bar = frame, card, cardGrad, st, bar
        row.title, row.sub, row.off, row.offBg, row.offGlyph = title, sub, off, offBg, offGlyph
        styleActiveRow(row)

        local function apply(v)
            v = clamp01(v)
            row.p = v
            local vis = v > 0.001
            frame.Visible = vis
            frame.Size = UDim2.fromOffset(activeRowW, math.max(0.5, ROW_H * v))
            local alpha = 1 - v
            card.Position = UDim2.fromOffset(-14 * alpha, 0)
            card.BackgroundTransparency = alpha
            bar.BackgroundTransparency = alpha
            title.TextTransparency = alpha
            sub.TextTransparency = alpha
            off.BackgroundTransparency = 1
            offBg.BackgroundTransparency = alpha
            offGlyph.TextTransparency = alpha
            st.Transparency = alpha + (1 - alpha) * 0.3
            row.dead = row.closing and v <= 0.001
        end
        row.apply = apply

        off.MouseEnter:Connect(function()
            anim("aoffHover_" .. key, 1, 0.12, "outQuart", function(v)
                offBg.BackgroundColor3 = theme.raised:Lerp(theme.muted, v)
                offGlyph.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        off.MouseLeave:Connect(function()
            anim("aoffHover_" .. key, 0, 0.14, "outQuart", function(v)
                offBg.BackgroundColor3 = theme.raised:Lerp(theme.muted, v)
                offGlyph.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        off.Activated:Connect(function()
            if row.dead or row.closing then return end
            state[key] = false
            markDirty()
            refresh()
        end)

        activeMap[key] = row
        if animateIn then
            activeRows[#activeRows + 1] = row
        else
            table.insert(activeRows, 1, row)
        end
        anim("arow_" .. key, 1, 0.26, "outQuart", apply)
        if not state.motion then apply(1) end
        return row
    end

    local function setCountDisplay(v)
        countLabel.Text = tostring(math.max(0, math.floor(v + 0.5)))
    end

    local function layoutActive(dt)
        local alpha = 1 - math.exp(-dt * 16)
        local removed = false
        for i = #activeRows, 1, -1 do
            local row = activeRows[i]
            if row.dead then
                table.remove(activeRows, i)
                removeRow(row)
                activeClosing = math.max(0, activeClosing - 1)
                removed = true
            end
        end
        local cursor = 0
        for _, row in ipairs(activeRows) do
            local targetY = cursor
            if row.y == nil then row.y = targetY end
            row.y += (targetY - row.y) * alpha
            if math.abs(targetY - row.y) < 0.05 then row.y = targetY end
            row.frame.Position = UDim2.fromOffset(0, math.floor(row.y + 0.5))
            cursor += (ROW_H + ROW_GAP) * row.p
        end
        local total = cursor
        if #activeRows > 0 then
            total -= ROW_GAP * activeRows[#activeRows].p
        end
        activeScroll.CanvasSize = UDim2.new(0, 0, 0, math.max(0, total))
        if removed and wantedCount == 0 and #activeRows == 0 then
            anim("emptyFade", 1, 0.2, "outCubic", function(v)
                emptyLabel.Visible = v > 0.01
                emptyLabel.TextTransparency = 1 - v
            end)
        end
    end

    --========================================================
    -- toast
    --========================================================
    local toastTimer = 0
    local function showToast(msg)
        if not toastLabel then return end
        toastLabel.Text = tostring(msg)
        toastLabel.Visible = true
        anim("toastIn", 1, 0.16, "outQuart", function(v) toastLabel.TextTransparency = 1 - v end)
        toastTimer = 1.7
    end

    --========================================================
    -- settings panel (floating, animated) + controls
    --========================================================
    local pbtnSeq = 0
    local function panelButton(parent, text, x, y, w, h, filled, click)
        local btn = new("TextButton", parent, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = filled and theme.accent or theme.raised,
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 66,
        })
        round(btn, 8)
        if filled then
            gradient(btn, theme.accent, theme.secondary, 0)
        else
            stroke(btn, "line", 1, 0.3)
        end
        local btnStroke = btn:FindFirstChildOfClass("UIStroke")
        local txt = label(btn, text, 0, 0, w, h, S_CAP + 1, filled and "onAccent" or "ink", true, center)
        txt.ZIndex = 67
        local sc = new("UIScale", btn, { Scale = 1 })
        pbtnSeq += 1
        local key = "pbtn_" .. pbtnSeq
        btn.MouseEnter:Connect(function()
            anim(key .. "h", 1, 0.12, "outQuart", function(v)
                if filled then
                    btn.BackgroundColor3 = theme.accent:Lerp(white, 0.12 * v)
                else
                    btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * v)
                    if btnStroke then btnStroke.Color = theme.line:Lerp(theme.accent, v) end
                end
            end)
        end)
        btn.MouseLeave:Connect(function()
            anim(key .. "h", 0, 0.14, "outQuart", function(v)
                if filled then
                    btn.BackgroundColor3 = theme.accent:Lerp(white, 0.12 * v)
                else
                    btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * v)
                    if btnStroke then btnStroke.Color = theme.line:Lerp(theme.accent, v) end
                end
                anim(key .. "p", 1, 0.14, "outBack", function(pv) sc.Scale = 0.95 + 0.05 * pv end)
            end)
        end)
        btn.MouseButton1Down:Connect(function()
            anim(key .. "p", 0, 0.08, "outQuart", function(v) sc.Scale = 0.95 + 0.05 * v end)
        end)
        btn.MouseButton1Up:Connect(function()
            anim(key .. "p", 1, 0.14, "outBack", function(v) sc.Scale = 0.95 + 0.05 * v end)
        end)
        btn.Activated:Connect(function()
            if click then click() end
        end)
        return btn
    end

    ensurePanel = function()
        if panelFrame then return end
        panelFrame = group(viewport, 0, 0, PANEL_W, 100)
        panelFrame.Name = "SettingsPanel"
        panelFrame.ZIndex = 60
        panelFrame.Visible = false
        panelScale = new("UIScale", panelFrame, { Scale = 1 })
        panelFrame:SetAttribute("PanelHeight", 100)
        anim("panelOpen", 0, 0, nil, function(v)
            local e = easeFns.outQuart(clamp01(v))
            if panelFrame then
                fadeGroup(panelFrame, 1 - e)
                panelScale.Scale = fitScale * (0.96 + 0.04 * e)
                local bx = panelFrame:GetAttribute("PanelX") or 0
                local by = panelFrame:GetAttribute("PanelY") or 0
                local side = panelFrame:GetAttribute("PanelSide") or -1
                panelFrame.Position = UDim2.fromOffset(
                    math.round(bx + (1 - e) * 16 * side), math.round(by))
                if v <= 0.002 and (channels.panelOpen.target or 0) == 0 then
                    panelFrame.Visible = false
                end
            end
        end)
    end

    closeSettingsNow = function()
        if panelFrame then
            local c = channels.panelOpen
            if c then
                c.cur, c.from, c.target = 0, 0, 0
                c.active = false
                c.done = nil
                for i = #activeKeys, 1, -1 do
                    if activeKeys[i] == "panelOpen" then table.remove(activeKeys, i); break end
                end
            end
            panelFrame.Visible = false
            fadeGroup(panelFrame, 1)
        end
        sliderDrag = nil
    end

    closeSettings = function()
        if not panelFrame or not panelFrame.Visible then return end
        anim("panelOpen", 0, 0.16, "inCubic", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(panelFrame, 1 - e)
            panelScale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = panelFrame:GetAttribute("PanelX") or 0
            local by = panelFrame:GetAttribute("PanelY") or 0
            local side = panelFrame:GetAttribute("PanelSide") or -1
            panelFrame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
            if v <= 0.002 and (channels.panelOpen.target or 0) == 0 then
                panelFrame.Visible = false
            end
        end)
        sliderDrag = nil
    end

    local function cycleKey(key, opts, delta)
        if type(opts) ~= "table" or #opts == 0 then return end
        local idx = 1
        for i, opt in ipairs(opts) do
            if opt == state[key] then idx = i; break end
        end
        idx = ((idx - 1 + delta) % #opts) + 1
        state[key] = opts[idx]
    end

    local function finishSlider()
        local activeDrag = sliderDrag
        sliderDrag = nil
        if activeDrag and activeDrag.value ~= state[activeDrag.key] then
            state[activeDrag.key] = activeDrag.value
            markDirty()
            refresh()
        end
    end

    panelContent = nil

    openSettings = function(def)
        if not def then return end
        ensurePanel()
        openConfigsPanelHide()
        local controls = {}
        if def.controls then
            for _, c in ipairs(def.controls) do controls[#controls + 1] = c end
        end
        local masterKey = def.key or def.cycle
        if masterKey then
            local hasMaster = false
            for _, c in ipairs(controls) do
                if c.key == masterKey then hasMaster = true; break end
            end
            if not hasMaster then
                if def.cycle then
                    table.insert(controls, 1, { type = "cycle", key = masterKey, label = "Selected", opts = def.opts })
                elseif type(state[masterKey]) == "boolean" then
                    table.insert(controls, 1, { type = "toggle", key = masterKey, label = "Enabled" })
                end
            end
        end
        local function controlHeight(c)
            if c.type == "slider" then return 46 end
            if c.type == "button" then return 32 end
            if c.type == "info" then return 24 end
            if c.type == "textbox" then return 62 end
            if c.type == "swatches" then return 58 end
            return 32
        end
        local need = 0
        for _, c in ipairs(controls) do need += controlHeight(c) + 8 end
        local infoH = 0
        if def.info then
            local lines = 1
            for _ in string.gmatch(def.info, "\n") do lines += 1 end
            infoH = math.max(40, lines * 17 + 12)
            need += infoH + 8
        end
        local size = viewSize()
        local maxBody = math.max(120, math.min(470, size.Y / math.max(0.3, fitScale) - 96))
        local bodyH = math.min(maxBody, math.max(44, need + 10))
        local panelH = 36 + bodyH + 20

        for _, child in ipairs(panelFrame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        panelFrame:SetAttribute("PanelHeight", panelH)
        panelFrame.Size = UDim2.fromOffset(PANEL_W, panelH)

        local header = rect(panelFrame, 0, 0, PANEL_W, 38, "accent", 12)
        header.ZIndex = 62
        gradient(header, theme.accent, theme.secondary, 0)
        local headIcon = makeIcon(header, "settings", 18)
        headIcon.holder.Position = UDim2.fromOffset(12, 10)
        headIcon.holder.ZIndex = 64
        headIcon.img.ZIndex = 64
        headIcon.fallback.ZIndex = 64
        headIcon.setColor(theme.onAccent)
        local headTitle = label(header, def.title, 38, 0, PANEL_W - 78, 38, S_TITLE, "onAccent", true, center)
        headTitle.ZIndex = 64
        headTitle.TextStrokeTransparency = 1
        local headClose = new("TextButton", header, {
            Position = UDim2.fromOffset(PANEL_W - 36, 5), Size = UDim2.fromOffset(28, 28),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×", TextSize = S_HEAD,
            Font = FONT_B, TextColor3 = theme.onAccent, AutoButtonColor = false, ZIndex = 65,
        })
        headClose.Activated:Connect(function() closeSettings() end)
        local headCloseSc = new("UIScale", headClose, { Scale = 1 })
        headClose.MouseEnter:Connect(function()
            anim("pHeadClose", 1, 0.12, "outQuart", function(v) headCloseSc.Scale = 1 + 0.15 * v end)
        end)
        headClose.MouseLeave:Connect(function()
            anim("pHeadClose", 0, 0.14, "outQuart", function(v) headCloseSc.Scale = 1 + 0.15 * v end)
        end)

        local body = rect(panelFrame, 0, 32, PANEL_W, panelH - 32, "body", 12)
        body.ZIndex = 62
        stroke(body, "line", 1, 0.25)

        local panelScroll = new("ScrollingFrame", body, {
            Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(PANEL_W - 24, panelH - 32 - 20),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.fromOffset(0, math.max(0, need + 10)),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 63,
        })
        addScroll(panelScroll, "panel")
        panelContent = panelScroll

        local innerW = PANEL_W - 24 - 6
        local rowYPos = 0
        panelBinds = {}
        local bindId = 0
        local function addBind(fn)
            panelBinds[#panelBinds + 1] = fn
            pcall(fn)
        end
        local function nextRow(h)
            local r = new("Frame", panelScroll, {
                Position = UDim2.fromOffset(0, rowYPos), Size = UDim2.fromOffset(innerW, h),
                BackgroundTransparency = 1, ZIndex = 64,
            })
            rowYPos += h + 8
            return r
        end

        if def.info then
            local row = nextRow(infoH)
            local note = label(row, def.info, 0, 0, innerW, infoH, S_CAP, "dim")
            note.TextWrapped = true
            note.TextTruncate = Enum.TextTruncate.None
            note.ZIndex = 64
        end

        for _, c in ipairs(controls) do
            local c = c
            bindId += 1
            local uid = "p" .. bindId
            if c.type == "info" then
                local row = nextRow(24)
                local txt = label(row, c.label or "", 0, 0, innerW, 24, S_CAP, "dim")
                txt.ZIndex = 64
            elseif c.type == "toggle" then
                local row = nextRow(32)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 56, 32, S_TITLE, "ink")
                txt.ZIndex = 64
                local track = rect(row, innerW - 42, 6, 40, 20, "muted", 10)
                track.ZIndex = 64
                local handle = rect(track, 3, 3, 14, 14, "ink", 7)
                handle.ZIndex = 65
                local hit = new("TextButton", row, {
                    Position = UDim2.fromOffset(innerW - 48, 0), Size = UDim2.fromOffset(50, 32),
                    BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                    AutoButtonColor = false, ZIndex = 66,
                })
                local function apply(v)
                    track.BackgroundColor3 = theme.muted:Lerp(theme.accent, v)
                    handle.Position = UDim2.fromOffset(3 + 20 * v, 3)
                    handle.BackgroundColor3 = theme.ink:Lerp(theme.onAccent, v)
                end
                addBind(function()
                    local on = state[c.key] and true or false
                    anim(uid, on and 1 or 0, 0.18, "outQuart", apply)
                end)
                hit.Activated:Connect(function()
                    state[c.key] = not state[c.key]
                    markDirty()
                    refresh()
                end)
            elseif c.type == "slider" then
                local row = nextRow(46)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 70, 20, S_TITLE, "ink")
                txt.ZIndex = 64
                local valueLabel = label(row, "", innerW - 68, 0, 68, 20, S_CAP, "accent", true, right)
                valueLabel.ZIndex = 64
                local hit = new("TextButton", row, {
                    Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(innerW, 26),
                    BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                    AutoButtonColor = false, ZIndex = 66,
                })
                local railX, railW = 7, innerW - 14
                local rail = rect(hit, railX, 11, railW, 4, "muted", 2)
                rail.ZIndex = 65
                local fill = rect(rail, 0, 0, 0, 4, "accent", 2)
                fill.ZIndex = 66
                local fillGrad = new("UIGradient", fill, { Rotation = 0, Color = ColorSequence.new(theme.accent, theme.secondary) })
                local knob = rect(rail, 0, 2, 14, 14, "ink", 7)
                knob.ZIndex = 67
                local function show(n, snap)
                    local low, high = tonumber(c.low) or 0, tonumber(c.high) or 100
                    n = tonumber(n) or low
                    local t = math.clamp((n - low) / math.max(0.0001, high - low), 0, 1)
                    local offset = railW * t
                    fill.Size = UDim2.fromOffset(offset, 4)
                    knob.Position = UDim2.fromOffset(offset - 7, -5)
                    valueLabel.Text = tostring(n) .. (c.unit or "")
                end
                local function move(posX)
                    local low, high, step = tonumber(c.low) or 0, tonumber(c.high) or 100, tonumber(c.step) or 1
                    local t = math.clamp((posX - rail.AbsolutePosition.X) / math.max(1, rail.AbsoluteSize.X), 0, 1)
                    local steps = math.floor((high - low) / step + 0.5)
                    local snapped = low + math.floor(t * steps + 0.5) * step
                    if step >= 1 then snapped = math.floor(snapped + 0.5)
                    else snapped = math.floor(snapped * 100 + 0.5) / 100 end
                    snapped = math.clamp(snapped, low, high)
                    sliderDrag.value = snapped
                    show(snapped)
                end
                hit.InputBegan:Connect(function(input)
                    if not pointer(input) or drag or sliderDrag then return end
                    sliderDrag = { itype = input.UserInputType, key = c.key, move = move, value = state[c.key] }
                    move(input.Position.X)
                end)
                addBind(function()
                    local v = (sliderDrag and sliderDrag.key == c.key) and sliderDrag.value or state[c.key]
                    show(v)
                end)
            elseif c.type == "cycle" then
                local row = nextRow(32)
                local opts = c.opts
                if type(opts) == "function" then opts = opts() end
                local txt = label(row, c.label or c.key, 0, 0, innerW - 128, 32, S_TITLE, "ink")
                txt.ZIndex = 64
                local drop = new("TextButton", row, {
                    Position = UDim2.fromOffset(innerW - 122, 2), Size = UDim2.fromOffset(122, 28),
                    BackgroundColor3 = theme.field, BorderSizePixel = 0, AutoButtonColor = false,
                    Text = "", ZIndex = 66,
                })
                round(drop, 8)
                stroke(drop, "line", 1, 0.25)
                local dropText = label(drop, "", 8, 0, 94, 28, S_CAP, "pale", true)
                dropText.ZIndex = 67
                local dropArrow = label(drop, "▾", 96, 0, 20, 28, S_CAP, "dim", true, center)
                dropArrow.ZIndex = 67
                local function apply()
                    local v = tostring(state[c.key] or "Default")
                    if #v > 14 then v = string.sub(v, 1, 13) .. "…" end
                    dropText.Text = v
                end
                addBind(apply)
                local function step(delta)
                    local list = type(opts) == "table" and opts or {}
                    cycleKey(c.key, list, delta)
                    markDirty()
                    refresh()
                end
                drop.Activated:Connect(function() step(1) end)
                drop.MouseButton2Click:Connect(function() step(-1) end)
            elseif c.type == "swatches" then
                local row = nextRow(56)
                local colors = c.colors or {}
                local sw, sh, gap, perRow = 26, 22, 6, 8
                local buttons = {}
                local function applySwatches()
                    local curHex = string.upper(tostring(state[c.key or "accentHex"] or ""))
                    local enabled = state.customAccent and true or false
                    for _, item in ipairs(buttons) do
                        local selected = enabled and curHex == item.hex
                        item.stroke.Color = selected and theme.accent or theme.line
                        item.stroke.Transparency = selected and 0 or 0.35
                        item.stroke.Thickness = selected and 2 or 1
                        item.scale.Scale = selected and 1.06 or 1
                    end
                end
                for idx, colHex in ipairs(colors) do
                    local colRow = math.floor((idx - 1) / perRow)
                    local colIdx = (idx - 1) % perRow
                    local swatch = new("TextButton", row, {
                        Position = UDim2.fromOffset(colIdx * (sw + gap), colRow * (sh + gap + 2)),
                        Size = UDim2.fromOffset(sw, sh), BackgroundColor3 = hex(colHex),
                        BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 66,
                    })
                    round(swatch, 7)
                    local st = new("UIStroke", swatch, {
                        Thickness = 1, Color = theme.line, Transparency = 0.35,
                        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                    })
                    local sc = new("UIScale", swatch, { Scale = 1 })
                    buttons[#buttons + 1] = { stroke = st, scale = sc, hex = string.upper(colHex) }
                    swatch.MouseEnter:Connect(function()
                        anim(uid .. "s" .. idx, 1, 0.12, "outQuart", function(v) sc.Scale = 1 + 0.08 * v end)
                    end)
                    swatch.MouseLeave:Connect(function()
                        anim(uid .. "s" .. idx, 0, 0.14, "outQuart", function(v) sc.Scale = 1 + 0.08 * v end)
                    end)
                    swatch.MouseButton1Down:Connect(function()
                        anim(uid .. "p" .. idx, 0, 0.07, "outQuart", function(v) sc.Scale = 0.9 + 0.1 * v end)
                    end)
                    swatch.MouseButton1Up:Connect(function()
                        anim(uid .. "p" .. idx, 1, 0.13, "outBack", function(v) sc.Scale = 0.9 + 0.1 * v end)
                    end)
                    swatch.Activated:Connect(function()
                        state[c.key or "accentHex"] = string.upper(colHex)
                        state.customAccent = true
                        markDirty()
                        refresh()
                        showToast("Accent " .. string.upper(colHex))
                    end)
                end
                addBind(applySwatches)
            elseif c.type == "button" then
                local row = nextRow(32)
                local btn = panelButton(row, c.label or "Apply", 0, 1, innerW, 30, true, function()
                    if c.action then pcall(c.action) end
                    markDirty()
                    refresh()
                end)
                btn.ZIndex = 66
            elseif c.type == "textbox" then
                local row = nextRow(62)
                local txt = label(row, c.label or "Value", 0, 0, innerW, 18, S_CAP, "dim")
                txt.ZIndex = 64
                local box = new("TextBox", row, {
                    Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(innerW - 74, 28),
                    BackgroundColor3 = theme.field, BorderSizePixel = 0, Text = "",
                    PlaceholderText = c.placeholder or "", PlaceholderColor3 = theme.dim,
                    TextColor3 = theme.ink, TextSize = S_CAP + 1, Font = FONT,
                    ClearTextOnFocus = false, ZIndex = 66, TextTruncate = Enum.TextTruncate.AtEnd,
                })
                round(box, 8)
                stroke(box, "line", 1, 0.25)
                local applyBtn = panelButton(row, c.buttonLabel or "Apply", innerW - 68, 20, 68, 28, true, function()
                    if c.onApply then
                        local ok, err = pcall(c.onApply, box.Text)
                        showToast(ok and (err or "Applied") or ("Error: " .. tostring(err)))
                    end
                    markDirty()
                    refresh()
                end)
                applyBtn.ZIndex = 66
            end
        end
        panelScroll.CanvasSize = UDim2.fromOffset(0, math.max(0, rowYPos))
        updatePanelPos()
        panelFrame.Visible = true
        panelFrame:SetAttribute("PanelX", panelFrame:GetAttribute("PanelX") or 0)
        anim("panelOpen", 1, 0.24, "outQuart", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(panelFrame, 1 - e)
            panelScale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = panelFrame:GetAttribute("PanelX") or 0
            local by = panelFrame:GetAttribute("PanelY") or 0
            local side = panelFrame:GetAttribute("PanelSide") or -1
            panelFrame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
        end)
    end

    openConfigsPanelHide = function()
        if closeConfigsNow then closeConfigsNow() end
    end

    --========================================================
    -- configs panel
    --========================================================
    local configsArmed, configsOverwrite = {}, nil
    local configsRefresh

    closeConfigsNow = function()
        if configsFrame then
            local c = channels.configsOpen
            if c then
                c.cur, c.from, c.target = 0, 0, 0
                c.active = false
                c.done = nil
                for i = #activeKeys, 1, -1 do
                    if activeKeys[i] == "configsOpen" then table.remove(activeKeys, i); break end
                end
            end
            configsFrame.Visible = false
            fadeGroup(configsFrame, 1)
        end
    end

    local function closeConfigs()
        if not configsFrame or not configsFrame.Visible then return end
        anim("configsOpen", 0, 0.16, "inCubic", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(configsFrame, 1 - e)
            configsScale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = configsFrame:GetAttribute("PanelX") or 0
            local by = configsFrame:GetAttribute("PanelY") or 0
            local side = configsFrame:GetAttribute("PanelSide") or -1
            configsFrame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
            if v <= 0.002 and (channels.configsOpen.target or 0) == 0 then
                configsFrame.Visible = false
            end
        end)
    end

    local function configsSetStatus(msg, colorKey)
        configsStatusKey = colorKey or "dim"
        if not configsStatus then return end
        configsStatus.Text = tostring(msg or "")
        configsStatus.TextColor3 = theme[configsStatusKey] or theme.dim
    end

    local function applyConfigToUI(name)
        local data = readConfig(name)
        if not data then
            configsSetStatus("Config not found or unreadable", "warm")
            return false
        end
        resetStateDefaults(CONFIG_EXCLUDE)
        applyLoadedState(data)
        activeConfigName = trimName(name)
        state.activeConfig = activeConfigName
        if searchBox then searchBox.Text = "" end
        refresh()
        moveToSavedPosition(true)
        markDirty()
        configsSetStatus("Loaded: " .. activeConfigName, "accent")
        showToast("Config loaded: " .. activeConfigName)
        return true
    end

    local function createConfigFromInput()
        local name = trimName(configsInput and configsInput.Text or "")
        if not validConfigName(name) then
            configsSetStatus("Name: 1-24 chars: letters, digits, _ - space", "warm")
            configsOverwrite = nil
            return
        end
        if readConfig(name) ~= nil and configsOverwrite ~= name then
            configsOverwrite = name
            configsSetStatus("'" .. name .. "' exists — press Create again to overwrite", "warm")
            return
        end
        configsOverwrite = nil
        local ok = saveConfig(name)
        if ok then
            activeConfigName = name
            state.activeConfig = name
            if configsInput then configsInput.Text = "" end
            configsSetStatus("Created: " .. name, "accent")
            showToast("Config created: " .. name)
            configsRefresh()
            markDirty()
            refresh()
        else
            configsSetStatus("Could not write config", "warm")
        end
    end

    local function saveCurrentConfig()
        if not validConfigName(activeConfigName) then
            configsSetStatus("No active config — create one first", "warm")
            return
        end
        saveConfig(activeConfigName)
        markDirty()
        configsSetStatus("Saved: " .. activeConfigName, "accent")
        showToast("Saved: " .. activeConfigName)
    end

    local function removeConfig(name, row)
        if configsRemoving[name] then return end
        if configsArmed[name] then
            configsArmed[name] = nil
            configsRemoving[name] = true
            local function finishRemove()
                configsRemoving[name] = nil
                deleteConfig(name)
                if activeConfigName == name then
                    activeConfigName = ""
                    state.activeConfig = ""
                end
                if state.autoLoadName == name then state.autoLoadName = "" end
                configsSetStatus("Removed: " .. name, "warm")
                configsRefresh()
                markDirty()
                refresh()
            end
            if row and row.Parent and state.motion then
                local w = row.Size.X.Offset
                if not w or w <= 0 then w = PANEL_W - 24 - 12 end
                anim("cfgRemove_" .. name, 1, 0.16, "inCubic", function(v)
                    if row and row.Parent then
                        fadeGroup(row, clamp01(v))
                        row.Size = UDim2.fromOffset(w, 32 * (1 - clamp01(v)))
                    end
                end, 0, finishRemove)
            else
                finishRemove()
            end
        else
            configsArmed[name] = true
            configsSetStatus("Press × again to remove '" .. name .. "'", "warm")
            configsRefresh()
        end
    end

    configsRefresh = function()
        if not configsListFrame then return end
        if configsAutoTarget then
            configsAutoTarget.Text = "Auto target: " .. (state.autoLoadName ~= "" and state.autoLoadName or "none")
        end
        for _, child in ipairs(configsListFrame:GetChildren()) do
            if not child:IsA("UIListLayout") then child:Destroy() end
        end
        local names = configsList()
        if #names == 0 then
            local empty = label(configsListFrame, "No configs yet", 0, 4, PANEL_W - 60, 24, S_CAP, "dim", false, center)
            empty.LayoutOrder = 1
            configsListFrame.CanvasSize = UDim2.fromOffset(0, 30)
            return
        end
        local listW = PANEL_W - 24 - 12
        for i, name in ipairs(names) do
            local armed = configsArmed[name] and true or false
            local isActive = (name == activeConfigName)
            local isAuto = (state.autoLoad and state.autoLoadName == name)
            local row = group(configsListFrame, 0, 0, listW, 32)
            row.Name = "ConfigRow_" .. name
            row.BackgroundTransparency = 1
            row.LayoutOrder = i
            row.ZIndex = 64
            local nameLabel = label(row, name, 4, 0, listW - 146, 32, S_CAP + 1, isActive and "accent" or "ink", isActive)
            nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
            local loadX = listW - 140
            panelButton(row, "Load", loadX, 3, 46, 26, isActive, function()
                configsOverwrite = nil
                applyConfigToUI(name)
                configsRefresh()
            end)
            panelButton(row, isAuto and "Auto*" or "Auto", loadX + 50, 3, 46, 26, isAuto, function()
                if state.autoLoadName == name and state.autoLoad then
                    state.autoLoad = false
                else
                    state.autoLoadName = name
                    state.autoLoad = true
                end
                markDirty()
                configsSetStatus(state.autoLoad and ("Auto load: " .. name) or "Auto load off", "accent")
                configsRefresh()
                refresh()
            end)
            panelButton(row, armed and "!" or "×", loadX + 100, 3, 26, 26, armed, function()
                removeConfig(name)
            end)
        end
        configsListFrame.CanvasSize = UDim2.fromOffset(0, #names * 38)
    end

    openConfigs = function()
        if panelFrame and panelFrame.Visible then closeSettingsNow() end
        if not configsFrame then
            configsFrame = group(viewport, 0, 0, PANEL_W, 402)
            configsFrame.Name = "ConfigsPanel"
            configsFrame.ZIndex = 61
            configsFrame.Visible = false
            configsScale = new("UIScale", configsFrame, { Scale = 1 })
            configsFrame:SetAttribute("PanelHeight", 402)
            anim("configsOpen", 0, 0, nil, function(v)
                local e = easeFns.outQuart(clamp01(v))
                if configsFrame then
                    fadeGroup(configsFrame, 1 - e)
                    configsScale.Scale = fitScale * (0.96 + 0.04 * e)
                    local bx = configsFrame:GetAttribute("PanelX") or 0
                    local by = configsFrame:GetAttribute("PanelY") or 0
                    local side = configsFrame:GetAttribute("PanelSide") or -1
                    configsFrame.Position = UDim2.fromOffset(
                        math.round(bx + (1 - e) * 16 * side), math.round(by))
                    if v <= 0.002 and (channels.configsOpen.target or 0) == 0 then
                        configsFrame.Visible = false
                    end
                end
            end)
        end
        for _, child in ipairs(configsFrame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local panelH = 402
        configsFrame.Size = UDim2.fromOffset(PANEL_W, panelH)

        local header = rect(configsFrame, 0, 0, PANEL_W, 38, "accent", 12)
        header.ZIndex = 62
        gradient(header, theme.accent, theme.secondary, 0)
        local headIcon = makeIcon(header, "configs", 18)
        headIcon.holder.Position = UDim2.fromOffset(12, 10)
        headIcon.holder.ZIndex = 64
        headIcon.img.ZIndex = 64
        headIcon.fallback.ZIndex = 64
        headIcon.setColor(theme.onAccent)
        local headTitle = label(header, "Configs", 38, 0, PANEL_W - 78, 38, S_TITLE, "onAccent", true, center)
        headTitle.ZIndex = 64
        local headClose = new("TextButton", header, {
            Position = UDim2.fromOffset(PANEL_W - 36, 5), Size = UDim2.fromOffset(28, 28),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×", TextSize = S_HEAD,
            Font = FONT_B, TextColor3 = theme.onAccent, AutoButtonColor = false, ZIndex = 65,
        })
        headClose.Activated:Connect(function() closeConfigs() end)
        local headCloseSc = new("UIScale", headClose, { Scale = 1 })
        headClose.MouseEnter:Connect(function()
            anim("cHeadClose", 1, 0.12, "outQuart", function(v) headCloseSc.Scale = 1 + 0.15 * v end)
        end)
        headClose.MouseLeave:Connect(function()
            anim("cHeadClose", 0, 0.14, "outQuart", function(v) headCloseSc.Scale = 1 + 0.15 * v end)
        end)

        local body = rect(configsFrame, 0, 32, PANEL_W, panelH - 32, "body", 12)
        body.ZIndex = 62
        stroke(body, "line", 1, 0.25)
        local innerW = PANEL_W - 24

        configsStatus = label(body, "", 14, 8, innerW, 16, S_CAP, "dim", false)
        configsStatus.ZIndex = 64

        configsInput = new("TextBox", body, {
            Position = UDim2.fromOffset(12, 30), Size = UDim2.fromOffset(innerW - 84, 30),
            BackgroundColor3 = theme.field, BorderSizePixel = 0, Text = "",
            PlaceholderText = "New config name", PlaceholderColor3 = theme.dim,
            TextColor3 = theme.ink, TextSize = S_CAP + 1, Font = FONT,
            ClearTextOnFocus = false, ZIndex = 66, TextTruncate = Enum.TextTruncate.AtEnd,
        })
        round(configsInput, 8)
        stroke(configsInput, "line", 1, 0.25)
        configsInput:GetPropertyChangedSignal("Text"):Connect(function() configsOverwrite = nil end)
        panelButton(body, "Create", 12 + innerW - 78, 30, 78, 30, true, createConfigFromInput)

        local cap = label(body, "SAVED CONFIGS", 14, 68, innerW, 14, S_CAP, "dim", true)
        cap.ZIndex = 64

        configsListFrame = new("ScrollingFrame", body, {
            Position = UDim2.fromOffset(12, 86), Size = UDim2.fromOffset(innerW, 152),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.fromOffset(0, 0),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 64,
        })
        new("UIListLayout", configsListFrame, {
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6),
        })
        addScroll(configsListFrame, "configs")

        local saveBtn = panelButton(body, "Save current config", 12, 246, innerW, 30, true, saveCurrentConfig)
        saveBtn.ZIndex = 66

        -- auto load toggle row
        local autoRow = new("Frame", body, {
            Position = UDim2.fromOffset(12, 284), Size = UDim2.fromOffset(innerW, 30),
            BackgroundTransparency = 1, ZIndex = 64,
        })
        local autoTxt = label(autoRow, "Auto Load on startup", 0, 0, innerW - 54, 30, S_TITLE, "ink")
        autoTxt.ZIndex = 64
        local track = rect(autoRow, innerW - 42, 5, 40, 20, "muted", 10)
        track.ZIndex = 64
        local handle = rect(track, 3, 3, 14, 14, "ink", 7)
        handle.ZIndex = 65
        local autoHit = new("TextButton", autoRow, {
            Position = UDim2.fromOffset(innerW - 48, 0), Size = UDim2.fromOffset(50, 30),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 66,
        })
        local function applyAuto(v)
            track.BackgroundColor3 = theme.muted:Lerp(theme.accent, v)
            handle.Position = UDim2.fromOffset(3 + 20 * v, 3)
            handle.BackgroundColor3 = theme.ink:Lerp(theme.onAccent, v)
        end
        applyAuto(state.autoLoad and 1 or 0)
        autoHit.Activated:Connect(function()
            state.autoLoad = not state.autoLoad
            if state.autoLoad and state.autoLoadName == "" and activeConfigName ~= "" then
                state.autoLoadName = activeConfigName
            end
            anim("autoLoadToggle", state.autoLoad and 1 or 0, 0.18, "outQuart", applyAuto)
            configsSetStatus(state.autoLoad and ("Auto load: " .. (state.autoLoadName ~= "" and state.autoLoadName or "(pick a config)")) or "Auto load off", "accent")
            markDirty()
            configsRefresh()
        end)

        configsAutoTarget = label(body, "Auto target: " .. (state.autoLoadName ~= "" and state.autoLoadName or "none"), 14, 316, innerW, 16, S_CAP, "dim")
        configsAutoTarget.ZIndex = 64

        local unloadBtn = panelButton(body, "Unload menu", 12, 336, innerW, 30, false, function()
            if unloadMenu then unloadMenu() end
        end)
        unloadBtn.ZIndex = 66

        configsRefresh()
        configsSetStatus(activeConfigName ~= "" and ("Active: " .. activeConfigName) or "No active config", "dim")
        updateConfigsPos()
        configsFrame.Visible = true
        anim("configsOpen", 1, 0.24, "outQuart", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(configsFrame, 1 - e)
            configsScale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = configsFrame:GetAttribute("PanelX") or 0
            local by = configsFrame:GetAttribute("PanelY") or 0
            local side = configsFrame:GetAttribute("PanelSide") or -1
            configsFrame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
        end)
    end

    --========================================================
    -- feature definitions (ALL actions are non-working stubs)
    --========================================================
    local healthDefs = {}
    local function addDef(t)
        healthDefs[#healthDefs + 1] = t
        return t
    end

    local aimLockControls = {
        { type = "toggle", key = "aimlock", label = "Aim lock" },
        { type = "cycle", key = "aimKey", label = "Aim key", opts = OPT.aimKeyList },
        { type = "slider", key = "aimSmooth", label = "Smoothing", low = 1, high = 20, step = 1, unit = "x" },
        { type = "toggle", key = "showFov", label = "Show FOV circle" },
        { type = "slider", key = "fovPx", label = "Aim FOV", low = 20, high = 1080, step = 5, unit = " px" },
        { type = "slider", key = "maxDistance", label = "Max distance", low = 50, high = 2000, step = 25, unit = " st" },
        { type = "cycle", key = "targetPart", label = "Target part", opts = OPT.targetPartList },
        { type = "toggle", key = "wallCheck", label = "Wall check" },
        { type = "toggle", key = "teamCheck", label = "Ignore teammates" },
        { type = "toggle", key = "aimMarker", label = "Target marker" },
    }
    local triggerControls = {
        { type = "toggle", key = "triggerbot", label = "Enabled" },
        { type = "slider", key = "triggerDelay", label = "Delay", low = 0, high = 300, step = 10, unit = " ms" },
        { type = "slider", key = "triggerRadius", label = "Radius", low = 2, high = 40, step = 1, unit = " px" },
    }
    local espControls = {
        { type = "toggle", key = "esp", label = "Highlight" },
        { type = "toggle", key = "boxes", label = "Boxes" },
        { type = "toggle", key = "team", label = "Name labels" },
    }
    local worldControls = {
        { type = "toggle", key = "fullbright", label = "Fullbright" },
        { type = "toggle", key = "noFog", label = "No fog" },
        { type = "toggle", key = "camFovOn", label = "Camera FOV" },
        { type = "slider", key = "camFov", label = "FOV value", low = 40, high = 120, step = 1, unit = "°" },
    }
    local worldTintControls = {
        { type = "toggle", key = "worldTint", label = "World color" },
        { type = "cycle", key = "worldColor", label = "Preset", opts = OPT.worldColorList },
        { type = "slider", key = "worldBrightness", label = "Brightness", low = 0.5, high = 3, step = 0.1, unit = "x" },
        { type = "slider", key = "worldSaturation", label = "Saturation", low = 0, high = 2, step = 0.1, unit = "x" },
    }
    local cloudControls = {
        { type = "toggle", key = "cloudsOn", label = "Clouds" },
        { type = "slider", key = "cloudCover", label = "Cover", low = 0, high = 1, step = 0.05, unit = "" },
        { type = "slider", key = "cloudDensity", label = "Density", low = 0, high = 1, step = 0.05, unit = "" },
    }
    local snowControls = {
        { type = "toggle", key = "snowOn", label = "Snow" },
        { type = "slider", key = "snowRate", label = "Intensity", low = 5, high = 100, step = 5, unit = "%" },
    }
    local rainControls = {
        { type = "toggle", key = "rainOn", label = "Rain" },
        { type = "slider", key = "rainRate", label = "Intensity", low = 5, high = 100, step = 5, unit = "%" },
    }
    local speedControls = {
        { type = "toggle", key = "speedhack", label = "Speedhack" },
        { type = "slider", key = "speedMult", label = "Multiplier", low = 10, high = 100, step = 5, unit = "x10" },
        { type = "toggle", key = "antiSlow", label = "Anti slowdown" },
    }

    -- Combat (1)
    addDef({ cat = 1, title = "Aim lock", icon = "combat", key = "aimlock", controls = aimLockControls,
        keywords = "aim lock aimbot aimlock assist fov smooth",
        subFn = function()
            return string.format("%s · %dx · %d px", tostring(state.aimKey or "Right Mouse"), math.floor(tonumber(state.aimSmooth) or 5), math.floor(tonumber(state.fovPx) or 200))
        end })
    addDef({ cat = 1, title = "Triggerbot", icon = "combat", key = "triggerbot", controls = triggerControls,
        keywords = "triggerbot auto fire shoot",
        subFn = function()
            return string.format("%d ms · %d px", math.floor(tonumber(state.triggerDelay) or 60), math.floor(tonumber(state.triggerRadius) or 10))
        end })
    addDef({ cat = 1, title = "No Recoil", icon = "combat", key = "noRecoil", keywords = "recoil recoilcontrol" })

    -- Render (2)
    addDef({ cat = 2, title = "Sakura ESP", icon = "render", key = "esp", controls = espControls,
        keywords = "esp highlight box boxes label name sakura",
        subFn = function()
            local parts = {}
            if state.esp then parts[#parts + 1] = "highlight" end
            if state.boxes then parts[#parts + 1] = "boxes" end
            if state.team then parts[#parts + 1] = "names" end
            return #parts > 0 and table.concat(parts, " · ") or "ESP overlay"
        end })
    addDef({ cat = 2, title = "ESP Boxes", icon = "render", key = "boxes", keywords = "esp box boxes" })
    addDef({ cat = 2, title = "Team Labels", icon = "render", key = "team", keywords = "esp team name labels health distance" })

    -- World (3)
    addDef({ cat = 3, title = "Fullbright", icon = "render", key = "fullbright", controls = worldControls, keywords = "world light bright night" })
    addDef({ cat = 3, title = "No Fog", icon = "render", key = "noFog", controls = worldControls, keywords = "world fog weather" })
    addDef({ cat = 3, title = "Camera FOV", icon = "render", key = "camFovOn", controls = worldControls, keywords = "world camera fov view",
        subFn = function() return tostring(math.floor(tonumber(state.camFov) or 70)) .. "°" end })
    addDef({ cat = 3, title = "World Color", icon = "render", key = "worldTint", controls = worldTintControls,
        keywords = "world color tint ambient atmosphere recolor",
        subFn = function() return tostring(state.worldColor or "Default") end })
    addDef({ cat = 3, title = "Clouds", icon = "render", key = "cloudsOn", controls = cloudControls,
        keywords = "world clouds sky weather cover density",
        subFn = function() return string.format("%d%% · %d%%", math.floor((tonumber(state.cloudCover) or 0.6) * 100), math.floor((tonumber(state.cloudDensity) or 1) * 100)) end })
    addDef({ cat = 3, title = "Snow", icon = "render", key = "snowOn", controls = snowControls,
        keywords = "world snow snowflakes winter weather particles map",
        subFn = function() return string.format("%d%%", math.floor(tonumber(state.snowRate) or 40)) end })
    addDef({ cat = 3, title = "Rain", icon = "render", key = "rainOn", controls = rainControls,
        keywords = "world rain storm weather particles map",
        subFn = function() return string.format("%d%%", math.floor(tonumber(state.rainRate) or 60)) end })

    -- Extra (4)
    addDef({ cat = 4, title = "Speedhack", icon = "combat", key = "speedhack", controls = speedControls,
        keywords = "speed speedhack walk fast movement",
        subFn = function() return string.format("%.1fx", (tonumber(state.speedMult) or 15) / 10) end })
    addDef({ cat = 4, title = "Unlock All Skins", icon = "style", key = "unlockSkins", keywords = "unlock skins camo weapon" })
    addDef({ cat = 4, title = "Unlock All Weapons", icon = "style", key = "unlockWeapons", keywords = "unlock weapons loadout" })

    -- Settings (9): themes
    for i, p in ipairs(palettes) do
        addDef({ cat = 5, title = p.name, icon = "style", keywords = "theme palette color " .. string.lower(p.name),
            paletteColors = p.colors, paletteIndex = i,
            selectionFn = function() return state.palette == i end,
            action = function() state.palette = i; markDirty() end,
            subFn = function() return state.palette == i and "Active palette" or ("#" .. string.lower(p.hex[2])) end })
    end
    addDef({ cat = 5, title = "Custom Accent", icon = "style", key = "customAccent", keywords = "custom accent color picker settings" })
    addDef({ cat = 5, title = "Accent Color", icon = "style", keywords = "accent hex color settings",
        subFn = function() return "#" .. string.lower(tostring(state.accentHex or "FF9CBD")) end,
        controls = {
            { type = "swatches", key = "accentHex", colors = {
                "FF9CBD", "FF5C7A", "FF8A3D", "FFD166", "8BE28B", "4CD9C0", "5CC8FF", "6C7BFF",
                "A87CFF", "E06BFF", "F2F2F7", "FF4D4D",
            } },
            { type = "textbox", label = "Accent hex (RRGGBB)", placeholder = "FF9CBD", buttonLabel = "Set",
            onApply = function(text)
                local clean = tostring(text or ""):gsub("#", ""):match("^%x%x%x%x%x%x$")
                if not clean then return "Need 6 hex digits, e.g. FF9CBD" end
                state.accentHex = string.upper(clean)
                state.customAccent = true
                markDirty()
                return "Accent set to " .. state.accentHex
            end } } })
    addDef({ cat = 5, title = "Window Opacity", icon = "settings", keywords = "opacity transparency settings",
        subFn = function() return tostring(math.floor((tonumber(state.opacity) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "opacity", label = "Opacity", low = 0.5, high = 1, step = 0.05, unit = "" } } })
    addDef({ cat = 5, title = "BG Brightness", icon = "settings", keywords = "brightness background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgBrightness) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "bgBrightness", label = "Brightness", low = 0.6, high = 1.4, step = 0.05 } } })
    addDef({ cat = 5, title = "BG Saturation", icon = "settings", keywords = "saturation background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgSaturation) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "bgSaturation", label = "Saturation", low = 0, high = 1.6, step = 0.05 } } })
    addDef({ cat = 5, title = "Corner Radius", icon = "settings", keywords = "radius round corners settings",
        subFn = function() return tostring(math.floor(tonumber(state.radius) or 12)) .. " px" end,
        controls = { { type = "slider", key = "radius", label = "Corner radius", low = 4, high = 24, step = 2, unit = " px" } } })
    addDef({ cat = 5, title = "Glow Strength", icon = "settings", keywords = "glow settings",
        subFn = function() return tostring(math.floor((tonumber(state.glow) or 0.6) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "glow", label = "Glow", low = 0, high = 1, step = 0.05 } } })
    addDef({ cat = 5, title = "Background FX", icon = "settings", cycle = "bgEffect", opts = OPT.bgEffectList, keywords = "background effect stars particles gradient settings" })
    addDef({ cat = 5, title = "Screen Effects", icon = "settings", cycle = "screenFx", opts = OPT.screenFxList,
        keywords = "screen effects overlay snow rain sakura petals stars fireflies embers matrix nebula aurora settings",
        subFn = function()
            local fx = state.screenFx or "None"
            if fx == "None" then return "Off" end
            return fx .. " · " .. tostring(math.floor((tonumber(state.screenFxIntensity) or 1) * 100 + 0.5)) .. "%"
        end,
        controls = {
            { type = "slider", key = "screenFxIntensity", label = "Intensity", low = 0.2, high = 2, step = 0.1 },
            { type = "slider", key = "screenFxSpeed", label = "Speed", low = 0.25, high = 3, step = 0.05 },
            { type = "slider", key = "screenFxWind", label = "Wind", low = -1, high = 1, step = 0.05 },
            { type = "slider", key = "screenFxSize", label = "Size", low = 0.5, high = 2, step = 0.05 },
        } })
    addDef({ cat = 5, title = "Card Density", icon = "settings", cycle = "density", opts = OPT.densityList, keywords = "density cards compact settings" })
    addDef({ cat = 5, title = "Interface Motion", icon = "settings", key = "motion", keywords = "motion animation settings" })
    addDef({ cat = 5, title = "Banner Sparks", icon = "settings", key = "sparks", keywords = "sparks settings" })
    addDef({ cat = 5, title = "Window Scale", icon = "settings", keywords = "window scale zoom settings",
        subFn = function() return tostring(math.floor(tonumber(state.zoom) or 85)) .. "%" end,
        controls = { { type = "slider", key = "zoom", label = "Window scale", low = 75, high = 125, step = 5, unit = "%" } } })
    addDef({ cat = 5, title = "Shortcuts", icon = "settings", keywords = "shortcuts keys settings",
        info = "Right Ctrl — show or hide this menu.\nK — hide or restore the menu.\nRight-click any tile or press its gear to open settings." })
    addDef({ cat = 5, title = "Configs", icon = "configs", keywords = "configs create load save remove auto load unload",
        info = "Create, save, load, remove configs and manage auto load / unload.",
        action = function() openConfigs() end })
    addDef({ cat = 5, title = "Reset Settings", icon = "settings", keywords = "reset settings defaults",
        info = "Restores every BysterHub setting and theme to its default value.",
        action = function()
            for k in pairs(state) do state[k] = nil end
            local fresh = deepCopy(DEFAULTS)
            for k, v in pairs(fresh) do state[k] = v end
            activeConfigName = ""
            state.activeConfig = ""
            closeSettingsNow()
            closeConfigsNow()
            if searchBox then searchBox.Text = "" end
            markDirty()
            refresh()
            fit(true)
        end })

    --========================================================
    -- tiles
    --========================================================
    local palMap = {}
    for _, p in ipairs(palettes) do palMap[p.name] = p end

    local function tileVisual(entry)
        local t = theme
        local def = entry.def
        local v = entry.v or 0
        local hv = entry.hoverV or 0
        local glow = tonumber(state.glow) or 0.6
        if entry.palette then
            local a, b = def.paletteColors.accent, def.paletteColors.secondary
            entry.grad.Color = ColorSequence.new(a, b)
            entry.title.TextColor3 = white
            entry.sub.TextColor3 = white
            entry.sub.TextTransparency = 0.12
            if entry.line2 then
                entry.line2.TextColor3 = white
                entry.line2.TextTransparency = 0.12
            end
            entry.st.Color = a:Lerp(white, 0.35 * v)
            entry.st.Transparency = lerp(0.3, 0, v)
            entry.badgeGlyph.TextColor3 = white
        else
            local idleA = t.base:Lerp(t.accent, 0.05)
            local idleB = t.base:Lerp(t.accent, 0.13)
            local onA = t.accent:Lerp(t.base, 0.08)
            local onB = t.secondary:Lerp(t.base, 0.16)
            entry.grad.Color = ColorSequence.new(idleA:Lerp(onA, v), idleB:Lerp(onB, v))
            entry.title.TextColor3 = t.ink:Lerp(white, v)
            entry.sub.TextColor3 = t.dim:Lerp(white, v)
            entry.st.Color = t.line:Lerp(t.accent:Lerp(white, 0.2 + glow * 0.3), math.max(v, hv * 0.6))
            entry.st.Transparency = math.max(0, lerp(0.45 - glow * 0.15, 0, v) - hv * 0.15)
            if entry.gear then
                entry.gear.setColor(v > 0.5 and white or t.dim:Lerp(t.ink, hv))
            end
        end
        local lift = hv * 2
        local inP = entry.inP or 1
        entry.canvas.Position = UDim2.fromOffset(0, -lift + (1 - inP) * 10)
        entry.canvas.GroupTransparency = 1 - inP
        entry.hover.BackgroundTransparency = 1 - 0.09 * hv
    end

    local function tileApply(entry, v)
        entry.v = v
        tileVisual(entry)
    end

    local function tileTarget(entry)
        local def = entry.def
        if entry.palette then
            return (def.selectionFn and def.selectionFn()) and 1 or 0
        end
        if def.key and type(state[def.key]) == "boolean" then
            return state[def.key] and 1 or 0
        end
        return 0
    end

    local function subTextFor(def)
        if def.subFn then return def.subFn() end
        if def.key and type(state[def.key]) == "boolean" then
            return state[def.key] and "Enabled" or "Disabled"
        end
        if def.cycle then return tostring(state[def.key or def.cycle] or "Default") end
        if def.action then return def.sub or "Click to run" end
        return def.sub or "stub · preview only"
    end

    local function density()
        return DENSITY[state.density] or DENSITY.Normal
    end

    local function configureTileGeometry(entry, w, h)
        local D = density()
        w = w or entry.w or D.w
        h = h or D.h
        entry.canvas.Position = UDim2.fromOffset(0, 0)
        entry.canvas.Size = UDim2.fromOffset(w, h)
        entry.bg.Size = UDim2.fromOffset(w, h)
        entry.hover.Size = UDim2.fromOffset(w, h)
        -- keep title clear of the top-right gear / badge without clipping long names
        local titlePad = (entry.hasSettings and not entry.palette) and 28 or 18
        entry.title.Position = UDim2.fromOffset(10, D.titleY)
        entry.title.Size = UDim2.fromOffset(w - 10 - titlePad, 20)
        entry.sub.Position = UDim2.fromOffset(10, D.subY)
        entry.sub.Size = UDim2.fromOffset(w - 20, 16)
        if entry.palette then
            entry.sub.Position = UDim2.fromOffset(10, D.subY - 6)
            entry.sub.Size = UDim2.fromOffset(w - 20, 14)
            if entry.line2 then
                entry.line2.Position = UDim2.fromOffset(10, D.subY + 8)
                entry.line2.Size = UDim2.fromOffset(w - 40, 14)
            end
        end
        if entry.badge then
            if entry.palette then
                entry.badge.AnchorPoint = Vector2.new(1, 1)
                entry.badge.Position = UDim2.new(1, -6, 1, -6)
            else
                entry.badge.AnchorPoint = Vector2.new(1, 0)
                entry.badge.Position = UDim2.new(1, -8, 0, 8)
            end
        end
    end

    local tileSeq = 0
    for _, def in ipairs(healthDefs) do
        tileSeq += 1
        local idx = tileSeq
        local D = DENSITY.Normal
        local isPalette = def.paletteColors ~= nil
        local btn = new("TextButton", scroll, {
            Name = def.title, Size = UDim2.fromOffset(D.w, D.h), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 4, LayoutOrder = idx,
        })
        local sc = new("UIScale", btn, { Scale = 1 })
        local canvas = group(btn, 0, 0, D.w, D.h)
        canvas.Name = "CardCanvas"
        canvas.ZIndex = 2
        local bg = rect(canvas, 0, 0, D.w, D.h, "card", 12)
        bg.ZIndex = 1
        local grad = new("UIGradient", bg, { Rotation = 90, Color = ColorSequence.new(theme.card, theme.cardTop) })
        local st = new("UIStroke", bg, {
            Thickness = 1, Color = theme.line, Transparency = 0.45,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        st.ZIndex = 3
        local hover = rect(canvas, 0, 0, D.w, D.h, white, 12)
        hover.BackgroundTransparency = 1
        hover.ZIndex = 2

        local title = label(canvas, def.title, 10, D.titleY, D.w - 30, 20, S_TITLE, "ink", true)
        title.ZIndex = 4
        title.TextTruncate = Enum.TextTruncate.AtEnd
        local sub = label(canvas, "", 10, D.subY, D.w - 40, 16, S_CAP, "dim", false)
        sub.ZIndex = 4
        local line2 = nil
        if isPalette then
            local pal = palMap[def.title]
            sub.Position = UDim2.fromOffset(10, D.subY - 6)
            sub.Size = UDim2.fromOffset(D.w - 20, 14)
            sub.Text = pal and ("#" .. string.lower(pal.hex[2])) or ""
            sub.Font = FONT_B
            line2 = label(canvas, pal and ("#" .. string.lower(pal.hex[3])) or "", 10, D.subY + 8, D.w - 20, 14, S_CAP, "dim", true)
            line2.ZIndex = 4
        end
        local hasSettings = (def.controls ~= nil or def.cycle ~= nil or def.info ~= nil
            or (def.key ~= nil and type(state[def.key]) == "boolean"))
        local entry = {
            def = def, tile = btn, canvas = canvas, bg = bg, grad = grad, st = st, hover = hover,
            title = title, sub = sub, line2 = line2, badge = nil, badgeGlyph = nil, gear = nil,
            palette = isPalette, hasSettings = hasSettings, visible = true, press = false,
            v = 0, hoverV = 0, inP = 0,
        }
        if isPalette then
            local num = def.paletteIndex or 1
            local badge = new("TextButton", canvas, {
                Position = UDim2.new(1, -6, 1, -6), Size = UDim2.fromOffset(20, 20),
                BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                AutoButtonColor = false, ZIndex = 6,
            })
            badge.AnchorPoint = Vector2.new(1, 1)
            local badgeGlyph = label(badge, tostring(num), 0, 0, 20, 20, S_CAP, "white", true, center)
            badgeGlyph.ZIndex = 7
            badgeGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
            badgeGlyph.Position = UDim2.fromScale(0.5, 0.5)
            badgeGlyph.Size = UDim2.fromOffset(20, 20)
            badgeGlyph.TextColor3 = white
            entry.badge, entry.badgeGlyph = badge, badgeGlyph
        elseif hasSettings then
            local badge = new("TextButton", canvas, {
                Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(18, 18),
                BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                AutoButtonColor = false, ZIndex = 6,
            })
            badge.AnchorPoint = Vector2.new(1, 0)
            local gear = makeIcon(badge, "settings", 16)
            gear.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            gear.holder.Position = UDim2.fromScale(0.5, 0.5)
            gear.holder.ZIndex = 7
            gear.img.ZIndex = 7
            gear.fallback.ZIndex = 7
            gear.setColor(theme.dim)
            entry.badge, entry.gear = badge, gear
            local badgeScale = new("UIScale", badge, { Scale = 1 })
            badge.MouseEnter:Connect(function()
                anim("gearHover" .. idx, 1, 0.12, "outQuart", function(v) badgeScale.Scale = 1 + 0.12 * v end)
            end)
            badge.MouseLeave:Connect(function()
                anim("gearHover" .. idx, 0, 0.14, "outQuart", function(v) badgeScale.Scale = 1 + 0.12 * v end)
            end)
            badge.MouseButton1Down:Connect(function()
                anim("gearPress" .. idx, 0, 0.07, "outQuart", function(v) badgeScale.Scale = 0.85 + 0.15 * v end)
            end)
            badge.MouseButton1Up:Connect(function()
                anim("gearPress" .. idx, 1, 0.13, "outBack", function(v) badgeScale.Scale = 0.85 + 0.15 * v end)
            end)
        end
        tiles[#tiles + 1] = entry
        configureTileGeometry(entry)
        tileVisual(entry)

        btn.MouseEnter:Connect(function()
            anim("tileHover" .. idx, 1, 0.12, "outQuart", function(v)
                entry.hoverV = v
                tileVisual(entry)
            end)
        end)
        btn.MouseLeave:Connect(function()
            anim("tileHover" .. idx, 0, 0.14, "outQuart", function(v)
                entry.hoverV = v
                tileVisual(entry)
            end)
            if entry.press then
                entry.press = false
                anim("tilePress" .. idx, 1, 0.14, "outBack", function(v) sc.Scale = 0.97 + 0.03 * v end)
            end
        end)
        btn.MouseButton1Down:Connect(function()
            entry.press = true
            anim("tilePress" .. idx, 0, 0.08, "outQuart", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.MouseButton1Up:Connect(function()
            entry.press = false
            anim("tilePress" .. idx, 1, 0.14, "outBack", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.Activated:Connect(function()
            if def.key and type(state[def.key]) == "boolean" then
                state[def.key] = not state[def.key]
                markDirty()
                refresh()
            elseif def.cycle then
                cycleKey(def.key or def.cycle, def.opts, 1)
                markDirty()
                refresh()
            elseif def.action then
                local ok, err = pcall(def.action)
                if not ok then showToast("Action failed: " .. tostring(err)) end
                markDirty()
                refresh()
            else
                openSettings(def)
            end
        end)
        btn.MouseButton2Click:Connect(function()
            if hasSettings then openSettings(def) end
        end)
        if entry.badge then
            if hasSettings and not isPalette then
                entry.badge.Activated:Connect(function() openSettings(def) end)
            else
                entry.badge.Active = false
            end
        end
    end

    --========================================================
    -- active functions list
    --========================================================
    local function collectActive()
        local list, seen = {}, {}
        for _, def in ipairs(healthDefs) do
            local k = def.key
            if k and not seen[k] and type(state[k]) == "boolean" then
                seen[k] = true
                if state[k] then list[#list + 1] = def end
            end
        end
        return list
    end

    rebuildActive = function(first)
        local list = collectActive()
        wantedCount = #list
        local wants = {}
        for _, def in ipairs(list) do wants[def.key] = def end
        for key, row in pairs(activeMap) do
            if not wants[key] and not row.closing then
                row.closing = true
                activeClosing += 1
                anim("arow_" .. key, 0, 0.22, "inOutSine", row.apply)
            end
        end
        for _, def in ipairs(list) do
            local row = activeMap[def.key]
            if row then
                if row.closing then
                    row.closing = false
                    activeClosing = math.max(0, activeClosing - 1)
                    anim("arow_" .. def.key, 1, 0.24, "outQuart", row.apply)
                end
            else
                makeActiveRow(def, first)
            end
        end
        if first then
            setCountDisplay(#list)
            channels.activeCount = { cur = #list, target = #list, from = #list, t = 0, dur = 0, active = false, delay = 0 }
            channels.activeCount.set = setCountDisplay
            emptyLabel.Visible = #list == 0
            emptyLabel.TextTransparency = #list == 0 and 0 or 1
            channels.emptyFade = { cur = #list == 0 and 1 or 0, target = #list == 0 and 1 or 0, from = 0, t = 0, dur = 0, active = false, delay = 0 }
            channels.emptyFade.set = function(v)
                emptyLabel.Visible = v > 0.01
                emptyLabel.TextTransparency = 1 - v
            end
        else
            anim("activeCount", #list, 0.24, "outQuart", setCountDisplay)
            anim("emptyFade", (#list == 0 and activeClosing == 0) and 1 or 0, 0.2, "outCubic", function(v)
                emptyLabel.Visible = v > 0.01
                emptyLabel.TextTransparency = 1 - v
            end)
        end
    end

    --========================================================
    -- filtering + content transitions
    --========================================================
    updateCategoryRows = function()
        local q = searchBox and string.lower(searchBox.Text or "") or ""
        for i, catRow in ipairs(categoryRows) do
            local selected = (i == activeCat) and q == ""
            anim("catActive" .. i, selected and 1 or 0, 0.2, "outCubic", catRow.bind)
        end
    end

    local function setTabIndicator(index, instant)
        local y = categoryRows[index] and categoryRows[index].row.Position.Y.Offset or 0
        if instant then
            tabPill.Position = UDim2.fromOffset(12, y)
        else
            anim("tabY", y, 0.22, "outCubic", function(v)
                tabPill.Position = UDim2.fromOffset(12, v)
            end)
        end
    end

    local function staggerVisibleTiles()
        local order = 0
        for idx, entry in ipairs(tiles) do
            if entry.visible then
                order += 1
                local delay = math.min(0.25, (order - 1) * 0.022)
                anim("tileIn_" .. idx, 1, 0.22, "outQuart", function(v)
                    entry.inP = clamp01(v)
                    tileVisual(entry)
                end, delay)
            else
                stopChannel("tileIn_" .. idx)
                channels["tileIn_" .. idx] = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0, set = function(v)
                    entry.inP = v
                    tileVisual(entry)
                end }
                entry.inP = 0
                tileVisual(entry)
            end
        end
    end

    applyFilterInstant = function(stagger)
        local q = searchBox and string.lower(searchBox.Text or "") or ""
        local order, visibleCount = 0, 0
        for _, entry in ipairs(tiles) do
            local def = entry.def
            local hay = string.lower(def.title .. " " .. (def.keywords or "") .. " " .. (cats[def.cat] and cats[def.cat].name or ""))
            local show = (q == "" and def.cat == activeCat) or (q ~= "" and string.find(hay, q, 1, true) ~= nil)
            entry.visible = show
            entry.tile.Visible = show
            if show then
                order += 1
                visibleCount += 1
                entry.tile.LayoutOrder = order
            end
        end
        searchCount.Text = q ~= "" and (tostring(visibleCount) .. " found") or ""
        updateCategoryRows()
        if stagger then
            staggerVisibleTiles()
        end
    end

    contentShow = function(offset)
        local off = offset or 0
        if not (channels.contentSlide) then
            channels.contentSlide = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0 }
        end
        channels.contentSlide.cur, channels.contentSlide.from = off, off
        content.Position = UDim2.fromOffset(SIDEBAR, TOPBAR + off)
        anim("contentFade", 0, 0.2, "outQuart", function(v) fadeGroup(content, v) end)
        anim("contentSlide", 0, 0.22, "outQuart", function(v) content.Position = UDim2.fromOffset(SIDEBAR, TOPBAR + v) end)
        staggerVisibleTiles()
    end

    switchCategory = function(newCat, instant)
        if newCat == activeCat and not instant then
            updateCategoryRows()
            return
        end
        if instant or not state.motion then
            activeCat = newCat
            applyFilterInstant(true)
            contentShow(0)
            setTabIndicator(newCat, true)
            updateCategoryRows()
            return
        end
        setTabIndicator(newCat, false)
        anim("contentFade", 1, 0.12, "inQuart", function(v) fadeGroup(content, v) end, 0, function()
            activeCat = newCat
            applyFilterInstant(true)
            resetScroll(mainScroll)
            contentShow(10)
        end)
    end

    --========================================================
    -- refresh / theme transitions
    --========================================================
    local themeSig = nil

    local function updateTiles()
        for idx, entry in ipairs(tiles) do
            local def = entry.def
            local target = tileTarget(entry)
            local key = "tileVis_" .. idx
            local c = channels[key]
            if not c then
                anim(key, target, 0, "outCubic", function(v) tileApply(entry, v) end)
            elseif c.target ~= target then
                anim(key, target, 0.22, "outQuart", function(v) tileApply(entry, v) end)
            end
            if not entry.palette then
                local text = subTextFor(def)
                if entry.sub.Text ~= text then entry.sub.Text = text end
            end
        end
    end

    local function applyThemeHooks()
        if tabGrad then tabGrad.Color = ColorSequence.new(theme.accent, theme.secondary) end
        if countGrad then countGrad.Color = ColorSequence.new(theme.accent, theme.secondary) end
        if scroll then scroll.ScrollBarImageColor3 = theme.accent end
        if activeScroll then activeScroll.ScrollBarImageColor3 = theme.accent end
        if panelContent then panelContent.ScrollBarImageColor3 = theme.accent end
        if configsListFrame then configsListFrame.ScrollBarImageColor3 = theme.accent end
        if searchBox then
            searchBox.PlaceholderColor3 = theme.dim
            searchBox.TextColor3 = theme.ink
        end
        if searchCount then searchCount.TextColor3 = theme.dim end
        if magStroke then magStroke.Color = theme.dim end
        if magHandle then magHandle.BackgroundColor3 = theme.dim end
        if emptyLabel then emptyLabel.TextColor3 = theme.dim end
        if toastLabel then toastLabel.TextColor3 = theme.pale end
        if windowBgStroke then windowBgStroke.Color = theme.line end
        for idx, entry in ipairs(tiles) do tileVisual(entry) end
        for _, row in ipairs(activeRows) do styleActiveRow(row) end
        for i, cr in ipairs(categoryRows) do cr.bind() end
        applyBgEffectFx()
        if fx and fx.active ~= "None" then applyScreenFxColors(fx) end
        if configsStatus then configsStatus.TextColor3 = theme[configsStatusKey] or theme.dim end
    end

    relayoutTiles = function()
        if not gridLayout then return end
        local D = density()
        local gap = D.gap
        local scrollbarReserve = (scroll and scroll.ScrollBarThickness or 4)
        local avail = math.max(80, (MAIN_W - PAD * 2) - scrollbarReserve)
        local minW = D.minW or D.w
        local cols = math.max(1, math.floor((avail + gap) / (minW + gap)))
        local cellW = math.max(60, math.floor((avail - gap * (cols - 1)) / cols))
        gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        gridLayout.CellSize = UDim2.fromOffset(cellW, D.h)
        gridLayout.CellPadding = UDim2.fromOffset(gap, gap)
        for _, entry in ipairs(tiles) do
            entry.w = cellW
            entry.tile.Size = UDim2.fromOffset(cellW, D.h)
            configureTileGeometry(entry, cellW, D.h)
            tileVisual(entry)
        end
    end

    local function applyGeometry()
        relayoutTiles()
        local rf = radiusFactor()
        for _, c in ipairs(corners) do
            if c.corner and c.corner.Parent then
                c.corner.CornerRadius = UDim.new(0, math.max(0, c.base * rf))
            end
        end
        local tr = 1 - math.clamp(tonumber(state.opacity) or 1, 0.3, 1)
        for _, obj in ipairs(opacityTargets) do
            if obj and obj.Parent then obj.BackgroundTransparency = tr end
        end
        applyBgEffectFx()
    end

    refresh = function(instantTheme)
        local paletteIdx = math.clamp(math.floor(tonumber(state.palette) or 1), 1, #palettes)
        state.palette = paletteIdx
        local sig = tostring(paletteIdx) .. "|" .. tostring(state.customAccent) .. "|"
            .. tostring(state.accentHex) .. "|" .. tostring(state.bgBrightness) .. "|" .. tostring(state.bgSaturation)
        if sig ~= themeSig then
            local target = deriveTheme(paletteIdx)
            if themeSig == nil or instantTheme or not state.motion then
                themeSig = sig
                theme = target
                prevTheme, nextTheme = target, target
                repaintAll()
                applyThemeHooks()
            else
                themeSig = sig
                prevTheme, nextTheme = theme, target
                channels.themeMix = { cur = 0, target = 1, from = 0, t = 0, dur = 0.3, active = false, delay = 0 }
                anim("themeMix", 1, 0.3, "outCubic", function(v)
                    theme = mixThemes(prevTheme, nextTheme, clamp01(v))
                    repaintAll()
                    applyThemeHooks()
                end)
            end
        end
        local panelBindsCopy = panelBinds
        for _, f in ipairs(panelBindsCopy) do pcall(f) end
        updateTiles()
        rebuildActive(false)
        updateCategoryRows()
        applyGeometry()
        fit(false)
    end

    --========================================================
    -- window modes, drag, wheel, hotkeys, tick
    --========================================================
    local function applyOpen(v)
        v = clamp01(v)
        if window then
            fadeGroup(window, 1 - v)
            windowScale.Scale = fitScale * (0.95 + 0.05 * v)
            if v <= 0.002 and (channels.open.target or 0) == 0 then
                window.Visible = false
            end
        end
    end
    channels.open = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0, set = applyOpen }

    setMode = function(nextMode)
        if unloading then return end
        local newMode = nextMode or "open"
        if mode == newMode then return end
        mode = newMode
        if mode == "open" then
            window.Visible = true
            anim("open", 1, 0.24, "outQuart", applyOpen)
        else
            closeSettingsNow()
            closeConfigsNow()
            if searchBox then pcall(function() searchBox:ReleaseFocus() end) end
            anim("open", 0, 0.18, "inCubic", applyOpen)
        end
    end

    local function insideGui(gui, pos)
        if not gui then return false end
        local p, s = gui.AbsolutePosition, gui.AbsoluteSize
        return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
    end

    local function shownInWindow(obj)
        local o = obj
        while o and o ~= window do
            if o.Visible == false then return false end
            o = o.Parent
        end
        return o == window
    end

    local function overInteractive(pos)
        if panelFrame and panelFrame.Visible and insideGui(panelFrame, pos) then return true end
        if configsFrame and configsFrame.Visible and insideGui(configsFrame, pos) then return true end
        for _, row in ipairs(activeRows) do
            if row.frame and row.frame.Parent and row.frame.Visible and insideGui(row.frame, pos) then return true end
        end
        for _, d in ipairs(window:GetDescendants()) do
            local cn = d.ClassName
            if cn == "TextButton" or cn == "TextBox" then
                local sz = d.AbsoluteSize
                if sz.X > 0 and sz.Y > 0 and shownInWindow(d) and insideGui(d, pos) then return true end
            end
        end
        return false
    end

    local DRAG_THRESHOLD = 3.5

    window.Active = true
    window.InputBegan:Connect(function(input)
        if not pointer(input) or not origin or drag or sliderDrag then return end
        local pos = Vector2.new(input.Position.X, input.Position.Y)
        if overInteractive(pos) then return end
        stopChannel("winSnapX")
        stopChannel("winSnapY")
        drag = { itype = input.UserInputType, start = pos, origin = origin, moved = false }
    end)

    trackConn(UserInputService.InputChanged:Connect(function(input)
        if drag and moveMatches(drag, input) then
            local pos = Vector2.new(input.Position.X, input.Position.Y)
            local delta = pos - drag.start
            if not drag.moved then
                if math.abs(delta.X) < DRAG_THRESHOLD and math.abs(delta.Y) < DRAG_THRESHOLD then return end
                drag.moved = true
            end
            place(drag.origin.X + delta.X, drag.origin.Y + delta.Y)
        elseif sliderDrag and moveMatches(sliderDrag, input) then
            sliderDrag.move(input.Position.X)
        elseif input.UserInputType == Enum.UserInputType.MouseWheel and mode == "open" and hoveredScroll then
            local s = hoveredScroll
            s.max = scrollMax(s)
            s.target = math.clamp(s.target - input.Position.Z * 120, 0, s.max)
        end
    end))

    local function finishDrag()
        local d = drag
        drag = nil
        if not d or not origin then return end
        if not d.moved then
            saveWindowPos()
            return
        end
        local size = viewSize()
        local w, h = W * fitScale, H * fitScale
        local tx, ty = origin.X, origin.Y
        local snap = 28
        if tx < snap then tx = 8 elseif tx + w > size.X - snap then tx = size.X - w - 8 end
        if ty < snap then ty = 8 elseif ty + h > size.Y - snap then ty = size.Y - h - 8 end
        tx = math.clamp(tx, 0, math.max(0, size.X - w))
        ty = math.clamp(ty, 0, math.max(0, size.Y - h))
        if math.abs(tx - origin.X) > 0.5 then
            anim("winSnapX", tx, 0.22, "outCubic", function(v) place(v, origin.Y) end)
        end
        if math.abs(ty - origin.Y) > 0.5 then
            anim("winSnapY", ty, 0.22, "outCubic", function(v) place(origin.X, v) end)
        end
        local spanX, spanY = size.X - w, size.Y - h
        state.menuNX = spanX > 1 and clamp01(tx / spanX) or 0
        state.menuNY = spanY > 1 and clamp01(ty / spanY) or 0
        markDirty()
    end

    local function releasePointer(input)
        if drag and endMatches(drag, input) then finishDrag() end
        if sliderDrag and endMatches(sliderDrag, input) then finishSlider() end
    end
    trackConn(UserInputService.InputEnded:Connect(releasePointer))
    trackConn(UserInputService.WindowFocusReleased:Connect(function() releasePointer(nil) end))
    trackConn(UserInputService.InputBegan:Connect(function(input, consumed)
        if consumed then return end
        local okFocus, focused = pcall(function() return UserInputService:GetFocusedTextBox() end)
        if okFocus and focused then return end
        if input.KeyCode == Enum.KeyCode.RightControl then
            setMode(mode == "hidden" and "open" or "hidden")
        elseif input.KeyCode == Enum.KeyCode.K then
            setMode(mode == "open" and "hidden" or "open")
        end
    end))
    trackConn(viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() fit(false) end))

    local sinceTiles = 0
    menuTick = function(dt)
        stepAnim(dt)
        stepScrolls(dt)
        layoutActive(dt)
        stepBgFx(dt)
        stepScreenFx(dt)
        if toastTimer > 0 then
            toastTimer -= dt
            if toastTimer <= 0 then
                anim("toastIn", 0, 0.25, "outCubic", function(v) toastLabel.TextTransparency = 1 - v end, 0, function()
                    if toastLabel then toastLabel.Visible = false end
                end)
            end
        end
        if autosaveDirty then
            autosaveClock += dt
            if autosaveClock >= 0.5 then
                autosaveDirty = false
                autosaveClock = 0
                saveSettingsToDisk()
                if validConfigName(activeConfigName) then
                    saveConfig(activeConfigName)
                end
            end
        end
        sinceTiles += dt
        if sinceTiles >= 0.35 then
            sinceTiles = 0
            updateTiles()
        end
    end

    --========================================================
    -- unload
    --========================================================
    unloadMenu = function(instant)
        if not window or unloading then return end
        unloading = true
        local function finish()
            for _, c in ipairs(connections) do
                if c then pcall(function() c:Disconnect() end) end
            end
            connections = {}
            for i = #activeKeys, 1, -1 do activeKeys[i] = nil end
            for _, c in pairs(channels) do c.active = false; c.done = nil end
            if menuGui then pcall(function() menuGui:Destroy() end) end
            menuGui = nil
            fx = nil
            window = nil
            viewport = nil
            menuBuilt = false
            autosaveDirty = false
            saveSettingsToDisk()
            if validConfigName(activeConfigName) then saveConfig(activeConfigName) end
            if type(onUnloaded) == "function" then pcall(onUnloaded) end
        end
        if instant or not state.motion then
            finish()
            return
        end
        closeSettingsNow()
        closeConfigsNow()
        window.Visible = true
        anim("open", 0, 0.2, "inCubic", function(v)
            local e = clamp01(v)
            if window then
                fadeGroup(window, 1 - e)
                windowScale.Scale = fitScale * (0.95 + 0.05 * e)
            end
        end, 0, finish)
    end

    --========================================================
    -- boot sequence
    --========================================================
    menuBuilt = true
    local bootNotice = nil
    if state.autoLoad and validConfigName(state.autoLoadName) then
        local loaded = readConfig(state.autoLoadName)
        if loaded then
            resetStateDefaults(CONFIG_EXCLUDE)
            applyLoadedState(loaded)
            activeConfigName = trimName(state.autoLoadName)
            state.activeConfig = activeConfigName
        else
            resetStateDefaults(CONFIG_EXCLUDE)
            state.autoLoad = false
            state.autoLoadName = ""
            state.activeConfig = ""
            activeConfigName = ""
            bootNotice = "Auto load config not found — defaults restored"
            markDirty()
        end
    end
    anim("tabY", categoryRows[1] and categoryRows[1].row.Position.Y.Offset or 0, 0, "outCubic", function(v)
        tabPill.Position = UDim2.fromOffset(12, v)
    end)
    applyFilterInstant(false)
    rebuildActive(true)
    refresh(true)
    applyFilterInstant(false)
    window.Visible = true
    mode = "open"
    anim("open", 1, 0.26, "outQuart", applyOpen)
    fit(false)
    contentShow(10)
    tick = trackConn(RunService.RenderStepped:Connect(function(dt)
        if window then menuTick(dt) end
    end))
    showToast(bootNotice or "UI preview build · functions are stubs")
    return {
        toggle = function() setMode(mode == "hidden" and "open" or "hidden") end,
        setMode = setMode,
        unload = unloadMenu,
        refresh = refresh,
        isOpen = function() return mode == "open" end,
        state = state,
    }
end

--==============================================================
-- persistent host: create / reopen menu, hotkeys, global API
--==============================================================
do
    local loaded = loadSettingsFromDisk()
    if loaded then applyLoadedState(loaded) end

    local instance = nil
    local exportApi

    local function openMenu()
        if instance then
            instance.setMode("open")
            return instance
        end
        instance = createMenu(function()
            instance = nil
        end)
        exportApi()
        return instance
    end

    exportApi = function()
        local api = {
            version = VERSION,
            open = function() return openMenu() end,
            toggle = function()
                if instance then instance.toggle() else openMenu() end
            end,
            unload = function(instant)
                if instance then instance.unload(instant) end
            end,
            isOpen = function() return instance ~= nil and instance.isOpen() end,
            refresh = function() if instance then instance.refresh() end end,
            state = state,
        }
        pcall(function()
            if type(getgenv) == "function" then getgenv().BysterMenu = api end
            _G.BysterMenu = api
        end)
    end

    openMenu()

    -- single persistent hotkey receiver: reopens the menu after unload
    UserInputService.InputBegan:Connect(function(input, consumed)
        if consumed then return end
        local okFocus, focused = pcall(function() return UserInputService:GetFocusedTextBox() end)
        if okFocus and focused then return end
        if not instance then
            if input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.K then
                openMenu()
            end
        end
    end)
end

-- Working runtime for BysterHub menu:
--   Aim lock (hypershot aimbot)
--   Triggerbot / No Recoil / ESP (highlight, boxes, labels)
--   Unlock All Skins + Weapons / World (lighting, clouds, snow, rain, camera FOV)
--   Speedhack
--   FOV circle + target marker (Drawing + ScreenGui fallback)
local HYPER_RT = (function()
    local UIS = UserInputService
    local RS = game:GetService("ReplicatedStorage")
    local LT = game:GetService("Lighting")
    local G = (type(getgenv) == "function" and getgenv()) or _G

    local gethuiFn = resolveApi("gethui")

    local cfg = {
        aimlock = false,
        aimKey = "Right Mouse", aimSmooth = 5,
        fovPx = 200, targetPart = "Auto", maxDistance = 900,
        wallCheck = true, teamCheck = true,
        indicator = true, aimMarker = true,
        showFov = false,
        trigger = false, triggerDelay = 60, triggerRadius = 10,
        noRecoil = false,
        esp = false, boxes = false, team = false,
        fullbright = false, noFog = false, camFovOn = false, camFov = 70,
        worldTint = false, worldColor = "Default", worldBrightness = 1, worldSaturation = 1,
        cloudsOn = false, cloudCover = 0.6, cloudDensity = 1,
        snowOn = false, snowRate = 40,
        rainOn = false, rainRate = 60,
        speedhack = false, speedMult = 15, antiSlow = false,
        unlockSkins = false, equipped = {}, unlockWeapons = false, slotModels = {},
    }

    local R = { stopped = false, conns = {}, esp = {}, fakeOwned = {} }
    local modsReady = false
    local function running() return not R.stopped end
    local function alive() return (not R.stopped) and modsReady end
    local function conn(c) table.insert(R.conns, c) return c end

    local function pull()
        cfg.aimlock = state.aimlock == true
        cfg.aimKey = tostring(state.aimKey or "Right Mouse")
        cfg.aimSmooth = tonumber(state.aimSmooth) or 5
        cfg.fovPx = math.max(8, tonumber(state.fovPx) or 200)
        cfg.targetPart = tostring(state.targetPart or "Auto")
        cfg.maxDistance = tonumber(state.maxDistance) or 900
        cfg.wallCheck = state.wallCheck ~= false
        cfg.teamCheck = state.teamCheck ~= false
        cfg.indicator = state.indicator ~= false
        cfg.aimMarker = state.aimMarker ~= false
        cfg.showFov = state.showFov == true
        cfg.trigger = state.triggerbot == true
        cfg.triggerDelay = tonumber(state.triggerDelay) or 60
        cfg.triggerRadius = tonumber(state.triggerRadius) or 10
        cfg.noRecoil = state.noRecoil == true
        cfg.esp = state.esp == true
        cfg.boxes = state.boxes == true
        cfg.team = state.team == true
        cfg.fullbright = state.fullbright == true
        cfg.noFog = state.noFog == true
        cfg.camFovOn = state.camFovOn == true
        cfg.camFov = tonumber(state.camFov) or 70
        cfg.worldTint = state.worldTint == true
        cfg.worldColor = tostring(state.worldColor or "Default")
        cfg.worldBrightness = tonumber(state.worldBrightness) or 1
        cfg.worldSaturation = tonumber(state.worldSaturation) or 1
        cfg.cloudsOn = state.cloudsOn == true
        cfg.cloudCover = tonumber(state.cloudCover) or 0.6
        cfg.cloudDensity = tonumber(state.cloudDensity) or 1
        cfg.snowOn = state.snowOn == true
        cfg.snowRate = tonumber(state.snowRate) or 40
        cfg.rainOn = state.rainOn == true
        cfg.rainRate = tonumber(state.rainRate) or 60
        cfg.speedhack = state.speedhack == true
        cfg.speedMult = tonumber(state.speedMult) or 15
        cfg.antiSlow = state.antiSlow == true
        cfg.unlockSkins = state.unlockSkins == true
        cfg.unlockWeapons = state.unlockWeapons == true
    end

    local AH, VM, EC, GS, GunSkins, Net, MenuShared, LoadoutShared, MenuMod, WAL
    local Entities
    local function resolveMods()
        if modsReady then return true end
        local pg = LP and LP:FindFirstChild("PlayerGui")
        if not pg then return false end
        local fp = pg:FindFirstChild("FirstPersonGUI")
        local fpAh = fp and fp:FindFirstChild("ActionHandler")
        if not fpAh then return false end
        local ml = pg:FindFirstChild("MenuUI")
        if not ml then return false end
        local ok = pcall(function()
            AH = require(fpAh)
            VM = require(fpAh.ViewModel)
            EC = require(RS.Entity.EntityClient)
            GS = require(RS.Modules.GlobalStuff)
            GunSkins = require(RS.Modules.SkinModules.SkinModule.GunSkins)
            Net = require(RS.Modules.NetworkModule2)
            MenuMod = require(RS.Modules.MenuMod)
            WAL = require(RS.Modules.WeaponAssetsLoader)
            local mlocal = ml.MenuLocal
            MenuShared = require(mlocal.Shared)
            LoadoutShared = require(mlocal.Loadout.LoadoutShared)
            if not Entities then Entities = workspace:FindFirstChild("Entities") end
        end)
        if not ok then return false end
        pcall(function() if type(setthreadidentity) == "function" then setthreadidentity(8) end end)
        modsReady = true
        return true
    end

    local function localModel()
        if not EC then return (LP and LP.Character) or nil end
        local ok, m = pcall(EC.GetLocalModel, EC)
        return ok and m or (LP and LP.Character)
    end

    local function inMatch()
        if not (modsReady and AH) then return false end
        local m = localModel()
        local ok, isLocal = pcall(AH.IsLocalPlayer, AH)
        return m ~= nil and m:GetAttribute("Alive") ~= false and ok and isLocal == true
    end

    local function sameTeamModel(me, m)
        if me == m then return true end
        if GS and GS.SameTeam then
            local ok, same = pcall(GS.SameTeam, GS, me, m)
            if ok then return same == true end
        end
        local a, b = me and me:GetAttribute("Team"), m and m:GetAttribute("Team")
        if a ~= nil and b ~= nil then
            return a == b or tostring(a) == tostring(b)
        end
        return false
    end

    local function isEnemy(m, me)
        if m == me or not m:IsA("Model") then return false end
        if m:GetAttribute("Alive") == false or m:GetAttribute("KillPredicted") then return false end
        if me and cfg.teamCheck and sameTeamModel(me, m) then return false end
        return true
    end

    local function getEntities()
        if not Entities or not Entities.Parent then Entities = workspace:FindFirstChild("Entities") end
        return Entities
    end

    local function enemies()
        local list = {}
        local ent = getEntities()
        if not ent then return list end
        local me = localModel()
        local ok, kids = pcall(function() return ent:GetChildren() end)
        if not ok then return list end
        for _, m in ipairs(kids) do
            if isEnemy(m, me) and m:FindFirstChild("Head") then table.insert(list, m) end
        end
        return list
    end

    --========================== Aim lock (hypershot) ==========================
    local function rayParams()
        local p = RaycastParams.new()
        p.FilterType = Enum.RaycastFilterType.Exclude
        local ex = { getEntities(), workspace.CurrentCamera }
        local ig = workspace:FindFirstChild("IgnoreThese")
        if ig then table.insert(ex, ig) end
        local lc = LP and LP.Character
        if lc then table.insert(ex, lc) end
        p.FilterDescendantsInstances = ex
        p.IgnoreWater = true
        return p
    end

    local function visible(part, params)
        local cam = workspace.CurrentCamera
        if not cam then return false end
        local origin = cam.CFrame.Position
        return workspace:Raycast(origin, part.Position - origin, params) == nil
    end

    local function aimPartOf(m)
        if cfg.targetPart == "Torso" then return m:FindFirstChild("UpperTorso") or m:FindFirstChild("HumanoidRootPart") end
        if cfg.targetPart == "HumanoidRootPart" then return m:FindFirstChild("HumanoidRootPart") end
        return m:FindFirstChild("Head")
    end

    local function bestTarget(radius, forceWall)
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local vp = cam.ViewportSize
        local center = Vector2.new(vp.X / 2, vp.Y / 2)
        local params = (cfg.wallCheck or forceWall) and rayParams()
        local best, bestD
        for _, m in ipairs(enemies()) do
            local part = aimPartOf(m)
            if part then
                local pos, on = cam:WorldToViewportPoint(part.Position)
                if on then
                    local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                    if d <= radius and (not bestD or d < bestD) and (not params or visible(part, params)) then
                        best, bestD = part, d
                    end
                end
            end
        end
        return best
    end

    local function aimHeld()
        if cfg.aimKey == "Always" then return true end
        local btn = cfg.aimKey == "Left Mouse" and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2
        return UIS:IsMouseButtonPressed(btn)
    end

    local TAU = math.pi * 2
    local function angles(d) return math.atan2(-d.X, -d.Z), math.asin(math.clamp(d.Y, -1, 1)) end
    local function wrap(a) return (a + math.pi) % TAU - math.pi end

    local function aimAt(part)
        local cam = workspace.CurrentCamera
        if not (cam and AH) then return end
        local c = cam.CFrame
        local ty, tp = angles((part.Position - c.Position).Unit)
        local cy, cp = angles(c.LookVector)
        local s = 1 / math.max(cfg.aimSmooth, 1)
        local dy, dp = wrap(ty - cy) * s, (tp - cp) * s
        local cr = AH:GetCamRot()
        AH:UpdateCamRot(Vector2.new((cr.X + dy) % TAU, math.clamp(cr.Y + dp, -1.5533, 1.5533)), 0, 0)
    end

    --==================== FOV ring + target marker overlay ====================
    local uiParent
    local function getUiParent()
        if uiParent and uiParent.Parent then return uiParent end
        if type(gethuiFn) == "function" then
            local ok, h = pcall(gethuiFn)
            if ok and typeof(h) == "Instance" then uiParent = h return h end
        end
        local ok, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok and cg then uiParent = cg return cg end
        local pg = LP and LP:FindFirstChild("PlayerGui")
        uiParent = pg
        return pg
    end

    local ringGui, ringFrame, ringStroke, markerFrame, markerStroke
    local drawRing, drawMarker
    pcall(function()
        if Drawing == nil then return end
        drawRing = Drawing.new("Circle")
        drawRing.Thickness = 1.5
        drawRing.NumSides = 64
        drawRing.Filled = false
        drawRing.Color = Color3.fromRGB(255, 156, 189)
        drawRing.Transparency = 0.8
        drawRing.Visible = false
        drawMarker = Drawing.new("Circle")
        drawMarker.Thickness = 2
        drawMarker.Radius = 8
        drawMarker.Filled = false
        drawMarker.Color = Color3.fromRGB(0, 255, 130)
        drawMarker.Transparency = 1
        drawMarker.Visible = false
    end)

    local function ensureOverlay()
        if ringGui and ringGui.Parent then return true end
        local parent = getUiParent()
        if not parent then return false end
        pcall(function()
            local old = parent:FindFirstChild("BysterOverlayGui")
            if old then old:Destroy() end
            local gui = Instance.new("ScreenGui")
            gui.Name = "BysterOverlayGui"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 170
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.Parent = parent
            ringGui = gui

            local ring = Instance.new("Frame")
            ring.Name = "FovRing"
            ring.AnchorPoint = Vector2.new(0.5, 0.5)
            ring.Size = UDim2.fromOffset(400, 400)
            ring.BackgroundTransparency = 1
            ring.BorderSizePixel = 0
            ring.Visible = false
            ring.Parent = gui
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = ring
            local stroke = Instance.new("UIStroke")
            stroke.Thickness = 1.5
            stroke.Color = Color3.fromRGB(255, 156, 189)
            stroke.Transparency = 0.2
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Parent = ring
            ringFrame, ringStroke = ring, stroke

            local dot = Instance.new("Frame")
            dot.Name = "TargetMarker"
            dot.AnchorPoint = Vector2.new(0.5, 0.5)
            dot.Size = UDim2.fromOffset(16, 16)
            dot.BackgroundTransparency = 1
            dot.BorderSizePixel = 0
            dot.Visible = false
            dot.Parent = gui
            local dc = Instance.new("UICorner")
            dc.CornerRadius = UDim.new(1, 0)
            dc.Parent = dot
            local ds = Instance.new("UIStroke")
            ds.Thickness = 2
            ds.Color = Color3.fromRGB(0, 255, 130)
            ds.Transparency = 0
            ds.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            ds.Parent = dot
            markerFrame, markerStroke = dot, ds
        end)
        return ringGui ~= nil
    end

    local function updateOverlay(hasTarget, targetPos)
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize
        local ringOn = cfg.showFov and cfg.aimlock and vp ~= nil and vp.X > 0 and vp.Y > 0
        local cx, cy = 0, 0
        if vp then cx, cy = vp.X / 2, vp.Y / 2 end
        if ringOn then ensureOverlay() end
        if drawRing then
            if ringOn then
                drawRing.Position = Vector2.new(cx, cy)
                drawRing.Radius = cfg.fovPx
            end
            drawRing.Visible = ringOn
        end
        if ringFrame then
            ringFrame.Visible = ringOn
            if ringOn then
                ringFrame.Position = UDim2.fromOffset(cx, cy)
                local d = math.floor(cfg.fovPx * 2 + 0.5)
                ringFrame.Size = UDim2.fromOffset(d, d)
            end
        end
        local mOn, mx, my = false, 0, 0
        if hasTarget and cfg.indicator and cfg.aimMarker and targetPos and cam then
            local ok, pos, on = pcall(function() return cam:WorldToViewportPoint(targetPos) end)
            if ok and on and pos.Z > 0 then mOn, mx, my = true, pos.X, pos.Y end
        end
        if drawMarker then
            if mOn then drawMarker.Position = Vector2.new(mx, my) end
            drawMarker.Visible = mOn
        end
        if markerFrame then
            markerFrame.Visible = mOn
            if mOn then markerFrame.Position = UDim2.fromOffset(mx, my) end
        end
    end

    --========================== ESP: highlight / boxes / labels ==========================
    local espFolder, espGui, espEntries = nil, nil, {}

    local function ensureEspContainers()
        local parent = getUiParent()
        if not parent then return false end
        if not (espFolder and espFolder.Parent) then
            local old = parent:FindFirstChild("BysterEspFolder")
            if old then pcall(function() old:Destroy() end) end
            local f = Instance.new("Folder")
            f.Name = "BysterEspFolder"
            f.Parent = parent
            espFolder = f
        end
        if not (espGui and espGui.Parent) then
            local old = parent:FindFirstChild("BysterEspGui")
            if old then pcall(function() old:Destroy() end) end
            local gui = Instance.new("ScreenGui")
            gui.Name = "BysterEspGui"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 150
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.Parent = parent
            espGui = gui
        end
        return true
    end

    local function newEspEntry(m)
        local e = { hl = nil, box = nil, label = nil }
        if cfg.esp then
            local hl = Instance.new("Highlight")
            hl.FillTransparency = 0.6
            hl.FillColor = Color3.fromRGB(255, 156, 189)
            hl.OutlineColor = Color3.fromRGB(255, 255, 255)
            hl.OutlineTransparency = 0
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.Adornee = m
            hl.Parent = espFolder
            e.hl = hl
        end
        if cfg.boxes or cfg.team then
            local box = Instance.new("Frame")
            box.Name = "Box"
            box.BackgroundTransparency = 1
            box.BorderSizePixel = 0
            box.Visible = false
            box.Parent = espGui
            local stroke = Instance.new("UIStroke")
            stroke.Thickness = 1.5
            stroke.Color = Color3.fromRGB(255, 156, 189)
            stroke.Transparency = 0
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Parent = box
            e.box, e.stroke = box, stroke
        end
        if cfg.team then
            local lbl = Instance.new("TextLabel")
            lbl.Name = "Label"
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.GothamBold
            lbl.TextSize = 13
            lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
            lbl.TextStrokeTransparency = 0.4
            lbl.Text = m.Name
            lbl.Visible = false
            lbl.Parent = espGui
            e.label = lbl
        end
        return e
    end

    local function destroyEspEntry(e)
        if not e then return end
        if e.hl then pcall(function() e.hl:Destroy() end) end
        if e.box then pcall(function() e.box:Destroy() end) end
        if e.label then pcall(function() e.label:Destroy() end) end
    end

    local function clearEsp()
        for m, e in pairs(espEntries) do destroyEspEntry(e); espEntries[m] = nil end
    end

    local espAccum = 0
    local function updateEsp(dt)
        if not (cfg.esp or cfg.boxes or cfg.team) then
            if next(espEntries) ~= nil then clearEsp() end
            return
        end
        espAccum = espAccum + (dt or 0)
        if espAccum < 0.08 then return end
        espAccum = 0
        if not ensureEspContainers() then return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        local camPos = cam.CFrame.Position
        local keep = {}
        for _, m in ipairs(enemies()) do
            local head = m:FindFirstChild("Head")
            local body = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso")
            if head and body then
                keep[m] = true
                local e = espEntries[m]
                if not e then e = newEspEntry(m); espEntries[m] = e end
                if e.hl then e.hl.Adornee = m end
                local hp = head.Position
                local bp = body.Position
                local d = (hp - camPos).Magnitude
                local hx, hy, hunit = cam:WorldToViewportPoint(hp)
                local bx, by, bunit = cam:WorldToViewportPoint(bp)
                local on = hunit and bunit and hx > -200 and hx < vp.X + 200 and hy > -200 and hy < vp.Y + 200
                if e.box then
                    e.box.Visible = cfg.boxes and on
                    if cfg.boxes and on then
                        local top = math.min(hy, by)
                        local bottom = math.max(hy, by)
                        local height = math.max(24, (bottom - top) * 1.35 + 10)
                        local width = math.max(18, height * 0.62)
                        local cx = (hx + bx) / 2
                        e.box.Position = UDim2.fromOffset(math.floor(cx - width / 2), math.floor(top - height * 0.18))
                        e.box.Size = UDim2.fromOffset(math.floor(width), math.floor(height))
                        e.box.ZIndex = 2
                    end
                end
                if e.label then
                    e.label.Visible = cfg.team and on
                    if cfg.team and on then
                        e.label.Text = string.format("%s  %d HP  %dm", m.Name, math.floor(m:GetAttribute("Health") or 0), math.floor(d))
                        e.label.Size = UDim2.fromOffset(220, 16)
                        e.label.Position = UDim2.fromOffset(math.floor(hx - 110), math.floor(math.max(hy, by) + 14))
                        e.label.ZIndex = 3
                    end
                end
            end
        end
        for m, e in pairs(espEntries) do
            if not keep[m] then destroyEspEntry(e); espEntries[m] = nil end
        end
    end

    --========================== World (lighting + color + clouds + weather + camera) ==========================
    local worldBackup, origFov, fovCam = nil, nil, nil
    local WORLD_KEYS = { "Brightness", "ClockTime", "Ambient", "OutdoorAmbient", "FogStart", "FogEnd", "FogColor", "GlobalShadows" }
    local WORLD_COLORS = {
        Default = { tint = Color3.fromRGB(255, 255, 255), ambient = Color3.fromRGB(180, 180, 180), outdoor = Color3.fromRGB(180, 180, 180) },
        Sunset = { tint = Color3.fromRGB(255, 150, 90), ambient = Color3.fromRGB(255, 170, 120), outdoor = Color3.fromRGB(215, 120, 80) },
        Night = { tint = Color3.fromRGB(90, 120, 230), ambient = Color3.fromRGB(70, 85, 150), outdoor = Color3.fromRGB(55, 70, 130) },
        Neon = { tint = Color3.fromRGB(190, 90, 255), ambient = Color3.fromRGB(150, 90, 255), outdoor = Color3.fromRGB(70, 190, 255) },
        Crimson = { tint = Color3.fromRGB(255, 70, 70), ambient = Color3.fromRGB(210, 70, 70), outdoor = Color3.fromRGB(150, 45, 45) },
        Ice = { tint = Color3.fromRGB(150, 225, 255), ambient = Color3.fromRGB(180, 230, 255), outdoor = Color3.fromRGB(130, 195, 255) },
        Toxic = { tint = Color3.fromRGB(120, 255, 70), ambient = Color3.fromRGB(145, 255, 95), outdoor = Color3.fromRGB(80, 200, 60) },
        Void = { tint = Color3.fromRGB(60, 30, 95), ambient = Color3.fromRGB(35, 25, 65), outdoor = Color3.fromRGB(25, 18, 45) },
        Pink = { tint = Color3.fromRGB(255, 145, 205), ambient = Color3.fromRGB(255, 175, 220), outdoor = Color3.fromRGB(255, 130, 190) },
        Gold = { tint = Color3.fromRGB(255, 220, 110), ambient = Color3.fromRGB(255, 228, 150), outdoor = Color3.fromRGB(230, 190, 95) },
    }

    local ccEffect = nil
    local cloudRef, cloudSaved = nil, nil
    local weatherAtt, snowEmit, rainEmit = nil, nil, nil

    local function captureWorld()
        if worldBackup or not LT then return end
        worldBackup = {}
        for _, k in ipairs(WORLD_KEYS) do
            local ok, v = pcall(function() return LT[k] end)
            if ok then worldBackup[k] = v end
        end
    end

    local function destroyWeather()
        if weatherAtt then pcall(function() weatherAtt:Destroy() end) end
        weatherAtt, snowEmit, rainEmit = nil, nil, nil
    end

    local function restoreClouds()
        if cloudRef and cloudSaved then
            pcall(function()
                cloudRef.Enabled = cloudSaved.Enabled
                cloudRef.Cover = cloudSaved.Cover
                cloudRef.Density = cloudSaved.Density
                cloudRef.Color = cloudSaved.Color
            end)
        end
        cloudRef, cloudSaved = nil, nil
    end

    local function restoreWorld()
        if ccEffect then
            pcall(function() ccEffect:Destroy() end)
            ccEffect = nil
        end
        destroyWeather()
        restoreClouds()
        if not (LT and worldBackup) then worldBackup = nil return end
        pcall(function()
            for k, v in pairs(worldBackup) do LT[k] = v end
        end)
        worldBackup = nil
    end

    local function getTerrain()
        local ok, t = pcall(function() return workspace:FindFirstChild("Terrain") end)
        if ok and t then return t end
        local ok2, t2 = pcall(function() return workspace.Terrain end)
        return ok2 and t2 or nil
    end

    local function ensureClouds()
        if cloudRef and cloudRef.Parent then return cloudRef end
        local terrain = getTerrain()
        if not terrain then return nil end
        local ok, c = pcall(function()
            local found = terrain:FindFirstChild("Clouds")
            if not found then found = terrain:FindFirstChildOfClass("Clouds") end
            if not found then
                found = Instance.new("Clouds")
                found.Name = "Clouds"
                found.Parent = terrain
            end
            return found
        end)
        if not ok or not c then return nil end
        cloudRef = c
        cloudSaved = {}
        pcall(function()
            cloudSaved.Enabled = c.Enabled
            cloudSaved.Cover = c.Cover
            cloudSaved.Density = c.Density
            cloudSaved.Color = c.Color
        end)
        return c
    end
    local function ensureWeather()
        if weatherAtt and weatherAtt.Parent then return weatherAtt end
        local parent = getTerrain() or workspace
        local att = Instance.new("Attachment")
        att.Name = "BysterWeatherAtt"
        att.WorldPosition = Vector3.new(0, 20, 0)
        att.Parent = parent
        weatherAtt = att

        local snow = Instance.new("ParticleEmitter")
        snow.Name = "BysterSnow"
        snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        snow.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(235, 245, 255))
        snow.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.5, 0.42),
            NumberSequenceKeypoint.new(1, 0.2),
        })
        snow.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.8, 0.35),
            NumberSequenceKeypoint.new(1, 0.75),
        })
        snow.Lifetime = NumberRange.new(2.4, 4.8)
        snow.Speed = NumberRange.new(3, 7)
        snow.SpreadAngle = Vector2.new(28, 28)
        snow.RotSpeed = NumberRange.new(-40, 40)
        snow.Acceleration = Vector3.new(0, -1.5, 0)
        snow.LightInfluence = 0.15
        snow.ZOffset = 1
        snow.Enabled = false
        pcall(function() snow.EmissionDirection = Enum.NormalId.Bottom end)
        snow.Parent = att
        snowEmit = snow

        local rain = Instance.new("ParticleEmitter")
        rain.Name = "BysterRain"
        rain.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        rain.Color = ColorSequence.new(Color3.fromRGB(175, 210, 255), Color3.fromRGB(205, 230, 255))
        rain.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0.22),
        })
        rain.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.75),
        })
        rain.Lifetime = NumberRange.new(0.5, 0.75)
        rain.Speed = NumberRange.new(70, 110)
        rain.SpreadAngle = Vector2.new(5, 5)
        rain.Acceleration = Vector3.new(0, -60, 0)
        rain.LightInfluence = 0
        rain.ZOffset = 1.5
        rain.Enabled = false
        pcall(function() rain.EmissionDirection = Enum.NormalId.Bottom end)
        pcall(function()
            rain.Squash = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.12) })
        end)
        rain.Parent = att
        rainEmit = rain
        return att
    end

    local function applyWorld()
        if LT then
            local anyLight = cfg.fullbright or cfg.noFog or cfg.worldTint
            if anyLight then
                captureWorld()
                local preset = WORLD_COLORS[cfg.worldColor] or WORLD_COLORS.Default
                local b = math.clamp(cfg.worldBrightness, 0.5, 3)
                local sat = math.clamp(cfg.worldSaturation, 0, 2)
                if cfg.worldTint then
                    if not (ccEffect and ccEffect.Parent) then
                        local okC, cc = pcall(function()
                            local fx = Instance.new("ColorCorrectionEffect")
                            fx.Name = "BysterWorldCC"
                            fx.Parent = LT
                            return fx
                        end)
                        if okC then ccEffect = cc end
                    end
                    if ccEffect then
                        pcall(function()
                            ccEffect.Enabled = true
                            ccEffect.TintColor = preset.tint
                            ccEffect.Brightness = math.clamp(b - 1, -1, 1)
                            ccEffect.Saturation = math.clamp(sat - 1, -1, 1)
                        end)
                    end
                elseif ccEffect then
                    pcall(function() ccEffect:Destroy() end)
                    ccEffect = nil
                end
                if worldBackup then
                    pcall(function()
                        for k, v in pairs(worldBackup) do LT[k] = v end
                        if cfg.fullbright then
                            LT.Brightness = 3
                            LT.ClockTime = 12
                            LT.Ambient = Color3.fromRGB(180, 180, 180)
                            LT.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
                            LT.GlobalShadows = false
                        end
                        if cfg.noFog then
                            LT.FogStart = 100000
                            LT.FogEnd = 100000
                        end
                        if cfg.worldTint then
                            if not cfg.fullbright then
                                LT.Brightness = b
                                LT.Ambient = preset.ambient
                                LT.OutdoorAmbient = preset.outdoor
                            else
                                LT.Brightness = math.clamp(3 * b, 0.5, 5)
                            end
                        end
                    end)
                end
            else
                if ccEffect then pcall(function() ccEffect:Destroy() end) ccEffect = nil end
                if worldBackup then restoreWorld() end
            end
        end
        if cfg.cloudsOn then
            local c = ensureClouds()
            if c then
                pcall(function()
                    c.Enabled = true
                    c.Cover = math.clamp(cfg.cloudCover, 0, 1)
                    c.Density = math.clamp(cfg.cloudDensity, 0, 1)
                    if cfg.worldTint then
                        local preset = WORLD_COLORS[cfg.worldColor] or WORLD_COLORS.Default
                        c.Color = preset.tint
                    elseif cloudSaved and cloudSaved.Color ~= nil then
                        c.Color = cloudSaved.Color
                    end
                end)
            end
        elseif cloudRef then
            restoreClouds()
        end

        local cam = workspace.CurrentCamera
        if cfg.snowOn or cfg.rainOn then
            local att = ensureWeather()
            if att then
                if cam then
                    local cp = cam.CFrame.Position
                    pcall(function() att.WorldPosition = cp + Vector3.new(0, 16, 0) end)
                end
                if snowEmit then
                    pcall(function()
                        snowEmit.Enabled = cfg.snowOn
                        snowEmit.Rate = math.clamp(cfg.snowRate, 5, 100) * 10
                    end)
                end
                if rainEmit then
                    pcall(function()
                        rainEmit.Enabled = cfg.rainOn
                        rainEmit.Rate = math.clamp(cfg.rainRate, 5, 100) * 12
                    end)
                end
            end
        elseif weatherAtt then
            destroyWeather()
        end

        if cfg.camFovOn and cam then
            if fovCam ~= cam then
                fovCam = cam
                origFov = cam.FieldOfView
            end
            local deg = math.clamp(cfg.camFov, 40, 120)
            pcall(function() cam.FieldOfView = deg end)
        elseif fovCam then
            local oc = fovCam
            local of = origFov
            if oc and of then pcall(function() oc.FieldOfView = of end) end
            fovCam, origFov = nil, nil
        end
    end
    --========================== recoil / trigger / render ==========================
    local triggerDown = false
    local function releaseTrigger()
        if triggerDown then
            triggerDown = false
            pcall(mouse1release)
        end
    end

    local origRecoil, origEquip, origFire, origInvoke, origCall
    local recoilPatched = false
    local function applyRecoil()
        if not (AH and origRecoil ~= nil) then return end
        if cfg.noRecoil then
            rawset(AH, "WeaponRecoil", function() end)
            recoilPatched = true
        elseif recoilPatched then
            rawset(AH, "WeaponRecoil", origRecoil)
            recoilPatched = false
        end
    end

    local renderConn = RunService.RenderStepped:Connect(function(dt)
        if not running() then return end
        pull()
        local target = nil
        if cfg.aimlock and alive() and inMatch() and aimHeld() and not UIS:GetFocusedTextBox() then
            local part = bestTarget(cfg.fovPx)
            if part then
                pcall(aimAt, part)
                target = { pos = part.Position }
            end
        end
        local markerPos = target and target.pos or nil
        pcall(updateOverlay, target ~= nil, markerPos)
        pcall(updateEsp, dt or 0)
        pcall(applyWorld)
    end)
    conn(renderConn)

    --========================== Speedhack (ported from ixa) ==========================
    local function applySpeedhack(dt)
        if not (cfg.speedhack or cfg.antiSlow) then return end
        local ch = LP and LP.Character
        if not ch then return end
        local root = ch:FindFirstChild("HumanoidRootPart")
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if not (root and hum) then return end
        if cfg.antiSlow and hum.WalkSpeed < 16 then hum.WalkSpeed = 16 end
        if not cfg.speedhack or type(dt) ~= "number" or dt <= 0 then return end
        local md = hum.MoveDirection
        if md and md.Magnitude > 0 then
            local base = hum.WalkSpeed
            if cfg.antiSlow and base < 16 then base = 16 end
            local mult = math.clamp(cfg.speedMult, 10, 100) / 10
            if mult > 1 then
                pcall(function()
                    root.CFrame = root.CFrame + (md.Unit * base * (mult - 1) * dt)
                end)
            end
        end
    end
    conn(RunService.Heartbeat:Connect(function(dt)
        if not running() then return end
        pcall(applySpeedhack, dt)
    end))

    --========================== unlock skins + weapons ==========================
    local Assets, Bones, camoNames, allWeapons = nil, nil, {}, {}
    local function cachedOnClient(name)
        if not (GS and Assets and Bones) then return false end
        local ok, res = pcall(function()
            local w = GS:GetWSettings(name)
            return Assets:FindFirstChild(name) ~= nil and (Bones:FindFirstChild(name) ~= nil or (w and w.VariantOf and Bones:FindFirstChild(w.VariantOf) ~= nil))
        end)
        return ok and res == true
    end
    local function prefetch(name)
        if name and name ~= "Off" and not cachedOnClient(name) and WAL then pcall(WAL.Prefetch, WAL, { name }) end
    end
    local function slotOf(w)
        local map = MenuShared and MenuShared.WEAPON_TYPE_TO_INDEX
        return map and w and w.Type and map[w.Type]
    end
    local function modelFor(w)
        if not cfg.unlockWeapons then return "Off" end
        local slot = slotOf(w)
        return slot and cfg.slotModels[tostring(slot)] or "Off"
    end
    local function patchToolData(data)
        if not GS then return nil end
        local w = GS:GetWSettings(data.Name)
        if not w then return nil end
        local d = table.clone(data)
        local want = modelFor(w)
        if want ~= "Off" and want ~= d.Name then
            if cachedOnClient(want) then
                d.Name = want
                w = GS:GetWSettings(d.Name) or w
            else
                prefetch(want)
            end
        end
        local camo = cfg.unlockSkins and cfg.equipped[d.Name]
        if camo and GunSkins and GunSkins[camo] and not w.NoSkin then
            d.SkinData = { SkinName = camo }
        end
        return d
    end
    local FAKE = "byster-"
    local function isFake(v) return type(v) == "string" and v:sub(1, #FAKE) == FAKE end
    local function fakeIn(v, depth)
        if isFake(v) then return true end
        if type(v) == "table" and depth < 4 then
            for k, x in pairs(v) do if isFake(k) or fakeIn(x, depth + 1) then return true end end
        end
        return false
    end
    local function carriesFake(...)
        for i = 1, select("#", ...) do if fakeIn(select(i, ...), 0) then return true end end
        return false
    end
    local function namesFakeWeapon(...)
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "string" and R.fakeOwned[v] then return true end
        end
        return false
    end
    local function guard(orig, onBlocked)
        return function(self, name, ...)
            if alive() then
                if name == "EquipSkin" then
                    local weapon, uuid = ...
                    if type(weapon) == "string" then
                        if isFake(uuid) then
                            cfg.equipped[weapon] = uuid:sub(#FAKE + 1)
                            return onBlocked
                        end
                        cfg.equipped[weapon] = nil
                    end
                elseif name == "UnequipSkin" then
                    local weapon = ...
                    if type(weapon) == "string" then cfg.equipped[weapon] = nil end
                elseif name == "EquipLoadout" then
                    local _, slot, weapon, uuid = ...
                    if slot ~= nil and type(weapon) == "string" then
                        if isFake(uuid) or R.fakeOwned[weapon] then
                            cfg.slotModels[tostring(slot)] = weapon
                            prefetch(weapon)
                            return onBlocked
                        end
                        cfg.slotModels[tostring(slot)] = nil
                    end
                end
                if carriesFake(...) or namesFakeWeapon(...) then return onBlocked end
            end
            return orig(self, name, ...)
        end
    end
    local function skinWeapons()
        local cd = MenuShared and MenuShared.CoreData
        local set = {}
        if cd then
            for id, w in pairs(cd.Weapons or {}) do
                if not isFake(id) and type(w) == "table" and w.Data and w.Data.ID then set[w.Data.ID] = true end
            end
            for _, name in pairs(cfg.slotModels) do set[name] = true end
            for name in pairs(cd.EquippedWeaponItems or {}) do set[name] = true end
            for name in pairs(cd.Skins or {}) do set[name] = true end
        end
        if LoadoutShared and LoadoutShared.SelectedWeapon then set[LoadoutShared.SelectedWeapon] = true end
        return set
    end
    local function injectSkins()
        local cd = MenuShared and MenuShared.CoreData
        if not (cd and cd.Skins) then return end
        for weapon in pairs(skinWeapons()) do
            local ws = GS:GetWSettings(weapon)
            if type(weapon) == "string" and ws and not ws.NoSkin then
                local list = cd.Skins[weapon]
                if not list then list = {}; cd.Skins[weapon] = list end
                for _, camo in ipairs(camoNames) do
                    local id = FAKE .. camo
                    if not list[id] then list[id] = { Name = camo, UUID = id, IsCE = false, Time = 0 } end
                end
            end
        end
        if cd.EquippedSkins then
            for weapon, camo in pairs(cfg.equipped) do
                local cur = cd.EquippedSkins[weapon]
                if not (cur and cur[2] == FAKE .. camo) then
                    cd.EquippedSkins[weapon] = { camo, FAKE .. camo, false }
                end
            end
        end
    end
    local function removeSkins()
        local cd = MenuShared and MenuShared.CoreData
        if not cd then return end
        for _, list in pairs(cd.Skins or {}) do
            if type(list) == "table" then
                for id in pairs(list) do if isFake(id) then list[id] = nil end end
            end
        end
        for weapon, cur in pairs(cd.EquippedSkins or {}) do
            if type(cur) == "table" and isFake(cur[2]) then cd.EquippedSkins[weapon] = nil end
        end
        for id in pairs(cd.FavoritedSkins or {}) do if isFake(id) then cd.FavoritedSkins[id] = nil end end
    end
    local function collectWeapons()
        allWeapons = {}
        if not (GS and RS.Weapons and RS.Weapons.Modules) then return end
        for _, m in ipairs(RS.Weapons.Modules:GetChildren()) do
            local ok, w = pcall(GS.GetWSettings, GS, m.Name)
            if ok and type(w) == "table" and m.Name ~= "Random" and slotOf(w) then table.insert(allWeapons, m.Name) end
        end
    end
    local function injectWeapons()
        local cd = MenuShared and MenuShared.CoreData
        if not (cd and cd.Weapons and cd.OwnedWeapons) then return end
        local have = {}
        for id, item in pairs(cd.Weapons) do
            if not isFake(id) and type(item) == "table" and item.Data and item.Data.ID then have[item.Data.ID] = true end
        end
        local realView = setmetatable({ OwnedWeapons = have }, { __index = cd })
        for _, name in ipairs(allWeapons) do
            local id = FAKE .. "w-" .. name
            local real = have[name] or (function()
                local ok, v = pcall(MenuMod.IsWeaponUnlocked, MenuMod, name, realView, cd.Passes)
                return ok and v
            end)()
            if not have[name] and not real then
                if not cd.Weapons[id] then
                    cd.Weapons[id] = { UUID = id, Type = "Weapon", Created = { UserId = LP.UserId, TS = 0 }, Owners = {}, Data = { ID = name } }
                end
                R.fakeOwned[name] = true
                cd.OwnedWeapons[name] = true
            end
        end
    end
    local function removeWeapons()
        local cd = MenuShared and MenuShared.CoreData
        if not cd then return end
        for id in pairs(cd.Weapons or {}) do if isFake(id) then cd.Weapons[id] = nil end end
        for name in pairs(R.fakeOwned) do
            if cd.OwnedWeapons then cd.OwnedWeapons[name] = nil end
            if cd.EquippedWeaponItems and isFake(cd.EquippedWeaponItems[name]) then cd.EquippedWeaponItems[name] = nil end
        end
        R.fakeOwned = {}
    end

    --========================== lifecycle ==========================
    local threads = {}
    local function spawnLoop(fn)
        local t = task.spawn(fn)
        threads[#threads + 1] = t
    end

    function R.stop()
        if R.stopped then return end
        R.stopped = true
        for _, c in ipairs(R.conns) do pcall(function() c:Disconnect() end) end
        R.conns = {}
        pcall(releaseTrigger)
        pcall(clearEsp)
        if espFolder then pcall(function() espFolder:Destroy() end) espFolder = nil end
        if espGui then pcall(function() espGui:Destroy() end) espGui = nil end
        if ringGui then pcall(function() ringGui:Destroy() end) ringGui = nil end
        if drawRing then pcall(function() drawRing:Remove() end) drawRing = nil end
        if drawMarker then pcall(function() drawMarker:Remove() end) drawMarker = nil end
        ringFrame, markerFrame = nil, nil
        pcall(restoreWorld)
        local oc, of = fovCam, origFov
        if oc and of then pcall(function() oc.FieldOfView = of end) end
        fovCam, origFov = nil, nil
        if AH and origRecoil ~= nil then pcall(rawset, AH, "WeaponRecoil", origRecoil) end
        if VM and origEquip ~= nil then pcall(rawset, VM, "Equip", origEquip) end
        if Net then
            if origFire ~= nil then pcall(rawset, Net, "FireServer", origFire) end
            if origInvoke ~= nil then pcall(rawset, Net, "InvokeServer", origInvoke) end
            if origCall ~= nil then pcall(rawset, Net, "Call", origCall) end
        end
        pcall(removeSkins)
        pcall(removeWeapons)
    end

    spawnLoop(function()
        pcall(function()
            if not game:IsLoaded() then game.Loaded:Wait() end
        end)
        while running() and not modsReady do
            pcall(resolveMods)
            if not modsReady then task.wait(0.5) end
        end
        if not (running() and modsReady) then
            if not running() then return end
        end
        if alive() then
            local okInit = pcall(function()
                for name in pairs(GunSkins) do table.insert(camoNames, name) end
                Assets = RS.Weapons and RS.Weapons.Assets
                Bones = RS.Weapons and RS.Weapons.Bones
                collectWeapons()
                origRecoil = rawget(AH, "WeaponRecoil")
                origEquip = rawget(VM, "Equip")
                if origEquip then
                    rawset(VM, "Equip", function(self, data, ...)
                        if alive() and type(data) == "table" and AH:IsLocalPlayer() then
                            local ok, nd = pcall(patchToolData, data)
                            if ok and nd then data = nd end
                        end
                        return origEquip(self, data, ...)
                    end)
                end
                origFire = rawget(Net, "FireServer")
                origInvoke = rawget(Net, "InvokeServer")
                origCall = rawget(Net, "Call")
                if origFire then rawset(Net, "FireServer", guard(origFire)) end
                if origInvoke then rawset(Net, "InvokeServer", guard(origInvoke)) end
                if origCall then rawset(Net, "Call", guard(origCall)) end
            end)
            if not okInit then warn("[Byster] runtime init failed") end

            spawnLoop(function()
                while running() do
                    pull()
                    if alive() then pcall(applyRecoil) end
                    task.wait(0.1)
                end
            end)

            spawnLoop(function()
                while alive() do
                    if cfg.trigger and inMatch() and not UIS:GetFocusedTextBox() then
                        local part = bestTarget(cfg.triggerRadius, true)
                        if part and not triggerDown then
                            if cfg.triggerDelay > 0 then task.wait(cfg.triggerDelay / 1000) end
                            if alive() and cfg.trigger and bestTarget(cfg.triggerRadius, true) then
                                triggerDown = true
                                pcall(mouse1press)
                            end
                        elseif not part then
                            releaseTrigger()
                        end
                    else
                        releaseTrigger()
                    end
                    task.wait()
                end
                releaseTrigger()
            end)

            spawnLoop(function()
                local tick = 0
                while running() do
                    if alive() then
                        pull()
                        if cfg.unlockWeapons then pcall(injectWeapons) end
                        if cfg.unlockSkins then pcall(injectSkins) end
                        tick = tick + 1
                        if tick % 10 == 0 then
                            if not cfg.unlockSkins then pcall(removeSkins) end
                            if not cfg.unlockWeapons then pcall(removeWeapons) end
                        end
                    end
                    task.wait(0.2)
                end
            end)
        end
    end)

    return R
end)()

pcall(function() if type(getgenv) == "function" then getgenv().BysterHyper = HYPER_RT end end)
