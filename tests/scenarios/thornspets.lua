-- Thorns, not to hunters and warlocks with their pet out (issue 98). A player
-- asked for Thorns to stay off a hunter or a warlock whose pet takes the hits.
-- A switch under Offer to (buff.notPetOut; Who to buff, "who.notPetOut_<key>")
-- holds a buff of the tankChoice kind off a hunter or a warlock of your group
-- while their pet is out (partyNpet / raidNpet exists). Outside the group no
-- pet can be read, so a passer-by is offered it as Offer to says; somebody who
-- asks by name is offered it, and your target, under Also offer to my target,
-- too.
--
-- Every scenario name starts with "thornspets:" so the mutations in
-- tests/mutations/thornspets.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load

-- Gwen hunts with a pet, Bram is a warlock with a pet, Cora hunts with none,
-- Dale is a priest whose pet token exists all the same. Anna is a hunter
-- passing by. Target is Gwen.
local PARTY = {
	party1 = { "Gwen", "Hale" },
	party2 = { "Bram", "Oake" },
	party3 = { "Cora", "Vell" },
	party4 = { "Dale", "Pike" },
}
local STRANGER = { "Anna", "Aim" }
local PETS = {
	partypet1 = { "Rex" },
	partypet2 = { "Imp" },
	partypet4 = { "Mew" },
}
local CLASSES = {
	party1 = "HUNTER", party2 = "WARLOCK", party3 = "HUNTER", party4 = "PRIEST",
	nameplate1 = "HUNTER", target = "HUNTER",
}

local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitInParty", "UnitInRaid", "C_Spell", "UnitClass" }

local function filed(pair)
	return Mock.surnames and (pair[1] .. " " .. pair[2]) or pair[1]
end

-- One session as a druid knowing Mark of the Wild and Thorns, everybody
-- wearing Mark of the Wild (so Thorns is what is missing), `opts.setup(ns)`
-- run on the profile, then body(ns).
local function session(scenario, opts, body)
	Mock.reset()
	Mock.class = "DRUID"
	Mock.groupSize = 5
	local names = { nameplate1 = STRANGER }
	for token, pair in pairs(PARTY) do names[token] = pair end
	for token, pair in pairs(PETS) do names[token] = pair end
	if opts.target then names.target = PARTY.party1 end
	local restore = H.strangers(names)
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		-- Mists and retail have no Thorns to hold to anybody.
		if not (ns.FindBuff("DRUID", "motw") and ns.FindBuff("DRUID", "thorns")) then return end
		local known = {}
		for _, key in ipairs({ "motw", "thorns" }) do
			for _, id in ipairs(ns.FindBuff("DRUID", key).ranks) do known[id] = true end
		end
		rawset(_G, "IsSpellKnown", function(id) return known[id] == true end)
		rawset(_G, "IsPlayerSpell", function(id) return known[id] == true end)
		rawset(_G, "UnitInParty", function(unit)
			return type(unit) == "string" and (unit:find("^party%d") ~= nil or (opts.target and unit == "target"))
		end)
		local real = saved.UnitClass
		rawset(_G, "UnitClass", function(unit)
			local class = CLASSES[unit]
			if class then return class:sub(1, 1) .. class:sub(2):lower(), class end
			return real(unit)
		end)
		H.freshPrompt(ns, scenario)
		local db = ns.db.profile
		db.sources.strangers = true
		db.sources.group = true
		db.sources.asked = true
		db.sources.self = false
		Mock.held = {}
		for _, id in ipairs(ns.FindBuff("DRUID", "motw").ranks) do Mock.held[id] = true end
		if opts.setup then opts.setup(ns) end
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

-- What the queue offers each name, by buff key; absent for nobody.
local function offers(ns)
	Mock.advance(4)
	local out = {}
	for _, entry in ipairs(ns.BuildQueue()) do
		out[entry.name] = entry.buff and entry.buff.key
	end
	return out
end

local function setHeld(ns) ns.db.profile.buff.notPetOut = { thorns = true } end

do
	local scenario = "thornspets: off by default, a hunter with his pet out is offered Thorns"
	session(scenario, {}, function(ns)
		local out = offers(ns)
		local name = filed(PARTY.party1)
		if out[name] ~= "thorns" then
			fail(scenario, "a hunter with his pet out was offered " .. tostring(out[name]) .. ", not Thorns")
		end
		if next(ns.defaults.profile.buff.notPetOut) ~= nil then
			fail(scenario, "the switch is on by default")
		end
	end)
end

