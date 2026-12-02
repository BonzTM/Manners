-- Fear Ward, asked for by the owner (issue 99). A priest's buff for others
-- (Buffs.lua, fearward) on Classic Era, Forever, Burning Crusade and Mists; retail
-- has no such spell. Off until it is ticked on Who to buff (optIn), then offered
-- to one tank of your group at a time (oneTarget: the tank role, or main tank in a
-- raid, and only while none of yours is on anybody in it), never to you
-- (neverSelf), never to a passer-by, and never while it cools down (cooldown:
-- Queue.lua, Affordable; Core.lua, ns.CoolingDown). Somebody in the group who asks
-- for it by name still gets it. Its ids left the favour-only list: another
-- priest's Fear Ward on you is a favour, thanked with the lines written for it
-- (gift). A Fear Ward added as a spell of your own is kept, not covered.
--
-- Every scenario name starts with "fearward:" so the mutations in
-- tests/mutations/fearward.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load

local WARD = 6346

local PARTY = { party1 = { "Gwen", "Hale" }, party2 = { "Bram", "Oake" } }
local STRANGER = { "Anna", "Aim" }

local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitInParty", "UnitInRaid", "C_Spell", "C_UnitAuras", "UnitClass" }

local function filed(pair)
	return Mock.surnames and (pair[1] .. " " .. pair[2]) or pair[1]
end

local function key(entry) return tostring(entry and entry.buff and entry.buff.key) end

local function has(text, part) return tostring(text):find(part, 1, true) ~= nil end

