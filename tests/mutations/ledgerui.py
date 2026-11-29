# The ledger window's layout, each load-bearing part put back wrong and
# required to be caught by the scenario in tests/scenarios/ledgerui.lua written
# for it.
#
# Run by selftest.py with mutate() in scope.

S = "runscenarios.py"

# Hung by an edge and a centre, as the first window was: where the client puts
# such a string is not settled, so the window avoids the pairing on purpose,
# and a string that leans on it must be caught whichever reading the client
# turns out to use.
mutate("Ledger.lua",
       "\trow.name:SetPoint(\"TOPRIGHT\", row.when, \"TOPLEFT\", -8, 1)\n",
       "\trow.name:SetPoint(\"RIGHT\", row, \"RIGHT\", -70, 0)\n",
       "ledgerui: a row's name hung by an edge and a centre",
       expect="ledgerui: the window is hung by edges", script=S)
mutate("Ledger.lua",
       "\trow.detail:SetPoint(\"BOTTOMRIGHT\", row, \"BOTTOMRIGHT\", -8, 4)\n",
       "\trow.detail:SetPoint(\"RIGHT\", row, \"RIGHT\", -8, 0)\n",
       "ledgerui: a row's detail climbs over its name",
       expect="ledgerui: rows and header are laid out without overlap", script=S)
mutate("Ledger.lua",
       "\twindow.headline:SetPoint(\"TOPRIGHT\", window, \"TOPRIGHT\", -PAD, HEADLINE_TOP)\n",
       "\twindow.headline:SetPoint(\"RIGHT\", window, \"RIGHT\", -PAD, 0)\n",
       "ledgerui: the headline drawn in the list",
       expect="ledgerui: rows and header are laid out without overlap", script=S)

# The badge's plate is sized to its word.
mutate("Ledger.lua",
       "\tlocal plate = math.min(BADGE_MAX, math.ceil(TextWidth(row.badge)) + 10)\n",
       "\tlocal plate = 40\n",
       "ledgerui: badge plate narrower than its word",
       expect="ledgerui: rows and header are laid out without overlap", script=S)

# Labels sized to their text in every language, and the summary given a
# second line rather than cut.
mutate("Ledger.lua",
       "\t\twidths[i] = FitWidth(tab.label, { def.label }, 70, 160)\n",
       "\t\twidths[i] = 70\n",
       "ledgerui: tabs too narrow for German",
       expect="ledgerui: long text fits or ellipsises", script=S)
# Four tabs: the room comes out of what a short word's tab has to spare, not
# out of the long word's own box (French's "Buffs you gave").
mutate("Ledger.lua",
       "\tif over > 0 and slack >= over then\n",
       "\tif false then\n",
       "ledgerui: four tabs narrowed alike, the long word cut",
       expect="ledgerui: long text fits or ellipsises (frFR)", script=S)
mutate("Ledger.lua",
       "\tclear:SetWidth(FitWidth(clear.label, { TEXT.CLEAR, TEXT.CLEAR_ARMED }, 90, 180))\n",
       "",
       "ledgerui: Clear too narrow for its second label",
       expect="ledgerui: long text fits or ellipsises", script=S)
mutate("Ledger.lua",
       "\tWrap(window.subline, 2)\n",
       "",
       "ledgerui: summary line cut to one line",
       expect="ledgerui: long text fits or ellipsises", script=S)

# The empty list's mark goes with the rows, and the line saying nothing can
# be recorded stands apart from the ordinary one.
mutate("Ledger.lua",
       "\twindow.emptyIcon:SetShown(#list == 0)\n",
       "",
       "ledgerui: empty mark shown over the rows",
       expect="ledgerui: the empty list says how rows arrive", script=S)
mutate("Ledger.lua",
       "\tlocal c = ordinary and INK_SOFT or COLOUR.owed\n",
       "\tlocal c = INK_SOFT\n",
       "ledgerui: 'switched off' reads like 'nothing yet'",
       expect="ledgerui: the empty list says how rows arrive", script=S)

# The chosen tab is the one marked, and a badge wears its row's colour.
mutate("Ledger.lua",
       "\t\ttab.underline:SetShown(tab.selected)\n",
       "",
       "ledgerui: every tab marked as chosen",
       expect="ledgerui: each tab lists its own rows", script=S)
mutate("Ledger.lua",
       "\trow.badge:SetTextColor(colour[1], colour[2], colour[3])\n",
       "",
       "ledgerui: badge not in its row's colour",
       expect="ledgerui: each tab lists its own rows", script=S)
mutate("Ledger.lua",
       "\tstranger = { 0.64, 0.68, 0.82 },\n",
       "\tstranger = { 0.34, 0.60, 0.96 },\n",
       "ledgerui: strangers badged as the group",
       expect="ledgerui: each tab lists its own rows", script=S)

