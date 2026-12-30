--!nocheck
--!nolint
-- Fisch Hub — standalone fishing script for Fisch (placeId 131716211654599)
-- Menu layer: extracted from Miku_fixed.lua (embedded patched FlixUiLib + Settings/Configs).
-- Game features: adapted from researched open-source Fisch scripts (see About tab / Fisch.changes.md).
-- No live Roblox verification was possible when this file was built; every game path is checked at runtime.

local VERSION = "1.1.0"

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
    identifyexecutor = function() return identifyexecutor end,
    getexecutorname = function() return getexecutorname end,
    setclipboard = function() return setclipboard end,
    toclipboard = function() return toclipboard end,
    CopyToClipboard = function() return rawget(_G, "CopyToClipboard") end,
    getconnections = function() return getconnections end,
    firesignal = function() return firesignal end,
    getconnectionfunction = function() return getconnectionfunction end,
    isconnectionenabled = function() return isconnectionenabled end,
    mouse1click = function() return mouse1click end,
    mouse1press = function() return mouse1press end,
    mouse1release = function() return mouse1release end,
    mouse1move = function() return mouse1move end,
    iswindowactive = function() return iswindowactive end,
    request = function() return request end,
    http_request = function() return http_request end,
    loadstring = function() return loadstring end,
    load = function() return load end,
    getcustomasset = function() return getcustomasset end,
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

-- real function only (nil when the executor does not provide it)
local function apiFn(name)
    local fn = getApi(name)
    if type(fn) == "function" then return fn end
    return nil
end

local GENV = _G
do
    local fn = getApi("getgenv")
    if type(fn) == "function" then
        local ok, g = pcall(fn)
        if ok and type(g) == "table" then GENV = g end
    end
end
if type(GENV.FischHub) == "table" and type(GENV.FischHub.stop) == "function" then
    pcall(GENV.FischHub.stop)
    GENV.FischHub = nil
end

--==============================================================
-- services / helpers
--==============================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")

local LP = Players.LocalPlayer

local function clamp(v, a, b)
    if v < a then return a end
    if v > b then return b end
    return v
end

local function hsvTable(c)
    local h, s, v = c:ToHSV()
    return { h, s, v, 0, false }
end

local function log(msg) pcall(print, "[FischHub] " .. tostring(msg)) end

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

-- Safe file API wrappers (functions always callable; missing executor API is a silent no-op)
local FS = {
    writefile = apiFn("writefile"),
    readfile = apiFn("readfile"),
    isfile = apiFn("isfile"),
    isfolder = apiFn("isfolder"),
    makefolder = apiFn("makefolder"),
    listfiles = apiFn("listfiles"),
    delfile = apiFn("delfile"),
}

--==============================================================
-- Embedded menu layer: loadBracket() is extracted verbatim from Miku_fixed.lua
-- (embedded patched FlixUiLib + native pages/tabs/settings/config manager).
-- Only the config folder name and the original hub branding strings were changed.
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
    local HttpService = game:GetService("HttpService")

    local function apiFn(name)
        local fn = getApi(name)
        if type(fn) == "function" then return fn end
        return nil
    end
    local getgenv = apiFn("getgenv")
    local gethui = apiFn("gethui")
    local getcustomasset = apiFn("getcustomasset")
    local loadstring = apiFn("loadstring") or apiFn("load")

    local FLIX_URL = "https://raw.githubusercontent.com/Ali-lov3/FlixUiLib/refs/heads/main/Source.lua"
    local FlixOk, FlixLibrary = pcall(function()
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

if Env.FlixLibrary and Env.FlixLibrary.Unload then
	pcall(Env.FlixLibrary.Unload, Env.FlixLibrary)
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

local function LoadFont(folder)
	if not (writefile and readfile and isfile and getcustomasset and makefolder and isfolder) then
		return
	end
	local ok, font = pcall(function()
		if not isfolder(folder) then
			makefolder(folder)
		end
		local ttf = folder .. "/ProggyClean.ttf"
		if not isfile(ttf) then
			writefile(ttf, game:HttpGet(FontUrl))
		end
		local json = HttpService:JSONEncode({
			name = "ProggyClean",
			faces = { { name = "Regular", weight = 400, style = "normal", assetId = getcustomasset(ttf) } },
		})
		writefile(folder .. "/ProggyClean.json", json)
		return Font.new(getcustomasset(folder .. "/ProggyClean.json"), Enum.FontWeight.Regular, Enum.FontStyle.Normal)
	end)
	if ok and font then
		ProggyFont = font
	end
end

local Lucide
pcall(function()
	Lucide = loadstring(game:HttpGet("https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/icons.lua"))()
end)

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
			obj.Name.TextColor3 = Cfg.NameColor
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
	local MenuKey = opts.Keybind or Enum.KeyCode.Insert
	local Conns = self.Conns
	LoadFont(Folder)

	local Gui = New("ScreenGui", {
		Name = "FlixLibrary",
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

	local Overlay = New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(562, 366), ZIndex = 100 }, Root)
	local Catcher = New("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(-2500, -2500),
		Size = UDim2.fromOffset(6000, 6000),
		Visible = false,
		ZIndex = 1,
	}, Overlay)
	local Pop = New("CanvasGroup", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(222, 60),
		Visible = false,
		ZIndex = 2,
	}, Overlay)
	local Picker = New("CanvasGroup", {
		BackgroundColor3 = C.Black,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(135, 111),
		Visible = false,
		ZIndex = 2,
	}, Overlay)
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
		local rows = math.min(#it.o, 8)
		local h = rows * 16 + 24
		local py, dir = ap.Y + 16, 1
		if py + h > 360 then
			py, dir = math.max(ap.Y - h + 4, 2), -1
		end
		Pop:ClearAllChildren()
		Pop.Position = UDim2.fromOffset(ap.X, py - 8 * dir)
		Pop.GroupTransparency = 1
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
		Tw(Pop, 0.16, { Position = UDim2.fromOffset(ap.X, py), GroupTransparency = 0 })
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
			ApplyIcon(img, page.icon or "layout-grid")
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
	Env.FlixLibrary = nil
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

function Library:GetVisualStyle()
    return { font = ProggyFont, accent = C.Accent }
end
Env.FlixLibrary = Library

return Library
    end)
    if not FlixOk or type(FlixLibrary) ~= "table" then
        error("FlixUiLib load failed: " .. tostring(FlixLibrary))
    end

    local CONFIG_FOLDER = "FischHub"
    local CONFIG_DIR = CONFIG_FOLDER .. "\\Configs"
    local DEFAULT_FILE = CONFIG_FOLDER .. "\\DefaultConfig.txt"
    local DEFAULT_ACCENT = Color3.fromRGB(255, 144, 179)

    local function hsvToColor(v)
        if typeof(v) == "Color3" then return v end
        if type(v) == "table" then
            local h = tonumber(v[1] ~= nil and v[1] or v.h or v.H)
            local s = tonumber(v[2] ~= nil and v[2] or v.s or v.S)
            local val = tonumber(v[3] ~= nil and v[3] or v.v or v.V)
            if h and s and val then
                local ok, c = pcall(Color3.fromHSV, h, s, val)
                if ok and typeof(c) == "Color3" then return c end
            end
        end
        if type(v) == "string" then
            local hex = v:gsub("#", "")
            local ok, c = pcall(Color3.fromHex, hex)
            if ok and typeof(c) == "Color3" then return c end
        end
        return nil
    end

    local function fsReady()
        return writefile and readfile and isfile and isfolder and makefolder and listfiles and delfile
    end

    local function ensureConfigDirs()
        if not fsReady() then return end
        if not isfolder(CONFIG_FOLDER) then makefolder(CONFIG_FOLDER) end
        if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
    end

    local function cleanConfigName(s)
        return (tostring(s or ""):gsub("[^%w_%-]", ""))
    end

    local function configPath(n)
        return CONFIG_DIR .. "\\" .. n .. ".json"
    end

    local function captureItem(it)
        if it.t == "t" then
            return it.v == true
        elseif it.t == "s" or it.t == "i" or it.t == "k" then
            return it.v
        elseif it.t == "d" then
            local g = it:Get()
            if type(g) == "table" then return g end
            if g ~= nil then return { tostring(g) } end
            return {}
        elseif it.t == "c" then
            if it.col then
                local h, s, v = it.col:ToHSV()
                return { h, s, v, 0, false }
            end
        end
        return nil
    end

    local function captureLibrary(lib)
        local data = {}
        for flag, it in pairs(lib.Items) do
            local ok, val = pcall(captureItem, it)
            if ok and val ~= nil then
                data[flag] = val
            end
        end
        return data
    end

    local function restoreValue(it, value)
        if value == nil then return end
        if it.t == "t" then
            if type(value) == "boolean" then it:Set(value) end
        elseif it.t == "s" then
            local n = tonumber(value)
            if n then it:Set(n) end
        elseif it.t == "i" or it.t == "k" then
            it:Set(tostring(value))
        elseif it.t == "d" then
            if type(value) == "table" then
                local names = {}
                for _, v in ipairs(value) do names[#names + 1] = tostring(v) end
                if #names > 0 or it.multi then it:Set(it.multi and names or names[1]) end
            elseif type(value) == "string" then
                it:Set(value)
            end
        elseif it.t == "c" then
            local col = hsvToColor(value)
            if col then it:Set(col) end
        end
    end

    local function restoreLibrary(lib, data)
        for flag, value in pairs(data) do
            local it = lib.Items[flag]
            if it then
                pcall(restoreValue, it, value)
            end
        end
    end

    local function readConfigFile(n)
        if not (fsReady() and isfile(configPath(n))) then return nil end
        local ok, data = pcall(function()
            return HttpService:JSONDecode(readfile(configPath(n)))
        end)
        if ok and type(data) == "table" then return data end
        return nil
    end

    local function writeConfigFile(n, data)
        if not fsReady() then return false end
        return pcall(function()
            ensureConfigDirs()
            writefile(configPath(n), HttpService:JSONEncode(data))
        end)
    end

    local function saveConfig(n)
        n = cleanConfigName(n)
        if n == "" then return false end
        local merged = readConfigFile(n) or {}
        local current = captureLibrary(FlixLibrary)
        for flag, val in pairs(current) do
            merged[flag] = val
        end
        return writeConfigFile(n, merged)
    end

    local function configNames()
        local names = {}
        if fsReady() then
            pcall(function()
                ensureConfigDirs()
                for _, path in ipairs(listfiles(CONFIG_DIR) or {}) do
                    local n = tostring(path):match("([^/\\]+)%.json$")
                    if n then names[#names + 1] = n end
                end
            end)
        end
        table.sort(names)
        return names
    end

    local function readDefaultName()
        if not (fsReady() and isfile(DEFAULT_FILE)) then return "" end
        local ok, raw = pcall(readfile, DEFAULT_FILE)
        if ok and type(raw) == "string" then return raw:gsub("%s+$", "") end
        return ""
    end

    local function writeDefaultName(n)
        if not fsReady() then return end
        pcall(function()
            ensureConfigDirs()
            writefile(DEFAULT_FILE, tostring(n or ""))
        end)
    end

    local function setupConfigSection(tabWrap, secWrap, pfName)
        local FlixSec = secWrap.FlixSec
        local selectedName = nil
        local listItem = nil
        local defaultLabel = nil
        local defaultName = ""

        local function selected()
            local n = listItem and listItem:Get() or nil
            if n == nil or n == "None" or n == "" then return nil end
            return tostring(n)
        end

        local function updateDefaultLabel()
            defaultName = readDefaultName()
            if defaultLabel then
                defaultLabel:Set(defaultName ~= "" and ("Default config: " .. defaultName) or "Default config: none", true)
            end
        end

        local function refreshList(pick)
            local names = configNames()
            if #names == 0 then names[1] = "None" end
            local p = pick or selectedName
            if not p or not table.find(names, p) then p = names[1] end
            listItem:SetOptions(names, p)
            selectedName = listItem:Get()
            updateDefaultLabel()
        end

        local nameBox
        nameBox = FlixSec:AddTextbox({
            Name = "Create",
            Flag = "cfg_name_box",
            Placeholder = "Name",
            Skip = true,
            Callback = function(textValue)
                local n = cleanConfigName(textValue)
                if n ~= "" then
                    if saveConfig(n) then
                        refreshList(n)
                    end
                end
                pcall(function() nameBox:Set("", true) end)
            end,
        })
        listItem = FlixSec:AddDropdown({
            Name = "List",
            Flag = "cfg_list_box",
            Options = { "None" },
            Default = "None",
            Skip = true,
            Callback = function(v)
                selectedName = tostring(v or "")
            end,
        })
        FlixSec:AddButton({ Name = "Save", Callback = function()
            local n = selected()
            if n then saveConfig(n) end
            refreshList(n)
        end })
        FlixSec:AddButton({ Name = "Load", Callback = function()
            local n = selected()
            if not n then return end
            local data = readConfigFile(n)
            if data then restoreLibrary(FlixLibrary, data) end
        end })
        FlixSec:AddButton({ Name = "Delete", Callback = function()
            local n = selected()
            if not n or not fsReady() then return end
            pcall(function()
                if isfile(configPath(n)) then delfile(configPath(n)) end
                if readDefaultName() == n then writeDefaultName("") end
            end)
            refreshList()
        end })
        defaultLabel = FlixSec:AddLabel({ Name = "Default config: none" })
        FlixSec:AddButton({ Name = "Set default", Callback = function()
            local n = selected()
            if n then
                writeDefaultName(n)
                updateDefaultLabel()
            end
        end })
        FlixSec:AddButton({ Name = "Clear default", Callback = function()
            writeDefaultName("")
            updateDefaultLabel()
        end })
        refreshList()
    end

    local function makeSection(W, FlixSec, tabWrap)
        local sec = { FlixSec = FlixSec, Tab = tabWrap, W = W }

        function sec:Toggle(o)
            o = type(o) == "table" and o or {}
            local cb = type(o.Callback) == "function" and o.Callback or nil
            local wrapper = { Name = o.Name, Flag = o.Flag, Value = o.Value == true, Kind = "Toggle" }
            local function onFire(v)
                v = v == true
                wrapper.Value = v
                if cb then cb(v) end
            end
            local item = FlixSec:AddToggle({
                Name = tostring(o.Name or "Toggle"),
                Flag = o.Flag,
                Default = o.Value == true,
                Callback = onFire,
            })
            wrapper.Item = item
            function wrapper:SetValue(v)
                wrapper.Value = v == true
                item:Set(v == true)
            end
            function wrapper:SetVisible(v)
                pcall(function() item:SetVisible(v == true) end)
            end
            function wrapper:Refresh()
                pcall(function() item:Refresh() end)
            end
            W.Elements[#W.Elements + 1] = wrapper
            return wrapper
        end

        function sec:Slider(o)
            o = type(o) == "table" and o or {}
            local cb = type(o.Callback) == "function" and o.Callback or nil
            local minV = tonumber(o.Min) or 0
            local maxV = tonumber(o.Max) or 100
            local val = tonumber(o.Value)
            if not val then val = maxV / 2 end
            local precise = math.max(0, math.floor(tonumber(o.Precise) or 0))
            local inc = 10 ^ (-precise)
            local wrapper = { Name = o.Name, Flag = o.Flag, Value = val, Kind = "Slider" }
            local function onFire(v)
                v = tonumber(v)
                if not v then return end
                wrapper.Value = v
                if cb then cb(v) end
            end
            local item = FlixSec:AddSlider({
                Name = tostring(o.Name or "Slider"),
                Flag = o.Flag,
                Min = minV,
                Max = maxV,
                Increment = inc,
                Default = val,
                Suffix = tostring(o.Unit or ""),
                Callback = onFire,
            })
            wrapper.Item = item
            function wrapper:SetValue(v)
                local n = tonumber(v)
                if not n then return end
                item:Set(n)
                wrapper.Value = item:Get()
            end
            function wrapper:SetVisible(v)
                pcall(function() item:SetVisible(v == true) end)
            end
            function wrapper:Refresh()
                pcall(function() item:Refresh() end)
            end
            W.Elements[#W.Elements + 1] = wrapper
            return wrapper
        end

        function sec:Colorpicker(o)
            o = type(o) == "table" and o or {}
            local cb = type(o.Callback) == "function" and o.Callback or nil
            local col = hsvToColor(o.Value) or DEFAULT_ACCENT
            local wrapper = { Name = o.Name, Flag = o.Flag, Value = col, Kind = "Colorpicker" }
            local function onFire(c)
                if typeof(c) ~= "Color3" then c = hsvToColor(c) end
                if not c then return end
                wrapper.Value = c
                if cb then cb(wrapper, c) end
            end
            local item = FlixSec:AddColorPicker({
                Name = tostring(o.Name or "Colorpicker"),
                Flag = o.Flag,
                Default = col,
                Callback = onFire,
            })
            wrapper.Item = item
            function wrapper:SetValue(v)
                local c = hsvToColor(v)
                if not c then return end
                wrapper.Value = c
                item:Set(c, true)
            end
            function wrapper:SetVisible(v)
                pcall(function() item:SetVisible(v == true) end)
            end
            function wrapper:Refresh()
                pcall(function() item:Refresh() end)
            end
            W.Elements[#W.Elements + 1] = wrapper
            return wrapper
        end

        function sec:Dropdown(o)
            o = type(o) == "table" and o or {}
            if o.Multi == true then
                local names, initial = {}, {}
                for _, entry in ipairs(o.List or {}) do
                    names[#names + 1] = tostring(entry.Name)
                    if entry.Value == true then initial[#initial + 1] = tostring(entry.Name) end
                end
                local wrapper = { Name = o.Name, Flag = o.Flag, Kind = "Dropdown", List = o.List or {}, Value = initial }
                local function sync(values)
                    wrapper.Value = table.clone(values)
                    for _, entry in ipairs(wrapper.List) do entry.Value = table.find(values, tostring(entry.Name)) ~= nil end
                end
                local item = FlixSec:AddDropdown({
                    Name = tostring(o.Name or "Dropdown"), Flag = o.Flag, Multi = true,
                    Options = names, Default = initial,
                    Callback = function(values)
                        sync(values)
                        if o.Callback then o.Callback(table.clone(values)) end
                    end,
                })
                wrapper.Item = item
                function wrapper:SetValue(values) item:Set(type(values) == "table" and values or {}, true); sync(item:Get()) end
                function wrapper:SetOptions(options)
                    names = table.clone(options)
                    item:SetOptions(names)
                    item:Set(wrapper.Value, true)
                    sync(item:Get())
                end
                function wrapper:SetVisible(v) item:SetVisible(v == true) end
                function wrapper:Refresh() item:Refresh() end
                W.Elements[#W.Elements + 1] = wrapper
                return wrapper
            end
            local list = type(o.List) == "table" and o.List or {}
            local names, defaultName = {}, nil
            for i, entry in ipairs(list) do
                local nm = tostring(entry.Name or ("Option " .. tostring(i)))
                names[i] = nm
                if entry.Value == true and not defaultName then defaultName = nm end
            end
            if #names == 0 then
                names = { "None" }
                list = { { Name = "None", Mode = "Button", Value = true } }
            end
            defaultName = defaultName or names[1]
            local startIdx = table.find(names, defaultName) or 1
            for i, entry in ipairs(list) do entry.Value = (i == startIdx) end
            local wrapper = { Name = o.Name, Flag = o.Flag, Kind = "Dropdown", List = list, Value = { defaultName } }
            local item
            local function syncValues(idx)
                for i, entry in ipairs(list) do entry.Value = (i == idx) end
                wrapper.Value = { names[idx] }
            end
            local function onFire(v)
                local idx = table.find(names, tostring(v)) or 1
                syncValues(idx)
                local entry = list[idx]
                if entry and type(entry.Callback) == "function" then
                    local selected = { names[idx] }
                    entry.Callback(selected, entry)
                end
            end
            item = FlixSec:AddDropdown({
                Name = tostring(o.Name or "Dropdown"),
                Flag = o.Flag,
                Options = names,
                Default = defaultName,
                Callback = onFire,
            })
            wrapper.Item = item
            function wrapper:SetValue(v)
                local name
                if type(v) == "table" then
                    if v[1] ~= nil then name = tostring(v[1]) end
                elseif type(v) == "string" or type(v) == "number" then
                    name = tostring(v)
                end
                if not name then return end
                local idx = table.find(names, name)
                if not idx then return end
                item:Set(names[idx], true)
            end
            function wrapper:SetVisible(v)
                pcall(function() item:SetVisible(v == true) end)
            end
            function wrapper:Refresh()
                pcall(function() item:Refresh() end)
            end
            W.Elements[#W.Elements + 1] = wrapper
            return wrapper
        end

        function sec:Textbox(o)
            o = type(o) == "table" and o or {}
            local cb = type(o.Callback) == "function" and o.Callback or nil
            local val = o.Value ~= nil and tostring(o.Value) or ""
            local wrapper = { Name = o.Name, Flag = o.Flag, Value = val, Kind = "Textbox" }
            local function onFire(v)
                v = tostring(v == nil and "" or v)
                wrapper.Value = v
                if cb then cb(v) end
            end
            local item = FlixSec:AddTextbox({
                Name = tostring(o.Name or "Textbox"),
                Flag = o.Flag,
                Default = val,
                Placeholder = tostring(o.Placeholder or "Input here"),
                Callback = onFire,
            })
            wrapper.Item = item
            function wrapper:SetValue(v)
                local s = tostring(v == nil and "" or v)
                item:Set(s)
                wrapper.Value = item:Get()
            end
            function wrapper:SetVisible(v)
                pcall(function() item:SetVisible(v == true) end)
            end
            function wrapper:Refresh()
                pcall(function() item:Refresh() end)
            end
            W.Elements[#W.Elements + 1] = wrapper
            return wrapper
        end

        function sec:Label(o)
            o = type(o) == "table" and o or { Text = tostring(o or "") }
            local wrapper = { Text = tostring(o.Text or o.Name or ""), Kind = "Label" }
            wrapper.Item = FlixSec:AddLabel({ Name = wrapper.Text })
            function wrapper:SetText(s)
                s = tostring(s == nil and "" or s)
                wrapper.Text = s
                if wrapper.Item then pcall(function() wrapper.Item:Set(s, true) end) end
            end
            return wrapper
        end

        function sec:Button(o)
            o = type(o) == "table" and o or {}
            local cb = type(o.Callback) == "function" and o.Callback or nil
            local wrapper = { Name = o.Name, Kind = "Button" }
            wrapper.Item = FlixSec:AddButton({
                Name = tostring(o.Name or "Button"),
                Callback = function()
                    if cb then cb() end
                end,
            })
            return wrapper
        end

        function sec:Divider(o)
            o = type(o) == "table" and o or {}
            local text = tostring(o.Text or "")
            local wrapper = { Text = text, Kind = "Divider" }
            wrapper.Item = FlixSec:AddLabel({ Name = text })
            function wrapper:SetText(s)
                s = tostring(s == nil and "" or s)
                wrapper.Text = s
                if wrapper.Item then pcall(function() wrapper.Item:Set(s, true) end) end
            end
            return wrapper
        end

        return sec
    end

    local function makeTab(W, FlixTab)
        local tab = { FlixTab = FlixTab, W = W, Name = FlixTab.name }
        function tab:Section(o)
            o = type(o) == "table" and o or {}
            local title = tostring(o.Name or "Section")
            local FlixSec = FlixTab:AddSection(title, o.Side)
            return makeSection(W, FlixSec, tab)
        end
        function tab:AddConfigSection(pfName, side)
            local sec = tab:Section({ Name = "Configs", Side = side or "Left" })
            setupConfigSection(tab, sec, pfName)
            return sec
        end
        setmetatable(tab, {
            __index = function(_, k) return FlixTab[k] end,
            __newindex = function(_, k, v) FlixTab[k] = v end,
        })
        return tab
    end

    local Bracket = { Name = "FischHub" }

    function Bracket:Window(opts)
        opts = type(opts) == "table" and opts or {}
        local FlixWindow = FlixLibrary:CreateWindow({
            Title = tostring(opts.Name or "FischHub"),
            Footer = tostring(opts.Footer or "Fisch"),
            Version = tostring(opts.Version or ""),
            ConfigFolder = CONFIG_FOLDER,
            -- RightShift is owned by the outer handler (works with TextBox focus).
            -- A non-KeyCode sentinel keeps the library's own keybind off (mouse
            -- buttons report KeyCode.Unknown, so that would match every click).
            Keybind = "__disabled__",
            KeybindList = opts.KeybindList == true,
            Anonymous = false,
        })
        FlixWindow.Flix = FlixWindow
        FlixWindow.FlixLib = FlixLibrary
        FlixWindow.Gui = FlixLibrary.Gui
        FlixWindow.Elements = {}
        FlixWindow.Flags = FlixLibrary.Flags
        FlixWindow.Accent = hsvToColor(opts.Color) or DEFAULT_ACCENT
        Bracket.FlixLib = FlixLibrary
        Bracket.Flix = FlixLibrary
        Bracket.Gui = FlixLibrary.Gui
        Bracket.ScreenAsset = FlixLibrary.Gui

        function FlixWindow:Tab(o)
            o = type(o) == "table" and o or {}
            local page = o.Page
            if not page then
                if not self.FlixPage then self.FlixPage = self:AddPage("FischHub", "home") end
                page = self.FlixPage
            end
            local ft = page:AddTab(tostring(o.Name or "Tab"))
            return makeTab(FlixWindow, ft)
        end
        function FlixWindow:SetColor(c)
            local col = hsvToColor(c)
            if not col then return end
            self.Accent = col
            local secondary = col:Lerp(Color3.fromRGB(255, 255, 255), 0.35)
            local dark = col:Lerp(Color3.fromRGB(0, 0, 0), 0.65)
            if FlixLibrary and FlixLibrary.Recolor then
                pcall(FlixLibrary.Recolor, FlixLibrary, col, secondary, dark)
            end
        end
        function FlixWindow:SetSize(sz)
            self.RequestedSize = sz
            local w = sz and sz.X and tonumber(sz.X.Offset) or 560
            local h = sz and sz.Y and tonumber(sz.Y.Offset) or 560
            if w <= 0 then w = 560 end
            if h <= 0 then h = 560 end
            self.SizeFactor = math.clamp(math.sqrt((w * h) / (560 * 560)), 0.4, 2.5)
            if self.Rescale then pcall(self.Rescale) end
        end
        function FlixWindow:SetPosition(pos)
            self.RequestedPosition = pos
            -- Flix root stays centered; old top-left coordinates were always a centered box.
        end
        function FlixWindow:Toggle(v)
            self:SetMenu(v == true)
        end
        function FlixWindow:Close()
            pcall(function() self:SetMenu(false) end)
        end
        return FlixWindow
    end

    function Bracket:Notification(o)
        o = type(o) == "table" and o or {}
        local title = tostring(o.Title or "Notification")
        local desc = tostring(o.Description or o.Text or "")
        local duration = tonumber(o.Duration) or 4
        pcall(function()
            local env = (getgenv and getgenv()) or _G
            local lib = env and env.FlixLibrary
            if not lib then lib = FlixLibrary end
            if lib and lib.Notify then
                lib:Notify({ Title = title, Text = desc, Duration = duration })
            end
        end)
    end

    function Bracket:TableToColor(Table)
        if type(Table) ~= "table" then return Table end
        return Color3.fromHSV(Table[1], Table[2], Table[3])
    end

    function Bracket:GetVisualStyle()
        return FlixLibrary:GetVisualStyle()
    end
    return Bracket
end


--==============================================================
-- Standalone watermark (menu widget driven by the extracted Settings tab)
--==============================================================
local MenuCfg = {
    watermark = {
        on = true, glow = true, speed = 1.6, opacity = 1,
        px = 0, py = 12,
        accent = Color3.fromRGB(156, 86, 255),
        secondary = Color3.fromRGB(214, 178, 255),
        title = "FischHub",
    },
}

local function uiParent()
    local gethuiFn = apiFn("gethui")
    if gethuiFn then
        local ok, h = pcall(gethuiFn)
        if ok and h then return h end
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    if pg then return pg end
    return nil
end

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

local watermark = (function()
    local TweenService = game:GetService("TweenService")
    local WIDTH, WIDE, HEIGHT = 176, 318, 32
    local gui, root, titleLbl, statusLbl, stroke, grad, dot = nil, nil, nil, nil, nil, nil, nil
    local conns = {}
    local built = false
    local hovered = false
    local lastSlow = 0
    local statusGetter = nil
    local sessionStart = os.clock()

    local function C() return MenuCfg.watermark end

    local function syncPosition()
        if not root then return end
        local w = C()
        local vp = 1920
        pcall(function() vp = gui.AbsoluteSize.X end)
        local lim = math.max(0, math.floor(vp / 2 - 90))
        w.px = clamp(tonumber(w.px) or 0, -lim, lim)
        w.py = clamp(tonumber(w.py) or 12, 4, 640)
        root.Position = UDim2.new(0.5, w.px, 0, w.py)
    end

    local function applyColors()
        if not built then return end
        local w = C()
        local accent = w.accent or Color3.fromRGB(156, 86, 255)
        local secondary = w.secondary or accent:Lerp(Color3.fromRGB(255, 255, 255), 0.35)
        pcall(function()
            grad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 13, 22)),
                ColorSequenceKeypoint.new(1, accent:Lerp(Color3.fromRGB(8, 8, 14), 0.55)),
            })
            stroke.Color = accent
            titleLbl.TextColor3 = Color3.fromRGB(240, 238, 250)
            statusLbl.TextColor3 = secondary
            dot.BackgroundColor3 = accent
            root.GroupTransparency = 1 - clamp(tonumber(w.opacity) or 1, 0.2, 1)
            stroke.Transparency = w.glow and 0.15 or 0.9
            stroke.Thickness = w.glow and 1.4 or 1
        end)
    end

    local function setWidth(width)
        if not root then return end
        pcall(function()
            TweenService:Create(root, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(width, HEIGHT),
            }):Play()
        end)
    end

    local function build()
        if built then return true end
        local parent = uiParent()
        if not parent then return false end
        local ok = pcall(function()
            gui = Instance.new("ScreenGui")
            gui.Name = "FischHubWatermark"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 2147482600
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            gui.Parent = parent
            protectGui(gui)

            root = Instance.new("CanvasGroup")
            root.Name = "Pill"
            root.AnchorPoint = Vector2.new(0.5, 0)
            root.Size = UDim2.fromOffset(WIDTH, HEIGHT)
            root.BackgroundTransparency = 1
            root.BorderSizePixel = 0
            root.Parent = gui

            local bg = Instance.new("Frame")
            bg.Name = "Bg"
            bg.AnchorPoint = Vector2.new(0.5, 0.5)
            bg.Position = UDim2.fromScale(0.5, 0.5)
            bg.Size = UDim2.fromScale(1, 1)
            bg.BackgroundColor3 = Color3.fromRGB(16, 14, 26)
            bg.BorderSizePixel = 0
            bg.Parent = root
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = bg
            grad = Instance.new("UIGradient")
            grad.Rotation = 0
            grad.Parent = bg
            stroke = Instance.new("UIStroke")
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Thickness = 1.2
            stroke.Parent = bg

            dot = Instance.new("Frame")
            dot.Name = "Dot"
            dot.Size = UDim2.fromOffset(8, 8)
            dot.Position = UDim2.new(0, 14, 0.5, -4)
            dot.BorderSizePixel = 0
            dot.Parent = bg
            local dotCorner = Instance.new("UICorner")
            dotCorner.CornerRadius = UDim.new(1, 0)
            dotCorner.Parent = dot

            titleLbl = Instance.new("TextLabel")
            titleLbl.Name = "Title"
            titleLbl.BackgroundTransparency = 1
            titleLbl.Position = UDim2.new(0, 28, 0, 0)
            titleLbl.Size = UDim2.new(0, 76, 1, 0)
            titleLbl.Text = tostring(C().title or "FischHub")
            titleLbl.Font = Enum.Font.GothamBold
            titleLbl.TextSize = 13
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.Parent = bg

            statusLbl = Instance.new("TextLabel")
            statusLbl.Name = "Status"
            statusLbl.BackgroundTransparency = 1
            statusLbl.Position = UDim2.new(0, 106, 0, 0)
            statusLbl.Size = UDim2.new(1, -118, 1, 0)
            statusLbl.Text = "idle"
            statusLbl.Font = Enum.Font.Gotham
            statusLbl.TextSize = 12
            statusLbl.TextXAlignment = Enum.TextXAlignment.Right
            statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
            statusLbl.Parent = bg

            local hit = Instance.new("Frame")
            hit.Name = "Hit"
            hit.BackgroundTransparency = 1
            hit.Size = UDim2.fromScale(1, 1)
            hit.Parent = bg

            local dragStart = nil
            table.insert(conns, hit.InputBegan:Connect(function(input)
                if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
                local pos = input.Position
                local origin = Vector2.new(root.Position.X.Offset, root.Position.Y.Offset)
                dragStart = { pos = pos, origin = origin }
                local conn
                conn = input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        dragStart = nil
                        if conn then conn:Disconnect() end
                        return
                    end
                    if not dragStart then return end
                    local d = input.Position - dragStart.pos
                    if d.Magnitude > 3 then
                        C().px = dragStart.origin.X + d.X
                        C().py = dragStart.origin.Y + d.Y
                        syncPosition()
                    end
                end)
                table.insert(conns, conn)
            end))
            table.insert(conns, hit.MouseEnter:Connect(function()
                hovered = true
                setWidth(WIDE)
            end))
            table.insert(conns, hit.MouseLeave:Connect(function()
                hovered = false
                setWidth(WIDTH)
            end))
        end)
        if not ok then
            if gui then pcall(function() gui:Destroy() end) end
            gui, root, built = nil, nil, false
            return false
        end
        built = true
        syncPosition()
        applyColors()
        return true
    end

    local function update(now)
        if not built then return end
        local w = C()
        root.Visible = w.on == true
        if not w.on then return end
        local speed = clamp(tonumber(w.speed) or 1.6, 0, 4)
        if w.glow and speed > 0 then
            local pulse = 0.5 + 0.5 * math.sin(now * speed * 1.7)
            pcall(function() stroke.Transparency = 0.12 + pulse * 0.42 end)
        end
        if now - lastSlow >= 0.5 then
            lastSlow = now
            local text = "idle"
            if type(statusGetter) == "function" then
                local ok, snap = pcall(statusGetter)
                if ok and type(snap) == "table" then
                    local bits = {}
                    if snap.master then bits[#bits + 1] = "ON" else bits[#bits + 1] = "off" end
                    if snap.status and snap.status ~= "" then bits[#bits + 1] = tostring(snap.status) end
                    if snap.note and snap.note ~= "" then bits[#bits + 1] = tostring(snap.note) end
                    text = table.concat(bits, " · ")
                end
            end
            local sec = math.max(0, math.floor(now - sessionStart))
            statusLbl.Text = string.format("%s · %02d:%02d", text, math.floor(sec / 60), sec % 60)
        end
    end

    local function setAccent(accent, secondary)
        local w = C()
        if typeof(accent) == "Color3" then
            w.accent = accent
            w.secondary = typeof(secondary) == "Color3" and secondary or accent:Lerp(Color3.fromRGB(255, 255, 255), 0.35)
        end
        applyColors()
    end

    local function destroy()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        table.clear(conns)
        if gui then pcall(function() gui:Destroy() end) end
        gui, root, titleLbl, statusLbl, stroke, grad, dot = nil, nil, nil, nil, nil, nil, nil
        built = false
    end

    return {
        build = build, update = update, destroy = destroy,
        setAccent = setAccent, applyColors = applyColors, syncPosition = syncPosition,
        setStatusGetter = function(fn) statusGetter = fn end,
        isBuilt = function() return built end,
    }
end)()

--==============================================================
-- Fisch feature engine
-- Synthetic-testable: everything Roblox-specific arrives through `deps`.
--==============================================================
local AvatarMenuStyle = { accent = Color3.fromRGB(255, 156, 189) }
local buildFischAvatarEditor = function()
    local basePlayers = game:GetService("Players")
    local baseLP = basePlayers.LocalPlayer
    local baseRun = game:GetService("RunService")
    local baseInput = game:GetService("UserInputService")
    local baseHttp = game:GetService("HttpService")
    local baseAvatar = game:GetService("AvatarEditorService")
    local Players = basePlayers
    local LP = baseLP
    local RunService = baseRun
    local UserInputService = baseInput
    local HttpService = baseHttp
    local Avatar = baseAvatar

    --================ catalog helpers ================
local CATALOG_HOSTS = {
    "https://catalog.roblox.com",
}

local CATEGORIES = {
    {
        key = "all_clothes",
        label = "All clothing",
        cat = 3,
        types = {
            "TShirt", "Shirt", "Pants",
            "TShirtAccessory", "ShirtAccessory", "PantsAccessory",
            "JacketAccessory", "SweaterAccessory", "ShortsAccessory",
            "LeftShoeAccessory", "RightShoeAccessory", "DressSkirtAccessory",
        },
    },
    { key = "tshirts", label = "T-shirts", cat = 3, sub = 55, types = { "TShirt" } },
    { key = "shirts", label = "Shirts", cat = 3, sub = 56, types = { "Shirt" } },
    { key = "pants", label = "Pants", cat = 3, sub = 57, types = { "Pants" } },
    { key = "layer_tshirt", label = "Layer: T-shirt", cat = 3, sub = 58, types = { "TShirtAccessory" } },
    { key = "layer_shirt", label = "Layer: shirt", cat = 3, sub = 59, types = { "ShirtAccessory" } },
    { key = "layer_pants", label = "Layer: pants", cat = 3, sub = 60, types = { "PantsAccessory" } },
    { key = "jackets", label = "Jackets / sweaters", cat = 3, sub = 61, types = { "JacketAccessory", "SweaterAccessory" } },
    { key = "shorts", label = "Shorts", cat = 3, sub = 63, types = { "ShortsAccessory" } },
    { key = "shoes", label = "Shoes", cat = 3, sub = 64, types = { "LeftShoeAccessory", "RightShoeAccessory" } },
    { key = "dress", label = "Dresses / skirts", cat = 3, sub = 65, types = { "DressSkirtAccessory" } },
    {
        key = "all_acc",
        label = "All accessories",
        cat = 11,
        types = {
            "Hat", "HairAccessory", "FaceAccessory", "NeckAccessory",
            "ShoulderAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
        },
    },
    { key = "head", label = "Head / hair", cat = 11, sub = 54, types = { "Hat", "HairAccessory" } },
    { key = "face", label = "Face / masks", cat = 11, sub = 21, types = { "FaceAccessory" } },
    { key = "neck", label = "Neck", cat = 11, sub = 22, types = { "NeckAccessory" } },
    { key = "shoulder", label = "Shoulders / arms", cat = 11, sub = 23, types = { "ShoulderAccessory" } },
    { key = "front", label = "Front", cat = 11, sub = 24, types = { "FrontAccessory" } },
    { key = "back", label = "Back", cat = 11, sub = 25, types = { "BackAccessory" } },
    { key = "waist", label = "Waist", cat = 11, sub = 26, types = { "WaistAccessory" } },
    { key = "current", label = "Worn now", types = {} },
}

local SORTS = {
    { label = "Popular", value = 2, enum = "Bestselling" },
    { label = "New", value = 3, enum = "RecentlyCreated" },
    { label = "Relevance", value = 0, enum = "Relevance" },
    { label = "Cheap", value = 4, enum = "PriceLowToHigh" },
    { label = "Expensive", value = 5, enum = "PriceHighToLow" },
}

local ASSET_KIND = {
    [2] = "T-shirt",
    [8] = "Hat",
    [11] = "Shirt",
    [12] = "Pants",
    [41] = "Hair",
    [42] = "Face",
    [43] = "Neck",
    [44] = "Shoulders / arms",
    [45] = "Front",
    [46] = "Back",
    [47] = "Waist",
    [64] = "Layered T-shirt",
    [65] = "Layered shirt",
    [66] = "Layered pants",
    [67] = "Jacket",
    [68] = "Sweater",
    [69] = "Shorts",
    [70] = "Left shoe",
    [71] = "Right shoe",
    [72] = "Dress / skirt",
}

local ASSET_TYPE_LABEL = {
    TShirt = "T-shirt",
    Shirt = "Shirt",
    Pants = "Pants",
    JacketAccessory = "Jacket",
    SweaterAccessory = "Sweater",
    ShortsAccessory = "Shorts",
    TShirtAccessory = "Layered T-shirt",
    ShirtAccessory = "Layered shirt",
    PantsAccessory = "Layered pants",
    LeftShoeAccessory = "Shoes",
    RightShoeAccessory = "Shoes",
    DressSkirtAccessory = "Dress / skirt",
    Hat = "Hat",
    HairAccessory = "Hair",
    FaceAccessory = "Face",
    NeckAccessory = "Neck",
    ShoulderAccessory = "Shoulders / arms",
    FrontAccessory = "Front",
    BackAccessory = "Back",
    WaistAccessory = "Waist",
    EyebrowAccessory = "Eyebrows",
    EyelashAccessory = "Eyelashes",
    Head = "Head",
    Face = "Face",
    DynamicHead = "Head",
}

local function trim(s)
    s = tostring(s or "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function urlEncode(s)
    return (tostring(s):gsub("[^%w%-%_%.~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

local catalogRetryAt = 0
local function httpGet(url)
    if os.clock() < catalogRetryAt then return nil, "Catalog HTTP paused" end
    local attempts = {}
    local function try(name, fn)
        if os.clock() < catalogRetryAt then return nil end
        local ok, body, code = pcall(fn)
        if tonumber(code) == 403 or tonumber(code) == 429 then
            catalogRetryAt = os.clock() + 30
        end
        if ok and type(body) == "string" and #body > 0 then
            body = body:gsub("^\239\187\191", ""):gsub("^%s+", "")
            if (not code or tonumber(code) == 200) and (body:sub(1, 1) == "{" or body:sub(1, 1) == "[") then
                return body
            end
        end
        attempts[#attempts + 1] = name .. ":" .. tostring(code or (not ok and body) or "invalid response"):sub(1, 90)
        return nil
    end

    if type(request) == "function" then
        local body = try("request", function()
            local r = request({
                Url = url,
                Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36",
                    ["Accept"] = "application/json",
                },
            })
            if r then return r.Body, r.StatusCode end
            return nil, 0
        end)
        if body then return body end
    end
    if type(http_request) == "function" then
        local body = try("http_request", function()
            local r = http_request({
                Url = url,
                Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36",
                    ["Accept"] = "application/json",
                },
            })
            if r then return r.Body, r.StatusCode end
            return nil, 0
        end)
        if body then return body end
    end
    if type(syn) == "table" and type(syn.request) == "function" then
        local body = try("syn.request", function()
            local r = syn.request({
                Url = url,
                Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36",
                    ["Accept"] = "application/json",
                },
            })
            if r then return r.Body, r.StatusCode end
            return nil, 0
        end)
        if body then return body end
    end
    do
        local body = try("game.HttpGet", function()
            return game:HttpGet(url, true)
        end)
        if body then return body end
    end
    do
        local body = try("game.HttpGetAsync", function()
            return game:HttpGetAsync(url)
        end)
        if body then return body end
    end
    local body = try("HttpService", function()
        return HttpService:GetAsync(url)
    end)
    if body then return body end
    return nil, table.concat(attempts, "; ")
end

local function catalogRequest(category, sortValue, keyword, cursor)
    local params = {
        "Category=" .. tostring(category.cat or 3),
        "Limit=30",
        "SortType=" .. tostring(sortValue or 2),
    }
    if category.sub then
        params[#params + 1] = "Subcategory=" .. tostring(category.sub)
    end
    if keyword and keyword ~= "" then
        params[#params + 1] = "Keyword=" .. urlEncode(keyword)
    end
    if cursor and cursor ~= "" then
        params[#params + 1] = "Cursor=" .. urlEncode(cursor)
    end
    local qs = table.concat(params, "&")
    local lastErr
    for _, host in ipairs(CATALOG_HOSTS) do
        local body, err = httpGet(host .. "/v1/search/items/details?" .. qs)
        if body then
            local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
            if ok and type(data) == "table" and type(data.data) == "table" then
                local items = {}
                for _, raw in ipairs(data.data) do
                    if type(raw) == "table" and raw.id and (raw.itemType == nil or raw.itemType == "Asset") then
                        local id = type(raw.id) == "number" and string.format("%.0f", raw.id) or tostring(raw.id)
                        local price = tonumber(raw.price or raw.lowestPrice)
                        items[#items + 1] = {
                            id = id,
                            name = tostring(raw.name or ("Asset #" .. id)),
                            price = price,
                            assetType = tonumber(raw.assetType),
                            creator = tostring(raw.creatorName or ""),
                            offSale = type(raw.itemStatus) == "table" and table.find(raw.itemStatus, "Off Sale") ~= nil,
                        }
                    end
                end
                return {
                    items = items,
                    nextCursor = type(data.nextPageCursor) == "string" and data.nextPageCursor ~= "" and data.nextPageCursor or nil,
                    keyword = data.keyword,
                }
            end
            lastErr = ok and type(data) == "table" and data.errors and data.errors[1] and data.errors[1].message or "Invalid catalog response"
        else
            lastErr = err
        end
    end
    return nil, lastErr or "network error"
end

local SORT_ENUM = {
    [0] = "Relevance",
    [2] = "Bestselling",
    [3] = "RecentlyCreated",
    [4] = "PriceLowToHigh",
    [5] = "PriceHighToLow",
}

local function assetTypeName(value)
    if typeof(value) == "EnumItem" then
        return value.Name
    end
    if type(value) == "string" and not tonumber(value) then
        return value
    end
    local num = tonumber(value)
    if num then
        for _, item in ipairs(Enum.AvatarAssetType:GetEnumItems()) do
            if item.Value == num then
                return item.Name
            end
        end
    end
    return nil
end

local function mapEditorItem(raw)
    if type(raw) ~= "table" then return nil end
    if raw.ItemType == "Bundle" or raw.ItemType == Enum.AvatarItemType.Bundle then return nil end
    local id = raw.Id or raw.AssetId
    if not id then return nil end
    local idStr = type(id) == "number" and string.format("%.0f", id) or tostring(id):match("%d+")
    if not idStr then return nil end
    local at = raw.AssetType
    local assetType = nil
    if typeof(at) == "EnumItem" then
        assetType = at.Value
    elseif type(at) == "number" then
        assetType = at
    elseif type(at) == "string" then
        local n = tonumber(at)
        if n then
            assetType = n
        else
            for _, item in ipairs(Enum.AvatarAssetType:GetEnumItems()) do
                if item.Name == at then
                    assetType = item.Value
                    break
                end
            end
        end
    end
    local price = tonumber(raw.Price or raw.LowestPrice or raw.LowPrice or raw.PriceInRobux)
    return {
        id = idStr,
        name = tostring(raw.Name or ("Asset #" .. idStr)),
        assetType = assetType,
        price = price,
        creator = tostring(raw.CreatorName or ""),
        direct = false,
    }
end

local function pagesFinished(pages)
    local ok, finished = pcall(function() return pages.IsFinished end)
    return not ok or finished ~= false
end

local function editorPageItems(pages)
    if pages == Avatar or not pages then return nil, "Expected CatalogPages" end
    local list = {}
    local ok, page = pcall(function() return pages:GetCurrentPage() end)
    if not ok then return nil, tostring(page) end
    if type(page) ~= "table" then return nil, "Invalid catalog page" end
    for _, raw in ipairs(page) do
        local item = mapEditorItem(raw)
        if item then list[#list + 1] = item end
    end
    if #page > 0 and #list == 0 then return nil, "No readable assets in page" end
    return list
end

local function editorSearch(category, sortValue, keyword, legacy)
    local ok, result = pcall(function()
        local params = CatalogSearchParams.new()
        params.SearchKeyword = keyword
        params.IncludeOffSale = true
        params.Limit = 30
        local assetTypes = {}
        for _, name in ipairs(category.types or {}) do
            local valid, assetType = pcall(function()
                return Enum.AvatarAssetType[name]
            end)
            if valid and assetType then
                table.insert(assetTypes, assetType)
            end
        end
        if #assetTypes > 0 then
            params.AssetTypes = assetTypes
        end
        local sortName = SORT_ENUM[sortValue or 2]
        if sortName then
            pcall(function()
                params.SortType = Enum.CatalogSortType[sortName]
            end)
        end
        if legacy then return Avatar:SearchCatalog(params) end
        return Avatar:SearchCatalogAsync(params)
    end)
    if not ok then return nil, tostring(result) end
    if result == Avatar or not result then return nil, "Invalid page from AvatarEditorService" end
    local list, err = editorPageItems(result)
    if not list then return nil, err end
    return result, nil, list
end

-- Local item metadata keeps the picker usable during catalog outages.
local catalogSeed = {
    {"7192553841", 67, "Zip Hoodie - Black", 0, "black hoodie"},
    {"6984763785", 66, "Casual Sweats - Black", 0, "black"},
    {"9240757332", 68, "Knit Sweater - Black", 0, "black"},
    {"9120251003", 66, "Wetsuit Pants - Black", 0, "black pants"},
    {"9240752338", 65, "Tie-Front Top - White", 0, "white"},
    {"7192664790", 66, "Casual Sweats - Gray", 0},
    {"8648380153", 67, "Trench Coat - White", 0, "white"},
    {"9240776381", 72, "Long Ruffle Skirt - White", 0, "skirt white"},
    {"7178736794", 64, "Roblox T-Shirt - Black", 0, "black shirt"},
    {"6984769289", 68, "Knit Sweater - Beige", 0},
    {"7192549218", 67, "Leather Jacket - Black", 0, "black jacket"},
    {"9120031517", 64, "Baseball Long Sleeve - B&W", 0},
    {"8516609675", 67, "Denim Jacket - Light Wash", 0, "jacket"},
    {"6984740059", 66, "Cargo Pants - Brown", 0, "pants"},
    {"8516620262", 67, "Hooded Jacket - Gray", 0, "jacket"},
    {"7192681239", 66, "Textured Leather Pants - White", 0, "pants white"},
    {"9112474888", 64, "Basic T-Shirt - Gray", 0, "shirt"},
    {"8516612751", 67, "Denim Jacket - White", 0, "jacket white"},
    {"8648389231", 67, "Zip Hoodie - Teal", 0, "hoodie"},
    {"9174391966", 69, "Bermuda Shorts - Black", 0, "black"},
    {"7178740556", 64, "Baseball Long Sleeve - Red", 0},
    {"7192685245", 69, "Floral Swim Trunks - Blue", 0},
    {"9240758221", 68, "Knit Sweater - Gray", 0},
    {"8721985925", 66, "Motorcycle Pants - Brown", 0, "pants"},
    {"7178737816", 64, "Roblox T-Shirt - White", 0, "shirt white"},
    {"6984765766", 67, "Zip Hoodie - Orange", 0, "hoodie"},
    {"9119670803", 64, "Striped T-Shirt - Black", 0, "black shirt"},
    {"7192546798", 67, "Collared Leather Jacket - White", 0, "jacket white"},
    {"8648397446", 67, "Parka - Brown", 0},
    {"9112483644", 64, "Striped T-Shirt - White", 0, "shirt white"},
    {"9274635732", 69, "Floral Swim Trunks - White", 0, "white"},
    {"8516638468", 67, "Business Coat - Gray", 0},
    {"8516648620", 67, "Business Coat - Striped Gray", 0},
    {"8516655378", 67, "Business Coat - Salmon", 0},
    {"6984767443", 67, "Leather Jacket - Brown", 0, "jacket"},
    {"7192547628", 67, "Collared Leather Jacket - Brown", 0, "jacket"},
    {"135140990251255", 64, "Roblox Learn Jadore Tanktop", 0},
    {"11360863184", 67, "Knitted Arm Warmers Very White", 70, "white"},
    {"10789914680", 67, "Black Oversized Warmers", 70},
    {"10713761236", 67, "Knitted Arm Warmers White", 70},
    {"12954546076", 66, "🏆 Squirrel Suit 🏆", 120},
    {"10789933479", 67, "White Oversized Warmers", 70},
    {"10713780551", 67, "Knitted Arm Warmers Pink", 70},
    {"9122110415", 67, "Off-Shoulder Jacket White", 70, "jacket"},
    {"14915193711", 67, "Knitted Arm Warmers Very Black", 70},
    {"9059176760", 67, "Off-Shoulder Jacket Pink", 70, "jacket"},
    {"9448504499", 68, "Oversized Knitted Rock Band Sweater Black", 75},
    {"9239689111", 67, "Black Bandages", 85},
    {"9179890366", 66, "Utility Pants Black", 75, "pants"},
    {"11856084059", 66, "Y2K Fuzzy White Boots", 75},
    {"10713798995", 67, "Knitted Arm Warmers Black", 70},
    {"12399304406", 66, "Left Leg Spikes | Black", 75},
    {"10713770556", 67, "Knitted Arm Warmers Beige", 70},
    {"1376925", 2, "penguin hoodie", 0, "hoodie"},
    {"1719488", 2, "Scatman Johns Vest", 0},
    {"1351714", 2, "blinggg", 0},
    {"1649722", 2, "Black/Yellow Smiley!", 0, "black"},
    {"1627363", 2, "wool hood So cute X3 FREEEE!", 0, "cute"},
    {"1000003", 2, "Smiley Flower", 0},
    {"1260428", 2, "Guitar Hero 2 Logo", 0},
    {"1683887", 2, "LOL Wut", 0},
    {"1377799", 2, "Film Negative Feather of Future Indians", 0},
    {"1036727", 2, "Erik Is My Hero", 0},
    {"1755962", 2, "c", 0},
    {"1591061", 2, "Cute Wolf", 0, "cute"},
    {"1487756", 2, "hong kong", 0},
    {"17578965036", 2, "The Classic VIP", 0},
    {"1431511", 2, "ninja shirt", 0, "shirt"},
    {"1659734", 2, "FlyingCat[1]", 5},
    {"1447844", 2, "i like pie", 0},
    {"1639361", 2, "Cyber Suit30", 0, "cyber"},
    {"1485056", 2, "Dark Super Sonic", 0},
    {"1659713", 2, "Sonic nop", 5},
    {"1755956", 2, "b", 0},
    {"1751311", 2, "Crystal Skeleton", 0},
    {"1621982", 2, "Yellow Dragon of the Western Winds", 0},
    {"1762717", 2, "Anime Akatsuki Uniform", 0, "anime"},
    {"1662730", 2, "Carl1", 0},
    {"1475939", 2, "Noob shirt", 0, "shirt"},
    {"1573748", 2, "O RLY? Shirt", 0, "shirt"},
    {"1683028", 2, "Mummy Shirt", 0, "shirt"},
    {"1705783", 2, "Halloween Tails", 0},
    {"1739292", 2, "pizza shirt*transparent*+free", 0, "shirt"},
    {"607785314", 11, "ROBLOX Jacket", 0, "jacket"},
    {"398633584", 11, "Denim Jacket with White Hoodie", 0, "hoodie jacket white"},
    {"3670737444", 11, "Roblox Shirt - Simple Pattern", 0, "shirt"},
    {"398635081", 11, "Blue Plaid Shirt", 0, "shirt"},
    {"398634295", 11, "Pastel Starburst Top with Gray Jacket", 0, "jacket"},
    {"144076358", 11, "Blue and Black Motorcycle Shirt", 0, "black shirt"},
    {"382538059", 11, "Green Jersey", 0},
    {"4047884939", 11, "My Favorite Pizza Shirt", 0, "shirt"},
    {"4047886060", 11, "Purple and Teal Top", 0},
    {"4047884046", 11, "Guitar Tee with Black Jacket", 0, "black jacket"},
    {"144076436", 11, "Grey Striped Shirt with Denim Jacket", 0, "jacket shirt"},
    {"382538295", 11, "Guitar Tee with Black Jacket", 0, "black jacket"},
    {"382537085", 11, "I <3 Pizza Shirt", 0, "shirt"},
    {"382537702", 11, "Teal Shirt", 0, "shirt"},
    {"6554200369", 11, "Grey Suit w/ Black Vest [+]", 5},
    {"6876555875", 11, "y2k aesthetic girl vintage trendy soft gray cute", 5, "aesthetic cute y2k"},
    {"7020213212", 11, "gyaru vamp gothic swag kawaii soft fairy y2k emo", 5, "emo kawaii y2k"},
    {"6768438209", 11, "y2k vamp emo vintage baddie cute yay aesthetic", 5, "aesthetic cute emo y2k"},
    {"12142438478", 11, "suit", 5},
    {"5134719820", 11, "Black flannel aesthetic y2k soft trendy emo vamp", 5, "aesthetic emo y2k"},
    {"7021249548", 11, "Black and White Hoodie Champion Sweater 99% OFF", 571, "hoodie white"},
    {"3737269621", 11, "white wrap tank", 5, "white"},
    {"6553589977", 11, "White Suit w/ Black Vest [+]", 5, "white"},
    {"6170187890", 11, "y2k vamp girl vintage aesthetic emo cyber cute ok", 5, "aesthetic cute cyber emo y2k"},
    {"78689422308727", 11, "Zompe ☠️", 5},
    {"6748392322", 11, "Baddie Tattoo Tank y2k aesthetic halloween preppy", 5, "aesthetic y2k"},
    {"6862266654", 11, "cottage core fairy vintage plaid sweater soft tan", 5},
    {"6468534886", 11, "emo grunge y2k vamp baddie swag black vamp vday", 5, "emo grunge y2k"},
    {"8494133819", 11, "Spiderman 🕷️", 5},
    {"18873871147", 11, "𝕮𝕲 🤍 y2k white harley racer punk cyber crop top", 5, "cyber white y2k"},
    {"125157548394108", 11, "ROCKSTAR Hoodie (Black)", 5, "hoodie"},
    {"6905879940", 11, "kawaii y2k vintage sweater sage green cottage", 5, "kawaii y2k"},
    {"98948415124436", 11, "vkei", 5},
    {"6748325601", 11, "christmas snow cute White corset lace cottage core", 5, "cute"},
    {"11469196099", 11, "Grey Knitted Sweater w/Chain Emo Vintage Y2k Goth", 5, "emo goth y2k"},
    {"6492207261", 11, "✅ cute y2k pink star cargos da hood envy cyber", 5, "cute cyber y2k"},
    {"6959669630", 11, "brown cottage core vintage preppy beige cute tan", 5, "cute"},
    {"12254851653", 11, "My Little Pony ✨🦄", 7},
    {"16805307499", 11, "y2k goth girl skater evade emo", 5, "emo goth"},
    {"124604403583635", 11, "black white polka dot lace corset sleeves y2k grey", 5},
    {"14170222665", 11, "cyber y2k vamp emo white long sleeve", 5, "cyber emo"},
    {"5748563757", 11, "y2k girl cute black vamp emo vintage cyber baddie", 5, "cute cyber emo"},
    {"10323632497", 11, "[👑KING👑] GOLD shirt", 5, "shirt"},
    {"12056153845", 11, "red y2k", 5},
    {"8342289655", 11, "y2k vamp cyber doll emo baddie goth ugh gyaru yay", 7, "cyber emo goth"},
    {"10752453625", 11, "grey and black striped sweater with rips", 7},
    {"71846498926163", 11, "Black emo shirt with chains and tattoos", 5, "emo"},
    {"13431622406", 11, "white tee", 5},
    {"100251058781132", 11, "Coquette", 5},
    {"8417043268", 11, "NBA Black n White Kobe Bryant Jersey Hoodie Shirt", 5, "hoodie"},
    {"13707005008", 11, "tech fleece", 5},
    {"87680114525579", 11, "ROCKSTAR Hoodie (Black)", 5, "hoodie"},
    {"15630817253", 11, "white baggy long sleeve tee matching set (m)", 16},
    {"8897094086", 11, "💠Blue Fade Hoodie Frost y2k Ocean Aqua stripes", 5, "hoodie"},
    {"6382431722", 11, "✅ black y2k cross cyber tank da hood emo stripe", 5, "cyber emo"},
    {"9580459045", 11, "Emo", 5, "emo"},
    {"11939149226", 11, "vamp", 5},
    {"121290662034472", 11, "Pinstripe Mafia Woman Vest Suit [+]", 5},
    {"8108996222", 11, "疤痕", 5},
    {"6808801205", 11, "Black Batman Shirt", 5},
    {"398633812", 12, "Black Jeans with White Shoes", 0, "black jeans shoes white"},
    {"398634487", 12, "Beautiful You Jeans", 0, "jeans"},
    {"398635338", 12, "Ripped Skater Pants", 0, "pants"},
    {"144076760", 12, "Dark Green Jeans", 0, "jeans"},
    {"382538503", 12, "Black Jeans with Sneakers", 0, "black jeans"},
    {"382537950", 12, "Jean Shorts with White Shoes", 0, "jeans shoes white"},
    {"382537569", 12, "Black Jeans", 0, "black jeans"},
    {"382537806", 12, "Jean Shorts", 0, "jeans"},
    {"129459077", 12, "Black Slacks", 5, "black"},
    {"129458426", 12, "Jeans", 5, "jeans"},
    {"5197702014", 12, "Cute ripped Jeans Y2k aesthetic vintage girl ok", 5, "aesthetic cute jeans y2k"},
    {"7581780596", 12, "vamp emo cyber y2k streetwear grim rock evade vkei", 10, "cyber emo y2k"},
    {"7001843110", 12, "Butterfly ripped pants 98% OFF", 571, "pants"},
    {"6709744935", 12, "Jeans cute vintage aesthetic cheap emo y2k goth", 5, "aesthetic cute emo goth jeans y2k"},
    {"7191535915", 12, "Y2k Emo Chain Pants Vamp vintage Aesthetic 80% OFF", 5, "aesthetic emo pants y2k"},
    {"12598481285", 12, "cargo pants grey black star", 5, "pants"},
    {"5246950670", 12, "[ORIG] skirt + convers boots envy y2k vamp emo", 5, "emo skirt y2k"},
    {"10546832797", 12, "Heart Boxers", 5},
    {"6555794614", 12, "White Suit 'n' Black Vest [-]", 5, "white"},
    {"7189083561", 12, "all black pants", 8, "pants"},
    {"6960786140", 12, "grey pjs plaid emo y2k vamp grunge goth dh cyber", 7, "cyber emo goth grunge y2k"},
    {"8828281142", 12, "cute denim shorts jeans aesthetic summer preppy", 5, "aesthetic cute jeans"},
    {"4737347763", 12, "black aesthetic goth y2k emo vamp ripped pants", 5, "aesthetic emo goth pants y2k"},
    {"16092670534", 12, "black and white pajamas", 5, "white"},
    {"15439306507", 12, "spiderman red fit da hood vkei", 5},
    {"6111376717", 12, "y2k black jeans ripped aesthetic vintage preppy", 5, "aesthetic jeans y2k"},
    {"18105944281", 12, "cutecore black bow leg warmers skirt emo goth y2k", 5, "emo goth skirt y2k"},
    {"7220612603", 12, "Black Silk Mini Dress necklace jeans y2k goth", 5, "dress goth jeans y2k"},
    {"4628693536", 12, "nelk boys x champion black joggers", 5},
    {"7085619259", 12, "y2k ok swag yay emo cyber grunge vamp aesthetic", 5, "aesthetic cyber emo grunge y2k"},
    {"15491580408", 12, "grey y2k star da hood jeans emo cute streetwear", 5, "cute emo jeans y2k"},
    {"16368919769", 12, "true religion", 5},
    {"6559275186", 12, "✅ cute white tank top blue ripped preppy y2k jeans", 5, "cute jeans white y2k"},
    {"10011797171", 12, "ripped jeans y2k piercings low rise vkei tat vamp", 5, "jeans y2k"},
    {"1174596088", 12, "💎Ripped Black Jeans w/ MU White Sneakers💎", 5, "jeans white"},
    {"13548452231", 12, "black hello kitty [-]", 5},
    {"117436666145142", 12, "White pants", 5, "pants white"},
    {"6712040000", 12, "baddie y2k black dh shorts emo aesthetic tattoo", 5, "aesthetic emo y2k"},
    {"8566962617", 12, "🌌Blue Flaming Fire Pants🌌", 5, "pants"},
    {"7217204058", 12, "vamp Y2k goth grey shorts ripped aesthetic trendy", 5, "aesthetic goth y2k"},
    {"8565793393", 12, "🐾 Cat Girl Maid outfit dress [-]", 5, "dress"},
    {"15439791458", 12, "y2k white star da hood jeans outfit vkei", 5, "jeans y2k"},
    {"91321960147976", 12, "black pant", 5, "pants"},
    {"74827642361405", 12, "vkei", 5},
    {"6885458963", 12, "christmas y2k cottage core green sage vintage", 5, "y2k"},
    {"14876830197", 12, "Mandraka baddie moe emo y2k", 7, "emo"},
    {"14760581933", 12, "black y2k cyber star jeans dahood cross rot envy", 5, "cyber jeans"},
    {"14782027873", 12, "Brown Fur Barbie Outdoor Winter Ushanka Russian", 5},
    {"12719043468", 12, "Black", 5},
    {"6296904294", 12, "preppy cottage core vintage plaid dress w socks", 5, "dress"},
    {"6861707146", 12, "✅ grey y2k star da hood emo jeans black cute", 5, "cute emo jeans"},
    {"6366077720", 12, "y2k grunge swag punk cyber streetwear vamp emo ok", 5, "cyber emo grunge"},
    {"14474850302", 12, "pink star y2k cyber jeans emo da hood cross barbie", 5, "cyber emo jeans"},
    {"10323666547", 12, "[👑KING👑] GOLD pants", 5, "pants"},
    {"6715096113", 12, "white crop top with jeans", 5, "jeans"},
    {"11164834217", 12, "winter white leg warmers core xmas santa preppy", 5},
    {"78744557958332", 12, "ugg shorts", 5},
    {"12380638156", 12, "cargo pants grey black", 5, "pants"},
    {"11023189766", 12, "vamp twilight goth y2k swan witch emo envy vkei", 5, "emo goth"},
    {"14627209808", 12, "White Christmas Y2k Aesthetic Shorts 90% OFF", 5, "aesthetic"},
    {"9239653059", 67, "Anime Arm Bandages", 85},
    {"16300856317", 67, "El Gato Cat", 120},
    {"10954568687", 67, "Black Fingerless Gloves", 65},
    {"9039685192", 67, "Cool White Vest", 65},
    {"607702162", 8, "Roblox Baseball Cap", 0},
    {"617605556", 8, "Medieval Hood of Mystery", 0},
    {"417457461", 8, "ROBLOX 'R' Baseball Cap", 0},
    {"4819740796", 8, "Robox", 0},
    {"607700713", 8, "Roblox Logo Visor", 0},
    {"376527115", 43, "Jade Necklace with Shell Pendant", 0},
    {"2646473721", 8, "Roblox Visor", 0},
    {"376527500", 42, "Orange Shades", 0},
    {"1772336109", 8, "Down to Earth Hair", 0, "hair"},
    {"18112476810", 43, "User Ads Backstage Pass", 0},
    {"48474313", 8, "Red Roblox Cap", 0},
    {"18112503797", 43, "Living Art: User Ads", 0},
    {"3403874988", 8, "The Encierro Cap", 0},
    {"376526673", 42, "Stylish Aviators", 0},
    {"4047554959", 8, "International Fedora - Brazil", 0},
    {"3033910400", 8, "International Fedora - Germany", 0},
    {"3438342658", 8, "International Fedora - Argentina", 0},
    {"4391384843", 8, "International Fedora - Russia", 0},
    {"3033908130", 8, "International Fedora - France", 0},
    {"4094878701", 8, "International Fedora - Mexico", 0},
    {"3992084515", 8, "International Fedora - Vietnam", 0},
    {"3409612660", 8, "International Fedora - USA", 0},
    {"3822880197", 8, "International Fedora - Ukraine", 0},
    {"3940375351", 8, "International Fedora - Philippines", 0},
    {"3656493304", 8, "International Fedora - South Korea", 0},
    {"119934643965525", 44, "Starwisp", 0},
    {"3662265036", 8, "International Fedora - Indonesia", 0},
    {"3398308134", 8, "International Fedora - Canada", 0},
    {"4381707497", 8, "International Fedora - Turkey", 0},
    {"4489239608", 8, "International Fedora - United Kingdom", 0},
    {"3443038622", 8, "International Fedora - Peru", 0},
    {"4324158403", 8, "International Fedora - Japan", 0},
    {"3499972183", 8, "International Fedora - Colombia", 0},
    {"4246228452", 8, "International Fedora - Spain", 0},
    {"4154538250", 8, "International Fedora - Chile", 0},
    {"4584042059", 8, "International Fedora - Netherlands", 0},
    {"4584029953", 8, "International Fedora - Poland", 0},
    {"4645404679", 8, "International Fedora - Thailand", 0},
    {"4645400486", 8, "International Fedora - Australia", 0},
    {"4622081834", 8, "International Fedora - China", 0},
    {"73806172412277", 8, "Roblox Learn Plumera Crown", 0},
    {"107016726530712", 43, "Roblox Learn Heart Necklace", 0},
    {"1192464705", 42, "Bear Face Mask", 100, "mask"},
    {"11459567378", 44, "Gingerbread Pal", 200},
    {"4904654004", 8, "Shadowed Head [🏆]", 90},
    {"1309911", 8, "Ninja Mask of Shadows", 90, "mask"},
    {"139152472", 8, "Holiday Crown", 95},
    {"4849184439", 8, "Butterfly Hat", 95, "hat"},
    {"10527448135", 8, "Too Cool Koala", 95},
    {"20642008", 42, "Bandit", 95},
    {"6275932619", 8, "Elf Ears w/ White Piercings", 95, "white"},
    {"5634362258", 44, "Rainbow Flame Aura - Top", 55},
    {"10527425482", 8, "Frill-seeker Lizard", 95},
    {"11884330", 42, "Nerd Glasses", 95, "glasses"},
    {"10527433092", 8, "Mama Kiwi", 95},
    {"6105519422", 42, "BubbleGum Candy (1.0)", 95},
    {"10476359", 8, "Paper Hat", 95, "hat"},
    {"1374269", 8, "Kitty Ears", 95},
    {"106690045", 46, "Classic Swordpack Throwback", 150},
    {"4143016822", 42, "Vintage Glasses", 125, "glasses"},
    {"4528880486", 42, "Black Eyepatch", 95, "black"},
    {"5700137935", 42, "Medical Mask (Black)", 95, "black mask"},
    {"6134532324", 42, "NewSide Bangs in Black", 65, "black"},
    {"4936055418", 42, "Retro Sunglasses", 95},
    {"5700133881", 42, "Medical Mask (White)", 95, "mask white"},
    {"4963346943", 42, "Nose Piercing - Regular Head", 95},
    {"8207724090", 42, "Black Y2K Cyberstar Glasses", 95, "black chain glasses y2k"},
    {"4082146436", 42, "Deal With It", 95},
    {"4466228735", 42, "Bandage", 95},
    {"6773938019", 42, "Bear Bandage", 95},
    {"21069972", 42, "Dust Mask", 95, "mask"},
    {"5699865160", 42, "White Bandage", 95, "white"},
    {"8275222163", 42, "Cute Full Bangs (Black)", 65, "black cute"},
    {"7394713560", 42, "Joy Blush Mask", 95, "mask"},
    {"6239323549", 42, "Celebrity Bling", 95},
    {"12064732367", 42, "😄 Blushing Big Smile Face (3D) 😄", 90},
    {"6036593327", 42, "Fluttering Butterfly Glasses White", 95, "glasses"},
    {"8528641477", 42, "Mask of madness Red", 95, "mask"},
    {"5829892514", 42, "Nose Chain", 95, "chain"},
    {"6965372930", 42, "Swept Bangs in Black", 65, "black"},
    {"5227164371", 42, "Doc's Mask", 95, "mask"},
    {"6657507028", 42, "NewSide Bangs in Blonde", 65},
    {"5319940357", 42, "Cartoony Rainbow Rave Mask", 95, "mask"},
    {"4378579302", 43, "Black Turtle Neck", 55, "black"},
    {"5591898874", 43, "Black Hoodie", 100, "black hoodie"},
    {"99860652", 43, "Crimson Winter Scarf", 55},
    {"9324091278", 43, "Y2K Heart Necklace", 55, "chain y2k"},
    {"5355321395", 43, "Silver Link Chain", 75, "chain"},
    {"6682341755", 43, "Miau Butterfly Necklace Gold and White", 70},
    {"562257932", 43, "Warm Winter Scarf", 0},
    {"5270699726", 43, "Iced Out Chain", 100, "chain"},
    {"5314000093", 43, "Cartoony Rainbow Bow Tie", 55},
    {"7331163641", 43, "White Bead Necklace 3.0", 60},
    {"5315266872", 43, "Silver Link Chain (3.0)", 100, "chain"},
    {"7675370100", 43, "Sus Chain", 55, "chain"},
    {"28503039", 43, "Blue Roblox Tie", 55},
    {"31312480", 43, "Dog Tags", 55},
    {"12716716024", 43, "Hoodie", 55, "hoodie"},
    {"136439847526611", 43, "𐙚 Cute Double Heart Necklace (White)", 55, "cute"},
    {"4180771679", 43, "Dark Grey Hoodie", 100, "hoodie"},
    {"6711919924", 43, "Miau Heart Necklace Silver", 65},
    {"14136620469", 43, "Star Layered Bead Necklace", 55},
    {"4507926110", 43, "White Turtle Neck", 55},
    {"99266546", 43, "Ostrichsized Winter Scarf", 55},
    {"4960940411", 43, "Infinity Necklace in Silver", 65},
    {"14786072579", 43, "large black neck fur", 75},
    {"106391512510357", 43, "Y2K Star Necklace (White)", 55, "chain y2k"},
    {"12918113689", 43, "y2k butterfly cross chain necklace", 55, "chain y2k"},
    {"6483283962", 43, "Black Popped Collar", 55},
    {"5067271347", 44, "TanqR Shoulder Buddy", 55},
    {"3339372724", 44, "Overseer Oversleeper: Terrible Teddy", 100},
    {"13386099479", 44, "Catalog Avatar Creator: Mascot [Right Shoulder]", 0},
    {"13345169760", 44, "Hazem Shoulder Pal", 0},
    {"150381051", 44, "Spring Fairy", 300},
    {"5004362849", 44, "Foxy from LankyBox", 55},
    {"4710303488", 44, "Bacon Buddy", 55},
    {"4879168489", 44, "Bat Buddy", 55},
    {"5548638720", 44, "Red Flame Aura - Top", 55},
    {"5548531343", 44, "Neon Flame Aura - Top", 55},
    {"11280888020", 44, "White Trendy Shoulder Bag", 55},
    {"5548589770", 44, "Dark Flame Aura - Top", 55},
    {"4879846121", 44, "Boxy from LankyBox", 55},
    {"5803107414", 44, "Dark Shoulder Wing Set", 140, "wings"},
    {"10961358092", 44, "TanqR Bedwars Buddy", 55},
    {"9923917802", 44, "Rainbow Cursed Chains", 140, "chain"},
    {"9929435849", 44, "Foltyn Shoulder Buddy", 55},
    {"4510712680", 44, "Rainway", 55},
    {"5628962502", 44, "Black Flame Aura - Top", 55},
    {"6842416529", 44, "Swirl of Butterflies (Top)", 60},
    {"15156416901", 44, "Wing", 140, "wings"},
    {"6714996644", 44, "Pearl Armband", 60},
    {"15249767775", 44, "Dragon", 140},
    {"6532800250", 44, "Polar Bear", 55},
    {"6441062455", 44, "Brown Bear", 55},
    {"2620477453", 44, "New Years Kitty", 55},
    {"5618115340", 44, "White Shoulder Wing Set", 140, "wings"},
    {"5313324044", 46, "Gamer Wings", 189, "wings"},
    {"4436710326", 46, "Duffel Bag", 170},
    {"4623728953", 46, "Black Demon Trident", 140, "black"},
    {"4962552589", 46, "Banana Suit", 115},
    {"5255905993", 46, "Cartoony Rainbow Sword", 140, "sword"},
    {"4641740149", 46, "Skateboard #12: Checker Chase", 140},
    {"4487802862", 46, "Black Drawstring Bag", 140, "black"},
    {"5315452348", 46, "White Bunny Backpack", 140},
    {"5063549346", 46, "Leggy Dino Suit", 115},
    {"5063577434", 46, "| COLD STARE | SKATEBOARD", 140},
    {"192557913", 46, "Sparkling Angel Wings", 1000, "wings"},
    {"6472661790", 46, "Black Feather Void Wings [Dark]", 140, "wings"},
    {"5063806496", 46, "Red Evil Dragon", 140},
    {"4932832113", 46, "Sleep Paralysis Demon", 150},
    {"258183674", 46, "Shoulder Sloth", 165},
    {"1180432276", 46, "Stealthy Ninja Swordpack", 150},
    {"4876357616", 46, "Doodle Devil Wings (Black)", 140, "wings"},
    {"4367422773", 46, "White Luxury Backpack", 150},
    {"7791297852", 46, "Sheathed Katana Set [Back Waist]", 140},
    {"62673504", 46, "Dark Age Ninja Swordpack", 200},
    {"6503401221", 46, "White Feather Purity Wings", 140, "wings"},
    {"5314965699", 46, "Cartoony Rainbow Robe", 200},
    {"5890452566", 46, "Red Void Cape", 140},
    {"238903800", 46, "Recycled Cardboard Swordpack", 140},
    {"5460035827", 46, "Giant ♥️ Heart ♥️ Bear", 140},
    {"5313628346", 46, "Miau Backpack 3.0 White", 140},
    {"5315424251", 46, "Black Bunny Backpack", 140},
    {"13377292661", 46, "Catalog Avatar Creator Backpack", 0},
    {"9057436918", 46, "Sheathed Katana Set [Back]", 140},
    {"3756389957", 45, "Cursed Flames", 55},
    {"16290585600", 45, "Earbuds", 95},
    {"5165283690", 45, "Pride Crossbody Bag", 55},
    {"8208605869", 45, "Fluffy Feather Boa White 3.0", 75},
    {"6741572545", 45, "Y2K Grunge Black Shoulder Bag", 55, "black chain grunge y2k"},
    {"5508770029", 45, "Fashionable White Shoulder Purse", 95},
    {"5410262465", 45, "Laid-back Earbuds", 95},
    {"7104069343", 45, "Black Rabbit Bag", 55, "black"},
    {"8715048013", 45, "White Luxury Heart Purse (3.0)", 55},
    {"6871237205", 45, "[3.0 version] Tote Bag", 55},
    {"5104122288", 45, "Mini Shoulder Bag", 90},
    {"81108098355950", 45, "POINT Skateboard", 140},
    {"6741565143", 45, "Y2K Baby Pink Skull Shoulder Bag", 55, "chain y2k"},
    {"638089953", 45, "Lapel Rose", 55},
    {"6309497088", 45, "3.0 Frog Sling Pouch", 55},
    {"6741584766", 45, "Y2K Grunge White Shoulder Bag", 55, "chain grunge y2k"},
    {"8185216491", 45, "Y2K Silver Heart Belly Piercing", 65, "chain y2k"},
    {"10943566005", 45, "white connected headphones (3.0)", 55},
    {"5132364362", 45, "Rainbow Purse 3.0", 55},
    {"8722020568", 45, "Black Winter Scarf", 55},
    {"6742206982", 45, "Pink Flower Bag", 55},
    {"17135170320", 45, "pillow", 55},
    {"6741578291", 45, "Y2K Grunge Brown Shoulder Bag", 55, "chain grunge y2k"},
    {"7246494294", 45, "Modular Plate Carrier (Black)", 145},
    {"6278910399", 45, "Mushroom Pouch (3.0)", 55},
    {"6202425744", 45, "Black Super Fanny Pack", 55},
    {"7246506656", 45, "Modular Pouches (Black)", 65},
    {"7236117365", 45, "Taped Knife Prop [Chest]", 75},
    {"8464743389", 45, "Black MP3 Player w/ Earbuds", 95},
    {"7389897622", 45, "Cursed Chains", 70},
    {"5634369034", 47, "Rainbow Flame Aura", 65},
    {"5727822995", 47, "80s Hanging Suspenders", 75},
    {"5861465755", 47, "Wheelchair", 65},
    {"6572651845", 47, "Cartoony Rainbow Followers: Back", 65},
    {"4604288766", 47, "Demon Tail", 140},
    {"6419516033", 47, "Pink Flamingo Floaty", 65},
    {"6934118068", 47, "Fashionable Silver Ring Chain (3.0)", 66, "chain"},
    {"4250792791", 47, "Dark Katana", 65},
    {"4239772630", 47, "Black Pleated Skirt", 120, "skirt"},
    {"11701552350", 47, "Realistic Capybara Mount", 65},
    {"7172656303", 47, "Duck Floaty", 65},
    {"4876469013", 47, "Destructive Aura", 65},
    {"4709123997", 47, "Wallet Chain (1.0)", 75, "chain"},
    {"5410522380", 47, "Shattered Minions", 125},
    {"170892848", 47, "Grey Cat Tail", 225},
    {"5268932993", 47, "Lanyard (1.0)", 60},
    {"791329052", 47, "Wolf Tail", 250},
    {"5463718312", 47, "Red Flame Aura", 65},
    {"4904620127", 47, "Necromancer Aura", 65},
    {"738679517", 47, "Bunny Tail", 250},
    {"5620404202", 47, "Cutest Bunny Tail", 140},
    {"4470966858", 47, "White Bow Tutu Skirt", 150, "skirt"},
    {"5463688787", 47, "Dark Flame Aura", 65},
    {"6472198409", 47, "Black Fluffy Tail", 140},
    {"7485988593", 47, "White Mega Fluffy Tail", 140},
    {"129654807973329", 47, "Holdable Dual Karambit - Darkheart Black Void", 65},
    {"4239757283", 47, "Pink Pleated Skirt", 120, "skirt"},
    {"5891265865", 47, "Noob Army", 75},
    {"5764096509", 47, "Demon Tail", 140},
    {"10730111839", 47, "LEO Duty Belt", 65},
    {"1151242833", 12, "✅ jenna black y2k cross cyber tank top da hood emo", 5, "cyber emo"},
    {"6579469815", 12, "✅ black y2k cross cyber tank top dahood emo shorts", 5, "cyber emo"},
    {"6441016373", 8, "Goth Beanie", 95, "goth"},
    {"17225320544", 8, "Black Goth Captain Hat", 95, "black goth hat"},
    {"11368209400", 12, "pjs y2k red vamp gyaru vintage goth christmas vkei", 5, "goth"},
    {"83703858768736", 2, "zombie goth emo lipstick marks blood stains", 9, "goth"},
    {"8850075114", 11, "Black Goth Top", 5, "goth"},
    {"6377689712", 8, "Cute Lil' Black Goth Bunny Hood 🐰", 95, "cute goth"},
    {"5523513784", 11, "Pink Black goth y2k da hood punk girl emo boy vamp", 5, "goth"},
    {"6752704115", 12, "✨Purple Butterfly Plaid Preppy Cute Emo Y2K Goth", 5, "goth"},
    {"6742065469", 42, "Black Goth Mask", 95, "goth mask"},
    {"128195387612402", 11, "Goth", 5, "goth"},
    {"12559011425", 11, "black polo y2k emo grunge swag punk baggy goth", 5, "goth grunge"},
    {"6065610790", 43, "Black Spiky Goth Necklace (3.0)", 75, "goth"},
    {"6960847006", 12, "blue pjs grunge y2k dh goth vamp emo low rise mm2", 7, "goth grunge"},
    {"13626588241", 12, "y2k emo classic grunge goth dh cyber swag", 5, "goth grunge"},
    {"8941185839", 11, "Black Emo Goth5T Cute Preppy Baddie Soft Plain Pj", 5, "goth"},
    {"16086886163", 12, "y2k emo goth girl boy cargo pants white", 5, "goth"},
    {"7470806575", 11, "Hello kitty backpack black white emo goth scene", 5, "goth"},
    {"6672240150", 12, "Vamp Emo Goth Grey Jeans Ripped vkei Preppy Y2K", 5, "goth"},
    {"86845933262439", 12, "goth y2k skirt", 5, "goth skirt"},
    {"7321872621", 11, "pink and black striped vamp emo goth y2k cute", 5, "goth"},
    {"16177197399", 11, "white grunge y2k baddie core preppy 2000 grey", 5, "grunge"},
    {"10834122199", 11, "grey shirt grunge y2k vamp emo 2000s !", 5, "grunge"},
    {"12598478957", 12, "cargo pants tan beige y2k core grunge emo white", 5, "grunge pants"},
    {"15029424591", 41, "Grunge hair w/ bunny beanie in Black", 65, "grunge"},
    {"11770892209", 41, "Grunge wolf hair Black", 65, "grunge"},
    {"15911234921", 11, "Cara Cara Clothing VAMP GRUNGE QT SHIRT CHEAP CUTE", 5, "grunge"},
    {"11164780591", 12, "cargo pants tan beige y2k core grunge emo white", 5, "grunge pants"},
    {"5095866736", 12, "grunge jeans", 5, "grunge"},
    {"11905457186", 11, "skull y2k envy grunge emo boy alt hoodie graphic k", 5, "alt grunge hoodie"},
    {"7484214744", 12, "true religion jeans y2k vintage grunge 2002", 7, "grunge"},
    {"13336456544", 11, "grunge", 5, "grunge"},
    {"6741466115", 11, "jersey emo grunge y2k vamp baddie swag cyber black", 5, "grunge"},
    {"7775283410", 12, "alt envy y2k 2000s skulls doll grunge thrifted emo", 7, "alt grunge"},
    {"11222061733", 11, "star y2k new angel grunge emo christmas", 5, "grunge"},
    {"12668603287", 12, "y2k grunge emo gothic fit vamp vkei preppy", 5, "grunge"},
    {"6572052446", 11, "punk y2k pick me da hood emo grunge acubi cyber", 8, "grunge"},
    {"10472547652", 41, "Grunge Boy Hair in Black", 75, "grunge"},
    {"128644753603077", 12, "y2k blue grunge da hood cross outfit", 5, "grunge"},
    {"15695913672", 12, "black y2k cyber tank top emo grunge da hood evade", 5, "grunge"},
    {"105268898990071", 8, "grunge distressed cat cap", 95, "grunge"},
    {"6648350756", 12, "ok Black Skirt emo swag grunge punk vamp fairy y2k", 5, "grunge skirt"},
    {"6849134538", 41, "Aesthetic low piggytails in blonde", 75, "aesthetic"},
    {"6005308235", 41, "Blonde Aesthetic Curly High Ponytail", 85, "aesthetic"},
    {"7284206648", 41, "Aesthetic Split Bangs Hair in Blonde", 75, "aesthetic hair"},
    {"4899180116", 12, "white softie skirt preppy aesthetic cute y2k fairy", 5, "aesthetic cute skirt"},
    {"6454377237", 2, "{aesthetic} frog in a bag!", 5, "aesthetic"},
    {"6369440433", 12, "☁️Cloud Blue Shorts Jeans Cute Aesthetic Soft Y2K", 5, "aesthetic cute jeans"},
    {"12253122051", 12, "Pink Y2k Cute Vintage Aesthetic Vintage Skirt", 5, "aesthetic cute skirt"},
    {"10942058142", 12, "🐥 duck fisherman hat overalls y2k cute aesthetic", 5, "aesthetic cute hat"},
    {"7154630802", 41, "Aesthetic blonde ponytail", 75, "aesthetic"},
    {"10084537101", 41, "Aesthetic Long Y2k Messy Ponytail (Blonde)", 65, "aesthetic"},
    {"5318235356", 8, "White Aesthetic Headband", 95, "aesthetic"},
    {"7284112915", 41, "Aesthetic Split Bangs Hair in Black", 75, "aesthetic"},
    {"6754173871", 11, "Y2k vintage girl white cyber cute white aesthetic", 5, "aesthetic cyber"},
    {"4902303192", 11, "🥑aesthetic avocado🥑", 5, "aesthetic"},
    {"10084548738", 41, "Aesthetic Long Y2k Messy Ponytail (Black)", 65, "aesthetic"},
    {"5891039736", 41, "Black Anime Hair", 80, "anime hair"},
    {"1558188", 2, "Random Anime Character I made", 0, "anime"},
    {"6934244289", 42, "Rounded Cute Anime Glasses", 95, "anime cute glasses"},
    {"1756352", 2, "cute", 0, "cute"},
    {"5692247814", 2, "⛄[CUTE🎄]🐈Black Bongo Cat in Bag 🎄🌟🎅", 5, "cute"},
    {"5945411921", 8, "Cute White Winter Beanie", 95, "cute"},
    {"4904153006", 42, "Emotimask : Cute", 95, "cute"},
    {"121322491543545", 12, "cute pink", 5, "cute"},
    {"12361152003", 42, "Cold Blushy Cute Girl", 90, "cute"},
    {"1103003368", 41, "Orange Beanie with Black Hair", 0, "black hair"},
    {"7193442167", 41, "Pony Tail - Black", 0, "black"},
    {"9244021842", 41, "Side Part - Black", 0, "black"},
    {"6993754725", 41, "Straight Bangs - Black", 0, "black"},
    {"9244111257", 41, "Wavy Middle Part - Black", 0, "black"},
    {"9174355709", 41, "Sideswept Dreads - Black", 0, "black"},
    {"9243992729", 41, "Short and Sleek - Black", 0, "black"},
    {"9244089488", 41, "Medium Middle Part - Black", 0, "black"},
    {"9174354743", 41, "Top Knot - Black", 0, "black"},
    {"376527350", 41, "Black Ponytail", 0, "black"},
    {"9174353649", 41, "Surfer - Black", 0, "black"},
    {"7193450455", 41, "Curly Afro - Black", 0, "black"},
    {"7193401217", 41, "Short Fringe - Black", 0, "black"},
    {"6744680002", 8, "Fluffy Earmuffs In White", 95, "white"},
    {"4998742293", 8, "Spiked White Rose Crown", 95, "white"},
    {"111232948250242", 12, "2000s FRJ Jeans wash japan denim pants y2k style", 5, "jeans pants"},
    {"9659287787", 12, "NBA Black Jeans Red Sneakers Youngboy 4KT", 5, "jeans"},
    {"8371910271", 12, "low rise jean shorts", 5, "jeans"},
    {"15548139374", 12, "cute white tank top blue ripped preppy y2k jeans", 5, "jeans"},
    {"11573089344", 12, "🔥New🔥Gothic Emo y2k Chains Girl Jean", 5, "jeans"},
    {"11791323358", 12, "cute white flower preppy denim jeans vintage y2k", 5, "jeans"},
    {"13582003202", 12, "grey y2k star cargo jeans da hood tank top alt emo", 5, "alt jeans"},
    {"1364366", 2, "fancy pants character", 0, "pants"},
    {"17325666339", 12, "Rayo mac queen pant ❤️", 5, "pants"},
    {"13063157758", 12, "Jogging Pants", 5, "pants"},
    {"6008652263", 12, "😈Evil Pants😈", 5, "pants"},
    {"6553208", 12, "Golden Pants of Bling Bling! (Favorite It Please!)", 5, "pants"},
    {"7058397662", 12, "Classic Noob Colors Pants Blue Cool Baller Skin", 5, "pants"},
    {"5294498733", 12, "😈 Red Growing Corruption Pants 😈", 5, "pants"},
    {"11371351364", 12, "pj pants", 7, "pants"},
    {"15912725146", 12, "💖ˏˋ✮FF🔫⋆ Angelic Red Aura Pants 👇", 5, "pants"},
    {"8322768215", 12, "white Air Forces / Plad black and gray PJ Pants", 5, "pants"},
    {"14362760972", 11, "blue rockstar hoodie boys", 7, "hoodie"},
    {"5644892394", 8, "Chill Hoodie", 95, "hoodie"},
    {"6726897383", 11, "Black-red-champion-hoodie", 5, "hoodie"},
    {"111902832", 8, "Red Animal Hoodie", 95, "anime hoodie"},
    {"5831429758", 11, "━☆Red GAP Devil Hoodie☆━", 15, "hoodie"},
    {"5294490925", 11, "😈 Red Growing Corruption Hoodie 😈", 5, "hoodie"},
    {"11093374527", 11, "Bloxy Cola Hoodie With Gloves", 5, "hoodie"},
    {"13655543096", 8, "Blue's Hoodie", 90, "hoodie"},
    {"273377471", 8, "Neon Blue Animal Hoodie", 100, "anime hoodie"},
    {"4187109081", 43, "White Hoodie", 100, "hoodie"},
    {"14245400802", 11, "Pink Hellstar Hoodie Y2K", 5, "hoodie"},
    {"11329866528", 43, "Oversized Tied Hoodie", 55, "hoodie"},
    {"6525602599", 11, "💜Purple Hoodie💜(Girls) [HL]", 7, "hoodie"},
    {"18396592827", 67, "Black Oversized Off Shoulder Hoodie", 70, "hoodie"},
    {"6995795099", 8, "Plush Duck Hoodie", 95, "hoodie"},
    {"1499270", 2, "Bomber Jacket", 0, "jacket"},
    {"1791752", 2, "Stealth pilots jacket!made my self!", 0, "jacket"},
    {"90007798526113", 11, "Supreme x Umbro Track Jacket", 5, "jacket"},
    {"17460412787", 11, "Grey Saint jacket", 12, "jacket"},
    {"12499718918", 11, "Crimson Red Shirt + Black Jacket", 5, "jacket"},
    {"114665949963391", 11, "Jacket", 5, "jacket"},
    {"14213412547", 67, "Cropped Oversized Off Shoulder Jacket", 70, "jacket"},
    {"9122099141", 67, "Off-Shoulder Jacket Black", 70, "jacket"},
    {"9605053607", 11, "Y2k Aesthetic Denim Jacket Blue Crop Top sleeves", 5, "jacket"},
    {"14213406515", 67, "Cropped Oversized Off Shoulder Jacket", 70, "jacket"},
    {"129350570908778", 11, "$ Red gold zipper lulu jacket", 7, "jacket"},
    {"12938939719", 67, "White Oversized Off Shoulder Jacket", 70, "jacket"},
    {"17487872227", 11, "grey lulu jacket", 7, "jacket"},
    {"41173533", 11, "🔥SALE🔥Red And Black Jacket", 5, "jacket"},
    {"6672917832", 11, "Dark blue Boy Plaid Jacket ent", 5, "jacket"},
    {"1653633", 2, "Verified shirt", 0, "shirt"},
    {"1546452", 2, "ROBLOX Band Fan shirt (FREE)", 0, "shirt"},
    {"1323373", 2, "black shirt of pawnage", 0, "shirt"},
    {"1563394", 2, "Staff Shirt (Telamon)", 0, "shirt"},
    {"1678926", 2, "free girly shirt for girls", 0, "shirt"},
    {"1485106", 2, "dragon shirt", 0, "shirt"},
    {"1649596", 2, "who ever bot this shirt thank you", 0, "shirt"},
    {"1731625", 2, "bluesteel shirt", 0, "shirt"},
    {"1419145", 2, "tristan11s shirt of ownage", 0, "shirt"},
    {"1389282", 2, "Me with dragon shirt", 0, "shirt"},
    {"1799396", 2, "Custom Shirt For FriendKing", 0, "shirt"},
    {"1730878", 2, "FFA Club Shirt 2", 0, "shirt"},
    {"451221329", 41, "True Blue Hair", 0, "hair"},
    {"2956239660", 41, "Belle Of Belfast Long Red Hair", 0, "hair"},
    {"63690008", 41, "Pal Hair", 0, "hair"},
    {"376524487", 41, "Blonde Spiked Hair", 0, "hair"},
    {"376526888", 41, "Straight Blonde Hair", 0, "hair"},
    {"376548738", 41, "Brown Charmer Hair", 0, "hair"},
    {"16630147", 41, "Beautiful Hair for Beautiful People", 95, "hair"},
    {"62234425", 41, "Brown Hair", 0, "hair"},
    {"9244148336", 41, "Braided Hair - Blonde", 0, "hair"},
    {"7193455510", 41, "Braided Hair - Red", 0, "hair"},
    {"7193454569", 41, "Braided Hair - Black", 0, "hair"},
    {"9244150641", 41, "Braided Hair - Cool Brown", 0, "hair"},
    {"13745548", 41, "Cinnamon Hair", 80, "hair"},
    {"5890690147", 41, "Popstar Hair", 79, "hair"},
    {"6501746646", 41, "Popular Girl Blonde & Brown Hair", 75, "hair"},
    {"17877340", 41, "Beautiful Brown Hair for Beautiful People", 95, "hair"},
    {"5644883846", 41, "Cool Boy Hair", 79, "hair"},
    {"10323360626", 41, "Black Fluffy Middle Swept Hair", 75, "hair"},
    {"4875445470", 41, "Black Short Parted Hair", 65, "hair"},
    {"11597599236", 41, "Lush Wavy Hair (Blonde)", 65, "hair"},
    {"14892162637", 41, "Fluffy Messy Hair(Black)", 65, "hair"},
    {"323476364", 41, "Brown Scene Hair", 100, "hair"},
    {"12593547548", 41, "Black to White Fluffy Messy Cool Boy Hair", 65, "hair"},
    {"10781702956", 41, "Black to White Fluffy Middle Swept Hair", 75, "hair"},
    {"6823338112", 41, "Messy Boy Hair in Black", 75, "hair"},
    {"6413085241", 41, "Black Swept Hair", 80, "hair"},
    {"4904891637", 8, "Black Trendy Hat", 95, "black hat"},
    {"6869986319", 8, "Devil Straw Samurai Hat", 95, "hat"},
    {"4904907858", 8, "White Trendy Hat", 95, "hat"},
    {"6351636324", 8, "Black Pierced Punk Hat", 95, "black hat"},
    {"5164313436", 8, "Noob Hat", 95, "hat"},
    {"17815399600", 8, "Distressed Black Hat backwards", 95, "black hat"},
    {"5063470721", 8, "Stylish Cow Hat", 95, "hat"},
    {"5063815350", 8, "\"Generic Straw Hat\"", 95, "hat"},
    {"5029259191", 8, "Top Hat", 95, "hat"},
    {"14992239496", 8, "[V1] Black Pierced Wide Brim Hat", 95, "hat"},
    {"5700404819", 8, "Candy Corn Hat", 95, "hat"},
    {"8595649196", 8, "Aesthetic Preppy Cowgirl Hat", 95, "aesthetic hat"},
    {"8153013048", 8, "Glow Cat Hat", 95, "hat"},
    {"8220314382", 8, "White Fluffy Cat Hat", 95, "hat"},
    {"17100974890", 41, "Messy Black Hair w/ Wide Brim Hat", 65, "hat"},
    {"77047800832136", 41, "Messy Anime Boy Hair w/ Y2K Distressed Hat (Black)", 65, "hat"},
    {"5830703835", 8, "Halloween Kawaii Witch Hat (Orange)", 95, "hat kawaii"},
    {"5165001439", 8, "Pink Cowgirl Hat", 95, "hat"},
    {"425117435", 8, "Fancy Black Cowboy Hat", 125, "hat"},
    {"7485906293", 8, "Knitted Cute Frog Hat", 95, "cute hat"},
    {"5102415222", 8, "Luxury Stylish Hat", 95, "hat"},
    {"8107228806", 8, "Christmas Hat With Pompon 🎄", 95, "hat"},
    {"5135587515", 8, "Stylish Cow Hat", 95, "hat"},
    {"6681949779", 8, "Black Lovely Bunny Hat", 95, "hat"},
    {"7246171208", 8, "Fancy Stylish Glasses on Head", 95, "glasses"},
    {"4197739997", 42, "Reading Glasses", 100, "glasses"},
    {"12014310349", 42, "Low Thin Round Glasses Black", 95, "black glasses"},
    {"13803148089", 8, "Oversized Cat Eye Glasses", 95, "glasses"},
    {"22070802", 42, "Secret Kid Wizard Glasses", 95, "glasses"},
    {"6809852636", 42, "Sakura Glasses", 95, "glasses"},
    {"5197222551", 42, "Silver Glasses With Butterflies", 95, "glasses"},
    {"6475491820", 42, "Magic Cloud Glasses - Pink Version", 95, "glasses"},
    {"8970227661", 42, "3.0 Black Round Jewelled Glasses", 95, "glasses"},
    {"62690529", 42, "Thick Rimmed Glasses 3.0", 95, "glasses"},
    {"4753645975", 42, "White Reading Glasses", 100, "glasses"},
    {"12931836677", 42, "Black Frame Glasses", 95, "glasses"},
    {"6938664526", 42, "Kitty Glasses", 95, "glasses"},
    {"6412709869", 42, "Big Circle Frame Mushroom Glasses", 95, "glasses"},
    {"6377083048", 42, "Black RG Glasses", 95, "glasses"},
    {"6774584712", 42, "Fancy Stylish Glasses", 95, "glasses"},
    {"25931812", 42, "Rose Colored Glasses", 95, "glasses"},
    {"5066678986", 42, "Black Vintage Glasses", 125, "glasses"},
    {"5918690631", 42, "White RG Glasses", 95, "glasses"},
    {"11610991994", 42, "Teary-Eyed Glasses", 95, "glasses"},
    {"11599231787", 42, "Cute White Cat-Eye Glasses", 95, "cute glasses"},
    {"5030224026", 42, "Glasses", 95, "glasses"},
    {"125369932", 42, "Hipster Glasses", 125, "glasses"},
    {"6214120785", 42, "Gold Moon Glasses", 95, "glasses"},
    {"8207740053", 42, "White Y2K Cyberstar Glasses", 95, "chain glasses y2k"},
    {"9609586595", 42, "Rainbow X Purge Mask", 95, "mask"},
    {"4940490318", 42, "TanqR Mask", 95, "mask"},
    {"5973866061", 42, "Tactical Sniper Mask", 95, "mask"},
    {"124745856", 8, "Ninja Mask of Fire", 90, "mask"},
    {"11417785930", 42, "(Animated) Creepy Smile Madness Mask", 95, "anime mask"},
    {"6719140978", 42, "Dark Cat Mask", 95, "mask"},
    {"8528503765", 42, "Mask of madness White", 95, "mask"},
    {"7394719821", 42, "Joy Blush Nougat Skin Tone Mask", 95, "mask"},
    {"6065923218", 42, "Faceless White Mask", 90, "mask"},
    {"7394603967", 42, "Joy Blush Pastel Yellow Tone Skin Mask", 95, "mask"},
    {"5728744669", 42, "Void Mask", 95, "mask"},
    {"6065571506", 8, "Derpy Smile Mask", 95, "mask"},
    {"6713107407", 42, "Black Mask", 95, "black mask"},
    {"4713293323", 42, "Trash Club Mask", 95, "mask"},
    {"6317816247", 42, "Polar Bear Cub Mask", 95, "mask"},
    {"11966052244", 42, "(Animated) Black Crying Entity Mask", 95, "anime mask"},
    {"6937424878", 42, "Psycho Mask", 95, "mask"},
    {"11695614585", 42, "(Animated) Red Crying Entity Mask", 95, "anime mask"},
    {"12355935672", 42, "Mean Girl Cute Mask Light Brown", 90, "cute mask"},
    {"7033871971", 42, "Manga Mask - Worry", 95, "mask"},
    {"5804154156", 8, "Vampire Head Wings", 95, "wings"},
    {"13849968553", 44, "Wing", 140, "wings"},
    {"5164099769", 46, "Black Bat Wings", 140, "wings"},
    {"5669448805", 46, "Rainbow Flame Wings", 140, "wings"},
    {"6309178006", 46, "Ethereal Fairy Wings Pink", 140, "wings"},
    {"14928353936", 44, "Wings", 140, "wings"},
    {"215719598", 46, "Black Wings", 1000, "wings"},
    {"4998594674", 46, "Dark Energy Wings", 140, "wings"},
    {"5507134103", 44, "Dark Shoulder Wing (Left)", 140, "wings"},
    {"11706393151", 44, "Wing", 140, "wings"},
    {"13849942818", 44, "Wing", 140, "wings"},
    {"14885743138", 44, "angel wings ♡", 140, "wings"},
    {"5249294066", 46, "Cartoony Rainbow Wings", 140, "wings"},
    {"12901040863", 44, "Wing", 140, "wings"},
    {"2998365729", 46, "Dragonlord Wings", 160, "wings"},
    {"6342371308", 46, "Ethereal Fairy Wings Green", 140, "wings"},
    {"13935777037", 46, "huge white angel wings", 140, "wings"},
    {"4623007095", 46, "Enchanted Blue Wings", 150, "wings"},
    {"15156423319", 44, "Wing", 140, "wings"},
    {"7215109347", 46, "Black Floating Bat Wings [3.0]", 140, "wings"},
    {"5507132313", 44, "Dark Shoulder Wing (Right)", 140, "wings"},
    {"8207955546", 46, "White Floating Angel Wings [3.0]", 140, "wings"},
    {"13905595453", 44, "Dual Red Evil Sword", 140, "sword"},
    {"14291005002", 44, "Dual Rainbow Evil Sword", 140, "sword"},
    {"15570906705", 44, "Pro Sword Fighter Chain - Golden", 55, "sword"},
    {"18268518010", 44, "Cartoony Rainbow Katana Sword Pack", 140, "sword"},
    {"18191766254", 47, "✅ Black Sword", 65, "sword"},
    {"5198271948", 46, "Void Sword Pack", 140, "sword"},
    {"85020349904995", 47, "Dual Rainbow Demon Void Sword", 65, "sword"},
    {"9763904666", 47, "Black Royal Knight's Sword", 65, "sword"},
    {"81526836860931", 43, "Sword Silver Necklace Set 1.0", 65, "sword"},
    {"5647940662", 47, "Black Square Sword", 140, "sword"},
    {"130442210496468", 64, "Dual Rainbow Demon King Sword", 60, "sword"},
    {"132578546763761", 44, "Rimuru Wings Sword and Scarf", 140, "sword"},
    {"5355685721", 46, "Galaxy Sword", 140, "sword"},
    {"9763953280", 47, "White Royal Knight's Sword", 65, "sword"},
    {"13905597213", 44, "Dual Dark Evil Sword", 140, "sword"},
    {"5890467216", 46, "Shadow Lord Sword", 140, "sword"},
    {"13905593432", 44, "Dual Blue Evil Sword", 140, "sword"},
    {"15554079237", 65, "Holdable Dual Rainbow Laser Swords Light", 65, "sword"},
    {"121306827854245", 47, "Galaxy Dual Shard Swords", 65, "sword"},
    {"5269089688", 47, "Void Sword", 140, "sword"},
    {"5410728622", 47, "Shattered Sword", 75, "sword"},
    {"16627526605", 44, "Rainbow Sword", 140, "sword"},
    {"121033767086294", 47, "Dual White Demon Void Sword", 140, "sword"},
    {"6202662855", 46, "Red Void Sword", 140, "sword"},
    {"4524644835", 46, "Cythrex' Sword", 140, "sword"},
    {"84928621224638", 46, "Holdable Black Dual-Bladed Laser Saber Sword", 140, "sword"},
    {"6503448865", 46, "Purity Angel Sword", 140, "sword"},
    {"2620475435", 46, "Mighty and Magical Great Sword", 300, "sword"},
    {"8565346973", 11, "🤍 Maid Dress", 5, "dress"},
    {"11459114098", 11, "lace mini dress y2k kawaii angelic bow preppy emo", 5, "dress kawaii"},
    {"7777148211", 12, "🌱 green y2k cottagecore kawaii vintage dress", 6, "dress kawaii"},
    {"18665660977", 12, "Black godess dress with gold", 5, "dress"},
    {"11217923187", 11, "lace mini dress y2k kawaii angelic bow preppy emo", 5, "dress kawaii"},
    {"6454431040", 12, "Strawberry Cutie Dress", 8, "dress"},
    {"17492801513", 12, "Misa Black Gothic Dress", 5, "dress"},
    {"116066388451807", 12, "Forest Witch Black Gothic Dress", 5, "dress"},
    {"8759483038", 12, "🧸 Kawaii Bear Dress", 5, "dress kawaii"},
    {"15918427408", 12, "🍓 Kawaii Pink Strawberry Overall Dress", 5, "dress kawaii"},
    {"13952506007", 12, "blue floral mini dress ♡ | bloxburg coastal summer", 5, "dress"},
    {"100456063896052", 12, "black dress w/ stripes", 9, "dress"},
    {"11760980803", 11, "Cute Pink Fluffy Winter Pastel Dress", 5, "dress"},
    {"9474758686", 12, "black dress", 5, "dress"},
    {"6986689009", 12, "cottage core dress white preppy xmas Christmas", 5, "dress"},
    {"6835796053", 11, "vamp emo cyber y2k streetwear vkei dress evade", 20, "dress"},
    {"15091146142", 12, "Black Lace Dress", 5, "dress"},
    {"6296902654", 11, "preppy cottage core vintage plaid dress ok", 5, "dress"},
    {"9753199469", 72, "Black Fancy Prom Dress", 115, "dress"},
    {"11478486054", 11, "SC | Kawaii Pink Dress Lace Aesthetic Soft Core", 5, "dress"},
    {"13572996158", 11, "cute pink corset dress choker y2k cyber princess", 5, "dress"},
    {"10896334593", 12, "Cute Kawaii Black Cat Plush Dress Pink Shirt [-]", 5, "dress"},
    {"6314613214", 12, "black pleated skirt || black socks", 8, "skirt"},
    {"6788903446", 12, "White Skirt with Socks", 5, "skirt"},
    {"6986198004", 12, "Black and pink Y2K pretty gothic vamp skirt", 5, "skirt"},
    {"9958430418", 12, "black skirt y2k emo gothic preppy soft vkei", 5, "skirt"},
    {"11444694970", 12, "Pink pleated skirt coquett", 8, "skirt"},
    {"114233303398328", 12, "denim skirt trendy tights warm winter boots", 10, "skirt"},
    {"107307635972932", 12, "cute girly skirt bunny outfit", 5, "skirt"},
    {"16210013264", 12, "🐇🖤🍥 black skirt leg warmer socks", 5, "skirt"},
    {"8425635234", 12, "Black White Skirt Emo Girl Baddie Shorts5Christmas", 186, "skirt"},
    {"16384473126", 12, "y2k denim star belt skirt fur boots 2000s bling", 7, "skirt"},
    {"7968478754", 12, "Kawaii cute aesthetic vamp y2k red and white skirt", 5, "skirt"},
    {"15476545612", 12, "Pink Soft Preppy Skirt", 5, "skirt"},
    {"11797034608", 12, "🏫 Black Gray Plaid School Girl Skirt White Socks", 5, "skirt"},
    {"6390848216", 12, "cyber vamp skirt y2k", 9, "skirt"},
    {"12927647953", 12, "cutecore black bow leg warmers skirt emo goth y2k", 7, "skirt"},
    {"8482802767", 12, "kawaii Pink soft white vamp goth y2k school skirt", 5, "skirt"},
    {"13792948807", 12, "Black cute ribbon skirt y2k kitty envy kawaii", 5, "skirt"},
    {"10312693669", 12, "😊pink smiley skirt y2k cute preppy school cheer", 5, "skirt"},
    {"4239778565", 47, "Pink Bow Tutu Skirt", 150, "skirt"},
    {"8562323558", 12, "Brown Swag Y2K Jeans w/ Tan Shoes (reupload!)", 5, "shoes"},
    {"7028586387", 12, "Black Denim Jeans White Shoes Cool Boy Slender", 5, "shoes"},
    {"105589844216517", 66, "1.0 Blocky Amir Jeans and Shoes", 75, "shoes"},
    {"1584986388", 12, "shorts w white shoes + roses tattoo", 5, "shoes"},
    {"10423395047", 12, "Black Jeans N Off White Shoes Cool y2k vamp emo", 5, "shoes"},
    {"9962794268", 12, "NBA White Shoes w Black Jeans Cool Emo Vamp y2k", 5, "shoes"},
    {"11247000051", 12, "🎄Christmas Red Plaid Xmas Pants & White Shoes 🎅", 5, "shoes"},
    {"72281289528751", 66, "White Baggy Cargo Pants w/ Shoes & Straps", 75, "shoes"},
    {"1709639940", 12, "Faded Ripped Jeans w White Shoes", 7, "shoes"},
    {"6473751403", 12, "✅ Plaid pants w Black shoes", 5, "shoes"},
    {"6705273678", 12, "Black-jeans-red-shoes-champion-pant-slender", 5, "shoes"},
    {"84646291272127", 66, "Basic Pjs w/ Black Shoes", 75, "shoes"},
    {"116938224737714", 12, "Yellow Lulu Flared Joggers W/ Yellow Shoes", 5, "shoes"},
    {"3242211053", 12, "red pants w white shoes", 5, "shoes"},
    {"2839835951", 12, "Plaid pants w/ Top + Shoes", 10, "shoes"},
    {"8312753814", 12, "୨ﾟ•♡ Fluffy Skirt with Hello Kitty Shoes!! ♡•ﾟ୧", 6, "shoes"},
    {"9672619369", 12, "Cyan Shoes Off White Black Pants Cool Light Blue", 5, "shoes"},
    {"45721887", 12, "[S] Black Jeans w/Belts & Shoes - White", 7, "shoes"},
    {"92930393875920", 66, "Platform Slippers Fluffy Boots Brown Shoes Y2K 3.0", 75, "shoes"},
    {"1639424", 2, "Cyber Suit20", 0, "cyber"},
    {"1639359", 2, "Cyber Suit31", 0, "cyber"},
    {"1639518", 2, "Cyber #####", 0, "cyber"},
    {"1639327", 2, "Cyber Suit35", 0, "cyber"},
    {"1639470", 2, "Cyber Suit14", 0, "cyber"},
    {"1639334", 2, "Cyber Suit34", 0, "cyber"},
    {"1639419", 2, "Cyber Suit21", 0, "cyber"},
    {"12922571644", 8, "Silver Star Cyber Sigil Crown", 95, "cyber"},
    {"1639368", 2, "Cyber Suit29", 0, "cyber"},
    {"1639414", 2, "Cyber Suit22", 0, "cyber"},
    {"1639671", 2, "Cyber Suit", 0, "cyber"},
    {"1639438", 2, "Cyber Suit18", 0, "cyber"},
    {"6692870397", 11, "✅ cute y2k pink star cargos da hood envy cyber", 8, "cyber"},
    {"75865162552674", 12, "Scene alt emo belt green black mini shorts striped", 5, "alt"},
    {"88299549971118", 12, "Scene alt emo belt cyan black mini shorts striped", 5, "alt"},
    {"5911382312", 11, "Cute Black Emo Striped Y2K Polo Aesthetic Envy Alt", 5, "alt"},
    {"8358684655", 41, "Alt Wolf Cut Two-Tone Black & Blonde", 90, "alt"},
    {"6727183395", 12, "Black Butterfly Jeans Aesthetic Y2K Preppy Emo Alt", 5, "alt"},
    {"12263265851", 11, "alt envy y2k thrifted 2000s star bella dh grunge", 7, "alt"},
    {"8213383853", 41, "Alt Wolf Cut Black", 90, "alt"},
    {"16469661144", 11, "alt y2k thrifted 2000s coquett pink scene yay", 5, "alt"},
    {"7312701790", 12, "alt scene rot envy cyber y2k vamp punk 2000s bliss", 7, "alt"},
    {"11937001559", 11, "alt fairy y2k 2000s dainty doll coquett thrifted", 7, "alt"},
    {"6783105518", 43, "Alt Black Chained Choker 3.0", 55, "alt"},
    {"8108091964", 12, "Black Emo Plaid Y2K Evade Envy Grunge Goth Alt", 5, "alt"},
    {"12361321536", 12, "scene pink cheetah belt gyaru punk alt XD rawr", 5, "alt"},
    {"10796888224", 11, "skull y2k envy grunge emo boy alt hoodie graphic k", 7, "alt"},
    {"17504722032", 11, "Subversive evade archive y2k retro alt vamp gyaru", 5, "alt"},
    {"17617136644", 47, "BIble black alt", 60, "alt"},
    {"11986027352", 11, "alt y2k thrifted 2000s coquett pink scene yay", 5, "alt"},
    {"134499754406164", 41, "Grunge Messy Spiky Alt Hair in Black", 65, "alt"},
    {"8213343695", 41, "Alt Wolf Cut in Red", 90, "alt"},
    {"16484116104", 8, "Alt Y2k Glasses", 95, "alt"},
    {"87798727522412", 42, "Dark Emo Jester Mask - Grungy Alt Clown", 95, "alt"},
    {"16484220768", 8, "ALT Y2k glasses", 100, "alt"},
    {"5660972877", 12, "thrifted vintage aesthetic indie kid mom jeans alt", 5, "alt"},
    {"18509298152", 12, "Scene alt emo neon lime purple skirt forsaken", 5, "alt"},
    {"4018245602", 12, "emo grunge edgy bats halloween alt punk vamp cool", 8, "alt"},
    {"137500516523006", 12, "Hot pink punk scene gyaru moe paw vkei alt evade", 7, "alt"},
    {"12698624409", 12, "ฅ^•ﻌ•^ฅ Kawaii Cat Black Overalls", 5, "kawaii"},
    {"14077508293", 42, "💕Kawaii Cutie Blush Face", 90, "kawaii"},
    {"11567466869", 11, "Cute Pink Transparent Kawaii Croptop", 5, "kawaii"},
    {"15300138009", 12, "☁️ Kawaii Bunny Blue Overalls", 5, "kawaii"},
    {"12531188286", 11, "Pink & white off shoulder kawaii shirt mezzo piano", 7, "kawaii"},
    {"10520738166", 12, "ฅ^•ﻌ•^ฅ Kawaii Cat Overalls Black White shirt [-]", 5, "kawaii"},
    {"99049267079339", 42, "Kawaii Blushing Blink Makeup Face", 90, "kawaii"},
    {"5830798662", 8, "Kawaii Sunhat (Lace)", 95, "kawaii"},
    {"13989741745", 42, "cute kawaii puppy face filter", 95, "cute kawaii"},
    {"14342458369", 42, "💖 Cute Blush Smile Kawaii Face Mask (Beige)", 90, "cute kawaii"},
    {"10516139679", 12, "ฅ^•ﻌ•^ฅ Black Overalls Kawaii Cat Pink Shirt [-]", 5, "kawaii"},
    {"18904575806", 8, "SB Emo Headscarf", 95, "emo"},
    {"10912462409", 47, "y2k Emo Studded Belt 3.0", 65, "chain emo y2k"},
    {"14774768752", 43, "Emo Spiked 3.0 Choker", 55, "emo"},
    {"14318275798", 42, "Emo Cross Glasses (Low)", 95, "emo"},
    {"75665935516608", 42, "big emo anime lashes", 95, "anime emo"},
    {"11227907558", 43, "Emo Spiked Choker 1.0", 55, "emo"},
    {"101617043174084", 47, "Studded Emo Double Belt 3.0", 65, "emo"},
    {"136459936418643", 43, "black emo goth choker chest piercings", 55, "emo goth"},
    {"103792558203285", 44, "Emo Avatar Bundle Shoulder", 65, "emo"},
    {"17329993840", 43, "Emo Cross Locket Chain Necklace Silver 3.0", 55, "emo"},
    {"107862713226509", 47, "Emo Studded Belt 1.0", 65, "emo"},
    {"116339745461520", 43, "Black Emo Scarf", 55, "emo"},
    {"108041588020934", 47, "Spike Emo Straps in Black", 65, "emo"},
    {"115050287111871", 43, "Black Emo Ring Cross Grunge Gothic Neck Scarf", 55, "emo grunge"},
    {"14108713647", 8, "Cross Emo Spikey Chain Crown Black", 95, "emo"},
    {"77993564890523", 42, "black studded scene emo glasses", 95, "emo"},
    {"125366595212404", 42, "Y2K Cross Glasses with Emo Face Piercings", 95, "emo"},
    {"114386353364073", 8, "Emo Grunge Skull Chained Beret (Black)", 95, "emo grunge"},
    {"81843648660605", 8, "moe emo grunge kawaii low poly cat hood black", 95, "emo grunge"},
    {"92306651088915", 42, "cute thick emo anime upper lashes", 95, "emo"},
    {"90612829476512", 45, "Emo Patch Side Bag With Headphones 3.0", 55, "emo"},
    {"17285777146", 45, "Emo Collar + Chained Tie 3.0", 55, "emo"},
    {"92517988354541", 43, "Grunge Emo Distressed Neck Scarf", 55, "emo grunge"},
    {"7792881269", 8, "Emo Hat", 125, "emo"},
    {"14958097673", 43, "Pretty Black Emo Cross Bow Choker", 55, "emo"},
    {"126249311188717", 43, "Black Emo Chain Cross Grunge Neck Scarf", 55, "emo grunge"},
    {"10796658570", 42, "Pierced Realistic Punk Emo Tongue", 105, "emo"},
    {"137796841149199", 45, "Black Paisley Emo Cargo Shoulder Bag", 55, "emo"},
    {"13746561239", 8, "Emo Cross Cat Hood", 95, "emo"},
    {"124223661479678", 42, "Black Emo Goth Cross Glasses", 95, "emo goth"},
    {"94153674189964", 42, "vkei goth black face piercings", 95, "goth"},
    {"17224999881", 8, "White Goth Captain Hat", 95, "goth"},
    {"6065624899", 43, "Pink Spiky Goth Necklace (3.0)", 75, "goth"},
    {"4754431800", 42, "Goth Glasses", 95, "goth"},
    {"6909802981", 43, "Goth Pink Spiked Choker", 55, "goth"},
    {"85313831904191", 8, "vkei plaid goth bunny ears black red iryou bandage", 95, "goth"},
    {"6377702598", 8, "Cute Lil' White Goth Bunny Hood 🐰", 95, "goth"},
    {"117978754557199", 47, "Spiked Goth Hanging Chain Skull White", 65, "goth"},
    {"6441534700", 8, "Cute Lil' Blue Goth Bunny Hood 🐰", 95, "goth"},
    {"126321793979141", 8, "cute black goth eyepatch w/ bow", 95, "goth"},
    {"73342575980321", 47, "Demon Tail Black Devil Y2K Halloween Goth Emo Hell", 140, "goth"},
    {"4933060296", 8, "Goth Ankh Earrings", 95, "goth"},
    {"4773268286", 42, "Goth Glasses(Woman)", 95, "goth"},
    {"123733261353803", 45, "goth black emo studded dress w fur hood", 60, "goth"},
    {"17225337015", 8, "Pink Goth Captain Hat", 95, "goth"},
    {"6501813645", 43, "Black Goth Necklace with Bow", 65, "goth"},
    {"13662051809", 8, "Cross Emo Goth Side Bows Black", 95, "goth"},
    {"6711656718", 8, "Demon Goth Beanie Black", 95, "goth"},
    {"90243019469152", 46, "Skullbound Black Spiky Goth Guitar", 145, "goth"},
    {"100567499092104", 8, "Black Goth Skull Helm", 95, "goth"},
    {"137115702371753", 8, "Sweet Little Goth Lamb Mask", 90, "goth"},
    {"14170898881", 43, "Twilight Goth Necklace", 65, "goth"},
    {"6441527032", 8, "Cute Lil' Black Goth Cat Hood 🐱", 95, "goth"},
    {"101646000532483", 43, "Y2K Grunge Chain (1.0)", 55, "grunge y2k"},
    {"7075246784", 8, "Y2K Grunge Cap Skull Brown", 95, "grunge"},
    {"6741583152", 45, "Y2K Grunge Red Shoulder Bag", 55, "grunge"},
    {"74108785680678", 8, "Oversized Grunge Fur Hood (Black)", 95, "grunge"},
    {"7075237308", 8, "Y2K Grunge Cap Crosses Brown", 95, "grunge"},
    {"16742423103", 8, "Neon EDM Grunge Cyber Headphones", 95, "grunge"},
    {"12156584739", 8, "90s silver tilted grunge glasses", 95, "grunge"},
    {"13840556507", 8, "Neon Grunge EDM Headphones", 95, "grunge"},
    {"7031764117", 8, "Y2K Grunge Cap Skull", 95, "grunge"},
    {"16187034948", 8, "2000's Grunge Glasses in Red", 95, "grunge"},
    {"94471364991436", 8, "Sideswept Grunge Spiked Hat", 95, "grunge"},
    {"18828858496", 45, "Grunge crossbody bag", 55, "grunge"},
    {"18828817008", 45, "Grunge crossbody bag", 55, "grunge"},
    {"89879551798852", 43, "Grunge Forest Camo Distressed Neck Scarf", 55, "grunge"},
    {"115150704557285", 8, "Black Grunge Vintage Head Scarf", 95, "grunge"},
    {"7541650023", 43, "Heart Chain Grunge Necklace", 55, "grunge"},
    {"17518456265", 8, "Grunge Black Leopard Cross Cadet Cap", 95, "grunge"},
    {"15180788953", 42, "Y2K Layered Bucket Grunge - Vanilla", 95, "grunge"},
    {"138492273105014", 8, "White Grunge Spiked Chain Crown", 95, "grunge"},
    {"140689174497837", 46, "Y2K Grunge Preppy Backpack White Stars", 140, "grunge"},
    {"113506489610639", 8, "Cap Jeans Thrifted Pierced Washed Grunge 2000s Y2K", 95, "grunge"},
    {"12337910749", 8, "Y2K White Knitted Rabbit Beanie", 95, "chain y2k"},
    {"12625283415", 42, "Y2K Face Stars", 95, "chain y2k"},
    {"13685386315", 8, "Y2K Multiverse Boy Beanie", 95, "chain y2k"},
    {"8995513049", 8, "Y2K Spikey Beret", 95, "chain y2k"},
    {"10810651229", 47, "Y2K Spiked Heart Belt 3.0", 65, "chain y2k"},
    {"15135125473", 43, "Y2K Triple Layered Necklace", 55, "y2k"},
    {"17529187838", 47, "[Blush Fashion] Y2K Black Studded Belt", 65, "y2k"},
    {"10004436058", 43, "Y2K Star Necklace [3.0]", 55, "y2k"},
    {"9826797118", 8, "Preppy Y2k Smiley Cap", 95, "y2k"},
    {"7128720860", 8, "Y2K Trucker Cap", 95, "y2k"},
    {"14760332491", 47, "Y2K Studded Double Kitty Rhinestone Belt | Black/B", 65, "y2k"},
    {"16139148510", 8, "Y2K Punk Cap(Black)", 95, "y2k"},
    {"8207688440", 42, "Brown Y2K Cyberstar Glasses", 95, "y2k"},
    {"13685381577", 8, "Y2K Multiverse Girl Beanie", 95, "y2k"},
    {"11471224182", 43, "Silver Y2K Planet Necklace 3.0", 55, "y2k"},
    {"15847820116", 8, "raised brown glasses y2k style", 95, "y2k"},
    {"9171851223", 8, "♡ small kawaii kitty maid hat (high hair) Y2k", 95, "hair y2k"},
    {"129075478278594", 8, "Raised Spikey Y2k Glasses (Black)", 95, "y2k"},
    {"5410257132", 42, "White Cat Eye Aesthetic Sunglasses", 95, "aesthetic"},
    {"5033022878", 8, "Soft Aesthetic Hat", 95, "aesthetic"},
    {"4258680288", 42, "Black Aesthetical Glasses", 120, "aesthetic"},
    {"9127739716", 8, "Aesthetic Preppy Decoras", 95, "aesthetic"},
    {"5727828084", 42, "80s Aesthetic Stickers", 95, "aesthetic"},
    {"8722355160", 45, "Aesthetic Preppy Purse", 60, "aesthetic"},
    {"105738972859591", 8, "Aesthetic Raised Y2K Glasses", 95, "aesthetic"},
    {"6101223186", 8, "Low White Aesthetic Headband", 95, "aesthetic"},
    {"5318153052", 8, "Black Aesthetic Headband", 95, "aesthetic"},
    {"5830479411", 8, "80s Aesthetic Hat", 95, "aesthetic"},
    {"9877840857", 8, "Aesthetic Preppy Earrings", 95, "aesthetic"},
    {"101849292070136", 8, "Aesthetic Preppy Headphones", 95, "aesthetic"},
    {"9248115718", 45, "Aesthetic Wrinkled Mini Bag", 55, "aesthetic"},
    {"5549423808", 42, "Aesthetic Black Sunglasses", 95, "aesthetic"},
    {"76073964368162", 8, "Aesthetic Preppy Headphones", 95, "aesthetic"},
    {"15511195276", 42, "Aesthetic Fluffy Earmuffs Hair - Brown", 65, "aesthetic"},
    {"124489804262071", 8, "White Angelic Aesthetic Face Veil", 95, "aesthetic"},
    {"11548626866", 8, "Y2K Messy Aesthetic Pigtails Extension (Black)", 65, "aesthetic"},
    {"11548570590", 8, "Y2K Messy Aesthetic Pigtails Extension (Blonde)", 65, "aesthetic"},
    {"9551734813", 8, "Aesthetic Preppy Confetti", 95, "aesthetic"},
    {"5858571740", 47, "80s Aesthetic Chain (3.0)", 70, "aesthetic"},
    {"4875428127", 45, "Aesthetic Cassette Purse", 85, "aesthetic"},
    {"12850681715", 8, "Aesthetic Preppy Confetti", 95, "aesthetic"},
    {"9063805502", 45, "Aesthetic Blue Preppy Purse", 60, "aesthetic"},
    {"5858562244", 45, "80s Aesthetic Purse", 70, "aesthetic"},
    {"9443306799", 46, "Aesthetic Preppy Backpack", 140, "aesthetic"},
    {"5410268471", 42, "Pink Cat Eye Aesthetic Sunglasses", 95, "aesthetic"},
    {"8722372523", 8, "Aesthetic Preppy Cowgirl Hat (Blue)", 95, "aesthetic"},
    {"5728208977", 8, "Anime Fedora", 100, "anime"},
    {"114491571252088", 8, "Cute Anime Heart Eyes", 90, "anime cute"},
    {"7565101463", 42, "Anime Hair Bangs (Black)", 65, "anime hair"},
    {"4378194581", 42, "Anime Treat", 95, "anime"},
    {"6655796738", 47, "Anime Darkness Katana", 65, "anime"},
    {"14109830077", 44, "Anime Pirate Straw Hat on Back", 140, "anime hat"},
    {"11641704751", 42, "(Animated) Horror Smile Madness Mask", 95, "anime"},
    {"8923597159", 42, "Loose Anime Messy Curtain Bangs in Black", 65, "anime"},
    {"14675217523", 42, "Anime !! Exclamation Marks on Face - White", 95, "anime"},
    {"18565121128", 42, "☆ droopy tired anime eyes black", 95, "anime"},
    {"1229963633", 8, "Knit Animal Hood", 95, "anime"},
    {"18210581995", 42, "† Emotionless anime eyes black", 90, "anime"},
    {"102937686477526", 8, "♡ ꒰ kawaii scared nervous anime expression v7 ꒱", 95, "anime"},
    {"187846561", 8, "Neon Purple Animal Hoodie", 100, "anime"},
    {"12359331167", 42, "Closed Eyes Anime Face Head - Cute Mask", 90, "anime"},
    {"8614907124", 42, "Crossed Over Anime Bangs (Blonde)", 65, "anime"},
    {"9848700876", 8, "Yellow Shocked Anime Expression Filter", 95, "anime"},
    {"7565128555", 42, "Anime Hair Bangs (Blonde)", 65, "anime hair"},
    {"11695599607", 42, "(Animated) White Crying Entity Mask", 95, "anime"},
    {"6346162134", 8, "Black Anime Ahoge/Cowlick", 95, "anime"},
    {"98269316781371", 44, "[ANIMATED] Devil ↔ Angel Cats", 55, "anime"},
    {"135471035", 8, "Neon Green Animal Hoodie", 100, "anime"},
    {"137723756285486", 45, "[Animated] Eye Born From Inside (Weirdcore)", 55, "anime"},
    {"71577948938042", 42, "Simple Cute Blush", 90, "cute"},
    {"8275237326", 42, "Cute Full Bangs (Blonde)", 65, "cute"},
    {"15495911697", 42, "Cute Kpop Makeup", 90, "cute"},
    {"12361516582", 42, "Cold Blushy Cute Girl", 90, "cute"},
    {"13253018587", 42, "Cute Blush Face", 90, "cute"},
    {"16040053134", 42, "Cute Strawberry Makeup", 90, "cute"},
    {"5703030397", 42, "Cute Kitty Bandage", 95, "cute"},
    {"8275232137", 42, "Cute Full Bangs (Brown)", 65, "cute"},
    {"72399631210179", 42, "Simple Cute Blush", 90, "cute"},
    {"5982192708", 8, "Cute Coffee Winter Beanie", 95, "cute"},
    {"4753281242", 8, "Cute Deer Antlers", 95, "cute"},
    {"6279540141", 8, "Cute Frog Beanie", 95, "cute"},
    {"11985118745", 42, "Popular Girl Cute Mask Light Brown", 90, "cute"},
    {"8275245292", 42, "Cute Full Bangs (White)", 65, "cute"},
    {"10968640623", 42, "⊱┊soft cute eyelash face", 90, "cute"},
    {"7062944745", 8, "Cute Flower Filter Pink", 95, "cute"},
    {"12814583904", 42, "Cold Blushy Cute Girl", 90, "cute"},
    {"5693879776", 8, "Black Raised Goggles", 95, "black"},
    {"6133262085", 8, "Black Fuzzy Headband", 95, "black"},
    {"5231223671", 8, "Black Tophead", 95, "black"},
    {"8091854095", 8, "Black Spikey Headphones", 95, "black"},
    {"4966418731", 8, "Black Headband", 95, "black"},
    {"4932728913", 8, "Black Fashion Hood", 95, "black"},
    {"7234984836", 8, "Black Sunglasses", 95, "black"},
    {"7485912398", 8, "Black Jewelled Horns of the Abyss", 95, "black horn"},
    {"6076612186", 8, "Black Fox Ears", 95, "black"},
    {"5506005860", 8, "Black Scarf 1.0", 60, "black"},
    {"7676195837", 8, "Black Spikey Batphones", 95, "black"},
    {"5830124624", 8, "Black Victorian Earrings", 95, "black"},
    {"6711563577", 8, "White Hair Flower", 95, "hair"},
    {"6054184925", 8, "Elegant Low Hair Bow White", 95, "hair"},
    {"8741696706", 8, "Cool Winter Beanie in Black (Hair Compatible)", 95, "hair"},
    {"6713045385", 8, "Pink Hair Flower", 95, "hair"},
    {"6005558915", 8, "Candycane Hair Bows", 95, "hair"},
    {"6376332781", 8, "Miau Glitter Hair Clips Pink", 95, "hair"},
    {"13832918624", 42, "Black Spiky Hair", 65, "hair"},
    {"7805864386", 42, "XI Bone Hair Clip", 95, "hair"},
    {"8275301582", 8, "Lowered Hair Ear Tufts (Black)", 65, "hair"},
    {"15546972754", 42, "Black to White Fluffy Messy Hair", 65, "hair"},
    {"7442434428", 8, "Hair Bandana (Splinter Camo)", 95, "hair"},
    {"6376321926", 8, "Miau Glitter Hair Clips White", 95, "hair"},
    {"83019188738912", 8, "Big Hair Bow White Basic Cute Ribbon Head Cutesy", 95, "hair"},
    {"221175236", 8, "Red Beanie & Blonde Hair", 70, "hair"},
    {"6351186573", 8, "Silver Star Hair Clip", 95, "hair"},
    {"7442454031", 8, "Hair Bandana (White)", 95, "hair"},
    {"13292912711", 8, "Wildflower Crown Hair Adornment in White", 95, "hair"},
    {"6713044353", 8, "Yellow Hair Flower", 95, "hair"},
    {"6376324624", 8, "Miau Glitter Hair Clips Super Pink", 95, "hair"},
    {"15597960489", 42, "Black Popular Messy Boy Hair", 65, "hair"},
    {"134591966634052", 8, "Big Hair Bow Black Basic Cute Ribbon Head Cutesy", 95, "hair"},
    {"7070676962", 42, "Cute White Crossed Lines Hair Pins", 95, "hair"},
    {"13832915407", 42, "White Spiky Hair", 65, "hair"},
    {"13156733711", 8, "Black / White Dangle Star Hair Clips", 95, "hair"},
    {"7442471648", 8, "Hair Bandana (Woodland)", 95, "hair"},
    {"8741726462", 8, "Cool Winter Beanie in Beige (Hair Compatible)", 95, "hair"},
    {"17563974914", 8, "Black jester hat", 95, "hat"},
    {"72173440970233", 8, "Christmas Hat Red Santa Holiday New Year Natal 🎅", 95, "hat"},
    {"8090807846", 8, "Brown & White Heart Wave Hat", 95, "hat"},
    {"10658698", 8, "Umbrella Hat", 95, "hat"},
    {"5621576440", 8, "Wicked Devil's Horns", 95, "horn"},
    {"7029069143", 8, "Skin Color Head w/ Horns", 100, "horn"},
    {"7029065120", 8, "Skin Color Head w/ Horns", 100, "horn"},
    {"8346545669", 8, "Black/Silver Jewelled Horns of the Abyss", 95, "horn"},
    {"6773806697", 8, "Bigger B/W Halo Horns", 95, "horn"},
    {"6741179609", 8, "Fresh Dark Blue Fitted Cap With Horns", 95, "horn"},
    {"5356726736", 42, "Evil Eyes (Big Horns)", 90, "horn"},
    {"140127383196216", 8, "[⏳] Black Steel Horns Of Conquest", 95, "horn"},
    {"17153159393", 8, "Neon Slime Horns: Monochrome", 95, "horn"},
    {"7488505563", 8, "White/Gold Jewelled Horns of the Abyss", 95, "horn"},
    {"2620431730", 8, "Hooded Horned Ice Warrior", 95, "horn"},
    {"15343116493", 8, "[⏳] Hellbound Horns Reborn", 95, "horn"},
    {"9255093", 8, "Unicorn Horn", 95, "horn"},
    {"6741181106", 8, "Fresh Black Fitted Cap With Horns", 95, "horn"},
    {"6154922496", 8, "Black Demonic Horns", 95, "horn"},
    {"17269521066", 8, "[⏳] Matte Steel Horns Of Conquest", 95, "horn"},
    {"7605750309", 8, "Black/Gold Jewelled Horns of the Abyss", 95, "horn"},
    {"4740146170", 8, "Onyx Oni Horns", 100, "horn"},
    {"5891588282", 8, "Red Devil's Hovering Horns", 95, "horn"},
    {"4735709880", 8, "Horns of Conflict", 150, "horn"},
    {"15343120385", 8, "[⏳] Void Hellbound Horns Reborn", 95, "horn"},
    {"15675271787", 8, "Neon Slime Horns: Dark Evil", 95, "horn"},
    {"15967797", 8, "Mischief Horns", 330, "horn"},
    {"5233472439", 8, "Negative Horns", 95, "horn"},
    {"17269523871", 8, "[⏳] Crimson Steel Horns Of Conquest", 95, "horn"},
    {"5356735163", 42, "Soulless Eyes (Big Horns)", 90, "horn"},
    {"4904032106", 8, "Crusader Horns", 95, "horn"},
    {"6594670990", 8, "Clairvoyant's Horns", 95, "horn"},
    {"5700171817", 8, "Red Infernal Horns", 95, "horn"},
    {"5164293213", 43, "Barbed Chain", 55, "chain"},
    {"10858980140", 8, "Head Blush Heart ♥ V2 (White) 💗♥", 95, "chain"},
    {"4737211348", 47, "Wallet Chain (3.0)", 75, "chain"},
    {"5270672491", 43, "Iced Out Gold Chain", 100, "chain"},
    {"15058238195", 43, "Iced Out Cuban Link Silver Chain", 55, "chain"},
    {"129055253489985", 43, "cross chain", 55, "chain"},
}
local recentCatalog = {}
local function localCatalog(category, keyword, sortValue)
    local allowed, seen, scored = {}, {}, {}
    for _, name in ipairs(category.types) do
        local ok, id = pcall(function() return Enum.AvatarAssetType[name].Value end)
        if ok and id then allowed[id] = true end
    end
    local tokens = {}
    for word in tostring(keyword or ""):lower():gmatch("%S+") do
        tokens[#tokens + 1] = word
    end
    local function score(item)
        if not allowed[item.assetType] then return nil end
        if #tokens == 0 then return 0 end
        local name = tostring(item.name or ""):lower()
        local tags = " " .. tostring(item.tags or ""):lower() .. " "
        local total = 0
        for _, token in ipairs(tokens) do
            local hit = 0
            if string.find(name, token, 1, true) then hit = 3 end
            if string.find(tags, token, 1, true) then hit = hit + 2 end
            if hit == 0 then return nil end
            total += hit
        end
        return total
    end
    local function consider(item)
        local value = score(item)
        if value ~= nil and not seen[item.id] then
            seen[item.id] = true
            scored[#scored + 1] = { item = item, score = value, index = #scored + 1 }
        end
    end
    for _, page in ipairs(recentCatalog) do
        for _, item in ipairs(page) do consider(item) end
    end
    for _, row in ipairs(catalogSeed) do
        consider({
            id = row[1],
            assetType = row[2],
            name = row[3],
            price = row[4] ~= nil and row[4] >= 0 and row[4] or nil,
            tags = row[5],
            cached = true,
        })
    end
    if #tokens > 0 then
        table.sort(scored, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.index < b.index
        end)
    end
    local matches = {}
    for _, entry in ipairs(scored) do matches[#matches + 1] = entry.item end
    if sortValue == 4 or sortValue == 5 then
        table.sort(matches, function(a, b)
            if a.price == nil then return false end
            if b.price == nil then return true end
            if sortValue == 4 then return a.price < b.price end
            return a.price > b.price
        end)
    end
    return matches
end

    --================ appearance engine ================
local skinHooks = { changed = function() end }
local setStatus = function() end
local guiEnabled = function() return true end

local PROPERTIES = {
    TShirt = "GraphicTShirt",
    Shirt = "Shirt",
    Pants = "Pants",
    Face = "Face",
    Head = "Head",
    DynamicHead = "Head",
    Torso = "Torso",
    LeftArm = "LeftArm",
    RightArm = "RightArm",
    LeftLeg = "LeftLeg",
    RightLeg = "RightLeg",
}

local ACCESSORY_TYPES = {
    Hat = "Hat",
    HairAccessory = "Hair",
    FaceAccessory = "Face",
    NeckAccessory = "Neck",
    ShoulderAccessory = "Shoulder",
    FrontAccessory = "Front",
    BackAccessory = "Back",
    WaistAccessory = "Waist",
    TShirtAccessory = "TShirt",
    ShirtAccessory = "Shirt",
    PantsAccessory = "Pants",
    JacketAccessory = "Jacket",
    SweaterAccessory = "Sweater",
    ShortsAccessory = "Shorts",
    LeftShoeAccessory = "LeftShoe",
    RightShoeAccessory = "RightShoe",
    DressSkirtAccessory = "DressSkirt",
    EyebrowAccessory = "Eyebrow",
    EyelashAccessory = "Eyelash",
}

local LAYERED_TYPES = {
    TShirtAccessory = true,
    ShirtAccessory = true,
    PantsAccessory = true,
    JacketAccessory = true,
    SweaterAccessory = true,
    ShortsAccessory = true,
    LeftShoeAccessory = true,
    RightShoeAccessory = true,
    DressSkirtAccessory = true,
}

local BODY_FIELDS = {
    "Shirt",
    "Pants",
    "GraphicTShirt",
    "Face",
    "Head",
    "Torso",
    "LeftArm",
    "RightArm",
    "LeftLeg",
    "RightLeg",
}

local SAVE_FIELDS = {
    "Shirt",
    "Pants",
    "GraphicTShirt",
    "Face",
    "Head",
    "Torso",
    "LeftArm",
    "RightArm",
    "LeftLeg",
    "RightLeg",
    "HeightScale",
    "WidthScale",
    "DepthScale",
    "HeadScale",
    "BodyTypeScale",
    "ProportionScale",
    "HeadColor",
    "TorsoColor",
    "LeftArmColor",
    "RightArmColor",
    "LeftLegColor",
    "RightLegColor",
}

local Character = LP.Character or LP.CharacterAdded:Wait()
local Humanoid = Character:WaitForChild("Humanoid")
local Rig = Humanoid.RigType
local Original = Humanoid:GetAppliedDescription()
local Description = Original:Clone()
local Alive, Busy, Wearing, Keep = true, false, false, true
local autoWear = true
local RestoreOnSpawn = false
local History = {}
local Names = {}
local RemovedOriginals = {}
local HiddenCharKinds = {}
local HideOwnHair = false
local Headless, Korblox = false, false
local OwnHairHidden = {}
local SKIN_DIR = "FischHub"
local SKIN_FILE = "FischHub/skins.json"

local View, World, Camera
local Preview, PreviewLinks = nil, {}
local PreviewCenter, PreviewSize = Vector3.zero, Vector3.new(4, 6, 3)
local Angle, Tilt, PanX, PanY, Distance = 0, 0, 0, 0, 1
local Overlay, OverlayWorld, Links, Hidden, HiddenDecor = nil, nil, {}, {}, {}

local function nameOf(id)
    local key = tostring(id)
    return Names[key] or Names[tonumber(key) or key]
end

local function setName(id, name)
    local key = tostring(id)
    Names[key] = name
    local num = tonumber(key)
    if num then
        Names[num] = name
    end
end

local function mergeNames(list)
    if type(list) ~= "table" then return end
    for key, value in pairs(list) do
        local num = tonumber(key)
        Names[num or key] = tostring(value)
    end
end

local function serializeDescription()
    local accessories = {}
    for _, item in ipairs(Description:GetAccessories(true)) do
        local layered = item.IsLayered == true
        accessories[#accessories + 1] = {
            AssetId = item.AssetId,
            AccessoryType = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                or tostring(item.AccessoryType),
            IsLayered = layered,
            Order = layered and (type(item.Order) == "number" and item.Order or 1) or nil,
        }
    end
    local properties = {}
    for _, key in ipairs(SAVE_FIELDS) do
        local value = Description[key]
        if typeof(value) == "Color3" then
            properties[key] = { value.R, value.G, value.B }
        else
            properties[key] = value
        end
    end
    local namesCopy = {}
    for key, value in pairs(Names) do
        namesCopy[tostring(key)] = tostring(value)
    end
    local removed = {}
    for id, flag in pairs(RemovedOriginals) do
        if flag then
            removed[#removed + 1] = tonumber(id) or id
        end
    end
    local removedKinds = {}
    for kindName, flag in pairs(HiddenCharKinds) do
        if flag then
            removedKinds[#removedKinds + 1] = tostring(kindName)
        end
    end
    return {
        Version = 1,
        Keep = Keep,
        HideOwnHair = HideOwnHair,
        Headless = Headless, Korblox = Korblox,
        Properties = properties,
        Accessories = accessories,
        Names = namesCopy,
        Removed = removed,
        RemovedKinds = removedKinds,
    }
end

local function saveState()
    if type(writefile) ~= "function" then return false end
    local ok = pcall(function()
        if type(makefolder) == "function" then
            pcall(makefolder, SKIN_DIR)
        end
        writefile(SKIN_FILE, HttpService:JSONEncode(serializeDescription()))
    end)
    return ok
end

local function accessoryTypeByName(name)
    local ok, kind = pcall(function()
        return Enum.AccessoryType[tostring(name)]
    end)
    if ok and kind then
        return kind
    end
    return nil
end

local function readSaved()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return nil end
    local ok, result = pcall(function()
        if not isfile(SKIN_FILE) then return nil end
        local saved = HttpService:JSONDecode(readfile(SKIN_FILE))
        if type(saved) ~= "table" or saved.Version ~= 1 then return nil end
        local candidate = Instance.new("HumanoidDescription")
        if type(saved.Properties) == "table" then
            for _, key in ipairs(SAVE_FIELDS) do
                local value = saved.Properties[key]
                if value ~= nil then
                    if type(value) == "table" then
                        candidate[key] = Color3.new(
                            tonumber(value[1]) or 0,
                            tonumber(value[2]) or 0,
                            tonumber(value[3]) or 0
                        )
                    else
                        candidate[key] = value
                    end
                end
            end
        end
        local accessories = {}
        if type(saved.Accessories) == "table" then
            for _, item in ipairs(saved.Accessories) do
                if type(item) == "table" and item.AssetId then
                    local kind = accessoryTypeByName(item.AccessoryType)
                    if kind then
                        local layered = item.IsLayered == true
                        local entry = {
                            AssetId = tonumber(item.AssetId) or item.AssetId,
                            AccessoryType = kind,
                            IsLayered = layered,
                        }
                        if layered then
                            entry.Order = type(item.Order) == "number" and item.Order or 1
                        end
                        accessories[#accessories + 1] = entry
                    end
                end
            end
        end
        if #accessories > 0 then
            candidate:SetAccessories(accessories, true)
        end
        local removed = {}
        if type(saved.Removed) == "table" then
            for _, id in ipairs(saved.Removed) do
                local num = tonumber(id)
                if num then
                    removed[num] = true
                end
            end
        end
        local removedKinds = {}
        if type(saved.RemovedKinds) == "table" then
            for _, kindName in ipairs(saved.RemovedKinds) do
                removedKinds[tostring(kindName)] = true
            end
        end
        return {
            candidate = candidate,
            keep = saved.Keep ~= false,
            hideOwnHair = saved.HideOwnHair == true,
            headless = saved.Headless == true, korblox = saved.Korblox == true,
            names = type(saved.Names) == "table" and saved.Names or nil,
            removed = removed,
            removedKinds = removedKinds,
        }
    end)
    if ok and result then
        return result
    end
    return nil
end

local function cameraFrame()
    if not Preview or not Camera then return end
    local radius = math.max(PreviewSize.Y * 0.64, PreviewSize.X * 0.83, 2.6)
        / math.tan(math.rad(Camera.FieldOfView / 2))
        * Distance
    local direction = Vector3.new(
        math.sin(Angle) * math.cos(Tilt),
        math.sin(Tilt),
        -math.cos(Angle) * math.cos(Tilt)
    )
    local base = CFrame.lookAt(PreviewCenter + direction * radius, PreviewCenter)
    Camera.CFrame = base + base.RightVector * PanX + base.UpVector * PanY
end

local function getPreviewAttachment(model, part)
    if part.Parent == model then
        return part, CFrame.identity
    end
    local accessory = part:FindFirstAncestorOfClass("Accessory")
    local handle = accessory and accessory:FindFirstChild("Handle")
    if not handle or not handle:IsA("BasePart") then
        return
    end
    local weld = handle:FindFirstChild("AccessoryWeld")
    local anchor, handleOffset
    if weld and weld:IsA("JointInstance") then
        if weld.Part0 == handle then
            anchor, handleOffset = weld.Part1, weld.C1 * weld.C0:Inverse()
        elseif weld.Part1 == handle then
            anchor, handleOffset = weld.Part0, weld.C0 * weld.C1:Inverse()
        end
    end
    if not anchor or anchor.Parent ~= model then
        for _, attachment in ipairs(handle:GetChildren()) do
            if attachment:IsA("Attachment") then
                for _, body in ipairs(model:GetChildren()) do
                    local match = body:IsA("BasePart") and body:FindFirstChild(attachment.Name)
                    if match and match:IsA("Attachment") then
                        return body,
                            match.CFrame * attachment.CFrame:Inverse() * handle.CFrame:ToObjectSpace(part.CFrame)
                    end
                end
            end
        end
        return
    end
    return anchor, handleOffset * handle.CFrame:ToObjectSpace(part.CFrame)
end

local function isHairAccessoryObject(obj)
    if not obj or not obj:IsA("Accessory") then return false end
    local okType, isHairType = pcall(function()
        return obj.AccessoryType == Enum.AccessoryType.Hair
    end)
    if okType and isHairType then return true end
    local okName, nm = pcall(function() return obj.Name end)
    if okName and type(nm) == "string" and string.find(string.lower(nm), "hair", 1, true) then
        return true
    end
    local okHandle, handle = pcall(function()
        return obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart", true)
    end)
    if okHandle and handle then
        local okAtt, has = pcall(function()
            return handle:FindFirstChild("HairAttachment") ~= nil
        end)
        if okAtt and has then return true end
    end
    local okAtt2, has2 = pcall(function()
        return obj:FindFirstChild("HairAttachment", true) ~= nil
    end)
    return okAtt2 and has2
end

local function ownMorphObjects()
    local list = {}
    local folder = workspace:FindFirstChild("MorphAssets")
    if not folder then return list end
    local char = Character
    local myName = string.lower(tostring(LP.Name or ""))
    for _, obj in ipairs(folder:GetChildren()) do
        local tag = obj:FindFirstChild("Character")
        local own = false
        if tag then
            local okV, value = pcall(function() return tag.Value end)
            if okV and (value == LP or value == char or string.lower(tostring(value)) == myName) then
                own = true
            end
        end
        if own then
            local nm = string.lower(tostring(obj.Name or ""))
            local isBody = string.find(nm, "leg", 1, true)
                or string.find(nm, "arm", 1, true)
                or string.find(nm, "torso", 1, true)
                or string.find(nm, "foot", 1, true)
            if not isBody then
                list[#list + 1] = obj
            end
        end
    end
    return list
end

-- Own hair removal (same idea as ixa Hide Hair): hides hair accessories, hair-named
-- parts and non-body MorphAssets on the real character, and strips original hair
-- accessories from the local preview/overlay while no replacement hair is worn.
local function ownHairHideInst(inst)
    if not inst then return end
    local original = OwnHairHidden[inst]
    if original then
        if original.transparency ~= nil and inst.Transparency ~= 1 then inst.Transparency = 1 end
        if original.castShadow ~= nil and inst.CastShadow then inst.CastShadow = false end
        if original.scale and inst.Scale ~= Vector3.zero then inst.Scale = Vector3.zero end
        return
    end
    local saved = {}
    if inst:IsA("BasePart") then
        saved.transparency = inst.Transparency
        saved.castShadow = inst.CastShadow
        pcall(function() inst.Transparency = 1 end)
        pcall(function() inst.CastShadow = false end)
    elseif inst:IsA("Decal") or inst:IsA("Texture") then
        saved.transparency = inst.Transparency
        pcall(function() inst.Transparency = 1 end)
    elseif inst:IsA("SpecialMesh") then
        saved.scale = inst.Scale
        pcall(function() inst.Scale = Vector3.zero end)
    else
        return
    end
    OwnHairHidden[inst] = saved
end

local function ownHairHideTree(root)
    ownHairHideInst(root)
    for _, d in ipairs(root:GetDescendants()) do
        ownHairHideInst(d)
    end
end

local function restoreOwnHairFromCharacter()
    for inst, saved in pairs(OwnHairHidden) do
        if inst and inst.Parent then
            if saved.transparency ~= nil then
                pcall(function() inst.Transparency = saved.transparency end)
            end
            if saved.castShadow ~= nil then
                pcall(function() inst.CastShadow = saved.castShadow end)
            end
            if saved.scale ~= nil then
                pcall(function() inst.Scale = saved.scale end)
            end
        end
    end
    table.clear(OwnHairHidden)
end

local function applyOwnHairToCharacter()
    if not HideOwnHair then return end
    for inst in pairs(OwnHairHidden) do
        if not inst.Parent then OwnHairHidden[inst] = nil end
    end
    local char = Character
    if not char or not char.Parent then return end
    for _, obj in ipairs(char:GetChildren()) do
        if obj:IsA("Accessory") and isHairAccessoryObject(obj) then
            ownHairHideTree(obj)
        elseif obj:IsA("BasePart") then
            local nm = string.lower(tostring(obj.Name or ""))
            if string.find(nm, "hair", 1, true) then
                ownHairHideTree(obj)
            end
        end
    end
    for _, morph in ipairs(ownMorphObjects()) do
        ownHairHideTree(morph)
    end
end

local function hideNewOwnHair(inst, char)
    if not HideOwnHair or not inst or not inst.Parent or Character ~= char then return end
    local node = inst
    while node and node.Parent ~= char do node = node.Parent end
    if not node then return end
    if node:IsA("Accessory") and isHairAccessoryObject(node) then
        ownHairHideTree(node)
        return
    end
    if node:IsA("BasePart") and string.find(string.lower(node.Name), "hair", 1, true) then
        ownHairHideTree(node)
        return
    end
    local accessory = inst:FindFirstAncestorWhichIsA("Accessory")
    if accessory and accessory.Parent == char and isHairAccessoryObject(accessory) then
        ownHairHideInst(inst)
    end
end

local function watchOwnHair(character, connections)
    if not character then return end
    connections[#connections + 1] = character.DescendantAdded:Connect(function(inst)
        hideNewOwnHair(inst, character)
    end)
    connections[#connections + 1] = character.ChildAdded:Connect(function(inst)
        if HideOwnHair and inst:IsA("Accessory") and isHairAccessoryObject(inst) then
            ownHairHideTree(inst)
        end
    end)
end

local function enforceOwnHairHidden()
    if not HideOwnHair then return end
    for inst in pairs(OwnHairHidden) do
        if inst and inst.Parent then ownHairHideInst(inst) end
    end
end

-- Filter only the display copy, so toggles never overwrite the saved outfit.
local function styleDescription(display)
    if Korblox then display.RightLeg = 139607718 end
    if not HideOwnHair then return end
    local originals, kept = {}, {}
    for _, item in ipairs(Original:GetAccessories(true)) do
        if item.AccessoryType == Enum.AccessoryType.Hair then originals[item.AssetId] = true end
    end
    for _, item in ipairs(display:GetAccessories(true)) do
        if not originals[item.AssetId] then table.insert(kept, item) end
    end
    display:SetAccessories(kept, true)
end

local function isLayeredClothingObject(obj)
    if not obj or not obj:IsA("Accessory") then return false end
    if obj:FindFirstChildWhichIsA("WrapLayer", true) then return true end
    local kindName = nil
    pcall(function() kindName = obj.AccessoryType.Name end)
    return kindName == "Jacket"
        or kindName == "Sweater"
        or kindName == "Pants"
        or kindName == "Shorts"
        or kindName == "Shirt"
        or kindName == "DressSkirt"
        or kindName == "TShirt"
end

local function partVisualSize(part)
    local size = part.Size
    local mesh = part:FindFirstChildWhichIsA("DataModelMesh")
    if mesh then
        local ok, scale = pcall(function() return mesh.Scale end)
        if ok and typeof(scale) == "Vector3" then
            size = Vector3.new(size.X * scale.X, size.Y * scale.Y, size.Z * scale.Z)
        end
    end
    return size
end

local function accessoryCoversHead(acc, head)
    if not acc or not head then return false end
    local handle = acc:IsA("BasePart") and acc
        or acc:FindFirstChild("Handle")
        or acc:FindFirstChildWhichIsA("BasePart", true)
    if not handle or not handle:IsA("BasePart") then return false end
    local size = partVisualSize(handle)
    local half = size * 0.5
    local localCenter = handle.CFrame:PointToObjectSpace(head.Position)
    if math.abs(localCenter.X) > half.X
        or math.abs(localCenter.Y) > half.Y
        or math.abs(localCenter.Z) > half.Z then
        return false
    end
    local hs = head.Size
    local coverage = math.min(
        size.X / math.max(hs.X, 0.01),
        size.Y / math.max(hs.Y, 0.01),
        size.Z / math.max(hs.Z, 0.01)
    )
    return coverage >= 0.75
end

local function applyHeadConflict(model)
    local head = model:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return false end
    local cover = nil
    for _, obj in ipairs(model:GetChildren()) do
        if obj:IsA("Accessory") then
            local kindName = nil
            pcall(function() kindName = obj.AccessoryType.Name end)
            if (kindName == "Hat" or kindName == "Hair" or kindName == "Face")
                and accessoryCoversHead(obj, head) then
                cover = obj
                break
            end
        end
    end
    if not cover then return false end
    head.Transparency = 1
    pcall(function() head.LocalTransparencyModifier = 1 end)
    local h1 = head:FindFirstChildWhichIsA("Decal")
    local h2 = head:FindFirstChildWhichIsA("Texture")
    if h1 then pcall(function() h1.Transparency = 1 end) end
    if h2 then pcall(function() h2.Transparency = 1 end) end
    for _, obj in ipairs(model:GetChildren()) do
        if obj:IsA("Accessory") and obj ~= cover then
            local kindName = nil
            pcall(function() kindName = obj.AccessoryType.Name end)
            if kindName == "Hat" or kindName == "Hair" or kindName == "Face" then
                for _, d in ipairs(obj:GetDescendants()) do
                    if d:IsA("BasePart") then
                        d.Transparency = 1
                    end
                end
            end
        end
    end
    return true
end

local function setPreview(model)
    local head = model:FindFirstChild("Head")
    if Headless and head and head:IsA("BasePart") then
        head.Transparency = 1
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1 end
        end
    else
        applyHeadConflict(model)
    end
    if Preview then
        pcall(function() Preview:Destroy() end)
    end
    Preview = model
    table.clear(PreviewLinks)
    model:PivotTo(CFrame.new())
    local rootPart = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
    local anchors = {}
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("LuaSourceContainer") or object:IsA("Tool") then
            pcall(function() object:Destroy() end)
        end
    end
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            local anchor, offset = getPreviewAttachment(model, part)
            if anchor then
                table.insert(PreviewLinks, { part = part, name = anchor.Name, offset = offset })
                anchors[part] = anchor
            elseif rootPart and not part:FindFirstAncestorOfClass("Accessory") then
                table.insert(PreviewLinks, {
                    part = part,
                    name = rootPart.Name,
                    offset = rootPart.CFrame:ToObjectSpace(part.CFrame),
                })
                anchors[part] = rootPart
            else
                part.Transparency = 1
                if rootPart then
                    part.CFrame = rootPart.CFrame
                end
            end
            part.Anchored = true
            part.CanCollide = false
            part.LocalTransparencyModifier = 0
        end
    end
    for _, link in ipairs(PreviewLinks) do
        local anchor = anchors[link.part]
        if anchor then
            link.part.CFrame = anchor.CFrame * link.offset
        end
    end
    local frame, size = model:GetBoundingBox()
    PreviewCenter, PreviewSize = frame.Position, size
    model.Parent = World
    cameraFrame()
end

local function useLivePreview()
    if not Character then return false end
    local previous = Character.Archivable
    Character.Archivable = true
    local ok, clone = pcall(function() return Character:Clone() end)
    Character.Archivable = previous
    if ok and clone then
        if HideOwnHair then
            for _, obj in ipairs(clone:GetChildren()) do
                if isHairAccessoryObject(obj) then obj:Destroy() end
            end
        end
        setPreview(clone)
        return true
    end
    return false
end

local function syncPreview()
    if not Preview or not guiEnabled() then return end
    if not Character or not Character.Parent then return end
    local liveRoot = Character:FindFirstChild("HumanoidRootPart")
    if not liveRoot then return end
    for _, link in ipairs(PreviewLinks) do
        local target = Character:FindFirstChild(link.name)
        if target and target:IsA("BasePart") and link.part.Parent then
            link.part.CFrame = liveRoot.CFrame:ToObjectSpace(target.CFrame) * link.offset
        end
    end
end

    local compactUiRefresh = function() end
    local compactStatus = function() end

    --==============================================================
    -- Direct wear: applies the outfit to the real character (the same
    -- approach as the standalone working script) instead of an overlay.
    -- Classic clothes use the texture IDs resolved by the preview model,
    -- accessories/body parts are welded as plain BaseParts so game scripts
    -- cannot strip them, and the render loop re-applies everything.
    --==============================================================
    local directVisible = false
    local directError = nil
    local directMode = false
    local clearOverlay

    local DIRECT_CLOTHES = {
        GraphicTShirt = { class = "ShirtGraphic", prop = "Graphic" },
        Shirt = { class = "Shirt", prop = "ShirtTemplate" },
        Pants = { class = "Pants", prop = "PantsTemplate" },
    }

    local LAYERED_ACC_NAMES = {
        TShirt = true,
        Shirt = true,
        Pants = true,
        Jacket = true,
        Sweater = true,
        Shorts = true,
        LeftShoe = true,
        RightShoe = true,
        DressSkirt = true,
    }

    local LAYERED_CLOTHING_FIELD = {
        TShirt = "GraphicTShirt",
        Shirt = "Shirt",
        Pants = "Pants",
    }

    local directClothes = {}
    local directLayered = {}
    local directAccessories = {}
    local directBody = {}
    local directBodySourceIds = {}
    local directFace = nil
    local directHidden = {}
    local resolvedClothes = {}

    local lastRenderInfo = { preview = false, err = nil, note = nil }

    local function assetTypeVerificationMode(name)
        local ok, mode = pcall(function()
            return Enum.AssetTypeVerification[name]
        end)
        if ok then return mode end
        return nil
    end

    -- Build the preview model like the working script, but with client-side
    -- asset verification first and a retry without layered items if the full
    -- description cannot be built on this rig.
    local function createPreviewModel(description)
        local attempts = {}
        local function run(desc, mode)
            local ok, model = pcall(function()
                if mode then
                    return Players:CreateHumanoidModelFromDescriptionAsync(desc, Rig, mode)
                end
                return Players:CreateHumanoidModelFromDescriptionAsync(desc, Rig)
            end)
            if ok and model then return model end
            attempts[#attempts + 1] = ok and "empty model" or tostring(model)
            return nil
        end
        local clientOnly = assetTypeVerificationMode("ClientOnly")
        local model = nil
        if clientOnly then
            model = run(description, clientOnly)
        end
        if not model then
            model = run(description, nil)
        end
        if model then return model, nil end

        local kept, dropped = {}, 0
        for _, item in ipairs(description:GetAccessories(true)) do
            local layered = false
            pcall(function() layered = item.IsLayered == true end)
            if not layered then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                layered = LAYERED_ACC_NAMES[kindName] == true
            end
            if layered then
                dropped += 1
            else
                kept[#kept + 1] = item
            end
        end
        if dropped > 0 then
            local stripped = description:Clone()
            local okSet = pcall(function() stripped:SetAccessories(kept, true) end)
            if okSet then
                local retry = nil
                if clientOnly then retry = run(stripped, clientOnly) end
                if not retry then retry = run(stripped, nil) end
                stripped:Destroy()
                if retry then
                    return retry, "layered preview skipped (will still try direct wear)"
                end
            else
                stripped:Destroy()
            end
        end
        return nil, table.concat(attempts, " | ")
    end

    local function statusAfterRender(successText)
        if directVisible then
            if lastRenderInfo.preview or lastRenderInfo.okDirect then
                if directError then
                    setStatus(successText .. " - partially applied: " .. tostring(directError), false)
                elseif lastRenderInfo.note then
                    setStatus(successText .. " - " .. tostring(lastRenderInfo.note), true)
                else
                    setStatus(successText, true)
                end
            else
                setStatus(successText .. " - preview failed: " .. tostring(lastRenderInfo.err or "unknown")
                    .. (directError and ("; " .. tostring(directError)) or ""), false)
            end
        elseif lastRenderInfo.preview then
            setStatus(successText .. (lastRenderInfo.note and (" - " .. tostring(lastRenderInfo.note)) or "")
                .. " (preview only, Local wear is off)", nil)
        else
            setStatus(successText .. " - preview failed: " .. tostring(lastRenderInfo.err or "unknown"), false)
        end
    end

    local function directHideDecor(decor)
        if not decor or directHidden[decor] then return end
        local base = decor.Transparency
        local own = OwnHairHidden[decor]
        if own and own.transparency ~= nil then base = own.transparency end
        directHidden[decor] = { decor = true, Transparency = base }
        pcall(function() decor.Transparency = 1 end)
    end

    local function directHidePart(part)
        if not part or not part:IsA("BasePart") then return end
        if directHidden[part] then return end
        local base = part.Transparency
        local own = OwnHairHidden[part]
        if own and own.transparency ~= nil then base = own.transparency end
        directHidden[part] = {
            Transparency = base,
            LocalTransparencyModifier = part.LocalTransparencyModifier,
        }
        pcall(function()
            part.Transparency = 1
            part.LocalTransparencyModifier = 1
        end)
        for _, d in ipairs(part:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("Texture") then
                directHideDecor(d)
            end
        end
    end

    local function directRestoreHidden()
        for inst, saved in pairs(directHidden) do
            if inst.Parent then
                if saved.decor then
                    pcall(function() inst.Transparency = saved.Transparency end)
                else
                    pcall(function()
                        inst.Transparency = saved.Transparency
                        inst.LocalTransparencyModifier = saved.LocalTransparencyModifier
                    end)
                end
            end
        end
        table.clear(directHidden)
    end

    local function loadBasePartTemplate(id, preferName)
        local urls = {
            "rbxassetid://" .. id,
            "http://www.roblox.com/asset/?id=" .. id,
            "https://assetdelivery.roblox.com/v1/asset/?id=" .. id,
        }
        local function pick(objs)
            if typeof(objs) == "Instance" then
                if objs:IsA("BasePart") then return objs end
                return objs:FindFirstChildWhichIsA("BasePart", true)
            end
            if type(objs) == "table" then
                local fallback = nil
                for _, obj in ipairs(objs) do
                    if typeof(obj) == "Instance" then
                        local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
                        if part then
                            if preferName and part.Name == preferName then
                                return part
                            end
                            fallback = fallback or part
                        end
                    end
                end
                return fallback
            end
            return nil
        end
        local function sanitize(copy)
            for _, d in ipairs(copy:GetDescendants()) do
                if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("Constraint") then
                    pcall(function() d:Destroy() end)
                end
            end
        end
        for _, url in ipairs(urls) do
            local ok, objs = pcall(function() return game:GetObjects(url) end)
            if ok and objs then
                local part = pick(objs)
                if part then
                    local copy = part:Clone()
                    sanitize(copy)
                    if type(objs) == "table" then
                        for _, obj in ipairs(objs) do
                            if typeof(obj) == "Instance" then pcall(function() obj:Destroy() end) end
                        end
                    end
                    return copy
                end
                if type(objs) == "table" then
                    for _, obj in ipairs(objs) do
                        if typeof(obj) == "Instance" then pcall(function() obj:Destroy() end) end
                    end
                end
            end
        end
        local ok, obj = pcall(function()
            return InsertService:LoadLocalAsset("rbxassetid://" .. id)
        end)
        if ok and obj and typeof(obj) == "Instance" then
            local part = pick(obj)
            if part then
                local copy = part:Clone()
                sanitize(copy)
                pcall(function() obj:Destroy() end)
                return copy
            end
            pcall(function() obj:Destroy() end)
        end
        return nil
    end

    local function loadAccessoryTemplate(id)
        local urls = {
            "rbxassetid://" .. id,
            "http://www.roblox.com/asset/?id=" .. id,
            "https://assetdelivery.roblox.com/v1/asset/?id=" .. id,
        }
        for _, url in ipairs(urls) do
            local ok, objs = pcall(function() return game:GetObjects(url) end)
            if ok and type(objs) == "table" and #objs > 0 then
                local found = nil
                for _, obj in ipairs(objs) do
                    if typeof(obj) == "Instance" then
                        if obj:IsA("Accessory") and not found then
                            found = obj
                        elseif not obj:IsA("Accessory") then
                            local acc = obj:FindFirstChildWhichIsA("Accessory", true)
                            if acc and not found then
                                found = acc:Clone()
                            end
                        end
                    end
                end
                if not found then
                    for _, obj in ipairs(objs) do
                        if typeof(obj) == "Instance" then
                            local part = obj:IsA("BasePart") and obj
                                or obj:FindFirstChild("Handle")
                                or obj:FindFirstChildWhichIsA("BasePart", true)
                            if part and part:IsA("BasePart") then
                                found = part:Clone()
                                break
                            end
                        end
                    end
                end
                for _, obj in ipairs(objs) do
                    if typeof(obj) == "Instance" and obj ~= found then
                        pcall(function() obj:Destroy() end)
                    end
                end
                if found then
                    for _, d in ipairs(found:GetDescendants()) do
                        if d:IsA("LuaSourceContainer") then
                            pcall(function() d:Destroy() end)
                        end
                    end
                    return found
                end
            end
        end
        local ok, obj = pcall(function()
            return InsertService:LoadLocalAsset("rbxassetid://" .. id)
        end)
        if ok and obj and typeof(obj) == "Instance" then
            if obj:IsA("Accessory") then
                return obj
            end
            local acc = obj:FindFirstChildWhichIsA("Accessory", true)
            if acc then
                local copy = acc:Clone()
                pcall(function() obj:Destroy() end)
                return copy
            end
            local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
            if part then
                local copy = part:Clone()
                pcall(function() obj:Destroy() end)
                return copy
            end
        end
        return nil
    end

    local ATTACHMENT_BODY_PARTS = {
        "Head", "UpperTorso", "LowerTorso", "Torso",
        "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightUpperArm", "RightLowerArm", "RightHand",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
        "RightUpperLeg", "RightLowerLeg", "RightFoot",
    }

    local ATTACHMENT_PREFERRED_PART = {
        HairAttachment = "Head",
        HatAttachment = "Head",
        FaceFrontAttachment = "Head",
        FaceCenterAttachment = "Head",
        FaceBackAttachment = "Head",
        NeckAttachment = "UpperTorso",
        BodyFrontAttachment = "UpperTorso",
        BodyBackAttachment = "UpperTorso",
        WaistFrontAttachment = "UpperTorso",
        WaistCenterAttachment = "UpperTorso",
        WaistBackAttachment = "UpperTorso",
    }

    local ACCESSORY_ANCHOR = {
        Hair = "Head", Hat = "Head", Face = "Head", FaceAccessory = "Head",
        Neck = "UpperTorso", Front = "UpperTorso", Back = "UpperTorso",
        Shoulder = "UpperTorso", Waist = "UpperTorso",
        TShirt = "UpperTorso", Shirt = "UpperTorso", Jacket = "UpperTorso", Sweater = "UpperTorso",
        Pants = "LowerTorso", Shorts = "LowerTorso", DressSkirt = "LowerTorso",
        LeftShoe = "LeftFoot", RightShoe = "RightFoot",
    }

    local function findBodyAttachment(char, attName)
        if not attName or attName == "" then return nil, nil end
        local preferred = ATTACHMENT_PREFERRED_PART[attName]
        local ordered = {}
        if preferred then table.insert(ordered, preferred) end
        for _, partName in ipairs(ATTACHMENT_BODY_PARTS) do
            if partName ~= preferred then table.insert(ordered, partName) end
        end
        for _, partName in ipairs(ordered) do
            local part = char:FindFirstChild(partName)
            if part and part:IsA("BasePart") then
                local att = part:FindFirstChild(attName)
                if att and att:IsA("Attachment") then
                    return part, att
                end
            end
        end
        return nil, nil
    end

    local function defaultAttachmentCF(kindName, part)
        local size = part.Size
        if kindName == "Hair" or kindName == "Hat" then
            return CFrame.new(0, size.Y * 0.5 - 0.05, 0)
        elseif kindName == "Face" or kindName == "FaceAccessory" then
            return CFrame.new(0, 0, -size.Z * 0.5 - 0.05)
        end
        return CFrame.new()
    end

    local function attachDirectAccessory(char, acc, kindName)
        if not acc then return nil end
        local handle = acc:IsA("BasePart") and acc
            or acc:FindFirstChild("Handle")
            or acc:FindFirstChildWhichIsA("BasePart", true)
        if not handle or not handle:IsA("BasePart") then
            return nil
        end
        -- Keep only a plain welded BasePart: game scripts that re-apply the humanoid
        -- description strip Accessory instances and reset AccessoryWeld, but cannot
        -- remove a custom-welded part.
        local part = handle:Clone()
        for _, d in ipairs(part:GetDescendants()) do
            if d:IsA("WrapLayer") then
                pcall(function()
                    if part:IsA("MeshPart") and part.MeshId == "" and d.ReferenceMeshId ~= "" then
                        part.MeshId = d.ReferenceMeshId
                    end
                end)
            end
            if d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("LuaSourceContainer")
                or d:IsA("WrapLayer") then
                -- Drop the wrap shader too: on SCP morph rigs without WrapTargets it
                -- makes layered clothing invisible, while the plain mesh still shows.
                pcall(function() d:Destroy() end)
            end
        end
        part.Anchored = false
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.Massless = true
        part.Name = "FischAcc_" .. tostring(kindName or "Item")
        pcall(function() part:SetAttribute("FischKind", tostring(kindName or "")) end)

        local att = part:FindFirstChildWhichIsA("Attachment", true)
            or handle:FindFirstChildWhichIsA("Attachment", true)
        local targetPart, targetCF = nil, CFrame.new()
        if att then
            local bodyPart, bodyAtt = findBodyAttachment(char, att.Name)
            if bodyPart and bodyAtt then
                targetPart = bodyPart
                targetCF = bodyAtt.CFrame
            end
        end
        if not targetPart then
            local anchorName = ACCESSORY_ANCHOR[kindName or ""] or "UpperTorso"
            local anchor = char:FindFirstChild(anchorName)
            if not (anchor and anchor:IsA("BasePart")) then
                anchor = char:FindFirstChild("UpperTorso")
                    or char:FindFirstChild("Torso")
                    or char:FindFirstChild("Head")
                    or char:FindFirstChildWhichIsA("BasePart")
            end
            if not anchor or not anchor:IsA("BasePart") then
                pcall(function() part:Destroy() end)
                return nil
            end
            targetPart = anchor
            targetCF = defaultAttachmentCF(kindName, anchor)
        end

        local weld = Instance.new("Weld")
        weld.Name = "FischSkinWeld"
        weld.Part0 = part
        weld.Part1 = targetPart
        local attCF = att and att.CFrame or CFrame.new()
        weld.C0 = attCF
        weld.C1 = targetCF
        part.CFrame = targetPart.CFrame * targetCF * attCF:Inverse()
        part.Parent = char
        weld.Parent = part
        if acc and acc ~= part then
            pcall(function() acc:Destroy() end)
        end
        return part
    end

    local function restoreDirectBodySlot(slot)
        if not slot then return end
        if slot.clone then pcall(function() slot.clone:Destroy() end) end
        for _, saved in ipairs(slot.savedMeshes or {}) do
            if saved.parent and saved.parent.Parent then
                pcall(function() saved.mesh.Parent = saved.parent end)
            end
        end
    end

    local function directRestore()
        local char = Character
        for field, entry in pairs(directClothes) do
            local spec = DIRECT_CLOTHES[field]
            local target = (char and char:FindFirstChildOfClass(spec.class)) or entry.inst
            if entry.existed and target then
                pcall(function() target[entry.prop] = entry.original or "" end)
            elseif target then
                pcall(function() target:Destroy() end)
            end
        end
        table.clear(directClothes)
        for field, entry in pairs(directLayered) do
            if entry.inst and entry.inst.Parent then
                pcall(function() entry.inst[entry.prop] = entry.original or "" end)
            end
        end
        table.clear(directLayered)
        for _, acc in pairs(directAccessories) do
            pcall(function() acc:Destroy() end)
        end
        table.clear(directAccessories)
        for name, entry in pairs(directBody) do
            restoreDirectBodySlot(entry)
        end
        table.clear(directBody)
        if directFace then
            if directFace.decal and directFace.decal.Parent then
                if directFace.created then
                    pcall(function() directFace.decal:Destroy() end)
                else
                    pcall(function() directFace.decal.Texture = directFace.original or "" end)
                end
            end
            directFace = nil
        end
        directRestoreHidden()
    end

    clearOverlay = function()
        directRestore()
    end

    local function restoreDirectFace()
        if directFace then
            if directFace.decal and directFace.decal.Parent then
                if directFace.created then
                    pcall(function() directFace.decal:Destroy() end)
                else
                    pcall(function() directFace.decal.Texture = directFace.original or "" end)
                end
            end
            directFace = nil
        end
    end

    local function syncDirectFace(char, assetId)
        restoreDirectFace()
        if assetId <= 0 then return end
        local head = char:FindFirstChild("Head")
        if not head or not head:IsA("BasePart") then return end
        local texture = "rbxassetid://" .. tostring(assetId)
        local okLoad, loaded = pcall(function()
            return InsertService:LoadLocalAsset("rbxassetid://" .. tostring(assetId))
        end)
        if okLoad and loaded and typeof(loaded) == "Instance" then
            local dec = loaded:IsA("Decal") and loaded or loaded:FindFirstChildWhichIsA("Decal", true)
            if dec then
                local okTex, tex = pcall(function() return dec.Texture end)
                if okTex and type(tex) == "string" and tex ~= "" then
                    texture = tex
                end
            end
            pcall(function() loaded:Destroy() end)
        end
        local decal = nil
        for _, d in ipairs(head:GetChildren()) do
            if d:IsA("Decal") and d.Name ~= "FischFace" and d.Transparency < 1 then
                decal = d
                break
            end
        end
        if decal then
            local original = nil
            pcall(function() original = decal.Texture end)
            directFace = { decal = decal, original = original, created = false }
            pcall(function() decal.Texture = texture end)
        else
            local newDecal = Instance.new("Decal")
            newDecal.Name = "FischFace"
            newDecal.Face = Enum.NormalId.Front
            newDecal.Texture = texture
            newDecal.Parent = head
            directFace = { decal = newDecal, created = true }
        end
    end

    local function syncDirectBody(char, name, assetId)
        local slot = directBody[name]
        if slot and slot.assetId == assetId and slot.clone and slot.clone.Parent == char then
            local intact = true
            for _, part in ipairs(slot.parts or {}) do
                if part.orig.Parent ~= char or part.copy.Parent ~= slot.clone then
                    intact = false
                    break
                end
            end
            if intact then return true end
        end
        if slot then
            restoreDirectBodySlot(slot)
            directBody[name] = nil
        end
        if assetId <= 0 then return false end

        -- Description fields are body groups, not R15 instance names.
        local groups = {
            Head = {"Head"}, Torso = {"UpperTorso", "LowerTorso"},
            LeftArm = {"LeftUpperArm", "LeftLowerArm", "LeftHand"},
            RightArm = {"RightUpperArm", "RightLowerArm", "RightHand"},
            LeftLeg = {"LeftUpperLeg", "LeftLowerLeg", "LeftFoot"},
            RightLeg = {"RightUpperLeg", "RightLowerLeg", "RightFoot"},
        }
        local r6Names = {
            LeftArm = "Left Arm", RightArm = "Right Arm",
            LeftLeg = "Left Leg", RightLeg = "Right Leg",
        }
        local names = groups[name] or {name}
        local r6Part = char:FindFirstChild(name) or char:FindFirstChild(r6Names[name] or name)
        if r6Part and r6Part:IsA("BasePart") then names = {r6Part.Name} end
        local source = directBodySourceIds[name] == assetId and Preview or nil
        if not source or not source.Parent then
            directError = "body preview unavailable for " .. name .. " #" .. tostring(assetId)
            return false
        end

        -- R6 body packages use CharacterMesh, not standalone mesh parts.
        if r6Part then
            for _, item in ipairs(source:GetChildren()) do
                if item:IsA("CharacterMesh") and item.BodyPart.Name == name then
                    local copy = item:Clone()
                    local saved = {}
                    for _, old in ipairs(char:GetChildren()) do
                        if old:IsA("CharacterMesh") and old.BodyPart == item.BodyPart then
                            saved[#saved + 1] = {mesh = old, parent = char}
                            old.Parent = nil
                        end
                    end
                    copy.Name = "FischBody_" .. name
                    copy.Parent = char
                    directBody[name] = {clone = copy, assetId = assetId, savedMeshes = saved, parts = {}}
                    return true
                end
            end
        end

        local templates = {}
        for _, partName in ipairs(names) do
            local original = char:FindFirstChild(partName)
            local template = source:FindFirstChild(partName)
            if not original or not original:IsA("BasePart") or not template or not template:IsA("BasePart") then
                directError = "missing body segment " .. partName .. " for #" .. tostring(assetId)
                return false
            end
            templates[#templates + 1] = {orig = original, template = template}
        end
        local model = Instance.new("Model")
        model.Name = "FischBody_" .. name
        local parts = {}
        for _, entry in ipairs(templates) do
            local copy = entry.template:Clone()
            for _, d in ipairs(copy:GetDescendants()) do
                if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("Constraint") then
                    d:Destroy()
                end
            end
            copy.Anchored = false
            copy.CanCollide = false
            copy.CanTouch = false
            copy.CanQuery = false
            copy.Massless = true
            copy.LocalTransparencyModifier = 0
            copy.CFrame = entry.orig.CFrame
            copy.Parent = model
            local weld = Instance.new("WeldConstraint")
            weld.Name = "FischBodyWeld"
            weld.Part0 = entry.orig
            weld.Part1 = copy
            weld.Parent = copy
            parts[#parts + 1] = {orig = entry.orig, copy = copy}
        end
        model.Parent = char
        directBody[name] = {clone = model, assetId = assetId, parts = parts}
        return true
    end

    local function directSync(soft)
        directError = nil
        local char = Character
        if not char or not char.Parent then
            directError = "Character unavailable; waiting for respawn"
            return
        end
        if not soft then
            directRestoreHidden()
        end

        local layeredNeed = {}
        for _, item in ipairs(Description:GetAccessories(true)) do
            local layered = false
            pcall(function() layered = item.IsLayered == true end)
            if layered then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                local field = kindName and LAYERED_CLOTHING_FIELD[kindName]
                if field then layeredNeed[field] = true end
            end
        end
        for field, spec in pairs(DIRECT_CLOTHES) do
            local value = tonumber(Description[field]) or 0
            local origValue = tonumber(Original[field]) or 0
            local entry = directClothes[field]
            local inst = char:FindFirstChildOfClass(spec.class)
            local resolved = resolvedClothes[field]
            local texture = resolved and resolved.id == value and resolved.texture
            if layeredNeed[field] == true then
                -- Layered clothing covers classic textures underneath: hide them
                -- while keeping the entry so removing the layered item restores them.
                if value > 0 or entry then
                    if not entry then
                        entry = {
                            existed = inst ~= nil,
                            inst = inst,
                            prop = spec.prop,
                            original = inst and inst[spec.prop] or nil,
                        }
                        directClothes[field] = entry
                    end
                    entry.desired = ""
                    if inst then
                        pcall(function() inst[spec.prop] = "" end)
                    end
                end
            elseif value > 0 and value ~= origValue and not texture then
                -- Preserve the last working appearance when Roblox cannot build a preview.
                directError = "missing preview texture for " .. field .. " #" .. tostring(value)
            elseif value > 0 and texture and (value ~= origValue or
                (not HiddenCharKinds[field] and (entry or not inst or inst[spec.prop] ~= texture))) then
                if not entry then
                    entry = {
                        existed = inst ~= nil,
                        inst = inst,
                        prop = spec.prop,
                        original = inst and inst[spec.prop] or nil,
                    }
                    directClothes[field] = entry
                end
                if not inst then
                    inst = Instance.new(spec.class)
                    inst.Parent = char
                    entry.inst = inst
                end
                entry.inst = inst
                local url = texture
                entry.desired = url
                local current = nil
                pcall(function() current = entry.inst[spec.prop] end)
                if current ~= url then
                    local okSet = pcall(function() entry.inst[spec.prop] = url end)
                    if not okSet then
                        directError = "clothing #" .. tostring(value)
                    end
                end
            elseif value <= 0 and origValue > 0 and RemovedOriginals[origValue] then
                if not entry then
                    entry = {
                        existed = inst ~= nil,
                        inst = inst,
                        prop = spec.prop,
                        original = inst and inst[spec.prop] or nil,
                    }
                    directClothes[field] = entry
                end
                entry.desired = ""
                if entry.inst and entry.inst.Parent then
                    pcall(function() entry.inst[entry.prop] = "" end)
                end
            elseif entry then
                local target = char:FindFirstChildOfClass(spec.class) or entry.inst
                if entry.existed and target then
                    pcall(function() target[entry.prop] = entry.original or "" end)
                elseif target then
                    pcall(function() target:Destroy() end)
                end
                directClothes[field] = nil
            end
        end

        local desired = {}
        local desiredList = {}
        for _, item in ipairs(Description:GetAccessories(true)) do
            local id = tostring(item.AssetId)
            desired[id] = item
            desiredList[#desiredList + 1] = item
        end
        local origIds = {}
        for _, item in ipairs(Original:GetAccessories(true)) do
            origIds[tostring(item.AssetId)] = item
        end

        -- Layered clothing replaces classic clothing textures underneath
        local layeredNeed = {}
        for _, item in ipairs(desiredList) do
            local layered = false
            pcall(function() layered = item.IsLayered == true end)
            if layered then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                local field = kindName and LAYERED_CLOTHING_FIELD[kindName]
                if field then
                    layeredNeed[field] = true
                end
            end
        end
        for field, spec in pairs(DIRECT_CLOTHES) do
            local need = layeredNeed[field] == true
                or (HiddenCharKinds[field] == true and directClothes[field] == nil)
            local entry = directLayered[field]
            if need then
                local inst = char:FindFirstChildOfClass(spec.class)
                if inst then
                    if not entry then
                        local original = nil
                        pcall(function() original = inst[spec.prop] end)
                        entry = { inst = inst, prop = spec.prop, original = original, desired = "" }
                        directLayered[field] = entry
                    end
                    local current = nil
                    pcall(function() current = inst[spec.prop] end)
                    if current ~= "" then
                        pcall(function() inst[spec.prop] = "" end)
                    end
                end
            elseif entry then
                if directClothes[field] == nil and entry.inst and entry.inst.Parent then
                    pcall(function() entry.inst[entry.prop] = entry.original or "" end)
                end
                directLayered[field] = nil
            end
        end

        for id, acc in pairs(directAccessories) do
            if not desired[id] or not acc or acc.Parent ~= char then
                if acc and acc.Parent then pcall(function() acc:Destroy() end) end
                directAccessories[id] = nil
            end
        end

        local replacedTypes = {}
        for id, item in pairs(desired) do
            if not origIds[id] then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                if kindName and kindName ~= "nil" then
                    replacedTypes[kindName] = true
                end
            end
        end
        local removedTypes = {}
        for id, item in pairs(origIds) do
            if not desired[id] and RemovedOriginals[tonumber(id) or id] then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                if kindName and kindName ~= "nil" then
                    removedTypes[kindName] = true
                end
            end
        end
        local hideHair = HiddenCharKinds["Hair"] == true or replacedTypes["Hair"] == true
        for _, obj in ipairs(char:GetChildren()) do
            if obj:IsA("Accessory") and not obj:GetAttribute("FischDirect") then
                local kindName = nil
                pcall(function() kindName = obj.AccessoryType.Name end)
                local hideThis = false
                if kindName and (replacedTypes[kindName] or removedTypes[kindName] or HiddenCharKinds[kindName]) then
                    hideThis = true
                end
                if hideHair and isHairAccessoryObject(obj) and not HideOwnHair then
                    hideThis = true
                end
                if hideThis then
                    for _, d in ipairs(obj:GetDescendants()) do
                        if d:IsA("BasePart") then
                            directHidePart(d)
                        end
                    end
                end
            end
        end

        for _, item in ipairs(desiredList) do
            local id = tostring(item.AssetId)
            local existing = directAccessories[id]
            if not origIds[id] and (not existing or not existing.Parent) then
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                local acc = loadAccessoryTemplate(id)
                if acc then
                    local attached = attachDirectAccessory(char, acc, kindName)
                    if attached then
                        pcall(function() attached:SetAttribute("FischDirect", id) end)
                        directAccessories[id] = attached
                    else
                        pcall(function() acc:Destroy() end)
                        directError = "failed to attach #" .. id
                    end
                else
                    directError = "failed to download #" .. id
                end
            end
        end

        -- Body part / head replacement: hide original part and weld the requested part in its place
        for _, name in ipairs({"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}) do
            local want = tonumber(Description[name]) or 0
            local orig = tonumber(Original[name]) or 0
            if Korblox and name == "RightLeg" then
                want = 139607718
            end
            local slot = directBody[name]
            if want > 0 and want ~= orig then
                if syncDirectBody(char, name, want) then
                    for _, part in ipairs(directBody[name].parts or {}) do
                        directHidePart(part.orig)
                    end
                end
            elseif want <= 0 and orig > 0 and RemovedOriginals[orig] then
                if slot then
                    restoreDirectBodySlot(slot)
                    directBody[name] = nil
                end
                local origPart = char:FindFirstChild(name)
                if origPart and origPart:IsA("BasePart") then
                    directHidePart(origPart)
                end
            elseif slot then
                restoreDirectBodySlot(slot)
                directBody[name] = nil
            end
        end

        local headPart = char:FindFirstChild("Head")
        local faceWant = tonumber(Description.Face) or 0
        local faceOrig = tonumber(Original.Face) or 0
        local hideOriginalFace = false
        if faceWant > 0 and faceWant ~= faceOrig then
            if not (soft and directFace and directFace.decal and directFace.decal.Parent) then
                syncDirectFace(char, faceWant)
            end
        elseif faceWant <= 0 and faceOrig > 0 and RemovedOriginals[faceOrig] then
            restoreDirectFace()
            hideOriginalFace = true
        elseif directFace then
            restoreDirectFace()
        end

        local faceAccessory = false
        local coversHead = false
        for id, acc in pairs(directAccessories) do
            if acc and acc.Parent then
                local kindName = nil
                pcall(function()
                    if acc:IsA("Accessory") then
                        kindName = acc.AccessoryType.Name
                    else
                        kindName = acc:GetAttribute("FischKind")
                    end
                end)
                if kindName and accessoryCoversHead(acc, headPart) then
                    coversHead = true
                end
                if kindName == "Face" or kindName == "FaceAccessory" then
                    faceAccessory = true
                end
            end
        end
        if headPart and headPart:IsA("BasePart") then
            if Headless then
                directHidePart(headPart)
            elseif coversHead then
                directHidePart(headPart)
            elseif faceAccessory or hideOriginalFace then
                for _, d in ipairs(headPart:GetChildren()) do
                    if (d:IsA("Decal") or d:IsA("Texture")) and (not directFace or d ~= directFace.decal) then
                        directHideDecor(d)
                    end
                end
            end
        end

        -- Do not hide body parts under layered clothing: on custom rigs the wrapped
        -- garment can fail to cover them, which leaves floating shoes and missing limbs.
        -- Layered meshes are rendered over the intact body instead.

        if hideHair and not HideOwnHair then
            for _, morph in ipairs(ownMorphObjects()) do
                if morph:IsA("BasePart") then
                    directHidePart(morph)
                end
                for _, d in ipairs(morph:GetDescendants()) do
                    if d:IsA("BasePart") then
                        directHidePart(d)
                    end
                end
            end
        end
    end

    local function directHasAnything()
        return next(directClothes) ~= nil
            or next(directLayered) ~= nil
            or next(directAccessories) ~= nil
            or next(directBody) ~= nil
            or directFace ~= nil
            or next(directHidden) ~= nil
    end

local renderDescription
renderDescription = function(candidate, pushHistory, wearOnCharacter)
    if Busy or not Alive then
        if candidate then
            pcall(function() candidate:Destroy() end)
        end
        return false
    end
    Busy = true
    setStatus("Building outfit...", nil)
    local current = Description
    local display = candidate:Clone()
    local okStyle, styleErr = pcall(styleDescription, display)
    local model, modelNote = nil, nil
    if okStyle then
        model, modelNote = createPreviewModel(display)
    else
        modelNote = "style error: " .. tostring(styleErr)
    end
    display:Destroy()
    if not Alive then
        if model then pcall(function() model:Destroy() end) end
        pcall(function() candidate:Destroy() end)
        Busy = false
        return false
    end
    local previewUpdated = false
    local previewErr = modelNote
    if pushHistory then
        table.insert(History, current:Clone())
        if #History > 24 then
            local old = table.remove(History, 1)
            pcall(function() old:Destroy() end)
        end
    end
    Description = candidate
    pcall(function() current:Destroy() end)
    table.clear(resolvedClothes)
    table.clear(directBodySourceIds)
    if model then
        for field, spec in pairs(DIRECT_CLOTHES) do
            local item = model:FindFirstChildOfClass(spec.class)
            if item and item[spec.prop] ~= "" then
                resolvedClothes[field] = { id = tonumber(candidate[field]), texture = item[spec.prop] }
            end
        end
        local okPreview, perr = pcall(setPreview, model)
        if okPreview then
            previewUpdated = true
            for _, name in ipairs({"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}) do
                directBodySourceIds[name] = tonumber(candidate[name]) or 0
            end
            if Korblox then directBodySourceIds.RightLeg = 139607718 end
        else
            previewErr = tostring(perr)
            pcall(function() model:Destroy() end)
            previewUpdated = useLivePreview()
        end
    end

    -- Wear directly on the real character like the working standalone script:
    -- an overlay clone under the camera breaks movement/camera on custom SCP rigs,
    -- and the game ignores HumanoidDescription changes applied from the client.
    directMode = true
    -- Explicit outfit edits wear immediately; opening the editor stays preview-only.
    if pushHistory or wearOnCharacter then
        directVisible = true
        autoWear = true
    end
    if directVisible then
        local okDirect, directErr = pcall(directSync)
        if not okDirect then
            directError = tostring(directErr)
        end
    end

    Busy = false
    lastRenderInfo.preview = previewUpdated
    lastRenderInfo.err = previewErr
    lastRenderInfo.note = modelNote
    lastRenderInfo.okDirect = directVisible and not directError
    skinHooks.changed()
    if directVisible then
        if directError then
            setStatus("Outfit applied partially: " .. tostring(directError), false)
            warn("[Avatar Changer] direct wear failed: " .. tostring(directError))
        else
            setStatus("Outfit worn directly", true)
        end
    elseif previewUpdated then
        setStatus("Outfit ready. Press 'Local' to wear it on yourself.", nil)
    else
        setStatus("Preview unavailable: " .. tostring(previewErr), false)
        warn("[Avatar Changer] preview failed: " .. tostring(previewErr))
    end
    return true
end

local function outfitCount()
    local count = 0
    if not Description then return 0 end
    count += #Description:GetAccessories(true)
    for _, key in ipairs(BODY_FIELDS) do
        local value = Description[key]
        if type(value) == "number" and value > 0 then
            count += 1
        end
    end
    return count
end

local function isInOutfit(id)
    local clean = tostring(id or ""):match("%d+")
    if not clean or not Description then return false end
    local num = tonumber(clean)
    for _, item in ipairs(Description:GetAccessories(true)) do
        if tonumber(item.AssetId) == num then
            return true
        end
    end
    for _, key in ipairs(BODY_FIELDS) do
        if Description[key] == num and num > 0 then
            return true
        end
    end
    return false
end

local function fetchAssetDetailsHttp(clean)
    local okBody, body = pcall(function()
        return httpGet("https://economy.roblox.com/v2/assets/" .. clean .. "/details")
    end)
    if not okBody or not body then return nil end
    local okDecode, data = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if okDecode and type(data) == "table" and data.AssetTypeId then
        return {
            AssetType = data.AssetTypeId,
            Name = data.Name,
        }
    end
    return nil
end

local function addAsset(id, def)
    local clean = tostring(id or ""):match("%d+")
    if not clean then
        setStatus("Invalid item ID", false)
        return
    end
    if Busy then
        setStatus("Wait for the current load to finish", false)
        return
    end
    task.spawn(function()
        if Busy then return end
        Busy = true
        setStatus("Looking up item " .. clean .. "...", nil)
        local details, detailsOk = nil, false
        if def and def.assetType ~= nil then
            details = { AssetType = def.assetType, Name = def.name }
            detailsOk = true
        else
            detailsOk = pcall(function()
                details = Avatar:GetItemDetailsAsync(tonumber(clean), Enum.AvatarItemType.Asset)
            end)
            detailsOk = detailsOk and type(details) == "table" and details.AssetType ~= nil
        end
        if not Alive then
            Busy = false
            return
        end
        local typeName = detailsOk and details and assetTypeName(details.AssetType) or nil
        if not typeName then
            local extra = fetchAssetDetailsHttp(clean)
            if extra and extra.AssetType then
                details = details or {}
                details.AssetType = details.AssetType or extra.AssetType
                details.Name = details.Name or extra.Name
                typeName = assetTypeName(extra.AssetType)
            end
        end
        if not Alive then
            Busy = false
            return
        end
        if detailsOk and details then
            setName(clean, tostring(details.Name or (def and def.name) or ("Asset #" .. clean)))
        else
            setName(clean, tostring((def and def.name) or ("Asset #" .. clean)))
        end
        if not typeName then
            Busy = false
            setStatus("Failed to fetch item details #" .. clean, false)
            warn("[Avatar Changer] item details failed for #" .. clean)
            return
        end
        local candidate = Description:Clone()
        RemovedOriginals[tonumber(clean)] = nil
        if PROPERTIES[typeName] then
            candidate[PROPERTIES[typeName]] = tonumber(clean)
        elseif ACCESSORY_TYPES[typeName] then
            local list = candidate:GetAccessories(true)
            for _, item in ipairs(list) do
                if tonumber(item.AssetId) == tonumber(clean) then
                    candidate:Destroy()
                    Busy = false
                    setStatus("This item is already in the outfit", nil)
                    return
                end
            end
            local kind = accessoryTypeByName(ACCESSORY_TYPES[typeName])
            if not kind then
                candidate:Destroy()
                Busy = false
                setStatus("Unsupported accessory type: " .. tostring(typeName), false)
                return
            end
            local layered = LAYERED_TYPES[typeName] == true
            if not layered then
                for i = #list, 1, -1 do
                    local sameType = false
                    pcall(function()
                        sameType = list[i].AccessoryType == kind
                    end)
                    if sameType then
                        table.remove(list, i)
                    end
                end
            end
            local order = 0
            for _, item in ipairs(list) do
                if type(item.Order) == "number" and item.Order > order then
                    order = item.Order
                end
            end
            local entry = {
                AssetId = tonumber(clean),
                AccessoryType = kind,
                IsLayered = layered,
            }
            if layered then
                entry.Order = order + 1
            end
            table.insert(list, entry)
            local okSet, setErr = pcall(function()
                candidate:SetAccessories(list, true)
            end)
            if not okSet then
                candidate:Destroy()
                Busy = false
                setStatus("Failed to apply item: " .. tostring(setErr), false)
                return
            end
        else
            candidate:Destroy()
            Busy = false
            setStatus("This asset type cannot be worn: " .. tostring(typeName), false)
            return
        end
        Busy = false
        if renderDescription(candidate, true) then
            saveState()
            skinHooks.changed()
            statusAfterRender("Worn: " .. tostring(nameOf(clean) or ("#" .. clean)))
        end
    end)
end

local applyQueue = {}
local applyLoopRunning = false
local function enqueueApply(id, def)
    applyQueue[#applyQueue + 1] = { id = id, def = def }
    if applyLoopRunning then return end
    applyLoopRunning = true
    task.spawn(function()
        while #applyQueue > 0 do
            while Busy do task.wait(0.05) end
            local job = table.remove(applyQueue, 1)
            if job then
                addAsset(job.id, job.def)
                task.wait(0.05)
                while Busy do task.wait(0.05) end
            end
        end
        applyLoopRunning = false
    end)
end

local function isOriginalItem(num)
    if not num then return false end
    for _, item in ipairs(Original:GetAccessories(true)) do
        if tonumber(item.AssetId) == num then return true end
    end
    for _, key in ipairs(BODY_FIELDS) do
        if tonumber(Original[key]) == num then return true end
    end
    return false
end

local function removeAssetById(id)
    local clean = tostring(id or ""):match("%d+")
    if not clean then return false end
    if Busy then
        setStatus("Wait for the current load to finish", false)
        return false
    end
    local num = tonumber(clean)
    local candidate = Description:Clone()
    local changed = false
    for _, key in ipairs(BODY_FIELDS) do
        if num and num > 0 and candidate[key] == num then
            candidate[key] = 0
            changed = true
        end
    end
    local list = candidate:GetAccessories(true)
    for i = #list, 1, -1 do
        if tonumber(list[i].AssetId) == num then
            table.remove(list, i)
            changed = true
        end
    end
    if not changed then
        candidate:Destroy()
        setStatus("This item is not in the outfit", false)
        return false
    end
    if num and isOriginalItem(num) then
        local stillThere = false
        for _, item in ipairs(list) do
            if tonumber(item.AssetId) == num then stillThere = true break end
        end
        for _, key in ipairs(BODY_FIELDS) do
            if tonumber(candidate[key]) == num then stillThere = true break end
        end
        if not stillThere then
            RemovedOriginals[num] = true
        end
    end
    local okSet, setErr = pcall(function()
        candidate:SetAccessories(list, true)
    end)
    if not okSet then
        candidate:Destroy()
        setStatus("Failed to remove item: " .. tostring(setErr), false)
        return false
    end
    if renderDescription(candidate, true) then
        saveState()
        skinHooks.changed()
        statusAfterRender("Removed: " .. tostring(nameOf(clean) or ("#" .. clean)))
        return true
    end
    return false
end

local function undoOutfit()
    if Busy then
        setStatus("Wait for the current load to finish", false)
        return
    end
    if #History == 0 then
        setStatus("Nothing to undo", false)
        return
    end
    task.spawn(function()
        local previous = table.remove(History)
        if renderDescription(previous, false, true) then
            saveState()
            skinHooks.changed()
            statusAfterRender("Step undone")
        end
    end)
end

local function resetOutfit()
    if Busy then
        setStatus("Wait for the current load to finish", false)
        return
    end
    task.spawn(function()
        directRestore()
        table.clear(RemovedOriginals)
        table.clear(HiddenCharKinds)
        local oldHair, oldHead, oldLeg = HideOwnHair, Headless, Korblox
        HideOwnHair, Headless, Korblox = false, false, false
        restoreOwnHairFromCharacter()
        if renderDescription(Original:Clone(), true) then
            saveState()
            skinHooks.changed()
            statusAfterRender("Original outfit restored")
        else
            HideOwnHair, Headless, Korblox = oldHair, oldHead, oldLeg
            applyOwnHairToCharacter()
        end
    end)
end

local function loadSaved()
    if Busy then
        setStatus("Wait for the current load to finish", false)
        return
    end
    local saved = readSaved()
    if not saved then
        setStatus("Failed to read " .. SKIN_FILE, false)
        return
    end
    mergeNames(saved.names)
    Keep = saved.keep
    HideOwnHair = saved.hideOwnHair == true
    Headless, Korblox = saved.headless, saved.korblox
    if HideOwnHair then
        applyOwnHairToCharacter()
    else
        restoreOwnHairFromCharacter()
    end
    table.clear(RemovedOriginals)
    if type(saved.removed) == "table" then
        for id, flag in pairs(saved.removed) do
            if flag then RemovedOriginals[id] = true end
        end
    end
    table.clear(HiddenCharKinds)
    if type(saved.removedKinds) == "table" then
        for kindName, flag in pairs(saved.removedKinds) do
            if flag then HiddenCharKinds[kindName] = true end
        end
    end
    task.spawn(function()
        if renderDescription(saved.candidate, true) then
            skinHooks.changed()
            statusAfterRender("Loaded outfit from " .. SKIN_FILE)
        end
    end)
end

local startupSaved = nil -- Explicit Load only; never apply saved cosmetics on open.
local pendingWear = false
if startupSaved then
    mergeNames(startupSaved.names)
    Keep = startupSaved.keep
    HideOwnHair = startupSaved.hideOwnHair == true
    Headless, Korblox = startupSaved.headless, startupSaved.korblox
    table.clear(RemovedOriginals)
    if type(startupSaved.removed) == "table" then
        for id, flag in pairs(startupSaved.removed) do
            if flag then RemovedOriginals[id] = true end
        end
    end
    table.clear(HiddenCharKinds)
    if type(startupSaved.removedKinds) == "table" then
        for kindName, flag in pairs(startupSaved.removedKinds) do
            if flag then HiddenCharKinds[kindName] = true end
        end
    end
    pcall(function() Description:Destroy() end)
    Description = startupSaved.candidate
    pendingWear = Keep
end
    --================ compact UI ================

    local RENDER_STEP = "FischSkinsCompactAppearance"
    local uiRoot = nil
    local uiConns = {}
    local started = false
    local renderBound = false
    local lifeConns = {}
    local lastOwnHairSync = 0
    local lastDirectSync = 0
    local directResyncing = false

    local CO_PANEL = Color3.fromRGB(13, 13, 13)
    local CO_CARD = Color3.fromRGB(20, 20, 20)
    local CO_CARD_HOVER = Color3.fromRGB(42, 42, 42)
    local CO_CARD_IMG = Color3.fromRGB(7, 7, 7)
    local CO_TEXT = Color3.fromRGB(200, 205, 224)
    local CO_MUTED = Color3.fromRGB(106, 112, 138)
    local CO_ACCENT = AvatarMenuStyle.accent
    local CO_ACCENT_LIGHT = AvatarMenuStyle.accent
    local CO_GREEN = Color3.fromRGB(36, 106, 93)
    local CO_RED = Color3.fromRGB(236, 96, 108)

    local function new(class, props, parent)
        local inst = Instance.new(class)
        if props then
            for k, v in pairs(props) do
                inst[k] = v
            end
        end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
            inst.Font = Enum.Font.Code
            if AvatarMenuStyle.font then inst.FontFace = AvatarMenuStyle.font end
            inst.TextSize = 13
        elseif inst:IsA("UICorner") then
            inst.CornerRadius = UDim.new(0, 0)
        end
        if parent then
            inst.Parent = parent
        end
        return inst
    end

    local function thumbUrl(id, size)
        return string.format("rbxthumb://type=Asset&id=%s&w=%d&h=%d", tostring(id), size, size)
    end

    local function priceText(item)
        if item.direct then return "ID " .. tostring(item.id) end
        if item.price == nil or item.price < 0 then return "Price not listed" end
        if item.price <= 0 then return "Free" end
        return "R$ " .. tostring(item.price)
    end


    local function kindLabel(assetType)
        if assetType == nil then return "Item" end
        if type(assetType) == "number" then
            return ASSET_KIND[assetType] or ("Type " .. tostring(assetType))
        end
        local name = tostring(assetType)
        if ASSET_TYPE_LABEL[name] then
            return ASSET_TYPE_LABEL[name]
        end
        local num = tonumber(name)
        if num then
            return ASSET_KIND[num] or ("Type " .. tostring(num))
        end
        return name
    end

    guiEnabled = function()
        return uiRoot ~= nil and uiRoot.Parent ~= nil and uiRoot.Parent.Parent ~= nil and uiRoot.Parent.Parent.Visible
    end

    setStatus = function(text, ok)
        compactStatus(text, ok)
    end

    local function disconnectUiConns()
        for _, c in ipairs(uiConns) do
            pcall(function() c:Disconnect() end)
        end
        table.clear(uiConns)
    end

    local function addUiConn(c)
        if c then uiConns[#uiConns + 1] = c end
        return c
    end

    local attach

    attach = function(parent)
        if not Alive then return nil end
        if uiRoot and uiRoot.Parent then
            pcall(function() uiRoot:Destroy() end)
        end
        disconnectUiConns()

        local root = new("Frame", {
            Name = "FischCompact",
            Parent = parent,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
            ClipsDescendants = true,
        })
        uiRoot = root

        local statusLbl = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(4, 288),
            Size = UDim2.fromOffset(438, 20),
            BackgroundTransparency = 1,
            Text = "Ready",
            Font = Enum.Font.Gotham,
            TextSize = 10,
            TextColor3 = CO_MUTED,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, root)
        compactStatus = function(text, ok)
            if not statusLbl.Parent then return end
            statusLbl.Text = tostring(text or "")
            if ok == true then
                statusLbl.TextColor3 = Color3.fromRGB(115, 223, 191)
            elseif ok == false then
                statusLbl.TextColor3 = CO_RED
            else
                statusLbl.TextColor3 = CO_MUTED
            end
        end

        local searchBox = new("TextBox", {
            Parent = root,
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(146, 24),
            BackgroundColor3 = CO_CARD,
            BorderSizePixel = 0,
            Text = "",
            PlaceholderText = "Search catalog or ID",
            PlaceholderColor3 = CO_MUTED,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = CO_TEXT,
            ClearTextOnFocus = false,
            ClipsDescendants = true,
        }, root)
        new("UICorner", { CornerRadius = UDim.new(0, 5) }, searchBox)
        new("UIPadding", {
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 4),
        }, searchBox)

        local function makeTopBtn(text, x, width, bg)
            local b = new("TextButton", {
                Parent = root,
                Position = UDim2.fromOffset(x, 0),
                Size = UDim2.fromOffset(width, 24),
                BackgroundColor3 = bg or CO_CARD,
                AutoButtonColor = false,
                Text = text,
                Font = Enum.Font.GothamMedium,
                TextSize = 10,
                TextColor3 = CO_TEXT,
                BorderSizePixel = 0,
            }, root)
            new("UICorner", { CornerRadius = UDim.new(0, 5) }, b)
            return b
        end

        local searchBtn = makeTopBtn("Search", 148, 52, CO_ACCENT)
        local sortBtn = makeTopBtn("Sort: Popular", 202, 86)
        local catPrev = makeTopBtn("<", 290, 24)
        local catLabel = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(316, 0),
            Size = UDim2.fromOffset(160, 24),
            BackgroundTransparency = 1,
            Text = CATEGORIES[1].label,
            Font = Enum.Font.GothamMedium,
            TextSize = 10,
            TextColor3 = CO_TEXT,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, root)
        local catNext = makeTopBtn(">", 478, 22)

        local grid = new("ScrollingFrame", {
            Parent = root,
            Position = UDim2.fromOffset(0, 28),
            Size = UDim2.fromOffset(262, 254),
            BackgroundColor3 = CO_PANEL,
            BorderSizePixel = 0,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = CO_ACCENT,
            ClipsDescendants = true,
        }, root)
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, grid)

        local emptyLabel = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(8, 116),
            Size = UDim2.fromOffset(246, 34),
            BackgroundTransparency = 1,
            Text = "",
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = CO_MUTED,
            TextWrapped = true,
            Visible = false,
            ZIndex = 3,
        }, root)

        local moreBtn = new("TextButton", {
            Parent = root,
            Position = UDim2.fromOffset(444, 288),
            Size = UDim2.fromOffset(56, 20),
            BackgroundColor3 = CO_ACCENT,
            AutoButtonColor = false,
            Text = "More",
            Font = Enum.Font.GothamMedium,
            TextSize = 10,
            TextColor3 = CO_TEXT,
            BorderSizePixel = 0,
            Visible = false,
        }, root)
        new("UICorner", { CornerRadius = UDim.new(0, 5) }, moreBtn)

        local viewBox = new("Frame", {
            Parent = root,
            Position = UDim2.fromOffset(268, 28),
            Size = UDim2.fromOffset(232, 128),
            BackgroundColor3 = CO_CARD_IMG,
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, root)
        new("UICorner", { CornerRadius = UDim.new(0, 6) }, viewBox)

        local viewport = new("ViewportFrame", {
            Parent = viewBox,
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Active = true,
            Ambient = Color3.fromRGB(164, 177, 207),
            LightColor = Color3.fromRGB(255, 238, 218),
            LightDirection = Vector3.new(-1.25, -1.6, -1.8),
        }, viewBox)
        local worldModel = new("WorldModel", {}, viewport)
        local cam = new("Camera", { FieldOfView = 40 }, viewport)
        viewport.CurrentCamera = cam
        View = viewport
        World = worldModel
        Camera = cam

        local hairBtn = new("TextButton", {
            Parent = root,
            Position = UDim2.fromOffset(268, 252),
            Size = UDim2.fromOffset(76, 30),
            BackgroundColor3 = CO_CARD,
            AutoButtonColor = false,
            Text = "Hide hair",
            Font = Enum.Font.GothamMedium,
            TextSize = 9,
            TextColor3 = CO_TEXT,
            BorderSizePixel = 0,
            ZIndex = 3,
        }, root)
        new("UICorner", { CornerRadius = UDim.new(0, 4) }, hairBtn)

        local camResetBtn = new("TextButton", {
            Parent = viewBox,
            Position = UDim2.fromOffset(179, 4),
            Size = UDim2.fromOffset(49, 20),
            BackgroundColor3 = CO_CARD,
            AutoButtonColor = false,
            Text = "Reset",
            Font = Enum.Font.GothamMedium,
            TextSize = 8,
            TextColor3 = CO_TEXT,
            BorderSizePixel = 0,
            ZIndex = 3,
        }, viewBox)
        new("UICorner", { CornerRadius = UDim.new(0, 4) }, camResetBtn)

        local nameLabel = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(268, 156),
            Size = UDim2.fromOffset(232, 16),
            BackgroundTransparency = 1,
            Text = "Select an item",
            Font = Enum.Font.GothamMedium,
            TextSize = 11,
            TextColor3 = CO_TEXT,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, root)
        local metaLabel = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(268, 172),
            Size = UDim2.fromOffset(232, 12),
            BackgroundTransparency = 1,
            Text = "",
            Font = Enum.Font.Gotham,
            TextSize = 9,
            TextColor3 = CO_MUTED,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, root)
        local priceLabel = new("TextLabel", {
            Parent = root,
            Position = UDim2.fromOffset(268, 184),
            Size = UDim2.fromOffset(232, 12),
            BackgroundTransparency = 1,
            Text = "",
            Font = Enum.Font.Gotham,
            TextSize = 9,
            TextColor3 = CO_ACCENT_LIGHT,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, root)

        local function makeBtn(text, x, y, width)
            local b = new("TextButton", {
                Parent = root,
                Position = UDim2.fromOffset(x, y),
                Size = UDim2.fromOffset(width, 22),
                BackgroundColor3 = CO_CARD,
                AutoButtonColor = false,
                Text = text,
                Font = Enum.Font.GothamMedium,
                TextSize = 9,
                TextColor3 = CO_TEXT,
                BorderSizePixel = 0,
            }, root)
            new("UICorner", { CornerRadius = UDim.new(0, 5) }, b)
            return b
        end

        local applyBtn = makeBtn("Select an item", 268, 198, 96)
        local removeBtn = makeBtn("Remove", 368, 198, 64)
        local undoBtn = makeBtn("Undo", 436, 198, 64)
        local wearBtn = makeBtn("Local: ON", 268, 224, 96)
        local keepBtn = makeBtn("Keep: ON", 368, 224, 64)
        local resetBtn = makeBtn("Reset", 436, 224, 64)
        local headBtn = makeBtn("Headless", 348, 252, 76)
        local legBtn = makeBtn("Korblox", 428, 252, 72)
        local function toggleStyle(btn, active)
            btn.Size = UDim2.fromOffset(btn.Size.X.Offset, 30)
            btn.BackgroundColor3 = active and CO_ACCENT or CO_CARD
            btn.TextColor3 = active and Color3.new(1,1,1) or CO_TEXT
            btn.TextSize = 11
        end
        for _, control in ipairs(root:GetDescendants()) do
            if control:IsA("TextButton") or control:IsA("TextLabel") or control:IsA("TextBox") then
                control.TextSize = math.max(control.TextSize, 11)
            end
        end

        local items = {}
        local selected = nil
        local catIndex = 1
        local currentCat = CATEGORIES[1]
        local sortIndex = 1
        local loadingMore = false
        local nextCursor = nil
        local requestSeq = 0
        local searchMode = nil
        local searchPages = nil
        local searchCursor = nil
        local activeKeyword = ""
        local localResults = nil
        local cardStrokes = {}
        local previewRotating = false
        local previewLast = nil

        local showCurrentOutfit
        local updatePreview
        local refreshUi
        local runSearch

        local function updateCardSelection()
            for id, stroke in pairs(cardStrokes) do
                local ok, alive = pcall(function() return stroke.Parent ~= nil end)
                if ok and alive then
                    stroke.Transparency = (selected and selected.id == id) and 0 or 1
                end
            end
        end

        local function refreshPreviewButtons()
            local inOutfit = selected ~= nil and isInOutfit(selected.id)
            local currentMode = currentCat.key == "current"
            if not selected then
                applyBtn.Text = "Select an item"
                applyBtn.BackgroundColor3 = CO_CARD
                applyBtn.TextColor3 = CO_MUTED
                removeBtn.TextColor3 = CO_MUTED
            elseif currentMode then
                applyBtn.Text = "Take off"
                applyBtn.BackgroundColor3 = CO_RED
                applyBtn.TextColor3 = CO_TEXT
                removeBtn.TextColor3 = CO_MUTED
            elseif inOutfit then
                applyBtn.Text = "In outfit"
                applyBtn.BackgroundColor3 = CO_GREEN
                applyBtn.TextColor3 = CO_TEXT
                removeBtn.TextColor3 = CO_TEXT
            else
                applyBtn.Text = "Add to outfit"
                applyBtn.BackgroundColor3 = CO_ACCENT
                applyBtn.TextColor3 = CO_TEXT
                removeBtn.TextColor3 = CO_MUTED
            end
        end

        refreshUi = function()
            if uiRoot ~= root then return end
            refreshPreviewButtons()
            local localOn = directVisible
            wearBtn.Text = "Local: " .. (localOn and "ON" or "OFF")
            wearBtn.BackgroundColor3 = localOn and CO_GREEN or CO_CARD
            keepBtn.Text = "Keep: " .. (Keep and "ON" or "OFF")
            keepBtn.BackgroundColor3 = Keep and CO_GREEN or CO_CARD
            toggleStyle(hairBtn, HideOwnHair)
            toggleStyle(headBtn, Headless)
            toggleStyle(legBtn, Korblox)
            resetBtn.Text = "Reset (" .. tostring(outfitCount()) .. ")"
        end

        updatePreview = function()
            if uiRoot ~= root then return end
            if not selected then
                nameLabel.Text = "Select an item"
                metaLabel.Text = ""
                priceLabel.Text = ""
            else
                nameLabel.Text = selected.name or ("Asset #" .. tostring(selected.id))
                metaLabel.Text = kindLabel(selected.assetType) .. "  ·  ID " .. tostring(selected.id)
                local bits = {}
                local creator = tostring(selected.creator or "")
                if creator ~= "" then
                    bits[#bits + 1] = "By: " .. creator
                end
                if selected.worn then
                    bits[#bits + 1] = "Worn now"
                elseif selected.direct then
                    bits[#bits + 1] = "Direct load"
                else
                    bits[#bits + 1] = priceText(selected)
                end
                priceLabel.Text = table.concat(bits, "  ·  ")
            end
            updateCardSelection()
            refreshPreviewButtons()
        end

        compactUiRefresh = function()
            if uiRoot ~= root or not root.Parent then return end
            refreshUi()
            updatePreview()
            if currentCat.key == "current" and not Busy then
                task.defer(function()
                    if uiRoot == root and root.Parent and currentCat.key == "current" and not Busy then
                        showCurrentOutfit()
                    end
                end)
            end
        end

        local function createCard(item)
            local col = ((#grid:GetChildren()) % 2)
            local row = math.floor((#grid:GetChildren()) / 2)
            local card = new("TextButton", {
                Parent = grid,
                Position = UDim2.fromOffset(4 + col * 126, 4 + row * 76),
                Size = UDim2.fromOffset(122, 72),
                BackgroundColor3 = CO_CARD,
                AutoButtonColor = false,
                Text = "",
                BorderSizePixel = 0,
                ClipsDescendants = true,
            }, grid)
            new("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
            local stroke = new("UIStroke", {
                Color = CO_ACCENT,
                Thickness = 2,
                Transparency = (selected and selected.id == item.id) and 0 or 1,
            }, card)
            cardStrokes[item.id] = stroke

            local img = new("ImageLabel", {
                Parent = card,
                Position = UDim2.fromOffset(4, 4),
                Size = UDim2.fromOffset(44, 44),
                BackgroundColor3 = CO_CARD_IMG,
                BorderSizePixel = 0,
                Image = item.noThumb and "" or thumbUrl(item.id, 64),
                ScaleType = Enum.ScaleType.Fit,
            }, card)
            new("UICorner", { CornerRadius = UDim.new(0, 4) }, img)

            local name = new("TextLabel", {
                Parent = card,
                Position = UDim2.fromOffset(52, 3),
                Size = UDim2.fromOffset(66, 38),
                BackgroundTransparency = 1,
                Text = item.name or ("Asset #" .. tostring(item.id)),
                Font = Enum.Font.Gotham,
                TextSize = 11,
                TextColor3 = CO_TEXT,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top,
                ClipsDescendants = true,
            }, card)
            name.TextTruncate = Enum.TextTruncate.AtEnd
            new("TextLabel", {
                Parent = card,
                Position = UDim2.fromOffset(52, 40),
                Size = UDim2.fromOffset(66, 14),
                BackgroundTransparency = 1,
                Text = item.worn and "Worn" or priceText(item),
                Font = Enum.Font.GothamMedium,
                TextSize = 10,
                TextColor3 = CO_ACCENT_LIGHT,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, card)
            new("TextLabel", {
                Parent = card,
                Position = UDim2.fromOffset(4, 55),
                Size = UDim2.fromOffset(114, 16),
                BackgroundTransparency = 1,
                Text = "#" .. tostring(item.id),
                Font = Enum.Font.Gotham,
                TextSize = 10,
                TextColor3 = CO_MUTED,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, card)

            card.MouseEnter:Connect(function()
                card.BackgroundColor3 = CO_CARD_HOVER
            end)
            card.MouseLeave:Connect(function()
                card.BackgroundColor3 = CO_CARD
            end)
            card.MouseButton1Click:Connect(function()
                if uiRoot ~= root then return end
                selected = item
                updatePreview()
            end)
        end

        local function rebuildCards()
            if uiRoot ~= root then return end
            for _, child in ipairs(grid:GetChildren()) do
                pcall(function() child:Destroy() end)
            end
            cardStrokes = {}
            for _, item in ipairs(items) do
                if uiRoot ~= root then return end
                createCard(item)
            end
            if uiRoot == root then
                if #items == 0 and not loadingMore then
                    if emptyLabel.Text == "" then emptyLabel.Text = "Nothing found" end
                    emptyLabel.Visible = true
                elseif not loadingMore then
                    emptyLabel.Visible = false
                end
                moreBtn.Visible = nextCursor ~= nil and not loadingMore
            end
        end

        showCurrentOutfit = function()
            if uiRoot ~= root then return end
            requestSeq += 1
            loadingMore = false
            searchMode = nil
            searchPages = nil
            searchCursor = nil
            nextCursor = nil
            selected = nil
            local list = {}
            local seen = {}
            local function addItem(id, assetType)
                local key = tostring(id or "")
                if key == "" or seen[key] then return end
                seen[key] = true
                local fetched = nil
                pcall(function() fetched = nameOf(key) end)
                list[#list + 1] = {
                    id = key,
                    name = fetched or ("#" .. key),
                    assetType = assetType,
                    price = nil,
                    creator = "",
                    direct = false,
                    worn = true,
                }
            end
            for _, item in ipairs(Description:GetAccessories(true)) do
                local kindName = nil
                pcall(function()
                    kindName = typeof(item.AccessoryType) == "EnumItem" and item.AccessoryType.Name
                        or tostring(item.AccessoryType)
                end)
                addItem(item.AssetId, kindName)
            end
            for _, key in ipairs(BODY_FIELDS) do
                local value = Description[key]
                if type(value) == "number" and value > 0 then
                    addItem(value, key)
                end
            end
            items = list
            emptyLabel.Text = #items == 0 and "You have nothing on right now" or ""
            emptyLabel.Visible = #items == 0
            rebuildCards()
            updatePreview()
            setStatus("Worn now: " .. tostring(#items), true)
        end

        runSearch = function(reset)
            if uiRoot ~= root then return end
            if currentCat.key == "current" then showCurrentOutfit(); return end
            if reset then
                localResults = nil
                requestSeq += 1
                searchPages = nil
                searchCursor = nil
                searchMode = nil
                items = {}
                nextCursor = nil
                selected = nil
                loadingMore = false
            else
                if loadingMore then return end
                local finished = true
                if searchMode == "editor" then
                    finished = not searchPages or pagesFinished(searchPages)
                elseif searchMode == "http" then
                    finished = searchCursor == nil
                elseif searchMode == "local" then
                    finished = not localResults or #items >= #localResults
                end
                if finished then return end
            end
            loadingMore = true
            local seq = requestSeq
            if reset then activeKeyword = trim(searchBox.Text) end
            local keyword = activeKeyword
            local cat = currentCat
            local sortValue = SORTS[sortIndex].value
            if reset then
                emptyLabel.Text = "Loading catalog..."
                emptyLabel.Visible = true
                rebuildCards()
                updatePreview()
                setStatus("Querying catalog...", nil)
            else
                setStatus("Loading more...", nil)
                moreBtn.Visible = false
            end

            task.spawn(function()
                task.wait(reset and 0.24 or 0.05)
                if uiRoot ~= root or seq ~= requestSeq then
                    return
                end
                local okRun, runErr = pcall(function()
                    if reset and keyword:match("^%d+$") then
                        local id = keyword
                        loadingMore = false
                        items = { {
                            id = id,
                            name = "Asset #" .. id,
                            price = nil,
                            creator = "",
                            direct = true,
                        } }
                        nextCursor = nil
                        emptyLabel.Text = ""
                        emptyLabel.Visible = false
                        rebuildCards()
                        setStatus("ID " .. id .. " — item can be added to outfit", true)
                        return
                    end
                    local added = {}
                    local err = nil
                    if reset then
                        local pages, perr, first = editorSearch(cat, sortValue, keyword)
                        if uiRoot ~= root or seq ~= requestSeq then return end
                        if not pages and (perr == "Invalid page from AvatarEditorService" or tostring(perr):find("not a valid member",1,true)) then
                            pages, perr, first = editorSearch(cat, sortValue, keyword, true)
                            if uiRoot ~= root or seq ~= requestSeq then return end
                        end
                        if pages then
                            searchMode = "editor"
                            searchPages = pages
                            added = first
                            nextCursor = not pagesFinished(pages) and "editor" or nil
                        else
                            local res, herr = catalogRequest(cat, sortValue, keyword, nil)
                            if uiRoot ~= root or seq ~= requestSeq then return end
                            if res then
                                searchMode = "http"
                                searchCursor = res.nextCursor
                                nextCursor = res.nextCursor
                                added = res.items
                            else
                                if herr ~= "Catalog HTTP paused" then warn("[Avatar Catalog] Using local items:", cat.key, perr, herr) end
                                searchMode = "local"
                                localResults = localCatalog(cat, keyword, sortValue)
                            end
                        end
                    elseif searchMode == "editor" then
                        local pages = searchPages
                        local ok, advanceErr = pcall(function()
                            pages:AdvanceToNextPageAsync()
                        end)
                        if uiRoot ~= root or seq ~= requestSeq then return end
                        if ok then
                            added, err = editorPageItems(pages)
                            nextCursor = not pagesFinished(pages) and "editor" or nil
                        else
                            err = tostring(advanceErr)
                        end
                    elseif searchMode == "http" then
                        local res, herr = catalogRequest(cat, sortValue, keyword, searchCursor)
                        if uiRoot ~= root or seq ~= requestSeq then return end
                        if res then
                            searchCursor = res.nextCursor
                            nextCursor = res.nextCursor
                            added = res.items
                        else
                            err = herr
                        end
                    elseif searchMode ~= "local" then
                        err = "catalog unavailable"
                    end
                    if searchMode == "local" then
                        local last = math.min(#items+30, #localResults)
                        for i=#items+1,last do added[#added+1] = localResults[i] end
                        nextCursor = last < #localResults and "local" or nil
                    elseif not err and added and #added > 0 then
                        table.insert(recentCatalog,1,added)
                        if #recentCatalog > 12 then table.remove(recentCatalog) end
                    end
                    if uiRoot ~= root or seq ~= requestSeq then
                        return
                    end
                    loadingMore = false
                    if err then
                        if #items == 0 then
                            emptyLabel.Text = "Catalog error: " .. tostring(err)
                            emptyLabel.Visible = true
                        end
                        setStatus("Load error: " .. tostring(err), false)
                        rebuildCards()
                        return
                    end
                    for _, item in ipairs(added) do
                        items[#items + 1] = item
                    end
                    if #items == 0 then
                        emptyLabel.Text = searchMode == "local" and "No local matches. Try an asset ID or retry Search." or "Nothing found"
                        emptyLabel.Visible = true
                    else
                        emptyLabel.Text = ""
                        emptyLabel.Visible = false
                    end
                    rebuildCards()
                    if #items == 0 then
                        setStatus(searchMode == "local" and "Offline catalog - no matches" or "Nothing found", false)
                    elseif searchMode == "local" then
                        setStatus("Offline catalog: " .. #items .. " / " .. #localResults .. " items. Search retries live results.", nil)
                    else
                        setStatus("Items found: " .. tostring(#items)
                            .. (searchMode == "editor" and " (Roblox catalog)" or " (fallback catalog)"), true)
                    end
                end)
                if uiRoot ~= root or seq ~= requestSeq then
                    return
                end
                if not okRun then
                    loadingMore = false
                    if #items == 0 then
                        emptyLabel.Text = "Catalog error: " .. tostring(runErr)
                        emptyLabel.Visible = true
                    end
                    setStatus("Load error: " .. tostring(runErr), false)
                    rebuildCards()
                end
            end)
        end

        --================ UI events ================
        searchBtn.MouseButton1Click:Connect(function()
            runSearch(true)
        end)
        searchBox.FocusLost:Connect(function(enterPressed)
            if enterPressed then
                runSearch(true)
            end
        end)
        sortBtn.MouseButton1Click:Connect(function()
            sortIndex = sortIndex % #SORTS + 1
            sortBtn.Text = "Sort: " .. SORTS[sortIndex].label
            runSearch(true)
        end)
        local function setCategory(index)
            catIndex = ((index - 1) % #CATEGORIES) + 1
            currentCat = CATEGORIES[catIndex]
            catLabel.Text = currentCat.label
            if currentCat.key == "current" then
                showCurrentOutfit()
            else
                runSearch(true)
            end
        end
        catPrev.MouseButton1Click:Connect(function()
            setCategory(catIndex - 1)
        end)
        catNext.MouseButton1Click:Connect(function()
            setCategory(catIndex + 1)
        end)
        moreBtn.MouseButton1Click:Connect(function()
            runSearch(false)
        end)

        applyBtn.MouseButton1Click:Connect(function()
            if Busy then
                setStatus("Wait for the current load to finish", false)
                return
            end
            if not selected then
                setStatus("Select an item in the catalog first", false)
                return
            end
            local item = selected
            local inOutfit = isInOutfit(item.id)
            if currentCat.key == "current" then
                if not inOutfit then
                    setStatus("This item is not in the outfit", false)
                    return
                end
                task.spawn(function()
                    if removeAssetById(item.id) then
                        if uiRoot ~= root then return end
                        showCurrentOutfit()
                    end
                end)
            elseif inOutfit then
                setStatus("Already in outfit: " .. tostring(item.name or ("#" .. item.id)), nil)
            else
                setStatus("Trying on: " .. tostring(item.name or ("#" .. item.id)), nil)
                addAsset(item.id, item)
                task.delay(0.15, function()
                    if uiRoot == root then refreshUi() end
                end)
            end
        end)

        removeBtn.MouseButton1Click:Connect(function()
            if Busy then
                setStatus("Wait for the current load to finish", false)
                return
            end
            if not selected then
                setStatus("Select an item in the catalog first", false)
                return
            end
            local item = selected
            task.spawn(function()
                if removeAssetById(item.id) then
                    if uiRoot ~= root then return end
                    if currentCat.key == "current" then
                        showCurrentOutfit()
                    else
                        updatePreview()
                    end
                end
            end)
        end)

        undoBtn.MouseButton1Click:Connect(function()
            undoOutfit()
        end)
        resetBtn.MouseButton1Click:Connect(function()
            resetOutfit()
        end)

        wearBtn.MouseButton1Click:Connect(function()
            if Busy then
                setStatus("Wait for the current load to finish", false)
                return
            end
            if directVisible then
                directVisible = false
                autoWear = false
                directRestore()
                setStatus("Local wear off, original look restored", true)
            else
                directVisible = true
                autoWear = true
                local ok, err = pcall(directSync)
                if ok then
                    if directError then
                        setStatus("Local wear on - partially applied: " .. tostring(directError), false)
                    else
                        setStatus("Local wear on", true)
                    end
                else
                    setStatus("Local wear failed: " .. tostring(err), false)
                end
            end
            refreshUi()
        end)

        keepBtn.MouseButton1Click:Connect(function()
            Keep = not Keep
            refreshUi()
            saveState()
            if Keep then
                setStatus("Outfit will persist after respawn", true)
            else
                setStatus("Outfit will reset after respawn", nil)
            end
        end)

        local function changeStyle(btn)
            if Busy then
                setStatus("Wait for the current load to finish", false)
                return
            end
            local hair, head, leg = HideOwnHair, Headless, Korblox
            if btn == hairBtn then HideOwnHair = not hair
            elseif btn == headBtn then Headless = not head
            else Korblox = not leg end
            refreshUi()
            if renderDescription(Description:Clone(), false, true) then
                saveState()
            else
                HideOwnHair, Headless, Korblox = hair, head, leg
            end
            if not Alive then return end
            if HideOwnHair then applyOwnHairToCharacter() else restoreOwnHairFromCharacter() end
            refreshUi()
        end
        for _, btn in ipairs({hairBtn, headBtn, legBtn}) do
            btn.Activated:Connect(function() changeStyle(btn) end)
        end

        camResetBtn.MouseButton1Click:Connect(function()
            Angle, Tilt, PanX, PanY, Distance = 0, 0, 0, 0, 1
            cameraFrame()
        end)

        -- preview orbit / zoom
        viewport.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                previewRotating = true
                previewLast = input.Position
            end
        end)
        addUiConn(UserInputService.InputChanged:Connect(function(input)
            if uiRoot ~= root then return end
            if previewRotating
                and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch)
                and previewLast then
                local delta = input.Position - previewLast
                previewLast = input.Position
                Angle += delta.X * 0.012
                Tilt = math.clamp(Tilt + delta.Y * 0.008, -1.15, 1.15)
                cameraFrame()
            end
        end))
        addUiConn(UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if previewRotating then
                    previewRotating = false
                    previewLast = nil
                end
            end
        end))
        viewport.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseWheel then
                Distance = math.clamp(Distance - input.Position.Z * 0.09, 0.48, 2)
                cameraFrame()
            end
        end)

        skinHooks.changed = function()
            if uiRoot == root and root.Parent then
                compactUiRefresh()
            end
        end

        refreshUi()
        updatePreview()
        setStatus("Loading catalog...", nil)
        runSearch(true)

        task.spawn(function()
            task.wait(0.2)
            while Busy do task.wait(0.05) end
            if uiRoot ~= root or not root.Parent or not Alive then return end
            renderDescription(Description:Clone(), false)
            if uiRoot == root then refreshUi() end
        end)

        return root
    end

    local function start()
        if started or not Alive then return end
        started = true
        pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP) end)

        lifeConns[#lifeConns + 1] = LP.CharacterRemoving:Connect(function()
            RestoreOnSpawn = Keep and directVisible
            Busy = false
            directRestore()
            restoreOwnHairFromCharacter()
        end)

        watchOwnHair(Character, lifeConns)

        lifeConns[#lifeConns + 1] = LP.CharacterAdded:Connect(function(newCharacter)
            local restore = RestoreOnSpawn or (Keep and directVisible)
            RestoreOnSpawn = false
            Busy = false
            directRestore()
            restoreOwnHairFromCharacter()
            Character = newCharacter
            watchOwnHair(newCharacter, lifeConns)
            directVisible = restore
            task.spawn(function()
                local hum = newCharacter:WaitForChild("Humanoid", 10)
                if not hum or not Alive or Character ~= newCharacter then return end
                Humanoid = hum
                Rig = hum.RigType
                local ok, applied = pcall(function() return hum:GetAppliedDescription() end)
                if ok and applied then
                    if Original then pcall(function() Original:Destroy() end) end
                    Original = applied
                end
                task.wait(0.25)
                if not Alive or Character ~= newCharacter then return end
                if restore then
                    directVisible = true
                end
                renderDescription(Description:Clone(), false)
                if HideOwnHair and Character == newCharacter then
                    applyOwnHairToCharacter()
                end
            end)
        end)

        local lastDirectSync = 0
        local directResyncing = false
        RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Last.Value, function()
            if not Alive then return end
            syncPreview()
            enforceOwnHairHidden()
            local now = os.clock()
            if now - lastOwnHairSync >= 0.2 then
                lastOwnHairSync = now
                if HideOwnHair then
                    applyOwnHairToCharacter()
                elseif next(OwnHairHidden) ~= nil then
                    restoreOwnHairFromCharacter()
                end
            end
            if not directVisible or Busy or not Character or not Character.Parent then return end
            local char = Character
            for field, entry in pairs(directClothes) do
                local desired = entry.desired
                if desired ~= nil then
                    local spec = DIRECT_CLOTHES[field]
                    local found = false
                    for _, child in ipairs(char:GetChildren()) do
                        if child:IsA(spec.class) then
                            found = true
                            local okGet, current = pcall(function() return child[spec.prop] end)
                            if okGet and current ~= desired then
                                pcall(function() child[spec.prop] = desired end)
                            end
                        end
                    end
                    if not found then
                        local okNew, created = pcall(function() return Instance.new(spec.class) end)
                        if okNew and created then
                            pcall(function() created[spec.prop] = desired end)
                            created.Parent = char
                            entry.inst = created
                        end
                    end
                end
            end
            for field, entry in pairs(directLayered) do
                if entry.desired == "" and directClothes[field] == nil then
                    local spec = DIRECT_CLOTHES[field]
                    if spec then
                        for _, child in ipairs(char:GetChildren()) do
                            if child:IsA(spec.class) then
                                local okGet, current = pcall(function() return child[spec.prop] end)
                                if okGet and current ~= "" then
                                    pcall(function() child[spec.prop] = "" end)
                                end
                            end
                        end
                    end
                end
            end
            for inst, saved in pairs(directHidden) do
                if inst.Parent then
                    if saved.decor then
                        if inst.Transparency ~= 1 then
                            pcall(function() inst.Transparency = 1 end)
                        end
                    else
                        if inst.Transparency ~= 1 then
                            pcall(function() inst.Transparency = 1 end)
                        end
                        if inst.LocalTransparencyModifier ~= 1 then
                            pcall(function() inst.LocalTransparencyModifier = 1 end)
                        end
                    end
                end
            end
            if now - lastDirectSync >= 0.2 and not directResyncing then
                lastDirectSync = now
                directResyncing = true
                task.spawn(function()
                    pcall(directSync, true)
                    directResyncing = false
                end)
            end
        end)
        renderBound = true

        if HideOwnHair then
            applyOwnHairToCharacter()
        end
        -- attach() schedules the initial preview once the viewport exists.
    end

    local function destroy()
        if not Alive and not started then return end
        Alive = false
        started = false
        if renderBound then
            pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP) end)
            renderBound = false
        end
        for _, c in ipairs(lifeConns) do pcall(function() c:Disconnect() end) end
        table.clear(lifeConns)
        disconnectUiConns()
        pcall(clearOverlay)
        pcall(restoreOwnHairFromCharacter)
        pcall(function() saveState() end)
        if uiRoot then
            pcall(function() uiRoot:Destroy() end)
            uiRoot = nil
        end
    end

    return {
        attach = attach,
        start = start,
        destroy = destroy,
        applyMenuStyle = function()
            local previous = CO_ACCENT
            CO_ACCENT, CO_ACCENT_LIGHT = AvatarMenuStyle.accent, AvatarMenuStyle.accent
            if not uiRoot then return end
            for _, inst in ipairs(uiRoot:GetDescendants()) do
                for _, prop in ipairs({ "BackgroundColor3", "TextColor3", "BorderColor3", "ScrollBarImageColor3", "Color" }) do
                    pcall(function() if inst[prop] == previous then inst[prop] = CO_ACCENT end end)
                end
            end
        end,
    }
end

local FISCH_SKIES = {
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

local FISCH_WORLD_PRESETS = {
        { name = 'Aurora', brightness = 0.01, contrast = 0.09, saturation = 0.08,
          bloom = true, bloomIntensity = 0.32, bloomSpread = 29, bloomThreshold = 1.12, softness = 0.12,
          color = Color3.fromRGB(163,255,235), tintStrength = 0.32,
          ambientOn = true, ambient = Color3.fromRGB(85,88,147), outdoorOn = true, outdoor = Color3.fromRGB(126,201,195) },
        { name = 'Golden hour', brightness = 0.03, contrast = 0.07, saturation = 0.06,
          bloom = true, bloomIntensity = 0.28, bloomSpread = 34, bloomThreshold = 1.08, softness = 0.18,
          color = Color3.fromRGB(255,211,168), tintStrength = 0.38,
          ambientOn = true, ambient = Color3.fromRGB(132,94,111), outdoorOn = true, outdoor = Color3.fromRGB(218,171,123) },
        { name = 'Moonlit violet', brightness = -0.04, contrast = 0.13, saturation = -0.14,
          bloom = true, bloomIntensity = 0.39, bloomSpread = 19, bloomThreshold = 0.96, softness = 0.08,
          color = Color3.fromRGB(178,188,255), tintStrength = 0.47,
          ambientOn = true, ambient = Color3.fromRGB(79,61,122), outdoorOn = true, outdoor = Color3.fromRGB(111,148,207) },
        { name = "Acid green (default)", brightness = -0.025, contrast = 0.12, saturation = -0.18,
          bloom = true, bloomIntensity = 0.45, bloomSpread = 22, bloomThreshold = 1.05, softness = 0.35,
          color = Color3.fromRGB(190, 255, 60), tintStrength = 0.78,
          ambientOn = true, ambient = Color3.fromRGB(120, 170, 50), outdoorOn = true, outdoor = Color3.fromRGB(160, 205, 70) },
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

-- World/player visuals: independent from the fishing master switch.
local function createVisuals(deps)
    local cfg, lighting, player = deps.cfg, deps.Lighting, deps.Player
    local make = deps.new or Instance.new
    local saved, effects, playerEffects = {}, {}, {}
    local stopped, lastCharacter = false, nil
    local status = { world = "Off", player = "Off" }

    local function override(inst, key, value, on)
        local props = saved[inst]
        if on then
            if not props then props = {}; saved[inst] = props end
            if props[key] == nil then props[key] = { value = inst[key] } end
            inst[key] = value
        elseif props and props[key] then
            inst[key] = props[key].value
            props[key] = nil
            if not next(props) then saved[inst] = nil end
        end
    end
    local function clearOwned(list)
        for key, inst in pairs(list) do
            pcall(function() inst:Destroy() end)
            list[key] = nil
        end
    end
    local function effect(key, class, parent, on)
        local old = effects[key]
        if not on then
            if old then old:Destroy(); effects[key] = nil end
            return nil
        end
        if not old or not old.Parent then
            old = make(class)
            old.Name = "FischVisual_" .. key
            old.Parent = parent
            effects[key] = old
        end
        return old
    end
    local function worldStep()
        local w = cfg.world
        local on = w.on == true
        local cc = effect("Color", "ColorCorrectionEffect", lighting, on)
        if cc then
            cc.Brightness, cc.Contrast, cc.Saturation = w.brightness, w.contrast, w.saturation
            cc.TintColor = Color3.new(1, 1, 1):Lerp(w.color, w.tintStrength)
        end
        local bloom = effect("Bloom", "BloomEffect", lighting, on and w.bloom)
        if bloom then
            bloom.Intensity, bloom.Size, bloom.Threshold = w.bloomIntensity, w.bloomSpread, w.bloomThreshold
        end
        local blur = effect("Softness", "BlurEffect", lighting, on and w.softness > 0)
        if blur then blur.Size = w.softness * 12 end
        override(lighting, "Ambient", w.ambient, on and w.ambientOn)
        override(lighting, "OutdoorAmbient", w.outdoor, on and w.outdoorOn)
        override(lighting, "Brightness", 2, on and w.fullbright)
        override(lighting, "GlobalShadows", false, on and w.fullbright)
        override(lighting, "ClockTime", w.clock, on and w.clockOn)
        override(lighting, "FogColor", w.fogColor, on and w.fogOn and not w.noFog)
        override(lighting, "FogStart", w.noFog and 100000 or w.fogStart, on and (w.fogOn or w.noFog))
        override(lighting, "FogEnd", w.noFog and 1000000 or math.max(w.fogStart + 1, w.fogEnd), on and (w.fogOn or w.noFog))
        local atmospheres = {}
        for _, inst in ipairs(lighting:GetChildren()) do
            if inst:IsA("Atmosphere") then
                atmospheres[inst] = true
                override(inst, "Density", 0, on and w.noFog)
                override(inst, "Haze", 0, on and w.noFog)
            end
        end
        -- Restore objects removed/reparented by the game as well.
        local orphaned = {}
        for inst in pairs(saved) do
            if inst ~= lighting and inst:IsA("Atmosphere") and not atmospheres[inst] then orphaned[#orphaned + 1] = inst end
        end
        for _, inst in ipairs(orphaned) do
            pcall(override, inst, "Density", 0, false)
            pcall(override, inst, "Haze", 0, false)
        end
        local skyOn = on and w.nebula
        -- Override each existing Sky in place; never detach game-owned instances.
        local skies = {}
        for _, inst in ipairs(lighting:GetChildren()) do
            if inst:IsA("Sky") and inst ~= effects.Sky then skies[#skies + 1] = inst end
        end
        local ownSky = effect("Sky", "Sky", lighting, skyOn and #skies == 0)
        local palette = deps.palettes[math.clamp(math.floor(w.nebulaPalette), 1, #deps.palettes)]
        if ownSky then
            for key, value in pairs(palette.faces) do ownSky[key] = value end
            ownSky.StarCount = w.nebulaStars
        end
        for _, sky in ipairs(skies) do
            for key, value in pairs(palette.faces) do override(sky, key, value, skyOn) end
            override(sky, "StarCount", w.nebulaStars, skyOn)
        end
        local removedSkies = {}
        for inst in pairs(saved) do
            if inst:IsA("Sky") and inst.Parent ~= lighting then removedSkies[#removedSkies + 1] = inst end
        end
        for _, sky in ipairs(removedSkies) do
            local props = saved[sky]
            for key, entry in pairs(props) do pcall(function() sky[key] = entry.value end) end
            saved[sky] = nil
        end
        status.world = on and "Active (local Lighting)" or "Off / restored"
    end
    local function playerStep()
        local p, char = cfg.player, player.Character
        if char ~= lastCharacter then clearOwned(playerEffects); lastCharacter = char end
        if not char then status.player = "Waiting for character"; return end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then clearOwned(playerEffects); status.player = "HumanoidRootPart missing"; return end
        if p.highlight then
            local h = playerEffects.Highlight
            if not h then
                h = make("Highlight"); h.Name = "FischPlayerHighlight"; h.Adornee = char
                h.Parent = char; playerEffects.Highlight = h
            end
            h.FillColor, h.OutlineColor = p.color, p.color
            h.FillTransparency = p.fill
            h.DepthMode = Enum.HighlightDepthMode.Occluded
        elseif playerEffects.Highlight then playerEffects.Highlight:Destroy(); playerEffects.Highlight = nil end
        if p.light then
            local light = playerEffects.Light
            if not light then
                light = make("PointLight"); light.Name = "FischPlayerLight"; light.Parent = root; playerEffects.Light = light
            end
            light.Color, light.Brightness, light.Range = p.color, p.lightBrightness, p.lightRange
        elseif playerEffects.Light then playerEffects.Light:Destroy(); playerEffects.Light = nil end
        if p.smoke then
            local smoke = playerEffects.Smoke
            if not smoke then
                smoke = make("Smoke"); smoke.Name = "FischPlayerSmoke"; smoke.Parent = root; playerEffects.Smoke = smoke
            end
            smoke.Color, smoke.Opacity, smoke.Size, smoke.RiseVelocity = p.color, p.smokeOpacity, p.smokeSize, 3
        elseif playerEffects.Smoke then playerEffects.Smoke:Destroy(); playerEffects.Smoke = nil end
        status.player = (p.highlight or p.light or p.smoke) and "Active (local player)" or "Off"
    end
    local function stop()
        if stopped then return end
        stopped = true
        clearOwned(effects); clearOwned(playerEffects)
        for inst, props in pairs(saved) do
            for key, entry in pairs(props) do pcall(function() inst[key] = entry.value end) end
        end
        table.clear(saved)
    end
    return {
        step = function()
            if stopped then return end
            local ok, err = pcall(worldStep)
            if not ok then status.world = "Error: " .. tostring(err) end
            ok, err = pcall(playerStep)
            if not ok then status.player = "Error: " .. tostring(err) end
        end,
        stop = stop, status = status,
    }
end

local VisualCfg = {
    world = {
        on = false, brightness = -0.025, contrast = 0.12, saturation = -0.18,
        color = Color3.fromRGB(160, 255, 120), tintStrength = 0.4,
        bloom = false, bloomIntensity = 0.45, bloomSpread = 22, bloomThreshold = 1.05, softness = 0,
        ambientOn = false, ambient = Color3.fromRGB(90, 160, 60),
        outdoorOn = false, outdoor = Color3.fromRGB(140, 200, 90),
        fogOn = false, fogColor = Color3.fromRGB(141, 115, 193), fogStart = 0, fogEnd = 1000,
        noFog = false, fullbright = false, clockOn = false, clock = 14,
        nebula = false, nebulaPalette = 1, nebulaStars = 3000,
    },
    player = {
        highlight = false, light = false, smoke = false, color = Color3.fromRGB(190, 162, 255),
        fill = 0.65, lightBrightness = 2, lightRange = 16, smokeOpacity = 0.3, smokeSize = 3,
    },
}
local Visuals, avatarEditor = nil, nil

local function addVisualMenus(worldTab, playerTab, avatarTab)
    local w, p = VisualCfg.world, VisualCfg.player
    local worldControls = {}
    local function controls(tab, name, side)
        return tab:Section({ Name = name, Side = side })
    end
    local function toggle(sec, name, key, config, prefix)
        local item = sec:Toggle({ Name = name, Flag = prefix .. key, Value = config[key], Callback = function(v) config[key] = v == true end })
        if config == w then worldControls[key] = { item = item } end
        return item
    end
    local function slider(sec, name, key, config, prefix, lo, hi, precision)
        local item = sec:Slider({ Name = name, Flag = prefix .. key, Value = config[key], Min = lo, Max = hi, Precise = precision,
            Callback = function(v) if type(v) == "number" and v == v then config[key] = math.clamp(v, lo, hi) end end })
        if config == w then worldControls[key] = { item = item } end
        return item
    end
    local function color(sec, name, key, config, prefix)
        local item = sec:Colorpicker({ Name = name, Flag = prefix .. key, Value = hsvTable(config[key]),
            Callback = function(_, v) if typeof(v) == "Color3" then config[key] = v end end })
        if config == w then worldControls[key] = { item = item, color = true } end
        return item
    end
    local a = controls(worldTab, "World FX", "Left")
    toggle(a, "World FX", "on", w, "world_")
    slider(a, "Brightness", "brightness", w, "world_", -1, 1, 3)
    slider(a, "Contrast", "contrast", w, "world_", -1, 1, 2)
    slider(a, "Saturation", "saturation", w, "world_", -1, 1, 2)
    color(a, "Tint color", "color", w, "world_")
    slider(a, "Tint strength", "tintStrength", w, "world_", 0, 1, 2)
    local lens = controls(worldTab, "Lens FX", "Left")
    toggle(lens, "Bloom", "bloom", w, "world_")
    slider(lens, "Bloom intensity", "bloomIntensity", w, "world_", 0, 1, 2)
    slider(lens, "Bloom spread", "bloomSpread", w, "world_", 0, 100, 0)
    slider(lens, "Bloom threshold", "bloomThreshold", w, "world_", 0, 2, 2)
    slider(lens, "Glass softness", "softness", w, "world_", 0, 1, 2)
    local env = controls(worldTab, "Ambient / time", "Right")
    toggle(env, "Ambient override", "ambientOn", w, "world_")
    color(env, "Ambient tint", "ambient", w, "world_")
    toggle(env, "Outdoor override", "outdoorOn", w, "world_")
    color(env, "Outdoor tint", "outdoor", w, "world_")
    toggle(env, "Fullbright", "fullbright", w, "world_")
    toggle(env, "Time override", "clockOn", w, "world_")
    slider(env, "Clock time", "clock", w, "world_", 0, 24, 1)
    local fog = controls(worldTab, "Fog", "Right")
    toggle(fog, "Fog override", "fogOn", w, "world_")
    color(fog, "Fog color", "fogColor", w, "world_")
    slider(fog, "Fog start", "fogStart", w, "world_", 0, 1000, 0)
    slider(fog, "Fog end", "fogEnd", w, "world_", 10, 5000, 0)
    toggle(fog, "No fog / atmosphere haze", "noFog", w, "world_")
    local sky = controls(worldTab, "Nebula sky", "Right")
    toggle(sky, "Nebula sky", "nebula", w, "world_")
    local names = {}
    for i, palette in ipairs(FISCH_SKIES) do names[i] = palette.name end
    sky:Dropdown({ Name = "Sky palette", Flag = "world_nebulaPalette", List = singleSelectList(names, 1, function(i) w.nebulaPalette = i end) })
    slider(sky, "Stars", "nebulaStars", w, "world_", 0, 5000, 0)
    sky:Label({ Text = "Six sky palettes copied from Miku_fixed.lua. Local Lighting only; game-owned Sky/Atmosphere settings restored on disable." })
    local palettes = controls(worldTab, "Palettes (from SCP World)", "Left")
    for _, preset in ipairs(FISCH_WORLD_PRESETS) do
        palettes:Button({ Name = preset.name, Callback = function()
            for key, value in pairs(preset) do
                if key ~= "name" then
                    w[key] = value
                    local control = worldControls[key]
                    if control then control.item:SetValue(control.color and hsvTable(value) or value) end
                end
            end
        end })
    end
    palettes:Label({ Text = "Nine original palettes. Enable World FX to preview. No game Lighting hooks or read masking." })

    local body = controls(playerTab, "Player FX", "Left")
    color(body, "Effect color", "color", p, "player_")
    toggle(body, "Body highlight", "highlight", p, "player_")
    slider(body, "Fill transparency", "fill", p, "player_", 0, 1, 2)
    toggle(body, "Player light", "light", p, "player_")
    slider(body, "Light brightness", "lightBrightness", p, "player_", 0, 10, 1)
    slider(body, "Light range", "lightRange", p, "player_", 1, 60, 0)
    local smoke = controls(playerTab, "Smoke", "Right")
    toggle(smoke, "Player smoke", "smoke", p, "player_")
    slider(smoke, "Smoke opacity", "smokeOpacity", p, "player_", 0, 1, 2)
    slider(smoke, "Smoke size", "smokeSize", p, "player_", 0.1, 20, 1)
    smoke:Label({ Text = "Local effects; reapplied after respawn. Fishing master switch does not control visuals." })
    local status = controls(playerTab, "Diagnostics", "Right")
    status:Button({ Name = "Print visual status", Callback = function()
        if Visuals then log(Visuals.status.world .. " | " .. Visuals.status.player) end
    end })

    -- The original SCP avatar catalog editor, not a replacement HumanoidDescription UI.
    avatarTab.Build = function(parent)
        local holder = Instance.new("Frame")
        holder.Name = "FischAvatarChanger"
        holder.Size = UDim2.fromScale(1, 1)
        holder.BackgroundTransparency = 1
        holder.Parent = parent
        local ok, err = pcall(function()
            if not avatarEditor then avatarEditor = buildFischAvatarEditor() end
            avatarEditor.attach(holder)
            avatarEditor.start()
        end)
        if not ok then
            holder:ClearAllChildren()
            local label = Instance.new("TextLabel")
            label.Size = UDim2.fromScale(1, 1); label.BackgroundTransparency = 1
            label.TextWrapped = true; label.TextColor3 = Color3.fromRGB(236, 96, 108)
            label.Text = "Avatar editor: " .. tostring(err); label.Parent = holder
            if avatarEditor then pcall(avatarEditor.destroy); avatarEditor = nil end
        end
        return holder
    end
end


local RodStateNames = {
    [0] = "Destroyed", [1] = "Unequipped", [2] = "Equipping",
    [3] = "Equipped", [4] = "Casting", [5] = "Searching",
    [6] = "Shaking", [7] = "Hooking", [8] = "Reeling", [9] = "Caught",
}
local ST_DESTROYED, ST_UNEQUIPPED, ST_EQUIPPING, ST_EQUIPPED = 0, 1, 2, 3
local ST_CASTING, ST_SEARCHING, ST_LURING, ST_PREREEL = 4, 5, 6, 7
local ST_REELING, ST_FINISHED = 8, 9
local SIM_DT = 1 / 120

-- Measured third-party fishing volumes / landing spots (xividhub AutoFish ISLANDS & DEEP_SPOTS).
-- Not measured in this environment; treated as reference data and validated at runtime.
local ISLANDS = {
    { name = "Moosewood",        zone = "Moosewood Ocean", x = 489,  y = 98,  z = 178,
      mode = "shore", sx = 509,   sy = 172, sz = 178  },
    { name = "Roslit Bay",        zone = "Roslit Bay",      x = -1521, y = 100, z = 518,
      mode = "shore", sx = -1461, sy = 135, sz = 622  },
    { name = "Roslit Pond",       zone = "Roslit Pond",     x = -1761, y = 134, z = 596,
      mode = "shore", sx = -1751, sy = 129, sz = 613  },
    { name = "Mushgrove",         zone = "Mushgrove Water", x = 2525, y = 119, z = -776,
      mode = "shore", sx = 2525,  sy = 130, sz = -756 },
    { name = "Sunstone Island",   zone = "Sunstone",        x = -846, y = 111, z = -1222,
      mode = "shore", sx = -856,  sy = 130, sz = -1205 },
    { name = "Terrapin Island",   zone = "Terrapin Ocean",  x = 8,    y = 56,  z = 1861,
      mode = "shore", sx = 25,    sy = 152, sz = 1871  },
    { name = "Forsaken Shores",   zone = "Forsaken Shores", x = -2420, y = 114, z = 1440,
      mode = "shore", sx = -2400, sy = 147, sz = 1440  },
    { name = "Lost Jungle",       zone = "Lost Jungle",     x = -2521, y = 127, z = -2092,
      mode = "shore", sx = -2504, sy = 172, sz = -2082 },
    { name = "The Arch",          zone = "The Arch",        x = 1055, y = 108, z = -1191,
      mode = "shore", sx = 1045,  sy = 298, sz = -1208 },
    { name = "Castaway Cliffs",   zone = "Castaway Cliffs", x = 601,  y = 145, z = -1859,
      mode = "shore", sx = 621,   sy = 139, sz = -1859 },
}
local DEEP_SPOTS = {
    { name = "Scallop Ocean",     zone = "Scallop Ocean",    x = 23,   y = 99,   z = 739,
      mode = "water", wy = 103 },
    { name = "Deep Ocean",        zone = "Deep Ocean",       x = 1978, y = 40,   z = 1150,
      mode = "water", wy = 102 },
    { name = "Grand Reef",        zone = "Grand Reef",       x = -3577, y = 12,  z = 542,
      mode = "water", wy = 153 },
    { name = "Atlantis",          zone = "Atlantean Storm",  x = -3496, y = 12,  z = 314,
      mode = "water", wy = 102 },
    { name = "Desolate Deep",     zone = "Desolate Deep",    x = -1561, y = -291, z = -2825,
      mode = "water", wy = 102 },
    { name = "Living Garden",     zone = "Living Garden",    x = -2443, y = -306, z = -2904,
      mode = "water", wy = 99 },
    { name = "Toxic Grove",       zone = "Toxic Grove",      x = -2564, y = -329, z = -2238,
      mode = "water", wy = 161 },
    { name = "Vertigo",           zone = "Vertigo",          x = -71,  y = -749, z = 1204,
      mode = "water", wy = 102 },
    { name = "The Depths",        zone = "The Depths",       x = 841,  y = -770, z = 1246,
      mode = "water", wy = 102 },
    { name = "Enchanted Crevice", zone = "Enchanted Crevice", x = 775, y = -778, z = -437,
      mode = "water", wy = 100 },
    { name = "Mineshaft",         zone = "Mineshaft",        x = -685, y = -871, z = -110,
      mode = "shore", sx = -485,  sy = 159, sz = -456 },
    { name = "Keepers Altar",     zone = "Keepers Altar",    x = 1330, y = -881, z = -129,
      mode = "shore", sx = 637,   sy = 161, sz = 271  },
}
local SPOT_BY_NAME = {}
local SPOT_NAMES = {}
for _, list in ipairs({ ISLANDS, DEEP_SPOTS }) do
    for _, e in ipairs(list) do
        SPOT_BY_NAME[e.name] = e
        SPOT_NAMES[#SPOT_NAMES + 1] = e.name
    end
end
local WATER_Y = 126
local SPOT_FILE = "spots.json"
local CHAM_MATERIALS = { "Neon", "Glass", "SmoothPlastic", "Metal", "Marble", "Granite", "Wood", "Slate", "Ice", "ForceField" }

local function createEngine(deps)
    local cfg = deps.cfg or {}
    local diag = deps.diag or {}
    local getApiFn = deps.getApi or function() return nil end
    local RS = deps.ReplicatedStorage
    local WS = deps.Workspace
    local LPd = deps.Player or deps.LP
    local fs = deps.fs or {}
    local folder = deps.folder or "FischHub"

    local S = {
        conns = {},
        reelDir = 0, reelFlipAt = 0, reelMouse = false, reelSeen = 0,
        reelProg = 0, reelOnBar = false, reelPerfect = true, reelAssist = false,
        reelFish = "", assistList = {}, assistErr = "",
        dial = nil, dialMiss = 0, shakeAt = 0, shakeErr = "",
        castAt = 0, tries = 0, hookAt = 0, equipAt = 0, castPath = "", castErr = "",
        castInFlight = false, castPending = false, castSentAt = 0, castTool = nil,
        castCycleActive = false, castFault = false,
        chargeHeld = false, chargeAt = 0, chargeSeen = false, chargeTool = nil, chargeLatched = false,
        fastReelAt = 0, fastReelErr = "",
        sellAt = 0, baitAt = 0, anglerAt = 0, anglers = {}, caught0 = 0,
        baits = {}, baitMsg = "", baitEquipMsg = "",
        status = "Disabled", note = "",
        floatTop = 0, floatAt = 0, floatMsg = "",
        settleGen = 0,
        learned = {}, spotsMsg = "",
        rodChamSaved = {}, bodyChamSaved = {},
        radarSaved = {}, radarMsg = "",
        antiAfk = false, hookInstalled = false, hookErr = "",
        chamTick = -100, radarTick = -100,
        modulesTried = false, modAttemptAt = -1e9, modErr = "",
        stopped = false,
    }
    local PATCH = { token = nil, wrapper = nil, startReelOrig = nil }
    local ctl = { ReelController = nil, FishingRodController = nil, DataController = nil }

    local function now()
        if deps.clock then return deps.clock() end
        return os.clock()
    end
    local function logf(fmt, ...)
        local ok, msg = pcall(string.format, fmt, ...)
        local line = ok and msg or tostring(fmt)
        if deps.log then pcall(deps.log, line) end
    end
    local function notify(title, text)
        if type(deps.notify) == "function" then pcall(deps.notify, title, text) end
    end
    local function setStatus(text, note)
        S.status = tostring(text or "")
        if note ~= nil then S.note = tostring(note) end
    end
    local function stateName(s)
        return RodStateNames[s] or ("?" .. tostring(s))
    end
    local function findChild(root, name)
        if not root then return nil end
        local ok, c = pcall(function() return root:FindFirstChild(name) end)
        if ok then return c end
        return nil
    end
    local function findPath(root, names)
        local cur = root
        for _, n in ipairs(names) do
            cur = findChild(cur, n)
            if not cur then return nil end
        end
        return cur
    end
    local function isA(inst, class)
        if not inst then return false end
        local ok, r = pcall(function() return inst:IsA(class) end)
        return ok and r == true
    end

    --==========================================================
    -- game modules (lazy, never blocks boot)
    --==========================================================
    local function requireModule(name)
        if type(deps.controllers) == "table" and deps.controllers[name] ~= nil then
            return deps.controllers[name], nil
        end
        local lc = findPath(RS, { "client", "legacyControllers" })
        local mod = lc and findChild(lc, name)
        if not mod then return nil, "client.legacyControllers." .. name .. " missing" end
        local ok, res = pcall(function() return require(mod) end)
        if not ok then return nil, "require " .. name .. ": " .. tostring(res) end
        if type(res) ~= "table" then return nil, name .. " did not return a table" end
        return res, nil
    end

    local function loadModules(force)
        local t = now()
        if not force and S.modulesTried and (t - S.modAttemptAt) < 5 then return end
        S.modAttemptAt = t
        S.modulesTried = true
        local errs = {}
        for _, name in ipairs({ "ReelController", "FishingRodController", "DataController" }) do
            local mod, err = requireModule(name)
            if mod then
                ctl[name] = mod
            else
                ctl[name] = ctl[name] or nil
                errs[#errs + 1] = tostring(err)
            end
        end
        S.modErr = table.concat(errs, "; ")
    end

    --==========================================================
    -- rod / equip
    --==========================================================
    local function getTool()
        local ch = LPd and LPd.Character
        if not ch then return nil end
        local ok, tool = pcall(function() return ch:FindFirstChildWhichIsA("Tool") end)
        if ok and tool then return tool end
        local ok2, kids = pcall(function() return ch:GetChildren() end)
        if ok2 and type(kids) == "table" then
            for _, c in ipairs(kids) do
                if isA(c, "Tool") then return c end
            end
        end
        return nil
    end

    local function rodTool()
        local tool = getTool()
        if not tool then return nil end
        if findChild(tool, "handle") then return tool end
        return nil
    end

    local function rodState()
        local tool = getTool()
        if not tool then return nil, nil end
        local st = findPath(tool, { "values", "state" })
        if st and isA(st, "IntValue") then
            return tonumber(st.Value), tool
        end
        local rc = ctl.FishingRodController
        if type(rc) == "table" and type(rc.GetRod) == "function" then
            local ok, rod = pcall(rc.GetRod)
            if ok and rod and type(rod.State) == "number" then
                return rod.State, tool
            end
        end
        return nil, tool
    end

    local function equipRod()
        local ch = LPd and LPd.Character
        if not ch then return false end
        if rodTool() then return true end
        local backpack = nil
        local okB, bp = pcall(function() return LPd:FindFirstChildOfClass("Backpack") end)
        if okB then backpack = bp end
        if not backpack then backpack = findChild(ch, "Backpack") end
        if not backpack then return false end
        local okH, hum = pcall(function() return ch:FindFirstChildOfClass("Humanoid") end)
        if not okH or not hum then return false end
        local preferred = nil
        pcall(function() preferred = LPd:GetAttribute("CurrentRod") end)
        local first, rest = nil, {}
        local okC, items = pcall(function() return backpack:GetChildren() end)
        if not okC or type(items) ~= "table" then return false end
        for _, item in ipairs(items) do
            if isA(item, "Tool") and findChild(item, "handle") then
                if preferred and item.Name == preferred then
                    first = first or item
                else
                    rest[#rest + 1] = item
                end
            end
        end
        local pick = first or rest[1]
        if not pick then return false end
        local okE = pcall(function() hum:EquipTool(pick) end)
        return okE
    end

    --==========================================================
    -- cast engine (xividhub RF first, xataxell rod.events.cast fallback)
    --==========================================================
    local function castRemote()
        if S.stopped then return false, "Engine stopped", "none" end
        if S.castInFlight then return false, "Cast request already in flight", "busy" end
        local power = cfg.PerfectCast and 1 or tonumber(cfg.CastPower) or 1
        if power ~= power then return false, "Invalid cast power", "none" end
        power = clamp(power, 0, 1)
        local rf = findPath(RS, { "packages", "Net", "RF/FishingRod/Cast" })
        if rf then
            S.castInFlight = true
            local ok, res = pcall(function() return rf:InvokeServer(power, false) end)
            S.castInFlight = false
            if not ok then return false, "RF/FishingRod/Cast error: " .. tostring(res), "rf" end
            if res == true then return true, "RF/FishingRod/Cast", "rf" end
            return false, "RF/FishingRod/Cast rejected: " .. tostring(res), "rf"
        end
        local tool = rodTool()
        local ev = tool and findPath(tool, { "events", "cast" })
        if ev then
            S.castInFlight = true
            local ok, err = pcall(function() ev:FireServer(power * 100, 1) end)
            S.castInFlight = false
            if ok then return true, "rod.events.cast", "cast_event" end
            return false, "rod.events.cast error: " .. tostring(err), "cast_event" end
        return false, "Cast remote missing: packages.Net['RF/FishingRod/Cast'] and rod.events.cast not found", "none"
    end

    local function castMeter()
        local char = LPd and LPd.Character
        local root = findChild(char, "HumanoidRootPart")
        local power = findChild(root, "power")
        local meter = findChild(power, "powerbar")
        local bar, green = findChild(meter, "bar"), findChild(meter, "green")
        if not meter or not bar or not green then return nil end
        local ok, visible = pcall(function()
            return power.Enabled and meter.Visible and bar.Visible and green.Visible
                and meter.AbsoluteSize.Y > 0 and green.AbsoluteSize.Y > 0
        end)
        if ok and visible then return meter, bar, green end
        return nil
    end
    local function releaseCharge(reason, fault)
        if S.chargeHeld then
            local release = getApiFn("mouse1release")
            local ok, err = false, "mouse1release unavailable"
            if release then ok, err = pcall(release) end
            if not ok then
                S.castErr = "Release failed; release LMB manually: " .. tostring(err)
                S.castFault = true
                return false
            end
        end
        S.chargeHeld, S.chargeLatched = false, true
        S.castAt = now()
        if fault then
            S.castFault, S.castPending, S.castErr = true, false, reason
        else
            S.castPending, S.castSentAt, S.castErr = true, now(), ""
        end
        S.note = reason
        return true
    end
    local function beginCharge()
        if S.chargeHeld then return false, "Charge already held", "charge_meter" end
        local press, release = getApiFn("mouse1press"), getApiFn("mouse1release")
        if not press or not release then return false, "Perfect meter requires mouse1press + mouse1release", "charge_meter" end
        local active = getApiFn("iswindowactive")
        if active then local ok, yes = pcall(active); if not ok or not yes then return false, "Focus Roblox before charging", "charge_meter" end end
        S.chargeHeld, S.chargeAt, S.chargeSeen = true, now(), false
        S.chargeTool, S.chargeLatched = rodTool(), false
        local ok, err = pcall(press)
        if not ok then releaseCharge("Mouse press failed: " .. tostring(err), true); return false, tostring(err), "charge_meter" end
        return true, "LMB held; waiting for real green cast meter", "charge_meter"
    end
    local function chargeStep()
        if S.stopped then return end
        local meter, bar, green = castMeter()
        -- Also assist a manual LMB hold when Perfect cast is enabled (Master may remain off).
        local down = false
        local input = deps.UserInputService
        if not input then pcall(function() input = game:GetService("UserInputService") end) end
        if input then pcall(function() down = input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end) end
        if not meter and not down then S.chargeLatched = false end
        if not S.chargeHeld and (cfg.PerfectCast or cfg.AutoPerfectCast) and not S.castFault and not S.chargeLatched and meter and down then
            if not getApiFn("mouse1release") then S.castErr = "mouse1release unavailable"; return end
            S.chargeHeld, S.chargeSeen, S.chargeAt, S.chargeTool = true, true, now(), rodTool()
            S.chargeEdge, S.chargeSampleAt = nil, nil
        end
        if not S.chargeHeld then return end
        if not (cfg.PerfectCast or cfg.AutoPerfectCast) or rodTool() ~= S.chargeTool then
            releaseCharge("Charge cancelled: option disabled or rod changed", true); return
        end
        local active = getApiFn("iswindowactive")
        if active then
            local ok, yes = pcall(active)
            if not ok or not yes then releaseCharge("Charge cancelled: window lost focus", true); return end
        end
        if now() - S.chargeAt > 6 then releaseCharge("Charge timeout; automatic casting paused", true); return end
        if not meter then
            if S.chargeSeen then releaseCharge("Cast meter disappeared before target", true) end
            return
        end
        S.chargeSeen = true
        local edge, top, height = bar.AbsolutePosition.Y, green.AbsolutePosition.Y, green.AbsoluteSize.Y
        local center = top + height * 0.5
        local previous = S.chargeEdge
        local previousAt = S.chargeSampleAt
        local lead = clamp(tonumber(cfg.CastReleaseLead) or 0, 0, 0.1)
        local projected = edge
        if previous and previousAt and now() > previousAt then
            projected = edge + (edge - previous) / (now() - previousAt) * lead
        end
        S.chargeEdge, S.chargeSampleAt = edge, now()
        local inside = edge >= top and edge <= top + height
        local crossing = previous and previous > center and projected <= center
        if inside or crossing then
            S.castPath = "charge_meter"
            releaseCharge("Released LMB at green cast marker (Perfect rating must be checked in-game)", false)
        end
    end

    local function castStep()
        if S.chargeHeld then return end
        if (cfg.PerfectCast or cfg.AutoPerfectCast) and deps.canCharge and not deps.canCharge() then
            S.note = "Close menu to start the LMB charge"
            return
        end
        if S.stopped or S.castInFlight then return end
        local state, tool = rodState()
        if S.castTool and S.castTool ~= tool then
            S.castPending, S.castTool, S.tries = false, nil, 0
            S.castCycleActive, S.castFault = false, false
        end
        if not tool then
            setStatus("No rod", "Looking for a rod in the backpack...")
            if cfg.AutoEquip and (now() - S.equipAt) > 1.5 then
                S.equipAt = now()
                equipRod()
            end
            return
        end
        if state == ST_SEARCHING or state == ST_LURING or state == ST_PREREEL or state == ST_REELING then
            S.castPending, S.castCycleActive, S.castFault = false, true, false
            S.castErr = ""
            S.tries = 0
            return
        end
        if S.castCycleActive then
            if state == ST_EQUIPPED or state == ST_FINISHED then
                S.castCycleActive = false
                S.castPending = false
                S.castAt = now() -- Pause starts after the fishing cycle, not after sending.
            end
            return
        end
        if S.castFault then
            setStatus(stateName(state), S.castErr .. " | Use Retry / unlock cast after checking the rod")
            return
        end
        if S.castPending then
            local timeout = clamp(tonumber(cfg.CastConfirmTimeout) or 8, 2, 30)
            if now() - S.castSentAt < timeout then
                setStatus(stateName(state), "Waiting for cast confirmation (no repeat requests)")
                return
            end
            S.castPending = false
            S.castFault = true
            S.tries = S.tries + 1
            S.castAt = now()
            S.castErr = "Cast unconfirmed: no Searching/Shaking/Reeling observed; automatic retry stopped"
            if S.tries >= (tonumber(cfg.CastTries) or 5) then S.tries = 0; S.castAt = now() + 4 end
            setStatus(stateName(state), S.castErr)
            return
        end
        if state == ST_CASTING then
            -- A manual/other-script charge must never trigger another request.
            S.castPending, S.castSentAt, S.castTool = true, now(), tool
            return
        end
        if state ~= ST_EQUIPPED and state ~= ST_FINISHED then
            if state == ST_DESTROYED or state == ST_EQUIPPING then
                if cfg.AutoEquip and (now() - S.equipAt) > 1.5 then
                    S.equipAt = now()
                    equipRod()
                end
            end
            return
        end
        if (now() - S.castAt) < (S.tries > 0 and (tonumber(cfg.CastRetry) or 1.5) or (tonumber(cfg.CastPause) or 1.6)) then
            return
        end
        -- Stamp before the yielding InvokeServer so another Heartbeat cannot send a duplicate.
        S.castAt, S.castTool = now(), tool
        local ok, why, path
        if cfg.PerfectCast or cfg.AutoPerfectCast then
            S.chargeEdge, S.chargeSampleAt = nil, nil
            ok, why, path = beginCharge()
        else
            ok, why, path = castRemote()
        end
        if S.stopped then return end
        S.castPath = tostring(path or "")
        if ok then
            S.castAt = now()
            S.castSentAt, S.castPending = now(), true
            S.castErr = ""
            setStatus(stateName(state), "Cast sent via " .. tostring(why))
        else
            S.castFault = true
            S.tries = S.tries + 1
            S.castAt = now()
            S.castErr = tostring(why)
            if S.tries > (tonumber(cfg.CastTries) or 5) then
                S.tries = 0
                S.castAt = now() + 4
                setStatus(stateName(state), "Cast failed, resting: " .. tostring(why))
            else
                setStatus(stateName(state), "Cast: " .. tostring(why))
            end
        end
    end

    local function unlockCast()
        if S.castInFlight or S.chargeHeld then return false, "A cast/charge is still in flight" end
        S.castFault, S.castPending, S.castCycleActive = false, false, false
        S.castErr, S.tries = "", 0
        S.castAt = now() - 30
        return true
    end
    local function castOnce()
        if S.stopped then return false, "Engine stopped" end
        local state, tool = rodState()
        if not tool or (state ~= ST_EQUIPPED and state ~= ST_FINISHED) then
            return false, "Equip an idle rod first; current state: " .. stateName(state)
        end
        if S.castFault then return false, "Cast paused after failure; use Retry / unlock cast first" end
        if S.castPending or S.castCycleActive or S.castInFlight then return false, "Cast/fishing cycle already active" end
        S.castAt = now() - 30 -- Explicit one-shot does not wait for startup/automatic cast pause.
        castStep()
        return S.castPending, S.castPending and (S.chargeHeld and "LMB held; close menu and watch meter" or "Cast sent; waiting for fishing state") or S.castErr
    end

    local function perfectCastStep()
        chargeStep()
        if S.stopped or not cfg.AutoPerfectCast or S.chargeHeld then return end
        -- Standalone loop: no Master/Auto cast dependency; shares the same cycle/fault lock.
        castStep()
    end

    --==========================================================
    -- hook clicks (optional; off by default)
    --==========================================================
    local function mouse1click()
        local fn = getApiFn("mouse1click")
        if type(fn) == "function" then return pcall(fn) end
        return false
    end

    local function hookStep()
        local state = rodState()
        if state ~= ST_SEARCHING then return end
        local focused = true
        if type(iswindowactive) == "function" then pcall(function() focused = iswindowactive() end) end
        if not focused then
            S.note = "Hook click skipped: window not focused"
            return
        end
        if (now() - S.hookAt) < (tonumber(cfg.HookGap) or 0.35) then return end
        S.hookAt = now()
        mouse1click()
    end

    --==========================================================
    -- reel engine (xividhub: SmoothDamp prediction + Auto Lock wrapper)
    --==========================================================
    local function smoothStep(cur, target, curVel, smoothTime, dt)
        smoothTime = math.clamp(smoothTime, 0.0001, 1e6)
        local omega = 2 / smoothTime
        local x = omega * dt
        local ex = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        local change = cur - target
        local originalTo = target
        target = cur - change
        local temp = (curVel + omega * change) * dt
        curVel = (curVel - omega * temp) * ex
        local out = target + (change + temp) * ex
        if (originalTo - cur > 0) == (out > originalTo) then
            out = originalTo
            curVel = (out - originalTo) / dt
        end
        return out, curVel
    end

    local function simulate(reel, dir, vel0, accel0, steps, fpos, fvel, ftarget, ftime)
        local accel = math.clamp(tonumber(reel.accel) or 1, -1, 1)
        local vMax = (tonumber(reel.barMoveSpeed) or 1) * accel * 1.5
        local tau = 0.85 / math.sqrt(math.max(math.abs(accel), 1e-6))
        local size = tonumber(reel.barSize) or 0.1
        local lo = (tonumber(reel.minBarPosition) or 0) + size * 0.5
        local hi = (tonumber(reel.maxBarPosition) or 1) - size * 0.5
        if hi < lo then lo, hi = 0.5, 0.5 end
        local x = tonumber(reel.barPosition) or 0.5
        local v = vel0
        local aS = accel0
        local fp, fv = fpos, fvel
        local maxDev = 0
        for i = 1, steps do
            if i > 1 then
                local dev = math.abs(x - fp)
                if dev > maxDev then maxDev = dev end
            end
            local vT = dir * vMax
            if (x <= lo and vT < 0) or (x >= hi and vT > 0) then vT = 0 end
            v, aS = smoothStep(v, vT, aS, tau, SIM_DT)
            x = x + v * SIM_DT
            if x < lo then
                x, v = lo, -v * 0.5
            elseif x > hi then
                x, v = hi, -v * 0.5
            end
            fp, fv = smoothStep(fp, ftarget, fv, ftime, SIM_DT)
            if fp < 0 then
                fp = 0
                if fv < 0 then fv = 0 end
            elseif fp > 1 then
                fp = 1
                if fv > 0 then fv = 0 end
            end
        end
        return maxDev, math.abs(x - fp)
    end

    local function assistInstall(reel)
        if type(reel) ~= "table" then return false end
        local core = reel.core
        local mg = type(core) == "table" and core.minigame or nil
        if type(mg) ~= "table" or type(mg.Tick) ~= "function" then return false end
        if mg.__fhWrapper and mg.Tick == mg.__fhWrapper then
            if mg.__fhToken == PATCH.token then
                reel.__fhAssist = true
                S.assistList[reel] = mg
                return true
            end
            -- our previous token's wrapper: restore before re-wrapping
            mg.Tick = mg.__fhOrig
        end
        local token = PATCH.token
        local orig = mg.Tick
        local wrapper
        wrapper = function(self, dt)
            if token == PATCH.token and cfg.ReelAuto then
                local c = self.current
                if c and c.active and not self.Disabled then
                    local size = tonumber(c.barSize) or 0
                    if size >= 1 then
                        c.barPosition = 0.5
                    elseif size > 0 then
                        local lo = (tonumber(c.minBarPosition) or 0) + size * 0.5
                        local hi = (tonumber(c.maxBarPosition) or 1) - size * 0.5
                        if hi > lo then
                            c.barPosition = math.clamp(tonumber(c.fishPosition) or 0.5, lo, hi)
                        end
                    end
                end
            end
            return orig(self, dt)
        end
        mg.__fhOrig = orig
        mg.__fhWrapper = wrapper
        mg.__fhToken = token
        mg.Tick = wrapper
        reel.__fhAssist = true
        S.assistList[reel] = mg
        return true
    end

    local function assistRemove()
        for reel, mg in pairs(S.assistList) do
            if type(mg) == "table" and mg.__fhWrapper and mg.Tick == mg.__fhWrapper then
                mg.Tick = mg.__fhOrig
            end
            if type(mg) == "table" then
                mg.__fhOrig, mg.__fhWrapper, mg.__fhToken = nil, nil, nil
            end
            if type(reel) == "table" then reel.__fhAssist = nil end
        end
        table.clear(S.assistList)
        local rc = ctl.ReelController
        if PATCH.wrapper and PATCH.startReelOrig and type(rc) == "table" and rc.StartReel == PATCH.wrapper then
            rc.StartReel = PATCH.startReelOrig
        end
        PATCH.wrapper, PATCH.startReelOrig, PATCH.token = nil, nil, nil
    end

    local function assistHook()
        local rc = ctl.ReelController
        if type(rc) ~= "table" or type(rc.StartReel) ~= "function" then
            S.assistErr = "ReelController.StartReel missing"
            return false
        end
        S.assistErr = ""
        if PATCH.wrapper and rc.StartReel == PATCH.wrapper then return true end
        PATCH.token = {}
        PATCH.startReelOrig = rc.StartReel
        PATCH.wrapper = function(...)
            local reel = PATCH.startReelOrig(...)
            pcall(assistInstall, reel)
            return reel
        end
        rc.StartReel = PATCH.wrapper
        return true
    end

    local function reelRelease()
        if S.reelMouse then
            S.reelMouse = false
            local fn = getApiFn("mouse1release")
            if type(fn) == "function" then pcall(fn) end
        end
        if S.reelDir ~= 0 then
            pcall(function()
                local rc = ctl.ReelController
                local reel = type(rc) == "table" and rc.ActiveReel or nil
                local rod = reel and reel.core and reel.core.rod
                if rod and type(rod.InputEnded) == "function" then
                    rod:InputEnded()
                end
            end)
        end
        S.reelDir = 0
    end

    local function reelApply(dir)
        local rc = ctl.ReelController
        local reel = type(rc) == "table" and rc.ActiveReel or nil
        if not reel then return end
        local rod = reel.core and reel.core.rod
        if not rod then return end
        if type(rod.InputLockedUntil) == "number" then
            local srv = 0
            pcall(function() srv = WS:GetServerTimeNow() end)
            if rod.InputLockedUntil > srv then return end
        end
        if rod.Disabled then return end
        if cfg.ReelMouse then
            if dir > 0 and not S.reelMouse then
                S.reelMouse = true
                local fn = getApiFn("mouse1press")
                if type(fn) == "function" then pcall(fn) end
            elseif dir < 0 and S.reelMouse then
                S.reelMouse = false
                local fn = getApiFn("mouse1release")
                if type(fn) == "function" then pcall(fn) end
            end
            S.reelDir = dir
            return
        end
        if dir > 0 then
            if type(rod.InputBegan) == "function" then pcall(rod.InputBegan, rod) end
        else
            if type(rod.InputEnded) == "function" then pcall(rod.InputEnded, rod) end
        end
        S.reelDir = dir
    end

    local function reelStep()
        local rc = ctl.ReelController
        if type(rc) ~= "table" then
            S.assistErr = "ReelController missing"
            return reelRelease()
        end
        if cfg.ReelAuto then pcall(assistHook) end
        local reel = rc.ActiveReel
        if not reel then
            S.reelSeen = 0
            S.reelAssist = false
            return reelRelease()
        end
        local core = reel.core
        local rod = core and core.rod
        local fish = core and core.fish
        if not rod or not fish then return reelRelease() end

        if cfg.ReelAuto and not reel.__fhAssist then
            pcall(assistInstall, reel)
        end
        S.reelAssist = (reel.__fhAssist == true) and cfg.ReelAuto == true

        S.reelSeen = S.reelSeen + 1
        S.reelProg = tonumber(reel.progress) or 0
        S.reelOnBar = reel.onbar and true or false
        S.reelPerfect = reel.perfect ~= false
        if reel.fish and reel.fish.Name then S.reelFish = tostring(reel.fish.Name) end

        if not cfg.Reel then
            if S.reelDir ~= 0 then reelRelease() end
            return
        end
        if not reel.active then return end
        if S.reelAssist then return end

        local size = tonumber(reel.barSize) or 0.1
        if size >= 1 then
            reel.barPosition = 0.5
            S.reelDir = 0
            return
        end

        local cur = rod.CurrentInputDirection
        if cur ~= 1 and cur ~= -1 then cur = -1 end
        if S.reelDir == 0 or S.reelDir ~= cur then S.reelDir = cur end
        local aS = tonumber(rod.CurrentAcceleration) or 0
        local vel = tonumber(rod.CurrentVelocity) or 0

        local fpos = tonumber(reel.fishPosition) or 0.5
        local fvel = tonumber(fish.CurrentVelocity) or 0
        local ftgt = tonumber(fish.CurrentTarget)
        if not ftgt then ftgt = fpos end
        local ftime = tonumber(fish.CurrentMoveTime) or 0.3
        if fish.MovementPaused or fish.Disabled or (tonumber(reel.frozenUntil) or 0) > now() then
            ftgt, fvel = fpos, 0
        end

        local steps = math.clamp(math.floor((tonumber(cfg.ReelHorizon) or 0.35) / SIM_DT), 4, 120)
        local dKeep, eKeep = simulate(reel, S.reelDir, vel, aS, steps, fpos, fvel, ftgt, ftime)
        local dFlip, eFlip = simulate(reel, -S.reelDir, vel, 0, steps, fpos, fvel, ftgt, ftime)
        local penalty = size * (tonumber(cfg.ReelFlip) or 0.10)
        local scoreKeep = dKeep + 0.6 * eKeep
        local scoreFlip = dFlip + 0.6 * eFlip + penalty
        local want = (scoreFlip < scoreKeep) and -S.reelDir or S.reelDir
        if want ~= S.reelDir then
            local speed = math.abs(vel)
            local minGap = math.clamp(speed * 0.02, 0, 0.05)
            if (now() - S.reelFlipAt) >= minGap then
                S.reelFlipAt = now()
                reelApply(want)
            end
        end
    end

    --==========================================================
    -- optional instant reel finish (xataxell: events.reelfinished)
    --==========================================================
    local function fastReelStep()
        local tool = rodTool()
        if not tool then return end
        local lure = findPath(tool, { "values", "lure" })
        if not lure or tonumber(lure.Value) ~= 100 then return end
        if (now() - S.fastReelAt) < 1.5 then return end
        local ev = findPath(RS, { "events", "reelfinished" })
        if not ev then
            S.fastReelErr = "events.reelfinished missing"
            return
        end
        S.fastReelAt = now()
        local ok, err = pcall(function() ev:FireServer(100, true) end)
        S.fastReelErr = ok and "" or tostring(err)
    end

    --==========================================================
    -- shake engine (xividhub firesignal/connections + xataxell VIM fallback)
    --==========================================================
    local function findDial()
        local pg = LPd and LPd:FindFirstChildOfClass("PlayerGui")
        if not pg then return nil end
        local ui = findChild(pg, "shakeui")
        local root = ui and (findChild(ui, "safezone") or ui)
        if not root then return nil end
        local ok, desc = pcall(function() return root:GetDescendants() end)
        if not ok or type(desc) ~= "table" then return nil end
        local fallback = nil
        for _, d in ipairs(desc) do
            if isA(d, "GuiButton") then
                if findChild(d, "consoleStroke") then return d end
                if not fallback then fallback = d end
            end
        end
        return fallback
    end

    local function fireActivated(gui)
        if not gui then return false, "no button" end
        local fired = false
        local gc = getApiFn("getconnections")
        local gcf = getApiFn("getconnectionfunction")
        local ice = getApiFn("isconnectionenabled")
        if type(gc) == "function" and type(gcf) == "function" then
            local ok, list = pcall(gc, gui.Activated)
            if ok and type(list) == "table" then
                for _, conn in ipairs(list) do
                    local skip = false
                    if type(ice) == "function" then
                        local okE, en = pcall(ice, conn)
                        if okE and en == false then skip = true end
                    end
                    if not skip then
                        local okF, fn = pcall(gcf, conn)
                        if okF and type(fn) == "function" and pcall(fn) then fired = true end
                    end
                end
            end
        end
        if not fired then
            local fsig = getApiFn("firesignal")
            if type(fsig) == "function" then
                if pcall(fsig, gui.Activated) then fired = true end
            elseif type(firesignal) == "function" then
                if pcall(firesignal, gui.Activated) then fired = true end
            elseif pcall(function() gui:FireSignal("Activated") end) then
                fired = true
            end
        end
        if not fired then
            -- VirtualInputManager fallback: select button + press Return (xataxell)
            local vim = nil
            pcall(function() vim = game:GetService("VirtualInputManager") end)
            if not vim then
                local okV, svc = pcall(function() return getApiFn("VirtualInputManager") end)
                if okV then vim = svc end
            end
            if type(vim) == "table" and type(vim.SendKeyEvent) == "function" then
                local gs = nil
                pcall(function() gs = game:GetService("GuiService") end)
                if gs then
                    local okS = pcall(function() gs.SelectedObject = gui end)
                    if okS then
                        pcall(function() vim:SendKeyEvent(true, Enum.KeyCode.Return, false, game) end)
                        pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.Return, false, game) end)
                        fired = true
                    end
                end
            end
        end
        if not fired then return false, "no way to fire Activated (getconnections/firesignal/VirtualInputManager unavailable)" end
        return true
    end

    local function shakeStep()
        local state = rodState()
        if state ~= ST_LURING then
            S.dial = nil
            return
        end
        local t = now()
        if t - S.shakeAt < (tonumber(cfg.ShakeGap) or 0.10) then return end
        local btn = S.dial
        if not btn or not btn.Parent then
            btn = findDial()
            S.dial = btn
        end
        if not btn then
            S.dialMiss = S.dialMiss + 1
            if S.dialMiss % 20 == 1 then S.shakeErr = "shakeui.safezone button not found (state Shaking)" end
            return
        end
        S.shakeAt = t
        if cfg.ShakeGui then
            local cx, cy = 0, 0
            pcall(function()
                local c = btn.AbsolutePosition + btn.AbsoluteSize * 0.5
                cx, cy = c.X, c.Y
            end)
            local mv = getApiFn("mouse1move")
            if type(mv) == "function" then pcall(mv, cx, cy) end
            mouse1click()
        else
            local ok, why = fireActivated(btn)
            S.shakeErr = ok and "" or tostring(why)
        end
        if btn and btn.Parent then
            local alive = findDial()
            S.dial = (alive ~= btn) and alive or nil
        end
    end

    --==========================================================
    -- farm: auto sell
    --==========================================================
    local function nearestAngler(maxDist)
        local ch = LPd and LPd.Character
        local root = ch and findChild(ch, "HumanoidRootPart")
        if not root then return nil, 1e9 end
        if (now() - S.anglerAt) > 5 or #S.anglers == 0 then
            S.anglerAt = now()
            table.clear(S.anglers)
            local npcs = findPath(WS, { "world", "npcs" })
            if npcs then
                local ok, kids = pcall(function() return npcs:GetChildren() end)
                if ok and type(kids) == "table" then
                    for _, npc in ipairs(kids) do
                        local n = string.lower(tostring(npc.Name or ""))
                        if string.find(n, "angler", 1, true) or string.find(n, "vendor", 1, true)
                            or string.find(n, "dealer", 1, true) then
                            S.anglers[#S.anglers + 1] = npc
                        end
                    end
                end
            end
        end
        local best, bestD = nil, maxDist
        for _, npc in ipairs(S.anglers) do
            local part = npc.PrimaryPart
            if not (part and isA(part, "BasePart")) then part = nil end
            if not part then
                local ok1, p1 = pcall(function() return npc:FindFirstChild("HumanoidRootPart", true) end)
                if ok1 and p1 and isA(p1, "BasePart") then part = p1 end
            end
            if not part then
                local ok2, p2 = pcall(function() return npc:FindFirstChild("head", true) end)
                if ok2 and p2 and isA(p2, "BasePart") then part = p2 end
            end
            if part then
                local d = (root.Position - part.Position).Magnitude
                if d < bestD then best, bestD = npc, d end
            end
        end
        return best, bestD
    end

    local function caughtCount()
        local ok, v = pcall(function() return LPd:GetAttribute("FishCaughtInSession") end)
        if ok then return tonumber(v) or 0 end
        return 0
    end

    local function sellNow(force)
        local radius = tonumber(cfg.SellRadius) or 24
        local npc, d = nearestAngler(radius)
        if not npc then
            local msg = string.format("Selling: nearest angler/vendor/dealer is %.0f studs away (limit %.0f)", tonumber(d) or 999, radius)
            setStatus(S.status, msg)
            return false, msg
        end
        local sell = findPath(RS, { "events", "SellAll" })
        if not sell then
            local msg = "Sell failed: ReplicatedStorage.events.SellAll missing"
            setStatus(S.status, msg)
            return false, msg
        end
        local caughtBefore = caughtCount()
        local ok, res = pcall(function() return sell:InvokeServer() end)
        if ok and res then
            local sold = math.max(0, caughtBefore - (tonumber(S.caught0) or 0))
            S.caught0 = caughtBefore
            local msg = string.format("Sold %d fish at %s", sold, tostring(npc.Name))
            setStatus(S.status, msg)
            notify("Fisch Hub", msg)
            logf("sold %d fish at %s", sold, npc.Name)
            return true, msg
        end
        local msg = ok and "Sell rejected (SellAll returned false/nil)" or ("Sell error: " .. tostring(res))
        setStatus(S.status, msg)
        return false, msg
    end

    local function sellLoop()
        local every = tonumber(cfg.SellEvery) or 0
        if every <= 0 then return end
        local caught = caughtCount()
        if S.caught0 == nil then S.caught0 = caught end
        if caught <= S.caught0 then return end
        if (now() - S.sellAt) < every then return end
        S.sellAt = now()
        sellNow(false)
    end

    --==========================================================
    -- farm: bait
    --==========================================================
    local function plainText(s)
        if type(s) ~= "string" then return "" end
        s = s:gsub("<[^>]->", "")
        return (s:gsub("%s+", " "):match("^%s*(.-)%s*$") or "")
    end

    local function refreshBaits()
        local keep = "Keep current"
        local seen = { [keep] = true }
        local list = {}
        local lib = nil
        local mod = findPath(RS, { "shared", "modules", "library", "bait" })
        if mod then
            local okL, res = pcall(function() return require(mod) end)
            if okL and type(res) == "table" then lib = res end
        end
        local inv = nil
        local dc = ctl.DataController
        if lib and type(dc) == "table" then
            local rep = dc.InventoryReplicator
            if type(rep) == "table" and type(rep.TryIndex) == "function" then
                local okI, res = pcall(function() return rep:TryIndex({ "Inventory" }) end)
                if okI and type(res) == "table" then inv = res end
            end
        end
        if lib and inv then
            for _, entry in pairs(inv) do
                if type(entry) == "table" and type(entry.name) == "string" and lib[entry.name] and not seen[entry.name] then
                    seen[entry.name] = true
                    list[#list + 1] = entry.name
                end
            end
        end
        table.sort(list)
        table.clear(S.baits)
        S.baits[1] = keep
        for _, n in ipairs(list) do S.baits[#S.baits + 1] = n end
        if not mod then
            S.baitMsg = "bait library missing (ReplicatedStorage.shared.modules.library.bait)"
        elseif not lib then
            S.baitMsg = "bait library require failed"
        elseif not inv then
            S.baitMsg = "inventory unavailable (DataController.InventoryReplicator:TryIndex)"
        else
            S.baitMsg = string.format("%d bait type(s) found in inventory", #list)
        end
        return S.baits
    end

    local function currentBait()
        local me = findPath(WS, { "PlayerStats", tostring(LPd and LPd.Name or "") })
        local t = me and findChild(me, tostring(LPd and LPd.Name or ""))
        local owner = t and findChild(t, tostring(LPd and LPd.Name or ""))
        local st = owner and findChild(owner, "Stats")
        return st and findChild(st, "bait") or nil
    end

    local function currentBaitName()
        local b = currentBait()
        if not b then return "" end
        local ok, v = pcall(function() return b.Value end)
        return ok and tostring(v or "") or ""
    end

    local function equipBait(target)
        target = tostring(target or "")
        if target == "" or target == "Keep current" then
            S.baitEquipMsg = "Bait set to Keep current"
            return false, S.baitEquipMsg
        end
        local cur = currentBait()
        if cur then
            local okV, v = pcall(function() return cur.Value end)
            if okV and tostring(v) == target then
                S.baitEquipMsg = "Bait already equipped: " .. target
                return true, S.baitEquipMsg
            end
        end
        local pgui = nil
        if LPd then
            local okP, p = pcall(function() return LPd:FindFirstChildOfClass("PlayerGui") end)
            if okP then pgui = p end
        end
        local box = findPath(pgui, { "backpack", "inventory", "itemContainer" })
        if not box then
            S.baitEquipMsg = "Bait failed: PlayerGui.backpack.inventory.itemContainer missing"
            return false, S.baitEquipMsg
        end
        local want = plainText(target):lower()
        local okC, tiles = pcall(function() return box:GetChildren() end)
        if not okC or type(tiles) ~= "table" then
            S.baitEquipMsg = "Bait failed: itemContainer has no children list"
            return false, S.baitEquipMsg
        end
        for _, tile in ipairs(tiles) do
            if isA(tile, "GuiButton") then
                local lbl = findChild(tile, "ItemName")
                local name = plainText(lbl and lbl.Text)
                if name ~= "" and string.find(name:lower(), want, 1, true) then
                    local okF, why = fireActivated(tile)
                    S.baitEquipMsg = okF and ("Bait equipped: " .. target) or ("Bait click failed: " .. tostring(why))
                    return okF, S.baitEquipMsg
                end
            end
        end
        S.baitEquipMsg = string.format("Bait \"%s\" not found in backpack tiles", target)
        return false, S.baitEquipMsg
    end

    local function baitStep()
        if (now() - S.baitAt) < 8 then return end
        S.baitAt = now()
        local target = tostring(cfg.BaitName or "Keep current")
        if target ~= "Keep current" and target ~= "" then
            local ok, msg = equipBait(target)
            S.note = msg
            if ok then notify("Fisch Hub", msg) end
        else
            local cur = currentBaitName()
            if cur ~= "" then S.note = "Bait: " .. cur end
        end
    end

    --==========================================================
    -- travel (xividhub measured spots + live fallbacks + surface guard)
    --==========================================================
    local function loadSpots()
        S.learned = {}
        if type(fs.readfile) ~= "function" then S.spotsMsg = "spots FS unavailable"; return end
        local ok, raw = pcall(fs.readfile, folder .. "\\" .. SPOT_FILE)
        if not ok or type(raw) ~= "string" or raw == "" then return end
        local ok2, rows = pcall(function() return deps.HttpService and deps.HttpService:JSONDecode(raw) end)
        if not ok2 or type(rows) ~= "table" then return end
        local loaded = 0
        for _, row in ipairs(rows) do
            if type(row) == "table" and type(row.n) == "string"
                and type(row.x) == "number" and type(row.y) == "number" and type(row.z) == "number" then
                S.learned[row.n] = { x = row.x, y = row.y, z = row.z }
                loaded = loaded + 1
            end
        end
        if loaded > 0 then S.spotsMsg = "Loaded spots: " .. tostring(loaded) end
    end

    local function saveSpots()
        if type(fs.writefile) ~= "function" then return end
        local rows = {}
        for name, p in pairs(S.learned) do
            rows[#rows + 1] = { n = name, x = p.x, y = p.y, z = p.z }
        end
        table.sort(rows, function(a, b) return a.n < b.n end)
        local hs = deps.HttpService
        if not hs then return end
        local ok, json = pcall(function() return hs:JSONEncode(rows) end)
        if not ok then return end
        if type(fs.isfolder) == "function" and type(fs.makefolder) == "function" then
            local okF, has = pcall(fs.isfolder, folder)
            if okF and not has then pcall(fs.makefolder, folder) end
        end
        pcall(fs.writefile, folder .. "\\" .. SPOT_FILE, json)
    end

    local function here()
        local char = LPd and LPd.Character
        local root = char and findChild(char, "HumanoidRootPart")
        return root and root.Position or nil
    end

    local function makeRayParams()
        if type(deps.makeRayParams) == "function" then return deps.makeRayParams() end
        if type(RaycastParams) == "table" or type(RaycastParams) == "userdata" then
            local p = RaycastParams.new()
            p.FilterType = Enum.RaycastFilterType.Exclude
            p.IgnoreWater = true
            return p
        end
        return nil
    end

    local function castFrom(origin, dir)
        if type(WS.Raycast) ~= "function" then return nil end
        local params = makeRayParams()
        if not params then return nil end
        local zones = findChild(WS, "zones")
        local filter = {}
        if zones then filter[#filter + 1] = zones end
        local cam = nil
        pcall(function() cam = WS.CurrentCamera end)
        if cam then filter[#filter + 1] = cam end
        local okF = pcall(function() params.FilterDescendantsInstances = filter end)
        if not okF then return nil end
        local ok, hit = pcall(function() return WS:Raycast(origin, dir, params) end)
        if ok then return hit end
        return nil
    end

    local function groundY(x, z)
        local hit = castFrom(Vector3.new(x, 600, z), Vector3.new(0, -2000, 0))
        if not hit then return nil end
        local p = hit.Instance
        if not p or not isA(p, "BasePart") then return nil end
        local okCC, cc = pcall(function() return p.CanCollide end)
        if not okCC or not cc then return nil end
        return hit.Position.Y
    end

    local function standable(x, y, z)
        local n = 0
        for _, dx in ipairs({ 0, 6, -6 }) do
            for _, dz in ipairs({ 0, 6, -6 }) do
                local h = groundY(x + dx, z + dz)
                if h and math.abs(h - y) < 7 then n = n + 1 end
            end
        end
        if n < 6 then return false end
        return castFrom(Vector3.new(x, y + 3, z), Vector3.new(0, 14, 0)) == nil
    end

    local LAND_RINGS = { 0, 20, 40, 60, 90, 120, 160, 200, 260, 320, 400, 500, 650, 800, 1000 }
    local function findLanding(cx, cz)
        for _, r in ipairs(LAND_RINGS) do
            local steps = (r == 0) and 1 or 12
            for i = 0, steps - 1 do
                local a = (i / steps) * math.pi * 2
                local x = cx + math.cos(a) * r
                local z = cz + math.sin(a) * r
                local y = groundY(x, z)
                if y and y > (WATER_Y - 40) and standable(x, y, z) then
                    return Vector3.new(x, y + 4, z)
                end
            end
        end
        return nil
    end

    local function firstPart(root)
        if not root then return nil end
        local ok, desc = pcall(function() return root:GetDescendants() end)
        if not ok or type(desc) ~= "table" then return nil end
        for _, d in ipairs(desc) do
            if isA(d, "BasePart") then return d end
        end
        return nil
    end

    local function liveSpot(e)
        local world = findChild(WS, "world")
        if world then
            local spawns = findChild(world, "spawns")
            local locs = nil
            local rc = ctl.FishingRodController
            local lc = findPath(RS, { "client", "legacyControllers", "Locations" })
            local part = firstPart(spawns and findChild(spawns, e.name))
            if not part and lc then part = firstPart(findChild(lc, e.name)) end
            if part then return part.Position end
            local map = findChild(world, "map")
            map = map and findChild(map, e.name)
            if map then
                local ok, desc = pcall(function() return map:GetDescendants() end)
                if ok and type(desc) == "table" then
                    local n, sx, sz = 0, 0, 0
                    for _, c in ipairs(desc) do
                        if isA(c, "BasePart") then
                            local okPos, pos = pcall(function() return c.Position end)
                            local okSz, szv = pcall(function() return c.Size end)
                            if okPos and okSz and (pos.Y + szv.Y / 2) > (WATER_Y + 2) then
                                n = n + 1
                                sx = sx + pos.X
                                sz = sz + pos.Z
                            end
                        end
                    end
                    if n >= 4 then
                        return Vector3.new(sx / n, WATER_Y + 6, sz / n)
                    end
                end
            end
        end
        local zones = findPath(WS, { "zones", "fishing" })
        if zones then
            local ok, kids = pcall(function() return zones:GetChildren() end)
            if ok and type(kids) == "table" then
                for _, c in ipairs(kids) do
                    if isA(c, "BasePart") and c.Name == e.zone then return c.Position end
                end
            end
        end
        return nil
    end

    local function standFor(e)
        if e.sx then
            return Vector3.new(e.sx, e.sy + 4, e.sz)
        end
        if e.mode == "water" then
            return Vector3.new(e.x, (e.wy or WATER_Y) + 6, e.z)
        end
        local saved = S.learned[e.name]
        if saved then return Vector3.new(saved.x, saved.y, saved.z) end
        return liveSpot(e)
    end

    local function rememberSpot(name, v)
        S.learned[name] = { x = v.X, y = v.Y, z = v.Z }
        local n = 0
        for _ in pairs(S.learned) do n = n + 1 end
        S.spotsMsg = "Learned spots: " .. tostring(n)
    end

    local function spotMode(name)
        local e = SPOT_BY_NAME[name]
        return e and e.mode or "?"
    end

    local settle

    local function travel(name)
        local e = SPOT_BY_NAME[name]
        if not e then return false, "No place called \"" .. tostring(name) .. "\"" end
        local char = LPd and LPd.Character
        if not char then return false, "No character yet" end
        local okH, hum = pcall(function() return char:FindFirstChildOfClass("Humanoid") end)
        if not okH or not hum then return false, "No Humanoid" end
        local okHealth, hp = pcall(function() return hum.Health end)
        if okHealth and hp <= 0 then return false, "Character is dead" end
        local root = findChild(char, "HumanoidRootPart")
        if not root then return false, "No HumanoidRootPart" end
        local stand = standFor(e)
        if not stand then
            return false, "No spot data for " .. name .. " (live lookup found no loaded map/spawn/fishing volume)"
        end
        local okP = pcall(function() char:PivotTo(CFrame.new(stand.X, stand.Y, stand.Z)) end)
        if not okP then return false, "PivotTo failed" end
        pcall(function() root.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end)
        pcall(function() root.AssemblyAngularVelocity = Vector3.new(0, 0, 0) end)
        S.floatTop = (e.mode == "water") and stand.Y or 0
        S.floatMsg = (e.mode == "water") and ("Surface guard armed at y=" .. tostring(math.floor(stand.Y + 0.5))) or "Surface guard off (shore spot)"
        rememberSpot(e.name, stand)
        saveSpots()
        S.settleGen = S.settleGen + 1
        local gen = S.settleGen
        setStatus("Travelling", name)
        local spawnFn = deps.spawn or task.spawn
        spawnFn(function() pcall(settle, gen) end)
        logf("travel %s -> %.0f,%.0f,%.0f (%s)", e.name, stand.X, stand.Y, stand.Z, e.mode)
        return true, string.format("%s (%s) -> %.0f, %.0f, %.0f", e.name, e.mode, stand.X, stand.Y, stand.Z)
    end

    settle = function(gen)
        local wait = deps.wait or task.wait
        local char = LPd and LPd.Character
        local root = char and findChild(char, "HumanoidRootPart")
        if not root then return end
        local top = root.Position.Y
        for _ = 1, 25 do
            if S.stopped or gen ~= S.settleGen then return end
            wait(0.1)
            if S.stopped or gen ~= S.settleGen then return end
            local live = LPd and LPd.Character
            local lroot = live and findChild(live, "HumanoidRootPart")
            if not lroot or lroot ~= root then return end
            local p = root.Position
            if p.Y > top then top = p.Y end
            local y = groundY(p.X, p.Z)
            local wantY = nil
            if y and y > (p.Y + 1) then
                wantY = y + 4
            elseif not y and cfg.TpFloat and p.Y < (top - 12) then
                wantY = top
            end
            if wantY and math.abs(p.Y - wantY) > 2 then
                pcall(function() char:PivotTo(CFrame.new(p.X, wantY, p.Z)) end)
                pcall(function() root.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end)
                top = wantY
            end
        end
    end

    local function floatStep()
        if not cfg.TpFloat or (S.floatTop or 0) <= 0 then return end
        local t = now()
        if t - S.floatAt < 0.5 then return end
        S.floatAt = t
        local char = LPd and LPd.Character
        local root = char and findChild(char, "HumanoidRootPart")
        if not root then return end
        local p = root.Position
        if p.Y < (S.floatTop - 15) and not groundY(p.X, p.Z) then
            pcall(function() char:PivotTo(CFrame.new(p.X, S.floatTop, p.Z)) end)
            pcall(function() root.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end)
            S.floatMsg = "Floated back to surface at y=" .. tostring(math.floor(S.floatTop + 0.5))
        end
    end

    --==========================================================
    -- visuals: rod chams (xataxell) with per-instance save/restore
    --==========================================================
    local function resolveMaterial(name)
        local ok, m = pcall(function() return Enum.Material[tostring(name or "Neon")] end)
        if ok and m then return m end
        return Enum.Material.Neon
    end

    local function collectChamParts(root)
        local parts = {}
        if not root then return parts end
        local details = findChild(root, "Details")
        if details then
            local ok, desc = pcall(function() return details:GetDescendants() end)
            if ok and type(desc) == "table" then
                for _, d in ipairs(desc) do
                    if isA(d, "BasePart") or isA(d, "MeshPart") then parts[#parts + 1] = d end
                end
            end
            if (isA(details, "BasePart") or isA(details, "MeshPart")) then parts[#parts + 1] = details end
        end
        local handle = findChild(root, "handle")
        if handle and (isA(handle, "BasePart") or isA(handle, "MeshPart")) then parts[#parts + 1] = handle end
        return parts
    end

    local function applyChams(root, saved, on)
        if not on then
            for inst, orig in pairs(saved) do
                pcall(function()
                    if inst.Parent ~= nil then
                        inst.Color = orig.Color
                        inst.Material = orig.Material
                    end
                end)
            end
            table.clear(saved)
            return 0
        end
        if not root then return 0 end
        local color = typeof(cfg.ChamColor) == "Color3" and cfg.ChamColor or Color3.fromRGB(100, 100, 255)
        local mat = resolveMaterial(cfg.ChamMaterial)
        local n = 0
        for _, inst in ipairs(collectChamParts(root)) do
            if not saved[inst] then
                saved[inst] = { Color = inst.Color, Material = inst.Material }
            end
            pcall(function()
                inst.Color = color
                inst.Material = mat
            end)
            n = n + 1
        end
        return n
    end

    local function updateChams()
        local rodOn = cfg.RodChams == true
        local bodyOn = cfg.BodyRodChams == true
        local tool = rodTool()
        applyChams(tool, S.rodChamSaved, rodOn and tool ~= nil)
        local ch = LPd and LPd.Character
        local bodyRod = ch and findChild(ch, "RodBodyModel")
        applyChams(bodyRod, S.bodyChamSaved, bodyOn and bodyRod ~= nil)
    end

    --==========================================================
    -- visuals: fish abundance radar (xataxell zones.fishing radar1/radar2)
    --==========================================================
    local function updateRadar()
        local on = cfg.FishRadar == true
        local zones = findPath(WS, { "zones", "fishing" })
        if not on then
            for inst, orig in pairs(S.radarSaved) do
                pcall(function() if inst.Parent ~= nil then inst.Enabled = orig end end)
            end
            table.clear(S.radarSaved)
            if zones then S.radarMsg = "Radar off (restored)" end
            return
        end
        if not zones then
            S.radarMsg = "workspace.zones.fishing missing"
            return
        end
        local ok, kids = pcall(function() return zones:GetChildren() end)
        if not ok or type(kids) ~= "table" then S.radarMsg = "zones.fishing unreadable"; return end
        local count = 0
        for _, v in ipairs(kids) do
            local ab = findChild(v, "Abundance")
            if ab and isA(ab, "StringValue") then
                for _, rn in ipairs({ "radar1", "radar2" }) do
                    local radar = findChild(v, rn)
                    if radar and isA(radar, "BillboardGui") then
                        if S.radarSaved[radar] == nil then
                            local okE, en = pcall(function() return radar.Enabled end)
                            S.radarSaved[radar] = okE and en == true or false
                        end
                        pcall(function() radar.Enabled = true end)
                        count = count + 1
                    end
                end
            end
        end
        S.radarMsg = string.format("Abundance zones visible: %d radar(s)", count)
    end

    --==========================================================
    -- anti-AFK namecall hook (xataxell: remote "afk" argument forced false)
    --==========================================================
    local function applyAntiAfk(on)
        S.antiAfk = on == true
        if not S.antiAfk then return end
        if S.hookInstalled then return end
        local hook = getApiFn("hookmetamethod")
        local getMethod = getApiFn("getnamecallmethod")
        if type(hook) ~= "function" or type(getMethod) ~= "function" then
            S.hookErr = "hookmetamethod/getnamecallmethod unavailable"
            return
        end
        local ok, err = pcall(function()
            local old
            old = hook(game, "__namecall", function(self, ...)
                if S.antiAfk and getMethod() == "FireServer" then
                    local okName, name = pcall(function() return self.Name end)
                    if okName and name == "afk" then
                        local args = { ... }
                        args[1] = false
                        return old(self, table.unpack(args))
                    end
                end
                return old(self, ...)
            end)
        end)
        if ok then
            S.hookInstalled = true
            S.hookErr = ""
        else
            S.hookErr = "hookmetamethod failed: " .. tostring(err)
        end
    end

    --==========================================================
    -- diagnostics
    --==========================================================
    local function tryGet(fn)
        local ok, v = pcall(fn)
        if ok then return v end
        return nil
    end

    local function diagnostics()
        loadModules()
        local lines = {}
        local function add(fmt, ...)
            local ok, s = pcall(string.format, fmt, ...)
            lines[#lines + 1] = ok and s or tostring(fmt)
        end
        local placeId = tonumber(tryGet(function() return game.PlaceId end)) or 0
        add("PlaceId: %d (expected Fisch 131716211654599: %s)", placeId, placeId == 131716211654599 and "YES" or "NO")
        add("Modules: ReelController=%s FishingRodController=%s DataController=%s",
            ctl.ReelController and "ok" or "missing",
            ctl.FishingRodController and "ok" or "missing",
            ctl.DataController and "ok" or "missing")
        if S.modErr ~= "" then add("Module errors: %s", S.modErr) end
        add("Cast RF packages.Net['RF/FishingRod/Cast']: %s", findPath(RS, { "packages", "Net", "RF/FishingRod/Cast" }) and "found" or "missing")
        add("events.reelfinished: %s | events.SellAll: %s | events.afk: %s",
            findPath(RS, { "events", "reelfinished" }) and "found" or "missing",
            findPath(RS, { "events", "SellAll" }) and "found" or "missing",
            findPath(RS, { "events", "afk" }) and "found" or "missing")
        local tool = getTool()
        local state = rodState()
        add("Equipped tool: %s | rod handle: %s | state: %s",
            tool and tostring(tool.Name) or "none",
            rodTool() and "yes" or "no",
            state ~= nil and stateName(state) or "unknown")
        local lure = tool and findPath(tool, { "values", "lure" })
        add("Rod values.lure: %s | rod.events.cast: %s",
            lure and tostring(tryGet(function() return lure.Value end)) or "n/a",
            tool and findPath(tool, { "events", "cast" }) and "found" or "missing")
        local curRod, caught = nil, nil
        pcall(function() curRod = LPd:GetAttribute("CurrentRod") end)
        pcall(function() caught = LPd:GetAttribute("FishCaughtInSession") end)
        add("Attributes: CurrentRod=%s FishCaughtInSession=%s", tostring(curRod), tostring(caught))
        local pg = LPd and tryGet(function() return LPd:FindFirstChildOfClass("PlayerGui") end)
        local box = findPath(pg, { "backpack", "inventory", "itemContainer" })
        add("Shake dial: %s | backpack itemContainer: %s",
            findDial() and "found" or "missing",
            box and "found" or "missing")
        local zones = findPath(WS, { "zones", "fishing" })
        local zc = zones and tryGet(function() return #zones:GetChildren() end) or 0
        local npcs = findPath(WS, { "world", "npcs" })
        local nc = 0
        if npcs then
            local kids = tryGet(function() return npcs:GetChildren() end)
            if type(kids) == "table" then
                for _, npc in ipairs(kids) do
                    local n = string.lower(tostring(npc.Name or ""))
                    if string.find(n, "angler", 1, true) or string.find(n, "vendor", 1, true) or string.find(n, "dealer", 1, true) then nc = nc + 1 end
                end
            end
        end
        add("zones.fishing children: %d | angler/vendor NPCs: %d | bait attr: %s", zc or 0, nc, currentBait() and "found" or "missing")
        add("Executor APIs: getconnections=%s firesignal=%s hookmetamethod=%s writefile=%s readfile=%s",
            type(getApiFn("getconnections")) == "function" and "yes" or "no",
            type(getApiFn("firesignal")) == "function" and "yes" or "no",
            type(getApiFn("hookmetamethod")) == "function" and "yes" or "no",
            type(fs.writefile) == "function" and "yes" or "no",
            type(fs.readfile) == "function" and "yes" or "no")
        if S.hookErr ~= "" then add("Anti-AFK: %s", S.hookErr) end
        return table.concat(lines, "\n")
    end

    --==========================================================
    -- step / snapshot / refresh / stop
    --==========================================================
    local function step()
        if S.stopped then return end
        loadModules()
        local t = now()
        if t - S.chamTick >= 0.1 then
            S.chamTick = t
            pcall(updateChams)
        end
        if t - S.radarTick >= 0.25 then
            S.radarTick = t
            pcall(updateRadar)
        end
        if not cfg.Enabled then
            reelRelease()
            if cfg.ReelAuto then pcall(assistRemove) end
            setStatus("Disabled", "")
            return
        end
        S.note = ""
        local state = rodState()
        setStatus(state ~= nil and stateName(state) or "No rod")
        if cfg.Cast then pcall(castStep) end
        if cfg.Shake then pcall(shakeStep) end
        if cfg.Reel or cfg.ReelAuto then pcall(reelStep) else reelRelease() end
        if cfg.Hook then pcall(hookStep) end
        if cfg.FastReel then pcall(fastReelStep) end
        if cfg.AutoSell and (tonumber(cfg.SellEvery) or 0) > 0 then pcall(sellLoop) end
        if cfg.AutoBait then pcall(baitStep) end
        pcall(floatStep)
    end

    local function snapshot()
        local state = rodState()
        local reelInfo = ""
        if S.reelSeen > 0 then
            reelInfo = string.format("%d%% %s%s", math.floor((tonumber(S.reelProg) or 0) + 0.5),
                S.reelAssist and "auto-lock" or (S.reelOnBar and "on-bar" or "off-bar"),
                S.reelPerfect and "" or " !perfect")
        end
        return {
            master = cfg.Enabled == true,
            status = S.status,
            note = S.note,
            rodState = state ~= nil and stateName(state) or "No rod",
            reel = reelInfo,
            fish = S.reelFish,
            bait = currentBaitName(),
            caught = caughtCount(),
            castPath = S.castPath,
            castErr = S.castErr,
            shakeErr = S.shakeErr,
            baitMsg = S.baitMsg,
            baitEquipMsg = S.baitEquipMsg,
            floatMsg = S.floatMsg,
            radarMsg = S.radarMsg,
            spotsMsg = S.spotsMsg,
        }
    end

    local function refreshVisuals()
        pcall(updateChams)
        pcall(updateRadar)
    end

    local function refreshReel()
        if not (cfg.Reel or cfg.ReelAuto) then
            pcall(assistRemove)
            reelRelease()
        end
    end

    local function updateRadarOff()
        for inst, orig in pairs(S.radarSaved) do
            pcall(function() if inst.Parent ~= nil then inst.Enabled = orig end end)
        end
        table.clear(S.radarSaved)
    end

    local function stop()
        if S.chargeHeld then releaseCharge("Unloaded during charge", true) end
        if S.stopped then return end
        S.stopped = true
        S.antiAfk = false
        pcall(assistRemove)
        reelRelease()
        pcall(applyChams, nil, S.rodChamSaved, false)
        pcall(applyChams, nil, S.bodyChamSaved, false)
        pcall(updateRadarOff)
        for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
        table.clear(S.conns)
        S.settleGen = S.settleGen + 1
    end

    loadSpots()

    return {
        cfg = cfg, state = S, diag = diag, ctl = ctl,
        step = step, stop = stop, snapshot = snapshot, diagnostics = diagnostics,
        loadModules = loadModules, rodTool = rodTool, rodState = rodState, equipRod = equipRod,
        castRemote = castRemote, castStep = castStep, castOnce = castOnce, unlockCast = unlockCast, chargeStep = chargeStep, perfectCastStep = perfectCastStep, reelStep = reelStep, reelRelease = reelRelease,
        simulate = simulate, smoothStep = smoothStep, assistInstall = assistInstall, assistRemove = assistRemove,
        assistHook = assistHook, shakeStep = shakeStep, findDial = findDial, fireActivated = fireActivated,
        sellNow = sellNow, nearestAngler = nearestAngler, refreshBaits = refreshBaits,
        currentBaitName = currentBaitName, equipBait = equipBait, plainText = plainText,
        travel = travel, settle = settle, groundY = groundY, standFor = standFor, spotMode = spotMode,
        spotNames = function() return SPOT_NAMES end,
        refreshVisuals = refreshVisuals, refreshReel = refreshReel, updateChams = updateChams,
        updateRadar = updateRadar, updateRadarOff = updateRadarOff, applyAntiAfk = applyAntiAfk,
        learnSpot = function(name, x, y, z) S.learned[name] = { x = x, y = y, z = z } end,
        saveSpots = saveSpots,
    }
end

--==============================================================
-- Menu (extracted Miku_fixed.lua layer) + Fisch pages
--==============================================================
local menuBracket, menuWindow = nil, nil
local menuOpen = false
local menuInfoTick = nil
local menuConnections = {}
local menuNotify = nil
local menuLabelSet = {}

local function releaseMenuFocus()
    local screen = menuBracket and (menuBracket.Gui or menuBracket.ScreenAsset) or nil
    if screen then
        pcall(function()
            for _, d in ipairs(screen:GetDescendants()) do
                if d:IsA("TextBox") then
                    pcall(function() d:ReleaseFocus() end)
                end
            end
        end)
    end
    pcall(function()
        local uis = game:GetService("UserInputService")
        if uis and uis.ReleaseFocus then uis:ReleaseFocus() end
    end)
end

local function setMenuVisible(v)
    if not menuWindow then return end
    local want = v == true
    menuOpen = want
    if not want then releaseMenuFocus() end
    pcall(function() menuWindow:SetMenu(want) end)
    if not want then
        pcall(function() RunService:SetRobloxGuiFocused(false) end)
        releaseMenuFocus()
    end
end

local function showNotice(title, body)
    local parent = uiParent()
    if not parent then return end
    local ok = pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "FischHubNotice"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 2147483000
        gui.Parent = parent
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0)
        f.Position = UDim2.new(0.5, 0, 0, 16)
        f.Size = UDim2.fromOffset(560, 84)
        f.BackgroundColor3 = Color3.fromRGB(18, 14, 24)
        f.BorderSizePixel = 0
        f.Parent = gui
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 10)
        c.Parent = f
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Size = UDim2.fromScale(1, 1)
        l.TextWrapped = true
        l.Font = Enum.Font.GothamMedium
        l.TextSize = 14
        l.TextColor3 = Color3.fromRGB(255, 220, 230)
        l.Text = tostring(title) .. "\n" .. tostring(body)
        l.Parent = f
        task.delay(14, function() pcall(function() gui:Destroy() end) end)
    end)
    if not ok then pcall(function() parent = nil end) end
end

local BoatCfg = { enabled = false, speed = 100 }
local function createBoatSpeed(player, cfg)
    local stopped = false
    local api = { status = "Off" }
    function api.step()
        if stopped then return end
        if not cfg.enabled then api.status = "Off"; return end
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local seat = hum and hum.SeatPart
        if not hum or hum.Health <= 0 or not seat or not seat:IsA("VehicleSeat") or seat.Occupant ~= hum then
            api.status = "Waiting for driver VehicleSeat"; return
        end
        local throttle = seat.ThrottleFloat
        if math.abs(throttle) < 0.01 then api.status = "Seated / idle"; return end
        local speed = tonumber(cfg.speed)
        if not speed or speed ~= speed then api.status = "Invalid speed"; return end
        speed = math.clamp(speed, 0, 300)
        local forward = seat.CFrame.LookVector
        local flat = Vector3.new(forward.X, 0, forward.Z)
        if flat.Magnitude < 0.001 then api.status = "Seat direction unavailable"; return end
        local velocity = seat.AssemblyLinearVelocity
        local target = flat.Unit * speed * math.clamp(throttle, -1, 1)
        seat.AssemblyLinearVelocity = Vector3.new(target.X, velocity.Y, target.Z)
        api.status = string.format("Active: %.0f studs/s", speed)
    end
    function api.stop() stopped = true; api.status = "Stopped" end
    return api
end
local BoatSpeed = createBoatSpeed(LP, BoatCfg)

local function buildMenu(FE)
    local okLoad, Bracket = pcall(loadBracket)
    if not okLoad or type(Bracket) ~= "table" then
        error("FlixUiLib load failed: " .. tostring(Bracket))
    end
    menuBracket = Bracket
    AvatarMenuStyle = Bracket:GetVisualStyle()
    pcall(function() if Bracket.Gui then Bracket.Gui.DisplayOrder = 2147482500 end end)
    pcall(function() protectGui(Bracket.Gui) end)

    local W = Bracket:Window({
        Name = "Fisch Hub",
        Footer = "Fisch",
        Version = "v" .. VERSION,
        Color = Color3.fromRGB(255, 144, 179),
        Size = UDim2.new(0, 560, 0, 560),
        Position = UDim2.new(0.5, -280, 0.5, -280),
        Enabled = true,
    })
    menuWindow = W
    menuOpen = true
    local rawSetMenu = W.SetMenu
    if type(rawSetMenu) == "function" then
        W.SetMenu = function(self, v)
            menuOpen = v == true
            return rawSetMenu(self, v)
        end
    end
    pcall(function()
        local gui = Bracket.Gui
        if not gui then return end
        for _, child in ipairs(gui:GetChildren()) do
            if child:IsA("Frame") and child.Size == UDim2.fromOffset(562, 366) then
                menuOpen = child.Visible ~= false
                child:GetPropertyChangedSignal("Visible"):Connect(function()
                    if menuWindow == W then
                        menuOpen = child.Visible == true
                    end
                end)
                break
            end
        end
    end)
    pcall(function() W:SetColor(Color3.fromRGB(255, 144, 179)) end)

    local function notify(title, desc)
        pcall(function()
            W:Notify({ Title = tostring(title or "Fisch Hub"), Text = tostring(desc or ""), Duration = 4 })
        end)
    end
    menuNotify = notify
    watermark.setStatusGetter(function() return FE.snapshot() end)
    pcall(watermark.build)

    local function copyText(str)
        str = tostring(str or "")
        local fn = getApi("setclipboard") or getApi("toclipboard") or getApi("CopyToClipboard")
        if type(fn) == "function" then return (pcall(fn, str)) end
        return false
    end

    local function httpGetText(url)
        local req = getApi("request") or getApi("http_request")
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
        if not ok then notify("Rejoin failed", tostring(err)) else notify("Rejoin", "Teleport requested") end
    end

    local function hopServer()
        local ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
        if not ok then notify("Hop failed", tostring(err)) else notify("Hop", "Teleport requested (new server)") end
    end

    local function lowestServer()
        task.spawn(function()
            local body = httpGetText(string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId))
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
                notify("Lowest server", "No open server found (HTTP API unavailable?)")
                return
            end
            notify("Joining lowest server", tostring(pickPlaying) .. "/" .. tostring(pickMax) .. " players")
            local ok, err = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, LP) end)
            if not ok then notify("Teleport failed", tostring(err)) end
        end)
    end

    local function executorName()
        local fn = getApi("identifyexecutor") or getApi("getexecutorname")
        if type(fn) == "function" then
            local ok, name = pcall(fn)
            if ok and type(name) == "string" and #name > 0 then return name end
        end
        if RunService:IsStudio() then return "Studio" end
        return "Unknown"
    end

    local function syncToggle(el, v)
        if el then pcall(function() el:SetValue(v) end) end
    end
    local function syncSlider(el, v)
        if el then pcall(function() el:SetValue(v) end) end
    end
    local function syncPicker(el, c)
        if el and c then pcall(function() el:SetValue(hsvTable(c)) end) end
    end

    --================ native FlixUiLib layout: pages -> tabs -> sections ================
    local __TAB = {}
    local function __mkTab(n, page, label)
        local t = W:Tab({ Name = label or n, Page = page })
        __TAB[n] = t
        return t
    end

    local pageHome = W:AddHomeManager()
    local pageFishing = W:AddPage("Fishing", "crosshair")
    local pageFarm = W:AddPage("Farm", "gamepad")
    local pageTravel = W:AddPage("Travel", "sparkles")
    local pageVisuals = W:AddPage("Visuals", "eye")
    local pageSettings = W:AddPage("Settings", "settings")
    local __PAGES = { pageHome, pageFishing, pageFarm, pageTravel, pageVisuals, pageSettings }

    __mkTab("Info", pageHome, "Info")
    __mkTab("AutoFish", pageFishing, "Auto Fish")
    __mkTab("Farm", pageFarm, "Farm")
    __mkTab("Travel", pageTravel, "Travel")
    __mkTab("Visuals", pageVisuals, "Visuals")
    __mkTab("World", pageVisuals, "World")
    __mkTab("PlayerFX", pageVisuals, "Player FX")
    __mkTab("AvatarChanger", pageVisuals, "Avatar Changer")
    addVisualMenus(__TAB.World, __TAB.PlayerFX, __TAB.AvatarChanger)
    __mkTab("Settings", pageSettings, "Settings")
    W:AddConfigManager(pageSettings)
    __mkTab("About", pageSettings, "About")

    local infoFeatureSub = nil
    local lblInfoPlayers, lblInfoSession, lblInfoFps, lblInfoPing, lblInfoGame
    local lblFStatus, lblFRod, lblFReel, lblFFish, lblFCast, lblFNote, lblFBait, lblFCaught
    local lblSellMsg, lblBaitCur, lblBaitList, lblBaitMsg
    local lblTravelMsg, lblTravelNote, lblSpotMode, lblSpotsLearn, lblFloatMsg
    local lblRadarMsg, lblAntiAfkMsg

    local function setLabel(lbl, text)
        if not lbl then return end
        text = tostring(text == nil and "" or text)
        if lbl.Text ~= text then pcall(function() lbl:SetText(text) end) end
    end

    --================ Info tab ================
    do
        local tabInfo = __TAB["Info"]
        local userName = LP and LP.Name or "player"
        local displayName = LP and (LP.DisplayName ~= "" and LP.DisplayName or LP.Name) or "Player"
        local secSession = tabInfo:Section({ Name = "Session", Side = "Left" })
        secSession:Label({ Text = "Welcome back, " .. tostring(displayName) .. " (@" .. tostring(userName) .. ")" })
        secSession:Label({ Text = "Executor: " .. executorName() })
        lblInfoPlayers = secSession:Label({ Text = "Players: —" })
        lblInfoSession = secSession:Label({ Text = "Session: 0s" })
        lblInfoFps = secSession:Label({ Text = "FPS: —" })
        lblInfoPing = secSession:Label({ Text = "Ping: — ms" })

        local secDiag = tabInfo:Section({ Name = "Diagnostics", Side = "Left" })
        local lblDiag = secDiag:Label({ Text = "Fisch API diagnostics not run yet.\nPress Run diagnostics to probe every game path this script uses." })
        secDiag:Button({ Name = "Run diagnostics", Callback = function()
            local ok, text = pcall(FE.diagnostics)
            text = ok and tostring(text) or ("diagnostics error: " .. tostring(text))
            setLabel(lblDiag, text)
            notify("Diagnostics", "Report updated on the Info tab")
        end })
        secDiag:Button({ Name = "Copy diagnostics", Callback = function()
            local ok, text = pcall(FE.diagnostics)
            text = ok and tostring(text) or ("diagnostics error: " .. tostring(text))
            if copyText(text) then notify("Diagnostics", "Copied to clipboard") else notify("Diagnostics", "Clipboard API unavailable") end
        end })

        local secServer = tabInfo:Section({ Name = "Server", Side = "Right" })
        lblInfoGame = secServer:Label({ Text = "Game: Fisch target · placeId 131716211654599" })
        secServer:Button({ Name = "Rejoin same server", Callback = rejoinServer })
        secServer:Button({ Name = "Hop to a new server", Callback = hopServer })
        secServer:Button({ Name = "Hop to lowest population", Callback = lowestServer })
        secServer:Button({ Name = "Copy JobId", Callback = function()
            if copyText(tostring(game.JobId or "")) then notify("Server", "JobId copied") else notify("Server", "Clipboard API unavailable") end
        end })

        local secAbout = tabInfo:Section({ Name = "Build", Side = "Right" })
        secAbout:Label({ Text = "Fisch Hub v" .. VERSION .. " · FlixUiLib menu layer from Miku_fixed.lua" })
        infoFeatureSub = secAbout:Label({ Text = "Feature list" })
        secAbout:Label({ Text = "All automation toggles start OFF.\nUse Auto Fish → Master switch to enable the loop.\nNo live Roblox verification was possible at build time — run Diagnostics in-game." })
    end

    --================ Auto Fish tab ================
    do
        local tab = __TAB["AutoFish"]
        local cfg = FE.cfg
        local sec = tab:Section({ Name = "Cast & Reel", Side = "Left" })
        sec:Toggle({ Name = "Master switch", Flag = "f_master", Value = false, Callback = function(v)
            cfg.Enabled = v == true
            if not cfg.Enabled then
                pcall(FE.reelRelease)
                if cfg.ReelAuto then pcall(FE.assistRemove) end
            end
        end })
        sec:Toggle({ Name = "Auto cast", Flag = "f_cast", Value = false, Callback = function(v) cfg.Cast = v == true end })
        sec:Toggle({ Name = "Auto Perfect cast (hold + green)", Flag = "f_auto_perfect_cast", Value = false, Callback = function(v)
            cfg.AutoPerfectCast = v == true
            if not cfg.AutoPerfectCast then FE.chargeStep() end
        end })
        sec:Label({ Text = "Auto Perfect cast runs without Master/Auto cast. Equip rod, enable, close menu: holds LMB itself and releases on green. Waits for the fishing cycle before recasting. Failure pauses until Retry / unlock." })
        sec:Toggle({ Name = "Perfect cast (release on green)", Flag = "f_perfect_cast", Value = false, Callback = function(v)
            cfg.PerfectCast = v == true
            if not cfg.PerfectCast then FE.chargeStep() end
        end })
        sec:Slider({ Name = "Release anticipation", Flag = "f_cast_release_lead", Min = 0, Max = 0.1, Precise = 3,
            Unit = " s", Value = 0, Callback = function(v)
                if type(v) == "number" and v == v then cfg.CastReleaseLead = clamp(v, 0, 0.1) end
            end })
        sec:Button({ Name = "Capture cast meter (in 3 seconds)", Callback = function()
            notify("Cast meter", "Close the menu and HOLD LMB so the cast meter stays visible. Capture in 3 seconds.")
            task.spawn(function()
                task.wait(3)
                if FE.state.stopped then return end
                local rows = {}
                local roots = { LP:FindFirstChildOfClass("PlayerGui"), LP.Character }
                for _, root in pairs(roots) do
                    if root then
                        for _, inst in ipairs(root:GetDescendants()) do
                            if inst:IsA("GuiObject") then
                                pcall(function()
                                    local size = inst.AbsoluteSize
                                    if not inst.Visible or size.X < 1 or size.Y < 1 then return end
                                    local parent = inst.Parent
                                    while parent and parent ~= root do
                                        if parent:IsA("GuiObject") and not parent.Visible then return end
                                        if parent:IsA("LayerCollector") and not parent.Enabled then return end
                                        parent = parent.Parent
                                    end
                                    local row = { path = inst:GetFullName(), class = inst.ClassName,
                                        x = inst.AbsolutePosition.X, y = inst.AbsolutePosition.Y,
                                        width = size.X, height = size.Y,
                                        color = inst.BackgroundColor3:ToHex(), transparency = inst.BackgroundTransparency }
                                    if inst:IsA("TextLabel") or inst:IsA("TextButton") then row.text = inst.Text end
                                    if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
                                        row.image, row.imageColor = inst.Image, inst.ImageColor3:ToHex()
                                    end
                                    rows[#rows + 1] = row
                                end)
                            end
                        end
                    end
                end
                local text = HttpService:JSONEncode({ kind = "cast-meter-capture", ui = rows })
                local copy = apiFn("setclipboard") or apiFn("toclipboard")
                local copied = copy and pcall(copy, text)
                log(text)
                notify("Cast meter", tostring(#rows) .. " UI objects captured; " .. (copied and "copied to clipboard" or "printed to console"))
            end)
        end })
        sec:Button({ Name = "Cast once (uses selected power)", Callback = function()
            if cfg.PerfectCast or cfg.AutoPerfectCast then
                notify("Cast", "Close menu within 10 seconds; one charge will start after closing.")
                task.spawn(function()
                    local deadline = os.clock() + 10
                    while menuOpen and os.clock() < deadline and not FE.state.stopped do task.wait(0.05) end
                    if menuOpen or FE.state.stopped then return end
                    local ok, msg = FE.castOnce()
                    notify("Cast", (ok and "OK: " or "Not sent: ") .. tostring(msg))
                end)
            else
                local ok, msg = FE.castOnce()
                notify("Cast", (ok and "OK: " or "Not sent: ") .. tostring(msg))
            end
        end })
        sec:Button({ Name = "Retry / unlock cast", Callback = function()
            local ok, msg = FE.unlockCast()
            notify("Cast", ok and "Unlocked. Auto cast may send again; or press Cast once." or tostring(msg))
        end })
        sec:Slider({ Name = "Cast confirmation timeout", Flag = "f_cast_confirm", Min = 2, Max = 30, Precise = 1,
            Unit = " s", Value = 8, Callback = function(v)
                if type(v) == "number" and v == v then cfg.CastConfirmTimeout = clamp(v, 2, 30) end
            end })
        sec:Label({ Text = "Perfect mode holds LMB and releases at power.powerbar.green using the top edge of bar. Close menu before charging. Also assists a manual LMB hold without Master. No cast remote in Perfect mode. Anticipation compensates late release; start at 0. Timeout pauses casting." })
        sec:Slider({ Name = "Cast power", Flag = "f_cast_power", Min = 0, Max = 1, Precise = 2, Value = 1, Callback = function(v) cfg.CastPower = v end })
        sec:Slider({ Name = "Cast pause", Flag = "f_cast_pause", Min = 0.5, Max = 5, Precise = 1, Unit = " s", Value = 1.6, Callback = function(v) cfg.CastPause = v end })
        sec:Slider({ Name = "Cast retry delay", Flag = "f_cast_retry", Min = 0.5, Max = 5, Precise = 1, Unit = " s", Value = 1.5, Callback = function(v) cfg.CastRetry = v end })
        sec:Toggle({ Name = "Auto equip rod", Flag = "f_autoequip", Value = false, Callback = function(v) cfg.AutoEquip = v == true end })
        sec:Toggle({ Name = "Hook clicks while Searching", Flag = "f_hook", Value = false, Callback = function(v) cfg.Hook = v == true end })
        sec:Toggle({ Name = "Auto shake", Flag = "f_shake", Value = false, Callback = function(v) cfg.Shake = v == true end })
        sec:Toggle({ Name = "Shake via mouse click", Flag = "f_shake_gui", Value = false, Callback = function(v) cfg.ShakeGui = v == true end })
        sec:Toggle({ Name = "Auto reel (prediction)", Flag = "f_reel", Value = false, Callback = function(v)
            cfg.Reel = v == true
            FE.refreshReel()
        end })
        sec:Toggle({ Name = "Auto lock (Perfect bar snap)", Flag = "f_reel_auto", Value = false, Callback = function(v)
            cfg.ReelAuto = v == true
            FE.refreshReel()
        end })
        sec:Slider({ Name = "Reel horizon", Flag = "f_reel_horizon", Min = 0.05, Max = 0.8, Precise = 2, Unit = " s", Value = 0.35, Callback = function(v) cfg.ReelHorizon = v end })
        sec:Slider({ Name = "Reel flip penalty", Flag = "f_reel_flip", Min = 0, Max = 0.5, Precise = 2, Value = 0.10, Callback = function(v) cfg.ReelFlip = v end })
        sec:Toggle({ Name = "Reel via mouse press", Flag = "f_reel_mouse", Value = false, Callback = function(v) cfg.ReelMouse = v == true end })
        sec:Toggle({ Name = "Instant reel remote (experimental)", Flag = "f_fast_reel", Value = false, Callback = function(v) cfg.FastReel = v == true end })

        local sec2 = tab:Section({ Name = "Status", Side = "Right" })
        lblFStatus = sec2:Label({ Text = "Status: Disabled" })
        lblFRod = sec2:Label({ Text = "Rod: —" })
        lblFReel = sec2:Label({ Text = "Reel: —" })
        lblFFish = sec2:Label({ Text = "Fish: —" })
        lblFCast = sec2:Label({ Text = "Cast path: —" })
        lblFNote = sec2:Label({ Text = "Note: —" })
        lblFBait = sec2:Label({ Text = "Bait: —" })
        lblFCaught = sec2:Label({ Text = "Caught (session attribute): —" })
        sec2:Button({ Name = "Release reel input", Callback = function()
            pcall(FE.reelRelease)
            notify("Reel", "Input released")
        end })
        sec2:Label({ Text = "Pipeline: master → auto equip → cast → shake → reel/auto-lock → farm → surface guard.\nEvery path is verified at runtime; missing paths show up in Status/Note and Diagnostics." })
    end

    --================ Farm tab ================
    do
        local tab = __TAB["Farm"]
        local cfg = FE.cfg
        local secSell = tab:Section({ Name = "Selling", Side = "Left" })
        secSell:Toggle({ Name = "Auto sell", Flag = "f_auto_sell", Value = false, Callback = function(v) cfg.AutoSell = v == true end })
        secSell:Slider({ Name = "Sell every", Flag = "f_sell_every", Min = 5, Max = 180, Precise = 0, Unit = " s", Value = 45, Callback = function(v) cfg.SellEvery = v end })
        secSell:Slider({ Name = "Angler radius", Flag = "f_sell_radius", Min = 8, Max = 60, Precise = 0, Unit = " studs", Value = 24, Callback = function(v) cfg.SellRadius = v end })
        secSell:Button({ Name = "Sell now", Callback = function()
            local ok, msg = FE.sellNow(true)
            setLabel(lblSellMsg, msg)
            notify("Sell", msg)
        end })
        lblSellMsg = secSell:Label({ Text = "Auto sell triggers after a new catch and cooldown; needs a nearby angler/vendor/dealer NPC and events.SellAll." })

        local secBait = tab:Section({ Name = "Bait", Side = "Right" })
        secBait:Toggle({ Name = "Auto bait", Flag = "f_auto_bait", Value = false, Callback = function(v) cfg.AutoBait = v == true end })
        secBait:Textbox({ Name = "Bait name", Flag = "f_bait_name", Placeholder = "Keep current", Value = "Keep current", Callback = function(v)
            cfg.BaitName = (v == nil or v == "") and "Keep current" or tostring(v)
        end })
        secBait:Button({ Name = "Refresh bait list", Callback = function()
            local list = FE.refreshBaits()
            setLabel(lblBaitList, table.concat(list or {}, ", ") .. " — " .. tostring(FE.state.baitMsg))
            notify("Bait list", tostring(FE.state.baitMsg))
        end })
        secBait:Button({ Name = "Equip bait now", Callback = function()
            local ok, msg = FE.equipBait(cfg.BaitName)
            setLabel(lblBaitMsg, msg)
            notify("Bait", msg)
        end })
        lblBaitList = secBait:Label({ Text = "Available bait types: press Refresh bait list" })
        lblBaitCur = secBait:Label({ Text = "Current bait: —" })
        lblBaitMsg = secBait:Label({ Text = "Equip uses backpack inventory tiles (ItemName); open the inventory once if tiles are not created." })
    end

    --================ Travel tab ================
    do
        local tab = __TAB["Travel"]
        local cfg = FE.cfg
        local names = FE.spotNames()
        local selectedSpot = names[1] or "Moosewood"

        local function describe(name)
            local mode = FE.spotMode(name)
            if mode == "water" then
                return "mode = water → fished above a deep volume; character is placed on the measured surface height and the surface guard floats you back if you sink."
            elseif mode == "shore" then
                return "mode = shore → character is placed on measured solid ground near the fishing volume."
            end
            return "mode unknown"
        end

        local secT = tab:Section({ Name = "Travel", Side = "Left" })
        local dd = secT:Dropdown({
            Name = "Destination", Flag = "f_travel_spot",
            List = singleSelectList(names, 1, function(i)
                selectedSpot = names[i] or selectedSpot
                setLabel(lblSpotMode, describe(selectedSpot))
            end),
        })
        lblSpotMode = secT:Label({ Text = describe(selectedSpot) })
        secT:Button({ Name = "Teleport", Callback = function()
            local ok, msg = FE.travel(selectedSpot)
            setLabel(lblTravelMsg, (ok and "OK: " or "FAILED: ") .. tostring(msg))
            notify("Travel", msg)
        end })
        secT:Toggle({ Name = "Surface guard (float in open water)", Flag = "f_tp_float", Value = cfg.TpFloat == true, Callback = function(v)
            cfg.TpFloat = v == true
        end })
        lblTravelMsg = secT:Label({ Text = "No teleport attempted yet." })
        secT:Label({ Text = "Uses client-side PivotTo (server anti-cheat may reject). Spots are third-party measured reference data from xividhub AutoFish; validate in-game with Diagnostics first." })

        local boat = tab:Section({ Name = "Speed Boat", Side = "Left" })
        boat:Toggle({ Name = "Speed Boat", Flag = "boat_enabled", Value = false, Callback = function(v)
            BoatCfg.enabled = v == true
        end })
        boat:Slider({ Name = "Boat speed", Flag = "boat_speed", Min = 0, Max = 300, Precise = 0,
            Unit = " studs/s", Value = BoatCfg.speed, Callback = function(v)
                if type(v) == "number" and v == v then BoatCfg.speed = math.clamp(v, 0, 300) end
            end })
        boat:Label({ Text = "Driver VehicleSeat + throttle only; preserves vertical velocity and native steering. Custom boat controllers/server authority may override this." })
        boat:Button({ Name = "Print boat status", Callback = function() log(BoatSpeed.status) end })

        local secInfo = tab:Section({ Name = "Spots", Side = "Right" })
        lblSpotsLearn = secInfo:Label({ Text = "Learned spots: 0" })
        lblFloatMsg = secInfo:Label({ Text = "Surface guard: off (no water destination yet)" })
        secInfo:Button({ Name = "Save spotted position", Callback = function()
            pcall(FE.saveSpots)
            notify("Spots", "Learned spots saved")
        end })
        secInfo:Label({ Text = "Water destinations: Scallop Ocean, Deep Ocean, Grand Reef, Atlantis, Desolate Deep, Living Garden, Toxic Grove, Vertigo, The Depths, Enchanted Crevice.\nMineshaft and Keepers Altar use shore spots because the surface above them is not survivable." })
    end

    --================ Visuals tab ================
    do
        local tab = __TAB["Visuals"]
        local cfg = FE.cfg
        local secRod = tab:Section({ Name = "Rods", Side = "Left" })
        secRod:Toggle({ Name = "Rod chams", Flag = "f_rod_chams", Value = false, Callback = function(v)
            cfg.RodChams = v == true
            FE.refreshVisuals()
        end })
        secRod:Toggle({ Name = "Body rod chams", Flag = "f_body_chams", Value = false, Callback = function(v)
            cfg.BodyRodChams = v == true
            FE.refreshVisuals()
        end })
        local mats = {}
        for i, m in ipairs(CHAM_MATERIALS) do mats[i] = m end
        secRod:Dropdown({ Name = "Cham material", Flag = "f_cham_mat",
            List = singleSelectList(mats, 1, function(i)
                cfg.ChamMaterial = mats[i]
                FE.refreshVisuals()
            end),
        })
        secRod:Colorpicker({ Name = "Cham color", Flag = "f_cham_color", Value = hsvTable(Color3.fromRGB(100, 100, 255)), Callback = function(_, color)
            if color then cfg.ChamColor = color; FE.refreshVisuals() end
        end })
        secRod:Label({ Text = "Applies material/color to equipped rod (Details descendants + handle) and character.RodBodyModel.Details + handle. Original Color/Material per instance are restored when toggled off or on unload." })

        local secWorld = tab:Section({ Name = "World", Side = "Right" })
        secWorld:Toggle({ Name = "Fish abundance radar", Flag = "f_fish_radar", Value = false, Callback = function(v)
            cfg.FishRadar = v == true
            FE.refreshVisuals()
        end })
        lblRadarMsg = secWorld:Label({ Text = "Radar: off" })
        secWorld:Label({ Text = "Enables radar1/radar2 BillboardGui on workspace.zones.fishing parts carrying an Abundance StringValue; original Enabled state is restored on toggle off/unload." })
        secWorld:Toggle({ Name = "Anti-AFK (afk remote hook)", Flag = "f_anti_afk", Value = false, Callback = function(v)
            FE.applyAntiAfk(v == true)
        end })
        lblAntiAfkMsg = secWorld:Label({ Text = "Anti-AFK: off" })
        secWorld:Label({ Text = "Hooks game __namecall and rewrites the afk FireServer argument to false while enabled. Requires hookmetamethod; wrapper stays installed but inert after disabling." })
    end

    --================ Settings tab (ported from Miku_fixed.lua) ================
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
            AvatarMenuStyle = Bracket:GetVisualStyle()
            AvatarMenuStyle.accent = accent
            if avatarEditor then pcall(avatarEditor.applyMenuStyle) end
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
            Name = "Watermark", Flag = "set_wm_on", Value = MenuCfg.watermark.on,
            Callback = function(v) MenuCfg.watermark.on = v == true end,
        })
        setEls.wmGlow = secWm:Toggle({
            Name = "Watermark glow", Flag = "set_wm_glow", Value = MenuCfg.watermark.glow,
            Callback = function(v) MenuCfg.watermark.glow = v == true; watermark.applyColors() end,
        })
        setEls.wmSpeed = secWm:Slider({
            Name = "Watermark speed", Flag = "set_wm_speed", Min = 0, Max = 4, Precise = 1, Unit = "x",
            Value = MenuCfg.watermark.speed,
            Callback = function(v) MenuCfg.watermark.speed = v end,
        })
        setEls.wmOpacity = secWm:Slider({
            Name = "Watermark opacity", Flag = "set_wm_opacity", Min = 0.2, Max = 1, Precise = 2,
            Value = MenuCfg.watermark.opacity,
            Callback = function(v) MenuCfg.watermark.opacity = v; watermark.applyColors() end,
        })

        local function resetWatermark()
            MenuCfg.watermark.on = true
            MenuCfg.watermark.glow = true
            MenuCfg.watermark.speed = 1.6
            MenuCfg.watermark.opacity = 1
            MenuCfg.watermark.px = 0
            MenuCfg.watermark.py = 12
            MenuCfg.watermark.accent = Color3.fromRGB(156, 86, 255)
            MenuCfg.watermark.secondary = Color3.fromRGB(214, 178, 255)
            syncToggle(setEls.wmOn, true)
            syncToggle(setEls.wmGlow, true)
            syncSlider(setEls.wmSpeed, 1.6)
            syncSlider(setEls.wmOpacity, 1)
            watermark.applyColors()
            watermark.syncPosition()
        end
        secWm:Button({ Name = "Reset watermark", Callback = resetWatermark })

        local secHelp = tabSettings:Section({ Name = "Controls", Side = "Right" })
        secHelp:Label({ Text = "RightShift — open / close the menu\nWatermark — drag the pill to move it, hover to expand\nSettings apply live for this session" })
        local secCfgNote = tabSettings:Section({ Name = "Configs", Side = "Right" })
        secCfgNote:Label({ Text = "Presets live in the Configs tab on this page — create, save, load, delete." })
        local secFlix = tabSettings:Section({ Name = "FlixUiLib", Side = "Right" })
        setEls.flixWm = secFlix:Toggle({
            Name = "Flix watermark bar", Flag = "set_flix_wm", Value = false,
            Callback = function(v) pcall(function() W:SetWatermark(v) end) end,
        })
        setEls.flixKeys = secFlix:Toggle({
            Name = "Keybind list", Flag = "set_flix_keys", Value = false,
            Callback = function(v) pcall(function() W:SetKeybindList(v) end) end,
        })
        pcall(function() W:SetWatermark(false) end)
        pcall(function() W:SetKeybindList(false) end)
        secFlix:Label({ Text = "Native FlixUiLib window widgets.\nKeybind list shows active keybind items." })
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
                if setEls.flixWm then syncToggle(setEls.flixWm, false) end
                if setEls.flixKeys then syncToggle(setEls.flixKeys, false) end
                pcall(function() W:SetWatermark(false) end)
                pcall(function() W:SetKeybindList(false) end)
            end,
        })
    end

    --================ About tab ================
    do
        local tabAbout = __TAB["About"]
        local secAbout = tabAbout:Section({ Name = "Fisch Hub", Side = "Left" })
        secAbout:Label({ Text = "v" .. VERSION .. "\nStandalone Fisch script · FlixUiLib menu layer from Miku_fixed.lua" })
        secAbout:Button({
            Name = "Unload script",
            Callback = function()
                if type(GENV.FischHub) == "table" and type(GENV.FischHub.stop) == "function" then
                    pcall(GENV.FischHub.stop)
                end
            end,
        })
        secAbout:Button({ Name = "Run diagnostics", Callback = function()
            local ok, text = pcall(FE.diagnostics)
            text = ok and tostring(text) or ("diagnostics error: " .. tostring(text))
            notify("Diagnostics", string.sub(text, 1, 180) .. (#text > 180 and "…" or ""))
            log(text)
        end })
        secAbout:Label({ Text = "Open-source feature references:\n• xividhub AutoFish — rod states, cast RF, reel prediction/auto-lock, shake, sell/bait, measured ISLANDS/DEEP_SPOTS travel\n• xataxell/fisch script.lua — rod.events.cast, reelfinished, shake fallback, rod/body chams, fish abundance radar, afk hook\n• tgfgrrf/Fisch — SellAll / afk / reelfinished / server hop reference\nCoordinates are third-party reference data and were not live-verified here." })
        local secKeys = tabAbout:Section({ Name = "Controls", Side = "Right" })
        secKeys:Label({ Text = "RightShift — open / close menu\nConfigs tab — save/load/delete presets, set autoload\nMaster switch is on Auto Fish tab\nAll automation toggles default OFF; surface guard defaults ON" })
        secKeys:Label({ Text = "Session state: " .. tostring(game.PlaceId) .. " · " .. tostring(game.JobId ~= "" and string.sub(game.JobId, 1, 12) or "Studio") })
    end

    --================ info tick (labels) ================
    local sessionStart = os.clock()
    local infoAcc = 0
    menuInfoTick = function(dt, nowClock, fps)
        infoAcc = infoAcc + (tonumber(dt) or 0)
        if infoAcc < 0.4 then return end
        infoAcc = 0
        local snap = FE.snapshot()
        local players = #Players:GetPlayers()
        local maxPlayers = Players.MaxPlayers or 0
        local sec = math.max(0, math.floor((tonumber(nowClock) or os.clock()) - sessionStart))
        local ping = 0
        pcall(function()
            ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
        end)
        setLabel(lblInfoPlayers, string.format("Players: %d/%d", players, maxPlayers))
        setLabel(lblInfoSession, string.format("Session: %02d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60))
        setLabel(lblInfoFps, "FPS: " .. tostring(fps or "—"))
        setLabel(lblInfoPing, "Ping: " .. tostring(ping) .. " ms")

        setLabel(lblFStatus, "Status: " .. (snap.master and "master ON" or "master OFF") .. " · " .. tostring(snap.status))
        setLabel(lblFRod, "Rod: " .. tostring(snap.rodState) .. " · state: " .. tostring(snap.status))
        setLabel(lblFReel, "Reel: " .. (snap.reel ~= "" and snap.reel or "—"))
        setLabel(lblFFish, "Fish: " .. (snap.fish ~= "" and snap.fish or "—"))
        setLabel(lblFCast, "Cast path: " .. ((snap.castPath ~= "" and snap.castPath or "—") .. (snap.castErr ~= "" and (" · " .. snap.castErr) or "")))
        local note = snap.note
        if note == "" then
            if FE.state.shakeErr and FE.state.shakeErr ~= "" then note = FE.state.shakeErr end
            if FE.state.assistErr and FE.state.assistErr ~= "" then note = FE.state.assistErr end
            if FE.state.baitEquipMsg and FE.state.baitEquipMsg ~= "" and FE.cfg.AutoBait then note = FE.state.baitEquipMsg end
        end
        setLabel(lblFNote, "Note: " .. (note ~= "" and note or "—"))
        setLabel(lblFBait, "Bait: " .. (snap.bait ~= "" and snap.bait or "—"))
        setLabel(lblFCaught, "Caught (session attribute): " .. tostring(snap.caught))

        setLabel(lblBaitCur, "Current bait: " .. (snap.bait ~= "" and snap.bait or "—"))
        if snap.baitMsg ~= "" then setLabel(lblBaitList, "Bait list: " .. snap.baitMsg) end
        if snap.baitEquipMsg ~= "" then setLabel(lblBaitMsg, snap.baitEquipMsg) end
        setLabel(lblFloatMsg, "Surface guard: " .. (snap.floatMsg ~= "" and snap.floatMsg or "idle"))
        local learned = 0
        for _ in pairs(FE.state.learned) do learned = learned + 1 end
        setLabel(lblSpotsLearn, "Learned spots: " .. tostring(learned) .. (snap.spotsMsg ~= "" and (" · " .. snap.spotsMsg) or ""))
        setLabel(lblRadarMsg, "Radar: " .. (snap.radarMsg ~= "" and snap.radarMsg or (FE.cfg.FishRadar and "scanning…" or "off")))
        setLabel(lblAntiAfkMsg, "Anti-AFK: " .. (FE.cfg.AntiAFK and (FE.state.hookInstalled and "hook installed (active)" or ("unavailable — " .. tostring(FE.state.hookErr ~= "" and FE.state.hookErr or "not installed"))) or "off"))
        if infoFeatureSub then
            pcall(function()
                local tabTotal = 0
                for _, p in ipairs(__PAGES) do tabTotal = tabTotal + #(p.tabs or {}) end
                setLabel(infoFeatureSub, string.format("%d controls across %d tabs in this build", #(W.Elements or {}), tabTotal))
            end)
        end
    end

    --================ RightShift menu toggle ================
    menuConnections[#menuConnections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
        if input.KeyCode == Enum.KeyCode.RightShift then
            local open = menuOpen
            -- Fisch may consume Shift even while this menu is hidden.
            -- This dedicated menu key must work regardless of gameProcessedEvent.
            setMenuVisible(not open)
            return
        end
    end)

    return W
end

--==============================================================
-- stop / cleanup
--==============================================================
local stopped = false
local FE = nil
local stop

local function doStop()
    BoatSpeed.stop()
    if stopped then return end
    stopped = true
    for _, c in ipairs(menuConnections) do pcall(function() c:Disconnect() end) end
    table.clear(menuConnections)
    if FE then pcall(FE.stop) end
    if Visuals then pcall(Visuals.stop) end
    if avatarEditor then pcall(avatarEditor.destroy); avatarEditor = nil end
    pcall(watermark.destroy)
    releaseMenuFocus()
    menuInfoTick = nil
    if menuBracket and menuBracket.FlixLib then
        pcall(function() menuBracket.FlixLib:Unload() end)
    elseif menuBracket and menuBracket.ScreenAsset then
        pcall(function() menuBracket.ScreenAsset:Destroy() end)
    end
    menuBracket, menuWindow = nil, nil
    if GENV.FischHub then GENV.FischHub = nil end
end
stop = doStop

--==============================================================
-- boot
--==============================================================
local FeatCfg = {
    Enabled = false,
    Cast = false, CastPower = 1.0, CastPause = 1.6, CastRetry = 1.5, CastTries = 5,
    PerfectCast = false, AutoPerfectCast = false, CastConfirmTimeout = 8, CastReleaseLead = 0,
    AutoEquip = false, Hook = false, HookGap = 0.35,
    Shake = false, ShakeGui = false, ShakeGap = 0.10,
    Reel = false, ReelAuto = false, ReelHorizon = 0.35, ReelFlip = 0.10, ReelMouse = false,
    FastReel = false,
    AutoSell = false, SellEvery = 45, SellRadius = 24,
    AutoBait = false, BaitName = "Keep current",
    TpFloat = true,
    RodChams = false, BodyRodChams = false, ChamMaterial = "Neon", ChamColor = Color3.fromRGB(100, 100, 255),
    FishRadar = false, AntiAFK = false,
}
local diag = { version = VERSION, err = "" }

FE = createEngine({
    cfg = FeatCfg,
    diag = diag,
    ReplicatedStorage = ReplicatedStorage,
    Workspace = Workspace,
    Player = LP,
    HttpService = HttpService,
    fs = FS,
    getApi = getApi,
    canCharge = function() return not menuOpen end,
    folder = "FischHub",
    log = function(msg) log(msg) end,
    notify = function(title, text)
        if type(menuNotify) == "function" then pcall(menuNotify, title, text) end
    end,
    makeRayParams = function()
        local p = RaycastParams.new()
        p.FilterType = Enum.RaycastFilterType.Exclude
        p.IgnoreWater = true
        return p
    end,
})

Visuals = createVisuals({ cfg = VisualCfg, Lighting = game:GetService("Lighting"), Player = LP, palettes = FISCH_SKIES })

local okMenu, menuOrErr = pcall(buildMenu, FE)
if not okMenu then
    log("menu error: " .. tostring(menuOrErr))
    showNotice("Fisch Hub menu failed", tostring(menuOrErr))
end

watermark.setStatusGetter(function()
    if FE then return FE.snapshot() end
    return { master = false, status = "idle", note = "" }
end)

local frameCount, frameAcc, fpsShown = 0, 0, 0
menuConnections[#menuConnections + 1] = RunService.Heartbeat:Connect(function(dt)
    if stopped then return end
    frameCount = frameCount + 1
    frameAcc = frameAcc + (tonumber(dt) or 0)
    if frameAcc >= 0.5 then
        fpsShown = math.floor(frameCount / frameAcc + 0.5)
        frameCount, frameAcc = 0, 0
    end
    local nowClock = os.clock()
    local chargeOK, chargeErr = pcall(FE.perfectCastStep)
    if not chargeOK then FE.state.castErr = "Cast meter error: " .. tostring(chargeErr) end
    pcall(FE.step)
    local boatOK, boatErr = pcall(BoatSpeed.step)
    if not boatOK then BoatSpeed.status = "Error: " .. tostring(boatErr) end
    pcall(Visuals.step)
    pcall(watermark.update, nowClock)
    if menuInfoTick then pcall(menuInfoTick, dt, nowClock, fpsShown) end
end)

GENV.FischHub = {
    version = VERSION,
    stop = stop,
    config = FeatCfg,
    diag = diag,
    engine = FE,
    boat = BoatSpeed,
    boatConfig = BoatCfg,
    visuals = Visuals,
    visualConfig = VisualCfg,
    diagnostics = function() return FE.diagnostics() end,
    travel = function(name) return FE.travel(name) end,
}
log("v" .. VERSION .. " loaded; menu=" .. tostring(okMenu) .. " placeId=" .. tostring(game.PlaceId))
