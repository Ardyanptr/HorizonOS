-- Keep recovery independent of the desktop, theme and filesystem drivers.
local crash = {}

function crash.show(stage, reason, recoverable)
    if type(collectgarbage) == "function" then pcall(collectgarbage,"collect") end
    local gpu = component.proxy(component.list("gpu")())
    if gpu.setActiveBuffer then pcall(gpu.setActiveBuffer,0) end
    if gpu.getScreen and not gpu.getScreen() then gpu.bind(component.list("screen")()) end
    local w,h = gpu.getResolution()
    gpu.setBackground(0x103A8A)
    gpu.setForeground(0xFFFFFF)
    gpu.fill(1,1,w,h," ")
    local width = math.min(w-4,76)
    local x = math.floor((w-width)/2)+1
    local top = math.max(1,math.floor((h-12)/2)+1)
    local function put(y,text)
        if y <= h then gpu.set(x,y,text:sub(1,width)) end
    end
    put(top,"HorizonOS   /   System failure")
    put(top+2,"Stopped in " .. stage)
    local message = tostring(reason):sub(1,320):gsub("[^ -~]"," ")
    local last = math.min(h-4,top+7)
    for y=top+4,last do
        local start = (y-top-4)*width+1
        if start > #message then break end
        put(y,message:sub(start,start+width-1))
    end
    gpu.setForeground(0xBEDBFF)
    put(h-3,string.format("Free RAM   %d KiB", math.floor(computer.freeMemory()/1024)))
    if recoverable then put(h-1,"Enter   Return to shell") end
    put(h,"R   Restart      S   Shut down")
    while true do
        local event, _, _, code = computer.pullSignal()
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
