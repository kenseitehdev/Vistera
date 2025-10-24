local has_json, json = pcall(require, "dkjson")
if not has_json then
    error("Missing dependency: dkjson. Please install it.")
end

local entry_point = "../index.html"
local routes = require("config").routes

local function get_request_count()
    return SERA_REQUEST_COUNT or 0
end

local function shell_escape(str)
    return "'" .. str:gsub("'", "'\"'\"'") .. "'"
end

local function normalize_api_path(path)
    if path == "/api" or path == "/api/" then return "/" end
    if path:match("^/api/") then
        local normalized = path:sub(5):gsub("/$", "")
        if not normalized:match("^/") then
            normalized = "/" .. normalized
        end
        return normalized == "" and "/" or normalized
    end
    return path
end

local function is_browser_asset(path)
    return path:match("%.js$") or path:match("%.css$")
        or path:match("%.png$") or path:match("%.jpg$")
        or path:match("%.ico$") or path == "/favicon.ico"
        or path == "/apple-touch-icon.png"
        or path == "/manifest.json"
        or path == "/robots.txt"
        or path == "/sitemap.xml"
end

local function try_serve_static_file(path)
    local filename = path:gsub("^/", "")
    local filepath = "../" .. filename


    local f = io.open(filepath, "rb")
    if f then
        local content = f:read("*a")
        f:close()

        local ext = filepath:match("^.+(%..+)$")
        local mime = ({
            [".html"] = "text/html; charset=utf-8",
            [".css"]  = "text/css",
            [".js"]   = "application/javascript",
            [".json"] = "application/json",
            [".png"]  = "image/png",
            [".jpg"]  = "image/jpeg",
            [".ico"]  = "image/x-icon"
        })[ext] or "application/octet-stream"

        return {
            status = 200,
            headers = {
                ["Content-Type"] = mime,
                ["Cache-Control"] = "no-cache, no-store, must-revalidate",
                ["Pragma"] = "no-cache",
                ["Expires"] = "0"
            },
            body = content
        }
    end

    return nil
end

local function handle_with_entry(req, res)
    local path = normalize_api_path(req and req.path or "/")
    local method = req and req.method or "GET"
    local body = req and req.body or ""
    local query = req and req.query or ""
    local headers = req and req.headers or {}
    local ext = entry_point:match("^.+(%..+)$")
    
    
    local payload = json.encode({
        method = method,
        path = path,
        query = query,
        body = body,
        headers = headers
    })

    local output = ""

    if ext == ".py" then
        local command = string.format("python3 %s %s 2>&1", entry_point, shell_escape(payload))
        local f = io.popen(command, "r")
        output = f:read("*a")
        f:close()
    elseif ext == ".lua" then
        local app = dofile(entry_point)
        output = json.encode(app(req))
    elseif ext == ".js" then
        local command = string.format("node %s %s 2>&1", entry_point, shell_escape(payload))
        local f = io.popen(command, "r")
        output = f:read("*a")
        f:close()
    elseif ext == ".html" then
        
        -- Check current working directory
        local pwd_handle = io.popen("pwd")
        local current_dir = pwd_handle:read("*a"):gsub("\n", "")
        pwd_handle:close()
        
        -- Try to open the file
        local f = io.open(entry_point, "r")
        if f then
            output = f:read("*a")
            f:close()
            
            return {
                status = 200,
                headers = { 
                    ["Content-Type"] = "text/html; charset=utf-8",
                    ["Cache-Control"] = "no-cache, no-store, must-revalidate",
                    ["Pragma"] = "no-cache",
                    ["Expires"] = "0"
                },
                body = output
            }
        else
            
            -- Try different paths
            local alt_paths = {
                "index.html",
                "./index.html", 
                "../index.html",
                "../../index.html"
            }
            
            for _, alt_path in ipairs(alt_paths) do
                local alt_f = io.open(alt_path, "r")
                if alt_f then
                    alt_f:close()
                    break
                end
            end
            
            return {
                status = 404,
                headers = { ["Content-Type"] = "text/html" },
                body = "<h1>404 Not Found</h1><p>Could not find: " .. entry_point .. "</p><p>Working dir: " .. current_dir .. "</p>"
            }
        end
    end

    local decoded = json.decode(output)
    if type(decoded) == "table" then
        if decoded.register and decoded.path then
            routes[decoded.path] = "handlers/serve.lua"
        end
        return {
            status = 200,
            headers = { ["Content-Type"] = "application/json" },
            body = json.encode(decoded.body or decoded)
        }
    end

    if output:match("^%s*{") then
        return {
            status = 200,
            headers = { ["Content-Type"] = "application/json" },
            body = output
        }
    end

    return {
        status = 500,
        headers = { ["Content-Type"] = "application/json" },
        body = json.encode({ error = "Invalid response format", output = output })
    }
end

return function(req, res)
    local path = req and req.path or "/"
    local method = req and req.method or "GET"
    local headers = req and req.headers or {}
    local key = method .. ":" .. path
    local request_num = get_request_count()

    print(string.format('[Sera] Request: %s %s', method, path))

    -- First, try to serve static files
    local static_file = try_serve_static_file(path)
    if static_file then
        if res and res.status and res.send then
            for k, v in pairs(static_file.headers) do
                res:header(k, v)
            end
            res:status(static_file.status):send(static_file.body)
        end
        return static_file
    end

    -- Otherwise, fall back to entry handler
    local ok, result = pcall(handle_with_entry, req, res)
    if ok then
        local datetime = os.date("%Y-%m-%d %H:%M:%S")
        print(string.format('[Sera] %s \n -> %s\n -> Response status: %s\n', datetime, key, result and result.status or "unknown"))

        local status = result.status or 200
        local headers = result.headers or { ["Content-Type"] = "application/json" }
        local body = result.body or ""

        if res and res.status and res.send then
            for k, v in pairs(headers) do
                res:header(k, v)
            end
            res:status(status):send(body)
        end

        return {
            status = status,
            headers = headers,
            body = body
        }
    else
        print("Handler error:", result)
        local err = json.encode({ error = "Internal Server Error", details = result })
        if res and res.status and res.send then
            res:status(500):send(err)
        end
        return {
            status = 500,
            headers = { ["Content-Type"] = "application/json" },
            body = err
        }
    end
end
