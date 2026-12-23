local disk = {}

local drivers = load_module("/drivers/drivers.lua")
local storage = drivers.load("storage")
local partition = drivers.load("partition")

local function size(bytes)
    if bytes < 1024 then return bytes .. " B" end
    if bytes < 1048576 then return string.format("%.1f KiB", bytes / 1024) end
    return string.format("%.2f MiB", bytes / 1048576)
end

function disk.targets(progress)
    local items, values = {}, {}
    local devices = storage.scan(progress)
    for i, fs in ipairs(devices) do
        fs.free = fs.total - fs.used
        local label = unicode.sub(fs.label:gsub("%c", " "), 1, 8)
        items[i] = label .. " " .. fs.address:sub(1, 6) .. " " .. size(fs.free)
        values[i] = fs.address
    end
    return items, values, devices
end

function disk.check(display, tui, x, y, w, h)
    local mid = y + math.floor(h / 2)
    display.erase(x + 1, y + 2, w - 2, h - 3)
    display.center(mid - 2, "Checking disks", tui.theme.text)
    local items, values, devices = disk.targets(function(done, total)
        local fraction = total > 0 and done / total or 1
        tui.progress(x + 4, mid, w - 8, fraction)
        display.erase(x + 1, mid + 1, w - 2, 1)
        display.center(mid + 1, string.format("%d of %d checked  %d%%",
            done, total, math.floor(fraction * 100)), tui.theme.muted)
    end)
    -- Hold only the completed result. Progress comes from the scan.
    drivers.load("timer").sleep(0.35)
    return items, values, devices
end

function disk.plan(fs)
    local plan, err = partition.new(fs.address, fs.free)
    if not plan then return nil, err end
    local ok, reason = partition.set(plan, "system", "/", fs.free)
    if not ok then return nil, reason end
    return plan, partition.encode(plan)
end

function disk.summary(fs, bytes)
    return fs.address:sub(1, 8) .. "  " .. size(bytes)
end

return disk
