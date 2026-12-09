-- RunUtilTests
local ns, check, frames, Frame = ...

function RunUtilTests()
	local U = ns.Util
	check(U.trim("  a b  ") == "a b" and U.trim(nil) == "", "trim")
	check(
		U.nextIn({ 1, 2, 3 }, 3) == 1 and U.nextIn({ 1, 2, 3 }, 1) == 2,
		"nextIn wraps"
	)
	check(
		U.nextIn({ 1, 2 }, 9) == 1,
		"nextIn with an unknown value starts over"
	)
	check(
		U.stepIn({ 1, 2, 3 }, 2, 1) == 3 and U.stepIn({ 1, 2, 3 }, 2, -1) == 1,
		"stepIn moves one choice either way"
	)
	check(
		U.stepIn({ 1, 2, 3 }, 3, 1) == 3 and U.stepIn({ 1, 2, 3 }, 1, -1) == 1,
		"stepIn stops at the ends"
	)
	check(
		U.stepIn({ 2, 3, 4 }, 0, 1) == 2 and U.stepIn({ 2, 3, 4 }, 5, -1) == 4,
		"stepIn takes the nearest choice for a value outside the list"
	)
	check(
		U.clamp(5, 1, 3) == 3
			and U.clamp(-1, 1, 3) == 1
			and U.clamp(2, 1, 3) == 2,
		"clamp"
	)
	check(
		U.plural(1, "raid") == "1 raid" and U.plural(2, "raid") == "2 raids",
		"plural"
	)
	local e = U.Events()
	local calls = 0
	e.Subscribe(function()
		calls = calls + 1
	end)
	e.Subscribe(function()
		calls = calls + 10
	end)
	e.fire()
	check(calls == 11, "events call every listener")
	local other = U.Events()
	other.fire()
	check(calls == 11, "event lists are separate")
end
RunUtilTests()
