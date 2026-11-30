-- Manners: Combat -- the prompt's own key casting a spell of your choosing in a
-- fight (off: nothing picked).
--
-- Why it is a separate route. A fight locks the prompt: what it holds at the
-- pull is what it holds until the fight ends, and its key keeps to buffs
-- (CLAUDE.md, Combat). A second line in the prompt's macro could not carry a
-- spell safely: with nobody to buff the prompt holds no macro at all, the hide
-- snippet strips it, the rota rewrites it at every press, the buff lines ahead
-- of it start the global cooldown, and the bar macro cannot copy it.
--
-- What it does instead. At the pull (PLAYER_REGEN_DISABLED, still out of the
-- lockdown) Lua points the prompt's own bound keys at a secure button of its
-- own, MannersFightKey, with an override binding; at the release it takes the
-- override away. The prompt, its macro, the hold, the hide snippet, the rota
-- and the bar macro are all left as they are, and a click on the prompt still
-- buffs and steps the rota. The button is never shown: nothing of this is on
-- the screen, ever. No override is set or cleared under the lockdown, and a
-- /reload or a login inside a fight never fires the pull, so that fight's key
-- keeps to buffs.
--
-- Three spells, each with its own target: the key itself, and the key with
-- Shift or Ctrl held (the game hands the button the modifier, and the button
-- holds an attribute set for each). Each is picked from the spells the
-- character knows: a few suggestions first, then the spellbook's own castable
-- spells, helpful ones before the rest. A spell that can go on others lands on
-- you ("me"), on your target when it is a friend and else on you ("target"),
-- or where the client resolves it on the player under the mouse first
-- ("mouse"); a spell for yourself alone always lands on you, and one meant for
-- an enemy is cast at the target. "Me" is a secure `unit = "player"` on the
-- button, the one way a self cast works on WoW Forever, where no [@unit]
-- conditional resolves. The choices are kept per class.
--
-- With the CURE (Modules/Combat/CureFight.lua, its own switch for the prompt's
-- key): a spell picked here takes the prompt's key for the whole fight and the
-- cure's route stands aside (CureFight:ArmPromptKey asks FightKey.Applies);
-- the cure keeps its own button, its own key and its own Shift and Ctrl.

local ns = assert(MannersAPI:ModuleContext("combat"), "Manners module API is missing")
local L = ns.L
local InCombatLockdown = _G.InCombatLockdown
local caps = ns.caps

local FightKey = {}
ns.FightKey = FightKey

local NAME = "MannersFightKey"
-- A key bound with a modifier of its own (SHIFT-F) holds that modifier on every
-- press: it clicks with this button name instead of the left button, and the
-- "*...-plain" attributes answer it with the plain pick whatever is held. The
-- Shift and Ctrl picks stay armed for the keys that hold no modifier.
local PLAIN_CLICK = "plain"
-- The Shift and Ctrl combinations of a plain key are bound to clicks of their
-- own name: a key bound with its modifier may reach the button with no
-- modifier said to be down, and then "shift-type1" is never read and the plain
-- pick casts instead (Dr Kief, Discord). "*type-shift" answers either way.
local MOD_CLICK = { shift = "shift", ctrl = "ctrl" }
-- The prompt's key, as Bindings.xml declares it (Options/Start.lua, Setup).

-- plain: the key alone; shift, ctrl: with that modifier held. The prefix is
-- the one the client's secure click puts in front of an attribute's name; the
-- plain pick is written with "*", the client's wildcard, which a press with
-- Shift or Ctrl held and no pick of its own for it falls back to, after the
-- modifier's own attribute.
local SLOTS = { "plain", "shift", "ctrl" }
local PREFIX = { plain = "*", shift = "shift-", ctrl = "ctrl-" }
FightKey.SLOTS = SLOTS

