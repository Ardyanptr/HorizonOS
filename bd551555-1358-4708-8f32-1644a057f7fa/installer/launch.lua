local launch = {}

local drivers = load_module("/drivers/drivers.lua")
local tui = load_module("/installer/tui.lua")

local display = drivers.load("display")
local timer = drivers.load("timer")
local theme = tui.theme

local pages = load_module("/installer/pages.lua")

local duration = 0.24
local frameTime = 1 / 20

local function draw(step, selected, move, t, firstFrame)
    local w = math.min(72, display.width - 2)
    local h = math.min(26, display.height - 1)
    local x = math.floor((display.width - w) / 2) + 1
    local y = math.floor((display.height - h) / 2) + 1
    local footer = y + h - 4
    local page = pages[step]
    local rows = {}

    local text, accent, muted = theme.text, theme.accent, theme.muted

    if move ~= 0 and step <= #pages then
        if firstFrame then
            display.erase(x + 1, y + 2, w - 2, h - 6)
        end
        local fade = 0.25 + 0.75 * t
        text = tui.blend(theme.background, text, fade)
        accent = tui.blend(theme.background, accent, fade)
        muted = tui.blend(theme.background, muted, fade)
        tui.progress(x + 3, y + 1, w - 6, (step - move * (1 - t)) / #pages)
    elseif move == 0 then
        accent = tui.blend(theme.text, accent, t)
    end

    if step > #pages then
        accent = tui.blend(theme.background, accent, t)
        muted = tui.blend(theme.background, muted, t)
        local mid = math.floor(display.height / 2)
        display.center(mid, "Configuration ready", accent)
        display.center(mid + 2, "No disk changes were made.", muted)
        return
    end

    if step == 1 then
        local size = math.min(20, 2 * (h - 9), 2 * math.floor((w - 2) / 4))
        local top = y + 2 + math.floor((h - 9 - size / 2) / 2)
        if firstFrame then
            display.logo(math.floor((display.width - size * 2) / 2) + 1,
                top * 2 - 1, size * 2, size, theme.accent)
        end
        display.center(top + size / 2 + 1, page.title, text)
    else
        display.center(y + 3, page.title, text)
        local spacing = h >= 20 and 3 or (h >= 15 and 2 or 1)
        local first = y + 5 + math.floor((h - 15) / 3)
        if page.items then
            local items = page.items
            if page.key == "profile" and w < 45 then
                items = {"Minimal - CLI only", "Desktop - CLI + GUI"}
            end
            rows = tui.list(x + 3, first, w - 6, items,
                selected[step], spacing, accent, text)
        else
            for i = 2, 4 do
                local item = pages[i]
                local row = first + (i - 2) * spacing
                local value = (item.values or item.items)[selected[i]]
                display.text(x + 3, row, item.title, muted)
                display.text(x + w - 3 - unicode.len(value), row, value, text)
            end
        end
    end

    if move == 0 then return nil, nil, rows end
    local backColor = step == 1 and theme.border or theme.text
    local nextColor = theme.accent
    if move < 0 then backColor = tui.blend(theme.accent, backColor, t) end
    if move > 0 then nextColor = tui.blend(theme.text, nextColor, t) end
    local back = tui.button(x + 3, footer, 10, 3, "Back",
        backColor)
    local forward = tui.button(x + w - 13, footer, 10, 3, "Next", nextColor)
    return back, forward, rows
end

function launch.run()
    local step = 1
    local selected = {1, 1, 1, 1}
    local w = math.min(72, display.width - 2)
    local h = math.min(26, display.height - 1)
    display.clear(theme.background)
    tui.panel(math.floor((display.width - w) / 2) + 1,
        math.floor((display.height - h) / 2) + 1, w, h)

    local back, forward, rows
    local direction, started, nextFrame
    local function render(firstFrame)
        local now = timer.uptime()
        local elapsed = (now - started) / (direction == 0 and 0.16 or duration)
        local left, right, items = draw(step, selected, direction,
            tui.ease(elapsed), firstFrame)
        if left then back, forward = left, right end
        rows = items
        nextFrame = elapsed < 1 and now + frameTime or nil
    end

    local function animate(move)
        direction = move
        started = timer.uptime()
        render(true)
    end

    animate(1)
    local lastMove = -1

    while true do
        if nextFrame and timer.uptime() >= nextFrame then render(false) end
        if step > #pages and not nextFrame then
            local config = {}
            for i = 2, 4 do
                local item = pages[i]
                config[item.key] = (item.values or item.items)[selected[i]]
            end
            return config
        end

        local timeout
        if nextFrame then
            timeout = math.max(0, nextFrame - timer.uptime())
        end

        local event, _, x, y = computer.pullSignal(timeout)

        if step > #pages then event = nil end

        local move = 0
        local choice
        
        if event == "touch" then
            if tui.touch(back, x, y) then move = -1 end
            if tui.touch(forward, x, y) then move = 1 end
            for i, row in ipairs(rows) do
                if tui.touch(row, x, y) then choice = i end
            end
        elseif event == "key_down" then
            if y == 203 then move = -1 end
            if y == 205 or y == 28 then move = 1 end
            
            if #rows > 0 and selected[step] then
                if y == 200 then
                    choice = math.max(1, selected[step] - 1)
                elseif y == 208 then
                    choice = math.min(#rows, selected[step] + 1)
                end
            end
        end

        if choice and rows[choice] and (event == "touch" or choice ~= selected[step]) then
            selected[step] = choice
            -- Finish any interrupted navigation before pulsing the selected row.
            if direction ~= 0 and nextFrame then draw(step, selected, direction, 1, false) end
            animate(0)
        elseif move ~= 0 and step + move >= 1 and timer.uptime() - lastMove >= 0.15 then
            lastMove = timer.uptime()
            step = step + move
            if step > #pages then display.clear(theme.background) end
            animate(move)
        end
    end
end

return launch
