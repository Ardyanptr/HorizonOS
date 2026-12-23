-- From the boot volume, run nvim -i NONE -u NONE -l ../tests/install.lua
-- Only the source tree is read from the host. Both simulated disks live in RAM.
local unpack = table.unpack or unpack
if _VERSION=="Lua 5.1" then load=loadstring end
unicode = {len=vim.fn.strchars,sub=string.sub,char=vim.fn.nr2char}

local function disk(address)
    local fs={address=address,files={},dirs={["/"]=true},capacity=1024*1024,handles=0}
    function fs.exists(path) return fs.files[path]~=nil or fs.dirs[path] or false end
    function fs.isDirectory(path) return fs.dirs[path] or false end
    function fs.size(p)return fs.files[p] and #fs.files[p] or 0 end
    function fs.spaceTotal()return fs.capacity end
    function fs.spaceUsed()
        local sum=0
        for _,data in pairs(fs.files) do sum=sum+#data end
        return sum
    end
    function fs.getLabel()return address end
    function fs.isReadOnly()return address=="floppy" end
    function fs.list(path)
        if not fs.isDirectory(path) then return nil,"missing "..path end
        local prefix=path=="/" and path or path.."/"
        local result={}
        for _,map in ipairs({fs.dirs,fs.files}) do
            for file in pairs(map) do
                local name=file:sub(#prefix+1)
                if file:sub(1,#prefix)==prefix and name~="" and not name:find("/") then
                    table.insert(result,name..(map==fs.dirs and "/" or ""))
                end
            end
        end
        return result
    end
    local function parent(path)
        local p=path:match("^(.*)/")
        return p=="" and "/" or p
    end
    function fs.makeDirectory(path)
        assert(fs.dirs[parent(path)],path)
        fs.dirs[path]=true
        return true
    end
    function fs.open(path,mode)
        if mode:sub(1,1)=="w" then
            assert(not fs.isReadOnly() and fs.dirs[parent(path)],path)
            fs.files[path]=""
        end
        if not fs.files[path] then return nil,"missing "..path end
        fs.handles=fs.handles+1
        return {path=path,i=1}
    end
    function fs.read(h,n)
        local data=fs.files[h.path]:sub(h.i,h.i+math.min(n,fs.block or 4096)-1)
        h.i=h.i+#data
        if #data>0 then return data end
    end
    function fs.write(h,data)
        if fs.failure=="write" then return nil,"out of space" end
        if fs.failure=="corrupt" then data="!"..data:sub(2) end
        if fs.failure=="short" then data=data:sub(2) end
        fs.files[h.path]=fs.files[h.path]..data
        return true
    end
    function fs.close(h)assert(not h.closed) h.closed=true fs.handles=fs.handles-1 end
    function fs.rename(src,dst)
        assert(not fs.exists(dst))
        fs.files[dst],fs.files[src]=assert(fs.files[src]),nil
        return true
    end
    function fs.remove(path)
        assert(not fs.dirs[path] or #fs.list(path)==0)
        fs.dirs[path],fs.files[path]=nil,nil
        return true
    end
    return fs
end

local source=disk("floppy")
local function import(dir)
    for _,name in ipairs(vim.fn.readdir("."..dir)) do
        local path=dir.."/"..name
        if vim.fn.isdirectory("."..path)==1 then
            source.dirs[path]=true
            import(path)
        else
            local f=assert(io.open("."..path,"rb"))
            source.files[path]=f:read("*a")
            f:close()
            if path:match("%.lua$") then assert(load(source.files[path],path)) end
        end
    end
end
import("")
source.dirs["/home"]=true
source.dirs["/home/empty"]=true
source.files["/home/hello world"]="hi"..string.char(0)..string.rep("x",8189)
source.files["/home/blank"]=""
local current,target,offline,deny,now,events,output
local noop=function()end
local gpu={bind=noop,setResolution=noop,maxResolution=function()return 80,25 end,
    getResolution=function()return 80,25 end,setBackground=noop,setForeground=noop,
    copy=noop,fill=noop,get=function()return " ",1,2 end,
    set=function(x,y,s)output[s:match("^%s*(.-)%s*$")]=true end}
component={}
function component.proxy(a)
    if a=="gpu" then return gpu end
    if a=="hdd" then return target end
    assert(a=="floppy" and not offline,"Floppy accessed after reboot")
    return source
end
function component.list(kind)
    local all={gpu="gpu",screen="screen",hdd="filesystem"}
    if not offline then all.floppy="filesystem" end
    local matches={}
    for k,v in pairs(all) do if not kind or v==kind then matches[k]=v end end
    local k
    return function()k=next(matches,k) if k then return k,matches[k] end end
end
computer={getBootAddress=function()return current end,tmpAddress=function()return "tmp" end,
    setBootAddress=function(a)if not deny then current=a end end,
    totalMemory=function()return 2097152 end,freeMemory=function()return 1048576 end,
    uptime=function()return now end,
    shutdown=function(reboot)assert(reboot) coroutine.yield("restart") end}
function computer.pullSignal(t)
    if t and t<0.9 then now=now+t return end
    if #events==0 then return coroutine.yield("idle") end
    now=now+1
    return "key_down","keyboard",0,table.remove(events,1)
end
local function reset()
    current,target,offline,deny,now,events,output="floppy",disk("hdd"),false,false,0,{},{}
    target.files["/keep"]="preserved"
    target.block=383
    load_module=function(path)return dofile("."..path)end
end
local function boot(expected)
    local fs=component.proxy(current)
    local thread=coroutine.create(assert(load(fs.files["/init.lua"],"init.lua")))
    local ok,state=coroutine.resume(thread)
    if not ok or state~=expected or output["HorizonOS   /   System failure"] then
        for text in pairs(output) do print(text) end
        error(tostring(state))
    end
end

reset()
local partition=load_module("/drivers/partition.lua")
local engine=load_module("/installer/install.lua")
local plan=assert(partition.new("hdd",800000))
assert(partition.set(plan,"main","/",600000))
assert(partition.set(plan,"code","/drivers",100000))
assert(partition.set(plan,"users","/home",10000))
assert(partition.set(plan,"nested","/var/log",5000))
local config={disk="hdd",profile="Minimal",metadata=partition.encode(plan),
    method="Manual",language="English",keyboard="US"}
for _,mode in ipairs({"write","short","corrupt","deny","conflict","space","quota","boot","missing","syntax"}) do
    reset()
    target.failure=mode
    deny=mode=="deny"
    if mode=="conflict" then target.files["/init.lua"]="keep" end
    if mode=="space" then target.capacity=100 end
    if mode=="quota" then config.metadata=config.metadata:gsub("main / 600000","main / 100") end
    if mode=="boot" then config.disk="floppy" end
    local saved=source.files["/system/shell.lua"]
    if mode=="missing" then source.files["/system/shell.lua"]=nil end
    if mode=="syntax" then source.files["/system/shell.lua"]="this is invalid Lua" end
    local ok,err=pcall(engine.copy,config,noop)
    assert(not ok,mode)
    assert(current=="floppy" and not target.exists("/.horizon"),mode)
    assert(target.files["/keep"]=="preserved" and source.handles==0 and target.handles==0,mode)
    if mode=="conflict" then assert(target.files["/init.lua"]=="keep") end
    source.files["/system/shell.lua"]=saved
    config.disk="hdd"
    config.metadata=partition.encode(plan)
    print(mode,"rejected",err)
end
reset()
assert(engine.copy(config,noop))
assert(current=="hdd" and target.files["/.horizon/partitions"]==config.metadata)
assert(source.handles==0 and target.handles==0)
offline=true
boot("idle")
assert(output["HorizonOS - type help for commands."])
local mounted=assert(load_module("/drivers/filesystem.lua").proxy(target,config.metadata))
assert(mounted.isDirectory("/var") and mounted.isDirectory("/var/log"))
assert(mounted.isDirectory("/home/empty") and mounted.size("/home/blank")==0)
assert(not mounted.remove("/home") and not mounted.remove("/var"))
for path,data in pairs(source.files) do
    local _,file=partition.resolve(plan,path)
    if path~="/.horizon-desktop" then assert(target.files[file]==data,path) end
end
local limit,used=mounted.space("/home")
local handle=assert(mounted.open("/home/new","wb"))
assert(mounted.write(handle,string.rep("y",limit-used)))
assert(not mounted.write(handle,"z"))
mounted.close(handle)
assert(not mounted.rename("/drivers/display.lua","/home/display.lua"))
print("Manual HDD boot, mounted files and quotas passed")
reset()
events={28,28,28,208,28,28,28,28}
boot("restart")
assert(current=="hdd" and target.files["/keep"]=="preserved")
assert(output["Install"] and output["/init.lua -> hdd"] and output["Verified. Restarting from HDD..."])
offline=true
output={}
boot("idle")
assert(output.Finder and output.Start and not output.Install)
print("Installer boot, Easy install and standalone desktop boot passed")

