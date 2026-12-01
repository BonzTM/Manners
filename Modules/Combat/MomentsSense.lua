-- Manners -- the buttons for the moment, what they can tell (Prompt/Moments.lua
-- builds the buttons; Prompt/MomentsData.lua says what each waits for).
--
-- Every signal is Sense[name](slot, now) and answers one of
--     "yes"            plainly true
--     "no", why        plainly false; why is a constant English string for the log
--     "game", what     hidden by the client: slot.game = { kind, rawA, rawList }
--                      holds the hidden value for the CLIENT to paint the art from
--     "blind", what    hidden, and this client has no call that takes it
-- Evaluate walks a row's needs in order and stops at the first "no", so the
-- secret route is never taken when a plain fact already says no.
--
-- THE NAMING RULE for hidden values (tests/validate.py checks it, here and in
-- Moments.lua). Every local or field that may hold a value the client hides is
-- named raw<Something>, and a raw name may only be assigned, listed in a local
-- or return, put in a table constructor, or handed on as a bare call argument:
-- never next to ==, ~=, <, >, and, or, not, if, while, a dot, an index or
-- arithmetic. That is what stops `if rawName then`, which the test client
-- cannot make throw. A stored hidden value therefore lives in a positional
-- table ({ kind, rawA }) and is read back into another raw local.
--
-- What the client lets an addon do with a hidden value (Blizzard's own UI
-- source, github.com/Gethe/wow-ui-source, branch forever): ask its type();
-- hand it to Frame:SetAlphaFromBoolean or Frame:SetAlpha, to
-- C_CurveUtil.EvaluateColorValueFromBoolean, and take UnitHealthPercent or
-- UnitPowerPercent through a curve. Nothing else: no test, no comparison.

local ns = assert(MannersAPI and MannersAPI:ModuleContext("combat"), "Manners module API is missing")
local plain = ns.plain
local issecretvalue = _G.issecretvalue
local InCombatLockdown = _G.InCombatLockdown
local function Secret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true
end

local Sense = {}
ns.Sense = Sense

-- What this client can do, asked once (Sense.Probe).
local can = {}
Sense.can = can
-- Event names the frame accepted, and those it refused (Sense.ProbeEvents).
Sense.accepted, Sense.lacking = {}, {}
-- Paint kinds tried once, and those the game refused (and what it said).
local tried, refused = {}, {}
Sense.tried, Sense.refused = tried, refused
-- Whether the game's per-spell lock flag has been seen reading "not locked"
-- during a loss of control: only then may a locked flag veto Blink.
Sense.lockProven = false
-- When control was last lost (PLAYER_CONTROL_LOST), for a client that cannot
-- say what took it. Set by Moments.lua's events.
Sense.lostAt = nil
-- When the game last reported a loss of control on you (LOSS_OF_CONTROL_ADDED), for
-- the same guess where it has not said PLAYER_CONTROL_LOST yet.
Sense.locAt = nil
-- The fight, as Moments.lua knows it: set at the pull (when the lockdown may
-- not yet answer true) and cleared at the release.
Sense.fighting = false
-- Whether you are moving, kept by the two movement events while a row wants
-- them (Prompt/Moments.lua).
Sense.moving = false
-- 1, or 100 where UnitHealthPercent answers in percent.
Sense.scale = 1

local MANA = 0
local UNSURE_SECONDS = 10

local function Profile()
	return ns.db and ns.db.profile
end

function Sense.Probe(frame)
	can.bool = type(frame.SetAlphaFromBoolean) == "function"
	local utils = _G.C_CurveUtil
	can.eval = type(utils) == "table" and type(utils.EvaluateColorValueFromBoolean) == "function"
	can.curve = type(utils) == "table" and type(utils.CreateCurve) == "function"
		and type(_G.Enum) == "table" and type(Enum.LuaCurveType) == "table"
	can.health = type(_G.UnitHealthPercent) == "function"
	can.power = type(_G.UnitPowerPercent) == "function"
end

