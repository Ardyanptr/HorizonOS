local columns, rows = 26,256

local function decode(data)
    local grid={}
    if not data or data=="" then return grid end
    data=data:gsub("\r\n","\n"):gsub("\r","\n")
    local i,r,c=1,1,1
    while i<=#data do
        if r>rows or c>columns then error("Sheet limit is 26 columns by 256 rows",0) end
        local value
        if data:sub(i,i)=='"' then
            local start=i+1
            i=start
            while true do
                i=data:find('"',i,true)
                if not i then error("Unclosed CSV quote",0) end
                if data:sub(i+1,i+1)~='"' then break end
                i=i+2
            end
            value=data:sub(start,i-1):gsub('""','"')
            i=i+1
        else
            local stop=data:find("[,\n]",i) or #data+1
            value=data:sub(i,stop-1)
            i=stop
        end
        if value~="" then
            grid[r]=grid[r] or {}
            grid[r][c]=value
        end
        local sep=data:sub(i,i)
        if sep=="," then c=c+1
        elseif sep=="\n" then r,c=r+1,1
        elseif sep~="" then error("Invalid CSV delimiter",0) end
        i=i+1
    end
    return grid
end

local function encode(grid)
    local last,wide=1,1
    for r,line in pairs(grid) do
        for c in pairs(line) do last,wide=math.max(last,r),math.max(wide,c) end
    end
    local result={}
    for r=1,last do
        local line={}
        for c=1,wide do
            local s=grid[r] and grid[r][c] or ""
            if s:find('[,"\n]') then s='"'..s:gsub('"','""')..'"' end
            line[c]=s
        end
        result[r]=table.concat(line,",")
    end
    return table.concat(result,"\n").."\n"
end

local function address(r,c) return string.char(64+c)..r end

-- Parse references and simple arithmetic directly. CSV content never runs as Lua.
local function calculator(grid)
    local cache,visiting={},{}
    local function evaluate(r,c,depth)
        if r<1 or r>rows then return "#REF" end
        local id=(r-1)*columns+c
        if cache[id]~=nil then return cache[id] end
        if visiting[id] or depth>64 then return "#CYCLE" end
        local raw=grid[r] and grid[r][c] or ""
        if raw:sub(1,1)~="=" then return raw end
        visiting[id]=true
        local expr=raw:sub(2):upper():gsub("%s","")
        local function operand(token)
            local col,row=token:match("^([A-Z])(%d+)$")
            if not col then return tonumber(token) or "#VALUE" end
            local v=evaluate(tonumber(row),col:byte()-64,depth+1)
            if type(v)=="string" and v:sub(1,1)=="#" then return v end
            return v=="" and 0 or tonumber(v) or "#VALUE"
        end
        local function calculate()
            local op,a,b,x,y=expr:match("^(%u+)%(([A-Z])(%d+):([A-Z])(%d+)%)$")
            if op then
                a,b,x,y=a:byte()-64,tonumber(b),x:byte()-64,tonumber(y)
                if b<1 or y>rows or y<b or x<a then return "#REF" end
                local sum,count,lo,hi=0,0,math.huge,-math.huge
                for row=b,y do
                    for col=a,x do
                        local v=evaluate(row,col,depth+1)
                        if type(v)=="string" and v:sub(1,1)=="#" then return v end
                        local n=tonumber(v)
                        if n then
                            sum,count=sum+n,count+1
                            lo,hi=math.min(lo,n),math.max(hi,n)
                        end
                    end
                end
                if op=="SUM" then return sum end
                if op=="COUNT" then return count end
                if count==0 then return "#EMPTY" end
                if op=="AVG" or op=="AVERAGE" then return sum/count end
                if op=="MIN" then return lo end
                if op=="MAX" then return hi end
                return "#NAME"
            end
            local l,sign,right=expr:match("^([%w%.]+)([+*/%-])([%w%.]+)$")
            if not sign then return operand(expr) end
            local lhs,rhs=operand(l),operand(right)
            if type(lhs)~="number" then return lhs end
            if type(rhs)~="number" then return rhs end
            if sign=="+" then return lhs+rhs end
            if sign=="-" then return lhs-rhs end
            if sign=="*" then return lhs*rhs end
            return rhs~=0 and lhs/rhs or "#DIV/0"
        end
        cache[id]=calculate()
        visiting[id]=nil
        return cache[id]
    end
    return function(r,c) return evaluate(r,c,0) end
end

return function(d,w,start)
    local app=load_module("/desktop/document.lua")(d,w,".csv",decode,encode)
    local r,c,top,left=1,1,1,1
    local last,calc
    local function raw() return app.data[r] and app.data[r][c] or "" end
    local function set(value)
        if value==raw() then return end
        local grid,line={},{}
        for k,v in pairs(app.data) do grid[k]=v end
        for k,v in pairs(grid[r] or {}) do line[k]=v end
        if value=="" then line[c]=nil else line[c]=value end
        grid[r]=line
        app.change(grid)
    end
    local function edit(initial)
        d.dialog(address(r,c).."   Value or formula",initial or raw(),set,"Apply")
    end
    function app.reset() r,c,top,left=1,1,1,1 end
    function app.draw(v,t)
        if last~=app.data then last=app.data calc=calculator(last) end
        local wide=math.min(columns,math.floor((v.w-5)/10))
        local tall=v.h-3
        left=math.min(c,math.max(left,c-wide+1))
        top=math.min(r,math.max(top,r-tall+1))
        v.text(2,1,address(r,c).."   "..raw():gsub("%c"," "),t.accent,t.panel,v.w-11)
        v.text(v.w-7,1,"[Save]",t.accent)
        for i=0,wide-1 do
            if left+i<=columns then v.text(6+i*10,2,string.char(64+left+i),t.muted) end
        end
        for j=0,math.min(tall-1,rows-top) do
            v.text(1,3+j,string.format("%3d",top+j),t.muted)
            for i=0,math.min(wide-1,columns-left) do
                local x,y=5+i*10,3+j
                local value=calc(top+j,left+i)
                local bg=(top+j==r and left+i==c) and t.selected or (j%2==0 and t.side or t.panel)
                v.fill(x,y,10,1,bg)
                local text=type(value)=="number" and string.format("%.7g",value) or value
                v.text(x+1,y,text:gsub("%c"," "),text:sub(1,1)=="#" and t.close or t.text,bg,9)
            end
        end
        v.text(2,v.h,"Enter edit   Undo  Redo   =SUM(A1:A5)",t.muted)
    end
    function app.touch(x,y)
        if y==1 then
            if x>=w.w-9 then app.save() else edit() end
        elseif y==w.h-2 then
            if x<14 then edit() elseif x<=19 then app.undo() elseif x<=25 then app.redo() end
        elseif x>=5 and y>=3 and y<w.h-2 then
            local a,b=top+y-3,left+math.floor((x-5)/10)
            if a<=rows and b<=columns and x<5+math.floor((w.w-7)/10)*10 then
                if a==r and b==c then edit() else r,c=a,b end
            end
        end
    end
    function app.scroll(delta) r=math.max(1,math.min(rows,r-delta*3)) end
    function app.paste(text) set(text:sub(1,1024)) end
    function app.key(char,code)
        if app.shortcut(char) then return end
        if code==200 then r=math.max(1,r-1)
        elseif code==208 then r=math.min(rows,r+1)
        elseif code==203 then c=math.max(1,c-1)
        elseif code==205 or code==15 then c=math.min(columns,c+1)
        elseif code==28 then edit()
        elseif code==211 then set("")
        elseif char>=32 and char<=126 then edit(string.char(char)) end
    end
    app.open(start or "")
    return app
end
