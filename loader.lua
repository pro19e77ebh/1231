-- Byster Hub · cinematic startup loader. Standalone LocalScript for StarterPlayerScripts.
-- One loader for RoChess!, DOORS, SCP: Roleplay, Violence District,
-- Hypershot, Forsaken, Bee Swarm Simulator, Evade, Fisch, Infectious Smile and Ohio: every bound game is gated
-- by its places list (and by universe ID for secondary places), DOORS is allowed
-- only outside listed games (no Place ID binding), and any other unbound script
-- can add its own places list here.
-- UI lives in the same protected container the in-game Byster Hub menu uses
-- (gethui -> CoreGui -> PlayerGui): game scripts never see the loader's
-- ScreenGui in PlayerGui, so client-side GUI scans stay quiet.
local Game = game
local Players = Game:GetService("Players")
local TweenService = Game:GetService("TweenService")
local RunService = Game:GetService("RunService")

local DIRECT_API = {
    gethui = function() return gethui end,
    protect_gui = function() return protect_gui end,
    protectgui = function() return protectgui end,
}
local function resolveApi(name)
    local ok, env = pcall(function()
        if type(getgenv) == "function" then return getgenv() end
        return nil
    end)
    if ok and type(env) == "table" and env[name] ~= nil then return env[name] end
    local ok2, value = pcall(function() return _G[name] end)
    if ok2 and value ~= nil then return value end
    local direct = DIRECT_API[name]
    if type(direct) == "function" then
        local ok3, result = pcall(direct)
        if ok3 then return result end
    end
    return nil
