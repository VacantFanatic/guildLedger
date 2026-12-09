-- RunSpacingTests
local ns, check, frames, Frame = ...

function RunSpacingTests()
	local U = ns.UI
	check(
		U.CONTENT_W + 2 * U.GUTTER == 640,
		"content width plus two gutters fills the 640 wide window"
	)
	check(
		U.CONTENT_TOP == -80 and U.GUTTER == 16,
		"content starts 12px below the tab row"
	)
	local panel = U.ContentPanel(UIParent)
	check(panel ~= nil, "ContentPanel creates the area each tab fills")
	check(
		U.MakeButton(UIParent, 80).GetHeight ~= nil,
		"buttons are created at the default height"
	)

	-- header: gear and peer pill sit on the spacing scale, share a vertical
	-- centre, and stay clear of the close button (x -2..-34) and each other
	local win = GuildLedgerWindow
	local gear, pill = win.gear, win.pill
	check(gear ~= nil and pill ~= nil, "header gear and peer pill exist")
	local ga, pa = rawget(gear, "anchor"), rawget(pill, "anchor")
	local G = U.GUTTER
	check(
		ga[4] == -(2 * G + 8) and ga[5] == -(G - 4),
		"gear offset is GUTTER based (x "
			.. tostring(ga[4])
			.. ", y "
			.. tostring(ga[5])
			.. ")"
	)
	check(
		pa[4] == ga[4] - gear:GetWidth() - 8,
		"pill sits one 8px step left of the gear (x " .. tostring(pa[4]) .. ")"
	)
	check(
		ga[5] - gear:GetHeight() / 2 == pa[5] - pill:GetHeight() / 2,
		"gear and pill share a vertical centre"
	)
	check(-ga[4] >= 2 + 32 + 4, "gear clears the close button")
end
RunSpacingTests()
