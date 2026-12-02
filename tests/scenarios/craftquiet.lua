-- "Hide the prompt while I'm crafting" (filters.hideCrafting, off). With a
-- profession window open (TRADE_SKILL_SHOW until TRADE_SKILL_CLOSE), or a
-- tradeskill cast going and two seconds past its end, and the switch on,
-- nobody is offered anything, your own buffs included. Resurrection and the
-- rest wait too. Never in a fight, and off by default.
--
-- Every scenario name starts with "craftquiet:" so the mutations in
-- tests/mutations/craftquiet.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, owe = H.strangers, H.freshPrompt, H.owe

local TOUCHED = { "IsSpellKnown", "IsPlayerSpell", "UnitIsDeadOrGhost", "UnitInParty", "C_Spell" }

local function said() return table.concat(Mock.printed, "\n") end

local function key(entry) return tostring(entry and entry.buff and entry.buff.key) end

local function mine(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.reason == "self" then return entry end
	end
	return nil
end

local function others(list)
	local n = 0
	for _, entry in ipairs(list) do
		if entry.reason ~= "self" then n = n + 1 end
	end
	return n
end

-- One session. env.class (the default class), env.names (the nameplates),
-- env.dead (a dead party member), env.known (spell ids known), env.on (the
-- switch). body(ns) runs and everything is put back.
local function with(scenario, env, body)
	Mock.reset()
	Mock.setFlavour("camelot")
	if env.class then Mock.class = env.class end
	if env.dead then Mock.groupSize = 4 end
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local restore = strangers(env.names or {})
	local ok, err = pcall(function()
		if env.dead then
			local realSpell = C_Spell
			rawset(_G, "UnitIsDeadOrGhost", function(unit)
				if unit == "player" then return false end
				return unit == "party1"
			end)
			rawset(_G, "UnitInParty", function(unit) return type(unit) == "string" and unit:find("^party%d") ~= nil end)
			rawset(_G, "C_Spell", setmetatable({
				GetSpellName = function(id) if id == 2006 or id == 2010 then return "Resurrection" end return realSpell.GetSpellName(id) end,
				IsSpellUsable = function() return true, false end,
			}, { __index = realSpell }))
		end
		local ns = load(scenario)
		if not ns then return end
		if env.known then
			local known = {}
			for _, id in ipairs(env.known) do known[id] = true end
			rawset(_G, "IsSpellKnown", function(id) return known[id] == true end)
			rawset(_G, "IsPlayerSpell", function(id) return known[id] == true end)
		end
		freshPrompt(ns, scenario)
		H.extrasOn(ns)
		ns.craftWindowOpen = false
		if env.on ~= nil then ns.db.profile.filters.hideCrafting = env.on end
		body(ns)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.casting = nil
	Mock.inCombat = false
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local ANNA = { nameplate1 = { "Anna", "Aim" } }

local function cast(trade, seconds)
	Mock.casting = { spellId = 2018, startsAt = Mock.now, endsAt = Mock.now + (seconds or 3), tradeSkill = trade }
end

do
	local scenario = "craftquiet: off by default, an open profession window changes nothing"
	with(scenario, { names = ANNA }, function(ns)
		if ns.db.profile.filters.hideCrafting ~= false then
			fail(scenario, "Hide the prompt while I'm crafting is not off by default: " .. tostring(ns.db.profile.filters.hideCrafting))
		end
		owe(ns, "Anna Aim")
		ns.addon:TRADE_SKILL_SHOW()
		if ns.HiddenWhileCrafting() then fail(scenario, "held with the switch off") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "with the switch off an open window kept a stranger out of the queue") end
	end)
end

do
	local scenario = "craftquiet: with the profession window open nobody is offered"
	with(scenario, { class = "MAGE", names = ANNA, on = true, known = { 168 } }, function(ns)
		owe(ns, "Anna Aim")
		Mock.playerHeld = {}
		ns.db.profile.filters.hideCrafting = false
		local first = mine(ns)
		if not (first and first.buff and first.buff.family and first.buff.family.key == "armor") then
			fail(scenario, "the premise failed: without the hold the mage's first own entry was " .. key(first))
		end
		ns.db.profile.filters.hideCrafting = true
		ns.addon:TRADE_SKILL_SHOW()
		local list, rejected = ns.BuildQueue()
		if #list ~= 0 then fail(scenario, "somebody was offered with the window open: " .. #list .. " entries") end
		if rejected ~= true then fail(scenario, "the second return was " .. tostring(rejected)) end
		if not ns.HiddenWhileCrafting() then fail(scenario, "HiddenWhileCrafting said no with the window open") end
		if mine(ns) then fail(scenario, "your own buff was offered with the window open") end
	end)
end

do
	local scenario = "craftquiet: closing the window brings offers back"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		ns.addon:TRADE_SKILL_SHOW()
		if others(ns.BuildQueue()) ~= 0 then fail(scenario, "somebody was offered with the window open") end
		ns.addon:TRADE_SKILL_CLOSE()
		if others(ns.BuildQueue()) < 1 then fail(scenario, "offers did not come back after the window closed") end
	end)
