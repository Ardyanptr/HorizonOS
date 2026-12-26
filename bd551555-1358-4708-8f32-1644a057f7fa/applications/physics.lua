return function(d,w)
    local app={playing=true}
    local balls,gravity,bounce={},22,.86
    local colors={0x54E1CB,0xFF9865,0xA592FF,0xFFE47C}
    local held
    local slider={kind="slider",x=33,y=1,w=12,h=1,value=bounce,
        change=function(value) bounce=value end}
    local function add(x,y)
        if #balls>=24 then table.remove(balls,1) end
        balls[#balls+1]={x=x,y=y,u=0,v=0}
        return balls[#balls]
    end
    local function reset()
        balls,held={},nil
        for i=1,5 do add(2+i*2,1+i%3).u=i-3 end
    end
    reset()
    local function step(dt)
        local right,bottom=math.floor((w.w-2)/2)-.5,w.h-4.5
        for i,p in ipairs(balls) do
            if p~=held then
                p.v=p.v+gravity*dt
                p.x,p.y=p.x+p.u*dt,p.y+p.v*dt
            end
            for j=1,i-1 do
                local q=balls[j]
                local dx,dy=p.x-q.x,p.y-q.y
                local dist=math.sqrt(dx*dx+dy*dy)
                if dist<1 then
                    if dist==0 then dx,dy=1,0 else dx,dy=dx/dist,dy/dist end
                    local impulse=math.min(0,(p.u-q.u)*dx+(p.v-q.v)*dy)*(1+bounce)/2
                    local push=(1-dist)/2
                    p.x,p.y,q.x,q.y=p.x+dx*push,p.y+dy*push,q.x-dx*push,q.y-dy*push
                    p.u,p.v,q.u,q.v=p.u-dx*impulse,p.v-dy*impulse,q.u+dx*impulse,q.v+dy*impulse
                end
            end
            if p.x<.5 then p.x,p.u=.5,math.abs(p.u)*bounce
            elseif p.x>right then p.x,p.u=right,-math.abs(p.u)*bounce end
            if p.y<.5 then p.y,p.v=.5,math.abs(p.v)*bounce
            elseif p.y>bottom then p.y,p.v=bottom,-math.abs(p.v)*bounce end
        end
    end
    function app.tick(dt)
        local n=math.ceil(dt*100)
        for i=1,n do step(dt/n) end
    end
    function app.draw(v,t)
        v.fill(1,2,v.w,v.h-2,0x121D31)
        v.ui.strip(v,t,1,"G gravity "..gravity.."   B bounce "..math.floor(bounce*100).."%",t.accent)
        if v.w>=slider.x+slider.w then
            v.ui.slider(v,t,slider.x,slider.y,slider.w,bounce)
        end
        for i,p in ipairs(balls) do
            local x,y=1+2*math.floor(p.x),2+math.floor(p.y)
            if x<v.w and y<v.h then v.fill(x,y,2,1,colors[i%4+1]) end
        end
        v.ui.strip(v,t,v.h,"Drag: toss  R reset  Space: "..(app.playing and "pause" or "run"))
    end
    function app.touch(x,y)
        if w.w-2>=slider.x+slider.w and d.ui.handle(slider,"touch",x,y) then return end
        if y>=2 and y<w.h-2 then held=add(x/2,y-1.5) end
    end
    function app.drag(x,y)
        if slider.pressed then d.ui.handle(slider,"drag",x,y) end
    end
    function app.drop(x,y)
        if slider.pressed then d.ui.handle(slider,"drop",x,y) end
        if held then
            held.u,held.v=x-held.x*2,(y-1.5-held.y)*2
            held=nil
        end
    end
    function app.key(c)
        if c==32 then app.playing=not app.playing
        elseif c==114 then reset()
        elseif c==103 then gravity=gravity==22 and 0 or gravity==0 and -10 or 22
        elseif c==98 then bounce=bounce==.86 and .4 or bounce==.4 and 1 or .86 end
    end
    return app
end
