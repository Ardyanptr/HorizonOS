return function(d,w)
    w.title="Task Manager"
    local app=load_module("/system/monitor.lua")("Tasks",d,w)
    app.refresh=app.sample
    return app
end
