-- Announcements: message templates filled with an event's details and sent
-- to guild or officer chat, one line per click (the game blocks addons from
-- sending chat any other way).
local _, GL = ...

local Announce = {}
GL.Announce = Announce

Announce.LINE_MAX = 250
Announce.CHANNELS = { "GUILD", "OFFICER" }
Announce.CHANNEL_LABELS = { GUILD = "Guild", OFFICER = "Officers" }
Announce.PLACEHOLDERS =
	{ "event", "date", "time", "needs", "signups", "missing", "guild" }

Announce.DEFAULT_TEMPLATES = {
	{
		id = "reminder",
		name = "Event reminder",
		text = "Reminder: {event} on {date} at {time}. Needs: {needs}. "
			.. "Signed up so far: {signups}. Please answer on the calendar.",
	},
	{
		id = "missing",
		name = "Waiting for answers",
		text = "{event}: still waiting to hear from {missing}. "
			.. "Please answer the calendar invite when you can.",
	},
	{
		id = "recruiting",
		name = "New event",
		text = "New event: {event} on {date} at {time}. To register, open the "
			.. "in-game calendar, click the event and press Sign Up "
			.. "(or Tentative). Needs: {needs}.",
	},
}

local MISSING_SHOWN = 8

-- "untested", "sent" or "failed: reason"; shown in the composer.
Announce.status = "untested"
-- function(line, channel) -> ok, err. Replaced in the tests.
Announce.transport = nil

local events = GL.Util.Events()
local outbox = {}

local function store()
	return GL.db.announce
end

local fire = events.fire

-- Register a function that runs when templates, channel or status change.
Announce.Subscribe = events.Subscribe

function Announce.Templates()
	return store().templates
end

function Announce.Template(id)
	for _, t in ipairs(store().templates) do
		if t.id == id then
			return t
		end
	end
	return nil
end

function Announce.SaveTemplate(id, text)
	local t = Announce.Template(id)
	if not t then
		return false
	end
	t.text = tostring(text or "")
	fire()
	return true
end

function Announce.ResetTemplates()
	local list = {}
	for i, t in ipairs(Announce.DEFAULT_TEMPLATES) do
		list[i] = { id = t.id, name = t.name, text = t.text }
	end
	store().templates = list
	fire()
end

function Announce.Channel()
	return store().channel
end

function Announce.SetChannel(channel)
	if channel ~= "GUILD" and channel ~= "OFFICER" then
		return false
	end
	store().channel = channel
	fire()
	return true
end

------------------------------------------------------------------------
-- Filling and splitting
------------------------------------------------------------------------

