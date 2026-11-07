-- Auto Save for ttt
-- Saves the active file DELAY ms after you stop typing.
-- Only files that already have a path on disk are saved; untitled buffers are left alone.
local ttt = require("ttt")
local editor = require("ttt.editor")
local events = require("ttt.events")

local DELAY = 1000
local enabled = true
local pending = {} -- path -> true: edited but not auto-saved yet

local function is_real_file(path)
	return type(path) == "string" and path:sub(1, 1) == "/"
end

local function save_if_active(path)
	if not enabled or not is_real_file(path) then return end
	-- The user switched to another tab before the delay ran out;
	-- the file is saved when its tab becomes active again.
	if editor.file_path() ~= path then return end
	pending[path] = nil
	ttt.exec_command("file.save")
end

local run = ttt.debounce(DELAY, save_if_active)

events.on("editor.change", function(path)
	if not enabled or not is_real_file(path) then return end
	pending[path] = true
	run(path)
end)

events.on("tab.change", function(path)
	if pending[path] then save_if_active(path) end
end)

ttt.register({
	commands = {
		{
			id = "autoSave.toggle",
			title = "Auto Save: Toggle",
			handler = function()
				enabled = not enabled
				ttt.log("Auto Save " .. (enabled and "ON" or "OFF"))
			end,
		},
	},
})
