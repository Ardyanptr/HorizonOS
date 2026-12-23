-- Boot-only console. Keep a bounded history even after graphics takes over.
return function(display,start)
    local log={}
    local entries,count={},0
    local limit=computer.freeMemory()<131072 and 64 or 256
    local y,live=1,true
    local colors={OK=0x79E6A5,INFO=0xB6D5F5,WARN=0xFFCF72,FAIL=0xFF8080}
    display.clear()
    function log.write(level,message,at)
        message=tostring(message):gsub("%c"," ")
        local prefix=string.format("[%8.3f] %-4s ",(at or computer.uptime())-start,level)
        count=count+1
        entries[(count-1)%limit+1]=prefix..message
        if not live then return end
        local width=display.width-#prefix
        if width<1 then return end
        repeat
            if y>display.height then
                local rows=math.max(1,math.floor(display.height/5))
                display.scroll(rows)
                y=y-rows
            end
            display.text(1,y,prefix..unicode.sub(message,1,width),colors[level])
            y=y+1
            prefix=string.rep(" ",#prefix)
            message=unicode.sub(message,width+1)
        until message==""
    end
    function log.info(msg) log.write("INFO",msg) end
    function log.ok(msg) log.write("OK",msg) end
    function log.warn(msg) log.write("WARN",msg) end
    function log.fail(msg) log.write("FAIL",msg) end
    function log.detach()
        if live then live=false return y end
    end
    function log.dump(output,filter)
        filter=(filter or ""):lower()
        if count>limit then output("Showing last "..limit.." of "..count.." boot records") end
        for i=math.max(1,count-limit+1),count do
            local text=entries[(i-1)%limit+1]
            if text:lower():find(filter,1,true) then output(text) end
        end
    end
    return log
end
