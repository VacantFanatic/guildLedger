-- RunOverviewTests
local ns, check, frames, Frame = ...

function RunOverviewTests()
	local H = ns.History
	local db = GuildLedgerDB
	db.history = { days = {}, order = {} }
	local DAY = 86400
	local base = 1700000000
	local function list(total, online, inactive)
		local out = {}
		for i = 1, total do
			local e = {
				guid = "G" .. i,
				name = "M" .. i,
				rank = "Member",
				rankIndex = 3,
				level = 5 + i,
				classFile = i % 2 == 0 and "DRUID" or "MAGE",
				online = i <= online,
			}
			if not e.online then
				e.hoursOffline = i <= online + inactive and 24 * 45 or 5
			end
			out[i] = e
		end
		return out
	end
	check(H.Record({}, base) == nil, "an empty roster is not recorded")
	local d = H.Record(list(10, 3, 2), base)
	check(d.total == 10 and d.online == 3 and d.inactive == 2, "snapshot taken")
	H.Record(list(11, 2, 2), base + 100)
	check(
		db.history.days[H.DayKey(base)].online == 3
			and db.history.days[H.DayKey(base)].total == 11,
		"same day keeps the busiest online count and the latest totals"
	)
	check(#db.history.order == 1, "one entry per day")
	check(
		H.DayKey(1700000000) == "2023-11-14"
			and H.DayKey(1700006399) == "2023-11-14"
			and H.DayKey(1700006400) == "2023-11-15"
			and H.DayKey(1699919999) == "2023-11-13",
		"day keys are UTC dates, not local ones (#55)"
	)
	H.Record(list(12, 5, 1), base + 2 * DAY)
	local s = H.Series("total", 4, base + 2 * DAY)
	check(
		s[1] == false and s[2] == 11 and s[3] == false and s[4] == 12,
		"series puts gaps in as false"
	)
	check(H.Trend("total", 4, base + 2 * DAY) == 1, "trend is last minus first")
	check(
		H.Trend("total", 1, base + 2 * DAY) == nil,
		"trend needs two readings"
	)
	for i = 1, 100 do
		H.Record(list(5, 1, 0), base + (10 + i) * DAY)
	end
	check(#db.history.order == H.DAYS_KEPT, "history is capped at 90 days")
	check(
		db.history.days[H.DayKey(base)] == nil,
		"the oldest day is dropped first"
	)

	-- breakdown
	local b = H.Breakdown(list(6, 6, 0), nil)
	check(
		b.classes[1].count == 3 and b.classes[2].count == 3 and #b.classes == 2,
		"class counts"
	)
	check(
		b.levels[1].label == "1-9" and b.levels[1].count == 4,
		"level buckets"
	)
	check(
		b.levels[2].label == "10-19" and b.levels[2].count == 2,
		"next bucket"
	)
	check(b.roles == nil, "no roles without a composition")
	local rb = H.Breakdown({}, { counts = { tank = 1, healer = 2, dps = 3 } })
	check(
		rb.roles[2].label == "Healers" and rb.roles[3].count == 3,
		"role rows"
	)

	-- attention
	local roster = list(4, 0, 4)
	roster[1].rankIndex, roster[1].hoursOffline = 0, 24 * 90
	roster[2].rankIndex, roster[2].hoursOffline = 1, 24 * 40
	roster[3].rankIndex, roster[3].hoursOffline = 1, 24 * 10
	local att, total = H.Attention(roster, 1, 30, 1)
	check(total == 2 and #att == 1, "attention counts all and trims the list")
	check(att[1].name == "M1", "longest away officer first")

	-- history events from the change log
	db.log = { entries = {}, seq = 0, seen = 0 }
	ns.Changelog.Add("joined", "a", "A", nil, nil, base)
	ns.Changelog.Add("left", "b", "B", nil, nil, base)
	ns.Changelog.Add("left", "c", "C", nil, nil, base - 20 * DAY)
	local ev = H.Events(7, base + DAY)
	check(ev.joined == 1 and ev.left == 1, "events count the last week only")

	-- the tab
	local V = ns.OverviewView
	local m = V.Model(list(8, 2, 1), base + DAY)
	check(m.summary.total == 8 and m.joined == 1, "overview model")
	check(#m.members == 30 and #m.online == 30, "chart series are 30 days")
	local panel = V.Build(CreateFrame("Frame"))
	panel:Show()
	check(V.GetModel() ~= nil, "tab builds its model when shown")

	-- the chart: legend, baseline, dates, and a shape for each series
	db.history = { days = {}, order = {} }
	H.Record(list(10, 3, 0), base)
	H.Record(list(12, 5, 0), base + 2 * DAY)
	local cm = V.Model(list(12, 5, 0), base + 2 * DAY)
	local dayNo = tonumber(date("%d", base))
	check(
		cm.firstLabel == dayNo .. " " .. date("%b", base),
		"the model names the earliest recorded day, day then month"
	)
	V.Show(cm)
	local ch = V.Chart()
	check(ch.axisZero:GetText() == "0", "the baseline is labelled 0")
	check(
		ch.axisFirst:GetText() == cm.firstLabel,
		"the earliest day sits under the first point"
	)
	check(ch.axisLast:GetText() == "today", "the right end reads today")
	check(
		ch.legend.members.label:GetText() == "Members"
			and ch.legend.online.label:GetText() == "Online",
		"the legend names both series"
	)
	check(
		ch.legend.members.swatch:GetWidth()
				> ch.legend.members.swatch:GetHeight()
			and ch.legend.online.swatch:GetHeight()
				> ch.legend.online.swatch:GetWidth(),
		"the legend swatches are shaped like the series: a line and a bar"
	)
	check(
		ch.line[30].h.shown == true and ch.line[29].h.shown ~= true,
		"members is a line: a segment on days with a reading only"
	)
	check(
		ch.bars[30].total == nil and ch.bars[30].online.shown == true,
		"online stays as bars"
	)
	db.history = { days = {}, order = {} }
	H.Record(list(5, 1, 0), base + 2 * DAY)
	local solo = V.Model(list(5, 1, 0), base + 2 * DAY)
	V.Show(solo)
	check(
		ch.axisFirst:GetText() == "" and ch.axisLast:GetText() == "",
		"no dates until there are two readings"
	)
	check(
		ch.axisZero:GetText() == "0",
		"the baseline label stays on an empty chart"
	)
	check(
		solo.firstLabel ~= nil,
		"the model still has a first label with one reading"
	)
end
RunOverviewTests()
