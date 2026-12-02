-- GitHub issue 99: a mage asked to be reminded to conjure a mana gem. The best
-- Conjure Mana spell known is offered when the gem it makes is not in the bags
-- (Buffs.lua, makemanagem, `holds` and `bestItem`), outside a fight and standing
-- still, on every client that has the spells. Off until ticked (`optIn`); the
-- setup here ticks it. A lesser gem in the bags does not count: only the gem of
-- the best rank known.
--
-- Every scenario name starts with "conjuregem:" so the mutations in
-- tests/mutations/conjuregem.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, findOption = H.strangers, H.freshPrompt, H.findOption

local RUBY, CITRINE, JADE, AGATE, EMERALD = 10054, 10053, 3552, 759, 27101
local NAMES = {
	[10054] = "Conjure Mana Ruby", [10053] = "Conjure Mana Citrine", [3552] = "Conjure Mana Jade",
	[759] = "Conjure Mana Agate", [27101] = "Conjure Mana Emerald",
}
local GEM_RUBY, GEM_CITRINE, GEM_JADE, GEM_AGATE, GEM_EMERALD, GEM_MISTS = 8008, 8007, 5513, 5514, 22044, 36799
local ITEM_NAMES = {
	[8008] = "Mana Ruby", [8007] = "Mana Citrine", [5513] = "Mana Jade", [5514] = "Mana Agate",
	[22044] = "Mana Emerald", [36799] = "Mana Gem",
}

local function key(entry) return tostring(entry and entry.buff and entry.buff.key) end
local function macro(ns) return tostring(ns.Prompt:GetButton():GetAttribute("macrotext1")) end
local function said(ns) return table.concat(ns.MyselfLines(GetTime()), " / ") end

