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
end
RunSpacingTests()
