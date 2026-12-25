local now=0
local signals={}
computer={uptime=function() return now end, pullSignal=function(t)
    if #signals>0 then return table.unpack(table.remove(signals,1)) end
    now=now+assert(t)
end}
local cache={}
function load_module(path)
    if not cache[path] then cache[path]=dofile("."..path) end
    return cache[path]
end
local timer=load_module("/drivers/timer.lua")
timer.delay_ms(10)
timer.delay_us(1000)
assert(math.abs(now-0.011)<1e-8)
print("timer OK")
local events=load_module("/kernel/events.lua")
local count=0
local token=events.listen("key_down",function() count=count+1 end)
signals[1]={"key_down","kb",42}
events.timer(0.01,function() count=count+2 end)
timer.sleep(0.02)
assert(count==3 and select(3,events.pull(0))==42 and count==3)
signals[1]={"key_down","kb",65}
events.private(events.checkpoint)
assert(count==3 and not events.pull(0))
events.cancel(token)
function computer.pushSignal(...) signals[#signals+1]={...} return true end
assert(events.emit("custom",42))
assert(select(2,events.pull(0))==42)
local recurring
recurring=events.timer(0.1,function()
    count=count+1
    if count==5 then events.cancel(recurring) end
end,true)
events.sleep(0.4)
assert(count==5)
print("events OK")
local pm=load_module("/kernel/process.lua")(computer.uptime)
local cleaned=0
local id=pm.spawn("job",function() coroutine.yield(1) end,function() cleaned=cleaned+1 end)
pm.step(error)
assert(pm.timeout(5)>0.99)
now=now+2
pm.step(error)
pm.stop(id)
assert(cleaned==1 and pm.timeout(5)==5)
local p=pm.start("Tasks")
assert(p.id>id)
pm.shutdown()
assert(p.state=="Exited")
local cancelled
local task=pm.spawn("background",function() coroutine.yield(5) end,function(reason) cancelled=reason end)
computer.freeMemory=function() return 400000 end
computer.totalMemory=function() return 500000 end
computer.energy=computer.freeMemory
computer.maxEnergy=computer.totalMemory
local monitor=load_module("/system/monitor.lua")("Tasks",{processes=pm,apps={},invalidate=function() end},{})
monitor.key(0,211)
assert(cancelled and pm.timeout(10)==10)
print("process OK")

local function disk(address)
    local data={["/"]=true}
    local fs={address=address,data=data,scans=0}
    function fs.exists(path) return data[path]~=nil end
    function fs.isDirectory(path) return data[path]==true end
    function fs.makeDirectory(path) data[path]=true return true end
    function fs.size(path) return data[path]==true and 0 or data[path] and #data[path] end
    function fs.list(path)
        fs.scans=fs.scans+1
        local names={}
        for file in pairs(data) do
            if file:match("^(.*)/")== (path=="/" and "" or path) and file~="/" then
                names[#names+1]=file:match("([^/]+)$")
            end
        end
        return names
    end
    function fs.open(path,mode)
        if mode:sub(1,1)=="w" then data[path]="" end
        if not data[path] then return nil,"Missing "..path end
        return {file=path,pos=1}
    end
    function fs.read(h,n)
        local s=data[h.file]:sub(h.pos,h.pos+n-1)
        h.pos=h.pos+#s
        if #s>0 then return s end
    end
    function fs.write(h,s)
        if fs.fail=="write" then return nil,"Disk full" end
        data[h.file]=data[h.file]..s
        return true
    end
    function fs.close()
        if fs.fail=="close" then return nil,"Close error" end
    end
    function fs.remove(path) data[path]=nil return true end
    function fs.rename(a,b)
        if fs.fail=="rename" and a:match("hos%-new$") then return false end
        assert(data[a] and not data[b],a)
        data[b],data[a]=data[a],nil
        return true
    end
    function fs.isReadOnly() return false end
    function fs.spaceTotal() return 2000000 end
    function fs.spaceUsed() return 0 end
    return fs
end

local media,target=disk("media"),disk("target")
for path,contents in pairs(sources) do
    media.data[path]=contents
    local dir=path:match("^(.*)/")
    if dir~="" then media.data[dir]=true end
end
local boot="media"
function computer.getBootAddress() return boot end
function computer.setBootAddress(address) boot=address end
function computer.tmpAddress() return "tmp" end
function computer.freeMemory() return 500000 end
computer.totalMemory=computer.freeMemory
computer.energy=computer.freeMemory
computer.maxEnergy=computer.freeMemory
component={proxy=function(address) return address=="media" and media or target end,
    list=function() return function() end end}
unicode={char=function() return '*' end,sub=string.sub,len=string.len}
local partition=load_module("/drivers/partition.lua")
local plan=partition.new("target",2000000)
assert(partition.set(plan,"root","/",1500000))
assert(partition.set(plan,"drv","/drivers",400000))
assert(partition.set(plan,"docs","/docs",8))
local metadata=partition.encode(plan)
local config={disk="target",metadata=metadata,profile="Desktop",language="en",keyboard="us",method="copy"}
local install=load_module("/installer/install.lua")
target.fail="write"
local installed,message=pcall(install.copy,config,function() end)
assert(not installed and message:find("Disk full") and boot=="media" and not target.exists("/.horizon"))
target.fail=nil
assert(install.copy(config,function() end))
print("installer OK")
local filesystem=load_module("/drivers/filesystem.lua")
local drive=assert(filesystem.mount(target,metadata))
assert(drive.write("/docs/a","old"))
for _,failure in ipairs({"write","close","rename"}) do
    target.fail=failure
    assert(not drive.write("/docs/a","new"))
    target.fail=nil
    assert(drive.read("/docs/a")=="old")
end
assert(not drive.write("/docs/a","123456789"))
local proxy=filesystem.proxy(target,metadata)
local h=assert(proxy.open("/docs/a","ab"))
assert(not drive.write("/docs/b","!"))
assert(proxy.write(h,"!"))
assert(proxy.close(h))
assert(drive.read("/docs/a")=="old!")
assert(select(2,proxy.space("/docs"))==4)
local scans=target.scans
assert(select(2,proxy.space("/docs"))==4 and scans==target.scans)
assert(not proxy.remove("/docs"))
h=assert(proxy.open("/docs/a","wb"))
assert(proxy.write(h,"X"))
proxy.abort(h)
assert(drive.read("/docs/a")=="old!")
assert(proxy.rename("/docs/a","/moved"))
assert(select(2,drive.space("/docs"))==0)
assert(proxy.remove("/moved"))
local files=load_module("/desktop/files.lua")
files.save(proxy,"/docs/full","12345678",false)
files.save(proxy,"/docs/full","87654321",true)
assert(drive.read("/docs/full")=="87654321")
print("filesystem OK")

local drawn={}
local function noop() end
displayMock=setmetatable({width=80,height=25,allocateBuffer=function() return true end,
    present=function() return true end,text=function(x,y,s) drawn[s]=true end},{__index=function() return noop end})
target.data["/.horizon/volumes/drv/display.lua"]="return displayMock"
target.data["/.horizon/volumes/root/kernel/crash.lua"]="return {show=function(_,e) error(e) end}"
function computer.pullSignal(t) return coroutine.yield("wait",t) end
local system=coroutine.create(assert(load(target.data["/init.lua"])))
local function send(...)
    local ok,status=coroutine.resume(system,...)
    assert(ok and status=="wait",tostring(status))
end
send()
assert(drawn.H,"desktop failed")
local root="/.horizon/volumes/root/"
target.data[root.."a.lua"]='return load_module("/b.lua")'
target.data[root.."b.lua"]='return load_module("/a.lua")'
local success,reason=pcall(load_module,"/a.lua")
assert(not success and reason:find("Circular dependency"))
target.data[root.."b.lua"]="return {}"
local lazy=modules.lazy("/a.lua")
local value=lazy()
assert(value==lazy() and modules.unload("/a.lua") and modules.unload("/b.lua") and lazy()~=value)
assert(not modules.unload("/drivers/display.lua"))
local function key(code) send("key_down","kb",0,code) end
local function menu(index)
    key(1)
    for i=2,index do key(208) end
    key(28)
end
menu(4)
assert(drawn[" $ "],"shell not reached")
displayMock.allocateBuffer=function() return false end
local desktop=load_module("/desktop/desktop.lua")
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy},"Tasks") end)
send()
assert(drawn["Task Manager"],"Tasks failed")
print("boot, modules, desktop, shell and software rendering OK")

