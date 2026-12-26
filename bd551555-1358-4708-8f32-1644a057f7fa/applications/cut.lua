-- Each timeline entry holds a source path and a duration in tenths of a second.
return function(d,w,start)
    local files=load_module("/desktop/files.lua")
    local ppm=load_module("/libraries/ppm.lua")
    local function decode(text)
        local clips={}
        for line in (text or ""):gmatch("[^\r\n]+") do
            local n,path=line:match("^(%d+) (/.+)$")
            assert(path and tonumber(n)>0 and tonumber(n)<=600 and #clips<256,"Invalid Cut project")
            clips[#clips+1]={path=path,n=tonumber(n)}
        end
        return clips
    end
    local function encode(clips)
        local lines={}
        for i,c in ipairs(clips) do lines[i]=c.n.." "..c.path end
        return table.concat(lines,"\n")
    end
    local app=load_module("/desktop/document.lua")(d,w,".cut",decode,encode)
    local bin,offset,index,elapsed,first,source,target={},0,1,0,1
    local budget,cache,used=16,{},0
    local frame,message,pending
    function app.trim() cache,used={},0 end
    local function preview()
        frame,message=nil,nil
        local clip=app.data[index]
        if not clip then return end
        frame=cache[clip.path]
        if frame then return end
        local ok,result=pcall(function()
            return ppm.decode(files.read(d.fs,clip.path,65536))
        end)
        if not ok then message=tostring(result) app.playing=false return end
        frame=result
        local size=#frame*#frame[1]
        if size+used>budget*1024 then app.trim() end
        if size<=budget*1024 and computer.freeMemory()>size+32768 then
            cache[clip.path]=frame
            used=used+size
        end
    end
    local function selectClip(i)
        index=math.max(1,math.min(i,#app.data))
        elapsed=0
        preview()
    end
    function app.reset()
        app.playing,source,target,pending=false,nil,nil,nil
        first=1
        selectClip(1)
    end
    local function import(path)
        local clips={}
        if d.fs.isDirectory(path) then
            local names=assert(d.fs.list(path))
            table.sort(names)
            for _,name in ipairs(names) do
                if name:lower():match("%.ppm$") then
                    clips[#clips+1]={path=files.join(path,name),n=1}
                end
            end
        elseif path:lower():match("%.cut$") then
            clips=decode(files.read(d.fs,path,65536))
        elseif path:lower():match("%.ppm$") and d.fs.exists(path) then
            clips[1]={path=path,n=10}
        end
        assert(#clips>0 and #clips<=256,"Choose a PPM, Cut project or folder of 1-256 PPM frames")
        bin[#bin+1]={name=path:match("[^/]+$") or path,clips=clips}
        offset=math.max(0,#bin-(w.h-7))
        d.invalidate(w)
    end
    local function browse()
        d.dialog("PPM, .cut or frames folder","/",import,"Import")
    end
    local function change(data,i)
        assert(#data<=256,"Timeline limit is 256 frames")
        app.playing=false
        app.change(data)
        selectClip(i)
    end
    local function copy()
        local data={}
        for i,c in ipairs(app.data) do data[i]=c end
        return data
    end
    local function toggle()
        if #app.data>0 then app.playing=not app.playing end
    end
    function app.tick(dt)
        if not app.playing or not app.data[index] then return end
        elapsed=elapsed+dt*10
        local before=index
        while elapsed>=app.data[index].n do
            elapsed=elapsed-app.data[index].n
            index=index%#app.data+1
        end
        if index~=before then preview() end
    end
    local function drawFrame(v,t)
        local width,height=v.w-15,v.h-5
        v.fill(15,2,width+1,height,0x101622)
        if not frame then
            v.text(16,3,message or "Select media, then click V1",t.muted,0x101622)
            return
        end
        local cols=#frame[1]/3
        local scale=math.min(width/(2*cols),height/#frame)
        local nx,ny=math.max(1,math.floor(cols*2*scale)),math.max(1,math.floor(#frame*scale))
        local left=15+math.floor((width-nx)/2)
        for y=0,ny-1 do
            local row=frame[1+math.floor(y*#frame/ny)]
            local x=0
            while x<nx do
                local color=ppm.pixel(row,1+math.floor(x*cols/nx))
                local stop=x+1
                while stop<nx and ppm.pixel(row,1+math.floor(stop*cols/nx))==color do stop=stop+1 end
                v.fill(left+x,2+y+math.floor((height-ny)/2),stop-x,1,color)
                x=stop
            end
        end
    end
    function app.draw(v,t)
        v.ui.strip(v,t,1,"+Import  "..(app.playing and "Stop" or "Play").."  RAM - "..budget.."K +  Save",t.accent)
        v.fill(1,2,14,v.h-5,t.side)
        for i=1,v.h-5 do
            local item=bin[offset+i]
            if item then v.text(1,i+1,item.name,t.text,item==pending and 0x126767 or t.side,13) end
        end
        drawFrame(v,t)
        local c=app.data[index]
        v.text(1,v.h-2,pending and ("V1   Place "..pending.name) or c and string.format("%d/%d  %.1fs  %s",index,#app.data,c.n/10,c.path) or "V1   Drop media here",t.muted)
        local count=math.ceil(v.w/6)
        first=math.max(1,math.min(index,math.max(first,index-count+1)))
        v.fill(1,v.h-1,v.w,1,t.side)
        if not c and not target then v.text(1,v.h-1,"  + Drop PPM or CUT",t.text,t.side) end
        for i=first,first+count-1 do
            local bg=i==target and 0xAC602A or i==index and 0x126767 or 0x394C78
            if app.data[i] or i==target then
                v.text(1+(i-first)*6,v.h-1,string.format(" %3d ",i),0xFFFFFF,bg)
            end
        end
        v.ui.strip(v,t,v.h,"+/- length  Del cut  Arrows seek",t.muted)
    end
    local function slot(x,y)
        if y>=w.h-4 and y<=w.h-2 and x>=1 and x<=w.w-2 then
            return math.min(#app.data+1,first+math.floor((x-1)/6))
        end
    end
    function app.touch(x,y)
        source,target=nil,nil
        if y==1 then
            pending=nil
            if x<=7 then browse()
            elseif x>=10 and x<=13 then toggle()
            elseif x>=19 and x<=27 then
                budget=math.max(1,math.min(512,budget*(x<=21 and .5 or 2)))
                app.trim()
                preview()
            elseif x>=28 then app.save() end
        elseif y>=2 and y<=w.h-5 and x>=1 and x<=14 then
            source=bin[offset+y-1]
            pending=source
            if source then app.playing=false end
        else
            local i=slot(x,y)
            if not i then pending=nil
            elseif pending then
                source=pending
                app.drop(x,y)
            elseif i and app.data[i] then app.playing=false selectClip(i) source=i end
        end
    end
    function app.drag(x,y) if source then target=slot(x,y) end end
    function app.drop(x,y)
        local from,i=source,slot(x,y)
        source,target=nil,nil
        if not from or not i or i==from then return end
        pending=nil
        local data=copy()
        if type(from)=="number" then
            local clip=table.remove(data,from)
            i=math.min(i,#data+1)
            table.insert(data,i,clip)
        else
            for j,c in ipairs(from.clips) do table.insert(data,i+j-1,c) end
        end
        change(data,i)
    end
    function app.scroll(n) offset=math.max(0,math.min(#bin-1,offset-n)) end
    function app.receive(path,x,y)
        import(path)
        pending=bin[#bin]
        source=pending
        app.drop(x,y)
    end
    function app.paste(path) import(path) pending=bin[#bin] end
    function app.key(c,k)
        local clip=app.data[index]
        if c==32 then toggle()
        elseif c==105 then browse()
        elseif app.shortcut(c) then app.playing=false selectClip(index)
        elseif k==203 or k==205 then app.playing=false selectClip(index+(k==203 and -1 or 1))
        elseif clip and k==211 then
            local data=copy()
            table.remove(data,index)
            change(data,index)
        elseif clip and (c==45 or c==43 or c==61) then
            local data=copy()
            data[index]={path=clip.path,n=math.max(1,math.min(600,clip.n+(c==45 and -1 or 1)))}
            change(data,index)
        end
    end
    for _,item in ipairs(app.menus.Edit) do
        local action=item[2]
        item[2]=function() action() app.reset() end
    end
    table.insert(app.menus.File,1,{"Import media",browse})
    app.open(start or "")
    local sample="/home/Movies/Sunset.cut"
    if d.fs.exists(sample) then pcall(import,sample) end
    return app
end
