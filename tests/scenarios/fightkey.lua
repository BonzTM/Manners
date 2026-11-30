-- The prompt's own key in a fight (Modules/Combat/FightKey.lua): with a spell
-- picked under In a fight, the pull points the prompt's bound keys at a secure
-- button of its own (an override binding, set while the lockdown has not yet
-- begun) and the end of the fight takes them away. The key with Shift or Ctrl
-- held has a spell of its own, each pick has its own Who it lands on, and the
-- choices are kept per class. The button is never shown; the prompt, its
-- macro, the hold, the hide snippet and the rota are left as they are.
--
-- These hold Manners to the mock's model of override bindings
-- (SetOverrideBindingClick, ClearOverrideBindings and Mock.pressKey in
-- tests/mockapi.lua and tests/mockwidgets.lua) and of the client's secure
-- click (tests/mockmacros.lua), not to the client: whether the override takes
-- at PLAYER_REGEN_DISABLED on each client, whether a key pressed with Shift
-- held falls back to the key's own binding, and where a bare /cast lands on
-- Forever with a mob targeted, only a fight can say (STATUS.md).
--
-- Every name starts with "fightkey:" so a mutation in
-- tests/mutations/fightkey.py can name exactly one.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, owe = H.strangers, H.freshPrompt, H.owe

local PROMPT_KEY = "CLICK MannersPrompt:LeftButton"
local FIGHT_KEY = "CLICK MannersFightKey:LeftButton"
local FLAVOURS = { "camelot", "vanilla", "tbc", "mists", "mainline" }
local PEOPLE = { nameplate1 = { "Anna", "Aim" }, nameplate2 = { "Bob", "Bright" }, nameplate3 = { "Cara", "Cole" } }
local NAMES = { "Anna Aim", "Bob Bright", "Cara Cole" }
local SHIELD = "Power Word: Shield"

-- The names the client gives the spells these scenarios use.
local SPELL_NAMES = {
	[17] = "Power Word: Shield", [139] = "Renew", [2061] = "Flash Heal", [11426] = "Ice Barrier",
	[1463] = "Mana Shield", [19750] = "Flash of Light", [498] = "Divine Protection", [85673] = "Word of Glory",
	[585] = "Smite", [586] = "Fade", [588] = "Inner Fire", [15271] = "Spirit Tap", [999] = "Mind Control",
	[528] = "Cure Disease", [527] = "Dispel Magic",
}
local HELPFUL = { [17] = true, [139] = true, [2061] = true, [586] = true, [588] = true, [11426] = true }
local PASSIVE = { [15271] = true }

-- A spellbook that holds every spell there is: the priest's buffs and each
-- row of the list are known unless a scenario says what is.
local function everything()
	return setmetatable({}, { __index = function() return true end })
end

local function base(key)
	local meta = getmetatable(_G)
	local index = meta and meta.__index
	if type(index) == "function" then return index(_G, key) end
	return nil
end

local function castsSince(n)
	local out = {}
	for i = n + 1, #Mock.castLog do
		local e = Mock.castLog[i]
		if e.spell and not e.refused then out[#out + 1] = e end
	end
	return out
end

local function flat(text) return (tostring(text):gsub("\n", " / ")) end

local function findOption(node, key, seen)
	if type(node) ~= "table" then return nil end
	seen = seen or {}
	if seen[node] then return nil end
	seen[node] = true
	if type(node.args) == "table" and type(node.args[key]) == "table" then return node.args[key] end
	for _, child in pairs(node) do
		local found = findOption(child, key, seen)
		if found then return found end
	end
	return nil
end

-- The spellbook the priest's session has, in the shape C_SpellBook gives it:
-- the Priest's own tab (Power Word: Shield, Fade, Inner Fire, Smite, a passive,
-- Flash Heal), another spec's tab and the guild's.
local BOOK = {
	lines = {
		{ name = "Priest", itemIndexOffset = 0, numSpellBookItems = 6, offSpecID = 0 },
		{ name = "Other", itemIndexOffset = 6, numSpellBookItems = 1, offSpecID = 258 },
		{ name = "Guild", itemIndexOffset = 7, numSpellBookItems = 1, isGuild = true },
	},
	items = { 17, 586, 588, 585, 15271, 2061, 999, 999 },
}

local function stubBook()
	return {
		GetNumSpellBookSkillLines = function() return #BOOK.lines end,
		GetSpellBookSkillLineInfo = function(i) return BOOK.lines[i] end,
		GetSpellBookItemInfo = function(index)
			local id = BOOK.items[index]
			return id and { itemType = 1, spellID = id, isPassive = false } or nil
		end,
		IsSpellInSpellBook = function() return false end,
		IsSpellKnown = function() return false end,
	}
end

-- One session on the client `flavour`: a priest (unless opts.class) in a
-- party-less world with three people owed a buff on nameplates, the prompt's
-- key on F. opts.picks sets the plain, shift and ctrl picks of the class
-- (opts.who theirs), opts.known the spells known (everything by default),
-- opts.edit(p, ns) runs before the first scan, opts.bar puts the Manners macro
-- on a bar slot, opts.key = false binds nothing, opts.book gives the session a
-- spellbook, opts.owed = false owes nobody.
local function with(base_, flavour, body, opts)
	opts = opts or {}
	local scenario = base_ .. " (" .. flavour .. ")"
	Mock.reset()
	Mock.setFlavour(flavour)
	Mock.class = opts.class or "PRIEST"
	local known = everything()
	if opts.known then
		known = {}
		for id, on in pairs(opts.known) do known[id] = on end
	end
	Mock.knownSpells = known
	local restore = strangers(opts.people or PEOPLE)
	local savedSpell, savedBook = rawget(_G, "C_Spell"), rawget(_G, "C_SpellBook")
	local ok, err = true, nil
	local ns = load(scenario)
	if ns then
		ok, err = pcall(function()
			local real = base("C_Spell")
			rawset(_G, "C_Spell", setmetatable({
				GetSpellName = function(id) return SPELL_NAMES[id] or (real and real.GetSpellName(id)) end,
				IsSpellHelpful = function(id) return HELPFUL[id] == true end,
				IsSpellPassive = function(id) return PASSIVE[id] == true end,
			}, { __index = real }))
			if opts.book then rawset(_G, "C_SpellBook", stubBook()) end
			freshPrompt(ns, scenario)
			Mock.timers = {}
			Mock.secureActions = true
			Mock.eventSink = ns.addon
			ns.KeyNudge = nil
			ns.Guard("probe", ns.ProbeCapabilities)
			local p = ns.db.profile.prompt
			local function copy(t) local out = {} for k, v in pairs(t) do out[k] = v end return out end
			if opts.picks then
				p.fightKeyPicks = { [Mock.class] = copy(opts.picks) }
				if opts.who then p.fightKeyWho = { [Mock.class] = copy(opts.who) } end
			end
			if opts.edit then opts.edit(p, ns) end
			ns.Prompt:ApplyStyle()
			Mock.bindings = Mock.bindings or {}
			if opts.key ~= false then Mock.bindings.F = PROMPT_KEY end
			if opts.owed ~= false then
				for _, name in ipairs(opts.owed or NAMES) do owe(ns, name) end
			end
			ns.addon:Tick()
			if opts.bar then
				ns.CreateClickMacro()
				Mock.dropOnBar(2)
				ns.addon:Tick()
			end
			Mock.runTimers(0)
			body(ns, scenario, ns.db.profile.prompt)
			for _, e in ipairs(ns.errors or {}) do
				fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
			end
		end)
	end
	Mock.inCombat = false
	Mock.modifiers = {}
	rawset(_G, "C_Spell", savedSpell)
	rawset(_G, "C_SpellBook", savedBook)
	restore()
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

