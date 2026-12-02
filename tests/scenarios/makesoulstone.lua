-- GitHub issue 99: a warlock asked to be reminded to make a Soulstone for
-- himself. Create Soulstone (20757 and the lesser ranks, 27238 on Burning
-- Crusade) is offered when no Soulstone of any rank is in the bags and a Soul
-- Shard is (Buffs.lua, makesoulstone, `holds`, `reagent`), outside a fight and
-- standing still, on Forever, Classic Era and Burning Crusade. Off by default;
-- the setup here ticks it. Mists and retail have no create spell.
--
-- Every scenario name starts with "makesoulstone:" so the mutations in
-- tests/mutations/makesoulstone.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, findOption = H.strangers, H.freshPrompt, H.findOption

local CREATE = 20757
local SHARD = 6265
local STONE = 16896
local NAMES = {}
for _, id in ipairs({ 20757, 20756, 20755, 20752, 693, 27238 }) do NAMES[id] = "Create Soulstone" end
local ITEM_NAMES = {
	[SHARD] = "Soul Shard", [16896] = "Major Soulstone", [16895] = "Greater Soulstone", [16893] = "Soulstone",
	[16892] = "Lesser Soulstone", [5232] = "Minor Soulstone", [22116] = "Master Soulstone",
	[5512] = "Minor Healthstone",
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

-- A warlock on opts.flavour (Forever) who knows opts.known, with opts.bags,
-- standing still, level 60, in no city. opts.ticks: the families ticked at login.
local function with(scenario, opts, body)
	Mock.reset()
	Mock.setFlavour(opts.flavour or "camelot")
	Mock.class = "WARLOCK"
	world = { known = {}, bags = opts.bags or {}, speed = 0 }
	for _, id in ipairs(opts.known or { CREATE }) do world.known[id] = true end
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
		rawset(_G, "UnitLevel", function() return 70 end)
		rawset(_G, "StaticPopup_Hide", function() end)
		local ns = load(scenario)
		if not ns then return end
		-- Ticked at login, as a player who wants it has (off until ticked).
		if not opts.untick then
			for _, k in ipairs(opts.ticks or { "makesoulstone" }) do ns.defaults.profile.ownBuffs.pick[k] = "auto" end
		end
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
	local scenario = "makesoulstone: forever: no Soulstone and a Soul Shard, Create Soulstone is offered"
	with(scenario, { bags = { [SHARD] = 3 } }, function(ns)
		if not known(ns, "makesoulstone") then
			fail(scenario, "knowing Create Soulstone, the family is not known; /manners debug says " .. said(ns))
			return
		end
		local entry = mine(ns)
		if key(entry) ~= "createsoulstone" then
			fail(scenario, "offered " .. key(entry) .. "; /manners debug says " .. said(ns))
			return
		end
		ns.Prompt:ApplyTarget(entry)
		if not macro(ns):find("/cast Create Soulstone", 1, true) then fail(scenario, "the press is " .. macro(ns)) end
	end)
end

do
	local scenario = "makesoulstone: forever: a Soulstone of any rank in the bags, nothing is offered"
	for _, item in ipairs({ 16896, 16895, 16893, 16892, 5232 }) do
		with(scenario, { bags = { [SHARD] = 3 } }, function(ns)
			if key(mine(ns)) ~= "createsoulstone" then
				fail(scenario, "SKIPPED -- none in the bags, offered " .. key(mine(ns)))
				return
			end
			restock(ns, { [SHARD] = 3, [item] = 1 })
			if mine(ns) then fail(scenario, ("item %d in the bags, offered %s"):format(item, key(mine(ns)))) end
			restock(ns, { [SHARD] = 3 })
			if key(mine(ns)) ~= "createsoulstone" then
				fail(scenario, ("item %d used up, offered %s"):format(item, key(mine(ns))))
			end
		end)
	end
end

do
	local scenario = "makesoulstone: forever: no Soul Shard, nothing is offered and the debug line says so"
	with(scenario, {}, function(ns)
		if not known(ns, "makesoulstone") then fail(scenario, "the family is not known") return end
		if mine(ns) then fail(scenario, "no Soul Shard, offered " .. key(mine(ns))) end
		if not said(ns):find("Soul Shard", 1, true) then fail(scenario, "no shard and /manners debug says " .. said(ns)) end
		restock(ns, { [SHARD] = 1 })
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "a shard in the bags, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "makesoulstone: in a fight, nothing is offered"
	with(scenario, { bags = { [SHARD] = 3 } }, function(ns)
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "SKIPPED -- offered " .. key(mine(ns))) return end
		Mock.inCombat = true
		if mine(ns) then fail(scenario, "in a fight, offered " .. key(mine(ns))) end
		Mock.inCombat = false
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "the fight over, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "makesoulstone: on the move it waits; standing still it comes back"
	with(scenario, { bags = { [SHARD] = 3 } }, function(ns)
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "SKIPPED -- offered " .. key(mine(ns))) return end
		world.speed = 7
		Mock.advance(0.5)
		if mine(ns) then fail(scenario, "moving, offered " .. key(mine(ns))) end
		if not said(ns):find("waits until you stand still", 1, true) then
			fail(scenario, "the Myself lines do not say why: " .. said(ns))
		end
		world.speed = 0
		Mock.advance(2)
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "standing still again, offered " .. key(mine(ns))) end
	end)
