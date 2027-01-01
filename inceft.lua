--!nocheck
-- Infectious Smile / Tiffany. Bundled by infectious_smile/build.mjs.
local VERSION = "1.0.1"
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer
assert(LP, "Infectious Smile: LocalPlayer is unavailable; run on the client")

local function api(name)
    local direct = {
        getgenv = getgenv, gethui = gethui,
        firetouchinterest = firetouchinterest, fireclickdetector = fireclickdetector,
        fireproximityprompt = fireproximityprompt,
        writefile = writefile, readfile = readfile, isfile = isfile,
        isfolder = isfolder, makefolder = makefolder, listfiles = listfiles,
        delfile = delfile, setclipboard = setclipboard,
    }
    local value = direct[name]
    if type(value) == "function" then return value end
    local ok, env = pcall(function() return getgenv() end)
    if ok and type(env) == "table" and type(env[name]) == "function" then return env[name] end
    if type(_G[name]) == "function" then return _G[name] end
    return nil
end

local Env = _G
if api("getgenv") then
    local ok, result = pcall(api("getgenv"))
    if ok and type(result) == "table" then Env = result end
end

-- All build-dependent names originate in the sources listed in SOURCES.md.
-- A matching name is a runtime structural check, not proof of server acceptance.
local GameProfile = {
    placeId = 5985232436,
    universeId = 2157872230,
    build = "unknown (record game.PlaceVersion in diagnostics)",
    map = {"Map"},
    system = {"Map", "System"},
    particles = {"Particles"},
    base = {"Map", "HumanBase"},
    infectors = {"Map", "Infectors"},
    mainWeapon = {"Map", "HumanBase", "Vendor", "BatCollection"},
    infectRemote = {"Infected", "InfectEvent"},
    infectCooldown = {"Infected", "Infect", "Cooldown"},
    downed = {"Stats", "Downed"},
    ragdoll = {"Stats", "Ragdoll"},
    collections = {
        FirePotionCollection = true, ShotgunCollection = true,
        KnifeCollection = true, HatchetCollection = true,
        RustyShovelCollection = true, WaterJugCollection = true,
        HandgunCollection = true, ShovelCollection = true,
    },
    coinName = "SmileCoin",
    keyFragment = "Key",
    cooldownName = "Cooldown",
    grabHitbox = {"Torso", "Part"},
}

if game.PlaceId ~= GameProfile.placeId and game.GameId ~= GameProfile.universeId then
    error("Infectious Smile: wrong experience (PlaceId=" .. tostring(game.PlaceId) .. ")")
end
if type(Env.TiffanyInfectiousSmile) == "table" and type(Env.TiffanyInfectiousSmile.Stop) == "function" then
    Env.TiffanyInfectiousSmile:Stop()
end

local Core = {}

function Core.finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

function Core.path(root, names)
    for _, name in ipairs(names) do
        if not root then return nil end
        root = root:FindFirstChild(name)
    end
    return root
end

function Core.cleanConfigName(name)
    return tostring(name or ""):gsub("[^%w_%-]", ""):sub(1, 48)
end

function Core.isEnemy(localRole, targetRole, sameTeam)
    if localRole ~= "Unknown" and targetRole ~= "Unknown" then return localRole ~= targetRole end
    return not sameTeam
end

function Core.nearest(items, origin, maxDistance, accept, position)
    local best, distance = nil, maxDistance
    for _, item in ipairs(items) do
        if accept(item) then
            local point = position(item)
            if point then
                local d = (point - origin).Magnitude
                if Core.finite(d) and d <= distance then best, distance = item, d end
            end
        end
    end
    return best, distance
end

-- Independent ownership per feature; a lower-priority owner's latest value wins
-- when the top owner releases the same property. Never restore over a third party.
function Core.newPatches()
    local self = {objects = {}}
    function self:set(owner, object, property, value)
        if not object or not object.Parent then return false end
        local ok, current = pcall(function() return object[property] end)
        if not ok then return false end
        local props = self.objects[object]
        if not props then props = {}; self.objects[object] = props end
        local entry = props[property]
        if not entry then
            entry = {original = current, owners = {}, order = {}}
            props[property] = entry
        end
        if entry.owners[owner] == nil then table.insert(entry.order, owner) end
        entry.owners[owner] = {value = value}
        local top = entry.order[#entry.order]
        local desired = entry.owners[top].value
        if current ~= desired then
            ok = pcall(function() object[property] = desired end)
            if not ok then return false end
        end
        entry.last = desired
        return true
    end
    function self:release(owner)
        for object, props in pairs(self.objects) do
            for property, entry in pairs(props) do
                if owner == nil or entry.owners[owner] ~= nil then
                    if owner == nil then
                        table.clear(entry.order)
                        table.clear(entry.owners)
                    else
                        entry.owners[owner] = nil
                        local index = table.find(entry.order, owner)
                        if index then table.remove(entry.order, index) end
                    end
                    local top = entry.order[#entry.order]
                    local desired = top and entry.owners[top].value or entry.original
                    -- `false` is a valid desired property value.
                    if top then desired = entry.owners[top].value end
                    pcall(function()
                        if object.Parent and object[property] == entry.last then object[property] = desired end
                    end)
                    entry.last = desired
                    if not top then props[property] = nil end
                end
            end
            if not object.Parent or next(props) == nil then self.objects[object] = nil end
        end
    end
    return self
end

function Core.bounds(camera, top, bottom, ratio, minWidth, minHeight)
    local viewport = camera.ViewportSize
    if viewport.X <= 1 or viewport.Y <= 1 then return nil end
    local a = camera:WorldToViewportPoint(top)
    local b = camera:WorldToViewportPoint(bottom)
    if a.Z <= 0.01 or b.Z <= 0.01 then return nil end
    local cf = camera.CFrame
    local center = cf.Position + cf.LookVector.Unit * 64
    local p = camera:WorldToViewportPoint(center)
    local x = camera:WorldToViewportPoint(center + cf.RightVector.Unit * 4)
    local y = camera:WorldToViewportPoint(center + cf.UpVector.Unit * 4)
    local horizontal = Vector2.new(x.X - p.X, x.Y - p.Y).Magnitude
    local vertical = Vector2.new(y.X - p.X, y.Y - p.Y).Magnitude
    if not Core.finite(horizontal) or not Core.finite(vertical) or vertical < .001 then return nil end
    local height = math.max(minHeight or 0, math.abs(b.Y - a.Y))
    local width = math.max(minWidth or 0, height * ratio * horizontal / vertical)
    local left, upper = (a.X + b.X) / 2 - width / 2, math.min(a.Y, b.Y)
    if not Core.finite(left) or not Core.finite(upper) or not Core.finite(width) or not Core.finite(height) then return nil end
    if left + width < 0 or left > viewport.X or upper + height < 0 or upper > viewport.Y then return nil end
    return left, upper, width, height, a
end

local espProjection = {Priority = Enum.RenderPriority.Last.Value + 2, bounds = Core.bounds}

local Library = (function()
local getgenv = api("getgenv")
local gethui = api("gethui")
local writefile = api("writefile")
local readfile = api("readfile")
local isfile = api("isfile")
local isfolder = api("isfolder")
local makefolder = api("makefolder")
local listfiles = api("listfiles")
local delfile = api("delfile")
-- Bundled, patched FlixUiLib: deterministic UI behavior, no startup download.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local okCoreGui, CoreGui = pcall(function() return game:GetService("CoreGui") end)
if not okCoreGui then CoreGui = nil end
local MarketplaceService = game:GetService("MarketplaceService")
local LocalPlayer = Players.LocalPlayer
local Env = (getgenv and getgenv()) or _G

if Env.TiffanyInfectiousSmileMenu and Env.TiffanyInfectiousSmileMenu.Unload then
	pcall(Env.TiffanyInfectiousSmileMenu.Unload, Env.TiffanyInfectiousSmileMenu)
end

local Library = { Flags = {}, Items = {}, Conns = {} }
local FontUrl = "https://raw.githubusercontent.com/bluescan/proggyfonts/master/ProggyOriginal/ProggyClean.ttf"
local ProggyFont

local function RGB(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local C = {
	Text = RGB(200, 205, 224),
	Dim = RGB(106, 112, 138),
	Line = RGB(29, 29, 36),
	Accent = RGB(42, 84, 200),
	Accent2 = RGB(74, 116, 224),
	Dark = RGB(12, 26, 82),
	Black = RGB(0, 0, 0),
	White = RGB(255, 255, 255),
	Box = RGB(13, 13, 13),
	Check = RGB(42, 42, 51),
	B05 = RGB(5, 5, 5),
	B07 = RGB(7, 7, 7),
	Hover = RGB(42, 42, 42),
}

local G = {
	w = { RGB(16, 16, 16), RGB(0, 0, 0), 90 },
	p = { RGB(20, 20, 20), RGB(0, 0, 0), 90 },
	d = { RGB(26, 26, 26), RGB(0, 0, 0), 90 },
	v = { RGB(42, 84, 200), RGB(12, 26, 82), 90 },
}

local function Safe(cb, ...)
	if type(cb) ~= "function" then
		return
	end
	local ok, err = pcall(cb, ...)
	if not ok then
		warn("[Flix] " .. tostring(err))
	end
end

local function Mount(gui)
	local ok = pcall(function()
		gui.Parent = (gethui and gethui()) or CoreGui
	end)
	if not ok or not gui.Parent then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
end

local Lucide = { ["48px"] = {
    swords = {16898613777, {48, 48}, {967, 759}},
    user = {16898613869, {48, 48}, {661, 869}},
    eye = {16898613353, {48, 48}, {771, 563}},
    settings = {16898613777, {48, 48}, {771, 257}},
} }

local function ToVector2(v)
	if typeof(v) == "Vector2" then
		return v
	end
	if type(v) == "table" then
		return Vector2.new(v[1] or v.X or 0, v[2] or v.Y or 0)
	end
	return Vector2.zero
end

local IconAlias = { house = "home", home = "house" }

local function ApplyIcon(obj, icon, tried)
	if not icon then
		return
	end
	local image, offset, size = "rbxassetid://0", nil, nil
	if type(icon) == "number" then
		image = "rbxassetid://" .. icon
	elseif type(icon) == "string" then
		if icon:match("^rbxassetid://") then
			image = icon
		elseif icon:match("^%d+$") then
			image = "rbxassetid://" .. icon
		else
			local name = icon:lower()
			if type(Lucide) == "function" then
				local ok, data = pcall(Lucide, name)
				if ok and type(data) == "table" then
					local id = data.id or data.Id or data[1]
					size = data.imageRectSize or data.ImageRectSize or data[2]
					offset = data.imageRectOffset or data.imageRectPosition or data.ImageRectOffset or data[3]
					if id then
						image = "rbxassetid://" .. tostring(id)
					end
				end
			elseif type(Lucide) == "table" then
				for _, set in pairs({ Lucide["48px"], Lucide["256px"], Lucide }) do
					local data = type(set) == "table" and set[name]
					if type(data) == "table" and data[1] then
						image, offset, size = "rbxassetid://" .. tostring(data[1]), data[3], data[2]
						break
					end
				end
			end
		end
	end
	if image == "rbxassetid://0" and not tried and type(icon) == "string" then
		local alt = IconAlias[icon:lower()]
		if alt then
			return ApplyIcon(obj, alt, true)
		end
	end
	obj.Image = image
	if offset then
		obj.ImageRectOffset = ToVector2(offset)
	end
	if size then
		obj.ImageRectSize = ToVector2(size)
	end
end

local function ToColor(c)
	if typeof(c) == "Color3" then
		return c
	end
	if type(c) == "string" then
		local ok, col = pcall(Color3.fromHex, c)
		if ok then
			return col
		end
	end
	return nil
end

local function New(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function Tw(o, t, props)
	TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function Fill(p, x, y, w, h, c)
	return New("Frame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = c,
		BorderSizePixel = 0,
	}, p)
end

local function Inset(p, c)
	return New("Frame", {
		Position = UDim2.fromOffset(1, 1),
		Size = UDim2.new(1, -2, 1, -2),
		BackgroundColor3 = c,
		BorderSizePixel = 0,
	}, p)
end

local function Grad(f, a, b, r)
	return New("UIGradient", { Color = ColorSequence.new(a, b), Rotation = r or 90 }, f)
end

local function Box(p, x, y, w, h, borders, fill, g)
	local top = Fill(p, x, y, w, h, borders[1])
	local cur = top
	for i = 2, #borders do
		cur = Inset(cur, borders[i])
	end
	local inner = Inset(cur, g and C.White or fill)
	if g then
		Grad(inner, g[1], g[2], g[3])
	end
	return top, inner
end

local function Txt(p, x, y, s, c, align, w)
	w = w or 220
	local px, ax = x, Enum.TextXAlignment.Left
	if align == "r" then
		px, ax = x - w, Enum.TextXAlignment.Right
	elseif align == "c" then
		px, ax = x - w / 2, Enum.TextXAlignment.Center
	end
	local lbl = New("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(px, y - 10),
		Size = UDim2.fromOffset(w, 13),
		Font = Enum.Font.Code,
		TextSize = 12,
		Text = s,
		TextColor3 = c,
		TextXAlignment = ax,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, p)
	if ProggyFont then
		lbl.FontFace = ProggyFont
		lbl.TextSize = 13
	end
	return lbl
end

local function Hit(p, x, y, w, h)
	return New("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
	}, p)
end

local function IsPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

local function Pt(i)
    if i.UserInputType == Enum.UserInputType.Touch then
        return Vector2.new(i.Position.X, i.Position.Y)
    end
    -- AbsolutePosition uses the core-UI safe origin. Read the live mouse,
    -- then convert screen pixels once; never scale/subtract a fixed top bar.
    local point = UIS:GetMouseLocation()
    local inset = game:GetService("GuiService"):GetGuiInset()
    return Vector2.new(point.X - inset.X, point.Y - inset.Y)
end

local function MakeScroll(parent, x, y, w, h, horizontal)
	local sc = New("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 0,
		ScrollBarImageColor3 = C.Accent,
		ScrollingDirection = horizontal and Enum.ScrollingDirection.X or Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		ScrollingEnabled = false,
	}, parent)
	local function Fit(total)
		local over = total > (horizontal and w or h)
		sc.CanvasSize = horizontal and UDim2.fromOffset(total, 0) or UDim2.fromOffset(0, total)
		sc.ScrollingEnabled = over
		sc.ScrollBarThickness = over and 2 or 0
		sc:SetAttribute("CanScroll", over)
		if not over then
			sc.CanvasPosition = Vector2.zero
		end
	end
	return sc, Fit
end

local Item = {}
Item.__index = Item

function Item:Get()
	local t = self.t
	if t == "d" then
		local out = {}
		for _, i in ipairs(self.sel) do
			out[#out + 1] = self.o[i]
		end
		if self.multi then
			return out
		end
		return out[1]
	elseif t == "c" then
		return self.col
	end
	return self.v
end

function Item:Fire()
	if not self.flag then
		return
	end
	local v = self:Get()
	Library.Flags[self.flag] = v
	Safe(self.Callback, v)
end

function Item:FireColor()
	if self.t == "c" then
		return self:Fire()
	end
	Library.Flags[self.flag .. "_Color"] = self.col
	Safe(self.ColorCallback, self.col)
end

function Item:SetVisible(v)
	local hidden = not v
	if self.hidden == hidden then
		return
	end
	self.hidden = hidden
	if self.requeue then
		self.requeue()
	end
end

function Item:Refresh()
	if self.refresh then
		pcall(self.refresh)
	end
end

function Item:Set(v, silent)
	local t = self.t
	if t == "t" then
		self.v = v == true
	elseif t == "s" then
		local n = tonumber(v) or self.min
		n = math.floor(n / self.inc + 0.5) * self.inc
		self.v = math.clamp(n, self.min, self.max)
	elseif t == "i" or t == "l" then
		self.v = tostring(v == nil and "" or v)
	elseif t == "k" then
		self.v = (v == nil or v == "") and "None" or tostring(v)
	elseif t == "c" then
		local col = ToColor(v)
		if col then
			self.col = col
		end
	elseif t == "d" then
		if self.resolveValues then v = self.resolveValues(v) end
		local list = type(v) == "table" and v or { v }
		local sel = {}
		for _, n in ipairs(list) do
			local i = table.find(self.o, n) or (type(n) == "number" and self.o[n] and n)
			if i and not table.find(sel, i) then
				sel[#sel + 1] = i
			end
		end
		if #sel > 0 or self.multi then
			table.sort(sel)
			self.sel = self.multi and sel or { sel[1] }
		end
	end
	self:Refresh()
	if not silent and t ~= "l" then
		self:Fire()
	end
end

function Item:SetColor(c, silent)
	local col = ToColor(c)
	if not col then
		return
	end
	if self.t == "c" then
		return self:Set(col, silent)
	end
	self.col = col
	self:Refresh()
	if not silent then
		self:FireColor()
	end
end

function Item:SetOptions(list, pick)
	if self.t ~= "d" then
		return
	end
	self.o = list
	self.sel = { table.find(list, pick) or 1 }
	self:Refresh()
end

local function CreateEsp()
	local Camera = workspace.CurrentCamera
	local EspFont = ProggyFont or Font.fromEnum(Enum.Font.Code)
	local BindName = "FlixEspUpdate"
	local BLACK = Color3.new(0, 0, 0)
	local HealthLow = Color3.fromRGB(255, 50, 50)
	local HealthHigh = Color3.fromRGB(90, 255, 90)
	local TopOffset = Vector3.new(0, 2.7, 0)
	local BottomOffset = Vector3.new(0, 3.1, 0)
	local Parts = { "Outer", "Main", "Inner", "Fill", "HealthBack", "HealthFill", "HealthText", "Tracer", "Name", "Info", "ToolLabel" }

	local Cfg = {
		Enabled = false,
		TeamCheck = false,
		TargetTeams = {},
		MaxDistance = 1600,
		Box = true,
		BoxFill = true,
		Name = true,
		Health = true,
		Distance = true,
		Tool = true,
		Tracer = true,
		TextSize = 13,
		BoxColor = Color3.fromRGB(255, 255, 255),
		FillColor = Color3.fromRGB(120, 140, 255),
		TracerColor = Color3.fromRGB(255, 255, 255),
		NameColor = Color3.fromRGB(255, 255, 255),
		InfoColor = Color3.fromRGB(200, 200, 200),
		FillTransparency = 0.45,
	}

	local Module = { Cfg = Cfg }
	function Module.Refresh() end

	-- Цвет ника по команде: SCP:RP карта, для остальных игр — фолбэк на TeamColor
	-- Цвет ника: приоритет — TeamColor самой команды; карта только для
	-- серверов, где команда живёт в атрибуте персонажа (без объекта Team)
	local TEAM_COLORS = {
		["Chaos Insurgency"] = Color3.fromRGB(26, 26, 26),
		["Rapid Response Team"] = Color3.fromRGB(255, 120, 120),
		["Nine-Tailed Fox"] = Color3.fromRGB(0, 115, 255),
		["Mobile Task Force"] = Color3.fromRGB(0, 115, 255),
		["Intelligence Agency"] = Color3.fromRGB(255, 40, 40),
		["Class-D"] = Color3.fromRGB(255, 140, 40),
		["Class D"] = Color3.fromRGB(255, 140, 40),
		["Medical Department"] = Color3.fromRGB(240, 240, 240),
	}
	function Module.TeamColor(player)
		local team = player.Team
		if team then
			local ok, brick = pcall(function() return team.TeamColor end)
			if ok and brick and brick.Color then return brick.Color end
			local mapped = TEAM_COLORS[team.Name]
			if mapped then return mapped end
		end
		local character = player.Character
		local teamName = character and character:GetAttribute("Team")
		if teamName then
			local mapped = TEAM_COLORS[tostring(teamName)]
			if mapped then return mapped end
		end
		return Cfg.NameColor
	end

	local EspGui = New("ScreenGui", {
		Name = "FlixEsp",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 998,
	})
	Mount(EspGui)

	local function setVisible(inst, value)
		if inst.Visible ~= value then
			inst.Visible = value
		end
	end

	local function setText(label, text)
		if label.Text ~= text then
			label.Text = text
		end
	end

	local function newFrame(parent)
		return New("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false }, parent)
	end

	local function newStroke(frame, color)
		return New("UIStroke", {
			Color = color,
			Thickness = 1,
			LineJoinMode = Enum.LineJoinMode.Miter,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, frame)
	end

	local function newLabel(parent)
		return New("TextLabel", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			FontFace = EspFont,
			TextSize = Cfg.TextSize,
			TextStrokeColor3 = BLACK,
			TextStrokeTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Size = UDim2.fromOffset(200, 14),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Text = "",
			Visible = false,
		}, parent)
	end

	function Module.Build(parent)
		local obj = { Hidden = true, Frame = 0 }
		obj.Fill = newFrame(parent)
		obj.Fill.BackgroundColor3 = Cfg.FillColor
		obj.Fill.BackgroundTransparency = Cfg.FillTransparency
		New("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 0.85),
			}),
		}, obj.Fill)
		obj.Outer = newFrame(parent)
		newStroke(obj.Outer, BLACK)
		obj.Main = newFrame(parent)
		obj.MainStroke = newStroke(obj.Main, Cfg.BoxColor)
		obj.Inner = newFrame(parent)
		newStroke(obj.Inner, BLACK)
		obj.HealthBack = newFrame(parent)
		obj.HealthBack.BackgroundColor3 = BLACK
		obj.HealthBack.BackgroundTransparency = 0.2
		obj.HealthFill = newFrame(parent)
		obj.HealthFill.AnchorPoint = Vector2.new(0, 1)
		obj.HealthText = newLabel(parent)
		obj.HealthText.Size = UDim2.fromOffset(30, 14)
		obj.HealthText.TextXAlignment = Enum.TextXAlignment.Right
		obj.HealthText.AnchorPoint = Vector2.new(1, 0.5)
		obj.Tracer = newFrame(parent)
		obj.Tracer.AnchorPoint = Vector2.new(0.5, 0.5)
		obj.Tracer.BackgroundTransparency = 0
		obj.Tracer.BackgroundColor3 = Cfg.TracerColor
		obj.Name = newLabel(parent)
		obj.Info = newLabel(parent)
		obj.ToolLabel = newLabel(parent)
		return obj
	end

	function Module.Hide(obj)
		if obj.Hidden then
			return
		end
		obj.Hidden = true
		for _, key in ipairs(Parts) do
			obj[key].Visible = false
		end
	end

	function Module.Render(obj, d)
		obj.Hidden = false
		local left, top, w, h, cx = d.left, d.top, d.w, d.h, d.cx
		local innerW, innerH = math.max(w - 2, 0), math.max(h - 2, 0)

		local showBox = Cfg.Box
		setVisible(obj.Outer, showBox)
		setVisible(obj.Main, showBox)
		setVisible(obj.Inner, showBox)
		if showBox then
			obj.Outer.Position = UDim2.fromOffset(left - 1, top - 1)
			obj.Outer.Size = UDim2.fromOffset(w + 2, h + 2)
			obj.Main.Position = UDim2.fromOffset(left, top)
			obj.Main.Size = UDim2.fromOffset(w, h)
			obj.MainStroke.Color = Cfg.BoxColor
			obj.Inner.Position = UDim2.fromOffset(left + 1, top + 1)
			obj.Inner.Size = UDim2.fromOffset(innerW, innerH)
		end

		local showFill = showBox and Cfg.BoxFill
		setVisible(obj.Fill, showFill)
		if showFill then
			obj.Fill.Position = UDim2.fromOffset(left + 1, top + 1)
			obj.Fill.Size = UDim2.fromOffset(innerW, innerH)
			obj.Fill.BackgroundColor3 = Cfg.FillColor
			obj.Fill.BackgroundTransparency = Cfg.FillTransparency
		end

		local ratio = d.ratio
		local healthColor = HealthLow:Lerp(HealthHigh, ratio)
		local fillHeight = math.max(math.floor(h * ratio), 1)
		local showHealth = Cfg.Health
		setVisible(obj.HealthBack, showHealth)
		setVisible(obj.HealthFill, showHealth)
		if showHealth then
			obj.HealthBack.Position = UDim2.fromOffset(left - 6, top - 1)
			obj.HealthBack.Size = UDim2.fromOffset(4, h + 2)
			obj.HealthFill.Position = UDim2.fromOffset(left - 5, top + h)
			obj.HealthFill.Size = UDim2.fromOffset(2, fillHeight)
			obj.HealthFill.BackgroundColor3 = healthColor
		end

		local showHealthText = showHealth and ratio < 1
		setVisible(obj.HealthText, showHealthText)
		if showHealthText then
			setText(obj.HealthText, tostring(math.floor(d.hp)))
			obj.HealthText.TextColor3 = healthColor
			obj.HealthText.Position = UDim2.fromOffset(left - 8, top + h - fillHeight)
		end

		setVisible(obj.Name, Cfg.Name)
		if Cfg.Name then
			setText(obj.Name, d.name)
			obj.Name.TextColor3 = d.nameColor or Cfg.NameColor
			obj.Name.Position = UDim2.fromOffset(cx, top - 9)
		end

		local offsetY = top + h + 8
		setVisible(obj.Info, Cfg.Distance)
		if Cfg.Distance then
			setText(obj.Info, d.dist)
			obj.Info.TextColor3 = Cfg.InfoColor
			obj.Info.Position = UDim2.fromOffset(cx, offsetY)
			offsetY = offsetY + 11
		end

		local showTool = Cfg.Tool and d.tool ~= nil
		setVisible(obj.ToolLabel, showTool)
		if showTool then
			setText(obj.ToolLabel, d.tool)
			obj.ToolLabel.TextColor3 = Cfg.InfoColor
			obj.ToolLabel.Position = UDim2.fromOffset(cx, offsetY)
		end
	end

	local Objects = {}

	function Module.TeamAllows(player)
		local selected = Cfg.TargetTeams
		if type(selected) ~= "table" or next(selected) == nil then return true end
		local character = player.Character
		local name = player.Team and player.Team.Name or (character and character:GetAttribute("Team")) or "Neutral"
		return table.find(selected, tostring(name)) ~= nil
	end

	local function createEsp(player)
		if Objects[player] then
			return
		end
		local holder = New("Folder", { Name = player.Name }, EspGui)
		local obj = Module.Build(holder)
		obj.Holder = holder
		Objects[player] = obj
	end

	local function removeEsp(player)
		local obj = Objects[player]
		if obj then
			obj.Holder:Destroy()
			Objects[player] = nil
		end
	end

	local function refreshCharacter(obj, player)
		local character = player.Character
		if character ~= obj.Character then
			obj.Character = character
			obj.Humanoid = character and character:FindFirstChildOfClass("Humanoid")
			obj.Root = character and character:FindFirstChild("HumanoidRootPart")
			obj.Tool = nil
		end
		if character and (not obj.Humanoid or not obj.Humanoid.Parent) then
			obj.Humanoid = character:FindFirstChildOfClass("Humanoid")
		end
		if character and (not obj.Root or not obj.Root.Parent) then
			obj.Root = character:FindFirstChild("HumanoidRootPart")
		end
	end

	local function update(player, obj, cameraPosition, viewport)
		if not Cfg.Enabled then
			return Module.Hide(obj)
		end
		if not Module.TeamAllows(player) then return Module.Hide(obj) end
		if Cfg.TeamCheck and player.Team ~= nil and player.Team == LocalPlayer.Team then
			return Module.Hide(obj)
		end
		refreshCharacter(obj, player)
		local humanoid, root = obj.Humanoid, obj.Root
		if not humanoid or not root or humanoid.Health <= 0 then
			return Module.Hide(obj)
		end
		local rootPosition = root.Position
		local distance = (cameraPosition - rootPosition).Magnitude
		if distance > Cfg.MaxDistance then
			return Module.Hide(obj)
		end
		local left, top, width, height = espProjection.bounds(Camera,
			rootPosition + TopOffset, rootPosition - BottomOffset, 0.56, 1, 1)
		if not left then return Module.Hide(obj) end
		local cx = left + width / 2
		local w, h = math.floor(width), math.floor(height)
		left, top = math.floor(left), math.floor(top)

		obj.Frame = obj.Frame + 1
		if obj.Frame % 8 == 0 and obj.Character then
			obj.Tool = obj.Character:FindFirstChildOfClass("Tool")
		end
		local toolName = obj.Tool and obj.Tool.Parent == obj.Character and obj.Tool.Name or nil

		Module.Render(obj, {
			left = left,
			top = top,
			w = w,
			h = h,
			cx = cx,
			name = player.DisplayName,
			nameColor = Module.TeamColor(player),
			ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1),
			hp = humanoid.Health,
			dist = math.floor(distance) .. "m",
			tool = toolName,
		})

		setVisible(obj.Tracer, Cfg.Tracer)
		if Cfg.Tracer then
			local fromX, fromY = viewport.X / 2, viewport.Y
			local dx, dy = cx - fromX, top + h - fromY
			obj.Tracer.Position = UDim2.fromOffset(fromX + dx / 2, fromY + dy / 2)
			obj.Tracer.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 1)
			obj.Tracer.Rotation = math.deg(math.atan2(dy, dx))
			obj.Tracer.BackgroundColor3 = Cfg.TracerColor
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			createEsp(player)
		end
	end

	local added = Players.PlayerAdded:Connect(function(player)
		if player ~= LocalPlayer then
			createEsp(player)
		end
	end)
	local removing = Players.PlayerRemoving:Connect(removeEsp)

	RunService:BindToRenderStep(BindName, espProjection.Priority, function()
		Camera = workspace.CurrentCamera
		if not Camera then
			return
		end
		local position, viewport = Camera.CFrame.Position, Camera.ViewportSize
		for player, obj in pairs(Objects) do
			update(player, obj, position, viewport)
		end
	end)

	function Module.Unload()
		added:Disconnect()
		removing:Disconnect()
		RunService:UnbindFromRenderStep(BindName)
		for player in pairs(Objects) do
			removeEsp(player)
		end
		EspGui:Destroy()
	end

	return Module
