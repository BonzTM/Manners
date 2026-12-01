-- Manners -- options: the Start here tab.

local ADDON, ns = ...
local L = ns.L
local Page = ns.OptionsPage
local P, S, F, SP, PR = Page.P, Page.S, Page.F, Page.SP, Page.PR
local HasClassBuffs, HasPrompt, OffersSelf, TAB = Page.HasClassBuffs, Page.HasPrompt, Page.OffersSelf, Page.TAB
local RefTo, TabOf = Page.RefTo, function(path) return Page.TabOf(path) or "" end
local HasMinimapButton, CompartmentShown, DragPanelUp = Page.HasMinimapButton, Page.CompartmentShown, Page.DragPanelUp

local LDBIcon = LibStub("LibDBIcon-1.0", true)

---------------------------------------------------------------------------
-- Setup: the key, the macro and the game's key bindings window
---------------------------------------------------------------------------

local Setup = {}
ns.Setup = Setup

-- The binding Bindings.xml declares: a click on the prompt's secure button.
Setup.COMMAND = "CLICK MannersPrompt:LeftButton"

function Setup.CanBind()
	return type(GetBindingKey) == "function" and type(SetBinding) == "function"
		and type(SaveBindings) == "function"
end

-- Every key on the command, in the order the game lists them: the prompt's,
-- or another binding of Bindings.xml's (the break-free button's, Look's In a
-- fight).
function Setup.Keys(command)
	if type(GetBindingKey) ~= "function" then return {} end
	command = command or Setup.COMMAND
	local ok, keys = pcall(function() return { GetBindingKey(command) } end)
	if not ok or type(keys) ~= "table" then return {} end
	local out = {}
	for _, key in ipairs(keys) do
		if type(key) == "string" and key ~= "" then out[#out + 1] = key end
	end
	return out
end

-- The first key that buffs the prompted player (or works `command`), or nil.
function Setup.Key(command)
	return Setup.Keys(command)[1]
end

-- Put the command on one key, or on none for "" or nil. Key bindings are the
-- game's, saved with its binding set rather than in the profile, so this works
-- on every profile. SetBinding is refused in combat, so nothing happens there;
-- the control that calls this is greyed out in combat anyway. `command` is
-- the prompt's unless named, and `said(key, was)` the line for a key taken
-- from another binding (each command its own: the break-free key casts a
-- spell, it buffs nobody).
function Setup.SetKey(key, command, said)
	if InCombatLockdown() or not Setup.CanBind() then return false end
	command = command or Setup.COMMAND
	return ns.Guard("key binding", function()
		for _, old in ipairs(Setup.Keys(command)) do SetBinding(old) end
		if type(key) == "string" and key ~= "" then
			local was = type(GetBindingAction) == "function" and GetBindingAction(key) or ""
			if type(was) == "string" and was ~= "" and was ~= command then
				local name = tostring(_G["BINDING_NAME_" .. was] or was)
				-- A caller's line may be "" to say nothing.
				local line = said and said(key, name)
					or L["%s was bound to %s; it now buffs the prompted player."]:format(key, name)
				if line ~= "" then ns.addon:Print(line) end
			end
			SetBinding(key, command)
		end
		SaveBindings(GetCurrentBindingSet and GetCurrentBindingSet() or 1)
		ns.RefreshOptionsDisplay()
	end)
end

-- Unverified on the Camelot client: whether Settings.KEYBINDINGS_CATEGORY_ID
-- exists there. Without either route the button hides itself, and the key
-- control on Start here still does the job.
function Setup.CanOpenBindings()
	if type(Settings) == "table" and type(Settings.OpenToCategory) == "function"
		and Settings.KEYBINDINGS_CATEGORY_ID ~= nil then
		return true
	end
	return type(KeyBindingFrame_LoadUI) == "function"
end

-- The game's key bindings, where Manners has a section of its own. The
-- standalone options window is shut first: it sits above the Settings window,
-- as it does above the ledger. Refused in combat. Answers whether it opened.
function Setup.OpenBindings()
	if InCombatLockdown() then return false end
	ns.CloseOptions()
	if type(Settings) == "table" and type(Settings.OpenToCategory) == "function"
		and Settings.KEYBINDINGS_CATEGORY_ID ~= nil
		and pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID) then
		return true
	end
	if type(KeyBindingFrame_LoadUI) == "function" then
		return (pcall(function()
			KeyBindingFrame_LoadUI()
			ShowUIPanel(KeyBindingFrame)
		end))
	end
	return false
end

-- Where the macro Put Manners on an action bar writes is, or nil.
local function MacroIndex()
	if type(GetMacroIndexByName) ~= "function" then return nil end
	local ok, index = pcall(GetMacroIndexByName, ns.CLICK_MACRO_NAME or "Manners")
	if ok and type(index) == "number" and index > 0 then return index end
end

-- Whether it is there.
function Setup.MacroMade()
	return MacroIndex() ~= nil
end

-- Whether the macro the button put on the cursor is still there to drop. The
-- flag is Clicks.lua's, set when the pick-up took; it goes once the cursor holds
-- something else, so the line saying where to drop it goes with it. Another
-- macro on the cursor (one picked up from the macro window) is something else.
function Setup.Carrying()
	if not ns.macroOnCursor then return false end
	if type(GetCursorInfo) == "function" then
		local kind, index = GetCursorInfo()
		if kind == "macro" and (type(index) ~= "number" or index == MacroIndex()) then return true end
	end
	ns.macroOnCursor = false
	return false
end

-- The game's macro window, so the macro just made is there to drag. Out of
-- combat only, and this window shut first, as for the key bindings.
function Setup.OpenMacros()
	if InCombatLockdown() or type(ShowMacroFrame) ~= "function" then return false end
	ns.CloseOptions()
	return (pcall(ShowMacroFrame))
end

---------------------------------------------------------------------------
-- the reminder to put Manners on a key
--
-- Most players never bind one, and can then only click the prompt. Start here
-- says "No key yet" in its second step until there is one; and a while after
-- a login, out of combat, one line in chat says where to set it: once a
-- session, on three logins at most for a character (db.char.keyReminders),
-- never on the first login Manners sees it (that one has the welcome to
-- read), and not at all with the switch under step 2 off (keyReminder), a key
-- bound, or the Manners macro made for an action bar.
---------------------------------------------------------------------------

Setup.REMINDERS = 3
-- Seconds after the login's own lines (Core.lua asks for it then).
ns.KEY_NUDGE_AFTER = 20

local reminder = { due = false, said = false, lead = false }

-- Why the reminder keeps quiet, as a word for /manners debug, or nil when it
-- would speak at the next login.
function Setup.ReminderHeld()
	local db = ns.db
	local profile, char = db and db.profile, db and db.char
	if type(profile) ~= "table" or type(char) ~= "table" then return "no settings" end
	if profile.enabled == false then return "Manners is off" end
	if profile.keyReminder == false then return "switched off" end
	-- Its line would be dropped (Core.lua, addon:Print), and must not be
	-- counted as said: it waits for a login with the chat back on.
	if profile.silentChat == true then return "chat messages are hidden" end
	if not HasPrompt() then return "no prompt for this class" end
	if not Setup.CanBind() then return "no key bindings here" end
	if Setup.Key() then return "a key is set" end
	if Setup.MacroMade() then return "the Manners macro is made" end
	if (tonumber(char.keyReminders) or 0) >= Setup.REMINDERS then return "said three times" end
	return nil
end

-- /manners debug's line: the key, and where the reminder stands.
function Setup.ReminderLine()
	local char = ns.db and ns.db.char
	local told = type(char) == "table" and tonumber(char.keyReminders) or 0
	return ("key: %s | reminder: %s (said %d of %d)"):format(tostring(Setup.Key() or "none"),
		Setup.ReminderHeld() or "due at a login", told, Setup.REMINDERS)
end

-- `login` is the login's own call, which makes it due; any other call (a
-- fight ending) only says what a fight held back. Answers whether it spoke.
function ns.KeyNudge(login)
	if login then reminder.due = true end
	if not reminder.due or reminder.said then return false end
	-- Not in a fight: Core asks again as it ends.
	if InCombatLockdown() then return false end
	reminder.said = true
	local char = ns.db and ns.db.char
	if type(char) ~= "table" then return false end
	-- The first login Manners sees a character is only noted.
	if char.keyReminders == nil then
		char.keyReminders = 0
		return false
	end
	if Setup.ReminderHeld() then return false end
	char.keyReminders = (tonumber(char.keyReminders) or 0) + 1
	ns.addon:Print(L["Manners has no key yet: with one, a key press buffs whoever the prompt shows. |cffffd100/manners|r opens %s, where step 2 sets it (reminder %d of %d)."]
		:format(TAB.general, char.keyReminders, Setup.REMINDERS))
	-- The line says /manners opens Start here: so it does, once.
	reminder.lead = true
	return true
end

-- The page a bare /manners opens: Start here for the first one typed after
-- the reminder said so, while there is still no key and no macro; nil (the
-- page the window was last on) at any other time.
function Setup.ReminderPage()
	if not reminder.lead then return nil end
	reminder.lead = false
	if Setup.Key() or Setup.MacroMade() then return nil end
	return "general"
end

-- How many other characters use the profile this one is on, from AceDB's own
-- record of who uses which. 0 where the database cannot say.
function Setup.SharedWith()
	local db = ns.db
	local sv, keys = db and db.sv, db and db.keys
	if type(sv) ~= "table" or type(sv.profileKeys) ~= "table" or type(keys) ~= "table"
		or type(db.GetCurrentProfile) ~= "function" then
		return 0
	end
	local current = db:GetCurrentProfile()
	local n = 0
	for char, profile in pairs(sv.profileKeys) do
		if profile == current and char ~= keys.char then n = n + 1 end
	end
	return n
end