end
local function uiParents()
    local parents, seen = {}, {}
    local function add(parent)
        if parent and typeof(parent) == "Instance" and not seen[parent] then
            seen[parent] = true
            parents[#parents + 1] = parent
        end
    end
    local gethuiFn = resolveApi("gethui")
    if type(gethuiFn) == "function" then
        local ok, hidden = pcall(gethuiFn)
        if ok then add(hidden) end
    end
    local okCore, coreGui = pcall(function() return Game:GetService("CoreGui") end)
    if okCore then add(coreGui) end
    local okPlayer, player = pcall(function() return Players.LocalPlayer end)
    if okPlayer and player then
        local okPg, playerGui = pcall(function() return player:FindFirstChildOfClass("PlayerGui") end)
        if okPg then add(playerGui) end
    end
    return parents
end
local LOADER_GUI_NAME = "BysterLoader"
local function destroyOldLoader()
    for _, parent in ipairs(uiParents()) do
        local ok, old = pcall(function() return parent:FindFirstChild(LOADER_GUI_NAME) end)
        if ok and old then pcall(function() old:Destroy() end) end
    end
end
local function protectGui(gui)
    local syn = resolveApi("syn")
    if type(syn) == "table" and type(syn.protect_gui) == "function" then
        if pcall(syn.protect_gui, gui) then return true end
    end
    for _, name in ipairs({ "protect_gui", "protectgui" }) do
        local fn = resolveApi(name)
        if type(fn) == "function" and pcall(fn, gui) then return true end
    end
    return false
end
local function buildLoaderGui()
    for _, parent in ipairs(uiParents()) do
        local ok, gui = pcall(function()
            local screen = Instance.new("ScreenGui")
            screen.Name = LOADER_GUI_NAME
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.DisplayOrder = 1250
            screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            screen.Parent = parent
            return screen
        end)
        if ok and gui and gui.Parent == parent then
            protectGui(gui)
            return gui
        end
        if ok and gui then pcall(function() gui:Destroy() end) end
    end
    return nil
end

-- Place/universe IDs and icons were read from the public Roblox API:
-- Each script entry can list the places where it may run. DOORS has no Place
-- ID binding at all: its entry sets anyPlace and stays the fallback for every
-- place not listed in another entry. RoChess, SCP: Roleplay, Violence District,
-- Hypershot, Forsaken, Bee Swarm Simulator, Evade, Fisch and Infectious Smile are bound to their places lists.
-- Fisch: https://apis.roblox.com/universes/v1/places/16732694052/universe
-- https://games.roblox.com/v1/games?universeIds=5750914919
-- https://games.roblox.com/v1/games?universeIds=10773907070,2440500124,1742264997,6739698191,5995470825,6331902150,601130232,3647333358
-- https://develop.roblox.com/v1/universes/10773907070/places?limit=100
-- https://develop.roblox.com/v1/universes/1742264997/places?limit=100
-- https://develop.roblox.com/v1/universes/6331902150/places?limit=100
-- https://develop.roblox.com/v1/universes/601130232/places?limit=100
-- https://develop.roblox.com/v1/universes/3647333358/places?limit=100
-- Infectious Smile (verified 2027-01-01):
-- https://apis.roblox.com/universes/v1/places/5985232436/universe
-- https://games.roblox.com/v1/games?universeIds=2157872230
-- https://develop.roblox.com/v1/universes/2157872230/places?limit=100
local entries = {
    {
        key = "ohio",
        name = "Ohio",
        title = "Ohio",
        publisher = "DevvGames",
        universeId = 2820580801,
        places = {
            {id = 7239319209, name = "Ohio"},
        },
        iconName = "OhioIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/ohio.lua",
        chunkName = "@BysterOhio",
        assistant = "Ohio assistant",
        openText = "Ohio is open",
        startingText = "Starting the Ohio helper…",
        accent = "48D9CB",
        accent2 = "73A7FF",
    },
    {
        key = "infectioussmile",
        name = "Infectious Smile",
        title = "Infectious Smile",
        publisher = "laughablehaha",
        universeId = 2157872230,
        places = {
            {id = 5985232436, name = "Infectious Smile"},
            {id = 7072692208, name = "Elimination Mode"},
            {id = 9017053164, name = "Build and Survive"},
            {id = 11160015407, name = "Infectious Smile 100 Players"},
            {id = 15419220458, name = "VC Only"},
            {id = 17432303854, name = "S"},
            {id = 92074315855165, name = "Infectious Smile - New Players"},
            {id = 95098997648249, name = "Testing"},
            {id = 108381349234168, name = "Pros"},
        },
        iconName = "InfectiousSmileIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/inceft.lua",
        chunkName = "@BysterInfectiousSmile",
        assistant = "Infectious Smile assistant",
        openText = "Infectious Smile is open",
        startingText = "Starting the Infectious Smile helper…",
        accent = "A9E65B",
        accent2 = "63D9AD",
    },
    {
        key = "fisch",
        name = "Fisch",
        title = "Fisch",
        publisher = "Fisching",
        universeId = 5750914919,
        places = {
            {id = 16732694052, name = "Fisch"},
        },
        iconName = "FischIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/fisch.lua",
        chunkName = "@BysterFisch",
        assistant = "Fisch assistant",
        openText = "Fisch is open",
        startingText = "Starting the Fisch helper…",
        accent = "FF90B3",
        accent2 = "C4A0FF",
    },
    {
        key = "rochess",
        name = "RoChess",
        title = "RoChess!",
        publisher = "1 Elo Chess",
        universeId = 10773907070,
        places = {
            {id = 130878180532794, name = "RoChess!"},
        },
        iconName = "RoChessIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/rochess.lua",
        chunkName = "@BysterRoChess",
        -- Last known compilable build in the same repo (commit 6525f580, 16 Dec 2026).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/6525f580afae732ef9c29fc2c9b16bc8d76b4b16/rochess.lua",
        },
        assistant = "RoChess assistant",
        openText = "RoChess! is open",
        startingText = "Starting the assistant…",
        accent = "FF9CBD",
        accent2 = "C4A0FF",
    },
    {
        key = "doors",
        name = "DOORS",
        title = "DOORS 👁️",
        publisher = "LSPLASH",
        universeId = 2440500124,
        anyPlace = true,
        iconName = "DoorsIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/doors.lua",
        chunkName = "@BysterDoors",
        -- Pinned build of the same file (commit 56d8aeb, 17 Dec 2026, 101982 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/56d8aeb830db70075593d7f002adb55d2a48be93/doors.lua",
        },
        assistant = "DOORS assistant",
        openText = "DOORS is open",
        startingText = "Starting the escape helper…",
        accent = "FF8E72",
        accent2 = "FFC36B",
    },
    {
        key = "scproleplay",
        name = "SCP: Roleplay",
        title = "SCP: Roleplay",
        publisher = "SCP | Roleplay Community",
        universeId = 1742264997,
        places = {
            {id = 5041144419, name = "SCP: Roleplay"},
            {id = 6939657427, name = "SCP: Roleplay (700 players)"},
            {id = 10953555034, name = "SCP: Roleplay VC"},
        },
        iconName = "ScpIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/scproleplay.lua",
        chunkName = "@BysterScpRoleplay",
        -- Pinned build of the same file (commit 662f61b, 24 Dec 2026, 379046 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/662f61b7ebaeff50f3f3871d7dacaaefd67df14e/scproleplay.lua",
        },
        assistant = "SCP: Roleplay assistant",
        openText = "SCP: Roleplay is open",
        startingText = "Starting the SCP helper…",
        accent = "8CE6C6",
        accent2 = "C9F5E4",
    },
    {
        key = "violencedistrict",
        name = "Violence District",
        title = "Violence District",
        publisher = "VIOLENCE DISTRICT",
        universeId = 6739698191,
        places = {
            {id = 93978595733734, name = "Violence District"},
            {id = 9245727061, name = "Ranked"},
        },
        iconName = "ViolenceIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/VIOLENCE.lua",
        chunkName = "@BysterViolenceDistrict",
        -- Pinned build of the same file (commit 7f1a37d, 27 Dec 2026, 697187 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/7f1a37d606809692c5e2de978ae9aff67d46a24f/VIOLENCE.lua",
        },
        assistant = "Violence District assistant",
        openText = "Violence District is open",
        startingText = "Starting the Violence District helper…",
        accent = "FF7A5C",
        accent2 = "FFC06B",
    },
    {
        key = "hypershot",
        name = "Hypershot",
        title = "Hypershot",
        publisher = "Frosted Studio",
        universeId = 5995470825,
        places = {
            {id = 17516596118, name = "Hypershot"},
        },
        iconName = "HypershotIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/hypershot.lua",
        chunkName = "@BysterHypershot",
        -- Same build already published in this repo (commit 5b7ed8a, 26 Dec 2026, 231845 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/5b7ed8a061bd31cb52e3f110ce64f47d1adc13f6/hypershot.lua",
        },
        assistant = "Hypershot assistant",
        openText = "Hypershot is open",
        startingText = "Starting the Hypershot helper…",
        accent = "FF6B6B",
        accent2 = "FFB36B",
    },
    {
        key = "forsaken",
        name = "Forsaken",
        title = "Forsaken",
        publisher = "Forsaken Dev Team",
        universeId = 6331902150,
        places = {
            {id = 18687417158, name = "Forsaken"},
            {id = 83645629621104, name = "Forsaken [N]"},
            {id = 86454545238517, name = "Forsaken [VC]"},
            {id = 94626476208514, name = "Forsaken [Randomizer]"},
            {id = 106560117662077, name = "Forsaken [2v12]"},
            {id = 121734482848047, name = "Forsaken [Snowball FFA]"},
        },
        iconName = "ForsakenIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/forsaek.lua",
        chunkName = "@BysterForsaken",
        -- Pinned build of the same file (commit ed7f06b, 26 Dec 2026, 1194804 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/ed7f06b528f65b4884146e45d42b540dbcea4aa2/forsaek.lua",
        },
        assistant = "Forsaken assistant",
        openText = "Forsaken is open",
        startingText = "Starting the Forsaken helper…",
        accent = "B36BFF",
        accent2 = "FF7AA8",
    },
    {
        key = "beeswarm",
        name = "Bee Swarm Simulator",
        title = "Bee Swarm Simulator",
        publisher = "Onett",
        universeId = 601130232,
        places = {
            {id = 1537690962, name = "Bee Swarm Simulator"},
        },
        iconName = "BeeSwarmIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/bbs.lua",
        chunkName = "@BysterBeeSwarm",
        -- Pinned build of the same file (commit a05dd9f, 26 Dec 2026, 342097 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/a05dd9f4efe17352a2f8521003ba368812cc40ba/bbs.lua",
        },
        assistant = "Bee Swarm Simulator assistant",
        openText = "Bee Swarm Simulator is open",
        startingText = "Starting the Bee Swarm helper:",
        accent = "FFD75E",
        accent2 = "FFB347",
    },
    {
        key = "evade",
        name = "Evade",
        title = "Evade",
        publisher = "Hexagon Development Community",
        universeId = 3647333358,
        places = {
            {id = 9872472334, name = "Evade"},
            {id = 10324346056, name = "Big Team"},
            {id = 10324347967, name = "Social Space"},
            {id = 10662542523, name = "Casual"},
            {id = 10808838353, name = "VC Only"},
            {id = 11353528705, name = "Pro"},
            {id = 70944249669056, name = "Freeze Tag"},
            {id = 96537472072550, name = "Legacy Evade"},
            {id = 99214917572799, name = "Custom Servers"},
            {id = 121187466233357, name = "Exploding Presents"},
        },
        iconName = "EvadeIcon",
        scriptUrl = "https://raw.githubusercontent.com/pro19e77ebh/1231/refs/heads/main/evade.lua",
        chunkName = "@BysterEvade",
        -- Pinned build of the same file (commit 29fa180, 27 Dec 2026, 356772 bytes).
        -- Used only when scriptUrl fails to fetch or compile.
        fallbackUrls = {
            "https://raw.githubusercontent.com/pro19e77ebh/1231/29fa1803dd1ae8439d981ae2820ba462d849808b/evade.lua",
        },
        assistant = "Evade assistant",
        openText = "Evade is open",
        startingText = "Starting the Evade helper…",
        accent = "FF5C8A",
        accent2 = "FFB86B",
    },
}
local placeIndex = {}
local fallbackEntry
for _, item in ipairs(entries) do
    if item.anyPlace then
        if fallbackEntry then
            warn(string.format("[Byster Loader] %s and %s both set anyPlace; using %s as fallback",
                fallbackEntry.key, item.key, fallbackEntry.key))
        else
            fallbackEntry = item
        end
    end
    for _, place in ipairs(item.places or {}) do
        local owner = placeIndex[place.id]
        if owner then
            warn(string.format("[Byster Loader] place %.0f listed in both %s and %s", place.id, owner.key, item.key))
        else
            placeIndex[place.id] = item
        end
    end
end
local function entryForPlace(placeId)
    local direct = placeIndex[placeId]
    if direct then return direct end
    -- Same experience, secondary place (e.g. SCP: Roleplay VC / 700-player server):
    -- match by universe so DOORS fallback never claims another place of a known game.
    local ok, gameId = pcall(function() return Game.GameId end)
    if ok and gameId then
        for _, item in ipairs(entries) do
            if not item.anyPlace and item.universeId == gameId then
                return item
            end
        end
    end
    return fallbackEntry