local function each(name, body, opts)
	for _, flavour in ipairs(FLAVOURS) do with(name, flavour, body, opts) end
end

-- The pull as the client orders it: PLAYER_REGEN_DISABLED just before the
-- lockdown, then the lockdown, then the state driver's next frame.
local function pull(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_DISABLED()
	Mock.inCombat = true
	Mock.frameEvent("PLAYER_REGEN_DISABLED")
	Mock.runTimers(0)
end

local function release(ns)
	Mock.inCombat = false
	ns.addon:PLAYER_REGEN_ENABLED()
	Mock.frameEvent("PLAYER_REGEN_ENABLED")
	Mock.runTimers(0)
end

local function overridden()
	local n = 0
	for _ in pairs(Mock.overrides or {}) do n = n + 1 end
	return n
end

local function fightButton()
	return Mock.namedFrames and Mock.namedFrames.MannersFightKey
end

-- Whether the prompt is up and armed to buff somebody before the fight, which
-- these scenarios need to say what the key does instead.
local function armed(ns, scenario)
	local button = ns.Prompt:GetButton()
	if button:GetAttribute("type1") ~= "macro" then
		fail(scenario, "SKIPPED -- the prompt is not armed before the fight")
		return false
	end
	return true
end

-- One press of F, the key a player holds the prompt on, with the modifiers
-- held that the scenario names ("shift", "ctrl").
local function pressF(mod, key)
	Mock.advance(2)
	Mock.modifiers = mod and { [mod] = true } or {}
	local done = Mock.pressKey(key or "F")
	Mock.modifiers = {}
	return done
end

local function one(scenario, before, spell, onto, label)
	local casts = castsSince(before)
	if #casts ~= 1 or casts[1].spell ~= spell then
		fail(scenario, label .. " cast " .. (casts[1] and tostring(casts[1].spell) or "nothing") .. " (" .. #casts .. " casts), wanted " .. spell)
	elseif onto and casts[1].onto ~= onto then
		fail(scenario, label .. " cast " .. spell .. " onto " .. tostring(casts[1].onto) .. ", wanted " .. onto)
	end
end

-- ------------------------------------------------------------------ 1
each("fightkey: Nothing by default leaves the key on the prompt", function(ns, scenario, p)
	if ns.FightKey.Value("plain") ~= "none" or next(p.fightKeyPicks) ~= nil or next(p.fightKeyWho) ~= nil then
		fail(scenario, "the setting is " .. tostring(ns.FightKey.Value("plain")) .. " in a new profile")
	end
	if ns.FightKey.WhoValue("plain") ~= "me" then fail(scenario, "Who it lands on defaults to " .. tostring(ns.FightKey.WhoValue("plain"))) end
	if not armed(ns, scenario) then return end
	if fightButton() then fail(scenario, "a button was made with nothing chosen") end
	pull(ns)
	if overridden() > 0 then fail(scenario, "an override binding was set with nothing chosen") end
	if ns.FightKey:Taken() then fail(scenario, "the key says it was taken with nothing chosen") end
	local before = #Mock.castLog
	pressF()
	local casts = castsSince(before)
	if #casts ~= 1 then
		fail(scenario, "the key cast " .. #casts .. " spells in the fight")
	elseif tostring(casts[1].spell):find("Shield", 1, true) then
		fail(scenario, "the key cast " .. tostring(casts[1].spell) .. " with nothing chosen")
	end
	release(ns)
end)

-- ------------------------------------------------------------------ 2
each("fightkey: a priest's key casts Power Word: Shield on herself in a fight", function(ns, scenario)
	if not armed(ns, scenario) then return end
	local button = fightButton()
	if not button then fail(scenario, "no button was made with a spell chosen") return end
	if overridden() > 0 then fail(scenario, "an override was set out of a fight") end
	local promptMacro = ns.Prompt:GetButton():GetAttribute("macrotext1")
	pull(ns)
	local over = Mock.overrides.F
	if not over then fail(scenario, "the prompt's key was not pointed anywhere at the pull") release(ns) return end
	if over.command ~= FIGHT_KEY then fail(scenario, "the key was pointed at " .. tostring(over.command)) end
	if ns.FightKey:Taken() ~= SHIELD then fail(scenario, "the key says it casts " .. tostring(ns.FightKey:Taken())) end
	local before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "F in the fight")
	local now = ns.Prompt:GetButton():GetAttribute("macrotext1") or ""
	if not now:find("/cast", 1, true) or now:find("Shield", 1, true) then
		fail(scenario, "the prompt's own macro changed: " .. flat(now) .. " (was " .. flat(promptMacro) .. ")")
	end
	release(ns)
end, { picks = { plain = "shield" } })

-- ------------------------------------------------------------------ 3
each("fightkey: out of a fight the key buffs again", function(ns, scenario)
	if not armed(ns, scenario) then return end
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "SKIPPED -- the pull took no key") release(ns) return end
	release(ns)
	if overridden() > 0 then fail(scenario, "an override binding is still set after the fight") end
	if ns.FightKey:Taken() then fail(scenario, "the key still says it is taken") end
	local before = #Mock.castLog
	pressF()
	local casts = castsSince(before)
	if #casts ~= 1 then
		fail(scenario, "F after the fight cast " .. #casts .. " spells")
	elseif casts[1].spell == SHIELD then
		fail(scenario, "F after the fight still cast Power Word: Shield")
	end
	-- The next fight takes it again.
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "the next fight did not take the key") end
	release(ns)
	if overridden() > 0 then fail(scenario, "an override is left after the second fight") end
end, { picks = { plain = "shield" } })

-- ------------------------------------------------------------------ 4
each("fightkey: who it lands on is the unit, the target's cast or the mouse's", function(ns, scenario, p)
	local button = fightButton()
	if not button then fail(scenario, "no button was made") return end
	local flavour = ns.Flavour.flavour
	local function attr(name) return button:GetAttribute(name) end
	-- Me: a secure spell on the player, on every client (no [@player] needed).
	if attr("*type1") ~= "spell" or attr("*spell1") ~= SHIELD or attr("*unit1") ~= "player" then
		fail(scenario, "Me is " .. tostring(attr("*type1")) .. " / " .. tostring(attr("*spell1")) .. " / " .. tostring(attr("*unit1")))
	end
	-- My target if it is a friend, else me: a macro; bare on Forever.
	ns.FightKey.SetWho("plain", "target")
	ns.FightKey:Refresh()
	local wantTarget = flavour == "camelot" and "/cast " .. SHIELD or "/cast [help,nodead][@player] " .. SHIELD
	if attr("*type1") ~= "macro" or attr("*macrotext1") ~= wantTarget or attr("*unit1") ~= "" then
		fail(scenario, "My target is " .. tostring(attr("*type1")) .. " / " .. flat(attr("*macrotext1")) .. ", wanted " .. wantTarget)
	end
	-- The mouse: where the client resolves it; Forever has no such choice.
	ns.FightKey.SetWho("plain", "mouse")
	ns.FightKey:Refresh()
	local wantMouse = flavour == "camelot" and "/cast " .. SHIELD
		or "/cast [@mouseover,help,nodead][help,nodead][@player] " .. SHIELD
	if attr("*macrotext1") ~= wantMouse then
		fail(scenario, "the mouse choice is " .. flat(attr("*macrotext1")) .. ", wanted " .. wantMouse)
	end
	if (ns.FightKey.WhoValue("plain") == "mouse") ~= (flavour ~= "camelot") then
		fail(scenario, "Who reads " .. ns.FightKey.WhoValue("plain") .. " on " .. flavour)
	end
	local who = findOption(ns.optionsTable, "fightKeyWho")
	if not who then fail(scenario, "no Who it lands on control") return end
	local values = who.values()
	if (values.mouse ~= nil) ~= (flavour ~= "camelot") or not (values.me and values.target) then
		fail(scenario, "the choices offered on " .. flavour .. " are wrong")
	end
	-- A press with Me back casts on the player.
	ns.FightKey.SetWho("plain", "me")
	ns.FightKey:Refresh()
	pull(ns)
	local before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "Me")
	release(ns)
	-- The target's cast: with a macro the cast carries the conditional's unit.
	ns.FightKey.SetWho("plain", "target")
	pull(ns)
	before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, nil, "My target")
	release(ns)