-- Whether the profile named after this character is already in the saved
-- file with something in it: made here once and left for a shared one since,
-- or picked on the Profiles tab. AceDB's CopyProfile empties the profile it
-- copies into before it copies, so going back to this one must never copy.
-- An empty one counts as none: AceDB strips the defaults from a profile it
-- leaves, so one nobody changed is empty, and copying into it loses nothing.
-- Empty, that is, but for what the repair at load (ClampSettings, Core.lua)
-- writes into every profile it meets, which AceDB keeps because none of it is
-- a default: its two stamps, the first run it starts as, and the Roleplay
-- lines it fills an empty phrase box with. A profile picked on the Profiles
-- tab and left without a change holds those and nothing else.
local function OnlyVisited(own)
	for key, value in pairs(own) do
		if key == "prompt" and type(value) == "table" then
			for k, v in pairs(value) do
				if not ((k == "anchorCarried" or k == "offsetsUnscaled") and v == true) then return false end
			end
		elseif key == "speech" and type(value) == "table" then
			for k, v in pairs(value) do
				if k ~= "phrases" or not (v == ns.PhraseSetText("roleplay")
					or ns.EnglishPhraseSet(v) == "roleplay") then
					return false
				end
			end
		elseif key == "menuView" and type(value) == "string" then
			-- The options window's view: stamped too, and no setting is lost
			-- with it.
		elseif key == "ownBuffs" and type(value) == "table" then
			-- The two elixir slots' stamp (Core.lua, ns.SplitElixirs): no setting
			-- either. A switch it carried over on the way is one, and counts.
			for k, v in pairs(value) do
				if not (k == "elixirsSplit" and v == true) then return false end
			end
		elseif key == "battle" and type(value) == "table" then
			-- The battlegrounds' own stamp (Battle.lua, `carried`): no setting
			-- either. A switch it unticked on the way is one, and counts.
			for k, v in pairs(value) do
				if not (k == "carried" and v == true) then return false end
			end
		elseif key == "moments" and type(value) == "table" then
			-- The combat cards' one-time layout stamp (Modules/Combat/Init.lua,
			-- placesMigrated): no setting either.
			for k, v in pairs(value) do
				if not (k == "placesMigrated" and v == true) then return false end
			end
		elseif (key == "optionalModulesMigratedCharacters"
				or key == "optionalCombatMigratedCharacters") and type(value) == "table" then
			for _, done in pairs(value) do if done ~= true then return false end end
		elseif not ((key == "firstRun" and (value == "pending" or value == "existing"))
			or key == "optionalModulesMigrated" and value == true
			or key == "optionalCombatMigrated" and value == true
			or key == "moduleWelcome1125" and value == true) then
			return false
		end
	end
	return true
end

function Setup.OwnProfileExists()
	local db = ns.db
	local sv, keys = db and db.sv, db and db.keys
	if type(sv) ~= "table" or type(sv.profiles) ~= "table" or type(keys) ~= "table"
		or keys.char == nil then
		return false
	end
	local own = sv.profiles[keys.char]
	return type(own) == "table" and not OnlyVisited(own)
end

-- Whether the button below has anything to do: somebody else is on this
-- profile, and it is not the one named after this character. On that one it
-- is the others who came here, and leaving is theirs to do on the Profiles tab.
function Setup.CanOwnProfile()
	local db = ns.db
	return Setup.SharedWith() > 0 and db:GetCurrentProfile() ~= db.keys.char
end

-- A profile of this character's own, named after it, starting as a copy of
-- the shared one -- or, when it already has one, back to that one as it was
-- left. A profile switch moves the prompt and rewrites its macro, so it waits
-- for the fight to end, as the minimap menu's switch does.
function Setup.OwnProfile()
	local db = ns.db
	if InCombatLockdown() or not (db.SetProfile and db.CopyProfile and db.GetCurrentProfile
		and type(db.keys) == "table" and db.keys.char) then
		return false
	end
	return ns.Guard("own profile", function()
		local shared, mine = db:GetCurrentProfile(), db.keys.char
		if shared == mine then
			-- Already on it: nothing to make, and a press that did nothing
			-- without a word would read as broken. The button is hidden here,
			-- so this is one left on a page drawn before a switch elsewhere,
			-- and the redraw takes it away.
			if Setup.SharedWith() > 0 then
				ns.addon:Print(L["Your other characters are using this character's settings (profile: %s); they can pick their own on %s."]:format(mine, ns.TabName("profiles.choose")))
			else
				ns.addon:Print(L["This character now has its own settings (profile: %s)."]:format(mine))
			end
			ns.RefreshOptionsDisplay()
			return
		end
		-- Asked before the switch, which makes the profile if it is not there.
		local kept = Setup.OwnProfileExists()
		db:SetProfile(mine)
		if kept then
			ns.addon:Print(L["This character is back on its own settings (profile: %s)."]:format(mine))
		else
			db:CopyProfile(shared)
			ns.addon:Print(L["This character now has its own settings (profile: %s)."]:format(mine))
		end
		ns.RefreshOptionsDisplay()
	end)
end

---------------------------------------------------------------------------
-- Quick: the presets on Start here
--
-- Each preset writes plain profile fields, the same ones the controls on the
-- other tabs write, then runs the hooks their setters run. InvalidateMacro and
-- ApplyStyle already hold off in combat and catch up when the fight ends, so a
-- preset picked in combat never touches the secure button.
---------------------------------------------------------------------------

local Quick = {}
ns.QuickSetup = Quick

-- A field by its path from the profile, "sources.owed" style.
function Quick.Get(path)
	local node = ns.db.profile
	for part in path:gmatch("[^%.]+") do
		if type(node) ~= "table" then return nil end
		node = node[part]
	end
	return node
end

