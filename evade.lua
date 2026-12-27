--[[
  Byster Hub · SCP: Roleplay client FX (place 5041144419)
  v2.6.7 — Bracket V3.2 menu, platform styles (Disk / Disk + Symbols / Ring),
            flat ground-aligned glyph panel, floor-projected jump shape
            (Circle / Diamond / Square / Triangle / Hexagon / Star) fired on
            landing: Circle uses the catalog Circle-Stroke image
            (rbxassetid://108556680453287, same asset as the platform ring)
            projected onto the floor as a smooth ellipse with layered
            glow / body / white-hot core; angular shapes are world-aligned
            exact polygons drawn as capsule strokes with round joins,
            smooth expand + fade, near-plane clipped, no duplicates,
            wide conical striped China hat with dense stripe lines,
            local player smoke columns, own-char chams + particles,
            anti-cheat-guarded acid World FX (CC + Bloom + softness + Ambient),
            Nebula skybox, anti-cheat-guarded camera FOV override,
            heavy spinbot, neon bullet tracers, short-only hit sounds
            (5 punchy "tung" + balloon pop + boink, all cut within 0.25 s)

  Features:
    * Bottom / platform under the local character — 3 modes: Ring, Disk,
      Disk + Symbols. 19 variants, each with its own disc decoration (clean,
      halo, pulse rings, tech ticks, inner star, orbit gems, vortex, rune...;
      plain Disk mode gets a unique look per variant).
      Flat multi-layer glyphs lying on the ground plane, beads, diamonds,
      ticks, rainbow / custom color, glow, size, transparency, walk delay,
      tilt while moving. Position: on ground, above head or under feet.
      Jump shock shape fires on landing: one expanding + fading outline.
    * Circle smoke — 8 ring-mounted particle emitters, density / lifetime /
      size / rise / opacity sliders, tinted with the circle color.
    * Player smoke — local-only thick smoke on other players (column / aura /
      storm styles), big, bright and readable from far away, range limit.
    * Chams for your own character — Highlight outline + soft fill, colorpicker,
      opacity sliders, always-on-top, rainbow option.
    * China hat — local wide conical hat resting on the head, built from many
      glowing stripe panels that run upward from the wide rim and converge at
      the apex: vertical stripe colors / rainbow / neon glow / transparency /
      size / height / spin / stripe count (4-128, default 96).
    * Character particles — local sparkle aura around your character.
    * World — anti-cheat-guarded local ColorCorrectionEffect + BloomEffect +
      BlurEffect + Ambient / OutdoorAmbient: acid-green default, brightness,
      contrast, saturation, bloom controls, glass softness, tint color and
      palettes. Game resets are blocked by __newindex guards; the game reads
      vanilla values back through __index masking.
    * Nebula (туманность) — anti-cheat-guarded local Sky override: 6 nebula
      palettes (Purple nebula, Deep space, Twilight, Redshift, Vaporwave,
      Violet clouds), star count slider. Game writes to the Sky are forced back
      to the nebula, game reads see the vanilla sky, and the Sky/Destroy/
      ClearAllChildren/GetChildren paths are shielded.
    * Camera FOV — anti-cheat-guarded FieldOfView override: game resets are
      forced back by __newindex + per-frame sync, and game reads see the
      vanilla FOV through __index masking.
    * Spinbot — heavy body spinner: rapidly rotates the local character's
      root with AutoRotate disabled while active; adjustable speed up to
      3600 deg/s.
    * Jump circle — fires once on landing: Humanoid.StateChanged -> Landed
      event plus a polling fallback (state machine / height above the floor
      via raycast) spawn one shape on the floor under you, expands with an
      ease-out curve, fades in / out with smoothstep. Circle uses the catalog
      Circle-Stroke image (rbxassetid://108556680453287, same asset as the
      platform ring) stretched onto the floor-projected ellipse — perfectly
      smooth, no polygon edges — stacked in glow / body / white-hot layers.
      Diamond, square, triangle, hexagon and golden-ratio star are exact
      world-aligned polygons drawn as capsule strokes with round joins and the
      same layered neon tube. Minimum 0.42 s lifetime so even a tiny expand
      time is clearly visible; edges are clipped against the camera near
      plane so the shape never vanishes off-screen. One live instance only —
      no duplicates on jumps, bunny hops or landings.
    * Hit sounds — 7 short presets only: Tung Mid, Tung Sharp, Tung Bright,
      Tung Crisp, Tung Double, Balloon Pop, Boink. No bass / long clips,
      every layer is cut within 0.25 s, volume up to 4.0.
    * Bullet tracers — muzzle-to-hit neon line (soft bloom + glow + white-hot core),
      longer lifetime, presets + custom colorpicker.

  Anti-cheat:
    * every GUI lives in gethui -> CoreGui -> PlayerGui, random names,
      protect_gui when available; the platform, jump shape and tracers are pure
      ScreenGui overlay frames (no workspace parts), only the local invisible
      glyph panel is a client-only part
    * own chams Highlight lives under CurrentCamera with Adornee = character
    * single chained __namecall hook (hookmetamethod + checkcaller) with pure-Lua
      body, restored exactly; Kick on LocalPlayer blocked
    * GunRemote shots detected by payload shape, real hitPart triggers the sound
    * sounds are local-only (SoundService:PlayLocalSound)
    * all runtime work is pcall-guarded and errors show on screen + status row

  Menu: RightShift (Bracket V3.2 window).
]]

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
        on = false, variant = 9, platform = 3, position = 1,
        rainbow = false, customColor = false, color = DEFAULT_CHAMS_COLOR,
        glow = true, radius = 3, speed = 1.2, symbols = true,
        thickness = 8, hz = 30, transparency = 0.35, walkDelay = 0.0, tilt = true,
        smoke = false, smokeRate = 20, smokeLife = 1.4, smokeSize = 2.0,
        smokeRise = 2.0, smokeOpacity = 0.55,
    },
    hit = { on = false, index = 1, volume = 3.0, range = 350, requireFire = false },
    tracer = {
        on = false, colorIndex = 1, customColor = Color3.fromRGB(125, 240, 255), useCustom = false,
        life = 0.65, thickness = 3.2,
    },
    chams = {
        on = false, color = DEFAULT_CHAMS_COLOR, outline = 1.0, fill = 0.12,
        alwaysOnTop = true, rainbow = false,
    },
    hat = {
        on = false, color = DEFAULT_HAT_COLOR, rainbow = false, glow = true, stripes = true,
        transparency = 0.22, size = 1.0, height = 0.55, spin = 0.7, bands = 96,
    },
    camera = {
        fovOn = false, fov = 90,
        spinbot = false, spinbotSpeed = 1800,
    },
    jumpCircle = {
        on = false, color = Color3.fromRGB(255, 144, 179),
        shape = "ring",
        startRadius = 0.25, maxRadius = 7.5, expandTime = 0.6,
        opacity = 0.95, glow = 0.65, thickness = 6,
    },
    world = {
        on = false,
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
        on = false, rainbow = false, color = Color3.fromRGB(255, 180, 215),
        rate = 8, life = 1.1, size = 0.5, speed = 1.0, height = 0.4,
    },
    playerSmoke = {
        on = false, style = 1, range = 450, rate = 12, life = 2.4, size = 3.2,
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
	PaletteAsset.SVPicker.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if SVRender then
				SVRender:Disconnect()
			end
			SVRender = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible then SVRender:Disconnect() end
				local Mouse = BracketUIS:GetMouseLocation()
				local ColorX = math.clamp(Mouse.X - PaletteAsset.SVPicker.AbsolutePosition.X,0,PaletteAsset.SVPicker.AbsoluteSize.X) / PaletteAsset.SVPicker.AbsoluteSize.X

				local ColorY = math.clamp(Mouse.Y - (PaletteAsset.SVPicker.AbsolutePosition.Y + 36),0,PaletteAsset.SVPicker.AbsoluteSize.Y) / PaletteAsset.SVPicker.AbsoluteSize.Y
				Colorpicker.Value[2] = ColorX
				Colorpicker.Value[3] = 1 - ColorY
				Update()
			end)
		end
	end)
	PaletteAsset.SVPicker.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if SVRender then
				SVRender:Disconnect()
			end
		end
	end)
	PaletteAsset.Hue.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if HueRender then
				HueRender:Disconnect()
			end
			HueRender = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible then HueRender:Disconnect() end
				local Mouse = BracketUIS:GetMouseLocation()
				local ColorX = math.clamp(Mouse.X - PaletteAsset.Hue.AbsolutePosition.X,0,PaletteAsset.Hue.AbsoluteSize.X) / PaletteAsset.Hue.AbsoluteSize.X
				Colorpicker.Value[1] = 1 - ColorX
				Update()
			end)
		end
	end)
	PaletteAsset.Hue.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if HueRender then
				HueRender:Disconnect()
			end
		end
	end)
	PaletteAsset.Alpha.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if AlphaRender then
				AlphaRender:Disconnect()
			end
			AlphaRender = BracketRunService.RenderStepped:Connect(function()
				if not PaletteAsset.Visible then AlphaRender:Disconnect() end
				local Mouse = BracketUIS:GetMouseLocation()
				local ColorX = math.clamp(Mouse.X - PaletteAsset.Alpha.AbsolutePosition.X,0,PaletteAsset.Alpha.AbsoluteSize.X) / PaletteAsset.Alpha.AbsoluteSize.X
				Colorpicker.Value[4] = math.floor(ColorX * 10^2) / (10^2) -- idk %.2f little bit broken with this
				Update()
			end)
		end
	end)
	PaletteAsset.Alpha.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			if AlphaRender then
				AlphaRender:Disconnect()
			end
		end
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
local menuTabs = {}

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

