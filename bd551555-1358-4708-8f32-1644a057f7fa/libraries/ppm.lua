local function rgb(color)
    return string.char(math.floor(color/65536),math.floor(color/256)%256,color%256)
end
local function pixel(row,x)
    local r,g,b=row:byte(3*x-2,3*x)
    return r*65536+g*256+b
end
local function decode(text)
    local canvas={}
    if not text then
        for i=1,16 do canvas[i]=rgb(0xFFFFFF):rep(32) end
        return canvas
    end
    local token=text:gsub("#[^\n]*",""):gmatch("%S+")
    if token()~="P3" then error("Paint opens P3 PPM images",0) end
    local function number(max)
        local n=tonumber(token() or "")
        if not n or n%1~=0 or n<0 or n>max then error("Invalid PPM or larger than 64x48",0) end
        return n
    end
    local width,height,scale=number(64),number(48),number(65535)
    if width*height*scale==0 then error("Invalid PPM header",0) end
    for y=1,height do
        local row={}
        for x=1,width*3 do row[x]=string.char(math.floor(number(scale)*255/scale+0.5)) end
        canvas[y]=table.concat(row)
    end
    if token() then error("Unexpected PPM data",0) end
    return canvas
end
local function encode(canvas)
    local lines={"P3",string.format("%d %d",#canvas[1]/3,#canvas),"255"}
    for _,row in ipairs(canvas) do
        local parts={}
        for i=1,#row do
            parts[#parts+1]=tostring(row:byte(i))
            if #parts==15 or i==#row then
                lines[#lines+1]=table.concat(parts," ")
                parts={}
            end
        end
    end
    return table.concat(lines,"\n").."\n"
end

return {rgb=rgb,pixel=pixel,decode=decode,encode=encode}