end, { picks = { plain = "shield" }, owed = false })

each("fightkey: a spell only for yourself lands on you whoever is picked", function(ns, scenario)
	local button = fightButton()
	if not button then fail(scenario, "no button for the mage") return end
	if button:GetAttribute("*unit1") ~= "player" or button:GetAttribute("*spell1") ~= "Ice Barrier" then
		fail(scenario, "a mage's Ice Barrier is " .. tostring(button:GetAttribute("*spell1")) .. " on " .. tostring(button:GetAttribute("*unit1")))
	end
	local who = findOption(ns.optionsTable, "fightKeyWho")
	if who and who.hidden() ~= true then fail(scenario, "Who it lands on is shown for a spell only for yourself") end
	ns.FightKey.SetWho("plain", "target")
	ns.FightKey:Refresh()
	if button:GetAttribute("*unit1") ~= "player" then fail(scenario, "Who changed where Ice Barrier lands") end
end, { picks = { plain = "barrier" }, class = "MAGE", owed = false })

-- ------------------------------------------------------------------ 5
each("fightkey: the list is the suggestions, then the spellbook's helpful spells, then the rest", function(ns, scenario)
	local function keys()
		local out = {}
		for _, entry in ipairs(ns.FightKey.Choices()) do out[#out + 1] = entry.key end
		return table.concat(out, ",")
	end
	-- Shield and Flash Heal are known and suggested; Fade and Inner Fire follow
	-- (helpful, by name); Smite the rest. The passive, another spec's spell,
	-- the guild's and a repeat of Power Word: Shield are left out.
	local want = "none,shield,flash,name:Fade,name:Inner Fire,name:Smite"
	if keys() ~= want then fail(scenario, "the list is " .. keys() .. ", wanted " .. want) end
	local list = ns.FightKey.Choices()
	if not (list[2] and list[2].name == SHIELD and list[2].kind == "help") then fail(scenario, "the first suggestion is wrong") end
	if not (list[6] and list[6].kind == "other") then fail(scenario, "Smite is not an enemy's spell") end
	local select_ = findOption(ns.optionsTable, "fightKeySpell")
	if not select_ then fail(scenario, "no select") return end
	if select_.hidden() == true then fail(scenario, "the select is hidden with spells to pick") end
	local values = select_.values()
	if values.none ~= "Nothing" or values.shield ~= SHIELD or values.renew ~= nil or values["name:Smite"] ~= "Smite" then
		fail(scenario, "the select's values are wrong: " .. tostring(values.none) .. " / " .. tostring(values.renew))
	end
	local sorted = table.concat(select_.sorting(), ",")
	if sorted ~= want then fail(scenario, "the select's order is " .. sorted) end
	-- The same list on Shift and Ctrl.
	for _, name in ipairs({ "fightKeyShift", "fightKeyCtrl" }) do
		local other = findOption(ns.optionsTable, name)
		if not other or table.concat(other.sorting(), ",") ~= want then fail(scenario, name .. " has another list") end
	end
	-- A spell learned is in its place after a probe; forgetting all leaves nothing to pick.
	Mock.knownSpells[139] = true
	ns.Guard("probe", ns.ProbeCapabilities)
	if keys() ~= "none,shield,renew,flash,name:Fade,name:Inner Fire,name:Smite" then fail(scenario, "after learning Renew the list is " .. keys()) end
	rawset(_G, "C_SpellBook", nil)
	Mock.knownSpells = {}
	ns.Guard("probe", ns.ProbeCapabilities)
	if keys() ~= "none" then fail(scenario, "with nothing known the list is " .. keys()) end
	if select_.hidden() ~= true then fail(scenario, "the select is shown with nothing to pick") end
end, { known = { [17] = true, [2061] = true }, owed = false, book = true })

-- ------------------------------------------------------------------ 6
each("fightkey: a spell of the spellbook outside the suggestions is cast at the target", function(ns, scenario)
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	if button:GetAttribute("*type1") ~= "spell" or button:GetAttribute("*spell1") ~= "Smite" then
		fail(scenario, "Smite is " .. tostring(button:GetAttribute("*type1")) .. " / " .. tostring(button:GetAttribute("*spell1")))
	end
	if button:GetAttribute("*unit1") ~= "" then fail(scenario, "an enemy's spell is aimed at " .. tostring(button:GetAttribute("*unit1"))) end
	local who = findOption(ns.optionsTable, "fightKeyWho")
	if who and who.hidden() ~= true then fail(scenario, "Who it lands on is shown for an enemy's spell") end
	pull(ns)
	local before = #Mock.castLog
	pressF()
	one(scenario, before, "Smite", "target", "F")
	release(ns)
	-- Fade, a helpful spell outside the suggestions, can go on others.
	ns.FightKey.Set("plain", "name:Fade")
	ns.FightKey:Refresh()
	if button:GetAttribute("*unit1") ~= "player" or button:GetAttribute("*spell1") ~= "Fade" then
		fail(scenario, "Fade is " .. tostring(button:GetAttribute("*spell1")) .. " on " .. tostring(button:GetAttribute("*unit1")))
	end
	if who and who.hidden() == true then fail(scenario, "Who it lands on is hidden for a helpful spell") end
end, { picks = { plain = "name:Smite" }, owed = false, book = true })

-- ------------------------------------------------------------------ 7
each("fightkey: Shift and Ctrl have a spell of their own, each with its own target", function(ns, scenario)
	if not armed(ns, scenario) then return end
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "SKIPPED -- the pull took no key") release(ns) return end
	local before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "F")
	before = #Mock.castLog
	pressF("shift")
	one(scenario, before, "Renew", nil, "Shift-F")
	if button:GetAttribute("shift-type1") ~= (ns.Flavour.flavour == "camelot" and "macro" or "macro")
		or button:GetAttribute("shift-unit1") ~= "" then
		fail(scenario, "Shift's pick is " .. tostring(button:GetAttribute("shift-type1")) .. " on " .. tostring(button:GetAttribute("shift-unit1")))
	end
	before = #Mock.castLog
	pressF("ctrl")
	one(scenario, before, "Smite", "target", "Ctrl-F")
	release(ns)
	-- Nothing on Shift: the plain pick answers a press with Shift held.
	ns.FightKey.Set("shift", "none")
	ns.FightKey:Refresh()
	pull(ns)
	before = #Mock.castLog
	pressF("shift")
	one(scenario, before, SHIELD, "player", "Shift-F with nothing on Shift")
	release(ns)
