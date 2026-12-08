-- RunWelcomeTests
local ns, check, frames = ...

function RunWelcomeTests()
	local W = ns.Welcome
	local oldPrint = print
	-- Runs fn and returns what it printed (print is put back before checks).
	local function capture(fn)
		local lines = {}
		print = function(...)
			lines[#lines + 1] = table.concat({ ... }, " ")
		end
		fn()
		print = oldPrint
		return table.concat(lines, "\n")
	end
	local function login()
		return capture(function()
			W.frame.scripts.OnEvent(W.frame, "PLAYER_ENTERING_WORLD")
		end)
	end

	-- An existing install has data but no welcome flag at all.
	GuildLedgerDB.welcome = nil
	check(W.NeedsShow(), "an install without the flag still needs the welcome")
	local text = login()
	check(
		text:find("/gl", 1, true) and text:find("button", 1, true),
		"the welcome says how to open the window"
	)
	check(
		GuildLedgerDB.welcome and GuildLedgerDB.welcome.seen == true,
		"showing the welcome sets the flag"
	)
	check(not W.NeedsShow(), "the welcome no longer needs showing")
	check(login() == "", "the welcome is shown only once")

	-- A hidden button gets the way back.
	GuildLedgerDB.welcome = nil
	GuildLedgerDB.launcher.hidden = true
	check(
		login():find("/gl button", 1, true) ~= nil,
		"a hidden button is mentioned with the command that brings it back"
	)
	GuildLedgerDB.launcher.hidden = false

	-- The command replays it on request.
	GuildLedgerDB.welcome = { seen = true }
	local replay = capture(function()
		SlashCmdList["GUILDLEDGER"]("welcome")
	end)
	check(replay ~= "", "/gl welcome shows it again on request")
end

RunWelcomeTests()
