-- Well Fed (1.11.2): a player asked for a reminder to eat, as one is given to
-- put on a sharpening stone. A family of its own (Buffs.lua, FOOD) for every
-- class on the four clients with a table of it (Foods.lua, written by
-- tools/make_foods.py from each client's own data): the food in your bags that
-- gives the aura, offered when no Well Fed is on you, the best one first. Off
-- until it is switched on, since it reads every food in the bags; never while a
-- meal is on, while mounted or in a fight; the aura is read by its localised
-- name, as any of the many on a client answers to it.
--
-- Every scenario name starts with "wellfed:" so the mutations in
-- tests/mutations/wellfed.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, findOption = H.strangers, H.freshPrompt, H.findOption

local FED_NAME, MEAL_NAME = "Well Fed", "Nutritious Food"

local function said() return table.concat(Mock.printed, "\n") end
local function key(entry) return tostring(entry and entry.buff and entry.buff.key) end
local function macro(ns) return ns.Prompt:GetButton():GetAttribute("macrotext1") end

local function mine(ns)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.reason == "self" then return entry end
	end
	return nil
end

-- The world a scenario stands in: bags (item -> count), the player's auras by
-- name, his level, whether he is mounted, and which items were counted.
local world
local TOUCHED = { "C_Item", "C_Spell", "C_UnitAuras", "UnitLevel", "IsMounted", "IsSpellKnown", "IsPlayerSpell",
	"IsResting", "issecretvalue" }

local function install(ns)
	rawset(_G, "C_Spell", nil)
	local spells = C_Spell
	rawset(_G, "C_Spell", setmetatable({
		GetSpellName = function(id)
			if id == world.fed then return FED_NAME end
			if world.meals[id] then return MEAL_NAME end
			return spells.GetSpellName(id)
		end,
	}, { __index = spells }))
	rawset(_G, "C_Item", {
		GetItemCount = function(id)
			world.counted[id] = (world.counted[id] or 0) + 1
			return world.bags[id] or 0
		end,
		GetItemNameByID = function(id) return "Food " .. id end,
		RequestLoadItemDataByID = function() end,
		GetItemIconByID = function(id) return 7100000 + id end,
		GetItemInfoInstant = function(id) return id, "Consumable", "", "", 7100000 + id, 0, 5 end,
	})
	rawset(_G, "UnitLevel", function(unit)
		if unit == "player" then return world.level end
		return 12
	end)
	rawset(_G, "IsMounted", function() return world.mounted end)
	rawset(_G, "IsResting", function() return false end)
	rawset(_G, "C_UnitAuras", nil)
	local base = C_UnitAuras
	rawset(_G, "C_UnitAuras", setmetatable({
		GetAuraDataBySpellName = function(unit, name)
			if unit ~= "player" then return nil end
			if world.refuse then return world.secret end
			if name ~= FED_NAME and world.refuseMeal then return world.secret end
			if name ~= FED_NAME and world.throwMeal then error("meal aura read refused") end
			local expires = world.auras[name]
			if expires == nil then return nil end
			return { name = name, expirationTime = expires, sourceUnit = "player" }
		end,
		GetUnitAuraBySpellID = function(unit, id)
			if unit == "player" and world.refuseIds then return world.secret end
			if unit == "player" and world.throwIds then error("food aura read refused") end
			if unit == "player" and world.ids[id] then
				return { spellId = id, expirationTime = world.ids[id], sourceUnit = "player" }
			end
			local f = base and base.GetUnitAuraBySpellID
			if f then return f(unit, id) end
		end,
	}, { __index = base }))
end

-- One session as `opts.class` (a warrior) on `opts.flavour` (Forever), with
-- opts.bags, opts.level, opts.auras (name -> expiry), opts.on (the switch).
local function with(scenario, opts, body)
	Mock.reset()
	Mock.setFlavour(opts.flavour or "camelot")
	Mock.class = opts.class or "WARRIOR"
	world = { bags = opts.bags or {}, level = opts.level or 60, auras = opts.auras or {}, counted = {},
		mounted = false, meals = {}, fed = nil, refuse = false, refuseMeal = false, throwMeal = false,
		ids = {}, refuseIds = false, throwIds = false, secret = "secret meal aura" }
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local realSecret = issecretvalue
	rawset(_G, "issecretvalue", function(value)
		return value == world.secret or realSecret(value)
	end)
	local undo = strangers({})
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		local data = ns.FOODS[opts.flavour or "camelot"]
		-- Retail has no table: nothing to name or to eat.
		if data then
			world.fed = data.fed
			for _, row in ipairs(data) do world.meals[row[3]] = true end
		end
		install(ns)
		rawset(_G, "IsSpellKnown", function() return false end)
		rawset(_G, "IsPlayerSpell", function() return false end)
		Mock.playerHeld = {}
		freshPrompt(ns, scenario)
		Mock.playerHeld = {}
		if opts.on then
			ns.db.profile.ownBuffs.pick.food = "auto"
			ns.ForgetScrolls()
		end
		body(ns, data)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	undo()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.playerHeld = nil
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function stock(ns, bags)
	world.bags = bags
	ns.addon:BAG_UPDATE_DELAYED()
end

-- ------------------------------------------------------------------ the data

do
	local scenario = "wellfed: every client's table of food is whole and in order"
	with(scenario, {}, function(ns)
		local floor = { camelot = 80, vanilla = 40, tbc = 60, mists = 150 }
		for client, minimum in pairs(floor) do
			local data = ns.FOODS[client]
			if type(data) ~= "table" or #data < minimum then
				fail(scenario, ("%s has %s foods, fewer than the %d its data gives"):format(client,
					tostring(data and #data), minimum))
			else
				if type(data.fed) ~= "number" then fail(scenario, client .. " names no Well Fed spell") end
				local seen, last = {}, nil
				for i, row in ipairs(data) do
					local item, level, use = row[1], row[2], row[3]
					if type(item) ~= "number" or type(level) ~= "number" or type(use) ~= "number" then
						fail(scenario, ("%s row %d is not { item, level, spell }"):format(client, i))
						break
					end
					if row[4] ~= nil and type(row[4]) ~= "number" then
						fail(scenario, ("%s row %d has a fourth field that is not an aura id"):format(client, i))
						break
					end
					if seen[item] then fail(scenario, ("%s lists item %d twice"):format(client, item)) end
					seen[item] = true
					-- Best first: the highest level, then the lowest item id.
					if last and (level > last[2] or (level == last[2] and item < last[1])) then
						fail(scenario, ("%s row %d (%d, level %d) is out of order after %d, level %d"):format(
							client, i, item, level, last[1], last[2]))
						break
					end
					last = row
				end
			end
		end
		if ns.FOODS.mainline then fail(scenario, "retail has a table of food, which it has no way to read") end
		-- #73: Forever gave Undermine Clam Chowder Well Fed in build 71139.
		local chowder = false
		for _, row in ipairs(ns.FOODS.camelot or {}) do if row[1] == 16766 then chowder = true end end
		if not chowder then fail(scenario, "WoW Forever's Undermine Clam Chowder (16766) is not food that gives Well Fed") end
	end)
end

do
	local scenario = "wellfed: every class on a client with the table has the family, retail has none"
	for _, client in ipairs({ "camelot", "vanilla", "tbc", "mists", "mainline" }) do
		Mock.reset()
		Mock.setFlavour(client)
		local ns = load(scenario)
		if ns then
			local has, total = 0, 0
			for class, families in pairs(ns.OWN_BUFFS or {}) do
				total = total + 1
				for _, family in ipairs(families) do
					if family.food then
						has = has + 1
						if family.key ~= "food" or family.toggle ~= true or type(family.fed) ~= "number" then
							fail(scenario, client .. " " .. class .. ": the family is not a toggle named food with its aura")
						end
					end
				end
			end
			if client == "mainline" then
				if has ~= 0 then fail(scenario, "retail's classes have a food family") end
			elseif has ~= total or total == 0 then
				fail(scenario, ("%s: %d of %d classes have the food family"):format(client, has, total))
			end
			for class, families in pairs(ns.OWN_BUFFS or {}) do
				for _, family in ipairs(families) do
					if family.food and #family.spells < 40 then
						fail(scenario, client .. " " .. class .. ": the family lists " .. #family.spells .. " foods")
					end
				end
			end
		end
		Mock.reset()
	end
end

-- ------------------------------------------------------------------ the switch

do
	local scenario = "wellfed: off by default, the bags unread, and a switch on Who to buff"
	with(scenario, {}, function(ns, data)
		if ns.db.profile.ownBuffs.pick.food ~= "off" then
			fail(scenario, "Well Fed is " .. tostring(ns.db.profile.ownBuffs.pick.food) .. " on a new profile, not off")
		end
		stock(ns, { [data[1][1]] = 1 })
		if mine(ns) then fail(scenario, "food in the bags and no Well Fed, with the switch off: offered " .. key(mine(ns))) end
		mine(ns)
		for _, row in ipairs(data) do
			if world.counted[row[1]] then
				fail(scenario, "the bags were counted for food " .. row[1] .. " with the switch off")
				break
			end
		end
		local control = findOption(ns.optionsTable, "own_food")
		if not control then
			fail(scenario, "Who to buff has no Well Fed switch for a warrior")
			return
		end
		if control.type ~= "toggle" then fail(scenario, "the switch is a " .. tostring(control.type)) end
		if control.hidden and control.hidden() then fail(scenario, "the switch is hidden with no food in the bags") end
		if control.get() ~= false then fail(scenario, "the switch reads on with the profile off") end
		control.set({ "own_food" }, true)
		if ns.db.profile.ownBuffs.pick.food ~= "auto" or control.get() ~= true then
			fail(scenario, "switching it on wrote " .. tostring(ns.db.profile.ownBuffs.pick.food))
		end
		-- The bags are asked once it is on, with no event to say they changed.
		if not mine(ns) then fail(scenario, "switched on, with food in the bags: nothing offered") end
		control.set({ "own_food" }, false)
		if ns.db.profile.ownBuffs.pick.food ~= "off" then fail(scenario, "switching it off wrote " .. tostring(ns.db.profile.ownBuffs.pick.food)) end
	end)
end

do
	local scenario = "wellfed: Myself is a warrior's too, for this switch"
	with(scenario, {}, function(ns)
		local a = ns.optionsTable.args.who.args
		for _, k in ipairs({ "myselfHeader", "self", "ownCities", "own_food" }) do
			local hidden = a[k] and type(a[k].hidden) == "function" and a[k].hidden() == true
			if a[k] == nil or hidden then fail(scenario, k .. " is hidden from a warrior") end
		end
	end)
	-- Retail has no food, so a warrior there still has nothing under Myself.
	local scenario2 = "wellfed: a warrior on retail has no switch and no Myself"
	with(scenario2, { flavour = "mainline" }, function(ns)
		local a = ns.optionsTable.args.who.args
		if a.own_food then fail(scenario2, "retail has a Well Fed switch") end
		-- Hidden, all three, from a class with nothing under them: the one place
		-- left where that is so (the checks on Forever are about the opposite).
		for _, k in ipairs({ "myselfHeader", "self", "ownCities" }) do
			local hidden = a[k] and type(a[k].hidden) == "function" and a[k].hidden() == true
			if not hidden then fail(scenario2, k .. " is shown to a warrior on retail, with nothing under it") end
		end
	end)
end

-- ------------------------------------------------------------------ the offer

do
	local scenario = "wellfed: food in the bags and no Well Fed is offered, used by its item"
	with(scenario, { on = true }, function(ns, data)
		local best = data[1]
		stock(ns, { [best[1]] = 3 })
		local entry = mine(ns)
		if not entry then
			fail(scenario, "food in the bags, no Well Fed, the switch on: nothing offered")
			return
		end
		if key(entry) ~= "food" .. best[1] then
			fail(scenario, "offered " .. key(entry) .. ", not food" .. best[1])
		end
		ns.Prompt:Refresh()
		if macro(ns) ~= "/use item:" .. best[1] then
			fail(scenario, "the macro is " .. tostring(macro(ns)) .. ", not /use item:" .. best[1])
		end
		-- Named by its item, not by the spell its use casts.
		local name = ns.BuffName(entry.buff)
		if name ~= "Food " .. best[1] then fail(scenario, "the food is named " .. tostring(name)) end
	end)
end

-- Foods whose buff has a name of its own (issue 99): Dragonbreath Chili, Blessed
-- Sunfruit and the like carry the aura's id as a fourth field, read by id.
do
	local scenario = "wellfed: Dragonbreath Chili, Blessed Sunfruit and the like carry their own buff"
	local want = { [12217] = 15852, [13810] = 18125, [13813] = 18141, [11950] = 18191, [21023] = 25661 }
	local more = { [13931] = 18194 }
	for _, client in ipairs({ "camelot", "vanilla" }) do
		with(scenario, { flavour = client }, function(ns, data)
			local by = {}
			for _, row in ipairs(data) do by[row[1]] = row end
			local function check(item, aura)
				local row = by[item]
				if not row then fail(scenario, ("%s: item %d is not in the table"):format(client, item))
				elseif row[4] ~= aura then
					fail(scenario, ("%s: item %d leaves aura %s, not %d"):format(client, item, tostring(row[4]), aura))
				end
			end
			for item, aura in pairs(want) do check(item, aura) end
			if client == "vanilla" then
				for item, aura in pairs(more) do check(item, aura) end
				if not by[21217] then fail(scenario, "Sagefish Delight (21217) is not in the table")
				elseif by[21217][4] ~= nil then fail(scenario, "Sagefish Delight carries a fourth field") end
			else
				local food
				for _, family in ipairs(ns.GetOwnFamilies("WARRIOR") or {}) do
					if family.food then food = family end
				end
				local has = false
				for _, id in ipairs(food and food.fedAuras or {}) do if id == 25661 then has = true end end
				if not has then fail(scenario, "the food family's fedAuras lack 25661") end
			end
		end)
	end
end

do
	local scenario = "wellfed: a food whose buff has its own name counts as fed"
	for _, client in ipairs({ "camelot", "vanilla" }) do
		with(scenario, { on = true, flavour = client }, function(ns, data)
			stock(ns, { [data[1][1]] = 1 })
			if not mine(ns) then
				fail(scenario, client .. ": food in the bags was not offered to begin with")
				return
			end
			world.ids[25661] = GetTime() + 900
			ns.ForgetUnitAuras(ns.plain(UnitGUID("player")))
			Mock.advance(1)
			if mine(ns) then fail(scenario, client .. ": Increased Stamina up, and offered " .. key(mine(ns))) end
			world.ids[25661] = nil
			Mock.advance(1)
			if not mine(ns) then fail(scenario, client .. ": the buff gone, and the food is not offered again") end
			world.refuseIds = true
			Mock.advance(1)
			if mine(ns) then fail(scenario, client .. ": the buff read refused, and offered " .. key(mine(ns))) end
			local lines = table.concat(ns.MyselfLines(GetTime()), " / ")
			if not lines:find("will not say whether it is up", 1, true) then
				fail(scenario, client .. ": a refused read is not said to be unread: " .. lines)
			end
			world.refuseIds = false
			world.throwIds = true
			Mock.advance(1)
			if mine(ns) then fail(scenario, client .. ": the buff read threw, and offered " .. key(mine(ns))) end
			lines = table.concat(ns.MyselfLines(GetTime()), " / ")
			if not lines:find("will not say whether it is up", 1, true) then
				fail(scenario, client .. ": a thrown read is not said to be unread: " .. lines)
			end
			world.throwIds = false
		end)
	end
end

do
	local scenario = "wellfed: Well Fed up, or nothing in the bags, is not offered"
	with(scenario, { on = true }, function(ns, data)
		local best = data[1]
		if mine(ns) then fail(scenario, "nothing in the bags, and offered " .. key(mine(ns))) end
		stock(ns, { [best[1]] = 1 })
		if not mine(ns) then
			fail(scenario, "SKIPPED -- food in the bags was not offered to begin with")
			return
		end
		world.auras[FED_NAME] = GetTime() + 1500
		ns.ForgetUnitAuras(ns.plain(UnitGUID("player")))
		Mock.advance(1)
		if mine(ns) then fail(scenario, "Well Fed on you, and still offered " .. key(mine(ns))) end
		world.auras[FED_NAME] = nil
		Mock.advance(1)
		if not mine(ns) then fail(scenario, "Well Fed gone, and the food is not offered again") end
		-- A client that will not say is no reason to offer.
		world.refuse = true
		Mock.advance(1)
		if mine(ns) then fail(scenario, "the aura read refused, and offered " .. key(mine(ns))) end
		-- Not "up" either: the debug lines say the client would not say.
		local lines = table.concat(ns.MyselfLines(GetTime()), " / ")
		if not lines:find("will not say whether it is up", 1, true) then
			fail(scenario, "a refused aura read is not said to be unread: " .. lines)
		end
	end)
end

do
	local scenario = "wellfed: the best food you can use is the one offered"
	with(scenario, { on = true, level = 60 }, function(ns, data)
		local best, worst = data[1], data[#data]
		if best[2] <= worst[2] then
			fail(scenario, "SKIPPED -- the table's best and worst are the same level")
			return
		end
		stock(ns, { [best[1]] = 1, [worst[1]] = 1 })
		if key(mine(ns)) ~= "food" .. best[1] then
			fail(scenario, "with both in the bags, offered " .. key(mine(ns)) .. ", not the best, food" .. best[1])
		end
		-- Not what your level is short of: the next in the bags.
		world.level = best[2] - 1
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. worst[1] then
			fail(scenario, ("at level %d, below the best food's %d, offered %s, not food%d"):format(
				world.level, best[2], key(mine(ns)), worst[1]))
		end
		stock(ns, { [best[1]] = 1 })
		if mine(ns) then fail(scenario, "only a food above your level, and offered " .. key(mine(ns))) end
	end)
end

-- Which food (a CurseForge request, 1.11.23): the best one you can eat, as it
-- always was, the weakest first, or one in the bags by name; a food ticked under
-- Never remind me about is never picked, and one not in the bags falls back.
do
	local scenario = "wellfed: Which food picks the best, the weakest first, or one by name"
	with(scenario, { on = true, level = 60 }, function(ns, data)
		local best, worst = data[1], data[#data]
		if best[2] <= worst[2] then
			fail(scenario, "SKIPPED -- the table's best and worst are the same level")
			return
		end
		local own = ns.db.profile.ownBuffs
		if own.foodOrder ~= "best" then fail(scenario, "by default the order is " .. tostring(own.foodOrder)) end
		stock(ns, { [best[1]] = 1, [worst[1]] = 1 })
		if key(mine(ns)) ~= "food" .. best[1] then fail(scenario, "by default offered " .. key(mine(ns))) end
		own.foodOrder = "weakest"
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. worst[1] then
			fail(scenario, "the weakest first offered " .. key(mine(ns)) .. ", not food" .. worst[1])
		end
		-- The weakest left out: the next weakest.
		own.leave["food" .. worst[1]] = true
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. best[1] then
			fail(scenario, "the weakest ticked under Never remind me about, offered " .. key(mine(ns)))
		end
		own.leave["food" .. worst[1]] = false
		-- A food by name, over the best.
		own.foodOrder = "food" .. worst[1]
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. worst[1] then
			fail(scenario, "naming food" .. worst[1] .. " offered " .. key(mine(ns)))
		end
		-- ... but not if it is ticked to be left out ...
		own.leave["food" .. worst[1]] = true
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. best[1] then
			fail(scenario, "the food named is ticked to leave out, and offered " .. key(mine(ns)))
		end
		own.leave["food" .. worst[1]] = false
		-- ... and not if it is out of the bags: the best answers.
		stock(ns, { [best[1]] = 1 })
		Mock.advance(1)
		if key(mine(ns)) ~= "food" .. best[1] then
			fail(scenario, "the food named is not in the bags, and offered " .. key(mine(ns)))
		end
	end)
end

do
	local scenario = "wellfed: the Which food choice lists the foods, reads and writes, and is repaired"
	with(scenario, { on = true, level = 60 }, function(ns, data)
		local best, worst = data[1], data[#data]
		local control = findOption(ns.optionsTable, "ownFoodChoice")
		if not control then fail(scenario, "Who to buff has no Which food") return end
		stock(ns, { [best[1]] = 1, [worst[1]] = 1 })
		local values, order = control.values(), control.sorting()
		if not (values.best and values.weakest and values["food" .. best[1]] and values["food" .. worst[1]]) then
			fail(scenario, "Which food does not list the two ways and the foods in the bags")
		end
		if order[1] ~= "best" or order[2] ~= "weakest" then fail(scenario, "Which food does not open on the two ways") end
		if control.get() ~= "best" then fail(scenario, "a new profile reads " .. tostring(control.get())) end
		control.set(nil, "food" .. worst[1])
		if ns.db.profile.ownBuffs.foodOrder ~= "food" .. worst[1] or control.get() ~= "food" .. worst[1] then
			fail(scenario, "picking a food wrote " .. tostring(ns.db.profile.ownBuffs.foodOrder))
		end
		-- Out of the bags it reads as the best, which is what Manners does then.
		stock(ns, { [best[1]] = 1 })
		if control.get() ~= "best" then fail(scenario, "a food not in the bags reads " .. tostring(control.get())) end
		if control.hidden() then fail(scenario, "hidden with Well Fed on") end
		ns.db.profile.ownBuffs.pick.food = "off"
		if not control.hidden() then fail(scenario, "shown with Well Fed off") end
		-- A damaged value is repaired; a food's key is kept; it travels with a profile.
		ns.db.profile.ownBuffs.foodOrder = "nonsense"
		ns.ClampSettings()
		if ns.db.profile.ownBuffs.foodOrder ~= "best" then fail(scenario, "a damaged order was left as " .. tostring(ns.db.profile.ownBuffs.foodOrder)) end
		ns.db.profile.ownBuffs.foodOrder = "food" .. worst[1]
		ns.ClampSettings()
		if ns.db.profile.ownBuffs.foodOrder ~= "food" .. worst[1] then fail(scenario, "a food's key was not kept") end
		local text = ns.ExportSettings and ns.ExportSettings() or ""
		if not text:find("ownBuffs.foodOrder=food" .. worst[1], 1, true) then
			fail(scenario, "the export does not carry the order: " .. tostring(text))
		end
	end)
end

do
	local scenario = "wellfed: not while a meal is on, nor mounted"
	with(scenario, { on = true }, function(ns, data)
		local best = data[1]
		stock(ns, { [best[1]] = 2 })
		if not mine(ns) then
			fail(scenario, "SKIPPED -- food was not offered to begin with")
			return
		end
		-- Eating one: its use spell's aura, by name. A second press with another
		-- food would cut the meal short.
		world.auras[MEAL_NAME] = GetTime() + 18
		Mock.advance(1)
		if mine(ns) then fail(scenario, "a meal is on, and another food is offered: " .. key(mine(ns))) end
		world.auras[MEAL_NAME] = nil
		Mock.advance(1)
		if not mine(ns) then fail(scenario, "the meal is over, Well Fed is not on, and nothing is offered") end
		world.mounted = true
		Mock.advance(1)
		if mine(ns) then fail(scenario, "mounted, and offered food: " .. key(mine(ns))) end
		world.mounted = false
		Mock.advance(1)
		if not mine(ns) then fail(scenario, "dismounted, and nothing is offered") end
	end)
end

do
	local scenario = "wellfed: a secret or thrown meal read never offers a second food"
	with(scenario, { on = true }, function(ns, data)
		local best = data[1]
		stock(ns, { [best[1]] = 2 })
		if not mine(ns) then
			fail(scenario, "SKIPPED -- food was not offered with a plain absent meal aura")
			return
		end
		world.refuseMeal = true
		Mock.advance(1)
		if mine(ns) then fail(scenario, "a secret meal read offered " .. key(mine(ns))) end
		world.refuseMeal = false
		Mock.advance(1)
		if not mine(ns) then fail(scenario, "a plain absent meal aura did not offer after the secret") end
		world.throwMeal = true
		Mock.advance(1)
		if mine(ns) then fail(scenario, "a thrown meal read offered " .. key(mine(ns))) end
		world.throwMeal = false
		Mock.advance(1)
		if not mine(ns) then fail(scenario, "a plain absent meal aura did not offer after the throw") end
	end)
end

do
	local scenario = "wellfed: /manners debug says why food is not offered"
	with(scenario, { on = true }, function(ns, data)
		local best = data[1]
		stock(ns, { [best[1]] = 1 })
		world.mounted = true
		Mock.advance(1)
		local said_ = table.concat(ns.MyselfLines(GetTime()), " / ")
		if not said_:find("Well Fed", 1, true) then
			fail(scenario, "a mounted player's debug lines do not name Well Fed: " .. said_)
		end
	end)
end

-- ------------------------------------------------------------------ the other clients

for _, client in ipairs({ "vanilla", "tbc", "mists" }) do
	local scenario = "wellfed: " .. client .. " offers its own table's food"
	-- Past every level its best food asks.
	with(scenario, { flavour = client, on = true, level = 100 }, function(ns, data)
		local best = data[1]
		stock(ns, { [best[1]] = 1 })
		local entry = mine(ns)
		if not entry or key(entry) ~= "food" .. best[1] then
			fail(scenario, client .. ": offered " .. key(entry) .. ", not food" .. best[1])
		end
	end)
end

-- ------------------------------------------------------------------ the page's order
-- A player found the foods to leave out at the foot of Myself, far from Well
-- Fed, and each scroll's switch above the Scrolls switch they hang from. Each
-- sub-option now sits right under its switch, one step further in.

do
	local scenario = "wellfed: the foods to leave out sit under Well Fed, one step further in, and only foods"
	local layout
	with(scenario, { on = true }, function(ns, data)
		layout = ns.WindowLayout
		-- Two foods this warrior can eat, in the bags.
		local bags, n = {}, 0
		for _, row in ipairs(data) do
			if row[2] <= 60 and n < 2 then
				bags[row[1]] = 3
				n = n + 1
			end
		end
		stock(ns, bags)
		local food = findOption(ns.optionsTable, "own_leave_food")
		local rest = findOption(ns.optionsTable, "own_leave")
		if not food then fail(scenario, "Who to buff has no list of foods to leave out") return end
		if food.hidden() then fail(scenario, "with Well Fed on and food in the bags, the list of foods is hidden") end
		local values = food.values()
		local count = 0
		for _ in pairs(values) do count = count + 1 end
		if count < 1 then fail(scenario, "the list of foods to leave out is empty with food in the bags") end
		local others = rest and rest.values() or {}
		for k in pairs(values) do
			if others[k] then fail(scenario, "a food is in the general list too: " .. tostring(k)) end
		end
		-- One tick in it is the same tick the rest of Manners reads.
		local k = next(values)
		food.set(nil, k, true)
		if ns.db.profile.ownBuffs.leave[k] ~= true or not food.get(nil, k) then fail(scenario, "a food ticked was not kept") end
		food.set(nil, k, false)
		-- Well Fed off: the list goes with it.
		ns.db.profile.ownBuffs.pick.food = "off"
		if not food.hidden() then fail(scenario, "with Well Fed off the list of foods is still shown") end
	end)
	if not layout then return end
	local items
	for _, page in pairs(layout.pages or {}) do
		for _, section in ipairs(page.sections or {}) do
			for i, item in ipairs(section.items or {}) do
				if (type(item) == "table" and item[1] or item) == "who.own_food" then items = { section.items, i } end
			end
		end
	end
	if not items then fail(scenario, "Well Fed is not on the page") return end
	-- Which food (1.11.23), then the foods to leave out, each one step further in.
	local choice = items[1][items[2] + 1]
	if not (type(choice) == "table" and choice[1] == "who.ownFoodChoice" and choice.indent == true) then
		fail(scenario, "Which food is not right under Well Fed, one step further in")
	end
	local after = items[1][items[2] + 2]
	if not (type(after) == "table" and after[1] == "who.own_leave_food" and after.indent == true) then
		fail(scenario, "the foods to leave out are not right under Well Fed, one step further in")
	end
end

do
	local scenario = "wellfed: the Scrolls switch comes before the scrolls, each scroll one step further in"
	with(scenario, {}, function(ns)
		local layout = ns.WindowLayout
		local list
		for _, page in pairs(layout.pages or {}) do
			for _, section in ipairs(page.sections or {}) do
				for _, item in ipairs(section.items or {}) do
					if (type(item) == "table" and item[1] or item) == "who.ownScrolls" then list = section.items end
				end
			end
		end
		if not list then fail(scenario, "the Scrolls switch is not on the page") return end
		local at = {}
		for i, item in ipairs(list) do
			local path = type(item) == "table" and item[1] or item
			at[path] = { i, type(item) == "table" and item.indent or nil }
		end
		local switch = at["who.ownScrolls"]
		for _, stat in ipairs({ "agility", "strength", "protection", "intellect", "stamina", "spirit" }) do
			local s = at["who.own_scroll" .. stat]
			if not s then
				fail(scenario, "the scroll of " .. stat .. " is not on the page")
			elseif s[1] < switch[1] then
				fail(scenario, "the scroll of " .. stat .. " is above the Scrolls switch it hangs from")
			elseif s[2] ~= true then
				fail(scenario, "the scroll of " .. stat .. " is not one step further in than the Scrolls switch")
			end
		end
		local pet = at["who.ownPetChoice"]
		if not (pet and pet[2] == true) then fail(scenario, "Which pet is not one step further in than Companion pet") end
	end)
end

-- My food, stones and oils after everybody else (ownBuffs.itemsLast), asked for
-- on CurseForge (GitHub issue 27): your bag items step behind passers-by, so a
-- busy place offers other people first.
do
	local scenario = "wellfed: my food goes after everybody else with the switch on"
	with(scenario, { on = true }, function(ns, data)
		stock(ns, { [data[1][1]] = 1 })
		local entry = mine(ns)
		if not entry then fail(scenario, "food in the bags and no Well Fed: nothing offered") return end
		if entry.priority ~= ns.PRIORITY.self then
			fail(scenario, "with the switch off the food stands at " .. tostring(entry.priority) .. ", not with your own buffs")
		end
		local control = findOption(ns.optionsTable, "ownItemsLast")
		if not control then fail(scenario, "Who to buff has no switch to put my food last") return end
		if control.hidden and control.hidden() then fail(scenario, "the switch is hidden from a warrior with food") end
		if control.get() ~= false then fail(scenario, "the switch reads on with a new profile") end
		control.set({ "ownItemsLast" }, true)
		if ns.db.profile.ownBuffs.itemsLast ~= true then fail(scenario, "switching it on wrote nothing") end
		entry = mine(ns)
		if not entry then fail(scenario, "switched on: the food is no longer offered at all") return end
		if not (entry.priority > ns.PRIORITY.nearby) then
			fail(scenario, "switched on, the food stands at " .. tostring(entry.priority) .. ", ahead of passers-by")
		end
		control.set({ "ownItemsLast" }, false)
		entry = mine(ns)
		if not (entry and entry.priority == ns.PRIORITY.self) then fail(scenario, "switched off again, the food did not come back first") end
	end)
end