end

function Library:CreateWindow(opts)
	opts = opts or {}
	local Title = tostring(opts.Title or "Flix")
	local Footer = tostring(opts.Footer or "")
	local Anonymous = opts.Anonymous == true
	local Folder = tostring(opts.ConfigFolder or "Flix")
	local Logo = opts.Logo
	local MenuKey = opts.Keybind or Enum.KeyCode.K
	local Conns = self.Conns


	local Gui = New("ScreenGui", {
		Name = "TiffanyInfectiousSmileMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
	})
	Mount(Gui)
	self.Gui = Gui

	local Root = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(562, 366),
	}, Gui)
	local Scale = New("UIScale", {}, Root)

	local Window
	local function Rescale()
		local s = Gui.AbsoluteSize
		local fit = math.clamp(math.min(s.X * 0.95 / 740, s.Y * 0.95 / 400), 0.25, 1.6)
		local factor = Window and tonumber(Window.SizeFactor) or 1
		local maxScale = math.max(0.25, math.min(s.X * 0.95 / 562, s.Y * 0.95 / 366))
		Scale.Scale = math.clamp(math.min(fit * factor, maxScale), 0.25, 3)
	end
	Rescale()
	table.insert(Conns, Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(Rescale))

	local Track, ScrollLock
	local Listening, JustBound
	local Keybinds = {}
	local SetKeyState, UpdateKeyList
	table.insert(Conns, UIS.InputChanged:Connect(function(i)
		if Track and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			Track(i)
		end
	end))
	table.insert(Conns, UIS.InputEnded:Connect(function(i)
		if Track and IsPress(i) then
			Track = nil
		end
		if ScrollLock and IsPress(i) then
			ScrollLock.ScrollingEnabled = ScrollLock:GetAttribute("CanScroll") == true
			ScrollLock = nil
		end
	end))

	local function Drag(handle, target)
		handle.InputBegan:Connect(function(i)
			if IsPress(i) then
				local s, o = i.Position, target.Position
				Track = function(c)
					local d = (c.Position - s) / Scale.Scale
					target.Position = UDim2.new(o.X.Scale, o.X.Offset + d.X, o.Y.Scale, o.Y.Offset + d.Y)
				end
			end
		end)
	end

	local Main = Box(Root, 0, 0, 562, 366, { C.Black, C.Line }, nil, G.w)
	Drag(Hit(Main, 0, 0, 562, 27), Root)
	Txt(Main, 11, 19, Title, C.Text, nil, 300)
	Box(Main, 9, 27, 544, 311, { C.Black, C.Line }, nil, G.p)
	Fill(Main, 49, 28, 1, 309, C.Line)
	Txt(Main, 11, 356, Footer, C.Dim, nil, 400)
	Txt(Main, 551, 356, tostring(opts.Version or ""), C.Dim, "r", 100)

	local Canvas = New("CanvasGroup", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(51, 59),
		Size = UDim2.fromOffset(500, 278),
	}, Main)
	local PageBody = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, Canvas)

	local Overlay = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(562, 366), ZIndex = 100, ClipsDescendants = false }, Root)
	local Catcher = New("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(-2500, -2500),
		Size = UDim2.fromOffset(6000, 6000),
		Visible = false,
		ZIndex = 1,
	}, Overlay)
	-- A plain Frame avoids offscreen CanvasGroup textures and page-fade races hiding the list.
	local Pop = New("Frame", {
		Name = "FlixDropdownPopup",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(222, 60),
		Visible = false,
		ZIndex = 2,
	}, Overlay)
	Pop:SetAttribute("BysterTransientPopup", true)
	local Picker = New("CanvasGroup", {
		Name = "FlixColorPopup",
		BackgroundColor3 = C.Black,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(135, 111),
		Visible = false,
		ZIndex = 2,
	}, Overlay)
	Picker:SetAttribute("BysterTransientPopup", true)
	local PickerEdge = Fill(Picker, 1, 1, 133, 109, C.Line)
	Fill(PickerEdge, 1, 1, 131, 107, C.B05)
	Grad(Fill(Picker, 2, 2, 131, 2, C.White), C.Dark, C.Accent, 0)
	Fill(Picker, 7, 9, 102, 74, C.Black)
	local SVBase = Fill(Picker, 8, 10, 100, 72, C.White)
	local SVGrad = Grad(SVBase, C.White, C.Accent, 0)
	local SVOver = Fill(SVBase, 0, 0, 100, 72, C.Black)
	New("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90 }, SVOver)
	local SVCur = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(7, 7),
		BackgroundTransparency = 1,
	}, SVBase)
	New("UIStroke", { Color = C.White, Thickness = 1 }, SVCur)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, SVCur)
	Fill(Picker, 115, 9, 12, 74, C.Black)
	local HueBase = Fill(Picker, 116, 10, 10, 72, C.White)
	New("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, RGB(255, 0, 0)),
			ColorSequenceKeypoint.new(1 / 6, RGB(255, 255, 0)),
			ColorSequenceKeypoint.new(2 / 6, RGB(0, 255, 0)),
			ColorSequenceKeypoint.new(3 / 6, RGB(0, 255, 255)),
			ColorSequenceKeypoint.new(4 / 6, RGB(0, 0, 255)),
			ColorSequenceKeypoint.new(5 / 6, RGB(255, 0, 255)),
			ColorSequenceKeypoint.new(1, RGB(255, 0, 0)),
		}),
		Rotation = 90,
	}, HueBase)
	local HueCur = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(14, 3),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
	}, HueBase)
	New("UIStroke", { Color = C.Black, Thickness = 1 }, HueCur)
	Fill(Picker, 7, 89, 18, 12, C.Black)
	local HexSw = Fill(Picker, 8, 90, 16, 10, C.Accent)
	local HexTx = Txt(Picker, 30, 99, "#2A54C8", C.Text)
	local SVHit = Hit(Picker, 8, 10, 100, 72)
	local HueHit = Hit(Picker, 116, 10, 10, 72)

	local PickerItem, OpenBox
	local ph, ps, pv = 0, 0, 0

	local function PickerUpdate()
		local col = Color3.fromHSV(ph, ps, pv)
		SVGrad.Color = ColorSequence.new(C.White, Color3.fromHSV(ph, 1, 1))
		SVCur.Position = UDim2.fromScale(ps, 1 - pv)
		HueCur.Position = UDim2.fromScale(0.5, ph)
		HexSw.BackgroundColor3 = col
		HexTx.Text = "#" .. string.upper(col:ToHex())
		if PickerItem then
			PickerItem.col = col
			if PickerItem.inner and PickerItem.inner.Parent then
				PickerItem.inner.BackgroundColor3 = col
			end
			PickerItem:FireColor()
		end
	end

	SVHit.InputBegan:Connect(function(i)
		if IsPress(i) then
			local function Set(c)
				local p = Pt(c)
				ps = math.clamp((p.X - SVBase.AbsolutePosition.X) / math.max(SVBase.AbsoluteSize.X, 1), 0, 1)
				pv = 1 - math.clamp((p.Y - SVBase.AbsolutePosition.Y) / math.max(SVBase.AbsoluteSize.Y, 1), 0, 1)
				PickerUpdate()
			end
			Set(i)
			Track = Set
		end
	end)

	HueHit.InputBegan:Connect(function(i)
		if IsPress(i) then
			local function Set(c)
				ph = math.clamp((Pt(c).Y - HueBase.AbsolutePosition.Y) / math.max(HueBase.AbsoluteSize.Y, 1), 0, 0.999)
				PickerUpdate()
			end
			Set(i)
			Track = Set
		end
	end)

	local function Close()
		for _, d in ipairs(Pop:GetChildren()) do
			if d:IsA("TextBox") then
				d:ReleaseFocus()
			end
		end
		Pop.Visible = false
		Picker.Visible = false
		Catcher.Visible = false
		PickerItem = nil
		if OpenBox and OpenBox.Parent then
			OpenBox.BackgroundColor3 = C.Line
		end
		OpenBox = nil
	end
	Catcher.MouseButton1Click:Connect(Close)

	local function Summary(it)
		local names = {}
		for _, i in ipairs(it.sel) do
			names[#names + 1] = it.o[i]
		end
		return #names > 0 and table.concat(names, ", ") or "None"
	end

	local function OpenPicker(it, sw)
		Close()
		PickerItem = it
		local sp = (sw.AbsolutePosition - Root.AbsolutePosition) / Scale.Scale
		local px = math.max(0, sp.X + 17 - 135)
		local py = sp.Y + 15
		if py + 111 > 360 then
			py = sp.Y - 117
		end
		Picker.Position = UDim2.fromOffset(px, py)
		Picker.GroupTransparency = 1
		ph, ps, pv = it.col:ToHSV()
		PickerUpdate()
		Catcher.Visible = true
		Picker.Visible = true
		Tw(Picker, 0.18, { GroupTransparency = 0 })
	end

	local function OpenDropdown(it, bx)
		Close()
		OpenBox = bx
		bx.BackgroundColor3 = C.Accent
		local ap = (bx.AbsolutePosition - Root.AbsolutePosition) / Scale.Scale
		local rows = math.clamp(#it.o, 1, 8)
		local h = rows * 16 + 24
		local px = math.clamp(ap.X, 2, 562 - 222 - 2)
		local py, dir = ap.Y + 16, 1
		if py + h > 360 then
			py, dir = math.max(ap.Y - h + 4, 2), -1
		end
		Pop:ClearAllChildren()
		Pop.Position = UDim2.fromOffset(px, py - 8 * dir)
		Pop.Size = UDim2.fromOffset(222, h)
		Box(Pop, 0, 0, 222, h, { C.Black, C.Line }, nil, G.d)
		local sb = Box(Pop, 2, 2, 218, 17, { C.Line }, nil, G.p)
		local tb = New("TextBox", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(8, 2),
			Size = UDim2.fromOffset(206, 17),
			Text = "",
			PlaceholderText = "Search...",
			PlaceholderColor3 = C.Dim,
			TextColor3 = C.Text,
			TextSize = 13,
			Font = Enum.Font.Code,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		}, Pop)
		if ProggyFont then
			tb.FontFace = ProggyFont
		end
		local query, list = "", nil
		local function Draw(reset)
			local keep = (list and not reset) and list.CanvasPosition or Vector2.zero
			if list then
				list:Destroy()
			end
			local shown = {}
			for i, name in ipairs(it.o) do
				if query == "" or string.find(string.lower(name), query, 1, true) then
					shown[#shown + 1] = i
				end
			end
			local over = #shown > rows
			list = New("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(2, 22),
				Size = UDim2.fromOffset(218, rows * 16),
				CanvasSize = UDim2.fromOffset(0, math.max(#shown, 1) * 16),
				ScrollBarThickness = over and 2 or 0,
				ScrollBarImageColor3 = C.Accent,
				ScrollingEnabled = over,
				ElasticBehavior = Enum.ElasticBehavior.Never,
			}, Pop)
			if #shown == 0 then
				Txt(list, 6, 12, "No results", C.Dim)
			end
			for k, i in ipairs(shown) do
				local base = (k - 1) * 16
				local on = table.find(it.sel, i) ~= nil
				local row = New("TextButton", {
					BackgroundColor3 = C.Hover,
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Text = "",
					AutoButtonColor = false,
					Position = UDim2.fromOffset(0, base),
					Size = UDim2.fromOffset(218, 16),
				}, list)
				Txt(list, 6, 12 + base, it.o[i], on and C.Accent2 or C.Dim)
				if on then
					local t1 = Fill(list, 0, 0, 3, 1, C.Accent2)
					t1.AnchorPoint = Vector2.new(0.5, 0.5)
					t1.Position = UDim2.fromOffset(205.25, 9.25 + base)
					t1.Rotation = 45
					local t2 = Fill(list, 0, 0, 7, 1, C.Accent2)
					t2.AnchorPoint = Vector2.new(0.5, 0.5)
					t2.Position = UDim2.fromOffset(209, 8 + base)
					t2.Rotation = -45
				end
				row.MouseEnter:Connect(function()
					Tw(row, 0.12, { BackgroundTransparency = 0 })
				end)
				row.MouseLeave:Connect(function()
					Tw(row, 0.12, { BackgroundTransparency = 1 })
				end)
				row.MouseButton1Click:Connect(function()
					if it.multi then
						local sel = table.clone(it.sel)
						local j = table.find(sel, i)
						if j then
							table.remove(sel, j)
						else
							table.insert(sel, i)
						end
						local names = {}
						for _, s in ipairs(sel) do
							names[#names + 1] = it.o[s]
						end
						it:Set(names)
						Draw()
					else
						it:Set(it.o[i])
						Draw()
						task.delay(0.13, function()
							if OpenBox == bx then
								Close()
							end
						end)
					end
				end)
			end
			list.CanvasPosition = keep
		end
		tb:GetPropertyChangedSignal("Text"):Connect(function()
			query = string.lower(tb.Text)
			Draw(true)
		end)
		tb.Focused:Connect(function()
			Tw(sb, 0.12, { BackgroundColor3 = C.Accent })
		end)
		tb.FocusLost:Connect(function()
			Tw(sb, 0.12, { BackgroundColor3 = C.Line })
		end)
		Draw(true)
		Pop.Visible = true
		Catcher.Visible = true
		Tw(Pop, 0.16, { Position = UDim2.fromOffset(px, py) })
	end

	local function RenderItem(p, X, y, it, sc)
		local t = it.t
		if t == "h" then
			local w = #it.n * 7 + 8
			Txt(p, X, y + 10, it.n, C.Accent2)
			Fill(p, X + w, y + 6, 222 - w, 1, C.Line)
			return y + 22
		elseif t == "l" then
			local lb = Txt(p, X, y + 8, it.v, it.labelColor or C.Dim, nil, 222)
			lb.TextTruncate = Enum.TextTruncate.AtEnd
			it.refresh = function()
				lb.Text = it.v
			end
			return y + 16
		elseif t == "t" then
			local b = X + (it.indent and 10 or 0)
			local cb = Box(p, b, y, 10, 10, { C.Check }, C.Box)
			local ck = Fill(cb, 1, 1, 8, 8, C.White)
			Grad(ck, C.Accent, C.Dark, 45)
			ck.BackgroundTransparency = it.v and 0 or 1
			local lb = Txt(p, b + 14, y + 8, it.n, it.v and C.Text or C.Dim)
			local hit = Hit(p, X, y - 3, 222, 16)
			hit.MouseEnter:Connect(function()
				Tw(cb, 0.12, { BackgroundColor3 = C.Accent })
				if not it.v then
					Tw(lb, 0.12, { TextColor3 = RGB(150, 155, 180) })
				end
			end)
			hit.MouseLeave:Connect(function()
				Tw(cb, 0.12, { BackgroundColor3 = C.Check })
				Tw(lb, 0.12, { TextColor3 = it.v and C.Text or C.Dim })
			end)
			hit.MouseButton1Click:Connect(function()
				it:Set(not it.v)
			end)
			if it.col then
				local sw, inner = Box(p, X + 206, y, 17, 9, { C.Black }, it.col)
				it.inner = inner
				Hit(p, X + 206, y, 17, 9).MouseButton1Click:Connect(function()
					OpenPicker(it, sw)
				end)
			end
			it.refresh = function()
				Tw(ck, 0.2, { BackgroundTransparency = it.v and 0 or 1 })
				Tw(lb, 0.2, { TextColor3 = it.v and C.Text or C.Dim })
				if it.inner then
					it.inner.BackgroundColor3 = it.col
				end
			end
			return y + 16
		elseif t == "c" then
			Txt(p, X, y + 8, it.n, C.Dim)
			local sw, inner = Box(p, X + 206, y, 17, 9, { C.Text }, it.col)
			it.inner = inner
			Hit(p, X, y - 3, 222, 16).MouseButton1Click:Connect(function()
				OpenPicker(it, sw)
			end)
			it.refresh = function()
				inner.BackgroundColor3 = it.col
			end
			return y + 18
		elseif t == "s" then
			Txt(p, X, y + 10, it.n, C.Dim)
			local function text()
				return string.format("%g", it.v) .. it.u
			end
			local function width()
				return math.round(220 * (it.v - it.min) / math.max(it.max - it.min, 1e-9))
			end
			local vl = Txt(p, X + 222, y + 10, text(), C.Dim, "r", 100)
			Box(p, X, y + 14, 222, 7, { C.Line }, C.B07)
			local fl = Fill(p, X + 1, y + 15, width(), 5, C.White)
			Grad(fl, C.Dark, C.Accent, 0)
			local hit = Hit(p, X, y - 3, 222, 26)
			local function Slide(c)
				local r = math.clamp((Pt(c).X - hit.AbsolutePosition.X) / hit.AbsoluteSize.X, 0, 1)
				it:Set(it.min + r * (it.max - it.min))
			end
			hit.InputBegan:Connect(function(i)
				if IsPress(i) then
					Close()
					Slide(i)
					Track = Slide
					ScrollLock = sc
					sc.ScrollingEnabled = false
				end
			end)
			it.refresh = function()
				vl.Text = text()
				Tw(fl, 0.1, { Size = UDim2.fromOffset(width(), 5) })
			end
			return y + 26
		elseif t == "b" then
			local bt = Box(p, X, y, 222, 18, { C.Black, C.Line }, nil, G.p)
			local edge = bt:FindFirstChildOfClass("Frame")
			local lb = Txt(p, X + 111, y + 12, it.n, C.Text, "c", 222)
			local hit = Hit(p, X, y, 222, 18)
			hit.MouseEnter:Connect(function()
				Tw(edge, 0.15, { BackgroundColor3 = C.Accent })
				Tw(lb, 0.15, { TextColor3 = C.White })
			end)
			hit.MouseLeave:Connect(function()
				Tw(edge, 0.15, { BackgroundColor3 = C.Line })
				Tw(lb, 0.15, { TextColor3 = C.Text })
			end)
			hit.MouseButton1Click:Connect(function()
				Tw(edge, 0.06, { BackgroundColor3 = C.Accent2 })
				task.delay(0.08, function()
					Tw(edge, 0.2, { BackgroundColor3 = C.Accent })
				end)
				task.spawn(Safe, it.Callback)
			end)
			return y + 24
		elseif t == "k" then
			local lb = Txt(p, X, y + 9, it.n, C.Dim, nil, 150)
			lb.TextTruncate = Enum.TextTruncate.AtEnd
			local bx = Box(p, X + 150, y - 1, 72, 14, { C.Line }, nil, G.p)
			local kt = Txt(p, X + 186, y + 9, "", C.Text, "c", 72)
			local hit = Hit(p, X + 150, y - 1, 72, 14)
			local function Draw()
				kt.Text = it.listening and "..." or ("[" .. it.v .. "]")
				Tw(bx, 0.12, { BackgroundColor3 = it.listening and C.Accent or C.Line })
			end
			hit.MouseButton1Click:Connect(function()
				Close()
				if Listening and Listening ~= it then
					Listening.listening = false
					Listening:Refresh()
				end
				it.listening = true
				Listening = it
				Draw()
			end)
			hit.MouseButton2Click:Connect(function()
				local order = { Toggle = "Hold", Hold = "Always", Always = "Toggle" }
				it.mode = order[it.mode] or "Toggle"
				SetKeyState(it, it.mode == "Always")
				UpdateKeyList()
			end)
			it.refresh = Draw
			Draw()
			return y + 18
		elseif t == "i" then
			Txt(p, X, y + 10, it.n, C.Dim)
			local bx = Box(p, X, y + 14, 222, 16, { C.Line }, nil, G.p)
			local tb = New("TextBox", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(X + 6, y + 14),
				Size = UDim2.fromOffset(210, 16),
				Text = it.v,
				PlaceholderText = it.ph,
				PlaceholderColor3 = C.Dim,
				TextColor3 = C.Text,
				TextSize = 13,
				Font = Enum.Font.Code,
				TextXAlignment = Enum.TextXAlignment.Left,
				ClearTextOnFocus = false,
			}, p)
			if ProggyFont then
				tb.FontFace = ProggyFont
			end
			tb.Focused:Connect(function()
				Close()
				Tw(bx, 0.12, { BackgroundColor3 = C.Accent })
			end)
			tb.FocusLost:Connect(function()
				Tw(bx, 0.12, { BackgroundColor3 = C.Line })
				if tb.Text ~= it.v then
					it:Set(tb.Text)
				end
			end)
			it.refresh = function()
				tb.Text = it.v
			end
			return y + 36
		end
		Txt(p, X, y + 10, it.n, C.Dim)
		local bx = Box(p, X, y + 14, 222, 16, { C.Line }, nil, G.p)
		local sv = Txt(p, X + 6, y + 25, Summary(it), C.Text, nil, 200)
		sv.TextTruncate = Enum.TextTruncate.AtEnd
		for k = 0, 2 do
			Fill(p, X + 208, y + 19 + k * 3, 8, 1, C.Dim)
		end
		local hit = Hit(p, X, y - 3, 222, 36)
		hit.MouseEnter:Connect(function()
			if OpenBox ~= bx then
				Tw(bx, 0.12, { BackgroundColor3 = C.Check })
			end
		end)
		hit.MouseLeave:Connect(function()
			if OpenBox ~= bx then
				Tw(bx, 0.12, { BackgroundColor3 = C.Line })
			end
		end)
		hit.MouseButton1Click:Connect(function()
			if OpenBox == bx then
				Close()
			else
				OpenDropdown(it, bx)
			end
		end)
		it.refresh = function()
			sv.Text = Summary(it)
		end
		return y + 36
	end

	local function RenderSection(sc, y, sec)
		local top = Box(sc, 0, y, 240, 60, { C.Line }, nil, G.p)
		Txt(top, 8, 14, sec.title, C.Text)
		Fill(top, 1, 19, 238, 1, C.Line)
		local iy = 26
		for _, it in ipairs(sec.items) do
			if not it.hidden then
				iy = RenderItem(top, 8, iy, it, sc)
			end
		end
		local h = math.max(iy + 4, 34)
		top.Size = UDim2.fromOffset(240, h)
		return h
	end

	local Pages, si, ti = {}, 1, 1
	Window = { Library = Library, Root = Root, Scale = Scale, Rescale = Rescale }

	local function RenderTab(tab)
		if tab.Build then
			return tab.Build(PageBody)
		end
		for ci, side in ipairs({ "Left", "Right" }) do
			local sc, Fit = MakeScroll(PageBody, ci == 1 and 6 or 254, 8, 240, 265, false)
			sc:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
				if Pop.Visible or Picker.Visible then
					Close()
				end
			end)
			local y = 0
			for _, sec in ipairs(tab.cols[side]) do
				y = y + RenderSection(sc, y, sec) + 6
			end
			Fit(math.max(y - 6, 0))
		end
	end

	local function Show()
		Close()
		PageBody:ClearAllChildren()
		local page = Pages[si]
		local tab = page and page.tabs[ti]
		if Window.PreviewPanel then
			Window.PreviewPanel.Visible = tab ~= nil and tab.preview == true
		end
		if tab then
			RenderTab(tab)
		end
		Canvas.GroupTransparency = 1
		Tw(Canvas, 0.2, { GroupTransparency = 0 })
	end

	local TabScroll, TabFit = MakeScroll(Main, 57, 35, 494, 24, true)
	local SbScroll, SbFit = MakeScroll(Main, 11, 35, 36, 299, false)
	local TabLabels, TabInd, SbInd, SbIcons = {}, nil, nil, {}

	local function DrawTabs()
		TabScroll:ClearAllChildren()
		TabLabels = {}
		local tabs = Pages[si] and Pages[si].tabs or {}
		if #tabs == 0 then
			return TabFit(0)
		end
		for i = 1, #tabs do
			Box(TabScroll, (i - 1) * 86, 0, 84, 24, { C.Black, C.Line }, nil, G.p)
		end
		TabInd = Box(TabScroll, (ti - 1) * 86, 0, 84, 24, { C.Black, C.Line }, nil, G.d)
		Grad(Fill(TabInd, 1, 1, 82, 2, C.White), C.Dark, C.Accent, 0)
		for i, t in ipairs(tabs) do
			TabLabels[i] = Txt(TabScroll, 42 + (i - 1) * 86, 16, t.name, i == ti and C.Text or C.Dim, "c", 84)
		end
		for i = 1, #tabs do
			local h = Hit(TabScroll, (i - 1) * 86, 0, 84, 24)
			h.MouseEnter:Connect(function()
				if i ~= ti and TabLabels[i] then
					Tw(TabLabels[i], 0.12, { TextColor3 = RGB(150, 155, 180) })
				end
			end)
			h.MouseLeave:Connect(function()
				if i ~= ti and TabLabels[i] then
					Tw(TabLabels[i], 0.12, { TextColor3 = C.Dim })
				end
			end)
			h.MouseButton1Click:Connect(function()
				if i == ti then
					return
				end
				ti = i
				Tw(TabInd, 0.35, { Position = UDim2.fromOffset((i - 1) * 86, 0) })
				for k, l in ipairs(TabLabels) do
					Tw(l, 0.2, { TextColor3 = k == i and C.Text or C.Dim })
				end
				local left, cur = (i - 1) * 86, TabScroll.CanvasPosition.X
				if left < cur then
					Tw(TabScroll, 0.2, { CanvasPosition = Vector2.new(left, 0) })
				elseif left + 84 > cur + 494 then
					Tw(TabScroll, 0.2, { CanvasPosition = Vector2.new(left + 84 - 494, 0) })
				end
				Show()
			end)
		end
		TabFit(#tabs * 86 - 2)
		local left = (ti - 1) * 86
		if left + 84 > 494 then
			TabScroll.CanvasPosition = Vector2.new(left + 84 - 494, 0)
		end
	end

	local function SelectPage(i)
		si, ti = i, 1
		if SbInd then
			Tw(SbInd, 0.35, { Position = UDim2.fromOffset(0, (i - 1) * 40) })
		end
		for k, im in ipairs(SbIcons) do
			Tw(im, 0.25, { ImageColor3 = k == i and C.Text or C.Dim })
		end
		DrawTabs()
		Show()
	end

	local function DrawSidebar()
		SbScroll:ClearAllChildren()
		SbIcons = {}
		for i = 1, #Pages do
			Box(SbScroll, 0, (i - 1) * 40, 36, 36, { C.Black, C.Line }, nil, G.p)
		end
		SbInd = Box(SbScroll, 0, (si - 1) * 40, 36, 36, { C.Black, C.Line }, nil, G.d)
		Grad(Fill(SbInd, 1, 1, 2, 34, C.White), G.v[1], G.v[2], 90)
		for i, page in ipairs(Pages) do
			local img = New("ImageLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(8, 8 + (i - 1) * 40),
				Size = UDim2.fromOffset(20, 20),
				ImageColor3 = i == si and C.Text or C.Dim,
				ScaleType = Enum.ScaleType.Fit,
			}, SbScroll)
			if page.icon then
            ApplyIcon(img, page.icon)
        else
            img.Visible = false
            Txt(SbScroll, 18, 24 + (i - 1) * 40, page.name:sub(1, 2):upper(), i == si and C.Text or C.Dim, "c", 32)
        end
			SbIcons[i] = img
		end
		for i = 1, #Pages do
			local h = Hit(SbScroll, 0, (i - 1) * 40, 36, 36)
			h.MouseEnter:Connect(function()
				if i ~= si then
					Tw(SbIcons[i], 0.12, { ImageColor3 = RGB(150, 155, 180) })
				end
			end)
			h.MouseLeave:Connect(function()
				if i ~= si then
					Tw(SbIcons[i], 0.12, { ImageColor3 = C.Dim })
				end
			end)
			h.MouseButton1Click:Connect(function()
				if i ~= si then
					SelectPage(i)
				end
			end)
		end
		SbFit(#Pages * 40 - 4)
	end

	local Dirty = false
	local function Queue()
		if Dirty then
			return
		end
		Dirty = true
		task.defer(function()
			Dirty = false
			si = math.clamp(si, 1, math.max(#Pages, 1))
			DrawSidebar()
			DrawTabs()
			Show()
		end)
	end

	local SectionApi, PageApi, TabApi = {}, {}, {}
	SectionApi.__index = SectionApi
	PageApi.__index = PageApi
	TabApi.__index = TabApi

	function Window:AddPage(name, icon)
		local page = setmetatable({ name = tostring(name), icon = icon, tabs = {} }, PageApi)
		table.insert(Pages, page)
		Queue()
		return page
	end

	function PageApi:AddTab(name)
		local tab = setmetatable({ name = tostring(name), page = self, cols = { Left = {}, Right = {} }, count = 0 }, TabApi)
		table.insert(self.tabs, tab)
		Queue()
		return tab
	end

	function TabApi:AddSection(title, side)
		if side ~= "Left" and side ~= "Right" then
			side = #self.cols.Left <= #self.cols.Right and "Left" or "Right"
		end
		local sec = setmetatable({ title = tostring(title), items = {}, tab = self }, SectionApi)
		table.insert(self.cols[side], sec)
		Queue()
		return sec
	end

	local function AddItem(sec, it, opts, name)
		opts = opts or {}
		it.n = tostring(name or "")
		it.Callback = opts.Callback
		it.ColorCallback = opts.ColorCallback
		if it.t ~= "h" and it.t ~= "l" and it.t ~= "b" then
			local flag = opts.Flag or (sec.tab.page.name .. ":" .. sec.tab.name .. ":" .. sec.title .. ":" .. it.n)
			local base, n = flag, 1
			while Library.Items[flag] do
				n = n + 1
				flag = base .. "#" .. n
			end
			it.flag = flag
		end
		it.hidden = opts.Hidden == true
		it.requeue = Queue
		setmetatable(it, Item)
		table.insert(sec.items, it)
		if it.flag then
			it.default, it.defcol = it:Get(), it.col
			if not opts.Skip then
				Library.Items[it.flag] = it
			end
			Library.Flags[it.flag] = it:Get()
		end
		local cur = Pages[si]
		if cur and cur.tabs[ti] == sec.tab then
			Queue()
		end
		return it
	end

	function SectionApi:AddHeader(text)
		return AddItem(self, { t = "h" }, nil, text)
	end

	function SectionApi:AddLabel(o)
		o = type(o) == "table" and o or { Name = o }
		local it = AddItem(self, { t = "l", v = tostring(o.Name or o.Text or ""), labelColor = ToColor(o.Color) }, o, o.Name or o.Text)
		return it
	end

	function SectionApi:AddButton(o)
		return AddItem(self, { t = "b" }, o, o.Name)
	end

	function SectionApi:AddToggle(o)
		return AddItem(self, { t = "t", v = o.Default == true, indent = o.Indent, col = ToColor(o.Color) }, o, o.Name)
	end

	function SectionApi:AddColorPicker(o)
		return AddItem(self, { t = "c", col = ToColor(o.Default) or C.Accent }, o, o.Name)
	end

	function SectionApi:AddTextbox(o)
		return AddItem(self, { t = "i", v = tostring(o.Default or ""), ph = tostring(o.Placeholder or "") }, o, o.Name)
	end

	function SectionApi:AddSlider(o)
		local min, max = o.Min or 0, o.Max or 100
		local it = { t = "s", min = min, max = max, inc = o.Increment or 1, u = o.Suffix or "", v = min }
		AddItem(self, it, o, o.Name)
		it:Set(o.Default or min, true)
		it.default = it.v
		Library.Flags[it.flag] = it.v
		return it
	end

	function SectionApi:AddKeybind(o)
		local mode = o.Mode
		if mode ~= "Hold" and mode ~= "Always" then
			mode = "Toggle"
		end
		local it = { t = "k", v = "None", mode = mode, state = false }
		AddItem(self, it, o, o.Name)
		it.StateCallback = o.StateCallback
		it:Set(o.Default or "None", true)
		it.default = it.v
		Library.Flags[it.flag] = it.v
		Library.Flags[it.flag .. "_State"] = false
		table.insert(Keybinds, it)
		if mode == "Always" then
			SetKeyState(it, true)
		end
		return it
	end

	function SectionApi:AddDropdown(o)
		local it = { t = "d", o = o.Options or {}, sel = { 1 }, multi = o.Multi == true }
		AddItem(self, it, o, o.Name)
		if o.Default ~= nil then
			it:Set(o.Default, true)
		end
		it.default = it:Get()
		Library.Flags[it.flag] = it.default
		return it
	end

	local Watermark = Box(Root, 0, -24, 200, 20, { C.Black, C.Line }, nil, G.p)
	Grad(Fill(Watermark, 1, 1, 198, 2, C.White), C.Dark, C.Accent, 0)
	local WmText = Txt(Watermark, 8, 14, "", C.Text, nil, 600)
	local WmBar = Watermark:FindFirstChildWhichIsA("Frame"):FindFirstChildWhichIsA("Frame")

	local Toggle = New("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 80),
		Size = UDim2.fromOffset(44, 44),
	}, Gui)
	Box(Toggle, 0, 0, 44, 44, { C.Black, C.Line }, nil, G.d)
	Grad(Fill(Toggle, 1, 1, 42, 2, C.White), C.Dark, C.Accent, 0)
	local ToggleLogo = New("ImageLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 8),
		Size = UDim2.fromOffset(32, 32),
		ScaleType = Enum.ScaleType.Fit,
	}, Toggle)
	if Logo and Logo ~= "" then
		ApplyIcon(ToggleLogo, Logo)
	else
		Txt(Toggle, 22, 26, string.upper(string.sub(Title, 1, 1)), C.Text, "c", 44)
	end
	local ToggleHit = Hit(Toggle, 0, 0, 44, 44)
	ToggleHit.ZIndex = 5

	local Backdrop = New("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Visible = false,
	}, Gui)

	local MenuOpen = true
	local Saved = Root.Position

	local function SetMenu(v)
		MenuOpen = v
		Window.Enabled = v
		Close()
		Tw(ToggleLogo, 0.2, { ImageTransparency = v and 0 or 0.45 })
		local down = function(p)
			return UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + 18)
		end
		if v then
			Root.Position = down(Saved)
			Root.Visible = true
			Backdrop.Visible = true
			Tw(Backdrop, 0.3, { BackgroundTransparency = 0.55 })
			Tw(Root, 0.28, { Position = Saved })
		else
			Saved = Root.Position
			Tw(Root, 0.2, { Position = down(Saved) })
			Tw(Backdrop, 0.3, { BackgroundTransparency = 1 })
			task.delay(0.3, function()
				if not MenuOpen then
					Root.Visible = false
					Backdrop.Visible = false
				end
			end)
		end
	end
	Window.SetMenu = function(_, v)
		SetMenu(v)
		Window.Enabled = v
	end

	ToggleHit.InputBegan:Connect(function(i)
		if not IsPress(i) then
			return
		end
		local start = Vector2.new(i.Position.X, i.Position.Y)
		local origin = Toggle.Position
		local moved = false
		Track = function(c)
			local d = Vector2.new(c.Position.X, c.Position.Y) - start
			if d.Magnitude > 6 then
				moved = true
			end
			if moved then
				local size = Gui.AbsoluteSize
				Toggle.Position = UDim2.fromOffset(
					math.clamp(origin.X.Offset + d.X, 0, size.X - 44),
					math.clamp(origin.Y.Offset + d.Y, 0, size.Y - 44)
				)
			end
		end
		local conn
		conn = i.Changed:Connect(function()
			if i.UserInputState == Enum.UserInputState.End then
				conn:Disconnect()
				if not moved then
					SetMenu(not MenuOpen)
				end
			end
		end)
	end)

	-- MenuKey listener disabled: the script owns the RightShift toggle (handles TextBox focus).

	local KeyListWidth = 150
	local KeyListFrame = Box(Gui, 12, 140, KeyListWidth, 22, { C.Black, C.Line }, nil, G.p)
	Grad(Fill(KeyListFrame, 1, 1, KeyListWidth - 2, 2, C.White), C.Dark, C.Accent, 0)
	Txt(KeyListFrame, 8, 17, "Keybinds", C.Text, nil, 120)
	KeyListFrame.Visible = opts.KeybindList ~= false
	local KeyRows = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, KeyListFrame)
	local KeyDrag = Hit(KeyListFrame, 0, 0, KeyListWidth, 20)
	KeyDrag.InputBegan:Connect(function(i)
		if IsPress(i) then
			local start, origin = Vector2.new(i.Position.X, i.Position.Y), KeyListFrame.Position
			Track = function(c)
				local d = Vector2.new(c.Position.X, c.Position.Y) - start
				KeyListFrame.Position = UDim2.fromOffset(origin.X.Offset + d.X, origin.Y.Offset + d.Y)
			end
		end
	end)

	UpdateKeyList = function()
		KeyRows:ClearAllChildren()
		local n = 0
		for _, it in ipairs(Keybinds) do
			if it.state then
				local y = 38 + n * 14
				local nm = Txt(KeyRows, 8, y, it.n, C.Text, nil, 76)
				nm.TextTruncate = Enum.TextTruncate.AtEnd
				Txt(KeyRows, KeyListWidth - 8, y, "[" .. it.v .. "]", C.Dim, "r", 60)
				n = n + 1
			end
		end
		KeyListFrame.Size = UDim2.fromOffset(KeyListWidth, 22 + (n > 0 and n * 14 + 6 or 0))
	end

	SetKeyState = function(it, s)
		if it.state == s then
			return
		end
		it.state = s
		Library.Flags[it.flag .. "_State"] = s
		Safe(it.StateCallback, s)
		UpdateKeyList()
	end

	table.insert(Conns, UIS.InputBegan:Connect(function(i, processed)
		if Listening then
			if i.UserInputType == Enum.UserInputType.Keyboard then
				local it = Listening
				Listening, JustBound = nil, true
				task.defer(function()
					JustBound = false
				end)
				it.listening = false
				it:Set(i.KeyCode == Enum.KeyCode.Escape and "None" or i.KeyCode.Name)
				it:Refresh()
				UpdateKeyList()
			end
			return
		end
		if processed or i.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		for _, it in ipairs(Keybinds) do
			if it.v ~= "None" and it.v == i.KeyCode.Name then
				if it.mode == "Hold" then
					SetKeyState(it, true)
				elseif it.mode == "Toggle" then
					SetKeyState(it, not it.state)
				end
			end
		end
	end))

	table.insert(Conns, UIS.InputEnded:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		for _, it in ipairs(Keybinds) do
			if it.mode == "Hold" and it.v == i.KeyCode.Name then
				SetKeyState(it, false)
			end
		end
	end))

	local NoteHolder = New("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(220, 300),
	}, Gui)
	New("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
	}, NoteHolder)

	function Window:Notify(o)
		o = type(o) == "table" and o or { Text = o }
		local group = New("CanvasGroup", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(220, 38),
			GroupTransparency = 1,
		}, NoteHolder)
		local card = Box(group, 0, 0, 220, 38, { C.Black, C.Line }, nil, G.p)
		Fill(card, 1, 1, 2, 36, C.Accent)
		Txt(card, 10, 15, tostring(o.Title or Title), C.Accent2, nil, 200)
		local body = Txt(card, 10, 30, tostring(o.Text or ""), C.Text, nil, 204)
		body.TextTruncate = Enum.TextTruncate.AtEnd
		Tw(group, 0.2, { GroupTransparency = 0 })
		task.delay(tonumber(o.Duration) or 4, function()
			Tw(group, 0.25, { GroupTransparency = 1 })
			task.wait(0.3)
			group:Destroy()
		end)
		return group
	end

	Library.Notify = function(_, o)
		return Window:Notify(o)
	end

	function Window:SetKeybindList(v)
		KeyListFrame.Visible = v == true
	end

	function Window:SetWatermark(v)
		Watermark.Visible = v == true
	end

	SetMenu(true)

	local Acc, Frames = 0, 0
	table.insert(Conns, RunService.RenderStepped:Connect(function(dt)
		Acc, Frames = Acc + dt, Frames + 1
		if Acc < 0.5 then
			return
		end
		local ping, mem = 0, 0
		pcall(function()
			ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
			mem = Stats:GetTotalMemoryUsageMb()
		end)
		WmText.Text = string.format("%s | fps: %d | ping: %dms | mem: %dmb", Title, math.floor(Frames / Acc + 0.5), ping, math.floor(mem))
		Watermark.Size = UDim2.fromOffset(math.max(math.ceil(WmText.TextBounds.X) + 20, 120), 20)
		Acc, Frames = 0, 0
	end))

	local HomeRefs = {}
	local GameName = game.Name
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(game.PlaceId)
		end)
		if ok and type(info) == "table" and info.Name then
			GameName = info.Name
			if HomeRefs.game and HomeRefs.game.Parent then
				HomeRefs.game.Text = GameName
			end
		end
	end)

	local function HomeUpdate()
		if not HomeRefs.players or not HomeRefs.players.Parent then
			return
		end
		local count, max = #Players:GetPlayers(), Players.MaxPlayers
		HomeRefs.players.Text = count .. " / " .. max .. " players"
		HomeRefs.bar.Size = UDim2.fromOffset(math.max(math.floor(418 * math.clamp(count / math.max(max, 1), 0, 1)), 1), 4)
		local s = math.floor(workspace.DistributedGameTime)
		HomeRefs.uptime.Text = string.format("%02d:%02d:%02d", math.floor(s / 3600), math.floor((s % 3600) / 60), s % 60)
		local ping = 0
		pcall(function()
			ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
		end)
		HomeRefs.ping.Text = ping .. "ms"
	end

	local function HomeBuild(p)
		table.clear(HomeRefs)
		Box(p, 6, 8, 488, 265, { C.Line }, nil, G.p)
		Txt(p, 14, 22, "Profile", C.Text)
		Fill(p, 7, 27, 486, 1, C.Line)
		local _, avatarBox = Box(p, 14, 36, 60, 60, { C.Line }, C.B07)
		if not Anonymous then
			New("ImageLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ScaleType = Enum.ScaleType.Crop,
				Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150",
			}, avatarBox)
		end
		Txt(p, 84, 50, Anonymous and "Anonymous" or LocalPlayer.DisplayName, C.Text, nil, 260)
		Grad(Fill(p, 84, 56, 402, 1, C.White), C.Dark, C.Accent, 0)
		Txt(p, 84, 72, Anonymous and "@hidden" or ("@" .. LocalPlayer.Name), C.Accent2, nil, 260)
		Txt(p, 84, 88, "User ID  " .. (Anonymous and "hidden" or LocalPlayer.UserId), C.Dim, nil, 260)
		Txt(p, 486, 72, "Account age", C.Dim, "r", 150)
		Txt(p, 486, 88, Anonymous and "hidden" or (LocalPlayer.AccountAge .. " days"), C.Text, "r", 150)

		local hw = #"Current Game" * 7 + 8
		Txt(p, 14, 122, "Current Game", C.Accent2)
		Fill(p, 14 + hw, 118, 472 - hw, 1, C.Line)
		local _, iconBox = Box(p, 14, 132, 44, 44, { C.Line }, C.B07)
		New("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Crop,
			Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150",
		}, iconBox)
		HomeRefs.game = Txt(p, 66, 150, GameName, C.Text, nil, 420)
		HomeRefs.players = Txt(p, 66, 164, "", C.Accent2, nil, 420)
		Box(p, 66, 170, 420, 6, { C.Line }, C.B07)
		HomeRefs.bar = Fill(p, 67, 171, 1, 4, C.White)
		Grad(HomeRefs.bar, C.Dark, C.Accent, 0)
		Fill(p, 7, 184, 486, 1, C.Line)

		local jobId = game.JobId ~= "" and string.sub(game.JobId, 1, 18) or "Studio"
		local rows = {
			{ "Place ID", tostring(game.PlaceId) },
			{ "Game ID", tostring(game.GameId) },
			{ "Server ID", jobId },
			{ "Server uptime", "" },
			{ "Ping", "" },
		}
		for i, r in ipairs(rows) do
			local y = 200 + (i - 1) * 16
			Txt(p, 14, y, r[1], C.Dim)
			local v = Txt(p, 486, y, r[2], C.Text, "r", 300)
			if i == 4 then
				HomeRefs.uptime = v
			elseif i == 5 then
				HomeRefs.ping = v
			end
		end
		HomeUpdate()
	end

	local HomeAcc = 0
	table.insert(Conns, RunService.Heartbeat:Connect(function(dt)
		HomeAcc = HomeAcc + dt
		if HomeAcc >= 1 then
			HomeAcc = 0
			HomeUpdate()
		end
	end))

	function Window:AddHomeManager()
		local page = self:AddPage("Home", "home")
		local tab = page:AddTab("Home")
		tab.Build = HomeBuild
		return page
	end

	function Window:AddEspManager(page)
		local Esp = Library.Esp or CreateEsp()
		Library.Esp = Esp
		local Cfg = Esp.Cfg
		local tab = page:AddTab("ESP")
		tab.preview = true
		local list = {}

		local function bind(item, key, fn)
			item.Callback = function(v)
				Cfg[key] = fn and fn(v) or v
				Esp.Refresh()
			end
			list[#list + 1] = item
			return item
		end

		local function bindColor(item, key)
			item.ColorCallback = function(c)
				Cfg[key] = c
				Esp.Refresh()
			end
			return item
		end

		local players = tab:AddSection("Players", "Left")
		local extras = tab:AddSection("Extras", "Right")
		bind(players:AddToggle({ Name = "Enabled", Flag = "Esp.Enabled" }), "Enabled")
		bindColor(bind(players:AddToggle({ Name = "Box", Default = true, Color = "#ffffff", Flag = "Esp.Box" }), "Box"), "BoxColor")
		bindColor(bind(players:AddToggle({ Name = "Name", Default = true, Color = "#ffffff", Flag = "Esp.Name" }), "Name"), "NameColor")
		bind(players:AddToggle({ Name = "Health bar", Default = true, Flag = "Esp.Health" }), "Health")
		bind(players:AddToggle({ Name = "Weapon", Default = true, Flag = "Esp.Tool" }), "Tool")
		bind(players:AddSlider({ Name = "Max distance", Default = 1600, Min = 100, Max = 5000, Increment = 50, Suffix = "m", Flag = "Esp.MaxDistance" }), "MaxDistance")
		bindColor(bind(extras:AddToggle({ Name = "Box fill", Default = true, Color = "#788cff", Flag = "Esp.BoxFill" }), "BoxFill"), "FillColor")
		bindColor(bind(extras:AddToggle({ Name = "Distance", Default = true, Color = "#c8c8c8", Flag = "Esp.Distance" }), "Distance"), "InfoColor")
		bindColor(bind(extras:AddToggle({ Name = "Tracer", Default = true, Color = "#ffffff", Flag = "Esp.Tracer" }), "Tracer"), "TracerColor")
		bind(extras:AddToggle({ Name = "Team check", Flag = "Esp.TeamCheck" }), "TeamCheck")
		do
			local function teamNames()
				local names, seen = {}, {}
				local function add(name)
					name = tostring(name)
					if not seen[name] then seen[name] = true; names[#names + 1] = name end
				end
				for _, team in ipairs(game:GetService("Teams"):GetTeams()) do add(team.Name) end
				for _, player in ipairs(Players:GetPlayers()) do
					local ch = player.Character
					add(player.Team and player.Team.Name or (ch and ch:GetAttribute("Team")) or "Neutral")
				end
				for _, name in ipairs(Cfg.TargetTeams) do add(name) end
				table.sort(names)
				return names
			end
			local picker = bind(extras:AddDropdown({Name = "Selected teams (multiple)", Flag = "Esp.TargetTeams",
				Multi = true, Options = teamNames(), Default = {}}), "TargetTeams", table.clone)
			extras:AddButton({Name = "Refresh team list", Callback = function()
				local selected = table.clone(Cfg.TargetTeams)
				picker:SetOptions(teamNames()); picker:Set(selected, true)
			end})
			extras:AddLabel({Name = "Empty list = all teams."})
			extras:AddLabel({Name = "Team check still applies."})
		end
		bind(extras:AddSlider({ Name = "Fill opacity", Default = 55, Min = 0, Max = 100, Suffix = "%", Flag = "Esp.FillOpacity" }), "FillTransparency", function(v)
			return 1 - v / 100
		end)
		extras:AddButton({
			Name = "Reset ESP",
			Callback = function()
				for _, it in ipairs(list) do
					it:Set(it.default)
					if it.defcol then
						it:SetColor(it.defcol)
					end
				end
			end,
		})

		local panel = Box(Root, 570, 0, 150, 190, { C.Black, C.Line }, nil, G.w)
		panel.Visible = false
		Grad(Fill(panel, 1, 1, 148, 2, C.White), C.Dark, C.Accent, 0)
		Txt(panel, 11, 19, "ESP Preview", C.Text)
		Box(panel, 9, 27, 133, 155, { C.Black, C.Line }, C.B05)
		local area = New("Frame", {
			BackgroundColor3 = C.B05,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(11, 29),
			Size = UDim2.fromOffset(129, 151),
			ClipsDescendants = true,
		}, panel)
		local vp = New("ViewportFrame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Ambient = RGB(190, 190, 200),
			LightColor = RGB(255, 255, 255),
			LightDirection = Vector3.new(0.3, -0.5, 1),
		}, area)
		local cam = New("Camera", { FieldOfView = 70 }, vp)
		vp.CurrentCamera = cam
		local world = New("WorldModel", {}, vp)
		local model
		local obj = Esp.Build(area)
		self.PreviewPanel = panel

		function Esp.Refresh()
			if not Cfg.Enabled then
				return Esp.Hide(obj)
			end
			Esp.Render(obj, {
				left = 36,
				top = 22,
				w = 56,
				h = 100,
				cx = 64,
				name = Anonymous and "Anonymous" or LocalPlayer.DisplayName,
				ratio = 0.8,
				hp = 80,
				dist = "9m",
				tool = "AK-47",
			})
		end

		local function BuildModel()
			if model then
				model:Destroy()
				model = nil
			end
			local clone
			local char = LocalPlayer.Character
			if char then
				pcall(function()
					local prev = char.Archivable
					char.Archivable = true
					clone = char:Clone()
					char.Archivable = prev
				end)
			end
			if not clone then
				pcall(function()
					local desc = Players:GetHumanoidDescriptionFromUserId(LocalPlayer.UserId)
					clone = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
				end)
			end
			if not clone then
				return
			end
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
					d:Destroy()
				end
			end
			local hum = clone:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			clone.Parent = world
			clone:PivotTo(CFrame.new(0, 0, 0))
			model = clone
			local root = clone:FindFirstChild("HumanoidRootPart")
			local y = (root and root.Position.Y or 0) - 0.4
			cam.CFrame = CFrame.lookAt(Vector3.new(0, y, -6.25), Vector3.new(0, y, 0))
		end

		if not Anonymous then
			task.spawn(BuildModel)
			table.insert(Conns, LocalPlayer.CharacterAdded:Connect(function()
				task.wait(1)
				BuildModel()
			end))
		end
		Esp.Refresh()
		return tab
	end

	local function FsReady()
		return writefile and readfile and isfile and listfiles and makefolder and isfolder and delfile
	end

	local ConfigDir = Folder .. "/configs"
	local AutoFile = Folder .. "/autoload.txt"

	local function EnsureDirs()
		if not isfolder(Folder) then
			makefolder(Folder)
		end
		if not isfolder(ConfigDir) then
			makefolder(ConfigDir)
		end
	end

	local function CleanName(s)
		return (tostring(s or ""):gsub("[^%w_%-]", ""))
	end

	local function ConfigPath(n)
		return ConfigDir .. "/" .. n .. ".json"
	end

	local function Capture()
		local data = {}
		for flag, it in pairs(Library.Items) do
			if it.t == "t" then
				data[flag] = { v = it.v, c = it.col and it.col:ToHex() or nil }
			elseif it.t == "k" then
				data[flag] = { v = it.v, m = it.mode }
			elseif it.t == "s" or it.t == "i" then
				data[flag] = { v = it.v }
			elseif it.t == "c" then
				data[flag] = { c = it.col:ToHex() }
			elseif it.t == "d" then
				data[flag] = { sel = it.multi and it:Get() or { it:Get() } }
			end
		end
		return data
	end

	local function Restore(data)
		for flag, e in pairs(data) do
			local it = Library.Items[flag]
			if it and type(e) == "table" then
				pcall(function()
					if it.t == "t" then
						if type(e.v) == "boolean" then
							it:Set(e.v)
						end
						if e.c and it.col then
							it:SetColor(e.c)
						end
					elseif it.t == "k" then
						if e.m == "Toggle" or e.m == "Hold" or e.m == "Always" then
							it.mode = e.m
						end
						if e.v ~= nil then
							it:Set(e.v)
						end
					elseif it.t == "s" or it.t == "i" then
						if e.v ~= nil then
							it:Set(e.v)
						end
					elseif it.t == "c" then
						it:SetColor(e.c)
					elseif it.t == "d" and type(e.sel) == "table" then
						it:Set(e.sel)
					end
				end)
			end
		end
	end

	local function ReadConfig(n)
		local path = ConfigPath(n)
		if not (FsReady() and isfile(path)) then
			return nil
		end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(readfile(path))
		end)
		return ok and type(data) == "table" and data or nil
	end

	function Window:LoadAutoload()
		if not FsReady() then
			return
		end
		pcall(function()
			if isfile(AutoFile) then
				local data = ReadConfig(CleanName(readfile(AutoFile)))
				if data then
					Restore(data)
				end
			end
		end)
	end

	function Window:AddConfigManager(page)
		local tab = page:AddTab("Configs")
		local left = tab:AddSection("Configs", "Left")
		local right = tab:AddSection("Manage", "Right")
		local nameBox = left:AddTextbox({ Name = "Config name", Placeholder = "enter name", Skip = true })
		local listBox = left:AddDropdown({ Name = "Config list", Options = { "None" }, Default = "None", Skip = true })

		local function Selected()
			local n = listBox:Get()
			return n ~= "None" and n or nil
		end

		local function RefreshList(pick)
			local names = {}
			if FsReady() then
				pcall(function()
					EnsureDirs()
					for _, path in ipairs(listfiles(ConfigDir)) do
						local n = path:match("([^/\\]+)%.json$")
						if n then
							names[#names + 1] = n
						end
					end
				end)
			end
			table.sort(names)
			if #names == 0 then
				names[1] = "None"
			end
			listBox:SetOptions(names, pick)
		end

		left:AddButton({ Name = "Refresh list", Callback = function()
			RefreshList(Selected())
		end })
		right:AddButton({ Name = "Save config", Callback = function()
			if not FsReady() then
				return
			end
			local n = CleanName(nameBox.v)
			if n == "" then
				n = Selected() or ""
			end
			if n == "" then
				return
			end
			local ok = pcall(function()
				EnsureDirs()
				writefile(ConfigPath(n), HttpService:JSONEncode(Capture()))
			end)
			if ok then
				nameBox:Set("", true)
				RefreshList(n)
			end
		end })
		right:AddButton({ Name = "Load config", Callback = function()
			local n = Selected()
			local data = n and ReadConfig(n)
			if data then
				Restore(data)
			end
		end })
		right:AddButton({ Name = "Delete config", Callback = function()
			local n = Selected()
			if not n or not FsReady() then
				return
			end
			pcall(function()
				if isfile(ConfigPath(n)) then
					delfile(ConfigPath(n))
				end
				if isfile(AutoFile) and readfile(AutoFile) == n then
					delfile(AutoFile)
				end
			end)
			RefreshList()
		end })
		right:AddButton({ Name = "Set as autoload", Callback = function()
			local n = Selected()
			if n and FsReady() then
				pcall(function()
					EnsureDirs()
					writefile(AutoFile, n)
				end)
			end
		end })
		right:AddButton({ Name = "Unload menu", Callback = function()
			Library:Unload()
		end })
		RefreshList()
		return tab
	end

	function Window:Unload()
		Library:Unload()
	end

	Queue()
	return Window
end

function Library:Unload()
	for _, c in ipairs(self.Conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	if self.Esp then
		pcall(self.Esp.Unload)
	end
	if self.Gui then
		self.Gui:Destroy()
	end
	Env.TiffanyInfectiousSmileMenu = nil
end

local function nearColor(a, b)
	if typeof(a) ~= "Color3" or typeof(b) ~= "Color3" then
		return false
	end
	return math.abs(a.R - b.R) < 0.004 and math.abs(a.G - b.G) < 0.004 and math.abs(a.B - b.B) < 0.004
end

function Library:Recolor(accent, accent2, dark)
	local old1, old2, old3 = C.Accent, C.Accent2, C.Dark
	local new1 = typeof(accent) == "Color3" and accent or old1
	local new2 = typeof(accent2) == "Color3" and accent2 or new1:Lerp(RGB(255, 255, 255), 0.35)
	local new3 = typeof(dark) == "Color3" and dark or new1:Lerp(RGB(0, 0, 0), 0.65)
	C.Accent, C.Accent2, C.Dark = new1, new2, new3
	G.v[1], G.v[2] = new1, new3
	local function mapColor(c)
		if typeof(c) ~= "Color3" then
			return nil
		end
		if nearColor(c, old1) then
			return new1
		end
		if nearColor(c, old2) then
			return new2
		end
		if nearColor(c, old3) then
			return new3
		end
		return nil
	end
	local function remapSeq(seq)
		if typeof(seq) ~= "ColorSequence" then
			return nil
		end
		local changed = false
		local kps = {}
		for i, kp in ipairs(seq.Keypoints) do
			local c = mapColor(kp.Value)
			if c then
				changed = true
			end
			kps[i] = ColorSequenceKeypoint.new(kp.Time, c or kp.Value)
		end
		if changed then
			return ColorSequence.new(kps)
		end
		return nil
	end
	local gui = self.Gui
	if not gui then
		return
	end
	for _, d in ipairs(gui:GetDescendants()) do
		pcall(function()
			if d:IsA("GuiObject") then
				local bg = mapColor(d.BackgroundColor3)
				if bg then
					d.BackgroundColor3 = bg
				end
				local bc = mapColor(d.BorderColor3)
				if bc then
					d.BorderColor3 = bc
				end
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					local tc = mapColor(d.TextColor3)
					if tc then
						d.TextColor3 = tc
					end
				end
				if d:IsA("ImageLabel") or d:IsA("ImageButton") then
					local ic = mapColor(d.ImageColor3)
					if ic then
						d.ImageColor3 = ic
					end
				end
				if d:IsA("ScrollingFrame") then
					local sc = mapColor(d.ScrollBarImageColor3)
					if sc then
						d.ScrollBarImageColor3 = sc
					end
				end
			elseif d:IsA("UIStroke") then
				local sc = mapColor(d.Color)
				if sc then
					d.Color = sc
				end
			elseif d:IsA("UIGradient") then
				local ns = remapSeq(d.Color)
				if ns then
					d.Color = ns
				end
			elseif d:IsA("TextHighlight") then
				local hc = mapColor(d.BackgroundColor)
				if hc then
					d.BackgroundColor = hc
				end
			end
		end)
	end
end

Env.TiffanyInfectiousSmileMenu = Library

return Library
end)()

local App = {
    alive = true, connections = {}, patches = Core.newPatches(), errors = {},
    status = {}, controls = {}, marks = {}, players = {}, jobs = {},
    focused = true, busy = false, returnPoint = nil, character = nil,
    coins = {}, keys = {}, vendors = {}, infectors = {}, killbricks = {}, orange = {},
    effects = {}, atmospheres = {}, worldMarks = {}, indexed = 0,
}
local Settings = {
    speedOn = false, speed = 24, jumpOn = false, jump = 65,
    fly = false, flySpeed = 55, noclip = false, infiniteJump = false,
    autoJump = false, antiSit = false, antiStun = false, autoRotate = false,
    noCooldown = false, reachOn = false, reach = 8, autoEquip = false,
    autoAttack = false, attackRange = 10, attackInterval = .2,
    infectAura = false, infectRange = 10, infectInterval = .2, instantInfect = false,
    grabReach = false, grabSize = 9,
    avoidInfectors = false, avoidKillbricks = false, avoidOrange = false,
    autoCoins = false, autoKeys = false, pickupRange = 40,
    autoPickupTeleport = false, pickupInterval = .35, autoWeapon = false,
    keepBackpack = false, fullbright = false, noFog = false, noEffects = false,
    fovOn = false, fov = 85, zoomOn = false, zoom = 100,
    esp = false, boxes = true, names = true, health = true, distance = true,
    skeleton = false, tracers = false, chams = true, enemyOnly = false,
    espRange = 1500, worldEsp = false,
    aim = false, aimRadius = 140, aimSmooth = 12, aimDistance = 250,
    aimVisible = true, aimPart = "Head", aimCircle = false,
    crosshair = false, spectate = false, follow = false, followDistance = 5,
    watermark = true,
    humanColor = Color3.fromRGB(90, 195, 255),
    infectedColor = Color3.fromRGB(255, 110, 125),
}

local Window
local bindName = "TiffanyInfectiousSmile_" .. tostring(LP.UserId)
local rootGui
local watermarkGui
local function connect(signal, fn)
    local connection = signal:Connect(fn)
    table.insert(App.connections, connection)
    return connection
end
local function notice(text)
    print("[InfectiousSmile] " .. tostring(text))
    if Window and App.alive then Window:Notify({Title = "Infectious Smile", Text = tostring(text), Duration = 5}) end
end
local function fault(name, err)
    local text = tostring(err)
    local last = App.errors[name]
    if not last or last.text ~= text or os.clock() - last.time > 15 then
        App.errors[name] = {text = text, time = os.clock()}
        warn("[InfectiousSmile/" .. name .. "] " .. text)
    end
end
local function safe(name, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then fault(name, result) end
    return ok, result
end
local function trackStatus(name, value) App.status[name] = tostring(value) end
local function patch(owner, object, property, value)
    return App.patches:set(owner, object, property, value)
end
local function release(owner) App.patches:release(owner) end
local function path(root, names) return Core.path(root, names) end
local function validPart(part)
    if not part or not part:IsA("BasePart") or not part:IsDescendantOf(Workspace) then return false end
    local p = part.Position
    return Core.finite(p.X) and Core.finite(p.Y) and Core.finite(p.Z)
        and math.abs(p.X) < 1e7 and math.abs(p.Y) < 1e7 and math.abs(p.Z) < 1e7
end
local function characterOf(player)
    local char = player.Character
    if not char or not char.Parent then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not hum or not Core.finite(hum.Health) or hum.Health <= 0 or not validPart(root) then return nil end
    return char, hum, root
end
local function role(player)
    local char = player.Character
    if char and char:FindFirstChild("Infected") then return "Infected" end
    -- Do not guess the live team names from old scripts (which disagree).
    -- Structural presence of Infected is the available source-backed discriminator.
    if char and char:FindFirstChildOfClass("Humanoid") then return "Human" end
    return "Unknown"
end
local function enemy(player)
    return player ~= LP and Core.isEnemy(role(LP), role(player), LP.Team ~= nil and LP.Team == player.Team)
end
local function canAct()
    return App.alive and App.focused and UIS:GetFocusedTextBox() == nil
        and not (Window and Window.Root.Visible) and not App.busy
end
local function selectedPlayer()
    local id = App.selectedId
    if not id then return nil end
    for _, p in ipairs(Players:GetPlayers()) do if p.UserId == id and p ~= LP then return p end end
    return nil
end
local function selectedCharacter()
    local player = selectedPlayer()
    if player then return characterOf(player) end
    return nil
end
local function equipped()
    local char = LP.Character
    return char and char:FindFirstChildOfClass("Tool")
end
local function tools()
    local result = {}
    for _, container in ipairs({LP.Character or false, LP:FindFirstChildOfClass("Backpack") or false}) do
        if container then
            for _, object in ipairs(container:GetChildren()) do
                if object:IsA("Tool") then table.insert(result, object) end
            end
        end
    end
    return result
end
local function firstPart(object)
    if object:IsA("BasePart") then return object end
    return object:FindFirstChild("HitBox") or object:FindFirstChildWhichIsA("BasePart", true)
end

local function removeIndexed(object)
    App.coins[object], App.keys[object], App.vendors[object] = nil, nil, nil
    App.infectors[object], App.killbricks[object], App.orange[object] = nil, nil, nil
    App.effects[object], App.atmospheres[object] = nil, nil
    local mark = App.worldMarks[object]
    if mark then mark:Destroy(); App.worldMarks[object] = nil end
end
local function classify(object)
    if object:IsA("PostEffect") and object:IsDescendantOf(Lighting) then App.effects[object] = true end
    if object:IsA("Atmosphere") and object:IsDescendantOf(Lighting) then App.atmospheres[object] = true end
    local map = path(Workspace, GameProfile.map)
    local particles = path(Workspace, GameProfile.particles)
    local inMap = map and object:IsDescendantOf(map)
    if object:IsA("ClickDetector") and inMap then
        local parent = object.Parent
        if parent and parent.Name:match("Collection$") and not parent:FindFirstAncestor("Locker") then
            App.vendors[object] = true
        end
    elseif object:IsA("BasePart") then
        if inMap then
            if object.Name == GameProfile.coinName and object:FindFirstChildWhichIsA("TouchTransmitter") then App.coins[object] = true end
            if object.Name:find("Kill", 1, true) and object:FindFirstChildWhichIsA("TouchTransmitter") then App.killbricks[object] = true end
            if object.BrickColor.Name == "Neon orange" then App.orange[object] = true end
            local ancestor = object.Parent
            for _ = 1, 10 do
                if not ancestor or ancestor == map then break end
                if ancestor.Name:find("Infector", 1, true) then App.infectors[object] = true; break end
                ancestor = ancestor.Parent
            end
        end
        if particles and object:IsDescendantOf(particles) and object.Name:find(GameProfile.keyFragment, 1, true) then
            App.keys[object] = true
        end
    elseif object:IsA("TouchTransmitter") and object.Parent and object.Parent:IsA("BasePart") then
        classify(object.Parent)
    end
end

local function rescan()
    for _, set in ipairs({App.coins, App.keys, App.vendors, App.infectors, App.killbricks, App.orange, App.effects, App.atmospheres}) do table.clear(set) end
    App.indexed = 0
    for _, parent in ipairs({path(Workspace, GameProfile.map) or false, path(Workspace, GameProfile.particles) or false, Lighting}) do
        if parent then
            for _, object in ipairs(parent:GetDescendants()) do
                App.indexed += 1
                if App.indexed > 100000 then error("Index limit: map exceeds 100000 instances") end
                classify(object)
            end
        end
    end
    trackStatus("Index", App.indexed .. " instances scanned")
end

local function destroyFlight()
    local flight = App.flight
    if not flight then return end
    App.flight = nil
    for _, item in ipairs(flight.nodes) do item:Destroy() end
    if validPart(flight.root) then
        flight.root.AssemblyLinearVelocity = Vector3.zero
        flight.root.AssemblyAngularVelocity = Vector3.zero
    end
    release("fly")
end
local function updateFlight()
    local char, hum, root = characterOf(LP)
    if App.flight and (not Settings.fly or not root or App.flight.root ~= root) then destroyFlight() end
    if not Settings.fly or not root then return end
    if not App.flight then
        local attachment = Instance.new("Attachment")
        attachment.Name = "TiffanyFlight"
        attachment.Parent = root
        local velocity = Instance.new("LinearVelocity")
        local orientation = Instance.new("AlignOrientation")
        App.flight = {root = root, nodes = {velocity, orientation, attachment}, velocity = velocity, orientation = orientation}
        velocity.Attachment0 = attachment
        velocity.RelativeTo = Enum.ActuatorRelativeTo.World
        velocity.MaxForce = 1e8
        velocity.VectorVelocity = Vector3.zero
        velocity.Parent = root
        orientation.Attachment0 = attachment
        orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
        orientation.MaxTorque = 1e8
        orientation.Responsiveness = 25
        orientation.Parent = root
    end
    local flight, camera = App.flight, Workspace.CurrentCamera
    patch("fly", hum, "AutoRotate", false)
    local movement = Vector3.zero
    if canAct() and camera then
        local function down(key) return UIS:IsKeyDown(key) and 1 or 0 end
        movement = camera.CFrame.LookVector * (down(Enum.KeyCode.W) - down(Enum.KeyCode.S))
            + camera.CFrame.RightVector * (down(Enum.KeyCode.D) - down(Enum.KeyCode.A))
            + Vector3.yAxis * (down(Enum.KeyCode.E) + down(Enum.KeyCode.Space) - down(Enum.KeyCode.Q) - down(Enum.KeyCode.LeftControl))
    end
    if movement.Magnitude > 1 then movement = movement.Unit end
    flight.velocity.VectorVelocity = movement * Settings.flySpeed
    if camera then flight.orientation.CFrame = camera.CFrame.Rotation end
end

local function reconcile()
    local char, hum = characterOf(LP)
    if App.character ~= char then
        destroyFlight()
        for _, owner in ipairs({"speed", "jump", "noclip", "stun", "sit", "rotate", "cooldown", "reach", "infectCooldown", "grab"}) do release(owner) end
        App.character = char
    end
    if hum then
        if Settings.speedOn then patch("speed", hum, "WalkSpeed", Settings.speed) end
        if Settings.jumpOn then
            if hum.UseJumpPower then patch("jump", hum, "JumpPower", Settings.jump)
            else patch("jump", hum, "JumpHeight", Settings.jump * Settings.jump / (2 * math.max(1, Workspace.Gravity))) end
        end
        if Settings.antiSit then patch("sit", hum, "Sit", false) end
        if Settings.autoRotate and not Settings.fly then patch("rotate", hum, "AutoRotate", true) end
        if Settings.antiStun then
            for _, names in ipairs({GameProfile.downed, GameProfile.ragdoll}) do
                local value = path(char, names)
                if value and value:IsA("BoolValue") then patch("stun", value, "Value", false) end
            end
            patch("stun", hum, "PlatformStand", false)
        end
        if Settings.noclip then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then patch("noclip", part, "CanCollide", false) end
            end
        end
        if Settings.instantInfect then
            local value = path(char, GameProfile.infectCooldown)
            if value and (value:IsA("NumberValue") or value:IsA("IntValue")) then
                patch("infectCooldown", value, "Value", 0); trackStatus("Infect cooldown", "field found; client patch")
            else trackStatus("Infect cooldown", "unavailable: Infected.Infect.Cooldown") end
        end
        if Settings.grabReach then
            local box = path(char, GameProfile.grabHitbox)
            if validPart(box) then
                patch("grab", box, "Size", Vector3.new(7, 2, Settings.grabSize))
                patch("grab", box, "Massless", true)
                trackStatus("Grab reach", "R6 Torso.Part found; client patch")
            else trackStatus("Grab reach", "unavailable: Torso.Part (no guessed R15 fallback)") end
        end
        if Settings.autoEquip and not equipped() and canAct() then
            local tool = tools()[1]
            if tool then hum:EquipTool(tool) end
        end
    end
    local count = 0
    if Settings.noCooldown or Settings.reachOn then
        for _, tool in ipairs(tools()) do
            if Settings.noCooldown then
                local value = tool:FindFirstChild(GameProfile.cooldownName)
                if value and (value:IsA("NumberValue") or value:IsA("IntValue")) then
                    patch("cooldown", value, "Value", 0); count += 1
                end
            end
            if Settings.reachOn then
                for _, part in ipairs(tool:GetDescendants()) do
                    if part:IsA("BasePart") and part:FindFirstChildWhichIsA("TouchTransmitter") then
                        patch("reach", part, "Size", Vector3.new(Settings.reach, Settings.reach, Settings.reach))
                        patch("reach", part, "Massless", true)
                        patch("reach", part, "CanCollide", false)
                        patch("reach", part, "Transparency", .7)
                    end
                end
            end
        end
        trackStatus("Weapon cooldown", count .. " numeric Cooldown fields; client only")
    end
    for _, pair in ipairs({{"avoidInfectors", App.infectors}, {"avoidKillbricks", App.killbricks}, {"avoidOrange", App.orange}}) do
        if Settings[pair[1]] then
            for part in pairs(pair[2]) do
                if validPart(part) then patch(pair[1], part, "CanTouch", false) end
            end
        end
    end
    if Settings.fullbright then
        patch("bright", Lighting, "Brightness", 2)
        patch("bright", Lighting, "ClockTime", 14)
        patch("bright", Lighting, "Ambient", Color3.new(1, 1, 1))
        patch("bright", Lighting, "OutdoorAmbient", Color3.new(1, 1, 1))
        patch("bright", Lighting, "GlobalShadows", false)
    end
    if Settings.noFog then
        patch("fog", Lighting, "FogStart", 1e5)
        patch("fog", Lighting, "FogEnd", 1e6)
        for atmosphere in pairs(App.atmospheres) do
            patch("fog", atmosphere, "Density", 0)
            patch("fog", atmosphere, "Haze", 0)
        end
    end
    if Settings.noEffects then
        for effect in pairs(App.effects) do patch("effects", effect, "Enabled", false) end
    end
    local camera = Workspace.CurrentCamera
    if App.camera ~= camera then
        release("fov"); release("spectate"); App.camera = camera
    end
    if Settings.fovOn and camera then patch("fov", camera, "FieldOfView", Settings.fov) end
    if Settings.zoomOn then patch("zoom", LP, "CameraMaxZoomDistance", math.max(Settings.zoom, LP.CameraMinZoomDistance)) end
    if Settings.spectate and camera then
        local _, targetHum = selectedCharacter()
        if targetHum then patch("spectate", camera, "CameraSubject", targetHum) else release("spectate") end
    end
    if Settings.keepBackpack then
        local starterGui = game:GetService("StarterGui")
        if App.backpackOriginal == nil then App.backpackOriginal = starterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) end
        starterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
    end
end

local function touch(root, part)
    local fn = api("firetouchinterest")
    if not fn then trackStatus("Touch API", "missing firetouchinterest"); return false end
    if not validPart(root) or not validPart(part) or part == root then return false end
    fn(root, part, 0)
    -- End the same contact even if the feature is disabled between calls.
    fn(root, part, 1)
    return true
end
local function closestEnemy(maxDistance, requireHuman)
    local _, _, root = characterOf(LP)
    if not root then return nil end
    return Core.nearest(Players:GetPlayers(), root.Position, maxDistance,
        function(p)
            return enemy(p) and (not requireHuman or role(p) == "Human") and characterOf(p) ~= nil
        end,
        function(p) local _, _, targetRoot = characterOf(p); return targetRoot and targetRoot.Position end)
end
local function attack()
    if not Settings.autoAttack or not canAct() then return end
    local target = closestEnemy(Settings.attackRange)
    local tool = equipped()
    if not target or not tool or not tool.Enabled then return end
    local _, _, targetRoot = characterOf(target)
    local _, _, root = characterOf(LP)
    if not targetRoot or not root or (targetRoot.Position - root.Position).Magnitude > Settings.attackRange or not canAct() then return end
    tool:Activate()
    if api("firetouchinterest") then
        local count = 0
        for _, part in ipairs(tool:GetDescendants()) do
            if part:IsA("BasePart") and part:FindFirstChildWhichIsA("TouchTransmitter") then
                touch(part, targetRoot); count += 1
                if count >= 4 then break end
            end
        end
    end
    trackStatus("Attack", "Tool.Activate sent; server damage unverified")
end
local function infect()
    if not Settings.infectAura or not canAct() or role(LP) ~= "Infected" then return end
    if not closestEnemy(Settings.infectRange, true) then return end
    local char = characterOf(LP)
    local remote = char and path(char, GameProfile.infectRemote)
    if remote and remote:IsA("RemoteEvent") and canAct() and LP.Character == char
        and closestEnemy(Settings.infectRange, true) then
        remote:FireServer()
        trackStatus("Infect aura", "Infected.InfectEvent found; call sent; server result unverified")
    else trackStatus("Infect aura", "unavailable: Infected.InfectEvent RemoteEvent") end
end

local function teleportTo(cf)
    local _, _, root = characterOf(LP)
    if not root or typeof(cf) ~= "CFrame" then return false end
    local point = cf.Position
    if not Core.finite(point.X) or not Core.finite(point.Y) or not Core.finite(point.Z)
        or math.abs(point.X) >= 1e7 or math.abs(point.Y) >= 1e7 or math.abs(point.Z) >= 1e7 then return false end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = cf
    return true
end

local function collect()
    if not canAct() or (not Settings.autoCoins and not Settings.autoKeys) then return end
    local _, _, root = characterOf(LP)
    if not root then return end
    if not api("firetouchinterest") then trackStatus("Collect", "missing firetouchinterest"); return end
    local candidates = {}
    for _, pair in ipairs({{Settings.autoCoins, App.coins}, {Settings.autoKeys, App.keys}}) do
        if pair[1] then
            for part in pairs(pair[2]) do
                if validPart(part) then table.insert(candidates, part) end
            end
        end
    end
    local maxDistance = Settings.autoPickupTeleport and 1e6 or Settings.pickupRange
    local target = Core.nearest(candidates, root.Position, maxDistance,
        function(part) return not App.lastPickup or App.lastPickup.part ~= part or os.clock() - App.lastPickup.time > 3 end,
        function(part) return part.Position end)
    if not target then trackStatus("Collect", #candidates .. " streamed pickups; none in range"); return end
    local teleported, original, char = Settings.autoPickupTeleport, root.CFrame, LP.Character
    if teleported then
        App.busy = true
        App.transaction = {root = root, char = char, original = original}
    end
    local ok, err = pcall(function()
        if teleported then
            teleportTo(target.CFrame + Vector3.new(0, 2, 0))
            task.wait(.1)
        end
        local stillSelected = (Settings.autoCoins and App.coins[target]) or (Settings.autoKeys and App.keys[target])
        if App.alive and App.focused and UIS:GetFocusedTextBox() == nil and not Window.Root.Visible
            and LP.Character == char and validPart(root) and validPart(target) and stillSelected then touch(root, target) end
        if teleported and App.alive then task.wait(.05) end
    end)
    if teleported then
        if App.alive and LP.Character == char then teleportTo(original) end
        App.transaction = nil
        App.busy = false
    end
    if not ok then error(err) end
    App.lastPickup = {part = target, time = os.clock()}
    trackStatus("Collect", "touch sent: " .. target.Name .. "; server award unverified")
end

local function acquire(detector)
    local fn = api("fireclickdetector")
    if not fn then notice("Missing executor API: fireclickdetector"); return end
    local _, _, root = characterOf(LP)
    if not root or not detector or not detector.Parent or not detector:IsA("ClickDetector") then return end
    if detector:FindFirstAncestor("Locker") then return end
    local part = firstPart(detector.Parent)
    if not validPart(part) then return end
    local char, original = LP.Character, root.CFrame
    local before = {}
    for _, tool in ipairs(tools()) do before[tool] = true end
    App.busy = true
    App.transaction = {root = root, char = char, original = original}
    local ok, err = pcall(function()
        patch("pickup", detector, "MaxActivationDistance", 32)
        teleportTo(part.CFrame + Vector3.new(0, 2, 0))
        task.wait(.12)
        if App.alive and App.focused and UIS:GetFocusedTextBox() == nil and LP.Character == char
            and detector.Parent and validPart(part)
            and validPart(root) and (root.Position - part.Position).Magnitude <= 32 then fn(detector) end
        task.wait(.12)
    end)
    if App.alive and LP.Character == char then teleportTo(original) end
    App.transaction = nil
    release("pickup")
    App.busy = false
    if not ok then error(err) end
    local received = {}
    for _, tool in ipairs(tools()) do if not before[tool] then table.insert(received, tool.Name) end end
    trackStatus("Weapon pickup", #received > 0 and ("client inventory gained: " .. table.concat(received, ", "))
        or "no new client tool observed within 0.12 s after click; server acceptance unknown")
end
local function mainDetector()
    local collection = path(Workspace, GameProfile.mainWeapon)
    return collection and collection:FindFirstChildWhichIsA("ClickDetector", true)
end
local function runAction(name, fn)
    if App.busy or not App.alive then return end
    task.spawn(function()
        if App.busy or not App.alive then return end
        safe(name, fn)
    end)
end

local function new(class, props, parent)
    local object = Instance.new(class)
    for name, value in pairs(props or {}) do object[name] = value end
    object.Parent = parent
    return object
end
local function frame(parent, color)
    return new("Frame", {BackgroundColor3 = color or Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false}, parent)
end
local function createWatermark()
    watermarkGui = new("ScreenGui", {Name = "BysterHubWatermark", IgnoreGuiInset = false,
        ResetOnSpawn = false, DisplayOrder = 110, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, Library.Gui.Parent)
    local holder = new("Frame", {Name = "TopCenter", BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 12),
        Size = UDim2.fromOffset(344, 58)}, watermarkGui)
    local scale = new("UIScale", {Scale = 1}, holder)
    local shadow = new("Frame", {BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = .6,
        BorderSizePixel = 0, Position = UDim2.fromOffset(-3, 4), Size = UDim2.new(1, 6, 1, 4)}, holder)
    new("UICorner", {CornerRadius = UDim.new(0, 14)}, shadow)
    local card = new("Frame", {Name = "Card", BackgroundColor3 = Color3.fromRGB(15, 17, 27),
        BackgroundTransparency = .08, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1)}, holder)
    new("UICorner", {CornerRadius = UDim.new(0, 12)}, card)
    new("UIStroke", {Color = Color3.fromRGB(99, 112, 174), Thickness = 1, Transparency = .45}, card)
    new("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(25, 30, 48), Color3.fromRGB(12, 14, 23)), Rotation = 20}, card)
    local accent = new("Frame", {BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1),
        AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 0), Size = UDim2.new(1, -34, 0, 2)}, card)
    new("UICorner", {CornerRadius = UDim.new(0, 1)}, accent)
    new("UIGradient", {Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(87, 174, 255)),
        ColorSequenceKeypoint.new(.5, Color3.fromRGB(154, 141, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(225, 126, 232)),
    })}, accent)
    local badge = new("Frame", {BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(40, 46, 74),
        Position = UDim2.fromOffset(13, 13), Size = UDim2.fromOffset(32, 32)}, card)
    new("UICorner", {CornerRadius = UDim.new(0, 9)}, badge)
    new("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "B",
        Font = Enum.Font.GothamBold, TextSize = 19, TextColor3 = Color3.fromRGB(168, 183, 255)}, badge)
    new("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 9), Size = UDim2.fromOffset(200, 24),
        RichText = true, Text = 'Byster<font color="#A99CFF">Hub</font>', Font = Enum.Font.GothamBold,
        TextSize = 19, TextColor3 = Color3.fromRGB(241, 243, 255), TextXAlignment = Enum.TextXAlignment.Left}, card)
    new("TextLabel", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 13),
        Size = UDim2.fromOffset(80, 16), Text = "K / RSHIFT", Font = Enum.Font.GothamMedium, TextSize = 10,
        TextColor3 = Color3.fromRGB(163, 168, 194), TextXAlignment = Enum.TextXAlignment.Right}, card)
    local metrics = new("TextLabel", {Name = "Metrics", BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 35),
        Size = UDim2.fromOffset(276, 14), Text = "INFECTIOUS SMILE  /  -- FPS  /  -- MS", Font = Enum.Font.GothamMedium,
        TextSize = 10, TextColor3 = Color3.fromRGB(139, 149, 180), TextXAlignment = Enum.TextXAlignment.Left}, card)
    local elapsed, frames = 0, 0
    return function(camera, dt)
        holder.Visible = Settings.watermark
        scale.Scale = math.clamp((camera.ViewportSize.X - 24) / 344, .4, 1)
        elapsed += dt; frames += 1
        if elapsed < .5 then return end
        local fps = math.floor(frames / math.max(elapsed, .001) + .5)
        local ping = "--"
        local ok, result = pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if ok and Core.finite(result) and result >= 0 then ping = tostring(math.floor(result + .5)) end
        metrics.Text = string.format("INFECTIOUS SMILE  /  %d FPS  /  %s MS", fps, ping)
        elapsed, frames = 0, 0
    end
