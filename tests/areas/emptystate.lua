-- RunEmptyStateTests
local ns, check = ...

local function sides(fs)
	local l, r
	for _, a in ipairs(fs.anchors or {}) do
		l = a[1] == "TOPLEFT" and a or l
		r = a[1] == "TOPRIGHT" and a or r
	end
	return l, r
end

function RunEmptyStateTests()
	local UI = ns.UI
	local panel = CreateFrame("Frame")
	local holder = CreateFrame("Frame", nil, panel)
	local fs = UI.EmptyMessage(panel, holder)
	local left, right = sides(fs)
	check(
		left and right and left[2] == holder and right[2] == holder,
		"empty text is anchored to both sides of its list, so it follows resizing"
	)
	check(
		left[5] == right[5] and left[5] == UI.EMPTY_Y,
		"empty text sits at one shared offset"
	)
	check(fs:GetWidth() == 0, "empty text has no fixed width")

	-- Log and Schedule use the helper rather than their own offsets
	local views = {
		{ "Log", ns.LogView },
		{ "Schedule", ns.ScheduleView },
	}
	for _, v in ipairs(views) do
		local name, view = v[1], v[2]
		view.Build(CreateFrame("Frame"))
		local e = view.GetUI().empty
		local l, r = sides(e)
		check(
			l and r and l[2] == r[2] and l[5] == UI.EMPTY_Y,
			name .. " empty text fills the list width at the shared offset"
		)
		check(e:GetWidth() == 0, name .. " empty text has no fixed width")
	end
end
RunEmptyStateTests()
