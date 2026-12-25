local events = load_module("/kernel/events.lua")
local editor = {}
local drivers = load_module("/drivers/drivers.lua")
local partition = drivers.load("partition")

local function button(display, theme, x, y, label, active)
    local msg = "[" .. label .. "]"
    display.text(x, y, msg, active and theme.accent or theme.text)
    return {x = x, y = y, w = #msg, h = 1}
end

function editor.draw(display, tui, state, x, y, w, h, text, accent)
    local plan = state.plan
    local volumes = plan.volumes
    local count = #volumes
    local index = state.index
    local volume = volumes[index]
    local theme = tui.theme
    local controls = {}
    local center = x + math.floor(w / 2)
    display.center(y + 2, "Logical partitions", text)
    display.center(y + 3, string.format("%.2f KiB free", partition.free(plan) / 1024), accent)
    local row = y + math.floor((h - 3) / 2)
    if volume then
        controls.prev = button(display, theme, x + 2, row, "<", true)
        controls.next = button(display, theme, x + w - 5, row, ">", true)
        display.center(row, index .. "/" .. count .. "  " .. volume.id, text)
        display.center(row + 1, volume.mount .. "  " .. string.format("%.2f KiB", volume.size / 1024), accent)
    else
        display.center(row, "Create a root partition (/)", text)
    end
    local actions = y + h - 6
    controls.create = button(display, theme, center - 13, actions, "Create", true)
    if volume then
        controls.edit = button(display, theme, center - 3, actions, "Edit")
        controls.delete = button(display, theme, center + 5, actions, "Delete")
    end
    display.center(actions + 1, state.error or "C Create   E Edit   D Delete", theme.muted)
    state.controls = controls
end

local function amount(bytes, unit)
    return (string.format("%.20f", bytes / unit):gsub("0+$", ""):gsub("%.$", ""))
end

local function dialog(display, tui, state, action)
    local plan = state.plan
    local old = action ~= "create" and plan.volumes[state.index] or nil
    local available = partition.free(plan) + (old and old.size or 0)
    local root = not partition.resolve(plan, "/")
    local fields = {old and old.id or (root and "HorizonOS" or ""),
        old and old.mount or (root and "/" or ""), old and amount(old.size, 1024) or ""}
    local focus = root and not old and 3 or 1
    local unit = 1024
    local theme = tui.theme
    local w, h = math.min(48, display.width - 6), math.max(11, math.min(15, display.height - 6))
    local x = math.floor((display.width - w) / 2) + 1
    local y = math.floor((display.height - h) / 2) + 1
    local first = y + 2 + math.floor((h - 11) / 2)
    local label = action == "delete" and "Delete" or (old and "Save" or "Create")
    local deleting = action == "delete"
    local errorText
    display.erase(x, y, w, h)
    tui.panel(x, y, w, h, theme.accent)
    display.center(y + 1, (old and not deleting and "Edit" or label) .. " partition", theme.text)

    while true do
        local bytes = (tonumber(fields[3]) or 0) * unit
        local invalid
        if bytes <= 0 or bytes % 1 ~= 0 then invalid = "Enter a positive whole byte size"
        elseif bytes > available then invalid = "Insufficient space" end
        local toggle, fill
        if deleting then
            display.center(first + 1, old.id .. "  " .. old.mount, theme.text)
            display.center(first + 3, "Remove from the plan?", theme.muted)
        else
            display.erase(x + 1, first, w - 2, 6)
            for i, name in ipairs({"Name", "Mount", "Size"}) do
                local width = w - (i == 3 and 18 or 12)
                local value = fields[i] .. (focus == i and "_" or "")
                display.text(x + 2, first + i - 1, name, theme.muted)
                display.text(x + 8, first + i - 1, "[" .. value:sub(-width) .. "]",
                    focus == i and theme.accent or theme.text)
            end
            toggle = button(display, theme, x + w - 7, first + 2,
                unit == 1024 and "KiB" or "MiB", true)
            fill = button(display, theme, x + 2, first + 3, "Use remaining", true)
            local free = math.max(0, available - bytes)
            local rest = string.format("%.2f KiB", free / 1024)
            if #rest <= w - 24 then rest = rest .. " free" end
            display.text(x + w - 2 - #rest, first + 3, rest, theme.muted)
            tui.progress(x + 2, first + 4, w - 4, 1 - free / plan.capacity)
            display.center(first + 5, errorText or invalid or "Tab fields   F2 unit   F3 max", theme.muted)
        end
        local cancel = button(display, theme, x + 2, y + h - 2, "Cancel")
        local accept = button(display, theme, x + w - #label - 4, y + h - 2, label, true)
        local event, source, a, b
        repeat
            event, source, a, b = events.pull()
        until event == "touch" or event == "key_down"
        local touch, key = event == "touch", event == "key_down"
        local function hit(box)
            return touch and tui.touch(box, a, b)
        end
        if hit(cancel) or (key and b == 1) then return end
        if hit(accept) or (key and b == 28) then
            if deleting then
                partition.remove(plan, old.id)
                state.index = math.max(1, math.min(state.index, #plan.volumes))
                return
            end
            errorText = invalid
            if not fields[1]:match("^[A-Za-z][A-Za-z0-9_-]*$") then
                errorText = "Name must start with a letter"
            elseif fields[2]:sub(1, 1) ~= "/" then
                errorText = "Mount must start with /"
            end
            for _, v in ipairs(plan.volumes) do
                if v ~= old and v.id:lower() == fields[1]:lower() then
                    errorText = "Name already used"
                end
            end
            if not errorText then
                -- Validate the replacement before changing the active plan.
                local draft = partition.new(plan.address, plan.capacity)
                for _, v in ipairs(plan.volumes) do
                    if v ~= old then table.insert(draft.volumes, v) end
                end
                local ok, reason = partition.set(draft, fields[1], fields[2], bytes)
                if ok then
                    state.index = old and state.index or #plan.volumes + 1
                    plan.volumes[state.index] = draft.volumes[#draft.volumes]
                    return
                end
                errorText = reason
            end
        elseif not deleting and (key or touch) then
            errorText = nil
            if hit(toggle) or (key and b == 60) then
                unit = unit == 1024 and 1048576 or 1024
                if bytes > 0 and bytes % 1 == 0 then fields[3] = amount(bytes, unit) end
            elseif hit(fill) or (key and b == 61) then
                fields[3] = amount(available, unit)
                focus = 3
            elseif touch and a > x and a < x + w and b >= first and b <= first + 2 then
                focus = b - first + 1
            elseif key then
                if b == 15 or b == 208 then focus = focus % 3 + 1
                elseif b == 200 then focus = (focus + 1) % 3 + 1
                elseif b == 14 then fields[focus] = fields[focus]:sub(1, -2)
                elseif b == 211 then fields[focus] = ""
                elseif a >= 32 and a <= 126 then
                    local value = fields[focus] .. string.char(a)
                    if focus == 3 then
                        if #value <= 24 and value:match("^%d*%.?%d*$") then fields[3] = value end
                    elseif #value <= 14 then fields[focus] = value end
                end
            end
        end
    end
end

function editor.input(display, tui, state, event, a, b)
    local action
    if event == "touch" then
        for name, box in pairs(state.controls) do
            if tui.touch(box, a, b) then action = name end
        end
    elseif event == "key_down" then
        action = ({[46]="create", [18]="edit", [32]="delete", [200]="prev", [208]="next"})[b]
    end
    if not action or not state.controls[action] then return false end
    state.error = nil
    if action == "prev" or action == "next" then
        local delta = action == "prev" and -1 or 1
        state.index = (state.index - 1 + delta) % #state.plan.volumes + 1
    else
        dialog(display, tui, state, action)
    end
    return true
end

return editor
