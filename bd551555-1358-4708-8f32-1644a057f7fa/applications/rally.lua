return function(d,w)
    local app={}
    local x,y,vx,vy,player,cpu,a,b
    local function serve(dir)
        x,y,vx,vy=.5,.5,dir*.47,.39
        app.playing=false
    end
    local function reset()
        player,cpu,a,b=.5,.5,0,0
        serve(1)
    end
    reset()
    local function clamp(p) return math.max(.15,math.min(.85,p)) end
    function app.tick(dt)
        cpu=clamp(cpu+math.max(-dt*.56,math.min(dt*.56,y-cpu)))
        x,y=x+vx*dt,y+vy*dt
        if y<0 then y,vy=-y,-vy elseif y>1 then y,vy=2-y,-vy end
        if x<0 or x>1 then
            local left=x<0
            local offset=y-(left and player or cpu)
            if math.abs(offset)>.19 then
                if left then b=b+1 else a=a+1 end
                serve(left and 1 or -1)
            else
                x=left and -x or 2-x
                vx=-vx*math.min(1.08,1/math.abs(vx))
                vy=offset*5
            end
        end
    end
    function app.draw(v,t)
        local h=v.h-3
        local function row(p) return 2+math.floor(p*h+.5) end
        v.fill(1,2,v.w,h+1,0x10243A)
        for i=2,v.h-1,2 do v.fill(math.floor(v.w/2),i,1,1,0x32506A) end
        local r=math.floor(h*.15+.5)
        for i,p in ipairs({player,cpu}) do
            local top=math.max(2,row(p)-r)
            v.fill(i==1 and 2 or v.w-1,top,1,math.min(v.h-1,row(p)+r)-top+1,i==1 and 0x49EACB or 0xFF8664)
        end
        v.fill(3+math.floor(x*(v.w-5)+.5),row(y),1,1,0xFFE278)
        v.ui.strip(v,t,1," YOU  "..a.."     FIRST TO 7     "..b.."  CPU",t.accent)
        v.ui.strip(v,t,v.h," "..(a==7 and "Victory! " or b==7 and "CPU wins " or "W/S or drag  ").."Space: "..(app.playing and "pause" or "play"))
    end
    function app.touch(_,py) player=clamp((py-2)/(w.h-5)) end
    app.drag=app.touch
    function app.key(c,k)
        if c==32 then
            if a==7 or b==7 then reset() end
            app.playing=not app.playing
        elseif c==119 or k==200 then player=clamp(player-.12)
        elseif c==115 or k==208 then player=clamp(player+.12) end
    end
    return app
end
