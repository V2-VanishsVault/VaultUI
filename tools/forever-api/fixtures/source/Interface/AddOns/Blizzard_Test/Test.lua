-- A hand-written fixture for the grep tests. Not Blizzard's code.
local function HandleTestError(message)
    print(message)
end

seterrorhandler(HandleTestError)
SetErrorHandlerLater = true
