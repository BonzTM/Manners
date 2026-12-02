-- Manners -- what each class can put on somebody else.
--
-- The clients do not agree about a single spell, so the tables are per
-- flavour, chosen at the bottom of this file from ns.Flavour (Flavour.lua is
-- named before this file in every toc).
--
-- The fields, which mean the same thing in every set:
--
--   ranks     the castable spells, highest first. The macro casts by name, so
--             the game picks the best rank you know; the list is for aura
--             matching and for "do you know this at all". Only the vanilla
--             and Burning Crusade sets have more than one (ranks were removed
--             game-wide in 4.0.1).
--   group     every other id that counts as this buff already being there:
--             the raid-wide version on vanilla, or the thirteen per-class
--             auras Blessing of the Bronze applies on retail. Matched exactly
--             as the ranks are, through buff.auraIds.
--   alike     another class's buffs that do the same and do not stack with
--             this one (Mists' raid-buff kinds: Kings, Mark of the Wild and
--             Legacy of the Emperor are all 5% stats): somebody wearing one is
--             covered, by somebody else, and a cast of ours would change
--             nothing. Matched through buff.auraIds after the ranks and the
--             group, never filed under this buff (BUFF_BY_ID): a favour of
--             one is still that class's buff.
--   blockers  the auras another source puts on somebody that the game compares
--             with this buff's own: a flat stat. Arcane Intellect, Power Word:
--             Fortitude and Divine Spirit are each a MOD_STAT aura (29) on one
--             stat (Intellect 3, Stamina 2, Spirit 4 in EffectMiscValue), and so
--             are the Scrolls of Intellect, Stamina and Spirit; only the greater
--             of two such auras stays on somebody, and a cast of the lesser is
--             refused ("A more powerful spell is already active"). Listed are
--             the spells the scrolls cast; what they give, and what every rank
--             of the buff gives, is the set's `statValue`. UnitHasBuff
--             (Core.lua) reads them when the buff itself is not worn: one worth
--             at least what the rank your cast would land on them gives covers
--             them, a lesser one is cast over. Only where the buff's ranks are
--             such an aura: the sets whose stat buffs are percentages (Mists,
--             retail) have none, and no table.
--   manaOnly  only worth giving somebody with a mana bar.
--   meleeOnly attack power, of no use to a mage, a warlock or a priest: Blessing
--             of Might. Held back from those three only while "Don't offer
--             Might to mages, warlocks and priests" is on (buff.skipCasters;
--             Core.lua, Castable); anybody who asks for it by name still gets it.
--   partyOnly reaches your party and nobody else.
--   recipientMelee  a physical attack-power shout whose opt-in recipient
--             filter keeps only a tank or a known melee recipient (Core.lua).
--   groupOnly reaches anybody in your party or raid (a raid member in another
--             subgroup too), and nobody outside it: Blessing of Salvation.
--   membersOnly  offered to the members of your party or raid alone, though
--             the game takes any friendly target (target 21): Manners' choice,
--             not the game's (Detect Invisibility, which nobody walking past
--             wants). Castable (Core.lua) holds it to your group as it holds a
--             groupOnly buff, and it reads as "your group only" wherever that
--             is said; groupOnly stays for what the game itself refuses
--             outside your group (tools/audit_ids.py holds groupOnly to target
--             57, and membersOnly to any other).
--   optIn     off until it is switched on, on Who to buff: its key in
--             db.buff.optIn (a sparse set, present is on), where every other
--             buff is on until its key is in db.buff.skip (Core.lua,
--             ns.BuffOff). Detect Invisibility for your group, which few
--             warlocks want handed out; and Shadow Protection, ten minutes
--             of one resistance, on Classic Era, Forever and Burning Crusade.
--   gift      the RP.GIFT pool a favour of it is thanked with where that is not
--             its own key's (Phrases.lua, RP.GiftKey): Detect Invisibility's
--             thanks were written when it was a favour Manners never offered.
--   returnOnly  may be kept for returning a favour and for whoever asks for it
--             by name in chat, as a choice under its switch on Who to buff
--             (buff.keptBack; Core.lua, Castable: opts.owed, opts.asked); not
--             kept, it goes to everybody as any buff does. Unending Breath on
--             Classic Era, Forever and Burning Crusade, where it is a warlock's
--             one buff for others and so cannot be neverAuto as on Mists:
--             water breathing is little use on dry land, but taking it from a
--             warlock left him with nothing to offer anybody else (a report).
--   lowLevel  not written in a set: worked out when the lookups are built, the
--             level the buff's lowest rank is learned at where that is above 11
--             (so somebody of level 1 is out of its reach), on the sets where a
--             cast lands only within ten levels of its rank (`levelGated`).
--   selfCast  cast on yourself, not on them, so the macro takes no target.
--   neverAuto offerable, but never what "Automatic" reaches for.
--   strongest the buff of an exclusive class's list (a paladin's Kings) that
--             "Blessing of Kings first" puts at the head of the walk: offered to
--             everybody before the rest, which stay in their order behind it
--             and are what somebody gets who cannot be given it or already
--             wears it from another paladin (Core.lua, CastableBuffs). Set only
--             where the list does not already begin with it: Mists' does.
--   notSelf   the game will not let you cast it on yourself, so "Myself"
--             (Queue.lua) never offers it to you.
--   neverSelf castable on yourself, but never offered to you by "Myself": a
--             buff you want only for a reason the prompt cannot see (Unending
--             Breath, under water), which would come back every time it ran
--             out, all evening. Offers to others are untouched.
--   alone     lands on its target alone, on a set whose casts on somebody in
--             your party or raid land on every one of them (wideCasts).
--   talent    learned from a talent, so not everybody of the class knows it:
--             "Skip my own class" never skips it (Queue.lua, SelfServed).
--             ns.AskedFor still turns away every ask from your own class,
--             talent or not.
--   groupCast the version one cast puts on a whole party (or, for a paladin,
--             on everybody of one class), as { id, reagent } per rank, highest
--             first. Only the rank the player knows best is ever used, because
--             the macro casts by name and the game picks that rank. Offered in
--             place of single casts by GroupBuffs.lua.
--   oneTarget "only one target at a time", in the client's own text (Earth
--             Shield, Beacon of Light, Oath of Light, Blistering Scales,
--             Symbiosis): a cast on somebody takes yours off the last, so
--             walking everybody would move it from one person to the next.
--             Offered only to a member of your party or raid the game calls a
--             tank (Core.lua, ns.IsTankUnit, as Thorns' Tanks only reads it),
--             and only while none of yours is on anybody in it, you included
--             (Queue.lua, OneTargetHolders): one of yours on a member who is no
--             tank was put there by you and is left there, and the one wearing
--             it is offered its top-up. Never anybody outside your group, as a
--             groupOnly buff (Core.lua, Castable, OnlyReachesGroup; groupOnly
--             itself only where the game says so, target 57), never you
--             (neverSelf), and still
--             anybody in your group who asks for it by name, though not "buff
--             pls" (Requests.lua, AskedFor). On for whoever knows it: each is a
--             talent, rune or specialization spell, and the rule is what keeps
--             it on the tank. A paladin's (Beacon, Oath) is read apart from his
--             blessings, which it neither replaces nor is replaced by (Core.lua,
--             PickBuffFor).
--   notOwnClass  with oneTarget: in place of the tank rule, any member of the
--             group who is not of your class (Symbiosis: "Cannot be cast on
--             other Druids").
--   apartFrom with oneTarget: the key of another of yours for one target at a
--             time that the member wearing it is never offered this one beside
--             (retail's Beacon of Faith and Beacon of Light: Core.lua, Castable).
--   cooldown  a cooldown of its own longer than the global one (Fear Ward): never
--             offered while it cools down (Queue.lua, Affordable; Core.lua,
--             ns.CoolingDown).
--   shoutYards  a shout's own reach where it is not the set's (Season of
--             Discovery's Commanding Shout, 30 yards against Battle Shout's 20):
--             data for tools/audit_ids.py. ShoutReach (Core.lua) already says
--             yes out to 28 or 30 yards for every shout.
--
-- How long each lasts is no field of a buff: it is a table of ids per client, below
-- ("how long each lasts"), which a top-up's lead is worked out from (Core.lua).
--
-- Only buffs worth giving a passer-by are listed: emergency spells (Blessing
-- of Freedom, Protection) and anything that moves somebody (Slow Fall,
-- Levitate, Water Walking) are deliberately absent. Fear Ward is listed for
-- the group's tank only (optIn, oneTarget, cooldown).

local _, ns = ...
local L = ns.L

---------------------------------------------------------------------------
-- vanilla content: Classic Era and WoW Forever (Burning Crusade's set, below,
-- builds on it)
---------------------------------------------------------------------------

-- This data must not move: these are the tables confirmed working in game on
-- Forever, the one client anybody here can test.

-- The reagents the group versions eat, one per cast. The item ids and names
-- were checked against the Forever client's own item data (17020 Arcane
-- Powder, 17021 Wild Berries, 17026 Wild Thornroot, 17029 Sacred Candle, 21177
-- Symbol of Kings; 17028 Holy Candle from its ItemSparse) and against what
-- the reagent vendors there sell to each class. Which rank eats
-- which is Forever's own SpellReagents (build 1.60.1.70532), the same as
-- Classic Era's: two first ranks take the cheaper reagent, Prayer of
-- Fortitude's (learned at 48) a Holy Candle and Gift of the Wild's (50) Wild
-- Berries; every other rank takes the one paired below. GroupBuffs.lua also
-- asks the client whether the spell is usable, which is false without its
-- reagent, so a wrong pairing costs an offer, not a cast. On Forever the
-- account's Legacy perk Reagent Economy (1225503) waives the reagent of every
-- one of these (its class auras 1262636/38/47/50 list them all), and then the
-- client calls the spell usable with none in the bags: GroupBuffs.lua,
-- ReagentWaived.
local ARCANE_POWDER, WILD_BERRIES, WILD_THORNROOT = 17020, 17021, 17026
local SACRED_CANDLE, HOLY_CANDLE, SYMBOL_OF_KINGS = 17029, 17028, 21177

-- A paladin's Greater Blessing, highest rank first: every one of them takes a
-- Symbol of Kings.
local function Greater(...)
	local out = {}
	for i = 1, select("#", ...) do
		out[i] = { id = (select(i, ...)), reagent = SYMBOL_OF_KINGS }
	end
	return out
end

local VANILLA = {
	MAGE = {
		{
			key = "intellect",
			ranks = { 10157, 10156, 1461, 1460, 1459 },
			group = { 23028 },
			manaOnly = true,
			-- Scroll of Intellect I to IV (items 955, 2290, 4419, 10308).
			blockers = { 8096, 8097, 8098, 12176 },
			-- Arcane Brilliance.
			groupCast = { { id = 23028, reagent = ARCANE_POWDER } },
		},
	},

	PRIEST = {
		{
			key = "fortitude",
			ranks = { 10938, 10937, 2791, 1245, 1244, 1243 },
			group = { 21564, 21562 },
			-- Scroll of Stamina I to IV (items 1180, 1711, 4422, 10307).
			blockers = { 8099, 8100, 8101, 12178 },
			-- Prayer of Fortitude: rank 1 a Holy Candle, rank 2 a Sacred one.
			groupCast = { { id = 21564, reagent = SACRED_CANDLE }, { id = 21562, reagent = HOLY_CANDLE } },
		},
		{
			key = "spirit",
			ranks = { 27841, 14819, 14818, 14752 },
			group = { 27681 },
			manaOnly = true,
			talent = true,
			-- Scroll of Spirit I to IV (items 1181, 1712, 4424, 10306).
			blockers = { 8112, 8113, 8114, 12177 },
			-- Prayer of Spirit.
			groupCast = { { id = 27681, reagent = SACRED_CANDLE } },
		},
		{
			key = "shadow",
			ranks = { 10958, 10957, 976 },
			group = { 27683 },
			-- Prayer of Shadow Protection.
			groupCast = { { id = 27683, reagent = SACRED_CANDLE } },
			-- Off until it is switched on (optIn), since the right-buff audit: ten
			-- minutes of resistance to one school, which a priest wants up for the
			-- fights that deal it and nowhere else. On, as it was, it was walked for
			-- the priest, every party member and every passer-by, and came back
			-- every ten minutes. Forever's copy and Burning Crusade's are the same.
			optIn = true,
		},
		-- Issue 99, the owner's request: off until ticked; one tank of your group at
		-- a time; never while it cools down; its favour is thanked with the lines
		-- written for it (gift).
		{ key = "fearward", ranks = { 6346 }, optIn = true, oneTarget = true, neverSelf = true, cooldown = true, gift = "fearward" },
	},

	DRUID = {
		{
			key = "motw",
			-- Not castable in Moonkin Form (SpellShapeshift ShapeshiftExclude): Queue.lua holds the form back.
			shiftsOut = true,
			ranks = { 9885, 9884, 8907, 5234, 6756, 5232, 1126 },
			group = { 21850, 21849 },
			-- Gift of the Wild: each rank its own reagent.
			groupCast = { { id = 21850, reagent = WILD_THORNROOT }, { id = 21849, reagent = WILD_BERRIES } },
		},
		{
			key = "thorns",
			ranks = { 9910, 9756, 8914, 1075, 782, 467 },
			tankChoice = true,
		},
	},

	PALADIN = {
		{
			key = "wisdom",
			ranks = { 25290, 19854, 19853, 19852, 19850, 19742 },
			group = { 25918, 25894 },
			manaOnly = true,
			groupCast = Greater(25918, 25894),
		},
		{
			key = "might",
			meleeOnly = true,
			ranks = { 25291, 19838, 19837, 19836, 19835, 19834, 19740 },
			group = { 25916, 25782 },
			groupCast = Greater(25916, 25782),
		},
		{
			key = "kings",
			ranks = { 20217 },
			group = { 25898 },
			talent = true,
			groupCast = Greater(25898),
			strongest = true,
		},
		{
			key = "salvation",
			ranks = { 1038 },
			group = { 25895 },
			-- "Places a Blessing on the party member": the game refuses it on
			-- anybody outside your party or raid (target 57 in the spell data,
			-- Forever's and Classic Era's alike), where the other blessings
			-- take any friendly target.
			groupOnly = true,
			groupCast = Greater(25895),
		},
		{
			key = "light",
			ranks = { 19979, 19978, 19977 },
			group = { 25890 },
			groupCast = Greater(25890),
		},
		{
			key = "sanctuary",
			ranks = { 20914, 20913, 20912, 20911 },
			group = { 25899 },
			talent = true,
			groupCast = Greater(25899),
		},
	},

	WARLOCK = {
		{
			key = "breath",
			ranks = { 5697 },
			-- A shaman's Water Breathing is the same aura (82, ten minutes):
			-- somebody wearing it needs no Unending Breath, and it on you is
			-- a favour like any other.
			group = { 131 },
			-- Water breathing is nothing to be reminded of on dry land, and a
			-- ten-minute buff on yourself would come back all evening, ahead
			-- of your Demon Skin or Armor.
			neverSelf = true,
			switchable = true,
			-- And nothing anybody on dry land wants handed to them: kept for a
			-- favour returned (it is all a warlock has to return one with) and
			-- for whoever asks for it by name. Until the right-buff audit it was
			-- walked for every party member and passer-by, every ten minutes.
			returnOnly = true,
		},
		-- Detect Invisibility for your group (asked for on CurseForge by a player
		-- on Forever): Lesser at 26, plain at 38, Greater at 50 (SpellLevels and
		-- SkillLineAbility 354, Classic Era 1.15.9.70003 and Forever
		-- 1.60.1.70790), ten minutes. The spell takes any friendly target
		-- (SpellEffect target 21), so it is not groupOnly; Manners offers it to
		-- the members of your party or raid alone (membersOnly), never to a
		-- passer-by, and only once it is switched on (optIn). Never offered to you
		-- through this (neverSelf): your own family below (detectinvis) reminds
		-- you of it on yourself. Its favour is thanked with the lines written for
		-- it before it was offered (gift).
		{
			key = "detectgroup",
			ranks = { 11743, 2970, 132 },
			membersOnly = true,
			optIn = true,
			neverSelf = true,
			gift = "detectinvis",
		},
	},

	-- Battle Shout is cast on yourself and reaches the party, so it has no
	-- target. Still the courteous thing a warrior can offer back.
	WARRIOR = {
		{
			key = "battleshout",
			ranks = { 25289, 11551, 11550, 11549, 6192, 5242, 6673 },
			selfCast = true,
			partyOnly = true,
			recipientMelee = true,
		},
	},
}

-- Season of Discovery's runes for somebody else (1.11.11), each the Classic Era
-- client's own id for every realm (wago.tools, build 1.15.9.70003), as Fel Armor
-- is below. Every one is held to the one rule its spell text asks for.
do
	-- Earth Shield (408514): ten minutes, nine charges (SpellMisc DurationIndex,
	-- SpellAuraOptions ProcCharges 9), on target 21, any ally; SkillLineAbility
	-- 374, class mask 64, AcquireMethod 3, as the rune Water Shield (408510).
	-- "Earth Shield can only be placed on one target at a time." A shaman's one
	-- buff for others, so it has its switch on Who to buff (switchable).
	VANILLA.SHAMAN = {
		{ key = "earthshieldtank", ranks = { 408514 }, oneTarget = true, neverSelf = true,
			talent = true, switchable = true },
	}
	-- Beacon of Light (407613): an hour, on target 57, a member of your party or
	-- raid; SkillLineAbility 594, class mask 2, AcquireMethod 3. "Only one target
	-- can be the Beacon of Light at a time." Last, after the blessings.
	VANILLA.PALADIN[#VANILLA.PALADIN + 1] = { key = "beacon", ranks = { 407613 }, oneTarget = true,
		groupOnly = true, neverSelf = true, talent = true }
	-- Commanding Shout (403215): five minutes, MOD_STAT (aura 29) on Stamina
	-- (EffectMiscValue 2) for the caster's party (target 20) within 30 yards
	-- (SpellRadius 10, so shoutYards); SkillLineAbility 257, class mask 1. Battle Shout is
	-- attack power (aura 99) on the same target: two stats, and nothing in the
	-- data makes the two exclusive, so a party wears both, as on Burning
	-- Crusade, whose commandingshout this is the shape of. After Battle Shout,
	-- so Automatic gives that first. A rune, so `talent`: Skip my own class never
	-- skips it (a shout is never skipped anyway).
	VANILLA.WARRIOR[#VANILLA.WARRIOR + 1] = { key = "commandingshout", ranks = { 403215 }, selfCast = true,
		partyOnly = true, talent = true, shoutYards = 30 }
end

-- Spirit of the Alpha (1.11.11), the shaman's boots rune (Engrave Boots, 410103):
-- thirty minutes of +45% threat (SpellMisc DurationIndex 30, SpellEffect aura 10
-- misc 127) on target 21, any ally; SkillLineAbility 373, class mask 64,
-- AcquireMethod 3 (wago.tools, Classic Era 1.15.9.70003). "Limit 1 target", so it
-- goes to the tank by the rule Earth Shield's does (oneTarget), after Earth
-- Shield. Cast on somebody else it gives the shaman Loyal Beta (443320); a shaman
-- who tanks puts it on himself, which is his own (SHAMAN's spiritofthealpha,
-- below), never this. Forever 1.60.1.70790 has the spell and no trait for it, as
-- for Earth Shield, so it is taken out of Forever's set with the other runes.
do
	VANILLA.SHAMAN[#VANILLA.SHAMAN + 1] = { key = "spiritofthealpha", ranks = { 408696 }, oneTarget = true,
		neverSelf = true, talent = true }
end

---------------------------------------------------------------------------
-- weapon enhancements: poisons, stones, oils and lures
---------------------------------------------------------------------------

-- What goes on a weapon from the bags and wears off: a rogue's poisons, a
-- sharpening stone or a weightstone, a wizard or mana oil, a fishing lure on a
-- pole. On the clients that have them as items (Classic Era, Burning Crusade,
-- Mists and Forever) each is one of your own buffs of a kind apart from the
-- spells: an item, as a mage's scroll is, used with /use item:<id> and aimed at
-- the hand with /use 16 or /use 17 in the same press (Prompt/Macro.lua), and
-- "up" when that hand carries an enchant (Core.lua, ReadImbue). Classic Era,
-- Burning Crusade and Mists give one temporary enchant to a hand, whichever
-- made it, so any one counts and no other kind is asked for over it. WoW
-- Forever's client lists every enchant on a hand with its kind
-- (Enum.ItemEnchantType) and keeps one of each kind on a hand at once: a
-- shaman's Rockbiter Weapon is an Imbue and a wizard oil a Temporary
-- enchant, and both stay on. So there a family is up only when its hand
-- carries an enchant of its own kind (`enchantKind`, below). Mists and retail
-- give a rogue's poisons as spells instead (MISTS_OWN and MAINLINE_SET,
-- below).
--
-- A family is one kind of enhancement for one hand: Poison for the main hand
-- and again for the off hand, each with a pick of its own, since a rogue keeps
-- one poison on each. Beside the fields of the scroll families (below), with
-- `scroll` set because its spells are items:
--
--   enhance   a weapon enhancement: read per hand, never from an aura
--   kind      poison, stone, oil or lure
--   slot      the hand it is for, as an inventory slot: 16 main, 17 off
--   only      the one class it is offered to (a rogue's poisons); every
--             class carrying one of its items otherwise
--   enchantKind  what the family's enchants are listed as, where the spells
--             below do not say otherwise (the field of the same name)
--
-- and per spell, one for each item, best first (a stone made for any weapon
-- first, then by rank): the order Automatic falls back on and breaks a tie
-- by, since it ranks an oil, a lure and a warlock's stone by worth (Core.lua,
-- Best; `ranked` on the family, `oilKind` and `tier`, `bonus`, `school` and
-- `power` on the spell) and keeps a poison's kind on its hand (`byLine`,
-- `line`):
--
--   item      the item id
--   level     the level it asks to be used at (ItemSparse RequiredLevel)
--   fishing   a lure's: the Fishing skill it asks for (ItemSparse
--             RequiredSkill 356, RequiredSkillRank), where it asks for any;
--             a lure above yours is not offered (Core.lua, ScrollReady)
--   enchant   the enchant it makes (SpellItemEnchantment), which says which
--             of them is on the weapon, and so what a top-up would be
--   ranks     { the spell its use casts }, which settles the press
--   fits      the weapons it fits, as the use spell's SpellEquippedItems
--             subclass mask: one bit per kind of weapon (Core.lua, Fits)
--   since     the first build of the client that has the item, where it is
--             newer than the build the other data was read from
--   enchantKind  Forever only, on the spell where it is not its family's: how
--             that client lists the enchant the item makes, "imbue" or
--             "temporary". It is the use spell's SpellEffect: 360 an imbue,
--             54 a temporary enchant (wago.tools, 1.60.1.70532, where the
--             `since` items exist; tools/audit_ids.py holds every one to it). Poisons are imbues, as are the mage's scrolls
--             and a shaman's Rockbiter, Flametongue, Frostbrand and Windfury
--             Weapon (the same effect, 360); stones, oils and lures are
--             temporary enchants. Season of Discovery's five poisons
--             (Atrophic, Numbing, Sebacious, Occult I and II) are the
--             exception, effect 54. Left out on every other client, which
--             read the one enchant a hand has (Core.lua, ReadImbue)
--
-- A wizard or mana oil's own data names inventory types (weapon, two-hand,
-- main hand, off hand) where the rest name kinds of weapon, which would take
-- a fishing pole as well; a pole has lures of its own, so an oil is held to
-- every melee weapon (MELEE). A warlock's firestones and spellstones are
-- Forever's alone (warlockstone, below): held in the off hand on Classic Era and
-- Burning Crusade (InventoryType 23 and 28), which puts nothing on a weapon.
-- Left out: the items made for one use (Scourgebane,
-- Bloodboil Poison, Season of Discovery's cleaning cloth and repellent), the
-- coatings that go on a shield (Season of Discovery), the fishing hats, items
-- for the ranged slot, and the placeholders and tests the data still carries
-- (tools/audit_ids.py names every one of them with --notes). A wrong id costs
-- the reminder for that item and never a nag, as everywhere in this file: an
-- item is offered only when the bags hold one.
--
-- The ids are each client's own (ItemSparse, ItemEffect, SpellEffect,
-- SpellEquippedItems and SpellItemEnchantment from wago.tools: Classic Era
-- 1.15.9.70003, Burning Crusade 2.5.6.69795, Mists 5.5.4.70032, Forever
-- 1.60.1.70532), and tools/audit_ids.py holds every one to them. Forever
-- 1.60.1.70450 added three (287978-287980, a lower-level Rough Sharpening
-- Stone, Lesser Wizard Oil and Elemental Sharpening Stone that make the
-- enchants the older items do), marked `since`.
local ENHANCEMENTS, AddEnhancements = {}, nil
do
	-- SpellEquippedItems' subclass masks: one bit per weapon subclass (0 axe,
	-- 1 two-hand axe, 4 mace, 5 two-hand mace, 6 polearm, 7 sword, 8 two-hand
	-- sword, 10 staff, 13 fist weapon, 15 dagger, 17 spear, 20 fishing pole).
	local BLADED = 33219  -- axes, polearms, swords, daggers: a sharpening stone's
	local BLUNT = 9264    -- maces, staves, fist weapons: a weightstone's
	local EITHER = 42483  -- both of those: the elemental stone's
	local MELEE = 173555  -- every melee weapon: a poison's, and what an oil is held to
	local POLE = 1048576  -- a fishing pole: a lure's
	-- The kinds Forever lists an enchant as (`enchantKind`).
	local IMBUE, TEMPORARY = "imbue", "temporary"
	-- The Consecrated stone's own: every melee weapon but a spear, the druid's
	-- claws and a fishing pole besides (bits 11, 12 and 20).
	local CONSECRATED = 1097203
	-- Mists' elemental stone, which no mace or staff takes there.
	local ELEMENTAL_MISTS = 41411

	-- The kinds, in the order a class is reminded of them. A lure is for a pole,
	-- which is a main-hand weapon alone.
	local KINDS = {
		{ kind = "poison", label = L["Poison"], only = "ROGUE" },
		-- A warlock's Firestone or Spellstone (Forever), one family for both: each
		-- is an Imbue, and a hand holds one imbue at a time. The main hand alone:
		-- their use spells name one-hand, two-hand and main-hand weapons
		-- (SpellEquippedItems inventory types 13, 17 and 21), never an off-hand one.
		{ kind = "warlockstone", label = L["Firestone or Spellstone"], only = "WARLOCK", mainHand = true },
		{ kind = "stone", label = L["Sharpening stone or weightstone"] },
		{ kind = "oil", label = L["Oil"] },
		{ kind = "lure", label = L["Fishing lure"], mainHand = true },
	}
	local HANDS = { { slot = 16, name = "main", suffix = "m" }, { slot = 17, name = "off", suffix = "o" } }

	-- What Automatic weighs (Core.lua, Best), copied onto each row by Families
	-- below; the rows themselves stay as each client's data gives them.
	-- An oil by the enchant it makes: { kind, tier }. A wizard oil serves a
	-- caster (and a healer after a mana oil), a mana oil a healer, Frost and
	-- Shadow Oil a fighter; the tier is the level of the enchant's oil, so a
	-- stronger one wins inside its kind (Lesser Wizard Oil's two items make
	-- the one enchant, 2626). Blessed Wizard Oil (Undead alone), Blackfathom
	-- Mana Oil and the Weapon Coatings are untagged: last for every role.
	local OIL = {
		[2623] = { "wizard", 5 }, [2626] = { "wizard", 30 }, [2627] = { "wizard", 40 }, [2628] = { "wizard", 45 },
		[2678] = { "wizard", 58 },
		[2624] = { "mana", 20 }, [2625] = { "mana", 40 }, [2629] = { "mana", 45 }, [2677] = { "mana", 52 },
		[3298] = { "mana", 72 },
		[26] = { "proc", 24 }, [25] = { "proc", 24 },
	}
	-- A lure by its enchant: the Fishing it adds. Automatic takes the strongest
	-- your Fishing allows, whatever its minutes.
	local LURE = { [263] = 25, [264] = 50, [265] = 75, [266] = 100, [3868] = 100, [4225] = 150,
		[4264] = 15, [8773] = 60 }
	-- A warlock's stone by item (Forever): its school and its rank's power.
	local STONE_SCHOOL = {
		[13701] = { "fire", 21 }, [13700] = { "fire", 17 }, [13699] = { "fire", 14 }, [1254] = { "fire", 10 },
		[13603] = { "shadow", 21 }, [13602] = { "shadow", 17 }, [5522] = { "shadow", 14 },
	}
	-- A rogue's poison by item: its kind, so Automatic keeps the kind last on a
	-- hand and takes its best rank (the rows are best first within a kind).
	local POISON_LINE = {}
	for line, items in pairs({
		instant = { 21927, 8928, 8927, 8926, 6950, 6949, 6947 },
		deadly = { 22054, 22053, 20844, 8985, 8984, 2893, 2892 },
		wound = { 22055, 10922, 10921, 10920, 10918 },
		crippling = { 3776, 3775 },
		numbing = { 9186, 6951, 5237 },
		anesthetic = { 21835 },
		toxin = { 5654 },
		occult = { 234444, 226374 },
		atrophic = { 217347 },
		numbingsod = { 217346 },
		sebacious = { 217345 },
	}) do
		for _, item in ipairs(items) do POISON_LINE[item] = line end
	end

	-- One client's families from its rows: { kind = { { item, level, enchant,
	-- use spell, fits [, since] [, enchantKind = ...] }, ... } }, best first as
	-- a fallback and tie-break: Automatic ranks by worth (Core.lua, Best).
	-- `kinds` is { kind = enchantKind }, for a client that lists the kind of
	-- each enchant (Forever); a row names its own `enchantKind` where its item
	-- is not of its family's.
	local function Families(rows, kinds)
		local out = {}
		for _, kind in ipairs(KINDS) do
			for _, hand in ipairs(HANDS) do
				local list = rows[kind.kind]
				if list and not (kind.mainHand and hand.slot ~= 16) then
					local spells = {}
					for i, row in ipairs(list) do
						-- The key is unique across every client's tables (the pick
						-- and the memory of the one last used are filed by it).
						spells[i] = { key = "w" .. row[1] .. hand.suffix, item = row[1], level = row[2], fishing = row.fishing,
							enchant = row[3], ranks = { row[4] }, fits = row[5], since = row[6],
							enchantKind = kinds and (row.enchantKind or kinds[kind.kind]) or nil }
					end
					-- What Automatic weighs, from the side tables above.
					for _, spell in ipairs(spells) do
						local oil = kind.kind == "oil" and OIL[spell.enchant]
						if oil then spell.oilKind, spell.tier = oil[1], oil[2] end
						if kind.kind == "lure" then spell.bonus = LURE[spell.enchant] end
						local stone = kind.kind == "warlockstone" and STONE_SCHOOL[spell.item]
						if stone then spell.school, spell.power = stone[1], stone[2] end
						if kind.kind == "poison" then spell.line = POISON_LINE[spell.item] end
					end
					out[#out + 1] = {
						key = kind.kind .. (kind.mainHand and "" or hand.name),
						label = kind.label, kind = kind.kind, slot = hand.slot, only = kind.only,
						scroll = true, enhance = true, still = true, spells = spells,
						enchantKind = kinds and kinds[kind.kind] or nil,
					}
					-- Automatic ranks an oil, a lure and a warlock's stone by worth,
					-- and keeps a poison's kind per hand (Core.lua, AutoAnswer).
					local made = out[#out]
					made.ranked = kind.kind == "oil" or kind.kind == "lure" or kind.kind == "warlockstone" or nil
					made.byLine = kind.kind == "poison" or nil
				end
			end
		end
		return out
	end

	-- The families for this class, ahead of tracking, which every list ends on.
	AddEnhancements = function(list, class, families)
		local at = #list + 1
		for i, family in ipairs(list) do
			if family.tracking then at = i break end
		end
		for _, family in ipairs(families) do
			if not family.only or family.only == class then
				table.insert(list, at, family)
				at = at + 1
			end
		end
	end

	-- Classic Era 1.15.9.70003: the vanilla items, and Season of Discovery's
	-- (the Blackfathom stone and mana oil, the poisons at 54 and 60), whose ids
	-- the client carries for every realm. A poison is a rogue's alone.
	local VANILLA_ROWS = {
		poison = {
			{ 8928, 60, 625, 11340, MELEE }, -- Instant Poison VI
			{ 8927, 52, 624, 11339, MELEE }, -- Instant Poison V
			{ 8926, 44, 623, 11338, MELEE }, -- Instant Poison IV
			{ 6950, 36, 325, 8688, MELEE }, -- Instant Poison III
			{ 6949, 28, 324, 8686, MELEE }, -- Instant Poison II
			{ 6947, 20, 323, 8679, MELEE }, -- Instant Poison
			{ 20844, 60, 2630, 25351, MELEE }, -- Deadly Poison V
			{ 8985, 54, 627, 11356, MELEE }, -- Deadly Poison IV
			{ 8984, 46, 626, 11355, MELEE }, -- Deadly Poison III
			{ 2893, 38, 8, 2824, MELEE }, -- Deadly Poison II
			{ 2892, 30, 7, 2823, MELEE }, -- Deadly Poison
			{ 10922, 56, 706, 13227, MELEE }, -- Wound Poison IV
			{ 10921, 48, 705, 13226, MELEE }, -- Wound Poison III
			{ 10920, 40, 704, 13225, MELEE }, -- Wound Poison II
			{ 10918, 32, 703, 13219, MELEE }, -- Wound Poison
			{ 3776, 50, 603, 11202, MELEE }, -- Crippling Poison II
			{ 3775, 20, 22, 3408, MELEE }, -- Crippling Poison
			{ 9186, 52, 643, 11399, MELEE }, -- Mind-numbing Poison III
			{ 6951, 38, 23, 8693, MELEE }, -- Mind-numbing Poison II
			{ 5237, 24, 35, 5761, MELEE }, -- Mind-numbing Poison
			{ 5654, 24, 42, 6650, MELEE }, -- Instant Toxin
			{ 234444, 60, 7651, 1214171, MELEE }, -- Occult Poison II
			{ 226374, 54, 7542, 458821, MELEE }, -- Occult Poison I
			{ 217347, 60, 7256, 439465, MELEE }, -- Atrophic Poison
			{ 217346, 60, 7255, 439464, MELEE }, -- Numbing Poison
			{ 217345, 60, 7254, 439462, MELEE }, -- Sebacious Poison
		},
		stone = {
			{ 18262, 50, 2506, 22756, EITHER }, -- Elemental Sharpening Stone
			{ 12404, 35, 1643, 16138, BLADED }, -- Dense Sharpening Stone
			{ 12643, 35, 1703, 16622, BLUNT }, -- Dense Weightstone
			{ 7964, 25, 483, 9900, BLADED }, -- Solid Sharpening Stone
			{ 7965, 25, 484, 9903, BLUNT }, -- Solid Weightstone
			{ 2871, 15, 14, 2830, BLADED }, -- Heavy Sharpening Stone
			{ 3241, 15, 21, 3114, BLUNT }, -- Heavy Weightstone
			{ 2863, 5, 13, 2829, BLADED }, -- Coarse Sharpening Stone
			{ 3240, 5, 20, 3113, BLUNT }, -- Coarse Weightstone
			{ 2862, 1, 40, 2828, BLADED }, -- Rough Sharpening Stone
			{ 3239, 1, 19, 3112, BLUNT }, -- Rough Weightstone
			{ 23122, 50, 2684, 28891, CONSECRATED }, -- Consecrated Sharpening Stone
			{ 211845, 0, 7098, 430392, EITHER }, -- Blackfathom Sharpening Stone
		},
		oil = {
			{ 20749, 45, 2628, 25122, MELEE }, -- Brilliant Wizard Oil
			{ 20748, 45, 2629, 25123, MELEE }, -- Brilliant Mana Oil
			{ 20750, 40, 2627, 25121, MELEE }, -- Wizard Oil
			{ 20747, 40, 2625, 25120, MELEE }, -- Lesser Mana Oil
			{ 20746, 30, 2626, 25119, MELEE }, -- Lesser Wizard Oil
			{ 20745, 20, 2624, 25118, MELEE }, -- Minor Mana Oil
			{ 211848, 25, 7099, 430585, EITHER }, -- Blackfathom Mana Oil
			{ 20744, 5, 2623, 25117, MELEE }, -- Minor Wizard Oil
			{ 23123, 50, 2685, 28898, MELEE }, -- Blessed Wizard Oil
			{ 3829, 30, 26, 3595, MELEE }, -- Frost Oil
			{ 3824, 24, 25, 3594, MELEE }, -- Shadow Oil
		},
		lure = {
			{ 6532, 0, 265, 8090, POLE, fishing = 100 }, -- Bright Baubles
			{ 6533, 0, 266, 8089, POLE, fishing = 100 }, -- Aquadynamic Fish Attractor
			{ 7307, 0, 265, 9092, POLE, fishing = 100 }, -- Flesh Eating Worm
			{ 6530, 0, 264, 8088, POLE, fishing = 50 }, -- Nightcrawlers
			{ 6811, 0, 264, 8532, POLE, fishing = 50 }, -- Aquadynamic Fish Lens
			{ 6529, 0, 263, 8087, POLE }, -- Shiny Bauble
		},
	}

	-- Burning Crusade 2.5.6.69795: the vanilla items with the ranks and the
	-- stones, oils and poisons it added (Adamantite and Fel, Superior, Anesthetic,
	-- the seventh Instant and Deadly Poison, the Blessed and Righteous Weapon
	-- Coatings at 70). No Season of Discovery items.
	local TBC_ROWS = {
		poison = {
			{ 21927, 68, 2641, 26891, MELEE }, -- Instant Poison VII
			{ 8928, 60, 625, 11340, MELEE }, -- Instant Poison VI
			{ 8927, 52, 624, 11339, MELEE }, -- Instant Poison V
			{ 8926, 44, 623, 11338, MELEE }, -- Instant Poison IV
			{ 6950, 36, 325, 8688, MELEE }, -- Instant Poison III
			{ 6949, 28, 324, 8686, MELEE }, -- Instant Poison II
			{ 6947, 20, 323, 8679, MELEE }, -- Instant Poison
			{ 22054, 70, 2643, 27186, MELEE }, -- Deadly Poison VII
			{ 22053, 62, 2642, 26967, MELEE }, -- Deadly Poison VI
			{ 20844, 60, 2630, 25351, MELEE }, -- Deadly Poison V
			{ 8985, 54, 627, 11356, MELEE }, -- Deadly Poison IV
			{ 8984, 46, 626, 11355, MELEE }, -- Deadly Poison III
			{ 2893, 38, 8, 2824, MELEE }, -- Deadly Poison II
			{ 2892, 30, 7, 2823, MELEE }, -- Deadly Poison
			{ 22055, 64, 2644, 27188, MELEE }, -- Wound Poison V
			{ 10922, 56, 706, 13227, MELEE }, -- Wound Poison IV
			{ 10921, 48, 705, 13226, MELEE }, -- Wound Poison III
			{ 10920, 40, 704, 13225, MELEE }, -- Wound Poison II
			{ 10918, 32, 703, 13219, MELEE }, -- Wound Poison
			{ 3776, 50, 603, 11202, MELEE }, -- Crippling Poison II
			{ 3775, 20, 22, 3408, MELEE }, -- Crippling Poison
			{ 9186, 52, 643, 11399, MELEE }, -- Mind-numbing Poison III
			{ 6951, 38, 23, 8693, MELEE }, -- Mind-numbing Poison II
			{ 5237, 24, 35, 5761, MELEE }, -- Mind-numbing Poison
			{ 21835, 68, 2640, 26785, MELEE }, -- Anesthetic Poison
			{ 5654, 24, 42, 6650, MELEE }, -- Instant Toxin
		},
		stone = {
			{ 23529, 60, 2713, 29453, BLADED }, -- Adamantite Sharpening Stone
			{ 28421, 60, 2955, 34340, BLUNT }, -- Adamantite Weightstone
			{ 18262, 50, 2506, 22756, EITHER }, -- Elemental Sharpening Stone
			{ 23528, 50, 2712, 29452, BLADED }, -- Fel Sharpening Stone
			{ 28420, 50, 2954, 34339, BLUNT }, -- Fel Weightstone
			{ 12404, 35, 1643, 16138, BLADED }, -- Dense Sharpening Stone
			{ 12643, 35, 1703, 16622, BLUNT }, -- Dense Weightstone
			{ 7964, 25, 483, 9900, BLADED }, -- Solid Sharpening Stone
			{ 7965, 25, 484, 9903, BLUNT }, -- Solid Weightstone
			{ 2871, 15, 14, 2830, BLADED }, -- Heavy Sharpening Stone
			{ 3241, 15, 21, 3114, BLUNT }, -- Heavy Weightstone
			{ 2863, 5, 13, 2829, BLADED }, -- Coarse Sharpening Stone
			{ 3240, 5, 20, 3113, BLUNT }, -- Coarse Weightstone
			{ 2862, 1, 40, 2828, BLADED }, -- Rough Sharpening Stone
			{ 3239, 1, 19, 3112, BLUNT }, -- Rough Weightstone
			{ 23122, 50, 2684, 28891, CONSECRATED }, -- Consecrated Sharpening Stone
		},
		oil = {
			{ 22522, 58, 2678, 28017, MELEE }, -- Superior Wizard Oil
			{ 22521, 52, 2677, 28013, MELEE }, -- Superior Mana Oil
			{ 20749, 45, 2628, 25122, MELEE }, -- Brilliant Wizard Oil
			{ 20748, 45, 2629, 25123, MELEE }, -- Brilliant Mana Oil
			{ 20750, 40, 2627, 25121, MELEE }, -- Wizard Oil
			{ 20747, 40, 2625, 25120, MELEE }, -- Lesser Mana Oil
			{ 20746, 30, 2626, 25119, MELEE }, -- Lesser Wizard Oil
			{ 20745, 20, 2624, 25118, MELEE }, -- Minor Mana Oil
			{ 20744, 5, 2623, 25117, MELEE }, -- Minor Wizard Oil
			{ 34538, 70, 3265, 45395, MELEE }, -- Blessed Weapon Coating
			{ 34539, 70, 3266, 45397, MELEE }, -- Righteous Weapon Coating
			{ 23123, 50, 2685, 28898, MELEE }, -- Blessed Wizard Oil
			{ 3829, 30, 26, 3595, MELEE }, -- Frost Oil
			{ 3824, 24, 25, 3594, MELEE }, -- Shadow Oil
		},
		lure = {
			{ 6532, 0, 265, 8090, POLE, fishing = 100 }, -- Bright Baubles
			{ 6533, 0, 266, 8089, POLE, fishing = 100 }, -- Aquadynamic Fish Attractor
			{ 7307, 0, 265, 9092, POLE, fishing = 100 }, -- Flesh Eating Worm
			{ 34861, 0, 266, 45731, POLE, fishing = 100 }, -- Sharpened Fish Hook
			{ 6530, 0, 264, 8088, POLE, fishing = 50 }, -- Nightcrawlers
			{ 6811, 0, 264, 8532, POLE, fishing = 50 }, -- Aquadynamic Fish Lens
			{ 6529, 0, 263, 8087, POLE }, -- Shiny Bauble
		},
	}

	-- WoW Forever 1.60.1.70532: Classic Era's items and its own, among them the
	-- three marked `since` that 1.60.1.70450 added. Its classic poisons use the
	-- spell effect the scrolls do (SpellEffect 360) where the rest use 54, so the
	-- client lists them as an Imbue and the rest as a Temporary enchant, and a
	-- hand holds one of each (CAMELOT_KINDS, and the row's own `enchantKind` for
	-- Season of Discovery's five poisons, which are 54 like the stones and oils:
	-- Core.lua, ReadImbue).
	local CAMELOT_KINDS = { poison = IMBUE, stone = TEMPORARY, oil = TEMPORARY, lure = TEMPORARY }
	-- A warlock's firestones and spellstones are an Imbue, as a poison is (below).
	CAMELOT_KINDS.warlockstone = IMBUE
	local CAMELOT_ROWS = {
		-- A warlock's firestones and spellstones (1.60.1.70790): on-use items here
		-- (InventoryType 0, ItemEffect TriggerType 0) whose use is SpellEffect 360,
		-- an Imbue like a poison's, two hours (SpellItemEnchantment Duration 7200),
		-- on a weapon of inventory type one-hand, two-hand or main hand
		-- (SpellEquippedItems class 2, subclass mask 0), so held to every melee
		-- weapon as an oil is. ItemSparse asks no level of any of them (the
		-- spells that make them are SpellLevels 28, 36, 46 and 56 for the
		-- firestones and 36, 48 and 60 for the spellstones, and only a warlock
		-- makes them: `makestone`, below). Best first, rank by
		-- rank, a firestone ahead of a spellstone of its rank; Automatic takes
		-- the kind your talents favour, else table order (STONE_SCHOOL, above).
		warlockstone = {
			{ 13701, 0, 1825, 17949, MELEE }, -- Major Firestone
			{ 13603, 0, 8061, 1237159, MELEE }, -- Major Spellstone
			{ 13700, 0, 1824, 17947, MELEE }, -- Greater Firestone
			{ 13602, 0, 8060, 1237156, MELEE }, -- Greater Spellstone
			{ 13699, 0, 1823, 17945, MELEE }, -- Firestone
			{ 5522, 0, 8059, 1237152, MELEE }, -- Spellstone
			{ 1254, 0, 1803, 758, MELEE }, -- Lesser Firestone
		},
		poison = {
			{ 8928, 60, 625, 11340, MELEE }, -- Instant Poison VI
			{ 8927, 52, 624, 11339, MELEE }, -- Instant Poison V
			{ 8926, 44, 623, 11338, MELEE }, -- Instant Poison IV
			{ 6950, 36, 325, 8688, MELEE }, -- Instant Poison III
			{ 6949, 28, 324, 8686, MELEE }, -- Instant Poison II
			{ 6947, 20, 323, 8679, MELEE }, -- Instant Poison
			{ 20844, 60, 2630, 25351, MELEE }, -- Deadly Poison V
			{ 8985, 54, 627, 11356, MELEE }, -- Deadly Poison IV
			{ 8984, 46, 626, 11355, MELEE }, -- Deadly Poison III
			{ 2893, 38, 8, 2824, MELEE }, -- Deadly Poison II
			{ 2892, 30, 7, 2823, MELEE }, -- Deadly Poison
			{ 10922, 56, 706, 13227, MELEE }, -- Wound Poison IV
			{ 10921, 48, 705, 13226, MELEE }, -- Wound Poison III
			{ 10920, 40, 704, 13225, MELEE }, -- Wound Poison II
			{ 10918, 32, 703, 13219, MELEE }, -- Wound Poison
			{ 3776, 50, 603, 11202, MELEE }, -- Crippling Poison II
			{ 3775, 20, 22, 3408, MELEE }, -- Crippling Poison
			{ 9186, 52, 643, 11399, MELEE }, -- Mind-numbing Poison III
			{ 6951, 38, 23, 8693, MELEE }, -- Mind-numbing Poison II
			{ 5237, 24, 35, 5761, MELEE }, -- Mind-numbing Poison
			{ 5654, 24, 42, 6650, MELEE }, -- Instant Toxin
			{ 234444, 60, 7651, 1214171, MELEE, enchantKind = TEMPORARY }, -- Occult Poison II
			{ 226374, 54, 7542, 458821, MELEE, enchantKind = TEMPORARY }, -- Occult Poison I
			{ 217347, 60, 7256, 439465, MELEE, enchantKind = TEMPORARY }, -- Atrophic Poison
			{ 217346, 60, 7255, 439464, MELEE, enchantKind = TEMPORARY }, -- Numbing Poison
			{ 217345, 60, 7254, 439462, MELEE, enchantKind = TEMPORARY }, -- Sebacious Poison
		},
		stone = {
			{ 18262, 50, 2506, 22756, EITHER }, -- Elemental Sharpening Stone
			{ 287980, 1, 2506, 22756, EITHER, 70450 }, -- Elemental Sharpening Stone
			{ 12404, 35, 1643, 16138, BLADED }, -- Dense Sharpening Stone
			{ 12643, 35, 1703, 16622, BLUNT }, -- Dense Weightstone
			{ 7964, 25, 483, 9900, BLADED }, -- Solid Sharpening Stone
			{ 7965, 25, 484, 9903, BLUNT }, -- Solid Weightstone
			{ 2871, 15, 14, 2830, BLADED }, -- Heavy Sharpening Stone
			{ 3241, 15, 21, 3114, BLUNT }, -- Heavy Weightstone
			{ 2863, 5, 13, 2829, BLADED }, -- Coarse Sharpening Stone
			{ 3240, 5, 20, 3113, BLUNT }, -- Coarse Weightstone
			{ 2862, 1, 40, 2828, BLADED }, -- Rough Sharpening Stone
			{ 287978, 1, 40, 2828, BLADED, 70450 }, -- Rough Sharpening Stone
			{ 3239, 1, 19, 3112, BLUNT }, -- Rough Weightstone
			{ 23122, 50, 2684, 28891, CONSECRATED }, -- Consecrated Sharpening Stone
			{ 211845, 0, 7098, 430392, EITHER }, -- Blackfathom Sharpening Stone
		},
		oil = {
			{ 20749, 45, 2628, 25122, MELEE }, -- Brilliant Wizard Oil
			{ 20748, 45, 2629, 25123, MELEE }, -- Brilliant Mana Oil
			{ 20750, 40, 2627, 25121, MELEE }, -- Wizard Oil
			{ 20747, 40, 2625, 25120, MELEE }, -- Lesser Mana Oil
			{ 20746, 30, 2626, 25119, MELEE }, -- Lesser Wizard Oil
			{ 287979, 1, 2626, 25119, MELEE, 70450 }, -- Lesser Wizard Oil
			{ 20745, 20, 2624, 25118, MELEE }, -- Minor Mana Oil
			{ 20744, 5, 2623, 25117, MELEE }, -- Minor Wizard Oil
			{ 23123, 50, 2685, 28898, MELEE }, -- Blessed Wizard Oil
			{ 3829, 30, 26, 3595, MELEE }, -- Frost Oil
			{ 3824, 24, 25, 3594, MELEE }, -- Shadow Oil
		},
		lure = {
			{ 291005, 0, 8773, 1331725, POLE, 71091, fishing = 50 }, -- Camper's Lure
			{ 6532, 0, 265, 8090, POLE, fishing = 100 }, -- Bright Baubles
			{ 6533, 0, 266, 8089, POLE, fishing = 100 }, -- Aquadynamic Fish Attractor
			{ 7307, 0, 265, 9092, POLE, fishing = 100 }, -- Flesh Eating Worm
			{ 6530, 0, 264, 8088, POLE, fishing = 50 }, -- Nightcrawlers
			{ 6811, 0, 264, 8532, POLE, fishing = 50 }, -- Aquadynamic Fish Lens
			{ 6529, 0, 263, 8087, POLE }, -- Shiny Bauble
			{ 268880, 0, 263, 8087, POLE }, -- "Secret" Bait
		},
	}

	-- Mists of Pandaria Classic 5.5.4.70032: the stones, weightstones and oils
	-- the client still has as items (their data is each of the earlier clients',
	-- with Mists' own subclass and inventory masks), and the lures, of which
	-- there are more than before. Its poisons are spells (MISTS_OWN, below).
	local MISTS_ROWS = {
		stone = {
			{ 23529, 60, 2713, 29453, BLADED }, -- Adamantite Sharpening Stone
			{ 28421, 60, 2955, 34340, BLUNT }, -- Adamantite Weightstone
			{ 18262, 50, 2506, 22756, ELEMENTAL_MISTS }, -- Elemental Sharpening Stone
			{ 23528, 50, 2712, 29452, BLADED }, -- Fel Sharpening Stone
			{ 28420, 50, 2954, 34339, BLUNT }, -- Fel Weightstone
			{ 12404, 35, 1643, 16138, BLADED }, -- Dense Sharpening Stone
			{ 12643, 35, 1703, 16622, BLUNT }, -- Dense Weightstone
			{ 7964, 25, 483, 9900, BLADED }, -- Solid Sharpening Stone
			{ 7965, 25, 484, 9903, BLUNT }, -- Solid Weightstone
			{ 2871, 15, 14, 2830, BLADED }, -- Heavy Sharpening Stone
			{ 3241, 15, 21, 3114, BLUNT }, -- Heavy Weightstone
			{ 2863, 5, 13, 2829, BLADED }, -- Coarse Sharpening Stone
			{ 3240, 5, 20, 3113, BLUNT }, -- Coarse Weightstone
			{ 2862, 1, 40, 2828, BLADED }, -- Rough Sharpening Stone
			{ 3239, 1, 19, 3112, BLUNT }, -- Rough Weightstone
			{ 23122, 50, 3593, 28891, CONSECRATED }, -- Consecrated Sharpening Stone
		},
		oil = {
			{ 36899, 72, 3298, 47904, MELEE }, -- Exceptional Mana Oil
			{ 22522, 58, 2678, 28017, MELEE }, -- Superior Wizard Oil
			{ 22521, 52, 2677, 28013, MELEE }, -- Superior Mana Oil
			{ 20749, 45, 2628, 25122, MELEE }, -- Brilliant Wizard Oil
			{ 20748, 45, 2629, 25123, MELEE }, -- Brilliant Mana Oil
			{ 20750, 40, 2627, 25121, MELEE }, -- Wizard Oil
			{ 20747, 40, 2625, 25120, MELEE }, -- Lesser Mana Oil
			{ 20746, 30, 2626, 25119, MELEE }, -- Lesser Wizard Oil
			{ 20745, 20, 2624, 25118, MELEE }, -- Minor Mana Oil
			{ 20744, 5, 2623, 25117, MELEE }, -- Minor Wizard Oil
			{ 34538, 70, 3265, 45395, MELEE }, -- Blessed Weapon Coating
			{ 34539, 70, 3266, 45397, MELEE }, -- Righteous Weapon Coating
			{ 23123, 50, 3592, 28898, MELEE }, -- Blessed Wizard Oil
			{ 3829, 30, 26, 3595, MELEE }, -- Frost Oil
			{ 3824, 24, 25, 3594, MELEE }, -- Shadow Oil
		},
		lure = {
			{ 68049, 0, 4225, 95244, POLE, fishing = 250 }, -- Heat-Treated Spinning Lure
			{ 62673, 0, 266, 87646, POLE, fishing = 100 }, -- Feathered Lure
			{ 6532, 0, 265, 8090, POLE, fishing = 100 }, -- Bright Baubles
			{ 6533, 0, 266, 8089, POLE, fishing = 100 }, -- Aquadynamic Fish Attractor
			{ 7307, 0, 265, 9092, POLE, fishing = 100 }, -- Flesh Eating Worm
			{ 34861, 0, 266, 45731, POLE, fishing = 100 }, -- Sharpened Fish Hook
			{ 46006, 0, 3868, 64401, POLE, fishing = 100 }, -- Glow Worm
			{ 6530, 0, 264, 8088, POLE, fishing = 50 }, -- Nightcrawlers
			{ 6811, 0, 264, 8532, POLE, fishing = 50 }, -- Aquadynamic Fish Lens
			{ 6529, 0, 263, 8087, POLE }, -- Shiny Bauble
			{ 69907, 1, 263, 99315, POLE }, -- Corpse Worm
			{ 67404, 0, 4264, 98849, POLE }, -- Glass Fishing Bobber
		},
	}

	ENHANCEMENTS.vanilla = Families(VANILLA_ROWS)
	ENHANCEMENTS.tbc = Families(TBC_ROWS)
	ENHANCEMENTS.camelot = Families(CAMELOT_ROWS, CAMELOT_KINDS)
	ENHANCEMENTS.mists = Families(MISTS_ROWS)
end

-- Well Fed (1.11.2): the food in your bags that gives the aura, a family of its
-- own for every class on the four clients with a table of it (Foods.lua,
-- written by tools/make_foods.py from each client's own data). One family, one
-- switch, off until the player turns it on: it reminds you when no Well Fed is
-- on you and a food that gives it is in your bags, and offers the best one
-- (the highest level, then the lowest item id, which is the table's order). No
-- timer to top up (toggle): eating again over a Well Fed only replaces it.
-- `food` reads the aura by its localised name, `fed` a spell id of it;
-- `fedAuras`: the buffs some foods give under another name (Dragonbreath Chili,
-- Increased Stamina), read by id; the
-- family's spells are items, named by the item (Core.lua, ProbeScroll), and
-- used with /use item:<id> (Prompt/Macro.lua) like a scroll.
local FOOD = {}
do
	for client, data in pairs(ns.FOODS or {}) do
		local spells, fedAuras, seen = {}, {}, {}
		for i, row in ipairs(data) do
			spells[i] = { key = "food" .. row[1], item = row[1], level = row[2], ranks = { row[3] },
				nameFromItem = L["Well Fed"] }
			local aura = row[4]
			if aura and not seen[aura] then seen[aura] = true fedAuras[#fedAuras + 1] = aura end
		end
		FOOD[client] = { key = "food", label = L["Well Fed"], food = true, bagged = true, toggle = true, still = true,
			fed = data.fed, fedAuras = fedAuras[1] and fedAuras or nil, spells = spells }
	end
end

-- Well-Rested (1.11.10): a player asked for a reminder to unroll the Cozy
-- Sleeping Bag (item 211527), whose use (Unroll Bag, 429961, an hour's
-- cooldown) lays a bag down; resting in it a minute gives Well-Rested
-- (429959, two hours, more experience, up to three stacks), and the bag's
-- area puts its tracking aura (429960) on you while you lie in it. Classic
-- Era and Forever have all three (wago.tools, 1.15.9.70003 and 1.60.1.70790);
-- Burning Crusade, Mists and retail have none. A family like Well Fed's
-- (`bagged`: an item from the bags, one switch, off until it is turned on, a
-- toggle), its aura read by id (Core.lua, ReadRested), never at the level cap,
-- where there is no experience to gain, nor while the bag cools down or you
-- lie in it.
local REST = {}
for _, client in ipairs({ "camelot", "vanilla" }) do
	REST[client] = { key = "rested", label = L["Well-Rested"], bagged = true, rest = true, toggle = true, still = true,
		fed = 429959, resting = 429960,
		spells = { { key = "rested211527", item = 211527, level = 1, ranks = { 429961 },
			nameFromItem = L["Cozy Sleeping Bag"] } } }
end
-- Forever's own mark of lying in the bag (SpellName, 1.60.1.71139: Resting, no
-- duration), which a player's read found on them where 429960 was not.
REST.camelot.lying = 1331671

-- A companion pet (1.11.16), asked for by the author: keep one out. Pets.lua,
-- written by tools/make_pets.py from each client's own data, lists the pets
-- used from the bags each time: every one on Classic Era and Burning Crusade,
-- a handful on Forever (the turtle eggs, the Moro'gai gems, the orphan
-- whistles...). Forever's other pets are taught once and live in the pet
-- journal, which Manners summons itself, with no press (Companion.lua,
-- `journal`); Mists and retail have only the journal, and a family with no
-- rows (below). A family
-- like Well Fed's (`bagged`, off until it is turned on, a toggle), with no
-- aura to read: whether a pet is out is the journal's word on Forever, and
-- for one used from the bags Manners' own count (Companion.lua, ns.PetOut).
local PET = {}
do
	for client, data in pairs(ns.PETS or {}) do
		local spells = {}
		for i, row in ipairs(data) do
			spells[i] = { key = "pet" .. row[1], item = row[1], level = row[2], ranks = { row[3] },
				nameFromItem = L["Companion pet"] }
		end
		PET[client] = { key = "pet", label = L["Companion pet"], bagged = true, pet = true, toggle = true,
			journal = client == "camelot" or nil, spells = spells }
	end
end
-- Mists and retail: every pet there is taught once and lives in the journal,
-- none is used from the bags each time (Pets.lua has no rows for them). The
-- same family with no rows: the journal alone, brought out by Manners with no
-- press as Forever's is, by the same calls (C_PetJournal.SummonPetByGUID and
-- SummonRandomPet, which each client's own /summonpet, /randompet and journal
-- window call from plain Lua: Blizzard_ChatFrameBase SlashCommands.lua and
-- Blizzard_Collections, branches `classic` 5.5.4 and `live` 12.1.5). With no
-- row nothing of it ever goes on the prompt.
for _, client in ipairs({ "mists", "mainline" }) do
	PET[client] = PET[client] or { key = "pet", label = L["Companion pet"], bagged = true, pet = true,
		toggle = true, journal = true, spells = {} }
end

-- Flasks, elixirs and stat scrolls (1.11.11): asked for as switches like Well
-- Fed's. Consumables.lua, written by tools/make_consumables.py from each
-- client's own data (Classic Era with Season of Discovery's, Forever with its
-- own, Burning Crusade, Mists, and retail's flasks alone), lists them. Each kind is a
-- `bagged` family of every class (`consumable`), off until it is turned on, a
-- toggle like Well Fed (offered again once it is gone, never topped up), read
-- by the ids of the auras the items' uses put on, whoever put them there
-- (Core.lua, ReadConsumable), and offering the best one in the bags: the
-- table's order. Items, named by the item (Core.lua, ProbeScroll) and used
-- with /use item:<id> (Prompt/Macro.lua). A flask stays on through death
-- (SpellMisc Attributes_3 0x100000), which the reading needs nothing for.
--
-- Burning Crusade and Mists have a battle and a guardian slot, and a flask
-- fills both. The slot is the elixir spell's own text ("... Battle Elixir."),
-- which no column holds and which differs between the two clients for one
-- spell; tools/make_consumables.py reads it into each row's fourth value. So
-- two families there, `elixir` (Battle Elixir, the key kept from when it was
-- one) and `guardianelixir`, each with its own switch, each up while one of its
-- slot or a flask is on you (`covers`). Classic Era and Forever have no slots
-- in their data at all: one `elixir` family, up while any elixir is on you,
-- unless the player ticked the ones to keep up together (`keep`,
-- ownBuffs.elixirKeep; Core.lua ReadConsumable and KeepAnswer).
--
-- Scrolls are a family per stat: two of one stat do not stack (the greater
-- stays), two of different stats do. Each is cast at a friendly target
-- (SpellEffect target 21), so the macro targets you first (`onAlly`), and one
-- somebody else used on you counts, and stays their favour as before
-- (`castOnOthers`, ns.IsOwnAura). A scroll of a stat a class buff gives too
-- (the `blockers` of Arcane Intellect, Fortitude and Divine Spirit) is up while
-- that buff is on you at a rank worth as much as the weakest scroll: a scroll
-- over a stronger one is refused, one over a weaker is not (ns.ConsumableAuras). The scrolls stay those buffs' `blockers` as they were.
local CONSUME = {}
do
	local SCROLLS = {
		{ "agility", L["Scroll of Agility"] }, { "strength", L["Scroll of Strength"] },
		{ "protection", L["Scroll of Protection"] }, { "intellect", L["Scroll of Intellect"] },
		{ "stamina", L["Scroll of Stamina"] }, { "spirit", L["Scroll of Spirit"] },
	}
	local function Family(key, label, rows, prefix, ally)
		local spells = {}
		for i, row in ipairs(rows or {}) do
			spells[i] = { key = prefix .. row[1], item = row[1], level = row[2], ranks = { row[3] },
				nameFromItem = label, onAlly = ally, castOnOthers = ally }
			-- Mists' Alchemist's Flask: a use that is no aura, the auras it becomes
			-- (Consumables.lua, `auras`); its Crystal of Insanity, a flask lost on
			-- death (`lapses`, for tools/audit_ids.py).
			if row.auras then spells[i].auras = row.auras end
			if row.lapses then spells[i].lapses = true end
		end
		if #spells == 0 then return nil end
		return { key = key, label = label, bagged = true, consumable = true, toggle = true, spells = spells,
			isScroll = prefix == "scroll" or nil }
	end
	for client, data in pairs(ns.CONSUMABLES or {}) do
		local list = {}
		local flask = Family("flask", L["Flask"], data.flask, "flask")
		-- A flask stays on through death (above), so a battleground's hidden
		-- reading of one is never taken as gone with it (Core.lua,
		-- GoneWithDeath). Mists' Crystal of Insanity (`lapses`) keeps the
		-- unread answer it had.
		if flask then flask.throughDeath = true end
		-- The slot each elixir row names (Consumables.lua's fourth value, on the
		-- clients with two): a family per slot, both of the spell prefix
		-- "elixir", so every spell's key stays "elixir<item>" as it was.
		local slotted, battle, guard = false, {}, {}
		for _, row in ipairs(data.elixir or {}) do
			if row[4] ~= nil then slotted = true end
			if row[4] == "guardian" then guard[#guard + 1] = row else battle[#battle + 1] = row end
		end
		local elixir, guardian
		if slotted then
			elixir = Family("elixir", L["Battle Elixir"], battle, "elixir")
			guardian = Family("guardianelixir", L["Guardian Elixir"], guard, "elixir")
			-- Which slot each fills, for the page's words (Options/Who.lua).
			if elixir then elixir.slot = "battle" end
			if guardian then guardian.slot = "guardian" end
		else
			elixir = Family("elixir", L["Elixir"], data.elixir, "elixir")
			-- No slot to tell two apart: the player says which to keep up at once.
			if elixir then elixir.keep = true end
		end
		local bySlot = { battle = elixir, guardian = guardian }
		list[#list + 1] = flask
		-- What fills both elixir slots: a flask (`flaskFills`), with the `auras`
		-- a flask row becomes (Mists' Alchemist's Flask). An elixir you are
		-- about to take would replace any of them, so each reads as up for it.
		local both = {}
		if flask and data.flaskFills then
			for i, spell in ipairs(flask.spells) do both[i] = spell.ranks[1] end
			for _, spell in ipairs(flask.spells) do
				for _, id in ipairs(spell.auras or {}) do both[#both + 1] = id end
			end
		end
		for _, family in ipairs({ elixir or false, guardian or false }) do
			if family and #both > 0 then
				family.covers = {}
				for i, id in ipairs(both) do family.covers[i] = id end
			end
		end
		list[#list + 1] = elixir
		list[#list + 1] = guardian
		local scrolls = {}
		for _, scroll in ipairs(SCROLLS) do
			local family = Family("scroll" .. scroll[1], scroll[2], data.scroll and data.scroll[scroll[1]],
				"scroll", true)
			list[#list + 1] = family
			scrolls[scroll[1]] = family
		end
		-- On Mists a scroll counts as a Battle or a Guardian elixir
		-- (`scrollSlots`, from the scroll's own text): it takes that slot from
		-- an elixir and from a flask, and from another scroll of the same slot.
		-- So a scroll reads as up under a flask, an elixir of its slot or a
		-- scroll of its slot, and the elixir family of a slot reads as up under
		-- a scroll of it; an elixir or a scroll of the other slot holds nothing
		-- back.
		if data.scrollSlots then
			for _, scroll in ipairs(SCROLLS) do
				local family = scrolls[scroll[1]]
				local slot = data.scrollSlots[scroll[1]]
				if family then
					local covers = {}
					for i, id in ipairs(both) do covers[i] = id end
					local mate = bySlot[slot]
					for _, spell in ipairs(mate and mate.spells or {}) do
						covers[#covers + 1] = spell.ranks[1]
						for _, id in ipairs(spell.auras or {}) do covers[#covers + 1] = id end
					end
					for _, other in ipairs(SCROLLS) do
						local twin = scrolls[other[1]]
						if twin and other[1] ~= scroll[1] and data.scrollSlots[other[1]] == slot then
							for _, spell in ipairs(twin.spells) do covers[#covers + 1] = spell.ranks[1] end
						end
					end
					family.covers = covers
					if mate then
						mate.slotScrolls = true
						mate.covers = mate.covers or {}
						for _, spell in ipairs(family.spells) do mate.covers[#mate.covers + 1] = spell.ranks[1] end
					end
				end
			end
		end
		-- Forever's Magical Awareness (1297774, two hours; GitHub issue 92): the
		-- buff an Elemental Attractor (281371) or an Arcane Censer (275730) puts
		-- on you, neither used up (ItemEffect Charges 0; ItemXItemEffect and
		-- ItemSparse, build 1.60.1.71139). A toggle like the flasks, named by the
		-- spell as the client names it, offered while one is in the bags, and on
		-- until it is turned off (`onByDefault`, the owner's word, 2026-12-01).
		if client == "camelot" then
			local aware = Family("awareness", nil, { { 281371, 1, 1297774 }, { 275730, 1, 1297774 } }, "aware")
			if aware then
				aware.onByDefault = true
				list[#list + 1] = aware
			end
		end
		CONSUME[client] = list
	end
end

-- Every aura id that says a consumable family is up, once each: its items'
-- own, what fills its place (`covers`), and for a scroll the ranks and group
-- versions of a class buff that lists the scroll among its `blockers`. Worked
-- out the first time it is asked, when the set for this client is chosen.
function ns.ConsumableAuras(family)
	if family.auraList then return family.auraList end
	local list, seen, own = {}, {}, {}
	local function add(id)
		if not seen[id] then
			seen[id] = true
			list[#list + 1] = id
		end
	end
	for _, spell in ipairs(family.spells) do
		own[spell.ranks[1]] = true
		add(spell.ranks[1])
		for _, id in ipairs(spell.auras or {}) do add(id) end
	end
	for _, id in ipairs(family.covers or {}) do add(id) end
	-- The game refuses a scroll only under an aura of the stat worth as much or
	-- more, so a rank worth less than the family's weakest scroll (ns.STAT_VALUE,
	-- what UnitHasBuff weighs) would be overwritten, and holds nothing back. A
	-- scroll or a rank the table has no number for is weighed by nothing.
	local weakest
	for _, spell in ipairs(family.spells) do
		local value = ns.STAT_VALUE[spell.ranks[1]]
		if not value then
			weakest = false
			break
		end
		if not weakest or value < weakest then weakest = value end
	end
	for _, buffs in pairs(ns.BUFFS or {}) do
		for _, buff in ipairs(buffs) do
			local blocked = false
			for _, id in ipairs(buff.blockers or {}) do blocked = blocked or own[id] == true end
			if blocked then
				family.classBuff = true
				for _, id in ipairs(buff.ranks) do
					local value = ns.STAT_VALUE[id]
					if not (weakest and value and value < weakest) then add(id) end
				end
				for _, id in ipairs(buff.group or {}) do add(id) end
			end
		end
	end
	family.auraList = list
	return list
end

-- The families for this client in a class's own list, ahead of tracking as
-- the weapon enhancements are, or last: Well Fed, then Well-Rested, then the
-- companion pet, then the flasks, elixirs and scrolls.
local function AddFood(list, client)
	local at = #list + 1
	for i, each in ipairs(list) do
		if each.tracking then at = i break end
	end
	for _, family in ipairs({ FOOD[client] or false, REST[client] or false, PET[client] or false }) do
		if family then
			table.insert(list, at, family)
			at = at + 1
		end
	end
	for _, family in ipairs(CONSUME[client] or {}) do
		table.insert(list, at, family)
		at = at + 1
	end
end

---------------------------------------------------------------------------
-- vanilla: what each class puts on itself alone
---------------------------------------------------------------------------

-- The buffs a class can only cast on itself, which "Myself" (Queue.lua,
-- SelfEntry) reminds you of when none of a family is up. Kept apart from the
-- tables above, whose every entry is something to give somebody else: nothing
-- here is offered to anybody but the caster, walked by Automatic, asked for in
-- chat or counted as a favour, and the fields above mean nothing here.
--
-- Per class, a list of families, in the order they are offered (your own
-- group buff, from the tables above, always comes first). A family is the
-- buffs of which only one of yours can be up at once -- a mage's armors, a
-- paladin's auras, a hunter's aspects, a shaman's shields -- and a spell alone
-- is a family of one.
--
--   key       the family's name in the profile (ownBuffs.pick) and in the
--             character's memory of the one last up. Unique across every
--             class, because the profile is shared by every character.
--   label     what a family of several is called on the options page; a
--             family of one goes by its spell's name.
--   spells    each { key, ranks }: ranks highest first, as above, and the key
--             unique across both kinds of table. One spell line may change its
--             name between ranks (Frost Armor becomes Ice Armor at 30, Demon
--             Skin becomes Demon Armor at 20): the macro casts the best rank
--             known by that rank's own name (Core.lua, ProbeBuff).
--             neverAuto on a spell: never what Automatic picks or remembers.
--             talent on a spell: learned from a talent (data only).
--   toggle    stays up until switched off, with no timer (auras, aspects), so
--             never offered as a top-up.
--   timed     with toggle: its aura has a timer all the same, and is offered
--             again once gone (Demonic Sacrifice), so it is never said to have
--             none (Commands.lua, LeadLines).
--   bagged    an item from the bags with one switch, off until it is turned on:
--             Well Fed (`food`) and Well-Rested (`rest`), above.
--   optIn     off until it is turned on, like a bagged family, but a spell:
--             a warlock's Detect Invisibility.
--   brief     with optIn: lasts a minute or less (a mage's Mana Shield, Fire
--             Ward and Frost Ward); the page says it is reminded outside a
--             fight only (Options/Who.lua). Read nowhere else.
--   custom    on a family and its spell: a spell the player added under Add a
--             spell of my own (OwnSpells.lua), built before each probe from
--             db.char.ownSpells, last in the class's list, with no control of
--             its own on the page.
--   isScroll  a scroll: the stat scrolls (CONSUME, above) and a mage's familiar
--             and weapon imbue on Forever (CAMELOT_OWN, below). Who to buff's
--             Scrolls switch (ownBuffs.scrolls) turns them all off at once and
--             takes their switches off the page, each keeping its own pick
--             (Core.lua, ns.ScrollsOff).
--   swimming  reminded only while you swim, never on dry land: a warlock's
--             Unending Breath on himself (selfbreath), which the buff for others
--             of the same spell never offers him (neverSelf). The client's own
--             word (IsSwimming), held a moment past the last stroke so a jump
--             out at the surface is still swimming (Core.lua, Swimming).
--   still     cut short by moving: offered only while you stand still, a
--             moment past the last step (Core.lua, NeedsStill and Moving).
--             Food (a meal on the move is thrown away), a weapon's stone,
--             oil, poison or lure, the sleeping bag, Forever's mage scrolls
--             making a warlock's stone and making a healthstone. Any other family waits the same
--             way when the client gives its use a cast time (a companion pet
--             from the bags, Mists' armors, a rogue's poison spells); an
--             instant one (a flask, an elixir, a stat scroll) never does.
--   dungeon   Automatic's first pick in a dungeon or raid before you have had
--             one up; elsewhere it is the first spell of the family you know.
--   tank      Automatic reminds you while your group role is tank, or, alone
--             with no role to read, while your talents are a tank's (most in
--             Protection, or a spec whose role is tank: Core.lua, Tanking).
--   onceUp    Automatic reminds you only of the one you had up last: nothing
--             before Manners has seen you put one up yourself (Forever's Find
--             Treasure, a family of its own beside Tracking there). A pick
--             reminds you all the same.
--   shiftsOut a buff the client refuses in Moonkin Form, and drops you out of it
--             on the press (Classic Era and TBC's Mark of the Wild): Moonkin Form is
--             not offered while one of these is waiting (Queue.lua, BuildQueue).
--   form      a shapeshift form (Moonkin Form): nothing of it is offered while
--             the shapeshift bar says you are in another form (Core.lua,
--             OwnVerdict), which you took on purpose.
--   shiftedOut  with form: a form a `shiftsOut` buff drops you out of, which
--             waits while one is up for somebody (Queue.lua, FormWaits).
--   needs     on a spell: the key of another of your own that must be known as
--   notWith   well, or must not be, for this one to count as known. Retail's
--             Flametongue Weapon goes on the off hand once Windfury Weapon is
--             known and on the main hand before, so it is in each hand's family
--             under a key of its own, known in one of them at a time.
--   needsWeapon  on a spell: it goes on a weapon in the family's hand, so it
--             waits for one there and Automatic passes over it for the next
--             spell known (retail's off-hand Flametongue Weapon; the game's
--             own requirement is any weapon, met by the main hand's).
--   shield    on a spell: it goes on a shield, so it waits for one in the off
--             hand (Thunderstrike Ward).
--   solo      on a spell: the key under ownBuffs of its own switch, on which
--             it is offered only while you are in no group (Core.lua,
--             OwnVerdict, "grouped"): Dampen Magic (`dampenAlone`, which cuts
--             the healing you get too) and Amplify Magic (`amplifyAlone`).
--   switchable  a class's only buff for others, which has its switch on Who to
--             buff all the same (Unending Breath: most warlocks want it off).
--   tankChoice  a buff for others that the player may hold to the tanks of
--             their group (Who to buff, Offer to: Tanks only; Thorns).
--   shared    a party aura somebody else of your class can put on you too
--             (a paladin's auras, a hunter's aspects and Trueshot), where two
--             of the same do not stack: Automatic passes over one that already
--             reaches you from them for the next you know, and offers nothing
--             when every one does. A pick is offered all the same.
--   charges   on a spell: how many charges a cast gives (a shaman's
--             Lightning Shield, Shadowguard, Inner Fire). With top-ups on,
--             one down to its last few is topped up like one running out.
--   anyCaster on a spell: one of it on you fills the family whoever cast it,
--             since the game allows one of the family on a target (another
--             shaman's Earth Shield, Burning Crusade). Somebody else's reads
--             as the family up, so nothing of yours is offered over it, and
--             is never topped up with yours.
--   group     on a spell: other ids that count as it up, as a buff's own
--             `group` above, never cast and never what makes it known (a
--             shaman's Water Breathing for Unending Breath). Matched through
--             auraIds alone; with anyCaster, from whoever put it on you.
--   throughDeath  on a buff or an own family: it outlasts death (SpellMisc
--             Attributes_3 0x100000), so Core.lua's GoneWithDeath never reads
--             a refusal of it as gone (a battleground match hides your
--             auras; any other buff a death took).
--   byPet     on a spell: its aura on you is put there by your demon, and the
--             client names your pet as its caster: yours all the same (Burning
--             Crusade's Soul Link).
--   needsSpell  on a spell: a spell id the client must say you know as well
--   notWithSpell  (needsSpell), or must not (notWithSpell), for this one to
--             count as known, asked at each probe (Core.lua). Forever's Demonic
--             Pact (425464) parts Soul Link from Demonic Sacrifice (below).
--   splitTo   on a family: the key of the family one of its spells moves to
--             while a needsSpell says so, for the page's word (Options/Who.lua).
--   pact      on a family: Forever's Soul Link beside Demonic Sacrifice.
--   makes     on a family: it casts what makes an item of that other family
--             (by key), and counts as up while one is in the bags or on the
--             weapon (Core.lua, ReadOwnFamily); its spells' `items` say which
--             items each makes. Forever's Create Firestone and Create Spellstone.
--   holds     on a family: up while any of its spells' `items` is in the bags
--             (Core.lua, ReadOwnFamily); a warlock's Create Healthstone.
--   reagent   with makes or holds: an item the cast uses up, offered only with
--             one in the bags (a Soul Shard).
--   castOnOthers on a spell: also cast on somebody else, at a target rather
--             than as an area aura (Earth Shield, on the tank above all). One
--             on you from another player is a favour like any shield, where
--             nothing else here ever is (ns.IsOwnAura).
--
-- Every id below was checked against Forever's own spell data (its spell
-- ranks, build 1.60.1.69913) and Wowhead
-- Classic. Forever added ranks of its own to two spells (Aspect of the Beast
-- and Trueshot Aura, the 1299xxx ids), which no other vanilla client has; they
-- only ever fail to be known there. Water Shield, one rank and so not in that
-- data, was checked against Wowhead Classic and Forever's own buff-reminder
-- data, which puts it in the shaman's one shield family.
-- A spell is "known" by these ids alone, so a wrong id costs the reminder,
-- never a nag.
--
-- Vanilla content only: Burning Crusade gave most of these families a member
-- this table does not have (Molten and Fel Armor, Earth Shield, Aspect of the
-- Viper, Crusader Aura), so the tbc set below has a table of its own
-- (TBC_OWN).
--
-- The level each rank of the buffs above is learned at (vanilla trainers), for
-- "skip my own class when they can cast it too": somebody of your class at or
-- past the level of your best rank could give themselves the same, and one
-- below it gets yours, which is better. A buff marked `talent` and a shout
-- are never skipped that way, so their levels are never read; a rank missing
-- here counts as learned at level 1.
ns.RANK_LEVEL = {
	-- Arcane Intellect
	[1459] = 1, [1460] = 14, [1461] = 28, [10156] = 42, [10157] = 56,
	-- Power Word: Fortitude
	[1243] = 1, [1244] = 12, [1245] = 24, [2791] = 36, [10937] = 48, [10938] = 60,
	-- Shadow Protection
	[976] = 30, [10957] = 42, [10958] = 56,
	-- Mark of the Wild
	[1126] = 1, [5232] = 10, [6756] = 20, [5234] = 30, [8907] = 40, [9884] = 50, [9885] = 60,
	-- Thorns
	[467] = 6, [782] = 14, [1075] = 24, [8914] = 34, [9756] = 44, [9910] = 54,
	-- Blessing of Wisdom
	[19742] = 14, [19850] = 24, [19852] = 34, [19853] = 44, [19854] = 54, [25290] = 60,
	-- Blessing of Might
	[19740] = 4, [19834] = 12, [19835] = 22, [19836] = 32, [19837] = 42, [19838] = 52, [25291] = 60,
	-- Blessing of Salvation, Blessing of Light, Unending Breath
	[1038] = 26, [19977] = 40, [19978] = 50, [19979] = 60, [5697] = 16,
	-- Blessing of Kings and Divine Spirit: trained on Forever (its SpellLevels),
	-- talents on Classic Era, where `talent` returns before these are read.
	[20217] = 20, [14752] = 30, [14818] = 40, [14819] = 50, [27841] = 60,
	-- Blessing of Sanctuary, a talent whose ranks have levels all the same (its
	-- SpellLevels, Classic Era 1.15.9.70003): another paladin's weak rank worn
	-- by somebody your best rank lands on is read as the weaker it is.
	[20911] = 30, [20912] = 40, [20913] = 50, [20914] = 60,
	-- Detect Invisibility for your group (SpellLevels, Classic Era 1.15.9.70003,
	-- Forever 1.60.1.70790 and, for 132, Burning Crusade 2.5.6.69795).
	[132] = 26, [2970] = 38, [11743] = 50,
	-- Fear Ward (SpellLevels, Classic Era 1.15.9.70576 and Forever 1.60.1.70790).
	[6346] = 20,
	-- The group versions (a buff's `group`), since the right-buff audit, each
	-- its own SpellLevels (Classic Era 1.15.9.70003; Forever 1.60.1.70790 has
	-- the same for the ones it kept): Arcane Brilliance; Prayer of Fortitude 1
	-- and 2, of Spirit, of Shadow Protection; Gift of the Wild 1 and 2; the
	-- Greater Blessings of Wisdom 1 and 2, Might 1 and 2, Kings, Salvation,
	-- Light and Sanctuary. A group cast is aimed at nobody more than ten levels
	-- under its rank and counts nobody that low (GroupBuffs.lua), and a group
	-- version worn covers them whatever its rank, and is only weighed for
	-- "over" (Core.lua, UnitHasBuff).
	[23028] = 56, [21562] = 48, [21564] = 60, [27681] = 60, [27683] = 56, [21849] = 50, [21850] = 60,
	[25894] = 54, [25918] = 60, [25782] = 52, [25916] = 60, [25898] = 60, [25895] = 60, [25890] = 60,
	[25899] = 60,
}
function ns.RankLevel(id)
	return id and ns.RANK_LEVEL[id] or nil
end

local VANILLA_OWN = {
	MAGE = {
		{
			key = "armor",
			label = L["Armor"],
			spells = {
				-- Frost Armor 1-3, then Ice Armor 1-4 from level 30: one line.
				{ key = "frostarmor", ranks = { 10220, 10219, 7320, 7302, 7301, 7300, 168 } },
				{ key = "magearmor", ranks = { 22783, 22782, 6117 } },
			},
			-- The mana back in a long fight; out in the world, and in a
			-- battleground, the armor.
			dungeon = "magearmor",
		},
		-- Dampen Magic on yourself, or Amplify Magic in its place (a player
		-- keeps one up at all times and forgot it between two Frost Armors:
		-- GitHub issue #14). One family: the game keeps one of the two on a
		-- target, the second replacing the first. Off until it is picked
		-- (optIn): each also works against its wearer (less healing taken, or
		-- more damage), which is a choice, not a courtesy. On yourself only:
		-- it stays out of favourOnly for others, as before. 10 minutes.
		{ key = "magicmod", optIn = true,
			spells = {
				{ key = "dampenmagic", ranks = { 10174, 10173, 8451, 8450, 604 }, solo = "dampenAlone", foe = true },
				{ key = "amplifymagic", ranks = { 10170, 10169, 8455, 1008 }, solo = "amplifyAlone", foe = true },
			} },
		-- Mana Shield, and Fire Ward or Frost Ward, asked for on CurseForge: off
		-- until switched on (optIn), and short (brief: a minute, thirty seconds),
		-- so the page says they are reminded outside a fight only. One family for
		-- the wards, which share one cooldown (SpellCooldowns 30000).
		{ key = "manashield", optIn = true, brief = true,
			spells = { { key = "manashield", ranks = { 10193, 10192, 10191, 8495, 8494, 1463 } } } },
		-- Ice Barrier, a frost talent: as Mana Shield, off until switched on and
		-- reminded outside a fight only (a minute; shown only once learned).
		{ key = "icebarrier", optIn = true, brief = true,
			spells = { { key = "icebarrier", ranks = { 13033, 13032, 13031, 11426 }, foe = true } } },
		{ key = "ward", label = L["Fire Ward or Frost Ward"], optIn = true, brief = true,
			spells = {
				{ key = "fireward", ranks = { 10225, 10223, 8458, 8457, 543 } },
				{ key = "frostward", ranks = { 28609, 10177, 8462, 8461, 6143 } },
			} },
	},

	PRIEST = {
		-- 20 charges on Forever ("Lasts 10 min or until 20 charges are used").
		{ key = "innerfire", spells = { { key = "innerfire", ranks = { 10952, 10951, 1006, 602, 7128, 588 }, charges = 20 } } },
		-- An undead priest's and a troll priest's racials in 1.12. Whether
		-- Forever keeps them racial, the guides disagree; it does not matter
		-- here, since each is shown and offered only to a priest who has
		-- learned it. On by default like the rest, as the approved design has
		-- it: a priest who trains a charge-spent shield wants it back after a
		-- fight, and one who does not is never asked. Kept apart rather than
		-- as one family: nothing says one replaces the other.
		{ key = "touchofweakness",
			spells = { { key = "touchofweakness", ranks = { 19266, 19265, 19264, 19262, 19261, 2652 } } } },
		{ key = "shadowguard",
			spells = { { key = "shadowguard", ranks = { 19312, 19311, 19310, 19309, 19308, 18137 }, charges = 3 } } },
		-- Shadowform (1.11.11): the talent (Talent 521 on Classic Era 1.15.9.70003, a
		-- trait on Forever, TraitDefinition 135347 at 1.60.1.70790), a shapeshift
		-- form (SpellEffect aura 36, form 28) with no timer (SpellDuration -1), lost
		-- on death: a toggle, never a top-up, put back after every wipe. After the
		-- rest of the priest's own, so Inner Fire goes up before the form when both
		-- are down. Every priest buff here is castable in the form (SpellShapeshift
		-- ShapeshiftMask 0x8000000, form 28, on both clients), and a spell the form
		-- refuses is one the client calls unusable (Core.lua, Usable): nothing Holy
		-- is offered over it.
		{ key = "shadowform", toggle = true,
			spells = { { key = "shadowform", ranks = { 15473 }, talent = true } } },
	},

	WARLOCK = {
		{
			key = "demonarmor",
			spells = {
				-- Season of Discovery's Fel Armor, a rune the rune vendor sells
				-- (30 min, the client's own id for every realm). First, so that
				-- Automatic picks it over Demon Skin once it is known.
				{ key = "felarmor", ranks = { 403619 } },
				-- Demon Skin 1-2, then Demon Armor 1-5 from level 20: one line.
				{ key = "demonarmor", ranks = { 11735, 11734, 11733, 1086, 706, 696, 687 } },
			},
		},
		-- Detect Invisibility on yourself, off until it is turned on (`optIn`):
		-- asked for on CurseForge by a warlock who keeps it up, which most do
		-- not. Lesser at 26, plain at 38, Greater at 50 (SpellLevels, Classic
		-- Era 1.15.9.70003 and Forever 1.60.1.70790, SkillLineAbility 354 on
		-- both). Another warlock's on you fills it (`anyCaster`): yours would
		-- only replace it. It is his favour too (castOnOthers), since a warlock
		-- casts it on his group as well (detectgroup, above).
		{ key = "detectinvis", optIn = true,
			spells = { { key = "detectinvis", ranks = { 11743, 2970, 132 }, anyCaster = true, castOnOthers = true } } },
	},

	PALADIN = {
		{
			key = "aura",
			label = L["Aura"],
			spells = {
				{ key = "devotionaura", ranks = { 10293, 10292, 1032, 10291, 643, 10290, 465 } },
				{ key = "retributionaura", ranks = { 10301, 10300, 10299, 10298, 7294 } },
				{ key = "concentrationaura", ranks = { 19746 } },
				{ key = "shadowresaura", ranks = { 19896, 19895, 19876 } },
				{ key = "frostresaura", ranks = { 19898, 19897, 19888 } },
				{ key = "fireresaura", ranks = { 19900, 19899, 19891 } },
				-- Classic Era's talent. Forever took it out of the game, so
				-- there it is never known, never shown and never offered.
				{ key = "sanctityaura", ranks = { 20218 }, talent = true },
			},
			toggle = true,
			-- "Players may only have one Aura on them per Paladin", and two
			-- of the same from two paladins do not stack.
			shared = true,
		},
		{
			key = "righteousfury",
			spells = { { key = "righteousfury", ranks = { 25780 } } },
			tank = true,
		},
	},

	HUNTER = {
		{
			key = "aspect",
			label = L["Aspect"],
			spells = {
				-- Season of Discovery's Aspect of the Falcon (469145, level 60): the
				-- Hawk's attack power on melee as well, and "Only one Aspect can be
				-- active at a time" (wago.tools, Classic Era 1.15.9.70003 and Forever
				-- 1.60.1.70790, where Forever's own buff-reminder data
				-- lists it with the aspects). First, so Automatic takes it over the
				-- Hawk once it is known.
				{ key = "aspectfalcon", ranks = { 469145 } },
				{ key = "aspecthawk", ranks = { 25296, 14322, 14321, 14320, 14319, 14318, 13165 } },
				{ key = "aspectmonkey", ranks = { 13163 } },
				{ key = "aspectwild", ranks = { 20190, 20043 } },
				-- The three 1299xxx ranks are Forever's own.
				{ key = "aspectbeast", ranks = { 1299447, 1299446, 1299445, 13161 } },
				-- Up counts as your choice, so neither is ever nagged over; but
				-- nobody wants to be reminded to run everywhere, so Automatic
				-- never picks or remembers them.
				{ key = "aspectcheetah", ranks = { 5118 }, neverAuto = true },
				{ key = "aspectpack", ranks = { 13159 }, neverAuto = true },
				-- Season of Discovery's Aspect of the Viper (415423, level 1, the
				-- same two clients): mana back for less damage, which a hunter
				-- turns on while she is low and off again. Up, it is her choice and
				-- nothing is put over it; Automatic never reaches for it.
				{ key = "aspectviper", ranks = { 415423 }, neverAuto = true },
			},
			toggle = true,
			-- The Wild and the Pack reach the party.
			shared = true,
		},
		{
			key = "trueshot",
			-- The two 1299xxx ranks are Forever's own, below the talent's three.
			-- Every hunter has it from level 40 on Forever, and it reaches the
			-- party.
			spells = { { key = "trueshot", ranks = { 20906, 20905, 19506, 1299348, 1299346 }, talent = true } },
			shared = true,
		},
	},

	SHAMAN = {
		{
			key = "shield",
			label = L["Shield"],
			spells = {
				{ key = "lightningshield", ranks = { 10432, 10431, 8134, 945, 905, 325, 324 }, charges = 3 },
				-- Forever's own: a Restoration talent (the Season of Discovery
				-- rune's id, as Forever's Lava Burst and Riptide are), and "only
				-- one Elemental Shield" may be up, so a healer wearing it has
				-- chosen and is never told to put Lightning Shield over it. Not
				-- in Forever's rank data (one rank); a wrong id only means it is
				-- never known here, and then never read as up either.
				-- Three charges, 10 minutes (SpellAuraOptions ProcCharges 3,
				-- build 1.60.1.70532), as the Burning Crusade ranks.
				{ key = "watershield", ranks = { 408510 }, talent = true, charges = 3 },
			},
		},
		-- A shaman's weapon imbues (1.11.3): one on the main hand at a time, and up is
		-- the main hand carrying an enchant of the Imbue kind, whichever (Core.lua,
		-- ReadImbue), so the family is up when any of them is. The client data does
		-- not say which enchant is which spell, so Automatic cannot remember the one
		-- you had on: it takes the first you know, Windfury ahead of the rest, and a
		-- pick holds one. The ranks are the ones every client has.
		{
			key = "shamanimbue",
			label = L["Weapon imbue"],
			imbue = true,
			enchantKind = "imbue",
			spells = {
				{ key = "windfuryweapon", ranks = { 16362, 10486, 8235, 8232 } },
				{ key = "flametongueweapon", ranks = { 16342, 16341, 16339, 8030, 8027, 8024 } },
				{ key = "frostbrandweapon", ranks = { 16356, 16355, 10456, 8038, 8033 } },
				{ key = "rockbiterweapon", ranks = { 16316, 16315, 16314, 10399, 8019, 8018, 8017 } },
			},
		},
	},

	DRUID = {
		{ key = "omen", spells = { { key = "omen", ranks = { 16864 }, talent = true } } },
		-- Moonkin Form (1.11.11): the talent at 40 (Talent 793 on Classic Era
		-- 1.15.9.70003, TraitDefinition 134257 on Forever 1.60.1.70790), a form
		-- (SpellEffect aura 36, form 31) with no timer, lost on death or a shift out:
		-- a toggle. Never asked for while you are in another form (`form`): a druid
		-- in Cat, Bear, Travel or Aquatic Form has shifted on purpose, and the
		-- client's shapeshift bar does not say why.
		{ key = "moonkinform", toggle = true, form = true,
			spells = { { key = "moonkinform", ranks = { 24858 }, talent = true } } },
	},

	-- WARRIOR and ROGUE: no spell of their own that is a buff. What they put on
	-- a weapon (poisons, stones, oils) is an item from the bags, and comes below,
	-- with every class's (weapon enhancements, above). A shaman's weapon imbues
	-- are a family of spells of its own (shamanimbue).
}

-- A warlock's Demonic Sacrifice and Soul Link (1.11.11), one family. Demonic
-- Sacrifice (18788, Talent 1281, Demonology) kills the demon (SpellEffect 1 on
-- target 5) for an aura on you by which demon it was: Burning Wish (18789), Fel
-- Stamina (18790), Touch of Shadow (18791) or Fel Energy (18792), each on target 1
-- for 30 minutes on Classic Era 1.15.9.70003 and two hours on Forever
-- 1.60.1.70790 (TraitDefinition 135431, 142143, 142629), where 18789 is Burning
-- Shadow and 18791 Touch of Fire. Lost on death (Attributes_3 0x0), and "the
-- effect is canceled if any Demon is summoned". The cast's own id is no aura, so
-- the four are its ranks, read by id: a read of the cast's name finds nothing.
-- Soul Link (19028, Talent 1282, whose PrereqTalent is 1281: every Soul Link
-- warlock of Classic Era knows Demonic Sacrifice too) puts 25228 on you for as long
-- as the demon lives (SpellDuration -1); Forever has it as a trait (135423). One
-- family, Soul Link first, so a warlock who keeps his demon for Soul Link is never
-- told to sacrifice it, and either aura up is the family up. A toggle: a top-up
-- would have to summon a demon, which ends the sacrifice. With no demon out the
-- client calls both unusable (Core.lua, Usable), and nothing is offered. No word of
-- its own: named by the first known, as the priest's Inner Fire on Mists.
do
	table.insert(VANILLA_OWN.WARLOCK, 2, { key = "demonicsacrifice", toggle = true,
		spells = {
			{ key = "soullink", ranks = { 19028, 25228 }, talent = true },
			{ key = "demonicsacrifice", ranks = { 18788, 18789, 18790, 18791, 18792 }, talent = true },
		} })
end

-- Unending Breath on yourself (1.11.13), asked for on CurseForge by a warlock on
-- Forever: the buff for others never offers it to you (neverSelf), since ten
-- minutes of water breathing would come back all evening on dry land, ahead of
-- your armor. A family of its own instead, reminded only while you swim
-- (`swimming`), with its own switch under Myself, on by default: on land it is
-- never offered. Independent of the switch on Who to buff for others. First of
-- the warlock's own, so in the water it comes before the armor. Another warlock's
-- on you fills it (anyCaster) and stays his favour (castOnOthers), as does a
-- shaman's Water Breathing (131, `group`), the buff for others' own group id
-- where the client has it. 5697 is the one rank on every client (SpellName;
-- SkillLineAbility class mask 256), ten minutes everywhere (SpellDuration).
-- Each set calls this once: Classic Era (and so Forever, whose lists are
-- copied from these), Burning Crusade, Mists and retail.
local function SelfBreath(group)
	return { key = "selfbreath", swimming = true,
		spells = { { key = "selfbreath", ranks = { 5697 }, group = group, anyCaster = true, castOnOthers = true } } }
end
table.insert(VANILLA_OWN.WARLOCK, 1, SelfBreath({ 131 }))

-- Tracking, for every class: Find Herbs and Find Minerals come with a
-- profession, not a class, and drop when you die like a buff ("when I die I
-- often forget to put it on", a player on CurseForge). On this client it is
-- not an aura but the minimap's tracking list (Core.lua, TrackingList), as
-- the Forever client itself fills it; a spell missing from that list is never
-- known, so a wrong id here can only cost the reminder. The gathering ids are
-- Forever's own, each with the second id it also uses. One table shared by
-- every class's list, so the memory of the one you had on is one memory.
-- Forever's copy leaves Find Treasure out, as a family of its own (CAMELOT_OWN).
local TRACKING = {
	key = "tracking",
	label = L["Tracking"],
	tracking = true,
	toggle = true,
	spells = {
		{ key = "findherbs", ranks = { 2383, 8387 } },
		{ key = "findminerals", ranks = { 2580, 8388 } },
		{ key = "findtreasure", ranks = { 2481 } },
		{ key = "trackbeasts", ranks = { 1494 } },
		{ key = "trackhumanoids", ranks = { 19883, 5225 } },
		{ key = "trackundead", ranks = { 19884 } },
		{ key = "trackhidden", ranks = { 19885 } },
		{ key = "trackelementals", ranks = { 19880 } },
		{ key = "trackdemons", ranks = { 19878 } },
		{ key = "trackgiants", ranks = { 19882 } },
		{ key = "trackdragonkin", ranks = { 19879 } },
		{ key = "senseundead", ranks = { 5502 } },
		{ key = "sensedemons", ranks = { 5500 } },
	},
}
for _, class in ipairs({ "MAGE", "PRIEST", "WARLOCK", "PALADIN", "HUNTER", "SHAMAN", "DRUID", "WARRIOR", "ROGUE" }) do
	VANILLA_OWN[class] = VANILLA_OWN[class] or {}
	table.insert(VANILLA_OWN[class], TRACKING)
	-- A weapon's poison, stone, oil or lure, ahead of tracking.
	AddEnhancements(VANILLA_OWN[class], class, ENHANCEMENTS.vanilla)
	AddFood(VANILLA_OWN[class], "vanilla")
end

-- What each rank of the three buffs with `blockers` gives, and each scroll in
-- them, as a number of the stat they put on (statValue; ns.STAT_VALUE for the
-- chosen set): what UnitHasBuff weighs a blocker against. Every row is the
-- client's own SpellEffect, the MOD_STAT effect (aura 29) of the spell and what
-- it gives: Classic Era's and Burning Crusade's tables hold EffectBasePoints
-- with a die of one side, so the value is that plus one; Forever's hold the
-- value as it is (EffectBasePointsF). tools/audit_ids.py holds every row to its
-- client. Only the single-target ranks, since only they are what a cast lands;
-- the group versions are not read.
--
--   Arcane Intellect    1459 +2, 1460 +7, 1461 +15, 10156 +22, 10157 +31
--   Scroll of Intellect 8096 +4, 8097 +8, 8098 +12, 12176 +16
--   Power Word: Fortitude  1243 1244 1245 2791 10937 10938: +3 +8 +20 +32 +43 +54
--                          here; Forever's are its own, +4 +10 +26 +42 +56 +70
--   Scroll of Stamina   8099 +4, 8100 +8, 8101 +12, 12178 +16
--   Divine Spirit       14752 +17, 14818 +23, 14819 +33, 27841 +40
--   Scroll of Spirit    8112 +3, 8113 +7, 8114 +11, 12177 +15
local VANILLA_STAT = {
	[1459] = 2, [1460] = 7, [1461] = 15, [10156] = 22, [10157] = 31,
	[8096] = 4, [8097] = 8, [8098] = 12, [12176] = 16,
	[1243] = 3, [1244] = 8, [1245] = 20, [2791] = 32, [10937] = 43, [10938] = 54,
	[8099] = 4, [8100] = 8, [8101] = 12, [12178] = 16,
	[14752] = 17, [14818] = 23, [14819] = 33, [27841] = 40,
	[8112] = 3, [8113] = 7, [8114] = 11, [12177] = 15,
}

local VANILLA_SET = {
	name = "vanilla",
	buffs = VANILLA,
	own = VANILLA_OWN,
	statValue = VANILLA_STAT,
	-- A cast lands only on somebody within ten levels of a rank's own level:
	-- the game refuses it on anybody lower ("Target is too low level"), and
	-- from a macro it does not lower the rank by itself (GitHub issue 9).
	-- True of the ranked sets (this one, and Forever's and Burning Crusade's,
	-- which read it through __index); Mists and retail scale one spell to its
	-- target and have no such refusal. ns.LEVEL_GATED; the lookups below work
	-- out each buff's `lowLevel` from it, and Castable (Core.lua) reads that.
	levelGated = true,
	-- Classes whose buffs overwrite one another, so a target carries only one
	-- of yours and walking the list would replace a blessing they have.
	exclusive = { PALADIN = true },
	-- Which buff "auto" reaches for, where it depends on who is standing there.
	auto = { PALADIN = { mana = "wisdom", other = "might" } },
	-- Classes with nothing to give, so the options screen can say so plainly.
	-- Not the shaman since 1.11.11: Season of Discovery's Earth Shield (above)
	-- is in the client for every realm, and a shaman who has not engraved it is
	-- one who has learned nothing yet ("no buff learned"), as a warlock before
	-- Unending Breath. Totems are placed, not cast on a person. Forever, whose
	-- shaman cannot learn it, keeps him here (CAMELOT_SET).
	without = {
		HUNTER = true,
		ROGUE = true,
	},
	-- A partyOnly buff reaches the caster's own subgroup of a raid and nobody
	-- else in it. Classic Era's (and Burning Crusade's) Battle Shout is
	-- party-wide in a raid, not raid-wide; WoW Forever's moved to the whole raid
	-- at build 70450 and the later sets' shouts reach it, and leave this out.
	partyIsSubgroup = true,
	-- Classes whose groupCast reaches everybody of the target's class in the
	-- raid or party rather than the target's party: the Greater Blessings.
	groupByClass = { PALADIN = true },
	-- Class buffs others put on you that Manners never offers (an emergency
	-- spell, or one that moves you), counted as favours only: in ALL_BUFF_IDS,
	-- never in BUFF_BY_ID. Water Walking; Soulstone Resurrection, every
	-- rank (Fear Ward is the priest's own optIn buff, fearward). A shaman's Water Breathing comes in as Unending Breath's group
	-- id instead, and Detect Invisibility is a warlock's buff for his group
	-- (detectgroup). Amplify and Dampen Magic are left out: each also works
	-- against its target, a raid tactic rather than a courtesy.
	favourOnly = { 546, 20765, 20764, 20763, 20762, 20707 },
	-- A druid's party auras, which no family holds (they are a form's, never
	-- cast): Leader of the Pack (24932, a feral's in Cat or Bear Form) and
	-- Moonkin Aura (24907), each an "Apply Area Aura" on the party (Wowhead
	-- Classic). Each lands again every time you walk back into range or the
	-- druid shifts, so neither is anybody's favour, as a hunter's Trueshot Aura
	-- is not (VANILLA_OWN).
	notFavour = { [24932] = true, [24907] = true },
}

---------------------------------------------------------------------------
-- Burning Crusade Classic Anniversary
---------------------------------------------------------------------------

-- 2.5.6: the vanilla buffs with the ranks Burning Crusade added from 61 to
-- 70, and its new spells. Without a new rank in these lists, a level-70
-- wearing it reads as not having the buff at all. Every id, rank, level,
-- reagent and talent below is the client's own (SpellName, Spell,
-- SpellLevels, SpellReagents, SkillLineAbility, SpellEffect and Talent, build
-- 2.5.6.69795, from wago.tools); the vanilla ranks under the new ones are the
-- same ids at the same levels there.
--
-- What else differs from vanilla: Gift of the Wild's third rank eats Wild
-- Quillvine (ItemSparse 22148); Commanding Shout (469, learned at 68) is a
-- second shout, cast on yourself and reaching "all party members within 20
-- yards" like Battle Shout (target 20, radius 20); and Detect Invisibility is
-- one spell (132), the vanilla ranks above it gone. The reach is vanilla's:
-- a group version reaches the target's party (target 37), a Greater Blessing
-- everybody of the target's class (61), Salvation only your party or raid
-- (57). Kings, Sanctuary and Divine Spirit are still talents (Talent).
local WILD_QUILLVINE = 22148

-- One rank of a group version and the reagent it eats, as Greater does for
-- the Greater Blessings.
local function Rank(id, reagent)
	return { id = id, reagent = reagent }
end

local TBC = {
	MAGE = {
		{
			key = "intellect",
			ranks = { 27126, 10157, 10156, 1461, 1460, 1459 },
			group = { 27127, 23028 },
			-- Scroll of Intellect I to V (the fifth is item 27499).
			blockers = { 8096, 8097, 8098, 12176, 33078 },
			manaOnly = true,
			-- Arcane Brilliance, both ranks an Arcane Powder.
			groupCast = { Rank(27127, ARCANE_POWDER), Rank(23028, ARCANE_POWDER) },
		},
	},

	PRIEST = {
		{
			key = "fortitude",
			ranks = { 25389, 10938, 10937, 2791, 1245, 1244, 1243 },
			group = { 25392, 21564, 21562 },
			-- Scroll of Stamina I to V (the fifth is item 27502).
			blockers = { 8099, 8100, 8101, 12178, 33081 },
			-- Prayer of Fortitude: rank 1 a Holy Candle, ranks 2 and 3 a Sacred one.
			groupCast = { Rank(25392, SACRED_CANDLE), Rank(21564, SACRED_CANDLE), Rank(21562, HOLY_CANDLE) },
		},
		{
			key = "spirit",
			ranks = { 25312, 27841, 14819, 14818, 14752 },
			group = { 32999, 27681 },
			-- Scroll of Spirit I to V (the fifth is item 27501).
			blockers = { 8112, 8113, 8114, 12177, 33080 },
			manaOnly = true,
			talent = true,
			-- Prayer of Spirit.
			groupCast = { Rank(32999, SACRED_CANDLE), Rank(27681, SACRED_CANDLE) },
		},
		{
			key = "shadow",
			ranks = { 25433, 10958, 10957, 976 },
			group = { 39374, 27683 },
			-- Prayer of Shadow Protection.
			groupCast = { Rank(39374, SACRED_CANDLE), Rank(27683, SACRED_CANDLE) },
			-- Off until it is switched on, as on vanilla.
			optIn = true,
		},
		-- Issue 99, the owner's request: off until ticked; one tank of your group at
		-- a time; never while it cools down; its favour is thanked with the lines
		-- written for it (gift).
		{ key = "fearward", ranks = { 6346 }, optIn = true, oneTarget = true, neverSelf = true, cooldown = true, gift = "fearward" },
	},

	DRUID = {
		{
			key = "motw",
			shiftsOut = true,
			ranks = { 26990, 9885, 9884, 8907, 5234, 6756, 5232, 1126 },
			group = { 26991, 21850, 21849 },
			-- Gift of the Wild: each rank its own reagent.
			groupCast = { Rank(26991, WILD_QUILLVINE), Rank(21850, WILD_THORNROOT), Rank(21849, WILD_BERRIES) },
		},
		{
			key = "thorns",
			ranks = { 26992, 9910, 9756, 8914, 1075, 782, 467 },
			tankChoice = true,
		},
	},

	PALADIN = {
		{
			key = "wisdom",
			ranks = { 27142, 25290, 19854, 19853, 19852, 19850, 19742 },
			group = { 27143, 25918, 25894 },
			manaOnly = true,
			groupCast = Greater(27143, 25918, 25894),
		},
		{
			key = "might",
			meleeOnly = true,
			ranks = { 27140, 25291, 19838, 19837, 19836, 19835, 19834, 19740 },
			group = { 27141, 25916, 25782 },
			groupCast = Greater(27141, 25916, 25782),
		},
		{
			key = "kings",
			ranks = { 20217 },
			talent = true,
			group = { 25898 },
			groupCast = Greater(25898),
			strongest = true,
		},
		{
			key = "salvation",
			ranks = { 1038 },
			group = { 25895 },
			groupCast = Greater(25895),
			-- Your party or raid only (target 57), as on vanilla.
			groupOnly = true,
		},
		{
			key = "light",
			ranks = { 27144, 19979, 19978, 19977 },
			group = { 27145, 25890 },
			groupCast = Greater(27145, 25890),
		},
		{
			key = "sanctuary",
			ranks = { 27168, 20914, 20913, 20912, 20911 },
			group = { 27169, 25899 },
			talent = true,
			groupCast = Greater(27169, 25899),
		},
	},

	WARLOCK = {
		{
			key = "breath",
			ranks = { 5697 },
			group = { 131 }, -- a shaman's Water Breathing, as on vanilla
			neverSelf = true,
			switchable = true,
			-- For a favour returned and a request by name alone, as on vanilla.
			returnOnly = true,
		},
		-- Vanilla's Detect Invisibility for your group, with the one rank this
		-- client kept (132, level 26; SpellEffect target 21, any friendly target).
		{
			key = "detectgroup",
			ranks = { 132 },
			membersOnly = true,
			optIn = true,
			neverSelf = true,
			gift = "detectinvis",
		},
	},

	WARRIOR = {
		{
			key = "battleshout",
			ranks = { 2048, 25289, 11551, 11550, 11549, 6192, 5242, 6673 },
			selfCast = true,
			partyOnly = true,
			recipientMelee = true,
		},
		-- After Battle Shout, so Automatic gives that first. Nothing in the
		-- client's data makes the two exclusive: a party can wear both.
		{
			key = "commandingshout",
			ranks = { 469 },
			selfCast = true,
			partyOnly = true,
		},
	},
}

-- Earth Shield for the tank (1.11.11): the three ranks TBC_OWN's shield family
-- holds (974 at 50, 32593 at 60, 32594 at 70, SpellLevels; a Restoration talent,
-- Talent 1698), ten minutes and six charges, on target 21, any ally. "Earth
-- Shield can only be placed on one target at a time." The family keeps it as
-- your own shield on you; this is the cast on somebody else, held to the tank
-- (oneTarget), with its switch on Who to buff as a shaman's one buff for others.
TBC.SHAMAN = {
	{ key = "earthshieldtank", ranks = { 32594, 32593, 974 }, oneTarget = true, neverSelf = true,
		talent = true, switchable = true },
}

-- The levels of the ranks above that vanilla's RANK_LEVEL does not have
-- (SpellLevels, same build). No other set names these ids, so adding them
-- where every set looks changes nothing anywhere else. The shouts have none,
-- as on vanilla.
for id, level in pairs({
	[27126] = 70, [25389] = 70, [25433] = 68, [26990] = 70, [26992] = 64,
	[27142] = 65, [27140] = 70, [27144] = 69, [25312] = 70,
	[27168] = 70,
	-- And Burning Crusade's ranks of the group versions (see vanilla's).
	[27127] = 70, [25392] = 70, [32999] = 70, [39374] = 70, [26991] = 70,
	[27143] = 65, [27141] = 70, [27145] = 69, [27169] = 70,
}) do
	ns.RANK_LEVEL[id] = level
end

-- What each class puts on itself alone, as VANILLA_OWN, with every family's
-- Burning Crusade ranks and members: Molten Armor, Fel Armor, Crusader Aura,
-- Aspect of the Viper, Water Shield (trained at 62 here, no talent) and Earth
-- Shield. Without them one of those up would read as none of the family up,
-- and "Myself" would offer a spell that replaces it.
local TBC_OWN = {
	MAGE = {
		{
			key = "armor",
			label = L["Armor"],
			spells = {
				-- Frost Armor 1-3, then Ice Armor 1-5 from level 30: one line.
				{ key = "frostarmor", ranks = { 27124, 10220, 10219, 7320, 7302, 7301, 7300, 168 } },
				{ key = "magearmor", ranks = { 27125, 22783, 22782, 6117 } },
				{ key = "moltenarmor", ranks = { 30482 } },
			},
			dungeon = "magearmor", -- the mana back in a long fight
		},
		-- Dampen or Amplify Magic, as on Classic Era (VANILLA_OWN), with the
		-- ranks Burning Crusade added.
		{ key = "magicmod", optIn = true,
			spells = {
				{ key = "dampenmagic", ranks = { 33944, 10174, 10173, 8451, 8450, 604 }, solo = "dampenAlone", foe = true },
				{ key = "amplifymagic", ranks = { 33946, 27130, 10170, 10169, 8455, 1008 }, solo = "amplifyAlone", foe = true },
			} },
		-- Mana Shield, and Fire Ward or Frost Ward, as on Classic Era
		-- (VANILLA_OWN), with the ranks Burning Crusade added.
		{ key = "manashield", optIn = true, brief = true,
			spells = { { key = "manashield", ranks = { 27131, 10193, 10192, 10191, 8495, 8494, 1463 } } } },
		{ key = "icebarrier", optIn = true, brief = true,
			spells = { { key = "icebarrier", ranks = { 33405, 27134, 13033, 13032, 13031, 11426 }, foe = true } } },
		{ key = "ward", label = L["Fire Ward or Frost Ward"], optIn = true, brief = true,
			spells = {
				{ key = "fireward", ranks = { 27128, 10225, 10223, 8458, 8457, 543 } },
				{ key = "frostward", ranks = { 32796, 28609, 10177, 8462, 8461, 6143 } },
			} },
	},

	PRIEST = {
		{ key = "innerfire",
			spells = { { key = "innerfire", ranks = { 25431, 10952, 10951, 1006, 602, 7128, 588 }, charges = 20 } } },
		-- Racials, each with a seventh rank: Touch of Weakness the undead's and
		-- now the blood elf's, Shadowguard the troll's (SkillLineAbility's
		-- race masks).
		{ key = "touchofweakness",
			spells = { { key = "touchofweakness", ranks = { 25461, 19266, 19265, 19264, 19262, 19261, 2652 } } } },
		{ key = "shadowguard",
			spells = { { key = "shadowguard", ranks = { 25477, 19312, 19311, 19310, 19309, 19308, 18137 }, charges = 3 } } },
		-- Vanilla's Shadowform, the same talent (Talent 521) and the same form with
		-- no timer here; every priest buff castable in it (SpellShapeshift, form 28).
		{ key = "shadowform", toggle = true,
			spells = { { key = "shadowform", ranks = { 15473 }, talent = true } } },
	},

	WARLOCK = {
		{
			-- The family keeps vanilla's key, so a pick made there still reads.
			key = "demonarmor",
			label = L["Armor"],
			spells = {
				-- Demon Skin 1-2, then Demon Armor 1-6 from level 20: one line.
				{ key = "demonarmor", ranks = { 27260, 11735, 11734, 11733, 1086, 706, 696, 687 } },
				{ key = "felarmor", ranks = { 28189, 28176 } },
			},
			-- "Only one type of Armor spell can be active on the Warlock": the
			-- spell power for a dungeon, the armor out in the world.
			dungeon = "felarmor",
		},
		-- Vanilla's, with the one rank this client kept (132, level 26).
		{ key = "detectinvis", optIn = true,
			spells = { { key = "detectinvis", ranks = { 132 }, anyCaster = true, castOnOthers = true } } },
	},

	PALADIN = {
		{
			key = "aura",
			label = L["Aura"],
			spells = {
				{ key = "devotionaura", ranks = { 27149, 10293, 10292, 1032, 10291, 643, 10290, 465 } },
				{ key = "retributionaura", ranks = { 27150, 10301, 10300, 10299, 10298, 7294 } },
				{ key = "concentrationaura", ranks = { 19746 } },
				{ key = "shadowresaura", ranks = { 27151, 19896, 19895, 19876 } },
				{ key = "frostresaura", ranks = { 27152, 19898, 19897, 19888 } },
				{ key = "fireresaura", ranks = { 27153, 19900, 19899, 19891 } },
				{ key = "sanctityaura", ranks = { 20218 }, talent = true },
				-- Mounted speed: up counts as your choice, but nobody wants to be
				-- reminded to ride faster, so Automatic never picks it.
				{ key = "crusaderaura", ranks = { 32223 }, neverAuto = true },
			},
			toggle = true,
			shared = true,
		},
		{
			key = "righteousfury",
			spells = { { key = "righteousfury", ranks = { 25780 } } },
			tank = true, -- Automatic reminds you only while you tank
		},
	},

	HUNTER = {
		{
			key = "aspect",
			label = L["Aspect"],
			spells = {
				{ key = "aspecthawk", ranks = { 27044, 25296, 14322, 14321, 14320, 14319, 14318, 13165 } },
				{ key = "aspectmonkey", ranks = { 13163 } },
				{ key = "aspectwild", ranks = { 27045, 20190, 20043 } },
				{ key = "aspectbeast", ranks = { 13161 } },
				{ key = "aspectviper", ranks = { 34074 } },
				-- Up counts as your choice; Automatic never runs you everywhere.
				{ key = "aspectcheetah", neverAuto = true, ranks = { 5118 } },
				{ key = "aspectpack", neverAuto = true, ranks = { 13159 } },
			},
			toggle = true,
			shared = true,
		},
		{
			key = "trueshot",
			spells = { { key = "trueshot", ranks = { 27066, 20906, 20905, 19506 }, talent = true } },
			shared = true,
		},
	},

	SHAMAN = {
		{
			key = "shield",
			label = L["Shield"],
			spells = {
				{ key = "lightningshield", ranks = { 25472, 25469, 10432, 10431, 8134, 945, 905, 325, 324 }, charges = 3 },
				{ key = "watershield", ranks = { 33736, 24398 }, charges = 3 },
				-- A Restoration talent, and "only one Elemental Shield can be
				-- active on a target" (Spell 974, 32593, 32594): a shaman wearing
				-- his own has chosen it, and one wearing another shaman's has had
				-- it chosen for him, so either way the family is up (anyCaster),
				-- talent or not. Never Automatic's pick, being the one for the tank;
				-- and so, on you from another shaman, a favour (castOnOthers).
				{ key = "earthshield", ranks = { 32594, 32593, 974 }, castOnOthers = true,
					talent = true, neverAuto = true, charges = 6,
					anyCaster = true },
			},
		},
		-- A shaman's weapon imbues (1.11.3): one on the main hand at a time, and up is
		-- the main hand carrying an enchant of the Imbue kind, whichever (Core.lua,
		-- ReadImbue), so the family is up when any of them is. The client data does
		-- not say which enchant is which spell, so Automatic cannot remember the one
		-- you had on: it takes the first you know, Windfury ahead of the rest, and a
		-- pick holds one. The ranks are the ones every client has.
		{
			key = "shamanimbue",
			label = L["Weapon imbue"],
			imbue = true,
			enchantKind = "imbue",
			spells = {
				{ key = "windfuryweapon", ranks = { 25505, 16362, 10486, 8235, 8232 } },
				{ key = "flametongueweapon", ranks = { 25489, 16342, 16341, 16339, 8030, 8027, 8024 } },
				{ key = "frostbrandweapon", ranks = { 25500, 16356, 16355, 10456, 8038, 8033 } },
				{ key = "rockbiterweapon", ranks = { 25485, 25479, 16316, 16315, 16314, 10399, 8019, 8018, 8017 } },
			},
		},
	},

	DRUID = {
		{
			key = "omen",
			spells = { { key = "omen", ranks = { 16864 }, talent = true } },
		},
		-- Vanilla's Moonkin Form (Talent 793, level 40, no timer); Tree of Life is
		-- another form, and in it nothing of this is asked for (`form`).
		{ key = "moonkinform", toggle = true, form = true,
			spells = { { key = "moonkinform", ranks = { 24858 }, talent = true } } },
	},
}

-- Burning Crusade's own of 1.11.11 (wago.tools, build 2.5.6.69795):
--   Demonic Sacrifice and Soul Link, vanilla's family, with the Felguard's Touch
--     of Shadow (35701, 30 minutes, lost on death) among the sacrifice's auras.
--     Soul Link (19028, Talent 1282) still has Demonic Sacrifice (Talent 1281) for
--     its PrereqTalent, and its aura 25228 has no timer.
--   Tree of Life (33891): Restoration's 41-point talent (Talent 1791, level 50), a
--     form (SpellEffect aura 36, form 2) with no timer, lost on death (Attributes_3
--     0x0): a toggle, never asked for in another form (`form`), after Moonkin Form,
--     which no druid has beside it (both are 41-point talents). In it a druid
--     casts only heals over time and a few more; what it refuses the client calls
--     unusable, and nothing of it is offered there.
do
	table.insert(TBC_OWN.WARLOCK, 2, { key = "demonicsacrifice", toggle = true,
		spells = {
			{ key = "soullink", ranks = { 19028, 25228 }, talent = true },
			{ key = "demonicsacrifice", ranks = { 18788, 18789, 18790, 18791, 18792, 35701 }, talent = true },
		} })
	TBC_OWN.DRUID[#TBC_OWN.DRUID + 1] = { key = "treeoflife", toggle = true, form = true,
		spells = { { key = "treeoflife", ranks = { 33891 }, talent = true } } }
	-- Unending Breath on yourself while you swim, as on Classic Era (SelfBreath):
	-- 5697 and Water Breathing 131 both here (build 2.5.6.69795).
	table.insert(TBC_OWN.WARLOCK, 1, SelfBreath({ 131 }))
end

-- The forms Mark of the Wild (`shiftsOut`) drops you out of on the press, which
-- wait while one is queued for somebody (`shiftedOut`, Queue.lua FormWaits):
-- Moonkin Form on Classic Era and Burning Crusade, and Burning Crusade's Tree of
-- Life, whose own text (33891, build 2.5.6.69795) lists what it casts: "you can
-- only cast Swiftmend, Innervate, Nature's Swiftness, Rebirth, Barkskin, poison
-- removing and healing over time spells". Season of Discovery's tree (439733) refuses
-- only harmful spells, and Forever's Mark has no `shiftsOut`.
-- Demonic Sacrifice's auras last half an hour (two hours on Forever) and are
-- offered again once gone, never topped up: a toggle with a timer (`timed`).
-- Soul Link's 25228 is an area aura the demon puts on you (SpellEffect 143 on
-- Burning Crusade; 119, the pet's area aura that reaches its owner, on Classic
-- Era 1.15.9.70003 and Forever 1.60.1.70790), so the client names your pet as
-- its caster (`byPet`) on all three. Until 1.11.13 only Burning Crusade's was
-- read so, and Forever offered Soul Link again over one already up.
do
	for _, list in ipairs({ VANILLA_OWN.DRUID, TBC_OWN.DRUID }) do
		for _, family in ipairs(list) do
			if family.key == "moonkinform" or (list == TBC_OWN.DRUID and family.key == "treeoflife") then
				family.shiftedOut = true
			end
		end
	end
	for _, list in ipairs({ VANILLA_OWN.WARLOCK, TBC_OWN.WARLOCK }) do
		for _, family in ipairs(list) do
			if family.key == "demonicsacrifice" then
				family.timed = true
				for _, spell in ipairs(family.spells) do
					if spell.key == "soullink" then spell.byPet = true end
				end
			end
		end
	end
end

-- Tracking as on vanilla, every id there in this client too, and Find Fish
-- (43308, the Weather-Beaten Journal's): only one tracking is on at a time,
-- so with it missing here, Find Fish on would read as none and have another
-- offered over it.
do
	local spells = {}
	for _, spell in ipairs(TRACKING.spells) do spells[#spells + 1] = { key = spell.key, ranks = spell.ranks } end
	spells[#spells + 1] = { key = "findfish", ranks = { 43308 } }
	-- throughDeath: Core.lua reads a tracking the list shows on as off after a
	-- death only where a death drops it (vanilla content, Forever); left as
	-- the list says here.
	local tracking = { key = TRACKING.key, label = TRACKING.label, tracking = true, toggle = true, throughDeath = true, spells = spells }
	for _, class in ipairs({ "MAGE", "PRIEST", "WARLOCK", "PALADIN", "HUNTER", "SHAMAN", "DRUID", "WARRIOR", "ROGUE" }) do
		TBC_OWN[class] = TBC_OWN[class] or {}
		table.insert(TBC_OWN[class], tracking)
		-- This client's stones, oils, poisons and lures (above), ahead of it.
		AddEnhancements(TBC_OWN[class], class, ENHANCEMENTS.tbc)
		AddFood(TBC_OWN[class], "tbc")
	end
end

-- Burning Crusade's: Classic Era's, with the sixth Arcane Intellect (27126
-- +40), the seventh Fortitude (25389 +79), the fifth Divine Spirit (25312 +50)
-- and the three fifth scrolls (Intellect 33078 +20, Stamina 33081 +20, Spirit
-- 33080 +30). SpellEffect, build 2.5.6.69795.
local TBC_STAT = {}
for id, value in pairs(VANILLA_STAT) do TBC_STAT[id] = value end
for id, value in pairs({ [27126] = 40, [25389] = 79, [25312] = 50, [33078] = 20, [33081] = 20, [33080] = 30 }) do
	TBC_STAT[id] = value
end

local TBC_SET = setmetatable({
	name = "tbc",
	buffs = TBC,
	own = TBC_OWN,
	statValue = TBC_STAT,
	-- Vanilla's, with the sixth Soulstone (27239).
	favourOnly = { 546, 27239, 20765, 20764, 20763, 20762, 20707 },
	-- Vanilla's druid auras, and the party auras Burning Crusade added (Wowhead
	-- TBC Classic, "Apply Area Aura" each): Tree of Life's (34123), and a
	-- draenei's Heroic Presence (6562) and Inspiring Presence (28878).
	notFavour = { [24932] = true, [24907] = true, [34123] = true, [6562] = true, [28878] = true },
}, { __index = VANILLA_SET })

---------------------------------------------------------------------------
-- WoW Forever: a mage's scrolls
---------------------------------------------------------------------------

-- Forever's own: scrolls a mage finds -- in a Bundle of Scrolls from Study,
-- or by deciphering an untranslated scroll with Comprehend Scroll (both
-- Comprehension spells) -- and reads from the bags, a familiar and a weapon
-- imbue. "For mages, it would be handy to
-- include the mage-specific scroll buffs as reminders", a player on
-- CurseForge. Items, not spells, so Core.lua reads them apart (the scrolls):
-- offered only with one in the bags, at the level it asks for and, for an
-- imbue, on the weapon it fits, and used with /use item:<id> (Prompt/Macro.lua).
-- Every id is the client's own (ItemSparse, ItemXItemEffect, ItemEffect,
-- SpellEffect, SpellEquippedItems and SpellItemEnchantment, build
-- 1.60.1.70532); Rat Familiar, Chillknife and Lesser Flame were also read off
-- a level-12 mage's bags in game.
--
-- Each family is a family as above, with:
--   scroll    its spells are scrolls: { key, item (the item id), level (the
--             level it asks for), ranks = { the spell its use casts } }, best
--             first: the order Automatic falls back on and breaks a tie by,
--             since it ranks the imbues by the school your talents favour
--             (IMBUE_SCHOOL, below; Core.lua, Best). The scroll's name is that spell's, as the client
--             names it; nameFromItem takes the item's instead, and is the
--             name until the client has loaded the item.
--   imbue     up is the main hand carrying an enchant of the Imbue kind, a
--             scroll's or any other (never a wizard oil, which is a Temporary
--             one and stays beside it, nor a permanent enchant), rather than
--             an aura (Core.lua, ReadImbue); each scroll names its `enchant`
--             and the `weapon` it fits (the weapon's item subclass).
--   enchantKind  the kind the family's enchants are listed as, as for the
--             weapon enhancements (above). Every scroll's use is SpellEffect
--             360, an imbue (wago.tools, 1.60.1.70532).
local CAMELOT_OWN = {}
do
	local STAFF, DAGGER, SWORD = 10, 15, 7
	-- The use casts the familiar's own aura (Intellect, an hour).
	local FAMILIAR = {
		key = "familiar",
		label = L["Familiar"],
		scroll = true,
		isScroll = true,
		still = true,
		spells = {
			{ key = "catfamiliar", item = 277493, level = 25, ranks = { 1302303 } },
			{ key = "frogfamiliar", item = 277483, level = 16, ranks = { 1302285 } },
			{ key = "ratfamiliar", item = 275069, level = 5, ranks = { 1296202 } },
		},
	}
	-- The use is aimed at an item (Targets 16), as an oil's is: the macro hands
	-- it the main-hand weapon with /use 16 (Prompt/Macro.lua). It lasts an hour.
	local IMBUE = {
		key = "imbue",
		label = L["Weapon imbue"],
		scroll = true,
		imbue = true,
		enchantKind = "imbue",
		isScroll = true,
		still = true,
		spells = {
			{ key = "imbuegreaterflame", item = 277500, level = 46, ranks = { 1302311 }, enchant = 8716, weapon = STAFF },
			{ key = "imbuegreaterfrost", item = 277501, level = 46, ranks = { 1302312 }, enchant = 8717, weapon = STAFF },
			{ key = "imbueprecision", item = 277502, level = 46, ranks = { 1302310 }, enchant = 8718, weapon = STAFF },
			{ key = "imbueaccuracy", item = 277494, level = 25, ranks = { 1302306 }, enchant = 8711, weapon = STAFF },
			{ key = "imbuequickening", item = 277495, level = 25, ranks = { 1302307 }, enchant = 8712, weapon = STAFF },
			{ key = "imbuebalefrost", item = 277496, level = 25, ranks = { 1302305 }, enchant = 8714, weapon = STAFF },
			{ key = "imbueflame", item = 277497, level = 25, ranks = { 1302304 }, enchant = 8713, weapon = STAFF },
			{ key = "imbuemanablade", item = 277498, level = 25, ranks = { 1302308 }, enchant = 8715, weapon = DAGGER },
			{ key = "imbuefrost", item = 277485, level = 16, ranks = { 1302283 }, enchant = 8709, weapon = STAFF },
			{ key = "imbuestriking", item = 277486, level = 16, ranks = { 1302217 }, enchant = 8708, weapon = STAFF },
			{ key = "imbuebaleflame", item = 277487, level = 16, ranks = { 1302219 }, enchant = 8706, weapon = STAFF },
			{ key = "imbueiceknife", item = 277488, level = 16, ranks = { 1302284 }, enchant = 8710, weapon = DAGGER },
			{ key = "imbuespark", item = 277489, level = 16, ranks = { 1302227 }, enchant = 8707, weapon = SWORD },
			-- The client's data points this one at Lesser Flame's spell and
			-- enchant, so the spell's name would be Lesser Flame's: named by
			-- the item, and by this until the client has loaded the item.
			-- Ranked with the level-5 scrolls, just above Lesser Flame, since
			-- what it puts on is Lesser Flame's +4 Fire (SpellItemEnchantment
			-- 8700; Wowhead Forever's tooltip for 277503 says as much): fourth
			-- in the list, Automatic used it over Flame's +12 at 46. Recheck
			-- when a build gives 277503's ItemEffect a spell of its own. Before
			-- Lesser Flame, the twin order ImbueScroll and the top-up rely on.
			{ key = "imbuespellbreak", item = 277503, level = 46, ranks = { 1295720 }, enchant = 8700, weapon = STAFF,
				nameFromItem = L["Imbue Spellbreak"] },
			{ key = "imbuelesserflame", item = 274947, level = 5, ranks = { 1295720 }, enchant = 8700, weapon = STAFF },
			{ key = "imbuechillknife", item = 275067, level = 5, ranks = { 1296225 }, enchant = 8698, weapon = DAGGER },
		},
	}
	-- What Automatic weighs (Core.lua, Best): an imbue's school and the spell
	-- damage of that school it adds, by item. Precision, Accuracy, Quickening,
	-- Striking, Manablade, Iceknife, Spark and Chillknife are of no school:
	-- they come after the favoured school's, ahead of the other's.
	local IMBUE_SCHOOL = {
		[277500] = { "fire", 20 }, [277501] = { "frost", 20 }, [277497] = { "fire", 12 }, [277485] = { "frost", 8 },
		[274947] = { "fire", 4 }, [277503] = { "fire", 4 }, [277487] = { "fire" }, [277496] = { "frost" },
	}
	for _, spell in ipairs(IMBUE.spells) do
		local school = IMBUE_SCHOOL[spell.item]
		if school then spell.school, spell.power = school[1], school[2] end
	end
	IMBUE.ranked = true
	-- Find Treasure, the dwarf's own tracking, stays on beside Find Herbs or
	-- Find Minerals here (a dwarf on Forever, on CurseForge: "I can have both
	-- find treasure and a profession tracking up"; all three are SpellEffect
	-- aura 45 at 1.60.1.70790, so it is the server that lets them share), where
	-- Classic Era and Burning Crusade keep one tracking on at a time. So on this
	-- client it is a family of its own, after Tracking, which keeps the rest:
	-- with Find Treasure on, a gathering tracking off is still reminded, and the
	-- other way about. No word of its own: named by the spell. `onceUp`, so a
	-- dwarf who has never had it on is never asked to put it up (Core.lua,
	-- AutoAnswer); a memory or a pick of it on Tracking moves across
	-- (ns.ClampSettings). Both tables shared by every class's list, as above.
	local CAMELOT_TRACKING = { key = TRACKING.key, label = TRACKING.label, tracking = true, toggle = true, spells = {} }
	for _, spell in ipairs(TRACKING.spells) do
		if spell.key ~= "findtreasure" then
			CAMELOT_TRACKING.spells[#CAMELOT_TRACKING.spells + 1] = { key = spell.key, ranks = spell.ranks }
		end
	end
	local FIND_TREASURE = { key = "findtreasure", tracking = true, toggle = true, onceUp = true,
		spells = { { key = "findtreasure", ranks = { 2481 } } } }
	-- Vanilla's lists, with the mage's two after the armor. Forever made Omen
	-- of Clarity a passive every druid has from 20 (16864: Attributes_0 0x40,
	-- no duration): nothing to cast, so a druid there has tracking alone. Not
	-- Classic Era's stones, oils and poisons either: Forever's own (above), from
	-- its own item data, go in their place.
	for class, families in pairs(VANILLA_OWN) do
		local list = {}
		for _, family in ipairs(families) do
			if family.key ~= "omen" and not family.enhance and not family.bagged then list[#list + 1] = family end
		end
		for i, family in ipairs(list) do
			if family == TRACKING then
				list[i] = CAMELOT_TRACKING
				table.insert(list, i + 1, FIND_TREASURE)
				break
			end
		end
		AddEnhancements(list, class, ENHANCEMENTS.camelot)
		AddFood(list, "camelot")
		CAMELOT_OWN[class] = list
	end
	table.insert(CAMELOT_OWN.MAGE, 2, FAMILIAR)
	table.insert(CAMELOT_OWN.MAGE, 3, IMBUE)
end

-- Demonic Pact (GitHub issue 18), Forever's Demonology capstone at 40: spell
-- 425464 (TraitDefinition 135421, a passive, SpellMisc Attributes_0 0x40, one
-- dummy aura on the warlock, SpellEffect 6 aura 4), whose text on 1.60.1.70790
-- and 1.60.1.70938 reads "Your Demonic Sacrifice effect is no longer cancelled
-- by summoning a different Demon pet. Resummoning the sacrificed pet will still
-- cancel the effect." Without it Demonic Sacrifice (18788) says "The effect is
-- canceled if any Demon is summoned" and Soul Link (19028) lasts "as long as the
-- Demon is active", so the two never stand together and vanilla's one family
-- holds them as a choice. With it they do: sacrifice one demon, summon another,
-- link to that one. So on Forever the family is copied, its Soul Link counted
-- known only without the Pact (`notWithSpell`), and Soul Link has a family of its
-- own after it, known only with the Pact (`needsSpell`), reminded beside the
-- sacrifice and after it: the sacrifice takes the demon out that Soul Link needs.
-- The probe asks the client whether 425464 is known (Core.lua, the same call
-- Blizzard's IsPlayerSpell makes), at login and at every SPELLS_CHANGED, which a
-- talent learned or unlearned fires. Classic Era keeps its family as it was: 425464
-- there is Season of Discovery's rune of the same name, another thing entirely.
do
	local DEMONIC_PACT = 425464
	local list = CAMELOT_OWN.WARLOCK
	for i, family in ipairs(list) do
		if family.key == "demonicsacrifice" then
			local copy = {}
			for k, v in pairs(family) do copy[k] = v end
			copy.spells = {}
			for j, spell in ipairs(family.spells) do
				local each = {}
				for k, v in pairs(spell) do each[k] = v end
				if each.key == "soullink" then each.notWithSpell = DEMONIC_PACT end
				copy.spells[j] = each
			end
			-- Said on the page: with the Pact, Soul Link has its own switch.
			copy.splitTo = "soullink"
			list[i] = copy
			table.insert(list, i + 1, { key = "soullink", toggle = true, pact = true,
				spells = { { key = "soullinkpact", ranks = { 19028, 25228 }, talent = true, byPet = true,
					needsSpell = DEMONIC_PACT } } })
			break
		end
	end
end

-- Making a Firestone or a Spellstone (GitHub issue 18): the warlock's stone
-- family above is offered only with a stone in the bags. This one, Forever's
-- alone and off until it is turned on (`optIn`), offers the spell that makes one
-- when the create spell is known, no stone of the family is in the bags, none is
-- on the main-hand weapon (`makes`: the family whose bags and hand are read, Core.lua
-- ReadOwnFamily) and a Soul Shard is (`reagent`, item 6265: SpellReagents gives
-- every rank one; a Soul Shard is no vendor's, so Forever's Reagent Economy perk
-- does not waive it). Once one is made, the stone family offers to use it. The
-- create spells and their levels (wago.tools 1.60.1.70790 and 1.60.1.70938, SpellLevels,
-- SpellEffect 24 for the item made): Create Firestone 6366 (Lesser, 28), 17951
-- (36), 17952 (Greater, 46), 17953 (Major, 56); Create Spellstone 2362 (36), 17727
-- (Greater, 48), 17728 (Major, 60). `items` names what each makes, and `school`
-- the kind: Automatic makes the kind your talents favour, else the kind last on
-- the weapon (Core.lua, AutoAnswer). A toggle: nothing to top up.
do
	local list = CAMELOT_OWN.WARLOCK
	for i, family in ipairs(list) do
		if family.kind == "warlockstone" then
			table.insert(list, i + 1, { key = "makestone", label = L["Make a Firestone or Spellstone"], optIn = true,
				toggle = true, makes = "warlockstone", reagent = 6265, slot = 16, still = true,
				spells = {
					{ key = "createfirestone", ranks = { 17953, 17952, 17951, 6366 }, needsWeapon = true,
						items = { 13701, 13700, 13699, 1254 } },
					{ key = "createspellstone", ranks = { 17728, 17727, 2362 }, needsWeapon = true,
						items = { 13603, 13602, 5522 } },
				} })
			for _, spell in ipairs(list[i + 1].spells) do
				spell.school = spell.key == "createfirestone" and "fire" or "shadow"
			end
			break
		end
	end
end

-- Two Season of Discovery runes for Classic Era alone, added to its lists after
-- Forever's were copied from them (above): Forever's data has both spells, and
-- nothing there teaches either. Molten Armor (428741) has no SkillLineAbility
-- row and no trait on Forever 1.60.1.70790, and Heart of the Lion is in no trait
-- and not in Forever's own buff-reminder data, where the Viper
-- and the Falcon are.
do
	-- Molten Armor, the mage's rune (wago.tools, Classic Era 1.15.9.70003): 30
	-- minutes, level 1, "Only one type of Armor spell can be active on the Mage
	-- at any time". A family of its own for this client, since Forever's armor
	-- is the same table: first, so Automatic takes it over Frost Armor out in
	-- the world once it is known; Mage Armor stays the dungeon pick.
	local list = VANILLA_OWN.MAGE
	for i, family in ipairs(list) do
		if family.key == "armor" then
			local copy = {}
			for field, value in pairs(family) do copy[field] = value end
			copy.spells = { { key = "moltenarmor", ranks = { 428741 } } }
			for _, spell in ipairs(family.spells) do copy.spells[#copy.spells + 1] = spell end
			list[i] = copy
		end
	end
	-- Heart of the Lion, the hunter's rune (409580, level 1): a party aura with no
	-- timer (SpellDuration -1), stats for everybody near and more for the hunter.
	-- What it puts on everybody near, the hunter too, is 409583 (SpellEffect aura
	-- 226 on the caster, 409583's aura 137 on the party, 15 seconds a pulse). Not
	-- `shared`: 409580 on the caster alone carries the hunter's extra total stats
	-- (aura 137, target 1), which another hunter's 409583 never gives. A toggle,
	-- after Trueshot.
	local hunter = VANILLA_OWN.HUNTER
	for i, family in ipairs(hunter) do
		if family.key == "trueshot" then
			table.insert(hunter, i + 1, { key = "heartofthelion", toggle = true,
				spells = { { key = "heartofthelion", ranks = { 409583, 409580 } } } })
			break
		end
	end
end

-- Two more Season of Discovery runes for Classic Era alone (1.11.11; wago.tools,
-- 1.15.9.70003), which Forever's data has and nothing there teaches (no
-- SkillLineAbility row for Tree of Life, no TraitDefinition for either):
--   Tree of Life (439733), the druid's cloak rune (Engrave Cloak, 439767): a form
--     (SpellEffect aura 36, form 2) with no timer (SpellDuration -1), lost on death
--     (Attributes_3 0x0), its party aura 439745. A toggle like Moonkin Form, after
--     it, never asked for in another form (`form`). A druid who knows both is asked
--     for Moonkin Form first, one reminder at a time, and in either form the other
--     waits; with Moonkin Form's switch off he is asked for the tree.
--   Spirit of the Alpha (408696) on a shaman who tanks: his own, held to the tank's
--     role (`tank`), thirty minutes. Loyal Beta (443320), which a cast on somebody
--     else gives him, is the family up too: his went to another, and "a target
--     cannot have both". Another shaman's on him fills it (`anyCaster`), and is
--     that shaman's favour (castOnOthers).
do
	local druid = VANILLA_OWN.DRUID
	for i, family in ipairs(druid) do
		if family.key == "moonkinform" then
			table.insert(druid, i + 1, { key = "treeoflife", toggle = true, form = true,
				spells = { { key = "treeoflife", ranks = { 439733 }, talent = true } } })
			break
		end
	end
	local shaman = VANILLA_OWN.SHAMAN
	for i, family in ipairs(shaman) do
		if family.key == "shamanimbue" then
			table.insert(shaman, i + 1, { key = "spiritofthealpha", tank = true,
				spells = { { key = "spiritofthealpha", ranks = { 408696, 443320 }, talent = true, castOnOthers = true,
					anyCaster = true } } })
			break
		end
	end
	-- The tree's party aura lands again each time you walk back into its reach, as
	-- Moonkin Aura's does: nobody's favour.
	VANILLA_SET.notFavour[439745] = true
end

-- Forever's own: the vanilla tables less what its client deleted or moved,
-- copied entry by entry, since Classic Era still needs them as they are and
-- BuildBuffLookups writes class, order and auraIds onto the chosen set's.
-- Blessing of Sanctuary (20911-20914, Greater 25899) has no SpellName there,
-- and since build 1.60.1.70790 neither have Blessing of Salvation (1038,
-- Greater 25895) or Blessing of Light (19977-19979, Greater 25890), which that
-- build deleted: a paladin there was told Manners was wrong about spells the
-- game no longer has. Kings and Divine Spirit are trained there (SpellLevels
-- 20, and 30 to 60), in neither talent tree. A real table rather than an __index, because the
-- lookups walk ns.BUFFS with pairs.
--
-- WoW Forever's camping features put an aura on everybody who sits by them, an
-- hour long, each "mutually exclusive with" one class buff in the feature's own
-- text (Spell.Description, build 1.60.1.70790) and, for three of them, the very
-- aura that buff is (SpellEffect: MOD_STAT, aura 29, on the same stat), as a
-- scroll's is:
--
--   First Aid Kit (1307244)   Boosted Stamina 1230124     Power Word: Fortitude
--   Incense Candle (1307251)  Boosted Intellect 1229513   Arcane Intellect
--   Faction Banner (1307239,  Boosted Spirit 1229718      Divine Spirit
--     1307240 for the Horde)
--
-- So each is a blocker of that buff (the `blockers` field, above), weighed as
-- the scrolls are: one worth at least what your rank would land holds your
-- buff off, a lesser one is cast over. What it is worth goes by the wearer's
-- level (CAMELOT_TIERS, below). The four others are not weighed, since nothing
-- in the data says the game refuses the weaker of the two: the Enchanted Lute's
-- Boosted Stats (1230653: armor, stats and resistances, against Mark of the
-- Wild), the Lodestone's Boosted Attack Power (1230164, against Blessing of
-- Might), the Mana Well's Boosted Mana Regeneration (1230587, against Blessing
-- of Wisdom), and the Fish Bowl's Boosted Stats (1230098, against Kings: Core.lua,
-- SparesFishBowl, behind its own switch). STATUS.md has the question.
local CAMP_BLOCKER = { fortitude = 1230124, intellect = 1229513, spirit = 1229718 }
-- Those three auras are hidden on the client (SpellMisc Attributes_0 0x80, as
-- Boosted Stats, GitHub issue 20): a read by id finds nothing. What a player
-- has is Camp Benefits, whose tooltip names the feature that gives each: the
-- First Aid Kit, the Incense Candle and the Faction Banner (the Alliance
-- banner, 1307239, and the Horde's, 1307240, share the name). Spell ids,
-- build 1.60.1.71139.
local CAMP_FEATURE = { [1230124] = 1307244, [1229513] = 1307251, [1229718] = 1307239 }
-- And three more auras Forever's data calls Arcane Intellect, outside the
-- mage's rank chain (no SkillLineAbility row, no item; cast by something else):
-- 364161 +7 for an hour, 13326 +10 and 16876 +31 for half an hour, each the
-- MOD_STAT Intellect aura with Arcane Intellect's own icon (SpellMisc 135932,
-- builds 1.60.1.70790 and 70938). Somebody wearing one worth as much as your
-- rank would land is wearing Arcane Intellect, and yours is refused over it
-- ("A more powerful spell is already active"): weighed as the scrolls are.
local ALIKE_BLOCKERS = { intellect = { 364161, 13326, 16876 } }
local CAMELOT = {}
do
	local GONE = { sanctuary = true, salvation = true, light = true }
	local TRAINED = { kings = true, spirit = true }
	for class, list in pairs(VANILLA) do
		local copy = {}
		for _, buff in ipairs(list) do
			if not GONE[buff.key] then
				local entry = {}
				for field, value in pairs(buff) do entry[field] = value end
				if TRAINED[entry.key] then entry.talent = nil end
				-- Forever casts it in Moonkin Form.
				entry.shiftsOut = nil
				-- And the camping buff that holds it off, with the scrolls
				-- (CAMP_BLOCKER, below): a list of its own, since the one
				-- copied is Classic Era's.
				if CAMP_BLOCKER[entry.key] and entry.blockers then
					local blockers = { CAMP_BLOCKER[entry.key] }
					for _, id in ipairs(entry.blockers) do blockers[#blockers + 1] = id end
					for _, id in ipairs(ALIKE_BLOCKERS[entry.key] or {}) do blockers[#blockers + 1] = id end
					entry.blockers = blockers
				end
				copy[#copy + 1] = entry
			end
		end
		CAMELOT[class] = copy
	end
end

-- Season of Discovery's runes above are Classic Era's to learn, not Forever's:
-- Forever 1.60.1.70790 still carries Earth Shield (408514) and Commanding Shout
-- (403215) in SpellName and SkillLineAbility (AcquireMethod 3, as every rune left
-- in its data), but no TraitDefinition row hands either out, where Forever's own
-- Water Shield, Riptide and Lava Burst each have one (134193, 134185, 134169);
-- and Beacon of Light (407613) has no SpellName there at all. So none of the
-- three is here, and a Forever shaman has nothing for others again (CAMELOT_SET's
-- `without`). Forever's Holy paladin has Oath of Light instead: a trait
-- (TraitDefinition 134825), five minutes, on target 21, any ally. "Only one Oath
-- of Light may be sworn by the Paladin at any one time."
do
	local RUNES = { earthshieldtank = true, beacon = true, commandingshout = true }
	for class, list in pairs(CAMELOT) do
		for i = #list, 1, -1 do
			if RUNES[list[i].key] then table.remove(list, i) end
		end
		if #list == 0 then CAMELOT[class] = nil end
	end
	-- Forever's Mark of the Wild takes players alone: only Thorns of a druid's
	-- buffs can go on a group member's pet (a player's report; notPets,
	-- Core.lua Castable).
	for _, buff in ipairs(CAMELOT.DRUID or {}) do
		if buff.key == "motw" then buff.notPets = true end
	end
	CAMELOT.PALADIN[#CAMELOT.PALADIN + 1] = { key = "oathoflight", ranks = { 1328548 }, oneTarget = true,
		neverSelf = true, talent = true }
end

-- Spirit of the Alpha (408696, above) is a rune like them: in Forever's SpellName
-- and SkillLineAbility (AcquireMethod 3) at 1.60.1.70790, in no TraitDefinition.
do
	local list = CAMELOT.SHAMAN or {}
	for i = #list, 1, -1 do
		if list[i].key == "spiritofthealpha" then table.remove(list, i) end
	end
	if #list == 0 then CAMELOT.SHAMAN = nil end
end

-- Forever: those buffs, and its own with the mage's scrolls. The name stays
-- "vanilla", which is the set everything else comes from. Its group versions
-- of a priest's, mage's and druid's buff reach the caster's whole party and
-- raid within 100 yards and need no target (target 56 in Forever's spell
-- data, where Classic Era's reach the target's party): groupIsRaid. The
-- Greater Blessings keep their by-class rule. Battle Shout, in every rank, has
-- the caster's raid for its target too (56) since build 1.60.1.70450, where
-- 1.60.1.70178 still had the caster's party (20), the radius unchanged (20
-- yards): so a raid member in another subgroup is reached, and the vanilla
-- subgroup rule (partyIsSubgroup) is left off here, as for the later clients.
local CAMELOT_STAT = {}
for id, value in pairs(VANILLA_STAT) do CAMELOT_STAT[id] = value end
-- Forever's Power Word: Fortitude is worth more at every rank than Classic
-- Era's (SpellEffect, build 1.60.1.70532: +4 +10 +26 +42 +56 +70); every other
-- row is Classic Era's.
for id, value in pairs({ [1243] = 4, [1244] = 10, [1245] = 26, [2791] = 42, [10937] = 56, [10938] = 70 }) do
	CAMELOT_STAT[id] = value
end

-- The camping buffs (CAMP_BLOCKER, above): what each gives a level 60, which is
-- the aura's own SpellEffect (EffectBasePointsF, build 1.60.1.70790) and its
-- row here, and what it gives below, which is in the feature's text alone
-- ("$?$PL<12[3]?$PL<24[8]..."): CAMELOT_TIERS, as { below this level, worth },
-- lowest first. About four fifths of the rank a caster of that level has, so
-- somebody of the wearer's own level casts over it, and a caster a tier behind
-- is refused. tools/audit_ids.py holds every number to the client.
for id, value in pairs({ [1230124] = 56, [1229513] = 25, [1229718] = 32 }) do
	CAMELOT_STAT[id] = value
end
-- The other Arcane Intellects (ALIKE_BLOCKERS, above), SpellEffect build
-- 1.60.1.70938.
for id, value in pairs({ [364161] = 7, [13326] = 10, [16876] = 31 }) do
	CAMELOT_STAT[id] = value
end
local CAMELOT_TIERS = {
	[1230124] = { { 12, 3 }, { 24, 8 }, { 36, 21 }, { 48, 34 }, { 60, 45 } },
	[1229513] = { { 14, 2 }, { 28, 6 }, { 42, 12 }, { 56, 18 } },
	[1229718] = { { 40, 14 }, { 50, 19 }, { 60, 27 } },
}

local CAMELOT_SET = setmetatable({ buffs = CAMELOT, own = CAMELOT_OWN, groupIsRaid = true,
	partyIsSubgroup = false }, { __index = VANILLA_SET })
CAMELOT_SET.statValue = CAMELOT_STAT
CAMELOT_SET.statTiers = CAMELOT_TIERS
CAMELOT_SET.campFeature = CAMP_FEATURE
-- Classic Era's, with the shaman: Forever gives him no Earth Shield to learn
-- (above), so he has nothing to put on anybody else.
CAMELOT_SET.without = { HUNTER = true, ROGUE = true, SHAMAN = true }

---------------------------------------------------------------------------
-- Mists of Pandaria Classic
---------------------------------------------------------------------------

-- 5.0.4 folded the raid-wide versions into the single-target spells and
-- deleted the duplicates within a class, so every list here is one id long.
--
-- Every id below is the Mists client's own (wago.tools DB2 for build
-- 5.5.4.70032: SpellName, SkillLineAbility, SpellLevels, SpellEffect,
-- SpecializationSpells) and Wowhead MoP Classic's. Each buff for others is
-- cast at target 118 there, the target alone or, when the target is in your
-- party or raid, the whole party and raid ("If target is in your party or
-- raid, all party and raid members will be affected"): a stranger can be
-- given one, so none is partyOnly. The shouts are target 56, the caster's
-- whole party and raid within 100 yards, so they need no target and reach
-- past your own subgroup (partyIsSubgroup is left off).
--
-- 5.x sorts these buffs into kinds, and two of one kind do not stack, whoever
-- cast them: Legacy of the Emperor "does not stack with similar spells such
-- as ... Blessing of Kings, or Mark of the Wild", White Tiger not with Arcane
-- Brilliance, and "Trueshot Aura does not stack with Horn of Winter or Battle
-- Shout" (warcraft.wiki.gg). So each buff that is one kind and nothing else
-- lists the other classes' of its kind as `alike` (the effects are Wowhead
-- MoP Classic's): somebody wearing one is not offered it. Arcane Brilliance
-- (spell power and crit) and Dark Intent (spell power and, since 5.2,
-- stamina) are covered only by two others together, which a list of ids
-- cannot say, so they have none.
local MISTS = {
	MAGE = {
		{
			key = "intellect",
			ranks = { 1459 }, -- Arcane Brilliance
			-- Dalaran Brilliance is the same buff learned from a different
			-- book; a target carrying it does not want ours on top.
			group = { 61316 },
			-- Not manaOnly here: 10% spell power and 5% critical strike, and
			-- the crit (SpellEffect 1459, effect 1: aura 290, 5) is the same
			-- aura Legacy of the White Tiger gives, worth as much to a warrior,
			-- a rogue, a death knight or a hunter (Focus on this client, so no
			-- mana bar either) as to a caster.
		},
	},

	PRIEST = {
		-- 10% stamina, as Dark Intent gives since 5.2 and Commanding Shout.
		{ key = "fortitude", ranks = { 21562 }, alike = { 109773, 469 } },
		-- Issue 99, the owner's request: off until ticked; one tank of your group at
		-- a time; never while it cools down; its favour is thanked with the lines
		-- written for it (gift).
		{ key = "fearward", ranks = { 6346 }, optIn = true, oneTarget = true, neverSelf = true, cooldown = true, gift = "fearward" },
	},

	DRUID = {
		-- 5% stats, as Kings and Legacy of the Emperor (the auras it lands as).
		{ key = "motw", ranks = { 1126 }, alike = { 20217, 117666, 117667 } },
	},

	-- The cast id is the aura id for these two: the Greater Blessings that used
	-- to carry their own ids are gone, so there is no group version to match.
	PALADIN = {
		-- 5% stats, as Mark of the Wild and Legacy of the Emperor: somebody
		-- wearing either is walked on to Might. First in the list, so not
		-- `strongest`: the walk already offers it ahead of Might.
		{ key = "kings", ranks = { 20217 }, alike = { 1126, 117666, 117667 } },
		{ key = "might", ranks = { 19740 } },
	},

	-- The two Legacies are different buff categories (5% stats, 5% crit), so
	-- a monk gives both, and MONK is deliberately absent from `exclusive`.
	MONK = {
		{
			key = "emperor",
			ranks = { 115921 }, -- Legacy of the Emperor
			-- The cast is a dummy (SpellEffect: effect 3, no aura) that lands as
			-- one of two auras of its own: 117666 on your party and raid when
			-- the target is in it, 117667 on a target outside it. Without them
			-- somebody wearing a monk's Legacy reads as missing it, and a
			-- stranger's Legacy on you is nobody's favour.
			group = { 117666, 117667 },
			-- 5% stats, as Kings and Mark of the Wild.
			alike = { 20217, 1126 },
		},
		{
			key = "whitetiger",
			ranks = { 116781 }, -- Legacy of the White Tiger
			-- Windwalker's alone (SpecializationSpells, spec 269), so not every
			-- monk knows it.
			talent = true,
			-- 5% crit, as Arcane Brilliance carries (either book) and a feral
			-- druid's Leader of the Pack.
			alike = { 1459, 61316, 24932 },
		},
	},

	WARLOCK = {
		{ key = "darkintent", ranks = { 109773 } },
		-- Kept because somebody might want it, and kept away from Automatic
		-- because nobody standing in a city wants to be handed water breathing.
		-- A shaman's Water Breathing (131), its group id on vanilla, is gone
		-- from this client. Its effects have no radius (Wowhead MoP Classic):
		-- the one buff here that lands on its target alone.
		{ key = "breath", ranks = { 5697 }, neverAuto = true, neverSelf = true, alone = true, switchable = true },
	},

	WARRIOR = {
		-- 10% attack power, as Horn of Winter and a hunter's Trueshot Aura.
		{ key = "battleshout", ranks = { 6673 }, selfCast = true, partyOnly = true, recipientMelee = true,
			alike = { 57330, 19506 } },
		-- The warrior's other shout: 10% stamina for the party and raid within
		-- 100 yards, five minutes (SpellEffect aura 137, target 56, radius 12;
		-- SkillLineAbility class mask 1; SpellLevels 68), as Power Word:
		-- Fortitude and Dark Intent give. After Battle Shout, so Automatic
		-- gives that first.
		{ key = "commandingshout", ranks = { 469 }, selfCast = true, partyOnly = true, alike = { 21562, 109773 } },
	},

	-- Horn of Winter is the death knight's Battle Shout: no target, the party
	-- and raid within 100 yards (Death Knight skill line, level 65).
	DEATHKNIGHT = {
		-- 10% attack power, as Battle Shout and a hunter's Trueshot Aura.
		{ key = "hornofwinter", ranks = { 57330 }, selfCast = true, partyOnly = true, alike = { 6673, 19506 } },
	},
}

-- The buffs here for one target at a time (1.11.11, oneTarget), each its
-- target's alone (`alone`): none lands on the whole party and raid as the
-- buffs above do. Build 5.5.4.70032.
do
	-- Earth Shield (974): Restoration's (SpecializationSpells, spec 264), level
	-- 26, ten minutes, nine charges (SpellAuraOptions ProcCharges 9), on target
	-- 21, any ally. "Earth Shield can only be placed on one target at a time."
	-- MISTS_OWN's shield family keeps it as your own shield on you; this is the
	-- cast on the tank, a shaman's one buff for others (switchable).
	MISTS.SHAMAN = {
		{ key = "earthshieldtank", ranks = { 974 }, oneTarget = true, neverSelf = true,
			talent = true, alone = true, switchable = true },
	}
	-- Beacon of Light (53563): Holy's (SpecializationSpells, spec 65), level 39,
	-- on target 57, a member of your party or raid, with no timer (SpellDuration
	-- -1) and lost on death (SpellMisc Attributes_3 0x0). "Only one target can be
	-- the Beacon of Light at a time." After the blessings.
	MISTS.PALADIN[#MISTS.PALADIN + 1] = { key = "beacon", ranks = { 53563 }, oneTarget = true, groupOnly = true,
		neverSelf = true, talent = true, alone = true }
	-- Symbiosis (110309): every druid's at 87 (SkillLineAbility 798, SpellLevels
	-- 87), an hour, through death (Attributes_3 0x100000), on target 57, a
	-- member of your party or raid. "Cannot be cast on other Druids", and so on
	-- no druid of yours, you included (notSelf); one link at a time, so it goes
	-- to one member who is not a druid (notOwnClass) while none of yours is on
	-- anybody. The cast's own aura (110309, aura 332 on target 1) lands on the
	-- druid; the member wears the link's other side, one aura per class
	-- (110478 to 110491, each aura 332 on target 21, named "Symbiosis" too), so
	-- those are the `group` ids that are read on a member, and the druid's own
	-- 110309 is the rank. Without them no member ever read as linked, and one
	-- another druid had linked was offered it.
	MISTS.DRUID[#MISTS.DRUID + 1] = { key = "symbiosis", ranks = { 110309 }, oneTarget = true, notOwnClass = true,
		notSelf = true, alone = true, throughDeath = true,
		group = { 110478, 110479, 110482, 110483, 110484, 110485, 110486, 110488, 110490, 110491 } }
end

-- The level each buff above is learned at on this client (SpellLevels), for
-- "skip my own class when they can cast it too". Vanilla's table has the
-- same ids at a rank's level -- 1459 and 1126 at 1, Blessing of Might at 4 --
-- so read there a level-40 mage was taken for one who could cast Arcane
-- Brilliance (58) and skipped. Legacy of the White Tiger is a talent and the
-- shouts are cast on yourself, so their levels are never read.
local MISTS_RANK_LEVEL = {
	[1459] = 58, [21562] = 22, [1126] = 62, [20217] = 30, [19740] = 81,
	[115921] = 22, [109773] = 82, [5697] = 24,
	-- Fear Ward (SpellLevels, Mists 5.5.4).
	[6346] = 54,
}
-- Symbiosis, every druid's at 87 (1.11.11). The talent and specialization
-- spells above (Earth Shield, Beacon of Light) are never read.
MISTS_RANK_LEVEL[110309] = 87

---------------------------------------------------------------------------
-- Mists: what each class puts on itself alone
---------------------------------------------------------------------------

-- As VANILLA_OWN. The armors, Inner Fire and Inner Will, Righteous Fury and
-- the aspects last until they are cancelled or you die (SpellDuration -1),
-- so those families are toggles: none is ever a top-up. A shaman's shields
-- are timed (an hour, Earth Shield ten minutes). Each family's members are the
-- ones its client text says only one of may be up: "A Mage can only have one
-- Armor spell active at a time", "You can only have Inner Will or Inner Fire
-- active at a time", "Only one Aspect can be active at a time", "Only one of
-- your Elemental Shields can be active on you at once" (Lightning, Water and
-- Earth Shield all say it).
--
-- Left out, from the same data: Fel Armor (a passive here), Trueshot Aura
-- and Omen of Clarity (passives), a paladin's seals and auras (Devotion Aura
-- is a cooldown in 5.x; the resistance auras are gone), a death knight's
-- presences and a monk's or warrior's stances (stances), and tracking: the
-- minimap's menu here is checkboxes (Blizzard_Minimap's
-- MinimapTracking_Dropdown, loaded off vanilla), several on at once, so one
-- on says nothing about the rest being wanted.
local MISTS_OWN = {
	MAGE = {
		{
			key = "armor",
			label = L["Armor"],
			spells = {
				-- Learned at 34, 54 and 80, so the first a mage knows is Molten.
				{ key = "moltenarmor", ranks = { 30482 } },
				{ key = "frostarmor", ranks = { 7302 } },
				{ key = "magearmor", ranks = { 6117 } },
			},
			toggle = true,
		},
	},

	PRIEST = {
		{
			-- Vanilla's family key, which the options window already places
			-- (Options/Window/Layout.lua). No word of its own: named by the one
			-- you know first, Inner Fire (9) before Inner Will (80).
			key = "innerfire",
			spells = {
				{ key = "innerfire", ranks = { 588 } },
				{ key = "innerwill", ranks = { 73413 } },
			},
			toggle = true,
		},
	},

	PALADIN = {
		{ key = "righteousfury", tank = true, spells = { { key = "righteousfury", ranks = { 25780 } } } },
	},

	HUNTER = {
		{
			key = "aspect",
			label = L["Aspect"],
			spells = {
				-- The talent that replaces Aspect of the Hawk, first so a hunter
				-- who took it is reminded of it rather than of the Hawk.
				{ key = "aspectironhawk", ranks = { 109260 }, talent = true },
				{ key = "aspecthawk", ranks = { 13165 } },
				-- Up counts as your choice, so none of these is ever nagged over;
				-- but nobody wants to be reminded to run everywhere or to be
				-- untrackable (a glyph's), so Automatic never picks them.
				{ key = "aspectcheetah", neverAuto = true, ranks = { 5118 } },
				{ key = "aspectpack", neverAuto = true, ranks = { 13159 } },
				{ key = "aspectbeast", neverAuto = true, ranks = { 61648 } },
			},
			toggle = true,
		},
	},

	SHAMAN = {
		{
			key = "shield",
			label = L["Shield"],
			spells = {
				-- An hour each, with no charges to spend in 5.x.
				{ key = "lightningshield", ranks = { 324 } },
				{ key = "watershield", ranks = { 52127 } },
				-- Restoration's alone (SpecializationSpells, spec 264), and
				-- mostly the tank's; but it can go on yourself, and then it is
				-- your one Elemental Shield ("only one of your Elemental
				-- Shields can be active on you at once"): up, it is your
				-- choice, and Lightning or Water Shield would replace it.
				-- Never what Automatic picks or remembers, so a healer who put
				-- it on herself once is not told to again in a group. Ten
				-- minutes, nine charges (SpellAuraOptions ProcCharges 9). Cast
				-- on the tank, it is that player's favour (castOnOthers).
				{ key = "earthshield", ranks = { 974 }, neverAuto = true, talent = true, charges = 9,
					castOnOthers = true },
			},
		},
	},

	-- WARRIOR, DEATHKNIGHT and MONK: nothing of their own that is a buff here, as
	-- above. A rogue's poisons are two families, below; Shadowform, Moonkin Form,
	-- Grimoire of Sacrifice and a shaman's weapon imbues come after them.
}

-- A rogue's poisons here are spells, not items: each puts an aura of its own id
-- on you for an hour (SpellEffect: an aura on the caster, SpellMisc's
-- 3,600,000 ms), and one lethal and one non-lethal poison may be up at once, so
-- a family is up when any one of it is. Deadly Poison is learned at 10,
-- Crippling at 20, Mind-numbing at 28 and Wound Poison at 30 (SpellLevels);
-- Leeching and Paralytic Poison are talents. The stones, oils and lures the
-- client still has as items go on every class's list, as on the others.
do
	local LETHAL = {
		key = "lethal",
		label = L["Lethal poison"],
		spells = {
			{ key = "deadlypoison", ranks = { 2823 } },
			{ key = "woundpoison", ranks = { 8679 } },
		},
	}
	local NONLETHAL = {
		key = "nonlethal",
		label = L["Non-lethal poison"],
		spells = {
			{ key = "cripplingpoison", ranks = { 3408 } },
			{ key = "mindnumbingpoison", ranks = { 5761 } },
			{ key = "leechingpoison", ranks = { 108211 }, talent = true },
			{ key = "paralyticpoison", ranks = { 108215 }, talent = true },
		},
	}
	MISTS_OWN.ROGUE = { LETHAL, NONLETHAL }
	for _, class in ipairs({ "MAGE", "PRIEST", "WARLOCK", "PALADIN", "HUNTER", "SHAMAN", "DRUID", "ROGUE",
		"WARRIOR", "DEATHKNIGHT", "MONK" }) do
		MISTS_OWN[class] = MISTS_OWN[class] or {}
		AddEnhancements(MISTS_OWN[class], class, ENHANCEMENTS.mists)
		AddFood(MISTS_OWN[class], "mists")
	end
end

-- Mists' own of four more classes (1.11.11), ahead of the items from the bags
-- (wago.tools, build 5.5.4.70032):
--   Shadowform (15473): Shadow's alone (SpecializationSpells, spec 258), level 24,
--     no timer and lost on death: a toggle, after Inner Fire, both castable in it
--     (SpellShapeshift ShapeshiftMask 0x8000000, form 28).
--   Moonkin Form (24858): Balance's alone, level 16, no timer: a toggle, and never
--     asked for in another form (`form`).
--   Grimoire of Sacrifice (108503): the level-75 talent (Talent 19295), an hour
--     (SpellDuration), its own id the aura on you; "Summoning another demon
--     cancels the effect". With no demon to sacrifice the client calls it
--     unusable, and nothing is offered.
--   A shaman's weapon imbues: each an enchant of the weapon for an hour ("Lasts
--     60 minutes", SpellEffect 54) read off the main hand as on the other Classic
--     clients (Core.lua, ReadImbue), any enchant counting there. Windfury Weapon
--     (8232) is Enhancement's and Earthliving Weapon (51730) Restoration's
--     (SpecializationSpells 263 and 264, both level 30); Flametongue (10),
--     Frostbrand (46) and Rockbiter (75) every shaman's (SkillLineAbility 924).
--     Windfury, then Earthliving, ahead of Flametongue, so Automatic takes the
--     spec's own. What goes on an Enhancement shaman's off hand is not asked for.
do
	local function At(class, index, family)
		MISTS_OWN[class] = MISTS_OWN[class] or {}
		table.insert(MISTS_OWN[class], index, family)
	end
	At("PRIEST", 2, { key = "shadowform", toggle = true,
		spells = { { key = "shadowform", ranks = { 15473 }, talent = true } } })
	At("DRUID", 1, { key = "moonkinform", toggle = true, form = true,
		spells = { { key = "moonkinform", ranks = { 24858 }, talent = true } } })
	At("WARLOCK", 1, { key = "grimoireofsacrifice",
		spells = { { key = "grimoireofsacrifice", ranks = { 108503 }, talent = true } } })
	At("SHAMAN", 2, {
		key = "shamanimbue",
		label = L["Weapon imbue"],
		imbue = true,
		spells = {
			{ key = "windfuryweapon", ranks = { 8232 }, talent = true },
			{ key = "earthlivingweapon", ranks = { 51730 }, talent = true },
			{ key = "flametongueweapon", ranks = { 8024 } },
			{ key = "frostbrandweapon", ranks = { 8033 } },
			{ key = "rockbiterweapon", ranks = { 8017 } },
		},
	})
	-- Unending Breath on yourself while you swim (SelfBreath), ahead of Grimoire of
	-- Sacrifice; no Water Breathing on this client (build 5.5.4.70032).
	At("WARLOCK", 1, SelfBreath(nil))
end

local MISTS_SET = {
	name = "mists",
	buffs = MISTS,
	own = MISTS_OWN,
	rankLevel = MISTS_RANK_LEVEL,
	-- How far a shout reaches (target 56, radius 100: Battle Shout and Horn of
	-- Winter alike). The older sets leave it out: their 20 yards are what
	-- Core.lua's ShoutReach was written for.
	shoutYards = 100,
	-- A buff cast on somebody in your party or raid lands on every one of
	-- them (target 118, radius 100: Arcane Brilliance, Dark Intent, the
	-- Legacies), so the press on one returns the others' favours too
	-- (Prompt/Press.lua, PostClick). A buff marked `alone` is the exception.
	wideCasts = true,
	-- Still one blessing per paladin in 5.5, so the walk would take away what
	-- the last click gave.
	exclusive = { PALADIN = true },
	-- Nothing depends on who is standing there (Wisdom is gone, Kings suits
	-- everybody). An empty table, so ns.CLASS_AUTO is a table on every client.
	auto = {},
	-- Not the shaman since 1.11.11: a Restoration shaman puts Earth Shield on the
	-- tank (above); the rest of the 5.x shaman buffs are auras, not casts on a
	-- person, and a shaman of another specialization has learned nothing to give.
	without = {
		HUNTER = true,
		ROGUE = true,
	},
	-- As vanilla's: class buffs Manners never offers, counted as favours only.
	-- Water Walking (Shaman, 24) and Soulstone (Warlock, 18), each the client's
	-- own id here; Fear Ward (Priest, 54) is the priest's optIn buff, fearward.
	favourOnly = { 546, 20707 },
	-- The passives that reach the party and raid within 100 yards as their own
	-- auras (Wowhead MoP Classic: "Apply Area Aura", every one), and land again
	-- each time you walk back into range: nobody's favour, as retail's paladin
	-- auras. No family holds them, the hunter's Trueshot Aura included (left
	-- out of MISTS_OWN as a passive). Trueshot Aura (19506), Leader of the Pack
	-- (24932), Moonkin Aura (24907), Unholy Aura (55610), a shaman's Grace of
	-- Air (116956), Unleashed Rage (30809), Elemental Oath (51470) and Burning
	-- Wrath (77747), and a rogue's Swiftblade's Cunning (113742).
	notFavour = {
		[19506] = true, [24932] = true, [24907] = true, [55610] = true, [116956] = true,
		[30809] = true, [51470] = true, [77747] = true, [113742] = true,
	},
}

---------------------------------------------------------------------------
-- retail: Midnight 12.1
---------------------------------------------------------------------------

-- Five class buffs are left, one per class, each an hour long and castable on
-- somebody outside your group. Death knights have nothing left, and are named
-- in `without` so the options page can say so; a paladin has Beacon of Light
-- alone, for the tank (below the table).
--
-- Every id below was checked against retail's own spell data, build
-- 12.1.0.69933 (wago.tools: SpellName, Spell, SpellEffect, SpellMisc,
-- SpellLevels, SkillLineAbility, TraitDefinition), and the tooltips on Wowhead.
-- Arcane Intellect, Fortitude, Mark of the Wild and Skyfury apply their own id
-- to the target (aura effect, ImplicitTarget 118: "if the target is in your
-- party or raid, all party and raid members will be affected"), so a stranger
-- takes them and the one id is the aura. Battle Shout's targets are 56, the
-- caster's raid within 100 yards: no target, and the whole raid rather than
-- one subgroup, which is why this set leaves partyIsSubgroup out. Each of the
-- six also triggers an eight-second "Highlight" on its caster (1271904 to
-- 1271912), which is nothing anybody else wears and is left out.
local MAINLINE = {
	MAGE = {
		{
			key = "intellect",
			ranks = { 1459 },
			-- "Increasing their Intellect by 3%": nothing to a warrior, a rogue,
			-- a hunter, a death knight or a demon hunter, none of whom has a
			-- mana bar (ChrClasses.DisplayPower). It is the Mists reasoning: a
			-- buff only a caster benefits from, which manaOnly is how this
			-- addon says, and what "Skip players it does nothing for" (on by
			-- default) promises.
			manaOnly = true,
		},
	},

	PRIEST = {
		{ key = "fortitude", ranks = { 21562 } },
	},

	DRUID = {
		{ key = "motw", ranks = { 1126 } },
	},

	-- New in 11.0, all specs, learned at 16 (Wowhead retail; retail SpellLevels 16).
	-- Trained (SkillLineAbility), in no talent tree (no TraitDefinition row).
	SHAMAN = {
		{ key = "skyfury", ranks = { 462854 } },
	},

	EVOKER = {
		{
			key = "bronze",
			ranks = { 364342 },
			-- The thirteen auras the cast applies (its SpellEffect rows 0 to
			-- 12 trigger exactly these), one per class, none sharing the
			-- cast's id: without them a buffed target reads as missing it.
			-- Five more spells are named Blessing of the Bronze (432652,
			-- 432655, 432658, 432674, 442744); nothing in the client's spell
			-- data applies them, so they are not what an evoker's cast puts on
			-- anybody.
			group = {
				381732, 381741, 381746, 381748, 381749, 381750, 381751,
				381752, 381753, 381754, 381756, 381757, 381758,
			},
		},
		{
			-- Talent-gated (TraitDefinition), so gated on `known` like every
			-- spell here: an evoker without it never offers it.
			key = "sourceofmagic",
			ranks = { 369459 },
			manaOnly = true,
			talent = true,
			-- It goes to another player, never the evoker casting it.
			notSelf = true,
			-- "Limit 1": one ally carries it, and casting it on another takes
			-- it off the first. Every other mana user is always missing it, so
			-- Automatic walking on to it would move it from one passer-by to
			-- the next, off the healer it was meant for. Offered when it is
			-- pinned, and to whoever asks for it by name (ns.AskOnlyBuffs).
			neverAuto = true,
			-- And so it reaches nobody but its target, in a group or out.
			alone = true,
		},
	},

	WARRIOR = {
		{ key = "battleshout", ranks = { 6673 }, selfCast = true, partyOnly = true, recipientMelee = true },
	},
}

-- The buffs here for one target at a time (1.11.11, oneTarget), each its
-- target's alone (`alone`). Build 12.1.0.69933.
do
	-- Earth Shield (974): a talent (TraitDefinition 106968 and three more),
	-- level 10, an hour, through death (SpellMisc Attributes_3 0x4100080, the
	-- 0x100000 bit), on target 21, any ally. "Earth Shield can only be placed on
	-- the Shaman and one other target at a time" (with Elemental Orbit, 383010,
	-- whose shield on you is 383648, another id): one other target. After
	-- Skyfury, so Automatic gives that first.
	MAINLINE.SHAMAN[#MAINLINE.SHAMAN + 1] = { key = "earthshieldtank", ranks = { 974 }, oneTarget = true,
		neverSelf = true, talent = true, alone = true, throughDeath = true }
	-- Beacon of Light (53563): Holy's (SpecializationSpells, spec 65), level 16,
	-- on target 21, with no timer (SpellDuration -1) and lost on death
	-- (Attributes_3 0x4000000, no 0x100000). "Wrap a single ally." A paladin's
	-- one buff for others here, so it has its switch on Who to buff.
	MAINLINE.PALADIN = {
		{ key = "beacon", ranks = { 53563 }, oneTarget = true, neverSelf = true, talent = true, alone = true,
			switchable = true },
	}
	-- Blistering Scales (360827): Augmentation's (TraitDefinition 120520), an
	-- hour, fifteen charges (SpellAuraOptions ProcCharges 15), on target 21.
	-- "Blistering Scales can only be placed on one target at a time." After
	-- Source of Magic.
	MAINLINE.EVOKER[#MAINLINE.EVOKER + 1] = { key = "blisteringscales", ranks = { 360827 }, oneTarget = true,
		neverSelf = true, talent = true, alone = true }
end

-- Two more for one target at a time (1.11.11; build 12.1.0.69933, both still in
-- SpellName at 12.1.5.70575):
--   Beacon of Faith (156910): a Holy talent (TraitDefinition 107538), "Mark a
--     second target as a Beacon, mimicking the effects of Beacon of Light", on
--     target 21, with no timer (SpellDuration -1) and lost on death (Attributes_3
--     0x0). So after a wipe a Holy paladin puts both back, one on each tank: never
--     on the member wearing your Beacon of Light, nor Beacon of Light on the one
--     wearing your Beacon of Faith (`apartFrom`, Core.lua, Castable). After Beacon
--     of Light, so that goes on first.
--   Symbiotic Relationship (474750): a druid talent (TraitDefinition 128630),
--     "Form a bond with an ally", an hour (DurationIndex 42), through death
--     (Attributes_3 0x100080), on target 21; the bond on the ally is 474754 as
--     well (an hour, target 21). One bond at a time, so it is held to the tank
--     (oneTarget), and one of yours on a co-healer is left there. After Mark of
--     the Wild.
do
	MAINLINE.PALADIN[#MAINLINE.PALADIN + 1] = { key = "beaconoffaith", ranks = { 156910 }, oneTarget = true,
		neverSelf = true, talent = true, alone = true, apartFrom = "beacon" }
	for _, buff in ipairs(MAINLINE.PALADIN) do
		if buff.key == "beacon" then buff.apartFrom = "beaconoffaith" end
	end
	MAINLINE.DRUID[#MAINLINE.DRUID + 1] = { key = "symbioticrelationship", ranks = { 474750 },
		group = { 474754 }, oneTarget = true, neverSelf = true, talent = true, alone = true }
	-- 474754 is the druid's own side of the bond as well (its third effect, a
	-- periodic dummy on target 1, the caster; AuraDescription "Your self-healing
	-- also heals them"), and "Form a bond with an ally" is never cast on
	-- yourself: never read on you (notSelf, Queue.lua OneTargetHolders), or the
	-- druid was taken for the one wearing it and the partner never topped up.
	MAINLINE.DRUID[#MAINLINE.DRUID].notSelf = true
end

-- A rogue's poisons (and, below, four other classes' own): each is a spell
-- that puts an aura of its own id on you for an
-- hour (retail SpellEffect: an aura on the caster, SpellMisc's 3,600,000 ms),
-- the lethal ones and the non-lethal ones each a family of their own. A
-- talent lets a rogue wear two of each (Dragon-Tempered Blades), and one lethal
-- and one non-lethal is all that is asked for, so a family is up when any one of
-- it is. Not every rogue knows every one (Deadly, Numbing, Amplifying and
-- Atrophic Poison are talents here, TraitDefinition); a spell not known is
-- never offered, so a rogue is asked for what hers can cast. Build
-- 12.1.0.69933. Both families outlast death (SpellMisc Attributes_3
-- 0x100000 on every id above, same build): throughDeath.
local MAINLINE_OWN = {
	ROGUE = {
		{
			key = "lethal",
			label = L["Lethal poison"],
			throughDeath = true,
			spells = {
				{ key = "deadlypoison", ranks = { 2823 }, talent = true },
				{ key = "instantpoison", ranks = { 315584 } },
				{ key = "woundpoison", ranks = { 8679 } },
				{ key = "amplifyingpoison", ranks = { 381664 }, talent = true },
			},
		},
		{
			key = "nonlethal",
			label = L["Non-lethal poison"],
			throughDeath = true,
			spells = {
				{ key = "cripplingpoison", ranks = { 3408 } },
				{ key = "numbingpoison", ranks = { 5761 }, talent = true },
				{ key = "atrophicpoison", ranks = { 381637 }, talent = true },
			},
		},
	},
}

-- Four more classes' own on retail (1.11.11), each known only to the spec or
-- talent that teaches it (wago.tools, build 12.1.0.69933, every id still in
-- SpellName at 12.1.5.70575):
--   Shadowform (232698): Shadow's (SpecializationSpells, spec 258), level 10, no
--     timer and lost on death (SpellDuration -1, no Attributes_3 0x100000): a
--     toggle.
--   Grimoire of Sacrifice (108503, a talent and a trait): the cast sacrifices your
--     demon and puts 196099 on you (SpellEffect 64), with no timer here, "or until
--     you summon a demon pet": a toggle, read by the aura's id. With no demon out
--     the client calls the cast unusable, and nothing is offered.
--   A shaman's weapon imbues, an hour each, read off a hand as the client's own
--     buff frame reads it (C_PaperDollInfo.GetTemporaryEnchantmentInfo for the
--     main hand and the off hand, Blizzard_BuffFrame, live branch; Core.lua,
--     ReadImbue). Windfury Weapon (33757) and Earthliving Weapon (382021) go on
--     the main hand; Flametongue Weapon (318038) goes on "your $?s33757[off-hand
--     ][]weapon", the off hand once Windfury Weapon is known, the main hand
--     before (`needs`, `notWith`); Thunderstrike Ward (462757) on a shield
--     (`shield`). So two families, one a hand (`slot` 17 the off hand's), and
--     each spell a talent (TraitDefinition). The hour is the aura each puts on
--     (319773, 319778, 382022, 462757 itself: SpellDuration 3,600,000 ms), which
--     the tooltip names.
--   A Lightsmith paladin's two rites (hero talents, TraitDefinition 122893 and
--     122892): Rite of Sanctification (433568) and Rite of Adjuration (433583),
--     each a temporary enchant of the weapon (SpellEffect 54) for the hour of its
--     aura (433550, 433584). One family, of the main hand.
do
	MAINLINE_OWN.PRIEST = {
		{ key = "shadowform", toggle = true,
			spells = { { key = "shadowform", ranks = { 232698 }, talent = true } } },
	}
	MAINLINE_OWN.WARLOCK = {
		-- Unending Breath on yourself while you swim (SelfBreath): a warlock's
		-- here too, though not offered to others (`without`, favourOnly). No Water
		-- Breathing on this client.
		SelfBreath(nil),
		{ key = "grimoireofsacrifice", toggle = true,
			spells = { { key = "grimoireofsacrifice", ranks = { 108503, 196099 }, talent = true } } },
	}
	MAINLINE_OWN.SHAMAN = {
		{
			key = "shamanimbue",
			label = L["Weapon imbue"],
			imbue = true,
			spells = {
				{ key = "windfuryweapon", ranks = { 33757 }, talent = true },
				{ key = "earthlivingweapon", ranks = { 382021 }, talent = true },
				{ key = "flametongueweapon", ranks = { 318038 }, talent = true, notWith = "windfuryweapon" },
			},
		},
		{
			key = "shamanimbueoff",
			label = L["Weapon imbue"],
			imbue = true,
			slot = 17,
			spells = {
				{ key = "flametongueoffhand", ranks = { 318038 }, talent = true, needs = "windfuryweapon",
					needsWeapon = true },
				{ key = "thunderstrikeward", ranks = { 462757 }, talent = true, shield = true },
			},
		},
	}
	MAINLINE_OWN.PALADIN = {
		{
			key = "rite",
			label = L["Weapon imbue"],
			imbue = true,
			spells = {
				{ key = "ritesanctification", ranks = { 433568 }, talent = true },
				{ key = "riteadjuration", ranks = { 433583 }, talent = true },
			},
		},
	}
end

-- Make a healthstone (GitHub issue 32): a warlock with no healthstone in the bags
-- is offered Create Healthstone (6201), outside a fight and standing still. A
-- family of its own, off by default since 1.12 (Core.lua's defaults), `holds`: up while any item of its
-- spell's `items` is in the bags (Core.lua, ReadOwnFamily), so a stone with
-- charges left, of any rank or Improved copy, is never made over. Create
-- Healthstone is on all five clients (wago.tools, Forever 1.60.1.70790, Classic
-- Era 1.15.9.70003, TBC 2.5.6.69795, Mists 5.5.4.70032, retail 12.1.0.69933),
-- CastingTimeIndex 14, a 3 second cast (`still`). SkillLineAbility 354 on the
-- Classic clients, 849 (the class line, learned with level) on Mists and retail.
-- SpellReagents: a Soul Shard (6265) on Forever and Burning Crusade (and Classic
-- Era, where the ranks are the same), nothing on Mists or retail (`reagent`). The
-- items are each rank's stone and its Improved Healthstone copies (Courtesy.lua
-- has the same ids); Mists makes 5512 only, retail 5512 and 224464, the Demonic
-- Healthstone of the Pact of Gluttony talent. ItemEffect gives 5512 -1 charges on
-- Forever (one use, then the item is gone) and -3 on Mists and retail, with a 120
-- s (retail 60 s) category cooldown: the stone stays in the bags until used up and
-- the cooldown only stops the use, never the cast, so it holds nothing back. Ahead
-- of the stones, food and tracking, behind the armor, the sacrifice and the rest.
do
	local function MakeHealthstone(ranks, items, reagent)
		return { key = "makehealthstone", label = L["Make a healthstone"], toggle = true, holds = true, still = true,
			reagent = reagent, spells = { { key = "createhealthstone", ranks = ranks, items = items } } }
	end
	local function Place(list, family)
		for i, each in ipairs(list) do
			if each.tracking or each.enhance or each.bagged or each.consumable or each.food or each.rest then
				table.insert(list, i, family)
				return
			end
		end
		list[#list + 1] = family
	end
	local CLASSIC_RANKS = { 11730, 11729, 5699, 6202, 6201 }
	local CLASSIC_ITEMS = { 9421, 19012, 19013, 5510, 19010, 19011, 5509, 19008, 19009, 5511, 19006, 19007,
		5512, 19004, 19005 }
	local TBC_ITEMS = { 22103, 22104, 22105 }
	for _, item in ipairs(CLASSIC_ITEMS) do TBC_ITEMS[#TBC_ITEMS + 1] = item end
	local TBC_RANKS = { 27230 }
	for _, rank in ipairs(CLASSIC_RANKS) do TBC_RANKS[#TBC_RANKS + 1] = rank end
	Place(VANILLA_OWN.WARLOCK, MakeHealthstone(CLASSIC_RANKS, CLASSIC_ITEMS, 6265))
	Place(CAMELOT_OWN.WARLOCK, MakeHealthstone(CLASSIC_RANKS, CLASSIC_ITEMS, 6265))
	Place(TBC_OWN.WARLOCK, MakeHealthstone(TBC_RANKS, TBC_ITEMS, 6265))
	Place(MISTS_OWN.WARLOCK, MakeHealthstone({ 6201 }, { 5512 }))
	Place(MAINLINE_OWN.WARLOCK, MakeHealthstone({ 6201 }, { 5512, 224464 }))

	-- Make a mana gem (GitHub issue 99): a mage with no gem of the best rank known
	-- in the bags is offered Conjure Mana <gem>, outside a fight and standing
	-- still. The same shape as the healthstone: `holds`, a 3 second cast (`still`),
	-- off until ticked (`optIn`). `bestItem`: only the gem the best known rank
	-- makes counts (Core.lua, ScrollCount), so a lesser gem in the bags still has
	-- the best one made, and the cast goes highest rank first. Spells 10054, 10053,
	-- 3552, 759 make items 8008, 8007, 5513, 5514 (Forever, Classic Era); Burning
	-- Crusade adds 27101 (Mana Emerald, 22044); Mists keeps 759, which makes 36799;
	-- retail has no gem. The moment rows list no reagent, so none is asked for.
	local function MakeManaGem(ranks, items)
		return { key = "makemanagem", label = L["Make a mana gem"], toggle = true, holds = true, bestItem = true,
			optIn = true, still = true, spells = { { key = "conjuremanagem", ranks = ranks, items = items } } }
	end
	local GEM_RANKS, GEM_ITEMS = { 10054, 10053, 3552, 759 }, { 8008, 8007, 5513, 5514 }
	Place(VANILLA_OWN.MAGE, MakeManaGem(GEM_RANKS, GEM_ITEMS))
	Place(CAMELOT_OWN.MAGE, MakeManaGem(GEM_RANKS, GEM_ITEMS))
	Place(TBC_OWN.MAGE, MakeManaGem({ 27101, 10054, 10053, 3552, 759 }, { 22044, 8008, 8007, 5513, 5514 }))
	Place(MISTS_OWN.MAGE, MakeManaGem({ 759 }, { 36799 }))

	-- Make a Soulstone (GitHub issue 99): a warlock with no Soulstone in the bags
	-- and a Soul Shard is offered Create Soulstone, outside a fight and standing
	-- still, off until ticked. It only makes the stone; nothing offers it to anyone
	-- (Courtesy.lua keeps the courtesy for one who asks). Forever 1.60.1.71139,
	-- Classic Era 1.15.9.70576 and TBC 2.5.6.70577, SpellEffect 24: 693 makes 5232,
	-- 20752 makes 16892, 20755 makes 16893, 20756 makes 16895, 20757 makes 16896;
	-- TBC adds 27238, which makes 22116. Every rank: SpellReagents one Soul Shard
	-- (6265), CastingTimeIndex 14 (a 3 second cast, `still`), SkillLineAbility 354.
	-- Mists and retail have no create spell, only 20707 Soulstone, a direct cast.
	local function MakeSoulstone(ranks, items)
		return { key = "makesoulstone", label = L["Make a Soulstone"], toggle = true, holds = true, still = true,
			optIn = true, soulstone = true, reagent = 6265,
			spells = { { key = "createsoulstone", ranks = ranks, items = items } } }
	end
	local STONE_RANKS = { 20757, 20756, 20755, 20752, 693 }
	local STONE_ITEMS = { 16896, 16895, 16893, 16892, 5232 }
	Place(VANILLA_OWN.WARLOCK, MakeSoulstone(STONE_RANKS, STONE_ITEMS))
	Place(CAMELOT_OWN.WARLOCK, MakeSoulstone(STONE_RANKS, STONE_ITEMS))
	Place(TBC_OWN.WARLOCK, MakeSoulstone({ 27238, 20757, 20756, 20755, 20752, 693 }, { 22116, 16896, 16895, 16893, 16892, 5232 }))
end

-- Retail's flasks (1.11.11), every class's: Midnight's four (Thalassian
-- Resistance, the Magisters, the Blood Knights, the Shattered Sun, level 81, two
-- quality tiers each, and the Fleeting ones a cauldron gives) and The War Within's
-- (level 71), an hour each and through death (SpellMisc Attributes_3 0x100000),
-- from Consumables.lua (build 12.1.0.69933). Retail has no elixirs or stat
-- scrolls left to ask for, so the flask is its one consumable family.
for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
	"WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }) do
	MAINLINE_OWN[class] = MAINLINE_OWN[class] or {}
	AddFood(MAINLINE_OWN[class], "mainline")
end

local MAINLINE_SET = {
	name = "mainline",
	buffs = MAINLINE,
	-- A rogue's poisons, a shadow priest's form, a warlock's sacrifice, a
	-- shaman's weapon imbues and a Lightsmith's rites (above). Left out: the
	-- paladin's auras, which outlast death (Attributes_3 0x100000) and so need
	-- no reminder, and a shaman's shields, whose one-at-a-time rule a talent
	-- lifts (Elemental Orbit, 383010, lets a shaman wear two of Lightning, Water
	-- and Earth Shield), which a family of "only one of these up" would get
	-- wrong. "Myself" offers your own group buff first. A paladin and a warlock
	-- still have nothing to give anybody else (`without`): one with a rite or
	-- the sacrifice learned has a prompt for it, as a hunter or a rogue does
	-- elsewhere, and a warlock has Unending Breath on himself while he swims.
	own = MAINLINE_OWN,
	-- Battle Shout's reach, and the casts that land on your whole party and
	-- raid (target 118), as on Mists.
	shoutYards = 100,
	wideCasts = true,
	-- Nothing overwrites anything, and nothing depends on who is there.
	exclusive = {},
	auto = {},
	-- Not the paladin since 1.11.11: Kings, Might and Wisdom died in 7.0.3 and
	-- Blessing of the Seasons in 12.0.0, but a Holy paladin puts Beacon of Light
	-- on the tank (above), and one of another specialization has learned nothing
	-- to give.
	without = {
		DEATHKNIGHT = true,  -- Horn of Winter removed in 11.2.0
		MONK = true,
		DEMONHUNTER = true,
		HUNTER = true,
		ROGUE = true,
		WARLOCK = true,      -- Unending Breath is not a courtesy
	},
	-- Class buffs others put on you that Manners never offers, counted as
	-- favours only, as the vanilla set counts them: Soulstone (20707, its
	-- "Soul stored by" aura on the target), a shaman's Water Walking (546) and
	-- a warlock's Unending Breath (5697). Fear Ward and Detect Invisibility are
	-- gone from retail's SpellName.
	favourOnly = { 20707, 546, 5697 },
	-- A paladin's auras reach the party and raid as their own ids (SpellEffect
	-- 65, an area aura on everybody within 40 yards) and land again each time
	-- you walk back into range: nobody's favour, as on vanilla, where the own
	-- table above is what says so. Here no family holds them, since they
	-- outlast death (SpellMisc Attributes_3 0x100000) and there is nothing to
	-- remind a paladin of. Devotion (465), Concentration (317920), Crusader
	-- (32223) and Retribution Aura (183435): retail SpellName and SpellEffect,
	-- and Wowhead ("Requires Paladin").
	notFavour = { [465] = true, [317920] = true, [32223] = true, [183435] = true },
	-- The level each buff above is learned at on retail (SpellLevels, build
	-- 12.1.0.69933; Wowhead "Requires level"), for "Skip my own class": the
	-- vanilla trainers' table (ns.RANK_LEVEL) puts Arcane Intellect and Mark
	-- of the Wild at 1. Source of Magic is a talent and Battle Shout a shout,
	-- neither read.
	rankLevel = { [1459] = 8, [21562] = 6, [1126] = 9, [462854] = 16, [364342] = 30 },
}

---------------------------------------------------------------------------
-- how long each lasts
---------------------------------------------------------------------------

-- The length of every buff Manners offers or watches, in seconds, per client:
-- what a top-up's lead is worked out from (Core.lua, ns.TopUpLead). One row is
-- { seconds, id, id, ... }, the ids being spell ids as the rest of this file
-- holds them (every rank, every group version, `alike` ids, an own buff's ranks;
-- for a weapon enhancement or a scroll the spell its use casts). 0 is "no
-- timer"; an id missing from a client's table has no length in that client's
-- data (or is not in that client at all), and is topped up by the player's
-- ceiling alone (the minutes slider), never guessed at.
--
-- Where each number comes from, per client, for the build named above its table:
--   SpellMisc.DurationIndex -> SpellDuration.Duration (milliseconds; -1 and 0
--   are no timer), of the spell that puts the aura on. A cast that only triggers
--   the aura (a Blessing of the Bronze, Mists' Legacy of the Emperor) is the
--   aura's. Forever's group versions and retail's are an hour like the single
--   spells; Classic Era's are twice as long, and its Blessings five minutes and
--   its Greater Blessings fifteen (Burning Crusade's ten and thirty, Forever's
--   an hour); a shout is two minutes on Classic Era, three on Forever, five on
--   Mists and an hour on retail.
--   A weapon enhancement or scroll: the use spell's own duration where it has
--   one (Mists' Corpse Worm), else SpellItemEnchantment.Duration (Forever's),
--   else the number in the use spell's own tooltip ("for 30 minutes": the
--   Classic builds' SpellItemEnchantment has no duration column, and the use
--   spell of an oil or a poison has none either).
-- tools/audit_ids.py holds every row to those tables, and goes red on a number
-- that is not what the client's data says, or an id missing one. Ranks of one
-- spell never differ in any of the five (the audit checks that too), so the
-- table is per id and not per buff; the aura's own `duration` beats it at
-- runtime wherever the client will say.
local function Seconds(rows)
	local out = {}
	for _, row in ipairs(rows) do
		for i = 2, #row do out[row[i]] = row[1] end
	end
	return out
end

local SECONDS_FOR = {}
do
	-- Classic Era 1.15.9.70003. No row for 430585 (Blackfathom Mana Oil, whose tooltip
	-- gives its length as a token the table does not resolve) nor for Forever's two
	-- own Trueshot Aura ranks (1299346 and 1299348), which this client lacks: unknown.
	SECONDS_FOR[VANILLA_SET] = Seconds({
		-- A shaman's weapon imbues, an imbue of the main hand (shamanimbue).
		{ 300, 16362, 10486, 8235, 8232 }, -- Windfury Weapon
		{ 300, 16342, 16341, 16339, 8030, 8027, 8024 }, -- Flametongue Weapon
		{ 300, 16356, 16355, 10456, 8038, 8033 }, -- Frostbrand Weapon
		{ 300, 16316, 16315, 16314, 10399, 8019, 8018, 8017 }, -- Rockbiter Weapon
		{ 1800, 9885, 9884, 8907, 5234, 6756, 5232, 1126 }, -- Mark of the Wild (30 min)
		{ 3600, 21850, 21849 }, -- Gift of the Wild (1 h)
		{ 600, 9910, 9756, 8914, 1075, 782, 467 }, -- Thorns (10 min)
		{ 1800, 10157, 10156, 1461, 1460, 1459 }, -- Arcane Intellect (30 min)
		{ 3600, 23028 }, -- Arcane Brilliance (1 h)
		{ 300, 25290, 19854, 19853, 19852, 19850, 19742 }, -- Blessing of Wisdom (5 min)
		{ 900, 25918, 25894 }, -- Greater Blessing of Wisdom (15 min)
		{ 300, 25291, 19838, 19837, 19836, 19835, 19834, 19740 }, -- Blessing of Might (5 min)
		{ 900, 25916, 25782 }, -- Greater Blessing of Might (15 min)
		{ 300, 20217 }, -- Blessing of Kings (5 min)
		{ 900, 25898 }, -- Greater Blessing of Kings (15 min)
		{ 300, 1038 }, -- Blessing of Salvation (5 min)
		{ 900, 25895 }, -- Greater Blessing of Salvation (15 min)
		{ 300, 19979, 19978, 19977 }, -- Blessing of Light (5 min)
		{ 900, 25890 }, -- Greater Blessing of Light (15 min)
		{ 300, 20914, 20913, 20912, 20911 }, -- Blessing of Sanctuary (5 min)
		{ 900, 25899 }, -- Greater Blessing of Sanctuary (15 min)
		{ 1800, 10938, 10937, 2791, 1245, 1244, 1243 }, -- Power Word: Fortitude (30 min)
		{ 3600, 21564, 21562 }, -- Prayer of Fortitude (1 h)
		{ 1800, 27841, 14819, 14818, 14752 }, -- Divine Spirit (30 min)
		{ 3600, 27681 }, -- Prayer of Spirit (1 h)
		{ 600, 10958, 10957, 976 }, -- Shadow Protection (10 min)
		{ 1200, 27683 }, -- Prayer of Shadow Protection (20 min)
		{ 600, 6346 }, -- Fear Ward (10 min)
		{ 600, 5697 }, -- Unending Breath (10 min)
		{ 600, 131 }, -- Water Breathing (10 min)
		{ 120, 25289, 11551, 11550, 11549, 6192, 5242, 6673 }, -- Battle Shout (2 min)
		{ 600, 16864 }, -- Omen of Clarity (10 min)
		{ 1800, 22756, 16138, 16622, 9900, 9903, 2830, 3114, 2829, 3113, 2828, 3112, 430392 }, -- sharpening stones and weightstones (30 min)
		{ 3600, 28891 }, -- sharpening stones and weightstones: Consecrated Weapon (1 h)
		{ 1800, 25122, 25123, 25121, 25120, 25119, 25118, 25117, 3595, 3594 }, -- oils and coatings (30 min)
		{ 3600, 28898 }, -- oils and coatings: Blessed Wizard Oil (1 h)
		{ 600, 8090, 9092, 8088, 8532, 8087 }, -- fishing lures (10 min)
		{ 300, 8089 }, -- fishing lures: Aquadynamic Fish Attractor (5 min)
		{ 1800, 20906, 20905, 19506 }, -- Trueshot Aura (30 min)
		{ 1800, 10220, 10219, 7320, 7302, 7301, 7300, 168 }, -- Ice Armor / Frost Armor (30 min)
		{ 1800, 22783, 22782, 6117 }, -- Mage Armor (30 min)
		{ 600, 10174, 10173, 8451, 8450, 604 }, -- Dampen Magic (10 min)
		{ 600, 10170, 10169, 8455, 1008 }, -- Amplify Magic (10 min)
		{ 60, 10193, 10192, 10191, 8495, 8494, 1463 }, -- Mana Shield (1 min)
		{ 60, 13033, 13032, 13031, 11426 }, -- Ice Barrier (1 min)
		{ 30, 10225, 10223, 8458, 8457, 543 }, -- Fire Ward (30 s)
		{ 30, 28609, 10177, 8462, 8461, 6143 }, -- Frost Ward (30 s)
		{ 1800, 25780 }, -- Righteous Fury (30 min)
		{ 600, 10952, 10951, 1006, 602, 7128, 588 }, -- Inner Fire (10 min)
		{ 600, 19266, 19265, 19264, 19262, 19261, 2652 }, -- Touch of Weakness (10 min)
		{ 600, 19312, 19311, 19310, 19309, 19308, 18137 }, -- Shadowguard (10 min)
		{ 1800, 11340, 11339, 11338, 8688, 8686, 8679, 25351, 11356, 11355, 2824, 2823, 13227, 13226, 13225,
			13219, 11202, 3408, 11399, 8693, 5761, 6650, 1214171, 458821, 439465, 439464, 439462 }, -- poisons (30 min)
		{ 600, 10432, 10431, 8134, 945, 905, 325, 324 }, -- Lightning Shield (10 min)
		{ 600, 408510 }, -- Water Shield (10 min)
		{ 1800, 11735, 11734, 11733, 1086, 706, 696, 687 }, -- Demon Armor / Demon Skin (30 min)
		{ 1800, 403619 }, -- Fel Armor, Season of Discovery's rune (30 min)
		{ 600, 11743, 2970, 132 }, -- Detect Invisibility, every rank (10 min)
		{ 600, 408514 }, -- Earth Shield, Season of Discovery's rune (10 min)
		{ 3600, 407613 }, -- Beacon of Light, Season of Discovery's rune (1 h)
		{ 300, 403215 }, -- Commanding Shout, Season of Discovery's rune (5 min)
	})

	-- Burning Crusade Classic Anniversary 2.5.6.69795.
	SECONDS_FOR[TBC_SET] = Seconds({
		-- A shaman's weapon imbues, an imbue of the main hand (shamanimbue).
		{ 1800, 25505, 16362, 10486, 8235, 8232 }, -- Windfury Weapon
		{ 1800, 25489, 16342, 16341, 16339, 8030, 8027, 8024 }, -- Flametongue Weapon
		{ 1800, 25500, 16356, 16355, 10456, 8038, 8033 }, -- Frostbrand Weapon
		{ 1800, 25485, 25479, 16316, 16315, 16314, 10399, 8019, 8018, 8017 }, -- Rockbiter Weapon
		{ 1800, 26990, 9885, 9884, 8907, 5234, 6756, 5232, 1126 }, -- Mark of the Wild (30 min)
		{ 3600, 26991, 21850, 21849 }, -- Gift of the Wild (1 h)
		{ 600, 26992, 9910, 9756, 8914, 1075, 782, 467 }, -- Thorns (10 min)
		{ 1800, 27126, 10157, 10156, 1461, 1460, 1459 }, -- Arcane Intellect (30 min)
		{ 3600, 27127, 23028 }, -- Arcane Brilliance (1 h)
		{ 600, 27142, 25290, 19854, 19853, 19852, 19850, 19742 }, -- Blessing of Wisdom (10 min)
		{ 1800, 27143, 25918, 25894 }, -- Greater Blessing of Wisdom (30 min)
		{ 600, 27140, 25291, 19838, 19837, 19836, 19835, 19834, 19740 }, -- Blessing of Might (10 min)
		{ 1800, 27141, 25916, 25782 }, -- Greater Blessing of Might (30 min)
		{ 600, 20217 }, -- Blessing of Kings (10 min)
		{ 1800, 25898 }, -- Greater Blessing of Kings (30 min)
		{ 600, 1038 }, -- Blessing of Salvation (10 min)
		{ 1800, 25895 }, -- Greater Blessing of Salvation (30 min)
		{ 600, 27144, 19979, 19978, 19977 }, -- Blessing of Light (10 min)
		{ 1800, 27145, 25890 }, -- Greater Blessing of Light (30 min)
		{ 600, 27168, 20914, 20913, 20912, 20911 }, -- Blessing of Sanctuary (10 min)
		{ 1800, 27169, 25899 }, -- Greater Blessing of Sanctuary (30 min)
		{ 1800, 25389, 10938, 10937, 2791, 1245, 1244, 1243 }, -- Power Word: Fortitude (30 min)
		{ 3600, 25392, 21564, 21562 }, -- Prayer of Fortitude (1 h)
		{ 1800, 25312, 27841, 14819, 14818, 14752 }, -- Divine Spirit (30 min)
		{ 3600, 32999, 27681 }, -- Prayer of Spirit (1 h)
		{ 600, 25433, 10958, 10957, 976 }, -- Shadow Protection (10 min)
		{ 1200, 39374, 27683 }, -- Prayer of Shadow Protection (20 min)
		{ 180, 6346 }, -- Fear Ward (3 min)
		{ 600, 5697 }, -- Unending Breath (10 min)
		{ 600, 131 }, -- Water Breathing (10 min)
		{ 120, 2048, 25289, 11551, 11550, 11549, 6192, 5242, 6673 }, -- Battle Shout (2 min)
		{ 120, 469 }, -- Commanding Shout (2 min)
		{ 1800, 16864 }, -- Omen of Clarity (30 min)
		{ 3600, 29453, 34340, 22756, 29452, 34339, 16138, 16622, 9900, 9903, 2830, 3114, 2829, 3113, 2828,
			3112, 28891 }, -- sharpening stones and weightstones (1 h)
		{ 3600, 28017, 28013, 25122, 25123, 25121, 25120, 25119, 25118, 25117, 45395, 45397, 28898 }, -- oils and coatings (1 h)
		{ 1800, 3595, 3594 }, -- oils and coatings: Frost Oil, Shadow Oil (30 min)
		{ 600, 8090, 8089, 9092, 45731, 8088, 8532, 8087 }, -- fishing lures (10 min)
		{ 0, 27066, 20906, 20905, 19506 }, -- Trueshot Aura (no timer)
		{ 1800, 27124, 10220, 10219, 7320, 7302, 7301, 7300, 168 }, -- Ice Armor / Frost Armor (30 min)
		{ 600, 33944, 10174, 10173, 8451, 8450, 604 }, -- Dampen Magic (10 min)
		{ 600, 33946, 27130, 10170, 10169, 8455, 1008 }, -- Amplify Magic (10 min)
		{ 1800, 27125, 22783, 22782, 6117 }, -- Mage Armor (30 min)
		{ 1800, 30482 }, -- Molten Armor (30 min)
		{ 60, 27131, 10193, 10192, 10191, 8495, 8494, 1463 }, -- Mana Shield (1 min)
		{ 60, 33405, 27134, 13033, 13032, 13031, 11426 }, -- Ice Barrier (1 min)
		{ 30, 27128, 10225, 10223, 8458, 8457, 543 }, -- Fire Ward (30 s)
		{ 30, 32796, 28609, 10177, 8462, 8461, 6143 }, -- Frost Ward (30 s)
		{ 1800, 25780 }, -- Righteous Fury (30 min)
		{ 600, 25431, 10952, 10951, 1006, 602, 7128, 588 }, -- Inner Fire (10 min)
		{ 600, 25461, 19266, 19265, 19264, 19262, 19261, 2652 }, -- Touch of Weakness (10 min)
		{ 600, 25477, 19312, 19311, 19310, 19309, 19308, 18137 }, -- Shadowguard (10 min)
		{ 3600, 26891, 11340, 11339, 11338, 8688, 8686, 8679, 27186, 26967, 25351, 11356, 11355, 2824, 2823,
			27188, 13227, 13226, 13225, 13219, 11202, 3408, 11399, 8693, 5761, 26785 }, -- poisons (1 h)
		{ 1800, 6650 }, -- poisons: Instant Toxin (30 min)
		{ 600, 25472, 25469, 10432, 10431, 8134, 945, 905, 325, 324 }, -- Lightning Shield (10 min)
		{ 600, 33736, 24398 }, -- Water Shield (10 min)
		{ 600, 32594, 32593, 974 }, -- Earth Shield (10 min)
		{ 1800, 27260, 11735, 11734, 11733, 1086, 706, 696, 687 }, -- Demon Armor / Demon Skin (30 min)
		{ 1800, 28189, 28176 }, -- Fel Armor (30 min)
		{ 600, 132 }, -- Detect Invisibility (10 min)
	})

	-- WoW Forever 1.60.1.70178.
	SECONDS_FOR[CAMELOT_SET] = Seconds({
		-- A shaman's weapon imbues, an imbue of the main hand (shamanimbue).
		{ 3600, 16362, 10486, 8235, 8232 }, -- Windfury Weapon
		{ 3600, 16342, 16341, 16339, 8030, 8027, 8024 }, -- Flametongue Weapon
		{ 3600, 16356, 16355, 10456, 8038, 8033 }, -- Frostbrand Weapon
		{ 3600, 16316, 16315, 16314, 10399, 8019, 8018, 8017 }, -- Rockbiter Weapon
		{ 3600, 9885, 9884, 8907, 5234, 6756, 5232, 1126 }, -- Mark of the Wild (1 h)
		{ 3600, 21850, 21849 }, -- Gift of the Wild (1 h)
		{ 600, 9910, 9756, 8914, 1075, 782, 467 }, -- Thorns (10 min)
		{ 3600, 10157, 10156, 1461, 1460, 1459 }, -- Arcane Intellect (1 h)
		{ 3600, 23028 }, -- Arcane Brilliance (1 h)
		{ 3600, 25290, 19854, 19853, 19852, 19850, 19742 }, -- Blessing of Wisdom (1 h)
		{ 3600, 25918, 25894 }, -- Greater Blessing of Wisdom (1 h)
		{ 3600, 25291, 19838, 19837, 19836, 19835, 19834, 19740 }, -- Blessing of Might (1 h)
		{ 3600, 25916, 25782 }, -- Greater Blessing of Might (1 h)
		{ 3600, 20217 }, -- Blessing of Kings (1 h)
		{ 3600, 25898 }, -- Greater Blessing of Kings (1 h)
		{ 3600, 10938, 10937, 2791, 1245, 1244, 1243 }, -- Power Word: Fortitude (1 h)
		{ 3600, 21564, 21562 }, -- Prayer of Fortitude (1 h)
		{ 3600, 27841, 14819, 14818, 14752 }, -- Divine Spirit (1 h)
		{ 3600, 27681 }, -- Prayer of Spirit (1 h)
		{ 600, 10958, 10957, 976 }, -- Shadow Protection (10 min)
		{ 1200, 27683 }, -- Prayer of Shadow Protection (20 min)
		{ 180, 6346 }, -- Fear Ward (3 min)
		{ 600, 5697 }, -- Unending Breath (10 min)
		{ 600, 131 }, -- Water Breathing (10 min)
		{ 180, 25289, 11551, 11550, 11549, 6192, 5242, 6673 }, -- Battle Shout (3 min)
		{ 1800, 22756, 16138, 16622, 9900, 9903, 2830, 3114, 2829, 3113, 2828, 3112, 430392 }, -- sharpening stones and weightstones (30 min)
		{ 3600, 28891 }, -- sharpening stones and weightstones: Consecrated Weapon (1 h)
		{ 1800, 25122, 25123, 25121, 25120, 25119, 25118, 25117, 3595, 3594 }, -- oils and coatings (30 min)
		{ 3600, 28898 }, -- oils and coatings: Blessed Wizard Oil (1 h)
		{ 600, 8090, 9092, 8088, 8532, 8087 }, -- fishing lures (10 min)
		{ 300, 1331725, 8089 }, -- fishing lures: Camper's Lure, Aquadynamic Fish Attractor (5 min)
		{ 1800, 20906, 20905, 19506, 1299348, 1299346 }, -- Trueshot Aura (30 min)
		{ 1800, 10220, 10219, 7320, 7302, 7301, 7300, 168 }, -- Ice Armor / Frost Armor (30 min)
		{ 1800, 22783, 22782, 6117 }, -- Mage Armor (30 min)
		{ 60, 10193, 10192, 10191, 8495, 8494, 1463 }, -- Mana Shield (1 min)
		{ 60, 13033, 13032, 13031, 11426 }, -- Ice Barrier (1 min)
		{ 30, 10225, 10223, 8458, 8457, 543 }, -- Fire Ward (30 s)
		{ 30, 28609, 10177, 8462, 8461, 6143 }, -- Frost Ward (30 s)
		{ 600, 10174, 10173, 8451, 8450, 604 }, -- Dampen Magic (10 min)
		{ 600, 10170, 10169, 8455, 1008 }, -- Amplify Magic (10 min)
		{ 3600, 1302303, 1302285, 1296202 }, -- familiar scrolls: Cat Familiar, Frog Familiar, Rat Familiar (1 h)
		{ 3600, 1302311, 1302312, 1302310, 1302306, 1302307, 1302305, 1302304, 1302308, 1302283, 1302217,
			1302219, 1302284, 1302227, 1295720, 1296225 }, -- weapon imbue scrolls (1 h)
		{ 1800, 25780 }, -- Righteous Fury (30 min)
		{ 600, 10952, 10951, 1006, 602, 7128, 588 }, -- Inner Fire (10 min)
		{ 600, 19266, 19265, 19264, 19262, 19261, 2652 }, -- Touch of Weakness (10 min)
		{ 600, 19312, 19311, 19310, 19309, 19308, 18137 }, -- Shadowguard (10 min)
		{ 1800, 11340, 11339, 11338, 8688, 8686, 8679, 25351, 11356, 11355, 2824, 2823, 13227, 13226, 13225,
			13219, 11202, 3408, 11399, 8693, 5761, 6650, 1214171, 458821, 439465, 439464, 439462 }, -- poisons (30 min)
		{ 600, 10432, 10431, 8134, 945, 905, 325, 324 }, -- Lightning Shield (10 min)
		{ 600, 408510 }, -- Water Shield (10 min)
		{ 1800, 11735, 11734, 11733, 1086, 706, 696, 687 }, -- Demon Armor / Demon Skin (30 min)
		{ 1800, 403619 }, -- Fel Armor, the Season of Discovery rune's id (30 min, build 1.60.1.70532)
		{ 600, 11743, 2970, 132 }, -- Detect Invisibility, every rank (10 min)
		{ 300, 1328548 }, -- Oath of Light (5 min, build 1.60.1.70790)
		{ 7200, 17949, 1237159, 17947, 1237156, 17945, 1237152, 758 }, -- firestones and spellstones (2 h, build 1.60.1.70790)
	})

	-- Mists of Pandaria Classic 5.5.4.70032.
	SECONDS_FOR[MISTS_SET] = Seconds({
		{ 300, 57330 }, -- Horn of Winter (5 min)
		{ 300, 6673 }, -- Battle Shout (5 min)
		{ 0, 19506 }, -- Trueshot Aura (no timer)
		{ 3600, 1126 }, -- Mark of the Wild (1 h)
		{ 3600, 20217, 117666, 117667 }, -- Blessing of Kings / Legacy of the Emperor (1 h)
		{ 3600, 1459 }, -- Arcane Brilliance (1 h)
		{ 3600, 61316 }, -- Dalaran Brilliance (1 h)
		{ 0, 115921 }, -- Legacy of the Emperor (the cast: no timer of its own; its auras are 117666 and 117667, an hour)
		{ 3600, 116781 }, -- Legacy of the White Tiger (1 h)
		{ 0, 24932 }, -- Leader of the Pack (no timer)
		{ 3600, 19740 }, -- Blessing of Might (1 h)
		{ 3600, 21562 }, -- Power Word: Fortitude (1 h)
		{ 180, 6346 }, -- Fear Ward (3 min)
		{ 3600, 109773 }, -- Dark Intent (1 h)
		{ 300, 469 }, -- Commanding Shout (5 min)
		{ 600, 5697 }, -- Unending Breath (10 min)
		{ 3600, 29453, 34340, 22756, 29452, 34339, 16138, 16622, 9900, 9903, 2830, 3114, 2829, 3113, 2828,
			3112, 28891 }, -- sharpening stones and weightstones (1 h)
		{ 3600, 47904, 28017, 28013, 25122, 25123, 25121, 25120, 25119, 25118, 25117, 45395, 45397, 28898 }, -- oils and coatings (1 h)
		{ 1800, 3595, 3594 }, -- oils and coatings: Frost Oil, Shadow Oil (30 min)
		{ 900, 95244 }, -- fishing lures: Heat-Treated Spinning Lure (15 min)
		{ 600, 87646, 8090, 8089, 9092, 45731, 8088, 8532, 8087, 99315, 98849 }, -- fishing lures (10 min)
		{ 3600, 64401 }, -- fishing lures: Glow Worm (1 h)
		{ 0, 25780 }, -- Righteous Fury (no timer)
		{ 3600, 2823 }, -- Deadly Poison (1 h)
		{ 3600, 8679 }, -- Wound Poison (1 h)
		{ 3600, 3408 }, -- Crippling Poison (1 h)
		{ 3600, 5761 }, -- Mind-numbing Poison (1 h)
		{ 3600, 108211 }, -- Leeching Poison (1 h)
		{ 3600, 108215 }, -- Paralytic Poison (1 h)
		{ 3600, 324 }, -- Lightning Shield (1 h)
		{ 3600, 52127 }, -- Water Shield (1 h)
		{ 600, 974 }, -- Earth Shield (10 min)
		{ 0, 53563 }, -- Beacon of Light (no timer)
		{ 3600, 110309 }, -- Symbiosis (1 h)
		{ 3600, 110478 }, { 3600, 110479 }, { 3600, 110482 }, { 3600, 110483 }, { 3600, 110484 },
		{ 3600, 110485 }, { 3600, 110486 }, { 3600, 110488 }, { 3600, 110490 }, { 3600, 110491 },
	})

	-- retail 12.1.0.69933.
	SECONDS_FOR[MAINLINE_SET] = Seconds({
		{ 3600, 1126 }, -- Mark of the Wild (1 h)
		{ 3600, 364342 }, -- Blessing of the Bronze (1 h)
		{ 3600, 381732, 381741, 381746, 381748, 381749, 381750, 381751, 381752, 381753, 381754, 381756,
			381757, 381758 }, -- Blessing of the Bronze (1 h)
		{ 3600, 369459 }, -- Source of Magic (1 h)
		{ 3600, 1459 }, -- Arcane Intellect (1 h)
		{ 3600, 21562 }, -- Power Word: Fortitude (1 h)
		{ 3600, 462854 }, -- Skyfury (1 h)
		{ 3600, 6673 }, -- Battle Shout (1 h)
		{ 3600, 2823 }, -- Deadly Poison (1 h)
		{ 3600, 315584 }, -- Instant Poison (1 h)
		{ 3600, 8679 }, -- Wound Poison (1 h)
		{ 3600, 381664 }, -- Amplifying Poison (1 h)
		{ 3600, 3408 }, -- Crippling Poison (1 h)
		{ 3600, 5761 }, -- Numbing Poison (1 h)
		{ 3600, 381637 }, -- Atrophic Poison (1 h)
		{ 3600, 974 }, -- Earth Shield (1 h)
		{ 0, 53563 }, -- Beacon of Light (no timer)
		{ 3600, 360827 }, -- Blistering Scales (1 h)
		{ 600, 5697 }, -- Unending Breath, on yourself while you swim (10 min)
	})
end

-- The 1.11.11 own buffs with a timer (the forms, the aspects, Heart of the Lion
-- and retail's Grimoire of Sacrifice have none: toggles). A weapon imbue is its
-- use spell's: Mists' "Lasts 60 minutes" in the tooltip, retail's the aura the
-- tooltip names ($319773d and so on).
do
	local function Add(set, rows)
		for id, seconds in pairs(Seconds(rows)) do SECONDS_FOR[set][id] = seconds end
	end
	-- Classic Era 1.15.9.70003.
	Add(VANILLA_SET, {
		{ 1800, 428741 }, -- Molten Armor, Season of Discovery's rune (30 min)
	})
	-- Mists of Pandaria Classic 5.5.4.70032.
	Add(MISTS_SET, {
		{ 3600, 108503 }, -- Grimoire of Sacrifice (1 h)
		{ 3600, 8232, 51730, 8024, 8033, 8017 }, -- Windfury, Earthliving, Flametongue, Frostbrand, Rockbiter Weapon (1 h)
	})
	-- retail 12.1.0.69933.
	Add(MAINLINE_SET, {
		{ 3600, 33757, 382021, 318038 }, -- Windfury, Earthliving, Flametongue Weapon (1 h)
		{ 3600, 462757 }, -- Thunderstrike Ward (1 h)
		{ 3600, 433568, 433583 }, -- Rite of Sanctification, Rite of Adjuration (1 h)
	})
end

-- The buffs for others the missing-buffs round added (1.11.11). The new own
-- families (Demonic Sacrifice and Soul Link, Tree of Life) are toggles, with
-- none; a tanking shaman's own Spirit of the Alpha is the rune's thirty minutes.
do
	local function Add(set, rows)
		for id, seconds in pairs(Seconds(rows)) do SECONDS_FOR[set][id] = seconds end
	end
	-- Classic Era 1.15.9.70003.
	Add(VANILLA_SET, {
		{ 1800, 408696 }, -- Spirit of the Alpha, Season of Discovery's rune (30 min)
		{ 1800, 443320 }, -- Loyal Beta, what it gives the shaman cast on another (30 min)
	})
	-- retail 12.1.0.69933.
	Add(MAINLINE_SET, {
		{ 0, 156910 }, -- Beacon of Faith (no timer)
		{ 3600, 474750, 474754 }, -- Symbiotic Relationship (1 h)
	})
end

---------------------------------------------------------------------------
-- which set this client gets
---------------------------------------------------------------------------

local SETS = {
	vanilla = VANILLA_SET,
	tbc = TBC_SET,
	-- Forever runs vanilla content, and the vanilla tables are the ones
	-- verified there in game, less what its client changed; its own buffs
	-- add the mage's scrolls.
	camelot = CAMELOT_SET,
	mists = MISTS_SET,
	mainline = MAINLINE_SET,
}

-- A client whose interface number matched no band gets the set for the family
-- Flavour.lua classified it into. It is a guess, and ns.BUFFS_SOURCE says so
-- in /manners debug.
local BY_FAMILY = { classic = VANILLA_SET, modern = MAINLINE_SET }

local function ChooseSet()
	local flavour = ns.Flavour
	if type(flavour) ~= "table" then
		-- Unreachable from a release (validate.py checks the toc), but not
		-- from a hand-assembled addon folder.
		return nil, L["Flavour.lua did not load, so there is nothing to choose from"]
	end

	-- The set's name stays as it is in every language: it is the data set's
	-- identifier, and the scenarios find it in this string.
	local set = SETS[flavour.flavour]
	if set then return set, set.name end

	set = BY_FAMILY[flavour.family]
	if set then
		return set, L["%s, guessed from the %s family"]:format(set.name, tostring(flavour.family))
	end

	return nil, L["no set for %s/%s"]:format(tostring(flavour.flavour), tostring(flavour.family))
end

local chosen, source = ChooseSet()
ns.BUFFS_SOURCE = source

if chosen then
	ns.BUFFS = chosen.buffs
	ns.EXCLUSIVE_BUFFS = chosen.exclusive
	ns.CLASS_AUTO = chosen.auto
	ns.CLASSES_WITHOUT_BUFFS = chosen.without
	ns.PARTY_IS_SUBGROUP = chosen.partyIsSubgroup == true
	ns.GROUP_IS_RAID = chosen.groupIsRaid == true
	ns.LEVEL_GATED = chosen.levelGated == true
	ns.SHOUT_YARDS = chosen.shoutYards
	ns.WIDE_CASTS = chosen.wideCasts == true
	ns.GROUP_BY_CLASS = chosen.groupByClass
	ns.OWN_BUFFS = chosen.own
	ns.FAVOUR_ONLY_IDS = chosen.favourOnly
	-- Party auras that are nobody's favour though no family holds them
	-- (a druid's forms, Mists' passives, retail's paladin auras).
	ns.NOT_FAVOUR_IDS = chosen.notFavour
	-- A set whose buffs are learned at other levels than vanilla's ranks
	-- brings its own (Mists, retail); the others read vanilla's.
	if chosen.rankLevel then ns.RANK_LEVEL = chosen.rankLevel end
end

-- What each rank and each blocker of a buff gives (see `blockers`, and
-- VANILLA_STAT). The sets whose stat buffs are percentages (Mists, retail) have
-- none, and so no buff of theirs lists a blocker.
ns.STAT_VALUE = chosen and chosen.statValue or {}
-- And the blockers whose worth goes by their wearer's level (WoW Forever's
-- camping buffs, CAMELOT_TIERS): [id] = { { below this level, worth }, ... },
-- with ns.STAT_VALUE's row for the top. None on any other set.
ns.STAT_TIERS = chosen and chosen.statTiers or {}
-- And, for those camping blockers, the feature Camp Benefits names for each.
ns.CAMP_FEATURE = chosen and chosen.campFeature or {}

-- How long each id lasts on this client (see "how long each lasts"): seconds,
-- 0 for no timer, nothing for unknown. A client with no set has none.
ns.SPELL_SECONDS = chosen and SECONDS_FOR[chosen] or {}

-- The length of a buff for others: its single cast's, and the group version's
-- when that is another length (Classic Era's Prayer of Fortitude is an hour
-- where Power Word: Fortitude is half of one), else nil. Both nil where the
-- client's data has no length.
function ns.BuffSeconds(buff)
	local single = buff and buff.ranks and ns.SPELL_SECONDS[buff.ranks[1]]
	local group = buff and buff.group and ns.SPELL_SECONDS[buff.group[1]]
	if group == single then group = nil end
	return single, group
end

-- The length of one of your own spells (a family's `spells` entry): a toggle
-- (an aura, an aspect, a stance) and a tracking skill have no timer, and so
-- read 0 whatever the table says. A scroll or an enhancement is keyed by the
-- spell its use casts, which is its first rank.
function ns.OwnSeconds(spell)
	local family = spell and spell.family
	if family and (family.toggle or family.tracking) then return 0 end
	return spell and spell.ranks and ns.SPELL_SECONDS[spell.ranks[1]] or nil
end

-- The key of every own-buff family on any client, not only this one's. A
-- settings string names the families of the client it was made on
-- (ownBuffs.pick.<key>), and an import here tells another client's from a
-- setting a later version added with this (Commands.lua).
ns.OWN_FAMILY_ANY_CLIENT = {}
-- The same for every spell, for the leave-out list (ownBuffs.leave.<key>).
ns.OWN_SPELL_ANY_CLIENT = {}
for _, set in pairs(SETS) do
	for _, families in pairs(set.own or {}) do
		for _, family in ipairs(families) do
			ns.OWN_FAMILY_ANY_CLIENT[family.key] = true
			for _, spell in ipairs(family.spells or {}) do ns.OWN_SPELL_ANY_CLIENT[spell.key] = true end
		end
	end
end

-- The key of every buff for others, by class, on any client and not only this
-- one: ns.BUFF_KEY_ANY_CLIENT[class][key]. A saved buff order names the keys of
-- the client it was made on (db.buff.order[CLASS], Core.lua), and one shared by
-- two clients holds keys this one lacks: Core.lua's repair keeps those and drops
-- what no client has.
ns.BUFF_KEY_ANY_CLIENT = {}
for _, set in pairs(SETS) do
	for class, list in pairs(set.buffs or {}) do
		local keys = ns.BUFF_KEY_ANY_CLIENT[class] or {}
		ns.BUFF_KEY_ANY_CLIENT[class] = keys
		for _, buff in ipairs(list) do keys[buff.key] = true end
	end
end

---------------------------------------------------------------------------
-- derived lookups
---------------------------------------------------------------------------

-- Every id any class can apply, used to tell a real class buff from a stray
-- heal-over-time or proc when deciding whether we owe somebody a favour: the
-- buffs above, and the set's favourOnly ones Manners never offers.
ns.ALL_BUFF_IDS = {}
ns.BUFF_BY_ID = {}
-- The same for the class's own buffs, apart: none of them is anybody's favour
-- (ALL_BUFF_IDS decides that), and none of them is walked by Automatic.
ns.OWN_BY_ID = {}
ns.OWN_SPELL_BY_KEY = {}
ns.OWN_FAMILY_BY_KEY = {}

-- The own-buff lookups, a family and a spell knowing each other: a spell's
-- `family` is what a press on it and the options page read back, and its
-- auraIds are what the reading matches, as for the tables above.
local function BuildOwnLookups()
	wipe(ns.OWN_BY_ID)
	wipe(ns.OWN_SPELL_BY_KEY)
	wipe(ns.OWN_FAMILY_BY_KEY)
	if type(ns.OWN_BUFFS) ~= "table" then ns.OWN_BUFFS = {} end
	for class, families in pairs(ns.OWN_BUFFS) do
		for index, family in ipairs(families) do
			family.class, family.order = class, index
			ns.OWN_FAMILY_BY_KEY[family.key] = family
			for _, spell in ipairs(family.spells) do
				spell.class, spell.family, spell.own = class, family, true
				spell.auraIds = {}
				for _, id in ipairs(spell.ranks) do
					spell.auraIds[#spell.auraIds + 1] = id
					ns.OWN_BY_ID[id] = spell
				end
				-- Another's spell that counts as this one up (`group`): matched, and
				-- nothing else, so it is no own aura of anybody's (ns.IsOwnAura).
				for _, id in ipairs(spell.group or {}) do spell.auraIds[#spell.auraIds + 1] = id end
				ns.OWN_SPELL_BY_KEY[spell.key] = spell
			end
		end
	end
end
-- For OwnSpells.lua, which rebuilds them with the player's own spells added.
ns.BuildOwnLookups = BuildOwnLookups

-- Whether `id` is a class's own aura or aspect, which reaching you is nobody's
-- favour (Favours.lua): it lands again every time you walk back into its
-- range. Not an own spell the class casts on somebody else too (castOnOthers),
-- which on you is a favour like any shield.
function ns.IsOwnAura(id)
	local spell = ns.OWN_BY_ID[id]
	return spell ~= nil and not spell.castOnOthers
end

-- A function rather than a bare loop, so a client with no table to walk (no
-- flavour and no family matched) is reported rather than thrown on: a file
-- that throws while loading leaves no addon at all, silently. The three tables
-- beside ns.BUFFS are defaulted for the same reason, since Core.lua, the
-- files after it and the options page index them without asking.
function ns.BuildBuffLookups()
	wipe(ns.ALL_BUFF_IDS)
	wipe(ns.BUFF_BY_ID)

	if type(ns.EXCLUSIVE_BUFFS) ~= "table" then ns.EXCLUSIVE_BUFFS = {} end
	if type(ns.CLASS_AUTO) ~= "table" then ns.CLASS_AUTO = {} end
	if type(ns.CLASSES_WITHOUT_BUFFS) ~= "table" then ns.CLASSES_WITHOUT_BUFFS = {} end
	if type(ns.GROUP_BY_CLASS) ~= "table" then ns.GROUP_BY_CLASS = {} end
	if type(ns.NOT_FAVOUR_IDS) ~= "table" then ns.NOT_FAVOUR_IDS = {} end
	-- Ahead of the early return below: a client with no buffs for others
	-- still has an (empty) table of its own buffs to index.
	BuildOwnLookups()

	if type(ns.BUFFS) ~= "table" then
		ns.BUFFS = {}
		ns.BUFFS_MISSING = L["no buff data for this client -- %s"]:format(
			(ns.FlavourSummary and ns.FlavourSummary()) or L["flavour unknown"])
		-- Printed here too: this runs during load, before the addon has a
		-- Print of its own, and not every user opens /manners debug.
		if type(print) == "function" then
			print("|cffff4040Manners:|r " .. L["%s -- nobody will be offered a buff. Please report this, with the output of /manners debug."]:format(ns.BUFFS_MISSING))
		end
		return
	end
	ns.BUFFS_MISSING = nil

	for class, list in pairs(ns.BUFFS) do
		for index, buff in ipairs(list) do
			buff.class = class
			buff.order = index

			buff.auraIds = {}
			for _, id in ipairs(buff.ranks) do
				buff.auraIds[#buff.auraIds + 1] = id
			end
			for _, id in ipairs(buff.group or {}) do
				buff.auraIds[#buff.auraIds + 1] = id
			end

			for _, id in ipairs(buff.auraIds) do
				ns.ALL_BUFF_IDS[id] = true
				ns.BUFF_BY_ID[id] = buff
			end

			-- The level its lowest rank is learned at, where that keeps it off
			-- anybody (ns.LEVEL_GATED: a cast lands within ten levels of a
			-- rank's own): Blessing of Kings 20, Divine Spirit and Shadow
			-- Protection 30. nil where the lowest rank reaches a level 1, and on
			-- the sets with no such rule. Castable (Core.lua) offers nobody a
			-- buff none of whose ranks can land on them.
			buff.lowLevel = nil
			if ns.LEVEL_GATED then
				local low
				for _, id in ipairs(buff.ranks) do
					local at = ns.RankLevel(id) or 1
					if not low or at < low then low = at end
				end
				if low and low > 11 then buff.lowLevel = low end
			end

			-- Another class's of the same kind: read as this one held, by
			-- somebody else (Core.lua, UnitHasBuff), and filed under its own.
			buff.alikeIds = nil
			if buff.alike then
				buff.alikeIds = {}
				for _, id in ipairs(buff.alike) do
					buff.auraIds[#buff.auraIds + 1] = id
					buff.alikeIds[id] = true
				end
			end

			-- The auras that hold it off (`blockers`), strongest first, kept
			-- apart from auraIds: wearing one is not wearing the buff, nor
			-- anybody's favour, so none is matched, filed or counted as it. A
			-- row the table has no number for is never worth anything, and
			-- sorts last. readIds is what UnitHasBuff asks the client for, in
			-- one batch: the buff's own ids, then these, so the first found is
			-- the strongest one worn.
			buff.blockerIds, buff.readIds = nil, nil
			if buff.blockers then
				local stat = ns.STAT_VALUE
				local list = {}
				for _, id in ipairs(buff.blockers) do list[#list + 1] = id end
				table.sort(list, function(a, b)
					local va, vb = stat[a] or 0, stat[b] or 0
					if va ~= vb then return va > vb end
					return a < b
				end)
				buff.blockerIds = list
				buff.readIds = {}
				for _, id in ipairs(buff.auraIds) do buff.readIds[#buff.readIds + 1] = id end
				for _, id in ipairs(list) do buff.readIds[#buff.readIds + 1] = id end
			end
		end
	end
	-- A favour, and nothing else: no buff of anybody's is filed under them.
	for _, id in ipairs(type(ns.FAVOUR_ONLY_IDS) == "table" and ns.FAVOUR_ONLY_IDS or {}) do
		ns.ALL_BUFF_IDS[id] = true
	end
end

ns.BuildBuffLookups()

function ns.GetClassBuffs(class)
	return ns.BUFFS[class or select(2, UnitClass("player"))]
end

function ns.FindBuff(class, key)
	for _, buff in ipairs(ns.BUFFS[class] or {}) do
		if buff.key == key then return buff end
	end
end

-- The class's own-buff families (see VANILLA_OWN), or nil for a class with
-- none on this client.
function ns.GetOwnFamilies(class)
	local families = ns.OWN_BUFFS[class or select(2, UnitClass("player"))]
	if families and #families > 0 then return families end
	return nil
end

function ns.FindOwnSpell(key)
	return key and ns.OWN_SPELL_BY_KEY[key] or nil
end

function ns.FindOwnFamily(key)
	return key and ns.OWN_FAMILY_BY_KEY[key] or nil
end

-- A family whose spells can be left out one by one (ownBuffs.leave, "Never
-- remind me about"): several spells of a kind, cast by you. Not a scroll or
-- an enhancement from the bags, which are items and have their own pick, and
-- not a tank's stance, which is a role rather than a choice. Food is the one
-- family from the bags that can be: a player keeps a fishing food for fishing,
-- and Automatic must pass it over.
function ns.OwnLeaveable(family)
	return family ~= nil and #family.spells > 1 and not (family.scroll or family.enhance or family.imbue
		or family.tank or (family.bagged and not family.food))
		-- Nor what makes a stone (makes): its switch and pick say it all.
		and not family.makes
end

-- Whether any class on this client has a buff by that key. A pin lives in the
-- profile every character shares, so one this character cannot cast is still
-- somebody's -- and only a key nobody has is nonsense.
function ns.AnyClassHasBuff(key)
	for class in pairs(ns.BUFFS) do
		if ns.FindBuff(class, key) then return true end
	end
	return false
end
