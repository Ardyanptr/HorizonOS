return function(d,w,start)
    local web = load_module("/libraries/web.lua")
    local app, history = {}, {}
    local pan=0
    local index, offset, selected = 0,0,0
    local address, status, editing, loading = "", "Enter a URL above", true, false
    local rows = {{text="Horizon Browser"},{text="Read plain text and HTML."},
        {text="Try example.org",href="https://example.org/"}}

    local function stop()
        d.cancel(w)
        loading, status = false,"Stopped"
        d.invalidate(w)
    end

    local function go(url,position)
        if url == "" then return end
        address,editing,loading,status = url,false,true,"Loading..."
        rows,offset,selected,pan = {},0,0,0
        d.fetch(w,url,false,function(data,err,job)
            loading = false
            if not data then
                status="Request failed"
                rows={{text=err}}
                return
            end
            local mime = job.mime or ""
            local html = mime:find("html",1,true) or (mime=="" and data:match("^%s*<"))
            local ok, content = pcall(web.render,data,job.url,w.w-6,html)
            if not ok then status=tostring(content) return end
            rows, selected, offset = content,0,0
            if position then
                index = position
            else
                while #history>index do table.remove(history) end
                history[#history+1] = job.url
                if #history>20 then table.remove(history,1) end
                index = #history
            end
            if not editing then address=job.url end
            status = #data .. " bytes"
        end)
    end

    local function move(delta)
        if history[index+delta] then go(history[index+delta],index+delta) end
    end
    local function reload() go(history[index] or address,index>0 and index or nil) end
    local function edit() editing=true d.invalidate(w) end
    -- Keep rendered lines instead of retaining a second copy of the page.
    function app.resize() pan=0 end
    local function clamp()
        offset=math.max(0,math.min(offset,#rows-(w.h-4)))
    end

    function app.draw(v,t)
        v.text(2,1,"< > R",t.accent)
        v.fill(8,1,v.w-13,1,t.selected)
        local text=address .. (editing and "_" or "")
        v.text(8,1,editing and text:sub(-(v.w-13)) or text,t.text,t.selected,v.w-13)
        v.ui.button(v,t,v.w-4,1,5,loading and "Stop" or "Go","selected")
        clamp()
        for i=1,v.h-2 do
            local row=rows[i+offset]
            if not row then break end
            local bg=selected==i+offset and t.selected or t.panel
            v.text(2,i+1,(row.href and "> " or "  ") .. (pan==0 and row.text or unicode.sub(row.text,pan+1)),row.href and t.accent or t.text,bg)
        end
        v.text(2,v.h,status,t.muted,t.panel,v.w-11)
        v.text(v.w-9,v.h,(offset+1).."/"..#rows,t.muted)
    end

    function app.scroll(delta) offset=offset-delta*3 clamp() end
    function app.paste(value)
        address=value:gsub("[^ -~]",""):sub(1,1024)
        editing=true
    end
    function app.touch(x,y)
        if y==1 then
            if x<=2 then move(-1)
            elseif x<=4 then move(1)
            elseif x<=6 then reload()
            elseif x>=w.w-6 then
                if loading then stop() else go(address) end
            else edit() end
        elseif y>=2 and y<w.h-2 then
            local row=rows[offset+y-1]
            editing=false
            if row and row.href then go(row.href) end
        end
    end
    function app.key(char,code)
        if not editing and (code==203 or code==205) then
            local longest=0
            for _,row in ipairs(rows) do longest=math.max(longest,unicode.len(row.text)) end
            pan=math.max(0,math.min(longest-w.w+6,pan+(code==203 and -8 or 8)))
        elseif char==12 then editing=true address=""
        elseif code==63 then reload()
        elseif code==28 then
            if editing then go(address)
            elseif rows[selected] and rows[selected].href then go(rows[selected].href) end
        elseif code==15 then
            editing=false
            for i=1,#rows do
                local n=(selected+i-1)%#rows+1
                if rows[n].href then selected=n offset=n-1 clamp() break end
            end
        elseif code==200 or code==208 then
            editing=false
            app.scroll(code==200 and 1 or -1)
        elseif editing then
            if code==14 then address=address:sub(1,-2)
            elseif code==211 then address=""
            elseif char>=32 and char<=126 and #address<1024 then address=address..string.char(char) end
        elseif code==14 then move(-1) end
    end
    app.menus={Go={{"Back",function() move(-1) end},{"Forward",function() move(1) end},
        {"Open address",edit},{"Reload",reload},{"Stop",stop}}}
    app.open = go
    if start and start~="" then go(start) end
    return app
end
