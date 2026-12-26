local columns, rows = 26,256

local function csv(data)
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

local function encodeCSV(grid)
    local last,wide=1,1
    for r,line in pairs(grid) do
        if r>0 then
            for c in pairs(line) do last,wide=math.max(last,r),math.max(wide,c) end
        end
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
        local function aggregate(expr)
            local op,a,b,x,y=expr:match("^(%u+)%(([A-Z])(%d+):([A-Z])(%d+)%)$")
            if op then
                a,b,x,y=a:byte()-64,tonumber(b),x:byte()-64,tonumber(y)
                if b<1 or y>rows or y<b or x<a then return "#REF" end
                local sum,count,lo,hi,product=0,0,math.huge,-math.huge,1
                for row=b,y do
                    for col=a,x do
                        local v=evaluate(row,col,depth+1)
                        if type(v)=="string" and v:sub(1,1)=="#" then return v end
                        local n=tonumber(v)
                        if n then
                            sum,count=sum+n,count+1
                            product=product*n
                            lo,hi=math.min(lo,n),math.max(hi,n)
                        end
                    end
                end
                if op=="PRODUCT" then return product end
                if op=="SUM" then return sum end
                if op=="COUNT" then return count end
                if count==0 then return "#EMPTY" end
                if op=="AVG" or op=="AVERAGE" then return sum/count end
                if op=="MIN" then return lo end
                if op=="MAX" then return hi end
                return "#NAME"
            end
        end
        local function calculate()
            -- Parse arithmetic without executing workbook content.
            expr=expr:gsub("%$([A-Z])","%1"):gsub("([A-Z])%$(%d)","%1%2")
            local at=1
            local parse
            local precedence={["+"]=1,["-"]=1,["*"]=2,["/"]=2,["^"]=4}
            function parse(minimum,level)
                if level>24 then return "#VALUE" end
                local ch=expr:sub(at,at)
                local value
                if ch=="-" or ch=="+" then
                    at=at+1
                    value=parse(3,level+1)
                    if type(value)=="number" and ch=="-" then value=-value end
                elseif ch=="(" then
                    at=at+1
                    value=parse(1,level+1)
                    if expr:sub(at,at)~=")" then return "#VALUE" end
                    at=at+1
                else
                    local token=expr:match("^%u+%([A-Z]%d+:[A-Z]%d+%)",at)
                    if token then value=aggregate(token)
                    else
                        token=expr:match("^[A-Z]%d+",at) or expr:match("^[%d%.]+",at)
                        if not token then return "#VALUE" end
                        value=operand(token)
                    end
                    at=at+#token
                end
                while type(value)=="number" do
                    local op=expr:sub(at,at)
                    local rank=precedence[op]
                    if not rank or rank<minimum then break end
                    at=at+1
                    local rhs=parse(rank+(op=="^" and 0 or 1),level+1)
                    if type(rhs)~="number" then return rhs end
                    if op=="+" then value=value+rhs
                    elseif op=="-" then value=value-rhs
                    elseif op=="*" then value=value*rhs
                    elseif op=="^" then value=value^rhs
                    elseif rhs==0 then return "#DIV/0"
                    else value=value/rhs end
                end
                return value
            end
            local result=parse(1,1)
            if type(result)=="number" and at<=#expr then return "#VALUE" end
            return result
        end
        cache[id]=calculate()
        visiting[id]=nil
        return cache[id]
    end
    return function(r,c) return evaluate(r,c,0) end
end

