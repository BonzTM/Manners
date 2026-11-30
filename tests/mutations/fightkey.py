# Mutations for the prompt's own key in a fight (Modules/Combat/FightKey.lua,
# the calls in Core.lua's pull and release, the cure's yield in CureFight.lua
# and the controls in Options/Look.lua and Options/Window/Layout.lua). Caught by
# tests/scenarios/fightkey.lua; each undoes one rule.

S = "runscenarios.py"
FK = "Modules/Combat/FightKey.lua"

mutate(FK,
       "function FightKey:Take()\n\tif InCombatLockdown() then return end\n",
       "function FightKey:Take()\n",
       "fightkey: Take touches the bindings under the lockdown",
       expect="fightkey: no binding is touched under the lockdown", script=S)

mutate(FK,
       "\tif owner then _G.ClearOverrideBindings(owner) end\n\ttaken = nil\nend\n",
       "\ttaken = nil\nend\n",
       "fightkey: the end of the fight leaves the key where it was lent",
       expect="fightkey: out of a fight the key buffs again", script=S)

mutate("Core.lua",
       "\tif ns.FightKey then ns.Guard(\"fight key\", ns.FightKey.Take, ns.FightKey) end\n",
       "",
       "fightkey: the pull never takes the key",
       expect="fightkey: a priest's key casts Power Word: Shield on herself in a fight", script=S)

mutate("Core.lua",
       "\tif ns.FightKey then ns.Guard(\"fight key release\", ns.FightKey.Release, ns.FightKey) end\n",
       "",
       "fightkey: the core never gives the key back",
       expect="fightkey: out of a fight the key buffs again", script=S)

mutate(FK,
       "\tif entry.kind == \"self\" or (entry.kind == \"help\" and who == \"me\") then\n",
       "\tif entry.kind == \"self\" then\n",
       "fightkey: Me lands on the target's cast",
       expect="fightkey: who it lands on is the unit, the target's cast or the mouse's", script=S)

mutate(FK,
       "\t\tif who == \"mouse\" then\n\t\t\tmacro = \"/cast [@mouseover",
       "\t\tif false then\n\t\t\tmacro = \"/cast [@mouseover",
       "fightkey: the macro ignores the mouse choice",
       expect="fightkey: who it lands on is the unit, the target's cast or the mouse's", script=S)

mutate(FK,
       "\telse\n\t\tmacro = \"/cast \" .. entry.name\n\tend\n",
       "\telse\n\t\tmacro = \"/cast [help,nodead][@player] \" .. entry.name\n\tend\n",
       "fightkey: Forever gets a conditional it cannot resolve",
       expect="fightkey: who it lands on is the unit, the target's cast or the mouse's", script=S)

mutate(FK,
       "\tif who == \"mouse\" and not caps.conditionalTargeting then who = \"target\" end\n",
       "",
       "fightkey: the mouse choice is kept where the client cannot resolve it",
       expect="fightkey: who it lands on is the unit, the target's cast or the mouse's", script=S)

mutate(FK,
       "\t\t\tif ns.SpellKnown(row.id) then\n",
       "\t\t\tif true then\n",
       "fightkey: the list offers suggestions not known",
       expect="fightkey: a spell no longer known gives the key back to the prompt", script=S)

mutate(FK,
       "\t\tif C_Spell and safecall(C_Spell.IsSpellPassive, id) == true then return end\n",
       "",
       "fightkey: the list offers passive spells",
       expect="fightkey: the list is the suggestions, then the spellbook's helpful spells, then the rest", script=S)

mutate(FK,
       "(not info.offSpecID or info.offSpecID == 0)",
       "true",
       "fightkey: the list offers another spec's spells and the guild's",
       expect="fightkey: the list is the suggestions, then the spellbook's helpful spells, then the rest", script=S)

mutate(FK,
       "\tfor _, group in ipairs({ helpful, rest }) do\n",
       "\tfor _, group in ipairs({ rest, helpful }) do\n",
       "fightkey: the list puts the helpful spells last",
       expect="fightkey: the list is the suggestions, then the spellbook's helpful spells, then the rest", script=S)

mutate(FK,
       "\t\tif not (seenName[spell.name] or seenId[spell.id]) then\n",
       "\t\tif true then\n",
       "fightkey: a suggestion is listed twice",
       expect="fightkey: the list is the suggestions, then the spellbook's helpful spells, then the rest", script=S)

mutate(FK,
       "\tbutton:SetScript(\"PreClick\", PreClick)\n\tbutton:Hide()\n",
       "\tbutton:SetScript(\"PreClick\", PreClick)\n\tbutton:Hide()\n\tbutton:Show()\n",
       "fightkey: the button is shown",
       expect="fightkey: nothing new is shown in a fight", script=S)

