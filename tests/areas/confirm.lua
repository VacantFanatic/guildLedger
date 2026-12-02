-- RunConfirmTests
local ns, check, frames, Frame = ...

function RunConfirmTests()
	local c = ns.UI.MakeConfirm(5)
	check(not c:Pending("a"), "nothing pending at first")
	check(c:Ask("a") == false and c:Pending("a"), "first ask only arms it")
	check(not c:Pending("b"), "another key is not pending")
	check(c:Ask("b") == false and not c:Pending("a"), "a different key re-arms")
	check(
		c:Ask("b") == true and not c:Pending("b"),
		"second ask confirms and clears"
	)
	c:Ask("x")
	c:Reset()
	check(not c:Pending("x"), "reset forgets")
	local old = GetTime
	local now = 100
	GetTime = function()
		return now
	end
	local d = ns.UI.MakeConfirm(5)
	d:Ask("k")
	now = 106
	check(
		not d:Pending("k") and d:Ask("k") == false,
		"the second click must come within the window"
	)
	GetTime = old
end
RunConfirmTests()