-- One session as a priest on opts.flavour (Forever) knowing opts.known (the
-- ward), the two party tokens in the group (party1 the tank unless opts.roles
-- says otherwise) and a passer-by on a nameplate. opts.wears is token -> true
-- for a member wearing your Fear Ward; opts.on ticks the switch; opts.self
-- turns Myself on.
local function session(scenario, opts, body)
	Mock.reset()
	Mock.setFlavour(opts.flavour or "camelot")
	Mock.class = "PRIEST"
	Mock.groupSize = 3
	Mock.roles = opts.roles or { party1 = "TANK" }
	local names = { nameplate1 = STRANGER }
	for token, pair in pairs(PARTY) do names[token] = pair end
	local restore = H.strangers(names)
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local wears = opts.wears or {}
	local ok, err = pcall(function()
		local known = {}
		for _, id in ipairs(opts.known or { WARD }) do known[id] = true end
		rawset(_G, "IsSpellKnown", function(id) return known[id] == true end)
		rawset(_G, "IsPlayerSpell", function(id) return known[id] == true end)
		-- Everybody else is a mage: a priest asking a priest for it is no ask
		-- (Requests.lua, AskedFor).
		rawset(_G, "UnitClass", function(unit)
			if unit == "player" then return saved.UnitClass(unit) end
			return "Mage", "MAGE", 8
		end)
		rawset(_G, "UnitInParty", function(unit)
			return type(unit) == "string" and unit:find("^party%d") ~= nil
		end)
		local baseSpell = C_Spell
		rawset(_G, "C_Spell", setmetatable({
			GetSpellName = function(id) if id == WARD then return opts.spellName or "Fear Ward" end return baseSpell.GetSpellName(id) end,
			-- The client answers usable, with mana (the mock has no such call).
			IsSpellUsable = function() return true, false end,
			GetSpellIDForSpellIdentifier = function(t) if t == "Fear Ward" then return WARD end return tonumber(t) end,
			GetSpellInfo = function(t)
				local id = tonumber(t) or (t == "Fear Ward" and WARD) or nil
				if not id then return nil end
				return { name = id == WARD and "Fear Ward" or baseSpell.GetSpellName(id), spellID = id, iconID = 135932 }
			end,
		}, { __index = baseSpell }))
		local baseAuras = C_UnitAuras
		rawset(_G, "C_UnitAuras", setmetatable({
			GetUnitAuraBySpellID = function(unit, id)
				if id == WARD and wears[unit] then
					return { spellId = id, expirationTime = Mock.now + 120, duration = 180, sourceUnit = "player" }
				end
				return nil
			end,
		}, { __index = baseAuras }))
		local ns = load(scenario)
		if not ns then return end
		H.freshPrompt(ns, scenario)
		local db = ns.db.profile
		db.sources.strangers = true
		db.sources.group = true
		db.sources.asked = true
		db.sources.self = opts.self == true
		if opts.on then db.buff.optIn.fearward = true end
		ns.Guard("probe", ns.ProbeCapabilities)
		body(ns)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- What the queue offers each name, by buff key.
local function offers(ns)
	Mock.advance(4)
	for token in pairs(PARTY) do
		local guid = ns.plain(UnitGUID(token))
		if guid and ns.ForgetUnitAuras then ns.ForgetUnitAuras(guid) end
	end
	local out = {}
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.reason ~= "self" then out[entry.name] = entry.buff and entry.buff.key end
	end
	return out
end

-- ------------------------------------------------------------------ the switch
do
	local scenario = "fearward: off by default, nobody is offered it"
	session(scenario, {}, function(ns)
		if next(ns.db.profile.buff.optIn) ~= nil then fail(scenario, "a new profile has something switched on") end
		local out = offers(ns)
		if out[filed(PARTY.party1)] then
			fail(scenario, "with the switch untouched, the tank was offered " .. tostring(out[filed(PARTY.party1)]))
		end
		local control = H.findOption(ns.optionsTable, "offer_fearward")
		if not control then
			fail(scenario, "Who to buff has no switch for Fear Ward")
			return
		end
		local info = { "who", "offer_fearward" }
		if control.get(info) then fail(scenario, "the switch reads ticked on a new profile") end
		control.set(info, true)
		if ns.db.profile.buff.optIn.fearward ~= true or not control.get(info) then
			fail(scenario, "ticked, the switch kept " .. tostring(ns.db.profile.buff.optIn.fearward))
		end
		local name = type(control.name) == "function" and control.name() or control.name
		if not has(name, "your group only") then
			fail(scenario, "the switch does not say it is for your group only: " .. tostring(name))
		end
		local desc = type(control.desc) == "function" and control.desc() or control.desc
		if not has(desc, "cools down") then fail(scenario, "the switch's help does not name the cooldown: " .. tostring(desc)) end
		control.set(info, false)
		if next(ns.db.profile.buff.optIn) ~= nil then fail(scenario, "unticked, a key was left behind") end
	end)
end

-- ------------------------------------------------------------------ who
do
	local scenario = "fearward: ticked, the tank of your group is offered it and nobody else"
	session(scenario, { on = true, self = true }, function(ns)
		local out = offers(ns)
		if out[filed(PARTY.party1)] ~= "fearward" then
			fail(scenario, "SKIPPED -- the tank is offered " .. tostring(out[filed(PARTY.party1)]) .. " with the switch on")
			return
		end
		if out[filed(PARTY.party2)] then
			fail(scenario, "a member who is no tank was offered " .. tostring(out[filed(PARTY.party2)]))
		end
		if out[filed(STRANGER)] then
			fail(scenario, "a passer-by was offered " .. tostring(out[filed(STRANGER)]))
		end
		for _, entry in ipairs(ns.BuildQueue()) do
			if entry.reason == "self" and key(entry) == "fearward" then
				fail(scenario, "Myself offered you Fear Ward")
			end
		end
		if not ns.OnlyReachesGroup() then
			fail(scenario, "with Fear Ward his only buff, Manners says a priest reaches passers-by")
		end
	end)
end

do
	local scenario = "fearward: one target only: while yours is on a member, nobody else is offered it"
	local wears = {}
	session(scenario, { on = true, wears = wears }, function(ns)
		local out = offers(ns)
		if out[filed(PARTY.party1)] ~= "fearward" then
			fail(scenario, "SKIPPED -- the tank is not offered it with yours on nobody")
			return
		end
		wears.party2 = true
		out = offers(ns)
		if out[filed(PARTY.party1)] then
			fail(scenario, "yours is on party2 and the tank was offered " .. tostring(out[filed(PARTY.party1)]))
		end
		if out[filed(PARTY.party2)] == "fearward" then
			fail(scenario, "yours is on party2 and he was offered it again")
		end
		wears.party2 = nil
		out = offers(ns)
		if out[filed(PARTY.party1)] ~= "fearward" then
			fail(scenario, "with yours gone, the tank was offered " .. tostring(out[filed(PARTY.party1)]))
		end
	end)
end

-- ------------------------------------------------------------------ the cooldown
do
	local scenario = "fearward: never offered while it cools down"
	session(scenario, { on = true }, function(ns)
		Mock.spellCooldowns = { [WARD] = { startTime = Mock.now, duration = 30, isActive = true } }
		local out = offers(ns)
		if out[filed(PARTY.party1)] then
			fail(scenario, "the tank was offered Fear Ward while it cools down: " .. tostring(out[filed(PARTY.party1)]))
		end
		-- And a request by name is not answered either.
		ns.addon.CHAT_MSG_PARTY(ns.addon, "CHAT_MSG_PARTY", "fear ward pls", filed(PARTY.party2), "Common", "", "", "",
			0, 0, "", 0, 1, "Player-1-party2")
		out = offers(ns)
		if out[filed(PARTY.party2)] then
			fail(scenario, "a member who asked was offered Fear Ward while it cools down")
		end
		if not (ns.CoolingDown(WARD)) then fail(scenario, "ns.CoolingDown says it is ready") end
		Mock.advance(40)
		if ns.CoolingDown(WARD) then fail(scenario, "ns.CoolingDown says it is cooling after it ended") end
		out = offers(ns)
		if out[filed(PARTY.party1)] ~= "fearward" then
			fail(scenario, "after the cooldown the tank was offered " .. tostring(out[filed(PARTY.party1)]))
		end
		-- A cooldown no longer than the global one is no cooldown.
		Mock.spellCooldowns = { [WARD] = { startTime = Mock.now, duration = 1.5, isActive = true } }
		if ns.CoolingDown(WARD) then fail(scenario, "the global cooldown held Fear Ward back") end
		Mock.spellCooldowns = { [WARD] = { startTime = Mock.now, duration = 300, isActive = true } }
		if not ns.CoolingDown(WARD) then fail(scenario, "a five-minute cooldown was not read as cooling down") end
	end)
end

-- ------------------------------------------------------------------ asked for
do
	local scenario = "fearward: a group member who asks by name is offered it; a passer-by is not"
	-- The client's own name for the spell is something else here, so that it is the
	-- name Manners knows it by that is asked for (Requests.lua, ASK_NAMES).
	session(scenario, { on = true, roles = {}, spellName = "Ward of Fear" }, function(ns)
		local out = offers(ns)
		if out[filed(PARTY.party2)] then
			fail(scenario, "SKIPPED -- with no tank, a member was offered " .. tostring(out[filed(PARTY.party2)]))
			return
		end
		ns.addon.CHAT_MSG_PARTY(ns.addon, "CHAT_MSG_PARTY", "buff pls", filed(PARTY.party2), "Common", "", "", "",
			0, 0, "", 0, 1, "Player-1-party2")
		out = offers(ns)
		if out[filed(PARTY.party2)] == "fearward" then
			fail(scenario, "\"buff pls\" was answered with Fear Ward")
		end
		ns.addon.CHAT_MSG_PARTY(ns.addon, "CHAT_MSG_PARTY", "fear ward pls", filed(PARTY.party2), "Common", "", "", "",
			0, 0, "", 0, 1, "Player-1-party2")
		out = offers(ns)
		if out[filed(PARTY.party2)] ~= "fearward" then
			fail(scenario, "a member who asked for Fear Ward by name was offered " .. tostring(out[filed(PARTY.party2)]))
		end
		ns.addon.CHAT_MSG_SAY(ns.addon, "CHAT_MSG_SAY", "fear ward pls", filed(STRANGER), "Common", "", "", "",
			0, 0, "", 0, 2, "Player-1-nameplate1")
		out = offers(ns)
		if out[filed(STRANGER)] then
			fail(scenario, "a passer-by who asked was offered " .. tostring(out[filed(STRANGER)]))
		end
	end)
end

-- ------------------------------------------------------------------ the favour
do
	local scenario = "fearward: a Fear Ward from another priest is still a favour"
	Mock.reset()
	local undo = H.strangers({ nameplate1 = STRANGER })
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		H.freshPrompt(ns, scenario)
		H.primeAuras(ns)
		if not (ns.ALL_BUFF_IDS[WARD] and ns.BUFF_BY_ID[WARD] and ns.BUFF_BY_ID[WARD].key == "fearward") then
			fail(scenario, "Fear Ward is not filed under the priest's fearward buff")
		end
		for _, id in ipairs(ns.FAVOUR_ONLY_IDS or {}) do
			if id == WARD then fail(scenario, "Fear Ward is still on the favour-only list") end
		end
		H.favourFrom(ns, "nameplate1", WARD, 4401)
		if not ns.owed[filed(STRANGER)] then
			fail(scenario, "Anna's Fear Ward was taken for nobody's favour: no 'buffed you', no debt")
		end
		local owed = ns.owed
		ns.owed = { Bram = { spell = WARD } }
		local gift = ns.InCharacter.GiftKey({ name = "Bram" })
		ns.owed = owed
		if gift ~= "fearward" then
			fail(scenario, "its favour is thanked with the lines of " .. tostring(gift) .. ", not Fear Ward's")
		end
	end)
	undo()
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- ------------------------------------------------------------------ a spell of your own
do
	local scenario = "fearward: an own-spell Fear Ward is kept, not covered"
	session(scenario, { on = true }, function(ns)
		local add = H.findOption(ns.optionsTable, "ownSpellAdd")
		if not add then fail(scenario, "SKIPPED -- no box to add a spell of your own") return end
		add.set({ "ownSpellAdd" }, "6346")
		local line = tostring(ns.OwnSpells.Said())
		if has(line, "on your list already") or has(line, "already") or not has(line, "Added") then
			fail(scenario, "Fear Ward as a spell of your own was refused as covered: " .. line)
		end
		local list = ns.db.char.ownSpells or {}
		if not (list[1] and list[1].id == WARD) then fail(scenario, "it is not on the list") end
		add.set({ "ownSpellAdd" }, "Fear Ward")
		line = tostring(ns.OwnSpells.Said())
		if has(line, "Manners already") or has(line, "Who to buff") then
			fail(scenario, "Fear Ward by name was refused as covered by Who to buff: " .. line)
		end
	end)
