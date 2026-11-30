local DataStorage = require("datastorage")

local ok, GTasks = pcall(dofile, DataStorage:getDataDir() .. "/plugins/gtasks.koplugin/main.lua")

local M = {
    id = "gtasks",
    name = "Pending Tasks",
    description = "Task list with + button and due dates",
    default_enabled = true,
    build = function(width, opts)
        if ok and GTasks and GTasks.buildHomeWidget then
            return GTasks.buildHomeWidget(width, opts)
        end
    end,
}

return M
