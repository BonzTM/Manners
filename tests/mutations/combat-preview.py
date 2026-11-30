# Mutations for the combat prompt's preview: only a move drags, a trial's end
# puts its preview away, a restyle keeps a move going.

S = "runscenarios.py"
TRY = "combat-preview: a look tried shows the cards still, and the trial's end puts them away"

mutate("Modules/Combat/Moments.lua",
       "\tlocal dragging = previewing == true and moving == true\n",
       "\tlocal dragging = previewing == true\n",
       "combat-preview: any preview lets the cards be dragged",
       expect=TRY, script=S)
mutate("Modules/Combat/Moments.lua",
       "\tif key == nil and previewing and not moving then\n",
       "\tif false then\n",
       "combat-preview: a trial's end leaves its preview up",
       expect=TRY, script=S)
mutate("Modules/Combat/Moments.lua",
       "\tMoments.Preview(true, wasMoving)\n",
       "\tMoments.Preview(true)\n",
       "combat-preview: a restyle ends a move",
       expect=TRY, script=S)
mutate("Modules/Combat/Moments.lua",
       "\tlocal dragging = previewing == true and moving == true\n",
       "\tlocal dragging = previewing == true and (moving == true or Moments.tried == nil)\n",
       "combat-preview: a setting changed lets the cards be dragged",
       expect=TRY, script=S)

# --- a look or a setting only shows: it goes with the options window and its page, and the
# --- grid is behind it
mutate("Modules/Combat/Moments.lua",
       "\tif previewing and not moving then EndPreview() end\n",
       "",
       "combat-preview: the preview outlives the options window",
       expect="shutting the options window left the preview up", script=S)
mutate("Options/Window/Window.lua",
       "\tif was and was ~= id and ns.PromptMove then ns.PromptMove.OptionsLeft() end\n",
       "",
       "combat-preview: the preview outlives the page",
       expect="leaving the page left the preview up", script=S)
mutate("Modules/Combat/Placement.lua",
       "\t\tMover.ShowGrid(Moments.Previewing())\n",
       "\t\tMover.ShowGrid(false)\n",
       "combat-preview: a look tried shows no grid",
       expect="a look tried shows no grid", script=S)
