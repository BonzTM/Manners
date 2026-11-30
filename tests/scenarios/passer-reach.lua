-- A passer-by who has walked out of reach is not pressed, and a /target that
-- finds nobody casts nothing (GitHub issue 84).
--
-- A stream of passers-by on Forever: once the one beside you was pressed, the
-- next top of the prompt was somebody remembered who passed within "Passers-by
-- within" up to ten seconds ago and was thirty yards off by now; and the macro's
-- /target of them found nobody, so the bare /cast under it landed on the player
-- ("it went to ..."). Here: a remembered passer-by measured out of the spell's
-- reach is let go at once; past the Nearby step, or last found on a nameplate,
-- three seconds are enough (ten stay for somebody found under the cursor); a
-- press the scan has just turned down casts nothing; and a cast at somebody
-- outside your group carries [help], so a /target that found nobody casts
-- nothing at all.
--
-- Every name starts with "passer-reach:" so tests/mutations/passer-reach.py can
-- name the one that has to catch each fault.

local dir, H = ...
local fail, load = H.fail, H.load
local strangers, freshPrompt, pressButton, owe = H.strangers, H.freshPrompt, H.pressButton, H.owe
local clearClicks = H.clearClicks

local ANNA, BAR_LINE = "Anna Aim", "/click MannersBar"

local function scan(ns, seconds)
	for _ = 1, math.floor(seconds / 0.4 + 0.5) do
		Mock.runTimers(0.4)
		ns.addon:Tick()
	end
end

local function fresh(ns, scenario)
	freshPrompt(ns, scenario)
	Mock.runTimers(0)
	ns.Prompt:ExitTest()
end

local function offered(ns, name)
	for _, entry in ipairs(ns.BuildQueue()) do
		if entry.name == name then return entry end
	end
	return nil
end

local function plate(ns, names, token, first, last)
	names[token] = { first, last }
	ns.addon:NAME_PLATE_UNIT_ADDED("NAME_PLATE_UNIT_ADDED", token)
end

local function unplate(ns, names, token)
	names[token] = nil
	ns.addon:NAME_PLATE_UNIT_REMOVED("NAME_PLATE_UNIT_REMOVED", token)
end

local function noErrors(scenario, ns)
	for _, e in ipairs(ns.errors or {}) do
		fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
	end
end

local function flat(text) return (tostring(text or "nil"):gsub("\n", " / ")) end

-- One scenario: the world, a loaded addon on a fresh prompt, Nearby ("near"),
-- Anna on nameplate1 five yards off. Everything put back after.
local function with(scenario, body)
	Mock.reset()
	Mock.setFlavour("camelot")
	local names = {}
	local restore = strangers(names)
	local ns = load(scenario)
	if ns then
		local ok, err = pcall(function()
			fresh(ns, scenario)
			ns.db.profile.filters.proximity = "near"
			Mock.yards = { nameplate1 = 5 }
			body(ns, scenario, names)
			noErrors(scenario, ns)
		end)
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	restore()
	Mock.reset()
end

-- Anna found on a nameplate five yards off and offered.
local function found(ns, scenario, names)
	plate(ns, names, "nameplate1", "Anna", "Aim")
	ns.addon:Tick()
	if not ns.passersBy[ANNA] then
		fail(scenario, "SKIPPED -- Anna five yards off on a nameplate was not remembered")
		return false
	end
	return true
end

-- ------------------------------------------------------------------ 1
with("passer-reach: a passer-by walked out of the spell's reach is let go at once", function(ns, scenario, names)
	if not found(ns, scenario, names) then return end
	Mock.yards.nameplate1 = 35
	Mock.rangeByUnit = { nameplate1 = false }
	ns.addon:Tick()
	if offered(ns, ANNA) then fail(scenario, "somebody measured out of the spell's reach was still offered") end
	if ns.passersBy[ANNA] then fail(scenario, "the memory kept somebody the spell no longer reaches") end
end)

-- ------------------------------------------------------------------ 2
with("passer-reach: past Nearby but still in reach goes after three seconds", function(ns, scenario, names)
	if not found(ns, scenario, names) then return end
	Mock.yards.nameplate1 = 12
	scan(ns, 2)
	if not offered(ns, ANNA) then fail(scenario, "a passer-by just past Nearby, in reach, went before three seconds") end
	scan(ns, 1.6)
	if offered(ns, ANNA) then fail(scenario, "a passer-by past Nearby was still offered 3.6 seconds on") end
end)