end

do
	local scenario = "makesoulstone: off in a new profile; ticked it is offered, unticked nothing is"
	with(scenario, { bags = { [SHARD] = 3 }, untick = true }, function(ns)
		if ns.defaults.profile.ownBuffs.pick.makesoulstone ~= "off" then
			fail(scenario, "a new profile has it " .. tostring(ns.defaults.profile.ownBuffs.pick.makesoulstone))
		end
		if mine(ns) then fail(scenario, "not ticked, offered " .. key(mine(ns))) end
		local own = findOption(ns.optionsTable, "own_makesoulstone")
		if not own or own.hidden() then fail(scenario, "Who to buff shows no switch for it") return end
		own.set(nil, true)
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "ticked, offered " .. key(mine(ns))) return end
		if own.get() ~= true then fail(scenario, "the switch does not read ticked") end
		own.set(nil, false)
		if ns.db.profile.ownBuffs.pick.makesoulstone ~= "off" then
			fail(scenario, "unticked, the pick is " .. tostring(ns.db.profile.ownBuffs.pick.makesoulstone))
		end
		if mine(ns) then fail(scenario, "switched off, offered " .. key(mine(ns))) end
		own.set(nil, true)
		if key(mine(ns)) ~= "createsoulstone" then fail(scenario, "ticked again, offered " .. key(mine(ns))) end
	end)
end

-- ------------------------------------------------------------------ every client

do
	local scenario = "makesoulstone: offered on Classic Era, Forever and Burning Crusade, absent on Mists and retail"
	local clients = {
		{ "camelot", CREATE, true }, { "vanilla", CREATE, true }, { "tbc", 27238, true },
		{ "mists", 20707, false }, { "mainline", 20707, false },
	}
	for _, each in ipairs(clients) do
		local client, spell, has = each[1], each[2], each[3]
		with(scenario, { flavour = client, known = { spell }, bags = { [SHARD] = 1 } }, function(ns)
			if not has then
				if known(ns, "makesoulstone") or ns.FindOwnFamily("makesoulstone") then
					fail(scenario, client .. ": the family exists where there is no Create Soulstone")
				end
				if mine(ns) and key(mine(ns)) == "createsoulstone" then fail(scenario, client .. ": a Soulstone is offered") end
				return
			end
			if not known(ns, "makesoulstone") then
				fail(scenario, client .. ": knowing Create Soulstone, the family is not known") return
			end
			if key(mine(ns)) ~= "createsoulstone" then
				fail(scenario, client .. ": offered " .. key(mine(ns)) .. "; /manners debug says " .. said(ns))
				return
			end
			-- A stone in the bags, whatever its rank: nothing.
			restock(ns, { [SHARD] = 1, [client == "tbc" and 22116 or STONE] = 1 })
			if mine(ns) then fail(scenario, client .. ": a Soulstone in the bags, offered " .. key(mine(ns))) end
		end)
	end
end

do
	local scenario = "makesoulstone: knowing no Create Soulstone, the family is not known and its switch is hidden"
	with(scenario, { known = { 1 }, bags = { [SHARD] = 3 } }, function(ns)
		if known(ns, "makesoulstone") then fail(scenario, "knowing no Create Soulstone, the family is known") end
		if mine(ns) then fail(scenario, "knowing no Create Soulstone, offered " .. key(mine(ns))) end
		local own = findOption(ns.optionsTable, "own_makesoulstone")
		if not own then fail(scenario, "no switch is built for it") return end
		if not own.hidden() then fail(scenario, "its switch is shown to a warlock who has not learned it") end
	end)
end

do
	local scenario = "makesoulstone: the switch is placed on My own buffs under the warlock's own"
	with(scenario, {}, function(ns)
		if not H.placedOn(ns, "who.own_makesoulstone") then
			fail(scenario, "who.own_makesoulstone is not placed on My own buffs")
		end
	end)
end

do
	local scenario = "makesoulstone: the debug line says a Soulstone is in your bags"
	with(scenario, { bags = { [SHARD] = 3, [STONE] = 1 } }, function(ns)
		if mine(ns) then fail(scenario, "a Soulstone in the bags, offered " .. key(mine(ns))) end
		if not said(ns):find("a Soulstone is in your bags already", 1, true) then
			fail(scenario, "/manners debug says " .. said(ns))
		end
	end)
end

do
	local scenario = "makesoulstone: a healthstone in the bags does not count as a Soulstone"
	with(scenario, { bags = { [SHARD] = 3, [5512] = 1 }, ticks = { "makesoulstone", "makehealthstone" } }, function(ns)
		if key(mine(ns)) ~= "createsoulstone" then
			fail(scenario, "a healthstone in the bags, offered " .. key(mine(ns)) .. "; /manners debug says " .. said(ns))
		end
	end)
end
