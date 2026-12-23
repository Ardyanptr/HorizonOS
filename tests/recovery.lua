-- Run from the boot volume with nvim -i NONE -u NONE -l ../tests/recovery.lua
local total, free = 1048576, 786432
local output, shutdown, input = {}, nil, 19
local gpu = {
    setBackground=function(c) assert(c==0x103A8A) end,
    setForeground=function() end,
    getResolution=function()return 40,13 end,
    fill=function()end,
    set=function(x,y,s)
        assert(x>=1 and x+#s<=41 and y>=1 and y<=13)
        output[#output+1]=s
    end
}
local fs={exists=function()return false end}
function fs.open(path)
    if path=="/kernel/core.lua" then
        return {source='return {start=function() error("simulated failure") end}'}
    end
    local h=assert(io.open("."..path,"r"))
    local source=h:read("*a")
    h:close()
    return {source=source}
end
function fs.read(h)
    local s=h.source
    h.source=nil
    return s
end
function fs.close() end
component={
    list=function()return function()return "gpu" end end,
    proxy=function(a)return a=="boot" and fs or gpu end
}
computer={
    getBootAddress=function()return "boot" end,
    totalMemory=function()return total end,
    freeMemory=function()return free end,
    pullSignal=function()return "key_down","kbd",0,input end,
    shutdown=function(reboot)shutdown=reboot end
}
local native = load
if _VERSION=="Lua 5.1" then load=loadstring end
dofile("init.lua")
assert(shutdown==true and table.concat(output,""):find("simulated failure",1,true))
local crash=load_module("/kernel/crash.lua")
input,shutdown=28,nil
crash.show("desktop","recovery test",true)
assert(shutdown==nil)
input=31
crash.show("kernel","shutdown test",false)
assert(shutdown==false)
local memory=load_module("/drivers/memory.lua")
assert(memory.used()==262144 and memory.usage()==25)
assert(memory.available()==655360)
free=4096
assert(memory.available()==0)
-- Document apps must open without querying available RAM.
computer.freeMemory=function() error("Unexpected memory query") end
local context={invalidate=function()end}
for _,name in ipairs({"sheets","paint"}) do
    local app=load_module("/applications/"..name..".lua")(context,{name=name,w=38,h=11})
    assert(app.data and not app.dirty)
end
load=native
print("Crash screen and memory checks passed")

