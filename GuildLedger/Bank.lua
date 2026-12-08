-- Guild bank: the balance, the money and item logs, who contributed, and
-- sharing the balance. Everything here is what a player saw at the bank, so
-- it carries the time it was captured. Stored in GuildLedgerDB.bank:
--   money, moneyAt, seenBy ("me" or "them"), tabs = { {name} },
--   snaps[day] = balance, log[] = entries, logKeys[key] = true
-- Message M (prefix GuildLedgerEco): money at. Only officers' are trusted.
local _, GL = ...

local Comm = GL.Comm
local Craft = GL.Craft
local Prices = GL.Prices

local Bank = {}
GL.Bank = Bank

local DAY, HOUR = 86400, 3600
local MAX_LOG = 500
local LOGIN_DELAY = 15
local ch = Craft.Channel()

local function store()
	local b = GL.db.bank or {}
	GL.db.bank = b
	b.money = b.money or 0
	b.moneyAt = b.moneyAt or 0
	b.tabs = b.tabs or {}
	b.snaps = b.snaps or {}
	b.log = b.log or {}
	b.logKeys = b.logKeys or {}
	return b
end

local events = GL.Util.Events()
Bank.Subscribe = events.Subscribe

function Bank.Reset() end

local function now()
	return time()
end

function Bank.Balance()
	return store().money
end

function Bank.BalanceAt()
	return store().moneyAt
end

------------------------------------------------------------------------
-- Balance
------------------------------------------------------------------------

local function remember(money, at)
	local b = store()
	b.money, b.moneyAt = money, at
	b.snaps[math.floor(at / DAY)] = money
end

-- Reads the balance and tab names while the bank is open.
function Bank.Capture(at)
	at = at or now()
	if not GetGuildBankMoney then
		return
	end
	remember(GetGuildBankMoney() or 0, at)
	local b = store()
	b.seenBy = "me"
	b.tabs = {}
	for i = 1, GetNumGuildBankTabs and GetNumGuildBankTabs() or 0 do
		local name = GetGuildBankTabInfo(i)
		b.tabs[i] = { name = name or ("Tab " .. i) }
	end
	events.fire()
end

-- Gold gained (or lost) over the last `days`, from daily snapshots; nil
-- when no snapshot is old enough to compare with.
function Bank.NetChange(days, at)
	at = at or now()
	local b = store()
	local today = math.floor(at / DAY)
	local best
	for day, money in pairs(b.snaps) do
		local age = today - day
		if age >= days and age <= days * 2 then
			if not best or day > best.day then
				best = { day = day, money = money }
			end
		end
	end
	return best and (b.money - best.money) or nil
end

------------------------------------------------------------------------
-- Logs
------------------------------------------------------------------------

local function when(at, years, months, days, hours)
	local ago = (((years or 0) * 365 + (months or 0) * 30 + (days or 0)) * 24)
		+ (hours or 0)
	return math.floor((at - ago * HOUR) / HOUR) * HOUR
end

