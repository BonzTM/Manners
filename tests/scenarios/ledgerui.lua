-- The ledger window as it is drawn: where everything sits, whether it fits,
-- what an empty list shows, and what each tab lists.
--
-- The window was built without anybody seeing it, and against the mock, which
-- draws nothing, a string in the wrong place passes every other scenario.
-- These run on the recording CreateFrame in tests/frametree.lua and work the
-- layout out from the anchors, so overlap, overflow and a missing empty state
-- show up here. tools/render_ledger.py draws the same thing as pictures.
--
-- One case is not settled: a region hung by an edge and a centre on the same
-- axis (TOPLEFT and RIGHT). The client may take its height from its text or
-- from the distance between the two points, and nobody has looked; the prompt
-- and addons known to work on this client use the pairing, which points to
-- the text. The window's first layout used it for the headline and the row
-- names. The window now avoids it, and the layout here takes the other
-- reading, so a string that leaned on it would be caught under either one.

local dir, H = ...
local fail, load, drive = H.fail, H.load, H.drive

dofile(dir .. "/tests/frametree.lua")
local FT = FrameTree

-- Text widths as the client would measure them, near enough: characters, not
-- bytes -- the mock's own estimate counts bytes, which makes a Cyrillic word
-- twice as wide as it is -- at a little over half an em each, which is Friz
-- Quadrata's average.
local function plain(text)
	return tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end
local function chars(text)
	local n = 0
	for _ in plain(text):gmatch("[^\128-\191]") do n = n + 1 end
	return n
end
local function measure(fs)
	local size = fs._font and fs._font.size or 12
	return chars(fs._text) * size * 0.55
end

-- The recording CreateFrame, with that measure on every font string.
local function measured()
	local create = CreateFrame
	local function wrap(f)
		local make = f.CreateFontString
		f.CreateFontString = function(self, ...)
			local fs = make(self, ...)
			fs.GetStringWidth = measure
			fs.GetUnboundedStringWidth = measure
			-- The client's cap on wrapped lines, which the mock has no slot for.
			fs.SetMaxLines = function(self, n) self._maxLines = n return self end
			return fs
		end
		return f
	end
	CreateFrame = function(...) return wrap(create(...)) end
	wrap(UIParent)
	return function() CreateFrame = create end
end

-- Loaded in `locale` on the recording CreateFrame, driven, with an empty
-- ledger; everything put back afterwards whatever happens.
local function withWindow(scenario, locale, body)
	Mock.reset()
	Mock.locale = locale
	FT.install()
	local unmeasure = measured()
	local ns = load(scenario)
	local ok, err = true, nil
	if ns then
		ok, err = pcall(function()
			drive(scenario, ns)
			Mock.advance(60)
			wipe(ns.owed)
			ns.db.char.ledger = nil
			ns.Ledger.Load()
			body(ns)
			for _, e in ipairs(ns.errors or {}) do
				fail(scenario, "guarded: " .. tostring(e.where) .. " -> " .. tostring(e.err))
			end
		end)
	end
	unmeasure()
	FT.uninstall()
	Mock.reset()
	if not ok then fail(scenario, "threw: " .. tostring(err)) end
end

-- A day of play: every state a favour ends in, gifts to the group and to
-- strangers, a long name, a name with a realm, a favour of three buffs, and
-- more rows than the window shows.
local function busy(ns)
	local L = ns.Ledger
	L.Received({ name = "Oriel Dawnwhisper", class = "PRIEST", key = 21562 })
	Mock.advance(130)
	L.LetGo("Oriel Dawnwhisper")
	Mock.advance(3000)
	L.Received({ name = "Tamsin Reed", class = "PRIEST", key = 1126 })
	L.LetGo("Tamsin Reed", "notkept")
	for i = 1, 9 do
		L.Settled(("Walker Number%d"):format(i), nil, { inGroup = false, class = "MAGE" }, 1459)
		Mock.advance(300)
	end
	L.Received({ name = "Maximiliana Featherstonehaugh-Worthington", class = "PRIEST", key = 20217 })
	L.LetGo("Maximiliana Featherstonehaugh-Worthington", "never")
	Mock.advance(600)
	L.Received({ name = "Hild Ironbraid-Stormrage", class = "MAGE", key = 19740 })
	Mock.advance(30)
	L.Settled("Hild Ironbraid-Stormrage", { at = GetTime() - 30 }, { buffKey = "intellect" }, 1459)
	L.Settled("Gwen Hollow", nil, { inGroup = true, class = "PRIEST" }, 1459)
	L.Received({ name = "Brannoc Vale", class = "MAGE", key = 6673 }, true)
	Mock.advance(400)
	L.Received({ name = "Anna Aim", class = "PRIEST", key = 21562 })
	L.Received({ name = "Anna Aim", class = "PRIEST", key = 27841 })
	L.Received({ name = "Anna Aim", class = "PRIEST", key = 10958 })
	Mock.advance(60)
