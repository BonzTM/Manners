-- Issue 90 (Undercity): a passer-by the game refuses for line of sight stays off
-- the prompt half a minute, then two and five minutes; a group member and a
-- favour owed keep the short steps (Queue.lua, StoodAway, PASSER_SIGHT_STEPS).
-- Every scenario name starts with "passer-sight:".

local dir, H = ...
local fail, load = H.fail, H.load

local EJP = "Ejp Ejp"
local ANNA = "Anna Aim"

local STRINGS = {
	SPELL_FAILED_AURA_BOUNCED = "A more powerful spell is already active",
	SPELL_FAILED_LOWLEVEL = "Target is too low level",
	ERR_OUT_OF_RANGE = "Out of range",
	SPELL_FAILED_LINE_OF_SIGHT = "Target not in line of sight",
	ERR_OUT_OF_MANA = "Not enough mana",
}

local function guarded(scenario, ns)
	for _, e in ipairs(ns.errors or {}) do
		fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
	end
end

-- Lines in chat saying a buff is held off somebody refused twice running.
local function told()
	local out = {}
	for _, line in ipairs(Mock.printed) do
		if line:find("twice running", 1, true) then out[#out + 1] = line end
	end
	return out
end

-- A session with Ejp beside you on a nameplate and nobody targeted. Returns ns and the function that puts everything back.
local function session(scenario, units)
	Mock.reset()
	local saved = {}
	for key, text in pairs(STRINGS) do
		saved[key] = rawget(_G, key)
		rawset(_G, key, text)
	end
	local restoreUnits = H.strangers(units or { nameplate1 = { "Ejp", "Ejp" } })
	local function restore()
		restoreUnits()
		for key in pairs(STRINGS) do rawset(_G, key, saved[key]) end
	end
	local ns = load(scenario)
	if not ns then
		restore()
		return nil
	end
	H.freshPrompt(ns, scenario)
	ns.db.profile.verbose = false
	Mock.timers = {}
	Mock.printed = {}
	Mock.unitNames.target = nil
	ns.pressAt = nil
	ns.addon:PLAYER_TARGET_CHANGED()
	return ns, restore
end

local function entryFor(ns)
	return { name = EJP, short = EJP, targetName = EJP, unit = "nameplate1",
		buff = ns.FindBuff("MAGE", "intellect"), reason = "nearby", ranged = true }
end

local guids = 0

-- One press the client sends and the server refuses: the cast goes out,
-- settles, and UNIT_SPELLCAST_FAILED names it a moment later. `err` is an
-- error line, "before" or "after" the refusal; `errorType` its message type.
-- Returns false when the press parked nothing.
local function refusedPress(ns, err, order, errorType)
	guids = guids + 1
	local guid = "Cast-X" .. guids
	local button = ns.Prompt:GetButton()
	Mock.advance(2)
	ns.pendingClick = nil
	ns.Prompt:ApplyTarget(entryFor(ns))
	local post = button.scripts.PostClick
	if post then pcall(post, button, "LeftButton", true) end
	if not ns.pendingClick then return false end
	-- The error lands while the press is still parked, before the cast is sent.
	if order == "unsent" then
		Mock.advance(0.1)
		ns.addon:UI_ERROR_MESSAGE(nil, errorType or 0, err)
		Mock.runTimers(0.5)
		return true
	end
	ns.addon:UNIT_SPELLCAST_SENT(nil, "player", EJP, guid, 1460)
	Mock.advance(0.1)
	if order == "before" then ns.addon:UI_ERROR_MESSAGE(nil, errorType or 0, err) end
	ns.addon:UNIT_SPELLCAST_FAILED(nil, "player", guid, 1460)
	if order == "after" then ns.addon:UI_ERROR_MESSAGE(nil, errorType or 0, err) end
	Mock.runTimers(0.5)
	return true
end

-- How long from now `name` stays off the prompt, to the second (a minute and
-- more reads as 999).
local function blockedFor(ns, name)
	local now = GetTime()
	for s = 0, 600 do
		if not ns.IsBlocked(name, "intellect", now + s) then return s end
	end
	return 999
end


local LOS = "Target not in line of sight"

do
	local scenario = "passer-sight: a passer-by out of sight is held half a minute, then two and five"
	local ns, restore = session(scenario)
	if ns then
		local want = { 29, 119, 299 }
		for i = 1, 3 do
			ns.NoteRefusal(EJP, LOS, nil, true, "intellect", nil, true)
			local held = blockedFor(ns, EJP)
			if held < want[i] then fail(scenario, ("a passer-by out of sight was held only %ds"):format(held)) end
			Mock.advance(held + 1)
		end
		for _, line in ipairs(Mock.printed) do
			if line:find(EJP, 1, true) then fail(scenario, "chat spoke of a passer-by out of sight: " .. line) end
		end
		guarded(scenario, ns)
		restore()
	end
end

do
	local scenario = "passer-sight: out of sight said a moment late holds a passer-by as long"
	local ns, restore = session(scenario)
	if ns then
		local had = rawget(_G, "GetGameMessageInfo")
		rawset(_G, "GetGameMessageInfo", function(id)
			if id == 51 then return "ERR_SPELL_FAILED_S" end
		end)
		if not refusedPress(ns, LOS, "after", 51) then
			fail(scenario, "SKIPPED -- the press parked nothing")
		else
			local held = blockedFor(ns, EJP)
			if held < 29 then fail(scenario, ("a passer-by out of sight, said late, was held only %ds"):format(held)) end
			local said = false
			for _, row in ipairs(ns.db.char.trail or {}) do
				if row.text:find("where they stand", 1, true) and row.text:find("ERR_SPELL_FAILED_S", 1, true) then said = true end
			end
			if not said then fail(scenario, "the trail does not say a late out of sight was held as where they stand") end
		end
		rawset(_G, "GetGameMessageInfo", had)
		guarded(scenario, ns)
		restore()
	end
end

do
	local scenario = "passer-sight: refused out of sight before the settle holds a passer-by"
	local ns, restore = session(scenario)
	if ns then
		if not refusedPress(ns, LOS, "unsent") then
			fail(scenario, "SKIPPED -- the press parked nothing")
		else
			local held = blockedFor(ns, EJP)
			if held < 29 then fail(scenario, ("a passer-by refused before the settle was held only %ds"):format(held)) end
		end
		guarded(scenario, ns)
		restore()
	end
end

do
	local scenario = "passer-sight: a favour owed out of sight keeps the short steps"
	local ns, restore = session(scenario)
	if ns then
		ns.owed[EJP] = { expires = GetTime() + 3600, at = GetTime() }
		ns.NoteRefusal(EJP, LOS, nil, true, "intellect", nil, true)
		local held = blockedFor(ns, EJP)
		if held > 6 then fail(scenario, ("a favour owed out of sight was held %ds"):format(held)) end
		guarded(scenario, ns)
		restore()
	end
end

do
	local scenario = "passer-sight: a group member out of sight keeps the short steps"
	local ns, restore = session(scenario, { party1 = { "Anna", "Aim" } })
	if ns then
		local longest = 0
		for i = 1, 4 do
			ns.NoteRefusal(ANNA, LOS, nil, true, "intellect")
			local held = blockedFor(ns, ANNA)
			if i == 1 and held > 6 then fail(scenario, ("a group member out of sight was held %ds at first"):format(held)) end
			if held > longest then longest = held end
			Mock.advance(held + 1)
		end
		if longest > 31 then fail(scenario, ("a group member out of sight was held %ds"):format(longest)) end
		guarded(scenario, ns)
		restore()
	end
end
