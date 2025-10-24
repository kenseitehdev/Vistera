
local http = require("socket.http")
local ltn12 = require("ltn12")

return function(request)
    local flask_url = "http://127.0.0.1:8000" .. (request.path or "/")

    local response_body = {}
    local res, code, headers = http.request{
        url = flask_url,
        method = request.method or "GET",
        headers = {
            ["Content-Type"] = request.headers["Content-Type"] or "application/json",
            ["Content-Length"] = tostring(#(request.body or "")),
        },
        source = ltn12.source.string(request.body or ""),
        sink = ltn12.sink.table(response_body)
    }

    return {
        status = code or 502,
        headers = {
            ["Content-Type"] = headers["content-type"] or "text/plain",
            ["Content-Length"] = tostring(#table.concat(response_body))
        },
        body = table.concat(response_body)
    }
end