end

local function open(ns, tab)
	ns.addon:HandleSlash("ledger")
	local window = ns.Ledger.Window()
	if tab then
		for _, t in ipairs(window and window.tabs or {}) do
			if t.key == tab then t.scripts.OnClick(t) end
		end
	end
	return window
end

-- ---------------------------------------------------------------- layout
-- Where a region sits, worked out from its anchors: two edges on an axis give
-- its extent, one edge and a size the rest, and one edge and a centre make it
-- twice as long as the distance between them -- the unsettled reading (see the
-- top of this file), taken so that leaning on it shows as overlap. A font
-- string with nothing else to size it is as wide as its text and as tall as
-- its lines.

local function frac(point)
	local fx, fy = 0.5, 0.5
	if point:find("LEFT", 1, true) then fx = 0 elseif point:find("RIGHT", 1, true) then fx = 1 end
	if point:find("BOTTOM", 1, true) then fy = 0 elseif point:find("TOP", 1, true) then fy = 1 end
	return fx, fy
end

local function pointsOf(r)
	if r._allPointsTo then
		return { { "TOPLEFT", r._allPointsTo, "TOPLEFT", 0, 0 },
			{ "BOTTOMRIGHT", r._allPointsTo, "BOTTOMRIGHT", 0, 0 } }
	end
	local out = {}
	for i, p in ipairs(r.points or {}) do
		local point, a, b, c, d = p[1], p[2], p[3], p[4], p[5]
		if type(a) == "number" then
			out[i] = { point, r._parent, point, a, b or 0 }
		elseif a == nil then
			out[i] = { point, r._parent, point, 0, 0 }
		else
			out[i] = { point, a, b or point, c or 0, d or 0 }
		end
	end
	return out
end

-- Which axis, if any, a region is hung on by one edge and a centre.
local function mixedAxis(r)
	local xs, ys = {}, {}
	for _, p in ipairs(pointsOf(r)) do
		local fx, fy = frac(p[1])
		xs[fx] = true
		ys[fy] = true
	end
	if xs[0.5] and (xs[0] ~= nil) ~= (xs[1] ~= nil) then return "x" end
	if ys[0.5] and (ys[0] ~= nil) ~= (ys[1] ~= nil) then return "y" end
	return nil
end

local function newLayout()
	local rects, busyIds = {}, {}
	local rect
	local function axis(edges, size)
		local lo, hi, mid = edges[0], edges[1], edges[0.5]
		if lo and hi then return lo, hi end
		if mid and lo then return lo, lo + 2 * (mid - lo) end
		if mid and hi then return hi - 2 * (hi - mid), hi end
		if lo then return lo, lo + size end
		if hi then return hi - size, hi end
		if mid then return mid - size / 2, mid + size / 2 end
		return nil
	end
	rect = function(r)
		if r == nil then return nil end
		if r == UIParent then return { 0, 0, 1600, 1000 } end
		if rects[r] then return rects[r] end
		if busyIds[r] then return nil end
		busyIds[r] = true
		local ex, ey = {}, {}
		for _, p in ipairs(pointsOf(r)) do
			local rel = rect(p[2])
			if rel then
				local rfx, rfy = frac(p[3] or p[1])
				local fx, fy = frac(p[1])
				ex[fx] = rel[1] + (rel[3] - rel[1]) * rfx + (p[4] or 0)
				ey[fy] = rel[2] + (rel[4] - rel[2]) * rfy + (p[5] or 0)
			end
		end
		local text = r._kind == "FontString"
		local size = text and (r._font and r._font.size or 12) or 0
		local L, R = axis(ex, r._width or (text and measure(r)) or 0)
		local h = r._height
		if not h and text then
			local lines = 1
			if r._wordWrap and L then
				lines = math.max(1, math.ceil(measure(r) / math.max(1, R - L)))
				if r._maxLines and r._maxLines > 0 then lines = math.min(lines, r._maxLines) end
			end
			h = lines * size * (lines > 1 and 1.15 or 1)
		end
		local B, T = axis(ey, h or 0)
		busyIds[r] = nil
		if not (L and B) then return nil end
		rects[r] = { L, B, R, T }
		return rects[r]
	end
	return rect
end

local function overlaps(a, b)
	return a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01
end

local function inside(a, b)
	return a[1] >= b[1] - 0.01 and a[3] <= b[3] + 0.01 and a[2] >= b[2] - 0.01 and a[4] <= b[4] + 0.01
end

local function shown(r)
	return FT.visible(r)
end

