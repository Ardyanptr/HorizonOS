-- A small strip of final cells for GPUs without off-screen buffers.
-- Only keep a previous frame when there is ample spare RAM.
return function(display, memory)
    local width, height = display.width, display.height
    local chars, ink, paper = {}, {}, {}
    local oldChars, oldInk, oldPaper
    local rows, base = 1, 0
    local frame = {}
    local bytes = width * height * 112

    function frame.trim()
        oldChars, oldInk, oldPaper = nil, nil, nil
        if rows > 1 then chars, ink, paper = {}, {}, {} end
        rows = 1
    end

    function frame.capacity()
        local spare = memory.available()
        if spare == 0 then
            frame.trim()
        elseif not oldChars and spare > bytes * 3 then
            oldChars, oldInk, oldPaper = {}, {}, {}
        end
        rows = math.max(rows,math.min(8,math.floor(spare / (width*512))))
        return rows
    end

    function frame.begin(y, count)
        base = (y-1)*width
        for i=1,count*width do paper[i] = nil end
    end

    function frame.fill(x,y,w,h,bg)
        for row=y,y+h-1 do
            local start = (row-1)*width+x-base
            for i=start,start+w-1 do
                chars[i], ink[i], paper[i] = " ", 0, bg
            end
        end
    end

    function frame.text(x,y,msg,fg,bg)
        local i = (y-1)*width+x-base
        for char in msg:gmatch("[\1-\127\194-\244][\128-\191]*") do
            chars[i], ink[i], paper[i] = char, fg, bg
            i = i+1
        end
    end

    local function changed(i)
        return paper[i] and (not oldChars or oldChars[base+i] ~= chars[i]
            or oldInk[base+i] ~= ink[i] or oldPaper[base+i] ~= paper[i])
    end

    function frame.flush(x,y,w,h)
        local background
        for row=y,y+h-1 do
            local offset = (row-1)*width-base
            local i, last = offset+x, offset+x+w-1
            while i <= last do
                if changed(i) then
                    local start, fg, bg = i, ink[i], paper[i]
                    repeat
                        if oldChars then
                            oldChars[base+i], oldInk[base+i], oldPaper[base+i] = chars[i], ink[i], paper[i]
                        end
                        i = i+1
                    until i > last or ink[i] ~= fg or paper[i] ~= bg or not changed(i)
                    if background ~= bg then display.background(bg) background = bg end
                    display.text(start-offset,row,table.concat(chars,"",start,i-1),fg)
                else
                    i = i+1
                end
            end
        end
    end
    return frame
end