end

-- ------------------------------------------------------------------ the clients
do
	local scenario = "fearward: on Classic Era, Burning Crusade and Mists too"
	local want = { camelot = { 20, 180 }, vanilla = { 20, 600 }, tbc = { 20, 180 }, mists = { 54, 180 } }
	for _, client in ipairs({ "camelot", "vanilla", "tbc", "mists", "mainline" }) do
		Mock.reset()
		Mock.setFlavour(client)
		Mock.class = "PRIEST"
		local ns = load(scenario)
		if ns then
			local buff = ns.FindBuff("PRIEST", "fearward")
			if client == "mainline" then
				if buff then fail(scenario, "retail has a Fear Ward for others") end
			elseif not buff then
				fail(scenario, client .. "'s priest has no Fear Ward for others")
			else
				if table.concat(buff.ranks, ",") ~= "6346" then fail(scenario, client .. ": ranks " .. table.concat(buff.ranks, ",")) end
				if not (buff.optIn and buff.oneTarget and buff.neverSelf and buff.cooldown) then
					fail(scenario, client .. ": not off until ticked, one target, never on yourself, with its cooldown")
				end
				if ns.BUFF_BY_ID[WARD] ~= buff then fail(scenario, client .. ": 6346 is not filed under it") end
				if ns.RankLevel(WARD) ~= want[client][1] then
					fail(scenario, client .. ": learned at " .. tostring(ns.RankLevel(WARD)) .. ", not " .. want[client][1])
				end
				if ns.SPELL_SECONDS[WARD] ~= want[client][2] then
					fail(scenario, client .. ": lasts " .. tostring(ns.SPELL_SECONDS[WARD]) .. ", not " .. want[client][2])
				end
			end
		end
		Mock.reset()
		if client ~= "mainline" and client ~= "camelot" then
			session(scenario, { flavour = client, on = true }, function(ns2)
				local out = offers(ns2)
				if out[filed(PARTY.party1)] ~= "fearward" then
					fail(scenario, client .. ": the tank was offered " .. tostring(out[filed(PARTY.party1)]))
				end
				if out[filed(PARTY.party2)] then
					fail(scenario, client .. ": a member who is no tank was offered " .. tostring(out[filed(PARTY.party2)]))
				end
			end)
		end
	end
end