end, { picks = { plain = "shield", shift = "renew", ctrl = "name:Smite" }, who = { shift = "target" }, owed = false, book = true })

-- The Shift and Ctrl combinations the pull binds reach the button as clicks
-- of their own name, so the pick casts whether or not the client says the
-- modifier is down when a key bound with it is pressed (Dr Kief, Discord:
-- Shift and Ctrl with the key cast only the plain pick).
each("fightkey: Shift and Ctrl with the key cast their picks however the client reports the modifier", function(ns, scenario)
	if not armed(ns, scenario) then return end
	pull(ns)
	if not (Mock.overrides["SHIFT-F"] and Mock.overrides["CTRL-F"]) then
		fail(scenario, "the pull did not take Shift-F and Ctrl-F") release(ns) return
	end
	for _, case in ipairs({ { nil, "SHIFT-F", "Renew", "SHIFT-F with no modifier said" },
		{ "shift", "SHIFT-F", "Renew", "SHIFT-F with Shift said" },
		{ nil, "CTRL-F", "Smite", "CTRL-F with no modifier said" },
		{ "ctrl", "CTRL-F", "Smite", "CTRL-F with Ctrl said" } }) do
		local before = #Mock.castLog
		pressF(case[1], case[2])
		one(scenario, before, case[3], nil, case[4])
	end
	release(ns)
end, { picks = { plain = "shield", shift = "renew", ctrl = "name:Smite" }, who = { shift = "target" }, owed = false, book = true })

each("fightkey: a key that already holds Shift keeps its own pick", function(ns, scenario)
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	if button:GetAttribute("ctrl-type1") ~= "spell" then fail(scenario, "Ctrl's pick is not armed") end
	pull(ns)
	local before = #Mock.castLog
	pressF("shift", "SHIFT-F")
	one(scenario, before, SHIELD, "player", "SHIFT-F")
	release(ns)
end, { picks = { plain = "shield", shift = "renew", ctrl = "name:Smite" }, owed = false, book = true, key = false,
	edit = function() Mock.bindings = { ["SHIFT-F"] = PROMPT_KEY } end })

each("fightkey: the Shift and Ctrl rows wait for the key's own spell", function(ns, scenario)
	local names = { "fightKeyShift", "fightKeyShiftWho", "fightKeyCtrl", "fightKeyCtrlWho", "fightKeyWho" }
	for _, name in ipairs(names) do
		local option = findOption(ns.optionsTable, name)
		if not option then fail(scenario, "no " .. name) return end
		if option.hidden() ~= true then fail(scenario, name .. " is shown with nothing picked") end
	end
	local plain = findOption(ns.optionsTable, "fightKeySpell")
	if plain.hidden() == true then fail(scenario, "the key's own spell is hidden") end
	plain.set(nil, "shield")
	for _, name in ipairs({ "fightKeyShift", "fightKeyCtrl", "fightKeyWho" }) do
		if findOption(ns.optionsTable, name).hidden() == true then fail(scenario, name .. " is hidden with a spell picked") end
	end
	local shift = findOption(ns.optionsTable, "fightKeyShift")
	if findOption(ns.optionsTable, "fightKeyShiftWho").hidden() ~= true then fail(scenario, "Shift's Who is shown with nothing on Shift") end
	shift.set(nil, "renew")
	if findOption(ns.optionsTable, "fightKeyShiftWho").hidden() == true then fail(scenario, "Shift's Who is hidden for Renew") end
	if shift.get() ~= "renew" then fail(scenario, "Shift's pick reads " .. tostring(shift.get())) end
	plain.set(nil, "none")
	if shift.hidden() ~= true then fail(scenario, "Shift is shown with the key's spell set back to Nothing") end
end, { owed = false })

