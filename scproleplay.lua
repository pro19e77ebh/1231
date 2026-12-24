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
    setclipboard = function() return setclipboard end,
    getcustomasset = function() return getcustomasset end,
    isfile = function() return isfile end,
    isfolder = function() return isfolder end,
    makefolder = function() return makefolder end,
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
    -- IxaHub ports (activated from state in applyState)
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
    -- cosmetics (IxaHub port)
    cageSkin = "Default", crateSkin = "Default", bagSkin = "Default",
    backItem = "None", backHideHair = false, backHideClothes = false,
    killFxMaster = false, killEffect = "None", killFxSelf = false, killFxOthers = false,
    c4Effect = "None", c4OnDeath = false,
    auraEnabled = false, auraParticle = "angel", auraColor = "White",
    -- BysterHub HUD overlay
    hudEnabled = true, hudWatermark = true, hudArrayList = true, hudKeybinds = true,
    hudKillFeed = true, hudTargetHUD = true, hudKeystrokes = true,
    hudAnimate = true, hudTheme = "BysterHub",
}
local state = {}
for k, v in pairs(UI_DEFAULTS) do state[k] = v end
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

--===== IxaHub silent-aim config helpers (ported, own hook stays) =====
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
-- IxaHub feature ports (plain Luau; Byster menu owns the UI)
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

-- ---- Auto Reload (IxaHub ammo detection + reload remotes) ----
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

-- ---- Teleport (path-replay tp from IxaHub) ----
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

-- ---- Weapon skins (textures from IxaHub) ----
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

