-- Run with nvim -i NONE -u NONE -l ../tests/internet.lua
local card, now, closed, response = nil,0,0,{}
computer={uptime=function()return now end,freeMemory=function()return 1024*1024 end,
    totalMemory=function()return 2048*1024 end}
unicode={len=string.len,sub=string.sub}
component={list=function(kind)
    assert(kind=="internet")
    return function()return card and "card" end
end,proxy=function()return card end}
function load_module(path)return dofile("."..path)end
local net=load_module("/drivers/internet.lua")
local web=load_module("/libraries/web.lua")
assert(not net.request("example.org"))
card={isHttpEnabled=function()return false end}
assert(not net.request("example.org"))
assert(not net.url("http://example.org/a.lua",true))
assert(not net.url("file:///tmp/file"))
assert(not net.url("javascript:alert(1)"))
assert(not net.url("https://user@example.org"))
assert(net.url("example.org")=="https://example.org")
card.isHttpEnabled=function()return true end
function card.request(url)
    local connected=false
    return {
        finishConnect=function()
            if not connected then connected=true return false end
            return true
        end,
        response=function()return response.code or 200,"test",{["Content-Length"]=response.length} end,
        read=function()return table.remove(response,1) end,
        close=function()closed=closed+1 end
    }
end
local function fetch(options,pattern)
    response=options
    local job=assert(net.request("example.org"))
    local before=closed
    for i=1,10 do
        local done,data,err=job.poll()
        if done then
            assert(closed==before+1)
            if pattern then assert(err and err:match(pattern),err)
            else assert(data=="ab") end
            return
        end
    end
    error("request hung")
end
fetch({"a","","b",length={"2"}})
fetch({code=404},"HTTP 404")
fetch({length="70000"},"Too large")
fetch({"short",length="10"},"Incomplete")
local job=assert(net.request("example.org"))
now=21
local done,data,err=job.poll()
assert(done and not data and err=="Request timed out")
job.close()
assert(closed==5)
local rows=web.render('<style>hidden</style><p>News &amp; More</p><a href="../link">read</a><script>bad()</script>',"https://example.org/path/page",32,true)
assert(#rows==2 and rows[1].text=="News & More" and rows[2].href=="https://example.org/link")
local userapp=load_module("/libraries/userapp.lua")
assert(not userapp.compile("not Lua!","Bad"))
assert(not userapp.compile(string.char(27).."Lua","binary"))
local chunk=assert(userapp.compile("return component or computer or load_module or io or os","Check"))
assert(chunk()==nil)
local sample=assert(io.open("home/Apps/Counter.lua"))
local app=userapp.start(sample:read("*a"),"Counter")
sample:close()
app.key(32)
local counter
userapp.draw(app,{w=48,h=10,text=function(x,y,msg) if y==3 then counter=msg end end},{})
assert(counter=="Counter   1")
print("Internet Card, text browser and Store checks passed")
