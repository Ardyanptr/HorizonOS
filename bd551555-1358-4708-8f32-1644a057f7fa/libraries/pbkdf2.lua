local events = load_module("/kernel/events.lua")
-- PBKDF2-HMAC-SHA256, one 32-byte block. Lua 5.2 uses bit32.
local bits=bit32
if not bits then
    bits=assert(load([[
        return {
            band=function(x,y) return x & y end,
            bxor=function(x,y,z) return x ~ y ~ (z or 0) end,
            rshift=function(x,n) return x >> n end,
            rrotate=function(x,n) return ((x >> n) | (x << (32-n))) & 0xffffffff end
        }
    ]]))()
end
local band,xor,shr,ror=bits.band,bits.bxor,bits.rshift,bits.rrotate
local K={
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
}
local initial={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
local function word(n)
    return string.char(shr(n,24),band(shr(n,16),255),band(shr(n,8),255),band(n,255))
end
local function block(state,data)
    local a,b,c,d,e,f,g,h=table.unpack(state)
    local w={}
    for i=1,16 do
        local x,y,z,t=data:byte(i*4-3,i*4)
        w[i]=((x*256+y)*256+z)*256+t
    end
    for i=1,64 do
        if i>16 then
            local x,y=w[i-15],w[i-2]
            w[i]=(w[i-16]+xor(ror(x,7),ror(x,18),shr(x,3))+w[i-7]+xor(ror(y,17),ror(y,19),shr(y,10)))%4294967296
        end
        local t=h+xor(ror(e,6),ror(e,11),ror(e,25))+xor(g,band(e,xor(f,g)))+K[i]+w[i]
        local u=xor(ror(a,2),ror(a,13),ror(a,22))+xor(band(a,b),band(a,c),band(b,c))
        a,b,c,d,e,f,g,h=(t+u)%4294967296,a,b,c,(d+t)%4294967296,e,f,g
    end
    local out={a,b,c,d,e,f,g,h}
    for i=1,8 do out[i]=(state[i]+out[i])%4294967296 end
    return out
end
local function bytes(state)
    local out={}
    for i=1,8 do out[i]=word(state[i]) end
    return table.concat(out)
end
local function finish(state,msg)
    return block(state,msg.."\128"..string.rep("\0",59-#msg)..word((64+#msg)*8))
end
return function(password,salt,rounds)
    assert(#password<=64 and #salt<=51 and rounds>0)
    local function pad(mask)
        local data={}
        for i=1,64 do data[i]=string.char(xor(password:byte(i) or 0,mask)) end
        return block(initial,table.concat(data))
    end
    local inner,outer=pad(54),pad(92)
    local function hmac(msg) return finish(outer,bytes(finish(inner,msg))) end
    local u=hmac(salt..word(1))
    local result={table.unpack(u)}
    for i=2,rounds do
        u=hmac(bytes(u))
        for j=1,8 do result[j]=xor(result[j],u[j]) end
        if i%32==0 then events.checkpoint() end
    end
    return (bytes(result):gsub(".",function(c) return string.format("%02x",c:byte()) end))
end
