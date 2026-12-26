return function(d,w,start)
    local function decode(text)
        local objects={}
        for line in (text or "1 0 0 0 4"):gmatch("[^\n]+") do
            local kind,x,y,z,s=line:match("^([12]) (%-?%d+) (%-?%d+) (%-?%d+) (%d+)$")
            assert(kind and #line<30 and tonumber(s)<=20 and #objects<20,"Invalid Mesh scene")
            objects[#objects+1]={tonumber(kind),tonumber(x),tonumber(y),tonumber(z),tonumber(s)}
        end
        return objects
    end
    local function encode(objects)
        local lines={}
        for i,o in ipairs(objects) do lines[i]=table.concat(o," ") end
        return table.concat(lines,"\n")
    end
    local app=load_module("/desktop/document.lua")(d,w,".mesh",decode,encode)
    local yaw,pitch,zoom,index,lastX,lastY
    function app.reset() yaw,pitch,zoom,index=.58,.4,1,1 end
    local function line(v,a,b,color)
        local dx,dy=b[1]-a[1],b[2]-a[2]
        local n=math.max(1,math.ceil(math.max(math.abs(dx),math.abs(dy))))
        for i=0,n do
            local x,y=math.floor(a[1]+dx*i/n+.5),math.floor(a[2]+dy*i/n+.5)
            if x>=1 and x<=v.w and y>1 and y<v.h then v.fill(x,y,1,1,color) end
        end
    end
    function app.draw(v,t)
        index=math.max(1,math.min(index,#app.data))
        v.fill(1,2,v.w,v.h-2,0x141E2A)
        local scale=(v.h-3)*zoom/16
        local function project(x,y,z)
            local u=x*math.cos(yaw)-z*math.sin(yaw)
            local depth=x*math.sin(yaw)+z*math.cos(yaw)
            return {(v.w+1)/2+2*u*scale,(v.h+1)/2+(depth*math.sin(pitch)-y*math.cos(pitch))*scale}
        end
        for i=-12,12,4 do
            line(v,project(i,-4,-12),project(i,-4,12),i==0 and 0x336E67 or 0x283849)
            line(v,project(-12,-4,i),project(12,-4,i),i==0 and 0x854C55 or 0x283849)
        end
        for i,o in ipairs(app.data) do
            local color=i==index and 0xFFB258 or 0x8ABAE4
            local p={}
            for j=0,7 do
                local r=j>=4 and o[1]==2 and 0 or o[5]
                p[j]=project(o[2]+(j%4<2 and r or -r),o[3]+(j<4 and -o[5] or o[5]),
                    o[4]+((j%4==1 or j%4==2) and r or -r))
            end
            for j=0,3 do
                local k=(j+1)%4
                line(v,p[j],p[k],color)
                line(v,p[j+4],p[k+4],color)
                line(v,p[j],p[j+4],color)
            end
        end
        v.ui.strip(v,t,1,"C Cube  P Pyramid  Tab Next  Del",t.accent)
        v.ui.strip(v,t,v.h,"Drag orbit  Arrows Q/E move  +/- size")
    end
    function app.touch(x,y) lastX,lastY=x,y end
    function app.drag(x,y)
        if lastX then yaw,pitch=yaw+(x-lastX)*.06,pitch+(y-lastY)*.12 end
        lastX,lastY=x,y
    end
    function app.scroll(n) zoom=math.max(.25,math.min(3,zoom+n*.15)) end
    function app.key(c,k)
        if app.shortcut(c) then return end
        local data={}
        for i,o in ipairs(app.data) do data[i]={o[1],o[2],o[3],o[4],o[5]} end
        local o=data[index]
        if k==15 then index=index%math.max(1,#data)+1 return
        elseif (c==99 or c==112) and #data<20 then
            index=#data+1
            data[index]={c==99 and 1 or 2,#data%4*4,0,0,3}
        elseif not o then return
        elseif k==211 then table.remove(data,index)
        elseif k==203 or k==205 then o[2]=o[2]+(k==203 and -1 or 1)
        elseif k==200 or k==208 then o[3]=o[3]+(k==208 and -1 or 1)
        elseif c==113 or c==101 then o[4]=o[4]+(c==113 and -1 or 1)
        elseif c==43 or c==45 or c==61 then o[5]=math.max(1,math.min(20,o[5]+(c==45 and -1 or 1)))
        else return end
        app.change(data)
    end
    app.open(start or "")
    return app
end
