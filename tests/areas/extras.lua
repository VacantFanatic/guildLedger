-- Motion, the performance probe, the string table and the colour looks.
local ns, check = ...

local St = ns.Settings
local db = GuildLedgerDB

-- motion
local Anim = ns.Anim
local obj = { a = -1 }
function obj:SetAlpha(v)
	self.a = v
end
St.Reset()
Anim.Fade(obj, 0, 1, 0.2)
check(obj.a == 0, "a fade starts at its first value")
check(Anim.Active() == 1, "a running fade is tracked")
Anim.Update(0.1)
check(obj.a > 0 and obj.a < 1, "a fade is part way after half the time")
Anim.Update(0.2)
check(obj.a == 1 and Anim.Active() == 0, "a fade ends on its last value")
Anim.Fade(obj, 0, 1, 0.2)
Anim.Fade(obj, 1, 0, 0.2)
check(Anim.Active() == 1, "a new fade replaces the running one")
Anim.Update(1)
check(obj.a == 0, "the replacing fade wins")
St.SetReduceMotion(true)
Anim.Fade(obj, 0, 1, 0.2)
check(obj.a == 1 and Anim.Active() == 0, "reduced motion jumps to the end")
St.SetReduceMotion(false)
check(db.settings.reduceMotion == false, "reduce motion can be turned off")

-- performance probe
local Perf = ns.Perf
local now = 0
Perf.SetClock(function()
	return now
end)
Perf.Reset()
local plain = Perf.Wrap("job", function(x)
	now = now + 5
	return x * 2
end)
check(plain(2) == 4, "a wrapped function still returns its result")
check(#Perf.Lines() == 1, "nothing is recorded while the probe is off")
Perf.Enable(true)
plain(1)
plain(1)
now = now + 0
local slow = Perf.Wrap("slow", function()
	now = now + 30
end)
slow()
local report = table.concat(Perf.Lines(), "\n")
check(report:find("job", 1, true), "a timed function is listed")
check(report:find("2 calls", 1, true), "calls are counted")
check(report:find("10.0", 1, true), "total milliseconds are summed")
check(report:find("max 30.0", 1, true), "the slowest call is shown")
check(
	Perf.Lines()[2]:find("slow", 1, true),
	"the slowest total is listed first"
)
Perf.Enable(false)
Perf.Reset()
check(#Perf.Lines() == 1, "reset clears the records")
ns.Commands.Run("perf")
Perf.Enable(false)

-- strings
local L = ns.L
check(
	L["Not translated yet"] == "Not translated yet",
	"a missing string reads as itself"
)
ns.Locale.Register("xxXX", { Welcome = "Hola" })
ns.Locale.Use("xxXX")
check(L["Welcome"] == "Hola", "a registered language replaces the string")
check(L["Back"] == "Back", "strings it does not translate fall back")
ns.Locale.Use("enUS")
check(L["Welcome"] == "Welcome", "switching back restores English")

-- looks
local C = ns.UI.COLORS
St.SetLook("dark")
local base = C.panel[1]
check(St.SetLook("contrast"), "a known look is accepted")
check(db.settings.look == "contrast", "the look is saved")
check(C.panel[1] ~= base or C.text[1] == 1, "a look changes the colours")
check(not St.SetLook("nope"), "an unknown look is refused")
St.SetLook("dark")
check(C.panel[1] == base, "the default look restores the colours")
check(#St.LOOKS >= 3, "there are at least three looks")
