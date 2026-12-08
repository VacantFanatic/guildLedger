-- Support report: /gl report gathers what is needed to diagnose a problem
-- into one block to copy. It holds no character, guild or member names.
local _, GL = ...

local Report = {}
GL.Report = Report

local MAX_ERRORS = 5
local errors = {}

-- Called by UI.Guard for every error a panel catches.
function Report.Note(name, err)
	errors[#errors + 1] = tostring(name) .. ": " .. tostring(err)
	while #errors > MAX_ERRORS do
		table.remove(errors, 1)
	end
end

function Report.Errors()
	return errors
end

local CALENDAR_APIS = {
	"OpenEvent",
	"CloseEvent",
	"EventCanEdit",
	"UpdateEvent",
	"CanAddEvent",
	"CreateGuildSignUpEvent",
	"EventSignUp",
	"EventTentative",
	"EventDecline",
	"GetNumGuildEvents",
}

local function yesNo(value)
	return value and "yes" or "no"
end

local function calendarLines()
	local out = {}
	for _, name in ipairs(CALENDAR_APIS) do
		local present = C_Calendar and type(C_Calendar[name]) == "function"
		out[#out + 1] = string.format("  %-24s %s", name, yesNo(present))
	end
	return out
end

local function rankLine()
	local ok, _, rankName, rankIndex = pcall(GetGuildInfo, "player")
	if ok and rankIndex then
		return string.format("Rank: %s (index %d)", rankName or "?", rankIndex)
	end
	return "Rank: unknown"
end

local function featureLines()
	local out = {}
	local names = {}
	for key in pairs(GL.Permissions.FEATURES) do
		names[#names + 1] = key
	end
	table.sort(names)
	for _, key in ipairs(names) do
		out[#out + 1] =
			string.format("  %-14s %s", key, yesNo(GL.Permissions.Can(key)))
	end
	return out
end

-- The report as a list of lines.
function Report.Lines()
	local s = GL.Settings.Get()
	local build = select(4, GetBuildInfo())
	local lines = {
		"GuildLedger " .. tostring(GL.version),
		"Interface " .. tostring(build),
		"In a guild: " .. yesNo(IsInGuild()),
		rankLine(),
		"Rank hiding: " .. yesNo(GL.Permissions.Enabled()),
		string.format(
			"Settings: font %s, text %s, headings %s, windows %s, opacity %s, shift to move %s",
			tostring(s.font),
			tostring(s.textScale),
			tostring(s.headingScale),
			tostring(s.windowScale),
			tostring(s.opacity),
			yesNo(s.shiftToMove)
		),
		"Activity days waiting to sync: " .. GL.Activity.PendingDays(),
		"Calendar APIs:",
	}
	for _, l in ipairs(calendarLines()) do
		lines[#lines + 1] = l
	end
	lines[#lines + 1] = "Features this character can use:"
	for _, l in ipairs(featureLines()) do
		lines[#lines + 1] = l
	end
	lines[#lines + 1] = "Recent errors (" .. #errors .. "):"
	if #errors == 0 then
		lines[#lines + 1] = "  none"
	end
	for _, e in ipairs(errors) do
		lines[#lines + 1] = "  " .. e
	end
	return lines
end

function Report.Open()
	return GL.UI.OpenTextWindow(
		"Support report",
		{ { key = "report", label = "Report" } },
		function()
			local lines = Report.Lines()
			return table.concat(lines, "\n"), #lines
		end
	)
end