end

do
	local scenario = "craftquiet: a tradeskill cast holds the prompt, another cast does not"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		cast(false)
		if ns.HiddenWhileCrafting() then fail(scenario, "an ordinary cast held the prompt") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "a stranger was not queued during an ordinary cast") end
		cast(true)
		if not ns.HiddenWhileCrafting() then fail(scenario, "a tradeskill cast did not hold the prompt") end
		if others(ns.BuildQueue()) ~= 0 then fail(scenario, "somebody was offered during a tradeskill cast") end
	end)
end

do
	local scenario = "craftquiet: the hold lasts two seconds past the last craft, then offers come back"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		cast(true, 3)
		if not ns.HiddenWhileCrafting() then fail(scenario, "the craft did not hold the prompt") end
		Mock.now = Mock.now + 3.5
		if Mock.casting and Mock.now < Mock.casting.endsAt then fail(scenario, "the premise failed: the cast was still going") end
		if not ns.HiddenWhileCrafting() then fail(scenario, "the hold ended before the two seconds were up") end
		Mock.now = Mock.now + 2
		if ns.HiddenWhileCrafting() then fail(scenario, "the hold outlasted the two seconds") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "offers did not come back after the hold") end
	end)
end

do
	local scenario = "craftquiet: a loading screen forgets the window"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		ns.addon:TRADE_SKILL_SHOW()
		if not ns.HiddenWhileCrafting() then fail(scenario, "the premise failed: the window did not hold") end
		ns.addon:PLAYER_LEAVING_WORLD()
		if ns.craftWindowOpen ~= false then fail(scenario, "the flag stayed set: " .. tostring(ns.craftWindowOpen)) end
		if ns.HiddenWhileCrafting() then fail(scenario, "a loading screen left the prompt held") end
	end)
end

do
	local scenario = "craftquiet: in a fight it holds nothing"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		ns.addon:TRADE_SKILL_SHOW()
		cast(true)
		Mock.inCombat = true
		if ns.HiddenWhileCrafting() then fail(scenario, "the hold stood in a fight") end
		local list, rejected = ns.BuildQueue()
		if rejected == true then fail(scenario, "the queue was refused in a fight") end
		if others(list) < 1 then fail(scenario, "the pull's queue lost the stranger in a fight") end
	end)
end

do
	local scenario = "craftquiet: no resurrection while crafting"
	local function dead(ns)
		for _, entry in ipairs(ns.BuildQueue()) do
			if entry.res then return true end
		end
		return false
	end
	with(scenario, { class = "PRIEST", dead = true, on = true, names = { party1 = { "Anna", "Aim" } },
		known = { 2006, 2010 } }, function(ns)
		Mock.advance(4)
		if not dead(ns) then fail(scenario, "the premise failed: a dead member was not offered a resurrection") end
		ns.addon:TRADE_SKILL_SHOW()
		Mock.advance(4)
		if dead(ns) then fail(scenario, "a resurrection was offered with the profession window open") end
	end)
end

do
	local scenario = "craftquiet: an empty press says why"
	with(scenario, { names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		ns.addon:TRADE_SKILL_SHOW()
		ns.addon:Tick()
		Mock.advance(1)
		ns.addon:Tick()
		if ns.Prompt:GetButton():IsShown() then fail(scenario, "the prompt was up with the window open") return end
		Mock.printed = {}
		H.pressButton(ns)
		if not said():find("while you craft", 1, true) then
			fail(scenario, "the empty press did not say crafting: " .. said())
		end
		local _, _, _, _, _, _, _, kind = ns.LauncherState()
		if kind ~= "crafting" then fail(scenario, "the launcher status kind was " .. tostring(kind)) end
	end)
end

do
	local scenario = "craftquiet: Quiet times reset turns it off"
	with(scenario, { on = true }, function(ns)
		local listed = false
		for _, path in ipairs(ns.OptionsPage.RESET.quiet or {}) do
			if path == "filters.hideCrafting" then listed = true end
		end
		if not listed then fail(scenario, "RESET.quiet does not list filters.hideCrafting") end
		ns.db.profile.filters.hideCrafting = true
		ns.OptionsPage.ResetPage("quiet")
		if ns.db.profile.filters.hideCrafting ~= false then fail(scenario, "Quiet times reset left it on") end
	end)
end

do
	local scenario = "craftquiet: the switch sits after the fishing one on Quiet times"
	with(scenario, {}, function(ns)
		local previous
		for _, sec in ipairs(ns.WindowLayout.pages.quiet.sections) do
			local last
			for _, raw in ipairs(sec.items) do
				local path = type(raw) == "table" and raw[1] or raw
				if path == "when.hideCrafting" then previous = last end
				last = path
			end
		end
		if previous ~= "when.hideFishing" then
			fail(scenario, "the control does not sit right after when.hideFishing: " .. tostring(previous))
		end
		if not (ns.WindowUI and ns.WindowUI.PageOf("when.hideCrafting") == "quiet") then
			fail(scenario, "when.hideCrafting is not on the quiet page")
		end
	end)
end
