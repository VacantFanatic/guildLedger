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
	-- The shared button look: armed buttons say so and turn red.
	local b = ns.UI.MakeButton(UIParent, 80, "x", 22)
	ns.UI.PaintConfirmButton(b, true, "Remove", "Click again to remove")
	check(
		b:GetText() == "Click again to remove" and b.style == "danger",
		"a pending button says click again in the danger style"
	)
	ns.UI.PaintConfirmButton(b, false, "Remove", "Click again to remove")
	check(
		b:GetText() == "Remove" and b.style ~= "danger",
		"an idle button returns to its name and style "
	)
	-- Expiry: the view hears about an unanswered ask, and only then.
	local timers = {}
	local oldAfter = C_Timer.After
	C_Timer.After = function(_, fn)
		timers[#timers + 1] = fn
	end
	local e = ns.UI.MakeConfirm(5)
	local expired = 0
	e:Ask("k", function()
		expired = expired + 1
	end)
	timers[1]()
	check(expired == 0 and e:Pending("k"), "no expiry inside the window")
	now = 120
	timers[1]()
	check(
		expired == 1 and not e:Pending("k"),
		"expiry reports once the window passed"
	)
	e:Ask("k", function()
		expired = expired + 1
	end)
	e:Ask("k")
	now = 130
	timers[2]()
	check(expired == 1, "a confirmed ask never reports expiry")
	C_Timer.After = oldAfter
	GetTime = old
end
RunConfirmTests()