-- ------------------------------------------------------------------ 3
with("passer-reach: a passer-by found on a nameplate goes three seconds after it does", function(ns, scenario, names)
	if not found(ns, scenario, names) then return end
	unplate(ns, names, "nameplate1")
	ns.addon:Tick()
	if not offered(ns, ANNA) then fail(scenario, "SKIPPED -- the memory did not offer Anna once the nameplate went") return end
	scan(ns, 2)
	if not offered(ns, ANNA) then fail(scenario, "a passer-by whose nameplate went was dropped before three seconds") end
	scan(ns, 1.6)
	if offered(ns, ANNA) then fail(scenario, "a passer-by whose nameplate went was still offered 3.6 seconds on") end
end)

-- ------------------------------------------------------------------ 4
with("passer-reach: a passer-by found under the cursor stays ten seconds", function(ns, scenario, names)
	names.mouseover = { "Anna", "Aim" }
	ns.addon:Tick()
	names.mouseover = nil
	if not ns.passersBy[ANNA] then fail(scenario, "SKIPPED -- Anna under the cursor was not remembered") return end
	scan(ns, 8.8)
	if not offered(ns, ANNA) then fail(scenario, "somebody found under the cursor was dropped before ten seconds") end
	scan(ns, 1.6)
	if offered(ns, ANNA) then fail(scenario, "somebody found under the cursor was still offered after ten seconds") end
end)

