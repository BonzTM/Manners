-- Battle Shout in a fight (GitHub issue 97). The prompt held a shout the player
-- had just cast and kept saying "held -- in combat" until the fight ended, and a
-- shout that dropped mid-fight brought nothing back. Now the held face follows a
-- plain read of your own aura (greyed and "already up" when found, held again
-- when gone, as it was when the read is secret), and the My own buffs card lights
-- for the shout when it drops (off by default).
--
-- Every scenario name starts with "battleshout-fight:" so the mutations in
-- tests/mutations/battleshout-fight.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local freshPrompt = H.freshPrompt

local UP = "already up -- a press still casts it"

-- A warrior with the shout offered and then held by a fight. body(ns, ctx):
-- ctx.worn[id] = aura table (or Mock.SECRET) on the player.
local function held(scenario, body)
	Mock.reset()
	Mock.class = "WARRIOR"
	local saved = {}
	for _, name in ipairs({ "IsSpellKnown", "IsPlayerSpell", "UnitAffectingCombat" }) do saved[name] = rawget(_G, name) end
	local savedAuras = rawget(_G, "C_UnitAuras")
	local ctx = { worn = {} }
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		local known = {}
		for _, id in ipairs(ns.FindBuff("WARRIOR", "battleshout").ranks) do known[id] = true end
		ctx.ids = ns.FindBuff("WARRIOR", "battleshout").ranks
		rawset(_G, "IsSpellKnown", function(id) return known[id] == true end)
		rawset(_G, "IsPlayerSpell", _G.IsSpellKnown)
		Mock.groupSize = 0
		Mock.playerHeld = {}
		freshPrompt(ns, scenario)
		Mock.runTimers(0)
		ns.Prompt:ExitTest()
		ns.db.profile.sources.strangers = false
		ns.db.profile.sources.group = false
		ns.db.profile.sources.owed = false
		ns.db.profile.ownBuffs.shoutAlone = true
		H.primeAuras(ns)
		Mock.advance(5)
		-- The pull, then the lockdown.
		Mock.inCombat = false
		ns.Prompt.armedForFight = true
		rawset(_G, "UnitAffectingCombat", function(unit) return unit == "player" end)
		ns.Prompt:Refresh()
		local showing = ns.Prompt:Showing()
		if not (showing and showing.buff and showing.buff.key == "battleshout") then
			fail(scenario, "SKIPPED -- the shout was not on the prompt at the pull")
			return
		end
		Mock.inCombat = true
		rawset(_G, "C_UnitAuras", setmetatable({
			GetUnitAuraBySpellID = function(unit, id)
				if unit ~= "player" then return nil end
				return ctx.worn[id]
			end,
		}, { __index = savedAuras }))
		body(ns, ctx)
	end)
	Mock.inCombat = false
	Mock.playerHeld = nil
	rawset(_G, "C_UnitAuras", savedAuras)
	for _, name in ipairs({ "IsSpellKnown", "IsPlayerSpell", "UnitAffectingCombat" }) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function face(ns)
	local r = ns.Prompt.regions
	return r.icon._desaturated == true, r.subText:GetText() or ""
end

do
	local scenario = "battleshout-fight: a held shout found on you reads as already up"
	held(scenario, function(ns, ctx)
		ns.Prompt:Refresh()
		local grey, line = face(ns)
		if grey or line:find(UP, 1, true) then fail(scenario, "SKIPPED -- the held face was already done with no shout on you") return end
		ctx.worn[ctx.ids[1]] = { spellId = ctx.ids[1] }
		ns.Prompt:Refresh()
		grey, line = face(ns)
		if not grey then fail(scenario, "the icon was not greyed with the shout on you") end
		if not line:find(UP, 1, true) then fail(scenario, "the line did not say it is up: " .. line) end
		if not ns.Prompt.regions.button:GetAttribute("macrotext1") then
			fail(scenario, "the held macro was taken off the button")
		end
	end)
end

do
	local scenario = "battleshout-fight: the shout gone again is a ready prompt again"
	held(scenario, function(ns, ctx)
		ctx.worn[ctx.ids[1]] = { spellId = ctx.ids[1] }
		ns.Prompt:Refresh()
		if not face(ns) then fail(scenario, "SKIPPED -- the shout on you did not grey the icon") return end
		ctx.worn[ctx.ids[1]] = nil
		ns.Prompt:Refresh()
		local grey, line = face(ns)
		if grey then fail(scenario, "the icon stayed grey after the shout dropped") end
		if line:find(UP, 1, true) then fail(scenario, "the line still said it was up: " .. line) end
	end)
end

do
	local scenario = "battleshout-fight: a secret read leaves the held face as it was"
	held(scenario, function(ns, ctx)
		ctx.worn[ctx.ids[1]] = Mock.SECRET
		ns.Prompt:Refresh()
		local grey, line = face(ns)
		if grey or line:find(UP, 1, true) then fail(scenario, "a secret read painted the shout as up: " .. line) end
	end)
end

-- The card: the shout as one of My own buffs.
local function card(scenario, body)
	Mock.reset()
	Mock.class = "WARRIOR"
	local ns = load(scenario)
	if not ns then return end
	local savedAuras = rawget(_G, "C_UnitAuras")
	local ctx = { worn = {} }
	local ok, err = pcall(function()
		Mock.knownSpells = { [6673] = true, [25289] = true }
		Mock.secureActions = true
		H.drive(scenario, ns)
		rawset(_G, "C_UnitAuras", setmetatable({
			GetUnitAuraBySpellID = function(unit, id)
				if unit ~= "player" then return nil end
				return ctx.worn[id]
			end,
		}, { __index = savedAuras }))
		ns.Guard("probe combat actions", ns.ProbeCapabilities)
		body(ns, ctx)
	end)
	Mock.inCombat = false
	rawset(_G, "C_UnitAuras", savedAuras)
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

do
	local scenario = "battleshout-fight: the shout card is offered, off by default"
	card(scenario, function(ns)
		local entry = ns.caps.moments and ns.caps.moments.byKey["own_battleshout"]
		if not entry then fail(scenario, "a warrior who knows Battle Shout is not offered its card") return end
		if ns.db.profile.moments["own_battleshout"] == true or ns.MOMENT_DEFAULTS["own_battleshout"] ~= false then
			fail(scenario, "the shout card is on by default")
		end
		if entry.row.category ~= "self_buff" then fail(scenario, "the shout card is not a My own buffs card") end
	end)
end

do
	local scenario = "battleshout-fight: the shout card lights when the shout is gone"
	card(scenario, function(ns, ctx)
		local entry = ns.caps.moments and ns.caps.moments.byKey["own_battleshout"]
		if not entry then fail(scenario, "SKIPPED -- no shout card") return end
		ns.db.profile.moments["own_battleshout"] = true
		ns.Moments:Refresh()
		local slot = ns.Moments:Slot(entry.row.slot)
		local verdict = ns.Sense.owngone(slot, GetTime())
		if verdict ~= "yes" then fail(scenario, "with no shout on you the card said " .. tostring(verdict)) end
		ctx.worn[6673] = { spellId = 6673 }
		verdict = ns.Sense.owngone(slot, GetTime())
		if verdict ~= "no" then fail(scenario, "with the shout on you the card said " .. tostring(verdict)) end
		ctx.worn[6673] = Mock.SECRET
		verdict = ns.Sense.owngone(slot, GetTime())
		if verdict == "yes" then fail(scenario, "a secret read lit the shout card") end
	end)
end
