local events = load_module("/kernel/events.lua")
-- A modal prompt owns the input queue until it finishes. No app sees keystrokes.
local lock={}
local path="/.horizon-lock"
local backup=path..".hde-old"
local files=load_module("/desktop/files.lua")
local derive=load_module("/libraries/pbkdf2.lua")
local rounds=1024

function lock.enabled(fs)
    return fs.exists(path) or fs.exists(backup)
end

local function record(fs)
    local value=files.read(fs,fs.exists(path) and path or backup,256)
    local salt,digest=value:match("^HL1 (%x+) (%x+)$")
    assert(salt and #salt==32 and #digest==64,"Invalid lock record")
    return salt,digest
end

local function salt()
    local address=component.list("data")()
    if address then
        local ok,random=pcall(function() return component.proxy(address).random(16) end)
        if ok and random and #random==16 then
            return (random:gsub(".",function(c) return string.format("%02x",c:byte()) end))
        end
    end
    -- Salt only needs to distinguish records on machines without a data card.
    local seed=computer.getBootAddress():sub(1,32)
    return derive(seed,tostring(computer.uptime())..":"..math.random(1,99999999),1):sub(1,32)
end

local function prompt(g,title,cancel,verify)
    local w,h=g.w,g.h
    local width=math.min(w-2,40)
    local left=math.floor((w-width)/2)+1
    local top=math.max(1,math.floor((h-11)/2)+1)
    local input,status="",nil
    local attempts,untilTime=0,0
    local navy,panel,field=0x0A182E,0x172C49,0x0E2038
    local firstPaint=true
    local previousInput,previousStatus
    local function draw()
        local function center(row,text,color,bg)
            text=text:sub(1,width-2)
            g.text(math.floor((w-#text)/2)+1,top+row,text,color,bg or panel)
        end
        if firstPaint then
            g.fill(1,1,w,h,navy)
            g.fill(left,top,width,11,panel)
            g.fill(left,top,width,1,0x2869AD)
            center(0,"HorizonOS",0xFFFFFF,0x2869AD)
            center(2,title,0xFFFFFF)
            center(8,"[ Enter to continue ]",0x87E5CD)
            center(9,cancel and "Esc to cancel" or "Session locked",0xABC2D9)
        end
        g.fill(left,top+6,width,1,panel)
        g.fill(left+2,top+4,width-4,1,field)
        center(4,string.rep("*",math.min(#input,width-6)).."_",0x94DDFF,field)
        center(6,status or "4-64 printable characters",status and 0xFFCB8A or 0xA6BED6)
    end
    local function paint()
        if not firstPaint and input==previousInput and status==previousStatus then return end
        if g.render then
            local region=firstPaint and {x=1,y=1,w=w,h=h} or {x=left,y=top+4,w=width,h=3}
            g.render(region,draw)
        else draw() end
        firstPaint=false
        previousInput,previousStatus=input,status
    end
    while true do
        local wait=math.ceil(untilTime-computer.uptime())
        if wait>0 then
            status="Try again in "..wait.."s"
            paint()
            events.pull(math.max(0,math.min(1,untilTime-computer.uptime())))
            if computer.uptime()>=untilTime then status=nil end
        else
            paint()
            local event,_,char,code=events.pull()
            if event=="touch" and char>=left and char<left+width and code==top+8 then
                event,char,code="key_down",0,28
            end
            if event=="key_down" then
                if cancel and code==1 then return nil end
                if code==14 then input=input:sub(1,-2) status=nil
                elseif code==28 or code==156 then
                    if #input<4 or not input:find("%S") then status="Use 4-64 characters"
                    elseif not verify then return input
                    else
                        status="Checking..."
                        paint()
                        if verify(input) then return true end
                        input,status="","Incorrect passcode"
                        attempts=attempts+1
                        if attempts>=3 then untilTime=computer.uptime()+math.min(30,2^math.min(5,attempts-2)) end
                    end
                elseif char>=32 and char<=126 and #input<64 then
                    input=input..string.char(char)
                    status=nil
                end
            end
        end
    end
end

function lock.unlock(fs,g,cancel)
    local saltValue,expected=record(fs)
    return prompt(g,cancel and "Current passcode" or "Enter passcode",cancel,function(input)
        local actual=derive(input,saltValue,rounds)
        local diff=0
        for i=1,#expected do
            if actual:byte(i)~=expected:byte(i) then diff=diff+1 end
        end
        return diff==0
    end)
end

function lock.configure(fs,g,remove)
    local enabled=lock.enabled(fs)
    if enabled and not lock.unlock(fs,g,true) then return "Cancelled" end
    if fs.exists(backup) and not fs.exists(path) then assert(fs.rename(backup,path)) end
    if remove then
        if not enabled then return "Already off" end
        if fs.exists(backup) then assert(fs.remove(backup)) end
        assert(fs.remove(path))
        return "Passcode removed"
    end
    local first=prompt(g,"New passcode",true)
    if not first then return "Cancelled" end
    local second=prompt(g,"Confirm passcode",true)
    if not second then return "Cancelled" end
    if first~=second then return "Passcodes differ" end
    local value=salt()
    files.save(fs,path,"HL1 "..value.." "..derive(first,value,rounds),enabled)
    return "Passcode saved"
end

function lock.boot(fs,display)
    local g={w=display.width,h=display.height,fill=display.fill}
    function g.text(x,y,s,fg,bg)
        display.background(bg)
        display.text(x,y,s,fg)
    end
    lock.unlock(fs,g,false)
end
return lock
