-- Byster Hub · RoChess. Запускается на клиенте RoChess, Loader не требуется.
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
    {"Сакура", "FF9CBD", "C4A0FF", "783B5A", "19121F"},
    {"Сирень", "BEA2FF", "F3AFFF", "563F8E", "16112A"},
    {"Мята", "73EECB", "A9E8FF", "226561", "0B201F"},
    {"Лёд", "86D9FF", "A6B2FF", "285986", "0C192B"},
    {"Янтарь", "FFCB70", "FF968B", "8F4D29", "24180F"},
    {"Коралл", "FF897E", "FFC898", "823A44", "261217"},
    {"Лайм", "BEF17C", "65E8AD", "4B692E", "141F11"},
    {"Графит", "E5EBFC", "9DAEC6", "495262", "14161D"},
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
    auto = true, arrow = true, highlight = true, swap = false, seconds = 10}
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

-- Во время перетаскивания показываем выбранное значение. Применяем его один раз
-- при отпускании, чтобы не запускать новый поиск на каждом делении.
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

-- Верхняя плашка. Локальные координаты считаются внутри безопасной области ScreenGui.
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

-- Нижняя навигация. Каждая страница занимает 596 × 320.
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
for i, title in ipairs({"Партия", "Оформление", "Сеанс", "Настройки"}) do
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

-- Ветка за портретом, чтобы не закрывать лицо.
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
local gameStatus = label(banner, "Подключение к RoChess…", 22, 17, 324, 21, 14, "pale")
label(banner, player.DisplayName, 21, 40, 293, 39, 29, ink, bold)
local minimizeGame = button(banner, "Свернуть   ·   K", 22, 90, 139, 34, "accent", 13, base)
minimizeGame.Activated:Connect(toggleMini)
local swap = button(banner, "Поменять блоки", 171, 90, 150, 34, surface, 13)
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
numberSlider(quick, "Время анализа", "seconds", 18, 8, 254, 1, 30, 1, " с", 42)
toggle(quick, "auto", "Автоанализ", 11, 56, 268, 35)
toggle(quick, "arrow", "Стрелка на доске", 11, 91, 268, 35)
toggle(quick, "highlight", "Подсветка клеток", 11, 126, 268, 35)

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
heading(overview, "Рекомендованный ход")
local moveLabel = label(overview, "—", 17, 37, 260, 42, 30, "accent", bold)
local detail = label(overview, "Vortex + локальный поиск", 18, 79, 259, 23, 13, dim)
local analyze = button(overview, "Найти ход", 15, 113, 262, 38, "accent", 14, base)
bind(function()
    overview.Position = px(state.swap and 304 or 0,154)
    quick.Position = px(state.swap and 0 or 306,154)
end)

-- Оформление
label(style, "Цветовая тема", 0, 0, 300, 32, 20, ink, bold)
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
heading(effects, "Эффекты")
toggle(effects, "motion", "Анимация", 11, 36, 270)
toggle(effects, "sparks", "Светлячки", 11, 76, 270)
toggle(effects, "snow", "Снег и звёзды", 11, 116, 270)
local widgets = card(style, 304, 158, 292, 162)
heading(widgets, "Индикаторы")
toggle(widgets, "watermark", "Watermark", 11, 36, 270)
toggle(widgets, "compact", "Компактная плашка", 11, 76, 270)
toggle(widgets, "fps", "FPS в шапке меню", 11, 116, 270)

-- Статистика за последние 40 секунд
local history = card(stats, 0, 0, 596, 201)
heading(history, "Частота кадров")
local average = label(history, "", 280, 12, 296, 25, 13, dim, normal, right)
local largeGraph = chart(rect(history, 18, 55, 560, 120), 560, 120, 80)
local values = {}
for i, name in ipairs({"Время сеанса", "Игроки", "Сейчас"}) do
    local box = card(stats, (i-1)*202, 217, 192, 103)
    label(box, name, 16, 13, 160, 25, 14, dim)
    values[i] = label(box, "—", 16, 42, 162, 40, 24, "accent", bold)
end

-- Настройки окна
local controls = card(options, 0, 0, 596, 115)
numberSlider(controls, "Масштаб окна", "zoom", 18, 12, 560, 75, 125, 5, "%", 56)
toggle(controls, "dim", "Затемнение фона", 10, 72, 574)
local keys = card(options, 0, 129, 596, 125)
heading(keys, "Управление")
for i, pair in ipairs({{"Свернуть в мини-панель", "K"}, {"Скрыть или показать меню", "Right Ctrl"}}) do
    label(keys, pair[1], 18, i*36+4, 350, 36, 14)
    local key = rect(keys, 478, i*36+7, 100, 29, raised, 7)
    label(key, pair[2], 0, 0, 100, 29, 13, ink, bold, center)
