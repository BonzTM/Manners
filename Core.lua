-- Manners -- core: the addon object, secret-safe access, failure handling,
-- defaults and their repair, the capability probe, which buff for which
-- person, unit inspection, names, and the lifecycle with its events.
--
-- Blizzard will not let an addon cast a spell on its own: CastSpellByName and
-- friends are protected and only run from a hardware event. So this addon does
-- every part of the job except the keypress -- it decides who deserves a buff
-- and parks that decision on a secure button. Prompt/ owns that button; this
-- file and the eight after it in Manners.toc work out what goes on it:
--
--   Range.lua      how near a passer-by has to be
--   Speech.lua     the phrase sets and the line said with a click
--   Queue.lua      debts, refusals, the never-offer list, friends, BuildQueue
--   GroupBuffs.lua one cast for a whole party in place of single casts
--   Requests.lua   people who ask for a buff in chat
--   Favours.lua    noticing that somebody buffed you
--   Clicks.lua     what became of a press, the global cooldown, the macro
--   Commands.lua   first run, test console, snooze, sharing, slash commands
--
-- A local one of them needs from another goes on ns where it is defined: a
-- later file copies it into a local at load, an earlier one (this, for the
-- lifecycle) reads it off ns at call time. "Core" in another file means this
-- file and those eight.

local ns = select(2, ...)
local L = ns.L

local addon = LibStub("AceAddon-3.0"):NewAddon((...), "AceEvent-3.0", "AceConsole-3.0", "AceTimer-3.0")
ns.addon = addon

-- Every line Manners prints to your chat frame goes through addon:Print. With
-- "Say nothing at all in chat" on (silentChat) none does -- not the few lines
-- the chat switch above it leaves, about a title earned, the game refusing a
-- person or a skip in a fight -- except the answer to a command you typed
-- (ns.answering, Commands.lua) and what addon:Reply says: the result of
-- pasting settings, the lines of a set you loaded or tried.
-- Both go to the chat window "Send Manners messages to" names (chat.frame,
-- ns.ChatFrame), or the default one.
do
	local acePrint = addon.Print
	function addon:Print(...)
		local db = self.db and self.db.profile
		if db and db.silentChat == true and not ns.answering then return end
		local frame = ns.ChatFrame(db)
		if frame then return acePrint(self, frame, ...) end
		return acePrint(self, ...)
	end
	function addon:Reply(...)
		local frame = ns.ChatFrame(self.db and self.db.profile)
		if frame then return acePrint(self, frame, ...) end
		return acePrint(self, ...)
	end
end

-- The chat windows a line may be sent to: { index, name } for each tab with a
-- name that is open (shown, or docked beside the others), the combat log left
-- out. Read when the options list them and when a line is printed, never in
-- a scan.
function ns.ChatWindows()
	local out = {}
	local info = _G.GetChatWindowInfo
	if type(info) ~= "function" then return out end
	local count = tonumber(_G.NUM_CHAT_WINDOWS) or 0
	for i = 1, count do
		local name, _, _, _, _, _, shown, _, docked = info(i)
		if type(name) == "string" and name ~= "" and (shown or docked)
			and name ~= _G.COMBAT_LOG then
			local frame = _G["ChatFrame" .. i]
			if type(frame) == "table" and type(frame.AddMessage) == "function" then
				out[#out + 1] = { index = i, name = name, frame = frame }
			end
		end
	end
	return out
end

-- The frame chat.frame names, or nil for the default window: nil too when
-- that tab is closed or renamed, so a line still lands in the default one.
function ns.ChatFrame(db)
	local want = db and type(db.chat) == "table" and db.chat.frame
	if type(want) ~= "string" or want == "" then return nil end
	for _, tab in ipairs(ns.ChatWindows()) do
		if tab.name == want then return tab.frame end
	end
	return nil
end

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
ns.MANA = MANA

-- The label for Bindings.xml's entry under Options > Keybindings (this client's
-- game menu has no Key Bindings entry). A CLICK binding's name is not a Lua
-- identifier, so the label is set through _G.
_G["BINDING_NAME_CLICK MannersPrompt:LeftButton"] = L["Buff the prompted player"]
_G["BINDING_NAME_CLICK MannersSupplies:LeftButton"] = L["Use the item on the consumables button"]
-- The break-free button (Prompt/BreakFree.lua), for a Forsaken.
_G["BINDING_NAME_CLICK MannersBreakFree:LeftButton"] = L["Break free: Will of the Forsaken"]

---------------------------------------------------------------------------
-- secret-safe access
--
-- The protection policy. On Forever and retail most API calls hand back a
-- secret rather than throw, so a result is made safe with plain(), which
-- turns a secret into nil ("cannot tell"), and the call itself is not
-- wrapped. A function that may be missing gets a type() check on the global,
-- read at call time.
--
-- pcall is only for calls that can throw:
--   - the aura reads the client restricts per spell. These keep a bare inline
--     pcall per read, never safecall, behind the aura cache;
--   - third-party library code (LibRangeCheck);
--   - calls handed a value that may be secret, such as a GUID;
--   - APIs whose signature differs between client generations;
--   - macro and settings setup.
--
-- Everything else on a busy path (per unit, per event, per repaint) calls the
-- client directly: type check, call, then plain() on each return it uses.
-- safecall costs about 310 ns a call against about 45 ns for the direct form,
-- so it is for once-per-scan and UI-rate calls, where it costs nothing
-- measurable.
--
-- ns.Guard stays at event, timer and module boundaries: one pcall per event,
-- about 80 ns. One fault is then named in /manners errors and never stops the
-- scanner. A throw inside the scan is caught there, not read as "cannot tell".
--
-- tests/scenarios/perf-budget.lua holds the scan to this on every client: a
-- budget of pcalls, calls to the client and memory per scan for each place
-- (a city is about 10 pcalls, a raid 14).
---------------------------------------------------------------------------

local issecretvalue = _G.issecretvalue
local InCombatLockdown = _G.InCombatLockdown
local GetTime = _G.GetTime

-- Secrets throw on comparison and arithmetic, so anything branched on comes
-- through here: nil when we may not look.
local function plain(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end
ns.plain = plain

-- For the once-per-scan and UI-rate places the policy above allows: nil when
-- the call is missing or throws, else its first three returns made plain.
local function safecall(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if not ok then return nil end
	if issecretvalue then
		if issecretvalue(a) then a = nil end
		if issecretvalue(b) then b = nil end
		if issecretvalue(c) then c = nil end
	end
	return a, b, c
end
ns.safecall = safecall

local function safecallok(fn, ...)
	if type(fn) ~= "function" then return false end
	local ok, a, b, c = pcall(fn, ...)
	return ok, a, b, c
end
ns.safecallok = safecallok

-- One token swapped for one piece of text, never read as a pattern: in a gsub
-- template "%" is an escape, and players type the reason lines and phrases
-- ("10% left"); a function replacement is returned verbatim.
--
-- A repaint asks this about seventeen times, mostly for a token its line does
-- not hold, so a plain find answers that first; every token is a literal
-- "{word}", which a plain find and gsub read alike. One file-level function
-- hands back the value, not a closure per call.
do
	local swapValue
	local function SwapValue() return swapValue end
	function ns.Swap(text, token, value)
		text = text or ""
		if not text:find(token, 1, true) then return text end
		swapValue = value or ""
		return (text:gsub(token, SwapValue))
	end
end

---------------------------------------------------------------------------
-- failure handling
--
-- Script errors are invisible unless the player turned them on, and a repeating
-- timer whose function throws simply stops. Anything that can fail goes through
-- here so the failure is named instead.
---------------------------------------------------------------------------

-- The trail: the last TRAIL_MAX things Manners saw or did -- a favour noticed,
-- somebody new on the prompt, a press, what became of it, a refusal, a fight
-- starting and ending, the bar macro written, an error -- for the full check-up
-- (Options/Diagnostics.lua, ns.FullReport), so a report shows what led up to a
-- bug and not only how things stand. Kept in the character's saved variables,
-- so it survives the /reload a player makes before reporting. One short line per
-- event, never per scan; `who` is the person's name, which the report replaces
-- with an alias.
do
local TRAIL_MAX = 300
-- What one fight did, counted on the fight's own paths (never the scan) and
-- written as one trail line when it ends.
ns.fightTally = { started = nil }
function ns.FightSummary()
	local tally = ns.fightTally
	if not tally.started then return end
	local took = math.max(0, math.floor(GetTime() - tally.started))
	tally.started = nil
	local prompt = ns.Prompt
	local hidden = prompt and prompt.FightHideArmed and prompt:FightHideArmed()
	local steps, of
	if prompt and prompt.FightRotaSteps then steps, of = prompt:FightRotaSteps() end
	local rota = steps and ("%d steps of %d"):format(steps, of or 0) or "none"
	local cure = ns.CureFight and ns.CureFight.LastFight and ns.CureFight.LastFight() or {}
	local lit = ns.BreakFree and ns.BreakFree.FightLit and ns.BreakFree.FightLit() or 0
	ns.Trail("fight", ("fight summary: %ds; prompt %s; rota %s; cure shown %d times, %d reads, %d withheld; break free lit %d times")
		:format(took, hidden and "hidden" or "up", rota, cure.shows or 0, cure.reads or 0, cure.secret or 0, lit))
end
function ns.Trail(kind, text, who)
	local db = ns.addon and ns.addon.db
	local char = db and db.char
	if type(char) ~= "table" then return end
	local trail = char.trail
	if type(trail) ~= "table" then
		trail = {}
		char.trail = trail
	end
	trail[#trail + 1] = { at = time(), kind = tostring(kind), text = tostring(text or ""),
		who = type(who) == "string" and who or nil }
	while #trail > TRAIL_MAX do table.remove(trail, 1) end
end
end

-- The last thirty failures (Guard wraps the tick, so one can repeat 2.5 times a
-- second), the count of all of them ever, and which labels have been announced.
ns.errors = {}
ns.errorCount = 0
ns.shouted = {}

-- A fault that repeats: the same label failing BROKEN_AFTER times with no gap
-- of BROKEN_SECONDS between them (the scan, failing 2.5 times a second, gets
-- there in about a second; a rare fault never does). Per label, the run's
-- count and the time of its last failure. While one lasts, ns.Broken() names
-- it, and the launcher's state says so in red ahead of everything but "off"
-- (Options/Launcher.lua, kind "broken"): its tooltip, its broker text and the
-- options window's strip, all places a player who chose "Say nothing at all
-- in chat" still looks. For that player, whose chat line silentChat swallows,
-- one line goes on screen as well (UIErrorsFrame, not chat), once a session.
local BROKEN_AFTER, BROKEN_SECONDS = 3, 10
local failing = {}
local broken = { shown = false, told = false }

function ns.Broken()
	local now, worst = GetTime(), nil
	for label, run in pairs(failing) do
		if run.n >= BROKEN_AFTER and now - run.last <= BROKEN_SECONDS
			and (not worst or run.n > failing[worst].n) then
			worst = label
		end
	end
	return worst
end

-- Noted from Guard on every failure; never throws (Guard's own rule).
local function NoteFailing(label)
	local now = GetTime()
	local run = failing[label]
	if not run or now - run.last > BROKEN_SECONDS then
		run = { n = 0 }
		failing[label] = run
	end
	run.n, run.last = run.n + 1, now
	if run.n ~= BROKEN_AFTER then return end
	broken.shown = true
	local db = ns.addon and ns.addon.db and ns.addon.db.profile
	if not broken.told and db and db.silentChat == true then
		broken.told = true
		local screen = _G.UIErrorsFrame
		if type(screen) == "table" and type(screen.AddMessage) == "function" then
			-- The tab and the button by their own keys, so a translation names
			-- what the window shows; the command as it is typed.
			pcall(screen.AddMessage, screen, L["Manners keeps failing in %s, so the prompt may stop changing. %s on %s (%s) says what."]
				:format(label, L["Run a full check-up"], ns.TabName("diagnostics.fullReport"), "/manners"), 1, 0.25, 0.25)
		end
	end
	if ns.RepaintOptions and label ~= "options repaint" and label ~= "broker text" then ns.RepaintOptions() end
end

-- From the scan, after a good one: once the run has lapsed, the mark comes
-- down where it was shown. Costs one test of a flag while nothing is broken.
local function MendedScan()
	if broken.shown and not ns.Broken() then
		broken.shown = false
		if ns.RepaintOptions then ns.RepaintOptions() end
	end
end

function ns.Guard(label, fn, ...)
	local ok, err = pcall(fn, ...)
	if ok then return true end
	-- On the trail too, once a label: one that repeats each tick says so once.
	if not ns.shouted[label] then pcall(ns.Trail, "error", tostring(label) .. ": " .. tostring(err)) end

	-- This function is the thing that stops a failure being silent, so it must
	-- never be the thing that throws.
	label = tostring(label)
	err = tostring(err)
	ns.errorCount = (ns.errorCount or 0) + 1
	ns.errors[#ns.errors + 1] = { at = date("%H:%M:%S"), where = label, err = err }
	while #ns.errors > 30 do table.remove(ns.errors, 1) end
	pcall(NoteFailing, label)

	if not ns.shouted[label] then
		ns.shouted[label] = true
		-- Handed on to the game's error handler as well, once per label, so an
		-- error addon (or the game's own Lua error window, if the player turned
		-- it on) sees what broke as it sees any addon's failure. Protected: the
		-- handler is somebody else's code.
		local getHandler = _G.geterrorhandler
		local handler = type(getHandler) == "function" and getHandler()
		if type(handler) == "function" then pcall(handler, "Manners: " .. label .. ": " .. err) end
		if ns.addon and ns.addon.Print then
			-- The label is the code's own name for the handler and the command
			-- is typed as it stands, so neither is the translator's to change.
			ns.addon:Print(L["|cffff4040something broke in %s|r -- %s |cff808080(%s for the rest)|r"]
				:format(label, err, "/manners errors"))
		end
		-- A link to the Report a bug window, once a session (Options/BugReport.lua).
		if ns.OfferReport then pcall(ns.OfferReport) end
		-- Repaint Diagnostics once per new failure, but not for a failure of
		-- the repaint itself, which would only fail again.
		if ns.RepaintOptions and label ~= "options repaint" and label ~= "broker text" then
			ns.RepaintOptions()
		end
	end
	return false
end

---------------------------------------------------------------------------
-- telling the settings UI that something changed under it
--
-- AceConfig reads a control's value, name and `hidden` only while drawing, and
-- the broker text is assigned once, so anything that changes a setting outside
-- its own control (slash commands, the minimap right-click, a fight starting
-- or ending) calls this. Both halves are optional and guarded: Options/ may
-- not have loaded, and a failed repaint must not take down the caller.
---------------------------------------------------------------------------

function ns.RepaintOptions()
	if ns.RefreshOptionsDisplay then
		ns.Guard("options repaint", ns.RefreshOptionsDisplay)
	end
	if ns.RefreshBrokerText then
		ns.Guard("broker text", ns.RefreshBrokerText)
	end
end

-- The options page a control is on, by name as the window shows it, for text
-- that tells a player where to find a switch (Options/Shared.lua, Page.TabOf).
-- Files that load before Options/ call this only when a line is said, never
-- at load. "" while the window's layout is not there.
function ns.TabName(path)
	local page = ns.OptionsPage
	return page and page.TabOf and page.TabOf(path) or ""
end

-- The last grey line of a button's tooltip: where its settings are. A tooltip
-- is not protected, so this is fine in a fight.
function ns.AddSettingsLine(tip, path)
	local where = ns.TabName(path)
	if where == "" then return end
	-- Nothing to point at while the control is not shown to this character
	-- (a page or group of its own that is hidden): the line would send the
	-- player to a page their sidebar does not have.
	local UI = ns.WindowUI
	local item = UI and UI.Item and UI.Item(path)
	if item and UI.Hidden(item) then return end
	tip:AddLine(L["Its settings are in Manners' options, on %s."]:format(where), 0.75, 0.75, 0.75, true)
end

---------------------------------------------------------------------------
-- defaults
---------------------------------------------------------------------------

-- LibSharedMedia ships only "None", so Prompt/Prompt.lua registers our own.
-- A file id rather than a path, because Register rejects paths under Sound\.
ns.SOUND_KEY = "Manners alert"
ns.SOUND_FILE = 567458

local defaults = {
	profile = {
		enabled = true,
		-- "X buffed you", and why a cast failed. Off by default since 1.12.1: a
		-- player's chat filled up running past a crowd (asked for on CurseForge).
		verbose = false,
		-- Stronger than verbose: not one line of its own in chat (addon:Print).
		silentChat = false,
		-- A small box always on screen with the count of buffs given
		-- (LedgerBox.lua, GitHub issue 87). Off: nothing new shows unasked.
		givenBox = false,
		-- Which chat window the lines go to ("Send Manners messages to"): a
		-- tab's name, "" for the default one (ns.ChatFrame).
		chat = { frame = "" },
		-- One line in chat a while after login while Manners has no key
		-- (Options/Start.lua, ns.KeyNudge): three logins at most.
		keyReminder = true,
		debugClicks = false, -- raw attribute dump on every click; on via /manners clicks

		buff = {
			choice = "auto",
			-- The class's spells switched off, as a sparse set (absent = on).
			-- Keys are class-unique, so a shared profile cannot cross classes.
			skip = {},
			-- The buffs held to the tanks of your group (Buffs.lua, tankChoice), a
			-- sparse set like skip: absent is everybody.
			tanksOnly = {},
			-- Of those, the ones still offered to everybody outside your group
			-- (Offer to: Tanks, and anyone outside my group; what Tanks only did
			-- until it was made to mean it): the same sparse set. Absent, Tanks
			-- only holds a buff from everybody outside the group too.
			tanksOutside = {},
			-- Of the buffs held to tanks, the ones still reminded of on you
			-- whatever your role (Offer to: Tanks and me; asked for on
			-- CurseForge): the same sparse set, always beside tanksOnly.
			tanksMe = {},
			-- The buffs offered to nobody but you (Buffs.lua, tankChoice: a
			-- druid's Thorns on herself): the same sparse set.
			meOnly = {},
			-- Of the buffs a player may hold to tanks (Buffs.lua, tankChoice: a
			-- druid's Thorns), the ones never reminded of on you inside a
			-- dungeon or a raid, whatever Offer to says (asked for on CurseForge
			-- by a druid who heals there): the same sparse set, absent is as ever.
			notMeInside = {},
			-- Of the tankChoice buffs, the ones not offered to a hunter or warlock of
			-- your group whose pet is out (asked for on CurseForge, issue 98):
			-- absent is as ever.
			notPetOut = {},
			-- Of those, the ones offered to your target whatever Offer to says
			-- (Also offer to my target; asked for on CurseForge): the same
			-- sparse set, absent is as Offer to says.
			toTarget = {},
			-- The buffs kept for a favour and a request by name (Buffs.lua,
			-- returnOnly: Unending Breath) because the player chose that: a sparse
			-- set, absent is offered to everybody, as it was before 1.11.19.
			keptBack = {},
			-- A blessing for each class (Who to buff, under the buff order; a
			-- paladin's ask on CurseForge: Wisdom for mages rather than Kings):
			-- CLASS -> the key of the buff of yours tried first for somebody of
			-- that class, for a class whose buffs replace one another
			-- (PickBuffFor's exclusive branch). Absent is the walk as it stands.
			forClass = {},
			-- The buffs that are off until they are switched on (Buffs.lua, optIn:
			-- Detect Invisibility for your group), switched on: a sparse set, absent
			-- is off (ns.OptedOut).
			optIn = {},
			-- A buff held to your group by Manners' choice (Buffs.lua, membersOnly:
			-- a warlock's Detect Invisibility) offered to passers-by too, and to a
			-- passer-by who asks for it: asked for by a player. Off, so it stays
			-- the group's alone until somebody ticks it (ns.PassersToo).
			detectPassers = false,
			-- A paladin who knows Blessing of Kings offers it to everybody ahead of
			-- the rest (Buffs.lua, `strongest`; CastableBuffs). On: the strongest
			-- blessing first is what was asked for, and somebody already carrying
			-- one of yours, or Kings from another paladin, is handled as ever.
			kingsFirst = true,
			-- A paladin leaves alone anybody who carries a blessing from another
			-- paladin (PickBuffFor's exclusive branch): in a group where the
			-- blessings are shared out, theirs is the one they were given. Off,
			-- because blessings from two paladins stack and today it is offered.
			leaveBlessed = false,
			-- A paladin's Might is not offered to a mage, a warlock or a priest,
			-- for whom it does nothing (Core.lua, Castable): asked for on
			-- CurseForge. On since the right-buff audit (it was off, "because it
			-- takes away an offer somebody gets today"): melee attack power on a
			-- mage is the wrong buff, and whoever asks for it by name still gets it.
			skipCasters = true,
			-- Off: Battle Shout is offered as before. On: only a tank or a
			-- reliably identified melee recipient keeps an unasked reminder.
			shoutMelee = false,
			-- Off: Battle Shout follows the usual timing. On: unasked reminders
			-- wait until the player is in combat in a dungeon or raid.
			shoutCombatInstances = false,
			-- WoW Forever: somebody wearing a Fish Bowl's Boosted Stats (8% to all
			-- stats, which Kings replaces) is offered the paladin's other blessings
			-- first, and Kings only when nothing else of his is missing for them
			-- (Core.lua, SparesFishBowl). Asked for on GitHub (issue 12). Off,
			-- because it takes away an offer somebody gets today.
			spareFishBowl = false,
			-- Under it (GitHub issue 17): never Kings while they wear it, not
			-- even with nothing else of yours missing. A request by name still
			-- gets it. Read only while the switch above is on.
			neverFishBowl = false,
			-- WoW Forever: a campsite's Boosted Stamina, Intellect or Spirit is
			-- never cast over, whatever it is worth beside yours (Core.lua,
			-- UnitHasBuff; Buffs.lua, statTiers). Asked for on CurseForge. Off:
			-- the stronger buff is what somebody gets today.
			spareCamp = false,
			-- The order a class's buffs are tried in, set by hand (Who to buff, Buff
			-- order): order[CLASS] = { key, key, ... }, every buff of that class the
			-- client that wrote it has. Absent is Automatic -- the list as the buff
			-- set gives it, Kings ahead of it while kingsFirst is on -- and one that
			-- is there wins over kingsFirst. Per class, since the profile is shared by
			-- every character; a key this client lacks is kept for the client that
			-- has it (ns.ClampSettings, ns.WalkBuffs).
			order = {},
		},

		sources = {
			owed = true, -- people who buffed us
			group = true, -- party/raid missing it
			-- The pets of the people in it too: a hunter's beast, a warlock's
			-- demon (asked for on CurseForge by a hunter and a warlock). Off,
			-- and walked only with `group` on (Queue.lua, IterateUnits): a pet
			-- is reached by its name alone, which a player has to want.
			pets = false,
			-- A passer-by's pet: a hunter's beast or a warlock's demon outside the group (issue 98). Off, and walked only with `strangers` on; reached by its name, as a group pet is.
			strangerPets = false,
			-- Your resurrection for the group's dead, out of a fight (Resurrect.lua).
			-- On, the one offer here nobody ticked: it is for a member of your
			-- group, and only ever adds an offer. For a dead passer-by too: off.
			res = true,
			resStrangers = false,
			-- The group split with the other Manners users of your class in it
			-- (Share.lua), so two of you are not sent to the same member. On: it
			-- only takes double offers away, and does nothing with no other user.
			share = true,
			strangers = true, -- nearby non-group players
			-- A poison, a disease, a curse or a harmful spell taken off somebody,
			-- out of combat (Cures.lua): your party and raid, and passers-by.
			-- Both off: casting on other people in a new way is the player's
			-- to choose. Neither waits on `group` or `strangers` above.
			cures = false,
			curesStrangers = false,
			-- And on yourself (Cures.lua, ns.CureSelf), out of a fight: off, like
			-- the rest of the cures, a switch the player turns on.
			curesSelf = false,
			owedClassBuffsOnly = true, -- ignore stray HoTs and procs
			-- People who ask for your buff in chat. Off, because reading chat is
			-- guesswork, so the player should choose it.
			asked = false,
			-- A class's courtesies for whoever asks for one (Courtesy.lua), under
			-- `asked`, each off until ticked: a mage's water and food and his
			-- portals, a warlock's healthstones and summons.
			courtesyRefresh = false,
			courtesyPortals = false,
			courtesyHealthstones = false,
			courtesySummons = false,
			-- Manners: Services: water and food for your friendly target, and
			-- how much the trade window receives. Kept under their old paths.
			courtesyTarget = false,
			courtesyAmount = "fill",
			-- Yourself, missing your own buff. On: it costs nobody anything and reads
			-- your own auras, which the game does not hide.
			self = true,
			-- Somebody who could cast a buff you would want and do not wear,
			-- asked for it with one polite line (Ask.lua). Off: it speaks to
			-- other players, so the player chooses it.
			ask = false,
		},

		-- How an ask is said (Ask.lua): a whisper or /say, which of the three
		-- plain lines, and whether anybody is asked in a city or an inn.
		ask = {
			channel = "WHISPER",
			line = "moment",
			-- My own words (Ask.lua, line "own"): empty until written.
			own = "",
			inTowns = false,
			-- Pace (Ask.lua): the wait after any ask in seconds (Ask.REST_SECONDS),
			-- whether somebody you target is asked through it, and the lowest
			-- level asked (0 is anybody).
			rest = 120,
			targetNow = false,
			minLevel = 0,
			-- The order a paladin's blessings are asked for (Ask.lua,
			-- ask.blessingOrder): none here, which is Automatic.
		},

		-- A hunter's pet (HunterPet.lua): care, each with its own switch under
		-- Myself, and the moments with it (Bond with my pet). All on.
		beast = {
			call = true,
			revive = true,
			feed = true,
			mend = true,
			bond = true,
			-- All on but Growl's reminder and the Mend Pet button in a fight
			-- (Prompt/MendPet.lua: off by default since 1.12, a switch the player
			-- turns on); moments come Sometimes.
			all = true, leaveFood = true, growl = false, training = true, fightMend = false,
			pace = "sometimes", answer = true, words = true, memory = true,
			praise = true, comfort = true, welcome = true, sorry = true, hello = true, morning = true,
			road = true, play = true, share = true, family = true, missed = true, saved = true,
			grown = true, anniversary = true,
			-- Moments with a companion pet, any class (Modules/Pets/Companion.lua): off,
			-- and under it a pace, a switch a moment, its answer and your line, all on.
			companion = false, companionPace = "sometimes", companionHello = true, companionPraise = true,
			companionRoad = true, companionAnswer = true, companionWords = true,
		companionPlay = true, companionLevel = true, companionHome = true, companionBack = true,
		companionQuest = true,
		},

		-- The rest of "Myself": the buffs only your class puts on itself
		-- (Buffs.lua, VANILLA_OWN), and where you are reminded of any of it.
		ownBuffs = {
			-- Off: nobody needs Inner Fire at the auction house, and a prompt
			-- that nags in town teaches you to ignore it. One rule for
			-- everything on yourself, your group buff included (SelfEntry):
			-- two rules for one "You" on the prompt would be a puzzle.
			inCities = false,
			-- On: the reminders for what comes out of the bags -- an oil or a
			-- stone for the weapon, food -- come up only in a dungeon or a
			-- raid. A rogue's poisons and a fishing lure are not held to it.
			itemsInDungeons = false,
			-- With the switch above on, food (Well Fed) still comes up out in the
			-- world; stones, oils, flasks, elixirs and scrolls keep waiting for a
			-- dungeon or a raid (GitHub issue 37). Off: food waits as well.
			foodOutside = false,
			-- On: your own food, a stone or an oil for the weapon, a flask, an elixir
			-- and a scroll wait behind everybody else on the prompt (Queue.lua,
			-- PRIORITY.selfLast), so a busy place offers other people first.
			-- Asked for on CurseForge (GitHub issue 27).
			itemsLast = false,
			-- On: food, a weapon's stone, oil or poison and any other use of your own with a cast
			-- wait until you stand still (Moving, CutByMoving: used on the run they are cut short
			-- or wasted). Off: they stay on the prompt while you move, and the game may refuse the
			-- press. Asked for on GitHub (issue 31).
			holdMoving = true,
			-- Off: a warrior's Battle Shout is never offered to you (it covers you
			-- when it goes on your party). On: with nobody in your group, a missing
			-- or running-out shout is offered to you too (CastsOnSelf).
			shoutAlone = false,
			-- On: Dampen Magic (Buffs.lua, `solo`) is offered only while you are
			-- in no group: in one it cuts the healing you get (asked for on
			-- GitHub). Off: offered in a group too.
			dampenAlone = true,
			-- The same for Amplify Magic (Buffs.lua, `solo`), a switch of its own.
			amplifyAlone = true,
			-- On: Dampen Magic, Amplify Magic and Ice Barrier (Buffs.lua, `foe`) are
			-- offered only with an enemy near: your target one you can attack, or a
			-- hostile nameplate shown (ns.EnemyNear). Asked for by the owner.
			foeOnly = true,
			-- On: a shaman's weapon imbues come ahead of his shield on the prompt
			-- (KnownOwnFamilies), for one who is short of mana for the shield.
			imbueFirst = false,
			-- On: the sleeping bag comes up again in Well-Rested's last five
			-- minutes, not only once it has gone (OwnVerdict).
			restedEarly = false,
			-- On: food, flasks, elixirs and scrolls wait while the sleeping bag is
			-- due or you lie in it, so none of them runs while you rest (OwnVerdict).
			restedFirst = false,
			-- Off: food, flasks, elixirs, scrolls and a weapon's oils, stones and
			-- poisons come up on the prompt as "You". On: on a button of their
			-- own (Prompt/Supplies.lua, ns.SupplyEntry), asked for on CurseForge,
			-- so the prompt can stay in plain sight and they out of the way.
			apart = false,
			-- On: the item's name under the consumables button (Supplies.lua, caption).
			-- Off: the icon alone; the name still shows while it is unlocked or moved.
			apartName = true,
			-- Off: no scroll of any kind is offered (Buffs.lua, isScroll: the stat
			-- scrolls, a mage's familiar and imbue on Forever) and their switches
			-- leave the page; each keeps its pick below for when this is on again.
			-- On by default, which is how they were before the switch.
			scrolls = true,
			-- Which pet the journal brings out with the companion pet switch on
			-- (Companion.lua, Forever): "last" (the one out last, else a
			-- favourite, else any), "favourite" or "random" (any pet).
			petChoice = "last",
			-- Which food Well Fed reminds you to eat with several in the bags
			-- (Core.lua, FoodByChoice): "best" (the first you can eat in the
			-- table's order, as it always was), "weakest" (the lowest level first)
			-- or a food's own key ("food" and its item id).
			foodOrder = "best",
			-- Per family, by its key: "auto" (Automatic, or ticked for a family of one),
			-- a spell's key (always that one), or "off" (Don't remind me). Filled below.
			pick = {},
			-- Per spell, by its key, of a family of several: true leaves it out
			-- of what is reminded ("Never remind me about"), whatever the
			-- pick. Filled below with a false for each, so it is shared,
			-- repaired and reset like the picks.
			leave = {},
			-- Elixirs to keep up (Classic Era and Forever, whose elixirs have no
			-- slot in the data: Buffs.lua, `keep`): per spell key, true for each
			-- elixir to keep on at once, each reminded of in turn while it is in
			-- the bags (Core.lua, KeepAnswer). Empty: any one elixir will do.
			elixirKeep = {},
		},

		-- The order of the queue, not who is on it.
		priority = {
			target = true, -- a deliberate target outranks a favour owed
			-- Friends and guildmates ahead of the rest of their kind. On,
			-- because it only reorders people who were offered anyway.
			friends = true,
			-- Group members missing your buff go first while a ready check runs, and so
			-- does somebody just back from the dead. On, for the same reason as friends.
			readyCheck = true,
			revived = true,
		},

		-- One cast for a whole party (GroupBuffs.lua). On: only somebody who has
		-- learned the group version and carries its reagent gets it -- nobody does
		-- but to use it -- and it saves the mana and presses of one by one.
		groupBuffs = {
			use = true,
			-- How many of one party (or, for a Greater Blessing, one class)
			-- must be missing the buff. Three: fewer is as quick one by one,
			-- and not worth a reagent.
			atLeast = 3,
			-- The count a group cast's heads-up is said at (five).
			lowStock = 5,
			-- Also say it on arriving somewhere you rest (a town or an inn). Off.
			restNote = false,
		},

		-- People never to offer anything to, as a set of filed names. Somebody
		-- on it who buffs you is still offered the favour back (STATUS.md).
		never = {},

		filters = {
			relevantOnly = true, -- skip people the buff does nothing for
			requireInRange = true,
			-- How near a passer-by has to be: cast | near | beside. Not "cast",
			-- because thirty yards of a city square is twenty-odd nameplates.
			proximity = "near",
			-- Passers-by only where the game calls you resting. Off, because
			-- it takes away offers somebody gets today.
			restingOnly = false,
			-- Nothing offered to anybody, passers-by, your group and a favour
			-- you owe alike, while the game calls you resting: a city or an
			-- inn. Off, because it takes away offers somebody gets today.
			quietInTowns = false,
			-- Where that holds: both | cities | inns. A city is one of the capitals
			-- by the client's own map ids (Range.lua, ns.InCity), an inn anywhere
			-- else the game calls you resting. Both, as it always was.
			quietInTownsWhere = "both",
			-- On: while resting in a city or an inn, the buffs that last this many
			-- minutes or less are not offered (Core.lua, Castable): Thorns held
			-- back where Mark of the Wild still goes (a CurseForge comment).
			quietShortInTowns = false,
			quietShortMinutes = 15,
			-- The same inside a dungeon or a raid (Queue.lua, Inside): nothing
			-- for anybody but a target or focus. A battleground or an arena goes
			-- by battle.team below, which ticking this one unticks.
			quietInInstances = false,
			-- On: the two rules above hold back the target and focus too, which
			-- they leave alone otherwise (asked for on GitHub, issue 8).
			quietTargets = false,
			-- Guilds nobody is offered anything from, one name a line (Queue.lua,
			-- SkippedGuilds): asked for on CurseForge.
			skipGuilds = "",
			-- The players and guilds the mute list mutes, read live (Queue.lua,
			-- Mute): asked for on GitHub (issue 30). Off, as every new skip.
			skipMuted = false,
			-- Classes left out as passers-by, as a sparse set of class tokens
			-- (absent = offered): asked for on CurseForge. Your group, a favour,
			-- a request and your target or focus are not held to it.
			skipNearbyClasses = {},
			reachableOnly = true, -- hide people we cannot actually reach
			restoreTarget = true, -- hand your target back after buffing
			whenBuffed = "skip", -- skip | refresh | always
			-- The most minutes before a buff ends that a top-up is ever offered
			-- (the ceiling of its lead, worked out from how long the buff lasts:
			-- see "how early a top-up is offered").
			refreshUnder = 5,
			-- In a raid or a dungeon the lead is this many times longer: a fight
			-- and the drinking after it take minutes.
			refreshRaid = 2,
			-- Your own buffs, and the ones you put on yourself, are topped up
			-- before they run out whatever whenBuffed says for other people
			-- (ns.SelfWhenBuffed), and selfLead minutes ahead when set (0: the
			-- moment worked out from the buff's length, ns.LeadFor).
			selfTopUp = true,
			selfLead = 0,
			-- Off: somebody whose buffs the client will not show is offered,
			-- "unverified" (but not in the first seconds after a fight:
			-- UNVERIFIED_SECONDS). On, never: a player asked for it.
			verifiedOnly = false,
			-- Off: somebody who buffed you and already wears everything you
			-- could give them, with more than the top-up lead left, whoever cast
			-- it, is offered nothing, and the favour is let go at once (Queue.lua,
			-- "covered"). On, the buff they hold is refreshed to return it, as it
			-- always was until a priest asked (CurseForge).
			repayCovered = false,
			minLevel = 1,
			-- A cure is offered only for a debuff with more than this many
			-- seconds left (Cures.lua): one about to run out is not worth the press.
			cureSeconds = 10,
			-- Off, because a press on a mount dismounts you, which somebody
			-- buffing from the saddle may want. Dead, taxi and vehicle need no
			-- switch: nothing can be cast there, so BuildQueue offers nobody.
			hideMounted = false,
			-- Off; a press while fishing ends the cast; a lure still comes up.
			hideFishing = false,
			-- Off; a press while crafting gets in the way of the next make.
			hideCrafting = false,
			-- Nobody flagged for PvP, while you are not flagged yourself
			-- (Queue.lua, "flagged for PvP"). On: a buff on them flags you
			-- too, for minutes, which nobody asked for by buffing back.
			skipPvP = true,
			-- Nobody the game says is in a fight (Queue.lua, "in a fight"): a
			-- buff on them pulls you in. Off: asked for on CurseForge.
			skipFighting = false,
			-- Off: an option a player asked for (see SelfServed in Queue.lua).
			skipSameClass = false,
			-- The share of your mana (0-90) kept for yourself: below it, only
			-- a favour owed or a request from chat is offered. 0 is off.
			manaFloor = 0,
			-- What it still offers below it (Queue.lua, ns.ManaFloorKeeps):
			-- "asked" (favours, requests and your own buff, as it always did),
			-- "self" (your own buff alone) or "none".
			manaFloorKeeps = "asked",
			-- The raid groups (1-8) switched off, as a sparse set (absent = on): in a
			-- raid, those groups are offered nothing unasked.
			skipRaidGroups = {},
		},

		-- In battlegrounds and arenas (Battle.lua, When to offer): a section of
		-- its own, which decides there whatever Offer nothing in dungeons, raids
		-- and battlegrounds says.
		battle = {
			-- On: your team is offered there -- freely before the gates open,
			-- then out of combat and within reach. Off: nobody else is.
			team = true,
			-- Off: no line is said with a cast there, in any channel.
			speak = false,
			-- On: the /thank and the whispered thank-you go there too, to your
			-- own team alone. Off: nobody is thanked there, as before 1.11.25.
			thank = true,
			-- Off: what Consumables only in dungeons and raids holds back stays
			-- held there. On: a battleground or an arena counts as a dungeon.
			items = false,
		},

		timing = {
			reciprocateWindow = 120,
			retryCooldown = 12,
			-- How long a right-click on the prompt (or Not now) leaves somebody, or
			-- your own buff, alone. Was the retry cooldown's number until 1.11.14.
			skipSeconds = 12,
			-- How long a right-click on one of your own buffs leaves it alone, in minutes; 0 follows skipSeconds.
			ownSkipMinutes = 0,
			-- Asked for on CurseForge: after a right-click on one of your own buffs,
			-- small buttons to leave it alone 15, 30, 45 or 60 minutes. Off.
			ownSkipChoices = false,
			scanInterval = 0.4,
			graceSeconds = 45,
			keepDebts = true,
		},

		prompt = {
			locked = true,
			-- Unlocked while the game's Edit Mode is open, locked again when it
			-- closes (Prompt/Button.lua, "Edit Mode").
			moveInEditMode = true,
			-- Just above the action bars rather than over the play area, where
			-- it would swallow clicks. The bottom edge keeps that distance at
			-- any resolution, which a CENTER offset does not.
			point = "BOTTOM",
			relPoint = "BOTTOM",
			x = 0,
			y = 300,
			width = 220,
			height = 44,
			scale = 1,
			alpha = 1,
			-- The whole prompt off the screen for a fight, its key, its list and
			-- the bar macro casting nothing meanwhile (Prompt/Fight.lua). Off by
			-- default; gone in 1.12 and back at players' asking.
			hideInFight = false,
			-- In a fight, with the prompt left up, each press moves the button
			-- on to the next person the queue held as the fight began
			-- (Prompt/Fight.lua, the fight's rota). Off, a fight holds the
			-- prompt on the one person, as it did before 1.11.19.
			fightRota = true,
			-- A Forsaken's Will of the Forsaken on a button of its own beside
			-- the prompt, shown in every fight and lit up while feared,
			-- charmed or asleep (Prompt/BreakFree.lua). Only a character with
			-- the ability ever sees the switch. Off by default since 1.12 (Manners
			-- back to its essentials): a switch the player turns on.
			breakFree = false,
			-- When the Will of the Forsaken and Mend Pet buttons show in a fight
			-- (Prompt/BreakFree.lua, Prompt/MendPet.lua): needed, out of sight (alpha
			-- 0) until Manners sees the need; always, dim for the whole fight as before
			-- 1.11.34. The cure button keeps its own rule.
			fightButtons = "needed",
			-- The class's cure on a button of its own beside the prompt for a
			-- fight, out of sight until somebody near you needs it
			-- (Prompt/CureFight.lua): out of sight (alpha 0) until a read in the
			-- fight finds somebody near with a debuff the cure removes. Off by
			-- default since 1.12 (Manners back to its essentials).
			cureFight = false,
			-- A class with two cures (a druid, a priest or a shaman on the older
			-- clients) gets a button and a key for each, the second below the
			-- first, each shown only for the kinds its cure takes off. Off: one
			-- button, the second cure on Shift (Prompt/CureFight.lua).
			cureFightEach = true,
			-- A cure assigned to Plain, Shift or Ctrl by the Combat module.
			-- Kept per class because profiles are shared by every character.
			cureFightMods = {},
			-- The prompt's own key casts the cure button for a fight the pull left
			-- the prompt holding nothing in (Modules/Combat/CureFight.lua,
			-- ArmPromptKey). Off.
			cureFightPromptKey = false,
			-- What the prompt's own key casts in a fight, and with Shift and Ctrl
			-- held, the Combat module's fight key (Modules/Combat/FightKey.lua).
			-- Per class (class -> { plain, shift, ctrl -> a key of its list }), since
			-- every character shares the profile; nothing is picked. Who each lands
			-- on: "me", "target" or "mouse", the same way.
			fightKeyPicks = {},
			fightKeyWho = {},
			-- Fire Ward or Frost Ward after a plain school-damage read in a
			-- fight, on a Combat-module secure button. Off by default.
			reactiveWards = false,
			-- The options window fading after a change on Look, so the prompt
			-- shows behind it (Options/Window/Window.lua, PeekTarget). Off since
			-- 1.11.20: players found it in the way.
			peekOnChange = false,

			-- Glass again from 1.5.1: 1.5.0 made Luxe the default, and in the game its
			-- reason tag read white on white for a passer-by -- the preview renderer draws
			-- light layers far gentler than the client does. AceDB never saves a value
			-- equal to its default, so everybody who never picked a look is back on
			-- Glass; a look somebody picked, Luxe included, is kept.
			style = "glass",
			-- Use my class's look on each character (Looks/Looks.lua, ONE LOOK A
			-- CLASS): off. classStyles: CLASS -> the one of that class's own looks
			-- picked; prompt.profileStyle (no default) is the profile's own look
			-- while it is on.
			classLook = false,
			classStyles = {},
			accentByReason = true,
			-- standard | colourblind: which reason colours (Prompt/Prompt.lua).
			reasonPalette = "standard",
			accentMode = "icon", -- icon | stripe | both | off
			flashStyle = "pulse", -- pulse | once | off
			-- /thank somebody who buffs you (Favours.lua). Off: an emote is
			-- seen by everybody nearby, so the player chooses to make one.
			thankEmote = false,
			-- Which emote it is (1.11.3): one of ns.THANK_EMOTES, by token. /thank until
			-- the player picks another; the emote is made at the person who buffed you.
			thankEmoteToken = "THANK",
			-- Others to pick from at random (1.11.20, asked for on CurseForge): a
			-- sparse set of tokens of ns.THANK_EMOTES, ticked true. Empty, the
			-- emote above is the only one.
			thankEmoteMore = {},
			-- A thank-you whispered to somebody who buffs you and is owed nothing
			-- back (Speech.lua, ns.ThankWhisper). Off: it goes to a stranger.
			thankWhisper = false,
			-- Both of those after a pause of a second or three rather than the
			-- moment the buff lands (Favours.lua, ThankFavour). Off: somebody who
			-- buffs in passing on a mount may be gone by then.
			thankDelay = false,
			-- The emote with nobody targeted for a class buff whose caster the
			-- game names to nobody, and the whispered thank-you by name to
			-- somebody only the combat log names (Favours.lua, ThankUnseen and
			-- ThankByName; asked for on CurseForge). Off: an emote at nobody is
			-- still seen by everybody near.
			thankUnseen = false,
			-- Every thank above waits for a press of the prompt instead of going
			-- out by itself (ThankPress.lua; asked for on CurseForge). Off: the
			-- thanks go as they always have.
			thankAsk = false,
			-- No /thank and no whispered thank-you while you are in a party or a
			-- raid outside a battleground (Favours.lua, Held; asked for on
			-- CurseForge). Off: thanks go as before.
			thankNotInGroup = false,
			-- full | calm: calm is the prompt without the animations.
			effects = "full",
			-- The global cooldown swept over the spell icon.
			showCooldown = true,

			showIcon = true,
			iconSize = 30,
			roundIcon = false,
			-- The built-in looks' bezel round the icon, and the shadow (and on
			-- Minimal the outline) under the words: on, as the looks were drawn;
			-- off for a flat prompt, the icon and the words with nothing round
			-- them (Prompt/Panel.lua, Prompt/Text.lua).
			iconFrame = true,
			-- Glass's gryphons, one at each end (Looks/Glass.lua): off until
			-- they are switched on, since not everybody wants the bar that wide.
			gryphons = false,
			-- Earlier art: every look drawn as it was before its painted frame
			-- (Looks/Painted.lua), for whoever liked it better. Off: a look with a
			-- painting wears it.
			classicArt = false,
			-- Show my key on the prompt: "look" as the look has it (a painted
			-- look's own default from Looks/PaintedData.lua: shown on the class
			-- and themed looks, hidden on the calmer ones), "show" or "hide" on
			-- every look. No key bound shows nothing whatever it says.
			keycap = "look",
			textShadow = true,
			showCount = true,
			showQueue = false,
			queueRows = 3,
			-- A left click on a name in that list buffs them (Prompt/Rows.lua).
			-- Off: the list is only to read.
			clickRows = true,

			-- What hovering the prompt or a name in the list shows
			-- (Prompt/Button.lua): full | short | shift | off. Short is the name,
			-- why and a hint that Shift gives the rest; shift shows nothing until
			-- Shift is held; off none (the drag tooltip of an unlocked prompt
			-- stays, it explains the drag).
			tooltip = "short",
			-- Where it goes: beside (above or below the prompt and its list,
			-- whichever side has more room) | game (where the client puts its own
			-- tooltips).
			tooltipPosition = "beside",

			-- LibSharedMedia's own default font for this client's language: "Friz
			-- Quadrata TT" on most, but koKR, zhCN and zhTW register no such name,
			-- and a profile holding it read "(not loaded)" on its own Look page
			-- though nothing was wrong. AceDB writes no value equal to the default
			-- into the saved file, so an untouched profile follows the language of
			-- whichever client opens it, and only a font the player picked is kept.
			font = (function()
				local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
				local media = lsm and type(lsm.DefaultMedia) == "table" and lsm.DefaultMedia.font
				return type(media) == "string" and media ~= "" and media or "Friz Quadrata TT"
			end)(),
			fontSize = 13,
			fontColor = { 1, 1, 1, 1 },
			bgColor = { 0.04, 0.04, 0.06, 0.88 },
			accentColor = { 0.45, 0.4, 0.9, 1 },

			format = "{name}",
			showSub = true,
			-- Their guild, <Name>, after the reason on the second line.
			showGuild = false,
			-- Short to fit the 220px default width. They start in the player's
			-- language; AceDB stores a line only once somebody types their own.
			-- Each reason has its own words, so colour is never the only cue.
			reasonTarget = L["your target"],
			reasonOwed = L["buffed you"],
			reasonGroup = L["in your group"],
			reasonNearby = L["needs {buff}"],
			reasonAsked = L["asked for it"],
			-- Under "You" on the first line: which of your own buffs is off.
			reasonSelf = L["your own {buff}"],
			-- A top-up gets its own line rather than qualifying the player's
			-- text. {time} is what their current aura has left.
			reasonRefresh = L["expires in {time}"],
			reasonUnknown = L["unverified"],
			classColor = true,
		},

		speech = {
			enabled = false,
			channel = "SAY",
			-- Off from 1.5.1: with this on by default, a player ticked "Say a line when I
			-- buff someone", buffed a passer-by and heard nothing. The thank-you quick
			-- choices on Start here still switch it on for themselves.
			onlyWhenReturning = false,
			-- Filled in at load from the Roleplay set.
			phrases = "",
			-- The player's own lines said among the In character ones (Speech.lua,
			-- MixedIn): one a line, about one press in three while it holds any.
			-- Asked for on CurseForge by a player on the RP server.
			mixedLines = "",
			-- Say nothing in a party, Say nothing in a raid (Speech.lua,
			-- ns.GroupQuiet): no line goes out with a cast there, to anybody.
			-- Asked for by the author.
			quietInParty = false,
			quietInRaid = false,
			-- First name only (Speech.lua, ns.SaidName): {name} says the first
			-- word of a name with a surname. How often my own lines are said
			-- (Speech.lua, OwnTurn): "third", "half", "twothirds" or "always".
			-- Lines left out (Phrases.lua, RP.Pick): In character lines as
			-- written, never chosen. Asked for on CurseForge by a player on a
			-- roleplay realm.
			firstNameOnly = false,
			mixedShare = "third",
			leftOut = {},
		},

		-- owedOnly, to match the flash, which only pulses for a favour owed.
		sound = { enabled = false, file = ns.SOUND_KEY, owedOnly = true },
		-- A place of our own on the minimap's rim: LibDBIcon puts every addon at 225
		-- degrees, where the button sat on another addon's, and a player saw its "!"
		-- and got Manners' tooltip (1.5.1). A dragged button keeps its place.
		minimap = { hide = false, minimapPos = 195 },

		-- The consumables button (Prompt/Supplies.lua), shown with
		-- ownBuffs.apart on: where it sits (left of the prompt's default
		-- spot, above the action bars) and its size in pixels.
		supplies = { point = "BOTTOM", relPoint = "BOTTOM", x = -170, y = 300, size = 48 },
		-- Manners: Combat's one detected-action prompt. Every action is off until
		-- the player enables its own switch.
		moments = { health = 20, mana = 20, cardSize = 150, look = "same", alert = "pulse", alertSound = false, neonText = false,
			layout = "row", grow = "right", perLine = 0,
			-- Move the cards: the grid drawn and the snap, only while the cards are moved.
			moveGrid = true, moveSnap = true },
	},
}
ns.defaults = defaults
-- The emotes a favour can be answered with: tokens the client's emote call takes,
-- each a friendly gesture to a stranger. Written as the slash command, which stays
-- English (Options/Say.lua). A set beside the list, for the repair and the call.
-- The first eight since 1.11.3; the rest since 1.11.15, asked for on CurseForge.
-- Every one a token of each client's own emote list (Blizzard_ChatFrameBase,
-- ChatEmoteConstants.lua on the live, forever, classic, classic_anniversary and
-- classic_era branches), and every one friendly.
-- /moo since 1.11.39, asked for on CurseForge by a tauren (issue 35); a token on
-- every client's list, any race may use it.
ns.THANK_EMOTES = { "THANK", "CHEER", "BOW", "CLAP", "SALUTE", "WAVE", "NOD", "SMILE",
	"APPLAUD", "BLUSH", "CURTSEY", "FLEX", "GREET", "GRIN", "HAIL", "HAPPY", "HIGHFIVE", "HUG",
	"KISS", "KNEEL", "LOVE", "PRAISE", "PROUD", "WELCOME",
	"MOO" }
ns.THANK_EMOTE_SET = {}
for _, token in ipairs(ns.THANK_EMOTES) do ns.THANK_EMOTE_SET[token] = true end
-- Every family of every class Automatic, so a profile shared by a mage and a
-- priest holds both, and no family's default is missing for the repair, the
-- reset or a settings string. Buffs.lua loads first.
for _, families in pairs(ns.OWN_BUFFS or {}) do
	for _, family in ipairs(families) do defaults.profile.ownBuffs.pick[family.key] = "auto" end
end
-- Well Fed is off until a player turns it on: it reads every food in the bags, and
-- a reminder to eat nobody asked for would be the first thing to switch off.
-- Well-Rested too, the sleeping bag's (Buffs.lua, bagged).
for _, families in pairs(ns.OWN_BUFFS or {}) do
	for _, family in ipairs(families) do
		if family.food then defaults.profile.ownBuffs.pick[family.key] = "off" end
		if family.rest then defaults.profile.ownBuffs.pick[family.key] = "off" end
		-- And the companion pet (Buffs.lua, pet), which nobody is owed.
		if family.pet then defaults.profile.ownBuffs.pick[family.key] = "off" end
		-- Flasks, elixirs and scrolls the same (Buffs.lua, consumable).
		if family.consumable then defaults.profile.ownBuffs.pick[family.key] = "off" end
		-- And a spell few keep up, asked for by those who do (Buffs.lua, optIn).
		if family.optIn then defaults.profile.ownBuffs.pick[family.key] = "off" end
		-- Since 1.12, Manners back to its essentials: the extras on yourself are
		-- off until ticked. A weapon's poison, stone, oil or fishing lure
		-- (Buffs.lua, enhance), Forever's mage scrolls (isScroll: the Familiar
		-- and the Weapon imbue), tracking, and Make a healthstone.
		if family.enhance or family.isScroll or family.tracking or family.key == "makehealthstone" then
			defaults.profile.ownBuffs.pick[family.key] = "off"
		end
		-- Except what the owner asked to have on (Buffs.lua, onByDefault:
		-- Forever's Magical Awareness, offered only while its item is in the bags).
		if family.onByDefault then defaults.profile.ownBuffs.pick[family.key] = "auto" end
	end
end
for _, families in pairs(ns.OWN_BUFFS or {}) do
	for _, family in ipairs(families) do
		if ns.OwnLeaveable(family) then
			for _, spell in ipairs(family.spells) do defaults.profile.ownBuffs.leave[spell.key] = false end
		end
	end
end

-- Whether the prompt's first line says anything at all; shared by the repair at
-- load and the box's setter so they agree on what an empty line is.
function ns.UsableFormat(text)
	return type(text) == "string" and text:find("%S") ~= nil
end

---------------------------------------------------------------------------
-- capability probe
---------------------------------------------------------------------------

local caps = { buffs = {} }
ns.caps = caps

local playerClass
-- For the files after this one, read at call time: each probe sets it again.
function ns.PlayerClass() return playerClass end

-- nil when this client does not have the id. Both generations are tried.
local function SpellNameFor(id)
	return safecall(C_Spell and C_Spell.GetSpellName, id)
		or safecall(_G.GetSpellInfo, id)
end
ns.SpellNameFor = SpellNameFor

-- Whether UnitName's second return is a surname here rather than a realm. Reads
-- ns.Flavour, settled at load, because callers can run before the first probe;
-- caps.unitNameIsSurname is set from this so the two cannot disagree.
local function SurnameClient()
	return (ns.Flavour and ns.Flavour.flavour) == "camelot"
end

-- The probe's helpers, in a block of their own for the main chunk's 200 locals.
do
	-- Whether you know spell `id`. The client's own calls first: Forever
	-- 1.60.1 keeps IsSpellKnown and IsPlayerSpell only as shims, in
	-- Blizzard_DeprecatedSpellBook, behind the loadDeprecationFallbacks
	-- setting; with that off both are gone and every class read as knowing
	-- nothing. These are the two calls the shims make. Only the probe asks,
	-- never a busy path.
	local function SpellKnown(id)
		local book = C_SpellBook
		if type(book) == "table" then
			local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
			if safecall(book.IsSpellInSpellBook, id, bank, false) == true
				or safecall(book.IsSpellKnown, id, bank) == true then
				return true
			end
		end
		return safecall(_G.IsSpellKnown, id) == true or safecall(_G.IsPlayerSpell, id) == true
	end
	-- For Courtesy.lua's spells, which are no buff's and are asked on a request alone.
	-- Resurrect.lua asks the same of its spells, with each probe.
	-- For Cures.lua, which probes its own spells when first asked after a probe.
	ns.SpellKnown = SpellKnown

	-- Whether the client declares an aura secret: true, false, or nil when it
	-- will not say.
	local function AuraSecrecy(id)
		local secret
		if C_Secrets and type(C_Secrets.ShouldSpellAuraBeSecret) == "function" then
			secret = safecall(C_Secrets.ShouldSpellAuraBeSecret, id)
		end
		if secret == nil and C_Secrets and type(C_Secrets.GetSpellAuraSecrecy) == "function" then
			local level = safecall(C_Secrets.GetSpellAuraSecrecy, id)
			if level ~= nil and Enum and Enum.SecrecyLevel then
				secret = (level ~= Enum.SecrecyLevel.NeverSecret)
			end
		end
		return secret
	end

	local function ProbeBuff(buff)
		local info = { key = buff.key, buff = buff }

		for _, id in ipairs(buff.ranks) do
			if SpellKnown(id) then
				info.known = true
				info.topRank = info.topRank or id
				-- Which ranks you know, for the rank a macro names for somebody
				-- low (LandingRank): a priest who skipped Fortitude's fourth at
				-- the trainer has none to cast (GitHub issue 42). And the
				-- client's words for each ("Rank 3", "Rang 3"), which it may
				-- not have loaded yet (C_Spell.GetSpellSubtext "may be empty if
				-- spell's data isn't loaded yet"): asked for now, at the probe,
				-- so they are there by the first offer.
				if #buff.ranks > 1 then
					info.ranksKnown = info.ranksKnown or {}
					info.ranksKnown[id] = true
					safecall(C_Spell and C_Spell.RequestLoadSpellData, id)
				end
				-- For your own buffs, every name a rank you know goes by: the
				-- reading on yourself matches by them too (ReadOwnFamily), so
				-- a rank missing from the table cannot read as never up.
				if buff.own then
					local name = SpellNameFor(id)
					if name then
						info.names = info.names or {}
						info.names[name] = true
					end
				end
			end
		end
		for _, id in ipairs(buff.group or {}) do
			if SpellKnown(id) then
				info.knownGroup = true
			end
		end
		-- The one-cast-for-the-party version: the best rank known, since the
		-- macro casts by name and the game picks that one, and so its reagent.
		for _, rank in ipairs(buff.groupCast or {}) do
			if SpellKnown(rank.id) then
				info.groupRank, info.groupReagent = rank.id, rank.reagent
				info.groupName = SpellNameFor(rank.id)
				info.groupIcon = safecall(C_Spell and C_Spell.GetSpellTexture, rank.id)
				break
			end
		end
		-- A service cast by a pet (the imp's Fire Shield): the summon in the
		-- player's book enables the optional spell; the pet book is checked on
		-- the walk before it is offered.
		if buff.pet then
			info.known = SpellKnown(buff.pet) or nil
			info.topRank, info.ranksKnown = nil, nil
		end

		-- The macro casts by name and the game picks the best rank of it, so the name
		-- is the best rank's you know: a spell line can change its name on the way up
		-- (Frost Armor is Ice Armor from 30), and "/cast Frost Armor" would cast rank
		-- 3 forever. With nothing known, the top rank's.
		local named = info.topRank or buff.ranks[1]
		info.name = SpellNameFor(named)
		info.icon = safecall(C_Spell and C_Spell.GetSpellTexture, named)

		-- Ids this client has never heard of. A wrong id has no symptom but silence,
		-- so every one, aura ids included (a dead group id breaks the "already has
		-- it" check), is named in /manners debug and on Diagnostics. A line, not a
		-- popup: a client still loading spell data answers nil for everything (the
		-- probe re-runs on SPELLS_CHANGED).
		info.unresolved = {}
		for _, id in ipairs(buff.auraIds) do
			if not SpellNameFor(id) then
				info.unresolved[#info.unresolved + 1] = id
			end
		end
		-- The blockers' too (Buffs.lua): a scroll's id this client lacks would
		-- hold nothing off, and say nothing.
		for _, id in ipairs(buff.blockerIds or {}) do
			if not SpellNameFor(id) then
				info.unresolved[#info.unresolved + 1] = id
			end
		end

		-- Secrecy is decided per spell. Long-duration class buffs are the most
		-- likely to stay readable, which is what the "who is missing it" feature
		-- rests on, so record every id rather than sampling one.
		info.secrecy = {}
		local readable, declared = 0, 0
		for _, id in ipairs(buff.auraIds) do
			local secret = AuraSecrecy(id)
			info.secrecy[id] = secret
			if secret == false then readable = readable + 1 end
			if secret == true then declared = declared + 1 end
		end
		-- The blockers' (Buffs.lua), recorded and not counted: what a scroll
		-- reads as says nothing of whether the buff itself can be read.
		for _, id in ipairs(buff.blockerIds or {}) do
			info.secrecy[id] = AuraSecrecy(id)
		end
		info.readable = caps.getUnitAuraBySpellID and readable > 0
		-- Unreadable only because the probe was made while the client withheld
		-- (caps.probedInFight) and so declared its ids secret: the client reads
		-- them again once it stops, and until the next probe UnitHasBuff still
		-- keeps the account of what it refused (withheld, what was last read
		-- worn). Not so for a buff that can never be read.
		info.probeHidden = caps.probedInFight == true and caps.getUnitAuraBySpellID == true and declared > 0

		return info
	end

	-- A hand by the client's own word for it ("Main Hand", "Off Hand").
	function ns.HandName(slot)
		if slot == 17 then return _G.INVTYPE_WEAPONOFFHAND or "Off Hand" end
		return _G.INVTYPE_WEAPONMAINHAND or "Main Hand"
	end

	-- A scroll (Buffs.lua, the mage's scrolls): its name is the one the client
	-- gives the spell its use casts, already in the player's language, or the
	-- item's where nameFromItem says the spell's is another scroll's; its icon
	-- is the item's. Never `known`: whether there is one to use is the bags'
	-- answer, asked when it is needed (ScrollReady).
	--
	-- A weapon enhancement (Buffs.lua, a poison, stone, oil or lure) is named by
	-- its item as well, since the spell its use casts is "Crippling Poison" to
	-- two ranks and "Wound Poison" to three, and the hand it is for follows the
	-- name, so the prompt says which weapon is meant. Until the client has
	-- loaded the item, the spell's name stands in.
	local function ProbeScroll(spell)
		local info = { key = spell.key, buff = spell, topRank = spell.ranks[1], unresolved = {}, secrecy = {} }
		local items = C_Item
		local itemName = safecall(items and items.GetItemNameByID, spell.item)
		if type(itemName) ~= "string" or itemName == "" then itemName = nil end
		local enhance = spell.family and spell.family.enhance
		if enhance then info.hand = " (" .. ns.HandName(spell.family.slot) .. ")" end
		if enhance and not spell.nameFromItem then
			local called = itemName or SpellNameFor(spell.ranks[1])
			info.name = called and (called .. info.hand) or nil
			if not itemName then
				info.itemPending = spell.item
				local load = items and items.RequestLoadItemDataByID
				safecall(load, spell.item)
			end
		elseif spell.nameFromItem then
			-- Never the spell's, which is another scroll's: the client knows an
			-- item's name only once it has loaded it, and a mage who has never
			-- carried one has not. Its own name stands in, the item is asked
			-- for, and BuffName takes the item's once the client has it.
			info.name = itemName or spell.nameFromItem
			if not itemName then
				info.itemPending = spell.item
				safecall(items and items.RequestLoadItemDataByID, spell.item)
			end
		else
			info.name = SpellNameFor(spell.ranks[1]) or itemName
		end
		info.icon = safecall(items and items.GetItemIconByID, spell.item)
		if info.icon == nil and items and type(items.GetItemInfoInstant) == "function" then
			info.icon = plain((select(5, items.GetItemInfoInstant(spell.item))))
		end
		return info
	end

	-- The item's name for a scroll the probe had to name without it, once the
	-- client has loaded the item (BuffName asks, only while it has not).
	function ns.ResolveItemName(info)
		local name = safecall(C_Item and C_Item.GetItemNameByID, info.itemPending)
		if type(name) == "string" and name ~= "" then info.name, info.itemPending = name .. (info.hand or ""), nil end
	end

	-- A weapon enhancement's probe, made when it is first asked for rather than
	-- with every spell at login: every class has dozens of them, and only those
	-- in the bags are ever named or shown (ns.BuffInfo).
	function ns.ProbeOwnItem(spell)
		local info = ProbeScroll(spell)
		if caps.own then caps.own[spell.key] = info end
		return info
	end

	-- Does this client still hand addons the combat log? Where it is gone,
	-- registration throws, so one pcall'd RegisterEvent answers it, on a frame of
	-- our own made once (Ace's registry would keep the subscription).
	local probeFrame
	local function ProbeCombatLog()
		if type(_G.CreateFrame) ~= "function" then return nil end
		if not probeFrame then
			local made, frame = pcall(_G.CreateFrame, "Frame")
			if not made then return nil end
			probeFrame = frame
		end
		if type(probeFrame) ~= "table" or type(probeFrame.RegisterEvent) ~= "function" then
			return nil
		end

		local ok = pcall(probeFrame.RegisterEvent, probeFrame, "COMBAT_LOG_EVENT_UNFILTERED")
		if ok then
			pcall(probeFrame.UnregisterEvent, probeFrame, "COMBAT_LOG_EVENT_UNFILTERED")
		end
		return ok
	end

	function ns.ProbeCapabilities()
		wipe(caps)
		caps.buffs = {}

		-- What measures nearness depends on the spellbook, bags and libraries, and
		-- this runs whenever those may have changed (SPELLS_CHANGED).
		ns.ForgetProximity()
		-- What was read under the last probe (ns.ForgetAuraCache).
		if ns.ForgetAuraCache then ns.ForgetAuraCache() end
		-- Which way your talents lean (Best, Automatic's pick of an item).
		if ns.ForgetLean then ns.ForgetLean() end
		if ns.ForgetCastTimes then ns.ForgetCastTimes() end

		playerClass = plain(select(2, UnitClass("player")))
		caps.class = playerClass

		caps.getUnitAuraBySpellID = type(C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID) == "function"
		caps.hasSecrets = type(C_Secrets) == "table"
		caps.namePlates = type(C_NamePlate and C_NamePlate.GetNamePlates) == "function"

		if C_Secrets and type(C_Secrets.ShouldAurasBeSecret) == "function" then
			caps.aurasSecretNow = safecall(C_Secrets.ShouldAurasBeSecret)
		end
		-- Made while the client withholds (SPELLS_CHANGED can fire in a fight),
		-- the probe may take a buff readable out of a fight for a secret one,
		-- and every reading of it is then refused before it is asked, until the
		-- next probe: PLAYER_REGEN_ENABLED probes again.
		caps.probedInFight = InCombatLockdown() == true or caps.aurasSecretNow == true

		---------------------------------------------------------------------
		-- what this client is, and what follows from that
		---------------------------------------------------------------------

		-- Flavour.lua decided all of this at load; copied so one table answers
		-- "what am I allowed to do here" for /manners debug and the saved probe.
		local flavour = ns.Flavour or {}
		caps.flavour = flavour.flavour
		caps.family = flavour.family
		caps.interface = flavour.interface
		caps.recognised = flavour.recognised == true

		-- Whether secrets are enforced right now. C_Secrets exists on clients
		-- where nothing is restricted, so caps.hasSecrets is not this answer.
		caps.secretRestrictions = safecall(C_Secrets and C_Secrets.HasSecretRestrictions)

		-- The combat log: the family answers it for a named client, and the probe
		-- only for one nobody here has seen. The probe can prove the log gone (a
		-- throw), never present. Never probed on a known modern client, where
		-- registering may raise ADDON_ACTION_FORBIDDEN, a popup with our name on it.
		if caps.recognised and caps.family == "modern" then
			caps.combatLogProbe = nil
		else
			caps.combatLogProbe = ProbeCombatLog()
		end
		if flavour.recognised then
			caps.combatLog = caps.family == "classic"
		else
			caps.combatLog = caps.combatLogProbe == true
		end

		-- Whether the client parses macro conditionals like [@party1,help] at all.
		-- It says nothing about whether a name resolves inside one.
		caps.unitConditionals = type(_G.SecureCmdOptionParse) == "function"

		-- ASSUMPTION: whether /cast [@Name] can replace /target, cast, target back.
		-- No API answers it, and [@Name] resolves only for group members, so
		-- Camelot keeps the /target route, the only one verified in game. Only
		-- reported, by /manners debug and the probe kept in SavedVariables
		-- (ns.WriteProbe): no prompt macro is built from it; the one macro that
		-- is, the fight's cure button (Prompt/CureFight.lua), is bare on a client
		-- where this is false.
		caps.conditionalTargeting = flavour.flavour ~= "camelot"

		-- /targetexact matches the whole name where /target matches a prefix
		-- ("/target Mort" can find Mortimer). A client command, so probed.
		local secureCommands = _G.SecureCmdList
		caps.targetExact = (type(secureCommands) == "table"
				and type(secureCommands.TARGET_EXACT) == "function")
			or type(_G.SLASH_TARGET_EXACT1) == "string"

		-- UnitName's second return is a surname on Camelot (joined with a space)
		-- and a realm elsewhere (a dash, or dropped). Nothing in the value says
		-- which, so this is a flavour branch.
		caps.unitNameIsSurname = SurnameClient()

		caps.anyKnown = false
		caps.anyReadable = false
		caps.unresolvedBuffs = 0
		for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
			local info = ProbeBuff(buff)
			caps.buffs[buff.key] = info
			if info.known then caps.anyKnown = true end
			if info.readable then caps.anyReadable = true end
			if #info.unresolved > 0 then caps.unresolvedBuffs = caps.unresolvedBuffs + 1 end
		end

		caps.hasClassBuffs = ns.GetClassBuffs(playerClass) ~= nil

		-- The class's own buffs (Buffs.lua, VANILLA_OWN), probed the same way but kept
		-- apart: caps.buffs stays the list of what you can give. Known only by a rank
		-- the client says you know AND a name it can give that rank: the macro casts
		-- by that name. A scroll is never known here (ProbeScroll).
		caps.own = {}
		caps.anyOwnKnown = false
		for _, family in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
			-- A weapon enhancement is probed when first asked for (ProbeOwnItem).
			for _, spell in ipairs((family.enhance or family.bagged) and {} or family.spells) do
				local info = spell.item and ProbeScroll(spell) or ProbeBuff(spell)
				info.known = info.known == true and info.name ~= nil
				-- Known only with another spell known too, or only without it
				-- (Buffs.lua, needsSpell, notWithSpell: Forever's Demonic Pact parts
				-- Soul Link from Demonic Sacrifice). Asked here alone, so a talent
				-- learned mid-session counts at the next SPELLS_CHANGED.
				if info.known and ((spell.needsSpell and not SpellKnown(spell.needsSpell))
					or (spell.notWithSpell and SpellKnown(spell.notWithSpell))) then
					info.known = false
				end
				caps.own[spell.key] = info
				if info.known then caps.anyOwnKnown = true end
				-- A rank learned changes which mana gem counts (Buffs.lua, bestItem): the
				-- bags are read again, then only, never at every rebuild.
				if family.bestItem and ns.bestTop ~= info.topRank then
					ns.bestTop = info.topRank
					if ns.ForgetScrolls then ns.ForgetScrolls() end
				end
			end
		end

		return caps
	end
end

-- Whether this character has anything the prompt could cast, for somebody
-- else or itself: the one test for "is there a prompt at all", so a hunter
-- still has one for his aspects.
function ns.CanCastAnything()
	local myBuffs = ns.ModuleActive and ns.ModuleActive("mybuffs")
	-- A rogue or a warrior with a poison or a stone in the bags has something to
	-- put on a weapon, whatever he has learned (ns.OwnItemsHeld).
	if myBuffs and ns.OwnItemsHeld() then return true end
	-- A service is castable even when this class has no core buff to give:
	-- retail priests and warlocks still have a prompt for what they learned.
	if ns.Courtesy and ns.Courtesy.Active and ns.Courtesy.Active() then return true end
	-- A resurrection learned is something to cast (Resurrect.lua): a monk on retail has nothing else.
	-- Only with My group's dead on: off, it is as if there were none.
	if caps.res and ns.Resurrect and ns.Resurrect.Wanted() then return true end
	-- Nor with Ask people for a buff I'm missing on (Ask.lua): for a class
	-- with nothing to give, asking is what the prompt does for other people.
	if ns.AskWanted and ns.AskWanted() then return true end
	-- Or a cure, with one of its switches on (Cures.lua).
	if ns.CuresWanted and ns.CuresWanted() then return true end
	-- Or a thank-you waiting for a press (ThankPress.lua, Ask me before thanking).
	if ns.ThankPending and ns.ThankPending() then return true end
	-- Or a hunter's pet to care for (HunterPet.lua).
	if ns.Beast and ns.Beast.Live() then return true end
	return caps.anyKnown == true or (myBuffs and caps.anyOwnKnown == true)
end

-- A class with nothing for anybody else and something of its own learned: a
-- hunter with an aspect, a shaman with Lightning Shield, a rogue with poisons
-- or a stone in the bags. Everything about other people is left off the
-- options page for it, and "Myself" is shown.
function ns.OwnBuffsOnly()
	local myBuffs = ns.ModuleActive and ns.ModuleActive("mybuffs")
	return myBuffs and not caps.hasClassBuffs and (caps.anyOwnKnown == true or ns.OwnItemsHeld())
end

-- Whether every buff this class has for others is learned from a talent, a
-- rune or a specialization (Buffs.lua, `talent`): a shaman's Earth Shield, a
-- retail paladin's Beacon of Light. One who has learned none may never learn
-- one, where a warlock before Unending Breath will (Commands.lua, Welcome).
function ns.OnlyTalentBuffs()
	local buffs = ns.GetClassBuffs(playerClass)
	if not buffs or #buffs == 0 then return false end
	for _, buff in ipairs(buffs) do
		if not buff.talent then return false end
	end
	return true
end

-- Your own buffs' answers sit apart (caps.own); every key is unique across
-- both tables (Buffs.lua), so one lookup serves the name, icon and macro of
-- either kind.
function ns.BuffInfo(buff)
	if not buff then return nil end
	-- A courtesy's entry (Courtesy.lua) carries its own answers: it is no buff of the sets.
	if buff.courtesy then return buff.info end
	-- A resurrection (Resurrect.lua) carries its own answer: it is no buff of the class's set.
	if buff.res then return buff.info end
	-- Another class's buff you can ask for (Ask.lua) brings its own answers.
	if buff.askInfo then return buff.askInfo end
	-- A thank-you waiting for a press (ThankPress.lua): the buff they gave you.
	if buff.thankInfo then return buff.thankInfo end
	-- Care for a hunter's pet, or a moment with it (HunterPet.lua).
	if buff.beastInfo then return buff.beastInfo end
	-- A cure is no buff of the set, and answers for itself (Cures.lua).
	if buff.cure then return ns.CureInfo(buff) end
	if buff.own then
		local info = caps.own and caps.own[buff.key]
		-- A weapon enhancement is probed when first asked for (ProbeOwnItem).
		if not info and caps.own and buff.item and buff.family and (buff.family.enhance or buff.family.bagged) then
			info = ns.ProbeOwnItem(buff)
		end
		return info
	end
	return caps.buffs[buff.key]
end

function ns.BuffName(buff)
	local info = ns.BuffInfo(buff)
	-- A scroll named before the client had loaded its item (ProbeScroll).
	if info and info.itemPending then ns.ResolveItemName(info) end
	return (info and info.name) or buff and buff.key or "?"
end

function ns.IsBuffKnown(buff)
	local info = ns.BuffInfo(buff)
	return info and info.known == true
end

---------------------------------------------------------------------------
-- which buff for which person
---------------------------------------------------------------------------

-- Whether a buff that is off until it is switched on (Buffs.lua, optIn: Detect
-- Invisibility for your group) is still off: its key not in db.buff.optIn, the
-- sparse set of those switched on. Every other buff is on until its key is in
-- db.buff.skip, which each reader asks beside this. `b` is the profile's buff
-- section; with none, such a buff is off. One table read, so the walk asks it of
-- every buff on every scan.
function ns.OptedOut(buff, b)
	if not buff.optIn then return false end
	local on = type(b) == "table" and b.optIn
	return not (type(on) == "table" and on[buff.key] == true)
end

-- Whether a buff Manners holds to your group by choice (Buffs.lua, membersOnly:
-- Detect Invisibility) goes to passers-by as well, because the player ticked
-- "to passers-by too" under it (db.buff.detectPassers, off). Never true of a
-- buff the game itself keeps to the group (groupOnly, partyOnly), which carry
-- no membersOnly. One table read, and only for such a buff.
function ns.PassersToo(buff)
	if not buff.membersOnly then return false end
	local db = addon.db and addon.db.profile
	local b = db and db.buff
	return type(b) == "table" and b.detectPassers == true
end

-- Whether one of your buffs for others is switched off on Who to buff, either
-- way (the skip set, or an optIn buff not switched on): for the options page.
function ns.BuffOff(buff, b)
	local skip = type(b) == "table" and b.skip
	return (type(skip) == "table" and skip[buff.key] == true) or ns.OptedOut(buff, b)
end

-- The spell Automatic would name: reached only in Automatic (ResolveBuff answers
-- pins), so neverAuto is skipped outright. Honours the per-spell switches like
-- CastableBuffs, so the login line and previews never name a switched-off spell.
local function FirstKnownBuff()
	local db = addon.db and addon.db.profile
	local skip = db and db.buff and db.buff.skip
	for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
		if ns.IsBuffKnown(buff) and not buff.neverAuto
			and not (skip and skip[buff.key]) and not ns.OptedOut(buff, db and db.buff) then
			return buff
		end
	end
end

---------------------------------------------------------------------------
-- the buff order
--
-- A class's buffs tried in an order of the player's own (Who to buff, Buff
-- order), saved per class: db.buff.order[CLASS] = { key, key, ... }. Absent is
-- Automatic, the list as the buff set gives it with Blessing of Kings ahead of
-- it while db.buff.kingsFirst is on; one that is there wins over that switch,
-- whose meaning the order is then. It is only ever the order the walk tries the
-- buffs in (CastableBuffs): who is covered, and by what, is decided by
-- PickBuffFor as ever, and reads the whole list before it offers anything.
---------------------------------------------------------------------------

-- In a block of its own for the main chunk's 200 locals.
do
	-- The list the walk reads, made for one order and kept until the order, the
	-- class or its buff list differs: compared key by key on every call (a
	-- handful of strings, no allocation), so an order edited in place, switched
	-- with the profile or put back by the page's reset is read at the next scan
	-- with nothing to tell this function.
	local cache = { class = false, base = false, count = 0, keys = {}, list = {} }

	-- `base` (the class's buffs in the buff set's order) in `order`'s order: the
	-- keys this client has, once each, then the ones the order lacks in the
	-- set's order. A key this client lacks is skipped, not removed.
	local function Ordered(class, base, order)
		local count = #order
		local fresh = cache.class == class and cache.base == base and cache.count == count
		if fresh then
			local keys = cache.keys
			for i = 1, count do
				if keys[i] ~= order[i] then
					fresh = false
					break
				end
			end
		end
		if fresh then return cache.list end

		local byKey, list, seen = {}, {}, {}
		for _, buff in ipairs(base) do byKey[buff.key] = buff end
		for i = 1, count do
			local key = order[i]
			local buff = type(key) == "string" and byKey[key]
			if buff and not seen[key] then
				seen[key] = true
				list[#list + 1] = buff
			end
		end
		for _, buff in ipairs(base) do
			if not seen[buff.key] then list[#list + 1] = buff end
		end
		cache.class, cache.base, cache.count, cache.list = class, base, count, list
		local keys = cache.keys
		for i = 1, count do keys[i] = order[i] end
		for i = count + 1, #keys do keys[i] = nil end
		return list
	end

	-- The class's buffs the way Automatic walks them: the set's order, the
	-- strongest first when asked. A new table, for the options page and the repair.
	local function Automatic(class, kingsFirst)
		local list, out = ns.GetClassBuffs(class) or {}, {}
		if kingsFirst then
			for _, buff in ipairs(list) do
				if buff.strongest then out[#out + 1] = buff end
			end
		end
		for _, buff in ipairs(list) do
			if not (kingsFirst and buff.strongest) then out[#out + 1] = buff end
		end
		return out
	end

	-- The saved order of this character's class, or nil for Automatic.
	function ns.BuffOrder()
		local db = addon.db and addon.db.profile
		local all = db and db.buff and db.buff.order
		local order = type(all) == "table" and all[playerClass] or nil
		if type(order) == "table" and order[1] ~= nil then return order end
		return nil
	end

	-- Whether the player has set an order for this class: what turns the
	-- Kings-first switch off the page and puts "Back to Automatic" on it.
	function ns.HasBuffOrder()
		return ns.BuffOrder() ~= nil
	end

	-- This class's buffs in the order the walk tries them -- every one of them,
	-- learned or not, switched on or off -- and whether that order is the
	-- player's own. Not a copy: read it, never write it. Called on every scan,
	-- so nothing is made unless the order has just changed.
	function ns.WalkBuffs()
		local base = ns.GetClassBuffs(playerClass) or {}
		local order = ns.BuffOrder()
		if order then return Ordered(playerClass, base, order), true end
		return base, false
	end

	-- What the options page lists: the walk's order as a new table, whoever's
	-- order it is (Automatic's with Kings first while that switch is on).
	function ns.BuffWalkOrder()
		local db = addon.db and addon.db.profile
		local list, custom = ns.WalkBuffs()
		if not custom then return Automatic(playerClass, db ~= nil and db.buff.kingsFirst == true) end
		local out = {}
		for i, buff in ipairs(list) do out[i] = buff end
		return out
	end

	-- One class's saved order made sound, or nil when nothing of it is left to
	-- keep: a key that is not a string or that no client has for this class goes,
	-- and a key twice is kept once. A key this client lacks stays (a profile is
	-- shared by every client the account plays), and the buffs this client has
	-- that the order lacks follow, in Automatic's order.
	function ns.RepairedBuffOrder(class, keys, kingsFirst)
		local known = ns.BUFF_KEY_ANY_CLIENT and ns.BUFF_KEY_ANY_CLIENT[class]
		if not (known and type(keys) == "table") then return nil end
		local out, seen = {}, {}
		for _, key in ipairs(keys) do
			if type(key) == "string" and known[key] and not seen[key] then
				seen[key] = true
				out[#out + 1] = key
			end
		end
		if #out == 0 then return nil end
		for _, buff in ipairs(Automatic(class, kingsFirst)) do
			if not seen[buff.key] then out[#out + 1] = buff.key end
		end
		return out
	end

	-- One step of `key` up the order (step -1) or down it (step 1), among the
	-- buffs this client has: the first cannot go up nor the last down, and then
	-- nothing changes (false). An order that comes out as Automatic's is not
	-- kept, so Back to Automatic goes with it and the switch comes back.
	function ns.MoveBuff(key, step)
		local db = addon.db and addon.db.profile
		local base = ns.GetClassBuffs(playerClass)
		if not (db and base) then return false end
		local kingsFirst = db.buff.kingsFirst == true
		local auto = {}
		for i, buff in ipairs(Automatic(playerClass, kingsFirst)) do auto[i] = buff.key end
		local saved = ns.BuffOrder()
		local keys = saved and ns.RepairedBuffOrder(playerClass, saved, kingsFirst) or nil
		if not keys then keys = { unpack(auto) } end

		-- Where each of this client's buffs sits in the saved list, in its order.
		local has, here = {}, {}
		for _, buff in ipairs(base) do has[buff.key] = true end
		for i, k in ipairs(keys) do
			if has[k] then here[#here + 1] = i end
		end
		local rank
		for r, i in ipairs(here) do
			if keys[i] == key then rank = r end
		end
		local to = rank and here[rank + step]
		if not to then return false end
		keys[here[rank]], keys[to] = keys[to], keys[here[rank]]

		if type(db.buff.order) ~= "table" then db.buff.order = {} end
		local same = #keys == #auto
		for i = 1, same and #keys or 0 do
			if keys[i] ~= auto[i] then same = false end
		end
		db.buff.order[playerClass] = (not same) and keys or nil
		return true
	end

	-- Back to Automatic: the order of this class goes. False when there was none.
	function ns.ClearBuffOrder()
		local db = addon.db and addon.db.profile
		if not (db and ns.BuffOrder()) then return false end
		db.buff.order[playerClass] = nil
		return true
	end
end

-- Pet-cast buffs are registered only by an optional service. Their spellbook
-- is asked once and invalidated when the pet changes.
do
	local petKnows = {}
	local function PetSpellKnown(id)
		local book = C_SpellBook
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
		if type(book) == "table" and bank ~= nil then
			if safecall(book.IsSpellKnown, id, bank) == true
				or safecall(book.IsSpellInSpellBook, id, bank, false) == true then
				return true
			end
		end
		return safecall(_G.IsSpellKnown, id, true) == true
	end
	function ns.PetCasts(buff)
		if not (buff and buff.pet) then return false end
		local answer = petKnows[buff.key]
		if answer ~= nil then return answer end
		answer = false
		if plain(UnitExists and UnitExists("pet")) == true
			and not (UnitIsDead and plain(UnitIsDead("pet")) == true) then
			for _, id in ipairs(buff.ranks or {}) do
				if PetSpellKnown(id) then answer = true break end
			end
		end
		petKnows[buff.key] = answer
		return answer
	end
	function ns.ForgetPetBuffs()
		wipe(petKnows)
	end
	-- Kept under the old public-in-tests name for diagnostics and older
	-- reports; the scoped module invalidates it through ForgetPetBuffs.
	ns.ForgetPetSpells = ns.ForgetPetBuffs
	function ns.PetReady(list)
		local out
		for i, buff in ipairs(list) do
			if buff.pet and not ns.PetCasts(buff) then
				if not out then
					out = {}
					for j = 1, i - 1 do out[j] = list[j] end
				end
			elseif out then
				out[#out + 1] = buff
			end
		end
		return out or list
	end
end

-- Everything of this class the player can actually cast, in list order (the
-- player's own, when one is set: ns.WalkBuffs), once per scan. A neverAuto buff
-- (Unending Breath) and a switched-off one are left out unless pinned: a pin is
-- a deliberate ask, and the options page hides the switches while a spell is
-- pinned.
function ns.CastableBuffs()
	local db = addon.db and addon.db.profile
	local pinned = db and db.buff.choice
	-- "Blessing of Kings first" (Buffs.lua, `strongest`): the strongest buff at
	-- the head of the list, the rest behind it in their own order, so that what
	-- the walk falls back to for somebody Kings does nothing for is what it would
	-- have picked without the switch. Nothing else about the walk changes, which
	-- is what keeps it stable: PickBuffFor's exclusive branch reads the whole list
	-- before it offers anything, so somebody wearing any blessing of yours is
	-- covered however the list is ordered -- never walked onto Kings, and Kings of
	-- yours never walked onto Might or Wisdom -- and somebody wearing Kings from
	-- another paladin is read as theirs and walked on to the next. Kings goes to
	-- somebody wearing none of yours, and nobody flips between the two.
	local strongestFirst = db ~= nil and db.buff.kingsFirst == true
	-- An order of the player's own is the walk as it stands, Kings wherever it
	-- put it: it is what that switch means once there is one.
	local walk, custom = ns.WalkBuffs()
	if custom then strongestFirst = false end
	local out = {}
	for _, buff in ipairs(walk) do
		if ns.IsBuffKnown(buff)
			and (pinned == buff.key or not (db and db.buff.skip and db.buff.skip[buff.key]))
			and (pinned == buff.key or not ns.OptedOut(buff, db and db.buff))
			and (not buff.neverAuto or pinned == buff.key) then
			if strongestFirst and buff.strongest then
				table.insert(out, 1, buff)
			else
				out[#out + 1] = buff
			end
		end
	end
	return ns.PetReady and ns.PetReady(out) or out
end

-- The buff of this class that "Blessing of Kings first" puts at the head of the
-- walk (Buffs.lua, `strongest`), learned or not, or nil for a class or a client
-- with none: a paladin's Kings on Classic Era, Burning Crusade and Forever, and
-- nothing on Mists, where it is first in the list already. The options page
-- shows the switch only where there is one.
function ns.StrongestBuff()
	for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
		if buff.strongest then return buff end
	end
	return nil
end

-- The neverAuto spells CastableBuffs leaves out, learned and switched on, or
-- nil for none: what a request in chat may still name (Requests.lua,
-- AskedFor). Automatic never walks on to Source of Magic ("Limit 1"), but
-- whoever asks for it by name has asked for it. None under a pin, which is
-- all there is then. No class's buff for others is neverAuto on Forever or
-- Classic Era.
function ns.AskOnlyBuffs()
	local db = addon.db and addon.db.profile
	if not db or ns.PinnedBuff() then return nil end
	local skip = db.buff and db.buff.skip
	local out
	for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
		if buff.neverAuto and ns.IsBuffKnown(buff) and not (skip and skip[buff.key]) then
			out = out or {}
			out[#out + 1] = buff
		end
	end
	return out
end

-- Whether everything this character could offer reaches only its party (a
-- warrior's Battle Shout), so "passers-by" means nothing for them. From the
-- switches and pin rather than listed by class, and shared so the options
-- page, the greeting and the favour line agree. `castable` is CastableBuffs'
-- answer when the caller already has it.
function ns.OnlyReachesGroup(castable)
	castable = castable or ns.CastableBuffs()
	if #castable == 0 then return false end
	for _, buff in ipairs(castable) do
		-- A buff for one target at a time goes to your group alone (Buffs.lua,
		-- oneTarget), as Salvation does, and so does one held to it by choice
		-- (membersOnly: Detect Invisibility), unless the player sent that one to
		-- passers-by too (ns.PassersToo).
		if ns.PassersToo(buff) then return false end
		if not (buff.partyOnly or buff.groupOnly or buff.oneTarget or buff.membersOnly) then return false end
	end
	return true
end

-- Whether a spell is on a cooldown of its own, longer than the global one
-- (Fear Ward's thirty seconds or more; a ward whose last cast broke early):
-- the press would be refused as not ready. Read for the one spell asked about,
-- through C_Spell, or the old global where a client has no C_Spell reading;
-- every value plain, so a secret or a missing reading says "not cooling".
function ns.CoolingDown(id)
	if not id then return false end
	local start, duration
	local get = C_Spell and C_Spell.GetSpellCooldown
	if type(get) == "function" then
		local cd = safecall(get, id)
		if type(cd) == "table" then
			start, duration = plain(cd.startTime), plain(cd.duration)
		end
	else
		start, duration = safecall(_G.GetSpellCooldown, id)
		start, duration = plain(start), plain(duration)
	end
	return type(start) == "number" and type(duration) == "number" and duration > 3
		and start + duration > GetTime()
end

-- Whether everything this character could offer goes to one person at a time
-- (Buffs.lua, oneTarget: Earth Shield, Beacon of Light), so the greeting says
-- who that is and not that anybody in the group missing it is offered it.
function ns.OnlyOneTarget(castable)
	castable = castable or ns.CastableBuffs()
	if #castable == 0 then return false end
	for _, buff in ipairs(castable) do
		if not buff.oneTarget then return false end
	end
	return true
end

-- The sentence that says who a buff for one target at a time goes to, with
-- a %s for its name: Fear Ward's has its cooldown in it, Symbiosis's names
-- the other classes, any other the tank.
function ns.OneTargetLine(buff)
	if buff.cooldown then
		return L["%s goes to one tank of your group at a time (the tank role, or main tank in a raid), only while none of yours is on anybody in it, and never while it cools down."]
	elseif buff.notOwnClass then
		return L["Only one person can have %s at a time, so it goes to one member of your group who is not of your class, and only while none of yours is on anybody in it."]
	end
	return L["Only one person can have %s at a time, so it goes to a tank of your group (the tank role, or main tank in a raid), and only while none of yours is on anybody in it."]
end

-- Whether "your group", in a sentence about what reaches only your group,
-- is your own subgroup in a raid: a vanilla shout's is (ns.PARTY_IS_SUBGROUP),
-- but Salvation (groupOnly) reaches anybody in the raid.
function ns.GroupMeansSubgroup(castable)
	if not ns.PARTY_IS_SUBGROUP then return false end
	for _, buff in ipairs(castable or ns.CastableBuffs()) do
		if buff.groupOnly and not buff.partyOnly then return false end
		if buff.membersOnly and not buff.partyOnly then return false end
		if buff.oneTarget then return false end
	end
	return true
end

-- Whether "Myself" may put a buff on the caster. A shout (selfCast) already
-- covers you, so alone it would nag a solo warrior every time it ran out;
-- notSelf is a spell the game will not put on you, neverSelf one nobody wants
-- on dry land (Buffs.lua: Unending Breath).
function ns.CastsOnSelf(buff)
	if buff == nil or buff.notSelf or buff.neverSelf then return false end
	if not buff.selfCast then return true end
	-- A shout is the one exception, and only when asked for (ownBuffs.shoutAlone,
	-- "Remind me of my shout when I'm alone") and only while you are in no
	-- group: in a party the group's own offer covers you, as it always did.
	local db = addon.db and addon.db.profile
	if not (db and db.ownBuffs and db.ownBuffs.shoutAlone == true) then return false end
	-- In a group too while the group's own offer covers nobody: the walk in
	-- hand queued the shout for no member (Queue.lua, BuildQueue writes
	-- ns.shoutUnreached for its own SelfEntry and takes it back). Nobody of
	-- the party within reach, or the one beside you wearing another warrior's,
	-- left yours down with nothing to say so.
	if ns.shoutUnreached == true then return true end
	return (plain(GetNumGroupMembers and GetNumGroupMembers()) or 0) == 0
end

-- Whether your class has a shout at all, learned or not: the options page shows
-- the switch above to a warrior and hides it from everybody else.
function ns.HasShout()
	for _, buff in ipairs((ns.BUFFS or {})[playerClass] or {}) do
		if buff.selfCast then return true end
	end
	return false
end

-- The buffs "A blessing for each class" may name: your class's buffs that
-- replace one another, known, not for one target at a time. Empty for a class
-- whose buffs stack, which has no such choice to make.
function ns.ClassBlessings()
	local out = {}
	if not (ns.EXCLUSIVE_BUFFS and ns.EXCLUSIVE_BUFFS[playerClass]) then return out end
	for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
		if not buff.oneTarget and not buff.selfCast and ns.IsBuffKnown(buff) then out[#out + 1] = buff end
	end
	return out
end

-- The buffs "Myself" can offer, out of CastableBuffs' answer (asked here when
-- the caller does not have it): shared by the scan and the options page, which
-- hides the switch from a class that has none.
function ns.SelfBuffs(castable)
	castable = castable or ns.CastableBuffs()
	local out = {}
	for _, buff in ipairs(castable) do
		if ns.CastsOnSelf(buff) then out[#out + 1] = buff end
	end
	return out
end

-- Whether "Myself" is on and has something behind it: one answer for every
-- sentence about who is still offered (the options page, the lines about
-- saving mana), so none leaves you out while the queue keeps you in.
function ns.OffersSelf()
	if not (ns.ModuleActive and ns.ModuleActive("mybuffs")) then return false end
	local db = addon.db and addon.db.profile
	return db ~= nil and db.sources.self == true
		and (#ns.SelfBuffs() > 0 or ns.OwnFamiliesOn() > 0)
end

-- Whether "Myself" has one of your class's own buffs to remind you of. That
-- alone keeps a prompt on a character with nothing for anybody else -- a
-- hunter, a warlock before Unending Breath -- so every line that would say
-- "nothing will be offered" asks this first.
function ns.OwnBuffsLive()
	if not (ns.ModuleActive and ns.ModuleActive("mybuffs")) then return false end
	local db = addon.db and addon.db.profile
	return db ~= nil and db.sources.self == true and ns.OwnFamiliesOn() > 0
end

-- The spell pinned for this character, or nil for Automatic (and for another
-- class's pin). Shared by the walk and the options page so they agree.
function ns.PinnedBuff()
	local db = addon.db and addon.db.profile
	local choice = db and db.buff and db.buff.choice
	if not choice or choice == "auto" then return nil end
	return ns.FindBuff(playerClass, choice)
end

-- A length of time the way a player reads one: "1h", "1h 30m", "5m", "4m 30s",
-- "30s". Seconds are dropped from an hour and more.
function ns.TimeText(seconds)
	local total = math.floor((tonumber(seconds) or 0) + 0.5)
	local hours, minutes, rest = math.floor(total / 3600), math.floor(total % 3600 / 60), total % 60
	if hours > 0 then
		local text = L["%dh"]:format(hours)
		if minutes > 0 then text = text .. " " .. L["%dm"]:format(minutes) end
		return text
	end
	if minutes > 0 then
		local text = L["%dm"]:format(minutes)
		if rest > 0 then text = text .. " " .. L["%ds"]:format(rest) end
		return text
	end
	return L["%ds"]:format(rest)
end

---------------------------------------------------------------------------
-- how early a top-up is offered
--
-- Not one number for every buff: ten minutes of Thorns and an hour of
-- Fortitude are not topped up at the same moment, and nor is the same buff in
-- a raid, where a fight and the drinking after it take minutes, and on a
-- stranger, who will be gone. The lead -- the time left at which a top-up is
-- offered -- is worked out from how long the buff lasts (Buffs.lua, "how long
-- each lasts"; the aura's own `duration` where the client says it):
--
--   lead = clamp(length x 10%, 15 s, 5 min), the five minutes growing by two
--          per hour past the first (7 min for two hours, 10 at the most)
--   then never above the player's ceiling (`refreshUnder`, "Top up at most this
--   long before it ends"), so a profile that said 3 minutes keeps 3 at most,
--   then by who it is for:
--     your group          as it is
--     a raid or a dungeon times `refreshRaid` (two), where you are in one
--     your own buffs      one and a half times (you are not in reach of the
--                         fix once the fight is on), and again the raid's
--     somebody not in your group   half a minute, never more
--   and never more than half of the buff's length, or a top-up would be due
--   the moment it was cast (a three-minute shout, a five-minute blessing).
-- A length nobody knows (no row, or a table of 0 on an aura that has a timer)
-- is the ceiling alone, as every buff was before.
--
-- Worked out per (kind, length) and kept: the memo is dropped when the ceiling
-- or the raid multiplier changes, which is the only time it could differ, so a
-- scan allocates nothing for it after the first of each length.
---------------------------------------------------------------------------
do
	local SHARE, FLOOR, CAP, CAP_PER_HOUR, CAP_MAX = 0.10, 15, 300, 120, 600
	local STRANGER, OWN_SHARE = 30, 1.5
	local STRANGER_KIND, GROUP_KIND, RAID_KIND, OWN_KIND, OWN_RAID_KIND = 1, 2, 3, 4, 5
	ns.LEAD_KINDS = { "stranger", "group", "raid", "own", "ownraid" }
	ns.LEAD_KIND = {}
	for index, name in ipairs(ns.LEAD_KINDS) do ns.LEAD_KIND[name] = index end
	local memo = { {}, {}, {}, {}, {} }
	local memoCeiling, memoRaid

	local function Compute(seconds, kind, ceiling, raid)
		local lead = ceiling
		if seconds then
			lead = seconds * SHARE
			local cap = CAP
			if seconds > 3600 then cap = math.min(CAP_MAX, CAP + CAP_PER_HOUR * (seconds - 3600) / 3600) end
			if lead > cap then lead = cap end
			if lead < FLOOR then lead = FLOOR end
			if lead > ceiling then lead = ceiling end
		end
		if kind == STRANGER_KIND then
			if lead > STRANGER then lead = STRANGER end
		else
			if kind == OWN_KIND or kind == OWN_RAID_KIND then lead = lead * OWN_SHARE end
			if kind == RAID_KIND or kind == OWN_RAID_KIND then lead = lead * raid end
		end
		if seconds and lead > seconds / 2 then lead = seconds / 2 end
		return lead
	end

	-- The lead in seconds for a buff `seconds` long (nil for unknown), of that
	-- kind (one of the five above), under a ceiling of `minutes`.
	function ns.TopUpLead(seconds, kind, minutes)
		local db = addon.db and addon.db.profile
		local f = db and db.filters
		local raid = f and f.refreshRaid
		if type(raid) ~= "number" or raid < 1 then raid = 2 end
		if type(minutes) ~= "number" or minutes < 1 then minutes = 5 end
		if memoCeiling ~= minutes or memoRaid ~= raid then
			for _, perKind in ipairs(memo) do wipe(perKind) end
			memoCeiling, memoRaid = minutes, raid
		end
		if type(seconds) ~= "number" or not (seconds >= 1) then
			seconds = nil
		else
			-- Whole seconds, so a length read as 1799.9 is not a memo entry of its own.
			seconds = math.floor(seconds + 0.5)
		end
		local perKind = memo[kind]
		local key = seconds or 0
		local lead = perKind[key]
		if not lead then
			lead = Compute(seconds, kind, minutes * 60, raid)
			perKind[key] = lead
		end
		return lead
	end

	-- Whether this scan is in a raid or a dungeon: the group's longer lead. At
	-- most one answer per moment (`now`: a scan is one moment), since every
	-- person with a top-up due would ask. A client that will not say is no.
	local raidAt, raidNow = nil, false
	local function Raidish(now)
		if now ~= nil and raidAt == now then return raidNow end
		local yes = plain(IsInRaid and IsInRaid()) == true
		if not yes and type(_G.IsInInstance) == "function" then
			-- Guarded as every other reader of it is: asked once a scan at most
			-- (your own top-ups are worked out on every one), and a client
			-- where it throws is not in one.
			local inside, kind = ns.safecall(_G.IsInInstance)
			inside, kind = plain(inside), plain(kind)
			yes = (inside == true or inside == 1) and (kind == "party" or kind == "raid")
		end
		raidAt, raidNow = now, yes
		return yes
	end

	-- "Remind me this long before mine run out" (filters.selfLead, minutes in halves;
	-- 0 is the moment worked out above): that moment exactly, for yours alone,
	-- earlier or later than the worked-out one and the same in a dungeon or a
	-- raid. Until 1.11.15 it could only move the moment earlier, and a player
	-- who wanted a minute's notice of a Fortitude was told fifteen before. Never
	-- more than half the buff's length, or a top-up would be due the moment it
	-- was cast.
	local function SelfEarlier(lead, seconds)
		local db = addon.db and addon.db.profile
		local minutes = db and db.filters and db.filters.selfLead
		if type(minutes) ~= "number" or not (minutes > 0) then return lead end
		local want = minutes * 60
		if seconds and seconds >= 1 and want > seconds / 2 then want = seconds / 2 end
		return want
	end

	-- For the diagnostics, which print the moment the queue works to.
	ns.SelfEarlier = SelfEarlier

	-- What "When they already have my buff" means for your own buffs and the ones you
	-- put on yourself: with "Top up my own buffs before they run out" on, a
	-- top-up whatever it says for other people.
	function ns.SelfWhenBuffed(filters)
		if filters.selfTopUp ~= false then return "refresh" end
		return filters.whenBuffed
	end

	-- The same for one of your own buffs (OwnVerdict), whose ctx has the scan's
	-- `now` and the ceiling.
	function ns.OwnLead(ctx, seconds)
		local kind = Raidish(ctx.now) and OWN_RAID_KIND or OWN_KIND
		return SelfEarlier(ns.TopUpLead(seconds, kind, ctx.refreshUnder), seconds), kind
	end

	-- The lead for one person's buff, from the walk's opts: `own` (yourself),
	-- `inGroup` (in your party or raid), `now` and the ceiling `refreshUnder`.
	-- Also says which kind it was, for the tooltip.
	function ns.LeadFor(opts, seconds)
		local kind
		if opts.own then
			kind = Raidish(opts.now) and OWN_RAID_KIND or OWN_KIND
		elseif not opts.inGroup then
			kind = STRANGER_KIND
		else
			kind = Raidish(opts.now) and RAID_KIND or GROUP_KIND
		end
		local lead = ns.TopUpLead(seconds, kind, opts.refreshUnder)
		if opts.own then lead = SelfEarlier(lead, seconds) end
		return lead, kind
	end
end

-- In a block of its own for the main chunk's 200 locals.
do
	-- Whether somebody in your group is a tank: the role the game gave them in
	-- the group finder, or the main tank mark in a raid. No role is no tank.
	-- A group member's token, so one direct read of each, never a pcall.
	function ns.IsTankUnit(unit)
		local roles = _G.UnitGroupRolesAssigned
		if type(roles) == "function" and plain(roles(unit)) == "TANK" then return true end
		local roster = _G.GetRaidRosterInfo
		local index = plain(_G.UnitInRaid and _G.UnitInRaid(unit))
		if type(roster) == "function" and type(index) == "number" and index >= 1 then
			local _, _, _, _, _, _, _, _, _, role, _, combatRole = roster(index)
			return plain(role) == "MAINTANK" or plain(combatRole) == "TANK"
		end
		return false
	end

	-- Battle Shout's physical attack-power recipients. Class alone is enough
	-- only for classes whose every spec fights in melee. A hybrid's spec must
	-- come back plainly from the client's inspect-specialization cache; a
	-- healer/caster, an uninspected unit and a secret answer are never inferred
	-- to be melee.
	local MELEE_CLASSES = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }
	local MELEE_SPECS = {
		[70] = true, [66] = true, -- Paladin: Retribution, Protection
		[103] = true, [104] = true, -- Druid: Feral, Guardian
		[263] = true, -- Shaman: Enhancement
		[268] = true, [269] = true, -- Monk: Brewmaster, Windwalker
	}
	function ns.IsMeleeUnit(unit, class)
		local roles = _G.UnitGroupRolesAssigned
		local role = type(roles) == "function" and plain(roles(unit)) or nil
		-- IsTankUnit also honours a raid's main-tank mark.
		if role == "TANK" or ns.IsTankUnit(unit) then return true end
		if role == "HEALER" then return false end
		class = plain(class or select(2, UnitClass(unit)))
		if MELEE_CLASSES[class] then return true end
		local spec = C_SpecializationInfo
		local inspect = type(spec) == "table" and spec.GetInspectSpecialization or _G.GetInspectSpecialization
		if type(inspect) ~= "function" then return false end
		local id = plain(inspect(unit))
		return type(id) == "number" and MELEE_SPECS[id] == true
	end

	-- Split in two because the exclusive branch needs the halves apart: "wrong
	-- spell for this person" holds for the scan, "tried a moment ago" is a
	-- cooldown. inParty, not inGroup: a shout reaches only the caster's
	-- subgroup (see SameParty).
	-- "Offer Kings last to someone with a Fish Bowl's Boosted Stats" (buff.spareFishBowl;
	-- GitHub issue 12): whether this person wears it. WoW Forever's camping
	-- Fish Bowl gives everybody sitting near it Boosted Stats, 8% to all stats,
	-- "mutually exclusive with Blessing of Kings" (Spell 1307245's own text), so
	-- Kings replaces it. Read only with the switch on, and only when Kings would
	-- be the pick: one guarded read of an aura on somebody else.
	-- Boosted Stats is a hidden aura on Forever (GitHub issue 20): what a
	-- player sees, and what a read by id finds, is Camp Benefits (1229741), one
	-- aura for every camping feature whose text names each that is on. So with
	-- no Boosted Stats to read, Camp Benefits' tooltip is read for a line that
	-- starts with the Fish Bowl's own name (Spell 1307245, in the client's
	-- language). Your own pick (Queue.lua's SelfBuff) carries opts.own and no
	-- unit: it is read as "player".
	local FISH_BOWL = 1230098
	local CAMP_BENEFITS = 1229741
	local FISH_BOWL_FEATURE = 1307245
	local function Plain(value)
		return value ~= nil and not (issecretvalue and issecretvalue(value))
	end
	local function CampBenefitsName(unit, aura, feature)
		local tip = C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID
		local id = aura.auraInstanceID
		if type(tip) ~= "function" or not Plain(id) then return false end
		local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(feature)
			or GetSpellInfo and GetSpellInfo(feature)
		if type(name) ~= "string" or name == "" then return false end
		local ok, data = pcall(tip, unit, id)
		if not ok or not Plain(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
		for _, line in ipairs(data.lines) do
			local text = line.leftText
			if Plain(text) and type(text) == "string" and text:find(name .. ":", 1, true) then return true end
		end
		return false
	end
	local function SparesFishBowl(opts)
		local db = addon.db and addon.db.profile
		local unit = opts.unit
		if unit == nil and opts.own then unit = "player" end
		if not (db and db.buff.spareFishBowl == true) or type(unit) ~= "string" then return false end
		local read = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
		if type(read) ~= "function" then return false end
		local ok, aura = pcall(read, unit, FISH_BOWL)
		if ok and Plain(aura) and type(aura) == "table" then return true end
		ok, aura = pcall(read, unit, CAMP_BENEFITS)
		if not (ok and Plain(aura) and type(aura) == "table") then return false end
		local fine, holds = pcall(CampBenefitsName, unit, aura, FISH_BOWL_FEATURE)
		return fine and holds == true
	end
	-- Camp Benefits (the aura table) when its tooltip names the feature, else
	-- nil: how a hidden camping aura is found (UnitHasBuff, Buffs.lua's
	-- CAMP_FEATURE). A secret read, or one the client will not give, is nil.
	function ns.CampBenefitsAura(unit, feature)
		local read = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
		if type(read) ~= "function" or type(unit) ~= "string" then return nil end
		-- Asked of every unit on every scan: called directly (the policy at
		-- the top of the secret-safe section); only the tooltip is guarded.
		local aura = read(unit, CAMP_BENEFITS)
		if not (Plain(aura) and type(aura) == "table") then return nil end
		local fine, holds = pcall(CampBenefitsName, unit, aura, feature)
		if fine and holds == true then return aura end
		return nil
	end
	-- GroupBuffs.lua asks it of everybody a Greater Blessing of Kings would
	-- land on (ClassSafe; GitHub issue 17).
	ns.SparesFishBowl = SparesFishBowl

	-- [name] = { [buff key] = when it lifts }: a buff the game said cannot land
	-- on that person ("A more powerful spell is already active", "Target is too
	-- low level"), written by Queue.lua's NoteRefusal for ten minutes. Apart
	-- from the retry cooldown a press writes (ns.tried, asked through
	-- opts.blocked): that one means "offered a moment ago, wait", and a
	-- paladin's walk leaves the person alone for it; this one means the buff is
	-- the wrong one for them, and the walk goes on to the next. Read here, so
	-- it is "wrong spell for this person" for every class alike.
	local heldOff = {}
	ns.heldOff = heldOff

	local function Castable(opts, buff)
		local held = opts.name and heldOff[opts.name]
		if held then
			local lifts = held[buff.key]
			if lifts and lifts > (opts.now or GetTime()) then return false end
		end
		-- A short buff, while resting in a city or an inn with that held back
		-- (filters.quietShortInTowns; the scan writes opts.shortHeld, in seconds):
		-- one that lasts no longer than that. Somebody who asks by name still
		-- gets it; a buff with no known length is not short.
		if opts.shortHeld and not opts.asked then
			local single = ns.BuffSeconds(buff)
			if single and single > 0 and single <= opts.shortHeld then return false end
		end
		-- Kept for a favour returned and a request by name (Buffs.lua,
		-- returnOnly: Unending Breath) when the player chose that (Who to buff,
		-- buff.keptBack); otherwise it goes to everybody, as it did before
		-- 1.11.19.
		if buff.returnOnly and not (opts.owed or opts.asked) then
			local db = addon.db and addon.db.profile
			local kept = db and db.buff.keptBack
			if kept and kept[buff.key] then return false end
		end
		-- Nobody too low for every rank of it (Buffs.lua, lowLevel): the game
		-- refuses a cast on somebody more than ten levels under the rank, so
		-- Kings (20) on a warrior of 8 was a press that failed, held Kings off
		-- them for ten minutes and, for a paladin, every other blessing with
		-- it, where Might would have landed. Asked for by name or not: it
		-- cannot land. A level nobody read holds nothing back.
		if buff.lowLevel and opts.targetLevel and opts.targetLevel + 10 < buff.lowLevel then return false end
		if opts.relevantOnly and buff.manaOnly and opts.hasMana == false then return false end
		-- Battle Shout may be narrowed to recipients it materially serves. Owed
		-- favours and every chat request keep their existing path, including a
		-- request that named no buff and an unknown hybrid spec.
		if buff.recipientMelee and opts.shoutMelee and not (opts.owed or opts.requested)
			and opts.isMelee ~= true then
			return false
		end
		-- Optional combat timing: only in a dungeon or raid while fighting.
		-- Requests and favours owed are never held by an opt-in timing choice.
		if buff.recipientMelee and opts.shoutCombatInstances and not (opts.owed or opts.requested)
			and opts.shoutCombatAllowed ~= true then
			return false
		end
		-- "Don't offer Might to mages, warlocks and priests" (the scan works out
		-- opts.casterOnly: Queue.lua), but not for somebody who asked by name.
		if opts.casterOnly and buff.meleeOnly and not opts.asked then return false end
		-- Held to the tanks of your group (Who to buff, Offer to): somebody in
		-- the group who is not one is left alone.
		-- Your target, for a buff ticked "Also offer it to my target"
		-- (buff.toTarget; Queue.lua writes the set for the target alone): none of
		-- Offer to's holds below apply to them.
		local freed = opts.toTarget and buff.tankChoice and opts.toTarget[buff.key]
		if opts.tanksOnly and buff.tankChoice and opts.tanksOnly[buff.key] and opts.inGroup
			and not opts.isTank and not freed then
			return false
		end
		-- And so is everybody outside it, a favour's giver included: a passer-by
		-- cannot be known for a tank ("Tanks only" means it; a player's report).
		-- Not under "Tanks, and anyone outside my group" (opts.tanksOutside),
		-- which is what Tanks only did before, kept as a choice of its own.
		if opts.tanksOnly and buff.tankChoice and opts.tanksOnly[buff.key] and not opts.inGroup
			and not (opts.tanksOutside and opts.tanksOutside[buff.key]) and not freed then
			return false
		end
		-- Held to yourself (Offer to: Only me): nobody else is offered it. Your own
		-- is asked with no such field, so it is still reminded of.
		if opts.meOnly and buff.tankChoice and opts.meOnly[buff.key] and not freed then return false end
		-- A hunter or a warlock of your group with the pet out (buff.notPetOut): the
		-- pet takes the hits. Your target, under Also offer to my target, is still
		-- offered; Queue.lua sets this for nobody who asked by name.
		if opts.notPetOut and buff.tankChoice and opts.notPetOut[buff.key] and not freed then return false end
		-- A service carried by a pet: the imp's Fire Shield is deliberately for
		-- a tank, without a widening choice. A named request remains explicit.
		if buff.forTank and not opts.asked and not opts.isTank then return false end
		-- Not you, inside a dungeon or a raid (Who to buff, under Offer to:
		-- buff.notMeInside): SelfBuff hands the set only while you are in one.
		if opts.notMeInside and buff.tankChoice and opts.notMeInside[buff.key] then return false end
		if buff.partyOnly and not opts.inParty then return false end
		-- Salvation: the game refuses it on anybody outside your party or raid.
		if buff.groupOnly and not (opts.inGroup or opts.inParty) then return false end
		-- Held to your group by Manners' choice, where the game would take any
		-- friendly target (Buffs.lua, membersOnly: Detect Invisibility): never a
		-- passer-by, and never anybody outside the group who asks for it, until
		-- the player ticks "to passers-by too" under it (ns.PassersToo).
		if buff.membersOnly and not (opts.inGroup or opts.inParty) and not ns.PassersToo(buff) then return false end
		-- A group member's pet (opts.pet: Queue.lua, visit, with "My group's
		-- pets too" on) is in the group and is nobody in it: never a buff for
		-- one target at a time, which is for its people. One held to the
		-- tanks is kept off it above: the walk reads no role for a pet.
		if opts.pet and (buff.oneTarget or buff.notPets) then return false end
		-- One target at a time (Buffs.lua, oneTarget): a cast on somebody takes
		-- yours off the last. Your group alone, never a passer-by. There, while
		-- one of yours is on somebody (opts.oneHeld, the scan's own reading of
		-- every member: Queue.lua, OneTargetHolders) nobody but them, for its
		-- top-up; while none is, a tank (opts.isTank), or for Symbiosis anybody
		-- not of your class (opts.class). Somebody who asked for it by name has
		-- said where they want it, so neither rule holds them back; the game's
		-- own does (a druid's Symbiosis on another druid).
		if buff.oneTarget then
			if not (opts.inGroup or opts.inParty) then return false end
			if buff.notOwnClass and opts.class ~= nil and opts.class == playerClass then return false end
			if not opts.asked then
				local holder = opts.oneHeld and opts.oneHeld[buff.key]
				if holder ~= nil then
					if holder ~= opts.name then return false end
				elseif buff.notOwnClass then
					if opts.class == nil then return false end
				elseif not opts.isTank then
					return false
				end
				-- Beacon of Faith and Beacon of Light (Buffs.lua, apartFrom): never
				-- on the member wearing your other one, nor while nobody can say
				-- who that is.
				local other = buff.apartFrom and opts.oneHeld and opts.oneHeld[buff.apartFrom]
				if other ~= nil and (other == true or other == opts.name) then return false end
			end
		end
		return true
	end

	-- opts.blocked is handed opts, so the caller's answer can be a file-level
	-- function rather than a closure made per person.
	local function Blocked(opts, buff)
		if not opts.blocked then return false end
		return opts.blocked(buff, opts) == true
	end

	-- opts.skip, handed opts the same way: "Skip my own class" (Queue.lua,
	-- SelfServed), they could give themselves this one. Wrong spell for this
	-- person, never a cooldown: read as one, every blessing a paladin of 26 or
	-- more could give himself said "offered a moment ago, wait" and he was
	-- offered nothing at all, Kings included.
	local function Skipped(opts, buff)
		return opts.skip ~= nil and opts.skip(buff, opts) == true
	end

	local function Eligible(opts, buff)
		return Castable(opts, buff) and not Skipped(opts, buff) and not Blocked(opts, buff)
	end

	-- How long the buff lasts, for its lead: the aura's own word (UnitHasBuff
	-- hands it on), else the table's for the buff's own cast. nil for unknown.
	local function Length(buff, seconds)
		if type(seconds) == "number" and seconds > 0 then return seconds end
		return (ns.BuffSeconds(buff))
	end

	-- Our own cast on them, read as ours, with more left than a top-up waits
	-- for: a debt (opts.paidUp) is not repaid by refreshing it. Read as ours
	-- when the client names us as its caster, or, where it names nobody (WoW
	-- Forever, on another player's aura), when it is the cast Manners saw land
	-- on them and no newer than that (ns.GaveSince).
	-- Whoever cast it, for a favour with "Refresh a buff they already have, to
	-- return a favour" off (opts.spareCovered): a refresh of what they wear with
	-- time to spare is mana spent on nothing, and a thank-you is enough (a
	-- priest's report).
	local function Fresh(opts, mine, remaining, buff, seconds)
		if opts.spareCovered then
			return type(remaining) == "number" and remaining > (ns.LeadFor(opts, Length(buff, seconds)))
		end
		if opts.paidUp == nil or mine == false or type(remaining) ~= "number" then return false end
		local length = Length(buff, seconds)
		if mine == nil and not ns.GaveSince(opts.name, buff.key, remaining, length) then return false end
		return remaining > (ns.LeadFor(opts, length))
	end

	-- Whether a favour's giver who is offered nothing (opts.spareCovered) is
	-- covered: every buff they could be given was read on them with more than
	-- the top-up lead left (Fresh), and at least one was. A rank above yours
	-- counts like any other while it has that long; about to run out, it leaves
	-- a gap the favour can still fill, so the favour waits. One that waits out
	-- a press or a refusal (Blocked) was not asked about, so nobody can say:
	-- the press may be the favour's return, about to be settled. The readings
	-- are the walk's own, a moment old (the cache).
	local function Covered(candidates, opts, has)
		local any = false
		for _, buff in ipairs(candidates) do
			if Castable(opts, buff) and not Skipped(opts, buff) then
				if Blocked(opts, buff) then return false end
				local held, remaining, mine, _, seconds = has(buff, opts)
				if held ~= true or not Fresh(opts, mine, remaining, buff, seconds) then return false end
				any = true
			end
		end
		return any
	end

	-- The candidate list a pin reduces the walk to, reused for every call.
	local PINNED_ONLY = {}
	-- A paladin's blessings with his buffs for one target at a time taken out
	-- (Buffs.lua, oneTarget), reused the same way.
	local BLESSINGS_ONLY = {}
	-- And the walk with one class's own blessing at its head (buff.forClass).
	local CLASS_FIRST = {}

	-- Which of their buffs this person should be offered, or nil for none. Every
	-- castable buff is walked, so holding the first one never hides somebody.
	--
	-- `candidates` comes from CastableBuffs. `has(buff, opts)` answers only the
	-- aura question: has, remaining, mine (their copy is our cast; nil
	-- unknown) and over (a rank above what ours would land, which the game
	-- will not let ours replace). It is handed opts too, like opts.blocked, so
	-- the caller's answer can be a file-level function rather than a closure
	-- per person.
	--   offerAnyway  offer even when they are covered: we owe them a favour, and
	--                a refresh takes nothing away. Never over a stronger rank
	--                (over), which is no refresh: the game refuses it.
	--   paidUp       ...except with what they carry from us with more than the
	--                top-up time left (Fresh): a group member's favour that
	--                has nothing to repay.
	--   spareCovered ...nor with what they carry from anybody with that much
	--                left ("Refresh a buff they already have, to return a
	--                favour" is off, the default). Only what is missing, or
	--                due a top-up, returns the favour then.
	--   rotate       false where there is nothing to walk along: the tokenless
	--                owed path has one buff per favour and cannot verify it.
	--
	-- Returns the buff, whether they hold it (true, false, or nil for "nobody
	-- could tell", which callers keep apart from false), and for a top-up how
	-- long theirs has left, how long it lasts (nil when nobody knows), the
	-- lead that made it due and which kind of lead that was (ns.LEAD_KINDS).
	-- `has` hands back a fifth value after the others, how long the aura
	-- lasts, where the client says.
	--
	-- With no buff, a third value of true says a favour's giver is covered
	-- (opts.spareCovered): everything they could be given is on them with time
	-- to spare, so there is nothing to return and the caller lets the favour go.
	-- Never on a buff about to run out, a rank above yours included: the favour
	-- waits for the gap.
	function ns.PickBuffFor(candidates, opts, has)
		local db = addon.db and addon.db.profile
		if not db or #candidates == 0 then return nil end

		-- A pin means "only ever this one", no walk. A pin of another class's
		-- (a profile shared with a priest alt) reads as Automatic.
		local pinned = ns.PinnedBuff()
		if pinned then
			if not ns.IsBuffKnown(pinned) then return nil end
			PINNED_ONLY[1] = pinned
			candidates = PINNED_ONLY
		end

		-- Blessings overwrite each other, so holding any one of yours counts as
		-- covered and walking would replace it. Another paladin's blessing
		-- covers nothing of ours (they stack) but is not ours to give; one that
		-- names nobody we can read counts as ours, or ours would be walked over.
		-- Never rotated: see ns.RotatesBuffs.
		if ns.EXCLUSIVE_BUFFS[playerClass] then
			-- A buff for one target at a time (Buffs.lua, oneTarget: Beacon of
			-- Light, Oath of Light) is no blessing: it replaces none of them and
			-- none of them replaces it. So it is read on its own, ahead of them,
			-- for the one person it may go to (Castable): missing, or with top-ups
			-- on, running low; and then left out of everything below, where one
			-- worn would read as a blessing of yours and cover them.
			local apart = false
			for _, buff in ipairs(candidates) do
				if buff.oneTarget then
					apart = true
					if Eligible(opts, buff) then
						local held, remaining, _, over, seconds = has(buff, opts)
						if held == false then return buff, false end
						if held == true and not over and opts.whenBuffed == "refresh" and remaining then
							seconds = Length(buff, seconds)
							local lead, kind = ns.LeadFor(opts, seconds)
							if lead >= remaining then return buff, true, remaining, seconds, lead, kind end
						end
					end
				end
			end
			if apart then
				wipe(BLESSINGS_ONLY)
				for _, buff in ipairs(candidates) do
					if not buff.oneTarget then BLESSINGS_ONLY[#BLESSINGS_ONLY + 1] = buff end
				end
				candidates = BLESSINGS_ONLY
			end
			-- "Leave alone anybody another paladin has blessed": any blessing of
			-- the class worn from somebody else covers them, pinned or not, read
			-- over the whole class rather than the list a pin narrows. Not for
			-- somebody who asked for a blessing by name.
			if db.buff.leaveBlessed == true and not opts.asked then
				local all = ns.GetClassBuffs(playerClass) or candidates
				for i = 1, #all do
					local held, _, mine = has(all[i], opts)
					if held == true and mine == false and not all[i].oneTarget then return nil, true end
				end
			end
			-- "A blessing for each class" (buff.forClass): the one chosen for
			-- their class goes to the head of the walk, the rest behind it as
			-- they stood. Nothing else changes, as for Kings first
			-- (ns.CastableBuffs): the branch reads the whole list before it
			-- offers anything, so one of yours on them still covers them, and
			-- one that cannot go to them is passed over for the next. Never
			-- over a pin, which is one buff alone.
			local first = not pinned and opts.theirClass and db.buff.forClass[opts.theirClass]
			if first then
				local at
				for i = 2, #candidates do
					if candidates[i].key == first then at = i break end
				end
				if at then
					wipe(CLASS_FIRST)
					CLASS_FIRST[1] = candidates[at]
					for i = 1, #candidates do
						if i ~= at then CLASS_FIRST[#CLASS_FIRST + 1] = candidates[i] end
					end
					candidates = CLASS_FIRST
				end
			end
			local pick, allRead, onCooldown = nil, true, false
			-- The first blessing they carry from another paladin, kept for a debt
			-- with nothing else left to give: see the end of this branch.
			local theirs
			-- A favour's giver spared a refresh of another paladin's blessing
			-- (opts.spareCovered): with nothing else to give, they are covered.
			local spared
			-- Kings held back for a Fish Bowl's Boosted Stats (SparesFishBowl).
			local kingsLater
			for _, buff in ipairs(candidates) do
				-- Castable rather than Eligible: the blessing we tried moments ago
				-- is the one they most likely carry, so it must still be read.
				-- A Salvation we cannot cast on them (no longer in our group) is
				-- read too: ours still on them covers them, and the walk would
				-- otherwise offer a blessing that replaces it.
				local castable = Castable(opts, buff)
				if castable or buff.groupOnly then
					-- One they could give themselves is still read: ours on them
					-- covers them like any other, but it is never what they get.
					local skipped = Skipped(opts, buff)
					local held, remaining, mine, over, seconds = has(buff, opts)
					if held == true and mine == false then
						-- Another paladin's: ours of the same kind would only
						-- replace it, so move on to a kind they lack -- unless we
						-- offered this one moments ago, which still means "wait".
						-- One they could give themselves is neither, and nor is
						-- one we cannot cast on them, or one at a rank ours
						-- cannot replace.
						if castable and not skipped then
							if Blocked(opts, buff) then
								onCooldown = true
							elseif opts.spareCovered and Fresh(opts, mine, remaining, buff, seconds) then
								spared = true
							elseif not theirs and not over then
								theirs = buff
							end
						end
					elseif held == true then
						-- Covered, and for this class that is the end of it. First
						-- the cooldown: offered one moments ago means wait. One
						-- they could give themselves is covered and no more, and
						-- so is one we cannot cast on them, or one worn at a rank
						-- above ours: nothing to top up.
						if skipped or not castable or Blocked(opts, buff) then return nil, true end
						-- A favour with the refresh switched off, and what they
						-- wear has time to spare, whatever its rank: covered, the
						-- third value says, and the caller lets the favour go.
						if opts.spareCovered and Fresh(opts, mine, remaining, buff, seconds) then return nil, true, true end
						if over then return nil, true end

						-- The top-up, safest on this class: recasting a blessing
						-- replaces it with itself. Ahead of the debt, as on the
						-- ordinary path, since only `remaining` puts the top-up
						-- wording on the prompt.
						if opts.whenBuffed == "refresh" and remaining then
							seconds = Length(buff, seconds)
							local lead, kind = ns.LeadFor(opts, seconds)
							if remaining <= lead then return buff, true, remaining, seconds, lead, kind end
						end

						-- A debt is repaid with the blessing they already hold
						-- from us (or from nobody we can name), which refreshes it.
						if not opts.offerAnyway or Fresh(opts, mine, remaining, buff, seconds) then return nil, true end
						return buff, true
					elseif castable and not skipped then
						-- "None of mine" only once every one has read back a
						-- definite no: BuildQueue promotes over a debt on has ==
						-- false, and the prompt drops the unverified wording.
						-- Of the ones they could be offered: a kind they give
						-- themselves is passed over, as the ordinary walk does.
						if held ~= false then allRead = false end
						if Blocked(opts, buff) then
							onCooldown = true
						elseif not pick and buff.strongest and SparesFishBowl(opts) then
							-- Kings over a Fish Bowl's Boosted Stats: kept for
							-- when nothing else of yours is missing for them.
							kingsLater = kingsLater or buff
						elseif not pick then
							pick = buff
						end
					end
				end
			end
			-- "Never offer them Kings while it lasts" (buff.neverFishBowl; GitHub
			-- issue 17): not even then. They are covered for as long as they
			-- wear it, unless they asked for Kings by name.
			local bowled = kingsLater and db.buff.neverFishBowl == true and not opts.asked
			if bowled then kingsLater = nil end
			if not pick then pick = kingsLater end
			-- A blessing of yours that is switched off on Who to buff is not in the
			-- list, and is still yours on them: a paladin who gives Salvation by hand
			-- and has it off would otherwise be offered the blessing that a press puts
			-- over it. Read for that alone, never offered: they are covered, and a
			-- debt waits for a blessing that may be given. Not under a pin, which is
			-- "only ever this one" and replaces what they wear as it always did, and
			-- not for somebody who asked for the blessing by name (opts.asked), who
			-- has said what they want on them.
			local skip = db.buff and db.buff.skip
			if not pinned and not opts.asked and skip and next(skip) ~= nil then
				for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
					if skip[buff.key] and ns.IsBuffKnown(buff) and not buff.oneTarget then
						local held, _, mine = has(buff, opts)
						if held == true and mine ~= false then return nil, true end
					end
				end
			end
			-- The same for a melee blessing held from a caster ("Don't offer Might
			-- to mages, warlocks and priests", on by default): the loop above
			-- does not read what it may not cast, and your Might on a priest
			-- (asked for by name, or cast by hand) is still yours on them. They
			-- are covered, or the walk would press Kings or Wisdom over what
			-- they asked for. Not for somebody asking by name now, as above.
			if opts.casterOnly and not opts.asked then
				for _, buff in ipairs(candidates) do
					if buff.meleeOnly then
						local held, _, mine = has(buff, opts)
						if held == true and mine ~= false then return nil, true end
					end
				end
			end
			-- The same for one the game says you cannot pay for at this moment
			-- (Queue.lua, Affordable, which leaves it out of the list): a
			-- paladin short of mana for Kings, with his Kings on somebody, would
			-- otherwise be offered Might for them, and a press puts it over the
			-- Kings. The same exceptions: a pin, and a request by name.
			local unpaid = opts.unpaid
			if not pinned and not opts.asked and unpaid then
				for i = 1, #unpaid do
					local held, _, mine = has(unpaid[i], opts)
					if held == true and mine ~= false then return nil, true end
				end
			end
			-- A blessing on cooldown means this person was just offered one: leave
			-- them alone until it lifts, readable or not. The aura cache is three
			-- seconds deep, so a "none of yours" here is usually the reading from
			-- before the cast, and acting on it would replace the blessing just given.
			if onCooldown then return nil, nil end
			-- A debt, and every blessing we could give is already on them from
			-- another paladin: offer anyway, as the debt policy does for every class.
			if not pick and opts.offerAnyway and theirs then return theirs, true end
			-- ...unless each has time to spare and the refresh is switched off.
			if not pick and spared then return nil, true, true end
			-- Kings alone was left for them, and the Fish Bowl keeps it off.
			if not pick and bowled then return nil, true end
			-- Spelled out: `allRead and false or nil` is always nil.
			if allRead then return pick, false end
			return pick, nil
		end

		-- Three answers per candidate: they have it, they definitely do not, and
		-- the client would not say. Something lacked outright wins, in list order.
		local expiring, expiringRemaining, expiringSeconds, expiringLead, expiringKind
		-- Where the rotation below starts, and what it falls back to, gathered on
		-- the way past rather than as a list (this runs 2.5 times a second).
		local last = ns.lastGave and ns.lastGave[opts.name]
		local firstUnknown, afterLast, seenLast
		-- The first thing they are known to carry, for a debt: the offer that
		-- takes nothing away.
		local firstHeld
		for _, buff in ipairs(candidates) do
			if Eligible(opts, buff) then
				local held, remaining, mine, over, seconds = has(buff, opts)
				if held == false then return buff, false end
				if held ~= true then
					if not firstUnknown then firstUnknown = buff end
					if seenLast and not afterLast then afterLast = buff end
				elseif not over then
					-- (Worn at a rank above ours, it is neither: covered, and
					-- ours on top is refused.)
					if not firstHeld and not Fresh(opts, mine, remaining, buff, seconds) then firstHeld = buff end
					if opts.whenBuffed == "refresh" and remaining and not expiring then
						seconds = Length(buff, seconds)
						local lead, kind = ns.LeadFor(opts, seconds)
						if remaining <= lead then
							expiring, expiringRemaining = buff, remaining
							expiringSeconds, expiringLead, expiringKind = seconds, lead, kind
						end
					end
				end
			end
			-- Past `last` whether or not it is eligible: a press blocks it for the
			-- retry cooldown, so it is usually the one that is not.
			if buff.key == last then seenLast = true end
		end

		-- Nothing definitely missing, but something nobody could read: with no
		-- truth to go on, rotate past whatever was given last rather than offering
		-- the top of the list forever. The tokenless owed path (rotate == false)
		-- asks for the first thing it could cast.
		if firstUnknown then
			if opts.rotate == false then return firstUnknown, nil end
			return afterLast or firstUnknown, nil
		end

		if expiring then return expiring, true, expiringRemaining, expiringSeconds, expiringLead, expiringKind end

		-- Nothing missing, nothing running out, and a favour outstanding: offer
		-- what they already hold, with `true` saying they are covered.
		if opts.offerAnyway and firstHeld then return firstHeld, true end

		-- A favour outstanding and the refresh switched off: whether they are
		-- covered, for the caller to let the favour go.
		if opts.spareCovered then return nil, true, Covered(candidates, opts, has) end

		return nil, true
	end
end

---------------------------------------------------------------------------
-- your own buffs
--
-- The buffs only your class puts on itself (Buffs.lua, VANILLA_OWN), a family
-- at a time: which you know, which to remind you of (your pick, or Automatic:
-- the one you had up last, the best of an item family), and whether any is on
-- you now. SelfEntry
-- (Queue.lua), /manners debug and the options page all ask here, so none of
-- them can say something the queue does not do.
---------------------------------------------------------------------------

-- In a block of its own for the main chunk's 200 locals.
do
	-- Tracking (Buffs.lua, TRACKING) is no aura here: the minimap's tracking
	-- list says what is on, by spell id, as the Forever client fills
	-- it. Kept a second, or until the client says it changed; nil while the
	-- client has not filled it in, or on a client without the list.
	local trackingAt, trackingList
	local function TrackingList()
		local now = GetTime()
		if trackingList and now - trackingAt < 1 then return trackingList end
		local api = _G.C_Minimap
		if not (api and type(api.GetNumTrackingTypes) == "function"
			and type(api.GetTrackingInfo) == "function") then return nil end
		local count = plain(api.GetNumTrackingTypes())
		if type(count) ~= "number" then return nil end
		local list = {}
		for index = 1, count do
			local info = api.GetTrackingInfo(index)
			-- Not a table: not filled in yet, or an older shape of the call.
			if type(info) ~= "table" then return nil end
			local id = plain(info.spellID)
			if type(id) == "number" then list[id] = plain(info.active) == true end
		end
		trackingList, trackingAt = list, now
		return list
	end
	function ns.ForgetTrackingList() trackingList = nil end

	-- The mage's scrolls and every class's weapon enhancements (Buffs.lua) are
	-- items, not spells. How many of each the bags hold, read for every item of
	-- your class at once and kept until BAG_UPDATE_DELAYED says the bags
	-- changed, with the first of each family held and whether any is; and the
	-- weapon type in each hand (its item subclass, false for none), kept until
	-- PLAYER_EQUIPMENT_CHANGED. nil is "read it when next asked". No bag walk:
	-- GetItemCount on the items' own ids alone, once each however many families
	-- list it (a poison is in the main hand's and the off hand's).
	local scrollCounts, hands, heldFirst, anyHeld
	function ns.ForgetScrolls() scrollCounts = nil end
	function ns.ForgetHands() hands = nil end

	local function ScrollCount(spell)
		if not scrollCounts then
			scrollCounts, heldFirst, anyHeld = {}, {}, false
			local count = C_Item and C_Item.GetItemCount
			if type(count) == "function" then
				for _, family in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
					local listed = family.scroll or (family.bagged and ns.OwnPick(family) ~= "off")
					for _, scroll in ipairs(listed and family.spells or {}) do
						local n = scrollCounts[scroll.item] or plain(count(scroll.item))
						scrollCounts[scroll.item] = type(n) == "number" and n or 0
						if scrollCounts[scroll.item] > 0 then
							heldFirst[family] = heldFirst[family] or scroll
							anyHeld = true
						end
					end
					-- The reagent a family's cast uses up (Buffs.lua, reagent: a
					-- Soul Shard for a stone), counted while it is switched on.
					local reagent = family.reagent
					if reagent and scrollCounts[reagent] == nil and ns.OwnPick(family) ~= "off" then
						local n = plain(count(reagent))
						scrollCounts[reagent] = type(n) == "number" and n or 0
					end
					-- A healthstone to make (Buffs.lua, holds): any of its items in
					-- the bags, counted while it is switched on. Not `anyHeld`: a
					-- healthstone is no buff to use (CanCastAnything).
					if family.holds and ns.OwnPick(family) ~= "off" then
						for _, spell in ipairs(family.spells) do
							-- A mana gem (Buffs.lua, bestItem): only the gem of the best rank
							-- known counts, so a lesser gem in the bags still has the best one made.
							local items = spell.items or {}
							if family.bestItem then
								local info = caps.own and caps.own[spell.key]
								local top = info and info.topRank
								local index
								for i, id in ipairs(spell.ranks) do if id == top then index = i break end end
								items = { index and spell.items[index] or nil }
							end
							for _, item in ipairs(items) do
								local n = scrollCounts[item] or plain(count(item))
								scrollCounts[item] = type(n) == "number" and n or 0
								if scrollCounts[item] > 0 then heldFirst[family] = heldFirst[family] or spell end
							end
						end
					end
				end
			end
		end
		return scrollCounts[spell.item] or 0
	end

	-- Whether the bags hold any item of your class's own buffs at all: what lets
	-- a rogue with a poison and nothing learned have a prompt (CanCastAnything).
	-- Asks for a count to have the bags read where they have not been.
	local NO_ITEM = { item = 0 }
	function ns.OwnItemsHeld()
		ScrollCount(NO_ITEM)
		return anyHeld == true
	end

	-- How many of a family's reagent the bags hold (Buffs.lua, reagent), as last
	-- read with the rest (ScrollCount): nothing is asked of the client per scan.
	function ns.OwnReagentCount(family)
		ScrollCount(NO_ITEM)
		return family.reagent and scrollCounts[family.reagent] or 0
	end

	-- Whether a family that makes another's items (Buffs.lua, makes) has one of
	-- them in the bags: the first held, as last read, or nil.
	function ns.OwnHeldFirst(family)
		ScrollCount(NO_ITEM)
		return heldFirst[family]
	end

	-- The item subclass of the weapon in a hand (its inventory slot, 16 or 17),
	-- false for none. Class 2 is a weapon; a shield, or a book or an orb held in
	-- the off hand, is not one, and takes nothing.
	local function HandWeapon(slot)
		hands = hands or {}
		local held = hands[slot]
		if held == nil then
			held = false
			local id = type(_G.GetInventoryItemID) == "function" and plain(_G.GetInventoryItemID("player", slot)) or nil
			local instant = C_Item and C_Item.GetItemInfoInstant
			if type(id) == "number" and type(instant) == "function" then
				local _, _, _, _, _, class, subclass = instant(id)
				class, subclass = plain(class), plain(subclass)
				if class == 2 and type(subclass) == "number" then held = subclass end
			end
			hands[slot] = held
		end
		return held
	end
	-- The queue's fishing hold reads the main hand.
	ns.HandWeapon = HandWeapon

	-- Whether the off hand holds a shield (item class 4, armor, subclass 6), for
	-- what goes on one (Buffs.lua, `shield`: Thunderstrike Ward). Kept with the
	-- weapons, under a key of its own, until the equipment changes.
	local function HandShield(slot)
		hands = hands or {}
		local held = hands[-slot]
		if held == nil then
			held = false
			local id = type(_G.GetInventoryItemID) == "function" and plain(_G.GetInventoryItemID("player", slot)) or nil
			local instant = C_Item and C_Item.GetItemInfoInstant
			if type(id) == "number" and type(instant) == "function" then
				local _, _, _, _, _, class, subclass = instant(id)
				held = plain(class) == 4 and plain(subclass) == 6
			end
			hands[-slot] = held
		end
		return held
	end

	-- Whether a weapon of that subclass is one a mask of subclasses names
	-- (Buffs.lua, `fits`: bit n for subclass n). Plain arithmetic: the mask
	-- reaches bit 20.
	local function Fits(mask, subclass)
		return type(subclass) == "number" and math.floor(mask / 2 ^ subclass) % 2 == 1
	end

	-- Your Fishing skill, for a lure's (Buffs.lua, `fishing`), or nil when the
	-- client will not say. GetProfessions' fourth return is Fishing's index,
	-- nil when you never learned it (a skill of 0); GetProfessionInfo's third
	-- is the rank. Every client has both (Ketho/BlizzardInterfaceResources,
	-- GlobalAPI.lua on forever, live, classic, classic_anniversary and
	-- classic_era). Asked only for a lure in the bags, which is rare.
	-- The Classic clients' own list of skills, by the name of the Fishing
	-- spell (7620), which the skill line shares: its rank, 0 for a list that
	-- holds no Fishing, nil when there is no list to read.
	local function SkillLineFishing()
		local count, line = _G.GetNumSkillLines, _G.GetSkillLineInfo
		if type(count) ~= "function" or type(line) ~= "function" then return nil end
		local want = SpellNameFor(7620)
		local ok, n = pcall(count)
		n = ok and plain(n) or nil
		if not want or type(n) ~= "number" or n < 1 then return nil end
		for i = 1, n do
			local okLine, name, header, _, rank = pcall(line, i)
			if okLine and not plain(header) and plain(name) == want then
				rank = plain(rank)
				return type(rank) == "number" and rank or nil
			end
		end
		return 0
	end

	function ns.FishingSkill()
		local professions, info = _G.GetProfessions, _G.GetProfessionInfo
		if type(professions) ~= "function" or type(info) ~= "function" then return SkillLineFishing() end
		local ok, first, _, _, fishing = pcall(professions)
		if not ok then return SkillLineFishing() end
		fishing = plain(fishing)
		if fishing == nil then
			-- Nothing at all on a Classic client: its own list says better.
			if plain(first) == nil and ns.Flavour and ns.Flavour.family == "classic" then
				return SkillLineFishing()
			end
			return 0
		end
		local okInfo, _, _, rank = pcall(info, fishing)
		rank = okInfo and plain(rank) or nil
		return type(rank) == "number" and rank or nil
	end

	-- Whether a scroll or an enhancement can be used now, or why not: "bags"
	-- (none in them), "noweapon" (one for a weapon, and no weapon in that hand:
	-- the main hand for an imbue, the hand of its family for an enhancement),
	-- "level" (yours is short of it) or "weapon" (one for another kind of weapon
	-- than the one in that hand), or "unusable" (the client refuses the item
	-- here and now, or it is cooling down). No weapon before the level: it holds
	-- back every imbue, and the line about the family said a scroll did not fit
	-- a weapon that was not there.
	local function ItemReady(item)
		local usable = C_Item and C_Item.IsUsableItem
		if type(usable) ~= "function" then usable = _G.IsUsableItem end
		if type(usable) == "function" and plain(usable(item)) ~= true then
			return false
		end
		local cooldown = C_Container and C_Container.GetItemCooldown
		if type(cooldown) ~= "function" then cooldown = _G.GetItemCooldown end
		if type(cooldown) == "function" then
			local rawStart, rawDuration = cooldown(item)
			if issecretvalue and (issecretvalue(rawStart) or issecretvalue(rawDuration)) then
				return false
			end
			local start, duration = plain(rawStart), plain(rawDuration)
			if type(start) == "number" and type(duration) == "number" and start > 0 and duration > 2
				and start + duration - GetTime() > 0 then
				return false
			end
		end
		return true
	end

	local function ScrollReady(spell)
		if ScrollCount(spell) <= 0 then return false, "bags" end
		local hand = (spell.weapon or spell.fits) and HandWeapon(spell.family and spell.family.slot or 16)
		if hand == false then return false, "noweapon" end
		local level = plain(UnitLevel("player"))
		if type(level) ~= "number" or level < spell.level then return false, "level" end
		-- A lure that asks for more Fishing than you have: the game refuses it
		-- whatever your level. A skill the client will not give holds nothing.
		if spell.fishing then
			local skill = ns.FishingSkill()
			if skill and skill < spell.fishing then return false, "fishing" end
		end
		if spell.weapon and hand ~= spell.weapon then return false, "weapon" end
		if spell.fits and not Fits(spell.fits, hand) then return false, "weapon" end
		if not ItemReady(spell.item) then return false, "unusable" end
		return true
	end

	-- For the bug report (Options/Diagnostics.lua): the answer the queue reads.
	ns.ScrollReady = ScrollReady

	local function Known(spell)
		-- A scroll counts while there is one in the bags: its family is shown
		-- and read; whether it can be used is ScrollReady's. Never while
		-- Scrolls is off (ns.ScrollsOff): the family is neither.
		if spell.item and ns.ScrollsOff(spell.family) then return false end
		if spell.item then return ScrollCount(spell) > 0 end
		local info = caps.own and caps.own[spell.key]
		if not (info ~= nil and info.known == true) then return false end
		-- One whose hand another spell decides (Buffs.lua, `needs`, `notWith`):
		-- retail's Flametongue Weapon is the off hand's once Windfury is known.
		if spell.needs or spell.notWith then
			local other = ns.FindOwnSpell(spell.needs or spell.notWith)
			local with = other ~= nil and Known(other)
			if with ~= (spell.needs ~= nil) then return false end
		end
		-- A tracking spell counts only when the minimap lists it: the list is
		-- what says whether it is on, so one it does not list could never read
		-- as on and would be offered for ever.
		if spell.family and spell.family.tracking then
			local list = TrackingList()
			if not list then return false end
			for _, id in ipairs(spell.ranks) do
				if list[id] ~= nil then return true end
			end
			return false
		end
		return true
	end
	ns.OwnSpellKnown = Known

	-- Whether a spell is ticked under "Never remind me about": left out of
	-- Automatic, and never offered whatever the pick says. Read on every scan
	-- of your own families, so one table read and nothing else.
	local function LeftOut(spell)
		local db = addon.db and addon.db.profile
		local leave = db and db.ownBuffs and db.ownBuffs.leave
		return type(leave) == "table" and leave[spell.key] == true
	end

	-- Whether Who to buff's "only in dungeons and raids" holds this family: an
	-- oil or a stone for the weapon, food, a flask, an elixir and a scroll.
	-- Not a poison, which a rogue always wants on, nor a lure, nor the sleeping
	-- bag, nor a spell of your own.
	function ns.OwnItemsHeldToDungeons(family)
		if not family then return false end
		if family.food then return true end
		if family.consumable then return true end
		-- A mage's scrolls on Forever too (the weapon imbue, the familiar), asked
		-- for on CurseForge: they are used up like the rest.
		if family.isScroll then return true end
		-- Not a warlock's Firestone or Spellstone (Forever): his own, as a poison
		-- is a rogue's, made rather than bought and wanted on everywhere.
		if family.kind == "warlockstone" then return false end
		return family.enhance == true and family.kind ~= "poison" and family.kind ~= "lure"
	end

	-- Whether this family waits for a dungeon or a raid now: held to them
	-- (above), "Consumables only in dungeons and raids" ticked, and not food
	-- while "Food still offered outside dungeons and raids" is ticked (GitHub
	-- issue 37). ns.OwnItemsHeldToDungeons stays the plain classifier the
	-- ordering (itemsLast) and the battleground extras read.
	function ns.OwnItemsWaitForDungeon(family)
		local own = addon.db and addon.db.profile and addon.db.profile.ownBuffs
		if not (own and own.itemsInDungeons == true) then return false end
		if not ns.OwnItemsHeldToDungeons(family) then return false end
		if family.food and own.foodOutside == true then return false end
		return true
	end

	-- The first spell of the family you know, in table order; `auto` passes
	-- over the ones Automatic never picks.
	local function FirstKnown(family, auto)
		-- A weapon enhancement family: the first of its items the bags hold, as
		-- they were last read, which is all of this family that is ever asked.
		if family.enhance then
			ScrollCount(family.spells[1])
			return heldFirst[family]
		end
		-- One that goes on a weapon (Buffs.lua, `needsWeapon`) waits for one in
		-- its hand: Automatic takes the next known (the shield's Ward), and keeps
		-- that one only to say why nothing is offered.
		local waiting
		for _, spell in ipairs(family.spells) do
			if Known(spell) and not (auto and (spell.neverAuto or LeftOut(spell))) then
				if auto and spell.needsWeapon and HandWeapon(family.slot or 16) == false then
					waiting = waiting or spell
				else
					return spell
				end
			end
		end
		return waiting
	end

	-- Whether a family is a scroll (Buffs.lua, isScroll) and Who to buff's
	-- Scrolls switch is off: then it is never known, offered or shown, and its
	-- own pick waits in the profile untouched.
	function ns.ScrollsOff(family)
		if not (type(family) == "table" and family.isScroll) then return false end
		local db = addon.db and addon.db.profile
		local own = type(db) == "table" and db.ownBuffs
		return type(own) == "table" and own.scrolls == false
	end

	-- Whether your class has any scroll on this client: the Scrolls switch is
	-- for those that do (retail has none).
	function ns.HasScrollFamilies()
		for _, family in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
			if family.isScroll then return true end
		end
		return false
	end

	-- Nothing outside these is read, offered or shown on the options page.
	function ns.KnownOwnFamilies()
		local out = {}
		if not (ns.ModuleActive and ns.ModuleActive("mybuffs")) then return out end
		for _, family in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
			if FirstKnown(family) then
				out[#out + 1] = family
			elseif family.journal and ns.OwnPick(family) ~= "off"
				and ns.PetJournalOwned and ns.PetJournalOwned() then
				-- A companion pet switched on with none in the bags and some in the
				-- journal, which Manners brings out itself (Companion.lua).
				out[#out + 1] = family
			end
		end
		-- "Weapon imbues first" (ownBuffs.imbueFirst, asked for on CurseForge): a
		-- shaman's imbues come ahead of his shield, so one that cannot be cast for
		-- want of mana does not hold the imbue back behind it.
		local db = addon.db
		if playerClass == "SHAMAN" and db and db.profile and db.profile.ownBuffs
			and db.profile.ownBuffs.imbueFirst == true then
			local first, rest = {}, {}
			for _, family in ipairs(out) do
				local into = family.imbue and first or rest
				into[#into + 1] = family
			end
			for _, family in ipairs(rest) do first[#first + 1] = family end
			out = first
		end
		return out
	end

	-- What a family is called on the page and in chat: its own word for a
	-- family of several ("Armor"), the spell's name for one alone.
	function ns.OwnFamilyLabel(family)
		-- An enhancement for a hand says which: "Poison (Main Hand)".
		if family.enhance then return family.label .. " (" .. ns.HandName(family.slot) .. ")" end
		-- So does an imbue of the off hand (retail's): "Weapon imbue (Off Hand)".
		if family.imbue and family.slot == 17 then return family.label .. " (" .. ns.HandName(17) .. ")" end
		if family.label then return family.label end
		-- One for the water says so, apart from the buff of that name for others.
		if family.swimming then
			return L["%s while swimming"]:format(ns.BuffName(FirstKnown(family) or family.spells[1]))
		end
		return ns.BuffName(FirstKnown(family) or family.spells[1])
	end

	-- The pick for a family: "off", "auto", or the key of a spell you know,
	-- with the spell second. A spell you do not know -- the profile is shared
	-- with an alt who does -- reads as Automatic, as another class's pin does
	-- for the buffs you give. A scroll stays the pick with none in the bags:
	-- the dropdown lists every scroll, and the pick is offered once there is
	-- one to use (OwnVerdict says why not until then). One above your level
	-- reads as Automatic while Automatic has one of the family to use (an alt
	-- on the main's profile, carrying Rats under the main's Cat), and takes
	-- over again at its level; the dropdown keeps showing it.
	function ns.OwnPick(family)
		local db = addon.db and addon.db.profile
		local picks = db and db.ownBuffs and db.ownBuffs.pick
		local pick = type(picks) == "table" and picks[family.key] or nil
		-- Scrolls off reads as Don't remind me for every scroll, its own pick
		-- kept as it was.
		if ns.ScrollsOff(family) then return "off" end
		if pick == "off" then return "off" end
		local spell = ns.FindOwnSpell(pick)
		if spell and spell.family == family and (spell.item or Known(spell)) then return spell.key, spell end
		return "auto"
	end

	-- Whether a family reminds you of anything at all: its pick is not off,
	-- and not every spell of it you know is left out.
	function ns.OwnReminds(family)
		local pick, spell = ns.OwnPick(family)
		if pick == "off" then return false end
		if spell then return not LeftOut(spell) end
		-- Automatic: something of the family you know that is not ticked.
		if not ns.OwnLeaveable(family) then return true end
		for _, each in ipairs(family.spells) do
			if Known(each) and not LeftOut(each) then return true end
		end
		return false
	end

	function ns.OwnFamiliesOn()
		local count = 0
		for _, family in ipairs(ns.KnownOwnFamilies()) do
			if ns.OwnReminds(family) then count = count + 1 end
		end
		return count
	end

	-- The one you had up last, per character (db.char): what one character
	-- runs says nothing about an alt sharing the profile. Read by AutoAnswer
	-- for a spell family and a bagged one (an item family takes the best:
	-- Best, below). An item only while you can use one now: in the bags, your
	-- level, your weapon.
	local function Remembered(family)
		local char = addon.db and addon.db.char
		local memory = type(char) == "table" and char.ownLast
		local spell = type(memory) == "table" and ns.FindOwnSpell(memory[family.key]) or nil
		if spell and spell.family == family and not spell.neverAuto and Known(spell) and not LeftOut(spell)
			and not (spell.item and not ScrollReady(spell))
			and not (spell.needsWeapon and HandWeapon(family.slot or 16) == false) then return spell end
		return nil
	end

	-- Written only from a reading of your own auras (ReadOwnFamily), never
	-- from a guess or a press: a press the game refuses has put nothing up.
	local function Remember(family, spell)
		if spell.neverAuto then return end
		local char = addon.db and addon.db.char
		if type(char) ~= "table" then return end
		if type(char.ownLast) ~= "table" then char.ownLast = {} end
		char.ownLast[family.key] = spell.key
	end

	-- Whether you are the tank. In a group, only the role the game names: with
	-- no role set, nobody is. Solo, where there is no role to read, your
	-- talents say it: most of them in Protection, or a spec whose role is tank
	-- (ns.TalentsSayTank, Best below), so a Protection paladin questing alone
	-- is reminded of Righteous Fury and a Retribution one is not.
	local function Tanking()
		if (plain(GetNumGroupMembers and GetNumGroupMembers()) or 0) <= 0 then return ns.TalentsSayTank() end
		return safecall(_G.UnitGroupRolesAssigned, "player") == "TANK"
	end

	-- Automatic's best, for the item families (Buffs.lua: a family's `ranked`
	-- or `byLine`; a spell's school and power, oilKind and tier, bonus, line).
	-- Which way you lean: the school your talents favour (a mage's fire or
	-- frost, a warlock's fire or shadow), Forever alone (Talents.lua), and the
	-- role an oil serves (caster, healer, physical) by your group role, your
	-- class, else your talents or spec. The talents are read once, under one
	-- pcall, and kept, a failed read with them, until the probe or a talent
	-- event (ns.ForgetLean). Nothing here makes a table on a scan.
	local Best = {}
	do
		local talentSchool, talentRole, talentTrees, talentFromSpec, talentTank
		local filled = false
		-- The last group role read plainly while you are in a group: a read the
		-- client withholds (an instance that hides who you are) keeps it.
		local groupRole
		function ns.ForgetLean() filled = false end

		-- The role a tree serves, by its name (Talents.lua, and the classic
		-- clients' tree order below). A paladin's Protection is none: its threat
		-- comes from spell damage as much as from the weapon.
		local TREE_ROLE = { discipline = "healer", holy = "healer", shadow = "caster", balance = "caster",
			feral = "physical", restoration = "healer", elemental = "caster", enhancement = "physical",
			retribution = "physical" }
		-- The classic clients' trees by index (ChrSpecialization OrderIndex).
		local TREE_ORDER = {
			PRIEST = { "discipline", "holy", "shadow" }, DRUID = { "balance", "feral", "restoration" },
			SHAMAN = { "elemental", "enhancement", "restoration" }, PALADIN = { "holy", "protection", "retribution" },
		}
		-- A damage spec's role by its ChrSpecialization id (Mists and retail).
		local SPEC_ROLE = { [62] = "caster", [63] = "caster", [64] = "caster", [70] = "physical",
			[102] = "caster", [103] = "physical", [258] = "caster", [262] = "caster", [263] = "physical",
			[269] = "physical" }
		-- Classes whose role does not depend on the tree.
		local CLASS_ROLE = { WARRIOR = "physical", ROGUE = "physical", HUNTER = "physical", DEATHKNIGHT = "physical",
			MAGE = "caster", WARLOCK = "caster" }

		-- The role of the tree with the most, nil on a tie between trees of
		-- different roles or with nothing at all.
		local function Leading(names, counts)
			local most, role, split = 0, nil, false
			for i, name in ipairs(names) do
				local n = counts[i] or 0
				local serves = TREE_ROLE[name] or false
				if n > most then
					most, role, split = n, serves, false
				elseif n == most and n > 0 and serves ~= role then
					split = true
				end
			end
			if split or most == 0 or not role then return nil end
			return role
		end

		-- Whether Protection has more talents than every other tree: a tank's
		-- talents, for Tanking alone (Righteous Fury under Automatic). A tie, or
		-- nothing spent, is not.
		local function ProtectionLeads(names, counts)
			local protection, other = 0, 0
			for i, name in ipairs(names) do
				local n = counts[i] or 0
				if name == "protection" then
					protection = n
				elseif n > other then
					other = n
				end
			end
			return protection > other
		end

		-- school, the role your talents or spec say, a short note of what was
		-- counted (for /manners debug), and whether the client gave a spec role.
		-- Whether they make you a tank it writes to talentTank, which Lean
		-- clears first.
		local function Fill(class)
			local trees = ns.TALENT_TREES and ns.TALENT_TREES[class]
			local marks = ns.TALENT_MARKS and ns.TALENT_MARKS[class]
			if trees or marks then
				-- Forever: a talent taken is its definition spell known.
				local book = C_SpellBook
				local isKnown = type(book) == "table" and book.IsSpellKnown or nil
				if type(isKnown) ~= "function" then isKnown = nil end
				local player = _G.IsPlayerSpell
				local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
				local function taken(id)
					if isKnown then return plain(isKnown(id, bank)) == true end
					if type(player) == "function" then return plain(player(id)) == true end
					return false
				end
				local names, counts, by, parts = {}, {}, {}, {}
				for i, tree in ipairs(trees or {}) do
					local n = 0
					for _, id in ipairs(tree.spells) do
						if taken(id) then n = n + 1 end
					end
					names[i], counts[i], by[tree.tree] = tree.tree, n, n
					parts[#parts + 1] = tree.tree .. ":" .. n
				end
				for _, school in ipairs(marks and { "fire", "shadow" } or {}) do
					local n = 0
					for _, id in ipairs(marks[school] or {}) do
						if taken(id) then n = n + 1 end
					end
					by[school] = n
					parts[#parts + 1] = school .. ":" .. n
				end
				local school
				if class == "MAGE" then
					local fire, frost = by.fire or 0, by.frost or 0
					if fire > frost then
						school = "fire"
					elseif frost > fire then
						school = "frost"
					elseif fire == 0 and (by.arcane or 0) > 0 then
						school = "arcane"
					end
				elseif marks then
					local fire, shadow = by.fire or 0, by.shadow or 0
					if fire > shadow then school = "fire" elseif shadow > fire then school = "shadow" end
				end
				local role = TREE_ORDER[class] and Leading(names, counts) or nil
				talentTank = ProtectionLeads(names, counts)
				return school, role, table.concat(parts, " "), false
			end
			local spec = C_SpecializationInfo
			local getInfo = type(spec) == "table" and spec.GetSpecializationInfo or nil
			if type(getInfo) ~= "function" then return nil, nil, "none", false end
			-- Classic Era and Burning Crusade: the points spent in each tree, read
			-- first. Those clients have a GetSpecialization too (Blizzard's own
			-- GetPrimaryTalentTree), whose spec role would read every priest as
			-- the first tree's and a Protection paladin as a fighter.
			local order = TREE_ORDER[class]
			local counts, parts, spent = {}, {}, false
			for i = 1, order and #order or 0 do
				local points = plain(select(7, getInfo(i)))
				counts[i] = type(points) == "number" and points or 0
				if counts[i] > 0 then spent = true end
				parts[#parts + 1] = order[i] .. ":" .. counts[i]
			end
			if spent then
				talentTank = ProtectionLeads(order, counts)
				return nil, Leading(order, counts), table.concat(parts, " "), false
			end
			-- Mists and retail, where no tree has points: the spec and the role
			-- the client gives it.
			local getSpec = spec.GetSpecialization
			if type(getSpec) == "function" then
				local index = plain(getSpec())
				if type(index) == "number" and index > 0 then
					local specId, _, _, _, role = getInfo(index)
					specId, role = plain(specId), plain(role)
					local note = "spec:" .. tostring(specId) .. ":" .. tostring(role)
					if role == "HEALER" then return nil, "healer", note, true end
					if role == "TANK" then
						talentTank = true
						return nil, "physical", note, true
					end
					if role == "DAMAGER" and SPEC_ROLE[specId] then return nil, SPEC_ROLE[specId], note, true end
				end
			end
			if not order then return nil, nil, "none", false end
			return nil, nil, table.concat(parts, " "), false
		end

		local function Lean()
			if not filled then
				talentTank = false
				local ok, school, role, trees, fromSpec = pcall(Fill, playerClass)
				if ok then
					talentSchool, talentRole, talentTrees, talentFromSpec = school, role, trees, fromSpec
				else
					talentSchool, talentRole, talentTrees, talentFromSpec = nil, nil, "unread", false
					talentTank = false
				end
				filled = true
			end
			return talentSchool, talentRole
		end

		-- Whether your talents make you a tank: most of them in Protection, or
		-- a spec the client gives the tank's role. Read by Tanking when you are
		-- alone, where no group role says it.
		function ns.TalentsSayTank()
			Lean()
			return talentTank == true
		end

		-- The school your talents favour, or nil.
		function Best.School()
			return (Lean())
		end

		-- The role an oil serves for you now, or nil.
		function Best.Role(class)
			local count = plain(GetNumGroupMembers and GetNumGroupMembers()) or 0
			if count > 0 then
				local roles = _G.UnitGroupRolesAssigned
				local now = type(roles) == "function" and plain(roles("player")) or nil
				if type(now) == "string" then groupRole = now end
			else
				groupRole = nil
			end
			local _, treeRole = Lean()
			if groupRole == "HEALER" then return "healer" end
			if groupRole == "TANK" then
				-- A paladin tank with no spec role to say otherwise is classic
				-- Protection, whose threat is spell damage: no lean.
				if class == "PALADIN" and not talentFromSpec then return nil end
				return "physical"
			end
			if groupRole == "DAMAGER" and class == "PRIEST" and treeRole == "healer" then return "caster" end
			return CLASS_ROLE[class] or treeRole
		end

		-- What weighs a ranked family's rows, read only when two of them are in
		-- the bags to be weighed: the school for an imbue or a warlock's stone,
		-- the role for an oil, neither for a lure.
		local function Weights(family)
			local n = 0
			for _, spell in ipairs(family.spells) do
				if ScrollCount(spell) > 0 then n = n + 1 end
			end
			if n < 2 then return nil, nil end
			if family.kind == "oil" then return nil, Best.Role(playerClass) end
			if family.kind == "lure" then return nil, nil end
			return Best.School(), nil
		end

		-- How much a row is worth to you, higher first: one of your school
		-- (power next), none, then the other; an oil by what it serves your
		-- role and its tier; a lure by the Fishing it adds. 0 for all with no
		-- lean, so the table's order decides.
		local SERVES = { wizard = { caster = 2, healer = 1 }, mana = { healer = 2 }, proc = { physical = 2 } }
		local function Worth(spell, family, school, role)
			if family.kind == "oil" then
				if role == nil then return 0 end
				local serves = spell.oilKind and SERVES[spell.oilKind][role]
				if serves and serves > 0 then return 10 * spell.tier + serves end
				return -1
			end
			if family.kind == "lure" then return spell.bonus or 0 end
			if school == nil or spell.school == nil then return 0 end
			if spell.school == school then return 100 + (spell.power or 0) end
			return -1
		end

		-- A ranked family's answer: the worthiest row you can use now, the
		-- table's order on a tie; none usable, why not and which (as AutoAnswer).
		-- Whether a row can be used is asked only of one worth more than the
		-- best so far.
		function Best.Pick(family)
			local school, role = Weights(family)
			local best, held, heldWhy
			local bestWorth = -math.huge
			for _, spell in ipairs(family.spells) do
				if not LeftOut(spell) then
					local worth = Worth(spell, family, school, role)
					if worth > bestWorth then
						local ok, why = ScrollReady(spell)
						if ok then
							best, bestWorth = spell, worth
						elseif why ~= "bags" and not held then
							held, heldWhy = spell, why
						end
					end
				end
			end
			if best then return best, "best" end
			if held then return nil, heldWhy, held end
			return nil, nil
		end

		-- A poison (byLine): the kind you had on that hand last, at its first row
		-- you can use now, which is its best rank; "last" when that is the very
		-- one. nil with no memory, or none of that kind to use.
		function Best.Line(family)
			local char = addon.db and addon.db.char
			local memory = type(char) == "table" and char.ownLast
			local last = type(memory) == "table" and ns.FindOwnSpell(memory[family.key]) or nil
			if not (last and last.family == family and last.line) then return nil end
			for _, spell in ipairs(family.spells) do
				if spell.line == last.line and not LeftOut(spell) and ScrollReady(spell) then
					return spell, spell == last and "last" or "best"
				end
			end
			return nil
		end

		-- Making a stone (Buffs.lua, makes): the kind your talents favour, nil
		-- with no lean, which leaves the kind last on the weapon.
		function Best.Makes(family)
			local school = Best.School()
			if not school then return nil end
			for _, spell in ipairs(family.spells) do
				if spell.school == school and Known(spell) and not LeftOut(spell)
					and not (spell.needsWeapon and HandWeapon(family.slot or 16) == false) then
					return spell
				end
			end
			return nil
		end

		-- For /manners debug (Options/Diagnostics.lua): the school, the role and
		-- what was counted.
		function ns.OwnLean()
			local school = Best.School()
			return school, Best.Role(playerClass), talentTrees
		end
	end

	-- Whether you are swimming (Buffs.lua, `swimming`), by the client's own word,
	-- or were a moment ago: a jump out of the water at the surface, or a step
	-- along a shore at the depth the game starts swimming, reads as not swimming
	-- for a breath, and Blizzard's own character sheet works around the same jump
	-- (PaperDollFrame, IsFalling). SWIM_HOLD seconds past the last stroke still
	-- count, longer than the prompt's empty fuse (Prompt/Hold.lua), so a surfacing
	-- does not take the row down and put it back. Diving and surfacing are both
	-- swimming. Asked only of a family flagged for it, while it could be offered;
	-- called directly, as the client's own UI calls it.
	local SWIM_HOLD = 2
	local swamAt
	local function Swimming(now)
		local swimming = _G.IsSwimming
		if type(swimming) ~= "function" then return false end
		local answer = plain(swimming())
		if answer == true or answer == 1 then
			swamAt = now
			return true
		end
		return swamAt ~= nil and now >= swamAt and now - swamAt < SWIM_HOLD
	end

	-- Whether you are moving, or were a moment ago (Buffs.lua, `still`; asked
	-- for on CurseForge: food eaten on the run is thrown away, and a stone or an
	-- oil started on the run is cut short). The client's speed when it says it
	-- plainly: above nothing is moving, nothing is standing, whatever the events
	-- said (so a stop the client never announced cannot hold things forever).
	-- Kept secret (a fight, and wherever the client withholds it) or missing:
	-- the moving events' word (ns.NoteMoving), not standing nor moving by
	-- default. Falling (a jump) is moving. STILL_HOLD seconds past the last
	-- movement still count, so a stop between two steps does not put the row up
	-- and take it down again. Answered once per `now`, so a scan asks the client
	-- once whatever the number of families.
	local STILL_HOLD = 1
	local movedAt, stepping
	local askedAt, askedAnswer
	local function Moving(now)
		if askedAt == now then return askedAnswer end
		local moving = false
		local speedOf = _G.GetUnitSpeed
		-- Never a boolean test of the answer: the game raises on one when the
		-- speed is secret, so issecretvalue and type() are the first to see it.
		local speed
		if type(speedOf) == "function" then speed = speedOf("player") end
		if issecretvalue and issecretvalue(speed) then
			moving = stepping == true
		elseif type(speed) == "number" then
			moving = speed > 0
		else
			moving = stepping == true
		end
		if not moving and type(_G.IsFalling) == "function" then
			local falling = plain(_G.IsFalling())
			if falling == true or falling == 1 then moving = true end
		end
		if moving then movedAt = now end
		local answer = moving or (movedAt ~= nil and now >= movedAt and now - movedAt < STILL_HOLD)
		askedAt, askedAnswer = now, answer
		return answer
	end

	-- PLAYER_STARTED_MOVING (true), PLAYER_STOPPED_MOVING (false) and
	-- PLAYER_LEAVING_WORLD (false): both stamp the moment, for the hold.
	function ns.NoteMoving(now, on)
		stepping = on == true
		movedAt, askedAt = now, nil
	end

	-- Whether one of your own is cut short by moving: a family flagged for it
	-- (Buffs.lua, `still`), else its use spell's cast time as the client gives
	-- it. Read once a spell until the next probe (ns.ForgetCastTimes).
	local castMs = {}
	function ns.ForgetCastTimes() wipe(castMs) end
	local function CastMs(id)
		local known = castMs[id]
		if known ~= nil then return known end
		known = 0
		local get = C_Spell and C_Spell.GetSpellInfo
		if type(get) == "function" then
			local info = get(id)
			local ms = type(info) == "table" and plain(info.castTime) or nil
			if type(ms) == "number" then known = ms end
		elseif type(_G.GetSpellInfo) == "function" then
			local _, _, _, ms = _G.GetSpellInfo(id)
			ms = plain(ms)
			if type(ms) == "number" then known = ms end
		end
		castMs[id] = known
		return known
	end
	local function NeedsStill(family, spell)
		if family.still then return true end
		local id = spell and spell.ranks and spell.ranks[1]
		return type(id) == "number" and CastMs(id) > 0
	end
	-- For OwnVerdict: one upvalue, not two. Off (ownBuffs.holdMoving; My own
	-- buffs, GitHub issue 31): nothing is held on the move, the press is the game's.
	local function CutByMoving(family, spell, now)
		local db = addon.db
		if db and db.profile.ownBuffs.holdMoving == false then return false end
		return NeedsStill(family, spell) and Moving(now)
	end

	-- An entry of your own that moving would cut short right now: the prompt's
	-- hold and fuse (Prompt/Hold.lua), the consumables button and the moving
	-- event (below).
	function ns.StillCut(entry, now)
		local buff = entry and entry.buff
		if not (buff and buff.own == true and buff.family) then return false end
		return CutByMoving(buff.family, buff, now or GetTime())
	end

	-- In a dungeon or a raid, by the game's word. A battleground is not one.
	local function InDungeon()
		local ok, inside, kind = pcall(_G.IsInInstance)
		if not ok then return false end
		inside, kind = plain(inside), plain(kind)
		return (inside == true or inside == 1) and (kind == "party" or kind == "raid")
	end
	-- Read at call time by Queue.lua (SelfBuff, buff.notMeInside).
	ns.InDungeon = InDungeon

	-- Read once by a queue scan when "only in combat in a dungeon or raid" is on.
	function ns.ShoutCombatAllowed()
		if not InDungeon() then return false end
		local combat = type(_G.InCombatLockdown) == "function" and plain(_G.InCombatLockdown())
		if combat == true then return true end
		return type(_G.UnitAffectingCombat) == "function"
			and plain(_G.UnitAffectingCombat("player")) == true
	end

	-- The trackings nobody fights with: held back in a battleground or an
	-- arena (OwnVerdict, "battle"). Every other one finds an enemy. On ns, to
	-- spare OwnVerdict an upvalue.
	ns.GATHERING = { findherbs = true, findminerals = true, findtreasure = true, findfish = true }

	-- In a battleground or an arena, by the game's word; a client that will not
	-- say is in none. Called directly: it takes nothing and throws nothing, and
	-- the tracking family asks it on every scan. On ns, to spare OwnVerdict an
	-- upvalue.
	function ns.InBattleground()
		local ask = _G.IsInInstance
		if type(ask) ~= "function" then return false end
		local inside, kind = ask()
		inside, kind = plain(inside), plain(kind)
		return (inside == true or inside == 1) and (kind == "pvp" or kind == "arena")
	end

	-- What Automatic reminds you of in this family right now, and why:
	--   "tank"     a family for the tank, and your group role is tank
	--   "notank"   it is not, so nothing (the spell is nil)
	--   "last"     the one you had up last: a spell family, or a poison whose
	--              kind last on that hand is the very row offered
	--   "dungeon"  the family's pick for a dungeon or raid, before you have
	--              had one up; "world" its first other spell outside one
	--   "first"    the first you know, before you have had one up
	--   "best"     an item family: the worthiest you can use now (Best: your
	--              school, role, Fishing), ties in the table's order, which is
	--              best first; a poison at the best rank of its kind; the
	--              stone your talents favour to make
	--   "covered"  a shared family (Buffs.lua): the one it would pick reaches
	--              you already from somebody else of your class, so the next
	--              you know that does not; nil, and the one covered, for none
	-- nil and nil for a family you know nothing of, and for an `onceUp` one
	-- before you have had it up. Scrolls in the bags none
	-- of which you can use now answer nil, why not ("noweapon", "level" or
	-- "weapon"), and the best of them, so the line about it can say which.
	--
	-- The dungeon pick splits the answer in two only once it is learned: a
	-- mage below 34 gets the same armor inside and out, and is told so as
	-- "first" in both places, never as a choice between two that is not one.
	local OthersOnYou

	-- Which food (Who to buff, ownBuffs.foodOrder), when it is not the best:
	-- the weakest food you can eat, or the one named, whatever was up last.
	-- nil for the default, or for a named food you cannot eat now, which leaves
	-- the best (Automatic) to answer.
	local function FoodByChoice(family)
		local own = addon.db and addon.db.profile and addon.db.profile.ownBuffs
		local order = own and own.foodOrder
		if order == nil or order == "best" then return nil end
		if order == "weakest" then
			local spells = family.spells
			for n = #spells, 1, -1 do
				local spell = spells[n]
				if not LeftOut(spell) and ScrollReady(spell) then return spell end
			end
			return nil
		end
		local named = ns.FindOwnSpell(order)
		if named and named.family == family and not LeftOut(named) and ScrollReady(named) then return named end
		return nil
	end

	-- Elixirs to keep up (ns.KeepTicks): the first ticked one, in the table's
	-- order, that is off you (nor the one it does not stack with on), and that
	-- you can drink now. One the game turned away on you ("A more powerful
	-- spell is already active": Queue.lua, NoteRefusal's THIS_BUFF) is passed
	-- over for its ten minutes, and one not in the bags is not asked for. The
	-- one you had up last says nothing here: every ticked one is wanted.
	local function KeepAnswer(ticks)
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		local me = ns.UnitFullName("player")
		local held = me and ns.heldOff[me]
		local now = GetTime()
		local wait, waitWhy
		for _, spell in ipairs(ticks) do
			local lifts = held and held[spell.key]
			if not LeftOut(spell) and not (type(lifts) == "number" and lifts > now) then
				local ready, why = ScrollReady(spell)
				if ready then
					-- A read the client refuses is no reason to offer it.
					local ok, on = true, false
					if type(byId) == "function" then ok, on = pcall(ns.KeptOn, byId, spell, now) end
					if ok and on == false then return spell, "best" end
				elseif why ~= "bags" and not wait then
					wait, waitWhy = spell, why
				end
			end
		end
		if wait then return nil, waitWhy, wait end
		return nil, nil
	end

	local function AutoAnswer(family)
		local ticks = family.keep and ns.KeepTicks(family)
		if ticks then return KeepAnswer(ticks) end
		if family.food then
			local chosen = FoodByChoice(family)
			if chosen then return chosen, "best" end
		end
		-- A poison: the kind last on that hand, at its best rank (Best.Line).
		if family.byLine then
			local spell, why = Best.Line(family)
			if spell then return spell, why end
		end
		-- Making a stone: the kind your talents favour, else the kind last on
		-- the weapon (the memory, below).
		if family.makes then
			local spell = Best.Makes(family)
			if spell then return spell, "best" end
		end
		-- An item family is the best you can use now, whatever was used last
		-- (below); the memory is still written, and still read by the poisons'
		-- kind above, the spells and the reading of what is on.
		local last = not family.scroll and Remembered(family) or nil
		if last then return last, "last" end
		-- One you have never put up yourself is not asked for (Buffs.lua,
		-- onceUp: Forever's Find Treasure beside a gathering tracking).
		if family.onceUp then return nil, nil end
		if family.scroll or family.bagged then
			local held, heldWhy
			-- An imbue, an oil, a lure or a warlock's stone: the worthiest for
			-- you (Best.Pick); the rest, the first you can use in the table's
			-- order, which is best first.
			if family.ranked then return Best.Pick(family) end
			for _, spell in ipairs(family.spells) do
				-- A food ticked under "Never remind me about" is passed over (the
				-- only bagged family that can be: Buffs.lua, OwnLeaveable).
				if not LeftOut(spell) then
					local ready, why = ScrollReady(spell)
					if ready then return spell, "best" end
					if why ~= "bags" and not held then held, heldWhy = spell, why end
				end
			end
			if held then return nil, heldWhy, held end
			return nil, nil
		end
		local preferred = family.dungeon and ns.FindOwnSpell(family.dungeon)
		if preferred and LeftOut(preferred) then preferred = nil end
		if preferred and Known(preferred) then
			if InDungeon() then return preferred, "dungeon" end
			for _, spell in ipairs(family.spells) do
				if spell ~= preferred and Known(spell) and not spell.neverAuto and not LeftOut(spell) then
					return spell, "world"
				end
			end
		end
		local first = FirstKnown(family, true)
		return first, first and "first" or nil
	end

	function ns.OwnAutoPick(family)
		if family.tank then
			if not Tanking() then return nil, "notank" end
			return FirstKnown(family, true), "tank"
		end
		local spell, why, held = AutoAnswer(family)
		-- Another paladin's Devotion Aura, another hunter's Trueshot Aura on
		-- you: a second copy of yours would not stack. Asked first of the
		-- answer Automatic has, and of the rest only when that one is theirs.
		if spell and family.shared and OthersOnYou(spell) then
			for _, other in ipairs(family.spells) do
				if other ~= spell and Known(other) and not other.neverAuto and not LeftOut(other)
					and not OthersOnYou(other) then
					return other, "covered"
				end
			end
			return nil, "covered", spell
		end
		return spell, why, held
	end

	-- The spell of the active shapeshift form. A paladin's auras are forms on
	-- this client, and the form is yours whatever another paladin's aura on
	-- you says. pcall rather than safecall, which keeps three returns: the
	-- spell is the fourth.
	local function ActiveForm()
		local count = safecall(_G.GetNumShapeshiftForms)
		if type(count) ~= "number" or type(_G.GetShapeshiftFormInfo) ~= "function" then return nil end
		for i = 1, math.min(count, 10) do
			local ok, _, active, _, spellId = pcall(_G.GetShapeshiftFormInfo, i)
			if ok and plain(active) then return plain(spellId) end
		end
		return nil
	end

	-- Whether an aura on you is yours: false only for somebody else's --
	-- another paladin's aura, another hunter's Aspect of the Pack -- which
	-- says nothing about your own; nil for one naming nobody we can read,
	-- which counts as yours, since reading it as missing could only nag.
	local function FromYou(aura)
		local source = plain(aura.sourceUnit)
		if type(source) ~= "string" then return nil end
		local same = safecall(UnitIsUnit, source, "player")
		if same == nil then return nil end
		return same == true
	end

	-- A value the client will not let us look at: a refusal, never absence.
	local function Withheld(value)
		return issecretvalue ~= nil and issecretvalue(value) == true
	end

	-- Whether somebody else's copy of a spell is on you (FromYou false): a
	-- party aura from another of your class. Read by id directly, since a
	-- spell id never throws; a refusal is no answer, so not theirs.
	OthersOnYou = function(spell)
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		if type(byId) ~= "function" then return false end
		for _, id in ipairs(spell.auraIds) do
			local aura = byId("player", id)
			if not Withheld(aura) and type(aura) == "table" and FromYou(aura) == false then return true end
		end
		return false
	end

	-- Whether an aura read that came back empty may only be hiding it. The
	-- reads by id and by name hand back nothing at all for an aura the client
	-- keeps secret just now (a battleground match, say), so a buff you are
	-- wearing read as missing and every press cast it again. Asked of the
	-- client at read time, not the probe's note: the restriction can start
	-- after the probe ran. Only for an empty read, so a buff that reads as up
	-- costs nothing; called directly, since a spell id never throws.
	local function HiddenAura(id)
		local secrets = C_Secrets
		local ask = secrets and secrets.ShouldSpellAuraBeSecret
		return type(ask) == "function" and plain(ask(id)) == true
	end

	-- How long the aura just read lasts in all, where the client says: what
	-- OwnVerdict works a top-up's lead from before it falls back on the table
	-- (Buffs.lua). Written by Left, cleared when a reading starts.
	local ownSeconds

	-- Seconds left, nil for no timer: a toggle, or one the game hides.
	local function Left(aura, now)
		local expires = plain(aura.expirationTime)
		local length = plain(aura.duration)
		ownSeconds = type(length) == "number" and length > 0 and length or nil
		if type(expires) == "number" and expires > 0 then return expires - now end
		return nil
	end

	-- The family by the names of the ranks you know (ProbeBuff), for a rank
	-- the table lacks: the client's own lookup by name where it has one, else
	-- your aura list walked, both filtered to auras you cast, so another
	-- paladin's Devotion Aura read first never hides yours. The spell and its
	-- time left (and its charges, as the client counts them), or nil, nil and
	-- whether the client refused to say.
	local function ByName(family, now)
		local api = C_UnitAuras
		local lookup = api and api.GetAuraDataBySpellName
		local walk = api and api.GetAuraDataByIndex
		local refused = false
		for _, spell in ipairs(family.spells) do
			local info = caps.own and caps.own[spell.key]
			for name in pairs(Known(spell) and info.names or {}) do
				if type(lookup) == "function" then
					local ok, aura = pcall(lookup, "player", name, "HELPFUL|PLAYER")
					if not ok or Withheld(aura) then
						refused = true
					elseif type(aura) == "table" and FromYou(aura) ~= false then
						return spell, Left(aura, now), plain(aura.applications)
					end
				elseif type(walk) == "function" then
					for i = 1, 40 do
						local ok, aura = pcall(walk, "player", i, "HELPFUL|PLAYER")
						if not ok or Withheld(aura) then
							refused = true
							break
						end
						if type(aura) ~= "table" then break end
						if plain(aura.name) == name and FromYou(aura) ~= false then
							return spell, Left(aura, now), plain(aura.applications)
						end
					end
				else
					refused = true
				end
			end
		end
		return nil, nil, nil, refused
	end

	-- The scroll last used from the prompt, per family, this session: the one
	-- word on which of two scrolls making the same enchant (Buffs.lua,
	-- Spellbreak and Lesser Flame) is on the weapon. Noted when the press
	-- settles (Clicks.lua, SettleSelf), which is handed the one it replaced,
	-- and put back to that if the cast is cut short.
	--
	-- A hand an enhancement was just put on is busy until the cast is over (the
	-- longest is a lure's five seconds): the weapon carries nothing yet, and
	-- another family of the same hand -- an oil after a stone -- would be offered
	-- over the one going on. Let go at the cast's end, or when it is cut short.
	local pressedScroll, busyUntil = {}, {}
	local HAND_BUSY = 8
	local REST_BUSY = 17
	function ns.NoteScrollPress(spell)
		local before = pressedScroll[spell.family.key]
		pressedScroll[spell.family.key] = spell
		if spell.family.enhance then busyUntil[spell.family.slot] = GetTime() + HAND_BUSY end
		if spell.family.rest then busyUntil[spell.family.key] = GetTime() + REST_BUSY end
		return before
	end
	function ns.UndoScrollPress(spell, before)
		if pressedScroll[spell.family.key] == spell then pressedScroll[spell.family.key] = before end
		if spell.family.enhance then busyUntil[spell.family.slot] = nil end
		if spell.family.rest then busyUntil[spell.family.key] = nil end
	end
	-- The cast went through: the enchant is on the weapon, so the hand is free
	-- at once (the eight seconds are for a cast that never reports its end).
	-- The press itself stays noted: ImbueScroll names the scroll by it.
	function ns.EndScrollPress(spell)
		if spell.family.enhance then busyUntil[spell.family.slot] = nil end
		if spell.family.rest then busyUntil[spell.family.key] = nil end
	end
	-- Whether an enhancement was put on this hand a moment ago (OwnVerdict).
	function ns.HandBusy(slot, now)
		local endsAt = busyUntil[slot]
		return endsAt ~= nil and now < endsAt
	end

	-- The scroll whose enchant `enchant` is; nil for an enchant no scroll
	-- makes, a wizard oil say. Two scrolls can make the same one, so: the one
	-- just used from the prompt; else the one you had on last, at your level;
	-- else the first you can use now; else the first your level allows.
	local function ImbueScroll(family, enchant)
		if type(enchant) ~= "number" then return nil end
		local pressed = pressedScroll[family.key]
		if pressed and pressed.enchant == enchant then return pressed end
		local level = plain(UnitLevel("player"))
		if type(level) ~= "number" then level = math.huge end
		local char = addon.db and addon.db.char
		local memory = type(char) == "table" and type(char.ownLast) == "table"
			and ns.FindOwnSpell(char.ownLast[family.key]) or nil
		if memory and memory.family == family and memory.enchant == enchant and memory.level <= level then
			return memory
		end
		local reached, first
		for _, spell in ipairs(family.spells) do
			if spell.enchant == enchant then
				if ScrollReady(spell) then return spell end
				if not reached and spell.level <= level then reached = spell end
				first = first or spell
			end
		end
		return reached or first
	end

	-- A weapon imbue (Buffs.lua) is no aura: up is your main hand carrying an
	-- enchant of the Imbue kind, a scroll's or another; a permanent enchant
	-- never counts. The scrolls' enchant is of that kind, which
	-- C_PaperDollInfo.GetTemporaryEnchantmentInfo and the GetWeaponEnchantInfo
	-- shim over it never report: read with those, an imbue on was nothing on
	-- and the reminder asked again. So the list the client's own buff bar
	-- reads, C_Item.GetWeaponEnchantInfo, every kind of enchant on the weapon;
	-- the old calls only where it is missing. A secret is the client not
	-- saying. None throws (the slot is a plain number), so no pcall. Time left
	-- in seconds; the client gives milliseconds.
	--
	-- A weapon enhancement (Buffs.lua) is read the same way for its own hand,
	-- the family's `slot`: the main hand, or the off hand, whose enchants are
	-- the list for Enum.WeaponSlot.OffHand, the temporary enchant of slot 17,
	-- and the second four values of GetWeaponEnchantInfo.
	--
	-- On the list, which is Forever's alone, a hand carries an Imbue enchant (a
	-- shaman's Rockbiter Weapon, a poison, a scroll) and a Temporary one (a
	-- stone, an oil, a lure) at once, so a family is up only for an enchant of
	-- its own kind, which Buffs.lua says (`enchantKind`, of the family, or of
	-- the spell the enchant is one of the family's). Of its own kind means
	-- listed as that kind: an oil on the hand is no scroll's imbue, and
	-- Rockbiter is no oil. Two exceptions, both about what the client says:
	-- an enchant one of the family's own items makes is up whatever kind it is
	-- listed as, and one listed as other than the data says is the client's
	-- word, kept for the family for the rest of the session (`learnedKind`),
	-- so a datum that was misjudged does not keep a reminder wrong. And an
	-- enchant of the other kind whose id is hidden might be one of those: no
	-- answer, never a reason to offer. A family with no kind in its data takes
	-- any temporary or imbue enchant, as the clients that list no kind do.
	local learnedKind = {}
	local function WeaponSlot(family, slots)
		if family.slot == 17 then return slots and slots.OffHand or 1 end
		return slots and slots.MainHand or 0
	end

	-- Whether an enchant on the family's hand, listed as `listed` ("imbue" or
	-- "temporary"), counts for the family, by `scroll`, the family's spell
	-- that makes it (nil for none): true, false, or nil for not telling (the
	-- enchant's id is hidden). ReadImbue asks it of each enchant on the hand.
	local function CountsFor(family, scroll, id, listed)
		local own = learnedKind[family.key] or family.enchantKind
		if scroll then
			local data = learnedKind[family.key] or scroll.enchantKind or own
			if data and listed ~= data then learnedKind[family.key] = listed end
			return true
		end
		if own == nil or listed == own then return true end
		if id == nil then return nil end
		return false
	end

	local function ReadImbue(family)
		local has, expires, enchant
		local list = C_Item and C_Item.GetWeaponEnchantInfo
		local api = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
		if type(list) == "function" then
			local slots, kinds = Enum and Enum.WeaponSlot, Enum and Enum.ItemEnchantType
			local temporary, imbue = kinds and kinds.Temporary or 2, kinds and kinds.Imbue or 3
			local entries = plain(list(WeaponSlot(family, slots)))
			if type(entries) ~= "table" then return nil end
			local unknown, named = false, false
			for _, info in ipairs(entries) do
				local on, kind
				if type(info) == "table" and not Withheld(info) then
					on, kind = plain(info.hasEnchant), plain(info.enchantType)
				end
				if on == nil or (on == true and kind == nil) then
					unknown = true
				elseif on == true and (kind == temporary or kind == imbue) then
					-- One of the family's own kind counts; a scroll's, with
					-- another enchant of the same kind beside it, is the one named,
					-- remembered and topped up.
					local id = plain(info.enchantID)
					local scroll = ImbueScroll(family, id)
					local made = scroll ~= nil
					local counts = CountsFor(family, scroll, id, kind == imbue and "imbue" or "temporary")
					if counts == nil then unknown = true end
					if counts and (not has or (made and not named)) then
						has, enchant, expires, named = true, id, plain(info.timeLeft), made
					end
				end
			end
			if not has then
				if unknown then return nil end
				return false
			end
		elseif type(api) == "function" then
			-- INVSLOT_MAINHAND, or INVSLOT_OFFHAND for the off hand's family.
			local info = api(family.slot or 16)
			if Withheld(info) then return nil end
			if info == nil then return false end
			if type(info) ~= "table" then return nil end
			has, enchant = true, plain(info.enchantID)
			if plain(info.hasExpirationTime) ~= false then expires = plain(info.remainingTimeMs) end
		else
			local read = _G.GetWeaponEnchantInfo
			if type(read) ~= "function" then return nil end
			local _
			if family.slot == 17 then
				-- Four values to a hand, the main hand's first, the off hand's next.
				has, expires, _, enchant = select(5, read())
			else
				has, expires, _, enchant = read()
			end
			if Withheld(has) then return nil end
			if not has then return false end
			expires, enchant = plain(expires), plain(enchant)
		end
		local scroll = ImbueScroll(family, enchant)
		if scroll then Remember(family, scroll) end
		local left
		if type(expires) == "number" and expires > 0 then left = expires / 1000 end
		return true, scroll, left
	end

	-- A family that makes another's items (Buffs.lua, makes: a warlock's Create
	-- Firestone and Create Spellstone, Forever): up while one of them is in the
	-- bags, which that family then offers to use, or while the hand carries
	-- one, whose maker is remembered for Automatic; down with neither. No time
	-- left: it is a toggle. Nil when the hand will not say.
	local function ReadMakes(family)
		local stones = ns.OWN_FAMILY_BY_KEY[family.makes]
		if not stones then return false end
		if ns.OwnHeldFirst(stones) then return true end
		local on, stone = ReadImbue(stones)
		if not on then return on end
		for _, spell in ipairs(stone and family.spells or {}) do
			for _, item in ipairs(spell.items or {}) do
				if item == stone.item then
					Remember(family, spell)
					return true, spell
				end
			end
		end
		return true
	end

	-- A familiar (Buffs.lua) is its aura on you, from you. Read the one you had
	-- up last first, whatever your level says now, then the rest your level
	-- allows (a scroll asks for its level, and nothing else puts the aura on):
	-- one aura read on a scan where it is up, where reading all three best
	-- first was three, and a level-12 mage reads the Rat's alone.
	local function ReadFamiliar(family, byId, now)
		local char = addon.db and addon.db.char
		local last = type(char) == "table" and type(char.ownLast) == "table"
			and ns.FindOwnSpell(char.ownLast[family.key]) or nil
		if not (last and last.family == family) then last = nil end
		local level = plain(UnitLevel("player"))
		if type(level) ~= "number" then level = math.huge end
		local refused = false
		for i = 0, #family.spells do
			local spell = family.spells[i]
			if i == 0 then
				spell = last
			elseif spell == last or spell.level > level then
				spell = nil
			end
			if spell then
				for _, id in ipairs(spell.auraIds) do
					local ok, aura = pcall(byId, "player", id)
					if not ok or Withheld(aura) then
						refused = true
					elseif type(aura) == "table" and FromYou(aura) ~= false then
						Remember(family, spell)
						return true, spell, Left(aura, now)
					elseif aura == nil and not refused and HiddenAura(id) then
						refused = true
					end
				end
			end
		end
		if refused then return nil end
		return false
	end

	-- A flask, an elixir or a scroll (Buffs.lua, CONSUME): any aura that says
	-- the family is up (ns.ConsumableAuras), by its id, whoever's it is. As for
	-- Well Fed: true with its time left, false for none, nil for the client
	-- will not say. A family holds dozens of ids, so the walk is guarded once,
	-- not per id: a read that throws is the client refusing, as a pcall per id
	-- would have it.
	local function ScanConsumable(byId, ids, now)
		local refused = false
		for _, id in ipairs(ids) do
			local aura = byId("player", id)
			if Withheld(aura) then
				refused = true
			elseif type(aura) == "table" then
				return true, Left(aura, now)
			elseif not refused and HiddenAura(id) then
				refused = true
			end
		end
		if refused then return nil end
		return false
	end
	-- Elixirs to keep up (Buffs.lua, `keep`; ns.KeepTicks): the auras that say
	-- one ticked elixir is on you, its own and those of the one it was found
	-- not to stack with (ns.ElixirPartner).
	local function KeptIds(spell)
		local ids = { spell.ranks[1] }
		for _, id in ipairs(spell.auras or {}) do ids[#ids + 1] = id end
		local partner = ns.ElixirPartner(spell)
		if partner then
			ids[#ids + 1] = partner.ranks[1]
			for _, id in ipairs(partner.auras or {}) do ids[#ids + 1] = id end
		end
		return ids
	end
	-- Whether one ticked elixir is on you, as ScanConsumable answers: for
	-- KeepAnswer, which comes before these in the file.
	function ns.KeptOn(byId, spell, now) return ScanConsumable(byId, KeptIds(spell), now) end

	-- What the last reading of each ticked elixir found ([key] = when it ends,
	-- true for no end known, or false for off), when each came on, and when
	-- each went with time to spare: an elixir that comes on as another ticked
	-- one goes, more than a minute before its end, put it off you, and the two
	-- are remembered as not stacking (ns.NoteElixirClash). The game says it no
	-- other way.
	local keptLeft, keptCame, keptGone = {}, {}, {}
	local CLASH_SECONDS, CLASH_SPARE = 2, 60
	-- Whether ScanKept ran in the last walk of your own families that a change
	-- of your auras asked for (RememberOwnBuffs). A walk that read none of the
	-- ticked elixirs (none in the bags, the switch off a while, a read that
	-- threw) leaves keptLeft out of date: one elixir cancelled and another
	-- drunk in that gap would read, at the next reading, as the second knocking
	-- the first off, and the two would be kept as one for good.
	local keptRead = { walked = false }

	-- Up while every ticked elixir in the bags is on you, or the one it does not
	-- stack with is: a ticked one with none left in the bags holds nothing.
	-- Returns as ScanConsumable, the least time left, and a pair found not to
	-- stack, for the caller to note outside the guard.
	local function ScanKept(byId, ticks, now)
		local all, least, refused, counted = true, nil, false, false
		local came, gone
		for _, spell in ipairs(ticks) do
			local on, left = ScanConsumable(byId, KeptIds(spell), now)
			if on == nil then
				refused = true
				-- Not seen (Forever hides your auras in a fight): what changed
				-- meanwhile is no clash, so the next reading starts afresh.
				keptLeft[spell.key] = nil
			else
				local was = keptLeft[spell.key]
				if on then
					counted = true
					if left and (not least or left < least) then least = left end
					if was == false then
						keptCame[spell.key] = now
						came = spell
					end
				else
					if Known(spell) then
						counted = true
						all = false
					end
					if was and (type(was) ~= "number" or was - now > CLASH_SPARE) then
						keptGone[spell.key] = now
						gone = spell
					end
				end
				keptLeft[spell.key] = on and (left and now + left or true) or false
			end
		end
		keptRead.walked = true
		-- The pair: one came on now and another went within a moment of it.
		local a, b
		for _, spell in ipairs(ticks) do
			if came and spell ~= came and keptGone[spell.key] and now - keptGone[spell.key] <= CLASH_SECONDS then
				a, b = came, spell
			elseif gone and spell ~= gone and keptCame[spell.key] and now - keptCame[spell.key] <= CLASH_SECONDS
				and keptLeft[spell.key] then
				a, b = spell, gone
			end
		end
		if refused then return nil, nil, a, b end
		if not counted then return false, nil, a, b end
		return all, all and least or nil, a, b
	end

	local function ReadConsumable(family, now)
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		if type(byId) ~= "function" then return nil end
		local ticks = family.keep and ns.KeepTicks(family)
		if ticks then
			local ok, up, left, a, b = pcall(ScanKept, byId, ticks, now)
			if not ok then
				-- A read that threw saw nothing: the next starts afresh, as for
				-- one withheld (ScanKept).
				for key in pairs(keptLeft) do keptLeft[key] = nil end
				return nil
			end
			if a and b then ns.Guard("elixir clash", ns.NoteElixirClash, a, b) end
			return up, nil, left
		end
		local ok, up, left = pcall(ScanConsumable, byId, ns.ConsumableAuras(family), now)
		if not ok then return nil end
		return up, nil, left
	end

	-- Well Fed (Buffs.lua, FOOD) is an aura read by name: any of the many on a
	-- client answers to the client's own word for it, from one spell id of it,
	-- and the foods whose buff has another name by its id.
	-- true with its time left, false for none, nil for the client will not say.
	local wellFedName
	local function ReadWellFed(family, now)
		local api = C_UnitAuras
		local byName = api and api.GetAuraDataBySpellName
		if type(byName) ~= "function" then return nil end
		wellFedName = wellFedName or SpellNameFor(family.fed)
		if not wellFedName then return nil end
		local ok, aura = pcall(byName, "player", wellFedName)
		if not ok or Withheld(aura) then return nil end
		if type(aura) == "table" then return true, nil, Left(aura, now) end
		-- A food whose buff has a name of its own (Foods.lua's fourth field): by
		-- its id, the walk guarded once, as for a flask.
		local byId = api.GetUnitAuraBySpellID
		if family.fedAuras and type(byId) == "function" then
			local fine, up, left = pcall(ScanConsumable, byId, family.fedAuras, now)
			if not fine then return nil end
			if up ~= false then return up, nil, left end
		end
		if HiddenAura(family.fed) then return nil end
		return false
	end

	-- Well-Rested (Buffs.lua, REST) is one aura, read by its id: true with its
	-- time left, false for none, nil for the client will not say.
	local function ReadRested(family, now)
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		if type(byId) ~= "function" then return nil end
		local ok, aura = pcall(byId, "player", family.fed)
		if not ok or Withheld(aura) then return nil end
		if type(aura) == "table" then return true, nil, Left(aura, now) end
		if HiddenAura(family.fed) then return nil end
		return false
	end

	-- Whether the sleeping bag is busy: lying in it (its tracking aura on you,
	-- the minute before Well-Rested comes), or its use cooling down, the hour
	-- after the bag was laid down. Either way a press would do nothing.
	-- Asked only when Well-Rested is due.
	-- In the bag now: Unroll Bag mid-cast (up to fifteen seconds, and neither
	-- the aura nor the cooldown shows until it ends), or lying in it.
	local function InBag(family, spell)
		local casting = _G.UnitCastingInfo
		if type(casting) == "function" and plain((select(9, casting("player")))) == spell.ranks[1] then
			return true
		end
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		if type(byId) == "function" then
			local ok, aura = pcall(byId, "player", family.resting)
			if ok and type(aura) == "table" then return true end
			if ok and aura == nil and HiddenAura(family.resting) then return true end
			-- Forever marks it with an aura of its own, Resting (Buffs.lua,
			-- REST's `lying`), and leaves the tracking aura off you.
			if family.lying then
				local fine, lying = pcall(byId, "player", family.lying)
				if fine and type(lying) == "table" then return true end
			end
		end
		return false
	end

	local function BagBusy(family, spell)
		if InBag(family, spell) then return true end
		local cooldown = C_Container and C_Container.GetItemCooldown
		if type(cooldown) ~= "function" then cooldown = _G.GetItemCooldown end
		if type(cooldown) ~= "function" then return false end
		local ok, start, duration = pcall(cooldown, spell.item)
		-- A cooldown the client keeps secret is no answer: not offered over it.
		if ok and (Withheld(start) or Withheld(duration)) then return true end
		start, duration = ok and plain(start) or nil, ok and plain(duration) or nil
		-- More than a global cooldown's length still to run.
		return type(start) == "number" and type(duration) == "number" and start > 0 and duration > 2
			and start + duration - GetTime() > 0
	end

	-- Whether a meal is on: the aura of the spell a food's use casts ("Food",
	-- "Nutritious Food", "Nutritious Drink"), by name, since two foods use two
	-- spells. Asked only when Well Fed is due, so a prompt with it off pays
	-- nothing. The names are the table's, worked out once the client has them.
	local eatNames
	-- Whether the last verdict on food found a meal on (OwnVerdict): its end,
	-- without Well Fed, lets the press's block go.
	local mealOn = false
	local function Eating(family)
		local api = C_UnitAuras
		local byName = api and api.GetAuraDataBySpellName
		if type(byName) ~= "function" then return false end
		if not eatNames then
			local names, seen = {}, {}
			for _, spell in ipairs(family.spells) do
				local name = SpellNameFor(spell.ranks[1])
				if name and not seen[name] then
					seen[name] = true
					names[#names + 1] = name
				end
			end
			if #names == 0 then return false end
			eatNames = names
		end
		for _, name in ipairs(eatNames) do
			local ok, aura = pcall(byName, "player", name)
			-- This restricted aura read may throw or return a secret. Only a plain
			-- nil is absence; an unread answer must keep a second meal off.
			if not ok or Withheld(aura) then return true end
			if type(aura) == "table" then return true end
		end
		return false
	end

	-- Whether a meal is on, whichever family asks (the sleeping bag's use would
	-- stand you up from it).
	local function EatingNow()
		for _, each in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
			if each.food then return Eating(each) end
		end
		return false
	end

	-- A battleground match on Forever and retail hides your own auras, and a
	-- death takes every buff with it, so until you cast one of a family again, a
	-- refusal of it is read as missing (GitHub issue 29). `keeps` is a buff that
	-- outlasts death (throughDeath). Keys: "own:" .. family.key, or a class
	-- buff's key.
	do
		local death = { at = nil, cast = {} }
		function ns.NoteDeath(now) death.at = now; wipe(death.cast) end
		function ns.NoteCastSinceDeath(key) if death.at and key then death.cast[key] = true end end
		function ns.GoneWithDeath(key, keeps)
			return death.at ~= nil and not keeps and key ~= nil and not death.cast[key]
		end
	end

	-- Whether any of the family is up on you, and yours: true with the spell,
	-- its time left and the charges it has left (the aura's applications, for
	-- a charge shield), false for definitely none, nil for the client would not say
	-- (never a reason to offer). By the ids AND by the names of the ranks you
	-- know. The one found up is remembered for Automatic: the only place that is
	-- written.
	function ns.ReadOwnFamily(family)
		ownSeconds = nil
		if family.tracking then
			local list = TrackingList()
			if not list then return nil end
			-- A death drops your tracking, but the minimap's list can go on
			-- saying it is on (GitHub issue 55: Find Minerals not reminded
			-- after dying). Until the list changes once you are back up, or
			-- you cast it, it reads as off.
			if ns.GoneWithDeath("own:" .. family.key, family.throughDeath) then return false end
			for _, spell in ipairs(family.spells) do
				if Known(spell) then
					for _, id in ipairs(spell.ranks) do
						if list[id] == true then
							Remember(family, spell)
							return true, spell, nil
						end
					end
				end
			end
			return false
		end
		if family.food then local up, spell, left = ReadWellFed(family, GetTime()) if up == nil and ns.GoneWithDeath("own:" .. family.key, family.throughDeath) then return false end return up, spell, left end
		if family.rest then return ReadRested(family, GetTime()) end
		-- A companion pet: no aura, the journal's word or Manners' count (Companion.lua).
		if family.pet then
			return ns.ReadPet and ns.ReadPet(family) or false
		end
		if family.consumable then local up, spell, left = ReadConsumable(family, GetTime()) if up == nil and ns.GoneWithDeath("own:" .. family.key, family.throughDeath) then return false end return up, spell, left end
		if family.makes then return ReadMakes(family) end
		-- A healthstone to make: up while one is in the bags (no spell, no time).
		if family.holds then return ns.OwnHeldFirst(family) ~= nil end
		if family.imbue then return ReadImbue(family) end
		-- A stone, a poison, an oil or a lure: its hand carries an enchant or not.
		if family.enhance then return ReadImbue(family) end
		local now = GetTime()
		local api = C_UnitAuras
		local byId = api and api.GetUnitAuraBySpellID
		-- Every familiar, whether or not another of its scroll is in the bags:
		-- the one summoned is up all the same. No form read: it is no form.
		if family.scroll then
			if type(byId) ~= "function" then return nil end
			return ReadFamiliar(family, byId, now)
		end
		local form = ActiveForm()
		local formSpell = form and ns.OWN_BY_ID[form]
		if formSpell and formSpell.family == family then
			Remember(family, formSpell)
			return true, formSpell, nil
		end
		if type(byId) ~= "function" then return nil end
		local refused = false
		for _, spell in ipairs(family.spells) do
			if Known(spell) then
				for _, id in ipairs(spell.auraIds) do
					local ok, aura = pcall(byId, "player", id)
					if not ok or Withheld(aura) then
						refused = true
					elseif type(aura) == "table" and (FromYou(aura) ~= false
						-- Put on you by your own demon (Buffs.lua, byPet: Soul Link).
						or (spell.byPet and plain(aura.sourceUnit) == "pet")) then
						Remember(family, spell)
						return true, spell, Left(aura, now), plain(aura.applications)
					elseif aura == nil and not refused and HiddenAura(id) then
						refused = true
					end
				end
			end
		end
		local named, left, applications, nameRefused = ByName(family, now)
		if named then
			Remember(family, named)
			return true, named, left, applications
		end
		-- Somebody else's of a spell that fills the family whoever cast it
		-- (Buffs.lua, anyCaster): another shaman's Earth Shield, which any
		-- shield of yours would replace. Up whether or not you know the spell;
		-- never remembered, and no time left, so nothing tops it up either.
		for _, spell in ipairs(family.spells) do
			if spell.anyCaster then
				for _, id in ipairs(spell.auraIds) do
					local ok, aura = pcall(byId, "player", id)
					if not ok or Withheld(aura) then
						refused = true
					elseif type(aura) == "table" then
						return true, spell
					elseif aura == nil and not refused and HiddenAura(id) then
						refused = true
					end
				end
			end
		end
		if refused or nameRefused then
			if ns.GoneWithDeath("own:" .. family.key, family.throughDeath) then return false end
			return nil
		end
		return false
	end

	-- The client's word on whether it can be cast now: a druid in cat form,
	-- a priest in Shadowform or a mage out of mana is not reminded of a press
	-- that would fail. A client that will not say is taken at its word. A
	-- spell on a cooldown of its own (longer than the global one: a ward whose
	-- last cast broke early under damage) is not offered either: the press
	-- would be refused as not ready.
	local function Usable(spell)
		local info = caps.own and caps.own[spell.key]
		local id = info and info.topRank or spell.ranks[1]
		local check = C_Spell and C_Spell.IsSpellUsable
		if type(check) ~= "function" then check = _G.IsUsableSpell end
		if safecall(check, id) == false then return false end
		if ns.CoolingDown(id) then return false end
		return true
	end

	-- One family's answer, for the queue and for everything that explains it:
	-- the spell to offer (nil for none), the reading (true, false or nil),
	-- the time left for a top-up, and why nothing is offered, with the spell
	-- concerned where there is one:
	--   "off"       Don't remind me
	--   "unread"    the client would not say whether any of it is up
	--   "notank"    Automatic, for a tank's family, and you are not one
	--   "none"      Automatic has nothing it would pick
	--   "up"        one of it is up (and is no top-up)
	--   "tried"     pressed or skipped a moment ago
	--   "unusable"  the game says it cannot be cast now
	--   "mounted"   food or the sleeping bag, held back by Manners while mounted
	--   "bags"      a scroll: none of it in your bags
	--   "noweapon"  an imbue: there is no weapon in your main hand
	--   "level"     a scroll: your level is short of it
	--   "weapon"    an imbue: not for the weapon in your main hand
	--   "dungeon"   an oil, a stone or food, held to dungeons and raids, and you are not in one
	--   "maxlevel"  Well-Rested: you are at the level cap, with no experience to gain
	--   "resting"   Well-Rested: you lie in the sleeping bag, or it is cooling down
	--   "journal"   a companion pet: Manners brings one out of the journal itself
	--   "dismissed" a companion pet: you put it away, until you bring one out again
	--   "instance"  a companion pet: you are in a dungeon, raid, battleground or arena
	--   "petbusy"   a companion pet: dead, flying, in a vehicle, stealthed, casting, or just loaded in
	--   "petbattle" a companion pet: you are in a pet battle (Mists and retail)
	--   "refused"   a companion pet: the game would not let Manners use the journal
	--   "form"      a form (Moonkin Form), and you are in another
	--   "noshield"  it goes on a shield, and there is none in your off hand
	--   "reagent"   it uses up an item (a Soul Shard), and the bags hold none
	--   "dry"       one for the water alone (Unending Breath), and you are not swimming
	--   "grouped"   Dampen or Amplify Magic with its alone switch on, held back in a party or raid
	--   "nofoe"     Dampen, Amplify Magic or Ice Barrier, with no enemy near (ownBuffs.foeOnly)
	--   "battle"    a gathering tracking, and you are in a battleground or an arena
	--   "moving"    one cut short by moving (Buffs.lua, still), and you are moving or just stopped
	--   "rested"    food, a flask, an elixir or a scroll, with the sleeping bag first (ns.RestedComesFirst)
	-- Reminded only when none of the family is up; a timed buff (never a
	-- toggle) also when it runs low with top-ups on, as for anybody, and a
	-- charge shield (Buffs.lua, charges) down to its last few charges, which
	-- the first hits of the next pull would take: then the sixth return is
	-- the charges it has left. A top-up goes on with how long the buff lasts
	-- (nil when nobody knows), the lead that made it due and its kind, as
	-- the seventh to ninth returns (ns.LeadFor). `ctx` is the scan's: name,
	-- now, whenBuffed, refreshUnder.
	-- With "Sleeping bag before food and elixirs" on (ownBuffs.restedFirst):
	-- true while Well-Rested is switched on and the bag is due, held only by
	-- your moving, or you are in it now (Unroll Bag
	-- casting, or lying in the bag). Its cooldown alone holds nothing back.
	function ns.RestedComesFirst(ctx)
		local db = addon.db
		if not (db and db.profile.ownBuffs.restedFirst == true) then return false end
		for _, rest in ipairs(ns.KnownOwnFamilies()) do
			if rest.rest then
				local spell, _, _, why, held = ns.OwnVerdict(rest, ctx)
				if spell then return true end
				if why == "moving" then return true end
				-- "tried" is also a right-click that skipped the bag: then it is not first.
				if (why == "resting" or why == "tried") and held then return InBag(rest, held) end
				return false
			end
		end
		return false
	end

	function ns.OwnVerdict(family, ctx)
		local pick, spell = ns.OwnPick(family)
		if pick == "off" then return nil, nil, nil, "off" end
		-- For the water alone (Buffs.lua, `swimming`: Unending Breath on yourself):
		-- on dry land nothing is said about it, up or not, and nothing is read.
		if family.swimming and not Swimming(ctx.now or GetTime()) then return nil, nil, nil, "dry" end
		-- Tracking in a battleground or an arena: every death there drops it,
		-- and the reminder stood on the prompt ahead of the class's own buff
		-- after each one, for herbs and ore nobody gathers in a fight (a
		-- CurseForge report). Nothing is said about those there, on or off.
		-- A tracking to fight with is another matter: a hunter who picked
		-- Track Humanoids or Track Hidden, or had it on last under Automatic,
		-- wants it back after a death there more than anywhere.
		if family.tracking and ns.InBattleground() then
			local wanted = spell or ns.OwnAutoPick(family)
			if not wanted or ns.GATHERING[wanted.key] then return nil, nil, nil, "battle" end
		end
		-- Held to dungeons and raids by the player (Who to buff): out in the
		-- world there is nothing to say about it, up or not.
		if ns.OwnItemsWaitForDungeon(family)
			-- A battleground or an arena counts as one with Consumables there
			-- too ticked (Battle.lua); without it they wait there as well.
			and not ns.Battle.ItemsThere()
			and not InDungeon() then
			return nil, nil, nil, "dungeon"
		end
		-- A scroll picked above your level steps aside for Automatic while it
		-- has a scroll of the family you can use (see ns.OwnPick).
		if spell and spell.item then
			local level = plain(UnitLevel("player"))
			if type(level) == "number" and level < spell.level and ns.OwnAutoPick(family) then spell = nil end
		end
		local up, upSpell, left, charges = ns.ReadOwnFamily(family)
		if up == nil then return nil, nil, nil, "unread" end
		-- A form not up while the shapeshift bar names another (Buffs.lua, `form`):
		-- a druid in Cat or Travel Form took it on purpose.
		if family.form and not up and ActiveForm() ~= nil then return nil, up, nil, "form" end
		local seconds, lead, kind
		-- Scrolls Automatic found in the bags and none usable: why not, and which.
		local held, heldWhy
		if not spell then
			local why
			spell, why, held = ns.OwnAutoPick(family)
			if why == "notank" then return nil, up, nil, "notank" end
			heldWhy = why
		end
		-- Well-Rested in its last five minutes, with "Remind me before
		-- Well-Rested runs out" on (ownBuffs.restedEarly, asked for on
		-- CurseForge): the bag is offered as if it were gone, so a minute in it
		-- renews the two hours before they lapse. Not a top-up: nothing of the
		-- refresh rules (When I am already buffed) applies to it.
		if up and family.rest and type(left) == "number" and left <= 300
			and addon.db.profile.ownBuffs.restedEarly == true then
			up = false
		end
		if up then
			-- Down to its last charge (Lightning Shield, Shadowguard), or a
			-- quarter of them (Inner Fire's 20): only on a plain count.
			local spent = upSpell and upSpell.charges and type(charges) == "number" and charges >= 1
				and charges <= math.max(1, math.floor(upSpell.charges / 4))
			if not spent then charges = nil end
			-- How long it lasts and when a top-up is due: yours, so earlier than
			-- somebody else's (ns.OwnLead). Not for what you put on a weapon
			-- out of your bags while you are on your own: a stone or an oil
			-- renewed minutes before it ran out is a stone wasted, and nothing
			-- is waiting on it (a group is: the next pull).
			local topUps = ctx.whenBuffed == "refresh"
				and not (family.enhance and (plain(GetNumGroupMembers and GetNumGroupMembers()) or 0) <= 0)
			if topUps and left then
				seconds = ownSeconds or ns.OwnSeconds(upSpell)
				lead, kind = ns.OwnLead(ctx, seconds)
			end
			if family.toggle or not topUps
				or (not spent and (not left or left > lead)) then
				return nil, true, left, "up", upSpell
			end
			-- An oil, or an enchant no scroll makes, running low: nothing of
			-- yours tops it up, and the weapon is seen to until it runs out.
			if not upSpell then return nil, true, left, "up" end
			-- The top-up is of the one you are wearing, whatever the pick.
			spell = upSpell
			-- Of the enchant you are wearing, that is: a scroll that makes the
			-- same one (Spellbreak and Lesser Flame, Buffs.lua) tops it up when
			-- the one named has run out. The last Spellbreak used, and nothing
			-- was offered until the enchant wore off, with five Lesser Flames
			-- in the bags.
			if spell.item and spell.enchant and not ScrollReady(spell) then
				for _, twin in ipairs(family.spells) do
					if twin ~= spell and twin.enchant == spell.enchant and ScrollReady(twin) then
						spell = twin
						break
					end
				end
			end
		end
		-- A companion pet (Companion.lua), none out: what holds it back, then
		-- the journal, which Manners brings a pet out of itself with no press
		-- ("journal": nothing for the prompt), ahead of the bags. "refused": the
		-- game turned that away this session and the bags have none.
		if family.pet then
			if not ns.PetHold then return nil, up, nil, "instance", spell end
			local hold = ns.PetHold(ctx.now)
			if hold then return nil, up, nil, hold, spell end
			local journal, refused
			if ns.PetFromJournal then journal, refused = ns.PetFromJournal(family) end
			if journal then return nil, up, nil, "journal" end
			if refused and not spell then return nil, up, nil, refused end
		end
		-- Ticked under "Never remind me about": a pin, or the one you are
		-- wearing for a top-up, is no reason to bring it up.
		if spell and LeftOut(spell) then return nil, up, nil, "leftout", spell end
		-- Only spells Automatic never picks are known (a hunter with nothing
		-- but the Cheetah): nothing to remind you of.
		if not spell then
			if held and not up then return nil, up, nil, heldWhy, held end
			return nil, up, nil, "none"
		end
		-- Well Fed: not while a meal is on, which a second press with another food
		-- would cut short, nor mounted, where the use would only dismount you.
		if family.food then
			if Eating(family) then
				mealOn = true
				return nil, up, left, "tried", spell
			end
			-- The meal is over and no Well Fed came of it (you moved, stood up or
			-- were pulled into a fight): the press's retry block is let go, for
			-- every food of the family, so the reminder is back at once rather
			-- than after the cooldown (asked for on CurseForge).
			if mealOn then
				mealOn = false
				for _, each in ipairs(family.spells) do ns.ReleaseRetry(ctx.name, each.key) end
			end
			if type(_G.IsMounted) == "function" and plain(_G.IsMounted()) == true then
				return nil, up, left, "mounted", spell
			end
		end
		-- A flask, an elixir or a scroll: not mounted either, where the use would
		-- dismount you. The meal in progress is food's own rule: a second food
		-- would cut the first short, and none of these is food.
		if family.consumable and type(_G.IsMounted) == "function" and plain(_G.IsMounted()) == true then
			return nil, up, left, "mounted", spell
		end
		-- Well-Rested: experience, so nothing to gain at the level cap; not
		-- while you lie in the bag or it cools down, nor mounted.
		if family.rest then
			local level = plain(UnitLevel("player"))
			if type(level) == "number" and (level >= ns.MaxPlayerLevel() or ns.NoExperience(level)) then
				return nil, up, left, "maxlevel", spell
			end
			-- Nor while you eat: the use stands you up and the meal with it.
			if EatingNow() then return nil, up, left, "resting", spell end
			if BagBusy(family, spell) then return nil, up, left, "resting", spell end
			if type(_G.IsMounted) == "function" and plain(_G.IsMounted()) == true then
				return nil, up, left, "mounted", spell
			end
		end
		-- Not on the move (Buffs.lua, `still`; asked for on CurseForge): a food
		-- eaten running is thrown away, and a stone, an oil or anything else
		-- with a cast is cut short. It waits until you stand still.
		if CutByMoving(family, spell, ctx.now or GetTime()) then return nil, up, left, "moving", spell end
		if ns.IsBlocked(ctx.name, spell.key, ctx.now) then return nil, up, left, "tried", spell end
		-- Held to when you are alone by its own switch (Buffs.lua, `solo`: the
		-- key of it under ownBuffs), on, and you are in a group.
		if spell.solo and addon.db.profile.ownBuffs[spell.solo] ~= false
			and (plain(GetNumGroupMembers and GetNumGroupMembers()) or 0) > 0 then
			return nil, up, left, "grouped", spell
		end
		-- Held to when an enemy is near by its switch (Buffs.lua, `foe`):
		-- against nobody these only cost mana.
		if spell.foe and addon.db.profile.ownBuffs.foeOnly ~= false and not ns.EnemyNear() then
			return nil, up, left, "nofoe", spell
		end
		-- The hand an enhancement was just put on is busy until the cast is over
		-- (NoteScrollPress): nothing else is offered for it in the meantime.
		if spell.family.enhance and ns.HandBusy(spell.family.slot, ctx.now) then
			return nil, up, left, "tried", spell
		end
		-- The sleeping bag's own cast runs 15 seconds, past the retry block.
		if spell.family.rest and ns.HandBusy(spell.family.key, ctx.now) then
			return nil, up, left, "tried", spell
		end
		-- Food, a flask, an elixir or a scroll while the sleeping bag comes
		-- first (ownBuffs.restedFirst, asked for on CurseForge): it waits, so
		-- its minutes are not spent lying in the bag.
		if (family.consumable or family.food) and ns.RestedComesFirst(ctx) then
			return nil, up, left, "rested", spell
		end
		-- A scroll is used, not cast: the bags, your level and your weapon
		-- answer for it rather than the spellbook.
		if spell.item then
			local ready, why = ScrollReady(spell)
			if not ready then return nil, up, left, why, spell end
		elseif family.imbue and HandWeapon(family.slot or 16) == 20 then
			-- A weapon imbue, with a fishing pole (weapon subclass 20) in that
			-- hand: the game takes none on it (GitHub issue 56).
			return nil, up, left, "noweapon", spell
		elseif spell.needsWeapon and HandWeapon(family.slot or 16) == false then
			-- What goes on a weapon (Buffs.lua, `needsWeapon`), with none in that hand.
			return nil, up, left, "noweapon", spell
		elseif spell.shield and not HandShield(family.slot or 17) then
			-- What goes on a shield (Buffs.lua, `shield`), with none in that hand.
			return nil, up, left, "noshield", spell
		elseif family.reagent and ns.OwnReagentCount(family) <= 0 then
			-- A cast that uses up an item (Buffs.lua, reagent: a Soul Shard for
			-- a stone), with none in the bags.
			return nil, up, left, "reagent", spell
		elseif not Usable(spell) then
			return nil, up, left, "unusable", spell
		end
		return spell, up, up and left or nil, nil, nil, up and charges or nil, seconds, lead, kind
	end

	-- "The one you had up last", kept current whatever the queue is doing. The
	-- queue reads your families only when it could offer you one, so a fight, a
	-- city or an earlier family missing would leave Automatic on the aura of an
	-- hour ago: the paladin who switched to Concentration mid-fight and died
	-- would be reminded of Devotion. UNIT_AURA on you (Favours.lua) asks for one
	-- reading of each family on the next tick, which writes the memory
	-- (ReadOwnFamily); a refused reading writes nothing. Asked once at load too.
	ns.ownAurasChanged = true
	function ns.RememberOwnBuffs()
		ns.ownAurasChanged = false
		keptRead.walked = false
		for _, family in ipairs(ns.KnownOwnFamilies()) do ns.ReadOwnFamily(family) end
		-- The ticked elixirs went unread through a change of your auras: what
		-- was last read of them says nothing now, and the next reading starts
		-- afresh rather than seeing a pair that does not stack (ScanKept).
		if not keptRead.walked then
			for key in pairs(keptLeft) do keptLeft[key] = nil end
		end
	end
end

-- The one spell named as "the spell you are about to cast" (login line,
-- preview, Roll a few, {spell}, /manners look), so it must be one the queue
-- would really offer, or nil. hasMana is passed in so the caller can reuse it.
function ns.ResolveBuff(hasMana)
	local db = addon.db and addon.db.profile
	if not db then return nil end

	-- A pin is the only spell the walk considers, learned or not, so an
	-- unlearned pin names nothing rather than falling through to Automatic.
	local pinned = ns.PinnedBuff()
	if pinned then return ns.IsBuffKnown(pinned) and pinned or nil end

	-- The player's own order: the first of it the walk would offer, under the
	-- same switches (learned, switched on, not never-auto) and, as Automatic
	-- does, a spell only a mana user wants left to somebody who has mana.
	local walk, custom = ns.WalkBuffs()
	if custom then
		local skip = db.buff.skip
		for _, buff in ipairs(walk) do
			if ns.IsBuffKnown(buff) and not buff.neverAuto and not (skip and skip[buff.key])
				and not (buff.manaOnly and not hasMana) and not ns.OptedOut(buff, db.buff) then
				return buff
			end
		end
	end

	-- Kings first: what the walk offers ahead of the rest is the spell named,
	-- under the same switches as the walk (learned, switched on, not never-auto).
	if db.buff.kingsFirst == true then
		local strongest = ns.StrongestBuff()
		if strongest and ns.IsBuffKnown(strongest) and not strongest.neverAuto
			and not (db.buff.skip and db.buff.skip[strongest.key]) then
			return strongest
		end
	end

	-- The switches and the never-automatic rule apply here as in the walk.
	local auto = ns.CLASS_AUTO[playerClass]
	if auto then
		local key = hasMana and auto.mana or auto.other
		local buff = ns.FindBuff(playerClass, key)
		if buff and ns.IsBuffKnown(buff) and not buff.neverAuto
			and not (db.buff.skip and db.buff.skip[key]) then
			return buff
		end
	end

	return FirstKnownBuff()
end

-- Why ResolveBuff has nothing to name, said as the setting that decides it, so
-- a priest with every spell switched off is not sent to a trainer.
function ns.NothingToCast()
	local pinned = ns.PinnedBuff()
	if pinned and not ns.IsBuffKnown(pinned) then
		return L["%s is pinned and not learned on this character"]:format(ns.BuffName(pinned))
	end
	if not caps.anyKnown then return L["no buff learned"] end
	local db = addon.db and addon.db.profile
	local skip = db and db.buff and db.buff.skip
	for _, buff in ipairs(ns.GetClassBuffs(playerClass) or {}) do
		-- Learned, switched on and still not chosen: a spell Automatic never
		-- reaches for, which is not a switch anybody can find turned off.
		if ns.IsBuffKnown(buff) and not (skip and skip[buff.key]) and not ns.OptedOut(buff, db and db.buff) then
			return L["Automatic never offers %s"]:format(ns.BuffName(buff))
		end
	end
	return L["every spell you know is switched off under Who to buff"]
end

-- Whether the buff walk reads ns.lastGave back for this character. Not for a
-- paladin, deliberately: blessings overwrite each other, so rotating takes away
-- what the last click gave. Nothing may write ns.lastGave for them either.
function ns.RotatesBuffs()
	return not ns.EXCLUSIVE_BUFFS[playerClass]
end

-- Whether a gamepad is switched on, by the client's word. Manners opens none
-- of the client's own menus while it is (Options/Launcher.lua and the options
-- window's menus): the client's gamepad code takes the menu's frames, which an
-- addon filled, as tainted, and its protected SetPreferredGamepadInteractTarget
-- is refused when the menu closes (issue #6). Asked at a click, never on a scan.
function ns.GamepadActive()
	local pad = _G.C_GamePad
	local enabled = pad and pad.IsEnabled
	if type(enabled) ~= "function" then return false end
	return ns.safecall(enabled) == true
end

---------------------------------------------------------------------------
-- shared state
---------------------------------------------------------------------------

-- Nameplate tokens come from NAME_PLATE_UNIT_ADDED rather than off the frames,
-- because namePlateUnitToken read from a frame is a secret value here.
ns.nameplateUnits = {}

---------------------------------------------------------------------------
-- unit inspection
---------------------------------------------------------------------------

-- auraCache[guid][buffKey] = { at, has, expires, mine, over, src, trustedTo }, swept
-- periodically
-- because a city puts hundreds of players through here. Keyed by player so
-- UNIT_AURA, the hot path, forgets a whole player in one assignment; the count
-- is of players.
local auraCache = {}
local auraCacheCount = 0

local function ForgetUnitAuras(guid)
	if not guid or not auraCache[guid] then return end
	auraCache[guid] = nil
	auraCacheCount = auraCacheCount - 1
end
ns.ForgetUnitAuras = ForgetUnitAuras

-- Every answer held, when a probe (ProbeCapabilities) runs: which ids are
-- secret may change with it, and an answer read under the last probe would
-- stand for up to three seconds under the next. A buff the probe made in a
-- fight took for secret (probeHidden) is still read through the cache, so a
-- reading from before the probe would pass for a verdict on somebody nobody
-- can read now.
function ns.ForgetAuraCache()
	wipe(auraCache)
	auraCacheCount = 0
end

-- How long a reading is trusted before the client is asked again. A refusal
-- in the first seconds after a fight is kept a third as long: the client stops
-- withholding a few moments after a fight, and somebody covered was offered as
-- "unverified" for the three seconds a refusal from the fight's last scan lived
-- on. Any other refusal is kept as long as a reading: one that never changes (an
-- id declared secret) was asked three times as often for nothing. Fixed as the
-- answer is written (trustedTo, in UnitHasBuff), not as it is read: an answer
-- written in those seconds is not trusted past them (UNVERIFIED_SECONDS).
local READING_SECONDS = 3
local REFUSAL_SECONDS = 1

-- The seconds after a fight the client may go on withholding: a refusal then is
-- asked again sooner (REFUSAL_SECONDS), what was last read worn still answers it
-- (lastWorn), and nobody is offered on it (Queue.lua).
ns.UNVERIFIED_SECONDS = 5

local function JustAfterFight(now)
	local ended = ns.fightEndedAt
	return ended ~= nil and now - ended < ns.UNVERIFIED_SECONDS
end

-- A refusal at the edge of a fight (Queue.lua): the seconds after one
-- (Core.lua JustAfterFight), the pull's own repaint (PLAYER_REGEN_DISABLED, before the
-- lockdown: what it arms is frozen for the fight), or you or the one read
-- already in a fight the client marks, ahead of the lockdown or after it: a
-- hunter pulls first and leaves last. The client withholds other people's
-- auras there and answers again a moment on, so nobody is offered on it. In
-- the lockdown itself nothing built is armed, and the walk is left as it was.
function ns.AtFightEdge(now, unit)
	if JustAfterFight(now) then return true end
	if InCombatLockdown() then return false end
	local P = ns.Prompt
	if P and P.armedForFight == true then return true end
	local fighting = _G.UnitAffectingCombat
	if type(fighting) ~= "function" then return false end
	if plain(fighting("player")) == true then return true end
	return type(unit) == "string" and plain(fighting(unit)) == true
end

-- lastWorn[guid][buffKey] = { id, expires, mine, over }: the last time somebody's
-- buff was read on them with its timer, and which of its ids, outliving the cache
-- and UNIT_AURA. In a fight and the few seconds after it (JustAfterFight), a
-- refusal of that very id answers what that reading said, the time left counting
-- down (UnitHasBuff): a fight refuses every reading, and the passer-by read with
-- forty minutes of Intellect was offered it again, "unverified", on the first
-- scan after. It only holds an offer back, never makes one (Queue.lua). Any other
-- answer -- not worn, worn with no timer to trust, that id read and not found
-- while another is refused -- drops it, and so does seeing them dead (their
-- buffs went with them).
local lastWorn = {}
local lastWornCount = 0
local lastWornSweep = 0

local function ForgetWorn(guid, key)
	local perUnit = lastWorn[guid]
	if not (perUnit and perUnit[key]) then return end
	perUnit[key] = nil
	if next(perUnit) == nil then
		lastWorn[guid] = nil
		lastWornCount = lastWornCount - 1
	end
end

-- Everything last read worn on somebody (IsBuffableUnit, on seeing them dead).
local function ForgetAllWorn(guid)
	if not (guid and lastWorn[guid]) then return end
	lastWorn[guid] = nil
	lastWornCount = lastWornCount - 1
end

local lastSweep = 0

local function SweepAuraCache(now)
	-- What was last read worn and has run out since goes, every half minute at
	-- most, in a city or not.
	if lastWornCount > 0 and (now - lastWornSweep) >= 30 then
		lastWornSweep = now
		for guid, perUnit in pairs(lastWorn) do
			for key, worn in pairs(perUnit) do
				if worn.expires <= now then ForgetWorn(guid, key) end
			end
		end
	end

	if auraCacheCount < 400 then return end
	-- A big table stays big in a city, so the sweep is also rate-limited.
	if (now - lastSweep) < 10 then return end
	lastSweep = now

	for guid, perUnit in pairs(auraCache) do
		local newest
		for _, entry in pairs(perUnit) do
			if not newest or entry.at > newest then newest = entry.at end
		end
		if not newest or (now - newest) > 10 then ForgetUnitAuras(guid) end
	end
end

-- The reads UnitHasBuff may ask of one unit, taken together: a buff has up to
-- eight ids and a stranger usually wears none, so one protected call apiece was
-- most of the scan's pcalls. The answers wait in auraReads by position in the
-- id list, the first auraTaken positions of it; the loop there takes them, and
-- asks any position past that on the spot, protected, as every id once was. It
-- stops where the loop does (the first aura it can read), and a read that
-- throws leaves the positions before it taken and the rest to the loop, which
-- reads the one that threw as a refusal without asking it again (it would
-- throw again, at a cost of a failure each). A position the loop's own
-- secrecy test skips is never read here or there. A buff with blockers
-- (Buffs.lua) has them after its own ids in the list handed in (readIds): the
-- loop stops at its own, and what comes after is read in UnitHasBuff.
local auraReads, auraTaken = {}, 0
local function PrefetchAuras(unit, ids, secrecy)
	auraTaken = 0
	local read = C_UnitAuras.GetUnitAuraBySpellID
	for index, id in ipairs(ids) do
		if secrecy[id] ~= true then
			local aura = read(unit, id)
			auraReads[index] = aura
			auraTaken = index
			if not (issecretvalue and issecretvalue(aura)) and type(aura) == "table" then return end
		end
	end
end

-- The fight is over: what it refused says nothing about now. Refusals are
-- dropped from the cache, so the next scan asks the client again at once
-- rather than up to three seconds on; so is the last reading standing in for
-- one ("kept"), a refusal all the same. The moment is kept for the wait before
-- an unverified offer (UNVERIFIED_SECONDS, JustAfterFight).
function ns.ForgetRefusals()
	ns.fightEndedAt = GetTime()
	for guid, perUnit in pairs(auraCache) do
		for key, entry in pairs(perUnit) do
			if entry.has == nil or entry.src == "kept" then perUnit[key] = nil end
		end
		if next(perUnit) == nil then ForgetUnitAuras(guid) end
	end
end

-- The best rank of `buff` you know that your cast lands on somebody of `level`
-- (the game lands the best rank you know up to ten levels above theirs): its
-- id, or nil when none is known or none is within reach. The test UnitHasBuff
-- makes of a rank worn, below, asks the same of the same ranks. Only a rank
-- you know (ProbeBuff, ranksKnown): one skipped at the trainer is no rank to
-- name, and "/cast Power Word: Fortitude(Rank 4)" without it casts nothing
-- (GitHub issue 42). An answer with no list says nothing against any rank.
local function LandingRank(buff, info, level)
	local best = ns.RankLevel(info.topRank)
	if not best then return nil end
	local reach, landing, landed = math.min(best, level + 10), nil, nil
	local known = info.ranksKnown
	for _, rank in ipairs(buff.ranks) do
		local at = (not known or known[rank]) and ns.RankLevel(rank)
		if at and at <= reach and (not landing or at > landing) then landing, landed = at, rank end
	end
	return landed
end
ns.LandingRank = LandingRank

-- What a camping buff is worth on somebody of `level` (Buffs.lua, statTiers:
-- `tiers` is { { below this level, worth }, ... }, `top` what it gives from the
-- last tier up). The aura's own first point where the client hands it over;
-- else the tier its text documents for their level; nil with no level to go by,
-- and then it holds nothing off. On ns: the main chunk has no local to spare.
function ns.CampWorth(tiers, top, aura, level)
	if type(aura) == "table" and not (issecretvalue and issecretvalue(aura)) then
		local points = plain(aura.points)
		local own = type(points) == "table" and plain(points[1]) or nil
		if type(own) == "number" and own > 0 then return own end
	end
	if type(level) ~= "number" then return nil end
	for _, tier in ipairs(tiers) do
		if level < tier[1] then return tier[2] end
	end
	return top
end

-- Returns has, secondsRemaining, mine, over, seconds. `has` is nil when the client
-- refuses any one of the buff's ids (the hidden one may be the one they wear);
-- `secondsRemaining` is nil when the timer is unreadable, not "about to expire";
-- `mine` is nil when the aura names nobody we can read; `over` is true when
-- they wear a rank above the one your cast would land, which the game refuses
-- to put over it, or a scroll that gives as much of the same stat (Buffs.lua,
-- `blockers`: then `has` is true with no timer, `mine` false); `seconds` is how
-- long that aura lasts in all, the aura's own `duration` where the client says
-- it, else the table's for the id found (Buffs.lua), nil when neither does:
-- what a top-up's lead is worked out from.
local function UnitHasBuff(unit, buff, guid)
	local info = ns.BuffInfo(buff)
	-- A buff nothing can read gives no answer. One a probe made in a fight took
	-- for secret (probeHidden) goes on to the account below: the ids it refuses
	-- are withheld, and what was last read worn answers them.
	if not info or not (info.readable or info.probeHidden) then return nil, nil end

	local now = GetTime()
	local perUnit = guid and auraCache[guid]
	local cached = perUnit and perUnit[buff.key]
	if cached and now < cached.trustedTo then
		return cached.has, cached.expires and (cached.expires - now) or nil, cached.mine, cached.over, cached.duration
	end

	-- Refusals (an id declared secret, a read that throws or comes back secret,
	-- an empty read of an id the client hides just now) are counted, not read as
	-- absence: BuildQueue promotes a target over a debt on a definite no, and the
	-- prompt drops its unverified wording. `withheld` when the client may answer
	-- a moment on: a read refused as it was made, an empty read of an id it hides
	-- just now, or an id declared secret by a probe made while it withheld
	-- (probedInFight). `keptRefused` when the id last read worn (lastWorn) is
	-- among the refused.
	local wornBy = guid and lastWorn[guid]
	local kept = wornBy and wornBy[buff.key]
	local has, expires, mine, over, refused = false, nil, nil, nil, false
	local withheld, keptRefused, found = false, false, nil
	local duration
	local threw = not pcall(PrefetchAuras, unit, buff.readIds or buff.auraIds, info.secrecy)
	for index, id in ipairs(buff.auraIds) do
		if info.secrecy[id] == true then
			refused = true
		else
			local ok, aura = true, auraReads[index]
			if index > auraTaken then
				if threw then
					-- The read the prefetch threw at, the first not taken: a
					-- refusal, and not asked again.
					threw, ok, aura = false, false, nil
				else
					ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
				end
			end
			if not ok or (issecretvalue and issecretvalue(aura)) then
				refused = true
				withheld = true
				if kept and kept.id == id then keptRefused = true end
			elseif aura == nil then
				-- An aura the client keeps secret just now reads as nothing, and
				-- the probe's note predates a match or key that began since:
				-- asked at read time, as the own-buff families do (HiddenAura).
				local secrets = C_Secrets
				local ask = secrets and secrets.ShouldSpellAuraBeSecret
				if type(ask) == "function" and plain(ask(id)) == true then
					refused = true
					withheld = true
					if kept and kept.id == id then keptRefused = true end
				end
			elseif type(aura) == "table" then
				has = true
				found = id
				local expiration = plain(aura.expirationTime)
				if type(expiration) == "number" and expiration > 0 then expires = expiration end
				local length = plain(aura.duration)
				if type(length) == "number" and length > 0 then duration = length end
				-- Whose it is, for a paladin's blessings. isFromPlayerOrPlayerPet
				-- is true for any player's aura, so only a readable token answers.
				local source = plain(aura.sourceUnit)
				if type(source) == "string" then
					-- Direct: a client-written token, which UnitIsUnit never throws on.
					local same = plain(UnitIsUnit(source, "player"))
					if same ~= nil then mine = same == true end
					if same == false and buff.pet and plain(UnitIsUnit(source, "pet")) == true then mine = true end
					-- Named as the caster on somebody else: this client says so
					-- for your casts, as WoW Forever does.
					if same == true and plain(UnitIsUnit(unit, "player")) == false then ns.namesYourCasts = true end
				elseif ns.namesYourCasts and ns.EXCLUSIVE_BUFFS[playerClass]
					and not (issecretvalue and issecretvalue(aura.sourceUnit)) then
					-- A client that names you on your casts and names nobody on
					-- this one: another paladin's Kings, out of reach of a unit
					-- token. Theirs, so Might or Wisdom can go on beside it.
					-- Until the client has named you once it still counts as
					-- yours, so your own blessing is never walked over.
					mine = false
				end
				-- Another class's of the same kind (Buffs.lua, alike) is never
				-- our cast, whoever the client names or does not: a paladin
				-- walks on to Might, not stopping at Kings as if it were his.
				if buff.alikeIds and buff.alikeIds[id] then mine = false end
				-- A rank below the one your cast would land on them covers
				-- nothing: a level-60 wearing a low player's +10 Stamina for an
				-- hour, never offered the +70. The game lands the best rank you
				-- know up to ten levels above theirs. Ranks here (a group version
				-- further down); a level that cannot be read tests nothing. A rank
				-- above it covers them and is more: yours on top is refused ("A
				-- more powerful spell is already active"), so it is no refresh
				-- for a debt or a top-up to offer. Only one their level allows:
				-- a rank past their reach is a reading no cast makes, and
				-- tests nothing.
				local worn = ns.RankLevel(id)
				local level = worn and plain(UnitLevel(unit))
				local best = level and ns.RankLevel(info.topRank)
				if type(level) == "number" and level > 0 and best then
					local reach, landing = math.min(best, level + 10), nil
					local isRank = false
					for _, rank in ipairs(buff.ranks) do
						if rank == id then isRank = true end
						local at = ns.RankLevel(rank)
						if at and at <= reach and (not landing or at > landing) then landing = at end
					end
					if isRank and landing and worn < landing then has, expires, mine = false, nil, nil end
					if isRank and landing and worn > landing and worn <= level + 10 then over = true end
					-- A group version worn (Buffs.lua, `group`, its level in
					-- RANK_LEVEL) covers them whatever its rank (GitHub issue
					-- 83). The first Gift of the Wild on a level 60 is an hour
					-- of nearly the seventh Mark's numbers, longer than any
					-- single cast, so a single Mark or a fresh Gift over it is
					-- no favour; above both your landing rank and your own
					-- group cast it is "over", as a rank is. Only for a buff
					-- with ranks to weigh it by: Kings and Salvation have one.
					local isGroup = false
					if not isRank and landing and #buff.ranks > 1 then
						for _, version in ipairs(buff.group or {}) do
							if version == id then isGroup = true end
						end
					end
					if isGroup then
						local own = info.groupRank and ns.RankLevel(info.groupRank) or nil
						if worn > landing and worn > (own or 0) and worn <= level + 10 then
							over = true
						end
					end
				end
				break
			end
		end
	end

	-- Not worn, and something else may be worn that the game compares with it
	-- (Buffs.lua, `blockers`): a Scroll of Intellect on somebody lacking Arcane
	-- Intellect. Yours is refused over one worth as much as the rank it would
	-- land on them (the same landing as the rank test above), so they are
	-- covered, and the cast is no favour's repayment ("over"); one worth less
	-- is cast over as ever. The blockers follow the buff's own ids in the one
	-- batched read (buff.readIds), strongest first and stopping at the first
	-- found, so a buff that is worn never reads them and one that is not pays
	-- reads and no call of its own; and what they read says nothing until one is
	-- found or withheld, when the level of the target (and so the rank that
	-- lands) is asked for the first time. One worth less than what lands, and
	-- every one after it, is not weighed. A blocker the client will not let us
	-- read, worth that much, leaves the answer open as one of the buff's own
	-- ids does; a level it will not give tests nothing.
	local blockerIds = buff.blockerIds
	if blockerIds and not has and not refused then
		local first, landing = #buff.auraIds, false
		for index, id in ipairs(blockerIds) do
			local at = first + index
			local seen, aura = false, nil
			if info.secrecy[id] == true then
				seen = true
			elseif at > auraTaken then
				-- The read that threw, not asked again; any other position
				-- past the ones taken is after a find, or never reached.
				if threw then seen, threw = true, false end
			else
				aura = auraReads[at]
				seen = (issecretvalue and issecretvalue(aura)) or (type(aura) == "table")
			end
			-- A camping buff (Buffs.lua, statTiers: WoW Forever's Boosted
			-- Stamina, Intellect and Spirit) is weighed here, by what it is
			-- worth on somebody of their level (ns.CampWorth), and then set
			-- aside: worth less than what lands, it is cast over, and a scroll
			-- listed after it is still weighed, where a scroll worth less ends
			-- the weighing (the scrolls are listed strongest first; this is
			-- first of all by what it gives a level 60).
			-- Boosted Stamina, Intellect and Spirit are hidden like Boosted
			-- Stats (issue 20, SpellMisc Attributes_0 0x80), so Camp Benefits'
			-- tooltip line for the feature is read instead: the same rule for
			-- you and for others.
			local camp = nil
			local feature = not seen and info.secrecy[id] ~= true and ns.CAMP_FEATURE[id]
			if feature then
				camp = ns.CampBenefitsAura(unit, feature)
				if camp then seen = true end
			end
			local tiers = seen and ns.STAT_TIERS[id]
			if tiers then
				local level = plain(UnitLevel(unit))
				if type(level) ~= "number" or level < 1 then level = nil end
				if landing == false then
					local landed = level and LandingRank(buff, info, level)
					landing = landed and ns.STAT_VALUE[landed] or nil
				end
				-- (Camp Benefits' own points are not the feature's: by level.)
				local worth = ns.CampWorth(tiers, ns.STAT_VALUE[id], not camp and aura or nil, level)
				-- "Don't cast over a campsite's Boosted buffs" (buff.spareCamp):
				-- worn at all, it holds yours off, whatever it is worth.
				local spare = addon.db and addon.db.profile.buff.spareCamp == true
				if spare or (landing and worth and worth >= landing) then
					local wearing = camp or aura
					if not (issecretvalue and issecretvalue(wearing)) and type(wearing) == "table" then
						has, over, mine = true, true, false
						break
					end
					refused = true
					if info.secrecy[id] ~= true then withheld = true end
				end
				seen = false
			end
			if seen then
				if landing == false then
					local level = plain(UnitLevel(unit))
					local landed = type(level) == "number" and level > 0 and LandingRank(buff, info, level)
					landing = landed and ns.STAT_VALUE[landed] or nil
				end
				local value = ns.STAT_VALUE[id]
				if not (landing and value and value >= landing) then break end
				if not (issecretvalue and issecretvalue(aura)) and type(aura) == "table" then
					has, over, mine = true, true, false
					break
				end
				refused = true
				if info.secrecy[id] ~= true then withheld = true end
			end
			if at > auraTaken and not seen then break end
		end
	end
	if not has and refused then has = nil end
	-- What does not cover them has no length either (the rank test above).
	if not has then duration = nil end
	-- A length the client did not say is the table's, for the id found.
	if has and expires and not duration then
		local listed = ns.SPELL_SECONDS[found]
		if listed and listed > 0 then duration = listed end
	end
	-- An id declared secret: withheld when the probe that said so was made while
	-- the client withheld, and the id last read worn may be one.
	if refused and caps.probedInFight then withheld = true end
	if kept and info.secrecy[kept.id] == true then keptRefused = true end

	-- What was last read worn, kept past the cache (see lastWorn): written on
	-- a reading with a timer, read on a refusal of that same id while that timer
	-- runs, in a fight or just after it. `src` says so to the walk.
	local src = withheld and has == nil and "withheld" or nil
	if guid then
		if has and expires then
			if not wornBy then
				wornBy = {}
				lastWorn[guid] = wornBy
				lastWornCount = lastWornCount + 1
			end
			if kept then
				kept.id, kept.expires, kept.mine, kept.over = found, expires, mine, over
			else
				wornBy[buff.key] = { id = found, expires = expires, mine = mine, over = over }
			end
		elseif kept then
			if has == nil and keptRefused and kept.expires > now then
				-- Out of a fight the refusal stands, and the reading waits for the next.
				if InCombatLockdown() or JustAfterFight(now) then
					has, expires, mine, over = true, kept.expires, kept.mine, kept.over
					local listed = ns.SPELL_SECONDS[kept.id]
					duration = listed and listed > 0 and listed or nil
					src = "kept"
				end
			else
				ForgetWorn(guid, buff.key)
			end
		end
	end

	-- Negative answers are cached too (a refusal as nil), or the walk re-reads
	-- every buff for every person on every tick.
	if guid then
		if not perUnit then
			perUnit = {}
			auraCache[guid] = perUnit
			auraCacheCount = auraCacheCount + 1
		end
		-- When it stops being trusted, fixed now (READING_SECONDS): a refusal
		-- written in the first seconds after a fight, REFUSAL_SECONDS, and
		-- nothing written in them past them, or a refusal or a reading kept
		-- from the fight would stand a moment into the time the client answers
		-- for itself. In a fight, as ever, three seconds.
		local trustedTo = now + READING_SECONDS
		if JustAfterFight(now) and not InCombatLockdown() then
			if has == nil then trustedTo = now + REFUSAL_SECONDS end
			local windowEnds = ns.fightEndedAt + ns.UNVERIFIED_SECONDS
			if trustedTo > windowEnds then trustedTo = windowEnds end
		end
		-- A stale reading is rewritten in place: nothing else holds one, and a
		-- crowd turns them all over every three seconds.
		if cached then
			cached.at, cached.has, cached.expires, cached.mine = now, has, expires, mine
			cached.over = over
			cached.duration = duration
			cached.src = src
			cached.trustedTo = trustedTo
		else
			perUnit[buff.key] = { at = now, has = has, expires = expires, mine = mine, over = over, src = src,
				trustedTo = trustedTo, duration = duration }
		end
	end
	return has, expires and (expires - now) or nil, mine, over, duration
end
ns.UnitHasBuff = UnitHasBuff

-- What the last answer about somebody's buff rests on, for the walk (Queue.lua):
-- "kept" when what was last read worn stood in for a refusal (lastWorn),
-- "withheld" when the client refused a reading it may give a moment on, nil for
-- anything else, a reading or a refusal that will not change.
function ns.ReadingSource(guid, key)
	local perUnit = guid and auraCache[guid]
	local entry = perUnit and perUnit[key]
	if not entry or GetTime() >= entry.trustedTo then return nil end
	return entry.src
end

-- Classes that have a mana bar, for when the client will not tell us a unit's
-- power (always, on the tokenless owed path). Monk and evoker have one; death
-- knight and demon hunter do not.
local MANA_CLASSES = {
	MAGE = true, PRIEST = true, WARLOCK = true,
	DRUID = true, PALADIN = true, HUNTER = true, SHAMAN = true,
	MONK = true, EVOKER = true,
}
-- Retail hunters have Focus and no mana bar (ChrClasses.DisplayPower 2, build
-- 12.1.0.69933), where a vanilla hunter has mana. Mists hunters use Focus too.
-- A monk stays, though his class's DisplayPower is Energy (3): a Mistweaver is
-- an Intellect healer with mana (ChrSpecialization 270), and the class cannot
-- say which spec passes by.
local flavour = ns.Flavour and ns.Flavour.flavour
if flavour == "mists" or flavour == "mainline" then MANA_CLASSES.HUNTER = nil end
ns.MANA_CLASSES = MANA_CLASSES
-- The classes a melee blessing does nothing for (Buffs.lua, meleeOnly).
ns.CASTER_CLASSES = { MAGE = true, WARLOCK = true, PRIEST = true }

-- Returns true, false, or nil for "cannot tell". UnitPowerMax is a secret value
-- for players outside your group here; class is not, so it answers instead.
local function UnitHasMana(unit)
	local maxMana = plain(UnitPowerMax(unit, MANA))
	if maxMana ~= nil then return maxMana > 0 end

	local class = plain(select(2, UnitClass(unit)))
	if class then return MANA_CLASSES[class] == true end

	return nil
end
ns.UnitHasMana = UnitHasMana

-- Returns ok and, when ok is false, whether the rejection was about the person
-- rather than the token: dead, hostile, offline or too low is a judgement the
-- tokenless owed fallback has to honour too, while "no such unit" or "that is
-- you" says nothing about anybody. Only the first return may be tested for
-- truth; the second is advisory.
--
-- `pet` asks it of a group member's pet (Queue.lua, IterateUnits, with "My
-- group's pets too" on): no player then, and never your own pet, which a raid
-- lists among its pets as it lists you among its members. `stray` asks it of
-- a passer-by's pet, whose owner is not known (no vehicle test then; Queue.lua,
-- visit, issue 98). Every other test
-- stands for a pet as for a person: dead, not yours to help, too low.
local function IsBuffableUnit(unit, f, pet, stray)
	local eligible, reason, person = ns.ContextTarget("buff", unit, false, pet ~= nil or stray == true, pet,
		f and f.minLevel)
	if not eligible then
		if reason ~= "dead" then
			return false, person == true
		end
		-- Their buffs went with them: what was last read worn says nothing now.
		local guid = plain(UnitGUID(unit))
		ForgetAllWorn(guid)
		-- And a cast of yours noted before this no longer covers a hidden reading.
		if ns.NoteSeenDead then ns.NoteSeenDead(guid, GetTime()) end
		-- And the scan's dead are Resurrect.lua's to look at, while it is listening.
		if ns.deadSeen then ns.deadSeen[#ns.deadSeen + 1] = unit end
		return false, true
	end
	return true
end
ns.IsBuffableUnit = IsBuffableUnit

-- nil means "could not tell", which we treat as worth offering rather than
-- silently dropping somebody who is probably standing right next to you.
local function InRange(unit, buff)
	local info = ns.BuffInfo(buff)
	local name = ns.BuffName(buff)

	-- By id first: a name must be resolved against the spellbook, which this
	-- client is unreliable about. Direct calls, each handed only the types it
	-- takes, so neither throws; asked of every person on every scan.
	local spells = C_Spell
	local byId = type(spells) == "table" and spells.IsSpellInRange or nil
	if type(byId) ~= "function" then byId = nil end
	local byName = _G.IsSpellInRange
	if type(byName) ~= "function" then byName = nil end
	local r
	if byId and info and type(info.topRank) == "number" then
		r = plain(byId(info.topRank, unit))
	end
	if type(name) == "string" then
		if r == nil and byId then r = plain(byId(name, unit)) end
		if r == nil and byName then r = plain(byName(name, unit)) end
	end
	if r == nil then return nil end
	return (r == true or r == 1)
end
ns.InRange = InRange

-- The raid subgroup (1-8) a unit is in, or nil where nothing says. A raid
-- token's number is its place on the roster; any other token asks UnitInRaid.
-- A party-wide spell reaches the target's own subgroup of a raid and nobody
-- else in it, and "Raid groups I buff" goes by it too. The roster is handed a
-- plain number, so it is called directly. On ns alone (Queue.lua and
-- GroupBuffs.lua take it from there) to spare a main-chunk local.
function ns.RaidSubgroup(unit)
	local index = tonumber(unit:match("^raid(%d+)$"))
	if not index then
		-- UnitInRaid answers with the 1-based GetRaidRosterInfo index.
		local r = plain(UnitInRaid and UnitInRaid(unit))
		index = type(r) == "number" and r or nil
	end
	if type(index) ~= "number" then return nil end
	local roster = _G.GetRaidRosterInfo
	if type(roster) ~= "function" then return nil end
	local _, _, subgroup = roster(index)
	subgroup = plain(subgroup)
	if type(subgroup) ~= "number" then return nil end
	return subgroup
end

-- Whether a partyOnly buff the player casts reaches this unit. In a raid a
-- vanilla shout reaches only the caster's subgroup (ns.PARTY_IS_SUBGROUP; later
-- flavours made it raid-wide): UnitInSubgroup where the client has it, as the
-- Camelot class-buff reminder uses, else the raid roster. `inRaid` is the
-- scan's reading of IsInRaid; nil asks here.
local function SameParty(unit, inRaid)
	if not unit then return false end
	if inRaid == nil then inRaid = plain(IsInRaid and IsInRaid()) == true end
	if not inRaid then
		return plain(UnitInParty and UnitInParty(unit)) == true
	end
	if not ns.PARTY_IS_SUBGROUP then
		return type(plain(UnitInRaid and UnitInRaid(unit))) == "number"
	end
	if type(_G.UnitInSubgroup) == "function" then
		return plain(_G.UnitInSubgroup(unit)) == true
	end
	local theirs, ours = ns.RaidSubgroup(unit), ns.RaidSubgroup("player")
	return theirs ~= nil and theirs == ours
end
ns.SameParty = SameParty

-- Whether a shout would reach this unit: true, false, or nil for nothing could
-- tell. InRange cannot answer it: a self-cast spell has no range to anybody.
--
-- The follow prompt (CheckInteractDistance 4, about 28 yards) first, where a
-- refusal stays a refusal; LibRangeCheck after it, and only to say yes within
-- 30 yards, since its "far" can be a refusal in disguise (DirectCheck). Both
-- are looser than a shout on purpose: they stop the sixty-yard or other-zone
-- case. Never the follow prompt in a fight: the game blocks it for a friendly
-- unit and names the addon, which no pcall catches. LibRangeCheck switches to
-- its in-combat checkers by itself.
--
-- The follow prompt is called directly, and LibStub's silent lookup returns
-- nil rather than throwing; LibRangeCheck is third-party, so it keeps safecall.
--
-- On Mists and retail a shout reaches the party and raid within 100 yards
-- (Buffs.lua, shoutYards), past both tests above: their "no" at 28 or 30
-- yards is no answer there. The client's own sight answers first instead,
-- read as BuildQueue and GroupBuffs.lua read it for any group spell's 100
-- yards; then the follow prompt's yes, then LibRangeCheck within the reach.
-- Called directly, as they call it: a group token never throws.
local function ShoutReach(unit)
	local wide = ns.SHOUT_YARDS
	if wide and type(_G.UnitIsVisible) == "function" then
		local visible = plain(_G.UnitIsVisible(unit))
		if visible ~= nil then return visible == true end
	end

	if not InCombatLockdown() and type(_G.CheckInteractDistance) == "function" then
		local follow = plain(_G.CheckInteractDistance(unit, 4))
		if follow == true or follow == 1 then return true end
		if follow ~= nil and not wide then return false end
	end

	local stub = _G.LibStub
	local lib = type(stub) == "table" and type(stub.GetLibrary) == "function"
		and stub:GetLibrary("LibRangeCheck-3.0", true) or nil
	if type(lib) == "table" and type(lib.GetRange) == "function" then
		local _, maxRange = safecall(lib.GetRange, lib, unit)
		if type(maxRange) == "number" and maxRange <= (wide or 30) then return true end
	end
	return nil
end
ns.ShoutReach = ShoutReach

-- Whether a shout surely reaches this unit, for the spoken line alone: true
-- only where something says within 20 yards, the radius of every Battle Shout
-- rank in Forever's spell data (and the tightest any client gives a shout);
-- further, unknown or in a fight is false. ShoutReach stays looser on purpose
-- for offering and settling, but a thank-you over a shout that never reached
-- them cannot be taken back. Out of a fight the trade prompt
-- (CheckInteractDistance 2, about ten yards) first, called directly; then
-- LibRangeCheck within 20, through safecall as in ShoutReach. Without the
-- library a warrior's line goes out only within the trade prompt's reach. On
-- ns rather than a main-chunk local, for Lua 5.1's 200: asked only by the
-- press (Prompt/Press.lua, HoldLine) and the macro's arming (Macro.lua).
function ns.ShoutSure(unit)
	if not unit then return false end
	if not InCombatLockdown() and type(_G.CheckInteractDistance) == "function" then
		local trade = plain(_G.CheckInteractDistance(unit, 2))
		if trade == true or trade == 1 then return true end
	end
	local stub = _G.LibStub
	local lib = type(stub) == "table" and type(stub.GetLibrary) == "function"
		and stub:GetLibrary("LibRangeCheck-3.0", true) or nil
	if type(lib) == "table" and type(lib.GetRange) == "function" then
		local _, maxRange = safecall(lib.GetRange, lib, unit)
		-- An edge backed by a prompt the client may withhold is asked again
		-- directly (DirectCheck, Range.lua): the library flattens an answer
		-- it cannot read, so only a yes heard here is sure.
		local direct = type(maxRange) == "number" and maxRange <= 20 and ns.DirectRangeCheck
			and ns.DirectRangeCheck(lib, maxRange)
		if direct and direct(unit) ~= true then maxRange = nil end
		if type(maxRange) == "number" and maxRange <= 20 then return true end
	end
	return false
end

-- False when the follow prompt (about 28 yards) says this unit is past it, nil
-- otherwise: the second opinion for a spell whose own range check had nothing
-- to say, which is often on Forever, and left somebody far off on the prompt
-- with every press answered "Out of range". Only its no counts: a yes or a
-- silence is still "could not tell", which is offered. Never in a fight, for
-- the reason in ShoutReach. Forever only: its buffs reach 30 yards, while a
-- Mists or retail buff or shout reaches well past the prompt's 28.
function ns.PastFollowReach(unit)
	if ns.Flavour.flavour ~= "camelot" then return nil end
	if InCombatLockdown() or type(_G.CheckInteractDistance) ~= "function" then return nil end
	local follow = plain(_G.CheckInteractDistance(unit, 4))
	if follow ~= nil and follow ~= true and follow ~= 1 then return false end
	return nil
end

-- Whether the buff reaches this unit right now, asked the way the scan asks it
-- for entry.ranged. The prompt's press asks again just before its macro runs:
-- the scan can be a tick old, and somebody who walked off since would still be
-- spoken to over a /cast that fails.
function ns.ReachNow(unit, buff)
	if not (unit and buff) then return nil end
	local ranged = InRange(unit, buff)
	if ranged == nil and buff.selfCast then ranged = ShoutReach(unit) end
	if ranged == nil then ranged = ns.PastFollowReach(unit) end
	return ranged
end

---------------------------------------------------------------------------
-- names
---------------------------------------------------------------------------

-- Strips a cross-realm suffix, keeping any surname: "Petra Stonewell-Realm" gives
-- "Petra Stonewell". This is the display name.
local function ShortName(name)
	if type(name) ~= "string" then return nil end
	return name:match("^([^%-]+)") or name
end
ns.ShortName = ShortName

-- Just the first word: "Petra" out of "Petra Stonewell", nil for a name that is
-- one word already. Never on a /target line (the first-name fallback was
-- removed deliberately: see ExpirePendingClick); it feeds {first} in /manners
-- try and the settle path, since the game may report either spelling.
local function FirstName(name)
	if type(name) ~= "string" then return nil end
	local first = name:match("^([^%s%-]+)")
	if first and first ~= name then return first end
	return nil
end
ns.FirstName = FirstName

-- Names go into macro text, so anything that could break out of the [@target]
-- clause is rejected outright. The length cap fits the longest key there is: a
-- name and a surname of 12 letters each, 4 bytes a letter at most, and a space.
local function SafeForMacro(name)
	if type(name) ~= "string" or name == "" then return false end
	if #name > 97 then return false end
	if name:find("[%[%]\n\r;|]") then return false end
	return true
end
ns.SafeForMacro = SafeForMacro

-- The name somebody is filed under, from UnitName's two halves: the key for
-- debts (on disk), the tried table and the rotation pointer (the /target
-- spelling is ns.TargetName). On Camelot the second half is a surname, joined
-- with a space (verified in game); elsewhere a realm, joined with a dash as
-- the game does. nil for a name withheld or unsafe for macro text. The aura
-- scan and the combat log both file through here.
--
-- nil too for the client's stand-in for a name it has not loaded yet
-- (UNKNOWNOBJECT, "Unknown" in English): that is nobody. Filed, it was owed,
-- offered for ten seconds as a passer-by, and armed as "/target Unknown",
-- which finds nobody and leaves the /cast to whoever is targeted. The name
-- arrives a moment later, and they are somebody then.
local function JoinName(name, second)
	if not name then return nil end
	if name == (plain(_G.UNKNOWNOBJECT) or "Unknown") then return nil end

	local full = name
	if second and second ~= "" then
		full = name .. (SurnameClient() and " " or "-") .. second
	end
	if not SafeForMacro(full) then return nil end
	return full
end
ns.JoinName = JoinName

-- plain() collapses to a single value, so both of UnitName's returns have to be
-- taken before either is inspected or the second is silently lost.
function ns.UnitFullName(unit)
	local rawName, rawSecond = UnitName(unit)
	return JoinName(plain(rawName), plain(rawSecond))
end

-- Whether a filed name is the player's own. The offer of your own buff
-- (Queue.lua) is filed under it, and a group cast that covers you lists it
-- among the people it reached, where the ledger must not file a gift to you.
function ns.IsPlayerName(name)
	return name ~= nil and name == ns.UnitFullName("player")
end

-- The spelling that goes on the /target line, from the filed name (the
-- tokenless fallback has nothing else). On Camelot the key unchanged: its join
-- is the only form verified there. Elsewhere the realm comes off, on the
-- reasoning (untested live) that /target searches names of units drawn in and
-- a realm is not part of what it searches.
function ns.TargetName(name)
	if type(name) ~= "string" then return nil end
	if SurnameClient() then return name end
	return ShortName(name)
end

-- A class as the player reads it: "Priester" for PRIEST on a German client,
-- the token where the client has no table of names. Everything that shows a
-- class in words asks here; colours and the mana test keep the token.
function ns.ClassName(class)
	if type(class) ~= "string" or class == "" then return nil end
	local names = _G.LOCALIZED_CLASS_NAMES_MALE
	local name = type(names) == "table" and plain(names[class]) or nil
	if type(name) == "string" then return name end
	return class:sub(1, 1) .. class:sub(2):lower()
end

---------------------------------------------------------------------------
-- lifecycle
---------------------------------------------------------------------------

-- A profile can be hand-edited, or carried over from a version with other
-- limits; out of range, it means a prompt sized zero or a scan every frame.
local VALID_ANCHORS = {
	TOP = true, BOTTOM = true, LEFT = true, RIGHT = true, CENTER = true,
	TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

-- Somewhere to put the prompt without the unlock, drag, lock dance. Each is
-- anchored to its own screen edge so it stays put at any resolution. A list,
-- because the dropdown needs an order.
ns.POSITION_PRESETS = {
	{ key = "bars", name = L["Above the action bars"],
		point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 300 },
	{ key = "minimap", name = L["Under the minimap"],
		point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -20, y = -220 },
	{ key = "centre", name = L["Middle of the screen"],
		point = "CENTER", relPoint = "CENTER", x = 0, y = -140 },
}

-- Which preset the prompt is sitting on, or nil once dragged elsewhere: asked
-- rather than remembered, so it cannot go stale.
function ns.CurrentPositionPreset()
	local p = addon.db and addon.db.profile.prompt
	if not p then return nil end
	for _, preset in ipairs(ns.POSITION_PRESETS) do
		if preset.point == p.point and preset.relPoint == p.relPoint
			and preset.x == p.x and preset.y == p.y then
			return preset.key
		end
	end
	return nil
end

function ns.ApplyPositionPreset(key)
	local p = addon.db and addon.db.profile.prompt
	if not p then return false end
	for _, preset in ipairs(ns.POSITION_PRESETS) do
		if preset.key == key then
			p.point, p.relPoint, p.x, p.y = preset.point, preset.relPoint, preset.x, preset.y
			-- Never touches `locked`: an unlocked prompt cannot cast.
			ns.Prompt:ApplyStyle()
			return true
		end
	end
	return false
end

-- The highest level a player reaches on this client, for "Skip players below
-- level" (the slider's end and the repair below): the client's own answer,
-- never under its flavour's cap -- Burning Crusade's 70, Mists' and
-- Midnight's 90, vanilla's 60 everywhere else -- so a client that cannot say
-- does not cut a setting back. On ns, not a main-chunk local, for Lua 5.1's
-- 200.
function ns.NoExperience(level)
	local off = _G.IsXPUserDisabled
	if type(off) == "function" and plain(off()) == true then return true end
	local ask = _G.GetMaxPlayerLevel
	local cap = type(ask) == "function" and plain(ask()) or nil
	return type(cap) == "number" and cap > 0 and level >= cap
end

function ns.MaxPlayerLevel()
	local flavour = ns.Flavour and ns.Flavour.flavour
	local cap = (flavour == "tbc" and 70) or ((flavour == "mists" or flavour == "mainline") and 90) or 60
	local ask = _G.GetMaxPlayerLevel
	local level = type(ask) == "function" and plain(ask()) or nil
	if type(level) == "number" and level > cap then cap = level end
	return cap
end

-- A limit's bounds are numbers, or a function asked each time (a client's
-- level cap).
local LIMITS = {
	{ "timing", "scanInterval", 0.1, 2 },
	{ "timing", "reciprocateWindow", 15, 600 },
	{ "timing", "retryCooldown", 3, 60 },
	{ "timing", "skipSeconds", 3, 1800 },
	{ "timing", "ownSkipMinutes", 0, 240 },
	{ "timing", "graceSeconds", 10, 180 },
	{ "filters", "minLevel", 1, ns.MaxPlayerLevel },
	{ "ask", "rest", 0, 600 },
	{ "ask", "minLevel", 0, ns.MaxPlayerLevel },
	{ "filters", "refreshUnder", 1, 60 },
	{ "filters", "refreshRaid", 1, 4 },
	{ "filters", "manaFloor", 0, 90 },
	{ "filters", "quietShortMinutes", 5, 60 },
	{ "filters", "cureSeconds", 0, 120 },
	{ "prompt", "width", 80, 500 },
	{ "prompt", "height", 20, 120 },
	{ "prompt", "scale", 0.5, 3 },
	{ "prompt", "alpha", 0.1, 1 },
	{ "prompt", "fontSize", 6, 32 },
	{ "prompt", "iconSize", 12, 64 },
	{ "prompt", "queueRows", 1, 5 },
	{ "filters", "selfLead", 0, 10 },
	{ "supplies", "size", 24, 80 },
	-- Two is the least a group cast can beat, five a whole party.
	{ "groupBuffs", "atLeast", 2, 5 },
	{ "groupBuffs", "lowStock", 1, 20 },
}

-- The largest icon a prompt of this size can hold: eight pixels shorter than
-- the panel and sixty narrower, never under the slider's floor. Asked by the
-- clamp below and by the notice on the options page.
function ns.IconCeiling(p)
	local d = ns.defaults.profile.prompt
	local height = type(p.height) == "number" and p.height or d.height
	local width = type(p.width) == "number" and p.width or d.width
	return math.max(12, math.min(height - 8, width - 60))
end

-- What the repair below put right this session, for /manners selftest: a
-- value a damaged or hand-edited file held. On ns, not a main-chunk local,
-- for Lua 5.1's 200; capped, since it runs on every profile change.
ns.repairLog = {}

-- Every yes/no, number and text among the defaults, the top level and one
-- section down, as { section or false, key, type, default }: made once, for
-- ClampSettings' repair by type.
function ns.SettingLeaves()
	local leaves = ns.settingLeaves
	if leaves then return leaves end
	leaves = {}
	for key, default in pairs(ns.defaults.profile) do
		if type(default) == "table" then
			for k, v in pairs(default) do
				local kind = type(v)
				if type(k) == "string" and (kind == "boolean" or kind == "number" or kind == "string") then
					leaves[#leaves + 1] = { key, k, kind, v }
				end
			end
		elseif type(default) == "boolean" or type(default) == "number" or type(default) == "string" then
			leaves[#leaves + 1] = { false, key, type(default), default }
		end
	end
	ns.settingLeaves = leaves
	return leaves
end

-- Elixirs to keep up (Classic Era and Forever: Buffs.lua, `keep`;
-- ownBuffs.elixirKeep): the ticked spells of the family, in its own order
-- (best first). nil with none ticked, or with the family on anything but
-- Automatic: then any one elixir on you will do, as before the ticks.
function ns.KeepTicks(family)
	if not (family and family.keep) then return nil end
	local own = addon.db and addon.db.profile and addon.db.profile.ownBuffs
	local ticks = own and own.elixirKeep
	if type(ticks) ~= "table" or next(ticks) == nil then return nil end
	if type(own.pick) == "table" and own.pick[family.key] ~= "auto" then return nil end
	local list
	for _, spell in ipairs(family.spells) do
		if ticks[spell.key] == true then
			list = list or {}
			list[#list + 1] = spell
		end
	end
	return list
end

-- The elixir a ticked one was found not to stack with (db.char.elixirClash,
-- both ways, per character: the server's rule, which no client table holds):
-- either on you counts for both.
function ns.ElixirPartner(spell)
	local char = addon.db and addon.db.char
	local clash = type(char) == "table" and char.elixirClash
	local key = type(clash) == "table" and clash[spell.key]
	local partner = type(key) == "string" and ns.FindOwnSpell(key) or nil
	if partner and partner.family == spell.family then return partner end
	return nil
end

-- A tick under Elixirs to keep up changed (Options/Who.lua): the elixir is
-- no longer kept as one with the one it was found not to stack with, both
-- ways, so a pair wrongly taken for one can be parted from the page.
function ns.ForgetElixirClash(key)
	local char = addon.db and addon.db.char
	local clash = type(char) == "table" and char.elixirClash
	if type(clash) ~= "table" then return end
	local other = clash[key]
	clash[key] = nil
	if type(other) == "string" and clash[other] == key then clash[other] = nil end
end

-- Two ticked elixirs found not to stack: the one just drunk took the other's
-- aura off it (Core.lua, ScanKept). Remembered both ways, and said once.
function ns.NoteElixirClash(a, b)
	local char = addon.db and addon.db.char
	if type(char) ~= "table" or a == b then return end
	if type(char.elixirClash) ~= "table" then char.elixirClash = {} end
	if char.elixirClash[a.key] == b.key and char.elixirClash[b.key] == a.key then return end
	char.elixirClash[a.key] = b.key
	char.elixirClash[b.key] = a.key
	ns.Trail("own", "elixirs that do not stack: " .. a.key .. " and " .. b.key)
	addon:Print(L["%s and %s do not stack: Manners now keeps whichever of the two is on you."]
		:format(ns.BuffName(a), ns.BuffName(b)))
end

-- Burning Crusade's and Mists' elixirs are two families after 1.11.26, one a
-- slot (Buffs.lua, CONSUME): Battle Elixir keeps the key `elixir`, Guardian
-- Elixir is new. What the player said of the one family carries over once a
-- profile (own.elixirsSplit, a key with no default, so AceDB keeps it): a pick
-- of a guardian elixir moves to the new family and Battle Elixir goes back to
-- Automatic; otherwise the new family takes the old one's switch, on or off.
-- The memory of the one up last (db.char) moves whenever it names a guardian
-- elixir. Nothing on a client with one family.
function ns.SplitElixirs(own, char)
	local guardian = ns.FindOwnFamily("guardianelixir")
	if not guardian then return end
	local pick = own.pick
	if own.elixirsSplit ~= true then
		local named = type(pick.elixir) == "string" and ns.FindOwnSpell(pick.elixir) or nil
		if named and named.family == guardian then
			pick.guardianelixir = pick.elixir
			pick.elixir = "auto"
		elseif pick.elixir == "off" then
			pick.guardianelixir = "off"
		elseif pick.elixir ~= nil then
			pick.guardianelixir = "auto"
		end
		own.elixirsSplit = true
	end
	local memory = type(char) == "table" and char.ownLast
	local last = type(memory) == "table" and type(memory.elixir) == "string"
		and ns.FindOwnSpell(memory.elixir) or nil
	if last and last.family == guardian then
		if memory.guardianelixir == nil then memory.guardianelixir = memory.elixir end
		memory.elixir = nil
	end
end

-- Forever's Find Treasure is a family of its own, out of Tracking (Buffs.lua,
-- FIND_TREASURE): what the player said of it on Tracking moves across, once,
-- each source cleared as it goes. A pick of it on Tracking becomes its own
-- pick, and Tracking goes back to Automatic; a tick under Never remind me
-- about, which a family of one has no list for, becomes its switch off. The
-- memory of it up last on Tracking (db.char) becomes its own memory, which is
-- what reminds you of it (onceUp), or its switch off while Tracking is
-- switched off, so nobody who wanted no tracking reminders gets one. Nothing
-- on a client where it is still one of Tracking.
function ns.SplitFindTreasure(own, char)
	local family, spell = ns.FindOwnFamily("findtreasure"), ns.FindOwnSpell("findtreasure")
	if not (family and spell and spell.family == family) then return end
	local pick = own.pick
	if pick.tracking == "findtreasure" then
		pick.tracking = "auto"
		pick.findtreasure = "findtreasure"
	end
	if type(own.leave) == "table" and own.leave.findtreasure == true then
		own.leave.findtreasure = nil
		pick.findtreasure = "off"
	end
	local memory = type(char) == "table" and char.ownLast
	if type(memory) == "table" and memory.tracking == "findtreasure" then
		memory.tracking = nil
		if pick.tracking == "off" then
			pick.findtreasure = "off"
		elseif memory.findtreasure == nil then
			memory.findtreasure = "findtreasure"
		end
	end
end

-- How many In character lines Lines left out holds (speech.leftOut): enough
-- for a player's taste, short of a saved file that grows without end.
ns.LEFT_OUT_MAX = 200

function ns.ClampSettings()
	local profile = addon.db and addon.db.profile
	if not profile then return end
	local function fixed(what, was)
		local log = ns.repairLog
		if #log < 20 then log[#log + 1] = ("%s (was %s)"):format(what, tostring(was)) end
	end
	-- AceDB fills defaults only into a table, and a damaged or hand-edited
	-- file can hold anything, so a section that is not one is replaced whole
	-- (with a copy: AceDB strips values equal to the default table itself).
	local function copy(t)
		local out = {}
		for k, v in pairs(t) do out[k] = type(v) == "table" and copy(v) or v end
		return out
	end
	for key, default in pairs(ns.defaults.profile) do
		if type(default) == "table" and type(profile[key]) ~= "table" then
			fixed(key, profile[key])
			profile[key] = copy(default)
		end
	end
	for _, limit in ipairs(LIMITS) do
		local group, key, low, high = limit[1], limit[2], limit[3], limit[4]
		if type(high) == "function" then high = high() end
		local value = profile[group] and profile[group][key]
		-- NaN (a hand-edited 0/0) is below and above nothing, so it passes
		-- here untouched and the repair by type below puts it back.
		local number = type(value) == "number"
		if not number or value < low or value > high then fixed(group .. "." .. key, value) end
		if not number then
			profile[group][key] = ns.defaults.profile[group][key]
		elseif value < low then
			profile[group][key] = low
		elseif value > high then
			profile[group][key] = high
		end
	end

	local p = profile.prompt
	-- Every wording that goes through the substitution must be a string, or
	-- the swap throws on every repaint; the reason lines are put right by type
	-- with every other leaf (ns.SettingLeaves, below). Only the first line has
	-- to say something; an empty reason line is a wish (no second line).
	if not ns.UsableFormat(p.format) then p.format = ns.defaults.profile.prompt.format end

	-- skipIfBuffed became a three-way choice. Here rather than OnInitialize
	-- so every profile is carried over when it becomes active, not only the
	-- one active at login.
	local filters = profile.filters
	if filters and filters.skipIfBuffed ~= nil then
		if filters.skipIfBuffed == false then filters.whenBuffed = "always" end
		filters.skipIfBuffed = nil
	end
	-- The milestones and the hall of fame went in 1.12.1: their switch and
	-- their record are dropped, nothing else is touched.
	profile.milestones = nil
	local char = addon.db.char
	if type(char) == "table" then char.milestones = nil end

	-- The icon is bound to the panel by both dimensions, or it overhangs it
	-- and pushes the name off; clamped here as well as in the slider, since a
	-- profile written under a taller prompt survives the height being lowered.
	local iconMax = ns.IconCeiling(p)
	if p.iconSize > iconMax then p.iconSize = iconMax end
	if not ns.CHANNEL_COMMANDS[profile.speech.channel] then profile.speech.channel = "SAY" end
	-- An ask's channel and line (Ask.lua), each one of a few.
	if ns.AskClamp then ns.AskClamp(profile) end
	if ns.BeastClamp then ns.BeastClamp(profile) end


	-- An empty phrase box refilled from the set the dropdown names, so the two
	-- agree (nil for a set that no longer exists). Here, not OnInitialize: a
	-- new, copied or reset profile only comes back through RefreshConfig.
	local speech = profile.speech
	if type(speech.phrases) ~= "string" or speech.phrases:match("^%s*$") then
		speech.phrases = ns.PhraseSetText(speech.presetChoice) or ns.PhraseSetText("roleplay")
	end
	-- A set's English text is what an English-only build wrote into the box, not
	-- something the player typed, so it follows the client's language; a set's
	-- text from before it was rewritten (Fantasy, now Azeroth) becomes the set
	-- as it reads now.
	local englishSet = ns.EnglishPhraseSet(speech.phrases)
	local translatedSet = englishSet and ns.PhraseSetText(englishSet)
	if translatedSet and translatedSet ~= speech.phrases then speech.phrases = translatedSet end
	-- The same for "In character", whose examples differ per character, so
	-- Phrases.lua recognises its own. (My own lines, mixed in, speech.mixedLines,
	-- is a text among the defaults: put right, and written down, by the repair
	-- of texts at the end.)
	-- Lines left out: a list of lines as written, each one line of text, no
	-- line twice, ns.LEFT_OUT_MAX at most (the first kept). Always a new table,
	-- so Phrases.lua's set of them is made again.
	do
		local list, clean, seen = speech.leftOut, {}, {}
		if type(list) == "table" then
			for _, text in ipairs(list) do
				if type(text) == "string" then
					text = text:gsub("[\r\n]", " "):match("^%s*(.-)%s*$")
					if text ~= "" and #text <= 500 and not seen[text] and #clean < ns.LEFT_OUT_MAX then
						seen[text] = true
						clean[#clean + 1] = text
					end
				end
			end
		end
		speech.leftOut = clean
	end
	if ns.InCharacter then ns.InCharacter.Repair(speech) end

	-- Everything with a fixed set of values, checked against that set: an
	-- unrecognised value falls through every branch that handles it.
	local function oneOf(tbl, key, allowed, fallback)
		if not allowed[tbl[key]] then
			fixed(key, tbl[key])
			tbl[key] = fallback
		end
	end

	-- Every yes or no among the defaults, repaired by type from here (a string
	-- there is truthy forever, and a checkbox cannot show it): before the reads
	-- below that take a switch for a plain true (skipPvP, kingsFirst: anything
	-- else a damaged file holds would switch it off unseen). The numbers and
	-- texts are repaired last. See ns.SettingLeaves.
	local leaves = ns.SettingLeaves()
	local function repair(booleans)
		for i = 1, #leaves do
			local leaf = leaves[i]
			if (leaf[3] == "boolean") == booleans then
				local holder = leaf[1] and profile[leaf[1]] or profile
				local value = holder[leaf[2]]
				-- NaN is no number, as above.
				if type(value) ~= leaf[3] or value ~= value then
					fixed((leaf[1] and leaf[1] .. "." or "") .. leaf[2], value)
					holder[leaf[2]] = leaf[4]
				end
			end
		end
	end
	repair(true)

	oneOf(profile.filters, "whenBuffed", { skip = true, refresh = true, always = true }, "skip")
	oneOf(profile.filters, "quietInTownsWhere", { both = true, cities = true, inns = true }, "both")
	oneOf(profile.filters, "manaFloorKeeps", { asked = true, self = true, none = true }, "asked")
	oneOf(profile.sources, "courtesyAmount", { fill = true, one = true }, "fill")
	-- How often my own lines are said (Speech.lua, OwnTurn).
	oneOf(profile.speech, "mixedShare", { third = true, half = true, twothirds = true, always = true }, "third")
	-- Which pet: one of the three ways to choose, or a pet of the journal by
	-- name ("pet:" and its GUID, Companion.lua).
	do
		local choice = profile.ownBuffs.petChoice
		if not (type(choice) == "string" and choice:match("^pet:.+$")) then
			oneOf(profile.ownBuffs, "petChoice", { last = true, favourite = true, random = true }, "last")
		end
	end
	-- Which food: the best, the weakest first, or a food by key.
	do
		local order = profile.ownBuffs.foodOrder
		if not (type(order) == "string" and order:match("^food%d+$")) then
			oneOf(profile.ownBuffs, "foodOrder", { best = true, weakest = true }, "best")
		end
	end
	-- Built from the tier list, so a new distance is never rejected here.
	local proximities = {}
	for _, tier in ipairs(ns.PROXIMITY) do proximities[tier.key] = true end
	oneOf(profile.filters, "proximity", proximities, "near")
	-- A count of people, so a whole one: a hand-edited 2.5 is a number the
	-- slider cannot show, and the page would say something the scan does not do.
	profile.groupBuffs.atLeast = math.floor(profile.groupBuffs.atLeast)
	profile.groupBuffs.lowStock = math.floor(profile.groupBuffs.lowStock)
	-- Rows, so whole ones too: a 2.5 listed two in the preview, three on the
	-- prompt, and hung a list above it half a row off.
	profile.prompt.queueRows = math.floor(profile.prompt.queueRows)
	-- Half minutes, as the slider gives them.
	profile.filters.selfLead = math.floor(profile.filters.selfLead * 2) / 2

	-- A family's pick is "auto", "off" or a spell of that family; anything else
	-- -- a hand-edited file, a spell moved to another family -- is Automatic, and
	-- a family this client has no data for goes. Written, not cleared: AceDB puts
	-- a default back only at the next load. The Scrolls switch (ownBuffs.scrolls)
	-- is a yes or no, put right by type above with the rest; the picks it hides
	-- are repaired here as any other.
	local own = profile.ownBuffs
	if type(own.pick) ~= "table" then own.pick = {} end
	ns.SplitFindTreasure(own, addon.db.char)
	ns.SplitElixirs(own, addon.db.char)
	-- The spells of your own added under Myself (OwnSpells.lua), the character's.
	if ns.OwnSpells then ns.OwnSpells.Repair(addon.db.char) end
	-- Elixirs to keep up: true for a spell of a `keep` family this client has
	-- (Classic Era, Forever), nothing else; on Burning Crusade and Mists, whose
	-- elixirs have a family a slot, nothing at all.
	if type(own.elixirKeep) ~= "table" then own.elixirKeep = {} end
	for key, value in pairs(own.elixirKeep) do
		local spell = ns.FindOwnSpell(key)
		if value ~= true or not (spell and spell.family and spell.family.keep) then own.elixirKeep[key] = nil end
	end
	-- And the elixirs found not to stack (db.char): a spell key to a spell key,
	-- both of one `keep` family.
	do
		local char = addon.db.char
		local clash = type(char) == "table" and char.elixirClash
		if clash ~= nil and clash ~= false and type(clash) ~= "table" then char.elixirClash = nil end
		if type(clash) == "table" then
			for key, other in pairs(clash) do
				local spell = ns.FindOwnSpell(key)
				local mate = type(other) == "string" and ns.FindOwnSpell(other) or nil
				if not (spell and mate and spell.family and spell.family.keep and mate.family == spell.family) then
					clash[key] = nil
				end
			end
		end
	end
	for key, value in pairs(own.pick) do
		local family = ns.FindOwnFamily(key)
		local spell = ns.FindOwnSpell(value)
		if not family then
			own.pick[key] = nil
		elseif value ~= "auto" and value ~= "off" and not (spell and spell.family == family) then
			own.pick[key] = "auto"
		end
	end
	for key in pairs(ns.defaults.profile.ownBuffs.pick) do
		if own.pick[key] == nil then own.pick[key] = "auto" end
	end
	-- The spells left out: true or false, for a spell this client has. A
	-- spell it has no data for, or a value that is neither, is dropped or put
	-- right; one missing is not left out.
	if type(own.leave) ~= "table" then own.leave = {} end
	for key, value in pairs(own.leave) do
		if not ns.FindOwnSpell(key) then
			own.leave[key] = nil
		elseif value ~= true and value ~= false then
			own.leave[key] = false
		end
	end
	for key in pairs(ns.defaults.profile.ownBuffs.leave) do
		if own.leave[key] == nil then own.leave[key] = false end
	end

	-- The raid groups switched off, read on every scan in a raid. Anything but
	-- a group number set to true is dropped: there is no telling what it meant.
	local skipGroups = profile.filters.skipRaidGroups
	if type(skipGroups) ~= "table" then
		skipGroups = {}
		profile.filters.skipRaidGroups = skipGroups
	end
	for group, flag in pairs(skipGroups) do
		if type(group) ~= "number" or group < 1 or group > 8 or group % 1 ~= 0 or flag ~= true then
			skipGroups[group] = nil
		end
	end
	-- The classes left out as passers-by: a class token set to true, nothing else.
	local skipClasses = profile.filters.skipNearbyClasses
	if type(skipClasses) ~= "table" then
		skipClasses = {}
		profile.filters.skipNearbyClasses = skipClasses
	end
	for class, flag in pairs(skipClasses) do
		if type(class) ~= "string" or not class:find("^%u+$") or flag ~= true then skipClasses[class] = nil end
	end
	-- Offer nothing in dungeons, raids and battlegrounds, ticked before a
	-- battleground had a section of its own: carried into it, once (Battle.lua).
	if ns.Battle then ns.Battle.Carry(profile) end

	-- An entry that is not a name set to true (typed) or "filed" (a name the game
	-- gave, Queue.lua NEVER_FILED) is dropped: there is no telling who it was
	-- meant to be.
	for name, flag in pairs(profile.never) do
		if type(name) ~= "string" or not name:find("%S") or (flag ~= true and flag ~= "filed") then
			profile.never[name] = nil
		end
	end

	-- The set of switched-off spells, indexed on every scan by CastableBuffs.
	if type(profile.buff.skip) ~= "table" then profile.buff.skip = {} end
	if type(profile.buff.tanksOnly) ~= "table" then profile.buff.tanksOnly = {} end
	if type(profile.buff.tanksOutside) ~= "table" then profile.buff.tanksOutside = {} end
	if type(profile.buff.meOnly) ~= "table" then profile.buff.meOnly = {} end
	if type(profile.buff.tanksMe) ~= "table" then profile.buff.tanksMe = {} end
	if type(profile.buff.notMeInside) ~= "table" then profile.buff.notMeInside = {} end
	if type(profile.buff.notPetOut) ~= "table" then profile.buff.notPetOut = {} end
	if type(profile.buff.toTarget) ~= "table" then profile.buff.toTarget = {} end
	if type(profile.buff.keptBack) ~= "table" then profile.buff.keptBack = {} end
	-- A class token to a buff key, and nothing else (PickBuffFor reads it per
	-- person): a key this client does not know is simply never found.
	if type(profile.buff.forClass) ~= "table" then profile.buff.forClass = {} end
	for class, key in pairs(profile.buff.forClass) do
		if not (type(class) == "string" and class:match("^%u+$")
			and type(key) == "string" and key:match("^[%w_]+$")) then
			fixed("buff.forClass." .. tostring(class), key)
			profile.buff.forClass[class] = nil
		end
	end
	if type(profile.buff.optIn) ~= "table" then profile.buff.optIn = {} end
	-- The buff order, read on every scan (ns.WalkBuffs), repaired for every class
	-- in the profile whichever client wrote it: a key no client has for that
	-- class, a key twice and an entry that is not a list of keys go; a key only
	-- another client has stays (ns.RepairedBuffOrder), and the buffs this client
	-- has that the order lacks are added after it, in Automatic's order.
	local order = profile.buff.order
	if type(order) ~= "table" then
		fixed("buff.order", order)
		order = {}
		profile.buff.order = order
	end
	for class, keys in pairs(order) do
		local repaired = type(class) == "string" and ns.RepairedBuffOrder(class, keys, profile.buff.kingsFirst == true)
		if not repaired then
			fixed("buff.order." .. tostring(class), keys)
			order[class] = nil
		else
			local same = type(keys) == "table" and #keys == #repaired
			for i = 1, same and #repaired or 0 do
				if keys[i] ~= repaired[i] then same = false end
			end
			if not same then
				fixed("buff.order." .. class, keys)
				order[class] = repaired
			end
		end
	end
	-- The look once called "blizzard" is "framed" now; carried across rather
	-- than reset to the default by the oneOf below.
	if p.style == "blizzard" then p.style = "framed" end
	-- Every look Looks/ registered, the three Prompt/Panel.lua draws among
	-- them.
	oneOf(p, "style", ns.Looks.Allowed(), ns.defaults.profile.prompt.style)
	-- Use my class's look on each character (Looks/Looks.lua): the style this
	-- character's class wears, and the profile's own look given back when it is off.
	ns.Looks.RepairClassLook(p)
	oneOf(p, "accentMode", { icon = true, stripe = true, both = true, off = true }, "icon")
	oneOf(p, "reasonPalette", { standard = true, colourblind = true }, "standard")
	oneOf(p, "flashStyle", { pulse = true, once = true, off = true }, "pulse")
	oneOf(p, "effects", { full = true, calm = true }, "full")
	oneOf(p, "tooltip", { full = true, short = true, shift = true, off = true }, "short")
	oneOf(p, "tooltipPosition", { beside = true, game = true }, "beside")
	oneOf(p, "keycap", { look = true, show = true, hide = true }, "look")
	oneOf(p, "fightButtons", { needed = true, always = true }, "needed")
	-- The Combat module's modifier choices: a first-rank spell id (or 0 for
	-- none), per client class and the plain/shift/ctrl keys.
	if type(p.cureFightMods) ~= "table" then p.cureFightMods = {} end
	for class, mods in pairs(p.cureFightMods) do
		if type(class) ~= "string" or type(mods) ~= "table" then
			p.cureFightMods[class] = nil
		else
			for mod, id in pairs(mods) do
				if (mod ~= "plain" and mod ~= "shift" and mod ~= "ctrl")
					or type(id) ~= "number" then
					mods[mod] = nil
				end
			end
			if next(mods) == nil then p.cureFightMods[class] = nil end
		end
	end
	-- The fight key's choices (Modules/Combat/FightKey.lua): per class and
	-- slot, a string; anything else is let go.
	for field, allowed in pairs({ fightKeyPicks = false, fightKeyWho = { me = true, target = true, mouse = true } }) do
		if type(p[field]) ~= "table" then p[field] = {} end
		for class, slots in pairs(p[field]) do
			if type(class) ~= "string" or type(slots) ~= "table" then
				p[field][class] = nil
			else
				for slot, value in pairs(slots) do
					if (slot ~= "plain" and slot ~= "shift" and slot ~= "ctrl") or type(value) ~= "string"
						or (allowed and not allowed[value]) then
						slots[slot] = nil
					end
				end
				if next(slots) == nil then p[field][class] = nil end
			end
		end
	end
	-- Gone in 1.12, when Manners went back to its essentials: In a fight, my
	-- key casts (and Cast it on), No flashes in a fight (whose field kept the
	-- old name hideInCombat) and Dim the prompt in combat. Whatever a profile
	-- saved of them is let go, so nothing of them is read or travels in a
	-- settings string. Hide the prompt in a fight (hideInFight) is back, off
	-- by default.
	for _, gone in ipairs({ "fightKeySpell", "fightKeySpells", "fightKeyOn", "hideInCombat", "dimInCombat" }) do
		p[gone] = nil
	end
	if p.hideInFight ~= true then p.hideInFight = false end
	if p.cureFightPromptKey ~= true then p.cureFightPromptKey = false end
	oneOf(p, "thankEmoteToken", ns.THANK_EMOTE_SET, "THANK")
	-- The others to pick from: a table of known tokens, each true; anything
	-- else in it is dropped.
	if type(p.thankEmoteMore) ~= "table" then
		fixed("thankEmoteMore", p.thankEmoteMore)
		p.thankEmoteMore = {}
	end
	for token, on in pairs(p.thankEmoteMore) do
		if not (ns.THANK_EMOTE_SET[token] and on == true) then
			fixed("thankEmoteMore." .. tostring(token), on)
			p.thankEmoteMore[token] = nil
		end
	end

	-- The two questions Start here asks a new profile (Options/Start.lua,
	-- Quick.Asking). A profile this clamp has been through before carries the
	-- anchor stamp below, so it was set up long ago and is never asked; one
	-- without it is new (or reset). Stamped, like the stamp, in a key with no
	-- default. Read before that stamp is written.
	if profile.firstRun == nil then
		profile.firstRun = p.anchorCarried == true and "existing" or "pending"
	end
	oneOf(profile, "firstRun", { pending = true, answered = true, skipped = true, existing = true }, "existing")
	-- The options window's view (Options/Shared.lua, ns.MenuView): every
	-- profile starts on the essentials ("simple"), and so does one that was
	-- only ever offered them ("offer", before 1.12) and never answered; "full"
	-- only once its player unticked Simple view.
	if profile.menuView == nil or profile.menuView == "offer" then
		profile.menuView = "simple"
	end
	oneOf(profile, "menuView", { simple = true, full = true }, "full")

	-- Beta.1 moved the default anchor from the middle of the screen to the
	-- bottom edge; AceDB strips values equal to their default, so a 0.9.x
	-- prompt on the middle kept only its offsets, and a negative one lands off
	-- screen. It is carried back to the middle. A beta.1-3 Y slider setting
	-- looks the same on disk, so the player is told how to undo it. Once per
	-- profile, stamped in a key with no default so AceDB never strips it.
	if p.anchorCarried ~= true then
		if p.point == "BOTTOM" and p.relPoint == "BOTTOM"
			and type(p.y) == "number" and p.y < 0 then
			p.point, p.relPoint = "CENTER", "CENTER"
			ns.anchorCarriedNote = true
		end
		p.anchorCarried = true
	end

	-- Up to beta.4 offsets were in scaled units; they are UIParent's now
	-- (ApplyStyle, FinishDrag), so a prompt dragged at any scale but 1 has its
	-- offsets multiplied by that scale once. One on a preset is left there.
	-- Stamped like the carry-over above.
	if p.offsetsUnscaled ~= true then
		if p.scale ~= 1 and not ns.CurrentPositionPreset()
			and type(p.x) == "number" and type(p.y) == "number" then
			p.x, p.y = math.floor(p.x * p.scale + 0.5), math.floor(p.y * p.scale + 0.5)
		end
		p.offsetsUnscaled = true
	end
	oneOf(p, "point", VALID_ANCHORS, "CENTER")
	oneOf(p, "relPoint", VALID_ANCHORS, "CENTER")
	-- An offset no screen has, which only a hand-edited file can write and
	-- SetPoint takes without complaint, leaving the prompt nowhere. The whole
	-- position goes back to the default, since half of one is meaningless.
	local function offset(v)
		return type(v) == "number" and v == v and v <= 10000 and v >= -10000
	end
	if not offset(p.x) or not offset(p.y) then
		local d = ns.defaults.profile.prompt
		p.point, p.relPoint, p.x, p.y = d.point, d.relPoint, d.x, d.y
	end

	-- Only a sound key that is not a string is repaired: a sound pack loading
	-- after this addon has not registered its sounds yet. PlayPromptSound
	-- falls back to ours when the key is missing at play time.
	local snd = profile.sound
	if type(snd.file) ~= "string" then snd.file = ns.SOUND_KEY end

	-- A pin nobody's class has goes. Another class's pin stays, since the
	-- profile is shared by every character; PickBuffFor reads it as Automatic.
	local choice = profile.buff.choice
	if choice ~= "auto" and not ns.AnyClassHasBuff(choice) then
		profile.buff.choice = "auto"
	end

	-- Colours are read as four numbers unchecked; repaired with a copy, as above.
	-- The alpha too, which may be absent (opaque) but nothing else: every look
	-- does arithmetic on it. A channel past 0..1 is put back inside, as an
	-- imported colour is.
	local function channel(v)
		return type(v) == "number" and v == v
	end
	for _, key in ipairs({ "fontColor", "bgColor", "accentColor" }) do
		local c = p[key]
		if type(c) ~= "table" or not channel(c[1]) or not channel(c[2]) or not channel(c[3])
			or (c[4] ~= nil and not channel(c[4])) then
			local d = ns.defaults.profile.prompt[key]
			p[key] = { d[1], d[2], d[3], d[4] }
		else
			for i = 1, 4 do
				if c[i] ~= nil then c[i] = math.min(math.max(c[i], 0), 1) end
			end
		end
	end

	-- Last, the numbers and texts among the defaults of the wrong type: back to
	-- their default, whatever the repairs above did not reach. Types only: a
	-- valid value, off its default or not, is left as it is.
	repair(false)
end

-- The line for a prompt the anchor carry-over has just moved. Not said by the
-- clamp, which runs at load before the chat frame exists: at login it waits
-- for the build line, on a profile switch it follows the clamp. Once.
function ns.SayAnchorCarried()
	if not ns.anchorCarriedNote then return end
	ns.anchorCarriedNote = nil
	addon:Print(L["the prompt was moved onto its new anchor, the middle of the screen. If you had put it at the bottom edge on purpose, drag it back or pick a place under |cffffd100Where it sits|r on the options page."])
end

local function SavedProfileExisted(db, saved)
	local profiles = type(saved) == "table" and saved.profiles or nil
	if type(profiles) ~= "table" then return false end
	if db and type(db.GetCurrentProfile) == "function" then
		local name = ns.safecall(db.GetCurrentProfile, db)
		if type(name) == "string" and type(profiles[name]) == "table" then return true end
	end
	local profile = db and db.profile
	for _, stored in pairs(profiles) do
		if stored == profile then return true end
	end
	return false
end

function addon:OnInitialize()
	-- Read the file before AceDB opens it: an empty SavedVariables table is
	-- not proof that this profile existed in the old monolith.
	local saved = rawget(_G, "MannersDB")
	self.db = LibStub("AceDB-3.0"):New("MannersDB", defaults, true)
	ns.db = self.db
	self.legacyModuleDatabase = SavedProfileExisted(self.db, saved)


	self.db.RegisterCallback(self, "OnProfileChanged", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileCopied", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileReset", "RefreshConfig")
	self.db.RegisterCallback(self, "OnNewProfile", "ProfileCreated")
	-- Deleting a profile only ends an import's undo made on the deleted one.
	self.db.RegisterCallback(self, "OnProfileDeleted", "ProfileDeleted")
	self.db.RegisterCallback(self, "OnDatabaseShutdown", "SaveDebts")

	-- Probe first: ClampSettings validates the pinned buff against caps.class.
	ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
	-- Guarded: a repair that fails must not take the debts, the ledger, the
	-- options and the slash commands with it.
	ns.Guard("ClampSettings", ns.ClampSettings)
	local modules = _G.MannersAPI
	if modules and type(modules.MigrateOptionalModules) == "function" then
		modules:MigrateOptionalModules(self.legacyModuleDatabase)
	end
	if modules and type(modules.Fire) == "function" then
		ns.Guard("module database ready", modules.Fire, modules, "CoreReady", self.db)
	end
	-- After the clamp, so debts meet a validated window. Once per session, not
	-- on PLAYER_ENTERING_WORLD, which would resurrect debts already settled.
	ns.Guard("RestoreDebts", ns.RestoreDebts)
	-- After the debts are back, so the ledger can check its owed rows.
	ns.TellLedger("Load")
	ns.Guard("SetupOptions", ns.SetupOptions)
	ns.Guard("Prompt:Create", function() ns.Prompt:Create() end)

	self:RegisterChatCommand("manners", "HandleSlash")
	self:RegisterChatCommand("mnr", "HandleSlash")
end

function addon:OnEnable()
	-- A sound the session before left playing (a /reload in the middle of a
	-- long one): stopped by the handle it was given (Prompt.lua).
	ns.Guard("leftover sound", ns.StopLeftoverSound)
	-- Registering an event the client does not have throws; each is guarded
	-- so one cannot abort the rest, the scanner with it.
	for _, event in ipairs({
		"UNIT_AURA",
		"PLAYER_ENTERING_WORLD",
		"PLAYER_REGEN_ENABLED",
		-- The prompt freezes when a fight starts and must show it at once.
		"PLAYER_REGEN_DISABLED",
		"SPELLS_CHANGED",
		-- Tracking switched on or off (Find Herbs and the like).
		"MINIMAP_UPDATE_TRACKING",
		-- A mage's scrolls: the bags and the weapon in the main hand.
		"BAG_UPDATE_DELAYED",
		"PLAYER_EQUIPMENT_CHANGED",
		-- A profession window opening and closing (Hide the prompt while I'm crafting).
		"TRADE_SKILL_SHOW",
		"TRADE_SKILL_CLOSE",
		-- A stone, a poison, an oil or a lure on a weapon going on or wearing
		-- off.
		"WEAPON_ENCHANT_CHANGED",
		-- Talents or the spec changed: which way you lean is read again for
		-- Automatic's pick of an item (Best). Forever's trees are C_Traits.
		"CHARACTER_POINTS_CHANGED",
		"PLAYER_TALENT_UPDATE",
		"ACTIVE_TALENT_GROUP_CHANGED",
		"TRAIT_CONFIG_UPDATED",
		-- Moving: food, a stone, an oil and the like wait until you stand
		-- still (Buffs.lua, `still`; ns.StillCut).
		"PLAYER_STARTED_MOVING",
		"PLAYER_STOPPED_MOVING",
		"NAME_PLATE_UNIT_ADDED",
		"NAME_PLATE_UNIT_REMOVED",
		-- Cooldowns the client takes back; the casts are below.
		"SPELL_UPDATE_COOLDOWN",
		"UI_ERROR_MESSAGE",
		-- A back-off lifts when the player targets that person themselves.
		"PLAYER_TARGET_CHANGED",
		"PLAYER_UNGHOST",
		"PLAYER_ALIVE",
		"PLAYER_DEAD",
		-- Entering a town or an inn: the reagent reminder (GroupBuffs.lua, groupBuffs.restNote).
		"PLAYER_UPDATE_RESTING",
		-- People asking for a buff. Registered whether that source is on or
		-- not: the handler asks the switch first.
		"CHAT_MSG_SAY",
		"CHAT_MSG_YELL",
		"CHAT_MSG_PARTY",
		"CHAT_MSG_PARTY_LEADER",
		"CHAT_MSG_RAID",
		"CHAT_MSG_RAID_LEADER",
		"CHAT_MSG_INSTANCE_CHAT",
		"CHAT_MSG_INSTANCE_CHAT_LEADER",
		"CHAT_MSG_WHISPER",
		-- A ready check puts the group first while it runs (Queue.lua).
		-- The events the Camelot group frames listen to for it.
		"READY_CHECK",
		"READY_CHECK_FINISHED",
		-- The Manners macro made, deleted or moved in the macro window: its
		-- slot on an action bar is set again (Clicks.lua).
		"UPDATE_MACROS",
		-- A loading screen or a logout: the bar macro goes back to its first
		-- line (Clicks.lua). And the macro window loading, which the bar macro
		-- writes nothing under while it is open.
		"PLAYER_LEAVING_WORLD",
		"ADDON_LOADED",
		-- The screen's size or the UI's scale changed (a new resolution, the UI
		-- scale slider, a window moved to another monitor): the prompt is styled
		-- again, since the side the list hangs on and what else the style reads of
		-- the screen were worked out for the old one.
		"UI_SCALE_CHANGED",
		"DISPLAY_SIZE_CHANGED",
		-- Another Manners telling the author's that it buffed them (Clicks.lua,
		-- ns.HeardAddonMessage): asked of the prefix first, so it costs nothing.
		"CHAT_MSG_ADDON",
	}) do
		ns.Guard("RegisterEvent " .. event, function() self:RegisterEvent(event) end)
	end

	-- The game's Edit Mode opening and closing, where the client has one: the
	-- prompt is unlocked for it (Prompt/Button.lua, "Edit Mode").
	ns.Guard("Edit Mode", function() ns.WatchEditMode() end)

	-- A restriction beginning or ending (a fight, an encounter, a key, a match),
	-- on the clients that have restrictions: the probe's notes of which auras
	-- are hidden depend on it (addon:ADDON_RESTRICTION_STATE_CHANGED). The
	-- classic family has no such event, and asking for it would throw.
	if caps.family == "modern" then
		ns.Guard("RegisterEvent ADDON_RESTRICTION_STATE_CHANGED", function()
			self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
		end)
	end

	-- The player's own casts, on a frame of our own that asks the client for the
	-- player's alone: through AceEvent every cast in sight was dispatched (320-490
	-- ns each) to a handler that threw it away -- in a raid fight, about as much
	-- as the whole tick. The handlers keep their unit checks for a client without
	-- RegisterUnitEvent. The frame is made once, whatever calls OnEnable again.
	-- Other people's casts are not heard here: Favours.lua's cast watch hears them,
	-- and drops anything that is not a class buff with a table lookup before it
	-- asks the client anything. Companion.lua's frame hears UNIT_SPELLCAST_SUCCEEDED
	-- too, for the player's own casts alone (RegisterUnitEvent, and a unit check
	-- before any protected call where that is missing).
	for _, event in ipairs({
		"UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_SUCCEEDED",
		"UNIT_SPELLCAST_FAILED",
		-- The sweep over the prompt's icon follows casts starting, pushed back
		-- and stopped early.
		"UNIT_SPELLCAST_START",
		"UNIT_SPELLCAST_DELAYED",
		"UNIT_SPELLCAST_INTERRUPTED",
	}) do
		ns.Guard("RegisterEvent " .. event, function()
			local casts = ns.castEvents
			if not casts then
				casts = CreateFrame("Frame")
				casts:SetScript("OnEvent", function(_, event, ...) addon[event](addon, event, ...) end)
				ns.castEvents = casts
			end
			if type(casts.RegisterUnitEvent) == "function" then
				casts:RegisterUnitEvent(event, "player")
			else
				casts:RegisterEvent(event)
			end
		end)
	end

	-- The combat log only where the client is believed to have one: Forever
	-- and retail 12.0+ forbid the registration, and asking there would print
	-- a red line on every login. Armed only once the call went through, and
	-- everything that cares reads the flag, not caps.combatLog.
	if caps.combatLog then
		ns.Guard("RegisterEvent COMBAT_LOG_EVENT_UNFILTERED", function()
			self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
			ns.combatLogArmed = true
			ns.logScan.armed = true
		end)
	end
	-- Where there is no combat log to name who buffed you (Forever, retail, a classic
	-- client whose log was refused) the aura may name nobody, and the casts people
	-- make in sight are the one other witness: Favours.lua's cast watch.
	if not ns.combatLogArmed and ns.ArmCastWatch then ns.Guard("cast watch", ns.ArmCastWatch) end

	ns.Guard("StartScanner", function() self:StartScanner() end)
	ns.Guard("ApplyStyle", function() ns.Prompt:ApplyStyle() end)

	-- Say so out loud: silence is indistinguishable from failure.
	C_Timer.After(2, function()
		local buff = ns.ResolveBuff(true)
		-- A class with nothing to cast gets the greeting's sentence, not "no
		-- buff learned".
		local nothingToGive = caps.class ~= nil and ns.CLASSES_WITHOUT_BUFFS ~= nil
			and ns.CLASSES_WITHOUT_BUFFS[caps.class] == true
		-- The profile is shared, so off on one character is off on every alt.
		local off = not self.db.profile.enabled
		-- Nothing for anybody else and one of your own buffs to remind you of: a
		-- hunter or a shaman, a warlock before Unending Breath, or every spell
		-- switched off. Still a prompt, for yourself.
		local ownLive = not buff and ns.OwnBuffsLive()
		-- ...or with nothing at all of its own, and asking switched on (Ask.lua).
		local asking = not buff and nothingToGive and not ownLive and ns.AskLive ~= nil and ns.AskLive()
		if asking and not off then
			self:Print(L["build |cffffd100%s|r -- this class has no buffs for other players, so Manners asks them for theirs."]
				:format(tostring(ns.BUILD)))
		elseif not buff and nothingToGive and not ownLive and not asking then
			self:Print(L["build |cffffd100%s|r -- this class has no buffs to cast on other players."]:format(tostring(ns.BUILD)))
		elseif off then
			self:Print(L["build |cffffd100%s|r -- |cffff8080switched off on this profile|r; |cffffd100/manners on|r to start."]
				:format(tostring(ns.BUILD)))
		elseif buff then
			self:Print(L["build |cffffd100%s|r watching for buffs. Ready to cast |cffffd100%s|r."]:format(
				tostring(ns.BUILD), ns.BuffName(buff)))
		elseif ownLive and nothingToGive then
			self:Print(L["build |cffffd100%s|r -- this class has no buffs for other players, so Manners reminds you of your own."]
				:format(tostring(ns.BUILD)))
		elseif ownLive then
			-- Translators: its own sentence, like the one below it.
			self:Print(L["build |cffffd100%s|r watching your own buffs; nothing is offered to anybody else: %s."]
				:format(tostring(ns.BUILD), ns.NothingToCast()))
		else
			-- Translators: its own sentence, since the slot above takes a
			-- spell's name and a reason does not fit there in every language.
			self:Print(L["build |cffffd100%s|r watching for buffs. Ready to cast |cffffd100nothing -- %s|r."]:format(
				tostring(ns.BUILD), ns.NothingToCast()))
		end
		ns.SayAnchorCarried()
		-- The macro an older version made, while nothing else is going on.
		ns.SettleOldMacro()
		-- On this character's first login, what the thing is for, on the same delay
		-- (nothing printed before the chat frame exists is seen); guarded, and told
		-- whether the line above said the profile is off.
		ns.Guard("Welcome", ns.Welcome, false, off)
		-- Later, once the login's own lines have scrolled by: how to put Manners on a key, while it has none.
		if ns.KeyNudge then C_Timer.After(ns.KEY_NUDGE_AFTER, function() ns.Guard("key reminder", ns.KeyNudge, true) end) end
	end)
end

function addon:StartScanner()
	if self.scanTimer then self:CancelTimer(self.scanTimer) end
	self.scanTimer = self:ScheduleRepeatingTimer("Tick", self.db.profile.timing.scanInterval or 0.4)
end

function addon:Tick()
	if ns.Guard("Tick", addon.TickBody, self) then MendedScan() end
end

function addon:TickBody()
	local now = GetTime()
	-- All but the aura cache live in files that load after this one
	-- (Queue.lua, Clicks.lua), so they are read here and not at load.
	local owed, tried, LiveExpiry, TellLedger = ns.owed, ns.tried, ns.DebtExpiry, ns.TellLedger
	local SweepPendingClick, PruneSettled = ns.SweepPendingClick, ns.PruneSettled
	SweepAuraCache(now)
	-- On the tick, because the case it decides has no event: a /target that
	-- resolves nobody leaves the /cast with no aim, and the game says nothing.
	SweepPendingClick(now)
	-- Casts that went out and were not refused in their window have landed,
	-- which is what forgets a person's refusals.
	PruneSettled(now)
	ns.SweepRefusals(now)
	for name, entry in pairs(owed) do
		if LiveExpiry(entry) <= now then
			owed[name] = nil
			TellLedger("LetGo", name)
		end
	end
	for key, expiry in pairs(tried) do
		if expiry <= now then tried[key] = nil end
	end
	-- Every tick, fights included, since that is where people die; guarded so
	-- a failure there cannot stop the repaint below.
	ns.Guard("death watch", ns.WatchGroupDeaths, now)
	-- The walk of your own buffs a fight's aura events left due (Favours.lua,
	-- UNIT_AURA): one a tick however many came, and a favour filed first.
	ns.FlushOwnScan()
	-- Your own auras changed since the last tick: what Automatic remembers,
	-- in a fight and in town too (see RememberOwnBuffs), ahead of the repaint.
	if ns.ownAurasChanged then ns.Guard("remember own buffs", ns.RememberOwnBuffs) end
	-- Before the repaint, which then puts the prompt back.
	ns.EndSnoozeIfDue(now)
	ns.Prompt:Refresh()
	-- The consumables button, when it is switched on (Prompt/Supplies.lua):
	-- with it off and never made, a scan pays nothing for it, not even a pcall.
	local supplies = ns.Supplies
	if supplies and supplies:Wanted() then ns.Guard("consumables button", supplies.Refresh, supplies, now) end
	-- The break-free button, for a character with the ability, out of a fight
	-- (Prompt/BreakFree.lua), only when something about it changed: an idle
	-- scan pays nothing for it, with the ability or without, switched on or off.
	local breakFree = ns.BreakFree
	if breakFree and breakFree:Wanted() then ns.Guard("break free", breakFree.Refresh, breakFree) end
	local mendPet = ns.MendPet
	if mendPet and mendPet:Wanted() then ns.Guard("mend pet", mendPet.Refresh, mendPet) end
	local cureFight = ns.CureFight
	if cureFight and cureFight:Wanted() then ns.Guard("cure in a fight", cureFight.Refresh, cureFight) end
	local fightKey = ns.FightKey
	if fightKey and fightKey:Wanted() then ns.Guard("fight key", fightKey.Refresh, fightKey) end
	local wards = ns.ReactiveWards
	if wards and wards:Wanted() then ns.Guard("reactive wards", wards.Refresh, wards) end
	local actions = ns.CombatActions
	if actions and actions:Wanted() then ns.Guard("combat actions", actions.Refresh, actions) end
	-- A companion pet out of the journal (Companion.lua), with its switch on:
	-- off, a scan pays nothing for it.
	local pet = ns.Pet
	if pet and pet:Wanted() then ns.Guard("companion pet", pet.Tick, pet, now) end
	-- Other Manners users in the group (Share.lua): the roster read again or a
	-- hello said, when one is due. With none due a scan pays nothing for it.
	local share = ns.Share
	if share and share.due and share.due <= now then ns.Guard("share", share.Tick, share, now) end
end

function addon:ProfileDeleted(event, _, name)
	ns.ProfileChangedForUndo(event, name)
end

function addon:ProfileCreated()
	local modules = _G.MannersAPI
	if modules and type(modules.MigrateOptionalModules) == "function" then
		modules:MigrateOptionalModules(false)
	end
end

-- Services may expose a pet-cast buff. The module owns the real event frame;
-- this legacy callback is also what old diagnostics used to invalidate it.
function addon:UNIT_PET(_, unit)
	if unit == "player" then ns.ForgetPetBuffs() end
end

-- `event` is AceDB's, and nil when an import or its undo calls this itself.
function addon:RefreshConfig(event)
	ns.Guard("ClampSettings", ns.ClampSettings)
	local modules = _G.MannersAPI
	if modules and type(modules.MigrateOptionalModules) == "function" then
		modules:MigrateOptionalModules(event == "OnProfileChanged"
			and SavedProfileExisted(self.db, rawget(_G, "MannersDB")))
	end
	if modules and type(modules.Fire) == "function" then
		modules:Fire("ProfileChanged", self.db.profile, event)
	end
	-- The bag count only holds what the Who-to-buff switches said when it was
	-- taken; a profile's own switches may differ.
	ns.ForgetScrolls()
	-- A profile switched to may just have been carried over; chat exists now.
	ns.SayAnchorCarried()
	-- Guarded like the login's: a profile the clamp could not mend must not
	-- take the scanner below with it.
	ns.Guard("ApplyStyle on profile change", ns.Prompt.ApplyStyle, ns.Prompt)
	-- The box of buffs given follows the new profile's switch (givenBox).
	if ns.LedgerBox then ns.Guard("given box", ns.LedgerBox.Refresh) end
	ns.Prompt:InvalidateMacro()
	-- Guarded: nil if Options/Launcher.lua failed to load, and a throw here
	-- would take StartScanner with it.
	ns.Guard("RefreshMinimapButton", ns.RefreshMinimapButton)
	-- An import's undo belongs to the profile it was made on:
	-- ProfileChangedForUndo decides what a switch, copy or reset does to it,
	-- and an import or its undo calling this ends it (an import sets it again).
	if event == nil then
		ns.ForgetImportUndo()
	else
		ns.ProfileChangedForUndo(event)
	end
	self:StartScanner()
	-- Every setting changed at once, the on switch among them, and the
	-- launcher's text is only put back from here.
	ns.RepaintOptions()
end

---------------------------------------------------------------------------
-- events
--
-- The client's events that are no one section's own: the spellbook changing,
-- your target, dying and coming back, and a fight starting and ending.
---------------------------------------------------------------------------

local lastProbe = 0

-- SPELLS_CHANGED fires often, so the probe is rate-limited -- with a trailing
-- edge, so a buff learned in the middle of a burst (a trainer visit) is still
-- noticed.
local probeQueued = false
-- Tracking changed: the next scan reads the minimap's list afresh, and the
-- one you switched on is remembered for Automatic.
function addon:MINIMAP_UPDATE_TRACKING()
	ns.ForgetTrackingList()
	ns.ownAurasChanged = true
	-- Changed while you are alive: the list is current again after a death,
	-- whatever it says (ReadOwnFamily, GitHub issue 55). Not while dead or a
	-- ghost, when the change may be the death's own.
	if plain(UnitIsDeadOrGhost("player")) ~= true then
		for _, family in ipairs(ns.GetOwnFamilies(playerClass) or {}) do
			if family.tracking then ns.NoteCastSinceDeath("own:" .. family.key) end
		end
	end
end

-- A mage's scrolls and every class's weapon enhancements (Core.lua's own
-- buffs): the bags changed, so their counts are read again when next asked; the
-- same for the weapon in each hand. Nothing else is read here, and nothing for
-- a class with none.
function addon:BAG_UPDATE_DELAYED() ns.ForgetScrolls() end
function addon:PLAYER_EQUIPMENT_CHANGED() ns.ForgetHands() end
function addon:TRADE_SKILL_SHOW() ns.craftWindowOpen = true end
function addon:TRADE_SKILL_CLOSE() ns.craftWindowOpen = false end

-- A temporary enchant went on a weapon or came off: your own buffs are read
-- again on the next tick, which writes the one on the weapon down for
-- Automatic, rather than at the next change of anything else. Nothing is read
-- here; the event fires for each weapon and for each change of its time.
function addon:WEAPON_ENCHANT_CHANGED() ns.ownAurasChanged = true end

-- A talent taken or given back, or another spec made active: which way you
-- lean is read again when Automatic next weighs two items (Best). Nothing is
-- read here.
function addon:CHARACTER_POINTS_CHANGED() ns.ForgetLean() end
function addon:PLAYER_TALENT_UPDATE() ns.ForgetLean() end
function addon:ACTIVE_TALENT_GROUP_CHANGED() ns.ForgetLean() end
function addon:TRAIT_CONFIG_UPDATED() ns.ForgetLean() end

-- Moving (ns.StillCut): the prompt, its bar macro and the consumables button
-- let go of one of yours that moving cuts short at once, not at the next scan.
function addon:PLAYER_STARTED_MOVING()
	local now = GetTime()
	ns.NoteMoving(now, true)
	if InCombatLockdown() then return end
	local Prompt = ns.Prompt
	if Prompt and Prompt.state and ns.StillCut(Prompt.state.current, now) then ns.Guard("moving", Prompt.Refresh, Prompt) end
	local supplies = ns.Supplies
	if supplies and supplies:Wanted() and ns.StillCut(supplies:Current(), now) then
		ns.Guard("moving supplies", supplies.Refresh, supplies, now)
	end
end
function addon:PLAYER_STOPPED_MOVING() ns.NoteMoving(GetTime(), false) end

-- Putting an enhancement over the one a weapon carries makes the game ask
-- whether to replace it (REPLACE_ENCHANT, a StaticPopup of the same name
-- whose YES calls C_Item.ReplaceEnchant), a top-up of one running low
-- included. That question is the player's to answer, and Manners never
-- answers it: it does not listen for the event, call that function or hide the
-- popup. Nothing shows that a call from an event handler is allowed, and a
-- Blizzard popup hidden from addon code risks taint.

function addon:SPELLS_CHANGED()
	local now = GetTime()
	if now - lastProbe < 5 then
		if not probeQueued and C_Timer and C_Timer.After then
			probeQueued = true
			C_Timer.After(5 - (now - lastProbe), function()
				probeQueued = false
				lastProbe = GetTime()
				ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
			end)
		end
		return
	end
	lastProbe = now
	ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
end

-- The probe notes, per aura id, whether the client calls it secret at that
-- moment, and the restrictions in force decide that. One taken inside a
-- restriction (a /reload mid-fight, a key under way) notes every buff as
-- hidden, and UnitHasBuff then answers "cannot tell" for everybody until the
-- next loading screen or spellbook change, long after the client reads the
-- auras again. So the probe is taken again when a restriction ends -- the
-- client's word of it, or the fight ending -- if it noted anything hidden and
-- the client no longer hides auras. Only then: the other way round (a
-- restriction beginning after the probe) is asked at read time, in UnitHasBuff.
function addon:ADDON_RESTRICTION_STATE_CHANGED()
	local hidden = false
	for _, info in pairs(caps.buffs) do
		for _, secret in pairs(info.secrecy) do
			if secret == true then hidden = true end
		end
	end
	if not hidden then return end
	local ask = C_Secrets and C_Secrets.ShouldAurasBeSecret
	if type(ask) == "function" and plain(ask()) == true then return end
	ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
end

-- A deliberate choice of somebody backed off (see NoteRefusal) tries them
-- again: the back-off must never keep the player from somebody they point at.
-- The prompt's own macro targets and hands back inside a press, and those are
-- not choices, so a change this close to a press is ignored.
function addon:PLAYER_TARGET_CHANGED()
	-- Who you now target, a press's own /target too: their buff may land once the
	-- target is handed back (Favours.lua, NoteSeenPlayer).
	if ns.NoteSeenPlayer then ns.NoteSeenPlayer("target") end
	local at = ns.pressAt
	if at and GetTime() - at < 0.5 then return end
	ns.LiftBackoff(ns.UnitFullName("target"))
	-- Whether the macro hands your target back or clears it depends on whether
	-- you have one (Prompt/Macro.lua, HandBack): armed again now rather than at
	-- the next scan, for the bar macro that carries it (Clicks.lua).
	local P = ns.Prompt
	if P and P.state.current and not InCombatLockdown() then
		ns.Guard("hand-back", P.ApplyTarget, P, P.state.current, P.state.phraseArmed ~= true)
	end
end

-- A loading screen or a logout (Clicks.lua, click macro); the next
-- PLAYER_ENTERING_WORLD (Favours.lua) lets it go.
function addon:PLAYER_LEAVING_WORLD()
	ns.craftWindowOpen = false
	ns.NoteMoving(GetTime(), false)
	if ns.ParkMacroBody then ns.Guard("bar macro", ns.ParkMacroBody) end
end

-- Blizzard_MacroUI loads when the macro window is first opened.
function addon:ADDON_LOADED(_, name)
	if name == "Blizzard_MacroUI" and ns.WatchMacroWindow then ns.Guard("macro window", ns.WatchMacroWindow) end
end

-- Not per scan: the client fires these when the display changes, and once for
-- each such change. The style is applied out of combat at once; in a fight
-- ApplyStyle keeps it for the fight's end (pendingStyle, flushed by
-- PLAYER_REGEN_ENABLED), as it does for every other restyle.
function addon:UI_SCALE_CHANGED()
	if ns.Prompt then ns.Guard("restyle for the display", ns.Prompt.ApplyStyle, ns.Prompt) end
end
addon.DISPLAY_SIZE_CHANGED = addon.UI_SCALE_CHANGED

-- Said once on each arrival somewhere you rest; a secret or unanswered read
-- (ns.Resting gives nil) counts as not resting.
local restSaid
function addon:PLAYER_UPDATE_RESTING()
	if ns.Resting() ~= true then restSaid = false return end
	if restSaid then return end
	if plain(InCombatLockdown()) == true then return end
	restSaid = true
	ns.Guard("resting reagents", ns.NoteRestingStock, ns.db.profile)
end

function addon:PLAYER_DEAD()
	-- A death takes your buffs: see ns.GoneWithDeath.
	ns.NoteDeath(GetTime())
	ForgetAllWorn(plain(UnitGUID("player")))
	ns.ForgetTrackingList()
	if ns.Prompt then ns.Prompt:Refresh() end
end
function addon:PLAYER_ALIVE()
	ns.ForgetTrackingList()
	if ns.Prompt then ns.Prompt:Refresh() end
end
function addon:PLAYER_UNGHOST()
	ns.ForgetTrackingList()
	if ns.Prompt then ns.Prompt:Refresh() end
end

-- Combat freezes the secure attributes: until the fight ends the button runs
-- whatever macro it had when the fight started, and the panel must show that
-- hold. The client fires this just before lockdown begins (InCombatLockdown()
-- is still false; other addons call protected methods from it), so a Refresh
-- now re-aims the macro while it still can, and a second one next frame,
-- under lockdown, paints the hold.
function addon:PLAYER_REGEN_DISABLED()
	ns.Trail("fight", "a fight started")
	ns.fightTally.started = GetTime()
	-- First, while the button can still be touched: a drag held into the pull
	-- is let go of and its position kept, rather than released in the fight.
	if ns.Prompt then ns.Guard("drag at fight start", ns.Prompt.FinishDragForFight, ns.Prompt) end
	-- The move tools of an unlocked prompt come down with it; nothing is written.
	if ns.PromptMove then ns.Guard("prompt move at fight start", ns.PromptMove.FightStarted) end
	-- A list row holds a macro only for the length of a press, so this finds
	-- nothing unless a press was cut short; but the fight freezes whatever it
	-- finds, and a row must never be left aimed at somebody.
	if ns.Prompt then ns.Guard("rows at fight start", ns.Prompt.DisarmRows, ns.Prompt) end
	-- Somebody who asked for a buff is not let go while you cannot offer it.
	ns.Guard("requests at fight start", ns.HoldRequestsForFight)
	-- The pull ends the sweep a ready check started; before the repaint below.
	ns.Guard("ready check at fight start", ns.EndReadyCheck)
	-- The macro armed now serves every press in the fight whatever the player
	-- targets meanwhile, so it hands the target back even for somebody who is
	-- the target now. See STRATEGIES.target.
	if ns.Prompt then ns.Prompt.armedForFight = true end
	if ns.Prompt then ns.Guard("combat hold", ns.Prompt.Refresh, ns.Prompt) end
	-- After that repaint wrote the bar macro, and still before the lockdown:
	-- whether the fight takes the prompt off the screen (Prompt/Fight.lua,
	-- Hide the prompt in a fight).
	if ns.Prompt then ns.Guard("hide for the fight", ns.Prompt.ArmFightHide, ns.Prompt) end
	-- And, with the prompt left up, the rota its presses step through in the
	-- fight (Prompt/Fight.lua): the queue as that repaint built it.
	if ns.Prompt then ns.Guard("rota for the fight", ns.Prompt.ArmFightRota, ns.Prompt) end
	-- A spell picked under In a fight, my key casts takes the prompt's keys
	-- for the fight (Modules/Combat/FightKey.lua), whatever the prompt holds,
	-- and given back at the end; before the cure's own claim on the key.
	if ns.FightKey then ns.Guard("fight key", ns.FightKey.Take, ns.FightKey) end
	-- With both verdicts in: a prompt that holds nothing lends its key to the
	-- cure button (Modules/Combat/CureFight.lua, off by default).
	if ns.CureFight then ns.Guard("cure on the prompt's key", ns.CureFight.ArmPromptKey, ns.CureFight) end
	if ns.CombatActions then ns.Guard("combat actions at fight start", ns.CombatActions.Take, ns.CombatActions) end
	-- Nothing of yours is used in a fight: the consumables button goes now,
	-- before the lockdown, and its snippet makes sure of it at the lockdown.
	if ns.Supplies then ns.Guard("consumables button", ns.Supplies.Refresh, ns.Supplies) end
	C_Timer.After(0, function()
		if ns.Prompt then ns.Guard("combat hold", ns.Prompt.Refresh, ns.Prompt) end
	end)
	-- The Prompt tab's controls cannot act in a fight and the tab says so while
	-- drawn, so it is redrawn at both ends of the fight.
	ns.RepaintOptions()
end

function addon:PLAYER_REGEN_ENABLED()
	ns.Trail("fight", "the fight ended")
	-- An unlocked prompt is up to be moved again (Prompt/Move.lua).
	if ns.PromptMove then ns.Guard("prompt move after the fight", ns.PromptMove.FightEnded) end
	-- Before any release below: what the fight did is still readable.
	ns.Guard("fight summary", ns.FightSummary)
	-- First, so everything below reads the buffs as the probe now has them.
	ns.Guard("restriction ended", self.ADDON_RESTRICTION_STATE_CHANGED, self)
	-- What the fight withheld is asked again on the next scan rather than three
	-- seconds on, and a probe made in the fight is made again (see
	-- caps.probedInFight), once more a few seconds on should the client still
	-- be withholding: before the repaint below, so it reads afresh.
	if caps.probedInFight then
		ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
		if caps.probedInFight and C_Timer and C_Timer.After then
			C_Timer.After(3, function()
				if caps.probedInFight and not InCombatLockdown() then
					ns.Guard("ProbeCapabilities", ns.ProbeCapabilities)
				end
			end)
		end
	end
	ns.ForgetRefusals()
	if ns.ForgetUnreadPassersBy then ns.ForgetUnreadPassersBy() end
	-- A buff that landed after the fight's last tick, walked now so its favour
	-- is filed before the repaint below offers anybody.
	ns.FlushOwnScan()
	-- Secure frames cannot be restyled or retargeted in combat, so what was
	-- deferred is flushed here. ApplyStyle ends in a Refresh; with nothing
	-- deferred, a Refresh alone takes the hold off now rather than at the next
	-- scan. The macro stops being built for a fight first, so that Refresh
	-- drops the hand-back for somebody already the target.
	if ns.Prompt then ns.Prompt.armedForFight = false end
	-- Requests held through the fight get their minute from now, before the
	-- Refresh below so it can offer them.
	ns.Guard("requests after the fight", ns.RequestsAfterFight)
	-- A prompt the fight took off the screen is armed afresh and shown by the
	-- repaint below, as any repaint arms and shows it (Prompt/Fight.lua).
	if ns.Prompt then ns.Guard("fight hide release", ns.Prompt.ReleaseFightHide, ns.Prompt) end
	-- The rota let go; the repaint below arms the prompt afresh (Prompt/Fight.lua).
	if ns.Prompt then ns.Guard("fight rota release", ns.Prompt.ReleaseFightRota, ns.Prompt) end
	-- The prompt's break-free line off before the repaint below, and the
	-- break-free button armed for the next fight (Prompt/BreakFree.lua).
	if ns.BreakFree then ns.Guard("break free release", ns.BreakFree.Release, ns.BreakFree) end
	if ns.Prompt and ns.Prompt.pendingStyle then
		ns.Prompt:ApplyStyle()
	elseif ns.Prompt then
		ns.Guard("combat release", ns.Prompt.Refresh, ns.Prompt)
	end

	ns.RepaintOptions()
	-- The bar macro's hold for a cooldown still running as the fight ends
	-- (Clicks.lua).
	if ns.NoteBarCooldown then ns.Guard("bar macro cooldown", ns.NoteBarCooldown) end

	-- A first greeting stood down by a fight gets another go; on every other
	-- fight the flag is read first and this returns at once.
	ns.Guard("Welcome", ns.Welcome)
	-- The reminder to set a key, stood down by a fight, is said as it ends.
	if ns.KeyNudge then ns.Guard("key reminder", ns.KeyNudge) end
	-- And the old macro, for the same reason: it cannot be edited in a fight.
	if ns.SettleOldMacro then ns.SettleOldMacro() end
	-- And the macro's slot on an action bar, for what the fight held back
	-- (Clicks.lua): the prompt's own Refresh above arms what is owed now.
	if ns.ResyncMacroSlot then ns.Guard("macro slot", ns.ResyncMacroSlot) end
	-- A hunter's Mend Pet button armed for the next fight (Prompt/MendPet.lua).
	if ns.MendPet then ns.Guard("mend pet release", ns.MendPet.Release, ns.MendPet) end
	-- The cure button taken down and armed for the next fight (Prompt/CureFight.lua).
	if ns.CureFight then ns.Guard("cure fight release", ns.CureFight.Release, ns.CureFight) end
	-- The prompt's keys given back (Modules/Combat/FightKey.lua).
	if ns.FightKey then ns.Guard("fight key release", ns.FightKey.Release, ns.FightKey) end
	-- The ward buttons taken down and armed for the next fight.
	if ns.ReactiveWards then ns.Guard("reactive wards release", ns.ReactiveWards.Release, ns.ReactiveWards) end
	if ns.CombatActions then ns.Guard("combat actions release", ns.CombatActions.Release, ns.CombatActions) end
end

-- Kept in SavedVariables so the probe -- and whatever the console has printed
-- since -- can be read off disk without logging in or transcribing chat.
function ns.WriteProbe()
	MannersDB = MannersDB or {}
	MannersDB.console = ns.console
	local dump = {
		at = date("%Y-%m-%d %H:%M:%S"),
		version = (GetBuildInfo()),
		toc = select(4, GetBuildInfo()),
		flavour = caps.flavour,
		family = caps.family,
		-- Which spell tables the flavour was given: flavours share sets, and an
		-- unrecognised client gets one by guess.
		buffData = ns.BUFFS_SOURCE,
		buffDataMissing = ns.BUFFS_MISSING,
		combatLog = caps.combatLog,
		combatLogProbe = caps.combatLogProbe,
		-- What the second source actually did, beside what the client was
		-- thought to allow: armed and silent is a different bug from never armed.
		combatLogArmed = ns.logScan.armed,
		combatLogSeen = ns.logScan.applied,
		combatLogFiled = ns.logScan.noted,
		secretRestrictions = caps.secretRestrictions,
		conditionalTargeting = caps.conditionalTargeting,
		unitConditionals = caps.unitConditionals,
		targetExact = caps.targetExact,
		unitNameIsSurname = caps.unitNameIsSurname,
		class = caps.class,
		getUnitAuraBySpellID = caps.getUnitAuraBySpellID,
		hasSecrets = caps.hasSecrets,
		aurasSecretNow = caps.aurasSecretNow,
		namePlates = caps.namePlates,
		anyKnown = caps.anyKnown,
		anyReadable = caps.anyReadable,
		buffs = {},
	}
	for key, info in pairs(caps.buffs) do
		dump.buffs[key] = {
			name = info.name,
			known = info.known,
			knownGroup = info.knownGroup,
			groupRank = info.groupRank,
			groupReagent = info.groupReagent,
			topRank = info.topRank,
			readable = info.readable,
			secrecy = info.secrecy,
			-- The ids this client does not have, listed: fixing it means editing
			-- exactly those.
			unresolved = info.unresolved,
		}
	end
	MannersDB.probe = dump
end