displayMock.allocateBuffer=function() return true end
local function launch(name)
    drawn={}
    system=coroutine.create(function() desktop.run(displayMock,{fs=proxy},name,name=="Lua" and {name="test.lua",data="return 42"} or nil) end)
    send()
    assert(drawn[name],name.." failed")
end
for _,name in ipairs({"About","Settings","Editor","Terminal","Paint","Sheets","Words","Slides","Rally","Physics","Mesh","Cut","Browser","Store","Lua","Finder"}) do
    launch(name)
end
print("app startup OK")
local closed=0
target.data["/.horizon/volumes/drv/internet.lua"]="return internetMock"
internetMock={request=function()
    return {poll=function() return false end,close=function() closed=closed+1 end}
end}
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy},"Browser","https://example.org") end)
send()
assert(closed==0)
send("touch","screen",14,8,0)
assert(closed==1)
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy},"Browser","https://example.org") end)
send()
key(1)
for i=1,3 do key(208) end
local finished,reason=coroutine.resume(system,"key_down","kb",0,28)
assert(finished and coroutine.status(system)=="dead",reason)
assert(closed==2)
print("network cleanup OK")
computer.freeMemory=function() return 1000 end
drawn={}
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy},"Editor") end)
send()
assert(drawn["Insufficient free RAM"] and not drawn.Editor)
print("RAM guard OK")
computer.freeMemory=computer.totalMemory
target.data[root..".horizon-desktop"]="HDE2 1 0 1 1 1 0 1"
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy}) end)
local active,state,delay=coroutine.resume(system)
assert(active and state=="wait" and math.abs(delay-30)<1e-8,tostring(delay))
now=now+30
active,state,delay=coroutine.resume(system)
assert(active and state=="wait" and math.abs(delay-30)<1e-8,tostring(delay))
print("low power idle OK")

