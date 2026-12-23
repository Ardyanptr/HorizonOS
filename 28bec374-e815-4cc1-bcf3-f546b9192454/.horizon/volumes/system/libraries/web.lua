-- Text-only HTML reader. No resource loading or script evaluation.
local web = {}
local entities = {amp="&",lt="<",gt=">",quot='"',apos="'",nbsp=" ",ndash="-",mdash="-"}
local function decode(s)
    return (s:gsub("&([#%w]+);",function(key)
        local n = tonumber(key:match("^#(%d+)$") or "")
        if not n and key:match("^#[xX]%x+$") then n=tonumber(key:sub(3),16) end
        if n and n >= 32 and n < 127 then return string.char(n) end
        return entities[key]
    end))
end

function web.resolve(base, href)
    href = decode(href):gsub("#.*$","")
    if href == "" then return end
    if href:match("^https?://") then return href end
    if href:match("^[%a][%w+.-]*:") then return end
    local origin = base:match("^https?://[^/?#]+")
    if not origin then return end
    if href:sub(1,2) == "//" then return base:match("^https?:") .. href end
    local path = base:sub(#origin+1):gsub("%?.*$","")
    if href:sub(1,1) == "?" then return origin .. path .. href end
    if href:sub(1,1) ~= "/" then href = (path:match("^.*/") or "/") .. href end
    local location, query = href:match("^([^?]*)(.*)$")
    local parts = {}
    for part in location:gmatch("[^/]+") do
        if part == ".." then
            if #parts > 0 then table.remove(parts) end
        elseif part ~= "." then parts[#parts+1] = part end
    end
    local slash = #parts > 0 and location:sub(-1)=="/" and "/" or ""
    return origin .. "/" .. table.concat(parts,"/") .. slash .. query
end

local blocks = {p=true,div=true,br=true,li=true,article=true,section=true,
    h1=true,h2=true,h3=true,h4=true,header=true,footer=true,tr=true,title=true}
local hidden = {script=true,style=true,svg=true,noscript=true,template=true}

function web.render(data,url,width,html)
    if data:find("%z") then error("Binary content is unsupported",0) end
    local rows, current, link, skip = {}, ""
    local function flush()
        if current ~= "" and #rows < 800 then
            rows[#rows+1] = {text=current,href=link}
            current = ""
        end
    end
    local function append(text)
        if html then text=decode(text) end
        for word in text:gmatch("%S+") do
            if #rows >= 800 then break end
            if #current > 0 and unicode.len(current)+unicode.len(word)+1 > width then flush() end
            local n = unicode.len(word)
            for i=1,n,width do
                if #rows >= 800 then break end
                if i > 1 then flush() end
                current = current .. (current=="" and "" or " ") .. unicode.sub(word,i,i+width-1)
            end
        end
    end
    if not html then
        for text in data:gmatch("[^\r\n]+") do
            append(text)
            flush()
            if #rows >= 800 then break end
        end
    else
        local pos = 1
        while pos <= #data and #rows < 800 do
            local a,b,tag = data:find("<([^>]*)>",pos)
            if not skip then append(data:sub(pos,a and a-1 or -1)) end
            if not a then break end
            local closing, name = tag:lower():match("^%s*(/?)([%w]+)")
            if skip then
                if name==skip and closing=="/" then skip=nil end
            elseif hidden[name] and closing=="" then
                skip=name
            elseif name=="a" then
                flush()
                link=nil
                if closing=="" then
                    local _,last=tag:lower():find("%s+href%s*=%s*")
                    if last then
                        local value=tag:sub(last+1)
                        local href=value:match('^"([^"]*)"') or value:match("^'([^']*)'") or value:match("^%S+")
                        if href and #href<=1024 then link=web.resolve(url,href) end
                    end
                end
            elseif blocks[name] then flush() end
            pos=b+1
        end
        flush()
    end
    if #rows==800 then rows[800]={text="[Display limit reached]"} end
    if #rows==0 then rows[1]={text="No readable text on this page."} end
    return rows
end
return web
