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

	-- Hints and empty states stay readable in every look (WCAG 4.5:1).
	local function luminance(c)
		local function lin(v)
			return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3])
	end
	local function contrast(a, b)
		local x, y = luminance(a), luminance(b)
		if x < y then
			x, y = y, x
		end
		return (x + 0.05) / (y + 0.05)
	end
	for _, look in ipairs(ns.Settings.LOOKS) do
		ns.Settings.SetLook(look.key)
		check(
			contrast(U.TOKENS.textHint, U.COLORS.panel) >= 4.5
				and contrast(U.TOKENS.textHint, U.COLORS.bg) >= 4.5,
			"textHint reads at 4.5:1 in the " .. look.key .. " look"
		)
	end
	-- Disabled text is lifted to 3:1 in every look, and stays apart from the
	-- normal text so a disabled button still reads as switched off.
	for _, look in ipairs(ns.Settings.LOOKS) do
		ns.Settings.SetLook(look.key)
		local c = U.COLORS
		check(
			contrast(c.textDisabled, c.bg) >= 3
				and contrast(c.textDisabled, c.bgDown) >= 3,
			"disabled text reads at 3:1 in the " .. look.key .. " look"
		)
		check(
			contrast(c.text, c.bg) - contrast(c.textDisabled, c.bg) >= 2,
			"disabled text stays dimmer than normal text in " .. look.key
		)
	end
	-- Control edges (buttons, inputs) read at 3:1 in every look (WCAG 1.4.11).
	for _, look in ipairs(ns.Settings.LOOKS) do
		ns.Settings.SetLook(look.key)
		check(
			U.COLORS.borderControl ~= nil
				and contrast(U.COLORS.borderControl, U.COLORS.panel) >= 3
				and contrast(U.COLORS.borderControl, U.COLORS.bg) >= 3,
			"control edges read at 3:1 in the " .. look.key .. " look"
		)
	end
	ns.Settings.SetLook("dark")

	-- A button disabled for a reason says why on hover.
	local real, lines = GameTooltip, nil
	GameTooltip = setmetatable({
		SetOwner = function() end,
		AddLine = function(_, text)
			lines = lines or {}
			lines[#lines + 1] = text
		end,
		Show = function() end,
	}, { __index = real })
	local on = true
	local btn = {
		IsEnabled = function()
			return on
		end,
	}
	U.SetDisabledReason(btn, "Officers only.")
	check(U.ShowDisabledReason(btn) == false, "no reason tip while enabled")
	on = false
	check(
		U.ShowDisabledReason(btn) == true and lines[1] == "Officers only.",
		"a disabled button shows its reason"
	)
	lines = nil
	U.SetDisabledReason(btn, nil)
	check(
		U.ShowDisabledReason(btn) == false and lines == nil,
		"a cleared reason shows nothing"
	)
	GameTooltip = real
	check(U.FOCUS_RING == 2, "a focused text box gets a 2px ring")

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

	check(
		U.TOKENS.hover and U.TOKENS.hover[4] and U.TOKENS.hover[4] < 0.2,
		"the hover token is a faint overlay"
	)
end
RunDesignTests()
