-- BYSTER_DOORS_BUILD: DOORS-V1
-- Byster Hub · Doors. ESP, loot assistance, entity alerts and auto escape.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Rep = game:GetService("ReplicatedStorage")
local CoreGui
pcall(function() CoreGui = game:GetService("CoreGui") end)
local player = Players.LocalPlayer
local container = player:WaitForChild("PlayerGui")
for _, name in ipairs({"BysterDoors", "BysterRoChess"}) do
    local previous = container:FindFirstChild(name)
    if previous then previous:Destroy() end
end
for _, parent in ipairs({container, CoreGui}) do
    if parent then
        for _, name in ipairs({"BysterDoorsESP", "BysterDoorsNotices"}) do
            local previous = parent:FindFirstChild(name)
            if previous then previous:Destroy() end
        end
    end
end

local function new(class, parent, props)
    local object = Instance.new(class)
    for k, v in pairs(props) do object[k] = v end
    object.Parent = parent
    return object
end

local gui = new("ScreenGui", container, {
    Name = "BysterDoors", DisplayOrder = 1200, ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local connections = {}
local releases = {}
local active = true
local liveContainer, liveConnection
local function listen(signal, fn)
    local connection = signal:Connect(fn)
    table.insert(connections, connection)
    return connection
end
local function releaseLiveEntities()
    if liveConnection then
        pcall(function() liveConnection:Disconnect() end)
        liveConnection = nil
    end
    liveContainer = nil
end
local function cleanup()
    active = false
    releaseLiveEntities()
    for i = #releases, 1, -1 do
        local fn = releases[i]
        releases[i] = nil
        pcall(fn)
    end
    table.clear(releases)
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    table.clear(connections)
end
gui.Destroying:Connect(cleanup)
if script then
    listen(script.Destroying, function()
        cleanup()
        if gui.Parent then gui:Destroy() end
    end)
end

local hex, px = Color3.fromHex, UDim2.fromOffset
local ink, dim, line = "ink", "dim", "line"
local base, surface, raised = "base", "surface", "raised"
local bold, normal = Enum.Font.GothamBold, Enum.Font.GothamMedium
local center, right = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right
local palettes = {
    {"Sakura", "FF9CBD", "C4A0FF", "783B5A", "19121F"},
    {"Lilac", "BEA2FF", "F3AFFF", "563F8E", "16112A"},
    {"Mint", "73EECB", "A9E8FF", "226561", "0B201F"},
    {"Ice", "86D9FF", "A6B2FF", "285986", "0C192B"},
    {"Amber", "FFCB70", "FF968B", "8F4D29", "24180F"},
    {"Coral", "FF897E", "FFC898", "823A44", "261217"},
    {"Lime", "BEF17C", "65E8AD", "4B692E", "141F11"},
    {"Graphite", "E5EBFC", "9DAEC6", "495262", "14161D"},
}
for _, p in ipairs(palettes) do
    local a, b, dusk, bg = hex(p[2]), hex(p[3]), hex(p[4]), hex(p[5])
    local white = Color3.new(1,1,1)
    local text = white:Lerp(a, .10)
    p.colors = {
        accent = a, secondary = b, dusk = dusk, base = bg, ink = text,
        dim = bg:Lerp(b, .45):Lerp(text, .52), line = bg:Lerp(a, .21),
        surface = bg:Lerp(b, .077), raised = bg:Lerp(b, .16),
        muted = bg:Lerp(b, .33), shade = bg:Lerp(hex("000000"), .38),
        pale = a:Lerp(text, .68), branch = bg:Lerp(dusk, .19),
        bud = b:Lerp(white, .5), petal = a:Lerp(dusk, .25),
    }
end
local defaults = {palette = 1, motion = true, sparks = true, snow = true, fps = true,
    watermark = true, compact = false, dim = false, zoom = 85,
    swap = false, silent = false, fov = 150, fovCircle = true, dynamicFov = true,
    teamCheck = true, wallCheck = true, headOnly = true, targetLine = false,
    esp = true, boxes = true, names = true, healthBars = true, distances = true,
    espTeamCheck = true, maxDistance = 750,
    bulletHook = true, cameraHook = false, remoteHook = false,
    mobESP = true, itemESP = true, trapESP = true, goldESP = true,
    drawerESP = false, doorESP = true, keyESP = true, objectiveESP = true,
    notifications = true, autoLoot = false, autoEscape = false, fullbright = false,
    noFog = false, bloom = false, bloomIntensity = 0.35,
    speed = false, speedBypass = true, walkSpeed = 28,
    escapeHeight = 50, lootRange = 12, escapeDelay = 1, escapeNear = 0, escapeFar = 260,
    coinESP = true, gunESP = true, flowerESP = true, tracers = true, coinLimit = 100,
    world = false, saturation = 0, brightness = 0, contrast = 0, tint = 1,
    atmosphere = false, fog = 250, clockTime = 14.5,
    autoInteract = false, instaInteract = false, promptReach = false,
    autoLibrary = false, autoBreaker = false, antiHazards = false,
    speedrun = false, cameraFov = false, fovValue = 90,
    confetti = true, pulse = true, cursorGlow = true}
local state = table.clone(defaults)
local theme = palettes[state.palette].colors
local paints = {}
local function paint(obj, property, value)
    if type(value) == "string" then
        table.insert(paints, {obj, property, value})
        value = theme[value]
    end
    obj[property] = value
    return obj
end
local refreshers = {}
local function bind(f) table.insert(refreshers, f) end
local function refresh()
    local nextTheme = palettes[state.palette].colors
    if nextTheme ~= theme then
        theme = nextTheme
        for _, binding in ipairs(paints) do binding[1][binding[2]] = theme[binding[3]] end
    end
    for _, f in ipairs(refreshers) do f(theme.accent, theme.secondary, theme.dusk) end
end
local function animate(obj, props)
    Tween:Create(obj, TweenInfo.new(state.motion and 0.19 or 0, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props):Play()
end
local function round(obj, radius)
    new("UICorner", obj, {CornerRadius = UDim.new(0, radius)})
end
local function border(obj, color)
    return paint(new("UIStroke", obj, {Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}), "Color", color or line)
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
local function label(parent, text, x, y, w, h, size, color, font, align)
    local obj = rect(parent, x, y, w, h, nil, nil, "TextLabel")
    obj.Text, obj.TextSize = text, size
    paint(obj, "TextColor3", color or ink)
    obj.Font, obj.TextXAlignment = font or normal, align or Enum.TextXAlignment.Left
    obj.TextTruncate = Enum.TextTruncate.AtEnd
    return obj
end
local function button(parent, text, x, y, w, h, color, size, textColor)
    local obj = rect(parent, x, y, w, h, color, 10, "TextButton")
    obj.Text, obj.TextSize, obj.Font = text, size or 13, bold
    obj.AutoButtonColor = false
    paint(obj, "TextColor3", textColor or ink)
    local hover = rect(obj, 0, 0, w, h, ink, 10)
    hover.BackgroundTransparency = 1
    obj.MouseEnter:Connect(function() animate(hover, {BackgroundTransparency = 0.93}) end)
    obj.MouseLeave:Connect(function() animate(hover, {BackgroundTransparency = 1}) end)
    return obj
end
local function card(parent, x, y, w, h)
    local box = rect(parent, x, y, w, h, surface, 15)
    border(box)
    return box
end
local function dot(parent, x, y, diameter, color)
    return rect(parent, x-diameter/2, y-diameter/2, diameter, diameter, color, diameter)
end
local function branch(parent, x1, y1, x2, y2, width, color)
    local dx, dy = x2-x1, y2-y1
    local length = math.sqrt(dx*dx + dy*dy)
    local part = rect(parent, (x1+x2-length)/2, (y1+y2-width)/2, length+1, width, color, width)
    part.Rotation = math.deg(math.atan2(dy, dx))
    return part
end
local function flower(parent, x, y, r, angle, color)
    for i = 0, 4 do
        local deg = angle + i*72
        local theta = math.rad(deg)
        local petal = rect(parent, x + math.sin(theta)*r*.53-r*.34,
            y - math.cos(theta)*r*.53-r*.48, r*.68, r*.96, color, r)
        petal.Rotation = deg
    end
    dot(parent, x, y, r*.42, "bud")
end
local function logo(parent, x, y, r)
    local pivot = rect(parent, x-r, y-r, 2*r, 2*r)
    pivot.Name = "Flower"
    flower(pivot, r, r, r, 12, "accent")
    return pivot
end

local W, H = 636, 464
local confettiPieces = {}
local espGui = new("ScreenGui", CoreGui or container, {
    Name = "BysterDoorsESP", ResetOnSpawn = false, IgnoreGuiInset = true,
    DisplayOrder = 1190, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local espLayer = rect(espGui, 0, 0, 0, 0)
espLayer.Size = UDim2.fromScale(1, 1)
local noticeGui = new("ScreenGui", CoreGui or container, {
    Name = "BysterDoorsNotices", ResetOnSpawn = false, IgnoreGuiInset = true,
    DisplayOrder = 1300, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local fovRing = rect(espGui, 0, 0, 1, 1)
fovRing.AnchorPoint = Vector2.new(.5, .5)
round(fovRing, 100000)
local fovStroke = border(fovRing, "accent")
fovStroke.Thickness = 1.5
local targetOuter = rect(espGui, 0, 0, 9, 9, "shade", 5)
targetOuter.AnchorPoint = Vector2.new(.5, .5)
local targetDot = rect(targetOuter, 2, 2, 5, 5, "accent", 3)
gui.Destroying:Connect(function()
    if espGui.Parent then espGui:Destroy() end
    if noticeGui.Parent then noticeGui:Destroy() end
end)
local viewport = rect(gui, 0, 0, 0, 0)
viewport.ZIndex = 2
viewport.Size = UDim2.fromScale(1, 1)
local backdrop = rect(viewport, 0, 0, 0, 0, "shade")
backdrop.Size, backdrop.BackgroundTransparency = UDim2.fromScale(1, 1), 0.52
local window = rect(viewport, 0, 0, W, H, base, 21)
window.Name, window.Active = "Byster Hub", true
border(window, "muted")
local scale = new("UIScale", window, {Scale = 1})
local origin, drag, sliderDrag
local function place(x, y)
    local size, s = viewport.AbsoluteSize, scale.Scale
    x = math.clamp(x, 0, math.max(0, size.X - W*s))
    y = math.clamp(y, 0, math.max(0, size.Y - H*s))
    origin = Vector2.new(x, y)
    window.Position = px(math.round(x), math.round(y))
end
local function fit(recenter)
    local size, last = viewport.AbsoluteSize, scale.Scale
    if size.X < 1 or size.Y < 1 then return end
    local reserve = state.watermark and 60 or 0
    local s = math.max(0.01, math.min(state.zoom/100, (size.X-16)/W, (size.Y-16-reserve)/H))
    scale.Scale = s
    if not origin then
        place(12,(size.Y-H*s+reserve)/2)
    elseif recenter then
        place((size.X-W*s)/2, (size.Y-H*s+reserve)/2)
    else
        place(origin.X + (last-s)*W/2, origin.Y + (last-s)*H/2)
    end
end
viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() fit(false) end)
local header = rect(window, 0, 0, 540, 62)
header.Active = true
local menuFlower = logo(header, 34, 31, 14)
label(header, "Byster Hub", 59, 12, 158, 38, 21, ink, bold)
label(header, " /   Doors", 180, 14, 132, 38, 15, "accent", bold)
local meter = rect(header, 423, 14, 112, 34, surface, 12)
border(meter)
for i, height in ipairs({6,10,16,12}) do
    rect(meter, 8+i*5, 25-height, 3, height, i<3 and "secondary" or "accent", 2)
end
local fpsLabel = label(meter, "—", 32, 0, 40, 34, 16, ink, bold, right)
label(meter, "FPS", 77, 1, 32, 34, 11, "accent", bold)
local minimize = button(window, "–", 546, 14, 34, 34, surface, 21)
local close = button(window, "×", 586, 14, 34, 34, surface, 21, "pale")
local mode = "open"
local function pointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end
local function matches(start, input)
    return start == input or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
end
local function ended(active, input)
    return active and (not input or input == active.input or
        (input.UserInputType == Enum.UserInputType.MouseButton1 and active.input.UserInputType == input.UserInputType))
end

-- Preview the value while dragging and apply it on release so each tick
-- doesn't restart the search.
local function finishSlider()
    local active = sliderDrag
    sliderDrag = nil
    if active and active.value ~= state[active.key] then
        state[active.key] = active.value
        refresh()
    end
end
local function numberSlider(parent, title, key, x, y, w, low, high, step, unit, trackY)
    label(parent, title, x, y, w-66, 22, 15, ink, bold)
    local value = label(parent, "", x+w-64, y, 64, 22, 14, "accent", bold, right)
    local hit = button(parent, "", x-8, trackY-14, w+16, 28)
    hit.Name = key.."Slider"
    local rail = rect(hit, 8, 11, w, 6, raised, 3)
    local fill = rect(rail, 0, 0, 0, 6, "accent", 3)
    local knob = dot(rail, 0, 3, 16, "accent")
    dot(knob, 8, 8, 8, ink)
    local function show(n)
        local offset = w*(n-low)/(high-low)
        fill.Size, knob.Position = px(offset, 6), px(offset-8, -5)
        value.Text = n..unit
    end
    local function move(xPos)
        local t = math.clamp((xPos-rail.AbsolutePosition.X)/math.max(1, rail.AbsoluteSize.X), 0, 1)
        sliderDrag.value = low + step*math.round(t*(high-low)/step)
        show(sliderDrag.value)
    end
    hit.InputBegan:Connect(function(input)
        if not pointer(input) or drag or sliderDrag then return end
        sliderDrag = {input = input, key = key, move = move}
        move(input.Position.X)
    end)
    bind(function() show(sliderDrag and sliderDrag.key == key and sliderDrag.value or state[key]) end)
end

-- Position the watermark relative to the ScreenGui safe area.
local function makeWatermark(restore)
    local root = rect(viewport, 0, 8, 1, 44)
    root.Name, root.Active = "BysterHub", true
    local zoom = new("UIScale", root, {Scale = 1})
    local full = rect(root, 0, 3, 0, 38, base, 11)
    full.BackgroundTransparency = .08
    local halo = new("UIStroke", full, {Thickness = 4, Transparency = .88})
    paint(halo, "Color", "accent")
    local stripe = rect(full, 12, 0, 0, 2, Color3.new(1,1,1), 2)
    stripe.Size = UDim2.new(1,-24,0,2)
    local gradient = new("UIGradient", stripe, {})
    local fullFlower = logo(full, 18, 19, 10)
    local function width(text, size, font, cap)
        return math.min(cap, TextService:GetTextSize(text, size, font, Vector2.new(4096, 100)).X + 4)
    end
    local brandW = width("BysterHub", 15, bold, 115)
    local nameW = width(player.DisplayName, 13, normal, 140)
    label(full, "BysterHub", 30, 0, brandW, 38, 15, ink, bold)
    local function divider(x)
        rect(full, x, 11, 1, 16, "muted")
        return x+13
    end
    local x = divider(30+brandW+9)
    label(full, player.DisplayName, x, 0, nameW, 38, 13, ink)
    x = divider(x+nameW+10)
    local rate = label(full, "—", x, 0, 38, 38, 14, "accent", bold, right)
    label(full, "FPS", x+43, 1, 27, 38, 11, dim, bold)
    x = divider(x+80)
    local gameLabel = label(full, "Doors", x, 0, 155, 38, 13, "pale", bold)
    local compact = rect(root, 0, 0, 0, 44)
    local titleW = math.max(brandW, nameW, 118)
    local capsule = rect(compact, 14, 3, titleW+52, 38, base, 19)
    border(capsule)
    label(capsule, "BysterHub", 39, 2, titleW, 18, 14, ink, bold)
    local subtitle = label(capsule, player.DisplayName, 39, 19, titleW, 16, 12, dim)
    local orb = dot(compact, 22, 22, 44, base)
    local ring = border(orb, "accent")
    ring.Thickness = 2
    local compactFlower = logo(orb, 22, 22, 14)
    local hit = rect(root, 0, 0, 0, 0, nil, nil, "TextButton")
    hit.Size, hit.Text, hit.AutoButtonColor = UDim2.fromScale(1,1), "", false
    local target, movement, anchorX, anchorY
    local function position(cx, y)
        local view = viewport.AbsoluteSize
        local w = target*zoom.Scale
        local left = math.clamp(cx-w/2, 0, math.max(0, view.X-w))
        local top = math.clamp(y, 0, math.max(0, view.Y-44*zoom.Scale))
        root.Position = px(math.round(left), math.round(top))
    end
    local function layout()
        local small = state.compact or (mode == "mini" and not state.watermark)
        root.Visible = mode == "mini" or (mode == "open" and state.watermark)
        compact.Visible, full.Visible = small, not small
        local view = viewport.AbsoluteSize
        local gameW = math.max(84,width(gameLabel.Text, 13, bold, 155))
        gameLabel.Size = px(gameW,38)
        local fullWidth = x+gameW+14
        local desired = small and titleW+66 or fullWidth
        if target and target ~= desired and not small and state.motion then
            Tween:Create(full,TweenInfo.new(.2,Enum.EasingStyle.Cubic,Enum.EasingDirection.Out),{Size=px(fullWidth,38)}):Play()
        else
            full.Size = px(fullWidth,38)
        end
        target = desired
        root.Size, compact.Size = px(target,44), px(titleW+66,44)
        zoom.Scale = math.clamp((view.X-16)/target, .01, 1)
        position((anchorX or .5)*view.X, anchorY and anchorY*view.Y or 9)
    end
    bind(function(a,b)
        gradient.Color = ColorSequence.new(a,b)
        layout()
    end)
    viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    hit.InputBegan:Connect(function(input)
        if pointer(input) and not movement then
            movement = {input=input, start=input.Position, left=root.Position.X.Offset, top=root.Position.Y.Offset}
        end
    end)
    listen(Input.InputChanged, function(input)
        if not movement or not matches(movement.input, input) then return end
        local dx = input.Position.X-movement.start.X
        local dy = input.Position.Y-movement.start.Y
        if dx*dx+dy*dy < 25 and not movement.moved then return end
        movement.moved = true
        position(movement.left+target*zoom.Scale/2+dx, movement.top+dy)
        anchorX = (root.Position.X.Offset+target*zoom.Scale/2)/math.max(1,viewport.AbsoluteSize.X)
        anchorY = root.Position.Y.Offset/math.max(1,viewport.AbsoluteSize.Y)
    end)
    listen(Input.InputEnded, function(input)
        if not ended(movement,input) then return end
        local click = not movement.moved
        movement = nil
        if click and mode == "mini" then restore() end
    end)
    listen(Input.WindowFocusReleased, function() movement = nil end)
    return {
        showMove = function(move)
            gameLabel.Text = move or "Doors"
            subtitle.Text = move or player.DisplayName
            layout()
        end,
        layout = layout,
        reset = function() anchorX,anchorY=nil,nil layout() end,
        rate = rate,
        pulse = function(t, angle)
            if not root.Visible then return end
            local visibleFlower = compact.Visible and compactFlower or fullFlower
            visibleFlower.Rotation = angle
            local p = .5+.5*math.sin(t/(compact.Visible and .4 or .5))
            halo.Transparency = 1-(30+50*p)/255
            stripe.BackgroundTransparency = 1-(150+105*p)/255
            ring.Transparency = stripe.BackgroundTransparency
        end,
    }
end
local hud
local function setMode(nextMode)
    finishSlider()
    mode, drag = nextMode, nil
    window.Visible = mode == "open"
    if mode == "hidden" then fovRing.Visible, targetOuter.Visible = false, false end
    hud.layout()
    backdrop.Visible = window.Visible and state.dim
end
hud = makeWatermark(function() setMode("open") end)
local function toggleMini() setMode(mode == "open" and "mini" or "open") end
minimize.Activated:Connect(toggleMini)
close.Activated:Connect(function() gui:Destroy() end)

-- Bottom navigation. Each page is 596 × 320.
local nav = rect(window, 20, 398, 596, 48, surface, 14)
local cursor = rect(nav, 5, 5, 146, 38, ink, 10)
local glow = new("UIGradient", cursor, {})
bind(function(a, b) glow.Color = ColorSequence.new(a, b) end)
local pages, tabs = {}, {}
local function openTab(id)
    finishSlider()
    for i, page in ipairs(pages) do
        page.Visible = i == id
        tabs[i].TextColor3 = i == id and theme.base or theme.dim
    end
    animate(cursor, {Position = px(5+(id-1)*147, 5)})
end
for i, title in ipairs({"Game", "Visuals", "World", "Settings"}) do
    local tab = button(nav, title, 5+(i-1)*147, 5, 146, 38)
    local page = rect(window, 20, 62, 596, 320)
    page.Name = title
    pages[i], tabs[i] = page, tab
    tab.Activated:Connect(function() openTab(i) end)
end
local home, style, stats, options = table.unpack(pages)
for i=1,22 do
    local piece = rect(window,(i*83)%596,60+(i*37)%325,3+(i%3),3+(i%3),i%2==0 and "accent" or "secondary",2)
    piece.BackgroundTransparency = .65
    confettiPieces[i] = piece
end
bind(function()
    for i, page in ipairs(pages) do tabs[i].TextColor3 = page.Visible and theme.base or theme.dim end
end)

-- Draw the branch behind the portrait to keep the face visible.
local banner = rect(home, 0, 0, 596, 140, Color3.new(1,1,1), 16)
local sky = new("UIGradient", banner, {Rotation = 12})
bind(function(_, _, dusk) sky.Color = ColorSequence.new(theme.raised, dusk) end)
dot(banner, 434, 68, 130, "pale").BackgroundTransparency = .93
dot(banner, 434, 68, 111, "pale").BackgroundTransparency = .85
for _, path in ipairs({
    {587, 114, 551, 85, 8}, {552, 86, 521, 76, 6}, {522, 76, 482, 48, 5},
    {484, 49, 459, 20, 3}, {459, 20, 435, 14, 2},
    {550, 85, 548, 56, 4}, {548, 57, 532, 24, 3},
    {548, 58, 570, 36, 2}, {551, 86, 504, 101, 3}, {505, 100, 474, 96, 2},
    {505, 100, 472, 120, 1.5}, {493, 56, 502, 25, 2},
}) do branch(banner, path[1], path[2], path[3], path[4], path[5], "branch") end
local petals = {"accent", "pale", "petal"}
for i, coords in ipairs({
    {439,14,6},{460,19,8},{483,47,7},{498,30,11},{503,49,5},
    {529,28,12},{546,50,9},{566,38,12},
    {554,66,5},{522,78,12},{536,84,7},{508,94,8},{480,96,10},{470,119,7},
    {568,101,11},{579,88,6},{572,117,8},{494,110,4},
}) do flower(banner, coords[1], coords[2], coords[3], i*17, petals[i%3+1]) end
local lights = rect(banner, 0, 0, 596, 140)
local stars = {}
for i = 1, 21 do
    stars[i] = dot(lights, 253+(i*79)%321, 12+(i*47)%116, 2+i%3, "bud")
end
local rim = new("UIGradient", dot(banner, 434, 68, 100, Color3.new(1,1,1)), {Rotation=55})
bind(function(a,b) rim.Color = ColorSequence.new(a,b) end)
local portrait = dot(banner, 434, 68, 94, raised)
local fallback = label(portrait, string.upper(string.sub(player.Name, 1, 1)), 0, 0, 94, 94, 36, "pale", bold, center)
local photo = rect(portrait, 0, 0, 94, 94, nil, 47, "ImageLabel")
photo.Name, photo.ScaleType = "Headshot", Enum.ScaleType.Crop
task.spawn(function()
    for attempt = 1, 3 do
        if not gui.Parent then return end
        local ok, url, available = pcall(Players.GetUserThumbnailAsync, Players,
            player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size180x180)
        if not gui.Parent then return end
        if ok and available and url ~= "" then
            photo.Image = url
            local function loaded() fallback.Visible = not photo.IsLoaded end
            photo:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
            loaded()
            return
        end
        if attempt < 3 then task.wait(attempt) end
    end
end)
flower(banner, 397, 103, 12, 15, "accent")
flower(banner, 386, 90, 7, 21, "pale")
local gameStatus = label(banner, "Combat systems online", 22, 17, 324, 21, 14, "pale")
label(banner, player.DisplayName, 21, 40, 293, 39, 29, ink, bold)
local minimizeGame = button(banner, "Minimize   ·   K", 22, 90, 139, 34, "accent", 13, base)
minimizeGame.Activated:Connect(toggleMini)
local swap = button(banner, "Swap panels", 171, 90, 150, 34, surface, 13)
swap.Activated:Connect(function() state.swap = not state.swap refresh() end)

local function toggle(parent, key, title, x, y, width, height)
    height = height or 40
    local row = button(parent, "", x, y, width, height)
    label(row, title, 7, 0, width-62, height, 14)
    local track = rect(row, width-46, height/2-10, 38, 20, raised, 10)
    local handle = dot(track, 10, 10, 14, ink)
    bind(function(a)
        local on = state[key]
        animate(track, {BackgroundColor3 = on and a or theme.muted})
        animate(handle, {Position = px(on and 21 or 3, 3), BackgroundColor3 = on and theme.base or theme.ink})
    end)
    row.Activated:Connect(function()
        state[key] = not state[key]
        refresh()
    end)
end
local function heading(parent, text)
    label(parent, text, 18, 12, 250, 25, 15, ink, bold)
end
local quick = card(home, 306, 154, 290, 166)
numberSlider(quick, "Escape height", "escapeHeight", 18, 8, 254, 20, 150, 10, " studs", 36)
toggle(quick, "autoEscape", "Auto escape", 11, 52, 268, 26)
toggle(quick, "autoLoot", "Auto loot nearby drawers", 11, 78, 268, 26)
toggle(quick, "notifications", "Entity notifications", 11, 104, 268, 26)
toggle(quick, "speed", "WalkSpeed boost", 11, 130, 268, 26)

local function chart(parent, width, height, count)
    local segments, fills, step = {}, {}, width/(count-1)
    for i = 0, 2 do
        rect(parent,0,i*height/2,width,1,line).BackgroundTransparency = .45
    end
    for i = 1, count do
        local fill = rect(parent, (i-1)*step, height, step, 2, ink)
        fill.AnchorPoint = Vector2.new(0,1)
        new("UIGradient",fill,{Rotation=90,Transparency=NumberSequence.new(.76,1)})
        fills[i] = fill
        local segment = rect(parent, 0, 0, 0, 2, ink, 2)
        segment.AnchorPoint, segment.ZIndex = Vector2.new(.5,.5), 2
        segments[i] = segment
    end
    local last = dot(parent, width, 0, 7, "accent")
    last.ZIndex = 3
    bind(function(a, b)
        for i, part in ipairs(segments) do
            local c = b:Lerp(a,i/count)
            part.BackgroundColor3, fills[i].BackgroundColor3 = c,c
        end
    end)
    return function(samples)
        local peak = 1
        for j = math.max(1, #samples-count+1), #samples do peak = math.max(peak,samples[j]) end
        local prevY
        for i, part in ipairs(segments) do
            local fps = samples[#samples-count+i]
            part.Visible, fills[i].Visible = fps ~= nil and prevY ~= nil, fps ~= nil and prevY ~= nil
            if fps then
                local y = height*(1-.86*fps/peak)
                if prevY then
                    local dy = y-prevY
                    part.Size = px(math.sqrt(step*step+dy*dy)+1.5, 2.4)
                    part.Position = px((i-1.5)*step,(y+prevY)/2)
                    part.Rotation = math.deg(math.atan2(dy,step))
                    fills[i].Position = px((i-2)*step,height)
                    fills[i].Size = px(step+.15,height-(y+prevY)/2)
                end
                prevY = y
            end
        end
        last.Visible = prevY ~= nil
        if prevY then last.Position = px(width-3.5,prevY-3.5) end
    end
end
local overview = card(home, 0, 154, 292, 166)
heading(overview, "Entity status")
local moveLabel = label(overview, "All clear", 17, 37, 260, 42, 25, "accent", bold)
local detail = label(overview, "No active threat", 18, 79, 259, 23, 13, dim)
local analyze = button(overview, "Escape now", 15, 113, 262, 38, "accent", 14, base)
bind(function()
    overview.Position = px(state.swap and 304 or 0,154)
    quick.Position = px(state.swap and 0 or 306,154)
end)

-- Appearance
label(style, "Color theme", 0, 0, 300, 32, 20, ink, bold)
for i, p in ipairs(palettes) do
    local sample = button(style, "", (i-1)%4*151, 38+math.floor((i-1)/4)*58, 143, 50, surface)
    local edge = border(sample)
    local swatch = rect(sample, 8, 8, 34, 34, Color3.new(1,1,1), 10)
    new("UIGradient", swatch, {Color = ColorSequence.new(p.colors.accent, p.colors.dusk), Rotation = 55})
    flower(swatch, 17, 17, 11, 12, p.colors.pale)
    label(sample, p[1], 50, 0, 74, 50, 13, ink, bold)
    local chosen = dot(sample, 129, 25, 7, p.colors.accent)
    bind(function()
        chosen.Visible = state.palette == i
        edge.Color = chosen.Visible and p.colors.accent or theme.line
    end)
    sample.Activated:Connect(function() state.palette = i refresh() end)
end
local effects = card(style, 0, 158, 292, 162)
label(effects, "Entities & hazards", 18, 8, 250, 22, 15, ink, bold)
toggle(effects, "mobESP", "Monsters", 11, 32, 270, 29)
toggle(effects, "trapESP", "Traps & hazards", 11, 63, 270, 29)
toggle(effects, "drawerESP", "Searchable containers", 11, 94, 270, 29)
toggle(effects, "objectiveESP", "Objectives & hiding", 11, 125, 270, 29)
local widgets = card(style, 304, 158, 292, 162)
label(widgets, "Items & world", 18, 8, 250, 22, 15, ink, bold)
toggle(widgets, "itemESP", "Items & keys", 11, 32, 270, 29)
toggle(widgets, "goldESP", "Gold & coins", 11, 63, 270, 29)
toggle(widgets, "doorESP", "Doors & exits", 11, 94, 270, 29)
toggle(widgets, "flowerESP", "Rotating markers", 11, 125, 270, 29)

-- Local world appearance. Every original value is restored on close.
local applyWorld
do
local Lighting = game:GetService("Lighting")
local worldOriginals = {
    FogEnd = Lighting.FogEnd, ClockTime = Lighting.ClockTime,
    Brightness = Lighting.Brightness, GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
}
local colorCorrection = Lighting:FindFirstChild("BysterMM2Color")
local ownedColorCorrection = colorCorrection == nil
if not colorCorrection then
    colorCorrection = new("ColorCorrectionEffect", Lighting, {Name="BysterMM2Color", Enabled=false})
end
local colorOriginal = {
    Enabled = colorCorrection.Enabled, TintColor = colorCorrection.TintColor,
    Saturation = colorCorrection.Saturation, Brightness = colorCorrection.Brightness,
    Contrast = colorCorrection.Contrast,
}
local atmosphereOriginals, atmosphereOrder = {}, {}
local bloom, ownedBloom, bloomOriginal = nil, false, nil
local lightingActive, atmosphereDirty, worldActive, bloomActive = false, false, false, false
local function rememberAtmosphere(atmosphere)
    if atmosphere and not atmosphereOriginals[atmosphere] then
        local entry = {Input = atmosphere, Density = atmosphere.Density, Haze = atmosphere.Haze, Owned = false}
        atmosphereOriginals[atmosphere] = entry
        table.insert(atmosphereOrder, entry)
    end
end
local function restoreLighting()
    local o = worldOriginals
    if o.FogEnd ~= nil then Lighting.FogEnd = o.FogEnd end
    if o.ClockTime ~= nil then Lighting.ClockTime = o.ClockTime end
    if o.Brightness ~= nil then Lighting.Brightness = o.Brightness end
    if o.GlobalShadows ~= nil then Lighting.GlobalShadows = o.GlobalShadows end
    if o.Ambient ~= nil then Lighting.Ambient = o.Ambient end
    if o.OutdoorAmbient ~= nil then Lighting.OutdoorAmbient = o.OutdoorAmbient end
end
local function worldAtmosphere()
    for _, entry in ipairs(atmosphereOrder) do
        if not entry.Owned and entry.Input.Parent then return entry.Input end
    end
    for _, entry in ipairs(atmosphereOrder) do
        if entry.Owned and entry.Input.Parent then return entry.Input end
    end
    local created = new("Atmosphere", Lighting, {Name="BysterAtmosphere"})
    local entry = {Input = created, Owned = true}
    atmosphereOriginals[created] = entry
    table.insert(atmosphereOrder, entry)
    return created
end
local function restoreAtmospheres()
    for i = #atmosphereOrder, 1, -1 do
        local entry = atmosphereOrder[i]
        local a = entry.Input
        if entry.Owned then
            if a.Parent then a:Destroy() end
        elseif a.Parent then
            if entry.Density ~= nil then a.Density = entry.Density end
            if entry.Haze ~= nil then a.Haze = entry.Haze end
        end
        atmosphereOriginals[a] = nil
        atmosphereOrder[i] = nil
    end
end
local function restoreColor()
    if not colorCorrection then return end
    if ownedColorCorrection then
        if colorCorrection.Parent then colorCorrection.Enabled = false end
        return
    end
    if not colorCorrection.Parent then return end
    if colorOriginal.Enabled ~= nil then colorCorrection.Enabled = colorOriginal.Enabled end
    if colorOriginal.TintColor ~= nil then colorCorrection.TintColor = colorOriginal.TintColor end
    if colorOriginal.Saturation ~= nil then colorCorrection.Saturation = colorOriginal.Saturation end
    if colorOriginal.Brightness ~= nil then colorCorrection.Brightness = colorOriginal.Brightness end
    if colorOriginal.Contrast ~= nil then colorCorrection.Contrast = colorOriginal.Contrast end
end
local function restoreBloom()
    if not bloom then return end
    if bloom.Parent then
        if ownedBloom then
            bloom:Destroy()
        elseif bloomOriginal then
            if bloomOriginal.Enabled ~= nil then bloom.Enabled = bloomOriginal.Enabled end
            if bloomOriginal.Intensity ~= nil then bloom.Intensity = bloomOriginal.Intensity end
            if bloomOriginal.Size ~= nil then bloom.Size = bloomOriginal.Size end
            if bloomOriginal.Threshold ~= nil then bloom.Threshold = bloomOriginal.Threshold end
        end
    end
    bloom, ownedBloom, bloomOriginal = nil, false, nil
end
local white = Color3.new(1,1,1)
local function setNumber(obj, key, value)
    local current = obj[key]
    if type(current) ~= "number" or math.abs(current - value) > 1e-4 then obj[key] = value end
end
local function setBool(obj, key, value)
    if obj[key] ~= value then obj[key] = value end
end
local function setColor(obj, key, value)
    local current = obj[key]
    if math.abs(current.R - value.R) > 1e-4 or math.abs(current.G - value.G) > 1e-4 or math.abs(current.B - value.B) > 1e-4 then
        obj[key] = value
    end
end
function applyWorld()
    if state.world then
        worldActive = true
        if colorCorrection and colorCorrection.Parent then
            setBool(colorCorrection, "Enabled", true)
            setColor(colorCorrection, "TintColor", palettes[state.tint].colors.pale)
            setNumber(colorCorrection, "Saturation", state.saturation)
            setNumber(colorCorrection, "Brightness", state.brightness)
            setNumber(colorCorrection, "Contrast", state.contrast)
        end
    elseif worldActive then
        worldActive = false
        restoreColor()
    end
    if state.bloom then
        bloomActive = true
        if not bloom or not bloom.Parent then
            bloom = Lighting:FindFirstChild("BysterBloom")
            if bloom then
                ownedBloom = false
                bloomOriginal = {Enabled = bloom.Enabled, Intensity = bloom.Intensity, Size = bloom.Size, Threshold = bloom.Threshold}
            else
                bloom = new("BloomEffect", Lighting, {Name="BysterBloom"})
                ownedBloom = true
                bloomOriginal = nil
            end
        end
        if bloom then
            setBool(bloom, "Enabled", true)
            setNumber(bloom, "Intensity", state.bloomIntensity)
        end
    elseif bloomActive then
        bloomActive = false
        restoreBloom()
    end
    local lightingNeeded = state.atmosphere or state.noFog or state.fullbright
    if lightingNeeded then
        lightingActive = true
        restoreLighting()
    elseif lightingActive then
        lightingActive = false
        restoreLighting()
    end
    if state.atmosphere or state.noFog then
        atmosphereDirty = true
        for _, child in ipairs(Lighting:GetChildren()) do
            if child:IsA("Atmosphere") and not atmosphereOriginals[child] then rememberAtmosphere(child) end
        end
        if state.atmosphere then
            local a = worldAtmosphere()
            setNumber(a, "Density", 0.35)
            setNumber(a, "Haze", 2)
            setNumber(Lighting, "FogEnd", state.fog)
            setNumber(Lighting, "ClockTime", state.clockTime)
        end
        if state.noFog then
            for _, entry in ipairs(atmosphereOrder) do
                local a = entry.Input
                if a.Parent then
                    setNumber(a, "Density", 0)
                    setNumber(a, "Haze", 0)
                end
            end
            setNumber(Lighting, "FogEnd", 100000)
        end
    elseif atmosphereDirty then
        atmosphereDirty = false
        restoreAtmospheres()
    end
    if state.fullbright then
        setNumber(Lighting, "Brightness", 3)
        setBool(Lighting, "GlobalShadows", false)
        setColor(Lighting, "Ambient", white)
        setColor(Lighting, "OutdoorAmbient", white)
        setNumber(Lighting, "FogEnd", 100000)
    end
end
local function restoreWorld()
    restoreLighting()
    restoreAtmospheres()
    restoreBloom()
    if ownedColorCorrection then
        if colorCorrection and colorCorrection.Parent then colorCorrection:Destroy() end
        colorCorrection = nil
    else
        restoreColor()
    end
    lightingActive, atmosphereDirty, worldActive, bloomActive = false, false, false, false
end
releases[#releases+1] = restoreWorld

local colorCard = card(stats,0,0,292,192)
label(colorCard,"Color grading",18,8,260,22,15,ink,bold)
toggle(colorCard,"world","Enable color grading",11,30,270,26)
numberSlider(colorCard,"Saturation","saturation",18,58,254,-1,1,.1,"",86)
numberSlider(colorCard,"Brightness","brightness",18,102,254,-.3,.3,.05,"",130)
numberSlider(colorCard,"Contrast","contrast",18,146,254,-1,1,.1,"",174)
local atmosphereCard = card(stats,304,0,292,192)
label(atmosphereCard,"Lighting & atmosphere",18,8,270,22,15,ink,bold)
toggle(atmosphereCard,"atmosphere","Custom atmosphere",11,30,270,26)
numberSlider(atmosphereCard,"Fog distance","fog",18,58,254,30,1000,10,"",86)
numberSlider(atmosphereCard,"Time of day","clockTime",18,102,254,0,24,.5," h",130)
toggle(atmosphereCard,"fullbright","Fullbright",8,148,140,28)
toggle(atmosphereCard,"noFog","No fog",150,148,132,28)
local tintCard = card(stats,0,200,596,120)
label(tintCard,"Tint & lighting effects",18,8,280,22,15,ink,bold)
for i,p in ipairs(palettes) do
    local col,row = (i-1)%4, math.floor((i-1)/4)
    local tintButton = button(tintCard,p[1],18+col*76,34+row*28,72,23,surface,10)
    tintButton.TextColor3 = p.colors.accent
    local edge = border(tintButton)
    bind(function() edge.Color = state.tint == i and p.colors.accent or theme.line end)
    tintButton.Activated:Connect(function() state.tint, state.world = i, true refresh() end)
end
toggle(tintCard,"bloom","Bloom",352,32,226,26)
numberSlider(tintCard,"Bloom strength","bloomIntensity",360,64,190,0,1,.05,"",96)
end

-- Window settings
local controls = card(options, 0, 0, 596, 160)
label(controls, "Controls & camera", 18, 4, 250, 22, 15, ink, bold)
numberSlider(controls, "Window scale", "zoom", 18, 26, 270, 75, 125, 5, "%", 52)
numberSlider(controls, "ESP range", "maxDistance", 306, 26, 272, 100, 2000, 50, "", 52)
numberSlider(controls, "WalkSpeed", "walkSpeed", 18, 68, 270, 16, 75, 1, "", 94)
numberSlider(controls, "FOV override", "fovValue", 306, 68,272, 70, 120, 1, " deg", 94)
toggle(controls, "speedBypass", "AC bypass (Crouch clone)", 10, 110, 284, 22)
toggle(controls, "cameraFov", "Camera FOV control", 304, 110, 282, 22)
toggle(controls, "keyESP", "Highlight keys", 10, 134, 284, 22)
toggle(controls, "names", "Show ESP names", 304, 134, 282, 22)
local helpers = card(options, 0, 166, 596, 122)
label(helpers, "Prompts & helpers", 18, 4, 250, 20, 15, ink, bold)
toggle(helpers, "autoInteract", "Auto interact", 10, 26, 180, 22)
toggle(helpers, "instaInteract", "Instant interact", 198, 26, 188, 22)
toggle(helpers, "promptReach", "Prompt reach", 390, 26, 196, 22)
toggle(helpers, "autoLibrary", "Auto library code", 10, 52, 180, 22)
toggle(helpers, "autoBreaker", "Auto breaker", 198, 52, 188, 22)
toggle(helpers, "antiHazards", "Anti hazards", 390, 52, 196, 22)
toggle(helpers, "speedrun", "Speedrun timer", 10, 78, 178, 22)
numberSlider(helpers, "Loot range", "lootRange", 200, 76, 176, 4, 30, 1, " st", 102)
toggle(helpers, "tracers", "ESP tracers", 390, 78, 196, 22)
local reset = button(options, "Reset settings", 0, 292, 287, 28, surface, 13)
local recenter = button(options, "Center window", 301, 292, 295, 28, "accent", 13, base)
reset.Activated:Connect(function() state = table.clone(defaults) refresh() hud.reset() fit(true) end)
recenter.Activated:Connect(function() hud.reset() fit(true) end)
bind(applyWorld)
bind(function()
    meter.Visible = state.fps
    lights.Visible = state.sparks
    for _,piece in ipairs(confettiPieces) do piece.Visible = state.confetti end
    backdrop.Visible = false
    detail.Text = state.autoEscape and "Auto escape ready" or "Auto escape is off"
    fit(false)
end)
header.InputBegan:Connect(function(input)
    if pointer(input) and origin and not sliderDrag then
        drag = {input = input, start = input.Position, origin = origin}
    end
end)
listen(Input.InputChanged, function(input)
    if drag and matches(drag.input, input) then
        local delta = input.Position - drag.start
        place(drag.origin.X + delta.X, drag.origin.Y + delta.Y)
    elseif sliderDrag and matches(sliderDrag.input, input) then
        sliderDrag.move(input.Position.X)
    end
end)
local function releasePointer(input)
    if ended(drag,input) then drag = nil end
    if ended(sliderDrag,input) then finishSlider() end
end
listen(Input.InputEnded, releasePointer)
listen(Input.WindowFocusReleased, function() releasePointer(nil) end)
listen(Input.InputBegan, function(input, consumed)
    if consumed or Input:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.RightControl then
        setMode(mode == "hidden" and "open" or "hidden")
    elseif input.KeyCode == Enum.KeyCode.K then toggleMini() end
end)

local elapsed, frames, interval, samples = 0, 0, 0, {}
local function updateStats(fps)
    if not fps then return end
    if #samples == 80 then table.remove(samples, 1) end
    table.insert(samples, fps)
    local text = tostring(fps)
    fpsLabel.Text, hud.rate.Text = text, text
end
refresh()
openTab(1)
setMode("open")
updateStats()
local lastTick, flowerAngle = 0, 0
listen(Run.RenderStepped, function(dt)
    elapsed, frames, interval = elapsed+dt, frames+1, interval+dt
    if interval >= .5 then
        updateStats(math.round(frames/interval))
        frames, interval = 0, 0
    end
    if not state.motion then return end
    flowerAngle = (flowerAngle + dt*12) % 360
    if elapsed-lastTick < 1/30 then return end
    lastTick = elapsed
    hud.pulse(elapsed, flowerAngle)
    if window.Visible then
        menuFlower.Rotation = flowerAngle
        glow.Rotation = math.sin(elapsed*.8)*36
        menuFlower.Rotation = flowerAngle * (state.pulse and 1.5 or 1)
        if state.confetti then
            for i,piece in ipairs(confettiPieces) do
                piece.Position = px((i*83+elapsed*(4+i%4))%596,60+(i*37+elapsed*(6+i%3))%325)
                piece.Rotation = elapsed*(20+i)+i*19
            end
        end
        if home.Visible and state.sparks then
            for i, star in ipairs(stars) do
                star.BackgroundTransparency = .42 + .36*math.sin(elapsed*(1+i%4*.35)+i)
                star.Position = px(253+(i*79)%321+4*math.cos(elapsed+i), 12+(i*47)%116+5*math.sin(elapsed*.7+i))
            end
        end
    end
end)




-- Doors object ESP, alerts, proximity loot and threat escape.
local THREATS = {
    rush="Rush", ambush="Ambush", screech="Screech", eyes="Eyes", figure="Figure",
    seek="Seek", dupe="Dupe", halt="Halt", jack="Jack", timothy="Timothy",
    snare="Snare", a60="A-60", a90="A-90", a120="A-120", dread="Dread",
}
local ESCAPE_THREATS = {
    Rush=true, Ambush=true, ["A-60"]=true, ["A-120"]=true,
    ["Glitch Rush"]=true, ["Glitch Ambush"]=true, Blitz=true,
}
local COLORS = {
    Monster=Color3.fromRGB(255,76,102), Trap=Color3.fromRGB(255,126,72),
    Item=Color3.fromRGB(105,205,255), Gold=Color3.fromRGB(255,215,82),
    Door=Color3.fromRGB(164,127,255), Drawer=Color3.fromRGB(183,143,102),
    Objective=Color3.fromRGB(255,225,60), Hiding=Color3.fromRGB(92,226,128),
}
local function lowerName(object) return string.lower(object.Name) end
-- Exact Doors names from world/LiveEntities and room objects; newer builds use
-- separate Glitch/Backdoor variants and store them outside workspace.CurrentRooms.
local ENTITY_NAMES = {
    rush="Rush",rushmoving="Rush",rushnew="Rush",
    glitchrush="Glitch Rush",glitchrushmoving="Glitch Rush",glitchambushmoving="Glitch Ambush",
    backdoorrush="Blitz",backdoorrushmoving="Blitz",blitz="Blitz",
    ambush="Ambush",ambushmoving="Ambush",glitchambush="Glitch Ambush",
    screech="Screech",screechmodel="Screech",
    eyes="Eyes",eyesmodel="Eyes",lookman="Eyes",backdoorlookman="Lookman",
    figure="Figure",figuremoving="Figure",figurerig="Figure",figureragdoll="Figure",
    seek="Seek",seekmoving="Seek",seekmovingnewclone="Seek",seekrig="Seek",
    dupe="Dupe",halt="Halt",timothy="Timothy",snare="Snare",giggle="Giggle",giggleceiling="Giggle",
    a60="A-60",a60moving="A-60",a90="A-90",a120="A-120",a120moving="A-120",dread="Dread",
    jeff="Jeff",jeffthekiller="Jeff",jack="Jack",doorfake="Dupe",
    groundskeeper="Groundskeeper",liveentitybramble="Bramble",mandrakelive="Mandrake",
    grumblerig="Grumble",gloomegg="Gloom Egg",
}
local ENTITY_PATTERNS = {
    {"glitchrush","Glitch Rush"},{"glitchambush","Glitch Ambush"},{"backdoorrush","Blitz"},
    {"blitz","Blitz"},{"backdoorlookman","Lookman"},{"ambush","Ambush"},{"screech","Screech"},
    {"a120","A-120"},{"a60","A-60"},{"a90","A-90"},{"rush","Rush"},
    {"seek","Seek"},{"halt","Halt"},{"figure","Figure"},{"dread","Dread"},
    {"timothy","Timothy"},{"giggle","Giggle"},{"dupe","Dupe"},{"lookman","Eyes"},
    {"eyes","Eyes"},{"jeff","Jeff"},{"jack","Jack"},{"snare","Snare"},
    {"groundskeeper","Groundskeeper"},{"bramble","Bramble"},{"mandrake","Mandrake"},
    {"grumble","Grumble"},{"gloomegg","Gloom Egg"},{"doorfake","Dupe"},
}
local IGNORED_ENTITY_PARTS = {"setup","template","trigger","script","hint","spawn"}
local function exactEntity(name)
    local exact = ENTITY_NAMES[name]
    if exact then return exact end
    local base = string.gsub(name, "%(clone%)$", "")
    base = string.gsub(base, "clone$", "")
    local trimmed = string.gsub(base, "%d+$", "")
    if trimmed ~= name then
        exact = ENTITY_NAMES[base] or ENTITY_NAMES[trimmed]
        if exact then return exact end
    end
    return nil
end
local function entityName(object, strict)
    if not object or object.Name == nil then return nil end
    local name = string.lower(object.Name):gsub("[%s_%-]","")
    local exact = exactEntity(name)
    if exact then return exact end
    for _, marker in ipairs(IGNORED_ENTITY_PARTS) do
        if string.find(name,marker,1,true) then return nil end
    end
    if strict then return nil end
    for _, pair in ipairs(ENTITY_PATTERNS) do
        if string.find(name,pair[1],1,true) then return pair[2] end
    end
    return nil
end
local ITEM_NAMES = {
    bandage="Bandage",bandagepack="Bandage Pack",lighter="Lighter",flashlight="Flashlight",
    vitamins="Vitamins",lockpick="Lockpick",crucifix="Crucifix",crucifixwall="Crucifix",
    fuse="Fuse",lever=true,battery="Battery",batterypack="Battery Pack",candle="Candle",
    smoothie="Smoothie",shakelight="Shakelight",straplight="Straplight",scanner="Scanner",
    alarmclock="Alarm Clock",glowstick="Glowstick",glowsticks="Glowsticks",
    laserpointer="Laser Pointer",skeletonkey="Skeleton Key",bulklight="Bulklight",
    shears="Shears",holygrenade="Holy Grenade",compass="Compass",lantern="Lantern",
    starshot="Star Shot",starvial="Star Vial",starbottle="Star Bottle",starjug="Star Jug",
    stardustpickup="Stardust",shieldmini="Mini Shield",shieldbig="Big Shield",candy="Candy",
    lotuspickup="Lotus Petal",lotuspetalpickup="Lotus Petal",chestbox="Chest",
    chestboxlocked="Locked Chest",toolbox_locked="Locked Toolbox",toolbox="Toolbox",
}
local OBJECTIVE_NAMES = {
    electricalkeyobtain="Electrical Key",leverforgate="Gate Lever",livehintbook="Book",
    livebreakerpolepickup="Breaker",fuseobtain="Fuse",minesanchor="Anchor",
    waterpump="Water Pump",timerlever="Timer Lever",minesgenerator="Generator",
    minesgatebutton="Gate Button",libraryhintpaper="Hint Paper",
}
local HIDING_NAMES = {
    wardrobe="Closet",closet="Closet",bed="Bed",double_bed="Bed",rooms_locker="Locker",
    rooms_locker_fridge="Fridge",locker="Locker",locker_large="Locker",backdoor_wardrobe="Closet",
    toolshed="Closet",retro_wardrobe="Closet",circularvent="Vent",
}
local HIDING_PREFIXES = {"locker","wardrobe","closet"}
local DRAWER_PREFIXES = {"drawer","dresser","cabinet","toolbox"}
local HAZARD_NAMES = {
    Snare=true, GiggleCeiling=true, GloomEgg=true, Seek_Arm=true,
    ChandelierObstruction=true, ScaryWall=true, JeffTheKiller=true,
    BananaPeel=true, Lava=true, DoorFake=true, SeekFloodline=true,
}
local function bareName(object)
    local raw = tostring(object.Name or ""):gsub("%s*%(Clone%)$", "")
    return raw, string.lower(raw)
end
local function categoryOf(object, strict)
    local raw, name = bareName(object)
    local entity = entityName(object, strict)
    if entity == "Snare" or entity == "Dupe" then return "Trap",entity end
    if entity then return "Monster",entity end
    if OBJECTIVE_NAMES[name] then return "Objective",OBJECTIVE_NAMES[name] end
    if HIDING_NAMES[name] then return "Hiding",HIDING_NAMES[name] end
    for _, prefix in ipairs(HIDING_PREFIXES) do
        if string.sub(name, 1, #prefix) == prefix then
            return "Hiding", prefix == "locker" and "Locker" or "Closet"
        end
    end
    if name == "gold" or name == "goldpile" or name == "coin" then return "Gold","Gold" end
    if name == "keyobtain" or name == "key" or name == "skeletonkey" then return "Item","Key" end
    for _, prefix in ipairs(DRAWER_PREFIXES) do
        if string.sub(name, 1, #prefix) == prefix then return "Drawer","Container" end
    end
    if name == "door" or name == "elevator" or name == "exit" then return "Door","Door" end
    local item = ITEM_NAMES[name]
    if item then return "Item",type(item)=="string" and item or object.Name end
    return nil
end
local function rootPart()
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if root and humanoid and humanoid.Health > 0 then return root,humanoid end
end
local function objectPart(object)
    if object:IsA("BasePart") then return object end
    if object:IsA("Model") then
        if object.PrimaryPart then return object.PrimaryPart end
        for _, name in ipairs({"RushNew","RushMoving","AmbushMoving","A60","A120","HumanoidRootPart","UpperTorso","Torso","Head","CollisionPart"}) do
            local part = object:FindFirstChild(name, true)
            if part and part:IsA("BasePart") then return part end
        end
    end
    local found = object:FindFirstChildWhichIsA("BasePart", true)
    if found then return found end
    local parent = object.Parent
    local depth = 0
    while parent and parent ~= workspace and depth < 8 do
        if parent:IsA("BasePart") then return parent end
        if parent:IsA("Model") then
            local part = parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true)
            if part then return part end
        end
        parent = parent.Parent
        depth += 1
    end
end

local function isWithin(object, ancestor)
    local node = object
    local depth = 0
    while node and depth < 32 do
        if node == ancestor then return true end
        node = node.Parent
        depth += 1
    end
    return node == ancestor
end
local notify
do
local noticeList = rect(noticeGui,0,0,344,300)
noticeList.AnchorPoint = Vector2.new(1,0)
noticeList.ZIndex = 60
new("UIListLayout",noticeList,{Padding=UDim.new(0,8),HorizontalAlignment=Enum.HorizontalAlignment.Right,SortOrder=Enum.SortOrder.LayoutOrder})
local function layoutNotices()
    noticeList.Position = UDim2.new(1,-18,0,18)
end
layoutNotices()
local notifyCount = 0
local function nativeNotify(title,subtitle)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = title, Text = subtitle, Duration = 4,
        })
    end)
end
local NOTICE_KINDS = {
    danger = {label="DANGER", sound=0.78, volume=1.15, pulses=3},
    warn = {label="ALERT", sound=0.95, volume=0.9, pulses=1},
    ok = {label="READY", sound=1.1, volume=0.7, pulses=0},
    info = {label="NOTICE", sound=1.15, volume=0.55, pulses=0},
}
-- Polished notice card: coloured rail, icon, kind pill, lifetime bar and a
-- pulsing outline + chime for danger alerts. Returns true when the card lives.
function notify(title,subtitle,color,native,kind)
    if not state.notifications then return false end
    title, subtitle = tostring(title or "Notice"), tostring(subtitle or "")
    kind = NOTICE_KINDS[kind or "info"] and (kind or "info") or "info"
    local meta = NOTICE_KINDS[kind]
    local accent = typeof(color) == "Color3" and color or theme.accent
    if native then nativeNotify(title,subtitle) end
    if not (gui.Parent and noticeGui.Parent) then
        if not native then nativeNotify(title,subtitle) end
        return false
    end
    local noticeHolder
    local ok, cardNotice = pcall(function()
        notifyCount += 1
        local height = kind == "danger" and 76 or 68
        local holder = rect(noticeList,0,0,336,height)
        noticeHolder = holder
        holder.Name = "Notice"
        holder.LayoutOrder = -notifyCount
        local card = rect(holder,0,0,336,height,"surface",14)
        card.Name = "Card"
        card.BackgroundTransparency = kind == "danger" and .04 or .08
        card.ZIndex = 61
        local gradient = new("UIGradient", card, {Rotation=90, Color=ColorSequence.new(theme.raised, theme.surface)})
        local stroke = new("UIStroke", card, {Thickness=kind=="danger" and 2 or 1, Transparency=kind=="danger" and 0 or .3, Color=accent, ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        local glow = new("UIStroke", card, {Thickness=3, Transparency=1, Color=accent, ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        local rail = rect(card,0,10,4,height-20,accent,2)
        rail.ZIndex = 62
        local badge = dot(card,34,height/2,36,accent)
        badge.ZIndex = 62
        local badgeDot = dot(card,34,height/2,30,Color3.new(1,1,1))
        badgeDot.BackgroundTransparency = .88
        badgeDot.ZIndex = 63
        local icon = label(card, kind=="ok" and "+" or (kind=="danger" and "!" or (kind=="warn" and "!" or "i")), 16, height/2-15, 36, 30, 20, "base", bold, center)
        icon.ZIndex = 64
        local titleLabel = label(card, title, 60, 11, 210, 23, 15, ink, bold)
        titleLabel.ZIndex = 63
        local pill = rect(card, 276, 13, 48, 18, accent, 7)
        pill.BackgroundTransparency = .78
        pill.ZIndex = 62
        local pillLabel = label(pill, meta.label, 0, 0, 48, 18, 9, accent, bold, center)
        pillLabel.ZIndex = 63
        local subLabel = label(card, subtitle, 60, 35, 262, 25, 12, dim)
        subLabel.ZIndex = 63
        local bar = rect(card, 12, height-6, 312, 3, accent, 2)
        bar.ZIndex = 63
        local barTrack = rect(card, 12, height-6, 312, 3, "muted", 2)
        barTrack.BackgroundTransparency = .8
        barTrack.ZIndex = 62
        if state.motion then
            local cardScale = new("UIScale", card, {Scale = 0.94})
            Tween:Create(cardScale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
            Tween:Create(bar, TweenInfo.new(4, Enum.EasingStyle.Linear), {Size = px(0, 3)}):Play()
        end
        if meta.sound and (kind == "danger" or kind == "warn" or native) then
            pcall(function()
                local sound = new("Sound", noticeGui, {SoundId="rbxasset://sounds/electronicpingshort.wav", Volume=meta.volume, PlaybackSpeed=meta.sound})
                if sound.Play then pcall(function() sound:Play() end) end
                task.delay(2, function() if sound.Parent then sound:Destroy() end end)
            end)
        end
        if kind == "danger" then
            task.spawn(function()
                for _ = 1, meta.pulses do
                    if not card.Parent or not noticeGui.Parent then return end
                    Tween:Create(glow, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {Transparency=0, Thickness=4}):Play()
                    task.wait(0.22)
                    if not card.Parent or not noticeGui.Parent then return end
                    Tween:Create(glow, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {Transparency=.85, Thickness=1}):Play()
                    task.wait(0.22)
                end
            end)
        end
        task.delay(4, function()
            if not card.Parent then return end
            pcall(function() animate(card, {BackgroundTransparency=1}) end)
            pcall(function() animate(rail, {BackgroundTransparency=1}) end)
            pcall(function() animate(bar, {BackgroundTransparency=1}) end)
            pcall(function() animate(titleLabel, {TextTransparency=1}) end)
            pcall(function() animate(subLabel, {TextTransparency=1}) end)
            pcall(function() animate(stroke, {Transparency=1}) end)
            pcall(function() animate(glow, {Transparency=1}) end)
            task.wait(.2)
            if holder.Parent then holder:Destroy() end
        end)
        return holder
    end)
    if not ok or not cardNotice then
        if noticeHolder and noticeHolder.Parent then pcall(function() noticeHolder:Destroy() end) end
        if not native then nativeNotify(title,subtitle) end
        return false
    end
    noticeGui.Enabled = true
    return true
end
end

local visuals, activeThreats, knownPrompts = {},{},{}
local notifiedAt = {}
local breakerBoxes = setmetatable({}, {__mode="k"})
local knownHazards = setmetatable({}, {__mode="k"})
local onHazardFound
local promptOriginals = setmetatable({}, {__mode="k"})
local function applyPrompt(prompt)
    if not prompt then return end
    local o = promptOriginals[prompt]
    if not o then
        o = {hold=prompt.HoldDuration, range=prompt.MaxActivationDistance, los=prompt.RequiresLineOfSight}
        promptOriginals[prompt] = o
    end
    local hold = state.instaInteract and 0 or o.hold
    if hold ~= nil and prompt.HoldDuration ~= hold then prompt.HoldDuration = hold end
    local range = o.range
    if state.promptReach and type(o.range) == "number" then range = o.range*2 end
    if range ~= nil and prompt.MaxActivationDistance ~= range then prompt.MaxActivationDistance = range end
    if o.los ~= nil and prompt.RequiresLineOfSight ~= o.los then prompt.RequiresLineOfSight = o.los end
end
local function restorePrompts()
    for prompt, o in pairs(promptOriginals) do
        if prompt.Parent then
            pcall(function()
                if o.hold ~= nil then prompt.HoldDuration = o.hold end
                if o.range ~= nil then prompt.MaxActivationDistance = o.range end
                if o.los ~= nil then prompt.RequiresLineOfSight = o.los end
            end)
        end
        promptOriginals[prompt] = nil
    end
end
releases[#releases+1] = restorePrompts
local onThreatSpawned
local function removeVisual(object)
    local entry = visuals[object]
    if entry then
        if entry.root.Parent then entry.root:Destroy() end
        if entry.tracer and entry.tracer.Parent then entry.tracer:Destroy() end
        visuals[object]=nil
    end
end
local function createVisual(object,category,title)
    if visuals[object] then return end
    local count = 0
    for _ in pairs(visuals) do count += 1 end
    if count >= 260 then return end
    local root = rect(espLayer,0,0,190,55)
    root.Visible = false
    local color = COLORS[category] or COLORS.Item
    local box = rect(root,35,18,100,50)
    box.Visible = category == "Monster"
    local stroke = new("UIStroke",box,{Color=color,Thickness=category=="Monster" and 2 or 1,Transparency=.15})
    local titleLabel = label(root,title,0,0,190,19,12,color,bold,center)
    titleLabel.TextStrokeTransparency = .2
    titleLabel.Visible = state.names
    local distance = label(root,"",0,0,160,16,11,"pale",normal,center)
    distance.TextStrokeTransparency = .2
    distance.Position = px(15, category == "Monster" and 72 or 37)
    local flowerRoot = rect(root,81,20,28,28)
    flowerRoot.Visible = state.flowerESP
    local petals = {}
    for i=1,5 do local a=math.rad(i*72) petals[i]=dot(flowerRoot,14+math.cos(a)*9,14+math.sin(a)*9,7,color) end
    local centerDot = dot(flowerRoot,14,14,8,"pale")
    local tracer = rect(espLayer,0,0,1,1.5,color,1)
    -- Rotation pivots around the object center, so the line is positioned by
    -- its midpoint to span from the bottom-center origin to the target.
    tracer.AnchorPoint = Vector2.new(.5,.5)
    tracer.BackgroundTransparency = .55
    tracer.Visible = false
    visuals[object] = {
        root=root, box=box, title=titleLabel, distance=distance, flower=flowerRoot,
        petals=petals, tracer=tracer, category=category, label=title, color=color,
        part=objectPart(object), shown=false, tracerShown=false, titleShown=state.names,
        flowerShown=state.flowerESP, lastDistText=nil,
    }
end
local function register(object, strict)
    if not object or visuals[object] then return end
    if object:IsA("ProximityPrompt") then knownPrompts[object]=true applyPrompt(object) return end
    local category,title = categoryOf(object, strict)
    local container = object:IsA("Model") or object:IsA("Tool")
    if category == "Drawer" or category == "Door" or category == "Item" or category == "Objective" or category == "Hiding" then
        if not container then return end
    end
    if category and objectPart(object) then createVisual(object,category,title) end
end
local function trackEntity(object, strict)
    if not object or object.Name == nil then return end
    local entity = entityName(object, strict)
    if not entity then return end
    local known = activeThreats[object]
    activeThreats[object] = entity
    if onThreatSpawned then pcall(onThreatSpawned, object, entity) end
    if known or entity == "Snare" then return end
    local now = os.clock()
    if notifiedAt[entity] and now-notifiedAt[entity] <= 4 then return end
    notifiedAt[entity] = now
    local danger = ESCAPE_THREATS[entity] == true
    local subtitle = danger and (state.autoEscape and "Danger - auto escape watching" or "Danger - entity nearby") or "Entity detected nearby"
    local color = danger and Color3.fromRGB(255,76,102) or Color3.fromRGB(235,175,60)
    pcall(notify, entity.." spawned", subtitle, color, danger, danger and "danger" or "warn")
end

local function processObject(object, strict)
    if not object or object.Name == nil then return end
    if object.Name == "ElevatorBreaker" then breakerBoxes[object] = true end
    if HAZARD_NAMES[object.Name] and onHazardFound then onHazardFound(object) end
    register(object, strict)
    trackEntity(object, strict)
end

-- LiveEntities children, direct workspace children and their children are trusted
-- for fuzzy entity matching. Everything else (rooms, camera, decorations) needs an
-- exact entity name so objects like "RushRoom" or "Figure" cannot fake a threat.
local function entityScopeStrict(object)
    local live = liveContainer
    if live and not live.Parent then live = nil end
    if not live then live = workspace:FindFirstChild("LiveEntities") end
    if live and isWithin(object, live) then return false end
    local rooms = workspace:FindFirstChild("CurrentRooms")
    if rooms and isWithin(object, rooms) then return true end
    local parent = object.Parent
    if parent == workspace or (parent and parent.Parent == workspace) then
        return false
    end
    return true
end

local function trackEntityAncestors(object)
    local parent = object and object.Parent
    local depth = 0
    while parent and parent ~= workspace and depth < 10 do
        if parent:IsA("Model") then trackEntity(parent, entityScopeStrict(parent)) end
        parent = parent.Parent
        depth += 1
    end
end

local function bindLiveEntities()
    local container = workspace:FindFirstChild("LiveEntities")
    if container == liveContainer then return container end
    releaseLiveEntities()
    liveContainer = container
    if container then
        liveConnection = container.ChildAdded:Connect(function(object)
            task.defer(function()
                if not active or not gui.Parent then return end
                if not object or not object.Parent then return end
                if not liveContainer or liveContainer.Parent == nil then bindLiveEntities() end
                processObject(object, false)
                if object and (object:IsA("Sound") or object:IsA("Attachment") or object:IsA("ParticleEmitter")) then
                    trackEntityAncestors(object)
                end
            end)
        end)
    end
    return liveContainer
end

local function onObjectAdded(object)
    if not object or object.Name == nil or not object.Parent then return end
    processObject(object, entityScopeStrict(object))
    if object:IsA("Sound") or object:IsA("Attachment") or object:IsA("ParticleEmitter") then
        trackEntityAncestors(object)
    end
end

-- Doors stores spawned monsters in workspace.LiveEntities. Scan it explicitly so
-- detection does not depend on a single signal firing.
local function scanThreats()
    local live = bindLiveEntities()
    local containers = {workspace}
    if live then containers[#containers+1] = live end
    local camera = workspace.CurrentCamera
    if camera then containers[#containers+1] = camera end
    for _, container in ipairs(containers) do
        local strict = container ~= workspace and container ~= live
        for _, child in ipairs(container:GetChildren()) do
            processObject(child, strict)
        end
    end
    if camera then
        for _, object in ipairs(camera:GetDescendants()) do
            processObject(object, true)
        end
    end
    if live then
        for _, object in ipairs(live:GetDescendants()) do
            trackEntity(object, false)
            if object:IsA("Model") then register(object, false) end
        end
    end
end

local rooms
local function scanWorld()
    rooms = workspace:FindFirstChild("CurrentRooms")
    local live = bindLiveEntities()
    if rooms then
        for _, object in ipairs(rooms:GetDescendants()) do
            processObject(object, true)
        end
    end
    if live then
        for _, object in ipairs(live:GetDescendants()) do
            trackEntity(object, false)
            if object:IsA("Model") then register(object, false) end
        end
    end
    local camera = workspace.CurrentCamera
    if camera then
        for _, object in ipairs(camera:GetDescendants()) do
            processObject(object, true)
        end
    end
    for _, object in ipairs(workspace:GetChildren()) do
        processObject(object, false)
    end
end

listen(workspace.ChildAdded, function(object)
    if object and object.Name == "LiveEntities" then bindLiveEntities() end
    task.defer(function()
        if not active or not gui.Parent then return end
        onObjectAdded(object)
    end)
end)
listen(workspace.DescendantAdded, function(object)
    task.defer(function()
        if not active or not gui.Parent then return end
        onObjectAdded(object)
    end)
end)
listen(workspace.DescendantRemoving, function(object)
    removeVisual(object)
    activeThreats[object] = nil
    knownPrompts[object] = nil
end)
task.spawn(function() while active and gui.Parent do scanWorld() task.wait(2) end end)
task.spawn(function() while active and gui.Parent do scanThreats() task.wait(0.5) end end)

local isLootPrompt, triggerPrompt, runAutoLoot
do
local promptCooldown = {}
local promptDone = setmetatable({},{__mode="k"})
local IGNORE_PROMPTS = {
    HidePrompt=true, ClimbPrompt=true, PropPrompt=true, InteractPrompt=true,
    RiftPrompt=true, StarRiftPrompt=true, NoHidingLilBro=true, AnimatePrompt=true,
    RevivePrompt=true, SeatPrompt=true, SkipPrompt=true, HintPrompt=true,
    ManualOpenPrompt=true,
}
local FORBIDDEN_PROMPT_PARENTS = {Padlock=true, KeyObtainFake=true, Mandrake=true}
local function promptPosition(prompt)
    local parent = prompt.Parent
    if parent and parent:IsA("Attachment") then return parent.WorldPosition end
    local part = prompt.Parent and prompt.Parent:IsA("BasePart") and prompt.Parent or prompt:FindFirstAncestorWhichIsA("BasePart")
    return part and part.Position
end
local LOOT_NAMES = {
    drawer=true, dresser=true, cabinet=true, chest=true, chestbox=true, chestboxlocked=true,
    locker=true, toolbox=true, gold=true, goldpile=true, coin=true,
    key=true, keyobtain=true, skeletonkey=true,
}
local LOOT_ACTIONS = {open=true, search=true, collect=true, pickup=true, grab=true, take=true}
local LOOT_PREFIXES = {"drawer","dresser","cabinet","locker","chest","toolbox"}
local function isPickup(name) return ITEM_NAMES[name] and name ~= "lever" end
function isLootPrompt(prompt)
    local node = prompt
    while node and node ~= workspace do
        local name = lowerName(node)
        if LOOT_NAMES[name] or isPickup(name) then return true end
        for _,prefix in ipairs(LOOT_PREFIXES) do
            if string.sub(name,1,#prefix) == prefix then return true end
        end
        node = node.Parent
    end
    local objectText = string.lower(prompt.ObjectText or "")
    return LOOT_ACTIONS[string.lower(prompt.ActionText or "")] and (LOOT_NAMES[objectText] or isPickup(objectText)) or false
end
-- Executors expose fireproximityprompt; the native hold simulation is the fallback.
function triggerPrompt(prompt)
    if type(fireproximityprompt) == "function" then
        local ok, fired = pcall(fireproximityprompt, prompt)
        if ok and fired ~= false then return end
    end
    pcall(function()
        local hold = prompt.HoldDuration
        prompt.HoldDuration = 0
        task.delay(.1, function()
            pcall(function() prompt:InputHoldEnd() end)
            if prompt.Parent then pcall(function() prompt.HoldDuration = hold end) end
        end)
        local held = pcall(function() prompt:InputHoldBegin() end)
        if not held and prompt.Parent then prompt.HoldDuration = hold end
    end)
end
local function promptRealRange(prompt)
    local o = promptOriginals[prompt]
    return (o and tonumber(o.range)) or tonumber(prompt.MaxActivationDistance) or 10
end
local function promptSafe(prompt)
    local parent = prompt.Parent
    if not parent then return false end
    if IGNORE_PROMPTS[prompt.Name] then return false end
    if FORBIDDEN_PROMPT_PARENTS[parent.Name] then return false end
    local ok, shop = pcall(function() return parent:GetAttribute("JeffShop") end)
    if ok and shop then return false end
    for _, p in ipairs(Players:GetPlayers()) do
        local character = p.Character
        if character and (prompt == character or isWithin(prompt, character)) then return false end
    end
    return true
end
local function promptInteractable(prompt)
    if promptDone[prompt] or not promptSafe(prompt) then return false end
    -- DOORS sometimes disables drawer/chest prompts locally while the server still accepts them.
    if not prompt.Enabled and prompt.Name ~= "ActivateEventPrompt" and prompt.Name ~= "LootPrompt" then return false end
    return true
end
function runAutoLoot()
    if not state.autoLoot then return end
    local root = rootPart()
    if not root then return end
    local now = os.clock()
    for prompt in pairs(knownPrompts) do
        if prompt.Parent and prompt:IsA("ProximityPrompt") and
            (prompt.Enabled or prompt.Name == "ActivateEventPrompt" or prompt.Name == "LootPrompt") then
            local position = promptPosition(prompt)
            local reach = math.min(state.lootRange, promptRealRange(prompt) - 0.5)
            if position and reach > 0 and (position-root.Position).Magnitude <= reach then
                local loot = promptSafe(prompt) and isLootPrompt(prompt)
                if loot and (not promptCooldown[prompt] or now-promptCooldown[prompt] > 1) then
                    promptCooldown[prompt] = now
                    triggerPrompt(prompt)
                end
            end
        elseif not prompt.Parent then
            knownPrompts[prompt] = nil
            promptCooldown[prompt] = nil
            promptDone[prompt] = nil
        end
    end
end
local function runAutoInteract()
    if not state.autoInteract then return end
    local root = rootPart()
    if not root then return end
    local now = os.clock()
    for prompt in pairs(knownPrompts) do
        if prompt.Parent and prompt:IsA("ProximityPrompt") then
            if promptInteractable(prompt) then
                local position = promptPosition(prompt)
                local reach = math.min(state.lootRange, promptRealRange(prompt) - 0.5)
                if position and reach > 0 and (position-root.Position).Magnitude <= reach and
                    (not promptCooldown[prompt] or now-promptCooldown[prompt] > 1) then
                    promptCooldown[prompt] = now
                    if prompt.Name == "ActivateEventPrompt" or prompt.Name == "LootPrompt" then promptDone[prompt] = true end
                    triggerPrompt(prompt)
                end
            end
        elseif not prompt.Parent then
            knownPrompts[prompt] = nil
            promptCooldown[prompt] = nil
            promptDone[prompt] = nil
        end
    end
end

-- Library door 50: read the hint paper and combo panel, then optionally send the code to PL.
local lastLibraryCode, lastLibrarySent
local function libraryCode()
    local paper
    for _, p in ipairs(Players:GetPlayers()) do
        local character = p.Character
        if character then
            paper = character:FindFirstChild("LibraryHintPaper") or character:FindFirstChild("LibraryHintPaperHard")
        end
        if not paper then
            local backpack = p:FindFirstChild("Backpack")
            if backpack then
                paper = backpack:FindFirstChild("LibraryHintPaper") or backpack:FindFirstChild("LibraryHintPaperHard")
            end
        end
        if paper then break end
    end
    if not paper then return nil end
    local ui = paper:FindFirstChild("UI")
    if not ui then return nil end
    local playerGui = player.PlayerGui
    local perm = playerGui and playerGui:FindFirstChild("PermUI")
    local hints = perm and perm:FindFirstChild("Hints")
    if not hints then return nil end
    local hintIcons = {}
    for _, hint in ipairs(hints:GetChildren()) do
        if hint.Name == "Icon" and hint:FindFirstChild("TextLabel") then table.insert(hintIcons, hint) end
    end
    local resolved = {}
    for _, slot in ipairs(ui:GetChildren()) do
        local position = tonumber(slot.Name)
        if position and position >= 1 and position <= 5 and slot:IsA("ImageLabel") then
            local offset = slot.ImageRectOffset
            local sx = offset and (offset.X or offset.x)
            for _, icon in ipairs(hintIcons) do
                local iconOffset = icon.ImageRectOffset
                if iconOffset and (iconOffset.X or iconOffset.x) == sx then
                    resolved[position] = icon.TextLabel.Text
                    break
                end
            end
        end
    end
    local slots = {}
    for position = 1, 5 do slots[position] = resolved[position] or "_" end
    return table.concat(slots)
end
local function runLibrary()
    local code = libraryCode()
    if not code then
        lastLibraryCode = nil
        return
    end
    local complete = not string.find(code, "_", 1, true)
    if code ~= lastLibraryCode then
        lastLibraryCode = code
        if complete then
            pcall(notify, "Library code found", "Code: "..code, Color3.fromRGB(110,190,120), false, "ok")
        else
            pcall(notify, "Library hint", "Code so far: "..code, Color3.fromRGB(235,175,60), false, "info")
        end
    end
    if state.autoLibrary and complete and lastLibrarySent ~= code then
        local remotes = Rep:FindFirstChild("RemotesFolder")
        local remote = remotes and remotes:FindFirstChild("PL")
        if remote and (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
            lastLibrarySent = code
            pcall(function() remote:FireServer(code) end)
        end
    end
end

-- Elevator breaker (door 100): match the switch ID to the code display and flip it.
local switchOriginals = setmetatable({}, {__mode="k"})
local function rememberSwitch(switch, constraint)
    if not switchOriginals[switch] then
        switchOriginals[switch] = {
            Enabled = switch:GetAttribute("Enabled"),
            Constraint = constraint,
            Target = constraint and constraint.TargetPosition,
        }
    end
end
local function restoreBreakers()
    for switch, original in pairs(switchOriginals) do
        if switch.Parent then
            pcall(function() switch:SetAttribute("Enabled", original.Enabled) end)
            if original.Constraint and original.Constraint.Parent then
                pcall(function() original.Constraint.TargetPosition = original.Target end)
            end
        end
        switchOriginals[switch] = nil
    end
end
local function runBreaker(part)
    if not state.autoBreaker or not part or not part.Parent then return end
    local surface = part:FindFirstChild("SurfaceGui")
    local root = surface and surface:FindFirstChild("Frame")
    local codeLabel = root and root:FindFirstChild("Code")
    if not codeLabel then return end
    local target = tonumber(codeLabel.Text)
    local display = codeLabel:FindFirstChild("Frame")
    if not target or not display then return end
    for _, item in ipairs(part:GetChildren()) do
        if item.Name == "BreakerSwitch" and tostring(item:GetAttribute("ID")) == tostring(target) then
            local want = display.BackgroundTransparency == 0
            if item:GetAttribute("Enabled") ~= want then
                local constraint = item:FindFirstChild("PrismaticConstraint")
                rememberSwitch(item, constraint)
                item:SetAttribute("Enabled", want)
                if constraint then constraint.TargetPosition = want and -0.2 or 0.2 end
                local sound = item:FindFirstChild("Sound")
                if sound and sound.Play then pcall(function() sound:Play() end) end
            end
            break
        end
    end
end
local function runBreakers()
    for part in pairs(breakerBoxes) do
        if part.Parent then runBreaker(part) else breakerBoxes[part] = nil end
    end
end
releases[#releases+1] = restoreBreakers

-- Hazard disarm: stop touch damage on traps/hazards, remembering original part flags.
local hazardParts = setmetatable({}, {__mode="k"})
local hazardsActive = false
local function rememberHazardPart(part)
    if not hazardParts[part] then
        hazardParts[part] = {CanTouch = part.CanTouch, CanCollide = part.CanCollide}
    end
end
local function disarmHazard(object)
    if not object or not object.Parent or not state.antiHazards then return end
    local name = object.Name
    local targets = {}
    if name == "Snare" or name == "GiggleCeiling" then
        local hitbox = object:FindFirstChild("Hitbox", true)
        if hitbox and hitbox:IsA("BasePart") then targets[1] = hitbox end
    elseif name == "DoorFake" then
        local hidden = object:FindFirstChild("Hidden", true)
        if hidden and hidden:IsA("BasePart") then targets[1] = hidden end
    else
        if object:IsA("BasePart") then targets[#targets+1] = object end
        for _, child in ipairs(object:GetDescendants()) do
            if child:IsA("BasePart") then targets[#targets+1] = child end
        end
    end
    local flood = name == "SeekFloodline"
    for _, part in ipairs(targets) do
        rememberHazardPart(part)
        if flood then
            if part.CanCollide ~= true then part.CanCollide = true end
        else
            if part.CanTouch ~= false then part.CanTouch = false end
        end
    end
end
local function restoreHazards()
    for part, original in pairs(hazardParts) do
        if part.Parent then
            pcall(function()
                if original.CanTouch ~= nil then part.CanTouch = original.CanTouch end
                if original.CanCollide ~= nil then part.CanCollide = original.CanCollide end
            end)
        end
        hazardParts[part] = nil
    end
end
local function reapplyHazards()
    for object in pairs(knownHazards) do
        if object.Parent then disarmHazard(object) else knownHazards[object] = nil end
    end
end
local function scanAllHazards()
    for _, object in ipairs(workspace:GetDescendants()) do
        if HAZARD_NAMES[object.Name] then
            knownHazards[object] = true
            disarmHazard(object)
        end
    end
end
onHazardFound = function(object)
    knownHazards[object] = true
    if state.antiHazards then disarmHazard(object) end
end
releases[#releases+1] = restoreHazards
bind(function()
    for prompt in pairs(knownPrompts) do
        if prompt.Parent then
            applyPrompt(prompt)
        else
            knownPrompts[prompt] = nil
            promptCooldown[prompt] = nil
            promptDone[prompt] = nil
        end
    end
    if state.antiHazards then
        if not hazardsActive then
            hazardsActive = true
            scanAllHazards()
        else
            reapplyHazards()
        end
    elseif hazardsActive then
        hazardsActive = false
        restoreHazards()
    end
    if not state.autoBreaker then restoreBreakers() end
end)
task.spawn(function() while active and gui.Parent do pcall(runAutoLoot) task.wait(.35) end end)
task.spawn(function() while active and gui.Parent do pcall(runAutoInteract) task.wait(.15) end end)
task.spawn(function() while active and gui.Parent do pcall(runLibrary) task.wait(.5) end end)
task.spawn(function()
    while active and gui.Parent do
        if state.autoBreaker then runBreakers() end
        if state.antiHazards then reapplyHazards() end
        task.wait(.2)
    end
end)
end

-- WalkSpeed. Plain mode writes Humanoid.WalkSpeed directly (cap 22). Bypass mode
-- follows the Doors Crouch trick: clone CollisionPart as CollisionClone, strip
-- CollisionCrouch, make it massless/non-colliding, report crouch every 50 ms and
-- drive WalkSpeed directly up to 75 so velocity checks are never involved.
local speedMemory = setmetatable({},{__mode="k"})
local bypass = {character = nil, clone = nil, lastFire = 0}
local crouchRemote, nextRemoteLookup = nil, 0
local function destroyBypassClone()
    local clone = bypass.clone
    bypass.clone = nil
    bypass.character = nil
    bypass.lastFire = 0
    if clone then pcall(function() if clone.Parent then clone:Destroy() end end) end
end
local function findCrouchRemote()
    if crouchRemote and crouchRemote.Parent then return crouchRemote end
    crouchRemote = nil
    local now = os.clock()
    if now < nextRemoteLookup then return nil end
    nextRemoteLookup = now + 0.5
    local folder = Rep:FindFirstChild("RemotesFolder")
    if not folder then folder = Rep:FindFirstChild("RemotesFolder", true) end
    if not folder then folder = workspace:FindFirstChild("RemotesFolder") end
    if not folder then return nil end
    local remote = folder:FindFirstChild("Crouch")
    if not remote then remote = folder:FindFirstChild("Crouch", true) end
    if remote and (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
        crouchRemote = remote
    end
    return crouchRemote
end
local function ensureBypassClone(character)
    if not character then destroyBypassClone() return nil end
    if bypass.character ~= character then
        destroyBypassClone()
        bypass.character = character
    end
    local clone = bypass.clone
    if clone and clone.Parent == character then return clone end
    if clone then pcall(function() if clone.Parent then clone:Destroy() end end) end
    bypass.clone = nil
    local collision = character:FindFirstChild("CollisionPart")
    if not collision then collision = character:FindFirstChild("CollisionPart", true) end
    if not collision or not collision:IsA("BasePart") then return nil end
    local ok, newClone = pcall(function() return collision:Clone() end)
    if not ok or not newClone then return nil end
    local built = pcall(function()
        newClone.Name = "CollisionClone"
        local crouch = newClone:FindFirstChild("CollisionCrouch", true)
        if crouch then crouch:Destroy() end
        newClone.CanCollide = false
        newClone.Anchored = false
        newClone.Massless = true
        newClone.RootPriority = 127
        newClone.Parent = character
    end)
    if not built or newClone.Parent ~= character then
        pcall(function() if newClone.Parent then newClone:Destroy() end end)
        return nil
    end
    bypass.clone = newClone
    return newClone
end
local function releaseMovement()
    destroyBypassClone()
    crouchRemote, nextRemoteLookup = nil, 0
    for humanoid, entry in pairs(speedMemory) do
        pcall(function() humanoid.WalkSpeed = entry.base end)
        speedMemory[humanoid] = nil
    end
end
local function applyMovement()
    local root,humanoid = rootPart()
    if not root or not humanoid then
        destroyBypassClone()
        return
    end
    local entry = speedMemory[humanoid]
    if not state.speed then
        if entry then
            pcall(function() humanoid.WalkSpeed = entry.base end)
            speedMemory[humanoid] = nil
        end
        destroyBypassClone()
        return
    end
    if not entry then entry = {base = humanoid.WalkSpeed} speedMemory[humanoid] = entry end
    if state.speedBypass then
        local clone = ensureBypassClone(player.Character)
        local remote = findCrouchRemote()
        if not clone or not remote then
            destroyBypassClone()
            pcall(function() humanoid.WalkSpeed = entry.base end)
            return
        end
        local now = os.clock()
        if now - bypass.lastFire >= 0.05 or now < bypass.lastFire then
            bypass.lastFire = now
            pcall(function() remote:FireServer(true, true) end)
        end
        humanoid.WalkSpeed = math.clamp(state.walkSpeed,16,75)
    else
        destroyBypassClone()
        humanoid.WalkSpeed = math.clamp(state.walkSpeed,16,22)
    end
end
releases[#releases+1] = releaseMovement

local escaped, savedPosition, lastThreat, manualUntil, escapedCharacter = false,nil,0,0,nil
local function escapeHeight()
    local height = tonumber(state.escapeHeight) or 50
    if height ~= height then height = 50 end
    return math.clamp(height, 5, 300)
end
local function clearEscape()
    escaped, savedPosition, manualUntil, escapedCharacter = false, nil, 0, nil
end
local function escapeUp(manual)
    local root = rootPart()
    if not root then return end
    if escaped and escapedCharacter ~= player.Character then clearEscape() end
    if not escaped then
        savedPosition = root.CFrame
        escapedCharacter = player.Character
    end
    escaped = true
    root.CFrame = savedPosition + Vector3.new(0,escapeHeight(),0)
    if manual then
        local now = os.clock()
        manualUntil, lastThreat = now+4, now
    end
end
local function returnDown()
    local root = rootPart()
    if escaped and savedPosition and root and player.Character == escapedCharacter then root.CFrame = savedPosition end
    clearEscape()
end
releases[#releases+1] = function()
    if escaped and savedPosition and rootPart() then pcall(returnDown) end
    clearEscape()
end
analyze.Activated:Connect(function() if escaped then returnDown() else escapeUp(true) end end)

-- Auto escape is evaluated every frame: spawn events trigger it immediately and
-- the lifted CFrame is re-applied each frame so physics cannot drag the player down.
local function findNearestThreat(root)
    if not root then return nil end
    local near = tonumber(state.escapeNear) or 0
    local far = tonumber(state.escapeFar) or 260
    if far < near then far = near end
    local best, bestName
    for object, name in pairs(activeThreats) do
        if not object.Parent or not isWithin(object, workspace) then
            activeThreats[object] = nil
        elseif ESCAPE_THREATS[name] then
            local part = objectPart(object)
            if part then
                local dx,dz = part.Position.X-root.Position.X, part.Position.Z-root.Position.Z
                local distance = math.sqrt(dx*dx+dz*dz)
                if distance >= near and distance <= far and (not best or distance < best) then
                    best, bestName = distance, name
                end
            end
        end
    end
    if best then return {distance=best, name=bestName} end
end
local lastDirectThreatScan = 0
local function trackDirectThreats(now)
    now = now or os.clock()
    if now >= lastDirectThreatScan and now - lastDirectThreatScan < .25 then return end
    lastDirectThreatScan = now
    local live = liveContainer
    if live and not live.Parent then live = nil end
    local containers = {workspace}
    if live then containers[2] = live end
    for _, container in ipairs(containers) do
        for _, child in ipairs(container:GetChildren()) do
            if not activeThreats[child] then trackEntity(child, true) end
        end
    end
end
onThreatSpawned = function(object, entity)
    if not state.autoEscape or not ESCAPE_THREATS[entity] then return end
    local root = rootPart()
    if not root then return end
    if escaped and escapedCharacter ~= player.Character then clearEscape() end
    local part = objectPart(object)
    if not part then return end
    local near = tonumber(state.escapeNear) or 0
    local far = tonumber(state.escapeFar) or 260
    if far < near then far = near end
    local dx,dz = part.Position.X-root.Position.X, part.Position.Z-root.Position.Z
    local distance = math.sqrt(dx*dx+dz*dz)
    if distance >= near and distance <= far then
        lastThreat = os.clock()
        if not escaped then escapeUp(false) end
    end
end

-- Camera FOV override. The original camera FOV is stored and restored on unload.
local applyCameraFov
do
local fovCamera, fovSaved = nil, nil
function applyCameraFov(camera)
    camera = camera or workspace.CurrentCamera
    if not camera then return end
    if state.cameraFov then
        if fovCamera ~= camera then
            if fovCamera and fovSaved ~= nil and fovCamera.Parent then
                pcall(function() fovCamera.FieldOfView = fovSaved end)
            end
            fovCamera = camera
            local ok, value = pcall(function() return camera.FieldOfView end)
            fovSaved = ok and value or nil
        end
        local target = math.clamp(tonumber(state.fovValue) or 90, 70, 120)
        if camera.FieldOfView ~= target then camera.FieldOfView = target end
    elseif fovCamera then
        if fovCamera == camera and fovSaved ~= nil then pcall(function() camera.FieldOfView = fovSaved end) end
        fovCamera, fovSaved = nil, nil
    end
end
local function restoreCameraFov()
    if fovCamera and fovCamera.Parent and fovSaved ~= nil then pcall(function() fovCamera.FieldOfView = fovSaved end) end
    fovCamera, fovSaved = nil, nil
end
releases[#releases+1] = restoreCameraFov
bind(applyCameraFov)
end

-- Speedrun overlay (compact HUD panel, door splits, stops on death or door 100 finish).
local updateSpeedrun
do
local timerFrame = rect(espGui, 0, 0, 184, 58, "surface", 14)
timerFrame.AnchorPoint = Vector2.new(1,0)
timerFrame.Position = UDim2.new(1,-24,0,96)
timerFrame.BackgroundTransparency = .06
border(timerFrame,"accent")
timerFrame.Visible = false
local timerLabel = label(timerFrame,"0:00.00",0,4,184,30,24,"accent",bold,center)
local timerSplit = label(timerFrame,"waiting for door 1",0,32,184,20,11,dim,normal,center)
local timerRun = {start=nil, stop=nil, room=0, splitAt=nil, lastSplit=nil, wasOn=false}
local function formatClock(seconds)
    seconds = math.max(0, seconds)
    return string.format("%d:%05.2f", math.floor(seconds/60), seconds%60)
end
local function latestDoor()
    local data = Rep:FindFirstChild("GameData")
    local latest = data and data:FindFirstChild("LatestRoom")
    if latest and tonumber(latest.Value) then return tonumber(latest.Value) end
    local ok, value = pcall(function() return tonumber(player:GetAttribute("CurrentRoom")) end)
    return ok and value or 0
end
local function playerAlive()
    local ok, attr = pcall(function() return player:GetAttribute("Alive") end)
    if ok and attr == false then return false end
    return rootPart() ~= nil
end
function updateSpeedrun()
    if not state.speedrun then
        if timerRun.wasOn then
            timerRun.start, timerRun.stop, timerRun.room = nil, nil, 0
            timerRun.splitAt, timerRun.lastSplit, timerRun.wasOn = nil, nil, false
            timerLabel.Text, timerSplit.Text = "0:00.00", "waiting for door 1"
        end
        if timerFrame.Visible then timerFrame.Visible = false end
        return
    end
    if not timerFrame.Visible then timerFrame.Visible = true end
    timerRun.wasOn = true
    local now = os.clock()
    local room = latestDoor()
    if not timerRun.start and room >= 1 then
        timerRun.start, timerRun.splitAt, timerRun.room, timerRun.stop = now, now, room, nil
    end
    if timerRun.start and not timerRun.stop then
        if room ~= timerRun.room then
            timerRun.lastSplit, timerRun.splitAt, timerRun.room = now - timerRun.splitAt, now, room
        end
        if not playerAlive() then
            timerRun.stop = now
            timerSplit.Text = string.format("died at door %d", room)
        else
            local data = Rep:FindFirstChild("GameData")
            local final = data and data:FindFirstChild("FinalCutscene")
            if room >= 100 and final and final.Value then
                timerRun.stop = now
                timerSplit.Text = "finished!"
            end
        end
    end
    if timerRun.start then
        timerLabel.Text = formatClock((timerRun.stop or now) - timerRun.start)
        if not timerRun.stop then
            timerSplit.Text = string.format("door %d  |  last %s", room,
                timerRun.lastSplit and string.format("%.1fs", timerRun.lastSplit) or "-")
        end
    else
        timerLabel.Text = "0:00.00"
        timerSplit.Text = "waiting for door 1"
    end
end
end

local updateEspVisuals
do
local espTimer = 0
local function readCameraViewport(cam) return cam.ViewportSize end
local function hideEntry(entry)
    if entry.shown then entry.shown = false entry.root.Visible = false end
    if entry.tracer and entry.tracerShown then entry.tracerShown = false entry.tracer.Visible = false end
end
function updateEspVisuals(camera, root, dt, now)
    espTimer += dt
    if espTimer < .04 then return end
    espTimer = 0
    if not camera or not root then
        for _, entry in pairs(visuals) do hideEntry(entry) end
        return
    end
    local rootPos = root.Position
    local viewSize = viewport.AbsoluteSize
    local okSize, camSize = pcall(readCameraViewport, camera)
    if okSize and camSize and type(camSize.X) == "number" and type(camSize.Y) == "number" and camSize.X > 0 and camSize.Y > 0 then
        viewSize = camSize
    end
    local x1, y1 = viewSize.X * .5, viewSize.Y - 2
    local maxDistance = tonumber(state.maxDistance) or 750
    local tracersOn, namesOn, flowerOn = state.tracers, state.names, state.flowerESP
    local flowerAngle = (math.floor(now * 11) * 5) % 360
    local rpx, rpy, rpz = rootPos.X, rootPos.Y, rootPos.Z
    for object, entry in pairs(visuals) do
        local part = entry.part
        if object.Parent and (not part or not part.Parent) then
            part = objectPart(object)
            entry.part = part
        end
        local enabled = entry.category == "Monster" and state.mobESP or entry.category == "Trap" and state.trapESP
            or entry.category == "Item" and state.itemESP or entry.category == "Gold" and state.goldESP
            or entry.category == "Door" and state.doorESP or entry.category == "Drawer" and state.drawerESP
            or entry.category == "Objective" and state.objectiveESP or entry.category == "Hiding" and state.objectiveESP
        if entry.label == "Key" then enabled = state.keyESP end
        if not object.Parent or not part or not part.Parent or not enabled then
            hideEntry(entry)
            continue
        end
        local pos = part.Position
        local ddx, ddy, ddz = pos.X - rpx, pos.Y - rpy, pos.Z - rpz
        local distance = math.sqrt(ddx*ddx + ddy*ddy + ddz*ddz)
        if distance > maxDistance then
            hideEntry(entry)
            continue
        end
        local screen, onscreen = camera:WorldToViewportPoint(pos)
        if not onscreen or not screen or screen.Z <= 0 then
            hideEntry(entry)
            continue
        end
        if not entry.shown then
            entry.shown = true
            entry.root.Visible = true
        end
        local rx, ry = screen.X - 95, screen.Y - 35
        if entry.lastX ~= rx or entry.lastY ~= ry then
            entry.lastX, entry.lastY = rx, ry
            entry.root.Position = px(rx, ry)
        end
        local distText = string.format("%d studs", math.floor(distance + .5))
        if entry.lastDistText ~= distText then
            entry.lastDistText = distText
            entry.distance.Text = distText
        end
        if entry.titleShown ~= namesOn then
            entry.titleShown = namesOn
            entry.title.Visible = namesOn
        end
        if entry.flowerShown ~= flowerOn then
            entry.flowerShown = flowerOn
            entry.flower.Visible = flowerOn
        end
        if flowerOn and entry.flowerAngle ~= flowerAngle then
            entry.flowerAngle = flowerAngle
            entry.flower.Rotation = flowerAngle
        end
        local tracer = entry.tracer
        if tracer then
            if tracersOn then
                local tdx, tdy = screen.X - x1, screen.Y - y1
                local length = math.sqrt(tdx*tdx + tdy*tdy)
                if length > 10 then
                    if not entry.tracerShown then
                        entry.tracerShown = true
                        tracer.Visible = true
                    end
                    local mx, my = (x1 + screen.X) * .5, (y1 + screen.Y) * .5
                    local rot = math.deg(math.atan2(tdy, tdx))
                    if entry.tracerX ~= mx or entry.tracerY ~= my or entry.tracerLen ~= length or entry.tracerRot ~= rot then
                        entry.tracerX, entry.tracerY, entry.tracerLen, entry.tracerRot = mx, my, length, rot
                        tracer.Position = px(mx, my)
                        tracer.Size = px(length, 1.5)
                        tracer.Rotation = rot
                    end
                elseif entry.tracerShown then
                    entry.tracerShown = false
                    tracer.Visible = false
                end
            elseif entry.tracerShown then
                entry.tracerShown = false
                tracer.Visible = false
            end
        end
    end
end
end

local renderAccumulator, worldAccumulator = 0, 0
listen(Run.RenderStepped,function(dt)
    local camera = workspace.CurrentCamera
    if fovRing.Visible then fovRing.Visible = false end
    if targetOuter.Visible then targetOuter.Visible = false end
    worldAccumulator += dt
    if worldAccumulator >= .2 then
        worldAccumulator = 0
        applyWorld()
    end
    applyCameraFov(camera)
    renderAccumulator += dt
    local tick = renderAccumulator >= .04
    if tick then renderAccumulator = 0 end
    applyMovement()
    local root = rootPart()
    local now = os.clock()
    if tick then trackDirectThreats(now) end
    if escaped and (not root or player.Character ~= escapedCharacter) then clearEscape() end
    local nearest = findNearestThreat(root)
    local manualActive = escaped and manualUntil > 0 and now < manualUntil
    if escaped and savedPosition and root and player.Character == escapedCharacter then
        if state.autoEscape and nearest then lastThreat = now end
        local delay = tonumber(state.escapeDelay) or 1
        if delay < 0 then delay = 0 end
        local holdUp = manualActive or (state.autoEscape and (nearest ~= nil or now - lastThreat < delay))
        if holdUp then
            root.CFrame = savedPosition + Vector3.new(0,escapeHeight(),0)
        else
            returnDown()
        end
    elseif root and state.autoEscape and nearest then
        lastThreat = now
        escapeUp(false)
    end
    if tick then
        if nearest then
            moveLabel.Text = escaped and "Danger" or "Approaching"
            detail.Text = escaped and string.format("Threat %d studs away",math.floor(nearest.distance)) or "Danger detected"
            gameStatus.Text = "Entity active"
        elseif escaped and manualActive then
            moveLabel.Text = "Escaped"
            detail.Text = "Manual escape - returning shortly"
            gameStatus.Text = "Escape active"
        elseif escaped then
            moveLabel.Text = "Returning"
            detail.Text = "Holding escape position"
            gameStatus.Text = "Escape active"
        else
            moveLabel.Text = "All clear"
            detail.Text = state.autoEscape and "Auto escape ready" or "Auto escape is off"
            gameStatus.Text = "Doors assistance online"
        end
        analyze.Text = escaped and "Return now" or "Escape now"
        updateSpeedrun()
    end
    updateEspVisuals(camera, root, dt, now)
end)
notify("Doors loaded","Entity alerts, auto escape and ESP are ready",theme.accent,false,"ok")