return function(d,w,start)
    local function decode(text,name)
        if not name or not name:lower():match("%.sheet$") then return csv(text) end
        local header,body=text:match("^HS1 ([^\n]*)\n(.*)$")
        assert(header,"Invalid workbook")
        local grid=csv(body)
        grid[0]={}
        for token in header:gmatch("%S+") do
            local key,value=token:match("^([iflm]?%d+):(.+)$")
            assert(key,"Invalid cell style")
            if key=="m0" then
                assert(#value<=2048 and #value%2==0 and value:match("^%x+$"),"Invalid macro")
                grid[0].m0=value
            elseif key:sub(1,1)=="l" then grid[0][key]=value
            else grid[0][tonumber(key) or key]=tonumber(value) end
        end
        return grid
    end
    local function encode(grid,name)
        if name:lower():match("%.csv$") then return encodeCSV(grid) end
        local styles={}
        for id,color in pairs(grid[0] or {}) do styles[#styles+1]=id..":"..color end
        return "HS1 "..table.concat(styles," ").."\n"..encodeCSV(grid)
    end
    local app=load_module("/desktop/document.lua")(d,w,".csv",decode,encode)
    local ui=load_module("/desktop/office.lua")(d,w,app)
    function app.extension(path)
        if (path and path:lower():match("%.sheet$")) or next(app.data[0] or {}) then return ".sheet" end
        return ".csv"
    end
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
    local function cell() return (r-1)*columns+c end
    local function style(prefix,value)
        local grid=ui.copy(app.data)
        local styles=ui.copy(grid[0] or {})
        styles[prefix..cell()]=value~=0 and value or nil
        grid[0]=styles
        app.change(grid)
    end
    local link,follow=ui.link(function() return (app.data[0] or {})["l"..cell()] end,function(url) style("l",url) end)
    local fill=ui.palette(function(color)
        local grid=ui.copy(app.data)
        local styles=ui.copy(grid[0] or {})
        styles[(r-1)*columns+c]=color~=0 and color or nil
        grid[0]=styles
        app.change(grid)
    end)
    local formulas={}
    for _,op in ipairs({"SUM","AVERAGE","COUNT","MIN","MAX","PRODUCT"}) do
        formulas[#formulas+1]={op,function()
            local range=address(1,c)..":"..address(math.max(1,r-1),c)
            if r==1 then range="A2:A5" end
            d.dialog(op.." range (example B2:B8)",range,function(value)
                value=value:upper():gsub("%s","")
                assert(value:match("^[A-Z]%d+:[A-Z]%d+$"),"Enter a range like A1:A5")
                set("="..op.."("..value..")")
            end,"Insert")
        end}
    end
    local help=ui.help({
        {"VBA subset","Tools > VBA saves literal Range assignments in .sheet. Run applies them. Undo reverses."},
        {"References","Ref links a cell. Try =($A$1+B2)*2 or =SUM(A1:A5)/5."},
        {"Edit cells","Type to replace. Enter edits. Tab moves right. Delete clears a cell."},
        {"Formulas","Use fx for a range, or type =A1+B1. Keep the result outside its range."},
        {"Cell colors","Fill colors one cell. Save creates a .sheet copy for colored CSV files."},
        {"Errors","#CYCLE means a formula refers to itself. #REF means an invalid range."}
    })
    function app.reset() r,c,top,left=1,1,1,1 end
    function app.draw(v,t)
        if last~=app.data then last=app.data calc=calculator(last) end
        local wide=math.min(columns,math.floor((v.w-5)/10))
        local tall=v.h-4
        left=math.min(c,math.max(left,c-wide+1))
        top=math.min(r,math.max(top,r-tall+1))
        v.text(2,2,address(r,c).."   "..raw():gsub("%c"," "),t.accent,t.panel,v.w-2)
        for i=0,wide-1 do
            if left+i<=columns then v.text(6+i*10,3,string.char(64+left+i),t.muted) end
        end
        for j=0,math.min(tall-1,rows-top) do
            v.text(1,4+j,string.format("%3d",top+j),t.muted)
            for i=0,math.min(wide-1,columns-left) do
                local x,y=5+i*10,4+j
                local value=calc(top+j,left+i)
                local selected=top+j==r and left+i==c
                local id=(top+j-1)*columns+left+i
                local color=app.data[0] and ui.colors[app.data[0][id]]
                local styles=app.data[0] or {}
                local ink=ui.ink(styles["i"..id],color or not t.light)
                local url=styles["l"..id]
                local bg=color or (selected and t.selected or (j%2==0 and t.side or t.panel))
                v.fill(x,y,10,1,bg)
                if selected or url then v.text(x,y,url and "@" or ">",color and 0xFFFFFF or t.text,bg) end
                local text=type(value)=="number" and string.format("%.7g",value) or value
                local fg=ink or (color and 0xFFFFFF or url and t.accent or text:sub(1,1)=="#" and t.close or t.text)
                if fg==bg then fg=0xFFFFFF end
                local label,front,back=ui.typeface(text:gsub("%c"," "),styles["f"..id],fg,bg)
                v.text(x+1,y,label,front,back,9)
            end
        end
        v.ui.strip(v,t,v.h," Enter edit   Tab next   fx formulas",t.muted)
    end
    function app.touch(x,y)
        if y==2 then edit()
        elseif x>=5 and y>=4 and y<ui.height() then
            local a,b=top+y-4,left+math.floor((x-5)/10)
            if a<=rows and b<=columns and x<5+math.floor((w.w-7)/10)*10 then
                if (x-5)%10==0 and (app.data[0] or {})["l"..((a-1)*columns+b)] then
                    r,c=a,b
                    follow()
                elseif a==r and b==c then edit() else r,c=a,b end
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
    local function coords(ref)
        local col,row=ref:upper():match("^([A-Z])(%d+)$")
        assert(col and tonumber(row)>=1 and tonumber(row)<=rows,"Use a cell from A1 to Z256")
        return tonumber(row),col:byte()-64
    end
    local function jump()
        d.dialog("Go to cell","",function(ref) r,c=coords(ref) d.invalidate(w) end,"Go")
    end
    local function reference()
        d.dialog("Reference a cell (example B5)","",function(ref)
            local row,col=coords(ref)
            set("=$"..string.char(64+col).."$"..row)
        end,"Insert")
    end
    local function macroText()
        local hex=(app.data[0] or {}).m0 or ""
        return (hex:gsub("%x%x",function(n) return string.char(tonumber(n,16)) end))
    end
    local function run()
        -- Only literal Range assignments are accepted. Commit all or none.
        local grid=ui.copy(app.data)
        local count=0
        for line in (macroText().." :"):gmatch("(.-)%s+:%s*") do
            local ref,field,value=line:match('^%s*Range%("([A-Za-z]%d+)"%)%.(%a+)%s*=%s*(.-)%s*$')
            assert(ref and (field=="Value" or field=="Formula"),"Use Range assignments separated by space : space")
            local row,col=coords(ref)
            local literal=value:match('^"([^"]*)"$')
            assert(literal or tonumber(value),"Use a quoted string or number")
            value=literal or value
            assert(field~="Formula" or value:sub(1,1)=="=","Formula must start with =")
            local data=ui.copy(grid[row] or {})
            data[col]=value~="" and value or nil
            grid[row]=data
            count=count+1
        end
        assert(count>0,"Enter a Range assignment")
        app.change(grid)
    end
    local function editor()
        d.dialog("VBA subset: Range.Value or .Formula",macroText(),function(value)
            local grid=ui.copy(app.data)
            local styles=ui.copy(grid[0] or {})
            styles.m0=value~="" and value:gsub(".",function(ch) return string.format("%02X",ch:byte()) end) or nil
            grid[0]=styles
            app.change(grid)
        end,"Keep")
    end
    local macroMenu=ui.menu({{"Edit macro",editor},{"Run macro",run},
        {"Syntax",function() d.dialog('Range("A1").Value = 5 : Range("B1").Formula = "=A1+1"') end}})
    ui.ribbon({
        {"Home",{{"Save",app.save},{"Fill",fill},{"Font",ui.font(function(n) style("f",n) end)},
            {"Color",ui.palette(function(n) style("i",n) end)},{"Undo",app.undo}}},
        {"Formulas",{{"fx",ui.menu(formulas)},{"Edit",edit},{"Ref",reference},{"Go to",jump},{"Help",help}}},
        {"Tools",{{"Link",link},{"VBA",macroMenu},{"Redo",app.redo},{"Go to",jump}}}
    },0x116452,help)
    app.open(start or "")
    return app
end