local function mine(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.reason == "self" then return entry end
	end
	return nil
end

local function known(ns, name)
	for _, family in ipairs(ns.KnownOwnFamilies()) do
		if family.key == name then return family end
	end
	return nil
end

local world
local TOUCHED = { "C_Spell", "C_Item", "IsSpellKnown", "IsPlayerSpell", "IsUsableSpell", "IsResting", "UnitLevel",
	"StaticPopup_Hide", "GetUnitSpeed", "IsFalling", "GetInventoryItemID" }

-- The bags changed: the count is read again.
local function restock(ns, bags)
	world.bags = bags
	ns.addon:BAG_UPDATE_DELAYED()
end

-- A mage on opts.flavour (Forever) who knows opts.known, with opts.bags,
-- standing still, level 60, in no city. opts.tick = false leaves the pick alone.
local function with(scenario, opts, body)
	Mock.reset()
	Mock.setFlavour(opts.flavour or "camelot")
	Mock.class = "MAGE"
	world = { known = {}, bags = opts.bags or {}, speed = 0 }
	for _, id in ipairs(opts.known or { RUBY, CITRINE, JADE, AGATE }) do world.known[id] = true end
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local undo = strangers({})
	local ok, err = pcall(function()
		local function knows(id) return world.known[id] == true end
		rawset(_G, "IsSpellKnown", knows)
		rawset(_G, "IsPlayerSpell", knows)
		rawset(_G, "IsResting", function() return false end)
		local function usable() return true, false end
		rawset(_G, "IsUsableSpell", usable)
		rawset(_G, "C_Spell", nil)
		local spells = C_Spell
		rawset(_G, "C_Spell", setmetatable({
			GetSpellName = function(id) return NAMES[id] or spells.GetSpellName(id) end,
			IsSpellUsable = usable,
		}, { __index = spells }))
		rawset(_G, "C_Item", nil)
		rawset(_G, "C_Item", {
			GetItemCount = function(id) return world.bags[id] or 0 end,
			GetItemNameByID = function(id) return ITEM_NAMES[id] end,
			RequestLoadItemDataByID = function() end,
			GetItemIconByID = function(id) return 7100000 + id end,
			GetItemInfoInstant = function(id) return id, "Miscellaneous", "", "", 7100000 + id, 15, 0 end,
		})
		rawset(_G, "GetInventoryItemID", function() return nil end)
		rawset(_G, "GetUnitSpeed", function() return world.speed end)
		rawset(_G, "IsFalling", function() return false end)
		rawset(_G, "UnitLevel", function() return 60 end)
		rawset(_G, "StaticPopup_Hide", function() end)
		local ns = load(scenario)
		if not ns then return end
		-- Ticked at login, as a player who wants it has (off by default).
		if opts.tick ~= false then ns.defaults.profile.ownBuffs.pick.makemanagem = "auto" end
		freshPrompt(ns, scenario)
		ns.db.profile.sources.self = true
		ns.Guard("probe", ns.ProbeCapabilities)
		body(ns)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	undo()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.inCombat = false
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- ------------------------------------------------------------------ Forever

do
	local scenario = "conjuregem: forever: no gem, the best conjure is offered"
	with(scenario, {}, function(ns)
		if not known(ns, "makemanagem") then
			fail(scenario, "knowing Conjure Mana Ruby, the family is not known; /manners debug says " .. said(ns))
			return
		end
		local entry = mine(ns)
		if key(entry) ~= "conjuremanagem" then
			fail(scenario, "offered " .. key(entry) .. "; /manners debug says " .. said(ns))
			return
		end
		ns.Prompt:ApplyTarget(entry)
		if not macro(ns):find("/cast Conjure Mana Ruby", 1, true) then fail(scenario, "the press is " .. macro(ns)) end
	end)
end

do
	local scenario = "conjuregem: forever: the best gem in the bags, nothing is offered"
	with(scenario, {}, function(ns)
		if key(mine(ns)) ~= "conjuremanagem" then
			fail(scenario, "SKIPPED -- none in the bags, offered " .. key(mine(ns)))
			return
		end
		restock(ns, { [GEM_RUBY] = 1 })
		if mine(ns) then fail(scenario, "a Mana Ruby in the bags, offered " .. key(mine(ns))) end
		restock(ns, {})
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "used up, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "conjuregem: forever: a lesser gem in the bags, the best is still offered"
	with(scenario, { bags = { [GEM_CITRINE] = 1, [GEM_AGATE] = 1 } }, function(ns)
		local entry = mine(ns)
		if key(entry) ~= "conjuremanagem" then
			fail(scenario, "a Citrine and an Agate in the bags, offered " .. key(entry) .. "; /manners debug says " .. said(ns))
			return
		end
		ns.Prompt:ApplyTarget(entry)
		if not macro(ns):find("/cast Conjure Mana Ruby", 1, true) then fail(scenario, "the press is " .. macro(ns)) end
	end)
end

do
	local scenario = "conjuregem: knowing only Mana Jade, a Jade in the bags is enough"
	with(scenario, { known = { JADE, AGATE }, bags = { [GEM_JADE] = 1 } }, function(ns)
		if mine(ns) then fail(scenario, "knowing Jade, a Jade in the bags, offered " .. key(mine(ns))) end
		restock(ns, { [GEM_AGATE] = 1 })
		local entry = mine(ns)
		if key(entry) ~= "conjuremanagem" then
			fail(scenario, "only an Agate in the bags, offered " .. key(entry))
			return
		end
		ns.Prompt:ApplyTarget(entry)
		if not macro(ns):find("/cast Conjure Mana Jade", 1, true) then fail(scenario, "the press is " .. macro(ns)) end
	end)
end

do
	local scenario = "conjuregem: a new rank learned, the gem it makes is asked for"
	with(scenario, { known = { JADE, AGATE }, bags = { [GEM_JADE] = 1 } }, function(ns)
		if mine(ns) then fail(scenario, "SKIPPED -- offered " .. key(mine(ns))) return end
		world.known[CITRINE] = true
		ns.ProbeCapabilities()
		local entry = mine(ns)
		if key(entry) ~= "conjuremanagem" then
			fail(scenario, "Citrine learned, the bags unchanged, offered " .. key(entry))
			return
		end
		ns.Prompt:ApplyTarget(entry)
		if not macro(ns):find("/cast Conjure Mana Citrine", 1, true) then fail(scenario, "the press is " .. macro(ns)) end
	end)
end

do
	local scenario = "conjuregem: in a fight, nothing is offered"
	with(scenario, {}, function(ns)
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "SKIPPED -- offered " .. key(mine(ns))) return end
		Mock.inCombat = true
		if mine(ns) then fail(scenario, "in a fight, offered " .. key(mine(ns))) end
		Mock.inCombat = false
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "the fight over, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "conjuregem: on the move it waits; standing still it comes back"
	with(scenario, {}, function(ns)
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "SKIPPED -- offered " .. key(mine(ns))) return end
		world.speed = 7
		Mock.advance(0.5)
		if mine(ns) then fail(scenario, "moving, offered " .. key(mine(ns))) end
		if not said(ns):find("waits until you stand still", 1, true) then
			fail(scenario, "the Myself lines do not say why: " .. said(ns))
		end
		world.speed = 0
		Mock.advance(2)
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "standing still again, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "conjuregem: off in a new profile; ticked it is offered, unticked nothing is"
	with(scenario, { tick = false }, function(ns)
		if ns.defaults.profile.ownBuffs.pick.makemanagem ~= "off" then
			fail(scenario, "the default pick is " .. tostring(ns.defaults.profile.ownBuffs.pick.makemanagem))
		end
		if mine(ns) then fail(scenario, "not ticked, offered " .. key(mine(ns))) end
		local own = findOption(ns.optionsTable, "own_makemanagem")
		if not own or own.hidden() then fail(scenario, "Who to buff shows no switch for it") return end
		if own.get() ~= false then fail(scenario, "the switch does not read unticked") end
		if not tostring(own.desc and (type(own.desc) == "function" and own.desc() or own.desc)):find("conjure a mana gem", 1, true) then
			fail(scenario, "the switch's description does not say what it does")
		end
		own.set(nil, true)
		if ns.db.profile.ownBuffs.pick.makemanagem ~= "auto" then
			fail(scenario, "ticked, the pick is " .. tostring(ns.db.profile.ownBuffs.pick.makemanagem))
		end
		if key(mine(ns)) ~= "conjuremanagem" then fail(scenario, "ticked, offered " .. key(mine(ns))) return end
		own.set(nil, false)
		if mine(ns) then fail(scenario, "unticked, offered " .. key(mine(ns))) end
	end)
end

-- ------------------------------------------------------------------ every client

do
	local scenario = "conjuregem: offered on every client that has the spell"
	local clients = {
		{ "camelot", RUBY, GEM_RUBY }, { "vanilla", RUBY, GEM_RUBY }, { "tbc", EMERALD, GEM_EMERALD },
		{ "mists", AGATE, GEM_MISTS },
	}
	for _, each in ipairs(clients) do
		local client, spell, gem = each[1], each[2], each[3]
		with(scenario, { flavour = client, known = { spell } }, function(ns)
			if not known(ns, "makemanagem") then
				fail(scenario, client .. ": knowing the conjure spell, the family is not known") return
			end
			if key(mine(ns)) ~= "conjuremanagem" then
				fail(scenario, client .. ": offered " .. key(mine(ns)) .. "; /manners debug says " .. said(ns))
				return
			end
			restock(ns, { [gem] = 1 })
			if mine(ns) then fail(scenario, client .. ": the gem in the bags, offered " .. key(mine(ns))) end
		end)
	end
	with(scenario, { flavour = "mainline", known = { AGATE } }, function(ns)
		if ns.FindOwnFamily("makemanagem") ~= nil then fail(scenario, "mainline: the family exists") end
	end)
end

do
	local scenario = "conjuregem: knowing no conjure spell, the family is not known and its switch is hidden"
	with(scenario, { known = { 1 } }, function(ns)
		if known(ns, "makemanagem") then fail(scenario, "knowing no conjure spell, the family is known") end
		if mine(ns) then fail(scenario, "knowing no conjure spell, offered " .. key(mine(ns))) end
		local own = findOption(ns.optionsTable, "own_makemanagem")
		if not own then fail(scenario, "no switch is built for it") return end
		if not own.hidden() then fail(scenario, "its switch is shown to a mage who has not learned it") end
	end)
end

do
	local scenario = "conjuregem: the switch is placed on My own buffs under the mage's own"
	with(scenario, {}, function(ns)
		if not H.placedOn(ns, "who.own_makemanagem") then
			fail(scenario, "who.own_makemanagem is not placed on My own buffs")
		end
	end)
end

do
	local scenario = "conjuregem: the debug line says the best mana gem is in your bags"
	with(scenario, { bags = { [GEM_RUBY] = 1 } }, function(ns)
		if mine(ns) then fail(scenario, "the best gem in the bags, offered " .. key(mine(ns))) end
		if not said(ns):find("your best mana gem is in your bags already", 1, true) then
			fail(scenario, "/manners debug says " .. said(ns))
		end
	end)
end