---------------------------------------------------------------------------
-- The suggestions
---------------------------------------------------------------------------
-- SPELLS[family][class] = ordered rows { key, id, self }. The id is rank 1:
-- on the older clients the lower ranks stay known, so ns.SpellKnown answers
-- for it, and a cast by plain name casts the top rank. `self` marks a spell
-- that only lands on you. Lay on Hands, Divine Shield, Shield Wall and Ice
-- Block are left out: too big for one key. Every id is the client's own
-- SpellName at the builds .claude/docs/data-sources.md cites (1463 is Incanter's Ward on Mists,
-- so Mana Shield stays out of it; Cloak of Shadows is not in Classic Era's or
-- Forever's data, so it is never known there).
local function r(key, id, solo) return { key = key, id = id, self = solo == true } end

local OLD = {
	PRIEST = { r("shield", 17), r("renew", 139), r("flash", 2061) },
	MAGE = { r("barrier", 11426, true), r("manashield", 1463, true) },
	DRUID = { r("rejuv", 774), r("barkskin", 22812, true) },
	PALADIN = { r("flash", 19750), r("divprot", 498, true) },
	SHAMAN = { r("lhw", 8004) },
	WARLOCK = { r("shadowward", 6229, true) },
	WARRIOR = { r("shieldblock", 2565, true), r("bloodrage", 2687, true) },
	ROGUE = { r("evasion", 5277, true), r("cloak", 31224, true) },
	HUNTER = { r("deterrence", 19263, true) },
}

local MISTS = {
	PRIEST = { r("shield", 17), r("renew", 139), r("flash", 2061) },
	MAGE = { r("barrier", 11426, true) },
	DRUID = { r("rejuv", 774), r("barkskin", 22812, true) },
	PALADIN = { r("wog", 85673), r("flash", 19750), r("divprot", 498, true) },
	SHAMAN = { r("surge", 8004) },
	WARLOCK = { r("unending", 104773, true) },
	WARRIOR = { r("shieldblock", 2565, true), r("shieldbarrier", 112048, true) },
	ROGUE = { r("evasion", 5277, true), r("cloak", 31224, true) },
	HUNTER = { r("deterrence", 19263, true) },
	DEATHKNIGHT = { r("ibf", 48792, true), r("ams", 48707, true) },
	MONK = { r("expel", 115072, true), r("fortbrew", 115203, true) },
}

local MAINLINE = {
	PRIEST = { r("shield", 17), r("renew", 139), r("flash", 2061) },
	MAGE = { r("barrier", 11426, true), r("prismatic", 235450, true), r("blazing", 235313, true) },
	DRUID = { r("rejuv", 774), r("regrowth", 8936), r("barkskin", 22812, true) },
	PALADIN = { r("wog", 85673), r("flash", 19750), r("divprot", 498, true) },
	SHAMAN = { r("surge", 8004), r("astral", 108271, true) },
	WARLOCK = { r("unending", 104773, true), r("darkpact", 108416, true) },
	WARRIOR = { r("ignorepain", 190456, true), r("shieldblock", 2565, true) },
	ROGUE = { r("crimson", 185311, true), r("evasion", 5277, true), r("cloak", 31224, true) },
	HUNTER = { r("exhil", 109304, true), r("turtle", 186265, true) },
	DEATHKNIGHT = { r("ibf", 48792, true), r("ams", 48707, true) },
	MONK = { r("vivify", 116670), r("expel", 322101, true), r("fortbrew", 115203, true) },
	DEMONHUNTER = { r("blur", 198589, true) },
	EVOKER = { r("verdant", 360995), r("scales", 363916, true) },
}

FightKey.SPELLS = { old = OLD, mists = MISTS, mainline = MAINLINE }

local FAMILY = { camelot = "old", vanilla = "old", tbc = "old", mists = "mists", mainline = "mainline" }

local function Rows()
	local flavour = ns.Flavour and ns.Flavour.flavour
	local byClass = FightKey.SPELLS[FAMILY[flavour] or "old"]
	local class = caps.class
	return class and byClass[class] or nil
end

---------------------------------------------------------------------------
-- The spellbook
---------------------------------------------------------------------------
-- Every spell the character has that a button can cast: the spellbook's own
-- list, passives, other specs' and the guild's left out. Asked once per probe
-- (it is kept on caps, which every probe empties) and only while the options
-- window or a chosen spell wants it, never on a busy path.
local function BookSpells()
	local out = {}
	local safecall = ns.safecall
	local book = _G.C_SpellBook
	local C_Spell = _G.C_Spell
	local function add(id)
		if type(id) ~= "number" then return end
		local name = ns.SpellNameFor(id)
		if type(name) ~= "string" or name == "" then return end
		if C_Spell and safecall(C_Spell.IsSpellPassive, id) == true then return end
		out[#out + 1] = { id = id, name = name }
	end
	if type(book) == "table" and type(book.GetNumSpellBookSkillLines) == "function"
		and type(book.GetSpellBookSkillLineInfo) == "function" and type(book.GetSpellBookItemInfo) == "function" then
		local bank = _G.Enum and _G.Enum.SpellBookSpellBank and _G.Enum.SpellBookSpellBank.Player or 0
		local spellType = _G.Enum and _G.Enum.SpellBookItemType and _G.Enum.SpellBookItemType.Spell or 1
		local lines = safecall(book.GetNumSpellBookSkillLines)
		for line = 1, type(lines) == "number" and lines or 0 do
			local info = safecall(book.GetSpellBookSkillLineInfo, line)
			if type(info) == "table" and not info.isGuild and (not info.offSpecID or info.offSpecID == 0) then
				local offset, count = info.itemIndexOffset or 0, info.numSpellBookItems or 0
				for i = 1, count do
					local item = safecall(book.GetSpellBookItemInfo, offset + i, bank)
					if type(item) == "table" and item.itemType == spellType and not item.isPassive then add(item.spellID) end
				end
			end
		end
	elseif type(_G.GetNumSpellTabs) == "function" and type(_G.GetSpellTabInfo) == "function"
		and type(_G.GetSpellBookItemInfo) == "function" then
		for tab = 1, safecall(_G.GetNumSpellTabs) or 0 do
			local _, _, offset, count = safecall(_G.GetSpellTabInfo, tab)
			for i = 1, type(count) == "number" and count or 0 do
				local kind, id = safecall(_G.GetSpellBookItemInfo, (offset or 0) + i, "spell")
				if kind == "SPELL" then add(id) end
			end
		end
	end
	return out
end

-- What this character can pick, kept on caps: "none" first, the suggestions
-- the spellbook has, then the spellbook's own castable spells, helpful ones
-- first and each group by name. list[i] = { key, name, kind, icon, id } with
-- kind "self" (lands on you only), "help" (can go on others) or "other" (an
-- enemy's spell, or one the client will not call helpful).
local function State()
	local state = caps.fightKey
	if state then return state end
	state = { list = { { key = "none" } }, byKey = {}, count = 0 }
	local seenName, seenId = {}, {}
	local function put(entry)
		state.list[#state.list + 1] = entry
		state.byKey[entry.key] = entry
		seenName[entry.name] = true
		seenId[entry.id] = true
	end
	local function icon(id)
		return ns.safecall(_G.C_Spell and _G.C_Spell.GetSpellTexture, id)
	end
	local rows = Rows()
	if rows then
		for _, row in ipairs(rows) do
			if ns.SpellKnown(row.id) then
				local name = ns.SpellNameFor(row.id)
				if name then
					put({ key = row.key, name = name, kind = row.self and "self" or "help", icon = icon(row.id), id = row.id })
				end
			end
		end
	end
	local helpful, rest = {}, {}
	for _, spell in ipairs(BookSpells()) do
		if not (seenName[spell.name] or seenId[spell.id]) then
			seenName[spell.name] = true
			local help = ns.safecall(_G.C_Spell and _G.C_Spell.IsSpellHelpful, spell.id) == true
			local entry = { key = "name:" .. spell.name, name = spell.name, kind = help and "help" or "other",
				icon = icon(spell.id), id = spell.id }
			local group = help and helpful or rest
			group[#group + 1] = entry
		end
	end
	local function byName(a, b) return a.name < b.name end
	table.sort(helpful, byName)
	table.sort(rest, byName)
	for _, group in ipairs({ helpful, rest }) do
		for _, entry in ipairs(group) do put(entry) end
	end
	state.count = #state.list - 1
	if caps.class then caps.fightKey = state end
	return state
end

local function Active()
	return ns.ModuleActive ~= nil and ns.ModuleActive("combat") == true
end

-- What the dropdowns offer: nothing at all while the module is off.
function FightKey.Choices()
	if not Active() then return { { key = "none" } } end
	return State().list
end

local function Profile()
	return ns.db and ns.db.profile
end

---------------------------------------------------------------------------
-- The choices, kept per class
---------------------------------------------------------------------------
-- prompt.fightKeyPicks[class][slot] = a key of the list; prompt.fightKeyWho
-- [class][slot] = "me", "target" or "mouse". Plain field reads: every
-- character shares the one profile, and a key such as "flash" means one spell
-- on a priest and another on a paladin.
local function Raw(db, slot)
	local p = db and db.prompt
	local by = p and p.fightKeyPicks
	local mine = type(by) == "table" and caps.class and by[caps.class]
	local key = type(mine) == "table" and mine[slot] or nil
	return type(key) == "string" and key or nil
end

local function Entry(db, slot)
	local key = Raw(db, slot)
	if not key or key == "none" then return nil end
	return State().byKey[key]
end

-- The choice the options window shows: "none" when there is none or the
-- character no longer has it.
function FightKey.Value(slot, db)
	db = db or Profile()
	local key = Raw(db, slot or "plain")
	if not key then return "none" end
	if key ~= "none" and not State().byKey[key] then return "none" end
	return key
end

local function SetIn(db, field, slot, value)
	local p = db and db.prompt
	local class = caps.class
	if not (p and class) then return end
	if type(p[field]) ~= "table" then p[field] = {} end
	if type(p[field][class]) ~= "table" then p[field][class] = {} end
	p[field][class][slot] = value
end

function FightKey.Set(slot, key, db)
	SetIn(db or Profile(), "fightKeyPicks", slot, key)
end

-- Where the spell lands. A "mouse" choice means "target" on a client where
-- [@mouseover] does not resolve.
function FightKey.WhoValue(slot, db)
	db = db or Profile()
	local p = db and db.prompt
	local by = p and p.fightKeyWho
	local mine = type(by) == "table" and caps.class and by[caps.class]
	local who = type(mine) == "table" and mine[slot] or nil
	if who ~= "target" and who ~= "mouse" then who = "me" end
	if who == "mouse" and not caps.conditionalTargeting then who = "target" end
	return who
end

function FightKey.SetWho(slot, who, db)
	SetIn(db or Profile(), "fightKeyWho", slot, who)
end

-- The chosen entry for a slot, only while the character still has it. The
-- saved value is never wiped, so a respec back brings it back.
function FightKey.Chosen(slot, db)
	if not Active() then return nil end
	return Entry(db or Profile(), slot or "plain")
end

function FightKey.Applies(db)
	db = db or Profile()
	return db ~= nil and db.enabled == true and FightKey.Chosen("plain", db) ~= nil
end

-- What the button does for a pick: { type = "spell", spell, unit } or
-- { type = "macro", macrotext }, nil when a macro would not fit.
--   self spell            on you
--   an enemy's spell      at your target
--   a helpful spell       me: on you; target: your target when it is a friend,
--                         else you; mouse: the player under the mouse, else a
--                         friend target, else you (where the client resolves
--                         it).
-- "Me" is a secure unit attribute, so it works where no [@player] does. On
-- WoW Forever "target" is a bare cast, which the game lands on a friendly
-- target, else on you.
function FightKey.ActionFor(entry, who)
	if entry.kind == "self" or (entry.kind == "help" and who == "me") then
		return { type = "spell", spell = entry.name, unit = "player" }
	end
	if entry.kind == "other" then
		return { type = "spell", spell = entry.name }
	end
	local macro
	if caps.conditionalTargeting then
		if who == "mouse" then
			macro = "/cast [@mouseover,help,nodead][help,nodead][@player] " .. entry.name
		else
			macro = "/cast [help,nodead][@player] " .. entry.name
		end
	else
		macro = "/cast " .. entry.name
	end
	if #macro > ns.MACRO_LIMIT then return nil end
	return { type = "macro", macrotext = macro }
end

---------------------------------------------------------------------------
-- The button and the override
---------------------------------------------------------------------------
local button, owner
local armedSig, taken, armedSlots
local dirty, settledSig, settledState = true, nil, nil

local function PreClick(_, mouse)
	if mouse ~= "LeftButton" and mouse ~= PLAIN_CLICK and mouse ~= MOD_CLICK.shift and mouse ~= MOD_CLICK.ctrl then return end
	local pending = ns.pendingClick
	if pending and ns.ExpirePendingClick then ns.ExpirePendingClick(pending, L["you used your fight key instead"]) end
	ns.Trail("press", "pressed: fight key")
end

-- Made the first time it is wanted, out of combat. Never shown: it has no key
-- of its own, only the prompt's, lent to it for a fight.
function FightKey:Create()
	if button or InCombatLockdown() then return end
	button = CreateFrame("Button", NAME, UIParent, "SecureActionButtonTemplate")
	button:RegisterForClicks("AnyDown")
	-- A key press is a down click: without this the client takes it as neither
	-- the action nor a release while ActionButtonUseKeyDown is off (Panel.lua).
	button:SetAttribute("pressAndHoldAction", true)
	for index = 2, 31 do
		if index <= 5 then button:SetAttribute("type" .. index, "none") end
		button:SetAttribute("*type" .. index, "none")
	end
	button:SetScript("PreClick", PreClick)
	button:Hide()
	owner = CreateFrame("Frame")
end

local function Write(prefix, action, suffix)
	suffix = suffix or "1"
	button:SetAttribute(prefix .. "type" .. suffix, action and action.type or nil)
	button:SetAttribute(prefix .. "spell" .. suffix, action and action.spell or nil)
	button:SetAttribute(prefix .. "macrotext" .. suffix, action and action.macrotext or nil)
	-- "" ends the client's search for a unit: a plain pick's unit must not
	-- reach a Shift pick that holds none.
	button:SetAttribute(prefix .. "unit" .. suffix, action and (action.unit or "") or nil)
end

local function Disarm()
	if armedSig ~= nil and button then
		for _, slot in ipairs(SLOTS) do Write(PREFIX[slot], nil) end
		Write("*", nil, "-" .. PLAIN_CLICK)
		Write("*", nil, "-" .. MOD_CLICK.shift)
		Write("*", nil, "-" .. MOD_CLICK.ctrl)
	end
	armedSig, armedSlots = nil, nil
end

local function HoldsModifier(key)
	local upper = key:upper()
	return upper:find("SHIFT%-") ~= nil or upper:find("CTRL%-") ~= nil or upper:find("ALT%-") ~= nil
end

-- What the profile asks for now, as one line: the settled-ness check of a scan
-- reads it, plain fields only.
local function Signature(db)
	if not (db and db.enabled == true and Active()) then return "off" end
	local parts, any = {}, false
	for _, slot in ipairs(SLOTS) do
		local key = Raw(db, slot)
		if key and key ~= "none" then any = true end
		parts[#parts + 1] = tostring(key) .. "/" .. FightKey.WhoValue(slot, db)
	end
	if not any then return "off" end
	return table.concat(parts, "|")
end

local function Arm(actions)
	local sig = {}
	for _, slot in ipairs(SLOTS) do
		local a = actions[slot]
		Write(PREFIX[slot], a)
		sig[#sig + 1] = a and (a.type .. ":" .. tostring(a.spell or a.macrotext) .. ":" .. tostring(a.unit)) or "-"
	end
	Write("*", actions.plain, "-" .. PLAIN_CLICK)
	Write("*", actions.shift, "-" .. MOD_CLICK.shift)
	Write("*", actions.ctrl, "-" .. MOD_CLICK.ctrl)
	armedSlots = { shift = actions.shift ~= nil, ctrl = actions.ctrl ~= nil }
	armedSig = table.concat(sig, "|")
end

-- At the end of a fight (out of the lockdown): the prompt has its keys back.
function FightKey:Release()
	if InCombatLockdown() then return end
	if owner then _G.ClearOverrideBindings(owner) end
	taken = nil
end

-- From a scan when Wanted says something changed, from the selects, and from
-- Take. Out of combat only: nothing changes in a fight, so a change made there
-- counts from the next pull.
function FightKey:Refresh()
	if InCombatLockdown() then return end
	if taken then self:Release() end
	local db = Profile()
	if not db then return end
	settledSig, dirty = Signature(db), false
	-- The list of spells is asked for only while one is picked, and read again
	-- after every probe (a spell learned or lost).
	settledState = settledSig ~= "off" and State() or nil
	if not FightKey.Applies(db) then
		if button then Disarm() end
		return
	end
	local actions = {}
	for _, slot in ipairs(SLOTS) do
		local entry = Entry(db, slot)
		if entry then
			actions[slot] = FightKey.ActionFor(entry, FightKey.WhoValue(slot, db))
		end
	end
	if not actions.plain then
		if button then Disarm() end
		return
	end
	if not button then self:Create() end
	if not button then return end
	Arm(actions)
end

-- Whether a scan has anything to do here: plain field reads only; the list of
-- spells is asked about only while one is chosen.
-- The lockdown is asked last, only when something changed: with nothing picked a
-- scan pays no client call for the fight key (tests/scenarios/perf-budget.lua).
function FightKey:Wanted()
	local changed = dirty
	if not changed then
		local db = Profile()
		if not (db and db.prompt) then return false end
		changed = Signature(db) ~= settledSig
			or (settledSig ~= "off" and State() ~= settledState)
	end
	if not changed then return false end
	return not InCombatLockdown()
end

-- The pull, from PLAYER_REGEN_DISABLED: still out of the lockdown, the last
-- chance to point the prompt's keys at the button.
function FightKey:Take()
	if InCombatLockdown() then return end
	self:Release()
	self:Refresh()
	local db = Profile()
	local entry = db and FightKey.Applies(db) and Entry(db, "plain")
	if not (entry and owner and button and armedSig) then return end
	local set, bound = 0, {}
	-- The prompt's own keys and those of a bar button holding the Manners macro.
	local keys = ns.PromptKeys()
	for _, key in ipairs(keys) do
		_G.SetOverrideBindingClick(owner, false, key, NAME, HoldsModifier(key) and PLAIN_CLICK or "LeftButton")
		bound[key:upper()] = true
		set = set + 1
	end
	-- A plain key with a Shift or Ctrl pick takes that combination too, over
	-- whatever the player's own bindings put on it, for this fight.
	for _, key in ipairs(keys) do
		if not HoldsModifier(key) then
			for _, mod in ipairs({ "SHIFT", "CTRL" }) do
				local combo = mod .. "-" .. key
				local slot = mod == "SHIFT" and "shift" or "ctrl"
				if armedSlots and armedSlots[slot] and not bound[combo:upper()] then
					_G.SetOverrideBindingClick(owner, false, combo, NAME, MOD_CLICK[slot])
					bound[combo:upper()] = true
				end
			end
		end
	end
	if set > 0 then
		taken = entry.name
		ns.Trail("fight", "the prompt's key casts " .. entry.name .. " this fight")
	end
end

-- A module turned off: the key given back and the button disarmed.
function FightKey:Suspend()
	if InCombatLockdown() then return end
	self:Release()
	if button then Disarm() end
	dirty = true
end

-- The spell the prompt's key casts for this fight, only while the lockdown
-- holds: the panel's line reads it (Prompt/Refresh.lua).
function FightKey:Taken()
	if InCombatLockdown() then return taken end
	return nil
end

function FightKey:Button() return button end

-- For /manners debug.
function ns.FightKeyLines()
	local db = Profile()
	local names = {}
	for _, slot in ipairs(SLOTS) do
		local entry = db and FightKey.Chosen(slot, db)
		names[#names + 1] = slot .. " " .. (entry and (entry.name .. " on " .. FightKey.WhoValue(slot, db)) or "none")
	end
	local keys = ns.PromptKeys()
	return { ("fight key: %s; armed %s; prompt keys %d; taken %s; shown %s"):format(
		table.concat(names, ", "), tostring(armedSig or "no"), #keys, tostring(taken or "no"),
		tostring(button ~= nil and button:IsShown())) }
end
