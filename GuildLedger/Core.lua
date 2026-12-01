-- GuildLedger core: shared namespace, saved variables, slash commands.
local ADDON_NAME, GL = ...

GL.name = ADDON_NAME
GL.prefix = "|cff33ff99GuildLedger|r"

local LAUNCHER_DEFAULTS = {
	point = "CENTER",
	relPoint = "CENTER",
	x = 0,
	y = 150,
	locked = false,
	hidden = false,
}

function GL.Print(...)
	print(GL.prefix, ...)
end

local function initDB()
	GuildLedgerDB = GuildLedgerDB or {}
	local db = GuildLedgerDB
	db.launcher = db.launcher or {}
	for key, value in pairs(LAUNCHER_DEFAULTS) do
		if db.launcher[key] == nil then
			db.launcher[key] = value
		end
	end
	db.ui = db.ui or {}
	db.members = db.members or {}
	GL.db = db
end

local function printHelp()
	GL.Print("commands:")
	print("  /gl            toggle the main window")
	print("  /gl button     show or hide the floating button")
	print("  /gl lock       lock or unlock dragging the button")
	print("  /gl reset      move the button back to its default spot")
end

SLASH_GUILDLEDGER1 = "/gl"
SLASH_GUILDLEDGER2 = "/guildledger"
SlashCmdList["GUILDLEDGER"] = function(msg)
	local cmd = (msg or ""):match("^%s*(.-)%s*$"):lower()
	if cmd == "" then
		GL.Window.Toggle()
	elseif cmd == "button" then
		GL.Launcher.ToggleHidden()
	elseif cmd == "lock" then
		GL.Launcher.SetLocked(not GL.db.launcher.locked)
	elseif cmd == "reset" then
		GL.Launcher.ResetPosition()
	else
		printHelp()
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
	if name ~= ADDON_NAME then
		return
	end
	initDB()
	GL.Launcher.Init()
	GL.Print("loaded. Click the floating button or type /gl")
end)