local function buildInfoTab(tabInfo, Bracket)
    local C = {
        card = Color3.fromRGB(22, 16, 28),
        surface = Color3.fromRGB(34, 25, 42),
        stroke = Color3.fromRGB(84, 52, 78),
        accent = Color3.fromRGB(255, 144, 179),
        text = Color3.fromRGB(246, 232, 240),
        muted = Color3.fromRGB(168, 146, 168),
        good = Color3.fromRGB(120, 235, 170),
        warn = Color3.fromRGB(255, 205, 110),
        bad = Color3.fromRGB(255, 105, 125),
    }

    local function mk(class, props, parent)
        local ok, obj = pcall(Instance.new, class)
        if not ok or not obj then return nil end
        for k, v in pairs(props or {}) do
            pcall(function() obj[k] = v end)
        end
        if parent then pcall(function() obj.Parent = parent end) end
        return obj
    end

    local function mkLabel(parent, props)
        local base = {
            BackgroundTransparency = 1,
            TextColor3 = C.text,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center,
            RichText = true,
        }
        for k, v in pairs(props or {}) do base[k] = v end
        return mk("TextLabel", base, parent)
    end

    local function card(parent, height)
        local f = mk("Frame", {
            Size = UDim2.new(1, 0, 0, height),
            BackgroundColor3 = C.card,
            BorderSizePixel = 0,
        }, parent)
        if not f then return nil end
        mk("UICorner", { CornerRadius = UDim.new(0, 8) }, f)
        mk("UIStroke", { Color = C.stroke, Thickness = 1, Transparency = 0.4 }, f)
        return f
    end

    local function shortText(s, n)
        s = tostring(s or "")
        if #s > n and n > 3 then return s:sub(1, n - 3) .. "..." end
        return s
    end

    local function colorHex(c)
        return string.format("%02X%02X%02X",
            math.floor(math.clamp(c.R, 0, 1) * 255 + 0.5),
            math.floor(math.clamp(c.G, 0, 1) * 255 + 0.5),
            math.floor(math.clamp(c.B, 0, 1) * 255 + 0.5))
    end

    local infoExecutor = "Unknown"
    pcall(function()
        local fn = nil
        if type(identifyexecutor) == "function" then
            fn = identifyexecutor
        elseif type(getexecutorname) == "function" then
            fn = getexecutorname
        end
        if fn then
            local ok, name = pcall(fn)
            if ok and name and tostring(name) ~= "" then
                infoExecutor = tostring(name)
            end
        end
    end)

    local infoGameName = tostring(game.Name or ("Place " .. tostring(game.PlaceId)))
    local infoCreator = ""
    pcall(function()
        local ms = game:GetService("MarketplaceService")
        task.spawn(function()
            local ok, data = pcall(function() return ms:GetProductInfo(game.PlaceId) end)
            if ok and type(data) == "table" then
                if data.Name and tostring(data.Name) ~= "" then
                    infoGameName = tostring(data.Name)
                end
                if type(data.Creator) == "table" and data.Creator.Name then
                    infoCreator = tostring(data.Creator.Name)
                end
            end
        end)
    end)

    local infoPane = nil
    pcall(function()
        local container = Bracket and Bracket.ScreenAsset and Bracket.ScreenAsset.Window and Bracket.ScreenAsset.Window.TabContainer
        if container then
            for _, child in ipairs(container:GetChildren()) do
                if child:IsA("ScrollingFrame") then
                    infoPane = child
                    break
                end
            end
        end
    end)
    local left = infoPane and infoPane:FindFirstChild("LeftSide") or nil
    local right = infoPane and infoPane:FindFirstChild("RightSide") or nil

    if not left or not right then
        local secL = tabInfo:Section({ Name = "Session", Side = "Left" })
        local live = secL:Label({ Text = "Session: --\nFPS: --\nPing: -- ms" })
        local secR = tabInfo:Section({ Name = "Server", Side = "Right" })
        local srv = secR:Label({ Text = "Players: --\nGame: " .. infoGameName .. "\nExecutor: " .. infoExecutor })
        local startedAt = os.clock()
        local frames, accum, last = 0, 0, os.clock()
        connections[#connections + 1] = RunService.RenderStepped:Connect(function(dt)
            frames += 1
            accum += math.min(dt, 1)
            local now = os.clock()
            if now - last < 1 then return end
            last = now
            local fps = 0
            if accum > 0 then fps = math.floor(frames / accum + 0.5) end
            frames, accum = 0, 0
            local elapsed = math.max(0, now - startedAt)
            local ping = 0
            pcall(function()
                if LP and LP.GetNetworkPing then
                    ping = math.floor((LP:GetNetworkPing() or 0) * 1000 + 0.5)
                end
            end)
            pcall(function()
                live:SetText(string.format(
                    "Session: %02d:%02d:%02d\nFPS: %d\nPing: %d ms",
                    math.floor(elapsed / 3600), math.floor((elapsed % 3600) / 60), math.floor(elapsed % 60),
                    fps, ping
                ))
                srv:SetText(string.format(
                    "Players: %d / %d\nGame: %s\nExecutor: %s",
                    #Players:GetPlayers(), Players.MaxPlayers, infoGameName, infoExecutor
                ))
            end)
        end)
        return
    end

    local localId = (LP and LP.UserId) or 0
    local displayName = (LP and tostring(LP.DisplayName or LP.Name)) or "Player"
    local userName = (LP and tostring(LP.Name)) or "Player"

    -- Profile card with avatar bust
    local profile = card(left, 164)
    if profile then
        local avatar = mk("ImageLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -4, 0, 6),
            Size = UDim2.fromOffset(104, 124),
            BackgroundTransparency = 1,
            Image = "rbxthumb://type=AvatarBust&id=" .. tostring(localId) .. "&w=420&h=420",
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 2,
        }, profile)
        if avatar then
            mk("UIGradient", {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.35, 0),
                    NumberSequenceKeypoint.new(1, 0),
                }),
            }, avatar)
        end

        mkLabel(profile, {
            Position = UDim2.fromOffset(14, 14),
            Size = UDim2.new(1, -124, 0, 12),
            Text = "WELCOME BACK,",
            TextSize = 10,
            Font = Enum.Font.GothamBold,
            TextColor3 = C.muted,
        })
        mkLabel(profile, {
            Position = UDim2.fromOffset(14, 27),
            Size = UDim2.new(1, -124, 0, 26),
            Text = displayName,
            TextSize = 20,
            Font = Enum.Font.GothamBold,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
        })
        mkLabel(profile, {
            Position = UDim2.fromOffset(14, 54),
            Size = UDim2.new(1, -124, 0, 14),
            Text = "@" .. userName,
            TextSize = 12,
            TextColor3 = C.muted,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
        })

        local chip1 = mk("Frame", {
            Position = UDim2.fromOffset(14, 132),
            Size = UDim2.fromOffset(44, 22),
            BackgroundColor3 = C.surface,
            BorderSizePixel = 0,
        }, profile)
        if chip1 then
            mk("UICorner", { CornerRadius = UDim.new(0, 6) }, chip1)
            mk("UIStroke", { Color = C.stroke, Thickness = 1, Transparency = 0.4 }, chip1)
            mkLabel(chip1, {
                Size = UDim2.new(1, 0, 1, 0),
                Text = "v" .. VERSION,
                TextSize = 9,
                Font = Enum.Font.GothamBold,
                TextColor3 = C.accent,
                TextXAlignment = Enum.TextXAlignment.Center,
            })
        end

        local chip2 = mk("Frame", {
            Position = UDim2.fromOffset(64, 132),
            Size = UDim2.fromOffset(72, 22),
            BackgroundColor3 = C.surface,
            BorderSizePixel = 0,
        }, profile)
        local sessionChip = nil
        if chip2 then
            mk("UICorner", { CornerRadius = UDim.new(0, 6) }, chip2)
            mk("UIStroke", { Color = C.stroke, Thickness = 1, Transparency = 0.4 }, chip2)
            mk("Frame", {
                Position = UDim2.fromOffset(8, 8),
                Size = UDim2.fromOffset(6, 6),
                BackgroundColor3 = C.good,
                BorderSizePixel = 0,
            }, chip2)
            sessionChip = mkLabel(chip2, {
                Position = UDim2.fromOffset(18, 0),
                Size = UDim2.new(1, -22, 1, 0),
                Text = "00:00:00",
                TextSize = 9,
                TextColor3 = C.muted,
            })
            if sessionChip then
                mk("UICorner", { CornerRadius = UDim.new(0, 3) }, chip2:FindFirstChildOfClass("Frame"))
            end
        end

        -- Game card with game icon
        local gameCard = card(left, 152)
        if gameCard then
            mkLabel(gameCard, {
                Position = UDim2.fromOffset(14, 10),
                Size = UDim2.new(1, -28, 0, 12),
                Text = "GAME",
                TextSize = 10,
                Font = Enum.Font.GothamBold,
                TextColor3 = C.muted,
            })
            local iconWrap = mk("Frame", {
                Position = UDim2.fromOffset(14, 27),
                Size = UDim2.fromOffset(44, 44),
                BackgroundColor3 = C.surface,
                BorderSizePixel = 0,
                ClipsDescendants = true,
            }, gameCard)
            if iconWrap then
                mk("UICorner", { CornerRadius = UDim.new(0, 8) }, iconWrap)
                mk("UIStroke", { Color = C.stroke, Thickness = 1, Transparency = 0.4 }, iconWrap)
                mkLabel(iconWrap, {
                    Size = UDim2.new(1, 0, 1, 0),
                    Text = string.upper(shortText(infoGameName, 1)),
                    TextSize = 18,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = C.muted,
                    TextXAlignment = Enum.TextXAlignment.Center,
                    ZIndex = 1,
                })
                mk("ImageLabel", {
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    Image = "rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150",
                    ScaleType = Enum.ScaleType.Fit,
                    ZIndex = 2,
                }, iconWrap)
            end
            local gameNameLabel = mkLabel(gameCard, {
                Position = UDim2.fromOffset(66, 26),
                Size = UDim2.new(1, -76, 0, 18),
                Text = infoGameName,
                TextSize = 14,
                Font = Enum.Font.GothamBold,
                TextTruncate = Enum.TextTruncate.AtEnd,
                RichText = false,
            })
            local gameSubLabel = mkLabel(gameCard, {
                Position = UDim2.fromOffset(66, 44),
                Size = UDim2.new(1, -76, 0, 14),
                Text = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers) .. " players",
                TextSize = 11,
                TextColor3 = C.muted,
                TextTruncate = Enum.TextTruncate.AtEnd,
                RichText = false,
            })
            local jobId = tostring(game.JobId or "")
            if jobId == "" then jobId = "studio" end
            local jobShort = #jobId > 10 and (jobId:sub(1, 8) .. "...") or jobId
            mkLabel(gameCard, {
                Position = UDim2.fromOffset(14, 79),
                Size = UDim2.new(1, -28, 0, 26),
                Text = "Place " .. tostring(game.PlaceId) .. "\nJob " .. jobShort,
                TextSize = 10,
                TextColor3 = C.muted,
                TextYAlignment = Enum.TextYAlignment.Top,
                TextWrapped = false,
            })

            local function makeButton(xPos, labelText, callback)
                local btn = mk("TextButton", {
                    Position = xPos,
                    Size = UDim2.new(0.5, -19, 0, 24),
                    BackgroundColor3 = C.surface,
                    BackgroundTransparency = 0,
                    BorderSizePixel = 0,
                    Text = labelText,
                    TextColor3 = C.text,
                    TextSize = 11,
                    Font = Enum.Font.GothamMedium,
                    AutoButtonColor = false,
                }, gameCard)
                if not btn then return nil end
                mk("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
                local stroke = mk("UIStroke", { Color = C.stroke, Thickness = 1, Transparency = 0.4 }, btn)
                btn.MouseEnter:Connect(function()
                    pcall(function() btn.BackgroundColor3 = Color3.fromRGB(44, 31, 54) end)
                    if stroke then pcall(function() stroke.Color = C.accent end) end
                end)
                btn.MouseLeave:Connect(function()
                    pcall(function() btn.BackgroundColor3 = C.surface end)
                    if stroke then pcall(function() stroke.Color = C.stroke end) end
                end)
                if callback then
                    btn.MouseButton1Click:Connect(function() pcall(callback) end)
                end
                return btn
            end

            makeButton(UDim2.fromOffset(14, 116), "Rejoin", function()
                local TeleportService = game:GetService("TeleportService")
                task.spawn(function()
                    local ok = pcall(function()
                        if #Players:GetPlayers() <= 1 or game.JobId == "" then
                            TeleportService:Teleport(game.PlaceId, LP)
                        else
                            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
                        end
                    end)
                    if not ok then
                        pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
                    end
                end)
            end)
            local copyBtn = makeButton(UDim2.new(0.5, 3, 0, 116), "Copy Job ID", function()
                local copied = false
                pcall(function()
                    local fn = setclipboard or toclipboard
                    if type(fn) ~= "function" and type(syn) == "table" and type(syn.setclipboard) == "function" then
                        fn = syn.setclipboard
                    end
                    if type(fn) == "function" then
                        fn(tostring(game.JobId))
                        copied = true
                    end
                end)
                if copyBtn then
                    copyBtn.Text = copied and "Copied" or "Unavailable"
                    task.delay(1.2, function()
                        if copyBtn and copyBtn.Parent then copyBtn.Text = "Copy Job ID" end
                    end)
                end
            end)

            -- Analytics card with FPS / ping graphs and figures
            local analytics = card(right, 268)
            local fpsGraph, pingGraph = nil, nil
            local playersVal, sessionVal, gameVal, executorVal = nil, nil, nil, nil

            if analytics then
                mkLabel(analytics, {
                    Position = UDim2.fromOffset(14, 10),
                    Size = UDim2.new(1, -28, 0, 12),
                    Text = "ANALYTICS",
                    TextSize = 10,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = C.muted,
                })

                local function makeGraph(title, yPos, unit, baseScale)
                    local block = mk("Frame", {
                        Position = UDim2.fromOffset(14, yPos),
                        Size = UDim2.new(1, -28, 0, 68),
                        BackgroundTransparency = 1,
                    }, analytics)
                    if not block then return nil end
                    mkLabel(block, {
                        Position = UDim2.fromOffset(0, 0),
                        Size = UDim2.new(0.35, 0, 0, 12),
                        Text = title,
                        TextSize = 10,
                        Font = Enum.Font.GothamBold,
                        TextColor3 = C.muted,
                    })
                    local stats = mkLabel(block, {
                        AnchorPoint = Vector2.new(1, 0),
                        Position = UDim2.new(1, 0, 0, 0),
                        Size = UDim2.new(0.65, 0, 0, 12),
                        Text = "min --  avg --  max --",
                        TextSize = 9,
                        TextColor3 = C.muted,
                        TextXAlignment = Enum.TextXAlignment.Right,
                    })
                    local value = mkLabel(block, {
                        Position = UDim2.fromOffset(0, 10),
                        Size = UDim2.new(1, 0, 0, 24),
                        Text = "--",
                        TextSize = 21,
                        Font = Enum.Font.GothamBold,
                    })
                    local plot = mk("Frame", {
                        Position = UDim2.fromOffset(0, 40),
                        Size = UDim2.new(1, 0, 0, 28),
                        BackgroundTransparency = 1,
                        ClipsDescendants = true,
                    }, block)
                    local bars = {}
                    if plot then
                        mk("Frame", {
                            AnchorPoint = Vector2.new(0, 1),
                            Position = UDim2.fromScale(0, 1),
                            Size = UDim2.new(1, 0, 0, 1),
                            BackgroundColor3 = C.stroke,
                            BorderSizePixel = 0,
                        }, plot)
                        local n = 36
                        for i = 1, n do
                            bars[i] = mk("Frame", {
                                AnchorPoint = Vector2.new(0, 1),
                                Position = UDim2.new((i - 1) / n, 0, 1, 0),
                                Size = UDim2.new(1 / n, -1, 0, 0),
                                BackgroundColor3 = C.accent,
                                BorderSizePixel = 0,
                                BackgroundTransparency = 1,
                            }, plot)
                        end
                    end
                    return {
                        value = value,
                        stats = stats,
                        bars = bars,
                        n = 36,
                        unit = unit,
                        baseScale = baseScale,
                        history = {},
                    }
                end

                fpsGraph = makeGraph("FPS", 28, "fps", 60)
                pingGraph = makeGraph("PING", 102, "ms", 100)

                mk("Frame", {
                    Position = UDim2.fromOffset(14, 178),
                    Size = UDim2.new(1, -28, 0, 1),
                    BackgroundColor3 = C.stroke,
                    BorderSizePixel = 0,
                }, analytics)

                local figures = mk("Frame", {
                    Position = UDim2.fromOffset(14, 188),
                    Size = UDim2.new(1, -28, 0, 64),
                    BackgroundTransparency = 1,
                }, analytics)
                local function addFigure(caption, col, row, initialText)
                    if not figures then return nil end
                    local cell = mk("Frame", {
                        Position = UDim2.new(col == 0 and 0 or 0.5, col == 0 and 0 or 4, 0, row * 33),
                        Size = UDim2.new(0.5, -4, 0, 30),
                        BackgroundTransparency = 1,
                    }, figures)
                    if not cell then return nil end
                    local value = mkLabel(cell, {
                        Size = UDim2.new(1, 0, 0, 16),
                        Text = initialText or "--",
                        TextSize = 14,
                        Font = Enum.Font.GothamBold,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        RichText = false,
                    })
                    mkLabel(cell, {
                        Position = UDim2.fromOffset(0, 16),
                        Size = UDim2.new(1, 0, 0, 11),
                        Text = caption,
                        TextSize = 9,
                        TextColor3 = C.muted,
                    })
                    return value
                end

                playersVal = addFigure("Players", 0, 0, tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers))
                sessionVal = addFigure("Session", 1, 0, "00:00:00")
                gameVal = addFigure("Game", 0, 1, shortText(infoGameName, 18))
                executorVal = addFigure("Executor", 1, 1, shortText(infoExecutor, 18))
            end

            local startedAt = os.clock()
            local frames, accum, lastTick = 0, 0, os.clock()

            local function healthColor(v, good, warn, invert)
                if invert then
                    if v <= good then return C.good elseif v <= warn then return C.warn else return C.bad end
                else
                    if v >= good then return C.good elseif v >= warn then return C.warn else return C.bad end
                end
            end

            local function pushGraph(g, value, color, scaleFloor)
                if not g then return end
                local hist = g.history
                table.insert(hist, value)
                if #hist > g.n then table.remove(hist, 1) end
                local minV, maxV, sum = math.huge, 0, 0
                for _, v in ipairs(hist) do
                    if v < minV then minV = v end
                    if v > maxV then maxV = v end
                    sum += v
                end
                local avg = math.floor(sum / #hist + 0.5)
                local scale = math.max(scaleFloor, maxV * 1.15, 1)
                local hex = colorHex(color)
                local textHex = colorHex(C.text)
                if g.value then
                    g.value.Text = string.format('%d<font size="11" color="#%s"> %s</font>', math.floor(value + 0.5), hex, g.unit)
                end
                if g.stats then
                    g.stats.Text = string.format(
                        'min <font color="#%s">%d</font>  avg <font color="#%s">%d</font>  max <font color="#%s">%d</font>',
                        textHex, math.floor(minV + 0.5), textHex, avg, textHex, math.floor(maxV + 0.5)
                    )
                end
                local count = #hist
                local offset = g.n - count
                for i, bar in ipairs(g.bars) do
                    if bar then
                        local v = hist[i - offset]
                        if v then
                            local frac = math.clamp(v / scale, 0.04, 1)
                            bar.Size = UDim2.new(1 / g.n, -1, 0, math.max(1, math.floor(frac * 27 + 0.5)))
                            bar.BackgroundColor3 = color
                            local age = i - offset - 1
                            bar.BackgroundTransparency = 0.08 + 0.62 * (age / math.max(1, count - 1))
                        else
                            bar.Size = UDim2.new(1 / g.n, -1, 0, 0)
                            bar.BackgroundTransparency = 1
                        end
                    end
                end
            end

            local function getPing()
                local ping = 0
                pcall(function()
                    if LP and LP.GetNetworkPing then
                        ping = math.floor((LP:GetNetworkPing() or 0) * 1000 + 0.5)
                    end
                end)
                if ping <= 0 then
                    pcall(function()
                        local stats = game:GetService("Stats")
                        local item = stats.Network.ServerStatsItem["Data Ping"]
                        ping = math.floor((tonumber(item:GetValue()) or 0) + 0.5)
                    end)
                end
                return math.max(0, ping)
            end

            local function fmtSession(sec)
                sec = math.max(0, math.floor(sec))
                return string.format("%02d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
            end

            local function refresh()
                local fps = 0
                if accum > 0.0001 then fps = math.floor(frames / accum + 0.5) end
                frames, accum = 0, 0
                local fpsCol = healthColor(fps, 50, 30, false)
                local ping = getPing()
                local pingCol = healthColor(ping, 90, 180, true)
                pushGraph(fpsGraph, fps, fpsCol, 60)
                pushGraph(pingGraph, ping, pingCol, 100)
                local session = fmtSession(os.clock() - startedAt)
                if sessionChip then sessionChip.Text = session end
                if sessionVal then sessionVal.Text = session end
                if playersVal then playersVal.Text = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers) end
                if gameVal then gameVal.Text = shortText(infoGameName, 18) end
                if executorVal then executorVal.Text = shortText(infoExecutor, 18) end
                if gameNameLabel then gameNameLabel.Text = infoGameName end
                if gameSubLabel then
                    local countText = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers) .. " players"
                    if infoCreator ~= "" then
                        gameSubLabel.Text = "by " .. infoCreator .. "  ·  " .. countText
                    else
                        gameSubLabel.Text = countText
                    end
                end
            end

            connections[#connections + 1] = RunService.RenderStepped:Connect(function(dt)
                frames += 1
                accum += math.min(dt, 1)
                local now = os.clock()
                if now - lastTick < 1 then return end
                lastTick = now
                pcall(refresh)
            end)
        end
    end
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

    --================ Info tab (first in menu) ================
    local tabInfo = W:Tab({ Name = "Info" })
    buildInfoTab(tabInfo, Bracket)

    --================ Main categories ================
    local tabCombat = W:Tab({ Name = "Combat" })
    local tabMovement = W:Tab({ Name = "Movement" })
    local tabVisuals = W:Tab({ Name = "Visuals" })
    local tabWorld = W:Tab({ Name = "World" })
    local tabAuto = W:Tab({ Name = "Auto" })
    local tabCfg = W:Tab({ Name = "Config" })
    menuTabs = {
        info = tabInfo,
        combat = tabCombat,
        movement = tabMovement,
        visuals = tabVisuals,
        world = tabWorld,
        auto = tabAuto,
        config = tabCfg,
    }

    --================ Platform / ring / jump circle ================
    local secCircle = tabVisuals:Section({ Name = "Platform", Side = "Left" })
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

    local secShape = tabVisuals:Section({ Name = "Shape", Side = "Left" })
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

    local secSmoke = tabVisuals:Section({ Name = "Ring smoke", Side = "Right" })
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
    local secJump = tabVisuals:Section({ Name = "Jump circle", Side = "Right" })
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
    local secCircleInfo = tabVisuals:Section({ Name = "Info", Side = "Right" })
    secCircleInfo:Label({
        Text = "Ring — detailed circle + star + glyphs\nDisk — clean filled disk\nDisk + Symbols — disk + full ring",
    })

    --================ Visuals: chams ================
    local secChams = tabVisuals:Section({ Name = "My character", Side = "Left" })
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

    local secChamsPreset = tabVisuals:Section({ Name = "Preset colors", Side = "Right" })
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

    --================ Visuals: hat & aura ================
    local secHat = tabVisuals:Section({ Name = "China hat", Side = "Left" })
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

    local secAura = tabVisuals:Section({ Name = "Character particles", Side = "Right" })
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

    --================ Combat: hit sounds ================
    local secSound = tabCombat:Section({ Name = "Hit Sound", Side = "Left" })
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
    local secSoundInfo = tabCombat:Section({ Name = "Info", Side = "Right" })
    secSoundInfo:Label({
        Text = "16 presets: 10 tung + 6 short\nAll clips cut off within 0.6 s\nVolume up to 4.00 · local-only playback",
    })

    --================ Combat: bullet tracers ================
    local secTracer = tabCombat:Section({ Name = "Bullet tracers", Side = "Left" })
    local secTracerCustom = tabCombat:Section({ Name = "Custom color", Side = "Right" })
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

    --================ Visuals: player smoke ================
    local secPS = tabVisuals:Section({ Name = "Player smoke", Side = "Left" })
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

    local secPSLook = tabVisuals:Section({ Name = "Smoke look", Side = "Right" })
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

    --================ Visuals: FOV / Combat: spinbot ================
    local secFov = tabVisuals:Section({ Name = "FOV override", Side = "Left" })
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
    local secSpin = tabCombat:Section({ Name = "Spinbot", Side = "Right" })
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

    --================ Config tab ================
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