-- ------------------------------------------------------------------ 8
each("fightkey: the choices are kept for each class", function(ns, scenario, p)
	local function value(slot) return ns.FightKey.Value(slot) end
	ns.FightKey.Set("plain", "shield")
	ns.FightKey.Set("shift", "renew")
	ns.FightKey.SetWho("shift", "target")
	if p.fightKeyPicks.PRIEST == nil or p.fightKeyPicks.PRIEST.plain ~= "shield" then fail(scenario, "the pick is not kept under the class") end
	Mock.class = "MAGE"
	ns.Guard("probe", ns.ProbeCapabilities)
	if value("plain") ~= "none" or value("shift") ~= "none" then fail(scenario, "a mage reads the priest's picks") end
	ns.FightKey.Set("plain", "barrier")
	Mock.class = "PRIEST"
	ns.Guard("probe", ns.ProbeCapabilities)
	if value("plain") ~= "shield" or value("shift") ~= "renew" or ns.FightKey.WhoValue("shift") ~= "target" then
		fail(scenario, "the priest's picks came back as " .. value("plain") .. " / " .. value("shift"))
	end
	Mock.class = "MAGE"
	ns.Guard("probe", ns.ProbeCapabilities)
	if value("plain") ~= "barrier" then fail(scenario, "the mage's pick was lost") end
	Mock.class = "PRIEST"
	ns.Guard("probe", ns.ProbeCapabilities)
end, { owed = false })

each("fightkey: what a profile holds that is not a pick is let go", function(ns, scenario, p)
	p.fightKeyPicks = { PRIEST = { plain = "shield", shift = 5, bogus = "x" }, [7] = { plain = "x" }, MAGE = "no" }
	p.fightKeyWho = { PRIEST = { plain = "me", shift = "moon" } }
	ns.ClampSettings()
	local picks = p.fightKeyPicks
	if picks.PRIEST.plain ~= "shield" or picks.PRIEST.shift ~= nil or picks.PRIEST.bogus ~= nil or picks[7] ~= nil or picks.MAGE ~= nil then
		fail(scenario, "the picks were not cleaned")
	end
	if p.fightKeyWho.PRIEST.plain ~= "me" or p.fightKeyWho.PRIEST.shift ~= nil then fail(scenario, "Who was not cleaned") end
	p.fightKeyPicks, p.fightKeyWho = nil, "x"
	ns.ClampSettings()
	if type(p.fightKeyPicks) ~= "table" or type(p.fightKeyWho) ~= "table" then fail(scenario, "a missing table was not made") end
end, { owed = false })

-- ------------------------------------------------------------------ 9
each("fightkey: a change in a fight counts from the next one", function(ns, scenario, p)
	if not armed(ns, scenario) then return end
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	Mock.protect(button)
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "SKIPPED -- the pull took no key") release(ns) return end
	Mock.protectedCalls = {}
	local before = overridden()
	local spell = button:GetAttribute("*spell1")
	ns.FightKey.Set("plain", "renew")
	ns.Guard("fight key", ns.FightKey.Refresh, ns.FightKey)
	ns.addon:Tick()
	if #Mock.protectedCalls > 0 then
		fail(scenario, "the addon called " .. table.concat(Mock.protectedCalls, ", ") .. " on the fight key's button in the fight")
	end
	if button:GetAttribute("*spell1") ~= spell then fail(scenario, "the spell changed in the fight: " .. tostring(button:GetAttribute("*spell1"))) end
	if overridden() ~= before then fail(scenario, "the override changed in the fight") end
	local count = #Mock.castLog
	pressF()
	one(scenario, count, SHIELD, "player", "F after the change")
	release(ns)
	ns.addon:Tick()
	if button:GetAttribute("*spell1") ~= "Renew" then
		fail(scenario, "after the fight the spell is " .. tostring(button:GetAttribute("*spell1")))
	end
	pull(ns)
	count = #Mock.castLog
	pressF()
	one(scenario, count, "Renew", "player", "F in the next fight")
	release(ns)
end, { picks = { plain = "shield" } })

-- ------------------------------------------------------------------ 10
each("fightkey: nothing new is shown in a fight", function(ns, scenario)
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	local function check(when)
		if button:IsShown() then fail(scenario, "the fight key's button is shown " .. when) end
		if button:IsVisible() then fail(scenario, "the fight key's button is visible " .. when) end
	end
	check("before the fight")
	pull(ns)
	check("at the pull")
	Mock.advance(1)
	ns.addon:Tick()
	Mock.runTimers(0.5)
	pressF()
	check("in the fight")
	release(ns)
	check("after the fight")
	ns.addon:Tick()
	check("after a scan")
end, { picks = { plain = "shield" } })

-- ------------------------------------------------------------------ 11
each("fightkey: with the prompt hidden for the fight the key casts the fight spell and the prompt casts nothing", function(ns, scenario)
	local button = ns.Prompt:GetButton()
	if not armed(ns, scenario) then return end
	pull(ns)
	if not ns.Prompt:HiddenForFight() then fail(scenario, "SKIPPED -- the prompt was not hidden for the fight") release(ns) return end
	if button:GetAttribute("type1") == "macro" or button:GetAttribute("macrotext1") then
		fail(scenario, "the hidden prompt still holds a macro")
	end
	if not Mock.overrides.F then fail(scenario, "the key was not pointed at the fight key") release(ns) return end
	local before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "F with the prompt hidden")
	before = #Mock.castLog
	Mock.advance(2)
	Mock.pressBinding(PROMPT_KEY)
	if #castsSince(before) > 0 then fail(scenario, "the hidden prompt cast something") end
	release(ns)
	if overridden() > 0 then fail(scenario, "an override is left after the fight") end