-- Every region under the window, in the order they were made.
local function regionsOf(window)
	local out = {}
	local function walk(r)
		for _, c in ipairs(r._children or {}) do
			out[#out + 1] = c
			walk(c)
		end
	end
	walk(window)
	return out
end

-- A string's text for a failure line, its letters past ASCII written as byte
-- codes: the report is printed on consoles that cannot show Cyrillic, and a
-- print that throws takes the whole report with it.
local function say(fs)
	local text = plain(fs and fs._text):gsub("[\128-\255]", function(c) return "\\" .. c:byte() end)
	return '"' .. text .. '"'
end

local LOCALES = { "enUS", "deDE", "frFR" }

-- ------------------------------------------------------------------ ledgerui 1
-- Every string and plate on the window is hung by edges, never by an edge and
-- a centre on the same axis: where the client puts such a string is not
-- settled (see the top of this file), and two points on one edge put it in the
-- same place whichever way the client reads them.
for _, locale in ipairs(LOCALES) do
	local scenario = "ledgerui: the window is hung by edges, never an edge and a centre (" .. locale .. ")"
	withWindow(scenario, locale, function(ns)
		busy(ns)
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		for _, r in ipairs(regionsOf(window)) do
			local axis = mixedAxis(r)
			if axis then
				local what = r._kind == "FontString" and ("the string " .. say(r)) or ("a " .. tostring(r._kind))
				fail(scenario, ("%s is hung by an edge and a centre on the %s axis, whose size in"
					.. " the client is not settled; hang it by two points on one edge"):format(what, axis))
			end
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 2
-- The rows are laid out without overlap: each row's icon, name, time, badge
-- and detail apart from one another, the badge's word on its plate, the rows
-- apart from each other and inside the list, and the header, tiles and tabs
-- above it, in every language.
for _, locale in ipairs(LOCALES) do
	local scenario = "ledgerui: rows and header are laid out without overlap (" .. locale .. ")"
	withWindow(scenario, locale, function(ns)
		busy(ns)
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local rect = newLayout()
		local win = rect(window)
		local painted = 0
		local rowRects = {}
		for i, row in ipairs(window.rows) do
			if shown(row) then
				painted = painted + 1
				local rr = rect(row)
				rowRects[#rowRects + 1] = rr
				local parts = {
					{ "icon", rect(row.iconBack) }, { "name", rect(row.name) },
					{ "time", rect(row.when) }, { "badge", rect(row.badgePlate) },
					{ "detail", rect(row.detail) },
				}
				for a = 1, #parts do
					local pa = parts[a]
					if not pa[2] then
						fail(scenario, ("row %d's %s has no place on screen"):format(i, pa[1]))
					elseif not inside(pa[2], rr) then
						fail(scenario, ("row %d's %s reaches outside the row"):format(i, pa[1]))
					end
					for b = a + 1, #parts do
						local pb = parts[b]
						if pa[2] and pb[2] and overlaps(pa[2], pb[2]) then
							fail(scenario, ("row %d's %s and %s overlap (%s / %s)"):format(i, pa[1], pb[1],
								say(row.name), say(row.detail)))
						end
					end
				end
				local word, plate = rect(row.badge), rect(row.badgePlate)
				if word and plate and measure(row.badge) > (plate[3] - plate[1]) + 0.5 then
					fail(scenario, ("row %d's badge %s is wider than its plate"):format(i, say(row.badge)))
				end
			end
		end
		if painted ~= #window.rows then
			fail(scenario, ("SKIPPED -- a list longer than the window painted %d of %d rows"):format(
				painted, #window.rows))
		end
		for a = 1, #rowRects do
			for b = a + 1, #rowRects do
				if overlaps(rowRects[a], rowRects[b]) then
					fail(scenario, ("rows %d and %d overlap"):format(a, b))
				end
			end
		end
		-- Top to bottom: the summary, the tiles, the tabs, the list, the footer.
		local list = rect(window.rows[1])
		local last = rowRects[#rowRects]
		local above = { { "headline", window.headline },
			{ "summary line", window.subline } }
		for _, stat in ipairs(window.stats) do above[#above + 1] = { "tile", stat.plate } end
		for _, tab in ipairs(window.tabs) do above[#above + 1] = { "tab", tab } end
		for _, a in ipairs(above) do
			local r = rect(a[2])
			if not r then
				fail(scenario, "the " .. a[1] .. " has no place on screen")
			elseif list and r[2] < list[4] - 0.01 then
				fail(scenario, ("the %s reaches down into the list"):format(a[1]))
			elseif not inside(r, win) then
				fail(scenario, ("the %s reaches outside the window"):format(a[1]))
			end
		end
		local sub, tile = rect(window.subline), rect(window.stats[1].plate)
		if sub and tile and sub[2] < tile[4] + 10 - 0.01 then
			fail(scenario, ("the summary line (%s) runs into the all-time tiles"):format(say(window.subline)))
		end
		local head = rect(window.headline)
		if head and sub and overlaps(head, sub) then
			fail(scenario, "the headline and the summary line overlap")
		end
		-- The headline under the title band.
		if head and head[4] > win[4] - 30 + 0.01 then
			fail(scenario, "the headline reaches up into the title band")
		end
		for i = 1, #window.tabs - 1 do
			local a, b = rect(window.tabs[i]), rect(window.tabs[i + 1])
			if a and b and overlaps(a, b) then fail(scenario, ("tabs %d and %d overlap"):format(i, i + 1)) end
		end
		local clear, showing = rect(window.clear), rect(window.showing)
		if last and clear and last[2] < clear[4] - 0.01 then
			fail(scenario, "the last row reaches down into the footer")
		end
		if clear and showing and overlaps(clear, showing) then
			fail(scenario, "the position in the list runs into Clear")
		end
		if clear and not inside(clear, win) then fail(scenario, "Clear reaches outside the window") end
	end)
end

-- ------------------------------------------------------------------ ledgerui 3
-- Long text fits or is cut with an ellipsis, never spilling out of its box.
-- Every one-line string is bounded on both sides, so the client cuts it where
-- it has to; and the words a player needs whole -- the summary, the tabs, the
-- tile labels, Clear in both its states, the badges -- fit, in German and
-- Russian as well as English. Names and details may be cut: the tooltip tells
-- the whole of those.
for _, locale in ipairs(LOCALES) do
	local scenario = "ledgerui: long text fits or ellipsises (" .. locale .. ")"
	withWindow(scenario, locale, function(ns)
		busy(ns)
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local rect = newLayout()
		local win = rect(window)
		for _, r in ipairs(regionsOf(window)) do
			if r._kind == "FontString" and shown(r) and plain(r._text) ~= "" then
				local box = rect(r)
				if not box then
					fail(scenario, "the string " .. say(r) .. " has no place on screen")
				elseif not inside(box, win) then
					fail(scenario, "the string " .. say(r) .. " reaches outside the window")
				elseif not r._wordWrap and measure(r) > (box[3] - box[1]) + 0.5 then
					-- Cut by the client, which is fine only where the string is
					-- bounded by its anchors or a width rather than sized by its
					-- text: a string sized by its text is never cut, it spills.
					local bounded = r._width ~= nil
					local xs = {}
					for _, p in ipairs(pointsOf(r)) do xs[(frac(p[1]))] = true end
					bounded = bounded or (xs[0] and xs[1])
					if not bounded then
						fail(scenario, "the string " .. say(r) .. " is wider than its box and nothing cuts it")
					end
				end
			end
		end

		local function fits(what, fs, text)
			local box = rect(fs)
			local was = fs._text
			if text then fs._text = text end
			local need, shownAs = measure(fs), say(fs)
			fs._text = was
			if box and need > (box[3] - box[1]) + 0.5 then
				fail(scenario, ("%s %s is cut: it needs %d and has %d"):format(what, shownAs,
					need, box[3] - box[1]))
			end
		end
		fits("the headline", window.headline)
		fits("the title", window.title)
		for _, tab in ipairs(window.tabs) do fits("the tab", tab.label) end
		for _, stat in ipairs(window.stats) do fits("the tile label", stat.label) end
		fits("Clear", window.clear.label, ns.Ledger.TEXT.CLEAR)
		fits("Clear, armed,", window.clear.label, ns.Ledger.TEXT.CLEAR_ARMED)
		for _, row in ipairs(window.rows) do
			if shown(row) then fits("the badge", row.badge) end
		end
		-- The summary line wraps rather than being cut: two sentences that do
		-- not share one line in German are given a second.
		local sub = rect(window.subline)
		local lines = sub and measure(window.subline) / math.max(1, sub[3] - sub[1]) or 0
		local cap = window.subline._maxLines
		if lines > 1 and not (window.subline._wordWrap and (cap == nil or cap == 0 or cap >= math.ceil(lines))) then
			fail(scenario, ("the summary line %s is %.1f lines long and is cut to one"):format(
				say(window.subline), lines))
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 4
-- The empty list: the faded mark and a line saying how a row comes to be
-- there, in the list and clear of the tabs, with no rows, no scroll bar and no
-- "1-0 of 0"; the line under the gifts tab is the gifts' own; and while
-- nothing can arrive, the line says why, in a warmer colour than the ordinary
-- one. With rows on screen, neither the mark nor the line shows.
do
	local scenario = "ledgerui: the empty list says how rows arrive"
	withWindow(scenario, "enUS", function(ns)
		local T = ns.Ledger.TEXT
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local rect = newLayout()
		for i, row in ipairs(window.rows) do
			if shown(row) then fail(scenario, ("row %d shows on an empty ledger"):format(i)) end
		end
		if not (shown(window.empty) and shown(window.emptyIcon)) then
			fail(scenario, "an empty ledger shows no mark or no line in place of the list")
		elseif window.empty:GetText() ~= T.EMPTY_ALL then
			fail(scenario, "the empty list reads " .. say(window.empty))
		else
			local icon, line = rect(window.emptyIcon), rect(window.empty)
			local tab = rect(window.tabs[1])
			local rule = window.clear and rect(window.clear)
			if not (icon and line) then
				fail(scenario, "the empty list's mark or line has no place on screen")
			else
				if overlaps(icon, line) then fail(scenario, "the empty list's line runs over its mark") end
				if tab and icon[4] > tab[2] - 8 then fail(scenario, "the empty list's mark crowds the tabs") end
				if rule and line[2] < rule[4] then fail(scenario, "the empty list's line runs into the footer") end
			end
		end
		if shown(window.showing) then fail(scenario, "an empty list still says where in the list it is") end
		if shown(window.thumb) then fail(scenario, "an empty list has a scroll bar") end
		local ordinary = window.empty._textColor

		for _, t in ipairs(window.tabs) do if t.key == "given" then t.scripts.OnClick(t) end end
		if window.empty:GetText() ~= T.EMPTY_GIVEN then
			fail(scenario, "the empty gifts tab reads " .. say(window.empty))
		end

		ns.db.profile.enabled = false
		for _, t in ipairs(window.tabs) do if t.key == "all" then t.scripts.OnClick(t) end end
		local off = window.empty._textColor
		if window.empty:GetText() ~= T.EMPTY_OFF then
			fail(scenario, "switched off, the empty list reads " .. say(window.empty))
		elseif ordinary and off and ordinary[1] == off[1] and ordinary[2] == off[2] and ordinary[3] == off[3] then
			fail(scenario, "the line saying nothing can be recorded looks the same as the ordinary one")
		end
		ns.db.profile.enabled = true

		ns.Ledger.Received({ name = "Anna Aim", class = "PRIEST", key = 21562 })
		if shown(window.empty) or shown(window.emptyIcon) then
			fail(scenario, "with a row on screen, the empty list's mark or line still shows")
		end
		if not shown(window.rows[1]) then fail(scenario, "SKIPPED -- the new favour painted no row") end
	end)
end

-- ------------------------------------------------------------------ ledgerui 5
-- Each tab: the one chosen is the one marked, and it lists what it says, newest
-- first, each row's badge the word and the colour for its entry and its stripe
-- the same colour.
do
	local scenario = "ledgerui: each tab lists its own rows, badged"
	withWindow(scenario, "enUS", function(ns)
		busy(ns)
		local T = ns.Ledger.TEXT
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local want = { owed = T.STATE_OWED, returned = T.STATE_RETURNED, letgo = T.STATE_LETGO }
		for _, tab in ipairs(window.tabs) do
			tab.scripts.OnClick(tab)
			for _, other in ipairs(window.tabs) do
				local marked = shown(other.underline)
				if marked ~= (other == tab) then
					fail(scenario, ("with %s chosen, the %s tab is %s"):format(tab.key, other.key,
						marked and "marked too" or "not marked"))
				end
			end
			if tab.key == "achievements" then
				if not (window.modulePanel and shown(window.modulePanel)) then
					fail(scenario, "the achievements tab did not show its module panel")
				end
			else
				local list = ns.Ledger.Entries(tab.key)
				if #list == 0 then fail(scenario, "SKIPPED -- the " .. tab.key .. " tab has nothing to list") end
				for i, row in ipairs(window.rows) do
					local e = list[i]
					if e and not shown(row) then
						fail(scenario, ("the %s tab shows no row %d with %d to list"):format(tab.key, i, #list))
					elseif e then
						if row.entry ~= e then
							fail(scenario, ("the %s tab's row %d is not its %dth entry, newest first"):format(tab.key, i, i))
						end
						if tab.key == "favours" and e.kind ~= "received" then
							fail(scenario, "the favours tab lists a buff you gave")
						elseif tab.key == "given" and e.kind ~= "given" then
							fail(scenario, "the buffs-you-gave tab lists a favour")
						end
						local word = e.kind == "given" and T.STATE_GAVE or want[e.state]
						if row.badge:GetText() ~= word then
							fail(scenario, ("row %d of %s is %s and its badge reads %s"):format(i, tab.key,
								tostring(e.kind == "given" and "a gift" or e.state), say(row.badge)))
						end
						local b, s = row.badge._textColor, row.stripe._color
						if not (b and s and b[1] == s[1] and b[2] == s[2] and b[3] == s[3]) then
							fail(scenario, ("row %d of %s: the badge and the stripe are not the same colour"):format(
								i, tab.key))
						end
						if not plain(row.name:GetText()):find(e.name, 1, true) then
							fail(scenario, ("row %d of %s names %s for %s"):format(i, tab.key, say(row.name), e.name))
						end
					elseif shown(row) then
						fail(scenario, ("the %s tab shows a row %d with %d to list"):format(tab.key, i, #list))
					end
				end
			end
		end
		-- A gift to the group and one to a stranger do not share a colour.
		for _, t in ipairs(window.tabs) do if t.key == "given" then t.scripts.OnClick(t) end end
		local colours = {}
		for _, row in ipairs(window.rows) do
			if shown(row) and row.entry then
				local c = row.badge._textColor
				colours[row.entry.to] = c and table.concat({ c[1], c[2], c[3] }, ",")
			end
		end
		if not (colours.group and colours.stranger) then
			fail(scenario, "SKIPPED -- the gifts tab does not show a gift of each kind")
		elseif colours.group == colours.stranger then
			fail(scenario, "a gift to the group and one to a stranger are badged in the same colour")
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 6
-- Clear shows only while it has something to take. On an empty ledger, or one
-- holding nothing but favours still owed, which Clear keeps, its first press
-- would warn about losing entries over a list it cannot change. It comes back
-- with the first row it could take, and not already armed from before.
do
	local scenario = "ledgerui: Clear shows only when there is something to clear"
	withWindow(scenario, "enUS", function(ns)
		local T = ns.Ledger.TEXT
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		if shown(window.clear) then fail(scenario, "Clear shows on an empty ledger") end

		ns.Ledger.Received({ name = "Anna Aim", class = "PRIEST", key = 21562 })
		if shown(window.clear) then
			fail(scenario, "Clear shows with only a favour still owed, which it would keep")
		end

		ns.Ledger.Settled("Gwen Hollow", nil, { inGroup = true, class = "PRIEST" }, 1459)
		if not shown(window.clear) then
			fail(scenario, "Clear is hidden with a buff given in the list")
		end

		-- Armed, then emptied from elsewhere: it hides, and comes back unarmed.
		window.clear.scripts.OnClick(window.clear)
		if window.clear.label:GetText() ~= T.CLEAR_ARMED then
			fail(scenario, "SKIPPED -- the first press of Clear did not arm it")
		end
		ns.Ledger.Clear()
		if shown(window.clear) then fail(scenario, "Clear still shows once the list is cleared") end
		ns.Ledger.Settled("Gwen Hollow", nil, { inGroup = true, class = "PRIEST" }, 1459)
		if not shown(window.clear) then
			fail(scenario, "Clear does not come back with a new buff given")
		elseif window.clear.label:GetText() ~= T.CLEAR then
			fail(scenario, "Clear comes back still armed: " .. say(window.clear.label))
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 7
-- Rows sit on a dark fill, their state told by the thin stripe at the edge and
-- the tinted tag, never by a wash of the state's colour over the whole row. In
-- the game every row was a bright pastel (mint for Returned, sky blue for your
-- group, lavender for a stranger) and the class-coloured names and the grey
-- detail could hardly be read on it: the new-entry flash rested at SetAlpha(0)
-- under a colour set at full alpha, and the client drew the colour's alpha. So
-- a fill is judged here by the alpha of its colour, whatever SetAlpha said,
-- and the flash by whether it is shown at all. A let-go row is dimmed no
-- further than its grey detail still reads.
local WHITE = "Interface\\Buttons\\WHITE8X8"
do
	local scenario = "ledgerui: rows sit dark, their state on the edge and the tag"
	withWindow(scenario, "enUS", function(ns)
		busy(ns)
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local seen = {}
		for _, tab in ipairs(window.tabs) do
			tab.scripts.OnClick(tab)
			local rect = newLayout()
			for i, row in ipairs(window.rows) do
				local e = row.entry
				if shown(row) and e then
					local state = e.kind == "given" and ("gift to " .. tostring(e.to)) or tostring(e.state)
					seen[state] = true
					local where = ("row %d of %s (%s)"):format(i, tab.key, state)
					if shown(row.flash) then fail(scenario, where .. " rests under its new-entry flash") end
					local box = rect(row)
					for _, r in ipairs(regionsOf(row)) do
						if r._kind == "Texture" and r._file == WHITE and r._layer ~= "HIGHLIGHT" and shown(r) then
							local own = rect(r)
							local alpha = r._color and r._color[4] or 1
							if box and own and own[3] - own[1] > (box[3] - box[1]) / 2 and alpha > 0.25 then
								fail(scenario, ("%s is filled with a colour at alpha %.2f"):format(where, alpha))
							end
						end
					end
					local ink, dim = row.detail._textColor, row:GetAlpha()
					if ink and math.min(ink[1], ink[2], ink[3]) * dim < 0.5 then
						fail(scenario, ("%s: its detail is too dark to read (%.2f)"):format(where,
							math.min(ink[1], ink[2], ink[3]) * dim))
					end
				end
			end
		end
		for _, state in ipairs({ "owed", "returned", "letgo", "gift to group", "gift to stranger" }) do
			if not seen[state] then fail(scenario, "SKIPPED -- no " .. state .. " row was shown") end
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 8
-- The flash is for the entry that just arrived: shown while it plays, hidden
-- once it has, and not brought back by a repaint.
do
	local scenario = "ledgerui: a new entry flashes once, then its row rests dark"
	withWindow(scenario, "enUS", function(ns)
		busy(ns)
		local window = open(ns, "all")
		if not (window and window:IsShown()) then
			fail(scenario, "SKIPPED -- /manners ledger did not open the window")
			return
		end
		local row = window.rows[1]
		if shown(row.flash) then fail(scenario, "the top row is under its flash before anything new arrived") end
		ns.Ledger.Received({ name = "Corwin Ash", class = "MAGE", key = 1459 })
		if not (row.entry and row.entry.name == "Corwin Ash") then
			fail(scenario, "SKIPPED -- the new favour is not on the top row")
			return
		end
		if not (shown(row.flash) and row.flashAnim:IsPlaying()) then
			fail(scenario, "a new entry at the top does not flash")
		end
		Mock.advance(2)
		FT.settle()
		if row.flashAnim:IsPlaying() then
			fail(scenario, "SKIPPED -- the flash is still playing two seconds on")
		elseif shown(row.flash) then
			fail(scenario, "the flash stays on its row once it has played")
		end
		ns.Ledger.Scroll(1)
		ns.Ledger.Scroll(-1)
		for i, r in ipairs(window.rows) do
			if shown(r.flash) then fail(scenario, ("row %d is under its flash after a scroll"):format(i)) end
		end
	end)
end

-- ------------------------------------------------------------------ ledgerui 9
-- The scroll bar. The thumb takes the mouse: held and dragged it moves the list
-- by the share of its length the thumb moves of its travel, a press on the track
-- beside it jumps there, two buttons go to the top and the bottom, and the bar
-- sits over the track so the press never starts the window's own drag. The mock
-- has no cursor geometry: the scenario says where the bar is (its top) and
-- where the cursor is (GetCursorPosition), as tests/scenarios/scrollbar.lua
-- does for the options window.
local BAR_TOP = 600

local function longList(ns, n)
	for i = 1, n do
		ns.Ledger.Settled(("Walker Number%d"):format(i), nil, { inGroup = false, class = "MAGE" }, 1459)
		Mock.advance(1)
	end
end

-- Where in the list the window's first row is, or nil.
local function firstShown(ns, window, filter)
	local list = ns.Ledger.Entries(filter or "all")
	for i, e in ipairs(list) do
		if window.rows[1].entry == e then return i, #list end
	end
	return nil, #list
end

-- The ledger open on a long list, the cursor stubbed and the left button held.
local function withBar(scenario, body)
	withWindow(scenario, "enUS", function(ns)
		longList(ns, 300)
		local window = open(ns, "all")
		if not (window and window:IsShown() and window.bar) then
			fail(scenario, "SKIPPED -- the window or its scroll bar did not open")
			return
		end
		local was = rawget(_G, "GetCursorPosition")
		local cur = { y = 0 }
		rawset(_G, "GetCursorPosition", function() return 100, cur.y end)
		window.bar._top = BAR_TOP
		Mock.buttonsDown.LeftButton = true
		local ok, err = pcall(body, ns, window, cur)
		rawset(_G, "GetCursorPosition", was)
		Mock.buttonsDown.LeftButton = nil
		if not ok then error(err, 0) end
	end)
end

-- How far the thumb travels, and where its middle is, for a press on it.
local function travelOf(window)
	return 236 - window.thumb:GetHeight()
end

do
	local scenario = "ledgerui: dragging the thumb to the middle shows the middle of the list"
	withBar(scenario, function(ns, window, cur)
		local bar = window.bar
		local first, total = firstShown(ns, window)
		if first ~= 1 then fail(scenario, "the list does not open at its top") return end
		local range = total - 7
		cur.y = BAR_TOP - window.thumb:GetHeight() / 2
		Mock.mouseDown(bar)
		if not bar.scripts.OnUpdate then fail(scenario, "nothing follows the cursor while the button is held") return end
		cur.y = cur.y - travelOf(window) / 2
		bar.scripts.OnUpdate(bar, 0.016)
		local at = firstShown(ns, window)
		if not at or math.abs((at - 1) - range / 2) > 3 then
			fail(scenario, ("the thumb dragged half way shows the list from entry %s of %d, not about %d"):format(
				tostring(at), total, math.floor(range / 2) + 1))
		end
		-- And on to the bottom, then back up past the top: held within the list.
		cur.y = cur.y - travelOf(window)
		bar.scripts.OnUpdate(bar, 0.016)
		if firstShown(ns, window) ~= total - 6 then fail(scenario, "dragged past the bottom, the list does not rest on its last rows") end
		cur.y = BAR_TOP + 500
		bar.scripts.OnUpdate(bar, 0.016)
		if firstShown(ns, window) ~= 1 then fail(scenario, "dragged above the top, the list does not rest on its first row") end
		-- Letting go ends it: the cursor moving on moves nothing.
		Mock.mouseUp(bar)
		cur.y = BAR_TOP - 150
		if bar.scripts.OnUpdate then bar.scripts.OnUpdate(bar, 0.016) end
		if firstShown(ns, window) ~= 1 then fail(scenario, "the list follows the cursor after the button went up") end
	end)
end

do
	local scenario = "ledgerui: a click on the track jumps the list there"
	withBar(scenario, function(ns, window, cur)
		local bar = window.bar
		local _, total = firstShown(ns, window)
		cur.y = BAR_TOP - 190
		Mock.mouseDown(bar)
		Mock.mouseUp(bar)
		local low = firstShown(ns, window)
		if not (low and low > total / 2) then
			fail(scenario, ("a click low on the track below the thumb shows entry %s of %d"):format(tostring(low), total))
		end
		cur.y = BAR_TOP - 5
		Mock.mouseDown(bar)
		Mock.mouseUp(bar)
		local high = firstShown(ns, window)
		if not (high and high < total / 4) then
			fail(scenario, ("a click at the top of the track, above the thumb, shows entry %s of %d"):format(tostring(high), total))
		end
		-- On the thumb itself, a press and a release leave the list where it is.
		local at = firstShown(ns, window)
		cur.y = BAR_TOP - travelOf(window) * (at - 1) / (total - 7) - window.thumb:GetHeight() / 2
		Mock.mouseDown(bar)
		Mock.mouseUp(bar)
		if firstShown(ns, window) ~= at then fail(scenario, "a click on the thumb moved the list") end
	end)
end

do
	local scenario = "ledgerui: the top and bottom buttons go to either end"
	withBar(scenario, function(ns, window)
		local top, bottom = window.top, window.bottom
		if not (top and bottom and shown(top) and shown(bottom)) then
			fail(scenario, "a list longer than the window has no top and bottom buttons")
			return
		end
		if not (top.tip and bottom.tip and top.tip ~= bottom.tip) then
			fail(scenario, "the top and bottom buttons have no tooltip, or the same one")
		end
		bottom.scripts.OnClick(bottom)
		local at, total = firstShown(ns, window)
		if at ~= total - 6 then fail(scenario, ("the bottom button shows the list from entry %s of %d"):format(tostring(at), total)) end
		if not (window.rows[7].entry and window.rows[7].entry == ns.Ledger.Entries("all")[total]) then
			fail(scenario, "the bottom button does not end on the last entry")
		end
		top.scripts.OnClick(top)
		if firstShown(ns, window) ~= 1 then fail(scenario, "the top button does not show the first entry") end
		-- A short list scrolls nowhere, and shows neither button nor bar.
		ns.Ledger.Clear()
		if shown(top) or shown(bottom) or shown(window.bar) then
			fail(scenario, "an empty list still shows the scroll buttons or the bar")
		end
	end)
end

do
	local scenario = "ledgerui: the bar takes the mouse, so the window does not move under it"
	withBar(scenario, function(ns, window, cur)
		local bar, thumb = window.bar, window.thumb
		if not (bar:IsMouseEnabled() and bar:GetParent() == window) then
			fail(scenario, "the scroll bar does not take the mouse, so a press on it moves the window")
		end
		local b, t = bar.points and bar.points[1], thumb.points and thumb.points[1]
		local tr = window.track.points and window.track.points[1]
		-- Over the track, wider than it, the whole of its height.
		if not (b and tr and b[4] >= tr[4] and b[4] - bar:GetWidth() <= tr[4] - window.track:GetWidth()) then
			fail(scenario, "the bar does not cover the track's width")
		end
		if bar:GetHeight() ~= window.track:GetHeight() then fail(scenario, "the bar is not as tall as the track") end
		-- Dragged all the way, the window has not been given a new place.
		local point, _, relPoint, x, y = window:GetPoint()
		cur.y = BAR_TOP - 8
		Mock.mouseDown(bar)
		cur.y = cur.y - 100
		bar.scripts.OnUpdate(bar, 0.016)
		Mock.mouseUp(bar)
		local point2, _, relPoint2, x2, y2 = window:GetPoint()
		if point ~= point2 or relPoint ~= relPoint2 or x ~= x2 or y ~= y2 then
			fail(scenario, "dragging the scroll bar moved the window")
		end
		if window._moving then fail(scenario, "dragging the scroll bar started the window's move") end
		if not t then fail(scenario, "SKIPPED -- the thumb has no place") end
	end)
end
