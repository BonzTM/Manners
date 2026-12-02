-- A campsite's Boosted Intellect, Stamina and Spirit through Camp Benefits
-- (CurseForge: "Manners is still constantly reminding me to refresh my own
-- Arcane Intellect despite the camp benefit intellect being present").
-- On WoW Forever those three auras (1229513, 1230124, 1229718) are hidden, as
-- Boosted Stats is (GitHub issue 20, SpellMisc Attributes_0 0x80): a read by
-- id finds nothing, and what a player wears is Camp Benefits (1229741), whose
-- tooltip has one line per feature on ("Incense Candle: Intellect increased by
-- 25."). UnitHasBuff reads that line for the feature (Buffs.lua, CAMP_FEATURE),
-- the same for you and for others.
--
-- Every scenario name starts with "campbenefits:" so the mutations in
-- tests/mutations/campbenefits.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load

local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitClass", "UnitLevel", "UnitPowerMax", "UnitInParty",
	"UnitIsDeadOrGhost", "GetItemCount", "GetItemInfo", "C_UnitAuras", "IsInInstance", "UnitIsVisible",
	"C_TooltipInfo", "C_Spell" }

local CAMP_BENEFITS = 1229741
local INCENSE_CANDLE, FIRST_AID_KIT = 1307251, 1307244
local NAMES = { [INCENSE_CANDLE] = "Incense Candle", [FIRST_AID_KIT] = "First Aid Kit" }
local ANNA = { "Anna", "Aim" }

-- One session as `env.class` at level 60 on WoW Forever, with Anna (a priest
-- of 60) in your party. Both of you wear Camp Benefits, whose tooltip has the
-- one line `env.line`. The switch (buff.spareCamp) is `env.spare`.
local function session(scenario, env, body)
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = env.class
	Mock.groupSize = 2
	Mock.nameplates = {}
	local restoreUnits = H.strangers({ party1 = ANNA })
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local known = {}
	local function isKnown(id) return known[id] == true end
	rawset(_G, "IsSpellKnown", isKnown)
	rawset(_G, "IsPlayerSpell", isKnown)
	rawset(_G, "IsInInstance", function() return false, "none" end)
	rawset(_G, "GetItemCount", function() return 0 end)
	rawset(_G, "GetItemInfo", function() return "Reagent" end)
	rawset(_G, "UnitIsVisible", function() return true end)
	rawset(_G, "UnitClass", function(unit)
		if unit == "party1" then return "PRIEST", "PRIEST" end
		return saved.UnitClass(unit)
	end)
	rawset(_G, "UnitLevel", function() return 60 end)
	rawset(_G, "UnitPowerMax", function(unit, power) return saved.UnitPowerMax(unit, power) end)
	rawset(_G, "UnitInParty", function(unit)
		return type(unit) == "string" and unit:find("^party%d") ~= nil
	end)
	rawset(_G, "UnitIsDeadOrGhost", function(unit)
		if unit == "party1" then return false end
		return saved.UnitIsDeadOrGhost(unit)
	end)
	local base = C_UnitAuras
	rawset(_G, "C_UnitAuras", setmetatable({
		GetUnitAuraBySpellID = function(unit, spellId)
			if (unit == "player" or unit == "party1") and spellId == CAMP_BENEFITS then
				return { spellId = spellId, auraInstanceID = 77, expirationTime = Mock.now + 3000, duration = 3600 }
			end
			if unit == "player" or unit == "party1" then return nil end
			return base.GetUnitAuraBySpellID(unit, spellId)
		end,
	}, { __index = base }))
	rawset(_G, "C_TooltipInfo", {
		GetUnitBuffByAuraInstanceID = function()
			return { lines = { { leftText = "Camp Benefits" }, { leftText = env.line } } }
		end,
	})
	local spell = saved.C_Spell or {}
	rawset(_G, "C_Spell", setmetatable({
		GetSpellName = function(id) return NAMES[id] or (spell.GetSpellName and spell.GetSpellName(id)) end,
	}, { __index = spell }))

	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		local buff = ns.FindBuff(env.class, env.key)
		if not buff then fail(scenario, "SKIPPED -- no " .. env.key .. " for a " .. env.class); return end
		for _, id in ipairs(buff.ranks) do
			if (ns.RankLevel(id) or 1) <= 60 then known[id] = true end
		end
		H.freshPrompt(ns, scenario)
		ns.db.profile.sources.self = true
		ns.db.profile.buff.spareCamp = env.spare == true
		ns.Guard("probe", ns.ProbeCapabilities)
		ns.Prompt:ApplyTarget(nil)
		ns.Prompt:InvalidateMacro()
		ns.addon:Tick()
		body(ns, buff)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	restoreUnits()
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function read(ns, buff, unit)
	ns.ForgetUnitAuras(ns.plain(UnitGUID(unit)))
	return ns.UnitHasBuff(unit, buff, ns.plain(UnitGUID(unit)))
end

-- What the queue offers: your own reminder (reason "self"), and Anna's.
local function offered(ns, key)
	Mock.advance(4)
	local out = { self = false, anna = false }
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.buff and entry.buff.key == key then
			if entry.reason == "self" then out.self = true end
			if entry.unit == "party1" then out.anna = true end
		end
	end
	return out
end

local function held(scenario, ns, buff, unit, what)
	local has, _, mine, over = read(ns, buff, unit)
	if has ~= true or over ~= true or mine ~= false then
		fail(scenario, ("%s: UnitHasBuff gave has=%s over=%s mine=%s, not true, true, false"):format(
			what, tostring(has), tostring(over), tostring(mine)))
	end
end

do
	local scenario = "campbenefits: Camp Benefits naming the Incense Candle holds your own Arcane Intellect off with the switch on"
	local env = { class = "MAGE", key = "intellect", spare = true, line = "Incense Candle: Intellect increased by 25." }
	session(scenario, env, function(ns, buff)
		held(scenario, ns, buff, "player", "you")
		local offer = offered(ns, "intellect")
		if offer.self then fail(scenario, "the queue still reminds you of Arcane Intellect at a campsite") end
	end)
end

do
	local scenario = "campbenefits: Camp Benefits naming the Incense Candle holds Arcane Intellect off somebody else with the switch on"
	local env = { class = "MAGE", key = "intellect", spare = true, line = "Incense Candle: Intellect increased by 25." }
	session(scenario, env, function(ns, buff)
		held(scenario, ns, buff, "party1", "Anna")
		local offer = offered(ns, "intellect")
		if offer.anna then fail(scenario, "the queue still offers Anna Arcane Intellect at a campsite") end
	end)
end

do
	local scenario = "campbenefits: with the switch off a level 60 at a campsite is still offered the stronger Arcane Intellect"
	local env = { class = "MAGE", key = "intellect", spare = false, line = "Incense Candle: Intellect increased by 25." }
	session(scenario, env, function(ns, buff)
		local has = read(ns, buff, "player")
		if has ~= false then
			fail(scenario, "UnitHasBuff gave has=" .. tostring(has) .. " for you: the candle's 25 is below rank 5's 31")
		end
		has = read(ns, buff, "party1")
		if has ~= false then
			fail(scenario, "UnitHasBuff gave has=" .. tostring(has) .. " for Anna: the candle's 25 is below rank 5's 31")
		end
	end)
end

do
	local scenario = "campbenefits: Camp Benefits naming only another feature holds nothing off"
	local env = { class = "MAGE", key = "intellect", spare = true, line = "Lodestone: Melee Attack Power increased by 90." }
	session(scenario, env, function(ns, buff)
		for _, unit in ipairs({ "player", "party1" }) do
			local has = read(ns, buff, unit)
			if has ~= false then fail(scenario, unit .. ": UnitHasBuff gave has=" .. tostring(has) .. ", not false") end
		end
	end)
end

do
	local scenario = "campbenefits: Camp Benefits naming the First Aid Kit holds a priest's Fortitude off you with the switch on"
	local env = { class = "PRIEST", key = "fortitude", spare = true, line = "First Aid Kit: Stamina increased by 56." }
	session(scenario, env, function(ns, buff)
		held(scenario, ns, buff, "player", "you")
		local offer = offered(ns, "fortitude")
		if offer.self then fail(scenario, "the queue still reminds you of Fortitude at a campsite") end
	end)
end
