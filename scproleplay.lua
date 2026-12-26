
local VERSION = "2.7.1"

--==============================================================
-- executor API + safe file API fallbacks (used by the embedded menu)
--==============================================================
local DIRECT_API = {
    getgenv = function() return getgenv end,
    gethui = function() return gethui end,
    protect_gui = function() return rawget(_G, "protect_gui") end,
    protectgui = function() return rawget(_G, "protectgui") end,
    getrawmetatable = function() return getrawmetatable end,
    hookmetamethod = function() return hookmetamethod end,
    setreadonly = function() return setreadonly end,
    getnamecallmethod = function() return getnamecallmethod end,
    checkcaller = function() return checkcaller end,
    newcclosure = function() return newcclosure end,
    syn = function() return rawget(_G, "syn") end,
    writefile = function() return writefile end,
    readfile = function() return readfile end,
    isfile = function() return isfile end,
    isfolder = function() return isfolder end,
    makefolder = function() return makefolder end,
    listfiles = function() return listfiles end,
    delfile = function() return delfile end,
    sethiddenproperty = function() return sethiddenproperty end,
}
local function getApi(name)
    local ok, genv = pcall(function()
        if type(getgenv) == "function" then return getgenv() end
        return nil
    end)
    if ok and type(genv) == "table" and genv[name] ~= nil then return genv[name] end
    local ok2, value = pcall(function() return _G[name] end)
    if ok2 and value ~= nil then return value end
    local direct = DIRECT_API[name]
    if type(direct) == "function" then
        local ok3, result = pcall(direct)
        if ok3 and result ~= nil then return result end
    end
    return nil
end

local function apiOr(name, fallback)
    local fn = getApi(name)
    if type(fn) ~= "function" then return fallback end
    return function(...) return fn(...) end
end

local function rnd(n)
    local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    local out = {}
    for i = 1, (n or 12) do
        local idx = math.random(1, #chars)
        out[i] = chars:sub(idx, idx)
    end
    return table.concat(out)
end

local GENV = _G
do
    local fn = getApi("getgenv")
    if type(fn) == "function" then
        local ok, g = pcall(fn)
        if ok and type(g) == "table" then GENV = g end
    end
end
if type(GENV.BysterFX) == "table" and type(GENV.BysterFX.stop) == "function" then
    pcall(GENV.BysterFX.stop)
    GENV.BysterFX = nil
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local LP = Players.LocalPlayer

local sin, cos, pi = math.sin, math.cos, math.pi
local clock = os.clock
local function log(msg) pcall(print, "[BysterFX] " .. tostring(msg)) end
local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end
local function lerp(a, b, t) return a + (b - a) * t end
local function lerpColor(a, b, t)
    return Color3.new(lerp(a.R, b.R, t), lerp(a.G, b.G, t), lerp(a.B, b.B, t))
end
local function hsvTable(c)
    local h, s, v = c:ToHSV()
    return { h, s, v, 0, false }
end

--==============================================================
-- variants / sounds / tracer colors / config
--==============================================================
local VARIANTS = {
    { name = "Astral", a = Color3.fromRGB(120, 220, 255), b = Color3.fromRGB(225, 245, 255),
      glyphs = { "✦", "✧", "✶", "✹", "❂", "✵" }, star = 6, discStyle = "halo" },
    { name = "Inferno", a = Color3.fromRGB(255, 95, 40), b = Color3.fromRGB(255, 200, 95),
      glyphs = { "✹", "✺", "✸", "✷", "✶", "❂" }, star = 7, discStyle = "pulse" },
    { name = "Frost", a = Color3.fromRGB(110, 200, 255), b = Color3.fromRGB(225, 248, 255),
      glyphs = { "❄", "✻", "✼", "✽", "✦", "✧" }, star = 7, discStyle = "rings" },
    { name = "Void", a = Color3.fromRGB(155, 85, 255), b = Color3.fromRGB(225, 175, 255),
      glyphs = { "★", "☆", "✦", "✧", "❖", "◈" }, star = 8, discStyle = "star" },
    { name = "Runic", a = Color3.fromRGB(255, 200, 90), b = Color3.fromRGB(255, 242, 180),
      glyphs = { "✠", "✣", "✚", "✟", "✦", "✧", "❖", "◆" }, star = 9, discStyle = "rune" },
    { name = "Blood", a = Color3.fromRGB(255, 40, 60), b = Color3.fromRGB(255, 125, 135),
      glyphs = { "☠", "✠", "✣", "✚", "✟", "✹" }, star = 6, discStyle = "orbit" },
    { name = "Cyber", a = Color3.fromRGB(0, 255, 200), b = Color3.fromRGB(255, 85, 225),
      glyphs = { "◈", "◆", "◇", "◎", "●", "⬡" }, star = 5, discStyle = "tech" },
    { name = "Solar", a = Color3.fromRGB(255, 210, 90), b = Color3.fromRGB(255, 250, 225),
      glyphs = { "☀", "☼", "✦", "✵", "✴", "✳" }, star = 9, discStyle = "sun" },
    { name = "Sakura", a = Color3.fromRGB(255, 120, 185), b = Color3.fromRGB(255, 215, 240),
      glyphs = { "✿", "❀", "✾", "✽", "✦", "✧" }, star = 6, discStyle = "bloom" },
    { name = "Nebula", a = Color3.fromRGB(185, 105, 255), b = Color3.fromRGB(255, 140, 220),
      glyphs = { "✵", "✶", "✷", "✸", "✹", "❂" }, star = 8, discStyle = "vortex" },
    { name = "Neon Pulse", a = Color3.fromRGB(80, 245, 255), b = Color3.fromRGB(255, 110, 230),
      glyphs = { "✦", "✧", "✶", "✷", "◈", "❂" }, star = 6, discStyle = "pulse" },
    { name = "Holo Grid", a = Color3.fromRGB(90, 220, 255), b = Color3.fromRGB(150, 255, 235),
      glyphs = { "◈", "◆", "◇", "◎", "●", "⬡" }, star = 8, discStyle = "grid" },
    { name = "Hex Core", a = Color3.fromRGB(255, 140, 60), b = Color3.fromRGB(255, 230, 140),
      glyphs = { "⬡", "⬢", "✦", "✧", "✶", "✵" }, star = 6, discStyle = "halo" },
    { name = "Prism", a = Color3.fromRGB(255, 120, 220), b = Color3.fromRGB(120, 240, 255),
      glyphs = { "◆", "◇", "✦", "✧", "✶", "✷" }, star = 7, discStyle = "rings" },
    { name = "Galaxy", a = Color3.fromRGB(120, 130, 255), b = Color3.fromRGB(220, 160, 255),
      glyphs = { "✵", "✶", "✷", "✸", "✹", "❂" }, star = 9, discStyle = "vortex" },
    { name = "Starlight", a = Color3.fromRGB(255, 245, 220), b = Color3.fromRGB(255, 215, 140),
      glyphs = { "★", "☆", "✦", "✧", "✶", "✵" }, star = 8, discStyle = "star" },
    { name = "Crimson Rune", a = Color3.fromRGB(255, 55, 85), b = Color3.fromRGB(255, 190, 120),
      glyphs = { "✠", "✣", "✚", "✟", "✦", "❖" }, star = 7, discStyle = "rune" },
    { name = "Aqua Tide", a = Color3.fromRGB(70, 235, 200), b = Color3.fromRGB(180, 255, 245),
      glyphs = { "◈", "◎", "✦", "✧", "✶", "✵" }, star = 6, discStyle = "orbit" },
    { name = "Minimal", a = Color3.fromRGB(235, 240, 255), b = Color3.fromRGB(255, 255, 255),
      glyphs = { "✦", "✧", "·", "✶", "✵", "❂" }, star = 4, discStyle = "clean" },
}

-- Layered metallic "tung": every hit plays 3-4 pitched copies of built-in
-- client sounds (rbxasset:// ships with the client, zero load delay), slightly
-- detuned/delayed so it clanks like struck metal; each layer stops early so
-- auto fire stays a clean tung-tung-tung.
local SND_PING = "rbxasset://sounds/electronicpingshort.wav"
local SND_THUD = "rbxasset://sounds/hit.wav"
local SND_CLICK = "rbxasset://sounds/SWITCH3.wav"
local SND_BALLOON = "rbxassetid://9113263649"
local SND_BOINK = "rbxassetid://9113537815"
-- Short only: every layer is cut within ~0.25 s and low/bassy presets are gone.
local SOUND_LIST = {
    { name = "Tung Mid", layers = {
        { id = SND_PING, pitch = 0.74, vol = 1.00, delay = 0.000, stop = 0.18 },
        { id = SND_PING, pitch = 1.02, vol = 0.42, delay = 0.006, stop = 0.13 },
        { id = SND_PING, pitch = 1.46, vol = 0.20, delay = 0.010, stop = 0.09 },
    } },
    { name = "Tung Sharp", layers = {
        { id = SND_PING, pitch = 0.86, vol = 1.00, delay = 0.000, stop = 0.15 },
        { id = SND_PING, pitch = 1.24, vol = 0.38, delay = 0.005, stop = 0.11 },
        { id = SND_CLICK, pitch = 0.85, vol = 0.30, delay = 0.000, stop = 0.05 },
        { id = SND_PING, pitch = 1.90, vol = 0.12, delay = 0.012, stop = 0.07 },
    } },
    { name = "Tung Bright", layers = {
        { id = SND_PING, pitch = 0.92, vol = 0.95, delay = 0.000, stop = 0.15 },
        { id = SND_PING, pitch = 1.42, vol = 0.55, delay = 0.005, stop = 0.12 },
        { id = SND_CLICK, pitch = 1.02, vol = 0.34, delay = 0.000, stop = 0.05 },
        { id = SND_PING, pitch = 2.05, vol = 0.18, delay = 0.010, stop = 0.08 },
    } },
    { name = "Tung Crisp", layers = {
        { id = SND_PING, pitch = 0.96, vol = 0.90, delay = 0.000, stop = 0.13 },
        { id = SND_CLICK, pitch = 0.95, vol = 0.40, delay = 0.000, stop = 0.045 },
        { id = SND_PING, pitch = 1.55, vol = 0.42, delay = 0.005, stop = 0.10 },
        { id = SND_THUD, pitch = 1.60, vol = 0.16, delay = 0.002, stop = 0.05 },
    } },
    { name = "Tung Double", layers = {
        { id = SND_PING, pitch = 0.84, vol = 0.95, delay = 0.000, stop = 0.15 },
        { id = SND_PING, pitch = 0.96, vol = 0.70, delay = 0.036, stop = 0.12 },
        { id = SND_PING, pitch = 1.32, vol = 0.35, delay = 0.006, stop = 0.11 },
        { id = SND_CLICK, pitch = 0.85, vol = 0.22, delay = 0.000, stop = 0.05 },
    } },
    { name = "Balloon Pop", layers = {
        { id = SND_BALLOON, pitch = 1.00, vol = 0.95, delay = 0.000, stop = 0.25 },
    } },
    { name = "Boink", layers = {
        { id = SND_BOINK, pitch = 1.05, vol = 0.90, delay = 0.000, stop = 0.26 },
        { id = SND_BOINK, pitch = 1.35, vol = 0.30, delay = 0.018, stop = 0.20 },
    } },
}

local JUMP_SHAPES = {
    { id = "ring", name = "Circle" },
    { id = "diamond", name = "Diamond" },
    { id = "square", name = "Square" },
    { id = "triangle", name = "Triangle" },
    { id = "hex", name = "Hexagon" },
    { id = "star", name = "Star" },
}

local TRACER_COLORS = {
    { name = "Neon Cyan",    color = Color3.fromRGB(125, 240, 255) },
    { name = "Plasma Pink",  color = Color3.fromRGB(255, 145, 220) },
    { name = "Solar Gold",   color = Color3.fromRGB(255, 225, 135) },
    { name = "Lunar White",  color = Color3.fromRGB(245, 248, 255) },
    { name = "Toxic Lime",   color = Color3.fromRGB(165, 255, 150) },
    { name = "Ultra Violet", color = Color3.fromRGB(185, 140, 255) },
    { name = "Blood Orange", color = Color3.fromRGB(255, 130, 95) },
    { name = "Aurora Mint",  color = Color3.fromRGB(150, 255, 225) },
    { name = "Cotton Candy", color = Color3.fromRGB(255, 175, 230) },
    { name = "Amber",        color = Color3.fromRGB(255, 195, 115) },
}

local DEFAULT_CHAMS_COLOR = Color3.fromRGB(255, 144, 179)
local DEFAULT_HAT_COLOR = Color3.fromRGB(255, 144, 179)
local ACID_TINT = Color3.fromRGB(190, 255, 60)
local ACID_AMBIENT = Color3.fromRGB(120, 170, 50)
local ACID_OUTDOOR = Color3.fromRGB(160, 205, 70)

local Config = {
    circle = {
        on = true, variant = 9, platform = 3, position = 1,
        rainbow = false, customColor = false, color = DEFAULT_CHAMS_COLOR,
        glow = true, radius = 3, speed = 1.2, symbols = true,
        thickness = 8, hz = 30, transparency = 0.35, walkDelay = 0.0, tilt = true,
        smoke = true, smokeRate = 20, smokeLife = 1.4, smokeSize = 2.0,
        smokeRise = 2.0, smokeOpacity = 0.55,
    },
    hit = { on = true, index = 1, volume = 3.0, range = 350, requireFire = false },
    tracer = {
        on = true, colorIndex = 1, customColor = Color3.fromRGB(125, 240, 255), useCustom = false,
        life = 0.65, thickness = 3.2,
    },
    chams = {
        on = true, color = DEFAULT_CHAMS_COLOR, outline = 1.0, fill = 0.12,
        alwaysOnTop = true, rainbow = false,
    },
    hat = {
        on = true, color = DEFAULT_HAT_COLOR, rainbow = false, glow = true, stripes = true,
        transparency = 0.22, size = 1.0, height = 0.55, spin = 0.7, bands = 96,
    },
    camera = {
        fovOn = true, fov = 90,
        spinbot = false, spinbotSpeed = 1800,
    },
    jumpCircle = {
        on = true, color = Color3.fromRGB(255, 144, 179),
        shape = "ring",
        startRadius = 0.25, maxRadius = 7.5, expandTime = 0.6,
        opacity = 0.95, glow = 0.65, thickness = 6,
    },
    world = {
        on = true,
        brightness = -0.025, contrast = 0.12, saturation = -0.18,
        bloom = true, bloomIntensity = 0.45, bloomSpread = 22, bloomThreshold = 1.05,
        softness = 0.35,
        color = ACID_TINT, tintStrength = 0.78,
        ambientOn = true, ambient = ACID_AMBIENT,
        outdoorOn = true, outdoor = ACID_OUTDOOR,
        nebula = true, nebulaPalette = 1, nebulaStars = 3000,
        fogOn = true, fogColor = Color3.fromRGB(160, 205, 100),
        fogStart = 40, fogEnd = 500,
    },
    aura = {
        on = true, rainbow = false, color = Color3.fromRGB(255, 180, 215),
        rate = 8, life = 1.1, size = 0.5, speed = 1.0, height = 0.4,
    },
    playerSmoke = {
        on = true, style = 1, range = 450, rate = 12, life = 2.4, size = 3.2,
        rise = 3.2, spread = 20, opacity = 0.55, height = 0.4,
        color = Color3.fromRGB(255, 205, 235), rainbow = false,
    },
    aim = {
        silent = false, fovPx = 200, showFov = true, wallCheck = true, teamCheck = true,
        includeNPCs = false, raySpoof = true, indicator = true,
        targetPart = "Auto", hitChance = 100, headChance = 100, torsoChance = 100,
        rootChance = 100, maxDistance = 900, targetSCPs = false, autoReload = false,
    },
    movement = {
        speedOn = false, speed = 44, noclip = false, antiAfk = true, spoof = true,
        speedHack = false, speedMult = 15, antiSlowdown = false,
        fly = false, flySpeed = 35,
        fling = false, flingV2 = false, flingPower = 300, flingRadius = 7,
    },
    esp = {
        esp = false, boxes = true, tracers = true, team = true, flower = true,
        espTeamCheck = false, espMaxDistance = 900, espSpin = 90,
        chams = false, chamsWalls = true,
    },
    worldExtra = { fullbright = false, noFog = false, camFovOn = false, camFov = 70 },
    scpEsp = { on = false, names = true },
    weapon = {
        on = false, skinName = "Obsidian", material = "Default",
        tintOn = false, tint = "White", rainbow = false, rainbowSpeed = 1,
    },
    extras = {
        antiNameTag = false, fallReducer = false,
        autoBuy = false, autoBuyItem = "M9", autoHatch = false,
        interactHack = false, interactPrompt = false,
    },
    cosmetics = {
        cageSkin = "Default", crateSkin = "Default", bagSkin = "Default",
        backItem = "None", backHideHair = false, backHideClothes = false,
        customBackId = "", customBackUrl = "",
        killFxMaster = false, killEffect = "None", killFxSelf = false, killFxOthers = false,
        c4Effect = "None", c4OnDeath = false,
        auraEnabled = false, auraParticle = "angel", auraColor = "White",
        auraTextureId = "", auraTextureUrl = "",
    },
    hud = {
        enabled = true, arrayList = false, keybinds = false,
        killFeed = false, targetHUD = false, keystrokes = false,
        animate = true, theme = "BysterHub",
    },
    watermark = {
        on = true, opacity = 1, glow = true, speed = 1.6,
        accent = Color3.fromRGB(156, 86, 255), secondary = Color3.fromRGB(214, 178, 255),
        px = 0, py = 12,
    },
}

local diag = { root = false, proj = 0, lines = 0, shots = 0, hits = 0, drops = 0, kicks = 0, err = "" }

--==============================================================
-- UI parents / protect
--==============================================================
local function protectGui(gui)
    local syn = getApi("syn")
    if type(syn) == "table" and type(syn.protect_gui) == "function" then
        if pcall(syn.protect_gui, gui) then return true end
    end
    for _, name in ipairs({ "protect_gui", "protectgui" }) do
        local fn = getApi(name)
        if type(fn) == "function" and pcall(fn, gui) then return true end
    end
    return false
end

local function uiParents()
    local list, seen = {}, {}
    local function add(p)
        if p and not seen[p] then seen[p] = true; list[#list + 1] = p end
    end
    local gethuiFn = getApi("gethui")
    if type(gethuiFn) == "function" then
        local ok, h = pcall(gethuiFn)
        if ok then add(h) end
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok then add(cg) end
    if LP then
        local ok2, pg = pcall(function() return LP:FindFirstChildOfClass("PlayerGui") end)
        if ok2 then add(pg) end
    end
    return list
end

--==============================================================
-- Frame renderer (no Drawing library required)
--==============================================================
local overlay = nil
local function newScreenGui(order)
    for _, parent in ipairs(uiParents()) do
        local ok, gui = pcall(function()
            local g = Instance.new("ScreenGui")
            g.Name = rnd(14)
            g.ResetOnSpawn = false
            g.IgnoreGuiInset = true
            g.DisplayOrder = order or 2147482000
            g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            g.Parent = parent
            return g
        end)
        if ok and gui and gui.Parent == parent then
            protectGui(gui)
            return gui
        end
        if ok and gui then pcall(function() gui:Destroy() end) end
    end
    return nil
end

local function ensureOverlay()
    if overlay and overlay.Parent then return overlay end
    overlay = newScreenGui(2147482000)
    return overlay
end

local function makeLine(thickness)
    local parent = ensureOverlay()
    if not parent then return nil end
    local ok, f = pcall(function()
        local fr = Instance.new("Frame")
        fr.AnchorPoint = Vector2.new(0.5, 0.5)
        fr.BorderSizePixel = 0
        fr.BackgroundColor3 = Color3.new(1, 1, 1)
        fr.ZIndex = 2
        fr.Visible = false
        fr.Parent = parent
        return fr
    end)
    if not ok or not f then return nil end
    return { f = f, w = thickness or 1 }
end

local function lineSet(h, a, b, color, alpha, thick)
    if not h or not h.f then return end
    local dx, dy = b.X - a.X, b.Y - a.Y
    local len = math.sqrt(dx * dx + dy * dy)
    local f = h.f
    if len < 0.5 then
        if h.shown then f.Visible = false; h.shown = false end
        return
    end
    f.Position = UDim2.fromOffset((a.X + b.X) * 0.5, (a.Y + b.Y) * 0.5)
    f.Size = UDim2.fromOffset(len, thick or h.w)
    f.Rotation = math.deg(math.atan2(dy, dx))
    local al = clamp(alpha or 1, 0, 1)
    if h.color ~= color then f.BackgroundColor3 = color; h.color = color end
    if h.alpha ~= al then f.BackgroundTransparency = 1 - al; h.alpha = al end
    if not h.shown then f.Visible = true; h.shown = true end
end
local function lineHide(h)
    if h and h.f and h.shown ~= false then h.f.Visible = false; h.shown = false end
end
local function lineDestroy(h)
    if h and h.f then pcall(function() h.f:Destroy() end) h.f = nil end
end

--==============================================================
-- projection + circle
--==============================================================
-- Ground circle is one wrapper Frame holding stretched sprite ImageLabels
-- (5 WorldToViewportPoint calls per refresh) + cached marker frames.
-- Glyph symbols are drawn on a flat SurfaceGui panel that lies on the
-- ground plane, so they always face up and never billboard toward the camera.
local circleFx = (function()
local CIRCLE_RING_IMG = "rbxassetid://108556680453287" -- Circle-Stroke
local CIRCLE_DISC_IMG = "rbxassetid://111665032676235" -- Circle
local GLYPH_N, GLYPH_INNER_N = 8, 4
local DOT_HALO_N, DOT_MID_N = 8, 6
local DIAMOND_N, TICK_N, STAR_MAX = 4, 8, 9
local STAR_LAYERS, STAR_ECHO_LAYERS, STAR_SPARK_N = 3, 2, 6

local RING_SPECS = {
    { img = "disc", scale = 1.52, trans = 0.93, col = "A", pulse = 0.03, glow = true },
    { img = "disc", scale = 1.34, trans = 0.89, col = "B", pulse = 0.04, glow = true },
    { img = "ring", scale = 1.12, trans = 0.74, col = "B", pulse = 0.06, n = 2, spreadCoef = 0.30 },
    { img = "ring", scale = 1.00, trans = 0.00, col = "A", n = 6, spreadCoef = 1.00, pulse = 0.02 },
    { img = "ring", scale = 1.22, trans = 0.58, col = "B", n = 2, spreadCoef = 0.45 },
    { img = "ring", scale = 0.83, trans = 0.16, col = "B", n = 3, spreadCoef = 0.55 },
    { img = "ring", scale = 0.635, trans = 0.02, col = "A", n = 4, spreadCoef = 0.60 },
    { img = "ring", scale = 0.60, trans = 0.58, col = "B" },
    { img = "ring", scale = 0.46, trans = 0.25, col = "A", n = 2, spreadCoef = 0.35 },
    { img = "disc", scale = 0.35, trans = 0.82, col = "A" },
    { img = "ring", scale = 0.25, trans = 0.22, col = "B", n = 2, spreadCoef = 0.30 },
    { img = "disc", scale = 0.105, trans = 0.35, col = "B", pulse = 0.10 },
}

local DISC_SPECS = {
    { scale = 1.24, alpha = 0.10, col = "A", glow = true, pulse = 0.03 },
    { scale = 1.02, alpha = 0.55, col = "A", pulse = 0.03 },
    { scale = 0.72, alpha = 0.36, col = "B", pulse = 0.04 },
    { scale = 0.38, alpha = 0.52, col = "B", pulse = 0.05 },
    { scale = 0.15, alpha = 0.75, col = "W", pulse = 0.06 },
}

local ringWrap, ringItems, discLayers, ringCreated = nil, {}, {}, false
local glyphPart, glyphGui, glyphItems = nil, nil, {}
local circleDots, circleDiamonds, circleTicks = {}, {}, {}
local starPrimary, starEcho, starPoly = {}, {}, {}
local starNodeHalo, starNode, starSparks, starCore = {}, {}, {}, nil
local circleShown = false
local lastThick = -1
local lastWrapW, lastWrapH = -1, -1
local lastCircleCreateTry = -10
local _lastPlatform = -1
local lastWrapRot = 0
local smoothCenter, lastCenterAt = nil, 0
local prevRootPos, prevTiltAt, tiltR, tiltF = nil, 0, 0, 0
local lastGroundCenter, rayParams, rayParamsFor = nil, nil, nil

-- Downward raycast to the floor under the character (character parts excluded).
local function groundPointBelow(root, ch)
    if not root then return nil end
    if not rayParams or rayParamsFor ~= ch then
        local ok, rp = pcall(function() return RaycastParams.new() end)
        if not ok or not rp then return nil end
        pcall(function()
            rp.FilterType = (Enum.RaycastFilterType :: any).Exclude
        end)
        if rp.FilterType ~= Enum.RaycastFilterType.Exclude then
            pcall(function()
                rp.FilterType = (Enum.RaycastFilterType :: any).Blacklist
            end)
        end
        pcall(function() rp.IgnoreWater = true end)
        rayParams, rayParamsFor = rp, ch
    end
    pcall(function() rayParams.FilterDescendantsInstances = { ch } end)
    local res = nil
    pcall(function()
        res = Workspace:Raycast(root.Position + Vector3.new(0, 1, 0), Vector3.new(0, -300, 0), rayParams)
    end)
    if res then return res.Position end
    return nil
end

--==============================================================
-- flat glyph panel (lies on the ground plane, faces straight up)
--==============================================================
local function makeFlatGlyph(parent, textSize, zIndex)
    local ok, l = pcall(function()
        local lb = Instance.new("TextLabel")
        lb.AnchorPoint = Vector2.new(0.5, 0.5)
        lb.BackgroundTransparency = 1
        lb.BorderSizePixel = 0
        lb.Font = Enum.Font.GothamBold
        lb.TextSize = textSize
        lb.Size = UDim2.fromOffset(150, 150)
        lb.TextColor3 = Color3.new(1, 1, 1)
        lb.TextTransparency = 1
        lb.TextXAlignment = Enum.TextXAlignment.Center
        lb.TextYAlignment = Enum.TextYAlignment.Center
        lb.ZIndex = zIndex
        lb.Visible = false
        lb.Parent = parent
        return lb
    end)
    if not ok or not l then return nil end
    return { l = l, text = nil, color = nil, tp = -1, px = -1, py = -1, shown = false }
end

local function flatGlyphSet(item, px, py, text, color, alpha)
    if not item or not item.l then return end
    local l = item.l
    if math.abs(px - item.px) > 0.0002 or math.abs(py - item.py) > 0.0002 then
        item.px, item.py = px, py
        l.Position = UDim2.fromScale(px, py)
    end
    if item.text ~= text then item.text = text; l.Text = text end
    if item.color ~= color then item.color = color; l.TextColor3 = color end
    local tp = 1 - clamp(alpha, 0, 1)
    if math.abs(tp - item.tp) > 0.004 then item.tp = tp; l.TextTransparency = tp end
    if not item.shown then item.shown = true; l.Visible = true end
end

local function hideFlatGlyphs()
    if glyphGui and glyphGui.Enabled then glyphGui.Enabled = false end
end

local function destroyFlatGlyphs()
    if glyphPart then pcall(function() glyphPart:Destroy() end) end
    glyphPart, glyphGui, glyphItems = nil, nil, {}
end

local function createFlatGlyphs()
    destroyFlatGlyphs()
    local okP, gp = pcall(function()
        local p = Instance.new("Part")
        p.Name = rnd(10)
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Massless = true
        p.Transparency = 1
        p.Size = Vector3.new(3, 0.05, 3)
        p.TopSurface = Enum.SurfaceType.Smooth
        p.BottomSurface = Enum.SurfaceType.Smooth
        p.Parent = workspace
        return p
    end)
    if not okP or not gp then return end
    local okS, sg = pcall(function()
        local s = Instance.new("SurfaceGui")
        s.Name = "Glyphs"
        s.Face = Enum.NormalId.Top
        s.AlwaysOnTop = false
        s.LightInfluence = 0
        s.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
        s.CanvasSize = Vector2.new(1024, 1024)
        s.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        s.Enabled = false
        s.Parent = gp
        return s
    end)
    if not okS or not sg then
        pcall(function() gp:Destroy() end)
        return
    end
    glyphPart, glyphGui = gp, sg
    glyphItems = {}
    for i = 1, GLYPH_N + GLYPH_INNER_N do
        local outer = i <= GLYPH_N
        local size = outer and 64 or 42
        local halo = makeFlatGlyph(sg, size + 14, 1)
        local core = makeFlatGlyph(sg, size, 2)
        glyphItems[i] = { halo = halo, core = core, size = size }
    end
end

local function renderFlatGlyphs(center, radius, spin, cA, cB, alpha, show, glyphs)
    if not glyphPart or not glyphGui then return end
    if not show or not glyphs or #glyphs == 0 then
        hideFlatGlyphs()
        return
    end
    local side = clamp(radius * 3.0, 2, 200)
    local sx, sy, sz = glyphPart.Size.X, glyphPart.Size.Y, glyphPart.Size.Z
    if math.abs(sx - side) > 0.01 or math.abs(sz - side) > 0.01 then
        glyphPart.Size = Vector3.new(side, sy, side)
    end
    glyphPart.CFrame = CFrame.new(center.X, center.Y + 0.05, center.Z)
    if not glyphGui.Enabled then glyphGui.Enabled = true end

    local n = #glyphs
    local toFrac = 1 / 3.0
    for i = 1, GLYPH_N do
        local it = glyphItems[i]
        if it then
            local ang = spin * 0.85 + ((i - 1) / GLYPH_N) * 2 * pi
            local px = 0.5 + math.cos(ang) * 1.27 * toFrac
            local py = 0.5 + math.sin(ang) * 1.27 * toFrac
            local text = glyphs[((i - 1) % n) + 1]
            flatGlyphSet(it.core, px, py, text, cB, alpha)
            flatGlyphSet(it.halo, px, py, text, cB, alpha * 0.26)
        end
    end
    for i = 1, GLYPH_INNER_N do
        local it = glyphItems[GLYPH_N + i]
        if it then
            local ang = -spin * 1.25 + ((i - 1) / GLYPH_INNER_N) * 2 * pi
            local px = 0.5 + math.cos(ang) * 0.545 * toFrac
            local py = 0.5 + math.sin(ang) * 0.545 * toFrac
            local text = glyphs[(((i - 1) + 2) % n) + 1]
            flatGlyphSet(it.core, px, py, text, cA, alpha * 0.92)
            flatGlyphSet(it.halo, px, py, text, cA, alpha * 0.24)
        end
    end
end

--==============================================================
-- jump landing circle (overlay screen-projected shape: expands, fades out)
-- Drawn in the same ScreenGui overlay as the ground platform — no workspace
-- parts, so the game's anti-cheat has nothing to scan or delete. Fires once
-- per landing: one shape, smooth ease-out expansion, smooth fade in / out,
-- clipped against the camera near plane so it never blinks out of existence.
--
-- Models:
--   * Circle — the catalog "Circle-Stroke" image (rbxassetid://108556680453287,
--     same asset as the platform ring) stretched onto the floor-projected
--     ellipse exactly like the platform, stacked into glow / body / hot layers.
--     Vector-sharp: no polygon edges, no stops, perfectly smooth at any size.
--   * Diamond / Square / Triangle / Hexagon / Star — exact world-aligned
--     parametric outlines drawn as capsule strokes with round joins and the
--     same 3-layer neon tube (outer glow + coloured body + white-hot filament).
--==============================================================
local JUMP_NEAR = 0.25
local JUMP_STAR_INNER = 0.3819660112501051 -- sin(18°) / sin(54°) = 1 / φ²
local JUMP_POLY_MAX = 10 -- star has 10 vertices; circle uses the image asset

-- Circle model: catalog Circle-Stroke image stack.
local JUMP_RING_LAYERS = {
    { scale = 1.075, kind = "glow", a = 0.07 },
    { scale = 1.045, kind = "glow", a = 0.12 },
    { scale = 1.020, kind = "glow", a = 0.17 },
    { scale = 0.975, kind = "glow", a = 0.13 },
    { scale = 0.940, kind = "glow", a = 0.06 },
    { scale = 1.000, kind = "body", a = 0.96 },
    { scale = 1.000, kind = "hot", a = 0.58 },
    { scale = 1.000, kind = "white", a = 0.22 },
}
local jumpRingWrap, jumpRingLayers = nil, nil
local jumpRingReady = false
local jumpRingW, jumpRingH, jumpRingCX, jumpRingCY = -1, -1, -1e9, -1e9

-- Polygon model: capsule stroke pools.
local jumpGlow, jumpCore, jumpHot = {}, {}, {}
local jumpPolyReady = false
local jumpFx = nil

local jumpTracker = {
    char = nil, hum = nil, stateConn = nil,
    airborne = false, airSince = 0, sawAirState = false,
    landPending = false, lastSpawn = -10,
}

local function hideJumpPolyOnly()
    for i = 1, #jumpGlow do
        local h = jumpGlow[i]
        if h and h.f and h.shown ~= false then h.f.Visible = false; h.shown = false end
    end
    for i = 1, #jumpCore do
        local h = jumpCore[i]
        if h and h.f and h.shown ~= false then h.f.Visible = false; h.shown = false end
    end
    for i = 1, #jumpHot do
        local h = jumpHot[i]
        if h and h.f and h.shown ~= false then h.f.Visible = false; h.shown = false end
    end
end

local function hideJumpCircle()
    if jumpRingWrap and jumpRingWrap.Visible then jumpRingWrap.Visible = false end
    hideJumpPolyOnly()
end

local function destroyJumpRing()
    if jumpRingWrap then pcall(function() jumpRingWrap:Destroy() end) end
    jumpRingWrap, jumpRingLayers = nil, nil
    jumpRingReady = false
    jumpRingW, jumpRingH, jumpRingCX, jumpRingCY = -1, -1, -1e9, -1e9
end

local function destroyJumpLines(pool)
    for i = 1, #pool do
        local h = pool[i]
        if h and h.f then pcall(function() h.f:Destroy() end) h.f = nil end
    end
end

local function destroyJumpCircle()
    destroyJumpRing()
    destroyJumpLines(jumpGlow)
    destroyJumpLines(jumpCore)
    destroyJumpLines(jumpHot)
    if jumpTracker.stateConn then
        pcall(function() jumpTracker.stateConn:Disconnect() end)
    end
    jumpGlow, jumpCore, jumpHot = {}, {}, {}
    jumpPolyReady = false
    jumpFx = nil
    jumpTracker.char, jumpTracker.hum = nil, nil
    jumpTracker.airborne, jumpTracker.airSince = false, 0
    jumpTracker.sawAirState, jumpTracker.landPending = false, false
    jumpTracker.lastSpawn, jumpTracker.stateConn = -10, nil
end

local function ensureJumpRing()
    if jumpRingReady and jumpRingWrap and jumpRingWrap.Parent then return true end
    local parent = ensureOverlay()
    if not parent then return false end
    destroyJumpRing()
    local ok, wrap, layers = pcall(function()
        local w = Instance.new("Frame")
        w.Name = rnd(10)
        w.AnchorPoint = Vector2.new(0.5, 0.5)
        w.BackgroundTransparency = 1
        w.BorderSizePixel = 0
        w.ClipsDescendants = false
        w.Visible = false
        w.ZIndex = 5
        w.Parent = parent
        local out = {}
        for i, spec in ipairs(JUMP_RING_LAYERS) do
            local l = Instance.new("ImageLabel")
            l.Name = "J" .. i
            l.AnchorPoint = Vector2.new(0.5, 0.5)
            l.Position = UDim2.fromScale(0.5, 0.5)
            l.BackgroundTransparency = 1
            l.BorderSizePixel = 0
            l.Image = CIRCLE_RING_IMG
            l.ScaleType = Enum.ScaleType.Stretch
            l.ImageColor3 = Color3.new(1, 1, 1)
            l.ImageTransparency = 1
            l.Size = UDim2.fromScale(spec.scale, spec.scale)
            l.ZIndex = (spec.kind == "glow") and 5 or ((spec.kind == "body") and 6 or 7)
            l.Parent = w
            out[i] = { obj = l, spec = spec, ls = spec.scale, lc = nil, lt = 1 }
        end
        return w, out
    end)
    if not ok or not wrap or not layers then
        if wrap then pcall(function() wrap:Destroy() end) end
        return false
    end
    jumpRingWrap, jumpRingLayers = wrap, layers
    jumpRingReady = true
    return true
end

local function makeJumpLine(parent, zIndex)
    local ok, obj = pcall(function()
        local fr = Instance.new("Frame")
        fr.AnchorPoint = Vector2.new(0.5, 0.5)
        fr.BorderSizePixel = 0
        fr.BackgroundColor3 = Color3.new(1, 1, 1)
        fr.ZIndex = zIndex
        fr.Visible = false
        local uc = Instance.new("UICorner")
        uc.CornerRadius = UDim.new(0, 1)
        uc.Parent = fr
        fr.Parent = parent
        return { f = fr, uc = uc, shown = false }
    end)
    if not ok or not obj then return nil end
    return obj
end

local function ensureJumpPoly()
    if jumpPolyReady then
        -- Rebuild if the game wiped the overlay (respawn / GUI cleanup).
        local first = jumpCore[1]
        if first and first.f and first.f.Parent then return true end
        jumpPolyReady = false
    end
    local parent = ensureOverlay()
    if not parent then return false end
    destroyJumpLines(jumpGlow)
    destroyJumpLines(jumpCore)
    destroyJumpLines(jumpHot)
    jumpGlow, jumpCore, jumpHot = {}, {}, {}
    for i = 1, JUMP_POLY_MAX do
        local glow = makeJumpLine(parent, 5)
        local core = makeJumpLine(parent, 6)
        local hot = makeJumpLine(parent, 7)
        if not glow or not core or not hot then
            if glow then pcall(function() glow.f:Destroy() end) end
            if core then pcall(function() core.f:Destroy() end) end
            if hot then pcall(function() hot.f:Destroy() end) end
            destroyJumpLines(jumpGlow)
            destroyJumpLines(jumpCore)
            destroyJumpLines(jumpHot)
            jumpGlow, jumpCore, jumpHot = {}, {}, {}
            return false
        end
        jumpGlow[i] = glow
        jumpCore[i] = core
        jumpHot[i] = hot
    end
    jumpPolyReady = true
    return true
end

local function ensureJumpObjects()
    return ensureJumpRing() and ensureJumpPoly()
end

-- Exact parametric outlines for the angular shapes, unit radius.
-- Coordinates: shape X -> world X, shape Y -> world Z (floor plane).
local jumpPtsCache = {}
local function jumpShapePoints(shape)
    if shape == "ring" or shape == "circle" then return nil end
    local cached = jumpPtsCache[shape]
    if cached then return cached end
    local pts = {}
    if shape == "triangle" then
        for i = 0, 2 do
            local a = -pi / 2 + i * (2 * pi / 3)
            pts[i + 1] = { math.cos(a), math.sin(a) }
        end
    elseif shape == "square" then
        for i = 0, 3 do
            local a = -pi / 4 + i * (pi / 2)
            pts[i + 1] = { math.cos(a), math.sin(a) }
        end
    elseif shape == "diamond" then
        pts = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
    elseif shape == "hex" then
        for i = 0, 5 do
            local a = -pi / 2 + i * (pi / 3)
            pts[i + 1] = { math.cos(a), math.sin(a) }
        end
    elseif shape == "star" then
        for i = 0, 9 do
            local a = -pi / 2 + i * (pi / 5)
            local rr = (i % 2 == 0) and 1 or JUMP_STAR_INNER
            pts[i + 1] = { math.cos(a) * rr, math.sin(a) * rr }
        end
    else
        return nil
    end
    jumpPtsCache[shape] = pts
    return pts
end

-- Capsule stroke: a rotated frame with fully rounded ends. Adjacent capsules
-- share their round end caps at each vertex, giving seamless round joins and
-- no visible stops or gaps.
local function jumpLineDraw(h, ax, ay, bx, by, color, alpha, thick)
    local f = h.f
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len < thick then len = thick end
    local px, py = (ax + bx) * 0.5, (ay + by) * 0.5
    local rot = math.deg(math.atan2(dy, dx))
    if h.px ~= px or h.py ~= py then
        h.px, h.py = px, py
        f.Position = UDim2.fromOffset(px, py)
    end
    if h.len ~= len or h.thick ~= thick then
        h.len, h.thick = len, thick
        f.Size = UDim2.fromOffset(len, thick)
        local r = thick * 0.5
        if h.r ~= r and h.uc then
            h.r = r
            h.uc.CornerRadius = UDim.new(0, r)
        end
    end
    if h.rot ~= rot then
        h.rot = rot
        f.Rotation = rot
    end
    local al = clamp(alpha or 1, 0, 1)
    if h.color ~= color then f.BackgroundColor3 = color; h.color = color end
    if h.alpha ~= al then f.BackgroundTransparency = 1 - al; h.alpha = al end
    if not h.shown then f.Visible = true; h.shown = true end
end

local function jumpLineHide(h)
    if h and h.f and h.shown ~= false then h.f.Visible = false; h.shown = false end
end

local function startJumpCircle(center, now)
    local jc = Config.jumpCircle
    if not (jc and jc.on) then return end
    if not ensureJumpObjects() then return end
    local expand = clamp(jc.expandTime or 0.6, 0.05, 2.5)
    -- Even with a near-zero expand time the burst keeps a minimum lifetime so
    -- it can never fall between two frames and disappear. Expansion finishes
    -- in `expand`; the alpha envelope spans the whole `dur`.
    local dur = math.max(expand, 0.42)
    local startR = clamp(jc.startRadius or 0.25, 0.05, 30)
    local maxR = clamp(jc.maxRadius or 7.5, startR + 0.1, 40)
    -- Single live instance: a new landing replaces the previous burst on the
    -- same pool, so two shapes can never draw at once.
    jumpFx = {
        active = true, t0 = now, dur = dur, expand = expand,
        center = center, startR = startR, maxR = maxR,
        shape = jc.shape or "ring",
        col = jc.color or DEFAULT_CHAMS_COLOR,
    }
end

-- Circle: floor-projected ellipse exactly like the platform ring.
local function renderJumpRing(cam, fx, jc, center, radius, alpha)
    local wrap = jumpRingWrap
    if not wrap or not jumpRingLayers then return end
    local pc = cam:WorldToViewportPoint(center)
    if not pc or pc.Z <= 0.02 or pc.Z ~= pc.Z then
        if wrap.Visible then wrap.Visible = false end
        return
    end
    local cf = cam.CFrame
    local rv = cf.RightVector
    local rx, rz = rv.X, rv.Z
    local rm = math.sqrt(rx * rx + rz * rz)
    if rm < 0.001 then rx, rz, rm = 1, 0, 1 end
    rx, rz = rx / rm, rz / rm
    local lv = cf.LookVector
    local fx_, fz = lv.X, lv.Z
    local fm = math.sqrt(fx_ * fx_ + fz * fz)
    if fm < 0.001 then fx_, fz = -rz, rx else fx_, fz = fx_ / fm, fz / fm end

    local r = radius
    local pR = cam:WorldToViewportPoint(center + Vector3.new(rx * r, 0, rz * r))
    local pL = cam:WorldToViewportPoint(center - Vector3.new(rx * r, 0, rz * r))
    local pF = cam:WorldToViewportPoint(center + Vector3.new(fx_ * r, 0, fz * r))
    local pB = cam:WorldToViewportPoint(center - Vector3.new(fx_ * r, 0, fz * r))
    if not pR or not pL or not pF or not pB then
        if wrap.Visible then wrap.Visible = false end
        return
    end
    if pR.Z <= 0.02 or pL.Z <= 0.02 or pF.Z <= 0.02 or pB.Z <= 0.02 then
        -- Part of the ellipse crosses the camera plane; the bounding-ellipse
        -- projection is invalid there, hide for that frame instead of glitching.
        if wrap.Visible then wrap.Visible = false end
        return
    end
    local cx = (pR.X + pL.X) * 0.5
    local cy = (pF.Y + pB.Y) * 0.5
    local W = math.abs(pR.X - pL.X)
    local H = math.abs(pF.Y - pB.Y)
    if W ~= W or H ~= H or cx ~= cx or cy ~= cy then
        if wrap.Visible then wrap.Visible = false end
        return
    end
    W = clamp(W, 4, 6000)
    H = clamp(H, W * 0.02, W * 1.6)

    local thick = clamp(jc.thickness or 6, 1, 14)
    local spreadK = 0.55 + thick / 12
    local base = fx.col or jc.color or DEFAULT_CHAMS_COLOR
    local white = Color3.new(1, 1, 1)
    local glow = clamp(jc.glow or 0.65, 0, 1)
    local glowCol = base
    local bodyCol = lerpColor(base, white, 0.30 + 0.22 * glow)
    local hotCol = lerpColor(base, white, 0.84)

    if math.abs(cx - jumpRingCX) > 0.05 or math.abs(cy - jumpRingCY) > 0.05 then
        jumpRingCX, jumpRingCY = cx, cy
        wrap.Position = UDim2.fromOffset(cx, cy)
    end
    if math.abs(W - jumpRingW) > 0.25 or math.abs(H - jumpRingH) > 0.25 then
        jumpRingW, jumpRingH = W, H
        wrap.Size = UDim2.fromOffset(W, H)
    end
    if not wrap.Visible then wrap.Visible = true end

    for i = 1, #jumpRingLayers do
        local it = jumpRingLayers[i]
        local spec = it.spec
        local s = 1 + (spec.scale - 1) * spreadK
        if math.abs(s - it.ls) > 0.0005 then
            it.ls = s
            it.obj.Size = UDim2.fromScale(s, s)
        end
        local col, la
        if spec.kind == "glow" then
            col = glowCol
            la = alpha * spec.a * (0.35 + glow)
        elseif spec.kind == "body" then
            col = bodyCol
            la = alpha * spec.a
        elseif spec.kind == "hot" then
            col = hotCol
            la = alpha * spec.a
        else
            col = white
            la = alpha * spec.a
        end
        local tr = 1 - clamp(la, 0, 1)
        if it.lc ~= col then it.lc = col; it.obj.ImageColor3 = col end
        if math.abs(tr - it.lt) > 0.004 then it.lt = tr; it.obj.ImageTransparency = tr end
    end
end

-- Angular shapes: world-aligned capsule outlines with near-plane clipping.
local function renderJumpPoly(cam, fx, jc, center, radius, alpha)
    local shape = jc.shape or fx.shape or "ring"
    local pts = jumpShapePoints(shape) or jumpShapePoints("diamond")
    local count = math.min(#pts, JUMP_POLY_MAX)
    if count < 3 then return end
    local world = {}
    for i = 1, count do
        local pt = pts[i]
        world[i] = Vector3.new(
            center.X + pt[1] * radius,
            center.Y,
            center.Z + pt[2] * radius
        )
    end

    local base = fx.col or jc.color or DEFAULT_CHAMS_COLOR
    local white = Color3.new(1, 1, 1)
    local glow = clamp(jc.glow or 0.65, 0, 1)
    local glowCol = base
    local coreCol = lerpColor(base, white, 0.28 + 0.24 * glow)
    local hotCol = lerpColor(base, white, 0.84)
    local thick = clamp(jc.thickness or 6, 1, 14)
    local coreW = 1.4 + thick * 1.25
    local hotW = math.max(1.5, coreW * 0.36)
    local glowW = coreW * (2.6 + 1.4 * glow)
    local glowAlpha = alpha * (0.13 + 0.24 * glow)
    local coreAlpha = alpha * 0.94
    local hotAlpha = alpha * 0.92
    local showGlow = glow > 0.01 and glowAlpha > 0.004

    local cf = cam.CFrame
    local NEAR = JUMP_NEAR
    for i = 1, JUMP_POLY_MAX do
        local glowH, coreH, hotH = jumpGlow[i], jumpCore[i], jumpHot[i]
        if i <= count then
            local wa = world[i]
            local wb = world[(i % count) + 1]
            local va = cf:PointToObjectSpace(wa)
            local vb = cf:PointToObjectSpace(wb)
            local da = -va.Z
            local db = -vb.Z
            if da < NEAR and db < NEAR then
                jumpLineHide(glowH)
                jumpLineHide(coreH)
                jumpLineHide(hotH)
            else
                if da < NEAR then
                    va = va:Lerp(vb, (NEAR - da) / (db - da))
                elseif db < NEAR then
                    vb = va:Lerp(vb, (NEAR - da) / (db - da))
                end
                local sa = cam:WorldToViewportPoint(cf:PointToWorldSpace(va))
                local sb = cam:WorldToViewportPoint(cf:PointToWorldSpace(vb))
                local ax, ay = sa.X, sa.Y
                local bx, by = sb.X, sb.Y
                if showGlow then
                    jumpLineDraw(glowH, ax, ay, bx, by, glowCol, glowAlpha, glowW)
                else
                    jumpLineHide(glowH)
                end
                jumpLineDraw(coreH, ax, ay, bx, by, coreCol, coreAlpha, coreW)
                jumpLineDraw(hotH, ax, ay, bx, by, hotCol, hotAlpha, hotW)
            end
        else
            jumpLineHide(glowH)
            jumpLineHide(coreH)
            jumpLineHide(hotH)
        end
    end
end

local function renderJumpCircle(now)
    local fx = jumpFx
    if not fx then hideJumpCircle(); return end
    local jc = Config.jumpCircle
    if not (jc and jc.on) then
        jumpFx = nil
        hideJumpCircle()
        return
    end
    local age = now - fx.t0
    if age < 0 or age >= fx.dur then
        jumpFx = nil
        hideJumpCircle()
        return
    end
    local cam = Workspace.CurrentCamera
    if not cam then hideJumpCircle(); return end

    -- Ease-out expansion over expandTime; smoothstep alpha over full dur.
    local pk = clamp(age / fx.expand, 0, 1)
    local inv = 1 - pk
    local grow = 1 - inv * inv * inv
    local radius = lerp(fx.startR, fx.maxR, grow)

    local k = clamp(age / fx.dur, 0, 1)
    local finDur = math.min(0.10, fx.dur * 0.35)
    local fi = clamp(age / finDur, 0, 1)
    local fadeIn = fi * fi * (3 - 2 * fi)
    local fo = clamp((k - 0.45) / 0.55, 0, 1)
    local fadeOut = 1 - fo * fo * (3 - 2 * fo)
    local opacity = clamp(jc.opacity or 0.95, 0.05, 1)
    local alpha = fadeIn * fadeOut * opacity
    if alpha <= 0.004 then
        hideJumpCircle()
        return
    end

    local shape = jc.shape or fx.shape or "ring"
    if shape == "ring" or shape == "circle" then
        if not jumpRingReady and not ensureJumpRing() then return end
        renderJumpRing(cam, fx, jc, fx.center, radius, alpha)
        hideJumpPolyOnly()
    else
        if not jumpPolyReady and not ensureJumpPoly() then return end
        renderJumpPoly(cam, fx, jc, fx.center, radius, alpha)
        if jumpRingWrap and jumpRingWrap.Visible then jumpRingWrap.Visible = false end
    end
end

-- Landing spawn: one shape on the floor straight under the character.
local function spawnJumpAt(ch, now)
    if not ch then return end
    if now - jumpTracker.lastSpawn < 0.15 then return end
    local jc = Config.jumpCircle
    if not (jc and jc.on) then return end
    local root = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso")
    if not root or not root.Parent then return end
    jumpTracker.lastSpawn = now
    local gp = groundPointBelow(root, ch)
    local center
    if gp then
        center = Vector3.new(root.Position.X, gp.Y, root.Position.Z) + Vector3.new(0, 0.04, 0)
    else
        center = root.Position - Vector3.new(0, 2.8, 0)
    end
    startJumpCircle(center, now)
end

-- Event glue per character: Humanoid.StateChanged reports Freefall / Jumping
-- and Landed straight from the state machine, independent of noisy polls.
local function bindJumpChar(ch, hum)
    if jumpTracker.stateConn then
        pcall(function() jumpTracker.stateConn:Disconnect() end)
        jumpTracker.stateConn = nil
    end
    jumpTracker.char = ch
    jumpTracker.hum = hum
    jumpTracker.airborne = false
    jumpTracker.airSince = 0
    jumpTracker.sawAirState = false
    jumpTracker.landPending = false
    jumpTracker.lastSpawn = -10
    if hum and ch then
        local ok, conn = pcall(function()
            return hum.StateChanged:Connect(function(_, newState)
                if jumpTracker.char ~= ch then return end
                if newState == Enum.HumanoidStateType.Landed then
                    if jumpTracker.airborne or jumpTracker.sawAirState then
                        jumpTracker.landPending = true
                    end
                elseif newState == Enum.HumanoidStateType.Jumping
                    or newState == Enum.HumanoidStateType.Freefall then
                    if not jumpTracker.airborne then
                        jumpTracker.airSince = clock()
                    end
                    jumpTracker.airborne = true
                    jumpTracker.sawAirState = true
                end
            end)
        end)
        if ok and conn then jumpTracker.stateConn = conn end
    end
end

local function updateJumpCircle(now, root, hum, ch)
    local jc = Config.jumpCircle
    if not (jc and jc.on) then
        jumpTracker.airborne, jumpTracker.sawAirState, jumpTracker.landPending = false, false, false
        hideJumpCircle()
        return
    end
    if jumpTracker.char ~= ch or jumpTracker.hum ~= hum then
        bindJumpChar(ch, hum)
    end
    if not hum or not root or hum.Health <= 0 then
        jumpTracker.airborne, jumpTracker.sawAirState, jumpTracker.landPending = false, false, false
        return
    end

    -- 1) Event-driven landing: StateChanged -> Landed fires the frame the feet
    -- touch down; spawn once on the next frame at the floor point.
    if jumpTracker.landPending then
        jumpTracker.landPending = false
        local airFor = now - (jumpTracker.airSince or now)
        jumpTracker.airborne = false
        jumpTracker.sawAirState = false
        if airFor >= 0.06 then
            spawnJumpAt(ch, now)
            return
        end
    end

    -- 2) Polling fallback: state machine, floor material and height above the
    -- floor. Handles physics-driven falls and games with a custom state machine.
    local state = nil
    local okState = pcall(function() state = hum:GetState() end)
    local floorMat = hum.FloorMaterial
    local gp = groundPointBelow(root, ch)
    local dist = nil
    if gp then dist = root.Position.Y - gp.Y end

    local stateAir = okState and (state == Enum.HumanoidStateType.Jumping
        or state == Enum.HumanoidStateType.Freefall)
    -- Height above the floor is the main fallback (standing clearance is ~3
    -- studs, a jump pushes it to ~9). FloorMaterial == Air is only trusted when
    -- the raycast missed, so a stale Air material after touchdown cannot cause
    -- a second spawn.
    local isAir = stateAir
        or (dist ~= nil and dist > 4.4)
        or (dist == nil and floorMat == Enum.Material.Air)

    if isAir then
        if not jumpTracker.airborne then
            jumpTracker.airborne = true
            jumpTracker.airSince = now
        end
        jumpTracker.sawAirState = true
        jumpTracker.landPending = false
        return
    end

    if jumpTracker.airborne or jumpTracker.sawAirState then
        local airFor = now - (jumpTracker.airSince or now)
        jumpTracker.airborne = false
        jumpTracker.sawAirState = false
        jumpTracker.landPending = false
        if airFor >= 0.06 then
            spawnJumpAt(ch, now)
        end
    end
end

----------------------------------------------------------------
-- ring smoke
----------------------------------------------------------------
local SMOKE_EMITTERS = 8
local smokePart, smokeAtts, smokeEmitters = nil, {}, {}
local smokeSig = ""
local smokeActive = false

local function destroySmoke()
    if smokePart then pcall(function() smokePart:Destroy() end) end
    smokePart, smokeAtts, smokeEmitters = nil, {}, {}
    smokeSig = ""
    smokeActive = false
end

local function ensureSmoke()
    local cam = Workspace.CurrentCamera
    if not cam then destroySmoke(); return false end
    if smokePart and smokePart.Parent == cam then return true end
    destroySmoke()
    local ok = pcall(function()
        local p = Instance.new("Part")
        p.Name = rnd(12)
        p.Size = Vector3.new(1, 1, 1)
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Transparency = 1
        p.Massless = true
        p.Parent = cam
        smokePart = p
        for i = 1, SMOKE_EMITTERS do
            local a = Instance.new("Attachment")
            a.Name = "A" .. i
            a.Parent = p
            local e = Instance.new("ParticleEmitter")
            e.Name = "E" .. i
            e.Texture = "rbxasset://textures/particles/smoke_main.dds"
            e.Enabled = false
            e.Parent = a
            smokeAtts[i] = a
            smokeEmitters[i] = e
        end
    end)
    if not ok then destroySmoke(); return false end
    return smokePart ~= nil
end

local function quantColor(c)
    local function q(v) return math.floor(clamp(v, 0, 1) * 12 + 0.5) / 12 end
    return Color3.new(q(c.R), q(c.G), q(c.B))
end

local function updateSmokeLook(cA, cB, enabled)
    if not smokePart then return end
    if not enabled then
        if not smokeActive then return end
        smokeActive = false
        smokeSig = ""
        for i = 1, SMOKE_EMITTERS do
            local e = smokeEmitters[i]
            if e then e.Enabled = false end
        end
        return
    end
    local rate = math.max(Config.circle.smokeRate or 0, 0) / SMOKE_EMITTERS
    local life = clamp(Config.circle.smokeLife or 1.3, 0.2, 4)
    local size = clamp(Config.circle.smokeSize or 1.8, 0.2, 8)
    local rise = clamp(Config.circle.smokeRise or 2.2, -2, 8)
    local opacity = clamp(Config.circle.smokeOpacity or 0.5, 0.02, 1)
    if rate <= 0 then
        if smokeActive then
            smokeActive = false
            smokeSig = ""
            for i = 1, SMOKE_EMITTERS do
                local e = smokeEmitters[i]
                if e then e.Enabled = false end
            end
        end
        return
    end
    local col = quantColor(lerpColor(cA, cB, 0.55))
    local sig = string.format("%.1f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f",
        math.floor(rate * 100 + 0.5), life, size, rise, opacity, col.R, col.G, col.B)
    if sig == smokeSig and smokeActive then return end
    smokeSig = sig
    smokeActive = true
    local sizeSeq = NumberSequence.new({
        NumberSequenceKeypoint.new(0, size * 0.40),
        NumberSequenceKeypoint.new(0.32, size * 0.95),
        NumberSequenceKeypoint.new(0.72, size * 1.35),
        NumberSequenceKeypoint.new(1, size * 1.70),
    })
    local transSeq = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1 - opacity * 0.95),
        NumberSequenceKeypoint.new(0.22, 1 - opacity),
        NumberSequenceKeypoint.new(0.68, 1 - opacity * 0.58),
        NumberSequenceKeypoint.new(1, 1),
    })
    local colorSeq = ColorSequence.new(col)
    for i = 1, SMOKE_EMITTERS do
        local e = smokeEmitters[i]
        if e then
            e.Rate = rate
            e.Lifetime = NumberRange.new(life * 0.75, life * 1.25)
            e.Speed = NumberRange.new(0.40, 1.15 + rise * 0.18)
            e.SpreadAngle = Vector2.new(20, 46)
            e.Acceleration = Vector3.new(0, rise, 0)
            e.Drag = 0.65
            e.Size = sizeSeq
            e.Transparency = transSeq
            e.Color = colorSeq
            e.LightEmission = 0.30
            e.LightInfluence = 0.55
            e.Rotation = NumberRange.new(0, 360)
            e.RotSpeed = NumberRange.new(-42, 42)
            e.EmissionDirection = Enum.NormalId.Top
            e.ZOffset = 0.15
            if not e.Enabled then e.Enabled = true end
        end
    end
end

local function disableSmoke()
    if not smokeActive then return end
    smokeActive = false
    smokeSig = ""
    for i = 1, SMOKE_EMITTERS do
        local e = smokeEmitters[i]
        if e then e.Enabled = false end
    end
end

local function renderSmoke(center, r, spin, cA, cB)
    local on = Config.circle.smoke and (Config.circle.smokeRate or 0) > 0
    if not on then
        disableSmoke()
        return
    end
    if not ensureSmoke() then return end
    smokePart.CFrame = CFrame.new(center)
    local rad = r * 0.98
    for i = 1, SMOKE_EMITTERS do
        local a = smokeAtts[i]
        if a then
            local ang = spin * 0.35 + ((i - 1) / SMOKE_EMITTERS) * 2 * pi
            a.Position = Vector3.new(cos(ang) * rad, 0.10, sin(ang) * rad)
        end
    end
    updateSmokeLook(cA, cB, true)
end

----------------------------------------------------------------
-- circle objects
----------------------------------------------------------------
local function makeDot(px)
    local parent = ensureOverlay()
    if not parent then return nil end
    local ok, f = pcall(function()
        local fr = Instance.new("Frame")
        fr.AnchorPoint = Vector2.new(0.5, 0.5)
        fr.BorderSizePixel = 0
        fr.BackgroundColor3 = Color3.new(1, 1, 1)
        fr.Size = UDim2.fromOffset(px, px)
        fr.Visible = false
        fr.ZIndex = 3
        fr.Parent = parent
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = fr
        return fr
    end)
    if not ok or not f then return nil end
    return { f = f, shown = false, lx = -1e9, ly = -1e9, lc = nil, size = px }
end

local function makeDiamond(px)
    local parent = ensureOverlay()
    if not parent then return nil end
    local ok, f = pcall(function()
        local fr = Instance.new("Frame")
        fr.AnchorPoint = Vector2.new(0.5, 0.5)
        fr.BorderSizePixel = 0
        fr.BackgroundColor3 = Color3.new(1, 1, 1)
        fr.Size = UDim2.fromOffset(px, px)
        fr.Rotation = 45
        fr.Visible = false
        fr.ZIndex = 3
        fr.Parent = parent
        return fr
    end)
    if not ok or not f then return nil end
    return { f = f, shown = false, lx = -1e9, ly = -1e9, lc = nil, size = px }
end

local function markerSet(m, x, y, color)
    if not m or not m.f then return end
    local f = m.f
    if m.lx ~= x or m.ly ~= y then
        m.lx, m.ly = x, y
        f.Position = UDim2.fromOffset(x, y)
    end
    if m.lc ~= color then m.lc = color; f.BackgroundColor3 = color end
    if not m.shown then m.shown = true; f.Visible = true end
end

local function markerHide(m)
    if m and m.f and m.shown ~= false then m.f.Visible = false; m.shown = false end
end

local function createCircleObjects()
    if ringCreated then return true end
    local parent = ensureOverlay()
    if not parent then return false end
    local ok, wrap = pcall(function()
        local w = Instance.new("Frame")
        w.Name = rnd(10)
        w.AnchorPoint = Vector2.new(0.5, 0.5)
        w.BackgroundTransparency = 1
        w.BorderSizePixel = 0
        w.ClipsDescendants = false
        w.Visible = false
        w.ZIndex = 1
        w.Parent = parent
        return w
    end)
    if not ok or not wrap then return false end
    ringWrap = wrap

    discLayers = {}
    for di, spec in ipairs(DISC_SPECS) do
        local okD, dl = pcall(function()
            local l = Instance.new("ImageLabel")
            l.Name = "D" .. di
            l.AnchorPoint = Vector2.new(0.5, 0.5)
            l.Position = UDim2.fromScale(0.5, 0.5)
            l.BackgroundTransparency = 1
            l.BorderSizePixel = 0
            l.Image = CIRCLE_DISC_IMG
            l.ScaleType = Enum.ScaleType.Stretch
            l.ImageColor3 = Color3.new(1, 1, 1)
            l.ImageTransparency = 1
            l.ZIndex = 1
            l.Size = UDim2.fromScale(spec.scale or 1, spec.scale or 1)
            l.Parent = wrap
            return l
        end)
        if okD and dl then
            discLayers[di] = { obj = dl, lc = nil, lt = 1, vis = true }
        end
    end

    ringItems = {}
    for si, spec in ipairs(RING_SPECS) do
        local img = spec.img == "disc" and CIRCLE_DISC_IMG or CIRCLE_RING_IMG
        local n = spec.n or 1
        for ci = 1, n do
            local ok2, layer = pcall(function()
                local l = Instance.new("ImageLabel")
                l.Name = "L" .. si .. "_" .. ci
                l.AnchorPoint = Vector2.new(0.5, 0.5)
                l.Position = UDim2.fromScale(0.5, 0.5)
                l.BackgroundTransparency = 1
                l.BorderSizePixel = 0
                l.Image = img
                l.ScaleType = Enum.ScaleType.Stretch
                l.ImageColor3 = Color3.new(1, 1, 1)
                l.ImageTransparency = spec.trans or 0
                l.ZIndex = si
                l.Size = UDim2.fromScale(spec.scale or 1, spec.scale or 1)
                l.Parent = wrap
                return l
            end)
            if ok2 and layer then
                ringItems[#ringItems + 1] = {
                    obj = layer, base = spec.scale or 1, trans = spec.trans or 0,
                    pulse = spec.pulse or 0, col = spec.col or "A",
                    n = n, idx = ci, si = si, coef = spec.spreadCoef or 0,
                    lc = nil, lt = spec.trans or 0, ls = spec.scale or 1,
                    glow = spec.glow or false, vis = true,
                }
            end
        end
    end

    circleDots, circleDiamonds, circleTicks = {}, {}, {}
    for i = 1, DOT_HALO_N + DOT_MID_N do circleDots[i] = makeDot(8) end
    for i = 1, DIAMOND_N do circleDiamonds[i] = makeDiamond(14) end
    for i = 1, TICK_N do circleTicks[i] = makeLine(2) end
    starPrimary, starEcho, starPoly = {}, {}, {}
    for l = 1, STAR_LAYERS do
        starPrimary[l] = {}
        for i = 1, STAR_MAX do starPrimary[l][i] = makeLine(3) end
    end
    for l = 1, STAR_ECHO_LAYERS do
        starEcho[l] = {}
        for i = 1, STAR_MAX do starEcho[l][i] = makeLine(2) end
    end
    for i = 1, STAR_MAX do starPoly[i] = makeLine(2) end
    starNodeHalo, starNode, starSparks = {}, {}, {}
    for i = 1, STAR_MAX do
        starNodeHalo[i] = makeDot(10)
        starNode[i] = makeDot(5)
    end
    for i = 1, STAR_SPARK_N do starSparks[i] = makeDot(4) end
    starCore = makeDot(6)

    createFlatGlyphs()
    ringCreated = true
    lastThick = -1
    return true
end

local function hideCircle()
    if circleShown and ringWrap then ringWrap.Visible = false end
    circleShown = false
    hideFlatGlyphs()
    for i = 1, DOT_HALO_N + DOT_MID_N do markerHide(circleDots[i]) end
    for i = 1, DIAMOND_N do markerHide(circleDiamonds[i]) end
    for i = 1, TICK_N do lineHide(circleTicks[i]) end
    for l = 1, STAR_LAYERS do
        local layer = starPrimary[l]
        if layer then for i = 1, STAR_MAX do lineHide(layer[i]) end end
    end
    for l = 1, STAR_ECHO_LAYERS do
        local layer = starEcho[l]
        if layer then for i = 1, STAR_MAX do lineHide(layer[i]) end end
    end
    for i = 1, STAR_MAX do
        lineHide(starPoly[i])
        markerHide(starNodeHalo[i])
        markerHide(starNode[i])
    end
    for i = 1, STAR_SPARK_N do markerHide(starSparks[i]) end
    markerHide(starCore)
    disableSmoke()
end

local function destroyCircle()
    hideCircle()
    if ringWrap then pcall(function() ringWrap:Destroy() end); ringWrap = nil end
    ringItems = {}
    discLayers = {}
    destroyFlatGlyphs()
    for i = 1, DOT_HALO_N + DOT_MID_N do
        local d = circleDots[i]
        if d and d.f then pcall(function() d.f:Destroy() end) end
    end
    for i = 1, DIAMOND_N do
        local d = circleDiamonds[i]
        if d and d.f then pcall(function() d.f:Destroy() end) end
    end
    for i = 1, TICK_N do lineDestroy(circleTicks[i]) end
    for l = 1, STAR_LAYERS do
        local layer = starPrimary[l]
        if layer then for i = 1, STAR_MAX do lineDestroy(layer[i]) end end
    end
    for l = 1, STAR_ECHO_LAYERS do
        local layer = starEcho[l]
        if layer then for i = 1, STAR_MAX do lineDestroy(layer[i]) end end
    end
    for i = 1, STAR_MAX do
        lineDestroy(starPoly[i])
        local a, b = starNodeHalo[i], starNode[i]
        if a and a.f then pcall(function() a.f:Destroy() end) end
        if b and b.f then pcall(function() b.f:Destroy() end) end
    end
    for i = 1, STAR_SPARK_N do
        local d = starSparks[i]
        if d and d.f then pcall(function() d.f:Destroy() end) end
    end
    if starCore and starCore.f then pcall(function() starCore.f:Destroy() end) end
    circleDots, circleDiamonds, circleTicks = {}, {}, {}
    starPrimary, starEcho, starPoly = {}, {}, {}
    starNodeHalo, starNode, starSparks, starCore = {}, {}, {}, nil
    ringItems = {}
    ringCreated = false
    circleShown = false
    lastThick = -1
    lastWrapW, lastWrapH = -1, -1
    lastGroundCenter = nil
    destroyJumpCircle()
    destroySmoke()
end

local activeCam = nil
local function project(pos)
    local cam = activeCam
    if not cam then return nil end
    local v, on = cam:WorldToViewportPoint(pos)
    if not on or v.Z <= 0 then return nil end
    return Vector2.new(v.X, v.Y)
end

local function applyCircleThickness()
    local thick = clamp(Config.circle.thickness or 8, 2, 10)
    if thick == lastThick then return end
    lastThick = thick
    local spread = (thick - 2) * 0.0055
    for _, it in ipairs(ringItems) do
        if it.n > 1 then
            local t = ((it.idx - 1) / (it.n - 1)) * 2 - 1
            local sc = it.base * (1 + t * spread * it.coef)
            if math.abs(sc - it.ls) > 0.0004 then
                it.ls = sc
                it.obj.Size = UDim2.fromScale(sc, sc)
            end
        end
    end
    local dotSize = 3.5 + thick * 0.65
    for i = 1, DOT_HALO_N + DOT_MID_N do
        local d = circleDots[i]
        if d and d.f and math.abs((d.size or 0) - dotSize) > 0.05 then
            d.size = dotSize
            d.f.Size = UDim2.fromOffset(dotSize, dotSize)
        end
    end
    local diaSize = 8 + thick * 1.35
    for i = 1, DIAMOND_N do
        local d = circleDiamonds[i]
        if d and d.f and math.abs((d.size or 0) - diaSize) > 0.05 then
            d.size = diaSize
            d.f.Size = UDim2.fromOffset(diaSize, diaSize)
        end
    end
    local function setMarkerSize(m, sz)
        if m and m.f and math.abs((m.size or 0) - sz) > 0.05 then
            m.size = sz
            m.f.Size = UDim2.fromOffset(sz, sz)
        end
    end
    local starHaloS = 5.5 + thick * 0.72
    local starNodeS = 2.8 + thick * 0.40
    local starSparkS = 2.2 + thick * 0.28
    local starCoreS = 4.5 + thick * 0.70
    for i = 1, STAR_MAX do
        setMarkerSize(starNodeHalo[i], starHaloS)
        setMarkerSize(starNode[i], starNodeS)
    end
    for i = 1, STAR_SPARK_N do setMarkerSize(starSparks[i], starSparkS) end
    setMarkerSize(starCore, starCoreS)
end


local DISC_STYLE_CFG = {
    clean = { rings = {}, ticks = false, dots = 0, diamonds = false, star = false },
    halo = { rings = { 3, 11 }, ticks = false, dots = 0, diamonds = false, star = false },
    pulse = { rings = { 3, 5, 6 }, ticks = false, dots = 0, diamonds = false, star = false, pulse = true },
    rings = { rings = { 3, 5, 6, 8, 9 }, ticks = false, dots = 0, diamonds = false, star = false },
    tech = { rings = { 4, 7, 11 }, ticks = true, dots = 8, diamonds = false, star = false },
    ["star"] = { rings = { 3, 11 }, ticks = false, dots = 0, diamonds = false, star = true, starRel = 0.34 },
    orbit = { rings = { 3, 5, 9 }, ticks = false, dots = 10, diamonds = true, star = false },
    rune = { rings = { 3, 5, 6, 9, 11 }, ticks = true, dots = 0, diamonds = false, star = false },
    sun = { rings = { 3, 4, 5, 6, 8 }, ticks = true, dots = 0, diamonds = false, star = true, starRel = 0.30 },
    bloom = { rings = { 3, 5, 6, 9, 11 }, ticks = false, dots = 6, diamonds = false, star = false },
    vortex = { rings = { 3, 5, 6, 8, 9, 11 }, ticks = false, dots = 8, diamonds = false, star = true, starRel = 0.27 },
    grid = { rings = { 4, 7 }, ticks = true, dots = 0, diamonds = false, star = false },
}

local function renderCircle(now)
    if not Config.circle.on then
        hideCircle()
        return
    end
    if not ringCreated then
        if now - lastCircleCreateTry < 0.5 then hideCircle(); return end
        lastCircleCreateTry = now
        if not createCircleObjects() then hideCircle(); return end
    end
    local ch = LP.Character
    local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso"))
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not root or (hum and hum.Health <= 0) then
        diag.root = false
        hideCircle()
        return
    end
    local cam = Workspace.CurrentCamera
    if not cam then
        hideCircle()
        return
    end
    diag.root = true
    activeCam = cam

    local ccfg = Config.circle
    local r = ccfg.radius
    local posMode = ccfg.position or 1
    local targetCenter
    if posMode == 2 then
        targetCenter = root.Position + Vector3.new(0, 2.55, 0)
    elseif posMode == 3 then
        targetCenter = root.Position - Vector3.new(0, 3.05, 0)
    else
        -- On ground: raycast to the actual floor so the ring stays planted
        -- while the character is in the air instead of following the feet.
        local gp = groundPointBelow(root, ch)
        if gp then
            lastGroundCenter = gp
            targetCenter = gp
        elseif lastGroundCenter then
            targetCenter = Vector3.new(root.Position.X, lastGroundCenter.Y, root.Position.Z)
        else
            targetCenter = root.Position - Vector3.new(0, 2.8, 0)
        end
    end

    -- Walk delay: platform trails behind while moving.
    local delayCfg = clamp(ccfg.walkDelay or 0, 0, 1)
    if delayCfg <= 0.001 then
        smoothCenter = targetCenter
    else
        if not smoothCenter or (smoothCenter - targetCenter).Magnitude > 80 then
            smoothCenter = targetCenter
        else
            local dt = clamp(now - (lastCenterAt or now), 0, 0.1)
            local k = 1 - math.exp(-dt / math.max(delayCfg * 0.65, 0.02))
            smoothCenter = smoothCenter:Lerp(targetCenter, k)
        end
    end
    lastCenterAt = now
    local center = smoothCenter or targetCenter

    local pc = cam:WorldToViewportPoint(center)
    if pc.Z <= 0 then
        hideCircle()
        return
    end

    -- ground-plane axes of the camera -> screen-space ellipse axes
    local cf = cam.CFrame
    local rv = cf.RightVector
    local rx, rz = rv.X, rv.Z
    local rm = math.sqrt(rx * rx + rz * rz)
    if rm < 0.001 then rx, rz, rm = 1, 0, 1 end
    rx, rz = rx / rm, rz / rm
    local lv = cf.LookVector
    local fx, fz = lv.X, lv.Z
    local fm = math.sqrt(fx * fx + fz * fz)
    if fm < 0.001 then fx, fz = -rz, rx else fx, fz = fx / fm, fz / fm end

    local pR = cam:WorldToViewportPoint(center + Vector3.new(rx * r, 0, rz * r))
    local pL = cam:WorldToViewportPoint(center - Vector3.new(rx * r, 0, rz * r))
    local pF = cam:WorldToViewportPoint(center + Vector3.new(fx * r, 0, fz * r))
    local pB = cam:WorldToViewportPoint(center - Vector3.new(fx * r, 0, fz * r))

    local cx = (pR.X + pL.X) * 0.5
    local cy = (pF.Y + pB.Y) * 0.5
    local W = math.abs(pR.X - pL.X)
    local H = math.abs(pF.Y - pB.Y)
    if W ~= W or H ~= H or cx ~= cx or cy ~= cy then
        hideCircle()
        return
    end
    W = clamp(W, 24, 3600)
    H = clamp(H, W * 0.07, W * 1.05)

    -- Tilt while moving: lean/squash the platform along camera-space velocity.
    local tiltAngle = 0
    local dtTilt = clamp(now - prevTiltAt, 0.001, 0.1)
    prevTiltAt = now
    if prevRootPos then
        local vel = (root.Position - (prevRootPos :: Vector3)) / dtTilt
        local speed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
        if speed > 40 then speed = 0 end
        local vr = vel.X * rx + vel.Z * rz
        local vf = vel.X * fx + vel.Z * fz
        local k = 1 - math.exp(-dtTilt * 10)
        tiltR = tiltR + (vr - tiltR) * k
        tiltF = tiltF + (vf - tiltF) * k
        if ccfg.tilt then
            local sp = clamp(speed / 16, 0, 1)
            H = H * (1 - 0.16 * sp)
            tiltAngle = clamp(tiltR / 16, -1, 1) * 9
        else
            tiltR, tiltF = 0, 0
        end
    end
    prevRootPos = root.Position

    H = math.max(H, W * 0.07)
    local wrap = ringWrap
    if not circleShown then
        circleShown = true
        wrap.Visible = true
    end
    wrap.Position = UDim2.fromOffset(cx, cy)
    if math.abs(W - lastWrapW) > 0.25 or math.abs(H - lastWrapH) > 0.25 then
        lastWrapW, lastWrapH = W, H
        wrap.Size = UDim2.fromOffset(W, H)
    end
    if math.abs(tiltAngle - lastWrapRot) > 0.05 then
        lastWrapRot = tiltAngle
        wrap.Rotation = tiltAngle
    end

    applyCircleThickness()

    local v = VARIANTS[ccfg.variant] or VARIANTS[1]
    local spin = now * ccfg.speed
    local cA, cB = v.a, v.b
    if ccfg.rainbow then
        local hue = (now * 0.09) % 1
        cA = Color3.fromHSV(hue, 0.72, 1)
        cB = Color3.fromHSV((hue + 0.12) % 1, 0.45, 1)
    elseif ccfg.customColor then
        cA = ccfg.color or DEFAULT_CHAMS_COLOR
        cB = lerpColor(cA, Color3.new(1, 1, 1), 0.45)
    end
    local glowOn = ccfg.glow ~= false
    local platform = ccfg.platform or 3
    local isDisk = platform == 2 or platform == 3
    local plainDisk = platform == 2
    local isDetailed = platform ~= 2
    local discCfg = plainDisk and (DISC_STYLE_CFG[v.discStyle or "clean"] or DISC_STYLE_CFG.clean) or DISC_STYLE_CFG.clean
    local pulse = sin(now * 2.2)
    local transparency = clamp(ccfg.transparency or 0.35, 0, 0.92)
    local discOpacity = 1 - transparency
    local ringOpacity = 1 - transparency * 0.55
    local whiteCol = lerpColor(cB, Color3.new(1, 1, 1), 0.62)

    -- Filled disk layers (Disk / Disk + Symbols).
    for di, spec in ipairs(DISC_SPECS) do
        local d = discLayers[di]
        if d then
            local visible = isDisk and (glowOn or not spec.glow)
            if d.vis ~= visible then
                d.vis = visible
                d.obj.Visible = visible
            end
            if visible then
                local col = cA
                if spec.col == "B" then col = cB elseif spec.col == "W" then col = whiteCol end
                local a = spec.alpha * discOpacity
                if plainDisk and discCfg.pulse and di >= 3 then
                    a = a * (1 + 0.42 * pulse * (di - 2) * 0.3)
                elseif spec.pulse then
                    a = a * (1 + spec.pulse * pulse * 2)
                end
                local tr = 1 - clamp(a, 0, 1)
                if d.lc ~= col then d.lc = col; d.obj.ImageColor3 = col end
                if math.abs(tr - d.lt) > 0.004 then d.lt = tr; d.obj.ImageTransparency = tr end
            end
        end
    end

    -- Ring layers. In plain Disk mode only the variant's disc style layers show.
    for _, it in ipairs(ringItems) do
        local visible
        if plainDisk then
            if it.si <= 2 then
                visible = glowOn
            else
                visible = discCfg.rings[it.si] == true and (glowOn or not it.glow)
            end
        else
            visible = isDetailed and (glowOn or not it.glow)
        end
        if it.vis ~= visible then
            it.vis = visible
            it.obj.Visible = visible
        end
        if visible then
            local col = it.col == "B" and cB or cA
            if it.lc ~= col then it.lc = col; it.obj.ImageColor3 = col end
            local alpha = 1 - clamp(it.trans + (it.pulse > 0 and it.pulse * pulse or 0), 0, 1)
            alpha = alpha * ringOpacity
            if plainDisk and discCfg.pulse and it.si >= 3 then
                alpha = clamp(alpha * (1 + 0.30 * pulse), 0, 1)
            end
            local tr = clamp(1 - alpha, 0, 1)
            if math.abs(tr - it.lt) > 0.004 then it.lt = tr; it.obj.ImageTransparency = tr end
        end
    end

    local hw, hh = W * 0.5, H * 0.5
    local function ex(rel, ang)
        return cx + cos(ang) * hw * rel, cy + sin(ang) * hh * rel
    end

    local glyphs = v.glyphs
    local showGlyphs = isDetailed and ccfg.symbols and glyphs and #glyphs > 0
    renderFlatGlyphs(center, r, spin, cA, cB, ringOpacity, showGlyphs, glyphs)

    if plainDisk then
        local dotCount = math.min(#circleDots, discCfg.dots or 0)
        for i = 1, #circleDots do
            local d = circleDots[i]
            if d then
                if i <= dotCount then
                    local x, y = ex(1.16, -spin * 1.15 + ((i - 1) / dotCount) * 2 * pi)
                    markerSet(d, x, y, (i % 2 == 0) and cB or cA)
                else
                    markerHide(d)
                end
            end
        end
    else
        for i = 1, DOT_HALO_N do
            local d = circleDots[i]
            if d then
                if isDetailed then
                    local x, y = ex(1.15, -spin * 1.15 + ((i - 1) / DOT_HALO_N) * 2 * pi)
                    markerSet(d, x, y, cB)
                else
                    markerHide(d)
                end
            end
        end
        for i = 1, DOT_MID_N do
            local d = circleDots[DOT_HALO_N + i]
            if d then
                if isDetailed then
                    local x, y = ex(0.72, spin * 1.45 + ((i - 1) / DOT_MID_N) * 2 * pi)
                    markerSet(d, x, y, cA)
                else
                    markerHide(d)
                end
            end
        end
    end

    local showDiamonds = (isDetailed) or (plainDisk and discCfg.diamonds)
    for i = 1, DIAMOND_N do
        local d = circleDiamonds[i]
        if d then
            if showDiamonds then
                local rad = plainDisk and 1.36 or 1.41
                local spd = plainDisk and 0.55 or -0.42
                local x, y = ex(rad, spin * spd + ((i - 1) / DIAMOND_N) * 2 * pi)
                markerSet(d, x, y, cB)
            else
                markerHide(d)
            end
        end
    end

    local thick = clamp(ccfg.thickness or 8, 2, 10)
    local tickThick = 1.4 + thick * 0.28
    local showTicks = isDetailed or (plainDisk and discCfg.ticks)
    for i = 1, TICK_N do
        local h = circleTicks[i]
        if h then
            if showTicks then
                local a0 = spin * 0.16 + ((i - 1) / TICK_N) * 2 * pi
                local x0, y0 = ex(1.085, a0)
                local x1, y1 = ex(1.185, a0)
                lineSet(h, Vector2.new(x0, y0), Vector2.new(x1, y1), cA, 0.58 * ringOpacity, tickThick)
            else
                lineHide(h)
            end
        end
    end

    -- Detailed inner star: 3-layer primary (glow/body/white core),
    -- 2-layer counter-rotating echo, vertex nodes, rim polygon, travelling sparks.
    -- In plain Disk mode only the variant's "star" styles draw a smaller core star.
    local starN = math.floor(clamp(v.star or 0, 0, STAR_MAX))
    local starCount = 0
    local showStar = starN >= 3 and (isDetailed or (plainDisk and discCfg.star))
    if showStar then
        starCount = starN * (STAR_LAYERS + STAR_ECHO_LAYERS + 1) + starN * 2 + STAR_SPARK_N + 1
        local pulseAmp = (0.86 + 0.10 * pulse) * ringOpacity
        local whiteish = lerpColor(cB, Color3.new(1, 1, 1), 0.58)
        local softer = lerpColor(cA, Color3.new(1, 1, 1), 0.25)
        local outerRel = plainDisk and (discCfg.starRel or 0.34) or 0.435
        local echoRel = plainDisk and outerRel * 0.56 or 0.255
        local step = 2 * pi / starN
        local spinStar = spin * 0.55
        local echoSpin = plainDisk and (spin * 0.42 + 0.35) or (-spin * 0.36 + 0.35)
        local glowTh = math.max(4.0, thick * 1.75)
        local midTh = math.max(2.2, thick * 0.82)
        local coreTh = math.max(1.15, thick * 0.30)
        local echoGlowTh = math.max(2.6, thick * 0.95)
        local echoCoreTh = math.max(1.0, thick * 0.24)
        local polyTh = math.max(1.0, thick * 0.22)

        -- primary layered {starN/2} star polygon (glow -> body -> white-hot core)
        for i = 1, starN do
            local a0 = spinStar + (i - 1) * step
            local a1 = spinStar + ((i + 1) % starN) * step
            local x0, y0 = ex(outerRel, a0)
            local x1, y1 = ex(outerRel, a1)
            local p0, p1 = Vector2.new(x0, y0), Vector2.new(x1, y1)
            if glowOn then
                lineSet(starPrimary[1][i], p0, p1, cA, 0.16 * pulseAmp, glowTh)
            else
                lineHide(starPrimary[1][i])
            end
            lineSet(starPrimary[2][i], p0, p1, cB, 0.58 * pulseAmp, midTh)
            lineSet(starPrimary[3][i], p0, p1, whiteish, 0.94 * pulseAmp, coreTh)
        end
        for i = starN + 1, STAR_MAX do
            lineHide(starPrimary[1][i])
            lineHide(starPrimary[2][i])
            lineHide(starPrimary[3][i])
        end

        -- inner echo star, counter-rotating (plain Disk uses a co-rotating echo)
        for i = 1, starN do
            local a0 = echoSpin + (i - 1) * step
            local a1 = echoSpin + ((i + 1) % starN) * step
            local x0, y0 = ex(echoRel, a0)
            local x1, y1 = ex(echoRel, a1)
            local p0, p1 = Vector2.new(x0, y0), Vector2.new(x1, y1)
            if glowOn then
                lineSet(starEcho[1][i], p0, p1, cA, 0.20 * ringOpacity, echoGlowTh)
            else
                lineHide(starEcho[1][i])
            end
            lineSet(starEcho[2][i], p0, p1, softer, 0.70 * ringOpacity, echoCoreTh)
        end
        for i = starN + 1, STAR_MAX do
            lineHide(starEcho[1][i])
            lineHide(starEcho[2][i])
        end

        -- faint N-gon rim joining the primary vertices
        for i = 1, starN do
            local a0 = spinStar + (i - 1) * step
            local a1 = spinStar + (i % starN) * step
            local x0, y0 = ex(outerRel, a0)
            local x1, y1 = ex(outerRel, a1)
            lineSet(starPoly[i], Vector2.new(x0, y0), Vector2.new(x1, y1), cA, 0.34 * ringOpacity, polyTh)
        end
        for i = starN + 1, STAR_MAX do lineHide(starPoly[i]) end

        -- vertex nodes: soft halo dot + bright core dot
        for i = 1, starN do
            local a0 = spinStar + (i - 1) * step
            local x, y = ex(outerRel, a0)
            markerSet(starNodeHalo[i], x, y, cA)
            markerSet(starNode[i], x, y, whiteish)
        end
        for i = starN + 1, STAR_MAX do
            markerHide(starNodeHalo[i])
            markerHide(starNode[i])
        end

        -- energy sparks travelling around the star edges
        for i = 1, STAR_SPARK_N do
            local t = (spin * 0.9 + (i - 1) / STAR_SPARK_N) % 1
            local f = t * starN
            local ei = math.floor(f) + 1
            local frac = f - math.floor(f)
            local a0 = spinStar + (ei - 1) * step
            local a1 = spinStar + ((ei + 1) % starN) * step
            local x0, y0 = ex(outerRel, a0)
            local x1, y1 = ex(outerRel, a1)
            markerSet(starSparks[i], x0 + (x1 - x0) * frac, y0 + (y1 - y0) * frac, whiteish)
        end

        markerSet(starCore, cx, cy, whiteish)
    else
        for l = 1, STAR_LAYERS do
            for i = 1, STAR_MAX do lineHide(starPrimary[l][i]) end
        end
        for l = 1, STAR_ECHO_LAYERS do
            for i = 1, STAR_MAX do lineHide(starEcho[l][i]) end
        end
        for i = 1, STAR_MAX do
            lineHide(starPoly[i])
            markerHide(starNodeHalo[i])
            markerHide(starNode[i])
        end
        for i = 1, STAR_SPARK_N do markerHide(starSparks[i]) end
        markerHide(starCore)
    end

    renderSmoke(center, r, spin, cA, cB)

    diag.proj = 5
    diag.lines = #ringItems + GLYPH_N + GLYPH_INNER_N + DOT_HALO_N + DOT_MID_N
        + DIAMOND_N + TICK_N + starCount
end

local function renderJumpAll(now)
    local ch = LP.Character
    local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso"))
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    updateJumpCircle(now, root, hum, ch)
    renderJumpCircle(now)
end

    return {
        render = renderCircle,
        renderJump = renderJumpAll,
        prewarmJump = ensureJumpObjects,
        destroy = destroyCircle,
        hide = hideCircle,
        hideJump = hideJumpCircle,
        quantColor = quantColor,
        project = project,
        setCam = function(c) activeCam = c end,
    }
end)()

--==============================================================
-- character particles (local sparkle aura)
--==============================================================
local auraPart, auraEmitter, auraSig = nil, nil, ""

local function destroyAura()
    if auraPart then pcall(function() auraPart:Destroy() end) end
    auraPart, auraEmitter, auraSig = nil, nil, ""
end

local function ensureAura()
    local cam = Workspace.CurrentCamera
    if not cam then destroyAura(); return nil end
    if auraPart and auraPart.Parent == cam and auraEmitter then return auraPart, auraEmitter end
    destroyAura()
    local ok = pcall(function()
        local p = Instance.new("Part")
        p.Name = rnd(12)
        p.Size = Vector3.new(1, 1, 1)
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Transparency = 1
        p.Massless = true
        p.Parent = cam
        local a = Instance.new("Attachment")
        a.Name = "Aura"
        a.Parent = p
        local e = Instance.new("ParticleEmitter")
        e.Name = "Sparkles"
        e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        e.Enabled = false
        e.Parent = a
        auraPart, auraEmitter = p, e
    end)
    if not ok then destroyAura(); return nil end
    return auraPart, auraEmitter
end

local function renderAura(now)
    local cfg = Config.aura
    if not cfg or not cfg.on then
        destroyAura()
        return
    end
    local ch = LP.Character
    local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso"))
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not root or (hum and hum.Health <= 0) then
        destroyAura()
        return
    end
    local p, e = ensureAura()
    if not p or not e then return end
    local height = clamp(cfg.height or 0.4, -1.5, 3)
    p.CFrame = root.CFrame * CFrame.new(0, height, 0)
    local rate = clamp(cfg.rate or 8, 0, 60)
    local life = clamp(cfg.life or 1.1, 0.2, 4)
    local size = clamp(cfg.size or 0.5, 0.05, 3)
    local speed = clamp(cfg.speed or 1.0, 0, 8)
    local col = cfg.color or Color3.fromRGB(255, 180, 215)
    if cfg.rainbow then col = Color3.fromHSV((now * 0.12) % 1, 0.65, 1) end
    col = circleFx.quantColor(col)
    local sig = string.format("%.1f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f",
        rate, life, size, speed, col.R, col.G, col.B)
    if sig == auraSig and e.Enabled == (rate > 0) then return end
    auraSig = sig
    e.Rate = rate
    e.Lifetime = NumberRange.new(life * 0.7, life * 1.3)
    e.Speed = NumberRange.new(speed * 0.4, speed * 1.4)
    e.SpreadAngle = Vector2.new(180, 180)
    e.Acceleration = Vector3.new(0, 1.2, 0)
    e.Drag = 1.2
    e.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, size * 0.4),
        NumberSequenceKeypoint.new(0.4, size),
        NumberSequenceKeypoint.new(1, 0),
    })
    e.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.25),
        NumberSequenceKeypoint.new(0.6, 0.45),
        NumberSequenceKeypoint.new(1, 1),
    })
    e.Color = ColorSequence.new(col)
    e.LightEmission = 0.75
    e.LightInfluence = 0.2
    e.Rotation = NumberRange.new(0, 360)
    e.RotSpeed = NumberRange.new(-60, 60)
    e.ZOffset = 0.3
    e.Enabled = rate > 0
end

--==============================================================
-- local player smoke (camera-parented, local-only, other players)
--==============================================================
local PS_EMITTERS = 12
local psPart, psAtts, psEmitters = nil, {}, {}
local psSig = ""

local function destroyPlayerSmoke()
    if psPart then pcall(function() psPart:Destroy() end) end
    psPart, psAtts, psEmitters = nil, {}, {}
    psSig = ""
end

local function ensurePlayerSmoke()
    local cam = Workspace.CurrentCamera
    if not cam then destroyPlayerSmoke(); return false end
    if psPart and psPart.Parent == cam then return true end
    destroyPlayerSmoke()
    local ok = pcall(function()
        local p = Instance.new("Part")
        p.Name = rnd(12)
        p.Size = Vector3.new(1, 1, 1)
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Transparency = 1
        p.Massless = true
        p.Parent = cam
        psPart = p
        for i = 1, PS_EMITTERS do
            local a = Instance.new("Attachment")
            a.Name = "P" .. i
            a.Parent = p
            local e = Instance.new("ParticleEmitter")
            e.Name = "S" .. i
            e.Texture = "rbxasset://textures/particles/smoke_main.dds"
            e.Enabled = false
            e.Parent = a
            psAtts[i] = a
            psEmitters[i] = e
        end
    end)
    if not ok then destroyPlayerSmoke(); return false end
    return psPart ~= nil
end

local function setupPlayerSmokeEmitter(e, cfg, style, i, now)
    local life = clamp(cfg.life or 2.4, 0.3, 6)
    local size = clamp(cfg.size or 3.2, 0.5, 10)
    local rise = clamp(cfg.rise or 3.2, -2, 8)
    local spread = clamp(cfg.spread or 20, 1, 90)
    local opacity = clamp(cfg.opacity or 0.55, 0.02, 1)
    local col = cfg.color or Color3.fromRGB(255, 205, 235)
    if cfg.rainbow then
        col = Color3.fromHSV((now * 0.10 + (i - 1) * 0.083) % 1, 0.62, 1)
    end
    col = circleFx.quantColor(col)

    local sizeSeq, transSeq, lifeMin, lifeMax, speedMin, speedMax
    local accelY, drag, spreadX, spreadY, rotSpd
    if style == 2 then
        -- Aura: thick billowing cloud wrapped around the body
        spreadX, spreadY = 180, 180
        speedMin, speedMax = 0.35, 1.6 + rise * 0.22
        accelY, drag = rise * 0.24, 1.35
        lifeMin, lifeMax = life * 0.55, life * 0.95
        rotSpd = 70
        sizeSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, size * 0.28),
            NumberSequenceKeypoint.new(0.35, size * 0.72),
            NumberSequenceKeypoint.new(1, size * 1.20),
        })
        transSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1 - opacity * 0.85),
            NumberSequenceKeypoint.new(0.28, 1 - opacity),
            NumberSequenceKeypoint.new(0.72, 1 - opacity * 0.48),
            NumberSequenceKeypoint.new(1, 1),
        })
    elseif style == 3 then
        -- Storm: wide, fast, churning cloud
        spreadX, spreadY = math.min(spread * 1.4, 160), math.min(spread * 1.9, 180)
        speedMin, speedMax = 1.0, 3.0 + rise * 0.40
        accelY, drag = rise * 0.55, 0.45
        lifeMin, lifeMax = life * 0.90, life * 1.45
        rotSpd = 120
        sizeSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, size * 0.35),
            NumberSequenceKeypoint.new(0.30, size * 0.95),
            NumberSequenceKeypoint.new(0.72, size * 1.40),
            NumberSequenceKeypoint.new(1, size * 1.80),
        })
        transSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1 - opacity),
            NumberSequenceKeypoint.new(0.20, 1 - opacity * 0.88),
            NumberSequenceKeypoint.new(0.68, 1 - opacity * 0.45),
            NumberSequenceKeypoint.new(1, 1),
        })
    else
        -- Column: tall rising plume readable from far away
        spreadX, spreadY = math.min(spread * 0.45, 90), math.min(spread * 0.75, 90)
        speedMin, speedMax = 0.45, 1.2 + rise * 0.22
        accelY, drag = rise, 0.60
        lifeMin, lifeMax = life * 0.78, life * 1.25
        rotSpd = 42
        sizeSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, size * 0.42),
            NumberSequenceKeypoint.new(0.28, size * 0.88),
            NumberSequenceKeypoint.new(0.70, size * 1.25),
            NumberSequenceKeypoint.new(1, size * 1.62),
        })
        transSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1 - opacity * 0.95),
            NumberSequenceKeypoint.new(0.20, 1 - opacity),
            NumberSequenceKeypoint.new(0.68, 1 - opacity * 0.55),
            NumberSequenceKeypoint.new(1, 1),
        })
    end

    e.Rate = clamp(cfg.rate or 12, 0, 60)
    e.Lifetime = NumberRange.new(lifeMin, lifeMax)
    e.Speed = NumberRange.new(speedMin, speedMax)
    e.SpreadAngle = Vector2.new(spreadX, spreadY)
    e.Acceleration = Vector3.new(0, accelY, 0)
    e.Drag = drag
    e.Size = sizeSeq
    e.Transparency = transSeq
    e.Color = ColorSequence.new(col)
    e.LightEmission = 0.28
    e.LightInfluence = 0.60
    e.Rotation = NumberRange.new(0, 360)
    e.RotSpeed = NumberRange.new(-rotSpd, rotSpd)
    e.EmissionDirection = Enum.NormalId.Top
    e.ZOffset = 0.15
end

local function renderPlayerSmoke(now)
    local cfg = Config.playerSmoke
    local rate = cfg and clamp(cfg.rate or 0, 0, 60) or 0
    if not cfg or not cfg.on or rate <= 0 then
        if psSig ~= "" then psSig = "" end
        for i = 1, PS_EMITTERS do
            local e = psEmitters[i]
            if e and e.Enabled then e.Enabled = false end
        end
        return
    end
    if not ensurePlayerSmoke() then return end
    psPart.CFrame = CFrame.new()

    local cam = Workspace.CurrentCamera
    local myCh = LP.Character
    local myRoot = myCh and (myCh:FindFirstChild("HumanoidRootPart") or myCh:FindFirstChild("Torso"))
    local origin = (myRoot and myRoot.Position) or (cam and cam.CFrame.Position)
    local maxDist = clamp(cfg.range or 450, 20, 1500)
    local targets, count = {}, 0
    local players = Players:GetPlayers()
    for i = 1, #players do
        local plr = players[i]
        if plr ~= LP then
            local ch = plr.Character
            local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso"))
            if root and root:IsA("BasePart") then
                local hum = ch:FindFirstChildOfClass("Humanoid")
                local pos = root.Position
                if (not hum or hum.Health > 0) and (not origin or (pos - origin).Magnitude <= maxDist) then
                    if count < PS_EMITTERS then
                        count = count + 1
                        targets[count] = pos
                    end
                end
            end
        end
    end

    local style = math.floor(clamp(cfg.style or 1, 1, 3) + 0.5)
    local base = circleFx.quantColor(cfg.color or Color3.fromRGB(255, 205, 235))
    local rainbowKey = cfg.rainbow and (math.floor(now * 8) % 80) or -1
    local sig = string.format("%d|%.1f|%.2f|%.2f|%.2f|%.1f|%.2f|%.2f|%.3f|%.3f|%.3f|%d",
        style, rate, clamp(cfg.life or 2.4, 0.3, 6), clamp(cfg.size or 3.2, 0.5, 10),
        clamp(cfg.rise or 3.2, -2, 8), clamp(cfg.spread or 20, 1, 90),
        clamp(cfg.opacity or 0.55, 0.02, 1), clamp(cfg.height or 0.4, -3, 4),
        base.R, base.G, base.B, rainbowKey)
    if sig ~= psSig then
        psSig = sig
        for i = 1, PS_EMITTERS do
            local e = psEmitters[i]
            if e then setupPlayerSmokeEmitter(e, cfg, style, i, now) end
        end
    end
    local height = clamp(cfg.height or 0.4, -3, 4)
    for i = 1, PS_EMITTERS do
        local e = psEmitters[i]
        if e then
            local on = i <= count
            if e.Enabled ~= on then e.Enabled = on end
            if on then
                local pos = targets[i]
                local a = psAtts[i]
                if a then
                    a.Position = Vector3.new(pos.X, pos.Y + height + (style == 3 and 0.6 or 0), pos.Z)
                end
            end
        end
    end
end

--==============================================================
-- bullet tracers (outer glow + white-hot core)
--==============================================================
local TRACER_POOL = 10
local tracerSlots, tracerCursor = {}, 0

local function initTracerPool()
    local pool = {}
    for i = 1, TRACER_POOL do
        pool[i] = {
            bloom = makeLine(10),
            glow = makeLine(6),
            core = makeLine(3),
        }
    end
    return pool
end
local tracerLines = initTracerPool()

local function tracerColor()
    if Config.tracer.useCustom then return Config.tracer.customColor end
    local entry = TRACER_COLORS[Config.tracer.colorIndex] or TRACER_COLORS[1]
    return entry.color
end

local function addTracer(fromPos, toPos, color)
    if not Config.tracer.on then return end
    tracerCursor = (tracerCursor % TRACER_POOL) + 1
    local s = tracerSlots[tracerCursor]
    if not s then s = {}; tracerSlots[tracerCursor] = s end
    s.from, s.to = fromPos, toPos
    s.born = clock()
    s.color = color or tracerColor()
    s.active = true
end

local function renderTracers(now)
    for i = 1, TRACER_POOL do
        local s, pair = tracerSlots[i], tracerLines[i]
        if pair then
            local coreH, glowH, bloomH = pair.core, pair.glow, pair.bloom
            if s and s.active and Config.tracer.on then
                local age = now - s.born
                local life = math.max(Config.tracer.life or 0.65, 0.02)
                if age > life then
                    s.active = false
                    lineHide(coreH)
                    lineHide(glowH)
                    lineHide(bloomH)
                else
                    local a, b = circleFx.project(s.from), circleFx.project(s.to)
                    if a and b and (b - a).Magnitude > 1 then
                        local k = age / life
                        local fade = 1 - k
                        local alpha = clamp(fade ^ 1.35, 0.04, 1)
                        local base = s.color
                        local coreCol = lerpColor(base, Color3.new(1, 1, 1), 0.48)
                        local th = (Config.tracer.thickness or 3.2) * (0.65 + 0.35 * fade)
                        lineSet(bloomH, a, b, base, alpha * 0.14, th * 4.2)
                        lineSet(glowH, a, b, base, alpha * 0.42, th * 2.2)
                        lineSet(coreH, a, b, coreCol, alpha, th)
                    else
                        lineHide(coreH)
                        lineHide(glowH)
                        lineHide(bloomH)
                    end
                end
            else
                lineHide(coreH)
                lineHide(glowH)
                lineHide(bloomH)
            end
        end
    end
end

local function muzzlePosition(char, cam)
    if char then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            for _, name in ipairs({ "Muzzle", "Barrel", "Tip", "Handle" }) do
                local ok, p = pcall(function() return tool:FindFirstChild(name, true) end)
                if ok and p and p:IsA("BasePart") then return p.Position end
            end
            for _, d in ipairs(tool:GetDescendants()) do
                if d:IsA("BasePart") then return d.Position end
            end
        end
        local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
        if hand and hand:IsA("BasePart") then return hand.Position end
    end
    return cam.CFrame.Position + cam.CFrame.LookVector * 1.5
        + cam.CFrame.RightVector * 0.4 - cam.CFrame.UpVector * 0.3
end

local lastShotAt, lastFireAt, _lastGunShotAt = 0, -100, -100
local rayParams = nil
do
    local ok, rp = pcall(function()
        local p = RaycastParams.new()
        p.FilterType = Enum.RaycastFilterType.Exclude
        p.IgnoreWater = true
        return p
    end)
    if ok then rayParams = rp end
end

local function makeAimRay(travel)
    local cam = Workspace.CurrentCamera
    if not cam then return nil, nil end
    local origin, dir = cam.CFrame.Position, cam.CFrame.LookVector
    local target = origin + dir * travel
    local ch = LP.Character
    if rayParams then
        local ignore = {}
        if ch then ignore[#ignore + 1] = ch end
        rayParams.FilterDescendantsInstances = ignore
        local ok, hit = pcall(function()
            return Workspace:Raycast(origin, dir * travel, rayParams)
        end)
        if ok and hit then target = hit.Position end
    end
    return muzzlePosition(ch, cam), target
end

local gunHookActive = false

local function onFire(force)
    if not force and gunHookActive then return end
    local now = clock()
    if not force and now - lastShotAt < 0.045 then return end
    lastShotAt = now
    lastFireAt = now
    diag.shots = diag.shots + 1
    local fromPos, toPos = makeAimRay(600)
    if fromPos and toPos then addTracer(fromPos, toPos) end
end

--==============================================================
-- hit sounds
--==============================================================
local HIT_SLOTS = 6
local HIT_LAYERS = 4
local soundPool, slotToken = {}, {}
for si = 1, HIT_SLOTS do
    local set = {}
    for li = 1, HIT_LAYERS do
        local ok, snd = pcall(function()
            local s = Instance.new("Sound")
            s.Volume = 1
            s.Parent = SoundService
            return s
        end)
        if ok and snd then set[li] = snd end
    end
    soundPool[si] = set
    slotToken[si] = -1
end
local soundCursor = 0
local lastHitSoundAt = -100

local function startSoundLayer(s, slot, seq, layer, isKill)
    if not s or not s.Parent then return end
    s.SoundId = layer.id
    s.Volume = clamp((Config.hit.volume or 1) * (layer.vol or 1) * (isKill and 1.08 or 1), 0, 10)
    s.PlaybackSpeed = layer.pitch or 1
    pcall(function() s.TimePosition = 0 end)
    local ok = pcall(function() SoundService:PlayLocalSound(s) end)
    if not ok then pcall(function() s:Play() end) end
    local stopAfter = layer.stop or 0.22
    task.delay(stopAfter, function()
        if slotToken[slot] == seq then
            pcall(function() s:Stop() end)
        end
    end)
end

local function playHitSound(isKill)
    local entry = SOUND_LIST[Config.hit.index] or SOUND_LIST[1]
    if not entry or not entry.layers then return end
    local now = clock()
    if now - lastHitSoundAt < 0.05 then return end
    lastHitSoundAt = now
    soundCursor = (soundCursor % HIT_SLOTS) + 1
    local slot = soundCursor
    local seq = now
    slotToken[slot] = seq
    local set = soundPool[slot]
    if not set then return end
    local layers = entry.layers
    local count = math.min(#layers, HIT_LAYERS)
    for li = 1, count do
        local layer = layers[li]
        local s = set[li]
        if layer and s then
            local delay = layer.delay or 0
            if delay <= 0 then
                startSoundLayer(s, slot, seq, layer, isKill)
            else
                task.delay(delay, function()
                    if slotToken[slot] == seq then
                        startSoundLayer(s, slot, seq, layer, isKill)
                    end
                end)
            end
        end
    end
    diag.hits = diag.hits + 1
end

-- Humanoid tracking is event-driven: one initial scan, then DescendantAdded.
local trackedHumans = setmetatable({}, { __mode = "k" })
local healthMap = setmetatable({}, { __mode = "k" })
local initialScanDone = false
local _lastScanAt = 0
local lastRemoteHitAt = -100

local function addHumanoid(h)
    if not h or trackedHumans[h] then return end
    local model = h.Parent
    if model and Players:GetPlayerFromCharacter(model) == LP then return end
    trackedHumans[h] = true
end

local function scanTargets()
    if initialScanDone then return end
    initialScanDone = true
    local ok, all = pcall(function() return Workspace:GetDescendants() end)
    if not ok or not all then return end
    for _, obj in ipairs(all) do
        if obj:IsA("Humanoid") then addHumanoid(obj) end
    end
end

local function onPossibleHit(hum)
    if not Config.hit.on then return end
    if clock() - lastRemoteHitAt < 0.15 then return end
    if Config.hit.requireFire and (clock() - lastFireAt > 1.0) then return end
    local myCh = LP.Character
    local myRoot = myCh and myCh:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end
    local model = hum.Parent
    local part = nil
    if model and model:IsA("Model") then
        part = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head") or model.PrimaryPart
    elseif model and model:IsA("BasePart") then
        part = model
    end
    if not part or not part:IsA("BasePart") then return end
    if (part.Position - myRoot.Position).Magnitude > Config.hit.range then return end
    playHitSound(hum.Health <= 0)
end

local function checkHits()
    for h in pairs(trackedHumans) do
        if h.Parent then
            local hp = h.Health
            local prev = healthMap[h]
            if prev and hp < prev - 0.5 and hp >= 0 then
                diag.drops = diag.drops + 1
                pcall(onPossibleHit, h)
            end
            healthMap[h] = hp
        else
            healthMap[h] = nil
            trackedHumans[h] = nil
        end
    end
end

--==============================================================
-- GunRemote queue + callbacks + hook
-- __namecall wrapper is pure Lua (no Instance methods before oldNamecall).
--==============================================================
local pendingShots = {}

local function isPoint(t)
    return type(t) == "table"
        and type(t[1]) == "number" and type(t[2]) == "number" and type(t[3]) == "number"
end

local function isGunPayload(payload)
    if type(payload) ~= "table" then return false end
    if not isPoint(payload[1]) then return false end
    local count = 0
    for k, v in pairs(payload) do
        if type(k) ~= "number" or not isPoint(v) then return false end
        count = count + 1
    end
    return count >= 1 and count == #payload
end

local function enqueueShot(points, muzzle, hitPart)
    pendingShots[#pendingShots + 1] = { points = points, muzzle = muzzle, hitPart = hitPart }
end

local function isEnemyHitPart(part)
    if typeof(part) ~= "Instance" then return false end
    local ok, res = pcall(function()
        local model = part:FindFirstAncestorOfClass("Model")
        if not model or model == LP.Character then return false end
        local hum = model:FindFirstChildOfClass("Humanoid")
        if not hum then return false end
        local myCh = LP.Character
        local myRoot = myCh and myCh:FindFirstChild("HumanoidRootPart")
        if myRoot and part:IsA("BasePart")
            and (part.Position - myRoot.Position).Magnitude > Config.hit.range then
            return false
        end
        return true
    end)
    return ok and res == true
end

local function processPendingShots(now)
    if #pendingShots == 0 then return end
    local list = pendingShots
    pendingShots = {}
    local cam = Workspace.CurrentCamera
    local ch = LP.Character
    for i = 1, #list do
        local shot = list[i]
        local points = shot.points
        local from = nil
        if typeof(shot.muzzle) == "Vector3" then
            from = shot.muzzle
        elseif cam then
            from = muzzlePosition(ch, cam)
        end
        local hadPoint = false
        local drawn = 0
        for j = 1, #points do
            if drawn >= 4 then break end
            local pt = points[j]
            if isPoint(pt) then
                hadPoint = true
                if from and Config.tracer.on then
                    addTracer(from, Vector3.new(pt[1], pt[2], pt[3]))
                    drawn = drawn + 1
                end
            end
        end
        if hadPoint then
            lastShotAt = now
            lastFireAt = now
            _lastGunShotAt = now
            diag.shots = diag.shots + 1
        end
        if shot.hitPart ~= nil and Config.hit.on and isEnemyHitPart(shot.hitPart) then
            lastRemoteHitAt = now
            playHitSound(false)
        end
    end
end

local connections = {}
local toolConnections = {}
local stopped = false
local oldNamecall: any, hookMetamethodFn: any, hookInstalled: boolean = nil, nil, false
local hookOldIndex: any, hookOldNewindex: any = nil, nil
local guards = {}
local worldFx, worldBloom, worldBlur, _worldCache = nil, nil, nil, {}
local nebulaSky, nebulaSkyCreated, nebulaVanilla = nil, false, nil

local function bindToolConnections()
    for _, c in ipairs(toolConnections) do pcall(function() c:Disconnect() end) end
    toolConnections = {}
    local char = LP.Character
    if not char then return end
    for _, obj in ipairs(char:GetChildren()) do
        if obj:IsA("Tool") then
            local ok, c = pcall(function() return obj.Activated:Connect(function() onFire() end) end)
            if ok and c then toolConnections[#toolConnections + 1] = c end
        end
    end
    local ok, c = pcall(function()
        return char.ChildAdded:Connect(function(obj)
            if obj:IsA("Tool") then
                local ok2, c2 = pcall(function() return obj.Activated:Connect(function() onFire() end) end)
                if ok2 and c2 then toolConnections[#toolConnections + 1] = c2 end
            end
        end)
    end)
    if ok and c then toolConnections[#toolConnections + 1] = c end
end

local function installHook()
    if hookInstalled then return true end
    local hookmm = getApi("hookmetamethod")
    local getmethod = getApi("getnamecallmethod")
    local ischeck = getApi("checkcaller")
    if type(hookmm) ~= "function" or type(getmethod) ~= "function" then return false end
    local newclosure = getApi("newcclosure")

    local function isCaller()
        if type(ischeck) == "function" then
            return ischeck() == true
        end
        return false
    end

    local function makeClosure(fn)
        if type(newclosure) == "function" then
            local ok, wrapped = pcall(newclosure, fn)
            if ok and type(wrapped) == "function" then return wrapped end
        end
        return fn
    end

    local function isOurWorldFx(obj)
        if obj == nil then return false end
        if obj == worldFx or obj == worldBloom or obj == worldBlur then return true end
        return nebulaSkyCreated == true and obj == nebulaSky
    end

    local function hasOurWorldFx()
        return worldFx ~= nil or worldBloom ~= nil or worldBlur ~= nil
            or (nebulaSkyCreated == true and nebulaSky ~= nil)
    end

    local function wrapper(self, ...)
        local method = getmethod()
        if not isCaller() then
            if self == Lighting then
                if method == "GetChildren" or method == "GetDescendants" then
                    local list = oldNamecall(self, ...)
                    if type(list) == "table" and hasOurWorldFx() then
                        local out, n = {}, 0
                        for i = 1, #list do
                            local c = list[i]
                            if not isOurWorldFx(c) then
                                n = n + 1
                                out[n] = c
                            end
                        end
                        return out
                    end
                    return list
                elseif method == "FindFirstChildOfClass" or method == "FindFirstChildWhichIsA"
                    or method == "FindFirstChild" or method == "WaitForChild" then
                    local found = oldNamecall(self, ...)
                    if isOurWorldFx(found) then return nil end
                    return found
                elseif method == "ClearAllChildren" and hasOurWorldFx() then
                    return nil
                end
            end
            if method == "Kick" and self == LP then
                diag.kicks = diag.kicks + 1
                return nil
            elseif (method == "Destroy" or method == "Remove") and isOurWorldFx(self) then
                return nil
            elseif method == "AddItem" then
                local item = ...
                if isOurWorldFx(item) then return nil end
            elseif method == "FireServer" then
                local a, b, c = ...
                if type(a) == "table" and isGunPayload(a) then
                    enqueueShot(a, b, c)
                end
            end
        end
        return oldNamecall(self, ...)
    end

    local okH, prev = pcall(hookmm, game, "__namecall", makeClosure(wrapper))
    if not okH or prev == nil then return false end
    oldNamecall = prev
    hookMetamethodFn = hookmm
    hookInstalled = true
    gunHookActive = true

    local indexWrapper = makeClosure(function(self, key)
        if not isCaller() then
            local entries = guards[self]
            if entries then
                local entry = entries[key]
                if entry and entry.masked then
                    local masked = entry.masked()
                    if masked ~= nil then return masked end
                end
            end
        end
        if hookOldIndex then return hookOldIndex(self, key) end
        return nil
    end)
    local okI, prevI = pcall(hookmm, game, "__index", indexWrapper)
    if okI and type(prevI) == "function" then
        hookOldIndex = prevI
    else
        hookOldIndex = nil
    end

    local newindexWrapper = makeClosure(function(self, key, value)
        if not isCaller() then
            local entries = guards[self]
            if entries then
                local entry = entries[key]
                if entry and entry.desired then
                    local desired = entry.desired()
                    if desired ~= nil then value = desired end
                end
            end
        end
        if hookOldNewindex then return hookOldNewindex(self, key, value) end
        return nil
    end)
    local okN, prevN = pcall(hookmm, game, "__newindex", newindexWrapper)
    if okN and type(prevN) == "function" then
        hookOldNewindex = prevN
    else
        hookOldNewindex = nil
    end
    return true
end

local function removeHook()
    if not hookInstalled then return end
    if type(hookMetamethodFn) == "function" then
        pcall(function()
            if oldNamecall then hookMetamethodFn(game, "__namecall", oldNamecall) end
            if hookOldIndex then hookMetamethodFn(game, "__index", hookOldIndex) end
            if hookOldNewindex then hookMetamethodFn(game, "__newindex", hookOldNewindex) end
        end)
    end
    hookInstalled = false
    gunHookActive = false
    oldNamecall, hookOldIndex, hookOldNewindex, hookMetamethodFn = nil, nil, nil, nil
    table.clear(guards)
end

-- Per-property guards: game writes are replaced by the desired value and
-- game reads see the vanilla (masked) value so reset/detection loops stay blind.
local function guardProp(obj, prop, getDesired, getMasked)
    if not obj or not hookInstalled then return false end
    local entries = guards[obj]
    if not entries then entries = {}; guards[obj] = entries end
    entries[prop] = { desired = getDesired, masked = getMasked }
    return true
end

local function clearGuards(obj)
    local entries = guards[obj]
    if not entries then return end
    for k in pairs(entries) do entries[k] = nil end
    guards[obj] = nil
end

--==============================================================
-- personal chams (own character outline + soft fill)
--==============================================================
local chamsHighlight, chamsCache = nil, {}

local function destroyChams()
    if chamsHighlight then pcall(function() chamsHighlight:Destroy() end) end
    chamsHighlight, chamsCache = nil, {}
end

local function renderChams()
    if not Config.chams.on then
        destroyChams()
        return
    end
    local ch = LP.Character
    local cam = Workspace.CurrentCamera
    if not ch or not cam then
        destroyChams()
        return
    end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    local alive = (not hum) or hum.Health > 0
    local ok = pcall(function()
        local h: any = chamsHighlight
        if not h or not h.Parent or h.Parent ~= cam then
            if h then pcall(function() h:Destroy() end) end
            h = Instance.new("Highlight")
            h.Name = rnd(14)
            h.Parent = cam
            chamsHighlight = h
            chamsCache = {}
        end
        local col = Config.chams.color or DEFAULT_CHAMS_COLOR
        if Config.chams.rainbow then
            col = Color3.fromHSV((clock() * 0.11) % 1, 0.66, 1)
        end
        local fillCol = lerpColor(col, Color3.new(1, 1, 1), 0.12)
        local outlineT = 1 - clamp(Config.chams.outline or 1, 0, 1)
        local fillT = 1 - clamp(Config.chams.fill or 0.12, 0, 1)
        local depth = Config.chams.alwaysOnTop
            and Enum.HighlightDepthMode.AlwaysOnTop
            or Enum.HighlightDepthMode.Occluded
        if chamsCache.adornee ~= ch then chamsCache.adornee = ch; h.Adornee = ch end
        if chamsCache.col ~= col then
            chamsCache.col = col
            h.OutlineColor = col
            h.FillColor = fillCol
        end
        if chamsCache.outlineT ~= outlineT then
            chamsCache.outlineT = outlineT
            h.OutlineTransparency = outlineT
        end
        if chamsCache.fillT ~= fillT then
            chamsCache.fillT = fillT
            h.FillTransparency = fillT
        end
        if chamsCache.depth ~= depth then chamsCache.depth = depth; h.DepthMode = depth end
        if chamsCache.enabled ~= alive then chamsCache.enabled = alive; h.Enabled = alive end
    end)
    if not ok then destroyChams() end
end

--==============================================================
-- wide striped china hat (local conical hat resting on head, dense stripes
-- converging at apex)
--==============================================================
local HAT_MAX_STRIPES = 128
local hatParts, hatCache, hatCap, hatCam = {}, {}, nil, nil

local function destroyHat()
    for i = 1, #hatParts do
        local p = hatParts[i]
        if p then pcall(function() p:Destroy() end) end
    end
    if hatCap then pcall(function() hatCap:Destroy() end) end
    hatParts, hatCache, hatCap, hatCam = {}, {}, nil, nil
end

-- Each stripe is split into a few short segments so its width follows the
-- cone: wide at the rim, narrowing to a point at the apex. Every segment of
-- one stripe keeps the stripe's color, so the stripes read as vertical bands
-- running up from the rim and converging over the head.
local function hatSegments(stripeCount)
    if stripeCount <= 10 then return 5 end
    if stripeCount <= 24 then return 4 end
    if stripeCount <= 56 then return 3 end
    return 2
end

local function ensureHat(total, cam)
    if hatCam ~= cam then
        destroyHat()
        hatCam = cam
    end
    for i = 1, total do
        if not hatParts[i] or not hatParts[i].Parent then
            local ok, p = pcall(function()
                local part = Instance.new("Part")
                part.Name = rnd(12)
                part.Anchored = true
                part.CanCollide = false
                part.CanQuery = false
                part.CanTouch = false
                part.CastShadow = false
                part.Massless = true
                part.TopSurface = Enum.SurfaceType.Smooth
                part.BottomSurface = Enum.SurfaceType.Smooth
                part.Transparency = 1
                part.Parent = cam
                return part
            end)
            if not ok or not p then destroyHat(); return false end
            hatParts[i] = p
            hatCache[i] = {}
        end
    end
    for i = #hatParts, total + 1, -1 do
        local p = hatParts[i]
        if p then pcall(function() p:Destroy() end) end
        hatParts[i] = nil
        hatCache[i] = nil
    end
    if not hatCap or not hatCap.Parent then
        local ok, cap = pcall(function()
            local part = Instance.new("Part")
            part.Name = rnd(12)
            part.Anchored = true
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            part.CastShadow = false
            part.Massless = true
            part.Shape = Enum.PartType.Ball
            part.TopSurface = Enum.SurfaceType.Smooth
            part.BottomSurface = Enum.SurfaceType.Smooth
            part.Transparency = 1
            part.Parent = cam
            return part
        end)
        if ok and cap then hatCap = cap end
    end
    return true
end

local function renderHat(now)
    if not Config.hat.on then
        destroyHat()
        return
    end
    local ch = LP.Character
    local cam = Workspace.CurrentCamera
    local head = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart"))
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not head or not cam or (hum and hum.Health <= 0) then
        destroyHat()
        return
    end
    local h = Config.hat
    local n = math.floor(clamp(h.bands or 96, 4, HAT_MAX_STRIPES) + 0.5)
    local segs = hatSegments(n)
    local total = n * segs
    if not ensureHat(total, cam) then return end
    local ok = pcall(function()
        local size = clamp(h.size or 1.0, 0.3, 2.5)
        local baseCol = h.color or DEFAULT_HAT_COLOR
        local trans = clamp(h.transparency or 0.22, 0, 0.95)
        local height = clamp(h.height or 0.55, -2, 3)
        local spin = (now * (h.spin or 0.7)) % (2 * math.pi)
        local stripes = h.stripes ~= false
        local mat = h.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
        -- Wide brim resting on the head: much broader than the old cone.
        local baseR = 2.25 * size
        local coneH = 0.95 * size
        local slant = math.sqrt(baseR * baseR + coneH * coneH)
        local segLen = slant / segs
        local thick = clamp(0.04 * size, 0.015, 0.08)
        local overlapLen = 0.03 * size
        local baseCF = head.CFrame * CFrame.new(0, height, 0) * CFrame.Angles(0, spin, 0)
        local baseRot = baseCF.Rotation
        for i = 1, n do
            local ang = ((i - 1) / n) * 2 * math.pi
            local ca, sa = cos(ang), sin(ang)
            -- Tangent across the stripe; slant direction from rim up to apex.
            local vX = Vector3.new(-sa, 0, ca)
            local vY = Vector3.new(-ca * baseR, coneH, -sa * baseR).Unit
            local vZ = vX:Cross(vY)
            local col = baseCol
            if h.rainbow then
                col = Color3.fromHSV((now * 0.10 + (i - 1) / n) % 1, 0.72, 1)
            elseif stripes and i % 2 == 0 then
                col = lerpColor(baseCol, Color3.new(1, 1, 1), 0.52)
            end
            local rotX, rotY, rotZ = baseRot * vX, baseRot * vY, baseRot * vZ
            for j = 1, segs do
                local idx = (i - 1) * segs + j
                local p = hatParts[idx]
                local c = hatCache[idx]
                if p and c then
                    local tMid = (j - 0.5) / segs
                    local rMid = baseR * (1 - tMid)
                    local hMid = coneH * tMid
                    local w = math.max(0.02 * size, (2 * math.pi * rMid / n) * 1.16)
                    local szv = Vector3.new(w, segLen + overlapLen, thick)
                    local pos = baseCF * Vector3.new(ca * rMid, hMid, sa * rMid)
                    local cf = CFrame.fromMatrix(pos, rotX, rotY, rotZ)
                    if c.sz ~= szv then c.sz = szv; p.Size = szv end
                    if c.col ~= col then c.col = col; p.Color = col end
                    if c.trans ~= trans then c.trans = trans; p.Transparency = trans end
                    if c.mat ~= mat then c.mat = mat; p.Material = mat end
                    p.CFrame = cf
                end
            end
            if i == 1 and hatCap then
                local capD = clamp(0.20 * size, 0.08, 0.46)
                local capCol = baseCol
                if h.rainbow then
                    capCol = Color3.fromHSV((now * 0.10) % 1, 0.72, 1)
                end
                local capCF = baseCF * CFrame.new(0, coneH, 0)
                local capSize = Vector3.new(capD, capD, capD)
                if hatCap.Size ~= capSize then hatCap.Size = capSize end
                hatCap.Color = capCol
                hatCap.Transparency = trans
                hatCap.Material = mat
                hatCap.CFrame = capCF
            end
        end
    end)
    if not ok then destroyHat() end
end

--==============================================================
-- world post FX (local CC + Bloom + Blur + ambient, anti-cheat guarded)
--==============================================================
local origAmbient, origOutdoor, origFogColor, origFogStart, origFogEnd, origAmbientSaved = nil, nil, nil, nil, nil, false
local worldGuardsOn = false

local function saveLightingOriginals()
    if origAmbientSaved then return end
    local okA, a = pcall(function() return Lighting.Ambient end)
    local okO, o = pcall(function() return Lighting.OutdoorAmbient end)
    local okFC, fc = pcall(function() return Lighting.FogColor end)
    local okFS, fs = pcall(function() return Lighting.FogStart end)
    local okFE, fe = pcall(function() return Lighting.FogEnd end)
    if okA then origAmbient = a end
    if okO then origOutdoor = o end
    if okFC then origFogColor = fc end
    if okFS then origFogStart = fs end
    if okFE then origFogEnd = fe end
    origAmbientSaved = true
end

local function restoreLightingOriginals()
    if not origAmbientSaved then return end
    if origAmbient then pcall(function() Lighting.Ambient = origAmbient end) end
    if origOutdoor then pcall(function() Lighting.OutdoorAmbient = origOutdoor end) end
    if origFogColor then pcall(function() Lighting.FogColor = origFogColor end) end
    if origFogStart then pcall(function() Lighting.FogStart = origFogStart end) end
    if origFogEnd then pcall(function() Lighting.FogEnd = origFogEnd end) end
    origAmbient, origOutdoor, origFogColor, origFogStart, origFogEnd = nil, nil, nil, nil, nil
    origAmbientSaved = false
end

local function fogCfgStart()
    return clamp(Config.world.fogStart or 40, 0, 100000)
end

local function fogCfgEnd()
    return clamp(Config.world.fogEnd or 500, fogCfgStart() + 1, 100000)
end

local function syncProp(obj, prop, value)
    local ok, cur = pcall(function() return obj[prop] end)
    if ok and cur == value then return end
    pcall(function() obj[prop] = value end)
end

local function captureVanilla(obj, props)
    local out = {}
    for _, prop in ipairs(props) do
        local ok, v = pcall(function() return obj[prop] end)
        if ok then out[prop] = v end
    end
    return out
end

-- Anti-cheat-guarded Nebula sky: six cubemap faces per palette. The faces are
-- applied to the game's own Sky when present (captured + restored on disable)
-- or to a hidden local Sky when the map has none. Every write the game makes
-- to the guarded properties is forced back to the nebula value, while game
-- reads through __index see the vanilla values so reset/detection loops stay
-- blind. Destroy / ClearAllChildren / GetChildren paths are shielded above.
local NEBULA_PALETTES = {
    { name = "Purple nebula", faces = {
        SkyboxBk = "rbxassetid://159454299", SkyboxDn = "rbxassetid://159454296",
        SkyboxFt = "rbxassetid://159454293", SkyboxLf = "rbxassetid://159454286",
        SkyboxRt = "rbxassetid://159454300", SkyboxUp = "rbxassetid://159454288" } },
    { name = "Deep space", faces = {
        SkyboxBk = "rbxassetid://149397684", SkyboxDn = "rbxassetid://149397686",
        SkyboxFt = "rbxassetid://149397688", SkyboxLf = "rbxassetid://149397692",
        SkyboxRt = "rbxassetid://149397697", SkyboxUp = "rbxassetid://149397702" } },
    { name = "Twilight", faces = {
        SkyboxBk = "rbxassetid://264908339", SkyboxDn = "rbxassetid://264907909",
        SkyboxFt = "rbxassetid://264909420", SkyboxLf = "rbxassetid://264909758",
        SkyboxRt = "rbxassetid://264908886", SkyboxUp = "rbxassetid://264907379" } },
    { name = "Redshift", faces = {
        SkyboxBk = "rbxassetid://401664839", SkyboxDn = "rbxassetid://401664862",
        SkyboxFt = "rbxassetid://401664960", SkyboxLf = "rbxassetid://401664881",
        SkyboxRt = "rbxassetid://401664901", SkyboxUp = "rbxassetid://401664936" } },
    { name = "Vaporwave", faces = {
        SkyboxBk = "rbxassetid://1417494030", SkyboxDn = "rbxassetid://1417494146",
        SkyboxFt = "rbxassetid://1417494253", SkyboxLf = "rbxassetid://1417494402",
        SkyboxRt = "rbxassetid://1417494499", SkyboxUp = "rbxassetid://1417494643" } },
    { name = "Violet clouds", faces = {
        SkyboxBk = "rbxassetid://570557514", SkyboxDn = "rbxassetid://570557775",
        SkyboxFt = "rbxassetid://570557559", SkyboxLf = "rbxassetid://570557620",
        SkyboxRt = "rbxassetid://570557672", SkyboxUp = "rbxassetid://570557727" } },
}
local NEBULA_FACE_PROPS = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }
local NEBULA_ALL_PROPS = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp",
    "StarCount", "CelestialBodiesShown" }

local function nebulaPalette()
    local idx = math.floor(clamp(Config.world.nebulaPalette or 1, 1, #NEBULA_PALETTES) + 0.5)
    return NEBULA_PALETTES[idx] or NEBULA_PALETTES[1]
end

local function nebulaActive()
    return Config.world.nebula == true and not stopped
end

local function guardNebulaSky(sky)
    if not sky then return end
    for _, prop in ipairs(NEBULA_FACE_PROPS) do
        guardProp(sky, prop, function()
            if not nebulaActive() then return nil end
            return nebulaPalette().faces[prop]
        end, function()
            if nebulaActive() and nebulaVanilla then return nebulaVanilla[prop] end
        end)
    end
    guardProp(sky, "StarCount", function()
        if not nebulaActive() then return nil end
        return math.floor(clamp(Config.world.nebulaStars or 3000, 0, 5000) + 0.5)
    end, function()
        if nebulaActive() and nebulaVanilla then return nebulaVanilla.StarCount end
    end)
    guardProp(sky, "CelestialBodiesShown", function()
        if not nebulaActive() then return nil end
        return false
    end, function()
        if nebulaActive() and nebulaVanilla then return nebulaVanilla.CelestialBodiesShown end
    end)
    guardProp(sky, "Parent", function()
        if nebulaActive() then return Lighting end
        return nil
    end, nil)
end

local function disableNebula()
    if nebulaSky then
        clearGuards(nebulaSky)
        if nebulaSkyCreated then
            pcall(function() nebulaSky:Destroy() end)
        elseif nebulaVanilla then
            for prop, value in pairs(nebulaVanilla) do
                pcall(function() nebulaSky[prop] = value end)
            end
        end
    end
    nebulaSky, nebulaSkyCreated, nebulaVanilla = nil, false, nil
end

local function acquireNebulaSky()
    local existing = Lighting:FindFirstChildOfClass("Sky")
    if existing then
        nebulaSky = existing
        nebulaSkyCreated = false
        nebulaVanilla = captureVanilla(existing, NEBULA_ALL_PROPS)
        guardNebulaSky(existing)
    else
        local ok, created = pcall(function()
            local s = Instance.new("Sky")
            s.Name = rnd(10)
            s.Parent = Lighting
            return s
        end)
        if ok and created then
            nebulaSky = created
            nebulaSkyCreated = true
            nebulaVanilla = captureVanilla(created, NEBULA_ALL_PROPS)
            guardNebulaSky(created)
        end
    end
end

local function renderNebula(w, now)
    if not w.nebula then
        disableNebula()
        return
    end
    if not nebulaSky or nebulaSky.Parent ~= Lighting then
        if nebulaSky then
            clearGuards(nebulaSky)
            if nebulaSkyCreated then pcall(function() nebulaSky:Destroy() end) end
        end
        nebulaSky, nebulaSkyCreated, nebulaVanilla = nil, false, nil
        acquireNebulaSky()
    end
    local sky = nebulaSky
    if not sky then return end
    local faces = nebulaPalette().faces
    for _, prop in ipairs(NEBULA_FACE_PROPS) do
        syncProp(sky, prop, faces[prop])
    end
    syncProp(sky, "StarCount", math.floor(clamp(w.nebulaStars or 3000, 0, 5000) + 0.5))
    syncProp(sky, "CelestialBodiesShown", false)
    syncProp(sky, "Parent", Lighting)
end

local function dropWorldFx(which)
    local fx = worldFx
    if which == "bloom" then fx = worldBloom elseif which == "blur" then fx = worldBlur end
    if not fx then return end
    clearGuards(fx)
    pcall(function() fx:Destroy() end)
    if which == "cc" then worldFx = nil
    elseif which == "bloom" then worldBloom = nil
    else worldBlur = nil end
end

local function guardColorFx(fx)
    local vanilla = captureVanilla(fx, { "Enabled", "Brightness", "Contrast", "Saturation", "TintColor" })
    guardProp(fx, "Parent", function()
        return Config.world.on and Lighting or nil
    end, nil)
    guardProp(fx, "Enabled", function()
        return Config.world.on and true or nil
    end, function() return vanilla.Enabled end)
    guardProp(fx, "Brightness", function()
        return clamp(Config.world.brightness or 0, -1, 1)
    end, function() return vanilla.Brightness end)
    guardProp(fx, "Contrast", function()
        return clamp(Config.world.contrast or 0, -1, 1)
    end, function() return vanilla.Contrast end)
    guardProp(fx, "Saturation", function()
        return clamp(Config.world.saturation or 0, -1, 1)
    end, function() return vanilla.Saturation end)
    guardProp(fx, "TintColor", function()
        return lerpColor(Color3.new(1, 1, 1), Config.world.color or ACID_TINT,
            clamp(Config.world.tintStrength or 0, 0, 1))
    end, function() return vanilla.TintColor end)
end

local function guardBloomFx(fx)
    local vanilla = captureVanilla(fx, { "Enabled", "Intensity", "Size", "Threshold" })
    guardProp(fx, "Parent", function()
        return Config.world.on and Lighting or nil
    end, nil)
    guardProp(fx, "Enabled", function()
        return Config.world.on and Config.world.bloom ~= false or nil
    end, function() return vanilla.Enabled end)
    guardProp(fx, "Intensity", function()
        return clamp(Config.world.bloomIntensity or 0.45, 0, 1)
    end, function() return vanilla.Intensity end)
    guardProp(fx, "Size", function()
        return clamp(Config.world.bloomSpread or 22, 0, 100)
    end, function() return vanilla.Size end)
    guardProp(fx, "Threshold", function()
        return clamp(Config.world.bloomThreshold or 1.05, 0, 2)
    end, function() return vanilla.Threshold end)
end

local function guardBlurFx(fx)
    local vanilla = captureVanilla(fx, { "Enabled", "Size" })
    guardProp(fx, "Parent", function()
        return Config.world.on and Lighting or nil
    end, nil)
    guardProp(fx, "Enabled", function()
        if Config.world.on and clamp(Config.world.softness or 0, 0, 1) * 6 > 0.05 then
            return true
        end
        return nil
    end, function() return vanilla.Enabled end)
    guardProp(fx, "Size", function()
        return clamp(Config.world.softness or 0, 0, 1) * 6
    end, function() return vanilla.Size end)
end

local function installLightingGuards()
    if worldGuardsOn then return end
    worldGuardsOn = true
    saveLightingOriginals()
    guardProp(Lighting, "Ambient", function()
        if Config.world.on and Config.world.ambientOn then
            return Config.world.ambient or ACID_AMBIENT
        end
    end, function()
        if Config.world.on and Config.world.ambientOn then return origAmbient end
    end)
    guardProp(Lighting, "OutdoorAmbient", function()
        if Config.world.on and Config.world.outdoorOn then
            return Config.world.outdoor or ACID_OUTDOOR
        end
    end, function()
        if Config.world.on and Config.world.outdoorOn then return origOutdoor end
    end)
    guardProp(Lighting, "FogColor", function()
        if Config.world.on and Config.world.fogOn then
            return Config.world.fogColor or Color3.fromRGB(160, 205, 100)
        end
    end, function()
        if Config.world.on and Config.world.fogOn then return origFogColor end
    end)
    guardProp(Lighting, "FogStart", function()
        if Config.world.on and Config.world.fogOn then return fogCfgStart() end
    end, function()
        if Config.world.on and Config.world.fogOn then return origFogStart end
    end)
    guardProp(Lighting, "FogEnd", function()
        if Config.world.on and Config.world.fogOn then return fogCfgEnd() end
    end, function()
        if Config.world.on and Config.world.fogOn then return origFogEnd end
    end)
end

local function destroyWorldFx()
    if worldGuardsOn then
        clearGuards(Lighting)
        worldGuardsOn = false
    end
    dropWorldFx("cc")
    dropWorldFx("bloom")
    dropWorldFx("blur")
    restoreLightingOriginals()
    _worldCache = {}
end

local function destroyWorld()
    destroyWorldFx()
    disableNebula()
end

local function renderWorld(now)
    local w = Config.world
    if not w.on then
        destroyWorldFx()
        if not pcall(renderNebula, w, now) then disableNebula() end
        return
    end
    local ok = pcall(function()
        installLightingGuards()
        local bright = clamp(w.brightness or 0, -1, 1)
        local contrast = clamp(w.contrast or 0, -1, 1)
        local sat = clamp(w.saturation or 0, -1, 1)
        local tint = lerpColor(Color3.new(1, 1, 1), w.color or ACID_TINT,
            clamp(w.tintStrength or 0, 0, 1))

        if not worldFx or not worldFx.Parent then
            dropWorldFx("cc")
            local fx = Instance.new("ColorCorrectionEffect")
            fx.Name = rnd(14)
            worldFx = fx
            pcall(function() fx.Parent = Lighting end)
            guardColorFx(fx)
        end
        syncProp(worldFx, "Brightness", bright)
        syncProp(worldFx, "Contrast", contrast)
        syncProp(worldFx, "Saturation", sat)
        syncProp(worldFx, "TintColor", tint)
        syncProp(worldFx, "Enabled", true)

        if w.bloom ~= false then
            if not worldBloom or not worldBloom.Parent then
                dropWorldFx("bloom")
                local b = Instance.new("BloomEffect")
                b.Name = rnd(14)
                worldBloom = b
                pcall(function() b.Parent = Lighting end)
                guardBloomFx(b)
            end
            syncProp(worldBloom, "Intensity", clamp(w.bloomIntensity or 0.45, 0, 1))
            syncProp(worldBloom, "Size", clamp(w.bloomSpread or 22, 0, 100))
            syncProp(worldBloom, "Threshold", clamp(w.bloomThreshold or 1.05, 0, 2))
            syncProp(worldBloom, "Enabled", true)
        else
            dropWorldFx("bloom")
        end

        local blurSize = clamp(w.softness or 0, 0, 1) * 6
        if blurSize > 0.05 then
            if not worldBlur or not worldBlur.Parent then
                dropWorldFx("blur")
                local bl = Instance.new("BlurEffect")
                bl.Name = rnd(14)
                worldBlur = bl
                pcall(function() bl.Parent = Lighting end)
                guardBlurFx(bl)
            end
            syncProp(worldBlur, "Size", blurSize)
            syncProp(worldBlur, "Enabled", true)
        else
            dropWorldFx("blur")
        end

        local amb = w.ambient or ACID_AMBIENT
        if w.ambientOn then
            syncProp(Lighting, "Ambient", amb)
        elseif origAmbient then
            syncProp(Lighting, "Ambient", origAmbient)
        end
        local out = w.outdoor or ACID_OUTDOOR
        if w.outdoorOn then
            syncProp(Lighting, "OutdoorAmbient", out)
        elseif origOutdoor then
            syncProp(Lighting, "OutdoorAmbient", origOutdoor)
        end
        if w.fogOn then
            syncProp(Lighting, "FogColor", w.fogColor or Color3.fromRGB(160, 205, 100))
            syncProp(Lighting, "FogStart", fogCfgStart())
            syncProp(Lighting, "FogEnd", fogCfgEnd())
        else
            if origFogColor then syncProp(Lighting, "FogColor", origFogColor) end
            if origFogStart then syncProp(Lighting, "FogStart", origFogStart) end
            if origFogEnd then syncProp(Lighting, "FogEnd", origFogEnd) end
        end
        renderNebula(w, now)
    end)
    if not ok then destroyWorld() end
end

--==============================================================
-- camera FOV override (anti-cheat guarded) + heavy spinbot
--==============================================================
local cameraFx = (function()
    local camGuard, camVanillaFov = nil, nil
    local spinState = { hum = nil, prevAuto = nil, lastNow = 0 }

    local function restoreSpinbot()
        local hum = spinState.hum
        if hum then
            pcall(function()
                if hum.Parent and spinState.prevAuto ~= nil then
                    hum.AutoRotate = spinState.prevAuto
                end
            end)
        end
        spinState.hum = nil
        spinState.prevAuto = nil
        spinState.lastNow = 0
    end

    local function dropCamGuard(restore)
        if camGuard then
            clearGuards(camGuard)
            if restore and camVanillaFov then
                pcall(function() camGuard.FieldOfView = camVanillaFov end)
            end
        end
        camGuard, camVanillaFov = nil, nil
    end

    local function ensureCamGuard(cam)
        if not cam or not hookInstalled then return end
        if camGuard == cam then return end
        if camGuard then clearGuards(camGuard) end
        camGuard = cam
        local ok, f = pcall(function() return cam.FieldOfView end)
        camVanillaFov = (ok and type(f) == "number") and f or 70
        guardProp(cam, "FieldOfView", function()
            if Config.camera.fovOn then
                return clamp(Config.camera.fov or 90, 1, 120)
            end
        end, function()
            if Config.camera.fovOn then return camVanillaFov end
        end)
    end

    local function renderCamera(now)
        local cam = Workspace.CurrentCamera
        local c = Config.camera

        -- FOV: guarded write + per-frame sync so game resets never stick.
        if c.fovOn then
            if cam then
                ensureCamGuard(cam)
                local want = clamp(c.fov or 90, 1, 120)
                pcall(function()
                    if cam.FieldOfView ~= want then cam.FieldOfView = want end
                end)
            end
        elseif camGuard then
            dropCamGuard(true)
        end

        -- Spinbot: fast yaw spin of the local root with AutoRotate disabled.
        if c.spinbot then
            local ch = LP.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            local root: any = ch and ch:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then
                if spinState.hum ~= hum then
                    restoreSpinbot()
                    spinState.hum = hum
                    spinState.prevAuto = hum.AutoRotate
                    spinState.lastNow = now
                end
                pcall(function()
                    if hum.AutoRotate then hum.AutoRotate = false end
                end)
                local dt = clamp(now - (spinState.lastNow or now), 0, 0.1)
                spinState.lastNow = now
                if dt > 0 then
                    local deg = (c.spinbotSpeed or 1800) * dt
                    pcall(function()
                        root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(deg), 0)
                    end)
                end
            elseif spinState.hum then
                restoreSpinbot()
            end
        elseif spinState.hum then
            restoreSpinbot()
        end
    end

    local function destroyCameraFx()
        dropCamGuard(true)
        restoreSpinbot()
    end

    return { render = renderCamera, destroy = destroyCameraFx }
end)()

--==============================================================
-- Bracket V3.2 menu (embedded library) + controls
--==============================================================
local function loadBracket()
    local writefile = apiOr("writefile", function() end)
    local readfile = apiOr("readfile", function() return "" end)
    local isfile = apiOr("isfile", function() return false end)
    local isfolder = apiOr("isfolder", function() return false end)
    local makefolder = apiOr("makefolder", function() end)
    local listfiles = apiOr("listfiles", function() return {} end)
    local delfile = apiOr("delfile", function() end)
    local sethiddenproperty = apiOr("sethiddenproperty", function() end)

local BracketUIS = game:GetService("UserInputService")
local InsertService = game:GetService("InsertService")
local HttpService = game:GetService("HttpService")
local BracketRunService = game:GetService("RunService")
local PlayerService = game:GetService("Players")
local okCoreGui, CoreGui = pcall(function() return game:GetService("CoreGui") end)
if not okCoreGui then CoreGui = nil end

local Debug,LocalPlayer = false,PlayerService.LocalPlayer
local MainAssetFolder
do
    local okLocal, folderLocal = pcall(function() return InsertService:LoadLocalAsset("rbxassetid://9153139105") end)
    if okLocal and folderLocal then
        MainAssetFolder = folderLocal
    else
        local okAsset, folderAsset = pcall(function() return InsertService:LoadAsset(9153139105) end)
        if okAsset and folderAsset then MainAssetFolder = folderAsset end
    end
    if not MainAssetFolder then error("Bracket V3.2 asset (9153139105) failed to load") end
end

	local function GetAsset(AssetPath)
		AssetPath = AssetPath:split("/")
		local Asset = MainAssetFolder
		for Index,Name in pairs(AssetPath) do
			Asset = Asset[Name]
		end return Asset:Clone()
	end
local function GetLongest(A,B)
	return A > B and A or B
end
local function GetType(Object,Default,Type)
	if typeof(Object) == Type then
		return Object
	end
	return Default
end

local function MakeDraggable(Dragger,Object,Callback)
	local StartPosition,StartDrag = nil,nil
	Dragger.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition = BracketUIS:GetMouseLocation()
			StartDrag = Object.AbsolutePosition
		end
	end)
	BracketUIS.InputChanged:Connect(function(Input)
		if StartDrag and Input.UserInputType == Enum.UserInputType.MouseMovement then
			local Mouse = BracketUIS:GetMouseLocation()
			local Delta = Mouse - StartPosition
			StartPosition = Mouse
			Object.Position = Object.Position + UDim2.new(0,Delta.X,0,Delta.Y)
		end
	end)
	Dragger.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition,StartDrag = nil,nil
			Callback(Object.Position)
		end
	end)
end

local function MakeResizeable(Dragger,Object,MinSize,Callback)
	local StartPosition,StartSize = nil,nil
	Dragger.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition = BracketUIS:GetMouseLocation()
			StartSize = Object.AbsoluteSize
		end
	end)
	BracketUIS.InputChanged:Connect(function(Input)
		if StartPosition and Input.UserInputType == Enum.UserInputType.MouseMovement then
			local Mouse = BracketUIS:GetMouseLocation()
			local Delta = Mouse - StartPosition

			local Size = StartSize + Delta
			local SizeX = math.max(MinSize.X,Size.X)
			local SizeY = math.max(MinSize.Y,Size.Y)
			Object.Size = UDim2.fromOffset(SizeX,SizeY)
		end
	end)
	Dragger.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition,StartSize = nil,nil
			Callback(Object.Size)
		end
	end)
end

local function ChooseTab(ScreenAsset,TabButtonAsset,TabAsset)
	for Index,Instance in pairs(ScreenAsset:GetChildren()) do
		if Instance.Name == "Palette" or Instance.Name == "OptionContainer" then
			Instance.Visible = false
		end
	end
	for Index,Instance in pairs(ScreenAsset.Window.TabContainer:GetChildren()) do
		if Instance:IsA("ScrollingFrame") and Instance ~= TabAsset then
			Instance.Visible = false
		else
			Instance.Visible = true
		end
	end
	for Index,Instance in pairs(ScreenAsset.Window.TabButtonContainer:GetChildren()) do
		if Instance:IsA("TextButton") then
			(Instance :: any).Highlight.Visible = Instance == TabButtonAsset
		end
	end
end
local function ChooseTabSide(TabAsset,Mode)
	if Mode == "Longest" then
		if TabAsset.LeftSide.ListLayout.AbsoluteContentSize.Y > TabAsset.RightSide.ListLayout.AbsoluteContentSize.Y then
			return TabAsset.LeftSide
		else
			return TabAsset.RightSide
		end
	elseif Mode == "Left" then
		return TabAsset.LeftSide
	elseif Mode == "Right" then
		return TabAsset.RightSide
	else
		if TabAsset.LeftSide.ListLayout.AbsoluteContentSize.Y > TabAsset.RightSide.ListLayout.AbsoluteContentSize.Y then
			return TabAsset.RightSide
		else
			return TabAsset.LeftSide
		end
	end
end

local function GetConfigs(PFName)
	if not isfolder(PFName) then makefolder(PFName) end
	if not isfolder(PFName.."\\Configs") then makefolder(PFName.."\\Configs") end
	if not isfile(PFName.."\\DefaultConfig.txt") then writefile(PFName.."\\DefaultConfig.txt","") end

	local Configs = {}
	for Index,FileName in pairs(listfiles(PFName.."\\Configs") or {}) do
		FileName = FileName:gsub(PFName.."\\Configs\\","")
		FileName = FileName:gsub(".json","")
		Configs[Index] = FileName
	end
	return Configs
end
local function ConfigsToList(PFName)
	if not isfolder(PFName) then makefolder(PFName) end
	if not isfolder(PFName.."\\Configs") then makefolder(PFName.."\\Configs") end
	if not isfile(PFName.."\\DefaultConfig.txt") then writefile(PFName.."\\DefaultConfig.txt","") end

	local Configs = {}
	for Index,FileName in pairs(listfiles(PFName.."\\Configs") or {}) do
		FileName = FileName:gsub(PFName.."\\Configs\\","")
		FileName = FileName:gsub(".json","")
		local DefaultConfig = readfile(PFName.."\\DefaultConfig.txt")
		Configs[Index] = {Name = FileName,Mode = "Button",
			Value = FileName == DefaultConfig}
	end
	return Configs
end

local function InitToolTip(Parent,ScreenAsset,Text)
	Parent.MouseEnter:Connect(function()
		ScreenAsset.ToolTip.Text = Text
		ScreenAsset.ToolTip.Size = UDim2.new(0,ScreenAsset.ToolTip.TextBounds.X + 2,0,ScreenAsset.ToolTip.TextBounds.Y + 2)
		ScreenAsset.ToolTip.Visible = true
	end)
	Parent.MouseLeave:Connect(function()
		ScreenAsset.ToolTip.Visible = false
	end)
end
local function InitScreen()
	local ScreenAsset = GetAsset("Screen/Bracket")
	if not Debug then pcall(sethiddenproperty, ScreenAsset, "OnTopOfCoreBlur", true) end
	ScreenAsset.Name = "Bracket " .. game:GetService("HttpService"):GenerateGUID(false)
	pcall(protectGui, ScreenAsset)
	do
		local ScreenParent = nil
		if Debug then
			ScreenParent = LocalPlayer:FindFirstChildOfClass("PlayerGui")
		else
			local okHui, hui = pcall(function() return gethui() end)
			if okHui and hui then ScreenParent = hui end
			if not ScreenParent and CoreGui then ScreenParent = CoreGui end
			if not ScreenParent then ScreenParent = LocalPlayer:FindFirstChildOfClass("PlayerGui") end
		end
		ScreenAsset.Parent = ScreenParent
	end
	--[[if Debug then
		ScreenAsset.Parent = LocalPlayer.PlayerGui
	else
		Parvus.Utilities.Misc:HideObject(ScreenAsset)
	end]]
	return {ScreenAsset = ScreenAsset}
end
local function InitWindow(ScreenAsset,Window)
	local WindowAsset = GetAsset("Window/Window")

	WindowAsset.Parent = ScreenAsset
	WindowAsset.Visible = Window.Enabled
	WindowAsset.Title.Text = Window.Name
	WindowAsset.Position = Window.Position
	WindowAsset.Size = Window.Size

	MakeDraggable(WindowAsset.Drag,WindowAsset,function(Position)
		Window.Position = Position
	end)
	MakeResizeable(WindowAsset.Resize,WindowAsset,Vector2.new(296,296),function(Size)
		Window.Size = Size
	end)

	WindowAsset.TabButtonContainer.ListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		WindowAsset.TabButtonContainer.CanvasSize = UDim2.new(0,WindowAsset.TabButtonContainer.ListLayout.AbsoluteContentSize.X,0,0)
	end)
	local TooltipRender = BracketRunService.RenderStepped:Connect(function()
		if WindowAsset.Visible then
			ScreenAsset.ToolTip.Position = UDim2.new(0,BracketUIS:GetMouseLocation().X + 5,0,BracketUIS:GetMouseLocation().Y - 5)
		end
	end)
	local RainbowRender = BracketRunService.RenderStepped:Connect(function()
		Window.RainbowHue = os.clock()%10/10
		--[[if Window.RainbowHue < 1 then
			Window.RainbowHue = Window.RainbowHue + 0.001
		else
			Window.RainbowHue = 0
		end]]
	end)
	WindowAsset.Destroying:Connect(function()
		if TooltipRender then TooltipRender:Disconnect() end
		if RainbowRender then RainbowRender:Disconnect() end
	end)
	function Window:SetName(Name)
		Window.Name = Name
		WindowAsset.Title.Text = Name
	end
	function Window:SetSize(Size)
		Window.Size = Size
		WindowAsset.Size = Size
	end
	function Window:SetPosition(Position)
		Window.Position = Position
		WindowAsset.Position = Position
	end
	function Window:SetColor(Color)
		if Color.R < 5/255
		and Color.G < 5/255
		and Color.B < 5/255 then
			Color = Color3.fromRGB(5,5,5)
		end

		for Index,Instance in pairs(Window.Colorable) do
			if Instance.BackgroundColor3 == Window.Color then
				Instance.BackgroundColor3 = Color
			end
			if Instance.BorderColor3 == Window.Color then
				Instance.BorderColor3 = Color
			end
		end
		Window.Color = Color
	end
	function Window:Toggle(Boolean)
		Window.Enabled = Boolean
		WindowAsset.Visible = Window.Enabled

		if not Debug then
		pcall(function() BracketRunService:SetRobloxGuiFocused(Window.Enabled and Window.Flags["UI/Blur"]) end) end
		if not Window.Enabled then for Index,Instance in pairs(ScreenAsset:GetChildren()) do
			if Instance.Name == "Palette" or Instance.Name == "OptionContainer" then
				Instance.Visible = false
			end
		end end
	end

	function Window:SetValue(Flag,Value)
		for Index,Element in pairs(Window.Elements) do
			if Element.Flag == Flag then
				Element:SetValue(Value)
			end
		end
	end

	function Window:GetValue(Flag)
		for Index,Element in pairs(Window.Elements) do
			if Element.Flag == Flag then
				return Window.Flags[Element.Flag]
			end
		end
	end

	function Window:Watermark(Watermark)
		Watermark = GetType(Watermark,{},"table")
		Watermark.Title = GetType(Watermark.Title,"","string")
		Watermark.Enabled = GetType(Watermark.Enabled,false,"boolean")
		Watermark.Flag = GetType(Watermark.Flag,"UI/Watermark/Position","string")

		ScreenAsset.Watermark.Visible = Watermark.Enabled
		ScreenAsset.Watermark.Title.Text = Watermark.Title
		ScreenAsset.Watermark.Position = UDim2.new(0.95,0,0,10)
		ScreenAsset.Watermark.Size = UDim2.new(
		0,ScreenAsset.Watermark.Title.TextBounds.X + 6,
		0,ScreenAsset.Watermark.Title.TextBounds.Y + 6)
		MakeDraggable(ScreenAsset.Watermark,ScreenAsset.Watermark,function(Position)
			Window.Flags[Watermark.Flag] = 
			{Position.X.Scale,Position.X.Offset,
			Position.Y.Scale,Position.Y.Offset}
		end)

		function Watermark:Toggle(Boolean)
			Watermark.Enabled = Boolean
			ScreenAsset.Watermark.Visible = Watermark.Enabled
		end
		function Watermark:Transparency(Number)
			ScreenAsset.Watermark.BackgroundTransparency = Number
			ScreenAsset.Watermark.Stroke.Transparency = Number
			ScreenAsset.Watermark.Title.TextTransparency = Number
		end
		function Watermark:SetTitle(Text)
			Watermark.Title = Text
			ScreenAsset.Watermark.Title.Text = Watermark.Title
			ScreenAsset.Watermark.Size = UDim2.new(0,ScreenAsset.Watermark.Title.TextBounds.X + 6,0,ScreenAsset.Watermark.Title.TextBounds.Y + 6)
		end
		function Watermark:SetValue(Table)
			if not Table then return end
			ScreenAsset.Watermark.Position = UDim2.new(
				Table[1],Table[2],
				Table[3],Table[4]
			)
		end

		Window.Elements[#Window.Elements + 1] = Watermark
		Window.Watermark = Watermark
	end

	function Window:SaveConfig(PFName,Name)
		local SavedConfig = {}
		if table.find(GetConfigs(PFName),Name) then
			SavedConfig = HttpService:JSONDecode(readfile(PFName.."\\Configs\\"..Name..".json"))
		end
		for Index,Element in pairs(Window.Elements) do
			if not Element.IgnoreFlag then
				local savedValue = Window.Flags[Element.Flag]
				if type(savedValue) == "table" then
					local clean = {}
					for k, v in pairs(savedValue) do
						if type(v) ~= "userdata" then clean[k] = v end
					end
					savedValue = clean
				end
				SavedConfig[Element.Flag] = savedValue
			end
		end
		writefile(PFName.."\\Configs\\"..Name..".json",HttpService:JSONEncode(SavedConfig))
	end
	function Window:LoadConfig(PFName,Name)
		if table.find(GetConfigs(PFName),Name) then
			local DecodedJSON = HttpService:JSONDecode(readfile(PFName.."\\Configs\\"..Name..".json"))
			for Index,Element in pairs(Window.Elements) do
				if DecodedJSON[Element.Flag] ~= nil then
					Element:SetValue(DecodedJSON[Element.Flag])
				end
			end
		end
	end
	function Window:DeleteConfig(PFName,Name)
		if table.find(GetConfigs(PFName),Name) then
			delfile(PFName.."\\Configs\\"..Name..".json")
		end
	end
	function Window:GetDefaultConfig(PFName)
		if not isfolder(PFName) then makefolder(PFName) end
		if not isfolder(PFName.."\\Configs") then makefolder(PFName.."\\Configs") end
		if not isfile(PFName.."\\DefaultConfig.txt") then writefile(PFName.."\\DefaultConfig.txt","") end

		local DefaultConfig = readfile(PFName.."\\DefaultConfig.txt")
		if table.find(GetConfigs(PFName),DefaultConfig) then
			return DefaultConfig
		end
	end
	function Window:LoadDefaultConfig(PFName)
		if not isfolder(PFName) then makefolder(PFName) end
		if not isfolder(PFName.."\\Configs") then makefolder(PFName.."\\Configs") end
		if not isfile(PFName.."\\DefaultConfig.txt") then writefile(PFName.."\\DefaultConfig.txt","") end

		local DefaultConfig = readfile(PFName.."\\DefaultConfig.txt")
		if table.find(GetConfigs(PFName),DefaultConfig) then
			Window:LoadConfig(PFName,DefaultConfig)
		end
	end

	Window.Background = WindowAsset.Background
	return WindowAsset
end
local function InitTab(ScreenAsset,WindowAsset,Window,Tab)
	local TabButtonAsset = GetAsset("Tab/TabButton")
	local TabAsset = GetAsset("Tab/Tab")

	TabButtonAsset.Parent = WindowAsset.TabButtonContainer
	TabButtonAsset.Text = Tab.Name
	TabButtonAsset.Highlight.BackgroundColor3 = Window.Color
	TabButtonAsset.Size = UDim2.new(0,TabButtonAsset.TextBounds.X + 6,1,-1)
	TabAsset.Parent = WindowAsset.TabContainer
	TabAsset.Visible = false

	table.insert(Window.Colorable,TabButtonAsset.Highlight)
	TabAsset.LeftSide.ListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if ChooseTabSide(TabAsset,"Longest") == TabAsset.LeftSide then
			TabAsset.CanvasSize = UDim2.new(0,0,0,TabAsset.LeftSide.ListLayout.AbsoluteContentSize.Y + 21)
		else
			TabAsset.CanvasSize = UDim2.new(0,0,0,TabAsset.RightSide.ListLayout.AbsoluteContentSize.Y + 21)
		end
	end)
	TabAsset.RightSide.ListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if ChooseTabSide(TabAsset,"Longest") == TabAsset.LeftSide then
			TabAsset.CanvasSize = UDim2.new(0,0,0,TabAsset.LeftSide.ListLayout.AbsoluteContentSize.Y + 21)
		else
			TabAsset.CanvasSize = UDim2.new(0,0,0,TabAsset.RightSide.ListLayout.AbsoluteContentSize.Y + 21)
		end
	end)
	TabButtonAsset.MouseButton1Click:Connect(function()
		ChooseTab(ScreenAsset,TabButtonAsset,TabAsset)
	end)

	if #WindowAsset.TabContainer:GetChildren() == 1 then
		ChooseTab(ScreenAsset,TabButtonAsset,TabAsset)
	end

	function Tab:SetName(Name)
		Tab.Name = Name
		TabButtonAsset.Text = Name
		TabButtonAsset.Size = UDim2.new(0,TabButtonAsset.TextBounds.X + 6,1,-1)
	end

	return function(Side)
		return ChooseTabSide(TabAsset,Side)
	end
end
local function InitSection(Parent,Section)
	local SectionAsset = GetAsset("Section/Section")

	SectionAsset.Parent = Parent
	SectionAsset.Title.Text = Section.Name
	SectionAsset.Title.Size = UDim2.new(0,SectionAsset.Title.TextBounds.X + 6,0,2)

	SectionAsset.Container.ListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		SectionAsset.Size = UDim2.new(1,0,0,SectionAsset.Container.ListLayout.AbsoluteContentSize.Y + 15)
	end)

	function Section:SetName(Name)
		Section.Name = Name
		SectionAsset.Title.Text = Name
		SectionAsset.Title.Size = UDim2.new(0,Section.Title.TextBounds.X + 6,0,2)
	end

	return SectionAsset.Container
end
local function InitDivider(Parent,Divider)
	local DividerAsset = GetAsset("Divider/Divider")

	DividerAsset.Parent = Parent
	DividerAsset.Title.Text = Divider.Text

	DividerAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		if DividerAsset.Title.TextBounds.X > 0 then
			DividerAsset.Size = UDim2.new(1,0,0,DividerAsset.Title.TextBounds.Y)
			DividerAsset.Left.Size = UDim2.new(0.5,-(DividerAsset.Title.TextBounds.X / 2) - 5,0,2)
			DividerAsset.Right.Position = UDim2.new(0.5,(DividerAsset.Title.TextBounds.X / 2) + 5,0.5,0)
			DividerAsset.Right.Size = UDim2.new(0.5,-(DividerAsset.Title.TextBounds.X / 2) - 5,0,2)
		else
			DividerAsset.Size = UDim2.new(1,0,0,2)
			DividerAsset.Left.Size = UDim2.new(1,0,0,2)
			DividerAsset.Right.Position = UDim2.new(0,0,0.5,0)
			DividerAsset.Right.Size = UDim2.new(1,0,0,2)
		end
	end)

	function Divider:SetText(Text)
		Divider.Text = Text
		DividerAsset.Title.Text = Text
	end
end
local function InitLabel(Parent,Label)
	local LabelAsset = GetAsset("Label/Label")

	LabelAsset.Parent = Parent
	LabelAsset.Text = Label.Text

	LabelAsset:GetPropertyChangedSignal("TextBounds"):Connect(function()
		LabelAsset.Size = UDim2.new(1,0,0,LabelAsset.TextBounds.Y)
	end)

	function Label:SetText(Text)
		Label.Text = Text
		LabelAsset.Text = Text
	end
end
local function InitButton(Parent,ScreenAsset,Window,Button)
	local ButtonAsset = GetAsset("Button/Button")

	ButtonAsset.Parent = Parent
	ButtonAsset.Title.Text = Button.Name

	table.insert(Window.Colorable,ButtonAsset)
	Button.Connection = ButtonAsset.MouseButton1Click:Connect(Button.Callback)

	ButtonAsset.MouseButton1Down:Connect(function()
		ButtonAsset.BorderColor3 = Window.Color
	end)
	ButtonAsset.MouseButton1Up:Connect(function()
		ButtonAsset.BorderColor3 = Color3.new(0,0,0)
	end)
	ButtonAsset.MouseLeave:Connect(function()
		ButtonAsset.BorderColor3 = Color3.new(0,0,0)
	end)
	ButtonAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		ButtonAsset.Size = UDim2.new(1,0,0,ButtonAsset.Title.TextBounds.Y + 2)
	end)

	function Button:SetName(Name)
		Button.Name = Name
		ButtonAsset.Title.Text = Name
	end
	function Button:SetCallback(Callback)
		Button.Callback = Callback
		Button.Connection:Disconnect()
		Button.Connection = ButtonAsset.MouseButton1Click:Connect(Callback)
	end
	function Button:ToolTip(Text)
		InitToolTip(ButtonAsset,ScreenAsset,Text)
	end
end
local function InitToggle(Parent,ScreenAsset,Window,Toggle)
	local ToggleAsset = GetAsset("Toggle/Toggle")

	ToggleAsset.Parent = Parent
	ToggleAsset.Title.Text = Toggle.Name
	ToggleAsset.Tick.BackgroundColor3 = Toggle.Value and Window.Color or Color3.fromRGB(60,60,60)

	table.insert(Window.Colorable,ToggleAsset.Tick)
	ToggleAsset.MouseButton1Click:Connect(function()
		Toggle.Value = not Toggle.Value
		Window.Flags[Toggle.Flag] = Toggle.Value
		Toggle.Callback(Toggle.Value)
		ToggleAsset.Tick.BackgroundColor3 = Toggle.Value and Window.Color or Color3.fromRGB(60,60,60)
	end)
	ToggleAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		ToggleAsset.Size = UDim2.new(1,0,0,ToggleAsset.Title.TextBounds.Y)
	end)

	function Toggle:SetName(Name)
		Toggle.Name = Name
		ToggleAsset.Title.Text = Name
	end
	function Toggle:SetValue(Boolean)
		Toggle.Value = Boolean
		Window.Flags[Toggle.Flag] = Toggle.Value
		Toggle.Callback(Toggle.Value)
		ToggleAsset.Tick.BackgroundColor3 = Toggle.Value and Window.Color or Color3.fromRGB(60,60,60)
	end
	function Toggle:SetCallback(Callback)
		Toggle.Callback = Callback
	end
	function Toggle:ToolTip(Text)
		InitToolTip(ToggleAsset,ScreenAsset,Text)
	end
	function Toggle:Keybind(Keybind)
		Keybind = GetType(Keybind,{},"table")
		Keybind.Flag = GetType(Keybind.Flag,Toggle.Flag.."/Keybind","string")

		Keybind.Value = GetType(Keybind.Value,"NONE","string")
		Keybind.Callback = GetType(Keybind.Callback,function() end,"function")
		Keybind.Blacklist = GetType(Keybind.Blacklist,{"W","A","S","D","Slash","Tab","Backspace","Escape","Space","Delete","Unknown","Backquote"},"table")

		Window.Elements[#Window.Elements + 1] = Keybind
		Window.Flags[Keybind.Flag] = Keybind.Value

		ToggleAsset.Keybind.Visible = true
		ToggleAsset.Keybind.Text = "[ " .. Keybind.Value .. " ]"
		Keybind.WaitingForBind = false

		ToggleAsset.Keybind.MouseButton1Click:Connect(function()
			ToggleAsset.Keybind.Text = "[ ... ]"
			Keybind.WaitingForBind = true
		end)
		ToggleAsset.Keybind:GetPropertyChangedSignal("TextBounds"):Connect(function()
			ToggleAsset.Keybind.Size = UDim2.new(0,ToggleAsset.Keybind.TextBounds.X,1,0)
			ToggleAsset.Title.Size = UDim2.new(1,-ToggleAsset.Keybind.Size.X.Offset - 20,1,0)
		end)

		BracketUIS.InputBegan:Connect(function(Input)
			local Key = tostring(Input.KeyCode):gsub("Enum.KeyCode.","")
			if Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.Keyboard then
				if not table.find(Keybind.Blacklist,Key) then
					ToggleAsset.Keybind.Text = "[ " .. Key .. " ]"
					Keybind.Value = Key
				else
					if Keybind.DoNotClear then
						ToggleAsset.Keybind.Text = "[ " .. Keybind.Value .. " ]"
					else
						ToggleAsset.Keybind.Text = "[ NONE ]"
						Keybind.Value = "NONE"
					end
				end

				Keybind.WaitingForBind = false
				Window.Flags[Keybind.Flag] = Keybind.Value
				Keybind.Callback(Keybind.Value,false)
			elseif Input.UserInputType == Enum.UserInputType.Keyboard then
				if Key == Keybind.Value then
					Toggle.Value = not Toggle.Value 
					Window.Flags[Toggle.Flag] = Toggle.Value

					Toggle.Callback(Toggle.Value)
					Keybind.Callback(Keybind.Value,true)
					ToggleAsset.Tick.BackgroundColor3 = Toggle.Value and Window.Color or Color3.fromRGB(60,60,60)
				end
			end
			if Keybind.Mouse then
				local MouseKey = tostring(Input.UserInputType):gsub("Enum.UserInputType.","")
				if Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton1
					or Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton2
					or Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton3 then
					ToggleAsset.Keybind.Text = "[ " .. MouseKey .. " ]"

					Keybind.Value = MouseKey
					Keybind.WaitingForBind = false
					Window.Flags[Keybind.Flag] = Keybind.Value
					Keybind.Callback(Keybind.Value,false)
				elseif Input.UserInputType == Enum.UserInputType.MouseButton1
					or Input.UserInputType == Enum.UserInputType.MouseButton2
					or Input.UserInputType == Enum.UserInputType.MouseButton3 then

					if MouseKey == Keybind.Value then
						Toggle.Value = not Toggle.Value
						Window.Flags[Toggle.Flag] = Toggle.Value

						Toggle.Callback(Toggle.Value)
						Keybind.Callback(Keybind.Value,true)
						ToggleAsset.Tick.BackgroundColor3 = Toggle.Value and Window.Color or Color3.fromRGB(60,60,60)
					end
				end
			end
		end)
		BracketUIS.InputEnded:Connect(function(Input)
			local Key = tostring(Input.KeyCode):gsub("Enum.KeyCode.","")
			if Input.UserInputType == Enum.UserInputType.Keyboard then
				if Key == Keybind.Value then
					Keybind.Callback(Keybind.Value,false)
				end
			end
			if Keybind.Mouse then
				local MouseKey = tostring(Input.UserInputType):gsub("Enum.UserInputType.","")
				if Input.UserInputType == Enum.UserInputType.MouseButton1
					or Input.UserInputType == Enum.UserInputType.MouseButton2
					or Input.UserInputType == Enum.UserInputType.MouseButton3 then

					if MouseKey == Keybind.Value then
						Keybind.Callback(Keybind.Value,false)
					end
				end
			end
		end)
		function Keybind:SetValue(Key)
			ToggleAsset.Keybind.Text = "[ " .. tostring(Key) .. " ]"
			Keybind.Value = Key
			Keybind.WaitingForBind = false
			Window.Flags[Keybind.Flag] = Keybind.Value
			Keybind.Callback(Keybind.Value,false)
		end
		function Keybind:SetCallback(Callback)
			Keybind.Callback = Callback
		end

		return Keybind
	end
end
local function InitSlider(Parent,ScreenAsset,Window,Slider)
	local SliderAsset = GetAsset("Slider/Slider")

	SliderAsset.Parent = Parent
	SliderAsset.Title.Text = Slider.Name
	Slider.Value = tonumber(string.format("%." .. Slider.Precise .. "f",Slider.Value))
	SliderAsset.Background.Bar.Size = UDim2.new((Slider.Value - Slider.Min) / (Slider.Max - Slider.Min),0,1,0)
	SliderAsset.Background.Bar.BackgroundColor3 = Window.Color
	table.insert(Window.Colorable,SliderAsset.Background.Bar)

	if #Slider.Unit == 0 then
		SliderAsset.Value.PlaceholderText = Slider.Value
	else
		SliderAsset.Value.PlaceholderText = Slider.Value .. " " .. Slider.Unit
	end

	local function UpdateVisual(Value)
		Slider.Value = tonumber(string.format("%." .. Slider.Precise .. "f",Value))
		SliderAsset.Background.Bar.Size = UDim2.new((Slider.Value - Slider.Min) / (Slider.Max - Slider.Min),0,1,0)
		if #Slider.Unit == 0 then
			SliderAsset.Value.PlaceholderText = Slider.Value
		else
			SliderAsset.Value.PlaceholderText = Slider.Value .. " " .. Slider.Unit
		end

		Window.Flags[Slider.Flag] = Slider.Value
		Slider.Callback(Slider.Value)
	end
	local function AttachToMouse(Input)
		local XScale = math.clamp((Input.Position.X - SliderAsset.Background.AbsolutePosition.X) / SliderAsset.Background.AbsoluteSize.X,0,1)
		local SliderPrecise = math.clamp(XScale * (Slider.Max - Slider.Min) + Slider.Min,Slider.Min,Slider.Max)
		UpdateVisual(SliderPrecise)
	end

	function Slider:SetName(Name)
		Slider.Name = Name
		SliderAsset.Title.Text = Name
	end
	function Slider:SetValue(Value)
		UpdateVisual(Value)
	end
	function Slider:SetCallback(Callback)
		Slider.Callback = Callback
	end
	function Slider:ToolTip(Text)
		InitToolTip(SliderAsset,ScreenAsset,Text)
	end

	SliderAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		SliderAsset.Value.Size = UDim2.new(0,SliderAsset.Value.TextBounds.X,0,16)
		SliderAsset.Title.Size = UDim2.new(1,-SliderAsset.Value.Size.X.Offset,0,16)
		SliderAsset.Size = UDim2.new(1,0,0,SliderAsset.Title.TextBounds.Y + 8)
	end)
	SliderAsset.Value:GetPropertyChangedSignal("TextBounds"):Connect(function()
		SliderAsset.Value.Size = UDim2.new(0,SliderAsset.Value.TextBounds.X,0,16)
		SliderAsset.Title.Size = UDim2.new(1,-SliderAsset.Value.Size.X.Offset,0,16)
	end)
	SliderAsset.Value.FocusLost:Connect(function()
		if not tonumber(SliderAsset.Value.Text) then
			SliderAsset.Value.Text = Slider.Value
		elseif tonumber(SliderAsset.Value.Text) <= Slider.Min then
			SliderAsset.Value.Text = Slider.Min
		elseif tonumber(SliderAsset.Value.Text) >= Slider.Max then
			SliderAsset.Value.Text = Slider.Max
		end
		UpdateVisual(SliderAsset.Value.Text)
		SliderAsset.Value.Text = ""
	end)
	SliderAsset.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			AttachToMouse(Input)
			Slider.Active = true
		end
	end)
	SliderAsset.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			Slider.Active = false
		end
	end)
	local SliderInputConn = BracketUIS.InputChanged:Connect(function(Input)
		if Slider.Active and Input.UserInputType == Enum.UserInputType.MouseMovement then
			AttachToMouse(Input)
		end
	end)
	SliderAsset.Destroying:Connect(function()
		if SliderInputConn then SliderInputConn:Disconnect() end
	end)
end
local function InitTextbox(Parent,ScreenAsset,Window,Textbox)
	local TextboxAsset = GetAsset("Textbox/Textbox")

	TextboxAsset.Parent = Parent
	TextboxAsset.Title.Text = Textbox.Name
	TextboxAsset.Background.Input.Text = Textbox.Value
	TextboxAsset.Background.Input.PlaceholderText = Textbox.Placeholder

	TextboxAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		TextboxAsset.Size = UDim2.new(1,0,0,(TextboxAsset.Title.TextBounds.Y + 2) + (TextboxAsset.Background.Input.TextBounds.Y + 2))
	end)
	TextboxAsset.Background.Input:GetPropertyChangedSignal("TextBounds"):Connect(function()
		TextboxAsset.Background.Size = UDim2.new(1,0,0,TextboxAsset.Background.Input.TextBounds.Y + 2)
	end)
	TextboxAsset.Background.Input.FocusLost:Connect(function(EnterPressed)
		if not EnterPressed then return end
		Textbox.Value = TextboxAsset.Background.Input.Text
		Window.Flags[Textbox.Flag] = Textbox.Value
		Textbox.Callback(Textbox.Value)
		if Textbox.AutoClear then
			TextboxAsset.Background.Input.Text = ""
		end
	end)

	function Textbox:SetName(Name)
		Textbox.Name = Name
		TextboxAsset.Title.Text = Name
	end
	function Textbox:SetValue(Text)
		Textbox.Value = Text
		Window.Flags[Textbox.Flag] = Textbox.Value
		TextboxAsset.Background.Input.Text = Textbox.Value
		Textbox.Callback(Textbox.Value)
	end
	function Textbox:SetPlaceholder(Text)
		Textbox.Placeholder = Text
		TextboxAsset.Background.Input.PlaceholderText = Textbox.Placeholder
	end
	function Textbox:SetCallback(Callback)
		Textbox.Callback = Callback
	end
	function Textbox:ToolTip(Text)
		InitToolTip(TextboxAsset,ScreenAsset,Text)
	end
end
local function InitKeybind(Parent,ScreenAsset,Window,Keybind)
	local KeybindAsset = GetAsset("Keybind/Keybind")

	KeybindAsset.Parent = Parent
	KeybindAsset.Title.Text = Keybind.Name
	KeybindAsset.Value.Text = "[ " .. Keybind.Value .. " ]"
	Keybind.WaitingForBind = false

	KeybindAsset.MouseButton1Click:Connect(function()
		KeybindAsset.Value.Text = "[ ... ]"
		Keybind.WaitingForBind = true
	end)
	KeybindAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		KeybindAsset.Size = UDim2.new(1,0,0,KeybindAsset.Title.TextBounds.Y)
	end)
	KeybindAsset.Value:GetPropertyChangedSignal("TextBounds"):Connect(function()
		KeybindAsset.Value.Size = UDim2.new(0,KeybindAsset.Value.TextBounds.X,1,0)
		KeybindAsset.Title.Size = UDim2.new(1,-KeybindAsset.Value.Size.X.Offset,1,0)
	end)
	BracketUIS.InputBegan:Connect(function(Input)
		local Key = tostring(Input.KeyCode):gsub("Enum.KeyCode.","")
		if Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.Keyboard then
			if not table.find(Keybind.Blacklist,Key) then
				KeybindAsset.Value.Text = "[ " .. Key .. " ]"
				Keybind.Value = Key
			else
				if Keybind.DoNotClear then
					KeybindAsset.Value.Text = "[ " .. Keybind.Value .. " ]"
				else
					KeybindAsset.Value.Text = "[ NONE ]"
					Keybind.Value = "NONE"
				end
			end

			Keybind.WaitingForBind = false
			Window.Flags[Keybind.Flag] = Keybind.Value
			Keybind.Callback(Keybind.Value,false,Keybind.Toggle)
		elseif Input.UserInputType == Enum.UserInputType.Keyboard then
			if Key == Keybind.Value then
				Keybind.Toggle = not Keybind.Toggle
				Keybind.Callback(Keybind.Value,true,Keybind.Toggle)
			end
		end
		if Keybind.Mouse then
			local MouseKey = tostring(Input.UserInputType):gsub("Enum.UserInputType.","")
			if Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton1
				or Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton2
				or Keybind.WaitingForBind and Input.UserInputType == Enum.UserInputType.MouseButton3 then
				KeybindAsset.Value.Text = "[ " .. MouseKey .. " ]"

				Keybind.Value = MouseKey
				Keybind.WaitingForBind = false
				Window.Flags[Keybind.Flag] = Keybind.Value
				Keybind.Callback(Keybind.Value,false,Keybind.Toggle)
			elseif Input.UserInputType == Enum.UserInputType.MouseButton1
				or Input.UserInputType == Enum.UserInputType.MouseButton2
				or Input.UserInputType == Enum.UserInputType.MouseButton3 then

				if MouseKey == Keybind.Value then
					Keybind.Toggle = not Keybind.Toggle
					Keybind.Callback(Keybind.Value,true,Keybind.Toggle)
				end
			end
		end
	end)
	BracketUIS.InputEnded:Connect(function(Input)
		local Key = tostring(Input.KeyCode):gsub("Enum.KeyCode.","")
		if Input.UserInputType == Enum.UserInputType.Keyboard then
			if Key == Keybind.Value then
				Keybind.Callback(Keybind.Value,false,Keybind.Toggle)
			end
		end
		if Keybind.Mouse then
			local MouseKey = tostring(Input.UserInputType):gsub("Enum.UserInputType.","")
			if Input.UserInputType == Enum.UserInputType.MouseButton1
				or Input.UserInputType == Enum.UserInputType.MouseButton2
				or Input.UserInputType == Enum.UserInputType.MouseButton3 then

				if MouseKey == Keybind.Value then
					Keybind.Callback(Keybind.Value,false,Keybind.Toggle)
				end
			end
		end
	end)


	function Keybind:SetName(Name)
		Keybind.Name = Name
		KeybindAsset.Title.Text = Name
	end
	function Keybind:SetValue(Key)
		KeybindAsset.Value.Text = "[ " .. tostring(Key) .. " ]"
		Keybind.Value = Key
		Keybind.WaitingForBind = false
		Window.Flags[Keybind.Flag] = Keybind.Value
		Keybind.Callback(Keybind.Value,false,Keybind.Toggle)
	end
	function Keybind:SetCallback(Callback)
		Keybind.Callback = Callback
	end
	function Keybind:ToolTip(Text)
		InitToolTip(KeybindAsset,ScreenAsset,Text)
	end
end
local function InitDropdown(Parent,ScreenAsset,Window,Dropdown)
	local DropdownAsset = GetAsset("Dropdown/Dropdown")
	local OptionContainerAsset = GetAsset("Dropdown/OptionContainer")
	DropdownAsset.Parent = Parent
	DropdownAsset.Title.Text = Dropdown.Name
	OptionContainerAsset.Parent = ScreenAsset
	local ContainerRender = nil

	DropdownAsset.MouseButton1Click:Connect(function()
		if not OptionContainerAsset.Visible and OptionContainerAsset.ListLayout.AbsoluteContentSize.Y ~= 0 then
			ContainerRender = BracketRunService.RenderStepped:Connect(function()
				if not OptionContainerAsset.Visible then ContainerRender:Disconnect() end
				OptionContainerAsset.Position = UDim2.new(0,DropdownAsset.Background.AbsolutePosition.X,0,
				DropdownAsset.Background.AbsolutePosition.Y + DropdownAsset.Background.AbsoluteSize.Y + 42)
				OptionContainerAsset.Size = UDim2.new(0,DropdownAsset.Background.AbsoluteSize.X,0,OptionContainerAsset.ListLayout.AbsoluteContentSize.Y + 2)
			end)
			OptionContainerAsset.Visible = true
		else
			if ContainerRender then
				ContainerRender:Disconnect()
			end
			OptionContainerAsset.Visible = false
		end
	end)
	DropdownAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		DropdownAsset.Title.Size = UDim2.new(1,0,0,DropdownAsset.Title.TextBounds.Y + 2)
		DropdownAsset.Background.Position = UDim2.new(0.5,0,0,DropdownAsset.Title.Size.Y.Offset)
		DropdownAsset.Size = UDim2.new(1,0,0,DropdownAsset.Title.Size.Y.Offset + DropdownAsset.Background.Size.Y.Offset)
	end)
	--[[DropdownAsset.Background.Value:GetPropertyChangedSignal("TextBounds"):Connect(function()
		DropdownAsset.Background.Size = UDim2.new(1,0,0,DropdownAsset.Background.Value.TextBounds.Y + 2)
		DropdownAsset.Size = UDim2.new(1,0,0,DropdownAsset.Title.Size.Y.Offset + DropdownAsset.Background.Size.Y.Offset)
	end)]]

	local function SetOptionState(Option,Toggle)
		local Selected = {}

		-- Value Setting
		if Option.Mode == "Button" then
			for Index, Item in pairs(Dropdown.List) do
				if Item.Mode == "Button" then
					if Item.Instance then
						Item.Instance.BorderColor3 = Color3.fromRGB(60,60,60)
					end
					Item.Value = false
				end
			end
			Option.Value = true
			OptionContainerAsset.Visible = false
		elseif Option.Mode == "Toggle" then
			Option.Value = Toggle
		end

		Option.Instance.BorderColor3 = Option.Value
			and Window.Color or Color3.fromRGB(60,60,60)

		-- Selected Setting
		for Index, Item in pairs(Dropdown.List) do
			if Item.Value then
				Selected[#Selected + 1] = Item.Name
			end
		end

		-- Dropdown Title Setting
		if #Selected == 0 then
			DropdownAsset.Background.Value.Text = "..."
		else
			DropdownAsset.Background.Value.Text = table.concat(Selected,", ")
		end

		Dropdown.Value = Selected
		if Option.Callback then
			Option.Callback(Dropdown.Value,Option)
		end
		Window.Flags[Dropdown.Flag] = Dropdown.Value
	end

	for Index, Option in pairs(Dropdown.List) do
		local OptionAsset = GetAsset("Dropdown/Option")
		OptionAsset.Parent = OptionContainerAsset
		OptionAsset.Title.Text = Option.Name
		Option.Instance = OptionAsset

		table.insert(Window.Colorable, OptionAsset)
		OptionAsset.MouseButton1Click:Connect(function()
			SetOptionState(Option,not Option.Value)
		end)
		OptionAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
			OptionAsset.Size = UDim2.new(1,0,0,OptionAsset.Title.TextBounds.Y + 2)
		end)
	end
	for Index, Option in pairs(Dropdown.List) do
		if Option.Value then
			SetOptionState(Option,Option.Value)
		end
	end

	function Dropdown:BulkAdd(Table)
		for Index,Option in pairs(Table) do
			local OptionAsset = GetAsset("Dropdown/Option")
			OptionAsset.Parent = OptionContainerAsset
			OptionAsset.Title.Text = Option.Name
			Option.Instance = OptionAsset

			table.insert(Window.Colorable, OptionAsset)
			table.insert(Dropdown.List,Option)
			OptionAsset.MouseButton1Click:Connect(function()
				SetOptionState(Option,not Option.Value)
			end)
			OptionAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
				OptionAsset.Size = UDim2.new(1,0,0,OptionAsset.Title.TextBounds.Y + 2)
			end)
		end
		for Index, Option in pairs(Dropdown.List) do
			if Option.Value then
				SetOptionState(Option,Option.Value)
			end
		end
	end
	function Dropdown:RemoveOption(Name)
		for Index, Option in pairs(Dropdown.List) do
			if Option.Name == Name then
				Option.Instance:Destroy()
				Dropdown.List[Index] = nil
			end
		end
	end
	function Dropdown:Clear()
		for Index, Option in pairs(Dropdown.List) do
			Option.Instance:Destroy()
			Dropdown.List[Index] = nil
		end
	end
	function Dropdown:SetValue(Options)
		if #Options == 0 then
			DropdownAsset.Background.Value.Text = "..."
			return
		end
		for Index, Option in pairs(Dropdown.List) do
			if table.find(Options,Option.Name) then
				SetOptionState(Option,true)
			else
				if Option.Mode == "Button" and Option.Instance then
					Option.Value = false
					Option.Instance.BorderColor3 = Color3.fromRGB(60,60,60)
				elseif Option.Mode ~= "Button" then
					SetOptionState(Option,false)
				end
			end
		end
	end

	function Dropdown:SetName(Name)
		Dropdown.Name = Name
		DropdownAsset.Title.Text = Name
	end
	function Dropdown:ToolTip(Text)
		InitToolTip(DropdownAsset,ScreenAsset,Text)
	end
end
local function InitColorpicker(Parent,ScreenAsset,Window,Colorpicker)
	local ColorpickerAsset = GetAsset("Colorpicker/Colorpicker")
	local PaletteAsset = GetAsset("Colorpicker/Palette")
	ColorpickerAsset.Parent = Parent
	ColorpickerAsset.Title.Text = Colorpicker.Name
	PaletteAsset.Parent = ScreenAsset

	local PaletteRender = nil
	local SVRender = nil
	local HueRender = nil
	local AlphaRender = nil

	local function TableToColor(Table)
		if type(Table) ~= "table" then return Table end
		return Color3.fromHSV(Table[1],Table[2],Table[3])
	end
	local function FormatToString(Color)
		return math.round(Color.R * 255) .. "," .. math.round(Color.G * 255) .. "," .. math.round(Color.B * 255)
	end

	local function Update()
		Colorpicker.Value[6] = TableToColor(Colorpicker.Value)
		ColorpickerAsset.Color.BackgroundColor3 = Colorpicker.Value[6]
		PaletteAsset.SVPicker.BackgroundColor3 = Color3.fromHSV(Colorpicker.Value[1],1,1)
		PaletteAsset.SVPicker.Pin.Position = UDim2.new(Colorpicker.Value[2],0,1 - Colorpicker.Value[3],0)
		PaletteAsset.Hue.Pin.Position = UDim2.new(1 - Colorpicker.Value[1],0,0.5,0)

		PaletteAsset.Alpha.Pin.Position = UDim2.new(Colorpicker.Value[4],0,0.5,0)
		PaletteAsset.Alpha.Value.Text = Colorpicker.Value[4]
		PaletteAsset.Alpha.BackgroundColor3 = Colorpicker.Value[6]

		PaletteAsset.RGB.RGBBox.PlaceholderText = FormatToString(Colorpicker.Value[6])
		PaletteAsset.HEX.HEXBox.PlaceholderText = Colorpicker.Value[6]:ToHex()
		Window.Flags[Colorpicker.Flag] = Colorpicker.Value
		Colorpicker.Callback(Colorpicker.Value,Colorpicker.Value[6])
	end
	Update()

	ColorpickerAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		ColorpickerAsset.Size = UDim2.new(1,0,0,ColorpickerAsset.Title.TextBounds.Y)
	end)
	ColorpickerAsset.MouseButton1Click:Connect(function()
		if not PaletteAsset.Visible then
			PaletteAsset.Visible = true
			PaletteRender = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible then PaletteRender:Disconnect() end
				PaletteAsset.Position = UDim2.new(0,(ColorpickerAsset.Color.AbsolutePosition.X - PaletteAsset.AbsoluteSize.X) + 20,0,ColorpickerAsset.Color.AbsolutePosition.Y + 52)
			end)
		else
			PaletteRender:Disconnect()
			PaletteAsset.Visible = false
		end
	end)
	local activePointerPos = nil
	local activePressType = nil
	local stopActivePicker = nil
	local function isPointerPress(Input)
		return Input.UserInputType == Enum.UserInputType.MouseButton1
			or Input.UserInputType == Enum.UserInputType.Touch
	end
	local function inputToVector2(Input)
		return Vector2.new(Input.Position.X, Input.Position.Y)
	end
	local function isPointerMoveForActive(Input)
		if activePressType == Enum.UserInputType.Touch then
			return Input.UserInputType == Enum.UserInputType.Touch
		elseif activePressType == Enum.UserInputType.MouseButton1 then
			return Input.UserInputType == Enum.UserInputType.MouseMovement
		end
		return false
	end
	BracketUIS.InputChanged:Connect(function(Input)
		if isPointerMoveForActive(Input) then
			activePointerPos = inputToVector2(Input)
		end
	end)
	BracketUIS.InputEnded:Connect(function(Input)
		if activePressType and Input.UserInputType == activePressType then
			activePressType = nil
			activePointerPos = nil
		end
		if isPointerPress(Input) and stopActivePicker then stopActivePicker() end
	end)
	local function trackPicker(Area, onMove)
		local render = nil
		local function stop()
			if render then render:Disconnect(); render = nil end
			if stopActivePicker == stop then stopActivePicker = nil end
		end
		local function apply()
			local Pointer = activePointerPos
			if not Pointer then
				local okMouse, mousePos = pcall(function() return BracketUIS:GetMouseLocation() end)
				if not okMouse or typeof(mousePos) ~= "Vector2" then return end
				Pointer = mousePos
			end
			local AbsPos, AbsSize = Area.AbsolutePosition, Area.AbsoluteSize
			if AbsSize.X <= 0 or AbsSize.Y <= 0 then return end
			onMove(
				math.clamp((Pointer.X - AbsPos.X) / AbsSize.X, 0, 1),
				math.clamp((Pointer.Y - AbsPos.Y) / AbsSize.Y, 0, 1)
			)
		end
		Area.InputBegan:Connect(function(Input)
			if not isPointerPress(Input) then return end
			activePressType = Input.UserInputType
			activePointerPos = inputToVector2(Input)
			if stopActivePicker then stopActivePicker() end
			stopActivePicker = stop
			apply()
			render = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible then stop() return end
				apply()
			end)
		end)
		Area.InputEnded:Connect(function(Input)
			if isPointerPress(Input) then stop() end
		end)
		return stop
	end
	trackPicker(PaletteAsset.SVPicker, function(x, y)
		Colorpicker.Value[2] = x
		Colorpicker.Value[3] = 1 - y
		Update()
	end)
	trackPicker(PaletteAsset.Hue, function(x)
		Colorpicker.Value[1] = 1 - x
		Update()
	end)
	trackPicker(PaletteAsset.Alpha, function(x)
		Colorpicker.Value[4] = math.floor(x * 10^2) / (10^2) -- idk %.2f little bit broken with this
		Update()
	end)
	function Colorpicker:SetName(Name)
		Colorpicker.Name = Name
		ColorpickerAsset.Title.Text = Name
	end
	function Colorpicker:SetCallback(Callback)
		Colorpicker.Callback = Callback
	end
	function Colorpicker:SetValue(HSVAR)
		Colorpicker.Value = HSVAR
		Update()
	end
	function Colorpicker:ToolTip(Text)
		InitToolTip(ColorpickerAsset,ScreenAsset,Text)
	end

	table.insert(Window.Colorable,PaletteAsset.Rainbow.Tick)
	PaletteAsset.Rainbow.Tick.BackgroundColor3 = Colorpicker.Value[5] and Window.Color or Color3.fromRGB(60,60,60)
	PaletteAsset.Rainbow.MouseButton1Click:Connect(function()
		Colorpicker.Value[5] = not Colorpicker.Value[5]
		PaletteAsset.Rainbow.Tick.BackgroundColor3 = Colorpicker.Value[5] and Window.Color or Color3.fromRGB(60,60,60)
	end)
	local ColorpickerHeartbeat = BracketRunService.Heartbeat:Connect(function()
		if Colorpicker.Value[5] then
			if PaletteAsset.Visible then
				Colorpicker.Value[1] = Window.RainbowHue
				Update()
			else 
				Colorpicker.Value[1] = Window.RainbowHue
				Colorpicker.Value[6] = TableToColor(Colorpicker.Value)
				ColorpickerAsset.Color.BackgroundColor3 = Colorpicker.Value[6]
				Window.Flags[Colorpicker.Flag] = Colorpicker.Value
				Colorpicker.Callback(Colorpicker.Value,Colorpicker.Value[6])
			end
		end
	end)
	PaletteAsset.Destroying:Connect(function()
		if ColorpickerHeartbeat then ColorpickerHeartbeat:Disconnect() end
	end)

	PaletteAsset.RGB.RGBBox.FocusLost:Connect(function(Enter)
		if not Enter then return end
		local ColorString = string.split(string.gsub(PaletteAsset.RGB.RGBBox.Text," ",""),",")
		local Hue,Saturation,Value = Color3.fromRGB(ColorString[1],ColorString[2],ColorString[3]):ToHSV()
		PaletteAsset.RGB.RGBBox.Text = ""
		Colorpicker.Value[1] = Hue
		Colorpicker.Value[2] = Saturation
		Colorpicker.Value[3] = Value
		Update()
	end)
	PaletteAsset.HEX.HEXBox.FocusLost:Connect(function(Enter)
		if not Enter then return end
		local Hue,Saturation,Value = Color3.fromHex("#" .. PaletteAsset.HEX.HEXBox.Text):ToHSV()
		PaletteAsset.RGB.RGBBox.Text = ""
		Colorpicker.Value[1] = Hue
		Colorpicker.Value[2] = Saturation
		Colorpicker.Value[3] = Value
		Update()
	end)
end

local Bracket = InitScreen()
function Bracket:Window(Window)
	Window = GetType(Window,{},"table")
	Window.Name = GetType(Window.Name,"Window","string")
	Window.Color = GetType(Window.Color,Color3.new(1,0.5,0.25),"Color3")
	Window.Size = GetType(Window.Size,UDim2.new(0,496,0,496),"UDim2")
	Window.Position = GetType(Window.Position,UDim2.new(0.5,-248,0.5,-248),"UDim2")
	Window.Enabled = GetType(Window.Enabled,true,"boolean")

	Window.RainbowHue = 0
	Window.Colorable = {}
	Window.Elements = {}
	Window.Flags = {}

	local WindowAsset = InitWindow(Bracket.ScreenAsset,Window)
	function Window:Tab(Tab)
		Tab = GetType(Tab,{},"table")
		Tab.Name = GetType(Tab.Name,"Tab","string")
		local TabPane = InitTab(Bracket.ScreenAsset,WindowAsset,Window,Tab)

		function Tab:AddConfigSection(PFName,Side)
			local ConfigSection = Tab:Section({Name = "Configs",Side = Side}) do
				local ConfigList, ConfigDropdown = ConfigsToList(PFName), nil
				local function UpdateList(Name)
					ConfigDropdown:Clear()
					ConfigList = ConfigsToList(PFName)
					ConfigDropdown:BulkAdd(ConfigList)
					ConfigDropdown:SetValue({Name or (ConfigList[1] and ConfigList[1].Name) or nil})
				end

				ConfigSection:Textbox({Name = "Create",IgnoreFlag = true,
					AutoClear = true,Placeholder = "Name",Callback = function(Text)
						Window:SaveConfig(PFName,Text)
						UpdateList(Text)
					end})
				ConfigDropdown = ConfigSection:Dropdown({Name = "List",IgnoreFlag = true,
					List = ConfigList})
				ConfigSection:Button({Name = "Save",Callback = function()
					if ConfigDropdown.Value and ConfigDropdown.Value[1] then
						Window:SaveConfig(PFName,ConfigDropdown.Value[1])
					end
				end})
				ConfigSection:Button({Name = "Load",Callback = function()
					if ConfigDropdown.Value and ConfigDropdown.Value[1] then
						Window:LoadConfig(PFName,ConfigDropdown.Value[1])
					end
				end})
				ConfigSection:Button({Name = "Delete",Callback = function()
					if ConfigDropdown.Value and ConfigDropdown.Value[1] then
						Window:DeleteConfig(PFName,ConfigDropdown.Value[1])
						UpdateList()
					end
				end})

				local DefaultConfig = Window:GetDefaultConfig(PFName)
				local ConfigDivider = ConfigSection:Divider({Text = DefaultConfig
					and "Default Config\n<font color=\"rgb(189,189,189)\">[ "..DefaultConfig.." ]</font>"
					or "Default Config"})
				ConfigSection:Button({Name = "Set",Callback = function()
					if ConfigDropdown.Value and ConfigDropdown.Value[1] then
						DefaultConfig = ConfigDropdown.Value[1]
						writefile(PFName.."\\DefaultConfig.txt",DefaultConfig)
						ConfigDivider:SetText(
							"Default Config\n<font color=\"rgb(189,189,189)\">[ "..DefaultConfig.." ]</font>")
					end
				end})
				ConfigSection:Button({Name = "Clear",Callback = function()
					writefile(PFName.."\\DefaultConfig.txt","")
					ConfigDivider:SetText("Default Config")
				end})
			end
		end

		function Tab:Divider(Divider)
			Divider = GetType(Divider,{},"table")
			Divider.Text = GetType(Divider.Text,"","string")
			InitDivider(TabPane(Divider.Side),Divider)
			return Divider
		end
		function Tab:Label(Label)
			Label = GetType(Label,{},"table")
			Label.Text = GetType(Label.Text,"Label","string")
			InitLabel(TabPane(Label.Side),Label)
			return Label
		end
		function Tab:Button(Button)
			Button = GetType(Button,{},"table")
			Button.Name = GetType(Button.Name,"Button","string")
			Button.Callback = GetType(Button.Callback,function() end,"function")
			InitButton(TabPane(Button.Side),Bracket.ScreenAsset,Window,Button)
			return Button
		end
		function Tab:Toggle(Toggle)
			Toggle = GetType(Toggle,{},"table")
			Toggle.Name = GetType(Toggle.Name,"Toggle","string")
			Toggle.Flag = GetType(Toggle.Flag,Toggle.Name,"string")

			Toggle.Value = GetType(Toggle.Value,false,"boolean")
			Toggle.Callback = GetType(Toggle.Callback,function() end,"function")
			Window.Elements[#Window.Elements + 1] = Toggle
			Window.Flags[Toggle.Flag] = Toggle.Value

			InitToggle(TabPane(Toggle.Side),Bracket.ScreenAsset,Window,Toggle)
			return Toggle
		end
		function Tab:Slider(Slider)
			Slider = GetType(Slider,{},"table")
			Slider.Name = GetType(Slider.Name,"Slider","string")
			Slider.Flag = GetType(Slider.Flag,Slider.Name,"string")

			Slider.Min = GetType(Slider.Min,0,"number")
			Slider.Max = GetType(Slider.Max,100,"number")
			Slider.Precise = GetType(Slider.Precise,0,"number")
			Slider.Unit = GetType(Slider.Unit,"","string")
			Slider.Value = GetType(Slider.Value,Slider.Max / 2,"number")
			Slider.Callback = GetType(Slider.Callback,function() end,"function")
			Window.Elements[#Window.Elements + 1] = Slider
			Window.Flags[Slider.Flag] = Slider.Value

			InitSlider(TabPane(Slider.Side),Bracket.ScreenAsset,Window,Slider)
			return Slider
		end
		function Tab:Textbox(Textbox)
			Textbox = GetType(Textbox,{},"table")
			Textbox.Name = GetType(Textbox.Name,"Textbox","string")
			Textbox.Flag = GetType(Textbox.Flag,Textbox.Name,"string")

			Textbox.Value = GetType(Textbox.Value,"","string")
			Textbox.NumbersOnly = GetType(Textbox.NumbersOnly,false,"boolean")
			Textbox.Placeholder = GetType(Textbox.Placeholder,"Input here","string")
			Textbox.Callback = GetType(Textbox.Callback,function() end,"function")
			Window.Elements[#Window.Elements + 1] = Textbox
			Window.Flags[Textbox.Flag] = Textbox.Value

			InitTextbox(TabPane(Textbox.Side),Bracket.ScreenAsset,Window,Textbox)
			return Textbox
		end
		function Tab:Keybind(Keybind)
			Keybind = GetType(Keybind,{},"table")
			Keybind.Name = GetType(Keybind.Name,"Keybind","string")
			Keybind.Flag = GetType(Keybind.Flag,Keybind.Name,"string")

			Keybind.Value = GetType(Keybind.Value,"NONE","string")
			Keybind.Mouse = GetType(Keybind.Mouse,false,"boolean")
			Keybind.Callback = GetType(Keybind.Callback,function() end,"function")
			Keybind.Blacklist = GetType(Keybind.Blacklist,{"W","A","S","D","Slash","Tab","Backspace","Escape","Space","Delete","Unknown","Backquote"},"table")
			Window.Elements[#Window.Elements + 1] = Keybind
			Window.Flags[Keybind.Flag] = Keybind.Value

			InitKeybind(TabPane(Keybind.Side),Bracket.ScreenAsset,Window,Keybind)
			return Keybind
		end
		function Tab:Dropdown(Dropdown)
			Dropdown = GetType(Dropdown,{},"table")
			Dropdown.Name = GetType(Dropdown.Name,"Dropdown","string")
			Dropdown.Flag = GetType(Dropdown.Flag,Dropdown.Name,"string")
			Dropdown.List = GetType(Dropdown.List,{},"table")
			Window.Elements[#Window.Elements + 1] = Dropdown
			Window.Flags[Dropdown.Flag] = Dropdown.Value

			InitDropdown(TabPane(Dropdown.Side),Bracket.ScreenAsset,Window,Dropdown)
			return Dropdown
		end
		function Tab:Colorpicker(Colorpicker)
			Colorpicker = GetType(Colorpicker,{},"table")
			Colorpicker.Name = GetType(Colorpicker.Name,"Colorpicker","string")
			Colorpicker.Flag = GetType(Colorpicker.Flag,Colorpicker.Name,"string")

			Colorpicker.Value = GetType(Colorpicker.Value,{1,1,1,0,false},"table")
			Colorpicker.Callback = GetType(Colorpicker.Callback,function() end,"function")
			Window.Elements[#Window.Elements + 1] = Colorpicker
			Window.Flags[Colorpicker.Flag] = Colorpicker.Value

			InitColorpicker(TabPane(Colorpicker.Side),Bracket.ScreenAsset,Window,Colorpicker)
			return Colorpicker
		end
		function Tab:Section(Section)
			Section = GetType(Section,{},"table")
			Section.Name = GetType(Section.Name,"Section","string")
			local SectionContainer = InitSection(TabPane(Section.Side),Section)

			function Section:Divider(Divider)
				Divider = GetType(Divider,{},"table")
				Divider.Text = GetType(Divider.Text,"","string")
				InitDivider(SectionContainer,Divider)
				return Divider
			end
			function Section:Label(Label)
				Label = GetType(Label,{},"table")
				Label.Text = GetType(Label.Text,"Label","string")
				InitLabel(SectionContainer,Label)
				return Label
			end
			function Section:Button(Button)
				Button = GetType(Button,{},"table")
				Button.Name = GetType(Button.Name,"Button","string")
				Button.Callback = GetType(Button.Callback,function() end,"function")
				InitButton(SectionContainer,Bracket.ScreenAsset,Window,Button)
				return Button
			end
			function Section:Toggle(Toggle)
				Toggle = GetType(Toggle,{},"table")
				Toggle.Name = GetType(Toggle.Name,"Toggle","string")
				Toggle.Flag = GetType(Toggle.Flag,Toggle.Name,"string")

				Toggle.Value = GetType(Toggle.Value,false,"boolean")
				Toggle.Callback = GetType(Toggle.Callback,function() end,"function")
				Window.Elements[#Window.Elements + 1] = Toggle
				Window.Flags[Toggle.Flag] = Toggle.Value

				InitToggle(SectionContainer,Bracket.ScreenAsset,Window,Toggle)
				return Toggle
			end
			function Section:Slider(Slider)
				Slider = GetType(Slider,{},"table")
				Slider.Name = GetType(Slider.Name,"Slider","string")
				Slider.Flag = GetType(Slider.Flag,Slider.Name,"string")

				Slider.Min = GetType(Slider.Min,0,"number")
				Slider.Max = GetType(Slider.Max,100,"number")
				Slider.Precise = GetType(Slider.Precise,0,"number")
				Slider.Unit = GetType(Slider.Unit,"","string")
				Slider.Value = GetType(Slider.Value,Slider.Max / 2,"number")
				Slider.Callback = GetType(Slider.Callback,function() end,"function")
				Window.Elements[#Window.Elements + 1] = Slider
				Window.Flags[Slider.Flag] = Slider.Value

				InitSlider(SectionContainer,Bracket.ScreenAsset,Window,Slider)
				return Slider
			end
			function Section:Textbox(Textbox)
				Textbox = GetType(Textbox,{},"table")
				Textbox.Name = GetType(Textbox.Name,"Textbox","string")
				Textbox.Flag = GetType(Textbox.Flag,Textbox.Name,"string")

				Textbox.Value = GetType(Textbox.Value,"","string")
				Textbox.NumbersOnly = GetType(Textbox.NumbersOnly,false,"boolean")
				Textbox.Placeholder = GetType(Textbox.Placeholder,"Input here","string")
				Textbox.Callback = GetType(Textbox.Callback,function() end,"function")
				Window.Elements[#Window.Elements + 1] = Textbox
				Window.Flags[Textbox.Flag] = Textbox.Value

				InitTextbox(SectionContainer,Bracket.ScreenAsset,Window,Textbox)
				return Textbox
			end
			function Section:Keybind(Keybind)
				Keybind = GetType(Keybind,{},"table")
				Keybind.Name = GetType(Keybind.Name,"Keybind","string")
				Keybind.Flag = GetType(Keybind.Flag,Keybind.Name,"string")

				Keybind.Value = GetType(Keybind.Value,"NONE","string")
				Keybind.Mouse = GetType(Keybind.Mouse,false,"boolean")
				Keybind.Callback = GetType(Keybind.Callback,function() end,"function")
				Keybind.Blacklist = GetType(Keybind.Blacklist,{"W","A","S","D","Slash","Tab","Backspace","Escape","Space","Delete","Unknown","Backquote"},"table")
				Window.Elements[#Window.Elements + 1] = Keybind
				Window.Flags[Keybind.Flag] = Keybind.Value

				InitKeybind(SectionContainer,Bracket.ScreenAsset,Window,Keybind)
				return Keybind
			end
			function Section:Dropdown(Dropdown)
				Dropdown = GetType(Dropdown,{},"table")
				Dropdown.Name = GetType(Dropdown.Name,"Dropdown","string")
				Dropdown.Flag = GetType(Dropdown.Flag,Dropdown.Name,"string")
				Dropdown.List = GetType(Dropdown.List,{},"table")
				Window.Elements[#Window.Elements + 1] = Dropdown
				Window.Flags[Dropdown.Flag] = Dropdown.Value

				InitDropdown(SectionContainer,Bracket.ScreenAsset,Window,Dropdown)
				return Dropdown
			end
			function Section:Colorpicker(Colorpicker)
				Colorpicker = GetType(Colorpicker,{},"table")
				Colorpicker.Name = GetType(Colorpicker.Name,"Colorpicker","string")
				Colorpicker.Flag = GetType(Colorpicker.Flag,Colorpicker.Name,"string")

				Colorpicker.Value = GetType(Colorpicker.Value,{1,1,1,0,false},"table")
				Colorpicker.Callback = GetType(Colorpicker.Callback,function() end,"function")
				Window.Elements[#Window.Elements + 1] = Colorpicker
				Window.Flags[Colorpicker.Flag] = Colorpicker.Value

				InitColorpicker(SectionContainer,Bracket.ScreenAsset,Window,Colorpicker)
				return Colorpicker
			end
			return Section
		end
		return Tab
	end
	return Window
end

function Bracket:TableToColor(Table)
	if type(Table) ~= "table" then return Table end
	return Color3.fromHSV(Table[1],Table[2],Table[3])
end

function Bracket:Notification(Notification)
	Notification = GetType(Notification,{},"table")
	Notification.Title = GetType(Notification.Title,"Title","string")
	Notification.Description = GetType(Notification.Description,"Description","string")

	local NotificationAsset = GetAsset("Notification/ND")
	NotificationAsset.Parent = Bracket.ScreenAsset.NDHandle
	NotificationAsset.Title.Text = Notification.Title
	NotificationAsset.Description.Text = Notification.Description
	NotificationAsset.Title.Size = UDim2.new(1,0,0,NotificationAsset.Title.TextBounds.Y)
	NotificationAsset.Description.Size = UDim2.new(1,0,0,NotificationAsset.Description.TextBounds.Y)
	NotificationAsset.Size = UDim2.new(
		0,GetLongest(
			NotificationAsset.Title.TextBounds.X,
			NotificationAsset.Description.TextBounds.X
		) + 24,
		0,NotificationAsset.ListLayout.AbsoluteContentSize.Y + 8
	)

	if Notification.Duration then
		task.spawn(function()
			for Time = Notification.Duration,1,-1 do
				NotificationAsset.Title.Close.Text = Time
				task.wait(1)
			end
			NotificationAsset.Title.Close.Text = 0

			if Notification.Callback then
				Notification.Callback()
			end
			NotificationAsset:Destroy()
		end)
	else
		NotificationAsset.Title.Close.MouseButton1Click:Connect(function()
			NotificationAsset:Destroy()
		end)
	end
end

function Bracket:Notification2(Notification)
	Notification = GetType(Notification,{},"table")
	Notification.Title = GetType(Notification.Title,"Title","string")
	Notification.Duration = GetType(Notification.Duration,5,"number")
	Notification.Color = GetType(Notification.Color,Color3.new(1,0.5,0.25),"Color3")

	local NotificationAsset = GetAsset("Notification/NL")
	NotificationAsset.Parent = Bracket.ScreenAsset.NLHandle
	NotificationAsset.Main.Title.Text = Notification.Title
	NotificationAsset.Main.GLine.BackgroundColor3 = Notification.Color
	NotificationAsset.Main.Size = UDim2.new(
		0,NotificationAsset.Main.Title.TextBounds.X + 10,
		0,NotificationAsset.Main.Title.TextBounds.Y + 6
	)
	NotificationAsset.Size = UDim2.new(
		0,0,0,NotificationAsset.Main.Size.Y.Offset + 4
	)

	local function TweenSize(X,Y,Callback)
		NotificationAsset:TweenSize(
			UDim2.new(0,X,0,Y),
			Enum.EasingDirection.InOut,
			Enum.EasingStyle.Linear,
			0.25,false,Callback
		)
	end

	TweenSize(NotificationAsset.Main.Size.X.Offset + 4,
	NotificationAsset.Main.Size.Y.Offset + 4,function()
		task.wait(Notification.Duration) TweenSize(0,
		NotificationAsset.Main.Size.Y.Offset + 4,function()
			if Notification.Callback then
				Notification.Callback()
			end NotificationAsset:Destroy()
		end)
	end)
end



    return Bracket
end

local function showNotice(title, body)
    local gui = newScreenGui(2147483000)
    if not gui then return end
    local ok = pcall(function()
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0)
        f.Position = UDim2.new(0.5, 0, 0, 16)
        f.Size = UDim2.fromOffset(560, 80)
        f.BackgroundColor3 = Color3.fromRGB(20, 14, 28)
        f.BackgroundTransparency = 0.06
        f.BorderSizePixel = 0
        f.Parent = gui
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = f
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, -20, 1, -10)
        l.Position = UDim2.fromOffset(10, 5)
        l.BackgroundTransparency = 1
        l.TextWrapped = true
        l.Font = (Enum.Font :: any).GothamSemibold
        l.TextSize = 13
        l.TextColor3 = Color3.fromRGB(255, 220, 230)
        l.Text = tostring(title) .. "\n" .. tostring(body)
        l.Parent = f
    end)
    if not ok then pcall(function() gui:Destroy() end) end
    task.delay(14, function() pcall(function() gui:Destroy() end) end)
end

local menuBracket, menuWindow = nil, nil
local menuInfoTick = nil

local function releaseMenuFocus()
    local screen = menuBracket and menuBracket.ScreenAsset
    if screen then
        pcall(function()
            for _, d in ipairs(screen:GetDescendants()) do
                if d:IsA("TextBox") then
                    pcall(function() d:ReleaseFocus() end)
                end
            end
        end)
    end
    if menuWindow then
        pcall(function()
            for _, el in pairs(menuWindow.Elements or {}) do
                if type(el) == "table" and el.Active then el.Active = false end
            end
        end)
    end
    pcall(function()
        local uis = game:GetService("UserInputService")
        if uis.ReleaseFocus then uis:ReleaseFocus() end
    end)
end

local function setMenuVisible(v)
    if not menuWindow then return end
    if not v then releaseMenuFocus() end
    menuWindow.Flags["UI/Blur"] = false
    pcall(function() menuWindow:Toggle(v) end)
    if not v then
        pcall(function() RunService:SetRobloxGuiFocused(false) end)
        releaseMenuFocus()
    end
end

--==============================================================
-- BysterHub watermark — Ixa Hub dynamic-island HUD widget (rebranded)
-- compact pill: logo orb, "BysterHub" title, status dot, session timer,
-- 4 signal bars. Hover expands: avatar headshot, display name / username,
-- session time, FRAME RATE + PING stat bars, Players / Running / Tab chips.
-- Draggable (saves Config.watermark.px / py); Settings controls drive
-- on / glow / speed / opacity; menu theme drives accent / secondary.
--==============================================================
local watermark = (function()
    local TweenService = game:GetService("TweenService")
    local WIDTH, HEIGHT, WIDE, EXP_H = 168, 32, 340, 182
    local COMPACT_RADIUS, EXP_RADIUS = HEIGHT / 2, 18
    local BARS = 4
    local WHITE = Color3.fromRGB(255, 255, 255)
    local MUTED_HEX = "#8A8A93"
    local SUCCESS = Color3.fromRGB(86, 230, 140)
    local DANGER = Color3.fromRGB(255, 95, 110)

    local root, island, islandCorner, stroke, scale, glowImg, bgGrad,
        compact, expanded, orb, orbGrad, orbLogo, titleLbl, dotFrame,
        compTimer, barsFrame, bars = nil, nil, nil, nil, nil, nil, nil,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    local expAvatar, expInitial, expName, expUser, expTime, expSessionLbl,
        fpsValue, pingValue, fpsCaption, pingCaption, fpsTrack, pingTrack,
        fpsFill, pingFill, playersValue, runningValue, tabValue,
        expFooter = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        nil, nil, nil, nil, nil, nil, nil

    local drag = nil
    local built = false
    local conns = {}
    local hoverHeld = false
    local expandT = 0
    local lastUpdate = 0
    local frameCount, lastFpsSample, fpsShown, pingShown = 0, 0, 60, 0
    local sessionStart = os.clock()

    local function healthColor(v, good, bad, lowerIsBetter)
        local t
        if lowerIsBetter then
            t = clamp((good - v) / math.max(1, bad - good), 0, 1)
        else
            t = clamp((v - bad) / math.max(1, good - bad), 0, 1)
        end
        return DANGER:Lerp(SUCCESS, t)
    end

    local function fmtTime(s)
        s = math.max(0, math.floor(tonumber(s) or 0))
        if s < 60 then return tostring(s) .. "s" end
        if s < 3600 then return string.format("%dm %02ds", math.floor(s / 60), s % 60) end
        return string.format("%dh %02dm", math.floor(s / 3600), math.floor((s % 3600) / 60))
    end

    local function palette()
        local accent = Config.watermark.accent or Color3.fromRGB(156, 86, 255)
        local secondary = Config.watermark.secondary or Color3.fromRGB(214, 178, 255)
        local bg = Color3.fromRGB(18, 15, 26):Lerp(accent, 0.10)
        local surface = Color3.fromRGB(30, 25, 43):Lerp(accent, 0.14)
        local surface2 = Color3.fromRGB(40, 33, 56):Lerp(accent, 0.12)
        local surface3 = Color3.fromRGB(52, 45, 72):Lerp(accent, 0.10)
        local muted = Color3.fromRGB(154, 152, 168):Lerp(accent, 0.22)
        local text = Color3.fromRGB(247, 244, 255)
        return accent, secondary, bg, surface, surface2, surface3, muted, text
    end

    local function applyColors()
        local accent, secondary, bg, surface, surface2, surface3, muted, text = palette()
        if bgGrad then
            bgGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, surface),
                ColorSequenceKeypoint.new(0.55, bg),
                ColorSequenceKeypoint.new(1, bg:Lerp(Color3.fromRGB(8, 7, 13), 0.35)),
            })
        end
        if orbGrad then
            orbGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, accent:Lerp(secondary, 0.30)),
                ColorSequenceKeypoint.new(1, secondary:Lerp(WHITE, 0.12)),
            })
        end
        if orb then orb.BackgroundColor3 = accent end
        if orbLogo then orbLogo.TextColor3 = WHITE end
        if stroke then stroke.Color = accent:Lerp(WHITE, 0.15) end
        if glowImg then glowImg.ImageColor3 = accent end
        if dotFrame then dotFrame.BackgroundColor3 = accent end
        if compTimer then compTimer.TextColor3 = muted end
        if titleLbl then titleLbl.TextColor3 = text end
        if dotFrame then dotFrame.BackgroundColor3 = accent end
        if barsFrame then
            for i = 1, BARS do
                if bars[i] then bars[i].BackgroundColor3 = muted end
            end
        end
        if compact then compact.BackgroundColor3 = surface end
        if expanded then expanded.BackgroundColor3 = bg end
        if expAvatar then expAvatar.BackgroundColor3 = surface3 end
        if expInitial then expInitial.TextColor3 = accent end
        if expName then expName.TextColor3 = text end
        if expUser then expUser.TextColor3 = muted end
        if expTime then expTime.TextColor3 = text end
        if expSessionLbl then expSessionLbl.TextColor3 = muted end
        if fpsCaption then fpsCaption.TextColor3 = muted end
        if pingCaption then pingCaption.TextColor3 = muted end
        if fpsTrack then fpsTrack.BackgroundColor3 = surface3 end
        if pingTrack then pingTrack.BackgroundColor3 = surface3 end
        if fpsValue then fpsValue.TextColor3 = text end
        if pingValue then pingValue.TextColor3 = text end
        if expFooter then expFooter.TextColor3 = muted end
        if island then island.BackgroundColor3 = surface end
        if runningValue then runningValue.TextColor3 = accent end
    end

    local function syncPosition()
        if root then
            root.Position = UDim2.new(0.5, Config.watermark.px or 0, 0, Config.watermark.py or 12)
        end
    end

    local function destroy()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        drag = nil
        hoverHeld = false
        expandT = 0
        lastUpdate = 0
        if root then pcall(function() root:Destroy() end) end
        root, island, islandCorner, stroke, scale, glowImg, bgGrad = nil, nil, nil, nil, nil, nil, nil
        compact, expanded, orb, orbGrad, orbLogo, titleLbl, dotFrame = nil, nil, nil, nil, nil, nil, nil
        compTimer, barsFrame = nil, nil
        bars = {}
        expAvatar, expInitial, expName, expUser, expTime, expSessionLbl = nil, nil, nil, nil, nil, nil
        fpsValue, pingValue, fpsCaption, pingCaption, fpsTrack, pingTrack = nil, nil, nil, nil, nil, nil
        fpsFill, pingFill, playersValue, runningValue, tabValue, expFooter = nil, nil, nil, nil, nil, nil
        built = false
    end

    local function bar(px, py, w, h, color)
        local f = Instance.new("Frame")
        f.BackgroundColor3 = color or WHITE
        f.BorderSizePixel = 0
        f.Position = UDim2.fromOffset(px, py)
        f.Size = UDim2.fromOffset(w, h)
        return f
    end

    local function label(props, parent)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.BorderSizePixel = 0
        l.Font = Enum.Font.Gotham
        l.TextColor3 = WHITE
        l.Text = props.Text or ""
        l.TextSize = props.TextSize or 12
        l.RichText = props.RichText ~= nil and props.RichText or false
        if props.TextColor3 then l.TextColor3 = props.TextColor3 end
        if props.Font then l.Font = props.Font end
        if props.AnchorPoint then l.AnchorPoint = props.AnchorPoint end
        if props.Position then l.Position = props.Position end
        if props.Size then l.Size = props.Size end
        if props.XAlign then l.TextXAlignment = props.XAlign end
        if props.YAlign then l.TextYAlignment = props.YAlign end
        if props.Truncate then l.TextTruncate = props.Truncate end
        l.Parent = parent
        return l
    end

    local function build()
        local gui = ensureOverlay()
        if not gui then return false end
        local accent, secondary, bg, surface, surface2, surface3, muted, text = palette()

        root = Instance.new("Frame")
        root.Name = "BysterHubIsland"
        root.AnchorPoint = Vector2.new(0.5, 0)
        root.Position = UDim2.new(0.5, Config.watermark.px or 0, 0, Config.watermark.py or 12)
        root.Size = UDim2.fromOffset(WIDTH, HEIGHT)
        root.BackgroundTransparency = 1
        root.BorderSizePixel = 0
        root.ZIndex = 40
        root.Active = true
        root.Parent = gui

        glowImg = Instance.new("ImageLabel")
        glowImg.Name = "Glow"
        glowImg.Image = "rbxassetid://18245826428"
        glowImg.ScaleType = Enum.ScaleType.Slice
        glowImg.SliceCenter = Rect.new(21, 21, 79, 79)
        glowImg.BackgroundTransparency = 1
        glowImg.BorderSizePixel = 0
        glowImg.ImageColor3 = accent
        glowImg.ImageTransparency = 0.55
        glowImg.Position = UDim2.fromOffset(-14, -10)
        glowImg.Size = UDim2.new(1, 28, 1, 26)
        glowImg.ZIndex = 1
        glowImg.Parent = root

        island = Instance.new("CanvasGroup")
        island.Name = "Island"
        island.Size = UDim2.fromScale(1, 1)
        island.BackgroundColor3 = surface
        island.BorderSizePixel = 0
        island.GroupTransparency = 1 - clamp(tonumber(Config.watermark.opacity) or 1, 0.2, 1)
        island.ClipsDescendants = true
        island.ZIndex = 2
        island.Parent = root

        bgGrad = Instance.new("UIGradient")
        bgGrad.Rotation = 90
        bgGrad.Parent = island

        islandCorner = Instance.new("UICorner")
        islandCorner.CornerRadius = UDim.new(0, COMPACT_RADIUS)
        islandCorner.Parent = island

        stroke = Instance.new("UIStroke")
        stroke.Color = accent
        stroke.Thickness = 1
        stroke.Transparency = 0.72
        stroke.Parent = island

        scale = Instance.new("UIScale")
        scale.Scale = 1
        scale.Parent = island

        --================ compact pill ================
        compact = Instance.new("CanvasGroup")
        compact.Name = "Compact"
        compact.Size = UDim2.fromScale(1, 1)
        compact.BackgroundTransparency = 1
        compact.BorderSizePixel = 0
        compact.ZIndex = 3
        compact.Parent = island

        orb = Instance.new("Frame")
        orb.Name = "LogoOrb"
        orb.AnchorPoint = Vector2.new(0, 0.5)
        orb.Position = UDim2.new(0, 5, 0.5, 0)
        orb.Size = UDim2.fromOffset(22, 22)
        orb.BackgroundColor3 = accent
        orb.BackgroundTransparency = 0.80
        orb.BorderSizePixel = 0
        orb.ZIndex = 4
        orb.Parent = compact
        local oc = Instance.new("UICorner")
        oc.CornerRadius = UDim.new(1, 0)
        oc.Parent = orb
        orbGrad = Instance.new("UIGradient")
        orbGrad.Rotation = 45
        orbGrad.Parent = orb

        orbLogo = label({
            Text = "⚛", TextSize = 15, Font = Enum.Font.GothamBold,
            Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, 0),
            XAlign = Enum.TextXAlignment.Center, YAlign = Enum.TextYAlignment.Center,
            TextColor3 = WHITE,
        }, orb)
        orbLogo.ZIndex = 5
        orbLogo.RichText = false

        titleLbl = label({
            Text = "BysterHub", TextSize = 13, Font = Enum.Font.GothamBold,
            AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 32, 0.5, 0),
            Size = UDim2.new(1, -100, 0, 18), XAlign = Enum.TextXAlignment.Left,
            TextColor3 = text, Truncate = Enum.TextTruncate.AtEnd,
        }, compact)
        titleLbl.ZIndex = 4

        local right = Instance.new("Frame")
        right.Name = "RightCluster"
        right.AnchorPoint = Vector2.new(1, 0.5)
        right.Position = UDim2.new(1, -9, 0.5, 0)
        right.Size = UDim2.fromOffset(0, 18)
        right.AutomaticSize = Enum.AutomaticSize.X
        right.BackgroundTransparency = 1
        right.ZIndex = 4
        right.Parent = compact
        local rl = Instance.new("UIListLayout")
        rl.FillDirection = Enum.FillDirection.Horizontal
        rl.HorizontalAlignment = Enum.HorizontalAlignment.Right
        rl.VerticalAlignment = Enum.VerticalAlignment.Center
        rl.SortOrder = Enum.SortOrder.LayoutOrder
        rl.Padding = UDim.new(0, 6)
        rl.Parent = right

        dotFrame = Instance.new("Frame")
        dotFrame.Name = "StatusDot"
        dotFrame.Size = UDim2.fromOffset(6, 6)
        dotFrame.BackgroundColor3 = accent
        dotFrame.BorderSizePixel = 0
        dotFrame.LayoutOrder = -1
        dotFrame.Parent = right
        local dc = Instance.new("UICorner")
        dc.CornerRadius = UDim.new(1, 0)
        dc.Parent = dotFrame

        compTimer = label({
            Text = "0s", TextSize = 12, Font = Enum.Font.GothamBold,
            Size = UDim2.fromOffset(0, 18), XAlign = Enum.TextXAlignment.Left,
            TextColor3 = muted,
        }, right)
        compTimer.AutomaticSize = Enum.AutomaticSize.X
        compTimer.LayoutOrder = 0
        compTimer.TextTruncate = Enum.TextTruncate.None

        barsFrame = Instance.new("Frame")
        barsFrame.Name = "SignalBars"
        barsFrame.Size = UDim2.fromOffset(BARS * 3 + (BARS - 1) * 2, 14)
        barsFrame.BackgroundTransparency = 1
        barsFrame.LayoutOrder = 1
        barsFrame.Parent = right
        bars = {}
        for i = 1, BARS do
            local b = Instance.new("Frame")
            b.AnchorPoint = Vector2.new(0, 1)
            b.Position = UDim2.new(0, (i - 1) * 5, 1, 0)
            b.Size = UDim2.fromOffset(3, 3 + i * 2)
            b.BackgroundColor3 = muted
            b.BorderSizePixel = 0
            b.Parent = barsFrame
            local bc = Instance.new("UICorner")
            bc.CornerRadius = UDim.new(1, 0)
            bc.Parent = b
            bars[i] = b
        end

        --================ expanded panel ================
        expanded = Instance.new("CanvasGroup")
        expanded.Name = "Expanded"
        expanded.Size = UDim2.fromScale(1, 1)
        expanded.BackgroundColor3 = bg
        expanded.BackgroundTransparency = 1
        expanded.BorderSizePixel = 0
        expanded.GroupTransparency = 1
        expanded.Visible = false
        expanded.ZIndex = 3
        expanded.Parent = island

        local header = Instance.new("Frame")
        header.Name = "Header"
        header.Position = UDim2.fromOffset(16, 12)
        header.Size = UDim2.new(1, -32, 0, 48)
        header.BackgroundTransparency = 1
        header.Parent = expanded

        expAvatar = Instance.new("ImageLabel")
        expAvatar.Name = "Avatar"
        expAvatar.Size = UDim2.fromOffset(48, 48)
        expAvatar.BackgroundColor3 = surface3
        expAvatar.BorderSizePixel = 0
        expAvatar.Image = ""
        expAvatar.Parent = header
        local ac = Instance.new("UICorner")
        ac.CornerRadius = UDim.new(0, 12)
        ac.Parent = expAvatar
        pcall(function()
            if LP and LP.UserId then
                expAvatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LP.UserId) .. "&w=150&h=150"
            end
        end)

        expInitial = label({
            Text = "", TextSize = 18, Font = Enum.Font.GothamBold,
            Size = UDim2.fromScale(1, 1), XAlign = Enum.TextXAlignment.Center,
            YAlign = Enum.TextYAlignment.Center, TextColor3 = accent,
        }, expAvatar)
        expInitial.ZIndex = 1

        expName = label({
            Text = "", TextSize = 15, Font = Enum.Font.GothamBold,
            Position = UDim2.fromOffset(60, 4), Size = UDim2.new(1, -160, 0, 20),
            XAlign = Enum.TextXAlignment.Left, TextColor3 = text,
            Truncate = Enum.TextTruncate.AtEnd,
        }, header)

        expUser = label({
            Text = "", TextSize = 12, Font = Enum.Font.Gotham,
            Position = UDim2.fromOffset(60, 25), Size = UDim2.new(1, -160, 0, 15),
            XAlign = Enum.TextXAlignment.Left, TextColor3 = muted,
            Truncate = Enum.TextTruncate.AtEnd,
        }, header)

        expTime = label({
            Text = "0s", TextSize = 20, Font = Enum.Font.GothamBold,
            AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2),
            Size = UDim2.fromOffset(90, 24), XAlign = Enum.TextXAlignment.Right,
            TextColor3 = text,
        }, header)

        expSessionLbl = label({
            Text = "session", TextSize = 12, Font = Enum.Font.Gotham,
            AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 26),
            Size = UDim2.fromOffset(90, 14), XAlign = Enum.TextXAlignment.Right,
            TextColor3 = muted,
        }, header)

        local stats = Instance.new("Frame")
        stats.Name = "Stats"
        stats.Position = UDim2.fromOffset(16, 68)
        stats.Size = UDim2.new(1, -32, 0, 42)
        stats.BackgroundTransparency = 1
        stats.Parent = expanded

        local function statBlock(x, caption)
            local box = Instance.new("Frame")
            box.Position = x
            box.Size = UDim2.new(0.5, -10, 1, 0)
            box.BackgroundTransparency = 1
            box.Parent = stats
            local value = label({
                Size = UDim2.new(1, -72, 0, 24), Text = "", TextSize = 20,
                Font = Enum.Font.GothamBold, RichText = true, TextColor3 = text,
                XAlign = Enum.TextXAlignment.Left,
            }, box)
            local cap = label({
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 7),
                Size = UDim2.fromOffset(72, 14), Text = caption, TextSize = 11,
                Font = Enum.Font.Gotham, TextColor3 = muted,
                XAlign = Enum.TextXAlignment.Right,
            }, box)
            local track = Instance.new("Frame")
            track.AnchorPoint = Vector2.new(0, 1)
            track.Position = UDim2.new(0, 0, 1, -4)
            track.Size = UDim2.new(1, 0, 0, 3)
            track.BackgroundColor3 = surface3
            track.BorderSizePixel = 0
            track.Parent = box
            local tc = Instance.new("UICorner")
            tc.CornerRadius = UDim.new(1, 0)
            tc.Parent = track
            local fill = Instance.new("Frame")
            fill.Size = UDim2.fromScale(0.8, 1)
            fill.BackgroundColor3 = SUCCESS
            fill.BorderSizePixel = 0
            fill.Parent = track
            local fc = Instance.new("UICorner")
            fc.CornerRadius = UDim.new(1, 0)
            fc.Parent = fill
            return fill, value, cap, track
        end

        fpsFill, fpsValue, fpsCaption, fpsTrack = statBlock(UDim2.fromScale(0, 0), "FRAME RATE")
        pingFill, pingValue, pingCaption, pingTrack = statBlock(UDim2.new(0.5, 10, 0, 0), "PING")

        local chips = Instance.new("Frame")
        chips.Name = "Chips"
        chips.Position = UDim2.fromOffset(16, 118)
        chips.Size = UDim2.new(1, -32, 0, 30)
        chips.BackgroundTransparency = 1
        chips.Parent = expanded
        local cl = Instance.new("UIListLayout")
        cl.FillDirection = Enum.FillDirection.Horizontal
        cl.VerticalAlignment = Enum.VerticalAlignment.Center
        cl.SortOrder = Enum.SortOrder.LayoutOrder
        cl.Padding = UDim.new(0, 8)
        cl.Parent = chips

        local function chip(order, caption, valueColor)
            local frame = Instance.new("Frame")
            frame.Size = UDim2.fromOffset(0, 30)
            frame.AutomaticSize = Enum.AutomaticSize.X
            frame.BackgroundColor3 = surface2
            frame.BorderSizePixel = 0
            frame.LayoutOrder = order
            frame.Parent = chips
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(1, 0)
            c.Parent = frame
            local ll = Instance.new("UIListLayout")
            ll.FillDirection = Enum.FillDirection.Horizontal
            ll.VerticalAlignment = Enum.VerticalAlignment.Center
            ll.SortOrder = Enum.SortOrder.LayoutOrder
            ll.Padding = UDim.new(0, 7)
            ll.Parent = frame
            local pad = Instance.new("Frame")
            pad.Size = UDim2.fromOffset(9, 1)
            pad.BackgroundTransparency = 1
            pad.LayoutOrder = 0
            pad.Parent = frame
            local capLbl = label({
                Size = UDim2.new(0, 0, 1, 0), Text = caption, TextSize = 12,
                Font = Enum.Font.Gotham, TextColor3 = muted,
            }, frame)
            capLbl.AutomaticSize = Enum.AutomaticSize.X
            capLbl.LayoutOrder = 1
            local valLbl = label({
                Size = UDim2.new(0, 0, 1, 0), Text = "", TextSize = 12,
                Font = Enum.Font.GothamBold, TextColor3 = valueColor or text,
            }, frame)
            valLbl.AutomaticSize = Enum.AutomaticSize.X
            valLbl.LayoutOrder = 2
            local tail = Instance.new("Frame")
            tail.Size = UDim2.fromOffset(9, 1)
            tail.BackgroundTransparency = 1
            tail.LayoutOrder = 3
            tail.Parent = frame
            return valLbl, frame
        end

        playersValue = chip(1, "Players", text)
        runningValue = chip(2, "Running", accent)
        runningValue.Text = "BysterFX"
        tabValue = chip(3, "Tab", text)
        tabValue.Text = "BysterFX"

        expFooter = label({
            Position = UDim2.fromOffset(16, 152), Size = UDim2.new(1, -32, 0, 14),
            Text = "BysterHub · dynamic island", TextSize = 11, Font = Enum.Font.Gotham,
            TextColor3 = muted, XAlign = Enum.TextXAlignment.Left,
        }, expanded)

        pcall(function()
            if LP then
                if expName then expName.Text = tostring(LP.DisplayName or LP.Name or "") end
                if expUser then expUser.Text = "@" .. tostring(LP.Name or "") end
                if expInitial then expInitial.Text = string.upper(string.sub(tostring(LP.DisplayName or LP.Name or "B"), 1, 1)) end
            end
        end)

        --================ interaction ================
        local function beginDrag(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                local parentSize = root.Parent and root.Parent.AbsoluteSize
                if not parentSize or parentSize.X < 50 or parentSize.Y < 50 then
                    local cam = Workspace.CurrentCamera
                    parentSize = (cam and cam.ViewportSize) or Vector2.new(1920, 1080)
                    if parentSize.X < 50 or parentSize.Y < 50 then parentSize = Vector2.new(1920, 1080) end
                end
                local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
                local bx = root.Position.X.Offset or 0
                local by = root.Position.Y.Offset or 12
                local halfW = w * 0.5
                local minX = halfW + 4 - parentSize.X * 0.5
                local maxX = math.max(minX, parentSize.X * 0.5 - halfW - 4)
                drag = {
                    start = input.Position,
                    baseX = bx,
                    baseY = by,
                    px = bx,
                    py = by,
                    minX = minX,
                    maxX = maxX,
                    minY = 4,
                    maxY = math.max(4, parentSize.Y - h - 4),
                }
                hoverHeld = false
            end
        end
        conns[#conns + 1] = root.InputBegan:Connect(beginDrag)
        conns[#conns + 1] = root.MouseEnter:Connect(function()
            if drag then return end
            hoverHeld = true
        end)
        conns[#conns + 1] = root.MouseLeave:Connect(function()
            if drag then return end
            hoverHeld = false
        end)
        conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
            if not drag or not root then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local d = input.Position - drag.start
                local nx = clamp(drag.baseX + d.X, drag.minX, drag.maxX)
                local ny = clamp(drag.baseY + d.Y, drag.minY, drag.maxY)
                drag.px, drag.py = nx, ny
                root.Position = UDim2.new(0.5, math.floor(nx + 0.5), 0, math.floor(ny + 0.5))
            end
        end)
        conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
            if drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                if drag.px and drag.py then
                    Config.watermark.px = drag.px
                    Config.watermark.py = drag.py
                    root.Position = UDim2.new(0.5, math.floor(drag.px + 0.5), 0, math.floor(drag.py + 0.5))
                end
                drag = nil
                hoverHeld = false
            end
        end)

        applyColors()
        built = true
        return true
    end

    local function samplePing()
        local ping = 0
        local okP, p = pcall(function()
            if LP and LP.GetNetworkPing then return LP:GetNetworkPing() * 1000 end
            return 0
        end)
        if okP and type(p) == "number" and p > 0 then ping = p end
        if ping <= 0 then
            local okS, sp = pcall(function()
                local statsService = game:GetService("Stats")
                local item = statsService.Network.ServerStatsItem["Data Ping"]
                return item and item:GetValue() or 0
            end)
            if okS and type(sp) == "number" then ping = sp end
        end
        pingShown = pingShown > 0 and (pingShown * 0.5 + ping * 0.5) or ping
        return pingShown
    end

    local function update(now)
        if not Config.watermark.on then
            if root then root.Visible = false end
            return
        end
        if not built or not root or not root.Parent then
            destroy()
            if not build() then return end
        end
        root.Visible = true

        local dt = lastUpdate > 0 and clamp(now - lastUpdate, 0, 0.1) or 0.016
        lastUpdate = now

        -- frame counter
        frameCount = frameCount + 1
        if now - lastFpsSample >= 0.5 then
            if lastFpsSample > 0 then
                local elapsed = math.max(now - lastFpsSample, 0.001)
                local fps = math.floor(frameCount / elapsed + 0.5)
                fpsShown = fpsShown > 0 and (fpsShown * 0.4 + fps * 0.6) or fps
                pingShown = samplePing()
                local session = fmtTime(os.clock() - sessionStart)
                if compTimer then compTimer.Text = session end
                if expTime then expTime.Text = session end
                local fpsCol = healthColor(fpsShown, 50, 30, false)
                local pingCol = healthColor(pingShown, 90, 180, true)
                if fpsValue then
                    fpsValue.Text = tostring(math.floor(fpsShown + 0.5)) ..
                        string.format('<font size="12" color="%s"> fps</font>', MUTED_HEX)
                end
                if pingValue then
                    pingValue.Text = tostring(math.floor(pingShown + 0.5)) ..
                        string.format('<font size="12" color="%s"> ms</font>', MUTED_HEX)
                end
                if fpsFill then
                    fpsFill.Size = UDim2.fromScale(clamp(fpsShown / 60, 0.05, 1), 1)
                    fpsFill.BackgroundColor3 = fpsCol
                end
                if pingFill then
                    pingFill.Size = UDim2.fromScale(clamp(1 - (pingShown - 40) / 360, 0.05, 1), 1)
                    pingFill.BackgroundColor3 = pingCol
                end
                local activeBars = clamp(math.floor((clamp(1 - (pingShown - 40) / 360, 0, 1) * BARS) + 0.5), 1, BARS)
                if barsFrame and bars then
                    for i = 1, BARS do
                        local b = bars[i]
                        if b then
                            local on = i <= activeBars
                            b.BackgroundColor3 = on and (Config.watermark.accent or Color3.fromRGB(156, 86, 255)) or Color3.fromRGB(154, 152, 168)
                            b.BackgroundTransparency = on and 0 or 0.45
                        end
                    end
                end
            end
            frameCount = 0
            lastFpsSample = now
        end

        local okP, count = pcall(function() return #Players:GetPlayers() end)
        local okM, maxP = pcall(function() return Players.MaxPlayers end)
        if playersValue then
            playersValue.Text = tostring(okP and count or 0) .. "/" .. tostring(okM and maxP or 0)
        end

        -- expand / collapse smoothing
        local target = drag and expandT or ((hoverHeld and true) and 1 or 0)
        local speed = 12
        expandT = expandT + (target - expandT) * clamp(dt * speed, 0, 1)
        if math.abs(expandT - target) < 0.004 then expandT = target end
        local eased = expandT * expandT * (3 - 2 * expandT)
        local w = lerp(WIDTH, WIDE, eased)
        local h = lerp(HEIGHT, EXP_H, eased)
        local radius = lerp(COMPACT_RADIUS, EXP_RADIUS, eased)
        root.Size = UDim2.fromOffset(math.floor(w + 0.5), math.floor(h + 0.5))
        if islandCorner then islandCorner.CornerRadius = UDim.new(0, radius) end
        local bounce = 1 + 0.04 * math.sin(math.min(expandT, 1) * math.pi)
        if scale then scale.Scale = bounce end
        if compact then
            compact.GroupTransparency = clamp(expandT * 1.8, 0, 1)
            compact.Visible = expandT < 0.92
        end
        if expanded then
            expanded.Visible = expandT > 0.03
            expanded.GroupTransparency = clamp(1 - (expandT - 0.25) / 0.75, 0, 1)
        end
        if glowImg then
            glowImg.ImageTransparency = Config.watermark.glow and (0.50 + 0.10 * math.sin(now * 2.4 * (tonumber(Config.watermark.speed) or 1.6))) or 0.92
        end
        if island then
            island.GroupTransparency = 1 - clamp(tonumber(Config.watermark.opacity) or 1, 0.2, 1)
        end

        -- accent shimmer driven by the speed setting
        local spd = tonumber(Config.watermark.speed) or 1.6
        if bgGrad then bgGrad.Rotation = 90 + math.sin(now * 0.8 * spd) * 22 end
        if orbGrad then orbGrad.Rotation = 45 + math.sin(now * 1.3 * spd) * 40 end
    end

    local function setAccent(accent, secondary)
        if accent then Config.watermark.accent = accent end
        if secondary then Config.watermark.secondary = secondary end
        if built then applyColors() end
    end

    return {
        update = update, destroy = destroy, build = build,
        setAccent = setAccent, applyColors = applyColors, syncPosition = syncPosition,
    }
end)()

local function singleSelectList(names, selected, onPick)
    local list = {}
    for i = 1, #names do
        local idx = i
        list[i] = {
            Name = tostring(names[i]),
            Mode = "Button",
            Value = (i == selected),
            Callback = function(_, option)
                if option and option.Value == false then return end
                onPick(idx)
            end,
        }
    end
    return list
end

--==============================================================
-- SCP.txt feature engine (ported verbatim, lines 1-7511) inside its own scope
--==============================================================
local ENGINE
local okEngine, engineOrErr = pcall(function()
return (function()
local VERSION = "1.13.0"
local PLACE_ID = 5041144419
local LOG_FILE = "scp_silent_aim.log"
local REPORT_FILE = "scp_silent_aim.txt"
local MAX_STORED_LINES = 600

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

-- Executor globals can live outside _G/getgenv on some clients.
local DIRECT_API = {
    hookmetamethod = function() return hookmetamethod end,
    getnamecallmethod = function() return getnamecallmethod end,
    checkcaller = function() return checkcaller end,
    newcclosure = function() return newcclosure end,
    gethui = function() return gethui end,
    writefile = function() return writefile end,
    readfile = function() return readfile end,
    isfile = function() return isfile end,
    isfolder = function() return isfolder end,
    makefolder = function() return makefolder end,
    listfiles = function() return listfiles end,
    delfile = function() return delfile end,
    getcustomasset = function() return getcustomasset end,
    setclipboard = function() return setclipboard end,
    getrawmetatable = function() return getrawmetatable end,
    setreadonly = function() return setreadonly end,
    protect_gui = function() return protect_gui end,
    protectgui = function() return protectgui end,
    syn = function() return syn end,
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
local setclipboardFn = resolveApi("setclipboard") or resolveApi("toclipboard")
local hookmetamethodFn = resolveApi("hookmetamethod")
local checkcallerFn = resolveApi("checkcaller")
local namecallFn = resolveApi("getnamecallmethod")
local newcclosureFn = resolveApi("newcclosure")
local readfileFn = resolveApi("readfile") or resolveApi("read_file")
local isfileFn = resolveApi("isfile") or resolveApi("is_file")
local isfolderFn = resolveApi("isfolder") or resolveApi("is_folder")
local makefolderFn = resolveApi("makefolder") or resolveApi("make_folder")
local listfilesFn = resolveApi("listfiles") or resolveApi("list_files")
local delfileFn = resolveApi("delfile") or resolveApi("delete_file")
local getcustomassetFn = resolveApi("getcustomasset")
local gethuiFn = resolveApi("gethui")
local getrawmetatableFn = resolveApi("getrawmetatable")
local setreadonlyFn = resolveApi("setreadonly")
local protectGuiFn = resolveApi("protect_gui") or resolveApi("protectgui")
local HAS_FILES = type(writefileFn) == "function" and type(readfileFn) == "function"
    and type(isfileFn) == "function" and type(isfolderFn) == "function"
    and type(makefolderFn) == "function"

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.SilentAim) == "table" and type(env.SilentAim.stop) == "function" then
    pcall(env.SilentAim.stop)
    env.SilentAim = nil
end
if type(env.SpeedBypass) == "table" and type(env.SpeedBypass.stop) == "function" then
    pcall(env.SpeedBypass.stop)
    env.SpeedBypass = nil
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local LP = Players.LocalPlayer

--==============================================================
-- log
--==============================================================
local lines = {}
local lastFlush = 0
local function flush(force)
    if type(writefileFn) ~= "function" then return end
    local now = os.clock()
    if not force and now - lastFlush < 0.35 then return end
    lastFlush = now
    pcall(writefileFn, LOG_FILE, table.concat(lines, "\n") .. "\n")
end

local function add(tag, message, forceFlush)
    local line = string.format("[%s] [%s] %s", string.format("%.3f", os.clock()), tag, tostring(message))
    lines[#lines + 1] = line
    if #lines > MAX_STORED_LINES then table.remove(lines, 1) end
    pcall(print, "[SilentAim] " .. line)
    if forceFlush then flush(true) else flush(false) end
    return line
end

add("BOOT", string.format("scp_head_silent_aim v%s place=%s user=%s",
    VERSION, tostring(game.PlaceId), tostring(LP and LP.Name)), true)
if game.PlaceId ~= PLACE_ID then
    add("BOOT", "WARNING: unexpected place id " .. tostring(game.PlaceId), true)
end

--==============================================================
-- state / config
--==============================================================
local enabled = true
local stopped = false
local hooksInstalled = false
local oldNamecall = nil
local hookWrapper = nil
local renderConn = nil
local marker, fovRing = nil, nil
local fovGui, fovRingGui, markerGui = nil, nil, nil

local config = {
    fovPx = 200,           -- radius in pixels at 1080p, scaled to viewport height
    maxDistance = 900,     -- studs
    teamCheck = true,
    wallCheck = true,
    includeNPCs = false,
    targetSCPs = false,
    targetPart = "Auto",
    hitChance = 100,
    headChance = 100,
    torsoChance = 100,
    rootChance = 100,
    autoReload = false,
    indicator = true,
    showFov = true,
    aimOffset = Vector3.new(0, 0, 0),
    raySpoof = true,        -- redirect camera:ViewportPointToRay at the target head
    -- ESP (Sakura style, layout from Rivals.lua)
    esp = false,
    boxes = true,
    tracers = true,
    team = true,
    flower = true,
    espMaxDistance = 900,
    espSpin = 90,           -- sakura rotation, degrees per second
    espTeamCheck = false,   -- hide teammates from ESP
    chams = false,          -- Highlight ESP (roleplay)
    chamsWalls = true,
    -- world (roleplay)
    fullbright = false,
    noFog = false,
    camFov = nil,           -- nil = leave game FOV untouched
    -- player / movement (roleplay + speed bypass)
    speedOn = false,         -- real ON/OFF toggle; OFF at load touches nothing
    speed = 44,
    noclip = false,
    antiAfk = true,
    spoof = true,           -- humanoid WalkSpeed spoof for game scripts
    -- Feature ports (activated from state in applyState)
    speedHack = false,
    speedMult = 15,
    antiSlowdown = false,
    fly = false,
    flySpeed = 35,
    fling = false,
    flingV2 = false,
    flingPower = 300,
    flingRadius = 7,
    scpEsp = false,
    scpEspNames = true,
    weaponSkin = false,
    weaponSkinName = "Obsidian",
    weaponMaterial = "Default",
    weaponTintOn = false,
    weaponTint = "White",
    weaponRainbow = false,
    weaponRainbowSpeed = 1,
    antiNameTag = false,
    fallReducer = false,
    autoBuy = false,
    autoBuyItem = "M9",
    autoHatch = false,
    interactHack = false,
    interactPrompt = false,
}
local UI_DEFAULTS = {
    menuNX = -1, menuNY = -1,
    palette = 1, motion = true, sparks = true, fps = true, watermark = true, zoom = 85,
    -- aim
    silent = false, fovPx = 200, showFov = true, wallCheck = true, teamCheck = true,
    includeNPCs = false, raySpoof = true, indicator = true,
    targetPart = "Auto", hitChance = 100, headChance = 100, torsoChance = 100,
    rootChance = 100, maxDistance = 900, targetSCPs = false,
    autoReload = false,
    -- visuals
    esp = false, boxes = true, tracers = true, team = true, flower = true,
    espTeamCheck = false, espMaxDistance = 900, espSpin = 90,
    chams = false, chamsWalls = true,
    fullbright = false, noFog = false, camFov = 70,
    -- player
    speedOn = false, speed = 44, noclip = false, antiAfk = true, spoof = true,
    -- combat
    speedHack = false, speedMult = 15, antiSlowdown = false,
    fly = false, flySpeed = 35,
    fling = false, flingV2 = false, flingPower = 300, flingRadius = 7,
    -- extra
    scpEsp = false, scpEspNames = true,
    weaponSkin = false, weaponSkinName = "Obsidian", weaponMaterial = "Default",
    weaponTintOn = false, weaponTint = "White", weaponRainbow = false,
    weaponRainbowSpeed = 1,
    antiNameTag = false, fallReducer = false,
    autoBuy = false, autoBuyItem = "M9", autoHatch = false,
    interactHack = false, interactPrompt = false,
    -- cosmetics
    cageSkin = "Default", crateSkin = "Default", bagSkin = "Default",
    backItem = "None", backHideHair = false, backHideClothes = false,
    killFxMaster = false, killEffect = "None", killFxSelf = false, killFxOthers = false,
    c4Effect = "None", c4OnDeath = false,
    auraEnabled = false, auraParticle = "angel", auraColor = "White",
    -- BysterHub HUD overlay
    hudEnabled = true, hudWatermark = false, hudArrayList = false, hudKeybinds = false,
    hudKillFeed = false, hudTargetHUD = false, hudKeystrokes = false,
    hudAnimate = true, hudTheme = "BysterHub",
    opacity = 0.9, bgBrightness = 1.35, bgSaturation = 1, radius = 24, glow = 0.6,
    bgEffect = "Gradient", screenFx = "None", screenFxIntensity = 1, screenFxSpeed = 1,
    screenFxWind = 0.35, screenFxSize = 1, density = "Normal",
    customAccent = false, accentHex = "FF9CBD",
    autoLoad = false, autoLoadName = "", activeConfig = "",
    customBackId = "", customBackUrl = "", auraTextureId = "", auraTextureUrl = "",
}
UI_DEFAULTS.aimKey = "Right Mouse"
UI_DEFAULTS.aimSmooth = 5
UI_DEFAULTS.triggerbot = false
UI_DEFAULTS.triggerDelay = 60
UI_DEFAULTS.triggerRadius = 10
UI_DEFAULTS.noRecoil = false
UI_DEFAULTS.unlockSkins = false
UI_DEFAULTS.unlockWeapons = false
local state = {}
for k, v in pairs(UI_DEFAULTS) do state[k] = v end
local DEFAULTS = UI_DEFAULTS
local AuraV2, CameraFov
local setSilent = nil         -- assigned in the API section
local refreshMenu = nil       -- assigned by the menu section
local menuTick = nil          -- per-frame menu update
local destroyMenuGui = nil    -- menu teardown assigned by the menu section
local stopMenuConn = nil
local applyState = nil        -- state -> config/features
local function cloneDefaults()
    local out = {}
    for k, v in pairs(UI_DEFAULTS) do out[k] = v end
    return out
end

local manualTarget = nil       -- lowercased player name or nil
local currentTarget = nil
local spoofRay = nil           -- { origin, dir, part } computed in RenderStepped
local aimRayCache = nil        -- last verified aim plan (pos / part / clear)
local aimRayReady = false       -- plan is valid, unobstructed and a tool is held
local raySpoofAt = -10         -- os.clock() of the last consumed camera-ray spoof
local camRef = nil
local lastTargetName = nil
local lastShotLog = -10
local gunPayloads = 0
local redirected = 0
local shotsWithTarget = 0
local npcCache = {}
local npcCacheAt = 0
local lastKick = nil
local pendingLogs = {}
local localShotHits = {}
local heartConn = nil         -- movement / world maintainer
local menuConns = {}          -- menu + feature UI connections
local menuGui = nil
local menuBuilt = false
local function trackConn(c)
    if c then menuConns[#menuConns + 1] = c end
    return c
end

local function queueLog(tag, message, forceFlush)
    pendingLogs[#pendingLogs + 1] = { tag, message, forceFlush }
end

local function isCaller()
    if type(checkcallerFn) == "function" then
        local ok, res = pcall(checkcallerFn)
        return ok and res == true
    end
    return false
end

local function wrap(fn)
    if type(newcclosureFn) == "function" then
        local ok, c = pcall(newcclosureFn, fn)
        if ok then return c end
    end
    return fn
end

local function fmtArgs(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, math.min(n, 6) do
        local ok, s = pcall(tostring, select(i, ...))
        parts[i] = ok and s or "?"
        if #parts[i] > 80 then parts[i] = parts[i]:sub(1, 77) .. "..." end
    end
    return table.concat(parts, ", ")
end

local function fovRadiusPx()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    local scale = (vp and vp.Y > 0) and vp.Y / 1080 or 1
    return math.max(8, config.fovPx * scale)
end

--==============================================================
-- targeting
--==============================================================
local function findHead(character)
    if not character then return nil end
    local head = character:FindFirstChild("Head")
    if head and head:IsA("BasePart") then return head end
    for _, d in ipairs(character:GetDescendants()) do
        if d:IsA("BasePart") and string.lower(d.Name) == "head" then
            return d
        end
    end
    return nil
end

local function sameTeam(plr, character)
    local lt, tt = LP.Team, plr.Team
    if lt ~= nil and tt ~= nil then
        if lt == tt then return true end
        local sameName = false
        pcall(function() sameName = (lt.Name == tt.Name) end)
        if sameName then return true end
    end
    local la = LP.Character and LP.Character:GetAttribute("Team")
    local ta = character and character:GetAttribute("Team")
    if la ~= nil and ta ~= nil then
        if la == ta or tostring(la) == tostring(ta) then return true end
    end
    return false
end

--===== Silent-aim config helpers (own hook stays) =====
local SA_HITBOXES = {
    "Head", "HumanoidRootPart", "Torso", "UpperTorso", "LowerTorso",
    "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local SA_HITBOX_SET = {}
for _, n in ipairs(SA_HITBOXES) do SA_HITBOX_SET[n] = true end
local saRayParams = RaycastParams.new()
saRayParams.FilterType = Enum.RaycastFilterType.Exclude
saRayParams.IgnoreWater = true
local saRayChar = nil

local function getCharacterPart(ch, partName)
    if not ch then return nil end
    if partName == "Torso" then
        local p = ch:FindFirstChild("Torso") or ch:FindFirstChild("UpperTorso")
        return (p and p:IsA("BasePart")) and p or nil
    elseif partName == "Head" then
        return findHead(ch)
    end
    local p = ch:FindFirstChild(partName)
    if p and p:IsA("BasePart") then return p end
    return nil
end

local function getVisibleHitPoint(part, targetChar)
    local localChar = LP and LP.Character
    if not localChar or not part or not targetChar then return nil end
    if saRayChar ~= localChar then
        saRayChar = localChar
        saRayParams.FilterDescendantsInstances = { localChar }
    end
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local origin = cam.CFrame.Position
    local half = part.Size * 0.5
    local localCam = part.CFrame:PointToObjectSpace(origin)
    local nearest = Vector3.new(
        math.clamp(localCam.X, -half.X + 0.02, half.X - 0.02),
        math.clamp(localCam.Y, -half.Y + 0.02, half.Y - 0.02),
        math.clamp(localCam.Z, -half.Z + 0.02, half.Z - 0.02)
    )
    local count = part.Size.Y > 1 and 3 or 2
    for i = 1, count do
        local point
        if i == 1 then
            point = part.CFrame:PointToWorldSpace(nearest)
        elseif i == 2 then
            point = part.Position
        else
            point = part.CFrame:PointToWorldSpace(Vector3.new(nearest.X, nearest.Y * 0.5, nearest.Z))
        end
        local dir = point - origin
        if dir.Magnitude <= 0.01 then return point end
        local res = workspace:Raycast(origin, dir, saRayParams)
        if not res then return point end
        if res.Instance and res.Instance:IsDescendantOf(targetChar) then
            return res.Position
        end
    end
    return nil
end

local function partScore(part, targetChar, center, camPos, fovSq, maxDistSq)
    if not part or not part:IsA("BasePart") then return nil, nil end
    local diff = camPos - part.Position
    if diff:Dot(diff) > maxDistSq then return nil, nil end
    local useWall = config.wallCheck
    local hitPoint = useWall and getVisibleHitPoint(part, targetChar) or part.Position
    if not hitPoint then return nil, nil end
    local cam = workspace.CurrentCamera
    if not cam then return nil, nil end
    local screenPoint, onScreen = cam:WorldToViewportPoint(hitPoint)
    if not onScreen or screenPoint.Z <= 0 then return nil, nil end
    local dx = screenPoint.X - center.X
    local dy = screenPoint.Y - center.Y
    local screenDistSq = dx * dx + dy * dy
    if screenDistSq >= fovSq then return nil, nil end
    return screenDistSq, hitPoint
end

local function getNearestHitbox(ch, center, camPos, fovSq, maxDistSq)
    local bestPart, bestScore, bestPoint = nil, math.huge, nil
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local seen = {}
    for _, name in ipairs(SA_HITBOXES) do
        local part = getCharacterPart(ch, name)
        if part and not seen[part] then
            seen[part] = true
            local preview, onScreen = cam:WorldToViewportPoint(part.Position)
            if onScreen and preview.Z > 0 then
                local dx, dy = preview.X - center.X, preview.Y - center.Y
                local previewScore = dx * dx + dy * dy
                if previewScore < bestScore and previewScore < fovSq then
                    local score, point = partScore(part, ch, center, camPos, fovSq, maxDistSq)
                    if score and score < bestScore then
                        bestPart, bestScore, bestPoint = part, score, point
                    end
                end
            end
        end
    end
    return bestPart, bestScore, bestPoint
end

local function getAutoTargetPart(ch, center, camPos, fovSq, maxDistSq)
    for idx = 1, 3 do
        local name, chance
        if idx == 1 then
            name, chance = "Head", tonumber(config.headChance) or 100
        elseif idx == 2 then
            name, chance = "Torso", tonumber(config.torsoChance) or 100
        else
            name, chance = "HumanoidRootPart", tonumber(config.rootChance) or 100
        end
        if chance > 0 then
            local part = getCharacterPart(ch, name)
            local score, point = partScore(part, ch, center, camPos, fovSq, maxDistSq)
            if score and math.random(1, 100) <= chance then
                return part, score, point
            end
        end
    end
    return nil, nil, nil
end

local function chooseTargetPart(ch, center, camPos, fovSq, maxDistSq)
    local mode = config.targetPart or "Auto"
    if mode == "Auto" then
        return getAutoTargetPart(ch, center, camPos, fovSq, maxDistSq)
    elseif mode == "Nearest Hitbox" then
        return getNearestHitbox(ch, center, camPos, fovSq, maxDistSq)
    end
    local part = getCharacterPart(ch, mode)
    local score, point = partScore(part, ch, center, camPos, fovSq, maxDistSq)
    return part, score, point
end

local function refreshNPCs()
    local list = {}
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Model") then
            local hum = d:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 and Players:GetPlayerFromCharacter(d) == nil then
                local head = findHead(d)
                if head then
                    list[#list + 1] = {
                        character = d, head = head, humanoid = hum,
                        name = d.Name, player = nil,
                    }
                end
            end
        end
    end
    npcCache = list
end

local function findTarget()
    if not enabled then return nil end
    local hitChance = tonumber(config.hitChance) or 100
    if hitChance < 100 and math.random(1, 100) > hitChance then return nil end
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local vp = cam.ViewportSize
    if not vp or vp.X <= 0 or vp.Y <= 0 then return nil end
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    local camPos = cam.CFrame.Position
    local fovSq = fovRadiusPx() ^ 2
    local maxDist = tonumber(config.maxDistance) or 900
    local maxDistSq = maxDist * maxDist
    local best, bestScore = nil, math.huge

    local want = manualTarget
    local function consider(name, plr, ch)
        if not ch then return end
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then return end
        if want and (not plr or string.lower(plr.Name) ~= want) then return end
        if config.teamCheck and plr and sameTeam(plr, ch) then return end
        local part, score, point = chooseTargetPart(ch, center, camPos, fovSq, maxDistSq)
        if not part or not score or not point then return end
        if score >= bestScore then return end
        local dist = (point - camPos).Magnitude
        if dist > maxDist then return end
        local screen = cam:WorldToViewportPoint(point)
        bestScore = score
        best = {
            name = name, player = plr, character = ch, head = findHead(ch) or part,
            part = part, partPos = point, humanoid = hum,
            pos = point + config.aimOffset, dist = dist, score = score, screen = screen,
        }
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then consider(plr.Name, plr, plr.Character) end
    end
    if config.includeNPCs then
        for _, npc in ipairs(npcCache) do
            if npc.character and npc.character.Parent then
                consider(npc.name, nil, npc.character)
            end
        end
    end
    if config.targetSCPs then
        local scpFolder = workspace:FindFirstChild("SCPs")
        if scpFolder then
            for _, model in ipairs(scpFolder:GetChildren()) do
                if model:IsA("Model") then consider(model.Name, nil, model) end
            end
        end
    end
    return best
end

-- Builds the spoofed camera ray + the exact surface point where that ray
-- meets the target head (used both by the ray hook and the payload rewrite).
-- Called from RenderStepped only; never from inside the __namecall hook.
local function computeAimRay(target)
    if not target or not target.character then return nil end
    local part = target.part or target.head
    if not part or not part.Parent then return nil end
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local camPos = cam.CFrame.Position
    local center = (target.partPos or part.Position) + config.aimOffset
    local delta = center - camPos
    local dist = delta.Magnitude
    if dist < 1 then return nil end
    local dir = delta / dist
    local params = RaycastParams.new()
    pcall(function() params.FilterType = Enum.RaycastFilterType.Exclude end)
    local filter = {}
    local lc = LP and LP.Character
    if lc then filter[#filter + 1] = lc end
    params.FilterDescendantsInstances = filter
    params.IgnoreWater = true
    local aimPos, hitPart = center, part
    local validHit = false
    local hit = workspace:Raycast(camPos, dir * (dist + 3), params)
    if hit and hit.Instance then
        local inst = hit.Instance
        -- only real body hitboxes are accepted as hit targets by the gun check
        if inst == part or (SA_HITBOX_SET[inst.Name] and inst:IsDescendantOf(target.character)) then
            aimPos = hit.Position
            hitPart = inst
            validHit = true
        end
    end
    -- Server gun checks run from the character, not the third-person camera.
    local clear = true
    if lc then
        local origin = camPos
        local head = lc:FindFirstChild("Head")
        local hrp = lc:FindFirstChild("HumanoidRootPart")
        if head and head:IsA("BasePart") then
            origin = head.Position
        elseif hrp and hrp:IsA("BasePart") then
            origin = hrp.Position
        end
        local toAim = aimPos - origin
        if toAim.Magnitude > 0.05 then
            local blockHit = workspace:Raycast(origin, toAim, params)
            if blockHit and blockHit.Instance then
                local inst = blockHit.Instance
                if inst:IsDescendantOf(target.character) then
                    -- Camera ray was blocked by an accessory/world prop while
                    -- the shot from the character is actually clean: aim at the
                    -- real body surface the shooter can see.
                    if not validHit and (inst == part or (SA_HITBOX_SET[inst.Name]
                        and inst:IsDescendantOf(target.character))) then
                        aimPos = blockHit.Position
                        hitPart = inst
                        validHit = true
                    end
                else
                    clear = false
                end
            end
        end
    end
    local partName = "?"
    local okName, n = pcall(function() return hitPart and hitPart.Name or "?" end)
    if okName and type(n) == "string" then partName = n end
    target.aimPos = aimPos
    target.hitPart = hitPart
    return { origin = camPos, dir = dir, part = hitPart, partName = partName,
        pos = aimPos, clear = clear, valid = validHit }
end

--==============================================================
-- drawing indicator + FOV ring (only if the executor has Drawing)
--==============================================================
local function setupDrawing()
    -- Drawing API first (when the executor provides it).
    pcall(function()
        if Drawing == nil then return end
        marker = Drawing.new("Circle")
        marker.Thickness = 2
        marker.Radius = 13
        marker.Filled = false
        marker.Color = Color3.fromRGB(0, 255, 130)
        marker.Transparency = 1
        marker.Visible = false

        fovRing = Drawing.new("Circle")
        fovRing.Thickness = 1.5
        fovRing.Radius = config.fovPx
        fovRing.Filled = false
        fovRing.Color = Color3.fromRGB(230, 230, 230)
        fovRing.Transparency = 0.55
        fovRing.Visible = true
    end)
    -- ScreenGui fallback: works on every executor even without Drawing.
    pcall(function()
        if fovGui then return end
        local parent = nil
        local gethuiFn = resolveApi("gethui")
        if type(gethuiFn) == "function" then
            local ok, h = pcall(gethuiFn)
            if ok and typeof(h) == "Instance" then parent = h end
        end
        if not parent then
            local ok, cg = pcall(function() return game:GetService("CoreGui") end)
            if ok and cg then parent = cg end
        end
        if not parent and LP then parent = LP:FindFirstChild("PlayerGui") end
        if not parent then return end
        local old = parent:FindFirstChild("BysterHubAimDrawing")
        if old then pcall(function() old:Destroy() end) end
        local gui = Instance.new("ScreenGui")
        gui.Name = "BysterHubAimDrawing"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 160
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = parent
        fovGui = gui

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
        stroke.Transparency = 0.4
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = ring
        fovRingGui = ring

        local dot = Instance.new("Frame")
        dot.Name = "TargetMarker"
        dot.AnchorPoint = Vector2.new(0.5, 0.5)
        dot.Size = UDim2.fromOffset(24, 24)
        dot.BackgroundTransparency = 1
        dot.BorderSizePixel = 0
        dot.Visible = false
        dot.Parent = gui
        local dc = Instance.new("UICorner")
        dc.CornerRadius = UDim.new(1, 0)
        dc.Parent = dot
        local ds = Instance.new("UIStroke")
        ds.Thickness = 2
        ds.Color = Color3.fromRGB(255, 156, 189)
        ds.Transparency = 0
        ds.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        ds.Parent = dot
        markerGui = dot
    end)
    if marker or fovRing or fovRingGui then
        add("UI", "Aim overlay ready: drawing=" .. tostring(marker ~= nil or fovRing ~= nil)
            .. " guiRing=" .. tostring(fovRingGui ~= nil), true)
    else
        add("UI", "Aim overlay failed: no Drawing and no ScreenGui parent", true)
    end
end

local function updateIndicator(target)
    if not marker and not fovRing and not fovRingGui and not markerGui then return end
    pcall(function()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize
        local ringVisible = enabled and config.showFov ~= false
        local radius = fovRadiusPx()
        if fovRing then
            if cam and vp and vp.X > 0 then
                fovRing.Position = Vector2.new(vp.X / 2, vp.Y / 2)
                fovRing.Radius = radius
            end
            fovRing.Visible = ringVisible
        end
        if fovRingGui then
            fovRingGui.Visible = ringVisible
            if ringVisible and cam and vp and vp.X > 0 then
                fovRingGui.Position = UDim2.fromOffset(vp.X / 2, vp.Y / 2)
                local d = math.floor(radius * 2 + 0.5)
                fovRingGui.Size = UDim2.fromOffset(d, d)
            end
        end
        local markerOn, mpos = false, nil
        if target and config.indicator and enabled and cam then
            local pos, onScreen = cam:WorldToViewportPoint(target.pos)
            if onScreen then
                markerOn, mpos = true, pos
            end
        end
        if marker then
            if markerOn and mpos then
                marker.Position = Vector2.new(mpos.X, mpos.Y)
                marker.Visible = true
            else
                marker.Visible = false
            end
        end
        if markerGui then
            if markerOn and mpos then
                markerGui.Position = UDim2.fromOffset(mpos.X, mpos.Y)
                markerGui.Visible = true
            else
                markerGui.Visible = false
            end
        end
    end)
end

--==============================================================
-- Sakura ESP (lightweight ScreenGui: box, tracer, team, flower)
-- Palette + flower geometry from Rivals.lua (Sakura palette).
--==============================================================
local SAKURA = {
    accent = Color3.fromHex("FF9CBD"),
    secondary = Color3.fromHex("C4A0FF"),
    dusk = Color3.fromHex("783B5A"),
    bg = Color3.fromHex("19121F"),
    text = Color3.fromHex("FFE6EF"),
    pale = Color3.fromHex("FFD3E2"),
    petal = Color3.fromHex("FF9CBD"):Lerp(Color3.fromHex("783B5A"), 0.25),
    bud = Color3.fromHex("C4A0FF"):Lerp(Color3.new(1, 1, 1), 0.5),
}
local SAKURA_R = 11
local SAKURA_PETALS = 5
local espGui = nil
local espEntries = {}
local espAccum = 0
local espAngle = 0

local function ensureEspGui()
    if espGui and espGui.Parent then return espGui end
    local parent = nil
    local gethuiFn = getApi("gethui")
    if type(gethuiFn) == "function" then
        local ok, h = pcall(gethuiFn)
        if ok and typeof(h) == "Instance" then parent = h end
    end
    if not parent then
        local ok, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok and cg then parent = cg end
    end
    if not parent then parent = LP:WaitForChild("PlayerGui") end
    local old = parent:FindFirstChild("BysterSakuraESP")
    if old then pcall(function() old:Destroy() end) end
    espGui = Instance.new("ScreenGui")
    espGui.Name = "BysterSakuraESP"
    espGui.ResetOnSpawn = false
    espGui.IgnoreGuiInset = true
    espGui.DisplayOrder = 100
    espGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    espGui.Parent = parent
    return espGui
end

-- Rivals.lua flower geometry: 5 rounded petals (r*.68 x r*.96) placed
-- r*.53 from center at 72 degree steps, rotated radially, bud dot r*.42.
local function buildSakura(parent)
    local r = SAKURA_R
    local pivot = Instance.new("Frame")
    pivot.Name = "Sakura"
    pivot.AnchorPoint = Vector2.new(0.5, 0.5)
    pivot.Size = UDim2.fromOffset(r * 2, r * 2)
    pivot.Position = UDim2.fromOffset(0, 0)
    pivot.Rotation = 0
    pivot.BackgroundTransparency = 1
    pivot.BorderSizePixel = 0
    pivot.Visible = false
    pivot.Parent = parent
    for i = 0, SAKURA_PETALS - 1 do
        local deg = i * (360 / SAKURA_PETALS)
        local theta = math.rad(deg)
        local petal = Instance.new("Frame")
        petal.Name = "Petal" .. tostring(i)
        petal.AnchorPoint = Vector2.new(0.5, 0.5)
        petal.Size = UDim2.fromOffset(r * 0.68, r * 0.96)
        petal.Position = UDim2.fromOffset(
            r + math.sin(theta) * r * 0.53,
            r - math.cos(theta) * r * 0.53
        )
        petal.Rotation = deg
        petal.BackgroundColor3 = SAKURA.petal
        petal.BorderSizePixel = 0
        petal.Parent = pivot
        local petalCorner = Instance.new("UICorner")
        petalCorner.CornerRadius = UDim.new(1, 0)
        petalCorner.Parent = petal
    end
    local bud = Instance.new("Frame")
    bud.Name = "Bud"
    bud.AnchorPoint = Vector2.new(0.5, 0.5)
    bud.Size = UDim2.fromOffset(r * 0.42, r * 0.42)
    bud.Position = UDim2.fromOffset(r, r)
    bud.BackgroundColor3 = SAKURA.bud
    bud.BorderSizePixel = 0
    bud.Parent = pivot
    local budCorner = Instance.new("UICorner")
    budCorner.CornerRadius = UDim.new(1, 0)
    budCorner.Parent = bud
    return pivot
end

local function createEspEntry(plr)
    local layer = ensureEspGui()
    if not layer then return nil end

    local box = Instance.new("Frame")
    box.Name = "Box"
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = layer
    local stroke = Instance.new("UIStroke")
    stroke.Color = SAKURA.accent
    stroke.Thickness = 1.4
    stroke.Transparency = 0.05
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = box
    local boxCorner = Instance.new("UICorner")
    boxCorner.CornerRadius = UDim.new(0, 2)
    boxCorner.Parent = box

    local team = Instance.new("TextLabel")
    team.Name = "Team"
    team.AnchorPoint = Vector2.new(0.5, 0)
    team.Size = UDim2.fromOffset(240, 16)
    team.BackgroundTransparency = 1
    team.BorderSizePixel = 0
    team.Font = Enum.Font.GothamMedium
    team.TextSize = 12
    team.TextColor3 = SAKURA.pale
    team.TextStrokeTransparency = 0.55
    team.TextStrokeColor3 = SAKURA.bg
    team.TextXAlignment = Enum.TextXAlignment.Center
    team.Text = ""
    team.Visible = false
    team.Parent = layer

    local tracer = Instance.new("Frame")
    tracer.Name = "Tracer"
    tracer.AnchorPoint = Vector2.new(0.5, 0.5)
    tracer.BackgroundColor3 = SAKURA.accent
    tracer.BackgroundTransparency = 0.35
    tracer.BorderSizePixel = 0
    tracer.Visible = false
    tracer.Parent = layer

    local flower = buildSakura(layer)
    local petals, bud = {}, nil
    for _, child in ipairs(flower:GetChildren()) do
        if child.Name == "Bud" then
            bud = child
        elseif string.sub(child.Name, 1, 5) == "Petal" then
            petals[#petals + 1] = child
        end
    end

    local entry = {
        box = box, stroke = stroke, team = team, tracer = tracer,
        flower = flower, petals = petals, bud = bud,
    }
    function entry.hide()
        box.Visible = false
        team.Visible = false
        tracer.Visible = false
        flower.Visible = false
    end
    function entry.destroy()
        pcall(function() box:Destroy() end)
        pcall(function() team:Destroy() end)
        pcall(function() tracer:Destroy() end)
        pcall(function() flower:Destroy() end)
    end
    return entry
end

local function applyEspTheme(colors)
    if not colors then return end
    SAKURA.accent = colors.accent
    SAKURA.secondary = colors.secondary
    SAKURA.dusk = colors.dusk
    SAKURA.bg = colors.base
    SAKURA.text = colors.ink
    SAKURA.pale = colors.pale
    SAKURA.petal = colors.petal
    SAKURA.bud = colors.bud
    for _, entry in pairs(espEntries) do
        if entry.stroke then entry.stroke.Color = colors.accent end
        if entry.tracer then entry.tracer.BackgroundColor3 = colors.accent end
        if entry.team then
            entry.team.TextColor3 = colors.pale
            entry.team.TextStrokeColor3 = colors.base
        end
        if entry.petals then
            for _, petal in ipairs(entry.petals) do petal.BackgroundColor3 = colors.petal end
        end
        if entry.bud then entry.bud.BackgroundColor3 = colors.bud end
    end
end

local function espBounds(model, cam)
    local root = model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
    if not root then return nil end
    local head = model:FindFirstChild("Head")
    local top
    if head then
        top = head.Position + Vector3.new(0, 0.55, 0)
    else
        top = root.Position + Vector3.new(0, 1.6, 0)
    end
    local bottom = root.Position - Vector3.new(0, 2.6, 0)
    local a, visA = cam:WorldToViewportPoint(top)
    local b, visB = cam:WorldToViewportPoint(bottom)
    if (not visA and not visB) or a.Z <= 0 or b.Z <= 0 then return nil end
    local height = math.max(8, math.abs(b.Y - a.Y))
    local width = math.max(6, height * 0.52)
    return (a.X + b.X) / 2 - width / 2, math.min(a.Y, b.Y), width, height, a
end

local function teamNameOf(plr, ch)
    local name = nil
    local ok, tm = pcall(function() return plr.Team end)
    if ok and tm then name = tm.Name end
    if (not name or name == "") and ch then
        local okA, attr = pcall(function() return ch:GetAttribute("Team") end)
        if okA and attr ~= nil and tostring(attr) ~= "" then
            name = tostring(attr):gsub("_", " ")
        end
    end
    if not name or name == "" then name = "No team" end
    return name
end

local function hideAllEsp()
    for _, entry in pairs(espEntries) do entry.hide() end
end

local function updateESP(dt)
    if not config.esp then
        hideAllEsp()
        return
    end
    espAccum = espAccum + dt
    if espAccum < 1 / 45 then return end
    espAccum = 0
    local cam = workspace.CurrentCamera
    if not cam then hideAllEsp() return end
    local vp = cam.ViewportSize
    if not vp or vp.X <= 0 or vp.Y <= 0 then hideAllEsp() return end
    local origin = cam.CFrame.Position
    local bottomCenter = Vector2.new(vp.X / 2, vp.Y)
    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            seen[plr] = true
            local entry = espEntries[plr]
            local ch = plr.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            local show = ch ~= nil and hum ~= nil and hum.Health > 0
            if show and config.espTeamCheck and sameTeam(plr, ch) then show = false end
            local x, y, w, h, headScreen
            if show then
                local root = ch:FindFirstChild("HumanoidRootPart")
                if not root or (root.Position - origin).Magnitude > config.espMaxDistance then
                    show = false
                else
                    x, y, w, h, headScreen = espBounds(ch, cam)
                    if not x then show = false end
                end
            end
            if show then
                if not entry then
                    entry = createEspEntry(plr)
                    espEntries[plr] = entry
                end
                if entry then
                    entry.box.Visible = config.boxes ~= false
                    entry.box.Position = UDim2.fromOffset(x, y)
                    entry.box.Size = UDim2.fromOffset(w, h)
                    entry.team.Visible = config.team ~= false
                    entry.team.Text = teamNameOf(plr, ch)
                    entry.team.Position = UDim2.fromOffset(x + w / 2, y + h + 3)
                    entry.flower.Visible = config.flower ~= false
                    entry.flower.Position = UDim2.fromOffset(x + w / 2, y - SAKURA_R * 1.55 - 2)
                    entry.flower.Rotation = espAngle
                    if config.tracers then
                        local target = Vector2.new(headScreen.X, headScreen.Y)
                        local dx, dy = target.X - bottomCenter.X, target.Y - bottomCenter.Y
                        local length = math.sqrt(dx * dx + dy * dy)
                        entry.tracer.Visible = length > 1
                        if length > 1 then
                            entry.tracer.Position = UDim2.fromOffset(
                                (bottomCenter.X + target.X) / 2,
                                (bottomCenter.Y + target.Y) / 2
                            )
                            entry.tracer.Size = UDim2.fromOffset(length, 1.2)
                            entry.tracer.Rotation = math.deg(math.atan2(dy, dx))
                        end
                    else
                        entry.tracer.Visible = false
                    end
                end
            elseif entry then
                entry.hide()
            end
        end
    end
    for plr, entry in pairs(espEntries) do
        if not seen[plr] then
            entry.destroy()
            espEntries[plr] = nil
        end
    end
end

--==============================================================
-- world (roleplay): fullbright / no fog / camera FOV
--==============================================================
local lightingBackup = nil
local originalFov = nil
local lastUiCamFov = nil

local function applyWorld()
    if not Lighting then return end
    if (config.fullbright or config.noFog) and not lightingBackup then
        lightingBackup = {
            Brightness = Lighting.Brightness,
            ClockTime = Lighting.ClockTime,
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
            FogEnd = Lighting.FogEnd,
            FogStart = Lighting.FogStart,
            GlobalShadows = Lighting.GlobalShadows,
        }
    end
    if config.fullbright then
        pcall(function()
            Lighting.Brightness = 3
            Lighting.ClockTime = 12
            Lighting.Ambient = Color3.fromRGB(160, 160, 160)
            Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 160)
            Lighting.GlobalShadows = false
        end)
    end
    if config.noFog then
        pcall(function()
            Lighting.FogEnd = 100000
            Lighting.FogStart = 100000
        end)
    end
    if not config.fullbright and not config.noFog and lightingBackup then
        pcall(function()
            for key, value in pairs(lightingBackup) do
                Lighting[key] = value
            end
        end)
        lightingBackup = nil
    end
end

local function restoreWorld()
    if Lighting and lightingBackup then
        pcall(function()
            for key, value in pairs(lightingBackup) do
                Lighting[key] = value
            end
        end)
        lightingBackup = nil
    end
end

local function captureFov()
    local cam = workspace.CurrentCamera
    if cam and originalFov == nil then originalFov = cam.FieldOfView end
end

local function applyFov(deg)
    local cam = workspace.CurrentCamera
    if not cam then return end
    captureFov()
    deg = tonumber(deg)
    if not deg then return end
    deg = math.clamp(deg, 40, 120)
    pcall(function() cam.FieldOfView = deg end)
end

local function restoreFov()
    local cam = workspace.CurrentCamera
    if cam and originalFov then
        pcall(function() cam.FieldOfView = originalFov end)
    end
    originalFov = nil
end

--==============================================================
-- chams (roleplay): Highlight instances on characters
--==============================================================
local chams = {}
local chamsActive = false
local chamsAccum = 0
local CHAM_NAME = "BysterCham"

local function clearChams()
    for character, highlight in pairs(chams) do
        if highlight then pcall(function() highlight:Destroy() end) end
        chams[character] = nil
    end
    chamsActive = false
end

local function updateChams(dt)
    if not config.chams then
        if chamsActive then clearChams() end
        return
    end
    chamsAccum = chamsAccum + (dt or 0)
    if chamsActive and chamsAccum < 0.1 then return end
    chamsAccum = 0
    chamsActive = true
    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local ch = plr.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if ch and hum and hum.Health > 0 and not (config.espTeamCheck and sameTeam(plr, ch)) then
                seen[ch] = true
                local highlight = chams[ch]
                if not highlight or highlight.Parent ~= ch then
                    highlight = ch:FindFirstChild(CHAM_NAME)
                    if not highlight then
                        highlight = Instance.new("Highlight")
                        highlight.Name = CHAM_NAME
                        highlight.Adornee = ch
                        highlight.Parent = ch
                    end
                    chams[ch] = highlight
                end
                highlight.FillColor = SAKURA.accent
                highlight.OutlineColor = SAKURA.pale
                highlight.FillTransparency = 0.55
                highlight.OutlineTransparency = 0
                highlight.DepthMode = config.chamsWalls
                    and Enum.HighlightDepthMode.AlwaysOnTop
                    or Enum.HighlightDepthMode.Occluded
            end
        end
    end
    for character, highlight in pairs(chams) do
        if not seen[character] then
            pcall(function() highlight:Destroy() end)
            chams[character] = nil
        end
    end
end

--==============================================================
-- movement + WalkSpeed bypass (from scp_speed_bypass v2.6.1)
--==============================================================
local MIN_SPEED = 8
local MAX_SPEED = 48       -- dumper v2.1: walk_48 with spoofed reads was CLEAN
local walkCap = MAX_SPEED
local realBaseline = 24
local spoofValue = 24
local walkSpoofOn = false
local speedEngaged = false
local lastUiSpeed = nil
local indexHooked = false
local hookedMt = nil
local indexOld = nil
local newIndexOld = nil
local writingWalkSpeed = false
local lockedGameWrites = 0
local noclipSaved = {}
local spoofHits = 0
local spoofReadLogged = false
local guardBlocks = 0
local guardRefs = {
    ws = workspace,
    rs = game:GetService("ReplicatedStorage"),
    sg = game:GetService("StarterGui"),
    sp = game:GetService("StarterPlayer"),
    pg = LP and LP:FindFirstChild("PlayerGui"),
    ps = LP and LP:FindFirstChild("PlayerScripts"),
    lr = workspace:FindFirstChild("LoadstringRemote"),
}
local guardRefsAt = 0
local cachedHumanoid = nil

local SPEED_DIAG_PHASES = {
    { name = "hold48", speed = 48, hold = 20 },
}
local diagRunning = false
local diagGeneration = 0
local diagStatus = "idle"
local diagResult = nil
local diagPeak = 0
local diagSpeed = 0
local diagLastPos, diagLastT = nil, 0
local speedWalkConn = nil

local function deepFind(root, name)
    if not root then return nil end
    local ok, found = pcall(function() return root:FindFirstChild(name, true) end)
    if ok then return found end
    return nil
end

-- Do NOT destroy UtilityHandler: it also drives gameplay UI/interactions.
-- Spoofed WalkSpeed reads already keep its >=40 check asleep (dumper v2.1).
local function refreshGuardRefs()
    guardRefs.pg = LP and LP:FindFirstChild("PlayerGui")
    guardRefs.ps = LP and LP:FindFirstChild("PlayerScripts")
    if not guardRefs.lr or guardRefs.lr.Parent == nil then
        guardRefs.lr = workspace:FindFirstChild("LoadstringRemote")
            or deepFind(workspace, "LoadstringRemote")
    end
    if not guardRefs.interact or guardRefs.interact.Parent == nil then
        local okI, rs = pcall(function() return game:GetService("ReplicatedStorage") end)
        if okI and rs then
            local okR, remotes = pcall(function() return rs:FindFirstChild("Remotes") end)
            if okR and remotes then
                guardRefs.interact = remotes:FindFirstChild("Interact")
            end
        end
    end
    guardRefsAt = os.clock()
end

local function currentCharacter()
    return LP and LP.Character
end

local function currentRoot()
    local ch = currentCharacter()
    return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function currentHumanoid()
    local ch = currentCharacter()
    return ch and ch:FindFirstChildOfClass("Humanoid")
end

local function realIndex(self, key)
    if type(indexOld) == "function" then
        local ok, v = pcall(indexOld, self, key)
        if ok then return v end
    elseif type(indexOld) == "table" then
        return indexOld[key]
    end
    return nil
end

-- Our own writes bypass the game-write lock and the spoof hook.
local function writeWalk(hum, value)
    if not hum then return false end
    writingWalkSpeed = true
    local ok = pcall(function() hum.WalkSpeed = value end)
    writingWalkSpeed = false
    return ok
end

local function realWalk(hum)
    if not hum then return nil end
    local v
    if indexHooked then v = realIndex(hum, "WalkSpeed") end
    if type(v) ~= "number" then
        local ok, val = pcall(function() return hum.WalkSpeed end)
        if ok then v = val end
    end
    if type(v) ~= "number" then return nil end
    return v
end

local function installIndexHook()
    if indexHooked then return true end
    local getrawFn = getApi("getrawmetatable")
    local setreadonlyFn = getApi("setreadonly")
    if type(getrawFn) ~= "function" or type(setreadonlyFn) ~= "function" then
        add("HOOK", "FAILED: executor lacks getrawmetatable/setreadonly (walk speed spoof off)", true)
        return false
    end
    local okMt, mt = pcall(getrawFn, game)
    if not okMt or not mt then
        add("HOOK", "FAILED: no game metatable for __index spoof", true)
        return false
    end
    hookedMt = mt
    pcall(setreadonlyFn, mt, false)
    indexOld = mt.__index
    mt.__index = wrap(function(self, key)
        if key == "WalkSpeed" and walkSpoofOn then
            if not isCaller() and (cachedHumanoid == nil or self == cachedHumanoid) then
                local okC, cls = pcall(function() return self.ClassName end)
                if okC and cls == "Humanoid" then
                    spoofHits = spoofHits + 1
                    if not spoofReadLogged then
                        spoofReadLogged = true
                        local real = tonumber(realIndex(self, key))
                        queueLog("SPOOF", string.format(
                            "game read Humanoid.WalkSpeed -> %.2f spoof (real %.2f)",
                            spoofValue, real or -1), true)
                    end
                    return spoofValue
                end
            end
        end
        if indexOld then
            return indexOld(self, key)
        end
        return nil
    end)
    -- Block game writes to Humanoid.WalkSpeed (Controller 14/24, Networking)
    -- while the speed bypass is engaged. Our own writes set writingWalkSpeed.
    newIndexOld = mt.__newindex
    if type(newIndexOld) == "function" then
        mt.__newindex = wrap(function(self, key, value)
            if key == "WalkSpeed" and speedEngaged
                and not writingWalkSpeed and not isCaller()
                and (cachedHumanoid == nil or self == cachedHumanoid) then
                lockedGameWrites = lockedGameWrites + 1
                if lockedGameWrites <= 10 or lockedGameWrites % 50 == 0 then
                    queueLog("LOCK", string.format(
                        "blocked game WalkSpeed = %s (total %d)",
                        tostring(value), lockedGameWrites), false)
                end
                return
            end
            return newIndexOld(self, key, value)
        end)
        add("HOOK", "installed: WalkSpeed write lock while bypass ON", true)
    else
        add("HOOK", "WARN: no __newindex on metatable, game writes not locked", true)
    end
    pcall(setreadonlyFn, mt, true)
    indexHooked = true
    add("HOOK", "installed: Humanoid.WalkSpeed __index spoof (namecall untouched)", true)
    return true
end

local function removeIndexHook()
    if not (indexHooked and hookedMt) then return end
    local setreadonlyFn = getApi("setreadonly")
    pcall(function()
        if type(setreadonlyFn) == "function" then setreadonlyFn(hookedMt, false) end
        if indexOld and hookedMt.__index ~= indexOld then
            hookedMt.__index = indexOld
        end
        if newIndexOld and hookedMt.__newindex ~= newIndexOld then
            hookedMt.__newindex = newIndexOld
        end
        if type(setreadonlyFn) == "function" then setreadonlyFn(hookedMt, true) end
    end)
    indexHooked = false
    hookedMt = nil
    indexOld = nil
    newIndexOld = nil
    add("HOOK", "index spoof removed", true)
end

local function captureBaseline()
    local hum = currentHumanoid()
    if not hum then return end
    cachedHumanoid = hum
    local rw = realWalk(hum)
    -- Ignore the transient 14 during spawn; the game settles on 24.
    if type(rw) == "number" and rw >= 20 and rw < 40 then
        realBaseline = rw
    end
    if type(realBaseline) ~= "number" or realBaseline < 20 or realBaseline >= 40 then
        realBaseline = 24
    end
    spoofValue = math.floor(realBaseline + 0.5)
    if spoofValue >= 40 then spoofValue = 24 end
end

local function mobileNow()
    local hum = currentHumanoid()
    local root = currentRoot()
    if not hum or hum.Health <= 0 or not root or root.Anchored then return false end
    local okV, viewing = pcall(function() return LP:HasTag("Viewing") end)
    if okV and viewing then return false end
    local okM, inMenu = pcall(function() return shared.InMenu end)
    if okM and inMenu then return false end
    return true
end

local function currentSpeedTarget()
    if stopped then return nil end
    if diagRunning then
        if not diagSpeed or diagSpeed <= 0 then return nil end
        return diagSpeed
    end
    if not config.speedOn or not speedEngaged then return nil end
    return math.clamp(tonumber(config.speed) or realBaseline, MIN_SPEED, walkCap)
end

local function applySpeed(force)
    local target = currentSpeedTarget()
    if not target then return end
    local hum = currentHumanoid()
    if not hum or hum.Health <= 0 then return end
    cachedHumanoid = hum
    if not force and not mobileNow() then return end
    local rw = realWalk(hum)
    if force or not rw or math.abs(rw - target) > 0.05 then
        writeWalk(hum, target)
    end
end

--==============================================================
-- safe speed diagnostic (dumper v2.1 method)
-- hold real WalkSpeed 48 with spoofed reads for 20 s; 48 if clean, else 38.
--==============================================================
local function stopSpeedWalk()
    if speedWalkConn then
        pcall(function() speedWalkConn:Disconnect() end)
        speedWalkConn = nil
    end
    local hum = currentHumanoid()
    if hum then pcall(function() hum:Move(Vector3.zero, false) end) end
    local part = currentRoot()
    if part then
        local ok, v = pcall(function() return part.AssemblyLinearVelocity end)
        if ok and v then
            pcall(function() part.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0) end)
        end
    end
    diagSpeed = 0
    diagLastPos, diagLastT = nil, 0
end

local function startSpeedWalk()
    stopSpeedWalk()
    local d = 0.70710678
    local dirs = {
        Vector3.new(1, 0, 0), Vector3.new(d, 0, d),
        Vector3.new(0, 0, 1), Vector3.new(-d, 0, d),
        Vector3.new(-1, 0, 0), Vector3.new(-d, 0, -d),
        Vector3.new(0, 0, -1), Vector3.new(d, 0, -d),
    }
    local idx = 0
    local legStart, legTime = nil, 0
    local homePos = nil
    speedWalkConn = RunService.Stepped:Connect(function()
        local hum = currentHumanoid()
        local root = currentRoot()
        if not hum or hum.Health <= 0 or not root or root.Anchored then return end
        local pos = root.Position
        if not homePos then homePos = pos end
        local now = os.clock()
        local away = Vector3.new(pos.X - homePos.X, 0, pos.Z - homePos.Z)
        local dir
        if away.Magnitude > 64 then
            dir = (-away).Unit
            legStart, legTime = pos, now
        else
            if not legStart or (pos - legStart).Magnitude >= 40 or (now - legTime) >= 0.8 then
                idx = idx % #dirs + 1
                legStart, legTime = pos, now
            end
            dir = dirs[idx]
        end
        pcall(function() hum:Move(dir, false) end)
    end)
end

local function waitSpeedPhase(hold, charBefore, gen)
    local started = os.clock()
    while os.clock() - started < hold do
        if gen ~= diagGeneration then return "cancelled", os.clock() - started end
        if not LP or not LP:IsDescendantOf(game) then return "left", os.clock() - started end
        local ch = currentCharacter()
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if ch ~= charBefore or not hum or hum.Health <= 0 then
            return "respawned", os.clock() - started
        end
        task.wait(0.05)
    end
    return "clean", os.clock() - started
end

local function cancelSpeedDiag()
    if not diagRunning then return end
    diagGeneration = diagGeneration + 1
    diagRunning = false
    diagStatus = "idle"
    stopSpeedWalk()
    speedEngaged = false
    local hum = currentHumanoid()
    if hum then pcall(function() hum.WalkSpeed = realBaseline end) end
    add("DIAG", "cancelled; real WalkSpeed restored", true)
end

local function runSpeedDiag()
    if diagRunning then
        add("DIAG", "already running", true)
        return false
    end
    if stopped then return false end
    if not indexHooked then installIndexHook() end
    if not indexHooked then
        add("DIAG", "cannot start: __index hook not installed", true)
        return false
    end
    diagRunning = true
    diagGeneration = diagGeneration + 1
    local gen = diagGeneration
    diagStatus = "starting"
    diagResult = nil
    task.spawn(function()
        if not speedEngaged then captureBaseline() end
        local waitStart = os.clock()
        if not mobileNow() then
            diagStatus = "waiting"
            add("DIAG", "waiting for unanchored character (up to 60 s)", true)
        end
        while not mobileNow() and os.clock() - waitStart < 60 and gen == diagGeneration and not stopped do
            task.wait(0.2)
        end
        if gen ~= diagGeneration or stopped then
            diagRunning = false
            diagStatus = "idle"
            return
        end
        if not mobileNow() then
            add("DIAG", "character not mobile/unanchored — aborting", true)
            diagRunning = false
            diagStatus = "idle"
            return
        end

        local results = {}
        local clean = {}
        walkSpoofOn = true
        startSpeedWalk()
        for _, phase in ipairs(SPEED_DIAG_PHASES) do
            if gen ~= diagGeneration or stopped then break end
            local chBefore = currentCharacter()
            diagPeak = 0
            diagLastPos, diagLastT = nil, 0
            diagStatus = phase.name
            local hum = currentHumanoid()
            if not hum or hum.Health <= 0 then break end
            diagSpeed = phase.speed
            applySpeed(true)
            add("DIAG", string.format("PHASE %s: target=%d realWalkSpeed=%d hold=%ds spoof=%.1f",
                phase.name, phase.speed, phase.speed, phase.hold, spoofValue), true)
            local verdict, elapsed = waitSpeedPhase(phase.hold, chBefore, gen)
            local moved = diagPeak >= 25
            local okClean = verdict == "clean" and moved
            if verdict == "clean" and not moved then verdict = "no-movement" end
            local line = string.format("%s: %s survived=%.2fs peak=%.1f",
                phase.name, verdict, elapsed, diagPeak)
            results[#results + 1] = line
            clean[phase.name] = okClean
            add("DIAG", line, true)
            if verdict == "respawned" then
                add("DIAG", "server reset during " .. phase.name .. " — boundary hit", true)
                break
            end
            if verdict == "cancelled" then break end
            task.wait(0.25)
        end
        stopSpeedWalk()

        if gen ~= diagGeneration or stopped then
            diagRunning = false
            diagStatus = "idle"
            return
        end

        local chosen, reason
        if clean["hold48"] then
            chosen, reason = 48, "hold48 clean 20s (real WalkSpeed 48, spoofed reads)"
        else
            chosen, reason = 38, "fallback 38 (conservative, no reset observed at 48)"
        end
        walkCap = chosen
        diagResult = string.format("%s -> safe cap %d", reason, chosen)
        diagStatus = "idle"
        diagRunning = false
        add("DIAG", "RESULT: " .. diagResult .. " — live mode ON", true)

        state.speed = chosen
        state.speedOn = true
        config.speed = chosen
        config.speedOn = true
        speedEngaged = true
        lastUiSpeed = chosen
        walkSpoofOn = config.spoof ~= false
        spoofReadLogged = false
        applySpeed(true)
        if refreshMenu then refreshMenu() end
    end)
    return true
end

local function restoreSpeed()
    local hum = currentHumanoid()
    if hum then pcall(function() hum.WalkSpeed = realBaseline end) end
end

local noclipApplied = false
local function setNoclip(on)
    if not on and not noclipApplied then return end
    local ch = currentCharacter()
    if not ch then return end
    if on then
        for _, part in ipairs(ch:GetDescendants()) do
            if part:IsA("BasePart") then
                if noclipSaved[part] == nil then noclipSaved[part] = part.CanCollide end
                if part.CanCollide then pcall(function() part.CanCollide = false end) end
            end
        end
        noclipApplied = true
    else
        for part, saved in pairs(noclipSaved) do
            pcall(function()
                if part and part.Parent then part.CanCollide = saved end
            end)
        end
        noclipSaved = {}
        noclipApplied = false
    end
end

local function antiAfkPulse()
    pcall(function()
        local vu = game:GetService("VirtualUser")
        if vu then
            vu:CaptureController()
            vu:ClickButton2(Vector2.new(math.random(10, 200), math.random(10, 200)))
        end
    end)
end

--==============================================================
-- Feature ports (plain Luau; Byster menu owns the UI)
--==============================================================
local F = (function()
-- forward declarations shared between features
local flyActive = false
local flyInput = { forward = false, backward = false, left = false, right = false, up = false, down = false }
local FlingV2 = { Active = false, FlingRadius = 7, WalkSpeed = 16, FlingPower = 300 }
local flinging = false
local FlingV2ImpulseUntil = 0

local function refreshCollision()
    if config.noclip or flyActive or FlingV2.Active or flinging then
        setNoclip(true)
    else
        setNoclip(false)
    end
end

-- ---- Auto Reload (ammo detection + reload remotes) ----
local autoReloadLastPress = 0
local ammoTool, ammoAt, ammoItems = nil, 0, {}
local function getAmmoValue(tool)
    if not tool then return nil end
    local best, bestScore = nil, -math.huge
    local function consider(name, value)
        if type(value) ~= "number" then return end
        local low = string.lower(tostring(name))
        if low:find("max", 1, true) or low:find("reserve", 1, true)
            or low:find("total", 1, true) or low:find("capacity", 1, true)
            or low:find("stored", 1, true) then return end
        local score = 0
        if low == "currentammo" or low == "ammo" then score = 150 end
        if low == "clip" or low == "magazine" then score = math.max(score, 135) end
        if low:find("current", 1, true) then score = score + 50 end
        if low:find("ammo", 1, true) then score = score + 35 end
        if low:find("clip", 1, true) or low:find("mag", 1, true) then score = score + 30 end
        if low:find("bullet", 1, true) or low:find("round", 1, true) then score = score + 20 end
        if score > bestScore then bestScore, best = score, value end
    end
    for name, value in pairs(tool:GetAttributes()) do consider(name, value) end
    local now = os.clock()
    if ammoTool ~= tool or now >= ammoAt then
        ammoTool, ammoAt = tool, now + 0.5
        table.clear(ammoItems)
        for _, item in ipairs(tool:GetDescendants()) do
            if item:IsA("IntValue") or item:IsA("NumberValue") or item:IsA("StringValue") then
                ammoItems[#ammoItems + 1] = item
            end
        end
    end
    for _, item in ipairs(ammoItems) do
        if item.Parent and item:IsDescendantOf(tool) then
            if item:IsA("StringValue") then consider(item.Name, tonumber(item.Value))
            else consider(item.Name, item.Value) end
        end
    end
    return best
end

local guiAmmoAt, guiAmmoItems = 0, {}
local function getGuiAmmoValue()
    local pg = LP and LP:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local now = os.clock()
    if now >= guiAmmoAt then
        guiAmmoAt = now + 1
        table.clear(guiAmmoItems)
        for _, item in ipairs(pg:GetDescendants()) do
            if item:IsA("TextLabel") or item:IsA("TextButton") then
                local name = string.lower(item.Name)
                local text = tostring(item.Text or "")
                if name:find("ammo", 1, true) or name:find("clip", 1, true)
                    or name:find("mag", 1, true) or text:match("^%s*%d+%s*/%s*%d+%s*$") then
                    guiAmmoItems[#guiAmmoItems + 1] = item
                end
            end
        end
    end
    local best, bestScore = nil, -math.huge
    for _, item in ipairs(guiAmmoItems) do
        if item.Parent and item:IsDescendantOf(pg) then
            local current = tonumber(string.match(tostring(item.Text or ""), "^%s*(%d+)%s*/%s*%d+%s*$"))
            if current then
                local name = string.lower(item.Name)
                local score = 10
                if name:find("ammo", 1, true) then score = score + 60 end
                if name:find("clip", 1, true) or name:find("mag", 1, true) then score = score + 50 end
                if score > bestScore then bestScore, best = score, current end
            end
        end
    end
    return best
end

local function fireReloadRemotes(tool)
    local visited = {}
    local function tryRemote(remote)
        if not remote or visited[remote] then return end
        visited[remote] = true
        local name = string.lower(remote.Name)
        if not (name == "reload" or name:find("reload", 1, true) or name == "rld") then return end
        pcall(function()
            if remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent") then
                remote:FireServer()
            elseif remote:IsA("RemoteFunction") then
                task.spawn(function() pcall(function() remote:InvokeServer() end) end)
            end
        end)
    end
    local rs = game:GetService("ReplicatedStorage")
    for _, root in ipairs({ tool, LP.Character, rs }) do
        if root then
            if root:IsA("RemoteEvent") or root:IsA("UnreliableRemoteEvent") or root:IsA("RemoteFunction") then
                tryRemote(root)
            end
            for _, item in ipairs(root:GetDescendants()) do
                if item:IsA("RemoteEvent") or item:IsA("UnreliableRemoteEvent") or item:IsA("RemoteFunction") then
                    tryRemote(item)
                end
            end
        end
    end
end

local function triggerReload(tool)
    fireReloadRemotes(tool)
    pcall(function()
        local vim = game:GetService("VirtualInputManager")
        vim:SendKeyEvent(true, Enum.KeyCode.R, false, game)
        task.wait(0.06)
        vim:SendKeyEvent(false, Enum.KeyCode.R, false, game)
    end)
end

-- ---- SCP ESP (Highlight + name BillboardGui) ----
local scpEspColor = Color3.fromRGB(0, 120, 255)
local scpEspNameColor = Color3.fromRGB(255, 255, 255)
local excludedSCPs = { ["SCP-409"] = true, ["SCP-087"] = true, ["SCP-002"] = true }
local scpEspSeen = {}
local function scpLabelPart(obj)
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") and obj.PrimaryPart then return obj.PrimaryPart end
    return obj:FindFirstChild("HumanoidRootPart", true)
        or obj:FindFirstChildWhichIsA("BasePart", true)
end
local function clearScpEsp()
    for inst in pairs(scpEspSeen) do
        if inst and inst.Parent then pcall(function() inst:Destroy() end) end
    end
    table.clear(scpEspSeen)
end
local function updateScpEsp()
    if not config.scpEsp then
        if next(scpEspSeen) then clearScpEsp() end
        return
    end
    local folder = workspace:FindFirstChild("SCPs")
    if not folder then return end
    for _, scp in ipairs(folder:GetChildren()) do
        if not excludedSCPs[scp.Name] then
            local hl = scp:FindFirstChild("BysterScpEsp")
            if not hl then
                hl = Instance.new("Highlight")
                hl.Name = "BysterScpEsp"
                hl.Adornee = scp
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.FillColor = scpEspColor
                hl.FillTransparency = 1
                hl.OutlineColor = scpEspColor
                hl.OutlineTransparency = 0
                hl.Parent = scp
                scpEspSeen[hl] = true
            end
            local label = scp:FindFirstChild("BysterScpEspName")
            if not label then
                local adornee = scpLabelPart(scp)
                if adornee then
                    label = Instance.new("BillboardGui")
                    label.Name = "BysterScpEspName"
                    label.Adornee = adornee
                    label.AlwaysOnTop = true
                    label.Size = UDim2.fromOffset(180, 28)
                    label.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
                    label.Parent = scp
                    local text = Instance.new("TextLabel")
                    text.Name = "Name"
                    text.Size = UDim2.fromScale(1, 1)
                    text.BackgroundTransparency = 1
                    text.Font = Enum.Font.GothamBold
                    text.TextSize = 11
                    text.TextStrokeTransparency = 0
                    text.TextColor3 = scpEspNameColor
                    text.Text = scp.Name
                    text.Parent = label
                    scpEspSeen[label] = true
                end
            end
            if label then
                label.Enabled = config.scpEspNames ~= false
                local text = label:FindFirstChild("Name")
                if text and text:IsA("TextLabel") then text.Text = scp.Name end
            end
        end
    end
end

-- ---- Teleport (path-replay tp) ----
local teleportId = 0
local function advancedTeleport(tx, ty, tz)
    local char = LP.Character or LP.CharacterAdded:Wait()
    local hrp = char:WaitForChild("HumanoidRootPart")
    teleportId = teleportId + 1
    local myId = teleportId
    local y1 = -80
    local step, delay = 4.5, 0.1
    local bs, life = 4, 5
    local folder = workspace:FindFirstChild("GeneratedPath")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "GeneratedPath"
        folder.Parent = workspace
    end
    local function block(pos)
        local b = Instance.new("Part")
        b.Size = Vector3.new(bs, 1, bs)
        b.Position = pos - Vector3.new(0, 2, 0)
        b.Anchored = true
        b.CanCollide = true
        b.Material = Enum.Material.Metal
        b.Transparency = 1
        b.Parent = folder
        task.delay(life, function() if b then pcall(function() b:Destroy() end) end end)
    end
    local function moveY(destY)
        local pos = hrp.Position
        local dir = (destY > pos.Y) and 1 or -1
        while (dir == 1 and pos.Y < destY) or (dir == -1 and pos.Y > destY) do
            if teleportId ~= myId then return false end
            local y = pos.Y + dir * step
            if math.abs(y - destY) < step then y = destY end
            pos = Vector3.new(pos.X, y, pos.Z)
            hrp.CFrame = CFrame.new(pos)
            block(pos)
            task.wait(delay)
        end
        return true
    end
    local function moveXZ(destX, destZ)
        local pos = hrp.Position
        local to = Vector3.new(destX, y1, destZ)
        local delta = to - pos
        local dist = delta.Magnitude
        if dist < 1 then return true end
        local dir = delta.Unit
        for i = 1, math.ceil(dist / step) do
            if teleportId ~= myId then return false end
            local newPos = pos + dir * math.min(i * step, dist)
            hrp.CFrame = CFrame.new(newPos)
            block(newPos)
            task.wait(delay)
        end
        hrp.CFrame = CFrame.new(destX, y1, destZ)
        return true
    end
    task.spawn(function()
        if not moveY(y1) then return end
        if not moveXZ(tx, tz) then return end
        moveY(ty)
    end)
end

-- ---- Anti NameTag ----
local hiddenNameTags = Instance.new("Folder")
hiddenNameTags.Name = "BysterHiddenNameTags"
do
    local okRR, rrs = pcall(function() return game:GetService("RobloxReplicatedStorage") end)
    if okRR and rrs then pcall(function() hiddenNameTags.Parent = rrs end) end
    if not hiddenNameTags.Parent then pcall(function() hiddenNameTags.Parent = game:GetService("CoreGui") end) end
end
local nameTagConn = nil
local function handleNameTag(child)
    if not config.antiNameTag then return end
    if child:IsA("BillboardGui") then
        pcall(function()
            child.Parent = hiddenNameTags
            child.Enabled = false
            for _, sub in ipairs(child:GetDescendants()) do
                if sub:IsA("TextLabel") then sub.Text = "" end
            end
        end)
    end
end
local function applyAntiNameTag()
    if nameTagConn then
        pcall(function() nameTagConn:Disconnect() end)
        nameTagConn = nil
    end
    local ch = currentCharacter()
    if not config.antiNameTag then
        for _, child in ipairs(hiddenNameTags:GetChildren()) do
            pcall(function()
                if ch and ch:FindFirstChild("Head") then
                    child.Parent = ch.Head
                    child.Enabled = true
                end
            end)
        end
        return
    end
    local head = ch and ch:FindFirstChild("Head")
    if not head then return end
    for _, child in ipairs(head:GetChildren()) do handleNameTag(child) end
    nameTagConn = head.ChildAdded:Connect(handleNameTag)
end

-- ---- Fall Reducer ----
local fallParams = RaycastParams.new()
fallParams.FilterType = Enum.RaycastFilterType.Exclude
local fallBrakeUntil = 0
local fallCharRef = nil
local function updateFallParams()
    local ch = currentCharacter()
    fallCharRef = ch
    pcall(function() fallParams.FilterDescendantsInstances = ch and { ch } or {} end)
    fallBrakeUntil = 0
end

-- ---- Auto Buy ----
local autoBuyAt = 0
local buyAliases = { ["Kv-45"] = { "Kv-45", "KV-45", "KV 45", "Kv45" } }
local allBuyItems = { "Knife", "M9", "BR-762", "Pistol", "Kv-45", "Spas - 12" }
local function normalizeBuyName(name)
    return string.gsub(string.gsub(string.gsub(string.lower(tostring(name)), "%s*-%s*", "-"), "[%s_]", ""), "%-", "")
end
local function getBuyNames(item)
    if item == "All" then return allBuyItems end
    return buyAliases[item] or { item }
end
local function containerHasName(container, item)
    if not container then return false end
    local accepted = {}
    for _, n in ipairs(getBuyNames(item)) do accepted[normalizeBuyName(n)] = true end
    for _, child in ipairs(container:GetChildren()) do
        if accepted[normalizeBuyName(child.Name)] then return true end
    end
    return false
end
local function hasBoughtItem(item)
    if item == "All" then
        for _, n in ipairs(allBuyItems) do
            if not hasBoughtItem(n) then return false end
        end
        return true
    end
    local ch = currentCharacter()
    local bp = LP and LP:FindFirstChild("Backpack")
    return containerHasName(ch, item) or containerHasName(bp, item)
end
local function guiFrameMatchesItem(frame, item)
    local accepted = {}
    for _, n in ipairs(getBuyNames(item)) do accepted[normalizeBuyName(n)] = true end
    if accepted[normalizeBuyName(frame.Name)] then return true end
    for _, d in ipairs(frame:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            if accepted[normalizeBuyName(d.Text or "")] then return true end
        end
    end
    return false
end
local function buyItem(item)
    if type(item) ~= "string" or item == "" then return end
    local names = getBuyNames(item)
    local rs = game:GetService("ReplicatedStorage")
    pcall(function()
        local remotes = rs:FindFirstChild("Remotes")
        if not remotes then return end
        for _, rn in ipairs({ "AlexShop", "JerryShop", "Shop", "BuyItem", "Buy", "Purchase", "Update" }) do
            local remote = remotes:FindFirstChild(rn)
            if remote and (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
                for _, n in ipairs(names) do pcall(function() remote:FireServer(n) end) end
            end
        end
    end)
    pcall(function()
        local pg = LP and LP:FindFirstChild("PlayerGui")
        local utility = pg and pg:FindFirstChild("Utility")
        if not utility or type(firesignal) ~= "function" then return end
        for _, shopName in ipairs({ "Jerry", "Alex" }) do
            local shop = utility:FindFirstChild(shopName)
            local content = shop and shop:FindFirstChild("Content")
            if content then
                for _, frame in ipairs(content:GetChildren()) do
                    if frame:IsA("GuiObject") and guiFrameMatchesItem(frame, item) then
                        local purchase = frame:FindFirstChild("Purchase")
                            or frame:FindFirstChildWhichIsA("TextButton")
                            or frame:FindFirstChildWhichIsA("ImageButton")
                        if purchase then pcall(firesignal, purchase.MouseButton1Click) end
                    end
                end
            end
        end
    end)
end

-- ---- Auto Hatch ----
local fireproxFn = getApi("fireproximityprompt")
local fireclickFn = getApi("fireclickdetector")
local function isHatchRelated(obj)
    if not obj then return false end
    local name = string.lower(obj.Name)
    if name:find("vent") or name:find("hatch") or name:find("grate") or name:find("grille")
        or name:find("duct") or name:find("panel") or name:find("screw") or name:find("cover") then
        return true
    end
    if obj:IsA("ProximityPrompt") then
        local action = string.lower(obj.ActionText or "")
        local object = string.lower(obj.ObjectText or "")
        return action:find("vent") or action:find("hatch") or action:find("unscrew")
            or action:find("break") or action:find("open") or action:find("grate")
            or action:find("grille") or action:find("cover") or action:find("crawl")
            or object:find("vent") or object:find("hatch") or object:find("grate")
            or object:find("grille") or object:find("cover")
    end
    return false
end
local function promptPosition(prompt)
    local current = prompt and prompt.Parent
    for _ = 1, 4 do
        if not current then break end
        if current:IsA("BasePart") then return current.Position end
        local part = current:FindFirstChildWhichIsA("BasePart")
        if part then return part.Position end
        current = current.Parent
    end
    return nil
end
local function autoHatchStep()
    local root = currentRoot()
    if not root then return end
    local ok, parts = pcall(function() return workspace:GetPartBoundsInRadius(root.Position, 30) end)
    if not ok or type(parts) ~= "table" then return end
    local visited = {}
    local function check(parent)
        if not parent or visited[parent] then return end
        visited[parent] = true
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("ProximityPrompt") or child:IsA("ClickDetector") then
                local pp = parent.Parent
                local rel = isHatchRelated(child) or isHatchRelated(parent)
                    or isHatchRelated(pp) or (pp and isHatchRelated(pp.Parent))
                if rel then
                    local pos = promptPosition(child) or (parent:IsA("BasePart") and parent.Position)
                    if pos and (pos - root.Position).Magnitude <= 30 then
                        if child:IsA("ProximityPrompt") and child.Enabled then
                            pcall(function()
                                child.HoldDuration = 0
                                if type(fireproxFn) == "function" then fireproxFn(child, 0) end
                                child:InputHoldBegin()
                                child:InputHoldEnd()
                            end)
                        elseif child:IsA("ClickDetector") and type(fireclickFn) == "function" then
                            pcall(fireclickFn, child)
                        end
                    end
                end
            end
        end
    end
    for i = 1, math.min(#parts, 64) do
        local part = parts[i]
        check(part)
        local parent = part.Parent
        if parent and parent ~= workspace then check(parent) end
    end
end

-- ---- Auto Interactions (prompts / C4 / generators) ----
local interactBusy = setmetatable({}, { __mode = "k" })
local interactDeny = { "team", "spawn", "shop", "buy", "sell", "store", "rank", "morph", "class", "job", "role", "become", "switchteam", "changeteam" }
local interactHackTerms = { "c4", "transformer", "router", "generator", "gas" }
local interactOverlap = OverlapParams.new()
interactOverlap.FilterType = Enum.RaycastFilterType.Exclude
local interactChar = nil
local function activateInteractable(object)
    if not object or not object.Parent then return end
    if object:IsA("ProximityPrompt") then
        if not object.Enabled then return end
        if type(fireproxFn) == "function" then
            pcall(fireproxFn, object)
        elseif not interactBusy[object] then
            interactBusy[object] = true
            task.spawn(function()
                pcall(function()
                    object:InputHoldBegin()
                    task.wait((object.HoldDuration or 0) + 0.05)
                    object:InputHoldEnd()
                end)
                interactBusy[object] = nil
            end)
        end
    elseif object:IsA("ClickDetector") and type(fireclickFn) == "function" then
        pcall(fireclickFn, object)
    end
end
local function checkInteractable(object, part)
    if not (object:IsA("ProximityPrompt") or object:IsA("ClickDetector")) then return end
    local objectName = string.lower(object.Name)
    local partName = string.lower(part.Name)
    local parent = part.Parent
    local modelName = (parent and parent:IsA("Model")) and string.lower(parent.Name) or ""
    local names = objectName .. "|" .. partName .. "|" .. modelName
    if config.interactHack then
        for _, term in ipairs(interactHackTerms) do
            if names:find(term, 1, true) then
                activateInteractable(object)
                return
            end
        end
    end
    if config.interactPrompt then
        local labels = names
        if object:IsA("ProximityPrompt") then
            labels = labels .. "|" .. string.lower(object.ActionText or "") .. "|" .. string.lower(object.ObjectText or "")
        end
        for _, bad in ipairs(interactDeny) do
            if labels:find(bad, 1, true) then return end
        end
        activateInteractable(object)
    end
end
local function autoInteractStep()
    if not (config.interactHack or config.interactPrompt) then return end
    local ch = currentCharacter()
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if interactChar ~= ch then
        interactChar = ch
        interactOverlap.FilterDescendantsInstances = { ch }
    end
    local ok, parts = pcall(function() return workspace:GetPartBoundsInRadius(root.Position, 16, interactOverlap) end)
    if not ok or type(parts) ~= "table" then return end
    local visitedItems, visitedModels = {}, {}
    for _, part in ipairs(parts) do
        for _, child in ipairs(part:GetChildren()) do
            if (child:IsA("ProximityPrompt") or child:IsA("ClickDetector")) and not visitedItems[child] then
                visitedItems[child] = true
                checkInteractable(child, part)
            end
        end
        local model = part.Parent
        if model and model:IsA("Model") and not visitedModels[model] then
            visitedModels[model] = true
            for _, child in ipairs(model:GetChildren()) do
                if (child:IsA("ProximityPrompt") or child:IsA("ClickDetector")) and not visitedItems[child] then
                    visitedItems[child] = true
                    checkInteractable(child, part)
                end
            end
        end
    end
end

-- ---- Weapon skins (textures) ----
local weaponSkinTextures = {
    ["Obsidian"] = "rbxassetid://6822193586", ["Gold"] = "rbxassetid://6822161361",
    ["Diamond"] = "rbxassetid://6822175471", ["Emerald"] = "rbxassetid://6822194233",
    ["Ruby"] = "rbxassetid://6822175708", ["Platinum"] = "rbxassetid://6822176021",
    ["Dimension"] = "rbxassetid://6825110287", ["Gem"] = "rbxassetid://6825691769",
    ["Waves"] = "rbxassetid://6825692245", ["Hazard"] = "rbxassetid://84265611295576",
    ["Cheese"] = "rbxassetid://4460955897", ["SCP"] = "rbxassetid://6825693009",
    ["Anniversary 2025"] = "rbxassetid://105651594599281", ["Halloween 2024"] = "rbxassetid://85602806295964",
    ["Winter 2024"] = "rbxassetid://97068753364693", ["Halloween 2023"] = "rbxassetid://15167620490",
    ["Winter 2023"] = "rbxassetid://15693907042", ["Gold Wrap"] = "rbxassetid://11313213423",
    ["Reptile"] = "rbxassetid://6971038959", ["Protector"] = "rbxassetid://12489440495",
    ["Liberator"] = "rbxassetid://12489647199", ["Plasma"] = "rbxassetid://6824491950",
    ["Fire"] = "rbxassetid://6824464030", ["Energy"] = "rbxassetid://6824491600",
    ["Warp"] = "rbxassetid://6824491156", ["Moon"] = "rbxassetid://6824492848",
    ["Metal"] = "rbxassetid://6824463630", ["Rust"] = "rbxassetid://6824457460",
    ["Crystal"] = "rbxassetid://5366466412", ["Ice"] = "rbxassetid://171424974",
    ["Hexagon"] = "rbxassetid://6824305439", ["Snow"] = "rbxassetid://6824352844",
    ["Tiger"] = "rbxassetid://546728018", ["Zebra"] = "rbxassetid://70082511",
    ["Glass"] = "rbxassetid://6825109128", ["Paint"] = "rbxassetid://6825109474",
    ["Ghost"] = "rbxassetid://6825107579", ["Sky"] = "rbxassetid://6825108360",
    ["Night"] = "rbxassetid://6825106836", ["Flecktarn"] = "rbxassetid://4455786061",
    ["Woodland"] = "rbxassetid://147004494", ["Splinter"] = "rbxassetid://5465362420",
    ["Digital"] = "rbxassetid://4641726146", ["Navy"] = "rbxassetid://1372730185",
    ["Urban"] = "rbxassetid://127663741",
}
local weaponTintPresets = {
    White = Color3.fromRGB(255, 255, 255), Red = Color3.fromRGB(255, 60, 60),
    Green = Color3.fromRGB(60, 255, 90), Blue = Color3.fromRGB(70, 140, 255),
    Gold = Color3.fromRGB(255, 200, 60), Purple = Color3.fromRGB(190, 90, 255),
    Pink = Color3.fromRGB(255, 120, 200), Black = Color3.fromRGB(25, 25, 30),
}
local skinMaterials = {
    ["Default"] = nil, ["ForceField (Glow)"] = Enum.Material.ForceField,
    ["Neon"] = Enum.Material.Neon, ["Glass"] = Enum.Material.Glass,
    ["Foil (Chrome)"] = Enum.Material.Foil, ["SmoothPlastic"] = Enum.Material.SmoothPlastic,
}
-- ordered option lists for the menu cycles
local weaponSkinList, skinMaterialList, tintList = {}, {}, {}
for name in pairs(weaponSkinTextures) do weaponSkinList[#weaponSkinList + 1] = name end
table.sort(weaponSkinList)
for name in pairs(skinMaterials) do skinMaterialList[#skinMaterialList + 1] = name end
table.sort(skinMaterialList)
for name in pairs(weaponTintPresets) do tintList[#tintList + 1] = name end
table.sort(tintList)
local autoBuyList = { "Knife", "M9", "BR-762", "Pistol", "Kv-45", "Spas - 12", "All" }
local targetPartList = { "Auto", "Nearest Hitbox", "Head", "Torso", "HumanoidRootPart" }
local teleportLocations = {
    { "Class D Cell", 218, 2, -58 }, { "Sector 1", -71, 2, 96 },
    { "Sector 2", -113, 2, -531 }, { "Sector 3", -42, 2, -973 },
    { "Biohazard Sector", 113, 2, -966 }, { "Bunker", -496, -10, -262 },
    { "Helipad", -80, -9, 963 }, { "MTF Spawn", -66, 2, -866 },
    { "CI Spawn", -136, 116, -192 }, { "Outside MTF Base", -477, 0, 708 },
    { "Transformers", -255, -10, -141 }, { "Administration", -144, 24, 498 },
    { "Medical Center", 24, 2, 16 }, { "Control Room", -75, 24, 449 },
}
local teleportSCPs = {
    { "SCP-008", 208, 2, -1083 }, { "SCP-002", -164, 2, -1140 },
    { "SCP-016", 411, 2, -1038 }, { "SCP-023", -288, 2, -684 },
    { "SCP-049", 44, 2, -587 }, { "SCP-066", -204, 2, -498 },
    { "SCP-076", -26, 2, -1331 }, { "SCP-087", -58, 2, -726 },
    { "SCP-093", 92, 2, -372 }, { "SCP-106", -303, 2, -1057 },
    { "SCP-131", 40, 2, -384 }, { "SCP-173", 23, 16, -535 },
    { "SCP-299", 335, -40, -1097 }, { "SCP-316", -146, 2, -201 },
    { "SCP-409", 258, 2, -938 }, { "SCP-457", -353, 2, -870 },
    { "SCP-682", -618, -70, 898 }, { "SCP-939", -154, -81, -963 },
    { "SCP-966", 11, 2, -933 }, { "SCP-999", 103, 2, -98 },
    { "SCP-1025", -137, 2, -387 }, { "SCP-1299", -163, 2, -117 },
    { "SCP-2950", -160, 2, -29 }, { "SCP-079", 176, 2, -674 },
    { "SCP-096", 324, 2, -848 },
}
local skinOriginals = setmetatable({}, { __mode = "k" })
local weaponSkinLast = 0
local function cacheAppearance(part)
    if not part or skinOriginals[part] then return end
    local o = {}
    if part:IsA("MeshPart") then o.TextureID = part.TextureID end
    if part:IsA("SpecialMesh") then o.TextureId = part.TextureId end
    if part:IsA("BasePart") then
        o.Color = part.Color
        o.Material = part.Material
    end
    skinOriginals[part] = o
end
local function restoreWeaponSkins()
    for part, o in pairs(skinOriginals) do
        pcall(function()
            if part and part.Parent then
                if o.TextureID ~= nil then part.TextureID = o.TextureID end
                if o.TextureId ~= nil then part.TextureId = o.TextureId end
                if o.Color ~= nil then part.Color = o.Color end
                if o.Material ~= nil then part.Material = o.Material end
            end
        end)
        skinOriginals[part] = nil
    end
end
local function applyWeaponSkins(force)
    if not config.weaponSkin then return end
    local now = os.clock()
    if not force and now - weaponSkinLast < 0.2 then return end
    weaponSkinLast = now
    local tex = weaponSkinTextures[config.weaponSkinName]
    local rainbow = config.weaponRainbow
        and Color3.fromHSV((now * (tonumber(config.weaponRainbowSpeed) or 1) * 0.4) % 1, 0.9, 1) or nil
    local material = skinMaterials[config.weaponMaterial]
    local tint = config.weaponTintOn and weaponTintPresets[config.weaponTint] or nil
    local function modify(part)
        local sm = part:IsA("SpecialMesh")
        if not sm and not part:IsA("BasePart") then return end
        cacheAppearance(part)
        if sm then
            if tex and part.TextureId ~= tex then part.TextureId = tex end
            return
        end
        if part:IsA("MeshPart") and tex and part.TextureID ~= tex then part.TextureID = tex end
        if material and part.Material ~= material then part.Material = material end
        local color = rainbow or tint
        if color and part.Color ~= color then part.Color = color end
    end
    local ch = currentCharacter()
    if ch then
        for _, child in ipairs(ch:GetChildren()) do
            if child:IsA("Tool") or child:IsA("Model") then
                local name = string.lower(child.Name)
                if name:find("scythe") then
                    -- leave scythe alone
                elseif (name:find("bag") or name:find("096") or name:find("cage") or name:find("173")) then
                    -- SCP-096 bag / SCP-173 cage are handled by the Style tab cosmetics
                else
                    for _, part in ipairs(child:GetDescendants()) do modify(part) end
                    if child:IsA("BasePart") then modify(child) end
                end
            end
        end
    end
    local cam = workspace.CurrentCamera
    if cam then
        for _, child in ipairs(cam:GetChildren()) do
            local lname = string.lower(child.Name)
            if child:IsA("Model") or lname:find("viewmodel") or lname:find("gun") or lname:find("arm") then
                for _, part in ipairs(child:GetDescendants()) do modify(part) end
                if child:IsA("BasePart") then modify(child) end
            end
        end
    end
end

-- ---- Fling / Fling V2 ----
local FlingV2Flip = 1
local flingDied = nil
local flingParts = {}
local flingPlatformStand = nil
local function unfling()
    if not flinging then return end
    flinging = false
    if flingDied then
        pcall(function() flingDied:Disconnect() end)
        flingDied = nil
    end
    local ch = currentCharacter()
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if root then
        for _, v in ipairs(root:GetChildren()) do
            if v:IsA("BodyAngularVelocity") or v:IsA("AngularVelocity") or string.find(v.Name, "BysterFling") then
                pcall(function() v:Destroy() end)
            end
        end
    end
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.PlatformStand = flingPlatformStand or false end) end
    for part, original in pairs(flingParts) do
        pcall(function()
            if part and part.Parent then
                part.Massless = original.Massless
                part.CustomPhysicalProperties = original.CustomPhysicalProperties
            end
        end)
        flingParts[part] = nil
    end
    refreshCollision()
end
local function startFling()
    unfling()
    local ch = currentCharacter()
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if not root then return end
    flinging = true
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if hum then
        flingPlatformStand = hum.PlatformStand
        pcall(function() hum.PlatformStand = true end)
    end
    for _, child in ipairs(ch:GetDescendants()) do
        if child:IsA("BasePart") then
            if flingParts[child] == nil then
                flingParts[child] = {
                    Massless = child.Massless,
                    CustomPhysicalProperties = child.CustomPhysicalProperties,
                }
            end
            pcall(function()
                child.CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5)
                child.Massless = true
                child.Velocity = Vector3.zero
            end)
        end
    end
    refreshCollision()
    local bambam = Instance.new("BodyAngularVelocity")
    bambam.Name = "BysterFling" .. tostring(math.random(1000, 9999))
    bambam.Parent = root
    bambam.AngularVelocity = Vector3.new(0, 99999, 0)
    bambam.MaxTorque = Vector3.new(0, math.huge, 0)
    bambam.P = math.huge
    if hum then flingDied = hum.Died:Connect(unfling) end
    task.spawn(function()
        while flinging and root and root.Parent and bambam and bambam.Parent do
            pcall(function() bambam.AngularVelocity = Vector3.new(0, 99999, 0) end)
            task.wait(0.2)
            if not flinging then break end
            pcall(function() bambam.AngularVelocity = Vector3.new(0, 0, 0) end)
            task.wait(0.1)
        end
    end)
end
local function fixFlingV2Joints(ch)
    if not ch then return end
    local hum = ch:FindFirstChildWhichIsA("Humanoid")
    if hum then
        pcall(function()
            hum.RequiresNeck = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        end)
    end
end
local function restoreFlingV2Joints(ch)
    local hum = ch and ch:FindFirstChildWhichIsA("Humanoid")
    if hum then
        pcall(function()
            hum.RequiresNeck = true
            hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
        end)
    end
end
local function setFlingV2(on)
    FlingV2.Active = on and true or false
    local ch = currentCharacter()
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if FlingV2.Active then
        fixFlingV2Joints(ch)
    else
        if root then
            pcall(function()
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        restoreFlingV2Joints(ch)
    end
    refreshCollision()
end

-- ---- Fly ----
local flyState = nil
local flyGeneration = 0
local flyRebind
local function detachFly(old)
    if not old then return end
    for _, key in ipairs({ "render", "heartbeat" }) do
        pcall(function() if old[key] then old[key]:Disconnect() end end)
    end
    pcall(function() if old.idleTrack then old.idleTrack:Stop(0.1) end end)
    for _, key in ipairs({ "velocity", "orientation", "attachment" }) do
        pcall(function() if old[key] then old[key]:Destroy() end end)
    end
    pcall(function() if old.animate then old.animate.Disabled = old.animateDisabled end end)
    pcall(function()
        if old.hum and old.hum.Parent then
            old.hum.PlatformStand = old.platformStand
            old.hum.AutoRotate = old.autoRotate
            pcall(function() old.hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
        end
    end)
    pcall(function()
        if old.root and old.root.Parent then
            old.root.AssemblyLinearVelocity = Vector3.zero
            old.root.AssemblyAngularVelocity = Vector3.zero
        end
    end)
end
local function attachFly(ch)
    if not flyActive or not ch then return nil end
    local root = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("UpperTorso")
        or ch:FindFirstChild("Torso") or ch:FindFirstChild("LowerTorso")
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return nil end
    local st = { char = ch, root = root, hum = hum, platformStand = hum.PlatformStand, autoRotate = hum.AutoRotate }
    local ok = pcall(function()
        st.attachment = Instance.new("Attachment")
        st.attachment.Name = "BysterFlyAttachment"
        st.attachment.Parent = root
        st.velocity = Instance.new("LinearVelocity")
        st.velocity.Name = "BysterFlyVelocity"
        st.velocity.Attachment0 = st.attachment
        st.velocity.MaxForce = math.huge
        st.velocity.VectorVelocity = Vector3.zero
        pcall(function() st.velocity.RelativeTo = Enum.ActuatorRelativeTo.World end)
        st.velocity.Parent = root
        st.orientation = Instance.new("AlignOrientation")
        st.orientation.Name = "BysterFlyOrientation"
        st.orientation.Attachment0 = st.attachment
        pcall(function() st.orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment end)
        st.orientation.Responsiveness = 150
        st.orientation.MaxTorque = math.huge
        st.orientation.CFrame = root.CFrame
        st.orientation.Parent = root
        st.animate = ch:FindFirstChild("Animate")
        if st.animate then
            st.animateDisabled = st.animate.Disabled
            st.animate.Disabled = true
        end
        hum.AutoRotate = false
    end)
    if not ok then
        detachFly(st)
        return nil
    end
    local function muteAnims()
        local animator = hum:FindFirstChildOfClass("Animator")
        if not animator then return end
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            local name = string.lower(track.Name or "")
            if track.Priority == Enum.AnimationPriority.Movement or name:find("run")
                or name:find("walk") or name:find("sprint") or name:find("jog")
                or name:find("fall") or name:find("jump") then
                pcall(function() track:Stop(0) end)
            end
        end
    end
    pcall(muteAnims)
    local lastMute = 0
    st.heartbeat = RunService.Heartbeat:Connect(function()
        if flyActive and ch.Parent and os.clock() - lastMute >= 0.1 then
            lastMute = os.clock()
            pcall(muteAnims)
        end
    end)
    st.render = RunService.RenderStepped:Connect(function()
        if not flyActive then return end
        if LP.Character ~= ch or not root.Parent or not hum.Parent or hum.Health <= 0 then
            if flyActive then flyRebind() end
            return
        end
        local cam = workspace.CurrentCamera
        local cf = cam and cam.CFrame or root.CFrame
        local flat = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
        if flat.Magnitude > 0.05 then
            pcall(function() st.orientation.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit) end)
        end
        local movement = Vector3.zero
        local md = hum.MoveDirection
        local fwd = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
        local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
        if md and md.Magnitude > 0.05 and fwd.Magnitude > 0.01 and right.Magnitude > 0.01 then
            movement = cf.LookVector * md:Dot(fwd.Unit) + cf.RightVector * md:Dot(right.Unit)
        elseif flyInput.forward or flyInput.backward or flyInput.left or flyInput.right then
            if flyInput.forward then movement = movement + cf.LookVector end
            if flyInput.backward then movement = movement - cf.LookVector end
            if flyInput.right then movement = movement + cf.RightVector end
            if flyInput.left then movement = movement - cf.RightVector end
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) or flyInput.up then movement = movement + Vector3.new(0, 1, 0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
            or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or flyInput.down then
            movement = movement - Vector3.new(0, 1, 0)
        end
        local spd = math.clamp(tonumber(config.flySpeed) or 35, 5, 100)
        pcall(function()
            st.velocity.VectorVelocity = movement.Magnitude > 0.05 and movement.Unit * spd or Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end)
    return st
end
flyRebind = function()
    if not flyActive then return end
    flyGeneration = flyGeneration + 1
    local myGen = flyGeneration
    detachFly(flyState)
    flyState = nil
    task.spawn(function()
        task.wait(0.25)
        while flyActive and flyGeneration == myGen do
            local ch = LP.Character
            if ch then
                local newState = attachFly(ch)
                if newState then
                    if flyGeneration ~= myGen or not flyActive then
                        detachFly(newState)
                    else
                        flyState = newState
                    end
                    return
                end
            end
            task.wait(0.5)
        end
    end)
end
local function setFly(on)
    if not on then
        flyGeneration = flyGeneration + 1
        flyActive = false
        config.fly = false
        detachFly(flyState)
        flyState = nil
        for k in pairs(flyInput) do flyInput[k] = false end
        refreshCollision()
        return
    end
    if flyActive then return end
    flyActive = true
    config.fly = true
    flyState = attachFly(LP.Character)
    if not flyState then flyRebind() end
    refreshCollision()
end

-- ---- background loops: auto reload / auto buy / auto hatch / interactions ----
task.spawn(function()
    while not stopped do
        task.wait(0.08)
        if stopped then break end
        if config.autoReload then
            pcall(function()
                local ch = currentCharacter()
                local tool = ch and ch:FindFirstChildOfClass("Tool")
                if tool then
                    local ammo = getAmmoValue(tool)
                    if ammo == nil then ammo = getGuiAmmoValue() end
                    if ammo ~= nil and ammo <= 0 and os.clock() - autoReloadLastPress >= 0.4 then
                        autoReloadLastPress = os.clock()
                        triggerReload(tool)
                    end
                end
            end)
        end
        if config.autoBuy and os.clock() - autoBuyAt >= 3 then
            autoBuyAt = os.clock()
            pcall(function()
                local item = config.autoBuyItem or "M9"
                if not hasBoughtItem(item) then
                    if item == "All" then
                        for _, n in ipairs(allBuyItems) do
                            if not hasBoughtItem(n) then buyItem(n) end
                        end
                    else
                        buyItem(item)
                    end
                end
            end)
        end
    end
end)
task.spawn(function()
    while not stopped do
        task.wait(0.2)
        if stopped then break end
        if config.interactHack or config.interactPrompt then pcall(autoInteractStep) end
    end
end)

-- ---- main-thread feature upkeep (fall reducer, auto hatch, Fling V2) ----
local lastFlingV2Fix = 0
local lastAutoHatch = 0
local function heartbeatFeatures(now)
    if config.fallReducer then
        local root = currentRoot()
        if root and root.Parent then
            if fallCharRef ~= currentCharacter() then updateFallParams() end
            local vel = root.AssemblyLinearVelocity
            local fallSpeed = -vel.Y
            if fallSpeed >= 12 or now <= fallBrakeUntil then
                local probe = math.clamp(fallSpeed * 0.12, 4, 70)
                local hit = workspace:Raycast(root.Position, Vector3.new(0, -probe, 0), fallParams)
                if hit then
                    local cap = 2 + hit.Distance * 0.5
                    local targetY = math.max(vel.Y, -cap)
                    if targetY ~= vel.Y then
                        pcall(function()
                            root.AssemblyLinearVelocity = Vector3.new(vel.X, targetY, vel.Z)
                        end)
                    end
                    fallBrakeUntil = now + 0.35
                end
            end
        end
    end
    if config.autoHatch and now - lastAutoHatch >= 0.05 then
        lastAutoHatch = now
        pcall(autoHatchStep)
    end
    if FlingV2.Active then
        if now - lastFlingV2Fix >= 0.5 then
            lastFlingV2Fix = now
            fixFlingV2Joints(currentCharacter())
        end
        local ch = currentCharacter()
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildWhichIsA("Humanoid")
        if root and hum then
            local near = false
            for _, other in ipairs(Players:GetPlayers()) do
                if other ~= LP and other.Character then
                    local tr = other.Character:FindFirstChild("HumanoidRootPart")
                    local th = other.Character:FindFirstChildWhichIsA("Humanoid")
                    if tr and th and th.Health > 0
                        and (root.Position - tr.Position).Magnitude <= FlingV2.FlingRadius then
                        near = true
                        break
                    end
                end
            end
            if near then
                FlingV2Flip = -FlingV2Flip
                local power = FlingV2.FlingPower * FlingV2Flip
                FlingV2ImpulseUntil = now + 0.08
                pcall(function()
                    root.AssemblyLinearVelocity = Vector3.new(power * 0.5, 0, power * 0.5)
                    root.AssemblyAngularVelocity = Vector3.new(0, FlingV2.FlingPower * 5, 0)
                end)
            end
        end
    end
end

-- Fling V2 movement half (RenderStepped, pure Lua + property writes)
trackConn(RunService.RenderStepped:Connect(function()
    if stopped or not FlingV2.Active then return end
    if os.clock() < FlingV2ImpulseUntil then return end
    local ch = currentCharacter()
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    local hum = ch and ch:FindFirstChildWhichIsA("Humanoid")
    if root and hum then
        local move = hum.MoveDirection
        pcall(function()
            if move.Magnitude > 0 then
                root.AssemblyLinearVelocity = Vector3.new(move.X * FlingV2.WalkSpeed, 0, move.Z * FlingV2.WalkSpeed)
            else
                root.AssemblyLinearVelocity = Vector3.zero
            end
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end))

-- Fly key capture (W/A/S/D fallback when MoveDirection is empty)
trackConn(UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    local k = input.KeyCode
    if k == Enum.KeyCode.W then flyInput.forward = true
    elseif k == Enum.KeyCode.S then flyInput.backward = true
    elseif k == Enum.KeyCode.A then flyInput.left = true
    elseif k == Enum.KeyCode.D then flyInput.right = true
    end
end))
trackConn(UserInputService.InputEnded:Connect(function(input)
    local k = input.KeyCode
    if k == Enum.KeyCode.W then flyInput.forward = false
    elseif k == Enum.KeyCode.S then flyInput.backward = false
    elseif k == Enum.KeyCode.A then flyInput.left = false
    elseif k == Enum.KeyCode.D then flyInput.right = false
    end
end))

return {
    refreshCollision = refreshCollision,
    heartbeatFeatures = heartbeatFeatures,
    clearScpEsp = clearScpEsp,
    updateScpEsp = updateScpEsp,
    advancedTeleport = advancedTeleport,
    applyAntiNameTag = applyAntiNameTag,
    updateFallParams = updateFallParams,
    applyWeaponSkins = applyWeaponSkins,
    restoreWeaponSkins = restoreWeaponSkins,
    FlingV2 = FlingV2,
    setFlingV2 = setFlingV2,
    startFling = startFling,
    unfling = unfling,
    isFlinging = function() return flinging end,
    setFly = setFly,
    isFly = function() return flyActive end,
    targetPartList = targetPartList,
    teleportLocations = teleportLocations,
    teleportSCPs = teleportSCPs,
    autoBuyList = autoBuyList,
    weaponSkinList = weaponSkinList,
    skinMaterialList = skinMaterialList,
    tintList = tintList,
}
end)()

--==============================================================
-- Cosmetics: SCP object skins, back accessories,
-- kill/C4 effects and particle aura. Plain Luau, no extra hooks.
--==============================================================
local C = (function()
local okBuild, built = pcall(function()
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local function walkDescendants(root)
    local stack = { { items = root:GetChildren(), index = 0 } }
    local count = 0
    return function()
        while #stack > 0 do
            if stopped then return nil end
            local frame = stack[#stack]
            frame.index = frame.index + 1
            local item = frame.items[frame.index]
            if not item then
                stack[#stack] = nil
            elseif item.Parent and item:IsDescendantOf(root) then
                count = count + 1
                if count % 300 == 0 then
                    task.wait()
                    if stopped then return nil end
                end
                local children = item:GetChildren()
                if #children > 0 then stack[#stack + 1] = { items = children, index = 0 } end
                return count, item
            end
        end
    end
end

local function SetupSCPObjectCosmetics()
    local CAGE173_KIT_MESH   = "15020613385"
    local CAGE173_BAR_MESH   = "4869664533"
    local SCPCRATE_BOX_MESH  = "134603845534131"
    local BAG096_MESH        = "15020249615"
    local function IsCage173Target(obj)
        if not obj then return false end
        if obj:IsA("MeshPart") then
            local mId = tostring(obj.MeshId):gsub("%D", "")
            if mId == CAGE173_KIT_MESH or mId == CAGE173_BAR_MESH then return true end
        end
        local sm = obj:FindFirstChildOfClass("SpecialMesh")
        if sm then
            local mId = tostring(sm.MeshId):gsub("%D", "")
            if mId == CAGE173_KIT_MESH or mId == CAGE173_BAR_MESH then return true end
        end
        local name = obj.Name:lower():gsub("%s+", ""):gsub("%-", "")
        if name == "cage173" or name == "cage" or (name:find("cage") and not name:find("c4") and not name:find("crate")) then
            return true
        end
        local cur = obj.Parent
        while cur and cur ~= workspace and cur ~= game do
            local pName = cur.Name:lower():gsub("%s+", ""):gsub("%-", "")
            if pName == "cage173" or pName == "cage" or (pName:find("cage") and not pName:find("c4") and not pName:find("crate")) then
                return true
            end
            if cur.Name == "MorphAssets" and (name == "cage173" or name == "cage") then return true end
            cur = cur.Parent
        end
        return false
    end
    local function IsSCPCrateTarget(obj)
        if not obj then return false end
        if obj:IsA("MeshPart") then
            local mId = tostring(obj.MeshId):gsub("%D", "")
            if mId == SCPCRATE_BOX_MESH or mId:find(SCPCRATE_BOX_MESH) then return true end
        end
        local sm = obj:FindFirstChildOfClass("SpecialMesh")
        if sm then
            local mId = tostring(sm.MeshId):gsub("%D", "")
            if mId == SCPCRATE_BOX_MESH or mId:find(SCPCRATE_BOX_MESH) then return true end
        end
        local name = obj.Name:lower():gsub("%s+", ""):gsub("%-", "")
        if name == "scpcrate" then return true end
        local cur = obj.Parent
        while cur and cur ~= workspace and cur ~= game do
            local pName = cur.Name:lower():gsub("%s+", ""):gsub("%-", "")
            if pName == "scpcrate" then return true end
            cur = cur.Parent
        end
        return false
    end
    local function IsBagTarget(name)
        if not name then return false end
        local n = name:lower()
        return n:find("bag") or n:find("sack") or n:find("hood") or (n:find("096") and (n:find("head") or n:find("cont")))
    end
    local function MatchesBagTarget(obj)
        if not obj then return false end
        if obj:IsA("MeshPart") then
            local mId = tostring(obj.MeshId):gsub("%D", "")
            if mId == BAG096_MESH then return true end
        end
        if IsBagTarget(obj.Name) then return true end
        if obj.Parent and IsBagTarget(obj.Parent.Name) then return true end
        local anc = obj:FindFirstAncestorWhichIsA("Model")
        if anc and IsBagTarget(anc.Name) then return true end
        return false
    end
    local SCP_CAGE_SKINS = {
        ["Golden Cage"]         = "15021226330",
        ["Task Force"]          = "15021290242",
        ["Under Construction"]  = "15021290905",
        ["Frozen Cage"]         = "137045628511268",
        ["Gilded Cage"]         = "70574023826254",
        ["Space Age Cage"]      = "70689659342214",
        ["Ashen Cage"]          = "76423598477432",
        ["Oceanic Cage"]        = "73352064414380",
        ["Binary Matrix"]       = "76944762163174",
        ["Reinforced Cage"]     = "122677880820818",
        ["Checkered Cage"]      = "97994116554447",
        ["Steampunk Cage"]      = "96072708183955",
        ["Oriental Cage"]       = "140680588859814",
        ["Jungle Camo Cage"]    = "124016415466044",
        ["Boxing Cage"]         = "72309739962283",
        ["Daybreak Cage"]       = "107144271296173",
        ["Festive Cage"]        = "116225690566896",
        ["GOC Cage"]            = "110101104348933",
        ["GRU-P Cage"]          = "116431013976270",
        ["TSH Cage"]            = "116972796496999",
        ["Ice Cage"]            = "133525472375527",
        ["Black Ice Cage"]      = "137383827069069"
    }
    local SCP_CRATE_SKINS = {
        ["Insurgency Crate"]    = "138806304440979",
        ["Beach Crate"]         = "89777642347941",
        ["Maple Leaf Crate"]    = "139754590463246",
        ["Beehive Crate"]       = "114061476543532",
        ["Valentine's Crate"]   = "96207218871542",
        ["Golden Luxury Crate"] = "6822161361",
        ["Toxic Biohazard Crate"]= "121290404504761",
        ["Cyberpunk Neon Crate"]= "76944762163174",
        ["Void Singularity Crate"]= "120733349948660",
        ["Molten Lava Crate"]   = "6824464030",
        ["Glacial Frost Crate"] = "171424974",
        ["Military Camo Crate"] = "4641726146",
        ["Blood Moon Crate"]    = "82292655867692",
        ["Emerald Crystal Crate"]= "6822194233",
        ["Matrix Digital Crate"]= "91428889211539",
        ["Steampunk Brass Crate"]= "96072708183955",
        ["Dragon Emperor Crate"]= "6824492213",
        ["Deep Space Crate"]    = "98124211294159",
        ["Royal Damascus Crate"]= "6824463630",
        ["Radioactive SCP Crate"]= "122663422109985"
    }
    local SCP_BAG_SKINS = {
        ["Biohazard"]           = "15021175203",
        ["Chaotic"]             = "15021177960",
        ["Practice"]            = "15021176670",
        ["Arctic Camo Bag"]     = "129556083422043",
        ["Arabesque Bag"]       = "138531720288542",
        ["Lunar Bag"]           = "129513981049398",
        ["Ashen Bag"]           = "128588667067813",
        ["Oceanic Bag"]         = "114948815372122",
        ["Hacked Bag"]          = "116714093842094",
        ["Caution Bag"]         = "122663422109985",
        ["Grocery Bag"]         = "99721306508096",
        ["Gear Bag"]            = "94169109388125",
        ["Oriental Bag"]        = "101728466285798",
        ["Jungle Camo Bag"]     = "126248296457193",
        ["Target Bag"]          = "85381543222936",
        ["Pumpkin Bag"]         = "139574075211195",
        ["Festive Bag"]         = "84689512973247",
        ["GOC Bag"]             = "132527349253459",
        ["GRU-P Bag"]           = "100434901439285",
        ["TSH Bag"]             = "97060685371925",
        ["Ice Bag"]             = "115906964237189",
        ["Beach Bag"]           = "82874604075534",
        ["Maple Leaf Bag"]      = "134448020077250"
    }
    local SelectedCageSkin, SelectedCrateSkin, SelectedBagSkin = nil, nil, nil
    local function FormatAssetUrl(id)
        return "rbxassetid://" .. tostring(id):gsub("%D", "")
    end
    local VanillaCache = setmetatable({}, { __mode = "k" })
    local function VanillaIsOurs(inst)
        local nm = inst.Name or ""
        return nm == "CustomSkinTex" or nm == "CustomCageTex" or nm == "CustomSCPTex"
            or nm == "GunAuraEmitter" or nm == "CustomKillFX"
    end
    local function VanillaSnapshotChild(ch)
        local snap = { class = ch.ClassName, name = ch.Name }
        local function grab(k) pcall(function() snap[k] = ch[k] end) end
        if ch:IsA("SurfaceAppearance") then
            grab("ColorMap"); grab("MetalnessMap"); grab("NormalMap"); grab("RoughnessMap")
        elseif ch:IsA("Texture") then
            grab("Texture"); grab("Face"); grab("StudsPerTileU"); grab("StudsPerTileV"); grab("Transparency")
        elseif ch:IsA("Decal") then
            grab("Texture"); grab("Face"); grab("Transparency")
        elseif ch:IsA("SpecialMesh") then
            grab("MeshId"); grab("TextureId"); grab("MeshType"); grab("Scale"); grab("Offset"); grab("VertexColor")
        else
            return nil
        end
        return snap
    end
    local function VanillaSnapshot(part, kind)
        if not part then return end
        if VanillaCache[part] then
            pcall(function()
                if part:GetAttribute("BysterExtraSCPManaged") ~= true then
                    part:SetAttribute("BysterExtraSCPManaged", true)
                end
            end)
            return
        end
        local snap = { kind = kind or "obj", children = {} }
        pcall(function() snap.Color = part.Color end)
        pcall(function() snap.Material = part.Material end)
        pcall(function() snap.Transparency = part.Transparency end)
        pcall(function() if part:IsA("MeshPart") then snap.TextureID = part.TextureID end end)
        for _, ch in ipairs(part:GetChildren()) do
            if not VanillaIsOurs(ch) then
                local cs = VanillaSnapshotChild(ch)
                if cs then table.insert(snap.children, cs) end
            end
        end
        VanillaCache[part] = snap
        pcall(function() part:SetAttribute("BysterExtraSCPManaged", true) end)
    end
    local function VanillaRestore(part)
        local snap = VanillaCache[part]
        if not snap or not part or not part.Parent then return end
        pcall(function() part:SetAttribute("BysterExtraSCPManaged", nil) end)
        for _, ch in ipairs(part:GetChildren()) do
            if VanillaIsOurs(ch) then pcall(function() ch:Destroy() end) end
        end
        pcall(function() if snap.Color then part.Color = snap.Color end end)
        pcall(function() if snap.Material then part.Material = snap.Material end end)
        pcall(function() if snap.Transparency then part.Transparency = snap.Transparency end end)
        pcall(function()
            if snap.TextureID ~= nil and part:IsA("MeshPart") then part.TextureID = snap.TextureID end
        end)
        for _, cs in ipairs(snap.children) do
            pcall(function()
                local inst
                for _, ch in ipairs(part:GetChildren()) do
                    if ch.ClassName == cs.class and ch.Name == cs.name then inst = ch break end
                end
                if not inst then
                    inst = Instance.new(cs.class)
                    inst.Name = cs.name
                    inst.Parent = part
                end
                for k, v in pairs(cs) do
                    if k ~= "class" and k ~= "name" and v ~= nil then
                        pcall(function() inst[k] = v end)
                    end
                end
            end)
        end
    end
    local function StripObjectSkins()
        for part, snap in pairs(VanillaCache) do
            if snap.kind == "obj" and part and part.Parent then
                VanillaRestore(part)
            end
        end
    end
    local function ApplyCage173Skin(target, textureId)
        if not target or not textureId then return end
        local assetUrl = FormatAssetUrl(textureId)
        local function modify(part)
            if not (part:IsA("BasePart") or part:IsA("MeshPart")) then return end
            if part.Transparency > 0.8 then return end
            local pName = part.Name:lower()
            if pName:find("shadow") or pName:find("hitbox") or pName:find("root") or pName:find("collision") then return end
            VanillaSnapshot(part, "obj")
            for _, ch in ipairs(part:GetChildren()) do
                if ch:IsA("SurfaceAppearance") or ch.Name == "CustomCageTex" or ch:IsA("Texture") or ch:IsA("Decal") then
                    ch:Destroy()
                end
            end
            if part:IsA("MeshPart") then
                pcall(function() part.TextureID = assetUrl end)
                part.Color = Color3.fromRGB(255, 255, 255)
            end
            local sm = part:FindFirstChildOfClass("SpecialMesh")
            if sm then
                pcall(function() sm.TextureId = assetUrl end)
                part.Color = Color3.fromRGB(255, 255, 255)
            end
        end
        if target:IsA("BasePart") then modify(target) end
        for _, desc in ipairs(target:GetDescendants()) do
            if desc:IsA("BasePart") then modify(desc) end
        end
    end
    local function ApplySCPCrateSkin(target, textureId)
        if not target or not textureId then return end
        local assetUrl = FormatAssetUrl(textureId)
        local function modify(part)
            if not (part:IsA("BasePart") or part:IsA("MeshPart")) then return end
            if part.Transparency > 0.8 then return end
            VanillaSnapshot(part, "obj")
            for _, ch in ipairs(part:GetChildren()) do
                if ch:IsA("SurfaceAppearance") or ch:IsA("Texture") or ch:IsA("Decal") then ch:Destroy() end
            end
            if part:IsA("MeshPart") then
                pcall(function() part.TextureID = assetUrl end)
                part.Color = Color3.fromRGB(255, 255, 255)
            end
            local sm = part:FindFirstChildOfClass("SpecialMesh")
            if sm then
                pcall(function() sm.TextureId = assetUrl end)
                part.Color = Color3.fromRGB(255, 255, 255)
            end
        end
        if target:IsA("BasePart") then modify(target) end
        for _, desc in ipairs(target:GetDescendants()) do
            if desc:IsA("BasePart") then modify(desc) end
        end
    end
    local function ApplyBagSkin(target, textureId)
        if not target or not textureId then return end
        local assetUrl = FormatAssetUrl(textureId)
        local function modify(part)
            if not part:IsA("BasePart") or part.Transparency > 0.8 then return end
            VanillaSnapshot(part, "obj")
            local isMesh = part:IsA("MeshPart")
            local mesh = not isMesh and part:FindFirstChildOfClass("SpecialMesh") or nil
            local needsDecals = not isMesh and not mesh
            local faces = {}
            for _, ch in ipairs(part:GetChildren()) do
                if ch:IsA("SurfaceAppearance") then
                    ch:Destroy()
                elseif ch.Name == "CustomSCPTex" then
                    if needsDecals and ch:IsA("Decal") and ch.Texture == assetUrl and not faces[ch.Face] then
                        faces[ch.Face] = true
                    else
                        ch:Destroy()
                    end
                end
            end
            if isMesh then
                pcall(function() if part.TextureID ~= assetUrl then part.TextureID = assetUrl end end)
                if part.Color ~= Color3.fromRGB(255, 255, 255) then part.Color = Color3.fromRGB(255, 255, 255) end
            elseif mesh then
                pcall(function() if mesh.TextureId ~= assetUrl then mesh.TextureId = assetUrl end end)
            else
                if part.Color ~= Color3.fromRGB(255, 255, 255) then part.Color = Color3.fromRGB(255, 255, 255) end
                for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
                    if not faces[face] then
                        local decal = Instance.new("Decal")
                        decal.Name = "CustomSCPTex"
                        decal.Texture = assetUrl
                        decal.Face = face
                        decal.Parent = part
                    end
                end
            end
        end
        if target:IsA("BasePart") then modify(target) end
        for _, desc in ipairs(target:GetDescendants()) do
            if desc:IsA("BasePart") then modify(desc) end
        end
    end
    local function ApplyAllSCPSkins(canContinue)
        if not canContinue() then return end
        for _, root in ipairs({workspace, ReplicatedStorage}) do
            local ma = root:FindFirstChild("MorphAssets") or root:FindFirstChild("LoadAsset")
            if ma then
                if SelectedCageSkin then
                    for _, ch in ipairs(ma:GetChildren()) do
                        if IsCage173Target(ch) then ApplyCage173Skin(ch, SelectedCageSkin) end
                    end
                end
                if SelectedCrateSkin then
                    for _, ch in ipairs(ma:GetChildren()) do
                        if IsSCPCrateTarget(ch) then ApplySCPCrateSkin(ch, SelectedCrateSkin) end
                    end
                end
                if SelectedBagSkin then
                    for _, ch in ipairs(ma:GetChildren()) do
                        if MatchesBagTarget(ch) then ApplyBagSkin(ch, SelectedBagSkin) end
                    end
                end
            end
        end
        local function processObject(obj)
            if not obj then return end
            if SelectedCageSkin and IsCage173Target(obj) then
                ApplyCage173Skin(obj, SelectedCageSkin)
            elseif SelectedCrateSkin and IsSCPCrateTarget(obj) then
                ApplySCPCrateSkin(obj, SelectedCrateSkin)
            elseif SelectedBagSkin and MatchesBagTarget(obj) then
                ApplyBagSkin(obj, SelectedBagSkin)
            end
        end
        if LP.Character then
            for _, t in ipairs(LP.Character:GetChildren()) do processObject(t) end
        end
        local bp = LP:FindFirstChild("Backpack")
        if bp then
            for _, t in ipairs(bp:GetChildren()) do processObject(t) end
        end
        for _, vm in ipairs(workspace.CurrentCamera:GetChildren()) do
            if vm:IsA("Model") and not vm:FindFirstChild("Humanoid") then processObject(vm) end
        end
        for index, item in walkDescendants(workspace) do
            if not canContinue() then return end
            if item:IsA("Model") or item:IsA("Tool") or item:IsA("MeshPart") then processObject(item) end
            if index % 500 == 0 then task.wait() end
        end
    end
    local api = {Cage = SCP_CAGE_SKINS, Crate = SCP_CRATE_SKINS, Bag = SCP_BAG_SKINS}
    local running = true
    local ownedConnections = {}
    local lastScan = 0
    local scanVersion, scanRunning, scanRequested = 0, false, false
    local function requestScan()
        scanVersion = scanVersion + 1
        scanRequested = true
        lastScan = tick()
        if scanRunning then return end
        scanRunning = true
        task.spawn(function()
            while running and not stopped and scanRequested do
                scanRequested = false
                local current = scanVersion
                local function canContinue()
                    return current == scanVersion and running and not stopped
                        and (SelectedCageSkin or SelectedCrateSkin or SelectedBagSkin)
                end
                if canContinue() then pcall(ApplyAllSCPSkins, canContinue) end
            end
            scanRunning = false
        end)
    end
    local function connect(signal, fn)
        local connection = signal:Connect(fn)
        table.insert(ownedConnections, connection)
    end
    function api.Names(db)
        local names = {"Default"}
        local extra = {}
        for name in pairs(db) do table.insert(extra, name) end
        table.sort(extra)
        for _, name in ipairs(extra) do table.insert(names, name) end
        return names
    end
    function api.Set(which, name)
        if name == "Default" then name = nil end
        if which == "Cage" then SelectedCageSkin = name and SCP_CAGE_SKINS[name] or nil end
        if which == "Crate" then SelectedCrateSkin = name and SCP_CRATE_SKINS[name] or nil end
        if which == "Bag" then SelectedBagSkin = name and SCP_BAG_SKINS[name] or nil end
        scanVersion = scanVersion + 1
        scanRequested = false
        StripObjectSkins()
        if SelectedCageSkin or SelectedCrateSkin or SelectedBagSkin then requestScan() end
    end
    function api.Refresh()
        if running and not stopped and (SelectedCageSkin or SelectedCrateSkin or SelectedBagSkin) then
            requestScan()
        end
    end
    local function onAdded(desc)
        if not running or stopped then return end
        if not (SelectedCageSkin or SelectedCrateSkin or SelectedBagSkin) then return end
        if not (desc:IsA("Model") or desc:IsA("Tool") or desc:IsA("MeshPart")) then return end
        task.defer(function()
            if not running or stopped or not desc.Parent then return end
            pcall(function()
                if SelectedCageSkin and IsCage173Target(desc) then
                    ApplyCage173Skin(desc, SelectedCageSkin)
                elseif SelectedCrateSkin and IsSCPCrateTarget(desc) then
                    ApplySCPCrateSkin(desc, SelectedCrateSkin)
                elseif SelectedBagSkin and MatchesBagTarget(desc) then
                    ApplyBagSkin(desc, SelectedBagSkin)
                end
            end)
        end)
    end
    connect(workspace.DescendantAdded, onAdded)
    connect(ReplicatedStorage.DescendantAdded, onAdded)
    connect(RunService.Heartbeat, function()
        if not running or stopped or not (SelectedCageSkin or SelectedCrateSkin or SelectedBagSkin) then return end
        if not scanRunning and tick() - lastScan >= 4.5 then requestScan() end
    end)
    function api.Cleanup()
        running = false
        scanVersion = scanVersion + 1
        scanRequested = false
        for _, connection in ipairs(ownedConnections) do pcall(function() connection:Disconnect() end) end
        table.clear(ownedConnections)
        SelectedCageSkin, SelectedCrateSkin, SelectedBagSkin = nil, nil, nil
        StripObjectSkins()
        table.clear(VanillaCache)
    end
    return api
end
local function SetupBackCosmetics()
    local api = {}
    local catalog = {
        ["Item / Preset (1789386962)"] = {id="1789386962", animation=false, hideHair=false},
        ["Lacrimosa Hair (NTE)"] = {id="134193328700842", animation=false, hideHair=true},
        ["Dragon Tail (NTE)"] = {id="131087542452408", animation=false, hideHair=false},
        ["NTE Special Accessory"] = {id="119178155105241", animation=false, hideHair=false},
        ["Blue Demon Vampire Wing"] = {id="128889253780740", animation=false, hideHair=false},
        ["Cartoony Yellow Mystery"] = {id="17400537598", animation=false, hideHair=false},
        ["Lacrimosa Back"] = {id="77201754506817", animation=false, hideHair=false},
        ["Lacrimosa Waist (NTE)"] = {id="97181948671628", animation=false, hideHair=false},
        ["Nekomiya Mana Ears (ZZZ)"] = {id="18406393048", animation=false, hideHair=false},
        ["Yuzuha's Umbrella (ZZZ)"] = {id="120640438856252", animation=false, hideHair=false},
        ["Sunken Assassin Cape"] = {id="131865919209196", animation=false, hideHair=false},
        ["Lunar Companion"] = {id="114062766927484", animation=false, hideHair=false},
        ["Toji Cursed Worm (JJK)"] = {id="14132986182", animation=false, hideHair=false},
        ["Mahoraga Wheel (JJK)"] = {id="15522039131", animation=false, hideHair=false},
        ["Kaneki Kagune (Tokyo Ghoul)"] = {id="82156090456108", animation=false, hideHair=false},
        ["Elysia Sakura Branches (HI3)"] = {id="109566353058562", animation=false, hideHair=false},
        ["Korblox Dragon Wings"] = {id="126017157237300", animation=false, hideHair=false},
        ["Seraph Wings with Halo"] = {id="74150555118285", animation=false, hideHair=false},
        ["Snow-White Angel Wings"] = {id="11444198006", animation=false, hideHair=false},
        ["EDM Cyber Wings (Neon Electric)"] = {id="87479516405266", animation=false, hideHair=false},
        ["[ANIM] Floating in Air"] = {id="139058906415119", animation=true, hideHair=false},
        ["[ANIM] Domain Expansion: Gojo"] = {id="90085716100071", animation=true, hideHair=false},
        ["[ANIM] Domain Expansion: Sukuna"] = {id="114385859946294", animation=true, hideHair=false},
        ["[ANIM] Sukuna: Fuga Fire Arrow"] = {id="81237973952591", animation=true, hideHair=false},
        ["[ANIM] Hollow Purple"] = {id="77776550462160", animation=true, hideHair=false},
        ["[ANIM] Gojo Awakening: Honored One"] = {id="74061719450611", animation=true, hideHair=false},
        ["[ANIM] Kamehameha! (Goku)"] = {id="117705792863511", animation=true, hideHair=false},
        ["[ANIM] Rasengan Ninjutsu (Naruto)"] = {id="127788702951354", animation=true, hideHair=false},
        ["[ANIM] Toji Brutal Walk"] = {id="108020345823731", animation=true, hideHair=false},
        ["[ANIM] Gojo Confident Walk"] = {id="102873028723834", animation=true, hideHair=false},
        ["[ANIMATED] Living Angel Wings"] = {id="84302157387623", animation=false, hideHair=false},
        ["[ANIMATED] Glitch TV Wings"] = {id="132663272067734", animation=false, hideHair=false},
        ["[ANIMATED] Anime Skateboard"] = {id="116153461539803", animation=false, hideHair=false},
        ["Akaza Battle Stance (Destructive Death)"] = {id="134913804057160", animation=true, hideHair=false},
        ["Sung Jinwoo Shadow Cloak (Solo Leveling)"] = {id="80480817855096", animation=false, hideHair=false},
        ["Sukuna Haori & Cape"] = {id="105537800867737", animation=false, hideHair=false},
        ["Dracula Bat Wings"] = {id="12635341175", animation=false, hideHair=false},
        ["Sparkling Golden Angel Wings"] = {id="192557913", animation=false, hideHair=false},
        ["Nero Fallen Angel Dark Wings"] = {id="11446130297", animation=false, hideHair=false},
        ["Pactbreaker Wings"] = {id="78992415684477", animation=false, hideHair=false},
        ["Golden Seraph Wings (White Gold)"] = {id="2222538922", animation=false, hideHair=false},
        ["Neon Sunset Cyber Wings"] = {id="4690557601", animation=false, hideHair=false},
        ["Flying Animated Wings"] = {id="100463281314793", animation=false, hideHair=false},
    }
    local order = {
        "Item / Preset (1789386962)",
        "Lacrimosa Hair (NTE)",
        "Dragon Tail (NTE)",
        "NTE Special Accessory",
        "Blue Demon Vampire Wing",
        "Cartoony Yellow Mystery",
        "Lacrimosa Back",
        "Lacrimosa Waist (NTE)",
        "Nekomiya Mana Ears (ZZZ)",
        "Yuzuha's Umbrella (ZZZ)",
        "Sunken Assassin Cape",
        "Lunar Companion",
        "Toji Cursed Worm (JJK)",
        "Mahoraga Wheel (JJK)",
        "Kaneki Kagune (Tokyo Ghoul)",
        "Elysia Sakura Branches (HI3)",
        "Korblox Dragon Wings",
        "Seraph Wings with Halo",
        "Snow-White Angel Wings",
        "EDM Cyber Wings (Neon Electric)",
        "[ANIM] Floating in Air",
        "[ANIM] Domain Expansion: Gojo",
        "[ANIM] Domain Expansion: Sukuna",
        "[ANIM] Sukuna: Fuga Fire Arrow",
        "[ANIM] Hollow Purple",
        "[ANIM] Gojo Awakening: Honored One",
        "[ANIM] Kamehameha! (Goku)",
        "[ANIM] Rasengan Ninjutsu (Naruto)",
        "[ANIM] Toji Brutal Walk",
        "[ANIM] Gojo Confident Walk",
        "[ANIMATED] Living Angel Wings",
        "[ANIMATED] Glitch TV Wings",
        "[ANIMATED] Anime Skateboard",
        "Akaza Battle Stance (Destructive Death)",
        "Sung Jinwoo Shadow Cloak (Solo Leveling)",
        "Sukuna Haori & Cape",
        "Dracula Bat Wings",
        "Sparkling Golden Angel Wings",
        "Nero Fallen Angel Dark Wings",
        "Pactbreaker Wings",
        "Golden Seraph Wings (White Gold)",
        "Neon Sunset Cyber Wings",
        "Flying Animated Wings",
    }
    local selected, worn, custom = {}, {}, {}
    local hairOriginals, clothesOriginals = {}, {}
    local hideHair, hideClothes, lastWeld = false, false, nil
    local generation, running = 0, true
    local connections = {}
    function api.Names() return order end
    local function safeSet(inst, property, value)
        pcall(function() inst[property] = value end)
    end
    local function restoreSaved(saved)
        for inst, props in pairs(saved) do
            if inst and inst.Parent then
                for property, value in pairs(props) do safeSet(inst, property, value) end
            end
            saved[inst] = nil
        end
    end
    local function saveProperty(saved, inst, property)
        if not saved[inst] then saved[inst] = {} end
        if saved[inst][property] == nil then
            local ok, value = pcall(function() return inst[property] end)
            if ok then saved[inst][property] = value end
        end
    end
    local function ourItem(inst)
        for _, item in pairs(worn) do
            if item.model and (item.model == inst or inst:IsDescendantOf(item.model)) then return true end
        end
        for _, item in ipairs(custom) do
            if item.model and (item.model == inst or inst:IsDescendantOf(item.model)) then return true end
        end
        return false
    end
    local function hidePart(inst, saved)
        if inst:IsA("BasePart") then
            for _, p in ipairs({"LocalTransparencyModifier", "Transparency", "CastShadow"}) do saveProperty(saved, inst, p) end
            safeSet(inst, "LocalTransparencyModifier", 1)
            safeSet(inst, "Transparency", 1)
            safeSet(inst, "CastShadow", false)
        elseif inst:IsA("Decal") or inst:IsA("Texture") then
            saveProperty(saved, inst, "Transparency")
            safeSet(inst, "Transparency", 1)
        elseif inst:IsA("SpecialMesh") then
            saveProperty(saved, inst, "Scale")
            safeSet(inst, "Scale", Vector3.zero)
        end
    end
    local function applyHair()
        restoreSaved(hairOriginals)
        local char = LP.Character
        if not char then return end
        local mustHide = hideHair
        for name in pairs(selected) do
            if catalog[name] and catalog[name].hideHair then mustHide = true; break end
        end
        if not mustHide then return end
        for _, obj in ipairs(char:GetChildren()) do
            if not ourItem(obj) then
                local name = obj.Name:lower()
                local isHair = obj:IsA("Accessory") and (obj.AccessoryType == Enum.AccessoryType.Hair
                    or name:find("hair", 1, true) ~= nil)
                if not isHair and obj:IsA("Accessory") then
                    local handle = obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart")
                    isHair = handle and handle:FindFirstChild("HairAttachment") ~= nil
                end
                if isHair then
                    hidePart(obj, hairOriginals)
                    for _, desc in ipairs(obj:GetDescendants()) do hidePart(desc, hairOriginals) end
                end
            end
        end
        local morphFolder = workspace:FindFirstChild("MorphAssets")
        if morphFolder then
            for _, obj in ipairs(morphFolder:GetChildren()) do
                local tag = obj:FindFirstChild("Character")
                local own = tag and (tag.Value == LP or tag.Value == char or tostring(tag.Value):lower() == LP.Name:lower())
                if own and not ourItem(obj) then
                    local nm = obj.Name:lower()
                    if not (nm:find("leg") or nm:find("arm") or nm:find("torso") or nm:find("foot")) then
                        hidePart(obj, hairOriginals)
                        for _, desc in ipairs(obj:GetDescendants()) do hidePart(desc, hairOriginals) end
                    end
                end
            end
        end
    end
    local function applyClothes()
        restoreSaved(clothesOriginals)
        local char = LP.Character
        if not hideClothes or not char then return end
        for _, obj in ipairs(char:GetChildren()) do
            local prop = obj:IsA("Shirt") and "ShirtTemplate" or obj:IsA("Pants") and "PantsTemplate"
                or obj:IsA("ShirtGraphic") and "Graphic" or nil
            if prop then
                saveProperty(clothesOriginals, obj, prop)
                safeSet(obj, prop, "")
            elseif obj:IsA("Accessory") and not ourItem(obj) then
                local layered = obj:FindFirstChildWhichIsA("WrapLayer", true)
                    or obj.AccessoryType == Enum.AccessoryType.Jacket
                    or obj.AccessoryType == Enum.AccessoryType.Sweater
                    or obj.AccessoryType == Enum.AccessoryType.Pants
                    or obj.AccessoryType == Enum.AccessoryType.Shorts
                    or obj.AccessoryType == Enum.AccessoryType.Shirt
                    or obj.AccessoryType == Enum.AccessoryType.DressSkirt
                if layered then
                    for _, desc in ipairs(obj:GetDescendants()) do hidePart(desc, clothesOriginals) end
                end
            end
        end
    end
    local assetTemplates, assetOrder = {}, {}
    local function touchAsset(id)
        for i = #assetOrder, 1, -1 do
            if assetOrder[i] == id then table.remove(assetOrder, i) end
        end
        table.insert(assetOrder, id)
    end
    local function rememberAsset(id, obj)
        if not running or stopped then return end
        local ok, copy = pcall(function()
            if obj.Archivable == false then return nil end
            for _, child in ipairs(obj:GetDescendants()) do
                if child.Archivable == false then return nil end
            end
            return obj:Clone()
        end)
        if not ok or not copy then return end
        local old = assetTemplates[id]
        assetTemplates[id] = copy
        touchAsset(id)
        if old then pcall(function() old:Destroy() end) end
        while #assetOrder > 8 do
            local expired = table.remove(assetOrder, 1)
            local item = assetTemplates[expired]
            assetTemplates[expired] = nil
            if item then pcall(function() item:Destroy() end) end
        end
    end
    local function loadAsset(id)
        id = tostring(id or ""):match("%d+")
        if not id then return nil end
        local cached = assetTemplates[id]
        if cached then
            local ok, copy = pcall(function() return cached:Clone() end)
            if ok and copy then touchAsset(id); return copy end
            assetTemplates[id] = nil
            pcall(function() cached:Destroy() end)
            for i = #assetOrder, 1, -1 do
                if assetOrder[i] == id then table.remove(assetOrder, i) end
            end
        end
        for _, url in ipairs({"rbxassetid://" .. id, "http://www.roblox.com/asset/?id=" .. id,
            "https://assetdelivery.roblox.com/v1/asset/?id=" .. id,
            "https://assetdelivery.roblox.com/v2/assetId/" .. id}) do
            local ok, objects = pcall(function() return game:GetObjects(url) end)
            if ok and objects and objects[1] and typeof(objects[1]) == "Instance" then
                rememberAsset(id, objects[1])
                return objects[1]
            end
        end
        local ok, obj = pcall(function() return game:GetService("InsertService"):LoadLocalAsset("rbxassetid://" .. id) end)
        if ok and obj and typeof(obj) == "Instance" then
            rememberAsset(id, obj)
            return obj
        end
        local part = Instance.new("Part")
        part.Name = "Handle"
        local mesh = Instance.new("SpecialMesh")
        mesh.MeshType = Enum.MeshType.FileMesh
        mesh.MeshId = "rbxassetid://" .. id
        mesh.Parent = part
        return part
    end
    local function playAnimation(char, id, existing)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 3))
        if not animator then return nil end
        local anim = existing
        if not anim then
            anim = Instance.new("Animation")
            anim.AnimationId = "rbxassetid://" .. tostring(id):match("%d+")
        end
        local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
        if not ok or not track then return nil end
        track.Priority = Enum.AnimationPriority.Action4
        track.Looped = true
        track:Play()
        return track
    end
    local function attach(char, model)
        local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
        if not torso then return nil end
        local handle = model:IsA("BasePart") and model or model:FindFirstChild("Handle") or model:FindFirstChildWhichIsA("BasePart")
        if not handle then
            for _, desc in ipairs(model:GetDescendants()) do if desc:IsA("BasePart") then handle=desc; break end end
        end
        if not handle then return nil end
        for _, desc in ipairs(model:GetDescendants()) do
            if desc:IsA("BaseScript") then desc:Destroy()
            elseif desc:IsA("BasePart") then desc.CanCollide=false; desc.Massless=true end
        end
        if model:IsA("BasePart") then model.CanCollide=false; model.Massless=true end
        pcall(function() model:SetAttribute("BysterExtraBackItem", true) end)
        model.Parent = char
        local weld = Instance.new("Weld")
        weld.Name = "BysterAccessoryWeld"
        weld.Part0 = handle
        local handleAtt = handle:FindFirstChildWhichIsA("Attachment") or model:FindFirstChildWhichIsA("Attachment", true)
        local charAtt = handleAtt and char:FindFirstChild(handleAtt.Name, true)
        if handleAtt and charAtt and charAtt:IsA("Attachment") then
            weld.Part1 = charAtt.Parent
            weld.C0 = handleAtt.CFrame
            weld.C1 = charAtt.CFrame
        else
            weld.Part1 = torso
            weld.C0 = CFrame.new(0, 0, 0.9)
        end
        weld.Parent = handle
        lastWeld = weld
        return model
    end
    local function remove(item)
        if not item then return end
        pcall(function() if item.track then item.track:Stop() end end)
        pcall(function() if item.model then item.model:Destroy() end end)
    end
    local function equip(name, data, customEntry)
        local char = LP.Character
        if not char then return end
        local g = generation
        task.spawn(function()
            local obj
            if not data.animation then obj = loadAsset(data.id) end
            if not running or stopped or g ~= generation or LP.Character ~= char
                or (not customEntry and not selected[name]) then
                if obj then pcall(function() obj:Destroy() end) end
                return
            end
            local animation = obj and (obj:IsA("Animation") and obj or obj:FindFirstChildWhichIsA("Animation", true))
            local entry = {}
            if data.animation or animation then
                entry.track = playAnimation(char, data.id, animation)
                if obj then pcall(function() obj:Destroy() end) end
            elseif obj then
                entry.model = attach(char, obj)
                if not entry.model then pcall(function() obj:Destroy() end) end
            end
            if customEntry then
                table.insert(custom, entry)
            else
                remove(worn[name])
                worn[name] = entry
            end
            applyHair()
            applyClothes()
        end)
    end
    function api.Select(names)
        local new = {}
        for _, name in ipairs(names or {}) do if catalog[name] then new[name] = true end end
        local old = selected
        selected = new
        for name in pairs(old) do
            if not new[name] then remove(worn[name]); worn[name] = nil end
        end
        for name in pairs(new) do
            if not old[name] then equip(name, catalog[name], false) end
        end
        applyHair()
    end
    function api.WearCustom(id, animation)
        local clean = tostring(id or ""):match("%d+")
        if clean then equip(nil, {id=clean, animation=animation and true or false}, true) end
    end
    function api.SetHair(on) hideHair = on and true or false; applyHair() end
    function api.SetClothes(on) hideClothes = on and true or false; applyClothes() end
    function api.Rotate()
        if lastWeld and lastWeld.Parent then lastWeld.C0 = lastWeld.C0 * CFrame.Angles(0, math.rad(180), 0) end
    end
    function api.Clear()
        generation = generation + 1
        for name, item in pairs(worn) do remove(item); worn[name] = nil end
        for _, item in ipairs(custom) do remove(item) end
        table.clear(custom)
        table.clear(selected)
        lastWeld = nil
        hideHair, hideClothes = false, false
        restoreSaved(hairOriginals)
        restoreSaved(clothesOriginals)
    end
    table.insert(connections, LP.CharacterAdded:Connect(function(char)
        generation = generation + 1
        for name, item in pairs(worn) do remove(item); worn[name] = nil end
        for _, item in ipairs(custom) do remove(item) end
        table.clear(custom)
        restoreSaved(hairOriginals)
        restoreSaved(clothesOriginals)
        local g = generation
        task.spawn(function()
            task.wait(0.7)
            if not running or stopped or generation ~= g or LP.Character ~= char then return end
            for name in pairs(selected) do if catalog[name] then equip(name, catalog[name], false) end end
            applyHair(); applyClothes()
        end)
    end))
    function api.Cleanup()
        running = false
        for _, con in ipairs(connections) do pcall(function() con:Disconnect() end) end
        api.Clear()
        for _, template in pairs(assetTemplates) do pcall(function() template:Destroy() end) end
        table.clear(assetTemplates)
        table.clear(assetOrder)
    end
    return api
end
local function SetupExtraFx()
    local running = true
    local ownedFx = setmetatable({}, {__mode="k"})
    local Debris = game:GetService("Debris")
    local KillEffectsModule, killModuleLoading
    local function findKillEffectsScript()
        local handlers = ReplicatedStorage:FindFirstChild("ClientHandlers")
        if handlers then
            local direct = handlers:FindFirstChild("KillEffects")
            if direct and direct:IsA("ModuleScript") then return direct end
        end
        for _, name in ipairs({ "KillEffects", "KillEffect", "KillEffectModule", "KillEffectsModule" }) do
            local found = ReplicatedStorage:FindFirstChild(name, true)
            if found and found:IsA("ModuleScript") then return found end
        end
        return nil
    end
    local function loadKillEffectsModule()
        if KillEffectsModule or killModuleLoading or not running then return end
        killModuleLoading = true
        task.spawn(function()
            local scriptObj = findKillEffectsScript()
            local ok, result = false, nil
            if scriptObj then ok, result = pcall(require, scriptObj) end
            if running and ok and result then KillEffectsModule = result end
            killModuleLoading = false
        end)
    end
    local SelectedKillEffect, SelectedC4Effect = nil, nil
    local PlayEffectOnDeath, FxForSelf, FxForOthers = false, false, false
    local ALL_KILL_EFFECTS = {
        "Blackhole", "Ice Cube", "Atomic Rebinding", "Collect Soul", "Cupid's Arrow",
        "Bonfire", "Hydrosphere", "Snow Storm", "Desertification", "Defragmentation",
        "Reconstruction", "Gourmet Meal", "Evaporation", "Black Flame", "Monkey Horde",
        "Knockout", "Disintegration", "Gift Box", "Rainbow Bridge", "Rest In Peace",
        "Northern Lights", "Foundation Seal", "Starception", "Council of 8", "Void Crystal",
        "Thanksgiving2025", "BeeStripe", "Hallowen 2023 Casket", "CandyCane", "GreenCandyCane", "Presents",
        "Coalition Stars", "Yellow Stars", "Serpents Venom",
        "Black Hole Singularity", "Atomic Annihilation", "Sakura Petal Dissolve",
        "Blood Nova Explosion", "Glitch Disintegration", "Golden Halo Ascension",
        "Lightning Smite", "Hellfire Cremation", "Ice Shatter Freeze",
        "Cursed Domain Purge", "Supernova Blast", "Matrix Code Melt",
        "Void Rift Consumption", "Demon Slashes Decapitation", "Soul Reaper Extraction",
        "Cyber Overload Vaporize", "Quantum Teleport Decay", "Holy Light Judgment",
        "Abyssal Tentacles Drag", "Vampiric Bat Scatter",
        "Domain Expansion Void", "Hollow Purple Obliteration", "Sukuna Cleave & Dismantle",
        "Supernova Core Collapse", "Nuclear Detonation Shockwave", "Black Hole Singularity Drain",
        "Soul Reaper Soul Steal", "Pixel Glitch Reality Tear", "Sakura Petal Dispersal",
        "Blood Moon Guillotine", "Lightning Strike Judgment", "Absolute Zero Shatter",
        "Hellfire Cremation Ash", "Golden Ascension to Heaven", "Matrix System Shutdown",
        "Cyberpunk EMP Blast", "Abyssal Kraken Tentacles", "Vampire Bat Swarm Disperse",
        "Dragon Fire Incineration", "Quantum Teleport Vanish", "Chrono Time Freeze Decay",
        "Sonic Wave Pulverize", "Toxic Biohazard Dissolve", "BysterHub Comet Impact",
        "Stardust Disintegration", "Mirror Reality Crack"
    }
    local C4_DATA = {
        ["Supernova"]           = {id = "120733349948660", color = Color3.fromRGB(140, 60, 255)},
        ["SCP-3008 (IKEA)"]     = {id = "15420991905",     color = Color3.fromRGB(255, 210, 0)},
        ["Insurgency"]          = {id = "15021615529",     color = Color3.fromRGB(200, 30, 30)},
        ["Freedom"]             = {id = "15420992187",     color = Color3.fromRGB(0, 160, 255)},
        ["'Re: Your Brains'"]   = {id = "15420992046",     color = Color3.fromRGB(50, 220, 90)},
        ["Fiery Explosion"]     = {id = "139473336282527", color = Color3.fromRGB(255, 90, 0)},
        ["Snow Explosion"]      = {id = "129507052510465", color = Color3.fromRGB(180, 240, 255)},
        ["Sand Explosion"]      = {id = "98607824077241",  color = Color3.fromRGB(215, 180, 130)},
        ["Waterspout"]          = {id = "113975548307908", color = Color3.fromRGB(0, 170, 255)},
        ["Integer Overflow"]    = {id = "102467996925868", color = Color3.fromRGB(0, 255, 80)},
        ["Construction Zone"]   = {id = "80922253876944",  color = Color3.fromRGB(255, 200, 0)},
        ["Let Me Cook"]         = {id = "100639704217952", color = Color3.fromRGB(255, 140, 50)},
        ["Gear Explosion"]      = {id = "76571131991726",  color = Color3.fromRGB(200, 150, 90)},
        ["Cherry Blossoms"]     = {id = "78525344606616",  color = Color3.fromRGB(255, 150, 200)},
        ["Monke"]               = {id = "89204551583237",  color = Color3.fromRGB(255, 255, 255)},
        ["Pow Explosion"]       = {id = "93403389873426",  color = Color3.fromRGB(255, 50, 50)},
        ["Ominous Explosion"]   = {id = "94505672182126",  color = Color3.fromRGB(150, 0, 255)},
        ["Black Hole Singularity"] = {id = "120733349948660", color = Color3.fromRGB(40, 0, 90)},
        ["Hollow Purple"]= {id = "120733349948660", color = Color3.fromRGB(160, 20, 255)},
        ["Domain Collapse"]= {id = "139473336282527", color = Color3.fromRGB(220, 20, 40)},
        ["Nuclear Mushroom"]= {id = "139473336282527", color = Color3.fromRGB(255, 180, 0)},
        ["Sakura Petal Burst"]     = {id = "78525344606616",  color = Color3.fromRGB(255, 160, 210)},
        ["Absolute Ice Blast"]   = {id = "129507052510465", color = Color3.fromRGB(170, 240, 255)},
        ["Zeus Divine Bolt"]   = {id = "120733349948660", color = Color3.fromRGB(255, 235, 70)},
        ["Bloody Solar Eclipse"]= {id = "139473336282527", color = Color3.fromRGB(255, 10, 30)},
        ["Cyber-Glitch Reality Break"]= {id = "102467996925868", color = Color3.fromRGB(0, 255, 100)},
        ["Supernova Flash (Nova)"]   = {id = "120733349948660", color = Color3.fromRGB(255, 255, 255)},
        ["Plasma Detonation"]       = {id = "120733349948660", color = Color3.fromRGB(255, 70, 220)},
        ["Infernal Hellfire"]      = {id = "139473336282527", color = Color3.fromRGB(255, 80, 0)},
        ["Holiday Spirit"]      = {id = "105889460718459", color = Color3.fromRGB(255, 40, 40)},
        ["Coalition Entry"]     = {id = "87611331088941",  color = Color3.fromRGB(0, 110, 255)},
        ["Yellow Entry"]        = {id = "120503712839935", color = Color3.fromRGB(255, 220, 0)},
        ["Serpent Entry"]       = {id = "110882336673427", color = Color3.fromRGB(0, 255, 100)},
        ["Maple Leaf Explosion"]= {id = "138928599975445", color = Color3.fromRGB(220, 70, 0)},
        ["Clover"]              = {id = "98233188002298",  color = Color3.fromRGB(40, 220, 40)}
    }
    local DEATH_EXP_TIME = 2.0
    local DEATH_EXP_DIST = 22
    local DeathFxGuard = {
        kill     = setmetatable({}, { __mode = "k" }),
        hooked   = setmetatable({}, { __mode = "k" }),
        marks    = {},
        deathT   = 0,
        deathPos = Vector3.new(0, -99999, 0)
    }
    local C4OnMyDeath = false
    local function MarkDeathPoint(pos, isSelf)
        if not pos then return end
        local now = tick()
        table.insert(DeathFxGuard.marks, { t = now, pos = pos, self = isSelf and true or false })
        for i = #DeathFxGuard.marks, 1, -1 do
            if now - DeathFxGuard.marks[i].t > (DEATH_EXP_TIME * 3) then
                table.remove(DeathFxGuard.marks, i)
            end
        end
        if isSelf then
            DeathFxGuard.deathT = now
            DeathFxGuard.deathPos = pos
        end
    end
    local function IsDeathExplosionNear(pos, selfOnly)
        if not pos then return false end
        local now = tick()
        for i = #DeathFxGuard.marks, 1, -1 do
            local m = DeathFxGuard.marks[i]
            if now - m.t > DEATH_EXP_TIME then
                table.remove(DeathFxGuard.marks, i)
            elseif (not selfOnly or m.self) and (pos - m.pos).Magnitude <= DEATH_EXP_DIST then
                return true
            end
        end
        return false
    end
    local function killEffectHash(name)
        local h = 17
        for i = 1, #name do
            h = (h * 131 + string.byte(name, i)) % 1000003
        end
        return h
    end
    local function killFallbackStyle(name)
        local sel = string.lower(tostring(name or ""))
        local base, texture = Color3.fromRGB(255, 60, 60), "11365689070"
        if sel:find("black") or sel:find("void") or sel:find("abyss")
            or sel:find("singularity") or sel:find("rift") or sel:find("wormhole") then
            base, texture = Color3.fromRGB(92, 28, 210), "120733349948660"
        elseif sel:find("ice") or sel:find("frost") or sel:find("freeze")
            or sel:find("zero") or sel:find("snow") or sel:find("winter") then
            base, texture = Color3.fromRGB(110, 230, 255), "82867666729617"
        elseif sel:find("gold") or sel:find("holy") or sel:find("halo")
            or sel:find("heaven") or sel:find("ascension") or sel:find("divine")
            or sel:find("judgment") or sel:find("light") then
            base, texture = Color3.fromRGB(255, 214, 70), "5366671365"
        elseif sel:find("sakura") or sel:find("blossom") or sel:find("petal")
            or sel:find("cupid") or sel:find("love") or sel:find("heart")
            or sel:find("rainbow") then
            base, texture = Color3.fromRGB(255, 120, 190), "78525344606616"
        elseif sel:find("matrix") or sel:find("glitch") or sel:find("pixel")
            or sel:find("cyber") or sel:find("quantum") or sel:find("system")
            or sel:find("overload") or sel:find("data") then
            base, texture = Color3.fromRGB(35, 255, 90), "91428889211539"
        elseif sel:find("lightning") or sel:find("thunder") or sel:find("bolt")
            or sel:find("smite") or sel:find("emp") or sel:find("shock")
            or sel:find("sonic") or sel:find("strike") then
            base, texture = Color3.fromRGB(70, 200, 255), "11365689070"
        elseif sel:find("fire") or sel:find("hell") or sel:find("infernal")
            or sel:find("flame") or sel:find("ember") or sel:find("bonfire")
            or sel:find("cremation") or sel:find("nova") or sel:find("solar")
            or sel:find("comet") or sel:find("meteor") or sel:find("atomic") then
            base, texture = Color3.fromRGB(255, 92, 24), "112819328805705"
        elseif sel:find("blood") or sel:find("vampire") or sel:find("bat")
            or sel:find("soul") or sel:find("reaper") or sel:find("demon")
            or sel:find("sukuna") or sel:find("cleave") or sel:find("guillotine")
            or sel:find("cursed") or sel:find("domain") or sel:find("dismantle") then
            base, texture = Color3.fromRGB(225, 24, 78), "91428889211539"
        elseif sel:find("venom") or sel:find("toxic") or sel:find("serpent")
            or sel:find("biohazard") or sel:find("dragon") or sel:find("kraken")
            or sel:find("tentacle") or sel:find("nature") or sel:find("desert")
            or sel:find("sand") then
            base, texture = Color3.fromRGB(70, 235, 120), "91428889211539"
        elseif sel:find("candy") or sel:find("cane") or sel:find("gift")
            or sel:find("present") or sel:find("thanksgiving") or sel:find("bee")
            or sel:find("gourmet") or sel:find("meal") or sel:find("monkey")
            or sel:find("casket") or sel:find("hallowen") or sel:find("halloween") then
            base, texture = Color3.fromRGB(255, 150, 40), "5366671365"
        elseif sel:find("star") or sel:find("astral") or sel:find("stardust")
            or sel:find("northern") or sel:find("aurora") or sel:find("celestial")
            or sel:find("nebula") or sel:find("cosmic") or sel:find("space")
            or sel:find("hydrosphere") or sel:find("reconstruction")
            or sel:find("rebinding") or sel:find("defrag") or sel:find("mirror") then
            base, texture = Color3.fromRGB(130, 90, 255), "120733349948660"
        end
        local hash = killEffectHash(sel)
        local hue, sat, val = Color3.toHSV(base)
        local shifted = (hue + ((hash % 51) - 25) / 250) % 1
        local color = Color3.fromHSV(shifted, math.clamp(sat * (0.85 + (hash % 31) / 100), 0.5, 1),
            math.clamp(val * (0.85 + (hash % 17) / 100), 0.6, 1))
        local alt = Color3.fromHSV((hue + 0.07 + (hash % 31) / 200) % 1,
            math.clamp(sat * 1.05, 0.45, 1), 1)
        return color, alt, texture, hash
    end
    local function normalizeEffectKey(s)
        return (string.lower(tostring(s or "")):gsub("[^%w]", ""))
    end
    local function findEffectFunction(root, key, depth, seen)
        if type(root) ~= "table" or depth > 2 or seen[root] then return nil end
        seen[root] = true
        for k, v in pairs(root) do
            if type(v) == "function" and type(k) == "string" and normalizeEffectKey(k) == key then
                return v
            end
        end
        for _, v in pairs(root) do
            if type(v) == "table" then
                local found = findEffectFunction(v, key, depth + 1, seen)
                if found then return found end
            end
        end
        return nil
    end
    local function playGameKillEffect(targetChar, hrp, name)
        if not KillEffectsModule or type(KillEffectsModule) ~= "table" then return false end
        local key = normalizeEffectKey(name)
        if key == "" then return false end
        local okFind, fn = pcall(findEffectFunction, KillEffectsModule, key, 0, {})
        if not okFind or type(fn) ~= "function" then return false end
        if pcall(fn, targetChar, hrp) then return true end
        if pcall(fn, targetChar) then return true end
        return false
    end
    local function PlayKillEffectSafe(targetChar, isDeath, force)
        if not targetChar then return end
        if not SelectedKillEffect then return end
        if not force and not PlayEffectOnDeath then return end
        if isDeath then
            if DeathFxGuard.kill[targetChar] then return end
            DeathFxGuard.kill[targetChar] = true
        end
        local hrp = targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChildWhichIsA("BasePart")
        if not hrp then return end
        local effectName = SelectedKillEffect
        if not KillEffectsModule and not killModuleLoading then loadKillEffectsModule() end
        local playedByGame = playGameKillEffect(targetChar, hrp, effectName)
        if playedByGame then return end
        task.spawn(function()
            if not running or stopped then return end
            local pos = hrp.Position
            local color, alt, texture, hash = killFallbackStyle(effectName)
            local fxFolder = Instance.new("Folder")
            fxFolder.Name = "BysterExtraKillFX"
            fxFolder.Parent = workspace
            local sphereSize = 1.6 + (hash % 9) / 5
            local effectSphere = Instance.new("Part")
            effectSphere.Shape = Enum.PartType.Ball
            effectSphere.Size = Vector3.new(sphereSize, sphereSize, sphereSize)
            effectSphere.CFrame = CFrame.new(pos)
            effectSphere.Anchored = true
            effectSphere.CanCollide = false
            effectSphere.Material = (hash % 2 == 0) and Enum.Material.Neon or Enum.Material.ForceField
            effectSphere.Color = color
            effectSphere.Transparency = 0.2
            effectSphere.Parent = fxFolder
            local emitter = Instance.new("ParticleEmitter")
            emitter.Texture = "rbxassetid://" .. texture
            emitter.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, color),
                ColorSequenceKeypoint.new(0.5, alt),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
            })
            local baseSize = 1.2 + (hash % 11) / 10
            emitter.Size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, baseSize),
                NumberSequenceKeypoint.new(0.45, baseSize * 2.4),
                NumberSequenceKeypoint.new(1, 0),
            })
            emitter.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.7, 0.25),
                NumberSequenceKeypoint.new(1, 1),
            })
            emitter.LightEmission = 1
            emitter.LightInfluence = 0
            emitter.Speed = NumberRange.new(4 + (hash % 8), 11 + (hash % 12))
            emitter.SpreadAngle = Vector2.new(180, 180)
            emitter.Lifetime = NumberRange.new(0.7 + (hash % 7) / 20, 1.1 + (hash % 9) / 20)
            emitter.RotSpeed = NumberRange.new(-120, 120)
            emitter.Rotation = NumberRange.new(0, 360)
            emitter.Rate = 0
            emitter.Parent = effectSphere
            emitter:Emit(32 + (hash % 36))
            local rings = {}
            local ringCount = 1 + (hash % 3)
            for i = 1, ringCount do
                local ring = Instance.new("Part")
                ring.Name = "BysterExtraKillRing"
                ring.Shape = Enum.PartType.Cylinder
                ring.Size = Vector3.new(0.35, 2 + i, 2 + i)
                ring.CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(i * 37 + (hash % 60)), math.rad(i * 73), math.rad(90))
                ring.Anchored = true
                ring.CanCollide = false
                ring.Material = Enum.Material.Neon
                ring.Color = (i % 2 == 0) and alt or color
                ring.Transparency = 0.25
                ring.Parent = fxFolder
                rings[i] = ring
            end
            local snd = Instance.new("Sound")
            snd.SoundId = "rbxassetid://138186576"
            snd.Volume = 1
            snd.PlaybackSpeed = 0.75 + (hash % 80) / 100
            snd.Parent = effectSphere
            pcall(function() snd:Play() end)
            local tweenService = game:GetService("TweenService")
            pcall(function()
                local grow = 14 + (hash % 9)
                tweenService:Create(effectSphere, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = Vector3.new(grow, grow, grow),
                    Transparency = 1
                }):Play()
                for i, ring in ipairs(rings) do
                    local ringLen = 15 + i * 6 + (hash % 8)
                    tweenService:Create(ring, TweenInfo.new(0.55 + i * 0.12, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                        Size = Vector3.new(0.2, ringLen, ringLen),
                        Transparency = 1
                    }):Play()
                end
            end)
            task.delay(1.8, function()
                pcall(function() fxFolder:Destroy() end)
            end)
        end)
    end
    local function SpawnCustomC4(pos, c4Name)
        local eff = c4Name or SelectedC4Effect
        if not eff then return end
        local data = C4_DATA[eff]
        if not data then return end
        local sound = Instance.new("Sound")
        sound.Name = "BysterExtraC4Sound"
        ownedFx[sound] = true
        sound.SoundId = "rbxassetid://9114223180"
        sound.Volume = 2.0
        sound.Parent = workspace
        sound:Play()
        Debris:AddItem(sound, 4)
        local att = Instance.new("Attachment")
        att.Name = "BysterExtraC4Attachment"
        ownedFx[att] = true
        att.WorldPosition = pos
        att.Parent = workspace.Terrain
        local emitter = Instance.new("ParticleEmitter")
        emitter.Texture = "rbxassetid://" .. data.id
        emitter.Color = ColorSequence.new(data.color)
        emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(0.4, 8), NumberSequenceKeypoint.new(1, 0)})
        emitter.Transparency = NumberSequence.new(0)
        emitter.LightInfluence = 0
        emitter.LightEmission = 1
        emitter.Lifetime = NumberRange.new(1.2, 2.0)
        emitter.Speed = NumberRange.new(12, 25)
        emitter.SpreadAngle = Vector2.new(360, 360)
        emitter.ZOffset = 0.6
        emitter.Parent = att
        local shockwave = Instance.new("Part")
        shockwave.Name = "BysterExtraC4Ring"
        ownedFx[shockwave] = true
        shockwave.Anchored = true
        shockwave.CanCollide = false
        shockwave.Shape = Enum.PartType.Ball
        shockwave.Size = Vector3.new(1, 1, 1)
        shockwave.Material = Enum.Material.Neon
        shockwave.Color = data.color
        shockwave.Transparency = 0
        shockwave.CFrame = CFrame.new(pos)
        shockwave.Parent = workspace
        TweenService:Create(shockwave, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
            Size = Vector3.new(30, 30, 30),
            Transparency = 1
        }):Play()
        emitter:Emit(80)
        Debris:AddItem(shockwave, 0.55)
        Debris:AddItem(att, 3.5)
    end
    local api = {}
    local connections, watchedCharacters, watchedC4, watchedRemotes = {}, setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
    local function connect(signal, callback)
        local c = signal:Connect(callback)
        connections[c] = true
        return c
    end
    local lastExplosionAt, lastExplosionPos = 0, Vector3.new(0, -99999, 0)
    local recentCharges, c4Connections = {}, {}
    local c4Generation = 0
    local function connectC4(signal, callback)
        local connection = connect(signal, callback)
        c4Connections[connection] = true
        return connection
    end
    local function stopC4Observers()
        c4Generation = c4Generation + 1
        for connection in pairs(c4Connections) do
            pcall(function() connection:Disconnect() end)
            connections[connection] = nil
        end
        table.clear(c4Connections)
        table.clear(watchedC4)
        table.clear(watchedRemotes)
        table.clear(recentCharges)
    end
    local function rememberCharge(pos)
        if not pos then return end
        table.insert(recentCharges, {pos=pos, time=tick()})
        while #recentCharges > 32 do table.remove(recentCharges, 1) end
    end
    local function nearCharge(pos)
        if not pos then return false end
        for i = #recentCharges, 1, -1 do
            local entry = recentCharges[i]
            if tick() - entry.time > 2 then table.remove(recentCharges, i)
            elseif (pos - entry.pos).Magnitude <= 20 then return true end
        end
        for obj, known in pairs(watchedC4) do
            local current = known
            pcall(function()
                if obj.Parent then current = obj:IsA("BasePart") and obj.Position or obj:GetPivot().Position end
            end)
            if typeof(current) == "Vector3" and (pos - current).Magnitude <= 20 then return true end
        end
        return false
    end
    local function triggerExplosion(pos, allowDeath)
        if not running or stopped or not SelectedC4Effect or typeof(pos) ~= "Vector3" then return end
        if not allowDeath and IsDeathExplosionNear(pos) then return end
        if tick() - lastExplosionAt < 0.75 and (pos - lastExplosionPos).Magnitude < 10 then return end
        lastExplosionAt, lastExplosionPos = tick(), pos
        pcall(SpawnCustomC4, pos, SelectedC4Effect)
    end
    local function watchCharacter(char, isSelf)
        if not char or watchedCharacters[char] then return end
        watchedCharacters[char] = true
        task.spawn(function()
            local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
            if not running or stopped or not hum then return end
            local deathConnection
            deathConnection = connect(hum.Died, function()
                if deathConnection then deathConnection:Disconnect(); connections[deathConnection] = nil end
                if not running or stopped then return end
                local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart")
                local pos = root and root.Position
                MarkDeathPoint(pos, isSelf)
                if PlayEffectOnDeath and ((isSelf and FxForSelf) or (not isSelf and FxForOthers)) then
                    PlayKillEffectSafe(char, true)
                end
                if isSelf and C4OnMyDeath and SelectedC4Effect then triggerExplosion(pos, true) end
            end)
        end)
    end
    local function watchPlayer(player)
        if player.Character then watchCharacter(player.Character, player == LP) end
        connect(player.CharacterAdded, function(char) watchCharacter(char, player == LP) end)
    end
    for _, player in ipairs(Players:GetPlayers()) do watchPlayer(player) end
    connect(Players.PlayerAdded, watchPlayer)
    local function watchCharge(obj)
        if not SelectedC4Effect or watchedC4[obj] or ownedFx[obj] then return end
        if not obj:IsA("BasePart") and not obj:IsA("Model") and not obj:IsA("Tool") then return end
        local name = obj.Name:lower()
        if not (name:find("c4", 1, true) or name:find("charge", 1, true)
            or name:find("bomb", 1, true) or name:find("explosive", 1, true)) then return end
        local lastPos
        pcall(function() lastPos = obj:IsA("BasePart") and obj.Position or obj:GetPivot().Position end)
        if typeof(lastPos) ~= "Vector3" then return end
        watchedC4[obj] = lastPos
        local chargeConnection
        local current = c4Generation
        chargeConnection = connectC4(obj.AncestryChanged, function(_, parent)
            if parent == nil then
                if chargeConnection then
                    chargeConnection:Disconnect()
                    connections[chargeConnection] = nil
                    c4Connections[chargeConnection] = nil
                end
                if current ~= c4Generation or not running or stopped or not SelectedC4Effect then watchedC4[obj] = nil; return end
                local pos = watchedC4[obj] or lastPos
                pcall(function() pos = obj:IsA("BasePart") and obj.Position or obj:GetPivot().Position end)
                watchedC4[obj] = nil
                rememberCharge(pos)
                task.delay(0.05, function() triggerExplosion(pos) end)
            end
        end)
    end
    local function watchRemote(remote)
        if watchedRemotes[remote] or not remote:IsA("RemoteEvent") then return end
        local name = remote.Name:lower()
        if not (name:find("expl", 1, true) or name:find("c4", 1, true)
            or name:find("bomb", 1, true) or name:find("detonat", 1, true)) then return end
        watchedRemotes[remote] = true
        local explicit = name:find("c4", 1, true) or name:find("bomb", 1, true) or name:find("detonat", 1, true)
        local current = c4Generation
        connectC4(remote.OnClientEvent, function(...)
            if current ~= c4Generation or not running or stopped or not SelectedC4Effect then return end
            for _, arg in ipairs({...}) do
                local pos = typeof(arg) == "Vector3" and arg or typeof(arg) == "CFrame" and arg.Position or nil
                if pos and (explicit or nearCharge(pos)) then
                    if explicit then rememberCharge(pos) end
                    triggerExplosion(pos)
                    break
                end
            end
        end)
    end
    local function onC4WorkspaceAdded(obj)
        if not running or stopped or not SelectedC4Effect or ownedFx[obj] then return end
        if not obj:IsA("Explosion") and not obj:IsA("Sound") and not obj:IsA("BasePart")
            and not obj:IsA("Model") and not obj:IsA("Tool") then return end
        local current = c4Generation
        task.defer(function()
            if current ~= c4Generation or not running or stopped or not SelectedC4Effect
                or ownedFx[obj] or not obj.Parent then return end
            if obj:IsA("Explosion") then
                local pos = obj.Position
                if not IsDeathExplosionNear(pos) and nearCharge(pos) then
                    pcall(function() obj.Visible = false end)
                    triggerExplosion(pos)
                end
            elseif obj:IsA("Sound") then
                local name = obj.Name:lower()
                if name:find("expl", 1, true) or name:find("boom", 1, true)
                    or name:find("detonat", 1, true) or name:find("c4", 1, true) then
                    local pos
                    local parent = obj.Parent
                    pcall(function()
                        if parent:IsA("BasePart") then pos = parent.Position
                        elseif parent:IsA("Attachment") then pos = parent.WorldPosition
                        elseif parent:IsA("Model") then pos = parent:GetPivot().Position end
                    end)
                    local explicit = name:find("c4", 1, true) or name:find("bomb", 1, true)
                    if pos and not IsDeathExplosionNear(pos) and (explicit or nearCharge(pos)) then
                        if explicit then rememberCharge(pos) end
                        triggerExplosion(pos)
                    end
                end
            else
                watchCharge(obj)
            end
        end)
    end
    local function startC4Observers()
        c4Generation = c4Generation + 1
        local current = c4Generation
        connectC4(workspace.DescendantAdded, onC4WorkspaceAdded)
        connectC4(ReplicatedStorage.DescendantAdded, function(obj)
            if not obj:IsA("RemoteEvent") then return end
            task.defer(function()
                if current == c4Generation and running and not stopped and SelectedC4Effect and obj.Parent then
                    watchRemote(obj)
                end
            end)
        end)
        task.spawn(function()
            for index, obj in walkDescendants(workspace) do
                if current ~= c4Generation or not running or stopped or not SelectedC4Effect then return end
                if obj.Parent and obj:IsDescendantOf(workspace) then watchCharge(obj) end
                if index % 500 == 0 then task.wait() end
            end
        end)
        task.spawn(function()
            for index, obj in walkDescendants(ReplicatedStorage) do
                if current ~= c4Generation or not running or stopped or not SelectedC4Effect then return end
                if obj.Parent and obj:IsDescendantOf(ReplicatedStorage) then watchRemote(obj) end
                if index % 500 == 0 then task.wait() end
            end
        end)
    end
    function api.Names(source)
        local out = {"None"}
        if source == "Kill" then
            for _, name in ipairs(ALL_KILL_EFFECTS) do table.insert(out, name) end
        else
            local names = {}
            for name in pairs(C4_DATA) do table.insert(names, name) end
            table.sort(names)
            for _, name in ipairs(names) do table.insert(out, name) end
        end
        return out
    end
    function api.SetKill(name)
        SelectedKillEffect = name ~= "None" and name or nil
        if SelectedKillEffect then loadKillEffectsModule() end
    end
    function api.SetC4(name)
        local wasActive = SelectedC4Effect ~= nil
        SelectedC4Effect = name ~= "None" and name or nil
        if SelectedC4Effect and not wasActive then
            startC4Observers()
        elseif not SelectedC4Effect and wasActive then
            stopC4Observers()
        end
    end
    function api.SetMaster(on) PlayEffectOnDeath = on and true or false end
    function api.SetSelf(on) FxForSelf = on and true or false end
    function api.SetOthers(on) FxForOthers = on and true or false end
    function api.SetC4OnDeath(on) C4OnMyDeath = on and true or false end
    function api.TestKill()
        if SelectedKillEffect and LP.Character then PlayKillEffectSafe(LP.Character, false, true) end
    end
    function api.TestC4()
        local char = LP.Character
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChildWhichIsA("BasePart"))
        if root and SelectedC4Effect then pcall(SpawnCustomC4, root.Position + root.CFrame.LookVector * 6, SelectedC4Effect) end
    end
    function api.Cleanup()
        running = false
        SelectedKillEffect, SelectedC4Effect = nil, nil
        PlayEffectOnDeath, FxForSelf, FxForOthers, C4OnMyDeath = false, false, false, false
        stopC4Observers()
        for c in pairs(connections) do pcall(function() c:Disconnect() end) end
        table.clear(connections)
        for obj in pairs(ownedFx) do pcall(function() obj:Destroy() end) end
        table.clear(ownedFx)
        for _, child in ipairs(workspace:GetChildren()) do
            if child.Name == "BysterExtraKillFX" then pcall(function() child:Destroy() end) end
        end
    end
    return api
end
-- ---- Particle Aura (own module API) ----
local Aura = (function()
    local auraActive = false
    local auraColor = Color3.fromRGB(255, 255, 255)
    local particle_aura = nil
    local particles = {}
    local particle_aura_connection = nil
    local particle_auras = {}
    local particle_aura_loading = {}
    local selected = "angel"
    local ids = {
        starlight = "134645216613107",
        heavenly = "139300897520961",
        ribbon = "132069507632161",
        sakura = "81755778619404",
        angel = "97658130917593",
        wind = "80694081850877",
        flow = "119913533725648",
        star = "73754563740680",
    }
    local names = { "starlight", "heavenly", "ribbon", "sakura", "angel", "wind", "flow", "star" }
    local PART_NAMES = {
        "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg",
        "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "HumanoidRootPart",
    }
    local function getParts()
        local char = LP.Character
        if not char then return nil end
        local parts = {}
        for _, name in ipairs(PART_NAMES) do
            parts[name] = char:FindFirstChild(name)
        end
        return parts
    end
    local function clearAura()
        for i = 1, #particles do
            pcall(function() particles[i]:Destroy() end)
            particles[i] = nil
        end
    end
    local function doAura()
        if not auraActive then return end
        clearAura()
        local parts = getParts()
        if not parts or not parts.HumanoidRootPart then return end
        if not particle_aura then return end
        local cloned = particle_aura:Clone()
        local children = cloned:GetChildren()
        for i = 1, #children do
            local part = children[i]
            local localPart = parts[part.Name]
            if localPart then
                local sub = part:GetChildren()
                for j = 1, #sub do
                    local child = sub[j]
                    pcall(function()
                        child.Name = "\0\0"
                        child.Parent = localPart
                    end)
                    particles[#particles + 1] = child
                end
            else
                pcall(function() part:Destroy() end)
            end
        end
        pcall(function() cloned:Destroy() end)
    end
    local function applyColor(colorValue)
        local color = ColorSequence.new(colorValue)
        local function paint(obj)
            local cls = obj.ClassName
            if cls == "PointLight" then
                pcall(function() obj.Color = colorValue end)
            elseif cls == "PointLight" or cls == "ParticleEmitter" or cls == "Beam" or cls == "Trail" then
                pcall(function() obj.Color = color end)
            end
            local ok, desc = pcall(function() return obj:GetDescendants() end)
            if ok and desc then
                for i = 1, #desc do
                    local d = desc[i]
                    local c2 = d.ClassName
                    if c2 == "PointLight" then
                        pcall(function() d.Color = colorValue end)
                    elseif c2 == "ParticleEmitter" or c2 == "Beam" or c2 == "Trail" then
                        pcall(function() d.Color = color end)
                    end
                end
            end
        end
        for _, folder in pairs(particle_auras) do
            if folder and type(folder) ~= "string" then paint(folder) end
        end
        for i = 1, #particles do
            if particles[i] then paint(particles[i]) end
        end
    end
    local function request(name)
        if not auraActive or stopped then return end
        local cached = particle_auras[name]
        if cached then
            particle_aura = cached
            applyColor(auraColor)
            pcall(doAura)
            return
        end
        if particle_aura_loading[name] then return end
        particle_aura_loading[name] = true
        task.spawn(function()
            local ok, asset = pcall(function()
                local id = ids[name]
                if id then
                    local objs = game:GetObjects("rbxassetid://" .. id)
                    return objs and objs[1]
                end
                return nil
            end)
            particle_aura_loading[name] = nil
            if not ok or not asset then return end
            if stopped then pcall(function() asset:Destroy() end); return end
            particle_auras[name] = asset
            if auraActive and selected == name then
                particle_aura = asset
                applyColor(auraColor)
                pcall(doAura)
            end
        end)
    end
    local function setEnabled(on)
        auraActive = on and true or false
        clearAura()
        if particle_aura_connection then
            pcall(function() particle_aura_connection:Disconnect() end)
            particle_aura_connection = nil
        end
        if auraActive then
            particle_aura_connection = LP.CharacterAdded:Connect(function()
                if auraActive then task.spawn(doAura) end
            end)
            request(selected)
        end
    end
    local function setParticle(name)
        if type(name) ~= "string" or name == "" then return end
        selected = name
        particle_aura = particle_auras[name]
        if auraActive then
            clearAura()
            request(name)
        end
    end
    local function setColor(c)
        auraColor = c or Color3.fromRGB(255, 255, 255)
        applyColor(auraColor)
    end
    local function cleanup()
        auraActive = false
        clearAura()
        if particle_aura_connection then
            pcall(function() particle_aura_connection:Disconnect() end)
            particle_aura_connection = nil
        end
        for name, asset in pairs(particle_auras) do
            pcall(function() asset:Destroy() end)
            particle_auras[name] = nil
        end
        particle_aura = nil
    end
    return { setEnabled = setEnabled, setParticle = setParticle, setColor = setColor, cleanup = cleanup,
        names = names }
end)()

local Objects = SetupSCPObjectCosmetics()
local Back = SetupBackCosmetics()
local Fx = SetupExtraFx()
local objCageList = Objects.Names(Objects.Cage)
local objCrateList = Objects.Names(Objects.Crate)
local objBagList = Objects.Names(Objects.Bag)
local backList = { "None" }
for _, name in ipairs(Back.Names()) do backList[#backList + 1] = name end
local killFxList = Fx.Names("Kill")
local c4FxList = Fx.Names("C4")
local auraColorList = { "White", "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink", "Gold" }
local auraColors = {
    White = Color3.fromRGB(255, 255, 255),
    Red = Color3.fromRGB(255, 70, 70),
    Orange = Color3.fromRGB(255, 140, 50),
    Yellow = Color3.fromRGB(255, 230, 80),
    Green = Color3.fromRGB(90, 255, 120),
    Cyan = Color3.fromRGB(90, 235, 255),
    Blue = Color3.fromRGB(90, 140, 255),
    Purple = Color3.fromRGB(190, 100, 255),
    Pink = Color3.fromRGB(255, 130, 210),
    Gold = Color3.fromRGB(255, 205, 90),
}
local lastObjCage, lastObjCrate, lastObjBag = nil, nil, nil
local function syncObjectSkins(cage, crate, bag)
    cage = tostring(cage or "Default")
    crate = tostring(crate or "Default")
    bag = tostring(bag or "Default")
    if cage ~= lastObjCage then
        lastObjCage = cage
        Objects.Set("Cage", cage)
    end
    if crate ~= lastObjCrate then
        lastObjCrate = crate
        Objects.Set("Crate", crate)
    end
    if bag ~= lastObjBag then
        lastObjBag = bag
        Objects.Set("Bag", bag)
    end
end
local lastBackHair, lastBackClothes = nil, nil
local function setBackOptions(hideHair, hideClothes)
    hideHair = hideHair and true or false
    hideClothes = hideClothes and true or false
    if hideHair ~= lastBackHair then
        lastBackHair = hideHair
        Back.SetHair(hideHair)
    end
    if hideClothes ~= lastBackClothes then
        lastBackClothes = hideClothes
        Back.SetClothes(hideClothes)
    end
end
local lastBack, lastKill, lastKillMaster, lastKillSelf, lastKillOthers = nil, nil, nil, nil, nil
local lastC4, lastC4Death = nil, nil
local lastAuraEnabled, lastAuraParticle, lastAuraColor = nil, nil, nil
local function applyCosmetics(st)
    if not st then return end
    syncObjectSkins(st.cageSkin, st.crateSkin, st.bagSkin)
    local back = tostring(st.backItem or "None")
    if back ~= lastBack then
        lastBack = back
        Back.Select(back ~= "None" and { back } or {})
    end
    setBackOptions(st.backHideHair, st.backHideClothes)
    local kill = tostring(st.killEffect or "None")
    if kill ~= lastKill then
        lastKill = kill
        Fx.SetKill(kill)
    end
    local km = st.killFxMaster and true or false
    if km ~= lastKillMaster then lastKillMaster = km; Fx.SetMaster(km) end
    local ks = st.killFxSelf and true or false
    if ks ~= lastKillSelf then lastKillSelf = ks; Fx.SetSelf(ks) end
    local ko = st.killFxOthers and true or false
    if ko ~= lastKillOthers then lastKillOthers = ko; Fx.SetOthers(ko) end
    local c4 = tostring(st.c4Effect or "None")
    if c4 ~= lastC4 then lastC4 = c4; Fx.SetC4(c4) end
    local cd = st.c4OnDeath and true or false
    if cd ~= lastC4Death then lastC4Death = cd; Fx.SetC4OnDeath(cd) end
    local particle = tostring(st.auraParticle or "angel")
    if particle ~= lastAuraParticle then lastAuraParticle = particle; Aura.setParticle(particle) end
    local auraOn = st.auraEnabled and true or false
    if auraOn ~= lastAuraEnabled then lastAuraEnabled = auraOn; Aura.setEnabled(auraOn) end
    local colorName = tostring(st.auraColor or "White")
    if colorName ~= lastAuraColor then
        lastAuraColor = colorName
        Aura.setColor(auraColors[colorName] or auraColors.White)
    end
end
local function cleanup()
    pcall(function() Objects.Cleanup() end)
    pcall(function() Back.Cleanup() end)
    pcall(function() Fx.Cleanup() end)
    pcall(function() Aura.cleanup() end)
end
return {
    applyState = applyCosmetics,
    cleanup = cleanup,
    cageList = objCageList,
    crateList = objCrateList,
    bagList = objBagList,
    backList = backList,
    killFxList = killFxList,
    c4FxList = c4FxList,
    auraList = Aura.names,
    auraColorList = auraColorList,
    wearCustom = function(id, anim) Back.WearCustom(id, anim) end,
    rotateBack = function() Back.Rotate() end,
    clearBack = function()
        Back.Clear()
        lastBack, lastBackHair, lastBackClothes = nil, nil, nil
    end,
    testKill = function() Fx.TestKill() end,
    testC4 = function() Fx.TestC4() end,
}
end)
if okBuild and type(built) == "table" then return built end
add("COSMETICS", "init failed: " .. tostring(built), true)
local function noop() end
return { applyState = noop, cleanup = noop, cageList = { "Default" }, crateList = { "Default" }, bagList = { "Default" }, backList = { "None" }, killFxList = { "None" }, c4FxList = { "None" }, auraList = { "angel" }, auraColorList = { "White" }, wearCustom = noop, rotateBack = noop, clearBack = noop, testKill = noop, testC4 = noop }
end)()

--==============================================================
-- BysterHub HUD (visuals-only overlay, merged and rebranded).
-- Own ScreenGui, widgets and RightShift settings window; state is driven
-- from the main Byster Hub menu via applyState.
-- Smooth/soft pass: TweenService animator with per-object tween map,
-- soft entrance, animated ArrayList/active rows, KillFeed growth, hp lerp,
-- animated settings panel + toggles + theme transitions.
--==============================================================
local HUD = (function()
local okBuild, built = pcall(function()
-- BysterHub HUD (Visuals Only) for Roblox Luau Executors
-- Toggle Menu & Drag Mode: RightShift

local TextService = game:GetService("TextService")
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer

-- One font family (Gotham) at three text sizes: title / body / small.
local FONT_MAIN = Enum.Font.GothamBold
local S_TITLE, S_BODY, S_SMALL = 16, 12, 10

local function getGuiParent()
	local ok, parent = pcall(function()
		return (gethui and gethui()) or CoreGui
	end)
	if ok and parent then
		return parent
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local GuiParent = getGuiParent()

local GUI_NAME = "BysterHubHUD_Visuals"
local existing = GuiParent:FindFirstChild(GUI_NAME)
if existing then
	existing:Destroy()
end

-- Color themes (muted/pastel variants are produced in gradient builders).
local Themes = {
	{
		name = "BysterHub",
		dark = Color3.fromRGB(110, 48, 215),
		mid = Color3.fromRGB(156, 86, 255),
		light = Color3.fromRGB(214, 178, 255),
	},
	{
		name = "Ocean",
		dark = Color3.fromRGB(25, 95, 220),
		mid = Color3.fromRGB(56, 165, 255),
		light = Color3.fromRGB(165, 225, 255),
	},
	{
		name = "Crimson",
		dark = Color3.fromRGB(185, 28, 55),
		mid = Color3.fromRGB(245, 66, 96),
		light = Color3.fromRGB(255, 165, 180),
	},
	{
		name = "Emerald",
		dark = Color3.fromRGB(20, 150, 95),
		mid = Color3.fromRGB(48, 215, 140),
		light = Color3.fromRGB(165, 255, 210),
	},
	{
		name = "Sunset",
		dark = Color3.fromRGB(215, 85, 30),
		mid = Color3.fromRGB(255, 145, 55),
		light = Color3.fromRGB(255, 215, 155),
	},
	{
		name = "Sakura",
		dark = Color3.fromRGB(195, 55, 145),
		mid = Color3.fromRGB(255, 110, 200),
		light = Color3.fromRGB(255, 195, 235),
	},
}

local Config = {
	MenuKey = Enum.KeyCode.F7,
	UID = "1",
	ClientName = "BysterHub",
	GradientSpeed = 1.6,
	AnimateGradients = true,
	MasterEnabled = true,
	ThemeIndex = 1,
	Motion = true,
	Widgets = {
		Watermark = false,
		ArrayList = true,
		Keybinds = true,
		KillFeed = true,
		TargetHUD = true,
		Keystrokes = true,
	},
	Colors = {
		PurpleDark = Themes[1].dark,
		PurpleMid = Themes[1].mid,
		PurpleLight = Themes[1].light,
		White = Color3.fromRGB(255, 255, 255),
		CardBg = Color3.fromRGB(18, 13, 24),
	},
	Icons = {
		Atom = {
			file = "BysterHubHUD_Assets/atom.png",
			url = "https://icons.rest/api/icon?name=atom&color=5B21B6&size=128",
			fallback = "⚛",
		},
		Swords = {
			file = "BysterHubHUD_Assets/swords.png",
			url = "https://icons.rest/api/icon?name=swords&color=FFFFFF&size=128",
			fallback = "⚔",
		},
		Hand = {
			file = "BysterHubHUD_Assets/hand.png",
			url = "https://icons.rest/api/icon?name=pointer&color=FFFFFF&size=128",
			fallback = "👆",
		},
	},
}

-- Real BysterHub function list driving the ArrayList: only functions that
-- are actually enabled in `state` are shown.
local ACTIVE_MODULES = {
	{ "silent", "Silent Aim" }, { "autoReload", "Auto Reload" },
	{ "fling", "Fling" }, { "flingV2", "Fling V2" },
	{ "speedHack", "Speedhack" }, { "antiSlowdown", "Anti-Slowdown" },
	{ "speedOn", "Walkspeed" }, { "noclip", "Noclip" }, { "fly", "Fly" },
	{ "antiAfk", "Anti AFK" }, { "spoof", "Humanoid Spoof" },
	{ "esp", "Sakura ESP" }, { "boxes", "Boxes" }, { "tracers", "Tracers" },
	{ "team", "Team Labels" }, { "flower", "Sakura Flower" },
	{ "chams", "Chams" }, { "chamsWalls", "Chams Walls" },
	{ "fullbright", "Fullbright" }, { "noFog", "No Fog" },
	{ "scpEsp", "SCP ESP" }, { "scpEspNames", "SCP Names" },
	{ "weaponSkin", "Weapon Skin" }, { "weaponTintOn", "Weapon Tint" },
	{ "weaponRainbow", "Rainbow" }, { "antiNameTag", "Anti NameTag" },
	{ "fallReducer", "Fall Reducer" }, { "autoBuy", "Auto Buy" },
	{ "autoHatch", "Auto Hatch" }, { "interactHack", "Interact Hack" },
	{ "interactPrompt", "Interact Prompts" }, { "killFxMaster", "Kill FX" },
	{ "c4OnDeath", "C4 On Death" }, { "auraEnabled", "Particle Aura" },
	{ "backHideHair", "Hide Hair" }, { "backHideClothes", "Hide Clothes" },
}

local Connections = {}
local AnimatedGradients = {}
local ThemeListeners = {}
local DraggableWidgets = {}
local MenuOpen = false

local function trackConnection(conn)
	table.insert(Connections, conn)
	return conn
end

-- ------------------------------------------------------------
-- Animation core: one active tween per object, TweenService based.
-- ------------------------------------------------------------
local EASE_STYLE = {
	Back = Enum.EasingStyle.Back,
	Quart = Enum.EasingStyle.Quart,
	Sine = Enum.EasingStyle.Sine,
	Quad = Enum.EasingStyle.Quad,
	Linear = Enum.EasingStyle.Linear,
}
local EASE_DIR = {
	In = Enum.EasingDirection.In,
	Out = Enum.EasingDirection.Out,
	InOut = Enum.EasingDirection.InOut,
}
local activeTweens = setmetatable({}, { __mode = "k" })

local function stopAnim(obj)
	local prev = activeTweens[obj]
	if prev then
		activeTweens[obj] = nil
		pcall(function() prev:Cancel() end)
	end
end

local function animate(obj, duration, props, style, dir)
	if not obj then return nil end
	stopAnim(obj)
	local seconds = duration or 0.2
	if not Config.Motion then seconds = 0 end
	local tween = TweenService:Create(
		obj,
		TweenInfo.new(
			seconds,
			EASE_STYLE[style or "Quart"] or Enum.EasingStyle.Quart,
			EASE_DIR[dir or "Out"] or Enum.EasingDirection.Out
		),
		props
	)
	activeTweens[obj] = tween
	tween:Play()
	return tween
end

local function mix(a, b, t)
	return a:Lerp(b, math.clamp(t, 0, 1))
end

-- ------------------------------------------------------------
-- Theme transition through tweened Color3Value channels.
-- ------------------------------------------------------------
local themeDarkValue = Instance.new("Color3Value")
local themeMidValue = Instance.new("Color3Value")
local themeLightValue = Instance.new("Color3Value")
themeDarkValue.Value = Themes[1].dark
themeMidValue.Value = Themes[1].mid
themeLightValue.Value = Themes[1].light

local currentTheme = {
	name = Themes[1].name,
	dark = Themes[1].dark,
	mid = Themes[1].mid,
	light = Themes[1].light,
}
local restyleActiveRows

local function softGradient(t)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(t.dark, Color3.fromRGB(18, 16, 28), 0.35)),
		ColorSequenceKeypoint.new(0.55, mix(t.mid, Color3.fromRGB(24, 20, 38), 0.42)),
		ColorSequenceKeypoint.new(1, mix(t.light, Color3.fromRGB(32, 28, 46), 0.62)),
	})
end

local function darkGradient(t)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(t.dark, Color3.fromRGB(18, 16, 28), 0.40)),
		ColorSequenceKeypoint.new(0.55, mix(t.mid, Color3.fromRGB(24, 20, 36), 0.48)),
		ColorSequenceKeypoint.new(1, mix(t.dark, Color3.fromRGB(15, 15, 25), 0.58)),
	})
end

local function applyThemeVisuals(t)
	Config.Colors.PurpleDark = t.dark
	Config.Colors.PurpleMid = t.mid
	Config.Colors.PurpleLight = t.light
	for _, fn in ipairs(ThemeListeners) do
		fn(t)
	end
	if restyleActiveRows then
		restyleActiveRows(t)
	end
end

local function syncThemeFromValues()
	local t = {
		name = Themes[Config.ThemeIndex] and Themes[Config.ThemeIndex].name or Themes[1].name,
		dark = themeDarkValue.Value,
		mid = themeMidValue.Value,
		light = themeLightValue.Value,
	}
	currentTheme = t
	applyThemeVisuals(t)
end

-- All three channels tween together; the light channel drives the synced apply.
trackConnection(themeLightValue:GetPropertyChangedSignal("Value"):Connect(syncThemeFromValues))

local function measureTextWidth(text, textSize)
	local ok, size = pcall(function()
		return TextService:GetTextSize(text, textSize, FONT_MAIN, Vector2.new(400, 40))
	end)
	if ok and size then
		return size.X
	end
	return #tostring(text) * textSize * 0.62
end

local function loadExternalIcon(iconDef)
	local canAsset = typeof(getcustomasset) == "function"
		and typeof(writefile) == "function"
		and typeof(isfile) == "function"
		and typeof(makefolder) == "function"
		and typeof(isfolder) == "function"

	if not canAsset then
		return nil
	end

	local ok, assetId = pcall(function()
		if not isfolder("BysterHubHUD_Assets") then
			makefolder("BysterHubHUD_Assets")
		end
		if not isfile(iconDef.file) then
			local body = game:HttpGet(iconDef.url)
			if body and #body > 32 then
				writefile(iconDef.file, body)
			else
				return nil
			end
		end
		return getcustomasset(iconDef.file)
	end)

	if ok and assetId then
		return assetId
	end
	return nil
end

local function create(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function addCorner(parent, radius)
	return create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function registerAnimatedGradient(uiGradient, basePhase, colorBuilder)
	table.insert(AnimatedGradients, {
		gradient = uiGradient,
		phase = basePhase or 0,
	})
	if colorBuilder then
		table.insert(ThemeListeners, function(theme)
			uiGradient.Color = colorBuilder(theme)
		end)
		uiGradient.Color = colorBuilder(Themes[Config.ThemeIndex])
	end
end

-- Soft glow (asset 18245826428), kept subtle.
local function createGlowImage(parent, zIndex, gradRotation, spread, transparency, phase)
	local pad = spread or 28
	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.Image = "http://www.roblox.com/asset/?id=18245826428"
	glow.ScaleType = Enum.ScaleType.Slice
	glow.SliceCenter = Rect.new(Vector2.new(21, 21), Vector2.new(79, 79))
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.ImageTransparency = transparency or 0.26
	glow.Size = UDim2.new(1, pad, 1, pad)
	glow.Position = UDim2.fromOffset(-pad / 2, -pad / 2)
	glow.ZIndex = zIndex or 1
	glow.Visible = true
	glow.Parent = parent

	local grad = Instance.new("UIGradient")
	grad.Rotation = gradRotation or 0
	grad.Enabled = true
	grad.Parent = glow

	registerAnimatedGradient(grad, phase or 0.35, function(t)
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, mix(t.dark, Color3.fromRGB(18, 16, 28), 0.25)),
			ColorSequenceKeypoint.new(0.5, mix(t.mid, Color3.fromRGB(24, 20, 38), 0.35)),
			ColorSequenceKeypoint.new(1, mix(t.light, Color3.fromRGB(30, 28, 44), 0.55)),
		})
	end)

	return glow, grad
end

local ScreenGui = create("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Global,
	IgnoreGuiInset = true,
}, GuiParent)

local HudRoot = create("Frame", {
	Name = "HudRoot",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 1,
}, ScreenGui)

local AtomAsset = loadExternalIcon(Config.Icons.Atom)
local _SwordsAsset = loadExternalIcon(Config.Icons.Swords)
local HandAsset = loadExternalIcon(Config.Icons.Hand)
local function makeDraggable(frame, defaultPos)
	frame.Position = defaultPos

	local dragOverlay = create("Frame", {
		Name = "DragOverlay",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Config.Colors.PurpleMid,
		BackgroundTransparency = 0.84,
		Visible = false,
		ZIndex = 60,
	}, frame)
	addCorner(dragOverlay, 8)

	table.insert(ThemeListeners, function(t)
		dragOverlay.BackgroundColor3 = t.mid
	end)

	if HandAsset then
		create("ImageLabel", {
			Name = "HandIcon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(32, 32),
			BackgroundTransparency = 1,
			Image = HandAsset,
			ZIndex = 61,
		}, dragOverlay)
	else
		create("TextLabel", {
			Name = "HandIcon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(36, 36),
			BackgroundTransparency = 1,
			Text = Config.Icons.Hand.fallback,
			TextSize = S_TITLE,
			Font = FONT_MAIN,
			TextColor3 = Config.Colors.White,
			TextStrokeTransparency = 0.4,
			ZIndex = 61,
		}, dragOverlay)
	end

	local dragging = false
	local dragStart, startPos

	trackConnection(dragOverlay.InputBegan:Connect(function(input)
		if not MenuOpen then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			stopAnim(frame)
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
		end
	end))

	trackConnection(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
			local newX = math.clamp(startPos.X.Offset + delta.X, 0, math.max(0, vp.X - frame.AbsoluteSize.X))
			local newY = math.clamp(startPos.Y.Offset + delta.Y, 0, math.max(0, vp.Y - frame.AbsoluteSize.Y))
			frame.Position = UDim2.fromOffset(newX, newY)
		end
	end))

	trackConnection(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))

	table.insert(DraggableWidgets, {
		frame = frame,
		overlay = dragOverlay,
		defaultPos = defaultPos,
	})
end

-- Soft hover/press feedback shared by every HUD button.
local function setupButtonFx(btn, opts)
	opts = opts or {}
	local overlay = create("Frame", {
		Name = "HoverOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = btn.ZIndex,
	}, btn)
	addCorner(overlay, opts.radius or 8)
	local scale = create("UIScale", { Name = "ButtonScale", Scale = 1 }, btn)

	local hovered = false
	local hoverAlpha = opts.hoverAlpha or 0.88
	local hoverScale = opts.hoverScale or 1.03
	local pressScale = opts.pressScale or 0.96
	local releaseTime = opts.releaseTime or 0.10

	local function setHover(v)
		hovered = v
		animate(overlay, 0.14, { BackgroundTransparency = v and hoverAlpha or 1 }, "Sine", "InOut")
		animate(scale, 0.14, { Scale = v and hoverScale or 1 }, "Quart", "Out")
	end

	trackConnection(btn.MouseEnter:Connect(function() setHover(true) end))
	trackConnection(btn.MouseLeave:Connect(function()
		hovered = false
		animate(overlay, 0.15, { BackgroundTransparency = 1 }, "Sine", "InOut")
		animate(scale, 0.16, { Scale = 1 }, "Quart", "Out")
	end))
	trackConnection(btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			animate(scale, 0.08, { Scale = pressScale }, "Quart", "Out")
		end
	end))
	trackConnection(btn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			animate(scale, releaseTime, { Scale = hovered and hoverScale or 1 }, "Quart", "Out")
		end
	end))

	return overlay, scale
end

-- ============================================================================
-- 1. WATERMARK
-- ============================================================================
local Watermark = create("Frame", {
	Name = "Watermark",
	Size = UDim2.fromOffset(188, 50),
	BackgroundTransparency = 1,
	ZIndex = 10,
}, HudRoot)

local WmScale = create("UIScale", { Name = "WmScale", Scale = 0.96 }, Watermark)

local WmGroup = create("CanvasGroup", {
	Name = "WmGroup",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	ZIndex = 10,
}, Watermark)

local WmPill = create("Frame", {
	Name = "Pill",
	Position = UDim2.fromOffset(22, 4),
	Size = UDim2.fromOffset(162, 42),
	BackgroundColor3 = Config.Colors.White,
	BorderSizePixel = 0,
	ZIndex = 12,
}, WmGroup)
addCorner(WmPill, 12)
createGlowImage(WmPill, 11, 0, 20, 0.30, 0)

local wmGrad = create("UIGradient", { Rotation = 0 }, WmPill)
registerAnimatedGradient(wmGrad, 0, function(t)
	return darkGradient(t)
end)

local WmCircle = create("Frame", {
	Name = "LogoCircle",
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(50, 50),
	BackgroundColor3 = Config.Colors.White,
	BorderSizePixel = 0,
	ZIndex = 14,
}, WmGroup)
addCorner(WmCircle, 25)
createGlowImage(WmCircle, 13, 45, 18, 0.32, 0.2)

local wmCircleGrad = create("UIGradient", { Rotation = 45 }, WmCircle)
registerAnimatedGradient(wmCircleGrad, 0.2, function(t)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(t.mid, t.light, 0.35)),
		ColorSequenceKeypoint.new(1, mix(t.light, Color3.fromRGB(238, 232, 250), 0.20)),
	})
end)

if AtomAsset then
	create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(32, 32),
		BackgroundTransparency = 1,
		Image = AtomAsset,
		ZIndex = 15,
	}, WmCircle)
else
	local atomTxt = create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = Config.Icons.Atom.fallback,
		TextSize = S_TITLE,
		Font = FONT_MAIN,
		TextColor3 = Config.Colors.PurpleDark,
		ZIndex = 15,
	}, WmCircle)
	table.insert(ThemeListeners, function(t)
		atomTxt.TextColor3 = mix(t.dark, Color3.fromRGB(24, 18, 36), 0.35)
	end)
end

create("TextLabel", {
	Name = "Title",
	Position = UDim2.fromOffset(34, 4),
	Size = UDim2.fromOffset(122, 20),
	BackgroundTransparency = 1,
	Text = Config.ClientName,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Config.Colors.White,
	TextStrokeColor3 = Color3.fromRGB(30, 20, 48),
	TextStrokeTransparency = 0.45,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 15,
}, WmPill)

local WmUidLabel = create("TextLabel", {
	Name = "UID",
	Position = UDim2.fromOffset(34, 23),
	Size = UDim2.fromOffset(122, 15),
	BackgroundTransparency = 1,
	Text = "UID: " .. Config.UID,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_SMALL,
	TextColor3 = Color3.fromRGB(226, 220, 242),
	TextStrokeColor3 = Color3.fromRGB(30, 20, 48),
	TextStrokeTransparency = 0.5,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 15,
}, WmPill)

makeDraggable(Watermark, UDim2.fromOffset(14, 14))

-- ============================================================================
-- 2. ARRAYLIST (active functions, animated add/remove with height + fade)
-- ============================================================================
local ArrayList = create("CanvasGroup", {
	Name = "ArrayList",
	Size = UDim2.fromOffset(152, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	ZIndex = 10,
}, HudRoot)

local ArrayRows = create("Frame", {
	Name = "RowsContainer",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 10,
}, ArrayList)

create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 0),
	HorizontalAlignment = Enum.HorizontalAlignment.Left,
}, ArrayRows)

local activeRowEntries = {}
local activeRowMap = {}
local activeInitialized = false
local activeOrderTop = 1000

local function rowGradient(t)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(t.dark, Color3.fromRGB(18, 16, 30), 0.22)),
		ColorSequenceKeypoint.new(0.55, mix(t.mid, Color3.fromRGB(22, 18, 34), 0.34)),
		ColorSequenceKeypoint.new(1, mix(t.light, Color3.fromRGB(28, 26, 42), 0.60)),
	})
end

local function applyRowTheme(entry, t)
	if entry.grad then entry.grad.Color = rowGradient(t) end
	if entry.stroke then entry.stroke.Color = t.light end
	if entry.bar then entry.bar.BackgroundColor3 = t.light end
end

restyleActiveRows = function(t)
	t = t or currentTheme
	for _, entry in ipairs(activeRowEntries) do
		if entry.frame and entry.frame.Parent then
			applyRowTheme(entry, t)
		end
	end
end

local function refreshArrayListSize()
	local total = 0
	for _, entry in ipairs(activeRowEntries) do
		if not entry.closing then total = total + 19 end
	end
	animate(ArrayList, 0.26, { Size = UDim2.fromOffset(152, total) }, "Quart", "Out")
end

local function destroyActiveRow(entry)
	if entry.destroyed then return end
	entry.destroyed = true
	if activeRowMap[entry.name] == entry then
		activeRowMap[entry.name] = nil
	end
	for i = #activeRowEntries, 1, -1 do
		if activeRowEntries[i] == entry then
			table.remove(activeRowEntries, i)
			break
		end
	end
	if entry.frame then pcall(function() entry.frame:Destroy() end) end
end

local function openActiveRow(entry)
	entry.closing = false
	animate(entry.frame, 0.27, { Size = UDim2.fromOffset(entry.width, 19) }, "Quart", "Out")
	animate(entry.content, 0.22, { GroupTransparency = 0 }, "Sine", "InOut")
	animate(entry.text, 0.24, { Position = UDim2.fromOffset(8, 0) }, "Quart", "Out")
end

local function closeActiveRow(entry)
	if entry.closing then return end
	entry.closing = true
	animate(entry.content, 0.20, { GroupTransparency = 1 }, "Sine", "InOut")
	animate(entry.text, 0.20, { Position = UDim2.fromOffset(-10, 0) }, "Sine", "InOut")
	local shrink = animate(entry.frame, 0.24, { Size = UDim2.fromOffset(entry.width, 0) }, "Quart", "In")
	if shrink then
		shrink.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and entry.closing then
				destroyActiveRow(entry)
			end
		end)
	end
	refreshArrayListSize()
end

local function createActiveRow(modName, order, startOpen)
	local textWidth = measureTextWidth(modName, S_BODY)
	local width = math.ceil(textWidth) + 22
	local outer = create("Frame", {
		Name = modName,
		LayoutOrder = order,
		Size = UDim2.fromOffset(width, startOpen and 19 or 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 12,
	}, ArrayRows)

	local content = create("CanvasGroup", {
		Name = "Content",
		Size = UDim2.new(1, 0, 0, 19),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Config.Colors.White,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		GroupTransparency = startOpen and 0 or 1,
		ZIndex = 12,
	}, outer)
	addCorner(content, 8)

	local stroke = create("UIStroke", {
		Color = currentTheme.light,
		Thickness = 1,
		Transparency = 0.58,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, content)

	local grad = create("UIGradient", { Rotation = 0 }, content)
	local bar = create("Frame", {
		Name = "LeftBar",
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = currentTheme.light,
		BorderSizePixel = 0,
		ZIndex = 13,
	}, content)

	local text = create("TextLabel", {
		Position = UDim2.fromOffset(startOpen and 8 or -12, 0),
		Size = UDim2.new(1, -10, 1, 0),
		BackgroundTransparency = 1,
		Text = modName,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT_MAIN,
		TextSize = S_BODY,
		TextColor3 = Config.Colors.White,
		TextStrokeColor3 = Color3.fromRGB(18, 10, 30),
		TextStrokeTransparency = 0.55,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 13,
	}, content)

	local entry = {
		name = modName,
		frame = outer,
		content = content,
		grad = grad,
		bar = bar,
		text = text,
		width = width,
		closing = false,
		destroyed = false,
	}
	entry.stroke = stroke
	applyRowTheme(entry, currentTheme)
	activeRowEntries[#activeRowEntries + 1] = entry
	activeRowMap[modName] = entry
	return entry
end

local function setActiveModules(list)
	local clean = {}
	local seen = {}
	for _, name in ipairs(list or {}) do
		local text = tostring(name or "")
		if text ~= "" and not seen[text] then
			seen[text] = true
			clean[#clean + 1] = text
		end
	end

	if not activeInitialized then
		activeInitialized = true
		table.sort(clean, function(a, b)
			local sa = measureTextWidth(a, S_BODY)
			local sb = measureTextWidth(b, S_BODY)
			if sa == sb then return a < b end
			return sa > sb
		end)
		for idx, modName in ipairs(clean) do
			local entry = createActiveRow(modName, 1000 + idx, false)
			openActiveRow(entry)
		end
		refreshArrayListSize()
		return
	end

	for _, entry in ipairs(activeRowEntries) do
		if not entry.closing and not seen[entry.name] then
			closeActiveRow(entry)
		end
	end

	for _, modName in ipairs(clean) do
		local entry = activeRowMap[modName]
		if entry then
			if entry.closing then
				openActiveRow(entry)
				refreshArrayListSize()
			end
		else
			activeOrderTop = activeOrderTop - 1
			local newEntry = createActiveRow(modName, activeOrderTop, false)
			openActiveRow(newEntry)
			refreshArrayListSize()
		end
	end
end

makeDraggable(ArrayList, UDim2.fromOffset(14, 74))
local function addSoftStroke(parent, transparency, thickness)
	local st = create("UIStroke", {
		Color = mix(currentTheme.light, Color3.fromRGB(232, 226, 245), 0.25),
		Thickness = thickness or 1,
		Transparency = transparency or 0.72,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
	table.insert(ThemeListeners, function(t)
		st.Color = mix(t.light, Color3.fromRGB(232, 226, 245), 0.25)
	end)
	return st
end

-- Helper for BysterHub cards (soft glass, radius 12).
local function createBysterHubCard(name, size)
	local card = create("CanvasGroup", {
		Name = name,
		Size = size,
		BackgroundColor3 = Config.Colors.CardBg,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		ZIndex = 12,
	}, HudRoot)
	addCorner(card, 12)
	addSoftStroke(card, 0.74, 1)
	createGlowImage(card, 11, 0, 22, 0.30, 0.4)

	local topBar = create("Frame", {
		Name = "TopBar",
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = Config.Colors.White,
		BorderSizePixel = 0,
		ZIndex = 13,
	}, card)

	local topGrad = create("UIGradient", {}, topBar)
	registerAnimatedGradient(topGrad, 0.5, function(t)
		return softGradient(t)
	end)

	return card
end

-- ============================================================================
-- 3. KEYBINDS WIDGET
-- ============================================================================
local KeybindsCard = createBysterHubCard("Keybinds", UDim2.fromOffset(220, 66))

create("TextLabel", {
	Position = UDim2.fromOffset(0, 8),
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1,
	Text = "Keybinds",
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Config.Colors.White,
	ZIndex = 13,
}, KeybindsCard)

create("TextLabel", {
	Position = UDim2.fromOffset(12, 36),
	Size = UDim2.new(0.6, 0, 0, 20),
	BackgroundTransparency = 1,
	Text = "NoSlow",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_BODY,
	TextColor3 = Color3.fromRGB(228, 224, 240),
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 13,
}, KeybindsCard)

create("TextLabel", {
	Position = UDim2.new(0.6, 0, 0, 36),
	Size = UDim2.new(0.4, -12, 0, 20),
	BackgroundTransparency = 1,
	Text = "[R]",
	TextXAlignment = Enum.TextXAlignment.Right,
	Font = FONT_MAIN,
	TextSize = S_BODY,
	TextColor3 = Color3.fromRGB(228, 224, 240),
	ZIndex = 13,
}, KeybindsCard)

makeDraggable(KeybindsCard, UDim2.fromOffset(180, 210))

-- ============================================================================
-- 4. KILL FEED WIDGET (only local player's kills, animated rows)
-- ============================================================================
local KillFeedCard = createBysterHubCard("KillFeed", UDim2.fromOffset(220, 76))

create("TextLabel", {
	Position = UDim2.fromOffset(0, 7),
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundTransparency = 1,
	Text = "Kill Feed",
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Config.Colors.White,
	ZIndex = 13,
}, KillFeedCard)

create("TextLabel", {
	Position = UDim2.fromOffset(0, 26),
	Size = UDim2.new(1, 0, 0, 14),
	BackgroundTransparency = 1,
	Text = "Only your kills · 30s",
	Font = FONT_MAIN,
	TextSize = S_SMALL,
	TextColor3 = Color3.fromRGB(184, 176, 204),
	ZIndex = 13,
}, KillFeedCard)

local KillEmpty = create("TextLabel", {
	Position = UDim2.fromOffset(10, 48),
	Size = UDim2.new(1, -20, 0, 18),
	BackgroundTransparency = 1,
	Text = "Вы ещё никого не убили!",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_BODY,
	TextColor3 = Color3.fromRGB(212, 206, 228),
	ZIndex = 13,
}, KillFeedCard)

local KillFeedList = create("Frame", {
	Name = "KillRows",
	Position = UDim2.fromOffset(10, 46),
	Size = UDim2.new(1, -20, 0, 0),
	BackgroundTransparency = 1,
	ZIndex = 13,
}, KillFeedCard)

create("UIListLayout", {
	Padding = UDim.new(0, 3),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, KillFeedList)

local killRows = {}
local killRowOrder = 0

local function layoutKillFeed(instant)
	local count = #killRows
	local targetHeight = count == 0 and 76 or (50 + count * 23)
	if instant or not Config.Motion then
		KillFeedCard.Size = UDim2.fromOffset(220, targetHeight)
		KillFeedList.Position = UDim2.fromOffset(10, count == 0 and 0 or 44)
	else
		animate(KillFeedCard, 0.26, { Size = UDim2.fromOffset(220, targetHeight) }, "Quart", "Out")
		animate(KillFeedList, 0.24, { Position = UDim2.fromOffset(10, count == 0 and 0 or 44) }, "Quart", "Out")
	end

	if count == 0 then
		KillEmpty.Visible = true
		if instant or not Config.Motion then
			KillEmpty.TextTransparency = 0
		else
			animate(KillEmpty, 0.22, { TextTransparency = 0 }, "Quart", "Out")
		end
	elseif KillEmpty.Visible then
		local fade = animate(KillEmpty, 0.16, { TextTransparency = 1 }, "Sine", "InOut")
		if fade then
			fade.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and #killRows > 0 then
					KillEmpty.Visible = false
				end
			end)
		end
	end
end

local function removeKillRow(entry)
	if not entry or entry.closing then return end
	entry.closing = true
	if entry.group then
		animate(entry.group, 0.18, { GroupTransparency = 1 }, "Sine", "InOut")
	end
	if entry.victim then
		animate(entry.victim, 0.18, { Position = UDim2.fromOffset(-6, 0) }, "Sine", "InOut")
	end
	if entry.timer then
		animate(entry.timer, 0.18, { TextTransparency = 1 }, "Sine", "InOut")
	end
	local shrink = animate(entry.frame, 0.24, { Size = UDim2.fromOffset(200, 0) }, "Quart", "In")
	if shrink then
		shrink.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and entry.frame then
				pcall(function() entry.frame:Destroy() end)
			end
		end)
	end
end

local function pushLocalKill(victim)
	local now = os.clock()
	victim = tostring(victim or "Target")
	if victim == "" then victim = "Target" end
	for _, existing in ipairs(killRows) do
		if existing.name == victim and now - existing.born < 0.5 then return end
	end
	killRowOrder = killRowOrder + 1
	local row = create("Frame", {
		Name = "KillRow",
		LayoutOrder = -killRowOrder,
		Size = UDim2.fromOffset(200, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 13,
	}, KillFeedList)
	local group = create("CanvasGroup", {
		Name = "Content",
		Size = UDim2.fromOffset(200, 20),
		Position = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		ZIndex = 13,
	}, row)
	local victimLabel = create("TextLabel", {
		Position = UDim2.fromOffset(-4, 0),
		Size = UDim2.new(0.72, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = victim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT_MAIN,
		TextSize = S_BODY,
		TextColor3 = Config.Colors.White,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 13,
	}, group)
	local timer = create("TextLabel", {
		Position = UDim2.new(0.72, 6, 0, 0),
		Size = UDim2.new(0.28, -4, 1, 0),
		BackgroundTransparency = 1,
		Text = "30s",
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = FONT_MAIN,
		TextSize = S_SMALL,
		TextColor3 = Color3.fromRGB(202, 198, 218),
		ZIndex = 13,
	}, group)

	local entry = {
		frame = row,
		group = group,
		victim = victimLabel,
		timer = timer,
		name = victim,
		born = now,
		expireAt = now + 30,
		closing = false,
	}
	killRows[#killRows + 1] = entry

	animate(row, 0.28, { Size = UDim2.fromOffset(200, 20) }, "Quart", "Out")
	animate(group, 0.22, { GroupTransparency = 0 }, "Sine", "InOut")
	animate(victimLabel, 0.24, { Position = UDim2.fromOffset(4, 0) }, "Quart", "Out")
	animate(timer, 0.24, { Position = UDim2.new(0.72, 0, 0, 0) }, "Quart", "Out")

	if #killRows > 5 then
		local old = table.remove(killRows, 1)
		removeKillRow(old)
	end
	layoutKillFeed()
end

local function updateKillFeed()
	local now = os.clock()
	local changed = false
	for i = #killRows, 1, -1 do
		local entry = killRows[i]
		local left = entry.expireAt - now
		if left <= 0 then
			table.remove(killRows, i)
			removeKillRow(entry)
			changed = true
		else
			local text = tostring(math.ceil(left)) .. "s"
			if entry.timer.Text ~= text then entry.timer.Text = text end
		end
	end
	if changed then layoutKillFeed() end
end

layoutKillFeed(true)
makeDraggable(KillFeedCard, UDim2.fromOffset(180, 296))

-- ============================================================================
-- 5. TARGET HUD WIDGET
-- ============================================================================
local TargetCard = create("CanvasGroup", {
	Name = "TargetHUD",
	Size = UDim2.fromOffset(220, 68),
	BackgroundColor3 = Config.Colors.CardBg,
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	ZIndex = 12,
}, HudRoot)
addCorner(TargetCard, 12)
addSoftStroke(TargetCard, 0.74, 1)
createGlowImage(TargetCard, 11, 0, 22, 0.30, 0.7)

local AvatarImg = create("ImageLabel", {
	Position = UDim2.fromOffset(8, 8),
	Size = UDim2.fromOffset(52, 52),
	BackgroundColor3 = Color3.fromRGB(32, 25, 44),
	BorderSizePixel = 0,
	Image = "",
	ZIndex = 13,
}, TargetCard)
addCorner(AvatarImg, 8)

task.spawn(function()
	local ok, thumb = pcall(function()
		return Players:GetUserThumbnailAsync(
			LocalPlayer.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size100x100
		)
	end)
	if ok and thumb and AvatarImg.Parent then
		AvatarImg.Image = thumb
	end
end)

create("TextLabel", {
	Position = UDim2.fromOffset(68, 10),
	Size = UDim2.new(1, -76, 0, 20),
	BackgroundTransparency = 1,
	Text = LocalPlayer.DisplayName or "Connecting",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Config.Colors.White,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 13,
}, TargetCard)

local HpBg = create("Frame", {
	Position = UDim2.fromOffset(68, 40),
	Size = UDim2.new(1, -78, 0, 16),
	BackgroundColor3 = Color3.fromRGB(30, 25, 40),
	BorderSizePixel = 0,
	ZIndex = 13,
}, TargetCard)
addCorner(HpBg, 8)

local HpFill = create("Frame", {
	Size = UDim2.fromScale(0.858, 1),
	BackgroundColor3 = Config.Colors.White,
	BorderSizePixel = 0,
	ZIndex = 14,
}, HpBg)
addCorner(HpFill, 8)

local hpGrad = create("UIGradient", {}, HpFill)
registerAnimatedGradient(hpGrad, 1.1, function(t)
	return softGradient(t)
end)

local HpText = create("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "85.8%",
	Font = FONT_MAIN,
	TextSize = S_SMALL,
	TextColor3 = Config.Colors.White,
	ZIndex = 15,
}, HpBg)

makeDraggable(TargetCard, UDim2.fromOffset(180, 386))

-- ============================================================================
-- 6. KEYSTROKES (soft press animations)
-- ============================================================================
local KeystrokesFrame = create("CanvasGroup", {
	Name = "Keystrokes",
	Size = UDim2.fromOffset(156, 152),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	ClipsDescendants = false,
	ZIndex = 10,
}, HudRoot)

local KeyCells = {}

local function createKeyCell(label, pos, size, inputTrigger, phase)
	local cell = create("Frame", {
		Name = "Key_" .. label,
		Position = pos,
		Size = size,
		BackgroundColor3 = Config.Colors.CardBg,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ZIndex = 12,
	}, KeystrokesFrame)
	addCorner(cell, 8)

	local cellScale = create("UIScale", { Name = "KeyScale", Scale = 1 }, cell)
	local cellGlow = createGlowImage(cell, 11, 0, 20, 0.30, phase)

	local stroke = create("UIStroke", {
		Color = Config.Colors.White,
		Thickness = 1.2,
		Transparency = 0.38,
	}, cell)

	local strokeGrad = create("UIGradient", {}, stroke)
	registerAnimatedGradient(strokeGrad, phase, function(t)
		return softGradient(t)
	end)

	local fill = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Config.Colors.White,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 13,
	}, cell)
	addCorner(fill, 8)

	local fillGrad = create("UIGradient", {}, fill)
	registerAnimatedGradient(fillGrad, phase, function(t)
		return softGradient(t)
	end)

	create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = label,
		Font = FONT_MAIN,
		TextSize = S_BODY,
		TextColor3 = Config.Colors.White,
		ZIndex = 14,
	}, cell)

	KeyCells[inputTrigger] = { fill = fill, glow = cellGlow, cell = cell, scale = cellScale, stroke = stroke }
end

createKeyCell("W", UDim2.fromOffset(54, 0), UDim2.fromOffset(48, 42), Enum.KeyCode.W, 0.0)
createKeyCell("A", UDim2.fromOffset(0, 46), UDim2.fromOffset(48, 42), Enum.KeyCode.A, 0.3)
createKeyCell("S", UDim2.fromOffset(54, 46), UDim2.fromOffset(48, 42), Enum.KeyCode.S, 0.6)
createKeyCell("D", UDim2.fromOffset(108, 46), UDim2.fromOffset(48, 42), Enum.KeyCode.D, 0.9)
createKeyCell("LMB", UDim2.fromOffset(0, 92), UDim2.fromOffset(76, 26), Enum.UserInputType.MouseButton1, 1.2)
createKeyCell("RMB", UDim2.fromOffset(80, 92), UDim2.fromOffset(76, 26), Enum.UserInputType.MouseButton2, 1.5)
createKeyCell("SPACE", UDim2.fromOffset(0, 122), UDim2.fromOffset(156, 28), Enum.KeyCode.Space, 1.8)

makeDraggable(KeystrokesFrame, UDim2.fromOffset(420, 210))

local function setKeyState(trigger, pressed)
	local cell = KeyCells[trigger]
	if not cell then return end
	animate(cell.fill, 0.09, { BackgroundTransparency = pressed and 0.18 or 1 }, "Sine", "InOut")
	animate(cell.glow, 0.09, { ImageTransparency = pressed and 0.04 or 0.30 }, "Sine", "InOut")
	animate(cell.scale, 0.09, { Scale = pressed and 0.96 or 1 }, "Quart", "Out")
end

trackConnection(UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if KeyCells[input.KeyCode] then
		setKeyState(input.KeyCode, true)
	elseif KeyCells[input.UserInputType] then
		setKeyState(input.UserInputType, true)
	end
end))

trackConnection(UserInputService.InputEnded:Connect(function(input)
	if KeyCells[input.KeyCode] then
		setKeyState(input.KeyCode, false)
	elseif KeyCells[input.UserInputType] then
		setKeyState(input.UserInputType, false)
	end
end))
-- ============================================================================
-- HUD widgets registry + visibility animation
-- ============================================================================
local WidgetMap = {
	Watermark = Watermark,
	ArrayList = ArrayList,
	Keybinds = KeybindsCard,
	KillFeed = KillFeedCard,
	TargetHUD = TargetCard,
	Keystrokes = KeystrokesFrame,
}
local widgetGroups = {
	Watermark = WmGroup,
	ArrayList = ArrayList,
	Keybinds = KeybindsCard,
	KillFeed = KillFeedCard,
	TargetHUD = TargetCard,
	Keystrokes = KeystrokesFrame,
}
local widgetScales = { Watermark = WmScale }
local introPending = true

for key, frame in pairs(WidgetMap) do
	if key ~= "Watermark" then
		widgetScales[key] = create("UIScale", { Name = "WidgetScale", Scale = 0.97 }, frame)
	end
	frame:SetAttribute("DesiredVisible", 0)
end

local function setWidgetShown(key, shown)
	local frame = WidgetMap[key]
	if not frame then return end
	local group = widgetGroups[key]
	local scale = widgetScales[key]
	frame:SetAttribute("DesiredVisible", shown and 1 or 0)
	if shown then
		frame.Visible = true
		if group then
			if Config.Motion then
				animate(group, 0.24, { GroupTransparency = 0 }, "Quart", "Out")
			else
				group.GroupTransparency = 0
			end
		end
		if scale then
			if Config.Motion then
				animate(scale, 0.26, { Scale = 1 }, "Quart", "Out")
			else
				scale.Scale = 1
			end
		end
	else
		if group then
			if Config.Motion then
				animate(group, 0.18, { GroupTransparency = 1 }, "Sine", "InOut")
			else
				group.GroupTransparency = 1
			end
		end
		if scale then
			if Config.Motion then
				local tw = animate(scale, 0.18, { Scale = 0.96 }, "Quart", "In")
				if tw then
					tw.Completed:Once(function(tweenState)
						if tweenState == Enum.PlaybackState.Completed and frame:GetAttribute("DesiredVisible") ~= 1 then
							frame.Visible = false
						end
					end)
				end
			else
				scale.Scale = 0.96
				frame.Visible = false
			end
		end
	end
end

local function refreshVisibility(instant)
	local master = Config.MasterEnabled
	if not master then
		HudRoot.Visible = false
		for key, frame in pairs(WidgetMap) do
			frame:SetAttribute("DesiredVisible", 0)
			frame.Visible = false
			local g = widgetGroups[key]
			if g then g.GroupTransparency = 1 end
			local s = widgetScales[key]
			if s then s.Scale = 0.96 end
		end
		return
	end
	HudRoot.Visible = true
	for key, frame in pairs(WidgetMap) do
		local target = Config.Widgets[key] and true or false
		local desired = frame:GetAttribute("DesiredVisible") == 1
		if instant or introPending then
			frame:SetAttribute("DesiredVisible", target and 1 or 0)
			frame.Visible = target
			if not introPending and target then
				local g = widgetGroups[key]
				if g then g.GroupTransparency = 0 end
				local s = widgetScales[key]
				if s then s.Scale = 1 end
			end
		elseif target ~= desired then
			setWidgetShown(key, target)
		elseif target and not frame.Visible then
			frame:SetAttribute("DesiredVisible", 1)
			frame.Visible = true
			local g = widgetGroups[key]
			if g then g.GroupTransparency = 0 end
			local s = widgetScales[key]
			if s then s.Scale = 1 end
		end
	end
end

-- ============================================================================
-- 7. SETTINGS PANEL (animated glass window, draggable header)
-- ============================================================================
local POS_FILE = "BysterHubHUD_menu_pos.txt"
local MenuDefaultPos = UDim2.fromOffset(560, 160)

local function loadMenuPosition()
	local canFile = typeof(isfile) == "function" and typeof(readfile) == "function"
	if canFile then
		local ok, data = pcall(function()
			if isfile(POS_FILE) then return readfile(POS_FILE) end
			return nil
		end)
		if ok and type(data) == "string" then
			local sx, sy = data:match("([%-%d%.]+)[,;%s]+([%-%d%.]+)")
			local nx, ny = tonumber(sx), tonumber(sy)
			if nx and ny then
				local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
				nx = math.clamp(nx, 0, math.max(0, vp.X - 300))
				ny = math.clamp(ny, 0, math.max(0, vp.Y - 415))
				return UDim2.fromOffset(nx, ny)
			end
		end
	end
	return MenuDefaultPos
end

local function saveMenuPosition(frame)
	if typeof(writefile) ~= "function" then return end
	pcall(function()
		writefile(POS_FILE, string.format("%d,%d", math.floor(frame.Position.X.Offset), math.floor(frame.Position.Y.Offset)))
	end)
end

local MenuSavedPos = loadMenuPosition()
local MenuFrame = create("Frame", {
	Name = "BysterHubMenu",
	Position = MenuSavedPos,
	Size = UDim2.fromOffset(300, 415),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 100,
}, ScreenGui)

local MenuScale = create("UIScale", { Name = "MenuScale", Scale = 0.95 }, MenuFrame)
local MenuGlow = createGlowImage(MenuFrame, 99, 0, 24, 0.34, 0.2)
MenuGlow.ImageTransparency = 1

local MenuGroup = create("CanvasGroup", {
	Name = "MenuGroup",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Config.Colors.CardBg,
	BackgroundTransparency = 0.04,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	ZIndex = 100,
}, MenuFrame)
addCorner(MenuGroup, 12)
addSoftStroke(MenuGroup, 0.62, 1.2)

local menuTop = create("Frame", {
	Size = UDim2.new(1, 0, 0, 3),
	BackgroundColor3 = Config.Colors.White,
	BorderSizePixel = 0,
	ZIndex = 101,
}, MenuGroup)
local menuTopGrad = create("UIGradient", {}, menuTop)
registerAnimatedGradient(menuTopGrad, 0.2, function(t)
	return softGradient(t)
end)

local MenuHeader = create("Frame", {
	Name = "Header",
	Position = UDim2.fromOffset(0, 3),
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundTransparency = 1,
	ZIndex = 101,
}, MenuGroup)

create("TextLabel", {
	Position = UDim2.fromOffset(14, 6),
	Size = UDim2.new(1, -56, 0, 22),
	BackgroundTransparency = 1,
	Text = "BysterHub HUD — Settings",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Config.Colors.White,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 102,
}, MenuHeader)

create("TextLabel", {
	Position = UDim2.fromOffset(14, 27),
	Size = UDim2.new(1, -28, 0, 16),
	BackgroundTransparency = 1,
	Text = "Таскай меню за шапку, а виджеты — за руку",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_SMALL,
	TextColor3 = Color3.fromRGB(182, 174, 204),
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 102,
}, MenuHeader)

local CloseButton = create("TextButton", {
	Name = "CloseButton",
	Position = UDim2.new(1, -34, 0, 7),
	Size = UDim2.fromOffset(24, 24),
	BackgroundColor3 = Color3.fromRGB(44, 36, 62),
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 103,
}, MenuHeader)
addCorner(CloseButton, 8)
setupButtonFx(CloseButton, { hoverAlpha = 0.86, hoverScale = 1, pressScale = 0.94, releaseTime = 0.08 })
create("TextLabel", {
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "×",
	Font = FONT_MAIN,
	TextSize = S_TITLE,
	TextColor3 = Color3.fromRGB(255, 205, 225),
	ZIndex = 104,
}, CloseButton)

local MenuList = create("Frame", {
	Position = UDim2.fromOffset(14, 56),
	Size = UDim2.new(1, -28, 0, 250),
	BackgroundTransparency = 1,
	ZIndex = 101,
}, MenuGroup)

create("UIListLayout", {
	Padding = UDim.new(0, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, MenuList)

-- Forward declarations for menu drag/theme helpers.
local setMenuOpen
local setUidLabel

do
	local draggingMenu = false
	local dragStart, startPos

	local function overCloseButton(pos)
		if not CloseButton then return false end
		local ap, as = CloseButton.AbsolutePosition, CloseButton.AbsoluteSize
		return pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y
	end

	trackConnection(MenuHeader.InputBegan:Connect(function(input)
		if not MenuOpen then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if overCloseButton(input.Position) then return end
			stopAnim(MenuFrame)
			draggingMenu = true
			dragStart = input.Position
			startPos = MenuFrame.Position
		end
	end))

	trackConnection(UserInputService.InputChanged:Connect(function(input)
		if draggingMenu and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
			local newX = math.clamp(startPos.X.Offset + delta.X, 0, math.max(0, vp.X - MenuFrame.AbsoluteSize.X))
			local newY = math.clamp(startPos.Y.Offset + delta.Y, 0, math.max(0, vp.Y - MenuFrame.AbsoluteSize.Y))
			local pos = UDim2.fromOffset(newX, newY)
			MenuFrame.Position = pos
			MenuSavedPos = pos
		end
	end))

	trackConnection(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if draggingMenu then
				draggingMenu = false
				saveMenuPosition(MenuFrame)
			end
		end
	end))
end

local toggleSync = {}
local TOGGLE_OFF = Color3.fromRGB(62, 58, 78)

local function addToggle(label, initial, stateKey, onToggle)
	local on = initial and true or false
	local btn = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Color3.fromRGB(26, 21, 36),
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 102,
	}, MenuList)
	addCorner(btn, 8)
	addSoftStroke(btn, 0.78, 1)
	setupButtonFx(btn, { hoverAlpha = 0.91, hoverScale = 1.02, pressScale = 0.97, releaseTime = 0.10, radius = 8 })

	create("TextLabel", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -52, 1, 0),
		BackgroundTransparency = 1,
		Text = label,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = FONT_MAIN,
		TextSize = S_BODY,
		TextColor3 = Color3.fromRGB(238, 234, 248),
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 104,
	}, btn)

	local indicator = create("Frame", {
		Name = "Indicator",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(30, 16),
		BackgroundColor3 = on and mix(currentTheme.mid, currentTheme.dark, 0.15) or TOGGLE_OFF,
		BorderSizePixel = 0,
		ZIndex = 103,
	}, btn)
	addCorner(indicator, 8)

	local knob = create("Frame", {
		Name = "Knob",
		Position = UDim2.fromOffset(on and 16 or 2, 2),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.fromRGB(246, 244, 252),
		BorderSizePixel = 0,
		ZIndex = 104,
	}, indicator)
	addCorner(knob, 6)

	table.insert(ThemeListeners, function(t)
		if on then
			indicator.BackgroundColor3 = mix(t.mid, t.dark, 0.15)
		end
	end)

	local function sync(v, instant)
		on = v and true or false
		local targetColor = on and mix(currentTheme.mid, currentTheme.dark, 0.15) or TOGGLE_OFF
		local targetPos = UDim2.fromOffset(on and 16 or 2, 2)
		if instant or not Config.Motion then
			indicator.BackgroundColor3 = targetColor
			knob.Position = targetPos
		else
			animate(indicator, 0.18, { BackgroundColor3 = targetColor }, "Sine", "InOut")
			animate(knob, 0.18, { Position = targetPos }, "Sine", "InOut")
		end
	end
	toggleSync[#toggleSync + 1] = { key = stateKey, sync = sync }

	trackConnection(btn.MouseButton1Click:Connect(function()
		on = not on
		if stateKey then state[stateKey] = on end
		sync(on)
		onToggle(on)
	end))
end

addToggle("HUD Enabled (Master)", Config.MasterEnabled, "hudEnabled", function(v)
	Config.MasterEnabled = v
	refreshVisibility(false)
end)
addToggle("ArrayList", Config.Widgets.ArrayList, "hudArrayList", function(v)
	Config.Widgets.ArrayList = v
	refreshVisibility(false)
end)
addToggle("Keybinds", Config.Widgets.Keybinds, "hudKeybinds", function(v)
	Config.Widgets.Keybinds = v
	refreshVisibility(false)
end)
addToggle("Kill Feed", Config.Widgets.KillFeed, "hudKillFeed", function(v)
	Config.Widgets.KillFeed = v
	refreshVisibility(false)
end)
addToggle("Target HUD", Config.Widgets.TargetHUD, "hudTargetHUD", function(v)
	Config.Widgets.TargetHUD = v
	refreshVisibility(false)
end)
addToggle("Keystrokes", Config.Widgets.Keystrokes, "hudKeystrokes", function(v)
	Config.Widgets.Keystrokes = v
	refreshVisibility(false)
end)
addToggle("Переливание градиентов", Config.AnimateGradients, "hudAnimate", function(v)
	Config.AnimateGradients = v
end)

-- Theme selector
create("TextLabel", {
	Position = UDim2.fromOffset(14, 312),
	Size = UDim2.new(1, -28, 0, 16),
	BackgroundTransparency = 1,
	Text = "Цвет темы HUD:",
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = FONT_MAIN,
	TextSize = S_SMALL,
	TextColor3 = Color3.fromRGB(200, 192, 220),
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 102,
}, MenuGroup)

local ThemeRow = create("Frame", {
	Position = UDim2.fromOffset(14, 332),
	Size = UDim2.new(1, -28, 0, 28),
	BackgroundTransparency = 1,
	ZIndex = 102,
}, MenuGroup)

create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 8),
	HorizontalAlignment = Enum.HorizontalAlignment.Left,
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, ThemeRow)

local themeStrokes = {}
local themeInitialized = false

local function applyTheme(idx, instant)
	Config.ThemeIndex = idx
	local target = Themes[idx] or Themes[1]
	for i, st in ipairs(themeStrokes) do
		local targetTrans = (i == idx) and 0 or 0.78
		if instant or not Config.Motion then
			st.Transparency = targetTrans
		else
			animate(st, 0.18, { Transparency = targetTrans }, "Sine", "InOut")
		end
	end
	if instant or not Config.Motion then
		themeDarkValue.Value = target.dark
		themeMidValue.Value = target.mid
		themeLightValue.Value = target.light
		currentTheme = {
			name = target.name,
			dark = target.dark,
			mid = target.mid,
			light = target.light,
		}
		applyThemeVisuals(currentTheme)
	else
		animate(themeDarkValue, 0.32, { Value = target.dark }, "Sine", "InOut")
		animate(themeMidValue, 0.32, { Value = target.mid }, "Sine", "InOut")
		animate(themeLightValue, 0.32, { Value = target.light }, "Sine", "InOut")
	end
end

for idx, theme in ipairs(Themes) do
	local swatch = create("TextButton", {
		Size = UDim2.fromOffset(38, 24),
		BackgroundColor3 = theme.mid,
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		ZIndex = 103,
	}, ThemeRow)
	addCorner(swatch, 8)

	local st = create("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = 1.4,
		Transparency = (idx == Config.ThemeIndex) and 0 or 0.78,
	}, swatch)
	themeStrokes[idx] = st
	setupButtonFx(swatch, { hoverAlpha = 0.86, hoverScale = 1.05, pressScale = 0.94, releaseTime = 0.09, radius = 8 })

	trackConnection(swatch.MouseButton1Click:Connect(function()
		state.hudTheme = theme.name
		applyTheme(idx, false)
	end))
end
applyTheme(Config.ThemeIndex, true)

-- Bottom row: UID + reset positions
local BottomRow = create("Frame", {
	Position = UDim2.new(0, 14, 1, -40),
	Size = UDim2.new(1, -28, 0, 28),
	BackgroundTransparency = 1,
	ZIndex = 102,
}, MenuGroup)

local UidBox = create("TextBox", {
	Size = UDim2.new(0.46, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(26, 21, 36),
	Text = Config.UID,
	PlaceholderText = "UID",
	Font = FONT_MAIN,
	TextSize = S_BODY,
	TextColor3 = Config.Colors.White,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
	ZIndex = 103,
}, BottomRow)
addCorner(UidBox, 8)
addSoftStroke(UidBox, 0.78, 1)

local uidGen = 0
setUidLabel = function(value)
	local text = "UID: " .. tostring(value)
	if WmUidLabel.Text == text then return end
	if not Config.Motion then
		WmUidLabel.Text = text
		return
	end
	uidGen = uidGen + 1
	local gen = uidGen
	local out = animate(WmUidLabel, 0.10, { TextTransparency = 1 }, "Sine", "InOut")
	if out then
		out.Completed:Once(function(tweenState)
			if tweenState == Enum.PlaybackState.Completed and gen == uidGen then
				WmUidLabel.Text = text
				animate(WmUidLabel, 0.18, { TextTransparency = 0 }, "Quart", "Out")
			end
		end)
	end
end

trackConnection(UidBox.Focused:Connect(function()
	animate(UidBox, 0.15, { BackgroundColor3 = Color3.fromRGB(36, 30, 50) }, "Sine", "InOut")
end))
trackConnection(UidBox.FocusLost:Connect(function()
	animate(UidBox, 0.15, { BackgroundColor3 = Color3.fromRGB(26, 21, 36) }, "Sine", "InOut")
	local val = UidBox.Text
	if val == "" then val = "1" end
	Config.UID = val
	setUidLabel(val)
end))

local ResetBtn = create("TextButton", {
	Position = UDim2.new(0.5, 0, 0, 0),
	Size = UDim2.new(0.5, 0, 1, 0),
	BackgroundColor3 = mix(currentTheme.dark, Color3.fromRGB(18, 16, 28), 0.25),
	Text = "Reset Positions",
	Font = FONT_MAIN,
	TextSize = S_BODY,
	TextColor3 = Config.Colors.White,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	ZIndex = 103,
}, BottomRow)
addCorner(ResetBtn, 8)
addSoftStroke(ResetBtn, 0.74, 1)
setupButtonFx(ResetBtn, { hoverAlpha = 0.88, hoverScale = 1.03, pressScale = 0.96, releaseTime = 0.10, radius = 8 })
table.insert(ThemeListeners, function(t)
	ResetBtn.BackgroundColor3 = mix(t.dark, Color3.fromRGB(18, 16, 28), 0.25)
end)

trackConnection(ResetBtn.MouseButton1Click:Connect(function()
	for _, item in ipairs(DraggableWidgets) do
		if Config.Motion then
			animate(item.frame, 0.28, { Position = item.defaultPos }, "Quart", "Out")
		else
			item.frame.Position = item.defaultPos
		end
	end
end))

-- Menu open/close animation (scale 0.95 -> 1 + fade + slide).
setMenuOpen = function(open)
	if MenuOpen == open then return end
	MenuOpen = open
	for _, item in ipairs(DraggableWidgets) do
		item.overlay.Visible = open
	end
	local base = MenuSavedPos
	if open then
		MenuFrame.Position = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale, base.Y.Offset + 12)
		MenuGroup.GroupTransparency = 1
		MenuScale.Scale = 0.95
		MenuGlow.ImageTransparency = 1
		MenuFrame.Visible = true
		if Config.Motion then
			animate(MenuFrame, 0.28, { Position = base }, "Quart", "Out")
			animate(MenuGroup, 0.24, { GroupTransparency = 0 }, "Sine", "InOut")
			animate(MenuScale, 0.28, { Scale = 1 }, "Back", "Out")
			animate(MenuGlow, 0.30, { ImageTransparency = 0.34 }, "Sine", "InOut")
		else
			MenuFrame.Position = base
			MenuGroup.GroupTransparency = 0
			MenuScale.Scale = 1
			MenuGlow.ImageTransparency = 0.34
		end
	else
		if Config.Motion then
			MenuFrame.Position = base
			animate(MenuFrame, 0.22, {
				Position = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale, base.Y.Offset + 10),
			}, "Quart", "In")
			animate(MenuGroup, 0.20, { GroupTransparency = 1 }, "Sine", "InOut")
			animate(MenuGlow, 0.20, { ImageTransparency = 1 }, "Sine", "InOut")
			local tw = animate(MenuScale, 0.22, { Scale = 0.95 }, "Quart", "In")
			if tw then
				tw.Completed:Once(function(tweenState)
					if tweenState == Enum.PlaybackState.Completed and not MenuOpen then
						MenuFrame.Visible = false
						MenuFrame.Position = MenuSavedPos
					end
				end)
			end
		else
			MenuFrame.Visible = false
			MenuFrame.Position = base
		end
	end
end

trackConnection(CloseButton.MouseButton1Click:Connect(function()
	setMenuOpen(false)
end))

-- F7 toggles the HUD settings panel; widgets can be dragged in that mode.
trackConnection(UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Config.MenuKey then
		setMenuOpen(not MenuOpen)
	end
end))
-- ============================================================================
-- Intro: watermark slide/fade/scale, other widgets stagger fade+scale
-- ============================================================================
local function playIntro()
	if Watermark.Visible then
		Watermark.Position = UDim2.fromOffset(14, -46)
		WmGroup.GroupTransparency = 1
		WmScale.Scale = 0.96
		if Config.Motion then
			animate(Watermark, 0.40, { Position = UDim2.fromOffset(14, 14) }, "Quart", "Out")
			animate(WmGroup, 0.34, { GroupTransparency = 0 }, "Sine", "InOut")
			animate(WmScale, 0.40, { Scale = 1 }, "Back", "Out")
		else
			Watermark.Position = UDim2.fromOffset(14, 14)
			WmGroup.GroupTransparency = 0
			WmScale.Scale = 1
		end
	end

	local introWidgets = {
		{ key = "ArrayList", frame = ArrayList, group = ArrayList, scale = widgetScales.ArrayList, delay = 0.05 },
		{ key = "Keybinds", frame = KeybindsCard, group = KeybindsCard, scale = widgetScales.Keybinds, delay = 0.09 },
		{ key = "KillFeed", frame = KillFeedCard, group = KillFeedCard, scale = widgetScales.KillFeed, delay = 0.13 },
		{ key = "TargetHUD", frame = TargetCard, group = TargetCard, scale = widgetScales.TargetHUD, delay = 0.17 },
		{ key = "Keystrokes", frame = KeystrokesFrame, group = KeystrokesFrame, scale = widgetScales.Keystrokes, delay = 0.21 },
	}
	for _, item in ipairs(introWidgets) do
		if item.frame.Visible then
			item.group.GroupTransparency = 1
			item.scale.Scale = 0.97
			local function show()
				if not item.frame.Parent or not item.frame.Visible then return end
				if not Config.MasterEnabled or not Config.Widgets[item.key] then return end
				animate(item.group, 0.30, { GroupTransparency = 0 }, "Quart", "Out")
				animate(item.scale, 0.32, { Scale = 1 }, "Quart", "Out")
			end
			if Config.Motion then
				task.delay(item.delay, show)
			else
				show()
			end
		end
	end
	introPending = false
end

-- ============================================================================
-- Render loop (gradients, kill feed timers, smooth target HP)
-- ============================================================================
local renderedHp = 0.858
local targetHp = 0.858
local gradientElapsed = 0

trackConnection(RunService.RenderStepped:Connect(function(dt)
	if Config.AnimateGradients then
		gradientElapsed = gradientElapsed + dt * Config.GradientSpeed
		for _, entry in ipairs(AnimatedGradients) do
			local shift = math.sin(gradientElapsed + entry.phase) * 0.32
			entry.gradient.Offset = Vector2.new(shift, 0)
		end
	end

	updateKillFeed()

	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.MaxHealth > 0 then
		targetHp = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
	end
	local speed = Config.Motion and 10 or 1000
	renderedHp = renderedHp + (targetHp - renderedHp) * (1 - math.exp(-dt * speed))
	if math.abs(renderedHp - targetHp) < 0.0005 then
		renderedHp = targetHp
	end
	HpFill.Size = UDim2.fromScale(renderedHp, 1)
	local hpText = string.format("%.1f%%", renderedHp * 100)
	if HpText.Text ~= hpText then
		HpText.Text = hpText
	end
end))

ScreenGui.Destroying:Connect(function()
	for _, conn in ipairs(Connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(Connections)
end)

-- ============================================================================
-- Kill watchers / state bridge
-- ============================================================================
local killWatchersStarted = false
local watchedDeaths = setmetatable({}, { __mode = "k" })

local function victimNameFor(char, plr)
	if plr then
		local display = plr.DisplayName
		if display and display ~= "" then return display end
		return plr.Name
	end
	return (char and char.Name) or "Target"
end

local function creditLocalKill(char, plr)
	if plr == LocalPlayer then return end
	local now = os.clock()
	local hit = false
	for i = #localShotHits, 1, -1 do
		local shot = localShotHits[i]
		if now - shot.t > 4 then
			table.remove(localShotHits, i)
		elseif (shot.char ~= nil and shot.char == char) or (shot.player ~= nil and shot.player == plr) then
			hit = true
		end
	end
	if hit then pushLocalKill(victimNameFor(char, plr)) end
end

local function watchHumanoid(char, plr)
	if not char or watchedDeaths[char] then return end
	watchedDeaths[char] = true
	task.spawn(function()
		local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
		if not hum then watchedDeaths[char] = nil; return end
		trackConnection(hum.Died:Connect(function()
			creditLocalKill(char, plr)
		end))
	end)
end

local function watchPlayerDeaths(plr)
	if plr.Character then watchHumanoid(plr.Character, plr) end
	trackConnection(plr.CharacterAdded:Connect(function(char) watchHumanoid(char, plr) end))
end

local function startKillWatchers()
	if killWatchersStarted then return end
	killWatchersStarted = true
	for _, plr in ipairs(Players:GetPlayers()) do watchPlayerDeaths(plr) end
	trackConnection(Players.PlayerAdded:Connect(watchPlayerDeaths))
	trackConnection(workspace.DescendantAdded:Connect(function(obj)
		if obj:IsA("Humanoid") and obj.Parent then
			local model = obj.Parent
			if Players:GetPlayerFromCharacter(model) == nil and not watchedDeaths[obj] then
				task.defer(function()
					if obj.Parent and not watchedDeaths[obj] then
						watchedDeaths[obj] = true
						trackConnection(obj.Died:Connect(function()
							creditLocalKill(model, nil)
						end))
					end
				end)
			end
		end
	end))
	task.spawn(function()
		local ok, list = pcall(function() return workspace:GetDescendants() end)
		if not ok or type(list) ~= "table" then return end
		for _, obj in ipairs(list) do
			if obj:IsA("Humanoid") and obj.Parent then
				local model = obj.Parent
				if Players:GetPlayerFromCharacter(model) == nil and not watchedDeaths[obj] then
					watchedDeaths[obj] = true
					trackConnection(obj.Died:Connect(function()
						creditLocalKill(model, nil)
					end))
				end
			end
		end
	end)
end

local function computeActiveModules(st)
	local list = {}
	for _, entry in ipairs(ACTIVE_MODULES) do
		if st[entry[1]] then list[#list + 1] = entry[2] end
	end
	return list
end

local function applyHudState(st)
	if not st then return end
	Config.MasterEnabled = st.hudEnabled ~= false
	Config.Widgets.Watermark = false -- BysterHub: Ixa island watermark replaces the HUD pill
	Config.Widgets.ArrayList = st.hudArrayList ~= false
	Config.Widgets.Keybinds = st.hudKeybinds ~= false
	Config.Widgets.KillFeed = st.hudKillFeed ~= false
	Config.Widgets.TargetHUD = st.hudTargetHUD ~= false
	Config.Widgets.Keystrokes = st.hudKeystrokes ~= false
	Config.AnimateGradients = st.hudAnimate ~= false
	Config.Motion = st.motion ~= false
	local instant = introPending or not themeInitialized
	for _, entry in ipairs(toggleSync) do
		local v = st[entry.key]
		if v ~= nil then entry.sync(v, instant) end
	end
	local idx = 1
	for i, theme in ipairs(Themes) do
		if theme.name == st.hudTheme then idx = i; break end
	end
	if Config.ThemeIndex ~= idx or not themeInitialized then
		applyTheme(idx, instant)
		themeInitialized = true
	end
	setActiveModules(computeActiveModules(st))
	refreshVisibility(instant)
end

local function resetPositions()
	for _, item in ipairs(DraggableWidgets) do
		if Config.Motion then
			animate(item.frame, 0.28, { Position = item.defaultPos }, "Quart", "Out")
		else
			item.frame.Position = item.defaultPos
		end
	end
end

local function cleanup()
	killWatchersStarted = false
	table.clear(watchedDeaths)
	for _, conn in ipairs(Connections) do
		if conn.Connected then pcall(function() conn:Disconnect() end) end
	end
	table.clear(Connections)
	if ScreenGui then pcall(function() ScreenGui:Destroy() end) end
end

startKillWatchers()
applyHudState(state)
playIntro()
local themeNames = {}
for _, theme in ipairs(Themes) do themeNames[#themeNames + 1] = theme.name end
return {
	applyState = applyHudState,
	resetPositions = resetPositions,
	cleanup = cleanup,
	themeList = themeNames,
}
end)
if okBuild and type(built) == "table" then return built end
add("HUD", "init failed: " .. tostring(built), true)
local function noop() end
return {
	applyState = noop,
	resetPositions = noop,
	cleanup = noop,
	themeList = { "BysterHub" },
}
end)()

applyState = function()
    -- aim
    if setSilent then setSilent(state.silent == true, true) end
    config.fovPx = math.clamp(tonumber(state.fovPx) or 200, 10, 2000)
    config.showFov = state.showFov and true or false
    config.wallCheck = state.wallCheck ~= false
    config.teamCheck = state.teamCheck and true or false
    config.includeNPCs = state.includeNPCs and true or false
    config.targetSCPs = state.targetSCPs and true or false
    config.targetPart = tostring(state.targetPart or "Auto")
    config.hitChance = math.clamp(tonumber(state.hitChance) or 100, 0, 100)
    config.headChance = math.clamp(tonumber(state.headChance) or 100, 0, 100)
    config.torsoChance = math.clamp(tonumber(state.torsoChance) or 100, 0, 100)
    config.rootChance = math.clamp(tonumber(state.rootChance) or 100, 0, 100)
    config.maxDistance = math.clamp(tonumber(state.maxDistance) or 900, 50, 2000)
    config.autoReload = state.autoReload and true or false
    config.raySpoof = state.raySpoof ~= false
    config.indicator = state.indicator ~= false
    if marker then marker.Color = SAKURA.accent end
    if fovRing then fovRing.Color = SAKURA.accent end
    if fovRingGui then
        local s = fovRingGui:FindFirstChildOfClass("UIStroke")
        if s then s.Color = SAKURA.accent end
    end
    if markerGui then
        local s = markerGui:FindFirstChildOfClass("UIStroke")
        if s then s.Color = SAKURA.accent end
    end
    -- visuals
    config.esp = state.esp and true or false
    config.boxes = state.boxes and true or false
    config.tracers = state.tracers and true or false
    config.team = state.team and true or false
    config.flower = state.flower and true or false
    config.espTeamCheck = state.espTeamCheck and true or false
    config.espMaxDistance = math.clamp(tonumber(state.espMaxDistance) or 900, 50, 5000)
    config.espSpin = math.clamp(tonumber(state.espSpin) or 0, 0, 720)
    config.chams = state.chams and true or false
    config.chamsWalls = state.chamsWalls ~= false
    config.scpEsp = state.scpEsp and true or false
    config.scpEspNames = state.scpEspNames ~= false
    if not config.esp then hideAllEsp() end
    if not config.chams and chamsActive then clearChams() end
    if not config.scpEsp then F.clearScpEsp() end
    local wasSkin = config.weaponSkin
    config.weaponSkin = state.weaponSkin and true or false
    config.weaponSkinName = tostring(state.weaponSkinName or "Obsidian")
    config.weaponMaterial = tostring(state.weaponMaterial or "Default")
    config.weaponTintOn = state.weaponTintOn and true or false
    config.weaponTint = tostring(state.weaponTint or "White")
    config.weaponRainbow = state.weaponRainbow and true or false
    config.weaponRainbowSpeed = math.clamp(tonumber(state.weaponRainbowSpeed) or 1, 0.1, 10)
    if wasSkin and not config.weaponSkin then F.restoreWeaponSkins() end
    if config.weaponSkin then F.applyWeaponSkins(true) end
    -- world
    config.fullbright = state.fullbright and true or false
    config.noFog = state.noFog and true or false
    applyWorld()
    -- player / combat
    config.spoof = state.spoof ~= false
    config.speedHack = state.speedHack and true or false
    config.speedMult = math.clamp(tonumber(state.speedMult) or 15, 10, 20)
    local uiSpeed
    if config.speedHack then
        uiSpeed = math.clamp(math.floor(realBaseline * config.speedMult / 10 + 0.5), MIN_SPEED, walkCap)
    else
        uiSpeed = math.clamp(tonumber(state.speed) or realBaseline, MIN_SPEED, walkCap)
    end
    if not config.speedHack and state.speed ~= uiSpeed then state.speed = uiSpeed end
    local sliderMoved = lastUiSpeed ~= nil and uiSpeed ~= lastUiSpeed
    lastUiSpeed = uiSpeed
    if diagRunning then
        -- the speed diagnostic owns WalkSpeed for its hold phase
        config.speedOn = (state.speedOn or state.speedHack) and true or false
        config.speed = uiSpeed
        speedEngaged = false
    else
        local speedWas = config.speedOn
        local engagedWas = speedEngaged
        config.speedOn = (state.speedOn or state.speedHack) and true or false
        config.speed = uiSpeed
        if not config.speedOn then
            if speedWas or engagedWas then
                speedEngaged = false
                restoreSpeed()
                add("SPEED", string.format("bypass OFF, real WalkSpeed restored to %.2f", realBaseline), true)
            end
            speedEngaged = false
        else
            if not engagedWas then
                captureBaseline()
                speedEngaged = true
                spoofReadLogged = false
                applySpeed(true)
                add("SPEED", string.format("bypass ON target=%.0f real=%.2f spoof=%.2f cap=%d",
                    config.speed, tonumber(realWalk(currentHumanoid())) or -1, spoofValue, walkCap), true)
            elseif sliderMoved or not speedWas then
                spoofReadLogged = false
                applySpeed(true)
                add("SPEED", string.format("slider target=%.0f real=%.2f spoof=%.2f cap=%d",
                    config.speed, tonumber(realWalk(currentHumanoid())) or -1, spoofValue, walkCap), true)
            else
                applySpeed(false)
            end
        end
    end
    config.noclip = state.noclip and true or false
    config.antiSlowdown = state.antiSlowdown and true or false
    config.flySpeed = math.clamp(tonumber(state.flySpeed) or 35, 5, 100)
    config.flingPower = math.clamp(tonumber(state.flingPower) or 300, 100, 600)
    config.flingRadius = math.clamp(tonumber(state.flingRadius) or 7, 1, 30)
    F.FlingV2.FlingPower = config.flingPower
    F.FlingV2.FlingRadius = config.flingRadius
    local wantFlingV2 = state.flingV2 and true or false
    if wantFlingV2 ~= F.FlingV2.Active then F.setFlingV2(wantFlingV2) end
    if state.fling and not F.isFlinging() then F.startFling()
    elseif not state.fling and F.isFlinging() then F.unfling() end
    config.fling = state.fling and true or false
    config.flingV2 = F.FlingV2.Active
    local wantFly = state.fly and true or false
    if wantFly ~= F.isFly() then F.setFly(wantFly) end
    config.fly = F.isFly()
    config.antiAfk = state.antiAfk and true or false
    -- extras
    local wasAntiName = config.antiNameTag
    config.antiNameTag = state.antiNameTag and true or false
    if wasAntiName ~= config.antiNameTag then F.applyAntiNameTag() end
    local wasFall = config.fallReducer
    config.fallReducer = state.fallReducer and true or false
    if config.fallReducer and not wasFall then F.updateFallParams() end
    config.autoBuy = state.autoBuy and true or false
    config.autoBuyItem = tostring(state.autoBuyItem or "M9")
    config.autoHatch = state.autoHatch and true or false
    config.interactHack = state.interactHack and true or false
    config.interactPrompt = state.interactPrompt and true or false
    F.refreshCollision()
    -- spoof stays armed whenever the humanoid spoof option is on
    walkSpoofOn = config.spoof
    pcall(C.applyState, state)
    pcall(HUD.applyState, state)
end

--==============================================================
-- gun payload detection + rewrite
--==============================================================
local function isPoint(t)
    return type(t) == "table"
        and type(t[1]) == "number" and type(t[2]) == "number" and type(t[3]) == "number"
end

local function isGunPayload(payload)
    if type(payload) ~= "table" then return false end
    if not isPoint(payload[1]) then return false end
    local count = 0
    for k, v in pairs(payload) do
        if type(k) ~= "number" or not isPoint(v) then return false end
        count = count + 1
    end
    return count >= 1 and count == #payload
end

local function rewritePayload(payload, point)
    local out = {}
    for k, v in pairs(payload) do
        if isPoint(v) then
            out[k] = { point.X, point.Y, point.Z }
        else
            out[k] = v
        end
    end
    return out
end

-- Pure Lua only: safe to call from inside the __namecall hook. Lines go into
-- pendingLogs and are written by add() from RenderStepped.
local typeofFn = typeof or type

local function logShot(target, pellets, partName, argCount, rayOn)
    shotsWithTarget = shotsWithTarget + 1
    lastTargetName = target.name
    local now = os.clock()
    for i = #localShotHits, 1, -1 do
        if now - localShotHits[i].t > 5 then table.remove(localShotHits, i) end
    end
    if target.character or target.player then
        localShotHits[#localShotHits + 1] = {
            char = target.character, player = target.player,
            name = target.name, t = now,
        }
        if #localShotHits > 32 then table.remove(localShotHits, 1) end
    end
    if now - lastShotLog >= 0.25 or shotsWithTarget <= 5 then
        lastShotLog = now
        queueLog("SHOT", string.format("-> Aim(%s) dist=%.0f off=%.0fpx pellets=%d part=%s args=%d ray=%s #%d",
            target.name, target.dist, math.sqrt(target.score), pellets,
            partName or "kept", argCount or 0, rayOn and "spoof" or "off", shotsWithTarget), false)
    end
end

--==============================================================
-- hooks: single __namecall wrapper (silent aim + client kick guard)
--
-- CRITICAL executor rule: the hook body must not perform ANY Instance
-- method call (self:IsA, :FindFirstChild, :WorldToViewportPoint, ...)
-- before calling oldNamecall, and no pcall<>(add/print/writefile) either.
-- Nested namecalls/executor APIs clobber the namecall state and make
-- oldNamecall run the wrong method on the wrong object. The target is
-- therefore precomputed every RenderStepped; the hook only reads the
-- plain cached table and rebuilds the payload with pure Lua.
--==============================================================
local function installHooks()
    if hooksInstalled then return true end
    if type(hookmetamethodFn) ~= "function" or type(namecallFn) ~= "function" then
        add("HOOK", "FAILED: executor lacks hookmetamethod/getnamecallmethod", true)
        return false
    end

    hookWrapper = function(self, ...)
        local method = namecallFn()
        if not isCaller() then
            if method == "Kick" and self == LP then
                local msg = fmtArgs(...)
                lastKick = msg
                guardBlocks = guardBlocks + 1
                queueLog("KICK", "blocked client Kick(" .. msg .. ")", true)
                return nil
            end
            if method == "Destroy" and self == LP then
                guardBlocks = guardBlocks + 1
                queueLog("GUARD", "blocked LocalPlayer:Destroy()", true)
                return nil
            end
            if method == "ClearAllChildren" then
                local g = guardRefs
                if self == g.ws or self == g.rs or self == g.sg or self == g.sp
                    or self == g.pg or self == g.ps or self == g.lr then
                    guardBlocks = guardBlocks + 1
                    queueLog("GUARD", "blocked ClearAllChildren wipe", true)
                    return nil
                end
            end
            if self == guardRefs.lr and (method == "InvokeServer" or method == "FireServer") then
                local code = ...
                if type(code) == "number" and (code == 0 or code == 1 or code == 2
                    or code == 3 or code == 11 or code == 17) then
                    guardBlocks = guardBlocks + 1
                    queueLog("GUARD", "blocked LoadstringRemote:" .. method
                        .. "(" .. tostring(code) .. ") report", true)
                    return nil
                end
            end
            if method == "FireServer" and guardRefs.interact and self == guardRefs.interact then
                local first = ...
                if type(first) == "number" and first == -11 then
                    guardBlocks = guardBlocks + 1
                    queueLog("GUARD", "blocked Interact:FireServer(-11) clear+kick sequence", true)
                    return nil
                end
            end
            if spoofRay and enabled and self == camRef
                and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
                raySpoofAt = os.clock()
                return Ray.new(spoofRay.origin, spoofRay.dir)
            end
            if method == "FireServer" and enabled then
                local payload = ...
                local payloadIndex = isGunPayload(payload) and 1 or nil
                if not payloadIndex then
                    local second = select(2, ...)
                    if isGunPayload(second) then
                        payloadIndex = 2
                        payload = second
                    end
                end
                if payloadIndex then
                    gunPayloads = gunPayloads + 1
                    local target = currentTarget
                    local plan = aimRayCache
                    if target and target.pos and plan and plan.valid and plan.clear
                        and plan.part and aimRayReady then
                        local argCount = select("#", ...)
                        -- The game built this shot from the spoofed camera ray:
                        -- its points, hit part and aux args already agree. Do not
                        -- patch the payload a second time.
                        if spoofRay and (os.clock() - raySpoofAt) < 0.25 then
                            logShot(target, #payload, "ray", argCount, true)
                            return oldNamecall(self, ...)
                        end
                        redirected = redirected + 1
                        local args = table.pack(...)
                        args[payloadIndex] = rewritePayload(payload, plan.pos)
                        local partName = "kept"
                        if payloadIndex == 1 and args.n >= 3 and typeofFn(args[3]) == "Instance" then
                            args[3] = plan.part
                            partName = plan.partName or "part"
                        end
                        logShot(target, #payload, partName, args.n, spoofRay ~= nil)
                        return oldNamecall(self, table.unpack(args, 1, args.n))
                    end
                end
            end
        end
        return oldNamecall(self, ...)
    end

    local okH, prev = pcall(hookmetamethodFn, game, "__namecall", hookWrapper)
    if not okH then
        hookWrapper = nil
        add("HOOK", "FAILED: hookmetamethod error: " .. tostring(prev), true)
        return false
    end
    oldNamecall = prev
    hooksInstalled = true
    add("HOOK", "installed via hookmetamethod: single __namecall wrapper (Head redirect + Kick guard)", true)
    return true
end

local function removeHooks()
    if not hooksInstalled then return end
    pcall(function()
        if oldNamecall then hookmetamethodFn(game, "__namecall", oldNamecall) end
    end)
    hooksInstalled = false
    oldNamecall = nil
    hookWrapper = nil
    add("HOOK", "removed", true)
end

--==============================================================
-- render loop: target preview + indicator + NPC cache
--==============================================================
local function flushPendingLogs()
    if #pendingLogs == 0 then return end
    local q = pendingLogs
    pendingLogs = {}
    for _, item in ipairs(q) do
        add(item[1], item[2], item[3])
    end
end

local scpEspAt = 0
renderConn = RunService.RenderStepped:Connect(function(dt)
    if stopped then return end
    flushPendingLogs()
    if os.clock() - guardRefsAt >= 1 then refreshGuardRefs() end
    dt = dt or 0
    espAngle = (espAngle + (tonumber(config.espSpin) or 90) * dt) % 360
    pcall(updateESP, dt)
    pcall(updateChams, dt)
    if os.clock() - scpEspAt >= 0.5 then
        scpEspAt = os.clock()
        pcall(F.updateScpEsp)
    end
    if config.weaponSkin then pcall(F.applyWeaponSkins, false) end
    if menuTick then pcall(menuTick, dt) end
    if not enabled then
        currentTarget = nil
        aimRayCache = nil
        aimRayReady = false
        spoofRay = nil
        camRef = nil
        updateIndicator(nil)
        return
    end
    if config.includeNPCs and os.clock() - npcCacheAt >= 1 then
        npcCacheAt = os.clock()
        pcall(refreshNPCs)
    end
    local toolEquipped = false
    local lcNow = LP and LP.Character
    if lcNow then
        local okT, toolNow = pcall(function() return lcNow:FindFirstChildOfClass("Tool") end)
        toolEquipped = okT and toolNow ~= nil
    end
    local ok, target = pcall(findTarget)
    currentTarget = ok and target or nil
    aimRayCache = nil
    aimRayReady = false
    if currentTarget then
        local okRay, ray = pcall(computeAimRay, currentTarget)
        if okRay and ray then
            aimRayCache = ray
            aimRayReady = ray.valid and ray.clear and toolEquipped
            if config.raySpoof ~= false and aimRayReady then
                spoofRay = ray
                camRef = workspace.CurrentCamera
            else
                spoofRay = nil
                camRef = nil
            end
        else
            spoofRay = nil
            camRef = nil
        end
    else
        spoofRay = nil
        camRef = nil
    end
    updateIndicator(currentTarget)
end)

--==============================================================
-- public API
--==============================================================
local api = {}
api.version = VERSION
api.config = config

function api.teleport(x, y, z)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return false end
    F.advancedTeleport(x, y, z)
    return true
end

function api.fly(on)
    if on == nil then on = not F.isFly() end
    F.setFly(on and true or false)
    if refreshMenu then refreshMenu() end
    return F.isFly()
end

setSilent = function(on, doLog)
    on = on and true or false
    if stopped and on then return false end
    if on == enabled then return on end
    if on then
        if not indexHooked then installIndexHook() end
        if not hooksInstalled then installHooks() end
        enabled = true
        if doLog then
            add("STATE", string.format("silent aim ON fovPx=%d radiusPx=%.0f", config.fovPx, fovRadiusPx()), true)
        end
    else
        enabled = false
        currentTarget = nil
        aimRayCache = nil
        aimRayReady = false
        spoofRay = nil
        camRef = nil
        updateIndicator(nil)
        if doLog then add("STATE", "silent aim OFF", true) end
    end
    return enabled
end

function api.on()
    setSilent(true, true)
    state.silent = enabled
    if refreshMenu then refreshMenu() end
    return enabled
end

function api.off()
    setSilent(false, true)
    state.silent = enabled
    if refreshMenu then refreshMenu() end
end

function api.toggle()
    if enabled then api.off() else api.on() end
    return enabled
end

function api.fov(px)
    px = tonumber(px)
    if not px then return config.fovPx end
    px = math.clamp(px, 10, 2000)
    config.fovPx = px
    state.fovPx = px
    updateIndicator(currentTarget)
    add("STATE", string.format("fovPx=%d (radius %.0f px at current viewport)", px, fovRadiusPx()), true)
    if refreshMenu then refreshMenu() end
    return px
end

function api.showFov(on)
    if on == nil then on = not (config.showFov ~= false) end
    config.showFov = on and true or false
    state.showFov = config.showFov
    updateIndicator(currentTarget)
    add("STATE", "showFov=" .. tostring(config.showFov), true)
    if refreshMenu then refreshMenu() end
    return config.showFov
end

local function clearEspGui()
    for plr, entry in pairs(espEntries) do
        if entry and entry.destroy then entry.destroy() end
        espEntries[plr] = nil
    end
    if espGui then
        pcall(function() espGui:Destroy() end)
        espGui = nil
    end
end

function api.esp(on)
    if on == nil then on = not (config.esp ~= false) end
    config.esp = on and true or false
    state.esp = config.esp
    if not config.esp then hideAllEsp() end
    add("STATE", "esp=" .. tostring(config.esp), true)
    if refreshMenu then refreshMenu() end
    return config.esp
end

function api.espSet(opts)
    if type(opts) ~= "table" then return config end
    for k, v in pairs(opts) do
        if k == "boxes" or k == "tracers" or k == "team" or k == "flower" or k == "esp"
            or k == "espTeamCheck" or k == "chams" or k == "chamsWalls" then
            config[k] = v and true or false
            state[k] = config[k]
        elseif k == "espMaxDistance" or k == "espSpin" then
            config[k] = tonumber(v) or config[k]
            state[k] = config[k]
        end
    end
    if not config.esp then hideAllEsp() end
    add("STATE", string.format("esp=%s boxes=%s tracers=%s team=%s flower=%s maxDist=%s spin=%s",
        tostring(config.esp), tostring(config.boxes), tostring(config.tracers),
        tostring(config.team), tostring(config.flower),
        tostring(config.espMaxDistance), tostring(config.espSpin)), true)
    if refreshMenu then refreshMenu() end
    return config
end

function api.espState()
    local count = 0
    for _ in pairs(espEntries) do count = count + 1 end
    return {
        esp = config.esp, boxes = config.boxes, tracers = config.tracers,
        team = config.team, flower = config.flower,
        espMaxDistance = config.espMaxDistance, espSpin = config.espSpin,
        entries = count,
    }
end

function api.speed(v)
    if v == nil then
        return string.format("speedOn=%s engaged=%s speed=%s real=%s baseline=%.2f spoof=%s cap=%d hits=%d diag=%s",
            tostring(config.speedOn), tostring(speedEngaged), tostring(config.speed),
            tostring(realWalk(currentHumanoid())), realBaseline, tostring(spoofValue),
            walkCap, spoofHits, tostring(diagResult or diagStatus))
    end
    v = tonumber(v)
    if not v then return false end
    cancelSpeedDiag()
    v = math.clamp(v, MIN_SPEED, walkCap)
    state.speed = v
    state.speedOn = true
    if not speedEngaged then captureBaseline() end
    config.speed = v
    config.speedOn = true
    config.spoof = state.spoof ~= false
    walkSpoofOn = config.spoof
    speedEngaged = true
    lastUiSpeed = v
    spoofReadLogged = false
    applySpeed(true)
    if refreshMenu then refreshMenu() end
    add("SPEED", string.format("api target=%.1f real=%s spoofRead=%.1f cap=%d engaged=true",
        v, tostring(realWalk(currentHumanoid())), spoofValue, walkCap), true)
    return true
end

function api.speedOff()
    cancelSpeedDiag()
    state.speedOn = false
    config.speedOn = false
    speedEngaged = false
    walkSpoofOn = config.spoof ~= false
    restoreSpeed()
    if refreshMenu then refreshMenu() end
    add("SPEED", "speed bypass OFF, real WalkSpeed restored (spoof still armed)", true)
    return true
end

function api.speedDiag()
    return runSpeedDiag()
end

function api.speedState()
    return {
        on = config.speedOn,
        engaged = speedEngaged,
        spoofArmed = walkSpoofOn,
        speed = config.speed,
        slider = state.speed,
        realWalkSpeed = realWalk(currentHumanoid()),
        realBaseline = realBaseline,
        spoofValue = spoofValue,
        spoofHits = spoofHits,
        lockedGameWrites = lockedGameWrites,
        cap = walkCap,
        diagRunning = diagRunning,
        diagStatus = diagStatus,
        diagResult = diagResult,
        guardBlocks = guardBlocks,
        indexHooked = indexHooked,
    }
end

function api.setTarget(name)
    if name == nil or name == "" then
        manualTarget = nil
        add("STATE", "manual target cleared (auto)", true)
        return true
    end
    name = tostring(name)
    local low = string.lower(name)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and (string.lower(plr.Name) == low
            or (plr.DisplayName and string.lower(plr.DisplayName) == low)) then
            manualTarget = string.lower(plr.Name)
            add("STATE", "manual target locked: " .. plr.Name, true)
            return true
        end
    end
    add("STATE", "setTarget: player not found: " .. name, true)
    return false
end

function api.state()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    local locked = currentTarget and string.format("%s dist=%.0f off=%.0fpx",
        currentTarget.name, currentTarget.dist, math.sqrt(currentTarget.score)) or "none"
    local info = string.format(
        "enabled=%s viewport=%sx%s fovPx=%d radiusPx=%.0f maxDist=%d teamCheck=%s wallCheck=%s includeNPCs=%s manual=%s locked=%s gunPayloads=%d redirected=%d shots=%d kick=%s guard=%d esp=%s speedOn=%s speed=%s realWS=%s spoofWS=%s hits=%d cap=%d diag=%s chams=%s fullbright=%s noclip=%s",
        tostring(enabled), tostring(vp and vp.X), tostring(vp and vp.Y),
        config.fovPx, fovRadiusPx(), config.maxDistance,
        tostring(config.teamCheck), tostring(config.wallCheck), tostring(config.includeNPCs),
        tostring(manualTarget), locked, gunPayloads, redirected, shotsWithTarget, tostring(lastKick),
        guardBlocks, tostring(config.esp), tostring(config.speedOn), tostring(config.speed),
        tostring(realWalk(currentHumanoid())), tostring(spoofValue), spoofHits, walkCap,
        tostring(diagResult or diagStatus),
        tostring(config.chams), tostring(config.fullbright), tostring(config.noclip))
    add("STATE", info, true)
    return info
end

function api.stats()
    return {
        gunPayloads = gunPayloads,
        redirected = redirected,
        shotsWithTarget = shotsWithTarget,
        lastTarget = lastTargetName,
        enabled = enabled,
        fovPx = config.fovPx,
        radiusPx = fovRadiusPx(),
        lastKick = lastKick,
        guardBlocks = guardBlocks,
        walkCap = walkCap,
        spoofValue = spoofValue,
        spoofHits = spoofHits,
        diagRunning = diagRunning,
        diagResult = diagResult,
    }
end

function api.report()
    local out = {}
    out[#out + 1] = string.format("=== SCP HEAD SILENT AIM REPORT v%s ===", VERSION)
    out[#out + 1] = string.format("time=%.3f place=%s user=%s",
        os.clock(), tostring(game.PlaceId), tostring(LP and LP.Name))
    out[#out + 1] = string.format("enabled=%s fovPx=%d radiusPx=%.0f teamCheck=%s wallCheck=%s includeNPCs=%s manual=%s",
        tostring(enabled), config.fovPx, fovRadiusPx(), tostring(config.teamCheck),
        tostring(config.wallCheck), tostring(config.includeNPCs), tostring(manualTarget))
    out[#out + 1] = string.format("gunPayloads=%d redirected=%d shotsWithTarget=%d lastTarget=%s kick=%s guard=%d",
        gunPayloads, redirected, shotsWithTarget, tostring(lastTargetName), tostring(lastKick), guardBlocks)
    out[#out + 1] = string.format("speedOn=%s speed=%s realWS=%s spoofWS=%s spoofHits=%d cap=%d diag=%s",
        tostring(config.speedOn), tostring(config.speed), tostring(realWalk(currentHumanoid())),
        tostring(spoofValue), spoofHits, walkCap, tostring(diagResult or diagStatus))
    out[#out + 1] = "-- log --"
    for _, l in ipairs(lines) do out[#out + 1] = l end
    local text = table.concat(out, "\n") .. "\n"
    pcall(print, text)
    if type(setclipboardFn) == "function" then pcall(setclipboardFn, text) end
    if type(writefileFn) == "function" then pcall(writefileFn, REPORT_FILE, text) end
    return text
end

function api.stop()
    if stopped then return end
    stopped = true
    enabled = false
    currentTarget = nil
    spoofRay = nil
    camRef = nil
    diagGeneration = diagGeneration + 1
    diagRunning = false
    stopSpeedWalk()
    if renderConn then
        pcall(function() renderConn:Disconnect() end)
        renderConn = nil
    end
    if heartConn then
        pcall(function() heartConn:Disconnect() end)
        heartConn = nil
    end
    if stopMenuConn then pcall(stopMenuConn) end
    -- restore player / world state before removing hooks
    config.speedOn = false
    speedEngaged = false
    config.noclip = false
    config.fullbright = false
    config.noFog = false
    walkSpoofOn = false
    pcall(restoreSpeed)
    pcall(restoreWorld)
    pcall(restoreFov)
    pcall(setNoclip, false)
    pcall(F.setFly, false)
    pcall(F.unfling)
    pcall(F.setFlingV2, false)
    pcall(F.restoreWeaponSkins)
    pcall(F.clearScpEsp)
    pcall(C.cleanup)
    pcall(HUD.cleanup)
    if AuraV2 then pcall(AuraV2.stop) end
    if CameraFov then pcall(CameraFov.stop) end
    table.clear(localShotHits)
    if fovGui then pcall(function() fovGui:Destroy() end) end
    fovGui, fovRingGui, markerGui = nil, nil, nil
    config.antiNameTag = false
    pcall(F.applyAntiNameTag)
    pcall(clearChams)
    for _, obj in ipairs({ marker, fovRing }) do
        if obj then
            pcall(function()
                obj.Visible = false
                if obj.Destroy then
                    obj:Destroy()
                elseif obj.Remove then
                    obj:Remove()
                end
            end)
        end
    end
    marker, fovRing = nil, nil
    clearEspGui()
    if destroyMenuGui then pcall(destroyMenuGui) end
    for _, c in ipairs(menuConns) do
        pcall(function() c:Disconnect() end)
    end
    menuConns = {}
    removeHooks()
    removeIndexHook()
    flushPendingLogs()
    add("STOP", "Byster Hub stopped, hooks restored", true)
    api.report()
    if env.SilentAim == api then env.SilentAim = nil end
end

env.SilentAim = api

--==============================================================
-- SCP.txt menu-section modules (AuraV2 + CameraFov), ported inside engine scope
--==============================================================
AuraV2 = (function()
    local AURA_TEXTURES = {
        angel = "rbxassetid://243660364",      -- PARTICE Light ray
        spark = "rbxassetid://6508928742",     -- light burst
        smoke = "rbxassetid://4231233461",     -- smoke2
        orbit = "rbxassetid://14641036736",    -- FLAME PARTICLE
        starfall = "rbxassetid://11676151428",   -- Star [Flipbook Particle]
        snowfall = "rbxassetid://2861799",       -- Snow
        firestorm = "rbxassetid://5872447086",   -- firetest
        halo = "rbxassetid://18350947061",       -- Impact Ring [Flipbook Particle]
        shockwave = "rbxassetid://9872919636",   -- Solid shockwave [Flipbook Particle]
        flash = "rbxassetid://12156297119",      -- Flash [Flipbook Particle]
        sparkle = "rbxassetid://8733731095",     -- Pixel effect [Flipbook particle]
        fumes = "rbxassetid://13346862770",      -- Smoke 2 [Particle Flipbook]
        ember = "rbxassetid://5872450583",       -- firetest2
        pulse = "rbxassetid://11817698226",      -- Pixel shockwave [Flipbook particle]
    }
    local AURA_COLORS = {
        White  = Color3.fromRGB(255, 255, 255),
        Red    = Color3.fromRGB(255, 74, 92),
        Cyan   = Color3.fromRGB(72, 228, 255),
        Gold   = Color3.fromRGB(255, 206, 92),
        Violet = Color3.fromRGB(176, 98, 255),
    }
    local FLIPBOOK_IDS = {
        ["13448020277"] = true, ["12001282309"] = true, ["8733414465"] = true,
        ["12360899465"] = true, ["12360893247"] = true,
    }
    local STYLES = {
        angel = {
            nodes = 4, radius = 2.4, height = 0.35, spin = 0.7, bob = 0.28,
            rate = 16, lifetime = NumberRange.new(1.4, 2.4),
            speed = NumberRange.new(1.2, 2.6), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 1.7, 0), drag = 1.2,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.45),
                NumberSequenceKeypoint.new(0.35, 1.5),
                NumberSequenceKeypoint.new(0.8, 1.9),
                NumberSequenceKeypoint.new(1, 0.1),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.15),
                NumberSequenceKeypoint.new(0.35, 0.35),
                NumberSequenceKeypoint.new(0.75, 0.6),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-45, 45),
            orientation = Enum.ParticleOrientation.FacingCamera,
        },
        spark = {
            nodes = 6, radius = 2.1, height = 0.15, spin = 1.4, bob = 0.18,
            rate = 30, lifetime = NumberRange.new(0.45, 0.95),
            speed = NumberRange.new(3, 6.5), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, -2.2, 0), drag = 2.4,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.2),
                NumberSequenceKeypoint.new(0.2, 0.85),
                NumberSequenceKeypoint.new(1, 0.05),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.55, 0.25),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-200, 200),
            orientation = Enum.ParticleOrientation.FacingCamera,
        },
        smoke = {
            nodes = 4, radius = 2.3, height = 0.25, spin = 0.35, bob = 0.3,
            rate = 9, lifetime = NumberRange.new(2.2, 3.4),
            speed = NumberRange.new(0.4, 1.4), spread = Vector2.new(38, 24),
            accel = Vector3.new(0, 1.0, 0), drag = 0.8,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1.8),
                NumberSequenceKeypoint.new(0.5, 3.6),
                NumberSequenceKeypoint.new(1, 5.2),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.55),
                NumberSequenceKeypoint.new(0.45, 0.42),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 0.12, lightInfluence = 1,
            rotSpeed = NumberRange.new(-18, 18),
            orientation = Enum.ParticleOrientation.FacingCamera,
            emissionDirection = Enum.NormalId.Top,
        },
        orbit = {
            nodes = 3, radius = 2.8, height = 0.1, spin = 2.4, bob = 0.12,
            rate = 24, lifetime = NumberRange.new(0.8, 1.35),
            speed = NumberRange.new(0.4, 1.4), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 0.55, 0), drag = 1.0,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.35),
                NumberSequenceKeypoint.new(0.4, 1.15),
                NumberSequenceKeypoint.new(1, 0.05),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.5, 0.28),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-140, 140),
            orientation = Enum.ParticleOrientation.VelocityParallel,
        },
        starfall = {
            nodes = 5, radius = 2.2, height = 0.2, spin = 0.55, bob = 0.35,
            rate = 14, lifetime = NumberRange.new(1.8, 3.0),
            speed = NumberRange.new(0.6, 1.8), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, -1.2, 0), drag = 1.5,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.5),
                NumberSequenceKeypoint.new(0.35, 1.4),
                NumberSequenceKeypoint.new(0.8, 1.8),
                NumberSequenceKeypoint.new(1, 0.2),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.35, 0.35),
                NumberSequenceKeypoint.new(0.75, 0.6),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-90, 90),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(10, 16),
        },
        snowfall = {
            nodes = 6, radius = 2.0, height = 0.6, spin = 0.35, bob = 0.2,
            rate = 12, lifetime = NumberRange.new(2.5, 4.0),
            speed = NumberRange.new(0.5, 1.5), spread = Vector2.new(45, 25),
            accel = Vector3.new(0, -1.8, 0), drag = 0.9,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.25),
                NumberSequenceKeypoint.new(0.5, 0.75),
                NumberSequenceKeypoint.new(1, 0.2),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.1),
                NumberSequenceKeypoint.new(0.4, 0.4),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 0.35, lightInfluence = 0.9,
            rotSpeed = NumberRange.new(-50, 50),
            orientation = Enum.ParticleOrientation.FacingCamera,
        },
        firestorm = {
            nodes = 4, radius = 1.3, height = 0.3, spin = 1.2, bob = 0.25,
            rate = 20, lifetime = NumberRange.new(0.8, 1.5),
            speed = NumberRange.new(1.5, 3.2), spread = Vector2.new(60, 35),
            accel = Vector3.new(0, 2.4, 0), drag = 1.3,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1.6),
                NumberSequenceKeypoint.new(0.4, 2.6),
                NumberSequenceKeypoint.new(1, 0.3),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.1),
                NumberSequenceKeypoint.new(0.3, 0.3),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-180, 180),
            orientation = Enum.ParticleOrientation.FacingCamera,
            emissionDirection = Enum.NormalId.Top,
        },
        halo = {
            nodes = 2, radius = 1.5, height = 0.0, spin = 0.9, bob = 0.1,
            rate = 6, lifetime = NumberRange.new(1.2, 2.0),
            speed = NumberRange.new(0.2, 0.6), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 0.3, 0), drag = 2.0,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1.6),
                NumberSequenceKeypoint.new(0.5, 2.4),
                NumberSequenceKeypoint.new(1, 0.1),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.15),
                NumberSequenceKeypoint.new(0.5, 0.5),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(0, 0),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(8, 12),
        },
        shockwave = {
            nodes = 2, radius = 0.9, height = 0.1, spin = 0.6, bob = 0.05,
            rate = 4, lifetime = NumberRange.new(0.7, 1.1),
            speed = NumberRange.new(0.4, 0.9), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 0, 0), drag = 2.6,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 2.2),
                NumberSequenceKeypoint.new(0.5, 3.2),
                NumberSequenceKeypoint.new(1, 0.2),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.25),
                NumberSequenceKeypoint.new(0.5, 0.6),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(0, 0),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(12, 18),
        },
        flash = {
            nodes = 3, radius = 1.2, height = 0.4, spin = 1.6, bob = 0.2,
            rate = 8, lifetime = NumberRange.new(0.25, 0.55),
            speed = NumberRange.new(0.1, 0.4), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 0, 0), drag = 3.0,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1.8),
                NumberSequenceKeypoint.new(0.4, 3.4),
                NumberSequenceKeypoint.new(1, 0.05),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.4, 0.4),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-60, 60),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(16, 24),
        },
        sparkle = {
            nodes = 6, radius = 2.5, height = 0.3, spin = 1.8, bob = 0.3,
            rate = 18, lifetime = NumberRange.new(0.5, 1.0),
            speed = NumberRange.new(1.4, 3.0), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, -0.8, 0), drag = 2.2,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.3),
                NumberSequenceKeypoint.new(0.4, 0.9),
                NumberSequenceKeypoint.new(1, 0.05),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.3, 0.3),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-220, 220),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(14, 20),
        },
        fumes = {
            nodes = 4, radius = 2.2, height = 0.1, spin = 0.25, bob = 0.35,
            rate = 7, lifetime = NumberRange.new(2.6, 4.0),
            speed = NumberRange.new(0.3, 1.0), spread = Vector2.new(35, 22),
            accel = Vector3.new(0, 0.9, 0), drag = 0.7,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 2.0),
                NumberSequenceKeypoint.new(0.5, 4.2),
                NumberSequenceKeypoint.new(1, 5.6),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.6),
                NumberSequenceKeypoint.new(0.45, 0.45),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 0.05, lightInfluence = 1,
            rotSpeed = NumberRange.new(-12, 12),
            orientation = Enum.ParticleOrientation.FacingCamera,
            emissionDirection = Enum.NormalId.Top,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(8, 12),
        },
        ember = {
            nodes = 4, radius = 1.1, height = 0.15, spin = 1.6, bob = 0.22,
            rate = 18, lifetime = NumberRange.new(0.6, 1.2),
            speed = NumberRange.new(1.0, 2.6), spread = Vector2.new(55, 30),
            accel = Vector3.new(0, 1.6, 0), drag = 1.8,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.3),
                NumberSequenceKeypoint.new(0.4, 0.9),
                NumberSequenceKeypoint.new(1, 0.1),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.05),
                NumberSequenceKeypoint.new(0.35, 0.35),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(-160, 160),
            orientation = Enum.ParticleOrientation.FacingCamera,
            emissionDirection = Enum.NormalId.Top,
        },
        pulse = {
            nodes = 2, radius = 1.4, height = 0.25, spin = 1.1, bob = 0.08,
            rate = 5, lifetime = NumberRange.new(0.6, 0.9),
            speed = NumberRange.new(0.2, 0.6), spread = Vector2.new(180, 180),
            accel = Vector3.new(0, 0, 0), drag = 2.4,
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1.4),
                NumberSequenceKeypoint.new(0.5, 2.8),
                NumberSequenceKeypoint.new(1, 0.1),
            }),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.1),
                NumberSequenceKeypoint.new(0.5, 0.5),
                NumberSequenceKeypoint.new(1, 1),
            }),
            lightEmission = 1, lightInfluence = 0,
            rotSpeed = NumberRange.new(0, 0),
            orientation = Enum.ParticleOrientation.FacingCamera,
            flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
            flipbookRate = NumberRange.new(14, 20),
        },
    }

    local rig = nil
    local active = false
    local signature = ""
    local clock = 0

    local function charSignature()
        return tostring(state.auraEnabled and true or false) .. "|"
            .. tostring(state.auraParticle or "angel") .. "|"
            .. tostring(state.auraColor or "White") .. "|"
            .. tostring(state.auraTextureId or "")
    end

    local function destroyRig()
        if not rig then return end
        for _, node in ipairs(rig.nodes or {}) do
            if node.att then pcall(function() node.att:Destroy() end) end
        end
        rig = nil
    end

    local function buildRig()
        destroyRig()
        local character = LP.Character
        if not character then return end
        local hrp = character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local styleKey = tostring(state.auraParticle or "angel")
        local style = STYLES[styleKey] or STYLES.angel
        local color = AURA_COLORS[tostring(state.auraColor or "White")] or AURA_COLORS.White
        local texture = AURA_TEXTURES[styleKey] or AURA_TEXTURES.angel
        local customId = tostring(state.auraTextureId or "")
        if customId:match("^%d+$") then
            texture = "rbxassetid://" .. customId
        end
        local colorSeq = ColorSequence.new({
            ColorSequenceKeypoint.new(0, color),
            ColorSequenceKeypoint.new(0.5, color:Lerp(Color3.new(1, 1, 1), 0.35)),
            ColorSequenceKeypoint.new(1, color),
        })
        local nodes = {}
        for i = 1, style.nodes do
            local att = Instance.new("Attachment")
            att.Name = "BysterAuraNode" .. i
            att.Position = Vector3.new(0, style.height, 0)
            att.Parent = hrp

            local emitter = Instance.new("ParticleEmitter")
            emitter.Name = "BysterAuraEmitter"
            emitter.Texture = texture
            emitter.Rate = style.rate
            emitter.Lifetime = style.lifetime
            emitter.Speed = style.speed
            emitter.SpreadAngle = style.spread
            emitter.Acceleration = style.accel
            emitter.Drag = style.drag
            emitter.Size = style.size
            emitter.Transparency = style.transparency
            emitter.Rotation = NumberRange.new(0, 360)
            emitter.RotSpeed = style.rotSpeed
            emitter.LightEmission = style.lightEmission
            emitter.LightInfluence = style.lightInfluence
            emitter.EmissionDirection = style.emissionDirection or Enum.NormalId.Top
            emitter.Orientation = style.orientation
            emitter.Color = colorSeq
            emitter.Enabled = true
            emitter.ZOffset = 0
            if FLIPBOOK_IDS[customId] then
                pcall(function() emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4 end)
                pcall(function() emitter.FlipbookFramerate = NumberRange.new(12, 20) end)
                pcall(function() emitter.FlipbookStartRandom = true end)
            end
            if style.flipbook then
                pcall(function() emitter.FlipbookLayout = style.flipbook end)
                pcall(function() emitter.FlipbookFramerate = style.flipbookRate or NumberRange.new(12, 24) end)
                pcall(function() emitter.FlipbookStartRandom = true end)
            end
            emitter.Parent = att
            nodes[i] = { att = att, emitter = emitter }
        end
        rig = {
            hrp = hrp, nodes = nodes, radius = style.radius, height = style.height,
            spin = style.spin, bob = style.bob, count = style.nodes, clock = 0,
        }
    end

    local function sync()
        local enabled = state.auraEnabled and true or false
        if enabled and not STYLES[tostring(state.auraParticle or "angel")] then enabled = false end
        if not enabled then
            active = false
            signature = charSignature()
            destroyRig()
            return
        end
        local character = LP.Character
        local hrp = character and character:FindFirstChild("HumanoidRootPart")
        if not hrp then
            active = false
            return
        end
        active = true
        local sig = charSignature()
        if signature ~= sig or not rig or rig.hrp ~= hrp then
            signature = sig
            buildRig()
        end
    end

    local function stop()
        active = false
        signature = ""
        destroyRig()
    end

    LP.CharacterAdded:Connect(function(character)
        destroyRig()
        if not state.auraEnabled and not active then return end
        task.spawn(function()
            local ok, hrp = pcall(function() return character:WaitForChild("HumanoidRootPart", 5) end)
            if ok and hrp and state.auraEnabled then
                signature = ""
                sync()
            end
        end)
    end)
    LP.CharacterRemoving:Connect(function()
        destroyRig()
    end)

    RunService.Heartbeat:Connect(function(dt)
        if not state.auraEnabled then
            if active then stop() end
            return
        end
        if not active then sync() end
        if not active or not rig then return end
        local character = LP.Character
        local hrp = character and character:FindFirstChild("HumanoidRootPart")
        if not hrp or rig.hrp ~= hrp then
            destroyRig()
            sync()
            return
        end
        rig.clock = rig.clock + dt
        local t = rig.clock
        for i, node in ipairs(rig.nodes) do
            if not node.att.Parent then
                destroyRig()
                return
            end
            local ang = t * rig.spin * math.pi * 2 + (i - 1) * (math.pi * 2 / rig.count)
            local y = rig.height + math.sin(t * 1.8 + i * 1.7) * rig.bob
            node.att.Position = Vector3.new(math.cos(ang) * rig.radius, y, math.sin(ang) * rig.radius)
        end
    end)

    return { sync = sync, stop = stop }
end)()
CameraFov = (function()
    local BIND_NAME = "BysterCameraFov"
    local bound = false
    local conn = nil
    local original = nil

    local function currentCamera()
        local ok, cam = pcall(function() return workspace.CurrentCamera end)
        if ok and cam then return cam end
        return nil
    end

    local function targetFov()
        local v = tonumber(state.camFov) or 70
        return math.clamp(v, 40, 120)
    end

    local function apply()
        local cam = currentCamera()
        if not cam then return end
        if original == nil then
            pcall(function() original = cam.FieldOfView end)
        end
        local v = targetFov()
        if math.abs(cam.FieldOfView - v) > 0.01 then
            pcall(function() cam.FieldOfView = v end)
        end
    end

    local function start()
        if bound or conn then return end
        original = nil
        local okBind = pcall(function()
            RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value - 1, apply)
        end)
        if okBind then
            bound = true
        else
            conn = RunService.RenderStepped:Connect(apply)
        end
        apply()
    end

    local function stop()
        if bound then
            pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
            bound = false
        end
        if conn then
            pcall(function() conn:Disconnect() end)
            conn = nil
        end
        local cam = currentCamera()
        if cam and original then
            pcall(function() cam.FieldOfView = original end)
        end
        original = nil
    end

    return { start = start, stop = stop, apply = apply }
end)()

--==============================================================
-- BysterFX embedded engine startup (feature maintainer)
--==============================================================
refreshGuardRefs()
installIndexHook()
captureBaseline()
walkSpoofOn = config.spoof ~= false
state.speed = math.clamp(math.floor(realBaseline + 0.5), MIN_SPEED, walkCap)
state.speedOn = false
config.speedOn = false
config.speed = state.speed
lastUiSpeed = state.speed
installHooks()
setupDrawing()

add("SPEED", string.format("baseline real=%.2f spoof=%.2f cap=%d speedOn=false engaged=false slider=%.0f",
    realBaseline, spoofValue, walkCap, state.speed), true)

state._engineLastWorldApply = 0
state._engineLastCollisionApply = 0
state._engineLastAntiSlow = 0
heartConn = RunService.Heartbeat:Connect(function(dt)
    if stopped then return end
    if diagRunning then
        local rootD = currentRoot()
        if rootD and not rootD.Anchored then
            local nowD = os.clock()
            local pD = rootD.Position
            if diagLastPos and nowD > diagLastT then
                local dtD = nowD - diagLastT
                if dtD > 0.004 and dtD < 0.25 then
                    local rateD = (pD - diagLastPos).Magnitude / dtD
                    if rateD > diagPeak then diagPeak = rateD end
                end
            end
            diagLastPos, diagLastT = pD, nowD
        else
            diagLastPos, diagLastT = nil, 0
        end
    end
    if diagRunning or (config.speedOn and speedEngaged) then applySpeed(false) end
    local now = os.clock()
    if now - state._engineLastCollisionApply >= 0.1 then
        state._engineLastCollisionApply = now
        pcall(F.refreshCollision)
    end
    if config.antiSlowdown and now - state._engineLastAntiSlow >= 0.1 then
        state._engineLastAntiSlow = now
        local hum = currentHumanoid()
        if hum and hum.Health > 0 then
            local rw = realWalk(hum)
            if rw and rw < 16 and not config.speedOn then
                cachedHumanoid = hum
                writeWalk(hum, 16)
            end
        end
    end
    pcall(F.heartbeatFeatures, now)
    if config.fullbright or config.noFog then
        if now - state._engineLastWorldApply > 0.5 then
            state._engineLastWorldApply = now
            applyWorld()
        end
    end
end)

task.spawn(function()
    while not stopped do
        task.wait(50 + math.random(0, 20))
        if stopped then break end
        if config.antiAfk then antiAfkPulse() end
    end
end)

if LP then
    trackConn(LP.CharacterAdded:Connect(function()
        task.wait(0.4)
        if stopped then return end
        if not speedEngaged then
            captureBaseline()
            local baseSpeed = math.clamp(math.floor(realBaseline + 0.5), MIN_SPEED, walkCap)
            state.speed = baseSpeed
            config.speed = baseSpeed
            lastUiSpeed = baseSpeed
        end
        walkSpoofOn = config.spoof ~= false
        if config.antiNameTag then F.applyAntiNameTag() end
        if config.fallReducer then F.updateFallParams() end
        F.refreshCollision()
    end))
end

return {
    api = api,
    config = config,
    state = state,
    applyState = applyState,
    stop = api.stop,
    F = F,
    C = C,
    HUD = HUD,
    targetPartList = F.targetPartList,
    teleportLocations = F.teleportLocations,
    teleportSCPs = F.teleportSCPs,
    autoBuyList = F.autoBuyList,
    weaponSkinList = F.weaponSkinList,
    skinMaterialList = F.skinMaterialList,
    tintList = F.tintList,
    cageList = C.cageList,
    crateList = C.crateList,
    bagList = C.bagList,
    backList = C.backList,
    killFxList = C.killFxList,
    c4FxList = C.c4FxList,
    auraList = C.auraList,
    auraColorList = C.auraColorList,
    hudThemeList = HUD.themeList,
    AuraV2 = AuraV2,
    CameraFov = CameraFov,
    restoreWorld = restoreWorld,
    restoreFov = restoreFov,
    clearChams = clearChams,
    clearScpEsp = F.clearScpEsp,
}

end)()
end)
if okEngine and type(engineOrErr) == "table" then
    ENGINE = engineOrErr
else
    log("engine init failed: " .. tostring(engineOrErr))
    local function noop() end
    ENGINE = {
        api = { setTarget = noop, report = noop, teleport = noop, speedDiag = noop },
        state = {}, config = {}, applyState = noop, stop = noop,
        F = {}, C = { testKill = noop, testC4 = noop },
        HUD = { resetPositions = noop, themeList = { "BysterHub" } },
        targetPartList = { "Auto", "Nearest Hitbox", "Head", "Torso", "HumanoidRootPart" },
        teleportLocations = {}, teleportSCPs = {},
        autoBuyList = { "Knife", "M9", "BR-762", "Pistol", "Kv-45", "Spas - 12", "All" },
        weaponSkinList = { "Obsidian" }, skinMaterialList = { "Default" }, tintList = { "White" },
        cageList = { "Default" }, crateList = { "Default" }, bagList = { "Default" },
        backList = { "None" }, killFxList = { "None" }, c4FxList = { "None" },
        auraList = { "angel" }, auraColorList = { "White" }, hudThemeList = { "BysterHub" },
        AuraV2 = { sync = noop, stop = noop },
        CameraFov = { start = noop, stop = noop, apply = noop },
    }
end

--==============================================================
-- BysterFX ↔ SCP engine bridge: Config -> engine state -> applyState
--==============================================================
local function parseAssetId(text)
    local s = tostring(text or ""):match("^%s*(.-)%s*$")
    if s == "" then return nil end
    if s:match("^%d+$") then
        if #s >= 1 and #s <= 20 then return s end
        return nil
    end
    local lower = string.lower(s)
    if not (lower:find("roblox.com", 1, true) or lower:find("rbxassetid://", 1, true)) then return nil end
    local id = lower:match("rbxassetid://(%d+)")
        or lower:match("/catalog/(%d+)")
        or lower:match("/library/(%d+)")
        or lower:match("/game%-pass/(%d+)")
        or lower:match("/gear/(%d+)")
        or lower:match("/bundles/(%d+)")
        or lower:match("[?&]id=(%d+)")
        or lower:match("/(%d+)")
    if id and #id >= 1 and #id <= 20 then return id end
    return nil
end

local function engineApply()
    if type(ENGINE) ~= "table" or not ENGINE.state then return end
    local st = ENGINE.state
    local a, m, e, wx, se, wp, ex, cs, hd =
        Config.aim, Config.movement, Config.esp, Config.worldExtra,
        Config.scpEsp, Config.weapon, Config.extras, Config.cosmetics, Config.hud
    -- aim
    st.silent = a.silent == true
    st.fovPx = a.fovPx
    st.showFov = a.showFov == true
    st.wallCheck = a.wallCheck ~= false
    st.teamCheck = a.teamCheck == true
    st.includeNPCs = a.includeNPCs == true
    st.raySpoof = a.raySpoof ~= false
    st.indicator = a.indicator ~= false
    st.targetSCPs = a.targetSCPs == true
    st.targetPart = tostring(a.targetPart or "Auto")
    st.hitChance = a.hitChance
    st.headChance = a.headChance
    st.torsoChance = a.torsoChance
    st.rootChance = a.rootChance
    st.maxDistance = a.maxDistance
    st.autoReload = a.autoReload == true
    -- esp / visuals
    st.esp = e.esp == true
    st.boxes = e.boxes == true
    st.tracers = e.tracers == true
    st.team = e.team == true
    st.flower = e.flower == true
    st.espTeamCheck = e.espTeamCheck == true
    st.espMaxDistance = e.espMaxDistance
    st.espSpin = e.espSpin
    st.chams = e.chams == true
    st.chamsWalls = e.chamsWalls ~= false
    st.fullbright = wx.fullbright == true
    st.noFog = wx.noFog == true
    st.camFov = wx.camFov
    st.scpEsp = se.on == true
    st.scpEspNames = se.names ~= false
    -- weapon
    st.weaponSkin = wp.on == true
    st.weaponSkinName = tostring(wp.skinName or "Obsidian")
    st.weaponMaterial = tostring(wp.material or "Default")
    st.weaponTintOn = wp.tintOn == true
    st.weaponTint = tostring(wp.tint or "White")
    st.weaponRainbow = wp.rainbow == true
    st.weaponRainbowSpeed = wp.rainbowSpeed
    -- movement
    st.spoof = m.spoof ~= false
    st.speedHack = m.speedHack == true
    st.speedMult = m.speedMult
    st.speedOn = m.speedOn == true
    st.speed = m.speed
    st.noclip = m.noclip == true
    st.antiSlowdown = m.antiSlowdown == true
    st.antiAfk = m.antiAfk == true
    st.fly = m.fly == true
    st.flySpeed = m.flySpeed
    st.fling = m.fling == true
    st.flingV2 = m.flingV2 == true
    st.flingPower = m.flingPower
    st.flingRadius = m.flingRadius
    -- extras
    st.antiNameTag = ex.antiNameTag == true
    st.fallReducer = ex.fallReducer == true
    st.autoBuy = ex.autoBuy == true
    st.autoBuyItem = tostring(ex.autoBuyItem or "M9")
    st.autoHatch = ex.autoHatch == true
    st.interactHack = ex.interactHack == true
    st.interactPrompt = ex.interactPrompt == true
    -- cosmetics
    st.cageSkin = tostring(cs.cageSkin or "Default")
    st.crateSkin = tostring(cs.crateSkin or "Default")
    st.bagSkin = tostring(cs.bagSkin or "Default")
    st.backItem = tostring(cs.backItem or "None")
    st.customBackId = tostring(cs.customBackId or "")
    st.customBackUrl = tostring(cs.customBackUrl or "")
    st.backHideHair = cs.backHideHair == true
    st.backHideClothes = cs.backHideClothes == true
    st.killFxMaster = cs.killFxMaster == true
    st.killEffect = tostring(cs.killEffect or "None")
    st.killFxSelf = cs.killFxSelf == true
    st.killFxOthers = cs.killFxOthers == true
    st.c4Effect = tostring(cs.c4Effect or "None")
    st.c4OnDeath = cs.c4OnDeath == true
    st.auraEnabled = cs.auraEnabled == true
    st.auraParticle = tostring(cs.auraParticle or "angel")
    st.auraColor = tostring(cs.auraColor or "White")
    st.auraTextureId = tostring(cs.auraTextureId or "")
    st.auraTextureUrl = tostring(cs.auraTextureUrl or "")
    -- HUD widgets (the top-centre island watermark is scp_fx's own module)
    st.hudEnabled = hd.enabled == true
    st.hudWatermark = false
    st.hudArrayList = hd.arrayList == true
    st.hudKeybinds = hd.keybinds == true
    st.hudKillFeed = hd.killFeed == true
    st.hudTargetHUD = hd.targetHUD == true
    st.hudKeystrokes = hd.keystrokes == true
    st.hudAnimate = hd.animate == true
    st.hudTheme = tostring(hd.theme or "BysterHub")
    local ok, err = pcall(ENGINE.applyState)
    if not ok then log("engine apply: " .. tostring(err)) end
    if ENGINE.CameraFov then
        if wx.camFovOn then
            pcall(ENGINE.CameraFov.start)
            pcall(ENGINE.CameraFov.apply)
        else
            pcall(ENGINE.CameraFov.stop)
        end
    end
    if ENGINE.AuraV2 then pcall(ENGINE.AuraV2.sync) end
end


local function buildMenu()
    local okLoad, Bracket = pcall(loadBracket)
    if not okLoad or type(Bracket) ~= "table" then
        error("Bracket V3.2 load failed: " .. tostring(Bracket))
    end
    menuBracket = Bracket
    pcall(function() Bracket.ScreenAsset.DisplayOrder = 2147482500 end)
    pcall(protectGui, Bracket.ScreenAsset)

    local W = Bracket:Window({
        Name = "BysterFX · SCP Visuals",
        Color = Color3.fromRGB(255, 144, 179),
        Size = UDim2.new(0, 560, 0, 560),
        Position = UDim2.new(0.5, -280, 0.5, -280),
        Enabled = true,
    })
    menuWindow = W
    pcall(function() W:SetColor(Color3.fromRGB(255, 144, 179)) end)

    local function syncToggle(el, v)
        if el then pcall(function() el:SetValue(v) end) end
    end
    local function syncSlider(el, v)
        if el then pcall(function() el:SetValue(v) end) end
    end
    local function syncPicker(el, c)
        if el and c then pcall(function() el:SetValue(hsvTable(c)) end) end
    end

    --================ tab order: Aim, ESP, Movement, Skins first ================
    local __TAB = {}
    local __TABASSET = {}
    local function __mkTab(n)
        local before = {}
        for _, ch in ipairs(Bracket.ScreenAsset.Window.TabContainer:GetChildren()) do before[ch] = true end
        local t = W:Tab({ Name = n })
        __TAB[n] = t
        for _, ch in ipairs(Bracket.ScreenAsset.Window.TabContainer:GetChildren()) do
            if not before[ch] then __TABASSET[n] = ch; break end
        end
        return t
    end
    __mkTab("Info")
    __mkTab("Aim")
    __mkTab("ESP")
    __mkTab("Movement")
    __mkTab("Skins")
    __mkTab("Circle")
    __mkTab("Chams")
    __mkTab("Hat")
    __mkTab("Hit Sound")
    __mkTab("Tracer")
    __mkTab("Extras")
    __mkTab("Roleplay")
    __mkTab("HUD")
    __mkTab("Camera")
    __mkTab("World")
    __mkTab("Settings")
    __mkTab("Config")

    --================ Info tab ================
    local infoFeatureSub = nil
    do
        local tabInfo = __TAB["Info"]
        local okInfo, errInfo = pcall(function()
            local mk = function(className, props, parent)
                local inst = Instance.new(className)
                if props then
                    for k, v in pairs(props) do inst[k] = v end
                end
                if parent then inst.Parent = parent end
                return inst
            end
            local corner = function(parent, r)
                return mk("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
            end
            local ic = {
                accent = Color3.fromRGB(255, 144, 179),
                card = Color3.fromRGB(26, 17, 23),
                surface = Color3.fromRGB(46, 32, 40),
                stroke = Color3.fromRGB(76, 50, 62),
                strokeHi = Color3.fromRGB(128, 80, 98),
                text = Color3.fromRGB(250, 242, 246),
                muted = Color3.fromRGB(172, 148, 158),
                ok = Color3.fromRGB(150, 220, 170),
                warn = Color3.fromRGB(240, 176, 108),
                err = Color3.fromRGB(240, 120, 120),
            }
            local function text(parent, props)
                local base = {
                    BackgroundTransparency = 1, BorderSizePixel = 0, Font = Enum.Font.Gotham,
                    Text = "", TextColor3 = ic.text, TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
                    RichText = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = parent,
                }
                for k, v in pairs(props or {}) do base[k] = v end
                return mk("TextLabel", base)
            end
            local function cardAt(pane, order, height)
                local card = mk("Frame", {
                    Name = "InfoCard", Size = UDim2.new(1, 0, 0, height),
                    BackgroundColor3 = ic.card, BackgroundTransparency = 0.08,
                    BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = order, Parent = pane,
                })
                corner(card, 12)
                mk("UIStroke", { Color = ic.stroke, Transparency = 0.45, Thickness = 1 }, card)
                return card
            end
            local tabAsset = __TABASSET["Info"]
            if not tabAsset then
                local scpKids = Bracket.ScreenAsset.Window.TabContainer:GetChildren()
                tabAsset = scpKids[1]
            end
            local left = tabAsset and tabAsset.LeftSide
            local right = tabAsset and tabAsset.RightSide
            if not (left and right) then error("info tab panes missing") end

            local player = LP
            local userName = player and player.Name or "player"
            local displayName = player and (player.DisplayName ~= "" and player.DisplayName or player.Name) or "Player"
            local userId = player and player.UserId or 1

            -- Welcome card
            local wCard = cardAt(left, 1, 118)
            local avatar = mk("ImageLabel", {
                AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 2, 1, 2), Size = UDim2.fromOffset(104, 104),
                BackgroundTransparency = 1, Image = "rbxthumb://type=AvatarBust&id=" .. tostring(userId) .. "&w=420&h=420",
                ScaleType = Enum.ScaleType.Fit, Parent = wCard,
            })
            mk("UIGradient", { Rotation = 0, Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 0), NumberSequenceKeypoint.new(1, 0),
            }) }, avatar)
            text(wCard, { Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -132, 0, 14), Text = "WELCOME BACK, " .. string.upper(userName), TextSize = 11, TextColor3 = ic.muted, Font = Enum.Font.GothamSemibold })
            text(wCard, { Position = UDim2.fromOffset(14, 27), Size = UDim2.new(1, -132, 0, 30), Text = displayName, TextSize = 24, Font = Enum.Font.GothamBold, TextColor3 = ic.text })
            text(wCard, { Position = UDim2.fromOffset(14, 58), Size = UDim2.new(1, -132, 0, 16), Text = "@" .. userName, TextSize = 12, TextColor3 = ic.muted })
            local chipRow = mk("Frame", { Position = UDim2.fromOffset(14, 84), Size = UDim2.new(1, -132, 0, 22), BackgroundTransparency = 1, Parent = wCard })
            mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = chipRow })
            local function chip(order, glyph, label, col)
                local c = mk("Frame", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 0, 22), BackgroundColor3 = ic.surface, BackgroundTransparency = 0.15, BorderSizePixel = 0, LayoutOrder = order, Parent = chipRow })
                corner(c, 6)
                mk("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 0) }, c)
                mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5), Parent = c })
                text(c, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), Text = glyph, TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = col or ic.accent, LayoutOrder = 1 })
                text(c, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), Text = label, TextSize = 11, Font = Enum.Font.GothamSemibold, TextColor3 = col or ic.muted, LayoutOrder = 2 })
                return c
            end
            chip(1, "✦", "v2", ic.accent)
            chip(2, "◉", "Name", ic.muted)
            chip(3, "◎", "Avatar", ic.muted)

            local function healthColor(v, good, bad, lowerIsBetter)
                if type(v) ~= "number" then return ic.text end
                if lowerIsBetter then
                    if v <= good then return ic.ok elseif v <= bad then return ic.warn else return ic.err end
                else
                    if v >= good then return ic.ok elseif v >= bad then return ic.warn else return ic.err end
                end
            end
            local function fmtTime(s)
                s = math.max(0, math.floor(s or 0))
                if s < 60 then return tostring(s) .. "s" end
                local m = math.floor(s / 60)
                if m < 60 then return tostring(m) .. "m " .. tostring(s % 60) .. "s" end
                local h = math.floor(m / 60)
                return tostring(h) .. "h " .. tostring(m % 60) .. "m"
            end
            local function graphCard(pane, order, caption, unit, baseMax)
                local card = cardAt(pane, order, 108)
                text(card, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(0.4, 0, 0, 14), Text = caption, TextSize = 11, TextColor3 = ic.muted, Font = Enum.Font.GothamSemibold })
                local stats = text(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 10), Size = UDim2.new(0.6, 0, 0, 14), Text = "", TextSize = 10, TextColor3 = ic.muted, TextXAlignment = Enum.TextXAlignment.Right, RichText = true })
                local big = text(card, { Position = UDim2.fromOffset(14, 24), Size = UDim2.new(1, -28, 0, 30), Text = "…", TextSize = 24, Font = Enum.Font.GothamBold, RichText = true })
                local wrap = mk("Frame", { Position = UDim2.fromOffset(14, 84), Size = UDim2.new(1, -28, 0, 16), BackgroundTransparency = 1, ClipsDescendants = true, Parent = card })
                mk("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = ic.stroke, BorderSizePixel = 0, Parent = wrap })
                local barsFrame = mk("Frame", { Size = UDim2.new(1, 0, 1, -1), BackgroundTransparency = 1, Parent = wrap })
                mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1), Parent = barsFrame })
                local N = 24
                local bars = {}
                for i = 1, N do
                    bars[i] = mk("Frame", { Size = UDim2.new(1 / N, -1, 0, 0), BackgroundColor3 = ic.muted, BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = i, Parent = barsFrame })
                end
                local history = {}
                local function update(value, barColor)
                    value = math.max(0, math.floor(tonumber(value) or 0))
                    big.Text = string.format('%d<font size="12" color="#%s"> %s</font>', value, ic.muted:ToHex(), unit)
                    history[#history + 1] = value
                    if #history > N then table.remove(history, 1) end
                    local mn, mx, sum = math.huge, 0, 0
                    for _, v in ipairs(history) do
                        if v < mn then mn = v end
                        if v > mx then mx = v end
                        sum = sum + v
                    end
                    local hv = ic.text:ToHex()
                    stats.Text = string.format('min <font color="#%s">%d</font>   avg <font color="#%s">%d</font>   max <font color="#%s">%d</font>', hv, mn, hv, math.floor(sum / #history + 0.5), hv, mx)
                    local top = math.max(baseMax or 1, mx, 1)
                    local offset = N - #history
                    for i = 1, N do
                        local bar = bars[i]
                        local v = history[i - offset]
                        if v then
                            bar.Size = UDim2.new(1 / N, -1, 0, math.max(1, math.floor((v / top) * 15 + 0.5)))
                            bar.BackgroundColor3 = barColor or ic.accent
                            bar.BackgroundTransparency = (i == N) and 0 or 0.45
                        else
                            bar.Size = UDim2.new(1 / N, -1, 0, 0)
                            bar.BackgroundTransparency = 1
                        end
                    end
                end
                return update
            end

            local updateFps = graphCard(left, 2, "FPS", "fps", 60)
            local updatePing = graphCard(left, 3, "PING", "ms", 100)

            -- Stats card
            local sCard = cardAt(left, 4, 114)
            local function statCell(col, row, captionText, valueText)
                local xPos = col == 1 and UDim2.fromOffset(14, 12 + (row - 1) * 47) or UDim2.new(0.5, 4, 0, 12 + (row - 1) * 47)
                text(sCard, { Position = xPos, Size = UDim2.new(0.5, -18, 0, 12), Text = captionText, TextSize = 10, TextColor3 = ic.muted, Font = Enum.Font.GothamSemibold })
                return text(sCard, { Position = xPos + UDim2.fromOffset(0, 14), Size = UDim2.new(0.5, -18, 0, 20), Text = valueText, TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = ic.text })
            end
            local playersVal = statCell(1, 1, "PLAYERS", tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers))
            local sessionVal = statCell(2, 1, "SESSION", "0s")
            local gameVal = statCell(1, 2, "GAME", "SCP: Roleplay")
            local function executorName()
                local fn = getApi("identifyexecutor") or getApi("getexecutorname")
                if type(fn) ~= "function" then
                    local okF, f = pcall(function() return identifyexecutor end)
                    if okF and type(f) == "function" then fn = f end
                end
                if type(fn) ~= "function" then
                    local okF2, f2 = pcall(function() return getexecutorname end)
                    if okF2 and type(f2) == "function" then fn = f2 end
                end
                if type(fn) == "function" then
                    local okN, name = pcall(fn)
                    if okN and type(name) == "string" and #name > 0 then return name end
                end
                if RunService:IsStudio() then return "Studio" end
                return "Unknown"
            end
            local execName = executorName()
            local execVal = statCell(2, 2, "EXECUTOR", execName)

            -- Game card
            local gCard = cardAt(right, 1, 196)
            local gIcon = mk("ImageLabel", {
                Position = UDim2.fromOffset(14, 12), Size = UDim2.fromOffset(46, 46),
                BackgroundColor3 = ic.surface, BorderSizePixel = 0,
                Image = "rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150",
                ScaleType = Enum.ScaleType.Crop, Parent = gCard,
            })
            corner(gIcon, 10)
            local gTitle = text(gCard, { Position = UDim2.fromOffset(70, 15), Size = UDim2.new(1, -84, 0, 20), Text = "SCP: Roleplay", TextSize = 15, Font = Enum.Font.GothamBold })
            local gSub = text(gCard, { Position = UDim2.fromOffset(70, 35), Size = UDim2.new(1, -84, 0, 16), Text = "by SCP | Roleplay Community", TextSize = 11, TextColor3 = ic.muted })
            local gameBy = "SCP | Roleplay Community"
            local function refreshGameSub()
                gSub.Text = "by " .. gameBy .. "  ·  " .. tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers) .. " players"
            end
            refreshGameSub()

            local acts = mk("Frame", { Position = UDim2.fromOffset(14, 72), Size = UDim2.new(1, -28, 0, 62), BackgroundTransparency = 1, Parent = gCard })
            mk("UIGridLayout", { CellPadding = UDim2.fromOffset(6, 0), CellSize = UDim2.new(0.25, -5, 0, 62), SortOrder = Enum.SortOrder.LayoutOrder, Parent = acts })

            local function notify(title, desc)
                pcall(function() Bracket:Notification({ Title = title, Description = desc }) end)
            end
            local function copyText(str)
                str = tostring(str or "")
                local fn = getApi("setclipboard") or getApi("toclipboard") or getApi("CopyToClipboard")
                if type(fn) ~= "function" then
                    local okC, f = pcall(function() return setclipboard end)
                    if okC and type(f) == "function" then fn = f end
                end
                if type(fn) ~= "function" then
                    local okC2, f2 = pcall(function() return toclipboard end)
                    if okC2 and type(f2) == "function" then fn = f2 end
                end
                if type(fn) == "function" then return (pcall(fn, str)) end
                return false
            end
            local function httpGet(url)
                local req = getApi("request") or getApi("http_request")
                if type(req) ~= "function" then
                    local okR0, f0 = pcall(function() return request end)
                    if okR0 and type(f0) == "function" then req = f0 end
                end
                if type(req) ~= "function" then
                    local okR1, f1 = pcall(function() return http_request end)
                    if okR1 and type(f1) == "function" then req = f1 end
                end
                if type(req) == "function" then
                    local okR, res = pcall(req, { Url = url, Method = "GET" })
                    if okR and type(res) == "table" then
                        local body = res.Body or res.body
                        if type(body) == "string" then return body end
                    end
                end
                local okG, body = pcall(function() return game:HttpGet(url) end)
                if okG and type(body) == "string" then return body end
                return nil
            end
            local function rejoinServer()
                local ok, err = pcall(function()
                    if game.JobId and game.JobId ~= "" and #Players:GetPlayers() > 1 then
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
                    else
                        TeleportService:Teleport(game.PlaceId, LP)
                    end
                end)
                if not ok then notify("Rejoin failed", tostring(err)) end
            end
            local function hopServer()
                local ok, err = pcall(function()
                    TeleportService:Teleport(game.PlaceId, LP)
                end)
                if not ok then notify("Hop failed", tostring(err)) end
            end
            local function lowestServer()
                task.spawn(function()
                    local body = httpGet(string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId))
                    local data = nil
                    if body then pcall(function() data = HttpService:JSONDecode(body) end) end
                    local pick, pickPlaying, pickMax = nil, nil, nil
                    if type(data) == "table" and type(data.data) == "table" then
                        for _, s in ipairs(data.data) do
                            if type(s) == "table" and s.id and s.id ~= game.JobId then
                                local playing, maxP = tonumber(s.playing), tonumber(s.maxPlayers)
                                if playing and maxP and playing < maxP and (not pickPlaying or playing < pickPlaying) then
                                    pick, pickPlaying, pickMax = s.id, playing, maxP
                                end
                            end
                        end
                    end
                    if not pick then
                        notify("Lowest server", "No open server found")
                        return
                    end
                    notify("Joining lowest server", tostring(pickPlaying) .. "/" .. tostring(pickMax) .. " players")
                    local ok, err = pcall(function()
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, LP)
                    end)
                    if not ok then notify("Teleport failed", tostring(err)) end
                end)
            end
            local function actionBtn(order, glyph, caption, fn)
                local b = mk("TextButton", { BackgroundColor3 = ic.surface, BackgroundTransparency = 0.45, BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = order, Parent = acts })
                corner(b, 8)
                local st = mk("UIStroke", { Color = ic.stroke, Transparency = 0.5, Thickness = 1 }, b)
                local icn = text(b, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 11), Size = UDim2.fromOffset(24, 18), Text = glyph, TextSize = 15, TextColor3 = ic.text, TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold })
                text(b, { Position = UDim2.new(0, 2, 0, 37), Size = UDim2.new(1, -4, 0, 14), Text = caption, TextSize = 11, TextColor3 = ic.muted, TextXAlignment = Enum.TextXAlignment.Center })
                b.MouseEnter:Connect(function()
                    b.BackgroundTransparency = 0
                    st.Color = ic.strokeHi
                    icn.TextColor3 = ic.accent
                end)
                b.MouseLeave:Connect(function()
                    b.BackgroundTransparency = 0.45
                    st.Color = ic.stroke
                    icn.TextColor3 = ic.text
                end)
                b.MouseButton1Click:Connect(function()
                    task.spawn(function() pcall(fn) end)
                end)
                return b
            end
            actionBtn(1, "↻", "Rejoin", rejoinServer)
            actionBtn(2, "⇄", "Hop", hopServer)
            actionBtn(3, "↓", "Lowest", lowestServer)
            actionBtn(4, "⧉", "Job ID", function()
                local okCopy = copyText(game.JobId)
                notify(okCopy and "Job ID copied" or "Clipboard unavailable", tostring(game.JobId))
            end)
            local jobRaw = tostring(game.JobId or "")
            local shortJob = #jobRaw > 12 and (jobRaw:sub(1, 8) .. "…" .. jobRaw:sub(-4)) or (jobRaw ~= "" and jobRaw or "n/a")
            text(gCard, { Position = UDim2.new(0, 14, 1, -30), Size = UDim2.new(1, -28, 0, 16), Text = "Job " .. shortJob .. "  ·  Place " .. tostring(game.PlaceId), TextSize = 11, TextColor3 = ic.muted })

            -- Links card
            local lCard = cardAt(right, 2, 96)
            text(lCard, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 14), Text = "LINKS", TextSize = 11, TextColor3 = ic.muted, Font = Enum.Font.GothamSemibold })
            local lRow = mk("Frame", { Position = UDim2.fromOffset(14, 30), Size = UDim2.new(1, -28, 0, 52), BackgroundTransparency = 1, Parent = lCard })
            local lIcon = mk("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = ic.surface, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = lRow })
            corner(lIcon, 9)
            text(lIcon, { Size = UDim2.fromScale(1, 1), Text = "☰", TextSize = 15, TextColor3 = ic.accent, TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold })
            text(lRow, { Position = UDim2.fromOffset(44, 8), Size = UDim2.new(1, -86, 0, 18), Text = "Feature list", TextSize = 13, Font = Enum.Font.GothamBold })
            local lSub = text(lRow, { Position = UDim2.fromOffset(44, 26), Size = UDim2.new(1, -86, 0, 15), Text = "BysterFX · v" .. VERSION, TextSize = 11, TextColor3 = ic.muted })
            infoFeatureSub = lSub
            local lBtn = mk("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = ic.surface, BackgroundTransparency = 0.35, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Parent = lRow })
            corner(lBtn, 8)
            local lBtnStroke = mk("UIStroke", { Color = ic.stroke, Transparency = 0.45, Thickness = 1 }, lBtn)
            local lArrow = text(lBtn, { Size = UDim2.fromScale(1, 1), Text = "›", TextSize = 20, TextColor3 = ic.muted, TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold })
            lBtn.MouseEnter:Connect(function()
                lBtn.BackgroundTransparency = 0
                lBtnStroke.Color = ic.strokeHi
                lArrow.TextColor3 = ic.accent
            end)
            lBtn.MouseLeave:Connect(function()
                lBtn.BackgroundTransparency = 0.35
                lBtnStroke.Color = ic.stroke
                lArrow.TextColor3 = ic.muted
            end)
            lBtn.MouseButton1Click:Connect(function()
                notify("Feature list", lSub.Text)
            end)

            task.spawn(function()
                local okG, info = pcall(function() return MarketplaceService:GetProductInfo(game.PlaceId) end)
                if okG and type(info) == "table" then
                    if type(info.Name) == "string" and #info.Name > 0 then
                        gTitle.Text = info.Name
                        gameVal.Text = info.Name
                    end
                    if type(info.Creator) == "table" and type(info.Creator.Name) == "string" and #info.Creator.Name > 0 then
                        gameBy = info.Creator.Name
                        refreshGameSub()
                    end
                end
            end)

            local sessionStart = clock()
            local fpsFrames, fpsLast = 0, 0
            updateFps(0, ic.muted)
            updatePing(0, ic.muted)
            menuInfoTick = function(now)
                fpsFrames = fpsFrames + 1
                if now - fpsLast < 0.25 then return end
                local elapsed = now - fpsLast
                local fpsVal = 0
                if fpsLast > 0 and elapsed > 0 then
                    fpsVal = math.floor(fpsFrames / elapsed + 0.5)
                else
                    fpsVal = fpsFrames * 4
                end
                fpsFrames = 0
                fpsLast = now
                updateFps(fpsVal, healthColor(fpsVal, 50, 30, false))
                local pingVal = 0
                local okP, p = pcall(function()
                    if LP and LP.GetNetworkPing then return LP:GetNetworkPing() * 1000 end
                    return 0
                end)
                if okP and type(p) == "number" and p > 0 then pingVal = p end
                if pingVal <= 0 then
                    local okS, sp = pcall(function()
                        local statsService = game:GetService("Stats")
                        local item = statsService.Network.ServerStatsItem["Data Ping"]
                        return item and item:GetValue() or 0
                    end)
                    if okS and type(sp) == "number" then pingVal = sp end
                end
                pingVal = math.floor(pingVal + 0.5)
                updatePing(pingVal, healthColor(pingVal, 90, 180, true))
                playersVal.Text = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers)
                sessionVal.Text = fmtTime(clock() - sessionStart)
                refreshGameSub()
            end
        end)
        if not okInfo then
            menuInfoTick = nil
            log("info tab: " .. tostring(errInfo))
        end
    end

    --================ Circle tab ================
    local tabCircle = __TAB["Circle"]

    local secCircle = tabCircle:Section({ Name = "Platform", Side = "Left" })
    secCircle:Toggle({
        Name = "Circle enabled", Flag = "fx_circle_on", Value = Config.circle.on,
        Callback = function(v) Config.circle.on = v end,
    })
    secCircle:Dropdown({
        Name = "Mode", Flag = "fx_circle_platform",
        List = singleSelectList({ "Ring", "Disk", "Disk + Symbols" }, Config.circle.platform, function(i)
            Config.circle.platform = i
        end),
    })
    secCircle:Dropdown({
        Name = "Position", Flag = "fx_circle_position",
        List = singleSelectList({ "On ground", "Above head", "Under feet" }, Config.circle.position, function(i)
            Config.circle.position = i
        end),
    })
    local variantNames = {}
    for i, v in ipairs(VARIANTS) do variantNames[i] = v.name end
    secCircle:Dropdown({
        Name = "Variant", Flag = "fx_circle_variant",
        List = singleSelectList(variantNames, Config.circle.variant, function(i)
            Config.circle.variant = i
        end),
    })
    local circleColorDD
    local _circlePicker, circlePickerReady = nil, false
    circleColorDD = secCircle:Dropdown({
        Name = "Colors", Flag = "fx_circle_colors",
        List = singleSelectList({ "Variant", "Custom", "Rainbow" },
            Config.circle.rainbow and 3 or (Config.circle.customColor and 2 or 1),
            function(i)
                Config.circle.colorMode = i
                Config.circle.customColor = (i == 2)
                Config.circle.rainbow = (i == 3)
            end),
    })
    _circlePicker = secCircle:Colorpicker({
        Name = "Circle color", Flag = "fx_circle_color",
        Value = hsvTable(Config.circle.color or DEFAULT_CHAMS_COLOR),
        Callback = function(_, color)
            if color then
                Config.circle.color = color
                if circlePickerReady then
                    Config.circle.customColor = true
                    Config.circle.rainbow = false
                    Config.circle.colorMode = 2
                    if circleColorDD then pcall(function() circleColorDD:SetValue({ "Custom" }) end) end
                end
            end
        end,
    })
    circlePickerReady = true
    secCircle:Toggle({
        Name = "Glow layers", Flag = "fx_circle_glow", Value = Config.circle.glow,
        Callback = function(v) Config.circle.glow = v end,
    })
    secCircle:Toggle({
        Name = "Symbols", Flag = "fx_circle_symbols", Value = Config.circle.symbols,
        Callback = function(v) Config.circle.symbols = v end,
    })
    secCircle:Toggle({
        Name = "Tilt while moving", Flag = "fx_circle_tilt", Value = Config.circle.tilt,
        Callback = function(v) Config.circle.tilt = v end,
    })

    local secShape = tabCircle:Section({ Name = "Shape", Side = "Left" })
    secShape:Slider({
        Name = "Radius", Flag = "fx_circle_radius", Min = 1, Max = 16, Precise = 1, Unit = " m",
        Value = Config.circle.radius,
        Callback = function(v) Config.circle.radius = v end,
    })
    secShape:Slider({
        Name = "Thickness", Flag = "fx_circle_thickness", Min = 2, Max = 10, Precise = 1,
        Value = Config.circle.thickness,
        Callback = function(v) Config.circle.thickness = v end,
    })
    secShape:Slider({
        Name = "Spin", Flag = "fx_circle_spin", Min = 0, Max = 4, Precise = 1, Unit = "x",
        Value = Config.circle.speed,
        Callback = function(v) Config.circle.speed = v end,
    })
    secShape:Slider({
        Name = "Refresh", Flag = "fx_circle_hz", Min = 15, Max = 60, Precise = 0, Unit = " Hz",
        Value = Config.circle.hz,
        Callback = function(v) Config.circle.hz = v end,
    })
    secShape:Slider({
        Name = "Transparency", Flag = "fx_circle_trans", Min = 0, Max = 0.9, Precise = 2,
        Value = Config.circle.transparency,
        Callback = function(v) Config.circle.transparency = v end,
    })
    secShape:Slider({
        Name = "Walk delay", Flag = "fx_circle_delay", Min = 0, Max = 0.8, Precise = 2, Unit = " s",
        Value = Config.circle.walkDelay,
        Callback = function(v) Config.circle.walkDelay = v end,
    })

    local secSmoke = tabCircle:Section({ Name = "Ring smoke", Side = "Right" })
    secSmoke:Toggle({
        Name = "Smoke enabled", Flag = "fx_smoke_on", Value = Config.circle.smoke,
        Callback = function(v) Config.circle.smoke = v end,
    })
    secSmoke:Slider({
        Name = "Density", Flag = "fx_smoke_rate", Min = 1, Max = 60, Precise = 0, Unit = " /s",
        Value = Config.circle.smokeRate,
        Callback = function(v) Config.circle.smokeRate = v end,
    })
    secSmoke:Slider({
        Name = "Lifetime", Flag = "fx_smoke_life", Min = 0.4, Max = 3, Precise = 1, Unit = " s",
        Value = Config.circle.smokeLife,
        Callback = function(v) Config.circle.smokeLife = v end,
    })
    secSmoke:Slider({
        Name = "Size", Flag = "fx_smoke_size", Min = 0.4, Max = 5, Precise = 1,
        Value = Config.circle.smokeSize,
        Callback = function(v) Config.circle.smokeSize = v end,
    })
    secSmoke:Slider({
        Name = "Rise", Flag = "fx_smoke_rise", Min = 0, Max = 6, Precise = 1,
        Value = Config.circle.smokeRise,
        Callback = function(v) Config.circle.smokeRise = v end,
    })
    secSmoke:Slider({
        Name = "Opacity", Flag = "fx_smoke_opacity", Min = 0.05, Max = 1, Precise = 2,
        Value = Config.circle.smokeOpacity,
        Callback = function(v) Config.circle.smokeOpacity = v end,
    })
    local secJump = tabCircle:Section({ Name = "Jump circle", Side = "Right" })
    secJump:Toggle({
        Name = "Jump circle enabled", Flag = "fx_jump_on", Value = Config.jumpCircle.on,
        Callback = function(v) Config.jumpCircle.on = v end,
    })
    secJump:Colorpicker({
        Name = "Jump ring color", Flag = "fx_jump_color",
        Value = hsvTable(Config.jumpCircle.color),
        Callback = function(_, color)
            if color then Config.jumpCircle.color = color end
        end,
    })
    secJump:Slider({
        Name = "Start radius", Flag = "fx_jump_start", Min = 0.05, Max = 3, Precise = 2, Unit = " m",
        Value = Config.jumpCircle.startRadius,
        Callback = function(v) Config.jumpCircle.startRadius = v end,
    })
    secJump:Slider({
        Name = "Max radius", Flag = "fx_jump_max", Min = 1, Max = 20, Precise = 1, Unit = " m",
        Value = Config.jumpCircle.maxRadius,
        Callback = function(v) Config.jumpCircle.maxRadius = v end,
    })
    secJump:Slider({
        Name = "Expand time", Flag = "fx_jump_expand", Min = 0.1, Max = 2.5, Precise = 2, Unit = " s",
        Value = Config.jumpCircle.expandTime,
        Callback = function(v) Config.jumpCircle.expandTime = v end,
    })
    secJump:Slider({
        Name = "Opacity", Flag = "fx_jump_opacity", Min = 0.1, Max = 1, Precise = 2,
        Value = Config.jumpCircle.opacity,
        Callback = function(v) Config.jumpCircle.opacity = v end,
    })
    secJump:Slider({
        Name = "Glow / highlight", Flag = "fx_jump_glow", Min = 0, Max = 1, Precise = 2,
        Value = Config.jumpCircle.glow,
        Callback = function(v) Config.jumpCircle.glow = v end,
    })
    secJump:Slider({
        Name = "Line width", Flag = "fx_jump_width", Min = 1, Max = 12, Precise = 1,
        Value = Config.jumpCircle.thickness,
        Callback = function(v) Config.jumpCircle.thickness = v end,
    })
    local jumpShapeNames = {}
    local jumpShapeIdx = 1
    for i, s in ipairs(JUMP_SHAPES) do
        jumpShapeNames[i] = s.name
        if s.id == Config.jumpCircle.shape then jumpShapeIdx = i end
    end
    secJump:Dropdown({
        Name = "Shape", Flag = "fx_jump_shape",
        List = singleSelectList(jumpShapeNames, jumpShapeIdx, function(i)
            local s = JUMP_SHAPES[i]
            if s then Config.jumpCircle.shape = s.id end
        end),
    })
    secJump:Label({
        Text = "On landing one shape appears on the floor under you,\nexpands smoothly and fades out — one spawn per landing, no duplicates",
    })
    local secCircleInfo = tabCircle:Section({ Name = "Info", Side = "Right" })
    secCircleInfo:Label({
        Text = "Ring — detailed circle + star + glyphs\nDisk — clean filled disk\nDisk + Symbols — disk + full ring",
    })

    --================ Chams tab ================
    local tabChams = __TAB["Chams"]
    local secChams = tabChams:Section({ Name = "My character", Side = "Left" })
    secChams:Toggle({
        Name = "Chams enabled", Flag = "fx_chams_on", Value = Config.chams.on,
        Callback = function(v) Config.chams.on = v end,
    })
    local chamsPicker = secChams:Colorpicker({
        Name = "Outline color", Flag = "fx_chams_color", Value = hsvTable(Config.chams.color),
        Callback = function(_, color)
            if color then Config.chams.color = color end
        end,
    })
    secChams:Slider({
        Name = "Outline opacity", Flag = "fx_chams_outline", Min = 0, Max = 1, Precise = 2,
        Value = Config.chams.outline,
        Callback = function(v) Config.chams.outline = v end,
    })
    secChams:Slider({
        Name = "Fill opacity", Flag = "fx_chams_fill", Min = 0, Max = 1, Precise = 2,
        Value = Config.chams.fill,
        Callback = function(v) Config.chams.fill = v end,
    })
    secChams:Toggle({
        Name = "Always on top", Flag = "fx_chams_top", Value = Config.chams.alwaysOnTop,
        Callback = function(v) Config.chams.alwaysOnTop = v end,
    })
    local chamsRainbowToggle = secChams:Toggle({
        Name = "Rainbow outline", Flag = "fx_chams_rainbow", Value = Config.chams.rainbow,
        Callback = function(v) Config.chams.rainbow = v end,
    })

    local secChamsPreset = tabChams:Section({ Name = "Preset colors", Side = "Right" })
    local function pickChamsColor(c)
        Config.chams.color = c
        Config.chams.rainbow = false
        pcall(function() chamsRainbowToggle:SetValue(false) end)
        pcall(function() chamsPicker:SetValue(hsvTable(c)) end)
    end
    secChamsPreset:Button({
        Name = "Pink (photo)", Callback = function() pickChamsColor(DEFAULT_CHAMS_COLOR) end,
    })
    secChamsPreset:Button({
        Name = "Cyan", Callback = function() pickChamsColor(Color3.fromRGB(125, 240, 255)) end,
    })
    secChamsPreset:Button({
        Name = "Gold", Callback = function() pickChamsColor(Color3.fromRGB(255, 215, 120)) end,
    })
    secChamsPreset:Button({
        Name = "Acid lime", Callback = function() pickChamsColor(Color3.fromRGB(190, 255, 60)) end,
    })
    secChamsPreset:Button({
        Name = "Ice white", Callback = function() pickChamsColor(Color3.fromRGB(240, 248, 255)) end,
    })
    secChamsPreset:Label({
        Text = "Outline + soft fill\nColor changes live",
    })

    --================ Hat & Aura tab ================
    local tabHat = __TAB["Hat"]
    local secHat = tabHat:Section({ Name = "China hat", Side = "Left" })
    secHat:Toggle({
        Name = "Hat enabled", Flag = "fx_hat_on", Value = Config.hat.on,
        Callback = function(v) Config.hat.on = v end,
    })
    local _hatPicker, hatPickerReady = nil, false
    local hatRainbowToggle
    _hatPicker = secHat:Colorpicker({
        Name = "Hat color", Flag = "fx_hat_color",
        Value = hsvTable(Config.hat.color or DEFAULT_HAT_COLOR),
        Callback = function(_, color)
            if color then
                Config.hat.color = color
                if hatPickerReady then
                    Config.hat.rainbow = false
                    syncToggle(hatRainbowToggle, false)
                end
            end
        end,
    })
    hatPickerReady = true
    hatRainbowToggle = secHat:Toggle({
        Name = "Rainbow hat", Flag = "fx_hat_rainbow", Value = Config.hat.rainbow,
        Callback = function(v) Config.hat.rainbow = v end,
    })
    secHat:Toggle({
        Name = "Neon glow", Flag = "fx_hat_glow", Value = Config.hat.glow,
        Callback = function(v) Config.hat.glow = v end,
    })
    secHat:Slider({
        Name = "Transparency", Flag = "fx_hat_trans", Min = 0, Max = 0.9, Precise = 2,
        Value = Config.hat.transparency,
        Callback = function(v) Config.hat.transparency = v end,
    })
    secHat:Slider({
        Name = "Size", Flag = "fx_hat_size", Min = 0.4, Max = 2.5, Precise = 2, Unit = "x",
        Value = Config.hat.size,
        Callback = function(v) Config.hat.size = v end,
    })
    secHat:Slider({
        Name = "Height", Flag = "fx_hat_height", Min = -0.5, Max = 2, Precise = 2, Unit = " m",
        Value = Config.hat.height,
        Callback = function(v) Config.hat.height = v end,
    })
    secHat:Slider({
        Name = "Spin", Flag = "fx_hat_spin", Min = 0, Max = 3, Precise = 2,
        Value = Config.hat.spin,
        Callback = function(v) Config.hat.spin = v end,
    })
    secHat:Toggle({
        Name = "Vertical stripes", Flag = "fx_hat_stripes", Value = Config.hat.stripes,
        Callback = function(v) Config.hat.stripes = v end,
    })
    secHat:Slider({
        Name = "Stripe count", Flag = "fx_hat_bands", Min = 4, Max = 128, Precise = 0,
        Value = Config.hat.bands,
        Callback = function(v) Config.hat.bands = v end,
    })

    local secAura = tabHat:Section({ Name = "Character particles", Side = "Right" })
    secAura:Toggle({
        Name = "Aura enabled", Flag = "fx_aura_on", Value = Config.aura.on,
        Callback = function(v) Config.aura.on = v end,
    })
    local _auraPicker, auraPickerReady = nil, false
    local auraRainbowToggle
    _auraPicker = secAura:Colorpicker({
        Name = "Aura color", Flag = "fx_aura_color",
        Value = hsvTable(Config.aura.color),
        Callback = function(_, color)
            if color then
                Config.aura.color = color
                if auraPickerReady then
                    Config.aura.rainbow = false
                    syncToggle(auraRainbowToggle, false)
                end
            end
        end,
    })
    auraPickerReady = true
    auraRainbowToggle = secAura:Toggle({
        Name = "Rainbow aura", Flag = "fx_aura_rainbow", Value = Config.aura.rainbow,
        Callback = function(v) Config.aura.rainbow = v end,
    })
    secAura:Slider({
        Name = "Density", Flag = "fx_aura_rate", Min = 0, Max = 40, Precise = 0, Unit = " /s",
        Value = Config.aura.rate,
        Callback = function(v) Config.aura.rate = v end,
    })
    secAura:Slider({
        Name = "Lifetime", Flag = "fx_aura_life", Min = 0.3, Max = 3, Precise = 1, Unit = " s",
        Value = Config.aura.life,
        Callback = function(v) Config.aura.life = v end,
    })
    secAura:Slider({
        Name = "Size", Flag = "fx_aura_size", Min = 0.1, Max = 2, Precise = 2,
        Value = Config.aura.size,
        Callback = function(v) Config.aura.size = v end,
    })
    secAura:Slider({
        Name = "Speed", Flag = "fx_aura_speed", Min = 0, Max = 5, Precise = 1,
        Value = Config.aura.speed,
        Callback = function(v) Config.aura.speed = v end,
    })
    secAura:Slider({
        Name = "Height", Flag = "fx_aura_height", Min = -1, Max = 2, Precise = 2, Unit = " m",
        Value = Config.aura.height,
        Callback = function(v) Config.aura.height = v end,
    })

    --================ Hit Sound tab ================
    local tabSound = __TAB["Hit Sound"]
    local secSound = tabSound:Section({ Name = "Sound presets", Side = "Left" })
    secSound:Toggle({
        Name = "Hit sounds", Flag = "fx_hit_on", Value = Config.hit.on,
        Callback = function(v) Config.hit.on = v end,
    })
    local soundNames = {}
    for i, s in ipairs(SOUND_LIST) do soundNames[i] = (i .. ". " .. s.name) end
    secSound:Dropdown({
        Name = "Sound", Flag = "fx_hit_sound",
        List = singleSelectList(soundNames, Config.hit.index, function(i)
            Config.hit.index = i
        end),
    })
    secSound:Slider({
        Name = "Volume", Flag = "fx_hit_volume", Min = 0, Max = 4, Precise = 2,
        Value = Config.hit.volume,
        Callback = function(v) Config.hit.volume = v end,
    })
    secSound:Slider({
        Name = "Range", Flag = "fx_hit_range", Min = 50, Max = 600, Precise = 0, Unit = " m",
        Value = Config.hit.range,
        Callback = function(v) Config.hit.range = v end,
    })
    secSound:Toggle({
        Name = "Only my shots", Flag = "fx_hit_only_me", Value = Config.hit.requireFire,
        Callback = function(v) Config.hit.requireFire = v end,
    })
    secSound:Button({
        Name = "Test sound", Callback = function() playHitSound(false) end,
    })
    local secSoundInfo = tabSound:Section({ Name = "Info", Side = "Right" })
    secSoundInfo:Label({
        Text = "16 presets: 10 tung + 6 short\nAll clips cut off within 0.6 s\nVolume up to 4.00 · local-only playback",
    })

    --================ Tracer tab ================
    local tabTracer = __TAB["Tracer"]
    local secTracer = tabTracer:Section({ Name = "Bullet tracers", Side = "Left" })
    local secTracerCustom = tabTracer:Section({ Name = "Custom color", Side = "Right" })
    local tracerCustomToggle = secTracerCustom:Toggle({
        Name = "Use custom color", Flag = "fx_tracer_use_custom", Value = Config.tracer.useCustom,
        Callback = function(v) Config.tracer.useCustom = v end,
    })
    secTracer:Toggle({
        Name = "Tracers", Flag = "fx_tracer_on", Value = Config.tracer.on,
        Callback = function(v) Config.tracer.on = v end,
    })
    local tracerNames = {}
    for i, c in ipairs(TRACER_COLORS) do tracerNames[i] = c.name end
    secTracer:Dropdown({
        Name = "Color preset", Flag = "fx_tracer_color",
        List = singleSelectList(tracerNames, Config.tracer.colorIndex, function(i)
            Config.tracer.colorIndex = i
            Config.tracer.useCustom = false
            pcall(function() tracerCustomToggle:SetValue(false) end)
        end),
    })
    secTracer:Slider({
        Name = "Lifetime", Flag = "fx_tracer_life", Min = 0.08, Max = 1.5, Precise = 2, Unit = " s",
        Value = Config.tracer.life,
        Callback = function(v) Config.tracer.life = v end,
    })
    secTracer:Slider({
        Name = "Thickness", Flag = "fx_tracer_thick", Min = 1, Max = 8, Precise = 1,
        Value = Config.tracer.thickness,
        Callback = function(v) Config.tracer.thickness = v end,
    })
    secTracer:Button({
        Name = "Test tracer", Callback = function() onFire(true) end,
    })

    local tracerPickerReady = false
    secTracerCustom:Colorpicker({
        Name = "Tracer color", Flag = "fx_tracer_custom",
        Value = hsvTable(Config.tracer.customColor),
        Callback = function(_, color)
            if color then
                Config.tracer.customColor = color
                if not tracerPickerReady then return end
                if Config.tracer.useCustom then return end
                Config.tracer.useCustom = true
                syncToggle(tracerCustomToggle, true)
            end
        end,
    })
    tracerPickerReady = true
    secTracerCustom:Label({
        Text = "Glow + white-hot core\nLong lifetime",
    })

    --================ Extras tab ================
    local tabExtras = __TAB["Extras"]
    local secPS = tabExtras:Section({ Name = "Player smoke", Side = "Left" })
    secPS:Toggle({
        Name = "Smoke on other players", Flag = "fx_ps_on", Value = Config.playerSmoke.on,
        Callback = function(v) Config.playerSmoke.on = v end,
    })
    secPS:Dropdown({
        Name = "Style", Flag = "fx_ps_style",
        List = singleSelectList({ "Column", "Aura", "Storm" }, Config.playerSmoke.style, function(i)
            Config.playerSmoke.style = i
        end),
    })
    secPS:Slider({
        Name = "Range", Flag = "fx_ps_range", Min = 50, Max = 1200, Precise = 0, Unit = " m",
        Value = Config.playerSmoke.range,
        Callback = function(v) Config.playerSmoke.range = v end,
    })
    secPS:Slider({
        Name = "Density", Flag = "fx_ps_rate", Min = 1, Max = 40, Precise = 0, Unit = " /s",
        Value = Config.playerSmoke.rate,
        Callback = function(v) Config.playerSmoke.rate = v end,
    })
    secPS:Slider({
        Name = "Lifetime", Flag = "fx_ps_life", Min = 0.5, Max = 6, Precise = 1, Unit = " s",
        Value = Config.playerSmoke.life,
        Callback = function(v) Config.playerSmoke.life = v end,
    })
    secPS:Slider({
        Name = "Size", Flag = "fx_ps_size", Min = 0.8, Max = 8, Precise = 1,
        Value = Config.playerSmoke.size,
        Callback = function(v) Config.playerSmoke.size = v end,
    })
    secPS:Slider({
        Name = "Rise", Flag = "fx_ps_rise", Min = -1, Max = 8, Precise = 1,
        Value = Config.playerSmoke.rise,
        Callback = function(v) Config.playerSmoke.rise = v end,
    })
    secPS:Slider({
        Name = "Spread", Flag = "fx_ps_spread", Min = 5, Max = 80, Precise = 0, Unit = "°",
        Value = Config.playerSmoke.spread,
        Callback = function(v) Config.playerSmoke.spread = v end,
    })
    secPS:Slider({
        Name = "Opacity", Flag = "fx_ps_opacity", Min = 0.05, Max = 1, Precise = 2,
        Value = Config.playerSmoke.opacity,
        Callback = function(v) Config.playerSmoke.opacity = v end,
    })
    secPS:Slider({
        Name = "Height", Flag = "fx_ps_height", Min = -2, Max = 3, Precise = 2, Unit = " m",
        Value = Config.playerSmoke.height,
        Callback = function(v) Config.playerSmoke.height = v end,
    })

    local secPSLook = tabExtras:Section({ Name = "Smoke look", Side = "Right" })
    local _psPicker, psPickerReady = nil, false
    local psRainbowToggle
    _psPicker = secPSLook:Colorpicker({
        Name = "Smoke color", Flag = "fx_ps_color",
        Value = hsvTable(Config.playerSmoke.color),
        Callback = function(_, color)
            if color then
                Config.playerSmoke.color = color
                if psPickerReady then
                    Config.playerSmoke.rainbow = false
                    syncToggle(psRainbowToggle, false)
                end
            end
        end,
    })
    psPickerReady = true
    psRainbowToggle = secPSLook:Toggle({
        Name = "Rainbow smoke", Flag = "fx_ps_rainbow", Value = Config.playerSmoke.rainbow,
        Callback = function(v) Config.playerSmoke.rainbow = v end,
    })
    secPSLook:Label({
        Text = "Local-only camera particles\nColumn = tall plume, Aura = body cloud, Storm = wide churn",
    })

    --================ Camera tab ================
    local tabCamera = __TAB["Camera"]
    local secFov = tabCamera:Section({ Name = "FOV override", Side = "Left" })
    secFov:Toggle({
        Name = "Custom FOV", Flag = "fx_cam_fov_on", Value = Config.camera.fovOn,
        Callback = function(v) Config.camera.fovOn = v end,
    })
    secFov:Slider({
        Name = "Field of view", Flag = "fx_cam_fov", Min = 40, Max = 120, Precise = 0, Unit = "°",
        Value = Config.camera.fov,
        Callback = function(v) Config.camera.fov = v end,
    })
    secFov:Label({
        Text = "Anti-cheat-guarded FieldOfView\nGame writes are forced back; game reads see vanilla FOV",
    })
    local secSpin = tabCamera:Section({ Name = "Spinbot", Side = "Right" })
    secSpin:Toggle({
        Name = "Spinbot enabled", Flag = "fx_cam_spinbot", Value = Config.camera.spinbot,
        Callback = function(v) Config.camera.spinbot = v end,
    })
    secSpin:Slider({
        Name = "Spin speed", Flag = "fx_cam_spinbot_speed", Min = 60, Max = 7200, Precise = 0, Unit = " deg/s",
        Value = Config.camera.spinbotSpeed,
        Callback = function(v) Config.camera.spinbotSpeed = v end,
    })
    secSpin:Label({
        Text = "Fast local body spinner\nAutoRotate is disabled while active and restored after",
    })

    --================ World tab ================
    local tabWorld = __TAB["World"]
    local wWorldOn, wBright, wContrast, wSat, wTint, wSoft, wBloomToggle
    local wBloomInt, wBloomSize, wBloomThr
    local wAmbientToggle, wOutdoorToggle, wPicker, wAmbientPicker, wOutdoorPicker

    local secWorld = tabWorld:Section({ Name = "Lighting", Side = "Left" })
    wWorldOn = secWorld:Toggle({
        Name = "World FX enabled", Flag = "fx_world_on", Value = Config.world.on,
        Callback = function(v) Config.world.on = v end,
    })
    wBright = secWorld:Slider({
        Name = "Brightness", Flag = "fx_world_bright", Min = -1, Max = 1, Precise = 2,
        Value = Config.world.brightness,
        Callback = function(v) Config.world.brightness = v end,
    })
    wContrast = secWorld:Slider({
        Name = "Contrast", Flag = "fx_world_contrast", Min = -1, Max = 1, Precise = 2,
        Value = Config.world.contrast,
        Callback = function(v) Config.world.contrast = v end,
    })
    wSat = secWorld:Slider({
        Name = "Saturation", Flag = "fx_world_sat", Min = -1, Max = 1, Precise = 2,
        Value = Config.world.saturation,
        Callback = function(v) Config.world.saturation = v end,
    })
    wTint = secWorld:Slider({
        Name = "Tint strength", Flag = "fx_world_tint", Min = 0, Max = 1, Precise = 2,
        Value = Config.world.tintStrength,
        Callback = function(v) Config.world.tintStrength = v end,
    })
    wPicker = secWorld:Colorpicker({
        Name = "Tint color", Flag = "fx_world_color",
        Value = hsvTable(Config.world.color),
        Callback = function(_, color)
            if color then
                Config.world.color = color
                if Config.world.tintStrength < 0.12 then syncSlider(wTint, 0.3) end
            end
        end,
    })

    local secLens = tabWorld:Section({ Name = "Lens FX", Side = "Left" })
    wBloomToggle = secLens:Toggle({
        Name = "Bloom enabled", Flag = "fx_world_bloom", Value = Config.world.bloom,
        Callback = function(v) Config.world.bloom = v end,
    })
    wBloomInt = secLens:Slider({
        Name = "Bloom intensity", Flag = "fx_world_bloom_int", Min = 0, Max = 1, Precise = 2,
        Value = Config.world.bloomIntensity,
        Callback = function(v) Config.world.bloomIntensity = v end,
    })
    wBloomSize = secLens:Slider({
        Name = "Bloom spread", Flag = "fx_world_bloom_size", Min = 0, Max = 100, Precise = 0,
        Value = Config.world.bloomSpread,
        Callback = function(v) Config.world.bloomSpread = v end,
    })
    wBloomThr = secLens:Slider({
        Name = "Bloom threshold", Flag = "fx_world_bloom_thr", Min = 0, Max = 2, Precise = 2,
        Value = Config.world.bloomThreshold,
        Callback = function(v) Config.world.bloomThreshold = v end,
    })
    wSoft = secLens:Slider({
        Name = "Glass softness", Flag = "fx_world_soft", Min = 0, Max = 1, Precise = 2,
        Value = Config.world.softness,
        Callback = function(v) Config.world.softness = v end,
    })

    local secWorldPreset = tabWorld:Section({ Name = "Palettes", Side = "Right" })
    local worldPresets = {
        { name = "Acid green (default)", brightness = -0.025, contrast = 0.12, saturation = -0.18,
          bloom = true, bloomIntensity = 0.45, bloomSpread = 22, bloomThreshold = 1.05, softness = 0.35,
          color = ACID_TINT, tintStrength = 0.78,
          ambientOn = true, ambient = ACID_AMBIENT, outdoorOn = true, outdoor = ACID_OUTDOOR },
        { name = "Pink neon", brightness = -0.02, contrast = 0.14, saturation = -0.08,
          bloom = true, bloomIntensity = 0.42, bloomSpread = 20, bloomThreshold = 1.00, softness = 0.28,
          color = Color3.fromRGB(255, 130, 210), tintStrength = 0.65,
          ambientOn = true, ambient = Color3.fromRGB(150, 90, 130), outdoorOn = true, outdoor = Color3.fromRGB(200, 130, 170) },
        { name = "Toxic lime", brightness = 0.00, contrast = 0.16, saturation = -0.10,
          bloom = true, bloomIntensity = 0.50, bloomSpread = 24, bloomThreshold = 1.00, softness = 0.25,
          color = Color3.fromRGB(140, 255, 90), tintStrength = 0.70,
          ambientOn = true, ambient = Color3.fromRGB(90, 160, 60), outdoorOn = true, outdoor = Color3.fromRGB(140, 200, 90) },
        { name = "Cold blue", brightness = -0.04, contrast = 0.14, saturation = -0.05,
          bloom = true, bloomIntensity = 0.40, bloomSpread = 22, bloomThreshold = 1.10, softness = 0.30,
          color = Color3.fromRGB(140, 210, 255), tintStrength = 0.62,
          ambientOn = true, ambient = Color3.fromRGB(80, 120, 160), outdoorOn = true, outdoor = Color3.fromRGB(110, 160, 210) },
        { name = "Warm gold", brightness = -0.03, contrast = 0.12, saturation = 0.02,
          bloom = true, bloomIntensity = 0.40, bloomSpread = 20, bloomThreshold = 1.10, softness = 0.24,
          color = Color3.fromRGB(255, 210, 140), tintStrength = 0.58,
          ambientOn = true, ambient = Color3.fromRGB(150, 120, 80), outdoorOn = true, outdoor = Color3.fromRGB(210, 175, 120) },
        { name = "Violet dusk", brightness = -0.05, contrast = 0.15, saturation = 0.00,
          bloom = true, bloomIntensity = 0.44, bloomSpread = 23, bloomThreshold = 1.05, softness = 0.30,
          color = Color3.fromRGB(200, 140, 255), tintStrength = 0.66,
          ambientOn = true, ambient = Color3.fromRGB(110, 80, 160), outdoorOn = true, outdoor = Color3.fromRGB(150, 110, 210) },
    }

    local secWorldEnv = tabWorld:Section({ Name = "Ambient light", Side = "Right" })
    wAmbientToggle = secWorldEnv:Toggle({
        Name = "Ambient color", Flag = "fx_world_ambient_on", Value = Config.world.ambientOn,
        Callback = function(v) Config.world.ambientOn = v end,
    })
    wOutdoorToggle = secWorldEnv:Toggle({
        Name = "Outdoor ambient", Flag = "fx_world_outdoor_on", Value = Config.world.outdoorOn,
        Callback = function(v) Config.world.outdoorOn = v end,
    })
    wAmbientPicker = secWorldEnv:Colorpicker({
        Name = "Ambient tint", Flag = "fx_world_ambient",
        Value = hsvTable(Config.world.ambient),
        Callback = function(_, color)
            if color then
                Config.world.ambient = color
                if not Config.world.ambientOn then syncToggle(wAmbientToggle, true) end
            end
        end,
    })
    wOutdoorPicker = secWorldEnv:Colorpicker({
        Name = "Outdoor tint", Flag = "fx_world_outdoor",
        Value = hsvTable(Config.world.outdoor),
        Callback = function(_, color)
            if color then
                Config.world.outdoor = color
                if not Config.world.outdoorOn then syncToggle(wOutdoorToggle, true) end
            end
        end,
    })

    local secNebula = tabWorld:Section({ Name = "Nebula", Side = "Right" })
    local _wNebulaToggle = secNebula:Toggle({
        Name = "Nebula sky", Flag = "fx_world_nebula", Value = Config.world.nebula,
        Callback = function(v) Config.world.nebula = v end,
    })
    local nebulaNames = {}
    for i, p in ipairs(NEBULA_PALETTES) do nebulaNames[i] = p.name end
    secNebula:Dropdown({
        Name = "Nebula palette", Flag = "fx_world_nebula_pal",
        List = singleSelectList(nebulaNames, Config.world.nebulaPalette, function(i)
            Config.world.nebulaPalette = i
        end),
    })
    secNebula:Slider({
        Name = "Stars", Flag = "fx_world_nebula_stars", Min = 0, Max = 5000, Precise = 0,
        Value = Config.world.nebulaStars,
        Callback = function(v) Config.world.nebulaStars = v end,
    })
    secNebula:Label({
        Text = "Anti-cheat-guarded Sky override\nGame resets are forced back; vanilla reads are masked",
    })

    local function applyWorldPreset(p)
        for k, v in pairs(p) do
            if k ~= "name" then Config.world[k] = v end
        end
        syncToggle(wWorldOn, Config.world.on)
        syncSlider(wBright, Config.world.brightness)
        syncSlider(wContrast, Config.world.contrast)
        syncSlider(wSat, Config.world.saturation)
        syncSlider(wTint, Config.world.tintStrength)
        syncSlider(wSoft, Config.world.softness)
        syncToggle(wBloomToggle, Config.world.bloom)
        syncSlider(wBloomInt, Config.world.bloomIntensity)
        syncSlider(wBloomSize, Config.world.bloomSpread)
        syncSlider(wBloomThr, Config.world.bloomThreshold)
        syncToggle(wAmbientToggle, Config.world.ambientOn)
        syncToggle(wOutdoorToggle, Config.world.outdoorOn)
        syncPicker(wPicker, Config.world.color)
        syncPicker(wAmbientPicker, Config.world.ambient)
        syncPicker(wOutdoorPicker, Config.world.outdoor)
    end
    for _, p in ipairs(worldPresets) do
        secWorldPreset:Button({
            Name = p.name,
            Callback = function() applyWorldPreset(p) end,
        })
    end
    secWorldPreset:Label({
        Text = "Tint color = full-screen palette\nAmbient and outdoor color keep the scene acid-tinted",
    })

    local secFog = tabWorld:Section({ Name = "Fog", Side = "Right" })
    secFog:Toggle({
        Name = "Fog enabled", Flag = "fx_world_fog_on", Value = Config.world.fogOn,
        Callback = function(v) Config.world.fogOn = v end,
    })
    secFog:Colorpicker({
        Name = "Fog color", Flag = "fx_world_fog_color",
        Value = hsvTable(Config.world.fogColor),
        Callback = function(_, color)
            if color then Config.world.fogColor = color end
        end,
    })
    secFog:Slider({
        Name = "Fog start", Flag = "fx_world_fog_start", Min = 0, Max = 1000, Precise = 0, Unit = " m",
        Value = Config.world.fogStart,
        Callback = function(v) Config.world.fogStart = v end,
    })
    secFog:Slider({
        Name = "Fog depth (end)", Flag = "fx_world_fog_end", Min = 10, Max = 5000, Precise = 0, Unit = " m",
        Value = Config.world.fogEnd,
        Callback = function(v)
            Config.world.fogEnd = math.max(v, (Config.world.fogStart or 0) + 1)
        end,
    })
    secFog:Label({
        Text = "Anti-cheat-guarded Lighting.Fog\nStart = where haze begins, depth = full fog distance",
    })

    --================ Settings tab ================
    do
        local MENU_THEMES = {
            { name = "Sakura", accent = Color3.fromRGB(255, 156, 189), secondary = Color3.fromRGB(196, 160, 255) },
            { name = "Lilac", accent = Color3.fromRGB(190, 162, 255), secondary = Color3.fromRGB(243, 175, 255) },
            { name = "Mint", accent = Color3.fromRGB(115, 238, 203), secondary = Color3.fromRGB(169, 232, 255) },
            { name = "Ice", accent = Color3.fromRGB(134, 217, 255), secondary = Color3.fromRGB(166, 178, 255) },
            { name = "Amber", accent = Color3.fromRGB(255, 203, 112), secondary = Color3.fromRGB(255, 150, 139) },
            { name = "Coral", accent = Color3.fromRGB(255, 137, 126), secondary = Color3.fromRGB(255, 200, 152) },
            { name = "Lime", accent = Color3.fromRGB(190, 241, 124), secondary = Color3.fromRGB(101, 232, 173) },
            { name = "Graphite", accent = Color3.fromRGB(229, 235, 252), secondary = Color3.fromRGB(157, 174, 198) },
            { name = "Космос", accent = Color3.fromRGB(108, 140, 255), secondary = Color3.fromRGB(143, 107, 255) },
            { name = "Туманность", accent = Color3.fromRGB(255, 107, 213), secondary = Color3.fromRGB(91, 231, 255) },
            { name = "Чёрная дыра", accent = Color3.fromRGB(255, 200, 87), secondary = Color3.fromRGB(255, 159, 67) },
            { name = "Северное сияние", accent = Color3.fromRGB(79, 255, 176), secondary = Color3.fromRGB(160, 124, 255) },
            { name = "Марс", accent = Color3.fromRGB(255, 120, 73), secondary = Color3.fromRGB(255, 92, 108) },
            { name = "Океан", accent = Color3.fromRGB(57, 184, 255), secondary = Color3.fromRGB(79, 227, 208) },
            { name = "Неон", accent = Color3.fromRGB(57, 255, 136), secondary = Color3.fromRGB(255, 79, 216) },
            { name = "Закат", accent = Color3.fromRGB(255, 154, 90), secondary = Color3.fromRGB(255, 111, 145) },
        }
        local themeNames = {}
        for i, p in ipairs(MENU_THEMES) do themeNames[i] = p.name end
        local menuThemeIdx = 1
        local menuW, menuH = 560, 560
        local setEls = {}
        local tabSettings = __TAB["Settings"]

        local function applyTheme(i, customAccent)
            local p = MENU_THEMES[i] or MENU_THEMES[1]
            local accent = customAccent or p.accent
            local secondary = customAccent and customAccent:Lerp(Color3.fromRGB(255, 255, 255), 0.35) or p.secondary
            pcall(function() W:SetColor(accent) end)
            watermark.setAccent(accent, secondary)
        end
        local function setWindowSize(w, h)
            menuW = clamp(math.floor((tonumber(w) or 560) + 0.5), 440, 900)
            menuH = clamp(math.floor((tonumber(h) or 560) + 0.5), 420, 760)
            pcall(function() W:SetSize(UDim2.fromOffset(menuW, menuH)) end)
            pcall(function() W:SetPosition(UDim2.new(0.5, -math.floor(menuW / 2), 0.5, -math.floor(menuH / 2))) end)
        end
        local function parseHex(textValue)
            local clean = tostring(textValue or ""):gsub("#", ""):match("^%x%x%x%x%x%x$")
            if not clean then return nil end
            local okHex, col = pcall(Color3.fromHex, clean)
            if okHex and typeof(col) == "Color3" then return col end
            return nil
        end

        local secLook = tabSettings:Section({ Name = "Appearance", Side = "Left" })
        setEls.theme = secLook:Dropdown({
            Name = "Theme palette", Flag = "set_theme",
            List = singleSelectList(themeNames, menuThemeIdx, function(i)
                menuThemeIdx = i
                applyTheme(i, nil)
            end),
        })
        setEls.accent = secLook:Colorpicker({
            Name = "Accent color", Flag = "set_accent",
            Value = hsvTable(Color3.fromRGB(255, 144, 179)),
            Callback = function(_, color)
                if color then applyTheme(menuThemeIdx, color) end
            end,
        })
        secLook:Textbox({
            Name = "Accent hex (RRGGBB)", Flag = "set_accent_hex", Placeholder = "FF9CBD",
            Callback = function(textValue)
                local col = parseHex(textValue)
                if col then applyTheme(menuThemeIdx, col) end
            end,
        })
        setEls.width = secLook:Slider({
            Name = "Window width", Flag = "set_win_w", Min = 440, Max = 900, Precise = 0, Unit = " px",
            Value = menuW,
            Callback = function(v) setWindowSize(v, menuH) end,
        })
        setEls.height = secLook:Slider({
            Name = "Window height", Flag = "set_win_h", Min = 420, Max = 760, Precise = 0, Unit = " px",
            Value = menuH,
            Callback = function(v) setWindowSize(menuW, v) end,
        })

        local secWm = tabSettings:Section({ Name = "Watermark", Side = "Left" })
        setEls.wmOn = secWm:Toggle({
            Name = "Watermark", Flag = "set_wm_on", Value = Config.watermark.on,
            Callback = function(v) Config.watermark.on = v end,
        })
        setEls.wmGlow = secWm:Toggle({
            Name = "Watermark glow", Flag = "set_wm_glow", Value = Config.watermark.glow,
            Callback = function(v) Config.watermark.glow = v end,
        })
        setEls.wmSpeed = secWm:Slider({
            Name = "Watermark speed", Flag = "set_wm_speed", Min = 0, Max = 4, Precise = 1, Unit = "x",
            Value = Config.watermark.speed,
            Callback = function(v) Config.watermark.speed = v end,
        })
        setEls.wmOpacity = secWm:Slider({
            Name = "Watermark opacity", Flag = "set_wm_opacity", Min = 0.2, Max = 1, Precise = 2,
            Value = Config.watermark.opacity,
            Callback = function(v) Config.watermark.opacity = v end,
        })

        local function resetWatermark()
            Config.watermark.on = true
            Config.watermark.glow = true
            Config.watermark.speed = 1.6
            Config.watermark.opacity = 1
            Config.watermark.px = 0
            Config.watermark.py = 12
            Config.watermark.accent = Color3.fromRGB(156, 86, 255)
            Config.watermark.secondary = Color3.fromRGB(214, 178, 255)
            syncToggle(setEls.wmOn, true)
            syncToggle(setEls.wmGlow, true)
            syncSlider(setEls.wmSpeed, 1.6)
            syncSlider(setEls.wmOpacity, 1)
            watermark.applyColors()
            watermark.syncPosition()
        end
        secWm:Button({ Name = "Reset watermark", Callback = resetWatermark })

        local secHelp = tabSettings:Section({ Name = "Controls", Side = "Right" })
        secHelp:Label({ Text = "RightShift — open / close the menu\nWatermark — drag the island to move it, hover to expand\nF7 — SCP HUD settings window (widgets / themes)\nSettings apply live for this session" })
        local secCfgNote = tabSettings:Section({ Name = "Configs", Side = "Right" })
        secCfgNote:Label({ Text = "Presets live in the Config tab — create, save, load, delete." })
        local secReset = tabSettings:Section({ Name = "Reset", Side = "Right" })
        secReset:Button({
            Name = "Reset Settings",
            Callback = function()
                menuThemeIdx = 1
                applyTheme(1, nil)
                setWindowSize(560, 560)
                syncSlider(setEls.width, 560)
                syncSlider(setEls.height, 560)
                resetWatermark()
                pcall(function() W:SetColor(Color3.fromRGB(255, 144, 179)) end)
                watermark.setAccent(Color3.fromRGB(156, 86, 255), Color3.fromRGB(214, 178, 255))
                watermark.applyColors()
                if setEls.theme then pcall(function() setEls.theme:SetValue({ themeNames[1] }) end) end
                syncPicker(setEls.accent, Color3.fromRGB(255, 144, 179))
            end,
        })
    end

    --================ Aim tab (SCP.txt engine) ================
    do
        local tabAim = __TAB["Aim"]
        local secAim = tabAim:Section({ Name = "Silent Aim", Side = "Left" })
        local function aimToggle(name, flag, key)
            secAim:Toggle({
                Name = name, Flag = flag, Value = Config.aim[key],
                Callback = function(v) Config.aim[key] = v; engineApply() end,
            })
        end
        aimToggle("Silent aim", "aim_silent", "silent")
        aimToggle("Show FOV ring", "aim_showfov", "showFov")
        aimToggle("Wall check", "aim_wallcheck", "wallCheck")
        aimToggle("Team check", "aim_teamcheck", "teamCheck")
        aimToggle("Include NPCs", "aim_npcs", "includeNPCs")
        aimToggle("Target SCPs", "aim_scps", "targetSCPs")
        aimToggle("Ray spoof", "aim_rayspoof", "raySpoof")
        aimToggle("Target indicator", "aim_indicator", "indicator")
        aimToggle("Auto reload", "aim_autoreload", "autoReload")
        secAim:Slider({
            Name = "FOV radius", Flag = "aim_fovpx", Min = 10, Max = 2000, Precise = 0, Unit = " px",
            Value = Config.aim.fovPx,
            Callback = function(v) Config.aim.fovPx = v; engineApply() end,
        })
        secAim:Slider({
            Name = "Max distance", Flag = "aim_maxdist", Min = 50, Max = 2000, Precise = 0, Unit = " studs",
            Value = Config.aim.maxDistance,
            Callback = function(v) Config.aim.maxDistance = v; engineApply() end,
        })
        local tpNames = {}
        for i, v in ipairs(ENGINE.targetPartList) do tpNames[i] = tostring(v) end
        local tpIdx = 1
        for i, n in ipairs(tpNames) do if n == Config.aim.targetPart then tpIdx = i end end
        secAim:Dropdown({
            Name = "Target part", Flag = "aim_part",
            List = singleSelectList(tpNames, tpIdx, function(i)
                Config.aim.targetPart = tpNames[i] or "Auto"; engineApply()
            end),
        })

        local secAim2 = tabAim:Section({ Name = "Hit chances", Side = "Right" })
        secAim2:Slider({
            Name = "Hit chance", Flag = "aim_hitchance", Min = 0, Max = 100, Precise = 0, Unit = "%",
            Value = Config.aim.hitChance,
            Callback = function(v) Config.aim.hitChance = v; engineApply() end,
        })
        secAim2:Slider({
            Name = "Head chance", Flag = "aim_headchance", Min = 0, Max = 100, Precise = 0, Unit = "%",
            Value = Config.aim.headChance,
            Callback = function(v) Config.aim.headChance = v; engineApply() end,
        })
        secAim2:Slider({
            Name = "Torso chance", Flag = "aim_torsochance", Min = 0, Max = 100, Precise = 0, Unit = "%",
            Value = Config.aim.torsoChance,
            Callback = function(v) Config.aim.torsoChance = v; engineApply() end,
        })
        secAim2:Slider({
            Name = "Root chance", Flag = "aim_rootchance", Min = 0, Max = 100, Precise = 0, Unit = "%",
            Value = Config.aim.rootChance,
            Callback = function(v) Config.aim.rootChance = v; engineApply() end,
        })
        secAim2:Button({
            Name = "Clear manual target",
            Callback = function() ENGINE.api.setTarget(nil) end,
        })
        secAim2:Button({
            Name = "Print silent aim report",
            Callback = function() pcall(ENGINE.api.report) end,
        })
        secAim2:Label({
            Text = "Silent aim rewrites gun payloads + ViewportPointToRay,\nFOV ring + target marker are drawn on screen.",
        })
    end

    --================ Movement tab (SCP.txt engine) ================
    do
        local tabMove = __TAB["Movement"]
        local secSpd = tabMove:Section({ Name = "Speed bypass", Side = "Left" })
        secSpd:Toggle({
            Name = "WalkSpeed override", Flag = "mv_speedon", Value = Config.movement.speedOn,
            Callback = function(v) Config.movement.speedOn = v; engineApply() end,
        })
        secSpd:Slider({
            Name = "WalkSpeed", Flag = "mv_speed", Min = 8, Max = 48, Precise = 0, Unit = " studs/s",
            Value = Config.movement.speed,
            Callback = function(v) Config.movement.speed = v; engineApply() end,
        })
        secSpd:Toggle({
            Name = "Speedhack (multiplier)", Flag = "mv_speedhack", Value = Config.movement.speedHack,
            Callback = function(v) Config.movement.speedHack = v; engineApply() end,
        })
        secSpd:Slider({
            Name = "Speedhack multiplier (x0.1)", Flag = "mv_speedmult", Min = 10, Max = 20, Precise = 0, Unit = "0%",
            Value = Config.movement.speedMult,
            Callback = function(v) Config.movement.speedMult = v; engineApply() end,
        })
        secSpd:Toggle({
            Name = "Humanoid spoof", Flag = "mv_spoof", Value = Config.movement.spoof,
            Callback = function(v) Config.movement.spoof = v; engineApply() end,
        })
        secSpd:Toggle({
            Name = "Anti-Slowdown", Flag = "mv_antislow", Value = Config.movement.antiSlowdown,
            Callback = function(v) Config.movement.antiSlowdown = v; engineApply() end,
        })
        secSpd:Toggle({
            Name = "Anti AFK", Flag = "mv_antiafk", Value = Config.movement.antiAfk,
            Callback = function(v) Config.movement.antiAfk = v; engineApply() end,
        })
        secSpd:Toggle({
            Name = "Noclip", Flag = "mv_noclip", Value = Config.movement.noclip,
            Callback = function(v) Config.movement.noclip = v; engineApply() end,
        })

        local secMove2 = tabMove:Section({ Name = "Flight / Fling", Side = "Right" })
        secMove2:Toggle({
            Name = "Fly", Flag = "mv_fly", Value = Config.movement.fly,
            Callback = function(v) Config.movement.fly = v; engineApply() end,
        })
        secMove2:Slider({
            Name = "Fly speed", Flag = "mv_flyspeed", Min = 5, Max = 100, Precise = 0, Unit = " studs/s",
            Value = Config.movement.flySpeed,
            Callback = function(v) Config.movement.flySpeed = v; engineApply() end,
        })
        secMove2:Toggle({
            Name = "Fling", Flag = "mv_fling", Value = Config.movement.fling,
            Callback = function(v) Config.movement.fling = v; engineApply() end,
        })
        secMove2:Toggle({
            Name = "Fling V2 (body impulse)", Flag = "mv_flingv2", Value = Config.movement.flingV2,
            Callback = function(v) Config.movement.flingV2 = v; engineApply() end,
        })
        secMove2:Slider({
            Name = "Fling power", Flag = "mv_flingpower", Min = 100, Max = 600, Precise = 0,
            Value = Config.movement.flingPower,
            Callback = function(v) Config.movement.flingPower = v; engineApply() end,
        })
        secMove2:Slider({
            Name = "Fling radius", Flag = "mv_flingradius", Min = 1, Max = 30, Precise = 0, Unit = " studs",
            Value = Config.movement.flingRadius,
            Callback = function(v) Config.movement.flingRadius = v; engineApply() end,
        })
        secMove2:Button({
            Name = "Run speed diagnostic",
            Callback = function() pcall(function() return ENGINE.api.speedDiag() end) end,
        })
        secMove2:Button({
            Name = "Reset movement",
            Callback = function()
                pcall(ENGINE.api.speedOff)
                Config.movement.speedOn = false
                Config.movement.noclip = false
                Config.movement.fly = false
                engineApply()
            end,
        })

        local secTp = tabMove:Section({ Name = "Teleport", Side = "Right" })
        local locs = ENGINE.teleportLocations or {}
        local scps = ENGINE.teleportSCPs or {}
        local locNames, scpNames = {}, {}
        for i, t in ipairs(locs) do locNames[i] = tostring(t[1]) end
        for i, t in ipairs(scps) do scpNames[i] = tostring(t[1]) end
        local locIdx, scpIdx = 1, 1
        secTp:Dropdown({
            Name = "Location", Flag = "mv_tp_loc",
            List = singleSelectList(locNames, locIdx, function(i) locIdx = i end),
        })
        secTp:Button({
            Name = "Teleport to location",
            Callback = function()
                local t = locs[locIdx]
                if t then ENGINE.api.teleport(t[2], t[3], t[4]) end
            end,
        })
        secTp:Dropdown({
            Name = "SCP chamber", Flag = "mv_tp_scp",
            List = singleSelectList(scpNames, scpIdx, function(i) scpIdx = i end),
        })
        secTp:Button({
            Name = "Teleport to SCP",
            Callback = function()
                local t = scps[scpIdx]
                if t then ENGINE.api.teleport(t[2], t[3], t[4]) end
            end,
        })
    end

    --================ ESP tab (SCP.txt engine) ================
    do
        local tabEsp = __TAB["ESP"]
        local secEsp = tabEsp:Section({ Name = "Sakura ESP", Side = "Left" })
        local function espToggle(name, flag, key)
            secEsp:Toggle({
                Name = name, Flag = flag, Value = Config.esp[key],
                Callback = function(v) Config.esp[key] = v; engineApply() end,
            })
        end
        espToggle("ESP enabled", "esp_on", "esp")
        espToggle("Boxes", "esp_boxes", "boxes")
        espToggle("Tracers", "esp_tracers", "tracers")
        espToggle("Team labels", "esp_team", "team")
        espToggle("Sakura flower", "esp_flower", "flower")
        espToggle("ESP team check", "esp_teamcheck", "espTeamCheck")
        secEsp:Slider({
            Name = "ESP max distance", Flag = "esp_maxdist", Min = 50, Max = 5000, Precise = 0, Unit = " studs",
            Value = Config.esp.espMaxDistance,
            Callback = function(v) Config.esp.espMaxDistance = v; engineApply() end,
        })
        secEsp:Slider({
            Name = "Flower spin", Flag = "esp_spin", Min = 0, Max = 720, Precise = 0, Unit = " deg/s",
            Value = Config.esp.espSpin,
            Callback = function(v) Config.esp.espSpin = v; engineApply() end,
        })

        local secEsp2 = tabEsp:Section({ Name = "Highlight Chams", Side = "Right" })
        secEsp2:Toggle({
            Name = "ESP chams (Highlight)", Flag = "esp_chams", Value = Config.esp.chams,
            Callback = function(v) Config.esp.chams = v; engineApply() end,
        })
        secEsp2:Toggle({
            Name = "ESP chams through walls", Flag = "esp_chamswalls", Value = Config.esp.chamsWalls,
            Callback = function(v) Config.esp.chamsWalls = v; engineApply() end,
        })

        local secWorldX = tabEsp:Section({ Name = "World extras", Side = "Right" })
        secWorldX:Toggle({
            Name = "Fullbright", Flag = "wx_fullbright", Value = Config.worldExtra.fullbright,
            Callback = function(v) Config.worldExtra.fullbright = v; engineApply() end,
        })
        secWorldX:Toggle({
            Name = "No fog", Flag = "wx_nofog", Value = Config.worldExtra.noFog,
            Callback = function(v) Config.worldExtra.noFog = v; engineApply() end,
        })
        secWorldX:Toggle({
            Name = "Camera FOV override", Flag = "wx_camfovon", Value = Config.worldExtra.camFovOn,
            Callback = function(v) Config.worldExtra.camFovOn = v; engineApply() end,
        })
        secWorldX:Slider({
            Name = "Camera FOV", Flag = "wx_camfov", Min = 40, Max = 120, Precise = 0, Unit = " deg",
            Value = Config.worldExtra.camFov,
            Callback = function(v) Config.worldExtra.camFov = v; engineApply() end,
        })
        secWorldX:Toggle({
            Name = "SCP ESP (chambers / objects)", Flag = "wx_scpesp", Value = Config.scpEsp.on,
            Callback = function(v) Config.scpEsp.on = v; engineApply() end,
        })
        secWorldX:Toggle({
            Name = "SCP ESP names", Flag = "wx_scpespnames", Value = Config.scpEsp.names,
            Callback = function(v) Config.scpEsp.names = v; engineApply() end,
        })
    end

    --================ Extras tab (SCP.txt engine) ================
    do
        local tabExtra = __TAB["Roleplay"]
        local secRp = tabExtra:Section({ Name = "Roleplay", Side = "Left" })
        secRp:Toggle({
            Name = "Anti NameTag", Flag = "ex_antiname", Value = Config.extras.antiNameTag,
            Callback = function(v) Config.extras.antiNameTag = v; engineApply() end,
        })
        secRp:Toggle({
            Name = "Fall reducer", Flag = "ex_fall", Value = Config.extras.fallReducer,
            Callback = function(v) Config.extras.fallReducer = v; engineApply() end,
        })
        secRp:Toggle({
            Name = "Auto buy", Flag = "ex_autobuy", Value = Config.extras.autoBuy,
            Callback = function(v) Config.extras.autoBuy = v; engineApply() end,
        })
        local abNames = {}
        for i, v in ipairs(ENGINE.autoBuyList or {}) do abNames[i] = tostring(v) end
        local abIdx = 1
        for i, n in ipairs(abNames) do if n == Config.extras.autoBuyItem then abIdx = i end end
        secRp:Dropdown({
            Name = "Auto buy item", Flag = "ex_autobuyitem",
            List = singleSelectList(abNames, abIdx, function(i)
                Config.extras.autoBuyItem = abNames[i] or "M9"; engineApply()
            end),
        })
        secRp:Toggle({
            Name = "Auto hatch", Flag = "ex_autohatch", Value = Config.extras.autoHatch,
            Callback = function(v) Config.extras.autoHatch = v; engineApply() end,
        })
        secRp:Toggle({
            Name = "Interact hack (C4 / generator)", Flag = "ex_interact", Value = Config.extras.interactHack,
            Callback = function(v) Config.extras.interactHack = v; engineApply() end,
        })
        secRp:Toggle({
            Name = "Interact prompts", Flag = "ex_interactprompt", Value = Config.extras.interactPrompt,
            Callback = function(v) Config.extras.interactPrompt = v; engineApply() end,
        })
    end

    --================ Skins tab (SCP.txt engine) ================
    do
        local tabCos = __TAB["Skins"]
        local secWep = tabCos:Section({ Name = "Weapon skins", Side = "Left" })
        secWep:Toggle({
            Name = "Weapon skin enabled", Flag = "wp_on", Value = Config.weapon.on,
            Callback = function(v) Config.weapon.on = v; engineApply() end,
        })
        local skinNames, matNames, tintNames = {}, {}, {}
        for i, v in ipairs(ENGINE.weaponSkinList or {}) do skinNames[i] = tostring(v) end
        for i, v in ipairs(ENGINE.skinMaterialList or {}) do matNames[i] = tostring(v) end
        for i, v in ipairs(ENGINE.tintList or {}) do tintNames[i] = tostring(v) end
        local skinIdx, matIdx, tintIdx = 1, 1, 1
        for i, n in ipairs(skinNames) do if n == Config.weapon.skinName then skinIdx = i end end
        for i, n in ipairs(matNames) do if n == Config.weapon.material then matIdx = i end end
        for i, n in ipairs(tintNames) do if n == Config.weapon.tint then tintIdx = i end end
        secWep:Dropdown({
            Name = "Skin texture", Flag = "wp_skin",
            List = singleSelectList(skinNames, skinIdx, function(i)
                Config.weapon.skinName = skinNames[i] or "Obsidian"; engineApply()
            end),
        })
        secWep:Dropdown({
            Name = "Material", Flag = "wp_mat",
            List = singleSelectList(matNames, matIdx, function(i)
                Config.weapon.material = matNames[i] or "Default"; engineApply()
            end),
        })
        secWep:Toggle({
            Name = "Tint enabled", Flag = "wp_tinton", Value = Config.weapon.tintOn,
            Callback = function(v) Config.weapon.tintOn = v; engineApply() end,
        })
        secWep:Dropdown({
            Name = "Tint color", Flag = "wp_tint",
            List = singleSelectList(tintNames, tintIdx, function(i)
                Config.weapon.tint = tintNames[i] or "White"; engineApply()
            end),
        })
        secWep:Toggle({
            Name = "Rainbow tint", Flag = "wp_rainbow", Value = Config.weapon.rainbow,
            Callback = function(v) Config.weapon.rainbow = v; engineApply() end,
        })
        secWep:Slider({
            Name = "Rainbow speed", Flag = "wp_rainbowspeed", Min = 0.1, Max = 10, Precise = 1, Unit = "x",
            Value = Config.weapon.rainbowSpeed,
            Callback = function(v) Config.weapon.rainbowSpeed = v; engineApply() end,
        })

        local secObj = tabCos:Section({ Name = "SCP object skins", Side = "Right" })
        local function cosDropdown(sec, name, flag, list, key)
            local names = {}
            for i, v in ipairs(list or {}) do names[i] = tostring(v) end
            local idx = 1
            for i, n in ipairs(names) do if n == Config.cosmetics[key] then idx = i end end
            sec:Dropdown({
                Name = name, Flag = flag,
                List = singleSelectList(names, idx, function(i)
                    Config.cosmetics[key] = names[i] or "Default"; engineApply()
                end),
            })
        end
        cosDropdown(secObj, "SCP-173 cage skin", "cos_cage", ENGINE.cageList, "cageSkin")
        cosDropdown(secObj, "SCP crate skin", "cos_crate", ENGINE.crateList, "crateSkin")
        cosDropdown(secObj, "SCP bag skin", "cos_bag", ENGINE.bagList, "bagSkin")

        local secBack = tabCos:Section({ Name = "Back accessory", Side = "Right" })
        cosDropdown(secBack, "Back item", "cos_back", ENGINE.backList, "backItem")
        secBack:Toggle({
            Name = "Hide hair with back item", Flag = "cos_backhair", Value = Config.cosmetics.backHideHair,
            Callback = function(v) Config.cosmetics.backHideHair = v; engineApply() end,
        })
        secBack:Toggle({
            Name = "Hide clothes with back item", Flag = "cos_backclothes", Value = Config.cosmetics.backHideClothes,
            Callback = function(v) Config.cosmetics.backHideClothes = v; engineApply() end,
        })
        secBack:Button({
            Name = "Rotate back item",
            Callback = function() pcall(ENGINE.C.rotateBack) end,
        })
        secBack:Button({
            Name = "Clear back item",
            Callback = function()
                pcall(ENGINE.C.clearBack)
                Config.cosmetics.backItem = "None"
                Config.cosmetics.backHideHair = false
                Config.cosmetics.backHideClothes = false
                engineApply()
            end,
        })

        local secCustom = tabCos:Section({ Name = "Custom back accessory", Side = "Right" })
        secCustom:Textbox({
            Name = "Asset ID or catalog link", Flag = "cos_customback", Value = Config.cosmetics.customBackId,
            Placeholder = "123456789 or roblox.com/catalog/...",
            Callback = function(text)
                local id = parseAssetId(text)
                if not id then return end
                Config.cosmetics.customBackId = id
                Config.cosmetics.customBackUrl = tostring(text)
                pcall(ENGINE.C.wearCustom, id, false)
            end,
        })
        secCustom:Button({
            Name = "Wear custom back",
            Callback = function()
                local id = parseAssetId(Config.cosmetics.customBackId)
                if id then pcall(ENGINE.C.wearCustom, id, false) end
            end,
        })
        secCustom:Button({
            Name = "Remove custom back",
            Callback = function()
                Config.cosmetics.customBackId = ""
                Config.cosmetics.customBackUrl = ""
                Config.cosmetics.backItem = "None"
                pcall(ENGINE.C.clearBack)
                engineApply()
            end,
        })

        local secAura = tabCos:Section({ Name = "Particle Aura", Side = "Left" })
        local AURA_LIST = { "starlight", "heavenly", "ribbon", "sakura", "angel", "wind", "flow", "star", "spark", "smoke", "orbit", "starfall", "snowfall", "firestorm", "halo", "shockwave", "flash", "sparkle", "fumes", "ember", "pulse" }
        local AURA_COLORS = { "White", "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink", "Gold", "Violet" }
        secAura:Toggle({
            Name = "Particle aura", Flag = "cos_aura", Value = Config.cosmetics.auraEnabled,
            Callback = function(v) Config.cosmetics.auraEnabled = v; engineApply() end,
        })
        cosDropdown(secAura, "Aura particle", "cos_auraparticle", AURA_LIST, "auraParticle")
        cosDropdown(secAura, "Aura color", "cos_auracolor", AURA_COLORS, "auraColor")
        secAura:Textbox({
            Name = "Aura texture ID or link", Flag = "cos_auratex", Value = Config.cosmetics.auraTextureId,
            Placeholder = "987654321 or roblox.com/library/...",
            Callback = function(text)
                local id = parseAssetId(text)
                if not id then return end
                Config.cosmetics.auraTextureId = id
                Config.cosmetics.auraTextureUrl = tostring(text)
                engineApply()
            end,
        })
        secAura:Button({
            Name = "Clear aura texture",
            Callback = function()
                Config.cosmetics.auraTextureId = ""
                Config.cosmetics.auraTextureUrl = ""
                engineApply()
            end,
        })

        local secKill = tabCos:Section({ Name = "Kill / C4 FX", Side = "Left" })
        secKill:Toggle({
            Name = "Kill FX master", Flag = "cos_killmaster", Value = Config.cosmetics.killFxMaster,
            Callback = function(v) Config.cosmetics.killFxMaster = v; engineApply() end,
        })
        cosDropdown(secKill, "Kill effect", "cos_killeffect", ENGINE.killFxList, "killEffect")
        secKill:Toggle({
            Name = "Kill FX on self", Flag = "cos_killself", Value = Config.cosmetics.killFxSelf,
            Callback = function(v) Config.cosmetics.killFxSelf = v; engineApply() end,
        })
        secKill:Toggle({
            Name = "Kill FX on others", Flag = "cos_killothers", Value = Config.cosmetics.killFxOthers,
            Callback = function(v) Config.cosmetics.killFxOthers = v; engineApply() end,
        })
        cosDropdown(secKill, "C4 effect", "cos_c4", ENGINE.c4FxList, "c4Effect")
        secKill:Toggle({
            Name = "C4 on death", Flag = "cos_c4death", Value = Config.cosmetics.c4OnDeath,
            Callback = function(v) Config.cosmetics.c4OnDeath = v; engineApply() end,
        })
        secKill:Button({
            Name = "Test kill FX",
            Callback = function() pcall(ENGINE.C.testKill) end,
        })
        secKill:Button({
            Name = "Test C4 FX",
            Callback = function() pcall(ENGINE.C.testC4) end,
        })
    end

    --================ HUD tab (SCP.txt HUD engine) ================
    do
        local tabHud = __TAB["HUD"]
        local secHud = tabHud:Section({ Name = "BysterHub HUD overlay", Side = "Left" })
        local function hudToggle(name, flag, key)
            secHud:Toggle({
                Name = name, Flag = flag, Value = Config.hud[key],
                Callback = function(v) Config.hud[key] = v; engineApply() end,
            })
        end
        hudToggle("HUD enabled (master)", "hud_enabled", "enabled")
        hudToggle("ArrayList", "hud_arraylist", "arrayList")
        hudToggle("Keybinds", "hud_keybinds", "keybinds")
        hudToggle("Kill feed", "hud_killfeed", "killFeed")
        hudToggle("Target HUD", "hud_targethud", "targetHUD")
        hudToggle("Keystrokes", "hud_keystrokes", "keystrokes")
        hudToggle("Gradient animation", "hud_animate", "animate")
        local themeNames = {}
        for i, v in ipairs(ENGINE.hudThemeList or {}) do themeNames[i] = tostring(v) end
        local themeIdx = 1
        for i, n in ipairs(themeNames) do if n == Config.hud.theme then themeIdx = i end end
        secHud:Dropdown({
            Name = "HUD theme", Flag = "hud_theme",
            List = singleSelectList(themeNames, themeIdx, function(i)
                Config.hud.theme = themeNames[i] or "BysterHub"; engineApply()
            end),
        })

        local secHud2 = tabHud:Section({ Name = "Widgets", Side = "Right" })
        secHud2:Button({
            Name = "Reset widget positions",
            Callback = function() pcall(ENGINE.HUD.resetPositions) end,
        })
        secHud2:Label({
            Text = "F7 — SCP HUD settings window (widget toggles, theme, drag mode).\nDrag any HUD widget from that window.\n\nThe top-centre BysterHub watermark is the Ixa dynamic island — toggle, opacity, glow and speed live in the Settings tab.",
        })
    end

    --================ Config tab ================
    local tabCfg = __TAB["Config"]
    local okCfg, errCfg = pcall(function()
        tabCfg:AddConfigSection("BysterFX", "Left")
    end)
    if not okCfg then log("config section: " .. tostring(errCfg)) end
    local secAbout = tabCfg:Section({ Name = "BysterFX", Side = "Right" })
    secAbout:Label({ Text = "v" .. VERSION .. "\nBracket V3.2 menu" })
    secAbout:Button({
        Name = "Unload script",
        Callback = function()
            if type(GENV.BysterFX) == "table" and type(GENV.BysterFX.stop) == "function" then
                pcall(GENV.BysterFX.stop)
            end
        end,
    })
    local secKeys = tabCfg:Section({ Name = "Controls", Side = "Right" })
    secKeys:Label({ Text = "RightShift — open / close menu" })

    connections[#connections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
        if input.KeyCode == Enum.KeyCode.RightShift then
            local open = menuWindow and menuWindow.Enabled
            -- When open, RightShift must close the menu even if a TextBox holds focus
            if processed and not open then return end
            setMenuVisible(not open)
            return
        end
        if processed then return end
    end)

    if infoFeatureSub then
        pcall(function()
            local tabTotal = #(Bracket.ScreenAsset.Window.TabContainer:GetChildren())
            infoFeatureSub.Text = string.format("%d controls across %d tabs", #(W.Elements or {}), tabTotal)
        end)
    end

    return Bracket
end

--==============================================================
-- stop / cleanup
--==============================================================
local stop

local function doStop()
    if stopped then return end
    stopped = true
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    connections = {}
    for _, c in ipairs(toolConnections) do pcall(function() c:Disconnect() end) end
    toolConnections = {}
    removeHook()
    if type(ENGINE) == "table" and type(ENGINE.stop) == "function" then pcall(ENGINE.stop) end
    watermark.destroy()
    menuInfoTick = nil
    cameraFx.destroy()
    destroyChams()
    destroyHat()
    destroyAura()
    destroyPlayerSmoke()
    destroyWorld()
    circleFx.destroy()
    for i = 1, TRACER_POOL do
        local pair = tracerLines[i]
        if pair then
            lineDestroy(pair.bloom)
            lineDestroy(pair.glow)
            lineDestroy(pair.core)
        end
        tracerLines[i] = nil
    end
    for i = 1, #soundPool do
        local set = soundPool[i]
        if type(set) == "table" then
            for j = 1, #set do
                local s = set[j]
                if s then pcall(function() s:Destroy() end) end
            end
        end
    end
    soundPool = {}
    pendingShots = {}
    releaseMenuFocus()
    if menuWindow then pcall(function() menuWindow:Toggle(false) end) end
    if menuBracket and menuBracket.ScreenAsset then
        pcall(function() menuBracket.ScreenAsset:Destroy() end)
    end
    menuBracket, menuWindow = nil, nil
    if overlay then pcall(function() overlay:Destroy() end) overlay = nil end
    if GENV.BysterFX then GENV.BysterFX = nil end
end
stop = doStop

--==============================================================
-- boot
--==============================================================
if not ensureOverlay() then
    log("no GUI parent — feature overlays cannot render")
    showNotice("BysterFX: no GUI parent", "gethui / CoreGui / PlayerGui all unavailable")
end

if LP then
    if LP.Character then bindToolConnections() end
    connections[#connections + 1] = LP.CharacterAdded:Connect(function()
        task.defer(bindToolConnections)
    end)
end

-- Build the jump-shape line pool once at boot so the first landing doesn't
-- hitch while 288 capsule frames are being created mid-gameplay.
task.defer(function()
    pcall(circleFx.prewarmJump)
end)

connections[#connections + 1] = Workspace.DescendantAdded:Connect(function(obj)
    if obj:IsA("Humanoid") then addHumanoid(obj) end
end)
pcall(scanTargets)

local hookOk = pcall(installHook)
log("v" .. VERSION .. " renderer=Sprite+Smoke overlay=" .. tostring(overlay ~= nil)
    .. " hook=" .. tostring(hookOk and hookInstalled))

local okMenu, menuOrErr = pcall(buildMenu)
if not okMenu or not menuOrErr then
    log("menu error: " .. tostring(menuOrErr))
    showNotice("BysterFX menu failed", tostring(menuOrErr))
end
pcall(engineApply)

local lastCircleAt = -1
connections[#connections + 1] = RunService.RenderStepped:Connect(function()
    if stopped then return end
    local now = clock()
    circleFx.setCam(Workspace.CurrentCamera)
    local okJump, errJump = pcall(circleFx.renderJump, now)
    if not okJump then
        diag.err = tostring(errJump):sub(1, 60)
        circleFx.hideJump()
    end
    pcall(processPendingShots, now)
    local hz = clamp(Config.circle.hz or 30, 5, 120)
    if now - lastCircleAt >= 1 / hz then
        lastCircleAt = now
        local ok1, err1 = pcall(circleFx.render, now)
        if not ok1 then
            diag.err = tostring(err1):sub(1, 60)
            circleFx.hide()
        end
    end
    pcall(renderTracers, now)
    pcall(renderChams)
    pcall(renderHat, now)
    pcall(renderAura, now)
    pcall(renderPlayerSmoke, now)
    pcall(renderWorld, now)
    pcall(cameraFx.render, now)
    pcall(watermark.update, now)
    if menuInfoTick then pcall(menuInfoTick, now) end
end)

connections[#connections + 1] = RunService.Heartbeat:Connect(function()
    if stopped then return end
    pcall(checkHits)
end)

GENV.BysterFX = {
    version = VERSION,
    stop = stop,
    config = Config,
    diag = diag,
    engine = ENGINE.api,
}
