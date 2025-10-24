local json = require("dkjson")

local function read_proc_stat()
    local fh = io.open("/proc/stat", "r")
    if not fh then return nil end
    local line = fh:read()
    fh:close()
    local user, nice, system, idle = line:match("cpu%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)")
    return tonumber(user), tonumber(nice), tonumber(system), tonumber(idle)
end

local function read_proc_mem()
    local fh = io.open("/proc/meminfo", "r")
    if not fh then return nil end
    local mem_total, mem_free = 0, 0
    for line in fh:lines() do
        local key, value = line:match("^(%w+):%s+(%d+)")
        if key == "MemTotal" then mem_total = tonumber(value) end
        if key == "MemAvailable" then mem_free = tonumber(value) end
        if mem_total > 0 and mem_free > 0 then break end
    end
    fh:close()
    return mem_total, mem_free
end

return function()
    local now = os.time()
    local uptime = now - (SERA_START_TIME or now)
    local requests = SERA_REQUEST_COUNT or 0
    local rps = requests / math.max(uptime, 1)

    local cpu_user, _, cpu_sys, cpu_idle = read_proc_stat()
    local mem_total, mem_free = read_proc_mem()

    local status_data = {
        status = "ok",
        uptime_seconds = uptime,
        requests_served = requests,
        requests_per_sec = rps,
        lua_version = _VERSION,
        cpu = {
            user = cpu_user,
            system = cpu_sys,
            idle = cpu_idle
        },
        memory = {
            total_kb = mem_total,
            available_kb = mem_free
        }
    }

    local body = json.encode(status_data)

    return {
        status = 200,
        headers = {
            ["Content-Type"] = "application/json",
            ["Content-Length"] = tostring(#body)
        },
        body = body
    }
end
