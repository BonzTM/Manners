-- Manners -- a press on the prompt: PreClick aims the macro at the last
-- moment, PostClick files what the press was.
--
-- Both are set on the button by Create (Panel.lua) from Button.lua's list, and
-- are written out rather than inside Create: Lua 5.1 allows a function 60
-- upvalues, a closure's count against the function it sits in, and written
-- inline they took Create() past the limit, so the prompt failed to load at
-- all (beta.6).

local _, ns = ...
local L = ns.L
local Prompt = ns.Prompt
local S, R, lib = Prompt.state, Prompt.regions, Prompt.lib
local InCombatLockdown = _G.InCombatLockdown
local GetTime = _G.GetTime
local owed = ns.owed
local NoteVerdicts, Retired, LightFuse = lib.NoteVerdicts, lib.Retired, lib.LightFuse

-- When PreClick last took a press: one press delivers a down and an up, and
-- each is counted once. PostClick's own stamps (clickAt, skipAt) are kept on
-- the state it files against, the prompt's or a list row's, so a press on one
-- never swallows a press on another.
local lastPreClickAt
-- Its own stamp rather than one of the three above: the refusal it rate-limits
-- happens on presses none of those are counting.
local lastStaleAt

-- What the last resolved press left on the button. The debounce may skip
-- re-resolving only while the button still holds this.
local pressKey
-- Whether the press being resolved is on somebody the fresh queue no longer
-- holds (the hold or the empty-queue fuse kept them). Their entry's range
-- reading is from a scan the latest one overruled, so it says nothing about
-- whether a shout reached them. Set in PreClick, read and cleared in PostClick.
local pressStale

-- How many names PostClick has written into ns.lastGave since it was last
-- emptied.
local lastGaveCount = 0
local LAST_GAVE_CAP = 400

-- The moment of a press the cooldown turned away, stamped in PreClick and
-- consumed by PostClick in the same frame. Stamped ahead of the combat return:
-- in a fight only the bookkeeping can be refused.
local cooldownPressAt
-- ...and what the button held when the guard disarmed it, so PostClick can put
-- it back; left disarmed, a fight starting before the next scan froze the
-- prompt empty.
local guardedEntry
-- ...and the spoken line it carried, put back with it so the tooltip and the
-- next press quote the same roll.
local guardedPhraseKey, guardedPhraseText, guardedPhraseSource

-- The one question the click path asks. Deliberately not Core's "is the addon
-- switched on", which governs bookkeeping; this governs whether the button in
-- front of somebody should fire.
local function PromptIsLive()
	local db = ns.db and ns.db.profile
	if not db or not db.enabled then return false end
	-- Unlocked is drag mode, and a prompt being dragged must not cast.
	if not db.prompt.locked then return false end
	if S.testMode then return false end
	-- Belt and braces: BuildQueue already returns nothing with nothing to
	-- cast, so no mutation of this line can go red. It keeps the click path
	-- stating the same condition the panel does.
	if not ns.CanCastAnything() then return false end
	return true
end

-- The spell the press casts, by id, for the client's word on whether it can
-- go now: a group cast's own, else the best rank learned, as the queue asks.
local function PressSpell(entry)
	if entry.groupCast and entry.groupCast.spell then return entry.groupCast.spell end
	local info = ns.BuffInfo(entry.buff)
	return (info and info.topRank) or (entry.buff.ranks and entry.buff.ranks[1])
end

