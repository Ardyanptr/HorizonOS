-- Example Horizon Store application.
local count = 0
return {
    draw = function(view,theme)
        view.text(2,2,"Counter   " .. count,theme.accent)
        view.text(2,4,"Tap here or press Space to count")
    end,
    key = function(char)
        if char == 32 then count = count + 1 end
    end,
    touch = function()
        count = count + 1
    end
}