mutate(FK,
       "\treturn db ~= nil and db.enabled == true and FightKey.Chosen(\"plain\", db) ~= nil\n",
       "\treturn db ~= nil and db.enabled == true and Raw(db, \"plain\") ~= nil\n",
       "fightkey: a chosen spell is kept after it is forgotten",
       expect="fightkey: a spell no longer known gives the key back to the prompt", script=S)

mutate(FK,
       "\t\t\tor (settledSig ~= \"off\" and State() ~= settledState)\n",
       "\n",
       "fightkey: a spell learned or lost is not noticed by a scan",
       expect="fightkey: a spell no longer known gives the key back to the prompt", script=S)

mutate(FK,
       "function FightKey:Refresh()\n\tif InCombatLockdown() then return end\n",
       "function FightKey:Refresh()\n",
       "fightkey: a change in a fight is written at once",
       expect="fightkey: a change in a fight counts from the next one", script=S)

mutate(FK,
       "local PREFIX = { plain = \"*\", shift = \"shift-\", ctrl = \"ctrl-\" }",
       "local PREFIX = { plain = \"*\", shift = \"ctrl-\", ctrl = \"shift-\" }",
       "fightkey: Shift and Ctrl are swapped",
       expect="fightkey: Shift and Ctrl have a spell of their own, each with its own target", script=S)

mutate(FK,
       "HoldsModifier(key) and PLAIN_CLICK or \"LeftButton\"",
       "\"LeftButton\"",
       "fightkey: a key that holds Shift casts Shift's pick",
       expect="fightkey: a key that already holds Shift keeps its own pick", script=S)

mutate(FK,
       "\t\tif entry then\n\t\t\tactions[slot]",
       "\t\tif entry and (slot == \"plain\" or #ns.PromptKeys() < 2) then\n\t\t\tactions[slot]",
       "fightkey: a second key on the prompt turns Shift's pick off",
       expect="fightkey: a second key that holds Shift leaves Shift's pick on the plain key", script=S)

mutate(FK,
       "\t\t\t\t\t_G.SetOverrideBindingClick(owner, false, combo, NAME, MOD_CLICK[slot])\n",
       "",
       "fightkey: Shift with the key is left to the player's own binding",
       expect="fightkey: Shift with the key casts Shift's pick over the player's own binding", script=S)

mutate(FK,
       "action and (action.unit or \"\") or nil",
       "action and action.unit or nil",
       "fightkey: a plain pick's unit reaches a pick that holds none",
       expect="fightkey: Shift and Ctrl have a spell of their own, each with its own target", script=S)

mutate(FK,
       "\tlocal class = caps.class\n\tif not (p and class) then return end\n\tif type(p[field])",
       "\tlocal class = \"PRIEST\"\n\tif not (p and class) then return end\n\tif type(p[field])",
       "fightkey: the choices are kept for every class at once",
       expect="fightkey: the choices are kept for each class", script=S)

mutate(FK,
       "\treturn ns.ModuleActive ~= nil and ns.ModuleActive(\"combat\") == true\n",
       "\treturn true\n",
       "fightkey: the key is taken with the Combat module off",
       expect="fightkey: with the Combat module off nothing is offered or taken", script=S)

mutate("Modules/Combat/CureFight.lua",
       "\tif ns.FightKey and ns.FightKey.Applies(db) then return end\n",
       "",
       "fightkey: the cure's route takes the key a spell has",
       expect="fightkey: a spell picked here has the prompt's key and the cure keeps its own", script=S)

mutate("Core.lua",
       "\t\t\t\t\t\tor (allowed and not allowed[value]) then\n",
       "\t\t\t\t\t\tthen\n",
       "fightkey: a saved who it lands on that is no choice is kept",
       expect="fightkey: what a profile holds that is not a pick is let go", script=S)

mutate("Options/Look.lua",
       "\t\t\t\t\treturn slot ~= \"plain\" and FK().Chosen(\"plain\") == nil\n",
       "\t\t\t\t\treturn false\n",
       "fightkey: Shift and Ctrl show before the key's own spell is set",
       expect="fightkey: the Shift and Ctrl rows wait for the key's own spell", script=S)

mutate("Options/Look.lua",
       "\t\t\t\t\treturn entry == nil or entry.kind ~= \"help\"\n",
       "\t\t\t\t\treturn entry == nil\n",
       "fightkey: Who it lands on shows for a spell that has no choice",
       expect="fightkey: a spell only for yourself lands on you whoever is picked", script=S)

mutate("Options/Window/Layout.lua",
       "\t\t\t\t\t\"appearance.fightKeySpell\",\n\t\t\t\t\t{ \"appearance.fightKeyWho\", indent = true },\n",
       "",
       "fightkey: the controls are not placed",
       expect="fightkey: the controls sit under In a fight after the rota", script=S)

