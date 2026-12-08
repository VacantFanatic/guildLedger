-- Welcome message: tells the player how to open the window, once.
-- The flag is GuildLedgerDB.welcome.seen. It is never pre-set, so installs
-- that already have data (and no flag yet) see the message one time too.
local _, GL = ...

local Welcome = {}
GL.Welcome = Welcome

local LOGIN_DELAY = 3

local function store()
	GL.db.welcome = GL.db.welcome or {}
	return GL.db.welcome
end

function Welcome.NeedsShow()
	return not store().seen
end

-- Prints how to open GuildLedger. Used at first login and by /gl welcome.
function Welcome.Show()
	GL.Print("how to open the window:")
	print("  - type /gl")
	if GL.db.launcher.hidden then
		print("  - type /gl button to bring back the floating button")
	else
		print("  - click the floating book button (drag it to move it)")
	end
	if GL.Launcher.HasCompartment() then
		print("  - or use the game's addon menu")
	end
	if not GL.db.launcher.minimapHidden then
		print("  - or click the book button on the minimap")
	end
	print("  - or bind a key under Key Bindings > AddOns > GuildLedger")
	print("  /gl help lists every command.")
end

-- Shows the welcome once, a few seconds after login, and opens the window.
function Welcome.Init()
	local frame = CreateFrame("Frame")
	Welcome.frame = frame
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:SetScript("OnEvent", function()
		C_Timer.After(LOGIN_DELAY, function()
			if Welcome.NeedsShow() then
				store().seen = true
				Welcome.Show()
				-- The setup wizard opens by itself for new guild members.
				if not GL.Setup.NeedsRun() and not GL.Window.IsShown() then
					GL.Window.Toggle()
				end
				-- Glow the buttons until the player opens the window.
				GL.Launcher.StartPulse()
			end
		end)
	end)
end
