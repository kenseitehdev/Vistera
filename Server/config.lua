-- Sera Configuration File
local debug = false
local handler_path = debug and "handlers/forward.lua" or "handlers/serve.lua"

-- Route matcher function with debugging
local function match_route(path)
    if path:match("%.js$") or path:match("%.css$") or path:match("%.html$") or path:match("%.json$")
        or path:match("%.png$") or path:match("%.jpg$") or path:match("%.ico$") then
        return "handlers/serve.lua"
    end

    if path == "/" then return "handlers/root.lua" end
    if path == "/health" then return "handlers/health.lua" end
    if path:match("^/api") then return handler_path end

    return nil
end

-- Base static routes
local static_routes = {
    ["/"] = "handlers/root.lua",
    ["/health"] = "handlers/health.lua",
    ["/api"] = handler_path,
    ["/api/"] = handler_path,
}

-- Dynamic fallback for deeper routes like /api/hello
local dynamic_routes = setmetatable(static_routes, {
    __index = function(_, path)
        if path:match("^/api/") then
            return handler_path
        end
        return nil
    end
})

-- Final config table
return {
    server = {
        host = "127.0.0.1",
        port = 5050,
        max_connections = 1024,
        timeout = 60
    },
    logging = {
        enabled = true,
        level = "info",
        logfile = "logs/server.log"
    },
    routes = dynamic_routes,
    match_route = match_route,
    security = {
        enable_cors = true,
        allowed_origins = { "*" },
        rate_limit = {
            enabled = false,
            requests_per_minute = 60
        }
    }
}
