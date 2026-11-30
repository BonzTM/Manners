-- A dungeon pull and the aura reads the client withholds around it (GitHub
-- issue 79: "players show as unverified, then as held because we're in
-- combat"). Nobody is offered "unverified" at the edges of a fight, while the
-- client may answer a moment on: the pull's own repaint (before the lockdown,
-- what it arms is frozen for the fight), you or the member already in a fight
-- the client marks (a hunter pulls first and leaves last). A member readable
-- and missing the buff is offered at every edge, and a withheld one is offered
-- again once the edge has passed (Core.lua, AtFightEdge; Queue.lua).
--
-- Every scenario name starts with "fight-edge:".

local dir, H = ...
local fail, load = H.fail, H.load

local PARTY = {
	party1 = { "Rook", "Vale" },
	party2 = { "Bram", "Oake" },
	party3 = { "Cora", "Vell" },
	party4 = { "Dain", "Moor" },
}
local CLASSES = { party1 = "HUNTER", party2 = "MAGE", party3 = "WARRIOR", party4 = "ROGUE" }

local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitClass", "UnitInParty", "IsInInstance",
	"C_UnitAuras", "UnitAffectingCombat" }

local function filed(token)
	local name = PARTY[token]
	return Mock.surnames and (name[1] .. " " .. name[2]) or name[1]
end

-- A priest on Forever inside a five-man, nobody wearing Fortitude or Spirit.
-- `st.WITHHELD`, `st.HELD` and `st.FIGHTING` are sets of unit tokens: whose
-- aura reads come back secret, whose carry the buff, who the client marks as
-- in a fight.
local function session(scenario, body)
	Mock.reset()
	Mock.setFlavour("camelot")
	Mock.class = "PRIEST"
	Mock.groupSize = 5
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local restoreUnits = H.strangers(PARTY)
	local units = {}
	for _, name in ipairs(TOUCHED) do units[name] = rawget(_G, name) end
	local st = { WITHHELD = {}, HELD = {}, FIGHTING = {} }
	local known = {}
	local function isKnown(id) return known[id] == true end
	rawset(_G, "IsSpellKnown", isKnown)
	rawset(_G, "IsPlayerSpell", isKnown)
	rawset(_G, "UnitClass", function(unit)
		local class = CLASSES[unit]
		if class then return class, class end
		return units.UnitClass(unit)
	end)
	rawset(_G, "UnitInParty", function(unit)
		return type(unit) == "string" and unit:find("^party%d") ~= nil
	end)
	rawset(_G, "IsInInstance", function() return true, "party" end)
	rawset(_G, "UnitAffectingCombat", function(unit) return st.FIGHTING[unit] == true end)
	local base = C_UnitAuras
	rawset(_G, "C_UnitAuras", setmetatable({
		GetUnitAuraBySpellID = function(unit, spellId)
			if CLASSES[unit] then
				if st.WITHHELD[unit] then return Mock.SECRET end
				if st.HELD[unit] then
					return { spellId = spellId, expirationTime = Mock.now + 1700, duration = 1800,
						sourceUnit = "player" }
				end
				return nil
			end
			return base.GetUnitAuraBySpellID(unit, spellId)
		end,
	}, { __index = base }))

	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		for _, key in ipairs({ "fortitude", "spirit" }) do
			local buff = ns.FindBuff("PRIEST", key)
			for _, id in ipairs(buff and buff.ranks or {}) do known[id] = true end
		end
		H.freshPrompt(ns, scenario)
		ns.db.profile.sources.strangers = false
		ns.Guard("probe", ns.ProbeCapabilities)
		ns.addon:Tick()
		body(ns, st)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	for _, name in ipairs(TOUCHED) do rawset(_G, name, units[name]) end
	restoreUnits()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- Who of the party the queue offers, by filed name.
local function offered(ns)
	Mock.advance(4)
	local by = {}
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.name then by[entry.name] = entry end
	end
	return by
end

local function set(...)
	local s = {}
	for _, token in ipairs({ ... }) do s[token] = true end
	return s
end

local function fightStarts(ns)
	Mock.inCombat = true
	ns.addon:PLAYER_REGEN_DISABLED()
end