--==============================================================
-- EVADE integral (additive only: existing menu and FX untouched)
--==============================================================
local function enableEvadeIntegration()
    local E = {
        EspPlayers = false,
        EspNextbots = false,
        EspTickets = false,
        EspTracers = false,
        EspDistance = false,

        SpeedEnabled = false,
        WalkSpeed = 32,
        JumpEnabled = false,
        JumpPower = 50,
        InfiniteJump = false,
        AutoBhop = false,
        BhopMode = "Auto",
        Fly = false,
        FlySpeed = 80,
        Noclip = false,
        CFrameBoost = false,
        CFrameSpeed = 120,
        AntiNextbot = false,
        AntiDistance = 28,

        AutoSelfRevive = false,
        AutoReviveOthers = false,
        ReviveHoldTime = 4.5,
        ReviveRadius = 200,
        AutoRespawn = false,
        AutoCollect = false,
        AutoCarry = false,
        AutoWin = false,
        AutoMoneyFarm = false,
        AutoVote = false,
        VoteMap = 1,
        AntiAFK = false,

        Fullbright = false,
        NoShadows = false,
        LowGFX = false,
        HideEffects = false,
        NoCamShake = false,
        SafeMode = "Sky",
    }

    local EVADE_PLACE_ID = 9872472334
    local evLP = Players.LocalPlayer
    local evReplicatedStorage = game:GetService("ReplicatedStorage")
    local evTeleportService = game:GetService("TeleportService")
    local evVirtualUser = game:GetService("VirtualUser")
    local evStopped = false

    local function evNow()
        return os.clock()
    end

    local function evClamp(v, a, b)
        if v < a then return a end
        if v > b then return b end
        return v
    end

    local function evFmtInt(v)
        return tostring(math.floor(tonumber(v) or 0))
    end

    local function evStatus(msg)
        msg = tostring(msg)
        pcall(log, "evade: " .. msg)
        if menuBracket and type(menuBracket.Notification) == "function" then
            pcall(function()
                menuBracket:Notification({
                    Title = "Evade",
                    Description = msg,
                })
            end)
        end
    end

    local function evGetCharacter()
        return evLP and evLP.Character
    end

    local function evGetHumanoid()
        local char = evGetCharacter()
        return char and char:FindFirstChildOfClass("Humanoid") or nil, char
    end

    local function evGetRoot(character)
        if not character then return nil end
        local root = character:FindFirstChild("HumanoidRootPart")
            or character:FindFirstChild("HRP")
            or character.PrimaryPart
        if root and root:IsA("BasePart") then
            return root
        end
        return nil
    end

    local function evGetLocalRoot()
        return evGetRoot(evGetCharacter())
    end

    local function evGetGameFolder()
        return Workspace:FindFirstChild("Game")
    end

    local function evGetPlayersFolder()
        local g = evGetGameFolder()
        return g and g:FindFirstChild("Players") or nil
    end

    local function evGetEffectsFolder()
        local g = evGetGameFolder()
        return g and g:FindFirstChild("Effects") or nil
    end

    local function evGetEntityRoot(model)
        if not model then return nil end
        if model:IsA("BasePart") then
            return model
        end
        if not model:IsA("Model") then
            return nil
        end
        local names = { "HumanoidRootPart", "Hitbox", "HRP", "PrimaryPart", "UpperTorso", "Torso", "Head" }
        for _, name in ipairs(names) do
            local part = model:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                return part
            end
        end
        local part = model:FindFirstChildWhichIsA("BasePart", true)
        if part then
            return part
        end
        return nil
    end

    local function evIsNextbotModel(model)
        if not model or not model:IsA("Model") then
            return false
        end
        if evLP and model == evLP.Character then
            return false
        end
        local isPlayerModel = false
        pcall(function()
            isPlayerModel = Players:FindFirstChild(model.Name) ~= nil
        end)
        if isPlayerModel then
            return false
        end
        local okTeam, team = pcall(function()
            return model:GetAttribute("Team")
        end)
        if okTeam then
            if team == "PlayerTeam" then
                return false
            end
            if team == "Nextbot" or team == "Monster" or team == "Bot" or team == "Hostile" then
                return true
            end
        end
        local okAI, ai = pcall(function()
            return model:GetAttribute("AI")
        end)
        if okAI and ai ~= nil and ai ~= false then
            return true
        end
        local folder = evGetPlayersFolder()
        local parent = model.Parent
        if folder and parent == folder then
            return model:FindFirstChildOfClass("Humanoid") ~= nil or evGetEntityRoot(model) ~= nil
        end
        if parent then
            local pp = parent.Parent
            local topLevel = pp == Workspace or pp == evGetGameFolder()
            if topLevel then
                local pname = string.lower(parent.Name)
                if pname == "rigs" or pname == "nextbots" or pname == "monsters" or pname == "npcs"
                    or pname == "bots" or pname == "enemies"
                    or string.find(pname, "nextbot", 1, true)
                    or string.find(pname, "monster", 1, true)
                    or string.find(pname, "npc", 1, true)
                    or string.find(pname, "bot", 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local evMonsterScanCache = {}
    local evLastMonsterScan = 0

    local function evRefreshMonsterScan()
        local now = evNow()
        if now - evLastMonsterScan < 2 then
            return
        end
        evLastMonsterScan = now
        local list = {}
        pcall(function()
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if obj:IsA("Model") and evIsNextbotModel(obj) then
                    list[#list + 1] = obj
                    if #list >= 120 then
                        break
                    end
                end
            end
        end)
        evMonsterScanCache = list
    end

    local function evGetNextbotModels()
        local result = {}
        local seen = {}

        local function addModel(obj)
            if obj and obj:IsA("Model") and not seen[obj] and evIsNextbotModel(obj) then
                if evGetEntityRoot(obj) then
                    seen[obj] = true
                    result[#result + 1] = obj
                end
            end
        end

        local function addContainer(container)
            if not container then return end
            for _, obj in ipairs(container:GetChildren()) do
                if obj:IsA("Model") then
                    addModel(obj)
                end
            end
        end

        local g = evGetGameFolder()
        addContainer(evGetPlayersFolder())
        if g then
            addContainer(g:FindFirstChild("Rigs"))
            addContainer(g:FindFirstChild("Nextbots"))
            addContainer(g:FindFirstChild("Monsters"))
            addContainer(g:FindFirstChild("NPCs"))
            addContainer(g:FindFirstChild("Bots"))
            addContainer(g:FindFirstChild("Enemies"))
            for _, child in ipairs(g:GetChildren()) do
                if child:IsA("Folder") then
                    local lower = string.lower(child.Name)
                    if string.find(lower, "nextbot", 1, true)
                        or string.find(lower, "monster", 1, true)
                        or string.find(lower, "npc", 1, true)
                        or string.find(lower, "bot", 1, true) then
                        addContainer(child)
                    end
                elseif child:IsA("Model") then
                    addModel(child)
                end
            end
        end
        addContainer(Workspace:FindFirstChild("Players"))
        addContainer(Workspace:FindFirstChild("Rigs"))
        addContainer(Workspace:FindFirstChild("Nextbots"))
        addContainer(Workspace:FindFirstChild("Monsters"))
        addContainer(Workspace:FindFirstChild("NPCs"))

        evRefreshMonsterScan()
        for _, obj in ipairs(evMonsterScanCache) do
            addModel(obj)
        end

        return result
    end

    local function evGetPlayerTargets()
        local result = {}
        local folder = evGetPlayersFolder()
        local foundGameModels = false

        if folder then
            for _, obj in ipairs(folder:GetChildren()) do
                if obj:IsA("Model") and not evIsNextbotModel(obj) then
                    local root = evGetEntityRoot(obj)
                    if root then
                        foundGameModels = true
                        local plr = Players:FindFirstChild(obj.Name)
                        result[#result + 1] = {
                            model = obj,
                            part = root,
                            name = plr and plr.Name or obj.Name,
                            display = plr and plr.DisplayName or obj.Name,
                            arg = obj,
                        }
                    end
                end
            end
        end

        if not foundGameModels then
            for _, plr in ipairs(Players:GetPlayers()) do
                local char = plr.Character
                if char and not evIsNextbotModel(char) then
                    local root = evGetRoot(char)
                    if root then
                        result[#result + 1] = {
                            model = char,
                            part = root,
                            name = plr.Name,
                            display = plr.DisplayName or plr.Name,
                            arg = plr.Name,
                        }
                    end
                end
            end
        end

        return result
    end

    local function evIsDownedChar(char)
        if not char then return false end
        if char:GetAttribute("Downed") == true then
            return true
        end
        if char:FindFirstChild("Downed") then
            return true
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        return hum ~= nil and hum.Health <= 0
    end

    local function evIsLocalDowned()
        if evIsDownedChar(evGetCharacter()) then
            return true
        end
        if not evLP then return false end
        local folder = evGetPlayersFolder()
        local localModel = folder and folder:FindFirstChild(evLP.Name)
        return evIsDownedChar(localModel)
    end

    local function evGetCollectibles()
        local result = {}
        local fx = evGetEffectsFolder()
        local tickets = fx and fx:FindFirstChild("Tickets")
        if not tickets then
            return result
        end
        for _, obj in ipairs(tickets:GetChildren()) do
            local part = nil
            if obj:IsA("BasePart") then
                part = obj
            else
                part = obj:FindFirstChild("HumanoidRootPart")
                    or obj:FindFirstChild("Hitbox")
                    or evGetEntityRoot(obj)
            end
            if part and part:IsA("BasePart") then
                result[#result + 1] = { obj = obj, part = part, label = "TICKET" }
            end
        end
        return result
    end

    local function evFireEvent(path, ...)
        local args = table.pack(...)
        local node = evReplicatedStorage
        for i = 1, #path do
            node = node:FindFirstChild(path[i])
            if not node then
                return false
            end
        end
        if node:IsA("RemoteEvent") then
            return pcall(function()
                node:FireServer(table.unpack(args, 1, args.n))
            end)
        end
        return false
    end

    --================ Evade ESP ================
    local EVADE_KIND_COLORS = {
        nextbot = { fill = Color3.fromRGB(255, 55, 55), outline = Color3.fromRGB(255, 120, 120), text = Color3.fromRGB(255, 140, 140) },
        player = { fill = Color3.fromRGB(50, 220, 120), outline = Color3.fromRGB(120, 255, 180), text = Color3.fromRGB(150, 255, 190) },
        downed = { fill = Color3.fromRGB(255, 150, 40), outline = Color3.fromRGB(255, 200, 100), text = Color3.fromRGB(255, 220, 150) },
        ticket = { fill = Color3.fromRGB(255, 220, 60), outline = Color3.fromRGB(255, 240, 140), text = Color3.fromRGB(255, 245, 150) },
    }

    local EVADE_BOUND_IGNORE = {
        hitbox = true, hitboxpart = true, toucher = true, collision = true,
        trigger = true, region = true, zone = true, invis = true,
        invisible = true, glow = true, nametag = true, trail = true,
    }

    local evEspEntries = {}
    local evEspOverlay = nil
    local evLastESPDraw = 0

    local function evDestroyESPEntry(target)
        local entry = evEspEntries[target]
        if not entry then return end
        evEspEntries[target] = nil
        for _, key in ipairs({ "top", "bottom", "left", "right", "label", "hpBg", "hpFill", "tracer" }) do
            local obj = entry[key]
            if obj then
                pcall(function() obj:Destroy() end)
            end
        end
        if entry.highlight then
            pcall(function() entry.highlight:Destroy() end)
        end
    end

    local function evClearAllESP()
        for target in pairs(evEspEntries) do
            evDestroyESPEntry(target)
        end
        if evEspOverlay then
            pcall(function() evEspOverlay:Destroy() end)
            evEspOverlay = nil
        end
    end

    local function evEnsureOverlay()
        if evEspOverlay and not evEspOverlay.Parent then
            for target in pairs(evEspEntries) do
                evDestroyESPEntry(target)
            end
            evEspOverlay = nil
        end
        if evEspOverlay then
            return evEspOverlay
        end
        local gui = newScreenGui(2147482500)
        if not gui then return nil end
        gui.Name = "Evade_ESP_Overlay"
        evEspOverlay = gui
        return gui
    end

    local function evCreateESPEntry(target, anchor, kind, name)
        local gui = evEnsureOverlay()
        if not gui then return nil end
        local palette = EVADE_KIND_COLORS[kind] or EVADE_KIND_COLORS.player

        local function makeBoxFrame(frameName, color, zindex)
            local f = Instance.new("Frame")
            f.Name = frameName
            f.AnchorPoint = Vector2.new(0, 0)
            f.BorderSizePixel = 0
            f.BackgroundColor3 = color
            f.BackgroundTransparency = 0
            f.Visible = false
            f.ZIndex = zindex or 5
            f.Parent = gui
            return f
        end

        local top = makeBoxFrame("BoxTop", palette.outline, 5)
        local bottom = makeBoxFrame("BoxBottom", palette.outline, 5)
        local left = makeBoxFrame("BoxLeft", palette.outline, 5)
        local right = makeBoxFrame("BoxRight", palette.outline, 5)
        local hpBg = makeBoxFrame("HpBg", Color3.fromRGB(20, 20, 20), 5)
        hpBg.AnchorPoint = Vector2.new(1, 1)
        hpBg.BackgroundTransparency = 0.25
        local hpFill = makeBoxFrame("HpFill", Color3.fromRGB(80, 255, 100), 6)
        hpFill.AnchorPoint = Vector2.new(1, 1)

        local tracer = makeBoxFrame("Tracer", palette.fill, 2)
        tracer.AnchorPoint = Vector2.new(0.5, 0.5)
        tracer.BackgroundTransparency = 0.15

        local label = Instance.new("TextLabel")
        label.Name = "Label"
        label.AnchorPoint = Vector2.new(0.5, 1)
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromOffset(320, 20)
        label.Font = Enum.Font.GothamBold
        label.TextSize = 13
        label.TextColor3 = palette.text
        label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
        label.TextStrokeTransparency = 0.25
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.TextYAlignment = Enum.TextYAlignment.Bottom
        label.Text = name
        label.Visible = false
        label.ZIndex = 7
        label.Parent = gui

        local highlight = nil
        pcall(function()
            local h = Instance.new("Highlight")
            h.Name = "Evade_ESP_Highlight"
            h.Adornee = target
            h.FillColor = palette.fill
            h.OutlineColor = palette.outline
            h.FillTransparency = 0.72
            h.OutlineTransparency = 0
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.Parent = target
            highlight = h
        end)

        evEspEntries[target] = {
            target = target,
            anchor = anchor,
            kind = kind,
            name = name,
            top = top,
            bottom = bottom,
            left = left,
            right = right,
            label = label,
            hpBg = hpBg,
            hpFill = hpFill,
            tracer = tracer,
            highlight = highlight,
            parts = nil,
            partsAt = 0,
        }
        return evEspEntries[target]
    end

    local function evUpdateESPEntryAppearance(entry, kind, name)
        local palette = EVADE_KIND_COLORS[kind] or EVADE_KIND_COLORS.player
        entry.kind = kind
        entry.name = name
        for _, key in ipairs({ "top", "bottom", "left", "right" }) do
            local f = entry[key]
            if f then
                f.BackgroundColor3 = palette.outline
            end
        end
        if entry.tracer then
            entry.tracer.BackgroundColor3 = palette.fill
        end
        if entry.label then
            entry.label.TextColor3 = palette.text
            entry.label.Text = name
        end
        if entry.highlight then
            pcall(function()
                entry.highlight.FillColor = palette.fill
                entry.highlight.OutlineColor = palette.outline
            end)
        end
    end

    local function evUsableBoundPart(part)
        if not part or not part:IsA("BasePart") then
            return false
        end
        if part.Transparency >= 0.95 then
            return false
        end
        local size = part.Size
        if math.max(size.X, size.Y, size.Z) > 80 then
            return false
        end
        local lower = string.lower(part.Name)
        if EVADE_BOUND_IGNORE[lower] then
            return false
        end
        return true
    end

    local function evGetEntryParts(entry)
        local model = entry.target
        local now = evNow()
        if entry.parts ~= nil and now - (entry.partsAt or 0) < 0.5 then
            return entry.parts
        end
        local parts = {}
        if model and model:IsA("Model") then
            local ok, descendants = pcall(function()
                return model:GetDescendants()
            end)
            if ok and type(descendants) == "table" then
                for _, part in ipairs(descendants) do
                    if evUsableBoundPart(part) then
                        parts[#parts + 1] = part
                    end
                end
            end
        elseif model and model:IsA("BasePart") then
            parts[1] = model
        end
        if #parts == 0 then
            local root = entry.anchor or evGetEntityRoot(model)
            if root and root:IsA("BasePart") then
                parts[1] = root
            end
        end
        entry.parts = parts
        entry.partsAt = now
        return parts
    end

    local function evHideEntryVisuals(entry)
        for _, key in ipairs({ "top", "bottom", "left", "right", "label", "hpBg", "hpFill", "tracer" }) do
            local obj = entry[key]
            if obj and obj.Visible then
                obj.Visible = false
            end
        end
    end

    local function evSyncESP()
        if stopped or evStopped then return end
        local gui = evEnsureOverlay()
        if not gui then return end

        local active = {}
        local function add(target, anchor, kind, name)
            if target and anchor and target.Parent and anchor.Parent and not active[target] then
                active[target] = { anchor = anchor, kind = kind, name = name }
            end
        end

        if E.EspPlayers then
            for _, info in ipairs(evGetPlayerTargets()) do
                if not evLP or info.name ~= evLP.Name then
                    if evIsDownedChar(info.model) then
                        add(info.model, info.part, "downed", "DOWNED  " .. info.display)
                    else
                        add(info.model, info.part, "player", info.display)
                    end
                end
            end
        end

        if E.EspNextbots then
            for _, model in ipairs(evGetNextbotModels()) do
                local root = evGetEntityRoot(model)
                if root then
                    local displayName = model.Name
                    pcall(function()
                        local ai = model:GetAttribute("AI")
                        if type(ai) == "string" and ai ~= "" then
                            displayName = ai
                        end
                    end)
                    add(model, root, "nextbot", displayName)
                end
            end
        end

        if E.EspTickets then
            for _, item in ipairs(evGetCollectibles()) do
                add(item.obj, item.part, "ticket", item.label)
            end
        end

        for target in pairs(evEspEntries) do
            if not active[target] then
                evDestroyESPEntry(target)
            end
        end

        for target, info in pairs(active) do
            local entry = evEspEntries[target]
            if entry then
                entry.anchor = info.anchor
                if entry.kind ~= info.kind or entry.name ~= info.name then
                    evUpdateESPEntryAppearance(entry, info.kind, info.name)
                end
            else
                if target.Parent and info.anchor.Parent then
                    pcall(evCreateESPEntry, target, info.anchor, info.kind, info.name)
                end
            end
        end
    end

    local function evRenderESP()
        local now = evNow()
        if now - evLastESPDraw < 0.033 then
            return
        end
        evLastESPDraw = now

        local gui = evEspOverlay
        if not gui or not gui.Parent then
            return
        end
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local viewport = camera.ViewportSize
        local vpX, vpY = viewport.X, viewport.Y
        local originX, originY = vpX * 0.5, vpY
        local localRoot = evGetLocalRoot()
        local localPos = localRoot and localRoot.Position or Vector3.new(0, 0, 0)
        local showDistance = E.EspDistance == true
        local showTracers = E.EspTracers == true

        for target, entry in pairs(evEspEntries) do
            local anchor = entry.anchor
            local model = target
            if not anchor or not anchor.Parent or not model or not model.Parent then
                evHideEntryVisuals(entry)
            else
                local parts = evGetEntryParts(entry)
                local minX, maxX = math.huge, -math.huge
                local minY, maxY = math.huge, -math.huge
                local any = false
                local wxMin, wyMin, wzMin = math.huge, math.huge, math.huge
                local wxMax, wyMax, wzMax = -math.huge, -math.huge, -math.huge

                for _, part in ipairs(parts) do
                    if part and part.Parent then
                        local cf = part.CFrame
                        local half = part.Size * 0.5
                        for sx = -1, 1, 2 do
                            for sy = -1, 1, 2 do
                                for sz = -1, 1, 2 do
                                    local wp = cf * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
                                    if wp.X < wxMin then wxMin = wp.X end
                                    if wp.X > wxMax then wxMax = wp.X end
                                    if wp.Y < wyMin then wyMin = wp.Y end
                                    if wp.Y > wyMax then wyMax = wp.Y end
                                    if wp.Z < wzMin then wzMin = wp.Z end
                                    if wp.Z > wzMax then wzMax = wp.Z end
                                end
                            end
                        end
                    end
                end

                if wxMax >= wxMin then
                    for sx = 1, 2 do
                        local px = sx == 1 and wxMin or wxMax
                        for sy = 1, 2 do
                            local py = sy == 1 and wyMin or wyMax
                            for sz = 1, 2 do
                                local pz = sz == 1 and wzMin or wzMax
                                local sp = camera:WorldToViewportPoint(Vector3.new(px, py, pz))
                                if sp.Z > 0 then
                                    any = true
                                    local sx2 = sp.X
                                    local sy2 = sp.Y
                                    if sx2 < 0 then sx2 = 0 elseif sx2 > vpX then sx2 = vpX end
                                    if sy2 < 0 then sy2 = 0 elseif sy2 > vpY then sy2 = vpY end
                                    if sx2 < minX then minX = sx2 end
                                    if sx2 > maxX then maxX = sx2 end
                                    if sy2 < minY then minY = sy2 end
                                    if sy2 > maxY then maxY = sy2 end
                                end
                            end
                        end
                    end
                end

                if not any then
                    evHideEntryVisuals(entry)
                else
                    local boxW = maxX - minX
                    local boxH = maxY - minY
                    if boxW < 2 or boxH < 2 then
                        evHideEntryVisuals(entry)
                    else
                        local palette = EVADE_KIND_COLORS[entry.kind] or EVADE_KIND_COLORS.player
                        local thickness = 2
                        local top, bottom, left, right = entry.top, entry.bottom, entry.left, entry.right

                        top.Position = UDim2.fromOffset(minX, minY)
                        top.Size = UDim2.fromOffset(boxW, thickness)
                        top.Visible = true
                        bottom.Position = UDim2.fromOffset(minX, maxY - thickness)
                        bottom.Size = UDim2.fromOffset(boxW, thickness)
                        bottom.Visible = true
                        left.Position = UDim2.fromOffset(minX, minY)
                        left.Size = UDim2.fromOffset(thickness, boxH)
                        left.Visible = true
                        right.Position = UDim2.fromOffset(maxX - thickness, minY)
                        right.Size = UDim2.fromOffset(thickness, boxH)
                        right.Visible = true

                        local dist = (anchor.Position - localPos).Magnitude
                        local labelText = entry.name
                        if showDistance then
                            labelText = labelText .. "  [" .. evFmtInt(dist + 0.5) .. "m]"
                        end
                        local label = entry.label
                        label.Text = labelText
                        label.Position = UDim2.fromOffset((minX + maxX) * 0.5, math.max(minY - 4, 18))
                        label.TextColor3 = palette.text
                        label.Visible = true

                        local hum = nil
                        if model:IsA("Model") then
                            hum = model:FindFirstChildOfClass("Humanoid")
                        end
                        local hpBg, hpFill = entry.hpBg, entry.hpFill
                        if hum and hum.MaxHealth > 0 and boxH >= 8 then
                            local ratio = hum.Health / hum.MaxHealth
                            if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
                            local barH = boxH * ratio
                            hpBg.Position = UDim2.fromOffset(minX - 4, maxY)
                            hpBg.Size = UDim2.fromOffset(3, boxH)
                            hpBg.Visible = true
                            if ratio > 0 then
                                hpFill.Position = UDim2.fromOffset(minX - 4, maxY)
                                hpFill.Size = UDim2.fromOffset(3, math.max(barH, 1))
                                hpFill.BackgroundColor3 = Color3.fromRGB(
                                    math.floor(255 * (1 - ratio)),
                                    math.floor(255 * ratio),
                                    70
                                )
                                hpFill.Visible = true
                            else
                                hpFill.Visible = false
                            end
                        else
                            hpBg.Visible = false
                            hpFill.Visible = false
                        end

                        local tracer = entry.tracer
                        if showTracers then
                            local sp = camera:WorldToViewportPoint(anchor.Position + Vector3.new(0, 1.5, 0))
                            if sp and sp.Z > 0 and sp.X >= 0 and sp.X <= vpX and sp.Y >= 0 and sp.Y <= vpY then
                                local dx = sp.X - originX
                                local dy = sp.Y - originY
                                local length = math.sqrt(dx * dx + dy * dy)
                                if length > 4 then
                                    tracer.BackgroundColor3 = palette.fill
                                    tracer.Position = UDim2.fromOffset((originX + sp.X) * 0.5, (originY + sp.Y) * 0.5)
                                    tracer.Size = UDim2.fromOffset(length, 2)
                                    tracer.Rotation = math.deg(math.atan2(dy, dx))
                                    tracer.Visible = true
                                else
                                    tracer.Visible = false
                                end
                            else
                                tracer.Visible = false
                            end
                        else
                            tracer.Visible = false
                        end
                    end
                end
            end
        end
    end

    local function evUpdateTracers()
        if stopped or evStopped then return end
        pcall(evRenderESP)
    end

    --================ Evade world ================
    local evLightSaved = nil

    local function evApplyLighting()
        if not Lighting then return end
        local wantBright = E.Fullbright == true
        local wantShadows = E.NoShadows == true

        if not wantBright and not wantShadows then
            if evLightSaved then
                local saved = evLightSaved
                evLightSaved = nil
                pcall(function()
                    Lighting.Brightness = saved.Brightness
                    Lighting.Ambient = saved.Ambient
                    Lighting.OutdoorAmbient = saved.OutdoorAmbient
                    Lighting.GlobalShadows = saved.GlobalShadows
                    Lighting.FogStart = saved.FogStart
                    Lighting.FogEnd = saved.FogEnd
                    Lighting.ClockTime = saved.ClockTime
                end)
            end
            return
        end

        if not evLightSaved then
            local ok, saved = pcall(function()
                return {
                    Brightness = Lighting.Brightness,
                    Ambient = Lighting.Ambient,
                    OutdoorAmbient = Lighting.OutdoorAmbient,
                    GlobalShadows = Lighting.GlobalShadows,
                    FogStart = Lighting.FogStart,
                    FogEnd = Lighting.FogEnd,
                    ClockTime = Lighting.ClockTime,
                }
            end)
            if not ok or type(saved) ~= "table" then return end
            evLightSaved = saved
        end

        local saved = evLightSaved
        pcall(function()
            if wantBright then
                Lighting.Brightness = 2
                Lighting.Ambient = Color3.fromRGB(255, 255, 255)
                Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
                Lighting.ClockTime = 14
                Lighting.FogStart = 0
                Lighting.FogEnd = 1000000
            else
                Lighting.Brightness = saved.Brightness
                Lighting.Ambient = saved.Ambient
                Lighting.OutdoorAmbient = saved.OutdoorAmbient
                Lighting.ClockTime = saved.ClockTime
                Lighting.FogStart = saved.FogStart
                Lighting.FogEnd = saved.FogEnd
            end
            if wantBright or wantShadows then
                Lighting.GlobalShadows = false
            else
                Lighting.GlobalShadows = saved.GlobalShadows
            end
        end)
    end

    local evSavedQuality = nil

    local function evApplyLowGFX()
        if E.LowGFX then
            if evSavedQuality == nil then
                pcall(function()
                    evSavedQuality = settings().Rendering.QualityLevel
                end)
            end
            pcall(function()
                settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
            end)
        elseif evSavedQuality ~= nil then
            local old = evSavedQuality
            evSavedQuality = nil
            pcall(function()
                settings().Rendering.QualityLevel = old
            end)
        end
    end

    local EVADE_FX_CLASSES = {
        ParticleEmitter = true,
        Trail = true,
        Beam = true,
        Fire = true,
        Smoke = true,
        Sparkles = true,
    }

    local evHiddenEffects = {}
    local evEffectsConnection = nil

    local function evIsEffectInstance(obj)
        local ok, class = pcall(function()
            return obj.ClassName
        end)
        return ok and EVADE_FX_CLASSES[class] == true
    end

    local function evHideOneEffect(obj)
        if not evIsEffectInstance(obj) or evHiddenEffects[obj] ~= nil then
            return
        end
        pcall(function()
            evHiddenEffects[obj] = obj.Enabled
            obj.Enabled = false
        end)
    end

    local function evApplyHideEffects(state)
        if state then
            for _, obj in ipairs(Workspace:GetDescendants()) do
                evHideOneEffect(obj)
            end
            if not evEffectsConnection then
                evEffectsConnection = Workspace.DescendantAdded:Connect(function(obj)
                    if E.HideEffects and not stopped and not evStopped then
                        evHideOneEffect(obj)
                    end
                end)
            end
        else
            if evEffectsConnection then
                pcall(function() evEffectsConnection:Disconnect() end)
                evEffectsConnection = nil
            end
            for obj, wasEnabled in pairs(evHiddenEffects) do
                if obj and obj.Parent then
                    pcall(function() obj.Enabled = wasEnabled end)
                end
            end
            table.clear(evHiddenEffects)
        end
    end

    local evSafePlatform = nil

    local function evDestroySafePlatform()
        if evSafePlatform then
            pcall(function() evSafePlatform:Destroy() end)
            evSafePlatform = nil
        end
    end

    local function evCreateSafePlatform(mode)
        evDestroySafePlatform()
        local root = evGetLocalRoot()
        if not root then return false end
        local y = 350
        if mode == "Under" then y = -120 end
        local ok, part = pcall(function()
            local p = Instance.new("Part")
            p.Name = "Evade_SafePlatform"
            p.Size = Vector3.new(32, 1, 32)
            p.Anchored = true
            p.CanCollide = true
            p.CanQuery = false
            p.CanTouch = false
            p.Transparency = 0.3
            p.Material = Enum.Material.Neon
            p.Color = mode == "Under" and Color3.fromRGB(90, 60, 180) or Color3.fromRGB(70, 130, 255)
            p.CFrame = CFrame.new(root.Position.X, y, root.Position.Z)
            p.Parent = Workspace
            return p
        end)
        if not ok or not part then return false end
        evSafePlatform = part
        root.CFrame = part.CFrame + Vector3.new(0, 3.5, 0)
        return true
    end

    local function evReturnToSafePlatform()
        local root = evGetLocalRoot()
        if root and evSafePlatform and evSafePlatform.Parent then
            root.CFrame = evSafePlatform.CFrame + Vector3.new(0, 3.5, 0)
            return true
        end
        return false
    end

    local evTempPlatform = nil

    local function evDestroyTempPlatform()
        if evTempPlatform then
            pcall(function() evTempPlatform:Destroy() end)
            evTempPlatform = nil
        end
    end

    local function evCreateTempPlatform(y)
        evDestroyTempPlatform()
        local ok, part = pcall(function()
            local p = Instance.new("Part")
            p.Name = "Evade_TempPlatform"
            p.Size = Vector3.new(10, 1, 10)
            p.CFrame = CFrame.new(0, y or 500, 0)
            p.Anchored = true
            p.CanCollide = true
            p.Transparency = 1
            p.Parent = Workspace
            return p
        end)
        if ok and part then
            evTempPlatform = part
            return part
        end
        return nil
    end

    --================ Evade movement ================
    local evNoClipSaved = {}
    local evLastBhop = 0
    local evLastInfJump = 0
    local evLastAnti = 0
    local evLastSelfRevive = 0
    local evLastRespawn = 0
    local evLastCarry = 0
    local evFlyVelocity, evFlyGyro = nil, nil

    local evSpeedState = {
        mover = nil,
        moverRoot = nil,
        moveStatsObj = nil,
        appliedMult = nil,
        characterService = nil,
        lastCsTry = 0,
        lastStatsCheck = 0,
    }
    local EV_SPEED_KEY = "BysterSpeed"

    local function evDestroySpeedMover()
        local mover = evSpeedState.mover
        if mover then
            pcall(function() mover:Destroy() end)
        end
        evSpeedState.mover = nil
        evSpeedState.moverRoot = nil
    end

    local function evEnsureSpeedMover(root)
        local mover = evSpeedState.mover
        if mover and evSpeedState.moverRoot == root and mover.Parent == root then
            return mover
        end
        evDestroySpeedMover()
        local ok, bv = pcall(function()
            local v = Instance.new("BodyVelocity")
            v.Name = "Evade_SpeedBypass"
            v.MaxForce = Vector3.new(1e6, 0, 1e6)
            v.P = 1250
            v.Velocity = Vector3.zero
            v.Parent = root
            return v
        end)
        if ok and bv then
            evSpeedState.mover = bv
            evSpeedState.moverRoot = root
            return bv
        end
        return nil
    end

    local function evFindCharacterService()
        if evSpeedState.characterService then
            return evSpeedState.characterService
        end
        local now = evNow()
        if now - evSpeedState.lastCsTry < 5 then
            return nil
        end
        evSpeedState.lastCsTry = now
        local ok, cs = pcall(function()
            local rs = game:GetService("ReplicatedStorage")
            local services = rs:FindFirstChild("Services")
            local asset = services and services:FindFirstChild("Asset")
            local module = asset and asset:FindFirstChild("CharacterService")
            if not module then return nil end
            return require(module)
        end)
        if ok and cs then
            evSpeedState.characterService = cs
            return cs
        end
        return nil
    end

    local function evGetMoveStatsObject()
        local cs = evFindCharacterService()
        if not cs then return nil end
        local ok, obj = pcall(function()
            local charObj = cs:GetLocalCharacter()
            local movement = charObj and charObj.Movement
            return movement and movement.MoveStats
        end)
        if ok and obj then
            local okFn, fn = pcall(function()
                return type(obj.SpeedChange) == "function"
            end)
            if okFn and fn then
                return obj
            end
        end
        return nil
    end

    local function evApplyMoveStatsSpeed(speed)
        local obj = evGetMoveStatsObject()
        if not obj then return end
        local mult = nil
        if speed and speed > 33.3 then
            mult = speed / 33.3
        end
        if evSpeedState.moveStatsObj == obj and evSpeedState.appliedMult == mult then
            return
        end
        local ok = pcall(function()
            if mult then
                obj:SpeedChange(EV_SPEED_KEY, mult)
            else
                obj:SpeedChange(EV_SPEED_KEY, nil)
            end
        end)
        if ok then
            evSpeedState.moveStatsObj = obj
            evSpeedState.appliedMult = mult
        end
    end

    local function evSetSpeedEnabled(state)
        E.SpeedEnabled = state
        local hum = evGetHumanoid()
        if state then
            if hum then
                pcall(function()
                    hum:SetAttribute("RealSpeed", E.WalkSpeed)
                    hum.WalkSpeed = E.WalkSpeed
                end)
            end
            pcall(evApplyMoveStatsSpeed, tonumber(E.WalkSpeed) or 32)
        else
            evDestroySpeedMover()
            pcall(evApplyMoveStatsSpeed, nil)
            if hum then
                pcall(function()
                    hum:SetAttribute("RealSpeed", nil)
                    hum.WalkSpeed = 16
                end)
            end
        end
    end

    local function evSetJumpEnabled(state)
        E.JumpEnabled = state
        local hum = evGetHumanoid()
        if hum then
            pcall(function()
                if state then
                    hum:SetAttribute("RealJumpHeight", E.JumpPower)
                    if hum.UseJumpPower then
                        hum.UseJumpPower = false
                    end
                    hum.JumpHeight = E.JumpPower
                else
                    hum:SetAttribute("RealJumpHeight", nil)
                    if hum.UseJumpPower then
                        hum.UseJumpPower = false
                    end
                    hum.JumpHeight = 7.2
                end
            end)
        end
    end

    local function evApplyMovementStats()
        local hum = evGetHumanoid()
        if not hum then
            evDestroySpeedMover()
            return
        end
        if E.SpeedEnabled then
            local speed = tonumber(E.WalkSpeed) or 32
            pcall(function()
                hum:SetAttribute("RealSpeed", speed)
                if hum.WalkSpeed ~= speed then
                    hum.WalkSpeed = speed
                end
            end)
            local now = evNow()
            if now - evSpeedState.lastStatsCheck >= 0.25 then
                evSpeedState.lastStatsCheck = now
                pcall(evApplyMoveStatsSpeed, speed)
            end
        else
            if evSpeedState.appliedMult ~= nil then
                pcall(evApplyMoveStatsSpeed, nil)
            end
            if evSpeedState.mover then
                evDestroySpeedMover()
            end
        end
        if E.JumpEnabled then
            local jump = tonumber(E.JumpPower) or 50
            pcall(function()
                hum:SetAttribute("RealJumpHeight", jump)
                if hum.UseJumpPower then
                    hum.UseJumpPower = false
                end
                if hum.JumpHeight ~= jump then
                    hum.JumpHeight = jump
                end
            end)
        end
    end

    local function evUpdateSpeedBypass()
        if not E.SpeedEnabled then
            if evSpeedState.mover then
                evDestroySpeedMover()
            end
            return
        end
        local char = evGetCharacter()
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = evGetRoot(char)
        if not hum or not root or hum.Health <= 0 or hum.Sit or evIsDownedChar(char) or E.Fly or hum.PlatformStand then
            if evSpeedState.mover then
                evDestroySpeedMover()
            end
            return
        end
        local bv = evEnsureSpeedMover(root)
        if not bv then return end
        local speed = tonumber(E.WalkSpeed) or 32
        local move = hum.MoveDirection
        local mx, mz = move.X, move.Z
        local mag = math.sqrt(mx * mx + mz * mz)
        if mag > 0.05 then
            bv.Velocity = Vector3.new((mx / mag) * speed, 0, (mz / mag) * speed)
        else
            bv.Velocity = Vector3.zero
        end
    end

    local function evRestoreNoClip()
        for part, old in pairs(evNoClipSaved) do
            if part and part.Parent then
                pcall(function() part.CanCollide = old end)
            end
        end
        table.clear(evNoClipSaved)
    end

    local function evUpdateNoClip()
        if not E.Noclip then return end
        local char = evGetCharacter()
        if not char then return end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                if evNoClipSaved[part] == nil then
                    evNoClipSaved[part] = part.CanCollide
                end
                if part.CanCollide then
                    part.CanCollide = false
                end
            end
        end
    end

    local function evDoInfiniteJump()
        if not E.InfiniteJump or E.Fly then return end
        local hum, char = evGetHumanoid()
        local root = evGetRoot(char)
        if not hum or hum.Health <= 0 then return end
        local t = evNow()
        if t - evLastInfJump < 0.05 then return end
        evLastInfJump = t
        pcall(function()
            hum.Jump = true
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
        if root then
            pcall(function()
                local jh = tonumber(hum.JumpHeight) or 7.2
                local up = math.sqrt(1.5 * jh * Workspace.Gravity) * 1.15
                local v = root.AssemblyLinearVelocity
                if v.Y < up then
                    root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
                end
            end)
        end
    end

    local function evUpdateBhop()
        if not E.AutoBhop or E.Fly then return end
        local t = evNow()
        if t - evLastBhop < 0.06 then return end
        local hum = evGetHumanoid()
        if not hum or hum.Health <= 0 then return end
        if hum.FloorMaterial == Enum.Material.Air then return end

        local shouldJump = false
        if E.BhopMode == "Hold Space" then
            shouldJump = UserInputService:IsKeyDown(Enum.KeyCode.Space)
        else
            shouldJump = hum.MoveDirection.Magnitude > 0.05
        end
        if shouldJump then
            pcall(function()
                hum.Jump = true
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end)
            evLastBhop = t
        end
    end

    local function evDestroyFlyMovers()
        if evFlyVelocity then
            pcall(function() evFlyVelocity:Destroy() end)
            evFlyVelocity = nil
        end
        if evFlyGyro then
            pcall(function() evFlyGyro:Destroy() end)
            evFlyGyro = nil
        end
    end

    local function evEnsureFlyMovers(root)
        if evFlyVelocity and evFlyVelocity.Parent == root and evFlyGyro and evFlyGyro.Parent == root then
            return true
        end
        evDestroyFlyMovers()
        local ok, bv, bg = pcall(function()
            local v = Instance.new("BodyVelocity")
            v.Name = "Evade_FlyVelocity"
            v.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
            v.Velocity = Vector3.zero
            v.Parent = root
            local g = Instance.new("BodyGyro")
            g.Name = "Evade_FlyGyro"
            g.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
            g.CFrame = root.CFrame
            g.Parent = root
            return v, g
        end)
        if ok and bv and bg then
            evFlyVelocity = bv
            evFlyGyro = bg
            return true
        end
        pcall(function()
            if bv then bv:Destroy() end
            if bg then bg:Destroy() end
        end)
        return false
    end

    local function evSetFlyState(state)
        E.Fly = state
        if state then
            local hum = evGetHumanoid()
            if hum then
                pcall(function() hum.PlatformStand = true end)
            end
            local root = evGetLocalRoot()
            if root then
                evEnsureFlyMovers(root)
            end
        else
            evDestroyFlyMovers()
            local hum = evGetHumanoid()
            if hum then
                pcall(function() hum.PlatformStand = false end)
            end
        end
    end

    local function evUpdateFly()
        if not E.Fly then return end
        local char = evGetCharacter()
        local root = evGetRoot(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not root or not hum then return end
        if not evEnsureFlyMovers(root) then return end
        pcall(function()
            if not hum.PlatformStand then
                hum.PlatformStand = true
            end
        end)

        local camera = Workspace.CurrentCamera
        if not camera then return end
        local direction = Vector3.zero
        local move = hum.MoveDirection
        if move.Magnitude > 0.01 then
            local look = camera.CFrame.LookVector
            local right = camera.CFrame.RightVector
            local forwardComponent = move:Dot(look) * look
            local rightComponent = move:Dot(right) * right
            local combined = forwardComponent + rightComponent
            if combined.Magnitude > 0.001 then
                direction = combined.Unit * move.Magnitude
            end
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
            direction = direction + Vector3.new(0, 1, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
            direction = direction - Vector3.new(0, 1, 0)
        end

        evFlyVelocity.Velocity = direction.Magnitude > 0 and direction.Unit * E.FlySpeed or Vector3.zero
        evFlyGyro.CFrame = camera.CFrame
    end

    local function evUpdateTpWalk(dt)
        if not E.CFrameBoost or E.Fly then return end
        local hum, char = evGetHumanoid()
        local root = evGetRoot(char)
        if not hum or not root or hum.Health <= 0 then return end
        local move = hum.MoveDirection
        if move.Magnitude < 0.05 then return end

        local step = evClamp(dt or 0.016, 0.001, 0.1)
        local distance = (tonumber(E.CFrameSpeed) or 120) * step
        if distance <= 0 then return end
        local direction = move.Unit * distance
        local origin = root.Position
        local targetPosition = origin + direction

        local ok, result = pcall(function()
            local params = RaycastParams.new()
            params.FilterDescendantsInstances = { char }
            params.FilterType = Enum.RaycastFilterType.Exclude
            return Workspace:Raycast(origin, direction, params)
        end)
        if ok and result then
            local hitDistance = (result.Position - origin).Magnitude
            if hitDistance < distance then
                targetPosition = origin + direction.Unit * math.max(hitDistance - 0.15, 0)
            end
        end
        root.CFrame = CFrame.new(targetPosition) * root.CFrame.Rotation
    end

    local function evUpdateAntiNextbot()
        if not E.AntiNextbot then return end
        local t = evNow()
        if t - evLastAnti < 0.12 then return end
        local root = evGetLocalRoot()
        if not root then return end

        local nearestPos, nearestDist = nil, math.huge
        for _, model in ipairs(evGetNextbotModels()) do
            local part = evGetEntityRoot(model)
            if part then
                local d = (part.Position - root.Position).Magnitude
                if d < nearestDist then
                    nearestDist = d
                    nearestPos = part.Position
                end
            end
        end

        if nearestPos and nearestDist < E.AntiDistance then
            local dir = root.Position - nearestPos
            dir = Vector3.new(dir.X, 0, dir.Z)
            if dir.Magnitude < 0.1 then
                dir = Vector3.new(1, 0, 0)
            else
                dir = dir.Unit
            end
            local push = math.max(16, (E.AntiDistance - nearestDist) * 1.25)
            root.CFrame = root.CFrame + dir * push + Vector3.new(0, 2, 0)
            evLastAnti = t
        end
    end

    --================ Evade revive / automation ================
    local evReviveBusy = false
    local evVIM = game:GetService("VirtualInputManager")
    local evReviveEKeyDown = false

    local function evSetReviveEKey(down)
        down = down and true or false
        if evReviveEKeyDown == down then return end
        evReviveEKeyDown = down
        if evVIM then
            pcall(function()
                evVIM:SendKeyEvent(down, Enum.KeyCode.E, false, game)
            end)
        end
    end

    local function evTrySelfRevive(force)
        if not force and not evIsLocalDowned() then return false end
        local t = evNow()
        if t - evLastSelfRevive < 0.35 then return false end
        evLastSelfRevive = t
        return evFireEvent({ "Events", "Player", "ChangePlayerMode" }, true)
    end

    local function evTryRespawn()
        local t = evNow()
        if t - evLastRespawn < 1 then return false end
        evLastRespawn = t
        return evFireEvent({ "Events", "Respawn" })
    end

    local function evEmitVote()
        return evFireEvent({ "Events", "Player", "Vote" }, E.VoteMap)
    end

    local function evFindNearestDowned()
        local root = evGetLocalRoot()
        if not root then return nil end
        local best, bestDist = nil, math.huge
        for _, target in ipairs(evGetPlayerTargets()) do
            if not evLP or target.name ~= evLP.Name then
                if evIsDownedChar(target.model) and target.part then
                    local d = (target.part.Position - root.Position).Magnitude
                    if d <= E.ReviveRadius and d < bestDist then
                        best = target
                        bestDist = d
                    end
                end
            end
        end
        return best
    end

    local function evReviveTarget(target)
        if evReviveBusy or type(target) ~= "table" or not target.model or not target.model.Parent then
            return false
        end
        local root = evGetLocalRoot()
        local targetPart = evGetEntityRoot(target.model) or target.part
        if not root or not targetPart then return false end

        local arg = target.arg or target.name
        evReviveBusy = true
        local ok, err = pcall(function()
            local hold = math.max(0.25, tonumber(E.ReviveHoldTime) or 2)
            local deadline = evNow() + hold
            while not stopped and not evStopped and target.model.Parent
                and evIsDownedChar(target.model) and evNow() < deadline do
                local localRoot = evGetLocalRoot()
                local part = evGetEntityRoot(target.model) or target.part
                if localRoot and part and part.Parent then
                    pcall(function()
                        localRoot.CFrame = part.CFrame + Vector3.new(0, 3, 0)
                    end)
                end
                task.wait(0.05)
                evSetReviveEKey(true)
                task.wait(0.06)
                if stopped or evStopped then break end
                evFireEvent({ "Events", "Character", "Interact" }, "Revive", true, arg)
                task.wait(0.12)
            end
            evSetReviveEKey(false)
        end)
        evSetReviveEKey(false)
        evReviveBusy = false
        if not ok then
            evStatus("revive error: " .. tostring(err))
        end
        return ok
    end

    local function evUpdateAutoRespawn()
        if not E.AutoRespawn then return end
        if evIsLocalDowned() then
            evTryRespawn()
        end
    end

    local function evUpdateAutoCarry()
        if not E.AutoCarry or evReviveBusy or evIsLocalDowned() then return end
        local root = evGetLocalRoot()
        if not root then return end
        local t = evNow()
        if t - evLastCarry < 0.25 then return end
        evLastCarry = t
        for _, target in ipairs(evGetPlayerTargets()) do
            if evLP and target.name ~= evLP.Name and target.part and target.part.Parent then
                if (target.part.Position - root.Position).Magnitude <= 20 then
                    evFireEvent({ "Events", "Character", "Interact" }, "Carry", nil, target.name)
                    return
                end
            end
        end
    end

    local function evHandleIdled()
        if not E.AntiAFK then return end
        pcall(function()
            evVirtualUser:CaptureController()
            evVirtualUser:ClickButton2(Vector2.new())
        end)
    end

    local function evApplyNoCamShake()
        if not E.NoCamShake or not evLP then return end
        pcall(function()
            local ps = evLP:FindFirstChild("PlayerScripts")
            local shake = ps and ps:FindFirstChild("CameraShake")
            if shake then
                shake.Value = CFrame.new()
            end
        end)
    end

    --================ Evade manual actions ================
    local function evTeleportToNearest(kind)
        local root = evGetLocalRoot()
        if not root then return "no character" end
        local bestPos, bestDist = nil, math.huge

        if kind == "nextbot" then
            for _, model in ipairs(evGetNextbotModels()) do
                local part = evGetEntityRoot(model)
                if part then
                    local d = (part.Position - root.Position).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestPos = part.Position
                    end
                end
            end
        else
            for _, target in ipairs(evGetPlayerTargets()) do
                if not evLP or target.name ~= evLP.Name then
                    local part = target.part
                    if part and part.Parent then
                        local d = (part.Position - root.Position).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestPos = part.Position
                        end
                    end
                end
            end
        end

        if not bestPos then
            return "no target found"
        end
        root.CFrame = CFrame.new(bestPos + Vector3.new(0, 3.5, 0))
        return "teleported to " .. kind
    end

    local function evRejoinServer()
        local ok = pcall(function()
            evTeleportService:TeleportToPlaceInstance(EVADE_PLACE_ID, game.JobId, evLP)
        end)
        if not ok then
            ok = pcall(function()
                evTeleportService:Teleport(EVADE_PLACE_ID, evLP)
            end)
        end
        evStatus(ok and "rejoining server..." or "rejoin failed")
    end

    local function evCopyJobId()
        local text = tostring(game.JobId)
        local copied = false
        for _, apiName in ipairs({ "setclipboard", "writeclipboard", "toclipboard" }) do
            local fn = getApi(apiName)
            if type(fn) == "function" then
                local ok, result = pcall(fn, text)
                if ok and result ~= false then
                    copied = true
                    break
                end
            end
        end
        evStatus(copied and ("copied JobId: " .. text) or ("JobId: " .. text))
    end

    --================ Evade cleanup ================
    local function evCleanup()
        if evStopped then return end
        evStopped = true
        E.Fullbright = false
        E.NoShadows = false
        E.LowGFX = false
        E.HideEffects = false
        E.NoCamShake = false
        E.SpeedEnabled = false
        E.JumpEnabled = false
        pcall(evSetReviveEKey, false)
        pcall(evSetFlyState, false)
        pcall(evDestroySpeedMover)
        pcall(evApplyMoveStatsSpeed, nil)
        pcall(evRestoreNoClip)
        pcall(evApplyLighting)
        pcall(evApplyLowGFX)
        pcall(evApplyHideEffects, false)
        pcall(evDestroySafePlatform)
        pcall(evDestroyTempPlatform)
        pcall(evClearAllESP)
        pcall(function()
            local hum = evGetHumanoid()
            if hum then
                pcall(function() hum.PlatformStand = false end)
                pcall(function() hum:SetAttribute("RealSpeed", nil) end)
                pcall(function() hum:SetAttribute("RealJumpHeight", nil) end)
                pcall(function() hum.WalkSpeed = 16 end)
                pcall(function() hum.JumpHeight = 7.2 end)
            end
        end)
    end

    --================ Evade bindings ================
    local function evBind(signal, fn)
        if not signal then return nil end
        local ok, conn = pcall(function()
            return signal:Connect(fn)
        end)
        if ok and conn then
            connections[#connections + 1] = conn
            return conn
        end
        return nil
    end

    evBind(UserInputService.JumpRequest, function()
        if stopped or evStopped or not E.InfiniteJump then return end
        pcall(evDoInfiniteJump)
    end)

    if evLP then
        evBind(evLP.Idled, function()
            if stopped or evStopped then return end
            pcall(evHandleIdled)
        end)
    end

    evBind(RunService.RenderStepped, function(dt)
        if stopped or evStopped then return end
        pcall(evUpdateFly)
        pcall(evUpdateTpWalk, dt)
        pcall(evUpdateSpeedBypass)
        pcall(evUpdateTracers)
    end)

    local evLastEspSync = 0
    local evLastWorldSync = 0

    evBind(RunService.Heartbeat, function()
        if stopped or evStopped then return end
        pcall(evApplyMovementStats)
        pcall(evUpdateNoClip)
        pcall(evUpdateBhop)
        pcall(evUpdateAntiNextbot)
        pcall(evUpdateAutoRespawn)
        pcall(evUpdateAutoCarry)
        pcall(evApplyNoCamShake)

        if E.AutoSelfRevive then
            pcall(evTrySelfRevive, false)
        end

        local t = evNow()
        if t - evLastEspSync >= 0.14 then
            evLastEspSync = t
            pcall(evSyncESP)
        end

        if t - evLastWorldSync >= 0.3 then
            evLastWorldSync = t
            if E.Fullbright or E.NoShadows or evLightSaved then
                pcall(evApplyLighting)
            end
        end
    end)

    task.spawn(function()
        while not stopped and not evStopped do
            task.wait(0.3)
            if E.AutoReviveOthers and not evReviveBusy and not evStopped and not evIsLocalDowned() then
                local okFind, target = pcall(evFindNearestDowned)
                if okFind and target then
                    local ok, err = pcall(evReviveTarget, target)
                    if not ok then
                        pcall(log, "evade revive error: " .. tostring(err))
                    end
                end
            end
        end
    end)

    task.spawn(function()
        while not stopped and not evStopped do
            task.wait(0.2)
            if E.AutoCollect and not evReviveBusy and not evStopped then
                if evIsLocalDowned() then
                    pcall(evTrySelfRevive, true)
                else
                    local items = evGetCollectibles()
                    for _, item in ipairs(items) do
                        if stopped or evStopped or not E.AutoCollect then break end
                        if evIsLocalDowned() then
                            pcall(evTrySelfRevive, true)
                            break
                        end
                        local root = evGetLocalRoot()
                        if root and item.part and item.part.Parent then
                            pcall(function()
                                root.CFrame = item.part.CFrame
                            end)
                            task.wait(0.1)
                        end
                    end
                end
            end
        end
    end)

    task.spawn(function()
        while not stopped and not evStopped do
            task.wait(1.5)
            if E.AutoVote and not evStopped then
                pcall(evEmitVote)
            end
        end
    end)

    task.spawn(function()
        while not stopped and not evStopped do
            task.wait(0.3)
            if E.AutoWin and not evStopped then
                if evIsLocalDowned() then
                    pcall(evTrySelfRevive, true)
                else
                    local root = evGetLocalRoot()
                    if root then
                        local part = evCreateTempPlatform(500)
                        if part then
                            pcall(function()
                                root.CFrame = part.CFrame + Vector3.new(0, 3, 0)
                            end)
                            task.wait(0.45)
                            evDestroyTempPlatform()
                        end
                    end
                end
            end
        end
    end)

    task.spawn(function()
        while not stopped and not evStopped do
            task.wait(0.25)
            if E.AutoMoneyFarm and not evStopped and not E.AutoWin then
                if evIsLocalDowned() then
                    pcall(evTrySelfRevive, true)
                else
                    local root = evGetLocalRoot()
                    if root then
                        for _, target in ipairs(evGetPlayerTargets()) do
                            if evLP and target.name ~= evLP.Name and evIsDownedChar(target.model)
                                and target.part and target.part.Parent then
                                local part = evGetEntityRoot(target.model) or target.part
                                root.CFrame = part.CFrame + Vector3.new(0, 3, 0)
                                evFireEvent({ "Events", "Character", "Interact" }, "Revive", true, target.arg)
                                task.wait(0.45)
                                break
                            end
                        end
                    end
                    if not evStopped then
                        local localRoot = evGetLocalRoot()
                        if localRoot then
                            local part = evCreateTempPlatform(500)
                            if part then
                                pcall(function()
                                    localRoot.CFrame = part.CFrame + Vector3.new(0, 3, 0)
                                end)
                                task.wait(0.25)
                                evDestroyTempPlatform()
                            end
                        end
                    end
                end
            end
        end
    end)

    --================ Evade controls inside category tabs ================
    if menuWindow and menuTabs and next(menuTabs) ~= nil then
        local okTab, errTab = pcall(function()
            local secCombatRevive = menuTabs.combat:Section({ Name = "Revive & Support", Side = "Right" })
            secCombatRevive:Toggle({
                Name = "Auto Self Revive", Flag = "ev_auto_selfrev", Value = E.AutoSelfRevive,
                Callback = function(v) E.AutoSelfRevive = v end,
            })
            secCombatRevive:Toggle({
                Name = "Auto Revive Others", Flag = "ev_auto_others", Value = E.AutoReviveOthers,
                Callback = function(v) E.AutoReviveOthers = v end,
            })
            secCombatRevive:Slider({
                Name = "Revive Hold Time", Flag = "ev_rev_hold", Min = 0.5, Max = 8, Precise = 1, Unit = " s",
                Value = E.ReviveHoldTime,
                Callback = function(v) E.ReviveHoldTime = v end,
            })
            secCombatRevive:Slider({
                Name = "Revive Search Radius", Flag = "ev_rev_radius", Min = 50, Max = 600, Precise = 0, Unit = " studs",
                Value = E.ReviveRadius,
                Callback = function(v) E.ReviveRadius = v end,
            })
            secCombatRevive:Button({
                Name = "Self Revive Now",
                Callback = function()
                    if evIsLocalDowned() then
                        evTrySelfRevive(true)
                        evStatus("self revive sent")
                    else
                        evStatus("you are not downed")
                    end
                end,
            })
            secCombatRevive:Button({
                Name = "Revive Downed Now",
                Callback = function()
                    local target = evFindNearestDowned()
                    if not target then
                        evStatus("no downed player in range")
                        return
                    end
                    task.spawn(function()
                        evReviveTarget(target)
                    end)
                    evStatus("reviving " .. tostring(target.name) .. "...")
                end,
            })
            secCombatRevive:Label({
                Text = "Auto Revive Others teleports to a downed teammate\nand holds E until revived or hold time ends",
            })

            local secCombatAnti = menuTabs.combat:Section({ Name = "Anti-Nextbot", Side = "Left" })
            secCombatAnti:Toggle({
                Name = "Anti-Nextbot", Flag = "ev_anti_bot", Value = E.AntiNextbot,
                Callback = function(v) E.AntiNextbot = v end,
            })
            secCombatAnti:Slider({
                Name = "Push Radius", Flag = "ev_anti_dist", Min = 10, Max = 80, Precise = 0, Unit = " studs",
                Value = E.AntiDistance,
                Callback = function(v) E.AntiDistance = v end,
            })

            local secMove = menuTabs.movement:Section({ Name = "Speed & Jump", Side = "Left" })
            secMove:Toggle({
                Name = "WalkSpeed Boost", Flag = "ev_speed_on", Value = E.SpeedEnabled,
                Callback = function(v) evSetSpeedEnabled(v) end,
            })
            secMove:Slider({
                Name = "WalkSpeed", Flag = "ev_speed", Min = 16, Max = 500, Precise = 0, Unit = " studs/s",
                Value = E.WalkSpeed,
                Callback = function(v)
                    E.WalkSpeed = v
                    if E.SpeedEnabled then
                        local hum = evGetHumanoid()
                        if hum then
                            pcall(function()
                                hum:SetAttribute("RealSpeed", v)
                                hum.WalkSpeed = v
                            end)
                        end
                        pcall(evApplyMoveStatsSpeed, v)
                    end
                end,
            })
            secMove:Toggle({
                Name = "JumpPower Boost", Flag = "ev_jump_on", Value = E.JumpEnabled,
                Callback = function(v) evSetJumpEnabled(v) end,
            })
            secMove:Slider({
                Name = "JumpPower", Flag = "ev_jump", Min = 20, Max = 300, Precise = 0, Unit = " studs",
                Value = E.JumpPower,
                Callback = function(v)
                    E.JumpPower = v
                    if E.JumpEnabled then
                        local hum = evGetHumanoid()
                        if hum then
                            pcall(function()
                                hum:SetAttribute("RealJumpHeight", v)
                                if hum.UseJumpPower then
                                    hum.UseJumpPower = false
                                end
                                hum.JumpHeight = v
                            end)
                        end
                    end
                end,
            })
            secMove:Toggle({
                Name = "Infinite Jump", Flag = "ev_inf_jump", Value = E.InfiniteJump,
                Callback = function(v) E.InfiniteJump = v end,
            })
            secMove:Toggle({
                Name = "Auto Bhop", Flag = "ev_bhop", Value = E.AutoBhop,
                Callback = function(v) E.AutoBhop = v end,
            })
            secMove:Dropdown({
                Name = "Bhop Mode", Flag = "ev_bhop_mode",
                List = singleSelectList({ "Auto", "Hold Space" }, E.BhopMode == "Hold Space" and 2 or 1, function(i)
                    E.BhopMode = (i == 2) and "Hold Space" or "Auto"
                end),
            })

            local secMoveExtra = menuTabs.movement:Section({ Name = "Fly & Noclip", Side = "Right" })
            secMoveExtra:Toggle({
                Name = "Fly", Flag = "ev_fly", Value = E.Fly,
                Callback = function(v) evSetFlyState(v) end,
            })
            secMoveExtra:Slider({
                Name = "Fly Speed", Flag = "ev_fly_speed", Min = 20, Max = 300, Precise = 0, Unit = " studs/s",
                Value = E.FlySpeed,
                Callback = function(v) E.FlySpeed = v end,
            })
            secMoveExtra:Toggle({
                Name = "Noclip", Flag = "ev_noclip", Value = E.Noclip,
                Callback = function(v)
                    E.Noclip = v
                    if not v then pcall(evRestoreNoClip) end
                end,
            })
            secMoveExtra:Toggle({
                Name = "CFrame Boost", Flag = "ev_cf_boost", Value = E.CFrameBoost,
                Callback = function(v) E.CFrameBoost = v end,
            })
            secMoveExtra:Slider({
                Name = "CFrame Speed", Flag = "ev_cf_speed", Min = 40, Max = 500, Precise = 0, Unit = " studs/s",
                Value = E.CFrameSpeed,
                Callback = function(v) E.CFrameSpeed = v end,
            })

            local secMovePlatform = menuTabs.movement:Section({ Name = "Platform & Teleport", Side = "Left" })
            secMovePlatform:Dropdown({
                Name = "Platform Mode", Flag = "ev_platform_mode",
                List = singleSelectList({ "Sky", "Under" }, E.SafeMode == "Under" and 2 or 1, function(i)
                    E.SafeMode = (i == 2) and "Under" or "Sky"
                end),
            })
            secMovePlatform:Button({
                Name = "Go To Safe Platform",
                Callback = function()
                    if evCreateSafePlatform(E.SafeMode) then
                        evStatus("platform created at " .. tostring(E.SafeMode))
                    else
                        evStatus("no character")
                    end
                end,
            })
            secMovePlatform:Button({
                Name = "Return To Safe Platform",
                Callback = function()
                    if evReturnToSafePlatform() then
                        evStatus("returned to platform")
                    else
                        evStatus("no safe platform - create one first")
                    end
                end,
            })
            secMovePlatform:Button({
                Name = "Remove Safe Platform",
                Callback = function()
                    evDestroySafePlatform()
                    evStatus("safe platform removed")
                end,
            })
            secMovePlatform:Button({
                Name = "Teleport To Nearest Teammate",
                Callback = function()
                    evStatus(evTeleportToNearest("player"))
                end,
            })
            secMovePlatform:Button({
                Name = "Teleport To Nearest Nextbot",
                Callback = function()
                    evStatus(evTeleportToNearest("nextbot"))
                end,
            })

            local secEsp = menuTabs.visuals:Section({ Name = "Evade ESP", Side = "Left" })
            secEsp:Toggle({
                Name = "Player ESP", Flag = "ev_esp_players", Value = E.EspPlayers,
                Callback = function(v) E.EspPlayers = v; evSyncESP() end,
            })
            secEsp:Toggle({
                Name = "Nextbot ESP", Flag = "ev_esp_nextbots", Value = E.EspNextbots,
                Callback = function(v) E.EspNextbots = v; evSyncESP() end,
            })
            secEsp:Toggle({
                Name = "Ticket ESP", Flag = "ev_esp_tickets", Value = E.EspTickets,
                Callback = function(v) E.EspTickets = v; evSyncESP() end,
            })
            secEsp:Toggle({
                Name = "Tracers", Flag = "ev_esp_tracers", Value = E.EspTracers,
                Callback = function(v) E.EspTracers = v; pcall(evUpdateTracers) end,
            })
            secEsp:Toggle({
                Name = "Show Distance", Flag = "ev_esp_distance", Value = E.EspDistance,
                Callback = function(v) E.EspDistance = v; evSyncESP() end,
            })
            secEsp:Button({
                Name = "Refresh ESP",
                Callback = function()
                    evSyncESP()
                    evStatus("ESP refreshed")
                end,
            })
            secEsp:Label({
                Text = "RED = Nextbot\nGREEN = player\nORANGE = downed\nYELLOW = ticket",
            })

            local secWorldEv = menuTabs.world:Section({ Name = "Evade World", Side = "Left" })
            secWorldEv:Toggle({
                Name = "Fullbright", Flag = "ev_fullbright", Value = E.Fullbright,
                Callback = function(v)
                    E.Fullbright = v
                    pcall(evApplyLighting)
                end,
            })
            secWorldEv:Toggle({
                Name = "No Shadows", Flag = "ev_noshadows", Value = E.NoShadows,
                Callback = function(v)
                    E.NoShadows = v
                    pcall(evApplyLighting)
                end,
            })
            secWorldEv:Toggle({
                Name = "Low GFX", Flag = "ev_lowgfx", Value = E.LowGFX,
                Callback = function(v)
                    E.LowGFX = v
                    pcall(evApplyLowGFX)
                end,
            })
            secWorldEv:Toggle({
                Name = "Hide Effects", Flag = "ev_hidefx", Value = E.HideEffects,
                Callback = function(v)
                    E.HideEffects = v
                    pcall(evApplyHideEffects, v)
                end,
            })
            secWorldEv:Toggle({
                Name = "No Camera Shake", Flag = "ev_nocamshake", Value = E.NoCamShake,
                Callback = function(v)
                    E.NoCamShake = v
                    if v then pcall(evApplyNoCamShake) end
                end,
            })

            local secAutoFarm = menuTabs.auto:Section({ Name = "Farming", Side = "Left" })
            secAutoFarm:Toggle({
                Name = "Auto Respawn", Flag = "ev_auto_respawn", Value = E.AutoRespawn,
                Callback = function(v) E.AutoRespawn = v end,
            })
            secAutoFarm:Toggle({
                Name = "Auto Collect Tickets", Flag = "ev_auto_collect", Value = E.AutoCollect,
                Callback = function(v) E.AutoCollect = v end,
            })
            secAutoFarm:Toggle({
                Name = "Auto Carry", Flag = "ev_auto_carry", Value = E.AutoCarry,
                Callback = function(v) E.AutoCarry = v end,
            })
            secAutoFarm:Toggle({
                Name = "Auto Win", Flag = "ev_auto_win", Value = E.AutoWin,
                Callback = function(v) E.AutoWin = v end,
            })
            secAutoFarm:Toggle({
                Name = "Auto Money Farm", Flag = "ev_auto_money", Value = E.AutoMoneyFarm,
                Callback = function(v) E.AutoMoneyFarm = v end,
            })
            secAutoFarm:Toggle({
                Name = "Auto Vote", Flag = "ev_auto_vote", Value = E.AutoVote,
                Callback = function(v) E.AutoVote = v end,
            })
            secAutoFarm:Dropdown({
                Name = "Vote Map", Flag = "ev_vote_map",
                List = singleSelectList({ "Map 1", "Map 2", "Map 3", "Map 4" }, E.VoteMap, function(i)
                    E.VoteMap = i
                end),
            })
            secAutoFarm:Toggle({
                Name = "Anti-AFK", Flag = "ev_antiafk", Value = E.AntiAFK,
                Callback = function(v) E.AntiAFK = v end,
            })

            local secAutoActions = menuTabs.auto:Section({ Name = "Actions", Side = "Right" })
            secAutoActions:Button({
                Name = "Respawn Now",
                Callback = function()
                    evTryRespawn()
                    evStatus("respawn event sent")
                end,
            })
            secAutoActions:Button({
                Name = "Vote Selected Map",
                Callback = function()
                    evEmitVote()
                    evStatus("voted for map " .. tostring(E.VoteMap))
                end,
            })
            secAutoActions:Button({
                Name = "Rejoin Server",
                Callback = function() evRejoinServer() end,
            })
            secAutoActions:Button({
                Name = "Copy JobId",
                Callback = function() evCopyJobId() end,
            })

            local secEvInfo = menuTabs.info:Section({ Name = "Evade Module", Side = "Right" })
            secEvInfo:Label({
                Text = "Evade module (place " .. tostring(EVADE_PLACE_ID) .. ")\nAPI: getgenv().BysterFX.evade",
            })
        end)
        if not okTab then
            log("evade menu error: " .. tostring(errTab))
        end
    else
        log("evade menu skipped: menu window is nil")
    end

    if type(GENV.BysterFX) == "table" then
        GENV.BysterFX.evade = {
            config = E,
            syncESP = evSyncESP,
            clearESP = evClearAllESP,
            selfRevive = function() return evTrySelfRevive(true) end,
            revive = function()
                local target = evFindNearestDowned()
                if not target then return false end
                task.spawn(function() evReviveTarget(target) end)
                return true
            end,
            respawn = function() return evTryRespawn() end,
            vote = function() return evEmitVote() end,
            teleport = function(kind)
                local msg = evTeleportToNearest(kind == "nextbot" and "nextbot" or "player")
                evStatus(msg)
                return msg
            end,
            cleanup = evCleanup,
        }
        local evBaseStop = GENV.BysterFX.stop
        if type(evBaseStop) == "function" then
            GENV.BysterFX.stop = function(...)
                pcall(evCleanup)
                return evBaseStop(...)
            end
        end
    end
end

enableEvadeIntegration()