end
local function line(object, a, b, color, thickness)
    local delta = b - a
    if not Core.finite(delta.Magnitude) then object.Visible = false; return end
    object.AnchorPoint = Vector2.new(.5, .5)
    object.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
    object.Size = UDim2.fromOffset(delta.Magnitude, thickness or 1)
    object.Rotation = math.deg(math.atan2(delta.Y, delta.X))
    object.BackgroundColor3 = color
    object.Visible = true
end
local function createPlayerMark(player)
    if App.marks[player] then return App.marks[player] end
    local container = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false}, rootGui)
    local box = new("Frame", {BackgroundTransparency = 1, Visible = false}, container)
    local stroke = new("UIStroke", {Thickness = 1.3}, box)
    local label = new("TextLabel", {
        BackgroundTransparency = 1, TextSize = 13, Font = Enum.Font.Code,
        TextStrokeTransparency = .25, TextColor3 = Color3.new(1, 1, 1),
        AnchorPoint = Vector2.new(.5, 1), Size = UDim2.fromOffset(240, 34), Text = "",
    }, container)
    local healthBack = frame(container, Color3.new(0, 0, 0))
    local healthBar = frame(container, Color3.fromRGB(80, 230, 120))
    local tracer = frame(container)
    local highlight = new("Highlight", {Enabled = false, FillTransparency = .75, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop}, rootGui)
    local mark = {container = container, box = box, stroke = stroke, label = label,
        healthBack = healthBack, healthBar = healthBar, tracer = tracer, highlight = highlight, bones = {}}
    App.marks[player] = mark
    return mark
