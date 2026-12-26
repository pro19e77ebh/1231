--WHAT THE FUCK BRO
local VERSION = "2.6.7"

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
-- Violence engine (ported from VIOLENCE.txt, isolated factory)
--==============================================================
local Violence = (function()
local VERSION = "2.0.0"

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

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local LP = Players.LocalPlayer

--==============================================================
-- log
--==============================================================
local LOG_FILE = "byster_vd.log"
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
    local line = string.format("[%.3f] [%s] %s", os.clock(), tag, tostring(message))
    lines[#lines + 1] = line
    if #lines > 600 then table.remove(lines, 1) end
    pcall(print, "[Byster] " .. line)
    if forceFlush then flush(true) else flush(false) end
    return line
end

local stopped = false
local AuraV2
local AssetAura
local Back = nil
local ENGINE = nil
local applyState = nil
local _applyLast = {}

local UI_DEFAULTS = {
    -- Byster menu / visual state
    menuNX = -1, menuNY = -1,
    palette = 1, motion = true, sparks = true, zoom = 85,
    opacity = 0.9, bgBrightness = 1.35, bgSaturation = 1, radius = 24, glow = 0.6,
    bgEffect = "Gradient", screenFx = "None", screenFxIntensity = 1, screenFxSpeed = 1,
    screenFxWind = 0.35, screenFxSize = 1, density = "Normal",
    customAccent = false, accentHex = "FF9CBD",
    autoLoad = false, autoLoadName = "", activeConfig = "",
    -- Aura / Back cosmetics
    auraEnabled = false, auraParticle = "angel", auraColor = "White", auraTextureId = "", auraTextureUrl = "",
    backItem = "None", backHideHair = false, backHideClothes = false, customBackId = "", customBackUrl = "",
    -- Violent District: ESP
    espSurvivors = false, espKillers = false, espGen = false, espPallet = false,
    espTracers = false, espGenProgress = false,
    espSurvivorColor = "Green", espKillerColor = "Red", espGenColor = "Cyan",
    espPalletColor = "Purple", espProgressColor = "White",
    -- Violent District: movement
    fly = false, flySpeed = 60,
    noclip = false,
    godMode = false,
    teleportForward = false, teleportDistance = 50,
    spinbot = false, spinbotSpeed = 10,
    headStalker = false, headStalkerHeight = 3,
    backStalker = false, backStalkerDistance = 5, backStalkerHeight = 2,
    speedGlitch = false, speedGlitchValue = 60,
    superJump = false, superJumpPower = 100,
    moonwalk = false,
    walkSpeed = 16, vaultSpeed = 1,
    shiftLock = false,
    cameraStiffness = false, stiffnessValue = 0.3,
    -- Violent District: combat
    aimbot = false, aimbotSmoothness = 10, aimbotFov = 50,
    aimbotTeamCheck = true, aimbotVisibleCheck = true,
    chams = false, chamsColor = "Magenta", chamsTransparency = 0.3,
    customCrosshair = false, crosshairType = "Dot", crosshairSize = 8,
    crosshairColor = "Red", crosshairGap = 3, crosshairThickness = 1,
    crosshairOutline = true, crosshairOutlineColor = "Black",
    killAura = false,
    -- Violent District: killer
    spearCrosshair = false, noSlowdownK = false, thirdPerson = false, antiBlind = false,
    noPalletStun = false, beatGame = false, fakeSaw = false, abysswalker = false,
    autoAttack = false, autoAttackRange = 12, autoHook = false, killAll = false, removePallet = false,
    -- Violent District: survivor
    noSlowdownS = false, noFall = false, noHitbox = false,
    autoParry = false, autoParryV2 = false, autoParryRange = 20,
    fakeParry = false, twistSilentAim = false, parryCircle = false,
    autoSkillCheck = false, instantSkillCheck = false, skillCheckMode = "Perfect",
    perfectHitRate = 100, skillSpeed = 1,
    emoteWheel = false, killerInfo = false, autoEscape = false, autoEscapeKey = "None",
    downedFire = false, downedFireKey = "None", palletMagnet = false,
    -- Violent District: visuals
    crosshair = false, aspect43 = false, chinaHat = false,
    chamsSelf = false, chamsOthers = false,
    worldTint = false, tintR = 255, tintG = 200, tintB = 200, tintBrightness = 1,
    fullbright = false, noShadow = false, removeFog = false,
    killerLight = false, killerLightColor = "Red",
    fovEnabled = false, fovValue = 90,
    skinTrail = false, skinTrailColor = "Red", skinTrailLifetime = 0.5,
    killerCone = false,
    -- Violent District: fun / teleport / HUD / streamer
    antiFling = false, fling = false, flingStrength = 10000, autoFling = false,
    bypassGate = false, antiAfk = false, sahura = false,
    tpLobby = false, tpOffset = 3, exitPoint = "Lobby (original)",
    hud = false,
    watermarkEnabled = false, watermarkSize = 15, watermarkPosition = "Top Right", watermarkColor = "White",
    streamer = false, streamerName = "VdUser", streamerLevel = "999",
}
UI_DEFAULTS.silent = false
UI_DEFAULTS.fovPx = 200
UI_DEFAULTS.showFov = false
UI_DEFAULTS.maxDistance = 900
UI_DEFAULTS.targetPart = "Auto"
UI_DEFAULTS.hitChance = 100
UI_DEFAULTS.headChance = 100
UI_DEFAULTS.torsoChance = 100
UI_DEFAULTS.rootChance = 100
UI_DEFAULTS.wallCheck = true
UI_DEFAULTS.teamCheck = true
UI_DEFAULTS.includeNPCs = false
UI_DEFAULTS.targetSCPs = false
UI_DEFAULTS.raySpoof = true
UI_DEFAULTS.indicator = true
UI_DEFAULTS.autoReload = false
UI_DEFAULTS.flingV2 = false
UI_DEFAULTS.flingPower = 250
UI_DEFAULTS.flingRadius = 8
UI_DEFAULTS.speedHack = false
UI_DEFAULTS.speedMult = 15
UI_DEFAULTS.antiSlowdown = false
UI_DEFAULTS.aimKey = "Right Mouse"
UI_DEFAULTS.aimSmooth = 5
UI_DEFAULTS.triggerbot = false
UI_DEFAULTS.triggerDelay = 60
UI_DEFAULTS.triggerRadius = 10
UI_DEFAULTS.noRecoil = false
UI_DEFAULTS.unlockSkins = false
UI_DEFAULTS.unlockWeapons = false
UI_DEFAULTS.autoBuy = false
UI_DEFAULTS.autoBuyItem = "M9"
UI_DEFAULTS.autoHatch = false
UI_DEFAULTS.interactHack = false
UI_DEFAULTS.interactPrompt = false
UI_DEFAULTS.speedOn = false
UI_DEFAULTS.speed = 44
UI_DEFAULTS.spoof = false
UI_DEFAULTS.esp = false
UI_DEFAULTS.boxes = false
UI_DEFAULTS.tracers = false
UI_DEFAULTS.team = false
UI_DEFAULTS.flower = false
UI_DEFAULTS.espTeamCheck = false
UI_DEFAULTS.chamsWalls = false
UI_DEFAULTS.espMaxDistance = 900
UI_DEFAULTS.espSpin = 45
UI_DEFAULTS.noFog = false
UI_DEFAULTS.camFov = 70
UI_DEFAULTS.scpEsp = false
UI_DEFAULTS.scpEspNames = false
UI_DEFAULTS.weaponSkin = false
UI_DEFAULTS.weaponSkinName = "Obsidian"
UI_DEFAULTS.weaponMaterial = "Default"
UI_DEFAULTS.weaponTintOn = false
UI_DEFAULTS.weaponTint = "Red"
UI_DEFAULTS.weaponRainbow = false
UI_DEFAULTS.weaponRainbowSpeed = 1
UI_DEFAULTS.antiNameTag = false
UI_DEFAULTS.fallReducer = false
UI_DEFAULTS.hudEnabled = true
UI_DEFAULTS.hudWatermark = true
UI_DEFAULTS.hudArrayList = true
UI_DEFAULTS.hudKeybinds = true
UI_DEFAULTS.hudKillFeed = true
UI_DEFAULTS.hudTargetHUD = true
UI_DEFAULTS.hudKeystrokes = true
UI_DEFAULTS.hudAnimate = true
UI_DEFAULTS.hudTheme = "BysterHub"
UI_DEFAULTS.cageSkin = "Cage 1"
UI_DEFAULTS.crateSkin = "Crate 1"
UI_DEFAULTS.bagSkin = "Bag 1"
UI_DEFAULTS.killFxMaster = false
UI_DEFAULTS.killEffect = "Sparks"
UI_DEFAULTS.killFxSelf = false
UI_DEFAULTS.killFxOthers = false
UI_DEFAULTS.c4Effect = "Blast"
UI_DEFAULTS.c4OnDeath = false
local state = {}
for k, v in pairs(UI_DEFAULTS) do state[k] = v end
local DEFAULTS = UI_DEFAULTS

;ENGINE = (function()
local function notify(msg, dur)
    pcall(add, "VD", tostring(msg))
end
_G["VD_Notify"] = notify
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Camera = Workspace.CurrentCamera
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")
local CoreGui = game:GetService("CoreGui")
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local DEFAULT_WALK_SPEED = 16
local DEFAULT_VAULT_SPEED = 1
local KILL_AURA_SPEED = 100

local PARRY_DEFAULT_RANGE = 14
local PARRY_DEFAULT_COOLDOWN = 1.2

local Utilities = {}

function Utilities.IsPlayerKiller(player)
    if not player or not player.Character then return false end
    local character = player.Character
    local name = player.Name:lower()
    if name:find("killer") or name:find("hunter") or name:find("murderer") or name:find("slasher") then
        return true
    end
    if player.Team then
        local teamName = player.Team.Name:lower()
        if teamName:find("killer") or teamName == "killers" or teamName == "killer" then
            return true
        end
    end
    local weapons = {"Knife", "Axe", "Sword", "Parrying Dagger", "Machete", "Bat", "Weapon"}
    for _, weapon in ipairs(weapons) do
        if character:FindFirstChild(weapon) or character:FindFirstChild(weapon:lower()) then
            return true
        end
    end
    local blackParts, totalParts = 0, 0
    for _, part in pairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            totalParts = totalParts + 1
            local color = part.Color
            if color.R < 0.3 and color.G < 0.3 and color.B < 0.3 then
                blackParts = blackParts + 1
            end
        end
    end
    return totalParts > 0 and (blackParts / totalParts) > 0.5
end

function Utilities.IsKillerByTeam(player)
    if not player or not player.Team then return false end
    local teamName = tostring(player.Team.Name):lower()
    return (teamName:find("killer") ~= nil) or teamName == "killers" or teamName == "killer" or teamName == "maniac"
end

function Utilities.IsSurvivorPlayer(player)
    if not player or not player.Team then return false end
    local teamName = tostring(player.Team.Name):lower()
    return (teamName:find("survivor") ~= nil)
end

function Utilities.IsSurvivorTeam()
    local team = LocalPlayer.Team
    if not team then return false end
    local name = tostring(team.Name):lower()
    return (name:find("survivor") ~= nil)
end

function Utilities.IsKillerTeam()
    local team = LocalPlayer.Team
    if not team then return false end
    local name = tostring(team.Name):lower()
    return (name:find("killer") ~= nil) or name == "maniac"
end

function Utilities.IsPalletModel(obj)
    if not obj or not obj:IsA("Model") then return false end
    local name = obj.Name:lower()
    return name == "newpallet" or name == "palletwrong"
end

function Utilities.IsGeneratorModel(obj)
    if not obj or not obj:IsA("Model") then return false end
    return obj.Name:lower():find("generator") ~= nil
end

function Utilities.FindGeneratorsFolder(map)
    local roots = {}
    if map then table.insert(roots, map) end
    table.insert(roots, Workspace)
    for _, root in ipairs(roots) do
        local direct = root:FindFirstChild("newGenerators")
            or root:FindFirstChild("Generators")
            or root:FindFirstChild("Gens")
        if direct then return direct end
    end
    for _, root in ipairs(roots) do
        local recursive = root:FindFirstChild("newGenerators", true)
            or root:FindFirstChild("Generators", true)
            or root:FindFirstChild("Gens", true)
        if recursive then return recursive end
    end
    return nil
end

function Utilities.FindPalletsFolder(map)
    local roots = {}
    if map then table.insert(roots, map) end
    table.insert(roots, Workspace)
    for _, root in ipairs(roots) do
        local direct = root:FindFirstChild("Pallets")
        if direct then return direct end
    end
    for _, root in ipairs(roots) do
        local recursive = root:FindFirstChild("Pallets", true)
        if recursive then return recursive end
    end
    return nil
end

function Utilities.DisconnectConnections(list)
    if type(list) ~= "table" then return end
    for _, conn in ipairs(list) do
        if conn then pcall(function() conn:Disconnect() end) end
    end
end

function Utilities.FindByPath(root, path)
    if not root or type(path) ~= "string" then return nil end
    local current = root
    for segment in string.gmatch(path, "[^/%.]+") do
        if not current then return nil end
        current = current:FindFirstChild(segment)
    end
    return current
end

local NamecallHookState = {
    Hooks = {},
    Original = nil,
    Installed = false
}

local function InstallNamecallHook()
    if NamecallHookState.Installed then return true end
    if type(getrawmetatable) ~= "function" or type(newcclosure) ~= "function" then return false end
    local ok, mt = pcall(getrawmetatable, game)
    if not ok or type(mt) ~= "table" then return false end
    local original = mt.__namecall
    if type(original) ~= "function" then return false end
    NamecallHookState.Original = original
    local wasReadonly = false
    if type(isreadonly) == "function" then
        pcall(function() wasReadonly = isreadonly(mt) end)
    end
    if type(setreadonly) == "function" then pcall(setreadonly, mt, false) end
    mt.__namecall = newcclosure(function(remoteSelf, ...)
        local method = getnamecallmethod()
        if method == "FireServer" or method == "InvokeServer" then
            for _, entry in ipairs(NamecallHookState.Hooks) do
                if entry.Active then
                    local okCall, handled, result = pcall(entry.Handler, remoteSelf, method, ...)
                    if okCall and handled then
                        return result
                    end
                end
            end
        end
        return NamecallHookState.Original(remoteSelf, ...)
    end)
    if type(setreadonly) == "function" and wasReadonly then pcall(setreadonly, mt, true) end
    NamecallHookState.Installed = true
    return true
end

function Utilities.AddNamecallHook(id, handler)
    if type(id) ~= "table" then return false end
    local found = false
    for _, entry in ipairs(NamecallHookState.Hooks) do
        if entry.Id == id then
            entry.Handler = handler
            entry.Active = true
            found = true
            break
        end
    end
    if not found then
        table.insert(NamecallHookState.Hooks, {Id = id, Handler = handler, Active = true})
    end
    return InstallNamecallHook()
end

function Utilities.RemoveNamecallHook(id)
    for i = #NamecallHookState.Hooks, 1, -1 do
        if NamecallHookState.Hooks[i].Id == id then
            table.remove(NamecallHookState.Hooks, i)
        end
    end
    if #NamecallHookState.Hooks == 0 and NamecallHookState.Installed then
        local ok, mt = pcall(getrawmetatable, game)
        if ok and type(mt) == "table" and NamecallHookState.Original then
            local wasReadonly = false
            if type(isreadonly) == "function" then
                pcall(function() wasReadonly = isreadonly(mt) end)
            end
            if type(setreadonly) == "function" then pcall(setreadonly, mt, false) end
            mt.__namecall = NamecallHookState.Original
            if type(setreadonly) == "function" and wasReadonly then pcall(setreadonly, mt, true) end
        end
        NamecallHookState.Installed = false
        NamecallHookState.Original = nil
    end
end

function Utilities.CallOriginalNamecall(remoteSelf, ...)
    if NamecallHookState.Original then
        return NamecallHookState.Original(remoteSelf, ...)
    end
    return nil
end

function Utilities.SetupTeamListener(callback)
    local connections = {}
    table.insert(connections, LocalPlayer:GetPropertyChangedSignal("Team"):Connect(callback))
    table.insert(connections, LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.5)
        callback()
    end))
    task.spawn(callback)
    return connections
end

function Utilities.SetupCharacterListener(callback)
    local conn = LocalPlayer.CharacterAdded:Connect(callback)
    if LocalPlayer.Character then callback(LocalPlayer.Character) end
    return conn
end

function Utilities.GetCharacterRoot(char)
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
end

function Utilities.GetHumanoid(char)
    if not char then return nil end
    return char:FindFirstChildOfClass("Humanoid")
end

function Utilities.PressSpace()
    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
    task.wait(0.02)
    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
end

function Utilities.EnableNoClipTemp(duration)
    local char = LocalPlayer.Character
    if not char then return end
    local restore = {}
    for _, part in pairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            restore[part] = part.CanCollide
            part.CanCollide = false
        end
    end
    task.delay(duration, function()
        for part, canCollide in pairs(restore) do
            if part and part.Parent then
                part.CanCollide = canCollide
            end
        end
    end)
end

function Utilities.TeleportToPosition(position, smooth)
    local char = LocalPlayer.Character
    if not char then return end
    local root = Utilities.GetCharacterRoot(char)
    if not root then return end
    if smooth then
        TweenService:Create(root, TweenInfo.new(0.3, Enum.EasingStyle.Linear), {CFrame = CFrame.new(position)}):Play()
    else
        root.CFrame = CFrame.new(position)
    end
end

function Utilities.FireRemote(remote, ...)
    if not remote then return false end
    local args = {...}
    local success, err = pcall(function()
        remote:FireServer(unpack(args))
    end)
    if not success then
        warn("Remote call failed:", err)
    end
    return success
end

local Config = {
    ESP = {
        SurvivorColor = Color3.fromRGB(0, 255, 0),
        KillerColor = Color3.fromRGB(255, 0, 0),
        GenColor = Color3.fromRGB(0, 255, 255),
        PalletColor = Color3.fromRGB(127, 0, 255),
        GenProgressColor = Color3.fromRGB(255, 255, 255),
        SurvivorsActive = false,
        KillerActive = false,
        GenActive = false,
        PalletsActive = false,
        TracersActive = false,
        GenProgressActive = false
    },
    Movement = {
        Fly = {Enabled = false, Speed = 60},
        NoClip = {Enabled = false},
        GodMode = {Enabled = false},
        Teleport = {Enabled = false, Distance = 50},
        Spinbot = {Enabled = false, Speed = 10},
        HeadStalker = {Enabled = false, HeightOffset = 3},
        BackStalker = {Enabled = false, Distance = 5, HeightOffset = 2}
    },
    Combat = {
        Aimbot = {Enabled = false, Smoothness = 10, FOV = 50, TeamCheck = true, VisibleCheck = true},
        Chams = {Enabled = false, Color = Color3.fromRGB(255,0,255), Transparency = 0.3, FillMode = "AlwaysOnTop"},
        CustomCrosshairs = {
            Enabled = false,
            Type = "Dot",
            Size = 8,
            Color = Color3.fromRGB(255,0,0),
            Gap = 3,
            Thickness = 1,
            Outline = true,
            OutlineColor = Color3.fromRGB(0,0,0)
        }
    },
    Visual = {
        Crosshair = {Enabled = false},
        Aspect43 = {Enabled = false},
        ChinaHat = {Enabled = false},
        ChamsSelf = {Enabled = false},
        ChamsOthers = {Enabled = false},
        WorldTint = {Enabled = false, Red = 255, Green = 200, Blue = 200, Brightness = 1},
        Fullbright = {Enabled = false},
        NoShadow = {Enabled = false},
        RemoveFog = false,
        KillerLight = {
            Enabled = false,
            Color = Color3.fromRGB(255, 30, 30)
        },
        FOV = { Enabled = false, Value = 90 },
        SkinTrail = {
            Enabled = false,
            Color = Color3.fromRGB(255, 0, 0),
            Lifetime = 0.5
        },
        KillerCone = {
            Enabled = false,
            Range = 12,
            Angle = 70,
            DashCount = 40,
            Color = Color3.fromRGB(180, 220, 255),
            Transparency = 0.15,
            HeightOffset = -0.7,
            DashLength = 0.5,
            DashWidth = 0.2
        }
    },
    Teleport = {
        TpLobby = {Enabled = false, Coords = Vector3.new(1980, 737, 3811)},
        ExitPoints = {
            ["Lobby (original)"] = Vector3.new(1980, 737, 3811),
            ["Castle (exit)"] = Vector3.new(-943, 153, -7564),
            ["Outlast (exit)"] = Vector3.new(-1833, 172, -3319),
            ["Club"] = Vector3.new(1997, 144, -720),
            ["Roof"] = Vector3.new(3022, 454, -5410),
            ["Sea"] = Vector3.new(-1360, 59, -1340),
            ["Village"] = Vector3.new(761, -20, -78)
        },
        TPOffset = 3
    },
    Fun = {
        KillAura = {Enabled = false},
        AntiFling = {Enabled = false},
        Fling = {Enabled = false, Strength = 10000},
        AutoFling = {Enabled = false},
        BypassGate = {Enabled = false},
        AntiAFK = {Enabled = false},
        Sahura = {Enabled = false}
    },
    Survivor = {
        NoSlowdown = {Enabled = false},
        NoFall = {Enabled = false},
        NoHitbox = {Enabled = false},
        AutoParry = {
            Enabled = false
        },
        AutoParryV2 = {Enabled = false, Range = 20},
        FakeParry = {Enabled = false},
        TwistSilentAim = {Enabled = false},
        ParryCircle = {Enabled = false},
        SkillCheck = {
            AutoSkillCheck     = false,
            InstantSkillCheck  = false,
            SkillCheckMode     = "Perfect",
            PerfectHitRate     = 100,
            SkillCheckSpeedVal = 1,
            NoSkillChecks      = false,
            DBDSounds          = { Enabled = false },
        },
        SpeedGlitch = {Enabled = false, Value = 60},
        SuperJump = {Enabled = false, Power = 100},
        WalkSpeed = DEFAULT_WALK_SPEED,
        VaultSpeed = DEFAULT_VAULT_SPEED,
        EmoteWheel = {Enabled = false},
        KillerInfo = false,
        AutoEscape = {
            Enabled = false,
            Keybind = nil
        },
        DownedFire = {
            Enabled = false,
            Keybind = ""
        },
        PalletMagnet = {
            Enabled = false,
            Keybind = "X"
        }
    },
    Killer = {
        SpearCrosshair = {Enabled = false},
        NoSlowdown = {Enabled = false},
        ThirdPerson = {Enabled = false, Offset = Vector3.new(2,1,8)},
        AntiBlind = {Enabled = false},
        NoPalletStun = {Enabled = false},
        BeatGame = {Enabled = false},
        UseFakeSaw = {Enabled = false},
        AbysswalkerCorrupt = {Enabled = false},
        AutoAttack = {Enabled = false, Range = 12},
        AutoHook = {Enabled = false},
        KillAll = {Enabled = false},
        RemovePallet = {Enabled = false}
    },
    ShiftLock = {Enabled = false},
    HUD = {
        Enabled = false
    },
    Watermark = {
        Enabled = false,
        Position = "Top Right",
        Size = 15,
        Color = Color3.fromRGB(255, 255, 255),
        Font = 2
    },
    Camera = {
        Stiffness = false,
        StiffnessValue = 0.3
    }
}

local MovementManager = {}
MovementManager.__index = MovementManager

function MovementManager.new()
    local self = setmetatable({}, MovementManager)
    self.Fly = {Enabled = false, Speed = Config.Movement.Fly.Speed, Connection = nil, Controls = {}}
    self.NoClip = {Enabled = false, Connection = nil, OriginalCollide = {}}
    self.GodMode = {Enabled = false, Connection = nil, OriginalHealth = 100, OriginalMaxHealth = 100}
    self.Teleport = {Enabled = false, Distance = Config.Movement.Teleport.Distance}
    self.Spinbot = {Enabled = false, Speed = Config.Movement.Spinbot.Speed, Connection = nil}
    self.HeadStalker = {Enabled = false, HeightOffset = Config.Movement.HeadStalker.HeightOffset, Target = nil, Connection = nil}
    self.BackStalker = {Enabled = false, Distance = Config.Movement.BackStalker.Distance, HeightOffset = Config.Movement.BackStalker.HeightOffset, Target = nil, Connection = nil}
    self.SpeedGlitch = {Enabled = false, Value = Config.Survivor.SpeedGlitch.Value, Thread = nil}
    self.SuperJump = {Enabled = false, Power = Config.Survivor.SuperJump.Power, Thread = nil}
    self.Moonwalk = {Enabled = false, Connection = nil, CurrentYaw = 0}
    self.WalkSpeed = Config.Survivor.WalkSpeed
    self.VaultSpeed = Config.Survivor.VaultSpeed
    self.CharacterAddedConnection = LocalPlayer.CharacterAdded:Connect(function(char)
        task.wait(0.5)
        self:SetVaultSpeed(self.VaultSpeed)
    end)
    if LocalPlayer.Character then
        task.wait(0.2)
        self:SetVaultSpeed(self.VaultSpeed)
    end
    return self
end

function MovementManager:ToggleFly(state)
    self.Fly.Enabled = state
    if self.Fly.Connection then
        self.Fly.Connection:Disconnect()
        self.Fly.Connection = nil
    end
    for _, ctrl in pairs(self.Fly.Controls) do
        if ctrl then pcall(function() ctrl:Destroy() end) end
    end
    self.Fly.Controls = {}
    if state then
        local character = LocalPlayer.Character
        if not character then
            task.spawn(function()
                local newChar = LocalPlayer.CharacterAdded:Wait()
                task.wait(0.2)
                if self.Fly.Enabled and not self.Fly.Connection and LocalPlayer.Character == newChar then
                    self:ToggleFly(true)
                end
            end)
            return
        end
        local humanoid = Utilities.GetHumanoid(character)
        local root = Utilities.GetCharacterRoot(character)
        if not humanoid or not root then return end
        self.Fly.OriginalPlatformStand = humanoid.PlatformStand
        humanoid.PlatformStand = true
        local bodyVelocity = Instance.new("BodyVelocity")
        bodyVelocity.MaxForce = Vector3.new(40000, 40000, 40000)
        bodyVelocity.Velocity = Vector3.new(0, 0, 0)
        bodyVelocity.P = 10000
        bodyVelocity.Parent = root
        local bodyGyro = Instance.new("BodyGyro")
        bodyGyro.MaxTorque = Vector3.new(40000, 40000, 40000)
        bodyGyro.P = 10000
        bodyGyro.D = 1000
        bodyGyro.CFrame = root.CFrame
        bodyGyro.Parent = root
        self.Fly.Controls.BodyVelocity = bodyVelocity
        self.Fly.Controls.BodyGyro = bodyGyro
        self.Fly.Connection = RunService.Heartbeat:Connect(function()
            if not self.Fly.Enabled then return end
            local char = LocalPlayer.Character
            if not char then return end
            local charRoot = Utilities.GetCharacterRoot(char)
            local charHumanoid = Utilities.GetHumanoid(char)
            if not charRoot or not charHumanoid then return end
            local bv = self.Fly.Controls.BodyVelocity
            local bg = self.Fly.Controls.BodyGyro
            if not bv or not bg or not bv.Parent or not bg.Parent then return end
            local moveDirection = Vector3.new(0, 0, 0)
            local cam = Workspace.CurrentCamera
            if not cam then return end
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDirection = moveDirection + cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDirection = moveDirection - cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDirection = moveDirection - cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDirection = moveDirection + cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDirection = moveDirection + Vector3.new(0, 1, 0)
            elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then moveDirection = moveDirection + Vector3.new(0, -1, 0) end
            if moveDirection.Magnitude > 0 then moveDirection = moveDirection.Unit * self.Fly.Speed end
            bv.Velocity = moveDirection
            bg.CFrame = cam.CFrame
            charHumanoid:ChangeState(Enum.HumanoidStateType.Flying)
        end)
    else
        local char = LocalPlayer.Character
        if char then
            local humanoid = Utilities.GetHumanoid(char)
            if humanoid then
                humanoid.PlatformStand = self.Fly.OriginalPlatformStand or false
                humanoid:ChangeState(Enum.HumanoidStateType.Running)
            end
        end
        self.Fly.OriginalPlatformStand = nil
    end
end

function MovementManager:ToggleNoClip(state)
    self.NoClip.Enabled = state
    if self.NoClip.Connection then
        self.NoClip.Connection:Disconnect()
        self.NoClip.Connection = nil
    end
    if state then
        self.NoClip.OriginalCollide = {}
        local char = LocalPlayer.Character
        if char then
            for _, part in pairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    self.NoClip.OriginalCollide[part] = part.CanCollide
                    part.CanCollide = false
                end
            end
        end
        self.NoClip.Connection = RunService.Stepped:Connect(function()
            local char = LocalPlayer.Character
            if not char then return end
            for _, part in pairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if self.NoClip.OriginalCollide[part] == nil then
                        self.NoClip.OriginalCollide[part] = part.CanCollide
                        part.CanCollide = false
                    else
                        part.CanCollide = false
                    end
                end
            end
        end)
    else
        if self.NoClip.Connection then self.NoClip.Connection:Disconnect() end
        local char = LocalPlayer.Character
        if char then
            for part, original in pairs(self.NoClip.OriginalCollide) do
                if part and part.Parent then
                    part.CanCollide = original
                end
            end
        end
        self.NoClip.OriginalCollide = {}
    end
end

function MovementManager:ToggleGodMode(state)
    self.GodMode.Enabled = state
    if state then
        local char = LocalPlayer.Character
        if char then
            local humanoid = Utilities.GetHumanoid(char)
            if humanoid then
                self.GodMode.OriginalHealth = humanoid.Health
                self.GodMode.OriginalMaxHealth = humanoid.MaxHealth
                humanoid.MaxHealth = math.huge
                humanoid.Health = math.huge
                self.GodMode.Connection = humanoid.HealthChanged:Connect(function()
                    if humanoid.Health < math.huge then humanoid.Health = math.huge end
                end)
            end
        end
    else
        if self.GodMode.Connection then self.GodMode.Connection:Disconnect() end
        local char = LocalPlayer.Character
        if char then
            local humanoid = Utilities.GetHumanoid(char)
            if humanoid then
                humanoid.MaxHealth = self.GodMode.OriginalMaxHealth or 100
                humanoid.Health = math.min(self.GodMode.OriginalHealth or 100, humanoid.MaxHealth)
            end
        end
    end
end

function MovementManager:ToggleSpinbot(state)
    self.Spinbot.Enabled = state
    if self.Spinbot.Connection then
        self.Spinbot.Connection:Disconnect()
        self.Spinbot.Connection = nil
    end
    if state then
        self.Spinbot.Connection = RunService.Heartbeat:Connect(function()
            if not self.Spinbot.Enabled then return end
            local char = LocalPlayer.Character
            if not char then return end
            local root = Utilities.GetCharacterRoot(char)
            if root then
                root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(self.Spinbot.Speed), 0)
            end
        end)
    else
        if self.Spinbot.Connection then self.Spinbot.Connection:Disconnect() end
    end
end

function MovementManager:TeleportForward()
    local char = LocalPlayer.Character
    if not char then return end
    local root = Utilities.GetCharacterRoot(char)
    if not root then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local lookVector = camera.CFrame.LookVector
    local newPos = root.Position + lookVector * self.Teleport.Distance
    local ray = Ray.new(root.Position, (newPos - root.Position))
    local hit, position = Workspace:FindPartOnRay(ray, char)
    if hit then newPos = position - lookVector * 2 end
    root.CFrame = CFrame.new(newPos)
end

function MovementManager:ToggleHeadStalker(state)
    self.HeadStalker.Enabled = state
    if self.HeadStalker.Connection then
        self.HeadStalker.Connection:Disconnect()
        self.HeadStalker.Connection = nil
    end
    if state then
        local function findClosestKiller()
            local myChar = LocalPlayer.Character
            if not myChar then return nil end
            local myRoot = Utilities.GetCharacterRoot(myChar)
            if not myRoot then return nil end
            local closest, bestDist = nil, math.huge
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and Utilities.IsPlayerKiller(player) then
                    local tChar = player.Character
                    if tChar then
                        local tRoot = Utilities.GetCharacterRoot(tChar)
                        if tRoot then
                            local dist = (myRoot.Position - tRoot.Position).Magnitude
                            if dist < bestDist then bestDist = dist; closest = player end
                        end
                    end
                end
            end
            return closest
        end
        self.HeadStalker.Target = findClosestKiller()
        if not self.HeadStalker.Target then
            self.HeadStalker.Enabled = false
            return
        end
        self.HeadStalker.Connection = RunService.Heartbeat:Connect(function()
            if not self.HeadStalker.Enabled then return end
            local myChar = LocalPlayer.Character
            local targetChar = self.HeadStalker.Target.Character
            if not myChar or not targetChar then
                self.HeadStalker.Target = findClosestKiller()
                if not self.HeadStalker.Target then
                    self.HeadStalker.Enabled = false
                    return
                end
                targetChar = self.HeadStalker.Target.Character
            end
            local myRoot = Utilities.GetCharacterRoot(myChar)
            local targetRoot = Utilities.GetCharacterRoot(targetChar)
            local targetHead = targetChar:FindFirstChild("Head")
            if myRoot and targetRoot then
                local targetPos = targetHead and (targetHead.Position + Vector3.new(0, self.HeadStalker.HeightOffset, 0))
                                    or (targetRoot.Position + Vector3.new(0, 6, 0))
                myRoot.CFrame = CFrame.new(targetPos)
            end
        end)
    else
        if self.HeadStalker.Connection then self.HeadStalker.Connection:Disconnect() end
        self.HeadStalker.Target = nil
    end
end

function MovementManager:ToggleBackStalker(state)
    self.BackStalker.Enabled = state
    if self.BackStalker.Connection then
        self.BackStalker.Connection:Disconnect()
        self.BackStalker.Connection = nil
    end
    if state then
        local function findClosestKiller()
            local myChar = LocalPlayer.Character
            if not myChar then return nil end
            local myRoot = Utilities.GetCharacterRoot(myChar)
            if not myRoot then return nil end
            local closest, bestDist = nil, math.huge
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and Utilities.IsPlayerKiller(player) then
                    local tChar = player.Character
                    if tChar then
                        local tRoot = Utilities.GetCharacterRoot(tChar)
                        if tRoot then
                            local dist = (myRoot.Position - tRoot.Position).Magnitude
                            if dist < bestDist then bestDist = dist; closest = player end
                        end
                    end
                end
            end
            return closest
        end
        self.BackStalker.Target = findClosestKiller()
        if not self.BackStalker.Target then
            self.BackStalker.Enabled = false
            return
        end
        self.BackStalker.Connection = RunService.Heartbeat:Connect(function()
            if not self.BackStalker.Enabled then return end
            local myChar = LocalPlayer.Character
            local targetChar = self.BackStalker.Target.Character
            if not myChar or not targetChar then
                self.BackStalker.Target = findClosestKiller()
                if not self.BackStalker.Target then
                    self.BackStalker.Enabled = false
                    return
                end
                targetChar = self.BackStalker.Target.Character
            end
            local myRoot = Utilities.GetCharacterRoot(myChar)
            local targetRoot = Utilities.GetCharacterRoot(targetChar)
            if myRoot and targetRoot then
                local offset = -targetRoot.CFrame.LookVector * self.BackStalker.Distance
                offset = offset + Vector3.new(0, self.BackStalker.HeightOffset, 0)
                myRoot.CFrame = CFrame.new(targetRoot.Position + offset, targetRoot.Position)
            end
        end)
    else
        if self.BackStalker.Connection then self.BackStalker.Connection:Disconnect() end
        self.BackStalker.Target = nil
    end
end

function MovementManager:ApplySpeedGlitch()
    while self.SpeedGlitch.Enabled and task.wait() do
        local char = LocalPlayer.Character
        if not char then continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local humanoid = Utilities.GetHumanoid(char)
        if hrp and humanoid and humanoid.MoveDirection.Magnitude > 0 then
            local currentY = hrp.Velocity.Y
            local move = humanoid.MoveDirection * self.SpeedGlitch.Value
            hrp.Velocity = Vector3.new(move.X, currentY, move.Z)
        end
    end
end

function MovementManager:ToggleSpeedGlitch(state)
    self.SpeedGlitch.Enabled = state
    if state then
        if self.SpeedGlitch.Thread then coroutine.close(self.SpeedGlitch.Thread) end
        self.SpeedGlitch.Thread = coroutine.create(function() self:ApplySpeedGlitch() end)
        coroutine.resume(self.SpeedGlitch.Thread)
    else
        if self.SpeedGlitch.Thread then coroutine.close(self.SpeedGlitch.Thread); self.SpeedGlitch.Thread = nil end
    end
end

function MovementManager:ApplySuperJump()
    while self.SuperJump.Enabled and task.wait() do
        local char = LocalPlayer.Character
        if not char then continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local humanoid = Utilities.GetHumanoid(char)
        if hrp and humanoid and humanoid.Jump then
            hrp.Velocity = Vector3.new(hrp.Velocity.X, self.SuperJump.Power, hrp.Velocity.Z)
        end
    end
end

function MovementManager:ToggleSuperJump(state)
    self.SuperJump.Enabled = state
    if state then
        if self.SuperJump.Thread then coroutine.close(self.SuperJump.Thread) end
        self.SuperJump.Thread = coroutine.create(function() self:ApplySuperJump() end)
        coroutine.resume(self.SuperJump.Thread)
    else
        if self.SuperJump.Thread then coroutine.close(self.SuperJump.Thread); self.SuperJump.Thread = nil end
    end
end

function MovementManager:ToggleMoonwalk(state)
    self.Moonwalk.Enabled = state
    if self.Moonwalk.Connection then
        self.Moonwalk.Connection:Disconnect()
        self.Moonwalk.Connection = nil
    end
    if state then
        local Character = LocalPlayer.Character
        if Character then
            local RootPart = Utilities.GetCharacterRoot(Character)
            if RootPart then
                local _, y, _ = RootPart.CFrame:ToEulerAnglesXYZ()
                self.Moonwalk.CurrentYaw = y
            end
        end
        self.Moonwalk.Connection = RunService.RenderStepped:Connect(function(deltaTime)
            if not self.Moonwalk.Enabled then return end
            local Character = LocalPlayer.Character
            if not Character then return end
            local RootPart = Utilities.GetCharacterRoot(Character)
            local Humanoid = Utilities.GetHumanoid(Character)
            if RootPart and Humanoid then
                Humanoid.AutoRotate = false
                if Humanoid.MoveDirection.Magnitude > 0.1 then
                    local moveDir = Humanoid.MoveDirection
                    local targetLook = -moveDir
                    local AD_SPEED = 35
                    local AD_INTENSITY = 0.8
                    local SMOOTHNESS = 0.9
                    local wiggleAngle = math.sin(tick() * AD_SPEED) * AD_INTENSITY
                    local targetYaw = math.atan2(-targetLook.X, -targetLook.Z) + wiggleAngle
                    local difference = (targetYaw - self.Moonwalk.CurrentYaw) % (2 * math.pi)
                    if difference > math.pi then difference = difference - 2 * math.pi end
                    self.Moonwalk.CurrentYaw = self.Moonwalk.CurrentYaw + difference * (1 - SMOOTHNESS) * deltaTime * 60
                    RootPart.CFrame = CFrame.new(RootPart.Position) * CFrame.Angles(0, self.Moonwalk.CurrentYaw, 0)
                end
            end
        end)
    else
        self.Moonwalk.CurrentYaw = 0
        local Character = LocalPlayer.Character
        if Character then
            local Humanoid = Utilities.GetHumanoid(Character)
            if Humanoid then Humanoid.AutoRotate = true end
        end
    end
end

function MovementManager:SetWalkSpeed(value)
    self.WalkSpeed = value
    local char = LocalPlayer.Character
    if char then
        local humanoid = Utilities.GetHumanoid(char)
        if humanoid then humanoid.WalkSpeed = value end
        char:SetAttribute("speedboost", value / 16)
    end
end

function MovementManager:SetVaultSpeed(value)
    self.VaultSpeed = value
    local char = LocalPlayer.Character
    if char then
        char:SetAttribute("vaultspeed", value)
    end
end

function MovementManager:Cleanup()
    if self.Fly.Enabled then self:ToggleFly(false) end
    if self.Fly.Connection then self.Fly.Connection:Disconnect() end
    if self.NoClip.Enabled then self:ToggleNoClip(false) end
    if self.NoClip.Connection then self.NoClip.Connection:Disconnect() end
    if self.GodMode.Enabled then self:ToggleGodMode(false) end
    if self.GodMode.Connection then self.GodMode.Connection:Disconnect() end
    if self.Spinbot.Connection then self.Spinbot.Connection:Disconnect() end
    if self.HeadStalker.Connection then self.HeadStalker.Connection:Disconnect() end
    if self.BackStalker.Connection then self.BackStalker.Connection:Disconnect() end
    self.SpeedGlitch.Enabled = false
    if self.SpeedGlitch.Thread then coroutine.close(self.SpeedGlitch.Thread); self.SpeedGlitch.Thread = nil end
    self.SuperJump.Enabled = false
    if self.SuperJump.Thread then coroutine.close(self.SuperJump.Thread); self.SuperJump.Thread = nil end
    if self.Moonwalk.Enabled then self:ToggleMoonwalk(false) end
    if self.Moonwalk.Connection then self.Moonwalk.Connection:Disconnect() end
    if self.CharacterAddedConnection then self.CharacterAddedConnection:Disconnect() end
end

local ESPManager = {}
ESPManager.__index = ESPManager

function ESPManager.new()
    local self = setmetatable({}, ESPManager)
    self.Settings = Config.ESP
    self.PlayerTrackers = {}
    self.GenProgressBillboards = {}
    self.Connections = {}
    self:SetupEventListeners()
    return self
end

function ESPManager:RefreshHighlights()
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer or not player.Character then continue end
        local isSurvivor = Utilities.IsSurvivorPlayer(player)
        local isKiller = Utilities.IsKillerByTeam(player)
        local hl = player.Character:FindFirstChild("CustomESP")
        if (isSurvivor and self.Settings.SurvivorsActive) or (isKiller and self.Settings.KillerActive) then
            if not hl then
                hl = Instance.new("Highlight")
                hl.Name = "CustomESP"
                hl.FillTransparency = 1
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Parent = player.Character
            end
            hl.OutlineColor = isSurvivor and self.Settings.SurvivorColor or self.Settings.KillerColor
        else
            if hl then hl:Destroy() end
        end
    end
end

function ESPManager:UpdateGenESP()
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name:lower():find("generator") and (obj:IsA("Model") or obj:IsA("BasePart")) then
            local hl = obj:FindFirstChild("GenHL")
            if self.Settings.GenActive then
                if not hl then
                    hl = Instance.new("Highlight", obj)
                    hl.Name = "GenHL"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                end
                hl.FillColor = self.Settings.GenColor
                hl.OutlineColor = Color3.new(1,1,1)
                hl.FillTransparency = 0.5
            else
                if hl then hl:Destroy() end
            end
        end
    end
end

function ESPManager:UpdatePalletESP()
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if Utilities.IsPalletModel(obj) then
            local hl = obj:FindFirstChild("PalletHL")
            if self.Settings.PalletsActive then
                if not hl then
                    hl = Instance.new("Highlight", obj)
                    hl.Name = "PalletHL"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                end
                hl.FillColor = self.Settings.PalletColor
                hl.OutlineColor = self.Settings.PalletColor
                hl.FillTransparency = 0.5
            else
                if hl then hl:Destroy() end
            end
        end
    end
end

function ESPManager:ClearTracers()
    for _, line in pairs(self.PlayerTrackers) do
        if line and type(line) == "userdata" then
            pcall(line.Remove, line)
        end
    end
    self.PlayerTrackers = {}
end

function ESPManager:UpdateTracers()
    if not self.Settings.TracersActive then
        self:ClearTracers()
        return
    end
    if not (self.Settings.SurvivorsActive or self.Settings.KillerActive) then
        self:ClearTracers()
        return
    end
    local activePlayers = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        local char = player.Character
        local hrp = char and Utilities.GetCharacterRoot(char)
        if not hrp then continue end
        local isSurvivor = Utilities.IsSurvivorPlayer(player)
        local isKiller = Utilities.IsKillerByTeam(player)
        local canShow = ((isSurvivor and self.Settings.SurvivorsActive) or (isKiller and self.Settings.KillerActive))
        if canShow then
            activePlayers[player] = true
            local currentCamera = Workspace.CurrentCamera or Camera
            if not currentCamera then continue end
            local vector, onScreen = currentCamera:WorldToViewportPoint(hrp.Position)
            local line = self.PlayerTrackers[player]
            if not line or type(line) ~= "userdata" then
                line = Drawing.new("Line")
                self.PlayerTrackers[player] = line
            end
            if onScreen then
                line.Visible = true
                line.From = Vector2.new(currentCamera.ViewportSize.X / 2, 0)
                line.To = Vector2.new(vector.X, vector.Y)
                line.Color = isSurvivor and self.Settings.SurvivorColor or self.Settings.KillerColor
                line.Thickness = 1.5
                line.Transparency = 1
            else
                line.Visible = false
            end
        end
    end
    for player, line in pairs(self.PlayerTrackers) do
        if not activePlayers[player] then
            if line and type(line) == "userdata" then
                pcall(line.Remove, line)
            end
            self.PlayerTrackers[player] = nil
        end
    end
end

function ESPManager:GetRepairValue(model)
    local val = model:GetAttribute("RepairProgress") or model:GetAttribute("Progress")
    if val ~= nil then return val end
    for _, child in ipairs(model:GetDescendants()) do
        local cVal = child:GetAttribute("RepairProgress") or child:GetAttribute("Progress")
        if cVal ~= nil then return cVal end
    end
    return nil
end

function ESPManager:CreateGenProgressUI(model)
    if self.GenProgressBillboards[model] then return end
    local bbg = Instance.new("BillboardGui", model)
    bbg.Name = "GenProgressUI"
    bbg.Size = UDim2.new(0, 100, 0, 40)
    bbg.StudsOffset = Vector3.new(0, 8, 0)
    bbg.AlwaysOnTop = true
    local label = Instance.new("TextLabel", bbg)
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextSize = 16
    label.TextColor3 = self.Settings.GenProgressColor
    self.GenProgressBillboards[model] = bbg
    task.spawn(function()
        while self.Settings.GenProgressActive and bbg and bbg.Parent do
            local raw = self:GetRepairValue(model) or 0
            local percent = math.floor(raw <= 1.1 and raw * 100 or raw)
            label.Text = math.clamp(percent, 0, 100) .. "%"
            label.TextColor3 = self.Settings.GenProgressColor
            task.wait(0.5)
        end
        bbg:Destroy()
        self.GenProgressBillboards[model] = nil
    end)
end

function ESPManager:UpdateGenProgress(state)
    self.Settings.GenProgressActive = state
    if not state then
        for model, bbg in pairs(self.GenProgressBillboards) do
            if bbg then bbg:Destroy() end
        end
        self.GenProgressBillboards = {}
        return
    end
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("Model") and obj.Name:lower():find("generator") then
            if self:GetRepairValue(obj) then self:CreateGenProgressUI(obj) end
        end
    end
end

function ESPManager:SetupEventListeners()
    self.Connections.RenderTracers = RunService.RenderStepped:Connect(function() self:UpdateTracers() end)
    self.Connections.PlayerRemoving = Players.PlayerRemoving:Connect(function(player)
        local line = self.PlayerTrackers[player]
        if line and type(line) == "userdata" then
            pcall(line.Remove, line)
        end
        self.PlayerTrackers[player] = nil
    end)
    local roundRemote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Round")
    if roundRemote then
        self.Connections.Round = roundRemote.OnClientEvent:Connect(function()
            task.wait(2)
            self:RefreshAll()
        end)
    end
    self.Connections.DescendantAdded = Workspace.DescendantAdded:Connect(function(obj)
        if self.Settings.GenActive and obj.Name:lower():find("generator") then
            if obj:IsA("BasePart") or obj:IsA("Model") then
                local hl = obj:FindFirstChild("GenHL")
                if not hl then
                    hl = Instance.new("Highlight", obj)
                    hl.Name = "GenHL"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                end
                hl.FillColor = self.Settings.GenColor
                hl.OutlineColor = Color3.new(1,1,1)
                hl.FillTransparency = 0.5
            end
            if self.Settings.GenProgressActive and obj:IsA("Model") and self:GetRepairValue(obj) then
                self:CreateGenProgressUI(obj)
            end
        end
        if self.Settings.PalletsActive and Utilities.IsPalletModel(obj) then
            local hl = obj:FindFirstChild("PalletHL")
            if not hl then
                hl = Instance.new("Highlight", obj)
                hl.Name = "PalletHL"
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            end
            hl.FillColor = self.Settings.PalletColor
            hl.OutlineColor = self.Settings.PalletColor
            hl.FillTransparency = 0.5
        end
        if obj:IsA("Model") and obj:FindFirstChild("Humanoid") and Players:GetPlayerFromCharacter(obj) and Players:GetPlayerFromCharacter(obj) ~= LocalPlayer then
            task.wait(0.1)
            self:RefreshHighlights()
        end
    end)
    self.Connections.PlayerAdded = Players.PlayerAdded:Connect(function(player)
        player.CharacterAdded:Connect(function()
            task.wait(0.5)
            self:RefreshHighlights()
        end)
    end)
    self.Connections.LocalCharacterAdded = LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1)
        self:RefreshAll()
    end)
end

function ESPManager:RefreshAll()
    self:RefreshHighlights()
    self:UpdateGenESP()
    self:UpdatePalletESP()
    if self.Settings.GenProgressActive then self:UpdateGenProgress(true) end
end

function ESPManager:ToggleSurvivor(state) self.Settings.SurvivorsActive = state; self:RefreshHighlights() end
function ESPManager:ToggleKiller(state) self.Settings.KillerActive = state; self:RefreshHighlights() end
function ESPManager:ToggleGen(state) self.Settings.GenActive = state; self:UpdateGenESP() end
function ESPManager:TogglePallet(state) self.Settings.PalletsActive = state; self:UpdatePalletESP() end
function ESPManager:ToggleTracers(state)
    self.Settings.TracersActive = state
    if not state then
        self:ClearTracers()
    end
end

function ESPManager:Cleanup()
    for _, conn in pairs(self.Connections) do
        if conn then conn:Disconnect() end
    end
    self.Connections = {}
    self:ClearTracers()
    for _, bbg in pairs(self.GenProgressBillboards) do
        if bbg then bbg:Destroy() end
    end
    self.GenProgressBillboards = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            local hl = player.Character:FindFirstChild("CustomESP")
            if hl then hl:Destroy() end
        end
    end
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name == "GenHL" or obj.Name == "PalletHL" then
            if obj:IsA("Highlight") then obj:Destroy() end
        end
    end
    self.Settings.SurvivorsActive = false
    self.Settings.KillerActive = false
    self.Settings.GenActive = false
    self.Settings.PalletsActive = false
    self.Settings.TracersActive = false
    self.Settings.GenProgressActive = false
end

local CombatManager = {}
CombatManager.__index = CombatManager

function CombatManager.new()
    local self = setmetatable({}, CombatManager)
    self.Aimbot = {
        Enabled = Config.Combat.Aimbot.Enabled,
        Target = nil,
        Smoothness = Config.Combat.Aimbot.Smoothness,
        FOV = Config.Combat.Aimbot.FOV,
        TeamCheck = Config.Combat.Aimbot.TeamCheck,
        VisibleCheck = Config.Combat.Aimbot.VisibleCheck,
        Connection = nil
    }
    self.Chams = {
        Enabled = Config.Combat.Chams.Enabled,
        Color = Config.Combat.Chams.Color,
        Transparency = Config.Combat.Chams.Transparency,
        FillMode = Config.Combat.Chams.FillMode,
        Players = {}
    }
    self.Crosshair = {
        Enabled = Config.Combat.CustomCrosshairs.Enabled,
        Type = Config.Combat.CustomCrosshairs.Type,
        Size = Config.Combat.CustomCrosshairs.Size,
        Color = Config.Combat.CustomCrosshairs.Color,
        Gap = Config.Combat.CustomCrosshairs.Gap,
        Thickness = Config.Combat.CustomCrosshairs.Thickness,
        Outline = Config.Combat.CustomCrosshairs.Outline,
        OutlineColor = Config.Combat.CustomCrosshairs.OutlineColor,
        ScreenGui = nil
    }
    self.KillAura = {Enabled = Config.Fun.KillAura.Enabled, Connection = nil}
    return self
end

function CombatManager:GetClosestPlayerToCursor()
    if not self.Aimbot.Enabled then return nil end
    local camera = Workspace.CurrentCamera
    local mousePos = UserInputService:GetMouseLocation()
    local closestPlayer, closestDist = nil, self.Aimbot.FOV
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer or not player.Character then continue end
        local isKiller = Utilities.IsPlayerKiller(player)
        if self.Aimbot.TeamCheck and not isKiller then continue end
        local char = player.Character
        local head = char:FindFirstChild("Head")
        local hrp = Utilities.GetCharacterRoot(char)
        local targetPos = head and head.Position or (hrp and hrp.Position)
        if not targetPos then continue end
        local screenPoint, onScreen = camera:WorldToViewportPoint(targetPos)
        if not onScreen then continue end
        local dist = (Vector2.new(mousePos.X, mousePos.Y) - Vector2.new(screenPoint.X, screenPoint.Y)).Magnitude
        if dist < closestDist then
            if self.Aimbot.VisibleCheck then
                local ray = Ray.new(camera.CFrame.Position, (targetPos - camera.CFrame.Position).Unit * 1000)
                local ignoreList = {camera}
                if LocalPlayer.Character then table.insert(ignoreList, LocalPlayer.Character) end
                local hit = Workspace:FindPartOnRayWithIgnoreList(ray, ignoreList)
                if hit and hit:IsDescendantOf(char) then
                    closestDist = dist; closestPlayer = player
                end
            else
                closestDist = dist; closestPlayer = player
            end
        end
    end
    return closestPlayer
end

function CombatManager:AimbotUpdate()
    if not self.Aimbot.Enabled then return end
    local target = self:GetClosestPlayerToCursor()
    self.Aimbot.Target = target
    if not target or not target.Character then return end
    local char = target.Character
    local head = char:FindFirstChild("Head")
    local hrp = Utilities.GetCharacterRoot(char)
    local targetPos = head and head.Position or (hrp and hrp.Position)
    if not targetPos then return end
    local camera = Workspace.CurrentCamera
    local currentCFrame = camera.CFrame
    local lookVector = (targetPos - currentCFrame.Position).Unit
    local newLookVector = currentCFrame.LookVector:Lerp(lookVector, 1 / self.Aimbot.Smoothness)
    camera.CFrame = CFrame.new(currentCFrame.Position, currentCFrame.Position + newLookVector)
end

function CombatManager:ToggleAimbot(state)
    self.Aimbot.Enabled = state
    if state then
        if not self.Aimbot.Connection then
            self.Aimbot.Connection = RunService.RenderStepped:Connect(function() self:AimbotUpdate() end)
        end
    else
        if self.Aimbot.Connection then
            self.Aimbot.Connection:Disconnect()
            self.Aimbot.Connection = nil
        end
        self.Aimbot.Target = nil
    end
end

function CombatManager:ApplyChams(player)
    if not self.Chams.Enabled or not player or player == LocalPlayer or not player.Parent then return end
    local char = player.Character
    if not char then return end
    local hl = self.Chams.Players[player]
    if hl then hl:Destroy() end
    hl = Instance.new("Highlight")
    hl.Name = player.Name .. "_Chams"
    hl.FillColor = self.Chams.Color
    hl.OutlineColor = self.Chams.Color
    hl.FillTransparency = self.Chams.Transparency
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode[self.Chams.FillMode] or Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = char
    hl.Parent = Workspace
    self.Chams.Players[player] = hl
end

function CombatManager:ToggleChams(state)
    self.Chams.Enabled = state
    if state then
        if not self.Chams.Connections then
            self.Chams.Connections = {}
            local function bindPlayer(player)
                if player == LocalPlayer then return end
                local conn = player.CharacterAdded:Connect(function()
                    task.wait(1)
                    if self.Chams.Enabled then self:ApplyChams(player) end
                end)
                table.insert(self.Chams.Connections, conn)
                self:ApplyChams(player)
            end
            for _, player in ipairs(Players:GetPlayers()) do bindPlayer(player) end
            table.insert(self.Chams.Connections, Players.PlayerAdded:Connect(function(player)
                task.wait(1)
                if self.Chams.Enabled then bindPlayer(player) end
            end))
            table.insert(self.Chams.Connections, Players.PlayerRemoving:Connect(function(player)
                local hl = self.Chams.Players[player]
                if hl then hl:Destroy() end
                self.Chams.Players[player] = nil
            end))
        end
    else
        if self.Chams.Connections then
            for _, conn in ipairs(self.Chams.Connections) do pcall(function() conn:Disconnect() end) end
            self.Chams.Connections = nil
        end
        for _, hl in pairs(self.Chams.Players) do
            if hl then hl:Destroy() end
        end
        self.Chams.Players = {}
    end
end

function CombatManager:UpdateCrosshair()
    if not self.Crosshair.Enabled then return end
    if self.Crosshair.ScreenGui then self.Crosshair.ScreenGui:Destroy() end
    local sg = Instance.new("ScreenGui")
    sg.Name = "CustomCrosshairGUI"
    sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
    sg.ResetOnSpawn = false
    local centerX, centerY = 0.5, 0.5
    local gap, thickness, size = self.Crosshair.Gap, self.Crosshair.Thickness, self.Crosshair.Size
    if self.Crosshair.Type == "Dot" then
        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, size, 0, size)
        dot.Position = UDim2.new(centerX, -size/2, centerY, -size/2)
        dot.BackgroundColor3 = self.Crosshair.Color
        dot.BorderSizePixel = 0
        if self.Crosshair.Outline then
            local outline = Instance.new("UIStroke")
            outline.Color = self.Crosshair.OutlineColor
            outline.Thickness = 2
            outline.Parent = dot
        end
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = dot
        dot.Parent = sg
    elseif self.Crosshair.Type == "Cross" then
        local parts = {}
        local h1 = Instance.new("Frame")
        h1.Size = UDim2.new(0, size, 0, thickness)
        h1.Position = UDim2.new(centerX, -size/2, centerY, -thickness/2 - gap)
        h1.BackgroundColor3 = self.Crosshair.Color
        h1.BorderSizePixel = 0
        table.insert(parts, h1)
        local h2 = Instance.new("Frame")
        h2.Size = UDim2.new(0, size, 0, thickness)
        h2.Position = UDim2.new(centerX, -size/2, centerY, thickness/2 + gap)
        h2.BackgroundColor3 = self.Crosshair.Color
        h2.BorderSizePixel = 0
        table.insert(parts, h2)
        local v1 = Instance.new("Frame")
        v1.Size = UDim2.new(0, thickness, 0, size)
        v1.Position = UDim2.new(centerX, -thickness/2 - gap, centerY, -size/2)
        v1.BackgroundColor3 = self.Crosshair.Color
        v1.BorderSizePixel = 0
        table.insert(parts, v1)
        local v2 = Instance.new("Frame")
        v2.Size = UDim2.new(0, thickness, 0, size)
        v2.Position = UDim2.new(centerX, thickness/2 + gap, centerY, -size/2)
        v2.BackgroundColor3 = self.Crosshair.Color
        v2.BorderSizePixel = 0
        table.insert(parts, v2)
        if self.Crosshair.Outline then
            for _, f in ipairs(parts) do
                local outline = Instance.new("UIStroke")
                outline.Color = self.Crosshair.OutlineColor
                outline.Thickness = 1
                outline.Parent = f
            end
        end
        for _, f in ipairs(parts) do f.Parent = sg end
    elseif self.Crosshair.Type == "Circle" then
        local circle = Instance.new("Frame")
        circle.Size = UDim2.new(0, size, 0, size)
        circle.Position = UDim2.new(centerX, -size/2, centerY, -size/2)
        circle.BackgroundTransparency = 1
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = circle
        local stroke = Instance.new("UIStroke")
        stroke.Color = self.Crosshair.Color
        stroke.Thickness = thickness
        stroke.Parent = circle
        if self.Crosshair.Outline then
            local outline = Instance.new("UIStroke")
            outline.Color = self.Crosshair.OutlineColor
            outline.Thickness = thickness + 2
            outline.Parent = circle
        end
        circle.Parent = sg
    elseif self.Crosshair.Type == "Square" then
        local square = Instance.new("Frame")
        square.Size = UDim2.new(0, size, 0, size)
        square.Position = UDim2.new(centerX, -size/2, centerY, -size/2)
        square.BackgroundColor3 = self.Crosshair.Color
        square.BackgroundTransparency = 0.3
        square.BorderSizePixel = 0
        if self.Crosshair.Outline then
            local outline = Instance.new("UIStroke")
            outline.Color = self.Crosshair.OutlineColor
            outline.Thickness = 1
            outline.Parent = square
        end
        square.Parent = sg
    end
    self.Crosshair.ScreenGui = sg
end

function CombatManager:ToggleCrosshair(state)
    self.Crosshair.Enabled = state
    if state then self:UpdateCrosshair() else
        if self.Crosshair.ScreenGui then self.Crosshair.ScreenGui:Destroy(); self.Crosshair.ScreenGui = nil end
    end
end

function CombatManager:ToggleKillAura(state)
    self.KillAura.Enabled = state
    if self.KillAura.Connection then
        self.KillAura.Connection:Disconnect()
        self.KillAura.Connection = nil
    end
    if state then
        local hitRemote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Attacks") and ReplicatedStorage.Remotes.Attacks:FindFirstChild("hit")
        local basicAttack = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Attacks") and ReplicatedStorage.Remotes.Attacks:FindFirstChild("BasicAttack")
        local char = LocalPlayer.Character
        local hum = char and Utilities.GetHumanoid(char)
        if hum then self.KillAura.OriginalWalkSpeed = hum.WalkSpeed end
        self.KillAura.Connection = RunService.Heartbeat:Connect(function()
            if not self.KillAura.Enabled then return end
            if hitRemote then
                for _, player in ipairs(Players:GetPlayers()) do
                    if player ~= LocalPlayer and player.Character then
                        pcall(function() hitRemote:FireServer(player.Character) end)
                    end
                end
            end
            if basicAttack then pcall(function() basicAttack:FireServer() end) end
            local localChar = LocalPlayer.Character
            if localChar then
                local localHum = Utilities.GetHumanoid(localChar)
                if localHum and localHum.WalkSpeed ~= KILL_AURA_SPEED then localHum.WalkSpeed = KILL_AURA_SPEED end
            end
        end)
    else
        local char = LocalPlayer.Character
        local hum = char and Utilities.GetHumanoid(char)
        if hum and self.KillAura.OriginalWalkSpeed and hum.WalkSpeed == KILL_AURA_SPEED then
            hum.WalkSpeed = self.KillAura.OriginalWalkSpeed
        end
        self.KillAura.OriginalWalkSpeed = nil
    end
end

function CombatManager:Cleanup()
    if self.Aimbot.Connection then self.Aimbot.Connection:Disconnect(); self.Aimbot.Connection = nil end
    if self.KillAura.Enabled then self:ToggleKillAura(false) end
    if self.KillAura.Connection then self.KillAura.Connection:Disconnect(); self.KillAura.Connection = nil end
    if self.Chams.Enabled then self:ToggleChams(false) end
    for _, hl in pairs(self.Chams.Players) do if hl then hl:Destroy() end end
    self.Chams.Players = {}
    if self.Crosshair.ScreenGui then self.Crosshair.ScreenGui:Destroy(); self.Crosshair.ScreenGui = nil end
end

local SkillCheckModule = {}

local localPlayer = LocalPlayer

local t = Config.Survivor.SkillCheck
_G["VD_Settings"] = t

function o()
    return _G["VD_IsPremium"] == true
end

function showNotification(a, b, c)
    if _G["VD_Notify"] then pcall(_G["VD_Notify"], a, b, c)
    else print("[VD]", a, b, c) end
end

function saveSettings()
    if _G["VD_SaveSettings"] then pcall(_G["VD_SaveSettings"]) end
end

local controlRegistry = _G["controlRegistry"] or _G["VD_ControlRegistry"] or {}
_G["controlRegistry"] = controlRegistry

if type(_G["VD_ActiveConnections"]) ~= "table" then
    _G["VD_ActiveConnections"] = {}
end
local scriptConnections = _G["VD_ActiveConnections"]

function registerConnection(conn)
    table.insert(scriptConnections, conn)
    return conn
end

activeLoop = true

local cachedGenerators
local ActiveESP
local isGeneratorCompleted
local getGeneratorProgress
local scanMapObjects

if type(cachedGenerators) ~= "table" then cachedGenerators = {} end
if type(ActiveESP) ~= "table" then
    ActiveESP = {
        Players = {}, Generators = {}, Hooks = {}, Pallets = {},
        Vaults = {}, BloodEffects = {}, Gates = {}, SCPs = {},
    }
end

if type(isGeneratorCompleted) ~= "function" then
    function isGeneratorCompleted(gen)
        local v = gen:GetAttribute("Completed")
        if v == nil then
            local c = gen:FindFirstChild("Completed")
            if c and c:IsA("BoolValue") then v = c.Value end
        end
        return v == true or v == "true" or tostring(v):lower() == "true"
    end
end

if type(getGeneratorProgress) ~= "function" then
    function getGeneratorProgress(gen)
        local v = gen:GetAttribute("RepairProgress")
        if v == nil then
            local c = gen:FindFirstChild("RepairProgress")
            if c and c:IsA("ValueObject") then v = c.Value end
        end
        if not v then return 0 end
        local n = tonumber(v)
        if not n then return 0 end
        if n <= 1.01 and n > 0 then return math.round(n * 100) end
        return math.round(n)
    end
end

if type(scanMapObjects) ~= "function" then
    function scanMapObjects()
        task.spawn(function()
            local gens = {}
            local map = workspace:FindFirstChild("Map")
            local f = Utilities.FindGeneratorsFolder(map)
            if f then
                for _, c in ipairs(f:GetChildren()) do
                    if Utilities.IsGeneratorModel(c) then
                        table.insert(gens, c)
                    end
                end
            end
            if #gens == 0 then
                local searchRoots = {}
                if map then table.insert(searchRoots, map) end
                table.insert(searchRoots, workspace)
                for _, root in ipairs(searchRoots) do
                    if #gens == 0 then
                        for _, c in ipairs(root:GetDescendants()) do
                            if Utilities.IsGeneratorModel(c) then
                                table.insert(gens, c)
                            end
                        end
                    end
                end
            end
            cachedGenerators = gens
        end)
    end
end

if type(_G["VD_DBD"]) ~= "table" then
    _G["VD_DBD"] = {
        playEffect = function() end,
        apply      = function() end,
        isCached   = function() return true end,
    }
end

pcall(scanMapObjects)
registerConnection(workspace.ChildAdded:Connect(function(c)
    if c.Name == "Map" or c.Name == "newGenerators" or c.Name == "Generators" then
        task.wait(0.5)
        pcall(scanMapObjects)
    end
end))

;((function()
local a=104
local b=114
local function d()
    local d=t["SkillCheckMode"]or "Perfect"
    if d=="Normal"then
        local d=math["random"](125,155)
        a=d b=d+10
    elseif d=="Perfect"then
        a=104 b=114
    else
        local d=o()and math["clamp"](t["PerfectHitRate"]or 100,0,100)or 50
        if math["random"](1,100)<=d then
            a=104 b=114
        else
            local d=math["random"](125,155)
            a=d b=d+10
        end
    end
end
local e={}
local f=nil
local function g()
    for a,b in ipairs(Players:GetPlayers())do
        local d=b["Team"]
        local e=false
        if d and d["Name"]=="Killer"then e=true
        elseif b:GetAttribute("Role")=="Killer"or b:GetAttribute("IsKiller")==true then e=true
        elseif(b["Name"]:lower()):find("killer")then e=true end
        if e and b["Character"]then
            for a,b in ipairs(b["Character"]:GetChildren())do
                if string["find"](b["Name"],"King's Scourge")then return true end
            end
        end
    end
    return false
end
local function h()
    local a=localPlayer["Character"]
    local b=a and a:FindFirstChild("HumanoidRootPart")
    if not b then return nil end
    local d=nil
    local e=math["huge"]
    for a,f in ipairs(cachedGenerators)do
        if f and(f["Parent"]and not isGeneratorCompleted(f))then
            local a=f:FindFirstChild("HumanoidRootPart")or f:FindFirstChild("Engine")or f:FindFirstChildOfClass("Part")
            if a then
                local g=((b["Position"]-a["Position"]))["Magnitude"]
                if g<e then e=g d=f end
            end
        end
    end
    for a,f in pairs(ActiveESP["Generators"])do
        if a and(a["Parent"]and not isGeneratorCompleted(a))then
            local f=a:FindFirstChild("HumanoidRootPart")or a:FindFirstChild("Engine")or a:FindFirstChildOfClass("Part")
            if f then
                local g=((b["Position"]-f["Position"]))["Magnitude"]
                if g<e then e=g d=a end
            end
        end
    end
    if e<10 then return d end
    return nil
end
local i,j,k=nil,nil,nil
local l=nil
local m=nil
local n=nil
local p=nil
local q=false
local r=0
local s=false
local u=nil
local v=nil
local w=0
local x=false
local function y()
    local a=localPlayer:FindFirstChildOfClass("PlayerGui")
    if not a then return nil end
    for a,b in ipairs(a:GetChildren())do
        if b:IsA("ScreenGui")then
            local a=b:FindFirstChild("Controls")
            if a then
                for a,b in ipairs(a:GetChildren())do
                    local d=b["Name"]:lower()
                    if d=="action"or d=="interact"or d=="space"or d=="use"then return b end
                end
            end
        end
    end
    return nil
end
local function z()
    if _G["VD_DBD"]and(_G["VD_DBD"]["playEffect"]and(t["DBDSounds"]and(t["DBDSounds"]["Enabled"]and o())))then
        local a=(t["SkillCheckMode"]=="Perfect")
        _G["VD_DBD"]["playEffect"](a and "Great"or "Confirm")
    end
    task["spawn"](function()
        pcall(function()
            VirtualInputManager:SendKeyEvent(true,Enum["KeyCode"]["Space"],false,game)
            task["wait"](0.02)
            VirtualInputManager:SendKeyEvent(false,Enum["KeyCode"]["Space"],false,game)
        end)
        pcall(function()
            local a=l or localPlayer:FindFirstChildOfClass("PlayerGui")
            local b=m or(a and a:FindFirstChild("SkillCheckPromptGui"))
            if b then
                local function a(b)
                    for b,d in ipairs(b:GetChildren())do
                        if d:IsA("GuiButton")then
                            if typeof(firesignal)=="function"then
                                pcall(function()firesignal(d["MouseButton1Click"])end)
                                pcall(function()firesignal(d["Activated"])end)
                                pcall(function()firesignal(d["MouseButton1Down"])end)
                            end
                            pcall(function()
                                local a=d["AbsolutePosition"]["X"]+(d["AbsoluteSize"]["X"]/2)
                                local b=d["AbsolutePosition"]["Y"]+(d["AbsoluteSize"]["Y"]/2)
                                VirtualInputManager:SendMouseButtonEvent(a,b,0,true,game,1)
                                task["wait"](0.01)
                                VirtualInputManager:SendMouseButtonEvent(a,b,0,false,game,1)
                            end)
                        end
                        a(d)
                    end
                end
                a(b)
            end
            local d=y()
            if d and d:IsA("GuiButton")then
                if typeof(firesignal)=="function"then
                    pcall(function()firesignal(d["MouseButton1Click"])end)
                    pcall(function()firesignal(d["Activated"])end)
                    pcall(function()firesignal(d["MouseButton1Down"])end)
                end
                pcall(function()
                    local a=d["AbsolutePosition"]["X"]+(d["AbsoluteSize"]["X"]/2)
                    local b=d["AbsolutePosition"]["Y"]+(d["AbsoluteSize"]["Y"]/2)
                    VirtualInputManager:SendMouseButtonEvent(a,b,0,true,game,1)
                    task["wait"](0.01)
                    VirtualInputManager:SendMouseButtonEvent(a,b,0,false,game,1)
                end)
            end
        end)
    end)
end
local function A()
    if i and(i["Parent"]and(j and(j["Parent"]and(k and k["Parent"]))))then return true end
    i,j,k=nil,nil,nil
    if not l or not l["Parent"]then l=localPlayer:FindFirstChildOfClass("PlayerGui")end
    local a=l
    if not a then return false end
    if not m or not m["Parent"]or m["Parent"]~=a then m=a:FindFirstChild("SkillCheckPromptGui")end
    local b=m
    if not b then return false end
    i=b:FindFirstChild("Check")
    if not i then return false end
    j=i:FindFirstChild("Line")
    k=i:FindFirstChild("Goal")
    if j and k then r=0 return true end
    return false
end
local function B()
    if not l or not l["Parent"]then l=localPlayer:FindFirstChildOfClass("PlayerGui")end
    local a=l
    if not a then return false end
    if not m or not m["Parent"]or m["Parent"]~=a then m=a:FindFirstChild("SkillCheckPromptGui")end
    local b=m
    if not b or not b:IsA("ScreenGui")or not b["Enabled"]then return false end
    local d=b:FindFirstChild("Check")
    if not d or not d["Visible"]then return false end
    return true
end
local C=localPlayer:FindFirstChildOfClass("PlayerGui")
if C then
    registerConnection(C["ChildAdded"]:Connect(function(a)
        if a["Name"]=="SkillCheckPromptGui"then
            if _G["VD_DBD"]and _G["VD_DBD"]["apply"]then pcall(_G["VD_DBD"]["apply"],a)end
            if _G["VD_DBD"]and(_G["VD_DBD"]["playEffect"]and(t["DBDSounds"]and(t["DBDSounds"]["Enabled"]and o())))then
                _G["VD_DBD"]["playEffect"]("Warning")
            end
            task["wait"](0.1)
            A()
        end
    end))
    registerConnection(C["ChildRemoved"]:Connect(function(a)
        if a["Name"]=="SkillCheckPromptGui"then i,j,k=nil,nil,nil end
    end))
end
A()
task["spawn"](function()
    while activeLoop do
        if f and not t["InstantSkillCheck"]then
            local a=f
            if not a or not a["Parent"]then
                e[a]=true f=nil t["InstantSkillCheck"]=true
                if controlRegistry["InstantSkillCheck"]and controlRegistry["InstantSkillCheck"]["setValue"]then
                    pcall(function()controlRegistry["InstantSkillCheck"]["setValue"](true)end)
                end
                pcall(saveSettings)
                showNotification("Skill Check","Generator completed! Instant Skill Check re-enabled.","success")
            else
                local b=getGeneratorProgress(a)
                local d=b>=100 or isGeneratorCompleted(a)
                local g=localPlayer["Character"]
                local h=g and g:FindFirstChild("HumanoidRootPart")
                local i=false
                if h then
                    local b,d=pcall(function()return(a:GetPivot())["Position"]end)
                    if b then i=((d-h["Position"]))["Magnitude"]<=15
                    else
                        local b=a:FindFirstChildOfClass("BasePart")
                        if b then i=((b["Position"]-h["Position"]))["Magnitude"]<=15 end
                    end
                end
                local j=not i
                if j then
                    e[a]=true f=nil t["InstantSkillCheck"]=true
                    if controlRegistry["InstantSkillCheck"]and controlRegistry["InstantSkillCheck"]["setValue"]then
                        pcall(function()controlRegistry["InstantSkillCheck"]["setValue"](true)end)
                    end
                    pcall(saveSettings)
                    showNotification("Skill Check","Walked away from generator! Instant Skill Check re-enabled.","success")
                elseif d then
                    local b=a
                    e[b]=true f=nil
                    task["spawn"](function()
                        task["wait"](1)
                        t["InstantSkillCheck"]=true
                        if controlRegistry["InstantSkillCheck"]and controlRegistry["InstantSkillCheck"]["setValue"]then
                            pcall(function()controlRegistry["InstantSkillCheck"]["setValue"](true)end)
                        end
                        pcall(saveSettings)
                        showNotification("Skill Check","Generator completed! Instant Skill Check re-enabled.","success")
                    end)
                end
            end
        end
        task["wait"](0.4)
    end
end)
registerConnection(RunService["RenderStepped"]:Connect(function()
    if not t["AutoSkillCheck"]then
        n=nil p=nil q=false s=false u=nil v=nil w=0 x=false
        return
    end
    if not B()then
        i,j,k=nil,nil,nil n=nil p=nil q=false s=false u=nil v=nil w=0 x=false
        return
    end
    if not i or not j or not k then A() return end
    local l=k["Rotation"]
    if u~=l then u=l s=false x=false d()end
    if t["InstantSkillCheck"]then
        if g()then
            local a=h()
            if a then
                local b=getGeneratorProgress(a)
                if e[a]~=true then
                    local d=e[a]or 0
                    if b>d then e[a]=b end
                end
                if b>=85 and e[a]~=true then
                    t["InstantSkillCheck"]=false
                    if controlRegistry["InstantSkillCheck"]and controlRegistry["InstantSkillCheck"]["setValue"]then
                        pcall(function()controlRegistry["InstantSkillCheck"]["setValue"](false)end)
                    end
                    pcall(saveSettings)
                    f=a
                    showNotification("Skill Check","King's Scourge & Progress >= 85%! Disabled Instant Skill Check.","warning")
                    return
                end
            end
        end
        if not s and not x then
            s=true x=true
            task["spawn"](function()
                task["wait"](0.1)
                if B()and(i and(j and k))then
                    local d=k["Rotation"]%360
                    if d<0 then d=d+360 end
                    local e=((d+((a+b))/2))%360
                    local f=tick()+0.25
                    task["spawn"](function()
                        while tick()<f and(B()and j)do
                            j["Rotation"]=e
                            RunService["RenderStepped"]:Wait()
                        end
                    end)
                    z()
                end
            end)
        end
        return
    end
    if not n then n=tick() x=false d()end
    if tick()-n<0.1 then return end
    local m=j["Rotation"]
    local o=m%360
    local r=k["Rotation"]%360
    if o<0 then o=o+360 end
    if r<0 then r=r+360 end
    local y=((r+a))%360
    local C=((r+b))%360
    local D
    if y>C then D=(o>=y or o<=C)
    else D=(o>=y and o<=C)end
    local E=D
    if p then
        local a=p%360
        if a<0 then a=a+360 end
        local b=m-p
        if b<-180 then b=b+360 elseif b>180 then b=b-360 end
        if math["abs"](b)>0.05 and math["abs"](b)<100 then
            q=true
            local d=false
            if b>0 then
                local b=((y-a))%360
                local e=((y-o))%360
                if b<180 and e>180 then d=true end
            else
                local b=((a-C))%360
                local e=((o-C))%360
                if b<180 and e>180 then d=true end
            end
            if d then E=true end
        end
    end
    p=m
    if not q then return end
    if E and not x then x=true z()end
end))
end))()

function SkillCheckModule:Cleanup()
    activeLoop = false
    t["AutoSkillCheck"] = false
    t["InstantSkillCheck"] = false
    for _, conn in ipairs(scriptConnections) do
        pcall(function() conn:Disconnect() end)
    end
    scriptConnections = {}
    _G["VD_ActiveConnections"] = {}
end

local SurvivorAbilities = {}
SurvivorAbilities.__index = SurvivorAbilities

function SurvivorAbilities.new()
    local self = setmetatable({}, SurvivorAbilities)

    self.NoSlowdown = {Enabled = Config.Survivor.NoSlowdown.Enabled, Connection = nil, TeamListeners = {}}
    self.NoFall = {Enabled = Config.Survivor.NoFall.Enabled, Hooked = false, HookId = {}, Remote = nil, TeamListeners = {}}
    self.NoHitbox = {Enabled = Config.Survivor.NoHitbox.Enabled, TeamListeners = {}}
    self.AutoParryV2 = {
        Enabled = Config.Survivor.AutoParryV2.Enabled,
        Range = Config.Survivor.AutoParryV2.Range,
        LastArmPos = nil,
        LastDelta = 0,
        OnCooldown = false,
        Connection = nil,
        TeamListeners = {}
    }
    self.FakeParry = {Enabled = Config.Survivor.FakeParry.Enabled, AnimTrack = nil, CharConn = nil, TeamListeners = {}}
    self.TwistSilentAim = {Enabled = Config.Survivor.TwistSilentAim.Enabled, Hooked = false, HookId = {}, Remote = nil, TeamListeners = {}}
    self.ParryCircle = {Enabled = Config.Survivor.ParryCircle.Enabled, Circle = nil, Connection = nil, TeamListeners = {}}
    self.QuickRepair = {NoClipActive = false, NoClipRestore = {}}

    self.EmoteWheel = {
        Enabled = Config.Survivor.EmoteWheel.Enabled,
        Gui = nil, bg = nil, overlay = nil, pageText = nil, buttons = {},
        modalButton = nil, currentPage = 1, currentTrack = nil, currentEmoteId = nil,
        isOpen = false, restoreTask = nil, Connections = {}, MatchConnections = {}, MatchState = false,
        EMOTES = {
            {name = "The Dab",           id = 93350677984372},
            {name = "Backflip",          id = 74705617908505},
            {name = "Rampage",           id = 79155929355612},
            {name = "Source",            id = 122615684039119},
            {name = "24 Hour Cinderella",id = 137195203725366},
            {name = "Wave",              id = 99670106766588},
            {name = "Applause",          id = 96328361165090},
            {name = "Schadenfreude",     id = 138303785534052},
            {name = "California Girls",  id = 123552803041504},
            {name = "Kyoufuu",           id = 137322894494527},
            {name = "Rambunctious",      id = 81054496834622},
            {name = "Floating Rest",     id = 114593021219597},
            {name = "Static",            id = 95096724457263},
            {name = "Arm Swing",         id = 80552139463944},
            {name = "Griddy",            id = 75586690784894},
            {name = "Thriller",          id = 99835792883875},
            {name = "Ghoul",             id = 130415594909401},
            {name = "Mannrobics",        id = 134677515695156},
            {name = "Tor Monitor Ketua", id = 81792358514569},
            {name = "Christmas Spirit",  id = 137859761110514},
            {name = "Quick Combo",       id = 105592621576604},
            {name = "Broken Doll",       id = 131796630104825},
            {name = "Friday Night",      id = 83229063951016},
            {name = "OnePlays",          id = 140625405103474},
            {name = "WarCry",            id = 82600868380136},
            {name = "Pop Off",           id = 130933486827090},
            {name = "Kwik Flip",         id = 73896868179198},
            {name = "Vulnerable",        id = 121773684313928}
        }
    }
    self.EmoteWheel.PAGES = {}
    local emotes = self.EmoteWheel.EMOTES
    for i = 1, #emotes, 7 do
        local page = {}
        for j = i, math.min(i + 6, #emotes) do
            table.insert(page, emotes[j])
        end
        table.insert(self.EmoteWheel.PAGES, page)
    end

    local function ToAssetIdString(id)
        if type(id) == "number" then
            local ok, formatted = pcall(string.format, "%d", id)
            if ok then return formatted end
            return tostring(math.floor(id))
        end
        return tostring(id)
    end

    local function IsInMatch()
        return self.EmoteWheel.MatchState
    end

    local function SetupMatchStateListeners()
        local ew = self.EmoteWheel
        local function SetMatchState(state) ew.MatchState = state end
        local function SafeConnectRemote(pathParts, handler)
            task.spawn(function()
                local ok, remote = pcall(function()
                    local obj = ReplicatedStorage
                    for _, part in ipairs(pathParts) do
                        obj = obj:WaitForChild(part, 10)
                        if not obj then return nil end
                    end
                    return obj
                end)
                if ok and remote and remote:IsA("RemoteEvent") then
                    local conn = remote.OnClientEvent:Connect(handler)
                    table.insert(ew.MatchConnections, conn)
                end
            end)
        end
        SafeConnectRemote({"Remotes", "Game", "loadcharevent"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "Loadedevent"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "Loaded"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "cutsceneEnd"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "cutsceneEnd2"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "cutsceneEndwithownchar"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Round"}, function() SetMatchState(true) end)
        SafeConnectRemote({"Remotes", "Game", "showresults"}, function() SetMatchState(false) end)
        SafeConnectRemote({"Remotes", "Game", "endscreencutscene"}, function() SetMatchState(false) end)
        SafeConnectRemote({"Remotes", "Game", "deletespectatorgui"}, function() SetMatchState(false) end)
    end
    SetupMatchStateListeners()

    local function RestoreCursorState(ew)
        if ew.modalButton then
            ew.modalButton.Modal = false
            ew.modalButton.Visible = false
        end
        pcall(function()
            if IsInMatch() then
                UserInputService.MouseIconEnabled = false
                UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
            else
                local rmbHeld = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
                UserInputService.MouseIconEnabled = true
                UserInputService.MouseBehavior = rmbHeld and Enum.MouseBehavior.LockCenter or Enum.MouseBehavior.Default
            end
        end)
    end

    function self:StopEmote()
        local ew = self.EmoteWheel
        if ew.currentTrack then
            pcall(function() ew.currentTrack:Stop() end)
            ew.currentTrack = nil
            ew.currentEmoteId = nil
        end
    end

    function self:PlayEmote(id)
        local ew = self.EmoteWheel
        if ew.currentEmoteId == id and ew.currentTrack and ew.currentTrack.IsPlaying then
            self:StopEmote()
            self:CloseEmoteMenu()
            return
        end
        self:StopEmote()
        local char = LocalPlayer.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local animator = hum and hum:FindFirstChildOfClass("Animator")
        if not animator and hum then animator = hum:WaitForChild("Animator", 3) end
        if not animator then return end
        local assetIdStr = ToAssetIdString(id)
        local anim = Instance.new("Animation")
        anim.AnimationId = "rbxassetid://" .. assetIdStr
        local success, track = pcall(function() return animator:LoadAnimation(anim) end)
        if success and track then
            ew.currentTrack = track
            ew.currentTrack.Priority = Enum.AnimationPriority.Action4
            ew.currentTrack:Play()
            ew.currentEmoteId = id
        end
    end

    function self:UpdateEmotePage(page)
        local ew = self.EmoteWheel
        ew.currentPage = page
        local pageData = ew.PAGES[page]
        if not pageData then return end
        if ew.pageText then ew.pageText.Text = page .. "/" .. #ew.PAGES end
        for i, btnData in ipairs(ew.buttons) do
            btnData.button.Visible = false
            if btnData.connection then
                btnData.connection:Disconnect()
                btnData.connection = nil
            end
        end
        for i, emote in ipairs(pageData) do
            local btnData = ew.buttons[i]
            if btnData then
                btnData.button.Visible = true
                btnData.text.Text = emote.name
                btnData.connection = btnData.button.MouseButton1Click:Connect(function()
                    self:PlayEmote(emote.id)
                    self:CloseEmoteMenu()
                end)
            end
        end
    end

    function self:EnsureEmoteGUI()
        local ew = self.EmoteWheel
        local guiIsValid = ew.Gui and ew.Gui.Parent ~= nil and ew.bg and ew.overlay and ew.modalButton and ew.pageText and #ew.buttons > 0
        if not guiIsValid then self:BuildEmoteGUI() end
    end

    function self:OpenEmoteMenu()
        local ew = self.EmoteWheel
        if ew.isOpen then return end
        self:EnsureEmoteGUI()
        ew.isOpen = true
        if ew.restoreTask then task.cancel(ew.restoreTask); ew.restoreTask = nil end
        if ew.bg then ew.bg.Visible = true end
        if ew.overlay then ew.overlay.Visible = true end
        if ew.pageText then ew.pageText.Visible = true end
        if ew.modalButton then
            ew.modalButton.Visible = true
            ew.modalButton.Modal = true
        end
        pcall(function()
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            UserInputService.MouseIconEnabled = true
        end)
        self:UpdateEmotePage(ew.currentPage)
    end

    function self:CloseEmoteMenu()
        local ew = self.EmoteWheel
        if not ew.isOpen then return end
        ew.isOpen = false
        if ew.restoreTask then task.cancel(ew.restoreTask); ew.restoreTask = nil end
        if ew.bg then ew.bg.Visible = false end
        if ew.overlay then ew.overlay.Visible = false end
        if ew.pageText then ew.pageText.Visible = false end
        if ew.buttons then
            for _, btnData in ipairs(ew.buttons) do
                btnData.button.Visible = false
            end
        end
        task.defer(function() RestoreCursorState(ew) end)
        ew.restoreTask = task.delay(0.05, function()
            RestoreCursorState(ew)
            ew.restoreTask = nil
        end)
    end

    function self:ToggleEmoteMenu()
        if self.EmoteWheel.isOpen then self:CloseEmoteMenu() else self:OpenEmoteMenu() end
    end

    function self:BuildEmoteGUI()
        local ew = self.EmoteWheel
        for _, conn in ipairs(ew.Connections) do pcall(function() conn:Disconnect() end) end
        ew.Connections = {}
        ew.isOpen = false
        if ew.Gui then pcall(function() ew.Gui:Destroy() end) end
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")
        local screenGui = Instance.new("ScreenGui")
        screenGui.Name = "EmoteWheelImproved"
        screenGui.ResetOnSpawn = false
        screenGui.IgnoreGuiInset = true
        screenGui.Parent = playerGui
        ew.Gui = screenGui
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1,0,1,0); bg.Position = UDim2.new(0,0,0,0); bg.BackgroundTransparency = 1; bg.Visible = false; bg.Parent = screenGui
        ew.bg = bg
        local overlay = Instance.new("Frame")
        overlay.Size = UDim2.new(1,0,1,0); overlay.Position = UDim2.new(0,0,0,0); overlay.BackgroundColor3 = Color3.new(0,0,0); overlay.BackgroundTransparency = 0.6; overlay.Visible = false; overlay.Parent = bg
        ew.overlay = overlay
        local modalButton = Instance.new("TextButton")
        modalButton.Name = "ModalControl"; modalButton.Size = UDim2.new(0,0,0,0); modalButton.BackgroundTransparency = 1; modalButton.Text = ""; modalButton.Visible = false; modalButton.Modal = false; modalButton.Parent = bg
        ew.modalButton = modalButton
        local pageText = Instance.new("TextLabel")
        pageText.Size = UDim2.new(0,200,0,40); pageText.Position = UDim2.new(0.5,-100,0.9,0); pageText.BackgroundTransparency = 1; pageText.TextColor3 = Color3.new(1,1,1); pageText.Font = Enum.Font.GothamBold; pageText.TextSize = 28; pageText.Visible = false; pageText.AutoLocalize = false; pageText.Parent = bg
        ew.pageText = pageText
        ew.buttons = {}
        local radius = 220; local buttonSize = 120; local countPerPage = 7; local angleStep = 360 / countPerPage
        for i = 1, 7 do
            local btn = Instance.new("ImageButton")
            btn.Size = UDim2.new(0, buttonSize, 0, buttonSize)
            btn.BackgroundColor3 = Color3.fromRGB(40,40,50)
            btn.BackgroundTransparency = 0.3
            btn.Visible = false
            btn.Parent = bg
            Instance.new("UICorner", btn).CornerRadius = UDim.new(0,20)
            local stroke = Instance.new("UIStroke", btn)
            stroke.Color = Color3.fromRGB(100,100,120); stroke.Thickness = 2; stroke.Transparency = 0.5
            btn.MouseEnter:Connect(function()
                TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundTransparency = 0.1, Size = UDim2.new(0, buttonSize*1.1, 0, buttonSize*1.1)}):Play()
                TweenService:Create(stroke, TweenInfo.new(0.2), {Transparency = 0, Color = Color3.fromRGB(255,70,70)}):Play()
            end)
            btn.MouseLeave:Connect(function()
                TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundTransparency = 0.3, Size = UDim2.new(0, buttonSize, 0, buttonSize)}):Play()
                TweenService:Create(stroke, TweenInfo.new(0.2), {Transparency = 0.5, Color = Color3.fromRGB(100,100,120)}):Play()
            end)
            local txt = Instance.new("TextLabel", btn)
            txt.Size = UDim2.new(1,-10,1,-10); txt.Position = UDim2.new(0.5,0,0.5,0); txt.AnchorPoint = Vector2.new(0.5,0.5); txt.BackgroundTransparency = 1; txt.TextColor3 = Color3.new(1,1,1); txt.Font = Enum.Font.GothamBold; txt.TextSize = 16; txt.TextWrapped = true; txt.TextXAlignment = Enum.TextXAlignment.Center; txt.TextYAlignment = Enum.TextYAlignment.Center; txt.AutoLocalize = false
            local angle = math.rad(angleStep * (i-1) - 90)
            btn.Position = UDim2.new(0.5, math.cos(angle)*radius - buttonSize/2, 0.5, math.sin(angle)*radius - buttonSize/2)
            table.insert(ew.buttons, {button = btn, text = txt, connection = nil})
        end
        local inputChangedConn = UserInputService.InputChanged:Connect(function(input, gp)
            if gp or not ew.isOpen or input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
            local currentPage = ew.currentPage
            if input.Position.Z > 0 then currentPage = (currentPage == 1 and #ew.PAGES or currentPage - 1) else currentPage = (currentPage == #ew.PAGES and 1 or currentPage + 1) end
            self:UpdateEmotePage(currentPage)
        end)
        table.insert(ew.Connections, inputChangedConn)
        local escapeConn = UserInputService.InputBegan:Connect(function(input, gp)
            if gp then return end
            if input.KeyCode == Enum.KeyCode.Escape and ew.isOpen then self:CloseEmoteMenu() end
        end)
        table.insert(ew.Connections, escapeConn)
        local charRemovingConn = LocalPlayer.CharacterRemoving:Connect(function()
            self:StopEmote(); self:CloseEmoteMenu(); ew.MatchState = false
        end)
        table.insert(ew.Connections, charRemovingConn)
        local charAddedConn = LocalPlayer.CharacterAdded:Connect(function()
            self:StopEmote(); self:CloseEmoteMenu()
        end)
        table.insert(ew.Connections, charAddedConn)
    end

    function self:ToggleEmoteWheel(state)
        local ew = self.EmoteWheel
        ew.Enabled = state
        if state then self:BuildEmoteGUI() else
            self:CloseEmoteMenu()
            if ew.Gui then pcall(function() ew.Gui:Destroy() end); ew.Gui = nil end
            for _, conn in ipairs(ew.Connections) do pcall(conn.Disconnect, conn) end
            ew.Connections = {}; ew.bg = nil; ew.overlay = nil; ew.pageText = nil; ew.buttons = {}; ew.modalButton = nil
        end
    end

    function self:_findKiller()
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and Utilities.IsKillerByTeam(p) then return p end
        end
        return nil
    end
    function self:_getKillerCharacter()
        local killer = self.AutoParry.Killer or self:_findKiller()
        if killer and killer.Character then return killer.Character end
        return nil
    end
    function self:_getKillerDistance()
        local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
        local kChar = self:_getKillerCharacter()
        if not root or not kChar then return math.huge end
        local kRoot = Utilities.GetCharacterRoot(kChar)
        if not kRoot then return math.huge end
        return (kRoot.Position - root.Position).Magnitude
    end
    function self:_doParry()
        local now = tick()
        if now - self.AutoParry.LastParryTime < PARRY_DEFAULT_COOLDOWN then return end
        self.AutoParry.LastParryTime = now
        local parryRemote = Utilities.FindByPath(ReplicatedStorage, "Remotes/" .. self.AutoParry.RemotePath)
        if parryRemote then pcall(function() parryRemote:FireServer() end) end
        task.spawn(function()
            if not VirtualInputManager then return end
            local cam = Workspace.CurrentCamera
            local size = cam.ViewportSize
            local x, y = size.X / 2, size.Y / 2
            pcall(function()
                VirtualInputManager:SendMouseButtonEvent(x, y, 1, true, game, 1)
                task.wait(0.01)
                VirtualInputManager:SendMouseButtonEvent(x, y, 1, false, game, 1)
            end)
        end)
    end
    function self:_bindParryWatcher(killerCharacter)
        if self.AutoParry.WatcherConnection then
            self.AutoParry.WatcherConnection:Disconnect()
            self.AutoParry.WatcherConnection = nil
        end
        if not killerCharacter then return end
        local hum = Utilities.GetHumanoid(killerCharacter)
        if not hum then return end
        local animator = hum:FindFirstChildOfClass("Animator")
        if not animator then return end
        self.AutoParry.WatcherConnection = animator.AnimationPlayed:Connect(function(track)
            if not self.AutoParry.Enabled then return end
            if not Utilities.IsSurvivorTeam() then return end
            local priority = track.Priority
            if priority ~= Enum.AnimationPriority.Action and priority ~= Enum.AnimationPriority.Action2 then return end
            if self:_getKillerDistance() <= PARRY_DEFAULT_RANGE then self:_doParry() end
        end)
    end
    function self:_refreshParryWatcher()
        if not self.AutoParry.Enabled or not Utilities.IsSurvivorTeam() then
            if self.AutoParry.WatcherConnection then
                self.AutoParry.WatcherConnection:Disconnect()
                self.AutoParry.WatcherConnection = nil
            end
            return
        end
        local killer = self:_findKiller()
        local kChar = killer and killer.Character or nil
        if killer ~= self.AutoParry.Killer or kChar ~= self.AutoParry.KillerCharacter or (not self.AutoParry.WatcherConnection and kChar ~= nil) then
            self.AutoParry.Killer = killer
            self.AutoParry.KillerCharacter = kChar
            self:_bindParryWatcher(kChar)
        end
    end

    self.AutoParry = {
        Enabled = Config.Survivor.AutoParry.Enabled,
        LastParryTime = 0,
        Killer = nil,
        KillerCharacter = nil,
        WatcherConnection = nil,
        RefreshConnection = nil,
        TeamListeners = {},
        _lastRefresh = 0,
        RemotePath = "Items/Parrying Dagger/parry"
    }
    self.AutoEscape = {
        Enabled = Config.Survivor.AutoEscape.Enabled,
        Keybind = Config.Survivor.AutoEscape.Keybind,
        TeamListeners = {}
    }
    self.DownedFire = {
        Enabled = Config.Survivor.DownedFire.Enabled,
        Keybind = Config.Survivor.DownedFire.Keybind,
    }
    self.PalletMagnet = {
        Enabled = Config.Survivor.PalletMagnet.Enabled,
        Keybind = Config.Survivor.PalletMagnet.Keybind,
    }

    function self:ToggleAutoParry(state)
        self.AutoParry.Enabled = state
        Config.Survivor.AutoParry.Enabled = state
        Utilities.DisconnectConnections(self.AutoParry.TeamListeners)
        self.AutoParry.TeamListeners = {}
        if state then
            local function startRefresh()
                if not self.AutoParry.RefreshConnection then
                    self.AutoParry.RefreshConnection = RunService.Heartbeat:Connect(function()
                        if not self.AutoParry._lastRefresh or tick() - self.AutoParry._lastRefresh > 4 then
                            self.AutoParry._lastRefresh = tick()
                            self:_refreshParryWatcher()
                        end
                    end)
                end
            end
            self:_refreshParryWatcher()
            if Utilities.IsSurvivorTeam() then startRefresh() end
            local function teamUpdate()
                if self.AutoParry.Enabled and Utilities.IsSurvivorTeam() then
                    self:_refreshParryWatcher()
                    startRefresh()
                else
                    if self.AutoParry.WatcherConnection then
                        self.AutoParry.WatcherConnection:Disconnect()
                        self.AutoParry.WatcherConnection = nil
                    end
                    if self.AutoParry.RefreshConnection then
                        self.AutoParry.RefreshConnection:Disconnect()
                        self.AutoParry.RefreshConnection = nil
                    end
                end
            end
            self.AutoParry.TeamListeners = Utilities.SetupTeamListener(teamUpdate)
        else
            if self.AutoParry.WatcherConnection then
                self.AutoParry.WatcherConnection:Disconnect()
                self.AutoParry.WatcherConnection = nil
            end
            if self.AutoParry.RefreshConnection then
                self.AutoParry.RefreshConnection:Disconnect()
                self.AutoParry.RefreshConnection = nil
            end
            self.AutoParry.Killer = nil
            self.AutoParry.KillerCharacter = nil
            for _, conn in ipairs(self.AutoParry.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.AutoParry.TeamListeners = {}
        end
    end

    function self:ExecuteAutoEscape()
        if not self.AutoEscape.Enabled then return end
        if not Utilities.IsSurvivorTeam() then return end
        local char = LocalPlayer.Character
        if not char then return end
        local root = Utilities.GetCharacterRoot(char)
        if not root then return end
        local bestPart, bestDist = nil, math.huge
        for _, inst in ipairs(CollectionService:GetTagged("EscapePart")) do
            if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
                if not (char and inst:IsDescendantOf(char)) then
                    local d = (inst.Position - root.Position).Magnitude
                    if d < bestDist then bestDist = d; bestPart = inst end
                end
            end
        end
        if not bestPart then return end
        if bestDist > 4 then
            local targetPos = bestPart.Position + Vector3.new(0,3,0)
            pcall(function() root.CFrame = CFrame.new(targetPos) end)
        end
    end

    function self:ToggleAutoEscape(state)
        self.AutoEscape.Enabled = state
        Config.Survivor.AutoEscape.Enabled = state
        Utilities.DisconnectConnections(self.AutoEscape.TeamListeners)
        self.AutoEscape.TeamListeners = {}
        if state then
            local function teamUpdate() end
            self.AutoEscape.TeamListeners = Utilities.SetupTeamListener(teamUpdate)
        else
            for _, conn in ipairs(self.AutoEscape.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.AutoEscape.TeamListeners = {}
        end
    end

    function self:ToggleDownedFire(state)
        self.DownedFire.Enabled = state
        Config.Survivor.DownedFire.Enabled = state
    end

    function self:TogglePalletMagnet(state)
        self.PalletMagnet.Enabled = state
        Config.Survivor.PalletMagnet.Enabled = state
    end

    function self:DropPallet()
        if not self.PalletMagnet.Enabled then return end
        local char = LocalPlayer.Character
        if not char then return end
        local root = Utilities.GetCharacterRoot(char)
        if not root then return end
        local pos = root.Position
        local radius = 10
        local nearestPoint = nil
        local minDist = radius
        local function checkModel(model)
            if Utilities.IsPalletModel(model) then
                local point = model:FindFirstChild("PalletPoint")
                    or model.PrimaryPart
                    or model:FindFirstChildWhichIsA("BasePart", true)
                if point and point:IsA("BasePart") then
                    local dist = (point.Position - pos).Magnitude
                    if dist < minDist then minDist = dist; nearestPoint = point end
                end
            end
        end
        local map = Workspace:FindFirstChild("Map")
        local palletsFolder = Utilities.FindPalletsFolder(map)
        if palletsFolder then
            for _, model in ipairs(palletsFolder:GetChildren()) do checkModel(model) end
        end
        if not nearestPoint then
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if Utilities.IsPalletModel(obj) then checkModel(obj) end
            end
        end
        if not nearestPoint then return end
        local palletDropRemote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Pallet") and ReplicatedStorage.Remotes.Pallet:FindFirstChild("PalletDropEvent")
        if palletDropRemote then pcall(function() palletDropRemote:FireServer(nearestPoint) end) end
    end

    function self:FindNearestGenerator()
        local char = LocalPlayer.Character
        if not char then return nil end
        local rootPart = Utilities.GetCharacterRoot(char)
        if not rootPart then return nil end
        local myPos = rootPart.Position
        local candidates = {}
        local map = Workspace:FindFirstChild("Map")
        local genFolder = Utilities.FindGeneratorsFolder(map)
        if genFolder then
            for _, model in ipairs(genFolder:GetChildren()) do
                if Utilities.IsGeneratorModel(model) then
                    local foundPart = nil
                    for _, part in ipairs(model:GetDescendants()) do
                        if part:IsA("BasePart") and (part.Name:lower():find("generatorpoint") or part.Name:lower():find("generator")) then
                            foundPart = part
                            break
                        end
                    end
                    if not foundPart then
                        foundPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
                    end
                    if foundPart then table.insert(candidates, foundPart) end
                end
            end
        end
        if #candidates == 0 then
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if Utilities.IsGeneratorModel(obj) then
                    local part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
                    if part then table.insert(candidates, part) end
                end
            end
        end
        if #candidates == 0 then return nil end
        local nearestPart = nil; local minDist = math.huge
        for _, part in ipairs(candidates) do
            local dist = (myPos - part.Position).Magnitude
            if dist < minDist then minDist = dist; nearestPart = part end
        end
        return nearestPart
    end

    function self:EnableNoClip()
        if self.QuickRepair.NoClipActive then return end
        local char = LocalPlayer.Character
        if not char then return end
        self.QuickRepair.NoClipRestore = {}
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                self.QuickRepair.NoClipRestore[part] = part.CanCollide
                part.CanCollide = false
            end
        end
        self.QuickRepair.NoClipActive = true
    end

    function self:DisableNoClip()
        if not self.QuickRepair.NoClipActive then return end
        local char = LocalPlayer.Character
        if char then
            for part, canCollide in pairs(self.QuickRepair.NoClipRestore) do
                if part and part.Parent then part.CanCollide = canCollide end
            end
        end
        self.QuickRepair.NoClipRestore = {}
        self.QuickRepair.NoClipActive = false
    end

    function self:StartRepair(genPart, duration)
        if not genPart then return false end
        duration = duration or 1.0
        local repairEvent = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Generator") and ReplicatedStorage.Remotes.Generator:FindFirstChild("RepairEvent")
        if not repairEvent then return false end
        pcall(function() repairEvent:FireServer(genPart, true) end)
        local skillCheckEvent = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Generator") and ReplicatedStorage.Remotes.Generator:FindFirstChild("SkillCheckResultEvent")
        if skillCheckEvent then
            local stop = false
            local conn
            conn = RunService.Heartbeat:Connect(function()
                if stop then conn:Disconnect(); return end
                pcall(function() skillCheckEvent:FireServer(genPart, "Great") end)
            end)
            task.delay(duration, function() stop = true end)
        end
        return true
    end

    function self:StopRepair(genPart)
        if not genPart then return end
        local repairEvent = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Generator") and ReplicatedStorage.Remotes.Generator:FindFirstChild("RepairEvent")
        if repairEvent then pcall(function() repairEvent:FireServer(genPart, false) end) end
    end

    function self:GetSafePositionNearGenerator(genPart, originalPos)
        local genPos = genPart.Position
        local delta = genPos - originalPos
        local direction
        if delta.Magnitude < 0.1 then
            direction = Vector3.new(1,0,0)
        else
            direction = delta.Unit
        end
        local offset = direction * 2.5
        local targetPos = genPos + Vector3.new(0,1.5,0) + offset
        local ray = Ray.new(targetPos + Vector3.new(0,5,0), Vector3.new(0,-10,0))
        local hit, hitPos = Workspace:FindPartOnRay(ray, LocalPlayer.Character)
        if hit and hitPos then targetPos = hitPos + Vector3.new(0,1.5,0) end
        return targetPos
    end

    function self:ExecuteQuickRepair()
        if not Utilities.IsSurvivorTeam() then return end
        local char = LocalPlayer.Character
        if not char then return end
        local rootPart = Utilities.GetCharacterRoot(char)
        if not rootPart then return end
        local originalPos = rootPart.Position
        local genPart = self:FindNearestGenerator()
        if not genPart then return end
        self:EnableNoClip()
        local targetPos = self:GetSafePositionNearGenerator(genPart, originalPos)
        local okTeleport = pcall(function() rootPart.CFrame = CFrame.new(targetPos) end)
        if not okTeleport then self:DisableNoClip(); return end
        task.wait(0.3)
        local repairStarted = self:StartRepair(genPart, 1.0)
        task.wait(1.0)
        if repairStarted then self:StopRepair(genPart) end
        pcall(function() rootPart.CFrame = CFrame.new(originalPos) end)
        task.wait(0.2)
        self:DisableNoClip()
    end

    function self:ToggleNoSlowdown(state)
        self.NoSlowdown.Enabled = state
        Utilities.DisconnectConnections(self.NoSlowdown.TeamListeners)
        self.NoSlowdown.TeamListeners = {}
        if state then
            local function apply(char)
                if not self.NoSlowdown.Enabled or not Utilities.IsSurvivorTeam() then return end
                task.wait(0.5)
                local humanoid = Utilities.GetHumanoid(char)
                if humanoid then
                    humanoid:SetAttribute("NoSlowdown", true)
                    humanoid.WalkSpeed = 16
                    if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect() end
                    self.NoSlowdown.Connection = humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
                        if self.NoSlowdown.Enabled and Utilities.IsSurvivorTeam() and humanoid and humanoid.WalkSpeed ~= 16 then
                            humanoid.WalkSpeed = 16
                        end
                    end)
                    humanoid.Died:Connect(function()
                        if self.NoSlowdown.Enabled then
                            task.wait(2)
                            local newChar = LocalPlayer.Character
                            if newChar then apply(newChar) end
                        end
                    end)
                end
            end
            if Utilities.IsSurvivorTeam() then
                local char = LocalPlayer.Character
                if char then apply(char) end
            end
            local function listener()
                if self.NoSlowdown.Enabled and Utilities.IsSurvivorTeam() then
                    local char = LocalPlayer.Character
                    if char then apply(char) end
                else
                    if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect(); self.NoSlowdown.Connection = nil end
                end
            end
            self.NoSlowdown.TeamListeners = Utilities.SetupTeamListener(listener)
        else
            if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect(); self.NoSlowdown.Connection = nil end
            local char = LocalPlayer.Character
            if char then
                local hum = Utilities.GetHumanoid(char)
                if hum then hum:SetAttribute("NoSlowdown", nil) end
            end
            for _, conn in ipairs(self.NoSlowdown.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.NoSlowdown.TeamListeners = {}
        end
    end

    function self:ToggleNoFall(state)
        self.NoFall.Enabled = state
        Utilities.DisconnectConnections(self.NoFall.TeamListeners)
        self.NoFall.TeamListeners = {}
        local function isFallRemote(remoteSelf)
            if typeof(remoteSelf) ~= "Instance" then return false end
            if self.NoFall.Remote then return remoteSelf == self.NoFall.Remote end
            return remoteSelf.Name == "Fall" and remoteSelf:IsA("RemoteEvent")
                and remoteSelf.Parent ~= nil and remoteSelf.Parent.Name == "Mechanics"
        end
        local function setupHook()
            if self.NoFall.Hooked then return true end
            self.NoFall.Remote = Utilities.FindByPath(ReplicatedStorage, "Remotes/Mechanics/Fall") or self.NoFall.Remote
            local ok = Utilities.AddNamecallHook(self.NoFall.HookId, function(remoteSelf, method, ...)
                if method == "FireServer" and self.NoFall.Enabled and Utilities.IsSurvivorTeam() and isFallRemote(remoteSelf) then
                    return true, nil
                end
                return false
            end)
            if ok then
                self.NoFall.Hooked = true
                return true
            end
            return false
        end
        local function removeHook()
            if self.NoFall.Hooked then
                Utilities.RemoveNamecallHook(self.NoFall.HookId)
                self.NoFall.Hooked = false
            end
        end
        if state then
            local function update()
                if self.NoFall.Enabled and Utilities.IsSurvivorTeam() then
                    if not setupHook() then
                        task.spawn(function()
                            for i = 1, 5 do
                                task.wait(1)
                                if self.NoFall.Enabled and Utilities.IsSurvivorTeam() and not self.NoFall.Hooked then
                                    if setupHook() then break end
                                end
                            end
                        end)
                    end
                else
                    removeHook()
                end
            end
            update()
            self.NoFall.TeamListeners = Utilities.SetupTeamListener(update)
        else
            removeHook()
        end
    end

    function self:ToggleNoHitbox(state)
        self.NoHitbox.Enabled = state
        Utilities.DisconnectConnections(self.NoHitbox.TeamListeners)
        self.NoHitbox.TeamListeners = {}
        local function apply(value)
            if not Utilities.IsSurvivorTeam() then return end
            local char = LocalPlayer.Character
            if not char then return end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanTouch = not value end
            end
        end
        if state then
            apply(true)
            self.NoHitbox.TeamListeners = Utilities.SetupTeamListener(function() if self.NoHitbox.Enabled then apply(true) end end)
        else
            apply(false)
            for _, conn in ipairs(self.NoHitbox.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.NoHitbox.TeamListeners = {}
        end
    end

    function self:ToggleAutoParryV2(state)
        self.AutoParryV2.Enabled = state
        Utilities.DisconnectConnections(self.AutoParryV2.TeamListeners)
        self.AutoParryV2.TeamListeners = {}
        if state then
            local function clickRMB()
                local cam = Workspace.CurrentCamera
                if not cam then return end
                local sz = cam.ViewportSize
                VirtualInputManager:SendMouseButtonEvent(sz.X/2, sz.Y/2, 2, true, game, 1)
                task.delay(0.1, function()
                    VirtualInputManager:SendMouseButtonEvent(sz.X/2, sz.Y/2, 2, false, game, 1)
                end)
            end
            local function updateLoop()
                if not self.AutoParryV2.Enabled or not Utilities.IsSurvivorTeam() then return end
                local now = tick()
                if now - (self.AutoParryV2.LastCheckTime or 0) < 0.05 then return end
                self.AutoParryV2.LastCheckTime = now
                local myRoot = Utilities.GetCharacterRoot(LocalPlayer.Character)
                if not myRoot then self.AutoParryV2.LastArmPos = nil; return end
                local target, bestDist = nil, math.huge
                for _, p in ipairs(Players:GetPlayers()) do
                    if p == LocalPlayer then continue end
                    if not p.Character then continue end
                    if not Utilities.IsKillerByTeam(p) then continue end
                    local tRoot = Utilities.GetCharacterRoot(p.Character)
                    if tRoot then
                        local d = (tRoot.Position - myRoot.Position).Magnitude
                        if d < bestDist then bestDist = d; target = p end
                    end
                end
                if not target or not target.Character then self.AutoParryV2.LastArmPos = nil; return end
                if bestDist > self.AutoParryV2.Range then self.AutoParryV2.LastArmPos = nil; return end
                local arm = target.Character:FindFirstChild("RightUpperArm") or target.Character:FindFirstChild("Right Arm")
                if not arm then self.AutoParryV2.LastArmPos = nil; return end
                local curPos = arm.Position
                if self.AutoParryV2.LastArmPos then
                    local delta = (curPos - self.AutoParryV2.LastArmPos).Magnitude
                    local accel = delta - self.AutoParryV2.LastDelta
                    if delta > 0.01 and accel > 0.3 and not self.AutoParryV2.OnCooldown then
                        self.AutoParryV2.OnCooldown = true
                        clickRMB()
                        task.delay(0.5, function() self.AutoParryV2.OnCooldown = false end)
                    end
                    self.AutoParryV2.LastDelta = delta
                else self.AutoParryV2.LastDelta = 0 end
                self.AutoParryV2.LastArmPos = curPos
            end
            local function start()
                if self.AutoParryV2.Connection then self.AutoParryV2.Connection:Disconnect() end
                if self.AutoParryV2.Enabled and Utilities.IsSurvivorTeam() then
                    self.AutoParryV2.Connection = RunService.Heartbeat:Connect(updateLoop)
                end
            end
            self.AutoParryV2.TeamListeners = Utilities.SetupTeamListener(start)
            start()
        else
            if self.AutoParryV2.Connection then self.AutoParryV2.Connection:Disconnect(); self.AutoParryV2.Connection = nil end
            self.AutoParryV2.LastArmPos = nil
            for _, conn in ipairs(self.AutoParryV2.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.AutoParryV2.TeamListeners = {}
        end
    end

    function self:ToggleFakeParry(state)
        self.FakeParry.Enabled = state
        Config.Survivor.FakeParry.Enabled = state
        Utilities.DisconnectConnections(self.FakeParry.TeamListeners)
        self.FakeParry.TeamListeners = {}
        local animId = "rbxassetid://127096285501517"
        local function stopAnimation()
            if self.FakeParry.AnimTrack then self.FakeParry.AnimTrack:Stop(); self.FakeParry.AnimTrack = nil end
        end
        local function startAnimation()
            if not Utilities.IsSurvivorTeam() then return false end
            if self.FakeParry.AnimTrack and self.FakeParry.AnimTrack.IsPlaying then return true end
            local char = LocalPlayer.Character
            if not char then return false end
            local humanoid = Utilities.GetHumanoid(char)
            if not humanoid then return false end
            local anim = Instance.new("Animation")
            anim.AnimationId = animId
            self.FakeParry.AnimTrack = humanoid:LoadAnimation(anim)
            if self.FakeParry.AnimTrack then
                self.FakeParry.AnimTrack:Play()
                self.FakeParry.AnimTrack.Stopped:Connect(function() self.FakeParry.AnimTrack = nil end)
                return true
            end
            return false
        end
        local function update()
            if self.FakeParry.Enabled and Utilities.IsSurvivorTeam() then
                if not self.FakeParry.CharConn then
                    self.FakeParry.CharConn = LocalPlayer.CharacterAdded:Connect(function(newChar)
                        if self.FakeParry.Enabled and Utilities.IsSurvivorTeam() then
                            task.wait(1)
                            local hum = Utilities.GetHumanoid(newChar)
                            if hum then hum.Died:Connect(stopAnimation) end
                            task.wait(0.5)
                            startAnimation()
                        end
                    end)
                end
                startAnimation()
            else
                stopAnimation()
                if self.FakeParry.CharConn then self.FakeParry.CharConn:Disconnect(); self.FakeParry.CharConn = nil end
            end
        end
        self.FakeParry.TeamListeners = Utilities.SetupTeamListener(update)
        update()
    end

    function self:ToggleTwistSilentAim(state)
        self.TwistSilentAim.Enabled = state
        Utilities.DisconnectConnections(self.TwistSilentAim.TeamListeners)
        self.TwistSilentAim.TeamListeners = {}
        local function getRemote()
            local r = Utilities.FindByPath(ReplicatedStorage, "Remotes/Items/Twist of Fate/Fire")
            if r then self.TwistSilentAim.Remote = r end
            return r or self.TwistSilentAim.Remote
        end
        local function getClosestPlayer()
            local closest, closestDist = nil, math.huge
            local cam = Workspace.CurrentCamera
            if not cam then return nil end
            local myPos = cam.CFrame.Position
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= LocalPlayer and p.Character then
                    local root = Utilities.GetCharacterRoot(p.Character)
                    local hum = Utilities.GetHumanoid(p.Character)
                    if root and hum and hum.Health > 0 then
                        local d = (root.Position - myPos).Magnitude
                        if d < closestDist then closestDist = d; closest = p end
                    end
                end
            end
            return closest
        end
        local function setupHook()
            if self.TwistSilentAim.Hooked then return true end
            local remote = getRemote()
            if not remote then return false end
            local ok = Utilities.AddNamecallHook(self.TwistSilentAim.HookId, function(remoteSelf, method, ...)
                if method == "FireServer" and remoteSelf == remote and self.TwistSilentAim.Enabled and Utilities.IsSurvivorTeam() then
                    local gunPart, dir = ...
                    if gunPart and typeof(gunPart) == "Instance" and dir then
                        local target = getClosestPlayer()
                        if target and target.Character then
                            local targetPart = Utilities.GetCharacterRoot(target.Character)
                            local cam = Workspace.CurrentCamera
                            if targetPart and cam then
                                local newDir = (targetPart.Position - cam.CFrame.Position).Unit
                                return true, Utilities.CallOriginalNamecall(remoteSelf, gunPart, newDir)
                            end
                        end
                    end
                end
                return false
            end)
            if ok then
                self.TwistSilentAim.Hooked = true
                return true
            end
            return false
        end
        local function removeHook()
            if self.TwistSilentAim.Hooked then
                Utilities.RemoveNamecallHook(self.TwistSilentAim.HookId)
                self.TwistSilentAim.Hooked = false
            end
        end
        local function update()
            if self.TwistSilentAim.Enabled and Utilities.IsSurvivorTeam() then
                if not setupHook() then
                    task.spawn(function()
                        for i = 1, 5 do
                            task.wait(1)
                            if self.TwistSilentAim.Enabled and Utilities.IsSurvivorTeam() and not self.TwistSilentAim.Hooked then
                                if setupHook() then break end
                            end
                        end
                    end)
                end
            else
                removeHook()
            end
        end
        if state then
            update()
            self.TwistSilentAim.TeamListeners = Utilities.SetupTeamListener(update)
        else
            removeHook()
        end
    end

    function self:ToggleParryCircle(state)
        self.ParryCircle.Enabled = state
        Utilities.DisconnectConnections(self.ParryCircle.TeamListeners)
        self.ParryCircle.TeamListeners = {}
        if state then
            local function getDistanceToNearestKiller()
                local char = LocalPlayer.Character
                if not char then return math.huge end
                local root = Utilities.GetCharacterRoot(char)
                if not root then return math.huge end
                local myPos = root.Position
                local closest = math.huge
                for _, p in ipairs(Players:GetPlayers()) do
                    if p == LocalPlayer then continue end
                    if not p.Character then continue end
                    if not Utilities.IsKillerByTeam(p) then continue end
                    local tRoot = Utilities.GetCharacterRoot(p.Character)
                    local tHum = Utilities.GetHumanoid(p.Character)
                    if tRoot and tHum and tHum.Health > 0 then
                        local d = (tRoot.Position - myPos).Magnitude
                        if d < closest then closest = d end
                    end
                end
                return closest
            end
            local function createCircle()
                if self.ParryCircle.Circle then self.ParryCircle.Circle:Destroy() end
                local dome = Instance.new("Part")
                dome.Name = "ParryCircle"
                dome.Anchored = true
                dome.CanCollide = false
                dome.CastShadow = false
                dome.Material = Enum.Material.Neon
                dome.Color = Color3.fromRGB(0,255,80)
                dome.Transparency = 0.58
                dome.Shape = Enum.PartType.Cylinder
                dome.Parent = Workspace
                local bb = Instance.new("BillboardGui")
                bb.Size = UDim2.new(0,200,0,32); bb.StudsOffset = Vector3.new(0,4,0); bb.AlwaysOnTop = true; bb.Parent = dome
                local lbl = Instance.new("TextLabel", bb)
                lbl.Size = UDim2.new(1,0,1,0); lbl.BackgroundTransparency = 1; lbl.TextColor3 = Color3.fromRGB(0,255,80); lbl.TextStrokeTransparency = 0; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 14; lbl.Text = "Parry Distance"
                self.ParryCircle.Circle = dome; self.ParryCircle.Label = lbl
                return dome
            end
            local function updateVisual()
                if not self.ParryCircle.Enabled or not Utilities.IsSurvivorTeam() then
                    if self.ParryCircle.Circle then self.ParryCircle.Circle:Destroy(); self.ParryCircle.Circle = nil end
                    return
                end
                local char = LocalPlayer.Character
                if not char then return end
                local root = Utilities.GetCharacterRoot(char)
                if not root then return end
                if not self.ParryCircle.Circle or not self.ParryCircle.Circle.Parent then
                    self.ParryCircle.Circle = createCircle()
                end
                local maxDist = self.AutoParryV2.Enabled and self.AutoParryV2.Range or PARRY_DEFAULT_RANGE
                local killerDist = getDistanceToNearestKiller()
                local diam = maxDist * 2
                local floorY = root.Position.Y - 2.9
                self.ParryCircle.Circle.CFrame = CFrame.new(root.Position.X, floorY, root.Position.Z) * CFrame.Angles(0,0,math.pi/2)
                self.ParryCircle.Circle.Size = Vector3.new(0.2, diam, diam)
                if killerDist <= maxDist then
                    self.ParryCircle.Circle.Color = Color3.fromRGB(255,50,50)
                else
                    self.ParryCircle.Circle.Color = Color3.fromRGB(0,255,80)
                end
                if self.ParryCircle.Label then
                    local distStr = (killerDist == math.huge) and "---" or string.format("%.1f", killerDist)
                    self.ParryCircle.Label.Text = string.format("r: %.1f  |  killer: %s", maxDist, distStr)
                    if killerDist <= maxDist then
                        self.ParryCircle.Label.TextColor3 = Color3.fromRGB(255,80,80)
                    else
                        self.ParryCircle.Label.TextColor3 = Color3.fromRGB(0,255,80)
                    end
                end
            end
            local function startLoop()
                if self.ParryCircle.Connection then self.ParryCircle.Connection:Disconnect() end
                if self.ParryCircle.Enabled and Utilities.IsSurvivorTeam() then
                    self.ParryCircle.Connection = RunService.Heartbeat:Connect(updateVisual)
                end
            end
            self.ParryCircle.TeamListeners = Utilities.SetupTeamListener(startLoop)
            startLoop()
        else
            if self.ParryCircle.Connection then self.ParryCircle.Connection:Disconnect(); self.ParryCircle.Connection = nil end
            if self.ParryCircle.Circle then self.ParryCircle.Circle:Destroy(); self.ParryCircle.Circle = nil end
            for _, conn in ipairs(self.ParryCircle.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
            self.ParryCircle.TeamListeners = {}
        end
    end

    function self:Cleanup()
        if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect() end
        if self.NoFall.Hooked then
            Utilities.RemoveNamecallHook(self.NoFall.HookId)
            self.NoFall.Hooked = false
        end
        if self.AutoParryV2.Connection then self.AutoParryV2.Connection:Disconnect(); self.AutoParryV2.Connection = nil end
        self.AutoParryV2.LastArmPos = nil
        self.AutoParryV2.OnCooldown = false
        for _, conn in ipairs(self.AutoParryV2.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.AutoParryV2.TeamListeners = {}
        if self.FakeParry.AnimTrack then self.FakeParry.AnimTrack:Stop() end
        self.FakeParry.Enabled = false
        if self.FakeParry.CharConn then self.FakeParry.CharConn:Disconnect() end
        for _, conn in ipairs(self.FakeParry.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.FakeParry.TeamListeners = {}
        if self.TwistSilentAim.Hooked then
            Utilities.RemoveNamecallHook(self.TwistSilentAim.HookId)
            self.TwistSilentAim.Hooked = false
        end
        for _, conn in ipairs(self.TwistSilentAim.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.TwistSilentAim.TeamListeners = {}
        if self.ParryCircle.Circle then self.ParryCircle.Circle:Destroy() end
        if self.ParryCircle.Connection then self.ParryCircle.Connection:Disconnect() end
        for _, conn in ipairs(self.ParryCircle.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.ParryCircle.TeamListeners = {}
        if self.QuickRepair.NoClipActive then self:DisableNoClip() end
        self:ToggleEmoteWheel(false)
        Utilities.DisconnectConnections(self.EmoteWheel.MatchConnections)
        self.EmoteWheel.MatchConnections = {}
        for _, list in ipairs({self.NoSlowdown.TeamListeners, self.NoFall.TeamListeners, self.NoHitbox.TeamListeners}) do
            if type(list) == "table" then
                for _, conn in ipairs(list) do pcall(conn.Disconnect, conn) end
            end
        end
        if self.AutoParry.WatcherConnection then self.AutoParry.WatcherConnection:Disconnect() end
        if self.AutoParry.RefreshConnection then self.AutoParry.RefreshConnection:Disconnect() end
        for _, conn in ipairs(self.AutoParry.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.AutoParry.TeamListeners = {}
        for _, conn in ipairs(self.AutoEscape.TeamListeners or {}) do pcall(conn.Disconnect, conn) end
        self.AutoEscape.TeamListeners = {}
        self.DownedFire.Enabled = false
        self.PalletMagnet.Enabled = false
    end

    return self
end

local KillerAbilities = {}
KillerAbilities.__index = KillerAbilities

function KillerAbilities.new()
    local self = setmetatable({}, KillerAbilities)
    self.SpearCrosshair = {Enabled = Config.Killer.SpearCrosshair.Enabled, Frame = nil, AttributeListener = nil, RenderConn = nil, TeamListeners = {}}
    self.NoSlowdown = {Enabled = Config.Killer.NoSlowdown.Enabled, Connection = nil, OriginalSpeed = nil, TeamListeners = {}}
    self.ThirdPerson = {Enabled = Config.Killer.ThirdPerson.Enabled, Offset = Config.Killer.ThirdPerson.Offset, OriginalCameraType = nil, Active = false, Connection = nil, TeamListeners = {}}
    self.AntiBlind = {Enabled = Config.Killer.AntiBlind.Enabled, Hooked = false, HookId = {}, TeamListeners = {}}
    self.NoPalletStun = {Enabled = Config.Killer.NoPalletStun.Enabled, Hooked = false, HookId = {}, Remote = nil, TeamListeners = {}}
    self.BeatGame = {Enabled = Config.Killer.BeatGame.Enabled, Target = nil, Connection = nil, TeamListeners = {}, OriginalCollide = {}}
    self.UseFakeSaw = {Enabled = Config.Killer.UseFakeSaw.Enabled, Connection = nil, LastFire = 0, TeamListeners = {}}
    self.AbysswalkerCorrupt = {Enabled = Config.Killer.AbysswalkerCorrupt.Enabled, InputConn = nil, TeamListeners = {}}
    self.AutoAttack = {Enabled = Config.Killer.AutoAttack.Enabled, Range = Config.Killer.AutoAttack.Range}
    self.AutoHook = {Enabled = Config.Killer.AutoHook.Enabled}
    self.KillAll = {Enabled = Config.Killer.KillAll.Enabled, Thread = nil}
    self.RemovePallet = {Enabled = Config.Killer.RemovePallet.Enabled, Thread = nil}
    return self
end

function KillerAbilities:ToggleSpearCrosshair(state)
    self.SpearCrosshair.Enabled = state
    if state then
        local function createCrosshair()
            if self.SpearCrosshair.Frame then return end
            local sg = Instance.new("ScreenGui")
            sg.Name = "SpearCrosshair"
            sg.ResetOnSpawn = false
            sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
            local frame = Instance.new("Frame")
            frame.Name = "CrosshairFrame"
            frame.BackgroundTransparency = 1
            frame.Size = UDim2.new(0, 40, 0, 40)
            frame.Position = UDim2.new(0.5, -20, 0.5, -20)
            frame.Visible = false
            frame.Parent = sg
            local x = Instance.new("Frame")
            x.Name = "CrosshairX"
            x.BackgroundColor3 = Color3.fromRGB(255,0,0)
            x.BorderSizePixel = 0
            x.Size = UDim2.new(1, 0, 0, 2)
            x.Position = UDim2.new(0, 0, 0.5, -1)
            x.Parent = frame
            local y = Instance.new("Frame")
            y.Name = "CrosshairY"
            y.BackgroundColor3 = Color3.fromRGB(255,0,0)
            y.BorderSizePixel = 0
            y.Size = UDim2.new(0, 2, 1, 0)
            y.Position = UDim2.new(0.5, -1, 0, 0)
            y.Parent = frame
            self.SpearCrosshair.Frame = frame
        end
        local function updateVisibility()
            if not self.SpearCrosshair.Frame then return end
            local char = LocalPlayer.Character
            local shouldShow = false
            if self.SpearCrosshair.Enabled and Utilities.IsKillerTeam() and char then
                shouldShow = char:GetAttribute("spearmode") == "spearing"
            end
            self.SpearCrosshair.Frame.Visible = shouldShow
        end
        local function setupAttributeListener()
            if self.SpearCrosshair.AttributeListener then self.SpearCrosshair.AttributeListener:Disconnect() end
            if self.SpearCrosshair.Enabled and Utilities.IsKillerTeam() then
                local char = LocalPlayer.Character
                if char then
                    self.SpearCrosshair.AttributeListener = char:GetAttributeChangedSignal("spearmode"):Connect(updateVisibility)
                    updateVisibility()
                end
            end
        end
        createCrosshair()
        setupAttributeListener()
        if not self.SpearCrosshair.RenderConn then
            self.SpearCrosshair.RenderConn = RunService.RenderStepped:Connect(function()
                if self.SpearCrosshair.Frame then
                    self.SpearCrosshair.Frame.Position = UDim2.new(0.5, -20, 0.5, -20)
                end
            end)
        end
        self.SpearCrosshair.TeamListeners = Utilities.SetupTeamListener(function()
            if self.SpearCrosshair.Enabled and Utilities.IsKillerTeam() then
                setupAttributeListener()
            else
                if self.SpearCrosshair.Frame then self.SpearCrosshair.Frame.Visible = false end
                if self.SpearCrosshair.AttributeListener then self.SpearCrosshair.AttributeListener:Disconnect(); self.SpearCrosshair.AttributeListener = nil end
            end
        end)
    else
        if self.SpearCrosshair.Frame then
            local sg = self.SpearCrosshair.Frame.Parent
            if sg then sg:Destroy() end
            self.SpearCrosshair.Frame = nil
        end
        if self.SpearCrosshair.AttributeListener then self.SpearCrosshair.AttributeListener:Disconnect(); self.SpearCrosshair.AttributeListener = nil end
        if self.SpearCrosshair.RenderConn then self.SpearCrosshair.RenderConn:Disconnect(); self.SpearCrosshair.RenderConn = nil end
        for _, conn in ipairs(self.SpearCrosshair.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.SpearCrosshair.TeamListeners = {}
    end
end

function KillerAbilities:ToggleNoSlowdown(state)
    self.NoSlowdown.Enabled = state
    if state then
        local function saveOriginalSpeed()
            local char = LocalPlayer.Character
            if char then
                local hum = Utilities.GetHumanoid(char)
                if hum then self.NoSlowdown.OriginalSpeed = hum.WalkSpeed end
            end
        end
        local function restoreOriginalSpeed()
            local char = LocalPlayer.Character
            if char then
                local hum = Utilities.GetHumanoid(char)
                if hum and self.NoSlowdown.OriginalSpeed then hum.WalkSpeed = self.NoSlowdown.OriginalSpeed end
            end
        end
        local function update()
            if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect() end
            if self.NoSlowdown.Enabled and Utilities.IsKillerTeam() then
                saveOriginalSpeed()
                self.NoSlowdown.Connection = RunService.Heartbeat:Connect(function()
                    if not self.NoSlowdown.Enabled or not Utilities.IsKillerTeam() then return end
                    local char = LocalPlayer.Character
                    if not char then return end
                    local hum = Utilities.GetHumanoid(char)
                    if not hum then return end
                    if hum.WalkSpeed < 16 then
                        hum.WalkSpeed = self.NoSlowdown.OriginalSpeed or 16
                    elseif hum.WalkSpeed > (self.NoSlowdown.OriginalSpeed or 16) then
                        self.NoSlowdown.OriginalSpeed = hum.WalkSpeed
                    end
                end)
            else
                restoreOriginalSpeed()
            end
        end
        self.NoSlowdown.TeamListeners = Utilities.SetupTeamListener(update)
        update()
    else
        if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect(); self.NoSlowdown.Connection = nil end
        local char = LocalPlayer.Character
        if char then
            local hum = Utilities.GetHumanoid(char)
            if hum and self.NoSlowdown.OriginalSpeed then hum.WalkSpeed = self.NoSlowdown.OriginalSpeed end
        end
        for _, conn in ipairs(self.NoSlowdown.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.NoSlowdown.TeamListeners = {}
    end
end

function KillerAbilities:ToggleThirdPerson(state)
    self.ThirdPerson.Enabled = state
    if state then
        local function updateTP()
            local cam = Workspace.CurrentCamera
            if not cam then return end
            local shouldBeActive = self.ThirdPerson.Enabled and Utilities.IsKillerTeam()
            if shouldBeActive then
                if not self.ThirdPerson.Active then
                    self.ThirdPerson.OriginalCameraType = cam.CameraType
                end
                cam.CameraType = Enum.CameraType.Custom
                local char = LocalPlayer.Character
                if char then
                    local hum = Utilities.GetHumanoid(char)
                    if hum then hum.CameraOffset = self.ThirdPerson.Offset end
                end
                self.ThirdPerson.Active = true
            elseif self.ThirdPerson.Active then
                if self.ThirdPerson.OriginalCameraType then cam.CameraType = self.ThirdPerson.OriginalCameraType; self.ThirdPerson.OriginalCameraType = nil end
                local char = LocalPlayer.Character
                if char then
                    local hum = Utilities.GetHumanoid(char)
                    if hum then hum.CameraOffset = Vector3.zero end
                end
                self.ThirdPerson.Active = false
            end
        end
        local function start()
            if self.ThirdPerson.Connection then self.ThirdPerson.Connection:Disconnect() end
            if self.ThirdPerson.Enabled and Utilities.IsKillerTeam() then
                self.ThirdPerson.Connection = RunService.Heartbeat:Connect(updateTP)
            else
                if self.ThirdPerson.Connection then self.ThirdPerson.Connection:Disconnect(); self.ThirdPerson.Connection = nil end
                local cam = Workspace.CurrentCamera
                if cam and self.ThirdPerson.OriginalCameraType then cam.CameraType = self.ThirdPerson.OriginalCameraType; self.ThirdPerson.OriginalCameraType = nil end
                local char = LocalPlayer.Character
                if char then
                    local hum = Utilities.GetHumanoid(char)
                    if hum then hum.CameraOffset = Vector3.zero end
                end
                self.ThirdPerson.Active = false
            end
        end
        self.ThirdPerson.TeamListeners = Utilities.SetupTeamListener(start)
        start()
    else
        if self.ThirdPerson.Connection then self.ThirdPerson.Connection:Disconnect(); self.ThirdPerson.Connection = nil end
        local cam = Workspace.CurrentCamera
        if cam and self.ThirdPerson.OriginalCameraType then cam.CameraType = self.ThirdPerson.OriginalCameraType; self.ThirdPerson.OriginalCameraType = nil end
        local char = LocalPlayer.Character
        if char then
            local hum = Utilities.GetHumanoid(char)
            if hum then hum.CameraOffset = Vector3.zero end
        end
        self.ThirdPerson.Active = false
        for _, conn in ipairs(self.ThirdPerson.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.ThirdPerson.TeamListeners = {}
    end
end

function KillerAbilities:ToggleAntiBlind(state)
    self.AntiBlind.Enabled = state
    if state then
        local function findBlindRemotes()
            local remotes = {}
            local function search(folder)
                if not folder then return end
                for _, c in ipairs(folder:GetDescendants()) do
                    if c:IsA("RemoteEvent") then
                        local n = c.Name:lower()
                        if n:find("blind") or n:find("flash") or n:find("gotblinded") or n:find("blinded") then
                            table.insert(remotes, c)
                        end
                    end
                end
            end
            search(ReplicatedStorage:FindFirstChild("Remotes"))
            search(ReplicatedStorage:FindFirstChild("Events"))
            for _, c in ipairs(ReplicatedStorage:GetDescendants()) do
                if c:IsA("RemoteEvent") then
                    local n = c.Name:lower()
                    if n:find("blind") or n:find("flash") then table.insert(remotes, c) end
                end
            end
            return remotes
        end
        local function setupHook()
            if self.AntiBlind.Hooked then return true end
            local blindRemotes = findBlindRemotes()
            local ok = Utilities.AddNamecallHook(self.AntiBlind.HookId, function(remoteSelf, method, ...)
                if method == "FireServer" and self.AntiBlind.Enabled and Utilities.IsKillerTeam() then
                    for _, br in ipairs(blindRemotes) do
                        if remoteSelf == br then return true, nil end
                    end
                    local name = tostring(remoteSelf):lower()
                    if name:find("blind") or name:find("flash") or name:find("gotblinded") or name:find("blinded") then
                        return true, nil
                    end
                end
                return false
            end)
            if ok then
                self.AntiBlind.Hooked = true
                return true
            end
            return false
        end
        local function removeHook()
            if self.AntiBlind.Hooked then
                Utilities.RemoveNamecallHook(self.AntiBlind.HookId)
                self.AntiBlind.Hooked = false
            end
        end
        local function update()
            if self.AntiBlind.Enabled and Utilities.IsKillerTeam() then
                if not setupHook() then
                    task.spawn(function()
                        for i = 1,5 do
                            task.wait(1)
                            if self.AntiBlind.Enabled and Utilities.IsKillerTeam() and not self.AntiBlind.Hooked then
                                if setupHook() then break end
                            end
                        end
                    end)
                end
            else
                removeHook()
            end
        end
        Utilities.DisconnectConnections(self.AntiBlind.TeamListeners)
        self.AntiBlind.TeamListeners = Utilities.SetupTeamListener(update)
        update()
    else
        if self.AntiBlind.Hooked then
            Utilities.RemoveNamecallHook(self.AntiBlind.HookId)
            self.AntiBlind.Hooked = false
        end
        for _, conn in ipairs(self.AntiBlind.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.AntiBlind.TeamListeners = {}
    end
end

function KillerAbilities:ToggleNoPalletStun(state)
    self.NoPalletStun.Enabled = state
    Utilities.DisconnectConnections(self.NoPalletStun.TeamListeners)
    self.NoPalletStun.TeamListeners = {}
    local function getRemotes()
        local stun = Utilities.FindByPath(ReplicatedStorage, "Remotes/Pallet/Jason/Stun")
        local stunOver = Utilities.FindByPath(ReplicatedStorage, "Remotes/Pallet/Jason/Stunover")
        return stun, stunOver
    end
    local function callStunOver()
        local _, stunOver = getRemotes()
        if stunOver then pcall(stunOver.FireServer, stunOver) end
    end
    local function setupHook()
        local stunRemote = getRemotes()
        if stunRemote then self.NoPalletStun.Remote = stunRemote end
        if self.NoPalletStun.Hooked then return true end
        if not self.NoPalletStun.Remote then return false end
        local ok = Utilities.AddNamecallHook(self.NoPalletStun.HookId, function(remoteSelf, method, ...)
            if remoteSelf == self.NoPalletStun.Remote and method == "FireServer" and self.NoPalletStun.Enabled and Utilities.IsKillerTeam() then
                local res = Utilities.CallOriginalNamecall(remoteSelf, ...)
                task.spawn(callStunOver)
                return true, res
            end
            return false
        end)
        if ok then
            self.NoPalletStun.Hooked = true
            return true
        end
        return false
    end
    local function removeHook()
        if self.NoPalletStun.Hooked then
            Utilities.RemoveNamecallHook(self.NoPalletStun.HookId)
            self.NoPalletStun.Hooked = false
        end
    end
    local function update()
        if self.NoPalletStun.Enabled and Utilities.IsKillerTeam() then
            if not setupHook() then
                task.spawn(function()
                    for i = 1,5 do
                        task.wait(1)
                        if self.NoPalletStun.Enabled and Utilities.IsKillerTeam() and not self.NoPalletStun.Hooked then
                            if setupHook() then break end
                        end
                    end
                end)
            end
        else
            removeHook()
        end
    end
    if state then
        update()
        self.NoPalletStun.TeamListeners = Utilities.SetupTeamListener(update)
    else
        removeHook()
    end
end

function KillerAbilities:ToggleBeatGame(state)
    self.BeatGame.Enabled = state
    Utilities.DisconnectConnections(self.BeatGame.TeamListeners)
    self.BeatGame.TeamListeners = {}
    if state then
        local function GetHealthPercent(hum) if not hum or hum.MaxHealth <= 0 then return 0 end; return hum.Health/hum.MaxHealth end
        local function IsPlayerAlive(hum) return GetHealthPercent(hum) > 0.25 end
        local function IsSurvivor(p) if not p or not p.Team then return false end; local n = p.Team.Name:lower(); return n:find("survivor") or n == "survivors" or n == "survivor" end
        local function IsPlayerOnHook(p)
            if not p or not p.Character then return false end
            local c = p.Character
            local h = Utilities.GetHumanoid(c)
            if h then
                for _, tr in ipairs(h:GetPlayingAnimationTracks()) do
                    if tr.Animation and tr.Animation.AnimationId:lower():find("hook") then return true end
                end
            end
            if c:GetAttribute("IsOnHook") or c:GetAttribute("IsTrapped") then return true end
            return false
        end
        local function setBeatGameCollide(char)
            if not char then return end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if self.BeatGame.OriginalCollide[part] == nil then
                        self.BeatGame.OriginalCollide[part] = part.CanCollide
                    end
                    part.CanCollide = false
                end
            end
        end
        local function restoreBeatGameCollide()
            for part, canCollide in pairs(self.BeatGame.OriginalCollide) do
                if part and part.Parent then pcall(function() part.CanCollide = canCollide end) end
            end
            self.BeatGame.OriginalCollide = {}
        end
        local function updateBeatGame()
            if not self.BeatGame.Enabled or not Utilities.IsKillerTeam() then
                self.BeatGame.Target = nil
                restoreBeatGameCollide()
                return
            end
            local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
            if not root then return end
            local needNewTarget = true
            if self.BeatGame.Target and self.BeatGame.Target.Character then
                local tr = Utilities.GetCharacterRoot(self.BeatGame.Target.Character)
                local th = Utilities.GetHumanoid(self.BeatGame.Target.Character)
                if tr and th and IsPlayerAlive(th) and IsSurvivor(self.BeatGame.Target) and not IsPlayerOnHook(self.BeatGame.Target) then
                    needNewTarget = false
                else
                    self.BeatGame.Target = nil
                end
            end
            if needNewTarget then
                local survivors = {}
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer and IsSurvivor(p) and p.Character then
                        local pr = Utilities.GetCharacterRoot(p.Character)
                        local ph = Utilities.GetHumanoid(p.Character)
                        if pr and ph and IsPlayerAlive(ph) and not IsPlayerOnHook(p) then
                            table.insert(survivors, p)
                        end
                    end
                end
                if #survivors > 0 then
                    local best, bestDist = nil, math.huge
                    for _, p in ipairs(survivors) do
                        local pr = Utilities.GetCharacterRoot(p.Character)
                        local d = (pr.Position - root.Position).Magnitude
                        if d < bestDist then bestDist = d; best = p end
                    end
                    self.BeatGame.Target = best
                else
                    self.BeatGame.Target = nil
                    return
                end
            end
            if not self.BeatGame.Target or not self.BeatGame.Target.Character then return end
            local tarRoot = Utilities.GetCharacterRoot(self.BeatGame.Target.Character)
            local tarHum = Utilities.GetHumanoid(self.BeatGame.Target.Character)
            if not tarRoot or not tarHum or not IsPlayerAlive(tarHum) or IsPlayerOnHook(self.BeatGame.Target) then
                self.BeatGame.Target = nil
                return
            end
            local char = LocalPlayer.Character
            if char then setBeatGameCollide(char) end
            local direction = (root.Position - tarRoot.Position).Unit
            local offsetPos = tarRoot.Position + direction * 3 + Vector3.new(0,1,0)
            root.CFrame = CFrame.new(offsetPos, tarRoot.Position)
            local basicAttack = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Attacks") and ReplicatedStorage.Remotes.Attacks:FindFirstChild("BasicAttack")
            if basicAttack then pcall(basicAttack.FireServer, basicAttack, false) end
        end
        local function start()
            if self.BeatGame.Connection then self.BeatGame.Connection:Disconnect() end
            if self.BeatGame.Enabled and Utilities.IsKillerTeam() then
                self.BeatGame.Connection = RunService.Heartbeat:Connect(updateBeatGame)
            else
                if self.BeatGame.Connection then self.BeatGame.Connection:Disconnect(); self.BeatGame.Connection = nil end
                self.BeatGame.Target = nil
                restoreBeatGameCollide()
            end
        end
        self.BeatGame.TeamListeners = Utilities.SetupTeamListener(start)
        start()
    else
        if self.BeatGame.Connection then self.BeatGame.Connection:Disconnect(); self.BeatGame.Connection = nil end
        self.BeatGame.Target = nil
        for part, canCollide in pairs(self.BeatGame.OriginalCollide) do
            if part and part.Parent then pcall(function() part.CanCollide = canCollide end) end
        end
        self.BeatGame.OriginalCollide = {}
        for _, conn in ipairs(self.BeatGame.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.BeatGame.TeamListeners = {}
    end
end

function KillerAbilities:ToggleUseFakeSaw(state)
    self.UseFakeSaw.Enabled = state
    Utilities.DisconnectConnections(self.UseFakeSaw.TeamListeners)
    self.UseFakeSaw.TeamListeners = {}
    if state then
        local function getRemote()
            return Utilities.FindByPath(ReplicatedStorage, "Remotes/Killers/Masked/alexattack")
        end
        local function execute()
            if not self.UseFakeSaw.Enabled or not Utilities.IsKillerTeam() then return end
            local ev = getRemote()
            if ev then pcall(ev.FireServer, ev) end
        end
        local function start()
            if self.UseFakeSaw.Connection then self.UseFakeSaw.Connection:Disconnect(); self.UseFakeSaw.Connection = nil end
            if self.UseFakeSaw.Enabled and Utilities.IsKillerTeam() then
                self.UseFakeSaw.LastFire = 0
                self.UseFakeSaw.Connection = RunService.Heartbeat:Connect(function()
                    if not (self.UseFakeSaw.Enabled and Utilities.IsKillerTeam()) then return end
                    local now = os.clock()
                    if now - self.UseFakeSaw.LastFire < 35 then return end
                    self.UseFakeSaw.LastFire = now
                    execute()
                end)
            end
        end
        self.UseFakeSaw.TeamListeners = Utilities.SetupTeamListener(start)
        start()
    else
        if self.UseFakeSaw.Connection then self.UseFakeSaw.Connection:Disconnect(); self.UseFakeSaw.Connection = nil end
        for _, conn in ipairs(self.UseFakeSaw.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.UseFakeSaw.TeamListeners = {}
    end
end

function KillerAbilities:ToggleAbysswalkerCorrupt(state)
    self.AbysswalkerCorrupt.Enabled = state
    if state then
        local function fireCorrupt()
            if not self.AbysswalkerCorrupt.Enabled or not Utilities.IsKillerTeam() then return end
            local ev = Utilities.FindByPath(ReplicatedStorage, "Remotes/Killers/Abysswalker/corrupt")
            if ev then pcall(function() ev:FireServer() end) end
        end
        local function setupKeybind()
            if self.AbysswalkerCorrupt.InputConn then self.AbysswalkerCorrupt.InputConn:Disconnect() end
            if self.AbysswalkerCorrupt.Enabled and Utilities.IsKillerTeam() then
                self.AbysswalkerCorrupt.InputConn = UserInputService.InputBegan:Connect(function(input, gp)
                    if not gp and input.KeyCode == Enum.KeyCode.Q then fireCorrupt() end
                end)
            end
        end
        self.AbysswalkerCorrupt.TeamListeners = Utilities.SetupTeamListener(setupKeybind)
        setupKeybind()
    else
        if self.AbysswalkerCorrupt.InputConn then self.AbysswalkerCorrupt.InputConn:Disconnect(); self.AbysswalkerCorrupt.InputConn = nil end
        for _, conn in ipairs(self.AbysswalkerCorrupt.TeamListeners) do pcall(conn.Disconnect, conn) end
        self.AbysswalkerCorrupt.TeamListeners = {}
    end
end

function KillerAbilities:ToggleAutoAttack(state)
    self.AutoAttack.Enabled = state
    task.spawn(function()
        while self.AutoAttack.Enabled do
            if Utilities.IsKillerTeam() then
                local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
                if root then
                    for _, player in ipairs(Players:GetPlayers()) do
                        if player ~= LocalPlayer and player.Character then
                            local tRoot = Utilities.GetCharacterRoot(player.Character)
                            if tRoot and (tRoot.Position - root.Position).Magnitude <= self.AutoAttack.Range then
                                local basicAttack = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Attacks") and ReplicatedStorage.Remotes.Attacks:FindFirstChild("BasicAttack")
                                if basicAttack then pcall(basicAttack.FireServer, basicAttack, false) end
                                break
                            end
                        end
                    end
                end
            end
            task.wait(0.2)
        end
    end)
end

function KillerAbilities:ToggleAutoHook(state)
    self.AutoHook.Enabled = state
    task.spawn(function()
        while self.AutoHook.Enabled do
            if Utilities.IsKillerTeam() then
                local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
                if root then
                    local downed = nil
                    for _, player in ipairs(Players:GetPlayers()) do
                        if player ~= LocalPlayer and player.Character then
                            local hum = Utilities.GetHumanoid(player.Character)
                            if hum and hum.Health <= hum.MaxHealth * 0.25 then
                                downed = player
                                break
                            end
                        end
                    end
                    if downed and downed.Character then
                        local tRoot = Utilities.GetCharacterRoot(downed.Character)
                        if tRoot then
                            root.CFrame = CFrame.new(tRoot.Position + Vector3.new(0,3,0), tRoot.Position)
                            for i = 1, 10 do
                                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                                task.wait(0.05)
                                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
                                task.wait(0.05)
                            end
                        end
                    end
                end
            end
            task.wait(0.5)
        end
    end)
end

function KillerAbilities:ToggleKillAll(state)
    self.KillAll.Enabled = state
    if state then
        if self.KillAll.Thread then coroutine.close(self.KillAll.Thread) end
        self.KillAll.Thread = coroutine.create(function()
            local remote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Attacks") and ReplicatedStorage.Remotes.Attacks:FindFirstChild("BasicAttack")
            local startCFrame = nil
            while self.KillAll.Enabled do
                task.wait(0.2)
                local char = LocalPlayer.Character
                local root = Utilities.GetCharacterRoot(char)
                if not root then continue end
                if not startCFrame then startCFrame = root.CFrame end
                local targets = {}
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and plr.Character then
                        local tr = Utilities.GetCharacterRoot(plr.Character)
                        local hm = Utilities.GetHumanoid(plr.Character)
                        if tr and hm and hm.Health > 20 then
                            table.insert(targets, {root = tr, humanoid = hm})
                        end
                    end
                end
                for _, entry in ipairs(targets) do
                    if not self.KillAll.Enabled then break end
                    if entry.humanoid.Health > 20 then
                        pcall(function()
                            root.CFrame = entry.root.CFrame * CFrame.new(0,0,2)
                            if remote then remote:FireServer() end
                        end)
                        task.wait(0.15)
                    end
                end
                local allLow = true
                for _, entry in ipairs(targets) do if entry.humanoid.Health > 20 then allLow = false; break end end
                if allLow and startCFrame then root.CFrame = startCFrame; task.wait(1) end
            end
        end)
        coroutine.resume(self.KillAll.Thread)
    else
        if self.KillAll.Thread then coroutine.close(self.KillAll.Thread); self.KillAll.Thread = nil end
    end
end

function KillerAbilities:ToggleRemovePallet(state)
    self.RemovePallet.Enabled = state
    if state then
        if self.RemovePallet.Thread then coroutine.close(self.RemovePallet.Thread) end
        self.RemovePallet.Thread = coroutine.create(function()
            while self.RemovePallet.Enabled do
                for _, desc in ipairs(Workspace:GetDescendants()) do
                    if Utilities.IsPalletModel(desc) then
                        pcall(function() desc:Destroy() end)
                    end
                end
                task.wait(1)
            end
        end)
        coroutine.resume(self.RemovePallet.Thread)
    else
        if self.RemovePallet.Thread then coroutine.close(self.RemovePallet.Thread); self.RemovePallet.Thread = nil end
    end
end

function KillerAbilities:ActivateMaskPower(maskName)
    if not Utilities.IsKillerTeam() then return false end
    local rem = Utilities.FindByPath(ReplicatedStorage, "Remotes/Killers/Masked/Activatepower")
    if not rem then return false end
    return pcall(function()
        rem:FireServer(maskName)
    end)
end

function KillerAbilities:Cleanup()
    if self.SpearCrosshair.Frame then self.SpearCrosshair.Frame.Parent:Destroy(); self.SpearCrosshair.Frame = nil end
    if self.SpearCrosshair.AttributeListener then self.SpearCrosshair.AttributeListener:Disconnect(); self.SpearCrosshair.AttributeListener = nil end
    if self.SpearCrosshair.RenderConn then self.SpearCrosshair.RenderConn:Disconnect(); self.SpearCrosshair.RenderConn = nil end
    if self.NoSlowdown.Connection then self.NoSlowdown.Connection:Disconnect(); self.NoSlowdown.Connection = nil end
    if self.ThirdPerson.Connection then self.ThirdPerson.Connection:Disconnect(); self.ThirdPerson.Connection = nil end
    if self.AntiBlind.Hooked then
        Utilities.RemoveNamecallHook(self.AntiBlind.HookId)
        self.AntiBlind.Hooked = false
    end
    if self.NoPalletStun.Hooked then
        Utilities.RemoveNamecallHook(self.NoPalletStun.HookId)
        self.NoPalletStun.Hooked = false
    end
    if self.BeatGame.Connection then self.BeatGame.Connection:Disconnect(); self.BeatGame.Connection = nil end
    for part, canCollide in pairs(self.BeatGame.OriginalCollide) do
        if part and part.Parent then pcall(function() part.CanCollide = canCollide end) end
    end
    self.BeatGame.OriginalCollide = {}
    if self.UseFakeSaw.Connection then self.UseFakeSaw.Connection:Disconnect(); self.UseFakeSaw.Connection = nil end
    if self.AbysswalkerCorrupt.InputConn then self.AbysswalkerCorrupt.InputConn:Disconnect(); self.AbysswalkerCorrupt.InputConn = nil end
    self.AutoAttack.Enabled = false
    self.AutoHook.Enabled = false
    self.KillAll.Enabled = false
    self.RemovePallet.Enabled = false
    if self.KillAll.Thread then coroutine.close(self.KillAll.Thread); self.KillAll.Thread = nil end
    if self.RemovePallet.Thread then coroutine.close(self.RemovePallet.Thread); self.RemovePallet.Thread = nil end
    for _, list in ipairs({self.SpearCrosshair.TeamListeners, self.NoSlowdown.TeamListeners, self.ThirdPerson.TeamListeners, self.AntiBlind.TeamListeners, self.NoPalletStun.TeamListeners, self.BeatGame.TeamListeners, self.UseFakeSaw.TeamListeners, self.AbysswalkerCorrupt.TeamListeners}) do
        for _, conn in ipairs(list) do pcall(conn.Disconnect, conn) end
    end
end

local VisualEffects = {}
VisualEffects.__index = VisualEffects

function VisualEffects.new()
    local self = setmetatable({}, VisualEffects)
    self.Crosshair = {Enabled = Config.Visual.Crosshair.Enabled, Gui = nil}
    self.Aspect43 = {Enabled = Config.Visual.Aspect43.Enabled, Connection = nil}
    self.ChinaHat = {Enabled = Config.Visual.ChinaHat.Enabled, Part = nil, Weld = nil, Conn = nil, CharConn = nil}
    self.ChamsSelf = {Enabled = Config.Visual.ChamsSelf.Enabled}
    self.ChamsOthers = {Enabled = Config.Visual.ChamsOthers.Enabled}
    self.WorldTint = {
        Enabled = Config.Visual.WorldTint.Enabled,
        Red = Config.Visual.WorldTint.Red,
        Green = Config.Visual.WorldTint.Green,
        Blue = Config.Visual.WorldTint.Blue,
        Brightness = Config.Visual.WorldTint.Brightness,
        CC = nil,
        LightingConn = nil
    }
    self.Fullbright = {Enabled = Config.Visual.Fullbright.Enabled}
    self.NoShadow = {Enabled = Config.Visual.NoShadow.Enabled}
    self.Connections = {}
    self.ChamsConnections = {}
    self.ChamsOriginals = {}
    self.BackgroundLoopRunning = false
    self.LightingOriginals = {
        Brightness = Lighting.Brightness,
        ClockTime = Lighting.ClockTime,
        Ambient = Lighting.Ambient,
        GlobalShadows = Lighting.GlobalShadows
    }
    self.ShadowOriginal = {}
    self.FullbrightApplied = false
    self.NoShadowApplied = false
    self.SkinTrail = {
        Enabled = Config.Visual.SkinTrail.Enabled,
        Color = Config.Visual.SkinTrail.Color,
        Lifetime = Config.Visual.SkinTrail.Lifetime,
        Trails = {},
        Connections = {}
    }
    return self
end

function VisualEffects:ToggleSkinTrail(state)
    self.SkinTrail.Enabled = state
    if state then
        self:ApplySkinTrail()
        if not self.SkinTrail.Connections._charAdded then
            local conn = LocalPlayer.CharacterAdded:Connect(function()
                task.wait(0.5)
                if self.SkinTrail.Enabled then self:ApplySkinTrail() end
            end)
            table.insert(self.SkinTrail.Connections, conn)
            self.SkinTrail.Connections._charAdded = conn
        end
    else
        self:RemoveSkinTrail()
        for _, conn in ipairs(self.SkinTrail.Connections) do pcall(conn.Disconnect, conn) end
        self.SkinTrail.Connections = {}
    end
end

function VisualEffects:ApplySkinTrail()
    self:RemoveSkinTrail()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = Utilities.GetCharacterRoot(char)
    if not hrp then return end
    for _, v in pairs(char:GetChildren()) do
        if v:IsA("BasePart") and v ~= hrp then
            local trail = Instance.new("Trail")
            trail.Name = "SkinTrail"
            trail.Texture = "rbxassetid://1390780157"
            trail.Parent = v
            local p1 = Instance.new("Attachment", v)
            p1.Name = "SkinPointer1"
            local p2 = Instance.new("Attachment", hrp)
            p2.Name = "SkinPointer2"
            trail.Attachment0 = p1
            trail.Attachment1 = p2
            trail.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, self.SkinTrail.Color),
                ColorSequenceKeypoint.new(1, self.SkinTrail.Color)
            })
            trail.Lifetime = self.SkinTrail.Lifetime
            table.insert(self.SkinTrail.Trails, {trail = trail, p1 = p1, p2 = p2})
        end
    end
end

function VisualEffects:RemoveSkinTrail()
    for _, data in ipairs(self.SkinTrail.Trails) do
        if data.trail then data.trail:Destroy() end
        if data.p1 then data.p1:Destroy() end
        if data.p2 then data.p2:Destroy() end
    end
    self.SkinTrail.Trails = {}
    local char = LocalPlayer.Character
    if char then
        for _, obj in ipairs(char:GetDescendants()) do
            if obj.Name == "SkinPointer1" or obj.Name == "SkinPointer2" or (obj:IsA("Trail") and obj.Name == "SkinTrail") then
                obj:Destroy()
            end
        end
    end
end

function VisualEffects:UpdateSkinTrail()
    if not self.SkinTrail.Enabled then return end
    for _, data in ipairs(self.SkinTrail.Trails) do
        if data.trail then
            data.trail.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, self.SkinTrail.Color),
                ColorSequenceKeypoint.new(1, self.SkinTrail.Color)
            })
            data.trail.Lifetime = self.SkinTrail.Lifetime
        end
    end
end

function VisualEffects:SetSkinTrailColor(color)
    self.SkinTrail.Color = color
    Config.Visual.SkinTrail.Color = color
    self:UpdateSkinTrail()
end

function VisualEffects:SetSkinTrailLifetime(life)
    self.SkinTrail.Lifetime = life
    Config.Visual.SkinTrail.Lifetime = life
    self:UpdateSkinTrail()
end

function VisualEffects:IsChamsEnabledForPlayer(player)
    if player == LocalPlayer then
        return self.ChamsSelf.Enabled
    else
        return self.ChamsOthers.Enabled
    end
end

function VisualEffects:ApplyChamsToPlayer(pl, state)
    if not pl or not pl.Character then return end
    for _, part in ipairs(pl.Character:GetDescendants()) do
        if part:IsA("BasePart") and part.Name ~= "ChinaHat" then
            if state then
                if self.ChamsOriginals[part] == nil then
                    self.ChamsOriginals[part] = {Material = part.Material, Color = part.Color}
                end
                part.Material = Enum.Material.ForceField
                part.Color = Color3.fromRGB(255,0,255)
            else
                local orig = self.ChamsOriginals[part]
                if orig then
                    part.Material = orig.Material
                    part.Color = orig.Color
                    self.ChamsOriginals[part] = nil
                else
                    part.Material = Enum.Material.Plastic
                    part.Color = Color3.new(1,1,1)
                end
            end
        end
    end
end

function VisualEffects:RestoreAllChams()
    for part, orig in pairs(self.ChamsOriginals) do
        if part and part.Parent then
            pcall(function()
                part.Material = orig.Material
                part.Color = orig.Color
            end)
        end
    end
    self.ChamsOriginals = {}
end

function VisualEffects:UpdateChams()
    for _, conn in ipairs(self.ChamsConnections) do pcall(function() conn:Disconnect() end) end
    self.ChamsConnections = {}
    self:RestoreAllChams()
    if not self.ChamsSelf.Enabled and not self.ChamsOthers.Enabled then return end
    local function applyToCharacter(player, character)
        if not character or not character.Parent then return end
        if not self:IsChamsEnabledForPlayer(player) then return end
        self:ApplyChamsToPlayer(player, true)
        local descConn = character.DescendantAdded:Connect(function(part)
            if part:IsA("BasePart") and part.Name ~= "ChinaHat" then
                if self:IsChamsEnabledForPlayer(player) then
                    if self.ChamsOriginals[part] == nil then
                        self.ChamsOriginals[part] = {Material = part.Material, Color = part.Color}
                    end
                    part.Material = Enum.Material.ForceField
                    part.Color = Color3.fromRGB(255,0,255)
                end
            end
        end)
        table.insert(self.ChamsConnections, descConn)
    end
    local function setupPlayer(player)
        local charConn = player.CharacterAdded:Connect(function(character)
            task.wait(0.3)
            if self:IsChamsEnabledForPlayer(player) then
                applyToCharacter(player, character)
            end
        end)
        table.insert(self.ChamsConnections, charConn)
        if player.Character then
            applyToCharacter(player, player.Character)
        end
    end
    for _, pl in ipairs(Players:GetPlayers()) do setupPlayer(pl) end
    local playerAddedConn = Players.PlayerAdded:Connect(setupPlayer)
    table.insert(self.ChamsConnections, playerAddedConn)
    local playerRemovingConn = Players.PlayerRemoving:Connect(function(player)
        if player.Character then
            self:ApplyChamsToPlayer(player, false)
        end
    end)
    table.insert(self.ChamsConnections, playerRemovingConn)
end

function VisualEffects:ToggleChamsSelf(state)
    self.ChamsSelf.Enabled = state
    self:UpdateChams()
end

function VisualEffects:ToggleChamsOthers(state)
    self.ChamsOthers.Enabled = state
    self:UpdateChams()
end

function VisualEffects:ToggleCrosshair(state)
    self.Crosshair.Enabled = state
    if state then
        if self.Crosshair.Gui then self.Crosshair.Gui:Destroy() end
        local sg = Instance.new("ScreenGui")
        sg.Name = "CrosshairGUI"
        sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
        sg.ResetOnSpawn = false
        local frame = Instance.new("Frame")
        frame.Size = UDim2.new(0,8,0,8)
        frame.Position = UDim2.new(0.5,-4,0.5,-4)
        frame.BackgroundColor3 = Color3.fromRGB(255,0,0)
        frame.BorderSizePixel = 0
        frame.BackgroundTransparency = 0.3
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1,0)
        corner.Parent = frame
        frame.Parent = sg
        self.Crosshair.Gui = sg
    else
        if self.Crosshair.Gui then self.Crosshair.Gui:Destroy(); self.Crosshair.Gui = nil end
    end
end

function VisualEffects:ToggleAspect43(state)
    self.Aspect43.Enabled = state
    if self.Aspect43.Connection then
        self.Aspect43.Connection:Disconnect()
        self.Aspect43.Connection = nil
    end
    if state then
        self.Aspect43.Connection = RunService.RenderStepped:Connect(function()
            if not self.Aspect43.Enabled then return end
            local c = Workspace.CurrentCamera
            c.CFrame = c.CFrame * CFrame.new(0,0,0,1,0,0,0,0.65,0,0,0,1)
        end)
    else
        if self.Aspect43.Connection then self.Aspect43.Connection:Disconnect(); self.Aspect43.Connection = nil end
    end
end

function VisualEffects:ToggleChinaHat(state)
    self.ChinaHat.Enabled = state
    if state then
        local function create()
            if self.ChinaHat.Part then self.ChinaHat.Part:Destroy() end
            if self.ChinaHat.Conn then self.ChinaHat.Conn:Disconnect() end
            local char = LocalPlayer.Character
            if not char then return end
            local head = char:FindFirstChild("Head")
            if not head then return end
            local part = Instance.new("Part")
            part.Name = "ChinaHat"
            part.Size = Vector3.new(2,0.25,2)
            part.CanCollide = false
            part.Anchored = false
            part.Material = Enum.Material.ForceField
            part.Color = Color3.fromRGB(255,0,255)
            local mesh = Instance.new("SpecialMesh")
            mesh.MeshId = "rbxassetid://84530303562911"
            mesh.TextureId = "rbxassetid://89342168321397"
            mesh.MeshType = Enum.MeshType.FileMesh
            mesh.Parent = part
            local weld = Instance.new("Weld")
            weld.Part0 = head
            weld.Part1 = part
            weld.C0 = CFrame.new(0,0.35,0)
            weld.Parent = part
            self.ChinaHat.Weld = weld
            part.Parent = char
            self.ChinaHat.Part = part
            local angle = 0
            self.ChinaHat.Conn = RunService.RenderStepped:Connect(function()
                if self.ChinaHat.Part and self.ChinaHat.Part.Parent then
                    angle = (angle + 3) % 360
                    weld.C0 = CFrame.new(0,0.35,0) * CFrame.Angles(0, math.rad(angle), 0)
                end
            end)
        end
        create()
        if self.ChinaHat.CharConn then self.ChinaHat.CharConn:Disconnect() end
        self.ChinaHat.CharConn = LocalPlayer.CharacterAdded:Connect(function()
            if self.ChinaHat.Enabled then
                task.wait(0.2)
                create()
            end
        end)
    else
        if self.ChinaHat.Conn then self.ChinaHat.Conn:Disconnect(); self.ChinaHat.Conn = nil end
        if self.ChinaHat.Part then self.ChinaHat.Part:Destroy(); self.ChinaHat.Part = nil end
        if self.ChinaHat.CharConn then self.ChinaHat.CharConn:Disconnect(); self.ChinaHat.CharConn = nil end
    end
end

function VisualEffects:ToggleWorldTint(state)
    self.WorldTint.Enabled = state
    if state then
        if not self.WorldTint.LightingConn then
            self.WorldTint.LightingConn = Lighting:GetPropertyChangedSignal("Brightness"):Connect(function()
                if self.WorldTint.Enabled then self:UpdateTint() end
            end)
        end
        self:UpdateTint()
    else
        if self.WorldTint.LightingConn then
            self.WorldTint.LightingConn:Disconnect()
            self.WorldTint.LightingConn = nil
        end
        if self.WorldTint.CC then
            self.WorldTint.CC:Destroy()
            self.WorldTint.CC = nil
        end
    end
end

function VisualEffects:UpdateTint()
    if self.WorldTint.Enabled then
        if not self.WorldTint.CC or self.WorldTint.CC.Parent ~= Lighting then
            self.WorldTint.CC = Instance.new("ColorCorrectionEffect")
            self.WorldTint.CC.Parent = Lighting
        end
        self.WorldTint.CC.Enabled = true
        local r = math.min(self.WorldTint.Red / 255 * self.WorldTint.Brightness, 1)
        local g = math.min(self.WorldTint.Green / 255 * self.WorldTint.Brightness, 1)
        local b = math.min(self.WorldTint.Blue / 255 * self.WorldTint.Brightness, 1)
        self.WorldTint.CC.TintColor = Color3.new(r,g,b)
    else
        if self.WorldTint.CC then
            self.WorldTint.CC:Destroy()
            self.WorldTint.CC = nil
        end
    end
end

function VisualEffects:SetTintParams(r, g, b, bright)
    self.WorldTint.Red = r or self.WorldTint.Red
    self.WorldTint.Green = g or self.WorldTint.Green
    self.WorldTint.Blue = b or self.WorldTint.Blue
    self.WorldTint.Brightness = bright or self.WorldTint.Brightness
    self:UpdateTint()
end

function VisualEffects:ApplyFullbright()
    if self.FullbrightApplied then return end
    self.LightingOriginals.Brightness = Lighting.Brightness
    self.LightingOriginals.ClockTime = Lighting.ClockTime
    self.LightingOriginals.Ambient = Lighting.Ambient
    Lighting.Brightness = 2
    Lighting.ClockTime = 14
    Lighting.Ambient = Color3.fromRGB(255,255,255)
    self.FullbrightApplied = true
end

function VisualEffects:RestoreFullbright()
    if not self.FullbrightApplied then return end
    Lighting.Brightness = self.LightingOriginals.Brightness
    Lighting.ClockTime = self.LightingOriginals.ClockTime
    Lighting.Ambient = self.LightingOriginals.Ambient
    self.FullbrightApplied = false
end

function VisualEffects:ApplyNoShadow()
    if self.NoShadowApplied then return end
    self.LightingOriginals.GlobalShadows = Lighting.GlobalShadows
    Lighting.GlobalShadows = false
    self.ShadowOriginal = {}
    for _, l in ipairs(Lighting:GetDescendants()) do
        if l:IsA("Light") then
            self.ShadowOriginal[l] = l.Shadows
            l.Shadows = false
        end
    end
    self.NoShadowApplied = true
end

function VisualEffects:RestoreNoShadow()
    if not self.NoShadowApplied then return end
    Lighting.GlobalShadows = self.LightingOriginals.GlobalShadows
    for l, shadows in pairs(self.ShadowOriginal) do
        if l and l.Parent then pcall(function() l.Shadows = shadows end) end
    end
    self.ShadowOriginal = {}
    self.NoShadowApplied = false
end

function VisualEffects:ToggleFullbright(state)
    self.Fullbright.Enabled = state
    if state then self:ApplyFullbright() else self:RestoreFullbright() end
end

function VisualEffects:ToggleNoShadow(state)
    self.NoShadow.Enabled = state
    if state then self:ApplyNoShadow() else self:RestoreNoShadow() end
end

function VisualEffects:StartBackgroundLoops()
    if self.BackgroundLoopRunning then return end
    self.BackgroundLoopRunning = true
    task.spawn(function()
        while self.BackgroundLoopRunning do
            if self.Fullbright.Enabled then
                if not self.FullbrightApplied then self:ApplyFullbright() end
                Lighting.Brightness = 2
                Lighting.ClockTime = 14
                Lighting.Ambient = Color3.fromRGB(255,255,255)
            elseif self.FullbrightApplied then
                self:RestoreFullbright()
            end
            if self.NoShadow.Enabled then
                if not self.NoShadowApplied then self:ApplyNoShadow() end
                for _, l in ipairs(Lighting:GetDescendants()) do
                    if l:IsA("Light") and l.Shadows then
                        if self.ShadowOriginal[l] == nil then self.ShadowOriginal[l] = l.Shadows end
                        l.Shadows = false
                    end
                end
            elseif self.NoShadowApplied then
                self:RestoreNoShadow()
            end
            task.wait(2)
        end
    end)
end

function VisualEffects:Cleanup()
    self.BackgroundLoopRunning = false
    self.Fullbright.Enabled = false
    self.NoShadow.Enabled = false
    self:RestoreFullbright()
    self:RestoreNoShadow()
    if self.Crosshair.Gui then self.Crosshair.Gui:Destroy(); self.Crosshair.Gui = nil end
    if self.Aspect43.Connection then self.Aspect43.Connection:Disconnect(); self.Aspect43.Connection = nil end
    if self.ChinaHat.Conn then self.ChinaHat.Conn:Disconnect(); self.ChinaHat.Conn = nil end
    if self.ChinaHat.Part then self.ChinaHat.Part:Destroy(); self.ChinaHat.Part = nil end
    if self.ChinaHat.CharConn then self.ChinaHat.CharConn:Disconnect(); self.ChinaHat.CharConn = nil end
    if self.WorldTint.CC then self.WorldTint.CC:Destroy(); self.WorldTint.CC = nil end
    if self.WorldTint.LightingConn then self.WorldTint.LightingConn:Disconnect(); self.WorldTint.LightingConn = nil end
    for _, conn in ipairs(self.ChamsConnections) do pcall(conn.Disconnect, conn) end
    self.ChamsConnections = {}
    self:RestoreAllChams()
    self:ToggleSkinTrail(false)
end

local EnvironmentManager = {}
EnvironmentManager.__index = EnvironmentManager

function EnvironmentManager.new()
    local self = setmetatable({}, EnvironmentManager)
    self.Fog = {
        Enabled = false,
        DefaultFogStart = Lighting.FogStart,
        DefaultFogEnd = Lighting.FogEnd,
        DefaultDensity = 0.4,
        DefaultHaze = 0.4,
        Atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    }
    if self.Fog.Atmosphere then
        self.Fog.DefaultDensity = self.Fog.Atmosphere.Density
        self.Fog.DefaultHaze = self.Fog.Atmosphere.Haze
    end
    self.KillerLight = {
        Enabled = false,
        Color = Config.Visual.KillerLight.Color,
        Light = nil,
        Killer = nil,
        Connections = {},
        OriginalLights = {},
        SurvivorTriggerConn = nil,
        RoundConn = nil,
        CharAddedConn = nil
    }
    self.FOV = {
        Enabled = false,
        Value = Config.Visual.FOV.Value,
        Conn = nil,
        OriginalFOV = Camera.FieldOfView
    }
    self:SetupSurvivorTrigger()
    return self
end

function EnvironmentManager:SetupSurvivorTrigger()
    if self.KillerLight.SurvivorTriggerConn then return end
    self.KillerLight.SurvivorTriggerConn = PlayerGui.ChildAdded:Connect(function(child)
        if child:IsA("ScreenGui") then
            local name = child.Name:lower()
            if name:find("survivor") or child:FindFirstChild("Survivor1", true) then
                if self.KillerLight.Enabled then
                    self:RemoveKillerLight()
                    local killer = self:FindKiller()
                    if killer then self:CreateKillerLight(killer) end
                end
            end
        end
    end)
    table.insert(self.KillerLight.Connections, self.KillerLight.SurvivorTriggerConn)
end

function EnvironmentManager:FindKiller()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and Utilities.IsKillerByTeam(p) then
            return p
        end
    end
    return nil
end

function EnvironmentManager:RemoveExistingLights(character)
    if not character then return end
    local lightsToRemove = {}
    for _, obj in ipairs(character:GetDescendants()) do
        if obj:IsA("SpotLight") and obj.Name ~= "CustomKillerlight" then
            table.insert(lightsToRemove, obj)
        end
    end
    if not self.KillerLight.OriginalLights[character] then
        self.KillerLight.OriginalLights[character] = {}
    end
    for _, light in ipairs(lightsToRemove) do
        table.insert(self.KillerLight.OriginalLights[character], {light = light, enabled = light.Enabled})
        light.Enabled = false
    end
end

function EnvironmentManager:RestoreOriginalLights(character)
    if not character then return end
    local lights = self.KillerLight.OriginalLights[character]
    if lights then
        for _, data in ipairs(lights) do
            local light = data.light
            if light and light.Parent then
                pcall(function() light.Enabled = data.enabled end)
            end
        end
        self.KillerLight.OriginalLights[character] = nil
    end
end

function EnvironmentManager:RestoreAllOriginalLights()
    for character in pairs(self.KillerLight.OriginalLights) do
        self:RestoreOriginalLights(character)
    end
    self.KillerLight.OriginalLights = {}
end

function EnvironmentManager:CreateKillerLight(player)
    self:RemoveKillerLight()
    if not player or not player.Character then return end
    local head = player.Character:FindFirstChild("Head") or player.Character:FindFirstChild("HumanoidRootPart")
    if not head then return end
    self:RemoveExistingLights(player.Character)
    local light = Instance.new("SpotLight")
    light.Name = "CustomKillerlight"
    light.Color = self.KillerLight.Color
    light.Brightness = 6
    light.Range = 35
    light.Face = Enum.NormalId.Front
    light.Enabled = true
    light.Parent = head
    self.KillerLight.Light = light
    self.KillerLight.Killer = player

    if not self.KillerLight.CharAddedConn then
        self.KillerLight.CharAddedConn = Players.PlayerAdded:Connect(function(p)
            p.CharacterAdded:Connect(function(char)
                task.wait(0.2)
                if self.KillerLight.Enabled and Utilities.IsKillerByTeam(p) then
                    self:CreateKillerLight(p)
                end
            end)
        end)
        table.insert(self.KillerLight.Connections, self.KillerLight.CharAddedConn)
    end

    self.KillerLight.KillerCharConn = player.CharacterAdded:Connect(function()
        task.wait(0.5)
        if self.KillerLight.Enabled and self.KillerLight.Killer == player then
            self:CreateKillerLight(player)
        end
    end)

    local removeConn = player.AncestryChanged:Connect(function()
        if not player.Parent then self:RemoveKillerLight() end
    end)
    table.insert(self.KillerLight.Connections, removeConn)
end

function EnvironmentManager:RemoveKillerLight()
    if self.KillerLight.Light then
        self.KillerLight.Light:Destroy()
        self.KillerLight.Light = nil
    end
    if self.KillerLight.KillerCharConn then
        self.KillerLight.KillerCharConn:Disconnect()
        self.KillerLight.KillerCharConn = nil
    end
    self.KillerLight.Killer = nil
end

function EnvironmentManager:ToggleKillerLight(state)
    self.KillerLight.Enabled = state
    if state then
        local killer = self:FindKiller()
        if killer then
            self:CreateKillerLight(killer)
        end
        if not self.KillerLight.RoundConn then
            self.KillerLight.RoundConn = LocalPlayer:GetAttributeChangedSignal("RoundActive"):Connect(function()
                if not LocalPlayer:GetAttribute("RoundActive") then
                    self:RemoveKillerLight()
                    self:RestoreAllOriginalLights()
                else
                    if self.KillerLight.Enabled then
                        local newKiller = self:FindKiller()
                        if newKiller and newKiller.Character then
                            self:CreateKillerLight(newKiller)
                        end
                    end
                end
            end)
            table.insert(self.KillerLight.Connections, self.KillerLight.RoundConn)
        end
        local teamConn = Players.PlayerAdded:Connect(function(p)
            p:GetPropertyChangedSignal("Team"):Connect(function()
                if self.KillerLight.Enabled and Utilities.IsKillerByTeam(p) then
                    if p.Character then
                        self:CreateKillerLight(p)
                    end
                end
            end)
        end)
        table.insert(self.KillerLight.Connections, teamConn)
    else
        self:RemoveKillerLight()
        self:RestoreAllOriginalLights()
        if self.KillerLight.RoundConn then
            self.KillerLight.RoundConn:Disconnect()
            self.KillerLight.RoundConn = nil
        end
        if self.KillerLight.CharAddedConn then
            self.KillerLight.CharAddedConn:Disconnect()
            self.KillerLight.CharAddedConn = nil
        end
        for i = #self.KillerLight.Connections, 1, -1 do
            local conn = self.KillerLight.Connections[i]
            if conn and conn ~= self.KillerLight.SurvivorTriggerConn then
                pcall(conn.Disconnect, conn)
                table.remove(self.KillerLight.Connections, i)
            end
        end
    end
end

function EnvironmentManager:SetKillerLightColor(color)
    self.KillerLight.Color = color
    if self.KillerLight.Light then
        self.KillerLight.Light.Color = color
    end
    Config.Visual.KillerLight.Color = color
end

function EnvironmentManager:ToggleFog(state)
    self.Fog.Enabled = state
    if state then
        Lighting.FogStart = 999999
        Lighting.FogEnd = 999999
        if self.Fog.Atmosphere then
            self.Fog.Atmosphere.Density = 0
            self.Fog.Atmosphere.Haze = 0
        end
    else
        Lighting.FogStart = self.Fog.DefaultFogStart
        Lighting.FogEnd = self.Fog.DefaultFogEnd
        if self.Fog.Atmosphere then
            self.Fog.Atmosphere.Density = self.Fog.DefaultDensity
            self.Fog.Atmosphere.Haze = self.Fog.DefaultHaze
        end
    end
end

function EnvironmentManager:ToggleFOV(state)
    self.FOV.Enabled = state
    if state then
        Camera.FieldOfView = self.FOV.Value
        if not self.FOV.Conn then
            self.FOV.Conn = Camera:GetPropertyChangedSignal("FieldOfView"):Connect(function()
                if self.FOV.Enabled and Camera.FieldOfView ~= self.FOV.Value then
                    Camera.FieldOfView = self.FOV.Value
                end
            end)
        end
    else
        if self.FOV.Conn then
            self.FOV.Conn:Disconnect()
            self.FOV.Conn = nil
        end
        Camera.FieldOfView = self.FOV.OriginalFOV
    end
end

function EnvironmentManager:SetFOVValue(val)
    self.FOV.Value = val
    Config.Visual.FOV.Value = val
    if self.FOV.Enabled then Camera.FieldOfView = val end
end

function EnvironmentManager:Cleanup()
    self:ToggleFog(false)
    self:ToggleFOV(false)
    self:ToggleKillerLight(false)
    self:RemoveKillerLight()
    if self.KillerLight.SurvivorTriggerConn then
        self.KillerLight.SurvivorTriggerConn:Disconnect()
        self.KillerLight.SurvivorTriggerConn = nil
    end
    if self.KillerLight.RoundConn then
        self.KillerLight.RoundConn:Disconnect()
        self.KillerLight.RoundConn = nil
    end
    for _, conn in ipairs(self.KillerLight.Connections) do pcall(conn.Disconnect, conn) end
    self.KillerLight.Connections = {}
    self.KillerLight.OriginalLights = {}
end

local KillerInfoManager = {}
KillerInfoManager.__index = KillerInfoManager

function KillerInfoManager.new()
    local self = setmetatable({}, KillerInfoManager)
    self.Enabled = false
    self.TriggerConn = nil
    self.Gui = nil
    self.RenderConn = nil
    return self
end

function KillerInfoManager:ShowInfo()
    if self.Gui then self.Gui:Destroy() end
    if self.RenderConn then self.RenderConn:Disconnect() end
    local parent = PlayerGui
    pcall(function()
        if gethui then parent = gethui() elseif CoreGui then parent = CoreGui end
    end)
    local gui = Instance.new("ScreenGui")
    gui.Name = "KillerInfoOverlay"
    gui.DisplayOrder = 999999999
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.Parent = parent
    local label = Instance.new("TextLabel")
    label.Name = "KillerText"
    label.Size = UDim2.new(1,0,0,50)
    label.Position = UDim2.new(0,0,0,25)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.fromRGB(255,255,255)
    label.TextStrokeColor3 = Color3.fromRGB(0,0,0)
    label.TextStrokeTransparency = 0
    label.Font = Enum.Font.GothamBold
    label.TextSize = 18
    label.TextXAlignment = Enum.TextXAlignment.Center
    label.ZIndex = 999999
    label.Text = "Killer: Поиск..."
    label.Parent = gui
    self.Gui = gui
    local startTime = tick()
    self.RenderConn = RunService.RenderStepped:Connect(function()
        local killer = nil
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and Utilities.IsKillerByTeam(p) then
                killer = p
                break
            end
        end
        if killer then
            local kName = killer.Name
            local kChar = killer:GetAttribute("SelectedKiller") or "Неизвестно"
            local kPlatform = killer:GetAttribute("platform") or "PC"
            label.Text = string.format("Killer: %s  |  Character: %s  |  Platform: %s", kName, tostring(kChar), tostring(kPlatform))
        else
            label.Text = "Killer: Поиск..."
        end
        if tick() - startTime >= 6 then
            if self.RenderConn then self.RenderConn:Disconnect(); self.RenderConn = nil end
            if self.Gui then self.Gui:Destroy(); self.Gui = nil end
        end
    end)
end

function KillerInfoManager:Toggle(state)
    self.Enabled = state
    if state then
        if not self.TriggerConn then
            self.TriggerConn = PlayerGui.ChildAdded:Connect(function(child)
                if self.Enabled and child:IsA("ScreenGui") then
                    local name = child.Name:lower()
                    if name:find("survivor") or child:FindFirstChild("Survivor1", true) then
                        self:ShowInfo()
                    end
                end
            end)
        end
        for _, child in ipairs(PlayerGui:GetChildren()) do
            if child:IsA("ScreenGui") then
                local name = child.Name:lower()
                if name:find("survivor") or child:FindFirstChild("Survivor1", true) then
                    self:ShowInfo()
                    break
                end
            end
        end
    else
        if self.TriggerConn then self.TriggerConn:Disconnect(); self.TriggerConn = nil end
        if self.RenderConn then self.RenderConn:Disconnect(); self.RenderConn = nil end
        if self.Gui then self.Gui:Destroy(); self.Gui = nil end
    end
end

function KillerInfoManager:Cleanup() self:Toggle(false) end

local CameraManager = {}
CameraManager.__index = CameraManager

function CameraManager.new()
    local self = setmetatable({}, CameraManager)
    self.Stiffness = {Enabled = Config.Camera.Stiffness, Value = Config.Camera.StiffnessValue}
    self.od = nil
    self.RenderStepName = "VD_CameraStretch"
    self:SetupRenderStep()
    return self
end

function CameraManager:SetupRenderStep()
    RunService:UnbindFromRenderStep(self.RenderStepName)
    RunService:BindToRenderStep(self.RenderStepName, Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
        self:UpdateCamera(deltaTime)
    end)
end

function CameraManager:UpdateCamera(deltaTime)
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local stiffnessEnabled = self.Stiffness.Enabled
    local stiffness = stiffnessEnabled and self.Stiffness.Value or 1
    if stiffnessEnabled and type(stiffness) == "number" and stiffness < 0.999 and stiffness > 0 then
        local currentPos = camera.CFrame.Position
        local rotationPart = camera.CFrame - currentPos
        if self.od then
            if (currentPos - self.od).Magnitude > 60 then
                self.od = currentPos
            end
            local delta = math.clamp(deltaTime or 0.016666666666667, 0.001, 0.1)
            local smoothFactor = math.clamp(stiffness, 0.005, 1) * 45
            local lerpAlpha = math.clamp(1 - math.exp(-smoothFactor * delta), 0.001, 1)
            local newPos = self.od:Lerp(currentPos, lerpAlpha)
            camera.CFrame = CFrame.new(newPos) * rotationPart
            self.od = newPos
        else
            self.od = currentPos
        end
    else
        self.od = camera.CFrame.Position
    end
end

function CameraManager:ToggleStiffness(state)
    self.Stiffness.Enabled = state
    if not state then
        self.od = nil
    end
    Config.Camera.Stiffness = state
end

function CameraManager:SetStiffnessValue(val)
    self.Stiffness.Value = val
    Config.Camera.StiffnessValue = val
end

function CameraManager:Cleanup()
    RunService:UnbindFromRenderStep(self.RenderStepName)
    self.od = nil
end

local TeleportManager = {}
TeleportManager.__index = TeleportManager

function TeleportManager.new()
    local self = setmetatable({}, TeleportManager)
    self.TpLobby = {Enabled = Config.Teleport.TpLobby.Enabled, Coords = Config.Teleport.TpLobby.Coords, LastPosition = nil}
    self.ExitPoints = Config.Teleport.ExitPoints
    self.TPOffset = Config.Teleport.TPOffset
    self.Cache = {generators = {}, gates = {}, hooks = {}}
    self.Running = true
    self:UpdateCache()
    task.spawn(function()
        while self.Running do
            self:UpdateCache()
            task.wait(5)
        end
    end)
    return self
end

function TeleportManager:UpdateCache()
    self.Cache = {generators = {}, gates = {}, hooks = {}}
    local map = Workspace:FindFirstChild("Map")
    if not map then return end
    for _, obj in ipairs(map:GetDescendants()) do
        if obj:IsA("Model") then
            local part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
            if part then
                if Utilities.IsGeneratorModel(obj) then
                    table.insert(self.Cache.generators, {model = obj, part = part})
                elseif obj.Name == "Gate" then
                    table.insert(self.Cache.gates, {model = obj, part = part})
                elseif obj.Name == "Hook" then
                    table.insert(self.Cache.hooks, {model = obj, part = part})
                end
            end
        end
    end
end

function TeleportManager:TeleportToPlayer(playerName)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Name == playerName or player.DisplayName == playerName then
            local targetChar = player.Character
            local myChar = LocalPlayer.Character
            if targetChar and myChar then
                local targetRoot = Utilities.GetCharacterRoot(targetChar)
                local myRoot = Utilities.GetCharacterRoot(myChar)
                if targetRoot and myRoot then
                    myRoot.CFrame = CFrame.new(targetRoot.Position + Vector3.new(0,3,0))
                    return true
                end
            end
        end
    end
    return false
end

function TeleportManager:ToggleTpLobby(state)
    self.TpLobby.Enabled = state
    if state then
        local char = LocalPlayer.Character
        if char then
            local root = Utilities.GetCharacterRoot(char)
            if root then
                self.TpLobby.LastPosition = root.Position
                root.CFrame = CFrame.new(self.TpLobby.Coords)
                notify('Teleported to Lobby')
            end
        end
    else
        if self.TpLobby.LastPosition then
            local char = LocalPlayer.Character
            if char then
                local root = Utilities.GetCharacterRoot(char)
                if root then
                    root.CFrame = CFrame.new(self.TpLobby.LastPosition)
                    notify('Returned to original position')
                end
            end
            self.TpLobby.LastPosition = nil
        end
    end
end

function TeleportManager:TeleportToExitPoint(name)
    local coords = self.ExitPoints[name]
    if coords then
        Utilities.TeleportToPosition(coords)
        Utilities.EnableNoClipTemp(10)
        return true
    end
    return false
end

function TeleportManager:TeleportToNearestGenerator()
    local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
    if not root or #self.Cache.generators == 0 then return end
    local sorted = {}
    for _, gen in ipairs(self.Cache.generators) do
        table.insert(sorted, {gen = gen, dist = (gen.part.Position - root.Position).Magnitude})
    end
    table.sort(sorted, function(a,b) return a.dist < b.dist end)
    local target = sorted[1]
    if target then
        Utilities.EnableNoClipTemp(1)
        root.CFrame = target.gen.part.CFrame + Vector3.new(0, self.TPOffset, 0)
    end
end

function TeleportManager:TeleportToNearestGate()
    local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
    if not root or #self.Cache.gates == 0 then return end
    local closest, bestDist = nil, math.huge
    for _, gate in ipairs(self.Cache.gates) do
        local d = (gate.part.Position - root.Position).Magnitude
        if d < bestDist then bestDist = d; closest = gate end
    end
    if closest then
        Utilities.EnableNoClipTemp(1)
        root.CFrame = closest.part.CFrame + Vector3.new(0, self.TPOffset, 0)
    end
end

function TeleportManager:TeleportToNearestHook()
    local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
    if not root or #self.Cache.hooks == 0 then return end
    local closest, bestDist = nil, math.huge
    for _, hook in ipairs(self.Cache.hooks) do
        local d = (hook.part.Position - root.Position).Magnitude
        if d < bestDist then bestDist = d; closest = hook end
    end
    if closest then
        Utilities.EnableNoClipTemp(1)
        root.CFrame = closest.part.CFrame + Vector3.new(0, self.TPOffset, 0)
    end
end

function TeleportManager:Cleanup()
    self.Running = false
end

local FunFeatures = {}
FunFeatures.__index = FunFeatures

function FunFeatures.new()
    local self = setmetatable({}, FunFeatures)
    self.Fling = {Enabled = Config.Fun.Fling.Enabled, Strength = Config.Fun.Fling.Strength}
    self.AutoFling = {Enabled = Config.Fun.AutoFling.Enabled, Thread = nil}
    self.AntiFling = {Enabled = Config.Fun.AntiFling.Enabled, Connection = nil, LastVelocity = Vector3.new()}
    self.BypassGate = {Enabled = Config.Fun.BypassGate.Enabled}
    self.AntiAFK = {Enabled = Config.Fun.AntiAFK.Enabled, Thread = nil}
    self.Sahura = {
        Enabled = Config.Fun.Sahura.Enabled,
        Model = nil,
        Connection = nil,
        CharConn = nil,
        originalTransparency = {},
        originalCollide = {}
    }
    self.HomelanderLoaded = false
    return self
end

function FunFeatures:ClearSahuraModels()
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name == "SahuraModel" and obj:IsA("Model") then
            obj:Destroy()
        end
    end
    task.wait(0.05)
end

function FunFeatures:saveOriginalTransparency(character)
    self.Sahura.originalTransparency = {}
    self.Sahura.originalCollide = {}
    if not character then return end
    for _, v in pairs(character:GetDescendants()) do
        if (v:IsA("BasePart") or v:IsA("Decal")) and v.Name ~= "HumanoidRootPart" then
            self.Sahura.originalTransparency[v] = v.Transparency
            if v:IsA("BasePart") then
                self.Sahura.originalCollide[v] = v.CanCollide
            end
        end
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    if root then
        local clone = root:FindFirstChild("HRP_Clone")
        if clone then
            local hurtbox = clone:FindFirstChild("Hurtbox")
            if hurtbox and hurtbox:IsA("BasePart") then
                self.Sahura.originalTransparency[hurtbox] = hurtbox.Transparency
                self.Sahura.originalCollide[hurtbox] = hurtbox.CanCollide
            end
        end
    end
end

function FunFeatures:restoreOriginalTransparency()
    for obj, trans in pairs(self.Sahura.originalTransparency) do
        if obj and obj.Parent then
            pcall(function() obj.Transparency = trans end)
        end
    end
    for obj, collide in pairs(self.Sahura.originalCollide) do
        if obj and obj.Parent and obj:IsA("BasePart") then
            pcall(function() obj.CanCollide = collide end)
        end
    end
    self.Sahura.originalTransparency = {}
    self.Sahura.originalCollide = {}
end

function FunFeatures:hideCharacterParts(character)
    if not character then return end
    for _, v in pairs(character:GetDescendants()) do
        if (v:IsA("BasePart") or v:IsA("Decal")) and v.Name ~= "HumanoidRootPart" then
            v.Transparency = 1
            if v:IsA("BasePart") then v.CanCollide = false end
        end
    end
end

function FunFeatures:createSahuraModel(character)
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return nil end
    local model = Instance.new("Model")
    model.Name = "SahuraModel"
    model.Parent = Workspace
    local part = Instance.new("Part")
    part.Name = "SahuraVisualPart"
    part.Size = Vector3.new(0.01,0.01,0.01)
    part.Transparency = 0
    part.CanCollide = false
    part.CFrame = rootPart.CFrame
    part.Parent = model
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.FileMesh
    mesh.MeshId = "rbxassetid://82464974337955"
    mesh.TextureId = "rbxassetid://105445253181063"
    mesh.Scale = Vector3.new(6.5,6.5,6.5)
    mesh.Parent = part
    local weld = Instance.new("Weld")
    weld.Name = "AnimWeld"
    weld.Part0 = rootPart
    weld.Part1 = part
    weld.C0 = CFrame.new(0,0.4,0)
    weld.Parent = part
    return model
end

function FunFeatures:updateSahuraAnimation()
    if not self.Sahura.Enabled or not self.Sahura.Model then return end
    local part = self.Sahura.Model:FindFirstChild("SahuraVisualPart")
    local weld = part and part:FindFirstChild("AnimWeld")
    local char = LocalPlayer.Character
    local rootPart = Utilities.GetCharacterRoot(char)
    local humanoid = Utilities.GetHumanoid(char)
    if not part or not weld or not rootPart or not humanoid then return end
    local velocity = rootPart.AssemblyLinearVelocity
    local horizontalSpeed = Vector3.new(velocity.X,0,velocity.Z).Magnitude
    local verticalSpeed = velocity.Y
    local t = tick()
    local targetC0 = CFrame.new(0,0.4,0)
    if humanoid.FloorMaterial == Enum.Material.Air then
        local stretch = math.clamp(verticalSpeed * 0.02, -0.4, 0.4)
        targetC0 = CFrame.new(0, 0.4 + stretch*0.5, 0) * CFrame.Angles(math.rad(verticalSpeed * -1.5), 0, 0)
    elseif horizontalSpeed > 1 then
        local stepFrequency = 14
        local bobbing = math.sin(t * stepFrequency) * 0.15
        local tilt = math.cos(t * stepFrequency) * 0.12
        local sway = math.sin(t * (stepFrequency/2)) * 0.2
        targetC0 = CFrame.new(0, 0.4 + math.abs(bobbing), 0) * CFrame.Angles(math.rad(horizontalSpeed*0.6), sway, tilt)
    else
        local breath = math.sin(t * 3) * 0.05
        targetC0 = CFrame.new(0, 0.4 + breath, 0) * CFrame.Angles(math.sin(t*1.5)*0.015, 0, 0)
    end
    weld.C0 = weld.C0:Lerp(targetC0, 0.25)
end

function FunFeatures:applySahura(character)
    if not character then return end
    self:ClearSahuraModels()
    if self.Sahura.Connection then self.Sahura.Connection:Disconnect(); self.Sahura.Connection = nil end
    if self.Sahura.Model then self.Sahura.Model:Destroy(); self.Sahura.Model = nil end
    self:saveOriginalTransparency(character)
    self:hideCharacterParts(character)
    self.Sahura.Model = self:createSahuraModel(character)
    if not self.Sahura.Model then
        self:restoreOriginalTransparency()
        return
    end
    self.Sahura.Connection = RunService.RenderStepped:Connect(function()
        self:updateSahuraAnimation()
    end)
end

function FunFeatures:ToggleSahura(state)
    self.Sahura.Enabled = state
    if state then
        local char = LocalPlayer.Character
        if char then self:applySahura(char) end
        if not self.Sahura.CharConn then
            self.Sahura.CharConn = LocalPlayer.CharacterAdded:Connect(function(newChar)
                if self.Sahura.Enabled then
                    task.wait(0.5)
                    self:applySahura(newChar)
                end
            end)
        end
    else
        if self.Sahura.Connection then self.Sahura.Connection:Disconnect(); self.Sahura.Connection = nil end
        if self.Sahura.CharConn then self.Sahura.CharConn:Disconnect(); self.Sahura.CharConn = nil end
        if self.Sahura.Model then self.Sahura.Model:Destroy(); self.Sahura.Model = nil end
        self:restoreOriginalTransparency()
        self.Sahura.originalTransparency = {}
        self.Sahura.originalCollide = {}
    end
end

function FunFeatures:FlingNearest()
    if not self.Fling.Enabled then return end
    local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
    if not root then return end
    local closest, bestDist = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local tRoot = Utilities.GetCharacterRoot(player.Character)
            if tRoot then
                local d = (tRoot.Position - root.Position).Magnitude
                if d < bestDist then bestDist = d; closest = tRoot end
            end
        end
    end
    if closest then
        local orig = root.CFrame
        for i = 1,10 do
            root.CFrame = closest.CFrame
            closest.AssemblyLinearVelocity = Vector3.new(math.random(-self.Fling.Strength, self.Fling.Strength), math.random(1500,3000), math.random(-self.Fling.Strength, self.Fling.Strength))
            task.wait()
        end
        root.CFrame = orig
    end
end

function FunFeatures:FlingAll()
    if not self.Fling.Enabled then return end
    local root = Utilities.GetCharacterRoot(LocalPlayer.Character)
    if not root then return end
    local orig = root.CFrame
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local tRoot = Utilities.GetCharacterRoot(player.Character)
            if tRoot then
                for i = 1,5 do
                    root.CFrame = tRoot.CFrame
                    tRoot.AssemblyLinearVelocity = Vector3.new(math.random(-self.Fling.Strength, self.Fling.Strength), math.random(1500,3000), math.random(-self.Fling.Strength, self.Fling.Strength))
                    task.wait()
                end
            end
        end
    end
    root.CFrame = orig
end

function FunFeatures:ToggleAutoFling(state)
    self.AutoFling.Enabled = state
    if state then
        if self.AutoFling.Thread then coroutine.close(self.AutoFling.Thread) end
        self.AutoFling.Thread = coroutine.create(function()
            while self.AutoFling.Enabled do
                self:FlingNearest()
                task.wait(0.5)
            end
        end)
        coroutine.resume(self.AutoFling.Thread)
    else
        if self.AutoFling.Thread then coroutine.close(self.AutoFling.Thread); self.AutoFling.Thread = nil end
    end
end

function FunFeatures:ToggleAntiFling(state)
    self.AntiFling.Enabled = state
    if self.AntiFling.Connection then
        self.AntiFling.Connection:Disconnect()
        self.AntiFling.Connection = nil
    end
    if state then
        self.AntiFling.Connection = RunService.Stepped:Connect(function()
            local char = LocalPlayer.Character
            if char then
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local curVel = hrp.Velocity
                    if (curVel - self.AntiFling.LastVelocity).Magnitude > 100 then
                        hrp.Velocity = self.AntiFling.LastVelocity
                    else
                        self.AntiFling.LastVelocity = curVel
                    end
                end
            end
        end)
    else
        if self.AntiFling.Connection then self.AntiFling.Connection:Disconnect(); self.AntiFling.Connection = nil end
        self.AntiFling.LastVelocity = Vector3.new()
    end
end

function FunFeatures:ToggleBypassGate(state)
    self.BypassGate.Enabled = state
    local function gatherGates()
        local gates = {}
        for _, desc in ipairs(Workspace:GetDescendants()) do
            if desc.Name == "Gate" and desc:IsA("Model") then gates[#gates+1] = desc end
        end
        return gates
    end
    local function setGateState(enabled)
        for _, gate in pairs(gatherGates()) do
            local leftGate = gate:FindFirstChild("LeftGate")
            local rightGate = gate:FindFirstChild("RightGate")
            local leftEnd = gate:FindFirstChild("LeftGate-end")
            local rightEnd = gate:FindFirstChild("RightGate-end")
            local box = gate:FindFirstChild("Box")
            if enabled then
                if leftGate then leftGate.Transparency = 1; leftGate.CanCollide = false end
                if rightGate then rightGate.Transparency = 1; rightGate.CanCollide = false end
                if leftEnd then leftEnd.Transparency = 0; leftEnd.CanCollide = true end
                if rightEnd then rightEnd.Transparency = 0; rightEnd.CanCollide = true end
                if box then box.CanCollide = false end
            else
                if leftGate then leftGate.Transparency = 0; leftGate.CanCollide = true end
                if rightGate then rightGate.Transparency = 0; rightGate.CanCollide = true end
                if leftEnd then leftEnd.Transparency = 1; leftEnd.CanCollide = true end
                if rightEnd then rightEnd.Transparency = 1; rightEnd.CanCollide = true end
                if box then box.CanCollide = true end
            end
        end
    end
    setGateState(state)
end

function FunFeatures:ToggleAntiAFK(state)
    self.AntiAFK.Enabled = state
    if state then
        if self.AntiAFK.Thread then task.cancel(self.AntiAFK.Thread) end
        self.AntiAFK.Thread = task.spawn(function()
            while self.AntiAFK.Enabled do
                pcall(function()
                    VirtualUser:Button2Down(Vector2.new(0,0), Workspace.CurrentCamera.CFrame)
                    task.wait(math.random(150,270))
                    VirtualUser:Button2Up(Vector2.new(0,0), Workspace.CurrentCamera.CFrame)
                    task.wait(math.random(150,270))
                end)
            end
        end)
    else
        if self.AntiAFK.Thread then task.cancel(self.AntiAFK.Thread); self.AntiAFK.Thread = nil end
    end
end

function FunFeatures:LoadHomelander()
    if self.HomelanderLoaded then return end
    local ok, err = pcall(function()
        local fn = loadstring(game:HttpGet("https://raw.githubusercontent.com/Wistexa/homelanderf/refs/heads/main/script"))
        if not fn then error("loadstring returned nil") end
        fn()
        self.HomelanderLoaded = true
    end)
    if ok then notify('Homelander loaded!') else notify('Homelander load failed: ' .. tostring(err)) end
end

function FunFeatures:Cleanup()
    if self.AntiFling.Connection then self.AntiFling.Connection:Disconnect() end
    if self.AutoFling.Thread then coroutine.close(self.AutoFling.Thread) end
    if self.AntiAFK.Thread then task.cancel(self.AntiAFK.Thread) end
    self:ToggleSahura(false)
end

local StreamerManager = {}
StreamerManager.__index = StreamerManager

function StreamerManager.new()
    local self = setmetatable({}, StreamerManager)
    self.OriginalName = LocalPlayer.Name
    self.OriginalDisplayName = LocalPlayer.DisplayName
    self.fakeName = "VdUser"
    self.fakeLevel = "999"
    self.isSpoofing = false
    self.slots = {}
    self.connections = {}
    self.guiConnections = {}
    self.playerConnections = {}
    self.survivorGui = nil
    self.spectatorGui = nil
    self._updating = false
    return self
end

function StreamerManager:getLabelsFromGui(gui, mode)
    local labels = {}
    if mode == "survivor" then
        local frame = gui:FindFirstChild("Frame")
        if not frame then return labels end
        for i = 1,5 do
            local slot = frame:FindFirstChild("Survivor" .. i)
            if slot then
                local label = slot:FindFirstChildWhichIsA("TextLabel")
                if label then
                    labels["survivor_" .. i] = label
                end
            end
        end
    elseif mode == "spectator" then
        local info = gui:FindFirstChild("Info")
        if info then
            local your = info:FindFirstChild("Your")
            if your then
                local nameLabel = your:FindFirstChild("Username")
                if nameLabel and nameLabel:IsA("TextLabel") then
                    labels["name"] = nameLabel
                end
                local border = your:FindFirstChild("Border")
                if border then
                    local levelLabel = border:FindFirstChild("Level")
                    if levelLabel and levelLabel:IsA("TextLabel") then
                        labels["level"] = levelLabel
                    end
                end
            end
        end
    end
    return labels
end

local function EscapeLuaPattern(str)
    return (tostring(str):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function StreamerManager:computeSpoofText(text, kind)
    if type(text) ~= "string" then return text end
    local newText = text
    if kind == "level" then
        if self.fakeLevel and self.fakeLevel ~= "" then
            if text:match("^%d+$") then
                newText = self.fakeLevel
            else
                local patterns = {
                    {"([Ll][Vv][Ll]%s*%.?%s*:?%s*)%d+", "%1" .. self.fakeLevel},
                    {"([Ll][Ee][Vv][Ee][Ll]%s*%.?%s*:?%s*)%d+", "%1" .. self.fakeLevel},
                    {"(%[%s*)%d+(%s*%])", "%1" .. self.fakeLevel .. "%2"},
                }
                for _, p in ipairs(patterns) do
                    if newText:match(p[1]) then
                        newText = newText:gsub(p[1], p[2])
                        break
                    end
                end
            end
        end
    else
        local orig = self.OriginalName
        local disp = self.OriginalDisplayName
        if type(orig) == "string" and orig ~= "" and newText:find(orig, 1, true) then
            newText = newText:gsub(EscapeLuaPattern(orig), function() return self.fakeName end)
        end
        if type(disp) == "string" and disp ~= "" and disp ~= orig and newText:find(disp, 1, true) then
            newText = newText:gsub(EscapeLuaPattern(disp), function() return self.fakeName end)
        end
    end
    return newText
end

function StreamerManager:applySpoofToData(data)
    if not data or not data.label or not data.label.Parent then return end
    local applied = self:computeSpoofText(data.originalText, data.type)
    data.appliedText = (applied ~= data.originalText) and applied or nil
    if data.label.Text ~= applied then
        data.label.Text = applied
    end
end

function StreamerManager:applySpoofToLabel(label, kind, originalText)
    if not label or not label.Parent then return end
    local base = originalText or label.Text
    local applied = self:computeSpoofText(base, kind)
    if label.Text ~= applied then
        label.Text = applied
    end
    return applied
end

function StreamerManager:refreshAllLabels()
    for _, data in pairs(self.slots) do
        if data.label and data.label.Parent then
            self:applySpoofToData(data)
        end
    end
end

function StreamerManager:setupGui(gui, mode)
    if not gui or not gui:IsA("ScreenGui") then return end
    if self.guiConnections[gui] then
        for _, conn in ipairs(self.guiConnections[gui]) do conn:Disconnect() end
        self.guiConnections[gui] = nil
    end
    local labels = self:getLabelsFromGui(gui, mode)
    local conns = {}
    local function bindLabel(key, label, kind)
        local data = { label = label, originalText = label.Text, appliedText = nil, type = kind }
        self.slots[key] = data
        self:applySpoofToData(data)
        local conn = label:GetPropertyChangedSignal("Text"):Connect(function()
            if not self.isSpoofing then return end
            if data.label ~= label then return end
            if label.Text == data.appliedText then return end
            data.originalText = label.Text
            self:applySpoofToData(data)
        end)
        table.insert(conns, conn)
    end
    for key, label in pairs(labels) do
        local kind = "name"
        if mode == "spectator" and key == "level" then kind = "level" end
        bindLabel(key, label, kind)
    end
    self.guiConnections[gui] = conns
    local childAddedConn = gui.ChildAdded:Connect(function(child)
        if child:IsA("Frame") and child.Name:match("Survivor%d") then
            local label = child:FindFirstChildWhichIsA("TextLabel")
            if label then
                local key = "survivor_" .. child.Name:match("%d+")
                bindLabel(key, label, "name")
            end
        end
    end)
    table.insert(conns, childAddedConn)
    self.guiConnections[gui] = conns
end

function StreamerManager:watchPlayerGui()
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return end
    local addedConn = playerGui.ChildAdded:Connect(function(child)
        if child:IsA("ScreenGui") then
            if child.Name == "Survivor" or child.Name == "Spectator" then
                task.wait(0.05)
                if self.isSpoofing then
                    local mode = (child.Name == "Survivor") and "survivor" or "spectator"
                    self:setupGui(child, mode)
                end
            end
        end
    end)
    table.insert(self.connections, addedConn)
    local removedConn = playerGui.ChildRemoved:Connect(function(child)
        if self.guiConnections[child] then
            for _, conn in ipairs(self.guiConnections[child]) do conn:Disconnect() end
            self.guiConnections[child] = nil
        end
        for key, data in pairs(self.slots) do
            if data.label and data.label.Parent == nil then
                self.slots[key] = nil
            end
        end
    end)
    table.insert(self.connections, removedConn)
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and (child.Name == "Survivor" or child.Name == "Spectator") then
            if self.isSpoofing then
                local mode = (child.Name == "Survivor") and "survivor" or "spectator"
                self:setupGui(child, mode)
            end
        end
    end
end

function StreamerManager:enableSpoofer()
    if self.isSpoofing then return end
    self.isSpoofing = true
    self.slots = {}
    self.guiConnections = {}
    self:watchPlayerGui()
    local charConn = LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.3)
        if self.isSpoofing then
            self:refreshAllLabels()
        end
    end)
    table.insert(self.connections, charConn)
end

function StreamerManager:disableSpoofer()
    if not self.isSpoofing then return end
    self.isSpoofing = false
    for key, data in pairs(self.slots) do
        if data.label and data.label.Parent then
            data.label.Text = data.originalText or data.label.Text
        end
    end
    for _, conn in ipairs(self.connections) do conn:Disconnect() end
    self.connections = {}
    for gui, conns in pairs(self.guiConnections) do
        for _, conn in ipairs(conns) do conn:Disconnect() end
    end
    self.guiConnections = {}
    self.slots = {}
end

function StreamerManager:setFakeName(name)
    self.fakeName = name
    if self.isSpoofing then
        for _, data in pairs(self.slots) do
            if data.type ~= "level" and data.label and data.label.Parent then
                self:applySpoofToData(data)
            end
        end
    end
end

function StreamerManager:setFakeLevel(level)
    self.fakeLevel = level
    if self.isSpoofing then
        for _, data in pairs(self.slots) do
            if data.type == "level" and data.label and data.label.Parent then
                self:applySpoofToData(data)
            end
        end
    end
end

function StreamerManager:cleanup()
    self:disableSpoofer()
end

local HUDManager = {}
HUDManager.__index = HUDManager

function HUDManager.new()
    local self = setmetatable({}, HUDManager)
    self.Enabled = false
    self._teamConn = nil
    self._masterEnabled = false
    self._currentMode = nil
    self._survivorEngine = nil
    self._killerEngine = nil
    self._userInputConn = nil

    local function SurvivorStart()
        if self._survivorEngine then return end
        self._survivorEngine = true
        local function disconnectAll(tbl)
            for _, conn in ipairs(tbl) do
                if conn and conn.Connected then conn:Disconnect() end
            end
        end
        local ASSETS = {
            SILHOUETTE   = "rbxassetid://16708885643",
            KNOCKED      = "rbxassetid://16708890164",
            HOOKED       = "rbxassetid://16708886164",
            DISCONNECT   = "rbxassetid://16708892306",
            ESCAPED      = "rbxassetid://16802499767",
            DEAD_BLEDOUT = "rbxassetid://1670886672",
            DEAD_HOOK    = "rbxassetid://16708889140",
        }
        local BLOOD_ASSETS = {
            "rbxassetid://16708864447",
            "rbxassetid://16708865327",
            "rbxassetid://16708873274",
        }
        local engineConnections  = {}
        local guiConnections      = {}
        local sessionConnections  = {}
        local playerConnections   = {}
        local slotData            = {}
        local slotBloodChoice     = {}
        local isEngineActive      = false
        local engineEnabled       = true
        local rng = Random.new()

        local function getStrongRandomBlood(slotIndex)
            if not slotBloodChoice[slotIndex] then
                local randomIndex = rng:NextInteger(1, #BLOOD_ASSETS)
                slotBloodChoice[slotIndex] = BLOOD_ASSETS[randomIndex]
            end
            return slotBloodChoice[slotIndex]
        end
        local function resetSlotBloodChoice(slotIndex)
            slotBloodChoice[slotIndex] = nil
        end
        local function findPlayerForSlot(text, slotIndex)
            if slotIndex == 1 then return LocalPlayer end
            if not text or text == "" or text == "nil" then return nil end
            local cleanText = text:lower():gsub("%s+", "")
            for _, p in ipairs(Players:GetPlayers()) do
                local pName = p.Name:lower():gsub("%s+", "")
                local pDisp = p.DisplayName:lower():gsub("%s+", "")
                if pName == cleanText or pDisp == cleanText or pName:find(cleanText, 1, true) or cleanText:find(pName, 1, true) then
                    return p
                end
            end
            return nil
        end
        local function getPlayerStatusAndInjured(player, textLabelText, slotIndex)
            if slotIndex == 1 then player = LocalPlayer end
            if slotIndex ~= 1 and (not textLabelText or textLabelText == "" or textLabelText == "nil") then
                return "EMPTY", false
            end
            if not player or not player.Parent then return "DISCONNECT", false end
            local isEscaped = (player:GetAttribute("Escaped") == true)
                or (player:GetAttribute("HasEscaped") == true)
                or (player:GetAttribute("escaped") == true)
            if not isEscaped and player.Character then
                isEscaped = (player.Character:GetAttribute("Escaped") == true)
                    or (player.Character:GetAttribute("escaped") == true)
            end
            if isEscaped then return "ESCAPED", false end
            local char = player.Character
            if not char or not char.Parent then
                if (player:GetAttribute("isspectating") == true) or (player:GetAttribute("Spectating") == true) then
                    return "DISCONNECT", false
                end
                return "HEALTHY", false
            end
            local humanoid = char:FindFirstChildOfClass("Humanoid")
            local isHooked = (char:GetAttribute("IsHooked") == true) or (player:GetAttribute("IsHooked") == true)
            local knocked  = (char:GetAttribute("Knocked") == true) or (player:GetAttribute("Knocked") == true)
            local isDead   = (char:GetAttribute("IsDead") == true) or (player:GetAttribute("IsDead") == true)
            local hookProg = tonumber(char:GetAttribute("HookedProgress") or player:GetAttribute("HookedProgress")) or 0
            local hookCnt  = tonumber(char:GetAttribute("HookCount") or player:GetAttribute("HookCount")) or 0
            local hp = tonumber(char:GetAttribute("Health")) or (humanoid and humanoid.Health) or 100
            local maxHp = tonumber(char:GetAttribute("MaxHealth")) or (humanoid and humanoid.MaxHealth) or 100
            local isInjuredFlag = (hp < maxHp - 0.5) or knocked or isHooked
            local isTrulyDead = isDead or (hookProg >= 100 and isHooked) or (hookCnt >= 3)
            if isTrulyDead then
                if knocked and not isHooked then return "DEAD_BLEDOUT", isInjuredFlag
                else return "DEAD_HOOK", isInjuredFlag end
            elseif isHooked then return "HOOKED", isInjuredFlag
            elseif knocked then return "KNOCKED", isInjuredFlag
            else return "HEALTHY", isInjuredFlag end
        end
        local function clearSlotConnections(slotIndex)
            if playerConnections[slotIndex] then disconnectAll(playerConnections[slotIndex]) end
            playerConnections[slotIndex] = {}
        end
        local function updateSlot(index)
            if not engineEnabled or not isEngineActive then return end
            local data = slotData[index]
            if not data or not data.frame or not data.frame.Parent then return end
            local text = data.nameLabel and data.nameLabel.Text or ""
            local player = findPlayerForSlot(text, index)
            local status, isInjured = getPlayerStatusAndInjured(player, text, index)
            if index == 1 then
                data.frame.Visible = true
            elseif status == "EMPTY" then
                data.frame.Visible = false
                return
            else
                data.frame.Visible = true
            end
            local targetImage = ASSETS.SILHOUETTE
            if status == "KNOCKED" then targetImage = ASSETS.KNOCKED
            elseif status == "HOOKED" then targetImage = ASSETS.HOOKED
            elseif status == "DEAD_BLEDOUT" then targetImage = ASSETS.DEAD_BLEDOUT
            elseif status == "DEAD_HOOK" then targetImage = ASSETS.DEAD_HOOK
            elseif status == "ESCAPED" then targetImage = ASSETS.ESCAPED
            elseif status == "DISCONNECT" then targetImage = ASSETS.DISCONNECT
            end
            if data.imageLabel then
                data.imageLabel.Image = targetImage
                data.imageLabel.ImageColor3 = Color3.fromRGB(255,255,255)
                data.imageLabel.ImageTransparency = 0
            end
            if data.blood then
                if isInjured and (status == "HEALTHY" or status == "KNOCKED" or status == "HOOKED") then
                    data.blood.Image = getStrongRandomBlood(index)
                    data.blood.Visible = true
                    data.blood.ImageColor3 = Color3.fromRGB(255,255,255)
                    data.blood.ImageTransparency = 0.35
                else
                    resetSlotBloodChoice(index)
                    data.blood.Visible = false
                end
            end
        end
        local function subscribeToPlayer(player, slotIndex)
            clearSlotConnections(slotIndex)
            if not player then return end
            local conns = {}
            local function onStatusChange() updateSlot(slotIndex) end
            local playerAttrs = {"Escaped", "HasEscaped", "escaped", "IsDead", "IsHooked", "Knocked", "HookedProgress", "HookCount", "isspectating"}
            for _, attr in ipairs(playerAttrs) do
                table.insert(conns, player:GetAttributeChangedSignal(attr):Connect(onStatusChange))
            end
            local function bindChar(char)
                if not char then return end
                local charAttrs = {"IsHooked", "Knocked", "IsDead", "Health", "MaxHealth", "HookedProgress", "HookCount", "Escaped", "escaped"}
                for _, attr in ipairs(charAttrs) do
                    table.insert(conns, char:GetAttributeChangedSignal(attr):Connect(onStatusChange))
                end
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum then
                    table.insert(conns, hum.HealthChanged:Connect(onStatusChange))
                    table.insert(conns, hum:GetPropertyChangedSignal("MaxHealth"):Connect(onStatusChange))
                end
            end
            table.insert(conns, player.CharacterAdded:Connect(function(char)
                task.wait(0.05)
                bindChar(char)
                onStatusChange()
            end))
            table.insert(conns, player.CharacterRemoving:Connect(function()
                task.wait(0.05)
                onStatusChange()
            end))
            if player.Character then bindChar(player.Character) end
            playerConnections[slotIndex] = conns
        end
        local function setupSlot(slotFrame, slotIndex)
            if not slotFrame or not slotFrame:IsA("Frame") then return end
            local nameLabel = slotFrame:FindFirstChild("TextLabel")
            local imageLabel = slotFrame:FindFirstChild("ImageLabel")
            local blood = slotFrame:FindFirstChild("blood")
            if not nameLabel or not imageLabel then return end
            local actionFrame = slotFrame:FindFirstChild("Action")
            if actionFrame then actionFrame.Visible = false end
            local antiheal = slotFrame:FindFirstChild("Antiheal")
            if antiheal then antiheal.Visible = false end
            if imageLabel then
                local counter = imageLabel:FindFirstChild("Counter")
                if counter then counter.Visible = false end
                local bloodBg = imageLabel:FindFirstChild("BloodBg")
                if bloodBg then bloodBg.Visible = false end
            end
            if not blood then
                blood = Instance.new("ImageLabel")
                blood.Name = "blood"
                blood.Size = UDim2.new(1,0,1,0)
                blood.Position = UDim2.new(0,0,0,0)
                blood.BackgroundTransparency = 1
                blood.ZIndex = 4
                blood.Visible = false
                blood.ScaleType = Enum.ScaleType.Fit
                blood.Parent = slotFrame
            end
            slotData[slotIndex] = {
                frame = slotFrame,
                nameLabel = nameLabel,
                imageLabel = imageLabel,
                blood = blood,
                slotIndex = slotIndex,
            }
            local function rebindAndRefresh()
                local text = nameLabel.Text
                local p = findPlayerForSlot(text, slotIndex)
                if p then subscribeToPlayer(p, slotIndex) else clearSlotConnections(slotIndex) end
                updateSlot(slotIndex)
            end
            table.insert(sessionConnections, nameLabel:GetPropertyChangedSignal("Text"):Connect(rebindAndRefresh))
            rebindAndRefresh()
        end
        local function resetAll()
            disconnectAll(sessionConnections); sessionConnections = {}
            for slotIdx, _ in pairs(playerConnections) do clearSlotConnections(slotIdx) end
            playerConnections = {}
            slotData = {}
            slotBloodChoice = {}
        end
        local function applyHUDReplacement()
            if not engineEnabled then return end
            resetAll()
            isEngineActive = true
            local survivorGui = PlayerGui:FindFirstChild("Survivor")
            if not survivorGui then return false end
            local nativeBloodScript = survivorGui:FindFirstChild("BloodScript", true)
            if nativeBloodScript and nativeBloodScript:IsA("LocalScript") then
                nativeBloodScript.Disabled = true
            end
            local mainFrame = survivorGui:FindFirstChild("Frame") or survivorGui:WaitForChild("Frame", 3)
            if not mainFrame then return false end
            local count = 0
            for i = 1,5 do
                local slot = mainFrame:FindFirstChild("Survivor" .. i)
                if slot then setupSlot(slot, i); count = count + 1 end
            end
            for i = 1,5 do updateSlot(i) end
            return count > 0
        end
        local function attachToSurvivorGui(survivorGui)
            if not survivorGui then return end
            disconnectAll(guiConnections); guiConnections = {}
            local function tryAttach()
                if survivorGui.Enabled then
                    task.wait(0.1)
                    applyHUDReplacement()
                end
            end
            table.insert(guiConnections, survivorGui:GetPropertyChangedSignal("Enabled"):Connect(function()
                if survivorGui.Enabled then tryAttach() else isEngineActive = false end
            end))
            table.insert(guiConnections, survivorGui.ChildAdded:Connect(function(child)
                if child.Name == "Frame" then tryAttach() end
            end))
            tryAttach()
        end
        local function setupAutoUpdateEngine()
            table.insert(engineConnections, PlayerGui.ChildAdded:Connect(function(child)
                if child.Name == "Survivor" then attachToSurvivorGui(child) end
            end))
            local existingSurvivor = PlayerGui:FindFirstChild("Survivor")
            if existingSurvivor then attachToSurvivorGui(existingSurvivor) end
            local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
            if remotes then
                local gameFolder = remotes:FindFirstChild("Game")
                if gameFolder then
                    local showResults = gameFolder:FindFirstChild("showresults")
                    if showResults and showResults:IsA("RemoteEvent") then
                        table.insert(engineConnections, showResults.OnClientEvent:Connect(function()
                            isEngineActive = false; resetAll()
                        end))
                    end
                    local loadChar = gameFolder:FindFirstChild("loadcharevent")
                    if loadChar and loadChar:IsA("RemoteEvent") then
                        table.insert(engineConnections, loadChar.OnClientEvent:Connect(function()
                            task.wait(0.3); applyHUDReplacement()
                        end))
                    end
                    local loadedEvent = gameFolder:FindFirstChild("Loadedevent")
                    if loadedEvent and loadedEvent:IsA("RemoteEvent") then
                        table.insert(engineConnections, loadedEvent.OnClientEvent:Connect(function()
                            task.wait(0.3); applyHUDReplacement()
                        end))
                    end
                end
                local roundEvent = remotes:FindFirstChild("Round")
                if roundEvent and roundEvent:IsA("RemoteEvent") then
                    table.insert(engineConnections, roundEvent.OnClientEvent:Connect(function()
                        task.wait(0.3); applyHUDReplacement()
                    end))
                end
                local statusEvent = remotes:FindFirstChild("StatusUpdateEvent")
                if statusEvent and statusEvent:IsA("RemoteEvent") then
                    table.insert(engineConnections, statusEvent.OnClientEvent:Connect(function()
                        if isEngineActive then for i=1,5 do updateSlot(i) end else applyHUDReplacement() end
                    end))
                end
            end
            table.insert(engineConnections, LocalPlayer.CharacterAdded:Connect(function()
                task.wait(0.4)
                local survivor = PlayerGui:FindFirstChild("Survivor")
                if survivor and survivor.Enabled then applyHUDReplacement() end
            end))
        end
        local function shutdownEngine()
            engineEnabled = false; isEngineActive = false
            resetAll()
            disconnectAll(guiConnections); guiConnections = {}
            disconnectAll(engineConnections); engineConnections = {}
        end
        self._SurvivorStop = shutdownEngine
        task.spawn(setupAutoUpdateEngine)
    end

    local function SurvivorStop()
        if self._survivorEngine then
            self._SurvivorStop()
            self._survivorEngine = nil
        end
    end

    local function KillerStart()
        if self._killerEngine then return end
        self._killerEngine = true
        local SPOOFER_MODE = true
        local ASSETS = {
            SILHOUETTE = "rbxassetid://91599546902559",
            HEALTHY    = "rbxassetid://16708885643",
            INJURED_1  = "rbxassetid://16708864447",
            INJURED_2  = "rbxassetid://16708865327",
            INJURED_3  = "rbxassetid://16708873274",
            KNOCKED    = "rbxassetid://16708890164",
            HOOKED     = "rbxassetid://16708886164",
            DEAD       = "rbxassetid://16708889140",
            ESCAPED    = "rbxassetid://16802499767",
            DISCONNECT = "rbxassetid://16708892306",
        }
        local BLOODS = {ASSETS.INJURED_1, ASSETS.INJURED_2, ASSETS.INJURED_3}
        local tracked = {}
        local playerConnections = {}
        local systemConnections: {[string]: any} = {}
        local slots = {}
        local container = nil
        local survivorGui = nil
        local hudEnabled = true
        local roundActive = false
        local containerChildObserver = nil
        local watchedGuis = {}
        local function randomBlood() return BLOODS[math.random(1,#BLOODS)] end
        local function getStatus(player, entry)
            if not player then return nil end
            if entry and entry.isDead then return "DEAD" end
            if player:GetAttribute("IsDead") then if entry then entry.isDead = true end return "DEAD" end
            if player:GetAttribute("Escaped") or player:GetAttribute("HasEscaped") then return "ESCAPED" end
            local char = player.Character
            if char then
                if char:GetAttribute("IsDead") then if entry then entry.isDead = true end return "DEAD" end
                local isHooked = char:GetAttribute("IsHooked")
                local knocked  = char:GetAttribute("Knocked")
                local health   = char:GetAttribute("Health")
                local hookProg = char:GetAttribute("HookedProgress") or 0
                local hookCnt  = char:GetAttribute("HookCount") or 0
                if (isHooked and hookProg >= 100) or hookCnt >= 3 then if entry then entry.isDead = true end return "DEAD" end
                if isHooked then return "HOOKED" end
                if knocked then return "KNOCKED" end
                if health and health <= 0 then if entry then entry.isDead = true end return "DEAD" end
                if health and health < 50 then return "INJURED" end
                return "HEALTHY"
            else
                if player:GetAttribute("isspectating") then return "DISCONNECT" end
                if Utilities.IsSurvivorPlayer(player) then
                    if entry and entry.isDead then return "DEAD" end
                    return "DISCONNECT"
                end
                return "DISCONNECT"
            end
        end
        local function findContainer()
            for _, gui in ipairs(PlayerGui:GetChildren()) do
                if gui:IsA("ScreenGui") and gui.Enabled then
                    for _, child in ipairs(gui:GetChildren()) do
                        if child:IsA("Frame") and child:FindFirstChild("Survivor1") then
                            return gui, child
                        end
                    end
                end
            end
            return nil, nil
        end
        local function setupSlot(index, frame)
            if slots[index] then
                local slot = slots[index]
                if slot.connAvatar then slot.connAvatar:Disconnect() end
                if slot.connName then slot.connName:Disconnect() end
                local avatar = frame:FindFirstChildWhichIsA("ImageLabel")
                local nameLabel = frame:FindFirstChildWhichIsA("TextLabel")
                if not avatar or not nameLabel then return nil end
                slot.frame = frame; slot.avatar = avatar; slot.nameLabel = nameLabel
                slot.origAvatar = avatar.Image; slot.origName = nameLabel.Text
                local blood = avatar:FindFirstChild("blood")
                if not blood then
                    blood = Instance.new("ImageLabel")
                    blood.Name = "blood"
                    blood.Size = UDim2.new(1,0,1,0); blood.Position = UDim2.new(0,0,0,0)
                    blood.BackgroundTransparency = 1; blood.ZIndex = 4; blood.Visible = false; blood.ScaleType = Enum.ScaleType.Fit
                    blood.Parent = avatar
                end
                slot.blood = blood
                local statusIcon = avatar:FindFirstChild("StatusIcon")
                if not statusIcon then
                    statusIcon = Instance.new("ImageLabel")
                    statusIcon.Name = "StatusIcon"
                    statusIcon.Size = UDim2.new(1.2,0,1.2,0); statusIcon.Position = UDim2.new(-0.1,0,-0.1,0)
                    statusIcon.BackgroundTransparency = 1; statusIcon.ZIndex = 3; statusIcon.Visible = false; statusIcon.ScaleType = Enum.ScaleType.Fit
                    statusIcon.Parent = avatar
                end
                slot.statusIcon = statusIcon
                slot.connAvatar = avatar:GetPropertyChangedSignal("Image"):Connect(function()
                    if slot.userId then avatar.Image = ASSETS.SILHOUETTE end
                end)
                if not SPOOFER_MODE then
                    slot.connName = nameLabel:GetPropertyChangedSignal("Text"):Connect(function()
                        if slot.userId then
                            local entry = tracked[slot.userId]
                            if entry then nameLabel.Text = entry.name or "" end
                        end
                    end)
                else slot.connName = nil end
                avatar.Image = ASSETS.SILHOUETTE
                return slot
            end
            local avatar = frame:FindFirstChildWhichIsA("ImageLabel")
            local nameLabel = frame:FindFirstChildWhichIsA("TextLabel")
            if not avatar or not nameLabel then return nil end
            local origAvatar = avatar.Image; local origName = nameLabel.Text
            local blood = avatar:FindFirstChild("blood")
            if not blood then
                blood = Instance.new("ImageLabel")
                blood.Name = "blood"
                blood.Size = UDim2.new(1,0,1,0); blood.Position = UDim2.new(0,0,0,0)
                blood.BackgroundTransparency = 1; blood.ZIndex = 4; blood.Visible = false; blood.ScaleType = Enum.ScaleType.Fit
                blood.Parent = avatar
            end
            local statusIcon = avatar:FindFirstChild("StatusIcon")
            if not statusIcon then
                statusIcon = Instance.new("ImageLabel")
                statusIcon.Name = "StatusIcon"
                statusIcon.Size = UDim2.new(1.2,0,1.2,0); statusIcon.Position = UDim2.new(-0.1,0,-0.1,0)
                statusIcon.BackgroundTransparency = 1; statusIcon.ZIndex = 3; statusIcon.Visible = false; statusIcon.ScaleType = Enum.ScaleType.Fit
                statusIcon.Parent = avatar
            end
            local slotData = {
                frame = frame, avatar = avatar, nameLabel = nameLabel, blood = blood, statusIcon = statusIcon,
                origAvatar = origAvatar, origName = origName, userId = nil, connAvatar = nil, connName = nil,
            }
            slotData.connAvatar = avatar:GetPropertyChangedSignal("Image"):Connect(function()
                if slotData.userId then avatar.Image = ASSETS.SILHOUETTE end
            end)
            if not SPOOFER_MODE then
                slotData.connName = nameLabel:GetPropertyChangedSignal("Text"):Connect(function()
                    if slotData.userId then
                        local entry = tracked[slotData.userId]
                        if entry then nameLabel.Text = entry.name or "" end
                    end
                end)
            end
            avatar.Image = ASSETS.SILHOUETTE
            if not SPOOFER_MODE then nameLabel.Text = "" end
            slots[index] = slotData
            return slotData
        end
        local function restoreAllSlots()
            for _, slot in pairs(slots) do
                if slot.connAvatar then slot.connAvatar:Disconnect() end
                if slot.connName then slot.connName:Disconnect() end
                slot.avatar.Image = slot.origAvatar
                if not SPOOFER_MODE then slot.nameLabel.Text = slot.origName end
                slot.blood.Visible = false; slot.statusIcon.Visible = false
            end
        end
        local function updateSlot(index)
            local slot = slots[index]
            if not slot then return end
            local entry = slot.userId and tracked[slot.userId]
            if not entry then
                if not SPOOFER_MODE then slot.nameLabel.Text = "" end
                slot.avatar.Image = ASSETS.SILHOUETTE
                slot.blood.Visible = false; slot.statusIcon.Visible = false
                return
            end
            slot.nameLabel.Text = entry.name or ""
            slot.avatar.Image = ASSETS.SILHOUETTE
            local status = entry.status
            if status == "INJURED" then
                slot.blood.Image = entry.bloodIndex or randomBlood()
                slot.blood.Visible = true
            else slot.blood.Visible = false end
            local icon = ASSETS.HEALTHY
            if status == "KNOCKED" then icon = ASSETS.KNOCKED
            elseif status == "HOOKED" then icon = ASSETS.HOOKED
            elseif status == "DEAD" then icon = ASSETS.DEAD
            elseif status == "ESCAPED" then icon = ASSETS.ESCAPED
            elseif status == "DISCONNECT" then icon = ASSETS.DISCONNECT
            end
            slot.statusIcon.Image = icon
            slot.statusIcon.Visible = true
            slot.statusIcon.Size = UDim2.new(1.2,0,1.2,0)
            slot.statusIcon.Position = UDim2.new(-0.1,0,-0.1,0)
        end
        local function forceUpdate() for i=1,5 do if slots[i] then updateSlot(i) end end end
        local function findFreeSlot()
            for i=1,5 do
                local slotUsed = false
                for _, entry in pairs(tracked) do if entry.slotIndex == i then slotUsed = true; break end end
                if not slotUsed then return i end
            end
            return nil
        end
        local function clearAllPlayerConnections()
            for _, conns in pairs(playerConnections) do for _, c in ipairs(conns) do if c and c.Connected then c:Disconnect() end end end
            playerConnections = {}
        end
        local function addSurvivor(player)
            if not player then return end
            local entry = tracked[player.UserId]
            if entry then
                entry.name = player.Name; entry.player = player; entry.status = getStatus(player, entry)
                if entry.slotIndex and slots[entry.slotIndex] then slots[entry.slotIndex].userId = player.UserId; updateSlot(entry.slotIndex) end
                return
            end
            local slotIndex = findFreeSlot()
            if not slotIndex then return end
            if not slots[slotIndex] then return end
            entry = {
                name = player.Name, status = "HEALTHY", bloodIndex = randomBlood(), isDead = false,
                player = player, slotIndex = slotIndex,
            }
            entry.status = getStatus(player, entry)
            tracked[player.UserId] = entry
            slots[slotIndex].userId = player.UserId
            updateSlot(slotIndex)
        end
        local function removeSurvivor(player)
            local entry = tracked[player.UserId]
            if entry then
                if entry.slotIndex and slots[entry.slotIndex] then slots[entry.slotIndex].userId = nil end
                tracked[player.UserId] = nil
                if playerConnections[player.UserId] then
                    for _, c in ipairs(playerConnections[player.UserId]) do if c and c.Connected then c:Disconnect() end end
                    playerConnections[player.UserId] = nil
                end
            end
        end
        local function subscribeToPlayer(player)
            if playerConnections[player.UserId] then return end
            local conns = {}
            local function updateStatus()
                local entry = tracked[player.UserId]
                if entry then
                    local ns = getStatus(player, entry)
                    if entry.status ~= ns then
                        entry.status = ns
                        if ns == "INJURED" then entry.bloodIndex = randomBlood() end
                        if ns == "DEAD" then entry.isDead = true end
                        if entry.slotIndex then updateSlot(entry.slotIndex) end
                    end
                end
            end
            local function onAttrChanged() updateStatus() end
            table.insert(conns, player:GetAttributeChangedSignal("Escaped"):Connect(onAttrChanged))
            table.insert(conns, player:GetAttributeChangedSignal("HasEscaped"):Connect(onAttrChanged))
            table.insert(conns, player:GetAttributeChangedSignal("IsDead"):Connect(onAttrChanged))
            local ca = player.CharacterAdded:Connect(function(char)
                if not char then return end
                table.insert(conns, char:GetAttributeChangedSignal("IsHooked"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("Knocked"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("Health"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("HookedProgress"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("HookCount"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("IsDead"):Connect(onAttrChanged))
                updateStatus()
            end)
            table.insert(conns, ca)
            local cr = player.CharacterRemoving:Connect(function()
                local entry = tracked[player.UserId]
                if entry then
                    if entry.isDead then return end
                    if player:GetAttribute("Escaped") or player:GetAttribute("HasEscaped") then
                        entry.status = "ESCAPED"
                    else
                        entry.status = "DISCONNECT"; entry.player = nil
                    end
                    if entry.slotIndex then updateSlot(entry.slotIndex) end
                end
            end)
            table.insert(conns, cr)
            local tc = player:GetPropertyChangedSignal("Team"):Connect(function()
                if Utilities.IsSurvivorPlayer(player) then
                    if not tracked[player.UserId] then addSurvivor(player); subscribeToPlayer(player) end
                else removeSurvivor(player) end
            end)
            table.insert(conns, tc)
            playerConnections[player.UserId] = conns
            if player.Character then
                local char = player.Character
                table.insert(conns, char:GetAttributeChangedSignal("IsHooked"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("Knocked"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("Health"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("HookedProgress"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("HookCount"):Connect(onAttrChanged))
                table.insert(conns, char:GetAttributeChangedSignal("IsDead"):Connect(onAttrChanged))
                updateStatus()
            end
        end
        local function refreshSurvivors()
            for _, player in ipairs(Players:GetPlayers()) do
                if Utilities.IsSurvivorPlayer(player) then
                    if not tracked[player.UserId] then addSurvivor(player); subscribeToPlayer(player)
                    else
                        local entry = tracked[player.UserId]
                        entry.name = player.Name; entry.player = player; entry.status = getStatus(player, entry)
                        if entry.slotIndex and slots[entry.slotIndex] then slots[entry.slotIndex].userId = player.UserId; updateSlot(entry.slotIndex) end
                    end
                else
                    if tracked[player.UserId] then removeSurvivor(player) end
                end
            end
        end
        local function initPlayerTracking()
            clearAllPlayerConnections(); tracked = {}
            for _, player in ipairs(Players:GetPlayers()) do
                if not playerConnections[player.UserId .. "_team"] then
                    local tc = player:GetPropertyChangedSignal("Team"):Connect(function() refreshSurvivors() end)
                    playerConnections[player.UserId .. "_team"] = {tc}
                end
            end
            refreshSurvivors()
            if not playerConnections._added then
                local conn = Players.PlayerAdded:Connect(function(player)
                    local tc = player:GetPropertyChangedSignal("Team"):Connect(function() refreshSurvivors() end)
                    playerConnections[player.UserId .. "_team"] = {tc}
                    if Utilities.IsSurvivorPlayer(player) then addSurvivor(player); subscribeToPlayer(player) end
                end)
                playerConnections._added = {conn}
            end
            if not playerConnections._removing then
                local conn = Players.PlayerRemoving:Connect(function(player)
                    local entry = tracked[player.UserId]
                    if entry then
                        if not entry.isDead then entry.status = "DISCONNECT"; entry.player = nil; if entry.slotIndex then updateSlot(entry.slotIndex) end end
                    end
                    if playerConnections[player.UserId] then
                        for _, c in ipairs(playerConnections[player.UserId]) do if c and c.Connected then c:Disconnect() end end
                        playerConnections[player.UserId] = nil
                    end
                end)
                playerConnections._removing = {conn}
            end
        end
        local function resetHUD()
            restoreAllSlots(); slots = {}
            if containerChildObserver then containerChildObserver:Disconnect(); containerChildObserver = nil end
            survivorGui = nil; container = nil; roundActive = false
            clearAllPlayerConnections(); tracked = {}
            if playerConnections._added then playerConnections._added[1]:Disconnect() end
            if playerConnections._removing then playerConnections._removing[1]:Disconnect() end
            if playerConnections._team then for _, conn in pairs(playerConnections._team) do if conn and conn.Connected then conn:Disconnect() end end end
            playerConnections = {}
        end
        local function applyHUD(gui, cont)
            if not hudEnabled or not gui or not cont then return end
            restoreAllSlots(); slots = {}
            survivorGui = gui; container = cont
            for i=1,5 do local frame = container:FindFirstChild("Survivor" .. i) if frame then setupSlot(i, frame) end end
            if containerChildObserver then containerChildObserver:Disconnect() end
            containerChildObserver = container.ChildAdded:Connect(function(child)
                if child:IsA("Frame") and child.Name and child.Name:match("Survivor%d") then
                    local index = tonumber(child.Name:match("%d+"))
                    if index then setupSlot(index, child); if slots[index] and slots[index].userId then updateSlot(index) end end
                end
            end)
            if not roundActive then roundActive = true; initPlayerTracking() else refreshSurvivors() end
            for userId, entry in pairs(tracked) do
                if entry.slotIndex and slots[entry.slotIndex] then slots[entry.slotIndex].userId = userId; updateSlot(entry.slotIndex)
                else local free = findFreeSlot() if free then entry.slotIndex = free; slots[free].userId = userId; updateSlot(free) end end
            end
            forceUpdate()
        end
        local function tryApplyFromGui(gui)
            if not hudEnabled then return false end
            if not gui.Enabled then return false end
            for _, child in ipairs(gui:GetChildren()) do
                if child:IsA("Frame") and child:FindFirstChild("Survivor1") then
                    applyHUD(gui, child); return true
                end
            end
            return false
        end
        local function watchGui(gui)
            if not gui:IsA("ScreenGui") then return end
            if watchedGuis[gui] then return end
            local enabledConn = gui:GetPropertyChangedSignal("Enabled"):Connect(function()
                if not tryApplyFromGui(gui) then
                    task.spawn(function()
                        task.wait(0.15)
                        tryApplyFromGui(gui)
                    end)
                end
            end)
            local childAddedConn = gui.ChildAdded:Connect(function() tryApplyFromGui(gui) end)
            watchedGuis[gui] = {enabledConn, childAddedConn}
            tryApplyFromGui(gui)
        end
        local function unwatchGui(gui)
            local conns = watchedGuis[gui]
            if conns then for _, c in ipairs(conns) do if c and c.Connected then c:Disconnect() end end; watchedGuis[gui] = nil end
        end
        local function unwatchAllGuis()
            for gui, _ in pairs(watchedGuis) do
                local conns = watchedGuis[gui]
                for _, c in ipairs(conns) do if c and c.Connected then c:Disconnect() end end
            end
            watchedGuis = {}
        end
        local function onGuiAdded(gui)
            if not hudEnabled then return end
            if not gui:IsA("ScreenGui") then return end
            watchGui(gui)
        end
        local function onGuiRemoved(gui)
            if not hudEnabled then return end
            unwatchGui(gui)
            if gui == survivorGui then resetHUD() end
        end
        local function onRoundActiveChanged()
            if not hudEnabled then return end
            local active = LocalPlayer:GetAttribute("RoundActive") == true
            if active then
                local gui, cont = findContainer()
                if gui and cont then applyHUD(gui, cont) end
            else
                if survivorGui then resetHUD() end
            end
        end
        local function startHUD()
            if not hudEnabled then return end
            if not systemConnections.guiAdded then systemConnections.guiAdded = PlayerGui.ChildAdded:Connect(onGuiAdded) end
            if not systemConnections.guiRemoved then systemConnections.guiRemoved = PlayerGui.ChildRemoved:Connect(onGuiRemoved) end
            if not systemConnections.roundObserver then
                if LocalPlayer:GetAttribute("RoundActive") ~= nil then
                    systemConnections.roundObserver = LocalPlayer:GetAttributeChangedSignal("RoundActive"):Connect(onRoundActiveChanged)
                end
            end
            if not systemConnections.deathRemote then
                local deathRemote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Game") and ReplicatedStorage.Remotes.Game:FindFirstChild("death")
                if deathRemote then
                    systemConnections.deathRemote = deathRemote.OnClientEvent:Connect(function(...)
                        local args = {...}
                        local player = nil
                        for _, arg in ipairs(args) do
                            if typeof(arg) == "Instance" and arg:IsA("Player") then
                                player = arg
                                break
                            elseif typeof(arg) == "number" then
                                player = Players:GetPlayerByUserId(arg)
                                if player then break end
                            elseif typeof(arg) == "string" then
                                player = Players:FindFirstChild(arg)
                                if player then break end
                            end
                        end
                        if player and tracked[player.UserId] then
                            local entry = tracked[player.UserId]
                            entry.status = "DEAD"
                            entry.isDead = true
                            if entry.slotIndex then updateSlot(entry.slotIndex) end
                        end
                    end)
                end
            end
            for _, gui in ipairs(PlayerGui:GetChildren()) do if gui:IsA("ScreenGui") then watchGui(gui) end end
        end
        local function stopHUD()
            hudEnabled = false
            if systemConnections.guiAdded then systemConnections.guiAdded:Disconnect(); systemConnections.guiAdded = nil end
            if systemConnections.guiRemoved then systemConnections.guiRemoved:Disconnect(); systemConnections.guiRemoved = nil end
            if systemConnections.roundObserver then systemConnections.roundObserver:Disconnect(); systemConnections.roundObserver = nil end
            if systemConnections.deathRemote then systemConnections.deathRemote:Disconnect(); systemConnections.deathRemote = nil end
            unwatchAllGuis(); resetHUD()
        end
        self._KillerStop = stopHUD
        startHUD()
    end

    local function KillerStop()
        if self._killerEngine then
            self._KillerStop()
            self._killerEngine = nil
        end
    end

    local function isSurvivorRole()
        return Utilities.IsSurvivorTeam() == true
    end
    local function activateMode(mode)
        if self._currentMode == mode then return end
        if self._currentMode == "survivor" then SurvivorStop() end
        if self._currentMode == "killer" then KillerStop() end
        self._currentMode = mode
        if not self._masterEnabled then return end
        if mode == "survivor" then SurvivorStart() end
        if mode == "killer" then KillerStart() end
    end
    local function refreshMode()
        if not self._masterEnabled then return end
        if isSurvivorRole() then
            activateMode("survivor")
        else
            activateMode("killer")
        end
    end

    function self:Toggle(state)
        if self.Enabled == state then return end
        self.Enabled = state
        if state then
            self._masterEnabled = true
            if not self._teamConn then
                self._teamConn = LocalPlayer:GetPropertyChangedSignal("Team"):Connect(refreshMode)
            end
            refreshMode()
            if not self._userInputConn then
                self._userInputConn = UserInputService.InputBegan:Connect(function(input, gp)
                    if gp then return end
                    if input.KeyCode == Enum.KeyCode.H then
                        if self._masterEnabled then
                            self._masterEnabled = false
                            if self._currentMode == "survivor" then SurvivorStop() end
                            if self._currentMode == "killer" then KillerStop() end
                            self._currentMode = nil
                        else
                            self._masterEnabled = true
                            refreshMode()
                        end
                    end
                end)
            end
        else
            self._masterEnabled = false
            if self._currentMode == "survivor" then SurvivorStop() end
            if self._currentMode == "killer" then KillerStop() end
            self._currentMode = nil
            if self._teamConn then
                self._teamConn:Disconnect()
                self._teamConn = nil
            end
            if self._userInputConn then
                self._userInputConn:Disconnect()
                self._userInputConn = nil
            end
        end
    end

    function self:Cleanup()
        if self.Enabled then self:Toggle(false) end
        if self._survivorEngine then SurvivorStop() end
        if self._killerEngine then KillerStop() end
        if self._teamConn then self._teamConn:Disconnect(); self._teamConn = nil end
        if self._userInputConn then self._userInputConn:Disconnect(); self._userInputConn = nil end
        self._masterEnabled = false
        self._currentMode = nil
    end

    return self
end

local WatermarkManager = {}
WatermarkManager.__index = WatermarkManager

function WatermarkManager.new()
    local self = setmetatable({}, WatermarkManager)
    self.Enabled = false
    self.Position = Config.Watermark.Position
    self.Size = Config.Watermark.Size
    self.Color = Config.Watermark.Color
    self.Font = Config.Watermark.Font
    self.TextObj = nil
    self.Connection = nil
    self.fps = 60
    self.ping = 0
    self.lastUpdate = 0
    self.executorName = self:getExecutor()
    self.PlayerRemovingConn = nil
    return self
end

function WatermarkManager:getExecutor()
    local okEnv, env = pcall(function() return getgenv() end)
    if not okEnv or type(env) ~= "table" then env = _G end
    for _, n in ipairs({"identifyexecutor", "getexecutorname"}) do
        local fn = env[n]
        if type(fn) ~= "function" then fn = _G[n] end
        if type(fn) == "function" then
            local ok, v = pcall(fn)
            if ok and v and v ~= "" then return v end
        end
    end
    for k, v in pairs({Fluxus="fluxus", Delta="delta", Wave="wave", Solara="solara", Celery="celery", CodeX="codex"}) do
        if env[v] then return k end
    end
    return "Executor"
end

function WatermarkManager:CreateText()
    if self.TextObj then pcall(function() self.TextObj:Remove() end); self.TextObj = nil end
    local txt = Drawing.new("Text")
    txt.Visible = false
    txt.Outline = true
    txt.Font = self.Font
    txt.Size = self.Size
    txt.Color = self.Color
    self.TextObj = txt
end

function WatermarkManager:UpdateText()
    if not self.Enabled or not self.TextObj then return end
    local now = tick()
    if now - self.lastUpdate >= 0.1 then
        self.lastUpdate = now
        self.TextObj.Text = string.format("%s  |  %.0f FPS  |  %.0f ms", self.executorName, self.fps, self.ping)
    end
    local vp = Workspace.CurrentCamera.ViewportSize
    local tb = self.TextObj.TextBounds
    local margin = 16
    local x = (self.Position == "Top Right" or self.Position == "Bottom Right") and (vp.X - tb.X - margin) or margin
    local y = (self.Position == "Bottom Right" or self.Position == "Bottom Left") and (vp.Y - tb.Y - margin) or margin
    self.TextObj.Position = Vector2.new(x, y)
end

function WatermarkManager:StartLoop()
    if self.Connection then return end
    self.Connection = RunService.RenderStepped:Connect(function(dt)
        if dt > 0 then self.fps = self.fps + (1/dt - self.fps) * 0.1 end
        local np = 0
        pcall(function() np = LocalPlayer:GetNetworkPing() * 1000 end)
        if np == 0 then
            pcall(function()
                local stats = game:GetService("Stats")
                local network = stats:FindFirstChild("Network")
                local item = network and network:FindFirstChild("ServerStatsItem") and network.ServerStatsItem:FindFirstChild("Data Ping")
                if item then np = item:GetValue() end
            end)
        end
        self.ping = self.ping + (np - self.ping) * 0.15
        self:UpdateText()
    end)
end

function WatermarkManager:Toggle(state)
    if self.Enabled == state then return end
    self.Enabled = state
    if state then
        if not self.TextObj then self:CreateText() end
        self.TextObj.Visible = true
        self:StartLoop()
        if not self.PlayerRemovingConn then
            self.PlayerRemovingConn = Players.PlayerRemoving:Connect(function(player)
                if player == LocalPlayer then self:Cleanup() end
            end)
        end
    else
        if self.TextObj then self.TextObj.Visible = false end
        if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
        if self.PlayerRemovingConn then self.PlayerRemovingConn:Disconnect(); self.PlayerRemovingConn = nil end
    end
end

function WatermarkManager:IsEnabled() return self.Enabled end
function WatermarkManager:SetPosition(pos) self.Position = pos; Config.Watermark.Position = pos end
function WatermarkManager:SetSize(size) self.Size = size; Config.Watermark.Size = size; if self.TextObj then self.TextObj.Size = size end end
function WatermarkManager:SetColor(color) self.Color = color; Config.Watermark.Color = color; if self.TextObj then self.TextObj.Color = color end end

function WatermarkManager:Cleanup()
    if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
    if self.PlayerRemovingConn then self.PlayerRemovingConn:Disconnect(); self.PlayerRemovingConn = nil end
    if self.TextObj then pcall(function() self.TextObj:Remove() end); self.TextObj = nil end
    self.Enabled = false
end

local KillerConeManager = {}
KillerConeManager.__index = KillerConeManager

function KillerConeManager.new()
    local self = setmetatable({}, KillerConeManager)
    self.Enabled = false
    self.Killer = nil
    self.Folder = nil
    self.DashParts = {}
    self.HeartbeatConn = nil
    self.UpdateKillerConnections = {}
    self.Settings = Config.Visual.KillerCone
    self:SetupAutoUpdate()
    return self
end

function KillerConeManager:FindKillerRecursive(container)
    for _, child in ipairs(container:GetChildren()) do
        if child:IsA("Model") and child:FindFirstChild("HumanoidRootPart") then
            if child:FindFirstChild("Killerost", true) or child:FindFirstChild("Lookscriptkiller", true) then
                return child
            end
        end
        local found = self:FindKillerRecursive(child)
        if found then return found end
    end
    return nil
end

function KillerConeManager:FindKiller()
    local localChar = LocalPlayer.Character
    if localChar then
        if localChar:FindFirstChild("Killerost", true) or localChar:FindFirstChild("Lookscriptkiller", true) then
            return localChar
        end
    end
    return self:FindKillerRecursive(Workspace)
end

function KillerConeManager:UpdateKiller()
    local newKiller = self:FindKiller()
    if newKiller ~= self.Killer then
        self.Killer = newKiller
    end
end

function KillerConeManager:SetupAutoUpdate()
    local conn1 = Workspace.ChildAdded:Connect(function(child)
        if child:IsA("Model") then
            task.wait(0.5)
            if self.Enabled then self:UpdateKiller() end
        end
    end)
    table.insert(self.UpdateKillerConnections, conn1)
    local conn2 = Workspace.ChildRemoved:Connect(function(child)
        if child == self.Killer then
            task.wait(0.5)
            if self.Enabled then self:UpdateKiller() end
        end
    end)
    table.insert(self.UpdateKillerConnections, conn2)
    local conn3 = LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.5)
        if self.Enabled then self:UpdateKiller() end
    end)
    table.insert(self.UpdateKillerConnections, conn3)
    local events = {
        "ReplicatedStorage.Remotes.Round",
        "ReplicatedStorage.Remotes.Game.loadcharevent",
        "ReplicatedStorage.Remotes.Game.cutsceneEnd",
        "ReplicatedStorage.Remotes.Game.cutsceneEnd2",
        "ReplicatedStorage.Remotes.Game.cutsceneEndwithownchar",
        "ReplicatedStorage.Remotes.Game.Loadedevent",
        "ReplicatedStorage.Remotes.Game.Loaded",
    }
    for _, path in ipairs(events) do
        local remote = Utilities.FindByPath(game, path)
        if remote and remote:IsA("RemoteEvent") then
            local conn = remote.OnClientEvent:Connect(function()
                task.wait(1)
                if self.Enabled then self:UpdateKiller() end
            end)
            table.insert(self.UpdateKillerConnections, conn)
        end
    end
    task.spawn(function()
        while not self.Disposed do
            task.wait(5)
            if self.Enabled and (not self.Killer or not self.Killer.Parent) then
                self:UpdateKiller()
            end
        end
    end)
end

function KillerConeManager:CreateDashPart()
    local part = Instance.new("Part")
    part.Anchored = true
    part.CanCollide = false
    part.Material = Enum.Material.Neon
    part.Color = self.Settings.Color
    part.Transparency = self.Settings.Transparency
    part.Size = Vector3.new(self.Settings.DashWidth, 0.02, self.Settings.DashLength)
    part.Parent = self.Folder
    local light = Instance.new("PointLight")
    light.Color = self.Settings.Color
    light.Brightness = 0.5
    light.Range = 0.3
    light.Parent = part
    return part
end

function KillerConeManager:SetupFolderAndParts()
    if self.Folder then self.Folder:Destroy() end
    self.Folder = Instance.new("Folder")
    self.Folder.Name = "KillerAttackConeOutline"
    self.Folder.Parent = Workspace
    self.DashParts = {}
    for i = 1, self.Settings.DashCount do
        self.DashParts[i] = self:CreateDashPart()
    end
end

function KillerConeManager:RotateY(vec, angle)
    local cosA = math.cos(angle)
    local sinA = math.sin(angle)
    return Vector3.new(
        vec.X * cosA - vec.Z * sinA,
        0,
        vec.X * sinA + vec.Z * cosA
    )
end

function KillerConeManager:UpdateCone()
    if not self.Enabled then return end
    if not self.Killer or not self.Killer.Parent then
        for _, part in ipairs(self.DashParts) do
            part.Transparency = 1
            part.CFrame = CFrame.new(0, -1000, 0)
        end
        return
    end
    local root = self.Killer:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local center = root.Position
    local look = root.CFrame.LookVector
    local floorY = center.Y
    for _, child in ipairs(self.Killer:GetChildren()) do
        if child:IsA("BasePart") and child.Position.Y < floorY then
            floorY = child.Position.Y
        end
    end
    floorY = floorY + self.Settings.HeightOffset
    local halfAngle = math.rad(self.Settings.Angle / 2)
    local dirCenter = look.Unit
    local dirLeft = self:RotateY(dirCenter, -halfAngle)
    local dirRight = self:RotateY(dirCenter, halfAngle)
    local arcLength = self.Settings.Range * 2 * halfAngle
    local totalLength = 2 * self.Settings.Range + arcLength
    local step = totalLength / self.Settings.DashCount
    local points = {}
    for i = 1, self.Settings.DashCount do
        local dist = i * step
        local pos, tangent
        if dist <= self.Settings.Range then
            local t = dist / self.Settings.Range
            pos = center + dirLeft * (t * self.Settings.Range)
            tangent = dirLeft
        elseif dist <= self.Settings.Range + arcLength then
            local t = (dist - self.Settings.Range) / arcLength
            local angle = -halfAngle + t * 2 * halfAngle
            local dir = self:RotateY(dirCenter, angle)
            pos = center + dir * self.Settings.Range
            tangent = self:RotateY(dirCenter, angle + math.pi/2)
        else
            local t = (dist - (self.Settings.Range + arcLength)) / self.Settings.Range
            pos = center + dirRight * ((1 - t) * self.Settings.Range)
            tangent = -dirRight
        end
        pos = Vector3.new(pos.X, floorY, pos.Z)
        table.insert(points, {pos = pos, tangent = tangent.Unit})
    end
    for i, part in ipairs(self.DashParts) do
        if i <= #points then
            local data = points[i]
            part.CFrame = CFrame.lookAt(data.pos, data.pos + data.tangent)
            part.Transparency = self.Settings.Transparency
        else
            part.Transparency = 1
            part.CFrame = CFrame.new(0, -1000, 0)
        end
    end
end

function KillerConeManager:Start()
    if self.Enabled then return end
    self.Enabled = true
    self:UpdateKiller()
    self:SetupFolderAndParts()
    if self.HeartbeatConn then self.HeartbeatConn:Disconnect() end
    self.HeartbeatConn = RunService.Heartbeat:Connect(function()
        self:UpdateCone()
    end)
end

function KillerConeManager:Stop()
    self.Enabled = false
    if self.HeartbeatConn then
        self.HeartbeatConn:Disconnect()
        self.HeartbeatConn = nil
    end
    if self.Folder then
        self.Folder:Destroy()
        self.Folder = nil
    end
    self.DashParts = {}
    self.Killer = nil
end

function KillerConeManager:Toggle(state)
    if state then self:Start() else self:Stop() end
    Config.Visual.KillerCone.Enabled = state
end

function KillerConeManager:Cleanup()
    self.Disposed = true
    self:Stop()
    for _, conn in ipairs(self.UpdateKillerConnections) do pcall(conn.Disconnect, conn) end
    self.UpdateKillerConnections = {}
end

local KeybindManager = {}
KeybindManager.__index = KeybindManager
function KeybindManager.new() local self = setmetatable({}, KeybindManager) self.Binds = {} return self end
function KeybindManager:Register(name,key,callback,mode) self.Binds[name] = {Key = key, Callback = callback, Mode = mode or "Press"} end
function KeybindManager:Setup()
    UserInputService.InputBegan:Connect(function(input,gp)
        if gp then return end
        for _, bind in pairs(self.Binds) do
            if input.KeyCode.Name == bind.Key then
                if bind.Mode == "Press" then bind.Callback()
                elseif bind.Mode == "Toggle" then bind.Callback() end
            end
        end
    end)
end

local movementManager = MovementManager.new()
local espManager = ESPManager.new()
local combatManager = CombatManager.new()
local survivorAbilities = SurvivorAbilities.new()
local killerAbilities = KillerAbilities.new()
local visualEffects = VisualEffects.new()
local environmentManager = EnvironmentManager.new()
local killerInfoManager = KillerInfoManager.new()
local cameraManager = CameraManager.new()
local teleportManager = TeleportManager.new()
local funFeatures = FunFeatures.new()
local streamerManager = StreamerManager.new()
local hudManager = HUDManager.new()
local watermarkManager = WatermarkManager.new()
local keybindManager = KeybindManager.new()
local killerConeManager = KillerConeManager.new()

if visualEffects and visualEffects.StartBackgroundLoops then pcall(function() visualEffects:StartBackgroundLoops() end) end

local RuntimeRunning = true
local RuntimeConnections = {}

local KEY_TELEPORT = "T"
local KEY_FAKEPARRY = "G"
local KEY_QUICKREPAIR = "R"
local KEY_EMOTE = "B"

RuntimeConnections.ShiftLock = RunService.RenderStepped:Connect(function()
    if not Config.ShiftLock.Enabled then return end
    local char = LocalPlayer.Character
    if not char then return end
    local root = Utilities.GetCharacterRoot(char)
    local cam = Workspace.CurrentCamera
    if root and cam then
        local look = cam.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude > 0 then
            flat = flat.Unit
            root.CFrame = CFrame.new(root.Position, root.Position + flat)
        end
    end
end)

RuntimeConnections.Input = UserInputService.InputBegan:Connect(function(input, gp)
    if gp or not RuntimeRunning then return end

    if input.KeyCode.Name == KEY_TELEPORT and Config.Movement.Teleport.Enabled then
        movementManager:TeleportForward()
    end

    if input.KeyCode.Name == KEY_FAKEPARRY then
        local wasEnabled = Config.Survivor.FakeParry.Enabled
        if not wasEnabled then
            survivorAbilities:ToggleFakeParry(true)
            task.delay(1, function() survivorAbilities:ToggleFakeParry(false) end)
        else
            survivorAbilities:ToggleFakeParry(false)
            survivorAbilities:ToggleFakeParry(true)
            task.delay(1, function()
                if not Config.Survivor.FakeParry.Enabled then survivorAbilities:ToggleFakeParry(false) end
            end)
        end
    end

    if input.KeyCode.Name == KEY_QUICKREPAIR then
        survivorAbilities:ExecuteQuickRepair()
    end

    if input.KeyCode.Name == KEY_EMOTE and survivorAbilities.EmoteWheel.Enabled then
        survivorAbilities:ToggleEmoteMenu()
    end

    local escapeKey = Config.Survivor.AutoEscape.Keybind
    if escapeKey and escapeKey ~= "" and input.KeyCode.Name == escapeKey then
        survivorAbilities:ExecuteAutoEscape()
    end

    local downedKey = Config.Survivor.DownedFire.Keybind
    if downedKey and downedKey ~= "" and input.KeyCode.Name == downedKey then
        survivorAbilities:ToggleDownedFire(not survivorAbilities.DownedFire.Enabled)
    end

    local palletKey = Config.Survivor.PalletMagnet.Keybind
    if palletKey and palletKey ~= "" and input.KeyCode.Name == palletKey then
        if survivorAbilities.PalletMagnet.Enabled then
            survivorAbilities:DropPallet()
        end
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 and survivorAbilities.DownedFire.Enabled then
        local weapon = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Twist of Fate")
        if weapon then
            local remote = ReplicatedStorage:FindFirstChild("Remotes")
                and ReplicatedStorage.Remotes:FindFirstChild("Items")
                and ReplicatedStorage.Remotes.Items:FindFirstChild("Twist of Fate")
                and ReplicatedStorage.Remotes.Items["Twist of Fate"]:FindFirstChild("Fire")
            if remote then
                local dir = Workspace.CurrentCamera.CFrame.LookVector
                pcall(function()
                    remote:FireServer(weapon, dir)
                end)
            end
        end
    end
end)

local Engine = {
    Config = Config,
    Utilities = Utilities,
    movementManager = movementManager,
    espManager = espManager,
    combatManager = combatManager,
    survivorAbilities = survivorAbilities,
    killerAbilities = killerAbilities,
    visualEffects = visualEffects,
    environmentManager = environmentManager,
    killerInfoManager = killerInfoManager,
    cameraManager = cameraManager,
    teleportManager = teleportManager,
    funFeatures = funFeatures,
    streamerManager = streamerManager,
    hudManager = hudManager,
    watermarkManager = watermarkManager,
    keybindManager = keybindManager,
    killerConeManager = killerConeManager,
    SkillCheckModule = SkillCheckModule,
}

Engine.Shutdown = function()
    if not RuntimeRunning then return end
    RuntimeRunning = false
    for _, conn in pairs(RuntimeConnections) do
        pcall(function() conn:Disconnect() end)
    end
    RuntimeConnections = {}
    local cleanups = {
        function() movementManager:Cleanup() end,
        function() espManager:Cleanup() end,
        function() combatManager:Cleanup() end,
        function() survivorAbilities:Cleanup() end,
        function() killerAbilities:Cleanup() end,
        function() visualEffects:Cleanup() end,
        function() environmentManager:Cleanup() end,
        function() killerInfoManager:Cleanup() end,
        function() cameraManager:Cleanup() end,
        function() teleportManager:Cleanup() end,
        function() funFeatures:Cleanup() end,
        function() streamerManager:cleanup() end,
        function() watermarkManager:Cleanup() end,
        function() hudManager:Cleanup() end,
        function() killerConeManager:Cleanup() end,
        function() SkillCheckModule:Cleanup() end,
    }
    for _, cleanup in ipairs(cleanups) do
        pcall(cleanup)
    end
end

return Engine
end)()

--==============================================================
-- Particle Auras (asset models, restored from the original build)
--==============================================================
AssetAura = (function()
    local auraActive = false
    local auraColor = Color3.fromRGB(255, 255, 255)
    local particle_aura = nil
    local particles = {}
    local particle_aura_connection = nil
    local particle_auras = {}
    local particle_aura_loading = {}
    local selected = "starlight"
    local ids = {
        starlight = "134645216613107",
        heavenly = "139300897520961",
        ribbon = "132069507632161",
        sakura = "81755778619404",
        seraph = "97658130917593",
        wind = "80694081850877",
        flow = "119913533725648",
        star = "73754563740680",
    }
    local names = { "starlight", "heavenly", "ribbon", "sakura", "seraph", "wind", "flow", "star" }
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
            elseif cls == "ParticleEmitter" or cls == "Beam" or cls == "Trail" then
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

local COLOR_BY_NAME = {
    White = Color3.fromRGB(255, 255, 255),
    Black = Color3.fromRGB(0, 0, 0),
    Red = Color3.fromRGB(255, 0, 0),
    Green = Color3.fromRGB(0, 255, 0),
    Blue = Color3.fromRGB(0, 110, 255),
    Yellow = Color3.fromRGB(255, 220, 0),
    Cyan = Color3.fromRGB(0, 255, 255),
    Magenta = Color3.fromRGB(255, 0, 255),
    Purple = Color3.fromRGB(127, 0, 255),
    Pink = Color3.fromRGB(255, 120, 190),
    Orange = Color3.fromRGB(255, 140, 0),
    Lime = Color3.fromRGB(160, 255, 60),
    Gold = Color3.fromRGB(255, 200, 60),
    Teal = Color3.fromRGB(0, 180, 170),
    Violet = Color3.fromRGB(170, 90, 255),
}

applyState = function()
    if stopped then return end
    local E = ENGINE
    if not E then return end
    local Cfg = E.Config
    local mm = E.movementManager
    local esp = E.espManager
    local cm = E.combatManager
    local sa = E.survivorAbilities
    local ka = E.killerAbilities
    local ve = E.visualEffects
    local env = E.environmentManager
    local tm = E.teleportManager
    local fun = E.funFeatures
    local st = E.streamerManager
    local wm = E.watermarkManager
    local cam = E.cameraManager
    local sc = Cfg.Survivor.SkillCheck
    local mem = _applyLast

    local function bool(key, fn)
        local v = state[key] == true
        local p = mem[key]
        if p == v then return end
        mem[key] = v
        if p == nil and not v then return end
        fn(v)
    end
    local function num(key, default, fn)
        local v = tonumber(state[key]) or default
        if mem[key] == v then return end
        mem[key] = v
        fn(v)
    end
    local function str(key, default, fn)
        local v = tostring(state[key] or default)
        if mem[key] == v then return end
        mem[key] = v
        fn(v)
    end
    local function color(key, default, fn)
        local name = tostring(state[key] or default)
        if mem[key] == name then return end
        mem[key] = name
        local c = COLOR_BY_NAME[name] or COLOR_BY_NAME[default] or Color3.new(1, 1, 1)
        fn(c)
    end

    --==========================================================
    -- ESP
    --==========================================================
    bool("espSurvivors", function(v) Cfg.ESP.SurvivorsActive = v; esp:ToggleSurvivor(v) end)
    bool("espKillers", function(v) Cfg.ESP.KillerActive = v; esp:ToggleKiller(v) end)
    bool("espGen", function(v) Cfg.ESP.GenActive = v; esp:ToggleGen(v) end)
    bool("espPallet", function(v) Cfg.ESP.PalletsActive = v; esp:TogglePallet(v) end)
    bool("espTracers", function(v) Cfg.ESP.TracersActive = v; esp:ToggleTracers(v) end)
    bool("espGenProgress", function(v) Cfg.ESP.GenProgressActive = v; esp:UpdateGenProgress(v) end)
    color("espSurvivorColor", "Green", function(c) Cfg.ESP.SurvivorColor = c; esp:RefreshHighlights() end)
    color("espKillerColor", "Red", function(c) Cfg.ESP.KillerColor = c; esp:RefreshHighlights() end)
    color("espGenColor", "Cyan", function(c) Cfg.ESP.GenColor = c; esp:UpdateGenESP() end)
    color("espPalletColor", "Purple", function(c) Cfg.ESP.PalletColor = c; esp:UpdatePalletESP() end)
    color("espProgressColor", "White", function(c)
        Cfg.ESP.GenProgressColor = c
        if Cfg.ESP.GenProgressActive then esp:UpdateGenProgress(true) end
    end)

    --==========================================================
    -- Movement
    --==========================================================
    bool("fly", function(v) Cfg.Movement.Fly.Enabled = v; mm:ToggleFly(v) end)
    num("flySpeed", 60, function(v) Cfg.Movement.Fly.Speed = v; mm.Fly.Speed = v end)
    bool("noclip", function(v) Cfg.Movement.NoClip.Enabled = v; mm:ToggleNoClip(v) end)
    bool("godMode", function(v) Cfg.Movement.GodMode.Enabled = v; mm:ToggleGodMode(v) end)
    bool("teleportForward", function(v) Cfg.Movement.Teleport.Enabled = v; mm.Teleport.Enabled = v end)
    num("teleportDistance", 50, function(v) Cfg.Movement.Teleport.Distance = v; mm.Teleport.Distance = v end)
    bool("spinbot", function(v) Cfg.Movement.Spinbot.Enabled = v; mm:ToggleSpinbot(v) end)
    num("spinbotSpeed", 10, function(v) Cfg.Movement.Spinbot.Speed = v; mm.Spinbot.Speed = v end)
    bool("headStalker", function(v) Cfg.Movement.HeadStalker.Enabled = v; mm:ToggleHeadStalker(v) end)
    num("headStalkerHeight", 3, function(v) Cfg.Movement.HeadStalker.HeightOffset = v; mm.HeadStalker.HeightOffset = v end)
    bool("backStalker", function(v) Cfg.Movement.BackStalker.Enabled = v; mm:ToggleBackStalker(v) end)
    num("backStalkerDistance", 5, function(v) Cfg.Movement.BackStalker.Distance = v; mm.BackStalker.Distance = v end)
    num("backStalkerHeight", 2, function(v) Cfg.Movement.BackStalker.HeightOffset = v; mm.BackStalker.HeightOffset = v end)
    bool("speedGlitch", function(v) Cfg.Survivor.SpeedGlitch.Enabled = v; mm:ToggleSpeedGlitch(v) end)
    num("speedGlitchValue", 60, function(v) Cfg.Survivor.SpeedGlitch.Value = v; mm.SpeedGlitch.Value = v end)
    bool("superJump", function(v) Cfg.Survivor.SuperJump.Enabled = v; mm:ToggleSuperJump(v) end)
    num("superJumpPower", 100, function(v) Cfg.Survivor.SuperJump.Power = v; mm.SuperJump.Power = v end)
    bool("moonwalk", function(v) mm:ToggleMoonwalk(v) end)
    num("walkSpeed", 16, function(v) Cfg.Survivor.WalkSpeed = v; mm:SetWalkSpeed(v) end)
    num("vaultSpeed", 1, function(v) Cfg.Survivor.VaultSpeed = v; mm:SetVaultSpeed(v) end)

    --==========================================================
    -- Combat (aimbot / chams / crosshair / kill aura)
    --==========================================================
    bool("aimbot", function(v) Cfg.Combat.Aimbot.Enabled = v; cm:ToggleAimbot(v) end)
    num("aimbotSmoothness", 10, function(v) Cfg.Combat.Aimbot.Smoothness = v; cm.Aimbot.Smoothness = v end)
    num("aimbotFov", 50, function(v) Cfg.Combat.Aimbot.FOV = v; cm.Aimbot.FOV = v end)
    bool("aimbotTeamCheck", function(v) Cfg.Combat.Aimbot.TeamCheck = v; cm.Aimbot.TeamCheck = v end)
    bool("aimbotVisibleCheck", function(v) Cfg.Combat.Aimbot.VisibleCheck = v; cm.Aimbot.VisibleCheck = v end)
    bool("chams", function(v) Cfg.Combat.Chams.Enabled = v; cm:ToggleChams(v) end)
    color("chamsColor", "Magenta", function(c)
        Cfg.Combat.Chams.Color = c
        cm.Chams.Color = c
        for _, h in pairs(cm.Chams.Players) do
            if h then h.FillColor = c; h.OutlineColor = c end
        end
    end)
    num("chamsTransparency", 0.3, function(v)
        Cfg.Combat.Chams.Transparency = v
        cm.Chams.Transparency = v
        for _, h in pairs(cm.Chams.Players) do
            if h then h.FillTransparency = v end
        end
    end)
    bool("customCrosshair", function(v) Cfg.Combat.CustomCrosshairs.Enabled = v; cm:ToggleCrosshair(v) end)
    str("crosshairType", "Dot", function(v) Cfg.Combat.CustomCrosshairs.Type = v; cm.Crosshair.Type = v; cm:UpdateCrosshair() end)
    num("crosshairSize", 8, function(v) Cfg.Combat.CustomCrosshairs.Size = v; cm.Crosshair.Size = v; cm:UpdateCrosshair() end)
    color("crosshairColor", "Red", function(c) Cfg.Combat.CustomCrosshairs.Color = c; cm.Crosshair.Color = c; cm:UpdateCrosshair() end)
    num("crosshairGap", 3, function(v) Cfg.Combat.CustomCrosshairs.Gap = v; cm.Crosshair.Gap = v; cm:UpdateCrosshair() end)
    num("crosshairThickness", 1, function(v) Cfg.Combat.CustomCrosshairs.Thickness = v; cm.Crosshair.Thickness = v; cm:UpdateCrosshair() end)
    bool("crosshairOutline", function(v) Cfg.Combat.CustomCrosshairs.Outline = v; cm.Crosshair.Outline = v; cm:UpdateCrosshair() end)
    color("crosshairOutlineColor", "Black", function(c) Cfg.Combat.CustomCrosshairs.OutlineColor = c; cm.Crosshair.OutlineColor = c; cm:UpdateCrosshair() end)
    bool("killAura", function(v) Cfg.Fun.KillAura.Enabled = v; cm:ToggleKillAura(v) end)

    --==========================================================
    -- Killer abilities
    --==========================================================
    bool("spearCrosshair", function(v) Cfg.Killer.SpearCrosshair.Enabled = v; ka:ToggleSpearCrosshair(v) end)
    bool("noSlowdownK", function(v) Cfg.Killer.NoSlowdown.Enabled = v; ka:ToggleNoSlowdown(v) end)
    bool("thirdPerson", function(v) Cfg.Killer.ThirdPerson.Enabled = v; ka:ToggleThirdPerson(v) end)
    bool("antiBlind", function(v) Cfg.Killer.AntiBlind.Enabled = v; ka:ToggleAntiBlind(v) end)
    bool("noPalletStun", function(v) Cfg.Killer.NoPalletStun.Enabled = v; ka:ToggleNoPalletStun(v) end)
    bool("beatGame", function(v) Cfg.Killer.BeatGame.Enabled = v; ka:ToggleBeatGame(v) end)
    bool("fakeSaw", function(v) Cfg.Killer.UseFakeSaw.Enabled = v; ka:ToggleUseFakeSaw(v) end)
    bool("abysswalker", function(v) Cfg.Killer.AbysswalkerCorrupt.Enabled = v; ka:ToggleAbysswalkerCorrupt(v) end)
    bool("autoAttack", function(v) Cfg.Killer.AutoAttack.Enabled = v; ka:ToggleAutoAttack(v) end)
    num("autoAttackRange", 12, function(v) Cfg.Killer.AutoAttack.Range = v; ka.AutoAttack.Range = v end)
    bool("autoHook", function(v) Cfg.Killer.AutoHook.Enabled = v; ka:ToggleAutoHook(v) end)
    bool("killAll", function(v) Cfg.Killer.KillAll.Enabled = v; ka:ToggleKillAll(v) end)
    bool("removePallet", function(v) Cfg.Killer.RemovePallet.Enabled = v; ka:ToggleRemovePallet(v) end)

    --==========================================================
    -- Survivor abilities
    --==========================================================
    bool("noSlowdownS", function(v) Cfg.Survivor.NoSlowdown.Enabled = v; sa:ToggleNoSlowdown(v) end)
    bool("noFall", function(v) Cfg.Survivor.NoFall.Enabled = v; sa:ToggleNoFall(v) end)
    bool("noHitbox", function(v) Cfg.Survivor.NoHitbox.Enabled = v; sa:ToggleNoHitbox(v) end)
    bool("autoParry", function(v) Cfg.Survivor.AutoParry.Enabled = v; sa:ToggleAutoParry(v) end)
    bool("autoParryV2", function(v) Cfg.Survivor.AutoParryV2.Enabled = v; sa:ToggleAutoParryV2(v) end)
    num("autoParryRange", 20, function(v) Cfg.Survivor.AutoParryV2.Range = v; sa.AutoParryV2.Range = v end)
    bool("fakeParry", function(v) Cfg.Survivor.FakeParry.Enabled = v; sa:ToggleFakeParry(v) end)
    bool("twistSilentAim", function(v) Cfg.Survivor.TwistSilentAim.Enabled = v; sa:ToggleTwistSilentAim(v) end)
    bool("parryCircle", function(v) Cfg.Survivor.ParryCircle.Enabled = v; sa:ToggleParryCircle(v) end)
    bool("emoteWheel", function(v) Cfg.Survivor.EmoteWheel.Enabled = v; sa:ToggleEmoteWheel(v) end)
    bool("autoEscape", function(v) Cfg.Survivor.AutoEscape.Enabled = v; sa:ToggleAutoEscape(v) end)
    bool("downedFire", function(v) Cfg.Survivor.DownedFire.Enabled = v; sa:ToggleDownedFire(v) end)
    bool("palletMagnet", function(v) Cfg.Survivor.PalletMagnet.Enabled = v; sa:TogglePalletMagnet(v) end)
    str("autoEscapeKey", "None", function(v)
        local key = (v ~= "None" and v ~= "") and v or nil
        Cfg.Survivor.AutoEscape.Keybind = key
        sa.AutoEscape.Keybind = key
    end)
    str("downedFireKey", "None", function(v)
        local key = (v ~= "None") and v or ""
        Cfg.Survivor.DownedFire.Keybind = key
        sa.DownedFire.Keybind = key
    end)

    --==========================================================
    -- Skill check (module reads the Config table directly)
    --==========================================================
    sc.AutoSkillCheck = state.autoSkillCheck == true
    sc.InstantSkillCheck = state.instantSkillCheck == true
    sc.SkillCheckMode = tostring(state.skillCheckMode or "Perfect")
    sc.PerfectHitRate = tonumber(state.perfectHitRate) or 100
    sc.SkillCheckSpeedVal = tonumber(state.skillSpeed) or 1

    --==========================================================
    -- Visuals
    --==========================================================
    bool("crosshair", function(v) Cfg.Visual.Crosshair.Enabled = v; ve:ToggleCrosshair(v) end)
    bool("aspect43", function(v) Cfg.Visual.Aspect43.Enabled = v; ve:ToggleAspect43(v) end)
    bool("chinaHat", function(v) Cfg.Visual.ChinaHat.Enabled = v; ve:ToggleChinaHat(v) end)
    bool("chamsSelf", function(v) Cfg.Visual.ChamsSelf.Enabled = v; ve:ToggleChamsSelf(v) end)
    bool("chamsOthers", function(v) Cfg.Visual.ChamsOthers.Enabled = v; ve:ToggleChamsOthers(v) end)
    bool("worldTint", function(v) Cfg.Visual.WorldTint.Enabled = v; ve:ToggleWorldTint(v) end)
    num("tintR", 255, function(v) Cfg.Visual.WorldTint.Red = v; ve:SetTintParams(v, nil, nil, nil) end)
    num("tintG", 200, function(v) Cfg.Visual.WorldTint.Green = v; ve:SetTintParams(nil, v, nil, nil) end)
    num("tintB", 200, function(v) Cfg.Visual.WorldTint.Blue = v; ve:SetTintParams(nil, nil, v, nil) end)
    num("tintBrightness", 1, function(v) Cfg.Visual.WorldTint.Brightness = v; ve:SetTintParams(nil, nil, nil, v) end)
    bool("fullbright", function(v) Cfg.Visual.Fullbright.Enabled = v; ve:ToggleFullbright(v) end)
    bool("noShadow", function(v) Cfg.Visual.NoShadow.Enabled = v; ve:ToggleNoShadow(v) end)
    bool("removeFog", function(v) Cfg.Visual.RemoveFog = v; env:ToggleFog(v) end)
    bool("killerLight", function(v) Cfg.Visual.KillerLight.Enabled = v; env:ToggleKillerLight(v) end)
    color("killerLightColor", "Red", function(c) Cfg.Visual.KillerLight.Color = c; env:SetKillerLightColor(c) end)
    bool("skinTrail", function(v) Cfg.Visual.SkinTrail.Enabled = v; ve:ToggleSkinTrail(v) end)
    color("skinTrailColor", "Red", function(c) Cfg.Visual.SkinTrail.Color = c; ve:SetSkinTrailColor(c) end)
    num("skinTrailLifetime", 0.5, function(v) Cfg.Visual.SkinTrail.Lifetime = v; ve:SetSkinTrailLifetime(v) end)
    bool("killerCone", function(v) E.killerConeManager:Toggle(v) end)
    -- FOV (driven through the environment manager so it restores on disable)
    do
        local fovOn = state.fovEnabled == true
        if mem.fovEnabled ~= fovOn then
            mem.fovEnabled = fovOn
            if fovOn or mem.fovInit then
                Cfg.Visual.FOV.Enabled = fovOn
                env:ToggleFOV(fovOn)
            end
            mem.fovInit = true
        end
        local fovVal = tonumber(state.fovValue) or 90
        if mem.fovValue ~= fovVal then
            mem.fovValue = fovVal
            Cfg.Visual.FOV.Value = fovVal
            env:SetFOVValue(fovVal)
        end
    end

    --==========================================================
    -- HUD / watermark / camera / shift lock
    --==========================================================
    bool("hud", function(v) Cfg.HUD.Enabled = v; E.hudManager:Toggle(v) end)
    bool("killerInfo", function(v) Cfg.Survivor.KillerInfo = v; E.killerInfoManager:Toggle(v) end)
    bool("watermarkEnabled", function(v) Cfg.Watermark.Enabled = v; wm:Toggle(v) end)
    num("watermarkSize", 15, function(v) Cfg.Watermark.Size = v; wm:SetSize(v) end)
    str("watermarkPosition", "Top Right", function(v) Cfg.Watermark.Position = v; wm:SetPosition(v) end)
    color("watermarkColor", "White", function(c) Cfg.Watermark.Color = c; wm:SetColor(c) end)
    bool("cameraStiffness", function(v) Cfg.Camera.Stiffness = v; cam:ToggleStiffness(v) end)
    num("stiffnessValue", 0.3, function(v) Cfg.Camera.StiffnessValue = v; cam:SetStiffnessValue(v) end)
    bool("shiftLock", function(v) Cfg.ShiftLock.Enabled = v end)

    --==========================================================
    -- Streamer mode
    --==========================================================
    bool("streamer", function(v)
        if v then st:enableSpoofer() else st:disableSpoofer() end
    end)
    str("streamerName", "VdUser", function(v) st:setFakeName(v) end)
    str("streamerLevel", "999", function(v) st:setFakeLevel(v) end)

    --==========================================================
    -- Fun / teleport
    --==========================================================
    bool("antiFling", function(v) Cfg.Fun.AntiFling.Enabled = v; fun:ToggleAntiFling(v) end)
    bool("fling", function(v) Cfg.Fun.Fling.Enabled = v; fun.Fling.Enabled = v end)
    num("flingStrength", 10000, function(v) Cfg.Fun.Fling.Strength = v; fun.Fling.Strength = v end)
    bool("autoFling", function(v) Cfg.Fun.AutoFling.Enabled = v; fun:ToggleAutoFling(v) end)
    bool("bypassGate", function(v) Cfg.Fun.BypassGate.Enabled = v; fun:ToggleBypassGate(v) end)
    bool("antiAfk", function(v) Cfg.Fun.AntiAFK.Enabled = v; fun:ToggleAntiAFK(v) end)
    bool("sahura", function(v) Cfg.Fun.Sahura.Enabled = v; fun:ToggleSahura(v) end)
    bool("tpLobby", function(v) Cfg.Teleport.TpLobby.Enabled = v; tm:ToggleTpLobby(v) end)
    num("tpOffset", 3, function(v) Cfg.Teleport.TPOffset = v; tm.TPOffset = v end)

    --==========================================================
    -- Back accessories (cosmetics, preserved)
    --==========================================================
    local backName = tostring(state.backItem or "None")
    if mem.backSel ~= backName then
        mem.backSel = backName
        if Back then pcall(function() Back.Select(backName ~= "None" and { backName } or {}) end) end
    end
    local hideHair = state.backHideHair == true
    if mem.backHair ~= hideHair then
        mem.backHair = hideHair
        if Back then pcall(Back.SetHair, hideHair) end
    end
    local hideClothes = state.backHideClothes == true
    if mem.backClothes ~= hideClothes then
        mem.backClothes = hideClothes
        if Back then pcall(Back.SetClothes, hideClothes) end
    end
    local cbId = tostring(state.customBackId or "")
    if cbId ~= "" and mem.customBack ~= cbId then
        mem.customBack = cbId
        if Back then pcall(Back.WearCustom, cbId, false) end
    elseif cbId == "" and mem.customBack ~= "" then
        mem.customBack = ""
    end

    --==========================================================
    -- Aura: procedural (AuraV2) + asset-model particle auras
    --==========================================================
    local auraOn = state.auraEnabled == true
    local auraParticle = tostring(state.auraParticle or "angel")
    local isAssetAura = false
    if AssetAura then
        for _, n in ipairs(AssetAura.names) do
            if n == auraParticle then isAssetAura = true break end
        end
    end
    if AssetAura then
        if isAssetAura then
            if mem.auraAssetParticle ~= auraParticle then
                mem.auraAssetParticle = auraParticle
                AssetAura.setParticle(auraParticle)
            end
            if mem.auraAssetEnabled ~= auraOn then
                mem.auraAssetEnabled = auraOn
                AssetAura.setEnabled(auraOn)
            end
            local colorName = tostring(state.auraColor or "White")
            if mem.auraAssetColor ~= colorName then
                mem.auraAssetColor = colorName
                AssetAura.setColor(COLOR_BY_NAME[colorName] or COLOR_BY_NAME.White)
            end
        elseif mem.auraAssetEnabled then
            mem.auraAssetEnabled = false
            mem.auraAssetParticle = nil
            mem.auraAssetColor = nil
            pcall(AssetAura.setEnabled, false)
        end
    end
    if AuraV2 then pcall(AuraV2.sync) end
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
        if lastWeld and lastWeld.Parent then lastWeld.C0 *= CFrame.Angles(0, math.rad(180), 0) end
    end
    function api.Clear()
        generation += 1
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
        generation += 1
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
Back = SetupBackCosmetics()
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
        Orange = Color3.fromRGB(255, 140, 40),
        Yellow = Color3.fromRGB(255, 224, 72),
        Green  = Color3.fromRGB(80, 255, 120),
        Cyan   = Color3.fromRGB(72, 228, 255),
        Blue   = Color3.fromRGB(80, 140, 255),
        Purple = Color3.fromRGB(150, 70, 245),
        Pink   = Color3.fromRGB(255, 120, 200),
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
        rig.clock += dt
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
local function shutdown()
  stopped = true
  pcall(function() if Back and Back.Cleanup then Back.Cleanup() end end)
  pcall(function() if AuraV2 then AuraV2.stop() end end)
  pcall(function() ENGINE:Shutdown() end)
end
return { engine = ENGINE, state = state, applyState = applyState, defaults = UI_DEFAULTS, shutdown = shutdown, back = Back, aura = AuraV2 }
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
	local MoveConn = nil
	local function stopDrag()
		if MoveConn then MoveConn:Disconnect(); MoveConn = nil end
		StartPosition,StartDrag = nil,nil
	end
	Dragger.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition = BracketUIS:GetMouseLocation()
			StartDrag = Object.AbsolutePosition
			if not MoveConn then
				MoveConn = BracketUIS.InputChanged:Connect(function(Input)
					if StartDrag and Input.UserInputType == Enum.UserInputType.MouseMovement then
						local Mouse = BracketUIS:GetMouseLocation()
						local Delta = Mouse - StartPosition
						StartPosition = Mouse
						Object.Position = Object.Position + UDim2.new(0,Delta.X,0,Delta.Y)
					end
				end)
			end
		end
	end)
	Dragger.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			stopDrag()
			Callback(Object.Position)
		end
	end)
	Dragger.Destroying:Connect(stopDrag)
end

local function MakeResizeable(Dragger,Object,MinSize,Callback)
	local StartPosition,StartSize = nil,nil
	local MoveConn = nil
	local function stopResize()
		if MoveConn then MoveConn:Disconnect(); MoveConn = nil end
		StartPosition,StartSize = nil,nil
	end
	Dragger.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			StartPosition = BracketUIS:GetMouseLocation()
			StartSize = Object.AbsoluteSize
			if not MoveConn then
				MoveConn = BracketUIS.InputChanged:Connect(function(Input)
					if StartPosition and Input.UserInputType == Enum.UserInputType.MouseMovement then
						local Mouse = BracketUIS:GetMouseLocation()
						local Delta = Mouse - StartPosition
						local Size = StartSize + Delta
						local SizeX = math.max(MinSize.X,Size.X)
						local SizeY = math.max(MinSize.Y,Size.Y)
						Object.Size = UDim2.fromOffset(SizeX,SizeY)
					end
				end)
			end
		end
	end)
	Dragger.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			stopResize()
			Callback(Object.Size)
		end
	end)
	Dragger.Destroying:Connect(stopResize)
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
	local TooltipRender = nil
	local function updateTooltip()
		local Mouse = BracketUIS:GetMouseLocation()
		ScreenAsset.ToolTip.Position = UDim2.new(0,Mouse.X + 5,0,Mouse.Y - 5)
	end
	local function syncTooltipRender()
		local shouldRun = WindowAsset.Visible and ScreenAsset.ToolTip.Visible
		if shouldRun then
			if not TooltipRender then
				TooltipRender = BracketRunService.RenderStepped:Connect(updateTooltip)
			end
		elseif TooltipRender then
			TooltipRender:Disconnect()
			TooltipRender = nil
		end
	end
	local TooltipVisibleConn = ScreenAsset.ToolTip:GetPropertyChangedSignal("Visible"):Connect(syncTooltipRender)
	local WindowVisibleConn = WindowAsset:GetPropertyChangedSignal("Visible"):Connect(syncTooltipRender)
	syncTooltipRender()
	WindowAsset.Destroying:Connect(function()
		if TooltipRender then TooltipRender:Disconnect(); TooltipRender = nil end
		if TooltipVisibleConn then TooltipVisibleConn:Disconnect() end
		if WindowVisibleConn then WindowVisibleConn:Disconnect() end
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
		if not Window.Enabled then
			if ScreenAsset.ToolTip then ScreenAsset.ToolTip.Visible = false end
			for Index,Instance in pairs(ScreenAsset:GetChildren()) do
				if Instance.Name == "Palette" or Instance.Name == "OptionContainer" then
					Instance.Visible = false
				end
			end
		end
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
	Tab.TabAsset = TabAsset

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
	local SliderInputConn = nil
	local function stopSliderInput()
		if SliderInputConn then
			SliderInputConn:Disconnect()
			SliderInputConn = nil
		end
	end
	local function startSliderInput()
		if SliderInputConn then return end
		SliderInputConn = BracketUIS.InputChanged:Connect(function(Input)
			if not Slider.Active then
				stopSliderInput()
				return
			end
			if Input.UserInputType == Enum.UserInputType.MouseMovement then
				AttachToMouse(Input)
			end
		end)
	end
	SliderAsset.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			AttachToMouse(Input)
			Slider.Active = true
			startSliderInput()
		end
	end)
	SliderAsset.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			Slider.Active = false
			stopSliderInput()
		end
	end)
	SliderAsset.Destroying:Connect(function()
		Slider.Active = false
		stopSliderInput()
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
	local function stopContainerRender()
		if ContainerRender then
			ContainerRender:Disconnect()
			ContainerRender = nil
		end
	end
	local function updateContainerPosition()
		OptionContainerAsset.Position = UDim2.new(0,DropdownAsset.Background.AbsolutePosition.X,0,
		DropdownAsset.Background.AbsolutePosition.Y + DropdownAsset.Background.AbsoluteSize.Y + 42)
		OptionContainerAsset.Size = UDim2.new(0,DropdownAsset.Background.AbsoluteSize.X,0,OptionContainerAsset.ListLayout.AbsoluteContentSize.Y + 2)
	end
	local function openContainer()
		if OptionContainerAsset.ListLayout.AbsoluteContentSize.Y == 0 then return end
		for _, Instance in ipairs(ScreenAsset:GetChildren()) do
			if Instance.Name == "OptionContainer" and Instance ~= OptionContainerAsset and Instance.Visible then
				Instance.Visible = false
			end
		end
		stopContainerRender()
		OptionContainerAsset.Visible = true
		updateContainerPosition()
		ContainerRender = BracketRunService.RenderStepped:Connect(function()
			if not OptionContainerAsset.Visible or not Window.Enabled then
				stopContainerRender()
				OptionContainerAsset.Visible = false
				return
			end
			updateContainerPosition()
		end)
	end
	DropdownAsset.MouseButton1Click:Connect(function()
		if OptionContainerAsset.Visible then
			stopContainerRender()
			OptionContainerAsset.Visible = false
		else
			openContainer()
		end
	end)
	DropdownAsset.Title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		DropdownAsset.Title.Size = UDim2.new(1,0,0,DropdownAsset.Title.TextBounds.Y + 2)
		DropdownAsset.Background.Position = UDim2.new(0.5,0,0,DropdownAsset.Title.Size.Y.Offset)
		DropdownAsset.Size = UDim2.new(1,0,0,DropdownAsset.Title.Size.Y.Offset + DropdownAsset.Background.Size.Y.Offset)
	end)
	OptionContainerAsset.Destroying:Connect(stopContainerRender)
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
			stopContainerRender()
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
	local function stopPaletteRender()
		if PaletteRender then
			PaletteRender:Disconnect()
			PaletteRender = nil
		end
	end
	local function updatePalettePosition()
		PaletteAsset.Position = UDim2.new(0,(ColorpickerAsset.Color.AbsolutePosition.X - PaletteAsset.AbsoluteSize.X) + 20,0,ColorpickerAsset.Color.AbsolutePosition.Y + 52)
	end
	local function startPaletteRender()
		if PaletteRender then return end
		updatePalettePosition()
		PaletteRender = BracketRunService.RenderStepped:Connect(function()
			if not PaletteAsset.Visible or not Window.Enabled then
				stopPaletteRender()
				PaletteAsset.Visible = false
				return
			end
			updatePalettePosition()
		end)
	end
	ColorpickerAsset.MouseButton1Click:Connect(function()
		if not PaletteAsset.Visible then
			for _, Instance in ipairs(ScreenAsset:GetChildren()) do
				if Instance.Name == "Palette" and Instance ~= PaletteAsset then
					Instance.Visible = false
				end
			end
			PaletteAsset.Visible = true
			startPaletteRender()
		else
			stopPaletteRender()
			PaletteAsset.Visible = false
		end
	end)
	local activePointerPos = nil
	local activePressType = nil
	local stopActivePicker = nil
	local inputMoveConn = nil
	local inputEndConn = nil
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
	local function disconnectPointerInput()
		if inputMoveConn then inputMoveConn:Disconnect(); inputMoveConn = nil end
		if inputEndConn then inputEndConn:Disconnect(); inputEndConn = nil end
	end
	local function connectPointerInput()
		if inputMoveConn then return end
		inputMoveConn = BracketUIS.InputChanged:Connect(function(Input)
			if isPointerMoveForActive(Input) then
				activePointerPos = inputToVector2(Input)
			end
		end)
		inputEndConn = BracketUIS.InputEnded:Connect(function(Input)
			if isPointerPress(Input) then
				if stopActivePicker then stopActivePicker() end
				activePressType = nil
				activePointerPos = nil
				disconnectPointerInput()
			end
		end)
	end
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
			connectPointerInput()
			apply()
			render = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible or not Window.Enabled then
					stop()
					activePressType = nil
					activePointerPos = nil
					disconnectPointerInput()
					return
				end
				apply()
			end)
		end)
		Area.InputEnded:Connect(function(Input)
			if isPointerPress(Input) then
				stop()
				activePressType = nil
				activePointerPos = nil
				disconnectPointerInput()
			end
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
	local syncRainbow = nil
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
		if syncRainbow then syncRainbow() end
	end
	function Colorpicker:ToolTip(Text)
		InitToolTip(ColorpickerAsset,ScreenAsset,Text)
	end

	local ColorpickerHeartbeat = nil
	local function stopRainbow()
		if ColorpickerHeartbeat then
			ColorpickerHeartbeat:Disconnect()
			ColorpickerHeartbeat = nil
		end
	end
	local function rainbowTick()
		if not Colorpicker.Value[5] then
			stopRainbow()
			return
		end
		local Hue = os.clock() % 10 / 10
		Window.RainbowHue = Hue
		Colorpicker.Value[1] = Hue
		if PaletteAsset.Visible then
			Update()
		else
			Colorpicker.Value[6] = TableToColor(Colorpicker.Value)
			ColorpickerAsset.Color.BackgroundColor3 = Colorpicker.Value[6]
			Window.Flags[Colorpicker.Flag] = Colorpicker.Value
			Colorpicker.Callback(Colorpicker.Value,Colorpicker.Value[6])
		end
	end
	syncRainbow = function()
		PaletteAsset.Rainbow.Tick.BackgroundColor3 = Colorpicker.Value[5] and Window.Color or Color3.fromRGB(60,60,60)
		if Colorpicker.Value[5] then
			if not ColorpickerHeartbeat then
				ColorpickerHeartbeat = BracketRunService.Heartbeat:Connect(rainbowTick)
			end
		else
			stopRainbow()
		end
	end
	table.insert(Window.Colorable,PaletteAsset.Rainbow.Tick)
	PaletteAsset.Rainbow.MouseButton1Click:Connect(function()
		Colorpicker.Value[5] = not Colorpicker.Value[5]
		syncRainbow()
	end)
	syncRainbow()
	PaletteAsset.Destroying:Connect(function()
		stopPaletteRender()
		if stopActivePicker then stopActivePicker() end
		disconnectPointerInput()
		stopRainbow()
		local ColorableIndex = table.find(Window.Colorable,PaletteAsset.Rainbow.Tick)
		if ColorableIndex then table.remove(Window.Colorable,ColorableIndex) end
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
local menuInfoTab, menuInfoTick, infoFeatureSub = nil, nil, nil
local violenceDirty = true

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

local function buildMenu()
    local okLoad, Bracket = pcall(loadBracket)
    if not okLoad or type(Bracket) ~= "table" then
        error("Bracket V3.2 load failed: " .. tostring(Bracket))
    end
    menuBracket = Bracket
    pcall(function() Bracket.ScreenAsset.DisplayOrder = 2147482500 end)
    pcall(protectGui, Bracket.ScreenAsset)

    local W = Bracket:Window({
        Name = "BysterFX · Violence District",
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

    --================ Info tab ================
    local tabInfo = W:Tab({ Name = "Info" })
    do
        local MarketplaceService = game:GetService("MarketplaceService")
        local TeleportService = game:GetService("TeleportService")
        local HttpService = game:GetService("HttpService")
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
            local tabAsset = tabInfo.TabAsset
            if not tabAsset then
                local scpKids = Bracket.ScreenAsset.Window.TabContainer:GetChildren()
                tabAsset = scpKids[1]
            end
            menuInfoTab = tabAsset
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
            local gameVal = statCell(1, 2, "GAME", "Violence District")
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
            local gTitle = text(gCard, { Position = UDim2.fromOffset(70, 15), Size = UDim2.new(1, -84, 0, 20), Text = "Violence District", TextSize = 15, Font = Enum.Font.GothamBold })
            local gSub = text(gCard, { Position = UDim2.fromOffset(70, 35), Size = UDim2.new(1, -84, 0, 16), Text = "by Violence District", TextSize = 11, TextColor3 = ic.muted })
            local gameBy = "Violence District"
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
    local tabCircle = W:Tab({ Name = "Circle" })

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
    local tabChams = W:Tab({ Name = "Chams" })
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
    local tabHat = W:Tab({ Name = "Hat" })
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
    local tabSound = W:Tab({ Name = "Hit Sound" })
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
    local tabTracer = W:Tab({ Name = "Tracer" })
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
    local tabExtras = W:Tab({ Name = "Extras" })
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
    local tabCamera = W:Tab({ Name = "Camera" })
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
    local tabWorld = W:Tab({ Name = "World" })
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

    --================ Violence tabs ================
    do
        local VD = Violence
        local ENGINE = VD.engine
        local state = VD.state
        local DEFAULTS = VD.defaults
        local activeConfigName = ""
        local Back = VD.back
        local palettes = {}
        local function showToast(msg)
            if msg == nil or msg == "" then return end
            pcall(function() Bracket:Notification({ Title = "Violence", Description = tostring(msg) }) end)
        end
        local function markViolenceDirty() violenceDirty = true end
        local function markDirty() end
        local function openConfigs() end
        local function closeSettingsNow() end
        local function closeConfigsNow() end
        local function refresh() end
        local function fit() end
        local searchBox = nil
        local function deepCopy(v)
            if type(v) ~= "table" then return v end
            local out = {}
            for k, x in pairs(v) do out[k] = deepCopy(x) end
            return out
        end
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
        local vdBackList = { "None" }
        if Back and Back.Names then
            for _, n in ipairs(Back.Names()) do vdBackList[#vdBackList + 1] = n end
        end
        local OPT = {
            auraList = { "angel", "spark", "smoke", "orbit", "starfall", "snowfall", "firestorm", "halo", "shockwave", "flash", "sparkle", "fumes", "ember", "pulse", "starlight", "heavenly", "ribbon", "sakura", "seraph", "wind", "flow", "star" },
            auraColorList = { "White", "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink", "Gold", "Violet" },
            bgEffectList = { "Gradient", "Stars", "Particles", "None" },
            screenFxList = { "None", "Snow", "Rain", "Sakura", "Stars", "Fireflies", "Embers", "Matrix", "Nebula", "Aurora" },
            densityList = { "Compact", "Normal", "Spacious" },
            colorList = { "White", "Black", "Red", "Green", "Blue", "Yellow", "Cyan", "Magenta", "Purple", "Pink", "Orange", "Lime", "Gold", "Teal", "Violet" },
            crosshairTypeList = { "Dot", "Cross", "Circle", "Square" },
            skillCheckModeList = { "Perfect", "Normal", "Hybrid" },
            watermarkPosList = { "Top Right", "Top Left", "Bottom Right", "Bottom Left" },
            exitPointList = { "Lobby (original)", "Castle (exit)", "Outlast (exit)", "Club", "Roof", "Sea", "Village" },
            keyList = { "None", "Q", "E", "F", "C", "X", "Z", "G", "H", "V" },
            backList = vdBackList,
            targetPartList = { "Auto", "Nearest Hitbox", "Head", "Torso", "HumanoidRootPart" },
            aimKeyList = { "Right Mouse", "Left Mouse", "Always" },
            weaponSkinList = { "Obsidian", "Sakura", "Frost", "Ember", "Void" },
            skinMaterialList = { "Default", "Neon", "ForceField", "Metal", "Glass" },
            tintList = { "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink", "White" },
            autoBuyList = { "M9", "P90", "Keycard", "Medkit", "Radio" },
            hudThemeList = { "BysterHub", "Ocean", "Crimson", "Emerald", "Sunset", "Sakura" },
            cageList = { "Cage 1", "Cage 2", "Cage 3" },
            crateList = { "Crate 1", "Crate 2", "Crate 3" },
            bagList = { "Bag 1", "Bag 2", "Bag 3" },
            killFxList = { "Sparks", "Smoke", "Shockwave", "Bloom" },
            c4FxList = { "Blast", "Ring", "Flash", "Shards" },
        }
    local healthDefs = {}
    local function addDef(t)
        healthDefs[#healthDefs + 1] = t
        return t
    end
    local function niceWord(v)
        local s = tostring(v or "")
        if s == "" then return s end
        return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
    end

    -- Combat (1)
    addDef({ cat = 1, title = "Aimbot", icon = "combat", key = "aimbot",
        controls = {
            { type = "toggle", key = "aimbot", label = "Enabled" },
            { type = "slider", key = "aimbotSmoothness", label = "Smoothness", low = 1, high = 50, step = 1 },
            { type = "slider", key = "aimbotFov", label = "FOV", low = 10, high = 300, step = 1, unit = "°" },
            { type = "toggle", key = "aimbotTeamCheck", label = "Only killers" },
            { type = "toggle", key = "aimbotVisibleCheck", label = "Visibility check" },
        },
        keywords = "aim aimbot fov smooth target visibility killer",
        subFn = function()
            return string.format("FOV %d° · smooth %d", math.floor(tonumber(state.aimbotFov) or 50), math.floor(tonumber(state.aimbotSmoothness) or 10))
        end })
    addDef({ cat = 1, title = "Chams", icon = "render", key = "chams",
        controls = {
            { type = "toggle", key = "chams", label = "Enabled" },
            { type = "cycle", key = "chamsColor", label = "Color", opts = OPT.colorList },
            { type = "slider", key = "chamsTransparency", label = "Transparency", low = 0, high = 1, step = 0.05 },
        },
        keywords = "chams highlight outline color fillthrough walls",
        subFn = function() return string.format("%s · %.2f", tostring(state.chamsColor or "Magenta"), tonumber(state.chamsTransparency) or 0.3) end })
    addDef({ cat = 1, title = "Custom Crosshair", icon = "combat", key = "customCrosshair",
        controls = {
            { type = "toggle", key = "customCrosshair", label = "Enabled" },
            { type = "cycle", key = "crosshairType", label = "Type", opts = OPT.crosshairTypeList },
            { type = "slider", key = "crosshairSize", label = "Size", low = 4, high = 20, step = 1 },
            { type = "cycle", key = "crosshairColor", label = "Color", opts = OPT.colorList },
            { type = "toggle", key = "crosshairOutline", label = "Outline" },
            { type = "cycle", key = "crosshairOutlineColor", label = "Outline color", opts = OPT.colorList },
            { type = "slider", key = "crosshairGap", label = "Gap", low = 0, high = 10, step = 1 },
            { type = "slider", key = "crosshairThickness", label = "Thickness", low = 1, high = 5, step = 1 },
            { type = "button", label = "Reset combat settings", action = function()
                state.aimbot = false
                state.chams = false
                state.customCrosshair = false
                showToast("Combat settings reset")
            end },
        },
        keywords = "crosshair dot cross circle square outline gap thickness",
        subFn = function() return string.format("%s · %s", tostring(state.crosshairType or "Dot"), tostring(state.crosshairColor or "Red")) end })
    addDef({ cat = 1, title = "Kill Aura", icon = "combat", key = "killAura", keywords = "kill aura damage attack" })
    addDef({ cat = 1, title = "Spear Crosshair", icon = "combat", key = "spearCrosshair", keywords = "killer spear crosshair" })
    addDef({ cat = 1, title = "No Slowdown (Killer)", icon = "movement", key = "noSlowdownK", keywords = "killer no slowdown speed" })
    addDef({ cat = 1, title = "Third Person", icon = "combat", key = "thirdPerson", keywords = "killer third person camera" })
    addDef({ cat = 1, title = "Anti-Blind", icon = "render", key = "antiBlind", keywords = "killer anti blind flash" })
    addDef({ cat = 1, title = "No Pallet Stun", icon = "combat", key = "noPalletStun", keywords = "killer pallet stun" })
    addDef({ cat = 1, title = "Beat Game", icon = "combat", key = "beatGame", keywords = "killer beat game win" })
    addDef({ cat = 1, title = "Fake Saw", icon = "combat", key = "fakeSaw", keywords = "killer fake saw chainsaw" })
    addDef({ cat = 1, title = "Abysswalker Corrupt", icon = "combat", key = "abysswalker", keywords = "killer abysswalker corrupt" })
    addDef({ cat = 1, title = "Auto Attack", icon = "combat", key = "autoAttack",
        controls = {
            { type = "toggle", key = "autoAttack", label = "Enabled" },
            { type = "slider", key = "autoAttackRange", label = "Attack range", low = 5, high = 25, step = 1, unit = " st" },
        },
        keywords = "killer auto attack range hit",
        subFn = function() return string.format("range %d st", math.floor(tonumber(state.autoAttackRange) or 12)) end })
    addDef({ cat = 1, title = "Auto Hook", icon = "combat", key = "autoHook", keywords = "killer auto hook" })
    addDef({ cat = 1, title = "Kill All", icon = "combat", key = "killAll", keywords = "killer kill all" })
    addDef({ cat = 1, title = "Remove Pallets", icon = "combat", key = "removePallet", keywords = "killer remove pallets break" })

    -- Movement (2)
    addDef({ cat = 2, title = "Fly", icon = "movement", key = "fly",
        controls = {
            { type = "toggle", key = "fly", label = "Enabled" },
            { type = "slider", key = "flySpeed", label = "Fly speed", low = 20, high = 200, step = 1, unit = " st/s" },
        },
        keywords = "fly flight hover",
        subFn = function() return tostring(math.floor(tonumber(state.flySpeed) or 60)) .. " st/s" end })
    addDef({ cat = 2, title = "NoClip", icon = "movement", key = "noclip", keywords = "noclip clip wall ghost phase" })
    addDef({ cat = 2, title = "God Mode", icon = "player", key = "godMode", keywords = "god mode invincible health" })
    addDef({ cat = 2, title = "Teleport Forward", icon = "teleport", key = "teleportForward",
        controls = {
            { type = "toggle", key = "teleportForward", label = "Enabled" },
            { type = "slider", key = "teleportDistance", label = "Distance", low = 10, high = 200, step = 1, unit = " st" },
            { type = "info", label = "Press T in game to teleport forward." },
        },
        keywords = "teleport forward distance blink",
        subFn = function() return tostring(math.floor(tonumber(state.teleportDistance) or 50)) .. " st · key T" end })
    addDef({ cat = 2, title = "Spinbot", icon = "movement", key = "spinbot",
        controls = {
            { type = "toggle", key = "spinbot", label = "Enabled" },
            { type = "slider", key = "spinbotSpeed", label = "Spin speed", low = 1, high = 50, step = 1 },
        },
        keywords = "spinbot spin rotate" })
    addDef({ cat = 2, title = "Speed Glitch", icon = "movement", key = "speedGlitch",
        controls = {
            { type = "toggle", key = "speedGlitch", label = "Enabled" },
            { type = "slider", key = "speedGlitchValue", label = "Glitch speed", low = 16, high = 300, step = 1, unit = " st/s" },
        },
        keywords = "speed glitch fast",
        subFn = function() return tostring(math.floor(tonumber(state.speedGlitchValue) or 60)) .. " st/s" end })
    addDef({ cat = 2, title = "Super Jump", icon = "movement", key = "superJump",
        controls = {
            { type = "toggle", key = "superJump", label = "Enabled" },
            { type = "slider", key = "superJumpPower", label = "Jump power", low = 50, high = 500, step = 1 },
        },
        keywords = "super jump power high",
        subFn = function() return "power " .. tostring(math.floor(tonumber(state.superJumpPower) or 100)) end })
    addDef({ cat = 2, title = "Auto-Moonwalk", icon = "movement", key = "moonwalk", keywords = "moonwalk walk backwards style" })
    addDef({ cat = 2, title = "Walk Speed", icon = "movement",
        controls = { { type = "info", label = "Survivor walk speed override" },
            { type = "slider", key = "walkSpeed", label = "Walk speed", low = 16, high = 500, step = 1, unit = " st/s" } },
        keywords = "walk speed walkspeed survivor movement",
        subFn = function() return tostring(math.floor(tonumber(state.walkSpeed) or 16)) .. " st/s" end })
    addDef({ cat = 2, title = "Vault Speed", icon = "movement",
        controls = { { type = "slider", key = "vaultSpeed", label = "Vault speed", low = 1, high = 20, step = 1 } },
        keywords = "vault speed window survivor",
        subFn = function() return "x" .. tostring(tonumber(state.vaultSpeed) or 1) end })
    addDef({ cat = 2, title = "HeadStalker", icon = "movement", key = "headStalker",
        controls = {
            { type = "toggle", key = "headStalker", label = "Enabled" },
            { type = "slider", key = "headStalkerHeight", label = "Head height", low = 1, high = 10, step = 1 },
        },
        keywords = "head stalker sit on head troll" })
    addDef({ cat = 2, title = "BackStalker", icon = "movement", key = "backStalker",
        controls = {
            { type = "toggle", key = "backStalker", label = "Enabled" },
            { type = "slider", key = "backStalkerDistance", label = "Distance from killer", low = 2, high = 10, step = 1, unit = " st" },
            { type = "slider", key = "backStalkerHeight", label = "Height from killer", low = 0, high = 5, step = 1, unit = " st" },
        },
        keywords = "back stalker follow killer troll" })
    addDef({ cat = 2, title = "Camera Stiffness", icon = "movement", key = "cameraStiffness",
        controls = {
            { type = "toggle", key = "cameraStiffness", label = "Enabled" },
            { type = "slider", key = "stiffnessValue", label = "Stiffness", low = 0, high = 1, step = 0.05 },
        },
        keywords = "camera stiffness smooth drag" })
    addDef({ cat = 2, title = "Shift Lock", icon = "movement", key = "shiftLock", keywords = "shift lock camera mouse" })

    -- Render (3)
    addDef({ cat = 3, title = "Survivor ESP", icon = "render", key = "espSurvivors", keywords = "esp survivor highlight" })
    addDef({ cat = 3, title = "Killer ESP", icon = "render", key = "espKillers", keywords = "esp killer highlight" })
    addDef({ cat = 3, title = "Tracers", icon = "render", key = "espTracers", keywords = "tracers lines esp" })
    addDef({ cat = 3, title = "Generator ESP", icon = "render", key = "espGen", keywords = "generator esp highlight gen" })
    addDef({ cat = 3, title = "Pallet ESP", icon = "render", key = "espPallet", keywords = "pallet esp highlight" })
    addDef({ cat = 3, title = "Generator Progress", icon = "render", key = "espGenProgress", keywords = "generator progress repair percent" })
    addDef({ cat = 3, title = "ESP Colors", icon = "style",
        controls = {
            { type = "cycle", key = "espSurvivorColor", label = "Survivor", opts = OPT.colorList },
            { type = "cycle", key = "espKillerColor", label = "Killer", opts = OPT.colorList },
            { type = "cycle", key = "espGenColor", label = "Generator", opts = OPT.colorList },
            { type = "cycle", key = "espPalletColor", label = "Pallet", opts = OPT.colorList },
            { type = "cycle", key = "espProgressColor", label = "Progress", opts = OPT.colorList },
        },
        keywords = "esp colors color picker highlight",
        subFn = function() return tostring(state.espSurvivorColor or "Green") .. " · " .. tostring(state.espKillerColor or "Red") end })
    addDef({ cat = 3, title = "World Tint", icon = "render", key = "worldTint",
        controls = {
            { type = "toggle", key = "worldTint", label = "Enabled" },
            { type = "slider", key = "tintR", label = "Red", low = 0, high = 255, step = 1 },
            { type = "slider", key = "tintG", label = "Green", low = 0, high = 255, step = 1 },
            { type = "slider", key = "tintB", label = "Blue", low = 0, high = 255, step = 1 },
            { type = "slider", key = "tintBrightness", label = "Brightness", low = 0, high = 5, step = 0.1 },
        },
        keywords = "world tint color lighting filter",
        subFn = function() return string.format("%d,%d,%d", math.floor(tonumber(state.tintR) or 255), math.floor(tonumber(state.tintG) or 200), math.floor(tonumber(state.tintB) or 200)) end })
    addDef({ cat = 3, title = "Fullbright", icon = "render", key = "fullbright", keywords = "fullbright light bright night" })
    addDef({ cat = 3, title = "No Shadow", icon = "render", key = "noShadow", keywords = "no shadow lighting" })
    addDef({ cat = 3, title = "Remove Fog", icon = "render", key = "removeFog", keywords = "remove fog atmosphere weather" })
    addDef({ cat = 3, title = "Killer Light", icon = "render", key = "killerLight",
        controls = {
            { type = "toggle", key = "killerLight", label = "Enabled" },
            { type = "cycle", key = "killerLightColor", label = "Color", opts = OPT.colorList },
        },
        keywords = "killer light glow highlight" })
    addDef({ cat = 3, title = "FOV", icon = "render", key = "fovEnabled",
        controls = {
            { type = "toggle", key = "fovEnabled", label = "Enabled" },
            { type = "slider", key = "fovValue", label = "FOV value", low = 70, high = 120, step = 1, unit = "°" },
        },
        keywords = "fov field of view camera zoom",
        subFn = function() return tostring(math.floor(tonumber(state.fovValue) or 90)) .. "°" end })
    addDef({ cat = 3, title = "Crosshair", icon = "render", key = "crosshair", keywords = "crosshair dot" })
    addDef({ cat = 3, title = "4:3 Mode", icon = "render", key = "aspect43", keywords = "aspect 4:3 stretched resolution" })
    addDef({ cat = 3, title = "China Hat", icon = "render", key = "chinaHat", keywords = "china hat cone head" })
    addDef({ cat = 3, title = "Self Chams", icon = "render", key = "chamsSelf", keywords = "self chams local highlight" })
    addDef({ cat = 3, title = "Other Chams", icon = "render", key = "chamsOthers", keywords = "other chams players highlight" })
    addDef({ cat = 3, title = "Skin Trail", icon = "render", key = "skinTrail",
        controls = {
            { type = "toggle", key = "skinTrail", label = "Enabled" },
            { type = "cycle", key = "skinTrailColor", label = "Color", opts = OPT.colorList },
            { type = "slider", key = "skinTrailLifetime", label = "Lifetime", low = 0.1, high = 3, step = 0.1, unit = "s" },
        },
        keywords = "skin trail ghost trail movement" })
    addDef({ cat = 3, title = "Killer Attack Cone", icon = "render", key = "killerCone", keywords = "killer cone attack range visual" })

    -- Player (4) - survivor abilities
    addDef({ cat = 4, title = "No Slowdown", icon = "player", key = "noSlowdownS", keywords = "survivor no slowdown speed" })
    addDef({ cat = 4, title = "No Fall", icon = "player", key = "noFall", keywords = "survivor no fall down" })
    addDef({ cat = 4, title = "No Hitbox", icon = "player", key = "noHitbox", keywords = "survivor no hitbox touch" })
    addDef({ cat = 4, title = "Auto Parry", icon = "combat", key = "autoParry", keywords = "survivor auto parry" })
    addDef({ cat = 4, title = "Auto Parry V2", icon = "combat", key = "autoParryV2",
        controls = {
            { type = "toggle", key = "autoParryV2", label = "Enabled" },
            { type = "slider", key = "autoParryRange", label = "Parry range", low = 0, high = 30, step = 1, unit = " st" },
        },
        keywords = "survivor auto parry v2 range",
        subFn = function() return "range " .. tostring(math.floor(tonumber(state.autoParryRange) or 20)) end })
    addDef({ cat = 4, title = "Fake Parry", icon = "combat", key = "fakeParry", keywords = "survivor fake parry animate",
        info = "Press G in game for a fake parry pulse." })
    addDef({ cat = 4, title = "Twist Silent Aim", icon = "combat", key = "twistSilentAim", keywords = "survivor twist silent aim" })
    addDef({ cat = 4, title = "Parry Range Visual", icon = "render", key = "parryCircle", keywords = "survivor parry circle visual range" })
    addDef({ cat = 4, title = "Auto Skill Check", icon = "player", key = "autoSkillCheck",
        controls = {
            { type = "toggle", key = "autoSkillCheck", label = "Auto skill check" },
            { type = "toggle", key = "instantSkillCheck", label = "Instant skill check" },
            { type = "cycle", key = "skillCheckMode", label = "Mode", opts = OPT.skillCheckModeList },
            { type = "slider", key = "perfectHitRate", label = "Perfect hit rate", low = 0, high = 100, step = 1, unit = "%" },
            { type = "slider", key = "skillSpeed", label = "Skill check speed", low = 0.10, high = 3, step = 0.05 },
        },
        keywords = "skill check auto instant perfect great good mode hit",
        subFn = function() return string.format("%s · %s%%", tostring(state.skillCheckMode or "Perfect"), tostring(math.floor(tonumber(state.perfectHitRate) or 100))) end })
    addDef({ cat = 4, title = "Emote Wheel", icon = "player", key = "emoteWheel", keywords = "emote wheel animation",
        info = "Press B in game to toggle the emote wheel." })
    addDef({ cat = 4, title = "Killer Info", icon = "hud", key = "killerInfo", keywords = "killer info panel info about killer" })
    addDef({ cat = 4, title = "Auto Escape", icon = "player", key = "autoEscape",
        controls = {
            { type = "toggle", key = "autoEscape", label = "Enabled" },
            { type = "cycle", key = "autoEscapeKey", label = "Keybind", opts = OPT.keyList },
            { type = "info", label = "Press the bound key to escape the killer." },
        },
        keywords = "auto escape keybind run away",
        subFn = function() return "key " .. tostring(state.autoEscapeKey or "None") end })
    addDef({ cat = 4, title = "Downed Fire", icon = "player", key = "downedFire",
        controls = {
            { type = "toggle", key = "downedFire", label = "Enabled" },
            { type = "cycle", key = "downedFireKey", label = "Keybind", opts = OPT.keyList },
            { type = "info", label = "Fires Twist of Fate while downed (key or left click)." },
        },
        keywords = "downed fire twist of fate weapon",
        subFn = function() return "key " .. tostring(state.downedFireKey or "None") end })
    addDef({ cat = 4, title = "Pallet Magnet", icon = "player", key = "palletMagnet",
        controls = { { type = "toggle", key = "palletMagnet", label = "Enabled" },
            { type = "info", label = "Press X in game to drop the nearest pallet." } },
        keywords = "pallet magnet drop stun" })

    -- Teleport (5)
    addDef({ cat = 5, title = "TP Lobby", icon = "teleport", key = "tpLobby", keywords = "teleport lobby return home" })
    addDef({ cat = 5, title = "Teleport to Player", icon = "teleport",
        info = "Enter an exact player name or display name.",
        controls = {
            { type = "textbox", label = "Player name", placeholder = "Player name", buttonLabel = "Teleport",
                onApply = function(text)
                    local name = tostring(text or ""):match("^%s*(.-)%s*$")
                    if name == "" then return "Enter a player name" end
                    local ok = ENGINE.teleportManager:TeleportToPlayer(name)
                    return ok and ("Teleported to " .. name) or ("Player not found: " .. name)
                end },
        },
        keywords = "teleport player goto spectate" })
    addDef({ cat = 5, title = "Exit Point", icon = "teleport", cycle = "exitPoint", opts = OPT.exitPointList,
        controls = {
            { type = "cycle", key = "exitPoint", label = "Point", opts = OPT.exitPointList },
            { type = "button", label = "Teleport to Point", action = function()
                local name = tostring(state.exitPoint or "Lobby (original)")
                if ENGINE.teleportManager:TeleportToExitPoint(name) then
                    showToast("Teleported: " .. name)
                else
                    showToast("Unknown point")
                end
            end },
        },
        keywords = "teleport exit point lobby castle outlast club roof sea village",
        subFn = function() return tostring(state.exitPoint or "Lobby (original)") end })
    addDef({ cat = 5, title = "Nearest Generator", icon = "teleport", keywords = "teleport generator nearest gen", sub = "Teleport to generator",
        action = function() ENGINE.teleportManager:TeleportToNearestGenerator() end })
    addDef({ cat = 5, title = "Nearest Gate", icon = "teleport", keywords = "teleport gate exit nearest", sub = "Teleport to gate",
        action = function() ENGINE.teleportManager:TeleportToNearestGate() end })
    addDef({ cat = 5, title = "Nearest Hook", icon = "teleport", keywords = "teleport hook nearest", sub = "Teleport to hook",
        action = function() ENGINE.teleportManager:TeleportToNearestHook() end })
    addDef({ cat = 5, title = "Teleport Height", icon = "teleport",
        controls = { { type = "slider", key = "tpOffset", label = "Teleport height", low = 0, high = 10, step = 1, unit = " st" } },
        keywords = "teleport offset height",
        subFn = function() return tostring(tonumber(state.tpOffset) or 3) .. " st" end })

    -- Extra (6)
    addDef({ cat = 6, title = "Heal", icon = "player", keywords = "heal health restore", sub = "Restore full health",
        action = function()
            local char = LP.Character
            if not char then showToast("Character not found") return end
            local hum = ENGINE.Utilities.GetHumanoid(char)
            if hum then hum.Health = hum.MaxHealth; showToast("Health restored") end
        end })
    addDef({ cat = 6, title = "Set All Boosts to 100", icon = "extra", keywords = "boosts repair speed heal bleed", sub = "Max every boost",
        action = function()
            local char = LP.Character
            if not char then showToast("Character not found") return end
            char:SetAttribute("repairboost", 100)
            char:SetAttribute("speedboost", 100)
            char:SetAttribute("healboost", 100)
            char:SetAttribute("bleedboost", 100)
            showToast("All boosts set to 100")
        end })
    addDef({ cat = 6, title = "Anti-Fling", icon = "extra", key = "antiFling", keywords = "anti fling protect" })
    addDef({ cat = 6, title = "Fling Nearest Player", icon = "extra", keywords = "fling nearest launch", sub = "Launch nearest player",
        action = function() ENGINE.funFeatures:FlingNearest() end })
    addDef({ cat = 6, title = "Fling All", icon = "extra", keywords = "fling all launch", sub = "Launch every player",
        action = function() ENGINE.funFeatures:FlingAll() end })
    addDef({ cat = 6, title = "Fling", icon = "extra", key = "fling",
        controls = {
            { type = "toggle", key = "fling", label = "Enabled" },
            { type = "slider", key = "flingStrength", label = "Fling power", low = 1000, high = 50000, step = 100 },
        },
        keywords = "fling launch power",
        subFn = function() return "power " .. tostring(math.floor(tonumber(state.flingStrength) or 10000)) end })
    addDef({ cat = 6, title = "Auto Fling", icon = "extra", key = "autoFling", keywords = "auto fling launch" })
    addDef({ cat = 6, title = "Bypass Gate", icon = "extra", key = "bypassGate", keywords = "bypass gate open gate" })
    addDef({ cat = 6, title = "Anti AFK", icon = "extra", key = "antiAfk", keywords = "anti afk idle kick" })
    addDef({ cat = 6, title = "Tung Tung Sahur", icon = "extra", key = "sahura", keywords = "sahura tung tung model brainrot" })
    addDef({ cat = 6, title = "Homelander", icon = "extra", keywords = "homelander script fun", sub = "Load Homelander script",
        action = function() ENGINE.funFeatures:LoadHomelander() end })
    addDef({ cat = 6, title = "Mask: Alex", icon = "extra", keywords = "mask alex chainsaw killer power", sub = "Chainsaw mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Alex") end })
    addDef({ cat = 6, title = "Mask: Tony", icon = "extra", keywords = "mask tony fists killer power", sub = "Fists mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Tony") end })
    addDef({ cat = 6, title = "Mask: Brandon", icon = "extra", keywords = "mask brandon speed killer power", sub = "Speed mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Brandon") end })
    addDef({ cat = 6, title = "Mask: Jake", icon = "extra", keywords = "mask jake lunge killer power", sub = "Long lunge mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Jake") end })
    addDef({ cat = 6, title = "Mask: Richter", icon = "extra", keywords = "mask richter invisibility killer power", sub = "Invisibility mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Richter") end })
    addDef({ cat = 6, title = "Mask: Graham", icon = "extra", keywords = "mask graham vault killer power", sub = "Fast vault mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Graham") end })
    addDef({ cat = 6, title = "Mask: Richard", icon = "extra", keywords = "mask richard standard killer power", sub = "Standard mask power",
        action = function() ENGINE.killerAbilities:ActivateMaskPower("Richard") end })
    addDef({ cat = 6, title = "Streamer Mode", icon = "player", key = "streamer",
        controls = {
            { type = "toggle", key = "streamer", label = "Enabled" },
            { type = "textbox", label = "Fake name", placeholder = "VdUser", buttonLabel = "Set",
                onApply = function(text)
                    local value = tostring(text or ""):match("^%s*(.-)%s*$")
                    if value == "" then return "Enter a name" end
                    state.streamerName = value
                    if state.streamer then ENGINE.streamerManager:setFakeName(value) end
                    return "Fake name: " .. value
                end },
            { type = "textbox", label = "Fake level", placeholder = "999", buttonLabel = "Set",
                onApply = function(text)
                    local value = tostring(text or ""):match("^%s*(.-)%s*$")
                    if value == "" then return "Enter a level" end
                    state.streamerLevel = value
                    if state.streamer then ENGINE.streamerManager:setFakeLevel(value) end
                    return "Fake level: " .. value
                end },
        },
        keywords = "streamer spoofer fake name level hide identity",
        subFn = function() return tostring(state.streamerName or "VdUser") .. " · lvl " .. tostring(state.streamerLevel or "999") end })

    -- HUD (7)
    addDef({ cat = 7, title = "Custom HUD", icon = "hud", key = "hud", keywords = "hud overlay custom gui" })
    addDef({ cat = 7, title = "Watermark", icon = "hud", key = "watermarkEnabled",
        controls = {
            { type = "toggle", key = "watermarkEnabled", label = "Enabled" },
            { type = "slider", key = "watermarkSize", label = "Text size", low = 10, high = 24, step = 1 },
            { type = "cycle", key = "watermarkPosition", label = "Position", opts = OPT.watermarkPosList },
            { type = "cycle", key = "watermarkColor", label = "Color", opts = OPT.colorList },
        },
        keywords = "watermark text overlay hud",
        subFn = function() return tostring(state.watermarkPosition or "Top Right") .. " · " .. tostring(state.watermarkSize or 15) end })

    -- Style (8)
    addDef({ cat = 8, title = "Back Item", icon = "style", cycle = "backItem", opts = OPT.backList,
        controls = {
            { type = "cycle", key = "backItem", label = "Item", opts = OPT.backList },
            { type = "toggle", key = "backHideHair", label = "Hide hair" },
            { type = "toggle", key = "backHideClothes", label = "Hide clothes" },
            { type = "button", label = "Rotate back", action = function() if Back then Back.Rotate() end end },
            { type = "button", label = "Clear back", action = function()
                if Back then Back.Clear() end
                state.backItem, state.backHideHair, state.backHideClothes = "None", false, false
                showToast("Back cleared")
            end },
        },
        keywords = "back accessory cosmetics style wings cape" })
    addDef({ cat = 8, title = "Hide Hair", icon = "style", key = "backHideHair", keywords = "back hair style" })
    addDef({ cat = 8, title = "Hide Clothes", icon = "style", key = "backHideClothes", keywords = "back clothes style" })
    addDef({ cat = 8, title = "Custom Back", icon = "style", keywords = "custom back asset id style url link",
        info = "Wear any Roblox catalog asset on your back. Enter an asset ID or paste a catalog link.",
        subFn = function()
            if tostring(state.customBackId or "") ~= "" then
                return "Asset " .. tostring(state.customBackId)
            end
            return "No asset"
        end,
        controls = {
            { type = "textbox", label = "Roblox asset ID", placeholder = "e.g. 123456789", buttonLabel = "Wear",
                onApply = function(text)
                    local id = parseAssetId(text)
                    if not id then return "Need a numeric asset ID (1-20 digits)" end
                    state.customBackId = id
                    state.customBackUrl = ""
                    return "Custom back set to asset " .. id
                end },
            { type = "textbox", label = "Catalog link", placeholder = "https://www.roblox.com/catalog/123456789/...", buttonLabel = "Use link",
                onApply = function(text)
                    local s = tostring(text or "")
                    if not string.lower(s):find("roblox.com", 1, true) then return "Paste a full roblox.com catalog link" end
                    local id = parseAssetId(s)
                    if not id then return "No asset ID found in that link" end
                    state.customBackUrl = s:match("^%s*(.-)%s*$")
                    state.customBackId = id
                    return "Linked asset " .. id
                end },
            { type = "button", label = "Remove back item", action = function()
                state.customBackId = ""
                state.customBackUrl = ""
                state.backItem = "None"
                if Back then Back.Clear() end
                showToast("Back item removed")
            end },
        } })
    addDef({ cat = 8, title = "Particle Aura", icon = "style", key = "auraEnabled",
        info = "Animated particle aura attached to your character. Pick a style and color; the aura renders in-game while enabled.",
        controls = {
            { type = "toggle", key = "auraEnabled", label = "Enabled" },
            { type = "cycle", key = "auraParticle", label = "Particle", opts = OPT.auraList },
            { type = "cycle", key = "auraColor", label = "Color", opts = OPT.auraColorList },
        },
        keywords = "aura particle effect style",
        subFn = function() return tostring(state.auraParticle or "angel") .. " · " .. tostring(state.auraColor or "White") end })
    addDef({ cat = 8, title = "Aura Particle", icon = "style", cycle = "auraParticle", opts = OPT.auraList, keywords = "aura particle style" })
    addDef({ cat = 8, title = "Aura Particle Texture", icon = "style", keywords = "aura particle texture id custom overlay style",
        info = "Custom particle texture for the aura. Enter a texture asset ID or paste a catalog / decal link.",
        subFn = function()
            local id = tostring(state.auraTextureId or "")
            return id ~= "" and ("Texture " .. id) or "Default"
        end,
        controls = {
            { type = "textbox", label = "Texture asset ID", placeholder = "e.g. 987654321", buttonLabel = "Set",
                onApply = function(text)
                    local id = parseAssetId(text)
                    if not id then return "Need a numeric texture asset ID" end
                    state.auraTextureId = id
                    state.auraTextureUrl = ""
                    return "Aura texture set to " .. id
                end },
            { type = "textbox", label = "Texture link", placeholder = "https://www.roblox.com/library/...", buttonLabel = "Use link",
                onApply = function(text)
                    local s = tostring(text or "")
                    if not string.lower(s):find("roblox.com", 1, true) then return "Paste a full roblox.com link" end
                    local id = parseAssetId(s)
                    if not id then return "No asset ID found in that link" end
                    state.auraTextureUrl = s:match("^%s*(.-)%s*$")
                    state.auraTextureId = id
                    return "Aura texture linked: " .. id
                end },
            { type = "button", label = "Clear texture", action = function()
                state.auraTextureId = ""
                state.auraTextureUrl = ""
                showToast("Aura texture cleared")
            end },
        } })
    addDef({ cat = 8, title = "Aura Color", icon = "style", cycle = "auraColor", opts = OPT.auraColorList, keywords = "aura color style" })

    -- Settings (9): themes
    for i, p in ipairs(palettes) do
        addDef({ cat = 9, title = p.name, icon = "style", keywords = "theme palette color " .. string.lower(p.name),
            paletteColors = p.colors, paletteIndex = i,
            selectionFn = function() return state.palette == i end,
            action = function() state.palette = i; markDirty() end,
            subFn = function() return state.palette == i and "Active palette" or ("#" .. string.lower(p.hex[2])) end })
    end
    addDef({ cat = 9, title = "Custom Accent", icon = "style", key = "customAccent", keywords = "custom accent color picker settings" })
    addDef({ cat = 9, title = "Accent Color", icon = "style", keywords = "accent hex color settings",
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
                end },
        } })
    addDef({ cat = 9, title = "Window Opacity", icon = "settings", keywords = "opacity transparency settings",
        subFn = function() return tostring(math.floor((tonumber(state.opacity) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "opacity", label = "Opacity", low = 0.5, high = 1, step = 0.05, unit = "" } } })
    addDef({ cat = 9, title = "BG Brightness", icon = "settings", keywords = "brightness background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgBrightness) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "bgBrightness", label = "Brightness", low = 0.6, high = 1.4, step = 0.05 } } })
    addDef({ cat = 9, title = "BG Saturation", icon = "settings", keywords = "saturation background settings",
        subFn = function() return tostring(math.floor((tonumber(state.bgSaturation) or 1) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "bgSaturation", label = "Saturation", low = 0, high = 1.6, step = 0.05 } } })
    addDef({ cat = 9, title = "Corner Radius", icon = "settings", keywords = "radius round corners settings",
        subFn = function() return tostring(math.floor(tonumber(state.radius) or 12)) .. " px" end,
        controls = { { type = "slider", key = "radius", label = "Corner radius", low = 4, high = 24, step = 2, unit = " px" } } })
    addDef({ cat = 9, title = "Glow Strength", icon = "settings", keywords = "glow settings",
        subFn = function() return tostring(math.floor((tonumber(state.glow) or 0.6) * 100 + 0.5)) .. "%" end,
        controls = { { type = "slider", key = "glow", label = "Glow", low = 0, high = 1, step = 0.05 } } })
    addDef({ cat = 9, title = "Background FX", icon = "settings", cycle = "bgEffect", opts = OPT.bgEffectList, keywords = "background effect stars particles gradient settings" })
    addDef({ cat = 9, title = "Screen Effects", icon = "settings", cycle = "screenFx", opts = OPT.screenFxList,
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
    addDef({ cat = 9, title = "Card Density", icon = "settings", cycle = "density", opts = OPT.densityList, keywords = "density cards compact settings" })
    addDef({ cat = 9, title = "Interface Motion", icon = "settings", key = "motion", keywords = "motion animation settings" })
    addDef({ cat = 9, title = "Banner Sparks", icon = "settings", key = "sparks", keywords = "sparks settings" })
    addDef({ cat = 9, title = "Window Scale", icon = "settings", keywords = "window scale zoom settings",
        subFn = function() return tostring(math.floor(tonumber(state.zoom) or 85)) .. "%" end,
        controls = { { type = "slider", key = "zoom", label = "Window scale", low = 75, high = 125, step = 5, unit = "%" } } })
    addDef({ cat = 9, title = "Shortcuts", icon = "settings", keywords = "shortcuts keys settings",
        info = "Right Ctrl — show or hide this menu.\nK — hide or restore the menu.\nRight-click any tile or press its gear to open settings." })
    addDef({ cat = 9, title = "Game Keybinds", icon = "settings", keywords = "keybinds keys in game settings",
        info = "T — teleport forward.\nG — fake parry pulse.\nR — quick repair.\nB — emote wheel.\nX — pallet magnet drop.\nAuto Escape / Downed Fire keys are set on their tiles." })
    addDef({ cat = 9, title = "Configs", icon = "configs", keywords = "configs create load save remove auto load unload",
        info = "Create, save, load, remove configs and manage auto load / unload.",
        action = function() openConfigs() end })
    addDef({ cat = 9, title = "Reset Settings", icon = "settings", keywords = "reset settings defaults",
        info = "Restores every BysterHub setting and theme to its default value.",
        action = function()
            for k in pairs(state) do state[k] = nil end
            local fresh = deepCopy(DEFAULTS)
            for k, v in pairs(fresh) do state[k] = v end
            activeConfigName = ""
            state.activeConfig = ""
            if Back then Back.Clear() end
            closeSettingsNow()
            closeConfigsNow()
            if searchBox then searchBox.Text = "" end
            markDirty()
            refresh()
            fit(true)
        end })
        local catNames = {
            [1] = "Combat", [2] = "Movement", [3] = "Visuals", [4] = "Survivor",
            [5] = "Teleport", [6] = "Extra", [7] = "HUD", [8] = "Style",
        }
        local catTabs, catSides, catCount = {}, {}, {}
        local function getCatTab(cat)
            local t = catTabs[cat]
            if not t then
                t = W:Tab({ Name = tostring(catNames[cat] or ("VD " .. tostring(cat))) })
                catTabs[cat] = t
                catSides[cat] = { Left = 0, Right = 0 }
                catCount[cat] = 0
            end
            return t
        end
        for c = 1, 8 do getCatTab(c) end
        local function nextSide(cat)
            local s = catSides[cat]
            local l, r = s.Left or 0, s.Right or 0
            if l <= r then
                s.Left = l + 1
                return "Left"
            else
                s.Right = r + 1
                return "Right"
            end
        end
        local function preciseOf(step)
            step = tonumber(step) or 1
            if step >= 1 then return 0 end
            local s = string.format("%.4g", step)
            local dec = s:match("%.(%d+)")
            return dec and #dec or 0
        end
        local flagSeq = 0
        local function newFlag(prefix, key)
            flagSeq = flagSeq + 1
            return "vd_" .. tostring(prefix or "c") .. "_" .. tostring(key or "x") .. "_" .. flagSeq
        end
        local function addDefControls(sec, def, c)
            local t = c.type
            local key = c.key
            if t == "toggle" and key then
                sec:Toggle({
                    Name = tostring(c.label or key),
                    Flag = newFlag("tg", key),
                    Value = state[key] == true,
                    Callback = function(v) state[key] = v == true; markViolenceDirty() end,
                })
            elseif t == "slider" and key then
                local low = tonumber(c.low) or 0
                local high = tonumber(c.high) or 100
                sec:Slider({
                    Name = tostring(c.label or key),
                    Flag = newFlag("sl", key),
                    Min = low,
                    Max = high,
                    Precise = preciseOf(c.step),
                    Unit = tostring(c.unit or ""),
                    Value = tonumber(state[key]) or low,
                    Callback = function(v) state[key] = v; markViolenceDirty() end,
                })
            elseif t == "cycle" and key then
                local opts = type(c.opts) == "table" and c.opts or {}
                local cur = tostring(state[key] or "")
                local sel = 1
                for i = 1, #opts do
                    if tostring(opts[i]) == cur then sel = i break end
                end
                local names = {}
                for i = 1, #opts do names[i] = tostring(opts[i]) end
                sec:Dropdown({
                    Name = tostring(c.label or key),
                    Flag = newFlag("cy", key),
                    List = singleSelectList(names, sel, function(i) state[key] = opts[i]; markViolenceDirty() end),
                })
            elseif t == "textbox" then
                local fn = c.onApply
                sec:Textbox({
                    Name = tostring(c.label or "Input"),
                    Flag = newFlag("tb", nil),
                    Placeholder = tostring(c.placeholder or c.label or ""),
                    Callback = function(text)
                        markViolenceDirty()
                        if type(fn) == "function" then
                            local okv, msg = pcall(fn, text)
                            if okv and msg then showToast(msg) end
                        end
                    end,
                })
            elseif t == "button" then
                local fn = c.action
                if type(fn) == "function" then
                    sec:Button({
                        Name = tostring(c.label or "Run"),
                        Callback = function() markViolenceDirty(); pcall(fn) end,
                    })
                end
            elseif t == "info" then
                if c.label then sec:Label({ Text = tostring(c.label) }) end
            end
        end
        for _, def in ipairs(healthDefs) do
            local cat = tonumber(def.cat)
            local tab = cat and catTabs[cat]
            if tab then
                catCount[cat] = (catCount[cat] or 0) + 1
                local side = nextSide(cat)
                local sec = tab:Section({ Name = tostring(def.title or "Feature"), Side = side })
                local rendered = false
                if type(def.controls) == "table" and #def.controls > 0 then
                    for _, c in ipairs(def.controls) do addDefControls(sec, def, c) end
                    rendered = true
                end
                if not rendered then
                    local key = def.key
                    if def.cycle and type(def.opts) == "table" then
                        local opts = def.opts
                        local ckey = def.cycle
                        local cur = tostring(state[ckey] or "")
                        local sel = 1
                        for i = 1, #opts do
                            if tostring(opts[i]) == cur then sel = i break end
                        end
                        local names = {}
                        for i = 1, #opts do names[i] = tostring(opts[i]) end
                        sec:Dropdown({
                            Name = tostring(def.title or ckey),
                            Flag = newFlag("dc", ckey),
                            List = singleSelectList(names, sel, function(i) state[ckey] = opts[i]; markViolenceDirty() end),
                        })
                    elseif key then
                        sec:Toggle({
                            Name = tostring(def.title or key),
                            Flag = newFlag("dt", key),
                            Value = state[key] == true,
                            Callback = function(v) state[key] = v == true; markViolenceDirty() end,
                        })
                    elseif type(def.action) == "function" then
                        sec:Button({
                            Name = tostring(def.title or "Run"),
                            Callback = function() markViolenceDirty(); pcall(def.action) end,
                        })
                    elseif def.info then
                        sec:Label({ Text = tostring(def.info) })
                    end
                end
            end
        end
    end

    --================ Config tab ================
    local tabCfg = W:Tab({ Name = "Config" })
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
    pcall(Violence.shutdown)
    menuInfoTick, menuInfoTab, infoFeatureSub = nil, nil, nil
    violenceDirty = false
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
    if violenceDirty then
        violenceDirty = false
        pcall(Violence.applyState)
    end
    if menuInfoTick and menuWindow and menuWindow.Enabled and menuInfoTab and menuInfoTab.Visible then
        pcall(menuInfoTick, now)
    end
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
}
