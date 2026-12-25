-- One cooperative scheduler per desktop session. UI callbacks stay synchronous.
return function(clock)
    local manager, live, nextId = {}, {}, 2
    function manager.start(name, cleanup)
        local p = {id=nextId,name=name,started=clock(),state="Open",cleanup=cleanup}
        live[nextId], nextId = p, nextId+1
        return p
    end

    function manager.stop(id,reason)
        local p = live[id]
        if not p then return end
        live[id], p.state, p.thread = nil, "Exited", nil
        if p.cleanup then pcall(p.cleanup,reason) end
        p.cleanup=nil
    end

    function manager.spawn(name, fn, cleanup)
        local p = manager.start(name,cleanup)
        p.thread, p.wake, p.state = coroutine.create(fn), clock(), "Ready"
        return p.id
    end

    function manager.list()
        return pairs(live)
    end

    function manager.step(report)
        for id,p in pairs(live) do
            if p.thread and p.wake<=clock() then
                p.state="Running"
                local ok, delay=coroutine.resume(p.thread)
                if live[id] then
                    if not ok or coroutine.status(p.thread)=="dead" then
                        manager.stop(id)
                        if not ok then report(tostring(delay)) end
                    else
                        p.state="Sleeping"
                        p.wake=clock()+math.max(0.05,tonumber(delay) or 0)
                    end
                end
            end
        end
    end

    function manager.timeout(limit)
        for _,p in pairs(live) do
            if p.thread then limit=math.min(limit,math.max(0,p.wake-clock())) end
        end
        return limit
    end

    function manager.shutdown()
        for id in pairs(live) do manager.stop(id) end
    end
    return manager
end