end
local function removePlayerMark(player)
    local mark = App.marks[player]
    if mark then mark.container:Destroy(); mark.highlight:Destroy(); App.marks[player] = nil end
end
local r15Bones = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}
local r6Bones = {{"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"}, {"Torso", "Left Leg"}, {"Torso", "Right Leg"}}
local function renderPlayer(player, camera, origin)
    local mark = createPlayerMark(player)
    mark.container.Visible = false
    mark.highlight.Enabled = false
    for _, bone in ipairs(mark.bones) do bone.Visible = false end
    if not Settings.esp or (Settings.enemyOnly and not enemy(player)) then return end
    local char, hum, root = characterOf(player)
    if not root then return end
    local distance = (root.Position - origin).Magnitude
    if distance > Settings.espRange then return end
    local color = role(player) == "Infected" and Settings.infectedColor or Settings.humanColor
    mark.highlight.Adornee = char
    mark.highlight.FillColor = color
    mark.highlight.OutlineColor = color
    mark.highlight.Enabled = Settings.chams
    local head = char:FindFirstChild("Head")
    local top = validPart(head) and head.Position + Vector3.new(0, head.Size.Y / 2 + .25, 0) or root.Position + Vector3.new(0, 3, 0)
    local bottom = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2 + (hum.RigType == Enum.HumanoidRigType.R6 and 2 or 0), 0)
    local x, y, w, h = Core.bounds(camera, top, bottom, .55, 6, 8)
    if not x then return end
    mark.container.Visible = true
    mark.box.Visible = Settings.boxes
    mark.box.Position = UDim2.fromOffset(x, y)
    mark.box.Size = UDim2.fromOffset(w, h)
    mark.stroke.Color = color
    local text = {}
    if Settings.names then table.insert(text, player.DisplayName .. " (@" .. player.Name .. ") [" .. role(player) .. "]") end
    if Settings.health then table.insert(text, tostring(math.ceil(hum.Health)) .. " HP") end
    if Settings.distance then table.insert(text, tostring(math.floor(distance)) .. " st") end
    mark.label.Text = table.concat(text, " ")
    mark.label.TextColor3 = color
    mark.label.Position = UDim2.fromOffset(x + w / 2, y - 3)
    mark.label.Visible = #text > 0
    mark.healthBack.Visible, mark.healthBar.Visible = Settings.health, Settings.health
    local health = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
    mark.healthBack.Position = UDim2.fromOffset(x - 6, y - 1)
    mark.healthBack.Size = UDim2.fromOffset(4, h + 2)
    mark.healthBar.Position = UDim2.fromOffset(x - 5, y + h * (1 - health))
    mark.healthBar.Size = UDim2.fromOffset(2, h * health)
    mark.tracer.Visible = Settings.tracers
    if Settings.tracers then line(mark.tracer, Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y), Vector2.new(x + w / 2, y + h), color) end
    if Settings.skeleton then
        for i, pair in ipairs(hum.RigType == Enum.HumanoidRigType.R6 and r6Bones or r15Bones) do
            if not mark.bones[i] then mark.bones[i] = frame(mark.container) end
            local a, b = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
            if validPart(a) and validPart(b) then
                local pa = camera:WorldToViewportPoint(a.Position)
                local pb = camera:WorldToViewportPoint(b.Position)
                if pa.Z > .01 and pb.Z > .01 then line(mark.bones[i], Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y), color) end
            end
        end
    end
