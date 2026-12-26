return function(d,w,start)
    local function blank()
        return {title="",body="",theme=1,layout=1}
    end
    local function decode(text)
        if not text then return {blank()} end
        local deck={}
        for line in text:gmatch("[^\r\n]+") do
            local theme,layout,title,body=line:match("^([1-6])([1-3]) ([^\t]*)\t(.*)$")
            local ink,font,link
            if not title then
                theme,layout,ink,font,link,title,body=line:match("^([1-6])([1-3])([0-6])([0-3]) ([^\t]*)\t([^\t]*)\t(.*)$")
            end
            assert(title and #deck<128,"Invalid slide deck")
            deck[#deck+1]={theme=tonumber(theme),layout=tonumber(layout),title=title,body=body,ink=tonumber(ink),font=tonumber(font),link=link~="" and link or nil}
        end
        assert(#deck>0,"Empty slide deck")
        return deck
    end
    local function encode(deck)
        local lines={}
        for i,s in ipairs(deck) do lines[i]=s.theme..s.layout..(s.ink or 0)..(s.font or 0).." "..(s.link or "").."\t"..s.title.."\t"..s.body end
        return table.concat(lines,"\n")
    end
    local app=load_module("/desktop/document.lua")(d,w,".slides",decode,encode)
    local ui=load_module("/desktop/office.lua")(d,w,app)
    local index,show
    function app.reset() index,show=1,false end
    local function go(n)
        index=math.max(1,math.min(n,#app.data))
        d.invalidate(w)
    end
    local function change(key,value)
        local deck=ui.copy(app.data)
        deck[index]=ui.copy(deck[index])
        deck[index][key]=value
        app.change(deck)
    end
    local function edit(key)
        d.dialog(key=="title" and "Slide title" or "Body   | separates lines",app.data[index][key],
            function(text) change(key,text) end,"Apply")
    end
    local function add(duplicate)
        local deck=ui.copy(app.data)
        assert(#deck<128,"Limit is 128 slides")
        local s=duplicate and ui.copy(deck[index]) or blank()
        s.theme=deck[index].theme
        table.insert(deck,index+1,s)
        index=index+1
        app.change(deck)
    end
    local function remove()
        local deck=ui.copy(app.data)
        table.remove(deck,index)
        if #deck==0 then deck[1]=blank() end
        app.change(deck)
        go(index)
    end
    local function move(delta)
        local deck=ui.copy(app.data)
        local n=index+delta
        if not deck[n] then return end
        deck[n],deck[index]=deck[index],deck[n]
        app.change(deck)
        go(n)
    end
    local slide=ui.menu({
        {"New slide",function() add(false) end},{"Duplicate",function() add(true) end},
        {"Move earlier",function() move(-1) end},{"Move later",function() move(1) end},
        {"Delete slide",remove}
    })
    local layout=ui.menu({
        {"Title and text",function() change("layout",1) end},
        {"Bullet list",function() change("layout",2) end},
        {"Centered",function() change("layout",3) end}
    })
    local function present() show=not show d.invalidate(w) end
    local help=ui.help({
        {"Writing","Click the title or body. Separate points with | and choose Layout for bullets."},
        {"Slides","Slide adds, copies, moves or deletes. Use the arrow keys to navigate."},
        {"Present","Show hides controls. Click to advance. Press Enter to exit. Zoom for a larger view."}
    })
    function app.draw(v,t)
        index=math.min(index,#app.data)
        local s=app.data[index]
        local color=ui.colors[s.theme]
        local centered=s.layout==3
        local bg=centered and color or 0xF6F8FC
        local fg=ui.ink(s.ink,centered) or (centered and 0xFFFFFF or 0x243449)
        if fg==bg then fg=0xFFFFFF end
        local y=show and 1 or 2
        local bottom=show and v.h or v.h-1
        v.fill(1,y,v.w,bottom-y+1,bg)
        v.fill(1,y,v.w,3,color)
        local title=s.title
        if title=="" and not show then title="+ Add title" end
        local function align(text)
            return centered and math.max(2,math.floor((v.w-#text)/2)+1) or 3
        end
        v.text(align(title),y+1,title,0xFFFFFF,color,v.w-3)
        local body=s.body
        if body=="" and not show then body="+ Add text (use | for lines)" end
        local row=y+4
        for point in (body.."|"):gmatch("(.-)|") do
            if s.layout==2 and row<=bottom then v.text(2,row,"-",color,bg) end
            repeat
                if row>bottom then
                    v.text(v.w-3,bottom,"...",fg,bg)
                    break
                end
                local part
                part,point=ui.line(point,v.w-6)
                v.text(s.layout==2 and 4 or align(part),row,ui.typeface(part,s.font,fg,bg))
                row=row+1
            until point==""
        end
        if s.link then v.text(v.w-7,y,"@ Link",0xFFFFFF,color) end
        if not show then
            v.ui.strip(v,t,v.h," < Prev   Next >   "..index.." / "..#app.data,t.accent)
        end
    end
    local function nextSlide()
        if show and index==#app.data then present() else go(index+1) end
    end
    function app.touch(x,y)
        if app.data[index].link and y==(show and 1 or 2) and x>=w.w-9 then return ui.follow() end
        if show then nextSlide()
        elseif y==ui.height() then
            if x<=8 then go(index-1) elseif x<=16 then nextSlide() end
        elseif y>=2 and y<ui.height() then edit(y<=4 and "title" or "body") end
    end
    function app.scroll(delta) go(index-delta) end
    function app.key(c,k)
        if k==63 or (show and k==28) then present()
        elseif k==203 or k==200 then go(index-1)
        elseif k==205 or k==208 or c==32 then nextSlide()
        elseif not show then
            if app.shortcut(c) then go(index)
            elseif k==28 then edit("body")
            elseif k==211 then remove() end
        end
    end
    ui.presenting=function() return show end
    local link
    link,ui.follow=ui.link(function() return app.data[index].link end,function(url) change("link",url) end)
    ui.ribbon({
        {"Home",{{"Save",app.save},{"Slide",slide},{"Layout",layout},{"Theme",ui.palette(function(n) change("theme",math.max(1,n)) end)},{"Show",present}}},
        {"Insert",{{"Title",function() edit("title") end},{"Body",function() edit("body") end},{"Link",link},{"New",function() add(false) end}}},
        {"Text",{{"Font",ui.font(function(n) change("font",n) end)},{"Color",ui.palette(function(n) change("ink",n) end)},{"Undo",app.undo},{"Redo",app.redo}}}
    },0xA54232,help)
    app.open(start or "")
    return app
end
