return function(d,w)
    return {draw=function(v,t)
        v.text(3,2,"HorizonOS  0.1.0",t.accent)
        v.text(3,3,"Horizon Desktop Environment  2.0",t.text)
        v.text(3,5,d.g.w .. " x " .. d.g.h .. "    " .. math.floor(computer.totalMemory()/1024) .. " KiB RAM",t.muted)
        v.text(3,6,"Esc  Menu    Alt+Tab  Switch",t.muted)
    end}
end