end, { picks = { plain = "shield" }, bar = true, edit = function(p) p.hideInFight = true end })

-- ------------------------------------------------------------------ 12
each("fightkey: a click on the prompt still steps the rota", function(ns, scenario)
	if not armed(ns, scenario) then return end
	local header = ns.Prompt:FightHeader()
	pull(ns)
	local held = header and header:GetAttribute("manners-rota-n")
	if not (type(held) == "number" and held >= 3) then
		fail(scenario, "SKIPPED -- the rota holds " .. tostring(held))
		release(ns)
		return
	end
	if not Mock.overrides.F then fail(scenario, "the key was not pointed at the fight key") release(ns) return end
	local at = header:GetAttribute("manners-rota-i")
	local before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "F")
	if header:GetAttribute("manners-rota-i") ~= at then fail(scenario, "the fight key's press stepped the rota") end
	-- A click on the prompt: a buff, at the next person each time.
	local who = {}
	for i = 1, 2 do
		before = #Mock.castLog
		Mock.advance(2)
		Mock.pressBinding(PROMPT_KEY)
		local c = castsSince(before)
		if #c ~= 1 or tostring(c[1].spell):find("Shield", 1, true) then
			fail(scenario, "click " .. i .. " on the prompt cast " .. (c[1] and tostring(c[1].spell) or "nothing"))
		end
		who[i] = c[1] and (tostring(c[1].spell) .. " at " .. tostring(c[1].target))
	end
	if who[1] == nil or who[1] == who[2] then
		fail(scenario, "two clicks on the prompt reached " .. tostring(who[1]) .. " and " .. tostring(who[2]))
	end
	if header:GetAttribute("manners-rota-i") == at then fail(scenario, "the clicks did not step the rota") end
	release(ns)
end, { picks = { plain = "shield" } })

-- ------------------------------------------------------------------ 13
each("fightkey: a spell no longer known gives the key back to the prompt", function(ns, scenario, p)
	if not fightButton() then fail(scenario, "no button") return end
	-- Forgotten before the fight (a respec): the key stays the prompt's.
	Mock.knownSpells = {}
	ns.Guard("probe", ns.ProbeCapabilities)
	ns.addon:Tick()
	if ns.FightKey.Chosen("plain") ~= nil then fail(scenario, "a spell not known is still chosen") end
	if ns.FightKey.Applies() then fail(scenario, "the fight key applies without its spell") end
	if p.fightKeyPicks[Mock.class].plain ~= "shield" then fail(scenario, "the saved choice was wiped") end
	if fightButton():GetAttribute("*type1") then fail(scenario, "the button is still armed") end
	pull(ns)
	if overridden() > 0 then fail(scenario, "the key was taken for a spell not known") end
	release(ns)
	-- Learned again: the choice is back.
	Mock.knownSpells = everything()
	ns.Guard("probe", ns.ProbeCapabilities)
	ns.addon:Tick()
	if not fightButton():GetAttribute("*type1") then fail(scenario, "relearning did not arm the button again") end
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "the choice did not come back with the spell") end
	release(ns)
end, { picks = { plain = "shield" }, owed = false })

-- ------------------------------------------------------------------ 14
each("fightkey: no binding is touched under the lockdown", function(ns, scenario)
	if not fightButton() then fail(scenario, "no button") return end
	pull(ns)
	local over = Mock.overrides.F
	if not over then fail(scenario, "SKIPPED -- the pull took no key") release(ns) return end
	-- In the fight Take and Release are no-ops; the mock raises the client's
	-- error for any override call made under the lockdown.
	local ok, err = pcall(ns.FightKey.Take, ns.FightKey)
	if not ok then fail(scenario, "Take under the lockdown threw: " .. tostring(err)) end
	ok, err = pcall(ns.FightKey.Release, ns.FightKey)
	if not ok then fail(scenario, "Release under the lockdown threw: " .. tostring(err)) end
	ok, err = pcall(ns.FightKey.Refresh, ns.FightKey)
	if not ok then fail(scenario, "Refresh under the lockdown threw: " .. tostring(err)) end
	ok, err = pcall(ns.FightKey.Suspend, ns.FightKey)
	if not ok then fail(scenario, "Suspend under the lockdown threw: " .. tostring(err)) end
	if Mock.overrides.F ~= over then fail(scenario, "the override was changed under the lockdown") end
	release(ns)
end, { picks = { plain = "shield" }, owed = false })

-- ------------------------------------------------------------------ 15
each("fightkey: with the Combat module off nothing is offered or taken", function(ns, scenario)
	local real = ns.ModuleActive
	ns.ModuleActive = function(id) if id == "combat" then return false end return real(id) end
	local ok, err = pcall(function()
		if #ns.FightKey.Choices() ~= 1 then fail(scenario, "a module that is off still offers spells") end
		if ns.FightKey.Applies() then fail(scenario, "the fight key applies with the module off") end
		local select_ = findOption(ns.optionsTable, "fightKeySpell")
		if select_ and select_.hidden() ~= true then fail(scenario, "the select is shown with the module off") end
		ns.addon:Tick()
		pull(ns)
		if overridden() > 0 then fail(scenario, "the key was taken with the module off") end
		release(ns)
	end)
	ns.ModuleActive = real
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end, { picks = { plain = "shield" }, owed = false })