end

local function updateWorldEsp()
    local wanted, count = {}, 0
    if Settings.worldEsp then
        for _, group in ipairs({{App.coins, "Coin"}, {App.keys, "Key"}, {App.vendors, "Weapon"}}) do
            for object in pairs(group[1]) do
                local part = object:IsA("BasePart") and object or (object.Parent and firstPart(object.Parent))
                if validPart(part) and count < 150 then
                    count += 1; wanted[object] = true
                    if not App.worldMarks[object] then
                        local gui = new("BillboardGui", {Adornee = part, AlwaysOnTop = true,
                            Size = UDim2.fromOffset(150, 22), StudsOffset = Vector3.new(0, 2, 0), MaxDistance = 750}, rootGui)
                        new("TextLabel", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), TextSize = 12,
                            Font = Enum.Font.Code, TextStrokeTransparency = .2, TextColor3 = Color3.fromRGB(255, 220, 100),
                            Text = group[2] .. ": " .. (object:IsA("ClickDetector") and object.Parent.Name or object.Name)}, gui)
                        App.worldMarks[object] = gui
                    end
                end
            end
        end
    end
    for object, gui in pairs(App.worldMarks) do
        if not wanted[object] then gui:Destroy(); App.worldMarks[object] = nil end
    end
end

local function visible(camera, target, part)
    if not Settings.aimVisible then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = LP.Character and {LP.Character} or {}
    local result = Workspace:Raycast(camera.CFrame.Position, part.Position - camera.CFrame.Position, params)
    return not result or result.Instance:IsDescendantOf(target)
