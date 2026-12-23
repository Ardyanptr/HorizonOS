-- User apps receive a small drawing API and input events. They do not receive
-- the desktop, raw components, filesystem handles, or the module loader.
local userapp = {}

function userapp.compile(source,name,output)
    if #source==0 or source:find("%z") or source:byte(1)==27 then
        return nil,"Expected Lua source text"
    end
    local env = {print=output,assert=assert,error=error,pairs=pairs,ipairs=ipairs,
        next=next,type=type,tostring=tostring,tonumber=tonumber,select=select,
        math={abs=math.abs,max=math.max,min=math.min,floor=math.floor,
            ceil=math.ceil,sqrt=math.sqrt,sin=math.sin,cos=math.cos,pi=math.pi},
        string={sub=string.sub,len=string.len,lower=string.lower,upper=string.upper},
        table={insert=table.insert,remove=table.remove,sort=table.sort,concat=table.concat}}
    local chunk,err = load(source,"="..name,"t",env)
    if chunk and setfenv then setfenv(chunk,env) end
    return chunk,err
end

function userapp.start(source,name)
    local chunk = assert(userapp.compile(source,name))
    local app = chunk()
    if type(app)~="table" or type(app.draw)~="function" then
        error("App must return a table with draw(view, theme)",0)
    end
    return app
end

function userapp.draw(app,v,t)
    local theme = {text=t.text,muted=t.muted,accent=t.accent,panel=t.panel,selected=t.selected}
    local function color(c,default)
        if type(c)=="number" and c>=0 and c<=0xFFFFFF then return math.floor(c) end
        return default
    end
    local function coordinate(n,limit)
        return type(n)=="number" and n>=1 and n<=limit and n%1==0
    end
    local active = true
    local view = {w=v.w,h=v.h-1}
    function view.text(x,y,msg,fg,bg)
        if not active or not coordinate(x,v.w) or not coordinate(y,v.h-1) then return end
        v.text(x,y+1,tostring(msg):gsub("%c"," "),color(fg,t.text),color(bg,t.panel))
    end
    function view.fill(x,y,width,height,bg)
        if not active or not coordinate(x,v.w) or not coordinate(y,v.h-1) then return end
        if not coordinate(width,v.w) or not coordinate(height,v.h-1) then return end
        v.fill(x,y+1,width,height,color(bg,t.panel))
    end
    app.draw(view,theme)
    active = false
end
return userapp
