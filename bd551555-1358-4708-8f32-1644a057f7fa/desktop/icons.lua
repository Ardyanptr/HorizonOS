-- Each byte encodes a column of six pixels, top bit first.
local art={
    Finder="3f2929291f", Folder="3f3929291f", File="3f2121390f",
    Drive="1e29292d1e", Trash="103d353d10", Terminal="2214080101",
    Editor="03060c1830", Settings="0c1e331e0c", Browser="1e2d3f2d1e",
    Store="0f1929390f", Tasks="071c030f38", Paint="1c2a352a18",
    Sheets="3f2b3f2b3f", Words="3e0106013e", Slides="3c2437243c",
    Rally="0e1d140d0e", Physics="12253e2512", Mesh="1e253f251e",
    Cut="33120c1221", About="0001170100", Lua="1e21312b1e"
}
local tint={Terminal="mint",Sheets="mint",Physics="mint",Editor="gold",Paint="gold",
    Folder="gold",Store="mint",Rally="gold",Slides="gold",Trash="muted"}
local cache={}
local icons={}
function icons.color(name,t) return t[tint[name] or "accent"] end
function icons.get(name)
    if not art[name] then name="File" end
    if cache[name] then return cache[name] end
    local rows={}
    local pixels={" ",unicode.char(9604),unicode.char(9600),unicode.char(9608)}
    for y=1,3 do
        local line=""
        for col in art[name]:gmatch("..") do
            line=line..pixels[1+math.floor(tonumber(col,16)/4^(3-y))%4]
        end
        rows[y]=line
    end
    cache[name]=rows
    return rows
end
function icons.trim() cache={} end
return icons
