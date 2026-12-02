-- Passers-by's pets too (sources.strangerPets, issue 98). A hunter's beast or a
-- warlock's demon outside the group is offered when the player targets or
-- focuses it or its nameplate shows: a player's pet reaches the walk as an NPC
-- (Context.lua turns it away), so visit sends it round again as a stray
-- (Queue.lua, opts.strays, IterateUnits) when the client says a player controls
-- it and it has a creature family, and then offers it as a group pet is, with
-- no owner to name. Reached by its name, so a name anything near shares leaves
-- it out; never remembered, and never from the cursor alone.
--
-- Every scenario name starts with "strangerpets:" so the mutations in
-- tests/mutations/strangerpets.py can name the one that has to catch them.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt = H.strangers, H.freshPrompt

-- The globals a scenario swaps, put back after.
local TOUCHED = {
	"UnitIsPlayer", "UnitPlayerControlled", "UnitCreatureFamily", "UnitIsUnit", "UnitHasVehicleUI", "UnitCanAssist",
}

-- One session, a mage on her own unless `env` says otherwise:
--   env.names  the units that exist, by token ({ "Name" } or { "Name", "Surname" })
--   env.pets   the tokens that are a player's pet: { family = "Wolf" } (a totem
--              names none), { controlled = false } or Mock.SECRET for the
--              client's answer to UnitPlayerControlled, { hostile = true }
--   env.wild   tokens that are an NPC no player controls
--   env.same   a token that is the same unit as another ({ nameplate1 = "target" })
--   env.group  the size of the party (none), env.mana the party pets with mana
--   env.keep   leave the switch as a new profile has it, env.class the player's class (MAGE)
--   env.known  the spell ids the player knows, when the class needs it said
-- body(ns, asked): `asked` counts what the client was asked of the pet reads.
local function with(scenario, env, body)
	Mock.reset()
	if env.group then Mock.groupSize = env.group end
	if env.class then Mock.class = env.class end
	Mock.petMana = env.mana or { partypet1 = true }
	local restore = strangers(env.names or {})
	local saved = {}
	for _, name in ipairs(TOUCHED) do saved[name] = rawget(_G, name) end
	local pets, wild, same = env.pets or {}, env.wild or {}, env.same or {}
	local asked = { control = 0, family = 0 }
	local function unit(token) return same[token] or token end
	local realIsPlayer, realIsUnit, realAssist = UnitIsPlayer, UnitIsUnit, UnitCanAssist
	rawset(_G, "UnitIsPlayer", function(token)
		if pets[token] or wild[token] then return false end
		return realIsPlayer(token)
	end)
	rawset(_G, "UnitPlayerControlled", function(token)
		asked.control = asked.control + 1
		local pet = pets[token]
		if pet then
			if pet.controlled ~= nil then return pet.controlled end
			return true
		end
		return false
	end)
	rawset(_G, "UnitCreatureFamily", function(token)
		asked.family = asked.family + 1
		local pet = pets[token]
		return pet and pet.family or nil
	end)
	rawset(_G, "UnitIsUnit", function(a, b) return realIsUnit(unit(a), unit(b)) end)
	-- The client throws for a unit it cannot find: a vehicle test of nobody.
	rawset(_G, "UnitHasVehicleUI", function(token)
		if token == nil then error("Usage: UnitHasVehicleUI(unit)", 2) end
		return false
	end)
	rawset(_G, "UnitCanAssist", function(a, token)
		local pet = pets[token]
		if (pet and pet.hostile) or (wild[token] and wild[token].hostile) then return false end
		return realAssist(a, token)
	end)
	if env.known then
		Mock.knownSpells = {}
		for _, id in ipairs(env.known) do Mock.knownSpells[id] = true end
	end
	local ok, err = pcall(function()
		local ns = load(scenario)
		if not ns then return end
		freshPrompt(ns, scenario)
		local sources = ns.db.profile.sources
		sources.group, sources.strangers, sources.self = true, true, false
		if not env.keep then sources.strangerPets = true end
		ns.db.profile.filters.restoreTarget = true
		ns.Guard("probe", ns.ProbeCapabilities)
		body(ns, asked)
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	restore()
	for _, name in ipairs(TOUCHED) do rawset(_G, name, saved[name]) end
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- The queue, as a list and by the name each entry is filed under.
local function queue(ns)
	Mock.advance(4)
	local list, byName = ns.BuildQueue(), {}
	for _, entry in ipairs(list) do byName[entry.name] = entry end
	return byName, list
end

-- Every entry that is a pet.
local function pets(list)
	local out = {}
	for _, entry in ipairs(list) do
		if entry.pet then out[#out + 1] = entry end
	end
	return out
end

local function flat(text)
	return (tostring(text):gsub("\n", " / "))
end

-- The macro the prompt arms for `entry`.
local function macroFor(ns, entry)
	ns.pendingClick = nil
	ns.Prompt:InvalidateMacro()
	ns.Prompt:ApplyTarget(entry)
	return ns.Prompt:GetButton():GetAttribute("macrotext1")
end

local WOLF = { family = "Wolf" }

-- ----------------------------------------------------------- strangerpets 1
-- A new profile has it off, and with it off a passer-by's pet is turned away as
-- ever and the client is asked nothing about whose pet it is.
do
	local scenario = "strangerpets: off by default, and no passer-by's pet is offered"
	with(scenario, { keep = true, names = { target = { "Biter" } }, pets = { target = WOLF } }, function(ns, asked)
		if ns.defaults.profile.sources.strangerPets ~= false then
			fail(scenario, "the default is " .. tostring(ns.defaults.profile.sources.strangerPets) .. ", not off")
		end
		if ns.db.profile.sources.strangerPets ~= false then
			fail(scenario, "a new profile has it " .. tostring(ns.db.profile.sources.strangerPets))
		end
		local _, list = queue(ns)
		if #pets(list) > 0 then fail(scenario, "a pet was offered with the switch off") end
		if asked.control > 0 or asked.family > 0 then
			fail(scenario, "with the switch off the client was asked whose pet it is")
		end
		-- And on, the same world offers it, so the silence above is the switch's.
		ns.db.profile.sources.strangerPets = true
		if not queue(ns).Biter then fail(scenario, "SKIPPED -- the beast is not offered with the switch on either") end
	end)
end

-- ----------------------------------------------------------- strangerpets 2
-- On: the beast you target, outside the group, is offered as a pet with no
-- owner, and the press is /target by its name with [help] on the cast, so a
-- /target that finds nobody casts nothing.
do
	local scenario = "strangerpets: a passer-by's beast you target is offered, its cast line guarded with [help]"
	with(scenario, { names = { target = { "Biter" } }, pets = { target = WOLF } }, function(ns)
		local pet = queue(ns).Biter
		if not pet then
			fail(scenario, "the beast you target was not offered")
			return
		end
		if pet.pet ~= true then fail(scenario, "its entry is not marked as a pet") end
		if pet.owner ~= nil then fail(scenario, "it names an owner: " .. tostring(pet.owner)) end
		if pet.reason ~= "target" then fail(scenario, "its reason is " .. tostring(pet.reason) .. ", not target") end
		if pet.inGroup then fail(scenario, "it is in the group") end
		if pet.class ~= nil then fail(scenario, "it carries a class: " .. tostring(pet.class)) end
		local ran = macroFor(ns, pet)
		if type(ran) ~= "string" then
			fail(scenario, "no macro was armed for it")
		else
			if not ran:find("/target Biter", 1, true) then fail(scenario, "the macro reads " .. flat(ran)) end
			if not ran:find("/cast [help] Arcane Intellect", 1, true) then
				fail(scenario, "its cast is not guarded with [help]: " .. flat(ran))
			end
			if ran:find("[@", 1, true) or ran:find("nameplate", 1, true) then
				fail(scenario, "the macro names a unit: " .. flat(ran))
			end
		end
	end)
end

-- ----------------------------------------------------------- strangerpets 3
-- A pet on a nameplate is offered too, and never remembered: when the plate
-- goes it goes, since only a token can say whose pet it is and a name alone
-- could be anybody's.
do
	local scenario = "strangerpets: a passer-by's pet on a nameplate is offered and never remembered"
	with(scenario, { names = { nameplate1 = { "Fang" } }, pets = { nameplate1 = WOLF } }, function(ns)
		local pet = queue(ns).Fang
		if not pet then
			fail(scenario, "the pet on a nameplate was not offered")
			return
		end
		if pet.pet ~= true then fail(scenario, "its entry is not marked as a pet") end
		if ns.passersBy.Fang then fail(scenario, "it was remembered as a passer-by") end
		ns.nameplateUnits.nameplate1 = nil
		Mock.unitNames.nameplate1 = nil
		local after = queue(ns).Fang
		if after then fail(scenario, "it is still offered from memory after its plate went") end
	end)
end

-- ----------------------------------------------------------- strangerpets 4
-- The cursor is not a hold on the prompt for a pet, and a pet is never offered
-- from memory: a pet seen only under the cursor is passed over.
do
	local scenario = "strangerpets: a pet seen only under the cursor is not offered"
	with(scenario, { names = { mouseover = { "Biter" } }, pets = { mouseover = WOLF } }, function(ns)
		local byName, list = queue(ns)
		if byName.Biter or #pets(list) > 0 then fail(scenario, "a pet under the cursor was offered") end
		if ns.passersBy.Biter then fail(scenario, "a pet under the cursor was remembered") end
		-- And the same pet as a target is offered, so the world was right.
		Mock.unitNames.target = { "Biter" }
		if not queue(ns).Biter then fail(scenario, "SKIPPED -- the pet is not offered as the target either") end
	end)
end

-- ----------------------------------------------------------- strangerpets 5
-- It goes with Passers-by: switched off, no pet is offered and none is asked
-- about.
do
	local scenario = "strangerpets: with Passers-by off no pet is offered"
	with(scenario, { names = { target = { "Biter" } }, pets = { target = WOLF } }, function(ns, asked)
		ns.db.profile.sources.strangers = false
		local byName, list = queue(ns)
		if byName.Biter or #pets(list) > 0 then fail(scenario, "a pet was offered with Passers-by off") end
		if asked.control > 0 or asked.family > 0 then
			fail(scenario, "the client was asked whose pet it is with Passers-by off")
		end
	end)
	-- A class whose every buff goes to the group alone (a paladin with Oath of
	-- Light only) reaches no passer-by, so no pet is asked about either.
	with(scenario, { class = "PALADIN", known = { 1328548 }, names = { target = { "Biter" } }, pets = { target = WOLF } }, function(ns, asked)
		if #ns.CastableBuffs() ~= 1 or not ns.OnlyReachesGroup() then
			fail(scenario, "SKIPPED -- the paladin does not hold a buff that reaches the group alone")
			return
		end
		local _, list = queue(ns)
		if #pets(list) > 0 then fail(scenario, "a pet was offered for a buff that reaches the group alone") end
		if asked.control > 0 or asked.family > 0 then
			fail(scenario, "the client was asked whose pet it is for a buff that reaches the group alone")
		end
	end)
end

-- ----------------------------------------------------------- strangerpets 6
-- /target takes the first unit of the name, so a pet that goes by the name of
-- anything else seen is left out: a passer-by, a member of the group, your own
-- pet, a wild beast's nameplate. The same pet on its nameplate and as the
-- target is one unit, not two.
do
	local scenario = "strangerpets: a pet named as anybody else seen is left out"
	local function left(label, env)
		env.pets = env.pets or {}
		env.pets.target = env.pets.target or WOLF
		env.names.target = { "Biter" }
		with(scenario, env, function(ns)
			local byName, list = queue(ns)
			if byName.Biter and byName.Biter.pet then
				fail(scenario, "a pet was offered under the name of " .. label)
			elseif #pets(list) > 0 then
				fail(scenario, "a pet was offered beside " .. label)
			end
		end)
	end
	-- A passer-by of that name (a first word on Forever, a name elsewhere).
	left("a passer-by", { names = { nameplate2 = { "Biter", "Quill" } } })
	left("a member of the group", { group = 2, names = { party1 = { "Biter", "Hale" } } })
	left("your own pet", { names = { pet = { "Biter" } }, pets = { pet = WOLF } })
	left("a wild beast", { names = { nameplate2 = { "Biter" } }, wild = { nameplate2 = {} } })
	-- A hostile wild beast of the name, standing beside it, the same.
	left("a hostile beast", { names = { nameplate2 = { "Biter" } }, wild = { nameplate2 = { hostile = true } } })
	-- Controls: a name nobody shares, and the pet on its plate and as the target.
	with(scenario, {
		names = { target = { "Biter" }, nameplate1 = { "Biter" }, nameplate2 = { "Other" } },
		pets = { target = WOLF, nameplate1 = WOLF }, wild = { nameplate2 = {} },
		same = { nameplate1 = "target" },
	}, function(ns)
		local byName = queue(ns)
		if not (byName.Biter and byName.Biter.pet) then
			fail(scenario, "a pet seen as the target and on its plate, named as no other, was left out")
		end
	end)
	-- Your own pet on the cursor, target or plate is never offered: it is yours.
	with(scenario, {
		names = { target = { "Biter" }, pet = { "Biter" } }, pets = { target = WOLF, pet = WOLF },
		same = { target = "pet" },
	}, function(ns)
		local _, list = queue(ns)
		if #pets(list) > 0 then fail(scenario, "your own pet was offered as a passer-by's") end
	end)
end

-- ----------------------------------------------------------- strangerpets 7
-- A pet of somebody in the group, seen on a nameplate, is left to "My group's
-- pets too": with that off it is not offered here, with it on it is offered
-- once, as the member's.
do
	local scenario = "strangerpets: a group member's pet is left to My group's pets too"
	local env = {
		group = 2,
		names = { party1 = { "Gwen", "Hale" }, partypet1 = { "Zip" }, nameplate1 = { "Zip" } },
		pets = { nameplate1 = { family = "Imp" }, partypet1 = { family = "Imp" } },
		same = { nameplate1 = "partypet1" },
	}
	with(scenario, env, function(ns)
		local _, list = queue(ns)
		if #pets(list) > 0 then fail(scenario, "a group member's pet was offered with My group's pets too off") end
		ns.db.profile.sources.pets = true
		local found = pets(select(2, queue(ns)))
		if #found ~= 1 then
			fail(scenario, "SKIPPED -- the pet is offered " .. #found .. " times with My group's pets too on")
		elseif found[1].owner == nil then
			fail(scenario, "the pet was offered as a passer-by's, with no owner")
		end
	end)
end

-- ----------------------------------------------------------- strangerpets 8
-- A totem and a guardian are player controlled and have no creature family;
-- only a beast or a demon does. And one no player controls is no pet of any.
do
	local scenario = "strangerpets: a totem or a unit with no creature family is not offered"
	with(scenario, {
		names = { target = { "Searing Totem" }, nameplate1 = { "Fang" }, nameplate2 = { "Stag" } },
		pets = { target = {}, nameplate1 = { family = "Wolf", controlled = false }, nameplate2 = { family = "Stag" } },
	}, function(ns)
		local byName, list = queue(ns)
		if byName["Searing Totem"] then fail(scenario, "a totem was offered") end
		if byName.Fang then fail(scenario, "a beast no player controls was offered") end
		if not byName.Stag then fail(scenario, "SKIPPED -- the beast with a family is not offered") end
		if #pets(list) ~= 1 then fail(scenario, #pets(list) .. " pets were offered, not one") end
	end)
end

-- ----------------------------------------------------------- strangerpets 9
-- A value the client withholds is no answer: control or family secret, the pet
-- is not offered.
do
	local scenario = "strangerpets: a pet whose control or family the client withholds is not offered"
	with(scenario, {
		names = { target = { "Biter" }, nameplate1 = { "Fang" } },
		pets = { target = { family = "Wolf", controlled = Mock.SECRET }, nameplate1 = { family = Mock.SECRET } },
	}, function(ns)
		local byName, list = queue(ns)
		if byName.Biter then fail(scenario, "a pet whose control the client withholds was offered") end
		if byName.Fang then fail(scenario, "a pet whose family the client withholds was offered") end
		if #pets(list) > 0 then fail(scenario, "a pet was offered") end
	end)
end

-- ----------------------------------------------------------- strangerpets 10
-- The reason line and the tooltip say it is a passer-by's pet; nothing is said
-- to it and the ledger files nothing for it.
do
	local scenario = "strangerpets: the prompt says A passer-by's pet, says no line and files nothing in the ledger"
	with(scenario, {
		names = { target = { "Biter" }, nameplate2 = { "Hugo", "Holt" } }, pets = { target = WOLF },
	}, function(ns)
		local speech = ns.db.profile.speech
		speech.enabled, speech.onlyWhenReturning, speech.channel = true, false, "SAY"
		speech.phrases = "Here you are, {name}."
		ns.db.char.ledger = nil
		ns.Ledger.Load()
		local store = ns.db.char.ledger
		local byName = queue(ns)
		local pet, hugo = byName.Biter, byName[Mock.surnames and "Hugo Holt" or "Hugo"]
		if not (pet and hugo) then
			fail(scenario, "SKIPPED -- the pet and the passer-by are not both offered")
			return
		end
		local line = ns.Prompt:ReasonText(pet)
		if line ~= "A passer-by's pet" then fail(scenario, ("the reason line reads %q"):format(tostring(line))) end
		if ns.Prompt:ReasonText(hugo) == "A passer-by's pet" then fail(scenario, "a player is called a passer-by's pet") end
		local button = ns.Prompt:GetButton()
		macroFor(ns, pet)
		ns.db.profile.prompt.tooltip = "full"
		Mock.tooltip = {}
		if button.scripts.OnEnter then button.scripts.OnEnter(button) end
		if not table.concat(Mock.tooltip or {}, " / "):find("A passer-by's pet", 1, true) then
			fail(scenario, "the tooltip does not say it is a passer-by's pet")
		end
		if not ns.PickPhrase(hugo, 200) then
			fail(scenario, "SKIPPED -- nobody would be spoken to with these settings")
			return
		end
		if ns.PickPhrase(pet, 200) then fail(scenario, "a line was picked for a pet") end
		local ran = macroFor(ns, pet)
		if type(ran) ~= "string" or ran:find("Here you are", 1, true) then
			fail(scenario, "the macro for a pet reads " .. flat(ran))
		end
		Mock.advance(1)
		macroFor(ns, pet)
		button.scripts.PostClick(button, "LeftButton", true)
		local pending = ns.pendingClick
		if not pending then
			fail(scenario, "SKIPPED -- the press on the pet parked nothing")
			return
		end
		ns.addon:UNIT_SPELLCAST_SENT(nil, "player", nil, nil, 1459)
		if pending.pet ~= true then fail(scenario, "the press does not say it was a pet's") end
		if #store.entries ~= 0 then fail(scenario, "a buff on a pet was filed in the ledger") end
	end)
end

-- ----------------------------------------------------------- strangerpets 11
-- A hostile pet (an enemy hunter's beast) is turned away and writes no verdict
-- over its name: a passer-by of that name remembered from an earlier scan is
-- still offered from memory. The scans here do not move the clock, which would
-- let a plate's memory lapse.
do
	local scenario = "strangerpets: a hostile pet writes no verdict over its name"
	local function scan(ns)
		local list, byName = ns.BuildQueue(), {}
		for _, entry in ipairs(list) do byName[entry.name] = entry end
		return byName, list
	end
	with(scenario, { names = { nameplate9 = { "Biter" } } }, function(ns)
		local first = queue(ns).Biter
		if not first or first.pet then
			fail(scenario, "SKIPPED -- the passer-by is not offered to be remembered")
			return
		end
		if not ns.passersBy.Biter then
			fail(scenario, "SKIPPED -- the passer-by was not remembered")
			return
		end
		-- The plate goes; with nothing else, the memory offers them.
		ns.nameplateUnits.nameplate9 = nil
		Mock.unitNames.nameplate9 = nil
		local remembered = scan(ns).Biter
		if not (remembered and remembered.remembered) then
			fail(scenario, "SKIPPED -- the passer-by is not offered from memory once the plate is gone")
			return
		end
		-- Now an enemy's beast of the same name is the target.
		Mock.unitNames.target = { "Biter" }
		local realIsPlayer, realControl, realFamily, realAssist = UnitIsPlayer, UnitPlayerControlled, UnitCreatureFamily, UnitCanAssist
		rawset(_G, "UnitIsPlayer", function(token) if token == "target" then return false end return realIsPlayer(token) end)
		rawset(_G, "UnitPlayerControlled", function(token) return token == "target" end)
		rawset(_G, "UnitCreatureFamily", function(token) return token == "target" and "Wolf" or nil end)
		rawset(_G, "UnitCanAssist", function(a, token)
			if token == "target" then return false end
			return realAssist(a, token)
		end)
		local byName, list = scan(ns)
		rawset(_G, "UnitIsPlayer", realIsPlayer)
		rawset(_G, "UnitPlayerControlled", realControl)
		rawset(_G, "UnitCreatureFamily", realFamily)
		rawset(_G, "UnitCanAssist", realAssist)
		if #pets(list) > 0 then fail(scenario, "a hostile pet was offered") end
		if not byName.Biter then
			fail(scenario, "the hostile pet wrote a verdict over its name: the passer-by remembered under it is gone")
		end
	end)
end

-- ----------------------------------------------------------- strangerpets 12
-- The switch is on Who to buff, right under Passers-by and a step in, hidden
-- with it, on the page's reset list and repaired to off.
do
	local scenario = "strangerpets: the switch sits under Passers-by, hides with it, is on the reset list and is repaired to off"
	with(scenario, { keep = true }, function(ns)
		local option = H.findOption(ns.optionsTable, "strangerPets")
		if not option then
			fail(scenario, "no Passers-by's pets too control in the options")
			return
		end
		if option.type ~= "toggle" or H.optionText(option.name) ~= "Passers-by's pets too" then
			fail(scenario, "the control is a " .. tostring(option.type) .. " called " .. H.optionText(option.name))
		end
		if not H.optionText(option.desc):find("targeted by its name", 1, true) then
			fail(scenario, "its description does not say a pet is reached by its name")
		end
		local sources = ns.db.profile.sources
		sources.strangers = true
		if type(option.hidden) ~= "function" then
			fail(scenario, "it has no rule for when it is hidden")
			return
		end
		if option.hidden() then fail(scenario, "it is hidden while Passers-by is on") end
		sources.strangers = false
		if not option.hidden() then fail(scenario, "it is shown while Passers-by is off") end
		sources.strangers = true
		option.set({ "who", "strangerPets" }, true)
		if sources.strangerPets ~= true or option.get({ "who", "strangerPets" }) ~= true then
			fail(scenario, "ticking it does not write sources.strangerPets: " .. tostring(sources.strangerPets))
		end
		option.set({ "who", "strangerPets" }, false)
		if sources.strangerPets ~= false then fail(scenario, "unticking it leaves " .. tostring(sources.strangerPets)) end

		if H.layoutInToc() then
			local page, section, index = H.placedOn(ns, "who.strangerPets")
			local parentPage, parentSection, parentIndex = H.placedOn(ns, "who.strangers")
			if not page then
				fail(scenario, "the window places it on no page")
			elseif page ~= parentPage or section ~= parentSection or index <= parentIndex then
				fail(scenario, "the window does not draw it under Passers-by")
			else
				local item = section.items[index]
				if type(item) ~= "table" or item.indent ~= true then fail(scenario, "it is not a step in") end
			end
			local parents = ns.WindowLayout.parents or {}
			if parents["who.strangerPets"] ~= "who.strangers" then
				fail(scenario, "search is not told which switch shows it: " .. tostring(parents["who.strangerPets"]))
			end
		end

		for _, bad in ipairs({ "yes", 1, {} }) do
			sources.strangerPets = bad
			ns.ClampSettings()
			if sources.strangerPets ~= false then
				fail(scenario, ("a %s left in the file reads %s after the repair"):format(type(bad), tostring(sources.strangerPets)))
			end
		end
		sources.strangerPets = true
		ns.ClampSettings()
		if sources.strangerPets ~= true then fail(scenario, "the repair switched off a switch that was on") end
		local listed = false
		for _, path in ipairs(ns.OptionsPage.RESET.who or {}) do
			if path == "sources.strangerPets" then listed = true end
		end
		if not listed then fail(scenario, "Who to buff's reset does not reach the switch") end
	end)
end
