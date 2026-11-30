# Mutations for moving the combat cards (Modules/Combat/Placement.lua): the
# snap and its guide lines, the grid, nudges and their keys, a typed place, the
# move's end on Escape and at a fight's start, places saved before, a scaled
# buff prompt. Each names the scenario in tests/scenarios/combat-placement.lua
# that has to catch it.

S = "runscenarios.py"
N = "combat-placement: "
SNAP = N + "snapping lines a card up with the others, the buff prompt, the middle and the grid"
DRAG = N + "a dragged card snaps beside another with guide lines and is kept there"
NUDGE = N + "the arrow keys nudge the picked card, Shift ten, never onto another and never in a fight"
TYPED = N + "a typed place lands there, or just clear of the buff prompt, and a card goes back in the row"
END = N + "Escape or a fight's start ends the move, lets the keys go and keeps every place"
OLD = N + "places saved before are read as they were, and a scaled buff prompt places true"
TOOLS = N + "the grid and snap switches are in the options and on the bar"
TIMER = N + "a look shown goes by itself, the move stays until Done"

mutate("Prompt/Move.lua",
       "\t\tif d <= SNAP and (not bestD or d < bestD) then best, bestD, line = t - o, d, shown end\n",
       "\t\tif d <= SNAP and not bestD then best, bestD, line = t - o, d, shown end\n",
       "combat-placement: the first line in reach wins over a nearer one",
       expect=SNAP, script=S)
mutate("Prompt/Move.lua",
       "\t\tTry(-half, c + h + GAP, c + h + GAP)\n",
       "",
       "combat-placement: no snap a gap beside another card",
       expect=SNAP, script=S)
mutate("Prompt/Move.lua",
       "\t\tTry(0, centre, centre)\n",
       "",
       "combat-placement: no snap to the middle of the screen",
       expect=SNAP, script=S)
mutate("Prompt/Move.lua",
       "\tif gridOn and centre then\n",
       "\tif centre then\n",
       "combat-placement: the grid snaps while it is off",
       expect=SNAP, script=S)
mutate("Prompt/Move.lua",
       "\tif best then return best, nil end\n",
       "\tif best then return v, nil end\n",
       "combat-placement: the grid snaps nothing",
       expect=SNAP, script=S)
mutate("Prompt/Move.lua",
       "\tGuides(gx, gy, d.px, d.py)\n",
       "\tGuides(nil, nil, d.px, d.py)\n",
       "combat-placement: no guide line while dragging",
       expect=DRAG, script=S)
mutate("Prompt/Move.lua",
       "\tif Mover.SnapOn() and not (IsAltKeyDown and IsAltKeyDown()) then\n",
       "\tif Mover.SnapOn() then\n",
       "combat-placement: Alt does not drag freely",
       expect=DRAG, script=S)
mutate("Prompt/Move.lua",
       "function Mover.SnapOn() return Saved().moveSnap ~= false end\n",
       "function Mover.SnapOn() return true end\n",
       "combat-placement: Snap off still snaps",
       expect=DRAG, script=S)
mutate("Prompt/Move.lua",
       "\tlocal _, onto = d.spec.save(d.x, d.y)\n",
       "\tlocal _, onto = d.spec.save(d.x + 1, d.y)\n",
       "combat-placement: the drop is kept off where it snapped",
       expect=DRAG, script=S)
mutate("Prompt/Move.lua",
       "\tif onto ~= nil then\n\t\tFlash(frame)\n",
       "\tif false then\n\t\tFlash(frame)\n",
       "combat-placement: a nudge puts a card onto another",
       expect=NUDGE, script=S)
mutate("Prompt/Move.lua",
       "\t\tlocal step = (IsShiftKeyDown and IsShiftKeyDown()) and BIG or STEP\n",
       "\t\tlocal step = STEP\n",
       "combat-placement: Shift does not nudge ten",
       expect=NUDGE, script=S)
mutate("Prompt/Move.lua",
       "\tself:SetPropagateKeyboardInput(true)\nend\nMover.KeyDown = KeyDown\n",
       "\tself:SetPropagateKeyboardInput(false)\nend\nMover.KeyDown = KeyDown\n",
       "combat-placement: the move keeps every key from the game",
       expect=NUDGE, script=S)
mutate("Prompt/Move.lua",
       "local function KeyDown(self, key)\n\tif InCombatLockdown() then return end\n",
       "local function KeyDown(self, key)\n",
       "combat-placement: the move's keys work in a fight",
       expect=NUDGE, script=S)
mutate("Prompt/Move.lua",
       "\t\tif button == \"LeftButton\" and open then Select(self) end\n",
       "",
       "combat-placement: a click does not pick a card",
       expect=NUDGE, script=S)
mutate("Prompt/Move.lua",
       "\t\tif open then\n\t\t\tns.Guard(GUARD, Mover.OpenPanel, self)\n",
       "\t\tif false then\n\t\t\tns.Guard(GUARD, Mover.OpenPanel, self)\n",
       "combat-placement: a right-click opens no typed place",
       expect=TYPED, script=S)
