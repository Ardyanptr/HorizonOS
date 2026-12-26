return function(d,w,first)
    local userapp = load_module("/libraries/userapp.lua")
    local app, output, program, offset, state = {},{},nil,0,""
    local function printLine(...)
        local parts = {}
        for i=1,select("#",...) do
            parts[i] = tostring(select(i,...)):sub(1,512)
        end
        local text = table.concat(parts,"  "):sub(1,1024)
        for line in (text .. "\n"):gmatch("(.-)\n") do
            repeat
                output[#output+1] = unicode.sub(line,1,w.w-4):gsub("%c"," ")
                if #output>80 then table.remove(output,1) end
                line = unicode.sub(line,w.w-3)
            until line==""
        end
    end
    local function failed(reason)
        program,state = nil,"Error"
        printLine(reason)
        offset=0
        d.invalidate(w)
    end
    function app.open(file)
        w.title = file.name
        program,output,offset,state = nil,{},0,"Finished"
        local chunk,err = userapp.compile(file.data,file.name,printLine)
        if not chunk then return failed(err) end
        local ok,result = pcall(chunk)
        if not ok then return failed(result) end
        if type(result)=="table" and type(result.draw)=="function" then
            program,state = result,"Running"
        elseif result~=nil then printLine(result) end
    end
    function app.draw(v,t)
        v.ui.strip(v,t,1," "..state,state=="Error" and t.close or t.accent)
        if program then
            local ok,err=pcall(userapp.draw,program,v,t)
            if not ok then failed(err) end
        else
            local start=math.max(1,#output-v.h+2-offset)
            for i=start,math.min(#output,start+v.h-2) do
                v.text(2,i-start+2,output[i],t.text)
            end
        end
    end
    function app.scroll(delta)
        offset=math.max(0,math.min(#output-w.h+3,offset+delta))
    end
    local function invoke(method,...)
        if not program or not program[method] then return end
        local ok,err=pcall(program[method],...)
        if not ok then failed(err) end
    end
    function app.key(char,code)
        if not program and (code==200 or code==208) then
            app.scroll(code==200 and 1 or -1)
        else invoke("key",char,code) end
    end
    function app.touch(x,y,button)
        if y>1 then invoke("touch",x,y-1,button) end
    end
    app.open(first)
    return app
end
