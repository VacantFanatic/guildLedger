-- RunDesignTests
local ns, check, frames, Frame = ...

function RunDesignTests()
	local U = ns.UI
	local amber = U.Hex("#fbbf24")
	check(
		math.abs(amber[1] - 0.984) < 0.001
			and math.abs(amber[2] - 0.749) < 0.001
			and math.abs(amber[3] - 0.141) < 0.001,
		"Hex converts a Tailwind colour to 0-1 values"
	)
	check(
		U.ColorCode(U.Hex("#34d399")) == "|cff34d399",
		"ColorCode round-trips a hex colour"
	)
	check(
		#U.Alpha(U.TW.gray800, 0.5) == 4
			and U.Alpha(U.TW.gray800, 0.5)[4] == 0.5,
		"Alpha adds an alpha channel"
	)
	local allTokens = true
	for _, rgb in pairs(U.TOKENS) do
		for i = 1, 3 do
			if type(rgb[i]) ~= "number" or rgb[i] < 0 or rgb[i] > 1 then
				allTokens = false
			end
		end
	end
	check(allTokens, "every design token is a valid colour")
	ns.Settings.SetLook("dark")
	check(
		U.TOKENS.accent == U.TW.amber400 and U.TOKENS.danger == U.TW.rose400,
		"tokens map to the Tailwind palette"
	)

	local seen
	U.SetColor({
		SetTextColor = function(_, r, g, b)
			seen = { r, g, b }
		end,
	}, { 1, 0.5, 0 }, 0.5)
	check(
		seen[1] == 0.5 and seen[2] == 0.25 and seen[3] == 0,
		"SetColor scales a colour"
	)
	local filled
	U.Fill({
		SetColorTexture = function(_, r, g, b, a)
			filled = { r, g, b, a }
		end,
	}, { 0.1, 0.2, 0.3 })
	check(filled[4] == 1, "Fill defaults to full opacity")

	local fitRows = ns.Signups.RoleFit(
		{ tank = 4, healer = 10, dps = 26 },
		{ tank = 2, healer = 12, dps = 0 }
	)
	check(
		fitRows[1].fraction == 0.5
			and fitRows[2].fraction == 1
			and fitRows[3].fraction == 0,
		"RoleFit: bar fractions are capped at full"
	)
	check(
		ns.Signups.RoleFit({ tank = 0, healer = 0, dps = 0 }, {})[1].fraction
			== 1,
		"RoleFit: a role nobody needs counts as full"
	)
	local SU = ns.SignupView
	check(
		SU.FitNote({ fit = nil, roles = { unassigned = 0 } })
			== "No role needs are set on this event.",
		"FitNote: no needs"
	)
	check(
		SU.FitNote({ fit = {}, roles = { unassigned = 2 } })
			:find("2 without a known role", 1, true),
		"FitNote: unknown roles"
	)
	check(
		SU.FitNote({ fit = {}, roles = { unassigned = 0 } }) == "",
		"FitNote: nothing to add"
	)

	local count = 0
	for _, name in ipairs(UISpecialFrames) do
		if name == "GuildLedgerWindow" then
			count = count + 1
		end
	end
	check(count == 1, "the main window closes with Escape (registered once)")
	local box = U.MakeEditBox(UIParent, 120)
	check(box:GetText() == "", "flat edit boxes start empty")
end
RunDesignTests()