end
local entry = entryForPlace(Game.PlaceId)
local matched = entry ~= nil
local unsupported = {
    key = "hub",
    name = "Byster Hub",
    title = "Byster Hub",
    publisher = "RoChess! · DOORS · SCP: Roleplay · Violence District · Hypershot · Forsaken · Bee Swarm Simulator · Evade · Fisch · Infectious Smile · Ohio",
    universeId = 0,
    places = {},
    iconName = "LoaderIcon",
    chunkName = "@BysterHub",
    assistant = "RoChess! · DOORS · SCP · Violence · Hypershot · Forsaken · Bee Swarm Simulator · Evade · Fisch · Infectious Smile · Ohio loader",
    openText = "Unsupported place",
    startingText = "Starting the script…",
    accent = "FF9CBD",
    accent2 = "C4A0FF",
}
local selected = entry or unsupported

-- The loader lists the selected script's bound places, a single "Any place"
-- row for an unbound entry (DOORS), or every allowed place when nothing matches.
local placeRows = {}
for _, item in ipairs(entries) do
    if not entry or item == entry then
        if item.anyPlace then
            placeRows[#placeRows + 1] = {
                id = "no Place ID binding",
                name = "Any place", current = true,
            }
        else
            for _, place in ipairs(item.places or {}) do
                placeRows[#placeRows + 1] = {
                    id = string.format("%.0f", place.id), name = place.name,
                    current = place.id == Game.PlaceId,
                }
            end
        end
    end
end
local PLACES_HEADER, PLACE_ROW_HEIGHT = 30, 19
local placesHeight = PLACES_HEADER + #placeRows*PLACE_ROW_HEIGHT + 8

destroyOldLoader()

local px, hex = UDim2.fromOffset, Color3.fromHex
local white, text, muted = hex("FFFFFF"), hex("FFF4FA"), hex("CAB4CF")
local base, card, edge = hex("19121F"), hex("291E31"), hex("51374E")
local pink, lilac = hex(selected.accent), hex(selected.accent2)
local danger, dangerSoft = hex("FF6B7E"), hex("FFB3C0")
local bold, medium = Enum.Font.GothamBold, Enum.Font.GothamMedium
local function mix(a, b, t)
    return a:Lerp(b, t)
end
local function dim(color, factor)
    return Color3.new(color.R * factor, color.G * factor, color.B * factor)
end
local function create(class, parent, props)
    local obj = Instance.new(class)
    for key, value in pairs(props) do obj[key] = value end
    obj.Parent = parent
    return obj
end
local function box(parent, x, y, w, h, color, radius, class)
    local obj = create(class or "Frame", parent, {
        Position = px(x,y), Size = px(w,h), BorderSizePixel = 0,
        BackgroundColor3 = color or base, BackgroundTransparency = color and 0 or 1,
    })
    if radius then create("UICorner", obj, {CornerRadius = UDim.new(0,radius)}) end
    return obj
end
local function label(parent, value, x, y, w, h, size, color, font, alignment)
    local obj = box(parent,x,y,w,h,nil,nil,"TextLabel")
    obj.Text, obj.TextColor3, obj.Font, obj.TextSize = value,color,font or medium,size
    obj.TextXAlignment = alignment or Enum.TextXAlignment.Left
    obj.TextTruncate = Enum.TextTruncate.AtEnd
    return obj
end
local function bloom(parent, x, y, r, color)
    for i=0,4 do
        local angle = 15+i*72
        local theta = math.rad(angle)
        local petal = box(parent,x+r*(.53*math.sin(theta)-.34),y-r*(.53*math.cos(theta)+.48),r*.68,r*.96,color,r)
        petal.Rotation = angle
    end
    box(parent,x-r*.2,y-r*.2,r*.4,r*.4,hex("FFE5BA"),r)
end
local function flower(parent, cx, cy, r, c1, c2, core)
    local holder = box(parent, cx-r, cy-r, r*2, r*2, nil)
    holder.Name = "Flower"
    for i = 0, 7 do
        local angle = i * 45
        local theta = math.rad(angle)
        local petal = box(holder,
            r + math.sin(theta)*r*.58 - r*.27,
            r - math.cos(theta)*r*.58 - r*.37,
            r*.54, r*.74, (i % 2 == 0) and c1 or c2, r*.32)
        petal.Rotation = angle
        petal.BackgroundTransparency = .06
    end
    local center = box(holder, r-r*.25, r-r*.25, r*.5, r*.5, core, r*.25)
    center.BackgroundTransparency = .02
    return holder
end
local function gradient(obj, start, finish, angle)
    return create("UIGradient",obj,{Color=ColorSequence.new(start,finish),Rotation=angle})
end
local function tween(obj, seconds, props, style, direction)
    local animation = TweenService:Create(obj, TweenInfo.new(seconds,
        style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out), props)
    animation:Play()
    return animation
end
local function circle(parent, x, y, d, color, transparency, zIndex)
    local obj = box(parent, x, y, d, d, color, d/2)
    if transparency then obj.BackgroundTransparency = transparency end
    if zIndex then obj.ZIndex = zIndex end
    return obj