function Quick.Set(path, value)
	local node = ns.db.profile
	local parts = {}
	for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
	for i = 1, #parts - 1 do
		if type(node[parts[i]]) ~= "table" then node[parts[i]] = {} end
		node = node[parts[i]]
	end
	node[parts[#parts]] = value
end

-- Who to offer to. Never touches sources.asked (reading chat is its own
-- opt-in), the buff, the speech or the look -- nor the group buffs and the
-- ready-check and revived priorities, which are fine-tuning on Who to buff that
-- every choice leaves as it found them. "nearby" is a new profile's defaults,
-- so a fresh profile shows it; the entries are ordered so that exactly one can
-- match.
--
-- `applyOnly` fields are written when the choice is picked and then left to the
-- player: changing one is fine-tuning the choice, not leaving it, so the
-- dropdown does not turn to Custom over it.
--
-- "Myself" (sources.self) is one of them in every choice. "Only people who buff
-- me" switches it off, which is what its name says; the others switch it on,
-- so moving on from that one does not lose it. Never compared: a profile from
-- before 1.2 gains the switch on by default with nothing changed by hand, and
-- must not turn to "Custom (changed by hand)"; the summary under the dropdown
-- says whether you are offered.
Quick.WHO = {
	{ key = "favours", name = L["Only people who buff me"], set = {
		["sources.owed"] = true, ["sources.group"] = false, ["sources.strangers"] = false,
		["filters.whenBuffed"] = "skip", ["sources.self"] = false,
	}, applyOnly = { ["sources.self"] = true } },
	{ key = "group", name = L["People who buff me, and my group"], set = {
		["sources.owed"] = true, ["sources.group"] = true, ["sources.strangers"] = false,
		["filters.whenBuffed"] = "skip", ["sources.self"] = true,
	}, applyOnly = { ["sources.self"] = true } },
	-- How far "near" reaches is what the dropdown's tooltip invites tuning.
	{ key = "nearby", name = L["Everyone near me"], set = {
		["sources.owed"] = true, ["sources.group"] = true, ["sources.strangers"] = true,
		["filters.whenBuffed"] = "skip", ["filters.proximity"] = "near",
		["sources.self"] = true,
	}, applyOnly = { ["filters.proximity"] = true, ["sources.self"] = true } },
	{ key = "raid", name = L["My group, kept topped up (dungeons and raids)"], set = {
		["sources.owed"] = true, ["sources.group"] = true, ["sources.strangers"] = false,
		["sources.self"] = true,
		["filters.whenBuffed"] = "refresh",
	}, applyOnly = { ["sources.self"] = true } },
}

-- What to say. An entry with `lines` also loads that phrase set. Whether a
-- line also goes to people you buff first is the player's to tune, and the
-- summary says which it is.
Quick.VOICE = {
	{ key = "silent", name = L["Stay silent"], set = {
		["speech.enabled"] = false, ["prompt.thankEmote"] = false,
		-- The whispered thank-you sends chat too: silence means it as well.
		["prompt.thankWhisper"] = false,
	} },
	{ key = "thank", name = L["Only /thank people who buff me"], set = {
		["speech.enabled"] = false, ["prompt.thankEmote"] = true,
	} },
	{ key = "polite", name = L["A polite line"], lines = "polite", set = {
		["speech.enabled"] = true, ["speech.channel"] = "SAY",
		["speech.onlyWhenReturning"] = true, ["prompt.thankEmote"] = false,
	}, applyOnly = { ["speech.onlyWhenReturning"] = true } },
	{ key = "whisper", name = L["Whisper them a thank-you"], lines = "polite", set = {
		["speech.enabled"] = true, ["speech.channel"] = "WHISPER",
		["speech.onlyWhenReturning"] = true, ["prompt.thankEmote"] = false,
	}, applyOnly = { ["speech.onlyWhenReturning"] = true } },
}
-- Phrases.lua loads before this file; without it there is no such set. Named
-- as What I say's Line set names it, so the two read as one set.
-- It speaks every time, unlike the two thank-you choices: the set has lines for
-- answering a request, offering to a stranger and buffing your group, and with
-- "only when I buff someone back" on none of them was ever heard -- a player
-- who picked it buffed a passer-by and their character said nothing.
if ns.InCharacter then
	table.insert(Quick.VOICE, 4, { key = "incharacter", name = L["In character (fits your race and class)"],
		lines = "incharacter", set = {
			["speech.enabled"] = true, ["speech.channel"] = "SAY",
			["speech.onlyWhenReturning"] = false, ["prompt.thankEmote"] = false,
		}, applyOnly = { ["speech.onlyWhenReturning"] = true } })
end

-- What a class with nothing to give others can choose for its voice: only the
-- thanks, which a rogue or a hunter is given as much as anybody (GitHub issue
-- 39: the In character thank-you was there for a warlock and not a hunter).
-- None of these touches the line said with a cast (speech.*), which on a
-- shared profile is another character's. The In character one loads that set,
-- so the whispered thank-you is said in the lines of your race and class.
Quick.THANKS = {
	{ key = "silent", name = L["Stay silent"], set = {
		["prompt.thankEmote"] = false, ["prompt.thankWhisper"] = false,
	} },
	{ key = "thank", name = L["Just /thank them"], set = {
		["prompt.thankEmote"] = true, ["prompt.thankWhisper"] = false,
	} },
}
if ns.InCharacter then
	Quick.THANKS[#Quick.THANKS + 1] = { key = "incharacter", name = L["In character (fits your race and class)"],
		lines = "incharacter", set = { ["prompt.thankWhisper"] = true },
		-- The whisper switch can be turned off after the roleplay choice:
		-- it is an independent thanks setting, not whether In character stays chosen.
		applyOnly = { ["prompt.thankWhisper"] = true } }
end

-- The voice list this character chooses from.
function Quick.VoiceList()
	return HasClassBuffs() and Quick.VOICE or Quick.THANKS
end

function Quick.Find(list, key)
	for _, entry in ipairs(list) do
		if entry.key == key then return entry end
	end
	return nil
end

-- Paths a class cannot use: a warrior's shout never reaches a passer-by, so the
-- passer-by switches are left out of the comparison (and of the choices).
function Quick.Ignored(list, path)
	return list == Quick.WHO and ns.OnlyReachesGroup()
		and (path == "sources.strangers" or path == "filters.proximity")
end

-- Whether every field the entry sets holds its value now, and for an entry
-- with lines, that the set is chosen and its lines are unedited. Its applyOnly
-- fields are not asked.
function Quick.Matches(list, entry)
	if list == Quick.THANKS then
		-- A thank-only class can keep the shared line set in character while
		-- its whispered-thank switch is turned off. Remember the quick choice
		-- separately, so the dropdown stays on the choice it was given.
		local quickChoice = SP().quickChoice
		if quickChoice then
			if quickChoice ~= entry.key then return false end
			if entry.lines == "incharacter" then
				return ns.InCharacter ~= nil and ns.InCharacter.Active(SP()) == true
			end
		end
	end
	local loose = entry.applyOnly or {}
	for path, value in pairs(entry.set) do
		if not loose[path] and not Quick.Ignored(list, path) and Quick.Get(path) ~= value then return false end
	end
	if entry.lines then
		local sp = SP()
		if sp.presetChoice ~= entry.lines then return false end
		if entry.lines == "incharacter" then
			return ns.InCharacter ~= nil and ns.InCharacter.Active(sp) == true
		end
		return sp.phrases == ns.PhraseSetText(entry.lines)
	end
	return true
end

-- The key of the entry the profile matches, or "custom".
function Quick.Match(list)
	for _, entry in ipairs(list) do
		if Quick.Offered(list, entry) and Quick.Matches(list, entry) then return entry.key end
	end
	return "custom"
end

function Quick.Offered(list, entry)
	return not (list == Quick.WHO and entry.key == "nearby" and ns.OnlyReachesGroup())
end

-- The dropdown's choices: "Custom" only while nothing matches, so it can never
-- be picked, only shown.
function Quick.Values(list)
	local out = {}
	for _, entry in ipairs(list) do
		if Quick.Offered(list, entry) then out[entry.key] = entry.name end
	end
	if Quick.Match(list) == "custom" then out.custom = L["Custom (changed by hand)"] end
	return out
end

function Quick.Order(list)
	local values = Quick.Values(list)
	local keys = {}
	for _, entry in ipairs(list) do
		if values[entry.key] then keys[#keys + 1] = entry.key end
	end
	if values.custom then keys[#keys + 1] = "custom" end
	return keys
end

function Quick.Apply(list, key)
	return ns.Guard("quick setup", function()
		local entry = Quick.Find(list, key)
		if entry then
			if list == Quick.THANKS then
				SP().quickChoice = entry.key
			elseif list == Quick.VOICE then
				SP().quickChoice = nil
			end
			for path, value in pairs(entry.set) do Quick.Set(path, value) end
			if entry.lines then
				local sp = SP()
				sp.presetChoice = entry.lines
				sp.phrases = ns.PhraseSetText(entry.lines) or sp.phrases
			end
			-- The hooks the individual setters run; both hold off in combat.
			ns.Prompt:InvalidateMacro()
			ns.Prompt:ApplyStyle()
			ns.addon:Print(L["Set up: %s."]:format(entry.name))
		end
		-- The broker text too: the favour count follows People who buff me.
		ns.RepaintOptions()
	end)
end

-- The confirm question for picking `key`, or false. Who: only over choices made
-- by hand. Voice: only when the box holds lines somebody wrote.
function Quick.Confirm(list, key)
	local entry = Quick.Find(list, key)
	if not entry then return false end
	if list == Quick.WHO then
		if Quick.Match(list) == "custom" then
			return L["This replaces your own choices on Who to buff and When to offer. Continue?"]
		end
		return false
	end
	if entry.lines then
		local sp = SP()
		local edited = sp.phrases ~= ns.PhraseSetText(sp.presetChoice or "roleplay")
		local inCharacter = ns.InCharacter and ns.InCharacter.Active(sp)
		if edited and not inCharacter then
			return L["This replaces the lines you wrote with the %s lines. Continue?"]:format(entry.name)
		end
	end
	return false
end

-- One live sentence about who is offered, from the values as they stand,
-- whatever the preset: on Custom it says what the custom mix is.
function Quick.WhoSummary()
	local s, f = S(), F()
	local who = {}
	if s.owed then who[#who + 1] = L["people who buff me"] end
	if s.group then who[#who + 1] = L["my group"] end
	if s.strangers and not ns.OnlyReachesGroup() then
		local about
		for _, tier in ipairs(ns.PROXIMITY) do
			if tier.key == f.proximity then about = tier.about end
		end
		who[#who + 1] = about and L["passers-by within %s"]:format(about) or L["passers-by"]
	end
	-- Last, as the queue ranks you behind every favour and request; and
	-- where, since nothing is offered to you in a city unless asked for.
	local own = OffersSelf()
	if own then
		who[#who + 1] = ns.db.profile.ownBuffs.inCities == true and L["myself"]
			or L["myself (outside cities and inns)"]
	end
	local list = #who > 0 and table.concat(who, ", ") or L["nobody"]
	local buffed = f.whenBuffed == "refresh" and L["topped up when low"]
		or f.whenBuffed == "always" and L["offered anyway"]
		or L["skipped"]
	local text
	if s.owed and not (s.group or s.asked or (s.strangers and not ns.OnlyReachesGroup())) then
		-- Favours only: BuildQueue offers a favour back whatever they carry,
		-- so "already buffed" has nobody to be about. Yourself included:
		-- yours is offered only once it is missing, which the list says.
		text = L["Offering to: %s."]:format(list)
	else
		text = L["Offering to: %s. Already buffed: %s."]:format(list, buffed)
		-- Always only with "Refresh a buff they already have, to return a
		-- favour" on: by default somebody who already has it is let be.
		if s.owed and f.repayCovered ~= true then text = text .. " " .. L["People who buff me are offered one back unless they already have it."] end
		if s.owed and f.repayCovered == true then text = text .. " " .. L["People who buff me are always offered one back."] end
	end
	if s.asked then text = text .. " " .. L["People who ask in chat: on."] end
	if s.group then
		-- Guarded: the reagent count is an item API, and a summary is a
		-- `name` AceConfig reads with nothing around it.
		local ok, extra = pcall(Quick.GroupSummary)
		if ok and extra ~= "" then text = text .. " " .. extra end
	end
	return text
end

-- Step 1 for a class with nothing for anybody else (a hunter, a shaman): what
-- the prompt is for instead, from the answers the scan reads.
function Quick.OwnOnlySummary()
	-- Asking for buffs (Ask.lua) is a prompt too, and the only one for a
	-- class with nothing of its own to be reminded of.
	if ns.AskLive and ns.AskLive() and not ns.OwnBuffsLive() then
		return L["Your class has no buffs for other players, so the prompt asks them for theirs: a press says one polite line to somebody who could give you a buff you are missing."]
	end
	if not S().self then
		return L["Your class has no buffs for other players, and %s is off, so the prompt never appears."]
			:format(RefTo(L["Remind me when my own buff is missing"], "who.self"))
	end
	local names = {}
	for _, family in ipairs(ns.KnownOwnFamilies()) do
		if ns.OwnReminds(family) then
			names[#names + 1] = ns.OwnFamilyLabel(family)
		end
	end
	if #names == 0 then
		return L["Your class has no buffs for other players, and your own are all switched off on %s, so the prompt never appears."]
			:format(TabOf("who.self"))
	end
	local text = L["Your class has no buffs for other players, so the prompt reminds you of your own: %s."]
		:format(table.concat(names, ", "))
	if ns.db.profile.ownBuffs.inCities ~= true then
		text = text .. " " .. L["Not in cities and inns."]
	end
	if ns.AskLive and ns.AskLive() then text = text .. " " .. L["It also asks other players for a buff you are missing."] end
	return text
end

-- What My party and raid brings with it while it is on: the group buffs (for
-- a class that has learned one) and who goes first. Each only while its own
-- switch on Who to buff is on.
function Quick.GroupSummary()
	local parts = {}
	local gb = ns.db.profile.groupBuffs
	if gb.use and ns.ClassHasGroupBuffs and ns.ClassHasGroupBuffs() then
		for _, buff in ipairs(ns.CastableBuffs()) do
			local info = ns.BuffInfo(buff)
			-- GroupBuffs.lua casts one only with both a group rank and its reagent.
			if info and info.groupRank and info.groupReagent and #parts == 0 then
				local name = (ns.ReagentName and ns.ReagentName(info.groupReagent)) or tostring(info.groupReagent)
				local count = ns.ReagentCount and ns.ReagentCount(info.groupReagent)
				-- None needed with Forever's Reagent Economy (GroupBuffs.lua), so
				-- an empty bag is no news: said as when the count is unknown.
				if count == 0 and ns.ReagentWaived and ns.ReagentWaived(info, 0) then count = nil end
				-- On Forever a priest's, mage's or druid's counts the whole raid
				-- (GroupBuffs.lua); a Greater Blessing goes by class either way.
				local raidWide = ns.GROUP_IS_RAID and not ns.GROUP_BY_CLASS[ns.PlayerClass()]
				if count == 0 then
					parts[1] = L["%s: none in your bags, so group buffs are not offered."]:format(name)
				elseif count then
					parts[1] = (raidWide and L["Group buffs when %d of your party or raid need it (%s: %d in bags)."]
						or L["Group buffs when %d of a party need it (%s: %d in bags)."])
						:format(gb.atLeast, name, count)
				else
					parts[1] = (raidWide and L["Group buffs when %d of your party or raid need it."]
						or L["Group buffs when %d of a party need it."]):format(gb.atLeast)
				end
			end
		end
	end
	local pr = PR()
	if pr.readyCheck and pr.revived then
		parts[#parts + 1] = L["Ready checks and the just-revived go first."]
	elseif pr.readyCheck then
		parts[#parts + 1] = L["At a ready check, your group goes first."]
	elseif pr.revived then
		parts[#parts + 1] = L["The just-revived go first."]
	end
	return table.concat(parts, " ")
end

-- And one about what is said. A set is named by its own summary phrase ("a
-- polite line"), never by the dropdown's label dropped into a sentence.
local VoiceSummaryText
function Quick.VoiceSummary()
	local text = VoiceSummaryText()
	-- Ask me before thanking (ThankPress.lua): said only while a thank is sent
	-- at all, so it never follows "Silent.".
	local p = P()
	if p.thankAsk == true and (p.thankEmote == true or p.thankWhisper == true) then
		text = text .. " " .. L["The thanks wait for a press of the prompt."]
	end
	return text
end

VoiceSummaryText = function()
	local sp = SP()
	-- A class with nothing to give says no line with a cast, whatever a shared
	-- profile holds: only the thanks (Quick.THANKS).
	if not HasClassBuffs() then
		local emote, whisper = P().thankEmote == true, P().thankWhisper == true
		if whisper then
			local line = L["Whispers a thank-you to people you can't buff back."]
			return emote and (line .. " " .. L["Also /thanks people who buff you."]) or line
		end
		return emote and L["Only /thank."] or L["Silent."]
	end
	local thanks = P().thankEmote
	-- The /thank answers somebody buffing you, whether People who buff me is
	-- on or not (Favours.lua, NoteFavour).
	local thankLine = thanks and L["Also /thanks people who buff you."]
	-- The whispered thank-you (Favours.lua, NoteFavour) is chat too: never "Silent."
	local whisperLine = P().thankWhisper == true and L["Whispers a thank-you to people you can't buff back."]
	if not sp.enabled and whisperLine then
		return thankLine and (whisperLine .. " " .. thankLine) or whisperLine
	end
	if not sp.enabled then
		return thanks and L["Only /thanks people who buff you; nothing is said when you buff someone."] or L["Silent."]
	end
	local set = ns.PHRASE_SETS[sp.presetChoice or "roleplay"]
	local phrase
	if ns.InCharacter and ns.InCharacter.Active(sp) then
		phrase = set and set.summary
	elseif set and sp.phrases == ns.PhraseSetText(sp.presetChoice or "roleplay") then
		phrase = set.summary
	end
	local where = sp.channel == "WHISPER" and L["a whisper"]
		or "/" .. tostring(ns.CHANNEL_COMMANDS[sp.channel] or "say")
	local text
	if phrase then
		text = sp.onlyWhenReturning
			and L["Says %s in %s when you buff someone back."]:format(phrase, where)
			or L["Says %s in %s when you buff someone."]:format(phrase, where)
	else
		text = sp.onlyWhenReturning
			and L["Says one of your own lines in %s when you buff someone back."]:format(where)
			or L["Says one of your own lines in %s when you buff someone."]:format(where)
	end
	if thankLine then text = text .. " " .. thankLine end
	if whisperLine then text = text .. " " .. whisperLine end
	return text
end

---------------------------------------------------------------------------
-- The first run: two questions on top of Start here
--
-- A profile that has never been set up (profile.firstRun, stamped by
-- ClampSettings: "pending" for a new one, "existing" for one from before)
-- opens the window on Start here with two of the presets above as plain
-- questions, a Done and a Skip. Picks wait in Quick.first until Done applies
-- them through Quick.Apply, as the dropdowns do; Skip leaves every setting as
-- it is. Either ends it for the profile, so it is never asked again.
---------------------------------------------------------------------------

-- The voice choices asked about: whispering is a fine-tune for later.
Quick.FIRST_VOICE = { silent = true, thank = true, polite = true, incharacter = true }
Quick.first = {}

function Quick.Pending()
	local profile = ns.db and ns.db.profile
	return type(profile) == "table" and profile.firstRun == "pending"
end

-- Shown only to a class with something to give: both questions are about it.
function Quick.Asking()
	return Quick.Pending() and HasClassBuffs() == true
end

local function FirstSlot(list) return list == Quick.WHO and "who" or "voice" end

function Quick.FirstValues(list)
	local out = {}
	for key, name in pairs(Quick.Values(list)) do
		if key ~= "custom" and (list ~= Quick.VOICE or Quick.FIRST_VOICE[key]) then out[key] = name end
	end
	return out
end

function Quick.FirstOrder(list)
	local values, keys = Quick.FirstValues(list), {}
	for _, key in ipairs(Quick.Order(list)) do
		if values[key] then keys[#keys + 1] = key end
	end
	return keys
end

-- The pick so far, else what the profile matches now, else the first choice.
function Quick.FirstPick(list)
	local values = Quick.FirstValues(list)
	local picked = Quick.first[FirstSlot(list)]
	if picked and values[picked] then return picked end
	local now = Quick.Match(list)
	if values[now] then return now end
	return Quick.FirstOrder(list)[1]
end

-- Whether the pick in Quick setup's first dropdown offers to passers-by.
function Quick.FirstPassersBy()
	local picked = Quick.FirstPick(Quick.WHO)
	for _, entry in ipairs(Quick.WHO) do
		if entry.key == picked then return entry.set["sources.strangers"] == true end
	end
	return false
end

function Quick.SetFirstPick(list, key)
	if Quick.FirstValues(list)[key] then Quick.first[FirstSlot(list)] = key end
end

-- Done asks first only where a preset would: over choices made by hand, or
-- over lines somebody wrote.
function Quick.FirstConfirm()
	return Quick.Confirm(Quick.WHO, Quick.FirstPick(Quick.WHO))
		or Quick.Confirm(Quick.VOICE, Quick.FirstPick(Quick.VOICE))
end

-- Done (answered) or Skip. The state is written first, so the questions are
-- gone even if applying a preset fails.
function Quick.FinishFirstRun(answered)
	if not Quick.Pending() then return end
	local who, voice = Quick.FirstPick(Quick.WHO), Quick.FirstPick(Quick.VOICE)
	ns.db.profile.firstRun = answered and "answered" or "skipped"
	Quick.first = {}
	if answered then
		if who then Quick.Apply(Quick.WHO, who) end
		if voice then Quick.Apply(Quick.VOICE, voice) end
	end
	ns.RefreshOptionsDisplay()
end

-- The Start here group: switching Manners on, the numbered steps (who to buff,
-- a key, seeing the prompt, what to say), the snooze and the ledger. The
-- options window places them (Options/Window/Layout.lua): the switch, the
-- preview and the snooze in its header, the voice choice on What I say, the
-- profile lines on Profiles. Ledger.lua repaints this page by its id,
-- "general".
-- What's new (WhatsNew.lua, generated from the top of CHANGELOG.md): the
-- newest release's notes in short, a note a section of the changelog in the
-- changelog's order (its Highlights first) under the release's date, then the
-- releases before it, a note each, in a fold at the foot of Start here. The
-- text is the changelog's own English: release notes are not among the
-- translated strings.
local News = {}
Page.News = News
News.SLOTS = 16

function News.Releases()
	return type(ns.WhatsNew) == "table" and ns.WhatsNew or {}
end

-- What a release is called: its version, and this build's for the one the
-- changelog still calls Unreleased.
function News.Version(release)
	local version = tostring(release and release.version or "")
	if version:lower() == "unreleased" then version = tostring(ns.BUILD or "") end
	return version
end

-- The fold's title, with the version this build is.
function News.Title()
	return L["What's new in %s"]:format(tostring(ns.BUILD or ""))
end

-- A section's accent (WhatsNew.lua: gold for the highlights, amber for the
-- fixes, a pale blue for the rest), as a colour code.
local function Accent(section)
	local hex = type(section.accent) == "string" and section.accent:match("^%x%x%x%x%x%x$")
	return "|cff" .. (hex or "ffd100")
end

-- An entry a line, behind a marker in its section's accent.
local function Entries(lines, section)
	local mark = Accent(section) .. "\194\187|r "
	for _, entry in ipairs(section.entries or {}) do
		lines[#lines + 1] = mark .. tostring(entry)
	end
end

-- The notes, top to bottom, as the fold draws them: { head =, body = } each,
-- the head drawn larger than the body (the layout's `lead`), as a heading
-- is. The newest release: its version and date alone, the fold's title line
-- (the first note, drawn largest, with no body); then a note a section, the
-- section's title in capitals and in its accent over its entries, the first
-- of them (the highlights) in a well. Each release before it: one note, its
-- version and date over every entry it has. Never more than SLOTS: the
-- oldest go first.
function News.Blocks()
	local blocks = {}
	for r, release in ipairs(News.Releases()) do
		local head = "|cffffd100" .. News.Version(release) .. "|r"
		if release.date then head = head .. "  |cff9d9d9d" .. tostring(release.date) .. "|r" end
		if r == 1 then
			for s, section in ipairs(release.sections or {}) do
				local title = Accent(section) .. tostring(section.title):upper() .. "|r"
				local lines = {}
				Entries(lines, section)
				if s == 1 then blocks[#blocks + 1] = { head = head, body = "", title = true } end
				blocks[#blocks + 1] = { head = title, body = table.concat(lines, "\n") }
			end
		else
			local lines = {}
			for _, section in ipairs(release.sections or {}) do Entries(lines, section) end
			blocks[#blocks + 1] = { head = head, body = table.concat(lines, "\n") }
		end
		if #blocks >= News.SLOTS then break end
	end
	for i = #blocks, News.SLOTS + 1, -1 do blocks[i] = nil end
	return blocks
end

function News.Head(i)
	local block = News.Blocks()[i]
	return block and block.head or ""
end

function News.Text(i)
	local block = News.Blocks()[i]
	return block and block.body or ""
end

function Page.BuildStartTab()
	-- The steps and the snooze are about a prompt; a class with nothing to
	-- cast gets the noBuffs text instead.
	local function noClassBuffs() return not HasClassBuffs() end
	-- The steps about the prompt itself -- a key, seeing it, the snooze --
	-- are for a hunter with an aspect learned too, whose prompt is for his
	-- own buffs; the steps about other people are not.
	local function noPrompt() return not HasPrompt() end
	local function grey(text) return "|cff888888" .. text .. "|r" end
	local function notAsking() return not Quick.Asking() end
	-- Start here's call for the friendly nameplates (startPlatesNote and
	-- startShowPlates): Who to buff's answer, and while Quick setup asks, only
	-- for a pick in its dropdown that offers to passers-by.
	local function platesHidden()
		if noPrompt() or not (Page.PlatesWanted and Page.PlatesWanted()) then return true end
		return Quick.Asking() and not Quick.FirstPassersBy()
	end

	return {
		type = "group",
		name = TAB.general,
		order = 1,
		args = {
			-- The first run's two questions, above everything while the
			-- profile has never been set up (Quick.Asking). The window draws
			-- them as the first section of the page. Numbered: they stand in
			-- for step 1, which is away while they ask, and 2. Put it on a key
			-- follows them.
			firstHeader = {
				type = "header", name = L["1. Quick setup"], order = 0.1,
				hidden = notAsking,
			},
			firstWho = {
				type = "select",
				name = L["Who do you want to buff?"],
				order = 0.2,
				width = "full",
				hidden = notAsking,
				values = function() return Quick.FirstValues(Quick.WHO) end,
				sorting = function() return Quick.FirstOrder(Quick.WHO) end,
				get = function() return Quick.FirstPick(Quick.WHO) end,
				set = function(_, v) Quick.SetFirstPick(Quick.WHO, v) end,
			},
			firstVoice = {
				type = "select",
				name = L["Should your character talk?"],
				order = 0.3,
				width = "full",
				hidden = notAsking,
				values = function() return Quick.FirstValues(Quick.VOICE) end,
				sorting = function() return Quick.FirstOrder(Quick.VOICE) end,
				get = function() return Quick.FirstPick(Quick.VOICE) end,
				set = function(_, v) Quick.SetFirstPick(Quick.VOICE, v) end,
			},
			firstDone = {
				type = "execute",
				name = L["Use these"],
				order = 0.4,
				hidden = notAsking,
				confirm = function() return Quick.FirstConfirm() end,
				func = function() Quick.FinishFirstRun(true) end,
			},
			firstSkip = {
				type = "execute",
				name = L["Not now"],
				-- Not "below": step 1 is away while these ask, and the voice
				-- choice leads What I say in the window.
				desc = L["Leaves every setting as it is. You can make the same choices later on %s and %s."]
					:format(TAB.who, TAB.click),
				order = 0.5,
				hidden = notAsking,
				func = function() Quick.FinishFirstRun(false) end,
			},
			enabled = {
				type = "toggle",
				name = L["Manners is on"],
				order = 1,
				width = "full",
				get = function() return ns.db.profile.enabled end,
				set = function(_, v)
					ns.db.profile.enabled = v
					ns.Prompt:Refresh()
					-- The launcher's text carries this switch too. Through
					-- the guarded shared call, because what runs on the far
					-- side is another addon's display frame.
					ns.RepaintOptions()
				end,
			},
			noBuffs = {
				type = "description",
				order = 2,
				fontSize = "medium",
				hidden = HasPrompt,
				-- "Your class has none" and "we could not work out what
				-- you can cast" look identical from hasClassBuffs alone;
				-- CLASSES_WITHOUT_BUFFS is what tells them apart. The /thank
				-- is named: it is the one thing such a class has here.
				name = function()
					if ns.caps.class and ns.CLASSES_WITHOUT_BUFFS[ns.caps.class] then
						-- And where the switch is that would give it a prompt
						-- of its own (a retail death knight's flask): Who to
						-- buff is shown for it (Page.OwnSwitchWaiting).
						local bags = ""
						if Page.OwnSwitchWaiting() then
							bags = "\n\n" .. L["It can also remind you to use what is in your bags on yourself: %s."]
								:format(RefTo(L["Myself"], "who.self"))
						end
						return "\n|cffff8080"
							.. L["Your class has no buffs it can cast on another player."]
							.. "|r\n\n"
							.. L["Manners can still answer a buff with a /thank: %s. And it is worth keeping installed on an alt that has buffs."]
								:format(RefTo(L["/thank people who buff me"], "click.thankEmote"))
							.. bags
							.. "\n"
					end
					-- The command is handed in rather than written into the
					-- sentence, so no translation can turn it into a word the
					-- slash handler does not know.
					return "\n|cffff8080" .. L["Manners could not work out what you can cast."]
						.. "|r\n\n"
						.. L["Either your class has nothing for other players, or the spell probe came back empty -- %s says which."]
							:format(RefTo(L["What Manners can see"], "diagnostics.diag"))
						.. "\n"
				end,
			},
			-- Asking for buffs (Ask.lua), shown here to a class with nothing
			-- to cast on anybody else: for it, this is the main thing the
			-- prompt can do for other people. The same switch as Who to
			-- buff's, with the rest of it there.
			startAsk = {
				type = "toggle",
				name = L["Ask people for a buff I'm missing"],
				desc = L["Your class has nothing to cast on other players, so this is what the prompt can do with them: ask for theirs, one short polite line at a press. How it is said, and where, is on %s."]
					:format(TabOf("who.askChannel")),
				order = 2.5,
				width = "full",
				hidden = HasClassBuffs,
				get = function() return S().ask == true end,
				set = function(_, v)
					S().ask = v == true
					ns.Prompt:InvalidateMacro()
					ns.Prompt:Refresh()
					ns.RepaintOptions()
				end,
			},
			-- One definition of the word every other tab uses. Putting it on
			-- a key is step 2's job, not a paragraph's.
			howItWorks = {
				type = "description",
				order = 3,
				fontSize = "medium",
				hidden = noClassBuffs,
				name = L["Manners shows a small button, the prompt, with the next person to buff. Click it, or press your key, and it casts on them; the game does not let addons cast by themselves."]
					.. "\n",
			},
			-- ApplyStyle holds off in a fight and catches up when it ends, so
			-- this never touches the secure button in combat.
			lockNow = {
				type = "execute",
				name = L["Lock it"],
				order = 4.1,
				hidden = function() return P().locked or not HasPrompt() end,
				func = function()
					P().locked = true
					ns.Prompt:ApplyStyle()
					ns.RefreshOptionsDisplay()
				end,
			},

			-- Every character starts on the shared Default profile, so a
			-- setup made here reaches the alts too. Said where profiles are
			-- explained, and only while another character is actually on this
			-- profile. That can be this character's own, picked by an alt on
			-- the Profiles tab, and the line then says the others are on it.
			sharedNote = {
				type = "description",
				order = 8,
				hidden = function() return Setup.SharedWith() == 0 end,
				name = function()
					local db = ns.db
					local name = db.GetCurrentProfile and db:GetCurrentProfile() or "Default"
					local line = L["These settings are shared by your other characters (profile: %s)."]
					if type(db.keys) == "table" and name == db.keys.char then
						line = L["Your other characters are using this character's settings (profile: %s); they can pick their own on %s."]
					end
					return grey(line:format(tostring(name), ns.TabName("profiles.choose")))
				end,
			},
			-- Offered only where it does something (Setup.CanOwnProfile). A
			-- character that already has a profile of its own is sent back to
			-- it, never given a fresh copy over it: the button says so.
			ownProfile = {
				type = "execute",
				name = function()
					if Setup.OwnProfileExists() then return L["Go back to this character's own settings"] end
					return L["Give this character its own settings"]
				end,
				desc = function()
					if Setup.OwnProfileExists() then
						return L["Switches back to the profile named after this character; nothing is copied or overwritten."]
					end
					return L["Copies these settings into a profile named after this character; changes made after that stay on this character."]
				end,
				order = 8.1,
				hidden = function() return not Setup.CanOwnProfile() end,
				disabled = function() return InCombatLockdown() end,
				func = function() Setup.OwnProfile() end,
			},

			-- Step 1. A preset, with the sentence that says what it came to;
			-- the switches themselves are on Who to buff.
			-- Away while Quick setup asks the same question above it.
			-- While Quick setup asks, step 1 is away and the section holds only
			-- the call for the friendly nameplates: titled for that, so it does
			-- not read as a second step 1 (the window draws a section's title
			-- whenever anything in it shows).
			whoHeader = {
				type = "header", order = 10,
				name = function() return Quick.Asking() and L["Seeing passers-by"] or L["1. Who to buff"] end,
				hidden = function() return noPrompt() or Quick.Asking() end,
			},
			quickWho = {
				type = "select",
				name = L["Offer my buff to"],
				desc = L["A starting point; fine-tune it on Who to buff."],
				order = 11,
				width = "full",
				hidden = function() return noClassBuffs() or Quick.Asking() end,
				values = function() return Quick.Values(Quick.WHO) end,
				sorting = function() return Quick.Order(Quick.WHO) end,
				get = function() return Quick.Match(Quick.WHO) end,
				set = function(_, v) Quick.Apply(Quick.WHO, v) end,
				confirm = function(_, v) return Quick.Confirm(Quick.WHO, v) end,
			},
			-- For a hunter, what the prompt is for, since the choice above
			-- is about other people and is not shown.
			quickWhoSummary = {
				type = "description",
				order = 12,
				hidden = function() return noPrompt() or Quick.Asking() end,
				name = function()
					if not HasClassBuffs() then return grey(Quick.OwnOnlySummary()) end
					return grey(Quick.WhoSummary())
				end,
			},
			-- Passers-by on and the friendly nameplates off: Manners finds
			-- almost none of them. Called out here as on Who to buff, with the
			-- same button (Who.lua, Page.PlatesWanted), so a player who never
			-- opens that page is still asked. While Quick setup asks too, which
			-- is when a new player first opens this page: then by the pick in
			-- its dropdown, not yet applied (platesHidden above).
			startPlatesNote = {
				type = "description",
				order = 12.5,
				hidden = platesHidden,
				name = "|cffff8080"
					.. L["Turn on friendly nameplates so Manners can see passers-by: without them it sees almost nobody outside your group."]
					.. "|r",
			},
			startShowPlates = {
				type = "execute",
				name = L["Show friendly nameplates"],
				desc = L["The game's own setting, under Nameplates in its options, where you can turn it off again."],
				order = 12.6,
				hidden = platesHidden,
				-- The client refuses the setting in a fight.
				disabled = function() return InCombatLockdown() end,
				func = function()
					if ns.ShowFriendlyPlates() then ns.RefreshOptionsDisplay() end
				end,
			},

			-- Step 2. The binding is the game's, not the profile's: Setup
			-- saves it with the binding set, so it follows every profile.
			keyHeader = {
				type = "header", name = L["2. Put it on a key"], order = 20,
				hidden = noPrompt,
			},
			bindKey = {
				type = "keybinding",
				name = L["The prompt's key"],
				desc = L["Saved with your game key bindings, so it works on every profile."],
				order = 21,
				hidden = function() return not HasPrompt() or not Setup.CanBind() end,
				-- SetBinding is refused in a fight.
				disabled = function() return InCombatLockdown() end,
				get = function() return Setup.Key() or "" end,
				set = function(_, v) Setup.SetKey(v) end,
			},
			openBindings = {
				type = "execute",
				name = L["Open key bindings"],
				desc = L["Opens Options > Keybindings > Manners, the game's own key bindings."],
				order = 22,
				hidden = function() return not HasPrompt() or not Setup.CanOpenBindings() end,
				disabled = function() return InCombatLockdown() end,
				func = function() Setup.OpenBindings() end,
			},
			makeMacro = {
				type = "execute",
				name = L["Put Manners on an action bar"],
				-- And what it does in a fight, where it cannot step: an addon
				-- may not rewrite a macro then, and no macro may /click a
				-- button that runs one (Prompt/Fight.lua, the fight's rota).
				desc = function()
					local p = ns.db and ns.db.profile.prompt
					local fight
					if p and p.hideInFight then
						fight = L["In a fight it casts nothing, as the prompt hidden for the fight does."]
					elseif p and p.fightRota ~= false then
						fight = L["In a fight it casts at the one person the fight began with: only the prompt and its key move on to the others."]
					else
						fight = L["In a fight it casts at the one person the fight began with, as the prompt does."]
					end
					return L["Makes the Manners macro and puts it on your cursor: drop it on any action bar slot. The slot then shows the spell a press would cast."]
						.. " " .. fight
				end,
				order = 23,
				hidden = noPrompt,
				-- Not greyed in a fight: the press says why it does nothing.
				-- Repainted so the line under it says where to drop it; where
				-- the client would not carry it, the macro window is opened
				-- instead, so the macro is there to drag.
				func = function()
					if not ns.CreateClickMacro() and Setup.MacroMade() then Setup.OpenMacros() end
					ns.RefreshOptionsDisplay()
				end,
			},
			bindStatus = {
				type = "description",
				order = 24,
				fontSize = "medium",
				hidden = noPrompt,
				name = function()
					local key = Setup.Key()
					if Setup.Carrying() then
						return "|cffffd100" .. L["Drop it on any action bar slot."] .. "|r"
					elseif key then
						local shown = type(GetBindingText) == "function" and GetBindingText(key) or key
						return "|cff80e080" .. L["Ready: %s buffs whoever the prompt shows."]
							:format(tostring(shown)) .. "|r"
					elseif Setup.MacroMade() then
						return "|cffffd100" .. L["Your Manners macro is made: open the macro window (/macro) and drag it onto an action bar."] .. "|r"
					end
					-- Gold, not red: a key is a convenience, and clicking the
					-- prompt works without one.
					local optional = "|cffffd100" .. L["Optional: pick a key or put Manners on a bar, or just click the prompt."] .. "|r"
					-- With a box to set one in, the state first, as the state it is
					-- (the step's first line), and what to do about it.
					if Setup.CanBind() then
						return "|cffffd100" .. L["No key yet."] .. "|r "
							.. L["Click the box below and press the key you want: one press then buffs whoever the prompt shows."]
							.. "\n" .. optional
					end
					return optional
				end,
			},

			-- The line in chat that says how, a while after a login with no
			-- key (ns.KeyNudge): its own switch, under the step it is about.
			keyReminder = {
				type = "toggle",
				name = L["Remind me in chat while Manners has no key"],
				desc = L["One line a little after you log in, never in a fight, on three logins at most. It stops by itself once a key is set or Manners is on an action bar."],
				order = 24.5,
				width = "full",
				hidden = function() return not HasPrompt() or not Setup.CanBind() end,
				get = function() return ns.db.profile.keyReminder ~= false end,
				set = function(_, v) ns.db.profile.keyReminder = v and true or false end,
			},

			-- Step 3. The preview, which the options window draws in its
			-- header so every page has it; where the prompt sits and its lock
			-- are on Look, once.
			tryHeader = {
				type = "header", name = L["3. See it"], order = 30,
				hidden = noPrompt,
			},
			previewStart = {
				type = "execute",
				name = function()
					return ns.Prompt:InTest() and L["Stop preview"] or L["Show me the prompt"]
				end,
				desc = L["Shows a sample prompt so you can see it and put it where you want."],
				order = 31,
				hidden = noPrompt,
				-- ToggleTest refuses to start one in a fight, and one already
				-- running can still be stopped.
				disabled = function()
					return not ns.Prompt:InTest() and InCombatLockdown()
				end,
				func = function() ns.Prompt:ToggleTest() end,
			},
			-- Beside it in the window's header too, so moving the prompt is
			-- one press from every page; Look leads with the same control
			-- (appearance.move).
			moveToggle = Page.MoveControl(32),

			-- Step 4. What is said, as a preset; the words are on What I say.
			voiceHeader = {
				type = "header", name = L["4. Say thanks (optional)"], order = 40,
			},
			quickVoice = {
				type = "select",
				-- No tooltip: it leads What I say, above the switches it sets.
				-- A class with nothing to give is thanked, and thanks, all the
				-- same (Quick.THANKS): its choice is about who buffs it.
				name = function()
					return HasClassBuffs() and L["Quick choice for what I say"] or L["When someone buffs me"]
				end,
				order = 41,
				width = "full",
				values = function() return Quick.Values(Quick.VoiceList()) end,
				sorting = function() return Quick.Order(Quick.VoiceList()) end,
				get = function() return Quick.Match(Quick.VoiceList()) end,
				set = function(_, v) Quick.Apply(Quick.VoiceList(), v) end,
				confirm = function(_, v) return Quick.Confirm(Quick.VoiceList(), v) end,
			},
			-- What the choice is: a shortcut over the switches under it, which
			-- read as a second way to say the same thing without it.
			quickVoiceHelp = {
				type = "description",
				order = 41.5,
				hidden = function() return not HasClassBuffs() end,
				name = function()
					return grey(L["A shortcut: it sets the switches below. Change any of them to fine-tune it."])
				end,
			},
			-- Not under Stay silent, whose summary ("Silent.") says it again.
			quickVoiceSummary = {
				type = "description",
				order = 42,
				hidden = function() return Quick.Match(Quick.VoiceList()) == "silent" end,
				name = function() return grey(Quick.VoiceSummary()) end,
			},

			-- The lengths in ns.SNOOZE_CHOICES, up to the four hours
			-- ns.SNOOZE_MAX allows. The minimap menu keeps its own list
			-- of the same lengths; all of them go through ns.StartSnooze,
			-- as /manners snooze does, so every way in says the same
			-- thing in chat.
			snoozeHeader = {
				type = "header", name = L["Snooze"], order = 50,
				hidden = noPrompt,
			},
			snoozeNote = {
				type = "description",
				order = 50.5,
				fontSize = "medium",
				hidden = noPrompt,
				name = function()
					local ends = ns.SnoozeEndsAt()
					-- The page is repainted at both ends of a fight, so this
					-- is only shown while it is true. Worded for a snooze
					-- started in the fight and one started before it.
					if ends and InCombatLockdown() then
						return L["|cffffd100Snoozed %s.|r In a fight the prompt stays as the fight found it, and follows the snooze once the fight ends."]
							:format(ends)
					elseif ends and DragPanelUp() then
						-- The lock is read before the snooze, so an unlocked
						-- prompt stays on screen for the whole snooze.
						return L["|cffffd100Snoozed %s.|r The prompt is unlocked, so it stays up to be dragged, casting nothing, until you lock it."]
							:format(ends)
					elseif ends then
						-- Not "offered when it ends": a favour is remembered for
						-- as long as the When tab says, usually less than a snooze.
						return L["|cffffd100Snoozed %s.|r No prompt until then, though who buffs you is still noticed."]
							:format(ends)
					end
					return L["Hide the prompt for a while without turning Manners off."]
				end,
			},
			snooze5 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[1])) end,
				order = 51,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[1]) end,
			},
			snooze15 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[2])) end,
				order = 52,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[2]) end,
			},
			snooze30 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[3])) end,
				order = 53,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[3]) end,
			},
			snooze60 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[4])) end,
				order = 53.1,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[4]) end,
			},
			snooze120 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[5])) end,
				order = 53.2,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[5]) end,
			},
			snooze240 = {
				type = "execute",
				name = function() return L["Snooze %s"]:format(ns.MinutesText(ns.SNOOZE_CHOICES[6])) end,
				order = 53.3,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_CHOICES[6]) end,
			},
			snoozeSession = {
				type = "execute",
				name = L["Until I log out"],
				order = 53.4,
				hidden = noPrompt,
				func = function() ns.StartSnooze(ns.SNOOZE_SESSION) end,
			},
			snoozeStop = {
				type = "execute",
				name = L["Stop snoozing"],
				order = 54,
				-- With the other six: a snooze started from chat or the
				-- minimap menu does not give a rogue a Snooze button.
				hidden = function() return noPrompt() or not ns.SnoozeLeft() end,
				func = function() ns.StopSnooze() end,
			},

			-- What the addon has done, rather than a setting. Here
			-- because Start here is the page people land on, and the
			-- window is otherwise only a slash command away.
			ledgerHeader = {
				type = "header", name = L["Favour ledger"], order = 60,
				hidden = function() return not ns.Ledger end,
			},
			ledgerSummary = {
				type = "description",
				order = 61,
				fontSize = "medium",
				hidden = function() return not ns.Ledger end,
				name = function() return ns.Ledger and ns.Ledger.OptionsText() or "" end,
			},
			ledgerOpen = {
				type = "execute",
				name = L["Open the ledger"],
				desc = L["Who buffed you, whether you returned it, and who you buffed first."],
				order = 62,
				hidden = function() return not ns.Ledger end,
				-- The options stay open: both windows are HIGH and toplevel,
				-- and Show raises the ledger above this one.
				func = function() ns.Ledger.Show() end,
			},
			-- The small box of buffs given, always on screen (LedgerBox.lua).
			givenBox = {
				type = "toggle",
				name = L["Show a small box with my buffs given"],
				desc = L["Today's count and the count in all, always on screen. Drag it to move it; a click opens the ledger."],
				order = 63,
				width = "full",
				hidden = function() return not ns.LedgerBox end,
				get = function() return ns.db.profile.givenBox == true end,
				set = function(_, v) ns.LedgerBox.Set(v) end,
			},
			modules = {
				type = "description",
				name = function()
					local api = _G.MannersAPI
					return L["Turn optional modules on or off here. Their changes take effect after Reload UI."]
				end,
				order = 68,
			},
			modulesWelcome = {
				type = "description",
				name = L["All optional modules start on in 1.12.5. Choose what you want to keep: Combat adds fight buttons, My Buffs reminds you of your own buffs and consumables, Services answers requests, Pets cares for pets, and Achievements adds optional ledger goals. Changes take effect after Reload UI."],
				order = 68.01,
				hidden = function()
					local api = _G.MannersAPI
					return not (api and api:ModuleWelcomeOpen())
				end,
			},
			modulesWelcomeDone = {
				type = "execute", name = L["Keep these modules"], order = 68.02,
				hidden = function()
					local api = _G.MannersAPI
					return not (api and api:ModuleWelcomeOpen())
				end,
				func = function()
					local api = _G.MannersAPI
					if api then api:DismissModuleWelcome() end
				end,
			},
			modulesCombat = {
				type = "toggle", name = L["Manners: Combat"], order = 68.2, width = "full",
				desc = L["One combat prompt for interrupts, defensives and other actions, and the cure, Will of the Forsaken and Mend Pet buttons."],
				disabled = function() return not MannersAPI:CanToggleModule("combat") end,
				get = function() local api = _G.MannersAPI return api and api:IsModuleEnabled("combat") == true end,
				set = function(_, value) local api = _G.MannersAPI if api then api:SetModuleEnabled("combat", value == true) end end,
			},
			modulesCombatHelp = {
				type = "description", name = L["One combat prompt for interrupts, defensives and other actions, and the cure, Will of the Forsaken and Mend Pet buttons."],
				order = 68.21,
			},
			modulesAchievements = {
				type = "toggle", name = L["Manners: Achievements"], order = 68.6, width = "full",
				desc = L["Quiet achievements for good manners, with medals, points and ranks, on a page of their own."],
				disabled = function() return not MannersAPI:CanToggleModule("achievements") end,
				get = function() local api = _G.MannersAPI return api and api:IsModuleEnabled("achievements") == true end,
				set = function(_, value) local api = _G.MannersAPI if api then api:SetModuleEnabled("achievements", value == true) end end,
			},
			modulesAchievementsHelp = {
				type = "description", name = L["Quiet achievements for good manners, with medals, points and ranks, on a page of their own."],
				order = 68.61,
			},
			modulesPets = {
				type = "toggle", name = L["Manners: Pets"], order = 68.5, width = "full",
				desc = L["Hunter pet care and moments, and moments with a companion pet for every class."],
				disabled = function() return not MannersAPI:CanToggleModule("pets") end,
				get = function() local api = _G.MannersAPI return api and api:IsModuleEnabled("pets") == true end,
				set = function(_, value) local api = _G.MannersAPI if api then api:SetModuleEnabled("pets", value == true) end end,
			},
			modulesPetsHelp = {
				type = "description", name = L["Hunter pet care and moments, and moments with a companion pet for every class."], order = 68.51,
			},
			modulesMyBuffs = {
				type = "toggle", name = L["Manners: My Buffs"], order = 68.3, width = "full",
				desc = L["Own buffs, consumables and companion-pet reminders."],
				disabled = function() return not MannersAPI:CanToggleModule("mybuffs") end,
				get = function() local api = _G.MannersAPI return api and api:IsModuleEnabled("mybuffs") == true end,
				set = function(_, value) local api = _G.MannersAPI if api then api:SetModuleEnabled("mybuffs", value == true) end end,
			},
			modulesMyBuffsHelp = {
				type = "description", name = L["Own buffs, consumables and companion-pet reminders."],
				order = 68.31,
			},
			modulesServices = {
				type = "toggle", name = L["Manners: Services"], order = 68.4, width = "full",
				desc = L["Mage, priest, shaman and warlock services on explicit request."],
				disabled = function() return not MannersAPI:CanToggleModule("services") end,
				get = function() local api = _G.MannersAPI return api and api:IsModuleEnabled("services") == true end,
				set = function(_, value) local api = _G.MannersAPI if api then api:SetModuleEnabled("services", value == true) end end,
			},
			modulesServicesHelp = {
				type = "description", name = L["Mage, priest, shaman and warlock services on explicit request."],
				order = 68.41,
			},
			modulesReload = {
				type = "execute", name = L["Reload now"], order = 68.7, width = "full",
				desc = L["Load or unload the optional modules after they are changed above."],
				hidden = function() local api = _G.MannersAPI return not (api and api:ModuleReloadPending()) end,
				disabled = function() return InCombatLockdown() end,
				func = function()
					if not InCombatLockdown() and type(ReloadUI) == "function" then ReloadUI() end
				end,
			},
			-- Last, under a header of its own: where the way back in lives,
			-- and the chat lines people reach for when they want quiet.
			minimapHeader = { type = "header", name = L["Minimap and chat window"], order = 69 },
			minimap = {
				type = "toggle",
				name = L["Show minimap button"],
				order = 70,
				-- Said where the choice is made, because hiding the button
				-- loses nothing only while the compartment holds Manners
				-- and is itself on screen.
				desc = function()
					if CompartmentShown() then
						return L["Manners stays in the addon compartment under the minimap either way."]
					end
					return L["Without it, open these settings with %s or Options > AddOns."]
						:format("|cffffd100/manners|r")
				end,
				-- Gone entirely where the libraries are not: there is no
				-- button for a greyed-out control to be about.
				hidden = function() return not HasMinimapButton() end,
				get = function() return not ns.db.profile.minimap.hide end,
				set = function(_, v)
					ns.db.profile.minimap.hide = not v
					if LDBIcon then
						if v then LDBIcon:Show(ADDON) else LDBIcon:Hide(ADDON) end
					end
				end,
			},
			-- Lines printed to your own chat frame, never said aloud. Off by
			-- default since 1.12.1 (a crowd filled a player's chat), and the
			-- switch people look for when the lines annoy them, so here rather
			-- than on Diagnostics.
			verbose = {
				type = "toggle",
				-- A cast that worked prints nothing unless it repaid a
				-- favour, so the label promises what it is doing, not a
				-- line per click.
				name = L["Show what Manners is doing in my chat window"],
				-- What it prints first: a cast that worked prints only
				-- "repaid", and somebody who switched it on to watch
				-- their casts took the silence for a broken switch.
				desc = L["A line when somebody buffs you, when a favour is counted as repaid, and when a click fails, is skipped, or leaves somebody owed."]
					.. "\n\n"
					.. L["Only you see these; they show whether a buff was missed or someone could not be reached."],
				order = 71,
				width = "full",
				get = function() return ns.db.profile.verbose end,
				set = function(_, v) ns.db.profile.verbose = v end,
				-- The switch under it hides these lines too, so this one has no
				-- say while that one is on.
				disabled = function() return ns.db.profile.silentChat == true end,
			},
			-- Stronger: the few lines the switch above leaves are said too.
			silentChat = {
				type = "toggle",
				name = L["Hide all Manners messages in my chat window"],
				desc = L["Not even the few lines Manners keeps when the switch above is off: the game refusing somebody, a skip in a fight, something it could not write. What you type after /manners is still answered."],
				order = 72,
				width = "full",
				get = function() return ns.db.profile.silentChat == true end,
				set = function(_, v) ns.db.profile.silentChat = v end,
			},
			-- Which chat window the lines go to (chat.frame; Core.lua,
			-- ns.ChatFrame): the default one, or an open tab by name. A tab
			-- since closed is still listed, so the choice reads as made, and
			-- the lines go to the default window meanwhile.
			chatFrame = {
				type = "select",
				name = L["Send Manners messages to"],
				desc = L["The chat window Manners' own lines go to: the default one, or one of your chat tabs. If that tab is closed or renamed, they go to the default window."],
				order = 73,
				width = "full",
				values = function()
					local out = { [""] = L["Default chat window"] }
					for _, tab in ipairs(ns.ChatWindows()) do out[tab.name] = tab.name end
					local saved = ns.db.profile.chat.frame
					if type(saved) == "string" and saved ~= "" and not out[saved] then out[saved] = saved end
					return out
				end,
				sorting = function()
					local order, seen = { "" }, { [""] = true }
					for _, tab in ipairs(ns.ChatWindows()) do
						if not seen[tab.name] then
							seen[tab.name] = true
							order[#order + 1] = tab.name
						end
					end
					local saved = ns.db.profile.chat.frame
					if type(saved) == "string" and not seen[saved] then order[#order + 1] = saved end
					return order
				end,
				disabled = function() return ns.db.profile.silentChat == true end,
				get = function() return ns.db.profile.chat.frame or "" end,
				set = function(_, v) ns.db.profile.chat.frame = type(v) == "string" and v or "" end,
			},
			-- The options window's view (Shared.lua, ns.MenuView): the
			-- essentials, or everything. The window draws the switch under its
			-- search box and the line over a page (Layout.lua, `menu`); the old
			-- dialog draws every setting and neither of these.
			simpleView = {
				type = "toggle",
				name = L["Simple view"],
				desc = L["Shows only the essentials. Nothing is switched off by hiding it, and search still finds every setting."],
				order = 90,
				hidden = function() return ns.OptionsFallback() end,
				get = function() return ns.MenuView() == "simple" end,
				set = function(_, v) ns.SetMenuView(v and "simple" or "full") end,
			},
			simpleMore = {
				type = "description",
				order = 91,
				hidden = function() return ns.OptionsFallback() or ns.MenuView() ~= "simple" end,
				name = L["More options are in the full view: untick Simple view under the search box."],
			},
			-- /manners welcome as a button, last on the page people land on.
			welcomeAgain = {
				type = "execute",
				name = L["Show the welcome again"],
				desc = L["Says again in your chat window what Manners does and the one thing it needs from you."],
				order = 80,
				func = function() ns.addon:HandleSlash("welcome") end,
			},

			-- What's new, folded at the foot of the page (News, above).
			newsHeader = {
				type = "header", name = function() return News.Title() end, order = 97,
				hidden = function() return #News.Blocks() == 0 end,
			},
			newsHead1 = {
				type = "description", order = 97.01, fontSize = "medium",
				hidden = function() return News.Blocks()[1] == nil end,
				name = function() return News.Head(1) end,
			},
			newsNote1 = {
				type = "description", order = 97.015, fontSize = "medium",
				hidden = function() return News.Text(1) == "" end,
				name = function() return News.Text(1) end,
			},
			newsHead2 = {
				type = "description", order = 97.02, fontSize = "medium",
				hidden = function() return News.Blocks()[2] == nil end,
				name = function() return News.Head(2) end,
			},
			newsNote2 = {
				type = "description", order = 97.025, fontSize = "medium",
				hidden = function() return News.Text(2) == "" end,
				name = function() return News.Text(2) end,
			},
			newsHead3 = {
				type = "description", order = 97.03, fontSize = "medium",
				hidden = function() return News.Blocks()[3] == nil end,
				name = function() return News.Head(3) end,
			},
			newsNote3 = {
				type = "description", order = 97.035, fontSize = "medium",
				hidden = function() return News.Text(3) == "" end,
				name = function() return News.Text(3) end,
			},
			newsHead4 = {
				type = "description", order = 97.04, fontSize = "medium",
				hidden = function() return News.Blocks()[4] == nil end,
				name = function() return News.Head(4) end,
			},
			newsNote4 = {
				type = "description", order = 97.045, fontSize = "medium",
				hidden = function() return News.Text(4) == "" end,
				name = function() return News.Text(4) end,
			},
			newsHead5 = {
				type = "description", order = 97.05, fontSize = "medium",
				hidden = function() return News.Blocks()[5] == nil end,
				name = function() return News.Head(5) end,
			},
			newsNote5 = {
				type = "description", order = 97.055, fontSize = "medium",
				hidden = function() return News.Text(5) == "" end,
				name = function() return News.Text(5) end,
			},
			newsHead6 = {
				type = "description", order = 97.06, fontSize = "medium",
				hidden = function() return News.Blocks()[6] == nil end,
				name = function() return News.Head(6) end,
			},
			newsNote6 = {
				type = "description", order = 97.065, fontSize = "medium",
				hidden = function() return News.Text(6) == "" end,
				name = function() return News.Text(6) end,
			},
			newsHead7 = {
				type = "description", order = 97.07, fontSize = "medium",
				hidden = function() return News.Blocks()[7] == nil end,
				name = function() return News.Head(7) end,
			},
			newsNote7 = {
				type = "description", order = 97.075, fontSize = "medium",
				hidden = function() return News.Text(7) == "" end,
				name = function() return News.Text(7) end,
			},
			newsHead8 = {
				type = "description", order = 97.08, fontSize = "medium",
				hidden = function() return News.Blocks()[8] == nil end,
				name = function() return News.Head(8) end,
			},
			newsNote8 = {
				type = "description", order = 97.085, fontSize = "medium",
				hidden = function() return News.Text(8) == "" end,
				name = function() return News.Text(8) end,
			},
			newsHead9 = {
				type = "description", order = 97.09, fontSize = "medium",
				hidden = function() return News.Blocks()[9] == nil end,
				name = function() return News.Head(9) end,
			},
			newsNote9 = {
				type = "description", order = 97.095, fontSize = "medium",
				hidden = function() return News.Text(9) == "" end,
				name = function() return News.Text(9) end,
			},
			newsHead10 = {
				type = "description", order = 97.10, fontSize = "medium",
				hidden = function() return News.Blocks()[10] == nil end,
				name = function() return News.Head(10) end,
			},
			newsNote10 = {
				type = "description", order = 97.105, fontSize = "medium",
				hidden = function() return News.Text(10) == "" end,
				name = function() return News.Text(10) end,
			},
			newsHead11 = {
				type = "description", order = 97.11, fontSize = "medium",
				hidden = function() return News.Blocks()[11] == nil end,
				name = function() return News.Head(11) end,
			},
			newsNote11 = {
				type = "description", order = 97.115, fontSize = "medium",
				hidden = function() return News.Text(11) == "" end,
				name = function() return News.Text(11) end,
			},
			newsHead12 = {
				type = "description", order = 97.12, fontSize = "medium",
				hidden = function() return News.Blocks()[12] == nil end,
				name = function() return News.Head(12) end,
			},
			newsNote12 = {
				type = "description", order = 97.125, fontSize = "medium",
				hidden = function() return News.Text(12) == "" end,
				name = function() return News.Text(12) end,
			},
			newsHead13 = {
				type = "description", order = 97.13, fontSize = "medium",
				hidden = function() return News.Blocks()[13] == nil end,
				name = function() return News.Head(13) end,
			},
			newsNote13 = {
				type = "description", order = 97.135, fontSize = "medium",
				hidden = function() return News.Text(13) == "" end,
				name = function() return News.Text(13) end,
			},
			newsHead14 = {
				type = "description", order = 97.14, fontSize = "medium",
				hidden = function() return News.Blocks()[14] == nil end,
				name = function() return News.Head(14) end,
			},
			newsNote14 = {
				type = "description", order = 97.145, fontSize = "medium",
				hidden = function() return News.Text(14) == "" end,
				name = function() return News.Text(14) end,
			},
			newsHead15 = {
				type = "description", order = 97.15, fontSize = "medium",
				hidden = function() return News.Blocks()[15] == nil end,
				name = function() return News.Head(15) end,
			},
			newsNote15 = {
				type = "description", order = 97.155, fontSize = "medium",
				hidden = function() return News.Text(15) == "" end,
				name = function() return News.Text(15) end,
			},
			newsHead16 = {
				type = "description", order = 97.16, fontSize = "medium",
				hidden = function() return News.Blocks()[16] == nil end,
				name = function() return News.Head(16) end,
			},
			newsNote16 = {
				type = "description", order = 97.165, fontSize = "medium",
				hidden = function() return News.Text(16) == "" end,
				name = function() return News.Text(16) end,
			},
		},
	}
end
