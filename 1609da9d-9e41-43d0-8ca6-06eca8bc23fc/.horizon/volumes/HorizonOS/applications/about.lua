return function(d,w)
    return {draw=function(v,t)
        v.text(3,2,"HorizonOS  0.1.0",t.accent)
        v.text(3,3,"Horizon Desktop Environment",t.text)
        v.text(3,5,d.g.w .. " x " .. d.g.h .. "    " .. math.floor(computer.totalMemory()/1024) .. " KiB RAM",t.muted)
        v.text(3,6,"Esc opens the Horizon menu",t.muted)
    end}
end