-- Adds an entry once. The log gives hours, not minutes, so the hour either
-- side counts as the same line; identical lines in one pass are numbered.
local function addEntry(entry, base, seen, bucket)
	seen[base] = (seen[base] or 0) + 1
	local b = store()
	for _, shift in ipairs({ 0, -HOUR, HOUR }) do
		local key = base .. "@" .. (bucket + shift) .. "#" .. seen[base]
		if b.logKeys[key] then
			return false
		end
	end
	entry.key = base .. "@" .. bucket .. "#" .. seen[base]
	b.logKeys[entry.key] = true
	b.log[#b.log + 1] = entry
	return true
end

local function itemName(link)
	return link and link:match("%[(.-)%]") or "an item"
end

-- Reads the money log and every tab's item log. Returns lines added.
function Bank.CaptureLogs(at)
	at = at or now()
	local added, seen = 0, {}
	for i = 1, GetNumGuildBankMoneyTransactions and GetNumGuildBankMoneyTransactions() or 0 do
		local kind, name, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
		local bucket = when(at, y, mo, d, h)
		local base = table.concat({ "m", kind, name or "?", amount or 0 }, "|")
		local entry = {
			at = bucket,
			kind = kind,
			name = name or "?",
			amount = amount or 0,
			money = true,
		}
		if addEntry(entry, base, seen, bucket) then
			added = added + 1
		end
	end
	for tab = 1, GetNumGuildBankTabs and GetNumGuildBankTabs() or 0 do
		for i = 1, GetNumGuildBankTransactions(tab) or 0 do
			local kind, name, link, count, _, _, y, mo, d, h =
				GetGuildBankTransaction(tab, i)
			local bucket = when(at, y, mo, d, h)
			local itemID = Craft.ParseItemID(link) or 0
			local base = table.concat(
				{ "i", kind, name or "?", itemID, count or 1, tab },
				"|"
			)
			local entry = {
				at = bucket,
				kind = kind,
				name = name or "?",
				itemID = itemID,
				itemName = itemName(link),
				count = count or 1,
				tab = tab,
			}
			if addEntry(entry, base, seen, bucket) then
				added = added + 1
			end
		end
	end
	local b = store()
	table.sort(b.log, function(x, y)
		return x.at > y.at
	end)
	while #b.log > MAX_LOG do
		local gone = table.remove(b.log)
		b.logKeys[gone.key] = nil
	end
	if added > 0 then
		events.fire()
	end
	return added
end

local VERBS = {
	deposit = "Deposited",
	withdraw = "Withdrew",
	repair = "Paid for repairs",
	withdrawForTab = "Bought a bank tab",
	buyTab = "Bought a bank tab",
	depositSummary = "Deposited",
}

local function describe(e)
	local verb = VERBS[e.kind] or e.kind
	if e.money then
		return verb .. " " .. Prices.Money(e.amount)
	end
	return string.format("%s %s x%d", verb, e.itemName, e.count)
end

-- The log, newest first, narrowed by a name or words in the line.
function Bank.LogRows(filter)
	local needle = (filter or ""):lower()
	local out = {}
	for _, e in ipairs(store().log) do
		local text = describe(e)
		if
			needle == ""
			or e.name:lower():find(needle, 1, true)
			or text:lower():find(needle, 1, true)
		then
			out[#out + 1] = {
				at = e.at,
				name = e.name,
				kind = e.kind,
				amount = e.amount,
				money = e.money,
				text = text,
			}
		end
	end
	table.sort(out, function(a, b)
		return a.at > b.at
	end)
	return out
end

-- Gold in and out per member, best depositors first.
function Bank.Contributors()
	local by = {}
	for _, e in ipairs(store().log) do
		if e.money then
			local c = by[e.name]
				or { name = e.name, deposited = 0, withdrawn = 0 }
			by[e.name] = c
			if e.kind == "deposit" or e.kind == "depositSummary" then
				c.deposited = c.deposited + e.amount
			elseif e.kind == "withdraw" or e.kind == "repair" then
				c.withdrawn = c.withdrawn + e.amount
			end
		end
	end
	local out = {}
	for _, c in pairs(by) do
		out[#out + 1] = c
	end
	table.sort(out, function(a, b)
		if a.deposited ~= b.deposited then
			return a.deposited > b.deposited
		end
		return a.name < b.name
	end)
	return out
end

------------------------------------------------------------------------
-- Sharing the balance
------------------------------------------------------------------------

-- Shares the balance when I saw it at the bank myself.
function Bank.Announce()
	local b = store()
	if b.seenBy == "me" and b.moneyAt > 0 then
		ch.Send(Comm.Pack("M", b.money, b.moneyAt))
	end
end

ch.On("M", function(f, sender)
	local money, stamp = tonumber(f[2]), tonumber(f[3])
	if not (money and stamp) or stamp > now() + 300 then
		return
	end
	local guid = Craft.GuidOf(sender)
	if not (guid and GL.Polls.IsOfficer(guid)) then
		return
	end
	if stamp <= store().moneyAt then
		return
	end
	remember(money, stamp)
	store().seenBy = "them"
	events.fire()
end)

------------------------------------------------------------------------
-- Items in the bank (kept on this machine only)
------------------------------------------------------------------------

local SLOTS = 98

local function itemId(link)
	local id = type(link) == "string" and link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

-- Reads every tab's slots while the bank is open. A tab that returns no
-- items has probably not loaded yet, so it keeps what was seen before.
-- Returns how many filled slots were read.
function Bank.CaptureItems(at)
	if not (GetNumGuildBankTabs and GetGuildBankItemLink) then
		return 0
	end
	local b = store()
	b.itemTabs, b.itemNames = b.itemTabs or {}, b.itemNames or {}
	local read = 0
	for tab = 1, GetNumGuildBankTabs() do
		if QueryGuildBankTab then
			pcall(QueryGuildBankTab, tab)
		end
		local found = {}
		for slot = 1, SLOTS do
			local link = GetGuildBankItemLink(tab, slot)
			local id = itemId(link)
			if id then
				local count = 1
				if GetGuildBankItemInfo then
					local ok, _, n = pcall(GetGuildBankItemInfo, tab, slot)
					count = ok and tonumber(n) or 1
				end
				found[id] = (found[id] or 0) + count
				b.itemNames[id] = link:match("%[(.-)%]") or b.itemNames[id]
				read = read + 1
			end
		end
		if next(found) then
			b.itemTabs[tab] = found
		end
	end
	if read > 0 then
		b.itemsAt = at or now()
		events.fire()
	end
	return read
end

function Bank.ItemsAt()
	return store().itemsAt or 0
end

-- { [itemID] = { n, tabs = { [tab] = n }, name } } over every tab seen.
function Bank.ItemTotals()
	local b = store()
	local out = {}
	for tab, items in pairs(b.itemTabs or {}) do
		for id, n in pairs(items) do
			local t = out[id]
			if not t then
				t = { n = 0, tabs = {}, name = (b.itemNames or {})[id] }
				out[id] = t
			end
			t.n = t.n + n
			t.tabs[tab] = n
		end
	end
	return out
end

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------

local function queryLogs()
	local tabs = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
	if QueryGuildBankLog then
		for tab = 1, tabs do
			pcall(QueryGuildBankLog, tab)
		end
		pcall(QueryGuildBankLog, (MAX_GUILDBANK_TABS or 8) + 1)
	end
end

function Bank.Init()
	local frame = CreateFrame("Frame")
	for _, e in ipairs({
		"GUILDBANKFRAME_OPENED",
		"GUILDBANKLOG_UPDATE",
		"GUILDBANKBAGSLOTS_CHANGED",
		"GUILDBANK_UPDATE_MONEY",
		"PLAYER_ENTERING_WORLD",
	}) do
		frame:RegisterEvent(e)
	end
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(LOGIN_DELAY, Bank.Announce)
		elseif event == "GUILDBANKFRAME_OPENED" then
			Bank.Capture()
			queryLogs()
			Bank.CaptureItems()
			Bank.Announce()
		elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
			Bank.CaptureItems()
		elseif event == "GUILDBANKLOG_UPDATE" then
			Bank.CaptureLogs()
		else
			Bank.Capture()
			Bank.Announce()
		end
	end)
	Bank.frame = frame
end