# Clear only while it has something to take, and never back already armed.
mutate("Ledger.lua",
       "\twindow.clear:SetShown(clearable)\n",
       "",
       "ledgerui: Clear shown over an empty list",
       expect="ledgerui: Clear shows only when there is something to clear", script=S)
mutate("Ledger.lua",
       "\tif not clearable and clearArmedUntil then DisarmClear() end\n",
       "",
       "ledgerui: Clear comes back armed",
       expect="ledgerui: Clear shows only when there is something to clear", script=S)
mutate("Ledger.lua",
       "\t\tif not (e.kind == \"received\" and e.state == \"owed\") then return true end\n",
       "\t\treturn true\n",
       "ledgerui: Clear offered over favours it would keep",
       expect="ledgerui: Clear shows only when there is something to clear", script=S)

# Rows sit dark, their state on the stripe and the tag. The new-entry flash
# kept out of sight by SetAlpha(0) alone, as it was: the colour Paint gives it
# at full alpha is what the game drew, a bright wash over every row.
ROWS_DARK = "ledgerui: rows sit dark, their state on the edge and the tag"
FLASH_ONCE = "ledgerui: a new entry flashes once, then its row rests dark"
mutate("Ledger.lua",
       "\tflash:Hide()\n\trow.flashAnim = flash:CreateAnimationGroup()\n",
       "\tflash:SetAlpha(0)\n\trow.flashAnim = flash:CreateAnimationGroup()\n",
       "ledgerui: the new-entry flash rests on its alpha alone",
       expect=ROWS_DARK, script=S)
mutate("Ledger.lua",
       "\trow.detail:SetText(detail)\n",
       "\trow.detail:SetText(detail)\n\trow.back:SetVertexColor(colour[1], colour[2], colour[3], 0.85)\n",
       "ledgerui: rows washed in their state's colour",
       expect=ROWS_DARK, script=S)
mutate("Ledger.lua",
       "local LETGO_ALPHA = 0.75\n",
       "local LETGO_ALPHA = 0.62\n",
       "ledgerui: a let-go row dimmed past reading",
       expect=ROWS_DARK, script=S)
mutate("Ledger.lua",
       "\trow.flashAnim:SetScript(\"OnFinished\", Rest)\n",
       "",
       "ledgerui: the flash stays once it has played",
       expect=FLASH_ONCE, script=S)
mutate("Ledger.lua",
       "\t\trows[1].flash:Show()\n",
       "",
       "ledgerui: a new entry never flashes",
       expect=FLASH_ONCE, script=S)

# The scroll bar: the thumb takes the mouse and moves the list in proportion,
# a press on the track jumps there, the two buttons go to the ends, and the bar
# over the track takes the mouse so the window's own drag never starts from it.
BAR_DRAG = "ledgerui: dragging the thumb to the middle shows the middle of the list"
BAR_TRACK = "ledgerui: a click on the track jumps the list there"
BAR_ENDS = "ledgerui: the top and bottom buttons go to either end"
BAR_MOUSE = "ledgerui: the bar takes the mouse, so the window does not move under it"
mutate("Ledger.lua",
       "\tbar:EnableMouse(true)\n",
       "",
       "ledgerui: the scroll bar lets the press through to the window's drag",
       expect=BAR_MOUSE, script=S)
mutate("Ledger.lua",
       "\tlocal moved = grab.cy - CursorY(bar)\n",
       "\tlocal moved = CursorY(bar) - grab.cy\n",
       "ledgerui: dragging the thumb down scrolls the list up",
       expect=BAR_DRAG, script=S)
mutate("Ledger.lua",
       "\tLedger.ScrollTo(math.floor(grab.from + moved * grab.range / grab.travel + 0.5))\n",
       "\tLedger.ScrollTo(math.floor(grab.from + moved + 0.5))\n",
       "ledgerui: a drag moves the list a row a pixel, not by the thumb's share",
       expect=BAR_DRAG, script=S)
mutate("Ledger.lua",
       "\tif cy > thumbTop or cy < thumbTop - thumbHeight then\n",
       "\tif false then\n",
       "ledgerui: a press on the track does nothing",
       expect=BAR_TRACK, script=S)
mutate("Ledger.lua",
       "local function BottomClicked() Ledger.ScrollTo(BarRange()) end\n",
       "local function BottomClicked() Ledger.ScrollTo(0) end\n",
       "ledgerui: the bottom button goes nowhere",
       expect=BAR_ENDS, script=S)
mutate("Ledger.lua",
       "local function TopClicked() Ledger.ScrollTo(0) end\n",
       "local function TopClicked() Ledger.ScrollTo(1) end\n",
       "ledgerui: the top button stops a row short",
       expect=BAR_ENDS, script=S)
mutate("Ledger.lua",
       "\twindow.bar:SetShown(scrolls)\n",
       "",
       "ledgerui: the bar stays over a list too short to scroll",
       expect=BAR_ENDS, script=S)
