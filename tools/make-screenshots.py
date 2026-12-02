"""Listing images for CurseForge, Wago and the README, drawn by the renderers.

These used to be product shots painted by hand in Pillow, with the panel's
size and colours read out of Core.lua and everything else restated here. Every
restated detail was a way for the pictures to drift from the addon, and they
did: the panel they showed was an older look. Now nothing about the prompt, the
ledger or the options window is drawn here. tools/render_prompt.py,
tools/render_ledger.py and tools/render_options.py load the addon on the mock
client, put it into a state and draw the frame tree it built; this file only
chooses the states, lays the results out on a painted backdrop and writes the
captions. Five things are laid on afterwards, none of them the addon's to
draw: a tooltip's box and a mouse pointer (the words in the box are what the
addon told GameTooltip, with its colours), a ring round a control of the
window (found in the frame tree), a row of action bar slots (the game's, not
the addon's; the Manners slot shows the spell the prompt would cast, which is
the prompt's own icon), and a controller button's glyph where the prompt's key
chip holds the client's inline atlas for it (the renderer has no atlas art).

    python tools/make-screenshots.py            # into .github/media
    python tools/make-screenshots.py --strict   # refuse to draw anything doubtful
    python tools/make-screenshots.py --out DIR --addon OTHER_TREE
    python tools/make-screenshots.py --out DIR --only looks,options   # some of them, while working

What it writes, in the gallery's order (GALLERY below, which .github/gallery.md
and .github/media/UPLOAD.md follow), the stills 1280 pixels wide and the
animated ones 800. The order tells the story a browsing player needs: the
moment the addon is for, who it offers, the looks, the ledger, the window.

    manners-prompt.png        the moment: somebody buffed you, one press, your buff lands
    manners-actionbar.png     the prompt on a key, the Manners macro on an action bar, and on a controller button
    manners-reasons.png       the five reasons somebody is offered, each in its colour
    manners-more.png          a resurrection, a cure, water asked for, asking for a buff
    manners-yourself.png      three prompts for the player's own buffs
    manners-list.png          the list under the prompt, a name lit and its tooltip up
    manners-tooltip.png       the prompt's Short tooltip above it, and the Full one with Shift held
    manners-looks.png         the same favour in each of the looks, named
    manners-look-STYLE.gif    a buff landing in a look, animated (FILMS: Stormcaller, Lightbringer)
    manners-moment.png        film strips: they buffed you, it lands, it is refused
    manners-ledger.png        the favour ledger with a day of ordinary play in it
    manners-options.png       the options window on Start here, in the Simple view
    manners-options-wide.png  the window dragged wide on Who to buff, in two columns
    manners-languages.png     the prompt in German, French and Chinese
    manners-palette.png       the standard and the colour-blind reason colours

Every player name is invented. Real names from a live session once reached a
draft of these images; they belong to real people and were scrubbed. Keep it
that way.

--strict refuses to write anything when a picture would show something other
than what it claims: a state the addon cannot build or that raised a guarded
error, the wrong person or the wrong reason on the prompt, a list that is not
the people and buffs the picture names or a name under the cursor the tooltip
is not about, a tooltip that no longer says what each click does, a
resurrection, cure, courtesy or ask that is a plain buff under that caption,
an options window that fails render_options' own checks (text cut, rows
overlapping, a control off the window, contrast under 4.5:1), that is not on
the page or in the view its picture names or not in two columns where the
picture says so, a ledger row the queue would never have produced, an animated picture whose frames do not move, a line the client
would cut with an ellipsis, a translated picture still in English, a character
the font cannot draw (a Chinese line in a Latin face comes out as boxes), or no
TrueType face at all. Without it the same
problems are printed and the images are written anyway, so a local run still
shows what went wrong. CI runs it strictly.

Needs lupa, Pillow and numpy, as the renderers do. The Chinese picture needs a
CJK face: Microsoft YaHei on Windows, Noto Sans CJK on Linux (fonts-noto-cjk).
"""
import argparse
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fonts  # noqa: E402 - the caption faces
import render_prompt as rp  # noqa: E402 - the prompt's drawing code

# render_ledger replaces render_prompt's layout class with its own reading of
# one unsettled anchoring case when it is imported. That reading is right for
# the ledger and deliberately not for the prompt, so both are kept and each
# picture is drawn with its own.
PromptTree = rp.Tree
import render_ledger as rl  # noqa: E402 - the ledger's drawing code
LedgerTree = rl.Tree
import render_options as ro  # noqa: E402 - the options window's drawing code

ROOT = rp.ROOT
OUT = os.path.join(ROOT, ".github", "media")
WIDTH = 1280
# The renderers draw at twice the size and scale down; the pictures here are
# composed at that size too, so the backdrop and the panels are shrunk together.
SS = rp.SUPER

# The client language each translated picture is drawn in, and the name the
# picture gives it. The spell name is what that client calls Arcane Intellect:
# the mock answers in English for every client, and a German prompt offering
# "Arcane Intellect" is a picture of a client that does not exist.
LANGUAGES = [
    ("deDE", "Deutsch", "Arkane Intelligenz"),
    ("frFR", "Français", "Intelligence des Arcanes"),
    ("zhCN", "简体中文", "奥术智慧"),
]

# Faces with the Chinese glyphs in, by platform. Latin text drawn with them is
# still text; the Latin faces render_prompt prefers have no Chinese at all.
CJK_REGULAR = [
    r"C:\Windows\Fonts\msyh.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
    "/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc",
    "/usr/share/fonts/google-noto-cjk/NotoSansCJK-Regular.ttc",
    "/System/Library/Fonts/PingFang.ttc",
]
CJK_BOLD = [
    r"C:\Windows\Fonts\msyhbd.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
    "/usr/share/fonts/noto-cjk/NotoSansCJK-Bold.ttc",
    "/usr/share/fonts/google-noto-cjk/NotoSansCJK-Bold.ttc",
    "/System/Library/Fonts/PingFang.ttc",
] + CJK_REGULAR
CJK_LOCALES = ("zhCN", "zhTW", "koKR")
LATIN_REGULAR = list(rp.FONT_CANDIDATES)
LATIN_BOLD = list(rp.BOLD_CANDIDATES)
# Whether this run draws in the face the published pictures are drawn in, the
# renderer's first choice. CI's is wider by a fifth, and one check reads its
# result differently there (see Layer, `may_cut`).
IN_PUBLISHED_FACE = os.path.exists(LATIN_REGULAR[0])

# The looks drawn landing a buff, as animated pictures: the look, the name the
# picture gives it and the line under it. Named here because the states below
# are made from them.
FILMS = [
    ("stormcaller", "Shaman", "Chain lightning arcs when your buff lands."),
    ("lightbringer", "Paladin", "The sun of the Light flares when your buff lands."),
]

problems = []


def problem(msg):
    if msg not in problems:
        problems.append(msg)
        print("  problem: " + msg, file=sys.stderr)


# ---------------------------------------------------------------- states
#
# The renderers' own states are built to test the look -- one person each, or
# the same four names over and over. The listing pictures want a scene, so they
# have states of their own, added to the renderers' lists at run time. They
# drive the addon the way render_prompt.lua's do, through the handlers and
# entry points the client and Core would call, and never paint anything.
#
# Each prompt state leaves the person the addon put on top, and why, in
# ShotTop, so the run can check the picture shows what its caption says.

# The spell API the states and the options window are drawn over, shared by
# both chunks: the mock names every spell it does not know Arcane Intellect and
# gives every spell the same icon. These are the names the pictures need
# besides its own (a mage's armor), and the icon each spell is shown with,
# keyed by the name the client gives it. An icon is a file id the pictures
# paint an emblem for (EMBLEMS, below): the id is the client's, the art is ours.
SPELL_LUA = r"""
local OWN_NAMES = {}
for _, id in ipairs({ 10220, 10219, 7320, 7302, 7301, 7300, 168 }) do OWN_NAMES[id] = "Frost Armor" end
-- What the newer kinds of entry cast: a priest's Resurrection, a druid's two
-- cures, a mage's Conjure Water (every rank, so whichever the addon picks is
-- named).
for _, id in ipairs({ 2006, 2010, 10880, 10881, 20770 }) do OWN_NAMES[id] = "Resurrection" end
OWN_NAMES[8946], OWN_NAMES[2782] = "Cure Poison", "Remove Curse"
for _, id in ipairs({ 5504, 5505, 5506, 6127, 10138, 10139, 10140, 468766 }) do OWN_NAMES[id] = "Conjure Water" end
local ICONS = {
	["Blessing of Wisdom"] = 135970,
	["Blessing of Kings"] = 135995,
	["Blessing of Might"] = 135906,
	["Blessing of Salvation"] = 135969,
	["Blessing of Light"] = 135944,
	["Frost Armor"] = 135843,
	["Power Word: Fortitude"] = 135987,
	["Resurrection"] = 135955,
	["Cure Poison"] = 136067,
	["Conjure Water"] = 132794,
}

-- The mock's spell API with those over it. `translated` is what this client
-- calls Arcane Intellect, or nothing.
local function spellApi(translated)
	rawset(_G, "C_Spell", nil)
	local base = C_Spell
	local api = {}
	for k, v in pairs(base) do api[k] = v end
	api.GetSpellName = function(id)
		local name = OWN_NAMES[id] or base.GetSpellName(id)
		if name == "Arcane Intellect" and translated and translated ~= "" then return translated end
		return name
	end
	api.GetSpellTexture = function(id)
		return ICONS[OWN_NAMES[id] or base.GetSpellName(id)] or base.GetSpellTexture(id)
	end
	return api
end
"""

