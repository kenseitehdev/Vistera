
return function(req)
    return {
        status = 200,
        headers = {
            ["Content-Type"] = "text/plain"
        },
        body = "Welcome to the Sera server!\n\nTry /health to see analytics. \n\nModify serve.lua, config.lua or forward.lua for functionality"
    }
end
