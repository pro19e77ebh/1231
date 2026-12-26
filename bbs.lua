--[[
    BeeSwarm Hub - standalone UI + auto farm build for Bee Swarm Simulator.
    Based on the standalone menu engine from MENU.txt (window / sidebar / tabs /
    cards / search / active list / settings panel / configs) with BSS
    categories, defaults, option lists, feature definitions and its own runtime.
    Run as a LocalScript or via executor loadstring.
]]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local VERSION = "1.0.0-bss"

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
    -- farm
    autoFarm = false,
    autoField = true,
    farmField = "Auto",
    unloadAt = 100,
    unloadMin = 50,
    unloadDelay = 6,
    unloadTimeout = 15,
    -- auto upgrade (honey shop: next collector / bag)
    autoUpgrade = false,
    upgradeTools = true,
    upgradeBags = true,
    upgradeReserve = 10,
    -- coins / tokens
    farmCoins = false,
    coinsOnlyValuable = true,
    coinsFarmDist = 2000,
    espCoins = false,
    espCoinsOnlyValuable = false,
    espCoinsDist = 600,
    -- player
    antiAfk = false,
    walkSpeed = false,
    walkSpeedValue = 32,
    jumpPower = false,
    jumpPowerValue = 70,
    -- visuals
    fullbright = false,
    hideMobs = false,
    noFog = false,
    camFov = 70,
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
        dim = Color3.fromRGB(168, 172, 186):Lerp(a, 0.07), line = base:Lerp(a, 0.24),
        surface = base:Lerp(a, 0.05), raised = base:Lerp(a, 0.11),
        muted = base:Lerp(a, 0.42), shade = base:Lerp(black, 0.35),
        pale = a:Lerp(white, 0.55), branch = base:Lerp(dusk, 0.16),
        bud = b:Lerp(white, 0.5), petal = a:Lerp(dusk, 0.25),
        card = base:Lerp(a, 0.15), cardTop = base:Lerp(a, 0.25),
        field = Color3.fromRGB(16, 16, 18), body = Color3.fromRGB(8, 8, 10),
        onAccent = Color3.fromRGB(20, 14, 24),
        glow = a:Lerp(b, 0.35),
        activeCard = base:Lerp(a, 0.20),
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
    t.line = t.base:Lerp(t.accent, 0.24)
    t.dim = Color3.fromRGB(168, 172, 186):Lerp(t.accent, 0.07)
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

local ICON_DIR = "BeeSwarmHub/icons"
local iconAssetCache = {}

