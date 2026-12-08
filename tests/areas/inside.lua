-- RunInsideTests
local ns, check, frames, Frame = ...

function RunInsideTests()
	local function frac(point)
		if point:find("LEFT") then
			return 0
		elseif point:find("RIGHT") then
			return 1
		end
		return 0.5
	end
	local function parentOf(f)
		return rawget(f, "parent")
	end
	local leftOf
	function leftOf(f)
		local a = rawget(f, "anchor")
		if not a then
			return nil
		end
		local parent = parentOf(f)
		local rel = a[2] or parent
		local relLeft, relW = 0, 0
		if rel == parent then
			relW = rawget(parent, "w") or 0
		else
			relLeft = leftOf(rel) or 0
			relW = rawget(rel, "w") or 0
		end
		local w = rawget(f, "w") or 0
		return relLeft + frac(a[3]) * relW + a[4] - frac(a[1]) * w
	end
	-- Frames built by other tests hang off anonymous parents; only the
	-- addon's own named windows are audited.
	local function inAddon(f)
		while f do
			if f == GuildLedgerWindow or rawget(f, "isPanel") then
				return true
			end
			f = parentOf(f)
		end
		return false
	end
	local function audit(label)
		local bad = {}
		for _, f in ipairs(frames) do
			local parent = parentOf(f)
			if not inAddon(f) then
				parent = nil
			end
			local w = rawget(f, "w")
			local pw = parent and rawget(parent, "w")
			if w and w > 0 and pw and pw > 1 and rawget(f, "anchor") then
				local left = leftOf(f)
				if left and (left < -1 or left + w > pw + 1) then
					bad[#bad + 1] = string.format(
						"%s %s %.0f..%.0f of %.0f",
						tostring(rawget(f, "text") or rawget(f, "name") or "?"),
						f.scripts.OnClick and "button" or "item",
						left,
						left + w,
						pw
					)
				end
			end
		end
		check(
			#bad == 0,
			label
				.. ": nothing outside its panel"
				.. (#bad > 0 and (" (" .. table.concat(bad, "; ") .. ")") or "")
		)
	end

	-- the main window and its tabs, at the smallest and the default size
	GuildLedgerWindow:Show()
	local nav = ns.UI.NAV_W
	for _, size in ipairs({
		{ 700 + nav, 440 },
		{ 740 + nav, 520 },
		{ 1000 + nav, 700 },
	}) do
		GuildLedgerWindow:SetSize(size[1], size[2])
		GuildLedgerWindow.scripts.OnSizeChanged(GuildLedgerWindow)
		for _, f in ipairs(frames) do
			if
				parentOf(f) == GuildLedgerWindow
				and not f.scripts.OnClick
				and f.scripts.OnShow
			then
				f:SetSize(size[1] - 32 - nav, size[2] - 96)
				if f.scripts.OnSizeChanged then
					f.scripts.OnSizeChanged(f)
				end
			end
		end
		audit("main window " .. size[1] .. "x" .. size[2])
	end
	GuildLedgerWindow:Hide()

	-- the side panels at their designed size
	ns.BlocklistView.Open("A B")
	ns.AbsenceView.Open("G1", "Mem One")
	ns.AnnounceView.Open(nil)
	ns.SettingsView.Open()
	ns.RecruitsView.OpenForm(nil)
	ns.PollsView.OpenCreate()
	ns.UI.OpenTextWindow("T", { { key = "a", label = "A" } }, function()
		return "x", 1
	end)
	audit("side panels")
	GuildLedgerText:Hide()
	GuildLedgerSettings:Hide()
end
RunInsideTests()
