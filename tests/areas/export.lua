-- RunExportTests
local ns, check, frames, Frame = ...

function RunExportTests()
	local R = ns.Roster
	local list = {
		{
			name = "Mirelle Dawn",
			class = "Priest",
			level = 58,
			rank = "Raider",
			online = false,
			hoursOffline = 24 * 40 + 3,
			note = 'says "hi", often',
		},
		{
			name = "Aldo Stone",
			class = "Warrior",
			level = 60,
			rank = "Officer",
			online = true,
			note = "",
		},
		{
			name = "Ctx",
			class = "Mage",
			level = 1,
			rank = "X",
			contextOnly = true,
		},
	}
	local csv, n = R.ExportText(list, "csv")
	local lines = {}
	for l in (csv .. "\n"):gmatch("(.-)\n") do
		lines[#lines + 1] = l
	end
	check(n == 2 and #lines == 3, "context-only rows are left out")
	check(
		lines[1] == "Name,Class,Level,Rank,Last seen,Days offline,Note",
		"csv header"
	)
	check(
		lines[2]:find('"says ""hi"", often"', 1, true) ~= nil,
		"csv quotes and escapes"
	)
	check(lines[2]:find(",40,", 1, true) ~= nil, "days offline")
	check(
		lines[3]:find("online,0,", 1, true) ~= nil,
		"online members are 0 days"
	)
	local text = R.ExportText(list, "text")
	check(
		text:sub(1, 12) == "Name        " and text:find("Aldo Stone", 1, true),
		"plain text is padded into columns"
	)
	check(
		R.ExportText({}, "csv")
			== "Name,Class,Level,Rank,Last seen,Days offline,Note",
		"empty export keeps the header"
	)
	local w = ns.UI.OpenTextWindow("T", R.EXPORT_FORMATS, function(key)
		return "body-" .. key, 7
	end)
	check(
		GuildLedgerText.shown == true and w.text == "body-csv",
		"window shows csv"
	)
	w.formatBtns[2].scripts.OnClick()
	check(w.text == "body-text", "second format switches the text")
	w.box.scripts.OnTextChanged(w.box, true)
	check(w.box.text == "body-text", "edits are reverted")
	ns.RosterView.Export()
	check(GuildLedgerText.shown == true, "roster export opens the window")
	GuildLedgerText:Hide()
end
RunExportTests()
