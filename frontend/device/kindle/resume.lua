-- A native crash can bypass Lua error handling. Only retry an interrupted
-- automatic open after the user has successfully opened a book manually.
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local marker = DataStorage:getSettingsDir() .. "/opening-book"
local Resume = {}

function Resume.prepare(file)
    if lfs.attributes(file, "mode") ~= "file" or file:match("/help/quickstart%-.*%.html$") then
        return false
    end
    if util.readFromFile(marker) == file then
        return false
    end
    return util.writeToFile(file, marker, true)
end

function Resume.complete()
    os.remove(marker)
end

return Resume
