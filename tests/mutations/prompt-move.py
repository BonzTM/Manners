# Mutations for moving the buff prompt with the core's move tools (Prompt/Move.lua,
# the calls in Core.lua's fight start and end, Combat's Placement.lua joining the
# same move). Each names the scenario in tests/scenarios/prompt-move.lua that has
# to catch it.

S = "runscenarios.py"
N = "prompt-move: "
OPEN = N + "unlocking opens the grid, the bar, the outline and the keys for the buff prompt"
DRAG = N + "a drag snaps to the middle of the screen with a guide and is saved"
NUDGE = N + "the arrow keys nudge the prompt, Shift ten, and it is saved"
TYPED = N + "a right-click types the prompt's place from the middle of the screen"
ESC = N + "Escape and Done lock the prompt and end the move"
FIGHT = N + "a fight's start closes the move, and nothing is written under the lockdown"
NOCOMBAT = N + "with Manners: Combat off the prompt still moves"
ONE = N + "Move the prompt and Move the cards are one move, shown together, closed by one Done"
M = "Prompt/Move.lua"

mutate(M,
       "\tlocal opening = not Mover.IsOpen(HOST)\n\tMover.Open(HOST)\n",
       "\tlocal opening = not Mover.IsOpen(HOST)\n",
       "prompt-move: unlocking opens no move",
       expect=OPEN, script=S)
mutate(M,
       "\th.moverArt:Show()\n",
       "",
       "prompt-move: the buff prompt wears no outline",
       expect=OPEN, script=S)
mutate(M,
       "\t\tif grid then grid:Show() end\n",
       "",
       "prompt-move: the grid is not shown while the prompt is moved",
       expect=OPEN, script=S)
mutate(M,
       "\treturn {}, Limit(), sw and { 0, 0 } or nil\n",
       "\treturn {}, Limit(), nil\n",
       "prompt-move: the prompt does not snap to the middle of the screen",
       expect=DRAG, script=S)
mutate(M,
       "\tp.x, p.y = Round(x), Round(y)\n",
       "\tp.x, p.y = Round(x) + 1, Round(y)\n",
       "prompt-move: the drop is saved off where it landed",
       expect=DRAG, script=S)
mutate(M,
       "\tp.point, p.relPoint = \"CENTER\", \"CENTER\"\n",
       "\tp.point, p.relPoint = \"BOTTOM\", \"BOTTOM\"\n",
       "prompt-move: the place is not kept from the middle of the screen",
       expect=DRAG, script=S)
mutate(M,
       "\tb:SetPoint(\"CENTER\", UIParent, \"BOTTOMLEFT\", ax / s, ay / s)\n",
       "\tb:SetPoint(\"CENTER\", UIParent, \"BOTTOMLEFT\", 0, 0)\n",
       "prompt-move: the prompt does not follow the drag",
       expect=DRAG, script=S)
mutate(M,
       "\tspec.save(x, y)\n\tSay(\"\")\n",
       "\tSay(\"\")\n",
       "prompt-move: a nudge is not saved",
       expect=NUDGE, script=S)
mutate(M,
       "\tlocal _, onto = frame.mover.save(x, y)\n",
       "\tlocal _, onto = nil, nil\n",
       "prompt-move: a typed place is not kept",
       expect=TYPED, script=S)
mutate(M,
       "\tif ns.addon and ns.addon.HandleSlash then ns.addon:HandleSlash(\"lock\") end\n",
       "",
       "prompt-move: Done and Escape leave the prompt unlocked",
       expect=ESC, script=S)
mutate(M,
       "\tbar.done = Button(bar, L[\"Done\"], 80, function() if host and host.done then host.done() end end)\n",
       "\tbar.done = Button(bar, L[\"Done\"], 80, function() end)\n",
       "prompt-move: the bar's Done does nothing",
       expect=ESC, script=S)
mutate(M,
       "\tfighting = true\n\tif Mover.IsOpen(HOST) then Mover.Close(true) end\n",
       "\tif Mover.IsOpen(HOST) then Mover.Close(true) end\n",
       "prompt-move: the pull's own repaint opens the move again",
       expect=FIGHT, script=S)
mutate(M,
       "\tfighting = true\n\tif Mover.IsOpen(HOST) then Mover.Close(true) end\n",
       "\tfighting = true\n",
       "prompt-move: a fight's start leaves the move up",
       expect=FIGHT, script=S)
mutate("Core.lua",
       "\tif ns.PromptMove then ns.Guard(\"prompt move at fight start\", ns.PromptMove.FightStarted) end\n",
       "",
       "prompt-move: the core never tells the move a fight began",
       expect=FIGHT, script=S)
mutate(M,
       "\tfighting = false\n\tPromptMove.Sync()\n",
       "\tfighting = false\n",
       "prompt-move: the move does not come back after the fight",
       expect=FIGHT, script=S)
mutate(M,
       "\tif opening and partner and not partner.active() then\n",
       "\tif opening and not partner.active() then\n",
       "prompt-move: the move needs Manners: Combat",
       expect="prompt-move.lua: threw", script=S)
mutate(M,
       "\t\tns.Guard(\"prompt move cards\", partner.start)\n",
       "",
       "prompt-move: unlocking the prompt brings no cards into the move",
       expect=ONE, script=S)
mutate("Modules/Combat/Placement.lua",
       "\tPromptMove.Join()\n",
       "",
       "prompt-move: Move the cards leaves the buff prompt out of the move",
       expect=ONE, script=S)
mutate("Modules/Combat/Moments.lua",
       "\t\tif moving and ns.PromptMove and ns.PromptMove.Finish then\n",
       "\t\tif false then\n",
       "prompt-move: ending Move the cards leaves the prompt unlocked",
       expect=ONE, script=S)
mutate(M,
       "\t\tbar.coords:SetText(at and (\"%s: %d, %d\"):format(frame.mover.name(), Round(at[1]), Round(at[2])) or \"\")\n",
       "",
       "prompt-move: the bar shows no coordinates for the picked box",
       expect=ONE, script=S)