-- Each event name the module may register is tried once, under pcall (an unknown
-- name throws), so one the client lacks can never abort a pull's registrations.
function Sense.ProbeEvents(frame, names)
	wipe(Sense.accepted)
	wipe(Sense.lacking)
	for _, name in ipairs(names) do
		local ok
		if name:find("^UNIT_") then
			ok = pcall(frame.RegisterUnitEvent, frame, name, "target")
		else
			ok = pcall(frame.RegisterEvent, frame, name)
		end
		if ok then
			frame:UnregisterEvent(name)
			Sense.accepted[name] = true
		else
			Sense.lacking[#Sense.lacking + 1] = name
		end
	end
end

-- Out of a fight, once a profile or a probe: whether health percent is a
-- fraction or a percent.
function Sense.ReadScale()
	Sense.scale = 1
	if type(_G.UnitHealthPercent) ~= "function" then return end
	local ok, value = pcall(_G.UnitHealthPercent, "player", false)
	value = ok and plain(value) or nil
	if type(value) == "number" and value > 1.5 then Sense.scale = 100 end
end

---------------------------------------------------------------------------
-- curves: a Linear curve with a steep edge, so nothing depends on how a Step
-- curve snaps. `low` is 1 under the threshold and 0 over it.
---------------------------------------------------------------------------

local curves = {}

function Sense.Curve(kind, threshold)
	if not can.curve then return nil end
	local key = kind .. ":" .. tostring(threshold) .. ":" .. Sense.scale
	local made = curves[key]
	if made ~= nil then return made or nil end
	local t = (tonumber(threshold) or 20) / 100 * Sense.scale
	local edge = 0.001 * Sense.scale
	local ok, curve = pcall(function()
		local c = _G.C_CurveUtil.CreateCurve()
		c:SetType(Enum.LuaCurveType.Linear)
		c:AddPoint(0, 1)
		c:AddPoint(math.max(0, t - edge), 1)
		c:AddPoint(t, 0)
		c:AddPoint(Sense.scale, 0)
		return c
	end)
	curves[key] = ok and curve or false
	return ok and curve or nil
end

function Sense.HighCurve(kind, threshold)
	local key = "high:" .. kind .. ":" .. tostring(threshold) .. ":" .. Sense.scale
	local made = curves[key]
	if made ~= nil then return made or nil end
	local t = (tonumber(threshold) or 20) / 100 * Sense.scale
	local edge = 0.001 * Sense.scale
	local ok, curve = pcall(function()
		local c = _G.C_CurveUtil.CreateCurve()
		c:SetType(Enum.LuaCurveType.Linear)
		c:AddPoint(0, 0)
		c:AddPoint(math.max(0, t - edge), 0)
		c:AddPoint(t, 1)
		c:AddPoint(Sense.scale, 1)
		return c
	end)
	curves[key] = ok and curve or false
	return ok and curve or nil
end

---------------------------------------------------------------------------
-- painting from a hidden value: the client's own calls, tried once per kind
---------------------------------------------------------------------------

local function PaintCall(inner, kind, rawA, held, count)
	if kind == "not" then
		if type(rawA) ~= "boolean" then error("not a boolean", 0) end
		inner:SetAlphaFromBoolean(rawA, 0, 1)
	elseif kind == "is" then
		if type(rawA) ~= "boolean" then error("not a boolean", 0) end
		inner:SetAlphaFromBoolean(rawA, 1, 0)
	elseif kind == "num" then
		if type(rawA) ~= "number" then error("not a number", 0) end
		inner:SetAlpha(rawA)
	elseif kind == "school" then
		-- A curve over spell ids evaluated at a hidden id (Sense.CastSchool): 1 at a
		-- spell of the ward's school. Its own kind, so a game that refuses it leaves
		-- the health and mana paints alone.
		if type(rawA) ~= "number" then error("not a number", 0) end
		inner:SetAlpha(rawA)
	elseif kind == "any" then
		local acc = 0
		for i = 1, count or 0 do
			local rawSteal = held[i]
			if type(rawSteal) == "boolean" then
				acc = _G.C_CurveUtil.EvaluateColorValueFromBoolean(rawSteal, 1, acc)
			end
		end
		inner:SetAlpha(acc)
	end
end

-- The first use of each kind in a session goes through one pcall (a call handed
-- a possibly hidden value); when it fails the kind is marked refused, one trail
-- line says which call the game refused, and the signal answers "blind" from
-- then on. After one success the calls are direct.
function Sense.Paint(inner, kind, rawA, held, count)
	if refused[kind] then return false end
	if tried[kind] then
		PaintCall(inner, kind, rawA, held, count)
		return true
	end
	local ok, err = pcall(PaintCall, inner, kind, rawA, held, count)
	tried[kind] = true
	if not ok then
		refused[kind] = tostring(err)
		ns.Trail("fight", "the game refused " .. kind .. " paint: " .. tostring(err))
		return false
	end
	return true
end

-- Whether the game can be handed a hidden value of this kind to paint.
local function CanPaint(kind)
	if refused[kind] then return false end
	if kind == "not" or kind == "is" then return can.bool == true end
	if kind == "any" then return can.eval == true end
	return true
end

---------------------------------------------------------------------------
-- the signals
---------------------------------------------------------------------------

-- In a fight (Moments.lua says so at the pull, before the lockdown answers).
function Sense.fight()
	if Sense.fighting or InCombatLockdown() then return "yes" end
	return "no", "not in a fight"
end

-- Out of a fight only (Moments.lua says so at the pull, before the lockdown
-- answers): the reverse of `fight`, for the drink.
function Sense.calm()
	if Sense.fighting or InCombatLockdown() then return "no", "in a fight" end
	return "yes"
end

-- A spell's cooldown, by the client's own figures: isActive (a plain boolean or
-- nil), start, duration. Where C_Spell has none, the older call's numbers.
local function Cool(id)
	local spellApi = _G.C_Spell
	if type(spellApi) == "table" and type(spellApi.GetSpellCooldown) == "function" then
		local rec = plain(spellApi.GetSpellCooldown(id))
		if type(rec) == "table" then
			return plain(rec.isActive), plain(rec.startTime), plain(rec.duration)
		end
		return nil, nil, nil
	end
	if type(_G.GetSpellCooldown) == "function" then
		local start, duration = _G.GetSpellCooldown(id)
		return nil, plain(start), plain(duration)
	end
	return nil, nil, nil
end

-- Whether the spell's own cooldown is running: true, false, or nil where the
-- game's figures say nothing. isOnGCD is never read here: only the cooldown
-- event's handler reads it (slot.onGCD), because the game says not to trust it
-- anywhere else.
local function Cooling(slot, id, now)
	local active, start, duration = Cool(id)
	if active == false then
		slot.readyAt = nil
		return false
	end
	if active == true then
		if slot.onGCD == false then return true end
		if slot.onGCD == true then return false end
	end
	if type(start) == "number" and type(duration) == "number" then
		if duration > 1.5 then return start + duration > now end
		return false
	end
	return nil
end
Sense.Cooling = Cooling
Sense.Cool = Cool

-- The global cooldown has a spell of its own whose cooldown record is the
-- global one's (61304): read by the same plain calls as any cooldown.
local GCD_SPELL = 61304
-- The longest the global cooldown lasts.
local GCD_MAX = 1.5

-- Whether the global cooldown is running now: true (and its plain end where the
-- game gives the figures), false, or nil where the game says nothing readable.
local function GcdRunning(now)
	local active, start, duration = Cool(GCD_SPELL)
	local stop
	if type(start) == "number" and type(duration) == "number" then stop = start + duration end
	if active == true then return true, stop end
	if stop then
		if duration > 0 and duration <= GCD_MAX and stop > now then return true, stop end
		return false
	end
	if active == false then return false end
	return nil
end

-- Whether a spell's only wait is the global cooldown: Manners' own clock for it
-- (a cast of ours, or a cooldown seen running at the pull) says a real cooldown
-- runs; else the global cooldown must be running and the spell's own wait, where
-- its figures are plain, must end with it. Where the figures are hidden the
-- global cooldown running is the answer.
local function OnlyGcd(slot, now)
	if slot.readyAt and now < slot.readyAt then return false end
	-- slot.onGCD is not asked: a wand's shot reads false under the global cooldown
	-- alone. A real cooldown of yours is on Manners' clock above (your cast, or the pull).
	local running, gcdEnd = GcdRunning(now)
	if running ~= true then return false end
	local _, start, duration = Cool(slot.id)
	if type(start) == "number" and type(duration) == "number" then
		if gcdEnd then return start + duration <= gcdEnd + 0.05 end
		return duration <= GCD_MAX
	end
	return true
end
Sense.OnlyGcd = OnlyGcd

-- For /manners debug: whether the global cooldown can be read, and is running.
function Sense.GcdWord()
	local running = GcdRunning(_G.GetTime())
	if running == nil then return "unreadable" end
	return running and "running" or "not running"
end

function Sense.ready(slot, now)
	local cooling = Cooling(slot, slot.id, now)
	if cooling == true then
		-- Every action lights under the global cooldown alone: a wait of a second
		-- and a half (a wand's shot starts one) is no reason to take a needed card
		-- down and up again.
		if OnlyGcd(slot, now) then return "yes" end
		return "no", "cooling down"
	end
	if cooling == false then return "yes" end
	-- Nothing readable: Manners' own clock, begun by your own cast.
	if slot.readyAt and now < slot.readyAt then return "no", "cooling down" end
	return "yes"
end

function Sense.usable(slot)
	local spellApi = _G.C_Spell
	local check = type(spellApi) == "table" and spellApi.IsSpellUsable or _G.IsUsableSpell
	if type(check) ~= "function" then return "yes" end
	local usable, noMana = check(slot.id)
	usable, noMana = plain(usable), plain(noMana)
	if usable == false then
		if noMana == true then return "no", "not enough mana" end
		return "no", "the game says it cannot be cast now"
	end
	return "yes"
end

function Sense.enemy()
	if plain(UnitExists("target")) ~= true then return "no", "no target" end
	if type(UnitCanAttack) ~= "function" or plain(UnitCanAttack("player", "target")) ~= true then return "no", "your target is not hostile" end
	if plain(UnitIsDeadOrGhost("target")) == true then return "no", "your target is dead" end
	return "yes"
end

function Sense.friendly()
	if plain(UnitExists("target")) ~= true then return "no", "no target" end
	if type(UnitCanAssist) ~= "function" or plain(UnitCanAssist("player", "target")) ~= true then
		return "no", "your target is not friendly"
	end
	if plain(UnitIsDeadOrGhost("target")) == true then return "no", "your target is dead" end
	return "yes"
end

-- A cast or a channel on the target. The first return that names one wins; its
-- hidden flag is kept in slot.castInfo for `interruptible`.
function Sense.casting(slot)
	if slot.castOn == false then return "no", "your target is not casting" end
	local rawName, _, _, _, _, _, _, rawNotInt = UnitCastingInfo("target")
	if type(rawName) == "nil" then
		rawName, _, _, _, _, _, rawNotInt = UnitChannelInfo("target")
	end
	if type(rawName) == "nil" then
		slot.castInfo = nil
		return "no", "your target is not casting"
	end
	slot.castInfo = { rawNotInt }
	return "yes"
end

function Sense.interruptible(slot)
	if slot.flip == true then return "yes" end
	if slot.flip == false then return "no", "it cannot be interrupted" end
	local info = slot.castInfo
	local rawNotInt
	if info then rawNotInt = info[1] end
	if Secret(rawNotInt) then
		if slot.row.category == "interrupt" or slot.row.key == "counterspell" then
			return "yes"
		end
		if CanPaint("not") then
			slot.game = { "not", rawNotInt }
			return "game", "whether it can be interrupted"
		end
		return "blind", "whether it can be interrupted"
	end
	local shape = type(rawNotInt)
	if shape == "nil" then return "yes" end
	if shape ~= "boolean" then return "blind", "whether it can be interrupted" end
	if plain(rawNotInt) == true then return "no", "it cannot be interrupted" end
	return "yes"
end

function Sense.inrange(slot)
	local spellApi = _G.C_Spell
	local check = type(spellApi) == "table" and spellApi.IsSpellInRange or _G.IsSpellInRange
	if type(check) ~= "function" then return "yes" end
	if plain(check(slot.id, "target")) == false then return "no", "out of range" end
	return "yes"
end

-- Your health or mana under the share the settings say. Plain numbers decide;
-- where the game hides them, the game's own percent call evaluated through a
-- curve paints the art ("num": the value is already 1 when the moment is on).
local function LowAt(slot, unit, which)
	local db = Profile()
	local moments = db and db.moments
	local threshold = moments and moments[which] or 20
	local power = 0
	if which == "power" and type(UnitPowerType) == "function" then
		local raw = plain(UnitPowerType(unit))
		if type(raw) == "number" then power = raw end
	end
	local cur, max
	if which == "health" then
		cur, max = UnitHealth(unit), UnitHealthMax(unit)
	elseif which == "power" then
		cur, max = UnitPower(unit, power), UnitPowerMax(unit, power)
	else
		cur, max = UnitPower(unit, MANA), UnitPowerMax(unit, MANA)
	end
	cur, max = plain(cur), plain(max)
	-- A bar of zero is no low bar (a monk outside the healing spec has no mana).
	if type(max) == "number" and max == 0 then return "no", "you have no mana" end
	if type(cur) == "number" and type(max) == "number" and max > 0 then
		if cur / max * 100 < threshold then return "yes" end
		return "no", which == "health" and "your health is not low" or "your mana is not low"
	end
	local percent = which == "health" and can.health or can.power
	local curve = percent and Sense.Curve(which, threshold)
	if not curve then return "blind", "your " .. which end
	local rawPct
	if which == "health" then
		rawPct = _G.UnitHealthPercent(unit, false, curve)
	else
		rawPct = _G.UnitPowerPercent(unit, which == "power" and power or MANA, false, curve)
	end
	if type(rawPct) == "nil" then return "blind", "your " .. which end
	if Secret(rawPct) then
		slot.game = { "num", rawPct }
		return "game", "your " .. which .. " is hidden"
	end
	local value = plain(rawPct)
	if type(value) ~= "number" then return "blind", "your " .. which end
	if value >= 0.5 then return "yes" end
	return "no", which == "health" and "your health is not low" or "your mana is not low"
end
function Sense.lowhealth(slot) return LowAt(slot, "player", "health") end
function Sense.lowmana(slot) return LowAt(slot, "player", "mana") end
function Sense.lowpower(slot) return LowAt(slot, "player", "power") end
function Sense.friendlowhealth(slot) return LowAt(slot, "target", "health") end

function Sense.healthabove(slot)
	local cur, max = plain(UnitHealth("player")), plain(UnitHealthMax("player"))
	local threshold = ns.db and ns.db.profile and ns.db.profile.moments
	threshold = threshold and tonumber(threshold.health) or 20
	if type(cur) == "number" and type(max) == "number" and max > 0 then
		return cur / max * 100 >= threshold and "yes" or "no", "your health is too low"
	end
	local curve = can.health and Sense.HighCurve("health", threshold)
	if not curve or type(_G.UnitHealthPercent) ~= "function" then return "blind", "your health" end
	local raw = _G.UnitHealthPercent("player", false, curve)
	if Secret(raw) then
		slot.game = { "num", raw }
		return "game", "your health is hidden"
	end
	local value = plain(raw)
	if type(value) ~= "number" then return "blind", "your health" end
	return value >= 0.5 and "yes" or "no", "your health is too low"
end

local GROUP_UNITS = { "player", "party1", "party2", "party3", "party4" }
for i = 1, 40 do GROUP_UNITS[#GROUP_UNITS + 1] = "raid" .. i end

function Sense.partylowhealth(slot)
	local hidden = false
	local raid = type(IsInRaid) == "function" and plain(IsInRaid()) == true
	local count = (type(GetNumGroupMembers) == "function" and plain(GetNumGroupMembers())) or 0
	local wanted = raid and math.min(count, 40) or (count > 0 and math.min(count, 5) or 1)
	local ownGroup
	if raid and slot.row.partyOnly == true and type(_G.GetRaidRosterInfo) == "function" then
		for i = 1, wanted do
			local _, _, subgroup = _G.GetRaidRosterInfo(i)
			subgroup = plain(subgroup)
			if plain(_G.UnitIsUnit("raid" .. i, "player")) == true then
				ownGroup = type(subgroup) == "number" and subgroup or nil
				break
			end
		end
	end
	local seen = {}
	for i, unit in ipairs(GROUP_UNITS) do
		local raidIndex = i - 5
		if raid and slot.row.partyOnly == true then
			local _, _, subgroup = nil, nil, nil
			if i > 5 and ownGroup and type(_G.GetRaidRosterInfo) == "function" then
				_, _, subgroup = _G.GetRaidRosterInfo(raidIndex)
			end
			if i > 5 and (not ownGroup or plain(subgroup) ~= ownGroup) then unit = nil end
		end
		if i > 5 and not raid then break end
		if raid and unit == "player" then
			-- Raid members below supply your own raid token too.
		elseif not raid and i > wanted then
			break
		elseif raid and i > 5 and i - 5 > wanted then
			break
		end
		if unit and plain(UnitExists(unit)) == true and plain(UnitIsDeadOrGhost(unit)) ~= true then
			local guid = plain(UnitGUID(unit))
			if type(guid) ~= "string" or not seen[guid] then
				if type(guid) == "string" then seen[guid] = true end
				local verdict, why = LowAt(slot, unit, "health")
				if verdict == "yes" then return verdict end
				if verdict == "game" then hidden, slot.game = true, nil end
			end
		end
	end
	if hidden then return "blind", "the group's health values" end
	return "no", "nobody in your group is low on health"
end

function Sense.missingown(slot)
	local auras = _G.C_UnitAuras
	local read = type(auras) == "table" and auras.GetUnitAuraBySpellID or nil
	if type(read) ~= "function" then return "blind", "your auras" end
	for _, id in ipairs(slot.row.ranks or {}) do
		local ok, aura = ns.safecallok(read, "player", id)
		if not ok then return "blind", "your auras" end
		if Secret(aura) then return "blind", "your auras" end
		if type(aura) == "table" then return "no", "the protection is already on you" end
	end
	return "yes"
end

---------------------------------------------------------------------------
-- your own buff, gone (the "My own buffs" cards)
--
-- Three routes, chosen per row when it is armed (Sense.OwnArm):
--   plain  the worn rank is read by id each look. Every client that never
--          withholds auras; on Forever and retail only a family whose every rank
--          the client calls NeverSecret. One pcall round the read (a restricted
--          aura read). A table is "up"; nothing, where no rank may be hidden, is
--          "gone"; anything else is blind (dark).
--   watch  a rank the client withholds in a fight. Out of a fight (the peace
--          UNIT_AURA, and the pull before the lockdown) the aura is read and its
--          instance and end time kept as slot.own. In the fight it is gone when
--          the pull's read was plainly empty, when a player UNIT_AURA's removed
--          list (never a secret one) names the kept instance, or when the clock
--          reaches the end time. With no record it is blind.
--   recast your own cast of a rank, or a press the game saw go out (Went), starts
--          the clock again and clears "gone" (Sense.OwnRecast).
---------------------------------------------------------------------------

local FOUND = {}

local function Withholds()
	local flavour = ns.Flavour
	return flavour ~= nil and flavour.family == "modern"
end

-- Whether a rank's aura may be hidden just now: only a plain false says no.
local function MaybeHidden(id)
	local secrets = _G.C_Secrets
	local ask = type(secrets) == "table" and secrets.ShouldSpellAuraBeSecret or nil
	if type(ask) ~= "function" then return Withholds() end
	return plain(ask(id)) ~= false
end

-- Under one pcall: "up" (FOUND holds the aura's facts), "gone" or "blind".
-- `first` is the rank last seen worn, read ahead of the rest.
-- `mine`: only an aura of yours counts (Aspect of the Pack another hunter put on you
-- is blind, as is a source the game hides).
local function ReadOwn(ids, first, found, mine)
	local auras = _G.C_UnitAuras
	local read = type(auras) == "table" and auras.GetUnitAuraBySpellID or nil
	if type(read) ~= "function" then return "blind" end
	found.id, found.instance, found.endsAt, found.duration = nil, nil, nil, nil
	for i = 0, #ids do
		local id
		if i == 0 then id = first else id = ids[i] end
		if id and (i == 0 or id ~= first) then
			local aura = read("player", id)
			if Secret(aura) then return "blind" end
			if type(aura) == "table" then
				if mine then
					local src = plain(aura.sourceUnit)
					if not (type(src) == "string" and _G.UnitIsUnit(src, "player") == true) then return "blind" end
				end
				found.id = id
				found.instance = plain(aura.auraInstanceID)
				local ends = plain(aura.expirationTime)
				if type(ends) == "number" and ends > 0 then found.endsAt = ends end
				local length = plain(aura.duration)
				if type(length) == "number" and length > 0 then found.duration = length end
				return "up"
			end
		end
	end
	for i = 1, #ids do
		if MaybeHidden(ids[i]) then return "blind" end
	end
	return "gone"
end

-- Armed out of a fight: the ids the row watches (every rank of its family), the
-- route, and each rank's secrecy level for /manners debug.
function Sense.OwnArm(slot, now)
	local ids = slot.row.watch or slot.row.ranks or {}
	slot.ownIds = ids
	local secrets = _G.C_Secrets
	local ask = type(secrets) == "table" and secrets.GetSpellAuraSecrecy or nil
	local enum = _G.Enum
	local never = type(enum) == "table" and type(enum.SecrecyLevel) == "table" and enum.SecrecyLevel.NeverSecret or nil
	local levels, plainAll = {}, true
	for i, id in ipairs(ids) do
		local level
		if type(ask) == "function" then level = ns.safecall(ask, id) end
		levels[i] = level == nil and "?" or level
		if Withholds() and (never == nil or level ~= never) then plainAll = false end
	end
	slot.ownSecrecy = levels
	slot.ownRoute = plainAll and "plain" or "watch"
	if not slot.own or slot.ownRow ~= slot.row then slot.own = {} end
	slot.ownRow = slot.row
	if slot.ownRoute == "watch" and not InCombatLockdown() then Sense.OwnWatch(slot, now) end
end

-- A read of the buff for the record: out of a fight and at the pull, before the
-- lockdown. A refused or hidden read leaves the record as it was.
function Sense.OwnWatch(slot, now)
	local own = slot.own
	if not own or slot.ownRoute ~= "watch" then return end
	local ok, status = ns.safecallok(ReadOwn, slot.ownIds, own.worn, FOUND, slot.row.mine)
	if not ok then return end
	if status == "up" then
		own.worn = FOUND.id
		own.instance, own.endsAt = FOUND.instance, FOUND.endsAt
		own.duration = FOUND.duration or own.duration
		own.gone = false
	elseif status == "gone" then
		own.instance, own.endsAt, own.gone = nil, nil, true
	end
end

local function Listed(ids, id)
	for _, each in ipairs(ids) do
		if each == id then return true end
	end
	return false
end

-- One player UNIT_AURA in a fight: the kept instance in a plain removed list
-- is the buff gone; a secret list is never read; the one aura added just after
-- a recast is the new instance.
function Sense.OwnAura(slot, info, now)
	local own = slot.own
	if not own or slot.ownRoute ~= "watch" then return end
	info = plain(info)
	if type(info) ~= "table" then return end
	local added = plain(info.addedAuras)
	local removed = plain(info.removedAuraInstanceIDs)
	if own.instance and type(removed) == "table" then
		for i = 1, #removed do
			if plain(removed[i]) == own.instance then
				-- Another rank put on in the same breath is the buff replaced, not gone.
				local swapped = false
				if type(added) == "table" then
					for j = 1, #added do
						local aura = plain(added[j])
						if type(aura) == "table" then
							local spell = plain(aura.spellId)
							if spell ~= nil and Listed(slot.ownIds, spell) then
								swapped = true
								own.instance = plain(aura.auraInstanceID)
							end
						end
					end
				end
				if not swapped then own.instance, own.endsAt, own.gone = nil, nil, true end
				break
			end
		end
	end
	if own.adoptUntil then
		if now > own.adoptUntil then
			own.adoptUntil = nil
		elseif type(added) == "table" and #added == 1 then
			local aura = plain(added[1])
			if type(aura) == "table" then
				local instance = plain(aura.auraInstanceID)
				local spell = plain(aura.spellId)
				if type(instance) == "number" and (spell == nil or Listed(slot.ownIds, spell)) then
					own.instance, own.adoptUntil = instance, nil
				end
			end
		end
	end
end

-- Your own cast of this family went out (or a press of the card did): it is up
-- for as long as it was last seen to last.
function Sense.OwnRecast(slot, now)
	local own = slot.own
	if not own then return end
	own.gone, own.instance = false, nil
	own.endsAt = own.duration and (now + own.duration) or nil
	own.adoptUntil = now + 1
end

function Sense.owngone(slot, now)
	local own = slot.own
	if not (own and slot.ownIds) then return "blind", "your own buff's record" end
	if slot.ownRoute == "plain" then
		local ok, status = ns.safecallok(ReadOwn, slot.ownIds, own.worn, FOUND, slot.row.mine)
		if not ok or status == "blind" then return "blind", "your auras" end
		if status == "up" then
			own.worn = FOUND.id
			return "no", "your own buff is up"
		end
		return "yes"
	end
	if own.gone then return "yes" end
	if own.endsAt and now >= own.endsAt then return "yes" end
	if own.instance or own.endsAt then return "no", "your own buff is up (by its record)" end
	return "blind", "no record of your own buff"
end

-- A cast or a press took the Pack down: gone, whatever the record said.
function Sense.OwnDropped(slot)
	local own = slot.own
	if not own then return end
	own.gone, own.instance, own.endsAt, own.adoptUntil = true, nil, nil, nil
end

-- The Pack warning: lit while the player's OWN Aspect of the Pack is on.
function Sense.packup(slot, now)
	local own = slot.own
	if not (own and slot.ownIds) then return "blind", "your aspect's record" end
	if slot.ownRoute == "plain" then
		local ok, status = ns.safecallok(ReadOwn, slot.ownIds, own.worn, FOUND, true)
		if not ok or status == "blind" then return "blind", "your auras" end
		if status == "up" then
			own.worn = FOUND.id
			return "yes"
		end
		return "no", "your Aspect of the Pack is off"
	end
	if own.gone == false then return "yes" end
	if own.gone == true then return "no", "your Aspect of the Pack is off (by its record)" end
	return "blind", "no record of your aspect"
end

-- For /manners debug: the route and each rank's secrecy level.
function Sense.OwnWords(slot)
	local own = slot.own or {}
	local route
	if slot.ownRoute == "plain" then
		route = "never secret"
	elseif own.instance then
		route = "by the removal list"
	elseif own.endsAt then
		route = "by its clock only"
	else
		route = "blind"
	end
	local levels = {}
	for i, id in ipairs(slot.ownIds or {}) do
		levels[#levels + 1] = id .. "=" .. tostring(slot.ownSecrecy and slot.ownSecrecy[i] or "?")
	end
	return ("own buff route: %s; rank secrecy: %s"):format(route, table.concat(levels, " "))
end

-- The game's per-spell lock flag, read only while a loss of control is on you:
-- true, false or nil. Seen false once, it is proven to tell cases apart.
local function LockFlag(slot)
	local spellApi = _G.C_Spell
	if type(spellApi) ~= "table" or type(spellApi.GetSpellLossOfControlCooldownInfo) ~= "function" then return nil end
	local rec = plain(spellApi.GetSpellLossOfControlCooldownInfo(slot.id))
	if type(rec) ~= "table" then return nil end
	local flag = plain(rec.isActive)
	if flag == false then Sense.lockProven = true end
	return flag
end

-- A stun or a root: the loss of control the client reports, the kind plain
-- where it will say. Where the game withholds the kind (Forever, in a fight),
-- only what the game itself says of it lights Blink: you have lost control of
-- your character (HasFullControl plainly false) and the game leaves Blink free
-- under it (its loss-of-control lock for the spell, a field it never hides,
-- plainly off). That is a stun: a fear, a sheep or a silence lock Blink, and a
-- root, a disarm or a school lockout leave you in control, so they stay dark
-- (a root lights only where the game names it). Anything less is "blind", and
-- Blink's row is dark on a blind need: a card the player clicks must cast and
-- free them (the owner's Blink lit at the pull with nothing on him, 29 November).
-- Where the client has no loss-of-control API, the control events start the
-- same question, ended by PLAYER_CONTROL_GAINED or ten seconds.
function Sense.stuck(slot, now)
	local breakFree = ns.BreakFree
	local read = breakFree and breakFree.ReadLoss
	if not read then return "blind", "a loss of control" end
	local hit, kind, how, count = read(slot.row)
	slot.lossHow, slot.lockFlag = how, nil
	-- The kind the game named plainly, for the card's reason line ("you are stunned").
	slot.lossKind = (type(kind) == "string" and kind ~= "?") and kind or nil
	if hit then
		slot.lockFlag = LockFlag(slot)
		-- A stun the game says Blink cannot be cast under: a click would do nothing.
		if slot.lockFlag == true then return "no", "the game locks it under this loss of control" end
		return "yes"
	end
	if how == "plain" then
		slot.lockFlag = LockFlag(slot)
		return "no", "not a stun or a root"
	end
	local reported = how == "secret" and type(count) == "number" and count > 0
	if not reported then
		if how == nil and kind == nil then return "no", "you have control" end
		-- The count itself is hidden, or the client has no such API: only a control
		-- lost event says control is gone.
		-- Control lost (PLAYER_CONTROL_LOST), or a loss of control reported by the game
		-- that it would not name (LOSS_OF_CONTROL_ADDED, Sense.locAt): either starts the guess.
		local lostAt = Sense.lostAt or Sense.locAt
		if not lostAt then return "no", "you have control" end
		local full
		if type(_G.HasFullControl) == "function" then full = plain(_G.HasFullControl()) end
		if full == true or now - lostAt > UNSURE_SECONDS then
			Sense.lostAt, Sense.locAt = nil, nil
			return "no", "you have control"
		end
	end
	local flag = LockFlag(slot)
	slot.lockFlag = flag
	if flag == true then return "no", "the game locks it under this loss of control" end
	local full
	if type(_G.HasFullControl) == "function" then full = plain(_G.HasFullControl()) end
	if flag == false and full == false then return "yes" end
	return "blind", "a loss of control the game would not name"
end

-- Hypothermia, where the client has it: a plain aura where readable, else the
-- row's own lockout from your own cast. A nil in a fight is never read as absent
-- on its own.
function Sense.nolockout(slot, now)
	local lock = slot.row.lockout
	if not lock then return "yes" end
	local auras = _G.C_UnitAuras
	if type(auras) == "table" and type(auras.GetPlayerAuraBySpellID) == "function" then
		if type(plain(auras.GetPlayerAuraBySpellID(lock.aura))) == "table" then return "no", "Hypothermia" end
	end
	if slot.castAt and now - slot.castAt < lock.seconds then return "no", "Hypothermia" end
	return "yes"
end

---------------------------------------------------------------------------
-- the gem: bags counted at the pull and on the fight's bag events, never per flush
---------------------------------------------------------------------------

-- How many of each of the row's items the bags hold, by a direct call after a
-- type() check (no pcall, no safecall: this runs in a fight on a bag event); a
-- count the client will not give counts as none.
function Sense.CountItems(slot)
	local counts = slot.count or {}
	slot.count = counts
	local api = _G.C_Item
	local call = type(api) == "table" and type(api.GetItemCount) == "function" and api.GetItemCount or _G.GetItemCount
	for _, id in ipairs(slot.row.items or {}) do
		local n
		if type(call) == "function" then n = plain(call(id)) end
		counts[id] = type(n) == "number" and n or 0
	end
	return counts
end

-- An item's cooldown by the client's own figures: true running, false over or
-- never begun, nil where the figures say nothing (hidden in a fight).
local function ItemCooling(id, now)
	local active, start, duration
	local spellApi = _G.C_Spell
	if type(spellApi) == "table" and type(spellApi.GetItemCooldown) == "function" then
		local rec = plain(spellApi.GetItemCooldown(id))
		if type(rec) == "table" then
			active, start, duration = plain(rec.isActive), plain(rec.startTime), plain(rec.duration)
		end
	end
	if active == nil and start == nil then
		local container, itemApi = _G.C_Container, _G.C_Item
		local call = type(container) == "table" and container.GetItemCooldown
			or type(itemApi) == "table" and itemApi.GetItemCooldown or _G.GetItemCooldown
		if type(call) == "function" then
			local a, b = call(id)
			start, duration = plain(a), plain(b)
		end
	end
	if active == true then return true end
	if active == false then return false end
	if type(start) == "number" and type(duration) == "number" then
		if duration > 1.5 and start + duration > now then return true end
		return false
	end
	return nil
end

-- A gem of a kind this client names is in the bags and off its cooldown.
function Sense.itemready(slot, now)
	local counts = slot.count
	local anyCount, plainReady, unknown = false, false, false
	for _, id in ipairs(slot.row.items or {}) do
		if counts and (counts[id] or 0) > 0 then
			anyCount = true
			local cooling = ItemCooling(id, now)
			if cooling == false then plainReady = true
			elseif cooling == nil then unknown = true end
		end
	end
	if not anyCount then return "no", "no gem in your bags" end
	if plainReady then return "yes" end
	if unknown then
		-- Nothing readable: Manners' own clock, begun by your own use of it.
		if slot.readyAt and now < slot.readyAt then return "no", "the gem is cooling down" end
		return "yes"
	end
	return "no", "the gem is cooling down"
end

---------------------------------------------------------------------------
-- the drink: out of a fight only, so every call here may be a plain one
---------------------------------------------------------------------------

local drinkNames, drinkSpell, drinkItem = {}, {}, {}

-- The client's name for the row's drink spell ("Drink"), kept; a name the client
-- has not loaded yet is not kept.
function Sense.DrinkName(slot)
	local id = slot.row.drink
	local name = drinkNames[id]
	if name == nil then
		name = ns.SpellNameFor(id)
		if type(name) ~= "string" or name == "" then return nil end
		drinkNames[id] = name
	end
	return name
end

-- Whether an own cast's spell id is a drink (a drink item casts its own spell
-- of the same name), kept per id like the pet's meals are.
function Sense.DrinkSpell(slot, id)
	if type(id) ~= "number" then return false end
	local known = drinkSpell[id]
	if known ~= nil then return known end
	local drink = Sense.DrinkName(slot)
	if not drink then return false end
	local name = ns.SpellNameFor(id)
	if type(name) ~= "string" then return false end
	known = name == drink
	drinkSpell[id] = known
	return known
end

local function Usable(id)
	local api = _G.C_Item
	local call = type(api) == "table" and api.IsUsableItem or _G.IsUsableItem
	if type(call) ~= "function" then return true end
	return plain(call(id)) ~= false
end

-- Whether the item's use spell is a drink: its use spell's name against the
-- client's "Drink". A name the client has not loaded is not kept, so the next
-- count asks again. Food's use spell is "Food", never a drink. Honest limit: on
-- Mists and retail a drink whose spell is "Refreshment" or "Food & Drink" is not
-- recognised here (a conjured one still is, from the mage's own list).
local function IsDrinkItem(slot, id)
	local known = drinkItem[id]
	if known ~= nil then return known end
	local api = _G.C_Item
	local call = type(api) == "table" and api.GetItemSpell or _G.GetItemSpell
	local drink = Sense.DrinkName(slot)
	if type(call) ~= "function" or not drink then return false end
	local name = plain(call(id))
	if type(name) ~= "string" or name == "" then return false end
	known = name == drink
	drinkItem[id] = known
	return known
end

-- The level an item asks of whoever uses it.
local function MinLevel(id)
	local api = _G.C_Item
	local call = type(api) == "table" and api.GetItemInfo or _G.GetItemInfo
	if type(call) ~= "function" then return 0 end
	local level = plain((select(5, call(id))))
	return type(level) == "number" and level or 0
end

-- Walks the bags once, out of a fight (a refresh, or the flush after a bag
-- event; never at the pull, never in a fight, never per mana event): the best
-- drink there. Your conjured water first, the best your level allows (the
-- mage's own list, best first), then any other drink the bags hold, the highest
-- level it asks first. An item the client calls unusable is passed over. Direct
-- calls after type() checks, no pcall. True when the pick changed.
function Sense.CountDrinks(slot)
	local held = {}
	local container = _G.C_Container
	local slotsIn = type(container) == "table" and container.GetContainerNumSlots or _G.GetContainerNumSlots
	local itemIn = type(container) == "table" and container.GetContainerItemID or _G.GetContainerItemID
	if type(slotsIn) == "function" and type(itemIn) == "function" then
		for bag = 0, 4 do
			local n = plain(slotsIn(bag))
			if type(n) == "number" then
				for i = 1, n do
					local id = plain(itemIn(bag, i))
					if type(id) == "number" then held[id] = true end
				end
			end
		end
	end
	local level = type(_G.UnitLevel) == "function" and plain(_G.UnitLevel("player")) or nil
	if type(level) ~= "number" then level = nil end
	local pick
	local conjured = {}
	local courtesy = ns.Courtesy
	local rows = courtesy and courtesy.WaterRows and courtesy.WaterRows() or {}
	for _, row in ipairs(rows) do
		for _, item in ipairs(row.items) do conjured[item] = true end
	end
	for _, row in ipairs(rows) do
		if not pick and (row.level == nil or level == nil or row.level <= level) then
			for _, item in ipairs(row.items) do
				if held[item] and (level == nil or ((row.needs and row.needs[item]) or 0) <= level) and Usable(item) then
					pick = item
					break
				end
			end
		end
	end
	if not pick then
		local best
		for id in pairs(held) do
			if not conjured[id] and IsDrinkItem(slot, id) then
				local need = MinLevel(id)
				if (level == nil or need <= level) and Usable(id)
					and (not best or need > best.need or (need == best.need and id < best.id)) then
					best = { id = id, need = need }
				end
			end
		end
		pick = best and best.id
	end
	local changed = slot.drinkPick ~= pick
	slot.drinkPick = pick
	slot.drinkIcon = nil
	if pick then
		local api = _G.C_Item
		local icon = type(api) == "table" and type(api.GetItemIconByID) == "function" and api.GetItemIconByID(pick)
		if not icon and type(_G.GetItemIcon) == "function" then icon = _G.GetItemIcon(pick) end
		slot.drinkIcon = icon or nil
	end
	return changed
end

-- A drink is in the bags (a field: the bags are walked by CountDrinks, never here).
function Sense.drinkheld(slot)
	if not slot.drinkPick then return "no", "no drink in your bags" end
	return "yes"
end

-- Standing still, alive, on your feet: a few plain calls, an unreadable answer
-- counts as "not".
function Sense.still(slot)
	if plain(UnitIsDeadOrGhost("player")) == true then return "no", "you are dead" end
	if Sense.moving then return "no", "you are moving" end
	if type(_G.IsMounted) == "function" and plain(_G.IsMounted()) == true then return "no", "you are mounted" end
	if type(_G.IsSwimming) == "function" and plain(_G.IsSwimming()) == true then return "no", "you are swimming" end
	if (type(_G.UnitOnTaxi) == "function" and plain(_G.UnitOnTaxi("player")) == true)
		or (type(_G.IsFlying) == "function" and plain(_G.IsFlying()) == true) then
		return "no", "you are on a taxi"
	end
	if slot.row.forms and type(_G.GetShapeshiftForm) == "function" then
		local form = plain(_G.GetShapeshiftForm())
		if type(form) == "number" and form > 0 then return "no", "you are shapeshifted" end
	end
	return "yes"
end

-- Not drinking already, whichever shape the Drink aura comes back in. Plain: a
-- table says you are drinking, and a plain absence ends the clock early (you
-- drank to full). Hidden or thrown: the clock of your own drink (a cast of the
-- drink spell, a press of the button), ended by moving.
function Sense.notdrinking(slot, now)
	local name = Sense.DrinkName(slot)
	local auras = _G.C_UnitAuras
	if type(auras) == "table" then
		-- Restricted reads: a throw is told from a plain nil. A plain absence ends the
		-- clock only once this drink's aura has been seen (the cast comes before the
		-- aura lands, and a conjured refreshment has an aura of its own name), read by
		-- the name of the Drink spell and by the id of the cast that began the clock.
		local absent = false
		if name and type(auras.GetAuraDataBySpellName) == "function" then
			local ok, rawAura = pcall(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
			if ok and not Secret(rawAura) then
				if type(rawAura) == "table" then slot.auraSeen = true return "no", "you are drinking" end
				absent = true
			end
		end
		if slot.drinkCast and type(auras.GetPlayerAuraBySpellID) == "function" then
			local ok, rawById = pcall(auras.GetPlayerAuraBySpellID, slot.drinkCast)
			if ok and not Secret(rawById) then
				if type(rawById) == "table" then slot.auraSeen = true return "no", "you are drinking" end
				absent = true
			end
		end
		if absent and slot.auraSeen then slot.castAt, slot.auraSeen = nil, nil end
	end
	if slot.castAt and now - slot.castAt < (slot.row.seconds or 0) then return "no", "you are drinking" end
	return "yes"
end

---------------------------------------------------------------------------
-- falling: no event says so on any client, so a watch asks IsFalling (Moments.lua)
---------------------------------------------------------------------------

local FALL_SECONDS = 1.0
-- Since when the watch has read "falling" without a break, and whether the
-- game hid the answer at the last read.
Sense.fallSince, Sense.fallSecret = nil, false

-- One read of IsFalling, for the watch: keeps fallSince and fallSecret. Answers
-- whether you are falling plainly.
function Sense.ReadFall(now)
	if type(_G.IsFalling) ~= "function" then
		Sense.fallSince, Sense.fallSecret = nil, false
		return false
	end
	local rawFall = _G.IsFalling()
	if Secret(rawFall) then
		Sense.fallSince, Sense.fallSecret = nil, true
		return false
	end
	Sense.fallSecret = false
	if plain(rawFall) == true then
		if not Sense.fallSince then Sense.fallSince = now end
		return true
	end
	Sense.fallSince = nil
	return false
end

function Sense.falling(slot, now)
	if Sense.fallSecret then return "no", "the game would not say whether you fall" end
	local since = Sense.fallSince
	if not since or now - since < FALL_SECONDS then return "no", "you are not falling" end
	if type(_G.IsFlying) == "function" and plain(_G.IsFlying()) == true then return "no", "you are flying" end
	if type(_G.UnitOnTaxi) == "function" and plain(_G.UnitOnTaxi("player")) == true then return "no", "you are on a taxi" end
	if plain(UnitIsDeadOrGhost("player")) == true then return "no", "you are dead" end
	if slot.castAt and now - slot.castAt < (slot.row.seconds or 0) then return "no", "it is on you" end
	return "yes"
end

---------------------------------------------------------------------------
-- the wards: what the target casts, and what has just hit you, by school
---------------------------------------------------------------------------

-- What the target's cast tells of its school, by the route this client has
-- (asked once at setup, Sense.ProbeSchool, and shown by /manners debug and the
-- self-test as "cast school: ..."):
--   exact            the spell id is plain: CastSchools.lua (generated from the
--                    client's own spell data) says whether it burns or freezes
--   from the game    the id is hidden, and the game takes it: a curve over spell
--                    ids is evaluated at the hidden id and the hidden answer
--                    paints the ward's art ("school"), so the game itself lights
--                    the ward and Lua never learns the id
--   by what hit you  neither: the rule further down, the last school to hit you
-- On the first two routes a ward is only ever lit from the id itself, never from
-- a guess. Where the game refuses a route (a pcall at setup, or at the first use
-- when nothing hidden was at hand to try) the fallback takes over silently.
local castRoute = { size = 0, exact = false, evaluated = false, refused = nil, probed = false }
Sense.castRoute = castRoute

-- Whether a value the client hides is this one (a client without hidden values
-- has no issecretvalue, and nothing there is hidden).
local function Hidden(raw)
	return Secret(raw)
end

local HIT_SECONDS = 10
-- The schools a ward answers (Fire 4, Frost 16), when each last hit you.
Sense.lastHit = {}
local WARD_SCHOOLS = { 4, 16 }

-- Whether a school mask holds a school (the schools are powers of two).
local function HasSchool(mask, bit) return mask % (bit * 2) >= bit end

-- A curve over spell ids that answers 1 at a spell of the school and 0 at any
-- other id: a Linear curve with a narrow triangle round each id, so nothing
-- depends on how the client's Step type snaps.
local function BuildSchoolCurve(bit)
	local ids = {}
	for id, mask in pairs(ns.CAST_SCHOOLS or {}) do
		if HasSchool(mask, bit) then ids[#ids + 1] = id end
	end
	if #ids == 0 then return nil end
	table.sort(ids)
	local curve = _G.C_CurveUtil.CreateCurve()
	curve:SetType(Enum.LuaCurveType.Linear)
	for _, id in ipairs(ids) do
		curve:AddPoint(id - 0.25, 0)
		curve:AddPoint(id, 1)
		curve:AddPoint(id + 0.25, 0)
	end
	return curve
end

-- Setup, out of a fight, once (Prompt/Moments.lua, with Sense.Probe): sizes the
-- client's table and, where the client keeps values from addons and has curves,
-- builds the two curves and tries them on a hidden number if one is at hand
-- (your own mana, hidden on Forever even out of a fight): the curve evaluated
-- at it, the answer painted on a frame of the probe's own. Whatever refuses is
-- written down and the fallback takes over; nothing here runs per event.
function Sense.ProbeSchool()
	castRoute.size, castRoute.exact, castRoute.evaluated, castRoute.refused, castRoute.curves = 0, false, false, nil, nil
	castRoute.probed = true
	for _ in pairs(ns.CAST_SCHOOLS or {}) do castRoute.size = castRoute.size + 1 end
	if castRoute.size == 0 then
		castRoute.refused = "no table of spells for this client"
		return
	end
	if issecretvalue == nil then return end
	if not can.curve then
		castRoute.refused = "this client has no curves"
		return
	end
	local ok, fire, frost = pcall(function() return BuildSchoolCurve(4), BuildSchoolCurve(16) end)
	if not ok or not fire or not frost then
		castRoute.refused = ok and "no spells of one school" or ("the game would not build the curve: " .. tostring(fire))
		return
	end
	castRoute.curves = { [4] = fire, [16] = frost }
	local rawProbe
	if type(_G.UnitPower) == "function" then rawProbe = _G.UnitPower("player", MANA) end
	if not (type(rawProbe) == "number" and Hidden(rawProbe)) then return end
	local rawLit
	ok, rawLit = pcall(fire.Evaluate, fire, rawProbe)
	if not ok then
		castRoute.refused = "Curve:Evaluate refused a hidden number: " .. tostring(rawLit)
		ns.Trail("fight", "the game refused a hidden spell id in a curve: " .. tostring(rawLit))
		return
	end
	castRoute.evaluated = true
	local scratch = _G.CreateFrame("Frame")
	if not Sense.Paint(scratch, "school", rawLit) then
		castRoute.refused = "the game would not paint from the curve's answer: " .. tostring(refused.school)
	end
end

-- How this client names a cast's school, for /manners debug and the self-test:
-- the route and, where it is the fallback or not yet settled, why.
function Sense.SchoolRoute()
	if castRoute.exact then
		return "exact", ("the game names the spell and CastSchools.lua knows %d"):format(castRoute.size)
	end
	if castRoute.refused or refused.school then
		return "by what hit you", castRoute.refused or ("the game would not paint from it: " .. tostring(refused.school))
	end
	if castRoute.evaluated and tried.school then
		return "from the game", "a curve over spell ids, evaluated at the hidden id by the game"
	end
	return "waiting for the first cast",
		"the first cast decides it: exact when its spell id is plain, from the game when the id is hidden and the game takes it"
end

-- UNIT_COMBAT on you: a wound of a school the game states plainly. A hidden
-- mask is ignored.
function Sense.Hit(action, rawMask, now)
	if plain(action) ~= "WOUND" then return end
	local mask = plain(rawMask)
	if type(mask) ~= "number" or mask <= 0 then return end
	for _, bit in ipairs(WARD_SCHOOLS) do
		if HasSchool(mask, bit) then Sense.lastHit[bit] = now end
	end
end

-- The target's cast and what the route says of it, the spell id read in one
-- place (a cast's returns put the id eighth on Classic Era and ninth elsewhere;
-- a channel's seventh or eighth):
--   "none"          nothing is being cast
--   "exact", mask   a plain id, and the table's mask of it (0: not fire or frost)
--   "game"          a hidden id the game takes: slot.castLit holds the hidden
--                   answer for this ward's school, for the game to paint
--   "unknown"       a cast whose school this client does not give
function Sense.CastSchool(slot, bit)
	if slot.castOn == false then return "none" end
	local rawName, _, _, _, _, _, _, rawEighth, rawNinth = UnitCastingInfo("target")
	local rawId
	if type(rawName) == "nil" then
		local rawSeventh
		rawName, _, _, _, _, _, rawSeventh, rawEighth = UnitChannelInfo("target")
		if type(rawEighth) == "number" then
			rawId = rawEighth
		elseif type(rawSeventh) == "number" then
			rawId = rawSeventh
		end
	elseif type(rawNinth) == "number" then
		rawId = rawNinth
	elseif type(rawEighth) == "number" then
		rawId = rawEighth
	end
	if type(rawName) == "nil" then return "none" end
	if type(rawId) ~= "number" then return "unknown" end
	if not Hidden(rawId) then
		local id = plain(rawId)
		local known = ns.CAST_SCHOOLS
		if type(id) ~= "number" or not known or castRoute.size == 0 then return "unknown" end
		castRoute.exact = true
		return "exact", known[id] or 0
	end
	local curve = castRoute.curves and castRoute.curves[bit]
	if not curve or castRoute.refused or refused.school then return "unknown" end
	local rawLit
	if castRoute.evaluated then
		rawLit = curve:Evaluate(rawId)
	else
		-- Nothing hidden was at hand at setup: the first hidden id is the trial.
		local ok
		ok, rawLit = pcall(curve.Evaluate, curve, rawId)
		if not ok then
			castRoute.refused = "Curve:Evaluate refused a hidden spell id: " .. tostring(rawLit)
			ns.Trail("fight", "the game refused a hidden spell id in a curve: " .. tostring(rawLit))
			return "unknown"
		end
		castRoute.evaluated = true
	end
	if type(rawLit) ~= "number" then return "unknown" end
	slot.castLit = { "school", rawLit }
	return "game"
end

-- Damage of the row's school hit you in the last ten seconds, and no other
-- ward school hit more recently. Or your target is casting now, its school is
-- not given by this client (`guess`) and, this fight, the last ward school to
-- hit you was this one: the guess the owner asked for while the enemy casts.
-- Nothing hit yet: dark. The third answer says which branch said yes: a hit
-- within HIT_SECONDS (true), or the guess alone (false).
local function ByHit(slot, now, guess)
	local school = slot.row.school
	local at = school and Sense.lastHit[school]
	if not at then return "no", "nothing of that kind has hit you" end
	local recent = now - at <= HIT_SECONDS
	for other, when in pairs(Sense.lastHit) do
		if other ~= school and when > at and (not recent or now - when <= HIT_SECONDS) then
			return "no", "another kind hit you more recently"
		end
	end
	if recent then return "yes", nil, true end
	if guess then return "yes", nil, false end
	return "no", "your target is not casting and nothing of that kind hit you lately"
end

-- A ward lights when the cast itself is of its school (exact; or from the game,
-- before the hit lands), or by what hit you.
function Sense.schoolhit(slot, now)
	local bit = slot.row.school
	if not bit then return "no", "nothing of that kind has hit you" end
	local route, mask = Sense.CastSchool(slot, bit)
	-- Which route lit it, for the card's reason line: the cast itself, or the hit.
	slot.wardRoute = "cast"
	if route == "exact" and HasSchool(mask, bit) then return "yes" end
	local verdict, why, recent = ByHit(slot, now, route == "unknown")
	-- "Just hit you" only for a hit within the last HIT_SECONDS: what lit a ward on
	-- the guess is the target's cast, whenever the last hit was.
	slot.wardRoute = (verdict == "yes" and recent == true) and "hit" or "cast"
	if verdict == "yes" then return "yes" end
	if route == "game" then
		slot.game = slot.castLit
		return "game", "whether your target casts a spell of that kind"
	end
	if route == "exact" then return "no", "your target is casting something that is not of that kind" end
	return verdict, why
end

---------------------------------------------------------------------------
-- Spellsteal, the spells that strip a buff, and Cold Snap
---------------------------------------------------------------------------

local STEAL_MAX = 8
-- The game's own filter: the buffs somebody in your group could remove,
-- enrages on an enemy included (Blizzard's AuraUtil.AuraFilters, forever branch).
local DISPELLABLE = "HELPFUL|RAID_PLAYER_DISPELLABLE"
local listTried, listRefused = false, nil
Sense.listRefused = nil

-- A readable record's kind (its dispelName: "Magic", or "" or "Enrage" for an
-- enrage) against the kinds the row's spell removes: "fits", "plain" (readable,
-- and not one of them, or none) or "hidden"; nil for a row that names no kinds.
local function KindOf(rec, kinds)
	if not kinds then return nil end
	local rawKind = rec.dispelName
	if Secret(rawKind) then return "hidden" end
	local kind = plain(rawKind)
	if type(kind) == "string" and kinds[kind] then return "fits" end
	return "plain"
end

-- The game's list of the target's buffs somebody in your group could remove: a
-- plain table of ids, or nil. Its first call goes through one pcall (a client that
-- does not know the filter throws); refused, it is never asked again this session.
local function DispellableList(listed)
	if listRefused then return nil end
	if listTried then return listed("target", DISPELLABLE) end
	local ok, ids = pcall(listed, "target", DISPELLABLE)
	listTried = true
	if not ok then
		listRefused = tostring(ids)
		Sense.listRefused = listRefused
		ns.Trail("fight", "the game refused the dispellable filter: " .. listRefused)
		return nil
	end
	return ids
end

-- Where the kinds came back hidden: the game's own filter decides. An empty list
-- says nothing of the target's can be removed by anybody. A list with something
-- in it says you can remove it only while you are on your own (in a group it may
-- be a buff only somebody else removes): "yes" then, nil otherwise.
local function ByFilter(listed)
	local ids = DispellableList(listed)
	if type(ids) ~= "table" or Secret(ids) then return nil end
	if #ids == 0 then return "no" end
	if type(_G.IsInGroup) == "function" and plain(_G.IsInGroup()) == false then return "yes" end
	return nil
end

-- A buff on a hostile target that the row's spell takes away. `kinds` is the
-- set of aura kinds the spell removes (nil: none counted); `purge` counts the
-- game's isStealable flag, which marks a buff you can steal or purge (Blizzard's
-- target frame reads it as canStealOrPurge). Plain where the auras are readable;
-- where they are withheld, the plain list of buff ids is walked and each record's
-- hidden flag is handed to the game, ORed ("any"); where only the kinds are
-- hidden, the game's own filter of what can be removed decides (ByFilter).
local function BuffWalk(slot, kinds, purge, words)
	local auras = _G.C_UnitAuras
	if type(auras) ~= "table" then return "blind", "your target's buffs" end
	local byIndex = auras.GetAuraDataByIndex
	local withheld = false
	if type(byIndex) == "function" then
		for i = 1, 40 do
			local rec = byIndex("target", i, "HELPFUL")
			if type(rec) ~= "table" then
				if Secret(rec) then withheld = true end
				break
			end
			if Secret(rec) then
				withheld = true
				break
			end
			local kind = KindOf(rec, kinds)
			if kind == "fits" then return "yes" end
			if kind == "hidden" then
				withheld = true
				break
			end
			if purge then
				local rawFlag = rec.isStealable
				if Secret(rawFlag) then
					withheld = true
					break
				end
				if plain(rawFlag) == true then return "yes" end
			end
		end
	end
	local listed = auras.GetUnitAuraInstanceIDs
	if type(listed) ~= "function" then
		if withheld then return "blind", "your target's buffs" end
		return "no", words.none
	end
	local ids = listed("target", "HELPFUL")
	if type(ids) ~= "table" or Secret(ids) then return "blind", "your target's buffs" end
	if #ids == 0 then return "no", "your target has no buffs" end
	local byId = auras.GetAuraDataByAuraInstanceID
	if type(byId) ~= "function" then return "blind", "your target's buffs" end
	local held, count, sawPlain, sawHidden = {}, 0, false, false
	for i = 1, math.min(#ids, STEAL_MAX) do
		local rec = byId("target", ids[i])
		if type(rec) == "table" and not Secret(rec) then
			local kind = KindOf(rec, kinds)
			if kind == "fits" then return "yes" end
			if kind == "plain" then sawPlain = true end
			if kind == "hidden" then sawHidden = true end
			local rawSteal
			if purge then rawSteal = rec.isStealable end
			if type(rawSteal) == "boolean" then
				if Secret(rawSteal) then
					count = count + 1
					held[count] = rawSteal
				else
					sawPlain = true
					if plain(rawSteal) == true then return "yes" end
				end
			end
		elseif kinds then
			sawHidden = true
		end
	end
	if kinds and (sawHidden or not sawPlain) then
		local verdict = ByFilter(listed)
		if verdict == "yes" then return "yes" end
		if verdict == "no" then return "no", words.none end
	end
	if count > 0 then
		if CanPaint("any") then
			slot.game = { "any", nil, held, count }
			return "game", words.game
		end
		return "blind", words.game
	end
	if sawPlain and not sawHidden then return "no", words.none end
	return "blind", "your target's buffs"
end

local STEAL_WORDS = { none = "nothing to steal", game = "whether a buff of your target can be stolen" }
local REMOVE_WORDS = { none = "nothing you can remove", game = "whether a buff of your target can be removed" }

-- WoW Forever 1.60.1 in a fight: an addon's read of the target's auras does not
-- come back withheld, it throws ("Auras cannot be accessed when secret while
-- tainted", GitHub issue 85: a priest's Dispel Magic card, every repaint of every
-- fight). One pcall per walk, a restricted aura read: a refusal is "blind", said
-- once in the trail, never an error.
local refusalSaid = false
local function Refused(err, what)
	if not refusalSaid then
		refusalSaid = true
		ns.Trail("fight", "the game refused to read " .. what .. ": " .. tostring(err))
	end
	return "blind", what
end

local function GuardedWalk(slot, kinds, purge, words)
	local ok, verdict, why = pcall(BuffWalk, slot, kinds, purge, words)
	if not ok then return Refused(verdict, "your target's buffs") end
	return verdict, why
end

-- A buff on the target the game marks as stealable (Spellsteal).
function Sense.stealable(slot)
	return GuardedWalk(slot, nil, true, STEAL_WORDS)
end

-- A buff on the target the row's spell removes (Purge, an offensive Dispel Magic,
-- Shield Slam, Tranquilizing Shot): by the kinds of the row (row.kinds) and, for a
-- spell that removes magic, the game's own flag (row.purge).
function Sense.removable(slot)
	local row = slot.row
	return GuardedWalk(slot, row.kinds, row.purge == true, REMOVE_WORDS)
end

-- A debuff on the friendly target that slows or roots it (#71): its spell id in
-- ImpairData.lua's list. A record the game withholds leaves it blind; a read
-- the game refuses outright too (GuardedWalk).
local function ImpairWalk()
	local auras = _G.C_UnitAuras
	local byIndex = type(auras) == "table" and auras.GetAuraDataByIndex or nil
	if type(byIndex) ~= "function" then return "blind", "your target's debuffs" end
	local list = ns.IMPAIRING or {}
	for i = 1, 40 do
		local rec = byIndex("target", i, "HARMFUL")
		if type(rec) ~= "table" then
			if Secret(rec) then return "blind", "your target's debuffs" end
			break
		end
		if Secret(rec) or Secret(rec.spellId) then return "blind", "your target's debuffs" end
		local id = plain(rec.spellId)
		if id and list[id] then return "yes" end
	end
	return "no", "your target is not slowed or rooted"
end

function Sense.impaired()
	local ok, verdict, why = pcall(ImpairWalk)
	if not ok then return Refused(verdict, "your target's debuffs") end
	return verdict, why
end

-- Cold Snap brings back the partner spell: lit only while that one is plainly on
-- cooldown, by the game's own figures or Manners' own clock for it. A partner
-- that is ready, or whose cooldown the fight hides and no clock of ours knows,
-- keeps it dark.
function Sense.partnercooling(slot, now)
	local partner = slot.partner
	if not partner then return "no", "the spell it brings back is not known" end
	local cooling = Cooling(partner, partner.id, now)
	-- A partner held only by the global cooldown (an Ice Block that was just cast, or
	-- any other spell's global cooldown) is ready, or Cold Snap would light for nothing.
	if cooling == true and OnlyGcd(partner, now) then return "no", "the spell it brings back is ready" end
	if cooling == true then return "yes" end
	if cooling == false then return "no", "the spell it brings back is ready" end
	if partner.readyAt and now < partner.readyAt then return "yes" end
	return "no", "the spell it brings back is ready, or its cooldown is hidden"
end

---------------------------------------------------------------------------
-- evaluating a row
---------------------------------------------------------------------------

-- The words for what a lit button saw, for the trail and the tooltip.
Sense.WORDS = {
	fight = "in a fight", ready = "ready", usable = "castable", enemy = "a hostile target",
	friendly = "a friendly target",
	casting = "your target is casting", interruptible = "it can be interrupted", inrange = "in range",
	lowhealth = "your health is low", lowmana = "your mana is low", stuck = "you are stunned or rooted",
	lowpower = "your resource is low", friendlowhealth = "your friendly target is low on health",
	partylowhealth = "someone in your group is low on health", missingown = "the protection is not on you",
	nolockout = "no Hypothermia", itemready = "a gem in your bags, ready", falling = "you have been falling for a second",
	partnercooling = "the spell it brings back is cooling down", stealable = "a buff you can steal",
	removable = "a buff you can remove", impaired = "your friendly target is slowed or rooted",
	schoolhit = "your target casts that kind, or that kind of damage just hit you", calm = "out of a fight", drinkheld = "a drink in your bags",
	still = "standing still", notdrinking = "not drinking already", owngone = "your own buff is gone",
	packup = "your Aspect of the Pack is on",
}

-- "lit", "game" or "dark" and, for dark, why; the third answer names what was
-- passed over where a hidden value had no route.
function Sense.Evaluate(slot, now)
	local row = slot.row
	local needs = row.needs
	slot.game = nil
	local game, gameWhat, passed
	for i = 1, #needs do
		local name = needs[i]
		local signal = Sense[name]
		if type(signal) ~= "function" then return "dark", "no signal " .. name end
		local verdict, why = signal(slot, now)
		if verdict == "no" then
			slot.game = nil
			return "dark", why
		elseif verdict == "blind" then
			if row.blind ~= "weak" then
				slot.game = nil
				return "dark", "hidden, and nothing on this client takes it: " .. tostring(why)
			end
			passed = passed and (passed .. ", " .. tostring(why)) or tostring(why)
		elseif verdict == "game" then
			if game == nil then
				game, gameWhat = slot.game, why
			end
		end
		slot.game = nil
	end
	if game then
		slot.game = game
		return "game", gameWhat, passed
	end
	return "lit", nil, passed
end

-- The signals a row's needs cover, as a set (for the events Pull registers).
function Sense.NeedSet(row)
	local set = {}
	for _, name in ipairs(row.needs) do set[name] = true end
	return set
end
