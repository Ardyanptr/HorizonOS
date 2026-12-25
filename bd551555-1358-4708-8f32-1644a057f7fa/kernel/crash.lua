local events = load_module("/kernel/events.lua")
-- Keep recovery independent of the desktop, theme and filesystem drivers.
local crash = {}

function crash.show(stage, reason, recoverable)
    if type(collectgarbage) == "function" then pcall(collectgarbage,"collect") end
    local gpu = component.proxy(component.list("gpu")())
    if gpu.setActiveBuffer then pcall(gpu.setActiveBuffer,0) end
    if gpu.getScreen and not gpu.getScreen() then gpu.bind(component.list("screen")()) end
    local w,h = gpu.getResolution()
    local white, accent, muted = 0xFFFFFF, 0x66DDFF, 0xB7CCE6
    gpu.setBackground(0x0B2042)
    gpu.setForeground(white)
    gpu.fill(1,1,w,h," ")
    local width = math.max(1,math.min(w-4,64))
    local x = math.floor((w-width)/2)+1
    local top = math.max(1,math.floor((h-13)/2)+1)
    local bottom = math.min(h,top+12)
    local function put(y,text,color)
        if y<1 or y>h then return end
        gpu.setForeground(color or white)
        gpu.set(x,y,text:sub(1,width))
    end
    local actions = recoverable and "Enter  Shell    R  Restart    S  Shut down" or "R  Restart    S  Shut down"
    if #actions>width then
        actions = (recoverable and "Enter shell  " or "").."R reboot  S off"
    end
    put(top,"HorizonOS   /   System stopped",accent)
    if h>=10 then put(top+1,string.rep("-",width),muted) end
    local row = top+(h>=10 and 3 or 1)
    if row<bottom then put(row,"Stopped in "..tostring(stage)) end
    local message = tostring(reason):sub(1,320):gsub("[^ -~]"," "):gsub(" +"," ")
    local last = bottom-(h>=10 and 4 or 1)
    for y=row+1,last do
        if #message==0 then break end
        local n = width
        if #message>width then
            if y==last and width>3 then
                message=message:sub(1,width-3).."..."
            else
                n=message:sub(1,width):match(".*() ") or width
            end
        end
        put(y,message:sub(1,n),muted)
        message=message:sub(n+1):gsub("^ +","")
    end
    if h>=10 then
        put(bottom-2,string.format("Free memory   %d KiB",math.floor(computer.freeMemory()/1024)),muted)
    end
    put(bottom,actions,accent)
    while true do
        local event, _, _, code = events.pull()
        if event == "key_down" then
            if recoverable and code == 28 then return end
            if code == 19 or code == 31 then
                computer.shutdown(code == 19)
                return
            end
        end
    end
end

return crash
