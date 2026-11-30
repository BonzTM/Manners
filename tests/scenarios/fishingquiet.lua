-- "Hide the prompt while I'm fishing" (filters.hideFishing, off). With a
-- fishing pole (weapon subclass 20) in the main hand and the switch on, nobody
-- is offered anything, so a press never ends a cast; of your own buffs only a
-- fishing lure for the pole still comes up. Resurrection, cures and the rest
-- wait too. Off, or with any other weapon in the hand, nothing changes.
--
-- Every scenario name starts with "fishingquiet:" so the mutations in
-- tests/mutations/fishingquiet.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, owe = H.strangers, H.freshPrompt, H.owe

local POLE, MACE = 900020, 900004
local INFO = { [POLE] = { 2, 20 }, [MACE] = { 2, 4 } }
local SHINY_BAUBLE = 6529

local TOUCHED = { "C_Item", "GetInventoryItemID", "IsSpellKnown", "IsPlayerSpell", "UnitIsDeadOrGhost",
	"UnitInParty", "C_Spell", "UnitLevel" }

local world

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

-- One session. env.class (the default class), env.hand (POLE, MACE, or "secret"),
-- env.bags (item -> count), env.names (the nameplates), env.dead (a dead party
-- member), env.on (the switch). body(ns) runs and everything is put back.
local function with(scenario, env, body)
	Mock.reset()
	Mock.setFlavour("camelot")
	if env.class then Mock.class = env.class end
	if env.dead then Mock.groupSize = 4 end
	world = { hand = env.hand, bags = env.bags or {} }
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local item = {}
	for k, v in pairs(saved.C_Item or {}) do item[k] = v end
	item.GetItemCount = function(id) return world.bags[id] or 0 end
	item.GetItemNameByID = function(id) if id == SHINY_BAUBLE then return "Shiny Bauble" end return nil end
	item.RequestLoadItemDataByID = function() end
	item.GetItemIconByID = function(id) return 7100000 + id end
	item.GetItemInfoInstant = function(id)
		local info = INFO[id]
		if info then return id, "Weapon", "", "INVTYPE_WEAPON", 7100000 + id, info[1], info[2] end
		return id, "Miscellaneous", "", "", 7100000 + id, 15, 0
	end
	rawset(_G, "C_Item", item)
	rawset(_G, "GetInventoryItemID", function(unit, slot)
		if unit ~= "player" or slot ~= 16 then return nil end
		if world.hand == "secret" then return Mock.SECRET end
		return world.hand
	end)
	Mock.weaponEnchants = { [0] = {} }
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
		ns.defaults.profile.ownBuffs.pick.lure = "auto"
		if env.known then
			local known = {}
			for _, id in ipairs(env.known) do known[id] = true end
			rawset(_G, "IsSpellKnown", function(id) return known[id] == true end)
			rawset(_G, "IsPlayerSpell", function(id) return known[id] == true end)
		end
		freshPrompt(ns, scenario)
		H.extrasOn(ns)
		ns.ForgetHands()
		if env.on ~= nil then ns.db.profile.filters.hideFishing = env.on end
		body(ns)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.weaponEnchants = nil
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local ANNA = { nameplate1 = { "Anna", "Aim" } }

do
	local scenario = "fishingquiet: off by default, a pole changes nothing"
	with(scenario, { hand = POLE, names = ANNA }, function(ns)
		if ns.db.profile.filters.hideFishing ~= false then
			fail(scenario, "Hide the prompt while I'm fishing is not off by default: " .. tostring(ns.db.profile.filters.hideFishing))
		end
		owe(ns, "Anna Aim")
		if ns.HiddenWhileFishing() then fail(scenario, "held with the switch off") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "with the switch off a pole kept a stranger out of the queue") end
	end)
end