-- The macro text the press ran, and the casts it logged.
local function press(ns)
	local before = #Mock.castLog
	local ran = pressButton(ns)
	if ran and ran ~= "" then Mock.runMacroText(ran) end
	local casts = {}
	for i = before + 1, #Mock.castLog do
		if Mock.castLog[i].spell and not Mock.castLog[i].refused then casts[#casts + 1] = Mock.castLog[i] end
	end
	return ran, casts
end

-- ------------------------------------------------------------------ 5
with("passer-reach: a press whose /target finds nobody casts nothing", function(ns, scenario, names)
	Mock.castEvents = "sync"
	if not found(ns, scenario, names) then return end
	unplate(ns, names, "nameplate1")
	ns.addon:Tick()
	if not offered(ns, ANNA) then fail(scenario, "SKIPPED -- Anna was not offered from memory") return end
	Mock.advance(1)
	local ran, casts = press(ns)
	if not (ran and ran:find("/target " .. ANNA, 1, true)) then
		fail(scenario, "SKIPPED -- the press was not aimed at Anna: " .. flat(ran))
		return
	end
	if not ran:find("/cast [help] ", 1, true) then
		fail(scenario, "a cast at a stranger carried no [help]: " .. flat(ran))
	end
	if #casts ~= 0 then
		fail(scenario, ("a /target that found nobody still cast %s on %s"):format(tostring(casts[1].spell), tostring(casts[1].target)))
	end
	-- With a hostile target: the mob is not blessed and stays targeted.
	clearClicks(ns)
	ns.db.profile.filters.restoreTarget = false
	Mock.runTarget = { name = "Grub", unit = "nameplate9", hostile = true }
	plate(ns, names, "nameplate1", "Anna", "Aim")
	ns.addon:Tick()
	unplate(ns, names, "nameplate1")
	ns.addon:Tick()
	if not offered(ns, ANNA) then fail(scenario, "SKIPPED -- Anna was not offered from memory again") return end
	Mock.advance(1)
	local _, casts2 = press(ns)
	if #casts2 ~= 0 then
		fail(scenario, ("a press with a hostile target cast %s on %s"):format(tostring(casts2[1].spell), tostring(casts2[1].target)))
	end
	if not (Mock.runTarget and Mock.runTarget.name == "Grub") then fail(scenario, "the mob was not left targeted") end
	for _, e in ipairs(Mock.castLog) do
		if e.target == UnitName("player") then fail(scenario, "a cast named the player") end
	end
end)

-- ------------------------------------------------------------------ 6
with("passer-reach: group members, owed favours in the group and your own buff keep the bare cast", function(ns, scenario, names)
	if not found(ns, scenario, names) then return end
	local entry = offered(ns, ANNA)
	if not entry then fail(scenario, "SKIPPED -- Anna was not offered") return end
	local function macroFor(changes)
		local copy = {}
		for k, v in pairs(entry) do copy[k] = v end
		for k, v in pairs(changes) do copy[k] = v end
		ns.Prompt:InvalidateMacro()
		ns.Prompt:ApplyTarget(copy)
		return ns.Prompt:GetButton():GetAttribute("macrotext1") or ""
	end
	local cases = {
		{ "a group member", { inGroup = true, reason = "group" } },
		{ "an owed favour in the group", { inGroup = true, reason = "owed" } },
		{ "your own buff", { reason = "self", inGroup = false } },
	}
	for _, case in ipairs(cases) do
		local text = macroFor(case[2])
		if text:find("[help]", 1, true) then fail(scenario, case[1] .. " got the guarded cast: " .. flat(text)) end
		if not text:find("/cast ", 1, true) and case[2].reason ~= "self" then
			fail(scenario, case[1] .. " got no cast: " .. flat(text))
		end
	end
	local stranger = macroFor({})
	if not stranger:find("/cast [help] ", 1, true) then fail(scenario, "a stranger got no guarded cast: " .. flat(stranger)) end
end)

-- ------------------------------------------------------------------ 7
with("passer-reach: an owed favour outside the group gets the guarded cast", function(ns, scenario, names)
	plate(ns, names, "nameplate1", "Anna", "Aim")
	clearClicks(ns)
	owe(ns, ANNA)
	ns.addon:Tick()
	local entry = offered(ns, ANNA)
	if not entry or entry.inGroup then fail(scenario, "SKIPPED -- Anna was not offered as an outsider") return end
	Mock.advance(1)
	local ran = pressButton(ns)
	if not (ran and ran:find("/cast [help] ", 1, true)) then
		fail(scenario, "an owed favour outside the group got the bare cast: " .. flat(ran))
	end
	local armed = ns.Prompt.state and ns.Prompt.state.armed
	if ns.pendingClick and not ns.pendingClick.guarded then fail(scenario, "the pending press did not know it was guarded") end
	if armed and not armed.guarded then fail(scenario, "the armed record was not marked guarded") end
end)

-- ------------------------------------------------------------------ 8
-- The bar macro: a body holding the guarded cast is Manners' own.
do
	local scenario = "passer-reach: the bar macro keeps the guarded cast as Manners' own"
	local SHAPES = {
		{ BAR_LINE .. "\n/target Bob Bright\n/cast [help] Arcane Intellect", ours = true, becomes = BAR_LINE },
		{ BAR_LINE .. "\n/target Bob Bright\n/cast [help] Arcane Intellect\n/say Thanks, Bob Bright.\n/targetlasttarget",
			ours = true, becomes = BAR_LINE },
		{ BAR_LINE .. "\n/target Bob Bright\n/cast [help] [@focus] Arcane Intellect" },
		{ BAR_LINE .. "\n/target Bob Bright\n/cast [harm] Arcane Intellect" },
	}
	for i, case in ipairs(SHAPES) do
		local name = ("%s (%d)"):format(scenario, i)
		Mock.reset()
		Mock.setFlavour("camelot")
		local restore = strangers({})
		Mock.macroList[1] = { name = "Manners", icon = "INV_MISC_NOTE_03", body = case[1] }
		local ns = load(name)
		if ns then
			local ok, err = pcall(function()
				ns.addon:OnInitialize()
				ns.addon:OnEnable()
				Mock.runTimers(3)
				local now = Mock.macroList[1] and Mock.macroList[1].body
				local state = ns.BarMacroState()
				if case.ours then
					if state ~= "ours" or now ~= case.becomes then
						fail(name, ("%s is %s and holds %s, not %s"):format(flat(case[1]), state, flat(now), flat(case.becomes)))
					end
				elseif state ~= "foreign" or now ~= case[1] then
					fail(name, ("%s, the player's own, is counted %s and holds %s"):format(flat(case[1]), state, flat(now)))
				end
			end)
			if not ok then fail(name, "threw: " .. tostring(err)) end
		end
		restore()
		Mock.reset()
	end
end

-- ------------------------------------------------------------------ 9
with("passer-reach: a press the scan has just found out of reach casts nothing", function(ns, scenario, names)
	plate(ns, names, "nameplate1", "Anna", "Aim")
	clearClicks(ns)
	owe(ns, ANNA)
	ns.addon:Tick()
	if ns.Prompt:PanelName() ~= ANNA then fail(scenario, "SKIPPED -- the prompt does not name Anna") return end
	-- Out of the spell's reach as of the press's own scan, with the token still there.
	Mock.rangeByUnit = { nameplate1 = false }
	Mock.advance(1)
	local before = #Mock.castLog
	local ran = pressButton(ns)
	if ran and ran ~= "" then Mock.runMacroText(ran) end
	if ran and ran:find("/cast", 1, true) then
		fail(scenario, "a press the scan had just found out of reach still armed a cast: " .. flat(ran))
	end
	for i = before + 1, #Mock.castLog do
		if Mock.castLog[i].spell then fail(scenario, "a cast went out at somebody out of reach") end
	end
end)

-- ------------------------------------------------------------------ 10
with("passer-reach: an unanswered guarded press lets the passer-by go", function(ns, scenario, names)
	if not found(ns, scenario, names) then return end
	unplate(ns, names, "nameplate1")
	ns.addon:Tick()
	if not offered(ns, ANNA) then fail(scenario, "SKIPPED -- Anna was not offered from memory") return end
	Mock.advance(1)
	local ran = pressButton(ns)
	if not (ran and ran:find("[help]", 1, true)) then fail(scenario, "SKIPPED -- the press was not guarded: " .. flat(ran)) return end
	if not (ns.pendingClick and ns.pendingClick.guarded) then fail(scenario, "SKIPPED -- no guarded press parked") return end
	-- Nothing answered it: the window runs out, read before the next scan.
	Mock.printed = {}
	ns.ExpirePendingClick(ns.pendingClick)
	local said = table.concat(Mock.printed, "\n")
	if ns.passersBy[ANNA] then fail(scenario, "a guarded press nobody answered left the passer-by in memory") end
	if not said:find("could not be targeted", 1, true) then
		fail(scenario, "the unanswered guarded press did not say why: " .. flat(said))
	end
end)

-- ------------------------------------------------------------------ 11
do
	local scenario = "passer-reach: a client whose [help] does not read gets the bare cast"
	Mock.reset()
	Mock.setFlavour("camelot")
	local real = rawget(_G, "SecureCmdOptionParse")
	local names = {}
	local restore = strangers(names)
	-- A parser that answers the same to both: [help] is not read.
	rawset(_G, "SecureCmdOptionParse", function() return "1" end)
	local ns = load(scenario)
	if ns then
		local ok, err = pcall(function()
			fresh(ns, scenario)
			ns.db.profile.filters.proximity = "near"
			Mock.yards = { nameplate1 = 5 }
			plate(ns, names, "nameplate1", "Anna", "Aim")
			clearClicks(ns)
			owe(ns, ANNA)
			ns.addon:Tick()
			Mock.advance(1)
			local ran = pressButton(ns)
			if not (ran and ran:find("/cast ", 1, true)) then
				fail(scenario, "SKIPPED -- no cast on the press: " .. flat(ran))
			elseif ran:find("[help]", 1, true) then
				fail(scenario, "a client that does not read [help] was handed it: " .. flat(ran))
			end
			noErrors(scenario, ns)
		end)
		if not ok then fail(scenario, "threw: " .. tostring(err)) end
	end
	rawset(_G, "SecureCmdOptionParse", real)
	restore()
	Mock.reset()
end

-- ------------------------------------------------------------------ 12
with("passer-reach: a group member and an owed favour past Nearby are offered as before", function(ns, scenario, names)
	plate(ns, names, "nameplate1", "Anna", "Aim")
	clearClicks(ns)
	owe(ns, ANNA)
	Mock.yards.nameplate1 = 12
	ns.addon:Tick()
	local favour = offered(ns, ANNA)
	if not favour then fail(scenario, "an owed favour just past Nearby was not offered") return end
	if favour.reason ~= "owed" then
		fail(scenario, "the favour past Nearby was offered as " .. tostring(favour.reason))
	end
	-- A favour with the person in reach is not hurried off by the short linger.
	scan(ns, 4)
	if not offered(ns, ANNA) then fail(scenario, "an owed favour past Nearby was dropped by the short linger") end
end)
