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

	-- The first welcome opens the window once (the setup wizard goes first).
	GuildLedgerDB.welcome = nil
	GuildLedgerDB.setup.seen = true
	if GuildLedgerWindow.shown then
		ns.Window.Toggle()
	end
	login()
	check(GuildLedgerWindow.shown == true, "the first welcome opens the window")
	ns.Window.Toggle()
	login()
	check(GuildLedgerWindow.shown == false, "a later login leaves it closed")
	GuildLedgerDB.welcome = nil
	GuildLedgerDB.setup.seen = false
	login()
	check(
		GuildLedgerWindow.shown == false,
		"the window waits while the setup wizard is due"
	)
	GuildLedgerDB.setup.seen = true

	-- The launcher buttons glow after the first welcome, until the window is used.
	check(
		GuildLedgerDB.welcome.pulse == true and ns.Launcher.IsPulsing(),
		"the first welcome starts the button highlight"
	)
	check(
		ns.Launcher.button.glow.shown == true
			and ns.Launcher.minimapButton.glow.shown == true,
		"both buttons show the glow"
	)
	local before = ns.Launcher.button.glow.alpha
	ns.Launcher.frame.scripts.OnUpdate(ns.Launcher.frame, 0.4)
	check(
		ns.Launcher.button.glow.alpha ~= before,
		"the glow pulses while it is on"
	)
	ns.Window.Toggle()
	check(
		not ns.Launcher.IsPulsing()
			and GuildLedgerDB.welcome.pulse == false
			and ns.Launcher.button.glow.shown == false,
		"opening the window yourself ends the highlight"
	)
	ns.Window.Toggle()
	GuildLedgerDB.settings.reduceMotion = true
	ns.Launcher.StartPulse()
	check(
		ns.Launcher.frame.scripts.OnUpdate == nil
			and ns.Launcher.button.glow.shown == true,
		"reduce motion shows a steady glow instead of a pulse"
	)
	GuildLedgerDB.settings.reduceMotion = false
	ns.Launcher.StopPulse()

	-- The key binding.
	check(
		BINDING_NAME_GUILDLEDGER_TOGGLE == "Toggle GuildLedger"
			and BINDING_HEADER_GUILDLEDGER == "GuildLedger",
		"the key binding has its names"
	)
	GuildLedger_ToggleWindow()
	check(GuildLedgerWindow.shown == true, "the key binding toggles the window")
	GuildLedger_ToggleWindow()
	check(GuildLedgerWindow.shown == false, "and toggles it back")

	-- The command replays it on request (without opening the window).
	GuildLedgerDB.welcome = { seen = true }
	local replay = capture(function()
		SlashCmdList["GUILDLEDGER"]("welcome")
	end)
	check(GuildLedgerWindow.shown == false, "/gl welcome only prints")
	check(replay ~= "", "/gl welcome shows it again on request")
	-- The minimap button.
	local L = ns.Launcher
	local m = L.minimapButton
	check(m ~= nil and m.shown == true, "the minimap button exists and shows")
	m.scripts.OnClick(m, "LeftButton")
	check(GuildLedgerWindow.shown == true, "clicking the minimap button opens")
	m.scripts.OnClick(m, "LeftButton")
	check(GuildLedgerWindow.shown == false, "clicking it again closes")
	L.SetMinimapHidden(true)
	check(
		m.shown == false and GuildLedgerDB.launcher.minimapHidden == true,
		"the minimap button can be hidden and the choice is saved"
	)
	SlashCmdList["GUILDLEDGER"]("minimap")
	check(m.shown == true, "/gl minimap brings it back")
	m.scripts.OnDragStart(m)
	GetCursorPosition = function()
		return 500, 600
	end
	m.scripts.OnUpdate(m, 0.1)
	m.scripts.OnDragStop(m)
	check(
		math.abs(GuildLedgerDB.launcher.minimapAngle - 90) < 0.01,
		"dragging around the minimap saves the angle"
	)
	GetCursorPosition = function()
		return 100, 100
	end

	-- The addon menu entry is added by hand when the client skipped it.
	local bar = AddonCompartmentFrame
	bar.registeredAddons = {}
	L.EnsureCompartment()
	check(
		#bar.registeredAddons == 1 and L.HasCompartment(),
		"a missing addon menu entry is registered"
	)
	L.EnsureCompartment()
	check(#bar.registeredAddons == 1, "an existing entry is not doubled")
	bar.registeredAddons = { { text = "GuildLedger" } }
	L.EnsureCompartment()
	check(
		#bar.registeredAddons == 1,
		"an entry the game made from the .toc is left alone"
	)
end

RunWelcomeTests()
