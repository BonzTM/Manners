-- The small box of buffs given (LedgerBox.lua, GitHub issue 87): off by
-- default, and when switched on it shows today's and the lifetime count from
-- the ledger, and follows the ledger as it changes.
--
-- Every scenario name starts with "given-box:" so the mutations in
-- tests/mutations/given-box.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

local function fresh(ns)
	ns.db.char.ledger = nil
	ns.Ledger.Load()
	return ns.db.char.ledger
end

do
	local scenario = "given-box: off by default, nothing on screen"
	Mock.reset()
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		if ns.db.profile.givenBox ~= false then fail(scenario, "the box is not off by default") end
		fresh(ns)
		local box = ns.LedgerBox.Frame()
		if box and box:IsShown() then fail(scenario, "the box shows while it is switched off") end
	end
	Mock.reset()
end

do
	local scenario = "given-box: switched on, it counts today's and every buff given"
	Mock.reset()
	local ns = load(scenario)
	if ns then
		drive(scenario, ns)
		local s = fresh(ns)
		s.totals.returned, s.totals.group, s.totals.strangers = 5, 7, 3
		local today = ns.Ledger.Summary()
		local base = (today.returned or 0) + (today.given or 0)
		ns.LedgerBox.Set(true)
		local box = ns.LedgerBox.Frame()
		if not (box and box:IsShown()) then
			fail(scenario, "the box is not shown once switched on")
		else
			local text = box.text:GetText() or ""
			if not text:find("15 in all", 1, true) then fail(scenario, "the lifetime count is wrong: " .. text) end
			if not text:find(base .. " today", 1, true) then fail(scenario, "today's count is wrong: " .. text) end
			-- The ledger's own change repaints it.
			s.totals.strangers = 4
			ns.Ledger.Load()
			text = box.text:GetText() or ""
			if not text:find("16 in all", 1, true) then fail(scenario, "a new count did not reach the box: " .. text) end
		end
		ns.LedgerBox.Set(false)
		if box and box:IsShown() then fail(scenario, "the box stays after it is switched off") end
	end
	Mock.reset()
end