end
local function aim(camera, dt)
    if not Settings.aim or Settings.spectate or not canAct() or not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
    local char = characterOf(LP)
    if not char then return end
    local center = camera.ViewportSize / 2
    local best, bestPart, bestDistance = nil, nil, Settings.aimRadius
    for _, player in ipairs(Players:GetPlayers()) do
        local target = enemy(player) and characterOf(player)
        local part = target and target:FindFirstChild(Settings.aimPart)
        if validPart(part) and (part.Position - camera.CFrame.Position).Magnitude <= Settings.aimDistance then
            local point, onScreen = camera:WorldToViewportPoint(part.Position)
            local d = (Vector2.new(point.X, point.Y) - center).Magnitude
            if onScreen and point.Z > .01 and d <= bestDistance and visible(camera, target, part) then
                best, bestPart, bestDistance = player, part, d
            end
        end
    end
    if not best or not canAct() or not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
    local target = characterOf(best)
    if not target or not bestPart:IsDescendantOf(target) or not visible(camera, target, bestPart) then return end
    local delta = bestPart.Position - camera.CFrame.Position
    if delta.Magnitude < .01 then return end
    local alpha = 1 - math.exp(-Settings.aimSmooth * math.clamp(dt, 0, .1))
    camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(camera.CFrame.Position, bestPart.Position), alpha)
