return function(d,w,start)
    -- Paragraphs keep their style when reflowing at a new window width.
    local function paragraph(text,style,color,source)
        return {text=text,style=style or 1,color=color or 0,font=source and source.font or 0,link=source and source.link}
    end
    local function decode(text)
        if not text then return {paragraph("")} end
        local data={}
        for line in text:gmatch("[^\r\n]+") do
            local style,color,value=line:match("^([1-4])([0-6]) (.*)$")
            local font,link
            if not value then
                style,color,font,link,value=line:match("^([1-4])([0-6])([0-3]) ([^\t]*)\t(.*)$")
            end
            assert(value and #data<512,"Invalid Words document")
            data[#data+1]=paragraph(value,tonumber(style),tonumber(color),{font=tonumber(font),link=link~="" and link or nil})
        end
        assert(#data>0,"Empty Words document")
        return data
    end
    local function encode(data)
        local lines={}
        for i,p in ipairs(data) do lines[i]=p.style..p.color..p.font.." "..(p.link or "").."\t"..p.text end
        return table.concat(lines,"\n")
    end
    local app=load_module("/desktop/document.lua")(d,w,".words",decode,encode)
    local ui=load_module("/desktop/office.lua")(d,w,app)
    local i,pos,top,lines,active,typing
    function app.reset() i,pos,top,typing=1,0,1,false end
    for _,item in ipairs(app.menus.Edit) do
        local action=item[2]
        item[2]=function() typing=false action() end
    end
    local function clamp()
        i=math.min(i,#app.data)
        pos=math.min(pos,#app.data[i].text)
    end
    local function commit(data,merge)
        assert(#data<=512,"Limit is 512 paragraphs")
        app.change(data,merge and typing)
        typing=merge
        clamp()
    end
    local function format(style,color)
        clamp()
        local data=ui.copy(app.data)
        local p=data[i]
        data[i]=paragraph(p.text,style or p.style,color or p.color,p)
        commit(data)
    end
    local styles={"Body","Heading","Bullet","Centered"}
    local menu={}
    for n,name in ipairs(styles) do menu[n]={name,function() format(n) end} end
    local help=ui.help({
        {"References","Refs adds numbered citations. Outline jumps to headings and sources."},
        {"Writing","Click to place the cursor. Enter splits a paragraph. Backspace joins lines."},
        {"Style and color","Style and Ink apply to the current paragraph. Body resets the layout."},
        {"Navigation","Use arrows to move. Home and End jump to paragraph boundaries."}
    })
    function app.draw(v,t)
        clamp()
        lines={}
        local words=0
        for n,p in ipairs(app.data) do
            local rest,offset=p.text,0
            for _ in rest:gmatch("%S+") do words=words+1 end
            repeat
                local part
                part,rest=ui.line(rest,v.w-6)
                local x=p.style==4 and math.floor((v.w-#part)/2)+1 or p.style==3 and 5 or 3
                lines[#lines+1]={n=n,x=x,start=offset,text=part}
                if i==n and offset<=pos then active=#lines end
                offset=offset+#part
            until rest==""
        end
        top=math.max(1,math.min(active,math.max(top,active-v.h+3)))
        v.fill(1,2,v.w,v.h-2,t.panel)
        for j=top,math.min(#lines,top+v.h-3) do
            local line=lines[j]
            local p,y=app.data[line.n],2+j-top
            local fg=ui.ink(p.color,not t.light) or ((p.link or p.style==2) and t.accent or t.text)
            local bg=p.style==2 and t.selected or t.panel
            if p.style==2 then v.fill(1,y,v.w,1,bg) end
            if p.style==3 and line.start==0 then v.text(3,y,"-",fg,bg) end
            local text
            text,fg,bg=ui.typeface(line.text,p.font,fg,bg)
            if p.link then v.text(1,y,"@",t.accent,t.panel) end
            v.text(line.x,y,text,fg,bg)
            if j==active then
                local k=pos-line.start
                v.text(line.x+k,y,k<#line.text and text:sub(k+1,k+1) or " ",bg,fg)
            end
        end
        v.ui.strip(v,t,v.h," "..styles[app.data[i].style].."   "..words.." words   Paragraph "..i,t.muted)
    end
    local function move(row,x)
        local line=lines[math.max(1,math.min(#lines,row))]
        i=line.n
        pos=line.start+math.max(0,math.min(#line.text,x-line.x))
        typing=false
    end
    function app.touch(x,y)
        typing=false
        if y>=2 and y<ui.height() then
            move(top+y-2,x)
            if x==1 and app.data[i].link then ui.follow() end
        end
    end
    function app.scroll(delta) move(active-delta*3,1) end
    local function insert(text,merge)
        local data=ui.copy(app.data)
        local p=data[i]
        local tail=p.text:sub(pos+1)
        local value=p.text:sub(1,pos)..text
        local parts={}
        for part in (value.."\n"):gmatch("(.-)\n") do parts[#parts+1]=part end
        assert(#data+#parts<=513,"Limit is 512 paragraphs")
        for j,part in ipairs(parts) do
            if j==1 then data[i]=paragraph(part,p.style,p.color,p)
            else
                i=i+1
                table.insert(data,i,paragraph(part,p.style==3 and 3 or 1,p.color))
            end
        end
        pos=#data[i].text
        data[i].text=data[i].text..tail
        commit(data,merge)
    end
    function app.paste(text)
        insert(text:gsub("\r\n","\n"):gsub("\r","\n"):gsub("[^ -~\n]",""),false)
    end
    function app.key(c,k)
        clamp()
        local p=app.data[i]
        if app.shortcut(c) then clamp()
        elseif k==28 then return insert("\n",false)
        elseif k==199 then pos=0
        elseif k==207 then pos=#p.text
        elseif k==203 then
            if pos>0 then pos=pos-1 elseif i>1 then i=i-1 pos=#app.data[i].text end
        elseif k==205 then
            if pos<#p.text then pos=pos+1 elseif i<#app.data then i=i+1 pos=0 end
        elseif k==200 or k==208 then
            move(active+(k==200 and -1 or 1),lines[active].x+pos-lines[active].start)
        elseif k==14 or k==211 then
            local data=ui.copy(app.data)
            if k==14 and pos==0 then
                if i==1 then return end
                i=i-1
                p=data[i]
                pos=#p.text
            elseif k==14 then pos=pos-1 end
            if pos==#p.text then
                if not data[i+1] then return end
                data[i]=paragraph(p.text..table.remove(data,i+1).text,p.style,p.color,p)
            else
                data[i]=paragraph(p.text:sub(1,pos)..p.text:sub(pos+2),p.style,p.color,p)
            end
            commit(data)
        elseif c>=32 and c<=126 then return insert(string.char(c),true) end
        typing=false
    end
    local function property(key,value)
        clamp()
        local data=ui.copy(app.data)
        data[i]=ui.copy(data[i])
        data[i][key]=value
        commit(data)
    end
    local link,follow=ui.link(function() return app.data[i].link end,function(url) property("link",url) end)
    ui.follow=follow
    local function cite()
        d.dialog("Source (author, title, year)","",function(source)
            assert(source~="","Enter a source")
            local data=ui.copy(app.data)
            local n=1
            for _,p in ipairs(data) do
                local id=p.text:match("^%[(%d+)%] ")
                if id then n=math.max(n,tonumber(id)+1) end
            end
            local tag="["..n.."]"
            local p=ui.copy(data[i])
            p.text=p.text:sub(1,pos)..tag..p.text:sub(pos+1)
            data[i]=p
            data[#data+1]=paragraph(tag.." "..source)
            commit(data)
            pos=pos+#tag
        end,"Cite")
    end
    local function outline()
        local items={}
        for n,p in ipairs(app.data) do
            if p.style==2 or p.text:match("^%[%d+%] ") then
                items[#items+1]={p.text,function() i,pos,typing=n,0,false d.invalidate(w) end}
            end
        end
        if #items==0 then return d.dialog("Add a heading or citation first.") end
        ui.menu(items)()
    end
    ui.ribbon({
        {"Home",{{"Save",app.save},{"Style",ui.menu(menu)},{"Font",ui.font(function(n) property("font",n) end)},
            {"Color",ui.palette(function(n) format(nil,n) end)},{"Undo",app.undo}}},
        {"Refs",{{"Cite",cite},{"Outline",outline},{"Link",link},{"Open link",follow}}},
        {"Edit",{{"Undo",app.undo},{"Redo",app.redo},{"Help",help}}}
    },0x24529A,help)
    app.open(start or "")
    return app
end