-- Details for the placeholders. info: title, time ({year, month, monthDay,
-- hour, minute}); model: a Signups.Build result (or nil); offset: seconds
-- between server and local time. Anything unknown is left out.
function Announce.EventVars(info, model, offset)
	local vars = {}
	local guildName = GetGuildInfo and GetGuildInfo("player")
	if guildName then
		vars.guild = guildName
	end
	if info then
		vars.event = info.title
		local wall = GL.Schedule.WallFromInfo(info.time)
		if wall then
			vars.date = GL.Schedule.DateText(wall)
			vars.time = GL.Schedule.TimeText(wall, offset)
		end
	end
	if model then
		if model.fit then
			vars.needs = GL.Signups.FitText(model.fit)
		end
		vars.signups = tostring(model.counts.yes) .. " so far"
		local names = {}
		for i = 1, math.min(MISSING_SHOWN, #model.notSignedUp) do
			names[i] = model.notSignedUp[i].name
		end
		if #names > 0 then
			vars.missing = table.concat(names, ", ")
			if #model.notSignedUp > MISSING_SHOWN then
				vars.missing = vars.missing
					.. string.format(
						" and %d more",
						#model.notSignedUp - MISSING_SHOWN
					)
			end
		else
			vars.missing = "nobody"
		end
	end
	return vars
end

local FALLBACKS = {
	event = "the event",
	date = "the date",
	time = "the time",
	needs = "open spots",
	signups = "some",
	missing = "everyone",
	guild = "our guild",
}

-- Replaces {placeholders}. Unknown names are left as typed; known ones with
-- no data get a plain fallback.
function Announce.Fill(text, vars)
	vars = vars or {}
	return (
		tostring(text or ""):gsub("{(%w+)}", function(name)
			if vars[name] and vars[name] ~= "" then
				return vars[name]
			end
			return FALLBACKS[name]
		end)
	)
end

-- Cuts text into chat lines of at most LINE_MAX characters. Line breaks in
-- the text are kept; long lines break at spaces.
function Announce.Split(text, max)
	max = max or Announce.LINE_MAX
	local out = {}
	local function add(line)
		line = line:gsub("^%s+", ""):gsub("%s+$", "")
		if line ~= "" then
			out[#out + 1] = line
		end
	end
	for paragraph in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
		local rest = paragraph
		while #rest > max do
			local cut = rest:sub(1, max):match("^.*()%s") or max
			if cut < 2 then
				cut = max
			end
			add(rest:sub(1, cut))
			rest = rest:sub(cut + 1)
		end
		add(rest)
	end
	return out
end

------------------------------------------------------------------------
-- Sending
------------------------------------------------------------------------

local function defaultTransport(line, channel)
	-- Newer clients only have the C_ChatInfo version.
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not send then
		return false, "chat is not available"
	end
	local ok, err = pcall(send, line, channel)
	if not ok then
		return false, tostring(err)
	end
	return true
end

-- Queues the filled text for the channel. Returns the number of lines, or
-- nil and a message.
function Announce.Send(text, channel)
	channel = channel or Announce.Channel()
	if channel ~= "GUILD" and channel ~= "OFFICER" then
		return nil, "Pick guild or officer chat."
	end
	local lines = Announce.Split(text)
	if #lines == 0 then
		return nil, "There is nothing to send."
	end
	if channel == "GUILD" and not (IsInGuild and IsInGuild()) then
		return nil, "You are not in a guild."
	end
	for _, line in ipairs(lines) do
		outbox[#outbox + 1] = { line = line, channel = channel }
	end
	Announce.status = "sending"
	-- The first line goes out on the click itself; the rest wait for clicks.
	Announce.Pump()
	fire()
	return #lines
end

function Announce.OutboxSize()
	return #outbox
end

-- Sends the next queued line. Called about once a second.
function Announce.Pump()
	local item = table.remove(outbox, 1)
	if not item then
		return false
	end
	local ok, err = (Announce.transport or defaultTransport)(
		item.line,
		item.channel
	)
	if not ok then
		outbox = {}
		Announce.status = "failed: " .. tostring(err)
	elseif #outbox == 0 then
		Announce.status = "sent"
	end
	fire()
	return ok
end

-- The game only lets an addon send chat from a click ("Interface action
-- failed because of an AddOn" otherwise), so nothing is sent on a timer: the
-- first line goes out on the Send click and each further line needs another
-- click (Announce.SendNext).
-- The first wording of the "recruiting" template, so a saved copy that was
-- never edited can be upgraded to the current one.
local OLD_RECRUITING = "{guild} is recruiting. We run {event} on {date}. "
	.. "Looking for: {needs}. Whisper an officer if you are interested."

function Announce.Init()
	Announce.frame = CreateFrame("Frame")
	local current
	for _, t in ipairs(Announce.DEFAULT_TEMPLATES) do
		if t.id == "recruiting" then
			current = t
		end
	end
	for _, t in ipairs(store().templates or {}) do
		if t.id == "recruiting" and t.text == OLD_RECRUITING and current then
			t.name, t.text = current.name, current.text
		end
	end
end

-- Forgets lines still waiting.
function Announce.Clear()
	outbox = {}
	fire()
end

-- Sends the next waiting line. Call it from a click.
function Announce.SendNext()
	return Announce.Pump()
end