do
	local scenario = "fishingquiet: with a pole nobody else is offered"
	with(scenario, { hand = POLE, names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		local list, rejected = ns.BuildQueue()
		if others(list) ~= 0 then fail(scenario, "somebody was offered on a pole: " .. #list .. " entries") end
		if rejected ~= true then fail(scenario, "with no lure due the second return was " .. tostring(rejected)) end
		if not ns.HiddenWhileFishing() then fail(scenario, "HiddenWhileFishing said no on a pole") end
	end)
end

do
	local scenario = "fishingquiet: the lure still comes up on the pole"
	with(scenario, { class = "WARRIOR", hand = POLE, names = ANNA, on = true, bags = { [SHINY_BAUBLE] = 2 } }, function(ns)
		owe(ns, "Anna Aim")
		local list = ns.BuildQueue()
		local only = list[1]
		if #list ~= 1 then fail(scenario, "the queue held " .. #list .. " entries, not the lure alone") return end
		if only.reason ~= "self" or not (only.buff and only.buff.family and only.buff.family.kind == "lure") then
			fail(scenario, "the one entry was not the lure: " .. tostring(only.reason) .. " " .. key(only))
		end
	end)
end

do
	local scenario = "fishingquiet: only the lure, not another own buff"
	with(scenario, { class = "MAGE", hand = POLE, on = true, known = { 168 }, bags = { [SHINY_BAUBLE] = 2 } }, function(ns)
		ns.db.profile.filters.hideFishing = false
		Mock.playerHeld = {}
		local first = mine(ns)
		if not (first and first.buff and first.buff.family and first.buff.family.key == "armor") then
			fail(scenario, "the premise failed: without the hold the mage's first own entry was " .. key(first))
		end
		ns.db.profile.filters.hideFishing = true
		local list = ns.BuildQueue()
		if #list ~= 1 or not (list[1].buff and list[1].buff.family and list[1].buff.family.kind == "lure") then
			fail(scenario, "the queue was not the lure alone: " .. #list .. " entries, first " .. key(list[1]))
		end
	end)
end

do
	local scenario = "fishingquiet: a cure for yourself waits too, the lure does not"
	with(scenario, { class = "WARRIOR", hand = POLE, on = false, bags = { [SHINY_BAUBLE] = 2 } }, function(ns)
		-- A cure for a debuff on you, as Cures.lua hands one back.
		ns.CureSelf = function(full)
			return { name = full, short = full, display = "You", reason = "self", cure = true,
				buff = { key = "curestub", family = { kind = "cure" } } }
		end
		local before = ns.BuildQueue()[1]
		if not (before and before.cure) then
			fail(scenario, "the premise failed: without the hold the cure was not first: " .. key(before))
		end
		ns.db.profile.filters.hideFishing = true
		local list = ns.BuildQueue()
		if #list ~= 1 or not (list[1].buff and list[1].buff.family and list[1].buff.family.kind == "lure") then
			fail(scenario, "on a pole the queue was not the lure alone: " .. #list .. " entries, first " .. key(list[1]))
		end
	end)
end

do
	local scenario = "fishingquiet: a mace in the hand offers as usual"
	with(scenario, { hand = MACE, names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		if ns.HiddenWhileFishing() then fail(scenario, "a mace counted as a pole") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "a stranger was not queued with a mace in the hand") end
	end)
end

do
	local scenario = "fishingquiet: an unreadable weapon counts as no pole"
	with(scenario, { hand = "secret", names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		if ns.HiddenWhileFishing() then fail(scenario, "a weapon the game would not name counted as a pole") end
		if others(ns.BuildQueue()) < 1 then fail(scenario, "a stranger was not queued with an unreadable hand") end
	end)
end

do
	local scenario = "fishingquiet: swapping the pole away brings offers back"
	with(scenario, { hand = POLE, names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		if others(ns.BuildQueue()) ~= 0 then fail(scenario, "somebody was offered on the pole") end
		world.hand = MACE
		ns.addon:PLAYER_EQUIPMENT_CHANGED(nil, 16, false)
		if others(ns.BuildQueue()) < 1 then fail(scenario, "offers did not come back after the pole was put away") end
	end)
end

do
	local scenario = "fishingquiet: no resurrection while fishing"
	local function dead(ns)
		for _, entry in ipairs(ns.BuildQueue()) do
			if entry.res then return true end
		end
		return false
	end
	with(scenario, { class = "PRIEST", hand = MACE, dead = true, on = true, names = { party1 = { "Anna", "Aim" } },
		known = { 2006, 2010 } }, function(ns)
		Mock.advance(4)
		if not dead(ns) then fail(scenario, "the premise failed: a dead member was not offered a resurrection with a mace") end
		world.hand = POLE
		ns.ForgetHands()
		Mock.advance(4)
		if dead(ns) then fail(scenario, "a resurrection was offered on a pole") end
	end)
end

do
	local scenario = "fishingquiet: an empty press says why"
	with(scenario, { hand = POLE, names = ANNA, on = true }, function(ns)
		owe(ns, "Anna Aim")
		ns.addon:Tick()
		Mock.advance(1)
		ns.addon:Tick()
		if ns.Prompt:GetButton():IsShown() then fail(scenario, "the prompt was up on a pole") return end
		Mock.printed = {}
		H.pressButton(ns)
		if not said():find("while you fish", 1, true) then
			fail(scenario, "the empty press did not say fishing: " .. said())
		end
		local _, _, _, _, _, _, _, kind = ns.LauncherState()
		if kind ~= "fishing" then fail(scenario, "the launcher status kind was " .. tostring(kind)) end
	end)
end

do
	local scenario = "fishingquiet: Quiet times reset turns it off"
	with(scenario, { hand = POLE, on = true }, function(ns)
		local listed = false
		for _, path in ipairs(ns.OptionsPage.RESET.quiet or {}) do
			if path == "filters.hideFishing" then listed = true end
		end
		if not listed then fail(scenario, "RESET.quiet does not list filters.hideFishing") end
		ns.db.profile.filters.hideFishing = true
		ns.OptionsPage.ResetPage("quiet")
		if ns.db.profile.filters.hideFishing ~= false then fail(scenario, "Quiet times reset left it on") end
		local previous
		for _, sec in ipairs(ns.WindowLayout.pages.quiet.sections) do
			local last
			for _, raw in ipairs(sec.items) do
				local path = type(raw) == "table" and raw[1] or raw
				if path == "when.hideFishing" then previous = last end
				last = path
			end
		end
		if previous ~= "when.hideMounted" then
			fail(scenario, "the control does not sit right after when.hideMounted: " .. tostring(previous))
		end
		if not (ns.WindowUI and ns.WindowUI.PageOf("when.hideFishing") == "quiet") then
			fail(scenario, "when.hideFishing is not on the quiet page")
		end
	end)
end
