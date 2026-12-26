-- Store RGB rows as immutable byte strings so undo steps can share unchanged rows.
local palette={0xFFFFFF,0x151923,0x64748B,0xEF4444,0xFB923C,0xFACC15,
    0x22C55E,0x2DD4BF,0x38BDF8,0x2563EB,0xA855F7,0xEC4899}

local ppm=load_module("/libraries/ppm.lua")
local rgb,pixel,decode,encode=ppm.rgb,ppm.pixel,ppm.decode,ppm.encode

return function(d,w,start)
    local app=load_module("/desktop/document.lua")(d,w,".ppm",decode,encode)
    local width,height,left,top,scale,brush,lastX,lastY,changedStroke
    function app.reset()
        width,height=math.floor(#app.data[1]/3),#app.data
        left,top,brush,lastX,lastY=1,1,2,nil,nil
    end

    local function bounds()
        scale=width*2<=w.w-4 and 2 or 1
        local cols=math.min(width,math.floor((w.w-4)/scale))
        local rows=math.min(height,w.h-5)
        left=math.max(1,math.min(left,width-cols+1))
        top=math.max(1,math.min(top,height-rows+1))
        return cols,rows
    end
    function app.draw(v,t)
        local cols,rows=bounds()
        for i,color in ipairs(palette) do
            v.fill(i*2,1,2,1,color)
            if i==brush then v.text(i*2,1,"<>",i==2 and t.text or 0x10151D,color) end
        end
        v.ui.button(v,t,v.w-7,1,7,"Save","selected")
        for i=0,rows-1 do
            local row=app.data[top+i]
            local x=left
            while x<left+cols do
                local color=pixel(row,x)
                local stop=x+1
                while stop<left+cols and pixel(row,stop)==color do stop=stop+1 end
                v.fill(2+(x-left)*scale,3+i,(stop-x)*scale,1,color)
                x=stop
            end
        end
        v.text(2,v.h,"Undo  Redo  Clear   "..width.."x"..height.."  "..left..","..top,t.muted)
    end
    local function stroke(a,b,button,dragging)
        local cols,rows=bounds()
        if a<2 or a>=2+cols*scale or b<3 or b>=3+rows then return end
        local x,y=left+math.floor((a-2)/scale),top+b-3
        local x0,y0=lastX or x,lastY or y
        local steps=math.max(1,math.abs(x-x0),math.abs(y-y0))
        local color=rgb(palette[button==1 and 1 or brush])
        local data={}
        for i,row in ipairs(app.data) do data[i]=row end
        local changed=false
        for i=0,steps do
            local px=math.floor(x0+(x-x0)*i/steps+0.5)
            local py=math.floor(y0+(y-y0)*i/steps+0.5)
            local row=data[py]
            local j=3*(px-1)
            if row:sub(j+1,j+3)~=color then
                data[py]=row:sub(1,j)..color..row:sub(j+4)
                changed=true
            end
        end
        if changed then
            app.change(data,dragging and changedStroke)
            changedStroke=true
        end
        lastX,lastY=x,y
    end
    function app.touch(x,y,button)
        lastX,lastY,changedStroke=nil,nil,false
        if y==1 then
            if x>=w.w-9 then app.save()
            elseif palette[math.floor(x/2)] then brush=math.floor(x/2) end
        elseif y==w.h-2 then
            if x<=6 then app.undo()
            elseif x<=12 then app.redo()
            elseif x<=18 then
                local blank={}
                for i=1,height do blank[i]=rgb(palette[1]):rep(width) end
                app.change(blank)
            end
        else stroke(x,y,button,false) end
    end
    function app.drag(x,y,button)
        if lastX then stroke(x,y,button,true) end
    end
    function app.scroll(delta) top=top-delta*2 bounds() end
    function app.key(char,code)
        if app.shortcut(char) then return end
        if code==200 then top=top-1
        elseif code==208 then top=top+1
        elseif code==203 then left=left-1
        elseif code==205 then left=left+1 end
        bounds()
    end
    app.open(start or "")
    return app
end