PROMPT_STATES = r"""
local R, spellName = ...

-- What the states below change in the mock, each as the mock has it: every
-- state is put back to these before it runs (see the end), so a paladin in one
-- picture is never the paladin in the next.
local realUnitClass, realPowerMax = UnitClass, UnitPowerMax
local realKnown, realPlayerSpell = IsSpellKnown, IsPlayerSpell
local realLevel, realInventoryItem = rawget(_G, "UnitLevel"), rawget(_G, "GetInventoryItemID")
local realTip = { GameTooltip.SetOwner, GameTooltip.AddLine, GameTooltip.AddDoubleLine }
local realShift, realBindingText = rawget(_G, "IsShiftKeyDown"), rawget(_G, "GetBindingText")
-- What the newer moments stand in front of the mock: who is dead, what
-- somebody wears that harms them, what the bags hold, whether you rest.
local WORLD = { "UnitIsDeadOrGhost", "UnitIsGhost", "UnitHasIncomingResurrection", "UnitAffectingCombat",
	"C_UnitAuras", "GetItemCount", "IsResting" }
local realWorld = {}
for _, name in ipairs(WORLD) do realWorld[name] = rawget(_G, name) end

local function people(names)
	Mock.unitNames = names
	UnitExists = function(unit)
		if unit == "player" then return true end
		return names[unit] ~= nil
	end
end

-- The mock says "in my party" for every unit once there is a group at all; a
-- picture of the list wants the party to be the party tokens and nobody else.
local function partyIsParty()
	UnitInParty = function(unit) return type(unit) == "string" and unit:find("^party") ~= nil end
	UnitInSubgroup = UnitInParty
end

--SPELLS

-- What this client calls the buff, and the icons and names the mock lacks,
-- put in front of the mock, which answers in English whatever the language.
-- A table left from the last state is taken away first, so the mock's own
-- comes back underneath.
local function spells()
	rawset(_G, "C_Spell", spellApi(spellName))
end

-- Who each unit is, for the pictures that give different people different
-- buffs: the mock calls every unit a priest with a mana bar. A warrior or a
-- rogue has none, which is what sends a paladin's Wisdom to somebody else.
local function classes(map)
	UnitClass = function(unit)
		local class = map[unit]
		if not class then return realUnitClass(unit) end
		return class:sub(1, 1) .. class:sub(2):lower(), class
	end
	UnitPowerMax = function(unit, ...)
		local class = map[unit]
		if class == "WARRIOR" or class == "ROGUE" then return 0 end
		return realPowerMax(unit, ...)
	end
end

-- What the player has learned: the ranks of those of the class's buffs for
-- others named by key, and any other spell ids.
local function know(ns, class, keys, ids)
	local set = {}
	for _, id in ipairs(ids or {}) do set[id] = true end
	for _, key in ipairs(keys or {}) do
		local buff = ns.FindBuff(class, key)
		for _, id in ipairs(buff and buff.ranks or {}) do set[id] = true end
	end
	IsSpellKnown = function(id) return set[id] == true end
	IsPlayerSpell = IsSpellKnown
end

-- What the tooltip is told, kept with its colours: the mock keeps the words
-- alone. The picture draws the box; every word in it is the addon's.
local function recordTooltip()
	ShotTip = nil
	GameTooltip.SetOwner = function(self, owner, anchor)
		realTip[1](self, owner, anchor)
		ShotTip = { anchor = anchor, owner = type(owner) == "table" and owner._serial or nil, lines = {} }
	end
	GameTooltip.AddLine = function(self, text, r, g, b, wrap)
		realTip[2](self, text)
		if ShotTip then
			ShotTip.lines[#ShotTip.lines + 1] = { text = tostring(text), r = r, g = g, b = b, wrap = wrap and true or false }
		end
	end
	GameTooltip.AddDoubleLine = function(self, left, right, lr, lg, lb, rr, rg, rb)
		realTip[3](self, left, right)
		if ShotTip then
			ShotTip.lines[#ShotTip.lines + 1] = { left = tostring(left), right = tostring(right),
				lr = lr, lg = lg, lb = lb, rr = rr, rg = rg, rb = rb }
		end
	end
end

-- As render_prompt.lua boots: up with nobody about, well past the login and
-- every cooldown, and the nameplates the state names known to the scan.
local function boot(ns, names)
	-- The player is somebody else in the pictures: Mort Defrette is the one who
	-- buffs you there, and nobody is offered a buff back to themselves.
	Mock.playerName = { "Tamsin", "Alder" }
	spells()
	people(names)
	ns.addon:OnInitialize()
	ns.addon:OnEnable()
	ns.addon:PLAYER_ENTERING_WORLD()
	Mock.runTimers(3)
	Mock.advance(60)
	wipe(ns.owed)
	wipe(ns.tried)
	ns.pendingClick = nil
	for unit in pairs(names) do
		if unit:find("^nameplate") then ns.nameplateUnits[unit] = true end
	end
	ns.Guard("probe", ns.ProbeCapabilities)
	return ns
end

-- The panel a little wider than the default, for the moments that name
-- Mort Defrette in full: "could not buff Mort Defrette" is cut at
-- 220 with the fonts CI draws with, and the strip's rows keep one size.
local function roomy(ns)
	ns.db.profile.prompt.width = 260
end

local function owe(ns, name, class)
	ns.owed[name] = { expires = GetTime() + 100, at = GetTime(), class = class or "PRIEST" }
end

-- Somebody asking for the buff in /say, as the client delivers the line.
local function ask(ns, name, unit, line)
	ns.addon:CHAT_MSG_SAY("CHAT_MSG_SAY", line or "int pls?", name, "Common", "", "", "", 0, 0, "", 0, 1,
		"Player-1-" .. unit)
end

local function settle(ns)
	ns.Prompt:ApplyStyle()
	ns.addon:Tick()
	FrameTree.settle()
	local queue = ns.BuildQueue()
	local top = queue[1]
	ShotTop = top and { name = top.name, reason = top.reason } or false
	-- Everybody the addon would offer, in order, and what each would get.
	ShotQueue = {}
	for i, entry in ipairs(queue) do
		ShotQueue[i] = { name = entry.name, reason = entry.reason, buff = entry.buff and entry.buff.key or false }
	end
end

local function list(ns, rows)
	ns.db.profile.prompt.showQueue = true
	ns.db.profile.prompt.queueRows = rows
end

local ELOWEN = { "Mort", "Defrette" }
local BRAM = { "Bram", "Cinderfell" }
local MARIBEL = { "Maribel", "Quickwater" }
local OSKAR = { "Oskar", "Fenwick" }
local SABLE = { "Sable", "Harrow" }
-- Short names for the rows under a translated prompt. A row has a fixed width
-- and German and French need most of it for the reason, so a long name there
-- only shows the reason being cut.
local MIRA = { "Mira", "Holt" }
local IVO = { "Rowan", "Lark" }
local TAM = { "Tam", "Rook" }

-- The mouse on a name in the list, as the client does it: the row's own
-- OnEnter lights it and puts the tooltip up (Prompt/Button.lua).
local function hover(ns, n)
	local button = ns.Prompt:Regions().rowButtons[n]
	local onEnter = button:GetScript("OnEnter")
	onEnter(button)
	FrameTree.settle()
	ShotHover = { id = button._serial, row = n }
end

-- The mouse on the prompt itself: its own OnEnter puts its tooltip up, as
-- deep as the setting and Shift allow (Prompt/Button.lua TooltipDepth).
local function hoverPrompt(ns)
	local button = ns.Prompt:GetButton()
	local onEnter = button:GetScript("OnEnter")
	onEnter(button)
	FrameTree.settle()
	ShotHover = { id = button._serial }
end

-- The tooltip's choices as the options model offers them, for the picture
-- that names them: what each is called and the order they are listed in, and
-- the two places it can go.
local function tipChoices(ns)
	local look = ns.optionsTable and ns.optionsTable.args.appearance
	local tip = look and look.args.tooltip
	local where = look and look.args.tooltipPosition
	ShotTipChoices = tip and where and {
		values = tip.values, sorting = tip.sorting, desc = tip.desc,
		positions = where.values, positionsDesc = where.desc,
	} or false
end

-- The prompt with its tooltip up: Short, the default, which Shift held turns
-- into the full one. The client's own Shift is asked; the mock has none.
local function tipped(ns, shift)
	boot(ns, { nameplate1 = ELOWEN })
	recordTooltip()
	rawset(_G, "IsShiftKeyDown", function() return shift end)
	owe(ns, "Mort Defrette")
	settle(ns)
	tipChoices(ns)
	hoverPrompt(ns)
end

-- A key or a controller button bound to the prompt, in a look that shows the
-- key (Arcane), with the client's own words for it: tests/mockmacros.lua
-- answers GetBindingText as the client does, a pad button as the inline atlas
-- of its glyph, which the picture paints where the chip holds it.
local function keyed(ns, key)
	Mock.bindings = { [key] = "CLICK MannersPrompt:LeftButton" }
	rawset(_G, "GetBindingText", Mock.bindingText)
	boot(ns, { nameplate1 = ELOWEN })
	ns.db.profile.prompt.style = "arcane"
	-- The key on the prompt is what this picture is of: Show my key, always.
	ns.db.profile.prompt.keycap = "show"
	owe(ns, "Mort Defrette")
	settle(ns)
	ns.ClampSettings()
	ShotStyle = ns.db.profile.prompt.style
end

-- A weapon in each hand and what the bags hold, as the client answers about
-- them: the mock's item API is the weapon's enchants alone. Item ids are
-- Buffs.lua's; the dagger is a made-up id of subclass 15, as GetItemInfoInstant
-- answers one.
local INSTANT_POISON, DAGGER = 8928, 900015
local ITEMS = {
	[INSTANT_POISON] = { name = "Instant Poison VI", icon = 132273 },
	[DAGGER] = { weapon = 15 },
}
local function carrying(counts, hands, level)
	rawset(_G, "C_Item", nil)
	local base = C_Item
	local api = {}
	for k, v in pairs(base or {}) do api[k] = v end
	api.GetItemCount = function(id) return counts[id] or 0 end
	api.GetItemNameByID = function(id) return ITEMS[id] and ITEMS[id].name end
	api.RequestLoadItemDataByID = function() end
	api.GetItemIconByID = function(id) return ITEMS[id] and ITEMS[id].icon end
	api.GetItemInfoInstant = function(id)
		local item = ITEMS[id] or {}
		if item.weapon then return id, "Weapon", "", "INVTYPE_WEAPON", 135932, 2, item.weapon end
		return id, "Miscellaneous", "", "", item.icon or 135932, 15, 0
	end
	rawset(_G, "C_Item", api)
	rawset(_G, "GetInventoryItemID", function(unit, slot)
		if unit == "player" then return hands[slot] end
	end)
	rawset(_G, "UnitLevel", function(unit)
		if unit == "player" then return level end
		return 12
	end)
end

-- The newer moments' own settle: a few seconds on first, past every reading
-- the addon keeps of who is dead or what they wear, and what the top of the
-- queue is offered for, which the reason alone no longer says (a resurrection
-- and a cure are both "group").
local function settleKind(ns)
	Mock.advance(4)
	settle(ns)
	local top = ns.BuildQueue()[1]
	ShotKind = top and {
		res = top.res and true or false, cure = top.cure and true or false,
		courtesy = top.courtesy and top.courtesy.stage or false, ask = top.ask and true or false,
		spell = ns.EntrySpellName(top),
	} or false
end

-- A buff landing in a look, for the animated pictures: the favour waiting,
-- and the same favour returned. The time is the picture's (`--at`).
local function landing(style, landed)
	return function(ns)
		boot(ns, { nameplate1 = ELOWEN })
		roomy(ns)
		ns.db.profile.prompt.style = style
		owe(ns, "Mort Defrette")
		settle(ns)
		ns.ClampSettings()
		ShotStyle = ns.db.profile.prompt.style
		if landed then
			ns.Prompt:ShowOutcome("cast", "Mort Defrette")
			FrameTree.settle()
		end
	end
end

local added = {
	-- More than buffs, one moment each. A priest in a party of three, one of
	-- them dead: the resurrection comes before the member missing Fortitude.
	{ key = "shot-res", at = 0.85, setup = function(ns)
		Mock.class = "PRIEST"
		Mock.groupSize = 3
		partyIsParty()
		know(ns, "PRIEST", { "fortitude" }, { 2006, 2010 })
		rawset(_G, "UnitIsDeadOrGhost", function(unit) return unit == "party1" end)
		rawset(_G, "UnitIsGhost", function() return false end)
		rawset(_G, "UnitHasIncomingResurrection", function() return false end)
		rawset(_G, "UnitAffectingCombat", function() return false end)
		boot(ns, { party1 = OSKAR, party2 = MIRA })
		settleKind(ns)
	end },
	-- A druid whose party wears Mark of the Wild already, one of them
	-- poisoned, with Cure my party and raid ticked.
	{ key = "shot-cure", at = 0.85, setup = function(ns)
		Mock.class = "DRUID"
		Mock.groupSize = 3
		Mock.held = { [1126] = true }
		partyIsParty()
		know(ns, "DRUID", {}, { 1126, 8946, 2782 })
		local base = C_UnitAuras
		rawset(_G, "C_UnitAuras", setmetatable({
			GetAuraDataByIndex = function(unit, index, filter)
				if filter ~= "HARMFUL" then return base.GetAuraDataByIndex(unit, index, filter) end
				if unit ~= "party1" or index ~= 1 then return nil end
				return { name = "Deadly Poison", spellId = 2818, dispelName = "Poison",
					expirationTime = Mock.now + 60, duration = 60, isHarmful = true, auraInstanceID = 9001 }
			end,
		}, { __index = base }))
		boot(ns, { party1 = BRAM, party2 = MIRA })
		ns.db.profile.sources.cures = true
		ns.ForgetCureRead("party1")
		settleKind(ns)
	end },
	-- A mage with water in the bags and Water and food ticked, asked in /say.
	{ key = "shot-water", at = 0.85, setup = function(ns)
		Mock.class = "MAGE"
		know(ns, "MAGE", { "intellect" }, { 5504, 5505, 5506, 6127, 10138, 10139, 10140 })
		rawset(_G, "GetItemCount", function() return 20 end)
		rawset(_G, "IsResting", function() return false end)
		boot(ns, { nameplate1 = MARIBEL })
		ns.db.profile.sources.asked = true
		ns.db.profile.sources.courtesyRefresh = true
		ask(ns, "Maribel Quickwater", "nameplate1", "water pls")
		settleKind(ns)
	end },
	-- A warrior, who has nothing to give, beside a priest: with Ask people
	-- for a buff I'm missing ticked, the prompt offers to ask.
	{ key = "shot-ask", at = 0.85, setup = function(ns)
		Mock.class = "WARRIOR"
		Mock.unitClass = "PRIEST"
		Mock.playerHeld = {}
		rawset(_G, "IsResting", function() return false end)
		rawset(_G, "UnitAffectingCombat", function() return false end)
		boot(ns, { nameplate1 = SABLE })
		ns.db.profile.sources.ask = true
		-- Nobody is asked until they have stayed in reach a while; the picture skips the wait.
		if ns.Ask then ns.Ask.ARRIVE_SECONDS = 0 end
		settleKind(ns)
	end },
	-- The hero: a favour to return, the pulse near its brightest.
	{ key = "shot-owed", at = 0.85, setup = function(ns)
		boot(ns, { nameplate1 = ELOWEN })
		owe(ns, "Mort Defrette")
		settle(ns)
	end },
	-- The hero's moment: that same favour returned, the cast confirmed. The
	-- queue is read before the outcome is painted, so ShotTop is still the
	-- favour the button was about to return; what the prompt then shows is
	-- the addon's own outcome for a buff that landed. The time is where the
	-- landing reads best: the rings off the icon spread, the wave crossing
	-- the panel, the words fully drawn.
	{ key = "shot-landed", at = 0.20, setup = function(ns)
		boot(ns, { nameplate1 = ELOWEN })
		roomy(ns)
		owe(ns, "Mort Defrette")
		settle(ns)
		ns.Prompt:ShowOutcome("cast", "Mort Defrette")
		FrameTree.settle()
	end },
	-- The three moments of the film strip, each from the one favour: it
	-- arrives, the buff lands, the game refuses it. Which frame is taken is
	-- the picture's choice (`--at`), not the state's.
	{ key = "shot-moment-arrival", at = 0.05, setup = function(ns)
		boot(ns, { nameplate1 = ELOWEN })
		roomy(ns)
		owe(ns, "Mort Defrette")
		settle(ns)
	end },
	{ key = "shot-moment-refused", at = 0.15, setup = function(ns)
		boot(ns, { nameplate1 = ELOWEN })
		roomy(ns)
		owe(ns, "Mort Defrette")
		settle(ns)
		ns.Prompt:ShowOutcome("failed", "Mort Defrette", "Out of range.")
		FrameTree.settle()
	end },
	{ key = "shot-target", at = 0.85, setup = function(ns)
		boot(ns, { target = BRAM })
		settle(ns)
	end },
	{ key = "shot-asked", at = 0.85, setup = function(ns)
		boot(ns, { nameplate1 = MARIBEL })
		ns.db.profile.sources.asked = true
		ask(ns, "Maribel Quickwater", "nameplate1")
		settle(ns)
	end },
	{ key = "shot-group", at = 0.85, setup = function(ns)
		Mock.groupSize = 2
		partyIsParty()
		boot(ns, { party1 = OSKAR })
		settle(ns)
	end },
	{ key = "shot-nearby", at = 0.85, setup = function(ns)
		boot(ns, { nameplate1 = SABLE })
		settle(ns)
	end },
	-- A favour on top and three more behind it, each a sentence the
	-- translation had to say: what the translated pictures show. The third is
	-- a second favour rather than a passer-by, because a passer-by's line
	-- names the spell, and a long translation of "needs Arcane Intellect" does not
	-- fit a row at the default width -- the addon cuts it with an ellipsis,
	-- which is true and not what a picture of the translation is for.
	{ key = "shot-list", at = 0.85, setup = function(ns)
		-- The translated pictures boot through render_prompt.lua's own boot, so
		-- the player's other name is given here as well.
		Mock.playerName = { "Tamsin", "Alder" }
		Mock.groupSize = 2
		partyIsParty()
		boot(ns, { nameplate1 = ELOWEN, nameplate2 = MIRA, party1 = TAM, nameplate3 = IVO })
		ns.db.profile.sources.asked = true
		list(ns, 3)
		owe(ns, "Rowan Lark", "DRUID")
		Mock.advance(20)
		owe(ns, "Mort Defrette")
		ask(ns, "Mira Holt", "nameplate2")
		settle(ns)
	end },
	-- The list with a name under the cursor. A paladin on Forever, with the
	-- buff order Who to buff shows in its own picture (Wisdom first): a caster
	-- is offered Wisdom and a fighter Kings, so the icons beside the names are
	-- not all one. Five people, five reasons: the target on the panel, the
	-- other four in the list, and the cursor on the second.
	{ key = "shot-click", at = 0.85, setup = function(ns)
		Mock.class = "PALADIN"
		Mock.groupSize = 2
		partyIsParty()
		classes({ target = "WARRIOR", nameplate1 = "DRUID", nameplate2 = "ROGUE",
			party1 = "PALADIN", nameplate3 = "ROGUE" })
		know(ns, "PALADIN", { "wisdom", "might", "kings" })
		boot(ns, { target = BRAM, nameplate1 = ELOWEN, nameplate2 = MARIBEL, party1 = OSKAR,
			nameplate3 = SABLE })
		recordTooltip()
		ns.db.profile.sources.asked = true
		list(ns, 4)
		ns.MoveBuff("wisdom", -1)
		owe(ns, "Mort Defrette", "DRUID")
		ask(ns, "Maribel Quickwater", "nameplate2", "kings pls?")
		-- The whole tooltip, which the picture's captions rest on: Short, the
		-- default, says what the clicks do only with Shift held.
		ns.db.profile.prompt.tooltip = "full"
		settle(ns)
		hover(ns, 2)
	end },
	-- A mage with Arcane Intellect up and no armor.
	{ key = "shot-self-armor", at = 0.85, setup = function(ns)
		Mock.class = "MAGE"
		know(ns, "MAGE", { "intellect" }, { 168 })
		Mock.playerHeld = { [10157] = true, [10156] = true, [1461] = true, [1460] = true, [1459] = true }
		boot(ns, {})
		settle(ns)
	end },
	-- A rogue with a poison in the bags and a bare dagger in each hand.
	{ key = "shot-self-poison", at = 0.85, setup = function(ns)
		Mock.class = "ROGUE"
		carrying({ [INSTANT_POISON] = 2 }, { [16] = DAGGER, [17] = DAGGER }, 60)
		know(ns, "ROGUE", {}, {})
		boot(ns, {})
		-- A weapon's poison is off by default since 1.12: ticked to Automatic,
		-- as the rogue in the picture has.
		for _, families in pairs(ns.OWN_BUFFS or {}) do
			for _, family in ipairs(families) do
				if family.enhance then ns.db.profile.ownBuffs.pick[family.key] = "auto" end
			end
		end
		settle(ns)
	end },
	-- A mage who has dropped her own Arcane Intellect: the buff she gives
	-- everybody else, come round to her.
	{ key = "shot-self-intellect", at = 0.85, setup = function(ns)
		Mock.class = "MAGE"
		know(ns, "MAGE", { "intellect" })
		Mock.playerHeld = {}
		boot(ns, {})
		ns.ForgetUnitAuras(ns.plain(UnitGUID("player")))
		settle(ns)
	end },
	-- The prompt's own tooltip, Short and, with Shift held, Full.
	{ key = "shot-tip-short", at = 0.85, setup = function(ns) tipped(ns, false) end },
	{ key = "shot-tip-full", at = 0.85, setup = function(ns) tipped(ns, true) end },
	-- A key on the prompt, and a controller's first face button.
	{ key = "shot-key", at = 0.85, setup = function(ns) keyed(ns, "F") end },
	{ key = "shot-pad", at = 0.85, setup = function(ns) keyed(ns, "PAD1") end },
	-- Four of the reasons on screen at once, in either palette: the four the
	-- caption names.
	{ key = "shot-palette-standard", at = 0.85, setup = function(ns)
		Mock.groupSize = 2
		partyIsParty()
		boot(ns, { target = BRAM, nameplate1 = ELOWEN, party1 = OSKAR, nameplate2 = SABLE })
		list(ns, 3)
		owe(ns, "Mort Defrette")
		settle(ns)
	end },
	{ key = "shot-palette-colourblind", at = 0.85, setup = function(ns)
		Mock.groupSize = 2
		partyIsParty()
		boot(ns, { target = BRAM, nameplate1 = ELOWEN, party1 = OSKAR, nameplate2 = SABLE })
		list(ns, 3)
		ns.db.profile.prompt.reasonPalette = "colourblind"
		owe(ns, "Mort Defrette")
		settle(ns)
	end },
}
-- The same moment in every look the Look tab offers: a favour to return, two
-- passers-by waiting behind it (the count), and a key bound to the prompt, as
-- most players who use it have -- the looks that show the key only show it
-- with one bound. ShotStyle is the look the profile ends up on, so a look the
-- addon refused or put back is caught rather than drawn under another's name.
for _, style in ipairs({ "glass", "framed", "toast", "arcane", "minimal", "ghost", "hairline", "pill", "slate", "outline", "luxe", "ribbon", "letter", "warchief", "gearworks", "frost", "firemage", "archmage", "fel", "wild", "lightbringer", "stormcaller", "ebon", "leather", "forge", "priest", "rogue", "monk", "demonhunter", "evoker" }) do
	added[#added + 1] = { key = "shot-look-" .. style, at = 0.85, setup = function(ns)
		Mock.bindings = { F = "CLICK MannersPrompt:LeftButton" }
		boot(ns, { nameplate1 = ELOWEN, nameplate2 = SABLE, nameplate3 = MIRA })
		ns.db.profile.prompt.style = style
		-- A little wider than a new profile: a painted look with its keycap and
		-- the count both up has less room, and a thirteen-letter name is cut.
		ns.db.profile.prompt.width = math.max(ns.db.profile.prompt.width, 290)
		owe(ns, "Mort Defrette")
		settle(ns)
		ns.ClampSettings()
		ShotStyle = ns.db.profile.prompt.style
	end }
end
for _, style in ipairs({ --GIFS
}) do
	added[#added + 1] = { key = "shot-wait-" .. style, at = 0.85, setup = landing(style, false) }
	added[#added + 1] = { key = "shot-land-" .. style, at = 0.20, setup = landing(style, true) }
end
-- Every state starts from the mock as it was: what an earlier one made of the
-- classes, the spellbook, the bags and the tooltip is put back first.
local function restore()
	UnitClass, UnitPowerMax = realUnitClass, realPowerMax
	IsSpellKnown, IsPlayerSpell = realKnown, realPlayerSpell
	rawset(_G, "C_Item", nil)
	rawset(_G, "UnitLevel", realLevel)
	rawset(_G, "GetInventoryItemID", realInventoryItem)
	rawset(_G, "IsShiftKeyDown", realShift)
	rawset(_G, "GetBindingText", realBindingText)
	for _, name in ipairs(WORLD) do rawset(_G, name, realWorld[name]) end
	GameTooltip.SetOwner, GameTooltip.AddLine, GameTooltip.AddDoubleLine = realTip[1], realTip[2], realTip[3]
	ShotTip, ShotHover, ShotQueue, ShotTipChoices, ShotKind = nil, nil, nil, nil, nil
end
for _, state in ipairs(added) do
	local setup = state.setup
	state.setup = function(ns)
		restore()
		return setup(ns)
	end
	state.title = state.key
	table.insert(R.states, state)
end
"""
PROMPT_STATES = PROMPT_STATES.replace("--SPELLS\n", SPELL_LUA)
PROMPT_STATES = PROMPT_STATES.replace("--GIFS\n", ", ".join('"%s"' % f[0] for f in FILMS) + "\n")

# The options window's, added to render_options.lua's in the same way: the
# spell icons put in front of the mock's one for all (re-read by the probe,
# which asked for them at login), and, once the window is open, where the buff
# order's rows and arrows are, and in what order the rows stand, so the run
# can check the picture shows the order it says.
OPTIONS_STATES = r"""
local R = ...
--SPELLS

R.BEFORE.icons = function(ns)
	rawset(_G, "C_Spell", spellApi(nil))
	ns.Guard("probe", ns.ProbeCapabilities)
end

-- A key on the prompt, as most players who use it have: without one the Start
-- here page carries a red dot, which says the setup is not done.
R.BEFORE.keybound = function()
	Mock.bindings = { F = "CLICK MannersPrompt:LeftButton" }
end

-- The window dragged wide, as far as a 1280 picture shows it whole at the
-- game's own size: two columns of sections.
R.AFTER.twocolumns = function(ns)
	ns.WindowUI.SetWindowSize(1236, 720)
end

R.AFTER.locate = function(ns)
	local row = ns.WindowUI.RowFor("who.orderPick")
	ShotOrder = { list = row.list._serial, lines = {} }
	for i, line in ipairs(row.lines) do
		ShotOrder.lines[i] = { key = line.key, up = line.up._serial, down = line.down._serial }
	end
end
"""
OPTIONS_STATES = OPTIONS_STATES.replace("--SPELLS\n", SPELL_LUA)

# A day of ordinary play, oldest first, through Ledger.lua's own entry points:
# favours returned, one still owed, one that ran out, one nothing you cast
# could return, buffs given to the group and to strangers.
#
# The ledger is written to directly, which skips the addon's judgement of who
# can be offered anything: a row saying Arcane Intellect went to a warrior is a
# row the addon never writes, and one was drawn four rows under a warrior it
# said nothing could reach. So every person here is also put to the queue, the
# way it weighs a favour it has no unit token for -- by class alone -- and a row
# the queue disagrees with is recorded in ShotDoubts for the run to report.
LEDGER_STATES = r"""
local R = ...

-- Whether the queue would offer this person anything. A debt with no token is
-- the one path that judges somebody by class and nothing else, so it asks the
-- addon's own question without restating which classes have mana.
local function offered(ns, name, class)
	local saved = ns.owed[name]
	ns.owed[name] = { expires = GetTime() + 100, at = GetTime(), class = class }
	local found = false
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.name == name then found = true end
	end
	ns.owed[name] = saved
	return found
end

local function doubt(msg)
	ShotDoubts[#ShotDoubts + 1] = msg
end

local function received(ns, name, class, spell, useless)
	-- A useless favour is one nothing you cast could return; any other is one
	-- the prompt would have offered to pay back.
	if offered(ns, name, class) == (useless == true) then
		doubt(name .. " (" .. class .. ") is drawn as "
			.. (useless and "beyond anything you cast" or "a favour you could return")
			.. ", and the queue says otherwise")
	end
	ns.Ledger.Received({ name = name, class = class, key = spell }, useless)
end
local function returned(ns, name, ago)
	ns.Ledger.Settled(name, { at = GetTime() - ago }, { buffKey = "intellect" }, 1459)
end
local function gave(ns, name, class, inGroup)
	if not offered(ns, name, class) then
		doubt(name .. " (" .. class .. ") is drawn as given Arcane Intellect, "
			.. "which the queue would never offer them")
	end
	ns.Ledger.Settled(name, nil, { inGroup = inGroup, class = class }, 1459)
end

local function day(ns)
	received(ns, "Isolde Brightwind", "PALADIN", 20217)
	Mock.advance(40)
	returned(ns, "Isolde Brightwind", 40)
	Mock.advance(3 * 3600)
	gave(ns, "Pell Ambersong", "HUNTER", false)
	Mock.advance(300)
	gave(ns, "Nadia Coldbrook", "WARLOCK", false)
	Mock.advance(2400)
	received(ns, "Faelan Dunmere", "DRUID", 1126)
	Mock.advance(900)
	ns.Ledger.LetGo("Faelan Dunmere")
	Mock.advance(3600)
	-- The group's two have mana: Arcane Intellect is no use to anybody
	-- without, and the prompt does not offer it to them.
	gave(ns, "Oskar Fenwick", "PALADIN", true)
	Mock.advance(15)
	gave(ns, "Wren Tallowmere", "HUNTER", true)
	Mock.advance(1200)
	received(ns, "Korwin Blackbriar", "WARRIOR", 6673, true)
	Mock.advance(900)
	received(ns, "Rowan Ashvale", "PRIEST", 21562)
	Mock.advance(25)
	returned(ns, "Rowan Ashvale", 25)
	Mock.advance(600)
	gave(ns, "Sable Harrow", "SHAMAN", false)
	Mock.advance(400)
	received(ns, "Mort Defrette", "DRUID", 1126)
	Mock.advance(30)
end

table.insert(R.states, { key = "shot-ledger", title = "shot-ledger", setup = function(ns)
	day(ns)
	-- Months of play behind the day, so the counts at the top are worth
	-- showing: the lifetime counts are kept apart from the list, which holds
	-- only its last 200 rows, so these stand beside it as they would in game.
	local t = ns.db.char.ledger.totals
	t.received, t.returned, t.letGo, t.group, t.strangers = 164, 137, 21, 58, 212
	ns.addon:HandleSlash("ledger")
end })
"""


def fwd(p):
    return p.replace("\\", "/")


def prompt_states(addon_dir, locale="", spell_name=""):
    """render_prompt.lua, loaded as render_prompt.load_states loads it, with the
    listing states added. Loaded here rather than through load_states because
    the states are compiled in the same Lua runtime, which that hides."""
    rp.draw_from(addon_dir)  # its art from the tree drawn
    lua = rl.lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().print = lambda *a: None
    run = lua.eval("function(path, dir, addon, locale) "
                   "local f = assert(loadfile(path)) return f(dir, addon, locale) end")
    R = run(fwd(os.path.join(ROOT, "tools", "render_prompt.lua")), fwd(ROOT), fwd(addon_dir),
            locale)
    # The width the addon is told a line is, as render_prompt sets it: the
    # face this picture draws with, so a line it shrank to fit is drawn fitting.
    # In the face the line is set in, as render_prompt measures: Ribbon, Letter
    # and Leather set their names in a display serif much wider than the
    # regular face, and a width taken in the wrong one fits a name the picture
    # then draws cut.
    lua.globals().FrameTree.measure = lambda text, size: (
        rp.get_font(float(size) * 4, face=lua.globals().FrameTree.fontPath).getlength(rp.plain_text(text)) / 4)
    lua.compile(PROMPT_STATES)(R, spell_name)
    return lua, R


