-- The Look and Combat pages are a few short tabs with no "All" (Layout.lua and
-- Modules/Combat/Options.lua set `noAll = true`; WindowChrome.lua's
-- UI.PaintSubBar leaves the All chip out; WindowPage.lua's UI.SubInView lands
-- on the first tab), and every toggle in the window is a small switch
-- (Widgets.lua, W.CheckBox and W.CheckLook).
--
-- Every scenario name starts with "options-tabs:" so the mutations in
-- tests/mutations/options-tabs.py can name the one that has to catch them.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

-- The Combat page needs a character with an action learned, as
-- menupass-fight.lua sets it up; the spell is Will of the Forsaken.
local WOTF = 7744

local function with(scenario, body)
	Mock.reset()
	Mock.class = "PRIEST"
	Mock.playerRace = "Scourge"
	local ns = load(scenario)
	if not ns then return end
	local ok, err = pcall(function()
		Mock.knownSpells = { [WOTF] = true }
		drive(scenario, ns)
		ns.Guard("probe", ns.ProbeCapabilities)
		ns.Prompt:ExitTest()
		-- Every tab forgotten: the session starts as it would for a new player.
		for id in pairs(ns.WindowUI.subOf) do ns.WindowUI.subOf[id] = nil end
		body(ns, ns.WindowUI)
		ns.Prompt:ExitTest()
		for _, e in ipairs(ns.errors or {}) do
			fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
		end
	end)
	Mock.inCombat = false
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- The chips of the bar, in order: { key, label }.
local function chips(UI)
	local out = {}
	if not UI.subbar.frame:IsShown() then return out end
	for _, b in ipairs(UI.subbar.chips) do
		if b:IsShown() then out[#out + 1] = { key = b.key, label = b.label:GetText() } end
	end
	return out
end

local function keyOfView(UI, id)
	local sub = UI.SubInView(id)
	return sub and sub.key
end

local PAGES = { appearance = "appearance.themes", combat = "combat.start" }

-- ------------------------------------------------------------------ no All
do
	local scenario = "options-tabs: a noAll page shows no All chip and opens on its first tab"
	with(scenario, function(ns, UI)
		for id, first in pairs(PAGES) do
			local page = ns.WindowLayout.pages[id]
			if not (page and page.noAll == true) then
				fail(scenario, id .. " is not marked noAll")
			else
				ns.OpenOptions(id)
				if UI.page ~= id then
					fail(scenario, "SKIPPED -- " .. id .. " is not in the sidebar")
				else
					local got = chips(UI)
					if #got < 2 then fail(scenario, id .. " has " .. #got .. " tabs, not a few") end
					for _, c in ipairs(got) do
						if c.key == nil then fail(scenario, id .. "'s bar has an All chip") end
						if c.label == ns.L["All"] then fail(scenario, id .. "'s bar has a chip reading All") end
					end
					if keyOfView(UI, id) ~= first then
						fail(scenario, ("%s opens on %s, not its first tab %s"):format(id, tostring(keyOfView(UI, id)), first))
					end
					if #got > 7 then fail(scenario, id .. " has more than seven tabs") end
					-- A tab chosen, then "nothing" chosen (what All used to be): the first tab again.
					UI.ShowSub(id, got[#got].key)
					if keyOfView(UI, id) ~= got[#got].key then fail(scenario, id .. "'s last tab did not open") end
					UI.ShowSub(id, nil)
					if keyOfView(UI, id) ~= first then
						fail(scenario, ("ShowSub(%s, nil) lands on %s, not %s"):format(id, tostring(keyOfView(UI, id)), first))
					end
					-- A stale choice is the first tab too.
					UI.subOf[id] = "nowhere.at.all"
					UI.Refresh()
					if keyOfView(UI, id) ~= first then
						fail(scenario, id .. " with a stale tab does not fall back to its first tab")
					end
				end
			end
		end
	end)
end

-- ------------------------------------------------------------------ one tab each
do
	local scenario = "options-tabs: every Look and Combat setting is on exactly one tab, or on the move bar"
	with(scenario, function(ns, UI)
		for id in pairs(PAGES) do
			ns.OpenOptions(id)
			local page = ns.WindowLayout.pages[id]
			-- Every section named by exactly one tab, and every section named.
			local named = {}
			for _, def in ipairs(page.subpages or {}) do
				for _, key in ipairs(def) do named[key] = (named[key] or 0) + 1 end
			end
			for _, sec in ipairs(page.sections) do
				if (named[sec.key] or 0) ~= 1 then
					fail(scenario, ("%s's section %s is on %d tabs"):format(id, sec.key, named[sec.key] or 0))
				end
			end
			-- Each row drawn on its own tab and on no other.
			local list = H.pagePaths(ns, id) or {}
			local subs = UI.SubsShown(id)
			local seen, onTab = 0, {}
			for _, sub in ipairs(subs) do
				UI.ShowSub(id, sub.key)
				for _, path in ipairs(list) do
					if UI.RowShown(path) then
						onTab[path] = (onTab[path] or 0) + 1
						seen = seen + 1
					end
				end
			end
			for path, n in pairs(onTab) do
				if n ~= 1 then fail(scenario, ("%s is drawn on %d tabs of %s"):format(path, n, id)) end
			end
			if seen < 8 then fail(scenario, id .. " draws only " .. seen .. " rows across its tabs") end
		end
		-- The four controls the move bar holds (Reset all, Grid, Snap, the hint)
		-- are on no page.
		for _, path in ipairs({ "appearance.combatActionReset", "appearance.combatActionMoveGrid",
			"appearance.combatActionMoveSnap", "appearance.combatActionPlaceHint" }) do
			if H.placedOn(ns, path) then fail(scenario, path .. " is still drawn on a page") end
			if not ns.WindowLayout.unplaced[path] then fail(scenario, path .. " is not listed as unplaced") end
		end
		if not H.placedOn(ns, "appearance.combatActionMove") then fail(scenario, "the Combat page has lost Move") end
	end)
end

-- ------------------------------------------------------------------ search
do
	local scenario = "options-tabs: search opens the tab that holds a control"
	with(scenario, function(ns, UI)
		for _, case in ipairs({ { "appearance.fontSize", "appearance.text" }, { "appearance.showQueue", "appearance.attention" },
			{ "appearance.scale", "appearance.where" }, { "appearance.style", "appearance.themes" },
			{ "appearance.combatActionSize", "combat.look" } }) do
			local path, want = case[1], case[2]
			ns.OpenOptions("who")
			local w = UI.Where(path)
			local entry = UI.Reveal(path)
			if not (w and entry) then
				fail(scenario, "SKIPPED -- " .. path .. " is not found")
			else
				local sub = UI.SubInView(w.page)
				if not (sub and sub.key == want) then
					fail(scenario, ("%s opened %s, not %s"):format(path, tostring(sub and sub.key), want))
				end
				if not UI.RowShown(path) then fail(scenario, path .. " is not drawn after the search opened it") end
			end
		end
	end)
end

-- ------------------------------------------------------------------ the switch
do
	local scenario = "options-tabs: a toggle draws as a switch whose knob side follows its value"
	with(scenario, function(ns, UI)
		ns.OpenOptions("skip")
		UI.Reveal("who.skipPvP")
		local row = UI.RowFor("who.skipPvP")
		if not (row and row.box and UI.RowShown("who.skipPvP")) then
			fail(scenario, "SKIPPED -- no Skip players flagged for PvP row")
			return
		end
		local box = row.box
		if not (box.knob and box.track and box.capL and box.capR) then
			fail(scenario, "the toggle is not drawn as a switch (no knob or track)")
			return
		end
		local profile = ns.db.profile.filters
		local function side()
			local p = box.knob.points and box.knob.points[1]
			return p and p[1]
		end
		for _, want in ipairs({ false, true, false }) do
			if (profile.skipPvP == true) ~= want then row.hit:Click() end
			local on = profile.skipPvP == true
			if on ~= want then fail(scenario, "the click did not set the switch") end
			local expect = on and "TOPRIGHT" or "TOPLEFT"
			if side() ~= expect then
				fail(scenario, ("with the setting %s the knob sits at %s, not %s"):format(tostring(on), tostring(side()), expect))
			end
			local colour = box.track._color or {}
			local gold = ns.WindowWidgets.Theme.gold
			local isGold = math.abs((colour[1] or 0) - gold[1]) < 0.01 and math.abs((colour[2] or 0) - gold[2]) < 0.01
			if isGold ~= on then fail(scenario, "the track is " .. (isGold and "gold" or "dark") .. " with the setting " .. tostring(on)) end
		end
		-- The label stays to the right, where the off-notes line up with it.
		if row.textX ~= 25 or box:GetWidth() >= row.textX or box:GetHeight() ~= 18 then
			fail(scenario, ("the switch is %sx%s with the words at %s"):format(tostring(box:GetWidth()), tostring(box:GetHeight()), tostring(row.textX)))
		end
	end)
end
