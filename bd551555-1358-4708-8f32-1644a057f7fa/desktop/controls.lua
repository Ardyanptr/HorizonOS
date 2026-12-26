-- Internal immediate-mode controls. Bounds use the containing view's coordinates.
local ui={}

function ui.container(x,y,width,gap)
    local nextY=y
    return function(height)
        local box={x=x,y=nextY,w=width,h=height or 1}
        nextY=nextY+box.h+(gap or 0)
        return box
    end
end

function ui.label(v,t,x,y,width,text,align,fg,bg)
    local spare=math.max(0,width-unicode.len(text))
    local pad=align=="right" and spare or align=="center" and math.floor(spare/2) or 0
    v.text(x+pad,y,text,fg or t.text,bg or t.panel,width-pad)
end

-- A single text run paints the complete toolbar without a separate fill.
function ui.strip(v,t,y,text,fg)
    local line=text..string.rep(" ",math.max(0,v.w-unicode.len(text)))
    v.text(1,y,line,fg or t.muted,t.side,v.w)
end

function ui.button(v,t,x,y,width,text,state)
    local bg=t.side
    local fg=t.text
    if state=="disabled" then fg=t.muted
    elseif state=="pressed" then fg,bg=t.panel,t.accent
    elseif state=="focused" then fg=t.accent
    elseif state=="selected" then fg,bg=t.accent,t.selected end
    v.fill(x,y,width,1,bg)
    ui.label(v,t,x,y,width,text,"center",fg,bg)
end

function ui.tab(v,t,x,y,width,text,selected)
    ui.button(v,t,x,y,width,text,selected and "selected" or "normal")
end

function ui.input(v,t,x,y,width,value,focused)
    local text=value..(focused and "_" or "")
    local bg=focused and t.selected or t.side
    v.fill(x,y,width,1,bg)
    v.text(x,y,unicode.sub(text,math.max(1,unicode.len(text)-width+1)),t.text,bg,width)
end

function ui.switch(v,t,x,y,on,bg)
    v.text(x,y,on and "[  +]" or "[-  ]",on and t.accent or t.muted,bg)
end

function ui.checkbox(v,t,x,y,checked,bg)
    v.text(x,y,checked and "[x]" or "[ ]",checked and t.accent or t.muted,bg)
end

function ui.dropdown(v,t,x,y,width,value,bg)
    ui.label(v,t,x,y,width-2,value,"right",t.accent,bg)
    v.text(x+width-1,y,"v",t.muted,bg)
end

function ui.slider(v,t,x,y,width,value)
    local index=math.floor(math.max(0,math.min(1,value))*(width-1)+0.5)
    v.fill(x,y,width,1,t.side)
    if index>0 then v.fill(x,y,index,1,t.selected) end
    v.text(x+index,y,"|",t.panel,t.accent)
end

function ui.scrollbar(v,t,x,y,height,first,count,total)
    if count>=total or height<1 then return end
    local thumb=math.max(1,math.floor(height*count/total))
    local top=math.floor((height-thumb)*math.max(0,math.min(1,first/(total-count))))
    v.fill(x,y,1,height,t.side)
    v.fill(x,y+top,1,thumb,t.accent)
end

-- Optional input handling for controls which don't already have an app binding.
function ui.handle(c,event,a,b)
    if c.disabled then return false end
    local key=event=="key_down" and c.focused
    if not key then
        if event~="touch" and event~="drag" and event~="drop" then return false end
        if event=="drop" then local was=c.pressed c.pressed=false return was end
        if a<c.x or a>=c.x+c.w or b<c.y or b>=c.y+c.h then return false end
        if event=="drag" and not c.pressed then return false end
        c.focused,c.pressed=true,true
    end
    local kind=c.kind
    local step=(b==203 or b==200) and -1 or (b==205 or b==208) and 1 or 0
    if kind=="input" then
        if key and b==14 then c.value=unicode.sub(c.value,1,-2)
        elseif key and a>=32 and a<=126 and #c.value<(c.limit or 256) then c.value=c.value..string.char(a) end
    elseif kind=="slider" or kind=="scrollbar" then
        local pos=kind=="slider" and (a-c.x)/math.max(1,c.w-1) or (b-c.y)/math.max(1,c.h-1)
        c.value=math.max(0,math.min(1,key and c.value+step*(c.step or 0.1) or pos))
    elseif event=="drag" or (key and b~=28 and a~=32) then return false
    elseif kind=="switch" or kind=="checkbox" then c.value=not c.value
    elseif kind=="dropdown" then c.value=c.value%#c.items+1
    elseif kind=="tab" then c.selected=true end
    if c.change then c.change(c.value) end
    return true
end

function ui.dialog(d,dismiss,title,value,action,label)
    local g=d.g
    local w, h = math.min(52, g.w-2), 7
    local x, y = math.floor((g.w-w)/2)+1, math.floor((g.h-h)/2)+1
    local p = {x=x,y=y,w=w,h=h}
    function p.draw()
        local t = d.theme
        g.fill(x,y,w,h,t.side)
        g.fill(x,y,w,1,t.selected)
        g.text(x+2,y+1,title,t.text,t.side,w-4)
        if value then
            ui.input(g,t,x+2,y+3,w-4,value,true)
        elseif #title > w-4 then
            g.text(x+2,y+2,title:sub(w-3),t.muted,t.side,w-4)
        end
        if action then g.text(x+2,y+5,"Cancel",t.muted,t.side) end
        ui.button(g,t,x+w-11,y+5,10,label or "OK","selected")
    end
    function p.input(event, a, b)
        if event == "clipboard" and value then
            value = (value .. a:gsub("[^ -~]","")):sub(1,1024)
            return
        end
        if event == "key_down" then
            if b == 1 then dismiss() return end
            if b ~= 28 then
                if value then
                    if b == 211 then value = ""
                    elseif b == 14 then value = value:sub(1,-2)
                    elseif a >= 32 and a <= 126 and #value < 1024 then value = value .. string.char(a) end
                end
                return
            end
        elseif event == "touch" then
            if b ~= y+5 or not g.inside(p,a,b) then return end
            if a < x+w-11 then
                if a <= x+8 then dismiss() end
                return
            end
        else return end
        dismiss()
        if action then action(value) end
    end
    d.popup = p
    d.invalidate(p)
end

return ui