def ledger_states(addon_dir):
    rp.draw_from(addon_dir)  # its art from the tree drawn
    lua = rl.lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().print = lambda *a: None
    run = lua.eval("function(path, dir, addon, measure) "
                   "local f = assert(loadfile(path)) return f(dir, addon, measure) end")
    R = run(fwd(os.path.join(ROOT, "tools", "render_ledger.lua")), fwd(ROOT), fwd(addon_dir),
            rl.measure)
    lua.compile(LEDGER_STATES)(R)
    return lua, R


def options_states(addon_dir, cls):
    """render_options.lua, loaded as render_options.load loads it, as the
    class `cls`, with the listing's states added. Loaded here rather than
    through render_options.load because the states are compiled in the same
    Lua runtime, which that hides."""
    rp.draw_from(addon_dir)  # its art from the tree drawn
    lua = ro.lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().print = lambda *a: None
    run = lua.eval("function(path, dir, addon, locale, class, measure, wrap) "
                   "local f = assert(loadfile(path)) return f(dir, addon, locale, class, measure, wrap) end")
    R = run(fwd(os.path.join(ROOT, "tools", "render_options.lua")), fwd(ROOT), fwd(addon_dir),
            "", cls, ro.measure, ro.lua_wrap)
    lua.compile(OPTIONS_STATES)(R)
    return lua, R


def use_faces(locale):
    """Point render_prompt at a face that has the language's script in it."""
    if locale in CJK_LOCALES:
        rp.FONT_CANDIDATES[:] = CJK_REGULAR + LATIN_REGULAR
        rp.BOLD_CANDIDATES[:] = CJK_BOLD + LATIN_BOLD
    else:
        rp.FONT_CANDIDATES[:] = LATIN_REGULAR
        rp.BOLD_CANDIDATES[:] = LATIN_BOLD
    rp._font_cache.clear()


def snap_of(R, lua, key, *args):
    """One state's snapshot, or None with the reason recorded."""
    lua.globals().ShotTop = None
    lua.globals().ShotQueue = None
    lua.globals().ShotHover = None
    lua.globals().ShotTip = None
    lua.globals().ShotTipChoices = None
    try:
        snap = R["run"](key, *args)
    except Exception as e:  # noqa: BLE001 - a Lua error is a state that cannot be built
        problem("%s: the addon could not be put into this state: %s" % (key, e))
        return None, None
    if snap is None:
        problem("%s: the renderer has no such state" % key)
        return None, None
    snap = rp.to_py(snap)
    if snap.get("errors"):
        problem("%s: %d guarded error(s), first %s" % (key, snap["errors"], snap.get("firstError")))
    top = rp.to_py(lua.globals().ShotTop)
    return snap, top if isinstance(top, dict) else None


def shown_texts(snap, tree_class):
    tree = tree_class(snap)
    out = []
    for r in tree.regions.values():
        if r["kind"] != "FontString" or not r.get("text"):
            continue
        if not all(c.get("shown", True) for c in tree.chain(r)):
            continue
        if (r.get("alpha") if r.get("alpha") is not None else 1) <= 0:
            continue
        out.append(rp.plain_text(r["text"]).strip())
    return [t for t in out if t]


def expect_top(key, top, name, reason):
    if not top:
        problem("%s: nobody is on the prompt; the picture would show it empty" % key)
    elif top.get("name") != name or top.get("reason") != reason:
        problem("%s: the prompt shows %s (%s), not %s (%s)"
                % (key, top.get("name"), top.get("reason"), name, reason))


def expect_names(key, texts, names):
    # Read without case: a look may set names in capitals.
    joined = "\n".join(texts).lower()
    for name in names:
        if name.lower() not in joined:
            problem("%s: %s is not drawn anywhere on it" % (key, name))


# ---------------------------------------------------------------- glyphs

_notdef = {}
_glyph = {}


def missing_glyphs(path, text):
    """The characters of `text` the face at `path` draws as its missing-glyph
    box. Pillow draws whatever the face gives it without complaint, so a
    Chinese line in a Latin face is a row of identical boxes that nothing else
    would notice."""
    if path is None:
        return sorted(set(c for c in text if not c.isspace()))
    font = ImageFont.truetype(path, 24)
    if path not in _notdef:
        # A private-use character no face used here defines.
        _notdef[path] = bytes(font.getmask("\U0010FFFD"))
    out = set()
    for c in set(text):
        if c.isspace() or c == "\u200b":
            continue
        key = (path, c)
        if key not in _glyph:
            _glyph[key] = bytes(font.getmask(c)) == _notdef[path]
        if _glyph[key]:
            out.add(c)
    return sorted(out)


def check_glyphs(key, texts):
    for bold in (False, True):
        path = rp.font_path(bold)
        if path is None:
            problem("%s: no TrueType face is installed; the renderer would draw the bitmap "
                    "default" % key)
            return
        gone = missing_glyphs(path, "".join(texts))
        if gone:
            problem("%s: %s cannot draw %s -- it would come out as boxes"
                    % (key, os.path.basename(path), "".join(gone[:12])))


# ---------------------------------------------------------------- layers

# Set while a layer is drawn: the flat colour the renderer's backdrop is
# replaced with, and the canvas it left behind, before it was clipped.
_matte = [None]
_last = [None]
_backdrop = rp.Canvas.backdrop
_image = rp.Canvas.image


def _matte_backdrop(self, kind=None, seed=7):
    if _matte[0] is None:
        return _backdrop(self, kind, seed)
    self.rgb[:] = _matte[0]


def _keep_image(self):
    _last[0] = self.rgb.copy()
    return _image(self)


rp.Canvas.backdrop = _matte_backdrop
rp.Canvas.image = _keep_image

# The lines drawn cut while the current layer is drawn. The addon leaves a
# line that does not fit to the client, which cuts it and adds an ellipsis, so
# the text the addon set is whole and only the drawing shows the cut: a
# translated passer-by row once went out cut short with every check on the
# text passing. The test is the one render_prompt.draw_text cuts
# on, asked before it draws; the ledger's single lines go through it as well.
_cut = []
_draw_text = rp.draw_text

# An inline atlas in a line: |A:name:height:width|a, which the client draws as a
# picture in the line (a controller button's glyph on a key chip). The renderer
# has no atlas art and would draw the markup as letters, so the markup is left
# out here, the region noted, and the picture paints a glyph where it was.
ATLAS = re.compile(r"\|A:([^:|]*):(\d+):(\d+)[^|]*\|a")
_atlases = []


def _noting_cuts(canvas, tree, r, box, alpha, px, grown=1.0):
    text = r.get("text")
    if text is not None and ATLAS.search(str(text)):
        _atlases.append(r["id"])
        bare = ATLAS.sub("", str(text))
        if not bare.strip():
            return
        r = dict(r, text=bare)
        text = bare
    width = box[2] - box[0]
    if text is not None and r.get("wordWrap") is False and width > 0:
        font = r.get("font") or {}
        f = rp.get_font((font.get("size") or 12) * tree.eff_scale(r) * px)
        full = "".join(p[0] for p in rp.runs(str(text), (1, 1, 1, 1)))
        if f.getlength(full) > width + 0.5:
            _cut.append(rp.plain_text(text).strip())
    return _draw_text(canvas, tree, r, box, alpha, px, grown)


rp.draw_text = _noting_cuts


class Layer:
    """A drawn UI element that can be laid over any backdrop.

    Every way the renderer puts a region on its canvas -- blended, added,
    multiplied -- is linear in what was there before. So drawing the same
    frames once over black and once over white gives, per pixel, what the UI
    adds (`add`) and how much of the world shows through (`through`), and over
    any backdrop the result is add + through * backdrop, exactly: the glow, the
    translucent panel and the text over it land on the painted world as they
    would have been drawn on it. Kept at the renderer's supersampled size and
    cropped to what the UI covers."""

    def __init__(self, draw, key, frame=None, may_cut=()):
        del _cut[:]
        del _atlases[:]
        _matte[0] = 0.0
        draw()
        black = _last[0]
        _matte[0] = 1.0
        draw()
        white = _last[0]
        _matte[0] = None
        # `may_cut`: lines the addon hangs between two edges for the client to
        # cut where they do not fit (a ledger row's line, whose tooltip has
        # it whole). In the published face a cut one is still a
        # picture nobody wants and is refused; in a wider face it says nothing
        # about the published picture, and is noted.
        for line in dict.fromkeys(_cut):
            # Nor does any other line: a wider face (the runner's DejaVu) cuts
            # what the published one fits, the more so in a painted look's well.
            if not IN_PUBLISHED_FACE:
                print("  note: %s: cut in this face, as the client would cut it: %s" % (key, line),
                      file=sys.stderr)
            else:
                problem("%s: a line is drawn cut: %s" % (key, line))
        # The lines holding an inline atlas, left blank for a glyph.
        self.atlases = sorted(set(_atlases))
        add, through = black, np.clip(white - black, 0, 1)
        covered = (add.max(axis=2) > 1.5 / 255) | (through.min(axis=2) < 1 - 1.5 / 255)
        ys, xs = np.nonzero(covered)
        pad = 2 * SS
        y0, y1 = max(0, ys.min() - pad), min(add.shape[0], ys.max() + 1 + pad)
        x0, x1 = max(0, xs.min() - pad), min(add.shape[1], xs.max() + 1 + pad)
        self.add = add[y0:y1, x0:x1]
        self.through = through[y0:y1, x0:x1]
        # Where the screen is on it: the screen point at the top left of what
        # was drawn and the pixels to a unit (the prompt's renderer leaves
        # them on draw_state; the options window's are handed in), and how
        # much was cropped off, so a point in screen units can be found on
        # the layer afterwards.
        self.frame = frame or getattr(rp.draw_state, "frame", None)
        self.crop = (x0, y0)

    @property
    def size(self):
        """Width and height in output pixels."""
        return self.add.shape[1] / SS, self.add.shape[0] / SS

    def at(self, x, y):
        """Where the screen point (x, y), in UI units with y up, is on this
        layer, in output pixels from its top left."""
        left, top, px = self.frame
        return ((x - left) * px - self.crop[0]) / SS, ((top - y) * px - self.crop[1]) / SS


def pixels(zoom):
    """Renderer pixels per UI unit for a zoom, which has to be whole. The
    addon fits its lines to widths measured at the true font size, and the
    renderer opens its face at a whole-pixel size: at a fractional scale a
    label rounds a hair wider than it was measured and is drawn cut with an
    ellipsis the game would never show ("All ti..." for "All time")."""
    px = zoom * SS
    if px != int(px):
        raise ValueError("zoom %s gives %s pixels per unit, not a whole number" % (zoom, px))
    return int(px)


def prompt_layer(key, snap, zoom):
    rp.Tree = PromptTree
    # Wide enough that a glow or a list under the button is never clipped;
    # the layer is cropped to what the prompt covers afterwards.
    rp.TILE_W, rp.TILE_H = 640, 360
    return Layer(lambda: rp.draw_state(snap, px=pixels(zoom)), key)


def ledger_layer(key, snap, zoom, may_cut=()):
    rp.Tree = LedgerTree
    return Layer(lambda: rl.draw_window(snap, px=pixels(zoom)), key, may_cut=may_cut)


def options_layer(key, scene, zoom):
    """The options window, laid out in `scene`, as a layer. The window is
    drawn framed on itself, as render_options draws it, and the frame is
    kept so a control can be found on the layer."""
    frame = ro.window_frame(scene)
    px = pixels(zoom)
    return Layer(lambda: ro.draw_scene(scene, px, None, frame), key, frame=(frame[0], frame[3], px))


class Sheet:
    """A transparent sheet laid over the board like a layer, painted in
    output pixels: what the pictures add to the addon's own drawing -- a
    tooltip box, a mouse pointer, a ring round a control. It never stands in
    for something the addon draws; the words on it are the addon's."""

    def __init__(self, w, h):
        self.w, self.h = int(np.ceil(w)), int(np.ceil(h))
        self.add = np.zeros((self.h * SS, self.w * SS, 3), np.float32)
        self.alpha = np.zeros((self.h * SS, self.w * SS), np.float32)

    @property
    def through(self):
        return np.repeat((1 - self.alpha)[..., None], 3, axis=2)

    @property
    def size(self):
        return self.w, self.h

    def paint(self, shape, colour, alpha=1.0):
        """Lay `colour` over the sheet where `shape` covers it. `shape(draw,
        k)` draws 255 on a mask `k` pixels to an output pixel, and is drawn
        at four times the size and brought down so its edges are smooth."""
        k = SS * 2
        mask = Image.new("L", (self.w * k, self.h * k), 0)
        shape(ImageDraw.Draw(mask), k)
        mask = mask.resize((self.w * SS, self.h * SS), Image.LANCZOS)
        cov = (np.asarray(mask, np.float32) / 255 * alpha)[..., None]
        self.add = np.asarray(colour, np.float32) * cov + self.add * (1 - cov)
        self.alpha = cov[..., 0] + self.alpha * (1 - cov[..., 0])

    def text(self, x, y, raw, size, colour, bold=False):
        """One line, its colour codes honoured, left edge at x and the top of
        its em square at y. Returns its width."""
        face = rp.get_font(size * SS * 2, bold)
        pieces = rp.runs(raw, tuple(colour) + (1,))
        cx = x
        for piece, c in pieces:
            def shape(d, k, piece=piece, cx=cx):
                d.text((cx * k, y * k), piece, font=face, fill=255)
            self.paint(shape, c[:3])
            cx += face.getlength(piece) / (SS * 2)
        return cx - x

    def picture(self, x, y, rgb):
        """An opaque picture, `rgb` an (h, w, 3) array at the sheet's own
        resolution, laid with its top left at x, y in output pixels."""
        h, w = rgb.shape[:2]
        X, Y = int(round(x * SS)), int(round(y * SS))
        self.add[Y:Y + h, X:X + w] = rgb
        self.alpha[Y:Y + h, X:X + w] = 1.0


def measure_line(raw, size, bold=False):
    """How wide `raw` is drawn at `size` output pixels, colour codes left out."""
    return rp.get_font(size * SS * 2, bold).getlength(rp.plain_text(raw)) / (SS * 2)


def wrap_line(raw, size, width):
    """`raw` broken at its spaces to lines no wider than `width`. A colour code
    open at a break is closed there and opened again on the next line."""
    out, line, open_code = [], "", ""
    for word in raw.split(" "):
        trial = word if not line else line + " " + word
        if line and measure_line(trial, size) > width:
            out.append(line + ("|r" if open_code else ""))
            line = open_code + word
        else:
            line = trial
        for m in rp.COLOR_CODE.finditer(word):
            open_code = "" if m.group(0) == "|r" else m.group(0) if m.group(0).startswith("|c") else open_code
    out.append(line)
    return out


def tooltip_sheet(tip, zoom):
    """The tooltip the addon put up, as the game draws one: a dark box, the
    first line larger, the others in the colours the addon gave them, a line
    set to wrap broken at the box's width, a pair of lines (a name and the
    spell) with the second pushed to the right. The words and colours are the
    addon's own, recorded as it called AddLine; the box and the type are
    stood in for here."""
    u = zoom
    body, head = 12 * u, 14 * u
    pad, gap = 10 * u, 3 * u
    rows = []   # (kind, size, bold, payload)
    natural = 0
    first = True
    for line in tip["lines"]:
        # The game sets a tooltip's first line, single or double, in its
        # larger header face.
        size, bold = (head, True) if first else (body, False)
        if "text" in line:
            colour = (line.get("r") or 1, line.get("g") or 1, line.get("b") or 1)
            if line.get("wrap") and not first:
                rows.append(("wrap", body, False, (line["text"], colour)))
            else:
                rows.append(("one", size, bold, (line["text"], colour)))
                natural = max(natural, measure_line(line["text"], size, bold))
        else:
            left = (line.get("lr") or 1, line.get("lg") or 1, line.get("lb") or 1)
            right = (line.get("rr") or 1, line.get("rg") or 1, line.get("rb") or 1)
            rows.append(("two", size, bold, (line["left"], left, line["right"], right)))
            natural = max(natural, measure_line(line["left"], size, bold) + 24 * u
                          + measure_line(line["right"], size, bold))
        first = False
    # Wrapped lines break at the box's width, which is the widest line that
    # does not wrap, so the box is no wider than its widest unwrapped line.
    inner = max(natural, 190 * u)
    laid = []
    for kind, size, bold, payload in rows:
        if kind == "wrap":
            for piece in wrap_line(payload[0], size, inner):
                laid.append(("one", size, bold, (piece, payload[1])))
        else:
            laid.append((kind, size, bold, payload))
    height = pad * 2 + sum(r[1] + gap for r in laid) - gap
    sheet = Sheet(inner + pad * 2 + 2, height + 2)
    box = [1, 1, 1 + inner + pad * 2, 1 + height]

    def rim(d, k):
        d.rounded_rectangle([v * k for v in box], radius=4 * u * k, fill=255)

    def fill(d, k):
        edge = 1.5 * u
        d.rounded_rectangle([(box[0] + edge) * k, (box[1] + edge) * k,
                             (box[2] - edge) * k, (box[3] - edge) * k],
                            radius=3 * u * k, fill=255)
    # A rim in the border's colour with the dark laid over all but its edge.
    sheet.paint(rim, (0.55, 0.57, 0.66))
    sheet.paint(fill, (0.035, 0.035, 0.06))
    y = 1 + pad
    for kind, size, bold, payload in laid:
        x = 1 + pad
        if kind == "two":
            sheet.text(x, y, payload[0], size, payload[1], bold)
            w = measure_line(payload[2], size, bold)
            sheet.text(1 + pad + inner - w, y, payload[2], size, payload[3], bold)
        else:
            sheet.text(x, y, payload[0], size, payload[1], bold)
        y += size + gap
    return sheet


