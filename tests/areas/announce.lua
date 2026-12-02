-- RunAnnounceTests
local ns, check, frames, Frame = ...

function RunAnnounceTests()
	check(ns.Polls.frame ~= nil, "Polls.Init ran when the addon loaded")
	check(ns.Announce.frame ~= nil, "Announce.Init ran when the addon loaded")
	local An = ns.Announce
	local V = ns.AnnounceView
	local db = GuildLedgerDB
	check(
		#An.Templates() == 3 and An.Channel() == "GUILD",
		"seeded templates and channel"
	)

	-- filling
	local vars = { event = "Deadmines", date = "Tue 12-02", time = "20:00" }
	check(
		An.Fill("{event} on {date} at {time}", vars)
			== "Deadmines on Tue 12-02 at 20:00",
		"placeholders are filled"
	)
	check(
		An.Fill("Needs: {needs}. {missing}", {})
			== "Needs: open spots. everyone",
		"missing data gets a plain fallback"
	)
	check(
		An.Fill("{unknown} stays", vars) == "{unknown} stays",
		"unknown names are left"
	)
	check(An.Fill(nil, vars) == "", "nil text is empty")

	-- splitting
	check(#An.Split("") == 0, "empty text has no lines")
	check(#An.Split("one\n\n two ") == 2, "line breaks kept, blanks dropped")
	local long = ("word "):rep(120)
	local parts = An.Split(long)
	local fits = true
	for _, p in ipairs(parts) do
		if #p > 250 then
			fits = false
		end
	end
	check(
		#parts == 3 and fits,
		"long text is cut at spaces into lines of 250 or less"
	)
	local solid = An.Split(("x"):rep(600))
	check(
		#solid == 3 and #solid[1] == 250,
		"text without spaces is cut at the limit"
	)
	check(
		table.concat(An.Split(("ab "):rep(200)), " "):gsub("%s", "")
			== ("ab"):rep(200),
		"no text is lost"
	)

	-- event details
	local info = {
		title = "Deadmines",
		time = { year = 2026, month = 12, monthDay = 2, hour = 20, minute = 0 },
	}
	local model = {
		counts = { yes = 5 },
		fit = ns.Signups.RoleFit(
			{ tank = 1, healer = 1, dps = 3 },
			{ tank = 1, healer = 0, dps = 2 }
		),
		notSignedUp = {},
	}
	for i = 1, 10 do
		model.notSignedUp[i] = { name = "N" .. i }
	end
	local v = An.EventVars(info, model, 0)
	check(v.event == "Deadmines" and v.time == "20:00", "event title and time")
	check(v.signups == "5 so far", "sign-up count")
	check(
		v.needs == "Tanks 1/1 - Healers 0/1 - DPS 2/3",
		"needs from the role fit"
	)
	check(
		v.missing == "N1, N2, N3, N4, N5, N6, N7, N8 and 2 more",
		"missing list is trimmed"
	)
	model.notSignedUp = {}
	check(An.EventVars(info, model, 0).missing == "nobody", "nobody missing")
	check(An.EventVars(nil, nil, 0).event == nil, "no event, no event details")

	-- sending
	local sentLines = {}
	An.transport = function(line, channel)
		sentLines[#sentLines + 1] = channel .. ":" .. line
		return true
	end
	local n, err = An.Send("   ", "GUILD")
	check(n == nil and err == "There is nothing to send.", "nothing to send")
	n, err = An.Send("hi", "WHISPER")
	check(
		n == nil and err == "Pick guild or officer chat.",
		"only two channels"
	)
	n = An.Send("first\nsecond", "OFFICER")
	check(
		n == 2 and #sentLines == 1 and An.OutboxSize() == 1,
		"the first line goes out on the click and the rest wait"
	)
	check(sentLines[1] == "OFFICER:first", "the first line is sent first")
	An.SendNext()
	check(
		sentLines[2] == "OFFICER:second",
		"the next click sends the next line"
	)
	check(An.status == "sent" and An.OutboxSize() == 0, "status says sent")
	check(not An.Pump(), "an empty outbox pumps nothing")
	An.transport = function()
		return false, "no channel"
	end
	An.Send("a\nb", "GUILD")
	An.Pump()
	check(
		An.status == "failed: no channel" and An.OutboxSize() == 0,
		"a failure clears the queue"
	)
	An.transport = nil

	-- channel and templates
	check(An.SetChannel("OFFICER") and An.Channel() == "OFFICER", "channel set")
	check(not An.SetChannel("SAY"), "other channels refused")
	check(
		An.SaveTemplate("reminder", "changed")
			and An.Template("reminder").text == "changed",
		"template saved"
	)
	check(not An.SaveTemplate("zzz", "x"), "missing template")
	An.ResetTemplates()
	check(
		An.Template("reminder").text:find("Reminder:", 1, true) ~= nil,
		"templates reset"
	)

	-- the panel
	V.Open(vars)
	check(GuildLedgerAnnounce.shown == true, "panel opens")
	check(V.GetState().templateId == "reminder", "first template is picked")
	check(
		V.Filled():find("Deadmines on Tue 12-02 at 20:00", 1, true) ~= nil,
		"panel fills the event in"
	)
	V.PickTemplate("missing")
	check(V.GetState().templateId == "missing", "template can be switched")
	An.SetChannel("GUILD")
	An.transport = function()
		return true
	end
	check(V.Send() ~= nil, "panel sends")
	V.Copy()
	check(GuildLedgerText.shown == true, "copy opens the text window")
	GuildLedgerText:Hide()
	An.transport = nil
	GuildLedgerAnnounce:Hide()
	SlashCmdList["GUILDLEDGER"]("announce")
	check(GuildLedgerAnnounce.shown == true, "/gl announce opens the composer")
	GuildLedgerAnnounce:Hide()
end
RunAnnounceTests()
