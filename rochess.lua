-- BYSTER_ROCHESS_BUILD: ROCHESS-130878180532794-V1
-- Byster Hub · RoChess. Runs in the RoChess client with or without the loader.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Rep = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local container = player:WaitForChild("PlayerGui")
for _, name in ipairs({"BysterRoChess", "BysterHubChess"}) do
    local previous = container:FindFirstChild(name)
    if previous then previous:Destroy() end
end

local function new(class, parent, props)
    local object = Instance.new(class)
    for k, v in pairs(props) do object[k] = v end
    object.Parent = parent
    return object
end

local gui = new("ScreenGui", container, {
    Name = "BysterRoChess", DisplayOrder = 1200, ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local connections = {}
local function listen(signal, fn)
    table.insert(connections, signal:Connect(fn))
end
local function cleanup()
    for _, c in ipairs(connections) do c:Disconnect() end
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
    auto = true, autoPlay = false, arrow = true, highlight = true, swap = false, seconds = 10}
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
local overlay = rect(gui,0,0,0,0)
overlay.Name, overlay.Size, overlay.Visible = "MoveArrow", UDim2.fromScale(1,1), false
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
label(header, " /   RoChess!", 180, 14, 132, 38, 15, "accent", bold)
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
    label(parent, title, x, y, w-66, 25, 15, ink, bold)
    local value = label(parent, "", x+w-64, y, 64, 25, 14, "accent", bold, right)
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
    local gameLabel = label(full, "RoChess!", x, 0, 155, 38, 13, "pale", bold)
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
            gameLabel.Text = move or "RoChess!"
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
    if mode == "hidden" then overlay.Visible = false end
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
for i, title in ipairs({"Game", "Appearance", "Session", "Settings"}) do
    local tab = button(nav, title, 5+(i-1)*147, 5, 146, 38)
    local page = rect(window, 20, 62, 596, 320)
    page.Name = title
    pages[i], tabs[i] = page, tab
    tab.Activated:Connect(function() openTab(i) end)
end
local home, style, stats, options = table.unpack(pages)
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
local gameStatus = label(banner, "Connecting to RoChess…", 22, 17, 324, 21, 14, "pale")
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
numberSlider(quick, "Analysis time", "seconds", 18, 8, 254, 1, 30, 1, " s", 36)
toggle(quick, "auto", "Automatic analysis", 11, 52, 268, 26)
toggle(quick, "autoPlay", "Auto play", 11, 78, 268, 26)
toggle(quick, "arrow", "Show move arrow", 11, 104, 268, 26)
toggle(quick, "highlight", "Highlight squares", 11, 130, 268, 26)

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
heading(overview, "Recommended move")
local moveLabel = label(overview, "—", 17, 37, 260, 42, 30, "accent", bold)
local detail = label(overview, "ChessAssist", 18, 79, 259, 23, 13, dim)
local analyze = button(overview, "Find a move", 15, 113, 262, 38, "accent", 14, base)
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
heading(effects, "Effects")
toggle(effects, "motion", "Animations", 11, 36, 270)
toggle(effects, "sparks", "Fireflies", 11, 76, 270)
toggle(effects, "snow", "Snow and stars", 11, 116, 270)
local widgets = card(style, 304, 158, 292, 162)
heading(widgets, "Indicators")
toggle(widgets, "watermark", "Watermark", 11, 36, 270)
toggle(widgets, "compact", "Compact watermark", 11, 76, 270)
toggle(widgets, "fps", "Show FPS in header", 11, 116, 270)

-- Frame rate over the last 40 seconds
local history = card(stats, 0, 0, 596, 201)
heading(history, "Frame rate")
local average = label(history, "", 280, 12, 296, 25, 13, dim, normal, right)
local largeGraph = chart(rect(history, 18, 55, 560, 120), 560, 120, 80)
local values = {}
for i, name in ipairs({"Session time", "Players", "Current FPS"}) do
    local box = card(stats, (i-1)*202, 217, 192, 103)
    label(box, name, 16, 13, 160, 25, 14, dim)
    values[i] = label(box, "—", 16, 42, 162, 40, 24, "accent", bold)
end

-- Window settings
local controls = card(options, 0, 0, 596, 115)
numberSlider(controls, "Window scale", "zoom", 18, 12, 560, 75, 125, 5, "%", 56)
toggle(controls, "dim", "Dim background", 10, 72, 574)
local keys = card(options, 0, 129, 596, 125)
heading(keys, "Keyboard shortcuts")
for i, pair in ipairs({{"Minimize or restore the menu", "K"}, {"Show or hide the menu", "Right Ctrl"}}) do
    label(keys, pair[1], 18, i*36+4, 350, 36, 14)
    local key = rect(keys, 478, i*36+7, 100, 29, raised, 7)
    label(key, pair[2], 0, 0, 100, 29, 13, ink, bold, center)
end
local reset = button(options, "Reset settings", 0, 273, 287, 47, surface, 14)
local recenter = button(options, "Center window", 301, 273, 295, 47, "accent", 14, base)
reset.Activated:Connect(function() state = table.clone(defaults) refresh() hud.reset() fit(true) end)
recenter.Activated:Connect(function() hud.reset() fit(true) end)
local snow = rect(window, 0, 0, W, H)
snow.Name, snow.ZIndex = "Snow", 5
local flakes = {}
for i = 1, 32 do
    local size = 2+i%3
    local flake = rect(snow, 0, 0, 0, 0)
    if i%4 == 0 then
        for angle = 0, 120, 60 do
            local ray = rect(flake, -6, -.7, 12, 1.4, "pale", 1)
            ray.Rotation, ray.BackgroundTransparency = angle, .46
        end
    elseif i%5 == 0 then
        local petal = rect(flake,-2,-4,4,8,"accent",4)
        petal.BackgroundTransparency = .49
    else
        dot(flake,0,0,size,"bud").BackgroundTransparency = .52
    end
    flakes[i] = flake
end
local function drift(t)
    for i,flake in ipairs(flakes) do
        local x = 24+(i*137)%(W-48) + 12*math.sin(i+t*.76)
        local y = 12+(i*79+t*(11+i%6*4))%(H-24)
        flake.Position, flake.Rotation = px(x,y), (i*41+t*18)%360
        -- Keep the portrait and large numbers clear on the Game tab.
        flake.Visible = not home.Visible or not ((x-454)^2+(y-130)^2<51^2 or (x<165 and y>220 and y<282))
    end
end
drift(0)
bind(function()
    meter.Visible = state.fps
    snow.Visible = state.snow
    lights.Visible = state.sparks
    backdrop.Visible = state.dim and mode == "open"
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
    local time = string.format("%02d:%02d:%02d", math.floor(elapsed/3600), math.floor(elapsed/60)%60, math.floor(elapsed)%60)
    local players = #Players:GetPlayers()
    values[1].Text, values[2].Text = time, tostring(players)
    if fps then
        if #samples == 80 then table.remove(samples, 1) end
        table.insert(samples, fps)
        local text = tostring(fps)
        fpsLabel.Text, hud.rate.Text, values[3].Text = text, text, text.." FPS"
        local total = 0
        for _, n in ipairs(samples) do total += n end
        average.Text = "Average  " .. math.round(total/#samples) .. " FPS"
    end
    largeGraph(samples)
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
        if state.snow then drift(elapsed) end
        glow.Rotation = math.sin(elapsed*.8)*36
        if home.Visible and state.sparks then
            for i, star in ipairs(stars) do
                star.BackgroundTransparency = .42 + .36*math.sin(elapsed*(1+i%4*.35)+i)
                star.Position = px(253+(i*79)%321+4*math.cos(elapsed+i), 12+(i*47)%116+5*math.sin(elapsed*.7+i))
            end
        end
    end
end)

-- Standard chess. RoChess uses a1=1, h8=64 and positive values for white pieces.
local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local function chessRules()
    local codes = {p=1,n=2,b=3,r=4,q=5,k=6}
    local files, ranks, squares, indices = {}, {}, {}, {}
    for i=1,64 do
        files[i], ranks[i] = (i-1)%8, math.floor((i-1)/8)
        squares[i] = string.char(97+files[i]) .. (ranks[i]+1)
        indices[squares[i]] = i
    end
    local function parse(fen)
        local layout, turn, rights, ep = fen:match("^(%S+) ([wb]) (%S+) (%S+)")
        if not layout or (ep~="-" and not indices[ep]) or rights:find("[^KQkq%-]") then return end
        local board = table.create(64,0)
        local rows = string.split(layout,"/")
        if #rows ~= 8 then return end
        local kings = {[1]=0,[-1]=0}
        for r,row in ipairs(rows) do
            local f = 0
            for j=1,#row do
                local c = row:sub(j,j)
                if c:match("[1-8]") then
                    f += tonumber(c)
                else
                    local piece = codes[c:lower()]
                    if not piece or f>=8 then return end
                    local side = c==c:upper() and 1 or -1
                    if piece==6 then kings[side] += 1 end
                    board[(8-r)*8+f+1] = side*piece
                    f += 1
                end
            end
            if f~=8 then return end
        end
        if kings[1]~=1 or kings[-1]~=1 then return end
        local halfmove = tonumber(fen:match("^%S+ %S+ %S+ %S+ (%d+)")) or 0
        return {board=board,side=turn=="w" and 1 or -1,rights=rights=="-" and "" or rights,
            ep=indices[ep],halfmove=halfmove}
    end
    local function reaches(board, from, to, piece)
        local dx,dy = files[to]-files[from],ranks[to]-ranks[from]
        local x,y,k = math.abs(dx),math.abs(dy),math.abs(piece)
        if from==to then return false end
        if k==1 then return x==1 and dy==piece end
        if k==2 then return x*y==2 end
        if k==6 then return math.max(x,y)==1 end
        if x==y then
            if k==4 then return false end
        elseif x==0 or y==0 then
            if k==3 then return false end
        else
            return false
        end
        local step = math.sign(dx)+8*math.sign(dy)
        for i=from+step,to-step,step do
            if board[i]~=0 then return false end
        end
        return true
    end
    -- Precompute board geometry so each search level checks only reachable squares.
    local rays, targets = {}, {}
    for piece=-6,6 do targets[piece]={} end
    for from=1,64 do
        local lines={}
        rays[from]=lines
        for _,dir in ipairs({{0,1},{0,-1},{1,0},{-1,0},{1,1},{1,-1},{-1,1},{-1,-1}}) do
            local ray={}
            for step=1,7 do
                local f,r=files[from]+step*dir[1],ranks[from]+step*dir[2]
                if f<0 or f>7 or r<0 or r>7 then break end
                ray[#ray+1]=r*8+f+1
            end
            lines[#lines+1]=ray
        end
        for k=-1,6 do
            if k==0 then continue end
            local list={}
            targets[k][from]=list
            if k>1 then targets[-k][from]=list end
            for to=1,64 do
                local dx,dy=math.abs(files[from]-files[to]),ranks[to]-ranks[from]
                local x,y=dx,math.abs(dy)
                if from==to then continue end
                if (math.abs(k)==1 and ((dx<=1 and dy==k) or
                    (dx==0 and dy==2*k and ranks[from]==(k==1 and 1 or 6))))
                    or (k==2 and x*y==2) or (k==3 and x==y)
                    or (k==4 and x*y==0) or (k==5 and (x==y or x*y==0))
                    or (k==6 and (math.max(x,y)==1 or (x==2 and y==0 and (from==5 or from==61)))) then
                    list[#list+1]=to
                end
            end
        end
    end
    local function inCheck(board, side)
        local king = table.find(board, side*6)
        if not king then return true end
        for _,i in ipairs(targets[2][king]) do
            if board[i]==-side*2 then return true end
        end
        for direction,ray in ipairs(rays[king]) do
            for distance,i in ipairs(ray) do
                local piece = -side*board[i]
                if piece==0 then continue end
                if piece==5 or piece==(direction<=4 and 4 or 3) then return true end
                if distance==1 and (piece==6 or
                    (piece==1 and direction>4 and ranks[i]-ranks[king]==side)) then return true end
                break
            end
        end
        return false
    end
    local corners = {[1]="Q",[8]="K",[57]="q",[64]="k"}
    local function play(pos, from, to, promo)
        if not from or not to or from==to then return end
        local board,side = pos.board,pos.side
        local piece, target = board[from],board[to]
        local k = piece*side
        if k<=0 or target*side>0 or math.abs(target)==6 then return end
        local promotion = k==1 and (ranks[to]==0 or ranks[to]==7)
        if promotion ~= (promo~=nil) then return end
        local captured, ep, rook, middle
        if k==1 then
            local step = side*8
            if to-from==step and target==0 then
                -- Single pawn push.
            elseif to-from==2*step and ranks[from]==(side==1 and 1 or 6)
                and target==0 and board[from+step]==0 then
                ep = from+step
            elseif reaches(board,from,to,piece) then
                if target==0 then
                    if pos.ep~=to or board[to-step]~=-side then return end
                    captured = to-step
                end
            else return end
        elseif k==6 and math.abs(to-from)==2 then
            if from~=(side==1 and 5 or 61) then return end
            local dir = math.sign(to-from)
            rook = from+(dir==1 and 3 or -4)
            middle = from+dir
            if not pos.rights:find(corners[rook],1,true) or board[rook]~=4*side
                or board[middle]~=0 or target~=0 or (dir==-1 and board[from-3]~=0)
                or inCheck(board,side) then return end
            local through = table.clone(board)
            through[from],through[middle] = 0,piece
            if inCheck(through,side) then return end
        elseif not reaches(board,from,to,piece) then return end
        local nextBoard = table.clone(board)
        nextBoard[from],nextBoard[to] = 0,promo and promo*side or piece
        if captured then nextBoard[captured]=0 end
        if rook then nextBoard[rook],nextBoard[middle]=0,4*side end
        if inCheck(nextBoard,side) then return end
        local rights = pos.rights
        if k==6 then rights = rights:gsub(side==1 and "[KQ]" or "[kq]", "") end
        if corners[from] then rights = rights:gsub(corners[from],"") end
        if corners[to] then rights = rights:gsub(corners[to],"") end
        return {board=nextBoard, side=-side, rights=rights, ep=ep,
            halfmove=(k==1 or target~=0) and 0 or pos.halfmove+1}
    end
    local function apply(pos, move)
        if type(move)~="string" or not move:match("^[a-h][1-8][a-h][1-8][qrbn]?$") then return end
        return play(pos,indices[move:sub(1,2)],indices[move:sub(3,4)],codes[move:sub(5)])
    end
    local function key(pos)
        -- Include the en passant square in the repetition key only if a capture is legal.
        local ep = pos.ep
        if ep then
            local pawn = ep-8*pos.side
            local function canTake(i)
                return pos.board[i]==pos.side and play(pos,i,ep)~=nil
            end
            if not canTake(pawn-1) and not canTake(pawn+1) then ep=nil end
        end
        return table.concat(pos.board,",").."/"..pos.side..pos.rights.."/"..(ep or 0)
    end
    local promotions={"q","r","b","n"}
    local function visit(pos, accept, tactical)
        local hasLegal=false
        for from=1,64 do
            local raw = pos.board[from]
            local piece = raw*pos.side
            if piece<=0 then continue end
            for _,to in ipairs(targets[raw][from]) do
                if pos.board[to]*pos.side>0 then continue end
                if piece==1 and (ranks[to]==7 or ranks[to]==0) then
                    for _,suffix in ipairs(promotions) do
                        local result = play(pos,from,to,codes[suffix])
                        if result then
                            hasLegal=true
                            local uci = squares[from]..squares[to]..suffix
                            if accept(result,uci,from,to) then return uci,true end
                        end
                    end
                else
                    local quiet = tactical and pos.board[to]==0 and not (piece==1 and to==pos.ep)
                    if quiet and hasLegal then continue end
                    local result = play(pos,from,to)
                    if result then
                        hasLegal=true
                        if quiet then continue end
                        local uci = squares[from]..squares[to]
                        if accept(result,uci,from,to) then return uci,true end
                    end
                end
            end
        end
        return nil,hasLegal
    end
    local function any() return true end
    local function mate(pos)
        return visit(pos,function(result)
            return inCheck(result.board,result.side) and not visit(result,any)
        end)
    end
    return {parse=parse,apply=apply,mate=mate,inCheck=inCheck,indices=indices,visit=visit,key=key}
end
local rules = chessRules()

-- Use the on-screen centers of Squares.S1 through S64 even when the board is flipped.
local function makeArrow()
    local function part(color, transparency, radius)
        local frame = rect(overlay,0,0,1,1,color,radius)
        frame.BackgroundTransparency = transparency
        frame.AnchorPoint = Vector2.new(.5,.5)
        return frame
    end
    local source = part("secondary",.66,7)
    local target = part("accent",.54,7)
    local shaft, left, rightHead, originDot = part("accent",0,20),part("accent",0,20),part("accent",0,20),part("accent",0,20)
    for _, frame in ipairs({shaft,left,rightHead,originDot}) do border(frame,"shade").Transparency=.5 end
    local function segment(frame, a, b, width)
        local delta = b-a
        frame.Position = px((a.X+b.X)/2,(a.Y+b.Y)/2)
        frame.Size = px(delta.Magnitude,width)
        frame.Rotation = math.deg(math.atan2(delta.Y,delta.X))
    end
    local function centerOf(square)
        return square.AbsolutePosition + square.AbsoluteSize/2 - overlay.AbsolutePosition
    end
    local function highlight(frame, point, square)
        frame.Position = px(point.X,point.Y)
        frame.Size = px(square.AbsoluteSize.X,square.AbsoluteSize.Y)
        frame.Visible = state.highlight
    end
    return function(move)
        if not move or mode=="hidden" or not (state.arrow or state.highlight) then
            overlay.Visible=false
            return
        end
        local ui = container:FindFirstChild("ChessUI")
        local root = ui and ui.Enabled and ui:FindFirstChild("Root")
        local board = root and root.Visible and root:FindFirstChild("Board")
        local squares = board and board.Visible and board:FindFirstChild("Squares")
        local from = squares and squares.Visible and squares:FindFirstChild("S"..rules.indices[move:sub(1,2)])
        local to = from and squares:FindFirstChild("S"..rules.indices[move:sub(3,4)])
        if not to or not from.Visible or not to.Visible then overlay.Visible=false return end
        local a,b = centerOf(from),centerOf(to)
        local cell = math.min(from.AbsoluteSize.X,from.AbsoluteSize.Y)
        if (b-a).Magnitude<1 or cell<1 then overlay.Visible=false return end
        local v = (b-a).Unit
        local wing = Vector2.new(-v.Y,v.X)*cell*.16
        local back = b-v*cell*.24
        local width = math.clamp(cell*.09,3,14)
        highlight(source,a,from)
        highlight(target,b,to)
        shaft.Visible,left.Visible,rightHead.Visible,originDot.Visible = state.arrow,state.arrow,state.arrow,state.arrow
        segment(shaft,a,b,width)
        segment(left,back+wing,b,width)
        segment(rightHead,back-wing,b,width)
        originDot.Position,originDot.Size = px(a.X,a.Y),px(width*1.8,width*1.8)
        overlay.Visible=true
    end
end
local draw = makeArrow()

local function snapshot(app)
    local s = app.session
    if type(s)~="table" then return nil,"Waiting for a game" end
    if s.over then return nil,"Game over" end
    if type(s.ucis)~="table" or type(s.positions)~="table" then return nil,"Loading move history…" end
    local ply = #s.ucis
    if type(s.viewPly)=="number" and s.viewPly>=0 and s.viewPly<ply then return nil,"Viewing move history" end
    local board = s.positions[ply]
    if type(board)~="table" then return nil,"Updating the board…" end
    local ok,myTurn = pcall(s.isMyTurn,s)
    if not ok or type(myTurn)~="boolean" then return nil,"Could not determine whose turn it is" end
    if not myTurn then return nil,"Opponent's turn" end
    local fen = s.startFen
    if not fen or fen=="" then fen=START end
    if type(fen)~="string" then return nil,"Unknown starting position" end
    local moves = table.create(ply)
    for i=1,ply do
        if type(s.ucis[i])~="string" then return nil,"Updating move history…" end
        moves[i]=s.ucis[i]:lower()
    end
    for i=1,64 do
        if type(board[i])~="number" then return nil,"Updating the board…" end
    end
    local key = fen.."|"..table.concat(moves," ").."|"..table.concat(board,",",1,64)
    return {session=s,key=key,fen=fen,moves=moves,board=table.clone(board),
        positions=s.positions,initial=s.positions[0]}
end

local function matchesBoard(board, observed)
    if type(observed)~="table" then return false end
    for i=1,64 do if board[i]~=observed[i] then return false end end
    return true
end
local function reconstruct(position)
    local pos = rules.parse(position.fen)
    if not pos or not matchesBoard(pos.board,position.initial) then
        return nil,"Check the starting position"
    end
    local counts={[rules.key(pos)]=1}
    for i,uci in ipairs(position.moves) do
        pos = rules.apply(pos,uci)
        if not pos then return nil,"Invalid move at ply "..i end
        local observed=position.positions[i]
        if i<#position.moves and observed and not matchesBoard(pos.board,observed) then
            return nil,"Position mismatch at ply "..i
        end
        local key=rules.key(pos)
        counts[key]=(counts[key] or 0)+1
    end
    if not matchesBoard(pos.board,position.board) then return nil,"Move history doesn't match the board" end
    return pos,counts
end

-- Choose a move with the ChessAssist v1.3.5 pipeline: the tablebase, Lichess,
-- ChessDB, ChessVox and Stockfish providers first, then an iterative-deepening
-- local search using the ChessAssist evaluation (value74). RoChess supplies its
-- own legal move rules, so the game's built-in bot is not needed.
local HttpService = game:GetService("HttpService")
local ASSIST = {
    order = {"tb", "lichess", "cdb", "vox", "sf"},
    priority = {Tablebase = 5, Lichess = 4, ChessDB = 3, ChessVox = 2, Stockfish = 1, Local = 0},
    trustLocalDepth = 9, -- ChessAssist value17.trustLocalDepth
    watchdog = 15,       -- value17.watchdog
    sfDepth = 13,        -- value17.sfDepth
    slice = 0.008,       -- lower CPU slice; forced-mate regression-tested
    cacheLimit = 400,    -- value55/value58 cache cap
    autoDelay = 3,       -- value16.delay {3,3} plus random * 0.3
    autoRetry = 3,       -- value27.tries < 3
    autoVerify = 1.5,    -- value2 task.delay(1.5)
}

local function globalValue(name)
    if type(getgenv) == "function" then
        local ok, env = pcall(getgenv)
        if ok and type(env) == "table" and env[name] ~= nil then return env[name] end
    end
    if type(getfenv) == "function" then
        local ok, env = pcall(getfenv)
        if ok and type(env) == "table" and env[name] ~= nil then return env[name] end
    end
    if type(_G) == "table" then
        local ok, value = pcall(rawget, _G, name)
        if ok and value ~= nil then return value end
    end
    return nil
end

-- Executor HTTP transports, in the same order ChessAssist probes them.
local function findRequest()
    local syn = globalValue("syn")
    if type(syn) == "table" and type(syn.request) == "function" then
        return function(options) return syn.request(options) end
    end
    local http = globalValue("http")
    if type(http) == "table" and type(http.request) == "function" then
        return function(options) return http.request(options) end
    end
    local direct = globalValue("http_request")
    if type(direct) == "function" then return direct end
    direct = globalValue("request")
    if type(direct) == "function" then return direct end
    local fluxus = globalValue("fluxus")
    if type(fluxus) == "table" and type(fluxus.request) == "function" then
        return function(options) return fluxus.request(options) end
    end
    return nil
end

local function hasHttpGet()
    local ok, get = pcall(function() return game.HttpGet end)
    return ok and type(get) == "function"
end

local function hasTransport()
    return findRequest() ~= nil or hasHttpGet()
end

local function decodeJson(body)
    local ok, result = pcall(function() return HttpService:JSONDecode(body) end)
    if ok and type(result) == "table" then return result end
    return nil
end

local function urlEncode(text)
    local ok, encoded = pcall(function() return HttpService:UrlEncode(text) end)
    if ok and type(encoded) == "string" then return encoded end
    return (tostring(text):gsub("[^%w%-%._~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

local function httpGet(url)
    local request = findRequest()
    if request then
        local ok, response = pcall(request, {Url = url, Method = "GET"})
        if not ok or type(response) ~= "table" then return nil, nil end
        local status = tonumber(response.StatusCode or response.status or response.Status or response.statusCode)
        local body = response.Body or response.body
        if type(body) == "table" then return status, body end
        if type(body) ~= "string" or body == "" then return status, nil end
        return status, decodeJson(body)
    end
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" and body ~= "" then return 200, decodeJson(body) end
    return nil, nil
end

-- Provider moves use the game's e1h1/e1a1 castling spelling occasionally;
-- normalize them to the king-move UCI that our rules and session.commit expect.
local CASTLE_UCI = {e1h1 = "e1g1", e1a1 = "e1c1", e8h8 = "e8g8", e8a8 = "e8c8"}
local function normalizeUci(pos, raw)
    if type(raw) ~= "string" then return nil end
    local uci = raw:match("^%s*(.-)%s*$"):lower()
    if uci == "" then return nil end
    if rules.apply(pos, uci) then return uci end
    local fixed = CASTLE_UCI[uci]
    if fixed and rules.apply(pos, fixed) then return fixed end
    return nil
end

-- value47 is always true here (endgame mode "perfect") and value48 checks the
-- tablebase piece limit and castling rights.
local function tablebaseEligible(fen)
    local layout, _, castle = fen:match("^(%S+) (%S+) (%S+)")
    if not layout or castle ~= "-" then return false end
    local _, pieces = layout:gsub("%a", "")
    return pieces >= 2 and pieces <= 7
end

local WIN_CATEGORIES = {win = true, ["maybe-win"] = true, ["cursed-win"] = true}
local LOSS_CATEGORIES = {loss = true, ["maybe-loss"] = true, ["blessed-loss"] = true}

local function parseTablebase(pos, data)
    local category = data.category
    if not (WIN_CATEGORIES[category] or LOSS_CATEGORIES[category] or category == "draw") then
        return false
    end
    local moves = data.moves
    local first = type(moves) == "table" and moves[1] or nil
    local uci = type(first) == "table" and normalizeUci(pos, first.uci) or nil
    if not uci then return false end
    local result = {uci = uci, src = "Tablebase", depth = 99}
    if category == "draw" then
        result.eval, result.tag = 0, "Draw"
        return result
    end
    local direction = (WIN_CATEGORIES[category] and 1 or -1) * pos.side
    local dtm = tonumber(data.dtm)
    if (category == "win" or category == "loss") and dtm and dtm ~= 0 then
        result.mate = math.ceil(math.abs(dtm) / 2) * direction
    else
        result.eval = 99 * direction
        result.tag = WIN_CATEGORIES[category] and "Win" or "Loss"
    end
    return result
end

local function parseLichess(pos, data)
    local pvs = data.pvs
    local first = type(pvs) == "table" and pvs[1] or nil
    if type(first) ~= "table" or type(first.moves) ~= "string" then return false end
    local list = {}
    for token in string.gmatch(first.moves, "%S+") do list[#list + 1] = token end
    local uci = normalizeUci(pos, list[1])
    if not uci then return false end
    local cp = tonumber(first.cp)
    local mate = tonumber(first.mate)
    local result = {
        uci = uci,
        ponder = list[2] and list[2]:lower() or nil,
        eval = cp and cp / 100 or nil,
        mate = mate,
        src = "Lichess",
        depth = tonumber(data.depth),
    }
    return result
end

local function parseCdb(pos, data)
    if data.status ~= "ok" or type(data.pv) ~= "table" then return false end
    local uci = normalizeUci(pos, data.pv[1])
    if not uci then return false end
    local score = tonumber(data.score)
    if score and pos.side == -1 then score = -score end
    local result = {
        uci = uci,
        ponder = data.pv[2],
        src = "ChessDB",
        depth = tonumber(data.depth),
    }
    if score then
        if math.abs(score) >= 20000 then
            result.mate = math.max(1, math.ceil((30000 - math.abs(score)) / 2)) * (score > 0 and 1 or -1)
        else
            result.eval = score / 100
        end
    end
    return result
end

local function parseVox(pos, data)
    if data.gameOver then return false end
    local bestMove = data.bestMove
    if type(bestMove) ~= "table" then return false end
    local uci = normalizeUci(pos, bestMove.uci)
    if not uci then return false end
    local sign = pos.side == -1 and -1 or 1
    local pv = type(data.pv) == "table" and type(data.pv.uci) == "table" and data.pv.uci or nil
    local scoreCp = tonumber(data.scoreCp)
    if scoreCp then scoreCp = scoreCp * sign / 100 end
    local mate = tonumber(data.mateIn)
    if mate then mate = mate * sign end
    return {
        uci = uci,
        ponder = pv and pv[2] or nil,
        eval = scoreCp,
        mate = mate,
        src = "ChessVox",
        depth = tonumber(data.depth) or 16,
    }
end

local function parseSf(pos, data)
    if not data.success then return false end
    if type(data.bestmove) ~= "string" then return false end
    local raw = string.match(data.bestmove, "bestmove (%S+)")
    local uci = normalizeUci(pos, raw)
    if not uci then return false end
    local ponder = string.match(data.bestmove, "ponder (%S+)")
    return {
        uci = uci,
        ponder = ponder and ponder:lower() or nil,
        eval = tonumber(data.evaluation),
        mate = tonumber(data.mate),
        src = "Stockfish",
        depth = ASSIST.sfDepth,
    }
end

local providers = {}
function providers.tb(fen, pos)
    local status, data = httpGet("https://tablebase.lichess.ovh/standard?fen=" .. urlEncode(fen))
    if status == 429 then return nil, "ratelimit" end
    if status ~= 200 or type(data) ~= "table" then return nil end
    return parseTablebase(pos, data)
end
function providers.lichess(fen, pos)
    local status, data = httpGet("https://lichess.org/api/cloud-eval?multiPv=1&fen=" .. urlEncode(fen))
    if status == 404 then return false end
    if status == 429 then return nil, "ratelimit" end
    if status ~= 200 or type(data) ~= "table" then return nil end
    return parseLichess(pos, data)
end
function providers.cdb(fen, pos)
    local status, data = httpGet("https://www.chessdb.cn/cdb.php?action=querypv&json=1&board=" .. urlEncode(fen))
    if status == 429 then return nil, "ratelimit" end
    if status ~= 200 or type(data) ~= "table" then return nil end
    return parseCdb(pos, data)
end
function providers.vox(fen, pos)
    local status, data = httpGet("https://chessvox.com/api/v1/best-move?depth=16&fen=" .. urlEncode(fen))
    if status == 429 then return nil, "ratelimit" end
    if status ~= 200 or type(data) ~= "table" then return nil end
    return parseVox(pos, data)
end
function providers.sf(fen, pos)
    local status, data = httpGet("https://stockfish.online/api/s/v2.php?fen=" .. urlEncode(fen) .. "&depth=" .. ASSIST.sfDepth)
    if status == 429 then return nil, "ratelimit" end
    if status ~= 200 or type(data) ~= "table" then return nil end
    return parseSf(pos, data)
end

-- Health tracking: value42/value43/value44 plus the 60 second rate window.
local health = {}
for _, name in ipairs(ASSIST.order) do
    health[name] = {fails = 0, untilT = 0, ema = nil, inflight = 0}
end
local rateLog = {}

local function rateCount()
    local now = os.clock()
    local count = 0
    for i = #rateLog, 1, -1 do
        if now - rateLog[i] < 60 then
            count += 1
        else
            table.remove(rateLog, i)
        end
    end
    return count
end

local function recordSuccess(name, elapsed)
    local h = health[name]
    h.fails = 0
    h.untilT = 0
    h.ema = h.ema and (h.ema * 0.5 + elapsed * 0.5) or elapsed
end

local function recordFailure(name, cooldown)
    local h = health[name]
    h.fails += 1
    h.ema = math.max(h.ema or 0, ASSIST.watchdog)
    if cooldown then
        h.untilT = os.clock() + cooldown
        return
    end
    if h.fails >= 2 then
        h.untilT = os.clock() + math.min(300, 20 * 2 ^ (h.fails - 2))
    end
end

-- Best result per four-field FEN, compared by provider priority and depth
-- (value56/value57/value58).
local bestCache, cacheCount, tbChecked = {}, 0, {}
local function betterResult(a, b)
    if not b then return true end
    local pa, pb = ASSIST.priority[a.src] or 0, ASSIST.priority[b.src] or 0
    if pa == pb then return (a.depth or 0) > (b.depth or 0) end
    return pa > pb
end
local function cacheStore(key, result)
    if type(result) ~= "table" or type(result.uci) ~= "string" then return end
    if bestCache[key] == nil then
        if cacheCount > ASSIST.cacheLimit then bestCache, cacheCount, tbChecked = {}, 0, {} end
        cacheCount += 1
    end
    if betterResult(result, bestCache[key]) then bestCache[key] = result end
end

local function toFen(pos, fullmove)
    local rows = {}
    for rank = 7, 0, -1 do
        local row, empty = {}, 0
        for file = 0, 7 do
            local piece = pos.board[rank * 8 + file + 1]
            if piece == 0 then
                empty += 1
            else
                if empty > 0 then
                    row[#row + 1] = tostring(empty)
                    empty = 0
                end
                local letter = string.sub("pnbrqk", math.abs(piece), math.abs(piece))
                row[#row + 1] = piece > 0 and string.upper(letter) or letter
            end
        end
        if empty > 0 then row[#row + 1] = tostring(empty) end
        rows[#rows + 1] = table.concat(row)
    end
    local ep = "-"
    if pos.ep then
        ep = string.char(96 + (pos.ep - 1) % 8 + 1) .. tostring(math.floor((pos.ep - 1) / 8) + 1)
    end
    return table.concat(rows, "/") .. " " .. (pos.side == 1 and "w" or "b") .. " "
        .. (pos.rights ~= "" and pos.rights or "-") .. " " .. ep .. " "
        .. tostring(pos.halfmove or 0) .. " " .. tostring(fullmove or 1)
end

local function fenKey(fen)
    return fen:match("^(%S+ %S+ %S+ %S+)") or fen
end

-- ChessAssist value74: material plus centralisation, from the side to move.
local PIECE_VALUES = {100, 320, 330, 500, 900, 0}
local PROMO_VALUES = {q = 900, r = 500, b = 330, n = 320}
local EVAL_TABLES = {}
EVAL_TABLES[7] = table.create(64, 0)
for piece = -6, 6 do
    if piece ~= 0 then
        local row = table.create(64, 0)
        local kind, sign = math.abs(piece), piece > 0 and 1 or -1
        for i = 1, 64 do
            local file, rank = (i - 1) % 8, math.floor((i - 1) / 8)
            local bonus = 0
            if kind <= 3 then
                bonus = (3.5 - math.abs(file - 3.5)) * 4 + (3.5 - math.abs(rank - 3.5)) * 4
                if kind == 1 then
                    bonus += (piece > 0 and rank or 7 - rank) * 6
                end
            end
            row[i] = sign * (PIECE_VALUES[kind] + bonus)
        end
        EVAL_TABLES[piece + 7] = row
    end
end

local function evaluatePosition(pos)
    local board, tables, total = pos.board, EVAL_TABLES, 0
    for i = 1, 64 do
        total += tables[board[i] + 7][i]
    end
    return total * pos.side
end

local function insufficientMaterial(board)
    local knights, bishops, shade = 0, 0, nil
    for i = 1, 64 do
        local kind = math.abs(board[i])
        if kind == 2 then
            knights += 1
        elseif kind == 3 then
            local color = ((i - 1) % 8 + math.floor((i - 1) / 8)) % 2
            if shade and shade ~= color then return false end
            shade = color
            bishops += 1
        elseif kind ~= 0 and kind ~= 6 then
            return false
        end
    end
    return knights == 0 or (bishops == 0 and knights == 1)
end

local INF = 1e9
local MATE_SCORE = 100000

-- Collect legal moves from rules.visit into buf[1..n]. With tactical=true the
-- visitor only returns captures and promotions (plus every evasion when checked).
local function collectMoves(pos, tactical, buf)
    local board, n = pos.board, 0
    rules.visit(pos, function(child, uci, from, to)
        local moving, target = board[from], board[to]
        if tactical and target == 0 and #uci < 5
            and not (math.abs(moving) == 1 and to == pos.ep) then
            return false
        end
        n += 1
        local entry = buf[n]
        if not entry then
            entry = {}
            buf[n] = entry
        end
        entry.uci, entry.pos = uci, child
        local score = 0
        if target ~= 0 or (math.abs(moving) == 1 and to == pos.ep) then
            local victim = target ~= 0 and math.abs(target) or 1
            score = 100000 + PIECE_VALUES[victim] * 16 - PIECE_VALUES[math.abs(moving)]
        end
        if #uci == 5 then score += 90000 + (PROMO_VALUES[uci:sub(5, 5)] or 0) end
        entry.prio = score
        return false
    end, tactical)
    return n
end

local function sortMoves(buf, n)
    for i = 2, n do
        local item = buf[i]
        local key = item.prio
        local j = i - 1
        while j >= 1 and buf[j].prio < key do
            buf[j + 1] = buf[j]
            j -= 1
        end
        buf[j + 1] = item
    end
end

local function hasAnyLegal(pos)
    return rules.visit(pos, function() return true end)
end

-- Iterative deepening over the rules-based legal moves. Returns a ChessAssist
-- shaped result ({uci, eval|mate, src="Local", depth}) or nil.
local function runLocalSearch(root, maxTime, shouldStop, onResult, info)
    local start = os.clock()
    local deadline = start + maxTime
    local sliceStart = start
    local nodes = 0
    local buffers, killers = {}, {}

    local function checkpoint()
        local now = os.clock()
        if now >= deadline then return false end
        if shouldStop() then return false end
        if now - sliceStart >= ASSIST.slice then
            task.wait()
            sliceStart = os.clock()
            if sliceStart >= deadline or shouldStop() then return false end
        end
        return true
    end

    local function buffer(ply)
        local buf = buffers[ply]
        if not buf then
            buf = {}
            buffers[ply] = buf
        end
        return buf
    end

    local function quiesce(pos, alpha, beta, ply, qdepth)
        if not checkpoint() then return nil end
        nodes += 1
        local checked = rules.inCheck(pos.board, pos.side)
        local stand = 0
        if not checked then
            stand = evaluatePosition(pos)
            if stand >= beta then return stand end
            if stand > alpha then alpha = stand end
        end
        if qdepth >= 12 then
            return checked and evaluatePosition(pos) or stand
        end
        local buf = buffer(ply)
        local n = collectMoves(pos, not checked, buf)
        if n == 0 then
            return checked and (-MATE_SCORE + ply) or stand
        end
        sortMoves(buf, n)
        local best = checked and (-MATE_SCORE + ply) or stand
        for i = 1, n do
            local value = quiesce(buf[i].pos, -beta, -alpha, ply + 1, qdepth + 1)
            if not value then return nil end
            value = -value
            if value > best then best = value end
            if best > alpha then alpha = best end
            if alpha >= beta then break end
        end
        return best
    end

    local function negamax(pos, depth, alpha, beta, ply)
        if not checkpoint() then return nil end
        nodes += 1
        if pos.halfmove >= 100 or insufficientMaterial(pos.board) then return 0 end
        -- value68-style check extension: forcing lines get one extra ply so
        -- mating attacks are not cut off by the horizon (bounded by ply).
        local checked = rules.inCheck(pos.board, pos.side)
        if checked and ply < 32 then
            depth += 1
        elseif depth <= 0 then
            return quiesce(pos, alpha, beta, ply, 0)
        end
        local buf = buffer(ply)
        local n = collectMoves(pos, false, buf)
        if n == 0 then
            return checked and (-MATE_SCORE + ply) or 0
        end
        local killer = killers[ply]
        if killer then
            for i = 1, n do
                if buf[i].prio == 0 and buf[i].uci == killer then
                    buf[i].prio = 1
                    break
                end
            end
        end
        sortMoves(buf, n)
        local best = -INF
        for i = 1, n do
            local value = negamax(buf[i].pos, depth - 1, -beta, -alpha, ply + 1)
            if not value then return nil end
            value = -value
            if value > best then best = value end
            if value > alpha then alpha = value end
            if alpha >= beta then
                if buf[i].prio <= 1 then killers[ply] = buf[i].uci end
                break
            end
        end
        return best
    end

    local rootBuf = {}
    local nRoot = collectMoves(root, false, rootBuf)
    if nRoot == 0 then return nil end
    local rootMoves = {}
    for i = 1, nRoot do
        rootMoves[i] = {uci = rootBuf[i].uci, pos = rootBuf[i].pos, prio = rootBuf[i].prio}
    end

    local bestMove, bestScore, bestDepth = nil, -INF, 0

    local function makeResult(entry, score)
        local white = score * root.side
        local result = {uci = entry.uci, src = "Local", depth = bestDepth > 0 and bestDepth or 1}
        if math.abs(white) >= MATE_SCORE - 1000 then
            result.mate = math.ceil((MATE_SCORE - math.abs(white)) / 2) * (white > 0 and 1 or -1)
        else
            result.eval = white / 100
        end
        return result
    end

    local function staticBest()
        local top, topScore = nil, -INF
        for i = 1, #rootMoves do
            local entry = rootMoves[i]
            local score = -evaluatePosition(entry.pos)
            if rules.inCheck(entry.pos.board, entry.pos.side) and not hasAnyLegal(entry.pos) then
                score = MATE_SCORE - 1
            end
            if score > topScore then topScore, top = score, entry end
        end
        return top, topScore
    end

    local rootScores = {}
    local previousScore, stable = nil, 0
    local function publish()
        if not bestMove then return end
        info.depth, info.nodes, info.total, info.done = bestDepth, nodes, #rootMoves, #rootMoves
        onResult(makeResult(bestMove, bestScore))
    end

    for depth = 1, 64 do
        table.sort(rootMoves, function(a, b)
            if a == b then return false end
            if a.uci == bestMove then return true end
            if b.uci == bestMove then return false end
            local sa, sb = rootScores[a.uci], rootScores[b.uci]
            if sa and sb then
                if sa ~= sb then return sa > sb end
            elseif sa then
                return true
            elseif sb then
                return false
            end
            return a.prio > b.prio
        end)
        local alpha = -INF
        local iterBest, iterScore = nil, -INF
        local complete = true
        for i = 1, #rootMoves do
            local entry = rootMoves[i]
            local value = negamax(entry.pos, depth - 1, -INF, -alpha, 1)
            if not value then
                complete = false
                break
            end
            value = -value
            rootScores[entry.uci] = value
            if value > iterScore then iterScore, iterBest = value, entry end
            if value > alpha then alpha = value end
            info.done = i
        end
        info.nodes = nodes
        if not complete or not iterBest then break end
        bestMove, bestScore, bestDepth = iterBest, iterScore, depth
        publish()
        local elapsed = os.clock() - start
        if math.abs(bestScore) >= MATE_SCORE - 1000 and depth >= 2 then break end
        if previousScore == bestScore then stable += 1 else stable = 0 end
        previousScore = bestScore
        local fraction = stable >= 4 and 0.3 or (stable >= 2 and 0.45 or 0.6)
        if elapsed > maxTime * fraction then break end
    end

    if not bestMove then
        local entry, score = staticBest()
        if not entry then return nil end
        bestMove, bestScore, bestDepth = entry, score, 1
        publish()
    end
    return makeResult(bestMove, bestScore)
end

local function pickProviderResult(ctx)
    for _, name in ipairs(ASSIST.order) do
        local result = ctx.res[name]
        if result then return result end
    end
    return nil
end

-- value53: per-provider gates (tablebase limit, latency EMA, the ChessVox
-- request budget, and a short grace window while Lichess is still pending).
local function canQuery(name, ctx, timeout)
    if ctx.cancelled() or not ctx.transport then return false end
    local h = health[name]
    local now = os.clock()
    if now < h.untilT or h.inflight >= 2 then return false end
    if name == "tb" then return tablebaseEligible(ctx.fen) end
    if ctx.res.tb then return false end
    if (name == "vox" or name == "sf") and ctx.fired.tb and ctx.res.tb == nil
        and now - ctx.firedAt.tb < 0.5 then
        return false
    end
    if h.ema and h.ema > (timeout or 3) * 2 then return false end
    if name == "sf" then
        -- Stockfish is only tried when the ChessVox slot is unavailable.
        local voxSlot = os.clock() >= health.vox.untilT and rateCount() < 19
        return not voxSlot
    end
    if name ~= "vox" then return true end
    if 19 <= rateCount() then return false end
    if ctx.fired.lichess and ctx.res.lichess == nil
        and now - ctx.firedAt.lichess < 0.3 then
        return false
    end
    if ctx.res.lichess then return false end
    return true
end

local function fireProviders(ctx, timeout)
    for _, name in ipairs(ASSIST.order) do
        if not ctx.fired[name] and canQuery(name, ctx, timeout) then
            local h = health[name]
            ctx.fired[name] = true
            ctx.firedAt[name] = os.clock()
            h.inflight += 1
            if name == "tb" then tbChecked[ctx.key] = true end
            if name == "vox" then rateLog[#rateLog + 1] = os.clock() end
            task.spawn(function()
                local settled = false
                local timedOut = false
                task.delay(ASSIST.watchdog, function()
                    if settled then return end
                    timedOut = true
                    recordFailure(name, nil)
                    if ctx.res[name] == nil then ctx.res[name] = false end
                end)
                local started = os.clock()
                local ok, result, err = pcall(providers[name], ctx.fen, ctx.root)
                settled = true
                h.inflight = math.max(0, h.inflight - 1)
                local elapsed = os.clock() - started
                if ok and type(result) == "table" then
                    recordSuccess(name, elapsed)
                    result.time = elapsed
                    ctx.res[name] = result
                    cacheStore(ctx.key, result)
                elseif ok and result == false then
                    recordSuccess(name, elapsed)
                    if ctx.res[name] == nil then ctx.res[name] = false end
                else
                    if timedOut then return end
                    recordFailure(name, err == "ratelimit" and 60 or nil)
                    if name == "tb" then tbChecked[ctx.key] = nil end
                    if ctx.res[name] == nil then ctx.fired[name] = nil end
                end
            end)
        end
    end
end

local function fallbackMove(ctx)
    local root = ctx.root
    local top, topScore = nil, -INF
    for i = 1, ctx.count do
        local entry = ctx.rootMoves[i]
        local score = -evaluatePosition(entry.pos)
        if rules.inCheck(entry.pos.board, entry.pos.side) and not hasAnyLegal(entry.pos) then
            score = MATE_SCORE - 1
        end
        if score > topScore then topScore, top = score, entry end
    end
    if not top then return nil end
    local white = topScore * root.side
    local result = {uci = top.uci, src = "Local", depth = 1}
    if math.abs(white) >= MATE_SCORE - 1000 then
        result.mate = math.ceil((MATE_SCORE - math.abs(white)) / 2) * (white > 0 and 1 or -1)
    else
        result.eval = white / 100
    end
    cacheStore(ctx.key, result)
    return result
end

local function recommend(position, seconds, alive, stats)
    local root = reconstruct(position)
    if not root then return nil, "Check the starting position" end
    local rootMoves = {}
    local count = collectMoves(root, false, rootMoves)
    stats.total = count
    if count == 0 then
        return nil, rules.inCheck(root.board, root.side) and "Checkmate" or "Stalemate"
    end
    local startFullmove = tonumber(position.fen and position.fen:match("^%S+ %S+ %S+ %S+ %S+ (%d+)")) or 1
    local fen = toFen(root, startFullmove + math.floor(#position.moves / 2))
    local key = fenKey(fen)
    local eligible = tablebaseEligible(fen)
    local cached = bestCache[key]
    if type(cached) == "table" and type(cached.uci) == "string"
        and (cached.src ~= "Local" or (cached.depth or 0) >= ASSIST.trustLocalDepth)
        and not (cached.src ~= "Tablebase" and eligible
            and not tbChecked[key] and os.clock() >= health.tb.untilT)
        and rules.apply(root, cached.uci) then
        return cached
    end

    local ctx = {
        key = key, fen = fen, root = root, rootMoves = rootMoves, count = count,
        res = {}, fired = {}, firedAt = {},
        transport = hasTransport(),
        cancelled = function() return not alive() end,
        localSearch = false, localRes = nil, stop = false,
    }

    ctx.localSearch = true
    task.spawn(function()
        local ok, result = pcall(runLocalSearch, root, seconds * 0.95,
            function() return ctx.stop or stats.stop or not alive() end,
            function(res)
                if not alive() then return end
                ctx.localRes = res
                cacheStore(key, res)
            end, stats)
        ctx.localSearch = false
        if not ok then
            warn("[Byster Hub] RoChess local search failed: " .. tostring(result))
        elseif result and alive() then
            ctx.localRes = result
            cacheStore(key, result)
        end
    end)

    local deadline = os.clock() + seconds
    while not ctx.cancelled() and not stats.stop do
        fireProviders(ctx, seconds)
        local now = os.clock()
        local candidate = pickProviderResult(ctx)
        if candidate then
            local waitLichess = candidate.src ~= "Tablebase" and ctx.fired.lichess
                and ctx.res.lichess == nil and now - ctx.firedAt.lichess < 0.8
            local waitTb = candidate.src ~= "Tablebase" and ctx.fired.tb
                and ctx.res.tb == nil and now - ctx.firedAt.tb < 0.6
            if not (waitLichess or waitTb) then
                ctx.stop = true
                return candidate
            end
        end
        local canBreak = false
        if not ctx.localSearch then
            local expected = false
            for name in pairs(ctx.fired) do
                if ctx.res[name] == nil
                    and ctx.firedAt[name] + (health[name].ema or 2.5) < deadline then
                    expected = true
                    break
                end
            end
            if not expected then canBreak = true end
        end
        if canBreak or os.clock() >= deadline then break end
        task.wait(0.03)
    end

    ctx.stop = true
    if ctx.cancelled() then return nil, "Cancelled" end
    if stats.stop then
        local stoppedAt = os.clock()
        while ctx.localSearch and os.clock() - stoppedAt < 0.25 and alive() do
            task.wait(0.01)
        end
        return pickProviderResult(ctx) or ctx.localRes or fallbackMove(ctx)
    end
    local waitStart = os.clock()
    while ctx.localSearch and os.clock() - waitStart < 0.5 and alive() do
        task.wait(0.02)
    end
    local chosen = pickProviderResult(ctx) or ctx.localRes
    if chosen then return chosen end
    if not alive() then return nil, "Cancelled" end
    return fallbackMove(ctx)
end

local function moveSource(result)
    local source = result.src or "Local"
    if result.tag then return source .. " · " .. result.tag end
    return source
end

local function displayMove(uci)
    local text = uci:sub(1, 2):upper() .. " → " .. uci:sub(3, 4):upper()
    if #uci == 5 then text ..= "=" .. uci:sub(5):upper() end
    return text
end

-- ChessAssist value139: pre-move wait, shortened in rush and low-time games.
local function autoDelay(session)
    local delay = ASSIST.autoDelay + math.random() * 0.3
    if session.kind == "rush" then delay = math.min(delay, 1) end
    if session.clocks and type(session.clockFor) == "function" then
        local ok, remaining = pcall(function()
            return tonumber(session:clockFor(session.myColor, workspace:GetServerTimeNow()))
        end)
        if ok and remaining and remaining > 0 and remaining < delay * 1000 + 15000 then
            return 0.3
        end
    end
    return delay
end

-- ChessAssist value25/value139: use the controller which owns the live board.
-- Some current builds return a read-only facade from require(App), while the
-- actual controller is reachable through the client function registry.
local PROMO_CODES = {n = 2, b = 3, r = 4, q = 5}

local function hasMoveHandler(app)
    return type(app) == "table"
        and (type(app.onBoardMove) == "function" or type(app.playMove) == "function")
end

local function isLiveController(value, session)
    if type(value) ~= "table" or value.session ~= session then return false end
    return type(value.onBoardMove) == "function" and type(value.playMove) == "function"
        and type(value.setSession) == "function" and type(value.render) == "function"
        and type(value.board) == "table"
end

local function controllerUpvalues(fn, session)
    if type(debug) ~= "table" then return nil end
    if type(debug.getupvalues) == "function" then
        local ok, values = pcall(debug.getupvalues, fn)
        if ok and type(values) == "table" then
            for _, entry in pairs(values) do
                -- getupvalues may return {name = value} or {value}; some
                -- executors expose {name, value} records instead.
                if isLiveController(entry, session) then return entry end
                if type(entry) == "table" then
                    local value = entry.value
                    if value == nil then value = entry[2] end
                    if isLiveController(value, session) then return value end
                end
            end
        end
    end
    if type(debug.getupvalue) == "function" then
        for index = 1, 60 do
            local ok, name, value = pcall(debug.getupvalue, fn, index)
            if not ok or name == nil then break end
            if isLiveController(value, session) then return value end
        end
    end
    return nil
end

local function findLiveController(app, session)
    if hasMoveHandler(app) then return app end
    local getgc = globalValue("getgc")
    if type(getgc) ~= "function" or type(session) ~= "table" then return app end
    local ok, objects = pcall(getgc, true)
    if not ok or type(objects) ~= "table" then
        ok, objects = pcall(getgc)
    end
    if not ok or type(objects) ~= "table" then return app end
    for _, value in pairs(objects) do
        if isLiveController(value, session) then return value end
    end
    for _, value in pairs(objects) do
        if type(value) == "function" then
            local controller = controllerUpvalues(value, session)
            if controller then return controller end
        end
    end
    return app
end

local function moveHandler(app, preferred)
    for pass = 1, 2 do
        for _, name in ipairs({"onBoardMove", "playMove"}) do
            local handler = type(app) == "table" and app[name]
            if type(handler) == "function" and (pass == 2 or name == preferred) then
                return name, handler
            end
        end
    end
end

local function commitMove(session, uci, app, preferred)
    local from, to = rules.indices[uci:sub(1, 2)], rules.indices[uci:sub(3, 4)]
    if not from or not to then return false, "Invalid move" end
    local name, handler = moveHandler(app, preferred)
    if not handler then return false, "Game API has no move handler" end
    local promo = PROMO_CODES[uci:sub(5, 5)] or 0
    -- One API call per attempt. Auto play verifies session state and rotates
    -- handlers on a later attempt rather than sending a possible duplicate.
    local identity = type(setthreadidentity) == "function" and setthreadidentity
        or globalValue("setthreadidentity")
    if type(identity) == "function" then pcall(identity, 2) end
    local ok, err
    if name == "onBoardMove" then
        ok, err = pcall(handler, from, to, promo, false)
    else
        ok, err = pcall(handler, uci)
    end
    if ok then return true, nil, name end
    warn("[Byster Hub] RoChess " .. name .. " failed: " .. tostring(err))
    return false, tostring(err), name
end

local function startAssistant(app)
    local active, generation, busy, attempted, move, best = nil, 0, false, false, nil, nil
    local stats, queued
    local turnClock = os.clock()
    local autoToken, autoKey, autoTries, autoBusy = 0, nil, 0, false
    local autoHandler, controller, controllerSession, lastControllerScan = nil, app, app.session, 0

    local function liveController(session)
        if session ~= controllerSession then
            controller, controllerSession = app, session
        end
        if hasMoveHandler(controller) and controller.session == session then return controller end
        local now = os.clock()
        if now - lastControllerScan < 1 then return controller end
        lastControllerScan = now
        controller = findLiveController(app, session)
        return controller
    end

    local function clearAuto()
        autoToken += 1
        autoKey = nil
        autoTries = 0
        autoBusy = false
        autoHandler = nil
    end
    local function metrics(info)
        return string.format("Depth %d  ·  %d nodes  ·  %.1f s", info.depth, info.nodes, os.clock() - info.start)
    end
    local function clear()
        generation += 1
        stats, queued = nil, false
        move, best, attempted = nil, nil, false
        clearAuto()
        moveLabel.Text, detail.Text = "—", "ChessAssist"
        analyze.Text = "Find a move"
        overlay.Visible = false
        hud.showMove(nil)
    end
    local function current(a, b)
        return a and b and a.session == b.session and a.key == b.key
    end
    local function sessionMoved(session, version, ply)
        local s = app.session
        if type(s) ~= "table" then return true end
        if s ~= session then return true end
        if s.over then return true end
        if version ~= nil and s.version ~= version then return true end
        return type(s.ucis) == "table" and #s.ucis ~= ply
    end
    local function playableSnapshot(uci)
        local pos = snapshot(app)
        if not pos then return nil end
        local root = reconstruct(pos)
        if not root or not rules.apply(root, uci) then return nil end
        return pos
    end

    local scheduleAutoPlay
    scheduleAutoPlay = function()
        if not state.autoPlay or not best or not active then return end
        if autoKey == active.key then return end
        if not hasMoveHandler(liveController(active.session)) then
            detail.Text = "Auto play: no live board controller"
            return
        end
        autoToken += 1
        local token, key = autoToken, active.key
        autoKey, autoTries, autoBusy = key, 0, true
        autoHandler = nil
        local uci = best.uci
        local display = displayMove(uci)
        -- value139/value145: wait after the position appeared before playing.
        local moveAt = math.max(os.clock(), turnClock + autoDelay(active.session))
        task.spawn(function()
            while os.clock() < moveAt do
                if token ~= autoToken or not state.autoPlay or not gui.Parent then return end
                task.wait(math.clamp(moveAt - os.clock(), 0.01, 0.1))
            end
            local tries = 0
            while tries < ASSIST.autoRetry do
                if token ~= autoToken or not state.autoPlay or not gui.Parent then return end
                local pos = playableSnapshot(uci)
                if not pos or not active or pos.key ~= active.key or pos.session ~= active.session then
                    return
                end
                local session = pos.session
                local version, ply = session.version, #pos.moves
                tries += 1
                autoTries = tries
                local target = liveController(session)
                local ok, err, handler = commitMove(session, uci, target, autoHandler)
                autoHandler = handler == "onBoardMove" and "playMove" or "onBoardMove"
                if not ok then
                    if tries < ASSIST.autoRetry then
                        gameStatus.Text = "Move API failed, retrying…"
                        task.wait(0.2)
                        continue
                    end
                    autoBusy = false
                    detail.Text = "Auto play: " .. tostring(err)
                    return
                end
                gameStatus.Text = "Auto play  ·  " .. display
                task.wait(ASSIST.autoVerify)
                if token ~= autoToken or not gui.Parent then return end
                if sessionMoved(session, version, ply) then
                    autoBusy = false
                    return
                end
                if tries < ASSIST.autoRetry then
                    gameStatus.Text = "Move didn't register, retrying…"
                    task.wait(0.2)
                end
            end
            if token == autoToken and gui.Parent then
                autoBusy = false
                gameStatus.Text = "Couldn't play it — move by hand"
            end
        end)
    end

    local function update(force)
        if not gui.Parent then return end
        local pos, message = snapshot(app)
        if not pos then
            if active then clear() end
            active = nil
            gameStatus.Text = message
            return
        end
        if not current(pos, active) then
            clear()
            active = pos
            turnClock = os.clock()
            gameStatus.Text = "Your turn"
        end
        if busy then
            if force and not stats then queued = true end
            if stats then
                detail.Text = metrics(stats)
                moveLabel.Text = string.format("%.1f / %d s",
                    math.min(state.seconds, os.clock() - stats.start), state.seconds)
                gameStatus.Text = string.format("Analyzing  ·  %d of %d moves at depth %d",
                    stats.done, stats.total, stats.depth + 1)
                if stats.depth > 0 then analyze.Text = "Show move now" end
            end
            return
        end
        if not force and not queued and (not (state.auto or state.autoPlay) or attempted) then
            if state.autoPlay and best and move then scheduleAutoPlay() end
            return
        end
        clear()
        busy, attempted = true, true
        local request = generation
        local seconds = state.seconds
        local info = {start = os.clock(), depth = 0, nodes = 0, done = 0, total = 0}
        stats = info
        local function alive()
            return request == generation and stats == info and gui.Parent ~= nil
        end
        gameStatus.Text, analyze.Text = "Looking for a move…", "Analyzing…"
        task.defer(function()
            if request ~= generation or not gui.Parent then busy = false return end
            local ok, result, reason = pcall(recommend, pos, seconds, alive, info)
            busy = false
            if not gui.Parent or request ~= generation then return end
            stats = nil
            local latest = snapshot(app)
            if not current(pos, latest) then
                active = nil
                clear()
                gameStatus.Text = "Updating the position…"
                return
            end
            analyze.Text = "Analyze again"
            if not ok then
                warn("[Byster Hub] RoChess:", result)
                gameStatus.Text = "Analysis failed"
                detail.Text = "Press F9 for details"
                return
            end
            if type(result) ~= "table" then
                gameStatus.Text = "No move suggestion available"
                detail.Text = reason or "No legal move"
                return
            end
            best, move = result, result.uci
            local display, source = displayMove(move), moveSource(result)
            gameStatus.Text = "Your turn  ·  Move " .. (math.floor(#pos.moves / 2) + 1) .. "  ·  " .. source
            moveLabel.Text = display
            local score = ""
            if result.mate then
                score = result.mate >= 0 and ("  ·  mate in " .. result.mate)
                    or ("  ·  mated in " .. math.abs(result.mate))
            elseif result.eval then
                score = string.format("  ·  %+.2f", result.eval)
            end
            detail.Text = string.format("%s  ·  depth %s%s  ·  %.1f s", source,
                tostring(result.depth or info.depth or 0), score, os.clock() - info.start)
            hud.showMove(display)
            draw(move)
            if state.autoPlay then scheduleAutoPlay() end
        end)
    end

    local auto, autoPlay, seconds = state.auto, state.autoPlay, state.seconds
    bind(function()
        local changed = auto ~= state.auto or autoPlay ~= state.autoPlay or seconds ~= state.seconds
        if changed then
            local secondsChanged = seconds ~= state.seconds
            local wasAutoPlay = autoPlay
            local previousAttempted = attempted
            auto, autoPlay, seconds = state.auto, state.autoPlay, state.seconds
            if secondsChanged then
                clear()
                active = nil
                update(previousAttempted)
            else
                if wasAutoPlay and not autoPlay then
                    autoToken += 1
                    if autoTries == 0 then autoKey = nil end
                    autoBusy = false
                end
                if not state.auto and not state.autoPlay then
                    if busy then
                        clear()
                        active = nil
                        update(false)
                    end
                elseif state.autoPlay then
                    if attempted and best and not busy then
                        scheduleAutoPlay()
                    elseif not busy then
                        if not best then clear() end
                        update(false)
                    end
                elseif state.auto and not attempted and not busy then
                    update(false)
                end
            end
        end
        draw(move)
    end)

    analyze.Activated:Connect(function()
        if stats then
            stats.stop = true
        elseif not busy then
            update(true)
        end
    end)

    local timer = 0
    listen(Run.Heartbeat, function(dt)
        timer += dt
        if timer < .12 then return end
        timer = 0
        update(false)
        if move then draw(move) end
    end)
    update(false)
end

local function connectChess()
    local function module(parent, name)
        local child = parent:WaitForChild(name, 5)
        assert(child, "Could not find " .. name)
        return child
    end
    local app = require(module(module(Rep, "ChessClient"), "App"))
    assert(type(app) == "table", "The RoChess API has changed")
    return app
end
local connecting, connected = false, false
local function launch()
    if connecting or connected then return end
    connecting = true
    gameStatus.Text = "Connecting to RoChess…"
    local ok, app = pcall(connectChess)
    connecting = false
    if not gui.Parent then return end
    if not ok then
        warn("[Byster Hub] RoChess:", app)
        gameStatus.Text = "RoChess modules unavailable"
        detail.Text = "Open RoChess! and try again"
        analyze.Text = "Reconnect"
        return
    end
    connected = true
    startAssistant(app)
end
analyze.Activated:Connect(launch)
task.spawn(launch)
return gui
