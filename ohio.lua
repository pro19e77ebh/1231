-- Пр Вась! Как ты вась!
if game.PlaceId ~= 7239319209 then warn("[Ohio] Wrong place"); return end
local function getApi(name)
 local env = type(getgenv) == "function" and getgenv() or _G
 local value = getfenv()[name] or env[name]
 return type(value) == "function" and value or nil
end
local espProjection = (function()
    local api = {Priority = Enum.RenderPriority.Last.Value + 2}
    local function finite(value) return value == value and math.abs(value) < math.huge end
    function api.bounds(camera, top, bottom, ratio, minWidth, minHeight)
        local viewport = camera.ViewportSize
        if viewport.X <= 1 or viewport.Y <= 1 then return nil end
        local a = camera:WorldToViewportPoint(top)
        local b = camera:WorldToViewportPoint(bottom)
        if a.Z <= 0.01 or b.Z <= 0.01 then return nil end
        local cf = camera.CFrame
        -- Unit axes remove only the matrix basis scale, not its final projection.
        local center = cf.Position + cf.LookVector.Unit * 64
        local p = camera:WorldToViewportPoint(center)
        local x = camera:WorldToViewportPoint(center + cf.RightVector.Unit * 4)
        local y = camera:WorldToViewportPoint(center + cf.UpVector.Unit * 4)
        local horizontal = Vector2.new(x.X - p.X, x.Y - p.Y).Magnitude
        local vertical = Vector2.new(y.X - p.X, y.Y - p.Y).Magnitude
        if not finite(horizontal) or not finite(vertical) or vertical < 0.001 then return nil end
        local height = math.max(minHeight or 0, math.abs(b.Y - a.Y))
        local width = math.max(minWidth or 0, height * ratio * horizontal / vertical)
        local left, upper = (a.X + b.X) / 2 - width / 2, math.min(a.Y, b.Y)
        if not finite(left) or not finite(upper) or not finite(width) or not finite(height) then return nil end
        if left + width < 0 or left > viewport.X or upper + height < 0 or upper > viewport.Y then return nil end
        return left, upper, width, height, a
    end
    return api
end)()
local Library = (function()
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
			it.textbox = tb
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
		for _, name in ipairs({"writefile", "readfile", "isfile", "listfiles", "makefolder", "isfolder", "delfile"}) do
			if type(getApi(name)) ~= "function" then return false end
		end
		return true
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
		local restored, failed = 0, 0
		for flag, e in pairs(data) do
			local it = Library.Items[flag]
			if it and type(e) == "table" then
				local ok = pcall(function()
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
				if ok then restored += 1 else failed += 1 end
			end
		end
		return restored, failed
	end

	-- Portable data-only configs. No network storage, Lua evaluation or short cloud IDs.
	local ConfigTransfer = { prefix = "MIKUCFG1:", maxJson = 98304, maxCode = 131084 }
	do
		local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
		function ConfigTransfer.base64Encode(text)
			local out = {}
			for i = 1, #text, 3 do
				local a, b, c = text:byte(i, i + 2)
				local value = a * 65536 + (b or 0) * 256 + (c or 0)
				local x, y = math.floor(value / 262144) % 64 + 1, math.floor(value / 4096) % 64 + 1
				local z, w = math.floor(value / 64) % 64 + 1, value % 64 + 1
				out[#out + 1] = alphabet:sub(x, x) .. alphabet:sub(y, y)
					.. (b and alphabet:sub(z, z) or "=") .. (c and alphabet:sub(w, w) or "=")
			end
			return table.concat(out)
		end
		function ConfigTransfer.base64Decode(text)
			if #text == 0 or #text % 4 ~= 0 then return nil, "Invalid config code length" end
			local out = {}
			for i = 1, #text, 4 do
				local chars = {text:sub(i, i), text:sub(i + 1, i + 1), text:sub(i + 2, i + 2), text:sub(i + 3, i + 3)}
				local values = {}
				for j = 1, 4 do
					local at = alphabet:find(chars[j], 1, true)
					if chars[j] == "=" and j >= 3 and i + 3 == #text then values[j] = 0
					elseif at then values[j] = at - 1
					else return nil, "Invalid character or padding in config code" end
				end
				if chars[3] == "=" and chars[4] ~= "=" then return nil, "Invalid config padding" end
				if (chars[3] == "=" and values[2] % 16 ~= 0) or (chars[4] == "=" and values[3] % 4 ~= 0) then
					return nil, "Invalid config padding bits"
				end
				local value = values[1] * 262144 + values[2] * 4096 + values[3] * 64 + values[4]
				out[#out + 1] = string.char(math.floor(value / 65536) % 256)
					.. (chars[3] ~= "=" and string.char(math.floor(value / 256) % 256) or "")
					.. (chars[4] ~= "=" and string.char(value % 256) or "")
			end
			return table.concat(out)
		end
		local function finite(value)
			return type(value) == "number" and value == value and math.abs(value) < math.huge
		end
		local function color(value)
			if type(value) ~= "string" then return false end
			return value:gsub("^#", ""):match("^%x%x%x%x%x%x$") ~= nil
		end
		function ConfigTransfer.validate(data)
			if type(data) ~= "table" then return nil, "Config must be a JSON object" end
			if data.format ~= nil then
				if data.format ~= "MikuConfig" or data.version ~= 1 then return nil, "Unsupported config format/version" end
				data = data.items
			end
			if type(data) ~= "table" then return nil, "Missing config items" end
			local clean, count, ignored, total = {}, 0, 0, 0
			for flag, entry in pairs(data) do
				total += 1
				if total > 4096 then return nil, "Too many config entries" end
				if type(flag) ~= "string" or #flag > 256 then return nil, "Invalid config flag" end
				local it = Library.Items[flag]
				if not it then ignored += 1; continue end
				if type(entry) ~= "table" then return nil, "Invalid value for " .. flag end
				local value, valid = {}, false
				if it.t == "t" then
					valid = type(entry.v) == "boolean" and (entry.c == nil or (it.col ~= nil and color(entry.c)))
					value.v, value.c = entry.v, entry.c
				elseif it.t == "s" then
					valid, value.v = finite(entry.v), entry.v
				elseif it.t == "i" then
					valid, value.v = type(entry.v) == "string" and #entry.v <= 8192, entry.v
				elseif it.t == "k" then
					local okKey, key = pcall(function() return Enum.KeyCode[entry.v] end)
					local okInput, input = pcall(function() return Enum.UserInputType[entry.v] end)
					valid = type(entry.v) == "string" and #entry.v <= 64
						and (entry.v == "None" or (okKey and key ~= nil) or (okInput and input ~= nil))
						and (entry.m == nil or entry.m == "Toggle" or entry.m == "Hold" or entry.m == "Always")
					value.v, value.m = entry.v, entry.m
				elseif it.t == "c" then
					valid, value.c = color(entry.c), entry.c
				elseif it.t == "d" and type(entry.sel) == "table" then
					local selection, size = {}, 0
					valid = true
					for index, name in pairs(entry.sel) do
						size += 1
						if size > 256 or not finite(index) or index % 1 ~= 0 or index < 1 or index > #entry.sel
							or not ((type(name) == "string" and #name <= 512) or finite(name)) then valid = false; break end
						selection[index] = name
					end
					if size ~= #entry.sel then valid = false end
					value.sel = selection
				end
				if not valid then return nil, "Invalid value for " .. flag end
				clean[flag], count = value, count + 1
			end
			if count == 0 then return nil, "No compatible settings found" end
			return clean, nil, ignored
		end
		function ConfigTransfer.encode(data)
			local clean, err = ConfigTransfer.validate(data)
			if not clean then return nil, err end
			local ok, json = pcall(function() return HttpService:JSONEncode({format = "MikuConfig", version = 1, items = clean}) end)
			if not ok then return nil, "Could not encode config: " .. tostring(json):sub(1, 120) end
			if #json > ConfigTransfer.maxJson then return nil, "Config is too large to share" end
			return ConfigTransfer.prefix .. ConfigTransfer.base64Encode(json), nil, json
		end
		function ConfigTransfer.decode(text)
			if type(text) ~= "string" or #text > ConfigTransfer.maxCode then return nil, "Config code is too large" end
			text = text:gsub("^\239\187\191", ""):match("^%s*(.-)%s*$")
			if text == "" then return nil, "Paste a config code or JSON first" end
			if text:sub(1, #ConfigTransfer.prefix) == ConfigTransfer.prefix then
				local err
				text, err = ConfigTransfer.base64Decode(text:sub(#ConfigTransfer.prefix + 1):gsub("%s", ""))
				if not text then return nil, err end
			elseif text:sub(1, 1) ~= "{" then
				return nil, "Use a MIKUCFG1 code or an exported JSON object (not a short ID/URL)"
			end
			if #text > ConfigTransfer.maxJson then return nil, "Config JSON is too large" end
			local ok, data = pcall(function() return HttpService:JSONDecode(text) end)
			if not ok then return nil, "Invalid config JSON" end
			return ConfigTransfer.validate(data)
		end
	end

	function Window:ExportConfig()
		return ConfigTransfer.encode(Capture())
	end
	function Window:ImportConfig(text)
		local data, err, ignored = ConfigTransfer.decode(text)
		if not data then return false, err end
		local restored, failed = Restore(data)
		return failed == 0, string.format("Restored %d controls; skipped %d unknown; %d errors", restored, ignored, failed)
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
		local share = tab:AddSection("Share / import", "Left")
		share:AddLabel({Name = "Copy your current settings, send the code."})
		share:AddLabel({Name = "Paste another code below, then press Apply."})
		local codeBox = share:AddTextbox({Name = "Config ID / JSON", Placeholder = "MIKUCFG1:... or JSON", Skip = true})
		local fileBox = share:AddTextbox({Name = "Export / import file name", Default = "shared_config", Skip = true})
		local status = share:AddLabel({Name = "Ready (portable code, no cloud server)"})
		local function feedback(text)
			status:Set(tostring(text), true)
			self:Notify({Title = "Config sharing", Text = tostring(text), Duration = 6})
		end
		local function textOf(item)
			local textbox = item.textbox
			if textbox and textbox.Parent then return textbox.Text end
			return item.v
		end
		local function fileName()
			local name = tostring(textOf(fileBox) or ""):match("^%s*(.-)%s*$"):gsub("%.[Jj][Ss][Oo][Nn]$", "")
			if #name == 0 or #name > 64 or not name:match("^[%w_%-]+$") then
				return nil, "File name: use 1-64 Latin letters, digits, _ or -"
			end
			return name
		end
		local function fileApis()
			local api = {}
			for _, name in ipairs({"writefile", "readfile", "isfile", "isfolder", "makefolder"}) do
				api[name] = getApi(name)
				if type(api[name]) ~= "function" then return nil, "File API unavailable: " .. name .. "; use config codes instead" end
			end
			return api
		end
		share:AddButton({Name = "Copy config ID", Callback = function()
			local code, err = self:ExportConfig()
			if not code then feedback(err); return end
			codeBox:Set(code, true)
			local copied = false
			for _, name in ipairs({"setclipboard", "toclipboard", "CopyToClipboard"}) do
				local copy = getApi(name)
				if type(copy) == "function" then
					local ok, result = pcall(copy, code)
					if ok and result ~= false then copied = true; break end
				end
			end
			if copied then
				feedback("Config ID copied (" .. #code .. " characters)")
			else
				pcall(function()
					codeBox.textbox:CaptureFocus()
					codeBox.textbox.CursorPosition, codeBox.textbox.SelectionStart = #code + 1, 1
				end)
				feedback("Clipboard unavailable; code is in the field. Select all and copy manually.")
			end
		end})
		share:AddButton({Name = "Apply config ID / JSON", Callback = function()
			local ok, message = self:ImportConfig(textOf(codeBox))
			feedback((ok and "Applied: " or "Import: ") .. message)
		end})
		share:AddButton({Name = "Export current to JSON file", Callback = function()
			local name, err = fileName()
			if not name then feedback(err); return end
			local api; api, err = fileApis()
			if not api then feedback(err); return end
			local code, json; code, err, json = self:ExportConfig()
			if not code then feedback(err); return end
			local dir = Folder .. "/exports"
			local path = dir .. "/" .. name .. ".json"
			local ok, result = pcall(function()
				if not api.isfolder(Folder) then api.makefolder(Folder) end
				if not api.isfolder(dir) then api.makefolder(dir) end
				-- Never silently replace a shared or user-authored file.
				local base, suffix = path, 1
				while api.isfile(path) do
					if suffix > 1000 then error("Too many export files with this name") end
					path = base:gsub("%.json$", "_" .. suffix .. ".json")
					suffix += 1
				end
				api.writefile(path, json)
				if api.readfile(path) ~= json then error("Could not verify the exported file") end
			end)
			if ok then
				fileBox:Set(path:match("([^/]+)%.json$"), true)
				feedback("Saved in executor workspace: " .. path)
			else feedback("Export failed: " .. tostring(result):sub(1, 160)) end
		end})
		share:AddButton({Name = "Import JSON file", Callback = function()
			local name, err = fileName()
			if not name then feedback(err); return end
			local api; api, err = fileApis()
			if not api then feedback(err); return end
			local path = Folder .. "/exports/" .. name .. ".json"
			local ok, text = pcall(function()
				if not api.isfile(path) then error("File not found: " .. path) end
				return api.readfile(path)
			end)
			if not ok then feedback("Import failed: " .. tostring(text):sub(1, 160)); return end
			local applied, message = self:ImportConfig(text)
			feedback((applied and "Applied file: " or "Import: ") .. message)
		end})
		share:AddButton({Name = "Save pasted code as preset", Callback = function()
			local data, err = ConfigTransfer.decode(textOf(codeBox))
			if not data then feedback(err); return end
			local name = CleanName(textOf(nameBox))
			if name == "" then feedback("Enter a Config name on the left first"); return end
			if not FsReady() then feedback("File API unavailable; use Apply instead"); return end
			local ok, result = pcall(function()
				EnsureDirs()
				if isfile(ConfigPath(name)) then error("Preset already exists; choose a new name") end
				writefile(ConfigPath(name), HttpService:JSONEncode(data))
			end)
			if ok then RefreshList(name); feedback("Saved preset: " .. name .. "; press Load to apply")
			else feedback("Save failed: " .. tostring(result):sub(1, 160)) end
		end})
		share:AddLabel({Name = "Files: executor workspace / BysterFX/exports"})
		share:AddLabel({Name = "A code contains settings, not scripts or assets."})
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

Env.FlixLibrary = Library

return Library
end)()
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Pathfinding = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Me = Players.LocalPlayer
local Env = (getgenv and getgenv()) or _G
if Env.OhioMiku and Env.OhioMiku.Unload then Env.OhioMiku.Unload() end
local Alive, Connections, Visuals, Prompts = true, {}, {}, {}
local Focused = true -- WindowFocusReleased/WindowFocused track subsequent changes.
local Settings = { Silent = false, Aim = false, Visible = true, Team = false, Radius = 140,
    Distance = 1500, Lead = 0, Head = true, Farm = false, FarmDistance = 180,
    FarmBank = true, FarmCash = true, FarmItems = false, Fullbright = false, Fov = 70,
    ObjectESP = false, ObjectDistance = 1200, Travel = "Underground", FlySpeed = 18, FlyDepth = 18,
    ShowAimFov = true, FarmATM = false, RetryDelay = 60,
    ItemFilter = "All items", SelectedItems = {}, AutoHeal = false,
    Speedhack = false, WalkSpeed = 32, ManualFly = false, ManualFlySpeed = 40 }
local Healing = false
local ModuleCleanup = {}
local function loadGameModule(name)
    local devv = ReplicatedStorage:FindFirstChild("devv")
    if not devv then error("devv unavailable") end
    return require(devv).load(name)
end
local Counters = { Attempts = 0, Started = os.clock(), Errors = 0 }
local InitialLighting = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, FogEnd = Lighting.FogEnd }
local Cameras = setmetatable({}, { __mode = "k" })
local FovEnabled = false
local RouteToken, Held, Moving = 0, nil, nil
local EDown = false
local VirtualInput
pcall(function() VirtualInput = game:GetService("VirtualInputManager") end)
local function releaseE()
    if EDown then
        EDown = false
        pcall(function() VirtualInput:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
    end
end
local Target, TargetPlayer
local AimInputReady, AimCharacter, AimRoot = false, nil, nil
local HookState, TravelCleanup
local function connect(signal, fn)
    local c = signal:Connect(fn); table.insert(Connections, c); return c
end
local function character()
    local c = Me.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return c, h, r end
end
local function stopRoute()
    RouteToken += 1
    releaseE()
    if TravelCleanup then local cleanup = TravelCleanup; TravelCleanup = nil; cleanup() end
    if Held then pcall(function() Held:InputHoldEnd() end); Held = nil end
    if Moving and Moving.Parent and Moving.RootPart then
        pcall(function() Moving:MoveTo(Moving.RootPart.Position) end)
    end
    Moving = nil
end
local function restoreLighting()
    for k,v in pairs(InitialLighting) do Lighting[k] = v end
end
local OriginalUnload = Library.Unload
local function unload()
    if not Alive then return end
    Alive = false; Settings.Farm = false; stopRoute()
    if HookState then HookState.Active = false; HookState.Transform = nil end
    for _, cleanup in ipairs(ModuleCleanup) do pcall(cleanup) end
    for _, c in ipairs(Connections) do c:Disconnect() end
    for _,v in pairs(Visuals) do v:Destroy() end
    restoreLighting()
    for camera, fov in pairs(Cameras) do pcall(function() camera.FieldOfView = fov end) end
    if Env.OhioMiku and Env.OhioMiku.Unload == unload then Env.OhioMiku = nil end
    OriginalUnload(Library)
end
Library.Unload = function() unload() end
Env.OhioMiku = { Unload = unload, Settings = Settings }
local Window = Library:CreateWindow({ Title = "OHIO | BysterHub", Footer = "5651 | RightShift: menu | End: unload",
    ConfigFolder = "OhioMiku", Keybind = Enum.KeyCode.RightShift })
local HomePage = Window:AddHomeManager()
local Combat = Window:AddPage("Combat", "crosshair"):AddTab("Aim")
local Aim = Combat:AddSection("Targeting", "Left")
local Status = Combat:AddSection("Integration", "Right")
local IntegrationStatus = Status:AddLabel("Shot payload hook: not connected")
Status:AddLabel("Build evidence: 5651. Server validation is unknown.")
Status:AddLabel("No anticheat bypass verified or installed.")
local function toggle(section, title, key)
    return section:AddToggle({ Name = title, Default = Settings[key], Callback = function(v) Settings[key] = v end })
end
local function slider(section, title, key, min, max, step)
    return section:AddSlider({ Name = title, Default = Settings[key], Min = min, Max = max,
        Increment = step or 1, Callback = function(v) Settings[key] = v end })
end
-- Manual movement is independent of the automation's underground travel.
do
    local Tab = Window:AddPage("Movement", "navigation"):AddTab("Movement")
    local Ground = Tab:AddSection("Speedhack", "Left")
    local Air = Tab:AddSection("Fly", "Right")
    toggle(Ground, "Enable speedhack", "Speedhack")
    slider(Ground, "Walk speed / studs per sec", "WalkSpeed", 16, 150)
    toggle(Air, "Enable fly", "ManualFly")
    slider(Air, "Flight speed / studs per sec", "ManualFlySpeed", 5, 150)
    Air:AddLabel("WASD: move | Space: up | Ctrl: down")
    Air:AddLabel("Manual movement pauses during farm.")
    Ground:AddLabel("Anticheat bypass: not verified or installed.")

    local speedHumanoid, savedSpeed, appliedSpeed
    local flightRoot, flightHumanoid, savedAutoRotate
    local attachment, velocity, orientation
    local function restoreSpeed()
        if speedHumanoid and speedHumanoid.Parent then
            -- Do not overwrite a newer speed set by the game.
            if speedHumanoid.WalkSpeed == appliedSpeed then
                speedHumanoid.WalkSpeed = savedSpeed
            end
        end
        speedHumanoid, savedSpeed, appliedSpeed = nil, nil, nil
    end
    local function stopFlight()
        if velocity then velocity:Destroy(); velocity = nil end
        if orientation then orientation:Destroy(); orientation = nil end
        if attachment then attachment:Destroy(); attachment = nil end
        if flightHumanoid and flightHumanoid.Parent then
            flightHumanoid.AutoRotate = savedAutoRotate
        end
        if flightRoot and flightRoot.Parent then
            flightRoot.AssemblyLinearVelocity = Vector3.zero
            flightRoot.AssemblyAngularVelocity = Vector3.zero
        end
        flightRoot, flightHumanoid, savedAutoRotate = nil, nil, nil
    end
    table.insert(ModuleCleanup, function()
        stopFlight()
        restoreSpeed()
    end)
    connect(Me.CharacterRemoving, function()
        stopFlight()
        restoreSpeed()
    end)
    local function pressed(key)
        return UIS:IsKeyDown(key) and 1 or 0
    end
    connect(RunService.PreSimulation, function()
        if not Alive then return end
        local _, humanoid, root = character()
        local available = humanoid and root and not root.Anchored
            and not humanoid.Sit and not Settings.Farm
        local camera = workspace.CurrentCamera
        local flying = available and Settings.ManualFly and camera ~= nil
        if available and Settings.Speedhack and not flying then
            if speedHumanoid ~= humanoid then
                restoreSpeed()
                speedHumanoid, savedSpeed = humanoid, humanoid.WalkSpeed
            elseif appliedSpeed and humanoid.WalkSpeed ~= appliedSpeed then
                savedSpeed = humanoid.WalkSpeed
            end
            appliedSpeed = Settings.WalkSpeed
            humanoid.WalkSpeed = appliedSpeed
        else
            restoreSpeed()
        end
        if not flying then
            if flightRoot then stopFlight() end
            return
        end
        if flightRoot ~= root then
            stopFlight()
            flightRoot, flightHumanoid = root, humanoid
            savedAutoRotate = humanoid.AutoRotate
            attachment = Instance.new("Attachment")
            attachment.Name = "OhioManualFlightAttachment"
            attachment.Parent = root
            velocity = Instance.new("LinearVelocity")
            velocity.Attachment0 = attachment
            velocity.RelativeTo = Enum.ActuatorRelativeTo.World
            velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
            velocity.ForceLimitsEnabled = false
            velocity.VectorVelocity = Vector3.zero
            velocity.Parent = root
            orientation = Instance.new("AlignOrientation")
            orientation.Attachment0 = attachment
            orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
            orientation.MaxTorque = 1e7
            orientation.MaxAngularVelocity = 50
            orientation.Responsiveness = 25
            orientation.CFrame = root.CFrame.Rotation
            orientation.Parent = root
        end
        humanoid.AutoRotate = false
        local direction = Vector3.zero
        if Focused and not UIS:GetFocusedTextBox() then
            direction = camera.CFrame.LookVector * (pressed(Enum.KeyCode.W) - pressed(Enum.KeyCode.S))
                + camera.CFrame.RightVector * (pressed(Enum.KeyCode.D) - pressed(Enum.KeyCode.A))
                + Vector3.yAxis * (pressed(Enum.KeyCode.Space) - pressed(Enum.KeyCode.LeftControl))
        end
        if direction.Magnitude > 1 then direction = direction.Unit end
        velocity.VectorVelocity = direction * Settings.ManualFlySpeed
        local forward = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
        if forward.Magnitude > 0.001 then
            orientation.CFrame = CFrame.lookAt(Vector3.zero, forward.Unit)
        end
    end)
end
local attachAim
Aim:AddToggle({ Name = "Silent aim (build 5651)", Default = false, Callback = function(v)
    Settings.Silent = v
    if v then Settings.Aim = false end
    if v and attachAim then attachAim() end
end })
Settings.Aim = false
Aim:AddLabel("Silent aim only: camera lock disabled")
toggle(Aim, "Show aim FOV", "ShowAimFov")
toggle(Aim, "Line of sight", "Visible")
toggle(Aim, "Exclude same team", "Team")
toggle(Aim, "Target head (otherwise root)", "Head")
slider(Aim, "Target radius / pixels", "Radius", 20, 600)
slider(Aim, "Target distance / studs", "Distance", 50, 3000)
slider(Aim, "Velocity lead / seconds", "Lead", 0, 0.5, 0.01)
local AimOverlay = Instance.new("ScreenGui")
AimOverlay.Name = "OhioAimFov"; AimOverlay.IgnoreGuiInset = true; AimOverlay.ResetOnSpawn = false
AimOverlay.Parent = Me:WaitForChild("PlayerGui")
Visuals.AimOverlay = AimOverlay
local AimCircle = Instance.new("Frame")
AimCircle.AnchorPoint = Vector2.new(0.5, 0.5); AimCircle.Position = UDim2.fromScale(0.5, 0.5)
AimCircle.BackgroundTransparency = 1; AimCircle.Visible = false; AimCircle.Parent = AimOverlay
local AimCorner = Instance.new("UICorner"); AimCorner.CornerRadius = UDim.new(1, 0); AimCorner.Parent = AimCircle
local AimStroke = Instance.new("UIStroke"); AimStroke.Color = Color3.fromRGB(180, 140, 255)
AimStroke.Thickness = 1; AimStroke.Parent = AimCircle
local function pickTarget()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local center = camera.ViewportSize / 2
    local best, part, player = Settings.Radius, nil, nil
    for _, p in ipairs(Players:GetPlayers()) do
        if p == Me or (Settings.Team and Me.Team ~= nil and p.Team == Me.Team) then continue end
        local c = p.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        local t = c and c:FindFirstChild(Settings.Head and "Head" or "HumanoidRootPart")
        if not h or h.Health <= 0 or not t or not t:IsA("BasePart") then continue end
        if (t.Position - camera.CFrame.Position).Magnitude > Settings.Distance then continue end
        local point, onScreen = camera:WorldToViewportPoint(t.Position)
        if not onScreen then continue end
        local d = (Vector2.new(point.X, point.Y) - center).Magnitude
        if d >= best then continue end
        if Settings.Visible then
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = { Me.Character or camera, camera }
            local hit = workspace:Raycast(camera.CFrame.Position, t.Position - camera.CFrame.Position, params)
            if hit and not hit.Instance:IsDescendantOf(c) then continue end
        end
        best, part, player = d, t, p
    end
    return part, player
end
local function attachShotAim()
    if HookState and HookState.ShotHook then HookState.Active = true; return end
    local ok, err = pcall(function()
        local signal = loadGameModule("Signal")
        local projectiles = loadGameModule("v3item").projectiles
        assert(type(signal.FireServer) == "function" and type(projectiles.newProjectileOfType) == "function", "Shot API unavailable")
        local state = {Active=true, ShotHook=true, Hits=0}
        local oldSend, oldNew = signal.FireServer, projectiles.newProjectileOfType
        local function redirect(frame)
            if not state.Active or not Alive or not Settings.Silent or not AimInputReady
                or not Target or not Target.Parent or typeof(frame) ~= "CFrame" then return frame end
            local point = Target.Position + Target.AssemblyLinearVelocity * Settings.Lead
            if (point-frame.Position).Magnitude < 0.001 then return frame end
            return CFrame.lookAt(frame.Position, point)
        end
        local send = function(name, ...)
            if name ~= "replicateProjectiles" then return oldSend(name, ...) end
            local args = table.pack(...)
            if type(args[2]) == "table" then
                local list = {}
                for i, entry in ipairs(args[2]) do
                    local copy = table.clone(entry)
                    copy[2] = redirect(entry[2]); list[i] = copy
                    if copy[2] ~= entry[2] then state.Hits += 1 end
                end
                args[2] = list
            end
            return oldSend(name, table.unpack(args, 1, args.n))
        end
        local newProjectile = function(kind, data, ...)
            if type(data) == "table" and data.isPlayerOwned and data.owner == Me then
                data = table.clone(data)
                data.cframe = redirect(data.cframe)
                data.visualCFrame = redirect(data.visualCFrame)
            end
            return oldNew(kind, data, ...)
        end
        signal.FireServer, projectiles.newProjectileOfType = send, newProjectile
        table.insert(ModuleCleanup, function()
            state.Active = false
            if signal.FireServer == send then signal.FireServer = oldSend end
            if projectiles.newProjectileOfType == newProjectile then projectiles.newProjectileOfType = oldNew end
        end)
        local legacy = Env.OhioMikuRayHook
        if legacy then legacy.Active = false; legacy.Transform = nil end
        HookState = state
    end)
    IntegrationStatus:Set(ok and "Shot payload + local projectile hooks connected" or ("Shot hook failed: " .. tostring(err)))
end
local legacyAttachAim = function()
    if game.PlaceVersion ~= 5651 then IntegrationStatus:Set("Unsupported build: " .. tostring(game.PlaceVersion)); return end
    local hook, method, caller, closure = getApi("hookmetamethod"), getApi("getnamecallmethod"),
        getApi("getcallingscript"), getApi("newcclosure")
    if not hook or not method or not caller then
        IntegrationStatus:Set("Missing hookmetamethod / getnamecallmethod / getcallingscript"); return
    end
    local devv = ReplicatedStorage:FindFirstChild("devv")
    local shared = devv and devv:FindFirstChild("shared")
    local helpers = shared and shared:FindFirstChild("Helpers")
    local rayFolder = helpers and helpers:FindFirstChild("ray")
    local rayModule = rayFolder and rayFolder:FindFirstChild("Raycast")
    if not rayModule then IntegrationStatus:Set("devv.shared.Helpers.ray.Raycast unavailable"); return end
    local state = Env.OhioMikuRayHook
    if not state then
        state = { Active = false, Hits = 0 }
        local previous
        local callback = function(self, ...)
            if state.Active and state.Transform and self == workspace and method() == "Raycast" then
                local args = table.pack(...)
                local ok, direction = pcall(state.Transform, caller(), args[1], args[2], args[3])
                if ok and direction then
                    args[2] = direction; state.Hits += 1
                    return previous(self, table.unpack(args, 1, args.n))
                end
            end
            return previous(self, ...)
        end
        local ok, result = pcall(hook, game, "__namecall", closure and closure(callback) or callback)
        if not ok or type(result) ~= "function" then IntegrationStatus:Set("Hook failed: " .. tostring(result)); return end
        previous = result
        Env.OhioMikuRayHook = state
    end
    state.Transform = function(scriptCaller, origin, direction, params)
        if scriptCaller ~= rayModule or typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return end
        -- No Instance method calls here: a nested __namecall can replace the
        -- pending Raycast method before the hook forwards to its predecessor.
        if not Alive or not Focused or not Settings.Silent or not AimInputReady or not Target or not Target.Parent then return end
        -- SetAimPoint uses IgnoreWater, excludes Game.Local and the local character.
        -- Excluding the local character also separates it from other players' casts.
        if typeof(params) ~= "RaycastParams" or params.FilterType ~= Enum.RaycastFilterType.Exclude or not params.IgnoreWater then return end
        local excludesMe = false
        for _,v in ipairs(params.FilterDescendantsInstances) do if v == AimCharacter then excludesMe = true end end
        if not excludesMe then return end
        local camera = workspace.CurrentCamera
        local root = AimRoot
        if not camera or not root or not root.Parent or Me.Character ~= AimCharacter
            or math.min((origin-camera.CFrame.Position).Magnitude, (origin-root.Position).Magnitude) > 25 then return end
        local delta = Target.Position + Target.AssemblyLinearVelocity * Settings.Lead - origin
        if delta.Magnitude < 0.001 or direction.Magnitude < 0.001 then return end
        return delta.Unit * direction.Magnitude
    end
    state.Active = true; HookState = state
    IntegrationStatus:Set("Raycast hook installed; redirected casts: " .. state.Hits)
end
attachAim = attachShotAim
Status:AddButton({ Name = "Connect silent aim", Callback = attachAim })
local VisualPage = Window:AddPage("Visuals", "eye")
Window:AddEspManager(VisualPage)
local StudioPage = Window:AddPage("STUDIO FX", "sparkles")
local VisualTab = VisualPage:AddTab("World")
local World = VisualTab:AddSection("Display", "Left")
local Objects = VisualTab:AddSection("World objects", "Right")
toggle(Objects, "Cash / pickups / safes / ATMs", "ObjectESP")
slider(Objects, "Object ESP distance", "ObjectDistance", 50, 3000)
Objects:AddLabel("Shows loaded named models only. Streaming limits apply.")
toggle(World, "Fullbright", "Fullbright")
World:AddToggle({ Name = "Override camera FOV", Callback = function(v)
    FovEnabled = v
    if not v then for camera,fov in pairs(Cameras) do pcall(function() camera.FieldOfView = fov end) end end
end })
slider(World, "Camera FOV", "Fov", 30, 120)
World:AddButton({ Name = "Restore lighting", Callback = function() Settings.Fullbright = false; restoreLighting() end })
local FarmTab = Window:AddPage("Automation", "settings"):AddTab("Farm")
local Farm = FarmTab:AddSection("Nearby pickups", "Left")
local FarmInfo = FarmTab:AddSection("Status", "Right")
local FarmStatus = FarmInfo:AddLabel("Idle")
FarmInfo:AddLabel("Travel: Walk / Teleport / Underground. Uses loaded prompts.")
FarmInfo:AddLabel("Bank cash is collected automatically when bankCash > 0. Bank start contract is absent from the dump.")
local FarmToggle = Farm:AddToggle({ Name = "Auto farm nearby pickups", Callback = function(v)
    Settings.Farm = v; stopRoute()
end })
toggle(Farm, "Bank cash", "FarmBank")
toggle(Farm, "Cash bundles", "FarmCash")
toggle(Farm, "Item pickups", "FarmItems")
Farm:AddDropdown({Name = "Item filter", Options = {"All items", "Guns only", "Selected names"}, Default = Settings.ItemFilter,
    Callback = function(v) Settings.ItemFilter = type(v) == "table" and v[1] or v; stopRoute() end})
local ItemCatalog = {}
local function refreshItemCatalog()
    local ok, index = pcall(loadGameModule, "v3items")
    if ok and type(index.items) == "table" then
        for name, entry in pairs(index.items) do
            if type(name) == "string" and type(entry) == "table" then
                local data, kind = entry.data, entry.type
                if type(index.getItemData) == "function" then
                    local got, found, foundType = pcall(index.getItemData, name)
                    if got then data, kind = found, foundType end
                end
                ItemCatalog[name] = {data = data, type = kind}
            end
        end
    end
    local names = {}
    for name in pairs(ItemCatalog) do table.insert(names, name) end
    for _, obj in ipairs(workspace:GetDescendants()) do
        local name = obj:GetAttribute("itemName")
        if type(name) == "string" and not table.find(names, name) then table.insert(names, name) end
    end
    table.sort(names)
    return names
end
local ItemNames = refreshItemCatalog()
local ItemSelection = Farm:AddDropdown({Name = "Selected item names", Multi = true, Options = ItemNames, Default = {},
    Callback = function(values)
        local selected = {}
        if type(values) == "table" then
            for _, name in ipairs(values) do selected[name] = true end
        end
        Settings.SelectedItems = selected; stopRoute()
    end})
local HealSection = FarmTab:AddSection("Auto heal", "Right")
toggle(HealSection, "Auto heal below 30 HP", "AutoHeal")
local HealStatus = HealSection:AddLabel("Idle; continues to MaxHealth")
Farm:AddToggle({Name = "Break ATMs and collect cash", Default = Settings.FarmATM, Callback = function(v)
    Settings.FarmATM = v
    if v then Settings.FarmCash = true; Settings.Farm = true; FarmToggle:Set(true) end
    stopRoute()
end})
slider(Farm, "Failed pickup retry / seconds", "RetryDelay", 30, 600)
slider(Farm, "Search distance / studs", "FarmDistance", 10, 5000)
Farm:AddDropdown({ Name = "Travel mode", Options = { "Walk", "Teleport", "Underground" }, Default = Settings.Travel,
    Callback = function(v) Settings.Travel = type(v) == "table" and v[1] or v; stopRoute() end })
slider(Farm, "Underground speed / studs per sec", "FlySpeed", 3, 60)
slider(Farm, "Underground depth / studs", "FlyDepth", 8, 80)
local function trackPrompt(v) if v:IsA("ProximityPrompt") then Prompts[v] = true end end
for _,v in ipairs(workspace:GetDescendants()) do trackPrompt(v) end
connect(workspace.DescendantAdded, trackPrompt)
connect(workspace.DescendantRemoving, function(v) Prompts[v] = nil end)
local function promptPosition(p)
    local parent = p.Parent
    if not parent then return end
    if parent:IsA("Attachment") then return parent.WorldPosition end
    if parent:IsA("BasePart") then return parent.Position end
    if parent:IsA("Model") then return parent:GetPivot().Position end
end
local function eligible(p)
    if not p.Enabled or not p:IsDescendantOf(workspace) then return false end
    local bank = workspace:FindFirstChild("BankRobbery")
    if bank and p:IsDescendantOf(bank) then
        return Settings.FarmBank and (Me:GetAttribute("bankCash") or 0) > 0
    end
    local obj = p.Parent
    while obj and obj ~= workspace do
        if (Settings.FarmCash or Settings.FarmATM) and obj.Name == "CashBundle" then return true end
        if Settings.FarmItems and obj.Name == "ItemPickup" then
            if Settings.ItemFilter == "All items" then return true end
            local node, name = p.Parent, nil
            while node and node ~= obj do
                name = node:GetAttribute("itemName")
                if type(name) == "string" then break end
                node = node.Parent
            end
            if type(name) ~= "string" then return false end
            if Settings.ItemFilter == "Selected names" then return Settings.SelectedItems[name] == true end
            local entry = ItemCatalog[name]
            return entry ~= nil and entry.type == "Gun"
        end
        obj = obj.Parent
    end
    return false
end
local LastTry = setmetatable({}, { __mode = "k" })
local Failures = setmetatable({}, { __mode = "k" })
local BlockedAreas = {}
local waitUnderground, farmBank
local DangerUntil = 0
local function isBankPrompt(p)
    local bank = workspace:FindFirstChild("BankRobbery")
    return bank ~= nil and p:IsDescendantOf(bank)
end
local function failPickup(p, pos)
    local count = (Failures[p] or 0) + 1
    Failures[p] = count
    LastTry[p] = os.clock() + math.min(600, Settings.RetryDelay * 2 ^ math.min(count-1, 4))
    if pos then
        for _, area in ipairs(BlockedAreas) do
            if (area.pos-pos).Magnitude < 24 then
                area.count += 1
                if area.count >= 3 then area.untilAt = os.clock() + Settings.RetryDelay end
                return
            end
        end
        table.insert(BlockedAreas, {pos=pos, count=1, untilAt=0})
    end
end
local function areaBlocked(pos)
    for i = #BlockedAreas, 1, -1 do
        local area = BlockedAreas[i]
        if area.untilAt > 0 and os.clock() >= area.untilAt then table.remove(BlockedAreas, i)
        elseif area.untilAt > os.clock() and (area.pos-pos).Magnitude < 24 then return true end
    end
    return false
end
local function route(p, destination, token, travelOnly)
    local c, h, r = character()
    if not c then return end
    if not travelOnly and isBankPrompt(p) then return farmBank(p, token) end
    local function valid()
        return Alive and Focused and Settings.Farm and not Healing and token == RouteToken and Me.Character == c
            and h.Health > 0 and p.Parent and (travelOnly or eligible(p)) and not UIS:GetFocusedTextBox()
    end
    local arrival = destination + Vector3.new(0, 1.5, 0)
    if Settings.Travel == "Teleport" or Settings.Travel == "Underground" then
        if not valid() then return end
        local departure, arrived = r.CFrame, false
        local oldAutoRotate = h.AutoRotate
        local collisions = {}
        local attachment = Instance.new("Attachment")
        attachment.Name = "OhioTravelAttachment"; attachment.Parent = r
        local velocity = Instance.new("LinearVelocity")
        velocity.Attachment0 = attachment
        velocity.RelativeTo = Enum.ActuatorRelativeTo.World
        velocity.MaxForce = math.huge; velocity.VectorVelocity = Vector3.zero; velocity.Parent = r
        h.AutoRotate = false
        local function noCollision(part)
            if part:IsA("BasePart") then
                if collisions[part] == nil then collisions[part] = part.CanCollide end
                part.CanCollide = false
            end
        end
        local physics = RunService.Stepped:Connect(function()
            if not valid() then return end
            for _,part in ipairs(c:GetDescendants()) do noCollision(part) end
        end)
        local cleaned = false
        local function cleanup()
            if cleaned then return end
            cleaned = true; physics:Disconnect(); velocity:Destroy(); attachment:Destroy()
            if h.Parent then h.AutoRotate = oldAutoRotate end
            if not arrived and r.Parent and Me.Character == c then r.CFrame = departure end
            for part, value in pairs(collisions) do if part.Parent then part.CanCollide = value end end
            if r.Parent then r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero end
        end
        TravelCleanup = cleanup
        for _,part in ipairs(c:GetDescendants()) do noCollision(part) end
        local function flyTo(goal)
            local started = os.clock()
            local deadline = started + (goal-r.Position).Magnitude / math.max(3, Settings.FlySpeed) * 3 + 10
            while valid() and not cleaned and os.clock() < deadline do
                local dt = RunService.Heartbeat:Wait()
                if not valid() or cleaned then return false end
                local delta = goal-r.Position
                if delta.Magnitude < 0.5 then return true end
                local step = math.min(delta.Magnitude, Settings.FlySpeed * math.min(dt, 0.1))
                r.CFrame = CFrame.new(r.Position + delta.Unit * step) * r.CFrame.Rotation
                r.AssemblyLinearVelocity = Vector3.zero
                r.AssemblyAngularVelocity = Vector3.zero
            end
            return false
        end
        local ok, result = pcall(function()
            if Settings.Travel == "Teleport" then
                r.CFrame = CFrame.new(arrival) * r.CFrame.Rotation
                task.wait(0.25)
                return valid() and (r.Position-arrival).Magnitude < 8
            end
            local level = math.min(r.Position.Y, arrival.Y) - Settings.FlyDepth
            if level <= workspace.FallenPartsDestroyHeight + 12 then return false end
            return flyTo(Vector3.new(r.Position.X, level, r.Position.Z))
                and flyTo(Vector3.new(arrival.X, level, arrival.Z)) and flyTo(arrival)
        end)
        arrived = ok and result == true
        cleanup()
        if TravelCleanup == cleanup then TravelCleanup = nil end
        if not ok then error(result) end
        if not result then return end
    else
    local path = Pathfinding:CreatePath({ AgentCanJump = true, WaypointSpacing = 5 })
    path:ComputeAsync(r.Position, destination)
    if not valid() or path.Status ~= Enum.PathStatus.Success then return end
    Moving = h
    for _, w in ipairs(path:GetWaypoints()) do
        if not valid() then return end
        if (r.Position - destination).Magnitude <= (travelOnly and 3 or math.max(1, p.MaxActivationDistance * 0.7)) then break end
        if w.Action == Enum.PathWaypointAction.Jump then h.Jump = true end
        h:MoveTo(w.Position)
        local deadline = os.clock() + 5
        repeat task.wait(0.1) until not valid() or (r.Position-w.Position).Magnitude < 3 or os.clock() >= deadline
        if not valid() or os.clock() >= deadline then return end
    end
    end
    if travelOnly then return valid() and (r.Position-arrival).Magnitude < 8 end
    local pos = promptPosition(p)
    if not valid() or not pos or (pos-r.Position).Magnitude > p.MaxActivationDistance then return end
    if p.HoldDuration > 15 then return end
    if p.RequiresLineOfSight then
        local params = RaycastParams.new(); params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { c }
        local hit = workspace:Raycast(r.Position, pos-r.Position, params)
        local owner = p:FindFirstAncestorOfClass("Model") or p.Parent
        if hit and hit.Instance ~= owner and not hit.Instance:IsDescendantOf(owner) then return end
    end
    local deadline = os.clock() + math.max(2, p.HoldDuration+0.5)
    while valid() and os.clock() < deadline do
        local position = promptPosition(p)
        if not position or (position-r.Position).Magnitude > p.MaxActivationDistance then break end
        local sent = VirtualInput and pcall(function()
            EDown = true
            VirtualInput:SendKeyEvent(true, Enum.KeyCode.E, false, game)
        end)
        if not sent then
            releaseE()
            Held = p; p:InputHoldBegin()
        end
        -- Non-zero hold prompts must complete their hold before the next tap.
        local heldUntil = os.clock() + math.max(0.04, p.HoldDuration+0.05)
        repeat task.wait(0.02) until not valid() or os.clock() >= heldUntil
        -- A cancelled coroutine must not release input belonging to a new route.
        if token ~= RouteToken then return end
        releaseE()
        if Held == p then p:InputHoldEnd(); Held = nil end
        Counters.Attempts += 1
        task.wait(0.06)
    end
end
local IdleRoot
waitUnderground = function()
    local c, h, r = character()
    if not r or IdleRoot == r then return end
    stopRoute()
    local origin = r.CFrame
    local y = math.max(workspace.FallenPartsDestroyHeight + 20, r.Position.Y-Settings.FlyDepth)
    if y >= r.Position.Y then return end
    local collisions = {}
    local oldRotate = h.AutoRotate
    local attachment = Instance.new("Attachment"); attachment.Parent = r
    local velocity = Instance.new("LinearVelocity")
    velocity.Attachment0 = attachment; velocity.RelativeTo = Enum.ActuatorRelativeTo.World
    velocity.MaxForce = math.huge; velocity.VectorVelocity = Vector3.zero; velocity.Parent = r
    h.AutoRotate = false
    local hold = CFrame.new(r.Position.X, y, r.Position.Z) * origin.Rotation
    IdleRoot = r
    -- Move immediately; do not wait for the next physics callback after damage.
    for _, part in ipairs(c:GetDescendants()) do
        if part:IsA("BasePart") then collisions[part] = part.CanCollide; part.CanCollide = false end
    end
    r.CFrame = hold; r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero
    local connection = RunService.Stepped:Connect(function()
        if not r.Parent or Me.Character ~= c then return end
        for _, part in ipairs(c:GetDescendants()) do
            if part:IsA("BasePart") then
                if collisions[part] == nil then collisions[part] = part.CanCollide end
                part.CanCollide = false
            end
        end
        r.CFrame = hold; r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero
    end)
    TravelCleanup = function()
        connection:Disconnect(); velocity:Destroy(); attachment:Destroy(); IdleRoot = nil
        if h.Parent then h.AutoRotate = oldRotate end
        if r.Parent and Me.Character == c then r.CFrame = origin; r.AssemblyLinearVelocity = Vector3.zero end
        for part, value in pairs(collisions) do if part.Parent then part.CanCollide = value end end
    end
end
local function bankOccupied(position)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= Me then
            local c = player.Character
            local root = c and c:FindFirstChild("HumanoidRootPart")
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 and (root.Position-position).Magnitude <= 65 then return true end
        end
    end
    return false
end
farmBank = function(p, token)
    local c, h, r = character()
    local position = promptPosition(p)
    if not c or not position then return false end
    local signal = loadGameModule("Signal")
    local origin = r.CFrame
    local surface = CFrame.new(position+Vector3.new(0, 1.5, 0)) * origin.Rotation
    local level = math.max(workspace.FallenPartsDestroyHeight+20, position.Y-Settings.FlyDepth)
    if level >= position.Y then return false end
    local below = CFrame.new(position.X, level, position.Z) * origin.Rotation
    local collisions, cleaned = {}, false
    local oldRotate = h.AutoRotate
    local attachment = Instance.new("Attachment"); attachment.Parent = r
    local velocity = Instance.new("LinearVelocity")
    velocity.Attachment0 = attachment; velocity.RelativeTo = Enum.ActuatorRelativeTo.World
    velocity.MaxForce = math.huge; velocity.VectorVelocity = Vector3.zero; velocity.Parent = r
    local hold = below
    local function valid()
        return not cleaned and Alive and Focused and Settings.Farm and not Healing and Settings.FarmBank
            and token == RouteToken and Me.Character == c and r.Parent and h.Health > 0
            and p.Parent and p.Enabled and not UIS:GetFocusedTextBox() and os.clock() >= DangerUntil
    end
    local function move(frame)
        hold = frame; r.CFrame = frame
        r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero
    end
    local physics = RunService.Stepped:Connect(function()
        if not valid() then return end
        for _, part in ipairs(c:GetDescendants()) do
            if part:IsA("BasePart") then
                if collisions[part] == nil then collisions[part] = part.CanCollide end
                part.CanCollide = false
            end
        end
        move(hold)
    end)
    local function cleanup()
        if cleaned then return end
        cleaned = true; physics:Disconnect(); velocity:Destroy(); attachment:Destroy()
        if h.Parent then h.AutoRotate = oldRotate end
        if r.Parent and Me.Character == c then
            r.CFrame = origin; r.AssemblyLinearVelocity = Vector3.zero; r.AssemblyAngularVelocity = Vector3.zero
        end
        for part, value in pairs(collisions) do if part.Parent then part.CanCollide = value end end
    end
    TravelCleanup = cleanup
    h.AutoRotate = false
    for _, part in ipairs(c:GetDescendants()) do
        if part:IsA("BasePart") then collisions[part] = part.CanCollide; part.CanCollide = false end
    end
    move(below)
    local previous, progressAt, nextCollect = Me:GetAttribute("bankCash") or 0, os.clock(), 0
    local ok, err = pcall(function()
        while valid() and previous > 0 and os.clock()-progressAt < 10 do
            local occupied = bankOccupied(position)
            FarmStatus:Set(occupied and "Bank: 1s collection / underground cover" or "Bank: collecting")
            move(surface)
            local exposureEnd = os.clock()+1
            repeat
                if not valid() then break end
                if bankOccupied(position) then occupied = true end
                local currentPosition = promptPosition(p)
                if not currentPosition or (currentPosition-r.Position).Magnitude > p.MaxActivationDistance then break end
                if os.clock() >= nextCollect then
                    signal.FireServer("steaӏBankCash")
                    nextCollect = os.clock()+0.6; Counters.Attempts += 1
                end
                task.wait(0.05)
                local current = Me:GetAttribute("bankCash") or 0
                if current < previous then progressAt = os.clock() end
                previous = current
            until not valid() or previous <= 0 or os.clock() >= exposureEnd
            if not valid() then break end
            if occupied or previous <= 0 then
                move(below)
                local coverEnd = os.clock()+1
                repeat task.wait(0.05) until not valid() or os.clock() >= coverEnd
            end
        end
    end)
    -- Damage handling owns the new shelter after it cancels this token.
    if token == RouteToken then
        cleanup()
        if TravelCleanup == cleanup then TravelCleanup = nil end
        LastTry[p] = os.clock() + (os.clock()-progressAt < 2 and 0.6 or 10)
        waitUnderground()
    end
    if not ok then error(err) end
    return previous <= 0
end
local HealRequested = false
local function requestHeal()
    local _, h = character()
    if Settings.AutoHeal and h and h.Health < 30 then HealRequested = true; stopRoute() end
end
local function healingValue(item)
    if item.isStashed or item.type ~= "Consumable" or item.consumableType ~= "Food" then return nil end
    local effects = item.statusEffects
    if type(effects) ~= "table" then return nil end
    local instant = tonumber(effects.instantHealth) or 0
    local regen = type(effects.healthRegen) == "table" and tonumber(effects.healthRegen.amount) or 0
    regen = regen or 0
    if instant < 0 or regen < 0 or (tonumber(effects.instantHealthPercent) or 0) < 0 then return nil end
    local ammo = item.ammoManager and item.ammoManager.ammo
    if type(ammo) ~= "number" or ammo <= 0 then return nil end
    if instant <= 0 and regen <= 0 then return nil end
    return instant, regen
end
local function runHeal()
    local c, h = character()
    if not c then return end
    local inventory = loadGameModule("v3item").inventory
    local food = ReplicatedStorage.devv.client.Objects.v3item.bin.Consumable.modules.controller.modules.itemFuncs:FindFirstChild("Food")
    assert(food, "Food handler unavailable")
    local useFood = require(food)
    local oldItem, oldKey = inventory.getEquippedItem()
    local previousChoice
    local blocked = {}
    local function valid()
        return Alive and Settings.AutoHeal and Focused and Me.Character == c and h.Health > 0
            and h.Health < h.MaxHealth and not UIS:GetFocusedTextBox()
    end
    while valid() do
        local key, chosen, score = nil, nil, -math.huge
        for id, item in pairs(inventory.items) do
            local instant, regen = healingValue(item)
            if instant and not blocked[id] then
                local value = math.min(h.MaxHealth-h.Health, instant) * 100 + regen
                if value > score then key, chosen, score = id, item, value end
            end
        end
        if not chosen then HealStatus:Set("No usable healing items"); break end
        previousChoice = chosen
        HealStatus:Set("Healing: " .. tostring(chosen.name))
        inventory.setEquipped(key)
        local equipUntil = os.clock()+2
        repeat
            if inventory.getEquippedItem() == chosen and chosen.controller and chosen.controller.item == chosen then break end
            task.wait()
        until not valid() or os.clock() >= equipUntil
        if not valid() then break end
        local controller = chosen.controller
        if inventory.getEquippedItem() ~= chosen or not controller or controller.item ~= chosen or controller.ignoreStep then
            blocked[key] = true; continue
        end
        local healthBefore, ammoBefore = h.Health, chosen.ammoManager.ammo
        useFood(controller)
        local confirmation = os.clock()+2
        repeat task.wait(0.05) until not valid() or h.Health ~= healthBefore or os.clock() >= confirmation
        local consumed = inventory.items[key] ~= chosen or not chosen.ammoManager or chosen.ammoManager.ammo < ammoBefore
        if h.Health == healthBefore then
            -- Local ammo consumption alone does not confirm server healing.
            -- Give regeneration time to arrive before trying another item.
            if consumed then
                local regenUntil = os.clock()+3
                repeat task.wait(0.1) until not valid() or h.Health ~= healthBefore or os.clock() >= regenUntil
            end
            if h.Health == healthBefore then HealStatus:Set("No server healing confirmed; paused"); break end
        end
    end
    if Alive and Me.Character == c and oldKey and inventory.items[oldKey] == oldItem
        and (inventory.getEquippedItem() == previousChoice or inventory.getEquippedItem() == nil) then
        inventory.setEquipped(oldKey)
    end
    if h.Health >= h.MaxHealth then HealStatus:Set("Full health") end
end
task.spawn(function()
    while Alive do
        task.wait(0.05)
        if not Healing and not HealRequested then
            local _, h = character()
            if Settings.AutoHeal and h and h.Health < 30 then HealRequested = true end
        end
        if HealRequested and not Healing and Focused and not UIS:GetFocusedTextBox() then
            HealRequested = false; Healing = true; stopRoute()
            local ok, err = pcall(runHeal)
            Healing = false
            if not ok then HealStatus:Set("Heal error: " .. tostring(err)); warn("[Ohio heal]", err) end
            -- Bound retries when the server rejects use or inventory is empty.
            task.wait(2)
        end
    end
end)
local function watchHealth(c)
    task.spawn(function()
        local h = c:FindFirstChildOfClass("Humanoid") or c:WaitForChild("Humanoid", 10)
        if not h or not Alive or Me.Character ~= c then return end
        local previous = h.Health
        connect(h.HealthChanged, function(health)
            local hurt = health < previous
            previous = health
            requestHeal()
            if hurt and health > 0 and Alive and Settings.Farm and Me.Character == c then
                DangerUntil = os.clock()+4
                stopRoute()
                if not Healing and not HealRequested then waitUnderground() end
                FarmStatus:Set("Damage: underground cover for 4 seconds")
            end
        end)
    end)
end
if Me.Character then watchHealth(Me.Character) end
connect(Me.CharacterAdded, watchHealth)
local function farmATM(token)
    local state, items, signal = loadGameModule("state"), loadGameModule("v3item"), loadGameModule("Signal")
    local inventory = items.inventory
    assert(inventory and type(inventory.items) == "table", "ATM: v3item.inventory unavailable")
    local _, _, root = character()
    if not root then return false end
    local chosen, best = nil, Settings.FarmDistance
    local candidates = {}
    for _, prop in pairs(state.worldPropsByGUID or {}) do candidates[prop] = true end
    for _, prop in pairs(state.worldProps or {}) do candidates[prop] = true end
    local atmFolder = workspace:FindFirstChild("ATMs")
    if atmFolder then
        for _, model in ipairs(atmFolder:GetChildren()) do
            if model:IsA("Model") and model:GetAttribute("atmId") ~= nil then
                candidates[{model=model, subtype="atm", localATM=true}] = true
            end
        end
    end
    for prop in pairs(candidates) do
        local model = prop.model
        if model and model.Parent and (prop.subtype == "atm" or tostring(prop.name):lower() == "atm"
            or model.Name:lower():find("atm", 1, true))
            and not model:GetAttribute("isDestroyed")
            and (LastTry[model] or 0) <= os.clock() then
            local health = model:GetAttribute("health") or (prop.properties and prop.properties.health) or prop.health
            local distance = (model:GetPivot().Position-root.Position).Magnitude
            if (not health or health > 0) and distance < best then chosen, best = prop, distance end
        end
    end
    if not chosen then return false, "ATM: no intact loaded target in range" end
    stopRoute(); token = RouteToken
    local model = chosen.model
    local fistsKey, weaponKey
    for key, item in pairs(inventory.items) do
        if not item.isStashed then
            if item.name == "Fists" then fistsKey = key
            elseif item.meleeType and item.meleeType ~= "instrument" and item.meleeType ~= "decorative" then weaponKey = key end
        end
    end
    local key = weaponKey or fistsKey
    if not key then FarmStatus:Set("ATM: no usable melee item / Fists in inventory"); LastTry[model] = os.clock()+60; return true end
    inventory.setEquipped(key)
    local settle = os.clock()+2
    repeat task.wait(0.1) until not Alive or token ~= RouteToken or inventory.getEquippedItem() == inventory.items[key] or os.clock() >= settle
    if not Alive or not Settings.Farm or token ~= RouteToken then return true end
    local item = inventory.getEquippedItem()
    if item ~= inventory.items[key] then LastTry[model] = os.clock()+60; return true end
    local pos = model:GetPivot().Position
    -- Approach the nearest bounding-box face, rather than the model centre.
    -- The latter can be inside the cabinet or beyond melee range.
    local box, size = model:GetBoundingBox()
    local localRoot = box:PointToObjectSpace(root.Position)
    local side = localRoot.Z >= 0 and 1 or -1
    local stand = box:PointToWorldSpace(Vector3.new(0, 0, side*(size.Z/2+2)))
    stand = Vector3.new(stand.X, box.Position.Y-size.Y/2+3, stand.Z)
    FarmStatus:Set("ATM: " .. tostring(item.name))
    if not route(model, stand-Vector3.new(0,1.5,0), token, true) then
        LastTry[model] = os.clock()+60; return true
    end
    local attackType = item.name == "Fists" and "meleepunch" or "meleeswing"
    local deadline, stagnant = os.clock()+35, os.clock()+10
    local lastHealth = model:GetAttribute("health") or (chosen.properties and chosen.properties.health) or chosen.health
    while Alive and Settings.Farm and Settings.FarmATM and not Healing and Focused and token == RouteToken
        and model.Parent and os.clock() < deadline and os.clock() < stagnant do
        local attackCharacter, _, r = character()
        if not r or UIS:GetFocusedTextBox() or inventory.getEquippedItem() ~= item then break end
        local health = model:GetAttribute("health") or (chosen.properties and chosen.properties.health) or chosen.health
        if health and health <= 0 then break end
        if health and health ~= lastHealth then lastHealth = health; stagnant = os.clock()+10 end
        local center = model:GetPivot().Position
        if (center-r.Position).Magnitude > 8 then break end
        local look = Vector3.new(center.X,r.Position.Y,center.Z)
        if (look-r.Position).Magnitude > 0.01 then r.CFrame = CFrame.lookAt(r.Position,look) end
        signal.FireServer("attackOfMeleeSwing", attackType)
        if items.melee and items.melee.onMeleeSwing then items.melee.onMeleeSwing(Me, attackType) end
        task.wait(0.35)
        if not Alive or not Settings.Farm or not Settings.FarmATM or token ~= RouteToken or not Focused
            or not model.Parent or Me.Character ~= attackCharacter or UIS:GetFocusedTextBox()
            or inventory.getEquippedItem() ~= item then break end
        if items.melee and type(items.melee.meleeHitreg) == "function" then
            -- zoneHitreg handles Workspace.ATMs locally, reducing health by 8;
            -- the game's ATM health listener reports setATMHealth itself.
            items.melee.meleeHitreg(item, attackType)
        else
            local guid = model:GetAttribute("guid") or chosen.guid
            if not guid then FarmStatus:Set("ATM: meleeHitreg module unavailable"); break end
            signal.FireServer("attackMeleeHit", "prop", {guid=guid, meleeType=attackType})
        end
        task.wait(0.65)
    end
    LastTry[model] = os.clock()+Settings.RetryDelay
    if token == RouteToken then stopRoute() end
    return true
end
-- Build 5651: StickyHandler.Throw -> throwSticky/hitSticky; ClientBankRobbery -> steaӏBankCash.
local BankSection = FarmTab:AddSection("Auto rob bank", "Left")
local BankStatus = BankSection:AddLabel("Off; requires C4 in inventory")
local bankRetry = 0
Settings.AutoRobBank = false
BankSection:AddToggle({Name="Auto rob bank", Default=false, Callback=function(value)
    Settings.AutoRobBank=value
    if value then Settings.FarmBank=true; FarmToggle:Set(true) end
    stopRoute()
    bankRetry=0
    BankStatus:Set(value and "Waiting for bank" or "Off")
end})
local function robBank()
    local c,h,r=character()
    if not c then return end
    local token=RouteToken
    local function valid()
        return Alive and Settings.AutoRobBank and Settings.Farm and Focused and not Healing
            and token==RouteToken and Me.Character==c and h.Health>0 and not UIS:GetFocusedTextBox()
    end
    if not valid() then return end
    if (Me:GetAttribute("bankCash") or 0)>0 then return end
    local inventory=loadGameModule("v3item").inventory
    local selected,key
    for id,item in pairs(inventory.items) do
        if item.isC4 and item.ammoManager and item.ammoManager.ammo>0 then selected,key=item,id;break end
    end
    if not selected then BankStatus:Set("No loaded C4 with ammo in inventory");return end
    -- The snapshots were captured after a robbery, with the door removed.
    -- Probe the actual vault opening instead of targeting decorative BankWalls.
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={c}
    local opening=Vector3.new(1123.4,13.5,-354)
    local hit=workspace:Raycast(opening-Vector3.new(0,0,8),Vector3.new(0,0,16),params)
    if not hit or not hit.Instance:IsA("BasePart") or not hit.Instance.CanCollide
        or hit.Instance.Transparency>=1 then
        BankStatus:Set("Vault door absent / open / not streamed");return
    end
    local door=hit.Instance
    local origin,oldItem,oldKey=r.CFrame,inventory.getEquippedItem()
    local collisions={}
    local holding,cleaned=nil,false
    local attachment=Instance.new("Attachment");attachment.Parent=r
    local velocity=Instance.new("LinearVelocity")
    velocity.Attachment0=attachment;velocity.RelativeTo=Enum.ActuatorRelativeTo.World
    velocity.MaxForce=math.huge;velocity.VectorVelocity=Vector3.zero;velocity.Parent=r
    local oldRotate=h.AutoRotate;h.AutoRotate=false
    local function move(frame)
        holding=frame;r.CFrame=frame
        r.AssemblyLinearVelocity=Vector3.zero;r.AssemblyAngularVelocity=Vector3.zero
    end
    local physics=RunService.Stepped:Connect(function()
        if cleaned or not valid() then return end
        for _,part in ipairs(c:GetDescendants()) do
            if part:IsA("BasePart") then
                if collisions[part]==nil then collisions[part]=part.CanCollide end
                part.CanCollide=false
            end
        end
        if holding then move(holding) end
    end)
    local function cleanup()
        if cleaned then return end
        cleaned=true;physics:Disconnect();velocity:Destroy();attachment:Destroy()
        if h.Parent then h.AutoRotate=oldRotate end
        for part,value in pairs(collisions) do if part.Parent then part.CanCollide=value end end
        if r.Parent and Me.Character==c then
            r.CFrame=origin;r.AssemblyLinearVelocity=Vector3.zero;r.AssemblyAngularVelocity=Vector3.zero
        end
        if oldKey and inventory.items[oldKey]==oldItem and inventory.getEquippedItem()==selected then
            pcall(inventory.setEquipped,oldKey)
        end
    end
    TravelCleanup=cleanup
    local ok,err=pcall(function()
        BankStatus:Set("Teleporting to vault door")
        local stand=hit.Position+hit.Normal*4
        move(CFrame.lookAt(stand,hit.Position))
        inventory.setEquipped(key)
        local deadline=os.clock()+3
        repeat task.wait(.1) until not valid() or inventory.getEquippedItem()==selected or os.clock()>deadline
        if not valid() or inventory.getEquippedItem()~=selected then return end
        local hand=c:FindFirstChild("RightHand")
        if not hand then BankStatus:Set("RightHand not available");return end
        local collection=game:GetService("CollectionService")
        local existing={}
        for _,charge in ipairs(collection:GetTagged("C4")) do existing[charge]=true end
        local target=hit.Position-hit.Normal*.1
        local delta=target-hand.Position
        if delta.Magnitude<.01 then return end
        BankStatus:Set("Placing C4; waiting for attachment")
        if not selected.ammoManager:UseAmmo(1) then BankStatus:Set("C4 ammo rejected");return end
        loadGameModule("StickyHandler").Throw(Me,selected.name,selected.guid,delta.Unit*35,target)
        local attached=false
        deadline=os.clock()+8
        repeat
            task.wait(.1)
            for _,charge in ipairs(collection:GetTagged("C4")) do
                local part=charge:IsA("BasePart") and charge or charge:FindFirstChildWhichIsA("BasePart",true)
                if not existing[charge] and part and (part.Position-hit.Position).Magnitude<8 then attached=true;break end
            end
        until not valid() or attached or os.clock()>deadline
        if not valid() then return end
        if not attached then BankStatus:Set("C4 attachment not confirmed; retry delayed");return end
        local y=math.max(workspace.FallenPartsDestroyHeight+20,stand.Y-math.max(40,Settings.FlyDepth))
        if y>=stand.Y-20 then BankStatus:Set("Not enough underground clearance");return end
        BankStatus:Set("Underground; detonating C4")
        move(CFrame.new(stand.X,y,stand.Z))
        task.wait(.3)
        if not valid() then return end
        loadGameModule("Signal").FireServer("detonateC4")
        deadline=os.clock()+30
        repeat task.wait(.2) until not valid() or (Me:GetAttribute("bankCash") or 0)>0 or os.clock()>deadline
        if not valid() then return end
        BankStatus:Set((Me:GetAttribute("bankCash") or 0)>0 and "Vault opened; collecting cash" or "No bank cash confirmed after detonation")
    end)
    cleanup()
    if TravelCleanup==cleanup then TravelCleanup=nil end
    if not ok then error(err) end
end
local function tickAutoRobBank()
    if not Settings.AutoRobBank or os.clock()<bankRetry or (Me:GetAttribute("bankCash") or 0)>0 then return false end
    bankRetry=os.clock()+35
    stopRoute()
    local ok,err=pcall(robBank)
    if not ok then BankStatus:Set("Bank error: "..tostring(err));warn("[Ohio bank]",err) end
    return true
end

task.spawn(function()
    while Alive do
        task.wait(0.5)
        if not Alive then break end
        local _,_,r = character()
        if Healing or HealRequested or not Focused or not Settings.Farm or not r or UIS:GetFocusedTextBox() then continue end
        if os.clock() < DangerUntil then
            waitUnderground()
            continue
        end
        if tickAutoRobBank() then continue end
        local best, chosen, destination = Settings.FarmDistance, nil, nil
        local bankChosen = false
        for p in pairs(Prompts) do
            if not eligible(p) or os.clock() < (LastTry[p] or 0) then continue end
            local pos = promptPosition(p)
            local bank = isBankPrompt(p)
            if pos and (bank or not areaBlocked(pos)) then
                local distance = (pos-r.Position).Magnitude
                if (bank and not bankChosen) or (bank == bankChosen and distance < best) then
                    best, chosen, destination, bankChosen = distance, p, pos, bank
                end
            end
        end
        if chosen then
            stopRoute()
            LastTry[chosen] = os.clock()+5
            FarmStatus:Set(tostring(Settings.Travel) .. ": " .. chosen:GetFullName())
            local token = RouteToken
            local bankBefore = bankChosen and (Me:GetAttribute("bankCash") or 0) or nil
            local ok,err = pcall(route, chosen, destination, token)
            if not ok then Counters.Errors += 1; warn("[Ohio farm]", err) end
            local confirmUntil = os.clock()+1.5
            while Alive and Settings.Farm and token == RouteToken and chosen.Parent and chosen.Enabled
                and os.clock() < confirmUntil do task.wait(0.1) end
            if token == RouteToken then
                if bankChosen then
                    local remaining = Me:GetAttribute("bankCash") or 0
                    LastTry[chosen] = os.clock() + (remaining < bankBefore and 0.6 or 10)
                    Failures[chosen] = nil
                elseif chosen.Parent and chosen.Enabled then failPickup(chosen, destination)
                else Failures[chosen] = nil end
            end
            if token == RouteToken then stopRoute() end
        else
            local worked = false
            local atmMessage
            if Settings.FarmATM then
                local ok, result, message = pcall(farmATM, RouteToken)
                worked = ok and result
                atmMessage = message
                if not ok then
                    Counters.Errors += 1; warn("[Ohio ATM]", result); stopRoute()
                    atmMessage = "ATM error: " .. tostring(result)
                end
            end
            if not worked then
                -- A bank prompt may be on a brief retry delay; stay at the bank.
                if Settings.FarmBank and (Me:GetAttribute("bankCash") or 0) > 0 then
                    FarmStatus:Set("Bank cash remains; waiting for bank interaction retry")
                else
                    waitUnderground()
                    FarmStatus:Set(atmMessage or "Waiting underground for cash / eligible targets (loaded range)")
                end
            end
        end
    end
end)
connect(Me.CharacterRemoving, function() stopRoute(); Target,TargetPlayer = nil,nil end)
connect(UIS.WindowFocusReleased, function() Focused = false; stopRoute(); Target,TargetPlayer = nil,nil end)
connect(UIS.WindowFocused, function() Focused = true end)
connect(UIS.TextBoxFocused, stopRoute)
local ObjectNames = { CashBundle = true, ItemPickup = true, ATM = true, CashRegister = true,
    SmallSafe = true, MediumSafe = true, LargeSafe = true, JewelSafe = true, GoldJewelSafe = true,
    SmallChest = true, LargeChest = true, BankCash = true }
local ObjectCandidates = {}
local function trackObject(v)
    if v:IsA("Model") and ObjectNames[v.Name] then ObjectCandidates[v] = true end
end
for _,v in ipairs(workspace:GetDescendants()) do trackObject(v) end
connect(workspace.DescendantAdded, trackObject)
local function removeObject(v)
    ObjectCandidates[v] = nil
    if Visuals[v] then Visuals[v]:Destroy(); Visuals[v] = nil end
end
connect(workspace.DescendantRemoving, removeObject)
local OverlayRoot = Instance.new("Folder")
OverlayRoot.Name = "OhioWorldMarkers"
OverlayRoot.Parent = Library.Gui
local function updateObjectESP()
    local camera = workspace.CurrentCamera
    local visibleCount = 0
    for obj in pairs(ObjectCandidates) do
        local anchor = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        local distance = camera and anchor and (camera.CFrame.Position-anchor.Position).Magnitude
        local show = Settings.ObjectESP and obj.Parent and distance and distance <= Settings.ObjectDistance
        if show then
            visibleCount += 1
            show = visibleCount <= 120
        end
        local marker = Visuals[obj]
        if show and not marker then
            marker = Instance.new("BillboardGui")
            marker.Name = "ObjectMarker"; marker.AlwaysOnTop = true
            marker.Size = UDim2.fromOffset(200, 35); marker.StudsOffsetWorldSpace = Vector3.new(0,3,0)
            local text = Instance.new("TextLabel")
            text.Name = "Caption"; text.Size = UDim2.fromScale(1,1); text.BackgroundTransparency = 1
            text.TextColor3 = Color3.fromRGB(255,213,100); text.TextStrokeTransparency = 0.3
            text.Font = Enum.Font.GothamSemibold; text.TextSize = 12; text.Parent = marker
            marker.Parent = OverlayRoot; Visuals[obj] = marker
        end
        if marker then
            marker.Enabled = show == true
            if show then
                marker.Adornee = anchor
                marker.Caption.Text = obj.Name .. " | " .. math.floor(distance) .. " studs"
            end
        end
    end
end
local ToolsTab = HomePage:AddTab("Session")
local Tools = ToolsTab:AddSection("Session", "Left")
local SessionLabel = Tools:AddLabel("Loading session stats")
Tools:AddButton({ Name = "Copy coordinates", Callback = function()
    local _,_,r = character(); if r and type(setclipboard) == "function" then setclipboard(tostring(r.Position)) end
end })
Tools:AddButton({ Name = "Export runtime status", Callback = function()
    local data = { placeId = game.PlaceId, version = game.PlaceVersion, attempts = Counters.Attempts,
        errors = Counters.Errors, aimConnected = HookState ~= nil and HookState.Active, anticheatBypass = false,
        redirectedCasts = HookState and HookState.Hits or 0, travel = Settings.Travel,
        bankCash = Me:GetAttribute("bankCash"), elapsed = os.clock()-Counters.Started }
    local text = HttpService:JSONEncode(data)
    if type(writefile) == "function" then writefile("OhioMiku_status.json", text)
    elseif type(setclipboard) == "function" then setclipboard(text) else print(text) end
end })
Tools:AddButton({ Name = "Unload and restore", Callback = unload })
Window:AddConfigManager(Window:AddPage("Configs", "settings"))
-- FOV runs before stretch (+1) and the shared ESP projection (+2).
local CameraBind = "OhioMikuCamera"
RunService:BindToRenderStep(CameraBind, Enum.RenderPriority.Last.Value, function()
    if not Alive then return end
    local camera = workspace.CurrentCamera
    if camera and FovEnabled then
        if Cameras[camera] == nil then Cameras[camera] = camera.FieldOfView end
        camera.FieldOfView = Settings.Fov
    end
end)
table.insert(ModuleCleanup, function() RunService:UnbindFromRenderStep(CameraBind) end)
local accumulator = 0
local brightWas = false
connect(RunService.RenderStepped, function(dt)
    if not Alive then return end
    AimInputReady = Focused and UIS:GetFocusedTextBox() == nil
    local aimCharacter, _, aimRoot = character()
    AimCharacter, AimRoot = aimCharacter, aimRoot
    AimCircle.Visible = Settings.ShowAimFov and (Settings.Silent or Settings.Aim)
    AimCircle.Size = UDim2.fromOffset(Settings.Radius*2, Settings.Radius*2)
    if AimInputReady and (Settings.Silent or Settings.Aim) then
        Target,TargetPlayer = pickTarget()
    else Target,TargetPlayer = nil,nil end
    accumulator += dt
    if accumulator < 0.5 then return end
    accumulator = 0
    if HookState then IntegrationStatus:Set("Shot hook active | redirected payload entries: " .. HookState.Hits) end
    updateObjectESP()
    if Settings.Fullbright then
        Lighting.Brightness = 2; Lighting.ClockTime = 14
        Lighting.Ambient = Color3.fromRGB(160,160,160); Lighting.OutdoorAmbient = Lighting.Ambient; Lighting.FogEnd = 100000
    elseif brightWas then restoreLighting() end
    brightWas = Settings.Fullbright
    local stats = Me:FindFirstChild("stats")
    local money = stats and stats:FindFirstChild("Money")
    SessionLabel:Set("Money: " .. tostring(money and money.Value or "unknown") .. " | Attempts: " .. Counters.Attempts
        .. " | Target: " .. (TargetPlayer and TargetPlayer.Name or "none"))
end)
connect(UIS.InputBegan, function(input, processed)
    if not processed and input.KeyCode == Enum.KeyCode.End then unload() end
end)
print("[OhioMiku] Loaded. RightShift: menu; End: unload. Connect silent aim manually in Combat.")

do
local Workspace, GENV = workspace, Env
local InsertService = game:GetService("InsertService")
local Config = {cameraStretch = {on=false, factor=1.33}}
local cameraStretch = (function()
    local SLOT, BEFORE, AFTER = "SCP43", "SCP43_CleanBeforeInput", "SCP43_Draw"
    local api = {Strength = 1, TargetAspect = 4 / 3}
    local running, active, pending, physicsConnection = false, nil, nil, nil
    local savedFrame, refreshUi = {}, nil

    local function refresh()
        if refreshUi then refreshUi() end
    end

    local function scaleBasis(cf, sx, sy, sz)
        local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
        return CFrame.new(x, y, z,
            a * sx, b * sy, c * sz,
            d * sx, e * sy, f * sz,
            g * sx, h * sy, i * sz)
    end

    local function isRigid(cf)
        local r, u, b = cf.RightVector, cf.UpVector, -cf.LookVector
        return math.abs(r.Magnitude - 1) < .0001
            and math.abs(u.Magnitude - 1) < .0001
            and math.abs(b.Magnitude - 1) < .0001
            and math.abs(r:Dot(u)) < .0001
            and math.abs(r:Dot(b)) < .0001
            and math.abs(u:Dot(b)) < .0001
    end

    local function restoreFrame()
        local saved = pending
        pending = nil
        if not saved or not saved.camera.Parent then return end
        local current = saved.camera.CFrame
        local same = (current.Position - saved.drawn.Position).Magnitude < .001
            and (current.RightVector - saved.drawn.RightVector).Magnitude < .0001
            and (current.UpVector - saved.drawn.UpVector).Magnitude < .0001
            and (current.LookVector - saved.drawn.LookVector).Magnitude < .0001
        if same then
            saved.camera.CFrame = saved.clean
        elseif not isRigid(current) then
            saved.camera.CFrame = current:Orthonormalize()
        end
    end

    local function restoreSettings()
        restoreFrame()
        if active and active.oldStretch ~= nil then
            pcall(function() active.camera.ViewStretch = active.oldStretch end)
        end
        active = nil
    end

    function api.Stop()
        if not running then Config.cameraStretch.on = false; refresh(); return end
        running = false
        Config.cameraStretch.on = false
        RunService:UnbindFromRenderStep(BEFORE)
        RunService:UnbindFromRenderStep(AFTER)
        if physicsConnection then physicsConnection:Disconnect(); physicsConnection = nil end
        restoreSettings()
        if GENV[SLOT] == api then GENV[SLOT] = nil end
        refresh()
    end

    local function prepare(camera)
        local context = {camera = camera}
        active = context
        local clean = camera.CFrame
        if not isRigid(clean) then
            error("Camera already has distortion. Rejoin and run only one stretch script.")
        end
        local native = pcall(function()
            context.oldStretch = camera.ViewStretch
            camera.ViewStretch = 1
        end)
        local center = clean.Position + clean.LookVector * 64
        local right, up = center + clean.RightVector * 4, center + clean.UpVector * 4
        local function measure()
            local p = camera:WorldToViewportPoint(center)
            local x = camera:WorldToViewportPoint(right)
            local y = camera:WorldToViewportPoint(up)
            return math.abs(x.X - p.X), math.abs(y.Y - p.Y)
        end
        local width, height = measure()
        if width < .001 or height < .001 then error("Camera projection is not ready.") end
        local candidates = {}
        if native then
            candidates[#candidates + 1] = {
                name = "native ViewStretch", apply = function(factor) camera.ViewStretch = factor end,
            }
            candidates[#candidates + 1] = {
                name = "native inverse ViewStretch", apply = function(factor) camera.ViewStretch = 1 / factor end,
            }
        end
        candidates[#candidates + 1] = {
            name = "matrix YZ", matrix = true,
            apply = function(factor, base) return scaleBasis(base, 1, 1 / factor, 1 / factor) end,
        }
        candidates[#candidates + 1] = {
            name = "matrix X", matrix = true,
            apply = function(factor, base) return scaleBasis(base, 1 / factor, 1, 1) end,
        }
        for _, candidate in ipairs(candidates) do
            local ok, horizontal, vertical = pcall(function()
                if candidate.matrix then camera.CFrame = candidate.apply(1.25, clean)
                else candidate.apply(1.25) end
                local w, h = measure()
                return w / width, h / height
            end)
            camera.CFrame = clean
            if native then camera.ViewStretch = 1 end
            if ok and math.abs(horizontal - 1.25) < .04 and math.abs(vertical - 1) < .04 then
                context.mode = candidate
                api.Mode = candidate.name
                api.Error = nil
                print("[SCP43] Projection check passed: " .. candidate.name)
                refresh()
                return context
            end
        end
        error("No tested method produced horizontal stretch. Nothing was enabled.")
    end

    local function roundFactor(value)
        value = tonumber(value)
        if not value or value ~= value or value == math.huge or value == -math.huge then return nil end
        return math.floor(math.clamp(value, 1, 3) * 100 + .5) / 100
    end

    function api.GetFactor()
        local value = roundFactor(Config.cameraStretch.factor)
        if value then return value end
        local camera = Workspace.CurrentCamera
        local size = camera and camera.ViewportSize
        if not size or size.X <= 1 or size.Y <= 1 then return 1 end
        local target = math.max(tonumber(api.TargetAspect) or (4 / 3), .1)
        local strength = tonumber(api.Strength) or 1
        return roundFactor((size.X / size.Y) / target * strength) or 1
    end

    function api.SetFactor(value)
        if type(value) == "string" then value = value:gsub(",", ".") end
        value = roundFactor(value)
        if not value then refresh(); return false end
        -- Explicit factor rather than multiplying by the aspect ratio: every
        -- slider step from 1.00 to 3.00 changes the actual stretch, with no cap plateau.
        Config.cameraStretch.factor = value
        api.Factor = value
        refresh()
        return true
    end

    function api.Preset43()
        api.Strength, api.TargetAspect = 1, 4 / 3
        Config.cameraStretch.factor = nil
        api.SetFactor(api.GetFactor())
    end

    local function draw()
        restoreFrame()
        local camera = Workspace.CurrentCamera
        if not camera then restoreSettings(); return end
        if active and active.camera ~= camera then restoreSettings() end
        local size = camera.ViewportSize
        if size.X <= 1 or size.Y <= 1 then return end
        if not active or active.camera ~= camera then
            restoreSettings()
            prepare(camera)
        end
        local factor = api.GetFactor()
        api.Factor = factor
        local mode = active.mode
        if mode.matrix then
            if math.abs(factor - 1) < .0001 then return end
            local clean = camera.CFrame
            savedFrame.camera, savedFrame.clean, savedFrame.drawn = camera, clean, clean
            pending = savedFrame
            camera.CFrame = mode.apply(factor, clean)
            savedFrame.drawn = camera.CFrame
        else
            if active.lastFactor ~= factor or camera.ViewStretch ~= active.lastStretch then
                mode.apply(factor)
                active.lastFactor = factor
                active.lastStretch = camera.ViewStretch
            end
        end
    end

    local function guarded(callback)
        return function()
            if not running then return end
            local ok, message = pcall(callback)
            if not ok then
                api.Error = tostring(message)
                api.Stop()
                warn("[SCP43] Stopped: " .. api.Error)
            end
        end
    end

    function api.Start()
        if running then return true end
        local previous = GENV[SLOT]
        if type(previous) == "table" and previous ~= api and type(previous.Stop) == "function" then
            local ok, message = pcall(previous.Stop)
            if not ok then api.Error = tostring(message); refresh(); return false end
        end
        api.Error, api.Mode = nil, nil
        running, Config.cameraStretch.on = true, true
        GENV[SLOT] = api
        local ok, message = pcall(function()
            physicsConnection = RunService.PreAnimation:Connect(guarded(restoreFrame))
            RunService:BindToRenderStep(BEFORE, Enum.RenderPriority.First.Value - 1, guarded(restoreFrame))
            RunService:BindToRenderStep(AFTER, Enum.RenderPriority.Last.Value + 1, guarded(draw))
        end)
        if not ok then
            api.Error = tostring(message)
            api.Stop()
            return false
        end
        refresh()
        return true
    end


return api
end)()
local buildBysterCompact = function()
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
local SKIN_DIR = "BysterFX"
local SKIN_FILE = "BysterFX/skins.json"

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
    local directVisible = true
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
        part.Name = "BysterAcc_" .. tostring(kindName or "Item")
        pcall(function() part:SetAttribute("BysterKind", tostring(kindName or "")) end)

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
        weld.Name = "BysterSkinWeld"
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
            if d:IsA("Decal") and d.Name ~= "BysterFace" and d.Transparency < 1 then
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
            newDecal.Name = "BysterFace"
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
                    copy.Name = "BysterBody_" .. name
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
        model.Name = "BysterBody_" .. name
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
            weld.Name = "BysterBodyWeld"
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
        if not char or not char.Parent then return end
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
            if obj:IsA("Accessory") and not obj:GetAttribute("BysterDirect") then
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
                        pcall(function() attached:SetAttribute("BysterDirect", id) end)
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
                        kindName = acc:GetAttribute("BysterKind")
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
renderDescription = function(candidate, pushHistory)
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
        if renderDescription(previous, false) then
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

local startupSaved = readSaved()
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

    local RENDER_STEP = "BysterSkinsCompactAppearance"
    local uiRoot = nil
    local uiConns = {}
    local started = false
    local renderBound = false
    local lifeConns = {}
    local lastOwnHairSync = 0
    local lastDirectSync = 0
    local directResyncing = false

    local CO_PANEL = Color3.fromRGB(15, 16, 20)
    local CO_CARD = Color3.fromRGB(32, 35, 44)
    local CO_CARD_HOVER = Color3.fromRGB(42, 51, 72)
    local CO_CARD_IMG = Color3.fromRGB(18, 20, 27)
    local CO_TEXT = Color3.fromRGB(235, 238, 247)
    local CO_MUTED = Color3.fromRGB(140, 148, 170)
    local CO_ACCENT = Color3.fromRGB(42, 84, 200)
    local CO_ACCENT_LIGHT = Color3.fromRGB(138, 177, 255)
    local CO_GREEN = Color3.fromRGB(36, 106, 93)
    local CO_RED = Color3.fromRGB(236, 96, 108)

    local function new(class, props, parent)
        local inst = Instance.new(class)
        if props then
            for k, v in pairs(props) do
                inst[k] = v
            end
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
        local node = uiRoot
        if not node or not node.Parent then return false end
        while node do
            if node:IsA("GuiObject") and not node.Visible then return false end
            if node:IsA("ScreenGui") and not node.Enabled then return false end
            node = node.Parent
        end
        return true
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
            Name = "BysterCompact",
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
            if renderDescription(Description:Clone(), false) then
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
    }
end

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
local VisualTab = VisualPage:AddTab("Miku world")
local CameraSection = VisualTab:AddSection("Camera stretch", "Left")
local StretchStatus = CameraSection:AddLabel("Off")
CameraSection:AddToggle({Name="Camera stretch", Callback=function(value)
    if value then
        local ok = cameraStretch.Start()
        StretchStatus:Set(ok and "Enabled; projection checked on render" or tostring(cameraStretch.Error))
    else cameraStretch.Stop(); StretchStatus:Set("Off") end
end})
CameraSection:AddSlider({Name="Stretch factor", Min=1, Max=3, Increment=0.01, Default=1.33,
    Callback=function(v) cameraStretch.SetFactor(v) end})
CameraSection:AddButton({Name="4:3 preset", Callback=cameraStretch.Preset43})
table.insert(ModuleCleanup, cameraStretch.Stop)

local WorldSection=VisualTab:AddSection("World post FX", "Left")
local SkySection=VisualTab:AddSection("Sky / fog", "Right")
local world={Enabled=false, Brightness=-.025,Contrast=.12,Saturation=-.18,TintStrength=.78,
    Tint=Color3.fromRGB(190,230,140),Bloom=true,BloomIntensity=.45,BloomSpread=22,BloomThreshold=1.05,
    Softness=.35,AmbientOn=false,Ambient=Color3.fromRGB(125,145,100),Outdoor=Color3.fromRGB(125,145,100),
    Fog=false,FogColor=Color3.fromRGB(160,205,100),FogStart=40,FogEnd=500,NoFog=false,Clock=14,ClockOn=false}
local originals={}
for _,key in ipairs({"Ambient","OutdoorAmbient","FogStart","FogEnd","FogColor","ClockTime"}) do originals[key]=Lighting[key] end
local cc=Instance.new("ColorCorrectionEffect"); cc.Name="OhioWorldColor"; cc.Enabled=false; cc.Parent=Lighting
local bloom=Instance.new("BloomEffect"); bloom.Name="OhioWorldBloom"; bloom.Enabled=false; bloom.Parent=Lighting
local blur=Instance.new("BlurEffect"); blur.Name="OhioWorldBlur"; blur.Enabled=false; blur.Parent=Lighting
local function wt(section,name,key)
    section:AddToggle({Name=name,Default=world[key],Callback=function(v) world[key]=v end})
end
local function ws(section,name,key,min,max,step)
    section:AddSlider({Name=name,Default=world[key],Min=min,Max=max,Increment=step or .01,Callback=function(v) world[key]=v end})
end
wt(WorldSection,"World effects","Enabled")
ws(WorldSection,"Brightness","Brightness",-1,1)
ws(WorldSection,"Contrast","Contrast",-1,1)
ws(WorldSection,"Saturation","Saturation",-1,1)
ws(WorldSection,"Tint strength","TintStrength",0,1)
WorldSection:AddColorPicker({Name="Tint",Default=world.Tint,Callback=function(v) world.Tint=v end})
wt(WorldSection,"Bloom","Bloom")
ws(WorldSection,"Bloom intensity","BloomIntensity",0,1)
ws(WorldSection,"Bloom spread","BloomSpread",0,100,1)
ws(WorldSection,"Bloom threshold","BloomThreshold",0,2)
ws(WorldSection,"Softness","Softness",0,1)
wt(WorldSection,"Ambient override","AmbientOn")
WorldSection:AddColorPicker({Name="Ambient",Default=world.Ambient,Callback=function(v) world.Ambient=v;world.Outdoor=v end})
wt(SkySection,"Fog override","Fog")
wt(SkySection,"No fog","NoFog")
ws(SkySection,"Fog start","FogStart",0,2000,1)
ws(SkySection,"Fog end","FogEnd",1,10000,1)
SkySection:AddColorPicker({Name="Fog color",Default=world.FogColor,Callback=function(v) world.FogColor=v end})
wt(SkySection,"Time override","ClockOn")
ws(SkySection,"Clock time","Clock",0,24,.1)
local applied={}
local skyOriginals, localSky = {}, nil
local selectedSky = "Original"
local skyNames = {"Original"}
for _, palette in ipairs(NEBULA_PALETTES) do table.insert(skyNames, palette.name) end
SkySection:AddDropdown({Name="Sky palette", Options=skyNames, Default="Original", Callback=function(v)
    selectedSky=type(v)=="table" and v[1] or v
end})
local function restoreSky()
    if localSky then localSky:Destroy(); localSky=nil end
    for sky, properties in pairs(skyOriginals) do
        if sky.Parent then for key,value in pairs(properties) do sky[key]=value end end
    end
    table.clear(skyOriginals)
end
local function override(key,value)
    if value~=nil then applied[key]=true; Lighting[key]=value
    elseif applied[key] then Lighting[key]=originals[key];applied[key]=nil end
end
connect(RunService.Heartbeat,function()
    if selectedSky == "Original" then restoreSky()
    else
        local palette
        for _, entry in ipairs(NEBULA_PALETTES) do if entry.name==selectedSky then palette=entry;break end end
        if palette then
            local skies={}
            for _,child in ipairs(Lighting:GetChildren()) do if child:IsA("Sky") then table.insert(skies,child) end end
            if #skies==0 then localSky=Instance.new("Sky");localSky.Parent=Lighting;table.insert(skies,localSky) end
            for _,sky in ipairs(skies) do
                if not skyOriginals[sky] then
                    local saved={}
                    for key in pairs(palette.faces) do saved[key]=sky[key] end
                    skyOriginals[sky]=saved
                end
                for key,value in pairs(palette.faces) do sky[key]=value end
            end
        end
    end
    cc.Enabled=world.Enabled; bloom.Enabled=world.Enabled and world.Bloom
    blur.Enabled=world.Enabled and world.Softness>0
    cc.Brightness=world.Brightness;cc.Contrast=world.Contrast;cc.Saturation=world.Saturation
    cc.TintColor=Color3.new(1,1,1):Lerp(world.Tint,world.TintStrength)
    bloom.Intensity=world.BloomIntensity;bloom.Size=world.BloomSpread;bloom.Threshold=world.BloomThreshold
    blur.Size=world.Softness*6
    override("Ambient",world.Enabled and world.AmbientOn and world.Ambient or nil)
    override("OutdoorAmbient",world.Enabled and world.AmbientOn and world.Outdoor or nil)
    override("FogStart",world.NoFog and 100000 or (world.Fog and world.FogStart or nil))
    override("FogEnd",world.NoFog and 100001 or (world.Fog and math.max(world.FogStart+1,world.FogEnd) or nil))
    override("FogColor",world.Fog and world.FogColor or nil)
    override("ClockTime",world.ClockOn and world.Clock or nil)
end)
table.insert(ModuleCleanup,function()
    restoreSky()
    cc:Destroy();bloom:Destroy();blur:Destroy()
    for key in pairs(applied) do Lighting[key]=originals[key] end
end)

do
local LP, UserInputService = Me, UIS
local clock, clamp, lerp = os.clock, math.clamp, function(a,b,t) return a+(b-a)*t end
local pi, sin, cos, abs, floor, min, max = math.pi, math.sin, math.cos, math.abs, math.floor, math.min, math.max
local diag = {}
local DEFAULT_CHAMS_COLOR = Color3.fromRGB(110,235,230)
local owner, registry = {}, {}
registry.BysterPlatformOwner = owner
local visualCache = {white=Color3.new(1,1,1)}
function visualCache.changed(state,...)
    local nextValues=table.pack(...)
    local changed=state.n~=nextValues.n
    for i=1,nextValues.n do if state[i]~=nextValues[i] then changed=true end;state[i]=nextValues[i] end
    state.n=nextValues.n
    return changed
end
function visualCache.rig()
    local c,h,r=character()
    return c,r,h
end
local function rnd() return HttpService:GenerateGUID(false) end
local function newScreenGui(order)
    local gui=Instance.new("ScreenGui")
    gui.Name="OhioStudioOverlay";gui.ResetOnSpawn=false;gui.IgnoreGuiInset=true;gui.DisplayOrder=order
    gui.Parent=Library.Gui.Parent
    return gui
end
local function singleSelectList(names,index,callback)
    return {names=names,index=index,callback=callback}
end
Config.jumpCircle={on=false,color=DEFAULT_CHAMS_COLOR,startRadius=.25,maxRadius=7.5,
    expandTime=.6,opacity=.95,glow=.65,thickness=6,shape="circle"}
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

local ENGINE = {weaponSkinTextures=weaponSkinTextures}
local bysterCompact = nil
local lockedExtras = (function()
local DANCES = {
    { name = "Floss Dance", id = "10714340543" },
    { name = "Break Dance", id = "10714003221" },
    { name = "Robot", id = "10714392151" },
    { name = "Dolphin Dance", id = "10714068222" },
    { name = "Samba", id = "10714386947" },
    { name = "Dorky Dance", id = "10714069471" },
    { name = "Shuffle", id = "10714371274" },
    { name = "Line Dance", id = "10714383856" },
    { name = "Baby Dance", id = "10713983178" },
    { name = "Cha Cha", id = "6862001787" },
    { name = "Zombie", id = "10714089137" },
    { name = "Bodybuilder", id = "10713990381" },
    { name = "Monkey", id = "10714388352" },
    { name = "Rock On", id = "10714403700" },
    { name = "Fancy Feet", id = "10714076981" },
    { name = "Dancin' Shoes", id = "10714063823" },
    { name = "Around Town", id = "10713981723" },
    { name = "Hype Dance", id = "10714369624" },
    { name = "Side to Side", id = "10714366910" },
    { name = "Hips Poppin'", id = "10714364213" },
    { name = "Old Town Road", id = "10714391240" },
    { name = "Classic 1A", id = "507771019", r6 = "182435998" },
    { name = "Classic 1B", id = "507771955", r6 = "182491037" },
    { name = "Classic 1C", id = "507772104", r6 = "182491065" },
    { name = "Classic 2A", id = "507776043", r6 = "182436842" },
    { name = "Classic 2B", id = "507776720", r6 = "182491248" },
    { name = "Classic 2C", id = "507776879", r6 = "182491277" },
    { name = "Classic 3A", id = "507777268", r6 = "182436935" },
    { name = "Classic 3B", id = "507777451", r6 = "182491368" },
    { name = "Classic 3C", id = "507777623", r6 = "182491423" },
}
local function buildModels()
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local LP = Players.LocalPlayer

local CROUCH_KEY = Enum.KeyCode.LeftControl
local MIKU_WEAPON_POSE = {
    gunVisualScale = 0.65, -- Authored third-person size; original Tool stays full-size.
    gripFraction = 0.40, gripFallback = 0.10,
    gripInset = Vector3.new(0, 0.010, 0.075),
    idleDrop = 0.88, idleForward = 0.18, idleOut = 0.025,
    aimForward = 0.70, aimUp = 0.10, aimSide = 0.32,
    supportOffset = Vector3.new(-0.055, -0.025, -0.060),
    aimRightBend = math.rad(24), aimLeftBend = math.rad(12), stanceYaw = math.rad(-16),
    headRoll = math.rad(-20), headPitch = math.rad(-7), headYaw = math.rad(-6),
    transitionRate = 15, geometryGap = 0.18,
    aimFrequency = 20, recoilFrequency = 25, pushFrequency = 19,
    recoilImpulse = Vector3.new(7.2, 0.35, -0.30), pushImpulse = Vector3.new(0.015, 0.24, 1.05),
    reloadDuration = 1.55, slideTravel = 0.055,
}
local OFFSET_Y = 0.4
local BASE_C0 = CFrame.new(0, OFFSET_Y, 0)

local MODELS = {
    { name = "Tung Tung Tung Sahur", mesh = "rbxassetid://82464974337955", texture = "rbxassetid://105445253181063", scale = 6.5 },
    { name = "Hatsune Miku", model = "rbxassetid://119461966878653", miku = true },
    { name = "Kasane Teto", model = "rbxassetid://120921221204468", humanoidMotion = true, assetYaw = 180, rigidHead = "teto" },
    { name = "Tralalero Tralala", mesh = "rbxassetid://128007457632934", texture = "rbxassetid://127060086314623", scale = 1.1 },
    { name = "Ballerina Cappuccina", mesh = "rbxassetid://129699286093240", texture = "rbxassetid://107330182309274", scale = 1.1 },
    { name = "Bombardiro Crocodilo", mesh = "rbxassetid://86877860662335", texture = "rbxassetid://103841085952379", scale = 1.1 },
    { name = "Brr Brr Patapim", mesh = "rbxassetid://72496129514970", texture = "rbxassetid://92487124823082", scale = 1.1 },
    { name = "Lirili Larila", mesh = "rbxassetid://71331745115494", texture = "rbxassetid://109655233450136", scale = 1.1 },
    { name = "Chimpanzini Bananini", mesh = "rbxassetid://75226613670484", texture = "rbxassetid://71737463653302", scale = 1.1 },
    { name = "Cappuccino Assassino", mesh = "rbxassetid://99896318556103", texture = "rbxassetid://94527971084696", scale = 1.1 },
    { name = "Sigma Moai", mesh = "rbxassetid://97304361763887", texture = "rbxassetid://131291895239084", scale = 1.1 },
    { name = "Chill Guy Dog", mesh = "rbxassetid://118467340390129", texture = "rbxassetid://86796129416434", scale = 1.1 },
    { name = "Sad Hamster", mesh = "rbxassetid://86104962636936", texture = "rbxassetid://125335069582062", scale = 1.1 },
    { name = "Oiia Spin Cat", mesh = "rbxassetid://95529309656570", texture = "rbxassetid://100297464838642", scale = 1.1 },
    { name = "Sus Nugget", mesh = "rbxassetid://76589638579352", texture = "rbxassetid://73569428029225", scale = 1.1 },
    { name = "Bread Cat", mesh = "rbxassetid://89380400907291", texture = "rbxassetid://138188378133391", scale = 1.1 },
    { name = "Robo Cat Mech", mesh = "rbxassetid://133518614422800", texture = "rbxassetid://129807263261469", scale = 1.1 },
    { name = "Ninja Axolotl", mesh = "rbxassetid://72427411012045", texture = "rbxassetid://72946531287408", scale = 1.1 },
    { name = "Agent Flamingo", mesh = "rbxassetid://98372103930035", texture = "rbxassetid://128890917964024", scale = 1.1 },
    { name = "Wizard Owl", mesh = "rbxassetid://119165899348942", texture = "rbxassetid://135173794045218", scale = 1.1 },
    { name = "Viking Walrus", mesh = "rbxassetid://101795518659532", texture = "rbxassetid://88006169633550", scale = 1.1 },
    { name = "DJ Penguin", mesh = "rbxassetid://97964164923044", texture = "rbxassetid://105564858731630", scale = 1.1 },
    { name = "Inferno Rooster", mesh = "rbxassetid://134804767125593", texture = "rbxassetid://74695334014501", scale = 1.1 },
    { name = "Samurai Kitsune", mesh = "rbxassetid://132317119234709", texture = "rbxassetid://123352963186109", scale = 1.1 },
    { name = "Cosmic Octopus", mesh = "rbxassetid://140698618575451", texture = "rbxassetid://80293888835898", scale = 1.1 },
    { name = "Cyber Gorilla", mesh = "rbxassetid://116235502411415", texture = "rbxassetid://138715834293208", scale = 1.1 },
    { name = "Imperial Dragon Shiba", mesh = "rbxassetid://120786471955690", texture = "rbxassetid://89379018694254", scale = 1.1 },
    { name = "Astral Seraph Cat", mesh = "rbxassetid://114095713682015", texture = "rbxassetid://109870701389420", scale = 1.1 },
    { name = "Chrono Star Dragon", mesh = "rbxassetid://116496202033788", texture = "rbxassetid://89322869182145", scale = 1.1 },
    { name = "Crying Banana Cat", mesh = "rbxassetid://136848560245062", texture = "rbxassetid://91573637187954", scale = 1.1 },
    { name = "Tactical Banana", mesh = "rbxassetid://119482864794604", texture = "rbxassetid://112719033134097", scale = 1.1 },
    { name = "Emperor Frog", mesh = "rbxassetid://78941626049218", texture = "rbxassetid://88901505795783", scale = 1.1 },
    { name = "Dapper Duck King", mesh = "rbxassetid://136530808725704", texture = "rbxassetid://76980413512743", scale = 1.1 },
    { name = "Royal Diamond Burger", mesh = "rbxassetid://121795369424399", texture = "rbxassetid://88503073601677", scale = 1.1 },
    { name = "Swole Shiba", mesh = "rbxassetid://133198734803963", texture = "rbxassetid://102889672786858", scale = 1.1 },
    { name = "Chonk Capybara", mesh = "rbxassetid://101452630029795", texture = "rbxassetid://124113979629822", scale = 1.1 },
    { name = "Rizz Pigeon", mesh = "rbxassetid://81637850221861", texture = "rbxassetid://109777740261730", scale = 1.1 },
    { name = "Turbo Snail", mesh = "rbxassetid://87231386845660", texture = "rbxassetid://116108816013698", scale = 1.1 },
    { name = "Sir Potato", mesh = "rbxassetid://90686633870496", texture = "rbxassetid://127355178261470", scale = 1.1 },
    { name = "Bongo Raccoon", mesh = "rbxassetid://102800670392998", texture = "rbxassetid://131797755482354", scale = 1.1 },
    -- Keep incomplete candidates visible so their actual rig can be dumped.
    { name = "Ayano Aishi", model = "rbxassetid://129495522982773", humanoidMotion = true, requireBoneRig = true, allowIncompleteRig = true, rigSchema = "ayano" },
    { name = "Akita Neru", model = "rbxassetid://78134355591174", humanoidMotion = true, requireBoneRig = true, allowIncompleteRig = true },
}

local currentIndex = 1
local function usesHumanoidMotion(def)
    return def ~= nil and (def.miku == true or def.humanoidMotion == true)
end
local modelScale = MODELS[currentIndex].scale
local REFERENCE_MESH = MODELS[1].mesh
local REFERENCE_SCALE = 6.5
local meshHeights = {}
local computedScales = {}
local manualScales = {}
local calibrating = false

local enabled = false
local model = nil
local renderConn = nil
local charAddedConn = nil
local toggleConn = nil
local savedCharacter = nil
local savedProps = {}
local charDescConn = nil
local hideScheduled = false
local lastHide = 0
local assetRuntime = nil
local modelRigReports = {}
for _, def in ipairs(MODELS) do
    if def.requireBoneRig then
        modelRigReports[def.model] = {name = def.name, asset = def.model, state = "unverified",
            reason = "Select this candidate to inspect its actual Roblox Bone hierarchy"}
    end
end

local function notify(text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = MODELS[currentIndex].name,
            Text = tostring(text),
            Duration = 2.5,
        })
    end)
    pcall(function() print("[Sahura] " .. tostring(text)) end)
end

local function getMeshHeight(meshId)
    if meshHeights[meshId] then return meshHeights[meshId] end
    local ok, height = pcall(function()
        local okContent, content = pcall(function() return Content.fromUri(meshId) end)
        local contentArg = okContent and content or meshId
        local editable = AssetService:CreateEditableMeshAsync(contentArg)
        if not editable then return nil end
        local vertices = editable:GetVertices()
        if #vertices == 0 then
            editable:Destroy()
            return nil
        end
        local minY, maxY = math.huge, -math.huge
        for _, vertex in ipairs(vertices) do
            local pos = editable:GetVertexPosition(vertex)
            if pos.Y < minY then minY = pos.Y end
            if pos.Y > maxY then maxY = pos.Y end
        end
        editable:Destroy()
        local h = maxY - minY
        if h > 1e-6 then return h end
        return nil
    end)
    if ok and height then
        meshHeights[meshId] = height
        return height
    end
    return nil
end

local function applyScaleToCurrent(meshId, scale)
    if not meshId or not MODELS[currentIndex].mesh or MODELS[currentIndex].mesh ~= meshId then return end
    if manualScales[meshId] then return end
    modelScale = scale
    local part = model and model:FindFirstChild("SahuraVisualPart")
    local mesh = part and part:FindFirstChildOfClass("SpecialMesh")
    if mesh and mesh.MeshId == meshId then
        mesh.Scale = Vector3.new(scale, scale, scale)
    end
end

local function refreshScale(index)
    local def = MODELS[index]
    if not def or def.model then return end
    local meshId = def.mesh
    if manualScales[meshId] then
        if index == currentIndex then modelScale = manualScales[meshId] end
        return
    end
    if computedScales[meshId] then
        if index == currentIndex then applyScaleToCurrent(meshId, computedScales[meshId]) end
        return
    end
    local refHeight = getMeshHeight(REFERENCE_MESH)
    if not refHeight then return end
    local height = getMeshHeight(meshId)
    if not height then return end
    local scale = math.clamp(REFERENCE_SCALE * (refHeight / height), 0.02, 100)
    computedScales[meshId] = scale
    def.scale = scale
    if index == currentIndex then
        applyScaleToCurrent(meshId, scale)
    end
end

local function startCalibration()
    if calibrating then return end
    calibrating = true
    task.spawn(function()
        getMeshHeight(REFERENCE_MESH)
        for i = 1, #MODELS do
            if not MODELS[i].model and (not computedScales[MODELS[i].mesh] or MODELS[i].mesh == MODELS[currentIndex].mesh) then
                refreshScale(i)
            end
            task.wait(0.05)
        end
        calibrating = false
    end)
end

local function clearModels()
    pcall(function()
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj.Name == "SahuraModel" and obj:IsA("Model") then
                obj:Destroy()
            elseif obj.Name == 'SahuraWeaponVisuals' and obj:IsA('Folder') then
                obj:Destroy()
            end
        end
    end)
end

local function safeSet(inst, property, value)
    pcall(function() inst[property] = value end)
end

local function saveProperty(saved, inst, property)
    if not saved[inst] then saved[inst] = {} end
    if saved[inst][property] == nil then
        local ok, value = pcall(function() return inst[property] end)
        if ok then saved[inst][property] = value end
    end
end

local function restoreSaved(saved)
    for inst, props in pairs(saved) do
        if inst and inst.Parent then
            for property, value in pairs(props) do safeSet(inst, property, value) end
        end
        saved[inst] = nil
    end
end

local function hidePart(inst, saved)
    if inst:IsA("BasePart") then
        saveProperty(saved, inst, 'LocalTransparencyModifier')
        saveProperty(saved, inst, 'Transparency')
        saveProperty(saved, inst, 'CastShadow')
        if inst.LocalTransparencyModifier ~= 1 then safeSet(inst, 'LocalTransparencyModifier', 1) end
        if inst.Transparency ~= 1 then safeSet(inst, 'Transparency', 1) end
        if inst.CastShadow then safeSet(inst, 'CastShadow', false) end
    elseif inst:IsA("Decal") or inst:IsA("Texture") then
        saveProperty(saved, inst, "Transparency")
        safeSet(inst, "Transparency", 1)
    elseif inst:IsA("SpecialMesh") then
        saveProperty(saved, inst, "Scale")
        safeSet(inst, "Scale", Vector3.zero)
    end
end

local function hideDescendants(obj, saved)
    hidePart(obj, saved)
    for _, desc in ipairs(obj:GetDescendants()) do
        hidePart(desc, saved)
    end
end

local function isHairAccessory(obj)
    if not obj:IsA("Accessory") then return false end
    local name = obj.Name:lower()
    if obj.AccessoryType == Enum.AccessoryType.Hair or name:find("hair", 1, true) ~= nil then
        return true
    end
    local handle = obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart")
    return handle ~= nil and handle:FindFirstChild("HairAttachment") ~= nil
end

local function isOwnModel(obj)
    return model ~= nil and (obj == model or obj:IsDescendantOf(model))
end

local function saveOriginal(character)
    savedProps = {}
    savedCharacter = character

    for _, v in ipairs(character:GetDescendants()) do
        if not isOwnModel(v) and not v:FindFirstAncestorOfClass("Tool")
            and (v:IsA("BasePart") or v:IsA("Decal") or v:IsA("Texture") or v:IsA("SpecialMesh"))
            and v.Name ~= "HumanoidRootPart" then
            hidePart(v, savedProps)
        end
    end

    local root = character:FindFirstChild("HumanoidRootPart")
    if root then
        local clone = root:FindFirstChild("HRP_Clone")
        if clone then
            local hurtbox = clone:FindFirstChild("Hurtbox")
            if hurtbox and hurtbox:IsA("BasePart") then
                hidePart(hurtbox, savedProps)
                saveProperty(savedProps, hurtbox, "CanCollide")
                safeSet(hurtbox, "CanCollide", false)
            end
        end
    end
end

local function refreshHiddenAppearance()
    for obj in pairs(savedProps) do
        if obj and obj.Parent then hidePart(obj, savedProps) end
    end
end

local function hideCharacter()
    local char = LP.Character
    if not char then return end

    -- Equipment can add a visible gun model beside Tool after the initial
    -- character snapshot. Include those late additions, not just old keys.
    if usesHumanoidMotion(MODELS[currentIndex]) then
        for _, obj in ipairs(char:GetDescendants()) do
            if not isOwnModel(obj) and not obj:FindFirstAncestorOfClass('Tool')
                and obj.Name ~= 'HumanoidRootPart' then
                hidePart(obj, savedProps)
            end
        end
    end

    refreshHiddenAppearance()

    for _, obj in ipairs(char:GetChildren()) do
        if not isOwnModel(obj) and isHairAccessory(obj) then
            hideDescendants(obj, savedProps)
        end
    end

    local morphFolder = Workspace:FindFirstChild("MorphAssets")
    if morphFolder then
        for _, obj in ipairs(morphFolder:GetChildren()) do
            local tag = obj:FindFirstChild("Character")
            local own = tag and (tag.Value == LP or tag.Value == char
                or tostring(tag.Value):lower() == LP.Name:lower())
            if own and not isOwnModel(obj) then
                -- Gun props can be children of an Arm-named morph. Hiding
                -- appearance does not prevent reading its animation pose.
                local nm = obj.Name:lower()
                if usesHumanoidMotion(MODELS[currentIndex]) or not (nm:find('leg') or nm:find('arm') or nm:find('torso') or nm:find('foot')) then
                    hideDescendants(obj, savedProps)
                end
            end
        end
    end
end

local function restoreOriginal()
    restoreSaved(savedProps)
    savedProps = {}
    savedCharacter = nil
end

local function scheduleHide()
    if hideScheduled or not enabled then return end
    hideScheduled = true
    task.defer(function()
        hideScheduled = false
        if not enabled then return end
        local char = LP.Character
        if not char then return end
        if savedCharacter ~= char then
            restoreOriginal()
            saveOriginal(char)
        end
        hideCharacter()
    end)
end

local function loadAssetModel(modelId)
    local id = tonumber(tostring(modelId):match("%d+") or "")
    local urls = { modelId }
    if id then
        table.insert(urls, "http://www.roblox.com/asset/?id=" .. id)
    end
    for _, url in ipairs(urls) do
        local ok, objs = pcall(function()
            return game:GetObjects(url)
        end)
        if ok and type(objs) == "table" and #objs > 0 then
            return objs
        end
    end
    if id then
        local ok2, asset = pcall(function()
            return InsertService:LoadAsset(id)
        end)
        if ok2 and asset then
            return {asset}
        end
    end
    return nil
end

local function sanitizeLoaded(root)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript")
            or d:IsA("Humanoid") or d:IsA("Animator") or d:IsA("Sound") or d:IsA("Light")
            or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("ForceField")
            or d:IsA("Atmosphere") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
            pcall(function() d:Destroy() end)
        elseif d:IsA("BasePart") then
            pcall(function()
                d.Anchored = true
                d.CanCollide = false
                d.CanTouch = false
                d.CanQuery = false
                d.Massless = true
            end)
        end
    end
end

local DEBUG_RIG = false
local rigLogged = {}
local LAND_DURATION = 0.3

local ASSET_ANIM_DEFAULTS = {
    runFreq = 12,
    legSwing = 38,
    armSwing = 46,
    lean = 12,
    bounce = 0.18,
    sway = 0.12,
    roll = 0.06,
    twist = 0.10,
    landSquash = 0.24,
    airArm = 58,
    idleSway = 0.06,
}

local HUMANOID_ANIM_PROFILE = {
    runFreq = 11.78, legSwing = 36, armSwing = 32, lean = 17,
    bounce = 0.12, sway = 0.08, roll = 0.045, twist = 0.09,
    landSquash = 0.10, airArm = 36, idleSway = 0.03,
}
local ASSET_ANIM_PROFILES = {
    ["rbxassetid://119461966878653"] = HUMANOID_ANIM_PROFILE,
    ["rbxassetid://120921221204468"] = HUMANOID_ANIM_PROFILE,
    ["rbxassetid://129495522982773"] = HUMANOID_ANIM_PROFILE,
    ["rbxassetid://78134355591174"] = HUMANOID_ANIM_PROFILE,
}

local CORE_WORDS = {"hair","head","face","eye","bangs","twintail","twin_tail","ponytail","torso","body","chest","waist","hip","skirt","dress","ribbon","necktie","collar","jacket","coat","tail"}
local LEG_WORDS = {"leg","foot","feet","shoe","boot","thigh","shin","calf","sock","stocking","knee","heel","toe","footwear"}
local ARM_WORDS = {"arm","hand","glove","sleeve","shoulder","elbow","wrist","forearm"}

local function containsAny(nm, words)
    for _, w in ipairs(words) do
        if nm:find(w, 1, true) then return true end
    end
    return false
end

local function sideFromNameOrPos(nm, posX)
    if nm:find("left", 1, true) or nm:match("^l[%s_%-%d]") or nm:match("[%s_%-]l$") or nm:match("[%s_%-]l%d") then return -1 end
    if nm:find("right", 1, true) or nm:match("^r[%s_%-%d]") or nm:match("[%s_%-]r$") or nm:match("[%s_%-]r%d") then return 1 end
    if nm:match("legl$") or nm:match("arml$") or nm:match("handl$") or nm:match("footl$") or nm:match("shinl$") then return -1 end
    if nm:match("legr$") or nm:match("armr$") or nm:match("handr$") or nm:match("footr$") or nm:match("shinr$") then return 1 end
    if math.abs(posX) > 1e-4 then return posX < 0 and -1 or 1 end
    return 0
end

local function classifyAssetPart(part, pos, extents)
    local nm = string.lower(part.Name)
    if #nm > 48 or nm:find("[^%w_%s%-%d]") then nm = "" end
    if nm ~= "" and containsAny(nm, CORE_WORDS) then return "core" end
    local isLeg = containsAny(nm, LEG_WORDS)
    local isArm = containsAny(nm, ARM_WORDS)
    if isLeg and not isArm then
        return sideFromNameOrPos(nm, pos.X) < 0 and "legL" or "legR"
    end
    if isArm and not isLeg then
        return sideFromNameOrPos(nm, pos.X) < 0 and "armL" or "armR"
    end
    if isLeg and isArm then return "core" end
    local H = math.max(extents.Y, 0.001)
    local nx = pos.X / H
    local ny = pos.Y / H
    if ny < -0.07 and math.abs(nx) > 0.012 then
        return pos.X < 0 and "legL" or "legR"
    end
    if ny >= -0.03 and ny < 0.36 and math.abs(nx) > 0.125 then
        return pos.X < 0 and "armL" or "armR"
    end
    return "core"
end

local BASE_ARM_SPREAD = 0.12

local function armLowerAngle(dx, dy, side)
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1e-4 then return 0 end
    local ux, uy = dx / len, dy / len
    local ex = side * math.sin(BASE_ARM_SPREAD)
    local ey = -math.cos(BASE_ARM_SPREAD)
    local cross = ux * ey - uy * ex
    local dot = ux * ex + uy * ey
    local ang = math.atan2(cross, dot)
    return math.clamp(ang, -math.pi * 0.92, math.pi * 0.92)
end

local function logRigClasses(m)
    local counts = {}
    for _, d in ipairs(m:GetDescendants()) do
        counts[d.ClassName] = (counts[d.ClassName] or 0) + 1
    end
    local summary = {}
    for k, v in pairs(counts) do table.insert(summary, k .. "=" .. tostring(v)) end
    table.sort(summary)
    print("[Sahura][Rig] classes: " .. table.concat(summary, ", "))
end

-- Follow long descending branches starting beside the head, even on unnamed rigs.
local function findMikuHair(entries, H)
    local tails = {}
    for _, tip in ipairs(entries) do
        if tip.pos.Y < 0.08 * H and math.abs(tip.pos.X) > 0.085 * H then
            local side = math.sign(tip.pos.X)
            local e = tip
            while e.parent and e.parent.pos.X * side > 0.04 * H do
                e = e.parent
                if e.pos.Y > 0.29 * H and e.pos.Y - tip.pos.Y > 0.34 * H then
                    local old = tails[side]
                    if not old or tip.pos.Y < old.tip.pos.Y then
                        tails[side] = {root = e, tip = tip}
                    end
                    break
                end
            end
        end
    end
    for _, tail in pairs(tails) do
        local e = tail.tip
        tail.chain = {}
        while e ~= tail.root do
            local parent = e.parent
            e.hair, parent.hair = true, true
            if (parent.pos - e.pos).Magnitude > H * 0.005 then
                table.insert(tail.chain, 1, parent)
            end
            e = parent
        end
    end
    return tails
end

local function secondaryBoneKind(name)
    name = name:lower()
    if containsAny(name, {'hair','bang','髪','髮','волос'}) then return 'hair' end
    if containsAny(name, {'tail','尻尾','しっぽ','хвост'}) then return 'tail' end
    if name:match('^ear') or name:match('[%s_%.:%-]ear') or name:match('^[lr]ear')
        or containsAny(name, {'leftear','rightear','耳','ухо'}) then return 'ear' end
end

-- Unlike Miku's geometric twintail detector, named secondary branches may
-- start at the head or hips, remain central, and split into several strands.
local function findHumanoidSecondary(entries, def)
    local tails, kinds = {}, {}
    for _, e in ipairs(entries) do
        local name = e.bone.Name:lower()
        kinds[e] = secondaryBoneKind(name)
        if def and def.rigSchema == "ayano" then
            if e.host and e.host.Name == "BD_Ayano_Hair" then kinds[e] = "hair"
            elseif name == "tail_of_eye_left" or name == "tail_of_eye_right" then kinds[e] = nil end
        end
    end
    local function addBranch(root, kind, depth, side)
        local tail = {root=root,chain={},kind=kind,side=side,strength=1/(depth+1)}
        local e = root
        while e do
            e.hair = true
            table.insert(tail.chain,e)
            if #e.children ~= 1 then break end
            e = e.children[1]
        end
        if def and def.rigSchema == "ayano" and root.bone.Name == "hair" then tail.strength = 0 end
        table.insert(tails,tail)
        for _, child in ipairs(e.children) do addBranch(child,kind,depth+1,side) end
    end
    for _, e in ipairs(entries) do
        local kind = kinds[e]
        if kind then
            local parent, nested = e.parent, false
            while parent do
                if kinds[parent] then nested = true; break end
                parent = parent.parent
            end
            if not nested then addBranch(e,kind,0,math.sign(e.pos.X)) end
        end
    end
    return tails
end

local function alignDown(delta)
    local u = delta.Unit
    local axis = u:Cross(Vector3.new(0, -1, 0))
    if axis.Magnitude < 1e-6 then return CFrame.Angles(u.Y > 0 and math.pi or 0, 0, 0) end
    return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, -u.Y))
end

local function jointCost(entry, words)
    local name = entry.bone.Name:lower():gsub('[%s_%.%-]', '')
    if containsAny(name, {'twist','roll','helper','iktarget','捩'}) then return 0.14 end
    return containsAny(name, words) and -0.09 or 0
end

-- Match complete chains, skipping twist bones. Imported meshes can have
-- separate copies of the skeleton, including one just for the sleeves.
local function fitMikuLimbs(rig, H)
    local trees = {}
    rig.limbs = {}
    for _, tip in ipairs(rig.bones) do
        tip.bone.Transform = CFrame.identity
        local root = tip
        while root.parent do root = root.parent end
        trees[root] = trees[root] or {}
        local best = trees[root]
        local tx, ty = math.abs(tip.pos.X) / H, tip.pos.Y / H
        local leg = ty < -0.26 and tx < 0.16
        if not tip.hair and (leg or (ty > -0.24 and ty < 0.36 and tx > 0.035)) then
            local mid = tip.parent
            while mid and mid.parent and not mid.hair do
                local lower = (tip.pos - mid.pos) / H
                local side = math.sign(mid.pos.X)
                local key = (leg and 'leg' or 'arm') .. (side < 0 and 'L' or 'R')
                local my = mid.pos.Y / H
                local plausible = leg and my < -0.06 and my > -0.37 and lower.Y < -0.06
                    or not leg and my > -0.08 and my < 0.35 and math.abs(mid.pos.X) > H * 0.035
                if plausible and lower.Magnitude > 0.045 and lower.Magnitude < 0.34 then
                    local base = mid.parent
                    while base and not base.hair do
                        local x, y = side * base.pos.X / H, base.pos.Y / H
                        local upper = (mid.pos - base.pos) / H
                        local valid = leg and x > 0.004 and x < 0.115 and y > -0.14 and y < 0.12 and upper.Y < -0.065
                            or not leg and x > 0.012 and x < 0.145 and y > 0.065 and y < 0.35 and upper.Y < 0.10
                        if valid and upper.Magnitude > 0.05 and upper.Magnitude < 0.34 then
                            local score
                            if leg then
                                score = math.abs(x - 0.04) + math.abs(y) + math.abs(my + 0.22)
                                    + math.abs(ty + 0.43) + jointCost(base, {'thigh','upleg','upperleg','足'})
                                    + jointCost(mid, {'knee','shin','calf','lowerleg','ひざ','膝'})
                                    + jointCost(tip, {'ankle','foot','足首'})
                            else
                                score = math.abs(x - 0.055) + math.abs(y - 0.215)
                                    + math.abs(upper.Magnitude - 0.15) + math.abs(lower.Magnitude - 0.14)
                                    + jointCost(base, {'upperarm','腕'}) + jointCost(mid, {'elbow','forearm','lowerarm','ひじ','肘'})
                                    + jointCost(tip, {'wrist','hand','手首'})
                            end
                            if not best[key] or score < best[key].score then
                                local shoulder
                                if not leg then
                                    local cand = base.parent
                                    if cand and not cand.hair and math.sign(cand.pos.X) == side
                                        and math.abs(cand.pos.X) < H * 0.10
                                        and math.abs(cand.pos.X) < math.abs(base.pos.X)
                                        and cand.pos.Y > 0.22 * H and cand.pos.Y < 0.36 * H then
                                        shoulder = cand
                                    end
                                end
                                best[key] = {key = key, score = score, boneEntry = base, mid = mid, tip = tip,
                                    shoulder = shoulder, side = side, leg = leg, pivot = base.pos, lower = 0,
                                    upperRest = alignDown(upper), lowerRest = alignDown(lower)}
                            end
                        end
                        base = base.parent
                    end
                end
                mid = mid.parent
            end
        end
    end
    for _, best in pairs(trees) do
        for key, g in pairs(best) do
            rig.groups[key] = g
            table.insert(rig.limbs, g)
        end
    end
end

-- Exact names observed in the Ayano capture; roll/helper links remain in the FK chain.
local function fitNamedHumanoid(rig)
    local trees = {}
    for _, entry in ipairs(rig.bones) do
        local root = entry
        while root.parent do root = root.parent end
        local tree = trees[root] or {}
        trees[root] = tree
        local name = entry.bone.Name
        if tree[name] == nil then tree[name] = entry else tree[name] = false end
    end
    local function below(entry, ancestor)
        local parent = entry and entry.parent
        while parent do
            if parent == ancestor then return true end
            parent = parent.parent
        end
        return false
    end
    local specs = {
        {"armL", "LeftArm", "LeftForeArm", "LeftHand", "LeftShoulder", -1, false},
        {"armR", "RightArm", "RightForeArm", "RightHand", "RightShoulder", 1, false},
        {"legL", "LeftUpLeg", "LeftLeg", "LeftFoot", false, -1, true},
        {"legR", "RightUpLeg", "RightLeg", "RightFoot", false, 1, true},
    }
    local matches = {}
    for _, tree in pairs(trees) do
        local groups, limbs = {}, {}
        for _, spec in ipairs(specs) do
            local a, b, c = tree[spec[2]], tree[spec[3]], tree[spec[4]]
            if a and b and c and not a.hair and not b.hair and not c.hair and below(b, a) and below(c, b) then
                local upper, lower = b.pos - a.pos, c.pos - b.pos
                if upper.Magnitude > 0.0001 and lower.Magnitude > 0.0001 then
                    local shoulder = spec[5] and tree[spec[5]]
                    if shoulder and not below(a, shoulder) then shoulder = nil end
                    local g = {key = spec[1], boneEntry = a, mid = b, tip = c, side = spec[6], leg = spec[7],
                        pivot = a.pos, lower = 0, shoulder = shoulder,
                        upperRest = alignDown(upper), lowerRest = alignDown(lower)}
                    groups[g.key] = g
                    limbs[#limbs + 1] = g
                end
            end
        end
        if #limbs == 4 and tree.Neck and tree.Head and below(tree.Head, tree.Neck) then
            matches[#matches + 1] = {groups = groups, limbs = limbs, tree = tree}
        end
    end
    if #matches ~= 1 then return false end
    for _, entry in ipairs(rig.bones) do entry.bone.Transform = CFrame.identity end
    local match = matches[1]
    rig.groups, rig.limbs, rig.schema = match.groups, match.limbs, "ayano"
    rig.namedNeck, rig.namedHead, rig.namedSpine = match.tree.Neck, match.tree.Head, match.tree.Spine
    return true
end

-- Align the palm to the forearm in bind space, without rolling the fingers.
local function setupMikuWrist(g)
    local axis = (g.tip.pos - g.mid.pos).Unit
    local palm = Vector3.zero
    local knuckles, knuckleCount = Vector3.zero, 0
    for _, child in ipairs(g.tip.children) do
        local d = child.pos - g.tip.pos
        if d.Magnitude > 0.01 * g.lowerLength and d.Magnitude < 0.8 * g.lowerLength
            and not containsAny(child.bone.Name:lower(), {'thumb','親指','sleeve','cuff','袖','twist'}) then
            palm += d.Unit
            knuckles += d
            knuckleCount += 1
        end
    end
    local correction = CFrame.identity
    if palm.Magnitude > 0.1 then
        local cross = palm.Unit:Cross(axis)
        if cross.Magnitude > 1e-5 then
            correction = CFrame.fromAxisAngle(cross.Unit, math.min(math.rad(48), math.atan2(cross.Magnitude, palm.Unit:Dot(axis))))
        end
    end
    local axes = g.tip.rest.Rotation
    g.palm = axes:Inverse() * correction * axes
    -- The bone is at the wrist, not at the centre of a Roblox hand/arm.
    -- Place the grip inside the wrist-to-knuckle span of this imported rig.
    g.gripOffset = axes:VectorToObjectSpace(knuckleCount > 0 and knuckles / knuckleCount * MIKU_WEAPON_POSE.gripFraction
        or axis * g.lowerLength * MIKU_WEAPON_POSE.gripFallback)
    local up = -axis
    local right = Vector3.xAxis - up * up.X
    if right.Magnitude < 1e-5 then right = Vector3.zAxis - up * up.Z end
    right = right.Unit
    local handRest = CFrame.fromMatrix(Vector3.zero, right, up, right:Cross(up))
    g.handBasis = (axes * g.palm):Inverse() * handRest
    g.wristAxis = axes:VectorToObjectSpace(axis) * g.lowerLength
    g.elbowFrame = CFrame.new(g.mid.pos)
    g.sleeveRoots = {}
    g.fingers = {}
    for _, child in ipairs(g.tip.children) do
        local name = child.bone.Name:lower()
        local thumb = containsAny(name, {'thumb', '親指'})
        local finger = thumb or containsAny(name, {'index', 'middle', 'ring', 'pinky', 'little', 'finger', '人指', '中指', '薬指', '小指'})
        if finger and not containsAny(name, {'twist', 'helper', 'sleeve', 'cuff'}) then
            local entry, depth = child, 0
            while entry and depth < 3 do
                local following = entry.children[1]
                local direction = following and (following.pos - entry.pos) or (entry.pos - g.tip.pos)
                local normal = handRest.LookVector * g.side
                local bendAxis = direction.Magnitude > 1e-5 and direction.Unit:Cross(normal) or Vector3.zero
                if bendAxis.Magnitude > 1e-5 then
                    table.insert(g.fingers, {entry = entry, axis = entry.rest:VectorToObjectSpace(bendAxis.Unit),
                        thumb = thumb, trigger = containsAny(name, {'index', '人指'}), depth = depth})
                end
                entry, depth = following, depth + 1
            end
        end
    end
end

-- Some imported sleeves split from the arm above the elbow. Identify a
-- parallel branch by its extent along the forearm, even on unnamed rigs.
local function findSleeveRoots(g, protected)
    local axis = (g.tip.pos - g.mid.pos).Unit
    local function reachesForearm(e)
        if protected[e] or e.hair then return false end
        local delta = e.pos - g.mid.pos
        local along = delta:Dot(axis)
        local distance = (delta - axis * along).Magnitude
        if distance < g.lowerLength * 0.47 and along < g.lowerLength * 1.18 then
            if along > g.lowerLength * 0.34 then return true end
            if along > -g.lowerLength * 0.30 and containsAny(e.bone.Name:lower(), {'sleeve','cuff','袖','манжет'}) then return true end
        end
        for _, child in ipairs(e.children) do
            if reachesForearm(child) then return true end
        end
        return false
    end
    local p = g.mid.parent
    while p do
        for _, e in ipairs(p.children) do
            if reachesForearm(e) then
                local bind = g.elbowFrame:ToObjectSpace(e.rest)
                table.insert(g.sleeveRoots, {entry = e, bind = bind, inverse = bind:Inverse()})
                protected[e] = true
            end
        end
        if p == g.boneEntry then break end
        p = p.parent
    end
end

local function setupMikuMotion(rig, H)
    rig.cloth, rig.spines = {}, {}
    local protected = {}
    local arms, upperBody, lowerBody = {}, {}, {}
    for _, g in ipairs(rig.limbs) do
        g.upperLength = (g.mid.pos - g.boneEntry.pos).Magnitude
        g.lowerLength = (g.tip.pos - g.mid.pos).Magnitude
        if g.leg then
            g.sole = math.clamp(H * 0.5 + g.tip.pos.Y, H * 0.018, H * 0.095)
            g.toe = H * 0.067
            for _, e in ipairs(g.tip.children) do
                g.toe = math.max(g.toe, math.min(H * 0.105, g.tip.pos.Z - e.pos.Z))
            end
        else
            setupMikuWrist(g)
            arms[g.mid], arms[g.tip] = g, g
        end
        local p = g.tip
        while p do
            protected[p] = true
            if g.leg then
                lowerBody[p] = true
            elseif g.side < 0 then
                upperBody[p] = bit32.bor(upperBody[p] or 0, 1)
            else
                upperBody[p] = bit32.bor(upperBody[p] or 0, 2)
            end
            p = p.parent
        end
    end
    for _, g in pairs(rig.groups) do protected[g.boneEntry] = true end
    for _, g in ipairs(rig.limbs) do
        if not g.leg then
            findSleeveRoots(g, protected)
            for _, sleeve in ipairs(g.sleeveRoots) do arms[sleeve.entry] = g end
        end
    end
    local kinds, torso = {}, {}
    for _, e in ipairs(rig.bones) do
        -- Shared arm ancestors above the hips also work on unnamed skeletons.
        if upperBody[e] == 3 and not lowerBody[e] and math.abs(e.pos.X) < H * 0.025
            and e.pos.Y > 0.045 * H and e.pos.Y < 0.255 * H then
            local root = e
            while root.parent do root = root.parent end
            if not torso[root] or e.pos.Y < torso[root].pos.Y then torso[root] = e end
        end
        if not protected[e] and not e.hair then
            local name = e.bone.Name:lower()
            local x, y = math.abs(e.pos.X) / H, e.pos.Y / H
            if containsAny(name, {'sleeve','cuff','袖','manche','манжет'}) then
                kinds[e] = 'sleeve'
            elseif containsAny(name, {'jacket','coat','shirt','blouse','parka','hoodie','上着','シャツ','корсаж'}) then
                kinds[e] = 'jacket'
            elseif containsAny(name, {'skirt','skart','hemline','スカート','裙','裾','dress'}) then
                kinds[e] = 'hem'
            elseif containsAny(name, {'necktie','ネクタイ','领带','領帶'}) or name:match('^tie') then
                kinds[e] = 'tie'
            elseif containsAny(name, {'ribbon','リボン','bowspring'}) then
                kinds[e] = 'ribbon'
            elseif containsAny(name, {'neck','首'}) and x < 0.035 and y > 0.23 and y < 0.35 then
                kinds[e] = 'neck'
            elseif e.parent and protected[e.parent] and y > -0.085 and y < 0.06
                and x < 0.14 and math.abs(e.parent.pos.X) < H * 0.035
                and #e.children > 0 and (e.children[1].pos.Y - e.pos.Y) < -0.018 * H
                and math.abs(e.pos.Z) + math.abs(e.pos.X) > H * 0.055 then
                kinds[e] = 'hem'
            end
        end
    end
    if rig.namedSpine then
        local root = rig.namedSpine
        while root.parent do root = root.parent end
        torso[root] = rig.namedSpine
    end
    for _, e in pairs(torso) do kinds[e] = 'spine'; table.insert(rig.spines, e) end
    for e, kind in pairs(kinds) do
        local depth, parent = 0, e.parent
        while parent and kinds[parent] == kind do
            depth += 1
            parent = parent.parent
        end
        local arm = arms[parent]
        local isCuff = kind == 'sleeve' and (containsAny(e.bone.Name:lower(), {'cuff','манжет'})
            or (arm and (e.pos - arm.tip.pos).Magnitude < arm.lowerLength * 0.32))
        local wristChild = kind == 'sleeve' and arm and e.parent == arm.tip
        local bind = wristChild and arm.tip.rest:ToObjectSpace(e.rest)
        table.insert(rig.cloth, {entry = e, kind = kind, side = math.sign(e.pos.X),
            wristChild = wristChild, bind = bind, inverse = bind and bind:Inverse(),
            arm = arm, cuff = isCuff, depth = depth, weight = 0.46 ^ depth, angle = Vector3.zero, speed = Vector3.zero})
    end
    rig.heads = {}
    local heads = {}
    for _, e in ipairs(rig.bones) do
        local name = e.bone.Name:lower()
        local neck = containsAny(name, {'neck', '首', 'шея'})
        local head = containsAny(name, {'head', '頭', 'голов'})
        local namedHead = name == 'head' or name:match('[%s_%.:%-]head$') or name == '頭' or name == 'голова'
        local decorative = containsAny(e.bone.Name:lower(), {'hair','tail','twintail','ponytail','headphone','necklace','iktarget','twist'})
        -- Neck positions vary with mesh bounds (especially long hair). Never
        -- select a shared arm ancestor: that would tilt the entire upper body.
        if not e.hair and not decorative and not upperBody[e]
            and ((rig.preferHeadBone and namedHead)
                or (math.abs(e.pos.X) < H * 0.13 and e.pos.Y > H * 0.10 and e.pos.Y < H * 0.70)) then
            local candidate = neck or head
            if not candidate then
                for _, tail in pairs(rig.tails or {}) do
                    local parent = tail.root and tail.root.parent
                    while parent and not upperBody[parent] do
                        if parent == e then candidate = true; break end
                        parent = parent.parent
                    end
                    if candidate then break end
                end
            end
            if candidate then
                local root = e
                while root.parent do root = root.parent end
                local priority = rig.preferHeadBone and namedHead and -2 or (neck and 0 or head and 1 or 2)
                local score = priority + e.pos.Y / H
                if not heads[root] or score < heads[root].score then heads[root] = {entry = e, score = score} end
            end
        end
    end
    for _, item in pairs(heads) do table.insert(rig.heads, item.entry) end
    if rig.namedHead then rig.heads = {rig.namedHead}
    elseif rig.namedNeck then rig.heads = {rig.namedNeck} end
end

local function setupRigidTetoHead(m, rig, centerCF)
    -- These seven upper meshes and their RootPart links are from the supplied
    -- Teto capture. Do not infer a neck Bone from InitialPoses CFrameValues.
    local expected = {
        ["0"] = "122084125911614", ["1"] = "133657828997623", ["2"] = "79517698447727",
        ["3"] = "131813095152266", ["4"] = "116774002614246", ["5"] = "116795692769060", ["6"] = "91016666244792",
    }
    local parts, links, candidates, inside = {}, {}, {}, {}
    local all = m:GetDescendants()
    for _, object in ipairs(all) do inside[object] = true end
    for _, object in ipairs(all) do
        if object:IsA("MeshPart") and expected[object.Name]
            and tostring(object.MeshId):match("%d+") == expected[object.Name] then
            candidates[object] = true
        elseif object:IsA("Motor6D") and object.Part0 and object.Part1 then
            links[object.Part1] = object.Part0
        end
    end
    local host, names = nil, {}
    for part in pairs(candidates) do
        local root = links[part]
        if not root or not inside[root] or not root:IsA("BasePart") or root.Name ~= "RootPart"
            or (host and host ~= root) or names[part.Name] then return false end
        host, names[part.Name] = root, true
        parts[#parts + 1] = {part = part, rest = centerCF:ToObjectSpace(part.CFrame)}
    end
    if #parts ~= 7 then return false end
    local low = Vector3.new(math.huge, math.huge, math.huge)
    local high = -low
    for _, item in ipairs(parts) do
        for _, x in ipairs({-0.5, 0.5}) do for _, y in ipairs({-0.5, 0.5}) do for _, z in ipairs({-0.5, 0.5}) do
            local size = item.part.Size
            local point = item.rest * Vector3.new(x * size.X, y * size.Y, z * size.Z)
            low = Vector3.new(math.min(low.X, point.X), math.min(low.Y, point.Y), math.min(low.Z, point.Z))
            high = Vector3.new(math.max(high.X, point.X), math.max(high.Y, point.Y), math.max(high.Z, point.Z))
        end end end
    end
    -- A geometric hinge at the base of this cluster, not an invented neck joint.
    local pivot = CFrame.new((low.X + high.X) * 0.5, low.Y, (low.Z + high.Z) * 0.5)
    local left, right = rig.groups.armL, rig.groups.armR
    local ancestors, driver = {}, nil
    local entry = left and left.boneEntry
    while entry do ancestors[entry] = true; entry = entry.parent end
    entry = right and right.boneEntry
    while entry do
        if ancestors[entry] then driver = entry; break end
        entry = entry.parent
    end
    rig.rigidHead = {parts = parts, pivot = pivot, driver = driver}
    rig.heads = {}
    return true
end

local function buildBoneRig(m, def, centerCF, extents, bones)
    local H = math.max(extents.Y, 0.001)
    local entries = {}
    local byBone = {}
    for _, b in ipairs(bones) do
        local rest = centerCF:ToObjectSpace(b.WorldCFrame)
        local axes = rest.Rotation
        local host = b.Parent
        while host and not (host:IsA("BasePart") or host:IsA("MeshPart")) do host = host.Parent end
        local e = { bone = b, rest = rest, pos = rest.Position, children = {}, host = host, axes = axes, inverseAxes = axes:Inverse() }
        entries[#entries + 1] = e
        byBone[b] = e
    end
    for _, e in ipairs(entries) do
        local p = e.bone.Parent
        while p and not p:IsA("Bone") do p = p.Parent end
        if p and byBone[p] then
            e.parent = byBone[p]
            byBone[p].children[#byBone[p].children + 1] = e
        end
        e.bind = e.parent and e.parent.rest:ToObjectSpace(e.rest) or e.rest
    end

    local rig = { mode = "bones", bones = entries, parts = {}, groups = {}, count = #entries,
        preferHeadBone = def.humanoidMotion == true and not def.miku }
    if def.miku then rig.tails = findMikuHair(entries, H) end
    if usesHumanoidMotion(def) and not def.miku then rig.tails = findHumanoidSecondary(entries, def) end

    local armBest = {}
    for _, e in ipairs(entries) do
        local nx = e.pos.X / H
        local ny = e.pos.Y / H
        if not e.hair and math.abs(nx) > 0.24 and ny > -0.08 and ny < 0.38 then
            local side = nx > 0 and 1 or -1
            local cur = e
            local depth = 1
            local fromHead = false
            while cur.parent do
                local p = cur.parent
                local pnx = p.pos.X / H
                local pny = p.pos.Y / H
                if math.abs(pnx) < 0.10 and pny > 0.34 then
                    fromHead = true
                    break
                end
                if math.abs(pnx) < 0.05 then break end
                if (p.pos.X > 0 and 1 or -1) ~= side then break end
                cur = p
                depth = depth + 1
            end
            if not fromHead then
                local rny = cur.pos.Y / H
                local rnx = cur.pos.X / H
                if rny > 0.0 and rny < 0.40 and math.abs(rnx) > 0.03 then
                    local span = math.abs(e.pos.X - cur.pos.X) / H
                    if span > 0.12 then
                        local best = armBest[side]
                        if not best or depth > best.depth then
                            armBest[side] = { entry = cur, depth = depth, tip = e }
                        end
                    end
                end
            end
        end
    end

    for side, best in pairs(armBest) do
        local root = best.entry
        local gname = side < 0 and "armL" or "armR"
        local dx = best.tip.pos.X - root.pos.X
        local dy = best.tip.pos.Y - root.pos.Y
        rig.groups[gname] = {
            boneEntry = root,
            pivot = root.pos,
            lower = armLowerAngle(dx, dy, side),
            side = side,
        }
    end

    local legBest = {}
    for _, e in ipairs(entries) do
        local nx = e.pos.X / H
        local ny = e.pos.Y / H
        if not e.hair and ny < -0.26 and math.abs(nx) > 0.008 and math.abs(nx) < 0.30 then
            local side = nx > 0 and 1 or -1
            local cur = e
            local depth = 1
            while cur.parent do
                local p = cur.parent
                local pny = p.pos.Y / H
                local pnx = p.pos.X / H
                if math.abs(pnx) < 0.012 then break end
                if pny > 0.16 then break end
                if ((p.pos.X > 0 and 1 or -1) ~= side) and math.abs(pnx) > 0.02 then break end
                cur = p
                depth = depth + 1
            end
            local rny = cur.pos.Y / H
            if rny > -0.32 and rny < 0.16 then
                local best = legBest[side]
                if not best or e.pos.Y < best.lowestY then
                    legBest[side] = { entry = cur, depth = depth, lowestY = e.pos.Y, tip = e }
                end
            end
        end
    end

    for side, best in pairs(legBest) do
        local root = best.entry
        local gname = side < 0 and "legL" or "legR"
        rig.groups[gname] = {
            boneEntry = root,
            pivot = root.pos,
            lower = 0,
            side = side,
        }
    end

    if usesHumanoidMotion(def) then
        local named = def.rigSchema == "ayano" and fitNamedHumanoid(rig)
        if not named then fitMikuLimbs(rig, H) end
        setupMikuMotion(rig, H)
        if named then
            rig.sharedMeshHosts, rig.headFollowers = {}, {}
            local all, inside = m:GetDescendants(), {}
            for _, object in ipairs(all) do inside[object] = true end
            for _, object in ipairs(all) do
                if object:IsA("Motor6D") then
                    local a, b = object.Part0, object.Part1
                    if a and b and inside[a] and inside[b] and a:IsA("BasePart") and b:IsA("MeshPart") then
                        rig.sharedMeshHosts[a] = (rig.sharedMeshHosts[a] or 0) + 1
                    end
                end
            end
            for _, entry in ipairs(entries) do
                if not entry.parent and entry.host and entry.host.Name == "BD_Ayano_Hair" then
                    rig.headFollowers[#rig.headFollowers + 1] = entry
                end
            end
        end
        if def.rigidHead == "teto" then setupRigidTetoHead(m, rig, centerCF) end
    end
    if DEBUG_RIG and not rigLogged[def.model] then
        rigLogged[def.model] = true
        print(string.format("[Sahura][Rig] %s: BONE rig, %d bones, H=%.2f", def.name, #entries, H))
        if usesHumanoidMotion(def) then
            print('[Sahura][' .. def.name .. '] secondary bones:', #rig.cloth)
            for _, side in ipairs({-1, 1}) do
                local name = side < 0 and "armL" or "armR"
                local arm, tail = rig.groups[name], rig.tails[side]
                print(string.format("[Sahura][%s] %s shoulder=%s elbow=%s tailLinks=%d", def.name, name,
                    arm and arm.boneEntry.bone.Name or "-", arm and arm.mid and arm.mid.bone.Name or "-",
                    tail and #tail.chain or 0))
            end
            for _, g in ipairs(rig.limbs) do
                print('[Sahura][' .. def.name .. ']', g.key, g.boneEntry.bone.Name, g.mid.bone.Name, g.tip.bone.Name)
            end
        end
        logRigClasses(m)
        local shown = 0
        for _, e in ipairs(entries) do
            if shown < 160 then
                shown += 1
                local tag = ""
                for gname, g in pairs(rig.groups) do
                    if g.boneEntry == e then
                        tag = " <- " .. gname .. string.format(" lower=%.0f", math.deg(g.lower))
                    end
                end
                print(string.format("  bone %s parent=%s pos=(%.2f, %.2f, %.2f)%s",
                    e.bone.Name, e.parent and e.parent.bone.Name or "nil",
                    e.pos.X, e.pos.Y, e.pos.Z, tag))
            end
        end
        if #entries > shown then
            print(string.format("  ... %d more bones", #entries - shown))
        end
    end

    return rig
end

local function buildPartRig(m, def, centerCF, extents, parts)
    local rig = { mode = "parts", bones = {}, parts = {}, groups = {}, count = #parts }
    if usesHumanoidMotion(def) then rig.tails = {} end
    local groupStats = {}

    for _, part in ipairs(parts) do
        local okBase, base = pcall(function() return centerCF:ToObjectSpace(part.CFrame) end)
        if okBase and base then
            local group = classifyAssetPart(part, base.Position, extents)
            if usesHumanoidMotion(def) then
                local p, H = base.Position, extents.Y
                local name = part.Name:lower()
                if math.abs(p.X) > H * 0.075 and (containsAny(name, {"tail", "hair", "ツインテール"})
                    or (part.Size.Y > H * 0.45 and math.abs(p.X) > H * 0.12)) then
                    local side = math.sign(p.X)
                    group = side < 0 and "tailL" or "tailR"
                    rig.tails[side] = {}
                end
            end
            local meshes = {}
            for _, child in ipairs(part:GetChildren()) do
                if child:IsA("SpecialMesh") then
                    table.insert(meshes, { mesh = child, base = child.Scale })
                end
            end
            table.insert(rig.parts, {
                part = part,
                base = base,
                baseSize = part.Size,
                group = group,
                meshes = meshes,
            })

            if group ~= "core" then
                local g = groupStats[group]
                if not g then
                    g = { minX = math.huge, maxX = -math.huge, minY = math.huge, maxY = -math.huge, sumX = 0, sumY = 0, sumZ = 0, count = 0 }
                    groupStats[group] = g
                end
                local half = part.Size * 0.5
                local p = base.Position
                if p.X - half.X < g.minX then g.minX = p.X - half.X end
                if p.X + half.X > g.maxX then g.maxX = p.X + half.X end
                if p.Y - half.Y < g.minY then g.minY = p.Y - half.Y end
                if p.Y + half.Y > g.maxY then g.maxY = p.Y + half.Y end
                g.sumX += p.X
                g.sumY += p.Y
                g.sumZ += p.Z
                g.count += 1
            end
        end
    end

    for gname, g in pairs(groupStats) do
        local cx = g.sumX / g.count
        local cy = g.sumY / g.count
        local cz = g.sumZ / g.count
        local side = gname:match("R$") and 1 or -1
        local pivotX, pivotY, lower = cx, cy, 0
        if gname == "armL" or gname == "armR" then
            pivotX = side > 0 and g.minX or g.maxX
            pivotY = cy
            if usesHumanoidMotion(def) then
                pivotX = side * math.clamp(side * pivotX, extents.Y * 0.04, extents.Y * 0.085)
                pivotY = math.clamp(g.maxY - extents.Y * 0.015, cy, math.max(cy, extents.Y * 0.24))
            end
            lower = armLowerAngle(cx - pivotX, cy - pivotY, side)
        elseif gname == "tailL" or gname == "tailR" then
            pivotX, pivotY = side * extents.Y * 0.08, g.maxY
        elseif gname == "legL" or gname == "legR" then
            pivotY = g.maxY
        end
        rig.groups[gname] = {
            pivot = Vector3.new(pivotX, pivotY, cz),
            lower = lower,
            side = side,
        }
    end

    if DEBUG_RIG and not rigLogged[def.model] then
        rigLogged[def.model] = true
        print(string.format("[Sahura][Rig] %s: PART rig, %d base parts, extents=(%.2f, %.2f, %.2f)",
            def.name, #rig.parts, extents.X, extents.Y, extents.Z))
        logRigClasses(m)
        for _, e in ipairs(rig.parts) do
            print(string.format("  part %s [%s] pos=(%.2f, %.2f, %.2f) size=(%.2f, %.2f, %.2f) -> %s",
                e.part.Name, e.part.ClassName,
                e.base.Position.X, e.base.Position.Y, e.base.Position.Z,
                e.baseSize.X, e.baseSize.Y, e.baseSize.Z, e.group))
        end
        for gname, g in pairs(rig.groups) do
            print(string.format("  group %s: lower=%.1f deg pivot=(%.2f, %.2f, %.2f)",
                gname, math.deg(g.lower), g.pivot.X, g.pivot.Y, g.pivot.Z))
        end
    end

    return rig
end

local function buildAssetRig(m, def, centerCF, extents)
    local bones = {}
    local parts = {}
    for _, d in ipairs(m:GetDescendants()) do
        if d:IsA("Bone") then
            table.insert(bones, d)
        elseif d:IsA("BasePart") and d.Size.Magnitude > 1e-5 then
            table.insert(parts, d)
        end
    end
    if #bones >= 4 then
        local rig = buildBoneRig(m, def, centerCF, extents, bones)
        if rig and next(rig.groups) ~= nil then
            return rig
        end
        if rig then
            rig.mode = "bones"
            return rig
        end
    end
    return buildPartRig(m, def, centerCF, extents, parts)
end

local function animLerp(cur, target, rate, dt)
    return cur + (target - cur) * math.min(1, rate * dt)
end

local function createAssetRuntime(m, def, centerCF, extents)
    local profile = {}
    for k, v in pairs(ASSET_ANIM_DEFAULTS) do profile[k] = v end
    local custom = ASSET_ANIM_PROFILES[def.model]
    if custom then
        for k, v in pairs(custom) do profile[k] = v end
    end
    return {
        def = def,
        rig = buildAssetRig(m, def, centerCF, extents),
        profile = profile,
        phase = 0,
        smoothSpeed = 0,
        runBlend = 0,
        airBlend = 0,
        airTime = 0,
        wasAir = false,
        lastVelY = 0,
        landTimer = 0,
        landImpulse = 0,
        lastT = os.clock(),
        legL = 0, legR = 0, armL = 0, armR = 0,
        armSpread = 0.06,
        airPitch = 0,
        halfHeight = extents.Y * 0.5,
    }
end

local function rotateBone(entry, rotation)
    entry.bone.Transform = entry.inverseAxes * rotation * entry.axes
end

-- Exact forward kinematics, including helper bones and animated ancestors.
local function posedBoneFrame(entry, cache)
    if cache[entry] then return cache[entry] end
    local parent = entry.parent and posedBoneFrame(entry.parent, cache) or CFrame.identity
    local frame = parent * entry.bind * entry.bone.Transform
    cache[entry] = frame
    return frame
end

local function posedSoleHeight(rt, rotation)
    local lowest = math.huge
    local cache = {}
    for _, g in ipairs(rt.rig.limbs or {}) do
        if g.leg then
            local foot = posedBoneFrame(g.tip, cache)
            -- Include the actual foot rotation rather than the nominal knee angle.
            local sole = foot.Position - foot:VectorToWorldSpace(g.tip.rest:VectorToObjectSpace(Vector3.yAxis * g.sole))
            lowest = math.min(lowest, rotation:VectorToWorldSpace(sole).Y)
            for _, child in ipairs(g.tip.children) do
                local name = child.bone.Name:lower()
                if containsAny(name, {'toe','ball','つま先','足先'}) or child.pos.Y < g.tip.pos.Y then
                    local toe = posedBoneFrame(child, cache).Position
                    lowest = math.min(lowest, rotation:VectorToWorldSpace(toe).Y - g.sole * 0.25)
                end
            end
        end
    end
    return lowest < math.huge and lowest or nil
end

local weaponVisual = {parts = {}, saved = {}, offsets = {}, guards = {}, dirty = true, nextScan = 0}

local WEAPON_SKIN_PRESETS = {
    {name='Miku Teal', colors={0x20DFCD}, material='SmoothPlastic'},
    {name='Sakura Pink', colors={0xF48EB9}, material='SmoothPlastic'},
    {name='Arctic White', colors={0xDFEEFA}, material='SmoothPlastic'},
    {name='Obsidian', colors={0x252737}, material='SmoothPlastic'},
    {name='Crimson', colors={0xBD204C}, material='SmoothPlastic'},
    {name='Cobalt', colors={0x3369DF}, material='SmoothPlastic'},
    {name='Lavender', colors={0xAE91EE}, material='SmoothPlastic'},
    {name='Mint', colors={0x8BE8BC}, material='SmoothPlastic'},
    {name='Coral', colors={0xFF846E}, material='SmoothPlastic'},
    {name='Lemon', colors={0xF4DC69}, material='SmoothPlastic'},
    {name='Champagne Gold', colors={0xDAB97A}, material='Metal', reflectance=0.18},
    {name='Rose Gold', colors={0xD39398}, material='Metal', reflectance=0.16},
    {name='Platinum', colors={0xBFCEDD}, material='Metal', reflectance=0.23},
    {name='Gunmetal', colors={0x485368}, material='Metal', reflectance=0.12},
    {name='Copper', colors={0xBD794F}, material='Metal', reflectance=0.16},
    {name='Emerald Chrome', colors={0x188D78,0x82E2AC}, material='Metal', speed=0.20, reflectance=0.18},
    {name='Sapphire Chrome', colors={0x204EAA,0x6DDCFA}, material='Metal', speed=0.20, reflectance=0.18},
    {name='Amethyst Chrome', colors={0x6536A5,0xE79DEE}, material='Metal', speed=0.20, reflectance=0.18},
    {name='Ruby Chrome', colors={0x8E173D,0xF97489}, material='Metal', speed=0.20, reflectance=0.18},
    {name='Oil Slick', colors={0x244D9C,0x9137B5,0x21BA9B,0xD8B25D}, material='Metal', speed=0.16, reflectance=0.22},
    {name='Miku Flow', colors={0x10DBC9,0x51A6FF,0xBA8CFF}, material='Neon', speed=0.28},
    {name='Sakura Flow', colors={0xFF8EC6,0xC9A0FF,0xFFE0EB}, material='SmoothPlastic', speed=0.25},
    {name='Aurora', colors={0x33EDAB,0x38BEE9,0x9364EC}, material='Neon', speed=0.22},
    {name='Sunset', colors={0xFFB85C,0xF56A97,0x8E68E8}, material='SmoothPlastic', speed=0.22},
    {name='Ocean', colors={0x123F9A,0x18BACC,0xA0EEEB}, material='Metal', speed=0.24, reflectance=0.14},
    {name='Inferno', colors={0xC52C40,0xFF7840,0xFFE286}, material='Neon', speed=0.32},
    {name='Galaxy', colors={0x3C287C,0x9854D3,0xE66AB7,0x427DC4}, material='Metal', speed=0.18, reflectance=0.12},
    {name='Cotton Candy', colors={0xFFADD8,0xACDFFF,0xD1B7FF}, material='SmoothPlastic', speed=0.24},
    {name='Cyber Lime', colors={0xB4F33D,0x23E9BC,0x43A8FF}, material='Neon', speed=0.30},
    {name='Prismatic Rainbow', colors={0xFF6682,0xFFC45E,0xA5EC63,0x4EDFD7,0x638EFF,0xC47DFF}, material='Neon', speed=0.22},
    {name='Glacier Flow', colors={0x527CCE,0x9AEFF4,0xE0FBFF}, material='Metal', speed=0.19, reflectance=0.18},
    {name='Peacock', colors={0x174B91,0x16B6B3,0xA77BE6}, material='Metal', speed=0.23, reflectance=0.18},
    {name='Dragonfly', colors={0x57CF85,0x51CFDD,0xBA8FFF}, material='Metal', speed=0.24, reflectance=0.20},
    {name='Titanium Prism', colors={0x708AAF,0xA6A4E8,0xDABDD7}, material='Metal', speed=0.18, reflectance=0.24},
    {name='Opal', colors={0xEEE2F9,0xA0EEE1,0xFFD2B1,0xC2C4FF}, material='SmoothPlastic', speed=0.20},
    {name='Moonstone', colors={0x8D9FBF,0xC6DDF5,0xD8BCEB}, material='Metal', speed=0.16, reflectance=0.16},
    {name='Pearl', colors={0xF5DCE8,0xDAF0ED,0xE2E3FA}, material='SmoothPlastic', speed=0.18},
    {name='Black Ice', colors={0x182A46,0x347EAD,0x6EC9DB}, material='Metal', speed=0.20, reflectance=0.20},
    {name='Solar Flare', colors={0xFF7659,0xFFD663,0xF4AD7A}, material='Neon', speed=0.30},
    {name='Cherry Fizz', colors={0xEC427C,0xFE8BBE,0xC15CD2}, material='Neon', speed=0.26},
    {name='Blueberry Soda', colors={0x5E72D8,0xA589F2,0x78BCEB}, material='SmoothPlastic', speed=0.23},
    {name='Tropical Wave', colors={0x10CBB4,0xA3E877,0xFFD37C}, material='SmoothPlastic', speed=0.24},
    {name='Watermelon', colors={0xEF6D8A,0xF2B5AA,0x75CE9C}, material='SmoothPlastic', speed=0.20},
    {name='Peach Dream', colors={0xFFB994,0xF8D8AF,0xF39BC1}, material='SmoothPlastic', speed=0.19},
    {name='Lavender Haze', colors={0x9475CE,0xDCACEC,0xA2BEEC}, material='SmoothPlastic', speed=0.18},
    {name='Electric Violet', colors={0x8D48E9,0xEF7CEB,0x5F91FF}, material='Neon', speed=0.29},
    {name='Laser Mint', colors={0x38F3A8,0x81FFE0,0x48C5FF}, material='Neon', speed=0.30},
    {name='Voltage', colors={0x72A5FF,0xD689FF,0xF6E573}, material='Neon', speed=0.31},
    {name='Plasma', colors={0xFF6CAB,0xAE66F4,0x609EFF}, material='Neon', speed=0.32},
    {name='Circuit Flow', colors={0x2ACD96,0x32A4DB,0x9A94E9}, material='Metal', speed=0.25, reflectance=0.12},
    {name='Nebula', colors={0x563B96,0xA06CCE,0xDE88C4,0x608DCB}, material='Metal', speed=0.17, reflectance=0.15},
    {name='Deep Space', colors={0x25355C,0x6254A2,0x248EAA}, material='Metal', speed=0.16, reflectance=0.18},
    {name='Stardust', colors={0x9DADF4,0xE3B5EF,0xF6D99E}, material='Metal', speed=0.21, reflectance=0.20},
    {name='Supernova', colors={0xFF985D,0xF56EB5,0xA974F1}, material='Neon', speed=0.28},
    {name='Comet Tail', colors={0x78DEED,0x9BA6F7,0xF3BDDC}, material='Neon', speed=0.27},
    {name='Northern Lights', colors={0x40DEA5,0x48ADCA,0x8E79D2,0xD887CF}, material='Metal', speed=0.17, reflectance=0.18},
    {name='Autumn Silk', colors={0xC56C54,0xDEAE66,0xB98E9B}, material='Metal', speed=0.19, reflectance=0.14},
    {name='Forest Spirit', colors={0x258C7C,0x7FCD99,0xB9C790}, material='SmoothPlastic', speed=0.19},
    {name='Candy Prism', colors={0xFF9DCF,0xB4A0FF,0x83DDE8,0xFFE0A1}, material='SmoothPlastic', speed=0.25},
    {name='Holographic', colors={0x8ECAFA,0xD7A5F0,0xF6C5C5,0xA2E9CD}, material='Metal', speed=0.22, reflectance=0.22},
}
local function importWeaponSkinTextures(presets, textures)
    local names = {}
    for name, texture in pairs(textures or {}) do
        if type(name) == 'string' and type(texture) == 'string' and texture:match('^rbxassetid://%d+$') then
            table.insert(names,name)
        end
    end
    table.sort(names)
    local collisions = {}
    for _, name in ipairs(names) do collisions[name] = true end
    for _, preset in ipairs(presets) do
        preset.category = #preset.colors > 1 and 'Animated' or 'Skins'
        if collisions[preset.name] then preset.displayName = preset.name .. ' (Color)' end
    end
    for _, name in ipairs(names) do
        table.insert(presets,{name=name,category='Skins',texture=textures[name],colors={0xFFFFFF},material='SmoothPlastic'})
    end
    for _, name in ipairs(names) do
        table.insert(presets,{name=name,displayName=name .. ' (Animated)',category='Animated',texture=textures[name],
            colors={0xFFFFFF,0xFF83AF,0x8CBFFF,0x88FFE0,0xEAA0FF,0xFFE29A},material='SmoothPlastic'})
    end
end

local function prepareWeaponSkinAnimation(preset, random)
    if #preset.colors < 2 then return end
    random = random or math.random
    local track = {colors={},times={0},duration=0}
    local previous
    for i=1,48 do
        local choice = math.floor(random() * (#preset.colors - (previous and 1 or 0))) + 1
        if previous and choice >= previous then choice += 1 end
        previous = choice
        local value = preset.colors[choice]
        local color = Color3.fromRGB(math.floor(value/65536)%256,math.floor(value/256)%256,value%256)
        local h,s,v = color:ToHSV()
        track.colors[i] = Color3.fromHSV((h + (random()-0.5)*0.06)%1,
            math.clamp(s*(0.9+random()*0.1),0,1),v*(0.95+random()*0.05))
        track.duration += 0.22 + random()*0.33
        track.times[i+1] = track.duration
    end
    track.colors[49] = track.colors[1]
    preset.animation, preset.speed = track, nil
end
importWeaponSkinTextures(WEAPON_SKIN_PRESETS, ENGINE.weaponSkinTextures)
for _, preset in ipairs(WEAPON_SKIN_PRESETS) do prepareWeaponSkinAnimation(preset) end
local weaponSkins = {index=0, saved={}, owners={}, detached={}, targets={}, layers={}, nextScan=0, elapsed=0}

local function weaponSkinColor(index, now, phase)
    local preset = WEAPON_SKIN_PRESETS[index]
    if not preset then return nil end
    local track = preset.animation
    if not track then
        local value = preset.colors[1]
        return Color3.fromRGB(math.floor(value/65536)%256,math.floor(value/256)%256,value%256)
    end
    local cursor = (now + (phase or 0)*0.35) % track.duration
    local low, high = 1, #track.times-1
    while low < high do
        local middle = math.floor((low+high+1)/2)
        if track.times[middle] <= cursor then low = middle else high = middle-1 end
    end
    local t = (cursor-track.times[low])/(track.times[low+1]-track.times[low])
    return track.colors[low]:Lerp(track.colors[low+1],t*t*(3-2*t))
end

local function restoreCustomWeaponSkins(keep)
    for object, values in pairs(weaponSkins.saved) do
        if not keep or not keep[weaponSkins.owners[object]] then
            for property, value in pairs(values) do safeSet(object, property, value) end
            weaponSkins.saved[object], weaponSkins.owners[object] = nil, nil
        end
    end
    for object, entry in pairs(weaponSkins.detached) do
        if not keep or not keep[entry.owner] then
            if entry.parent.Parent then safeSet(object, 'Parent', entry.parent) end
            weaponSkins.detached[object] = nil
        end
    end
end

local function skinWeaponProperty(object, owner, property, value)
    local saved = weaponSkins.saved[object]
    if not saved then saved = {}; weaponSkins.saved[object], weaponSkins.owners[object] = saved, owner end
    if saved[property] == nil then saved[property] = object[property] end
    if object[property] ~= value then safeSet(object, property, value) end
end

local function updateCustomWeaponSkins(dt, now, force)
    local preset = WEAPON_SKIN_PRESETS[weaponSkins.index]
    if not preset then return end
    weaponSkins.elapsed += dt
    if not force and weaponSkins.elapsed < 1/30 then return end
    weaponSkins.elapsed = 0
    if force or now >= weaponSkins.nextScan then
        weaponSkins.nextScan = now + 0.25
        local targets = weaponSkins.collect and weaponSkins.collect() or {}
        restoreCustomWeaponSkins(targets)
        weaponSkins.targets = targets
        weaponSkins.layers = {}
        for part in pairs(targets) do
            local layers = {}
            weaponSkins.layers[part] = layers
            if part:IsA('MeshPart') then skinWeaponProperty(part, part, 'TextureID', preset.texture or '') end
            for _, child in ipairs(part:GetDescendants()) do
                if child:IsA('SpecialMesh') then
                    skinWeaponProperty(child, part, 'TextureId', preset.texture or '')
                    skinWeaponProperty(child, part, 'VertexColor', Vector3.new(1,1,1))
                    if preset.texture then table.insert(layers,{object=child,property='VertexColor'}) end
                elseif child:IsA('Decal') or child:IsA('Texture') then
                    skinWeaponProperty(child, part, 'Texture', preset.texture or '')
                    table.insert(layers,{object=child,property='Color3'})
                elseif child:IsA('SurfaceAppearance') then
                    if not weaponSkins.detached[child] then
                        weaponSkins.detached[child] = {parent=child.Parent, owner=part}
                    end
                    safeSet(child, 'Parent', nil)
                end
            end
        end
    end
    for part in pairs(weaponSkins.targets) do
        if part.Parent then
            local phase = 0
            for i=1,#part.Name do phase = (phase + string.byte(part.Name,i)) % 13 end
            local color = weaponSkinColor(weaponSkins.index, now, phase * 0.025)
            skinWeaponProperty(part, part, 'Color', color)
            for _, layer in ipairs(weaponSkins.layers[part] or {}) do
                if layer.object.Parent then
                    local tint = layer.property == 'VertexColor' and Vector3.new(color.R,color.G,color.B)
                        or (preset.texture and color or Color3.new(1,1,1))
                    skinWeaponProperty(layer.object,part,layer.property,tint)
                end
            end
            skinWeaponProperty(part, part, 'Material', Enum.Material[preset.material])
            skinWeaponProperty(part, part, 'Reflectance', preset.reflectance or 0)
        end
    end
end

local function setCustomWeaponSkin(index)
    index = tonumber(index) or 0
    if index % 1 ~= 0 or not WEAPON_SKIN_PRESETS[index] then index = 0 end
    weaponSkins.index = index
    if index == 0 then
        if weaponSkins.connection then weaponSkins.connection:Disconnect(); weaponSkins.connection = nil end
        restoreCustomWeaponSkins()
        weaponSkins.targets, weaponSkins.layers = {}, {}
        return
    end
    updateCustomWeaponSkins(0, os.clock(), true)
    if not weaponSkins.connection then
        weaponSkins.connection = RunService.RenderStepped:Connect(function(dt)
            updateCustomWeaponSkins(dt, os.clock(), false)
        end)
    end
end

local function clearVisualShotOrigin()
    if weaponVisual.shotState and GENV.MikuVisualShot == weaponVisual.shotState then GENV.MikuVisualShot = nil end
    weaponVisual.shotState = nil
end

local function clearWeaponVisual()
    clearVisualShotOrigin()
    weaponVisual.scale = nil
    weaponVisual.muzzleOffset = nil
    for _, connection in ipairs(weaponVisual.guards or {}) do connection:Disconnect() end
    weaponVisual.guards, weaponVisual.guarded, weaponVisual.offsets = {}, {}, {}
    if weaponVisual.activated then weaponVisual.activated:Disconnect() end
    weaponVisual.activated = nil
    if weaponVisual.folder then weaponVisual.folder:Destroy() end
    weaponVisual.folder = nil
    for _, entry in ipairs(weaponVisual.parts) do
        if entry.copy then entry.copy:Destroy() end
    end
    restoreSaved(weaponVisual.saved)
    weaponVisual.parts, weaponVisual.saved = {}, {}
    weaponVisual.tool, weaponVisual.handle = nil, nil
    weaponVisual.attackAt, weaponVisual.combo = nil, 0
    weaponVisual.fireAt, weaponVisual.aimToggle = nil, false
    weaponVisual.dirty, weaponVisual.nextScan = true, 0
    weaponVisual.externalSet, weaponVisual.externalLinks, weaponVisual.assembly, weaponVisual.nextExternalScan = {}, {}, {}, 0
    weaponVisual.firstPerson = false
end

local function restoreCloneAppearance(source, copy)
    for property, value in pairs(savedProps[source] or {}) do safeSet(copy, property, value) end
    for property, value in pairs(weaponSkins.saved[source] or {}) do safeSet(copy, property, value) end
    if source:IsA('BasePart') then
        safeSet(copy, 'LocalTransparencyModifier', 0)
    end
    local buckets = {}
    for _, child in ipairs(source:GetChildren()) do
        local key = child.ClassName .. ':' .. child.Name
        buckets[key] = buckets[key] or {}
        table.insert(buckets[key], child)
    end
    local counts = {}
    for _, child in ipairs(copy:GetChildren()) do
        local key = child.ClassName .. ':' .. child.Name
        counts[key] = (counts[key] or 0) + 1
        local original = buckets[key] and buckets[key][counts[key]]
        if original then restoreCloneAppearance(original, child) end
    end
    for appearance, entry in pairs(weaponSkins.detached) do
        if entry.parent == source then
            local ok, clone = pcall(function() return appearance:Clone() end)
            if ok and clone then clone.Parent = copy end
        end
    end
end

local function stripWeaponCopy(copy)
    -- WeldConstraint does not inherit Constraint. Keep appearance only;
    -- no cloned object may retain a physics endpoint in the live character.
    for _, d in ipairs(copy:GetDescendants()) do
        if not (d:IsA('DataModelMesh') or d:IsA('Decal') or d:IsA('Texture')
            or d:IsA('SurfaceAppearance') or d:IsA('Attachment')) then
            d:Destroy()
        end
    end
    copy.Anchored, copy.CanCollide, copy.CanTouch, copy.CanQuery = true, false, false, false
    copy.Massless = true
end

local function scaledWeaponFrame(frame, scale)
    return CFrame.new(frame.Position * scale) * frame.Rotation
end

local function scaleWeaponCopy(copy, scale)
    copy.Size *= scale
    for _, child in ipairs(copy:GetDescendants()) do
        if child:IsA('DataModelMesh') then
            child.Offset *= scale
            -- Built-in meshes already follow BasePart.Size. File meshes do not.
            if child:IsA('SpecialMesh') and child.MeshType == Enum.MeshType.FileMesh then
                child.Scale *= scale
            end
        elseif child:IsA('Attachment') then
            child.CFrame = scaledWeaponFrame(child.CFrame, scale)
        end
    end
end

local function weaponBounds(part, frame)
    local cf = frame:ToObjectSpace(part.CFrame)
    local size = part.Size * 0.5
    local x, y, z = cf.RightVector, cf.UpVector, cf.LookVector
    local half = Vector3.new(math.abs(x.X)*size.X + math.abs(y.X)*size.Y + math.abs(z.X)*size.Z,
        math.abs(x.Y)*size.X + math.abs(y.Y)*size.Y + math.abs(z.Y)*size.Z,
        math.abs(x.Z)*size.X + math.abs(y.Z)*size.Y + math.abs(z.Z)*size.Z)
    return cf.Position, half
end

local function collectExternalWeaponParts(tool, seeds)
    local morphs = Workspace:FindFirstChild('MorphAssets')
    local folder = morphs and morphs:FindFirstChild('ExternalGunVisuals')
    local parts, links = {}, {}
    local handle = tool:FindFirstChild('Handle') or weaponVisual.handle
    local remembered = weaponVisual.externalLinks or {}
    local bindings = {}
    if not folder then return {}, {} end
    local descendants = folder:GetDescendants()
    for _, part in ipairs(descendants) do
        if part:IsA('BasePart') then parts[part] = true end
    end
    local joints = tool:GetDescendants()
    for _, joint in ipairs(descendants) do table.insert(joints, joint) end
    for _, joint in ipairs(joints) do
        if joint:IsA('JointInstance') or joint:IsA('WeldConstraint') then
            local a, b = joint.Part0, joint.Part1
            local old = remembered[joint]
            -- Runtime trace: the game parks hidden external parts by clearing
            -- Part1 while Part0 remains the local Handle. Keep only a previously
            -- proven edge whose missing endpoint still owns this exact joint.
            if old and old.tool == tool and old.handle == handle then
                if a == old.a and b == nil and parts[old.b] and joint:IsDescendantOf(old.b) then b = old.b
                elseif b == old.b and a == nil and parts[old.a] and joint:IsDescendantOf(old.a) then a = old.a end
            end
            local proven = old and old.tool == tool and old.handle == handle and a == old.a and b == old.b
            local known = proven or (weaponVisual.externalSet or {})[a] or (weaponVisual.externalSet or {})[b]
            if a and b and (joint.Enabled ~= false or known)
                and (parts[a] or a:IsDescendantOf(tool)) and (parts[b] or b:IsDescendantOf(tool)) then
                links[a], links[b] = links[a] or {}, links[b] or {}
                local relative
                if joint:IsA('JointInstance') then
                    local transform = joint:IsA('Motor6D') and joint.Transform or CFrame.identity
                    relative = joint.C0 * transform * joint.C1:Inverse()
                else
                    relative = a.CFrame:ToObjectSpace(b.CFrame)
                end
                links[a][b], links[b][a] = relative, relative:Inverse()
                table.insert(bindings, {joint = joint, a = a, b = b})
            end
        end
    end
    local visited, queue, result, selected, offsets = {}, {}, {}, {}, {}
    for part in pairs(seeds) do
        if part:IsDescendantOf(tool) then
            visited[part] = true; table.insert(queue, part)
            offsets[part] = (weaponVisual.offsets or {})[part] or (handle and handle.CFrame:ToObjectSpace(part.CFrame)) or CFrame.identity
        end
    end
    local at = 1
    while at <= #queue do
        local part = queue[at]; at += 1
        for other, relative in pairs(links[part] or {}) do
            if not visited[other] then
                visited[other] = true
                offsets[other] = (weaponVisual.offsets or {})[other] or offsets[part] * relative
                table.insert(queue, other)
                if parts[other] then selected[other] = true; table.insert(result, other) end
            end
        end
    end
    if weaponVisual.tool == tool and weaponVisual.handle == handle then
        local current = {}
        for _, edge in ipairs(bindings) do
            if visited[edge.a] and visited[edge.b] then
                current[edge.joint] = {a = edge.a, b = edge.b, tool = tool, handle = handle}
            end
        end
        weaponVisual.externalLinks = current
    end
    return result, selected, offsets
end

local function collectWeaponAssembly(tool, handle)
    local parts, links, bounds, excluded = {}, {}, {}, {}
    local descendants = tool:GetDescendants()
    for _, part in ipairs(descendants) do
        if part:IsA('BasePart') then
            table.insert(parts, part)
            links[part] = {}
            local p = part
            while p and p ~= tool do
                local name = p.Name:lower()
                if containsAny(name, {'holster', 'sheathed', 'stowed', 'кобура'}) then excluded[part] = true; break end
                p = p.Parent
            end
            local pos, half = weaponBounds(part, handle.CFrame)
            bounds[part] = {pos = pos, half = half}
        end
    end
    for _, joint in ipairs(descendants) do
        if joint:IsA('JointInstance') or joint:IsA('WeldConstraint') then
            local a, b = joint.Part0, joint.Part1
            if links[a] and links[b] then links[a][b], links[b][a] = true, true end
        end
    end
    local selected, queue = {[handle] = true}, {handle}
    local at = 1
    while at <= #queue do
        local a = queue[at]; at += 1
        for _, b in ipairs(parts) do
            if not selected[b] and not excluded[b] then
                local x, y = bounds[a], bounds[b]
                local gap = x.pos - y.pos
                local half = x.half + y.half
                local dx, dy, dz = math.max(0, math.abs(gap.X)-half.X), math.max(0, math.abs(gap.Y)-half.Y), math.max(0, math.abs(gap.Z)-half.Z)
                if links[a][b] or dx*dx + dy*dy + dz*dz <= MIKU_WEAPON_POSE.geometryGap^2 then
                    selected[b] = true
                    table.insert(queue, b)
                end
            end
        end
    end
    -- Runtime dump: SlideReceiver/Trigger live outside the Tool and weld back
    -- to its Handle. Names/proximity alone are not proof of local ownership.
    local external, externalSet, offsets = collectExternalWeaponParts(tool, selected)
    for _, part in ipairs(external) do
        table.insert(parts, part)
        local parent, excludedVisual = part, false
        while parent and parent.Name ~= 'ExternalGunVisuals' do
            if containsAny(parent.Name:lower(), {'holster', 'sheathed', 'stowed', 'кобура'}) then excludedVisual = true; break end
            parent = parent.Parent
        end
        if not excludedVisual then selected[part] = true end
    end
    return parts, selected, externalSet, offsets
end

weaponSkins.collect = function()
    local targets = {}
    local character = LP.Character
    local tool = character and character:FindFirstChildOfClass('Tool')
    if not tool then return targets end
    local handle = tool:FindFirstChild('Handle') or tool:FindFirstChildWhichIsA('BasePart', true)
    if handle and handle:IsA('BasePart') then
        local parts, selected = collectWeaponAssembly(tool, handle)
        for _, part in ipairs(parts) do if selected[part] then targets[part] = true end end
    end
    if weaponVisual.tool == tool then
        for _, entry in ipairs(weaponVisual.parts) do
            if entry.copy and entry.copy.Parent then targets[entry.copy] = true end
        end
    end
    return targets
end

local function enforceWeaponSource(source, saved)
    if not source.Parent then return end
    for property, original in pairs(saved) do
        local target = original
        if not weaponVisual.firstPerson then
            if property == 'Scale' then target = Vector3.zero
            elseif property == 'Enabled' or property == 'CastShadow' then target = false
            else target = 1 end
        end
        if source[property] ~= target then safeSet(source, property, target) end
    end
end

local function saveWeaponSource(source)
    local properties
    if source:IsA('BasePart') then properties = {'LocalTransparencyModifier', 'Transparency', 'CastShadow'}
    elseif source:IsA('Decal') or source:IsA('Texture') then properties = {'Transparency'}
    elseif source:IsA('DataModelMesh') then properties = {'Scale'}
    elseif source:IsA('SurfaceGui') or source:IsA('BillboardGui') then properties = {'Enabled'} end
    for _, property in ipairs(properties or {}) do
        saveProperty(weaponVisual.saved, source, property)
        if savedProps[source] and savedProps[source][property] ~= nil then
            weaponVisual.saved[source][property] = savedProps[source][property]
        end
    end
    if #(properties or {}) == 0 then return end
    weaponVisual.guarded = weaponVisual.guarded or {}
    if weaponVisual.guarded[source] then return end
    weaponVisual.guarded[source] = true
    weaponVisual.guards = weaponVisual.guards or {}
    local writing = false
    for _, property in ipairs(properties) do
        local ok, connection = pcall(function()
            return source:GetPropertyChangedSignal(property):Connect(function()
                if writing or weaponVisual.saved[source] == nil then return end
                writing = true
                enforceWeaponSource(source, weaponVisual.saved[source])
                writing = false
            end)
        end)
        if ok then table.insert(weaponVisual.guards, connection) end
    end
end

local function syncWeaponSources(firstPerson)
    weaponVisual.firstPerson = firstPerson == true
    for source, saved in pairs(weaponVisual.saved) do
        enforceWeaponSource(source, saved)
    end
end

local function scanWeaponVisual(character, rt, now)
    local tool = character:FindFirstChildOfClass('Tool')
    rt.holdingTool = tool ~= nil
    rt.knife = tool ~= nil and (containsAny(tool.Name:lower(), {'knife', 'dagger', 'bayonet', 'нож', 'кинжал'})
        or tool:GetAttribute('WeaponType') == 'Knife')
    local hand = rt.rig.groups.armR
    if not hand or not hand.tip or not hand.mid or not hand.gripOffset or not tool then
        if weaponVisual.tool then clearWeaponVisual() end
        return
    end
    local sameTool = weaponVisual.tool == tool
    if sameTool and weaponVisual.handle and now >= (weaponVisual.nextExternalScan or 0) then
        weaponVisual.nextExternalScan = now + 0.25
        local _, current = collectExternalWeaponParts(tool, weaponVisual.assembly or {[weaponVisual.handle] = true})
        for part in pairs(current) do
            if not (weaponVisual.externalSet or {})[part] then weaponVisual.dirty = true; break end
        end
        for part in pairs(weaponVisual.externalSet or {}) do
            if not current[part] then weaponVisual.dirty = true; break end
        end
    end
    if weaponVisual.tool == tool and weaponVisual.handle and weaponVisual.handle:IsDescendantOf(tool)
        and (not weaponVisual.dirty or now < weaponVisual.nextScan) then return end
    if weaponVisual.tool == tool and now < weaponVisual.nextScan then return end
    local attackAt, combo, fireAt, aimToggle = weaponVisual.attackAt, weaponVisual.combo, weaponVisual.fireAt, weaponVisual.aimToggle
    local handle = tool:FindFirstChild('Handle') or tool:FindFirstChildWhichIsA('BasePart', true)
    local offsets = sameTool and weaponVisual.handle == handle and weaponVisual.offsets or {}
    local externalLinks = sameTool and weaponVisual.handle == handle and weaponVisual.externalLinks or {}
    clearWeaponVisual()
    weaponVisual.offsets, weaponVisual.externalLinks = offsets, externalLinks
    if sameTool then
        weaponVisual.attackAt, weaponVisual.combo, weaponVisual.fireAt, weaponVisual.aimToggle = attackAt, combo, fireAt, aimToggle
    end
    weaponVisual.tool = tool
    weaponVisual.nextScan = now + 0.25
    weaponVisual.dirty = false
    if not handle or not handle:IsA('BasePart') then
        weaponVisual.dirty = true
        return
    end
    weaponVisual.handle = handle
    weaponVisual.scale = rt.knife and 1 or MIKU_WEAPON_POSE.gunVisualScale
    local folder = Instance.new('Folder')
    folder.Name = 'SahuraWeaponVisuals'
    folder:SetAttribute('GunVisualScale', weaponVisual.scale)
    folder.Parent = Workspace
    weaponVisual.folder = folder
    weaponVisual.activated = tool.Activated:Connect(function()
        if not enabled or LP.Character ~= character or tool.Parent ~= character then return end
        local at = os.clock()
        if not rt.knife then weaponVisual.fireAt = at; return end
        if weaponVisual.attackAt and at - weaponVisual.attackAt < 0.34 then return end
        weaponVisual.combo = (weaponVisual.combo or 0) % 3 + 1
        weaponVisual.attackAt = at
    end)
    local sources, selected, externalSet, externalOffsets = collectWeaponAssembly(tool, handle)
    weaponVisual.assembly, weaponVisual.externalSet = selected, externalSet
    weaponVisual.nextExternalScan = now + 0.25
    for _, source in ipairs(sources) do
        saveWeaponSource(source)
        if selected[source] then
            local offset = weaponVisual.offsets[source] or (externalOffsets or {})[source] or handle.CFrame:ToObjectSpace(source.CFrame)
            weaponVisual.offsets[source] = offset
            local archivable = source.Archivable
            local ok, copy = pcall(function()
                source.Archivable = true
                return source:Clone()
            end)
            source.Archivable = archivable
            if ok and copy then
                restoreCloneAppearance(source, copy)
                stripWeaponCopy(copy)
                scaleWeaponCopy(copy, weaponVisual.scale)
                copy.Name = 'SahuraWeaponVisual'
                copy.CFrame = handle.CFrame * scaledWeaponFrame(offset, weaponVisual.scale)
                copy.Parent = folder
                table.insert(weaponVisual.parts, {source = source, copy = copy, offset = offset,
                    slide = containsAny(source.Name:lower(), {'slide', 'затвор'})})
            end
        end
    end
    for _, source in ipairs(tool:GetDescendants()) do saveWeaponSource(source) end
    for source in pairs(externalSet) do
        for _, visual in ipairs(source:GetDescendants()) do saveWeaponSource(visual) end
    end
    syncWeaponSources(false)
    if weaponSkins.index ~= 0 then updateCustomWeaponSkins(0, os.clock(), true) end
end

local function weaponHandFrame(arm, centerCF, cache)
    local wrist = centerCF * posedBoneFrame(arm.tip, cache)
    local elbow = centerCF * posedBoneFrame(arm.mid, cache)
    local delta = wrist.Position - elbow.Position
    if delta.Magnitude < 1e-5 then return nil end
    local up = -delta.Unit
    local side = arm.weaponRight or centerCF.RightVector
    local right = side - up * side:Dot(up)
    if right.Magnitude < 1e-4 then
        right = centerCF.LookVector - up * centerCF.LookVector:Dot(up)
    end
    right = right.Unit
    local palm = wrist:PointToWorldSpace(arm.gripOffset)
    local hand = arm.weaponHandRotation or CFrame.fromMatrix(Vector3.zero, right, up, right:Cross(up))
    return CFrame.new(palm + hand:VectorToWorldSpace(MIKU_WEAPON_POSE.gripInset)) * hand.Rotation
end

local function weaponGripRotation(realHand, handle, tool)
    local joint = realHand:FindFirstChild('RightGrip')
    if joint and joint:IsA('JointInstance') and joint.Part0 == realHand and joint.Part1 == handle then
        -- Keep the tool's authored socket orientation, not the original arm's
        -- translation/recoil animation: Miku already supplies her own pose.
        return joint.C0.Rotation * joint.C1:Inverse()
    end
    local handAttachment = realHand:FindFirstChild('RightGripAttachment')
    local toolAttachment = handle:FindFirstChild('RightGripAttachment')
    if handAttachment and handAttachment:IsA('Attachment')
        and toolAttachment and toolAttachment:IsA('Attachment') then
        return handAttachment.CFrame.Rotation * toolAttachment.CFrame:Inverse()
    end
    -- Tool.Grip is the authored handle socket. Wait for RightGrip on R6
    -- rather than guessing its missing C0 orientation during equip.
    if handAttachment and handAttachment:IsA('Attachment') then
        return handAttachment.CFrame.Rotation * tool.Grip:Inverse()
    end
    return nil
end

local function weaponMuzzleOffset()
    if weaponVisual.muzzleOffset then return weaponVisual.muzzleOffset end
    local tool, handle = weaponVisual.tool, weaponVisual.handle
    if not tool or not handle then return nil end
    for _, name in ipairs({'Muzzle', 'Barrel', 'Tip'}) do
        local source = tool:FindFirstChild(name, true)
        local frame = source and (source:IsA('BasePart') and source.CFrame
            or source:IsA('Attachment') and source.WorldCFrame)
        if frame then
            weaponVisual.muzzleOffset = weaponVisual.offsets[source] or handle.CFrame:ToObjectSpace(frame)
            return weaponVisual.muzzleOffset
        end
    end
    return nil
end

local function updateWeaponVisual(rt, character, centerCF)
    clearVisualShotOrigin()
    local handle, arm = weaponVisual.handle, rt.rig.groups.armR
    if not handle or not handle.Parent or not arm or not arm.tip or not arm.mid then return end
    local realHand = character:FindFirstChild('RightHand') or character:FindFirstChild('Right Arm')
    if not realHand then return end
    local cache = {}
    local wrist = weaponHandFrame(arm, centerCF, cache)
    if not wrist then return end
    local grip = weaponGripRotation(realHand, handle, weaponVisual.tool)
    if not grip then
        for _, entry in ipairs(weaponVisual.parts) do entry.copy.LocalTransparencyModifier = 1 end
        syncWeaponSources(false)
        return
    end
    local scale = weaponVisual.scale or 1
    local target = wrist * scaledWeaponFrame(grip, scale)
    local camera = Workspace.CurrentCamera
    local head = character:FindFirstChild('Head')
    local firstPerson = camera and head and (camera.CFrame.Position - head.Position).Magnitude < 1
    local muzzle = not firstPerson and not rt.knife and weaponVisual.tool.Parent == character and weaponMuzzleOffset() or nil
    for _, entry in ipairs(weaponVisual.parts) do
        if entry.source.Parent and entry.copy.Parent then
            local slide = entry.slide and muzzle and -muzzle.LookVector * MIKU_WEAPON_POSE.slideTravel * (rt.slideCycle or 0) or Vector3.zero
            entry.copy.CFrame = target * CFrame.new(slide * scale) * scaledWeaponFrame(entry.offset, scale)
            entry.copy.LocalTransparencyModifier = firstPerson and 1 or 0
        else
            weaponVisual.dirty = true
        end
    end
    if not firstPerson and not rt.knife and weaponVisual.tool and weaponVisual.tool.Parent == character then
        if muzzle then
            local shot = {character = character, tool = weaponVisual.tool,
                position = (target * scaledWeaponFrame(muzzle, scale)).Position, updatedAt = os.clock()}
            weaponVisual.shotState = shot
            GENV.MikuVisualShot = shot
        end
    end
    syncWeaponSources(firstPerson)
end

-- Damped angular springs. Substeps keep long frames stable. Each link
-- receives only its share of the rotation inherited down the chain.
local function updateMikuHair(rt, root, v, dt, now, squash)
    local look = root.CFrame.LookVector
    local turn = rt.lastLook and math.clamp(rt.lastLook:Cross(look).Y / dt, -6, 6) or 0
    rt.turn = turn
    rt.lastLook = look
    local steps = math.ceil(dt * 50)
    local h = dt / steps
    for key, tail in pairs(rt.rig.tails) do
        local side = tail.side or key
        local target = Vector3.new(
            math.clamp(v.Z * 0.016 - side * turn * 0.021 - 0.04 + 0.04 * rt.runBlend * math.sin(2 * rt.phase + side), -0.47, 0.10), 0,
            math.clamp(-v.X * 0.012 - turn * 0.034 + 0.026 * math.sin(now * 2 + side) + 0.036 * rt.runBlend * math.sin(rt.phase - 0.55)
                + side * (0.035 + rt.airBlend * 0.09 + squash * 1.4 + 0.13 * rt.crouch), -0.36, 0.36))
        local strength = tail.strength or 1
        local frequencyScale = 1
        if tail.kind == 'ear' then strength *= 0.22; frequencyScale = 1.7
        elseif tail.kind == 'tail' then strength *= 0.8; frequencyScale = 0.8 end
        target *= strength
        local count = tail.chain and #tail.chain or 1
        for i = 1, count do
            local link = tail.chain and tail.chain[i] or tail
            local angle, speed = link.angle or Vector3.zero, link.speed or Vector3.zero
            local frequency = (14 - 6 * i / count) * frequencyScale
            for _ = 1, steps do
                speed += ((target - angle) * frequency^2 - speed * (1.35 * frequency)) * h
                angle += speed * h
            end
            link.angle, link.speed = angle, speed
            local rotation = CFrame.Angles(angle.X / count, 0, angle.Z / count)
            if link.bone then rotateBone(link, rotation) else tail.rotation = rotation end
        end
    end
end

local function updateMikuCloth(rt, v, dt, now, pitch, squash)
    local run = rt.runBlend * (1 - rt.airBlend)
    local accel = (v - (rt.clothVelocity or v)) / dt
    rt.clothVelocity = v
    local pull = math.clamp(accel.Z / 125, -1, 1)
    local flutter = run * (math.sin(2 * rt.phase - 0.6) + 0.3 * math.sin(3 * rt.phase))
    local drag = math.clamp(v.Z / 18, -1, 1)
    local lateral = math.clamp(-v.X / 18 - rt.turn * 0.14, -1, 1)
    local lift = math.clamp(-v.Y / 55, -0.5, 1) + squash * 4
    local steps = math.ceil(dt * 55)
    local h = dt / steps
    for _, link in ipairs(rt.rig.cloth) do
        local side, depth = link.side, link.depth
        local wave = math.sin(rt.phase - depth * 0.4) * run
        local x, y, z, freq = 0, 0, 0, 16
        if link.kind == 'neck' then
            x, z = -pitch * 0.78, -math.rad(rt.tilt.Z) * 0.5
            y = math.clamp(0.019 * rt.turn - 0.07 * wave, -0.14, 0.14)
        elseif link.kind == 'spine' then
            x = 0.018 * flutter + 0.026 * pull + 0.009 * math.sin(now * 2.1)
            y, z, freq = 0.13 * wave - 0.015 * rt.turn, lateral * 0.042, 25
        elseif link.kind == 'jacket' then
            local front = link.entry.pos.Z <= 0 and 1 or -1
            local free = link.entry.pos.Y < rt.halfHeight * 0.16 and 1 or 0.24
            x = free * (0.17 * drag + 0.14 * pull + front * (0.14 * run + 0.075 * flutter + 0.12 * lift))
            y = free * (0.13 * wave - 0.03 * rt.turn)
            z = free * (0.15 * lateral + side * (0.085 * run + 0.07 * flutter + 0.12 * rt.crouch))
            freq = 19
        elseif link.kind == 'hem' then
            local front = link.entry.pos.Z <= 0
            local knee = math.max(0, -side * wave)
            local squat = side < 0 and 0.82 or 0.47
            x = drag * 0.12 + (front and (0.30 * knee + rt.crouch * squat + run * 0.14) or -0.10 * run)
                + 0.065 * flutter + 0.10 * pull
            z = lateral * 0.10 + side * (0.07 * run + lift * 0.15 + 0.11 * rt.crouch)
        elseif link.kind == 'tie' then
            x = math.max(0, -pitch + 0.06 * run + lift * 0.23 + 0.035 * wave)
            z, freq = lateral * 0.22 + wave * 0.10 + 0.018 * math.sin(now * 2.1), 13
        elseif link.kind == 'sleeve' then
            -- Cloth follows the current forearm. Limit free motion at the wrist.
            local free = link.cuff and 0.08 or 1
            local lag = link.arm and link.arm.sleeveLag or -side * wave
            x = free * (0.068 * lag + 0.04 * lift + 0.025 * flutter)
            z, freq = free * side * 0.036 * run, 24
        else
            x, z, freq = drag * 0.20 + 0.08 * wave, lateral * 0.17 + side * lift * 0.18, 12
        end
        local target = Vector3.new(x, y, z) * link.weight
        freq = math.max(9, freq - depth * 1.5)
        for _ = 1, steps do
            link.speed += ((target - link.angle) * freq^2 - link.speed * (1.5 * freq)) * h
            link.angle += link.speed * h
        end
        local rot = CFrame.Angles(link.angle.X, link.angle.Y, link.angle.Z)
        if link.kind == 'sleeve' and link.arm and link.arm.lowerPose then
            local lower = link.arm.lowerPose
            rot = lower:Inverse() * rot * lower
        end
        local pose = link.entry.inverseAxes * rot * link.entry.axes
        if link.wristChild then
            -- A cuff parented to the wrist must not inherit the palm offset.
            pose = link.inverse * link.arm.tip.bone.Transform:Inverse() * link.bind * pose
        end
        link.entry.bone.Transform = pose
    end
end

local crouchToggle = false
local function gameCrouch(obj)
    return obj and (obj:GetAttribute('Crouching') == true or obj:GetAttribute('IsCrouching') == true
        or obj:GetAttribute('Crouched') == true)
end

local function updateCrouch(rt, hum, dt)
    local active = crouchToggle or gameCrouch(hum) or gameCrouch(hum.Parent)
    local target = active and not hum.Sit and (1 - rt.airBlend) or 0
    -- Critically damped transition preserves velocity if Ctrl is tapped mid-pose.
    local offset = (rt.crouch or 0) - target
    local rate = rt.crouchRate or 0
    local omega = target > 0 and 30 or 32
    local decay = math.exp(-omega * dt)
    local step = (rate + omega * offset) * dt
    rt.crouch = math.clamp(target + (offset + step) * decay, 0, 1)
    rt.crouchRate = (rate - omega * step) * decay
end

-- Rest angles in degrees. Positive upper-arm angles leave room for sleeves.
local MIKU_UPPER_OUT, MIKU_FORE_OUT = 13, 9
local upperTrim, foreTrim, heightTrim = 0, 0, 0

-- One stride, eight equally spaced poses. Arms are opposite the same-side leg.
-- Angles are in degrees relative to vertical, before torso tilt.
local strideHip   = {23, 51, 44, 23,  5, -15, -23, -5}
local strideKnee  = {80, 66, 32, 12, 15,  24,  54, 86}
local strideArm   = {-6,-37,-54,-34, -9,  21,  39, 27}
local strideElbow = {39, 52, 64, 61, 54,  60,  72, 62}

-- Authored procedural poses, not uploaded animation IDs. Walk retains a
-- support phase; sprint has a longer stride and stronger elbow drive.
local walkHipKeys = {24, 16, 4, -11, -22, -10, 13, 27}
local walkKneeKeys = {5, 7, 9, 12, 24, 49, 42, 19}
local walkArmKeys = {-20, -13, 0, 14, 20, 13, 0, -14}
local walkElbowKeys = {10, 12, 15, 18, 17, 14, 11, 9}

local function mix(a, b, t) return a + (b - a) * t end

local function knifePose(rt, now)
    local at = weaponVisual.attackAt
    if not rt.knife or not at then return 0, 0, 0, 0 end
    local t = (now - at) / 0.46
    if t < 0 or t >= 1 then return 0, 0, 0, 0 end
    local wind = math.clamp(t / 0.24, 0, 1)
    local cut = math.clamp((t - 0.24) / 0.30, 0, 1)
    local recover = math.clamp((t - 0.54) / 0.46, 0, 1)
    local function smooth(x) return x * x * x * (x * (x * 6 - 15) + 10) end
    local weight = smooth(wind) * (1 - smooth(recover))
    local combo = weaponVisual.combo
    local swing = mix(132, combo == 3 and 102 or 34, smooth(cut))
    local fore = mix(155, combo == 3 and 105 or 69, smooth(cut))
    local follow = math.sin(math.pi * recover) * (1 - recover) * 8
    local across = (mix(-28, 33, smooth(cut)) + follow) * (combo == 2 and -1 or 1)
    return weight, math.rad(swing), math.rad(fore), math.rad(across)
end

local function stride(keys, phase)
    local i = math.floor(phase)
    local t = phase - i
    local a, b = keys[(i - 1) % 8 + 1], keys[i % 8 + 1]
    local c, d = keys[(i + 1) % 8 + 1], keys[(i + 2) % 8 + 1]
    return b + 0.5 * t * (c - a + t * (2*a - 5*b + 4*c - d + t * (3*(b-c) + d-a)))
end

-- The forward foot stays flat; the trailing heel rises as the knee goes down.
-- Solve each leg for its own segment lengths so both share one pelvis height.
local function crouchLeg(g, c, moving)
    local a, b = g.upperLength, g.lowerLength
    local length = a + b
    local stagger = c * (1 - moving)
    local forward = 0.07 * c + (g.side < 0 and 0.21 or -0.46) * stagger
    local heel = g.side > 0 and 0.075 * stagger or 0
    local sink = (0.39 - 0.13 * moving) * c^2
    local down = 1 - sink - heel
    local dist2 = (down^2 + forward^2) * length^2
    local knee = math.acos(math.clamp((dist2 - a*a - b*b) / (2*a*b), -1, 1))
    local hip = math.atan2(forward, down) + math.atan2(b * math.sin(knee), a + b * math.cos(knee))
    return hip, knee, length * sink, length * 0.055 * c, heel
end

local function directionRotation(from, to)
    local a, b = from.Unit, to.Unit
    local axis = a:Cross(b)
    local dot = math.clamp(a:Dot(b), -1, 1)
    if axis.Magnitude > 1e-6 then
        return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, dot))
    end
    if dot > 0 then return CFrame.identity end
    axis = a:Cross(Vector3.xAxis)
    if axis.Magnitude < 1e-6 then axis = a:Cross(Vector3.yAxis) end
    return CFrame.fromAxisAngle(axis.Unit, math.pi)
end

local function armEndpoint(part, name, fallback)
    local attachment = part:FindFirstChild(name)
    if attachment and attachment:IsA('Attachment') then return attachment.WorldPosition end
    return part.CFrame:PointToWorldSpace(fallback)
end

local function sourceWeaponArm(character, side)
    local name = side > 0 and 'Right' or 'Left'
    local upper = character:FindFirstChild(name .. 'UpperArm')
    local lower = character:FindFirstChild(name .. 'LowerArm')
    local hand = character:FindFirstChild(name .. 'Hand')
    local shoulder, elbow, wrist
    if upper and upper:IsA('BasePart') and lower and lower:IsA('BasePart') and hand and hand:IsA('BasePart') then
        shoulder = armEndpoint(upper, name .. 'ShoulderRigAttachment', Vector3.new(0, upper.Size.Y * 0.5, 0))
        elbow = armEndpoint(lower, name .. 'ElbowRigAttachment', Vector3.new(0, lower.Size.Y * 0.5, 0))
        wrist = armEndpoint(hand, name .. 'WristRigAttachment', Vector3.new(0, hand.Size.Y * 0.5, 0))
    else
        hand = character:FindFirstChild(name .. ' Arm')
        if not hand or not hand:IsA('BasePart') then return nil end
        shoulder = hand.CFrame:PointToWorldSpace(Vector3.new(0, hand.Size.Y * 0.5, 0))
        elbow = hand.Position
        wrist = hand.CFrame:PointToWorldSpace(Vector3.new(0, -hand.Size.Y * 0.5, 0))
    end
    local a, b = elbow - shoulder, wrist - elbow
    if a.Magnitude < 1e-5 or b.Magnitude < 1e-5 then return nil end
    return {shoulder = shoulder, wrist = wrist, upper = a.Unit,
        length = a.Magnitude + b.Magnitude, right = hand.CFrame.RightVector}
end

-- Two-bone IK in model coordinates; the game supplies the animated target
-- and elbow plane, while the imported rig supplies its own segment lengths.
local function weaponArmIK(base, target, pole, a, b)
    local delta = target - base
    if a <= 1e-5 or b <= 1e-5 or delta.Magnitude < 1e-5 then return nil end
    local direction = delta.Unit
    local distance = math.clamp(delta.Magnitude, math.abs(a - b) + 1e-6, a + b - 1e-6)
    local axis = pole - direction * pole:Dot(direction)
    if axis.Magnitude < 1e-5 then
        axis = Vector3.new(0, -1, 0) - direction * direction:Dot(Vector3.new(0, -1, 0))
    end
    if axis.Magnitude < 1e-5 then
        axis = Vector3.xAxis - direction * direction.X
    end
    local along = (a * a + distance * distance - b * b) / (2 * distance)
    local elbow = base + direction * along + axis.Unit * math.sqrt(math.max(0, a * a - along * along))
    local wrist = base + direction * distance
    return (elbow - base).Unit, (wrist - elbow).Unit
end

local function weaponEase(t)
    t = math.clamp(t, 0, 1)
    return t * t * t * (t * (t * 6 - 15) + 10)
end

-- Exact critically damped spring: stable across frame rates and long frames.
local function weaponSpring(position, velocity, target, frequency, dt)
    local offset = position - target
    local step = (velocity + offset * frequency) * dt
    local decay = math.exp(-frequency * dt)
    return target + (offset + step) * decay, (velocity - step * frequency) * decay
end

local function weaponCurve(keys, t)
    if t <= keys[1][1] then return keys[1][2] end
    for i = 2, #keys do
        if t <= keys[i][1] then
            local a, b = keys[i - 1], keys[i]
            return a[2]:Lerp(b[2], weaponEase((t - a[1]) / (b[1] - a[1])))
        end
    end
    return keys[#keys][2]
end

local reloadHandKeys = {
    {0, Vector3.zero}, {0.18, Vector3.new(-0.04, -0.17, 0.09)},
    {0.43, Vector3.new(-0.22, -0.43, 0.19)}, {0.63, Vector3.new(-0.10, -0.27, 0.14)},
    {0.79, Vector3.new(0.01, -0.12, 0.045)}, {1, Vector3.zero},
}

local function updateMikuWeaponState(rt, character, root, dt, now)
    dt = math.clamp(dt, 0, 0.1)
    rt.weaponNow = now
    local config = MIKU_WEAPON_POSE
    local active = rt.holdingTool and not rt.knife
    local tool = weaponVisual.tool
    if rt.motionTool ~= tool then
        rt.motionTool, rt.lastFireAt, rt.reloadAt = tool, nil, nil
        rt.weaponKick, rt.weaponKickRate, rt.weaponPush, rt.weaponPushRate = Vector3.zero, Vector3.zero, Vector3.zero, Vector3.zero
        rt.weaponSway, rt.weaponSwayRate, rt.lastWeaponAngles = Vector3.zero, Vector3.zero, nil
        local ok, stamp = pcall(function() return tool:GetAttribute('LastReload') end)
        rt.reloadStamp = ok and stamp or nil
    end
    rt.weaponClock = (rt.weaponClock or 0) + dt
    if active and tool then
        local ok, stamp = pcall(function() return tool:GetAttribute('LastReload') end)
        if ok and type(stamp) == 'number' and stamp ~= rt.reloadStamp then
            if type(rt.reloadStamp) == 'number' then rt.reloadAt = now end
            rt.reloadStamp = stamp
        end
    end
    local reloadTime = rt.reloadAt and (now - rt.reloadAt) / config.reloadDuration or -1
    rt.reloadPhase = active and reloadTime >= 0 and reloadTime < 1 and reloadTime or nil
    rt.reloadBlend = rt.reloadPhase and weaponEase(rt.reloadPhase / 0.16) * (1 - weaponEase((rt.reloadPhase - 0.78) / 0.22)) or 0
    local inputAllowed = UserInputService:GetFocusedTextBox() == nil
    local requested = inputAllowed and (weaponVisual.aimToggle or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2))
    -- The hidden game's low-ready arm may already point forward. It is useful
    -- for hand alignment, but must not make the head stay in an ADS lean.
    rt.headAimBlend, rt.headAimRate = weaponSpring(rt.headAimBlend or 0, rt.headAimRate or 0,
        active and requested and 1 or 0, config.aimFrequency, dt)
    rt.headAimBlend = math.clamp(rt.headAimBlend, 0, 1)
    local source = active and sourceWeaponArm(character, 1)
    if source then
        local direction = root.CFrame:VectorToObjectSpace((source.wrist - source.shoulder) / source.length)
        requested = requested or (direction.Z < -0.50 and direction.Y > -0.55)
    end
    local alpha = 1 - math.exp(-config.transitionRate * dt)
    rt.gunBlend = mix(rt.gunBlend or 0, active and 1 or 0, alpha)
    rt.aimBlend, rt.aimRate = weaponSpring(rt.aimBlend or 0, rt.aimRate or 0,
        active and requested and 1 or 0, config.aimFrequency, dt)
    rt.aimBlend = math.clamp(rt.aimBlend, 0, 1)
    local camera = Workspace.CurrentCamera
    local pitch = camera and math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1)) or 0
    rt.weaponPitch = mix(rt.weaponPitch or 0, math.clamp(pitch, -math.rad(55), math.rad(55)), alpha)
    local direction = camera and root.CFrame:VectorToObjectSpace(camera.CFrame.LookVector) or Vector3.new(0, 0, -1)
    local angles = Vector3.new(pitch, math.atan2(-direction.X, -direction.Z), 0)
    local delta = rt.lastWeaponAngles and angles - rt.lastWeaponAngles or Vector3.zero
    delta = Vector3.new(math.atan2(math.sin(delta.X), math.cos(delta.X)), math.atan2(math.sin(delta.Y), math.cos(delta.Y)), 0)
    rt.lastWeaponAngles = angles
    local inertia = Vector3.new(math.clamp(-delta.X / math.max(dt, 1e-4), -3, 3),
        math.clamp(-delta.Y / math.max(dt, 1e-4), -3, 3), 0) * (0.018 - 0.011 * rt.aimBlend)
    rt.weaponSway, rt.weaponSwayRate = weaponSpring(rt.weaponSway or Vector3.zero, rt.weaponSwayRate or Vector3.zero,
        active and inertia or Vector3.zero, 15, dt)
    local age = weaponVisual.fireAt and now - weaponVisual.fireAt or math.huge
    if active and weaponVisual.fireAt and rt.lastFireAt ~= weaponVisual.fireAt then
        rt.lastFireAt, rt.shotCount = weaponVisual.fireAt, (rt.shotCount or 0) + 1
        if age >= 0 and age < 0.25 then
            local strength = (1.12 - 0.30 * rt.aimBlend) * (1 - 0.15 * (rt.crouch or 0)) * math.exp(-age * 6)
            local impulse = config.recoilImpulse * strength
            local side = rt.shotCount % 2 == 0 and -1 or 1
            rt.weaponKickRate = (rt.weaponKickRate or Vector3.zero) + Vector3.new(impulse.X, impulse.Y * side, impulse.Z * side)
            rt.weaponPushRate = (rt.weaponPushRate or Vector3.zero) + config.pushImpulse * strength
        end
    end
    if not active then
        rt.weaponKick, rt.weaponKickRate, rt.weaponPush, rt.weaponPushRate = Vector3.zero, Vector3.zero, Vector3.zero, Vector3.zero
        rt.weaponRecoil, rt.slideCycle, rt.fireReady, rt.reloadBlend, rt.reloadPhase = 0, 0, 0, 0, nil
    else
        local kick, rate = weaponSpring(rt.weaponKick or Vector3.zero, rt.weaponKickRate or Vector3.zero, Vector3.zero, config.recoilFrequency, dt)
        rt.weaponKick, rt.weaponKickRate = Vector3.new(math.clamp(kick.X, -0.035, 0.23), math.clamp(kick.Y, -0.06, 0.06), math.clamp(kick.Z, -0.06, 0.06)), rate
        rt.weaponPush, rt.weaponPushRate = weaponSpring(rt.weaponPush or Vector3.zero, rt.weaponPushRate or Vector3.zero, Vector3.zero, config.pushFrequency, dt)
        if rt.weaponPush.Magnitude > 0.07 then rt.weaponPush = rt.weaponPush.Unit * 0.07 end
        rt.weaponRecoil = math.clamp(rt.weaponKick.X / 0.10, 0, 2.3)
        rt.slideCycle = age >= 0 and age < 0.095 and math.sin(math.pi * age / 0.095)^2 or 0
        local fireTarget = age >= 0 and age < 0.35 and 1 or 0
        rt.fireReady = mix(rt.fireReady or 0, fireTarget, 1 - math.exp(-(fireTarget > 0 and 28 or 9) * dt))
    end
    rt.weaponSprint = mix(rt.weaponSprint or 0, active and (rt.sprintBlend or 0) * (1 - rt.aimBlend) or 0, 1 - math.exp(-10 * dt))
    rt.weaponMode = not active and 'unarmed' or rt.reloadPhase and 'reload' or age >= 0 and age < 0.20 and 'fire'
        or rt.aimBlend > 0.5 and 'aim' or rt.weaponSprint > 0.5 and 'sprint' or 'low-ready'
end

local function setBoneModelFrame(entry, frame)
    local parent = entry.parent and posedBoneFrame(entry.parent, {}) or CFrame.identity
    entry.bone.Transform = (parent * entry.bind):ToObjectSpace(frame)
end

local function turnBoneToward(entry, child, direction)
    local cache = {}
    local frame = posedBoneFrame(entry, cache)
    local delta = posedBoneFrame(child, cache).Position - frame.Position
    if delta.Magnitude < 1e-5 then return false end
    local rotation = directionRotation(delta, direction)
    setBoneModelFrame(entry, CFrame.new(frame.Position) * rotation * frame.Rotation)
    return true
end

local function solveWeaponArm(g, target, pole, handRotation, weight)
    local oldUpper, oldLower, oldHand = g.boneEntry.bone.Transform, g.mid.bone.Transform, g.tip.bone.Transform
    g.tip.bone.Transform = g.palm
    local base = posedBoneFrame(g.boneEntry, {}).Position
    local upperDir, lowerDir = weaponArmIK(base, target, pole, g.upperLength, g.lowerLength)
    if not upperDir then g.tip.bone.Transform = oldHand; return end
    turnBoneToward(g.boneEntry, g.mid, upperDir)
    turnBoneToward(g.mid, g.tip, lowerDir)
    local wrist = posedBoneFrame(g.tip, {})
    setBoneModelFrame(g.tip, CFrame.new(wrist.Position) * handRotation * g.handBasis:Inverse())
    local forearm = posedBoneFrame(g.mid, {})
    g.lowerPose = forearm.Rotation * g.mid.rest.Rotation:Inverse()
    for _, sleeve in ipairs(g.sleeveRoots) do
        local old = sleeve.entry.bone.Transform
        setBoneModelFrame(sleeve.entry, forearm * g.mid.rest:ToObjectSpace(sleeve.entry.rest))
        sleeve.entry.bone.Transform = old:Lerp(sleeve.entry.bone.Transform, weight)
    end
    g.boneEntry.bone.Transform = oldUpper:Lerp(g.boneEntry.bone.Transform, weight)
    g.mid.bone.Transform = oldLower:Lerp(g.mid.bone.Transform, weight)
    g.tip.bone.Transform = oldHand:Lerp(g.tip.bone.Transform, weight)
end

local function solveWeaponPalm(g, contact, pole, hand, weight)
    local rotation = hand * g.handBasis:Inverse()
    local wrist = contact - rotation:VectorToWorldSpace(g.gripOffset or Vector3.zero)
    solveWeaponArm(g, wrist, pole, hand, weight)
end

local function mikuPalmPosition(g)
    return posedBoneFrame(g.tip, {}):PointToWorldSpace(g.gripOffset or Vector3.zero)
end

local function poseMikuWeaponTorso(rt)
    local gun, aim = rt.gunBlend or 0, weaponEase(rt.aimBlend or 0)
    local kick, reload = rt.weaponRecoil or 0, rt.reloadBlend or 0
    local attack, _, _, slash = knifePose(rt, rt.weaponNow or os.clock())
    local rotation = CFrame.Angles(math.rad(-2.5 * aim + 1.6 * kick + 2 * reload) * gun,
        (MIKU_WEAPON_POSE.stanceYaw * aim + math.rad(5) * reload) * gun + slash * attack * 0.20,
        math.rad(-1.2 * aim) * gun - attack * math.rad(2.0))
    for _, entry in ipairs(rt.rig.spines or {}) do
        entry.bone.Transform *= entry.inverseAxes * rotation * entry.axes
    end
end

local function poseMikuWeaponFingers(rt, g)
    local hold = (rt.gunBlend or 0) * (g.side > 0 and 1 or weaponEase(math.max(rt.aimBlend or 0, (rt.fireReady or 0) * 0.68)))
    local reload = g.side < 0 and (rt.reloadBlend or 0) or 0
    for _, finger in ipairs(g.fingers or {}) do
        local bend = finger.thumb and 22 or finger.trigger and g.side > 0 and 24 or 48 + finger.depth * 7
        if finger.trigger and g.side > 0 then bend += 12 * (rt.slideCycle or 0) end
        local angle = math.rad(bend) * hold * (1 - reload * 0.60)
        finger.entry.bone.Transform = CFrame.fromAxisAngle(finger.axis, angle)
    end
end

local function extendedWeaponAim(right, left, middle, aimRotation, length, supportOffset)
    local config = MIKU_WEAPON_POSE
    local origin = middle + aimRotation:VectorToWorldSpace(Vector3.new(config.aimSide, config.aimUp, 0) * length)
    local forward = aimRotation.LookVector
    local minimum, maximum = 0, math.huge
    local function limit(g, shift, bend, roll)
        if not g or not g.handBasis then return end
        local hand = aimRotation * CFrame.Angles(math.pi/2, 0, roll)
        local palm = (hand * g.handBasis:Inverse()):VectorToWorldSpace(g.gripOffset or Vector3.zero)
        local delta = origin + shift - palm - posedBoneFrame(g.boneEntry, {}).Position
        local reach = math.sqrt(g.upperLength^2 + g.lowerLength^2 + 2*g.upperLength*g.lowerLength*math.cos(bend))
        local along = delta:Dot(forward)
        local perpendicular = math.max(0, delta:Dot(delta) - along^2)
        if perpendicular >= reach^2 then maximum = math.min(maximum, config.aimForward * length); return end
        local span = math.sqrt(reach^2 - perpendicular)
        minimum, maximum = math.max(minimum, -along-span), math.min(maximum, -along+span)
    end
    local rightHand = aimRotation * CFrame.Angles(math.pi/2,0,0)
    limit(right,Vector3.zero,config.aimRightBend,0)
    limit(left,rightHand:VectorToWorldSpace(config.gripInset) + aimRotation:VectorToWorldSpace(supportOffset * length),
        config.aimLeftBend,math.rad(-12))
    local distance = maximum < math.huge and math.max(0,maximum - length*0.008) or config.aimForward * length
    if maximum < minimum then distance = config.aimForward * length end
    return origin + forward * distance
end

local function poseMikuWeaponArms(rt, root, bodyRotation)
    for _, g in ipairs(rt.rig.limbs) do g.weaponRight, g.weaponHandRotation = nil, nil end
    local weight = rt.gunBlend or 0
    local right, left = rt.rig.groups.armR, rt.rig.groups.armL
    if weight < 0.001 or not right or not right.mid then return end
    local config, aim = MIKU_WEAPON_POSE, weaponEase(rt.aimBlend or 0)
    local ready = math.max(aim, weaponEase(rt.fireReady or 0) * 0.68)
    local sprint, reload = rt.weaponSprint or 0, rt.reloadBlend or 0
    local kick, sway = rt.weaponKick or Vector3.zero, rt.weaponSway or Vector3.zero
    local time, phase = rt.weaponClock or 0, rt.phase or 0
    local rotation = root.CFrame.Rotation * bodyRotation
    local aimRotation = bodyRotation:Inverse() * CFrame.Angles((rt.weaponPitch or 0) + kick.X + sway.X,
        kick.Y + sway.Y, kick.Z)
    for _, g in ipairs(rt.rig.limbs) do
        if not g.leg and g.shoulder then
            local lift = math.rad(3 * ready - 1.5 * reload + (rt.weaponRecoil or 0) * 0.7) * weight
            g.shoulder.bone.Transform *= g.shoulder.inverseAxes * CFrame.Angles(0, -g.side * lift * 0.25, g.side * lift) * g.shoulder.axes
        end
    end
    local rightBase = posedBoneFrame(right.boneEntry, {}).Position
    local leftBase = left and left.mid and posedBoneFrame(left.boneEntry, {}).Position or rightBase
    local length = right.upperLength + right.lowerLength
    if left and left.mid then length = math.min(length, left.upperLength + left.lowerLength) end
    local middle = (rightBase + leftBase) * 0.5
    local movement = (rt.runBlend or 0) * (1 - 0.75 * aim) * (1 - 0.6 * (rt.crouch or 0))
    local breath = math.sin(time * 1.85) * 0.003 * (1 - 0.65 * aim)
    local impact = (rt.landImpulse or 0) * math.sin(math.pi * (rt.landTimer or 0) / LAND_DURATION)
    local detail = Vector3.new(math.sin(phase) * 0.009 * movement,
        breath + math.cos(phase * 2) * 0.006 * movement - impact * 0.018, math.sin(phase * 2) * 0.004 * movement)
    local supportOffset = config.supportOffset * (weaponVisual.scale or 1)
    local aimTarget = extendedWeaponAim(right,left,middle,aimRotation,length,supportOffset)
        + aimRotation:VectorToWorldSpace(((rt.weaponPush or Vector3.zero) + detail) * length)
    local actualGrip
    -- Solve right hands before support hands, including duplicate sleeve rigs.
    for _, side in ipairs({1, -1}) do
    for _, g in ipairs(rt.rig.limbs) do
        if not g.leg and g.handBasis and g.side == side then
            local base = posedBoneFrame(g.boneEntry, {}).Position
            local total = g.upperLength + g.lowerLength
            local idle = base + (Vector3.new(g.side * config.idleOut, -config.idleDrop, -config.idleForward) + detail * 0.65) * total
            local raised = aimTarget
            if g.side < 0 then raised = (actualGrip or aimTarget) + aimRotation:VectorToWorldSpace(supportOffset * length) end
            local target = idle:Lerp(raised, ready)
            local carry = middle + Vector3.new(g.side > 0 and 0.13 or -0.015, -0.31, -0.34) * length
            target = target:Lerp(carry, sprint * (1 - reload))
            local draw = 4 * weight * (1 - weight)
            target += Vector3.new(0, -0.07 * draw - 0.035 * (rt.airBlend or 0), 0.025 * draw) * length
            local pole = aimRotation:VectorToWorldSpace(Vector3.new(g.side * (0.16 - 0.05 * aim), -1, 0.24 + 0.15 * reload))
            local idleHand = CFrame.Angles(math.rad(8) + kick.X * 0.6 + sway.X, sway.Y, 0)
            local aimHand = aimRotation * CFrame.Angles(math.pi * 0.5, 0, g.side < 0 and math.rad(-12) or 0)
            local hand = idleHand:Lerp(aimHand, ready):Lerp(CFrame.Angles(math.rad(62), math.rad(-18), math.rad(12)), sprint)
            target += Vector3.new(0.01, -0.055, 0.075) * reload * length
            hand *= CFrame.Angles(math.rad(12) * reload, math.rad(-14) * reload, math.rad(-18) * reload)
            if g.side < 0 and rt.reloadPhase then
                local reloadTarget = (actualGrip or aimTarget) + aimRotation:VectorToWorldSpace(
                    (supportOffset + weaponCurve(reloadHandKeys, rt.reloadPhase)) * length)
                target = target:Lerp(reloadTarget, reload)
            end
            solveWeaponPalm(g, target, pole, hand, weight)
            if g == right then
                actualGrip = mikuPalmPosition(g) + (posedBoneFrame(g.tip, {}).Rotation * g.handBasis):VectorToWorldSpace(config.gripInset)
            end
            g.weaponHandRotation = rotation * posedBoneFrame(g.tip, {}).Rotation * g.handBasis
            poseMikuWeaponFingers(rt, g)
        end
    end
    end
end

local function weaponHeadRotation(rt, bodyRotation)
    local aim = weaponEase(rt.headAimBlend ~= nil and rt.headAimBlend or (rt.aimBlend or 0)) * (rt.gunBlend or 0)
    local rotation = CFrame.Angles((MIKU_WEAPON_POSE.headPitch + (rt.weaponPitch or 0) * 0.25) * aim
        + math.rad(0.8) * (rt.weaponRecoil or 0) * aim,
        (MIKU_WEAPON_POSE.headYaw + math.rad(-3) * (rt.reloadBlend or 0)) * aim, MIKU_WEAPON_POSE.headRoll * aim)
    bodyRotation = bodyRotation or CFrame.identity
    return bodyRotation:Inverse() * rotation * bodyRotation
end

local function poseMikuWeaponHead(rt, bodyRotation)
    local rotation = weaponHeadRotation(rt, bodyRotation)
    for _, entry in ipairs(rt.rig.heads or {}) do
        local current = posedBoneFrame(entry, {})
        -- Apply the lean in character space, then solve through the actual
        -- animated parent/helper chain instead of reusing bind-space axes.
        setBoneModelFrame(entry, CFrame.new(current.Position) * rotation * current.Rotation)
    end
end

local function poseRigidHead(rt, centerCF, bodyRotation)
    local head = rt.rig.rigidHead
    if not head then return end
    local driver = head.driver
    local inherited = driver and posedBoneFrame(driver, {}) * driver.rest:Inverse() or CFrame.identity
    local pivot = inherited * head.pivot
    local rotation = weaponHeadRotation(rt, bodyRotation)
    local delta = CFrame.new(pivot.Position) * rotation * CFrame.new(-pivot.Position) * inherited
    for _, item in ipairs(head.parts) do
        if item.part.Parent then item.part.CFrame = centerCF * delta * item.rest end
    end
end

local function followDetachedHair(rt)
    local rig = rt.rig
    if not rig.namedHead or not rig.headFollowers then return end
    local delta = posedBoneFrame(rig.namedHead, {}) * rig.namedHead.rest:Inverse()
    for _, entry in ipairs(rig.headFollowers) do
        setBoneModelFrame(entry, delta * posedBoneFrame(entry, {}))
    end
end

local function animateMikuLimbs(rt, pitch, dt, bodyRotation)
    local run, air = rt.runBlend, rt.airBlend
    local crouch = rt.crouch * (1 - air)
    local moving = math.clamp(run * 2.2, 0, 1)
    local fall = rt.fall or 0
    local drop, shift, legs = 0, 0, 0
    local lowest = math.huge
    local land = rt.landImpulse * math.sin(math.pi * rt.landTimer / LAND_DURATION) * (1 - air)
    local sprint = rt.sprintBlend or 0
    local attack, slashUpper, slashLower, slashAcross = knifePose(rt, os.clock())
    for _, g in ipairs(rt.rig.limbs) do
        for _, finger in ipairs(g.fingers or {}) do finger.entry.bone.Transform = CFrame.identity end
        local upper, lower
        local phase = rt.phase * 4 / math.pi + (g.side > 0 and 4 or 0)
        if g.leg then
            local thigh, bend, sink, back, heel = crouchLeg(g, crouch, moving)
            shift += back
            drop += sink
            legs += 1
            local strideWeight = run * (1 - 0.72 * crouch)
            local walkHip = mix(stride(walkHipKeys, phase), stride(strideHip, phase), sprint) * strideWeight + land * 19
            local walkKnee = math.max(0, mix(stride(walkKneeKeys, phase), stride(strideKnee, phase), sprint)) * strideWeight + land * 38
            local jumpHip = g.side < 0 and mix(32, 14, fall) or mix(-4, 24, fall)
            local jumpKnee = g.side < 0 and mix(43, 29, fall) or mix(12, 55, fall)
            local hip = thigh + math.rad(mix(walkHip, jumpHip, air)) - pitch
            local flex = bend + math.rad(mix(walkKnee, jumpKnee, air))
            upper = CFrame.Angles(hip, 0, 0) * g.upperRest
            lower = CFrame.Angles(hip - flex, 0, 0) * g.lowerRest
            -- Keep the sole close to level while the foot supports weight.
            local toePitch = math.rad(mix(math.max(0, walkKnee - 20) * 0.55, 19, air)) + heel * 11
            local ankle = -pitch - toePitch
            rotateBone(g.tip, lower:Inverse() * CFrame.Angles(ankle, 0, 0))
            local hipY = bodyRotation:VectorToWorldSpace(g.pivot).Y
            local ankleY = hipY - g.upperLength * math.cos(hip + pitch) - g.lowerLength * math.cos(hip + pitch - flex)
            lowest = math.min(lowest, ankleY - g.sole * math.cos(toePitch) - g.toe * math.sin(toePitch))
        else
            local pump = run * (1 - 0.73 * crouch)
            local arm = mix(stride(walkArmKeys, phase), stride(strideArm, phase), sprint) * pump - 6 * crouch + 7 * land
            local elbow = mix(3, mix(stride(walkElbowKeys, phase), stride(strideElbow, phase), sprint), pump) + 9 * crouch + 14 * land
            local breathe = math.sin((rt.weaponClock or 0) * 1.85 + g.side * 0.25) * (1 - run) * (1 - air)
            arm += breathe * 0.8
            elbow += (0.5 + breathe * 0.5) * (1 - run) * (1 - air)
            local swing = math.rad(mix(arm, mix(67, 24, fall), air)) - pitch
            local flex = math.rad(mix(elbow, mix(67, 25, fall), air))
            -- Miku's rigid cuffs need this guard. Other rigs do not need a
            -- separate sleeve branch to bend their skinned elbows normally.
            local rigid = rt.def.miku == true and #g.sleeveRoots == 0
            if rigid then
                local limited = math.min(flex, math.rad(5 + 5 * pump + 6 * air))
                swing += (flex - limited) * 0.52
                flex = limited
            end
            local fore = swing + flex
            -- Clear the wide cuff at the hem as well as the palm. Fade the
            -- constraint when the arm rises away from the skirt.
            local near = math.clamp((math.cos(swing) + math.cos(fore) - 0.95) * 1.15, 0, 1)
            local out = math.rad(MIKU_UPPER_OUT + upperTrim + 4 * near + 3 * crouch + air * (2 + 37 * fall))
            local elbowLimit = rt.halfHeight * (0.175 + 0.034 * near + 0.018 * crouch)
            local minUpper = math.asin(math.clamp((elbowLimit - g.side * g.boneEntry.pos.X) / g.upperLength, 0, 0.43))
            out = math.max(minUpper, out)
            local elbowX = g.side * g.boneEntry.pos.X + math.sin(out) * g.upperLength
            local clearance = rt.halfHeight * (0.245 + 0.073 * near + 0.02 * pump + 0.025 * crouch)
            local minOut = math.asin(math.clamp((clearance - elbowX) / g.lowerLength, 0, 0.54))
            local foreOut = math.max(math.rad(MIKU_FORE_OUT + foreTrim + 30 * air * fall), minOut)
            if rigid then
                out = math.max(out, minOut - math.rad(3))
                foreOut = math.clamp(foreOut, out - math.rad(3), out + math.rad(3))
            end
            if g.side > 0 then
                local holding = rt.weaponBlend or 0
                local aim = Workspace.CurrentCamera
                local aimPitch = aim and math.asin(math.clamp(aim.CFrame.LookVector.Y, -1, 1)) or 0
                swing = mix(swing, math.rad(rt.knife and 38 or 76) + aimPitch - pitch, holding)
                fore = mix(fore, math.rad(rt.knife and 74 or 88) + aimPitch - pitch, holding)
                out = mix(out, math.rad(8), holding)
                foreOut = mix(foreOut, math.rad(5), holding)
                swing = mix(swing, slashUpper - pitch, attack)
                fore = mix(fore, slashLower - pitch, attack)
                out = mix(out, math.rad(18), attack)
                foreOut = mix(foreOut, math.rad(12), attack)
            elseif rt.knife then
                swing = mix(swing, math.rad(34) - pitch, attack)
                fore = mix(fore, math.rad(78) - pitch, attack)
                out = mix(out, math.rad(14), attack)
                foreOut = mix(foreOut, math.rad(18), attack)
            end
            local slashYaw = g.side > 0 and slashAcross * attack or 0
            upper = CFrame.Angles(0, slashYaw, 0) * CFrame.Angles(swing, 0, g.side * out) * g.upperRest
            lower = CFrame.Angles(0, slashYaw, 0) * CFrame.Angles(fore, 0, g.side * foreOut) * g.lowerRest
            g.sleeveLag = math.clamp(((g.lastFore or fore) - fore) / (dt * 13), -1, 1)
            g.lastFore, g.lowerPose = fore, lower
            -- Keep the wrist inline with the cuff throughout the swing.
            local extension = (rigid and 0.19 or 0.14) + 0.025 * pump * (1 - air) + 0.018 * air
            g.tip.bone.Transform = CFrame.new(g.wristAxis * extension) * g.palm
            if rt.knife then
                local wristRoll = g.side > 0 and slashAcross * attack * 0.18 or math.rad(8) * attack
                g.tip.bone.Transform *= CFrame.Angles(0, 0, wristRoll)
                for _, finger in ipairs(g.fingers or {}) do
                    finger.entry.bone.Transform = CFrame.fromAxisAngle(finger.axis, math.rad(finger.thumb and 18 or 38) * (rt.weaponBlend or 0))
                end
            end
        end
        local relative = upper:Inverse() * lower
        rotateBone(g.boneEntry, upper)
        rotateBone(g.mid, relative)
        if not g.leg then
            for _, sleeve in ipairs(g.sleeveRoots) do
                sleeve.entry.bone.Transform = sleeve.inverse * relative * sleeve.bind
            end
        end
        if g.shoulder then
            local lift = math.max(0, math.sin(rt[g.key])) * (1.5 + 4.0 * run + 4.0 * rt.airBlend)
            rotateBone(g.shoulder, CFrame.Angles(0, 0, g.side * math.rad(lift)))
        end
    end
    if legs == 0 then return 0, 0 end
    return drop / legs, shift / legs, lowest
end

-- Probe the floor at a lower rate than the pose update. Never follow a
-- floor ray in flight: the character root already carries the jump arc.
local function mikuHeight(rt, root, hum, now, dt, inAir, lowest, bob, drop)
    local modelOffsetY = -0.15 -- Visual calibration; does not move the physical character.
    if not rt.floorParams then
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {hum.Parent, model}
        params.RespectCanCollide = true
        params.IgnoreWater = true
        rt.floorParams = params
        rt.floorDistance = root.Size.Y * 0.5 + hum.HipHeight
        if hum.RigType == Enum.HumanoidRigType.R6 then
            local leg = hum.Parent:FindFirstChild('Left Leg')
            rt.floorDistance += leg and leg.Size.Y or 2
        end
        rt.floorTarget = rt.floorDistance
    end
    if not inAir then
        local excluded = {hum.Parent, model}
        local morphs = Workspace:FindFirstChild('MorphAssets')
        if morphs then
            for _, obj in ipairs(morphs:GetChildren()) do
                local tag = obj:FindFirstChild('Character')
                if tag and (tag.Value == LP or tag.Value == hum.Parent or tostring(tag.Value):lower() == LP.Name:lower()) then
                    table.insert(excluded, obj)
                end
            end
        end
        rt.floorParams.FilterDescendantsInstances = excluded
        local hit = Workspace:Raycast(root.Position, Vector3.new(0, -math.max(7, rt.floorDistance + 2), 0), rt.floorParams)
        if hit and hit.Normal.Y > 0.35 and hit.Distance > root.Size.Y * 0.45 then
            if not rt.nextProbe then rt.floorDistance = hit.Distance end
            rt.floorTarget = hit.Distance
            rt.floorY = hit.Position.Y
        else
            rt.floorY = nil
        end
        rt.nextProbe = now + (rt.smoothSpeed > 0.5 and 0.055 or 0.18)
    elseif inAir then
        rt.nextProbe = nil
    end
    rt.floorDistance += (rt.floorTarget - rt.floorDistance) * (1 - math.exp(-32 * dt))
    if not inAir then
        rt.floorDistance = rt.floorY and (root.Position.Y - rt.floorY) or rt.floorTarget
    end
    local base = rt.halfHeight - rt.floorDistance - drop
    local ground = -lowest - rt.floorDistance
    -- Keep the airborne phase of a stride, without adding a second bounce
    -- during foot contact or while standing still.
    -- The old clamp forced short/reposed legs back up toward the bounding-box
    -- centre. Ground contact must be solved from the posed feet, without it.
    local planted = ground + 0.005
    return mix(planted, base + bob, rt.airBlend) + modelOffsetY + heightTrim
end

local function updateAssetAnimation(rt, root, hum)
    if rt.previewOnly then
        -- Follow the character without guessing or rewriting incomplete joints.
        model:PivotTo(root.CFrame * BASE_C0)
        return
    end
    local now = os.clock()
    local dt = math.clamp(now - (rt.lastT or now), 0, 0.1)
    rt.lastT = now
    if dt <= 0 then dt = 1 / 60 end
    local rig = rt.rig
    if not rig then return end
    local isBoneRig = rig.mode == "bones"
    if not isBoneRig and #rig.parts == 0 then return end
    local profile = rt.profile

    local vel = root.AssemblyLinearVelocity
    local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
    local vy = vel.Y
    local inAir = hum.FloorMaterial == Enum.Material.Air

    if usesHumanoidMotion(rt.def) and isBoneRig then
        scanWeaponVisual(hum.Parent, rt, now)
        rt.weaponBlend = animLerp(rt.weaponBlend or 0, rt.holdingTool and 1 or 0, 12, dt)
        updateMikuWeaponState(rt, hum.Parent, root, dt, now)
        for _, entry in ipairs(rig.heads or {}) do entry.bone.Transform = CFrame.identity end
    end

    rt.smoothSpeed = animLerp(rt.smoothSpeed, speed, 8, dt)
    rt.runBlend = animLerp(rt.runBlend, math.clamp(rt.smoothSpeed / 12, 0, 1), 8, dt)
    if usesHumanoidMotion(rt.def) then
        -- Use observed speed, not Shift: the game owns sprint activation.
        rt.sprintBlend = animLerp(rt.sprintBlend or 0, math.clamp((rt.smoothSpeed - 16) / 7, 0, 1), 9, dt)
    end
    local airRate = usesHumanoidMotion(rt.def) and (1 - math.exp(-(inAir and 22 or 16) * dt)) / dt or 10
    rt.airBlend = animLerp(rt.airBlend, inAir and 1 or 0, airRate, dt)
    if usesHumanoidMotion(rt.def) then
        -- Lift both hands on takeoff; open the arms as vertical speed reverses.
        -- Stepping off a ledge goes directly to the falling pose.
        if inAir and not rt.wasAir then
            rt.launch = math.max(0, vy)
            rt.fall = vy > 3 and 0 or 1
            rt.landTimer = 0
        end
        if inAir then
            rt.launch = math.max(rt.launch or 0, vy)
            local f = math.clamp(0.52 - vy / math.max(18, rt.launch * 1.18), 0, 1)
            rt.fall = math.max(rt.fall or 0, f * f * (3 - 2 * f))
        end
        updateCrouch(rt, hum, dt)
    end

    if inAir then
        rt.airTime = rt.airTime + dt
        rt.wasAir = true
    else
        if rt.wasAir then
            rt.landImpulse = math.clamp(math.abs(rt.lastVelY) / 60 + rt.airTime * 0.35, 0.25, 1)
            rt.landTimer = LAND_DURATION
            rt.wasAir = false
        end
        rt.airTime = 0
    end
    rt.lastVelY = vy

    if not inAir and rt.smoothSpeed > 0.4 then
        local freq = profile.runFreq * math.clamp(rt.smoothSpeed / 14, 0.4, 1.25)
        if usesHumanoidMotion(rt.def) then
            freq = mix(7.8, profile.runFreq * 1.15, rt.sprintBlend)
                * math.clamp(rt.smoothSpeed / mix(12, 23, rt.sprintBlend), 0.3, 1.35) * (1 - 0.24 * rt.crouch)
        end
        rt.phase = rt.phase + dt * freq
    end

    local squash = 0
    if rt.landTimer > 0 then
        local p = 1 - rt.landTimer / LAND_DURATION
        squash = rt.landImpulse * profile.landSquash * math.exp(-p * 5) * math.cos(p * 9)
        rt.landTimer = math.max(0, rt.landTimer - dt)
    end
    local airStretch = 0
    if inAir then
        airStretch = math.clamp(math.abs(vy) * 0.0022, 0, 0.08) * rt.airBlend
    end

    local sy = math.clamp(1 - squash + airStretch * 1.2, 0.7, 1.25)
    local sxz = math.clamp(1 + squash * 0.5 - airStretch * 0.35, 0.75, 1.25)

    local bob = 0
    if not inAir then
        bob = rt.runBlend * profile.bounce * math.abs(math.sin(rt.phase))
        bob = bob + (1 - rt.runBlend) * 0.035 * math.sin(now * 2.1)
        bob = bob - (1 - sy) * rt.halfHeight * (isBoneRig and 0.45 or 1)
    end

    local swayX = rt.runBlend * profile.sway * math.sin(rt.phase) * 0.5
    swayX = swayX + (1 - rt.runBlend) * profile.idleSway * math.sin(now * 1.2)
    local roll = -rt.runBlend * profile.roll * math.sin(rt.phase)
    local yaw = rt.runBlend * profile.twist * math.sin(rt.phase) * 0.5
    local pitchDeg = -rt.runBlend * profile.lean

    local airPitchTarget = inAir and math.clamp(vy * 0.4, -14, 10) or 0
    rt.airPitch = animLerp(rt.airPitch, airPitchTarget, 8, dt)
    pitchDeg = pitchDeg + rt.airPitch - math.max(0, squash) * 22

    local deg = math.rad
    local sinP = math.sin(rt.phase)
    local legSwing = deg(profile.legSwing)
    local armSwing = deg(profile.armSwing)
    local targetLegL = legSwing * rt.runBlend * sinP
    local targetLegR = -targetLegL
    local targetArmL = -armSwing * rt.runBlend * sinP
    local targetArmR = -targetArmL
    local armSpread = 0.06 + 0.10 * rt.runBlend

    if inAir then
        local up = vy > 0
        targetLegL = deg(up and 28 or 14)
        targetLegR = deg(up and -22 or -10)
        targetArmL = deg(profile.airArm * (up and 0.85 or 1.1))
        targetArmR = targetArmL
        armSpread = 0.34 + 0.12 * math.clamp(rt.airTime, 0, 1)
    elseif rt.landTimer > 0 then
        local li = rt.landImpulse * (rt.landTimer / LAND_DURATION)
        targetLegL = targetLegL + deg(14) * li
        targetLegR = targetLegR - deg(14) * li
        targetArmL = targetArmL + deg(22) * li
        targetArmR = targetArmR + deg(22) * li
        armSpread = armSpread + 0.45 * li
    end

    local localVel
    if usesHumanoidMotion(rt.def) then
        local c = rt.crouch
        targetLegL *= 1 - 0.60 * c
        targetLegR *= 1 - 0.60 * c
        targetArmL *= 1 - 0.65 * c
        targetArmR *= 1 - 0.65 * c
        bob *= 1 - 0.60 * c
        armSpread = deg(upperTrim) + 0.035 * rt.runBlend + 0.14 * rt.airBlend
        localVel = root.CFrame:VectorToObjectSpace(vel)
        local target = Vector3.new(
            math.clamp(math.clamp(localVel.Z / 16, -1, 1) * profile.lean * (1 - rt.airBlend) * (1 - 0.75 * c)
                + math.clamp(rt.airPitch * 0.35, -4, 3) - math.max(0, squash) * 16, -19, 7),
            0, math.clamp(-localVel.X / 16, -1, 1) * 3)
        local tilt, rate = rt.tilt or Vector3.zero, rt.tiltRate or Vector3.zero
        local steps = math.ceil(dt * 90)
        local h = dt / steps
        for _ = 1, steps do
            rate += ((target - tilt) * 144 - rate * 17) * h
            tilt += rate * h
        end
        rt.tilt, rt.tiltRate = tilt, rate
        pitchDeg = tilt.X - 18 * c + 0.45 * (1 - rt.runBlend) * math.sin(now * 2.1)
        roll += deg(tilt.Z)
        if isBoneRig then
            local impact = rt.landImpulse * math.sin(math.pi * rt.landTimer / LAND_DURATION)
            local strideLift = math.sin(rt.phase)^2
            bob = rt.halfHeight * (rt.runBlend * (0.042 * strideLift - 0.019) * (1 - 0.68 * c)
                + 0.008 * (1 - rt.runBlend) * math.sin(now * 2.1) - 0.047 * impact) * (1 - rt.airBlend)
            pitchDeg -= 6 * impact
            swayX -= rt.halfHeight * 0.025 * c * (1 - math.clamp(rt.runBlend * 2.2, 0, 1))
            yaw += 0.08 * c * (1 - rt.runBlend)
        end
        updateMikuHair(rt, root, localVel, dt, now, squash)
    end
    local angleRate = 14
    rt.legL = animLerp(rt.legL, targetLegL, angleRate, dt)
    rt.legR = animLerp(rt.legR, targetLegR, angleRate, dt)
    rt.armL = animLerp(rt.armL, targetArmL, angleRate, dt)
    rt.armR = animLerp(rt.armR, targetArmR, angleRate, dt)
    rt.armSpread = animLerp(rt.armSpread, armSpread, 10, dt)

    local height, shift = OFFSET_Y + bob, 0
    local bodyRotation = CFrame.Angles(deg(pitchDeg), yaw, roll)
    if isBoneRig and usesHumanoidMotion(rt.def) then
        local drop, lowest
        drop, shift, lowest = animateMikuLimbs(rt, deg(pitchDeg), dt, bodyRotation)
        updateMikuCloth(rt, localVel, dt, now, deg(pitchDeg), squash)
        poseMikuWeaponTorso(rt)
        poseMikuWeaponArms(rt, root, bodyRotation)
        poseMikuWeaponHead(rt, bodyRotation)
        followDetachedHair(rt)
        lowest = posedSoleHeight(rt, root.CFrame.Rotation * bodyRotation) or lowest
        if lowest then height = mikuHeight(rt, root, hum, now, dt, inAir, lowest, bob, drop) end
    end
    local centerCF = root.CFrame * CFrame.new(swayX, height, shift) * bodyRotation
    if isBoneRig and usesHumanoidMotion(rt.def) then
        -- Foot heights and floor probes are world-Y values. A tilted physical
        -- root must not rotate the vertical ground correction into X/Z.
        local offset = root.CFrame:VectorToWorldSpace(Vector3.new(swayX, 0, shift))
        centerCF = CFrame.new(root.Position + Vector3.new(offset.X, height, offset.Z))
            * root.CFrame.Rotation * bodyRotation
    end

    if isBoneRig then
        for gname, g in pairs(rig.groups) do
            if g.boneEntry and not g.mid and rt[gname] then
                local arm = gname == 'armL' or gname == 'armR'
                local spread = arm and (g.lower + g.side * rt.armSpread) or 0
                rotateBone(g.boneEntry, CFrame.Angles(rt[gname], 0, spread))
            end
        end
        model:PivotTo(centerCF)
        poseRigidHead(rt, centerCF, bodyRotation)
        if usesHumanoidMotion(rt.def) then updateWeaponVisual(rt, hum.Parent, centerCF) end
        return
    end

    for _, e in ipairs(rig.parts) do
        local cf = e.base
        local g = rig.groups[e.group]
        if g then
            local rx, rz = 0, 0
            if e.group == "legL" then
                rx = rt.legL
            elseif e.group == "legR" then
                rx = rt.legR
            elseif e.group == "armL" then
                rx = rt.armL
                rz = g.lower + (g.side or -1) * rt.armSpread
            elseif e.group == "armR" then
                rx = rt.armR
                rz = g.lower + (g.side or 1) * rt.armSpread
            end
            local tail = (e.group == "tailL" or e.group == "tailR") and rig.tails[g.side]
            if tail or rx ~= 0 or rz ~= 0 then
                local pivotCF = CFrame.new(g.pivot)
                local rot = tail and tail.rotation or CFrame.Angles(rx, 0, 0) * CFrame.Angles(0, 0, rz)
                cf = pivotCF * rot * pivotCF:Inverse() * cf
            end
        end
        local pos = cf.Position
        local newPos = Vector3.new(pos.X * sxz, pos.Y * sy, pos.Z * sxz)
        e.part.CFrame = centerCF * CFrame.new(newPos) * (cf - pos)
        if #e.meshes > 0 then
            for _, md in ipairs(e.meshes) do
                md.mesh.Scale = Vector3.new(md.base.X * sxz, md.base.Y * sy, md.base.Z * sxz)
            end
        else
            e.part.Size = Vector3.new(e.baseSize.X * sxz, e.baseSize.Y * sy, e.baseSize.Z * sxz)
        end
    end
end

local function normalizeAssetFacing(m, def, centerCF)
    m.WorldPivot = centerCF
    if def.rigSchema == "ayano" then
        -- The observed toes point along the master Part's local -Z. Use that
        -- actual import frame instead of guessing a fixed yaw for this asset.
        local ok, root = pcall(function() return m:FindFirstChild("HumanoidRootPart", true) end)
        if ok and root and root:IsA("BasePart") then
            m:PivotTo(centerCF * root.CFrame.Rotation:Inverse())
            m.WorldPivot = centerCF
        end
    end
    local yaw = def.assetYaw or 0
    if yaw ~= 0 then
        -- Normalize geometry and bone bind space together before rig discovery.
        m:PivotTo(centerCF * CFrame.Angles(0, math.rad(yaw), 0))
        m.WorldPivot = centerCF
    end
end

local function assessHumanoidRig(rt)
    local rig = rt.rig or {}
    local report = {name = rt.def.name, asset = rt.def.model, state = "rejected", bones = #(rig.bones or {}),
        mode = rig.mode or "none", chains = {}, missing = {}, secondaryChains = 0, clothBones = #(rig.cloth or {}),
        schema = rig.schema or "geometric", sharedHostMeshes = 0,
        weightsVerified = false, appearanceVerified = false}
    local function descendant(entry, ancestor)
        local parent = entry and entry.parent
        local visited = {}
        while parent and not visited[parent] do
            if parent == ancestor then return true end
            visited[parent] = true
            parent = parent.parent
        end
        return false
    end
    local function meshHost(entry)
        local object = entry and entry.bone
        while object do
            if object:IsA("MeshPart") or object:IsA("BasePart") then return object end
            object = object.Parent
        end
    end
    local used = {}
    for _, key in ipairs({"armL", "armR", "legL", "legR"}) do
        local g = rig.groups and rig.groups[key]
        local a, b, c = g and g.boneEntry, g and g.mid, g and g.tip
        local host = meshHost(a)
        local linkedHost = host and rig.schema == "ayano" and rig.sharedMeshHosts and rig.sharedMeshHosts[host]
        local valid = rig.mode == "bones" and a and b and c and a ~= b and b ~= c and a ~= c
            and not used[a] and not used[b] and not used[c] and host and host == meshHost(b) and host == meshHost(c)
            and (host:IsA("MeshPart") or linkedHost)
            and descendant(b, a) and descendant(c, b)
        if valid then
            for _, length in ipairs({(b.pos - a.pos).Magnitude, (c.pos - b.pos).Magnitude}) do
                if length ~= length or length <= 0.0001 or length == math.huge then valid = false end
            end
        end
        if valid then
            used[a], used[b], used[c] = true, true, true
            report.chains[key] = {a.bone.Name, b.bone.Name, c.bone.Name}
        else
            table.insert(report.missing, key)
        end
    end
    if #(rig.heads or {}) == 0 then table.insert(report.missing, "head/neck") end
    for _, tail in pairs(rig.tails or {}) do
        if #(tail.chain or {}) > 0 then report.secondaryChains += 1 end
    end
    for _, count in pairs(rig.sharedMeshHosts or {}) do report.sharedHostMeshes += count end
    if #report.missing == 0 then
        report.state = "structure-ready"
        report.reason = "Bone chains found; skin weights and appearance still need an in-game check"
    else
        report.reason = "Unsupported or incomplete Bone rig: " .. table.concat(report.missing, ", ")
    end
    return report
end

local function createAssetVisual(m)
    local def = MODELS[currentIndex]
    if def.requireBoneRig then
        modelRigReports[def.model] = {name = def.name, asset = def.model, state = "loading"}
    end
    local objs = loadAssetModel(def.model)
    if not objs then
        modelRigReports[def.model] = {name = def.name, asset = def.model, state = "load-failed",
            reason = "Roblox did not provide this model asset"}
        return false
    end

    for _, obj in ipairs(objs) do
        if obj and obj:IsA("Instance") then
            pcall(function() obj.Parent = m end)
        end
    end

    sanitizeLoaded(m)

    local okBox, boxCF, boxSize = pcall(function() return m:GetBoundingBox() end)
    if not okBox or not boxSize or boxSize.Y <= 0 then
        modelRigReports[def.model] = {name = def.name, asset = def.model, state = "rejected", reason = "Invalid model bounds"}
        return false
    end

    local targetHeight = manualScales[def.model] or REFERENCE_SCALE
    local factor = targetHeight / boxSize.Y
    if math.abs(factor - 1) > 0.001 then
        local okScale = pcall(function() m:ScaleTo(factor) end)
        if not okScale then
            if def.requireBoneRig then
                modelRigReports[def.model] = {name = def.name, asset = def.model, state = "rejected",
                    reason = "Roblox could not scale geometry and bone bind frames together"}
                return false
            end
            local center = boxCF.Position
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("BasePart") then
                    local rel = d.CFrame - center
                    local rot = rel - rel.Position
                    d.Size = d.Size * factor
                    d.CFrame = CFrame.new(center + rel.Position * factor) * rot
                end
            end
        end
    end

    local okBox2, boxCF2, boxSize2 = pcall(function()
        return m:GetBoundingBox()
    end)
    local finalCF = (okBox2 and boxCF2) or boxCF
    local finalSize = (okBox2 and boxSize2) or boxSize
    local centerCF = CFrame.new(finalCF.Position)
    normalizeAssetFacing(m, def, centerCF)
    assetRuntime = createAssetRuntime(m, def, centerCF, finalSize)
    if def.requireBoneRig then
        local report = assessHumanoidRig(assetRuntime)
        modelRigReports[def.model] = report
        if report.state ~= "structure-ready" then
            if def.allowIncompleteRig then
                assetRuntime.previewOnly = true
                report.state = "preview"
                report.reason = "Model loaded for rig dump; unresolved chains: " .. table.concat(report.missing, ", ")
            else
                assetRuntime = nil
                return false
            end
        end
        print("[Sahura][Model] " .. def.name .. ": " .. report.state .. " — " .. report.reason)
    end
    return true
end

local function createSahuraModel(character)
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then return nil end

    local m = Instance.new("Model")
    m.Name = "SahuraModel"
    -- Keep downloaded scripts outside the DataModel until sanitizeLoaded removes them.
    assetRuntime = nil

    local def = MODELS[currentIndex]
    if def.model then
        local ok, loaded = pcall(createAssetVisual, m)
        if not ok or not loaded then
            pcall(function() m:Destroy() end)
            assetRuntime = nil
            if not ok then
                modelRigReports[def.model] = {name = def.name, asset = def.model, state = "load-failed", reason = tostring(loaded):sub(1, 240)}
            end
            local report = modelRigReports[def.model]
            notify(report and report.reason or "Failed to load model asset")
            return nil
        end
        m.Parent = Workspace
        return m
    end

    local part = Instance.new("Part")
    part.Name = "SahuraVisualPart"
    part.Size = Vector3.new(0.01, 0.01, 0.01)
    part.Transparency = 0
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.Anchored = false
    part.CFrame = root.CFrame
    part.Parent = m

    local active = MODELS[currentIndex]
    local scale = modelScale
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.FileMesh
    mesh.MeshId = active.mesh
    mesh.TextureId = active.texture
    mesh.Scale = Vector3.new(scale, scale, scale)
    mesh.Parent = part

    local weld = Instance.new("Weld")
    weld.Name = "AnimWeld"
    weld.Part0 = root
    weld.Part1 = part
    weld.C0 = BASE_C0
    weld.Parent = part

    m.PrimaryPart = part
    m.Parent = Workspace
    return m
end

-- One world-space pulse per completed jump, independent of the moving rig.
local RING_DIAMETER, RING_DURATION = 9, 0.68
local landingConn, landingEffects

local function showLandingRing(hit)
    local up = hit.Normal
    local right = Vector3.new(0, 0, 1):Cross(up).Unit
    local plane = Instance.new('Part')
    plane.Name = 'LandingPulse'
    plane.Size = Vector3.new(RING_DIAMETER, 0.02, RING_DIAMETER)
    plane.CFrame = CFrame.fromMatrix(hit.Position + up * 0.025, right, up)
    plane.Transparency = 1
    plane.Anchored = true
    plane.CanCollide, plane.CanTouch, plane.CanQuery = false, false, false
    plane.CastShadow = false
    plane.Parent = landingEffects
    Debris:AddItem(plane, RING_DURATION + 0.05)

    local surface = Instance.new('SurfaceGui')
    surface.Face = Enum.NormalId.Top
    surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
    surface.CanvasSize = Vector2.new(512, 512)
    surface.LightInfluence = 0
    surface.AlwaysOnTop = false
    surface.Parent = plane

    local pulse = Instance.new('Frame')
    pulse.AnchorPoint = Vector2.new(0.5, 0.5)
    pulse.Position = UDim2.fromScale(0.5, 0.5)
    pulse.Size = UDim2.fromScale(0.10, 0.10)
    pulse.BackgroundTransparency = 1
    pulse.Parent = surface
    local grow = TweenInfo.new(RING_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local fade = TweenInfo.new(RING_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    local function outline(width, alpha, color, layer)
        local circle = Instance.new('Frame')
        circle.BackgroundTransparency = 1
        circle.Size = UDim2.fromScale(1, 1)
        circle.ZIndex = layer
        circle.Parent = pulse
        local corner = Instance.new('UICorner')
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = circle
        local stroke = Instance.new('UIStroke')
        stroke.Color = color
        stroke.Thickness = width
        stroke.Transparency = alpha
        stroke.Parent = circle
        TweenService:Create(stroke, fade, {Transparency = 1, Thickness = width * 0.20}):Play()
    end
    outline(24, 0.84, Color3.fromRGB(0, 208, 210), 1)
    outline(11, 0.54, Color3.fromRGB(17, 246, 222), 2)
    outline(4, 0.04, Color3.fromRGB(186, 255, 248), 3)
    TweenService:Create(pulse, grow, {Size = UDim2.fromScale(0.94, 0.94)}):Play()
end

local function watchLandings(character)
    local hum = character:FindFirstChildOfClass('Humanoid')
    if not hum then return end
    landingEffects = Instance.new('Folder')
    landingEffects.Name = 'SahuraLandingEffects'
    landingEffects.Parent = Workspace
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {character, model, landingEffects}
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local state = Enum.HumanoidStateType
    local jumped = false
    landingConn = hum.StateChanged:Connect(function(old, current)
        if current == state.Jumping then
            jumped = true
        elseif jumped and current ~= state.Freefall then
            jumped = false
            local landed = current == state.Landed or (current == state.Running and old == state.Freefall
                and hum.FloorMaterial ~= Enum.Material.Air)
            if not landed or not enabled or hum.Health <= 0 or LP.Character ~= character then return end
            local root = character:FindFirstChild('HumanoidRootPart')
            if not root then return end
            local distance = math.max(6, hum.HipHeight + root.Size.Y + 2)
            local hit = Workspace:Raycast(root.Position, Vector3.new(0, -distance, 0), params)
            if hit and hit.Normal.Y > 0.35 then showLandingRing(hit) end
        end
    end)
end

local function updateModel()
    if not enabled or not model or not model.Parent then return end

    local isAssetModel = MODELS[currentIndex].model ~= nil
    local part = not isAssetModel and model:FindFirstChild("SahuraVisualPart")
    local weld = part and part:FindFirstChild("AnimWeld")
    local char = LP.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if (not isAssetModel and not weld) or not root or not hum then return end

    if usesHumanoidMotion(MODELS[currentIndex]) then refreshHiddenAppearance() end

    local now = os.clock()
    if now - lastHide > 0.5 then
        lastHide = now
        if savedCharacter ~= char then
            restoreOriginal()
            saveOriginal(char)
        end
        hideCharacter()
    end

    if isAssetModel then
        local rig = assetRuntime and assetRuntime.rig
        if rig and (rig.mode == "bones" or #rig.parts > 0) then
            updateAssetAnimation(assetRuntime, root, hum)
        else
            model:PivotTo(root.CFrame * BASE_C0)
        end
        return
    end

    local velocity = root.AssemblyLinearVelocity
    local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
    local verticalSpeed = velocity.Y
    local t = os.clock()
    local target = BASE_C0

    if hum.FloorMaterial == Enum.Material.Air then
        local stretch = math.clamp(verticalSpeed * 0.02, -0.4, 0.4)
        target = CFrame.new(0, OFFSET_Y + stretch * 0.5, 0)
            * CFrame.Angles(math.rad(verticalSpeed * -1.5), 0, 0)
    elseif horizontalSpeed > 1 then
        local stepFrequency = 14
        local bobbing = math.sin(t * stepFrequency) * 0.15
        local tilt = math.cos(t * stepFrequency) * 0.12
        local sway = math.sin(t * (stepFrequency / 2)) * 0.2
        target = CFrame.new(0, OFFSET_Y + math.abs(bobbing), 0)
            * CFrame.Angles(math.rad(horizontalSpeed * 0.6), sway, tilt)
    else
        local breath = math.sin(t * 3) * 0.05
        target = CFrame.new(0, OFFSET_Y + breath, 0)
            * CFrame.Angles(math.sin(t * 1.5) * 0.015, 0, 0)
    end

    weld.C0 = weld.C0:Lerp(target, 0.25)
end

local modelRenderStep = 'SahuraModelLate_' .. tostring({})
local function connectModelRender()
    if not usesHumanoidMotion(MODELS[currentIndex]) then return RunService.RenderStepped:Connect(updateModel) end
    RunService:BindToRenderStep(modelRenderStep, Enum.RenderPriority.Last.Value + 20, updateModel)
    return {Disconnect = function() RunService:UnbindFromRenderStep(modelRenderStep) end}
end

local function stopRender()
    clearWeaponVisual()
    if charDescConn then charDescConn:Disconnect(); charDescConn = nil end
    if landingConn then landingConn:Disconnect(); landingConn = nil end
    if landingEffects then landingEffects:Destroy(); landingEffects = nil end
    if renderConn then
        pcall(function() renderConn:Disconnect() end)
        renderConn = nil
    end
end

local generation = 0
local function apply(character)
    if not enabled then return end
    crouchToggle = false
    character = character or LP.Character
    if not character then return end

    stopRender()
    if model then
        pcall(function() model:Destroy() end)
        model = nil
    end
    clearModels()

    restoreOriginal()
    saveOriginal(character)
    hideCharacter()

    generation += 1
    local ticket = generation
    local created = createSahuraModel(character)
    if not enabled or generation ~= ticket or LP.Character ~= character then
        if created then created:Destroy() end
        return
    end
    model = created
    if not model then
        restoreOriginal()
        return
    end

    watchLandings(character)
    charDescConn = character.DescendantAdded:Connect(function()
        weaponVisual.dirty = true
        scheduleHide()
    end)
    updateModel()
    renderConn = connectModelRender()
end

local function setEnabled(v)
    generation += 1
    enabled = v == true
    if enabled then
        startCalibration()
        apply(LP.Character)
    else
        stopRender()
        if model then
            pcall(function() model:Destroy() end)
            model = nil
        end
        restoreOriginal()
        clearModels()
    end
end

charAddedConn = LP.CharacterAdded:Connect(function(char)
    if not enabled then return end
    task.wait(0.5)
    if enabled and LP.Character == char then
        apply(char)
    end
end)

local function selectModel(index)
    index = math.clamp(index, 1, #MODELS)
    currentIndex = index
    local def = MODELS[currentIndex]
    if def.model then
        modelScale = manualScales[def.model] or REFERENCE_SCALE
    else
        local meshId = def.mesh
        modelScale = manualScales[meshId] or computedScales[meshId] or def.scale
    end
    if enabled then
        apply(LP.Character)
    end
    if not def.model then
        task.spawn(function() refreshScale(currentIndex) end)
    end
    notify("Model: " .. def.name .. " (" .. currentIndex .. "/" .. #MODELS .. ")")
end

local function cycleModel()
    local nextIndex = currentIndex + 1
    if nextIndex > #MODELS then nextIndex = 1 end
    selectModel(nextIndex)
end

local function observeMikuAimInput(input)
    if enabled and usesHumanoidMotion(MODELS[currentIndex]) and input.KeyCode == Enum.KeyCode.Q
        and assetRuntime and assetRuntime.holdingTool and not assetRuntime.knife
        and not UserInputService:GetFocusedTextBox() then
        weaponVisual.aimToggle = not weaponVisual.aimToggle
        return true
    end
    return false
end

toggleConn = UserInputService.InputBegan:Connect(function(input, processed)
    -- Q is also consumed by the game's aiming script. Observe it even when
    -- processed, while still ignoring chat/text entry and non-weapon states.
    if observeMikuAimInput(input) then return end
    if processed then return end
    if enabled and usesHumanoidMotion(MODELS[currentIndex]) and input.KeyCode == CROUCH_KEY
        and not UserInputService:GetFocusedTextBox() then
        crouchToggle = not crouchToggle
        return
    end
    if enabled and usesHumanoidMotion(MODELS[currentIndex]) and UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then
        local key = input.KeyCode
        if key == Enum.KeyCode.Left or key == Enum.KeyCode.Right then
            upperTrim = math.clamp(upperTrim + (key == Enum.KeyCode.Left and -3 or 3), -90, 90)
        elseif key == Enum.KeyCode.Up or key == Enum.KeyCode.Down then
            foreTrim = math.clamp(foreTrim + (key == Enum.KeyCode.Down and -3 or 3), -90, 90)
        elseif key == Enum.KeyCode.PageUp or key == Enum.KeyCode.PageDown then
            heightTrim = math.clamp(heightTrim + (key == Enum.KeyCode.PageUp and 0.025 or -0.025), -0.5, 0.5)
        elseif key == Enum.KeyCode.Backspace then
            upperTrim, foreTrim, heightTrim = 0, 0, 0
        else
            return
        end
        notify(string.format('Arm: %+d / Forearm: %+d / Height: %+.3f', upperTrim, foreTrim, heightTrim))
        return
    end
end)

local api = {}
function api.rigReports()
    local reports = {}
    for id, report in pairs(modelRigReports) do
        reports[id] = HttpService:JSONDecode(HttpService:JSONEncode(report))
    end
    return reports
end
function api.loadError()
    local report = modelRigReports[MODELS[currentIndex].model]
    return report and (report.state == "load-failed" or report.state == "rejected") and report.reason or nil
end
function api.weaponSkinPresets() return WEAPON_SKIN_PRESETS end
function api.weaponSkinColor(index, now) return weaponSkinColor(index, now, 0) end
function api.setWeaponSkin(index) setCustomWeaponSkin(index) end
function api.setEnabled(v)
    setEnabled(v)
end
function api.setModel(index)
    selectModel(tonumber(index) or 1)
end
function api.nextModel()
    cycleModel()
end
function api.setScale(value)
    value = tonumber(value)
    if value and value > 0 then
        local def = MODELS[currentIndex]
        if def.model then
            manualScales[def.model] = value
            modelScale = value
            if enabled then apply(LP.Character) end
        else
            local meshId = def.mesh
            manualScales[meshId] = value
            modelScale = value
            local part = model and model:FindFirstChild("SahuraVisualPart")
            local mesh = part and part:FindFirstChildOfClass("SpecialMesh")
            if mesh then
                mesh.Scale = Vector3.new(modelScale, modelScale, modelScale)
            end
        end
    end
end
function api.resetScale()
    local def = MODELS[currentIndex]
    if def.model then
        manualScales[def.model] = nil
        if enabled then apply(LP.Character) end
    else
        manualScales[def.mesh] = nil
        task.spawn(function() refreshScale(currentIndex) end)
    end
end
function api.models()
    return MODELS
end
function api.destroy()
    setCustomWeaponSkin(0)
    enabled = false
    stopRender()
    if charAddedConn then
        pcall(function() charAddedConn:Disconnect() end)
        charAddedConn = nil
    end
    if toggleConn then
        pcall(function() toggleConn:Disconnect() end)
        toggleConn = nil
    end
    if model then
        pcall(function() model:Destroy() end)
        model = nil
    end
    restoreOriginal()
    clearModels()
end

    function api.active() return enabled and model ~= nil end
    return api
end
local ui = {}
local models, track, anim, changed, removing, ended
function ui.rigReports() return models and models.rigReports() or {} end
local selected = {0, 0, 0}
local selectedSkinCategory = 'Animated'
local busy = false
local function stopDance()
    if ended then ended:Disconnect(); ended = nil end
    if track then track:Stop(0.1); track:Destroy() end
    if anim then anim:Destroy() end
    track, anim, selected[1] = nil, nil, 0
end
local function clearSkin()
    local prev = bysterCompact
    bysterCompact = nil
    if prev then pcall(prev.destroy) end
end
function ui.destroy()
    changed = nil
    if removing then removing:Disconnect(); removing = nil end
    stopDance()
    if models then models.destroy(); models = nil end
    selected[2], selected[3] = 0, 0
    selectedSkinCategory = 'Animated'
end
local function play(i)
    stopDance()
    if i == 0 then return end
    local hum = LP.Character and LP.Character:FindFirstChildOfClass('Humanoid')
    assert(hum and hum.Health > 0, 'Character unavailable')
    local id = DANCES[i].id
    if hum.RigType == Enum.HumanoidRigType.R6 then id = DANCES[i].r6 end
    assert(id, 'R6: choose Classic 1A – 3C')
    local animator = hum:FindFirstChildOfClass('Animator') or Instance.new('Animator', hum)
    anim = Instance.new('Animation')
    anim.AnimationId = 'rbxassetid://' .. id
    track = animator:LoadAnimation(anim)
    track.Priority = Enum.AnimationPriority.Action2
    track.Looped = true
    track:Play(0.12)
    selected[1] = i
    ended = track.Stopped:Connect(function()
        stopDance()
        if changed then changed(false) end
    end)
end
local function choose(k,i)
    if k == 1 then play(i); return end
    if k == 3 then models.setWeaponSkin(i); selected[3] = i; return end
    local api = models
    if selected[2] ~= 0 then api.setEnabled(false) end
    selected[2] = 0
    if i == 0 then return end
    assert(LP.Character, 'Character unavailable')
    clearSkin()
    if models ~= api then return end
    api.setModel(i)
    api.setEnabled(true)
    if models ~= api then return end
    if not api.active() then error(api.loadError() or 'Model unavailable') end
    selected[2] = i
end
local function lockedTheme(holder)
    local theme = {dark=Color3.fromRGB(20,20,20), row=Color3.fromRGB(26,26,26),
        ink=Color3.fromRGB(200,205,224), accent=Color3.fromRGB(74,116,224),
        blue=Color3.fromRGB(42,84,200), muted=Color3.fromRGB(106,112,138), line=Color3.fromRGB(29,29,36),
        font=Enum.Font.Code, textSize=12}
    local root = holder
    while root.Parent and not root.Parent:IsA('ScreenGui') do root = root.Parent end
    -- Reuse the loaded native Aim/menu font, including optional ProggyClean.
    -- No new font download or guessed asset ID is needed.
    pcall(function()
        for _, object in ipairs(root:GetDescendants()) do
            if object:IsA('TextLabel') then
                local family = tostring(object.FontFace.Family):lower()
                local proggy = family:find('proggy',1,true) ~= nil
                if proggy or object.Font == Enum.Font.Code then
                    theme.fontFace, theme.textSize = object.FontFace, object.TextSize
                    if proggy then break end
                end
            end
        end
    end)
    return theme
end

function ui.attach(holder, new, showSkins)
    if not models then models = buildModels() end
    if not removing then removing = LP.CharacterRemoving:Connect(function()
        stopDance()
        if changed then changed(false) end
    end) end
    local data = {DANCES, models.models(), models.weaponSkinPresets()}
    local titles = {'Emotes', 'Models'}
    local theme = lockedTheme(holder)
    local dark, row, ink, accent = theme.dark, theme.row, theme.ink, theme.accent
    local blue, muted = theme.blue, theme.muted
    local rawNew = new
    local remap = {{Color3.fromRGB(15,16,20),dark},{Color3.fromRGB(32,35,44),row},
        {Color3.fromRGB(224,229,244),ink},{Color3.fromRGB(138,177,255),accent},
        {Color3.fromRGB(166,175,199),muted},{Color3.fromRGB(43,46,58),theme.line}}
    new = function(class, props, parent)
        props = table.clone(props)
        local textObject = class == 'TextLabel' or class == 'TextButton' or class == 'TextBox'
        if textObject then
            props.Font, props.TextSize = theme.font, theme.textSize
        elseif class == 'UICorner' then props.CornerRadius = UDim.new(0,0) end
        for _, property in ipairs({'BackgroundColor3','TextColor3','Color','ScrollBarImageColor3'}) do
            for _, colors in ipairs(remap) do
                if props[property] == colors[1] then props[property] = colors[2]; break end
            end
        end
        local object = rawNew(class,props,parent)
        if textObject and theme.fontFace then object.FontFace = theme.fontFace end
        return object
    end
    local function button(parent,x,y,w,text,z)
        local b = new('TextButton',{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,27),BackgroundColor3=row,BorderSizePixel=0,Font=theme.font,TextSize=theme.textSize,TextColor3=ink,Text=text,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=z},parent)
        new('UIStroke',{Color=theme.line,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},b)
        new('UIGradient',{Color=ColorSequence.new(Color3.new(1,1,1),Color3.new(0.14,0.14,0.14)),Rotation=90},b)
        return b
    end
    local function label(parent,x,y,w,text,color,size)
        return new('TextLabel',{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,20),BackgroundTransparency=1,
            Text=text,TextColor3=color,Font=theme.font,TextSize=theme.textSize,TextXAlignment=Enum.TextXAlignment.Left},parent)
    end
    local functionsPage = new('ScrollingFrame',{Name='LockedFunctions',Position=UDim2.fromOffset(0,44),
        Size=UDim2.new(1,0,1,-44),BackgroundTransparency=1,BorderSizePixel=0,
        CanvasSize=UDim2.fromOffset(0,286),CanvasPosition=Vector2.zero,ScrollingEnabled=true,
        ScrollingDirection=Enum.ScrollingDirection.Y,ElasticBehavior=Enum.ElasticBehavior.Never,
        ScrollBarThickness=2,ScrollBarImageColor3=accent},holder)
    local skinsPage = new('Frame',{Name='CustomWeaponSkinPage',Position=UDim2.fromOffset(0,44),
        Size=UDim2.new(1,0,1,-44),BackgroundTransparency=1,Visible=false},holder)
    local functionsTab = button(holder,6,8,164,'Functions',3)
    local skinsTab = button(holder,180,8,314,'Custom skin weapon',3)
    local popup, open
    functionsTab.Name, skinsTab.Name = 'FunctionsCategory', 'CustomSkinWeaponCategory'
    local function showCategory(skins)
        functionsPage.Visible, skinsPage.Visible = not skins, skins
        functionsTab.BackgroundColor3 = skins and row or blue
        skinsTab.BackgroundColor3 = skins and blue or row
        if popup then popup.Visible = false end
        open = nil
    end
    functionsTab.Activated:Connect(function() showCategory(false) end)
    skinsTab.Activated:Connect(function() showCategory(true) end)
    showCategory(false)
    local animatedTab = button(skinsPage,6,0,238,'Animated',2)
    local staticTab = button(skinsPage,254,0,234,'Skins',2)
    animatedTab.Name, staticTab.Name = 'AnimatedSkinCategory', 'StaticSkinCategory'
    local skinStatus = label(skinsPage,10,35,365,'Choose a skin',accent,12)
    local skinReset = button(skinsPage,390,32,98,'Off / Reset',2)
    local skinList = new('ScrollingFrame',{Name='WeaponSkinPresets',Position=UDim2.fromOffset(6,66),
        Size=UDim2.new(1,-12,1,-72),BackgroundTransparency=1,BorderSizePixel=0,
        ScrollBarThickness=4,ScrollBarImageColor3=accent,ScrollingDirection=Enum.ScrollingDirection.Y,
        CanvasSize=UDim2.fromOffset(0,0)},skinsPage)
    local skinButtons, pick = {}, nil
    local function showSkinCategory(category)
        selectedSkinCategory = category
        animatedTab.BackgroundColor3 = category == 'Animated' and blue or row
        staticTab.BackgroundColor3 = category == 'Skins' and blue or row
        skinList:ClearAllChildren()
        skinButtons = {}
        local shown = 0
        for i,preset in ipairs(data[3]) do
            if preset.category == category then
                local x, y = shown%3*162, math.floor(shown/3)*38
                local b = button(skinList,x,y,156,preset.displayName or preset.name,2)
                b.Name = 'WeaponSkinPreset'
                b.Size = UDim2.fromOffset(156,32)
                b.BackgroundColor3 = selected[3] == i and blue or row
                b.TextXAlignment = Enum.TextXAlignment.Left
                new('UIPadding',{PaddingLeft=UDim.new(0,6),PaddingRight=UDim.new(0,4)},b)
                skinButtons[i] = b
                b.Activated:Connect(function() if pick then pick(3,i) end end)
                shown += 1
            end
        end
        skinList.CanvasSize = UDim2.fromOffset(0,math.ceil(shown/3)*38)
        skinList.CanvasPosition = Vector2.zero
    end
    animatedTab.Activated:Connect(function() showSkinCategory('Animated') end)
    staticTab.Activated:Connect(function() showSkinCategory('Skins') end)
    showSkinCategory(selectedSkinCategory)
    skinReset.Activated:Connect(function() if pick then pick(3,0) end end)
    local function section(x,y,w,h,title)
        local frame = new('Frame',{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundColor3=dark,BorderSizePixel=0},functionsPage)
        new('UIStroke',{Color=Color3.fromRGB(43,46,58)},frame)
        new('UIGradient',{Color=ColorSequence.new(Color3.new(1,1,1),Color3.new(0,0,0)),Rotation=90},frame)
        new('Frame',{Position=UDim2.fromOffset(1,25),Size=UDim2.new(1,-2,0,1),BackgroundColor3=theme.line,BorderSizePixel=0},frame)
        label(frame,10,6,w-20,title,ink,14)
        return frame
    end
    local avatar = section(6,110,488,90,'Avatar Changer')
    local hint = label(avatar,10,32,338,'Browse the catalog and preview your outfit.',muted,12)
    label(avatar,10,55,338,'Hide hair   /   Headless   /   Korblox',accent,12)
    local launch = button(avatar,358,32,118,'Open editor',2)
    launch.BackgroundColor3 = blue
    local modal, body
    local function closeEditor()
        if modal then modal:Destroy(); modal, body = nil, nil end
    end
    avatar.Destroying:Connect(closeEditor)
    popup = new('Frame',{Name='Options',Visible=false,Active=true,Size=UDim2.fromOffset(240,222),BackgroundColor3=dark,BorderSizePixel=0,ZIndex=15},holder)
    new('UICorner',{CornerRadius=UDim.new(0,6)},popup)
    new('UIStroke',{Color=accent,Transparency=0.5},popup)
    local list = new('ScrollingFrame',{Position=UDim2.fromOffset(4,4),Size=UDim2.fromOffset(232,177),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,ScrollBarImageColor3=accent,ScrollingDirection=Enum.ScrollingDirection.Y,ZIndex=16},popup)
    local heads = {}
    functionsPage:GetPropertyChangedSignal('CanvasPosition'):Connect(function()
        open, popup.Visible = nil, false
        if changed then changed(false) end
    end)
    button(popup,4,187,232,'Cancel',16).Activated:Connect(function()
        open, popup.Visible = nil, false
        if changed then changed(false) end
    end)
    local function refresh(rebuild)
        if not holder.Parent then return end
        for k,b in ipairs(heads) do
            local item = data[k][selected[k]]
            b.Text = (item and item.name or 'Off') .. (open == k and '   ▴' or '   ▾')
            b.TextColor3 = (item or open == k) and accent or ink
        end
        local skin = data[3][selected[3]]
        skinStatus.Text = skin and ('Selected: ' .. (skin.displayName or skin.name)) or 'Off / choose Animated or Skins'
        for i,b in pairs(skinButtons) do b.BackgroundColor3 = selected[3] == i and blue or row end
        if not rebuild then return end
        if selected[2] ~= 0 then
            closeEditor()
            hint.Text = 'Turn off the active model to edit your avatar.'
            launch.Text = 'Model active'
            launch.BackgroundColor3 = row
        else
            hint.Text = 'Browse the catalog and preview your outfit.'
            launch.Text = 'Open editor'
            launch.BackgroundColor3 = blue
            if not modal then
                -- The page CanvasGroup clips children. Mount beside it under the scaled menu root.
                local root = holder
                while root.Parent and not root.Parent:IsA('ScreenGui') do root = root.Parent end
                if not root.Parent then return end
                modal = new('Frame',{Name='AvatarChanger',Visible=false,Active=true,Size=UDim2.fromScale(1,1),
                    BackgroundColor3=dark,BorderSizePixel=0,ZIndex=200},root)
                new('UIStroke',{Color=blue},modal)
                label(modal,30,9,300,'Avatar Changer',ink,16)
                button(modal,458,6,74,'Close',2).Activated:Connect(function() modal.Visible = false end)
                body = new('Frame',{Position=UDim2.fromOffset(30,42),Size=UDim2.fromOffset(500,312),BackgroundTransparency=1},modal)
                showSkins(body)
            end
        end
    end
    launch.Activated:Connect(function()
        if busy or not modal then return end
        open, popup.Visible = nil, false
        refresh(false)
        modal.Visible = true
    end)
    changed = refresh
    pick = function(k,i)
        if busy or changed ~= refresh then return end
        open, popup.Visible, busy = nil, false, true
        if heads[k] then heads[k].Text = 'Loading...' end
        local ok, err = pcall(choose,k,i)
        if not ok then
            if k == 1 then stopDance()
            elseif k == 3 then pcall(models.setWeaponSkin,0); selected[3] = 0
            elseif models then pcall(models.setEnabled,false); selected[2] = 0 end
            warn('[Locked] ' .. tostring(err))
        end
        busy = false
        if changed then changed(k == 2) end
        if not ok and holder.Parent then
            if heads[k] then heads[k].Text = 'Unavailable · choose another  ▾'
            else skinStatus.Text = 'Skin unavailable · choose another' end
        end
    end
    local function openOptions(k,x,yPosition)
        if busy then return end
        if open == k then open = nil; popup.Visible = false; refresh(false); return end
        open = k
        refresh(false)
        list:ClearAllChildren()
        popup.Position = UDim2.fromOffset(x,36)
        popup.Visible = true
        local hum = LP.Character and LP.Character:FindFirstChildOfClass('Humanoid')
        local r6 = hum and hum.RigType == Enum.HumanoidRigType.R6
        local items, y, focus = data[k], 0, 0
        for i=0,#items do
            if i == 0 or k ~= 1 or not r6 or items[i].r6 then
                local b = button(list,0,y,225,i == 0 and 'Off' or items[i].name,17)
                if selected[k] == i then b.TextColor3 = accent; focus = y end
                b.Activated:Connect(function() pick(k,i) end)
                y += 30
            end
        end
        list.CanvasSize = UDim2.fromOffset(0,y)
        list.CanvasPosition = Vector2.new(0,math.clamp(focus-75,0,math.max(0,y-177)))
    end
    for k=1,2 do
        local x = 6 + (k-1)*248
        local card = section(x,8,240,92,titles[k])
        label(card,10,29,220,k == 1 and 'Choose a looping animation' or 'Replace your local avatar',muted,12)
        heads[k] = button(card,10,54,186,'',2)
        button(card,200,54,30,'×',2).Activated:Connect(function() pick(k,0) end)
        heads[k].Activated:Connect(function()
            openOptions(k,x,52)
        end)
    end
    local cameraOK, cameraError = pcall(cameraStretch.attach,functionsPage,new,theme)
    if not cameraOK then warn('[Locked][Camera stretch] ' .. tostring(cameraError)) end
    refresh(true)
end
return ui
end)()

-- Local cosmetic studio. No targeting, remote calls or executor hooks.
local cosmeticStudio = (function()
    local S = {afterimage=false, footsteps=false, ribbons=false, orbit=false, wings=false,
        weather=1, spawn=false, landing=false, crosshair=1, weapon=false, arms=false,
        weaponMaterial=1, offset=false, x=0, y=0, z=0, cinema=1, vignette=false,
        bars=false, menu=false, intensity=1, wingStyle=1, wingScale=1, wingMotion=.8,
        halo=false, feathers=false, wingAuto=true}
    Config.studio = S
    local api, cons, fading, decorations, ribbonObjects = {}, {}, {}, {}, {}
    local orbitParts, wingParts, fallingFeathers = {}, {}, {}
    local haloPart, mountBody, mountHead, wingOpen, wasAirborne
    local lastFeather, featherSide = -100, 1
    local folder, gui, weatherPart, emitter, rig, humanoid, stateConn, fallConn, lastPos
    local rainDrops = {}
    local lastGhost, lastStep, lastScan = 0, 0, 0
    local color = Color3.fromRGB(110, 235, 230)
    local pink = Color3.fromRGB(255, 135, 205)
    local savedParts = setmetatable({}, {__mode='k'})
    local viewModel, viewApplied, viewBase, viewTime
    local grading, rays, bloom, oldLighting, preset
    local cinemaTweens = {}
    local menuRoot, menuLayer
    local SPARK = 'rbxasset://textures/particles/sparkles_main.dds'
    local SMOKE = 'rbxasset://textures/particles/smoke_main.dds'
    local tweenService = game:GetService('TweenService')
    local random = Random.new()
    local stoppedStudio = false
    local clickAt = -100
    local function new(class, props, parent)
        local o = Instance.new(class)
        for k,v in pairs(props or {}) do o[k] = v end
        o.Parent = parent
        return o
    end
    local function own(o) decorations[#decorations+1] = o; return o end
    local function clear(list)
        for _,o in ipairs(list) do o:Destroy() end
        table.clear(list)
    end
    local function part(parent, size, cf, tint, material)
        return new('Part',{Shape=Enum.PartType.Ball,Size=size,CFrame=cf,Color=tint or color,Material=material or Enum.Material.Neon,
            Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,CastShadow=false},parent)
    end
    local function fade(o, life, alpha, expand)
        fading[#fading+1] = {o=o,born=clock(),life=life,alpha=alpha or 0,size=o.Size,expand=expand or 0}
        o.Transparency = alpha or 0
        while #fading > 220 do table.remove(fading,1).o:Destroy() end
    end
    local function burst(position, count, power)
        local anchor=part(folder,Vector3.new(.1,.1,.1),CFrame.new(position),color)
        anchor.Transparency=1
        local sparks=new('ParticleEmitter',{Texture=SPARK,Enabled=false,Rate=0,
            Lifetime=NumberRange.new(.45,.9),Speed=NumberRange.new(power*.35,power),
            SpreadAngle=Vector2.new(180,180),Drag=3,Acceleration=Vector3.new(0,-3,0),
            LightEmission=.85,LightInfluence=0,Color=ColorSequence.new(color,pink),
            Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.04),NumberSequenceKeypoint.new(.15,.22),NumberSequenceKeypoint.new(1,0)}),
            Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.08,.1),NumberSequenceKeypoint.new(1,1)})},anchor)
        sparks:Emit(count)
        local mist=new('ParticleEmitter',{Texture=SMOKE,Enabled=false,Rate=0,
            Lifetime=NumberRange.new(.6,1.1),Speed=NumberRange.new(.4,1.4),SpreadAngle=Vector2.new(180,180),
            LightEmission=.25,Color=ColorSequence.new(color,pink),Rotation=NumberRange.new(0,360),RotSpeed=NumberRange.new(-25,25),
            Size=NumberSequence.new(.25,2.5),Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.2,.88),NumberSequenceKeypoint.new(1,1)})},anchor)
        mist:Emit(5)
        fading[#fading+1]={o=anchor,born=clock(),life=1.2,alpha=1,size=anchor.Size,expand=0}
    end
    local function groundSeal(base)
        local anchor=part(folder,Vector3.new(1.3,.02,1.3),base,color)
        anchor.Transparency=1
        local surface=new('SurfaceGui',{Face=Enum.NormalId.Top,CanvasSize=Vector2.new(256,256),
            SizingMode=Enum.SurfaceGuiSizingMode.FixedSize,LightInfluence=0,AlwaysOnTop=false},anchor)
        local group=new('CanvasGroup',{Size=UDim2.fromScale(1,1),BackgroundTransparency=1},surface)
        local function ring(diameter,thickness,alpha)
            local f=new('Frame',{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
                Size=UDim2.fromScale(diameter,diameter),BackgroundTransparency=1},group)
            new('UICorner',{CornerRadius=UDim.new(1,0)},f)
            new('UIStroke',{Color=pink,Thickness=thickness,Transparency=alpha},f)
        end
        ring(.78,9,.92); ring(.78,2,.12); ring(.62,1,.5)
        for i=0,5 do
            local a=i*pi/3
            local f=new('Frame',{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5+cos(a)*.29,.5+sin(a)*.29),
                Size=UDim2.fromOffset(2,12),Rotation=math.deg(a)+90,BorderSizePixel=0,BackgroundColor3=color},group)
            new('UICorner',{CornerRadius=UDim.new(1,0)},f)
        end
        local dot=new('Frame',{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
            Size=UDim2.fromScale(.1,.1),Rotation=45,BorderSizePixel=0,BackgroundColor3=Color3.fromRGB(230,255,255)},group)
        new('UICorner',{CornerRadius=UDim.new(.3,0)},dot)
        fading[#fading+1]={o=anchor,born=clock(),life=1.65,alpha=1,size=anchor.Size,expand=.12,group=group}
    end
    local function restoreView()
        if viewModel and viewModel.Parent and viewApplied and viewModel:GetPivot() == viewApplied then
            viewModel:PivotTo(viewBase)
        end
        viewApplied, viewBase = nil, nil
    end
    local function restoreParts()
        for p,v in pairs(savedParts) do
            if p.Parent then
                if p.Color == v.appliedColor then p.Color = v.color end
                if p.Material == v.appliedMaterial then p.Material = v.material end
            end
            savedParts[p] = nil
        end
    end
    local function resetCharacter()
        if stateConn then stateConn:Disconnect(); stateConn=nil end
        if fallConn then fallConn:Disconnect(); fallConn=nil end
        clear(decorations); clear(ribbonObjects)
        for _,f in ipairs(fallingFeathers) do f.model:Destroy() end
        table.clear(fallingFeathers); table.clear(orbitParts); table.clear(wingParts)
        haloPart, mountBody, mountHead, wingOpen, wasAirborne = nil,nil,nil,nil,nil
        lastFeather=-100
        rig, humanoid, lastPos = nil,nil,nil
    end
    local function bindCharacter(ch, hum, root)
        resetCharacter()
        rig, humanoid = ch, hum
        if S.spawn then burst(root.Position,28,7) end
        local minVelocity = 0
        stateConn = hum.StateChanged:Connect(function(_,state)
            if state == Enum.HumanoidStateType.Freefall then minVelocity = root.AssemblyLinearVelocity.Y end
            if state == Enum.HumanoidStateType.Landed and S.landing then
                local strength = math.clamp(-minVelocity/35,.4,2)
                burst(root.Position-Vector3.new(0,hum.HipHeight+root.Size.Y/2,0),math.floor(12*strength),5*strength)
            end
        end)
        fallConn = RunService.Heartbeat:Connect(function()
            if rig == ch and root.Parent and hum:GetState() == Enum.HumanoidStateType.Freefall then
                minVelocity = math.min(minVelocity,root.AssemblyLinearVelocity.Y)
            end
        end)
    end
    local wingNames = {'Seraph feathers','Eclipse membrane','Astral ribbons'}
    local function triangle(parent,a,b,c,tint,alpha)
        local ab,ac,bc=b-a,c-a,c-b
        if ab:Dot(ab)>ac:Dot(ac) and ab:Dot(ab)>bc:Dot(bc) then
            a,c=c,a
        elseif ac:Dot(ac)>ab:Dot(ab) and ac:Dot(ac)>bc:Dot(bc) then
            a,b=b,a
        end
        ab,ac,bc=b-a,c-a,c-b
        local normal=ac:Cross(ab)
        if normal.Magnitude<1e-5 or bc.Magnitude<1e-5 then return end
        local right,back=normal.Unit,bc.Unit
        local up=back:Cross(right).Unit
        local height=math.abs(ab:Dot(up))
        for _,v in ipairs({{(a+b)*.5,right,back,math.abs(ab:Dot(back))},
            {(a+c)*.5,-right,-back,math.abs(ac:Dot(back))}}) do
            if v[4]>.001 then
                new('WedgePart',{Size=Vector3.new(.025,height,v[4]),CFrame=CFrame.fromMatrix(v[1],v[2],up,v[3]),
                    Color=tint,Material=Enum.Material.SmoothPlastic,Transparency=alpha,
                    Anchored=true,CanCollide=false,CanTouch=false,CanQuery=false,CastShadow=false},parent)
            end
        end
    end
    local function curve(parent,a,b,c,d,tint,width,alpha)
        -- Attachment X axes are the two cubic-Bezier endpoint tangents.
        local host=new('Part',{Size=Vector3.new(.05,.05,.05),Transparency=1,Anchored=true,
            CanCollide=false,CanTouch=false,CanQuery=false,CastShadow=false},parent)
        local function tangentFrame(p,delta)
            local x=delta.Unit
            local z=x:Cross(Vector3.new(0,0,1))
            if z.Magnitude<.01 then z=x:Cross(Vector3.new(0,1,0)) end
            z=z.Unit
            return CFrame.fromMatrix(p,x,z:Cross(x).Unit,z)
        end
        local at0=new('Attachment',{CFrame=tangentFrame(a,b-a)},host)
        local at1=new('Attachment',{CFrame=tangentFrame(d,d-c)},host)
        return new('Beam',{Attachment0=at0,Attachment1=at1,CurveSize0=(b-a).Magnitude,CurveSize1=(d-c).Magnitude,
            Width0=width,Width1=width*.15,FaceCamera=true,Segments=24,LightEmission=.8,LightInfluence=0,
            Color=ColorSequence.new(tint,pink),Transparency=NumberSequence.new(alpha,math.min(.95,alpha+.25))},host)
    end
    local function mountModel(model,body,offset)
        -- Physical joints follow the animated torso/head without a one-frame world-pivot chase.
        -- Build at the authored origin, place once, then release every part before joining the rig.
        local anchor=new('Part',{Name='StudioAnchor',Size=Vector3.new(.05,.05,.05),CFrame=CFrame.new(),
            Transparency=1,Anchored=true,Massless=true,RootPriority=-127,
            CanCollide=false,CanTouch=false,CanQuery=false,CastShadow=false},model)
        model.PrimaryPart=anchor
        model:PivotTo(body.CFrame*offset)
        for _,p in ipairs(model:GetDescendants()) do
            if p:IsA('BasePart') then
                p.Massless=true; p.RootPriority=-127
                if p~=anchor then new('WeldConstraint',{Part0=anchor,Part1=p},anchor) end
                p.Anchored=false
            end
        end
        local weld=new('Weld',{Name='StudioMount',Part0=body,Part1=anchor,C0=offset,C1=CFrame.new()},anchor)
        return anchor,weld
    end
    local function wingPose(side,base,openness,now,airborne)
        local motion=math.clamp(tonumber(S.wingMotion) or .8,0,1.5)
        local flap=sin(now*(airborne and 4.8 or 1.55))*(.035+.11*openness)*motion
        local bank=sin(now*.77)*.025*motion
        return base*CFrame.Angles(0,side*(lerp(-1.16,.18,openness)+flap),side*(lerp(-.22,.02,openness)+bank))
    end
    local function buildWing(side,body)
        local model=own(new('Model',{Name='StudioWing_'..side},folder))
        local scale=math.clamp(tonumber(S.wingScale) or 1,.5,1.8)
        local style=math.clamp(math.floor(tonumber(S.wingStyle) or 1),1,#wingNames)
        -- Surfaces share one authored plane; animation changes only the torso joint's local pose.
        local function p(x,y,z) return Vector3.new(x*side,y,z or 0)*scale end
        local function face(a,b,c,tint,alpha) triangle(model,a,b,c,tint,alpha) end
        local function line(a,b,c,d,tint,width,alpha) curve(model,a,b,c,d,tint,width*scale,alpha) end
        if style==1 then
            for layer=1,2 do
                local count=layer==1 and 9 or 5
                for i=1,count do
                    local t=(i-1)/(count-1)
                    local x=.18+t*(layer==1 and 2.65 or 1.95)
                    local y=.65+sin(t*pi*.8)*.95
                    local length=(layer==1 and 2.25 or 1.1)*(1-t*.32)
                    local angle=-.45+t*1.35
                    local z=layer==1 and .06 or -.035
                    local function fp(u,v)
                        return p(x+u*cos(angle)-v*sin(angle),y+u*sin(angle)+v*cos(angle),z)
                    end
                    local width=layer==1 and .26 or .23
                    local a,l1,l2,tip,r2,r1=fp(0,0),fp(-width,-length*.24),fp(-width*.68,-length*.66),
                        fp(.035,-length),fp(width*.46,-length*.65),fp(width*.7,-length*.2)
                    local tint=Color3.fromRGB(222,248,255):Lerp(layer==1 and color or pink,t*.6+.15)
                    face(a,l1,l2,tint,.13); face(a,l2,tip,tint,.18)
                    face(a,tip,r2,tint:Lerp(pink,.16),.26); face(a,r2,r1,tint,.16)
                    line(a,fp(0,-length*.25),fp(.015,-length*.75),tip,tint,.022,.28)
                end
            end
            line(p(0,.3),p(.8,1.9),p(2.1,2),p(3.15,1.05),color,.055,.2)
        elseif style==2 then
            local origin=p(0,.35)
            local tips={p(.65,2.35),p(1.95,2.9),p(3.5,1.95),p(3.15,.15),p(2.1,-1.05),p(.95,-1.3)}
            for i=1,#tips-1 do
                local a,b=tips[i],tips[i+1]
                local notch=(a+b)*.39+origin*.22
                local tint=color:Lerp(pink,(i-1)/5)
                face(origin,a,notch,tint,.6); face(origin,notch,b,tint,.68)
                line(a,a:Lerp(notch,.8),b:Lerp(notch,.8),b,tint,.035,.25)
            end
            for i,tip in ipairs(tips) do
                line(origin,origin:Lerp(tip,.28)+p(.12,.4),origin:Lerp(tip,.75),tip,
                    color:Lerp(pink,(i-1)/5),.065,.18)
            end
        else
            for i=1,8 do
                local t=(i-1)/7
                local a=p(.05,.35-t*.12)
                local b=p(.8,2.1-t*.8,.15)
                local c=p(2.2+t,2.45-t*3,.25)
                local d=p(3.45-t*.55,1.75-t*3.35,.1)
                local tint=color:Lerp(pink,t)
                line(a,b,c,d,tint,.12-t*.045,.56)
                line(a,b,c,d,Color3.fromRGB(230,255,255):Lerp(tint,.5),.025,.16)
            end
        end
        model.PrimaryPart=nil
        -- Fix the authored origin; WorldPivot must not be inferred from the bounding box.
        model.WorldPivot=CFrame.new()
        local base=CFrame.new(side*math.min(body.Size.X*.2,.4),body.Name=='HumanoidRootPart' and .65 or body.Size.Y*.12,body.Size.Z*.5+.14)
        local anchor,weld=mountModel(model,body,wingPose(side,base,wingOpen or .08,clock(),false))
        wingParts[#wingParts+1]={model=model,side=side,base=base,anchor=anchor,weld=weld}
    end
    local function buildHalo(head)
        local model=own(new('Model',{Name='StudioHalo'},folder))
        for layer=1,2 do
            local radius=layer==1 and .78 or .96
            local y=layer==1 and 0 or .045
            for i=0,3 do
                local a,b=i*pi/2,(i+1)*pi/2
                local start=Vector3.new(cos(a)*radius,y,sin(a)*radius)
                local finish=Vector3.new(cos(b)*radius,y,sin(b)*radius)
                local tangent0=Vector3.new(-sin(a),0,cos(a))*radius*.55228475
                local tangent1=Vector3.new(-sin(b),0,cos(b))*radius*.55228475
                local beam=curve(model,start,start+tangent0,finish-tangent1,finish,
                    layer==1 and Color3.fromRGB(225,255,250) or pink,layer==1 and .045 or .018,layer==1 and .12 or .4)
                beam.Width1=beam.Width0
            end
        end
        for i=0,7 do
            local a=i*pi/4
            local center=Vector3.new(cos(a)*.96,.045,sin(a)*.96)
            local tangent=Vector3.new(-sin(a),0,cos(a))*.065
            local tip=center+Vector3.new(0,i%2==0 and .24 or .15,0)
            triangle(model,center-tangent,tip,center+tangent,color:Lerp(pink,i/8),.28)
        end
        local base=CFrame.new(0,head.Size.Y*.5+.52,0)
        local anchor,weld=mountModel(model,head,base)
        new('PointLight',{Color=color,Brightness=.35,Range=4,Shadows=false},anchor)
        haloPart={model=model,weld=weld,base=base}
    end
    local function clearFeathers()
        for _,f in ipairs(fallingFeathers) do f.model:Destroy() end
        table.clear(fallingFeathers)
    end
    local function dropFeather(now,velocity)
        if #wingParts==0 or #fallingFeathers>=24 then return end
        featherSide=-featherSide
        local wing=wingParts[featherSide==1 and 2 or 1]
        local scale=math.clamp(tonumber(S.wingScale) or 1,.5,1.8)
        local origin=wing.weld.Part0.CFrame*wing.weld.C0*CFrame.new(wing.side*random:NextNumber(1.2,2.8)*scale,random:NextNumber(-.8,.6)*scale,.08)
        local model=new('Model',{Name='StudioFallingFeather'},folder)
        local size=random:NextNumber(.55,.85)*scale
        local function p(x,y) return Vector3.new(x*size,y*size,0) end
        local top,left,lower,tip,right,upper=p(0,.38),p(-.15,.18),p(-.1,-.16),p(.025,-.64),p(.11,-.14),p(.12,.19)
        local tint=Color3.fromRGB(235,255,255):Lerp(featherSide==1 and color or pink,.4)
        triangle(model,top,left,lower,tint,.18); triangle(model,top,lower,tip,tint,.24)
        triangle(model,top,tip,right,tint,.3); triangle(model,top,right,upper,tint,.2)
        curve(model,top,p(-.02,.1),p(0,-.35),tip,tint,.018*size,.22)
        model.WorldPivot=CFrame.new(); model:PivotTo(origin)
        local surfaces,beams={},{}
        for _,o in ipairs(model:GetDescendants()) do
            if o:IsA('BasePart') then
                surfaces[#surfaces+1]={o=o,alpha=o.Transparency}; o.Transparency=1
            elseif o:IsA('Beam') then beams[#beams+1]=o; o.Transparency=NumberSequence.new(1) end
        end
        fallingFeathers[#fallingFeathers+1]={model=model,origin=origin,born=now,life=random:NextNumber(3.6,4.8),
            velocity=Vector3.new(velocity.X*.12+random:NextNumber(-.5,.5),0,velocity.Z*.12+random:NextNumber(-.5,.5)),
            phase=random:NextNumber(0,2*pi),spin=Vector3.new(random:NextNumber(-.3,.3),random:NextNumber(-.8,.8),random:NextNumber(-.4,.4)),
            surfaces=surfaces,beams=beams}
    end
    local function renderFeathers(now)
        if not S.feathers or not S.wings then clearFeathers(); return end
        for i=#fallingFeathers,1,-1 do
            local f=fallingFeathers[i]
            local age=now-f.born
            if age>=f.life then f.model:Destroy(); table.remove(fallingFeathers,i)
            else
                local fadeOut=math.clamp((age/f.life-.6)/.4,0,1)
                local alpha=math.max(1-math.clamp(age/.15,0,1),fadeOut*fadeOut*(3-2*fadeOut))
                local sway=Vector3.new((sin(age*2.7+f.phase)-sin(f.phase))*.35,-.65*age-.28*age*age,
                    (cos(age*1.9+f.phase)-cos(f.phase))*.22)
                f.model:PivotTo(CFrame.new(f.origin.Position+f.velocity*age+sway)*f.origin.Rotation*
                    CFrame.Angles(sin(age*2+f.phase)*.35+f.spin.X*age,f.spin.Y*age,sin(age*2.8+f.phase)*.4+f.spin.Z*age))
                for _,v in ipairs(f.surfaces) do v.o.Transparency=v.alpha+(1-v.alpha)*alpha end
                for _,beam in ipairs(f.beams) do beam.Transparency=NumberSequence.new(.22+.78*alpha,.47+.53*alpha) end
            end
        end
    end
    local previousDecor, previousRibbon
    local function rebuildDecor(ch,body,head)
        clear(decorations); table.clear(orbitParts); table.clear(wingParts)
        haloPart=nil; mountBody=body; mountHead=head
        if S.orbit then
            for i=1,5 do
                local tint=color:Lerp(pink,(i-1)/4)
                local p = own(part(folder,Vector3.new(.22,.55,.22),CFrame.new(),tint,Enum.Material.Glass))
                p.Transparency=.18
                local core=own(part(folder,Vector3.new(.09,.4,.09),CFrame.new(),tint))
                local a=new('Attachment',{Position=Vector3.new(0,.19,0)},p)
                local b=new('Attachment',{Position=Vector3.new(0,-.19,0)},p)
                new('Trail',{Attachment0=a,Attachment1=b,FaceCamera=true,Lifetime=.65,MinLength=.03,
                    LightEmission=.7,Color=ColorSequence.new(tint,pink),WidthScale=NumberSequence.new(.7,0),
                    Transparency=NumberSequence.new(.55,1)},p)
                new('PointLight',{Color=tint,Brightness=.25,Range=3,Shadows=false},p)
                orbitParts[#orbitParts+1]={shell=p,core=core}
            end
        end
        if S.wings then
            for side=-1,1,2 do
                buildWing(side,body)
            end
        end
        if S.halo then buildHalo(head) end
    end
    local function rebuildRibbons(ch)
        clear(ribbonObjects)
        if not S.ribbons then return end
        for _,name in ipairs({'LeftHand','RightHand','LeftFoot','RightFoot','Left Arm','Right Arm','Left Leg','Right Leg'}) do
            local limb=ch:FindFirstChild(name)
            if limb and limb:IsA('BasePart') then
                local a=new('Attachment',{Position=Vector3.new(-.18,-limb.Size.Y/2,0)},limb)
                local b=new('Attachment',{Position=Vector3.new(.18,-limb.Size.Y/2,0)},limb)
                ribbonObjects[#ribbonObjects+1]=new('Trail',{Attachment0=a,Attachment1=b,Lifetime=.48,
                    MinLength=.025,FaceCamera=true,LightEmission=.65,LightInfluence=0,Color=ColorSequence.new({
                        ColorSequenceKeypoint.new(0,Color3.fromRGB(225,255,255)),ColorSequenceKeypoint.new(.25,color),ColorSequenceKeypoint.new(1,pink)}),
                    WidthScale=NumberSequence.new({NumberSequenceKeypoint.new(0,.35),NumberSequenceKeypoint.new(.12,1),NumberSequenceKeypoint.new(1,0)}),
                    Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.8),NumberSequenceKeypoint.new(.12,.35),NumberSequenceKeypoint.new(1,1)})},limb)
                ribbonObjects[#ribbonObjects+1]=a; ribbonObjects[#ribbonObjects+1]=b
            end
        end
    end
    local crossLines, vignette, bars, menuDots, cursorGlow = {}, {}, {}, {}, {}
    local cursorHalos, pageTweens = {}, {}
    local barBlend, lastRender = 0, nil
    local styles = {'Off','Dot','Cross','Diamond','Spinning arcs'}
    local weatherNames = {'Off','Rain','Snow','Ash','Fireflies','Sakura'}
    local cinemaNames = {'Off','Soft light','Sunset','Cold night','Retro'}
    local materials = {Enum.Material.Neon,Enum.Material.Glass,Enum.Material.ForceField,Enum.Material.SmoothPlastic}
    local function makeGui()
        gui = newScreenGui(2147482100)
        if not gui then error('FX Studio: no GUI parent') end
        cons[#cons+1]=UserInputService.InputBegan:Connect(function(input,processed)
            if not processed and input.UserInputType==Enum.UserInputType.MouseButton1 then clickAt=clock() end
        end)
        for i=1,96 do
            crossLines[i]=new('Frame',{AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,BackgroundColor3=color,Visible=false},gui)
            new('UICorner',{CornerRadius=UDim.new(1,0)},crossLines[i])
            new('UIStroke',{Color=Color3.fromRGB(9,16,24),Thickness=1,Transparency=.3},crossLines[i])
        end
        for side=1,4 do
            local vertical=side<=2
            local f=new('Frame',{BorderSizePixel=0,BackgroundColor3=Color3.fromRGB(5,8,18),
                Position=vertical and UDim2.fromScale(side==1 and 0 or .8,0) or UDim2.fromScale(0,side==3 and 0 or .77),
                Size=vertical and UDim2.fromScale(.2,1) or UDim2.fromScale(1,.23),Visible=false},gui)
            new('UIGradient',{Rotation=side==1 and 0 or side==2 and 180 or side==3 and 90 or 270,
                Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.55),NumberSequenceKeypoint.new(.3,.76),NumberSequenceKeypoint.new(.65,.94),NumberSequenceKeypoint.new(1,1)})},f)
            vignette[#vignette+1]=f
        end
        for i=1,2 do bars[i]=new('Frame',{BorderSizePixel=0,BackgroundColor3=Color3.new(),Size=UDim2.fromScale(1,.09),Position=UDim2.fromScale(0,i==1 and 0 or .91),Visible=false},gui) end
    end
    local function renderWeather(camera)
        if S.weather~=2 and S.weather~=6 and #rainDrops>0 then clear(rainDrops) end
        if S.weather==2 or S.weather==6 then
            if weatherPart then weatherPart:Destroy(); weatherPart=nil; emitter=nil end
            local petal=S.weather==6
            local count=math.floor((petal and 40 or 60)*S.intensity)
            while #rainDrops>count do table.remove(rainDrops):Destroy() end
            while #rainDrops<count do rainDrops[#rainDrops+1]=part(folder,Vector3.new(.025,1.1,.025),CFrame.new(),Color3.fromRGB(180,215,255),Enum.Material.Glass) end
            local t=clock()
            for i,p in ipairs(rainDrops) do
                local x=sin(i*127.1)*18; local z=cos(i*311.7)*18
                p.Size=petal and Vector3.new(.2,.035,.32) or Vector3.new(.025,1.1,.025)
                p.Color=petal and pink or Color3.fromRGB(180,215,255)
                p.Material=petal and Enum.Material.SmoothPlastic or Enum.Material.Glass
                local sway=petal and sin(t+i)*2 or 0
                p.CFrame=CFrame.new(camera.CFrame.Position+Vector3.new(x+sway,18-((t*(petal and 4 or 38)+i*7.13)%36),z))*CFrame.Angles(petal and t+i or 0,petal and i or 0,petal and t*.7 or .08)
                local phase=((t*(petal and 4 or 38)+i*7.13)%36)/36
                local edge=math.clamp(math.min(phase,1-phase)*8,0,1)
                p.Transparency=1-edge*(petal and .8 or .55)
            end
            return
        end
        if S.weather==1 then if weatherPart then weatherPart:Destroy(); weatherPart=nil; emitter=nil end; return end
        local created=false
        if not weatherPart then
            created=true
            weatherPart=part(folder,Vector3.new(40,1,40),CFrame.new(),color); weatherPart.Transparency=1
            emitter=new('ParticleEmitter',{Texture=SPARK,
                LightEmission=.4,EmissionDirection=Enum.NormalId.Bottom,SpreadAngle=Vector2.new(12,12),
                Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.15,.25),NumberSequenceKeypoint.new(.8,.4),NumberSequenceKeypoint.new(1,1)})},weatherPart)
        end
        weatherPart.CFrame=CFrame.new(camera.CFrame.Position+Vector3.new(0,16,0))
        local w=S.weather
        if created or api.weatherKey~=w or api.weatherDensity~=S.intensity then
            api.weatherKey=w; api.weatherDensity=S.intensity
            emitter:Clear()
            local firefly=w==5
            weatherPart.Size=firefly and Vector3.new(35,18,35) or Vector3.new(40,1,40)
            emitter.Texture=w==4 and SMOKE or SPARK
            emitter.Rate=(firefly and 12 or 38)*S.intensity
            emitter.Lifetime=NumberRange.new(3,5)
            emitter.Speed=NumberRange.new(firefly and .1 or 1,firefly and .5 or 2.5)
            emitter.Acceleration=Vector3.new(.25,firefly and .1 or -.3,.15)
            emitter.Drag=.4; emitter.LightEmission=firefly and 1 or .15
            emitter.Size=NumberSequence.new(firefly and .1 or w==4 and .24 or .12)
            emitter.Color=ColorSequence.new(firefly and Color3.fromRGB(220,255,135) or w==4 and Color3.fromRGB(168,158,164) or Color3.fromRGB(235,245,255))
            emitter.Rotation=NumberRange.new(0,360); emitter.RotSpeed=NumberRange.new(-18,18)
        end
        if w==5 then weatherPart.CFrame=CFrame.new(camera.CFrame.Position) end
    end
    local function renderCinema()
        if preset==S.cinema then return end
        for _,tween in ipairs(cinemaTweens) do tween:Cancel() end
        table.clear(cinemaTweens)
        if grading then grading:Destroy(); grading=nil end
        if rays then rays:Destroy(); rays=nil end
        if bloom then bloom:Destroy(); bloom=nil end
        if oldLighting then
            if Lighting.ClockTime==oldLighting.applied then Lighting.ClockTime=oldLighting.time end
            oldLighting=nil
        end
        preset=S.cinema
        if preset==1 then return end
        local settings={
            {Color3.fromRGB(255,248,241),.015,.06,-.04,14},
            {Color3.fromRGB(255,226,204),.015,.11,.04,17.7},
            {Color3.fromRGB(193,214,255),-.015,.1,-.12,0},
            {Color3.fromRGB(255,237,208),.01,.16,-.24,15},
        }
        local v=settings[preset-1]
        oldLighting={time=Lighting.ClockTime,applied=v[5]}; Lighting.ClockTime=v[5]
        grading=new('ColorCorrectionEffect',{Name='StudioGrading'},Lighting)
        rays=new('SunRaysEffect',{Name='StudioRays',Intensity=preset==4 and .012 or .035,Spread=.8},Lighting)
        bloom=new('BloomEffect',{Name='StudioBloom',Intensity=0,Size=20,Threshold=1.4},Lighting)
        cinemaTweens[1]=tweenService:Create(grading,TweenInfo.new(.55,Enum.EasingStyle.Sine,Enum.EasingDirection.Out),
            {TintColor=v[1],Brightness=v[2],Contrast=v[3],Saturation=v[4]})
        cinemaTweens[2]=tweenService:Create(bloom,TweenInfo.new(.55),{Intensity=.14})
        for _,tween in ipairs(cinemaTweens) do tween:Play() end
    end
    local function renderView(camera, now)
        if now-lastScan>.4 then
            lastScan=now
            local candidate
            for _,child in ipairs(camera:GetChildren()) do
                if child:IsA('Model') then
                    local name=child.Name:lower()
                    if name:find('viewmodel',1,true) or name=='arms' or name=='weapon' then candidate=child; break end
                end
            end
            if candidate~=viewModel then restoreView(); restoreParts(); viewModel=candidate end
        end
        if not viewModel or not viewModel.Parent then restoreParts(); return end
        if S.offset then
            local current=viewModel:GetPivot()
            -- Do not accumulate offsets if the game's animator did not write a new pose.
            local base=current==viewApplied and viewBase or current
            viewBase=base; viewApplied=base*CFrame.new(S.x,S.y,S.z); viewModel:PivotTo(viewApplied)
        else restoreView() end
        if viewTime and now-viewTime<1/30 then return end
        viewTime=now
        restoreParts()
        if not S.weapon and not S.arms then return end
        for _,p in ipairs(viewModel:GetDescendants()) do
            if p:IsA('BasePart') then
                local n=p.Name:lower()
                local arm=n:find('arm',1,true) or n:find('hand',1,true)
                if (arm and S.arms) or (not arm and S.weapon) then
                    local localY=viewModel:GetPivot():PointToObjectSpace(p.Position).Y
                    local c=arm and pink:Lerp(Color3.fromRGB(240,215,240),.5) or color:Lerp(pink,.5+.5*sin(now*.6+localY*.7))
                    savedParts[p]={color=p.Color,material=p.Material,appliedColor=c,appliedMaterial=materials[S.weaponMaterial]}
                    p.Color=c; p.Material=materials[S.weaponMaterial]
                end
            end
        end
    end
    function api.attachMenu(rootGui)
        if not rootGui then return end
        for _,f in ipairs(rootGui:GetDescendants()) do
            if f:IsA('Frame') and f.Size==UDim2.fromOffset(562,366) then menuRoot=f; break end
        end
        if not menuRoot then warn('[FX Studio] Menu decorations unavailable: root not recognized'); return end
        menuLayer=new('Frame',{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ClipsDescendants=true,Active=false,ZIndex=1,Visible=false},menuRoot)
        for i=1,18 do
            menuDots[i]=new('Frame',{Size=UDim2.fromOffset(2+i%3,2+i%3),BorderSizePixel=0,BackgroundColor3=i%2==0 and pink or color,BackgroundTransparency=.5,ZIndex=1},menuLayer)
            new('UICorner',{CornerRadius=UDim.new(1,0)},menuDots[i])
        end
        cursorGlow=new('Frame',{Size=UDim2.fromOffset(0,0),BackgroundTransparency=1,ZIndex=1},menuLayer)
        for i=1,12 do
            local size=100-i*6
            local halo=new('Frame',{Size=UDim2.fromOffset(size,size),AnchorPoint=Vector2.new(.5,.5),
                BackgroundColor3=color,BackgroundTransparency=.994-i*.0005,BorderSizePixel=0,ZIndex=1},cursorGlow)
            new('UICorner',{CornerRadius=UDim.new(1,0)},halo)
            cursorHalos[#cursorHalos+1]=halo
        end
        for _,f in ipairs(rootGui:GetDescendants()) do
            if f:IsA('CanvasGroup') and not f:GetAttribute('BysterTransientPopup') then
                cons[#cons+1]=f:GetPropertyChangedSignal('Visible'):Connect(function()
                    if S.menu and f.Visible then
                        if pageTweens[f] then pageTweens[f].tween:Cancel() end
                        local target=pageTweens[f] and pageTweens[f].target or f.GroupTransparency
                        f.GroupTransparency=1
                        local tween=tweenService:Create(f,TweenInfo.new(.24,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{GroupTransparency=target})
                        pageTweens[f]={tween=tween,target=target}
                        tween:Play()
                    end
                end)
            end
        end
    end
    function api.menu(tab)
        local left=tab:Section({Name='Movement cosmetics',Side='Left'})
        local right=tab:Section({Name='Atmosphere and camera',Side='Right'})
        local function toggle(sec,key,name)
            sec:Toggle({Name=name,Flag='studio_'..key,Value=S[key],Callback=function(v) S[key]=v end})
        end
        local function dropdown(sec,key,name,list)
            sec:Dropdown({Name=name,Flag='studio_'..key,List=singleSelectList(list,S[key],function(i) S[key]=i end)})
        end
        for _,v in ipairs({{'afterimage','Afterimages'},{'footsteps','Rune footsteps'},{'ribbons','Limb ribbons'},
            {'orbit','Orbit crystals'},{'wings','Holographic wings'},{'halo','Luminous halo'},
            {'feathers','Falling feathers'},{'wingAuto','Jump spread / idle fold'},
            {'spawn','Spawn particles'},{'landing','Landing sparks'}}) do toggle(left,v[1],v[2]) end
        dropdown(left,'wingStyle','Wing design',wingNames)
        left:Slider({Name='Wingspan',Flag='studio_wingScale',Min=.5,Max=1.8,Precise=2,Value=S.wingScale,Callback=function(v) S.wingScale=v end})
        left:Slider({Name='Wing motion',Flag='studio_wingMotion',Min=0,Max=1.5,Precise=2,Value=S.wingMotion,Callback=function(v) S.wingMotion=v end})
        dropdown(right,'weather','Local weather',weatherNames)
        dropdown(right,'cinema','Cinema preset',cinemaNames)
        dropdown(right,'crosshair','Crosshair',styles)
        toggle(right,'vignette','Vignette'); toggle(right,'bars','Letterbox')
        local weapon=tab:Section({Name='First person model (game dependent)',Side='Left'})
        toggle(weapon,'weapon','Weapon gradient'); toggle(weapon,'arms','Arm material'); toggle(weapon,'offset','Model offset')
        dropdown(weapon,'weaponMaterial','Material',{'Neon','Glass','ForceField','SmoothPlastic'})
        for _,axis in ipairs({'x','y','z'}) do
            local key=axis
            weapon:Slider({Name='Offset '..key,Flag='studio_'..key,Min=-2,Max=2,Precise=2,Value=S[key],Callback=function(v) S[key]=v end})
        end
        local ui=tab:Section({Name='Presentation',Side='Right'})
        toggle(ui,'menu','Menu particles and transitions')
        ui:Slider({Name='Weather density',Flag='studio_intensity',Min=.2,Max=2,Precise=1,Value=1,Callback=function(v) S.intensity=v end})
    end
    function api.render(now,dt)
        if stoppedStudio then return end
        if not folder then folder=new('Folder',{Name='LocalCosmeticStudio'},Workspace); makeGui() end
        local camera=Workspace.CurrentCamera
        if not camera then return end
        local elapsed=math.clamp(lastRender and now-lastRender or 1/60,0,.1)
        lastRender=now
        renderCinema(); renderWeather(camera); renderView(camera,now)
        for _,f in ipairs(vignette) do f.Visible=S.vignette end
        barBlend=lerp(barBlend,S.bars and 1 or 0,1-math.exp(-elapsed*9))
        for i,f in ipairs(bars) do
            f.Visible=barBlend>.001
            f.Size=UDim2.fromScale(1,.09*barBlend)
            f.Position=UDim2.fromScale(0,i==1 and 0 or 1-.09*barBlend)
        end
        local viewport=camera.ViewportSize
        local used=0
        local clickScale=1+.35*math.max(0,1-(now-clickAt)/.18)
        local function line(ax,ay,bx,by)
            ax*=clickScale; ay*=clickScale; bx*=clickScale; by*=clickScale
            used+=1
            local f=crossLines[used]; local delta=Vector2.new(bx-ax,by-ay)
            f.Position=UDim2.fromOffset(viewport.X/2+(ax+bx)/2,viewport.Y/2+(ay+by)/2)
            f.Size=UDim2.fromOffset(math.max(2,delta.Magnitude+.6),1.6); f.Rotation=math.deg(math.atan2(delta.Y,delta.X)); f.Visible=true
        end
        if S.crosshair==2 then line(-1,0,1,0)
        elseif S.crosshair==3 then for i=0,3 do local a=i*pi/2; line(cos(a)*4,sin(a)*4,cos(a)*11,sin(a)*11) end
        elseif S.crosshair==4 then for i=0,3 do local a=i*pi/2; local b=a+pi/2; line(cos(a)*9,sin(a)*9,cos(b)*9,sin(b)*9) end
        elseif S.crosshair==5 then for i=0,95 do if i%32<21 then local a=i*pi/48+now*.65; local b=a+pi/48; line(cos(a)*11,sin(a)*11,cos(b)*11,sin(b)*11) end end end
        for i=used+1,#crossLines do crossLines[i].Visible=false end
        if menuLayer and menuLayer.Parent then
            menuLayer.Visible=S.menu
            if S.menu then
                for i,f in ipairs(menuDots) do
                    local phase=(now*.025+i*.13)%1
                    f.Position=UDim2.fromScale((i*.618+sin(now*.2+i)*.03)%1,1-phase)
                    f.BackgroundTransparency=1-.5*math.clamp(math.min(phase,1-phase)*8,0,1)*(.65+.35*sin(now+i)^2)
                end
                local m=UserInputService:GetMouseLocation()-menuRoot.AbsolutePosition
                cursorGlow.Position=cursorGlow.Position:Lerp(UDim2.fromOffset(m.X,m.Y),1-math.exp(-elapsed*18))
            end
        end
        for i=#fading,1,-1 do
            local f=fading[i]; local t=(now-f.born)/f.life
            if t>=1 then f.o:Destroy(); table.remove(fading,i)
            else
                local eased=t*t*(3-2*t)
                f.o.Transparency=f.alpha+(1-f.alpha)*eased
                if f.group then f.group.GroupTransparency=math.max(1-math.min(1,t/.12),eased) end
                f.o.Size=f.size*(1+t*f.expand)
                if f.velocity then f.o.Position=f.origin+f.velocity*(now-f.born)+Vector3.new(0,-4*(now-f.born)^2,0) end
            end
        end
        renderFeathers(now)
        local ch,root,hum=visualCache.rig(nil,now)
        if not ch or not root or not hum or hum.Health<=0 then if rig then resetCharacter() end; return end
        if rig~=ch or humanoid~=hum then bindCharacter(ch,hum,root); previousDecor=nil; previousRibbon=nil end
        local body=ch:FindFirstChild('UpperTorso') or ch:FindFirstChild('Torso')
        if not body or not body:IsA('BasePart') then body=root end
        local head=ch:FindFirstChild('Head')
        if not head or not head:IsA('BasePart') then head=body end
        local state=hum:GetState()
        local airborne=state==Enum.HumanoidStateType.Jumping or state==Enum.HumanoidStateType.Freefall
        local velocity=root.AssemblyLinearVelocity
        local moving=Vector3.new(velocity.X,0,velocity.Z).Magnitude>2 or hum.MoveDirection.Magnitude>.05
        local targetOpen=not S.wingAuto and 1 or airborne and 1 or moving and .68 or .08
        wingOpen=wingOpen and lerp(wingOpen,targetOpen,1-math.exp(-elapsed*(targetOpen>wingOpen and 11 or 3.5))) or targetOpen
        local decor=tostring(S.orbit)..tostring(S.wings)..tostring(S.halo)..':'..tostring(S.wingStyle)..':'..tostring(S.wingScale)
        if previousDecor~=decor or mountBody~=body or mountHead~=head then
            previousDecor=decor; rebuildDecor(ch,body,head)
        end
        if previousRibbon~=S.ribbons then previousRibbon=S.ribbons; rebuildRibbons(ch) end
        for i,p in ipairs(orbitParts) do
            local a=now*.65+i*2*pi/5
            local cf=CFrame.new(root.Position+Vector3.new(cos(a)*2.7,.5+sin(a*2)*.45,sin(a)*2.7))*CFrame.Angles(.15*sin(now+i),a,.2*sin(now*.8+i))
            p.shell.CFrame=cf; p.core.CFrame=cf
        end
        for _,w in ipairs(wingParts) do
            w.weld.C0=wingPose(w.side,w.base,wingOpen,now,airborne)
        end
        if haloPart then haloPart.weld.C0=haloPart.base*CFrame.new(0,sin(now*1.7)*.045,0)*CFrame.Angles(.1,now*.3,.06) end
        if S.feathers and S.wings and (now-lastFeather>(airborne and .24 or moving and .4 or .85) or airborne and not wasAirborne) then
            local count=airborne and not wasAirborne and 4 or 1
            for _=1,count do dropFeather(now,velocity) end
            lastFeather=now
        end
        wasAirborne=airborne
        if S.afterimage and moving and now-lastGhost>.12 then
            lastGhost=now
            local count=0
            for _,p in ipairs(ch:GetChildren()) do
                if p:IsA('BasePart') and p.Name~='HumanoidRootPart' then
                    local ghost=p:Clone()
                    if ghost then
                        for _,child in ipairs(ghost:GetChildren()) do
                            if not child:IsA('DataModelMesh') then child:Destroy() end
                        end
                        for _,child in ipairs(ghost:GetChildren()) do
                            if child:IsA('SpecialMesh') then child.TextureId='' end
                        end
                        if ghost:IsA('MeshPart') then ghost.TextureID='' end
                        if ghost:IsA('Part') and ghost.Shape==Enum.PartType.Block and not ghost:FindFirstChildWhichIsA('DataModelMesh') then
                            new('SpecialMesh',{MeshType=Enum.MeshType.Sphere,Scale=Vector3.new(.94,1,.94)},ghost)
                        end
                        ghost.Anchored=true; ghost.CanCollide=false; ghost.CanTouch=false; ghost.CanQuery=false
                        ghost.CastShadow=false; ghost.Color=color:Lerp(pink,.5+.5*sin(now*.7)); ghost.Material=Enum.Material.Glass
                        ghost.Parent=folder
                        fade(ghost,.48,.76,.025)
                    end
                    count+=1; if count>=16 then break end
                end
            end
        end
        if S.footsteps and moving and hum.FloorMaterial~=Enum.Material.Air and now-lastStep>.22 then
            lastStep=now
            local params=RaycastParams.new(); params.FilterType=Enum.RaycastFilterType.Exclude; params.FilterDescendantsInstances={ch,folder}
            local hit=Workspace:Raycast(root.Position,Vector3.new(0,-8,0),params)
            if hit then
                api.stepSide=-(api.stepSide or 1)
                local up=hit.Normal
                local right=Vector3.new(0,0,1):Cross(up)
                if right.Magnitude<.01 then right=Vector3.new(1,0,0):Cross(up) end
                local base=CFrame.fromMatrix(hit.Position+up*.04+root.CFrame.RightVector*api.stepSide*.38,right.Unit,up)
                groundSeal(base)
            end
        end
        lastPos=root.Position
    end
    local renderBind
    function api.start()
        if stoppedStudio or renderBind then return end
        renderBind='BysterCosmeticStudio_'..rnd(12)
        -- Run after the local model's late pose (+20); follow joints themselves stay unsmoothed.
        RunService:BindToRenderStep(renderBind,Enum.RenderPriority.Last.Value+40,function()
            local ok,err=pcall(api.render,clock())
            if not ok then diag.err='FX Studio: '..tostring(err):sub(1,160) end
        end)
    end
    function api.destroy()
        stoppedStudio=true
        if renderBind then RunService:UnbindFromRenderStep(renderBind); renderBind=nil end
        resetCharacter(); restoreView(); restoreParts()
        for _,c in ipairs(cons) do c:Disconnect() end
        for f,entry in pairs(pageTweens) do
            entry.tween:Cancel()
            if f.Parent then f.GroupTransparency=entry.target end
        end
        table.clear(pageTweens)
        if folder then folder:Destroy() end
        if gui then gui:Destroy() end
        if menuLayer then menuLayer:Destroy() end
        S.cinema=1; preset=nil; renderCinema()
    end
    return api
end)()

local landing = {active = {}}
local landingStates = Enum.HumanoidStateType
local function destroyJumpCircle()
    if landing.connection then landing.connection:Disconnect() end
    for _, slot in ipairs(landing.active) do slot.plane:Destroy() end
    table.clear(landing.active)
    landing.connection, landing.char, landing.hum = nil, nil, nil
end

local function drawOutline(parent, shape, color, width, transparency, layer)
    local count = ({diamond=4, square=4, triangle=3, hex=6, star=10})[shape]
    local function frame()
        local f = Instance.new('Frame')
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.ZIndex = layer
        f.BackgroundColor3 = color
        f.BorderSizePixel = 0
        local round = Instance.new('UICorner')
        round.CornerRadius = UDim.new(0.5,0)
        round.Parent = f
        f.Parent = parent
        return f
    end
    if not count then
        local circle = frame()
        circle.Position = UDim2.fromScale(0.5,0.5)
        circle.Size = UDim2.fromScale(1,1)
        circle.BackgroundTransparency = 1
        local stroke = Instance.new('UIStroke')
        stroke.Color, stroke.Thickness, stroke.Transparency = color, width, transparency
        stroke.Parent = circle
        return
    end
    local function point(i)
        local angle = i * 2*pi/count - pi/2 + (shape == 'square' and pi/4 or 0)
        local radius = shape == 'star' and i%2 == 1 and 0.215 or 0.5
        return Vector2.new(0.5+radius*cos(angle), 0.5+radius*sin(angle))
    end
    local a = point(0)
    for i = 1,count do
        local b = point(i)
        local delta, mid = b-a, (a+b)*0.5
        local line = frame()
        line.BackgroundTransparency = transparency
        line.Position = UDim2.fromScale(mid.X,mid.Y)
        line.Size = UDim2.new(delta.Magnitude,width,0,width)
        line.Rotation = math.deg(math.atan2(delta.Y,delta.X))
        a = b
    end
end

local function pulseSlot()
    local slot
    for _, item in ipairs(landing.active) do
        if not item.busy then slot = item; break end
    end
    if not slot and #landing.active >= 6 then
        slot = landing.active[1]
        for i = 2, #landing.active do
            if landing.active[i].born < slot.born then slot = landing.active[i] end
        end
    end
    if slot then return slot end
    local plane = Instance.new("Part")
    plane.Name = "LandingPulse"
    plane.Transparency, plane.CastShadow, plane.Anchored = 1, false, true
    plane.CanCollide, plane.CanTouch, plane.CanQuery = false, false, false
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Top
    gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
    gui.CanvasSize = Vector2.new(512, 512)
    gui.LightInfluence, gui.AlwaysOnTop, gui.Enabled = 0, false, false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = plane
    local group = Instance.new("CanvasGroup")
    group.Size = UDim2.fromScale(1, 1)
    group.BackgroundTransparency = 1
    group.Parent = gui
    local pulse = Instance.new("Frame")
    pulse.AnchorPoint = Vector2.new(.5, .5)
    pulse.Position = UDim2.fromScale(.5, .5)
    pulse.BackgroundTransparency = 1
    pulse.Parent = group
    plane.Parent = Workspace
    slot = {plane = plane, gui = gui, group = group, pulse = pulse, look = {}, busy = false}
    landing.active[#landing.active + 1] = slot
    return slot
end

local function preparePulse(slot, cfg)
    local width = clamp(cfg.thickness or 6, 1, 12)
    local glow = clamp(cfg.glow or .65, 0, 1)
    local color = cfg.color or DEFAULT_CHAMS_COLOR
    if not visualCache.changed(slot.look, cfg.shape, width, glow, color) then return end
    slot.pulse:ClearAllChildren()
    if glow > 0 then
        drawOutline(slot.pulse, cfg.shape, color, width * 4, 1 - .18 * glow, 1)
        drawOutline(slot.pulse, cfg.shape, color, width * 2, 1 - .46 * glow, 2)
    end
    drawOutline(slot.pulse, cfg.shape, color, width, 0, 3)
    if glow > 0 then
        drawOutline(slot.pulse, cfg.shape, color:Lerp(visualCache.white, .82), math.max(1, width * .38), 1 - glow, 4)
    end
end

local function landingPulse(hit)
    local cfg = Config.jumpCircle
    local radius = clamp(cfg.maxRadius or 7.5, 1, 20)
    local start = clamp(cfg.startRadius or .25, .05, radius * .95)
    local slot = pulseSlot()
    preparePulse(slot, cfg)
    local up = hit.Normal
    local right = Vector3.new(0, 0, 1):Cross(up).Unit
    slot.plane.Size = Vector3.new(2.4 * radius, .02, 2.4 * radius)
    slot.plane.CFrame = CFrame.fromMatrix(hit.Position + up * .035, right, up)
    slot.born, slot.busy = clock(), true
    slot.duration = clamp(cfg.expandTime or .6, .1, 2.5)
    slot.initial = start / (radius * 1.2)
    slot.opacity = clamp(cfg.opacity or .95, 0, 1)
    slot.pulse.Size = UDim2.fromScale(slot.initial, slot.initial)
    slot.group.GroupTransparency = 1 - slot.opacity
    slot.gui.Enabled = true
end

local function renderJumpAll(now)
    if registry.BysterPlatformOwner ~= owner then return end
    now = now or clock()
    local ch, _, hum = visualCache.rig(nil, now)
    if not Config.jumpCircle.on or not ch then
        if landing.connection then landing.connection:Disconnect(); landing.connection = nil end
        landing.char, landing.hum = nil, nil
        for _, slot in ipairs(landing.active) do
            if slot.busy then slot.busy = false; slot.gui.Enabled = false end
        end
        return
    end
    for _, slot in ipairs(landing.active) do
        if slot.busy then
            local t = clamp((now - slot.born) / slot.duration, 0, 1)
            if t >= 1 then slot.busy = false; slot.gui.Enabled = false
            else
                local size = lerp(slot.initial, 1 / 1.2, 1 - (1 - t) ^ 2)
                slot.pulse.Size = UDim2.fromScale(size, size)
                slot.group.GroupTransparency = 1 - slot.opacity * (1 - t * t)
            end
        end
    end
    if landing.char == ch and landing.hum == hum and hum and hum.Parent == ch then return end
    if landing.connection then landing.connection:Disconnect(); landing.connection = nil end
    if not hum then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {ch}
    params.RespectCanCollide, params.IgnoreWater = true, true
    local state = landingStates
    local armed = hum:GetState() == state.Jumping
    landing.char, landing.hum = ch, hum
    -- Warm the first reusable pulse before the first landing.
    if #landing.active == 0 then preparePulse(pulseSlot(), Config.jumpCircle) end
    landing.connection = hum.StateChanged:Connect(function(old, current)
        if landing.hum ~= hum or LP.Character ~= ch or not Config.jumpCircle.on then return end
        if current == state.Jumping then armed = true; return end
        if not armed or current == state.Freefall then return end
        armed = false
        if current ~= state.Landed and not (old == state.Freefall and current == state.Running and hum.FloorMaterial ~= Enum.Material.Air) then return end
        local root = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso")
        if not root or hum.Health <= 0 then return end
        local hit = Workspace:Raycast(root.Position, Vector3.new(0, -math.max(6, hum.HipHeight + root.Size.Y + 2), 0), params)
        if hit and hit.Normal.Y > .35 then landingPulse(hit) end
    end)
end

local function new(class,props,parent)
    local object=Instance.new(class)
    for key,value in pairs(props or {}) do object[key]=value end
    if parent then object.Parent=parent end
    return object
end
local function renderSkins(holder)
    if not bysterCompact then bysterCompact=buildBysterCompact() end
    bysterCompact.attach(holder)
    bysterCompact.start()
end
local AvatarTab=StudioPage:AddTab("Avatar changer")
AvatarTab.Build=renderSkins
local ExtrasTab=StudioPage:AddTab("Emotes / skins")
ExtrasTab.Build=function(holder) lockedExtras.attach(holder,new,renderSkins) end
local StudioTab=StudioPage:AddTab("Effects")
local adapter={}
function adapter:Section(options)
    local section=StudioTab:AddSection(options.Name,options.Side)
    local api={}
    function api:Toggle(o)
        return section:AddToggle({Name=o.Name,Default=o.Value,Flag=o.Flag,Callback=o.Callback})
    end
    function api:Slider(o)
        return section:AddSlider({Name=o.Name,Default=o.Value,Min=o.Min,Max=o.Max,
            Increment=10^-(o.Precise or 0),Flag=o.Flag,Callback=o.Callback})
    end
    function api:Dropdown(o)
        local list=o.List
        return section:AddDropdown({Name=o.Name,Options=list.names,Default=list.names[list.index],Flag=o.Flag,
            Callback=function(value)
                if type(value)=="table" then value=value[1] end
                local i=table.find(list.names,value)
                if i then list.callback(i) end
            end})
    end
    return api
end
cosmeticStudio.menu(adapter)
cosmeticStudio.attachMenu(Library.Gui)
cosmeticStudio.start()
local JumpTab=StudioPage:AddTab("Jump circles")
local Jump=JumpTab:AddSection("Landing pulse","Left")
Jump:AddToggle({Name="Jump circles",Default=false,Callback=function(v) Config.jumpCircle.on=v end})
Jump:AddColorPicker({Name="Ring color",Default=Config.jumpCircle.color,Callback=function(v) Config.jumpCircle.color=v end})
for _,option in ipairs({{"Start radius","startRadius",.05,3,.05},{"Max radius","maxRadius",1,20,.1},
    {"Expand time","expandTime",.1,2.5,.01},{"Opacity","opacity",.1,1,.01},
    {"Glow","glow",0,1,.01},{"Line width","thickness",1,12,.1}}) do
    local key=option[2]
    Jump:AddSlider({Name=option[1],Default=Config.jumpCircle[key],Min=option[3],Max=option[4],Increment=option[5],
        Callback=function(v) Config.jumpCircle[key]=v end})
end
Jump:AddDropdown({Name="Shape",Options={"circle","diamond","square","triangle","hex","star"},Default="circle",
    Callback=function(v) Config.jumpCircle.shape=type(v)=="table" and v[1] or v end})
connect(RunService.RenderStepped,function() renderJumpAll(clock()) end)
table.insert(ModuleCleanup,function()
    lockedExtras.destroy()
    if bysterCompact then bysterCompact.destroy();bysterCompact=nil end
    cosmeticStudio.destroy()
    destroyJumpCircle()
end)

end
end