mutate("Modules/Combat/Moments.lua",
       "\t\t\t\tx, y, ox, oy = spot(nextK)\n\t\t\t\tk = nextK\n",
       "\t\t\t\tx, y, ox, oy, k = spot(nextK)\n",
       "combat-actions: a card with no clear place loses its line number",
       expect="combat-actions: with no clear place on the screen the cards are still placed", script=S)

# The macro named Manners on an action bar button (ns.PromptKeys, Clicks.lua).
CK = "Clicks.lua"

mutate(FK,
       "\tlocal keys = ns.PromptKeys()\n\tfor _, key in ipairs(keys) do\n\t\t_G.SetOverrideBindingClick(owner,",
       "\tlocal keys = { _G.GetBindingKey(\"CLICK MannersPrompt:LeftButton\") }\n\tfor _, key in ipairs(keys) do\n\t\t_G.SetOverrideBindingClick(owner,",
       "fightkey: the pull takes only the prompt's own key, not a bar button's",
       expect="fightkey: bar key: the macro on slot 3 gives its key (ACTIONBUTTON3) to the fight key", script=S)

mutate(FK,
       "\tWrite(\"*\", actions.plain, \"-\" .. PLAIN_CLICK)\n",
       "",
       "fightkey: a bar key that holds Shift has no plain pick",
       expect="fightkey: bar key: a bar key that holds Shift keeps its own pick", script=S)

mutate(FK,
       "\tlocal keys = ns.PromptKeys()\n\treturn { (\"fight key:",
       "\tlocal keys = { _G.GetBindingKey(\"CLICK MannersPrompt:LeftButton\") }\n\treturn { (\"fight key:",
       "fightkey: the debug line counts only the prompt's own keys",
       expect="fightkey: bar key: a bar key that holds Shift keeps its own pick", script=S)

mutate(CK,
       "\t\tif InCombatLockdown() or type(_G.GetActionInfo) ~= \"function\"",
       "\t\tif type(_G.GetActionInfo) ~= \"function\"",
       "fightkey: the bar is read under the lockdown",
       expect="fightkey: bar key: nothing is set under the lockdown", script=S)

mutate(CK,
       "\t\t[5] = \"MULTIACTIONBAR2BUTTON\", [6] = \"MULTIACTIONBAR1BUTTON\",",
       "\t\t[5] = \"MULTIACTIONBAR1BUTTON\", [6] = \"MULTIACTIONBAR2BUTTON\",",
       "fightkey: the bottom bars' commands swapped",
       expect="fightkey: bar key: a macro on a MULTIACTIONBAR slot and on an extra bar", script=S)

mutate(CK,
       "\t\t[13] = \"MULTIACTIONBAR5BUTTON\",",
       "\t\t[13] = \"MULTIACTIONBAR4BUTTON\",",
       "fightkey: the first extra bar named as the fourth",
       expect="fightkey: bar key: a macro on a MULTIACTIONBAR slot and on an extra bar", script=S)

mutate(CK,
       "\t\tif main then Page(keys, seen, main, \"ACTIONBUTTON\", index) end\n",
       "",
       "fightkey: the main bar's buttons are never read",
       expect="fightkey: bar key: only the main bar's page on show counts for ACTIONBUTTON", script=S)

mutate(CK,
       "\t\tif main then Page(keys, seen, main, \"ACTIONBUTTON\", index) end\n",
       "\t\tPage(keys, seen, 1, \"ACTIONBUTTON\", index)\n",
       "fightkey: the main bar's page is taken to be the first",
       expect="fightkey: bar key: only the main bar's page on show counts for ACTIONBUTTON", script=S)

mutate(CK,
       "\t\t\tif type(key) == \"string\" and key ~= \"\" and not seen[key] then",
       "\t\t\tif type(key) == \"string\" and key ~= \"\" then",
       "fightkey: a key bound both ways is counted twice",
       expect="fightkey: bar key: a key bound both ways is counted once", script=S)

mutate(CK,
       "\t\tif plain(kind) == \"macro\" and plain(id) == index then",
       "\t\tif plain(kind) == \"macro\" then",
       "fightkey: any macro on a bar button counts, not only Manners'",
       expect="fightkey: bar key: the macro on no slot leaves every key alone", script=S)

mutate(FK,
       "\t\t\t\t\t_G.SetOverrideBindingClick(owner, false, combo, NAME, MOD_CLICK[slot])\n",
       "\t\t\t\t\t_G.SetOverrideBindingClick(owner, false, combo, NAME, \"LeftButton\")\n",
       "fightkey: Shift and Ctrl combinations click as the plain key",
       expect="fightkey: Shift and Ctrl with the key cast their picks however the client reports the modifier", script=S)

mutate(FK,
       "\tWrite(\"*\", actions.shift, \"-\" .. MOD_CLICK.shift)\n",
       "",
       "fightkey: Shift's own click is left unarmed",
       expect="fightkey: Shift and Ctrl with the key cast their picks however the client reports the modifier", script=S)