end

local function restoreBackpack()
    if App.backpackOriginal ~= nil then
        pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, App.backpackOriginal) end)
        App.backpackOriginal = nil
    end
end
local rawUnload = Library.Unload
function App:Stop()
    if not self.alive then return end
    self.alive = false
    RunService:UnbindFromRenderStep(bindName)
    for _, connection in ipairs(self.connections) do connection:Disconnect() end
    table.clear(self.connections)
    if self.transaction and LP.Character == self.transaction.char then teleportTo(self.transaction.original) end
    self.transaction = nil
    destroyFlight()
    self.patches:release()
    restoreBackpack()
    for player in pairs(self.marks) do removePlayerMark(player) end
    if rootGui then rootGui:Destroy() end
    if watermarkGui then watermarkGui:Destroy() end
    if Env.TiffanyInfectiousSmile == self then Env.TiffanyInfectiousSmile = nil end
    rawUnload(Library)
end
Library.Unload = function() App:Stop() end

local function toggle(section, name, key, owner)
    local control = section:AddToggle({Name = name, Flag = key, Default = Settings[key], Callback = function(value)
        Settings[key] = value == true
        if not value then
            if owner then release(owner) end
            if key == "fly" then destroyFlight() end
            if key == "keepBackpack" then restoreBackpack() end
            if key == "autoRotate" and Settings.fly then
                local _, hum = characterOf(LP)
                if hum then patch("fly", hum, "AutoRotate", false) end
            end
            if key == "spectate" then
                local _, hum = characterOf(LP)
                if Workspace.CurrentCamera and hum then Workspace.CurrentCamera.CameraSubject = hum end
            end
        end
    end})
    App.controls[key] = control
    return control
end
local function slider(section, name, key, low, high, step, unit)
    return section:AddSlider({Name = name, Flag = key, Default = Settings[key], Min = low, Max = high,
        Increment = step or 1, Suffix = unit or "", Callback = function(value)
            if Core.finite(value) then Settings[key] = math.clamp(value, low, high) end
        end})
end
local function button(section, name, callback)
    return section:AddButton({Name = name, Callback = function() runAction(name, callback) end})
end
local function countSet(set)
    local n = 0
    for object in pairs(set) do if object.Parent then n += 1 end end
    return n
end
local function diagnosticReport()
    local char = LP.Character
    local lines = {
        "Tiffany Infectious Smile " .. VERSION,
        "PlaceId=" .. tostring(game.PlaceId) .. " UniverseId=" .. tostring(game.GameId),
        "PlaceVersion=" .. tostring(game.PlaceVersion) .. " JobId=" .. tostring(game.JobId),
        "Compatibility=" .. GameProfile.build,
        "Role=" .. role(LP) .. " (Infected marker heuristic)",
    }
    for _, name in ipairs({"firetouchinterest", "fireclickdetector", "writefile", "readfile", "setclipboard"}) do
        table.insert(lines, name .. "=" .. tostring(api(name) ~= nil))
    end
    for _, name in ipairs({"map", "system", "base", "infectors", "mainWeapon", "particles"}) do
        local object = path(Workspace, GameProfile[name])
        table.insert(lines, name .. "=" .. (object and object:GetFullName() or "MISSING (may not be streamed)"))
    end
    for _, pair in ipairs({{"infectRemote", GameProfile.infectRemote}, {"infectCooldown", GameProfile.infectCooldown}, {"downed", GameProfile.downed}, {"ragdoll", GameProfile.ragdoll}, {"grabHitbox", GameProfile.grabHitbox}}) do
        local object = char and path(char, pair[2])
        table.insert(lines, pair[1] .. "=" .. (object and (object:GetFullName() .. " [" .. object.ClassName .. "]") or "MISSING"))
    end
    table.insert(lines, string.format("Indexed: coins=%d keys=%d vendors=%d infectors=%d killbricks=%d orange=%d",
        countSet(App.coins), countSet(App.keys), countSet(App.vendors), countSet(App.infectors), countSet(App.killbricks), countSet(App.orange)))
    for _, tool in ipairs(tools()) do
        local value = tool:FindFirstChild(GameProfile.cooldownName)
        table.insert(lines, "Tool=" .. tool.Name .. " Cooldown=" .. (value and value.ClassName or "MISSING"))
    end
    for name, value in pairs(App.status) do table.insert(lines, "Status/" .. name .. "=" .. value) end
    for name, value in pairs(App.errors) do table.insert(lines, "Error/" .. name .. "=" .. value.text) end
    return table.concat(lines, "\n")
end

