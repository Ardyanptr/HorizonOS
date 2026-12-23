-- Run from the boot volume with nvim -u NONE -l ../tests/desktop.lua
local unpack = table.unpack or unpack
unicode = {sub=string.sub, len=string.len, char=function() return "*" end}
local function noop() end
for _,mode in ipairs({"software","gpu","failed blit"}) do
for _,resolution in ipairs({{40,13},{50,16},{80,25},{160,50}}) do
    local W,H = unpack(resolution)
    local d, now, ticks = nil,0,0
    local files, dirs = {["/readme"]="Welcome"}, {["/"]=true}
    local fs = {}
    function fs.exists(p) return files[p] ~= nil or dirs[p] or false end
    function fs.isDirectory(p) return dirs[p] or false end
    function fs.makeDirectory(p) dirs[p]=true return true end
    function fs.size(p) return #(files[p] or "") end
    function fs.remove(p) files[p]=nil return true end
    function fs.rename(p,q)
        assert(files[p] and not files[q])
        files[q],files[p] = files[p],nil
        return true
    end
    function fs.list(path)
        if not dirs[path] then return nil end
        local items = {}
        local prefix = path == "/" and "/" or path .. "/"
        for _,group in ipairs({files,dirs}) do
            for name in pairs(group) do
                local part = name:sub(#prefix+1)
                if name:sub(1,#prefix)==prefix and part~="" and not part:find("/") then
                    table.insert(items,part .. (group==dirs and "/" or ""))
                end
            end
        end
        return items
    end
    function fs.open(p,mode)
        if mode:sub(1,1)=="w" then files[p]="" end
        if not files[p] then return nil,"missing" end
        return {file=p,offset=1}
    end
    function fs.read(h,n)
        local s=files[h.file]:sub(h.offset,h.offset+n-1)
        h.offset=h.offset+#s
        if #s>0 then return s end
    end
    function fs.write(h,s) files[h.file]=files[h.file]..s return true end
    fs.close=noop
    fs.spaceTotal=function()return 65536 end
    fs.spaceUsed=function()return 1024 end
    local function check(x,y,w,h)
        assert(x>=1 and y>=1 and w>=1 and h>=1 and x+w-1<=W and y+h-1<=H,
            table.concat({x,y,w,h},","))
    end
    local gpu={bind=noop,setResolution=noop,maxResolution=function()return W,H end,
        setBackground=noop,setForeground=noop,fill=check,copy=check,
        set=function(x,y,s) if #s>0 then check(x,y,#s,1) end end}
    local active, allocated, freed, frames = 0,0,0,0
    if mode ~= "software" then
        function gpu.allocateBuffer(w,h)
            assert(w==W and h==H and allocated==freed)
            allocated=allocated+1
            return 7
        end
        function gpu.setActiveBuffer(n)
            local old=active
            active=n
            return old
        end
        function gpu.freeBuffer(n)
            assert(active==0 and n==7)
            freed=freed+1
        end
        function gpu.bitblt(dst,x,y,w,h,src,a,b)
            assert(dst==0 and active==7 and src==active and a==x and b==y)
            check(x,y,w,h)
            frames=frames+1
            return mode=="gpu"
        end
    end
    local urls,closed={},0
    local sample='return {draw=function(v,t) v.text(1,1,"Hello",t.accent) end}'
    local card={}
    function card.request(url)
        urls[#urls+1]=url
        local body=url:find(".lua",1,true) and sample or '<p>Read <a href="/next">next</a></p>'
        return {
            finishConnect=function()return true end,
            response=function()return 200,"OK",{["Content-Type"]={body==sample and "text/plain" or "text/html"}} end,
            read=function()local result=body body=nil return result end,
            close=function()closed=closed+1 end
        }
    end
    component={proxy=function(a)return a=="boot" and fs or a=="internet" and card or gpu end,
        list=function(kind)return function()return kind end end}
    computer={getBootAddress=function()return "boot" end,uptime=function()return now end,
        totalMemory=function()return 2097152 end,freeMemory=function()return 1572864 end}
    function load_module(path)
        local m = dofile("."..path)
        if path=="/desktop/compositor.lua" then
            local paint=m.paint
            m.paint=function(ctx,region) d=ctx paint(ctx,region) end
        end
        return m
    end
    local prefs=load_module("/desktop/preferences.lua")
    files["/.horizon-desktop"]="HDE1 4 1 0 0"
    local old=prefs.read(fs)
    assert(old.wall==4 and old.light and not old.motion and old.network and not old.lowPower)
    files["/.horizon-desktop"]=nil
    local function send(event,x,y,c) coroutine.yield(event,"test",x,y,c) end
    local function click(x,y,button) send("touch",x,y,button or 0) end
    local function key(k,a) send("key_down",a or 0,k) end
    local function typeText(s) for i=1,#s do key(0,s:byte(i)) end end
    local names={"Finder","Terminal","Editor","Settings","Trash","Browser","Store"}
    local function start(i)
        click(3,H)
        assert(d.popup)
        click(d.popup.x+2,d.popup.y+d.popup.pad+i-1)
    end
    local function task(name)
        for _,box in ipairs(d.targets) do
            if box.name==name then click(box.x+1,H) return end
        end
        error("Missing task "..name)
    end
    local function launch(i)
        start(i)
        assert(d.active().name==names[i] and not d.popup,names[i])
    end
    local function menu(i)
        assert(d.popup)
        click(d.popup.x+2,d.popup.y+d.popup.pad+i-1)
    end
    local function session()
        if files["/.horizon-desktop"] then
            assert(d.options.startup and d.options.light and d.options.wall==2 and d.options.lowPower)
            key(1) menu(3)
            typeText("desktop") key(28)
            assert(#d.windows==0)
            key(1) menu(3)
            return
        end
        typeText("startx") key(28)
        assert(d and #d.windows==0)
        launch(1)
        for i=1,5 do coroutine.yield() end
        local w=d.active()
        click(w.x+6,w.y)
        assert(w.w==W)
        click(w.x+6,w.y)
        click(w.x+10,w.y)
        send("drag",11,2) send("drop",11,2)
        assert(w.x==1 and w.y==2)
        click(w.x+4,w.y)
        assert(not d.active())
        task("Finder")
        assert(d.active()==w)
        task("Finder")
        assert(w.hidden)
        task("Finder")
        assert(not w.hidden)
        click(w.x+w.w-9,w.y+1)
        click(w.x+w.w-9,w.y+1)
        key(28)
        assert(d.active().name=="Editor")
        local editor=d.active()
        key(207) typeText("!")
        key(0,19)
        assert(files["/readme"]=="Welcome!")
        click(editor.x+2,editor.y)
        launch(3)
        typeText("Horizon")
        key(0,19)
        typeText("notes") key(28)
        assert(files["/notes"]=="Horizon")
        typeText("!")
        key(203)
        assert(d.active().app.dirty)
        editor=d.active()
        click(editor.x+2,editor.y) key(1)
        assert(d.active()==editor and editor.app.dirty)
        click(editor.x+2,editor.y) key(28)
        launch(1)
        click(w.x+3,w.y+2,1)
        if not d.popup then click(w.x+17,w.y+2,1) end
        menu(7) key(28)
        assert(files["/.Trash/notes"]=="Horizon")
        launch(5)
        key(0,24)
        launch(1) key(0,22)
        assert(files["/notes"]=="Horizon")
        launch(2)
        typeText("pwd") key(28)
        typeText("mkdir demo") key(28)
        assert(dirs["/demo"])
        local utils=load_module("/desktop/files.lua")
        files["/demo/sub"]="copy me"
        utils.transfer(fs,"/demo","/duplicate",false)
        assert(files["/duplicate/sub"]=="copy me")
        assert(not pcall(utils.transfer,fs,"/demo","/demo/infinite",false))
        assert(not pcall(utils.save,fs,"/init.lua","changed",true))
        assert(not pcall(utils.save,fs,"/readme","changed",false))
        assert(files["/readme"]=="Welcome!")
        launch(4)
        local settings=d.active()
        for i=1,5 do click(settings.x+4,settings.y+i+2) end
        assert(d.options.lowPower)
        click(settings.x+16,settings.y+1)
        click(settings.x+4,settings.y+6)
        assert(not d.options.network)
        click(settings.x+4,settings.y+6)
        click(settings.x+4,settings.y+7)
        assert(d.options.network and d.options.software)
        click(settings.x+4,settings.y+7)
        click(settings.x+settings.w-8,settings.y+settings.h-2)
        assert(files["/.horizon-desktop"]=="HDE2 2 1 1 0 1 0 1")
        launch(6)
        send("clipboard","example.org")
        key(28)
        coroutine.yield()
        key(15) key(28)
        coroutine.yield()
        assert(urls[1]=="https://example.org" and urls[2]=="https://example.org/next")
        launch(7)
        local store=d.active()
        click(store.x+2,store.y+1)
        send("clipboard","https://example.org/Test.lua")
        key(28) key(28)
        coroutine.yield()
        assert(files["/home/Apps/Test.lua"]==sample and not store.title)
        key(28) key(28)
        assert(store.title=="Test.lua" and closed==3)
        key(14)
        assert(store.title==nil)
        key(211) key(28)
        assert(files["/.Trash/Test.lua"]==sample)
        files["/demo/test.lua"]='print("hello")'
        d.open("Finder","/demo")
        key(208) key(28)
        assert(d.popup and not d.apps.Lua)
        key(1)
        assert(not d.apps.Lua)
        key(28) key(28)
        assert(d.active().name=="Lua" and d.active().title=="test.lua")
        local result={}
        d.active().app.draw({h=8,text=function(x,y,s) result[y]=s end},d.theme)
        assert(result[2]=="hello")
        local runner=d.active()
        runner.app.open({name="broken.lua",data='error("test error")'})
        runner.app.draw({h=8,text=function(x,y,s) result[y]=s end},d.theme)
        assert(result[1]=="Error" and result[2]:find("test error"))
        runner.app.open({name="interactive.lua",data=[[
            local value=0
            return {draw=function(v) v.text(1,1,value) end,
                touch=function() value=value+1 end,
                key=function() value=value+1 end}
        ]]})
        key(57,32)
        click(runner.x+1,runner.y+2)
        runner.app.draw({w=30,h=8,text=function(x,y,s) result[y]=s end},d.theme)
        assert(result[1]=="Running" and result[2]=="2")
        task("Lua")
        assert(d.active()==w)
        click(w.x+(w.w>=51 and 17 or 3),w.y+3,1)
        menu(2)
        assert(d.active().name=="Editor")
        start(9)
        local sheet=d.active()
        assert(sheet.name=="Sheets")
        send("clipboard","12")
        key(208) send("clipboard","30")
        key(208) send("clipboard","=SUM(A1:A2)")
        local values={}
        local view={w=36,h=9,fill=noop,text=function(x,y,s) values[x..","..y]=s end}
        sheet.app.draw(view,d.theme)
        assert(values["6,5"]=="42")
        key(0,19) typeText("numbers") key(28)
        assert(files["/numbers.csv"]=="12\n30\n=SUM(A1:A2)\n")
        start(10)
        local paint=d.active()
        assert(paint.name=="Paint")
        click(paint.x+8,paint.y+1)
        click(paint.x+2,paint.y+3)
        send("drag",paint.x+8,paint.y+4,0)
        send("drop",paint.x+8,paint.y+4,0)
        assert(paint.app.data[1]:byte(1)==239)
        key(0,26)
        assert(paint.app.data[1]:byte(1)==255)
        key(0,25)
        assert(paint.app.data[1]:byte(1)==239)
        key(1) menu(3)
        assert(d.popup and paint.app.dirty)
        key(1)
        key(0,19) typeText("art") key(28)
        assert(files["/art.ppm"]:match("^P3") and not paint.app.dirty)
        d.open("Paint","/art.ppm")
        assert(paint.app.data[1]:byte(1)==239)
        d.open("Sheets","/numbers.csv")
        sheet.app.draw(view,d.theme)
        assert(values["6,5"]=="42")
        files["/mixed.csv"]='"hello, world","one ""quote""",=C1,=1/0\n2,3,=A2*B2,=AVERAGE(A2:B2)\n'
        d.open("Sheets","/mixed.csv")
        sheet.app.draw({w=46,h=9,fill=noop,text=view.text},d.theme)
        assert(sheet.app.data[1][1]=="hello, world" and sheet.app.data[1][2]=='one "quote"')
        assert(values["26,3"]=="#CYCLE" and values["36,3"]=="#DIV/0")
        assert(values["26,4"]=="6" and values["36,4"]=="2.5")
        sheet.app.save()
        assert(files["/mixed.csv"]:find('"one ""quote"""',1,true))
        files["/bad.csv"]='"not closed'
        files["/bad.ppm"]="P3 100 500 255"
        assert(not pcall(sheet.app.open,"/bad.csv"))
        assert(not pcall(paint.app.open,"/bad.ppm"))
        assert(sheet.app.data[1][1]=="hello, world" and paint.app.data[1]:byte(1)==239)
        key(1) menu(1)
        assert(d.active().name=="About")
        key(1) menu(3)
        typeText("finder") key(28)
        assert(d.active().name=="Finder")
        key(1) menu(3)
        typeText("pwd") key(28)
    end
    local co=coroutine.create(session)
    computer.pullSignal=function(timeout)
        now=now+0.05
        ticks=ticks+1
        assert(ticks<400)
        local ok,e,s,a,b,c=coroutine.resume(co)
        if not ok then error(debug.traceback(co,e)) end
        if coroutine.status(co)=="dead" then error("DONE") end
        return e,s,a,b,c
    end
    local ok,err=pcall(load_module("/system/shell.lua").run)
    assert(not ok and err:find("DONE"),tostring(err))
    co=coroutine.create(session)
    d=nil
    ok,err=pcall(load_module("/system/shell.lua").run)
    assert(not ok and err:find("DONE"),tostring(err))
    assert(active==0 and allocated==freed)
    if mode~="software" then assert(frames>=4 and freed==4) end
    print(W,H,mode,"desktop passed")
end
end
