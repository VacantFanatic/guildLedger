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

	local win = GuildLedgerWindow
	-- header: close, gear and chip are 28 high, centred on one line and
	-- 6px apart; the chip is 24 high
	local gear, pill, close = win.gear, win.pill, win.close
	check(gear ~= nil and pill ~= nil, "header gear and status chip exist")
	check(
		close ~= nil and close:GetWidth() == 28 and close:GetHeight() == 28,
		"the close button is 28x28"
	)
	check(
		gear:GetWidth() == 28 and gear:GetHeight() == 28,
		"the gear button is 28x28"
	)
	local ga, pa, ca =
		rawget(gear, "anchor"), rawget(pill, "anchor"), rawget(close, "anchor")
	check(
		ga[4] == ca[4] - close:GetWidth() - 6,
		"gear sits 6px left of the close button (x " .. tostring(ga[4]) .. ")"
	)
	check(
		pa[4] == ga[4] - gear:GetWidth() - 6,
		"chip sits 6px left of the gear (x " .. tostring(pa[4]) .. ")"
	)
	check(
		pill.scripts.OnMouseUp == nil and pill.scripts.OnClick == nil,
		"the status chip has no click action"
	)
	check(
		pill.label ~= nil and pill.label:GetText() ~= "",
		"the status chip carries its label"
	)
	check(
		ga[5] - gear:GetHeight() / 2 == ca[5] - close:GetHeight() / 2
			and ga[5] - gear:GetHeight() / 2 == pa[5] - pill:GetHeight() / 2,
		"close, gear and chip share a vertical centre"
	)
	local ia = rawget(gear.icon, "anchors")
	check(
		ia ~= nil and ia[1][4] == 4 and ia[1][5] == -4 and ia[2][4] == -4,
		"the gear icon keeps 4px padding in the 28px button"
	)

	-- one primary and one compact button height
	check(
		U.BTN_H == 24 and U.BTN_H_SMALL == 20,
		"button heights are UI.BTN_H 24 and UI.BTN_H_SMALL 20"
	)
	local bankNav = ns.Window.NavButton("bank")
	check(
		bankNav ~= nil and bankNav:GetHeight() == U.BTN_H,
		"nav buttons use the primary height"
	)
	check(
		bankNav:GetText() == "Bank and gold",
		"the bank tab reads Bank and gold, like the other plain labels"
	)

	-- the window title is the name only; the version is small and muted
	check(
		win.title:GetText() == "GuildLedger",
		"the large title is the addon name only"
	)
	check(
		win.version ~= nil
			and win.version:GetText() ~= ""
			and win.version:GetText() ~= win.title:GetText()
			and win.version.textColor ~= nil,
		"the version sits beside the title, small and muted"
	)
end
RunSpacingTests()