-- ------------------------------------------------------------------ 16
do
	local scenario = "fightkey: the controls sit under In a fight after the rota"
	local function holder(node, path, seen)
		if type(node) ~= "table" then return nil end
		seen = seen or {}
		if seen[node] then return nil end
		seen[node] = true
		if type(node.items) == "table" then
			for i, item in ipairs(node.items) do
				if item == path or (type(item) == "table" and item[1] == path) then return node.items, i end
			end
		end
		for _, child in pairs(node) do
			local items, at = holder(child, path, seen)
			if items then return items, at end
		end
		return nil
	end
	local function pathOf(item) return type(item) == "table" and item[1] or item end
	with(scenario, "camelot", function(ns)
		local layout = ns.WindowLayout
		if not layout then fail(scenario, "SKIPPED -- no layout") return end
		local items, at = holder(layout, "appearance.fightRota")
		if not items then fail(scenario, "appearance.fightRota is not placed") return end
		if pathOf(items[at + 1]) ~= "appearance.fightKeySpell" then fail(scenario, "the spell does not follow the rota's switch") end
		local rest = { "fightKeyWho", "fightKeyShift", "fightKeyShiftWho", "fightKeyCtrl", "fightKeyCtrlWho" }
		for i, name in ipairs(rest) do
			local item = items[at + 1 + i]
			if pathOf(item) ~= "appearance." .. name or not (type(item) == "table" and item.indent == true) then
				fail(scenario, name .. " is not the next row, indented")
			end
		end
		if not (layout.keywords and layout.keywords["appearance.fightKeySpell"]) then fail(scenario, "no search words") end
		for _, name in ipairs({ "fightKeySpell", "fightKeyWho", "fightKeyShift", "fightKeyShiftWho", "fightKeyCtrl", "fightKeyCtrlWho" }) do
			if not findOption(ns.optionsTable, name) then fail(scenario, "no " .. name .. " in the options") end
		end
		-- Every field is reset with the fight's.
		local reset = ns.OptionsPage and ns.OptionsPage.RESET and ns.OptionsPage.RESET.fight
		local have = {}
		for _, path in ipairs(reset or {}) do have[path] = true end
		if reset and not (have["prompt.fightKeyPicks"] and have["prompt.fightKeyWho"]) then fail(scenario, "the fight's reset leaves the picks") end
	end, { owed = false })
end

-- ------------------------------------------------------------------ 17
do
	local scenario = "fightkey: a spell picked here has the prompt's key and the cure keeps its own"
	local CURE = "CLICK MannersCureFight:LeftButton"
	local function setup(ns, p, picked)
		p.cureFight = true
		p.cureFightEach = false
		p.cureFightPromptKey = true
		p.hideInFight = true
		if picked then p.fightKeyPicks = { PRIEST = { plain = "shield" } } end
		ns.Guard("probe", ns.ProbeCapabilities)
		ns.addon:Tick()
		Mock.runTimers(0)
	end
	-- With nothing picked here the cure's own route takes the key (the control
	-- that shows the route works in this session); with a spell picked the
	-- spell has it and the cure's route stands aside.
	with(scenario .. " (control)", "vanilla", function(ns, name, p)
		setup(ns, p, false)
		pull(ns)
		local over = Mock.overrides.F
		if not (over and over.command == CURE) then
			fail(name, "SKIPPED -- the cure's route did not take the key: " .. tostring(over and over.command))
		end
		release(ns)
	end, { owed = false, edit = function() end })
	with(scenario, "vanilla", function(ns, name, p)
		setup(ns, p, true)
		pull(ns)
		local over = Mock.overrides.F
		if not over then fail(name, "no override at the pull") release(ns) return end
		if over.command ~= FIGHT_KEY then fail(name, "the key went to " .. tostring(over.command)) end
		if overridden() ~= 1 then fail(name, overridden() .. " keys were pointed somewhere") end
		release(ns)
		if overridden() > 0 then fail(name, "an override is left after the fight") end
	end, { owed = false })
end

-- ------------------------------------------------------------------ 18
-- The macro named Manners on an action bar button: the player presses that
-- button's key and never bound the prompt. The pull takes the key of the
-- button as it takes the prompt's own (ns.PromptKeys, Clicks.lua).
local function onSlot(ns, scenario, slot)
	ns.CreateClickMacro()
	if not Mock.dropOnBar(slot) then
		fail(scenario, "SKIPPED -- the macro could not be put on slot " .. slot)
		return false
	end
	return true
end

each("fightkey: bar key: the macro on slot 3 gives its key (ACTIONBUTTON3) to the fight key", function(ns, scenario)
	if not onSlot(ns, scenario, 3) then return end
	if overridden() > 0 then fail(scenario, "an override was set out of a fight") end
	pull(ns)
	local over = Mock.overrides["3"]
	if not over then fail(scenario, "the bar button's key was not taken at the pull") release(ns) return end
	if over.command ~= FIGHT_KEY then fail(scenario, "key 3 was pointed at " .. tostring(over.command)) end
	if ns.FightKey:Taken() ~= SHIELD then fail(scenario, "the key says it casts " .. tostring(ns.FightKey:Taken())) end
	local before = #Mock.castLog
	pressF(nil, "3")
	one(scenario, before, SHIELD, "player", "key 3 in the fight")
	release(ns)
	if overridden() > 0 then fail(scenario, "key 3 was not given back at the release") end
	if GetBindingAction("3", true) ~= "ACTIONBUTTON3" then
		fail(scenario, "key 3 is " .. tostring(GetBindingAction("3", true)) .. " after the fight")
	end
end, { picks = { plain = "shield" }, key = false, edit = function() Mock.bindings = { ["3"] = "ACTIONBUTTON3" } end })

each("fightkey: bar key: a macro on a MULTIACTIONBAR slot and on an extra bar", function(ns, scenario)
	-- Slot 30 is the sixth button of the bar on page 3 (MULTIACTIONBAR3), slot
	-- 150 the sixth of page 13 (MULTIACTIONBAR5), slot 62 the second of page 6
	-- (MULTIACTIONBAR1, the bottom left bar).
	if not onSlot(ns, scenario, 30) then return end
	Mock.cursor = nil
	PickupMacro("Manners")
	Mock.dropOnBar(150)
	PickupMacro("Manners")
	Mock.dropOnBar(62)
	pull(ns)
	for _, key in ipairs({ "N", "P", "B" }) do
		local over = Mock.overrides[key]
		if not (over and over.command == FIGHT_KEY) then
			fail(scenario, "key " .. key .. " was not taken: " .. tostring(over and over.command))
		end
	end
	if overridden() ~= 3 then fail(scenario, overridden() .. " keys were taken, wanted 3") end
	release(ns)
	if overridden() > 0 then fail(scenario, "a bar key was left taken after the fight") end
end, { picks = { plain = "shield" }, key = false, edit = function()
	Mock.bindings = { N = "MULTIACTIONBAR3BUTTON6", P = "MULTIACTIONBAR5BUTTON6", B = "MULTIACTIONBAR1BUTTON2",
		-- A bar the macro is not on keeps its key.
		M = "MULTIACTIONBAR4BUTTON6", L = "ACTIONBUTTON9" }
end })