local function ensureDir(dir)
    if not HAS_FILES then return false end
    local ok = pcall(function()
        if not isfolderFn("BeeSwarmHub") then makefolderFn("BeeSwarmHub") end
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
-- option lists (Bee Swarm Simulator)
--==============================================================
local BSS_FIELDS = {
    "Sunflower Field", "Dandelion Field", "Blue Flower Field", "Clover Field",
    "Bamboo Field", "Pineapple Patch", "Strawberry Field", "Mushroom Field",
    "Spider Field", "Cactus Field", "Stump Field", "Pumpkin Patch",
    "Pine Tree Forest", "Rose Field", "Mountain Top Field", "Coconut Field",
    "Pepper Patch", "Hub Field", "Ant Field",
}

local FIELD_OPTS = { "Auto" }
for _, f in ipairs(BSS_FIELDS) do FIELD_OPTS[#FIELD_OPTS + 1] = f end

local OPT = {
    fieldList = FIELD_OPTS,
    camFovList = { 40, 50, 60, 70, 80, 90, 100, 110, 120 },
    bgEffectList = { "Gradient", "Stars", "Particles", "None" },
    screenFxList = { "None", "Snow", "Rain", "Sakura", "Stars", "Fireflies", "Embers", "Matrix", "Nebula", "Aurora" },
    densityList = { "Compact", "Normal", "Spacious" },
}

--==============================================================
-- storage paths
--==============================================================
local ROOT_DIR = "BeeSwarmHub"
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
-- MENU
--==============================================================
local BSS_RT = nil

local function createMenu(onUnloaded)
    -- pick the first font enum the client actually has, so one missing glyph set never breaks the menu
    local FONT, FONT_B, FONT_D
    do
        local function pickFont(names, fallback)
            for _, name in ipairs(names) do
                local ok, f = pcall(function() return Enum.Font[name] end)
                if ok and f ~= nil then return f end
            end
            return fallback
        end
        FONT = pickFont({ "BuilderSansMedium", "Roboto", "GothamMedium", "Gotham" }, Enum.Font.Gotham)
        FONT_B = pickFont({ "BuilderSansBold", "GothamBold", "Roboto" }, Enum.Font.GothamBold)
        FONT_D = pickFont({ "BuilderSansExtraBold", "GothamBlack", "GothamBold" }, FONT_B)
    end
    local S_HEAD, S_TITLE, S_CAP = 18, 15, 12
    local center, right = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right

    local W, H = 960, 640
    local SIDEBAR, ACTIVE_W, TOPBAR = 236, 222, 72
    local MAIN_W = W - SIDEBAR - ACTIVE_W
    local PAD = 14
    local ROW_H, ROW_GAP = 52, 8
    local PANEL_W = 316

    local DENSITY = {
        Compact  = { w = 148, h = 58, gap = 10, minW = 136, titleY = 7,  subY = 30 },
        Normal   = { w = 150, h = 72, gap = 8,  minW = 140, titleY = 11, subY = 38 },
        Spacious = { w = 232, h = 88, gap = 12, minW = 212, titleY = 13, subY = 46 },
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

    local function anim(key, target, dur, easeName, setter, delay, onDone, fresh)
        local c = channels[key]
        if not c then
            -- a fresh channel starts idle at 0, so the first show/hover/toggle animates in
            c = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0 }
            channels[key] = c
        end
        if setter then c.set = setter end
        -- always replace the completion callback: an interrupted animation must not fire its old done
        c.done = onDone
        if fresh then c.cur = 0 end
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

    -- gradients keyed by theme names: repaint automatically when the palette animates
    local gradPaints = {}
    local function themeGrad(grad, aKey, bKey)
        grad.Color = ColorSequence.new(theme[aKey] or white, theme[bKey] or white)
        gradPaints[#gradPaints + 1] = { grad = grad, a = aKey, b = bKey }
        return grad
    end

    local function repaintGrads()
        for i = #gradPaints, 1, -1 do
            local g = gradPaints[i]
            if g.grad and g.grad.Parent then
                g.grad.Color = ColorSequence.new(theme[g.a] or white, theme[g.b] or white)
            else
                table.remove(gradPaints, i)
            end
        end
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
        repaintGrads()
    end

    --========================================================
    -- build
    --========================================================
    local tiles, categoryRows, catButtons = {}, {}, {}
    local cats = {
        { id = 1, name = "Farm",     icon = "extra",    section = 1 },
        { id = 2, name = "Fields",   icon = "teleport", section = 1 },
        { id = 3, name = "Hive",     icon = "hud",      section = 1 },
        { id = 4, name = "Player",   icon = "player",   section = 1 },
        { id = 5, name = "Visuals",  icon = "render",   section = 1 },
        { id = 6, name = "Extra",    icon = "movement", section = 1 },
        { id = 7, name = "Style",    icon = "style",    section = 2 },
        { id = 8, name = "Settings", icon = "settings", section = 2 },
    }
    local activeRows, activeMap = {}, {}
    local activeScroll, activeRowW, emptyLabel, countBadge, countGrad, countLabel, countScale
    local scroll, mainScroll, gridLayout
    local gridCols, gridCellH, gridGap = 1, DENSITY.Normal.h, DENSITY.Normal.gap
    local searchBox, searchCount, magStroke, magHandle, searchStroke, searchClear
    local tabPill, tabGrad, content, windowBgStroke
    local tabStroke, tabGlow, sidebarGrad, sideLine, activeLine, topLine, shadow, shadowScale
    local CAT = { icons = {} }
    local TOAST = {}
    local TIP = {}
    local panelFrame, panelScale, panelContent, closeSettingsNow, closeSettings
    local ensurePanel
    local panelBinds = {}
    local CFG = { removing = {}, statusKey = "dim", armed = {}, overwrite = nil }
    local openSettings, openConfigs, closeConfigsNow
    local refresh, applyFilterInstant, contentShow, switchCategory, jumpToTile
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
        -- thin fixed-width scrollbar; fades in on hover / wheel, never reflows the content
        frame.ScrollBarThickness = 4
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
    local FX = {
        MaxDots = 150, MaxTexts = 110, MaxWaves = 4,
        Chars = { "0","1","2","3","4","5","6","7","8","9","A","B","C","D","E","F","X","Z","#","$","%","&","@","*","+","=" },
    }

    function FX.build(parent)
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
        for i = 1, FX.MaxDots do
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
        for i = 1, FX.MaxTexts do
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
        for i = 1, FX.MaxWaves do
            local wv = new("Frame", waves, {
                Name = "fxWave" .. i, Size = UDim2.fromScale(1.3, 1.1),
                Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundColor3 = white, BackgroundTransparency = 0.85,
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

    function FX.hide(f)
        for i = 1, FX.MaxDots do local d = f.dotsPool[i]; d.Visible = false end
        for i = 1, FX.MaxTexts do local t = f.textPool[i]; t.Visible = false end
        for i = 1, FX.MaxWaves do local w = f.wavePool[i]; w.frame.Visible = false end
    end

    function FX.rebuild(f, name)
        f.active = name
        f.t = 0
        f.parts = {}
        FX.hide(f)
        local t = theme
        if name == "None" then return end
        local parts = f.parts
        if name == "Snow" then
            local col = t.pale:Lerp(white, 0.35)
            for i = 1, FX.MaxDots do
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
            for i = 1, FX.MaxDots do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    vy = 0.9 + math.random() * 0.7, w = 1 + math.random() * 0.8,
                    alpha = 0.35 + math.random() * 0.3,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = col
            end
        elseif name == "Sakura" then
            for i = 1, FX.MaxDots do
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
            for i = 1, FX.MaxDots do
                parts[i] = {
                    x = math.random(), y = math.random(),
                    size = 1.5 + math.random() * 2.6,
                    phase = math.random() * 6.283, tw = 0.7 + math.random() * 1.8,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.pale:Lerp(white, math.random())
            end
        elseif name == "Fireflies" then
            for i = 1, FX.MaxDots do
                parts[i] = {
                    ax = math.random(), ay = math.random(),
                    phase = math.random() * 6.283, depth = 0.5 + math.random() * 0.8,
                    size = 3 + math.random() * 3,
                }
                local d = f.dotsPool[i]
                d.BackgroundColor3 = t.warm:Lerp(t.accent, math.random() * 0.3)
            end
        elseif name == "Embers" then
            for i = 1, FX.MaxDots do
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
            for i = 1, FX.MaxTexts do
                parts[i] = {
                    x = ((i - 0.5) / FX.MaxTexts) + (math.random() - 0.5) * 0.008,
                    y = math.random() * 1.2 - 0.1,
                    vy = 0.22 + math.random() * 0.5,
                    char = FX.Chars[math.random(1, #FX.Chars)],
                    nextAt = math.random() * 0.1,
                    mix = math.random() * 0.45,
                }
                local tl = f.textPool[i]
                tl.TextColor3 = t.accent:Lerp(t.secondary, parts[i].mix)
            end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            for i = 1, FX.MaxWaves do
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

    function FX.colors(f)
        local t = theme
        local name = f.active
        if name == "Snow" then
            local col = t.pale:Lerp(white, 0.35)
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = col end
        elseif name == "Rain" then
            local col = t.pale:Lerp(t.accent, 0.25)
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = col end
        elseif name == "Sakura" then
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = t.accent:Lerp(t.secondary, (i * 0.37) % 1) end
        elseif name == "Stars" then
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = t.pale:Lerp(white, (i * 0.29) % 1) end
        elseif name == "Fireflies" then
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = t.warm:Lerp(t.accent, (i * 0.13) % 0.3) end
        elseif name == "Embers" then
            for i = 1, FX.MaxDots do f.dotsPool[i].BackgroundColor3 = t.warm:Lerp(t.accent, (i * 0.19) % 0.45) end
        elseif name == "Matrix" then
            for i = 1, FX.MaxTexts do f.textPool[i].TextColor3 = t.accent:Lerp(t.secondary, (i * 0.11) % 0.45) end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            for i = 1, FX.MaxWaves do
                local wv = f.wavePool[i]
                local pair = (i % 2 == 0)
                wv.grad.Color = ColorSequence.new(
                    (pair and t.secondary or t.accent):Lerp(t.base, isAurora and 0.2 or 0.4),
                    (pair and t.accent or t.primary or t.accent):Lerp(t.base, isAurora and 0.35 or 0.55)
                )
            end
        end
    end

    function FX.step(dt)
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
                FX.rebuild(f, requested)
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
            local count = math.clamp(math.floor(120 * intensity + 0.5), 10, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Rain" then
            local count = math.clamp(math.floor(140 * intensity + 0.5), 10, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Sakura" then
            local count = math.clamp(math.floor(72 * intensity + 0.5), 8, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Stars" then
            local count = math.clamp(math.floor(130 * intensity + 0.5), 10, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Fireflies" then
            local count = math.clamp(math.floor(42 * intensity + 0.5), 5, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Embers" then
            local count = math.clamp(math.floor(84 * intensity + 0.5), 8, FX.MaxDots)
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
            for i = count + 1, FX.MaxDots do f.dotsPool[i].Visible = false end
        elseif name == "Matrix" then
            local count = math.clamp(math.floor(56 * intensity + 0.5), 4, FX.MaxTexts)
            for i = 1, count do
                local p, tl = parts[i], f.textPool[i]
                if p and tl then
                    p.y = p.y + p.vy * dt * speed
                    p.nextAt = p.nextAt - dt * speed
                    if p.y > 1.06 then p.y = -0.06; p.x = ((i - 0.5) / FX.MaxTexts) + (math.random() - 0.5) * 0.008 end
                    if p.nextAt <= 0 then
                        p.nextAt = 0.06 + math.random() * 0.14
                        p.char = FX.Chars[math.random(1, #FX.Chars)]
                        tl.Text = p.char
                    end
                    tl.TextSize = math.max(8, math.floor(14 * sizeMul + 0.5))
                    tl.Size = UDim2.fromOffset(18 * sizeMul, 22 * sizeMul)
                    tl.Position = UDim2.fromScale(p.x, p.y)
                    tl.TextTransparency = -0.02 + math.clamp(p.y, 0, 1) * 0.45
                    tl.Visible = true
                end
            end
            for i = count + 1, FX.MaxTexts do f.textPool[i].Visible = false end
        elseif name == "Nebula" or name == "Aurora" then
            local isAurora = name == "Aurora"
            local count = math.clamp(math.floor((isAurora and 3 or 4) * intensity + 0.5), 1, FX.MaxWaves)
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
            for i = 1, FX.MaxWaves do
                if i > wantedWaves then f.wavePool[i].frame.Visible = false end
            end
        end
    end

    --========================================================
    -- window shell + background effect
    --========================================================
    local BG = { state = nil }
    function BG.build()
        bgFx = new("Frame", windowBg, {
            Name = "BackgroundFx", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
        })
        bgFx.ZIndex = 1

        -- always-on ambient depth: soft vertical tint + drifting accent light blobs
        local ambient = new("Frame", bgFx, {
            Name = "AmbientLayer", Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, BorderSizePixel = 0,
        })
        ambient.ZIndex = 0
        local ambientGrad = new("Frame", ambient, {
            Name = "AmbientGradient", Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = white, BackgroundTransparency = 0, BorderSizePixel = 0,
            ZIndex = 0,
        })
        local ambientG = new("UIGradient", ambientGrad, {
            Rotation = 90,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, theme.base:Lerp(theme.accent, 0.13)),
                ColorSequenceKeypoint.new(0.42, theme.base:Lerp(theme.panel, 0.35)),
                ColorSequenceKeypoint.new(1, theme.base:Lerp(black, 0.22)),
            }),
        })

        local function makeBlob(x, y, tintKey, sizeScale)
            local root = new("Frame", ambient, {
                Name = "AmbientBlob", AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0),
                BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1,
            })
            local sc = new("UIScale", root, { Scale = 1 })
            local layers = {}
            local specs = { { 1.0, 0.055 }, { 0.72, 0.075 }, { 0.46, 0.09 } }
            for i, spec in ipairs(specs) do
                local d = 520 * sizeScale * spec[1]
                local c = new("Frame", root, {
                    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                    Size = UDim2.fromOffset(d, d), BackgroundColor3 = theme[tintKey],
                    BackgroundTransparency = 1 - spec[2], BorderSizePixel = 0, ZIndex = 1,
                })
                round(c, d / 2)
                layers[i] = { frame = c, alpha = spec[2] }
            end
            return { frame = root, scale = sc, layers = layers, x = x, y = y, tintKey = tintKey,
                phase = math.random() * 6.283, speed = 0.22 + math.random() * 0.16, drift = 16 + math.random() * 14 }
        end
        local blobs = {
            makeBlob(SIDEBAR + MAIN_W * 0.28, -10, "accent", 1.0),
            makeBlob(W - 96, H + 30, "secondary", 0.92),
            makeBlob(SIDEBAR + MAIN_W * 0.78, H * 0.42, "accent", 0.62),
        }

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
            ambientGrad = ambientGrad, ambientG = ambientG, blobs = blobs,
        }
    end

    function BG.apply()
        if not BG.state then return end
        local fx = BG.state
        local effect = state.bgEffect or "Gradient"
        fx.grad.Visible = effect == "Gradient"
        fx.stars.Visible = effect == "Stars"
        fx.particles.Visible = effect == "Particles"
        local glow = math.clamp(tonumber(state.glow) or 0.6, 0, 1)
        local op = math.clamp(tonumber(state.opacity) or 1, 0.3, 1)
        fx.ambientGrad.BackgroundTransparency = 1 - math.clamp(0.55 + 0.45 * op, 0, 1)
        fx.ambientG.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, theme.base:Lerp(theme.accent, 0.11 + 0.10 * glow)),
            ColorSequenceKeypoint.new(0.42, theme.base:Lerp(theme.panel, 0.30)),
            ColorSequenceKeypoint.new(1, theme.base:Lerp(black, 0.20 + 0.10 * glow)),
        })
        local blobMul = 0.55 + 0.8 * glow
        for _, blob in ipairs(fx.blobs or {}) do
            local col = theme[blob.tintKey] or theme.accent
            for _, layer in ipairs(blob.layers) do
                layer.frame.BackgroundColor3 = col
                layer.frame.BackgroundTransparency = 1 - layer.alpha * blobMul * op
            end
        end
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

    function BG.step(dt)
        if not BG.state then return end
        if mode ~= "open" then return end
        BG.state.elapsed += dt
        local t = BG.state.elapsed
        if tabGlow then
            tabGlow.BackgroundTransparency = 0.84 + 0.06 * math.sin(t * 2.1)
        end
        for _, blob in ipairs(BG.state.blobs or {}) do
            local wave = math.sin(t * blob.speed + blob.phase)
            blob.scale.Scale = 1 + 0.07 * wave
            blob.frame.Position = UDim2.fromOffset(
                math.round(blob.x + wave * blob.drift),
                math.round(blob.y + math.cos(t * blob.speed * 0.7 + blob.phase) * blob.drift * 0.7))
        end
        if not state.sparks then return end
        local effect = state.bgEffect or "Gradient"
        if effect == "Gradient" then
            BG.state.gradGradient.Rotation = (35 + t * 12) % 360
            BG.state.gradGradient.Color = ColorSequence.new(
                theme.base:Lerp(theme.accent, 0.18),
                theme.base:Lerp(theme.secondary, 0.10)
            )
        elseif effect == "Stars" then
            for _, s in ipairs(BG.state.starList) do
                s.obj.BackgroundTransparency = 0.35 + 0.45 * (0.5 + 0.5 * math.sin(t * s.speed + s.phase))
            end
        elseif effect == "Particles" then
            for _, p in ipairs(BG.state.partList) do
                p.y -= p.speed * dt
                if p.y < -0.05 then p.y = 1.05 end
                local x = p.x + math.sin(t * 0.6 + p.phase) * 0.02
                p.obj.Position = UDim2.fromScale(x, p.y)
            end
        end
    end

    local function updateWindowScale()
        local openE = channels.open and channels.open.cur or 1
        local s = fitScale * (0.95 + 0.05 * clamp01(openE))
        if windowScale then windowScale.Scale = s end
        if shadowScale then shadowScale.Scale = s end
    end

    local function buildWindow()
        local parent = menuParent()
        if not parent then return false end
        local old = parent:FindFirstChild("BeeSwarmHub")
        if old then pcall(function() old:Destroy() end) end

        menuGui = new("ScreenGui", parent, {
            Name = "BeeSwarmHub", ResetOnSpawn = false, IgnoreGuiInset = true,
            DisplayOrder = 150, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        protectGui(menuGui)
        fx = FX.build(menuGui)
        viewport = new("Frame", menuGui, {
            Name = "Viewport", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, ZIndex = 2,
        })

        -- soft outer drop shadow, kept in sync with the window in place()/applyOpen()
        -- white base so the accent gradient renders at its true color
        shadow = rect(viewport, 0, 0, W, H, white, 20)
        shadow.Name = "WindowShadow"
        shadow.ZIndex = 1
        shadow.BackgroundTransparency = 1
        shadow.Visible = false
        shadowScale = new("UIScale", shadow, { Scale = 1 })
        local shadowGrad = new("UIGradient", shadow, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.25),
                NumberSequenceKeypoint.new(0.55, 0.55),
                NumberSequenceKeypoint.new(1, 0.9),
            }),
        })
        themeGrad(shadowGrad, "accent", "secondary")

        window = group(viewport, 0, 0, W, H)
        window.Name = "Window"
        window.ZIndex = 50
        windowScale = new("UIScale", window, { Scale = 1 })
        windowBg = rect(window, 0, 0, W, H, "base", 16)
        windowBg.Name = "Background"
        windowBg.ClipsDescendants = true
        opacityTargets[#opacityTargets + 1] = windowBg
        windowBgStroke = stroke(windowBg, "line", 1, 0.12)
        BG.state = BG.build()
        topLine = rect(windowBg, 30, 0, W - 60, 2, white, 1)
        topLine.Name = "TopGlow"
        topLine.ZIndex = 5
        local topLineGrad = new("UIGradient", topLine, {
            Rotation = 0,
            Color = ColorSequence.new(theme.accent, theme.secondary),
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.45),
                NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(topLineGrad, "accent", "secondary")

        -- sidebar is transparent: windowBg already paints this area, so no seam or double-alpha appears
        local sidebar = rect(window, 0, 0, SIDEBAR, H, nil, nil)
        sidebar.Name = "Sidebar"
        sidebar.ZIndex = 2
        sidebar.ClipsDescendants = true
        -- soft accent wash inside the sidebar, kept clear of the rounded corners
        local sideWash = rect(sidebar, 10, 88, SIDEBAR - 20, H - 158, white, 16)
        sideWash.Name = "SideWash"
        sideWash.ZIndex = 0
        sideWash.BackgroundTransparency = 0
        sidebarGrad = new("UIGradient", sideWash, {
            Rotation = 90,
            Color = ColorSequence.new(theme.accent, theme.secondary),
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.16, 0.915),
                NumberSequenceKeypoint.new(0.55, 0.94), NumberSequenceKeypoint.new(0.86, 0.92),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(sidebarGrad, "accent", "secondary")
        sideLine = rect(sidebar, SIDEBAR - 1, 6, 1, H - 12, "accent")
        sideLine.ZIndex = 2
        local sideLineGrad = new("UIGradient", sideLine, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.12, 0.62),
                NumberSequenceKeypoint.new(0.88, 0.62), NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(sideLineGrad, "accent", "accent")

        local brand = rect(sidebar, 0, 0, SIDEBAR, 88, nil, nil)
        brand.Name = "Brand"
        brand.ZIndex = 3
        local avatarGlow = rect(brand, 12, 12, 64, 64, "accent", 18)
        avatarGlow.BackgroundTransparency = 0.86
        avatarGlow.ZIndex = 1
        local avatarFrame = rect(brand, 16, 16, 56, 56, "raised", 16)
        avatarFrame.ZIndex = 2
        local avatarFallback = label(avatarFrame, string.upper(string.sub(LP.Name, 1, 1)), 0, 0, 56, 56, 22, "pale", true, center)
        avatarFallback.Font = FONT_D
        avatarFallback.ZIndex = 4
        local avatarPhoto = new("ImageLabel", avatarFrame, {
            Name = "Avatar", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Crop, ZIndex = 5,
        })
        round(avatarPhoto, 16)
        local avatarStroke = new("UIStroke", avatarFrame, {
            Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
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
        local brandTitle = label(brand, "BeeSwarm", 84, 18, SIDEBAR - 90, 26, 21, "ink", true)
        brandTitle.Font = FONT_D
        brandTitle.ZIndex = 4
        local brandVer = label(brand, "v" .. VERSION, 85, 46, 82, 16, 11, "dim", false)
        brandVer.ZIndex = 4
        local brandChip = rect(brand, 85 + 54, 46, 50, 17, "accent", 8)
        brandChip.BackgroundTransparency = 0.84
        brandChip.ZIndex = 4
        local brandChipTxt = label(brand, "READY", 0, 0, 50, 17, 10, "accent", true, center)
        brandChipTxt.ZIndex = 5

        -- categories
        local ROW_STEP = 46
        local ROW_HH = 42
        local rowTop = 108
        local function rowY(index)
            if index <= 6 then return rowTop + (index - 1) * ROW_STEP end
            return rowTop + 6 * ROW_STEP + 26 + (index - 7) * ROW_STEP
        end

        local mainLabel = label(sidebar, "MAIN", 22, rowTop - 17, 120, 14, S_CAP - 1, "dim", true)
        mainLabel.ZIndex = 3
        local otherLabel = label(sidebar, "OTHER", 22, rowTop + 6 * ROW_STEP + 7, 120, 14, S_CAP - 1, "dim", true)
        otherLabel.ZIndex = 3

        tabGlow = rect(sidebar, 9, rowY(1) - 3, SIDEBAR - 18, ROW_HH + 6, "accent", 14)
        tabGlow.Name = "TabGlow"
        tabGlow.BackgroundTransparency = 0.86
        tabGlow.ZIndex = 1

        tabPill = rect(sidebar, 12, rowY(1), SIDEBAR - 24, ROW_HH, white, 11)
        tabPill.Name = "TabIndicator"
        tabPill.ZIndex = 2
        tabGrad = new("UIGradient", tabPill, { Rotation = 0 })
        tabStroke = stroke(tabPill, "white", 1, 0.78)
        tabStroke.ZIndex = 3

        for i, cat in ipairs(cats) do
            local row = new("TextButton", sidebar, {
                Position = UDim2.fromOffset(12, rowY(i)), Size = UDim2.fromOffset(SIDEBAR - 24, ROW_HH),
                BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
                Text = "", ZIndex = 4,
            })
            local hover = rect(row, 0, 0, SIDEBAR - 24, ROW_HH, "accent", 10)
            hover.BackgroundTransparency = 1
            hover.ZIndex = 3
            local icon = makeIcon(row, cat.icon, 21)
            icon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            icon.holder.Position = UDim2.fromOffset(22, ROW_HH / 2)
            icon.holder.ZIndex = 5
            icon.img.ZIndex = 5
            icon.fallback.ZIndex = 5
            icon.setColor(theme.dim)
            local title = label(row, cat.name, 46, 0, SIDEBAR - 24 - 52, ROW_HH, S_TITLE - 1, "ink", false)
            title.ZIndex = 5
            local function activeValue()
                local c = channels["catActive" .. i]
                return c and c.cur or ((i == activeCat) and 1 or 0)
            end
            local function applyRow(v)
                local hv = channels["catHover" .. i] and channels["catHover" .. i].cur or 0
                title.TextColor3 = theme.ink:Lerp(theme.ink, hv):Lerp(theme.onAccent, v)
                icon.setColor(theme.dim:Lerp(theme.ink, hv):Lerp(theme.onAccent, v))
                title.Font = (v > 0.45) and FONT_B or FONT
                hover.Visible = v < 0.5
            end
            local function bindRow()
                applyRow(activeValue())
            end
            local function hoverRow(v)
                hover.BackgroundTransparency = 1 - 0.09 * v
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

        local footLine = rect(sidebar, 16, H - 70, SIDEBAR - 32, 1, "line")
        footLine.BackgroundTransparency = 0.45
        footLine.ZIndex = 3
        local footHint = label(sidebar, "R-Ctrl · menu    K · hide", 20, H - 64, SIDEBAR - 32, 16, S_CAP - 1, "dim", false)
        footHint.ZIndex = 3
        local exitRow = new("TextButton", sidebar, {
            Position = UDim2.fromOffset(12, H - 44), Size = UDim2.fromOffset(SIDEBAR - 24, 34),
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", ZIndex = 4,
        })
        local exitHover = rect(exitRow, 0, 0, SIDEBAR - 24, 34, "accent", 10)
        exitHover.BackgroundTransparency = 1
        exitHover.ZIndex = 3
        -- hand-drawn power glyph (no missing-font tofu)
        local pwrRing = rect(exitRow, 10, 11, 13, 13, nil, 6)
        pwrRing.ZIndex = 5
        local pwrRingStroke = new("UIStroke", pwrRing, {
            Thickness = 1.7, Color = theme.dim, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        local pwrBar = rect(exitRow, 15.5, 8, 2, 7, "dim", 1)
        pwrBar.ZIndex = 6
        local exitText = label(exitRow, "Hide menu", 46, 0, 140, 34, S_TITLE, "ink", false)
        exitText.ZIndex = 5
        local exitSc = new("UIScale", exitRow, { Scale = 1 })
        exitRow.MouseEnter:Connect(function()
            anim("exitHover", 1, 0.12, "outQuart", function(v)
                exitHover.BackgroundTransparency = 1 - 0.09 * v
                exitSc.Scale = 1 + 0.02 * v
                pwrRingStroke.Color = theme.dim:Lerp(theme.ink, clamp01(v))
                pwrBar.BackgroundColor3 = theme.dim:Lerp(theme.ink, clamp01(v))
            end)
        end)
        exitRow.MouseLeave:Connect(function()
            anim("exitHover", 0, 0.14, "outQuart", function(v)
                exitHover.BackgroundTransparency = 1 - 0.09 * v
                exitSc.Scale = 1 + 0.02 * v
                pwrRingStroke.Color = theme.dim:Lerp(theme.ink, clamp01(v))
                pwrBar.BackgroundColor3 = theme.dim:Lerp(theme.ink, clamp01(v))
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
        searchStroke = stroke(searchFrame, "line", 1, 0.25)
        local searchStrokeRef = searchStroke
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
            Position = UDim2.fromOffset(32, 0), Size = UDim2.fromOffset(searchW - 164, 36),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
            PlaceholderText = "Search modules...", PlaceholderColor3 = theme.dim,
            TextColor3 = theme.ink, TextSize = S_TITLE, Font = FONT,
            ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
        })
        searchCount = label(searchFrame, "", searchW - 132, 0, 96, 36, S_CAP, "dim", false, right)
        searchCount.ZIndex = 6
        searchClear = new("TextButton", searchFrame, {
            Position = UDim2.fromOffset(searchW - 28, 7), Size = UDim2.fromOffset(22, 22),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×", TextSize = S_HEAD,
            Font = FONT_B, TextColor3 = theme.dim, AutoButtonColor = false, ZIndex = 7, Visible = false,
        })
        local clearScale = new("UIScale", searchClear, { Scale = 1 })
        local function refreshClear()
            if searchClear then searchClear.Visible = searchBox ~= nil and (searchBox.Text or "") ~= "" end
        end
        searchClear.MouseEnter:Connect(function()
            anim("searchClearHover", 1, 0.12, "outQuart", function(v)
                if searchClear then
                    searchClear.TextColor3 = theme.dim:Lerp(theme.ink, clamp01(v))
                    clearScale.Scale = 1 + 0.1 * clamp01(v)
                end
            end)
        end)
        searchClear.MouseLeave:Connect(function()
            anim("searchClearHover", 0, 0.14, "outQuart", function(v)
                if searchClear then
                    searchClear.TextColor3 = theme.dim:Lerp(theme.ink, clamp01(v))
                    clearScale.Scale = 1 + 0.1 * clamp01(v)
                end
            end)
        end)
        searchClear.Activated:Connect(function()
            if searchBox then searchBox.Text = "" end
        end)
        searchBox.Focused:Connect(function()
            anim("searchFocus", 1, 0.16, "outQuart", function(v)
                v = clamp01(v)
                searchStrokeRef.Color = theme.line:Lerp(theme.accent, v)
                searchStrokeRef.Transparency = 0.25 - 0.15 * v
            end)
        end)
        searchBox.FocusLost:Connect(function()
            anim("searchFocus", 0, 0.2, "outQuart", function(v)
                v = clamp01(v)
                searchStrokeRef.Color = theme.line:Lerp(theme.accent, v)
                searchStrokeRef.Transparency = 0.25 - 0.15 * v
            end)
        end)
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            refreshClear()
            if applyFilterInstant then applyFilterInstant(true) end
            if TIP.hide then TIP.hide() end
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
        local HEAD_H = 66
        local catHead = group(content, 0, 0, MAIN_W, HEAD_H)
        catHead.Name = "CategoryHeader"
        catHead.ZIndex = 3
        catHead.ClipsDescendants = false
        local headWash = rect(catHead, PAD, 8, MAIN_W - PAD * 2, 46, white, 12)
        headWash.ZIndex = 1
        headWash.BackgroundTransparency = 0.93
        local headWashGrad = new("UIGradient", headWash, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.55, 0.82),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(headWashGrad, "accent", "secondary")
        local chipGlow = rect(catHead, PAD + 2, 14, 36, 36, "accent", 12)
        chipGlow.ZIndex = 2
        chipGlow.BackgroundTransparency = 0.82
        local chip = rect(catHead, PAD + 6, 18, 28, 28, white, 9)
        chip.ZIndex = 3
        local chipGrad = new("UIGradient", chip, { Rotation = 35 })
        themeGrad(chipGrad, "accent", "secondary")
        CAT.icons = {}
        for i, cat in ipairs(cats) do
            local ic = makeIcon(chip, cat.icon, 16)
            ic.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            ic.holder.Position = UDim2.fromScale(0.5, 0.5)
            ic.holder.ZIndex = 5
            ic.img.ZIndex = 5
            ic.fallback.ZIndex = 5
            ic.setColor(white)
            ic.holder.Visible = (i == 1)
            CAT.icons[i] = ic
        end
        CAT.title = label(catHead, cats[1].name, PAD + 44, 12, MAIN_W - PAD * 2 - 140, 24, S_HEAD, "ink", true)
        CAT.title.ZIndex = 5
        CAT.sub = label(catHead, "", PAD + 44, 34, MAIN_W - PAD * 2 - 140, 16, S_CAP, "dim")
        CAT.sub.ZIndex = 5
        local metaPill = rect(catHead, MAIN_W - PAD - 8 - 78, 19, 78, 22, "accent", 8)
        metaPill.ZIndex = 3
        metaPill.BackgroundTransparency = 0.86
        CAT.meta = label(metaPill, "0 active", 0, 0, 78, 22, S_CAP - 1, "accent", true, center)
        CAT.meta.ZIndex = 4
        CAT.bar = rect(catHead, PAD + 4, HEAD_H - 8, MAIN_W - PAD * 2 - 8, 2, white, 1)
        CAT.bar.ZIndex = 4
        CAT.barGrad = new("UIGradient", CAT.bar, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.35),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(CAT.barGrad, "accent", "secondary")

        scroll = new("ScrollingFrame", content, {
            Name = "Content", Position = UDim2.fromOffset(PAD, HEAD_H),
            Size = UDim2.fromOffset(MAIN_W - PAD * 2, H - TOPBAR - HEAD_H - PAD),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.None,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 3,
            VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        })
        -- inner padding keeps outer stroke edges off the scroll clip rect
        new("UIPadding", scroll, {
            PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
            PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4),
        })
        gridLayout = new("UIGridLayout", scroll, {
            CellSize = UDim2.fromOffset(DENSITY.Normal.w, DENSITY.Normal.h),
            CellPadding = UDim2.fromOffset(DENSITY.Normal.gap, DENSITY.Normal.gap),
            SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Left,
            VerticalAlignment = Enum.VerticalAlignment.Top,
        })
        CAT.none = label(content, "No matching modules — try another keyword", PAD, HEAD_H + 96, MAIN_W - PAD * 2, 30, S_TITLE, "dim", false, center)
        CAT.none.Name = "NoResults"
        CAT.none.ZIndex = 8
        CAT.none.Visible = false

        -- active panel
        local activeWash = rect(windowBg, W - ACTIVE_W, 0, ACTIVE_W, TOPBAR, white, 0)
        activeWash.ZIndex = 2
        activeWash.BackgroundTransparency = 0.93
        local activeWashGrad = new("UIGradient", activeWash, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.6, 0.85),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(activeWashGrad, "accent", "secondary")
        local activePanel = rect(window, W - ACTIVE_W, 0, ACTIVE_W, H, "base", 16)
        activePanel.Name = "ActivePanel"
        activePanel.BackgroundTransparency = 1
        activePanel.ZIndex = 2
        local activeMark = rect(window, W - ACTIVE_W + PAD, 28, 3, 16, white, 2)
        activeMark.ZIndex = 5
        local activeMarkGrad = new("UIGradient", activeMark, { Rotation = 90 })
        themeGrad(activeMarkGrad, "accent", "secondary")
        local activeTitle = label(window, "Active", W - ACTIVE_W + PAD + 11, 22, 120, 28, S_HEAD, "ink", true)
        activeTitle.ZIndex = 5
        countBadge = rect(window, W - 16 - 36, 25, 36, 22, white, 7)
        countBadge.AnchorPoint = Vector2.new(0.5, 0.5)
        countBadge.Position = UDim2.fromOffset(W - 16 - 18, 36)
        countBadge.ZIndex = 5
        countGrad = new("UIGradient", countBadge, { Rotation = 0 })
        countLabel = label(countBadge, "0", 0, 0, 36, 22, S_CAP, "onAccent", true, center)
        countLabel.ZIndex = 6
        countScale = new("UIScale", countBadge, { Scale = 1 })

        activeScroll = new("ScrollingFrame", window, {
            Name = "ActiveList", Position = UDim2.fromOffset(W - ACTIVE_W + PAD, TOPBAR + PAD),
            Size = UDim2.fromOffset(ACTIVE_W - PAD * 2, H - TOPBAR - PAD * 2),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 5,
        })
        activeRowW = ACTIVE_W - PAD * 2
        emptyLabel = label(window, "Nothing active yet\ntoggle a card to list it here", W - ACTIVE_W + PAD, TOPBAR + 54, ACTIVE_W - PAD * 2, 54, S_CAP, "dim", false, center)
        emptyLabel.TextWrapped = true
        emptyLabel.TextTruncate = Enum.TextTruncate.None
        emptyLabel.ZIndex = 5

        -- toast (floating pill, bottom center of the content pane)
        TOAST.pill = rect(window, SIDEBAR + MAIN_W / 2, H - 12, 120, 26, "raised", 13)
        TOAST.pill.Name = "Toast"
        TOAST.pill.AnchorPoint = Vector2.new(0.5, 1)
        TOAST.pill.ZIndex = 29
        TOAST.pill.BackgroundTransparency = 1
        TOAST.pill.Visible = false
        TOAST.stroke = stroke(TOAST.pill, "accent", 1, 1)
        TOAST.stroke.ZIndex = 30
        TOAST.label = label(TOAST.pill, "", 8, 0, 104, 26, S_CAP, "pale", true, center)
        TOAST.label.ZIndex = 31
        TOAST.label.TextTransparency = 1
        TOAST.label.Visible = false

        -- title tooltip for truncated card names
        TIP.frame = rect(window, 0, 0, 60, 22, "raised", 6)
        TIP.frame.Name = "TitleTip"
        TIP.frame.ZIndex = 70
        TIP.frame.Visible = false
        TIP.stroke = stroke(TIP.frame, "line", 1, 0.3)
        TIP.label = label(TIP.frame, "", 0, 0, 60, 22, S_CAP, "ink", true, center)
        TIP.label.ZIndex = 72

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
        if shadow then
            shadow.Position = UDim2.fromOffset(math.round(x) + 6, math.round(y) + 12)
        end
        updatePanelPos()
        if CFG.frame and CFG.frame.Visible then updateConfigsPos() end
    end

    updatePanelPos = function()
        if not panelFrame then return end
        local size = viewSize()
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local pw = PANEL_W * fitScale
        local ph = (panelFrame:GetAttribute("PanelHeight") or 300) * fitScale
        local sx = W * fitScale
        local px1 = ox - pw + 2
        local side = -1
        if px1 < 8 then
            px1 = ox + sx - 2
            side = 1
            if px1 + pw > size.X - 8 then
                px1 = ox - pw + 2
                side = -1
            end
        end
        px1 = math.clamp(px1, 8, math.max(8, size.X - pw - 8))
        local py1 = math.clamp(oy + 14, 8, math.max(8, size.Y - ph - 8))
        panelFrame:SetAttribute("PanelX", px1)
        panelFrame:SetAttribute("PanelY", py1)
        panelFrame:SetAttribute("PanelSide", side)
        local openE = clamp01(channels.panelOpen and channels.panelOpen.cur or 0)
        if panelScale then panelScale.Scale = fitScale * (0.96 + 0.04 * openE) end
        local slide = (1 - easeFns.outQuart(openE)) * 16 * side
        panelFrame.Position = UDim2.fromOffset(math.round(px1 + slide), math.round(py1))
    end

    updateConfigsPos = function()
        if not CFG.frame then return end
        local size = viewSize()
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local pw = PANEL_W * fitScale
        local ph = (CFG.frame:GetAttribute("PanelHeight") or 474) * fitScale
        local sx = W * fitScale
        local px1 = ox - pw + 2
        local side = -1
        if px1 < 8 then
            px1 = ox + sx - 2
            side = 1
            if px1 + pw > size.X - 8 then
                px1 = ox - pw + 2
                side = -1
            end
        end
        px1 = math.clamp(px1, 8, math.max(8, size.X - pw - 8))
        local py1 = math.clamp(oy + 14, 8, math.max(8, size.Y - ph - 8))
        CFG.frame:SetAttribute("PanelX", px1)
        CFG.frame:SetAttribute("PanelY", py1)
        CFG.frame:SetAttribute("PanelSide", side)
        local openE = clamp01(channels.configsOpen and channels.configsOpen.cur or 0)
        if CFG.scale then CFG.scale.Scale = fitScale * (0.96 + 0.04 * openE) end
        local slide = (1 - easeFns.outQuart(openE)) * 16 * side
        CFG.frame.Position = UDim2.fromOffset(math.round(px1 + slide), math.round(py1))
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
        if CFG.frame and CFG.frame.Visible then updateConfigsPos() end
        if relayoutTiles then relayoutTiles() end
    end

    --========================================================
    -- title tooltip (truncated card names)
    --========================================================
    TIP.show = function(text, anchor)
        if not TIP.frame or not TIP.label or not anchor or not window then return end
        if TIP.target == anchor and TIP.frame.Visible then return end
        local abs = anchor.AbsolutePosition
        local wabs = window.AbsolutePosition
        local s = math.max(0.3, fitScale)
        local tw = TextService:GetTextSize(tostring(text or ""), S_CAP, FONT_B, Vector2.new(2000, 100)).X
        local bw = math.ceil(tw + 18)
        local ax = (abs.X - wabs.X) / s
        local ay = (abs.Y - wabs.Y) / s
        local x = math.clamp(ax, 6, math.max(6, W - bw - 6))
        local y = ay - 28
        if y < 6 then y = ay + anchor.AbsoluteSize.Y / s + 8 end
        TIP.target = anchor
        TIP.frame.Size = UDim2.fromOffset(bw, 22)
        TIP.label.Size = UDim2.fromOffset(bw, 22)
        TIP.label.Text = tostring(text or "")
        TIP.frame.Position = UDim2.fromOffset(math.round(x), math.round(y))
        TIP.frame.Visible = true
        anim("tipShow", 1, 0.14, "outQuart", function(v)
            if not TIP.frame then return end
            local e = clamp01(v)
            TIP.frame.BackgroundTransparency = 1 - 0.96 * e
            TIP.stroke.Transparency = 1 - 0.7 * e
            TIP.label.TextTransparency = 1 - e
            TIP.frame.Position = UDim2.fromOffset(math.round(x), math.round(y + (1 - e) * 4))
        end)
    end

    TIP.hide = function(anchor)
        if anchor ~= nil and TIP.target ~= anchor then return end
        if not TIP.frame then return end
        TIP.target = nil
        if not TIP.frame.Visible then return end
        anim("tipShow", 0, 0.12, "outQuart", function(v)
            if not TIP.frame then return end
            local e = clamp01(v)
            TIP.frame.BackgroundTransparency = 1 - 0.96 * e
            TIP.stroke.Transparency = 1 - 0.7 * e
            TIP.label.TextTransparency = 1 - e
        end, 0, function()
            if TIP.frame and not TIP.target then TIP.frame.Visible = false end
        end)
    end

    local function titleTruncated(lbl)
        if not lbl then return false end
        local w = (lbl.Size and lbl.Size.X and lbl.Size.X.Offset) or 0
        if w <= 0 then w = lbl.AbsoluteSize.X / math.max(0.3, fitScale or 1) end
        if w <= 1 then return false end
        local text = tostring(lbl.Text or "")
        if text == "" then return false end
        local tw = TextService:GetTextSize(text, lbl.TextSize, lbl.Font, Vector2.new(2000, 100)).X
        return tw > w + 0.5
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
            s.hover += (target - s.hover) * math.min(1, dt * 10)
            if math.abs(target - s.hover) < 0.01 then s.hover = target end
            s.frame.ScrollBarImageTransparency = 1 - 0.85 * s.hover
        end
    end

    --========================================================
    -- active functions panel rows
    --========================================================
    local function styleActiveRow(row)
        if row and row.paint then row.paint() end
    end

    local function removeRow(row)
        if row.frame then row.frame:Destroy() end
        if activeMap[row.key] == row then activeMap[row.key] = nil end
    end

    local activeRowSeq = 0
    local function makeActiveRow(def, animateIn)
        local key = def.key
        activeRowSeq += 1
        local rid = activeRowSeq
        local row = { def = def, key = key, p = 0, y = nil, closing = false, dead = false, hover = 0 }
        local frame = rect(activeScroll, 0, 0, activeRowW, 0, nil, nil)
        frame.ClipsDescendants = false
        frame.ZIndex = 5
        local card = new("TextButton", frame, {
            Position = UDim2.fromOffset(2, 0), Size = UDim2.fromOffset(activeRowW - 4, ROW_H),
            BackgroundColor3 = theme.activeCard, BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", ZIndex = 5,
        })
        local rowScale = new("UIScale", card, { Scale = 1 })
        round(card, 10)
        local cardGrad = new("UIGradient", card, { Rotation = 90, Color = ColorSequence.new(theme.cardTop, theme.activeCard) })
        local st = new("UIStroke", card, {
            Thickness = 1, Transparency = 0.3, Color = theme.accent,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        pcall(function() st.LineJoinMode = Enum.LineJoinMode.Round end)
        st.ZIndex = 6
        -- complete state marker (dot + soft halo) instead of the old cut-off left bar
        local dotHalo = rect(card, 10, ROW_H / 2 - 8, 16, 16, "accent", 8)
        dotHalo.BackgroundTransparency = 0.82
        dotHalo.ZIndex = 6
        local dot = rect(dotHalo, 4, 4, 8, 8, "accent", 4)
        dot.ZIndex = 7
        local title = label(card, def.title, 32, 6, activeRowW - 32 - 44, 20, S_TITLE, "ink", true)
        title.ZIndex = 6
        local catName = cats[def.cat] and cats[def.cat].name or "Function"
        local sub = label(card, catName, 32, 27, activeRowW - 32 - 44, 16, S_CAP, "dim")
        sub.ZIndex = 6
        local off = new("TextButton", card, {
            Position = UDim2.fromOffset(activeRowW - 30, 15), Size = UDim2.fromOffset(22, 22),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
            AutoButtonColor = false, ZIndex = 8,
        })
        local offBg = rect(off, 0, 0, 22, 22, "raised", 6)
        offBg.ZIndex = 7
        local offGlyph = label(off, "×", 0, 0, 22, 22, S_TITLE + 2, "dim", true, center)
        offGlyph.ZIndex = 8
        row.frame, row.card, row.cardGrad, row.stroke, row.dotHalo, row.dot = frame, card, cardGrad, st, dotHalo, dot
        row.title, row.sub, row.off, row.offBg, row.offGlyph = title, sub, off, offBg, offGlyph

        row.paint = function()
            local t = theme
            local v = clamp01(row.p or 0)
            local a = 1 - v
            local hv = clamp01(row.hover or 0)
            frame.Visible = v > 0.001
            title.TextColor3 = t.ink
            sub.TextColor3 = t.dim
            title.TextTransparency = a
            sub.TextTransparency = a
            -- white base so the gradient supplies the exact card colors, not a squared tint
            card.BackgroundColor3 = white
            card.BackgroundTransparency = a
            cardGrad.Color = ColorSequence.new(t.cardTop:Lerp(t.activeCard, 0.5 - 0.35 * hv), t.activeCard)
            st.Color = t.accent:Lerp(t.line, 0.32 - 0.27 * hv)
            st.Transparency = a + (1 - a) * (0.2 - 0.16 * hv)
            dotHalo.BackgroundColor3 = t.accent
            dotHalo.BackgroundTransparency = a + (1 - a) * (0.84 - 0.16 * hv)
            dot.BackgroundColor3 = t.accent
            dot.BackgroundTransparency = a
            offBg.BackgroundColor3 = t.raised
            offBg.BackgroundTransparency = a
            off.BackgroundTransparency = 1
            offGlyph.TextColor3 = t.dim
            offGlyph.TextTransparency = a
        end

        local function apply(v)
            v = clamp01(v)
            row.p = v
            local a = 1 - v
            frame.Visible = v > 0.001
            frame.Size = UDim2.fromOffset(activeRowW, math.max(0.5, ROW_H * v))
            rowScale.Scale = math.max(0.01, v)
            card.Position = UDim2.fromOffset(2 - 12 * a, 0)
            row.paint()
            row.dead = row.closing and v <= 0.001
        end
        row.apply = apply
        row.paint()

        card.MouseEnter:Connect(function()
            anim("arowHover_" .. rid, 1, 0.12, "outQuart", function(v)
                row.hover = v
                row.paint()
            end)
        end)
        card.MouseLeave:Connect(function()
            anim("arowHover_" .. rid, 0, 0.14, "outQuart", function(v)
                row.hover = v
                row.paint()
            end)
        end)
        card.Activated:Connect(function()
            if row.dead or row.closing then return end
            if jumpToTile then jumpToTile(def) end
        end)

        off.MouseEnter:Connect(function()
            anim("aoffHover_" .. rid, 1, 0.12, "outQuart", function(v)
                offBg.BackgroundColor3 = theme.raised:Lerp(theme.muted, v)
                offGlyph.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        off.MouseLeave:Connect(function()
            anim("aoffHover_" .. rid, 0, 0.14, "outQuart", function(v)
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
        anim("arow_" .. key, 1, 0.28, "outQuart", apply)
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
        local cursor = 3
        for _, row in ipairs(activeRows) do
            local targetY = cursor
            if row.y == nil then row.y = targetY end
            row.y += (targetY - row.y) * alpha
            if math.abs(targetY - row.y) < 0.05 then row.y = targetY end
            row.frame.Position = UDim2.fromOffset(0, math.floor(row.y + 0.5))
            cursor += (ROW_H + ROW_GAP) * row.p
        end
        local total = cursor + 3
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
    TOAST.timer = 0
    function TOAST.apply(v)
        v = clamp01(v)
        if TOAST.pill then
            TOAST.pill.Position = UDim2.fromOffset(SIDEBAR + MAIN_W / 2, H - 12 + (1 - v) * 10)
            TOAST.pill.BackgroundTransparency = 1 - 0.07 * v
            TOAST.pill.Visible = v > 0.001
        end
        if TOAST.stroke then TOAST.stroke.Transparency = 1 - 0.55 * v end
        if TOAST.label then
            TOAST.label.TextTransparency = 1 - v
            TOAST.label.Visible = v > 0.001
        end
    end
    local function showToast(msg)
        if not TOAST.pill or not TOAST.label then return end
        local text = tostring(msg or "")
        local tw = TextService:GetTextSize(text, S_CAP, FONT_B, Vector2.new(MAIN_W - 48, 40)).X
        local w = math.clamp(math.ceil(tw) + 30, 90, MAIN_W - 40)
        TOAST.pill.Size = UDim2.fromOffset(w, 26)
        TOAST.label.Text = text
        TOAST.label.Size = UDim2.fromOffset(w - 16, 26)
        TOAST.label.TextTruncate = Enum.TextTruncate.AtEnd
        TOAST.timer = 1.7
        anim("toastIn", 1, 0.16, "outQuart", TOAST.apply)
    end

    --========================================================
    -- settings panel (floating, animated) + controls
    --========================================================
    local pbtnSeq = 0
    local function panelButton(parent, text, x, y, w, h, filled, click)
        local btn = new("TextButton", parent, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = white,
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 66,
        })
        round(btn, 8)
        local btnGrad = nil
        if filled then
            -- white base + gradient gives the true accent-to-secondary fill
            btnGrad = themeGrad(new("UIGradient", btn, { Rotation = 0 }), "accent", "secondary")
        else
            paint(btn, "BackgroundColor3", "raised")
            stroke(btn, "line", 1, 0.3)
        end
        local btnStroke = btn:FindFirstChildOfClass("UIStroke")
        local txt = label(btn, text, 0, 0, w, h, S_CAP + 1, filled and "onAccent" or "ink", true, center)
        txt.ZIndex = 67
        local sc = new("UIScale", btn, { Scale = 1 })
        pbtnSeq += 1
        local key = "pbtn_" .. pbtnSeq
        local function hoverFill(v)
            if filled then
                if btnGrad then
                    btnGrad.Color = ColorSequence.new(theme.accent:Lerp(white, 0.16 * v), theme.secondary:Lerp(white, 0.16 * v))
                end
            else
                btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * v)
                if btnStroke then btnStroke.Color = theme.line:Lerp(theme.accent, v) end
            end
        end
        btn.MouseEnter:Connect(function()
            anim(key .. "h", 1, 0.12, "outQuart", hoverFill)
        end)
        btn.MouseLeave:Connect(function()
            anim(key .. "h", 0, 0.14, "outQuart", function(v)
                hoverFill(v)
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
        panelFrame.ZIndex = 46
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

    -- reusable dropdown picker: click a row in settings, get the full option list
    local function openPicker(title, options, current, onPick)
        if not panelFrame then return end
        local old = panelFrame:FindFirstChild("PickerOverlay")
        if old then old:Destroy() end
        local H = tonumber(panelFrame:GetAttribute("PanelHeight")) or 320
        local overlay = new("Frame", panelFrame, {
            Name = "PickerOverlay",
            Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(PANEL_W, H),
            BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 80,
        })
        local dim = new("TextButton", overlay, {
            Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(PANEL_W, H),
            BackgroundColor3 = theme.base, BackgroundTransparency = 0.45,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 80,
        })
        local function close()
            if overlay and overlay.Parent then overlay:Destroy() end
        end
        dim.Activated:Connect(close)

        local list = type(options) == "table" and options or {}
        local sheetW = PANEL_W - 28
        local rows = math.max(1, #list)
        local listH = math.min(math.max(80, H - 108), rows * 34)
        local sheetH = listH + 54
        local sheet = new("Frame", overlay, {
            Position = UDim2.fromOffset(14, math.max(6, math.floor((H - sheetH) / 2))),
            Size = UDim2.fromOffset(sheetW, sheetH),
            BackgroundColor3 = theme.field, BorderSizePixel = 0, ZIndex = 82,
        })
        round(sheet, 12)
        local sheetStroke = stroke(sheet, "line", 1, 0.22)
        sheetStroke.ZIndex = 82
        local head = label(sheet, tostring(title or "Select"), 14, 8, sheetW - 52, 28, S_TITLE, "ink", true)
        head.ZIndex = 83
        local xBtn = new("TextButton", sheet, {
            Position = UDim2.fromOffset(sheetW - 36, 9), Size = UDim2.fromOffset(26, 26),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×",
            TextSize = S_TITLE + 4, Font = FONT_B, TextColor3 = theme.dim,
            AutoButtonColor = false, ZIndex = 84,
        })
        xBtn.Activated:Connect(close)

        local scroller = new("ScrollingFrame", sheet, {
            Position = UDim2.fromOffset(6, 42), Size = UDim2.fromOffset(sheetW - 12, listH),
            BackgroundTransparency = 1, BorderSizePixel = 0,
            CanvasSize = UDim2.fromOffset(0, rows * 34),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 83,
            ScrollBarThickness = 4, ScrollBarImageColor3 = theme.accent,
        })
        addScroll(scroller, "picker")

        for idx, opt in ipairs(list) do
            local selected = tostring(opt) == tostring(current)
            local btn = new("TextButton", scroller, {
                Position = UDim2.fromOffset(0, (idx - 1) * 34), Size = UDim2.fromOffset(sheetW - 18, 30),
                BackgroundColor3 = selected and theme.muted or theme.raised,
                BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 84,
            })
            round(btn, 8)
            local st = stroke(btn, selected and "accent" or "line", selected and 1.5 or 1, selected and 0 or 0.45)
            st.ZIndex = 84
            local txt = label(btn, tostring(opt), 12, 0, sheetW - 60, 30, S_CAP + 1, selected and "ink" or "pale", selected)
            txt.ZIndex = 85
            if selected then
                local dot = label(btn, "●", sheetW - 44, 0, 20, 30, S_CAP, "accent", true, right)
                dot.ZIndex = 85
            end
            btn.MouseEnter:Connect(function()
                if not selected then btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55) end
            end)
            btn.MouseLeave:Connect(function()
                btn.BackgroundColor3 = selected and theme.muted or theme.raised
            end)
            btn.Activated:Connect(function()
                close()
                if onPick then pcall(onPick, opt) end
            end)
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
        local HEADER_H = 50
        local panelH = HEADER_H + bodyH + 16

        for _, child in ipairs(panelFrame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        panelFrame:SetAttribute("PanelHeight", panelH)
        panelFrame.Size = UDim2.fromOffset(PANEL_W, panelH)

        -- unified card: single rounded shell so header and body never show a corner seam
        local card = rect(panelFrame, 0, 0, PANEL_W, panelH, "body", 14)
        card.Name = "PanelCard"
        card.ZIndex = 60
        local cardStroke = stroke(card, "line", 1, 0.22)
        cardStroke.ZIndex = 61
        local topLine = rect(panelFrame, 18, 0, PANEL_W - 36, 2, white, 1)
        topLine.ZIndex = 62
        local topLineGrad = new("UIGradient", topLine, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.15),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(topLineGrad, "accent", "secondary")
        local headWash = rect(panelFrame, 1, 1, PANEL_W - 2, 76, white, 13)
        headWash.ZIndex = 61
        headWash.BackgroundTransparency = 0.9
        local headWashGrad = new("UIGradient", headWash, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.6, 0.82),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(headWashGrad, "accent", "secondary")
        local chipGlow = rect(panelFrame, 10, 7, 36, 36, "accent", 12)
        chipGlow.ZIndex = 62
        chipGlow.BackgroundTransparency = 0.82
        local chip = rect(panelFrame, 14, 11, 28, 28, white, 9)
        chip.ZIndex = 63
        local chipGrad = new("UIGradient", chip, { Rotation = 35 })
        themeGrad(chipGrad, "accent", "secondary")
        local headIcon = makeIcon(chip, "settings", 16)
        headIcon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
        headIcon.holder.Position = UDim2.fromScale(0.5, 0.5)
        headIcon.holder.ZIndex = 65
        headIcon.img.ZIndex = 65
        headIcon.fallback.ZIndex = 65
        headIcon.setColor(white)
        local headTitle = label(panelFrame, def.title, 52, 11, PANEL_W - 52 - 46, 28, S_HEAD - 1, "ink", true)
        headTitle.ZIndex = 65
        local headCloseBg = rect(panelFrame, PANEL_W - 38, 13, 24, 24, "raised", 8)
        headCloseBg.ZIndex = 63
        headCloseBg.BackgroundTransparency = 1
        local headClose = new("TextButton", panelFrame, {
            Position = UDim2.fromOffset(PANEL_W - 38, 13), Size = UDim2.fromOffset(24, 24),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×", TextSize = S_TITLE + 2,
            Font = FONT_B, TextColor3 = theme.dim, AutoButtonColor = false, ZIndex = 65,
        })
        headClose.Activated:Connect(function() closeSettings() end)
        local headCloseSc = new("UIScale", headClose, { Scale = 1 })
        headClose.MouseEnter:Connect(function()
            anim("pHeadClose", 1, 0.12, "outQuart", function(v)
                headCloseSc.Scale = 1 + 0.1 * v
                headCloseBg.BackgroundTransparency = 1 - 0.9 * v
                headClose.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        headClose.MouseLeave:Connect(function()
            anim("pHeadClose", 0, 0.14, "outQuart", function(v)
                headCloseSc.Scale = 1 + 0.1 * v
                headCloseBg.BackgroundTransparency = 1 - 0.9 * v
                headClose.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        local headLine = rect(panelFrame, 14, HEADER_H - 3, PANEL_W - 28, 1, white)
        headLine.ZIndex = 63
        headLine.BackgroundTransparency = 0.45
        local headLineGrad = new("UIGradient", headLine, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.45),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(headLineGrad, "accent", "secondary")

        local panelScroll = new("ScrollingFrame", panelFrame, {
            Position = UDim2.fromOffset(12, HEADER_H + 2), Size = UDim2.fromOffset(PANEL_W - 24, panelH - HEADER_H - 14),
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
                local fill = rect(rail, 0, 0, 0, 4, white, 2)
                fill.ZIndex = 66
                local fillGrad = themeGrad(new("UIGradient", fill, { Rotation = 0 }), "accent", "secondary")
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
            elseif c.type == "select" then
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
                    local v = tostring(state[c.key] or "Pick")
                    if #v > 14 then v = string.sub(v, 1, 13) .. "…" end
                    dropText.Text = v
                end
                addBind(apply)
                drop.Activated:Connect(function()
                    openPicker(c.label or c.key, opts, state[c.key], function(choice)
                        state[c.key] = choice
                        if c.key == "farmField" then
                            state.autoField = string.lower(tostring(choice or "")) == "auto"
                        end
                        markDirty()
                        refresh()
                        showToast(tostring(choice))
                    end)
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
                local boxStroke = stroke(box, "line", 1, 0.25)
                box.Focused:Connect(function()
                    anim(uid .. "focus", 1, 0.14, "outQuart", function(v)
                        boxStroke.Color = theme.line:Lerp(theme.accent, v)
                        boxStroke.Transparency = 0.25 - 0.15 * v
                    end)
                end)
                box.FocusLost:Connect(function()
                    anim(uid .. "focus", 0, 0.18, "outQuart", function(v)
                        boxStroke.Color = theme.line:Lerp(theme.accent, v)
                        boxStroke.Transparency = 0.25 - 0.15 * v
                    end)
                end)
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
    closeConfigsNow = function()
        if CFG.frame then
            local c = channels.configsOpen
            if c then
                c.cur, c.from, c.target = 0, 0, 0
                c.active = false
                c.done = nil
                for i = #activeKeys, 1, -1 do
                    if activeKeys[i] == "configsOpen" then table.remove(activeKeys, i); break end
                end
            end
            CFG.frame.Visible = false
            fadeGroup(CFG.frame, 1)
        end
    end

    local function closeConfigs()
        if not CFG.frame or not CFG.frame.Visible then return end
        anim("configsOpen", 0, 0.16, "inCubic", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(CFG.frame, 1 - e)
            CFG.scale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = CFG.frame:GetAttribute("PanelX") or 0
            local by = CFG.frame:GetAttribute("PanelY") or 0
            local side = CFG.frame:GetAttribute("PanelSide") or -1
            CFG.frame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
            if v <= 0.002 and (channels.configsOpen.target or 0) == 0 then
                CFG.frame.Visible = false
            end
        end)
    end

    local function configsSetStatus(msg, colorKey)
        CFG.statusKey = colorKey or "dim"
        if not CFG.status then return end
        CFG.status.Text = tostring(msg or "")
        CFG.status.TextColor3 = theme[CFG.statusKey] or theme.dim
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
        local name = trimName(CFG.input and CFG.input.Text or "")
        if not validConfigName(name) then
            configsSetStatus("Name: 1-24 chars: letters, digits, _ - space", "warm")
            CFG.overwrite = nil
            return
        end
        if readConfig(name) ~= nil and CFG.overwrite ~= name then
            CFG.overwrite = name
            configsSetStatus("'" .. name .. "' exists — press Create again to overwrite", "warm")
            return
        end
        CFG.overwrite = nil
        local ok = saveConfig(name)
        if ok then
            activeConfigName = name
            state.activeConfig = name
            if CFG.input then CFG.input.Text = "" end
            configsSetStatus("Created: " .. name, "accent")
            showToast("Config created: " .. name)
            CFG.refresh()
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
        if CFG.removing[name] then return end
        if CFG.armed[name] then
            CFG.armed[name] = nil
            CFG.removing[name] = true
            local function finishRemove()
                CFG.removing[name] = nil
                deleteConfig(name)
                if activeConfigName == name then
                    activeConfigName = ""
                    state.activeConfig = ""
                end
                if state.autoLoadName == name then state.autoLoadName = "" end
                configsSetStatus("Removed: " .. name, "warm")
                CFG.refresh()
                markDirty()
                refresh()
            end
            if row and row.Parent and state.motion then
                local w = row.Size.X.Offset
                if not w or w <= 0 then w = PANEL_W - 24 end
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
            CFG.armed[name] = true
            configsSetStatus("Press × again to remove '" .. name .. "'", "warm")
            CFG.refresh()
        end
    end

    CFG.refresh = function()
        if not CFG.list then return end
        if CFG.autoTarget then
            CFG.autoTarget.Text = "Auto target: " .. (state.autoLoadName ~= "" and state.autoLoadName or "none")
        end
        for _, child in ipairs(CFG.list:GetChildren()) do
            if not child:IsA("UIListLayout") then child:Destroy() end
        end
        local names = configsList()
        if #names == 0 then
            local empty = label(CFG.list, "No configs yet", 0, 0, PANEL_W - 24, 160, S_CAP + 1, "dim", false, center)
            empty.LayoutOrder = 1
            CFG.list.CanvasSize = UDim2.fromOffset(0, 160)
            return
        end
        local listW = PANEL_W - 24
        for i, name in ipairs(names) do
            local armed = CFG.armed[name] and true or false
            local isActive = (name == activeConfigName)
            local isAuto = (state.autoLoad and state.autoLoadName == name)
            local row = group(CFG.list, 0, 0, listW, 32)
            row.Name = "ConfigRow_" .. name
            row.BackgroundTransparency = 1
            row.LayoutOrder = i
            row.ZIndex = 64
            local nameLabel = label(row, name, 10, 0, listW - 152, 32, S_CAP + 1, isActive and "accent" or "ink", isActive)
            nameLabel.ZIndex = 65
            nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
            local rowBg = rect(row, 0, 0, listW, 32, "raised", 8)
            rowBg.ZIndex = 1
            rowBg.BackgroundTransparency = isActive and 0.35 or 0.65
            local rowStroke = stroke(rowBg, isActive and "accent" or "line", 1, isActive and 0.55 or 0.75)
            rowStroke.ZIndex = 2
            if isActive then
                local rowBar = rect(rowBg, 0, 7, 2, 18, "accent", 1)
                rowBar.ZIndex = 3
            end
            local loadX = listW - 140
            panelButton(row, "Load", loadX, 3, 46, 26, isActive, function()
                CFG.overwrite = nil
                applyConfigToUI(name)
                CFG.refresh()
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
                CFG.refresh()
                refresh()
            end)
            panelButton(row, armed and "!" or "×", loadX + 100, 3, 26, 26, armed, function()
                removeConfig(name)
            end)
        end
        CFG.list.CanvasSize = UDim2.fromOffset(0, #names * 38)
    end

    openConfigs = function()
        if panelFrame and panelFrame.Visible then closeSettingsNow() end
        if not CFG.frame then
            CFG.frame = group(viewport, 0, 0, PANEL_W, 474)
            CFG.frame.Name = "ConfigsPanel"
            CFG.frame.ZIndex = 45
            CFG.frame.Visible = false
            CFG.scale = new("UIScale", CFG.frame, { Scale = 1 })
            CFG.frame:SetAttribute("PanelHeight", 474)
            anim("configsOpen", 0, 0, nil, function(v)
                local e = easeFns.outQuart(clamp01(v))
                if CFG.frame then
                    fadeGroup(CFG.frame, 1 - e)
                    CFG.scale.Scale = fitScale * (0.96 + 0.04 * e)
                    local bx = CFG.frame:GetAttribute("PanelX") or 0
                    local by = CFG.frame:GetAttribute("PanelY") or 0
                    local side = CFG.frame:GetAttribute("PanelSide") or -1
                    CFG.frame.Position = UDim2.fromOffset(
                        math.round(bx + (1 - e) * 16 * side), math.round(by))
                    if v <= 0.002 and (channels.configsOpen.target or 0) == 0 then
                        CFG.frame.Visible = false
                    end
                end
            end)
        end
        for _, child in ipairs(CFG.frame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local panelH = 474
        CFG.frame.Size = UDim2.fromOffset(PANEL_W, panelH)

        local HEADER_H = 50
        local card = rect(CFG.frame, 0, 0, PANEL_W, panelH, "body", 14)
        card.Name = "PanelCard"
        card.ZIndex = 60
        local cardStroke = stroke(card, "line", 1, 0.22)
        cardStroke.ZIndex = 61
        local topLine = rect(CFG.frame, 18, 0, PANEL_W - 36, 2, white, 1)
        topLine.ZIndex = 62
        local topLineGrad = new("UIGradient", topLine, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.15),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(topLineGrad, "accent", "secondary")
        local headWash = rect(CFG.frame, 1, 1, PANEL_W - 2, 76, white, 13)
        headWash.ZIndex = 61
        headWash.BackgroundTransparency = 0.9
        local headWashGrad = new("UIGradient", headWash, {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.6, 0.82),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(headWashGrad, "accent", "secondary")
        local chipGlow = rect(CFG.frame, 10, 7, 36, 36, "accent", 12)
        chipGlow.ZIndex = 62
        chipGlow.BackgroundTransparency = 0.82
        local chip = rect(CFG.frame, 14, 11, 28, 28, white, 9)
        chip.ZIndex = 63
        local chipGrad = new("UIGradient", chip, { Rotation = 35 })
        themeGrad(chipGrad, "accent", "secondary")
        local headIcon = makeIcon(chip, "configs", 16)
        headIcon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
        headIcon.holder.Position = UDim2.fromScale(0.5, 0.5)
        headIcon.holder.ZIndex = 65
        headIcon.img.ZIndex = 65
        headIcon.fallback.ZIndex = 65
        headIcon.setColor(white)
        local headTitle = label(CFG.frame, "Configs", 52, 11, PANEL_W - 52 - 46, 28, S_HEAD - 1, "ink", true)
        headTitle.ZIndex = 65
        local headCloseBg = rect(CFG.frame, PANEL_W - 38, 13, 24, 24, "raised", 8)
        headCloseBg.ZIndex = 63
        headCloseBg.BackgroundTransparency = 1
        local headClose = new("TextButton", CFG.frame, {
            Position = UDim2.fromOffset(PANEL_W - 38, 13), Size = UDim2.fromOffset(24, 24),
            BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×", TextSize = S_TITLE + 2,
            Font = FONT_B, TextColor3 = theme.dim, AutoButtonColor = false, ZIndex = 65,
        })
        headClose.Activated:Connect(function() closeConfigs() end)
        local headCloseSc = new("UIScale", headClose, { Scale = 1 })
        headClose.MouseEnter:Connect(function()
            anim("cHeadClose", 1, 0.12, "outQuart", function(v)
                headCloseSc.Scale = 1 + 0.1 * v
                headCloseBg.BackgroundTransparency = 1 - 0.9 * v
                headClose.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        headClose.MouseLeave:Connect(function()
            anim("cHeadClose", 0, 0.14, "outQuart", function(v)
                headCloseSc.Scale = 1 + 0.1 * v
                headCloseBg.BackgroundTransparency = 1 - 0.9 * v
                headClose.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        local headLine = rect(CFG.frame, 14, HEADER_H - 3, PANEL_W - 28, 1, white)
        headLine.ZIndex = 63
        headLine.BackgroundTransparency = 0.45
        local headLineGrad = new("UIGradient", headLine, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.45),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        themeGrad(headLineGrad, "accent", "secondary")

        local body = new("Frame", CFG.frame, {
            Position = UDim2.fromOffset(0, HEADER_H), Size = UDim2.fromOffset(PANEL_W, panelH - HEADER_H),
            BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 62,
        })
        local innerW = PANEL_W - 24

        CFG.status = label(body, "", 14, 9, innerW, 16, S_CAP, "dim", false)
        CFG.status.ZIndex = 64

        CFG.input = new("TextBox", body, {
            Position = UDim2.fromOffset(12, 33), Size = UDim2.fromOffset(innerW - 84, 32),
            BackgroundColor3 = theme.field, BorderSizePixel = 0, Text = "",
            PlaceholderText = "New config name", PlaceholderColor3 = theme.dim,
            TextColor3 = theme.ink, TextSize = S_CAP + 1, Font = FONT,
            ClearTextOnFocus = false, ZIndex = 66, TextTruncate = Enum.TextTruncate.AtEnd,
        })
        round(CFG.input, 8)
        local inputStroke = stroke(CFG.input, "line", 1, 0.25)
        CFG.input:GetPropertyChangedSignal("Text"):Connect(function() CFG.overwrite = nil end)
        CFG.input.Focused:Connect(function()
            anim("cfgInputFocus", 1, 0.14, "outQuart", function(v)
                inputStroke.Color = theme.line:Lerp(theme.accent, v)
                inputStroke.Transparency = 0.25 - 0.15 * v
            end)
        end)
        CFG.input.FocusLost:Connect(function()
            anim("cfgInputFocus", 0, 0.18, "outQuart", function(v)
                inputStroke.Color = theme.line:Lerp(theme.accent, v)
                inputStroke.Transparency = 0.25 - 0.15 * v
            end)
        end)
        panelButton(body, "Create", 12 + innerW - 78, 33, 78, 32, true, createConfigFromInput)

        local cap = label(body, "SAVED CONFIGS", 14, 78, innerW, 14, S_CAP, "dim", true)
        cap.ZIndex = 64

        CFG.list = new("ScrollingFrame", body, {
            Position = UDim2.fromOffset(12, 96), Size = UDim2.fromOffset(innerW, 160),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.fromOffset(0, 0),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 64,
        })
        new("UIListLayout", CFG.list, {
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6),
        })
        addScroll(CFG.list, "configs")

        local saveBtn = panelButton(body, "Save current config", 12, 270, innerW, 32, true, saveCurrentConfig)
        saveBtn.ZIndex = 66

        -- auto load toggle row
        local autoRow = new("Frame", body, {
            Position = UDim2.fromOffset(12, 314), Size = UDim2.fromOffset(innerW, 30),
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
            CFG.refresh()
        end)

        CFG.autoTarget = label(body, "Auto target: " .. (state.autoLoadName ~= "" and state.autoLoadName or "none"), 14, 349, innerW, 16, S_CAP, "dim")
        CFG.autoTarget.ZIndex = 64

        local unloadBtn = panelButton(body, "Unload menu", 12, 374, innerW, 32, false, function()
            if unloadMenu then unloadMenu() end
        end)
        unloadBtn.ZIndex = 66

        CFG.refresh()
        configsSetStatus(activeConfigName ~= "" and ("Active: " .. activeConfigName) or "No active config", "dim")
        updateConfigsPos()
        CFG.frame.Visible = true
        anim("configsOpen", 1, 0.24, "outQuart", function(v)
            local e = easeFns.outQuart(clamp01(v))
            fadeGroup(CFG.frame, 1 - e)
            CFG.scale.Scale = fitScale * (0.96 + 0.04 * e)
            local bx = CFG.frame:GetAttribute("PanelX") or 0
            local by = CFG.frame:GetAttribute("PanelY") or 0
            local side = CFG.frame:GetAttribute("PanelSide") or -1
            CFG.frame.Position = UDim2.fromOffset(
                math.round(bx + (1 - e) * 16 * side), math.round(by))
        end)
    end

    --========================================================
    -- feature definitions (Bee Swarm Simulator)
    --========================================================
    local defsList = {}
    local function addDef(t)
        defsList[#defsList + 1] = t
        return t
    end
    local function niceWord(v)
        local s = tostring(v or "")
        if s == "" then return s end
        return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
    end

    local CTRL = {}
    CTRL.farm = {
        { type = "toggle", key = "autoFarm", label = "Enabled" },
        { type = "toggle", key = "autoField", label = "Auto pick field" },
        { type = "select", key = "farmField", label = "Field", opts = OPT.fieldList },
        { type = "slider", key = "unloadAt", label = "Unload at", low = 20, high = 100, step = 5, unit = "%" },
        { type = "slider", key = "unloadMin", label = "Min unload", low = 0, high = 100, step = 5, unit = "%" },
        { type = "slider", key = "unloadDelay", label = "Unload wait", low = 2, high = 15, step = 1, unit = " s" },
        { type = "slider", key = "unloadTimeout", label = "Unload timeout", low = 5, high = 30, step = 1, unit = " s" },
    }
    CTRL.upgrade = {
        { type = "toggle", key = "autoUpgrade", label = "Enabled" },
        { type = "toggle", key = "upgradeTools", label = "Buy collectors" },
        { type = "toggle", key = "upgradeBags", label = "Buy bags" },
        { type = "slider", key = "upgradeReserve", label = "Extra reserve", low = 0, high = 50, step = 5, unit = "%" },
    }
    CTRL.coins = {
        { type = "toggle", key = "farmCoins", label = "Enabled" },
        { type = "toggle", key = "coinsOnlyValuable", label = "Only valuable" },
        { type = "slider", key = "coinsFarmDist", label = "Max distance", low = 100, high = 5000, step = 100, unit = " st" },
    }
    CTRL.espCoins = {
        { type = "toggle", key = "espCoins", label = "Enabled" },
        { type = "toggle", key = "espCoinsOnlyValuable", label = "Only valuable" },
        { type = "slider", key = "espCoinsDist", label = "Max distance", low = 100, high = 3000, step = 50, unit = " st" },
    }
    CTRL.walk = {
        { type = "toggle", key = "walkSpeed", label = "Enabled" },
        { type = "slider", key = "walkSpeedValue", label = "Walkspeed", low = 16, high = 120, step = 2, unit = " st/s" },
    }
    CTRL.jump = {
        { type = "toggle", key = "jumpPower", label = "Enabled" },
        { type = "slider", key = "jumpPowerValue", label = "Jump power", low = 50, high = 150, step = 5 },
    }

    local function runtimeStatus()
        if BSS_RT and BSS_RT.statusLine then return BSS_RT.statusLine() end
        if state.autoFarm then return "Starting" end
        if state.farmCoins then return "Hunting coins" end
        return "Idle"
    end

    -- Farm (1)
    addDef({ cat = 1, title = "Auto Farm", icon = "extra", key = "autoFarm", controls = CTRL.farm,
        keywords = "auto farm pollen collect grind hive unload coins tokens",
        info = "Teleports to the selected field, collects pollen only (never picks up coins), returns to the hive when full, starts converting pollen to honey and repeats. Min unload sets how much of the bag must be converted before heading back to the field.",
        subFn = function()
            local field = tostring(state.farmField or "Auto")
            local autoOn = state.autoField ~= false or string.lower(field) == "auto"
            if autoOn then
                local picked = BSS_RT and BSS_RT.currentFieldLabel and BSS_RT.currentFieldLabel() or nil
                local bees = BSS_RT and BSS_RT.beeCount and BSS_RT.beeCount() or nil
                field = "Auto -> " .. tostring(picked or "best")
                if bees then field = field .. " | " .. tostring(bees) .. " bees" end
            end
            local pct = BSS_RT and BSS_RT.pollenPercent and math.floor((BSS_RT.pollenPercent() or 0) + 0.5) or 0
            local minU = math.floor(tonumber(state.unloadMin) or 50)
            if state.autoFarm then
                return string.format("%s | %d%% | unload min %d%% | %s", field, pct, minU, runtimeStatus())
            end
            return string.format("%s | ready at %d%% | unload min %d%%", field, math.floor(tonumber(state.unloadAt) or 100), minU)
        end })
    addDef({ cat = 1, title = "Auto Upgrade", icon = "extra", key = "autoUpgrade", controls = CTRL.upgrade,
        keywords = "auto upgrade buy next tool collector bag backpack honey shop equip",
        info = "Buys the next honey-only collector (Scooper up to Honey Dipper) and bag (Pouch up to Port-O-Hive) once honey covers the price plus the extra reserve, then equips it. Material-gated endgame gear is left for manual crafting.",
        subFn = function()
            return BSS_RT and BSS_RT.upgradeStatus and BSS_RT.upgradeStatus() or "off"
        end })
    addDef({ cat = 1, title = "Farm Coins", icon = "extra", key = "farmCoins", controls = CTRL.coins,
        keywords = "farm coins tokens collectibles teleport money loot pickups valuable",
        info = "Teleports to coin/token pickups and collects them. Only valuable skips cheap Honey and Treat tokens and keeps tickets, jellies, event drops and other rare loot.",
        subFn = function()
            local mode = state.coinsOnlyValuable and "valuable" or "all"
            local n = BSS_RT and BSS_RT.coinCount and BSS_RT.coinCount(state.coinsOnlyValuable) or 0
            if state.farmCoins then
                return string.format("%s | %d loaded | %s", mode, n, runtimeStatus())
            end
            return string.format("%s | %d loaded | ready", mode, n)
        end })
    addDef({ cat = 1, title = "Farm Status", icon = "hud",
        keywords = "status progress pollen capacity field state coins",
        info = "Live farm status. Starts farming when Auto Farm is enabled.",
        subFn = function() return runtimeStatus() end })

    -- Fields (2)
    for _, name in ipairs(BSS_FIELDS) do
        addDef({ cat = 2, title = name, icon = "teleport",
            keywords = "teleport field " .. string.lower(name),
            subFn = function()
                if BSS_RT and BSS_RT.fieldAvailability then
                    local avail, req, bees = BSS_RT.fieldAvailability(name)
                    if avail == true then return "Available | click to teleport" end
                    if avail == false then
                        if req and bees then return string.format("Locked: %d/%d bees", bees, req) end
                        return "Locked | click to teleport"
                    end
                end
                return "Click to teleport"
            end,
            action = function()
                if not BSS_RT or not BSS_RT.teleportField then return end
                local ok, err = BSS_RT.teleportField(name)
                if ok then
                    state.farmField = name
                    state.autoField = false
                    markDirty()
                else
                    showToast("Teleport failed: " .. tostring(err or "unknown"))
                end
            end })
    end

    -- Hive (3)
    addDef({ cat = 3, title = "Teleport to Hive", icon = "hud", keywords = "teleport hive base home spawn",
        sub = "Click to teleport",
        action = function()
            if not BSS_RT or not BSS_RT.teleportHive then return end
            local ok, err = BSS_RT.teleportHive()
            if not ok then showToast("Teleport failed: " .. tostring(err or "unknown")) end
        end })
    addDef({ cat = 3, title = "Unload Pollen Now", icon = "hud", keywords = "unload convert honey hive pollen",
        sub = "Teleport and convert",
        action = function()
            if not BSS_RT or not BSS_RT.unloadNow then return end
            local ok, err = BSS_RT.unloadNow()
            if not ok then showToast("Unload failed: " .. tostring(err or "unknown")) end
        end })

    -- Player (4)
    addDef({ cat = 4, title = "Anti AFK", icon = "player", key = "antiAfk",
        keywords = "anti afk idle kick disconnect",
        info = "Sends a virtual input whenever Roblox fires the idle kick event." })
    addDef({ cat = 4, title = "Walk Speed", icon = "movement", key = "walkSpeed", controls = CTRL.walk,
        keywords = "speed walkspeed movement player",
        subFn = function()
            return string.format("%d st/s | %s", math.floor(tonumber(state.walkSpeedValue) or 32), state.walkSpeed and "active" or "idle")
        end })
    addDef({ cat = 4, title = "Jump Power", icon = "movement", key = "jumpPower", controls = CTRL.jump,
        keywords = "jump power height movement player",
        subFn = function()
            return string.format("%d power | %s", math.floor(tonumber(state.jumpPowerValue) or 70), state.jumpPower and "active" or "idle")
        end })

    -- Visuals (5)
    addDef({ cat = 5, title = "Coins ESP", icon = "render", key = "espCoins", controls = CTRL.espCoins,
        keywords = "esp coins tokens collectibles highlight labels all types valuable radar",
        info = "Highlights every coin/token pickup around the map (server tokens and your own local tokens) with a name label. Gold is valuable, blue is common.",
        subFn = function()
            local n = BSS_RT and BSS_RT.coinCount and BSS_RT.coinCount(state.espCoinsOnlyValuable) or 0
            return string.format("%s | %s | %d loaded", state.espCoins and "active" or "off", state.espCoinsOnlyValuable and "valuable" or "all", n)
        end })
    addDef({ cat = 5, title = "Fullbright", icon = "render", key = "fullbright",
        keywords = "fullbright lighting brightness night visual",
        info = "Brightens the world by overriding Lighting ambient values." })
    addDef({ cat = 5, title = "No Mobs", icon = "render", key = "hideMobs",
        keywords = "no mobs hide mobs monsters enemies invisible disable damage godmode visual ghost",
        info = "Hides every mob locally, keeps the character physically out of mob reach: tracks workspace.Monsters, teleports you to the safest point around the field whenever a mob gets within 40 studs, skips flowers near mobs, teleports over mobs while farming, jumps away and keeps a local ForceField/health lock as extra layers.",
        subFn = function()
            return state.hideMobs and "hidden | damage blocked" or "off"
        end })
    addDef({ cat = 5, title = "No Fog", icon = "render", key = "noFog",
        keywords = "fog clear distance visual",
        info = "Pushes Lighting fog distance out of view." })
    addDef({ cat = 5, title = "Camera FOV", icon = "render", cycle = "camFov", opts = OPT.camFovList,
        keywords = "camera fov zoom field of view visual" })

    -- Extra (6)
    addDef({ cat = 6, title = "Rejoin Server", icon = "movement", keywords = "rejoin reconnect server teleport",
        sub = "Reconnect to this server",
        action = function()
            local ts = game:GetService("TeleportService")
            local ok, err = pcall(function() ts:Teleport(game.PlaceId, LP) end)
            if not ok then showToast("Rejoin failed: " .. tostring(err)) end
        end })
    addDef({ cat = 6, title = "Copy Position", icon = "movement", keywords = "copy position coordinates clipboard location",
        sub = "Copy XYZ to clipboard",
        action = function()
            local char = LP.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hrp then showToast("No character") return end
            local pos = hrp.Position
            local text = string.format("%.1f, %.1f, %.1f", pos.X, pos.Y, pos.Z)
            local ok = type(setclipboardFn) == "function" and pcall(setclipboardFn, text)
            if ok then showToast("Copied: " .. text) else showToast(text) end
        end })

    -- Style (7): themes
    for i, p in ipairs(palettes) do
        addDef({ cat = 7, title = p.name, icon = "style", keywords = "theme palette color " .. string.lower(p.name),
            paletteColors = p.colors, paletteIndex = i,
            selectionFn = function() return state.palette == i end,
            action = function() state.palette = i; markDirty() end,
            subFn = function() return state.palette == i and "Active palette" or ("#" .. string.upper(p.hex[2])) end })
    end
    addDef({ cat = 7, title = "Custom Accent", icon = "style", key = "customAccent", keywords = "custom accent color picker style" })
    addDef({ cat = 7, title = "Accent Color", icon = "style", keywords = "accent hex color style",
        subFn = function() return "#" .. string.upper(tostring(state.accentHex or "FF9CBD")) end,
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

    -- Settings (8)
    addDef({ cat = 8, title = "Window Opacity", icon = "settings", keywords = "opacity transparency settings",
        subFn = function() return tostring(math.floor((tonumber(state.opacity) or 1) * 100 + 0.5)) .. "% opacity" end,
        controls = { { type = "slider", key = "opacity", label = "Opacity", low = 0.5, high = 1, step = 0.05, unit = "" } } })
    addDef({ cat = 8, title = "BG Brightness", icon = "settings", keywords = "brightness background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgBrightness) or 1) * 100 + 0.5)) .. "% brightness" end,
        controls = { { type = "slider", key = "bgBrightness", label = "Brightness", low = 0.6, high = 1.4, step = 0.05 } } })
    addDef({ cat = 8, title = "BG Saturation", icon = "settings", keywords = "saturation background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgSaturation) or 1) * 100 + 0.5)) .. "% saturation" end,
        controls = { { type = "slider", key = "bgSaturation", label = "Saturation", low = 0, high = 1.6, step = 0.05 } } })
    addDef({ cat = 8, title = "Corner Radius", icon = "settings", keywords = "radius round corners settings",
        subFn = function() return tostring(math.floor(tonumber(state.radius) or 12)) .. " px radius" end,
        controls = { { type = "slider", key = "radius", label = "Corner radius", low = 4, high = 24, step = 2, unit = " px" } } })
    addDef({ cat = 8, title = "Glow Strength", icon = "settings", keywords = "glow settings",
        subFn = function() return tostring(math.floor((tonumber(state.glow) or 0.6) * 100 + 0.5)) .. "% glow" end,
        controls = { { type = "slider", key = "glow", label = "Glow", low = 0, high = 1, step = 0.05 } } })
    addDef({ cat = 8, title = "Background FX", icon = "settings", cycle = "bgEffect", opts = OPT.bgEffectList, keywords = "background effect stars particles gradient settings" })
    addDef({ cat = 8, title = "Screen Effects", icon = "settings", cycle = "screenFx", opts = OPT.screenFxList,
        keywords = "screen effects overlay snow rain sakura petals stars fireflies embers matrix nebula aurora settings",
        subFn = function()
            local fx = state.screenFx or "None"
            if fx == "None" then return "Off" end
            return fx .. " | " .. tostring(math.floor((tonumber(state.screenFxIntensity) or 1) * 100 + 0.5)) .. "%"
        end,
        controls = {
            { type = "slider", key = "screenFxIntensity", label = "Intensity", low = 0.2, high = 2, step = 0.1 },
            { type = "slider", key = "screenFxSpeed", label = "Speed", low = 0.25, high = 3, step = 0.05 },
            { type = "slider", key = "screenFxWind", label = "Wind", low = -1, high = 1, step = 0.05 },
            { type = "slider", key = "screenFxSize", label = "Size", low = 0.5, high = 2, step = 0.05 },
        } })
    addDef({ cat = 8, title = "Card Density", icon = "settings", cycle = "density", opts = OPT.densityList, keywords = "density cards compact settings" })
    addDef({ cat = 8, title = "Interface Motion", icon = "settings", key = "motion", keywords = "motion animation settings" })
    addDef({ cat = 8, title = "Banner Sparks", icon = "settings", key = "sparks", keywords = "sparks settings" })
    addDef({ cat = 8, title = "Window Scale", icon = "settings", keywords = "window scale zoom settings",
        subFn = function() return tostring(math.floor(tonumber(state.zoom) or 85)) .. "% scale" end,
        controls = { { type = "slider", key = "zoom", label = "Window scale", low = 75, high = 125, step = 5, unit = "%" } } })
    addDef({ cat = 8, title = "Shortcuts", icon = "settings", keywords = "shortcuts keys settings",
        info = "Right Ctrl - show or hide this menu.\nK - hide or restore the menu.\nRight-click any tile or press its gear to open settings." })
    addDef({ cat = 8, title = "Configs", icon = "configs", keywords = "configs create load save remove auto load unload",
        info = "Create, save, load, remove configs and manage auto load / unload.",
        action = function() openConfigs() end })
    addDef({ cat = 8, title = "Reset Settings", icon = "settings", keywords = "reset settings defaults",
        info = "Restores every BeeSwarm Hub setting and theme to its default value.",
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
        local v = clamp01(entry.v or 0)
        local hv = clamp01(entry.hoverV or 0)
        local glow = tonumber(state.glow) or 0.6
        local flash = clamp01(entry.flash or 0)
        local subBase, subCol
        if entry.palette then
            local a = def.paletteColors.accent
            entry.grad.Color = ColorSequence.new(a, def.paletteColors.secondary)
            entry.title.TextColor3 = white
            entry.sub.TextColor3 = white
            subBase, subCol = 0.12, white
            if entry.line2 then
                entry.line2.TextColor3 = white
                entry.line2.TextTransparency = 0.12
            end
            entry.st.Color = a:Lerp(white, 0.35 * v + 0.45 * flash)
            entry.st.Transparency = math.clamp(lerp(0.3, 0, v) - 0.24 * flash, 0, 1)
            if entry.accentBar then
                if entry.accentGrad then entry.accentGrad.Color = ColorSequence.new(white, white) end
                entry.accentBar.BackgroundColor3 = white
                entry.accentBar.BackgroundTransparency = math.clamp(lerp(0.55, 0.08, v) - 0.3 * hv - 0.2 * flash, 0, 1)
            end
            if entry.badgeGlyph then entry.badgeGlyph.TextColor3 = white end
        else
            local idleA = t.base:Lerp(t.accent, 0.08)
            local idleB = t.base:Lerp(t.accent, 0.14):Lerp(black, 0.12)
            local onA = t.accent:Lerp(t.base, 0.06)
            local onB = t.secondary:Lerp(t.base, 0.14)
            entry.grad.Color = ColorSequence.new(idleA:Lerp(onA, v), idleB:Lerp(onB, v))
            entry.title.TextColor3 = t.ink:Lerp(white, v)
            local subIdle = t.dim:Lerp(t.ink, 0.2)
            entry.sub.TextColor3 = subIdle:Lerp(white, v)
            subBase, subCol = 0, entry.sub.TextColor3
            -- full-perimeter edge, never fades to zero on enabled cards
            local edge = t.accent:Lerp(white, 0.22 + glow * 0.24)
            entry.st.Color = t.line:Lerp(edge, math.max(v, hv * 0.7)):Lerp(white, 0.5 * flash)
            entry.st.Transparency = math.max(0, lerp(0.42 - glow * 0.14, 0.04, v) - hv * 0.2 - 0.28 * flash)
            if entry.strokeW then
                entry.st.Thickness = entry.strokeW * (1 + 0.35 * hv + 0.15 * v + 0.3 * flash)
            end
            if entry.accentBar then
                if entry.accentGrad then entry.accentGrad.Color = ColorSequence.new(t.accent, t.secondary) end
                entry.accentBar.BackgroundColor3 = white
                entry.accentBar.BackgroundTransparency = math.clamp(lerp(0.58, 0, v) - 0.32 * hv - 0.3 * flash, 0, 1)
            end
            if entry.gear then
                entry.gear.setColor(t.dim:Lerp(t.ink, hv):Lerp(white, v))
            end
        end
        if entry.sub2 then
            local f = clamp01(entry.subFade or 0)
            entry.sub.TextColor3 = subCol
            entry.sub2.TextColor3 = subCol
            entry.sub.TextTransparency = subBase + (1 - subBase) * f
            entry.sub2.TextTransparency = 1 - (1 - subBase) * f
        end
        local lift = hv * 2.5
        local inP = clamp01(entry.inP or 1)
        entry.canvas.Position = UDim2.fromOffset(0, -lift + (1 - inP) * 10)
        entry.canvas.GroupTransparency = 1 - inP
        entry.hover.BackgroundTransparency = 1 - 0.06 * hv
        if entry.gearBg then
            entry.gearBg.BackgroundTransparency = 1 - 0.75 * hv
        end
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

    -- short friendly descriptions shown under card titles while a module is idle
    local CARD_DESC = {
        ["Auto Farm"] = "Farm pollen on loop",
        ["Auto Upgrade"] = "Buy next tool and bag",
        ["Farm Coins"] = "Teleport-collect coins",
        ["Farm Status"] = "Live farm progress",
        ["Coins ESP"] = "Highlight every coin",
        ["Teleport to Hive"] = "Go back to your hive",
        ["Unload Pollen Now"] = "Convert pollen at hive",
        ["Anti AFK"] = "Block the idle kick",
        ["Walk Speed"] = "Change movement speed",
        ["Jump Power"] = "Change jump height",
        ["Fullbright"] = "Brighten the world",
        ["No Mobs"] = "Hide mobs and stay out of their reach",
        ["Hide Mobs"] = "Hide mobs and stay out of their reach",
        ["No Fog"] = "Clear distance fog",
        ["Camera FOV"] = "Change camera view",
        ["Rejoin Server"] = "Reconnect to this server",
        ["Copy Position"] = "Copy XYZ to clipboard",
        ["Custom Accent"] = "Use a custom accent",
        ["Accent Color"] = "Pick the accent hex",
        ["Window Opacity"] = "Window transparency",
        ["BG Brightness"] = "Background brightness",
        ["BG Saturation"] = "Background color depth",
        ["Corner Radius"] = "Round window corners",
        ["Glow Strength"] = "Ambient glow level",
        ["Background FX"] = "Menu backdrop effect",
        ["Screen Effects"] = "Full-screen overlay FX",
        ["Card Density"] = "Tile sizing and spacing",
        ["Interface Motion"] = "Toggle UI animations",
        ["Banner Sparks"] = "Ambient title sparks",
        ["Window Scale"] = "Scale the whole menu",
        ["Shortcuts"] = "Keys and controls",
        ["Configs"] = "Save / load presets",
        ["Reset Settings"] = "Restore all defaults",
        ["@farmField"] = "field",
        ["@bgEffect"] = "effect",
        ["@screenFx"] = "overlay",
        ["@density"] = "layout",
        ["@camFov"] = "fov",
    }

    local function subTextFor(def)
        if def.subFn then return def.subFn() end
        local desc = CARD_DESC[def.title] or def.sub
        if def.key and type(state[def.key]) == "boolean" then
            if state[def.key] then return "Enabled" end
            return desc or "Tap to enable"
        end
        if def.cycle then
            local key = def.key or def.cycle
            local raw = state[key]
            local val = raw ~= nil and niceWord(raw) or ""
            local tag = CARD_DESC["@" .. key] or desc or "default"
            if val == "" then return niceWord(tag) end
            return val .. " · " .. tag
        end
        if def.action then return desc or "Click to run" end
        return desc or "Preview"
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
        -- keep title clear of the top-right gear without clipping long names
        local titlePad = (entry.hasSettings and not entry.palette) and 24 or 12
        entry.title.Position = UDim2.fromOffset(10, D.titleY)
        entry.title.Size = UDim2.fromOffset(w - 10 - titlePad, 18)
        entry.sub.Position = UDim2.fromOffset(10, D.subY)
        entry.sub.Size = UDim2.fromOffset(w - 20, 15)
        if entry.sub2 then
            entry.sub2.Position = UDim2.fromOffset(10, D.subY)
            entry.sub2.Size = UDim2.fromOffset(w - 20, 15)
        end
        if entry.accentBar then
            entry.accentBar.Position = UDim2.fromOffset(0, 13)
            entry.accentBar.Size = UDim2.fromOffset(3, math.max(8, h - 26))
        end
        if entry.topSheen then
            entry.topSheen.Position = UDim2.fromOffset(14, 1)
            entry.topSheen.Size = UDim2.fromOffset(math.max(8, w - 28), 1)
        end
        if entry.palette then
            entry.sub.Position = UDim2.fromOffset(10, D.subY - 6)
            entry.sub.Size = UDim2.fromOffset(w - 20, 14)
            if entry.sub2 then
                entry.sub2.Position = UDim2.fromOffset(10, D.subY - 6)
                entry.sub2.Size = UDim2.fromOffset(w - 20, 14)
            end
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
                entry.badge.Position = UDim2.new(1, -7, 0, 7)
            end
        end
    end

    local tileByDef = {}
    local tileSeq = 0
    for _, def in ipairs(defsList) do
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
        canvas.ClipsDescendants = false
        local bg = rect(canvas, 0, 0, D.w, D.h, white, 12)
        bg.ZIndex = 1
        local grad = new("UIGradient", bg, { Rotation = 90, Color = ColorSequence.new(theme.card, theme.cardTop) })
        local st = new("UIStroke", bg, {
            Thickness = 1, Color = theme.line, Transparency = 0.45,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        pcall(function() st.LineJoinMode = Enum.LineJoinMode.Round end)
        st.ZIndex = 3
        local hover = rect(canvas, 0, 0, D.w, D.h, white, 12)
        hover.BackgroundTransparency = 1
        hover.ZIndex = 2
        -- thin accent edge + glass highlight along the top
        local topSheen = rect(canvas, 14, 1, D.w - 28, 1, white, 1)
        topSheen.ZIndex = 3
        topSheen.BackgroundTransparency = 0.86
        local topSheenGrad = new("UIGradient", topSheen, {
            Rotation = 0,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.15),
                NumberSequenceKeypoint.new(1, 1),
            }),
        })
        local accentBar = rect(canvas, 0, 13, 3, D.h - 26, white, 2)
        accentBar.ZIndex = 3
        local accentGrad = new("UIGradient", accentBar, { Rotation = 90 })

        local title = label(canvas, def.title, 10, D.titleY, D.w - 34, 18, S_TITLE - 1, "ink", true)
        title.ZIndex = 4
        -- shrink long titles instead of showing an ellipsis
        title.TextScaled = true
        title.TextTruncate = Enum.TextTruncate.None
        new("UITextSizeConstraint", title, { MaxTextSize = S_TITLE - 1, MinTextSize = 10 })
        local sub = label(canvas, "", 10, D.subY, D.w - 20, 15, S_CAP + 0.5, "dim", false)
        sub.ZIndex = 4
        local sub2 = label(canvas, "", 10, D.subY, D.w - 20, 15, S_CAP + 0.5, "dim", false)
        sub2.ZIndex = 4
        sub2.TextTransparency = 1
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
        if not isPalette then
            local initial = subTextFor(def)
            sub.Text = initial
            sub2.Text = initial
        end
        local entry = {
            def = def, idx = idx, tile = btn, canvas = canvas, bg = bg, grad = grad, st = st, hover = hover,
            accentBar = accentBar, accentGrad = accentGrad, topSheen = topSheen,
            title = title, sub = sub, sub2 = sub2, line2 = line2, badge = nil, badgeGlyph = nil, gear = nil, gearBg = nil,
            palette = isPalette, hasSettings = hasSettings, visible = true, press = false,
            v = 0, hoverV = 0, inP = 0, flash = 0, subFade = 0, subTarget = nil, scale = sc,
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
            local gearBg = rect(badge, 0, 0, 18, 18, "ink", 6)
            gearBg.BackgroundTransparency = 1
            gearBg.ZIndex = 6
            local gear = makeIcon(badge, "settings", 16)
            gear.holder.AnchorPoint = Vector2.new(0.5, 0.5)
            gear.holder.Position = UDim2.fromScale(0.5, 0.5)
            gear.holder.ZIndex = 7
            gear.img.ZIndex = 7
            gear.fallback.ZIndex = 7
            gear.setColor(theme.dim)
            entry.badge, entry.gear, entry.gearBg = badge, gear, gearBg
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
        tileByDef[def] = entry
        configureTileGeometry(entry)
        tileVisual(entry)

        btn.MouseEnter:Connect(function()
            anim("tileHover" .. idx, 1, 0.12, "outQuart", function(v)
                entry.hoverV = v
                tileVisual(entry)
            end)
            if titleTruncated(title) then TIP.show(def.title, title) end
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
            TIP.hide(title)
        end)
        btn.MouseButton1Down:Connect(function()
            entry.press = true
            TIP.hide(title)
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
        for _, def in ipairs(defsList) do
            local k = def.key
            if k and not seen[k] and type(state[k]) == "boolean" then
                seen[k] = true
                if state[k] then list[#list + 1] = def end
            end
        end
        return list
    end

    local function pulseCountBadge()
        if not countScale or not state.motion then return end
        anim("countPulse", 1, 0.32, "outBack", function(v)
            if countScale then countScale.Scale = 1 + 0.12 * (1 - (v or 0)) end
        end, 0, function()
            if countScale then countScale.Scale = 1 end
        end, true)
    end

    rebuildActive = function(first)
        local list = collectActive()
        local prevCount = wantedCount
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
            anim("activeCount", #list, 0.28, "outQuart", setCountDisplay)
            if prevCount ~= wantedCount then pulseCountBadge() end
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
            if tabGlow then tabGlow.Position = UDim2.fromOffset(9, y - 3) end
        else
            anim("tabY", y, 0.22, "outCubic", function(v)
                tabPill.Position = UDim2.fromOffset(12, v)
                if tabGlow then tabGlow.Position = UDim2.fromOffset(9, v - 3) end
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

    local function updateTileCanvas()
        if not scroll then return end
        local visibleCount = 0
        for _, entry in ipairs(tiles) do
            if entry.visible then visibleCount += 1 end
        end
        local rows = visibleCount > 0 and math.ceil(visibleCount / math.max(1, gridCols)) or 0
        local contentH = rows > 0 and (rows * gridCellH + (rows - 1) * gridGap) or 0
        scroll.CanvasSize = UDim2.new(0, 0, 0, contentH + 8)
    end

    CAT.update = function(visibleCount)
        if not CAT.title then return end
        local raw = searchBox and (searchBox.Text or "") or ""
        local q = raw:match("^%s*(.-)%s*$") or ""
        if visibleCount == nil then
            visibleCount = 0
            for _, entry in ipairs(tiles) do
                if entry.visible then visibleCount += 1 end
            end
        end
        local searching = q ~= ""
        local cat = cats[activeCat]
        CAT.title.Text = searching and "Search results" or (cat and cat.name or "Modules")
        if searching then
            CAT.sub.Text = string.format("%d %s for \"%s\"", visibleCount, visibleCount == 1 and "match" or "matches", q)
        else
            CAT.sub.Text = string.format("%d %s · right-click for settings", visibleCount, visibleCount == 1 and "module" or "modules")
        end
        if CAT.meta then CAT.meta.Text = tostring(wantedCount) .. " active" end
        for i, ic in ipairs(CAT.icons or {}) do
            if ic.holder then ic.holder.Visible = (i == activeCat) end
        end
        if CAT.none then CAT.none.Visible = visibleCount == 0 end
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
        updateTileCanvas()
        CAT.update(visibleCount)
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
        TIP.hide()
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

    -- click an Active row: clear search, switch category, scroll the card into view and flash it
    jumpToTile = function(def)
        local entry = tileByDef[def]
        if not entry then return end
        local hadSearch = searchBox ~= nil and (searchBox.Text or "") ~= ""
        if hadSearch then searchBox.Text = "" end
        local function focusTile()
            if not entry.tile or not entry.tile.Parent or not mainScroll then return end
            local contentY = entry.tile.AbsolutePosition.Y - scroll.AbsolutePosition.Y + mainScroll.pos
            local maxY = math.max(0, (scroll.CanvasSize.Y.Offset or 0) - scroll.AbsoluteSize.Y)
            mainScroll.max = maxY
            mainScroll.target = math.clamp(contentY - 16, 0, maxY)
            if entry.visible and state.motion then
                anim("tileFlash" .. entry.idx, 1, 0.6, "outCubic", function(v)
                    entry.flash = 0.5 * (1 - clamp01(v))
                    tileVisual(entry)
                end, 0, function()
                    entry.flash = 0
                    tileVisual(entry)
                end, true)
            end
        end
        if def.cat ~= activeCat then
            switchCategory(def.cat, hadSearch)
            task.delay(hadSearch and 0.05 or 0.34, focusTile)
        elseif hadSearch then
            task.delay(0.04, focusTile)
        else
            focusTile()
        end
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
                anim(key, target, 0.26, "outCubic", function(v) tileApply(entry, v) end)
                anim("tileFlash" .. idx, 1, 0.4, "outCubic", function(v)
                    entry.flash = 0.55 * (1 - clamp01(v))
                    tileVisual(entry)
                end, 0, function()
                    entry.flash = 0
                    tileVisual(entry)
                end, true)
            end
            if not entry.palette then
                local text = subTextFor(def)
                local shown = entry.subTarget or entry.sub.Text
                if shown ~= text then
                    local skey = "tileSub_" .. idx
                    -- settle any running crossfade on its incoming text before starting the next one
                    if entry.subTarget ~= nil then
                        entry.sub.Text = entry.sub2.Text
                        entry.subFade = 0
                        entry.sub2.TextTransparency = 1
                        entry.subTarget = nil
                    end
                    if not state.motion then
                        stopChannel(skey)
                        entry.sub.Text = text
                        entry.sub2.Text = text
                        entry.subFade = 0
                        entry.subTarget = nil
                        tileVisual(entry)
                    else
                        entry.sub2.Text = text
                        entry.subTarget = text
                        anim(skey, 1, 0.18, "outQuart", function(v)
                            entry.subFade = clamp01(v)
                            tileVisual(entry)
                        end, 0, function()
                            entry.sub.Text = text
                            entry.sub2.Text = text
                            entry.subFade = 0
                            entry.subTarget = nil
                            tileVisual(entry)
                        end, true)
                    end
                end
            end
        end
    end

    local function applyThemeHooks()
        if tabGrad then tabGrad.Color = ColorSequence.new(theme.accent, theme.secondary) end
        if countGrad then countGrad.Color = ColorSequence.new(theme.accent, theme.secondary) end
        if scroll then scroll.ScrollBarImageColor3 = theme.accent end
        if activeScroll then activeScroll.ScrollBarImageColor3 = theme.accent end
        if panelContent then panelContent.ScrollBarImageColor3 = theme.accent end
        if CFG.list then CFG.list.ScrollBarImageColor3 = theme.accent end
        if searchBox then
            searchBox.PlaceholderColor3 = theme.dim
            searchBox.TextColor3 = theme.ink
        end
        if searchCount then searchCount.TextColor3 = theme.dim end
        if searchStroke then
            local sf = clamp01(channels.searchFocus and channels.searchFocus.cur or 0)
            searchStroke.Color = theme.line:Lerp(theme.accent, sf)
            searchStroke.Transparency = 0.25 - 0.15 * sf
        end
        if searchClear then
            local ch = clamp01(channels.searchClearHover and channels.searchClearHover.cur or 0)
            searchClear.TextColor3 = theme.dim:Lerp(theme.ink, ch)
        end
        if magStroke then magStroke.Color = theme.dim end
        if magHandle then magHandle.BackgroundColor3 = theme.dim end
        if emptyLabel then emptyLabel.TextColor3 = theme.dim end
        if TOAST.label then TOAST.label.TextColor3 = theme.pale end
        if TOAST.stroke then
            if TOAST.pill then TOAST.pill.BackgroundColor3 = theme.raised end
            TOAST.stroke.Color = theme.accent
        end
        if windowBgStroke then windowBgStroke.Color = theme.line end
        for idx, entry in ipairs(tiles) do tileVisual(entry) end
        for _, row in ipairs(activeRows) do styleActiveRow(row) end
        for i, cr in ipairs(categoryRows) do cr.bind() end
        BG.apply()
        if fx and fx.active ~= "None" then FX.colors(fx) end
        if CFG.status then CFG.status.TextColor3 = theme[CFG.statusKey] or theme.dim end
    end

    relayoutTiles = function()
        if not gridLayout then return end
        local D = density()
        local gap = D.gap
        local scrollbarReserve = (scroll and scroll.ScrollBarThickness or 4)
        local avail = math.max(80, (MAIN_W - PAD * 2) - scrollbarReserve - 8)
        local minW = D.minW or D.w
        local cols = math.max(1, math.floor((avail + gap) / (minW + gap)))
        local cellW = math.max(60, math.floor((avail - gap * (cols - 1)) / cols))
        gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        gridLayout.CellSize = UDim2.fromOffset(cellW, D.h)
        gridLayout.CellPadding = UDim2.fromOffset(gap, gap)
        gridCols, gridCellH, gridGap = cols, D.h, gap
        -- keep border weight visually constant at any menu zoom, without crushing it to 0
        local strokeW = math.clamp(1 / math.max(0.35, fitScale), 0.6, 2.2)
        for _, entry in ipairs(tiles) do
            entry.w = cellW
            entry.tile.Size = UDim2.fromOffset(cellW, D.h)
            entry.st.Thickness = strokeW
            entry.strokeW = strokeW
            configureTileGeometry(entry, cellW, D.h)
            tileVisual(entry)
        end
        for _, row in ipairs(activeRows) do
            if row.stroke then row.stroke.Thickness = strokeW end
        end
        updateTileCanvas()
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
        BG.apply()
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
        CAT.update(nil)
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
            if shadow then
                shadow.Visible = v > 0.002
                shadow.BackgroundTransparency = 1 - 0.5 * v
            end
            if shadowScale then shadowScale.Scale = windowScale.Scale end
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
            TIP.hide()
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
        if CFG.frame and CFG.frame.Visible and insideGui(CFG.frame, pos) then return true end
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
        BG.step(dt)
        FX.step(dt)
        if TOAST.timer > 0 then
            TOAST.timer -= dt
            if TOAST.timer <= 0 then
                anim("toastIn", 0, 0.25, "outCubic", TOAST.apply, 0, function()
                    if TOAST.pill then TOAST.pill.Visible = false end
                    if TOAST.label then TOAST.label.Visible = false end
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
    showToast(bootNotice or "BeeSwarm ready - right-click a card for options")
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
            if type(getgenv) == "function" then getgenv().BeeSwarmMenu = api end
            _G.BeeSwarmMenu = api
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

-- ==== BeeSwarm Runtime ====
-- Auto farm: teleport to field -> collect pollen -> return to hive -> unload -> repeat.
-- Also exposes field/hive teleports and the small player/visual helpers used by the menu.
BSS_RT = (function()
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local Lighting = game:GetService("Lighting")
    local UserInputService = game:GetService("UserInputService")
    local LP = Players.LocalPlayer
    local Mouse = nil
    pcall(function() Mouse = LP:GetMouse() end)

    local R = {
        mode = "idle",
        fieldName = nil,
        lastError = nil,
        unloads = 0,
        coins = 0,
        coinTarget = nil,
        pendingUnload = false,
        unloadTarget = 0,
        autoField = false,
        fieldPos = nil,
        upgrade = { error = nil, last = nil, lastAt = 0 },
    }

    local collectionMouseDown = false
    local lightSaved = nil
    local fogSaved = nil
    local mobSaved = setmetatable({}, { __mode = "k" })
    local MOB_NAME_WORDS = {
        "ladybug", "beetle", "spider", "scorpion", "mantis", "werewolf", "ant",
        "crab", "snail", "chick", "bear", "stick bug", "moth", "aphid", "boss",
        "monster", "mob", "vicious", "rogue", "cog", "stump", "king", "tunnel",
        "zombie", "ghost", "bat", "wolf",
    }

    local function mobNameMatches(name)
        local l = string.lower(tostring(name or ""))
        for _, w in ipairs(MOB_NAME_WORDS) do
            if string.find(l, w, 1, true) then return true end
        end
        return false
    end

    local function collectMobModels()
        local list, seen = {}, {}
        local function add(m)
            if not m or seen[m] or not m:IsA("Model") then return end
            if m == LP.Character then return end
            local okP, isPlayer = pcall(function() return Players:GetPlayerFromCharacter(m) ~= nil end)
            if okP and isPlayer then return end
            seen[m] = true
            list[#list + 1] = m
        end
        -- active mobs live in workspace.Monsters, one model per mob
        local okMon, monsters = pcall(function() return workspace:FindFirstChild("Monsters") end)
        if okMon and monsters then
            local okC, kids = pcall(function() return monsters:GetChildren() end)
            if okC and kids then
                for _, k in ipairs(kids) do
                    if k:IsA("Model") then
                        local okB, hasBody = pcall(function()
                            return k:FindFirstChild("Head") ~= nil
                                or k:FindFirstChild("Head", true) ~= nil
                                or k.PrimaryPart ~= nil
                                or k:FindFirstChildOfClass("Humanoid") ~= nil
                        end)
                        if okB and hasBody then add(k) end
                    end
                end
            end
        end
        local okTop, top = pcall(function() return workspace:GetChildren() end)
        if not okTop or not top then return list end
        for _, ch in ipairs(top) do
            if ch ~= LP.Character and ch.Name ~= "MonsterSpawners" and ch.Name ~= "Monsters" then
                if ch:IsA("Model") then
                    if mobNameMatches(ch.Name) then add(ch) end
                elseif ch:IsA("Folder") or ch:IsA("Configuration") then
                    local ln = string.lower(ch.Name)
                    if string.find(ln, "mob", 1, true) or string.find(ln, "monster", 1, true) or string.find(ln, "enem", 1, true) then
                        local okD, desc = pcall(function() return ch:GetDescendants() end)
                        if okD and desc then
                            for _, d in ipairs(desc) do
                                if d:IsA("Model") and (d.Parent == ch or d:FindFirstChildOfClass("Humanoid")) then
                                    add(d)
                                end
                            end
                        end
                    end
                end
            end
        end
        for _, ch in ipairs(top) do
            if ch ~= LP.Character and ch.Name ~= "MonsterSpawners" and ch:IsA("Model") and not seen[ch] then
                local okK, kids = pcall(function() return ch:GetChildren() end)
                if okK and kids then
                    for _, k in ipairs(kids) do
                        if k:IsA("Model") and mobNameMatches(k.Name) then add(k) end
                    end
                end
            end
        end
        return list
    end

    local function applyMobHidden(model)
        local okD, desc = pcall(function() return model:GetDescendants() end)
        if not okD or not desc then return end
        for _, d in ipairs(desc) do
            local changed = false
            if d:IsA("BasePart") then
                if not mobSaved[d] then
                    mobSaved[d] = {
                        transparency = d.Transparency,
                        canCollide = d.CanCollide,
                        canTouch = d.CanTouch,
                    }
                end
                pcall(function()
                    if d.Transparency ~= 1 then d.Transparency = 1 end
                    if d.CanCollide then d.CanCollide = false end
                    if d.CanTouch then d.CanTouch = false end
                end)
                changed = true
            elseif d:IsA("Decal") or d:IsA("Texture") then
                if not mobSaved[d] then mobSaved[d] = { transparency = d.Transparency } end
                pcall(function() if d.Transparency ~= 1 then d.Transparency = 1 end end)
                changed = true
            elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
                if not mobSaved[d] then mobSaved[d] = { enabled = d.Enabled } end
                pcall(function() if d.Enabled then d.Enabled = false end end)
                changed = true
            elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
                if not mobSaved[d] then mobSaved[d] = { enabled = d.Enabled } end
                pcall(function() if d.Enabled then d.Enabled = false end end)
                changed = true
            elseif d:IsA("Humanoid") then
                if not mobSaved[d] then
                    mobSaved[d] = { walkSpeed = d.WalkSpeed, jumpPower = d.JumpPower }
                end
                pcall(function()
                    if d.WalkSpeed ~= 0 then d.WalkSpeed = 0 end
                    if d.JumpPower ~= 0 then d.JumpPower = 0 end
                end)
            end
        end
    end

    local function restoreHiddenMobs()
        for inst, data in pairs(mobSaved) do
            if inst and inst.Parent then
                pcall(function()
                    if data.transparency ~= nil then inst.Transparency = data.transparency end
                    if data.canCollide ~= nil then inst.CanCollide = data.canCollide end
                    if data.canTouch ~= nil then inst.CanTouch = data.canTouch end
                    if data.anchored ~= nil then inst.Anchored = data.anchored end
                    if data.enabled ~= nil then inst.Enabled = data.enabled end
                    if data.walkSpeed ~= nil then inst.WalkSpeed = data.walkSpeed end
                    if data.jumpPower ~= nil then inst.JumpPower = data.jumpPower end
                end)
            end
            mobSaved[inst] = nil
        end
    end

    -- ===== No Mobs: stay physically out of mob reach =====
    -- Mob damage in BSS is applied on the server, so a local ForceField or
    -- local health edits cannot stop it. What does work is never being where
    -- a mob can touch us: every frame we track mobs, teleport to the safest
    -- spot around the field when one gets close, and keep jumping. The local
    -- ForceField, health lock and disabled death states stay as extra layers.
    local RunService = game:GetService("RunService")
    local MOB_GUARD_MAX_HEALTH = 1e9
    local MOB_SAFE_RADIUS = 40
    local MOB_DODGE_RADIUS = 40
    local MOB_JUMP_RADIUS = 60
    local mobGuardHum = nil
    local mobGuardConn = nil
    local mobGuardDiedConn = nil
    local mobGuardActive = false
    local mobGuardMax = setmetatable({}, { __mode = "k" })
    local mobActive = {}
    local mobPositions = {}
    local lastMobScan = 0
    local lastMobDodge = 0
    local lastMobJump = 0

    local function mobRootPos(m)
        if not m or not m.Parent then return nil end
        local ok, p = pcall(function()
            local root = m:FindFirstChild("Head")
                or m:FindFirstChild("Head", true)
                or m.PrimaryPart
                or m:FindFirstChild("HumanoidRootPart")
                or m:FindFirstChild("RootPart")
                or m:FindFirstChild("Torso")
                or m:FindFirstChild("UpperTorso")
            if root and root:IsA("BasePart") then return root.Position end
            if m:IsA("Model") then return m:GetPivot().Position end
            return nil
        end)
        if ok and typeof(p) == "Vector3" then return p end
        return nil
    end

    local function refreshMobPositions()
        local list = {}
        for _, m in ipairs(mobActive) do
            local p = mobRootPos(m)
            if p then list[#list + 1] = { model = m, pos = p } end
        end
        mobPositions = list
    end

    local function nearestMobInfo(pos)
        local bestD, bestP = math.huge, nil
        for _, e in ipairs(mobPositions) do
            local d = (e.pos - pos).Magnitude
            if d < bestD then bestD, bestP = d, e.pos end
        end
        return bestD, bestP
    end

    local function isPosSafeFromMobs(pos, radius)
        if #mobPositions == 0 then return true end
        for _, e in ipairs(mobPositions) do
            if (e.pos - pos).Magnitude < radius then return false end
        end
        return true
    end

    local function pathBlockedByMobs(a, b, radius)
        if #mobPositions == 0 then return false end
        local ab = b - a
        local len2 = ab:Dot(ab)
        for _, e in ipairs(mobPositions) do
            local t = 0
            if len2 > 0 then
                t = math.clamp((e.pos - a):Dot(ab) / len2, 0, 1)
            end
            local closest = a + ab * t
            if (e.pos - closest).Magnitude < radius then return true end
        end
        return false
    end

    local function removeMobShield(char)
        if not char then return end
        local ok, ff = pcall(function() return char:FindFirstChild("BSSInfiniteShield") end)
        if ok and ff then pcall(function() ff:Destroy() end) end
    end

    local function ensureMobShield(char)
        if not char then return end
        local ok, ff = pcall(function() return char:FindFirstChild("BSSInfiniteShield") end)
        if not ok or ff then return end
        pcall(function()
            local f = Instance.new("ForceField")
            f.Name = "BSSInfiniteShield"
            f.Visible = false
            f.Parent = char
        end)
    end

    local function stopMobDamageGuard(restore)
        local hum = mobGuardHum
        if mobGuardConn then
            pcall(function() mobGuardConn:Disconnect() end)
            mobGuardConn = nil
        end
        if mobGuardDiedConn then
            pcall(function() mobGuardDiedConn:Disconnect() end)
            mobGuardDiedConn = nil
        end
        if hum and hum.Parent and restore then
            removeMobShield(hum.Parent)
            local orig = mobGuardMax[hum]
            if orig and orig > 0 then
                pcall(function()
                    hum.MaxHealth = orig
                    if hum.Health > orig then hum.Health = orig end
                end)
            end
            pcall(function()
                hum.BreakJointsOnDeath = true
                hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            end)
        end
        mobGuardHum = nil
        mobGuardActive = false
    end

    local function refillMobGuard()
        local hum = mobGuardHum
        if not hum or not hum.Parent then return end
        local maxH = MOB_GUARD_MAX_HEALTH
        pcall(function()
            if hum.MaxHealth < maxH then hum.MaxHealth = maxH end
            if hum.Health < maxH then hum.Health = maxH end
        end)
    end

    local function takeOverMobGuard()
        local char = LP.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum then return nil, nil end
        if mobGuardHum == hum and mobGuardActive then
            ensureMobShield(char)
            return hum, char
        end
        if mobGuardHum and (mobGuardHum ~= hum or not mobGuardActive) then stopMobDamageGuard(true) end
        mobGuardHum = hum
        mobGuardActive = true
        if not mobGuardMax[hum] then mobGuardMax[hum] = hum.MaxHealth end
        pcall(function()
            hum.BreakJointsOnDeath = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        end)
        ensureMobShield(char)
        local ok, conn = pcall(function()
            return hum.HealthChanged:Connect(function(hp)
                if not state.hideMobs or mobGuardHum ~= hum then return end
                local maxH = MOB_GUARD_MAX_HEALTH
                if hp < maxH then pcall(function() hum.Health = maxH end) end
            end)
        end)
        if ok then mobGuardConn = conn end
        local ok2, dconn = pcall(function()
            return hum.Died:Connect(function()
                if not state.hideMobs or mobGuardHum ~= hum then return end
                pcall(function()
                    hum.MaxHealth = MOB_GUARD_MAX_HEALTH
                    hum.Health = MOB_GUARD_MAX_HEALTH
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end)
            end)
        end)
        if ok2 then mobGuardDiedConn = dconn end
        return hum, char
    end

    -- pick the point with the most free space around it, staying near the
    -- field/current position so auto farm does not get pulled away
    local function bestMobSafePoint(anchorPos)
        local origin = anchorPos
        local fieldPos = R.fieldPos
        if fieldPos and (anchorPos - fieldPos).Magnitude <= 110 then
            origin = fieldPos
        end
        local best, bestScore = nil, -math.huge
        local radii = { 0, 18, 30, 42, 54, 66, 82 }
        for _, rad in ipairs(radii) do
            local steps = rad == 0 and 1 or 16
            for i = 0, steps - 1 do
                local ang = (i / steps) * math.pi * 2
                local c = Vector3.new(origin.X + math.cos(ang) * rad, anchorPos.Y, origin.Z + math.sin(ang) * rad)
                local minD = math.huge
                for _, e in ipairs(mobPositions) do
                    local dd = (e.pos - c).Magnitude
                    if dd < minD then minD = dd end
                end
                if minD == math.huge then minD = 999 end
                local score = minD - rad * 0.04
                if score > bestScore then bestScore, best = score, c end
            end
        end
        return best, bestScore
    end

    local function escapeMobsIfNeeded()
        if #mobPositions == 0 then return end
        local char = LP.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp then return end
        local pos = hrp.Position
        local d = nearestMobInfo(pos)
        local now = os.clock()
        if hum and d < MOB_JUMP_RADIUS and (now - lastMobJump) >= 0.18 then
            lastMobJump = now
            pcall(function()
                if hum:GetState() ~= Enum.HumanoidStateType.Freefall then
                    hum.Jump = true
                end
            end)
        end
        if d >= MOB_DODGE_RADIUS then return end
        if (now - lastMobDodge) < 0.05 then return end
        local best, score = bestMobSafePoint(pos)
        if best and score and score > d + 2 then
            lastMobDodge = now
            pcall(function()
                hrp.CFrame = CFrame.new(best + Vector3.new(0, 3, 0))
                hrp.AssemblyLinearVelocity = Vector3.zero
            end)
        end
    end

    RunService.Heartbeat:Connect(function()
        if state.hideMobs then
            if #mobActive > 0 then refreshMobPositions() end
            local hum = takeOverMobGuard()
            if hum then
                refillMobGuard()
                escapeMobsIfNeeded()
            end
        elseif mobGuardActive or mobGuardHum then
            stopMobDamageGuard(true)
        end
    end)

    local function processMobs()
        if state.hideMobs then
            local now = os.clock()
            if now - lastMobScan >= 0.12 or #mobActive == 0 then
                lastMobScan = now
                mobActive = collectMobModels()
                for _, m in ipairs(mobActive) do
                    applyMobHidden(m)
                end
            end
            refreshMobPositions()
            local hum = takeOverMobGuard()
            if hum then refillMobGuard() end
            escapeMobsIfNeeded()
        else
            if mobGuardActive or mobGuardHum then stopMobDamageGuard(true) end
            if next(mobSaved) ~= nil then
                restoreHiddenMobs()
            end
            mobActive = {}
            mobPositions = {}
        end
    end
    local speedHum = nil
    local speedSaved = nil
    local jumpHum = nil
    local jumpSaved = nil
    local jumpUseSaved = nil

    local function getCharacter()
        local char = LP.Character
        if not char or not char.Parent then return nil end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then return nil end
        return char, hrp, hum
    end

    local function readNumber(inst)
        if not inst then return nil end
        local ok, v = pcall(function() return tonumber(inst.Value) end)
        if ok and v then return v end
        return nil
    end

    local function formatNumber(n)
        n = tonumber(n) or 0
        if n >= 1e12 then return string.format("%.2fT", n / 1e12) end
        if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
        if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
        if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
        return tostring(math.floor(n + 0.5))
    end

    local function localHoney()
        local cs = LP:FindFirstChild("CoreStats")
        if cs then
            local h = readNumber(cs:FindFirstChild("Honey"))
            if h then return h end
        end
        local ls = LP:FindFirstChild("leaderstats")
        if ls then
            local h = readNumber(ls:FindFirstChild("Honey"))
            if h then return h end
        end
        return nil
    end

    --========================================================
    -- auto upgrade: next honey-only collector and bag
    -- prices checked against the current BSS wiki (Nov 2026)
    --========================================================
    local TOOL_TIERS = {
        { name = "Scooper", cost = 0 },
        { name = "Rake", cost = 800 },
        { name = "Clippers", cost = 2200 },
        { name = "Magnet", cost = 5500 },
        { name = "Vacuum", cost = 14000 },
        { name = "Super-Scooper", cost = 40000 },
        { name = "Pulsar", cost = 125000 },
        { name = "Electro-Magnet", cost = 300000 },
        { name = "Scissors", cost = 850000 },
        { name = "Honey Dipper", cost = 1500000 },
        { name = "Bubble Wand", cost = 3500000 },
        { name = "Scythe", cost = 3500000 },
        { name = "Sticker-Seeker", cost = 7000000 },
        { name = "Golden Rake", cost = 20000000 },
        { name = "Spark Staff", cost = 60000000 },
        { name = "Porcelain Dipper", cost = 150000000 },
    }
    local BAG_TIERS = {
        { name = "Pouch", cost = 0 },
        { name = "Jar", cost = 650 },
        { name = "Backpack", cost = 5500 },
        { name = "Canister", cost = 22000 },
        { name = "Mega-Jug", cost = 50000 },
        { name = "Compressor", cost = 160000 },
        { name = "Elite Barrel", cost = 650000 },
        { name = "Port-O-Hive", cost = 1250000 },
        { name = "Blue Port-O-Hive", cost = 12500000 },
        { name = "Red Port-O-Hive", cost = 12500000 },
        { name = "Porcelain Port-O-Hive", cost = 250000000 },
    }
    local TOOL_NAME = {}
    local BAG_NAME = {}
    for _, it in ipairs(TOOL_TIERS) do TOOL_NAME[string.lower(it.name)] = it end
    for _, it in ipairs(BAG_TIERS) do BAG_NAME[string.lower(it.name)] = it end
    local HONEY_KEYS = { honey = true }
    local ITEM_CACHE = {
        at = -100,
        busy = false,
        honey = localHoney(),
        tool = {},
        bag = {},
    }
    local STATS_CACHE = { data = nil, at = -100 }
    local UPGRADE_FAIL_UNTIL = {}

    local function findNumberByKey(data, nameSet, depth, seen)
        if type(data) ~= "table" or depth > 5 or seen[data] then return nil end
        seen[data] = true
        for k, v in pairs(data) do
            if type(k) == "string" and nameSet[string.lower(k)] and type(v) == "number" and v >= 0 then
                return v
            end
        end
        for _, v in pairs(data) do
            if type(v) == "table" then
                local hit = findNumberByKey(v, nameSet, depth + 1, seen)
                if hit then return hit end
            end
        end
        return nil
    end

    local function scanOwnedFromStats(data)
        local ft, fb = {}, {}
        local budget = 3000
        local seen = {}
        local function walk(v, depth)
            if budget <= 0 or depth > 6 or type(v) ~= "table" or seen[v] then return end
            seen[v] = true
            for _, val in pairs(v) do
                budget = budget - 1
                if budget <= 0 then break end
                if type(val) == "string" then
                    local k = string.lower(val)
                    if TOOL_NAME[k] then ft[k] = true end
                    if BAG_NAME[k] then fb[k] = true end
                elseif type(val) == "table" then
                    walk(val, depth + 1)
                end
            end
        end
        walk(data, 0)
        return ft, fb
    end

    local function markLocalGear(inst, ft, fb, depth)
        if not inst or depth > 3 then return end
        local k = string.lower(tostring(inst.Name or ""))
        if TOOL_NAME[k] then ft[k] = true end
        if BAG_NAME[k] then fb[k] = true end
        local ok, kids = pcall(function() return inst:GetChildren() end)
        if not ok or not kids then return end
        for _, c in ipairs(kids) do markLocalGear(c, ft, fb, depth + 1) end
    end

    local function markProgression(tiers, nameToItem, owned, name)
        if type(name) ~= "string" then return end
        local key = string.lower(name)
        local item = nameToItem[key]
        if not item then return end
        local maxCost = item.cost
        for _, t in ipairs(tiers) do
            if t.cost < maxCost or string.lower(t.name) == key then
                owned[string.lower(t.name)] = true
            end
        end
    end

    local function applyEquippedFromStats(data)
        if type(data) ~= "table" then return end
        local budget = 3000
        local seen = {}
        local function walk(t, depth)
            if budget <= 0 or depth > 5 or type(t) ~= "table" or seen[t] then return end
            seen[t] = true
            for k, v in pairs(t) do
                budget = budget - 1
                if budget <= 0 then break end
                if type(k) == "string" and type(v) == "string" then
                    local lk = string.lower(k)
                    if string.find(lk, "equip", 1, true) then
                        local lv = string.lower(v)
                        if TOOL_NAME[lv] then markProgression(TOOL_TIERS, TOOL_NAME, ITEM_CACHE.tool, v) end
                        if BAG_NAME[lv] then markProgression(BAG_TIERS, BAG_NAME, ITEM_CACHE.bag, v) end
                    end
                elseif type(v) == "table" then
                    walk(v, depth + 1)
                end
            end
        end
        walk(data, 0)
    end

    local function scanLocalGear()
        local ft, fb = {}, {}
        local char = LP.Character
        if char then markLocalGear(char, ft, fb, 0) end
        local bp = LP:FindFirstChild("Backpack")
        if bp then
            local ok, kids = pcall(function() return bp:GetChildren() end)
            if ok and kids then
                for _, c in ipairs(kids) do markLocalGear(c, ft, fb, 0) end
            end
        end
        -- equipped bag/collector values living directly on the player
        local okA, attrs = pcall(function() return LP:GetAttributes() end)
        if okA and type(attrs) == "table" then
            for _, v in pairs(attrs) do
                if type(v) == "string" then
                    local lv = string.lower(v)
                    if TOOL_NAME[lv] then ft[lv] = true end
                    if BAG_NAME[lv] then fb[lv] = true end
                end
            end
        end
        for _, containerName in ipairs({ "Bags", "Bag", "Inventory", "OwnedBags", "Collectors", "OwnedCollectors" }) do
            local c = LP:FindFirstChild(containerName)
            if c then
                local okK, kids = pcall(function() return c:GetChildren() end)
                if okK and kids then
                    for _, child in ipairs(kids) do
                        local l = string.lower(child.Name)
                        if TOOL_NAME[l] then ft[l] = true end
                        if BAG_NAME[l] then fb[l] = true end
                        local val = readNumber(child)
                        if type(val) == "string" then
                            local lv = string.lower(val)
                            if TOOL_NAME[lv] then ft[lv] = true end
                            if BAG_NAME[lv] then fb[lv] = true end
                        end
                    end
                end
            end
        end
        return ft, fb
    end

    local function refreshGear(force)
        local now = os.clock()
        if (not force) and (now - ITEM_CACHE.at) < 0.9 then return ITEM_CACHE end
        if ITEM_CACHE.busy then return ITEM_CACHE end
        ITEM_CACHE.at = now
        local lh = localHoney()
        if lh then ITEM_CACHE.honey = lh end
        local events = ReplicatedStorage:FindFirstChild("Events")
        local remote = events and events:FindFirstChild("RetrievePlayerStats")
        if remote and (force or (now - STATS_CACHE.at) >= 0.9) then
            ITEM_CACHE.busy = true
            local ok, data = pcall(function() return remote:InvokeServer() end)
            ITEM_CACHE.busy = false
            if ok and type(data) == "table" then
                STATS_CACHE.data = data
                STATS_CACHE.at = os.clock()
                local ft, fb = scanOwnedFromStats(data)
                for k in pairs(ft) do ITEM_CACHE.tool[k] = true end
                for k in pairs(fb) do ITEM_CACHE.bag[k] = true end
                applyEquippedFromStats(data)
                local h = findNumberByKey(data, HONEY_KEYS, 0, {})
                if h then ITEM_CACHE.honey = h end
            end
        end
        lh = localHoney()
        if lh then ITEM_CACHE.honey = lh end
        local lft, lfb = scanLocalGear()
        for k in pairs(lft) do ITEM_CACHE.tool[k] = true end
        for k in pairs(lfb) do ITEM_CACHE.bag[k] = true end
        return ITEM_CACHE
    end

    local function nextTier(tiers, owned)
        -- first tier not yet owned (starter tier is always owned)
        for i, t in ipairs(tiers) do
            if i > 1 and not owned[string.lower(t.name)] then return t end
        end
        return nil
    end

    function R.getUpgradeInfo()
        local nt = nextTier(TOOL_TIERS, ITEM_CACHE.tool)
        local nb = nextTier(BAG_TIERS, ITEM_CACHE.bag)
        return {
            honey = ITEM_CACHE.honey,
            nextTool = nt and nt.name or nil,
            toolCost = nt and nt.cost or nil,
            nextBag = nb and nb.name or nil,
            bagCost = nb and nb.cost or nil,
        }
    end

    function R.upgradeStatus()
        local parts = {}
        if not state.autoUpgrade then parts[#parts + 1] = "off" end
        local nt = nextTier(TOOL_TIERS, ITEM_CACHE.tool)
        local nb = nextTier(BAG_TIERS, ITEM_CACHE.bag)
        if state.upgradeTools ~= false then
            if nt then parts[#parts + 1] = "tool " .. nt.name .. " " .. formatNumber(nt.cost)
            else parts[#parts + 1] = "tool max" end
        else
            parts[#parts + 1] = "tool off"
        end
        if state.upgradeBags ~= false then
            if nb then parts[#parts + 1] = "bag " .. nb.name .. " " .. formatNumber(nb.cost)
            else parts[#parts + 1] = "bag max" end
        else
            parts[#parts + 1] = "bag off"
        end
        if ITEM_CACHE.honey then parts[#parts + 1] = formatNumber(ITEM_CACHE.honey) .. " honey" end
        if state.autoUpgrade and R.upgrade.error then parts[#parts + 1] = R.upgrade.error end
        if R.upgrade.last and (os.clock() - (R.upgrade.lastAt or 0)) < 15 then
            parts[#parts + 1] = "bought " .. R.upgrade.last
        end
        return table.concat(parts, " | ")
    end

    local function upgradeCategory(kind)
        return kind == "tool" and "Collector" or "Backpack"
    end

    local function callItemPackage(mode, kind, item)
        local events = ReplicatedStorage:FindFirstChild("Events")
        local remote = events and events:FindFirstChild("ItemPackageEvent")
        if not remote then return false, "ItemPackageEvent not found" end
        local ok, ret = pcall(function()
            return remote:InvokeServer(mode, { Mute = true, Type = item.name, Category = upgradeCategory(kind) })
        end)
        if not ok then return false, ret end
        return true, ret
    end

    local function callBuyTool(item)
        local events = ReplicatedStorage:FindFirstChild("Events")
        local remote = events and events:FindFirstChild("BuyTool")
        if not remote then return false, nil end
        local ok, ret = pcall(function() return remote:InvokeServer(item.name) end)
        return ok, ret
    end

    local function resultBought(ret)
        if ret == true then return true end
        if type(ret) == "string" then
            local l = string.lower(ret)
            return l == "success" or l == "purchased" or l == "bought" or string.find(l, "success", 1, true) == 1
        end
        return false
    end

    local function checkBought(kind, item, honeyBefore, ret)
        local lower = string.lower(item.name)
        if ITEM_CACHE[kind][lower] then return true end
        local honeyAfter = ITEM_CACHE.honey
        if honeyBefore and honeyAfter and honeyAfter < honeyBefore - math.max(1, item.cost * 0.5) then
            return true
        end
        return resultBought(ret)
    end

    local function retSaysOwned(ret)
        if type(ret) ~= "string" then return false end
        local l = string.lower(ret)
        return string.find(l, "already", 1, true) ~= nil or string.find(l, "own", 1, true) ~= nil
            or string.find(l, "equipped", 1, true) ~= nil
    end

    local function tryPurchase(kind, item)
        local honeyBefore = ITEM_CACHE.honey or localHoney()
        local okCall, ret = callItemPackage("Purchase", kind, item)
        task.wait(0.35)
        refreshGear(true)
        local lower = string.lower(item.name)
        if retSaysOwned(ret) then
            ITEM_CACHE[kind][lower] = true
            callItemPackage("Equip", kind, item)
            return true, true
        end
        local ok = okCall and checkBought(kind, item, honeyBefore, ret)
        if (not ok) and kind == "tool" then
            local ok2, ret2 = callBuyTool(item)
            if ok2 then
                task.wait(0.35)
                refreshGear(true)
                if retSaysOwned(ret2) then
                    ITEM_CACHE[kind][lower] = true
                    return true, true
                end
                ok = checkBought(kind, item, honeyBefore, ret2)
            end
        end
        if ok then
            ITEM_CACHE[kind][lower] = true
            -- make the newly bought gear active right away
            callItemPackage("Equip", kind, item)
        end
        return ok, false
    end

    local function tryUpgradeOnce()
        if not state.autoUpgrade then return false end
        if ITEM_CACHE.busy then return false end
        refreshGear(false)
        local now = os.clock()
        local reserve = math.clamp(tonumber(state.upgradeReserve) or 10, 0, 100)
        local honey = ITEM_CACHE.honey or localHoney() or 0
        local candidates = {}
        if state.upgradeTools ~= false then
            local item = nextTier(TOOL_TIERS, ITEM_CACHE.tool)
            if item then candidates[#candidates + 1] = { kind = "tool", item = item } end
        end
        if state.upgradeBags ~= false then
            local item = nextTier(BAG_TIERS, ITEM_CACHE.bag)
            if item then candidates[#candidates + 1] = { kind = "bag", item = item } end
        end
        table.sort(candidates, function(a, b) return a.item.cost < b.item.cost end)
        local attempted = false
        for _, c in ipairs(candidates) do
            local item = c.item
            local key = c.kind .. ":" .. string.lower(item.name)
            local need = item.cost * (1 + reserve / 100)
            if honey + 0.5 >= need and now >= (UPGRADE_FAIL_UNTIL[key] or 0) then
                attempted = true
                local ok = tryPurchase(c.kind, item)
                if ok then
                    R.upgrade.last = item.name
                    R.upgrade.lastAt = os.clock()
                    R.upgrade.error = nil
                    UPGRADE_FAIL_UNTIL[key] = nil
                    local lh = localHoney()
                    if lh then ITEM_CACHE.honey = lh end
                    return true
                else
                    UPGRADE_FAIL_UNTIL[key] = os.clock() + 8
                    R.upgrade.error = "Buy failed: " .. item.name
                end
            end
        end
        if (not attempted) and R.upgrade.error and string.find(R.upgrade.error, "Buy failed", 1, true) then
            R.upgrade.error = nil
        end
        return false
    end

    task.spawn(function()
        task.wait(1.5)
        while true do
            pcall(function()
                if state.autoUpgrade then
                    refreshGear(false)
                    tryUpgradeOnce()
                elseif (os.clock() - ITEM_CACHE.at) >= 3.0 then
                    refreshGear(true)
                end
            end)
            task.wait(0.35)
        end
    end)

    local function progressLabel()
        local char = LP.Character
        if not char then return nil end
        local ok, label = pcall(function() return char:FindFirstChild("ProgressLabel", true) end)
        if ok and label and label:IsA("TextLabel") then return label end
        return nil
    end

    function R.getPollen()
        local stats = LP:FindFirstChild("CoreStats")
        if stats then
            local v = readNumber(stats:FindFirstChild("Pollen"))
            if v then return v end
        end
        local ls = LP:FindFirstChild("leaderstats")
        if ls then
            local v = readNumber(ls:FindFirstChild("Pollen"))
            if v then return v end
        end
        local label = progressLabel()
        if label then
            local cur = string.match(label.Text, "(%d+)%s*/%s*%d+")
            if cur then return tonumber(cur) end
            local last
            for n in string.gmatch(label.Text, "%d+") do last = n end
            if last then return tonumber(last) end
        end
        return 0
    end

    function R.getCapacity()
        local label = progressLabel()
        if label then
            local _, cap = string.match(label.Text, "(%d+)%s*/%s*(%d+)")
            if cap then
                local n = tonumber(cap)
                if n and n > 0 then return n end
            end
        end
        local stats = LP:FindFirstChild("CoreStats")
        if stats then
            for _, name in ipairs({ "Capacity", "MaxPollen", "PollenCapacity" }) do
                local v = readNumber(stats:FindFirstChild(name))
                if v and v > 0 then return v end
            end
        end
        local ls = LP:FindFirstChild("leaderstats")
        if ls then
            for _, name in ipairs({ "Capacity", "MaxPollen" }) do
                local v = readNumber(ls:FindFirstChild(name))
                if v and v > 0 then return v end
            end
        end
        if label then
            local last
            for n in string.gmatch(label.Text, "%d+") do last = n end
            if last then
                local v = tonumber(last)
                if v and v > 0 then return v end
            end
        end
        return nil
    end

    function R.pollenPercent()
        local pollen = R.getPollen() or 0
        local cap = R.getCapacity()
        if not cap or cap <= 0 then return 0, pollen, nil end
        return math.clamp((pollen / cap) * 100, 0, 100), pollen, cap
    end

    local MODE_LABEL = { idle = "Idle", farm = "Farming", moving = "Moving", unload = "Unloading", wait = "Waiting", coins = "Coins" }

    function R.statusText()
        return MODE_LABEL[R.mode] or "Idle"
    end

    function R.statusLine()
        local pct, pollen, cap = R.pollenPercent()
        local parts = {}
        parts[#parts + 1] = R.statusText()
        if state.autoFarm and R.fieldName then parts[#parts + 1] = R.fieldName end
        if R.mode == "coins" and R.coinTarget then parts[#parts + 1] = R.coinTarget end
        if cap then
            parts[#parts + 1] = string.format("%d/%d (%d%%)", math.floor(pollen + 0.5), math.floor(cap + 0.5), math.floor(pct + 0.5))
        end
        if R.unloads > 0 then parts[#parts + 1] = tostring(R.unloads) .. " unloads" end
        if R.coins > 0 then parts[#parts + 1] = tostring(R.coins) .. " coins" end
        if R.lastError then parts[#parts + 1] = R.lastError end
        return table.concat(parts, " | ")
    end

    local function getField(name)
        local zones = workspace:FindFirstChild("FlowerZones")
        if not zones then return nil end
        if type(name) == "string" and name ~= "" and name ~= "Auto" then
            local direct = zones:FindFirstChild(name)
            if direct then return direct end
            local target = string.lower(name)
            for _, child in ipairs(zones:GetChildren()) do
                if string.lower(child.Name) == target then return child end
            end
            local function baseKey(s)
                s = string.lower(s)
                s = s:gsub("%s+field$", ""):gsub("%s+patch$", ""):gsub("%s+forest$", "")
                return s
            end
            local want = baseKey(name)
            for _, child in ipairs(zones:GetChildren()) do
                if baseKey(child.Name) == want then return child end
            end
        end
        for _, child in ipairs(zones:GetChildren()) do
            if child:IsA("Model") or child:IsA("BasePart") then return child end
        end
        return nil
    end

    local function fieldPosition(field)
        if not field then return nil end
        local ok, pos = pcall(function()
            if field:IsA("BasePart") then return field.Position end
            if field:IsA("Model") then
                local okP, pivot = pcall(function() return field:GetPivot() end)
                if okP and pivot then return pivot.Position end
                if field.PrimaryPart then return field.PrimaryPart.Position end
            end
            local okP2, pivot2 = pcall(function() return field:GetPivot() end)
            if okP2 and pivot2 then return pivot2.Position end
            return field.Position
        end)
        if ok and typeof(pos) == "Vector3" then return pos end
        return nil
    end

    -- ===== auto field: pick the best field unlocked for the player's bee count =====
    -- requirements per BSS wiki (sorted best first; challenge-only fields excluded)
    local FIELD_AUTO_ORDER = {
        { name = "Coconut Field", bees = 35 },
        { name = "Pepper Patch", bees = 35 },
        { name = "Mountain Top Field", bees = 25 },
        { name = "Rose Field", bees = 15 },
        { name = "Pine Tree Forest", bees = 15 },
        { name = "Cactus Field", bees = 15 },
        { name = "Pumpkin Patch", bees = 15 },
        { name = "Pineapple Patch", bees = 10 },
        { name = "Stump Field", bees = 10 },
        { name = "Bamboo Field", bees = 5 },
        { name = "Spider Field", bees = 5 },
        { name = "Strawberry Field", bees = 5 },
        { name = "Clover Field", bees = 0 },
        { name = "Blue Flower Field", bees = 0 },
        { name = "Mushroom Field", bees = 0 },
        { name = "Dandelion Field", bees = 0 },
        { name = "Sunflower Field", bees = 0 },
    }
    local FIELD_REQ_BY_KEY = {}
    local function baseFieldKey(s)
        s = string.lower(tostring(s or ""))
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        s = s:gsub("%s+field$", ""):gsub("%s+patch$", ""):gsub("%s+forest$", "")
        return s
    end
    for _, req in ipairs(FIELD_AUTO_ORDER) do
        FIELD_REQ_BY_KEY[baseFieldKey(req.name)] = req
    end

    local BEES_CACHE = { at = -100, value = nil }

    local BEE_KEY_WORDS = { "bees", "beecount", "beesowned", "ownedbees", "nbees", "numb", "totalbees", "beeamount", "amountofbees" }
    local BEE_TABLE_WORDS = { "bees", "playerbees", "ownedbees", "hivebees", "beelist" }

    local function isBeeKey(k)
        k = string.lower(tostring(k or ""))
        for _, w in ipairs(BEE_KEY_WORDS) do
            if k == w then return true end
        end
        return false
    end

    local function isBeeTableKey(k)
        k = string.lower(tostring(k or ""))
        for _, w in ipairs(BEE_TABLE_WORDS) do
            if k == w then return true end
        end
        return false
    end

    local function countTableEntries(t)
        local n = 0
        for _ in pairs(t) do n = n + 1 end
        return n
    end

    local function findBeeCountInStats(data)
        if type(data) ~= "table" then return nil end
        local found = nil
        local budget = 3000
        local seen = {}
        local function walk(t, depth)
            if found or budget <= 0 or depth > 5 or type(t) ~= "table" or seen[t] then return end
            seen[t] = true
            for k, v in pairs(t) do
                budget = budget - 1
                if budget <= 0 then break end
                if type(k) == "string" then
                    if isBeeKey(k) then
                        if type(v) == "number" and v >= 0 and v < 10000 then return v end
                        if type(v) == "string" and tonumber(v) then return tonumber(v) end
                    elseif isBeeTableKey(k) and type(v) == "table" then
                        local n = countTableEntries(v)
                        if n > 0 and n < 10000 then return n end
                    end
                end
                if type(v) == "table" then
                    local hit = walk(v, depth + 1)
                    if hit then return hit end
                end
            end
        end
        found = walk(data, 0)
        return found
    end

    local function countBeesInContainer(container, localOnly)
        if not container then return nil end
        local ok, children = pcall(function() return container:GetChildren() end)
        if not ok or not children then return nil end
        local total, matched, hasOwner = 0, 0, false
        for _, c in ipairs(children) do
            if c:IsA("Model") or c:IsA("Folder") or c:IsA("Tool") or c:IsA("BasePart") then
                total = total + 1
                local owner = nil
                local okO, ov = pcall(function()
                    local o = c:FindFirstChild("Owner") or c:FindFirstChild("Player") or c:FindFirstChild("OwnerId")
                    return o and o.Value or nil
                end)
                if okO and ov ~= nil then
                    owner = ov
                    hasOwner = true
                else
                    local okA, av = pcall(function()
                        return c:GetAttribute("Owner") or c:GetAttribute("OwnerId") or c:GetAttribute("Player")
                    end)
                    if okA and av ~= nil then
                        owner = av
                        hasOwner = true
                    end
                end
                if owner ~= nil then
                    if owner == LP or owner == LP.Name or tostring(owner) == tostring(LP.UserId)
                        or tostring(owner) == tostring(LP.Name) or tostring(owner) == tostring(LP.DisplayName) then
                        matched = matched + 1
                    end
                end
            end
        end
        if hasOwner then
            if total > 0 and matched == 0 then return nil end
            return matched
        end
        if localOnly then return total end
        return nil
    end

    local function detectBeeCount()
        -- workspace / player bee containers
        for _, containerName in ipairs({ "Bees", "PlayerBees", "OwnedBees" }) do
            local c = workspace:FindFirstChild(containerName)
            local n = countBeesInContainer(c, false)
            if n then return n end
        end
        for _, containerName in ipairs({ "Bees", "PlayerBees", "OwnedBees", "BeeFolder", "BeeInventory", "HiveBees" }) do
            local c = LP:FindFirstChild(containerName)
            local n = countBeesInContainer(c, true)
            if n then return n end
        end
        -- numeric value / attribute sources
        local function readNumberValue(inst)
            if not inst then return nil end
            local ok, v = pcall(function() return inst.Value end)
            if ok then
                local n = tonumber(v)
                if n and n >= 0 and n < 10000 then return n end
            end
            return nil
        end
        local function scanNumberChildren(parent, nameMatch)
            if not parent then return nil end
            local ok, kids = pcall(function() return parent:GetChildren() end)
            if not ok or not kids then return nil end
            for _, c in ipairs(kids) do
                local l = string.lower(c.Name)
                if nameMatch(l) then
                    local n = readNumberValue(c)
                    if n then return n end
                end
            end
            return nil
        end
        for _, rootName in ipairs({ "CoreStats", "leaderstats", "Stats", "PlayerStats" }) do
            local root = LP:FindFirstChild(rootName)
            local n = scanNumberChildren(root, function(l)
                return isBeeKey(l) or string.find(l, "bee", 1, true) ~= nil
            end)
            if n then return n end
        end
        local okAttr, av = pcall(function()
            return LP:GetAttribute("Bees") or LP:GetAttribute("BeeCount") or LP:GetAttribute("NumBees")
                or (LP.Character and (LP.Character:GetAttribute("Bees") or LP.Character:GetAttribute("BeeCount")))
        end)
        if okAttr and tonumber(av) then return tonumber(av) end
        -- stats remote (table or count)
        local data = STATS_CACHE and STATS_CACHE.data
        if type(data) == "table" then
            local n = findBeeCountInStats(data)
            if n then return n end
        end
        -- last resort: unowned bees folder (usually the local player's bees client-side)
        for _, containerName in ipairs({ "Bees", "PlayerBees" }) do
            local c = workspace:FindFirstChild(containerName)
            local n = countBeesInContainer(c, true)
            if n then return n end
        end
        return nil
    end

    local function getBeeCount(force)
        local now = os.clock()
        if (not force) and (now - BEES_CACHE.at) < 1.2 then return BEES_CACHE.value end
        BEES_CACHE.at = now
        local n = nil
        pcall(function() n = detectBeeCount() end)
        if n ~= nil then BEES_CACHE.value = n end
        return BEES_CACHE.value
    end

    local function readFieldNumber(inst)
        if not inst then return nil end
        local ok, v = pcall(function() return inst.Value end)
        if ok then
            local n = tonumber(v)
            if n then return n end
        end
        local okA, a = pcall(function() return inst:GetAttribute("Value") end)
        if okA and tonumber(a) then return tonumber(a) end
        return nil
    end

    local function zoneAvailability(zone, bees)
        if not zone then return nil end
        local locked = nil       -- explicit bool if the game exposes one
        local req = nil
        local okA, attrs = pcall(function() return zone:GetAttributes() end)
        if okA and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                local l = string.lower(tostring(k))
                if l == "locked" or l == "islocked" or l == "disabled" then
                    if v == true then locked = true elseif v == false then locked = false end
                elseif l == "unlocked" or l == "isunlocked" or l == "available" or l == "open" then
                    if v == true then locked = false elseif v == false then locked = true end
                elseif l == "requiredbees" or l == "minbees" or l == "beesrequired" or l == "beerequirement"
                    or l == "requirement" or l == "requiredbeescount" then
                    if tonumber(v) then req = tonumber(v) end
                end
            end
        end
        local okC, kids = pcall(function() return zone:GetChildren() end)
        if okC and kids then
            for _, c in ipairs(kids) do
                local l = string.lower(c.Name)
                if l == "locked" or l == "islocked" then
                    local okB, b = pcall(function() return c.Value end)
                    if okB and type(b) == "boolean" then locked = b end
                elseif l == "unlocked" or l == "isunlocked" or l == "available" then
                    local okB, b = pcall(function() return c.Value end)
                    if okB and type(b) == "boolean" then locked = not b end
                elseif l == "requiredbees" or l == "minbees" or l == "beesrequired" or l == "beerequirement" or l == "requirement" then
                    local n = readFieldNumber(c)
                    if n then req = n end
                end
            end
        end
        if locked == true then return false, req, bees end
        local known = FIELD_REQ_BY_KEY[baseFieldKey(zone.Name)]
        if req == nil and known then req = known.bees end
        if req ~= nil then
            if locked == false then return true, req, bees end
            if bees == nil then return nil, req, nil end
            return bees >= req, req, bees
        end
        if locked == false then return true, nil, bees end
        return nil, nil, bees
    end

    local function pickAutoField()
        local zones = workspace:FindFirstChild("FlowerZones")
        if not zones then return nil end
        local bees = getBeeCount(false)
        local fallback = nil
        for _, req in ipairs(FIELD_AUTO_ORDER) do
            local zone = getField(req.name)
            if zone then
                local avail = zoneAvailability(zone, bees)
                if avail == true then return zone, req end
                if avail == nil and (not fallback) and (req.bees <= 15) then fallback = zone end
            end
        end
        if fallback then return fallback, FIELD_REQ_BY_KEY[baseFieldKey(fallback.Name)] end
        local ok, kids = pcall(function() return zones:GetChildren() end)
        if ok and kids then
            for _, z in ipairs(kids) do
                if (z:IsA("Model") or z:IsA("BasePart")) and not string.find(string.lower(z.Name), "brick", 1, true) then
                    return z, nil
                end
            end
        end
        return nil
    end

    function R.beeCount()
        return getBeeCount(false)
    end

    function R.fieldAvailability(name)
        local zone = getField(name)
        if not zone then return nil end
        local bees = getBeeCount(false)
        local avail, req = zoneAvailability(zone, bees)
        return avail, req, bees
    end

    function R.currentFieldLabel()
        return R.autoFieldLabel or R.fieldName
    end

    -- flowers belonging to the selected field, walked through one by one while farming
    local flowerCache = { origin = nil, list = {}, index = 1 }

    local function fieldFlowers(fpos)
        if flowerCache.origin and (flowerCache.origin - fpos).Magnitude < 2 then return flowerCache.list end
        local list = {}
        local flowers = workspace:FindFirstChild("Flowers")
        if flowers then
            for _, model in ipairs(flowers:GetChildren()) do
                local ok, p = pcall(function()
                    if model:IsA("BasePart") then return model.Position end
                    local okP, pivot = pcall(function() return model:GetPivot() end)
                    if okP and pivot then return pivot.Position end
                    return nil
                end)
                if ok and typeof(p) == "Vector3" and (p - fpos).Magnitude <= 55 then
                    list[#list + 1] = p
                end
            end
        end
        flowerCache = { origin = fpos, list = list, index = 1 }
        return list
    end

    local function currentFlowerTarget(fpos, playerPos)
        local list = fieldFlowers(fpos)
        local n = #list
        if n == 0 then return nil end
        if not state.hideMobs then
            local p = list[flowerCache.index]
            if (playerPos - p).Magnitude <= 4 then
                flowerCache.index = (flowerCache.index % n) + 1
                p = list[flowerCache.index]
            end
            return p
        end
        -- No Mobs: only walk to flowers that are well away from mobs
        local start = flowerCache.index
        for off = 0, n - 1 do
            local idx = ((start - 1 + off) % n) + 1
            local p = list[idx]
            if (playerPos - p).Magnitude > 4 and isPosSafeFromMobs(p, MOB_SAFE_RADIUS) then
                flowerCache.index = idx
                return p
            end
        end
        return nil
    end

    -- ===== coins / tokens (all pickup types) =====
    local VALUABLE_COIN_WORDS = {
        "ticket", "royal", "star", "jelly", "mythic", "event", "festive", "snowflake",
        "gingerbread", "coconut", "stinger", "neon", "pineapple", "bloom", "sprout",
        "magic", "glitter", "moon", "pass", "converter", "smoothie", "extract", "enzyme",
        "glue", "gumdrop", "marshmallow", "bitter", "petal", "wax", "turpentine", "cloud",
        "egg", "dice", "sticker", "fuzz", "bean", "berry", "seed",
    }
    local TOKEN_ROOTS = { "Tokens", "ServerTokens", "Collectibles", "Coins", "FieldTokens" }
    local TOKEN_ROOT_SET = {}
    for _, n in ipairs(TOKEN_ROOTS) do TOKEN_ROOT_SET[string.lower(n)] = true end
    local GENERIC_TOKEN_NAMES = {
        part = true, token = true, hitbox = true, mesh = true, sphere = true,
        ["token part"] = true, root = true, model = true,
    }

    local function isPlayerFolderName(name)
        if not name or name == "" then return false end
        if name == LP.Name or name == tostring(LP.UserId) then return true end
        local ok, plr = pcall(function() return Players:FindFirstChild(name) end)
        return ok and plr ~= nil
    end

    local function isRootishName(name)
        if not name or name == "" then return true end
        local l = string.lower(name)
        if TOKEN_ROOT_SET[l] then return true end
        if l == "ability" or l == "tokens" then return true end
        if l == string.lower(LP.Name) or name == tostring(LP.UserId) then return true end
        local ok, plr = pcall(function() return Players:FindFirstChild(name) end)
        return ok and plr ~= nil
    end

    local function tokenTextFromInstance(inst)
        if not inst then return nil end
        local res = nil
        for _, attr in ipairs({ "Type", "TokenType", "TokenName", "Token", "Kind", "Name" }) do
            local ok, v = pcall(function() return inst:GetAttribute(attr) end)
            if ok and type(v) == "string" and v ~= "" then res = v end
        end
        if res then return res end
        local okK, kids = pcall(function() return inst:GetChildren() end)
        if not okK or not kids then return nil end
        for _, c in ipairs(kids) do
            if c:IsA("StringValue") and c.Value ~= "" then
                local lc = string.lower(c.Name)
                if lc == "type" or lc == "tokentype" or lc == "token" or lc == "kind" or lc == "name" then
                    return c.Value
                end
            end
        end
        return nil
    end

    local function describeToken(part)
        local pieces = {}
        local seen = {}
        local function add(v)
            if type(v) ~= "string" then return end
            v = string.gsub(v, "^%s*(.-)%s*$", "%1")
            if v == "" then return end
            local l = string.lower(v)
            if GENERIC_TOKEN_NAMES[l] or isRootishName(v) then return end
            if seen[l] then return end
            seen[l] = true
            pieces[#pieces + 1] = v
        end
        add(tokenTextFromInstance(part))
        if part.Parent then add(tokenTextFromInstance(part.Parent)) end
        add(part.Name)
        local parent = part.Parent
        local depth = 0
        while parent and parent ~= workspace and depth < 6 do
            add(parent.Name)
            if parent:IsA("Folder") and string.lower(parent.Name) == "ability" then break end
            parent = parent.Parent
            depth = depth + 1
        end
        local label = pieces[1]
        if not label or label == "" then label = "Token" end
        if pieces[2] and #pieces[2] > #label then label = pieces[2] end
        return label, string.lower(table.concat(pieces, " "))
    end

    local function tokenIsValuable(label, joined, isAbility)
        local s = string.lower(tostring(label or "")) .. " " .. tostring(joined or "")
        for _, w in ipairs(VALUABLE_COIN_WORDS) do
            if string.find(s, w, 1, true) then return true end
        end
        if isAbility then return false end
        local l = string.lower(tostring(label or ""))
        if l == "token" or l == "honey" or l == "honey token" or l == "treat" or l == "treat token" then
            return false
        end
        return true
    end

    local coinCache = { at = -1, list = {} }
    -- parts we already tried to collect (or that are already collected) are never touched again
    local coinDone = setmetatable({}, { __mode = "k" })

    local function partTouchable(inst)
        if not inst or coinDone[inst] then return false end
        local ok, ct = pcall(function() return inst.CanTouch end)
        if ok and ct == false then return false end
        return true
    end

    local function scanCoins()
        local out = {}
        local seen = {}
        local fallbackParts = {}
        local rootNames = {}
        local knownRoots = {}
        for _, n in ipairs(TOKEN_ROOTS) do
            rootNames[#rootNames + 1] = n
            knownRoots[string.lower(n)] = true
        end
        local okW, topKids = pcall(function() return workspace:GetChildren() end)
        if okW and topKids then
            for _, ch in ipairs(topKids) do
                local l = string.lower(ch.Name)
                if not knownRoots[l] and (string.find(l, "token", 1, true) or string.find(l, "coin", 1, true) or string.find(l, "collectible", 1, true)) then
                    knownRoots[l] = true
                    rootNames[#rootNames + 1] = ch.Name
                end
            end
        end
        for _, rootName in ipairs(rootNames) do
            local root = workspace:FindFirstChild(rootName)
            if root then
                local stack = { { inst = root, ability = false, depth = 0 } }
                while #stack > 0 do
                    local item = table.remove(stack)
                    local inst = item.inst
                    local skip = false
                    if inst ~= root then
                        if isPlayerFolderName(inst.Name) and inst.Name ~= LP.Name and inst.Name ~= tostring(LP.UserId) then
                            skip = true
                        end
                    end
                    if not skip then
                        local inAbility = item.ability or (inst:IsA("Folder") and string.lower(inst.Name) == "ability")
                        if inst:IsA("BasePart") then
                            fallbackParts[#fallbackParts + 1] = { part = inst, ability = inAbility, rootName = rootName }
                            if partTouchable(inst) and inst:FindFirstChild("TouchInterest") and not seen[inst] then
                                seen[inst] = true
                                local label, joined = describeToken(inst)
                                out[#out + 1] = {
                                    part = inst,
                                    pos = inst.Position,
                                    label = label,
                                    valuable = tokenIsValuable(label, joined, inAbility),
                                    ability = inAbility,
                                    source = rootName,
                                }
                            end
                        end
                        if item.depth < 12 then
                            local okK, kids = pcall(function() return inst:GetChildren() end)
                            if okK and kids then
                                for i = 1, #kids do
                                    local c = kids[i]
                                    if c:IsA("BasePart") or c:IsA("Model") or c:IsA("Folder") or c:IsA("Configuration") then
                                        stack[#stack + 1] = { inst = c, ability = inAbility, depth = item.depth + 1 }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        if #out == 0 then
            -- fallback for builds where token parts carry no TouchInterest
            for _, item in ipairs(fallbackParts) do
                local part = item.part
                if partTouchable(part) and not seen[part] then
                    local p = part.Parent
                    local direct = false
                    if p then
                        if p == workspace or isRootishName(p.Name) or isPlayerFolderName(p.Name) or string.lower(p.Name) == "ability" then
                            direct = true
                        end
                    end
                    if direct then
                        seen[part] = true
                        local label, joined = describeToken(part)
                        out[#out + 1] = {
                            part = part,
                            pos = part.Position,
                            label = label,
                            valuable = tokenIsValuable(label, joined, item.ability),
                            ability = item.ability,
                            source = item.rootName,
                        }
                    end
                end
            end
        end
        return out
    end

    local function getCoins()
        local now = os.clock()
        if now - coinCache.at < 0.25 then return coinCache.list end
        local ok, list = pcall(scanCoins)
        if not ok or type(list) ~= "table" then list = {} end
        local clean = {}
        for _, c in ipairs(list) do
            if c.part and c.part.Parent ~= nil and not coinDone[c.part] then clean[#clean + 1] = c end
        end
        coinCache = { at = now, list = clean }
        return clean
    end

    function R.coinCount(onlyValuable)
        local count = 0
        for _, c in ipairs(getCoins()) do
            if (not onlyValuable) or c.valuable then count = count + 1 end
        end
        return count
    end

    local espFolder = nil
    local espEntries = {}

    local function ensureEspFolder()
        if espFolder and espFolder.Parent then return espFolder end
        espFolder = Instance.new("Folder")
        espFolder.Name = "BeeSwarmESP"
        espFolder.Parent = workspace
        return espFolder
    end

    local function clearEsp()
        for part, entry in pairs(espEntries) do
            for _, o in ipairs(entry.objs) do pcall(function() o:Destroy() end) end
            espEntries[part] = nil
        end
    end

    local function createEspEntry(folder, coin)
        local part = coin.part
        local objs = {}
        local hl = nil
        local okHL, created = pcall(function()
            local h = Instance.new("Highlight")
            h.Name = "CoinESP"
            h.Adornee = part
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.FillTransparency = 0.55
            h.OutlineTransparency = 0.05
            if coin.valuable then
                h.FillColor = Color3.fromRGB(255, 200, 60)
                h.OutlineColor = Color3.fromRGB(255, 240, 160)
            else
                h.FillColor = Color3.fromRGB(80, 190, 255)
                h.OutlineColor = Color3.fromRGB(190, 235, 255)
            end
            h.Parent = folder
            return h
        end)
        if okHL and created then
            hl = created
            objs[#objs + 1] = hl
        else
            local okSB, sb = pcall(function()
                local b = Instance.new("SelectionBox")
                b.Name = "CoinESPSel"
                b.Adornee = part
                b.LineThickness = 0.08
                b.Color3 = coin.valuable and Color3.fromRGB(255, 205, 60) or Color3.fromRGB(90, 200, 255)
                b.Parent = folder
                return b
            end)
            if okSB and sb then
                hl = sb
                objs[#objs + 1] = sb
            end
        end
        local okBB, bb = pcall(function()
            local g = Instance.new("BillboardGui")
            g.Name = "CoinESPLabel"
            g.Adornee = part
            g.AlwaysOnTop = true
            g.Size = UDim2.fromOffset(180, 28)
            g.StudsOffset = Vector3.new(0, 2.4, 0)
            g.MaxDistance = 5000
            g.LightInfluence = 0
            g.Parent = folder
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1
            t.Size = UDim2.fromScale(1, 1)
            t.Font = Enum.Font.GothamBold
            t.TextScaled = true
            t.TextStrokeTransparency = 0.25
            t.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            t.TextColor3 = coin.valuable and Color3.fromRGB(255, 228, 120) or Color3.fromRGB(175, 232, 255)
            t.Text = coin.label
            t.Parent = g
            return { g = g, t = t }
        end)
        if okBB and bb then
            objs[#objs + 1] = bb.g
        end
        return { objs = objs, hl = hl, label = okBB and bb.t or nil }
    end

    task.spawn(function()
        while true do
            pcall(function()
                if not state.espCoins then
                    if next(espEntries) ~= nil then clearEsp() end
                    return
                end
                local char, hrp = getCharacter()
                local cam = workspace.CurrentCamera
                local origin = (cam and cam.CFrame.Position) or (hrp and hrp.Position) or Vector3.new(0, 0, 0)
                local maxDist = math.clamp(tonumber(state.espCoinsDist) or 600, 50, 5000)
                local onlyV = state.espCoinsOnlyValuable == true
                local folder = ensureEspFolder()
                local alive = {}
                for _, coin in ipairs(getCoins()) do
                    local part = coin.part
                    if part and part.Parent and ((not onlyV) or coin.valuable) then
                        local d = (coin.pos - origin).Magnitude
                        if d <= maxDist then
                            alive[part] = true
                            local entry = espEntries[part]
                            if not entry then
                                entry = createEspEntry(folder, coin)
                                espEntries[part] = entry
                            end
                            if entry.label then
                                entry.label.Text = string.format("%s  [%d]", coin.label, math.floor(d + 0.5))
                            end
                        end
                    end
                end
                for part, entry in pairs(espEntries) do
                    if (not alive[part]) or (not part.Parent) then
                        for _, o in ipairs(entry.objs) do pcall(function() o:Destroy() end) end
                        espEntries[part] = nil
                    end
                end
            end)
            task.wait(0.2)
        end
    end)

    local coinBlockedUntil = {}
    local lastCoinAt = 0

    local function coinOnCooldown(part)
        local now = os.clock()
        local untilT = coinBlockedUntil[part]
        if not untilT then return false end
        if now >= untilT then
            coinBlockedUntil[part] = nil
            return false
        end
        return true
    end

    local function chooseCoin(onlyValuable, maxDist, origin, preferValuable, skipAbility)
        local best, bestScore = nil, math.huge
        for _, coin in ipairs(getCoins()) do
            local part = coin.part
            if part and part.Parent and not coinDone[part] and ((not onlyValuable) or coin.valuable) and not coinOnCooldown(part) and (not (skipAbility and coin.ability)) then
                local d = (coin.pos - origin).Magnitude
                if d <= maxDist then
                    local score = d
                    if preferValuable and coin.valuable then score = d * 0.4 end
                    if score < bestScore then
                        best, bestScore = coin, score
                    end
                end
            end
        end
        return best
    end

    local function collectCoin(coin, hrp, hum)
        if not coin or not coin.part or not coin.part.Parent or not hrp or not hrp.Parent then return false end
        local part = coin.part
        if coinDone[part] then return false end
        coinDone[part] = true
        local pos = coin.pos
        local function gone()
            return (not coin.part) or (not coin.part.Parent)
        end
        local function place(p)
            pcall(function()
                hrp.CFrame = CFrame.new(p)
                hrp.AssemblyLinearVelocity = Vector3.zero
            end)
        end
        local dir = Vector3.new(1, 0, 0.35).Unit
        local standPos = Vector3.new(pos.X, pos.Y + 1.2, pos.Z)
        local awayPos = standPos + dir * 2
        for attempt = 1, 2 do
            if gone() then break end
            -- teleport onto the coin
            place(standPos)
            task.wait(0.08)
            if gone() then break end
            -- step 2 studs off the coin
            place(awayPos)
            task.wait(0.08)
            if gone() then break end
            -- run back into the coin
            if hum and hum.Parent and hum.Health > 0 then
                pcall(function() hum:MoveTo(pos) end)
                local runStart = os.clock()
                while (not gone()) and (os.clock() - runStart) < 0.6 do
                    local cur = hrp.Position
                    local d = Vector3.new(cur.X - pos.X, 0, cur.Z - pos.Z).Magnitude
                    if d <= 0.9 then break end
                    task.wait(0.04)
                end
            end
            -- stand in the coin until it disappears
            local waitStart = os.clock()
            while (not gone()) and (os.clock() - waitStart) < 2.5 do
                local cur = hrp.Position
                if (cur - pos).Magnitude > 1.6 then
                    place(standPos)
                end
                task.wait(0.05)
            end
            if gone() then break end
            coinBlockedUntil[coin.part] = os.clock() + 1.5
        end
        if gone() then
            R.coins = (R.coins or 0) + 1
            return true
        end
        if coin.part then coinBlockedUntil[coin.part] = os.clock() + 4 end
        return false
    end

    local function validHivePoint(v)
        if typeof(v) ~= "Vector3" then return false end
        return v.Y > -5000 and math.abs(v.X) < 1000000 and math.abs(v.Z) < 1000000
    end

    local function hiveValueToCF(v)
        local t = typeof(v)
        if t == "CFrame" then
            if validHivePoint(v.Position) then
                return v * CFrame.fromEulerAnglesXYZ(0, 110, 0) + Vector3.new(0, 0, 9)
            end
        elseif t == "Vector3" then
            if validHivePoint(v) then
                return CFrame.new(v + Vector3.new(0, 10, 9))
            end
        end
        return nil
    end

    local function hiveCFof(hive)
        if not hive then return nil end
        local hsp = hive:FindFirstChild("SpawnPos")
        if hsp then
            local ok, hv = pcall(function() return hsp.Value end)
            if ok and hv then
                local cf = hiveValueToCF(hv)
                if cf then return cf end
            end
        end
        local ok3, baseCF = pcall(function()
            if hive:IsA("BasePart") then return hive.CFrame end
            local ok4, pivot = pcall(function() return hive:GetPivot() end)
            if ok4 and pivot then return pivot end
            return nil
        end)
        if ok3 and baseCF then
            return baseCF * CFrame.fromEulerAnglesXYZ(0, 110, 0) + Vector3.new(0, 0, 9)
        end
        return nil
    end

    local function hiveOwnerValue(hive)
        local owner = hive:FindFirstChild("Owner")
        if not owner then owner = hive:FindFirstChild("Owner", true) end
        if owner then
            local ok, v = pcall(function() return owner.Value end)
            if ok and v ~= nil then return v end
        end
        local okA, attr = pcall(function() return hive:GetAttribute("Owner") end)
        if okA and attr ~= nil then return attr end
        return nil
    end

    local function findFreeHive()
        local combs = workspace:FindFirstChild("Honeycombs")
        if not combs then return nil end
        local kids = combs:GetChildren()
        for idx, hive in ipairs(kids) do
            local owner = hiveOwnerValue(hive)
            local free = owner == nil or owner == ""
            if free then
                local id = nil
                local hid = hive:FindFirstChild("HiveID") or hive:FindFirstChild("HiveId")
                if hid then
                    local okI, v = pcall(function() return hid.Value end)
                    if okI then id = v end
                end
                if id == nil then
                    local okA, attr = pcall(function() return hive:GetAttribute("HiveID") end)
                    if okA then id = attr end
                end
                if id == nil then id = idx end
                local cf = hiveCFof(hive)
                return hive, id, cf
            end
        end
        return nil
    end

    local function getHiveTarget()
        -- LP.SpawnPos is often still the (0, -100000, 0) placeholder; never teleport to it
        local sp = LP:FindFirstChild("SpawnPos")
        if sp then
            local ok, v = pcall(function() return sp.Value end)
            if ok and v then
                local cf = hiveValueToCF(v)
                if cf then return cf end
            end
        end
        local combs = workspace:FindFirstChild("Honeycombs")
        if combs then
            local myHiveKey = nil
            local hc = LP:FindFirstChild("Honeycomb") or LP:FindFirstChild("PlayerHive") or LP:FindFirstChild("Hive")
            if hc then
                local okH, hv = pcall(function() return hc.Value end)
                if okH and hv ~= nil then myHiveKey = tostring(hv) end
            end
            local function isMine(hive)
                if myHiveKey and (hive.Name == myHiveKey or tostring(hive:GetAttribute("Owner")) == myHiveKey) then
                    return true
                end
                local owner = hive:FindFirstChild("Owner")
                if not owner then owner = hive:FindFirstChild("Owner", true) end
                if owner then
                    local ok, ov = pcall(function() return owner.Value end)
                    if ok and ov ~= nil then
                        local s = tostring(ov)
                        if ov == LP or s == LP.Name or s == tostring(LP.UserId) then return true end
                    end
                end
                local attrOwner = hive:GetAttribute("Owner")
                if attrOwner ~= nil then
                    local s = tostring(attrOwner)
                    if s == LP.Name or s == tostring(LP.UserId) then return true end
                end
                local lowerName = string.lower(hive.Name)
                local myLower = string.lower(LP.Name)
                if lowerName == myLower or hive.Name == tostring(LP.UserId)
                    or string.find(lowerName, myLower, 1, true) then
                    return true
                end
                return false
            end
            local fallbackHive = nil
            for _, hive in ipairs(combs:GetChildren()) do
                if isMine(hive) then
                    local cf = hiveCFof(hive)
                    if cf then return cf end
                    fallbackHive = hive
                end
            end
            if fallbackHive then
                local ok4, pivot = pcall(function() return fallbackHive:GetPivot() end)
                if ok4 and pivot then
                    return pivot * CFrame.fromEulerAnglesXYZ(0, 110, 0) + Vector3.new(0, 0, 9)
                end
            end
        end
        return nil
    end

    local function teleportTo(target)
        local char, hrp = getCharacter()
        if not char or not hrp then return false, "No character" end
        if typeof(target) == "Vector3" then target = CFrame.new(target) end
        if typeof(target) ~= "CFrame" then return false, "Bad teleport target" end
        local moved = pcall(function()
            hrp.CFrame = target
            hrp.AssemblyLinearVelocity = Vector3.zero
        end)
        if not moved then
            moved = pcall(function() char:PivotTo(target) end)
        end
        if not moved then
            moved = pcall(function()
                hrp.Velocity = Vector3.zero
                hrp.CFrame = target
            end)
        end
        if moved then
            pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
            task.wait(0.12)
            return true
        end
        return false, "Teleport failed"
    end

    local lastClaimAt = 0

    local function ensureHive()
        local target = getHiveTarget()
        if target then return target, nil end
        if os.clock() - lastClaimAt < 2 then return nil, "Waiting for hive" end
        lastClaimAt = os.clock()
        local hive, id, cf = findFreeHive()
        if not hive then return nil, "No free hive" end
        local events = ReplicatedStorage:FindFirstChild("Events")
        local remote = events and events:FindFirstChild("ClaimHive")
        if not remote then
            local okR, r = pcall(function() return ReplicatedStorage.Events.ClaimHive end)
            if okR then remote = r end
        end
        if not remote then return nil, "ClaimHive remote not found" end
        if cf then pcall(function() teleportTo(cf) end) end
        local okFire = pcall(function() remote:FireServer(id) end)
        if not okFire then return nil, "Claim hive failed" end
        task.wait(0.45)
        target = getHiveTarget()
        if target then return target, nil end
        return nil, "Claiming hive"
    end

    function R.teleportField(name)
        local field = nil
        local wantName = name
        if wantName == nil then wantName = state.autoField ~= false and "Auto" or state.farmField end
        if type(wantName) == "string" and string.lower(wantName) == "auto" then
            field = pickAutoField()
        else
            field = getField(wantName)
        end
        if not field then return false, "Field not found" end
        local pos = fieldPosition(field)
        if not pos then return false, "Field position missing" end
        R.fieldPos = pos
        local dest = pos + Vector3.new(0, 3, 0)
        if state.hideMobs then
            local safe = bestMobSafePoint(pos)
            if safe then dest = safe + Vector3.new(0, 3, 0) end
        end
        local ok, err = teleportTo(CFrame.new(dest))
        if ok then
            R.fieldName = field.Name
            if type(wantName) == "string" and string.lower(wantName) == "auto" then
                R.autoFieldLabel = field.Name
            else
                R.autoFieldLabel = nil
            end
        end
        return ok, err
    end

    function R.teleportHive()
        local target, hiveErr = ensureHive()
        if not target then return false, hiveErr or "Hive spawn not found" end
        return teleportTo(target)
    end

    local function getHiveEvent()
        local events = ReplicatedStorage:FindFirstChild("Events")
        return events and events:FindFirstChild("PlayerHiveCommand") or nil
    end

    local function fireToggleHoney()
        local cmd = getHiveEvent()
        if not cmd then return false end
        local ok = pcall(function() cmd:FireServer("ToggleHoneyMaking") end)
        return ok
    end

    local function honeyMakingState()
        local ok, value = pcall(function()
            local pg = LP:FindFirstChild("PlayerGui")
            if not pg then return nil end
            local sg = pg:FindFirstChild("ScreenGui") or pg:FindFirstChild("ScreenGui", true)
            if not sg then return nil end
            local ab = sg:FindFirstChild("ActivateButton") or sg:FindFirstChild("ActivateButton", true)
            if not ab then return nil end
            local tb = ab:FindFirstChild("TextBox") or ab:FindFirstChild("TextBox", true)
            if not tb then return nil end
            local ok2, txt = pcall(function() return tb.Text end)
            if not ok2 or type(txt) ~= "string" then return nil end
            return string.find(txt, "Stop Making Honey", 1, true) ~= nil
        end)
        if ok then return value end
        return nil
    end

    function R.unloadNow()
        local target, hiveErr = ensureHive()
        if not target then return false, hiveErr or "Hive spawn not found" end
        local ok, err = teleportTo(target)
        if not ok then return false, err end
        task.wait(0.25)
        if honeyMakingState() ~= true then fireToggleHoney() end
        return true
    end

    local function getGetsenv()
        local ok, fn = pcall(function() return getsenv end)
        if ok and type(fn) == "function" then return fn end
        return nil
    end

    local envCache = {}
    local lastEquipTry = 0
    local lastActivate = 0
    local protoCollector = nil
    local protoOriginal = nil
    local protoProtectedChar = nil
    local preferOriginal = false
    local cloneTools = setmetatable({}, { __mode = "k" })
    local protoWatchTool, protoWatchSince, protoWatchPollen = nil, 0, 0

    local function toolIsCollector(tool)
        if not tool or not tool:IsA("Tool") then return false end
        return tool:FindFirstChild("ClientScriptMouse", true) ~= nil
            or tool:FindFirstChild("ClickEvent", true) ~= nil
    end

    -- BSS has no owned tools in Backpack on this account; the real collector
    -- template lives in ReplicatedStorage.Collectors.Prototype. It can be
    -- cloned locally, or taken directly if its cloned ClickEvent does not work.
    local function findPrototypeTemplate()
        local collectors = ReplicatedStorage:FindFirstChild("Collectors")
        local proto = nil
        if collectors then
            proto = collectors:FindFirstChild("Prototype")
            if not proto then
                for _, c in ipairs(collectors:GetChildren()) do
                    if c:IsA("Tool") and c:FindFirstChild("ClientScriptMouse", true) then
                        proto = c
                        break
                    end
                end
            end
        end
        if not proto then
            local ok, descs = pcall(function() return ReplicatedStorage:GetDescendants() end)
            if ok then
                for _, d in ipairs(descs) do
                    if d:IsA("Tool") and d:FindFirstChild("ClientScriptMouse", true) then
                        proto = d
                        break
                    end
                end
            end
        end
        return proto
    end

    local function protectOriginalCollector(original, char)
        if not original or protoProtectedChar == char then return end
        protoProtectedChar = char
        local function rescue()
            if original and original.Parent ~= nil then
                local bp = LP:FindFirstChild("Backpack")
                if bp and original.Parent ~= bp then
                    pcall(function() original.Parent = bp end)
                end
            end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then pcall(function() hum.Died:Connect(rescue) end) end
        pcall(function()
            char.AncestryChanged:Connect(function(_, parent)
                if parent == nil then rescue() end
            end)
        end)
    end

    local function getOriginalPrototypeCollector(char, hum)
        local original = protoOriginal
        if not original or not original:IsDescendantOf(game) then
            original = findPrototypeTemplate()
            if original then protoOriginal = original end
        end
        if not original then return nil end
        protectOriginalCollector(original, char)
        if original.Parent ~= char then
            pcall(function() original.Parent = char end)
            if original.Parent ~= char then
                local bp = LP:FindFirstChild("Backpack")
                if bp then
                    pcall(function() original.Parent = bp end)
                    if hum then pcall(function() hum:EquipTool(original) end) end
                end
            end
            task.wait(0.2)
        end
        local sm = original:FindFirstChild("ClientScriptMouse", true)
        if original.Parent == char and sm then
            protoCollector = original
            return original, sm
        end
        return nil
    end

    local function getPrototypeCollector(char, hum)
        if protoCollector and protoCollector.Parent == char then
            local sm = protoCollector:FindFirstChild("ClientScriptMouse", true)
            if sm then return protoCollector, sm end
        end
        if preferOriginal then
            local orig, osm = getOriginalPrototypeCollector(char, hum)
            if orig then
                protoCollector = orig
                return orig, osm
            end
        end
        local okClone, clone = pcall(function()
            local proto = findPrototypeTemplate()
            return proto and proto:Clone() or nil
        end)
        if okClone and clone then
            clone.Name = "BeeSwarmCollector"
            local okParent = pcall(function() clone.Parent = char end)
            if not okParent or clone.Parent ~= char then
                pcall(function()
                    clone.Parent = LP:FindFirstChild("Backpack")
                    if hum then hum:EquipTool(clone) end
                end)
            end
            task.wait(0.2)
            if clone.Parent ~= char and hum then
                pcall(function() hum:EquipTool(clone) end)
                task.wait(0.1)
            end
            local sm = clone:FindFirstChild("ClientScriptMouse", true)
            if clone.Parent == char and sm then
                cloneTools[clone] = true
                protoCollector = clone
                return clone, sm
            end
            pcall(function() clone:Destroy() end)
        end
        local orig, osm = getOriginalPrototypeCollector(char, hum)
        if orig then
            protoCollector = orig
            return orig, osm
        end
        return nil
    end

    local function findCollector()
        local char, hrp, hum = getCharacter()
        if not char then return nil end
        local equipped = char:FindFirstChildOfClass("Tool")
        if equipped and toolIsCollector(equipped) then
            return equipped, equipped:FindFirstChild("ClientScriptMouse", true)
        end
        local now = os.clock()
        if now - lastEquipTry >= 1.0 then
            lastEquipTry = now
            local bp = LP:FindFirstChild("Backpack")
            if bp and hum then
                local pick, pickScore = nil, 0
                for _, tool in ipairs(bp:GetChildren()) do
                    if tool:IsA("Tool") then
                        local score = 0
                        if tool:FindFirstChild("ClientScriptMouse", true) then score = 2
                        elseif tool:FindFirstChild("ClickEvent", true) then score = 1 end
                        if score > pickScore then pick, pickScore = tool, score end
                    end
                end
                if pick then
                    pcall(function() hum:UnequipTools() end)
                    pcall(function() hum:EquipTool(pick) end)
                    local eq = LP.Character and LP.Character:FindFirstChildOfClass("Tool")
                    if eq then
                        return eq, eq:FindFirstChild("ClientScriptMouse", true)
                    end
                end
            end
            local clone, sm = getPrototypeCollector(char, hum)
            if clone then return clone, sm end
        end
        return nil
    end

    local function releaseMouse()
        if collectionMouseDown then
            collectionMouseDown = false
            local ok, fn = pcall(function() return mouse1release end)
            if ok and type(fn) == "function" then pcall(fn) end
        end
    end

    local function refreshMouse()
        if Mouse == nil then pcall(function() Mouse = LP:GetMouse() end) end
        return Mouse
    end

    local function tryCollectStart(scriptMouse)
        if not scriptMouse then return false, "no ClientScriptMouse" end
        local getsenvFn = getGetsenv()
        if not getsenvFn then return false, "no getsenv" end
        local env = envCache[scriptMouse]
        if env == nil then
            local ok, result = pcall(getsenvFn, scriptMouse)
            if ok and type(result) == "table" then
                env = result
                envCache[scriptMouse] = env
            end
        end
        if type(env) ~= "table" then return false, "no script env" end
        local fn = env.collectStart
        if type(fn) ~= "function" then return false, "no collectStart" end
        local mouse = refreshMouse()
        local okCall, callErr = pcall(fn, mouse)
        if not okCall then okCall, callErr = pcall(fn) end
        if not okCall then
            envCache[scriptMouse] = nil
            return false, tostring(callErr)
        end
        return true
    end

    local function collectPulse()
        local tool, scriptMouse = findCollector()
        if not tool then
            if collectionMouseDown then releaseMouse() end
            return false, "No collector tool"
        end
        local okStart, errStart = tryCollectStart(scriptMouse)
        if okStart then
            if cloneTools[tool] then
                local pollen = R.getPollen() or 0
                local now = os.clock()
                if protoWatchTool ~= tool then
                    protoWatchTool, protoWatchSince, protoWatchPollen = tool, now, pollen
                elseif now - protoWatchSince >= 2.0 then
                    if pollen <= protoWatchPollen + 0.5 then
                        -- cloned ClickEvent does not reach the server: use the original template
                        preferOriginal = true
                        pcall(function() tool:Destroy() end)
                        protoCollector = nil
                        cloneTools[tool] = nil
                        protoWatchTool = nil
                        local char, hrp, hum = getCharacter()
                        if char then
                            local orig = getOriginalPrototypeCollector(char, hum)
                            if orig then
                                if collectionMouseDown then releaseMouse() end
                                return true
                            end
                        end
                    else
                        protoWatchTool, protoWatchSince, protoWatchPollen = tool, now, pollen
                    end
                end
            else
                protoWatchTool = nil
            end
            if collectionMouseDown then releaseMouse() end
            return true
        end
        if cloneTools[tool] then
            -- clone cannot start collecting: switch to the original Prototype
            preferOriginal = true
            pcall(function() tool:Destroy() end)
            protoCollector = nil
            cloneTools[tool] = nil
            protoWatchTool = nil
            local char, hrp, hum = getCharacter()
            if char then
                local orig, osm = getOriginalPrototypeCollector(char, hum)
                if orig and osm then
                    local ok2, err2 = tryCollectStart(osm)
                    if ok2 then
                        if collectionMouseDown then releaseMouse() end
                        return true
                    end
                    errStart = err2
                end
            end
        end
        -- fallback for executors without getsenv: hold left mouse while the menu is hidden
        local menu = nil
        pcall(function()
            if type(getgenv) == "function" then
                local g = getgenv()
                if type(g) == "table" then menu = g.BeeSwarmMenu end
            end
        end)
        local menuOpen = false
        if menu and type(menu.isOpen) == "function" then pcall(function() menuOpen = menu.isOpen() end) end
        if menuOpen then
            if collectionMouseDown then releaseMouse() end
            return false, "Close menu to click (" .. tostring(errStart) .. ")"
        end
        local pressed = false
        if not collectionMouseDown then
            local ok, fn = pcall(function() return mouse1press end)
            if ok and type(fn) == "function" then
                local okPress = pcall(fn)
                collectionMouseDown = okPress
                pressed = okPress
            end
        else
            pressed = true
        end
        local now = os.clock()
        if pressed and now - lastActivate >= 0.35 then
            lastActivate = now
            pcall(function() tool:Activate() end)
        end
        if pressed then return true end
        return false, "Cannot click: " .. tostring(errStart or "no mouse1press")
    end

    local function waitAuto(seconds)
        local t = 0
        while t < seconds do
            if not state.autoFarm then return false end
            local step = math.min(0.1, seconds - t)
            task.wait(step)
            t = t + step
        end
        return state.autoFarm == true
    end

    local function runUnload()
        R.mode = "unload"
        releaseMouse()
        local target, hiveErr = ensureHive()
        if not target then
            R.lastError = hiveErr or "Hive spawn not found"
            return
        end
        local hpos = target.Position
        local char, hrp = getCharacter()
        if not char or not hrp then R.lastError = "No character" return end
        if (hrp.Position - hpos).Magnitude > 14 then
            local ok, err = teleportTo(target)
            if not ok then R.lastError = err or "Hive teleport failed" return end
        end
        local timeout = math.clamp(tonumber(state.unloadTimeout) or 15, 3, 60)
        local started = os.clock()
        local lastFire = 0
        local lastPollen = -1
        local cmd = getHiveEvent()
        if not cmd then R.lastError = "Hive command not found" return end
        -- share of the pollen that was in the bag at the start of unloading that must be converted
        local startPollen = R.getPollen() or 0
        local minUnload = math.clamp(tonumber(state.unloadMin) or 50, 0, 100)
        local targetLeft = startPollen * (1 - minUnload / 100)
        if minUnload >= 100 then targetLeft = 0 end
        if targetLeft < 0 then targetLeft = 0 end
        R.unloadTarget = targetLeft
        while state.autoFarm and (os.clock() - started) <= timeout do
            local curChar, curHrp = getCharacter()
            if not curChar or not curHrp then
                R.lastError = "No character"
                releaseMouse()
                return
            end
            if (curHrp.Position - hpos).Magnitude > 14 then
                local okMove, moveErr = teleportTo(target)
                if not okMove then
                    R.lastError = moveErr or "Hive teleport failed"
                    return
                end
            end
            local pollen = R.getPollen() or 0
            if pollen <= targetLeft + 0.5 then break end
            local now = os.clock()
            if lastPollen < 0 or pollen < lastPollen - 0.5 then
                lastPollen = pollen
            end
            local guiState = honeyMakingState()
            local shouldFire = false
            if lastFire == 0 then
                shouldFire = guiState ~= true
            elseif guiState == false then
                shouldFire = (now - lastFire) >= 1.0
            elseif guiState == nil then
                shouldFire = (pollen >= lastPollen - 0.5) and (now - lastFire) >= 3.0
                if shouldFire then lastPollen = pollen end
            end
            if shouldFire then
                pcall(function() cmd:FireServer("ToggleHoneyMaking") end)
                lastFire = now
                lastPollen = pollen
            end
            task.wait(0.15)
        end
        if not state.autoFarm then return end
        local finalPollen = R.getPollen() or 0
        if finalPollen > targetLeft + 1 then
            R.pendingUnload = true
            R.lastError = "Unload timeout"
        else
            R.pendingUnload = false
            R.unloadTarget = targetLeft
            R.lastError = nil
        end
        local delay = math.clamp(tonumber(state.unloadDelay) or 6, 0, 30)
        if delay > 0 then waitAuto(delay) end
        if state.autoFarm then R.unloads = R.unloads + 1 end
    end

    task.spawn(function()
        pcall(function() if not game:IsLoaded() then game.Loaded:Wait() end end)
        task.wait(0.5)
        while true do
            local ok, err = pcall(function()
                local farming = state.autoFarm == true
                local hunting = state.farmCoins == true
                if not farming and not hunting then
                    if R.mode ~= "idle" then
                        R.mode = "idle"
                        R.fieldName = nil
                        R.coinTarget = nil
                        R.pendingUnload = false
                        R.fieldPos = nil
                        releaseMouse()
                    end
                    return
                end
                local char, hrp, hum = getCharacter()
                if not char then
                    R.mode = "wait"
                    R.lastError = "Waiting for character"
                    releaseMouse()
                    return
                end

                if hunting then
                    R.mode = "coins"
                    local maxDist = math.clamp(tonumber(state.coinsFarmDist) or 2000, 50, 10000)
                    local targetCoin = chooseCoin(state.coinsOnlyValuable == true, maxDist, hrp.Position, false)
                    if targetCoin then
                        R.lastError = nil
                        R.coinTarget = targetCoin.label
                        releaseMouse()
                        collectCoin(targetCoin, hrp, hum)
                        task.wait(0.04)
                        return
                    else
                        R.coinTarget = nil
                        if not farming then
                            R.lastError = "No coins in range"
                            return
                        end
                    end
                end

                if not farming then
                    R.fieldPos = nil
                    return
                end

                local hiveTarget, hiveErr = ensureHive()
                if not hiveTarget then
                    R.mode = "wait"
                    R.lastError = hiveErr or "No hive"
                    releaseMouse()
                    return
                end

                local field = nil
                local fieldAuto = state.autoField ~= false
                    or string.lower(tostring(state.farmField or "")) == "auto"
                if fieldAuto then
                    field = pickAutoField()
                    if field then R.autoFieldLabel = field.Name end
                end
                if not field then
                    field = getField(state.farmField)
                    R.autoFieldLabel = nil
                end
                if not field then
                    R.mode = "wait"
                    R.lastError = "Field not found"
                    releaseMouse()
                    return
                end
                local fpos = fieldPosition(field)
                if not fpos then
                    R.mode = "wait"
                    R.lastError = "Field position missing"
                    return
                end
                R.fieldName = field.Name
                R.fieldPos = fpos
                R.lastError = nil

                local pollen = R.getPollen() or 0
                local cap = R.getCapacity()
                local threshold = math.clamp(tonumber(state.unloadAt) or 100, 5, 100)
                local full = false
                if cap and cap > 0 then
                    local pct = (pollen / cap) * 100
                    full = pct >= threshold or pollen >= (cap - 1)
                else
                    R.lastError = "Capacity not found"
                end

                if full then
                    R.coinTarget = nil
                    R.fieldPos = nil
                    runUnload()
                    if state.autoFarm then R.mode = "idle" end
                    return
                end

                -- finish an incomplete unload before farming again; once it is done,
                -- farm normally up to Unload at again (even if Min unload is 100%)
                if R.pendingUnload then
                    local left = R.unloadTarget or 0
                    if pollen > left + 1 then
                        R.coinTarget = nil
                        R.fieldPos = nil
                        runUnload()
                        if state.autoFarm then R.mode = "idle" end
                        return
                    end
                    R.pendingUnload = false
                end

                local enterRange = state.hideMobs and 95 or 60
                if (hrp.Position - fpos).Magnitude > enterRange then
                    R.mode = "moving"
                    local dest = fpos + Vector3.new(0, 3, 0)
                    if state.hideMobs then
                        local safe = bestMobSafePoint(fpos)
                        if safe then dest = safe + Vector3.new(0, 3, 0) end
                    end
                    teleportTo(CFrame.new(dest))
                    task.wait(0.15)
                    return
                end

                R.mode = "farm"
                local collecting, collectErr = collectPulse()
                if collecting then
                    R.lastError = nil
                    local flowerPos = currentFlowerTarget(fpos, hrp.Position)
                    if flowerPos and hum then
                        if state.hideMobs and hrp then
                            local pos = hrp.Position
                            local pathUnsafe = pathBlockedByMobs(pos, flowerPos, MOB_SAFE_RADIUS - 6)
                            if (pos - flowerPos).Magnitude > 30 or pathUnsafe then
                                -- teleport straight over mobs instead of walking through them
                                pcall(function()
                                    hrp.CFrame = CFrame.new(flowerPos + Vector3.new(0, 3, 0))
                                    hrp.AssemblyLinearVelocity = Vector3.zero
                                end)
                            else
                                pcall(function() hum:MoveTo(flowerPos) end)
                            end
                        else
                            pcall(function() hum:MoveTo(flowerPos) end)
                        end
                    elseif state.hideMobs then
                        R.lastError = "No safe flower near mobs"
                        escapeMobsIfNeeded()
                    end
                else
                    R.lastError = collectErr or "Collector not working"
                end
                task.wait(0.08)
            end)
            if not ok then
                R.lastError = tostring(err)
                releaseMouse()
                task.wait(0.4)
            end
            task.wait(0.05)
        end
    end)

    -- anti AFK: answer Roblox idle events with a virtual input
    pcall(function()
        local vu = game:GetService("VirtualUser")
        LP.Idled:Connect(function()
            if not state.antiAfk then return end
            pcall(function()
                vu:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
                task.wait(0.5)
                vu:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
            end)
        end)
    end)

    -- player + lighting helpers
    task.spawn(function()
        while true do
            pcall(function()
                local char, hrp, hum = getCharacter()
                if hum then
                    local speed = math.clamp(tonumber(state.walkSpeedValue) or 32, 16, 200)
                    if state.walkSpeed then
                        if speedHum ~= hum then
                            speedHum = hum
                            speedSaved = hum.WalkSpeed
                        end
                        if hum.WalkSpeed ~= speed then hum.WalkSpeed = speed end
                    elseif speedHum then
                        if speedHum == hum and speedSaved then hum.WalkSpeed = speedSaved end
                        speedHum, speedSaved = nil, nil
                    end
                    local jump = math.clamp(tonumber(state.jumpPowerValue) or 70, 0, 500)
                    if state.jumpPower then
                        if jumpHum ~= hum then
                            jumpHum = hum
                            jumpSaved = hum.JumpPower
                            jumpUseSaved = hum.UseJumpPower
                        end
                        if not hum.UseJumpPower then hum.UseJumpPower = true end
                        if hum.JumpPower ~= jump then hum.JumpPower = jump end
                    elseif jumpHum then
                        if jumpHum == hum then
                            if jumpSaved then hum.JumpPower = jumpSaved end
                            if jumpUseSaved ~= nil then hum.UseJumpPower = jumpUseSaved end
                        end
                        jumpHum, jumpSaved, jumpUseSaved = nil, nil, nil
                    end
                end

                local cam = workspace.CurrentCamera
                local fov = tonumber(state.camFov)
                if cam and fov and math.abs(cam.FieldOfView - fov) > 0.1 then
                    cam.FieldOfView = fov
                end

                if state.fullbright then
                    if not lightSaved then
                        lightSaved = {
                            brightness = Lighting.Brightness,
                            ambient = Lighting.Ambient,
                            outdoor = Lighting.OutdoorAmbient,
                            shadows = Lighting.GlobalShadows,
                            diffuse = Lighting.EnvironmentDiffuseScale,
                            specular = Lighting.EnvironmentSpecularScale,
                        }
                        Lighting.Brightness = 2
                        Lighting.Ambient = Color3.fromRGB(178, 178, 178)
                        Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
                        Lighting.GlobalShadows = false
                        Lighting.EnvironmentDiffuseScale = 1
                        Lighting.EnvironmentSpecularScale = 1
                    end
                elseif lightSaved then
                    Lighting.Brightness = lightSaved.brightness
                    Lighting.Ambient = lightSaved.ambient
                    Lighting.OutdoorAmbient = lightSaved.outdoor
                    Lighting.GlobalShadows = lightSaved.shadows
                    Lighting.EnvironmentDiffuseScale = lightSaved.diffuse
                    Lighting.EnvironmentSpecularScale = lightSaved.specular
                    lightSaved = nil
                end

                if state.noFog then
                    if not fogSaved then
                        fogSaved = { endDist = Lighting.FogEnd, startDist = Lighting.FogStart }
                        Lighting.FogEnd = 1e6
                    end
                elseif fogSaved then
                    Lighting.FogEnd = fogSaved.endDist
                    Lighting.FogStart = fogSaved.startDist
                    fogSaved = nil
                end

                processMobs()
            end)
            task.wait(0.15)
        end
    end)

    return R
end)()

pcall(function()
    if type(getgenv) == "function" then
        getgenv().BeeSwarmRuntime = BSS_RT
    end
end)
_G.BeeSwarmRuntime = BSS_RT
