# Mutations for the Look and Combat tabs and the switch toggle: the All chip
# left out of a noAll page (WindowChrome.lua), a nil or stale choice landing on
# the first tab (WindowPage.lua), and the switch's knob following its value
# (Widgets.lua). Caught by tests/scenarios/options-tabs.lua.

S = "runscenarios.py"

mutate("Options/Window/WindowChrome.lua",
       "\t\tif not UI.NoAll(id) then Add(nil, L[\"All\"], current == nil, false) end\n",
       "\t\tAdd(nil, L[\"All\"], current == nil, false)\n",
       "options-tabs: a noAll page still shows the All chip",
       expect="options-tabs: a noAll page shows no All chip and opens on its first tab", script=S)

mutate("Options/Window/WindowPage.lua",
       "\tif shown[1] and UI.NoAll(id) then return shown[1] end\n",
       "",
       "options-tabs: a nil or stale choice does not land on the first tab",
       expect="options-tabs: a noAll page shows no All chip and opens on its first tab", script=S)

mutate("Options/Window/Widgets.lua",
       "\tif on then\n\t\tbox.knob:SetPoint(\"TOPRIGHT\", box, \"TOPRIGHT\", -(SWITCH_H - KNOB) / 2, top)\n",
       "\tif not on then\n\t\tbox.knob:SetPoint(\"TOPRIGHT\", box, \"TOPRIGHT\", -(SWITCH_H - KNOB) / 2, top)\n",
       "options-tabs: the knob sits on the wrong side",
       expect="options-tabs: a toggle draws as a switch whose knob side follows its value", script=S)

mutate("Options/Window/Widgets.lua",
       "\tlocal track, knob = on and T.gold or T.switchOff, on and T.switchKnobOn or T.switchKnobOff\n",
       "\tlocal track, knob = T.switchOff, on and T.switchKnobOn or T.switchKnobOff\n",
       "options-tabs: the switch's track is never gold",
       expect="options-tabs: a toggle draws as a switch whose knob side follows its value", script=S)

mutate("Options/Window/Layout.lua",
       "\t\t\t\t{ \"appearance.text\", \"appearance.wording\", \"appearance.hover\" },\n",
       "\t\t\t\t{ \"appearance.text\", \"appearance.wording\" },\n",
       "options-tabs: a Look section no tab names",
       expect="options-tabs: every Look and Combat setting is on exactly one tab, or on the move bar", script=S)
