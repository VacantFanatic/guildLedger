-- RunCommandTests
local ns, check, frames, Frame = ...

function RunCommandTests()
	local C = ns.Commands
	local seen = {}
	C.Register("zzz", "test command", function()
		seen[#seen + 1] = "ran"
	end)
	SlashCmdList["GUILDLEDGER"]("  ZZZ ")
	check(
		seen[1] == "ran",
		"a registered command runs, ignoring case and spaces"
	)
	local printed = {}
	local oldPrint = print
	print = function(...)
		printed[#printed + 1] = table.concat({ ... }, " ")
	end
	SlashCmdList["GUILDLEDGER"]("nonsense")
	print = oldPrint
	local help = table.concat(printed, "\n")
	check(
		help:find("zzz", 1, true) and help:find("settings", 1, true),
		"unknown input prints help listing every command"
	)
	SlashCmdList["GUILDLEDGER"]("")
	check(GuildLedgerWindow.shown == true, "no command toggles the window")
	SlashCmdList["GUILDLEDGER"]("")
end
RunCommandTests()
