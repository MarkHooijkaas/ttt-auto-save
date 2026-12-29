local ttt = require("ttt")
local editor = require("ttt.editor")
local events = require("ttt.events")
local storage = require("ttt.storage")

local DEFAULT_DELAY = 1000
local MIN_DELAY = 100
local MODES = {
	afterDelay = "save after a delay",
	onFocusChange = "save when switching files",
	off = "off",
}

local function load(key, default)
	local ok, value = pcall(storage.get, key)
	if ok and value ~= nil then
		return value
	end
	return default
end

local function store(key, value)
	pcall(storage.set, key, value)
end

local mode = load("mode", "afterDelay")
if not MODES[mode] then
	mode = "afterDelay"
end
local last_mode = load("lastMode", "afterDelay")
if last_mode == "off" or not MODES[last_mode] then
	last_mode = "afterDelay"
end

local keep_whitespace = load("keepWhitespace", true)
if type(keep_whitespace) ~= "boolean" then
	keep_whitespace = true
	store("keepWhitespace", keep_whitespace)
end

local delay = math.max(MIN_DELAY, math.floor(tonumber(load("delay", DEFAULT_DELAY)) or DEFAULT_DELAY))

local dirty = {}
local active = editor.file_path()
-- Set while a save left a dialog open (read-only file, or file changed on disk).
-- No other file is saved until the user answers it, so the dialog keeps acting
-- on the file it asked about.
local waiting = nil


-- Untitled buffers have names like "untitled" or "Untitled-1", never absolute paths.
local function is_real_file(path)
	if type(path) ~= "string" or path == "" then
		return false
	end
	return path:sub(1, 1) == "/" -- Linux, macOS
		or path:match("^%a:[/\\]") ~= nil -- C:\ or C:/
		or path:match("^\\\\") ~= nil -- \\server\share
end

local schedule, cancel  -- forward reference for debounce
local function save(path)
	if mode == "off" or waiting or not dirty[path] or not is_real_file(path) then
		return
	end
	local current = editor.file_path()
	if current == path then
		if keep_whitespace and editor.current_line():match("[ \t]$") then
			-- do not save the file if you are typing whitespace, to prevent trim on save
			-- but re-schedule, e.g. if you move to other line?
			if mode == "afterDelay" then
				schedule(path)
			end
			return
		end
		ttt.exec_command("file.save")
		if dirty[path] then
			waiting = path
		end
		return
	end
	-- file.save only saves the active tab, so switch to the edited file, save
	-- it and switch back. Without a file to switch back to (an untitled or
	-- plugin tab is active), the save waits until the edited file is active again.
	if not is_real_file(current) then
		return
	end
	ttt.open_file(path)
	if editor.file_path() ~= path then
		return
	end
	ttt.exec_command("file.save")
	if dirty[path] then
		waiting = path
		return
	end
	ttt.open_file(current)
end

schedule, cancel = ttt.debounce(delay, save)

local function set_mode(new_mode)
	mode = new_mode
	store("mode", mode)
	if mode ~= "off" then
		last_mode = mode
		store("lastMode", mode)
	end
	if mode ~= "afterDelay" then
		cancel()
	end
	ttt.notify("Auto Save: " .. MODES[mode])
end

local function set_delay(ms)
	cancel()
	delay = ms
	store("delay", delay)
	schedule, cancel = ttt.debounce(delay, save)
	ttt.notify("Auto Save: delay set to " .. delay .. " ms")
end

local function set_keep_whitespace(val)
	keep_whitespace = val
	store("keepWhitespace", val)
	ttt.notify("Auto Save: keepWhitespace set to " .. string(val))
end

local function open_delay_dialog()
	local text = tostring(delay)
	local function apply()
		local ms = tonumber(text)
		if not ms or ms < MIN_DELAY then
			ttt.notify("Auto Save: enter a delay of at least " .. MIN_DELAY .. " ms", "warn")
			return
		end
		ttt.close_dialog()
		set_delay(math.floor(ms))
	end
	ttt.open_dialog({
		title = "Auto Save Delay",
		width = 60,
		height = 5,
		render = function(panel)
			panel:label({ text = "Milliseconds after the last edit (default " .. DEFAULT_DELAY .. ")" })
			panel:input({
				value = text,
				autofocus = true,
				on_change = function(value)
					text = value
				end,
				on_submit = function(value)
					text = value
					apply()
				end,
			})
			panel:button({ label = "Save", on_click = apply })
		end,
	})
end

events.on("editor.change", function(path)
	waiting = nil
	if not is_real_file(path) then
		return
	end
	dirty[path] = true
	if mode == "afterDelay" then
		schedule(path)
	end
end)

events.on("file.save", function(path)
	dirty[path] = nil
	if waiting == path then
		waiting = nil
	end
end)

events.on("file.close", function(path)
	dirty[path] = nil
	if waiting == path then
		waiting = nil
	end
end)

events.on("tab.change", function(path)
	local previous = active
	active = path
	if waiting then
		return
	end
	if previous and previous ~= path and dirty[previous] then
		save(previous)
	end
	if mode == "afterDelay" and dirty[path] and not waiting then
		schedule(path)
	end
end)

ttt.register({
	commands = {
		{
			id = "autoSave.afterDelay",
			title = "Auto Save: Save After Delay",
			handler = function()
				set_mode("afterDelay")
			end,
		},
		{
			id = "autoSave.onFocusChange",
			title = "Auto Save: Save When Switching Files",
			handler = function()
				set_mode("onFocusChange")
			end,
		},
		{
			id = "autoSave.off",
			title = "Auto Save: Off",
			handler = function()
				set_mode("off")
			end,
		},
		{
			id = "autoSave.toggle",
			title = "Auto Save: Toggle",
			handler = function()
				set_mode(mode == "off" and last_mode or "off")
			end,
		},
		{
			id = "autoSave.toggleKeepWhitespace",
			title = "Auto Save: Toggle Keep Whitespace",
			handler = function()
				set_keep_whitespace(not keep_whitespace)
			end,
		},
		{
			id = "autoSave.setDelay",
			title = "Auto Save: Set Delay",
			handler = open_delay_dialog,
		},
	},
})
