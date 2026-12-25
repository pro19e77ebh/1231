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
local gethuiFn = resolveApi("gethui")
local HAS_FILES = type(writefileFn) == "function" and type(readfileFn) == "function"
    and type(isfileFn) == "function" and type(isfolderFn) == "function"
    and type(makefolderFn) == "function"

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

--==============================================================
-- log
--==============================================================
local LOG_FILE = "byster_swaga.log"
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
    streamer = false, streamerName = "SwagaUser", streamerLevel = "999",
}
local state = {}
for k, v in pairs(UI_DEFAULTS) do state[k] = v end
local DEFAULTS = UI_DEFAULTS

;ENGINE = (function()
local function notify(msg, dur)
    pcall(add, "SWAGA", tostring(msg))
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
    self.fakeName = "SwagaUser"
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
    str("streamerName", "SwagaUser", function(v) st:setFakeName(v) end)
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
    local backList = { "None" }
    if Back and Back.Names then
        for _, n in ipairs(Back.Names()) do backList[#backList + 1] = n end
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
        backList = backList,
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

    local function resetAnimCur(key, value)
        value = value or 0
        local c = channels[key]
        if not c then
            c = { cur = value, target = value, from = value, t = 0, dur = 0, active = false, delay = 0 }
            channels[key] = c
        else
            c.cur, c.from, c.target = value, value, value
            c.t, c.dur, c.active, c.delay = 0, 0, false, 0
            c.done = nil
        end
        for i = #activeKeys, 1, -1 do
            if activeKeys[i] == key then table.remove(activeKeys, i); break end
        end
        return c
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

    local function protectGui(gui)
        local okSyn, synTbl = pcall(resolveApi, "syn")
        if okSyn and type(synTbl) == "table" and type(synTbl.protect_gui) == "function" then
            if pcall(synTbl.protect_gui, gui) then return end
        end
        for _, name in ipairs({ "protect_gui", "protectgui" }) do
            local fn = resolveApi(name)
            if type(fn) == "function" then
                if pcall(fn, gui) then return end
            end
        end
    end

    local function menuParents()
        local list = {}
        if type(gethuiFn) == "function" then
            local ok, h = pcall(gethuiFn)
            if ok and typeof(h) == "Instance" then list[#list + 1] = h end
        end
        local okCg, cg = pcall(function() return game:GetService("CoreGui") end)
        if okCg and cg then list[#list + 1] = cg end
        local ok, pg = pcall(function() return LP:FindFirstChildOfClass("PlayerGui") end)
        if ok and pg then list[#list + 1] = pg end
        return list
    end

    -- Try each parent in order (hidden gethui container first) until the
    -- ScreenGui actually parents; the first working one wins.
    local function createMenuGui()
        for _, parent in ipairs(menuParents()) do
            local okOld, old = pcall(function() return parent:FindFirstChild("BysterSCP") end)
            if okOld and old then pcall(function() old:Destroy() end) end
            local okNew, gui = pcall(function()
                local g = Instance.new("ScreenGui")
                g.Name = "BysterSCP"
                g.ResetOnSpawn = false
                g.IgnoreGuiInset = true
                g.DisplayOrder = 150
                g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
                g.Parent = parent
                return g
            end)
            if okNew and gui then
                protectGui(gui)
                return gui
            end
        end
        return nil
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
    local activeScroll, activeRowW, emptyLabel, countBadge, countGrad, countLabel
    local scroll, mainScroll, gridLayout
    local searchBox, searchCount, magStroke, magHandle
    local tabPill, tabGrad, content, windowBgStroke
    local closeSettingsNow, closeSettings, ensurePanel, insideGui
    local P = {
        binds = {}, sliderFx = {}, btnRegistry = {},
        headH = 46, curH = 100, gen = 0, fxClock = 0, innerW = PANEL_W - 30,
    }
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
        menuGui = createMenuGui()
        if not menuGui then return false end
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
        label(brand, "v" .. VERSION, 85, 47, SIDEBAR - 92, 16, S_CAP, "dim")

        -- categories
        local ROW_STEP = 46
        local ROW_HH = 42
        local rowTop = 100
        local function rowY(index)
            if index <= 6 then return rowTop + (index - 1) * ROW_STEP end
            return rowTop + 6 * ROW_STEP + 26 + (index - 7) * ROW_STEP
        end

        label(sidebar, "MAIN", 20, 86, 120, 14, S_CAP, "dim", true)
        label(sidebar, "OTHER", 20, rowTop + 6 * ROW_STEP + 8, 120, 14, S_CAP, "dim", true)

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
        if not P.frame then return end
        local size = viewSize()
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local pw = PANEL_W * fitScale
        local ph = (P.frame:GetAttribute("PanelHeight") or 300) * fitScale
        local px1 = ox - pw - 12
        local side = -1
        if px1 < 8 then
            px1 = ox + W * fitScale + 12
            side = 1
        end
        local naturalX, naturalY = px1, oy + 16
        local tx, ty = naturalX, naturalY
        if P.manual then
            tx += P.manual.dx or 0
            ty += P.manual.dy or 0
        end
        tx = math.clamp(tx, 8, math.max(8, size.X - pw - 8))
        ty = math.clamp(ty, 8, math.max(8, size.Y - ph - 8))
        P.frame:SetAttribute("PanelX", tx)
        P.frame:SetAttribute("PanelY", ty)
        P.frame:SetAttribute("PanelSide", side)
        local openC = channels.panelOpen
        local openE = clamp01(openC and openC.cur or 0)
        if P.scale and not (openC and openC.active) then P.scale.Scale = fitScale end
        local slide = (1 - easeFns.outQuart(openE)) * 16 * side
        P.frame.Position = UDim2.fromOffset(math.round(tx + slide), math.round(ty))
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
        if P.frame and P.frame.Visible then updatePanelPos() end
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
        local btnGrad, btnStroke = nil, nil
        if filled then
            btnGrad = gradient(btn, theme.accent, theme.secondary, 0)
        else
            btnStroke = stroke(btn, "line", 1, 0.3)
        end
        local txt = label(btn, text, 0, 0, w, h, S_CAP + 1, filled and "onAccent" or "ink", true, center)
        txt.ZIndex = 67
        local sc = new("UIScale", btn, { Scale = 1 })
        pbtnSeq += 1
        local key = "pbtn_" .. pbtnSeq
        P.btnRegistry[#P.btnRegistry + 1] = { btn = btn, filled = filled, grad = btnGrad, stroke = btnStroke, txt = txt, key = key }
        btn.MouseEnter:Connect(function()
            anim(key .. "h", 1, 0.12, "outQuart", function(v)
                if filled then
                    btn.BackgroundColor3 = theme.accent:Lerp(white, 0.12 * v)
                    if btnGrad then btnGrad.Color = ColorSequence.new(theme.accent:Lerp(white, 0.12 * v), theme.secondary:Lerp(white, 0.12 * v)) end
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
                    if btnGrad then btnGrad.Color = ColorSequence.new(theme.accent:Lerp(white, 0.12 * v), theme.secondary:Lerp(white, 0.12 * v)) end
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

    P.layout = function(h)
        P.curH = math.max(90, h)
        if not P.frame then return end
        local hh = P.curH
        P.frame:SetAttribute("PanelHeight", hh)
        P.frame.Size = UDim2.fromOffset(PANEL_W, hh)
        if P.card then P.card.Size = UDim2.fromOffset(PANEL_W, hh) end
        if P.shadow then P.shadow.Size = UDim2.fromOffset(PANEL_W, hh) end
        local bodyH = math.max(44, hh - P.headH)
        if P.body then P.body.Size = UDim2.fromOffset(PANEL_W, bodyH) end
        if P.scroll then
            P.scroll.Size = UDim2.fromOffset(PANEL_W - 24, math.max(16, bodyH - 20))
        end
    end

    P.applyOpen = function(v)
        if not P.frame then return end
        local e = clamp01(v)
        if P.card then fadeGroup(P.card, 1 - e) end
        if P.shadow then P.shadow.BackgroundTransparency = 0.45 + (1 - e) * 0.55 end
        if P.scale then P.scale.Scale = fitScale * (0.94 + 0.06 * v) end
        local bx = P.frame:GetAttribute("PanelX") or 0
        local by = P.frame:GetAttribute("PanelY") or 0
        local side = P.frame:GetAttribute("PanelSide") or -1
        local slide = (1 - easeFns.outQuart(e)) * 16 * side
        P.frame.Position = UDim2.fromOffset(math.round(bx + slide), math.round(by))
        if v <= 0.002 and (channels.panelOpen.target or 0) == 0 then
            P.frame.Visible = false
            P.manual = nil
            P.drag = nil
        end
    end

    ensurePanel = function()
        if P.frame then return end
        P.frame = group(viewport, 0, 0, PANEL_W, 100)
        P.frame.Name = "SettingsPanel"
        P.frame.ZIndex = 60
        P.frame.Visible = false
        P.frame.Active = true
        P.frame.ClipsDescendants = false
        P.frame.BackgroundTransparency = 1
        P.frame.GroupTransparency = 0
        P.scale = new("UIScale", P.frame, { Scale = 1 })
        P.frame:SetAttribute("PanelHeight", 100)
        P.frame:SetAttribute("PanelX", 0)
        P.frame:SetAttribute("PanelY", 0)
        P.frame:SetAttribute("PanelSide", -1)

        P.shadow = new("Frame", P.frame, {
            Name = "PanelShadow", Position = UDim2.fromOffset(0, 6),
            Size = UDim2.fromOffset(PANEL_W, 100), BackgroundColor3 = theme.shade, BackgroundTransparency = 0.45,
            BorderSizePixel = 0, ZIndex = 1, Active = false,
        })
        round(P.shadow, 12)

        P.card = group(P.frame, 0, 0, PANEL_W, 100)
        P.card.Name = "PanelCard"
        P.card.ZIndex = 2
        P.card.Active = true
        P.card.ClipsDescendants = true
        P.card.BackgroundTransparency = 0
        P.card.BackgroundColor3 = theme.base
        round(P.card, 12)
        P.glow = new("UIStroke", P.card, {
            Thickness = 3, Transparency = 0.86, Color = theme.accent, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        P.stroke = new("UIStroke", P.card, {
            Thickness = 1, Transparency = 0.3, Color = theme.line, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })

        -- header: gradient accent -> secondary, top corners come from the outer card clip
        P.header = new("Frame", P.card, {
            Name = "PanelHeader", Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(PANEL_W, P.headH), BackgroundColor3 = theme.accent,
            BorderSizePixel = 0, ZIndex = 62, Active = true,
        })
        P.headerGrad = new("UIGradient", P.header, {
            Rotation = 0, Color = ColorSequence.new(theme.accent, theme.secondary),
        })

        P.badge = new("Frame", P.header, {
            Name = "HeaderBadge", Position = UDim2.fromOffset(10, (P.headH - 28) / 2), Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = white, BackgroundTransparency = 0.82, BorderSizePixel = 0,
            ZIndex = 63, Active = false,
        })
        round(P.badge, 9)
        P.badgeGlow = new("UIStroke", P.badge, {
            Thickness = 2, Transparency = 1, Color = white, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        })
        P.badgeSc = new("UIScale", P.badge, { Scale = 1 })
        P.headIcon = makeIcon(P.badge, "settings", 20)
        P.headIcon.holder.AnchorPoint = Vector2.new(0.5, 0.5)
        P.headIcon.holder.Position = UDim2.fromScale(0.5, 0.5)
        P.headIcon.holder.Size = UDim2.fromOffset(20, 20)
        P.headIcon.holder.ZIndex = 64
        P.headIcon.img.ZIndex = 64
        P.headIcon.fallback.ZIndex = 64
        P.headIcon.setColor(theme.onAccent)
        P.badge.MouseEnter:Connect(function()
            anim("pHeadBadge", 1, 0.14, "outQuart", function(v)
                if P.badge then
                    P.badge.BackgroundTransparency = 0.82 - 0.18 * v
                    P.badgeSc.Scale = 1 + 0.07 * v
                    P.badgeGlow.Transparency = 1 - 0.5 * v
                end
            end)
        end)
        P.badge.MouseLeave:Connect(function()
            anim("pHeadBadge", 0, 0.16, "outQuart", function(v)
                if P.badge then
                    P.badge.BackgroundTransparency = 0.82 - 0.18 * v
                    P.badgeSc.Scale = 1 + 0.07 * v
                    P.badgeGlow.Transparency = 1 - 0.5 * v
                end
            end)
        end)

        P.titlePrev = label(P.header, "", 46, 0, PANEL_W - 94, P.headH, S_TITLE + 1, "onAccent", true, center)
        P.titlePrev.ZIndex = 64
        P.titlePrev.TextTransparency = 1
        P.title = label(P.header, "", 46, 0, PANEL_W - 94, P.headH, S_TITLE + 1, "onAccent", true, center)
        P.title.ZIndex = 65
        P.title.TextTransparency = 0

        P.closeBtn = new("TextButton", P.header, {
            Name = "PanelClose", Position = UDim2.fromOffset(PANEL_W - 39, (P.headH - 30) / 2), Size = UDim2.fromOffset(30, 30),
            BackgroundColor3 = white, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "×",
            TextSize = S_HEAD, Font = FONT_B, TextColor3 = theme.onAccent, AutoButtonColor = false, ZIndex = 66,
        })
        round(P.closeBtn, 9)
        local closeSc = new("UIScale", P.closeBtn, { Scale = 1 })
        local function closeHoverCur()
            local hc = channels.pHeadClose
            return hc and hc.cur or 0
        end
        local function closePressCur()
            local pc = channels.pHeadCloseP
            return pc and pc.cur or 1
        end
        local function applyCloseScale()
            if closeSc then closeSc.Scale = (1 + 0.1 * closeHoverCur()) * (0.94 + 0.06 * closePressCur()) end
        end
        P.closeBtn.MouseEnter:Connect(function()
            anim("pHeadClose", 1, 0.12, "outQuart", function(v)
                if P.closeBtn then
                    P.closeBtn.BackgroundTransparency = 1 - 0.16 * v
                    applyCloseScale()
                end
            end)
        end)
        P.closeBtn.MouseLeave:Connect(function()
            anim("pHeadClose", 0, 0.16, "outQuart", function(v)
                if P.closeBtn then
                    P.closeBtn.BackgroundTransparency = 1 - 0.16 * v
                    applyCloseScale()
                end
            end)
        end)
        P.closeBtn.MouseButton1Down:Connect(function()
            anim("pHeadCloseP", 0, 0.07, "outQuart", function(v)
                applyCloseScale()
            end)
        end)
        P.closeBtn.MouseButton1Up:Connect(function()
            anim("pHeadCloseP", 1, 0.14, "outBack", function(v)
                applyCloseScale()
            end)
        end)
        P.closeBtn.Activated:Connect(function() closeSettings() end)

        P.divider = new("Frame", P.card, {
            Name = "PanelDivider", Position = UDim2.fromOffset(0, P.headH - 1), Size = UDim2.fromOffset(PANEL_W, 1),
            BackgroundColor3 = theme.accent, BackgroundTransparency = 0.68, BorderSizePixel = 0,
            ZIndex = 63, Active = false,
        })

        P.body = new("Frame", P.card, {
            Name = "PanelBody", Position = UDim2.fromOffset(0, P.headH), Size = UDim2.fromOffset(PANEL_W, 54),
            BackgroundColor3 = theme.surface, BackgroundTransparency = 0,
            BorderSizePixel = 0, ZIndex = 61, Active = false,
        })

        P.scroll = new("ScrollingFrame", P.body, {
            Name = "PanelScroll", Position = UDim2.fromOffset(12, 10),
            Size = UDim2.fromOffset(PANEL_W - 24, 34), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 3, ScrollBarImageColor3 = theme.accent,
            CanvasSize = UDim2.fromOffset(0, 0), ScrollingEnabled = false, ClipsDescendants = true, ZIndex = 64,
            ScrollingDirection = Enum.ScrollingDirection.Y,
        })
        P.scrollState = addScroll(P.scroll, "panel")

        -- drag the panel by its header with the same pointer matching as the window
        P.header.InputBegan:Connect(function(input)
            if not pointer(input) or P.drag or drag or sliderDrag then return end
            local pos = Vector2.new(input.Position.X, input.Position.Y)
            if P.closeBtn and insideGui(P.closeBtn, pos) then return end
            stopChannel("winSnapX")
            stopChannel("winSnapY")
            P.drag = {
                itype = input.UserInputType, start = pos,
                origin = Vector2.new(P.frame:GetAttribute("PanelX") or 0, P.frame:GetAttribute("PanelY") or 0),
                moved = false,
            }
        end)

        P.layout(100)
        channels.panelOpen = { cur = 0, target = 0, from = 0, t = 0, dur = 0, active = false, delay = 0, set = P.applyOpen }
        channels.panelHeight = { cur = 100, target = 100, from = 100, t = 0, dur = 0, active = false, delay = 0,
            set = function(h)
                P.layout(h)
                updatePanelPos()
            end }
    end

    closeSettingsNow = function()
        P.gen += 1
        if P.frame then
            for _, k in ipairs({ "panelOpen", "panelHeight", "panelMorphOut", "panelMorphIn", "panelTitleFade" }) do
                local c = channels[k]
                if c then
                    c.cur, c.from, c.target = 0, 0, 0
                    c.active = false
                    c.done = nil
                    for i = #activeKeys, 1, -1 do
                        if activeKeys[i] == k then table.remove(activeKeys, i); break end
                    end
                end
            end
            P.frame.Visible = false
            if P.card then fadeGroup(P.card, 1) end
            if P.shadow then P.shadow.BackgroundTransparency = 1 end
        end
        if P.contentGroup and P.contentGroup.Parent then P.contentGroup:Destroy() end
        P.contentGroup = nil
        P.binds = {}
        P.sliderFx = {}
        if P.scroll then resetScroll(P.scrollState) end
        if P.titlePrev then P.titlePrev.Text = ""; P.titlePrev.TextTransparency = 1 end
        if P.title then P.title.Text = "" end
        sliderDrag = nil
        P.drag = nil
        P.manual = nil
    end

    closeSettings = function()
        if not P.frame or not P.frame.Visible then return end
        if channels.panelOpen and channels.panelOpen.target == 0 then return end
        sliderDrag = nil
        P.drag = nil
        anim("panelOpen", 0, 0.18, "inCubic", P.applyOpen)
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

    P.finishSlider = function()
        local activeDrag = sliderDrag
        sliderDrag = nil
        if activeDrag then
            local fxItem = activeDrag.fx
            if fxItem and fxItem.applyHover then
                local hc = channels[fxItem.uid .. "h"]
                fxItem.applyHover(hc and hc.cur or (fxItem.hovered and 1 or 0))
            end
            if activeDrag.value ~= nil and activeDrag.value ~= state[activeDrag.key] then
                state[activeDrag.key] = activeDrag.value
                markDirty()
                refresh()
            end
        end
    end

    P.updateDrag = function(input)
        local pd = P.drag
        if not pd or not P.frame then return end
        local pos = Vector2.new(input.Position.X, input.Position.Y)
        local dx, dy = pos.X - pd.start.X, pos.Y - pd.start.Y
        if not pd.moved then
            if math.abs(dx) < 3.5 and math.abs(dy) < 3.5 then return end
            pd.moved = true
        end
        local size = viewSize()
        local pw, ph = PANEL_W * fitScale, P.curH * fitScale
        local nx = math.clamp(pd.origin.X + dx, 8, math.max(8, size.X - pw - 8))
        local ny = math.clamp(pd.origin.Y + dy, 8, math.max(8, size.Y - ph - 8))
        local ox = origin and origin.X or 0
        local oy = origin and origin.Y or 0
        local natX = ox - pw - 12
        local side = -1
        if natX < 8 then
            natX = ox + W * fitScale + 12
            side = 1
        end
        P.manual = { dx = nx - natX, dy = ny - (oy + 16) }
        P.frame:SetAttribute("PanelX", nx)
        P.frame:SetAttribute("PanelY", ny)
        P.frame:SetAttribute("PanelSide", side)
        P.frame.Position = UDim2.fromOffset(math.round(nx), math.round(ny))
    end

    P.finishDrag = function()
        P.drag = nil
        sliderDrag = nil
    end

    P.applyTheme = function()
        if P.frame then
            local t = theme
            local op = math.max(0.85, clamp01(tonumber(state.opacity) or 1))
            local bgT = 1 - op
            if P.card then
                P.card.BackgroundColor3 = t.base
                P.card.BackgroundTransparency = bgT
            end
            if P.body then
                P.body.BackgroundColor3 = t.surface:Lerp(t.accent, 0.06)
                P.body.BackgroundTransparency = bgT
            end
            if P.header then P.header.BackgroundColor3 = t.accent end
            if P.headerGrad then P.headerGrad.Color = ColorSequence.new(t.accent, t.secondary) end
            if P.headIcon then P.headIcon.setColor(t.onAccent) end
            if P.title then P.title.TextColor3 = t.onAccent end
            if P.titlePrev then P.titlePrev.TextColor3 = t.onAccent end
            if P.closeBtn then P.closeBtn.TextColor3 = t.onAccent end
            if P.badgeGlow then P.badgeGlow.Color = white end
            if P.divider then
                P.divider.BackgroundColor3 = t.accent
                P.divider.BackgroundTransparency = 0.68
            end
            if P.glow then P.glow.Color = t.accent end
            if P.stroke then P.stroke.Color = t.line end
            if P.shadow and not (channels.panelOpen and channels.panelOpen.active) then
                P.shadow.BackgroundColor3 = t.shade
                P.shadow.BackgroundTransparency = 0.45
            elseif P.shadow then
                P.shadow.BackgroundColor3 = t.shade
            end
            if P.scroll then P.scroll.ScrollBarImageColor3 = t.accent end
        end
        for i = #P.btnRegistry, 1, -1 do
            local e = P.btnRegistry[i]
            if e.btn and e.btn.Parent then
                local hv = channels[e.key .. "h"] and channels[e.key .. "h"].cur or 0
                if e.filled then
                    local a = theme.accent:Lerp(white, 0.12 * hv)
                    local b = theme.secondary:Lerp(white, 0.12 * hv)
                    e.btn.BackgroundColor3 = a
                    if e.grad then e.grad.Color = ColorSequence.new(a, b) end
                    if e.txt then e.txt.TextColor3 = theme.onAccent end
                else
                    e.btn.BackgroundColor3 = theme.raised:Lerp(theme.muted, 0.55 * hv)
                    if e.stroke then e.stroke.Color = theme.line:Lerp(theme.accent, hv) end
                    if e.txt then e.txt.TextColor3 = theme.ink end
                end
            else
                table.remove(P.btnRegistry, i)
            end
        end
        for i = 1, #P.binds do pcall(P.binds[i]) end
    end

    P.stepFx = function(dt)
        P.fxClock += dt
        if not P.frame or not P.frame.Visible then return end
        if P.card and P.card:IsA("CanvasGroup") and P.card.GroupTransparency >= 0.999 then return end
        for _, item in ipairs(P.sliderFx) do
            if item.grad and item.grad.Parent then
                item.grad.Offset = Vector2.new(math.sin(P.fxClock * 1.6 + item.phase) * 0.35, 0)
            end
            if sliderDrag and sliderDrag.key == item.key and item.knobGlow and item.knobGlow.Parent then
                item.knobGlow.Transparency = 0.18 + 0.14 * (0.5 + 0.5 * math.sin(P.fxClock * 7 + item.phase))
                if item.rail then item.rail.BackgroundColor3 = theme.muted:Lerp(theme.accent, 0.45) end
                if item.knob then item.knob.BackgroundColor3 = white end
            end
        end
    end

    P.build = function(def, controls, infoH, gen, stagger)
        P.binds = {}
        P.sliderFx = {}
        -- drop registry entries whose content group was destroyed by a morph
        for i = #P.btnRegistry, 1, -1 do
            local e = P.btnRegistry[i]
            if not (e.btn and e.btn.Parent) then table.remove(P.btnRegistry, i) end
        end
        local contentGroup = group(P.scroll, 0, 0, P.innerW, 10)
        contentGroup.Name = "PanelContent"
        contentGroup.BackgroundTransparency = 1
        contentGroup.ClipsDescendants = false
        contentGroup.ZIndex = 63
        local innerW = P.innerW
        local rowYPos = 0
        local rowAnim = {}
        local bindId = 0
        local function addBind(fn)
            P.binds[#P.binds + 1] = fn
            pcall(fn)
        end
        local function nextRow(h)
            local index = #rowAnim + 1
            local y = rowYPos
            local r = group(contentGroup, 0, y, innerW, h)
            r.Name = "PRow" .. index
            r.ZIndex = 64
            r.ClipsDescendants = false
            r.BackgroundTransparency = 1
            r.GroupTransparency = 0
            rowYPos += h + 8
            rowAnim[#rowAnim + 1] = { row = r, y = y }
            return r
        end

        if def.info then
            local row = nextRow(infoH)
            local note = label(row, def.info, 0, 0, innerW, infoH, S_CAP, "dim")
            note.TextWrapped = true
            note.TextTruncate = Enum.TextTruncate.None
            note.ZIndex = 65
        end

        for _, c in ipairs(controls) do
            bindId += 1
            local uid = "p" .. gen .. "_" .. bindId
            if c.type == "info" then
                local row = nextRow(24)
                local txt = label(row, c.label or "", 0, 0, innerW, 24, S_CAP, "dim")
                txt.ZIndex = 65
            elseif c.type == "toggle" then
                local row = nextRow(32)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 56, 32, S_TITLE, "ink")
                txt.ZIndex = 65
                local track = rect(row, innerW - 44, 6, 40, 20, "muted", 10)
                track.ZIndex = 65
                local handle = rect(track, 3, 3, 14, 14, "ink", 7)
                handle.ZIndex = 66
                local hit = new("TextButton", row, {
                    Position = UDim2.fromOffset(innerW - 50, 0), Size = UDim2.fromOffset(52, 32),
                    BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                    AutoButtonColor = false, ZIndex = 67,
                })
                local hitSc = new("UIScale", hit, { Scale = 1 })
                local function apply(v)
                    local e = clamp01(v)
                    track.BackgroundColor3 = theme.muted:Lerp(theme.accent, e)
                    handle.Position = UDim2.fromOffset(3 + 20 * e, 3)
                    handle.BackgroundColor3 = theme.ink:Lerp(theme.onAccent, e)
                end
                addBind(function()
                    local on = state[c.key] and true or false
                    anim(uid, on and 1 or 0, 0.18, "outQuart", apply)
                end)
                hit.MouseEnter:Connect(function()
                    anim(uid .. "h", 1, 0.12, "outQuart", function(v)
                        track.BackgroundColor3 = theme.muted:Lerp(theme.accent, (state[c.key] and 1 or 0)):Lerp(white, 0.08 * v)
                    end)
                end)
                hit.MouseLeave:Connect(function()
                    anim(uid .. "h", 0, 0.14, "outQuart", function(v)
                        track.BackgroundColor3 = theme.muted:Lerp(theme.accent, (state[c.key] and 1 or 0)):Lerp(white, 0.08 * v)
                    end)
                end)
                hit.MouseButton1Down:Connect(function()
                    anim(uid .. "p", 0, 0.07, "outQuart", function(v) hitSc.Scale = 0.94 + 0.06 * v end)
                end)
                hit.MouseButton1Up:Connect(function()
                    anim(uid .. "p", 1, 0.14, "outBack", function(v) hitSc.Scale = 0.94 + 0.06 * v end)
                end)
                hit.Activated:Connect(function()
                    state[c.key] = not state[c.key]
                    markDirty()
                    refresh()
                end)
            elseif c.type == "slider" then
                local row = nextRow(46)
                local txt = label(row, c.label or c.key, 0, 0, innerW - 70, 20, S_TITLE, "ink")
                txt.ZIndex = 65
                local valueLabel = label(row, "", innerW - 68, 0, 68, 20, S_CAP, "accent", true, right)
                valueLabel.ZIndex = 65
                local hit = new("TextButton", row, {
                    Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(innerW, 26),
                    BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
                    AutoButtonColor = false, ZIndex = 67,
                })
                local railX, railW = 7, innerW - 14
                local rail = rect(hit, railX, 11, railW, 4, "muted", 2)
                rail.ZIndex = 65
                local fill = rect(rail, 0, 0, 0, 4, "accent", 2)
                fill.ZIndex = 66
                local fillGrad = new("UIGradient", fill, { Rotation = 0, Color = ColorSequence.new(theme.accent, theme.secondary) })
                local knob = rect(rail, 0, 2, 14, 14, "ink", 7)
                knob.ZIndex = 68
                local knobSc = new("UIScale", knob, { Scale = 1 })
                local knobGlow = new("UIStroke", knob, {
                    Thickness = 3, Transparency = 0.85, Color = theme.accent, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                })
                local item = {
                    grad = fillGrad, rail = rail, knob = knob, knobSc = knobSc, knobGlow = knobGlow,
                    key = c.key, uid = uid, phase = math.random() * 6.283, hovered = false, applyHover = nil,
                }
                local function applyHover(v)
                    local e = clamp01(v or 0)
                    rail.BackgroundColor3 = theme.muted:Lerp(theme.accent, 0.35 * e)
                    knobGlow.Color = theme.accent
                    knobGlow.Transparency = 0.85 - 0.55 * e
                    knob.BackgroundColor3 = theme.ink:Lerp(white, 0.25 * e)
                end
                item.applyHover = applyHover
                P.sliderFx[#P.sliderFx + 1] = item
                local function show(n)
                    local low, high = tonumber(c.low) or 0, tonumber(c.high) or 100
                    n = tonumber(n) or low
                    local tt = math.clamp((n - low) / math.max(0.0001, high - low), 0, 1)
                    local offset = railW * tt
                    fill.Size = UDim2.fromOffset(math.max(0, offset), 4)
                    knob.Position = UDim2.fromOffset(offset - 7, -5)
                    valueLabel.TextColor3 = theme.accent
                    valueLabel.Text = tostring(n) .. (c.unit or "")
                end
                local function move(posX)
                    local low, high, step = tonumber(c.low) or 0, tonumber(c.high) or 100, tonumber(c.step) or 1
                    local tt = math.clamp((posX - rail.AbsolutePosition.X) / math.max(1, rail.AbsoluteSize.X), 0, 1)
                    local steps = math.floor((high - low) / step + 0.5)
                    local snapped = low + math.floor(tt * steps + 0.5) * step
                    if step >= 1 then snapped = math.floor(snapped + 0.5)
                    else snapped = math.floor(snapped * 100 + 0.5) / 100 end
                    snapped = math.clamp(snapped, low, high)
                    if sliderDrag then sliderDrag.value = snapped end
                    show(snapped)
                end
                hit.MouseEnter:Connect(function()
                    item.hovered = true
                    anim(uid .. "h", 1, 0.14, "outQuart", applyHover)
                end)
                hit.MouseLeave:Connect(function()
                    item.hovered = false
                    anim(uid .. "h", 0, 0.18, "outQuart", applyHover)
                end)
                hit.InputBegan:Connect(function(input)
                    if not pointer(input) or drag or P.drag or sliderDrag then return end
                    sliderDrag = { itype = input.UserInputType, key = c.key, move = move, value = state[c.key], fx = item }
                    move(input.Position.X)
                    anim(uid .. "kp", 0, 0.07, "outQuart", function(v) knobSc.Scale = 0.88 + 0.12 * v end)
                end)
                hit.MouseButton1Up:Connect(function()
                    anim(uid .. "kp", 1, 0.14, "outBack", function(v) knobSc.Scale = 0.88 + 0.12 * v end)
                end)
                addBind(function()
                    fillGrad.Color = ColorSequence.new(theme.accent, theme.secondary)
                    local hc = channels[uid .. "h"]
                    local hv = hc and hc.cur or (item.hovered and 1 or 0)
                    applyHover(hv)
                    local v = (sliderDrag and sliderDrag.key == c.key) and sliderDrag.value or state[c.key]
                    show(v)
                end)
            elseif c.type == "cycle" then
                local row = nextRow(32)
                local opts = c.opts
                if type(opts) == "function" then opts = opts() end
                local txt = label(row, c.label or c.key, 0, 0, innerW - 128, 32, S_TITLE, "ink")
                txt.ZIndex = 65
                local drop = new("TextButton", row, {
                    Position = UDim2.fromOffset(innerW - 122, 2), Size = UDim2.fromOffset(122, 28),
                    BackgroundColor3 = theme.field, BorderSizePixel = 0, AutoButtonColor = false,
                    Text = "", ZIndex = 67,
                })
                round(drop, 8)
                local dropSt = stroke(drop, "line", 1, 0.25)
                local dropSc = new("UIScale", drop, { Scale = 1 })
                local dropText = label(drop, "", 8, 0, 94, 28, S_CAP, "pale", true)
                dropText.ZIndex = 68
                local dropArrow = label(drop, "▾", 96, 0, 20, 28, S_CAP, "dim", true, center)
                dropArrow.ZIndex = 68
                local function dropLook()
                    local hv = channels[uid .. "h"] and channels[uid .. "h"].cur or 0
                    drop.BackgroundColor3 = theme.field:Lerp(theme.raised, hv)
                    dropSt.Color = theme.line:Lerp(theme.accent, hv)
                    dropSt.Transparency = 0.25 * (1 - hv)
                    dropText.TextColor3 = theme.pale
                    dropArrow.TextColor3 = theme.dim
                end
                local function applyText()
                    local v = tostring(state[c.key] or "Default")
                    if #v > 14 then v = string.sub(v, 1, 13) .. "…" end
                    dropText.Text = v
                end
                addBind(function()
                    applyText()
                    dropLook()
                end)
                drop.MouseEnter:Connect(function()
                    anim(uid .. "h", 1, 0.12, "outQuart", function(v)
                        dropLook()
                    end)
                end)
                drop.MouseLeave:Connect(function()
                    anim(uid .. "h", 0, 0.16, "outQuart", function(v)
                        dropLook()
                    end)
                end)
                drop.MouseButton1Down:Connect(function()
                    anim(uid .. "p", 0, 0.075, "outQuart", function(v) dropSc.Scale = 0.96 + 0.04 * v end)
                end)
                drop.MouseButton1Up:Connect(function()
                    anim(uid .. "p", 1, 0.14, "outBack", function(v) dropSc.Scale = 0.96 + 0.04 * v end)
                end)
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
                    for _, switem in ipairs(buttons) do
                        local selected = enabled and curHex == switem.hex
                        switem.stroke.Color = selected and theme.accent or theme.line
                        switem.stroke.Transparency = selected and 0 or 0.35
                        switem.stroke.Thickness = selected and 2 or 1
                        switem.scale.Scale = selected and 1.06 or 1
                    end
                end
                for idx, colHex in ipairs(colors) do
                    local colRow = math.floor((idx - 1) / perRow)
                    local colIdx = (idx - 1) % perRow
                    local swatch = new("TextButton", row, {
                        Position = UDim2.fromOffset(colIdx * (sw + gap), colRow * (sh + gap + 2)),
                        Size = UDim2.fromOffset(sw, sh), BackgroundColor3 = hex(colHex),
                        BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 67,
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
                local btn = panelButton(row, c.label or "Apply", 0, 0, innerW, 30, true, function()
                    if c.action then
                        local ok, err = pcall(c.action)
                        if not ok then showToast("Action failed: " .. tostring(err)) end
                    end
                    markDirty()
                    refresh()
                end)
                btn.ZIndex = 67
            elseif c.type == "textbox" then
                local row = nextRow(62)
                local txt = label(row, c.label or "Value", 0, 0, innerW, 18, S_CAP, "dim")
                txt.ZIndex = 65
                local box = new("TextBox", row, {
                    Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(innerW - 74, 28),
                    BackgroundColor3 = theme.field, BorderSizePixel = 0, Text = "",
                    PlaceholderText = c.placeholder or "", PlaceholderColor3 = theme.dim,
                    TextColor3 = theme.ink, TextSize = S_CAP + 1, Font = FONT,
                    ClearTextOnFocus = false, ZIndex = 67, TextTruncate = Enum.TextTruncate.AtEnd,
                })
                round(box, 8)
                local boxSt = stroke(box, "line", 1, 0.25)
                local function applyFocus(v)
                    local e = clamp01(v or 0)
                    boxSt.Color = theme.line:Lerp(theme.accent, e)
                    boxSt.Transparency = 0.25 * (1 - e)
                    box.BackgroundColor3 = theme.field
                    box.TextColor3 = theme.ink
                    box.PlaceholderColor3 = theme.dim
                end
                box.Focused:Connect(function()
                    anim(uid .. "f", 1, 0.14, "outQuart", applyFocus)
                end)
                box.FocusLost:Connect(function()
                    anim(uid .. "f", 0, 0.18, "outQuart", applyFocus)
                end)
                addBind(function()
                    local fv = channels[uid .. "f"] and channels[uid .. "f"].cur or 0
                    applyFocus(fv)
                end)
                local applyBtn = panelButton(row, c.buttonLabel or "Apply", innerW - 68, 20, 68, 28, true, function()
                    if c.onApply then
                        local ok, err = pcall(c.onApply, box.Text)
                        showToast(ok and tostring(err or "Applied") or ("Error: " .. tostring(err)))
                    end
                    markDirty()
                    refresh()
                end)
                applyBtn.ZIndex = 67
            end
        end

        contentGroup.Size = UDim2.fromOffset(innerW, math.max(1, rowYPos))
        P.scroll.CanvasSize = UDim2.fromOffset(0, math.max(0, rowYPos))
        contentGroup.Position = UDim2.fromOffset(0, 0)
        contentGroup.GroupTransparency = 0

        for i, item in ipairs(rowAnim) do
            local r = item.row
            if stagger and state.motion then
                r.GroupTransparency = 1
                r.Position = UDim2.fromOffset(6, item.y)
                anim("pRow_" .. gen .. "_" .. i, 1, 0.22, "outQuart", function(v)
                    local e = clamp01(v)
                    if r and r.Parent then
                        r.GroupTransparency = 1 - e
                        r.Position = UDim2.fromOffset(math.round(6 * (1 - e)), item.y)
                    end
                end, math.min(0.2, (i - 1) * 0.018))
            else
                r.GroupTransparency = 0
                r.Position = UDim2.fromOffset(0, item.y)
            end
        end
        return contentGroup, rowYPos
    end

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
        local function maxBodyHeight()
            local size = viewSize()
            return math.max(120, math.min(470, size.Y / math.max(0.3, fitScale) - P.headH - 96))
        end

        local wasOpen = P.frame.Visible and channels.panelOpen and (channels.panelOpen.target or 0) > 0.5
        P.gen += 1
        local gen = P.gen
        P.curDef = def

        if not wasOpen then
            sliderDrag = nil
            P.drag = nil
            if P.contentGroup and P.contentGroup.Parent then P.contentGroup:Destroy() end
            local contentGroup, rowY = P.build(def, controls, infoH, gen, true)
            P.contentGroup = contentGroup
            local bodyH = math.clamp(rowY + 20, 48, maxBodyHeight())
            local targetH = P.headH + bodyH
            P.layout(targetH)
            channels.panelHeight.cur, channels.panelHeight.from, channels.panelHeight.target = targetH, targetH, targetH
            channels.panelHeight.active = false
            resetScroll(P.scrollState)
            P.title.Text = def.title
            P.title.TextTransparency = 0
            P.titlePrev.Text = ""
            P.titlePrev.TextTransparency = 1
            P.manual = nil
            P.applyTheme()
            updatePanelPos()
            P.frame.Visible = true
            resetAnimCur("panelOpen", 0)
            anim("panelOpen", 1, 0.26, "outBack", P.applyOpen)
            return
        end

        -- already open: morph title + body + height in place
        sliderDrag = nil
        P.drag = nil
        local oldTitle = P.title.Text
        P.titlePrev.Text = oldTitle ~= "" and oldTitle or def.title
        P.titlePrev.TextTransparency = 0
        P.title.Text = def.title
        P.title.TextTransparency = 1
        resetAnimCur("panelTitleFade", 0)
        anim("panelTitleFade", 1, 0.2, "outQuart", function(v)
            if P.title and P.titlePrev then
                local e = clamp01(v)
                P.title.TextTransparency = 1 - e
                P.titlePrev.TextTransparency = e
            end
        end)

        local oldGroup = P.contentGroup
        local function swap()
            if P.gen ~= gen or not P.frame then
                if oldGroup and oldGroup.Parent then oldGroup:Destroy() end
                return
            end
            if oldGroup and oldGroup.Parent then oldGroup:Destroy() end
            local contentGroup, rowY = P.build(def, controls, infoH, gen, false)
            P.contentGroup = contentGroup
            resetScroll(P.scrollState)
            local bodyH = math.clamp(rowY + 20, 48, maxBodyHeight())
            local targetH = P.headH + bodyH
            if state.motion then
                resetAnimCur("panelHeight", P.curH)
                anim("panelHeight", targetH, 0.24, "outQuart", function(h)
                    P.layout(h)
                    updatePanelPos()
                end)
                resetAnimCur("panelMorphIn", 0)
                anim("panelMorphIn", 1, 0.22, "outQuart", function(v)
                    if contentGroup and contentGroup.Parent then
                        local e = clamp01(v)
                        fadeGroup(contentGroup, 1 - e)
                        contentGroup.Position = UDim2.fromOffset(math.round(8 * (1 - e)), 0)
                    end
                end)
            else
                P.layout(targetH)
                updatePanelPos()
                fadeGroup(contentGroup, 0)
                contentGroup.Position = UDim2.fromOffset(0, 0)
            end
        end

        if oldGroup and oldGroup.Parent then
            resetAnimCur("panelMorphOut", 0)
            anim("panelMorphOut", 1, 0.12, "inCubic", function(v)
                if oldGroup and oldGroup.Parent then fadeGroup(oldGroup, clamp01(v)) end
            end, 0, swap)
        else
            swap()
        end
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
        if P.frame and P.frame.Visible then closeSettingsNow() end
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
    -- feature definitions
    --========================================================
    local healthDefs = {}
    local function addDef(t)
        healthDefs[#healthDefs + 1] = t
        return t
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
            { type = "textbox", label = "Fake name", placeholder = "SwagaUser", buttonLabel = "Set",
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
        subFn = function() return tostring(state.streamerName or "SwagaUser") .. " · lvl " .. tostring(state.streamerLevel or "999") end })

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
                closeSettingsNow()
                state[def.key] = not state[def.key]
                markDirty()
                refresh()
            elseif def.cycle then
                closeSettingsNow()
                cycleKey(def.key or def.cycle, def.opts, 1)
                markDirty()
                refresh()
            elseif def.action then
                closeSettingsNow()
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
        if P.scroll then P.scroll.ScrollBarImageColor3 = theme.accent end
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
        P.applyTheme()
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
        P.applyTheme()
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
        updateTiles()
        rebuildActive(false)
        updateCategoryRows()
        applyGeometry()
        AuraV2.sync()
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

    insideGui = function(gui, pos)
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
        if P.frame and P.frame.Visible and insideGui(P.frame, pos) then return true end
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
        elseif P.drag and moveMatches(P.drag, input) then
            P.updateDrag(input)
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
        if P.drag and endMatches(P.drag, input) then P.finishDrag() end
        if sliderDrag and endMatches(sliderDrag, input) then P.finishSlider() end
    end
    trackConn(UserInputService.InputEnded:Connect(releasePointer))
    trackConn(UserInputService.WindowFocusReleased:Connect(function() releasePointer(nil) end))
    trackConn(UserInputService.InputBegan:Connect(function(input, consumed)
        if consumed then return end
        if input.KeyCode == Enum.KeyCode.Escape then
            if (P.frame and P.frame.Visible) or (configsFrame and configsFrame.Visible) then
                pcall(function()
                    local focused = UserInputService:GetFocusedTextBox()
                    if focused then focused:ReleaseFocus() end
                end)
                if P.frame and P.frame.Visible then closeSettings() end
                if configsFrame and configsFrame.Visible and closeConfigs then closeConfigs() end
                return
            end
        end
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
        P.stepFx(dt)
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
            P.frame = nil
            P.card, P.shadow, P.body, P.scroll, P.scrollState = nil, nil, nil, nil, nil
            P.contentGroup, P.scroll = nil, nil
            P.binds, P.sliderFx = {}, {}
            for i = #P.btnRegistry, 1, -1 do P.btnRegistry[i] = nil end
            menuBuilt = false
            autosaveDirty = false
            if AuraV2 then pcall(AuraV2.stop) end
            if AssetAura then pcall(AssetAura.cleanup) end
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
    showToast(bootNotice or "Byster loaded · RightCtrl to toggle")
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
            stopped = true
            if ENGINE and ENGINE.Shutdown then pcall(ENGINE.Shutdown) end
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

--==============================================================
-- boot
--==============================================================
if not stopped and applyState then
    local okApply, errApply = pcall(applyState)
    if not okApply then add("APPLY", "initial apply error: " .. tostring(errApply), true) end
end
add("BOOT", "Byster SWAGA loaded", true)