local function fightEnds(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_ENABLED()
	Mock.runTimers(0)
end

-- ------------------------------------------------------------- a
do
	local scenario = "fight-edge: a hunter already fighting is not offered unread before the pull"
	session(scenario, function(ns, st)
		st.FIGHTING = set("party1")
		st.WITHHELD = set("party1")
		local q = offered(ns)
		if q[filed("party1")] then
			fail(scenario, "Rook was offered while already fighting, his buffs withheld")
		end
		local bram = q[filed("party2")]
		if not bram then
			fail(scenario, "Bram, readable and missing the buff, was not offered")
		elseif bram.known ~= false then
			fail(scenario, "Bram was offered with known=" .. tostring(bram.known))
		end
		st.FIGHTING = {}
		local after = offered(ns)[filed("party1")]
		if not after then
			fail(scenario, "Rook was never offered once the hunter's fight was over")
		elseif after.known ~= nil then
			fail(scenario, "Rook came back with known=" .. tostring(after.known))
		end
	end)
end

-- ------------------------------------------------------------- b
do
	local scenario = "fight-edge: the pull arms nobody unread"
	session(scenario, function(ns, st)
		st.WITHHELD = set("party1")
		local first = offered(ns)[filed("party1")]
		if not (first and first.known == nil) then
			fail(scenario, "SKIPPED -- Rook, unreadable out of any fight, was not offered unverified")
			return
		end
		st.HELD = set("party2", "party3", "party4")
		Mock.advance(4)
		ns.addon:PLAYER_REGEN_DISABLED()
		local text = ns.Prompt:GetButton():GetAttribute("macrotext1") or ""
		if text:find("Rook", 1, true) then
			fail(scenario, "the pull armed Rook unread: " .. text)
		end
		local fq = ns.Prompt.state and ns.Prompt.state.fightQueue
		for _, entry in ipairs(fq or {}) do
			if entry.name == filed("party1") then
				fail(scenario, "the fight's queue holds Rook, unread")
			end
		end
		Mock.inCombat = true
		Mock.runTimers(0)
	end)
end

-- ------------------------------------------------------------- c
do
	local scenario = "fight-edge: your own fight flag ahead of the lockdown offers nobody unread"
	session(scenario, function(ns, st)
		st.FIGHTING = set("player")
		st.WITHHELD = set("party3")
		Mock.inCombat = false
		local q = offered(ns)
		if q[filed("party3")] then
			fail(scenario, "Cora was offered unread while in a fight, own fight flag up")
		end
		if not q[filed("party2")] then
			fail(scenario, "Bram, readable and missing the buff, was not offered")
		end
	end)
end

-- ------------------------------------------------------------- d
do
	local scenario = "fight-edge: a hunter still fighting after the pull waits, then is offered"
	session(scenario, function(ns, st)
		st.WITHHELD = set("party1")
		fightStarts(ns)
		Mock.advance(20)
		fightEnds(ns)
		st.FIGHTING = set("party1")
		Mock.advance(10)
		if offered(ns)[filed("party1")] then
			fail(scenario, "Rook was offered unread while the hunter was in a fight after the pull")
		end
		st.FIGHTING = {}
		st.WITHHELD = {}
		local after = offered(ns)[filed("party1")]
		if not after then
			fail(scenario, "Rook was never offered once his fight was over")
		elseif after.known ~= false then
			fail(scenario, "Rook came back with known=" .. tostring(after.known))
		end
	end)
end

-- ------------------------------------------------------------- e
do
	local scenario = "fight-edge: a readable member missing a buff is offered at every edge"
	session(scenario, function(ns, st)
		st.FIGHTING = set("party1")
		local rook = offered(ns)[filed("party1")]
		if not (rook and rook.known == false) then
			fail(scenario, "Rook, readable and missing the buff, was not offered before the pull")
		end
		ns.addon:PLAYER_REGEN_DISABLED()
		local text = ns.Prompt:GetButton():GetAttribute("macrotext1") or ""
		local any = false
		for token in pairs(PARTY) do
			if text:find(PARTY[token][1], 1, true) then any = true end
		end
		if not any then
			fail(scenario, "the pull armed nobody of the party: " .. text)
		end
		Mock.inCombat = true
		Mock.runTimers(0)
	end)
end