-- Whether PreClick leaves the spoken line out of this press. A macro runs
-- every line even when its /cast fails, and a line said cannot be taken back
-- (beta.8: two thank-yous, no buff; then "The Light already likes you,
-- Weirbeard Jenkins" over "Out of range."). So out of combat the line goes in
-- only for a press known to land -- "if I can't buff someone, I should not
-- say anything" -- and anything the client will not answer is a no:
--   - not turned down by the scan PreClick has just made (`verdicts`, its
--     second return): the hold and the fuse still press somebody it found
--     covered, dead or out of reach since, or with everybody refused for
--     your own state (dead, on a taxi). "far" is only the nearness check;
--   - a token naming them now (ns.UnitFor): a remembered passer-by or a
--     tokenless favour has none, and the scan's token may name somebody else;
--   - alive: the hold and the fuse keep somebody a moment after they die, and
--     a range check measures distance, not life;
--   - in reach, asked as the scan asks it (ns.ReachNow), and for a shout
--     surely inside its own radius (ns.ShoutSure): the scan's reach for a
--     shout is looser than the shout on purpose;
--   - the global cooldown, your own cast and the spell's own cooldown over;
--   - the spell usable, mana included, where the client says;
--   - you not up in the air on a flying mount, where the cast fails ("You are
--     mounted") unless the client drops you off it (ns.FlyingCastFails).
-- Line of sight no call can tell. The press itself goes out either way, and
-- the line rolled for them is kept (ApplyTarget re-rolls only for somebody
-- new), so a press that lands says it.
local function HoldLine(entry, verdicts)
	local speech = ns.db and ns.db.profile.speech
	-- Nothing to say, so nothing to judge, and no tokens walked.
	if not (speech and speech.enabled) then return false end
	if not (entry and entry.buff and entry.name) then return true end
	-- A line to them in the last minute (Macro.lua, ns.LineRested), as the
	-- arming asks it, so the tooltip and the press agree.
	if not ns.LineRested(ns.LineSpeaker(entry), GetTime()) then return true end
	if verdicts == true or (type(verdicts) == "table" and verdicts[entry.name] == true) then return true end
	local unit = ns.UnitFor(entry.name, entry.unit)
	if not unit then
		-- With friendly nameplates off a passer-by seldom has a token: said
		-- once a session (Speech.lua).
		ns.NoteTokenlessHold(entry)
		return true
	end
	local deadOrGhost = _G.UnitIsDeadOrGhost
	if type(deadOrGhost) ~= "function" or ns.plain(deadOrGhost(unit)) ~= false then return true end
	if ns.ReachNow(unit, entry.buff) ~= true then return true end
	if entry.buff.selfCast and ns.ShoutSure(unit) ~= true then return true end
	local spell = PressSpell(entry)
	if not ns.CastReady(spell) then return true end
	local usable = C_Spell and C_Spell.IsSpellUsable
	if type(usable) ~= "function" then usable = _G.IsUsableSpell end
	-- Through safecall: the call's shape differs between client generations.
	if spell and ns.safecall(usable, spell) == false then return true end
	if ns.FlyingCastFails() then return true end
	return false
end

-- A cast can take a moment for the client to report. The debt that was on the
-- prompt at press time is the only one this press may settle; a favour arriving
-- before the answer must survive as a new, separate debt.
local function SnapshotPressDebts(pending)
	local debts = {}
	local function remember(name)
		if type(name) == "string" then debts[name] = owed[name] end
	end
	remember(pending.name)
	if pending.group then
		for _, name in ipairs(pending.group.members) do remember(name) end
	end
	for _, key in ipairs({ "shoutMembers", "wideMembers" }) do
		for _, name in ipairs(pending[key] or {}) do remember(name) end
	end
	pending.debts = debts
end

-- For /manners selftest (Selftest.lua), which asks it of your target.
ns.HoldLine = HoldLine
-- For the bar macro's hold at the end of a cooldown (Clicks.lua).
ns.PressSpell = PressSpell

-- A press on an empty prompt -- its key, or the bar macro (OnBarClick) -- says
-- why it is empty, or it looks like a broken binding. Commands and option
-- names go in as arguments: they are not translated. Answers whether the
-- prompt was empty.
local function ExplainEmpty(now)
	if not R.button:IsShown() then
		local db = ns.db and ns.db.profile
		if db and not db.enabled then
			ns.addon:Print(L["Manners is |cffff8080switched off|r -- %s to start again."]
				:format("|cffffd100/manners on|r"))
		elseif ns.SnoozeLeft(now) then
			ns.addon:Print(L["Manners is snoozed %s -- %s brings the prompt back now."]
				:format(ns.SnoozeEndsAt(), "|cffffd100/manners snooze off|r"))
		elseif ns.HiddenWhileMounted() then
			ns.addon:Print(L["the prompt stays away while you are mounted -- get off, or switch off %s (%s)."]
				:format("|cffffd100" .. L["Hide the prompt while I'm mounted"] .. "|r", ns.TabName("when.hideMounted")))
		elseif ns.HiddenWhileFishing() then
			ns.addon:Print(L["the prompt stays away while you fish, but for a lure -- put the pole away, or switch off %s (%s)."]
				:format("|cffffd100" .. L["Hide the prompt while I'm fishing"] .. "|r", ns.TabName("when.hideFishing")))
		elseif ns.HiddenWhileCrafting() then
			ns.addon:Print(L["the prompt stays away while you craft -- close the profession window, or switch off %s (%s)."]
				:format("|cffffd100" .. L["Hide the prompt while I'm crafting"] .. "|r", ns.TabName("when.hideCrafting")))
		elseif not ns.CanCastAnything() then
			local class = ns.caps.class
			if (class and ns.CLASSES_WITHOUT_BUFFS and ns.CLASSES_WITHOUT_BUFFS[class]) or ns.OnlyTalentBuffs() then
				ns.addon:Print(ns.NO_CLASS_BUFFS)
			else
				ns.addon:Print(L["nothing learned to cast yet."])
			end
		elseif ns.SavingMana() then
			-- The option goes in by its own key, so a translation names the
			-- label the window shows.
			local _, resume = ns.SavingMana()
			-- What is still offered while saving, as "While saving mana, still offer"
			-- and "Myself" have it (ns.ManaFloorKept): your own buff is named
			-- wherever it is kept (Queue.lua, SelfEntry).
			local kept = ns.ManaFloorKept()
			local line = kept == "askedself"
				and L["nobody to buff right now -- saving mana until you are back to %d%%, so only your own buff and people who buffed you or asked are offered. The floor is %s (%s)."]
				or kept == "asked"
				and L["nobody to buff right now -- saving mana until you are back to %d%%, so only people who buffed you or asked are offered. The floor is %s (%s)."]
				or kept == "self"
				and L["nobody to buff right now -- saving mana until you are back to %d%%, so only your own buff is offered. The floor is %s (%s)."]
				or L["nobody to buff right now -- saving mana until you are back to %d%%, so nothing is offered. The floor is %s (%s)."]
			ns.addon:Print(line:format(resume, "|cffffd100" .. L["Save mana below"] .. "|r", ns.TabName("when.manaFloor")))
		elseif ns.PlaceHeldLine and ns.PlaceHeldLine(now) then
			-- A place rule holding everybody back, named with its switch, as the
			-- launcher and the options window's strip say it (Options/Launcher.lua).
			ns.addon:Print(ns.PlaceHeldLine(now))
		elseif ns.PassersHeld and ns.PassersHeld(now) and db.sources.strangers == true then
			-- Out in the world with Only in cities and inns on: passers-by are
			-- left alone, ahead of the nameplates below, which then matter to
			-- nobody it would offer.
			ns.addon:Print(L["nobody to buff right now -- out in the world passers-by are left alone: %s (%s)."]
				:format("|cffffd100" .. L["Only in cities and inns"] .. "|r", ns.TabName("who.restingOnly")))
		elseif db and db.sources and db.sources.strangers == true and ns.caps.hasClassBuffs == true
			and #ns.CastableBuffs() > 0
			and not ns.OnlyReachesGroup() and not (db.filters.restingOnly == true and ns.Resting() == false)
			and ns.FriendlyPlatesOff() then
			-- Nobody found, and passers-by are seen through the friendly
			-- nameplates the game has off. The test of Who to buff's note and
			-- button, so the line names a button that is there, and not while
			-- the city rule turns passers-by down whatever the nameplates say.
			ns.addon:Print(L["nobody to buff right now -- friendly nameplates are off, and passers-by are seen through them. %s (%s) turns them on."]
				:format("|cffffd100" .. L["Show friendly nameplates"] .. "|r", ns.TabName("who.strangersShowPlates")))
		else
			ns.addon:Print(L["nobody to buff right now."])
		end
		return true
	end
	return false
end

-- The same, said only with "Tell me in chat what Manners is doing" on: a key held
-- or a macro spammed on an empty prompt was a line at every press all day. The
-- press is still answered as empty, whatever is said about it.
local function ExplainEmptyPress(now)
	local db = ns.db and ns.db.profile
	if db and db.verbose == false then return not R.button:IsShown() end
	return ExplainEmpty(now)
end

-- PreClick runs before the secure handler reads the attributes, so out of
-- combat the target is re-resolved at the last moment: a nameplate token may
-- since have been recycled to somebody else. Every mouse button
-- arrives ("AnyDown"); only the left one casts. A held key's release arrives
-- too (`down` false): it runs no macro and is no press, so it is ignored here
-- and in PostClick (nil counts as down: a click a script made has no phase).
local function OnPreClick(self, mouseButton, down)
	if down == false then return end
	if mouseButton and mouseButton ~= "LeftButton" then return end
	local now = GetTime()
	-- The macro's own /target and hand-back are not the player choosing
	-- anybody; Core's PLAYER_TARGET_CHANGED ignores changes this close to it.
	ns.pressAt = now

	-- Asked before the combat return: in combat the frozen macro still goes
	-- out, and the bookkeeping can still be refused where the macro cannot.
	local ready, left = ns.CastReady()
	-- In combat a press late in the cooldown is queued by the client, so it
	-- counts as ready. Out of combat the whole cooldown is held back: a queued
	-- /cast would fire after /targetlasttarget.
	if InCombatLockdown() and not ready and left <= ns.SpellQueueWindow() then
		ready = true
	end
	-- An ask (Ask.lua) casts nothing: its macro is one line, which no cooldown
	-- and no cast of your own holds back. Out of a fight only, where no ask is
	-- ever on the button; what the cooldown had left is kept for a press the
	-- scan below turns into a cast after all.
	local askLeft
	if not ready and not InCombatLockdown() and S.current and S.current.ask then
		ready, askLeft = true, left
	end
	-- Nor does a thank-you (ThankPress.lua): nothing is cast, and nothing armed.
	if not ready and not InCombatLockdown() and S.current and S.current.thank then
		ready, askLeft = true, left
	end
	-- Nor a moment with a hunter's pet (HunterPet.lua): an emote. Care for it
	-- is a cast, held back as any is (a Feed Pet refused would eat the food);
	-- a share of the meal casts Feed Pet: held back as any cast is.
	if not ready and not InCombatLockdown() and S.current and S.current.bond and not S.current.item then
		ready, askLeft = true, left
	end
	-- Then the combat return: in combat nothing below can change the macro,
	-- since the attributes are frozen, so neither the target nor the spoken
	-- line (range, a refusal) is looked at again until the fight ends.
	cooldownPressAt = (not ready) and now or nil
	if InCombatLockdown() then
		pressStale = nil
		return
	end
	-- What this press disarms and arms again on its way reaches the bar macro
	-- once, next frame, rather than at every step (Clicks.lua, click macro).
	ns.HoldMacroWrites()

	-- Down and up both land here; one rebuild per press, but only while the
	-- button still holds what that rebuild armed (an error or a cooldown in
	-- between can change it).
	if lastPreClickAt and (now - lastPreClickAt) < 0.25 then
		if not ready then
			guardedEntry = S.current
			guardedPhraseKey, guardedPhraseText, guardedPhraseSource = S.phraseKey, S.phraseText, S.phraseSource
			Prompt:ApplyTarget(nil)
		elseif S.appliedKey ~= pressKey then
			Prompt:ApplyTarget(nil)
		end
		return
	end
	lastPreClickAt = now
	pressKey = nil
	pressStale = nil

	-- A keypress on an empty prompt says why it is empty (ExplainEmpty).
	if ExplainEmptyPress(now) then
		Prompt:ApplyTarget(nil)
		return
	end

	-- PreClick is the last chance to stop an unlocked or disabled prompt
	-- casting.
	if not PromptIsLive() then
		Prompt:ApplyTarget(nil)
		return
	end

	-- Nor during the global cooldown: disarmed here, the press never reaches
	-- the server to be refused. Its stamp is taken back so the next press
	-- resolves.
	if not ready then
		lastPreClickAt = nil
		guardedEntry = S.current
		guardedPhraseKey, guardedPhraseText, guardedPhraseSource = S.phraseKey, S.phraseText, S.phraseSource
		Prompt:ApplyTarget(nil)
		Prompt:SayWaiting(left)
		return
	end

	-- What you wear is read afresh for a press (Ask.lua keeps a reading a
	-- second): the buff an ask is for may have landed since.
	ns.Ask.ForgetWorn()
	local queue, verdicts = ns.BuildQueue(S.hovering)
	NoteVerdicts(verdicts)
	local top = Prompt:PickTop(queue, queue[1])
	S.pickedFrom = queue
	local named = Prompt:PanelName()
	-- An empty queue under a panel still naming somebody: the press agrees with
	-- the screen (at worst the game refuses the cast, in red) rather than
	-- silently doing nothing. Not for somebody retired, and not under a flash
	-- about somebody else: the press follows the words on the panel.
	-- Never for an ask: a line to somebody the scan has just dropped (the buff
	-- landed, they are fighting, dead or away) is not the game's to refuse.
	if not top and S.current and S.current.ask then
		Prompt:ApplyTarget(nil)
		return
	end
	-- Nor for a thank-you the scan has let lapse or go (ThankPress.lua).
	if not top and S.current and S.current.thank then
		Prompt:ApplyTarget(nil)
		return
	end
	-- Nor for a hunter's pet's care or moment the scan has dropped (HunterPet.lua).
	if not top and S.current and (S.current.care or S.current.bond) then
		Prompt:ApplyTarget(nil)
		return
	end
	-- Not for somebody this very scan turned down (out of reach, say): the press
	-- then casts nothing rather than at worst a cast the game refuses.
	if not top and S.current and not Retired(S.current, now) and named == S.current.name
		and not (verdicts == true or (type(verdicts) == "table" and verdicts[S.current.name] == true)) then
		LightFuse(now)
		pressStale = true
		-- Re-keyed rather than rebuilt: whether the macro hands your target back
		-- depends on who is targeted now, which can have changed since the
		-- repaint that armed it. Whether the line goes is judged again too:
		-- this entry's reading is the oldest there is.
		Prompt:ApplyTarget(S.current, HoldLine(S.current, verdicts))
		pressKey = S.appliedKey
		return
	end

	-- The press goes to whoever the panel names, not whoever the queue just
	-- promoted: PickTop hands the panel to somebody strictly better at once,
	-- which is right for the next repaint and wrong for a press made on this
	-- one.
	if top and named and top.name ~= named then
		local fresh
		for _, candidate in ipairs(queue) do
			if candidate.name == named then fresh = candidate break end
		end
		if not fresh then
			Prompt:MovedOn(top)
			return
		end
		top = fresh
	end

	-- A held entry is not in the queue it was just picked against.
	if top then
		pressStale = true
		for _, candidate in ipairs(queue) do
			if candidate.name == top.name then pressStale = nil break end
		end
	end

	-- The press follows the panel's kind as well as its name: a thank-you
	-- shown (ThankPress.lua) is never a cast at them, nor a buff shown an
	-- emote at them in front of everybody.
	if S.current and top and top.name == S.current.name and (top.thank ~= nil) ~= (S.current.thank ~= nil) then
		Prompt:MovedOn(top)
		return
	end
	-- The same for a hunter's pet (HunterPet.lua): a moment is never a cast.
	if S.current and top and top.name == S.current.name
		and (top.care ~= S.current.care or (top.bond ~= nil) ~= (S.current.bond ~= nil)) then
		Prompt:MovedOn(top)
		return
	end

	-- Let past the cooldown as an ask, and the scan now has a cast: turned
	-- away as any press in the cooldown is.
	if askLeft and top and not (top.ask or top.thank or top.bond) then
		lastPreClickAt = nil
		cooldownPressAt, guardedEntry = now, nil
		Prompt:ApplyTarget(nil)
		Prompt:SayWaiting(askLeft)
		return
	end

	S.appliedKey = nil
	-- A thank-you arms nothing and says no line of a cast (HoldLine is a
	-- cast's question, and would speak of a line left out).
	if top and top.thank then
		Prompt:ApplyTarget(top, true)
		pressKey = S.appliedKey
		return
	end
	-- Nor a hunter's pet's care or moment (HunterPet.lua): no line of a cast.
	if top and (top.care or top.bond) then
		Prompt:ApplyTarget(top, true)
		pressKey = S.appliedKey
		return
	end
	-- A held entry's range reading is from an overruled scan, and even a fresh
	-- one is a tick old, so whether the line goes is judged once more right
	-- before the macro runs.
	Prompt:ApplyTarget(top, HoldLine(top, verdicts))
	pressKey = S.appliedKey
end

-- The buff a right-click on `victim` is about: what the panel shows for them.
-- A name in the list has its own (Rows.lua, buffKey). Under an outcome's words
-- the press follows the words (PanelName): the buff that outcome is about
-- (Paint.lua, outcomeBuff), never the next one armed underneath, which after a
-- press on yourself is already your next own buff. Otherwise the entry last
-- painted, when it is theirs. nil when nothing says.
local function ShownBuffKey(state, victim)
	if state.isRow then return state.buffKey end
	if S.outcomePainted then
		return S.outcomePainted == victim and S.outcomeBuff or nil
	end
	local shown = S.heldEntry
	if shown and shown.name == victim and shown.buff then return shown.buff.key end
	return nil
end

local function OnPostClick(self, mouseButton, down)
	if down == false then return end
	-- Whose press this is: the prompt's, a name in the list (OnRowPostClick)
	-- or the bar macro (OnBarClick), whose slot stands in for the prompt's
	-- state under the same name, so every line below files a press on a name
	-- or from a bar exactly as one on the prompt.
	local S = self.mannersRow or self.mannersBar or S
	-- A click on the preview, either button, puts it away: it casts nothing,
	-- and a player looking for how to close it reaches for the thing itself.
	if S == Prompt.state and S.testMode and not InCombatLockdown() then
		Prompt:ExitTest()
		Prompt:Refresh()
		return
	end
	-- Its key pressed while the fight has the prompt off the screen: the snippet
	-- took the macro off with it (Fight.lua), so nothing went out and nothing
	-- is filed. Said, with Tell me in chat on, once in a while.
	if S == Prompt.state and Prompt:HiddenForFight() then
		lib.SayHiddenForFight(GetTime())
		return
	end
	-- What the press ran: the button's macro, or the lines the bar macro was
	-- written with (MannersBar holds none of its own).
	local armedText = S.isBar and S.macro or self:GetAttribute("macrotext1")
	-- Bookkeeping only, and switched off, unlocked or previewing there is none:
	-- a CLICK binding reaches a hidden frame. In combat the frozen macro may
	-- still have cast; the debt stands and the line says so.
	local db = ns.db and ns.db.profile
	if not PromptIsLive() then
		local now = GetTime()
		-- Only a press that could have cast gets the warning: type2 to type5
		-- are "none", so the right button casts nothing. A keybinding arrives
		-- with no button and counts as a left press, as in the cast path below.
		local couldCast = mouseButton == nil or mouseButton == "LeftButton"
		if couldCast and db and db.verbose and InCombatLockdown() and armedText
			and not (lastStaleAt and (now - lastStaleAt) < 0.25) then
			lastStaleAt = now
			ns.addon:Print(L["|cffff8080that may still have cast|r -- the prompt cannot be disarmed in combat, and nothing was recorded for it."])
		end
		return
	end

	-- A right-press says "not this one": the debt stands, nothing is cast, and
	-- the offer is postponed. The block is on the person, not the buff.
	if mouseButton == "RightButton" then
		-- Its own stamp: sharing the cast path's would let a right-press
		-- swallow a real left click landing just after it.
		local now = GetTime()
		if S.skipAt and (now - S.skipAt) < 0.25 then return end
		S.skipAt = now
		-- A thank-you (ThankPress.lua), with shift or without: let go, nothing
		-- sent, nobody skipped and nobody listed. Only while the panel names it.
		if S.current and S.current.thank and (S.isRow or Prompt:PanelName() == S.current.name) then
			return ns.ThankPress.Dismiss(S)
		end
		-- A hunter's pet's care or moment (HunterPet.lua), with shift, ctrl or
		-- neither: not now, and nobody skipped, listed or switched off.
		if S.current and (S.current.care or S.current.bond) and (S.isRow or Prompt:PanelName() == S.current.name) then
			return ns.Beast.Dismiss(S)
		end
		-- Whoever the panel names, as the left press follows: under a red flash
		-- that is the person the flash is about, not the next one armed
		-- underneath.
		local victim = Prompt:PanelName() or (S.current and S.current.name)
		-- A name in the list skips that name, whoever the prompt is on.
		if S.isRow then victim = S.name end
		-- The panel still on the pet once the entry moved on: that one let go.
		if type(victim) == "string" and victim:find("^%?pet:") then return ns.Beast.DismissName(victim, S) end
		if not victim then
			ns.addon:Print(L["nobody to skip right now."])
			return
		end
		local db = ns.db and ns.db.profile
		-- Your own buff, by the name rather than the entry: under the flash
		-- of a press on yourself the entry armed may already be the next one.
		local own = ns.IsPlayerName(victim)
		-- On yourself a right-click skips just the buff the panel shows, so
		-- the next of yours comes up (asked for on CurseForge: one skip took
		-- every own buff off); ctrl-right-click skips them all, as every
		-- right-click once did. Your own buffs honour a block on one buff
		-- (Core.lua, OwnVerdict; Queue.lua, SelfBuff). When the panel names
		-- no buff of yours, it is them all.
		local ctrl = IsControlKeyDown and ns.plain(IsControlKeyDown())
		local ownKey = own and not ctrl and ShownBuffKey(S, victim) or nil
		if ownKey then
			ns.SkipOwn(victim, ownKey, ns.OwnSkipSeconds())
			if db and db.timing and db.timing.ownSkipChoices == true then Prompt:OfferSkipChoices(victim, ownKey) end
		else
			-- The retry cooldown, not the two seconds a failed cast writes:
			-- that would put them straight back on the prompt.
			ns.BlockPerson(victim, own and ns.OwnSkipSeconds() or ns.SkipSeconds())
		end
		-- A target refreshment skipped on purpose waits its longer service rest.
		if ns.Courtesy and ns.Courtesy.Skipped then ns.Courtesy.Skipped(victim) end
		-- A group cast on the panel: the skip is of the whole party, or the
		-- cast re-forms around the next of them on the next scan.
		local group = S.current and S.current.name == victim and S.current.groupCast and S.current or nil
		if group and ns.SkipGroupCast then ns.SkipGroupCast(group) end
		-- The prompt's pulse is about the prompt's person, not a row's.
		if not S.isRow then Prompt:StopAttention() end
		-- "Never" for yourself is the switch (StopOfferingSelf): the list is
		-- of other people, and every line it says is about somebody else.
		if IsShiftKeyDown and ns.plain(IsShiftKeyDown()) and own then
			-- A cure on you switches Cure myself too off, not Myself (Cures.lua).
			local shown = S.heldEntry
			if not (shown and shown.name == victim) then shown = S.current end
			ns.StopOfferingSelf(shown and shown.name == victim and shown or nil)
			ns.Guard("own buff repaint", Prompt.Refresh, Prompt)
			return
		end
		-- Held shift makes it "never": onto the never-offer list. Nothing here
		-- touches the button (type2 is "none"), so it is as safe in a fight as
		-- the skip. The block above still matters: it takes them off the panel
		-- now, not after the hold and the fuse. The list itself reaches the
		-- queue at its next rebuild, which in a fight is when the fight ends.
		if IsShiftKeyDown and ns.plain(IsShiftKeyDown()) then
			-- The repaint comes with the listing: see the wrapper beside
			-- Prompt:Refresh (Refresh.lua). Only the person the cast was aimed
			-- at is listed, which the listing's own line names; the rest are
			-- skipped.
			ns.PutOnNeverList(victim)
			if group and db and db.verbose then
				ns.addon:Print(L["The rest of %s is skipped for now."]:format(group.groupCast.label or "?"))
			end
			return
		end
		-- In a fight the macro stays frozen on `current` and the next press
		-- still casts at them, so a skip of that person says so, verbose or
		-- not, as the menu's skip does. Asked of `current`, not the panel: under
		-- a flash about somebody else the plain line is the true one. Not for
		-- your own buff: a held press there only casts it on you.
		local frozenOnThem = not own and InCombatLockdown() and S.current and S.current.name == victim
		if db and db.verbose and own then
			-- The one buff by its name, or all of yours.
			local buff = ownKey and (ns.FindBuff(ns.caps.class, ownKey) or ns.FindOwnSpell(ownKey))
			ns.addon:Print(buff and L["skipping your |cffffffff%s|r for now."]:format(ns.BuffName(buff))
				or L["skipping all your own buffs for now."])
		elseif frozenOnThem or (db and db.verbose) then
			local shown = (group and group.groupCast.label)
				or (S.current and S.current.name == victim and S.current.short)
				or (ns.ShortName and ns.ShortName(victim)) or victim
			ns.addon:Print((frozenOnThem
				and L["skipping |cffffffff%s|r for now -- but the prompt cannot move off them in a fight, and a press still casts at them."]
				or L["skipping |cffffffff%s|r for now."]):format(shown))
		end
		-- The panel moves on now rather than at the next scan, so a left press
		-- cannot cast at the person just declined. Refresh knows about the
		-- fight.
		ns.Guard("skip repaint", Prompt.Refresh, Prompt)
		return
	end
	if mouseButton and mouseButton ~= "LeftButton" then return end

	local now = GetTime()
	-- A press the cooldown turned away is not a press: nothing is filed. Out of
	-- combat this puts back what PreClick disarmed.
	if cooldownPressAt == now then
		cooldownPressAt = nil
		local found = guardedEntry
		guardedEntry = nil
		if found and not InCombatLockdown() then
			-- The line it carried goes back with it, so the macro keeps the
			-- roll the tooltip has been quoting.
			S.phraseKey, S.phraseText, S.phraseSource = guardedPhraseKey, guardedPhraseText, guardedPhraseSource
			Prompt:ApplyTarget(found)
		end
		guardedPhraseKey, guardedPhraseText, guardedPhraseSource = nil, nil, nil
		if ns.db and ns.db.profile.debugClicks then
			ns.addon:Print("|cffffd100CLICK|r " .. L["held back -- the cooldown was still running"])
		end
		return
	end

	-- One press delivers both a down and an up; count and settle once.
	if S.clickAt and (now - S.clickAt) < 0.25 then return end
	S.clickAt = now
	-- A press on an ask (Ask.lua) said a line and cast nothing: filed there.
	if S.current and S.current.ask then return ns.AskPressed(S, armedText) end
	-- A press on a thank-you (ThankPress.lua) sends it from here: nothing ran.
	if S.current and S.current.thank then return ns.ThankPress.Pressed(S) end
	-- A press on a hunter's pet's care or moment (HunterPet.lua): filed there,
	-- which hears the game's answer itself; nothing is parked for a settle.
	if S.current and (S.current.care or S.current.bond) then return ns.Beast.Pressed(S, armedText) end

	-- Lets the error and cast handlers tell our own outcome apart from
	-- everything else the game is shouting about.
	ns.lastClickTime = now
	-- Only assembled when asked for: /manners clicks. The build stamp says
	-- which build produced the log.
	if ns.db and ns.db.profile.debugClicks then
		if S.isBar then
			-- A press of the bar macro, and the lines under its first.
			ns.addon:Print(("|cffffd100CLICK|r build=%s via=bar macro=%s"):format(tostring(ns.BUILD),
				(tostring(armedText or "nil"):gsub("%s+", " "))))
		else
			-- The button and down say how the press arrived: a key is a down
			-- click, the mouse on the prompt follows the client's
			-- ActionButtonUseKeyDown.
			ns.addon:Print(("|cffffd100CLICK|r build=%s button=%s down=%s macro=%s"):format(
				tostring(ns.BUILD), tostring(mouseButton), tostring(down),
				(tostring(self:GetAttribute("macrotext1") or "nil"):gsub("%s+", " "))))
		end
	end
	if not (S.current and S.current.name) then return end
	-- A courtesy (Courtesy.lua) is no buff to settle: its press is filed there, and nothing is parked.
	if S.current.courtesy then return ns.Courtesy.Pressed(S.current, S, now) end
	-- A resurrection is no buff: its press is filed by Resurrect.lua, and nothing below is true of it.
	if S.current.res then return ns.Resurrect.Pressed(S.current) end

	-- The line went out with this press, so "In character" counts it as said
	-- lately now rather than when it was rolled: a roll the press left out
	-- (out of reach, the cursor gone from them) was never heard.
	if S.phraseArmed and S.phraseSource and ns.InCharacter and ns.InCharacter.Remember then
		ns.InCharacter.Remember(S.phraseSource)
	elseif S.phraseArmed and ns.InCharacter and ns.InCharacter.SaidOwn then
		-- A line with nothing as written behind it: one of the player's own,
		-- so Never say my last line again (Options/Say.lua) no longer names
		-- the In character line said before it.
		ns.InCharacter.SaidOwn()
	end
	-- ...and the person it went to has had their line for the minute.
	if S.phraseArmed then ns.NoteLineSaid(ns.LineSpeaker(S.current).name, now) end

	-- Park the press rather than clearing the debt: the game says a moment
	-- later whether anything was cast. What the macro was aimed at and the old
	-- rotation pointer ride along. Anything already parked is abandoned first,
	-- since one slot cannot match two records to their events, and before
	-- ns.lastGave is read, because abandoning restores it. And it is read here,
	-- above the rotation write below, the last point it holds the old value.
	ns.AbandonPendingClick()
	-- A held or fused entry's range reading comes from a scan the latest one
	-- overruled, so it answers neither way: the settle keeps the debt as
	-- nothing being able to tell.
	local stale = pressStale
	pressStale = nil
	ns.Trail("press", ("pressed: %s, %s, from %s%s"):format(tostring(S.current.buff and S.current.buff.key),
		tostring(S.current.reason), S.isBar and "the action bar" or (S.isRow and "the list" or "the prompt"),
		S.phraseArmed and ", with a line" or ""), S.current.name)
	ns.pendingClick = { name = S.current.name, at = GetTime(),
		buffKey = S.current.buff and S.current.buff.key,
		-- An event withheld the spell id, and its target alone is not enough.
		-- The cast can use this only while the client's own running-macro
		-- answer binds it to the Manners bar press.
		fromBar = S.isBar == true,
		selfCast = S.armed ~= nil and S.armed.selfCast == true,
		-- The cast line carried [help]: a /target that found nobody casts nothing.
		guarded = S.armed and S.armed.guarded,
		-- Whether the macro that ran carried the spoken line, for a refusal to
		-- tell a press that thanked them from one that went out silent
		-- (Queue.lua, NoteRefusal). A /manners try template is the player's own
		-- text, and may say anything.
		spoke = S.phraseArmed == true or ns.tryMacro ~= nil,
		-- Your own buff: settled with nothing filed (Clicks.lua, SettleSelf).
		-- Read off the entry as well as the record: a /manners try macro arms
		-- no record, and the game naming you as the one it reached would
		-- otherwise file a gift to yourself in the ledger.
		onSelf = (S.armed ~= nil and S.armed.onSelf == true) or S.current.reason == "self",
		targeted = S.armed and S.armed.targeted,
		-- The spelling the macro aimed at, straight from the builder, for the
		-- settle path to compare against whoever the client says was hit.
		aimedAt = S.armed and S.armed.aimedAt,
		-- Whether the scan measured them inside a shout's reach: a selfCast
		-- press clears a debt only where this is true.
		withinShout = S.current.ranged == true and not stale,
		-- ...and outside it, so the line can say the answer was no rather than
		-- that nothing answered.
		outOfShout = (not stale and S.current.ranged == false) or nil,
		-- For the favour ledger only. The reason too: a buff somebody asked
		-- for in chat is listed as asked and left out of the day's gifts
		-- (Ledger.Settled), which it can only tell from the record.
		class = S.current.class,
		inGroup = S.current.inGroup,
		reason = S.current.reason,
		-- A group member's pet (Queue.lua): the ledger files nothing for one.
		pet = S.current.pet,
		-- A cure (Cures.lua): settled with no favour returned and nothing filed.
		cure = S.current.cure,
		gave = ns.lastGave[S.current.name],
		-- A group cast (GroupBuffs.lua): the spell, and everybody else it
		-- covers, whom the settle repays and the ledger counts with this one.
		group = S.current.groupCast and {
			spell = S.current.groupCast.spell,
			members = S.current.groupCast.members,
			class = S.current.groupCast.class,
			-- Whether everybody it covers asked for it in chat (GroupBuffs.lua):
			-- the ledger files a group cast as asked only then, whatever
			-- `reason` the anchor carries.
			asked = S.current.groupCast.asked,
		} or nil }
	-- A shout lands on everybody in the party close enough to hear it, not
	-- only the one it was aimed at: whoever else the scan measured inside its
	-- reach for the same shout is settled with them (Clicks.lua,
	-- SettleShout). Never yourself, and nobody on an overruled reading.
	if S.armed and S.armed.selfCast and not stale and S.current.buff then
		local names
		for _, entry in ipairs(S.pickedFrom or {}) do
			if entry.name ~= S.current.name and entry.ranged == true and entry.reason ~= "self"
				and entry.buff and entry.buff.selfCast and entry.buff.key == S.current.buff.key then
				names = names or {}
				names[#names + 1] = entry.name
			end
		end
		ns.pendingClick.shoutMembers = names
	end
	-- On Mists and retail a buff cast on somebody in your party or raid lands
	-- on every one of them (Buffs.lua, wideCasts), so whoever else in the
	-- group the scan offered the same buff, and did not measure out of reach,
	-- is settled with them as a shout's hearers are. Not a buff that lands on
	-- its target alone, not yourself, nobody on an overruled reading.
	local cast = S.current.buff
	if ns.WIDE_CASTS and S.current.inGroup and not stale and cast and not cast.selfCast and not cast.alone
		and not ns.pendingClick.onSelf and not S.current.groupCast then
		local names
		for _, entry in ipairs(S.pickedFrom or {}) do
			if entry.name ~= S.current.name and entry.inGroup and entry.ranged ~= false
				and entry.reason ~= "self" and not entry.groupCast
				and entry.buff and entry.buff.key == cast.key then
				names = names or {}
				names[#names + 1] = entry.name
			end
		end
		ns.pendingClick.wideMembers = names
	end
	SnapshotPressDebts(ns.pendingClick)
	-- Everybody the group cast covers waits out the same cooldown as the
	-- person it is aimed at, or they come straight back as single offers
	-- while their auras still read the buff as missing.
	if S.current.groupCast and S.current.buff then
		for _, name in ipairs(S.current.groupCast.members) do
			ns.MarkAttempted(name, S.current.buff.key)
		end
	end
	-- Per buff, so casting Fortitude does not stop the walk reaching
	-- Divine Spirit on the next click.
	if S.current.buff then
		ns.MarkAttempted(S.current.name, S.current.buff.key)
		-- Only where the walk will read it back: a paladin's blessings
		-- overwrite one another, so PickBuffFor never rotates them. Nor for a
		-- cure (Cures.lua): it is no buff of the walk's, and its key there
		-- would lose the place the rotation had reached.
		if ns.RotatesBuffs() and not S.current.cure then
			-- Bounded like every other per-person table. It is only a rotation
			-- hint for people whose auras cannot be read, so losing an old
			-- pointer costs at most one repeated first buff.
			if ns.lastGave[S.current.name] == nil then
				if lastGaveCount >= LAST_GAVE_CAP then
					wipe(ns.lastGave)
					lastGaveCount = 0
				end
				lastGaveCount = lastGaveCount + 1
			end
			ns.lastGave[S.current.name] = S.current.buff.key
		end
	end
	-- The prompt's pulse, which this press answers; a row's press answers the
	-- row's person, and the prompt goes on asking for its own.
	if not S.isRow then Prompt:StopAttention() end
end

-- A press on a name in the list (Prompt/Rows.lua), left button only: the other
-- buttons are PostClick's skip and never. The row holds no macro at rest, so
-- this is where it gets one, from the same Arm the prompt's comes from, for the
-- person the row names if the scan still offers them -- and the same buff, so
-- what is pressed is what the row said -- and the cooldown, the spoken line and
-- the hand-back are judged as the prompt's press judges them. Never in a
-- fight: nothing is written, and a row with nothing on it does nothing.
local function OnRowPreClick(self, mouseButton, down)
	if mouseButton and mouseButton ~= "LeftButton" then return end
	-- Down is the press (the row, like the prompt, is registered for it); an up
	-- the client delivers anyway is the end of it.
	if down == false then return end
	local row = self.mannersRow
	row.pressing = nil
	if InCombatLockdown() then return end
	local now = GetTime()
	if row.preAt and (now - row.preAt) < 0.25 then return end

	local entry, db = row.entry, ns.db and ns.db.profile
	if not (entry and entry.buff and entry.name and db and db.prompt.clickRows ~= false) then return end
	if not PromptIsLive() then return end

	-- The global cooldown holds a press back: nothing is armed, so nothing goes
	-- out, and PostClick says so as it does for the prompt.
	local ready, left = ns.CastReady()
	-- An ask's row says a line and casts nothing: no cooldown holds it back.
	if entry.ask then ready = true end
	-- And a thank-you's sends its thanks (ThankPress.lua).
	if entry.thank then ready = true end
	-- And a moment with a hunter's pet does an emote (HunterPet.lua); a share of
	-- the meal casts Feed Pet: held back as any cast is.
	if entry.bond and not entry.item then ready = true end
	cooldownPressAt = (not ready) and now or nil
	if not ready then
		guardedEntry = nil
		row.pressing = true
		Prompt:SayWaiting(left)
		return
	end

	-- Stamped once the press is going ahead: a press turned away above says
	-- nothing of the next.
	row.preAt = now
	ns.Ask.ForgetWorn()
	local queue, verdicts = ns.BuildQueue(S.hovering)
	NoteVerdicts(verdicts)
	row.pickedFrom = queue
	local fresh
	for _, candidate in ipairs(queue) do
		if candidate.name == entry.name and candidate.buff and candidate.buff.key == entry.buff.key then
			fresh = candidate
			break
		end
	end
	-- Gone since the list was painted, or on another buff: not what the row
	-- said, so not cast. The list is brought up to date and the player asks again.
	if not fresh then
		ns.Guard("row moved on", Prompt.Refresh, Prompt)
		return
	end

	-- The macro's own /target and hand-back are not the player choosing
	-- anybody (Core.lua, PLAYER_TARGET_CHANGED ignores them this close).
	ns.pressAt = now
	pressStale = nil
	row.pressing = true
	row.armedAt = now
	row.appliedKey = nil
	-- A thank-you arms nothing, and no line of a cast is judged.
	if fresh.thank then
		Prompt:ArmRow(row, fresh, true)
		return
	end
	-- Nor a hunter's pet's care or moment (HunterPet.lua).
	if fresh.care or fresh.bond then
		Prompt:ArmRow(row, fresh, true)
		return
	end
	Prompt:ArmRow(row, fresh, HoldLine(fresh, verdicts))
end

-- Then files it, and lets the row go: nothing stays armed after the press.
local function OnRowPostClick(self, mouseButton, down)
	if down == false then return end
	local row = self.mannersRow
	if mouseButton and mouseButton ~= "LeftButton" then
		-- Skip, or never with shift: the prompt's own path, for the person the
		-- row names. Nothing here touches the button, but a list that has gone
		-- quiet for a fight is not to be skipped by a click on its blank.
		if InCombatLockdown() or not row.entry then return end
		row.current = row.entry
		OnPostClick(self, mouseButton, down)
		row.current = nil
		return
	end
	if not row.pressing then return end
	row.pressing = nil
	OnPostClick(self, mouseButton, down)
	-- A fight that began in the middle of a press is DisarmRows' (Core.lua).
	if not InCombatLockdown() then Prompt:ArmRow(row, nil) end
end

-- A press of the bar macro (Clicks.lua, click macro). Its first line clicks
-- MannersBar (Panel.lua), which lands here; the lines under it, written from
-- the prompt's button when it last changed, run after this returns, whatever
-- happens here. So nothing here aims or writes anything, and it is kept short:
-- it files the press those lines make, as PostClick files one on the prompt,
-- against the bar's slot (Prompt.bar), and with nothing under the first line
-- says why, as PreClick does for a press on an empty or waiting prompt.

-- When a press of the bar macro last said it can do nothing in a fight.
local lastBarFightAt

-- When a press last said the prompt is off the screen for the fight: its key,
-- a /click of it, or the bar macro, which the pull left holding its first line
-- alone (Fight.lua). Once in ten seconds, with Tell me in chat on.
local lastHiddenAt
function lib.SayHiddenForFight(now)
	local db = ns.db and ns.db.profile
	if not (db and (db.verbose or db.debugClicks)) then return end
	if lastHiddenAt and now - lastHiddenAt < 10 then return end
	lastHiddenAt = now
	ns.addon:Print(L["the prompt is hidden for this fight, so a press casts nothing -- it comes back when the fight ends."])
end

local function BarWaiting(now)
	local B = Prompt.bar
	if B.waitAt and now - B.waitAt < 0.25 then return end
	B.waitAt = now
	local db = ns.db and ns.db.profile
	if InCombatLockdown() and Prompt:HiddenForFight() then
		lib.SayHiddenForFight(now)
		return
	end
	if InCombatLockdown() then
		-- The macro keeps what the fight found in it, which was nothing to cast.
		if db and (db.verbose or db.debugClicks) and not (lastBarFightAt and now - lastBarFightAt < 10) then
			lastBarFightAt = now
			ns.addon:Print("|cffff8080" .. L["cannot touch macros in combat."] .. "|r")
		end
		return
	end
	if ExplainEmptyPress(now) then return end
	-- Every other reason the macro holds its first line alone (Clicks.lua,
	-- click macro, Wanted), each said as the panel or the command says it.
	if db and not db.prompt.locked then
		ns.addon:Print(L["not buffing while unlocked"])
		return
	end
	if S.testMode then
		ns.addon:Print(L["a preview is on the prompt, so a press casts nothing -- %s ends it."]
			:format("|cffffd100/manners test|r"))
		return
	end
	if ns.MacroWindowOpen and ns.MacroWindowOpen() then
		ns.addon:Print(L["the macro window is open, so the |cffffd100%s|r macro holds its first line alone until it shuts."]
			:format(tostring(ns.CLICK_MACRO_NAME)))
		return
	end
	if ns.tryMacro then
		ns.addon:Print(L["%s runs on the prompt only -- press the prompt, or its key, to try it."]
			:format("|cffffd100/manners try|r"))
		return
	end
	if not PromptIsLive() then return end
	-- Somebody to ask for a buff (Ask.lua) is the prompt's own to say: the
	-- bar macro carries a cast and its line, never a line alone.
	if S.current and S.current.ask then
		if db and db.verbose then
			ns.addon:Print(L["the prompt is on somebody to ask for a buff -- press the prompt itself, or its key; the action bar macro only casts."])
		end
		return
	end
	-- A thank-you (ThankPress.lua) is sent by a press of the prompt alone.
	if S.current and S.current.thank then
		if db and db.verbose then
			ns.addon:Print(L["the prompt is on a thank-you -- press the prompt itself, or its key; the action bar macro only casts."])
		end
		return
	end
	-- Care for a hunter's pet, or a moment with it (HunterPet.lua): the prompt's own.
	if S.current and (S.current.care or S.current.bond) then
		if db and db.verbose then
			ns.addon:Print(L["the prompt is on your pet -- press the prompt itself, or its key; the action bar macro only casts buffs."])
		end
		return
	end
	-- A courtesy's trade is the prompt's own too (Prompt/Macro.lua keeps it
	-- off the bar macro, which may hold no /trade).
	if S.current and S.current.courtesy and S.current.courtesy.stage == "trade" then
		if db and db.verbose then
			ns.addon:Print(L["the prompt is on a trade somebody asked for -- press the prompt itself, or its key; the action bar macro only casts."])
		end
		return
	end
	-- The spell's own cooldown as well as the global one: the macro holds back
	-- for the end of either (Clicks.lua, HoldNow).
	local entry = S.current
	local ready, left = ns.CastReady(entry and entry.buff and PressSpell(entry) or nil)
	if not ready then
		Prompt:SayWaiting(left)
		if db and db.debugClicks then ns.addon:Print("|cffffd100CLICK|r " .. L["held back -- the cooldown was still running"]) end
		return
	end
	local named = Prompt:PanelName()
	if S.current and named and named ~= S.current.name then
		Prompt:MovedOn(S.current)
		-- MovedOn disarms, as a press on the prompt wants (its next PreClick
		-- arms again). The bar's next press runs whatever is written by then,
		-- so the prompt is armed again at once, at the person the line names,
		-- and their lines go in the frame after this one (HoldMacroWrites);
		-- and that next press is not taken for this one's echo.
		ns.Guard("bar macro", Prompt.Refresh, Prompt)
		B.waitAt = nil
		return
	end
	-- Written a moment late (a press was running, the macro window was open, a
	-- write was refused): the repaint writes it, and the next press has it.
	ns.Guard("bar macro", Prompt.Refresh, Prompt)
end

local function OnBarClick(self)
	local now = GetTime()
	ns.HoldMacroWrites()
	-- The lines' own /target and hand-back are not the player choosing anybody
	-- (Core.lua, PLAYER_TARGET_CHANGED).
	ns.pressAt = now
	local B = Prompt.bar
	local debug = ns.db and ns.db.profile.debugClicks
	-- Only a press of the macro named Manners is filed: a macro of somebody's
	-- own with the same first line runs its own lines, not the ones Manners
	-- wrote, and the body read below is the Manners macro's whichever ran. A
	-- client that names no running macro leaves the body to decide.
	local running = type(_G.GetRunningMacro) == "function" and ns.plain(_G.GetRunningMacro()) or nil
	if type(running) == "number" and running ~= ns.BarMacroIndex() then
		if debug then ns.addon:Print("|cffffd100CLICK|r via=bar body=other") end
		return
	end
	-- A body a session before this one left, found and not yet put right (a
	-- login or a /reload in a fight): its lines run, at whoever they name, and
	-- none of it is the prompt's (Clicks.lua, ns.StaleBarPress says so).
	if ns.StaleBarPress() then
		if debug then ns.addon:Print("|cffffd100CLICK|r via=bar body=stale") end
		return
	end
	-- Only a press of lines Manners wrote is filed: a macro changed by hand is
	-- the player's.
	if not B.body or ns.BarBodyNow() ~= B.body then
		if debug then ns.addon:Print("|cffffd100CLICK|r via=bar body=edited") end
		return
	end
	if not B.current then
		if debug then ns.addon:Print("|cffffd100CLICK|r via=bar body=waiting") end
		BarWaiting(now)
		return
	end
	-- As PreClick: in combat a press late in the cooldown is queued by the
	-- client and counts; otherwise nothing is filed (the lines still go out,
	-- and the game refuses the cast).
	local ready, left = ns.CastReady()
	if InCombatLockdown() and not ready and left <= ns.SpellQueueWindow() then ready = true end
	if not ready then
		-- The game's refusal of the /cast that still goes out arrives in this
		-- frame, and is about nothing filed (Clicks.lua, UI_ERROR_MESSAGE).
		ns.barHeldAt = now
		Prompt:SayWaiting(left)
		if debug then ns.addon:Print("|cffffd100CLICK|r " .. L["held back -- the cooldown was still running"]) end
		return
	end
	-- Whether the person was in the queue of the scan that last armed them
	-- (Prompt.bar's pickedFrom): the hold's copy, or the fuse's, carries a
	-- reading nobody can vouch for, as PreClick judges it. In a fight the
	-- pull's reading is the one there is.
	pressStale = nil
	if not InCombatLockdown() then
		pressStale = true
		for _, candidate in ipairs(B.pickedFrom or {}) do
			if candidate.name == B.current.name then pressStale = nil break end
		end
	end
	OnPostClick(self, "LeftButton", true)
end

-- The prompt's own PostClick: the press filed on whoever it was armed at, as
-- above, and then where the fight's rota has stepped the button to
-- (Fight.lua), so the panel names who the next press is for. A list row and
-- the bar macro step nothing.
local function OnPromptPostClick(self, mouseButton, down)
	OnPostClick(self, mouseButton, down)
	if down ~= false and InCombatLockdown() then Prompt:SyncFightRota() end
end

lib.OnPreClick, lib.OnPostClick = OnPreClick, OnPromptPostClick
lib.OnRowPreClick, lib.OnRowPostClick = OnRowPreClick, OnRowPostClick
lib.OnBarClick = OnBarClick

---------------------------------------------------------------------------
-- longer skips for one of your own (timing.ownSkipChoices)
---------------------------------------------------------------------------

-- After a right-click on one of your own buffs, four small buttons under the
-- prompt for a few seconds: a press leaves that buff alone 15, 30, 45 or 60
-- minutes instead of the usual skip. Plain buttons of Lua's own, anchored to
-- the prompt (an unprotected frame may anchor to a secure one), so a fight
-- changes nothing about them.
local CHOICES, CHOICE_SECONDS = { 15, 30, 45, 60 }, 8
local choices

local function MakeChoices()
	local f = CreateFrame("Frame", "MannersSkipChoices", UIParent)
	f:SetFrameStrata("DIALOG")
	f:SetSize(#CHOICES * 52 + 4, 26)
	f.buttons = {}
	for i, minutes in ipairs(CHOICES) do
		local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		b:SetSize(50, 22)
		b:SetPoint("LEFT", f, "LEFT", 2 + (i - 1) * 52, 0)
		b:SetText(L["%d min"]:format(minutes))
		b.minutes = minutes
		b:SetScript("OnClick", function(self)
			local c = choices
			if not (c and c.name and c.key) then return end
			ns.Guard("longer skip", ns.SkipOwn, c.name, c.key, self.minutes * 60)
			c.frame:Hide()
			ns.Guard("longer skip repaint", Prompt.Refresh, Prompt)
		end)
		f.buttons[i] = b
	end
	f:Hide()
	return f
end

function Prompt:OfferSkipChoices(name, key)
	choices = choices or { frame = MakeChoices() }
	local f = choices.frame
	choices.name, choices.key = name, key
	local at = R.button
	f:ClearAllPoints()
	if at then f:SetPoint("TOP", at, "BOTTOM", 0, -4) else f:SetPoint("CENTER", UIParent, "CENTER", 0, -120) end
	f:Show()
	local shownAt = GetTime()
	choices.shownAt = shownAt
	local timer = _G.C_Timer
	if type(timer) == "table" and type(timer.After) == "function" then
		timer.After(CHOICE_SECONDS, function()
			if choices and choices.shownAt == shownAt then choices.frame:Hide() end
		end)
	end
end

-- For the tests.
function Prompt:SkipChoices() return choices and choices.frame end