end
local reset = button(options, "Сбросить настройки", 0, 273, 287, 47, surface, 14)
local recenter = button(options, "По центру экрана", 301, 273, 295, 47, "accent", 14, base)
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
        -- Не перекрывать портрет и крупные цифры на главной.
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
        average.Text = "В среднем  " .. math.round(total/#samples) .. " FPS"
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

-- Обычные шахматы. В дампе RoChess a1=1, h8=64, белые фигуры положительные.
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
    -- Геометрия доски постоянна. На каждой глубине проверяем только достижимые поля.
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
                -- Обычный ход пешкой.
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
        -- Для повторения позиций поле en passant важно только при законном взятии.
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

-- Привязка к реальным центрам Squares.S1 … S64, включая поворот доски.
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
    if type(s)~="table" then return nil,"Ожидание партии" end
    if s.over then return nil,"Партия завершена" end
    if type(s.ucis)~="table" or type(s.positions)~="table" then return nil,"Загрузка истории…" end
    local ply = #s.ucis
    if type(s.viewPly)=="number" and s.viewPly>=0 and s.viewPly<ply then return nil,"Просмотр истории" end
    local board = s.positions[ply]
    if type(board)~="table" then return nil,"Обновление доски…" end
    local ok,myTurn = pcall(s.isMyTurn,s)
    if not ok or type(myTurn)~="boolean" then return nil,"Неизвестна очередь хода" end
    if not myTurn then return nil,"Ход соперника" end
    local fen = s.startFen
    if not fen or fen=="" then fen=START end
    if type(fen)~="string" then return nil,"Неизвестная стартовая позиция" end
    local moves = table.create(ply)
    for i=1,ply do
        if type(s.ucis[i])~="string" then return nil,"Обновление истории…" end
        moves[i]=s.ucis[i]:lower()
    end
    for i=1,64 do
        if type(board[i])~="number" then return nil,"Обновление доски…" end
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
-- Оценки в сотых долях пешки. Бонусы за расположение зеркальны для обоих цветов.
local worth = {100,320,335,505,940,0}
local function makeEvaluator()
    local opening,ending={},{}
    local phaseWeight={0,1,1,2,4,0}
    for piece=-6,6 do
        if piece==0 then continue end
        local k,side=math.abs(piece),math.sign(piece)
        local mg,eg={},{}
        opening[piece],ending[piece]=mg,eg
        for square=1,64 do
            local file,rank=(square-1)%8,math.floor((square-1)/8)
            if side<0 then rank=7-rank end
            local flank=math.abs(file-3.5)
            local central=7-flank-math.abs(rank-3.5)
            local mid,late=0,0
            if k==1 then
                mid=rank*5 + (flank<1 and rank>=2 and 18 or 0) - (rank==1 and flank<1 and 10 or 0)
                late=rank*rank*2+central*2
            elseif k==2 then
                mid=central*12-38-(rank==0 and 10 or 0)
                late=central*8-26
            elseif k==3 then
                mid=central*5-(rank==0 and 16 or 0)
                late=central*4
            elseif k==4 then
                mid=(rank==6 and 22 or 0)-flank*2
                late=rank==6 and 20 or 0
            elseif k==5 then
                mid=central*2-(rank>1 and 10 or 0)
                late=central*4
            else
                mid=-central*10-rank*9+((file==6 or file==2) and rank==0 and 28 or 0)
                late=central*12
            end
            mg[square]=(worth[k]+mid)*side
            eg[square]=(worth[k]+late)*side
        end
    end
    local pawns={[1]={},[-1]={}}
    local furthest={[1]={},[-1]={}}
    return function(pos)
        local mg,eg,phase,whiteB,blackB=0,0,0,0,0
        local board=pos.board
        for f=0,9 do
            pawns[1][f],pawns[-1][f]=0,0
            furthest[1][f],furthest[-1][f]=8,-1
        end
        for i=1,64 do
            local piece=board[i]
            if piece==0 then continue end
            mg+=opening[piece][i]
            eg+=ending[piece][i]
            phase+=phaseWeight[math.abs(piece)]
            if piece==3 then whiteB+=1 elseif piece==-3 then blackB+=1 end
            if math.abs(piece)==1 then
                local file,rank=(i-1)%8+1,math.floor((i-1)/8)
                pawns[piece][file]+=1
                if piece==1 then furthest[1][file]=math.min(furthest[1][file],rank)
                else furthest[-1][file]=rank end
            end
        end
        local structure=(whiteB>=2 and 32 or 0)-(blackB>=2 and 32 or 0)
        for i=1,64 do
            local piece=board[i]
            if piece==0 then continue end
            local side=math.sign(piece)
            local file,rank=(i-1)%8+1,math.floor((i-1)/8)
            local own=pawns[side]
            if math.abs(piece)==1 then
                if own[file]>1 then structure-=side*8 end
                if own[file-1]+own[file+1]==0 then structure-=side*13 end
                local opp=furthest[-side]
                local passed=true
                for f=file-1,file+1 do
                    -- Отсутствующая пешка не блокирует проходную.
                    if pawns[-side][f]>0 and (opp[f]-rank)*side>0 then passed=false break end
                end
                if passed and own[file]==1 then
                    local advance=side==1 and rank or 7-rank
                    mg+=side*advance*advance
                    eg+=side*advance*advance*3
                end
            elseif math.abs(piece)==4 and own[file]==0 then
                structure+=side*(pawns[-side][file]==0 and 20 or 10)
            elseif math.abs(piece)==6 and (rank==0 or rank==7) then
                for f=math.max(1,file-1),math.min(8,file+1) do
                    if board[(rank+side)*8+f]==side then mg+=side*11 end
                end
            end
        end
        phase=math.min(24,phase)
        return pos.side*(structure+math.round((phase*mg+(24-phase)*eg)/24))+7
    end
end
local evaluate=makeEvaluator()

local function reconstruct(position)
    local pos = rules.parse(position.fen)
    if not pos or not matchesBoard(pos.board,position.initial) then
        return nil,"Проверь начальную позицию"
    end
    local counts={[rules.key(pos)]=1}
    for i,uci in ipairs(position.moves) do
        pos = rules.apply(pos,uci)
        if not pos then return nil,"Ошибка истории на полуходе "..i end
        local observed=position.positions[i]
        if i<#position.moves and observed and not matchesBoard(pos.board,observed) then
            return nil,"Расхождение на полуходе "..i
        end
        local key=rules.key(pos)
        counts[key]=(counts[key] or 0)+1
    end
    if not matchesBoard(pos.board,position.board) then return nil,"История не совпала с доской" end
    return pos,counts
end

local MATE,INF=30000,32000
local function anyMove() return true end
local function insufficient(board)
    local bishops,knights,color=0,0,nil
    for i=1,64 do
        local k=math.abs(board[i])
        if k==0 or k==6 then continue end
        if k==2 then
            knights+=1
        elseif k==3 then
            local shade=((i-1)%8+math.floor((i-1)/8))%2
            if color and color~=shade then return false end
            color=shade
            bishops+=1
        else
            return false
        end
    end
    return knights==0 or (bishops==0 and knights==1)
end

-- Упорядочивание влияет на скорость отсечений, но не исключает тихие ходы.
local function orderedMoves(pos,tactical,first,killer)
    local list={}
    local _,legal=rules.visit(pos,function(child,uci,from,to)
        local moving=math.abs(pos.board[from])
        local taken=math.abs(pos.board[to])
        if moving==1 and to==pos.ep then taken=1 end
        local priority=0
        if taken>0 then priority=10000+worth[taken]*10-worth[moving] end
        if #uci==5 then priority+=15000+worth[math.abs(child.board[to])] end
        if uci==first then priority+=100000 elseif uci==killer then priority+=9000 end
        list[#list+1]={uci=uci,pos=child,priority=priority}
    end,tactical)
    table.sort(list,function(a,b) return a.priority>b.priority end)
    return list,legal
end

-- Альфа-бета с углублением. При истечении времени nil распространяется до корня,
-- поэтому результат незавершённой итерации никогда не заменяет предыдущий.
local function search(root,counts,roots,clock,stats,coach)
    local hints,killers={},{}
    local function node(pos,depth,ply,alpha,beta)
        if not clock() then return nil end
        stats.nodes+=1
        local checked=rules.inCheck(pos.board,pos.side)
        local key=rules.key(pos)
        local seen=counts[key] or 0
        if seen>=2 or pos.halfmove>=100 or insufficient(pos.board) then
            if checked and not rules.visit(pos,anyMove) then return ply-MATE end
            return 0
        end
        local tactical=depth<=0 and not checked
        local best=-INF
        -- На границе обычного поиска досчитываем размены, превращения и уходы из-под шаха.
        if tactical or depth<=-12 then
            best=evaluate(pos)
            if best>=beta or depth<=-8 then
                if not rules.visit(pos,anyMove) then return checked and ply-MATE or 0 end
                return best
            end
            alpha=math.max(alpha,best)
        end
        local list,legal=orderedMoves(pos,tactical,hints[key],killers[ply])
        if not legal then return checked and ply-MATE or 0 end
        counts[key]=seen+1
        local preferred
        for _,item in ipairs(list) do
            local reply=node(item.pos,depth-1,ply+1,-beta,-alpha)
            if not reply then
                counts[key]=seen>0 and seen or nil
                return nil
            end
            if -reply>best then best,preferred=-reply,item.uci end
            alpha=math.max(alpha,best)
            if alpha>=beta then
                if item.priority==0 then killers[ply]=item.uci end
                break
            end
        end
        counts[key]=seen>0 and seen or nil
        -- Повторы зависят от пути. Запоминаем ход для порядка поиска, а не оценку.
        if depth>0 and preferred then hints[key]=preferred end
        return best
    end

    local choice,score
    local depth=1
    while clock() do
        local seed=coach.move
        for _,item in ipairs(roots) do
            item.order=item.uci==seed and INF+2 or (item.uci==choice and INF+1 or item.last or 0)
        end
        table.sort(roots,function(a,b) return a.order>b.order end)
        local best,bestMove,seedScore=-INF,nil,nil
        stats.done=0
        for index,item in ipairs(roots) do
            local value=node(item.pos,depth-1,1,-INF,-best)
            if not value then break end
            item.last=-value
            if item.uci==seed then seedScore=-value end
            if -value>best then best,bestMove=-value,item.uci end
            stats.done=index
        end
        if stats.done<#roots then break end
        stats.depth=depth
        choice,score=bestMove,best
        -- Первым разбирается Vortex с полным окном. При близкой оценке доверяем
        -- ему, пока собственный поиск неглубок и не нашёл форсированный мат.
        if seedScore and math.abs(best)<29000 and math.abs(seedScore)<29000
            and best-seedScore<=math.max(35,110-15*depth) and not (seedScore==0 and best>0) then
            choice,score=seed,seedScore
        end
        if math.abs(score)>=29000 then break end
        depth+=1
    end
    if score and score>=29000 then
        local moves=math.ceil((MATE-score)/2)
        return choice,moves==1 and "Мат в один ход" or (moves==2 and "Мат в два хода" or "Мат за "..moves)
    end
    if score and score<=-29000 then return choice,"Угроза мата" end
    if not choice then return coach.move or roots[1].uci,"Мало времени" end
    return choice,choice==coach.move and "Vortex + поиск" or "Локальный поиск"
end

local function recommend(position,bot,seconds,alive,stats)
    local root,counts=reconstruct(position)
    if not root then return nil,counts end
    local roots=orderedMoves(root,false)
    stats.total=#roots
    if #roots==0 then return nil,rules.inCheck(root.board,root.side) and "Мат" or "Пат" end
    if insufficient(root.board) then return nil,"Нет материала для мата" end
    for _,item in ipairs(roots) do
        local child=item.pos
        if rules.inCheck(child.board,child.side) and not rules.visit(child,anyMove) then
            return item.uci,"Мат в один ход"
        end
    end
    if #roots==1 then return roots[1].uci,"Единственный ход" end
    local deadline=stats.start+seconds
    local coach={}
    -- Отдельная подсказка Vortex. Быстрый ответ не завершает наш цикл поиска.
    task.defer(function()
        if not alive() then return end
        local settings={rating=2800,playRating=2800,depth=20,time=seconds,blunder=0,noise=0}
        local ok,move=pcall(bot.think,position.fen,table.clone(position.moves),settings,{})
        if not alive() then return end
        if ok and type(move)=="string" and rules.apply(root,move:lower()) then
            coach.move=move:lower()
        else
            warn("[Byster Hub] Vortex не дал легальный ход, продолжаю локально")
        end
    end)
    local slice=os.clock()
    local function clock()
        local now=os.clock()
        if now>=deadline or stats.stop or not alive() then return false end
        if now-slice>=.006 then
            task.wait()
            slice=os.clock()
            return alive() and not stats.stop and slice<deadline
        end
        return true
    end
    return search(root,counts,roots,clock,stats,coach)
end

local function startAssistant(app,bot)
    local active, generation, busy, attempted, move = nil,0,false,false,nil
    local stats,queued
    local function metrics(info)
        return string.format("Глубина %d  ·  %d поз.  ·  %.1f с",info.depth,info.nodes,os.clock()-info.start)
    end
    local function clear()
        generation += 1
        stats,queued = nil,false
        move,attempted = nil,false
        moveLabel.Text, detail.Text = "—","Vortex + локальный поиск"
        analyze.Text = "Найти ход"
        overlay.Visible=false
        hud.showMove(nil)
    end
    local function current(a,b)
        return a and b and a.session==b.session and a.key==b.key
    end
    local function update(force)
        if not gui.Parent then return end
        local pos,message = snapshot(app)
        if not pos then
            if active then clear() end
            active=nil
            gameStatus.Text=message
            return
        end
        if not current(pos,active) then
            clear()
            active=pos
            gameStatus.Text="Твой ход"
        end
        if busy then
            if force and not stats then queued=true end
            if stats then
                detail.Text=metrics(stats)
                moveLabel.Text=string.format("%.1f / %d с",math.min(state.seconds,os.clock()-stats.start),state.seconds)
                gameStatus.Text=string.format("Анализ  ·  %d из %d ходов на уровне %d",stats.done,stats.total,stats.depth+1)
                if stats.depth>0 then analyze.Text="Ход сейчас" end
            end
            return
        end
        if not force and not queued and (not state.auto or attempted) then return end
        clear()
        busy,attempted=true,true
        local request = generation
        local seconds=state.seconds
        local info={start=os.clock(),depth=0,nodes=0,done=0,total=0}
        stats=info
        local function alive() return request==generation and stats==info and gui.Parent~=nil end
        gameStatus.Text, analyze.Text = "Считаю ход…", "Анализ…"
        task.defer(function()
            if request~=generation or not gui.Parent then busy=false return end
            local ok,result,reason = pcall(recommend,pos,bot,seconds,alive,info)
            busy=false
            if not gui.Parent or request~=generation then return end
            stats=nil
            local latest = snapshot(app)
            if not current(pos,latest) then
                active=nil
                clear()
                gameStatus.Text="Обновление позиции…"
                return
            end
            analyze.Text="Пересчитать"
            if not ok then
                warn("[Byster Hub] RoChess:",result)
                gameStatus.Text="Ошибка расчёта"
                detail.Text="Подробности в консоли F9"
                return
            end
            if not result then
                gameStatus.Text="Подсказка недоступна"
                detail.Text=reason
                return
            end
            move=result
            local display=move:sub(1,2):upper().." → "..move:sub(3,4):upper()
            if #move==5 then display..="="..move:sub(5):upper() end
            gameStatus.Text="Твой ход  ·  "..(math.floor(#pos.moves/2)+1).."  ·  "..reason
            moveLabel.Text=display
            detail.Text=info.depth>0 and metrics(info) or reason
            hud.showMove(display)
            draw(move)
        end)
    end
    local auto,seconds=state.auto,state.seconds
    bind(function()
        if auto~=state.auto or seconds~=state.seconds then
            local rerun = auto==state.auto and attempted
            auto,seconds=state.auto,state.seconds
            clear()
            active=nil
            update(rerun)
        end
        draw(move)
    end)
    analyze.Activated:Connect(function()
        if stats and stats.depth>0 then
            stats.stop=true
        else
            update(true)
        end
    end)
    local timer=0
    listen(Run.Heartbeat,function(dt)
        timer+=dt
        if timer<.12 then return end
        timer=0
        update(false)
        if move then draw(move) end
    end)
    update(false)
end

local function connectChess()
    local function module(parent,name)
        local child=parent:WaitForChild(name,5)
        assert(child,"Не найден "..name)
        return child
    end
    local app=require(module(module(Rep,"ChessClient"),"App"))
    local bot=require(module(module(Rep,"Chess"),"VortexBot"))
    assert(type(app)=="table" and type(bot)=="table" and type(bot.think)=="function","Изменился API RoChess")
    return app,bot
end
local connecting,connected=false,false
local function launch()
    if connecting or connected then return end
    connecting=true
    gameStatus.Text="Подключение к RoChess…"
    local ok,app,bot=pcall(connectChess)
    connecting=false
    if not gui.Parent then return end
    if not ok then
        warn("[Byster Hub] RoChess:",app)
        gameStatus.Text="Модули RoChess недоступны"
        detail.Text="Открой RoChess! и повтори"
        analyze.Text="Подключиться снова"
        return
    end
    connected=true
    startAssistant(app,bot)
end
analyze.Activated:Connect(launch)
task.spawn(launch)
return gui