-- Count calls to the simulated display, independent of host speed.
target.data[root..".horizon-desktop"]="HDE2 4 0 1 0 0 0 1"
local fills,presents=0,0
displayMock.fill=function() fills=fills+1 end
displayMock.erase=displayMock.fill
displayMock.present=function() presents=presents+1 return true end
local function stats(label)
    print(label,fills,presents)
    fills,presents=0,0
end
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy}) end)
send()
assert(presents==1)
stats("desktop")
key(1)
stats("menu")
key(208)
assert(fills<=3 and presents==1)
stats("select")
key(1)
stats("dismiss")
drawn={}
send("touch","screen",22,25,0)
assert(drawn.Terminal)
assert(fills<40)
stats("open")
send("key_down","kb",97,30)
assert(drawn["/ $ a_"] and fills==1 and presents==1)
stats("typing")
send("touch","screen",24,5,0)
for x=25,34 do
    now=now+0.05
    send("drag","screen",x,5,0)
end
send("drop","screen",34,5,0)
assert(fills<300)
stats("drag")
send("touch","screen",24,5,0)
stats("close")
-- A slow present must not force a repaint for every queued drag signal.
send("touch","screen",22,25,0)
send("touch","screen",24,5,0)
local present=displayMock.present
displayMock.present=function() now=now+0.2 return present() end
presents=0
now=now+1
for x=25,31 do send("drag","screen",x,5,0) end
send("drop","screen",34,5,0)
assert(presents==2)
displayMock.present=present
drawn={}
send("touch","screen",24,5,0)
assert(drawn.Horizon and not drawn["/ $ _"])
stats("burst and close")
target.data[root..".horizon-widgets"]="HW1\n5 50 5\n"
system=coroutine.create(function() desktop.run(displayMock,{fs=proxy}) end)
send()
stats("widgets")
now=now+1
send()
assert(fills==0 and presents==0)
stats("idle")
boot="media"
media.data["/drivers/display.lua"]="return displayMock"
media.data["/kernel/crash.lua"]="return {show=function(_,e) error(e) end}"
function computer.pullSignal(t)
    if t==0 then return end
    return coroutine.yield("wait",t)
end
system=coroutine.create(assert(load(media.data["/init.lua"])))
send()
print("media boot to first wait OK")