each("fightkey: bar key: only the main bar's page on show counts for ACTIONBUTTON", function(ns, scenario)
	if not onSlot(ns, scenario, 13) then return end
	-- Slot 13 is the first button of page 2: its key is ACTIONBUTTON1 only while
	-- the main bar shows page 2.
	pull(ns)
	if overridden() > 0 then fail(scenario, "key 1 was taken with the main bar on page 1") end
	release(ns)
	Mock.actionPage = 2
	pull(ns)
	local over = Mock.overrides["1"]
	if not (over and over.command == FIGHT_KEY) then fail(scenario, "key 1 was not taken with the main bar on page 2") end
	release(ns)
end, { picks = { plain = "shield" }, key = false, edit = function() Mock.bindings = { ["1"] = "ACTIONBUTTON1" } end })

each("fightkey: bar key: the macro on no slot leaves every key alone", function(ns, scenario)
	ns.CreateClickMacro()
	Mock.cursor = nil
	-- A macro of the player's own on slot 4 is not Manners' and gives no key.
	CreateMacro("Other", "INV_MISC_NOTE_01", "/say hello", false)
	PickupMacro("Other")
	Mock.dropOnBar(4)
	Mock.bindings["4"] = "ACTIONBUTTON4"
	local keys = ns.PromptKeys()
	if #keys ~= 0 then fail(scenario, "the macro on no slot gave keys: " .. table.concat(keys, ",")) end
	pull(ns)
	if overridden() > 0 then fail(scenario, "a key was taken with the macro on no slot") end
	if ns.FightKey:Taken() then fail(scenario, "the key says it was taken with the macro on no slot") end
	release(ns)
end, { picks = { plain = "shield" }, key = false, edit = function() Mock.bindings = { ["3"] = "ACTIONBUTTON3" } end })

each("fightkey: bar key: a key bound both ways is counted once", function(ns, scenario)
	if not onSlot(ns, scenario, 25) then return end
	Mock.actionPage = 3
	-- Slot 25 is the first button of page 3: ACTIONBUTTON1 with the main bar on
	-- that page and MULTIACTIONBAR3BUTTON1 always. One key answers both, and the
	-- prompt's own command too.
	local real = rawget(_G, "GetBindingKey")
	rawset(_G, "GetBindingKey", function(command)
		if command == "ACTIONBUTTON1" or command == "MULTIACTIONBAR3BUTTON1" or command == PROMPT_KEY then return "7" end
		return real(command)
	end)
	local ok, err = pcall(function()
		local keys = ns.PromptKeys()
		if #keys ~= 1 or keys[1] ~= "7" then fail(scenario, "the keys are " .. table.concat(keys, ",") .. ", wanted 7 once") end
		pull(ns)
		if overridden() ~= 1 then fail(scenario, overridden() .. " overrides were set for one key") end
		release(ns)
	end)
	rawset(_G, "GetBindingKey", real)
	if not ok then error(err, 0) end
end, { picks = { plain = "shield" }, key = false })

each("fightkey: bar key: nothing is set under the lockdown", function(ns, scenario)
	if not onSlot(ns, scenario, 3) then return end
	Mock.inCombat = true
	local keys = ns.PromptKeys()
	if #keys ~= 0 then fail(scenario, "the bar's keys were read under the lockdown: " .. table.concat(keys, ",")) end
	ns.FightKey:Take()
	if overridden() > 0 then fail(scenario, "a key was taken under the lockdown") end
	for _, line in ipairs(Mock.printed or {}) do
		if tostring(line):find("ADDON_ACTION_BLOCKED", 1, true) then fail(scenario, "blocked: " .. tostring(line)) end
	end
	Mock.inCombat = false
end, { picks = { plain = "shield" }, key = false, edit = function() Mock.bindings = { ["3"] = "ACTIONBUTTON3" } end })

each("fightkey: bar key: a bar key that holds Shift keeps its own pick", function(ns, scenario)
	if not onSlot(ns, scenario, 3) then return end
	local button = fightButton()
	if not button then fail(scenario, "no button") return end
	if button:GetAttribute("shift-type1") == nil then fail(scenario, "Shift's pick is not armed to begin with") return end
	Mock.bindings["SHIFT-3"] = "ACTIONBUTTON3"
	Mock.bindings["3"] = nil
	ns.FightKey:Refresh()
	local line = ns.FightKeyLines()[1]
	if not line:find("prompt keys 1", 1, true) then fail(scenario, "the debug line: " .. line) end
	pull(ns)
	local before = #Mock.castLog
	pressF("shift", "SHIFT-3")
	one(scenario, before, SHIELD, "player", "SHIFT-3")
	release(ns)
end, { picks = { plain = "shield", shift = "renew" }, owed = false, book = true, key = false,
	edit = function() Mock.bindings = { ["3"] = "ACTIONBUTTON3" } end })

-- Dr Kief's: the prompt on a plain key and a bar button with the Manners
-- macro on a Shift key. Shift with the plain key still casts Shift's pick.
each("fightkey: a second key that holds Shift leaves Shift's pick on the plain key", function(ns, scenario)
	if not onSlot(ns, scenario, 3) then return end
	if not fightButton() then fail(scenario, "no button") return end
	ns.FightKey:Refresh()
	pull(ns)
	if not Mock.overrides.F then fail(scenario, "SKIPPED -- the pull took no key") release(ns) return end
	local before = #Mock.castLog
	pressF("shift")
	one(scenario, before, "Renew", nil, "Shift-F")
	before = #Mock.castLog
	pressF()
	one(scenario, before, SHIELD, "player", "F")
	release(ns)
end, { picks = { plain = "shield", shift = "renew" }, owed = false, book = true,
	edit = function() Mock.bindings = { ["SHIFT-3"] = "ACTIONBUTTON3" } end })

-- Shift with the key is taken for the fight even when the player's own
-- bindings put something else on that combination.
each("fightkey: Shift with the key casts Shift's pick over the player's own binding", function(ns, scenario)
	if not fightButton() then fail(scenario, "no button") return end
	pull(ns)
	local before = #Mock.castLog
	pressF("shift", "SHIFT-F")
	one(scenario, before, "Renew", nil, "SHIFT-F")
	release(ns)
	if Mock.overrides and Mock.overrides["SHIFT-F"] then fail(scenario, "SHIFT-F is still taken after the fight") end
	if Mock.bindings["SHIFT-F"] ~= "TOGGLEWORLDMAP" then fail(scenario, "the player's own SHIFT-F binding was changed") end
end, { picks = { plain = "shield", shift = "renew" }, owed = false, book = true,
	edit = function() Mock.bindings = { ["SHIFT-F"] = "TOGGLEWORLDMAP" } end })