do
	local scenario = "thornspets: the switch keeps Thorns off a hunter and a warlock with their pet out, not off one without"
	session(scenario, { setup = setHeld }, function(ns)
		local out = offers(ns)
		for _, token in ipairs({ "party1", "party2" }) do
			if out[filed(PARTY[token])] then
				fail(scenario, token .. ", with a pet out, was offered " .. tostring(out[filed(PARTY[token])]))
			end
		end
		if out[filed(PARTY.party3)] ~= "thorns" then
			fail(scenario, "a hunter with no pet was offered " .. tostring(out[filed(PARTY.party3)]) .. ", not Thorns")
		end
		if out[filed(PARTY.party4)] ~= "thorns" then
			fail(scenario, "a priest whose pet token exists was offered " .. tostring(out[filed(PARTY.party4)]) .. ", not Thorns")
		end
	end)
end

do
	local scenario = "thornspets: a passer-by hunter and somebody asking for Thorns by name are still offered it"
	session(scenario, { setup = setHeld }, function(ns)
		local stranger = filed(STRANGER)
		local out = offers(ns)
		if out[stranger] ~= "thorns" then
			fail(scenario, "a passer-by hunter was offered " .. tostring(out[stranger]) .. ", not Thorns")
		end
		local pair = PARTY.party1
		ns.addon.CHAT_MSG_PARTY(ns.addon, "CHAT_MSG_PARTY", "thorns pls", filed(pair), "Common", "", "", "", 0, 0, "", 0, 1,
			"Player-1-party1")
		out = offers(ns)
		if out[filed(pair)] ~= "thorns" then
			fail(scenario, "a hunter with his pet out who asked for Thorns was offered " .. tostring(out[filed(pair)]))
		end
		if out[filed(PARTY.party2)] then
			fail(scenario, "his asking lifted the hold on the warlock too: " .. tostring(out[filed(PARTY.party2)]))
		end
	end)
end

do
	local scenario = "thornspets: Also offer Thorns to my target lifts it for the target"
	session(scenario, {
		target = true,
		setup = function(ns)
			setHeld(ns)
			ns.db.profile.buff.toTarget = { thorns = true }
		end,
	}, function(ns)
		local out = offers(ns)
		if out[filed(PARTY.party1)] ~= "thorns" then
			fail(scenario, "the target, a hunter with his pet out, was offered " .. tostring(out[filed(PARTY.party1)]))
		end
		if out[filed(PARTY.party2)] then
			fail(scenario, "the warlock who is not the target was offered " .. tostring(out[filed(PARTY.party2)]))
		end
	end)
end

do
	local scenario = "thornspets: the switch is in Who to buff, sets only its own set, and sits under Not on me in the options window"
	session(scenario, {}, function(ns)
		local control = H.findOption(ns.optionsTable, "notPetOut_thorns")
		if not control then
			fail(scenario, "Who to buff has no Not to hunters and warlocks with their pet out switch for Thorns")
			return
		end
		local B = ns.db.profile.buff
		B.tanksOnly = { thorns = true }
		B.notMeInside = { thorns = true }
		local info = { "who", "notPetOut_thorns" }
		control.set(info, true)
		if control.get(info) ~= true or B.notPetOut.thorns ~= true then
			fail(scenario, "ticking it left " .. tostring(B.notPetOut.thorns))
		end
		if B.tanksOnly.thorns ~= true or B.notMeInside.thorns ~= true then
			fail(scenario, "ticking it changed another set")
		end
		control.set(info, false)
		if control.get(info) ~= false or B.notPetOut.thorns ~= nil then
			fail(scenario, "unticking it left " .. tostring(B.notPetOut.thorns))
		end
		local page = ns.WindowLayout and ns.WindowLayout.pages and ns.WindowLayout.pages.who
		local found
		for _, section in ipairs(page and page.sections or {}) do
			local items = section.items or {}
			for i, item in ipairs(items) do
				if type(item) == "table" and item[1] == "who.notMeInside_thorns" then
					local nxt = items[i + 1]
					if type(nxt) == "table" and nxt[1] == "who.notPetOut_thorns" and nxt.indent == true then found = true end
				end
			end
		end
		if not found then fail(scenario, "the window does not place the indented switch right under Not on me") end
	end)
end

do
	local scenario = "thornspets: the set is repaired and travels with a profile"
	session(scenario, {}, function(ns)
		ns.db.profile.buff.notPetOut = "yes"
		ns.ClampSettings()
		if type(ns.db.profile.buff.notPetOut) ~= "table" then
			fail(scenario, "a damaged set was left as " .. tostring(ns.db.profile.buff.notPetOut))
		end
		setHeld(ns)
		local text = ns.ExportSettings and ns.ExportSettings() or nil
		if text and not text:find("buff.notPetOut=thorns", 1, true) then
			fail(scenario, "the export does not carry the choice: " .. tostring(text))
		end
	end)
end
