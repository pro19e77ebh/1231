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
    esp = true,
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
    silent = true, fovPx = 200, showFov = true, wallCheck = true, teamCheck = true,
    includeNPCs = false, raySpoof = true, indicator = true,
    targetPart = "Auto", hitChance = 100, headChance = 100, torsoChance = 100,
    rootChance = 100, maxDistance = 900, targetSCPs = false,
    autoReload = false,
    -- visuals
    esp = true, boxes = true, tracers = true, team = true, flower = true,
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
    hudEnabled = true, hudWatermark = true, hudArrayList = true, hudKeybinds = true,
    hudKillFeed = true, hudTargetHUD = true, hudKeystrokes = true,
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
    local hit = workspace:Raycast(camPos, dir * (dist + 3), params)
    if hit and hit.Instance then
        local inst = hit.Instance
        if inst == part or inst:IsDescendantOf(target.character) then
            aimPos = hit.Position
            hitPart = inst
        end
    end
    target.aimPos = aimPos
    target.hitPart = hitPart
    return { origin = camPos, dir = dir, part = hitPart, pos = aimPos }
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
    espAccum += dt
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
                    spoofHits += 1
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
                lockedGameWrites += 1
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
    diagGeneration += 1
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
    diagGeneration += 1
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
        if low:find("current", 1, true) then score += 50 end
        if low:find("ammo", 1, true) then score += 35 end
        if low:find("clip", 1, true) or low:find("mag", 1, true) then score += 30 end
        if low:find("bullet", 1, true) or low:find("round", 1, true) then score += 20 end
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
                if name:find("ammo", 1, true) then score += 60 end
                if name:find("clip", 1, true) or name:find("mag", 1, true) then score += 50 end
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
    teleportId += 1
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
            labels ..= "|" .. string.lower(object.ActionText or "") .. "|" .. string.lower(object.ObjectText or "")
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
            if flyInput.forward then movement += cf.LookVector end
            if flyInput.backward then movement -= cf.LookVector end
            if flyInput.right then movement += cf.RightVector end
            if flyInput.left then movement -= cf.RightVector end
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) or flyInput.up then movement += Vector3.new(0, 1, 0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
            or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or flyInput.down then
            movement -= Vector3.new(0, 1, 0)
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
    flyGeneration += 1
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
        flyGeneration += 1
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
            frame.index += 1
            local item = frame.items[frame.index]
            if not item then
                stack[#stack] = nil
            elseif item.Parent and item:IsDescendantOf(root) then
                count += 1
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
        scanVersion += 1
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
        scanVersion += 1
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
        scanVersion += 1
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
local function SetupExtraFx()
    local running = true
    local ownedFx = setmetatable({}, {__mode="k"})
    local Debris = game:GetService("Debris")
    local KillEffectsModule, killModuleLoading
    local function loadKillEffectsModule()
        if KillEffectsModule or killModuleLoading or not running then return end
        killModuleLoading = true
        task.spawn(function()
            local ok, result = pcall(function() return require(ReplicatedStorage.ClientHandlers.KillEffects) end)
            if running and ok then KillEffectsModule = result end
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
    local function PlayKillEffectSafe(targetChar, isDeath)
        if not targetChar then return end
        if not SelectedKillEffect then return end
        if not PlayEffectOnDeath then return end
        if isDeath then
            if DeathFxGuard.kill[targetChar] then return end
            DeathFxGuard.kill[targetChar] = true
        end
        local hrp = targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChildWhichIsA("BasePart")
        if not hrp then return end
        if KillEffectsModule and SelectedKillEffect then
            pcall(function()
                if KillEffectsModule[SelectedKillEffect] then
                    KillEffectsModule[SelectedKillEffect](targetChar, hrp)
                elseif KillEffectsModule.Bundles and KillEffectsModule.Bundles[SelectedKillEffect] then
                    KillEffectsModule.Bundles[SelectedKillEffect](targetChar)
                elseif KillEffectsModule.LegacyKillEffects and KillEffectsModule.LegacyKillEffects[SelectedKillEffect] then
                    KillEffectsModule.LegacyKillEffects[SelectedKillEffect](targetChar)
                end
            end)
        end
        task.spawn(function()
            if not running or stopped then return end
            local pos = hrp.Position
            local fxFolder = Instance.new("Folder")
            fxFolder.Name = "BysterExtraKillFX"
            fxFolder.Parent = workspace
            local effectSphere = Instance.new("Part")
            effectSphere.Shape = Enum.PartType.Ball
            effectSphere.Size = Vector3.new(2, 2, 2)
            effectSphere.CFrame = CFrame.new(pos)
            effectSphere.Anchored = true
            effectSphere.CanCollide = false
            effectSphere.Material = Enum.Material.Neon
            effectSphere.Transparency = 0.2
            local sel = tostring(SelectedKillEffect or ""):lower()
            local fxColor = Color3.fromRGB(255, 60, 60)
            local tex = "11365689070"
            if sel:find("black") or sel:find("void") or sel:find("abyss") then
                fxColor = Color3.fromRGB(15, 0, 30)
                tex = "120733349948660"
            elseif sel:find("ice") or sel:find("frost") then
                fxColor = Color3.fromRGB(120, 240, 255)
                tex = "82867666729617"
            elseif sel:find("gold") or sel:find("holy") or sel:find("halo") then
                fxColor = Color3.fromRGB(255, 225, 60)
                tex = "5366671365"
            elseif sel:find("sakura") or sel:find("blossom") then
                fxColor = Color3.fromRGB(255, 140, 200)
                tex = "78525344606616"
            elseif sel:find("matrix") or sel:find("glitch") then
                fxColor = Color3.fromRGB(30, 255, 80)
                tex = "91428889211539"
            elseif sel:find("lightning") or sel:find("thunder") then
                fxColor = Color3.fromRGB(0, 220, 255)
                tex = "11365689070"
            elseif sel:find("fire") or sel:find("hell") or sel:find("nova") then
                fxColor = Color3.fromRGB(255, 90, 0)
                tex = "112819328805705"
            end
            effectSphere.Color = fxColor
            effectSphere.Parent = fxFolder
            local emitter = Instance.new("ParticleEmitter")
            emitter.Texture = "rbxassetid://" .. tex
            emitter.Color = ColorSequence.new(fxColor, Color3.fromRGB(255, 255, 255))
            emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(0.5, 3.5), NumberSequenceKeypoint.new(1, 0)})
            emitter.LightEmission = 1
            emitter.LightInfluence = 0
            emitter.Speed = NumberRange.new(5, 15)
            emitter.SpreadAngle = Vector2.new(180, 180)
            emitter.Lifetime = NumberRange.new(0.8, 1.4)
            emitter.Rate = 0
            emitter.Parent = effectSphere
            emitter:Emit(45)
            local shockwave = Instance.new("Part")
            shockwave.Shape = Enum.PartType.Cylinder
            shockwave.Size = Vector3.new(0.4, 2, 2)
            shockwave.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
            shockwave.Anchored = true
            shockwave.CanCollide = false
            shockwave.Material = Enum.Material.Neon
            shockwave.Color = fxColor
            shockwave.Transparency = 0.3
            shockwave.Parent = fxFolder
            local s = Instance.new("Sound")
            s.SoundId = "rbxassetid://138186576"
            s.Volume = 1
            s.Parent = effectSphere
            pcall(function() s:Play() end)
            local tweenService = game:GetService("TweenService")
            pcall(function()
                tweenService:Create(effectSphere, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = Vector3.new(18, 18, 18),
                    Transparency = 1
                }):Play()
                tweenService:Create(shockwave, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = Vector3.new(0.2, 26, 26),
                    Transparency = 1
                }):Play()
            end)
            task.delay(1.5, function()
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
        c4Generation += 1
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
        c4Generation += 1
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
        PlayEffectOnDeath = SelectedKillEffect ~= nil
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
        if SelectedKillEffect and LP.Character then PlayKillEffectSafe(LP.Character, false) end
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
	MenuKey = Enum.KeyCode.RightShift,
	UID = "1",
	ClientName = "BysterHub",
	GradientSpeed = 1.6,
	AnimateGradients = true,
	MasterEnabled = true,
	ThemeIndex = 1,
	Motion = true,
	Widgets = {
		Watermark = true,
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
		if not entry.closing then total += 19 end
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
			activeOrderTop -= 1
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
	killRowOrder += 1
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
addToggle("Watermark", Config.Widgets.Watermark, "hudWatermark", function(v)
	Config.Widgets.Watermark = v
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
	uidGen += 1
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

-- RightShift toggles the settings panel; widgets can be dragged in that mode.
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
		gradientElapsed += dt * Config.GradientSpeed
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
	renderedHp += (targetHp - renderedHp) * (1 - math.exp(-dt * speed))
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
	Config.Widgets.Watermark = st.hudWatermark ~= false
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
        count += 1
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
    shotsWithTarget += 1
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
                guardBlocks += 1
                queueLog("KICK", "blocked client Kick(" .. msg .. ")", true)
                return nil
            end
            if method == "Destroy" and self == LP then
                guardBlocks += 1
                queueLog("GUARD", "blocked LocalPlayer:Destroy()", true)
                return nil
            end
            if method == "ClearAllChildren" then
                local g = guardRefs
                if self == g.ws or self == g.rs or self == g.sg or self == g.sp
                    or self == g.pg or self == g.ps or self == g.lr then
                    guardBlocks += 1
                    queueLog("GUARD", "blocked ClearAllChildren wipe", true)
                    return nil
                end
            end
            if self == guardRefs.lr and (method == "InvokeServer" or method == "FireServer") then
                local code = ...
                if type(code) == "number" and (code == 0 or code == 1 or code == 2
                    or code == 3 or code == 11 or code == 17) then
                    guardBlocks += 1
                    queueLog("GUARD", "blocked LoadstringRemote:" .. method
                        .. "(" .. tostring(code) .. ") report", true)
                    return nil
                end
            end
            if method == "FireServer" and guardRefs.interact and self == guardRefs.interact then
                local first = ...
                if type(first) == "number" and first == -11 then
                    guardBlocks += 1
                    queueLog("GUARD", "blocked Interact:FireServer(-11) clear+kick sequence", true)
                    return nil
                end
            end
            if spoofRay and enabled and self == camRef
                and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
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
                    gunPayloads += 1
                    local target = currentTarget
                    if target and target.pos then
                        redirected += 1
                        local aimPos = target.aimPos or target.pos
                        local part = target.hitPart or target.head
                        local args = table.pack(...)
                        args[payloadIndex] = rewritePayload(payload, aimPos)
                        local partName = "kept"
                        if payloadIndex == 1 and args.n >= 3 and typeofFn(args[3]) == "Instance" and part then
                            args[3] = part
                            partName = tostring(part.Name)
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
        spoofRay = nil
        camRef = nil
        updateIndicator(nil)
        return
    end
    if config.includeNPCs and os.clock() - npcCacheAt >= 1 then
        npcCacheAt = os.clock()
        pcall(refreshNPCs)
    end
    local ok, target = pcall(findTarget)
    currentTarget = ok and target or nil
    if currentTarget then
        local okRay, ray = pcall(computeAimRay, currentTarget)
        if okRay and ray and config.raySpoof ~= false then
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
    for _ in pairs(espEntries) do count += 1 end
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
    diagGeneration += 1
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

;(function()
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

-- accepts a bare numeric asset ID, a catalog URL or asset URL and returns the ID string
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
        or lower:match("/game-pass/(%d+)")
        or lower:match("/gear/(%d+)")
        or lower:match("/bundles/(%d+)")
        or lower:match("[?&]id=(%d+)")
        or lower:match("/(%d+)")
    if id and #id >= 1 and #id <= 20 then return id end
    return nil
end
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
-- option lists (static: features are stubbed)
--==============================================================
local OPT = {
    targetPartList = F.targetPartList,
    weaponSkinList = F.weaponSkinList,
    skinMaterialList = F.skinMaterialList,
    tintList = F.tintList,
    autoBuyList = F.autoBuyList,
    hudThemeList = HUD.themeList,
    cageList = C.cageList,
    crateList = C.crateList,
    bagList = C.bagList,
    backList = C.backList,
    killFxList = C.killFxList,
    c4FxList = C.c4FxList,
    auraList = { "starlight", "heavenly", "ribbon", "sakura", "angel", "wind", "flow", "star", "spark", "smoke", "orbit", "starfall", "snowfall", "firestorm", "halo", "shockwave", "flash", "sparkle", "fumes", "ember", "pulse" },
    auraColorList = { "White", "Red", "Orange", "Yellow", "Green", "Cyan", "Blue", "Purple", "Pink", "Gold", "Violet" },
    bgEffectList = { "Gradient", "Stars", "Particles", "None" },
    screenFxList = { "None", "Snow", "Rain", "Sakura", "Stars", "Fireflies", "Embers", "Matrix", "Nebula", "Aurora" },
    densityList = { "Compact", "Normal", "Spacious" },
}
OPT.aimKeyList = { "Right Mouse", "Left Mouse", "Always" }
local TELEPORT_LOCATIONS = F.teleportLocations or {}
local TELEPORT_SCPS = F.teleportSCPs or {}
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
        { id = 1, name = "Combat",    icon = "combat",   section = 1 },
        { id = 2, name = "Movement",  icon = "movement", section = 1 },
        { id = 3, name = "Render",    icon = "render",   section = 1 },
        { id = 4, name = "Player",    icon = "player",   section = 1 },
        { id = 5, name = "Teleport",  icon = "teleport", section = 1 },
        { id = 6, name = "Extra",     icon = "extra",    section = 1 },
        { id = 7, name = "HUD",       icon = "hud",      section = 2 },
        { id = 8, name = "Style",     icon = "style",    section = 2 },
        { id = 9, name = "Settings",  icon = "settings", section = 2 },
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
        local old = parent:FindFirstChild("BysterSCP")
        if old then pcall(function() old:Destroy() end) end

        menuGui = new("ScreenGui", parent, {
            Name = "BysterSCP", ResetOnSpawn = false, IgnoreGuiInset = true,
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
        local brandTitle = label(brand, "BysterHub", 84, 18, SIDEBAR - 90, 26, 21, "ink", true)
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
    CameraFov.start()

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
    -- feature definitions (working, restored from scpp.txt)
    --========================================================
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

    local aimControls = {
        { type = "toggle", key = "silent", label = "Silent aim" },
        { type = "toggle", key = "showFov", label = "Show FOV circle" },
        { type = "slider", key = "fovPx", label = "Aim FOV", low = 20, high = 800, step = 10, unit = " px" },
        { type = "slider", key = "maxDistance", label = "Max distance", low = 50, high = 2000, step = 25, unit = " st" },
        { type = "cycle", key = "targetPart", label = "Target part", opts = OPT.targetPartList },
        { type = "slider", key = "hitChance", label = "Hit chance", low = 0, high = 100, step = 5, unit = "%" },
        { type = "slider", key = "headChance", label = "Head chance", low = 0, high = 100, step = 5, unit = "%" },
        { type = "slider", key = "torsoChance", label = "Torso chance", low = 0, high = 100, step = 5, unit = "%" },
        { type = "slider", key = "rootChance", label = "Root chance", low = 0, high = 100, step = 5, unit = "%" },
        { type = "toggle", key = "wallCheck", label = "Wall check" },
        { type = "toggle", key = "teamCheck", label = "Ignore teammates" },
        { type = "toggle", key = "includeNPCs", label = "Include NPCs" },
        { type = "toggle", key = "targetSCPs", label = "Target SCPs" },
        { type = "toggle", key = "raySpoof", label = "Camera ray spoof" },
        { type = "toggle", key = "indicator", label = "Target marker" },
        { type = "toggle", key = "autoReload", label = "Auto reload" },
    }
    local espControls = {
        { type = "toggle", key = "esp", label = "Sakura ESP" },
        { type = "toggle", key = "boxes", label = "Boxes" },
        { type = "toggle", key = "tracers", label = "Tracers" },
        { type = "toggle", key = "team", label = "Team label" },
        { type = "toggle", key = "flower", label = "Sakura flower" },
        { type = "toggle", key = "espTeamCheck", label = "Only enemies" },
        { type = "toggle", key = "chams", label = "Chams" },
        { type = "toggle", key = "chamsWalls", label = "Chams through walls" },
        { type = "slider", key = "espMaxDistance", label = "ESP max distance", low = 100, high = 2000, step = 50, unit = " st" },
        { type = "slider", key = "espSpin", label = "Sakura spin", low = 0, high = 360, step = 15, unit = " deg/s" },
    }
    local worldControls = {
        { type = "toggle", key = "fullbright", label = "Fullbright" },
        { type = "toggle", key = "noFog", label = "No fog" },
        { type = "slider", key = "camFov", label = "Camera FOV", low = 40, high = 120, step = 1, unit = "°" },
    }
    local flingControls = {
        { type = "slider", key = "flingPower", label = "Fling power", low = 100, high = 600, step = 25 },
        { type = "slider", key = "flingRadius", label = "Fling radius", low = 1, high = 30, step = 1, unit = " st" },
    }
    local weaponControls = {
        { type = "toggle", key = "weaponSkin", label = "Weapon skins" },
        { type = "cycle", key = "weaponSkinName", label = "Texture", opts = OPT.weaponSkinList },
        { type = "cycle", key = "weaponMaterial", label = "Material", opts = OPT.skinMaterialList },
        { type = "toggle", key = "weaponTintOn", label = "Tint" },
        { type = "cycle", key = "weaponTint", label = "Color", opts = OPT.tintList },
        { type = "toggle", key = "weaponRainbow", label = "Rainbow" },
        { type = "slider", key = "weaponRainbowSpeed", label = "Rainbow speed", low = 0.1, high = 5, step = 0.1, unit = "x" },
    }

    -- Combat (1)
    addDef({ cat = 1, title = "Silent Aim", icon = "combat", key = "silent", controls = aimControls,
        keywords = "aim headshot fov hit chance target",
        subFn = function()
            return string.format("FOV %d px · %s", math.floor(tonumber(state.fovPx) or 200), tostring(state.targetPart or "Auto"))
        end })
    addDef({ cat = 1, title = "Auto Reload", icon = "movement", key = "autoReload", keywords = "weapon ammo reload",
        info = "Automatically reloads the current weapon when the magazine is empty." })
    addDef({ cat = 1, title = "Fling", icon = "extra", key = "fling", controls = flingControls,
        keywords = "fling launch push", info = "Launches nearby players away from you." })
    addDef({ cat = 1, title = "Fling V2", icon = "extra", key = "flingV2", controls = flingControls,
        keywords = "fling orbit aura", info = "Spins nearby players around you with a configurable radius and power." })
    addDef({ cat = 1, title = "Speedhack", icon = "movement", key = "speedHack",
        controls = {
            { type = "toggle", key = "speedHack", label = "Enabled" },
            { type = "slider", key = "speedMult", label = "Speed multiplier", low = 10, high = 20, step = 1, unit = "x" },
            { type = "toggle", key = "antiSlowdown", label = "Anti-slowdown" },
        },
        keywords = "speed hack walkspeed multiplier",
        subFn = function() return string.format("%dx · bypass engine", math.floor(tonumber(state.speedMult) or 15)) end })
    addDef({ cat = 1, title = "Anti-Slowdown", icon = "movement", key = "antiSlowdown", keywords = "slow speed" })
    addDef({ cat = 1, title = "Auto Buy", icon = "extra", key = "autoBuy",
        controls = {
            { type = "toggle", key = "autoBuy", label = "Enabled" },
            { type = "cycle", key = "autoBuyItem", label = "Item", opts = OPT.autoBuyList },
        },
        keywords = "shop buy item weapon", subFn = function() return "Item: " .. tostring(state.autoBuyItem or "M9") end })
    addDef({ cat = 1, title = "Auto Hatch", icon = "extra", key = "autoHatch", keywords = "hatch vent egg" })
    addDef({ cat = 1, title = "Interact Hack", icon = "extra", key = "interactHack", keywords = "c4 generators interact" })
    addDef({ cat = 1, title = "Interact Prompts", icon = "extra", key = "interactPrompt", keywords = "prompt interact" })

    -- Movement (2)
    addDef({ cat = 2, title = "Walkspeed Bypass", icon = "movement", key = "speedOn",
        controls = {
            { type = "toggle", key = "speedOn", label = "Enabled" },
            { type = "slider", key = "speed", label = "Walkspeed", low = MIN_SPEED, high = MAX_SPEED, step = 1, unit = " st/s" },
            { type = "toggle", key = "spoof", label = "Spoof humanoid" },
            { type = "button", label = "Calibrate", action = function()
                if diagRunning then cancelSpeedDiag() else api.speedDiag() end
            end },
            { type = "button", label = "Reset movement", action = function()
                cancelSpeedDiag()
                if not speedEngaged then captureBaseline() end
                restoreSpeed()
                local baseSpeed = math.clamp(math.floor(realBaseline + 0.5), MIN_SPEED, walkCap)
                state.speedOn, state.noclip = false, false
                state.speed = baseSpeed
                speedEngaged = false
                lastUiSpeed = baseSpeed
            end },
        },
        keywords = "speed walkspeed bypass spoof",
        subFn = function() return string.format("%d st/s · %s", math.floor(tonumber(state.speed) or 44), state.speedOn and "ON" or "OFF") end })
    addDef({ cat = 2, title = "Noclip", icon = "movement", key = "noclip", keywords = "clip wall ghost" })
    addDef({ cat = 2, title = "Fly", icon = "movement", key = "fly",
        controls = {
            { type = "toggle", key = "fly", label = "Enabled" },
            { type = "slider", key = "flySpeed", label = "Fly speed", low = 5, high = 100, step = 5 },
        },
        keywords = "fly flight hover",
        info = "WASD / camera to move, Space to rise, Ctrl or Shift to descend." })
    addDef({ cat = 2, title = "Anti AFK", icon = "player", key = "antiAfk", keywords = "afk idle kick" })
    addDef({ cat = 2, title = "Humanoid Spoof", icon = "player", key = "spoof", keywords = "spoof walkspeed humanoid" })

    -- Render (3)
    addDef({ cat = 3, title = "Sakura ESP", icon = "render", key = "esp", controls = espControls,
        keywords = "esp box boxes tracer flower sakura chams",
        subFn = function()
            local parts = {}
            if state.boxes then parts[#parts + 1] = "boxes" end
            if state.tracers then parts[#parts + 1] = "tracers" end
            if state.flower then parts[#parts + 1] = "flower" end
            return #parts > 0 and table.concat(parts, " · ") or "ESP overlay"
        end })
    addDef({ cat = 3, title = "ESP Boxes", icon = "render", key = "boxes", keywords = "esp box" })
    addDef({ cat = 3, title = "Tracers", icon = "render", key = "tracers", keywords = "esp line tracer" })
    addDef({ cat = 3, title = "Team Labels", icon = "render", key = "team", keywords = "esp team name" })
    addDef({ cat = 3, title = "Sakura Flower", icon = "style", key = "flower", keywords = "esp flower sakura" })
    addDef({ cat = 3, title = "Chams", icon = "render", key = "chams",
        controls = {
            { type = "toggle", key = "chams", label = "Enabled" },
            { type = "toggle", key = "chamsWalls", label = "Through walls" },
        },
        keywords = "chams highlight walls" })
    addDef({ cat = 3, title = "Chams Walls", icon = "render", key = "chamsWalls", keywords = "chams walls" })
    addDef({ cat = 3, title = "Fullbright", icon = "render", key = "fullbright", controls = worldControls, keywords = "light bright night" })
    addDef({ cat = 3, title = "No Fog", icon = "render", key = "noFog", controls = worldControls, keywords = "fog weather" })
    addDef({ cat = 3, title = "Camera FOV", icon = "render", cycle = "camFov", opts = { 60, 70, 80, 90, 100, 110, 120 },
        controls = worldControls, keywords = "camera fov view",
        subFn = function() return tostring(state.camFov or 70) .. "°" end })
    addDef({ cat = 3, title = "SCP ESP", icon = "render", key = "scpEsp",
        controls = {
            { type = "toggle", key = "scpEsp", label = "Enabled" },
            { type = "toggle", key = "scpEspNames", label = "SCP name tags" },
        },
        keywords = "scp esp" })
    addDef({ cat = 3, title = "SCP Names", icon = "render", key = "scpEspNames", keywords = "scp names esp" })
    addDef({ cat = 3, title = "Weapon Skins", icon = "style", key = "weaponSkin", controls = weaponControls,
        keywords = "weapon skin texture material tint rainbow",
        subFn = function() return tostring(state.weaponSkinName or "Obsidian") .. " · " .. tostring(state.weaponMaterial or "Default") end })

    -- Player (4)
    addDef({ cat = 4, title = "Walkspeed Bypass", icon = "movement", key = "speedOn",
        controls = {
            { type = "toggle", key = "speedOn", label = "Enabled" },
            { type = "slider", key = "speed", label = "Walkspeed", low = MIN_SPEED, high = MAX_SPEED, step = 1, unit = " st/s" },
            { type = "toggle", key = "spoof", label = "Spoof humanoid" },
        },
        keywords = "speed walkspeed player",
        subFn = function() return string.format("%d st/s", math.floor(tonumber(state.speed) or 44)) end })
    addDef({ cat = 4, title = "Noclip", icon = "movement", key = "noclip", keywords = "clip wall player" })
    addDef({ cat = 4, title = "Fly", icon = "movement", key = "fly",
        controls = {
            { type = "toggle", key = "fly", label = "Enabled" },
            { type = "slider", key = "flySpeed", label = "Fly speed", low = 5, high = 100, step = 5 },
        },
        keywords = "fly flight player" })
    addDef({ cat = 4, title = "Anti AFK", icon = "player", key = "antiAfk", keywords = "afk player" })
    addDef({ cat = 4, title = "Humanoid Spoof", icon = "player", key = "spoof", keywords = "spoof humanoid player" })
    addDef({ cat = 4, title = "Reset Movement", icon = "movement", action = function()
        cancelSpeedDiag()
        if not speedEngaged then captureBaseline() end
        restoreSpeed()
        local baseSpeed = math.clamp(math.floor(realBaseline + 0.5), MIN_SPEED, walkCap)
        state.speedOn, state.noclip, state.fly = false, false, false
        state.speed = baseSpeed
        speedEngaged = false
        lastUiSpeed = baseSpeed
    end, keywords = "reset movement speed" })

    -- Teleport (5)
    for _, tp in ipairs(TELEPORT_LOCATIONS) do
        addDef({ cat = 5, title = tp[1], icon = "teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end,
            keywords = "teleport location " .. string.lower(tp[1]), sub = "Click to teleport",
            controls = { { type = "info", label = "Teleport to " .. tp[1] },
                { type = "button", label = "Teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end } } })
    end
    for _, tp in ipairs(TELEPORT_SCPS) do
        addDef({ cat = 5, title = tp[1], icon = "teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end,
            keywords = "teleport scp chamber " .. string.lower(tp[1]), sub = "SCP chamber",
            controls = { { type = "info", label = "Teleport to " .. tp[1] },
                { type = "button", label = "Teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end } } })
    end

    -- Extra (6)
    addDef({ cat = 6, title = "SCP ESP", icon = "render", key = "scpEsp", keywords = "scp esp extra" })
    addDef({ cat = 6, title = "Anti NameTag", icon = "player", key = "antiNameTag", keywords = "name tag nametag extra" })
    addDef({ cat = 6, title = "Fall Reducer", icon = "movement", key = "fallReducer", keywords = "fall damage extra" })
    addDef({ cat = 6, title = "Auto Buy", icon = "extra", key = "autoBuy",
        controls = {
            { type = "toggle", key = "autoBuy", label = "Enabled" },
            { type = "cycle", key = "autoBuyItem", label = "Item", opts = OPT.autoBuyList },
        },
        keywords = "buy item shop extra" })
    addDef({ cat = 6, title = "Auto Hatch", icon = "extra", key = "autoHatch", keywords = "hatch extra" })
    addDef({ cat = 6, title = "Interact Hack", icon = "extra", key = "interactHack", keywords = "interact c4 extra" })
    addDef({ cat = 6, title = "Interact Prompts", icon = "extra", key = "interactPrompt", keywords = "prompt interact extra" })
    addDef({ cat = 6, title = "Weapon Tint", icon = "style", key = "weaponTintOn", controls = weaponControls, keywords = "weapon tint color extra" })
    addDef({ cat = 6, title = "Rainbow Weapon", icon = "style", key = "weaponRainbow", controls = weaponControls, keywords = "weapon rainbow extra" })

    -- HUD (7)
    addDef({ cat = 7, title = "HUD Overlay", icon = "hud", key = "hudEnabled", keywords = "hud overlay widgets" })
    addDef({ cat = 7, title = "Watermark", icon = "hud", key = "hudWatermark", keywords = "hud watermark" })
    addDef({ cat = 7, title = "ArrayList", icon = "hud", key = "hudArrayList", keywords = "hud arraylist active modules" })
    addDef({ cat = 7, title = "Keybinds Card", icon = "hud", key = "hudKeybinds", keywords = "hud keybinds" })
    addDef({ cat = 7, title = "Kill Feed", icon = "hud", key = "hudKillFeed", info = "Shows only kills made by you in the last 30 seconds.", keywords = "hud kill feed" })
    addDef({ cat = 7, title = "Target HUD", icon = "hud", key = "hudTargetHUD", keywords = "hud target health" })
    addDef({ cat = 7, title = "Keystrokes", icon = "hud", key = "hudKeystrokes", keywords = "hud keys keyboard" })
    addDef({ cat = 7, title = "Animate Gradients", icon = "hud", key = "hudAnimate", keywords = "hud animate gradient" })
    addDef({ cat = 7, title = "HUD Theme", icon = "hud", cycle = "hudTheme", opts = OPT.hudThemeList, keywords = "hud theme color" })
    addDef({ cat = 7, title = "Reset Widgets", icon = "hud", action = function() HUD.resetPositions() end, keywords = "hud reset positions widgets" })

    -- Style (8)
    addDef({ cat = 8, title = "SCP-173 Cage", icon = "style", cycle = "cageSkin", opts = OPT.cageList, keywords = "skin cage 173 object style" })
    addDef({ cat = 8, title = "SCP Crate", icon = "style", cycle = "crateSkin", opts = OPT.crateList, keywords = "skin crate object style" })
    addDef({ cat = 8, title = "SCP-096 Bag", icon = "style", cycle = "bagSkin", opts = OPT.bagList, keywords = "skin bag 096 style" })
    addDef({ cat = 8, title = "Back Item", icon = "style", cycle = "backItem", opts = OPT.backList,
        controls = {
            { type = "cycle", key = "backItem", label = "Item", opts = OPT.backList },
            { type = "toggle", key = "backHideHair", label = "Hide hair" },
            { type = "toggle", key = "backHideClothes", label = "Hide clothes" },
            { type = "button", label = "Rotate back", action = function() C.rotateBack() end },
            { type = "button", label = "Clear back", action = function()
                C.clearBack()
                state.backItem, state.backHideHair, state.backHideClothes = "None", false, false
            end },
        }, keywords = "back accessory style" })
    addDef({ cat = 8, title = "Hide Hair", icon = "style", key = "backHideHair", keywords = "back hair style" })
    addDef({ cat = 8, title = "Hide Clothes", icon = "style", key = "backHideClothes", keywords = "back clothes style" })
    addDef({ cat = 8, title = "Custom Back", icon = "style", keywords = "custom back asset id style url link",
        info = "Wear any Roblox catalog asset on your back. Enter an asset ID or paste a catalog link; fields are stubbed UI preview only.",
        subFn = function()
            if (tonumber(state.customBackId) ~= nil) or tostring(state.customBackId or "") ~= "" then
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
                    C.wearCustom(id, false)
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
                C.clearBack()
                showToast("Back item removed")
            end },
        } })
    addDef({ cat = 8, title = "Kill Effects", icon = "style", key = "killFxMaster",
        controls = {
            { type = "toggle", key = "killFxMaster", label = "Enabled" },
            { type = "cycle", key = "killEffect", label = "Kill effect", opts = OPT.killFxList },
            { type = "toggle", key = "killFxSelf", label = "On self" },
            { type = "toggle", key = "killFxOthers", label = "On others" },
            { type = "button", label = "Test kill effect", action = function() C.testKill() end },
        }, keywords = "kill effect fx death style" })
    addDef({ cat = 8, title = "Kill Effect", icon = "style", cycle = "killEffect", opts = OPT.killFxList, keywords = "kill effect style" })
    addDef({ cat = 8, title = "FX On Self", icon = "style", key = "killFxSelf", keywords = "kill fx self style" })
    addDef({ cat = 8, title = "FX On Others", icon = "style", key = "killFxOthers", keywords = "kill fx others style" })
    addDef({ cat = 8, title = "C4 Effects", icon = "style", cycle = "c4Effect", opts = OPT.c4FxList,
        controls = {
            { type = "cycle", key = "c4Effect", label = "C4 effect", opts = OPT.c4FxList },
            { type = "toggle", key = "c4OnDeath", label = "Own death" },
            { type = "button", label = "Test C4 effect", action = function() C.testC4() end },
        }, keywords = "c4 explosion effect style" })
    addDef({ cat = 8, title = "C4 On Death", icon = "style", key = "c4OnDeath", keywords = "c4 death style" })
    addDef({ cat = 8, title = "Particle Aura", icon = "style", key = "auraEnabled",
        info = "Animated particle aura attached to your character. Pick a style and color; the aura renders in-game while enabled.",
        controls = {
            { type = "toggle", key = "auraEnabled", label = "Enabled" },
            { type = "cycle", key = "auraParticle", label = "Particle", opts = OPT.auraList },
            { type = "cycle", key = "auraColor", label = "Color", opts = OPT.auraColorList },
        }, keywords = "aura particle effect style",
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
            end } } })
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
        ["No Recoil"] = "Steady your aim",
        ["Auto Reload"] = "Reloads when empty",
        ["Fling"] = "Push nearby players",
        ["Fling V2"] = "Orbit nearby players",
        ["Anti-Slowdown"] = "Bypass slowdowns",
        ["Auto Hatch"] = "Opens vents for you",
        ["Interact Hack"] = "Instant interactions",
        ["Interact Prompts"] = "Auto-accept prompts",
        ["Noclip"] = "Walk through walls",
        ["Fly"] = "Free flight movement",
        ["Anti AFK"] = "Stay active in game",
        ["Humanoid Spoof"] = "Hide stat changes",
        ["ESP Boxes"] = "Boxes on targets",
        ["Tracers"] = "Lines to targets",
        ["Team Labels"] = "Names above players",
        ["Sakura Flower"] = "Petal target mark",
        ["Chams"] = "Highlight models",
        ["Chams Walls"] = "See through walls",
        ["Fullbright"] = "Brighten the world",
        ["No Fog"] = "Clear distance fog",
        ["SCP ESP"] = "Highlight SCPs",
        ["SCP Names"] = "Name tags on SCPs",
        ["Reset Movement"] = "Reset your speed",
        ["Unlock All Skins"] = "Unlock every skin",
        ["Unlock All Weapons"] = "Unlock every weapon",
        ["Anti NameTag"] = "Hide name tags",
        ["Fall Reducer"] = "Soften fall damage",
        ["Weapon Tint"] = "Color your weapon",
        ["Rainbow Weapon"] = "Rainbow animation",
        ["HUD Overlay"] = "Toggle HUD widgets",
        ["Watermark"] = "Show watermark tag",
        ["ArrayList"] = "List active modules",
        ["Keybinds Card"] = "Show bound keys",
        ["Kill Feed"] = "Recent kills feed",
        ["Target HUD"] = "Target health panel",
        ["Keystrokes"] = "Keyboard display",
        ["Animate Gradients"] = "Moving HUD colors",
        ["Reset Widgets"] = "Reset HUD layout",
        ["Hide Hair"] = "Hide back hair",
        ["Hide Clothes"] = "Hide back clothes",
        ["Custom Back"] = "Wear catalog asset",
        ["Kill Effects"] = "Master kill FX",
        ["FX On Self"] = "Kill FX on yourself",
        ["FX On Others"] = "Kill FX on victims",
        ["C4 On Death"] = "C4 blast on death",
        ["Custom Accent"] = "Use a custom accent",
        ["Interface Motion"] = "Toggle UI motion",
        ["Banner Sparks"] = "Ambient sparks",
        ["Shortcuts"] = "Keys and controls",
        ["Configs"] = "Save / load presets",
        ["Reset Settings"] = "Restore all defaults",
        ["@hudTheme"] = "palette",
        ["@cageSkin"] = "skin",
        ["@crateSkin"] = "skin",
        ["@bagSkin"] = "skin",
        ["@backItem"] = "back item",
        ["@killEffect"] = "kill FX",
        ["@c4Effect"] = "C4 FX",
        ["@auraParticle"] = "particle",
        ["@auraColor"] = "color",
        ["@bgEffect"] = "effect",
        ["@screenFx"] = "overlay",
        ["@density"] = "layout",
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
        for _, def in ipairs(healthDefs) do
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
        if AuraV2 then pcall(AuraV2.sync) end
        if applyState then pcall(applyState) end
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
            if AuraV2 then pcall(AuraV2.stop) end
            if CameraFov then pcall(CameraFov.stop) end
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
    showToast(bootNotice or "BysterHub ready · right-click a card for options")
    return {
        toggle = function() setMode(mode == "hidden" and "open" or "hidden") end,
        setMode = setMode,
        unload = unloadMenu,
        refresh = refresh,
        isOpen = function() return mode == "open" end,
        gui = menuGui,
        tick = menuTick,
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
    local hotkeyConn = nil
    local exportApi

    local function openMenu()
        if instance then
            instance.setMode("open")
            return instance
        end
        instance = createMenu(function()
            instance = nil
            menuBuilt = false
            menuGui = nil
            menuTick = nil
        end)
        if instance then
            menuBuilt = true
            menuGui = instance.gui
        end
        exportApi()
        return instance
    end

    exportApi = function()
        local apiTbl = {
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
            if type(getgenv) == "function" then getgenv().BysterMenu = apiTbl end
        end)
    end

    refreshMenu = function()
        if instance then instance.refresh() end
    end
    stopMenuConn = function()
        if hotkeyConn then
            pcall(function() hotkeyConn:Disconnect() end)
            hotkeyConn = nil
        end
    end
    destroyMenuGui = function()
        if instance then
            local inst = instance
            pcall(function() inst.unload(true) end)
        end
        instance = nil
        menuBuilt = false
        menuGui = nil
        menuTick = nil
    end

    task.defer(function()
        if stopped then return end
        local okMenu, menuErr = pcall(openMenu)
        if not okMenu then
            warn("Byster menu build error: " .. tostring(menuErr))
            add("UI", "menu build error: " .. tostring(menuErr), true)
            return
        end
        if applyState then pcall(applyState) end
    end)

    hotkeyConn = UserInputService.InputBegan:Connect(function(input, consumed)
        if consumed or stopped then return end
        local okFocus, focused = pcall(function() return UserInputService:GetFocusedTextBox() end)
        if okFocus and focused then return end
        if not instance then
            if input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.K then
                openMenu()
            end
        end
    end)
end
end)()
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

if not menuBuilt then
    add("UI", "menu build failed", true)
end

--==============================================================
-- startup: maintainer
--==============================================================
add("SPEED", string.format("baseline real=%.2f spoof=%.2f cap=%d speedOn=false engaged=false slider=%.0f",
    realBaseline, spoofValue, walkCap, state.speed), true)

local lastWorldApply = 0
local lastCollisionApply = 0
local lastAntiSlow = 0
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
    -- collision disable while noclip / fly / fling / Fling V2 is active
    local now = os.clock()
    if now - lastCollisionApply >= 0.1 then
        lastCollisionApply = now
        pcall(F.refreshCollision)
    end
    -- Anti-Slowdown: keep real WalkSpeed at least 16
    if config.antiSlowdown and now - lastAntiSlow >= 0.1 then
        lastAntiSlow = now
        local hum = currentHumanoid()
        if hum and hum.Health > 0 then
            local rw = realWalk(hum)
            if rw and rw < 16 and not config.speedOn then
                cachedHumanoid = hum
                writeWalk(hum, 16)
            end
        end
    end
    -- ported feature upkeep (fall reducer, auto hatch, Fling V2)
    pcall(F.heartbeatFeatures, now)
    if config.fullbright or config.noFog then
        if now - lastWorldApply > 0.5 then
            lastWorldApply = now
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
            if refreshMenu then refreshMenu() end
        end
        walkSpoofOn = config.spoof ~= false
        if config.antiNameTag then F.applyAntiNameTag() end
        if config.fallReducer then F.updateFallParams() end
        F.refreshCollision()
    end))
end

if refreshMenu then refreshMenu() else if applyState then applyState() end end

do
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize
    add("READY", string.format("Byster Hub v%s active: viewport=%sx%s fovPx=%d radiusPx=%.0f wallCheck=%s teamCheck=%s menu=%s indexHook=%s",
        VERSION, tostring(vp and vp.X), tostring(vp and vp.Y), config.fovPx, fovRadiusPx(),
        tostring(config.wallCheck), tostring(config.teamCheck),
        tostring(menuBuilt), tostring(indexHooked)), true)
end