mutate("Modules/Combat/Placement.lua",
       "\t\tfunction spec.save(x, y) return Moments.SaveCardAt(slot, x, y) end\n",
       "\t\tfunction spec.save(x, y)\n\t\t\tlocal db = Profile()\n\t\t\tdb.moments.places = db.moments.places or {}\n\t\t\tdb.moments.places[slot.row.key] = { x = x, y = y }\n\t\t\tMoments.Place(db.prompt)\n\t\t\treturn true\n\t\tend\n",
       "combat-placement: a typed place is kept on the buff prompt",
       expect=TYPED, script=S)
mutate("Modules/Combat/Placement.lua",
       "\t\tfunction spec.back() Moments.ForgetCard(slot) end\n",
       "",
       "combat-placement: Back in the row keeps the card's place",
       expect=TYPED, script=S)
mutate("Prompt/Move.lua",
       "\t\telseif host and host.done then\n\t\t\tns.Guard(host.guard or GUARD, host.done)\n",
       "\t\telseif false then\n\t\t\tns.Guard(host.guard or GUARD, host.done)\n",
       "combat-placement: Escape does not end the move",
       expect=END, script=S)
mutate("Prompt/Move.lua",
       "\t\t\tkeys:EnableKeyboard(false)\n",
       "",
       "combat-placement: the keys stay taken after the move",
       expect=END, script=S)
mutate("Prompt/Move.lua",
       "function Mover.Cancel()\n\tlocal d = drag\n\tdrag = nil\n",
       "function Mover.Cancel()\n\tlocal d = drag\n",
       "combat-placement: a fight's start leaves the drag going",
       expect="a fight's start did not end the move", script=S)
mutate("Modules/Combat/Moments.lua",
       "\tlocal k, s, us = 1, b:GetEffectiveScale(), UIParent:GetEffectiveScale()\n",
       "\tlocal k, s, us = 1, nil, nil\n",
       "combat-placement: a scaled buff prompt's centre is read unconverted",
       expect=OLD, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t\tlocal x, y = own and tonumber(own.x), own and tonumber(own.y)\n",
       "\t\t\tlocal x, y = own and math.floor(tonumber(own.x) or 0), own and math.floor(tonumber(own.y) or 0)\n",
       "combat-placement: a place saved before is rounded off where it was",
       expect=OLD, script=S)
mutate("Prompt/Move.lua",
       "\tif Mover.GridOn() then\n\t\tDrawGrid()\n",
       "\tif true then\n\t\tDrawGrid()\n",
       "combat-placement: Grid off still draws the grid",
       expect=TOOLS, script=S)
mutate("Prompt/Move.lua",
       "\tdb.moments[field] = db.moments[field] == false\n",
       "\tdb.moments[field] = db.moments[field] ~= false\n",
       "combat-placement: the bar's switches do nothing",
       expect=TOOLS, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\tif serial == previewSerial and previewing and not moving then ns.Guard(\"moments\", EndPreview) end\n",
       "\t\tif serial == previewSerial and previewing then ns.Guard(\"moments\", EndPreview) end\n",
       "combat-placement: the move ends by itself",
       expect=TIMER, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\tif serial == previewSerial and previewing and not moving then ns.Guard(\"moments\", EndPreview) end\n",
       "\t\tif false then ns.Guard(\"moments\", EndPreview) end\n",
       "combat-placement: a look shown never goes by itself",
       expect=TIMER, script=S)

LAYOUT = N + "Each where I drag it on the bar seeds every card where it sits and goes back to the layout before"
mutate("Modules/Combat/Init.lua",
       "\t\tif moments.layout == \"free\" then moments.layout = \"row\" end\n",
       "",
       "combat-placement: a save that chose Each where I drag it stays on a layout that is gone",
       expect="a save with Each where I drag it was not made a row", script=S)
mutate("Modules/Combat/Options.lua",
       "values = { row = L[\"In a row\"], stack = L[\"All in one spot\"] },",
       "values = { row = L[\"In a row\"], stack = L[\"All in one spot\"], free = \"Each where I drag it\" },",
       "combat-placement: the placement choice still offers Each where I drag it",
       expect="the placement choice still offers Each where I drag it", script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\t(not stacked) and tonumber(moments.perLine) or nil)",
       "\t\ttonumber(moments.perLine) or nil)",
       "combat-placement: one spot lines its cards up in columns by Cards per line",
       expect="the cards are not one after another in a line in one spot", script=S)

mutate("Modules/Combat/Moments.lua",
       "\tlocal fits, perLine, lines = Fit(order, free, places, ax, ay, dx, dy, W, H,\n",
       "\tlocal fits, perLine, lines = Fit(order, false, places, ax, ay, dx, dy, W, H,\n",
       "combat-placement: a row ignores the places cards were dragged to",
       expect="the row lost the place a card was dragged to", script=S)
mutate("Modules/Combat/Moments.lua",
       "\tat:EnableMouse(dragging and stacked)\n",
       "\tat:EnableMouse(false)\n",
       "combat-placement: the spot's box takes no drag in one spot",
       expect="no box for the spot in the move", script=S)