end
local function button(parent, x, y, w, h, color, radius)
    local obj = box(parent,x,y,w,h,color,radius,"TextButton")
    obj.Text, obj.AutoButtonColor = "",false
    local glow = box(obj,0,0,w,h,white,radius)
    glow.Name, glow.ZIndex, glow.BackgroundTransparency = "HoverGlow", 1, 1
    local uiScale = create("UIScale",obj,{Scale=1})
    obj.MouseEnter:Connect(function()
        if not obj.Parent then return end
        tween(uiScale,.16,{Scale=1.035},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
        tween(glow,.16,{BackgroundTransparency=.86},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
    end)
    obj.MouseLeave:Connect(function()
        if not obj.Parent then return end
        tween(uiScale,.18,{Scale=1},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
        tween(glow,.18,{BackgroundTransparency=1},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
    end)
    obj.MouseButton1Down:Connect(function()
        if not obj.Parent then return end
        tween(uiScale,.08,{Scale=.965},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
    end)
    obj.MouseButton1Up:Connect(function()
        if not obj.Parent then return end
        tween(uiScale,.16,{Scale=1.035},Enum.EasingStyle.Back,Enum.EasingDirection.Out)
    end)
    return obj
end
local function smoothText(el, value, color)
    if value and el.Text ~= value then
        el.Text = value
        el.TextTransparency = .55
        tween(el,.25,{TextTransparency=0},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
    end
    if color and el.TextColor3 ~= color then
        el.TextColor3 = color
    end
end
local function syncIconState(iconLabel, fallbackHolder)
    local image = iconLabel.Image
    fallbackHolder.Visible = not (type(image) == "string" and image ~= "" and iconLabel.IsLoaded)
end
local function rbxThumb(universeId)
    if universeId and universeId > 0 then
        return string.format("rbxthumb://type=GameIcon&id=%.0f&w=150&h=150", universeId)
    end
    return ""
end

-- Fallback art shown until the game icon finishes loading (or when no universe is known).
local function chessFallback(parent)
    for row=0,5 do
        for col=0,5 do
            if (row+col)%2==0 then
                box(parent,6.5+col*18,6.5+row*18,18,18,hex("412E4B"),3)
            end
        end
    end
    box(parent,46,20,29,29,pink,15)
    box(parent,50,44,21,34,pink,6)
    box(parent,40,46,41,8,pink,4)
    box(parent,36,72,49,13,pink,7)
    box(parent,28,88,65,12,pink,6)
end
local function doorsFallback(parent)
    local frame = box(parent,33,14,55,97,pink,14)
    local door = box(frame,5,5,45,87,hex("241A2E"),10)
    box(door,7,9,31,30,hex("372845"),6)
    box(door,7,45,31,33,hex("372845"),6)
    box(door,13,20,7,3,pink,1)
    box(door,25,20,7,3,pink,1)
    box(door,37,49,5,5,lilac,2)
end
local function drawFallback(parent)
    local holder = box(parent,0,0,121,121)
    if selected.key == "doors" then
        doorsFallback(holder)
    elseif selected.key == "rochess" then
        chessFallback(holder)
    else
        bloom(holder,60,60,20,pink)
    end
    return holder
end
local gui = buildLoaderGui()
if not gui then return end

-- Soft ambient backdrop behind the floating window (large, cheap blurred blobs).
local shade = box(gui,0,0,0,0,hex("0B0712"))
shade.Name, shade.Size, shade.ZIndex = "LoaderShade", UDim2.fromScale(1,1), 1
shade.BackgroundTransparency = 1
local ambientBlobs = {}
local blobSpecs = {
    {-0.14, -0.10, 640, pink, .93, .07, 0.0},
    { 0.62, -0.22, 540, lilac, .94, .05, 2.1},
    { 0.20,  0.62, 720, mix(pink, lilac, .5), .95, .04, 4.3},
}
for index, spec in ipairs(blobSpecs) do
    local blob = circle(shade, 0, 0, spec[3], spec[4], spec[5], 2)
    blob.AnchorPoint = Vector2.new(.5, .5)
    ambientBlobs[index] = {obj = blob, x = spec[1], y = spec[2], speed = spec[6], phase = spec[7]}
end

local W, H = 484, 421 + placesHeight
local container = box(shade,0,0,W,H,nil)
container.Name, container.ZIndex = "LoaderWindowRoot", 4
container.AnchorPoint, container.Position = Vector2.new(.5,.5), UDim2.fromScale(.5,.5)
local fitScale = create("UIScale",container,{Scale=1})
local floatWrap = box(container,0,0,W,H,nil)
floatWrap.Name = "FloatWrap"
local cardRoot = box(floatWrap,0,0,W,H,nil)
cardRoot.Name, cardRoot.AnchorPoint = "CardRoot", Vector2.new(.5,.5)
cardRoot.Position, cardRoot.Visible = UDim2.new(.5,0,.5,18), false
local entranceScale = create("UIScale",cardRoot,{Scale=.92})
local function fit()
    local view = shade.AbsoluteSize
    fitScale.Scale = math.clamp(math.min((view.X-24)/W,(view.Y-24)/H),.01,1)
end
shade:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()

local aura = box(cardRoot,-55,-45,W+110,H+90,hex("6B3F76"),80)
aura.Name, aura.ZIndex, aura.Active = "Aura", 1, false
aura.BackgroundTransparency = 1
local auraGradient = gradient(aura, pink, lilac, 35)

local borderFx = box(cardRoot,-2,-2,W+4,H+4,white,24)
borderFx.Name, borderFx.ZIndex = "BorderShimmer", 2
borderFx.BackgroundTransparency = 1
local borderGradient = gradient(borderFx, pink, lilac, 20)

local window = create("CanvasGroup", cardRoot, {
    Name = "BysterLoaderWindow",
    Size = px(W,H), BorderSizePixel = 0,
    BackgroundColor3 = base, BackgroundTransparency = 0,
    GroupTransparency = 1, ZIndex = 3,
})
create("UICorner",window,{CornerRadius=UDim.new(0,21)})
create("UIStroke",window,{Color=edge,Thickness=1,Transparency=.25})

bloom(window,34,32,14,pink)
label(window,"Byster Hub",58,13,220,38,21,text,bold)
local close = button(window,432,15,34,34,card,10)
label(close,"×",0,0,34,34,21,muted,bold,Enum.TextXAlignment.Center)
close.Activated:Connect(function() gui:Destroy() end)

label(window,"Script Library",21,65,365,26,15,muted,bold)
local panel = box(window,20,100,444,151,white,16)
gradient(panel,hex("302337"),hex("58314C"),18)
create("UIStroke",panel,{Color=hex("68405C"),Thickness=1})
for i=1,8 do
    local d = 2+i%3
    box(panel,305+(i*47)%133,10+(i*23)%73,d,d,muted,d).BackgroundTransparency=.46
end
bloom(panel,406,32,13,hex("DB7FAA"))
bloom(panel,383,44,7,hex("F9CCDB"))

-- Keep the local game thumbnail visible until the Roblox game icon loads.
local tile = box(panel,15,15,121,121,hex("211829"),14)
local fallback = drawFallback(tile)
local icon = box(tile,0,0,121,121,nil,14,"ImageLabel")
icon.Name, icon.ScaleType = selected.iconName, Enum.ScaleType.Crop
local function syncIcon()
    syncIconState(icon, fallback)
end
icon:GetPropertyChangedSignal("IsLoaded"):Connect(syncIcon)
icon.Image = rbxThumb(selected.universeId)
syncIcon()

label(panel,selected.title,155,10,216,35,(#selected.title > 16) and 20 or 24,text,bold)
label(panel,selected.publisher,156,45,216,20,13,muted)
if entry then
    if entry.anyPlace then
        label(panel,string.format("Place ID   %.0f  ·  any place",Game.PlaceId),156,67,266,20,13,text)
    else
        local currentIndex = 0
        for index, place in ipairs(entry.places) do
            if place.id == Game.PlaceId then currentIndex = index break end
        end
        label(panel,string.format("Place ID   %.0f  ·  %d of %d",Game.PlaceId,currentIndex,#entry.places),156,67,266,20,13,text)
    end
else
    label(panel,string.format("Place ID   %.0f  ·  not listed",Game.PlaceId),156,67,266,20,13,text)
end
local action = button(panel,155,98,273,38,white,10)
local tint = gradient(action,pink,lilac,8)
label(action,"Load",0,0,273,38,15,base,bold,Enum.TextXAlignment.Center)
local function hover(angle)
    if not action.Parent then return end
    tween(tint,.2,{Rotation=angle},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
end
action.MouseEnter:Connect(function() hover(165) end)
action.MouseLeave:Connect(function() hover(8) end)

local discord = box(window,20,265,444,90,white,16)
discord.Name = "BysterHubDiscord"
gradient(discord,hex("28233F"),hex("38305C"),12)
create("UIStroke",discord,{Color=hex("584D80"),Thickness=1})
local blurple = hex("5865F2")
local badge = box(discord,15,23,44,44,blurple,13)
box(badge,10,14,24,16,white,8)
for _, side in ipairs({-1,1}) do
    box(badge,17+side*8,12,10,20,white,4).Rotation = side*-16
    box(badge,20+side*5,20,4,5,blurple,3)
end
label(discord,"Byster Hub Discord",72,10,240,24,16,text,bold)
label(discord,"Join to get notified about script updates.",72,34,356,21,13,hex("DDD6F8"))

local invite = box(discord,72,56,240,24,nil,nil,"TextBox")
invite.Name, invite.Text = "InviteLink", "https://discord.gg/e4Gr5akS"
invite.TextEditable, invite.ClearTextOnFocus = false,false
invite.Font, invite.TextSize, invite.TextColor3 = medium,13,hex("B6BFFF")
invite.TextXAlignment = Enum.TextXAlignment.Left
local copy = button(discord,319,49,109,31,hex("C3C9FF"),9)
local copyLabel = label(copy,"Copy invite",0,0,109,31,13,base,bold,Enum.TextXAlignment.Center)
local function selectInvite()
    invite.CursorPosition = #invite.Text+1
    invite.SelectionStart = 1
end
invite.Focused:Connect(selectInvite)
copy.Activated:Connect(function()
    if type(setclipboard)=="function" then
        local ok, result = pcall(setclipboard,invite.Text)
        if ok and result~=false then
            copyLabel.Text = "Copied!"
            task.delay(2,function()
                if gui.Parent and copy.Parent then copyLabel.Text = "Copy invite" end
            end)
            return
        end
    end
    invite:CaptureFocus()
    selectInvite()
end)

-- The card lists the selected script's bound places or one "Any place" row
-- for an unbound entry; with no matching entry it shows every bound place.
local placesCard = box(window,20,365,444,placesHeight,white,16)
placesCard.Name = "AllowedPlaces"
gradient(placesCard,hex("211A2B"),hex("302542"),90)
create("UIStroke",placesCard,{Color=hex("4C4160"),Thickness=1})
label(placesCard,entry and ("Allowed places · "..entry.name) or "Allowed places · all scripts",16,7,290,18,13,text,bold)
local placesCount = entry and entry.anyPlace and "All places"
    or string.format("%d place%s",#placeRows,#placeRows==1 and "" or "s")
label(placesCard,placesCount,316,7,112,18,11,muted,medium,Enum.TextXAlignment.Right)
for index, row in ipairs(placeRows) do
    local y = PLACES_HEADER + (index-1)*PLACE_ROW_HEIGHT
    if row.current then
        box(placesCard,10,y,424,PLACE_ROW_HEIGHT,pink,7).BackgroundTransparency = .88
    end
    local mark = box(placesCard,20,y+6,7,7,row.current and pink or muted,3)
    if not row.current then mark.BackgroundTransparency = .55 end
    label(placesCard,row.name,32,y,204,PLACE_ROW_HEIGHT,12,row.current and text or muted,row.current and bold or medium)
    label(placesCard,row.id,238,y,190,PLACE_ROW_HEIGHT,11,row.current and pink or muted,medium,Enum.TextXAlignment.Right)
end

local statusColor = matched and hex("8DECCB") or hex("FFCC88")
box(window,23,H-37,8,8,statusColor,4)
label(window,selected.openText,40,H-46,197,26,13,statusColor,medium)
local hintText = "Place not listed · launch denied"
if entry then hintText = entry.anyPlace and "Any place allowed" or "Place ID verified" end
local hint = label(window,hintText,231,H-46,231,26,12,muted,medium,Enum.TextXAlignment.Right)
local function report(message, color)
    hint.Text, hint.TextColor3 = message, color or muted
    hint.TextTransparency = .6
    tween(hint,.25,{TextTransparency=0},Enum.EasingStyle.Quart,Enum.EasingDirection.Out)
end
-- Full-screen cinematic launch screen for whatever the loader starts.
local launchLayer = create("CanvasGroup", gui, {
    Name = "LaunchTransition",
    Size = UDim2.fromScale(1,1),
    BackgroundColor3 = hex("07050D"),
    BackgroundTransparency = 0,
    BorderSizePixel = 0,
    GroupTransparency = 1,
    Visible = false,
    ZIndex = 60,
})
local launchBg = box(launchLayer,0,0,0,0,white)
launchBg.Name, launchBg.Size, launchBg.ZIndex = "LaunchBg", UDim2.fromScale(1,1), 60
launchBg.BackgroundTransparency = 0
local launchPalette = {
    base = {dim(mix(pink,lilac,.5),.24), hex("07050D")},
    error = {dim(danger,.20), hex("0A0610")},
}
local launchBgGradient = gradient(launchBg, launchPalette.base[1], launchPalette.base[2], 125)

local launchBlobs = {}
local launchBlobSpecs = {
    {-0.06, 0.16, 560, pink, .84, .18, 0.0},
    { 0.88, 0.10, 460, lilac, .86, .14, 1.7},
    { 0.72, 0.88, 620, mix(pink,lilac,.45), .88, .12, 3.2},
    { 0.16, 0.90, 420, lilac, .90, .16, 4.6},
}
for index, spec in ipairs(launchBlobSpecs) do
    local blob = circle(launchLayer, 0, 0, spec[3], spec[4], spec[5], 61)
    blob.AnchorPoint = Vector2.new(.5,.5)
    launchBlobs[index] = {obj = blob, x = spec[1], y = spec[2], speed = spec[6], phase = spec[7]}
end

local launchStars = {}
for i = 1, 26 do
    local size = 2 + (i % 3)
    local star = box(launchLayer, 0, 0, size, size, (i % 2 == 0) and pink or lilac, size/2)
    star.ZIndex = 62
    star.AnchorPoint = Vector2.new(.5,.5)
    launchStars[i] = {
        obj = star,
        x = (i * 0.6180339887) % 1,
        y = (i * 0.3819660113 + .13) % 1,
        speed = .006 + (i % 4) * .003,
        sway = .006 + (i % 3) * .004,
        phase = i * .9,
        base = .32 + (i % 4) * .1,
    }
end

local launchCenter = box(launchLayer,0,0,560,420,nil)
launchCenter.Name, launchCenter.AnchorPoint = "LaunchCenter", Vector2.new(.5,.5)
launchCenter.Position, launchCenter.ZIndex = UDim2.fromScale(.5,.5), 65
local launchFit = create("UIScale", launchCenter, {Scale=1})
local function fitLaunch()
    local size = launchLayer.AbsoluteSize
    if size.X < 2 or size.Y < 2 then return end
    launchFit.Scale = math.clamp(math.min((size.X-24)/620,(size.Y-24)/500),.5,1.06)
end
launchLayer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLaunch)

local launchIconHolder = box(launchCenter,214,6,132,132,white,32)
launchIconHolder.Name, launchIconHolder.ZIndex = "LaunchIconCard", 66
gradient(launchIconHolder, dim(pink,.30), dim(lilac,.22), 40)
local launchIconStroke = create("UIStroke",launchIconHolder,{Color=pink,Thickness=1.2,Transparency=.45})
local launchTile = box(launchIconHolder,5.5,5.5,121,121,hex("211829"),27)
local launchTileGradient = gradient(launchTile, hex("241A30"), hex("34203C"), 35)
local launchFallback = drawFallback(launchTile)
local launchIcon = box(launchIconHolder,5.5,5.5,121,121,nil,27,"ImageLabel")
launchIcon.Name, launchIcon.ScaleType, launchIcon.ZIndex = "Launch"..selected.iconName, Enum.ScaleType.Crop, 67
local function syncLaunchIcon()
    syncIconState(launchIcon, launchFallback)
end
launchIcon:GetPropertyChangedSignal("IsLoaded"):Connect(syncLaunchIcon)
launchIcon.Image = rbxThumb(selected.universeId)
syncLaunchIcon()

local orbitRing = box(launchCenter,192,-16,176,176,nil)
orbitRing.Name, orbitRing.ZIndex, orbitRing.BackgroundTransparency = "OrbitRing", 65, 1
create("UICorner",orbitRing,{CornerRadius=UDim.new(1,0)})
local orbitRingStroke = create("UIStroke",orbitRing,{Color=lilac,Thickness=1,Transparency=.68})
local orbit = box(launchCenter,192,-16,176,176,nil)
orbit.Name, orbit.ZIndex = "Orbit", 68
local orbitHalo = circle(orbit,75,-12,26,pink,.78,68)
local orbitDot = circle(orbit,83,-4,10,lilac,0,69)

local launchTitle = label(launchCenter, selected.title, 20, 148, 520, 40, 30, text, bold, Enum.TextXAlignment.Center)
launchTitle.ZIndex = 66
local launchPublisher = label(launchCenter, selected.publisher, 20, 190, 520, 22, 14, muted, medium, Enum.TextXAlignment.Center)
launchPublisher.ZIndex = 66

local track = box(launchCenter,60,246,440,10,hex("231A2F"),5)
track.Name, track.ZIndex = "LaunchTrack", 66
create("UIStroke",track,{Color=edge,Thickness=1,Transparency=.55})
local fill = box(track,0,0,0,10,white,5)
fill.Name, fill.ZIndex, fill.ClipsDescendants = "ProgressFill", 5, true
local fillGradient = gradient(fill, pink, lilac, 0)
local shimmer = box(fill,0,0,64,10,white,5)
shimmer.Name, shimmer.ZIndex, shimmer.BackgroundTransparency = "Shimmer", 6, 0
create("UIGradient", shimmer, {
    Color = ColorSequence.new(white),
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(.5, .28),
        NumberSequenceKeypoint.new(1, 1),
    }),
})
local glowOuter = circle(track, -11, -6, 22, lilac, 1, 6)
local glowInner = circle(track, -6, -1, 12, lilac, 1, 7)

local launchPercent = label(launchCenter, "0%", 360, 216, 140, 20, 14, lilac, bold, Enum.TextXAlignment.Right)
launchPercent.ZIndex = 66
local launchStatus = label(launchCenter, "Preparing "..selected.name, 20, 272, 520, 26, 16, text, bold, Enum.TextXAlignment.Center)
launchStatus.ZIndex = 66
local launchDetail = label(launchCenter, "Connecting to the library…", 20, 300, 520, 20, 13, muted, medium, Enum.TextXAlignment.Center)
launchDetail.ZIndex = 66

local errorButton = button(launchCenter, 205, 334, 150, 38, hex("FF7A8C"), 11)
errorButton.Name, errorButton.ZIndex, errorButton.Visible = "LaunchClose", 70, false
label(errorButton, "Close", 0, 0, 150, 38, 14, hex("1A0B12"), bold, Enum.TextXAlignment.Center)
-- One-shot splash intro: animated flower, expanding rings, staggered title letters.
local splash = create("CanvasGroup", gui, {
    Name = "Intro",
    Size = UDim2.fromScale(1,1),
    BackgroundColor3 = hex("0A0712"),
    BackgroundTransparency = 0,
    BorderSizePixel = 0,
    GroupTransparency = 1,
    ZIndex = 80,
})
local splashBg = box(splash,0,0,0,0,white)
splashBg.Size, splashBg.ZIndex, splashBg.BackgroundTransparency = UDim2.fromScale(1,1), 80, 0
gradient(splashBg, dim(mix(pink,lilac,.5),.20), hex("0A0712"), 120)

local splashCenter = box(splash,0,0,360,260,nil)
splashCenter.Name, splashCenter.ZIndex = "IntroCenter", 81
splashCenter.AnchorPoint, splashCenter.Position = Vector2.new(.5,.5), UDim2.fromScale(.5,.5)

circle(splashCenter, 112, 10, 136, pink, .88, 81)
circle(splashCenter, 132, 30, 96, lilac, .90, 81)

local splashFlower = flower(splashCenter, 180, 78, 34, pink, lilac, hex("FFE5BA"))
splashFlower.ZIndex = 83
local splashFlowerScale = create("UIScale", splashFlower, {Scale=.22})
tween(splashFlowerScale, .62, {Scale=1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function pulseRing(delay, targetSize, color)
    task.delay(delay, function()
        if not gui.Parent or not splash.Parent or not splashCenter.Parent then return end
        local ring = box(splashCenter, 180, 78, 30, 30, nil)
        ring.Name = "IntroRing"
        ring.AnchorPoint, ring.ZIndex = Vector2.new(.5,.5), 82
        create("UICorner", ring, {CornerRadius = UDim.new(1,0)})
        local stroke = create("UIStroke", ring, {Color = color, Thickness = 1.6, Transparency = .12})
        tween(ring, .88, {Size = UDim2.fromOffset(targetSize, targetSize)}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        tween(stroke, .88, {Transparency = 1}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        task.delay(.92, function()
            if ring.Parent then ring:Destroy() end
        end)
    end)
end
pulseRing(.06, 300, lilac)
pulseRing(.24, 370, pink)

local titleRow = box(splashCenter, 0, 124, 360, 42, nil)
titleRow.ZIndex = 84
local splashTitleText = "BYSTER HUB"
local letterCell = 27
local titleStartX = (360 - #splashTitleText * letterCell) / 2
for i = 1, #splashTitleText do
    local char = string.sub(splashTitleText, i, i)
    local x = titleStartX + (i - 1) * letterCell
    local letter = label(splashCenter, char, x, 132, letterCell, 42, 30, text, bold, Enum.TextXAlignment.Center)
    letter.Name = "Letter"..i
    letter.ZIndex, letter.TextTransparency = 84, 1
    task.delay(.20 + (i - 1) * .045, function()
        if not gui.Parent or not splash.Parent or not letter.Parent then return end
        tween(letter, .34, {
            TextTransparency = 0,
            Position = UDim2.fromOffset(x, 124),
        }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    end)
end
local splashSubtitle = label(splashCenter, selected.assistant, 20, 170, 320, 20, 13, muted, medium, Enum.TextXAlignment.Center)
splashSubtitle.ZIndex, splashSubtitle.TextTransparency = 85, 1
task.delay(.56, function()
    if not gui.Parent or not splash.Parent or not splashSubtitle.Parent then return end
    tween(splashSubtitle, .42, {TextTransparency = 0}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
end)

local introLine = box(splashCenter, 180, 198, 0, 2, pink, 1)
introLine.AnchorPoint, introLine.ZIndex = Vector2.new(.5,0), 85
gradient(introLine, pink, lilac, 0)
task.delay(.62, function()
    if not gui.Parent or not splash.Parent or not introLine.Parent then return end
    tween(introLine, .5, {Size = UDim2.fromOffset(120, 2)}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
end)

tween(splash, .26, {GroupTransparency = 0}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local windowShown = false
task.delay(1.12, function()
    if not gui.Parent or not shade.Parent then return end
    windowShown = true
    cardRoot.Visible = true
    tween(shade, .45, {BackgroundTransparency = .42}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    tween(splash, .42, {GroupTransparency = 1}, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
    tween(cardRoot, .52, {Position = UDim2.fromScale(.5,.5)}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    tween(entranceScale, .52, {Scale = 1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    tween(window, .48, {GroupTransparency = 0}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    tween(aura, .60, {BackgroundTransparency = .82}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    tween(borderFx, .55, {BackgroundTransparency = .52}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    task.delay(.45, function()
        if splash.Parent then splash:Destroy() end
    end)
end)
local MIN_LAUNCH_SECONDS = 5
local TRACK_WIDTH = 440
local loading = false
local launchState = {
    active = false, done = false, doneAt = 0, doneStart = 0,
    error = false, finished = false, startClock = 0,
    target = 0, shown = 0, lastPercent = -1,
}

local function applyProgress(shown)
    local st = launchState
    shown = math.clamp(shown, 0, 1)
    fill.Size = UDim2.new(shown, 0, 1, 0)
    local pct = math.floor(shown * 100 + .0001)
    if pct > 100 then pct = 100 end
    if pct ~= st.lastPercent then
        st.lastPercent = pct
        launchPercent.Text = string.format("%d%%", pct)
    end
end

local function resetLaunchVisuals()
    launchStatus.TextColor3, launchStatus.TextTransparency = text, 0
    launchDetail.TextColor3, launchDetail.TextTransparency = muted, 0
    launchPercent.TextColor3, launchPercent.TextTransparency = lilac, 0
    fillGradient.Color = ColorSequence.new(pink, lilac)
    glowOuter.BackgroundColor3, glowOuter.BackgroundTransparency = lilac, 1
    glowInner.BackgroundColor3, glowInner.BackgroundTransparency = lilac, 1
    orbitDot.BackgroundColor3 = lilac
    orbitHalo.BackgroundColor3 = pink
    orbitRingStroke.Color = lilac
    launchIconStroke.Color = pink
    launchBgGradient.Color = ColorSequence.new(launchPalette.base[1], launchPalette.base[2])
    launchTileGradient.Color = ColorSequence.new(hex("241A30"), hex("34203C"))
    errorButton.Visible = false
    fill.Size = UDim2.new(0, 0, 1, 0)
    shimmer.Position = UDim2.fromOffset(-64, 0)
    glowOuter.Position = UDim2.fromOffset(-11, -6)
    glowInner.Position = UDim2.fromOffset(-6, -1)
    launchStatus.Text = "Preparing "..selected.name
    launchDetail.Text = "Connecting to the library…"
    launchPercent.Text = "0%"
    launchTitle.Text = selected.title
    launchTitle.TextColor3 = text
end

local function setLaunchStage(target, status, detail)
    local st = launchState
    if st.error or st.finished then return end
    if target and target > st.target then st.target = target end
    if status then smoothText(launchStatus, status) end
    if detail then smoothText(launchDetail, detail) end
end

local function failLaunch(title, reason)
    local st = launchState
    if st.finished then return end
    st.error, st.finished = true, true
    st.target = st.shown
    loading = false
    launchStatus.TextColor3 = danger
    launchDetail.TextColor3 = dangerSoft
    launchPercent.TextColor3 = danger
    fillGradient.Color = ColorSequence.new(hex("FF5670"), hex("FFA3B5"))
    glowOuter.BackgroundColor3, glowInner.BackgroundColor3 = danger, hex("FFC2CC")
    orbitDot.BackgroundColor3, orbitHalo.BackgroundColor3 = danger, danger
    orbitRingStroke.Color = danger
    launchIconStroke.Color = danger
    launchBgGradient.Color = ColorSequence.new(launchPalette.error[1], launchPalette.error[2])
    launchTileGradient.Color = ColorSequence.new(dim(danger,.26), dim(danger,.14))
    smoothText(launchStatus, title or "Could not launch", danger)
    smoothText(launchDetail, reason or "Details in F9 · Close to return", dangerSoft)
    errorButton.Visible = true
    local errorScale = errorButton:FindFirstChildOfClass("UIScale")
    if errorScale then
        errorScale.Scale = .82
        tween(errorScale, .3, {Scale = 1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    end
end

errorButton.Activated:Connect(function()
    local st = launchState
    if not st.error or not launchLayer.Visible or not errorButton.Visible then return end
    loading = true
    errorButton.Visible = false
    tween(launchLayer, .34, {GroupTransparency = 1}, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
    task.delay(.36, function()
        if not gui.Parent then return end
        launchLayer.Visible = false
        launchLayer.GroupTransparency = 1
        st.active, st.error, st.finished, st.done = false, false, false, false
        st.target, st.shown = 0, 0
        loading = false
    end)
end)

local function beginLaunch()
    local st = launchState
    st.active, st.error, st.finished, st.done = true, false, false, false
    st.startClock = os.clock()
    st.target, st.shown = .06, 0
    st.doneAt, st.doneStart, st.lastPercent = 0, 0, -1
    loading = true
    resetLaunchVisuals()
    launchLayer.Visible = true
    launchLayer.GroupTransparency = 1
    fitLaunch()
    tween(launchLayer, .32, {GroupTransparency = 0}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    applyProgress(0)
end

local function markLaunchDone()
    local st = launchState
    if not st.active or st.error or st.finished then return end
    st.done = true
    st.doneAt = os.clock() - st.startClock
    st.doneStart = st.shown
    if st.doneAt >= MIN_LAUNCH_SECONDS then st.target = 1 end
    setLaunchStage(nil, "Launching "..selected.name, "Opening the Byster Hub interface…")
end

local function completeLaunchSuccess()
    local st = launchState
    if st.finished then return end
    st.finished = true
    st.target, st.shown = 1, 1
    applyProgress(1)
    smoothText(launchStatus, "Ready to play", hex("8DECCB"))
    smoothText(launchDetail, selected.name.." is ready · opening the interface…", muted)
    task.delay(.62, function()
        if not gui.Parent then return end
        tween(launchLayer, .42, {GroupTransparency = 1}, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
        task.delay(.44, function()
            if not gui.Parent then return end
            launchLayer.Visible = false
            launchLayer.GroupTransparency = 1
            st.active, st.finished, st.done, st.error = false, false, false, false
            st.target, st.shown = 0, 0
            loading = false
        end)
    end)
end

local function updateLaunch(now, dt)
    local st = launchState
    if not launchLayer.Visible then return end
    launchBgGradient.Rotation = (125 + (now * 6) % 360) % 360
    for _, blob in ipairs(launchBlobs) do
        blob.obj.Position = UDim2.fromScale(
            blob.x + math.sin(now * blob.speed + blob.phase) * .06,
            blob.y + math.cos(now * blob.speed * .8 + blob.phase) * .05)
    end
    for _, star in ipairs(launchStars) do
        local y = (star.y - now * star.speed) % 1
        if y < 0 then y += 1 end
        star.obj.Position = UDim2.fromScale(star.x + math.sin(now * .7 + star.phase) * star.sway, y)
        star.obj.BackgroundTransparency = star.base + .18 * math.sin(now * 2.1 + star.phase)
    end
    orbit.Rotation = (now * 130) % 360

    if not st.error and not st.finished then
        local elapsed = os.clock() - st.startClock
        if st.done then
            if elapsed < MIN_LAUNCH_SECONDS then
                local span = math.max(.2, MIN_LAUNCH_SECONDS - st.doneAt)
                local frac = math.clamp((elapsed - st.doneAt) / span, 0, 1)
                local eased = frac * frac * (3 - 2 * frac)
                local pace = st.doneStart + (1 - st.doneStart) * eased
                st.target = math.max(st.shown, pace)
            else
                st.target = 1
            end
        end
        local speed = st.done and elapsed >= MIN_LAUNCH_SECONDS and 4.2 or (st.done and 2.8 or 4.2)
        local k = 1 - math.exp(-speed * dt)
        st.shown = math.clamp(st.shown + (st.target - st.shown) * k, 0, 1)
        if st.target >= 1 and st.shown > .996 then st.shown = 1 end
        applyProgress(st.shown)
        if st.done and elapsed >= MIN_LAUNCH_SECONDS and st.shown >= .995 then
            completeLaunchSuccess()
        end
    end

    local fillPx = TRACK_WIDTH * st.shown
    shimmer.Position = UDim2.fromOffset(((now * .55) % 1) * (fillPx + 64) - 64, 0)
    fillGradient.Rotation = (now * 24) % 360
    if st.shown > .01 then
        glowOuter.Position = UDim2.fromOffset(fillPx - 11, -6)
        glowInner.Position = UDim2.fromOffset(fillPx - 6, -1)
        if not st.error then
            glowOuter.BackgroundTransparency = .82
            glowInner.BackgroundTransparency = .30
        end
    else
        glowOuter.BackgroundTransparency = 1
        glowInner.BackgroundTransparency = 1
    end
end
local visualClock = 0
local visualConnection
visualConnection = RunService.RenderStepped:Connect(function(dt)
    if not gui.Parent then
        visualConnection:Disconnect()
        return
    end
    visualClock += dt
    if splashFlower and splashFlower.Parent then
        splashFlower.Rotation = (visualClock * 26) % 360
    end
    for _, blob in ipairs(ambientBlobs) do
        blob.obj.Position = UDim2.fromScale(
            blob.x + math.sin(visualClock * blob.speed + blob.phase) * .045,
            blob.y + math.cos(visualClock * blob.speed * .8 + blob.phase) * .035)
    end
    if windowShown then
        floatWrap.Position = UDim2.fromOffset(math.sin(visualClock * .55) * 3.5, math.cos(visualClock * .42) * 2.5)
        auraGradient.Rotation = (35 + visualClock * 7) % 360
        borderGradient.Rotation = (20 + visualClock * 18) % 360
    end
    if launchState.active then
        updateLaunch(visualClock, dt)
    end
end)

action.Activated:Connect(function()
    -- Recheck the live PlaceId on every click against the whole places list;
    -- the displayed card is not authorization.
    local current = entryForPlace(Game.PlaceId)
    if not entry or current ~= entry then
        report("Place not listed · launch denied", hex("FF9A9A"))
        return
    end
    if loading then return end
    beginLaunch()
    report("Fetching script…", pink)

    local compiler = loadstring
    if type(compiler) ~= "function" then
        report("Script execution is unavailable", hex("FFCC88"))
        failLaunch("Could not launch", "Script execution is unavailable · Close to return")
        return
    end
    local candidates = { entry.scriptUrl }
    for _, url in ipairs(entry.fallbackUrls or {}) do candidates[#candidates+1] = url end
    local chunk, lastProblem
    for index, url in ipairs(candidates) do
        if index == 1 then
            setLaunchStage(.40, "Fetching script…", "Downloading "..entry.name.." · current build")
        else
            setLaunchStage(.40, "Trying fallback build…", "Switching to the pinned backup build…")
        end
        report(index == 1 and "Fetching script…" or "Trying fallback build…", pink)
        local fetched, source = pcall(function()
            if index == 1 then
                -- Cache-buster: bypass a stale CDN copy of the main build.
                local busted = url .. (url:find("?") and "&" or "?") .. "_=" .. tostring(os.time())
                local okBust, body = pcall(function() return Game:HttpGet(busted) end)
                if okBust and type(body) == "string" and #body > 0 then return body end
            end
            return Game:HttpGet(url)
        end)
        if entryForPlace(Game.PlaceId) ~= entry then
            report("Place not listed · launch denied", hex("FF9A9A"))
            failLaunch("Launch denied", "Place ID is no longer allowed · Close to return")
            return
        end
        if not fetched or type(source) ~= "string" or #source == 0 then
            lastProblem = lastProblem or "fetch"
            warn("[Byster Loader] "..entry.name.." fetch failed:", url, tostring(source))
        else
            setLaunchStage(.75, "Compiling script…", "Preparing the downloaded build for launch…")
            report("Compiling script…", pink)
            -- Remove the non-Luau banner and duplicated plain-source tail from obfuscated builds.
            -- Clean builds (normal Luau source) pass through untouched; malformed leading
            -- banner lines such as a bare "-" are skipped instead of breaking the compile.
            local banner = "- - - Obfuscator by TryHarder"
            local tries = {}
            local cleaned = source
            if cleaned:sub(1,3) == "\239\187\191" then
                cleaned = cleaned:sub(4)
            end
            local firstLine, rest = cleaned:match("^([^\r\n]*)[\r\n]+(.*)$")
            local isObfBanner, isJunkLine = false, false
            if firstLine then
                isObfBanner = firstLine:sub(1,#banner) == banner
                    or firstLine:match("^%-%s*%-%s*%-%s*Obfuscator") ~= nil
                -- A bare "-" line (mangled banner) is junk, not an obfuscated layout.
                isJunkLine = isObfBanner or firstLine:match("^%-+%s*$") ~= nil
            end
            if isObfBanner then
                -- Obfuscated layout: banner + payload + duplicated plain-source tail.
                local duplicate = rest:find("\nlocal Players = game:GetService(\"Players\")",1,true)
                if duplicate then
                    tries[#tries+1] = rest:sub(1,duplicate-1)
                end
                tries[#tries+1] = rest
            elseif isJunkLine then
                -- Clean source with a broken banner line: drop only that line.
                tries[#tries+1] = rest
                if cleaned ~= source then tries[#tries+1] = source end
            else
                tries[1] = cleaned
                if cleaned ~= source then tries[#tries+1] = source end
            end

            local compiled, result, compileErr
            for _, candidate in ipairs(tries) do
                compiled, result, compileErr = pcall(compiler,candidate,entry.chunkName)
                if compiled and type(result) == "function" then
                    break
                end
            end
            if compiled and type(result) == "function" then
                chunk = result
                if index > 1 then warn("[Byster Loader] "..entry.name.." using fallback build:", url) end
                break
            end
            lastProblem = "compile"
            -- loadstring returns nil + message on a compile error; pcall errors go in result.
            warn("[Byster Loader] "..entry.name.." compile failed:", url, tostring(compiled and compileErr or result))
        end
    end
    if not chunk then
        report(lastProblem == "compile" and "Could not compile the script" or "Could not fetch the script", hex("FF9A9A"))
        failLaunch("Could not launch "..entry.name,
            lastProblem == "compile" and "Compile failed · details in F9 · Close to return"
            or "Fetch failed · details in F9 · Close to return")
        return
    end
    if entryForPlace(Game.PlaceId) ~= entry then
        report("Place not listed · launch denied", hex("FF9A9A"))
        failLaunch("Launch denied", "Place ID is no longer allowed · Close to return")
        return
    end
    setLaunchStage(.92, "Launching "..entry.name, entry.startingText or "Starting the script…")
    report("Launching "..entry.name.."…", pink)
    local ran, err = pcall(chunk)
    if not ran then
        warn("[Byster Loader] "..entry.name..":", err)
        report("Launch failed · details in F9", hex("FF9A9A"))
        failLaunch("Could not launch "..entry.name, "Runtime error · details in F9 · Close to return")
        return
    end
    report(entry.name.." launched", hex("8DECCB"))
    markLaunchDone()
end)