def actionbar_sheet(zoom, slots):
    """A short row of action bar slots as the game draws its bars: square
    slots on a dark bevelled frame, the icon inset with a faint gloss, the
    key in the top right corner and a macro's name along the bottom; a slot
    on cooldown has the game's dark sweep over what is left of it. Nothing
    here is the addon's: the bar is the game's, and the only thing of
    Manners on it is the spell its macro stands for. `slots` is a list of
    (icon file or None, key text, macro name or None, cooldown left 0..1)."""
    u = zoom
    size, gap, pad = 36 * u, 6 * u, 5 * u
    sheet = Sheet(len(slots) * size + (len(slots) - 1) * gap + pad * 2, size + pad * 2)
    for i, (file, key, name, left) in enumerate(slots):
        x0, y0 = pad + i * (size + gap), pad
        x1, y1 = x0 + size, y0 + size

        def square(d, k, grow=0, x0=x0, y0=y0, x1=x1, y1=y1):
            d.rounded_rectangle([(x0 - grow) * k, (y0 - grow) * k, (x1 + grow) * k, (y1 + grow) * k],
                                radius=(2.5 * u + grow) * k, fill=255)
        # The frame: a dark edge, a grey bevel, the slot's floor.
        sheet.paint(lambda d, k: square(d, k, 2.2 * u), (0.03, 0.03, 0.04), 0.9)
        sheet.paint(lambda d, k: square(d, k, 1.2 * u), (0.36, 0.36, 0.40))
        sheet.paint(square, (0.07, 0.07, 0.09))
        if file is not None:
            inset = 1.5 * u
            w = int(round((size - 2 * inset) * SS))
            sheet.picture(x0 + inset, y0 + inset, game_tile(file, w, w))

            def gloss(d, k, x0=x0, y0=y0, x1=x1):
                d.rounded_rectangle([(x0 + inset) * k, (y0 + inset) * k, (x1 - inset) * k, (y0 + size * 0.42) * k],
                                    radius=2 * u * k, fill=255)
            sheet.paint(gloss, (1.0, 1.0, 1.0), 0.10)
        if left:
            # The sweep: what is still to run, darkened clockwise back to
            # twelve o'clock, and a bright edge where the hand is.
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            hand = -90 + 360 * (1 - left)

            def sector(d, k, x0=x0, y0=y0, x1=x1, y1=y1):
                r = size
                d.pieslice([(cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k], hand, 270, fill=255)
                # Clipped to the slot: everything outside it taken back.
                d.rectangle([0, 0, sheet.w * k, y0 * k], fill=0)
                d.rectangle([0, y1 * k, sheet.w * k, sheet.h * k], fill=0)
                d.rectangle([0, 0, x0 * k, sheet.h * k], fill=0)
                d.rectangle([x1 * k, 0, sheet.w * k, sheet.h * k], fill=0)
            sheet.paint(sector, (0.0, 0.0, 0.0), 0.55)
            a = np.radians(hand)
            ex, ey = cx + np.cos(a) * size * 0.55, cy + np.sin(a) * size * 0.55

            def edge(d, k):
                d.line([(cx * k, cy * k), (ex * k, ey * k)], fill=255, width=int(1.4 * u * k))
                d.rectangle([0, 0, sheet.w * k, y0 * k], fill=0)
                d.rectangle([0, y1 * k, sheet.w * k, sheet.h * k], fill=0)
                d.rectangle([0, 0, x0 * k, sheet.h * k], fill=0)
                d.rectangle([x1 * k, 0, sheet.w * k, sheet.h * k], fill=0)
            sheet.paint(edge, (1.0, 0.92, 0.70), 0.85)
        # The key, top right, and the macro's name along the bottom, both in
        # the small white the game uses.
        ks = 10 * u
        kw = measure_line(key, ks)
        sheet.text(x1 - 3 * u - kw + 0.7 * u, y0 + 2 * u + 1.2 * u, key, ks, (0.0, 0.0, 0.0))
        sheet.text(x1 - 3 * u - kw, y0 + 2 * u, key, ks, (1.0, 1.0, 1.0))
        if name:
            ns_ = 8.5 * u
            nw = measure_line(name, ns_)
            nx, ny = (x0 + x1) / 2 - nw / 2, y1 - ns_ - 3.5 * u
            sheet.text(nx + 0.7 * u, ny + 1.2 * u, name, ns_, (0.0, 0.0, 0.0))
            sheet.text(nx, ny, name, ns_, (1.0, 1.0, 1.0))
    return sheet


def gamepad_sheet(size):
    """A controller's face button, `size` output pixels across: a round dark
    button with a pale rim and its letter, drawn where the prompt's key chip
    holds the client's atlas for the button (which the renderer cannot
    draw). A stand-in for the game's own glyph, as the emblems are for
    icons it does not keep."""
    sheet = Sheet(size + 4, size + 4)
    cx = cy = 2 + size / 2
    r = size / 2

    def disc(d, k, grow=0):
        d.ellipse([(cx - r - grow) * k, (cy - r - grow) * k, (cx + r + grow) * k, (cy + r + grow) * k], fill=255)
    sheet.paint(lambda d, k: disc(d, k, 0.5), (0.02, 0.02, 0.03), 0.8)
    sheet.paint(disc, (0.80, 0.84, 0.90))
    sheet.paint(lambda d, k: disc(d, k, -size * 0.09), (0.10, 0.11, 0.14))

    def letter(d, k):
        d.text((cx * k, (cy + size * 0.02) * k), "A", font=rp.get_font(size * 0.72 * k, True), fill=255, anchor="mm")
    sheet.paint(letter, (0.96, 0.96, 0.98))
    return sheet


def pointer_sheet(zoom):
    """A mouse pointer, an arrow with a dark edge. It is the pointer's tip at
    (1, 1) on the sheet, so a point is placed by the tip."""
    u = zoom * 1.3
    arrow = [(0, 0), (0, 16), (4, 12.5), (7.2, 19.5), (10, 18.3), (7, 11.6), (12, 11.2)]
    sheet = Sheet(16 * u + 4, 22 * u + 4)

    def outline(d, k):
        d.polygon([(1 * k + x * u * k, 1 * k + y * u * k) for x, y in arrow], fill=255,
                  outline=255, width=int(2.4 * u * k / SS))

    def body(d, k):
        d.polygon([(1 * k + x * u * k, 1 * k + y * u * k) for x, y in arrow], fill=255)
    sheet.paint(outline, (0.02, 0.02, 0.03))
    sheet.paint(body, (1.0, 1.0, 1.0))
    return sheet


def keycap_sheet(size, letter):
    """A keyboard key, `size` output pixels across, with `letter` on it: the
    player's own key, beside the pointer in the hero. The keyboard's, not
    the addon's (Glass, the default, shows no key on the prompt)."""
    sheet = Sheet(size + 6, size + 8)
    r = size * 0.16

    def cap(d, k, dx=0, dy=0, grow=0):
        d.rounded_rectangle([(3 + dx - grow) * k, (3 + dy - grow) * k, (3 + size + dx + grow) * k,
                             (3 + size + dy + grow) * k], radius=r * k, fill=255)
    sheet.paint(lambda d, k: cap(d, k, 0, 4), (0.02, 0.02, 0.03), 0.85)
    sheet.paint(lambda d, k: cap(d, k, 0, 0, 0.6), (0.78, 0.74, 0.66))
    sheet.paint(lambda d, k: cap(d, k, 0, 0, -size * 0.07), (0.16, 0.15, 0.18))

    def face(d, k):
        d.text(((3 + size / 2) * k, (3 + size * 0.47) * k), letter,
               font=rp.get_font(size * 0.5 * k, True), fill=255, anchor="mm")
    sheet.paint(face, (0.97, 0.94, 0.86))
    return sheet


# ---------------------------------------------------------------- icons
#
# The renderers draw a spell's icon as its initials on a tile, which is right
# for a test render -- it says which spell a row has -- and wrong for a listing.
# In the game the prompt shows the spell's own icon, and Arcane Intellect's
# initials are "AI": the largest thing in the hero picture, next to the addon's
# name, read by anybody skimming a gallery in 2026 as artificial intelligence.
# So the pictures draw the game's own icons, as a player sees them: each one
# the pictures use is kept in tools/icons (from the game's icon art as Wowhead
# serves it, 56 pixels; the packager leaves tools/ out, so none ships in the
# addon). A painted emblem in the renderers' colours stands in for any icon
# not kept there.

def _emblem(kind, n):
    """The emblem's shape as an n-by-n mask, drawn in fractions of the tile."""
    m = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(m)

    def pts(seq):
        return [(x * n, y * n) for x, y in seq]

    def disc(cx, cy, rx, ry=None, fill=255):
        ry = rx if ry is None else ry
        d.ellipse([(cx - rx) * n, (cy - ry) * n, (cx + rx) * n, (cy + ry) * n], fill=fill)

    if kind == "arcane":
        # An eight-pointed star in a thin ring: the arcane school's mark.
        star = []
        for i in range(16):
            a = i * np.pi / 8 - np.pi / 2
            r = 0.40 if i % 4 == 0 else (0.21 if i % 2 == 0 else 0.075)
            star.append((0.5 + r * np.cos(a), 0.5 + r * np.sin(a)))
        d.polygon(pts(star), fill=255)
        w = max(1, int(n * 0.025))
        d.ellipse([0.19 * n, 0.19 * n, 0.81 * n, 0.81 * n], outline=255, width=w)
    elif kind == "sun":
        disc(0.5, 0.5, 0.15)
        for i in range(12):
            a = i * np.pi / 6
            tip = (0.5 + 0.40 * np.cos(a), 0.5 + 0.40 * np.sin(a))
            l = (0.5 + 0.19 * np.cos(a - 0.13), 0.5 + 0.19 * np.sin(a - 0.13))
            r = (0.5 + 0.19 * np.cos(a + 0.13), 0.5 + 0.19 * np.sin(a + 0.13))
            d.polygon(pts([l, tip, r]), fill=255)
    elif kind == "flame":
        t = np.linspace(0, 2 * np.pi, 90)
        xs = 0.5 + 0.22 * np.sin(t) * np.abs(np.sin(t / 2))
        ys = 0.52 - 0.32 * np.cos(t)
        d.polygon(pts(zip(xs, ys)), fill=255)
        inner = zip(0.5 + 0.10 * np.sin(t) * np.abs(np.sin(t / 2)), 0.64 - 0.15 * np.cos(t))
        d.polygon(pts(inner), fill=110)
    elif kind == "moon":
        disc(0.48, 0.52, 0.32)
        disc(0.62, 0.42, 0.27, fill=0)
    elif kind == "paw":
        disc(0.5, 0.63, 0.17, 0.14)
        for cx, cy in ((0.28, 0.43), (0.41, 0.30), (0.59, 0.30), (0.72, 0.43)):
            disc(cx, cy, 0.075, 0.09)
    elif kind == "crown":
        d.polygon(pts([(0.20, 0.70), (0.20, 0.36), (0.35, 0.52), (0.5, 0.26), (0.65, 0.52),
                       (0.80, 0.36), (0.80, 0.70)]), fill=255)
        d.rectangle([0.20 * n, 0.73 * n, 0.80 * n, 0.79 * n], fill=255)
        for cx, cy in ((0.20, 0.34), (0.5, 0.24), (0.80, 0.34)):
            disc(cx, cy, 0.045)
    elif kind == "shout":
        # Sound spreading from a horn's mouth.
        d.polygon(pts([(0.16, 0.44), (0.32, 0.34), (0.32, 0.66), (0.16, 0.56)]), fill=255)
        w = max(1, int(n * 0.055))
        for r in (0.16, 0.28, 0.40):
            d.arc([(0.30 - r) * n, (0.5 - r) * n, (0.30 + r) * n, (0.5 + r) * n],
                  -48, 48, fill=255, width=w)
    elif kind == "sword":
        d.polygon(pts([(0.5, 0.14), (0.565, 0.25), (0.565, 0.62), (0.435, 0.62),
                       (0.435, 0.25)]), fill=255)
        d.rectangle([0.31 * n, 0.62 * n, 0.69 * n, 0.68 * n], fill=255)
        d.rectangle([0.47 * n, 0.68 * n, 0.53 * n, 0.80 * n], fill=255)
        disc(0.5, 0.84, 0.045)
    elif kind == "question":
        f = rp.get_font(n * 0.62, bold=True)
        d.text((n / 2, n * 0.54), "?", font=f, fill=255, anchor="mm")
    elif kind == "book":
        # An open book, its pages tilted toward the spine, a few lines on each.
        d.polygon(pts([(0.12, 0.30), (0.47, 0.37), (0.47, 0.78), (0.12, 0.71)]), fill=255)
        d.polygon(pts([(0.88, 0.30), (0.53, 0.37), (0.53, 0.78), (0.88, 0.71)]), fill=255)
        w = max(1, int(n * 0.025))
        for y in (0.46, 0.55, 0.64):
            d.line(pts([(0.19, y - 0.005), (0.41, y + 0.025)]), fill=0, width=w)
            d.line(pts([(0.59, y + 0.025), (0.81, y - 0.005)]), fill=0, width=w)
    elif kind == "feather":
        # A feather laid on the diagonal, its quill cut out of it.
        t = np.linspace(0, 1, 40)
        ax, ay = 0.20 + 0.62 * t, 0.82 - 0.64 * t
        nx, ny = 0.717, 0.697
        half = 0.145 * np.sin(np.pi * t) ** 0.8
        top = list(zip(ax + nx * half, ay + ny * half))
        low = list(zip(ax - nx * half, ay - ny * half))
        d.polygon(pts(top + low[::-1]), fill=255)
        d.line(pts([(0.12, 0.90), (0.76, 0.24)]), fill=0, width=max(1, int(n * 0.03)))
        d.line(pts([(0.12, 0.90), (0.30, 0.72)]), fill=255, width=max(1, int(n * 0.03)))
    elif kind == "cross":
        d.rectangle([0.41 * n, 0.16 * n, 0.59 * n, 0.84 * n], fill=255)
        d.rectangle([0.16 * n, 0.41 * n, 0.84 * n, 0.59 * n], fill=255)
        for cx, cy in ((0.5, 0.16), (0.5, 0.84), (0.16, 0.5), (0.84, 0.5)):
            disc(cx, cy, 0.05)
    elif kind == "snowflake":
        w = max(1, int(n * 0.05))
        for i in range(6):
            a = i * np.pi / 3
            ux, uy = np.cos(a), np.sin(a)
            d.line(pts([(0.5, 0.5), (0.5 + 0.38 * ux, 0.5 + 0.38 * uy)]), fill=255, width=w)
            for dist, size in ((0.22, 0.12), (0.31, 0.08)):
                for side in (-1, 1):
                    b = a + side * np.pi / 4
                    px, py = 0.5 + dist * ux, 0.5 + dist * uy
                    d.line(pts([(px, py), (px + size * np.cos(b), py + size * np.sin(b))]),
                           fill=255, width=w)
        disc(0.5, 0.5, 0.06)
    elif kind == "flask":
        # A round flask with its cork and the line the liquid stands at, and a
        # drop to one side.
        d.rectangle([0.43 * n, 0.20 * n, 0.57 * n, 0.44 * n], fill=255)
        d.rectangle([0.39 * n, 0.15 * n, 0.61 * n, 0.22 * n], fill=255)
        disc(0.5, 0.63, 0.25)
        d.line(pts([(0.27, 0.60), (0.73, 0.60)]), fill=0, width=max(1, int(n * 0.03)))
        disc(0.84, 0.30, 0.04, 0.055)
    elif kind == "map":
        d.polygon(pts([(0.12, 0.25), (0.37, 0.20), (0.63, 0.27), (0.88, 0.21), (0.88, 0.75),
                       (0.63, 0.81), (0.37, 0.74), (0.12, 0.80)]), fill=255)
        w = max(1, int(n * 0.025))
        d.line(pts([(0.37, 0.20), (0.37, 0.74)]), fill=0, width=w)
        d.line(pts([(0.63, 0.27), (0.63, 0.81)]), fill=0, width=w)
    elif kind == "mask":
        disc(0.5, 0.5, 0.34, 0.27)
        disc(0.37, 0.46, 0.085, 0.045, fill=0)
        disc(0.63, 0.46, 0.085, 0.045, fill=0)
        d.line(pts([(0.40, 0.64), (0.5, 0.67), (0.60, 0.64)]), fill=0, width=max(1, int(n * 0.03)))
    elif kind == "clock":
        w = max(1, int(n * 0.06))
        d.ellipse([0.16 * n, 0.16 * n, 0.84 * n, 0.84 * n], outline=255, width=w)
        d.line(pts([(0.5, 0.5), (0.5, 0.27)]), fill=255, width=w)
        d.line(pts([(0.5, 0.5), (0.65, 0.58)]), fill=255, width=w)
        disc(0.5, 0.5, 0.05)
    elif kind == "note":
        d.rectangle([0.22 * n, 0.14 * n, 0.78 * n, 0.86 * n], fill=255)
        for y in (0.30, 0.42, 0.54, 0.66):
            d.line(pts([(0.30, y), (0.70, y)]), fill=0, width=max(1, int(n * 0.03)))
    elif kind == "eye":
        xs = np.linspace(0.10, 0.90, 30)
        lid = 0.24 * (1 - ((xs - 0.5) / 0.4) ** 2)
        d.polygon(pts(list(zip(xs, 0.5 - lid)) + list(zip(xs[::-1], 0.5 + lid[::-1]))), fill=255)
        disc(0.5, 0.5, 0.14, fill=0)
        disc(0.5, 0.5, 0.065)
    elif kind == "head":
        disc(0.5, 0.36, 0.17)
        d.ellipse([0.20 * n, 0.60 * n, 0.80 * n, 1.08 * n], fill=255)
    elif kind == "spyglass":
        w = max(1, int(n * 0.07))
        d.ellipse([0.18 * n, 0.18 * n, 0.62 * n, 0.62 * n], outline=255, width=w)
        d.line(pts([(0.58, 0.58), (0.82, 0.82)]), fill=255, width=int(w * 1.4))
    elif kind == "ankh":
        # A looped cross: life given back.
        w = max(1, int(n * 0.085))
        d.ellipse([0.37 * n, 0.12 * n, 0.63 * n, 0.44 * n], outline=255, width=w)
        d.rectangle([0.455 * n, 0.42 * n, 0.545 * n, 0.86 * n], fill=255)
        d.rectangle([0.25 * n, 0.47 * n, 0.75 * n, 0.56 * n], fill=255)
    elif kind == "drop":
        # A drop of water, a glint cut out of it.
        d.polygon(pts([(0.5, 0.12), (0.71, 0.52), (0.29, 0.52)]), fill=255)
        disc(0.5, 0.60, 0.225)
        d.arc([0.36 * n, 0.46 * n, 0.64 * n, 0.74 * n], 100, 170, fill=0, width=max(1, int(n * 0.035)))
    elif kind == "leaf":
        # A leaf on the diagonal, its midrib cut out of it: a herb for a cure.
        t = np.linspace(0, 1, 40)
        ax, ay = 0.22 + 0.58 * t, 0.80 - 0.60 * t
        nx, ny = 0.72, 0.69
        half = 0.20 * np.sin(np.pi * t) ** 0.7 * (1 - 0.35 * t)
        top = list(zip(ax + nx * half, ay + ny * half))
        low = list(zip(ax - nx * half, ay - ny * half))
        d.polygon(pts(top + low[::-1]), fill=255)
        d.line(pts([(0.14, 0.88), (0.74, 0.26)]), fill=0, width=max(1, int(n * 0.03)))
        d.line(pts([(0.14, 0.88), (0.26, 0.76)]), fill=255, width=max(1, int(n * 0.035)))
    elif kind == "gift":
        # A box tied with a ribbon and a bow.
        d.rectangle([0.20 * n, 0.44 * n, 0.80 * n, 0.84 * n], fill=255)
        d.rectangle([0.16 * n, 0.34 * n, 0.84 * n, 0.44 * n], fill=255)
        w = max(1, int(n * 0.035))
        d.line(pts([(0.5, 0.34), (0.5, 0.84)]), fill=0, width=w)
        d.line(pts([(0.16, 0.445), (0.84, 0.445)]), fill=0, width=w)
        disc(0.41, 0.25, 0.085, 0.07)
        disc(0.59, 0.25, 0.085, 0.07)
    elif kind == "letter":
        # A sealed envelope.
        d.rectangle([0.14 * n, 0.28 * n, 0.86 * n, 0.74 * n], fill=255)
        w = max(1, int(n * 0.03))
        d.line(pts([(0.14, 0.28), (0.5, 0.56), (0.86, 0.28)]), fill=0, width=w)
        disc(0.5, 0.56, 0.05, fill=0)
    elif kind == "heart":
        disc(0.38, 0.38, 0.17)
        disc(0.62, 0.38, 0.17)
        d.polygon(pts([(0.225, 0.45), (0.775, 0.45), (0.5, 0.82)]), fill=255)
    return m


# Each icon file id the states hand back, and its emblem. The options window
# names the icons it takes from the client by file, and those are here too.
EMBLEMS = {
    135932: "arcane",    # Arcane Intellect
    135987: "sun",       # Power Word: Fortitude
    135898: "flame",     # Divine Spirit
    136121: "moon",      # Shadow Protection
    136078: "paw",       # Mark of the Wild
    135995: "crown",     # Blessing of Kings
    132333: "shout",     # Battle Shout
    135906: "sword",     # Blessing of Might
    134400: "question",  # the client's unknown-spell icon
    135970: "book",      # Blessing of Wisdom
    135969: "feather",   # Blessing of Salvation
    135944: "cross",     # Blessing of Light
    135843: "snowflake",  # Frost Armor
    132273: "flask",     # a rogue's poison
    135955: "ankh",      # Resurrection
    136067: "leaf",      # Cure Poison
    132794: "drop",      # Conjure Water
    134141: "gift",      # a gift
    134327: "note",      # You Only Had to Ask
    135946: "flame",     # All Walks of Life
    133471: "letter",    # Thank You, Everyone
    135453: "heart",     # Old Acquaintance
    135908: "crown",     # A Hundred Thank-Yous
    135949: "leaf",      # A Clean Bill of Health
    134376: "clock",     # Quick to Thank
    135941: "sun",       # Nobody Left Out
    133743: "book",      # A Week Without a Debt
    "INV_Misc_Map_01": "map",                # Start here
    "Ability_Vanish": "mask",                # Who to skip
    "INV_Misc_PocketWatch_01": "clock",      # When to offer
    "INV_Misc_Note_01": "note",              # What I say
    "Spell_Holy_MindVision": "eye",          # Look
    "INV_Misc_Head_Human_01": "head",        # Profiles
    "INV_Misc_Spyglass_03": "spyglass",      # Diagnostics
    "UI-Searchbox-Icon": "spyglass",         # the sidebar's search box
}

# The colours each spell's tile is drawn in, dark and light, where the
# renderers have none for the icon; the window's pages share one tile colour.
TILES = {
    135970: ((0.08, 0.14, 0.42), (0.55, 0.82, 1.00)),
    135995: ((0.30, 0.10, 0.36), (1.00, 0.84, 0.38)),
    135906: ((0.36, 0.08, 0.06), (1.00, 0.58, 0.36)),
    135969: ((0.16, 0.18, 0.36), (1.00, 0.98, 0.84)),
    135944: ((0.34, 0.24, 0.05), (1.00, 0.95, 0.60)),
    135987: ((0.30, 0.20, 0.05), (1.00, 0.90, 0.55)),
    135843: ((0.04, 0.16, 0.36), (0.72, 0.96, 1.00)),
    132273: ((0.04, 0.20, 0.07), (0.62, 1.00, 0.42)),
    135955: ((0.30, 0.26, 0.10), (1.00, 0.95, 0.60)),
    136067: ((0.05, 0.22, 0.10), (0.66, 1.00, 0.52)),
    132794: ((0.06, 0.16, 0.36), (0.62, 0.86, 1.00)),
}
PAGE_TILE = ((0.16, 0.15, 0.24), (0.84, 0.76, 0.62))
for _file, _tile in TILES.items():
    rp.SPELL_ICONS.setdefault(_file, (str(_file),) + _tile)


def emblem_tile(file, w, h):
    """render_prompt.icon_tile's replacement: the same tile, the same colours,
    a painted emblem where the initials were."""
    _, dark, light = rp.SPELL_ICONS.get(file, (None, (0.25, 0.25, 0.25), (0.8, 0.8, 0.8)))
    kind = EMBLEMS.get(file)
    n = max(8, max(w, h) * 4)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    dist = np.sqrt((xx - 0.5) ** 2 + (yy - 0.46) ** 2)
    t = np.clip(1 - dist * 1.9, 0, 1)[..., None] ** 1.3
    dark, light = np.array(dark, np.float32), np.array(light, np.float32)
    rgb = dark * (1 - t) + (light * 0.55 + dark * 0.45) * t
    if kind:
        mask = _emblem(kind, n)
        glow = np.asarray(mask.filter(ImageFilter.GaussianBlur(n * 0.06)), np.float32)[..., None]
        core = np.asarray(mask, np.float32)[..., None] / 255
        rgb = rgb + (glow / 255) * light * 0.9
        rgb = rgb * (1 - core) + (light * 0.35 + 0.65) * core
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    img = img.resize((max(1, w), max(1, h)), Image.LANCZOS)
    return np.asarray(img).astype(np.float32) / 255


# Each icon the pictures draw, by the file id a state hands back or the name
# the options window asks for, and its file in tools/icons.
ICON_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons")
ICON_FILES = {
    135932: "spell_holy_magicalsentry",       # Arcane Intellect
    135987: "spell_holy_wordfortitude",       # Power Word: Fortitude
    135898: "spell_holy_divinespirit",        # Divine Spirit
    136121: "spell_shadow_antishadow",        # Shadow Protection
    136078: "spell_nature_regeneration",      # Mark of the Wild
    135995: "spell_magic_magearmor",          # Blessing of Kings
    132333: "ability_warrior_battleshout",    # Battle Shout
    135906: "spell_holy_fistofjustice",       # Blessing of Might
    134400: "inv_misc_questionmark",          # the client's unknown-spell icon
    135970: "spell_holy_sealofwisdom",        # Blessing of Wisdom
    135969: "spell_holy_sealofvengeance",     # Blessing of Salvation
    135944: "spell_holy_prayerofmendingtga",  # Blessing of Light
    135843: "spell_frost_frostarmor02",       # Frost Armor
    132273: "ability_poisons",                # a rogue's poison
}
# The prompt cuts an icon's baked border off (SetTexCoord 0.08 to 0.92).
ICON_CROP = 0.08


def icon_file(file):
    name = ICON_FILES.get(file) if not isinstance(file, str) else file.lower()
    path = name and os.path.join(ICON_DIR, name + ".jpg")
    return path if path and os.path.exists(path) else None


def game_tile(file, w, h):
    """The game's own icon where tools/icons keeps it, cut as the prompt cuts
    it; the painted emblem where it does not."""
    path = icon_file(file)
    if not path:
        return emblem_tile(file, w, h)
    img = Image.open(path).convert("RGB")
    iw, ih = img.size
    img = img.crop((ICON_CROP * iw, ICON_CROP * ih, (1 - ICON_CROP) * iw, (1 - ICON_CROP) * ih))
    img = img.resize((max(1, w), max(1, h)), Image.LANCZOS)
    return np.asarray(img).astype(np.float32) / 255


rp.icon_tile = game_tile

# The options window takes its page icons from the client's own files, and
# draws them as tiles in a colour made from the file's name. Here they are the
# window's pages' emblems in one colour, so the sidebar reads as a set; the
# search box's magnifier too, which is a file of its own.
_icon_colours = ro.icon_colours
_standin = ro.standin


def _page_colours(name):
    return PAGE_TILE if name in EMBLEMS else _icon_colours(name)


def _page_art(file, w, h):
    base = file.replace("/", "\\").rsplit("\\", 1)[-1]
    if "searchbox" in base.lower():
        return ro.icon_art("UI-Searchbox-Icon", w, h)
    return _standin(file, w, h)


ro.icon_colours = _page_colours
ro.standin = _page_art


# ---------------------------------------------------------------- the world

def ridge(w, base, amp, seed, octaves=5, rough=0.55):
    """A skyline across the picture, as fractions of its height from the top."""
    rng = np.random.default_rng(seed)
    x = np.linspace(0, 1, w)
    h = np.zeros(w)
    scale = 1.0
    for o in range(octaves):
        n = 3 * 2 ** o + 1
        pts = rng.uniform(-1, 1, n)
        h += np.interp(x, np.linspace(0, 1, n), pts) * scale
        scale *= rough
    return base - amp * h / 1.6


def world(w, h, seed=11, sun=(0.72, 0.50)):
    """A dusk over hills, painted: a sky warming to the horizon, a low sun, four
    ranges of hills fading into the haze, pines on the near ridge and a few
    fireflies, softly out of focus the way the world is behind a UI you are
    reading. Dark enough at the top and bottom for a dark panel to sit on, and
    in the same family of colours for every picture so they read as a set."""
    rng = np.random.default_rng(seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    stops = [(0.00, (0.05, 0.07, 0.15)), (0.28, (0.13, 0.15, 0.30)),
             (0.44, (0.40, 0.30, 0.42)), (0.54, (0.86, 0.55, 0.38)),
             (0.62, (0.98, 0.76, 0.48))]
    pos = [s[0] for s in stops]
    sky = np.stack([np.interp(y[:, 0], pos, [s[1][c] for s in stops]) for c in range(3)],
                   axis=-1)[:, None, :].repeat(w, axis=1).astype(np.float32)
    aspect = w / h
    d2 = ((x - sun[0]) * aspect) ** 2 + (y - sun[1]) ** 2
    sky += np.exp(-d2 / 0.004)[..., None] * np.array([1.0, 0.85, 0.60], np.float32) * 0.9
    sky += np.exp(-d2 / 0.08)[..., None] * np.array([0.55, 0.30, 0.15], np.float32) * 0.45
    img = sky

    ranges = [
        # base, amplitude, colour, haze
        (0.585, 0.050, (0.47, 0.36, 0.48), 0.55),
        (0.655, 0.060, (0.28, 0.23, 0.33), 0.35),
        (0.735, 0.055, (0.14, 0.14, 0.20), 0.18),
        (0.850, 0.040, (0.05, 0.07, 0.09), 0.05),
    ]
    sun_row = np.exp(-((x - sun[0]) * aspect) ** 2 / 0.35)[0]
    for i, (base, amp, colour, haze) in enumerate(ranges):
        top = ridge(w, base, amp, seed + 17 * i)
        layer = np.zeros((h, w), np.float32)
        rows = np.arange(h, dtype=np.float32)[:, None] / h
        layer[:] = np.clip((rows - top[None, :]) * h / 1.5, 0, 1)
        if i == 2:
            # Pines along the near-middle ridge, which is what makes it a
            # place rather than a gradient.
            trees = Image.new("L", (w, h), 0)
            d = ImageDraw.Draw(trees)
            n = int(w / 26)
            for _ in range(n):
                tx = rng.uniform(0, w)
                ty = np.interp(tx, np.arange(w), top) * h + 2
                th = rng.uniform(0.018, 0.05) * h
                tw = th * rng.uniform(0.28, 0.36)
                d.polygon([(tx, ty - th), (tx - tw, ty + 2), (tx + tw, ty + 2)], fill=255)
            layer = np.maximum(layer, np.asarray(trees, np.float32) / 255)
        c = np.array(colour, np.float32)
        # Lit from the sun's side along its top edge, and darker further down.
        depth = np.clip((y - top[None, :].astype(np.float32)) * 4, 0, 1)
        shade = c * (1 - 0.35 * depth[..., None])
        rim = (np.clip(1 - (y - top[None, :]) * h / (0.01 * h), 0, 1) * sun_row[None, :]
               * (1 - i / 4))[..., None] * np.array([0.35, 0.20, 0.10], np.float32)
        shade = shade + rim * (layer[..., None] > 0)
        img = img * (1 - layer[..., None]) + shade * layer[..., None]
        # Haze in front of the further ranges, strongest near the horizon.
        mist = np.exp(-((y - base) / 0.03) ** 2) * haze * 0.35
        img = img + (mist[..., None] * np.array([0.90, 0.62, 0.45], np.float32)) * (1 - i / 4)

    im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    im = im.filter(ImageFilter.GaussianBlur(w / 900))
    img = np.asarray(im).astype(np.float32) / 255

    # Fireflies over the dark foreground, blurred into points of light.
    flies = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(flies)
    for _ in range(26):
        fx, fy = rng.uniform(0, w), rng.uniform(0.74, 0.98) * h
        r = rng.uniform(0.0015, 0.004) * w
        d.ellipse((fx - r, fy - r, fx + r, fy + r), fill=int(rng.uniform(90, 220)))
    flies = np.asarray(flies.filter(ImageFilter.GaussianBlur(w / 700)), np.float32) / 255
    img = img + flies[..., None] * np.array([1.0, 0.85, 0.45], np.float32) * 0.8

    # A vignette, so the corners fall away and the eye stays on the middle.
    v = ((x - 0.5) * 1.1) ** 2 + ((y - 0.5) * 1.3) ** 2
    img = img * (1 - np.clip(v, 0, 1)[..., None] * 0.55)
    return img.astype(np.float32)


class Board:
    """One listing picture: the world, the UI laid over it, then captions."""

    # The world behind a board is the same for the same size, seed and sun:
    # an animated picture has twenty boards of one world.
    _worlds = {}

    def __init__(self, height, seed=11, sun=(0.72, 0.50), width=None):
        self.w, self.h = int(width or WIDTH), int(height)
        key = (self.w, self.h, seed, sun)
        if key not in Board._worlds:
            Board._worlds.clear()
            Board._worlds[key] = world(self.w * SS, self.h * SS, seed, sun)
        self.rgb = Board._worlds[key].copy()
        self.texts = []

    def place(self, layer, x, y):
        """`layer` with its top-left at x, y in output pixels."""
        X, Y = int(round(x * SS)), int(round(y * SS))
        h, w = layer.add.shape[:2]
        x0, y0 = max(0, X), max(0, Y)
        x1, y1 = min(self.rgb.shape[1], X + w), min(self.rgb.shape[0], Y + h)
        if x0 >= x1 or y0 >= y1:
            return
        dst = self.rgb[y0:y1, x0:x1]
        add = layer.add[y0 - Y:y1 - Y, x0 - X:x1 - X]
        through = layer.through[y0 - Y:y1 - Y, x0 - X:x1 - X]
        dst[:] = add + through * dst

    def centre(self, layer, cx, cy):
        w, h = layer.size
        self.place(layer, cx - w / 2, cy - h / 2)

    def shade(self, x0, y0, x1, y1, strength=0.45, cap=0.26):
        """Darken a soft-edged band so a caption reads over the bright sky.

        An even darkening was not enough where the horizon's glow crosses the
        band: a caption over it measured 3.4:1 against 12:1 for the rest. So
        on top of it, nothing inside the band is left brighter than `cap` in
        any channel, which pulls the glow down to the sky's level and leaves
        the already-dark sky as it was."""
        mask = Image.new("L", (self.w * SS, self.h * SS), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [x0 * SS, y0 * SS, x1 * SS, y1 * SS], radius=18 * SS, fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(22 * SS))
        m = np.asarray(mask, np.float32)[..., None] / 255
        self.rgb *= 1 - m * strength
        peak = self.rgb.max(axis=2, keepdims=True)
        limit = np.minimum(1, cap / np.maximum(peak, 1e-6))
        self.rgb *= 1 - m * (1 - limit)

    def text(self, xy, text, size, bold=False, fill=(240, 236, 228), anchor="la"):
        self.texts.append((xy, text, size, bold, fill, anchor))

    def image(self):
        im = Image.fromarray((np.clip(self.rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
        im = im.resize((self.w, self.h), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        for (x, y), text, size, bold, fill, anchor in self.texts:
            f = caption_face(text, size, bold)
            # A soft shadow under every caption, so none depends on the sky
            # behind it being dark.
            d.text((x + 1, y + 2), text, font=f, fill=(0, 0, 0), anchor=anchor)
            d.text((x, y), text, font=f, fill=fill, anchor=anchor)
        return im


def is_cjk(text):
    return any(0x2E80 <= ord(c) <= 0x9FFF or 0xAC00 <= ord(c) <= 0xD7AF for c in text)


def caption_face(text, size, bold=False):
    if is_cjk(text):
        for path in (CJK_BOLD if bold else CJK_REGULAR):
            if os.path.exists(path):
                return ImageFont.truetype(path, size)
    return fonts.face("bold" if bold else "regular", size)


def caption_path(text, bold=False):
    """The file caption_face would open for `text`, for the glyph check."""
    if is_cjk(text):
        for path in (CJK_BOLD if bold else CJK_REGULAR):
            if os.path.exists(path):
                return path
        return None
    for path in fonts.CANDIDATES["bold" if bold else "regular"]:
        if os.path.exists(path):
            return path
    return None


def check_captions(board, name):
    for _, text, _, bold, _, _ in board.texts:
        gone = missing_glyphs(caption_path(text, bold), text)
        if gone:
            problem("%s: the caption %r cannot be drawn: %s" % (name, text, "".join(gone)))


class Film:
    """An animated picture: boards of one size, and how long each is shown,
    in milliseconds. Written as a GIF that loops."""

    def __init__(self, boards, durations):
        self.boards, self.durations = boards, durations
        self.texts = [t for b in boards[:1] for t in b.texts]

    def save(self, path):
        frames = [b.image() for b in self.boards]
        # One palette for every frame, taken from the first and the brightest
        # moments together: a palette a frame would flicker between the
        # frames' own.
        strip = Image.new("RGB", (frames[0].width, frames[0].height * len(frames)))
        for i, f in enumerate(frames):
            strip.paste(f, (0, i * f.height))
        palette = strip.quantize(255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        frames = [f.quantize(palette=palette, dither=Image.Dither.FLOYDSTEINBERG) for f in frames]
        frames[0].save(path, save_all=True, append_images=frames[1:], duration=self.durations, loop=0,
                       optimize=False, disposal=1)
        return frames[0]


def heading(board, title, sub):
    board.shade(20, 12, 20 + 760, 112, 0.35)
    board.text((56, 44), title, 34, bold=True)
    board.text((58, 90), sub, 19, fill=(214, 206, 214))


# ---------------------------------------------------------------- pictures

# Each reason's state, the person it puts on top, and the caption beside it --
# in the order the addon ranks them, which is the order the captions give.
REASONS = [
    ("shot-target", "Bram Cinderfell", "target", "Your target",
     "Whoever you have selected, if they are missing your buff."),
    ("shot-owed", "Mort Defrette", "owed", "Buffed you",
     "Somebody who buffed you first: a favour to return."),
    ("shot-asked", "Maribel Quickwater", "asked", "Asked for it",
     "Somebody who asked for your buff in chat, if you turn it on."),
    ("shot-group", "Oskar Fenwick", "group", "In your group",
     "A party or raid member who is missing it."),
    ("shot-nearby", "Sable Harrow", "nearby", "Passing by",
     "A stranger close enough to buff, missing yours."),
]
# More than buffs: the state, who it puts on top and why, what the entry has
# to be (ShotKind), the words the prompt has to carry, and the caption.
MORE = [
    ("shot-res", "Oskar Fenwick", "group", "res", ["Oskar Fenwick", "dead"], "A resurrection",
     "Out of a fight, a dead member of your group comes first of all."),
    ("shot-cure", "Bram Cinderfell", "group", "cure", ["Bram Cinderfell", "Poisoned"], "A cure",
     "A poison, disease, curse or harmful spell your class can remove."),
    ("shot-water", "Maribel Quickwater", "asked", "courtesy", ["Maribel Quickwater", "asked for water"],
     "Water, food, a portal",
     "A mage's or a warlock's courtesies, for whoever asks in chat."),
    ("shot-ask", "Sable Harrow", "ask", "ask", ["Sable Harrow", "ask for Power Word: Fortitude"],
     "Asking for a buff",
     "One polite whisper to somebody who could give you theirs."),
]

# An animated picture's frames: the favour waiting, held, then the landing at
# these moments, the last held.
FILM_TIMES = tuple(round(0.04 * i, 2) for i in range(21))
FILM_WAIT, FILM_HOLD = 900, 1100

# The landing: the favour returned, the cast confirmed, at the frame where it
# reads best (the rings off the icon spread into two, the wave of light
# started across the panel, the words fully drawn). Earlier the rings are
# tight and the words still fading in; later the rings have thinned out and the
# wave is off the panel. It is the state's own time, so this is where
# the state is built.
LANDED_AT = 0.20
LANDED_WORDS = ["buffed Mort Defrette", "the game confirmed it"]

# The hero, the first picture anybody browsing sees, is the moment the addon
# is for, told in three steps down the page: somebody buffed you and is on the
# prompt (the arrival, drawn once it has settled), one click or one key, and
# your buff landing on them. A picture of the landing alone showed what
# happens after the press and never the press. Each step is the title and the
# line beside it; the first and last are held to the words the prompt has to
# be saying, and must not say, like the film strip's rows.
HERO_BEFORE = ("shot-moment-arrival", 0.60)
HERO_KEY = "F"
HERO_STEPS = [
    ("Somebody buffed you", "Manners saw who, and puts them on the prompt.",
     ["Mort Defrette", "buffed you"], ["buffed Mort", "could not buff"]),
    ("Click it, or press your key", "One press casts it and hands your target back.",
     None, None),
    ("They have yours back", "The game confirms it. You are even.",
     LANDED_WORDS, ["buffed you", "could not buff"]),
]

# The film strip: one favour, three moments, four frames of each. A row is the
# state, the title and caption it carries, and the two lines the prompt has to
# be saying -- and the words it must not, which would make the row's title
# untrue. The frames are the renderer's, taken at these times (--at).
MOMENT_TIMES = (0.05, 0.15, 0.30, 0.60)
MOMENTS = [
    ("shot-moment-arrival", "They buffed you",
     "Light runs along the edges, the icon's glow wakes.",
     ["Mort Defrette", "buffed you"], ["buffed Mort", "could not buff"]),
    ("shot-landed", "Your buff lands",
     "Rings off the icon, a wave across the panel.",
     LANDED_WORDS, ["buffed you", "could not buff"]),
    ("shot-moment-refused", "The game refused it",
     "The panel says why, in a few words.",
     ["could not buff Mort Defrette", "Out of range."], ["buffed Mort", "confirmed"]),
]

# Who the translated pictures' list rows name, as PROMPT_STATES' shot-list puts
# them there.
LIST_ROWS = ["Mira Holt", "Tam Rook", "Rowan Lark"]

# The looks the Look tab offers, each with the name and the few words its
# card gives it: Glass, the default, first and on its own at the top of the
# board, then the others, two to a row.
LOOKS = [
    ("glass", "Glass", "dark glass in gilt rails, a gryphon at each end"),
    ("framed", "Framed", "a riveted steel frame round dark glass"),
    ("toast", "Toast", "warm banner, gilded medallion"),
    ("arcane", "Arcane", "smoked glass, a rim lit by the reason"),
    ("minimal", "Minimal", "a thin rim, a soft pane, one fine line"),
    ("ghost", "Ghost", "a pane of smoked glass, a thin rim"),
    ("hairline", "Hairline", "a framed icon and one fine line"),
    ("pill", "Pill", "a rounded pane, a pale rim"),
    ("slate", "Slate", "a dark pane in a steel edge"),
    ("outline", "Outline", "a clean dark bar in a black outline"),
    ("luxe", "Luxe", "slim dark card, a spine in the reason colour"),
    ("ribbon", "Ribbon", "a crimson ribbon and a gold medallion"),
    ("letter", "Letter", "parchment and a red wax seal"),
    ("warchief", "Warchief", "black iron and tusks, the Horde's crest"),
    ("gearworks", "Gearworks", "riveted brass, a pressure gauge and cogs"),
    ("frost", "Frost Mage", "glacial ice, a frozen ring and icicles"),
    ("firemage", "Fire Mage", "bronze and embers, a molten gem"),
    ("archmage", "Arcane Mage", "a violet crystal, six arcane charges"),
    ("fel", "Warlock", "felsteel and fel fire, a summoning circle"),
    ("wild", "Druid", "living wood, a wreath and a moonwell"),
    ("lightbringer", "Paladin", "gold and enamel, a sun of the Light"),
    ("stormcaller", "Shaman", "a totem, stone and the four elements"),
    ("ebon", "Death Knight", "a runeblade of saronite, a skull"),
    ("leather", "Hunter", "tooled hide, a brass ring and feathers"),
    ("forge", "Warrior", "forged iron, a riveted band"),
    ("priest", "Priest", "ivory and gold, a halo round the icon"),
    ("rogue", "Rogue", "black leather and brass, a poisoned blade"),
    ("monk", "Monk", "red lacquer and jade, an endless knot"),
    ("demonhunter", "Demon Hunter", "dark leather and fel steel"),
    ("evoker", "Evoker", "scaled bronze, a dragon round the icon"),
]


# The list picture: who the addon puts on the panel and in the list, in order,
# the reason each is there and the buff each would get. A paladin whose buff
# order has Wisdom first gives a caster Wisdom and a fighter Kings, so the
# icons beside the names are not all one. The cursor is on the second name.
CLICK_LIST = [
    ("Bram Cinderfell", "target", "kings"),
    ("Mort Defrette", "owed", "wisdom"),
    ("Maribel Quickwater", "asked", "kings"),
    ("Oskar Fenwick", "group", "wisdom"),
    ("Sable Harrow", "nearby", "kings"),
]
CLICK_ROW = 2

# The pictures of your own buffs: the state, the word under it, the line
# under that, and a word the prompt's second line has to carry.
SELF_SHOTS = [
    ("shot-self-armor", "Armor", "A mage's armor, once you have learned it.", "Frost Armor"),
    ("shot-self-poison", "Poison", "From your bags, for one weapon at a time.", "Instant Poison"),
    ("shot-self-intellect", "Arcane Intellect", "The buff you give everybody, on you.",
     "Arcane Intellect"),
]

# The buff order the options picture shows, which the window's own Buff order
# list has to stand in: Wisdom moved up one place.
ORDER_KEYS = ["wisdom", "kings", "might"]

# The tooltip picture: the two states, what each tooltip has to say and what
# it must not, and the title and line under each. Short is the default and
# says why and no more; Shift held opens the full one, which says what the
# press and the clicks do.
TIPS = [
    ("shot-tip-short", "Short, the default",
     "The name and the spell, why they are offered, and a hint.",
     ["Mort Defrette", "Buffed you -- return the favour.", "Hold Shift for more"],
     ["Click to cast", "Right-click"]),
    ("shot-tip-full", "Hold Shift for the full one",
     "What the press will do, and what each click does.",
     ["Manners", "Mort Defrette", "Buffed you -- return the favour.", "Click to cast",
      "Right-click to skip", "Shift-right-click"],
     ["Hold Shift for more"]),
]
# The setting's four choices, by key, in the order the options list them, and
# the two places: the caption names them from the options model, so it can
# never list a choice the window does not offer.
TIP_KEYS = ["short", "full", "shift", "off"]
TIP_PLACES = ["beside", "game"]

# The keys picture: the prompt on a key, the Manners macro on a bar, and on a
# controller button. The bar's slots: the icon file (a real one from
# tools/icons, or None for an empty slot), the key printed on the slot, the
# macro's name, and how much of a cooldown is left. The Manners slot's icon
# is filled in from the prompt's own at build time: the spell a press would
# cast, which is what the slot shows in the game.
BAR_SLOTS = [
    ("spell_frost_frostarmor02", "1", None, 0),
    (None, "2", None, 0),
    ("MANNERS", "3", "Manners", 0.42),
    ("inv_misc_map_01", "4", None, 0),
    ("inv_misc_pocketwatch_01", "5", None, 0),
    (None, "6", None, 0),
]
KEY_COLUMNS = [
    ("A key of your own",
     ["Bind Buff the prompted player under",
      "Options > Keybindings > Manners."]),
    ("The same press on any action bar slot",
     ["Drop the Manners macro on any slot of any bar.",
      "The slot shows the spell a press would cast."]),
    ("Or a controller button",
     ["Bound like a key, with the game's own controller",
      "support; the prompt shows the button's picture."]),
]


def shot_extras(lua):
    """What a state left in the Lua globals besides its tree: the queue, the
    cursor and the tooltip."""
    return {"queue": rp.to_py(lua.globals().ShotQueue) or [],
            "hover": rp.to_py(lua.globals().ShotHover) or None,
            "tip": rp.to_py(lua.globals().ShotTip) or None}


def build_click(addon_dir, snaps):
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    key = "shot-click"
    snap, top = snap_of(R, lua, key)
    if not snap:
        return
    expect_top(key, top, CLICK_LIST[0][0], CLICK_LIST[0][1])
    got = shot_extras(lua)
    queue = [(q["name"], q["reason"], q["buff"]) for q in got["queue"]]
    if queue != CLICK_LIST:
        problem("%s: the addon offers %s, not %s" % (key, queue, CLICK_LIST))
    texts = shown_texts(snap, PromptTree)
    expect_names(key, texts, [name for name, _, _ in CLICK_LIST])
    check_glyphs(key, texts)
    hover, tip = got["hover"], got["tip"]
    if not hover or hover.get("row") != CLICK_ROW:
        problem("%s: the cursor is not on row %d" % (key, CLICK_ROW))
        return
    if not tip or tip.get("owner") != hover.get("id"):
        problem("%s: there is no tooltip over the name under the cursor" % key)
        return
    # The tooltip is the addon's, about the name the cursor is on, and says
    # what each click does: the caption claims no more than that.
    said = "\n".join(rp.plain_text(line.get("text") or line.get("left") or "")
                     for line in tip.get("lines", []))
    if CLICK_LIST[CLICK_ROW][0] not in said:
        problem("%s: the tooltip is not about %s" % (key, CLICK_LIST[CLICK_ROW][0]))
    if tip.get("anchor") != "ANCHOR_NONE":
        problem("%s: the tooltip is anchored %s; the picture sets it over the prompt, as "
                "Prompt/Button.lua PlaceTooltip does beside the prompt" % (key, tip.get("anchor")))
    for words in ("Click to cast", "Right-click to skip", "Shift-right-click to put them on your never-offer"):
        if words not in said:
            problem("%s: the tooltip no longer says %r, which the picture's captions rest on"
                    % (key, words))
    # The name lit: the row's wash is shown, which only its OnEnter does.
    tree = PromptTree(snap)
    wash = [r for r in tree.regions.values()
            if r["kind"] == "Texture" and r.get("parent") == hover.get("id")]
    if not wash or not all(c.get("shown", True) for c in tree.chain(wash[0])):
        problem("%s: the name under the cursor is not lit" % key)
    snap["shot"] = got
    snaps[key] = snap


def build_yourself(addon_dir, snaps):
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key, _, _, word in SELF_SHOTS:
        snap, top = snap_of(R, lua, key)
        if not snap:
            continue
        if not top or top.get("reason") != "self":
            problem("%s: the prompt is not on the player (%s)" % (key, top))
        texts = shown_texts(snap, PromptTree)
        expect_names(key, texts, ["You", word])
        check_glyphs(key, texts)
        snaps[key] = snap


def tip_said(tip):
    """Every word a recorded tooltip shows, one line to a row."""
    return "\n".join(rp.plain_text(line.get("text") or (line.get("left") or "") + "  " + (line.get("right") or ""))
                     for line in tip.get("lines", []))


def build_tips(addon_dir, snaps):
    """The prompt with its tooltip up, Short and Full, each held to what its
    caption says of it, and the setting's choices read from the options model
    for the caption that names them."""
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key, _, _, words, never in TIPS:
        snap, top = snap_of(R, lua, key)
        if not snap:
            continue
        expect_top(key, top, "Mort Defrette", "owed")
        texts = shown_texts(snap, PromptTree)
        expect_names(key, texts, ["Mort Defrette"])
        check_glyphs(key, texts)
        got = shot_extras(lua)
        hover, tip = got["hover"], got["tip"]
        if not hover or not tip or tip.get("owner") != hover.get("id"):
            problem("%s: the prompt has no tooltip up" % key)
            continue
        if tip.get("anchor") != "ANCHOR_NONE":
            problem("%s: the tooltip is anchored %s; the picture sets it over the prompt, as "
                    "Prompt/Button.lua PlaceTooltip does" % (key, tip.get("anchor")))
        said = tip_said(tip)
        for want in words:
            if want not in said:
                problem("%s: the tooltip no longer says %r, which the picture's caption rests on" % (key, want))
        for gone in never:
            if gone in said:
                problem("%s: the tooltip says %r, which is not this tooltip" % (key, gone))
        choices = rp.to_py(lua.globals().ShotTipChoices)
        if not isinstance(choices, dict):
            problem("%s: the options model has no Tooltip on the prompt control to name the choices from" % key)
            continue
        values, sorting = choices.get("values") or {}, choices.get("sorting") or []
        if list(sorting) != TIP_KEYS or sorted(values) != sorted(TIP_KEYS):
            problem("%s: the tooltip setting offers %s in the order %s, not %s" % (key, sorted(values), list(sorting), TIP_KEYS))
        places = choices.get("positions") or {}
        if sorted(places) != sorted(TIP_PLACES):
            problem("%s: the tooltip's places are %s, not %s" % (key, sorted(places), TIP_PLACES))
        # The caption's claim about the place: the option's own words.
        if "clear of the prompt and its list" not in str(choices.get("positionsDesc") or ""):
            problem("%s: the position's description no longer says the tooltip keeps clear of the prompt and its list" % key)
        snap["shot"] = {"tip": tip, "hover": hover,
                        "choices": [values[k] for k in TIP_KEYS if k in values],
                        "places": [places[k] for k in TIP_PLACES if k in places]}
        snaps[key] = snap


def atlas_lines(snap):
    """The shown lines of a snapshot that hold an inline atlas: a controller
    button's glyph on a key chip."""
    tree = PromptTree(snap)
    out = []
    for r in tree.regions.values():
        if r["kind"] == "FontString" and r.get("text") and ATLAS.search(str(r["text"])):
            if all(c.get("shown", True) for c in tree.chain(r)):
                out.append(r)
    return out


def build_keys(addon_dir, snaps):
    """The prompt in Arcane with a key bound, and with a controller button
    bound: the chip reads the key, or holds the client's glyph for the
    button, which the picture paints there."""
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key, chip in (("shot-key", "F"), ("shot-pad", None)):
        lua.globals().ShotStyle = None
        snap, top = snap_of(R, lua, key)
        if not snap:
            continue
        expect_top(key, top, "Mort Defrette", "owed")
        if lua.globals().ShotStyle != "arcane":
            problem("%s: the prompt is drawn in %s, not arcane" % (key, lua.globals().ShotStyle))
        texts = shown_texts(snap, PromptTree)
        expect_names(key, texts, ["Mort Defrette"])
        check_glyphs(key, [ATLAS.sub("", t) for t in texts])
        glyphs = atlas_lines(snap)
        if chip is not None:
            if chip not in texts:
                problem("%s: no line on the prompt reads the bound key %r" % (key, chip))
            if glyphs:
                problem("%s: the prompt holds a controller glyph with a keyboard key bound" % key)
        else:
            if len(glyphs) != 1:
                problem("%s: the prompt shows %d controller glyph(s), not one" % (key, len(glyphs)))
                continue
            m = ATLAS.search(str(glyphs[0]["text"]))
            if ATLAS.sub("", str(glyphs[0]["text"])).strip():
                problem("%s: the key chip reads %r round the glyph; a lone button is the glyph alone"
                        % (key, ATLAS.sub("", str(glyphs[0]["text"]))))
            snap["shot"] = {"glyph": glyphs[0]["id"], "atlas": m.group(1), "height": int(m.group(2))}
        # The spell the prompt would cast, whose icon the bar's Manners slot
        # shows: a real icon, kept in tools/icons.
        tree = PromptTree(snap)
        icon = tree.regions.get(snap.get("icon"))
        file = icon and icon.get("file")
        if not icon_file(file):
            problem("%s: the prompt's icon %s is not one tools/icons keeps, so the bar's slot could not show it"
                    % (key, file))
        snap.setdefault("shot", {})["icon"] = file
        snaps[key] = snap


def options_scene(addon_dir, key, cls, page, states, names):
    """The options window as `cls` on `page` in `states`, drawn and held to
    render_options' own checks and to the words the picture needs on it.
    Returns the scene and the Lua it was built in, or nothing."""
    ro.use_faces(None)
    lua, R = options_states(addon_dir, cls)
    lua.globals().ShotOrder = None
    try:
        snap = rp.to_py(R["page"](page, "\n".join(states)))
    except Exception as e:  # noqa: BLE001 - a Lua error is a window that cannot be built
        problem("%s: the addon could not be put into this state: %s" % (key, e))
        return None, None
    if snap.get("failed"):
        problem("%s: the window could not be drawn: %s" % (key, snap["failed"]))
        return None, None
    if snap.get("errors"):
        problem("%s: %d guarded error(s), first %s" % (key, snap["errors"], snap.get("firstError")))
    if snap.get("page") != page:
        problem("%s: the window is on %s, not %s" % (key, snap.get("page"), page))
    scene = ro.Scene(snap)
    for finding in ro.check(scene):
        problem("%s: (%s) %s" % (key, finding["kind"], finding["message"]))
    if find_button(scene, "Move") is None:
        problem("%s: there is no Move button in the header" % key)
        return None, None
    texts = [ro.plain(r["text"]).strip() for r in scene.regions.values()
             if r["kind"] == "FontString" and r.get("text") and scene.visible(r)
             and scene.alpha(r) > 0.01]
    expect_names(key, texts, ["Move", "Show me the prompt", "Simple view"] + names)
    if "Stop preview" in texts:
        problem("%s: the header reads Stop preview: the window was opened for the first time" % key)
    check_glyphs(key, texts)
    return scene, lua


def find_text(scene, label):
    """The shown font string that reads `label`."""
    for rid, r in scene.regions.items():
        if (r["kind"] == "FontString" and r.get("text") and scene.visible(r) and scene.alpha(r) > 0.01
                and ro.plain(r["text"]).strip() == label):
            return rid
    return None


def build_options(addon_dir, snaps):
    """The two pictures of the options window. Start here in the Simple view,
    for a mage with a key bound: the page a new player sees. And Who to buff
    for a paladin, the window dragged wide enough for two columns."""
    key = "options"
    scene, lua = options_scene(addon_dir, key, "MAGE", "general",
                               ["icons", "keybound", "returning", "simple"],
                               ["Start here", "Quick setup", "Put it on a key", "Favour ledger"])
    if scene:
        switch = find_text(scene, "Simple view")
        if switch is None:
            problem("%s: there is no Simple view switch under the search box" % key)
        else:
            snaps[key] = {"scene": scene, "switch": switch}
    key = "options-wide"
    scene, lua = options_scene(addon_dir, key, "PALADIN", "who",
                               ["icons", "keybound", "order", "returning", "twocolumns"],
                               ["Who to buff", "Offer my buff to", "What to cast", "My group and raid",
                                "Resurrection and cures", "Resurrect my group's dead", "Cure my party and raid",
                                "Blessing of Wisdom", "Blessing of Kings", "Blessing of Might"])
    if scene:
        # Two columns: a section's heading stands beside the first, not under it
        # (since the menu pass, Buff order heads the second column).
        # Which section heads the second column follows the sections' heights:
        # What to cast or Buff order.
        first = find_text(scene, "Offer my buff to")
        heads = [find_text(scene, name) for name in ("What to cast", "Buff order")]
        if first is None or None in heads:
            problem("%s: the page's sections are not all there" % key)
            return
        a = scene.geo.rect(first)
        beside = [h for h in heads if scene.geo.rect(h)[0] > a[0] + 300 and abs(scene.geo.rect(h)[3] - a[3]) < 4]
        if not beside:
            problem("%s: the page is not in two columns: neither What to cast nor Buff order is beside Offer my buff to" % key)
        snaps[key] = {"scene": scene}


def build_reasons(addon_dir, snaps):
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key, name, reason, _, _ in REASONS:
        snap, top = snap_of(R, lua, key)
        if snap:
            expect_top(key, top, name, reason)
            texts = shown_texts(snap, PromptTree)
            expect_names(key, texts, [name])
            check_glyphs(key, texts)
            snaps[key] = snap


def build_moments(addon_dir, snaps):
    """The hero and the film strip: the same favour at the moments the
    pictures show. Every frame is held to what its row's title says, so a
    frame that shows the arrival under "Your buff lands" is caught rather
    than drawn."""
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    # The hero's two prompts: before the press and after it, each held to
    # its step's words, so a picture whose first prompt already says the buff
    # landed (the hero this one replaced) is refused rather than drawn.
    hero = [("shot-hero-before",) + HERO_BEFORE, ("shot-landed", "shot-landed", None)]
    for (name, key, at), (_, _, words, never) in zip(hero, HERO_STEPS[::2]):
        snap, top = snap_of(R, lua, key, *([at] if at is not None else []))
        if not snap:
            continue
        expect_top(name, top, "Mort Defrette", "owed")
        texts = shown_texts(snap, PromptTree)
        expect_names(name, texts, words)
        joined = "\n".join(texts)
        for gone in never:
            if gone in joined:
                problem("%s: the prompt says %r, which is not its step of the hero" % (name, gone))
        check_glyphs(name, texts)
        snaps[name] = snap
    for key, _, _, words, never in MOMENTS:
        for t in MOMENT_TIMES:
            frame = "%s@%.2f" % (key, t)
            snap, top = snap_of(R, lua, key, t)
            if not snap:
                continue
            expect_top(frame, top, "Mort Defrette", "owed")
            texts = shown_texts(snap, PromptTree)
            expect_names(frame, texts, words)
            joined = "\n".join(texts)
            for gone in never:
                if gone in joined:
                    problem("%s: the prompt says %r, which is not this moment" % (frame, gone))
            check_glyphs(frame, texts)
            snaps[frame] = snap


def build_more(addon_dir, snaps):
    """The newer kinds of entry, each held to being that kind: a resurrection
    and a cure are both "group" to the queue, so the reason alone would pass
    a plain buff under either caption."""
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key, name, reason, kind, words, _, _ in MORE:
        lua.globals().ShotKind = None
        snap, top = snap_of(R, lua, key)
        if not snap:
            continue
        expect_top(key, top, name, reason)
        got = rp.to_py(lua.globals().ShotKind)
        if not isinstance(got, dict) or not got.get(kind):
            problem("%s: the entry on top is not a %s: %s" % (key, kind, got))
        texts = shown_texts(snap, PromptTree)
        expect_names(key, texts, words)
        check_glyphs(key, texts)
        snaps[key] = snap


def build_films(addon_dir, snaps):
    """A buff landing in a look, frame by frame: the favour waiting, then the
    landing at each of FILM_TIMES."""
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for style, _, _ in FILMS:
        frames = [("shot-wait-" + style, None, ["Mort Defrette", "buffed you"])]
        frames += [("shot-land-" + style, t, None) for t in FILM_TIMES]
        for key, t, words in frames:
            name = key if t is None else "%s@%.2f" % (key, t)
            lua.globals().ShotStyle = None
            snap, top = snap_of(R, lua, key) if t is None else snap_of(R, lua, key, t)
            if not snap:
                continue
            expect_top(name, top, "Mort Defrette", "owed")
            got = lua.globals().ShotStyle
            if got != style:
                problem("%s: the prompt is drawn in %s, not %s" % (name, got, style))
            texts = shown_texts(snap, PromptTree)
            if words:
                expect_names(name, texts, words)
            elif "buffed you" in "\n".join(texts).lower():
                problem("%s: the prompt still says buffed you: the buff has not landed" % name)
            check_glyphs(name, texts)
            snaps[name] = snap
        # The words of the landing, once they are fully drawn.
        last = snaps.get("shot-land-%s@%.2f" % (style, FILM_TIMES[-1]))
        if last:
            expect_names("shot-land-" + style, shown_texts(last, PromptTree), ["Mort Defrette"])


def build_palette(addon_dir, snaps):
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for key in ("shot-palette-standard", "shot-palette-colourblind"):
        snap, top = snap_of(R, lua, key)
        if snap:
            expect_top(key, top, "Bram Cinderfell", "target")
            texts = shown_texts(snap, PromptTree)
            expect_names(key, texts, ["Bram Cinderfell", "Mort Defrette", "Oskar Fenwick",
                                      "Sable Harrow"])
            check_glyphs(key, texts)
            snaps[key] = snap


def build_looks(addon_dir, snaps):
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    for style, _, _ in LOOKS:
        key = "shot-look-" + style
        lua.globals().ShotStyle = None
        snap, top = snap_of(R, lua, key)
        if snap:
            expect_top(key, top, "Mort Defrette", "owed")
            got = lua.globals().ShotStyle
            if got != style:
                problem("%s: the prompt is drawn in %s, not %s" % (key, got, style))
            texts = shown_texts(snap, PromptTree)
            expect_names(key, texts, ["Mort Defrette"])
            check_glyphs(key, texts)
            snaps[key] = snap


def build_languages(addon_dir, snaps):
    # The list in English, drawn nowhere: what each translated one is held
    # against, line by line.
    use_faces("enUS")
    lua, R = prompt_states(addon_dir)
    snap, top = snap_of(R, lua, "shot-list")
    english = set(shown_texts(snap, PromptTree)) if snap else set()
    list_names = ["Mort Defrette"] + LIST_ROWS

    for loc, _, spell in LANGUAGES:
        use_faces(loc)
        lua, R = prompt_states(addon_dir, loc, spell)
        key = "shot-list-" + loc
        snap, top = snap_of(R, lua, "shot-list")
        if not snap:
            continue
        expect_top(key, top, "Mort Defrette", "owed")
        texts = shown_texts(snap, PromptTree)
        expect_names(key, texts, list_names)
        check_glyphs(key, texts)
        # A line still in English is a translation that did not load, or a
        # string the translation does not have yet: either way not a picture
        # of the addon in that language. Names and numbers are the same in
        # every language and are left out.
        untranslated = [t for t in texts if t in english and any(ch.isalpha() for ch in t)
                        and t not in list_names]
        if not english:
            problem("%s: there is no English list to hold it against" % key)
        if untranslated:
            problem("%s: still in English: %s" % (key, "; ".join(untranslated)))
        snaps[key] = snap
    use_faces("enUS")


def build_ledger(addon_dir, snaps):
    use_faces("enUS")
    lua, R = ledger_states(addon_dir)
    lua.globals().ShotDoubts = lua.table()
    snap, _ = snap_of(R, lua, "shot-ledger", "enUS")
    if snap:
        texts = shown_texts(snap, LedgerTree)
        expect_names("shot-ledger", texts, ["Mort Defrette", "Rowan Ashvale", "Oskar Fenwick"])
        check_glyphs("shot-ledger", texts)
        snaps["shot-ledger"] = snap
    for doubt in (rp.to_py(lua.globals().ShotDoubts) or []):
        problem("shot-ledger: " + doubt)


# What each picture is built from, by name: a run for some of the pictures
# (--only) builds only theirs.
BUILDERS = {
    "reasons": build_reasons, "moments": build_moments, "more": build_more, "films": build_films,
    "palette": build_palette, "looks": build_looks, "languages": build_languages,
    "click": build_click, "yourself": build_yourself, "tips": build_tips, "keys": build_keys,
    "options": build_options, "ledger": build_ledger,
}


def build(addon_dir, wanted=None):
    """Every snapshot the pictures need, checked. Nothing is drawn until all of
    them are in, so a strict run refuses before it writes anything."""
    snaps = {}
    for name, builder in BUILDERS.items():
        if wanted is None or name in wanted:
            builder(addon_dir, snaps)
            use_faces("enUS")
    return snaps


def picture_prompt(snaps):
    """The first picture on the page, so the moment the addon is for, in three
    steps down it (HERO_STEPS): the prompt as somebody who buffed you comes
    up, a pointer on it and your key beside it, then the same prompt as your
    buff lands on them. The two prompts stand by their button's top left, one
    over the other, so the panel stays put and only what it says changes.
    Each step's title is large enough to read at the 640 pixels the README
    and the listings show it at."""
    zoom = 2.5
    before = prompt_layer("shot-hero-before", snaps["shot-hero-before"], zoom)
    after = prompt_layer("shot-landed", snaps["shot-landed"], zoom)
    rects = [PromptTree(snaps[k]).rect(snaps[k]["button"]) for k in ("shot-hero-before", "shot-landed")]
    bw = (rects[0][2] - rects[0][0]) * zoom
    bh = (rects[0][3] - rects[0][1]) * zoom
    px = WIDTH - 70 - bw
    if px < 470:
        problem("manners-prompt.png: the prompt is %d wide, leaving the steps' words %d" % (bw, px - 60))
    gap = 150
    tops = [64, 64 + bh + gap]
    board = Board(tops[1] + bh + 64, seed=11, sun=(0.90, 0.52))
    for layer, (left, _, _, top), y in zip((before, after), rects, tops):
        ax, ay = layer.at(left, top)
        board.place(layer, px - ax, y - ay)
    # The pointer on the button, past the words; the key in the gap under it.
    left, bottom, right, top = rects[0]
    tx, ty = before.at(left + (right - left) * 0.82, (top + bottom) / 2 - (top - bottom) * 0.1)
    board.place(pointer_sheet(zoom), px - before.at(left, top)[0] + tx - 1, tops[0] - before.at(left, top)[1] + ty - 1)
    cap = keycap_sheet(64, HERO_KEY)
    mid = tops[0] + bh + gap / 2
    board.place(cap, px + bw / 2 - cap.w / 2, mid - cap.h / 2)
    # The steps, by the prompt they belong to; the press's in the gap.
    for n, ((title, line, _, _), cy) in enumerate(zip(HERO_STEPS, (tops[0] + bh / 2, mid, tops[1] + bh / 2))):
        width = px - 60 - 40
        tsize = fit_caption([title], 32, width - 52, bold=True)
        lsize = fit_caption([line], 19, width)
        board.shade(34, cy - 50, px - 30, cy + 50, 0.45)
        board.text((56, cy - 10), str(n + 1), 40, bold=True, fill=(255, 209, 64), anchor="lm")
        board.text((100, cy - 12), title, tsize, bold=True, anchor="lm")
        board.text((100, cy + 24), line, lsize, fill=(214, 206, 214), anchor="lm")
    return board


def picture_moment(snaps):
    """Three moments of one favour, a row of four frames each: the real
    renderer's output at 0.05, 0.15, 0.30 and 0.60 s after the moment. Drawn
    at the game's own size, because four panels at twice that do not fit the
    page's width; each row's title and caption stand above its frames."""
    zoom = 1.0
    rows = []
    for key, *_ in MOMENTS:
        rows.append([prompt_layer("%s@%.2f" % (key, t), snaps["%s@%.2f" % (key, t)], zoom)
                     for t in MOMENT_TIMES])
    # A strip whose frames are all alike is one that ignored its times.
    for (key, *_), frames in zip(MOMENTS, rows):
        for i, a in enumerate(frames):
            for j in range(i + 1, len(frames)):
                if a.add.shape == frames[j].add.shape and np.array_equal(a.add, frames[j].add):
                    problem("manners-moment.png: %s is the same at %.2f s and %.2f s"
                            % (key, MOMENT_TIMES[i], MOMENT_TIMES[j]))
    fw = max(l.size[0] for frames in rows for l in frames)
    fh = max(l.size[1] for frames in rows for l in frames)
    gap = 4
    left = (WIDTH - 4 * fw - 3 * gap) / 2
    top = 150
    above = 34
    row = above + fh + 36
    board = Board(top + row * len(rows) + 14, seed=19, sun=(0.50, 0.55))
    heading(board, "Three moments",
            "One favour, four frames of each: 0.05, 0.15, 0.30 and 0.60 seconds in.")
    for n, ((_, title, line, _, _), frames) in enumerate(zip(MOMENTS, rows)):
        board.shade(18, top + row * n - 6, WIDTH - 12, top + row * n + above + fh + 30, 0.4)
        board.text((30, top + row * n + 4), title, 21, bold=True)
        board.text((30 + caption_face(title, 21, True).getlength(title) + 16, top + row * n + 9), line, 16,
                   fill=(214, 206, 214))
        y = top + row * n + above
        for i, (t, layer) in enumerate(zip(MOMENT_TIMES, frames)):
            x = left + i * (fw + gap)
            # Every frame by the button's top left, so the panel stands still
            # on the page and only what the addon animates moves: the layer
            # is wider on the side a ring has spread to.
            snap = snaps["%s@%.2f" % (MOMENTS[n][0], t)]
            left_, _, _, top_ = PromptTree(snap).rect(snap["button"])
            ax, ay = layer.at(left_, top_)
            board.place(layer, x + 14 - ax, y + 14 - ay)
            board.text((x + fw / 2, y + fh + 6), "%.2f s" % t, 14, fill=(190, 184, 196), anchor="mm")
    return board


def picture_reasons(snaps):
    layers = [prompt_layer(key, snaps[key], 2.0) for key, *_ in REASONS]
    row = max(l.size[1] for l in layers) + 4
    top = 150
    # The sun low on the left, behind the prompts, so the captions on the
    # right sit on sky dark enough to read.
    board = Board(top + row * len(layers) + 36, seed=5, sun=(0.16, 0.50))
    heading(board, "Why somebody is on the prompt",
            "Five reasons, each with its own colour, offered in this order.")
    lx = 96
    board.shade(lx + max(l.size[0] for l in layers) + 8, top - 6, WIDTH - 40,
                top + row * len(layers) + 6, 0.45)
    for i, ((key, _, _, title, line), layer) in enumerate(zip(REASONS, layers)):
        cy = top + row * i + row / 2
        board.place(layer, lx, cy - layer.size[1] / 2)
        tx = lx + layer.size[0] + 40
        board.text((tx, cy - 14), "%d  %s" % (i + 1, title), 24, bold=True, anchor="lm")
        board.text((tx + 26, cy + 16), line, 18, fill=(214, 206, 214), anchor="lm")
    return board


def picture_more(snaps):
    """The newer kinds of entry, one prompt each with what it is beside it,
    laid out as the reasons are."""
    layers = [prompt_layer(key, snaps[key], 2.0) for key, *_ in MORE]
    row = max(l.size[1] for l in layers) + 4
    top = 150
    board = Board(top + row * len(layers) + 36, seed=13, sun=(0.18, 0.52))
    heading(board, "Resurrection and cures",
            "The prompt offers what the moment needs. Each has a switch of its own.")
    lx = 96
    board.shade(lx + max(l.size[0] for l in layers) + 8, top - 6, WIDTH - 40,
                top + row * len(layers) + 6, 0.45)
    for i, ((key, _, _, _, _, title, line), layer) in enumerate(zip(MORE, layers)):
        cy = top + row * i + row / 2
        board.place(layer, lx, cy - layer.size[1] / 2)
        tx = lx + layer.size[0] + 40
        board.text((tx, cy - 14), title, 24, bold=True, anchor="lm")
        board.text((tx, cy + 16), line, fit_caption([line], 18, WIDTH - 60 - tx), fill=(214, 206, 214),
                   anchor="lm")
    return board


def picture_film(style, title, line):
    """A buff landing in one look, animated: the favour waiting, the press,
    the landing. Every frame is placed by the button's corner, so the panel
    stands still and only what the look animates moves."""
    def make(snaps):
        zoom = 2.0
        keys = ["shot-wait-" + style] + ["shot-land-%s@%.2f" % (style, t) for t in FILM_TIMES]
        layers = [prompt_layer(k, snaps[k], zoom) for k in keys]
        same = sum(1 for a, b in zip(layers[1:], layers[2:])
                   if a.add.shape == b.add.shape and np.array_equal(a.add, b.add))
        if same > len(FILM_TIMES) // 2:
            problem("manners-look-%s.gif: %d of its frames are the same: the landing does not move"
                    % (style, same))
        # How far each layer reaches round its button, so the picture holds
        # the widest of them.
        reach = []
        for k, layer in zip(keys, layers):
            left, bottom, right, top = PromptTree(snaps[k]).rect(snaps[k]["button"])
            ax, ay = layer.at(left, top)
            bx, by = layer.at(right, bottom)
            w, h = layer.size
            reach.append((ax, ay, w - bx, h - by, bx - ax, by - ay))
        pad_l, pad_t = max(r[0] for r in reach), max(r[1] for r in reach)
        pad_r, pad_b = max(r[2] for r in reach), max(r[3] for r in reach)
        bw, bh = reach[0][4], reach[0][5]
        width = 800
        head = 62
        height = int(head + pad_t + bh + pad_b + 26)
        if pad_l + bw + pad_r > width - 20:
            problem("manners-look-%s.gif: the prompt and its light are wider than the picture" % style)
        x0 = (width - bw) / 2 + (pad_l - pad_r) / 4
        y0 = head + pad_t
        boards = []
        for (ax, ay, *_), layer in zip(reach, layers):
            board = Board(height, seed=29, sun=(0.80, 0.46), width=width)
            board.shade(10, 6, width - 10, head, 0.4)
            board.text((26, 22), title, 24, bold=True, anchor="lm")
            board.text((26 + caption_face(title, 24, True).getlength(title) + 16, 24), line,
                       fit_caption([line], 17, width - 80 - caption_face(title, 24, True).getlength(title)),
                       fill=(214, 206, 214), anchor="lm")
            board.place(layer, x0 - ax, y0 - ay)
            boards.append(board)
        step = int(round((FILM_TIMES[1] - FILM_TIMES[0]) * 1000))
        return Film(boards, [FILM_WAIT] + [step] * (len(FILM_TIMES) - 1) + [FILM_HOLD])
    return make


def picture_ledger(snaps):
    layer = ledger_layer("shot-ledger", snaps["shot-ledger"], 2.0)
    w, h = layer.size
    board = Board(h + 80, seed=23, sun=(0.22, 0.56))
    x = WIDTH - w - 80
    board.place(layer, x, 40)
    # The words sit left of the window, on the side the sun is not.
    board.shade(30, 60, x - 30, 330, 0.35)
    board.text((70, 110), "The favour ledger", 36, bold=True)
    for i, line in enumerate(["Who buffed you, whether you returned it,",
                              "and who you buffed without being asked.",
                              "", "/manners ledger"]):
        board.text((72, 170 + i * 30), line, 20, fill=(214, 206, 214))
    return board


def picture_languages(snaps):
    # One language to a row, and large. Three side by side left the list's
    # lines -- the sentences the picture exists to show -- about thirteen
    # pixels tall, and six once the README shows it at half width.
    layers = []
    for loc, _, _ in LANGUAGES:
        use_faces(loc)
        layers.append(prompt_layer("shot-list-" + loc, snaps["shot-list-" + loc], 2.5))
    use_faces("enUS")
    row = max(l.size[1] for l in layers) + 16
    top = 150
    board = Board(top + row * len(layers) + 24, seed=31, sun=(0.86, 0.50))
    heading(board, "In your language",
            "English and eight translations, chosen by your game client.")
    w = max(l.size[0] for l in layers)
    x = WIDTH - w - 70
    board.shade(20, top, x - 20, top + row * len(layers), 0.45)
    for i, ((loc, label, _), layer) in enumerate(zip(LANGUAGES, layers)):
        cy = top + row * i + row / 2
        board.place(layer, x, cy - layer.size[1] / 2)
        board.text((x - 60, cy - 12), label, 34, bold=True, anchor="rm")
        board.text((x - 60, cy + 26), "%s client" % loc, 18, fill=(214, 206, 214), anchor="rm")
    return board


def picture_palette(snaps):
    layers = [prompt_layer(k, snaps[k], 2.0)
              for k in ("shot-palette-standard", "shot-palette-colourblind")]
    h = max(l.size[1] for l in layers)
    top = 196
    board = Board(top + h + 50, seed=41, sun=(0.62, 0.52))
    heading(board, "A palette for colour blindness",
            "Target, favour, group and passer-by, redrawn for red-green colour blindness.")
    gap = (WIDTH - sum(l.size[0] for l in layers)) / 3
    x = gap
    for label, layer in zip(("Standard", "Colour-blind friendly"), layers):
        w = layer.size[0]
        board.text((x + w / 2, top - 24), label, 24, bold=True, anchor="mm")
        board.place(layer, x, top)
        x += w + gap
    return board


def wrap_caption(text, size, width, bold=False):
    """`text` in as few lines as fit `width`, broken at its spaces."""
    face = caption_face(text, size, bold)
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if line and face.getlength(trial) > width:
            lines.append(line)
            line = word
        else:
            line = trial
    return lines + [line] if line else lines


def picture_looks(snaps):
    """Every look, the same favour in each. Glass, the default, stands first
    and larger at the top; the others follow two to a row,
    each named over its panel. Those are all drawn at the same zoom from the
    same moment, so what differs between them is the look and nothing else."""
    hero = prompt_layer("shot-look-" + LOOKS[0][0], snaps["shot-look-" + LOOKS[0][0]], 2.0)
    rest = LOOKS[1:]
    layers = [prompt_layer("shot-look-" + style, snaps["shot-look-" + style], 1.5)
              for style, _, _ in rest]
    # Two to a row: a painted look hangs its ends past the prompt, and three
    # of them touched across a row.
    cols = 2
    rows = (len(layers) + cols - 1) // cols
    cell_w = WIDTH / cols
    label_h = 78
    # A gap under each name: Wild's antlers stand as tall as its row, and
    # would touch the words over them.
    gap = 8
    # A row is as tall as its tallest panel: the plain looks of the first
    # rows do not wait under their names for room only Wild's antlers need.
    heights = [max(l.size[1] for l in layers[r * cols:(r + 1) * cols]) + label_h + gap + 14
               for r in range(rows)]
    hero_top = 136
    hero_h = hero.size[1] + 24
    top = hero_top + hero_h + 6
    board = Board(top + sum(heights) + 10, seed=17, sun=(0.50, 0.53))
    heading(board, "Thirty looks to choose from",
            "The same favour in each. Pick one from the cards under Look.")
    # Glass and its words side by side, in the middle of the page.
    _, name, words = LOOKS[0]
    hx = WIDTH / 2 - hero.size[0] - 10
    board.place(hero, hx, hero_top + 12)
    tx = WIDTH / 2 + 30
    board.shade(tx - 24, hero_top + 14, tx + 420, hero_top + hero_h - 10, 0.4)
    cy = hero_top + 12 + hero.size[1] / 2
    board.text((tx, cy - 16), name, 30, bold=True, anchor="lm")
    board.text((tx, cy + 20), words + ": the default", 19, fill=(214, 206, 214), anchor="lm")
    for i, ((_, name, words), layer) in enumerate(zip(rest, layers)):
        cx = cell_w * (i % cols) + cell_w / 2
        row = heights[i // cols]
        y = top + sum(heights[:i // cols])
        board.shade(cx - cell_w / 2 + 12, y + 2, cx + cell_w / 2 - 12, y + label_h, 0.4)
        board.text((cx, y + 18), name, 26, bold=True, anchor="mm")
        lines = wrap_caption(words, 16, cell_w - 44)
        if len(lines) > 2:
            problem("manners-looks.png: %s's words do not fit two lines" % name)
        for n, line in enumerate(lines):
            board.text((cx, y + 44 + n * 20), line, 16, fill=(214, 206, 214), anchor="mm")
        w, h = layer.size
        board.place(layer, cx - w / 2, y + label_h + gap + (row - label_h - gap - 14 - h) / 2)
    return board


def picture_click(snaps):
    """The prompt with its list, the cursor on the second name: that name lit,
    the tooltip the addon puts up over it, and what each click does beneath."""
    key = "shot-click"
    snap = snaps[key]
    zoom = 2.0
    layer = prompt_layer(key, snap, zoom)
    lw, lh = layer.size
    shot = snap["shot"]
    tip = tooltip_sheet(shot["tip"], zoom)
    pointer = pointer_sheet(zoom)
    # The name's button, in screen units, for the pointer. The tooltip stands
    # over the prompt's own button, centred, TIP_GAP above it: where
    # Prompt/Button.lua PlaceTooltip puts it for a prompt low on the screen
    # with its list below, so it never covers the prompt or the list.
    left, bottom, right, top = PromptTree(snap).rect(shot["hover"]["id"])
    bl, bb, br, bt = PromptTree(snap).rect(snap["button"])
    foot = layer.at((bl + br) / 2, bt + 6)
    first = 128
    # The layer sits low enough that the tooltip over it clears the heading,
    # and wide enough in that the tooltip clears the edges.
    ly = max(first + 20, first + tip.h - foot[1] + 12)
    lx = (WIDTH - lw) / 2
    lx = min(max(lx, 40 + tip.w / 2 - foot[0]), WIDTH - 40 - tip.w / 2 - foot[0])
    caption = 130
    board = Board(ly + lh + caption, seed=47, sun=(0.84, 0.52))
    heading(board, "Click any name", "Every name under the prompt is a button of its own.")
    board.place(layer, lx, ly)
    board.place(tip, lx + foot[0] - tip.w / 2, ly + foot[1] - tip.h)
    # The pointer rests at the end of the name's line, past its words, so
    # the names stay legible.
    tx, ty = layer.at(right - 8, (top + bottom) / 2)
    board.place(pointer, lx + tx - 1, ly + ty - 1)
    base = ly + lh + 26
    board.shade(60, base - 12, WIDTH - 60, base + 92, 0.45)
    for i, (word, line) in enumerate((
            ("Left-click", "Buffs that person."),
            ("Right-click", "Skips them for now."),
            ("Shift-right-click", "Never offers them again."))):
        cx = WIDTH * (2 * i + 1) / 6
        board.text((cx, base + 20), word, 26, bold=True, anchor="mm")
        board.text((cx, base + 56), line, 20, fill=(214, 206, 214), anchor="mm")
    return board


def find_button(scene, label):
    """The shown button whose first words are `label`, as render_options sees
    the tree."""
    for rid, r in scene.regions.items():
        if r["kind"] == "Button" and scene.visible(r):
            text = ro.first_text(scene, rid)
            if text and ro.plain(text).strip() == label:
                return rid
    return None


def ring(sheet, layer, rect, grow, zoom, number=None):
    """A gold ring round a rectangle of the window, in screen units, and a
    numbered badge on its corner."""
    (x0, y0), (x1, y1) = layer.at(rect[0], rect[3]), layer.at(rect[2], rect[1])
    x0, y0, x1, y1 = x0 - grow, y0 - grow, x1 + grow, y1 + grow
    width = 3

    def outline(d, k, extra=0):
        d.rounded_rectangle([(x0 - extra) * k, (y0 - extra) * k, (x1 + extra) * k, (y1 + extra) * k],
                            radius=(6 + extra) * k, outline=255, width=int((width + 2 * extra) * k))
    sheet.paint(lambda d, k: outline(d, k, 1.5), (0.0, 0.0, 0.0), 0.55)
    sheet.paint(outline, (1.0, 0.82, 0.25))
    if number is not None:
        r = 13
        cx, cy = x0 - 2, y0 - 2

        def disc(d, k, extra=0):
            d.ellipse([(cx - r - extra) * k, (cy - r - extra) * k, (cx + r + extra) * k, (cy + r + extra) * k],
                      fill=255)
        sheet.paint(lambda d, k: disc(d, k, 2), (0.0, 0.0, 0.0), 0.55)
        sheet.paint(disc, (1.0, 0.82, 0.25))

        def digit(d, k):
            d.text((cx * k, (cy + 0.5) * k), str(number), font=rp.get_font(17 * k, True), fill=255,
                   anchor="mm")
        sheet.paint(digit, (0.10, 0.07, 0.02))


def picture_options(snaps):
    """The options window on Start here in the Simple view, a ring on the
    view's switch and one on Move in the header, and a line under
    for each."""
    got = snaps["options"]
    scene = got["scene"]
    zoom = 1.5
    layer = options_layer("options", scene, zoom)
    w, h = layer.size
    geo = scene.geo
    top = 132
    caption = 128
    board = Board(top + h + caption, seed=61, sun=(0.80, 0.50))
    heading(board, "Set it up in one window", "Open it with /manners or the minimap button.")
    x = (WIDTH - w) / 2
    board.place(layer, x, top)
    sheet = Sheet(w, h)
    ring(sheet, layer, geo.rect(find_button(scene, "Move")), 3, zoom, 2)
    # The switch: its box and its words, which are one row of the sidebar.
    label = geo.rect(got["switch"])
    ring(sheet, layer, (label[0] - 34, label[1] - 5, label[2] + 6, label[3] + 5), 2, zoom, 1)
    board.place(sheet, x, top)
    base = top + h + 20
    board.shade(40, base - 8, WIDTH - 40, base + 96, 0.45)
    for i, (word, line) in enumerate((
            ("Simple view", "Just the essentials. Untick it for everything."),
            ("Move", "One click in the header, then drag it where you like."))):
        x0 = 100 + i * 610
        board.text((x0, base + 24), str(i + 1), 26, bold=True, fill=(255, 209, 64), anchor="mm")
        board.text((x0 + 26, base + 24), word, 26, bold=True, anchor="lm")
        board.text((x0 + 26, base + 62), line, fit_caption([line], 20, 530), fill=(214, 206, 214),
                   anchor="lm")
    return board


def picture_options_wide(snaps):
    """The window dragged wide on Who to buff, at the game's own size: the
    page's sections in two columns."""
    scene = snaps["options-wide"]["scene"]
    layer = options_layer("options-wide", scene, 1.0)
    w, h = layer.size
    if w > WIDTH:
        problem("manners-options-wide.png: the window is %d wide, wider than the picture" % w)
    top = 132
    board = Board(top + h + 24, seed=67, sun=(0.78, 0.50))
    heading(board, "Drag it wide", "A page flows into two columns, and three on an ultrawide screen.")
    board.place(layer, (WIDTH - w) / 2, top)
    return board


def picture_yourself(snaps):
    """Three prompts for the player: what each is, in a word and a line."""
    zoom = 1.5
    layers = [prompt_layer(key, snaps[key], zoom) for key, *_ in SELF_SHOTS]
    h = max(l.size[1] for l in layers)
    top = 156
    board = Board(top + h + 130, seed=71, sun=(0.50, 0.55))
    heading(board, "Your own buffs too",
            "When your own armor, poison or buff is missing, you come up like anybody else.")
    gap = (WIDTH - sum(l.size[0] for l in layers)) / (len(layers) + 1)
    x = gap
    for (_, word, line, _), layer in zip(SELF_SHOTS, layers):
        w = layer.size[0]
        board.place(layer, x, top + (h - layer.size[1]) / 2)
        base = top + h + 34
        board.shade(x - 20, base - 24, x + w + 20, base + 62, 0.4)
        board.text((x + w / 2, base), word, 26, bold=True, anchor="mm")
        board.text((x + w / 2, base + 36), line, 17, fill=(214, 206, 214), anchor="mm")
        x += w + gap
    return board


def fit_caption(lines, size, width, bold=False, least=13):
    """The largest size down from `size` at which every line of `lines`
    fits `width`, so a caption is never drawn off its column."""
    while size > least:
        if all(caption_face(line, size, bold).getlength(line) <= width for line in lines):
            break
        size -= 1
    return size


def picture_keys(snaps):
    """Three columns: the prompt with a key bound, a row of the game's action
    bar slots with the Manners macro on one (showing the spell the prompt
    would cast, part way through a cooldown), and the prompt with a
    controller button bound, its chip holding the button's glyph."""
    zoom = 1.5
    key_layer = prompt_layer("shot-key", snaps["shot-key"], zoom)
    pad_snap = snaps["shot-pad"]
    pad_layer = prompt_layer("shot-pad", pad_snap, zoom)
    if pad_snap["shot"]["glyph"] not in pad_layer.atlases:
        problem("manners-actionbar.png: the controller glyph's line was drawn as letters")
    icon = snaps["shot-key"]["shot"]["icon"]
    slots = [(icon if file == "MANNERS" else file, key, name, left) for file, key, name, left in BAR_SLOTS]
    # The bar at the game's own proportion to the prompt: its slots are
    # bigger than the prompt's icon, and the key and the macro's name on
    # them have to read on a phone.
    bar = actionbar_sheet(2.0, slots)
    glyph = gamepad_sheet(pad_snap["shot"]["height"] * zoom * 1.15)
    widths = [370, 540, 370]
    panels = [key_layer, bar, pad_layer]
    h = max(p.size[1] for p in panels)
    top = 160
    caption = 150
    board = Board(top + h + caption, seed=53, sun=(0.50, 0.52))
    heading(board, "On a key, a bar or a controller",
            "Bind Buff the prompted player, drop the Manners macro on a bar, or bind a controller button.")
    x = 0
    for (title, lines), panel, width in zip(KEY_COLUMNS, panels, widths):
        cx = x + width / 2
        w, ph = panel.size
        px, py = cx - w / 2, top + (h - ph) / 2
        board.place(panel, px, py)
        if panel is pad_layer:
            # The glyph on the chip, where the client's atlas sits: the line
            # is centred on the chip, so its middle is the glyph's.
            left, bottom, right, gtop = PromptTree(pad_snap).rect(pad_snap["shot"]["glyph"])
            gx, gy = pad_layer.at((left + right) / 2, (gtop + bottom) / 2)
            board.place(glyph, px + gx - glyph.w / 2, py + gy - glyph.h / 2)
        base = top + h + 34
        board.shade(x + 10, base - 22, x + width - 10, base + 96, 0.42)
        tsize = fit_caption([title], 24, width - 30, bold=True)
        board.text((cx, base), title, tsize, bold=True, anchor="mm")
        lsize = fit_caption(lines, 17, width - 30)
        for i, line in enumerate(lines):
            board.text((cx, base + 34 + i * (lsize + 7)), line, lsize, fill=(214, 206, 214), anchor="mm")
        x += width
    return board


def picture_tooltips(snaps):
    """The prompt twice, low on the page with its tooltip above it: Short, the
    default, and with Shift held, the full one. Under them, the setting's
    four choices and two places, named from the options model. The zoom is
    the largest at which the two tooltips sit side by side in the faces CI
    draws with, which are wider than these."""
    zoom = 1.5
    cols = []
    for key, title, line, _, _ in TIPS:
        snap = snaps[key]
        layer = prompt_layer(key, snap, zoom)
        cols.append((snap, layer, tooltip_sheet(snap["shot"]["tip"], zoom), title, line))
    pointer = pointer_sheet(zoom)
    # Each tooltip hangs TIP_GAP above the prompt's button, centred on it, as
    # Prompt/Button.lua PlaceTooltip puts it for a prompt low on the screen.
    feet = []
    for snap, layer, tip, _, _ in cols:
        bl, bb, br, bt = PromptTree(snap).rect(snap["button"])
        feet.append(layer.at((bl + br) / 2, bt + 6))
    first = 136
    ly = max(first + tip.h - foot[1] + 10 for (_, _, tip, _, _), foot in zip(cols, feet))
    lh = max(layer.size[1] for _, layer, _, _, _ in cols)
    caption = 128
    foot_lines = 92
    board = Board(ly + lh + caption + foot_lines, seed=59, sun=(0.14, 0.52))
    heading(board, "A tooltip that stays out of the way",
            "Above or below the prompt, on the side with more room, clear of the prompt and its list.")
    # The two tooltips side by side, each centred over its prompt as the addon
    # centres it, and the room the page has left shared out round them: the
    # faces CI draws with are wider than these, and the full tooltip's longest
    # line is set on one line, as the game sets it.
    edge = 16
    free = WIDTH - 2 * edge - sum(tip.w for _, _, tip, _, _ in cols)
    if free < 3 * 4:
        problem("manners-tooltip.png: the two tooltips do not fit side by side (%d px over)" % -free)
    gap = free / 3
    tip_x = []
    x = edge + gap
    for _, _, tip, _, _ in cols:
        tip_x.append(x)
        x += tip.w + gap
    centres = [tx + tip.w / 2 for tx, (_, _, tip, _, _) in zip(tip_x, cols)]
    split = (centres[0] + centres[1]) / 2
    for i, ((snap, layer, tip, title, line), foot, tx) in enumerate(zip(cols, feet, tip_x)):
        cx = centres[i]
        lx = cx - foot[0]
        board.place(layer, lx, ly)
        board.place(tip, tx, ly + foot[1] - tip.h)
        # The pointer rests on the panel, past the words.
        bl, bb, br, bt = PromptTree(snap).rect(snap["button"])
        px, py = layer.at(br - 14, (bt + bb) / 2 - 4)
        board.place(pointer, lx + px - 1, ly + py - 1)
        base = ly + lh + 26
        left, right = (20, split - 10) if i == 0 else (split + 10, WIDTH - 20)
        board.shade(left, base - 14, right, base + 70, 0.42)
        board.text((cx, base + 6), title, 24, bold=True, anchor="mm")
        board.text((cx, base + 42), line, fit_caption([line], 17, right - left - 40), fill=(214, 206, 214),
                   anchor="mm")
    shot = cols[0][0]["shot"]
    choices, places = shot["choices"], shot["places"]
    lines = ["Tooltip on the prompt: %s or %s." % (", ".join(choices[:-1]), choices[-1]),
             "%s, or %s." % (places[0], places[1][0].lower() + places[1][1:])]
    base = ly + lh + caption
    board.shade(120, base - 10, WIDTH - 120, base + 66, 0.42)
    size = fit_caption(lines, 19, WIDTH - 200)
    for i, line in enumerate(lines):
        board.text((WIDTH / 2, base + 12 + i * (size + 10)), line, size, fill=(228, 222, 226), anchor="mm")
    return board


# The gallery, in the order it tells the story: the moment the addon is for
# (and the press, on a key, a bar or a controller), who it offers, the looks,
# the ledger, the options window, then languages and the
# colour-blind palette. Each picture's file, its title and description (pasted
# beside it in the CurseForge and Wago galleries) and the alt text every page
# that shows it gives it (README.md, the two descriptions). This is the one
# copy: tests/validate.py holds .github/gallery.md, .github/media/UPLOAD.md and
# those pages to it, and the first picture of each page to the first here. It
# is a plain literal so validate.py can read it without Pillow.
GALLERY = [
    ("manners-prompt.png", "Somebody buffed you. One press.",
     "Somebody buffed you in passing, and Manners puts them on the prompt. Click it or press your key: "
     "they get your buff back, your own target comes straight back, and the game confirms it.",
     "Somebody buffed you: the prompt names Mort Defrette, who buffed you, with a mouse pointer on it and "
     "a key under it; one press, and the same prompt reads buffed Mort Defrette, the game confirmed it"),
    ("manners-actionbar.png", "On a key, a bar or a controller",
     "Bind Buff the prompted player to a key, or drop the Manners macro on any action bar slot: the slot "
     "shows the spell a press would cast, with its cooldown. A controller button bound the same way works "
     "too, and the prompt shows the button's picture.",
     "The prompt with a key on its chip, a row of action bar slots with the Manners macro on one showing "
     "the spell a press would cast with its cooldown sweep, and the prompt with a controller button's "
     "picture on its chip"),
    ("manners-reasons.png", "Why somebody is on the prompt",
     "Your target, somebody who buffed you, somebody who asked in chat, your group, and passers-by missing "
     "your buff -- each in its own colour, offered in that order.",
     "Five prompts, each a different colour: your target, somebody who buffed you, somebody who asked in "
     "chat, a group member and a passer-by"),
    ("manners-more.png", "More than buffs",
     "A resurrection for a dead member of your group, a cure for a poison, disease, curse or harmful spell, "
     "water, food or a portal for whoever asks a mage or a warlock in chat, and one polite whisper asking "
     "for a buff you are missing. Each has its own switch.",
     "Four more prompts: a dead member of your group offered a resurrection, a poisoned one a cure, "
     "somebody who asked for water, and a priest you could ask for Power Word: Fortitude"),
    ("manners-yourself.png", "Your own buffs too",
     "When your own armor, poison or buff is missing, you come up on the prompt as \"You\": a mage's "
     "armor, a rogue's poison for the main hand, your own Arcane Intellect.",
     "Your own buffs on the prompt: a mage's armor, a rogue's poison for the main hand, your own Arcane "
     "Intellect"),
    ("manners-list.png", "Click any name",
     "Switch on List the next few below (Look) and every name under the prompt is a button, with the icon "
     "of the buff they would get. Left-click buffs that person, right-click skips them for now, "
     "shift-right-click never offers them again.",
     "Click any name in the list: left-click buffs that person, right-click skips them, "
     "shift-right-click never offers them again"),
    ("manners-tooltip.png", "A tooltip that stays out of the way",
     "Hover the prompt for the Short tooltip: the name, the spell and why they are offered. Hold Shift for "
     "the Full one, which says what the press and each click do. Short, Full, Shift only or Off, and where "
     "it shows, under Look.",
     "The prompt twice with its tooltip above it: the Short one with the name, the spell, why they are "
     "offered and Hold Shift for more; the Full one with Shift held, saying what the press and each click do"),
    ("manners-looks.png", "Thirty looks to choose from",
     "Glass, the default, then every other look on its shelf, Classic, Minimal, Themed and Class, the "
     "same favour drawn in each; click a card under Look to switch.",
     "The thirty looks for the prompt, the same favour drawn in each: Glass, the default, then "
     "Framed, Toast, Arcane, Minimal, Ghost, Hairline, Pill, Slate, Outline, Luxe, Ribbon, Letter, Warchief, Gearworks, Frost Mage, Fire Mage, Arcane Mage, Warlock, Druid, Paladin, Shaman, Death Knight, Hunter, Warrior, Priest, Rogue, Monk, Demon Hunter and Evoker"),
    ("manners-look-stormcaller.gif", "The Shaman look, as a buff lands",
     "Animated: somebody buffed you, you press, and chain lightning arcs from the totem to the standing "
     "stone.",
     "The Shaman look as a buff lands: chain lightning arcs from the totem to the standing stone"),
    ("manners-look-lightbringer.gif", "The Paladin look, as a buff lands",
     "Animated: somebody buffed you, you press, and the sun of the Light flares round your spell.",
     "The Paladin look as a buff lands: the sun of the Light flares round the spell"),
    ("manners-moment.png", "Three moments",
     "Film strips of one favour, four frames each: somebody buffs you, your buff lands, the game refuses "
     "it. Frames at 0.05, 0.15, 0.30 and 0.60 seconds.",
     "Three film strips of the prompt, four frames each: somebody buffed you, your buff lands, the game "
     "refuses it"),
    ("manners-ledger.png", "The favour ledger",
     "Who buffed you, whether you returned it, and who you buffed without being asked. Open it with "
     "/manners ledger.",
     "The favour ledger: today's count and all-time totals, then rows "
     "of favours still owed, returned and let go, and buffs given to the group and to strangers"),
    ("manners-options.png", "Set it up in one window",
     "Open it with /manners or the minimap button. Shown on Start here in the Simple view, just the "
     "essentials: two questions and one key. Untick Simple view for everything; Move is one "
     "click away in the header.",
     "The options window on Start here in the Simple view: two questions and a key for the prompt, "
     "with the Simple view switch and the Move button ringed"),
    ("manners-options-wide.png", "Drag it wide",
     "Drag the corner and a page flows into two columns, three on an ultrawide screen. Shown on Who to buff "
     "for a paladin: who is offered, what to cast, the group, Resurrection and cures on one screen.",
     "The options window dragged wide on Who to buff, its sections in two columns: who is offered, what "
     "to cast, the group, Resurrection and cures"),
    ("manners-languages.png", "In your language",
     "English and eight translations, chosen by your game client. Shown here in German, French and "
     "Simplified Chinese.",
     "The prompt and its list in German, French and Simplified Chinese"),
    ("manners-palette.png", "A palette for colour blindness",
     "The five reason colours redrawn for red-green colour blindness, one setting away under Look > Style.",
     "The same prompt and list in the standard reason colours and in the colour-blind friendly set"),
]

# What draws each picture, and the builders it needs.
DRAWN = {
    "manners-prompt.png": (picture_prompt, ("moments",)),
    "manners-moment.png": (picture_moment, ("moments",)),
    "manners-reasons.png": (picture_reasons, ("reasons",)),
    "manners-more.png": (picture_more, ("more",)),
    "manners-list.png": (picture_click, ("click",)),
    "manners-tooltip.png": (picture_tooltips, ("tips",)),
    "manners-actionbar.png": (picture_keys, ("keys",)),
    "manners-yourself.png": (picture_yourself, ("yourself",)),
    "manners-options.png": (picture_options, ("options",)),
    "manners-options-wide.png": (picture_options_wide, ("options",)),
    "manners-looks.png": (picture_looks, ("looks",)),
    "manners-ledger.png": (picture_ledger, ("ledger",)),
    "manners-languages.png": (picture_languages, ("languages",)),
    "manners-palette.png": (picture_palette, ("palette",)),
}
DRAWN.update({
    "manners-look-%s.gif" % style: (picture_film(style, title, line), ("films",))
    for style, title, line in FILMS
})

# The pictures in the gallery's order: the file, what draws it, and the
# builders it needs. A picture drawn here and not in the gallery, or the other
# way round, is a problem (main), so neither list goes stale on its own.
PICTURES = [(name,) + DRAWN[name] for name, *_ in GALLERY if name in DRAWN]


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except AttributeError:
        pass
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=OUT, help="where to write them (default: .github/media)")
    ap.add_argument("--addon", default=ROOT, help="the addon tree to draw (default: this one)")
    ap.add_argument("--strict", action="store_true",
                    help="write nothing if any picture would be wrong")
    ap.add_argument("--only", default="",
                    help="comma-separated words: draw only the pictures whose file names hold one "
                         "(looks, options, gif), for a look at one while working on it")
    args = ap.parse_args()

    listed = [g[0] for g in GALLERY]
    for name in sorted(set(DRAWN) - set(listed)):
        problem("%s: drawn, but not in GALLERY, so no page shows it in its place" % name)
    for name in sorted(set(listed) - set(DRAWN)):
        problem("%s: in GALLERY, but nothing here draws it" % name)
    pictures = PICTURES
    wanted = None
    if args.only:
        words = [w.strip() for w in args.only.split(",") if w.strip()]
        pictures = [p for p in PICTURES if any(w in p[0] for w in words)]
        if not pictures:
            ap.error("--only %s names none of: %s" % (args.only, ", ".join(p[0] for p in PICTURES)))
        wanted = {b for p in pictures for b in p[2]}
    snaps = build(os.path.abspath(args.addon), wanted)
    if args.strict and problems:
        print("refusing to draw: %d problem(s) above" % len(problems), file=sys.stderr)
        sys.exit(1)
    boards = []
    for name, make, _ in pictures:
        try:
            boards.append((name, make(snaps)))
        except KeyError as e:
            problem("%s: not drawn, its state %s was not built" % (name, e))
    for name, board in boards:
        check_captions(board, name)
    if args.strict and problems:
        print("refusing to draw: %d problem(s) above" % len(problems), file=sys.stderr)
        sys.exit(1)
    os.makedirs(args.out, exist_ok=True)
    for name, board in boards:
        path = os.path.join(args.out, name)
        if isinstance(board, Film):
            im = board.save(path)
            print("  %-28s %dx%d, %d frames" % (name, im.width, im.height, len(board.boards)))
            continue
        im = board.image()
        im.save(path, optimize=True)
        print("  %-28s %dx%d" % (name, im.width, im.height))
    if problems:
        print("%d problem(s); the pictures above may not show what they claim" % len(problems),
              file=sys.stderr)


if __name__ == "__main__":
    main()
