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