-- ---- Fly (IxaHub SetupNewFly port) ----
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
-- Cosmetics (IxaHub port): SCP object skins, back accessories,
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
-- ---- Particle Aura (IxaHub port, own module API) ----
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
    local wantFov = math.clamp(tonumber(state.camFov) or 70, 40, 120)
    if lastUiCamFov == nil then lastUiCamFov = wantFov end
    if wantFov ~= lastUiCamFov then
        lastUiCamFov = wantFov
        applyFov(wantFov)
    end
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
-- BysterHub menu v1.13 — glass layout, animated.
-- Window: 960x628 — sidebar 216 | content 522 | active 222.
-- One font family (Gotham), three text sizes: 17 / 13 / 11.
-- All state changes flow through the keyed channel animator:
--   value 0..1, eased out-cubic / in-out-cubic, updated per frame.
--==============================================================
local buildMenu = (function()
local hex = Color3.fromHex
local px = UDim2.fromOffset
local FONT = Enum.Font.Gotham
local FONT_B = Enum.Font.GothamBold
local S_HEAD, S_TITLE, S_CAP = 17, 13, 11
local center, right = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right

local palettes = {
    { "Sakura", "FF9CBD", "C4A0FF", "783B5A", "19121F" },
    { "Lilac", "BEA2FF", "F3AFFF", "563F8E", "16112A" },
    { "Mint", "73EECB", "A9E8FF", "226561", "0B201F" },
    { "Ice", "86D9FF", "A6B2FF", "285986", "0C192B" },
    { "Amber", "FFCB70", "FF968B", "8F4D29", "24180F" },
    { "Coral", "FF897E", "FFC898", "823A44", "261217" },
    { "Lime", "BEF17C", "65E8AD", "4B692E", "141F11" },
    { "Graphite", "E5EBFC", "9DAEC6", "495262", "14161D" },
}
local white = Color3.new(1, 1, 1)
local black = Color3.new(0, 0, 0)
for _, p in ipairs(palettes) do
    local a, b, dusk, tint = hex(p[2]), hex(p[3]), hex(p[4]), hex(p[5])
    local base = Color3.fromRGB(13, 13, 15):Lerp(tint, 0.22)
    local ink = Color3.fromRGB(244, 244, 248):Lerp(a, 0.05)
    p.colors = {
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
    }
end

local theme = palettes[state.palette] and palettes[state.palette].colors or palettes[1].colors
applyEspTheme(theme)

local function new(class: string, parent: Instance?, props: { [string]: any }?): any
    local object: any = Instance.new(class)
    if props then
        for k, v in pairs(props) do object[k] = v end
    end
    object.Parent = parent
    return object
end

local paints = {}
local function paint(obj, property, value)
    if type(value) == "string" then
        paints[#paints + 1] = { obj, property, value }
        value = theme[value]
    end
    obj[property] = value
    return obj
end

local function round(obj, radius)
    return new("UICorner", obj, { CornerRadius = UDim.new(0, radius) })
end

local function stroke(obj, color, thickness, transparency)
    return paint(new("UIStroke", obj, {
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }), "Color", color or "line")
end

local function rect(parent, x, y, w, h, bg, radius, kind)
    local obj = new(kind or "Frame", parent, {
        Position = px(x, y), Size = px(w, h), BorderSizePixel = 0,
        BackgroundTransparency = bg and 0 or 1,
    })
    if bg then paint(obj, "BackgroundColor3", bg) end
    if radius then round(obj, radius) end
    return obj
end

local function fadeGroup(obj, v)
    if obj and obj:IsA("CanvasGroup") then obj.GroupTransparency = v end
end

local function group(parent, x, y, w, h)
    local ok, obj = pcall(Instance.new, "CanvasGroup")
    if not ok or not obj then obj = Instance.new("Frame") end
    obj.Position, obj.Size = px(x, y), px(w, h)
    obj.BackgroundTransparency, obj.BorderSizePixel = 1, 0
    obj.ClipsDescendants = true
    obj.Parent = parent
    return obj
end

local function label(parent, text, x, y, w, h, size, color, bold, align)
    local obj = rect(parent, x, y, w, h, nil, nil, "TextLabel")
    obj.Text, obj.TextSize = text, size or S_TITLE
    paint(obj, "TextColor3", color or "ink")
    obj.Font, obj.TextXAlignment = bold and FONT_B or FONT, align or Enum.TextXAlignment.Left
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

local function matches(start, input)
    return start == input
end

local function ended(start, input)
    return start ~= nil and (input == nil or start.input == input)
end

local function menuParent()
    local gethuiFn = resolveApi("gethui")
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

destroyMenuGui = function()
    if menuGui then
        pcall(function() menuGui:Destroy() end)
        menuGui = nil
    end
    menuBuilt = false
end

local function buildMenu()
    local parent = menuParent()
    if not parent then return false end
    local old = parent:FindFirstChild("BysterSCP")
    if old then pcall(function() old:Destroy() end) end

    menuGui = new("ScreenGui", parent, {
        Name = "BysterSCP", ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 150, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    local viewport = new("Frame", menuGui, {
        Name = "Viewport", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 2,
    })

    local W, H = 960, 628
    local SIDEBAR, ACTIVE_W, TOPBAR = 216, 222, 70
    local MAIN_W = W - SIDEBAR - ACTIVE_W
    local PAD = 14
    local CARD_W, CARD_H, GAP = 154, 64, 12
    local ROW_H, ROW_GAP = 50, 8
    local PANEL_W = 300

    local mode = "open"
    local activeCat = 1
    local tiles, categoryRows = {}, {}
    local refresh, openSettings, closeSettings, applyFilter, updateTiles
    local setMode, fit, place, updatePanelPos, updateCategoryRows, rebuildActive
    local searchBox, searchCount, fpsLabel
    local drag, sliderDrag
    local origin, fitScale = nil, 1
    local hoveredScroll = nil
    local scrolls = {}
    local panelFrame = nil
    local panelContent = nil
    local panelBinds = {}
    local pbtnSeq = 0
    local closeSettingsNow

    -- =========================================================
    -- animation core: keyed channels, value 0..1 per property
    -- =========================================================
    local easeFns = {
        outCubic = function(t) local u = 1 - t; return 1 - u * u * u end,
        inCubic = function(t) return t * t * t end,
        inOutCubic = function(t)
            if t < 0.5 then return 4 * t * t * t end
            local u = -2 * t + 2
            return 1 - u * u * u / 2
        end,
        outQuad = function(t) return 1 - (1 - t) * (1 - t) end,
        linear = function(t) return t end,
    }
    local channels = {}
    local activeKeys = {}
    local function anim(key, target, dur, easeName, setter)
        local c = channels[key]
        if not c then
            c = { cur = target, target = target, from = target, t = 0, dur = 0, active = false }
            channels[key] = c
        end
        if setter then c.set = setter end
        c.from = c.cur
        c.target = target
        c.t = 0
        c.ease = easeFns[easeName or "outCubic"] or easeFns.outCubic
        c.dur = state.motion and (dur or 0.2) or 0
        if c.dur <= 0 or c.from == target then
            c.cur = target
            if c.active then
                c.active = false
                for i = #activeKeys, 1, -1 do
                    if activeKeys[i] == key then table.remove(activeKeys, i); break end
                end
            end
            if c.set then c.set(target) end
            return
        end
        if not c.active then
            c.active = true
            activeKeys[#activeKeys + 1] = key
        end
        if c.set then c.set(c.from) end
    end
    local function stopChannel(key)
        local c = channels[key]
        if not c or not c.active then return end
        c.active = false
        for i = #activeKeys, 1, -1 do
            if activeKeys[i] == key then table.remove(activeKeys, i); break end
        end
    end
    local function stepAnim(dt)
        for i = #activeKeys, 1, -1 do
            local key = activeKeys[i]
            local c = channels[key]
            c.t += dt
            local p = c.dur > 0 and math.min(c.t / c.dur, 1) or 1
            local v = c.from + (c.target - c.from) * c.ease(p)
            c.cur = v
            if c.set then c.set(v) end
            if p >= 1 then
                c.cur = c.target
                c.active = false
                table.remove(activeKeys, i)
            end
        end
    end
    local function lerp(a, b, t)
        return a + (b - a) * t
    end
    local function lerpCol(a, b, t)
        return a:Lerp(b, t)
    end
    local function clamp01(v)
        return math.clamp(v, 0, 1)
    end

    -- =========================================================
    -- window shell
    -- =========================================================
    local window = group(viewport, 0, 0, W, H)
    window.Name = "Window"
    local windowScale = new("UIScale", window, { Scale = 1 })
    local windowBg = rect(window, 0, 0, W, H, "base", 16)
    windowBg.Name = "Background"
    stroke(windowBg, "line", 1, 0.1)

    local function updateWindowScale()
        local openE = channels.open and channels.open.cur or 1
        windowScale.Scale = fitScale * (0.95 + 0.05 * clamp01(openE))
    end
    anim("open", 1, 0, nil, function(v)
        v = clamp01(v)
        fadeGroup(window, 1 - v)
        windowScale.Scale = fitScale * (0.95 + 0.05 * v)
    end)

    -- =========================================================
    -- geometry / drag / persistence
    -- =========================================================
    local function viewSize()
        local v = viewport.AbsoluteSize
        if v.X < 1 or v.Y < 1 then
            local cam = workspace.CurrentCamera
            local vs = cam and cam.ViewportSize
            return Vector2.new(vs and vs.X or 1280, vs and vs.Y or 720)
        end
        return v
    end

    place = function(x, y)
        local size = viewSize()
        local w, h = W * fitScale, H * fitScale
        x = math.clamp(x, 0, math.max(0, size.X - w))
        y = math.clamp(y, 0, math.max(0, size.Y - h))
        origin = Vector2.new(x, y)
        window.Position = px(math.round(x), math.round(y))
        updatePanelPos()
    end

    fit = function(recenter)
        local size = viewSize()
        local last = fitScale
        local s = math.max(0.3, math.min(state.zoom / 100, (size.X - 16) / W, (size.Y - 16) / H))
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
        else
            place(origin.X + (last - s) * W / 2, origin.Y + (last - s) * H / 2)
        end
    end

    local function saveWindowPos()
        if not origin then return end
        local size = viewSize()
        local spanX = size.X - W * fitScale
        local spanY = size.Y - H * fitScale
        state.menuNX = spanX > 1 and clamp01(origin.X / spanX) or 0
        state.menuNY = spanY > 1 and clamp01(origin.Y / spanY) or 0
    end

    -- smooth scrolling: register scroll frame, wheel handled in InputChanged
    local function addSmoothScroll(frame)
        local s = { frame = frame, target = 0, pos = 0, max = 0 }
        scrolls[#scrolls + 1] = s
        frame.MouseEnter:Connect(function() hoveredScroll = s end)
        frame.MouseLeave:Connect(function()
            if hoveredScroll == s then hoveredScroll = nil end
        end)
        return s
    end
    local function scrollMax(s)
        local canvasH = s.frame.AbsoluteCanvasSize.Y
        if not canvasH or canvasH <= 0 then canvasH = s.frame.CanvasSize.Y.Offset end
        return math.max(0, canvasH - s.frame.AbsoluteSize.Y)
    end
    local function resetScroll(s)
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
        end
    end

    -- =========================================================
    -- sidebar: brand, avatar, sections, categories, exit
    -- =========================================================
    local sidebar = rect(window, 0, 0, SIDEBAR, H, "base", 16)
    sidebar.Name = "Sidebar"
    rect(sidebar, SIDEBAR - 1, 0, 1, H, "line").BackgroundTransparency = 0.4

    local brandDrag = rect(sidebar, 0, 0, SIDEBAR, 84, nil, nil)
    brandDrag.Name = "Brand"
    brandDrag.Active = true
    local avatarFrame = rect(brandDrag, 14, 13, 58, 58, "raised", 12)
    local avatarFallback = label(avatarFrame, string.upper(string.sub(LP.Name, 1, 1)), 0, 0, 58, 58, S_HEAD, "pale", true, center)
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
    label(brandDrag, "BysterHub", 84, 24, SIDEBAR - 92, 24, S_HEAD, "ink", true)
    label(brandDrag, "v" .. tostring(VERSION) .. " · SCP", 85, 47, SIDEBAR - 92, 16, S_CAP, "dim")

    local cats = {
        { name = "Combat", icon = "✛", section = 1 },
        { name = "Movement", icon = "»", section = 1 },
        { name = "Render", icon = "◉", section = 1 },
        { name = "Player", icon = "☺", section = 1 },
        { name = "Teleport", icon = "➜", section = 1 },
        { name = "Extra", icon = "✦", section = 1 },
        { name = "HUD", icon = "▤", section = 2 },
        { name = "Style", icon = "✿", section = 2 },
        { name = "Settings", icon = "⚙", section = 2 },
    }
    local ROW_STEP = 44
    local rowTop = 106
    local function rowY(index)
        if index <= 6 then return rowTop + (index - 1) * ROW_STEP end
        return rowTop + 6 * ROW_STEP + 38 + (index - 7) * ROW_STEP
    end

    label(sidebar, "MAIN", 20, 88, 120, 14, S_CAP, "dim", true)
    label(sidebar, "OTHER", 20, rowTop + 6 * ROW_STEP + 20, 120, 14, S_CAP, "dim", true)

    local tabPill = rect(sidebar, 12, rowY(1), SIDEBAR - 24, 38, "accent", 10)
    tabPill.Name = "TabIndicator"
    tabPill.ZIndex = 2
    local tabGrad = new("UIGradient", tabPill, { Rotation = 0 })

    for i, cat in ipairs(cats) do
        local row = new("TextButton", sidebar, {
            Position = px(12, rowY(i)), Size = px(SIDEBAR - 24, 38),
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", ZIndex = 4,
        })
        local hover = rect(row, 0, 0, SIDEBAR - 24, 38, "ink", 10)
        hover.BackgroundTransparency = 1
        hover.ZIndex = 3
        local icon = label(row, cat.icon, 8, 0, 28, 38, S_TITLE, "dim", true, center)
        icon.ZIndex = 5
        local title = label(row, cat.name, 44, 0, 142, 38, S_TITLE, "ink", false)
        title.ZIndex = 5
        row.MouseEnter:Connect(function()
            anim("catHover" .. i, 1, 0.1, "outCubic", function(v)
                hover.BackgroundTransparency = 1 - 0.07 * v
            end)
        end)
        row.MouseLeave:Connect(function()
            anim("catHover" .. i, 0, 0.12, "outCubic", function(v)
                hover.BackgroundTransparency = 1 - 0.07 * v
            end)
        end)
        local function bindRow()
            anim("catActive" .. i, 0, 0, "outCubic", function(v)
                local active = v > 0.01
                local txtCol = theme.ink:Lerp(theme.onAccent, v)
                title.TextColor3 = txtCol
                icon.TextColor3 = v > 0.35 and theme.onAccent or theme.dim:Lerp(txtCol, v)
                title.Font = v > 0.45 and FONT_B or FONT
                hover.Visible = not active or v < 0.5
                if not active then hover.BackgroundTransparency = 1 end
            end)
        end
        categoryRows[i] = { row = row, icon = icon, title = title, hover = hover, bind = bindRow }
        row.Activated:Connect(function()
            if activeCat == i and (searchBox == nil or searchBox.Text == "") then
                closeSettings()
                return
            end
            activeCat = i
            if searchBox then searchBox.Text = "" end
            if closeSettings then closeSettings() end
            updateCategoryRows()
            anim("tabY", rowY(i), 0.26, "inOutCubic", function(v)
                tabPill.Position = px(12, v)
            end)
            if applyFilter then applyFilter(true) end
        end)
    end

    rect(sidebar, 14, H - 70, SIDEBAR - 28, 1, "line").BackgroundTransparency = 0.5
    label(sidebar, "R-Ctrl · menu    K · hide", 20, H - 64, SIDEBAR - 32, 16, S_CAP, "dim")
    local exitRow = new("TextButton", sidebar, {
        Position = px(12, H - 44), Size = px(SIDEBAR - 24, 34),
        BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
        Text = "", ZIndex = 4,
    })
    local exitHover = rect(exitRow, 0, 0, SIDEBAR - 24, 34, "ink", 10)
    exitHover.BackgroundTransparency = 1
    exitHover.ZIndex = 3
    local exitIcon = label(exitRow, "⏻", 8, 0, 28, 34, S_TITLE, "dim", true, center)
    exitIcon.ZIndex = 5
    local exitText = label(exitRow, "Hide menu", 44, 0, 140, 34, S_TITLE, "ink", false)
    exitText.ZIndex = 5
    exitRow.MouseEnter:Connect(function()
        anim("exitHover", 1, 0.1, "outCubic", function(v) exitHover.BackgroundTransparency = 1 - 0.07 * v end)
    end)
    exitRow.MouseLeave:Connect(function()
        anim("exitHover", 0, 0.12, "outCubic", function(v) exitHover.BackgroundTransparency = 1 - 0.07 * v end)
    end)
    exitRow.Activated:Connect(function() setMode("hidden") end)

    -- =========================================================
    -- topbar: search, fps, palette + settings buttons
    -- =========================================================
    local mainRight = SIDEBAR + MAIN_W
    local searchW = MAIN_W - PAD * 2 - 30 * 2 - 8 - 10
    local searchFrame = rect(window, SIDEBAR + PAD, 17, searchW, 36, "field", 10)
    searchFrame.Name = "Search"
    stroke(searchFrame, "line", 1, 0.25)
    local magCircle = new("Frame", searchFrame, {
        Position = px(11, 11), Size = px(11, 11), BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 5,
    })
    round(magCircle, 6)
    local magStroke = new("UIStroke", magCircle, {
        Thickness = 1.4, Color = theme.dim, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
    local magHandle = new("Frame", searchFrame, {
        Position = px(21, 21), Size = px(5, 1.5), BackgroundColor3 = theme.dim,
        BorderSizePixel = 0, Rotation = 45, ZIndex = 5,
    })
    round(magHandle, 1)
    searchBox = new("TextBox", searchFrame, {
        Position = px(32, 0), Size = px(searchW - 78, 36), BackgroundTransparency = 1,
        BorderSizePixel = 0, Text = "", PlaceholderText = "Search", PlaceholderColor3 = theme.dim,
        TextColor3 = theme.ink, TextSize = S_TITLE, Font = FONT, ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
    })
    searchCount = label(searchFrame, "", searchW - 92, 0, 84, 36, S_CAP, "dim", false, right)
    searchCount.ZIndex = 6
    searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        if applyFilter then applyFilter(true) end
    end)

    local function topButton(x, glyph, onClick)
        local btn = new("TextButton", window, {
            Position = px(x, 20), Size = px(30, 30), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 7,
        })
        local bg = rect(btn, 0, 0, 30, 30, "raised", 8)
        bg.BackgroundTransparency = 1
        bg.ZIndex = 6
        stroke(bg, "line", 1, 0.35)
        local bgStroke = bg:FindFirstChildOfClass("UIStroke")
        bgStroke.Transparency = 1
        local gl = label(btn, glyph, 0, 0, 30, 30, S_TITLE + 1, "dim", true, center)
        gl.ZIndex = 7
        local key = "topBtn" .. x
        btn.MouseEnter:Connect(function()
            anim(key, 1, 0.1, "outCubic", function(v)
                bg.BackgroundTransparency = 1 - 0.9 * v
                bgStroke.Transparency = 1 - 0.6 * v
                gl.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        btn.MouseLeave:Connect(function()
            anim(key, 0, 0.12, "outCubic", function(v)
                bg.BackgroundTransparency = 1 - 0.9 * v
                bgStroke.Transparency = 1 - 0.6 * v
                gl.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        btn.Activated:Connect(onClick)
        return btn
    end
    local gearBtnX = mainRight - PAD - 30
    local paletteBtnX = gearBtnX - 30 - 8
    fpsLabel = label(window, "", paletteBtnX - 60, 20, 54, 30, S_CAP, "dim", false, right)
    fpsLabel.ZIndex = 7
    local paletteBtn = topButton(paletteBtnX, "◈", function()
        state.palette = ((tonumber(state.palette) or 1) % #palettes) + 1
        closeSettingsNow()
        refresh()
    end)
    local settingsBtn = topButton(gearBtnX, "⚙", function()
        activeCat = 9
        if searchBox then searchBox.Text = "" end
        if closeSettings then closeSettings() end
        updateCategoryRows()
        anim("tabY", rowY(9), 0.26, "inOutCubic", function(v) tabPill.Position = px(12, v) end)
        if applyFilter then applyFilter(true) end
    end)
    paletteBtn.Name, settingsBtn.Name = "PaletteButton", "SettingsButton"

    rect(window, SIDEBAR, TOPBAR - 1, W - SIDEBAR, 1, "line").BackgroundTransparency = 0.35
    rect(window, W - ACTIVE_W, 0, 1, H, "line").BackgroundTransparency = 0.45

    -- =========================================================
    -- content pane + smooth scroll + grid
    -- =========================================================
    local content = group(window, SIDEBAR, TOPBAR, MAIN_W, H - TOPBAR)
    content.Name = "ContentGroup"
    local scroll = new("ScrollingFrame", content, {
        Name = "Content", Position = px(PAD, PAD), Size = px(MAIN_W - PAD * 2, H - TOPBAR - PAD * 2),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
        ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 3,
    })
    new("UIGridLayout", scroll, {
        CellSize = UDim2.fromOffset(CARD_W, CARD_H),
        CellPadding = UDim2.fromOffset(GAP, GAP),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Left,
        VerticalAlignment = Enum.VerticalAlignment.Top,
    })
    local mainScroll = addSmoothScroll(scroll)

    local function contentIn(offset)
        local off = offset or 0
        channels.contentFade = channels.contentFade or { cur = 1, target = 1, from = 1, t = 0, dur = 0, active = false }
        channels.contentSlide = channels.contentSlide or { cur = off, target = 0, from = off, t = 0, dur = 0, active = false }
        local cf, cs = channels.contentFade, channels.contentSlide
        cf.cur, cf.from = 1, 1
        cs.cur, cs.from = off, off
        fadeGroup(content, 1)
        content.Position = px(SIDEBAR, TOPBAR + off)
        anim("contentFade", 0, 0.2, "outCubic", function(v) fadeGroup(content, v) end)
        anim("contentSlide", 0, 0.2, "outCubic", function(v) content.Position = px(SIDEBAR, TOPBAR + v) end)
    end

    -- =========================================================
    -- active functions panel (right column)
    -- =========================================================
    local activePanel = rect(window, W - ACTIVE_W, 0, ACTIVE_W, H, "base", 16)
    activePanel.Name = "ActivePanel"
    activePanel.BackgroundTransparency = 1
    local activeTitle = label(window, "Active", W - ACTIVE_W + 16, 20, 120, 30, S_HEAD, "ink", true)
    activeTitle.ZIndex = 5
    local countBadge = rect(window, W - 16 - 34, 24, 34, 22, "accent", 7)
    countBadge.ZIndex = 5
    local countGrad = new("UIGradient", countBadge, { Rotation = 0 })
    local countLabel = label(countBadge, "0", 0, 0, 34, 22, S_CAP, "onAccent", true, center)
    countLabel.ZIndex = 6

    local activeScroll = new("ScrollingFrame", window, {
        Name = "ActiveList", Position = px(W - ACTIVE_W + PAD, TOPBAR + PAD),
        Size = px(ACTIVE_W - PAD * 2, H - TOPBAR - PAD * 2),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.new(0, 0, 0, 0),
        ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 5,
    })
    addSmoothScroll(activeScroll)
    local activeRowW = ACTIVE_W - PAD * 2
    local activeRows = {}
    local activeMap = {}
    local activeClosing = 0

    local emptyLabel = label(window, "No active functions", W - ACTIVE_W, TOPBAR + 64, ACTIVE_W, 40, S_CAP, "dim", false, center)
    emptyLabel.TextWrapped = true
    emptyLabel.TextTruncate = Enum.TextTruncate.None
    emptyLabel.TextTransparency = 0
    emptyLabel.ZIndex = 5

    local function styleActiveRow(row)
        local t = theme
        row.title.TextColor3 = t.ink
        row.sub.TextColor3 = t.dim
        row.bar.BackgroundColor3 = t.accent
        row.card.BackgroundColor3 = t.card
        row.cardGrad.Color = ColorSequence.new(t.cardTop, t.card)
        row.stroke.Color = t.line
        row.stroke.Transparency = 0.3
        row.offBg.BackgroundColor3 = t.raised
        row.off.TextColor3 = t.dim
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
        local title = label(card, def.title, 12, 5, activeRowW - 46, 20, S_TITLE, "ink", true)
        title.ZIndex = 6
        local catName = cats[def.cat] and cats[def.cat].name or "Function"
        local sub = label(card, catName, 12, 25, activeRowW - 46, 15, S_CAP, "dim")
        sub.ZIndex = 6
        local off = new("TextButton", card, {
            Position = px(activeRowW - 30, 14), Size = px(22, 22), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 7,
        })
        local offBg = rect(off, 0, 0, 22, 22, "raised", 6)
        offBg.ZIndex = 6
        local offGlyph = label(off, "×", 0, 0, 22, 22, S_TITLE + 2, "dim", true, center)
        offGlyph.ZIndex = 7
        row.frame, row.card, row.cardGrad, row.stroke, row.bar = frame, card, cardGrad, st, bar
        row.title, row.sub, row.off, row.offBg, row.off = title, sub, off, offBg, offGlyph
        styleActiveRow(row)

        local function apply(v)
            row.p = v
            local vis = v > 0.001
            frame.Visible = vis
            frame.Size = px(activeRowW, math.max(0.5, ROW_H * v))
            local alpha = 1 - v
            card.Position = px(-12 * alpha, 0)
            card.BackgroundTransparency = alpha
            bar.BackgroundTransparency = alpha
            title.TextTransparency = alpha
            sub.TextTransparency = alpha
            off.BackgroundTransparency = 1
            offBg.BackgroundTransparency = alpha
            offGlyph.TextTransparency = alpha
            st.Transparency = alpha + (1 - alpha) * 0.3
            if row.closing and v <= 0.001 then
                row.dead = true
            end
        end
        row.apply = apply

        off.MouseEnter:Connect(function()
            anim("aoffHover_" .. key, 1, 0.1, "outCubic", function(v)
                offBg.BackgroundColor3 = theme.raised:Lerp(theme.muted, v)
                offGlyph.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        off.MouseLeave:Connect(function()
            anim("aoffHover_" .. key, 0, 0.12, "outCubic", function(v)
                offBg.BackgroundColor3 = theme.raised:Lerp(theme.muted, v)
                offGlyph.TextColor3 = theme.dim:Lerp(theme.ink, v)
            end)
        end)
        off.Activated:Connect(function()
            if row.dead or row.closing then return end
            state[key] = false
            refresh()
        end)

        activeMap[key] = row
        if animateIn then
            activeRows[#activeRows + 1] = row
        else
            table.insert(activeRows, 1, row)
        end
        anim("arow_" .. key, 1, 0.24, "outCubic", apply)
        if not state.motion then apply(1) end
        return row
    end

    local function removeRow(row)
        row.frame:Destroy()
        local key = row.key
        if activeMap[key] == row then activeMap[key] = nil end
    end

    -- =========================================================
    -- settings panel (floating card left of the window)
    -- =========================================================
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
            refresh()
        end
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
        local openE = channels.panelOpen and channels.panelOpen.cur or 0
        local slide = (1 - easeFns.outCubic(clamp01(openE))) * 14 * side
        panelFrame.Position = px(math.round(px1 + slide), math.round(py1))
    end

    local function ensurePanel()
        if panelFrame then return end
        panelFrame = group(viewport, 0, 0, PANEL_W, 100)
        panelFrame.Name = "SettingsPanel"
        panelFrame.ZIndex = 60
        panelFrame.Visible = false
        local pScale = new("UIScale", panelFrame, { Scale = 1 })
        panelFrame:SetAttribute("PanelHeight", 100)
        anim("panelOpen", 0, 0, nil, function(v)
            local e = easeFns.outCubic(clamp01(v))
            if panelFrame then
                fadeGroup(panelFrame, 1 - e)
                pScale.Scale = fitScale
                local bx = panelFrame:GetAttribute("PanelX") or 0
                local by = panelFrame:GetAttribute("PanelY") or 0
                local side = panelFrame:GetAttribute("PanelSide") or -1
                panelFrame.Position = px(math.round(bx + (1 - e) * 14 * side), math.round(by))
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
        anim("panelOpen", 0, 0.14, "inCubic", function(v)
            local e = easeFns.outCubic(clamp01(v))
            fadeGroup(panelFrame, 1 - e)
            local bx = panelFrame:GetAttribute("PanelX") or 0
            local by = panelFrame:GetAttribute("PanelY") or 0
            local side = panelFrame:GetAttribute("PanelSide") or -1
            panelFrame.Position = px(math.round(bx + (1 - e) * 14 * side), math.round(by))
            if v <= 0.002 and (channels.panelOpen.target or 0) == 0 then
                panelFrame.Visible = false
            end
        end)
        sliderDrag = nil
    end

    local function panelButton(parent, text, x, y, w, h, filled, click)
        local btn = new("TextButton", parent, {
            Position = px(x, y), Size = px(w, h), BackgroundColor3 = filled and theme.accent or theme.raised,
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
            anim(key .. "h", 1, 0.1, "outCubic", function(v)
                if filled then
                    btn.BackgroundColor3 = theme.accent:Lerp(white, 0.12 * v)
                else
                    btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * v)
                    if btnStroke then btnStroke.Color = theme.line:Lerp(theme.accent, v) end
                end
            end)
        end)
        btn.MouseLeave:Connect(function()
            anim(key .. "h", 0, 0.12, "outCubic", function(v)
                if filled then
                    btn.BackgroundColor3 = theme.accent:Lerp(white, 0.12 * v)
                else
                    btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * v)
                    if btnStroke then btnStroke.Color = theme.line:Lerp(theme.accent, v) end
                end
                anim(key .. "p", 1, 0.1, "outCubic", function(pv) sc.Scale = 0.97 + 0.03 * pv end)
            end)
        end)
        btn.MouseButton1Down:Connect(function()
            anim(key .. "p", 0, 0.08, "outCubic", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.MouseButton1Up:Connect(function()
            anim(key .. "p", 1, 0.12, "outCubic", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.Activated:Connect(click)
        return btn
    end

    openSettings = function(def)
        if not def then return end
        ensurePanel()
        local controls = {}
        if def.controls then
            for _, c in ipairs(def.controls) do controls[#controls + 1] = c end
        end
        local masterKey = def.key or def.cycle
        local hasMaster = false
        if masterKey then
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
            if c.type == "info" then return 40 end
            if c.type == "textbox" then return 86 end
            return 30
        end
        local need = 0
        for _, c in ipairs(controls) do need += controlHeight(c) + 8 end
        if def.info then need += 46 end
        local size = viewSize()
        local maxBody = math.max(120, math.min(470, size.Y / math.max(0.3, fitScale) - 96))
        local bodyH = math.min(maxBody, math.max(44, need + 10))
        local panelH = 34 + bodyH + 20

        for _, child in ipairs(panelFrame:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        panelFrame:SetAttribute("PanelHeight", panelH)
        panelFrame.Size = px(PANEL_W, panelH)

        local header = rect(panelFrame, 0, 0, PANEL_W, 38, "accent", 12)
        header.ZIndex = 62
        gradient(header, theme.accent, theme.secondary, 0)
        local headGear = label(header, def.icon or "⚙", 10, 0, 24, 38, S_TITLE, "ink", true, center)
        headGear.ZIndex = 64
        local headTitle = label(header, def.title, 38, 0, PANEL_W - 76, 38, S_TITLE, "ink", true, center)
        headTitle.ZIndex = 64
        headTitle.TextStrokeTransparency = 0.75
        headTitle.TextStrokeColor3 = black
        local headClose = new("TextButton", header, {
            Position = px(PANEL_W - 34, 5), Size = px(26, 28), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "×", TextSize = S_HEAD, Font = FONT_B,
            TextColor3 = theme.ink, AutoButtonColor = false, ZIndex = 65,
        })
        headClose.Activated:Connect(function() closeSettings() end)

        local body = rect(panelFrame, 0, 32, PANEL_W, panelH - 32, "body", 12)
        body.ZIndex = 62
        stroke(body, "line", 1, 0.25)
        local bodyStroke = body:FindFirstChildOfClass("UIStroke")
        bodyStroke.ZIndex = 62

        local panelScroll = new("ScrollingFrame", body, {
            Position = px(12, 12), Size = px(PANEL_W - 24, panelH - 32 - 20),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            ScrollBarImageColor3 = theme.accent, CanvasSize = UDim2.fromOffset(0, math.max(0, need + 10)),
            ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 63,
        })
        local panelScrollS = addSmoothScroll(panelScroll)
        resetScroll(panelScrollS)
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
                Position = px(0, rowYPos), Size = px(innerW, h), BackgroundTransparency = 1, ZIndex = 64,
            })
            rowYPos += h + 8
            return r
        end

        if def.info then
            local row = nextRow(40)
            local note = label(row, def.info, 0, 0, innerW, 40, S_CAP, "dim")
            note.TextWrapped = true
            note.TextTruncate = Enum.TextTruncate.None
            note.ZIndex = 64
        end

        for _, c in ipairs(controls) do
            bindId += 1
            local uid = "p" .. bindId
            if c.type == "toggle" then
                local row = nextRow(30)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 54, 30, S_TITLE, "ink")
                txt.ZIndex = 64
                local track = rect(row, innerW - 42, 6, 38, 18, "muted", 9)
                track.ZIndex = 64
                local handle = rect(track, 3, 3, 12, 12, "ink", 6)
                handle.ZIndex = 65
                local hit = new("TextButton", row, {
                    Position = px(innerW - 48, 0), Size = px(50, 30), BackgroundTransparency = 1,
                    BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 66,
                })
                local function apply(v)
                    local m = theme.muted:Lerp(theme.accent, v)
                    track.BackgroundColor3 = m
                    handle.Position = px(3 + 20 * v, 3)
                    handle.BackgroundColor3 = theme.ink:Lerp(theme.onAccent, v)
                end
                addBind(function()
                    local on = state[c.key] and true or false
                    apply(on and 1 or 0)
                    anim(uid, on and 1 or 0, 0.16, "outCubic", apply)
                end)
                hit.Activated:Connect(function()
                    state[c.key] = not state[c.key]
                    refresh()
                end)
            elseif c.type == "slider" then
                local row = nextRow(46)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 70, 20, S_TITLE, "ink")
                txt.ZIndex = 64
                local valueLabel = label(row, "", innerW - 68, 0, 68, 20, S_CAP, "accent", true, right)
                valueLabel.ZIndex = 64
                local hit = new("TextButton", row, {
                    Position = px(0, 20), Size = px(innerW, 26), BackgroundTransparency = 1,
                    BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 66,
                })
                local rail = rect(hit, 2, 11, innerW - 4, 4, "muted", 2)
                rail.ZIndex = 65
                local fill = rect(rail, 0, 0, 0, 4, "accent", 2)
                fill.ZIndex = 66
                new("UIGradient", fill, { Rotation = 0, Color = ColorSequence.new(theme.accent, theme.secondary) })
                local knob = rect(rail, 0, 2, 14, 14, "ink", 7)
                knob.ZIndex = 67
                local function show(n)
                    local low, high = tonumber(c.low) or 0, tonumber(c.high) or 100
                    n = tonumber(n) or low
                    local t = math.clamp((n - low) / math.max(0.0001, high - low), 0, 1)
                    local offset = (innerW - 4) * t
                    fill.Size = px(offset, 4)
                    knob.Position = px(offset - 7 + 2, -5)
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
                    sliderDrag = { input = input, key = c.key, move = move, value = state[c.key] }
                    move(input.Position.X)
                end)
                addBind(function()
                    local v = (sliderDrag and sliderDrag.key == c.key) and sliderDrag.value or state[c.key]
                    show(v)
                end)
            elseif c.type == "cycle" then
                local row = nextRow(30)
                local opts = c.opts
                if type(opts) == "function" then opts = opts() end
                local txt = label(row, c.label or c.key, 0, 0, innerW - 118, 30, S_TITLE, "ink")
                txt.ZIndex = 64
                local drop = new("TextButton", row, {
                    Position = px(innerW - 112, 2), Size = px(112, 26), BackgroundColor3 = theme.field,
                    BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 66,
                })
                round(drop, 8)
                stroke(drop, "line", 1, 0.25)
                local dropText = label(drop, "", 8, 0, 84, 26, S_CAP, "pale", true)
                dropText.ZIndex = 67
                local dropArrow = label(drop, "▾", 88, 0, 18, 26, S_CAP, "dim", true, center)
                dropArrow.ZIndex = 67
                local function apply()
                    local v = tostring(state[c.key] or "Default")
                    if #v > 12 then v = string.sub(v, 1, 11) .. "…" end
                    dropText.Text = v
                end
                addBind(apply)
                local function step(delta)
                    local list = type(opts) == "table" and opts or {}
                    cycleKey(c.key, list, delta)
                    refresh()
                end
                drop.Activated:Connect(function() step(1) end)
                drop.MouseButton2Click:Connect(function() step(-1) end)
            elseif c.type == "button" then
                local row = nextRow(32)
                local btn = panelButton(row, c.label or "Apply", 0, 1, innerW, 30, true, function()
                    local ok, err = pcall(c.action)
                    if not ok then add("UI", "action failed: " .. tostring(err), true) end
                    refresh()
                end)
                btn.ZIndex = 66
            elseif c.type == "textbox" then
                local row = nextRow(86)
                local txt = label(row, c.label or "Asset ID", 0, 0, innerW, 18, S_CAP, "dim")
                txt.ZIndex = 64
                local box = new("TextBox", row, {
                    Position = px(0, 22), Size = px(innerW, 28), BackgroundColor3 = theme.field,
                    BorderSizePixel = 0, Text = "", PlaceholderText = c.placeholder or "Asset ID",
                    PlaceholderColor3 = theme.dim, TextColor3 = theme.ink, TextSize = S_CAP + 1,
                    Font = FONT, ClearTextOnFocus = false, ZIndex = 66,
                })
                round(box, 8)
                stroke(box, "line", 1, 0.25)
                local bw = math.floor((innerW - 8) / 2)
                local wear = panelButton(row, "Wear", 0, 56, bw, 26, true, function() C.wearCustom(box.Text, false) end)
                local wearAnim = panelButton(row, "Wear animated", bw + 8, 56, bw, 26, false, function() C.wearCustom(box.Text, true) end)
                wear.ZIndex, wearAnim.ZIndex = 66, 66
            end
        end
        panelScroll.CanvasSize = UDim2.fromOffset(0, math.max(0, rowYPos))
        updatePanelPos()
        panelFrame.Visible = true
        anim("panelOpen", 1, 0.18, "outCubic", function(v)
            local e = easeFns.outCubic(clamp01(v))
            fadeGroup(panelFrame, 1 - e)
            local bx = panelFrame:GetAttribute("PanelX") or 0
            local by = panelFrame:GetAttribute("PanelY") or 0
            local side = panelFrame:GetAttribute("PanelSide") or -1
            panelFrame.Position = px(math.round(bx + (1 - e) * 14 * side), math.round(by))
        end)
    end

    local aimControls = {
        { type = "toggle", key = "silent", label = "Silent aim" },
        { type = "toggle", key = "showFov", label = "Show FOV circle" },
        { type = "slider", key = "fovPx", label = "Aim FOV", low = 20, high = 800, step = 10, unit = " px" },
        { type = "slider", key = "maxDistance", label = "Max distance", low = 50, high = 2000, step = 25, unit = " st" },
        { type = "cycle", key = "targetPart", label = "Target part", opts = F.targetPartList },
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
        { type = "cycle", key = "weaponSkinName", label = "Texture", opts = F.weaponSkinList },
        { type = "cycle", key = "weaponMaterial", label = "Material", opts = F.skinMaterialList },
        { type = "toggle", key = "weaponTintOn", label = "Tint" },
        { type = "cycle", key = "weaponTint", label = "Color", opts = F.tintList },
        { type = "toggle", key = "weaponRainbow", label = "Rainbow" },
        { type = "slider", key = "weaponRainbowSpeed", label = "Rainbow speed", low = 0.1, high = 5, step = 0.1, unit = "x" },
    }
    local defs = {}
    local function addDef(t)
        defs[#defs + 1] = t
        return t
    end

    -- Combat (1)
    addDef({ cat = 1, title = "Silent Aim", icon = "◎", key = "silent", controls = aimControls,
        keywords = "aim headshot fov hit chance target",
        subFn = function()
            return string.format("FOV %d px · %s", math.floor(tonumber(state.fovPx) or 200), tostring(state.targetPart or "Auto"))
        end })
    addDef({ cat = 1, title = "Auto Reload", icon = "↻", key = "autoReload", keywords = "weapon ammo reload",
        info = "Automatically reloads the current weapon when the magazine is empty." })
    addDef({ cat = 1, title = "Fling", icon = "✦", key = "fling", controls = flingControls,
        keywords = "fling launch push", info = "Launches nearby players away from you." })
    addDef({ cat = 1, title = "Fling V2", icon = "✧", key = "flingV2", controls = flingControls,
        keywords = "fling orbit aura", info = "Spins nearby players around you with a configurable radius and power." })
    addDef({ cat = 1, title = "Speedhack", icon = "»", key = "speedHack",
        controls = {
            { type = "toggle", key = "speedHack", label = "Enabled" },
            { type = "slider", key = "speedMult", label = "Speed multiplier", low = 10, high = 20, step = 1, unit = "x" },
            { type = "toggle", key = "antiSlowdown", label = "Anti-slowdown" },
        },
        keywords = "speed hack walkspeed multiplier",
        subFn = function() return string.format("%dx · bypass engine", math.floor(tonumber(state.speedMult) or 15)) end })
    addDef({ cat = 1, title = "Anti-Slowdown", icon = "▲", key = "antiSlowdown", keywords = "slow speed" })
    addDef({ cat = 1, title = "Auto Buy", icon = "$", key = "autoBuy",
        controls = {
            { type = "toggle", key = "autoBuy", label = "Enabled" },
            { type = "cycle", key = "autoBuyItem", label = "Item", opts = F.autoBuyList },
        },
        keywords = "shop buy item weapon", subFn = function() return "Item: " .. tostring(state.autoBuyItem or "M9") end })
    addDef({ cat = 1, title = "Auto Hatch", icon = "▣", key = "autoHatch", keywords = "hatch vent egg" })
    addDef({ cat = 1, title = "Interact Hack", icon = "✚", key = "interactHack", keywords = "c4 generators interact" })
    addDef({ cat = 1, title = "Interact Prompts", icon = "!", key = "interactPrompt", keywords = "prompt interact" })

    -- Movement (2)
    addDef({ cat = 2, title = "Walkspeed Bypass", icon = "»", key = "speedOn",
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
    addDef({ cat = 2, title = "Noclip", icon = "◇", key = "noclip", keywords = "clip wall ghost" })
    addDef({ cat = 2, title = "Fly", icon = "△", key = "fly",
        controls = {
            { type = "toggle", key = "fly", label = "Enabled" },
            { type = "slider", key = "flySpeed", label = "Fly speed", low = 5, high = 100, step = 5 },
        },
        keywords = "fly flight hover",
        info = "WASD / camera to move, Space to rise, Ctrl or Shift to descend. Collision is restored when you turn it off." })
    addDef({ cat = 2, title = "Anti AFK", icon = "☺", key = "antiAfk", keywords = "afk idle kick" })
    addDef({ cat = 2, title = "Humanoid Spoof", icon = "◈", key = "spoof", keywords = "spoof walkspeed humanoid" })

    -- Render (3)
    addDef({ cat = 3, title = "Sakura ESP", icon = "◉", key = "esp", controls = espControls,
        keywords = "esp box boxes tracer flower sakura chams",
        subFn = function()
            local parts = {}
            if state.boxes then parts[#parts + 1] = "boxes" end
            if state.tracers then parts[#parts + 1] = "tracers" end
            if state.flower then parts[#parts + 1] = "flower" end
            return #parts > 0 and table.concat(parts, " · ") or "ESP overlay"
        end })
    addDef({ cat = 3, title = "ESP Boxes", icon = "▢", key = "boxes", keywords = "esp box" })
    addDef({ cat = 3, title = "Tracers", icon = "／", key = "tracers", keywords = "esp line tracer" })
    addDef({ cat = 3, title = "Team Labels", icon = "≡", key = "team", keywords = "esp team name" })
    addDef({ cat = 3, title = "Sakura Flower", icon = "✿", key = "flower", keywords = "esp flower sakura" })
    addDef({ cat = 3, title = "Chams", icon = "◧", key = "chams",
        controls = {
            { type = "toggle", key = "chams", label = "Enabled" },
            { type = "toggle", key = "chamsWalls", label = "Through walls" },
        },
        keywords = "chams highlight walls" })
    addDef({ cat = 3, title = "Chams Walls", icon = "◨", key = "chamsWalls", keywords = "chams walls" })
    addDef({ cat = 3, title = "Fullbright", icon = "☀", key = "fullbright", controls = worldControls, keywords = "light bright night" })
    addDef({ cat = 3, title = "No Fog", icon = "≋", key = "noFog", controls = worldControls, keywords = "fog weather" })
    addDef({ cat = 3, title = "Camera FOV", icon = "◌", cycle = "camFov", opts = { 60, 70, 80, 90, 100, 110, 120 },
        controls = worldControls, keywords = "camera fov view",
        subFn = function() return tostring(state.camFov or 70) .. "°" end })
    addDef({ cat = 3, title = "SCP ESP", icon = "◈", key = "scpEsp",
        controls = {
            { type = "toggle", key = "scpEsp", label = "Enabled" },
            { type = "toggle", key = "scpEspNames", label = "SCP name tags" },
        },
        keywords = "scp esp" })
    addDef({ cat = 3, title = "SCP Names", icon = "☰", key = "scpEspNames", keywords = "scp names esp" })
    addDef({ cat = 3, title = "Weapon Skins", icon = "✎", key = "weaponSkin", controls = weaponControls,
        keywords = "weapon skin texture material tint rainbow",
        subFn = function() return tostring(state.weaponSkinName or "Obsidian") .. " · " .. tostring(state.weaponMaterial or "Default") end })

    -- Player (4)
    addDef({ cat = 4, title = "Walkspeed Bypass", icon = "»", key = "speedOn",
        controls = {
            { type = "toggle", key = "speedOn", label = "Enabled" },
            { type = "slider", key = "speed", label = "Walkspeed", low = MIN_SPEED, high = MAX_SPEED, step = 1, unit = " st/s" },
            { type = "toggle", key = "spoof", label = "Spoof humanoid" },
        },
        keywords = "speed walkspeed player",
        subFn = function() return string.format("%d st/s", math.floor(tonumber(state.speed) or 44)) end })
    addDef({ cat = 4, title = "Noclip", icon = "◇", key = "noclip", keywords = "clip wall player" })
    addDef({ cat = 4, title = "Fly", icon = "△", key = "fly",
        controls = {
            { type = "toggle", key = "fly", label = "Enabled" },
            { type = "slider", key = "flySpeed", label = "Fly speed", low = 5, high = 100, step = 5 },
        },
        keywords = "fly flight player" })
    addDef({ cat = 4, title = "Anti AFK", icon = "☺", key = "antiAfk", keywords = "afk player" })
    addDef({ cat = 4, title = "Humanoid Spoof", icon = "◈", key = "spoof", keywords = "spoof humanoid player" })
    addDef({ cat = 4, title = "Reset Movement", icon = "↺", action = function()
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
    for _, tp in ipairs(F.teleportLocations) do
        addDef({ cat = 5, title = tp[1], icon = "➜", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end,
            keywords = "teleport location " .. string.lower(tp[1]), sub = "Click to teleport",
            controls = { { type = "info", label = "Teleport to " .. tp[1] },
                { type = "button", label = "Teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end } } })
    end
    for _, tp in ipairs(F.teleportSCPs) do
        addDef({ cat = 5, title = tp[1], icon = "☣", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end,
            keywords = "teleport scp chamber " .. string.lower(tp[1]), sub = "SCP chamber",
            controls = { { type = "info", label = "Teleport to " .. tp[1] },
                { type = "button", label = "Teleport", action = function() F.advancedTeleport(tp[2], tp[3], tp[4]) end } } })
    end

    -- Extra (6)
    addDef({ cat = 6, title = "SCP ESP", icon = "◈", key = "scpEsp", keywords = "scp esp extra" })
    addDef({ cat = 6, title = "Anti NameTag", icon = "⊘", key = "antiNameTag", keywords = "name tag nametag extra" })
    addDef({ cat = 6, title = "Fall Reducer", icon = "⇩", key = "fallReducer", keywords = "fall damage extra" })
    addDef({ cat = 6, title = "Auto Buy", icon = "$", key = "autoBuy",
        controls = {
            { type = "toggle", key = "autoBuy", label = "Enabled" },
            { type = "cycle", key = "autoBuyItem", label = "Item", opts = F.autoBuyList },
        },
        keywords = "buy item shop extra" })
    addDef({ cat = 6, title = "Auto Hatch", icon = "▣", key = "autoHatch", keywords = "hatch extra" })
    addDef({ cat = 6, title = "Interact Hack", icon = "✚", key = "interactHack", keywords = "interact c4 extra" })
    addDef({ cat = 6, title = "Interact Prompts", icon = "!", key = "interactPrompt", keywords = "prompt interact extra" })
    addDef({ cat = 6, title = "Weapon Tint", icon = "◐", key = "weaponTintOn", controls = weaponControls, keywords = "weapon tint color extra" })
    addDef({ cat = 6, title = "Rainbow Weapon", icon = "◑", key = "weaponRainbow", controls = weaponControls, keywords = "weapon rainbow extra" })

    -- HUD (7)
    addDef({ cat = 7, title = "HUD Overlay", icon = "▤", key = "hudEnabled", keywords = "hud overlay widgets" })
    addDef({ cat = 7, title = "Watermark", icon = "◫", key = "hudWatermark", keywords = "hud watermark" })
    addDef({ cat = 7, title = "ArrayList", icon = "≡", key = "hudArrayList", keywords = "hud arraylist active modules" })
    addDef({ cat = 7, title = "Keybinds Card", icon = "⌨", key = "hudKeybinds", keywords = "hud keybinds" })
    addDef({ cat = 7, title = "Kill Feed", icon = "⚔", key = "hudKillFeed", info = "Shows only kills made by you in the last 30 seconds.", keywords = "hud kill feed" })
    addDef({ cat = 7, title = "Target HUD", icon = "◎", key = "hudTargetHUD", keywords = "hud target health" })
    addDef({ cat = 7, title = "Keystrokes", icon = "▦", key = "hudKeystrokes", keywords = "hud keys keyboard" })
    addDef({ cat = 7, title = "Animate Gradients", icon = "≈", key = "hudAnimate", keywords = "hud animate gradient" })
    addDef({ cat = 7, title = "HUD Theme", icon = "◈", cycle = "hudTheme", opts = HUD.themeList, keywords = "hud theme color" })
    addDef({ cat = 7, title = "Reset Widgets", icon = "↺", action = function() HUD.resetPositions() end, keywords = "hud reset positions widgets" })

    -- Style (8)
    addDef({ cat = 8, title = "SCP-173 Cage", icon = "▣", cycle = "cageSkin", opts = C.cageList, keywords = "skin cage 173 object style" })
    addDef({ cat = 8, title = "SCP Crate", icon = "▤", cycle = "crateSkin", opts = C.crateList, keywords = "skin crate object style" })
    addDef({ cat = 8, title = "SCP-096 Bag", icon = "◈", cycle = "bagSkin", opts = C.bagList, keywords = "skin bag 096 style" })
    addDef({ cat = 8, title = "Back Item", icon = "✿", cycle = "backItem", opts = C.backList,
        controls = {
            { type = "cycle", key = "backItem", label = "Item", opts = C.backList },
            { type = "toggle", key = "backHideHair", label = "Hide hair" },
            { type = "toggle", key = "backHideClothes", label = "Hide clothes" },
            { type = "button", label = "Rotate back", action = function() C.rotateBack() end },
            { type = "button", label = "Clear back", action = function()
                C.clearBack()
                state.backItem, state.backHideHair, state.backHideClothes = "None", false, false
            end },
        }, keywords = "back accessory style" })
    addDef({ cat = 8, title = "Hide Hair", icon = "◌", key = "backHideHair", keywords = "back hair style" })
    addDef({ cat = 8, title = "Hide Clothes", icon = "◍", key = "backHideClothes", keywords = "back clothes style" })
    addDef({ cat = 8, title = "Custom Back", icon = "+", keywords = "custom back asset id style",
        info = "Wear any Roblox catalog asset on your back as a static or animated accessory.",
        controls = { { type = "textbox", label = "Roblox asset ID", placeholder = "Catalog asset ID" } } })
    addDef({ cat = 8, title = "Kill Effects", icon = "✦", key = "killFxMaster",
        controls = {
            { type = "toggle", key = "killFxMaster", label = "Enabled" },
            { type = "cycle", key = "killEffect", label = "Kill effect", opts = C.killFxList },
            { type = "toggle", key = "killFxSelf", label = "On self" },
            { type = "toggle", key = "killFxOthers", label = "On others" },
            { type = "button", label = "Test kill effect", action = function() C.testKill() end },
        }, keywords = "kill effect fx death style" })
    addDef({ cat = 8, title = "Kill Effect", icon = "✧", cycle = "killEffect", opts = C.killFxList, keywords = "kill effect style" })
    addDef({ cat = 8, title = "FX On Self", icon = "◉", key = "killFxSelf", keywords = "kill fx self style" })
    addDef({ cat = 8, title = "FX On Others", icon = "◎", key = "killFxOthers", keywords = "kill fx others style" })
    addDef({ cat = 8, title = "C4 Effects", icon = "◈", cycle = "c4Effect", opts = C.c4FxList,
        controls = {
            { type = "cycle", key = "c4Effect", label = "C4 effect", opts = C.c4FxList },
            { type = "toggle", key = "c4OnDeath", label = "Own death" },
            { type = "button", label = "Test C4 effect", action = function() C.testC4() end },
        }, keywords = "c4 explosion effect style" })
    addDef({ cat = 8, title = "C4 On Death", icon = "✹", key = "c4OnDeath", keywords = "c4 death style" })
    addDef({ cat = 8, title = "Particle Aura", icon = "✺", key = "auraEnabled",
        controls = {
            { type = "toggle", key = "auraEnabled", label = "Enabled" },
            { type = "cycle", key = "auraParticle", label = "Particle", opts = C.auraList },
            { type = "cycle", key = "auraColor", label = "Color", opts = C.auraColorList },
        }, keywords = "aura particle effect style",
        subFn = function() return tostring(state.auraParticle or "angel") .. " · " .. tostring(state.auraColor or "White") end })
    addDef({ cat = 8, title = "Aura Particle", icon = "✵", cycle = "auraParticle", opts = C.auraList, keywords = "aura particle style" })
    addDef({ cat = 8, title = "Aura Color", icon = "◐", cycle = "auraColor", opts = C.auraColorList, keywords = "aura color style" })

    -- Settings (9)
    for i, p in ipairs(palettes) do
        addDef({ cat = 9, title = p[1], icon = "◈", keywords = "theme palette color " .. string.lower(p[1]),
            paletteColors = p.colors, selectionFn = function() return state.palette == i end,
            action = function() state.palette = i end,
            subFn = function() return state.palette == i and "Active palette" or "Color palette" end })
    end
    addDef({ cat = 9, title = "FPS Counter", icon = "▤", key = "fps", keywords = "fps counter settings" })
    addDef({ cat = 9, title = "Interface Motion", icon = "≈", key = "motion", keywords = "motion animation settings" })
    addDef({ cat = 9, title = "Banner Sparks", icon = "✦", key = "sparks", keywords = "sparks settings" })
    addDef({ cat = 9, title = "Window Scale", icon = "⤢", keywords = "window scale zoom settings",
        subFn = function() return tostring(math.floor(tonumber(state.zoom) or 85)) .. "%" end,
        controls = { { type = "slider", key = "zoom", label = "Window scale", low = 75, high = 125, step = 5, unit = "%" } } })
    addDef({ cat = 9, title = "Shortcuts", icon = "⌨", keywords = "shortcuts keys settings",
        info = "Right Ctrl — show or hide this menu.\nK — hide or restore the menu.\nRight Shift — toggle the BysterHub HUD overlay.\nRight-click any tile or press its gear to open settings." })
    addDef({ cat = 9, title = "Reset Settings", icon = "↺", keywords = "reset settings defaults",
        info = "Restores every BysterHub setting and theme to its default value.",
        action = function()
            local fresh = cloneDefaults()
            for k in pairs(state) do state[k] = nil end
            for k, v in pairs(fresh) do state[k] = v end
            closeSettings()
            fit(true)
        end })

    -- =========================================================
    -- tiles (3-col grid, gradient cards like the sample)
    -- =========================================================
    local palMap = {}
    for _, p in ipairs(palettes) do palMap[p[1]] = p end

    local function tileApply(entry, v)
        local t = theme
        local def = entry.def
        if entry.palette then
            local a, b = def.paletteColors.accent, def.paletteColors.secondary
            entry.grad.Color = ColorSequence.new(a, b)
            entry.title.TextColor3 = white
            entry.sub.TextColor3 = white
            entry.sub.TextTransparency = 0.12
            entry.line2.TextColor3 = white
            entry.line2.TextTransparency = 0.12
            entry.st.Color = a:Lerp(white, v)
            entry.st.Transparency = lerp(0.3, 0, v)
            entry.badgeBg.BackgroundColor3 = white
            entry.badgeGlyph.TextColor3 = Color3.fromRGB(24, 24, 30)
        else
            local idleA = t.base:Lerp(t.accent, 0.05)
            local idleB = t.base:Lerp(t.accent, 0.13)
            local onA = t.accent:Lerp(t.base, 0.08)
            local onB = t.secondary:Lerp(t.base, 0.16)
            entry.grad.Color = ColorSequence.new(lerpCol(idleA, onA, v), lerpCol(idleB, onB, v))
            entry.title.TextColor3 = lerpCol(t.ink, white, v)
            entry.sub.TextColor3 = lerpCol(t.dim, white, v)
            entry.sub.TextTransparency = lerp(0, 0.08, v)
            entry.st.Color = lerpCol(t.line, t.accent:Lerp(white, 0.35), v)
            entry.st.Transparency = lerp(0.4, 0, v)
            entry.badgeBg.BackgroundColor3 = lerpCol(t.ink, white, v)
            entry.badgeGlyph.TextColor3 = Color3.fromRGB(24, 24, 30)
        end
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
        return def.sub or "Not available"
    end

    local tileSeq = 0
    for _, def in ipairs(defs) do
        tileSeq += 1
        local idx = tileSeq
        local btn = new("TextButton", scroll, {
            Name = def.title, Size = px(CARD_W, CARD_H), BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 4, LayoutOrder = idx,
        })
        round(btn, 12)
        local sc = new("UIScale", btn, { Scale = 1 })
        local grad = new("UIGradient", btn, { Rotation = 90, Color = ColorSequence.new(theme.card, theme.cardTop) })
        local st = new("UIStroke", btn, {
            Thickness = 1, Color = theme.line, Transparency = 0.4,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        local hover = rect(btn, 0, 0, CARD_W, CARD_H, white, 12)
        hover.BackgroundTransparency = 1
        hover.ZIndex = 2
        local isPalette = def.paletteColors ~= nil
        local pal = isPalette and palMap[def.title] or nil
        local title = label(btn, def.title, 10, 7, CARD_W - 20, 20, S_TITLE, "ink", true)
        title.ZIndex = 3
        local sub = label(btn, "", 10, 36, CARD_W - 46, 16, S_CAP, "dim", false)
        sub.ZIndex = 3
        local line2 = nil
        if isPalette then
            sub.Position, sub.Size = px(10, 31), px(CARD_W - 20, 14)
            sub.Text = pal and ("#" .. string.lower(pal[2])) or ""
            sub.Font = FONT_B
            line2 = label(btn, pal and ("#" .. string.lower(pal[3])) or "", 10, 45, CARD_W - 20, 14, S_CAP, "dim", true)
            line2.ZIndex = 3
        end
        local hasSettings = (def.controls ~= nil or def.cycle ~= nil or def.info ~= nil
            or (def.key ~= nil and type(state[def.key]) == "boolean"))
        local badge = new("TextButton", btn, {
            Position = px(CARD_W - 32, 34), Size = px(22, 22), BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 6,
        })
        round(badge, 7)
        local badgeGlyph = label(badge, isPalette and "0" or "⚙", 0, 0, 22, 22, S_CAP + 1, "onAccent", true, center)
        badgeGlyph.ZIndex = 7
        local entry = {
            def = def, tile = btn, grad = grad, st = st, hover = hover, title = title, sub = sub,
            line2 = line2 or sub, badge = badge, badgeGlyph = badgeGlyph, badgeBg = badge,
            palette = isPalette, hasSettings = hasSettings, visible = true, press = false,
        }
        if isPalette then
            local num = 1
            for pi, p in ipairs(palettes) do if p[1] == def.title then num = pi; break end end
            badge.Text = ""
            badgeGlyph.Text = tostring(num)
            badge.AutoButtonColor = false
        end
        tiles[#tiles + 1] = entry

        btn.MouseEnter:Connect(function()
            anim("tileHover" .. idx, 1, 0.1, "outCubic", function(v)
                hover.BackgroundTransparency = 1 - 0.08 * v
            end)
        end)
        btn.MouseLeave:Connect(function()
            anim("tileHover" .. idx, 0, 0.12, "outCubic", function(v)
                hover.BackgroundTransparency = 1 - 0.08 * v
            end)
            if entry.press then
                entry.press = false
                anim("tilePress" .. idx, 1, 0.12, "outCubic", function(v) sc.Scale = 0.97 + 0.03 * v end)
            end
        end)
        btn.MouseButton1Down:Connect(function()
            entry.press = true
            anim("tilePress" .. idx, 0, 0.08, "outCubic", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.MouseButton1Up:Connect(function()
            entry.press = false
            anim("tilePress" .. idx, 1, 0.12, "outCubic", function(v) sc.Scale = 0.97 + 0.03 * v end)
        end)
        btn.Activated:Connect(function()
            if def.key and type(state[def.key]) == "boolean" then
                state[def.key] = not state[def.key]
                refresh()
            elseif def.cycle then
                cycleKey(def.key or def.cycle, def.opts, 1)
                refresh()
            elseif def.action then
                local ok, err = pcall(def.action)
                if not ok then add("UI", "action failed: " .. tostring(err), true) end
                refresh()
            else
                openSettings(def)
            end
        end)
        btn.MouseButton2Click:Connect(function()
            if hasSettings then openSettings(def) end
        end)
        if hasSettings and not isPalette then
            badge.Activated:Connect(function() openSettings(def) end)
        else
            badge.Active = false
        end
    end

    -- =========================================================
    -- active functions: diff state, animate rows in/out
    -- =========================================================
    local wantedCount = 0

    local function collectActive()
        local list, seen = {}, {}
        for _, def in ipairs(defs) do
            local k = def.key
            if k and not seen[k] and type(state[k]) == "boolean" then
                seen[k] = true
                if state[k] then list[#list + 1] = def end
            end
        end
        return list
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
            row.frame.Position = px(0, math.floor(row.y + 0.5))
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

    rebuildActive = function(first)
        local list = collectActive()
        wantedCount = #list
        local wants = {}
        for _, def in ipairs(list) do wants[def.key] = def end
        for key, row in pairs(activeMap) do
            if not wants[key] and not row.closing then
                row.closing = true
                activeClosing += 1
                anim("arow_" .. key, 0, 0.2, "inOutCubic", row.apply)
            end
        end
        for _, def in ipairs(list) do
            local row = activeMap[def.key]
            if row then
                if row.closing then
                    row.closing = false
                    activeClosing = math.max(0, activeClosing - 1)
                    anim("arow_" .. def.key, 1, 0.2, "outCubic", row.apply)
                end
            else
                makeActiveRow(def, first)
            end
        end
        if first then
            setCountDisplay(#list)
            channels.activeCount = { cur = #list, target = #list, from = #list, t = 0, dur = 0, active = false }
            channels.activeCount.set = setCountDisplay
            emptyLabel.Visible = #list == 0
            emptyLabel.TextTransparency = #list == 0 and 0 or 1
            channels.emptyFade = { cur = #list == 0 and 1 or 0, target = #list == 0 and 1 or 0, from = 0, t = 0, dur = 0, active = false }
            channels.emptyFade.set = function(v)
                emptyLabel.Visible = v > 0.01
                emptyLabel.TextTransparency = 1 - v
            end
        else
            anim("activeCount", #list, 0.22, "outCubic", setCountDisplay)
            anim("emptyFade", (#list == 0 and activeClosing == 0) and 1 or 0, 0.2, "outCubic", function(v)
                emptyLabel.Visible = v > 0.01
                emptyLabel.TextTransparency = 1 - v
            end)
        end
    end

    -- =========================================================
    -- filtering + tile visuals
    -- =========================================================
    updateCategoryRows = function()
        local q = searchBox and string.lower(searchBox.Text or "") or ""
        for i, catRow in ipairs(categoryRows) do
            local selected = (i == activeCat) and q == ""
            anim("catActive" .. i, selected and 1 or 0, 0.2, "outCubic", catRow.bind)
        end
    end

    applyFilter = function(animate)
        local q = searchBox and string.lower(searchBox.Text or "") or ""
        local order, visibleCount = 0, 0
        for _, entry in ipairs(tiles) do
            local def = entry.def
            local hay = string.lower(def.title .. " " .. (def.keywords or "") .. " " .. (cats[def.cat] and cats[def.cat].name or ""))
            local show = (q == "" and def.cat == activeCat) or (q ~= "" and string.find(hay, q, 1, true) ~= nil)
            if entry.visible ~= show then
                entry.visible = show
                entry.tile.Visible = show
            end
            if show then
                order += 1
                visibleCount += 1
                entry.tile.LayoutOrder = order
            end
        end
        searchCount.Text = q ~= "" and (tostring(visibleCount) .. " found") or ""
        updateCategoryRows()
        if animate then
            resetScroll(mainScroll)
            contentIn(8)
        end
    end

    updateTiles = function()
        for idx, entry in ipairs(tiles) do
            local def = entry.def
            local target = tileTarget(entry)
            local key = "tileVis_" .. idx
            local c = channels[key]
            if not c then
                anim(key, target, 0, "outCubic", function(v) tileApply(entry, v) end)
            elseif c.target ~= target then
                anim(key, target, 0.2, "outCubic", function(v) tileApply(entry, v) end)
            end
            if not entry.palette then
                local text = subTextFor(def)
                if entry.sub.Text ~= text then entry.sub.Text = text end
            end
        end
    end

    -- =========================================================
    -- refresh
    -- =========================================================
    refresh = function()
        local nextTheme = palettes[state.palette] and palettes[state.palette].colors or palettes[1].colors
        local themeChanged = nextTheme ~= theme
        if themeChanged then
            theme = nextTheme
            for _, b in ipairs(paints) do b[1][b[2]] = theme[b[3]] end
            applyEspTheme(theme)
            if marker then marker.Color = theme.accent end
            if fovRing then fovRing.Color = theme.accent end
            if fovRingGui then
                local s = fovRingGui:FindFirstChildOfClass("UIStroke")
                if s then s.Color = theme.accent end
            end
            if markerGui then
                local s = markerGui:FindFirstChildOfClass("UIStroke")
                if s then s.Color = theme.accent end
            end
        end
        tabGrad.Color = ColorSequence.new(theme.accent, theme.secondary)
        countGrad.Color = ColorSequence.new(theme.accent, theme.secondary)
        scroll.ScrollBarImageColor3 = theme.accent
        activeScroll.ScrollBarImageColor3 = theme.accent
        if panelContent then panelContent.ScrollBarImageColor3 = theme.accent end
        searchBox.PlaceholderColor3 = theme.dim
        searchBox.TextColor3 = theme.ink
        searchCount.TextColor3 = theme.dim
        fpsLabel.TextColor3 = theme.dim
        magStroke.Color = theme.dim
        magHandle.BackgroundColor3 = theme.dim
        fpsLabel.Visible = state.fps and true or false
        pcall(applyState)
        local binds = panelBinds
        for _, f in ipairs(binds) do pcall(f) end
        if themeChanged then
            for idx, entry in ipairs(tiles) do
                local c = channels["tileVis_" .. idx]
                tileApply(entry, c and c.cur or tileTarget(entry))
            end
            for _, row in ipairs(activeRows) do styleActiveRow(row) end
        end
        updateTiles()
        rebuildActive(false)
        updateCategoryRows()
        fit(false)
    end
    refreshMenu = refresh

    -- =========================================================
    -- window modes, drag, wheel, hotkeys, tick
    -- =========================================================
    local function applyOpen(v)
        v = clamp01(v)
        fadeGroup(window, 1 - v)
        windowScale.Scale = fitScale * (0.95 + 0.05 * v)
        if v <= 0.002 and (channels.open.target or 0) == 0 then
            window.Visible = false
        end
    end
    channels.open.set = applyOpen

    setMode = function(nextMode)
        local newMode = nextMode or "open"
        if mode == newMode then return end
        mode = newMode
        if mode == "open" then
            window.Visible = true
            anim("open", 1, 0.22, "outCubic", applyOpen)
        else
            closeSettingsNow()
            if searchBox then pcall(function() searchBox:ReleaseFocus() end) end
            anim("open", 0, 0.16, "inCubic", applyOpen)
        end
    end

    local function insideGui(gui, pos)
        if not gui then return false end
        local p, s = gui.AbsolutePosition, gui.AbsoluteSize
        return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
    end

    window.InputBegan:Connect(function(input)
        if not pointer(input) or not origin or drag or sliderDrag then return end
        local pos = Vector2.new(input.Position.X, input.Position.Y)
        local rel = pos - window.AbsolutePosition
        local rx, ry = rel.X / math.max(0.01, fitScale), rel.Y / math.max(0.01, fitScale)
        local blocked = insideGui(searchFrame, pos) or insideGui(paletteBtn, pos) or insideGui(settingsBtn, pos)
        local onTop = ry < TOPBAR and not blocked
        local onBrand = rx < SIDEBAR and ry < 84
        if onTop or onBrand then
            stopChannel("winSnapX")
            stopChannel("winSnapY")
            drag = { input = input, start = pos, origin = origin, moved = false }
        end
    end)

    trackConn(UserInputService.InputChanged:Connect(function(input)
        if drag and matches(drag.input, input) then
            local pos = Vector2.new(input.Position.X, input.Position.Y)
            local delta = pos - drag.start
            if math.abs(delta.X) > 1 or math.abs(delta.Y) > 1 then drag.moved = true end
            place(drag.origin.X + delta.X, drag.origin.Y + delta.Y)
        elseif sliderDrag and matches(sliderDrag.input, input) then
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
            anim("winSnapX", tx, 0.22, "inOutCubic", function(v) place(v, origin.Y) end)
        end
        if math.abs(ty - origin.Y) > 0.5 then
            anim("winSnapY", ty, 0.22, "inOutCubic", function(v) place(origin.X, v) end)
        end
        local spanX, spanY = size.X - w, size.Y - h
        state.menuNX = spanX > 1 and clamp01(tx / spanX) or 0
        state.menuNY = spanY > 1 and clamp01(ty / spanY) or 0
    end

    local function releasePointer(input)
        if ended(drag, input) then finishDrag() end
        if ended(sliderDrag, input) then finishSlider() end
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

    local elapsed, frames, interval, sinceTiles = 0, 0, 0.5, 0
    menuTick = function(dt)
        stepAnim(dt)
        stepScrolls(dt)
        layoutActive(dt)
        elapsed += dt
        frames += 1
        interval += dt
        sinceTiles += dt
        if interval >= 0.5 then
            local fps = math.floor(frames / interval + 0.5)
            if fpsLabel then fpsLabel.Text = tostring(fps) .. " FPS" end
            frames, interval = 0, 0
        end
        if sinceTiles >= 0.35 then
            sinceTiles = 0
            updateTiles()
        end
    end

    anim("tabY", rowY(1), 0, "outCubic", function(v) tabPill.Position = px(12, v) end)
    rebuildActive(true)
    refresh()
    applyFilter(false)
    setMode("open")
    if not origin then fit(true) end
    return true
end
return buildMenu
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

local okMenu, menuErr = pcall(buildMenu)
if not okMenu then
    add("UI", "menu build failed: " .. tostring(menuErr), true)
    menuGui = nil
    menuBuilt = false
end
menuBuilt = okMenu and menuGui ~= nil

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
    -- Anti-Slowdown (IxaHub): keep real WalkSpeed at least 16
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
