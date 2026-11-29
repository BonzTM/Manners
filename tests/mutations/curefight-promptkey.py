# The prompt's own key casting the cure for a fight (CureFight.lua, ArmPromptKey).

S = "runscenarios.py"
F = "Modules/Combat/CureFight.lua"

mutate(F,
       '\tlocal holdsNothing = hid or not (type(armed) == "string" and armed ~= "")\n',
       '\tlocal holdsNothing = true\n',
       "curefight-promptkey: the key is taken while the prompt holds a buff",
       expect="curefight-promptkey: on with a buff on the prompt at the pull, its key keeps to buffs", script=S)

mutate(F,
       "\tif not (db and CureFight.Applies(db) and PromptKeyOn(db)) then return end\n",
       "\tif not (db and CureFight.Applies(db)) then return end\n",
       "curefight-promptkey: routed with the switch off",
       expect="curefight-promptkey: off by default, the prompt's key keeps to buffs in a fight", script=S)

mutate(F,
       "\tfightOn = false\n\tClearPromptKey()\n",
       "\tfightOn = false\n",
       "curefight-promptkey: the override outlives the fight",
       expect="curefight-promptkey: the override is gone after the fight and never set or cleared under the lockdown", script=S)

mutate(F,
       "if slot.keyLabel == nil and slot.routedKey == nil and slot.cover",
       "if slot.keyLabel == nil and slot.cover",
       "curefight-promptkey: a routed press counts as a leak",
       expect="curefight-promptkey: a press by the prompt's key is no cover leak", script=S)

mutate(F,
       "\tlocal keyLabel = slot.keyLabel or slot.routedKey\n",
       "\tlocal keyLabel = slot.keyLabel\n",
       "curefight-promptkey: the button names no key",
       expect="curefight-promptkey: the button says press E when only the prompt's key casts it", script=S)

mutate(F,
       "\tif slot.index == 1 and PromptKeyOn(Profile()) and type(GetBindingKey)",
       "\tif false and PromptKeyOn(Profile()) and type(GetBindingKey)",
       "curefight-promptkey: Shift clause kept under a Shift prompt key",
       expect="curefight-promptkey: a prompt key with Shift drops the Shift clause from the cure's macro", script=S)

mutate(F,
       "\t-- The prompt's own keys and those of a bar button holding the Manners macro.\n\tlocal keys = ns.PromptKeys()\n\tfor i = 1, #keys do\n\t\t_G.SetOverrideBindingClick(keyOwner",
       "\tlocal keys = { GetBindingKey(\"CLICK MannersPrompt:LeftButton\") }\n\tfor i = 1, #keys do\n\t\t_G.SetOverrideBindingClick(keyOwner",
       "curefight-promptkey: the cure takes only the prompt's own key, not a bar button's",
       expect="curefight-promptkey: bar key: the macro on slot 3 gives its key to the cure, given back at the release", script=S)

mutate(F,
       "\t\tlocal pkeys = ns.PromptKeys()\n",
       "\t\tlocal pkeys = { GetBindingKey(\"CLICK MannersPrompt:LeftButton\") }\n",
       "curefight-promptkey: a bar key that holds Shift is not read for the Shift clause",
       expect="curefight-promptkey: bar key: a bar key with Shift drops the Shift clause from the cure's macro", script=S)