local function buildMenu()
    Window = Library:CreateWindow({Title = "Infectious Smile", Footer = "Tiffany | " .. VERSION,
        Keybind = Enum.KeyCode.K, ConfigFolder = "TiffanyInfectiousSmile", Anonymous = false})
    local gamePage = Window:AddPage("Combat", "swords")
    local human = gamePage:AddTab("Human")
    local combat = human:AddSection("Weapons", "Left")
    toggle(combat, "No weapon cooldown (client)", "noCooldown", "cooldown")
    toggle(combat, "Weapon reach (touch parts)", "reachOn", "reach")
    slider(combat, "Reach size", "reach", 1, 30, .5, " st")
    toggle(combat, "Auto equip first tool", "autoEquip")
    toggle(combat, "Hit aura / auto activate", "autoAttack")
    slider(combat, "Attack distance", "attackRange", 2, 30, 1, " st")
    slider(combat, "Attack interval", "attackInterval", .1, 1, .05, " s")
    button(combat, "Get main weapon", function()
        local detector = mainDetector()
        if not detector then notice("Unavailable: Map.HumanBase.Vendor.BatCollection.ClickDetector"); return end
        acquire(detector)
    end)
    button(combat, "Get available special weapons", function()
        local list = {}
        for detector in pairs(App.vendors) do
            if detector.Parent and GameProfile.collections[detector.Parent.Name] then table.insert(list, detector) end
        end
        if #list == 0 then notice("No known unlocked special-weapon collections streamed"); return end
        for i, detector in ipairs(list) do
            if not App.alive or i > 32 then break end
            acquire(detector)
        end
    end)
    toggle(combat, "Reacquire main weapon if empty", "autoWeapon")
    button(combat, "Unequip tools", function() local _, hum = characterOf(LP); if hum then hum:UnequipTools() end end)

    local protection = human:AddSection("Local protection", "Right")
    protection:AddLabel("Touch changes do not guarantee server immunity.")
    toggle(protection, "Disable map infectors", "avoidInfectors", "avoidInfectors")
    toggle(protection, "Disable named killbricks", "avoidKillbricks", "avoidKillbricks")
    toggle(protection, "Disable orange touch (heuristic)", "avoidOrange", "avoidOrange")
    toggle(protection, "Anti stun / ragdoll (client)", "antiStun", "stun")
    toggle(protection, "Keep backpack visible", "keepBackpack")
    toggle(protection, "Anti sit", "antiSit", "sit")
    protection:AddLabel("No fake godmode / server weapon unlock claims.")

    local smile = gamePage:AddTab("Infected")
    local infection = smile:AddSection("Infection", "Left")
    toggle(infection, "Infect aura (near humans only)", "infectAura")
    slider(infection, "Aura distance", "infectRange", 2, 30, 1, " st")
    slider(infection, "Infect interval", "infectInterval", .1, 1, .05, " s")
    toggle(infection, "No infect cooldown (client)", "instantInfect", "infectCooldown")
    toggle(infection, "Grab reach (R6 Torso.Part)", "grabReach", "grab")
    slider(infection, "Grab depth", "grabSize", 2, 25, .5, " st")
    button(infection, "Touch nearest infector", function()
        local _, _, root = characterOf(LP)
        if not root then return end
        local list = {}; for part in pairs(App.infectors) do if validPart(part) then table.insert(list, part) end end
        local part = Core.nearest(list, root.Position, 1e6, validPart, function(p) return p.Position end)
        if not part then notice("No infector parts are streamed"); return end
        if Settings.avoidInfectors then notice("Disable map infector protection first"); return end
        if not touch(root, part) then notice("Missing firetouchinterest") end
    end)
    local notes = smile:AddSection("Compatibility", "Right")
    notes:AddLabel("Remote: Character.Infected.InfectEvent")
    notes:AddLabel("Only the exact RemoteEvent class is used.")
    notes:AddLabel("No remote guessing or external script loaders.")
    notes:AddLabel("R15 grab layout is unknown; no guessed fallback.")

    local farm = gamePage:AddTab("Pickups")
    local pickup = farm:AddSection("Coins / event keys", "Left")
    toggle(pickup, "Auto collect SmileCoin", "autoCoins")
    toggle(pickup, "Auto collect Particles keys", "autoKeys")
    slider(pickup, "Local collection distance", "pickupRange", 5, 150, 5, " st")
    toggle(pickup, "Teleport to pickup and return", "autoPickupTeleport")
    slider(pickup, "Pickup interval", "pickupInterval", .2, 2, .05, " s")
    pickup:AddLabel("Requires firetouchinterest; one pickup per tick.")
    local farmInfo = farm:AddSection("Runtime index", "Right")
    App.indexLabel = farmInfo:AddLabel("Waiting for initial scan")
    button(farmInfo, "Rescan streamed map", function() rescan(); notice("Rescanned streamed instances") end)
    farmInfo:AddLabel("Updates automatically when streamed parts arrive.")
    farmInfo:AddLabel("No server currency or gamepass unlocks are assumed.")

    local playerPage = Window:AddPage("Player", "user")
    local moveTab = playerPage:AddTab("Movement")
    local move = moveTab:AddSection("Movement", "Left")
    toggle(move, "WalkSpeed override", "speedOn", "speed")
    slider(move, "WalkSpeed", "speed", 8, 120, 1, " st/s")
    toggle(move, "Jump override", "jumpOn", "jump")
    slider(move, "Jump power (height converted)", "jump", 20, 160, 5)
    toggle(move, "Infinite jump", "infiniteJump")
    toggle(move, "Bunny hop while holding Space", "autoJump")
    toggle(move, "AutoRotate", "autoRotate", "rotate")
    local flight = moveTab:AddSection("Flight / collision", "Right")
    toggle(flight, "Fly (WASD / E up / Q down)", "fly", "fly")
    slider(flight, "Flight speed", "flySpeed", 10, 180, 5, " st/s")
    toggle(flight, "Noclip", "noclip", "noclip")
    flight:AddLabel("Flight stops directional input when unfocused.")
    flight:AddKeybind({Name = "Toggle fly", Default = "F", Mode = "Toggle", Skip = true, StateCallback = function()
        if canAct() then App.controls.fly:Set(not Settings.fly) end
    end})
    flight:AddKeybind({Name = "Toggle noclip", Default = "N", Mode = "Toggle", Skip = true, StateCallback = function()
        if canAct() then App.controls.noclip:Set(not Settings.noclip) end
    end})

    local targetTab = playerPage:AddTab("Players / teleport")
    local targetSec = targetTab:AddSection("Player target", "Left")
    App.playerDropdown = targetSec:AddDropdown({Name = "Player", Options = {"None"}, Default = "None", Skip = true, Callback = function(value)
        App.selectedId = tonumber(tostring(value):match("%[(%d+)%]$"))
        release("spectate")
    end})
    button(targetSec, "Teleport behind selected player", function()
        local _, _, root = selectedCharacter()
        if not root then notice("Selected player has no live character"); return end
        teleportTo(root.CFrame * CFrame.new(0, 0, 4))
    end)
    toggle(targetSec, "Spectate selected player", "spectate", "spectate")
    toggle(targetSec, "Follow selected player", "follow")
    slider(targetSec, "Follow distance", "followDistance", 2, 15, 1, " st")
    button(targetSec, "Stop spectate and follow", function()
        App.controls.spectate:Set(false); App.controls.follow:Set(false)
    end)
    local travel = targetTab:AddSection("Map / saved position", "Right")
    button(travel, "Save current position", function()
        local _, _, root = characterOf(LP)
        if root then App.returnPoint = root.CFrame; notice("Position saved for this session") end
    end)
    button(travel, "Return to saved position", function()
        if not App.returnPoint then notice("No position has been saved"); return end
        teleportTo(App.returnPoint)
    end)
    button(travel, "Teleport to human base", function()
        local base = path(Workspace, GameProfile.base)
        local part = base and firstPart(base)
        if not validPart(part) then notice("HumanBase geometry is not streamed"); return end
        teleportTo(part.CFrame + Vector3.new(0, part.Size.Y / 2 + 4, 0))
    end)
    button(travel, "Teleport to main weapon vendor", function()
        local base = path(Workspace, GameProfile.mainWeapon)
        local part = base and firstPart(base)
        if validPart(part) then teleportTo(part.CFrame + Vector3.new(0, 3, 0)) else notice("Main weapon vendor not streamed") end
    end)
    button(travel, "Rejoin server", function()
        game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
    end)

    local visuals = Window:AddPage("Visuals", "eye")
    local espTab = visuals:AddTab("ESP")
    local esp = espTab:AddSection("Players", "Left")
    for _, pair in ipairs({{"Player ESP", "esp"}, {"Boxes", "boxes"}, {"Names and role", "names"},
        {"Health bar and value", "health"}, {"Distance", "distance"}, {"Skeleton", "skeleton"},
        {"Tracers", "tracers"}, {"Highlights / chams", "chams"}, {"Enemies only", "enemyOnly"}}) do toggle(esp, pair[1], pair[2]) end
    slider(esp, "ESP distance", "espRange", 100, 5000, 100, " st")
    local espStyle = espTab:AddSection("Colors / world", "Right")
    espStyle:AddColorPicker({Name = "Humans", Default = Settings.humanColor, Flag = "humanColor", Callback = function(c) if typeof(c) == "Color3" then Settings.humanColor = c end end})
    espStyle:AddColorPicker({Name = "Infected", Default = Settings.infectedColor, Flag = "infectedColor", Callback = function(c) if typeof(c) == "Color3" then Settings.infectedColor = c end end})
    toggle(espStyle, "Coin / key / weapon ESP", "worldEsp")
    espStyle:AddLabel("World labels are capped at 150 streamed objects.")
    espStyle:AddLabel("Role uses Character.Infected, not guessed team names.")
    local sceneTab = visuals:AddTab("Camera / world")
    local scene = sceneTab:AddSection("World", "Left")
    toggle(scene, "Fullbright", "fullbright", "bright")
    toggle(scene, "Remove fog / atmosphere", "noFog", "fog")
    toggle(scene, "Disable Lighting post effects", "noEffects", "effects")
    local camera = sceneTab:AddSection("Camera", "Right")
    toggle(camera, "Custom FOV", "fovOn", "fov")
    slider(camera, "Vertical FOV", "fov", 40, 120, 1, " deg")
    toggle(camera, "Custom max camera zoom", "zoomOn", "zoom")
    slider(camera, "Max zoom", "zoom", 20, 500, 10, " st")
    toggle(camera, "Crosshair", "crosshair")

    local aimTab = visuals:AddTab("Aim assist")
    local aimSec = aimTab:AddSection("Camera assist (hold RMB)", "Left")
    toggle(aimSec, "Camera aim assist", "aim")
    slider(aimSec, "FOV radius (screen center)", "aimRadius", 30, 450, 5, " px")
    slider(aimSec, "Smoothing rate", "aimSmooth", 1, 30, 1, " /s")
    slider(aimSec, "Maximum distance", "aimDistance", 25, 1000, 25, " st")
    aimSec:AddDropdown({Name = "Aim part", Flag = "aimPart", Options = {"Head", "HumanoidRootPart"}, Default = Settings.aimPart, Callback = function(v)
        if v == "Head" or v == "HumanoidRootPart" then Settings.aimPart = v end
    end})
    local aimOptions = aimTab:AddSection("Filtering", "Right")
    toggle(aimOptions, "Visibility raycast", "aimVisible")
    toggle(aimOptions, "Show aim FOV circle", "aimCircle")
    aimOptions:AddLabel("Camera only. No invented gun remotes or silent aim.")
    aimOptions:AddLabel("Disabled while menu, text entry or spectate is active.")

    local settingsPage = Window:AddPage("Settings", "settings")
    Window:AddConfigManager(settingsPage)
    local debugTab = settingsPage:AddTab("Diagnostics")
    local debug = debugTab:AddSection("Build / compatibility", "Left")
    debug:AddLabel("PlaceVersion: " .. tostring(game.PlaceVersion))
    debug:AddLabel("Current build behavior: NOT VERIFIED")
    App.compatLabel = debug:AddLabel("Initializing")
    button(debug, "Print runtime diagnostics (F9 console)", function() print(diagnosticReport()); notice("Diagnostics printed to client console") end)
    button(debug, "Copy runtime diagnostics", function()
        local fn = api("setclipboard")
        if fn then fn(diagnosticReport()); notice("Diagnostics copied") else notice("Missing setclipboard; use Print diagnostics") end
    end)
    button(debug, "Save runtime diagnostics", function()
        local fn = api("writefile")
        if not fn then notice("Missing writefile; use Print diagnostics"); return end
        fn("TiffanyInfectiousSmile.diagnostics.txt", diagnosticReport())
        notice("Saved TiffanyInfectiousSmile.diagnostics.txt")
    end)
    button(debug, "Rescan map / resolve paths", function() rescan(); print(diagnosticReport()) end)
    local menu = debugTab:AddSection("Menu / lifecycle", "Right")
    menu:AddLabel("Menu copied from your Miku_fixed.lua.")
    menu:AddLabel("K / Right Shift: menu; corner button supports touch.")
    menu:AddLabel("F = flight; N = noclip; End = unload.")
    menu:AddLabel("Automations pause while the menu is visible.")
    toggle(menu, "BysterHub watermark", "watermark")
    menu:AddSlider({Name = "Menu scale", Min = .65, Max = 1.5, Increment = .05, Default = 1, Flag = "menuScale", Callback = function(v)
        Window.SizeFactor = v; Window.Rescale()
    end})
    menu:AddColorPicker({Name = "Menu accent", Flag = "accent", Default = Color3.fromRGB(42, 84, 200), Callback = function(c)
        Library:Recolor(c, c:Lerp(Color3.new(1, 1, 1), .25), c:Lerp(Color3.new(0, 0, 0), .65))
    end})
    button(menu, "Unload and restore local changes", function() App:Stop() end)
    Window:SetWatermark(false)
end

local function refreshPlayers()
    local options = {"None"}
    local selection = "None"
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP then
            local text = player.Name .. " [" .. tostring(player.UserId) .. "]"
            table.insert(options, text)
            if player.UserId == App.selectedId then selection = text end
        end
    end
    if selection == "None" then App.selectedId = nil end
    App.playerDropdown:SetOptions(options, selection)
end
local function job(name, interval, fn)
    App.jobs[name] = {nextTime = 0, interval = interval, run = fn, running = false}
end

local ok, startupError = pcall(function()
    buildMenu()
    rootGui = new("ScreenGui", {Name = "TiffanySmileVisuals", IgnoreGuiInset = true,
        ResetOnSpawn = false, DisplayOrder = 90, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, Library.Gui.Parent)
    local updateWatermark = createWatermark()
    local aimCircle = new("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(.5, .5), Visible = false}, rootGui)
    new("UICorner", {CornerRadius = UDim.new(1, 0)}, aimCircle)
    new("UIStroke", {Color = Color3.fromRGB(230, 230, 245), Thickness = 1}, aimCircle)
    local crossA, crossB = frame(rootGui), frame(rootGui)
    rescan()
    refreshPlayers()
    connect(Workspace.DescendantAdded, function(object) safe("Index add", classify, object) end)
    connect(Workspace.DescendantRemoving, removeIndexed)
    connect(Lighting.DescendantAdded, classify)
    connect(Lighting.DescendantRemoving, removeIndexed)
    connect(Players.PlayerAdded, refreshPlayers)
    connect(Players.PlayerRemoving, function(player)
        removePlayerMark(player)
        if player.UserId == App.selectedId then App.selectedId = nil; release("spectate") end
        task.defer(function() if App.alive then refreshPlayers() end end)
    end)
    connect(UIS.WindowFocusReleased, function() App.focused = false end)
    connect(UIS.WindowFocused, function() App.focused = true end)
    connect(UIS.InputBegan, function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.End then App:Stop() end
        if not App.alive or not App.focused or processed or UIS:GetFocusedTextBox() ~= nil then return end
        if input.UserInputType == Enum.UserInputType.Keyboard
            and (input.KeyCode == Enum.KeyCode.K or input.KeyCode == Enum.KeyCode.RightShift) then
            Window:SetMenu(not Window.Enabled)
        end
    end)
    connect(UIS.JumpRequest, function()
        if Settings.infiniteJump and canAct() then
            local _, hum = characterOf(LP)
            if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
        end
    end)
    connect(LP.CharacterRemoving, function()
        destroyFlight()
        release("spectate")
        App.lastPickup = nil
    end)
    connect(RunService.PreSimulation, function()
        if not App.alive then return end
        safe("Flight", updateFlight)
        if Settings.noclip then
            local char = characterOf(LP)
            if char then
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then patch("noclip", part, "CanCollide", false) end
                end
            end
        end
        if Settings.autoJump and canAct() and UIS:IsKeyDown(Enum.KeyCode.Space) then
            local _, hum = characterOf(LP)
            if hum and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true end
        end
    end)
    job("Reconcile", .15, reconcile)
    job("Attack", function() return Settings.attackInterval end, attack)
    job("Infect", function() return Settings.infectInterval end, infect)
    job("Collect", function() return Settings.pickupInterval end, collect)
    job("World ESP", .75, updateWorldEsp)
    job("Auto weapon", 5, function()
        if Settings.autoWeapon and canAct() and #tools() == 0 then
            local detector = mainDetector()
            if detector then acquire(detector) else trackStatus("Auto weapon", "main weapon detector not streamed") end
        end
    end)
    job("Follow", .15, function()
        if not Settings.follow or not canAct() then return end
        local _, _, targetRoot = selectedCharacter()
        if targetRoot then teleportTo(targetRoot.CFrame * CFrame.new(0, 0, Settings.followDistance)) end
    end)
    job("Diagnostics", 1, function()
        local char = LP.Character
        local remote = char and path(char, GameProfile.infectRemote)
        App.compatLabel:Set((path(Workspace, GameProfile.map) and "Map OK" or "Map missing")
            .. " | infect remote " .. (remote and remote.ClassName or "missing"), true)
        App.indexLabel:Set(string.format("Coins %d | keys %d | vendors %d", countSet(App.coins), countSet(App.keys), countSet(App.vendors)), true)
        -- Release entries for despawned tools/characters even if all toggles are off.
        for object in pairs(App.patches.objects) do if not object.Parent then App.patches.objects[object] = nil end end
    end)
    connect(RunService.Heartbeat, function()
        local now = os.clock()
        for name, taskInfo in pairs(App.jobs) do
            if now >= taskInfo.nextTime and not taskInfo.running then
                local interval = type(taskInfo.interval) == "function" and taskInfo.interval() or taskInfo.interval
                taskInfo.nextTime = now + interval
                taskInfo.running = true
                task.spawn(function()
                    if App.alive then safe(name, taskInfo.run) end
                    taskInfo.running = false
                end)
            end
        end
    end)
    RunService:BindToRenderStep(bindName, Enum.RenderPriority.Camera.Value + 2, function(dt)
        if not App.alive then return end
        local camera = Workspace.CurrentCamera
        if not camera or camera.ViewportSize.X < 2 or camera.ViewportSize.Y < 2 then return end
        updateWatermark(camera, dt)
        local _, _, root = characterOf(LP)
        local origin = root and root.Position or camera.CFrame.Position
        safe("Aim", aim, camera, dt)
        local center = camera.ViewportSize / 2
        aimCircle.Position = UDim2.fromOffset(center.X, center.Y)
        aimCircle.Size = UDim2.fromOffset(Settings.aimRadius * 2, Settings.aimRadius * 2)
        aimCircle.Visible = Settings.aimCircle
        crossA.Visible, crossB.Visible = Settings.crosshair, Settings.crosshair
        if Settings.crosshair then
            line(crossA, center - Vector2.new(5, 0), center + Vector2.new(5, 0), Color3.new(1, 1, 1))
            line(crossB, center - Vector2.new(0, 5), center + Vector2.new(0, 5), Color3.new(1, 1, 1))
        end
        for _, player in ipairs(Players:GetPlayers()) do if player ~= LP then safe("ESP", renderPlayer, player, camera, origin) end end
    end)
    Env.TiffanyInfectiousSmile = App
    Window:LoadAutoload()
    notice("Loaded " .. VERSION .. ". K / Right Shift: menu. End: unload. Live build not verified.")
end)
if not ok then
    App:Stop()
    error("Infectious Smile startup failed: " .. tostring(startupError))
end
