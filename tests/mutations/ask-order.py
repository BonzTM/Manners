# Mutations for the order of blessings to ask a paladin for, and the second
# blessing from a paladin who did not give the first (Discord: "if you have one
# paladin buff can it just ask for a different buff, like we can set a
# preference order?"). Ask.lua's BlessingOrder, MoveBlessing, ClampBlessings,
# AskNoteGiver and GiverOf, Favours.lua's two hooks, Options/Who.lua's list
# and Commands.lua's settings string. Caught by tests/scenarios/ask-blessing.lua
# and tests/scenarios/ask-blessings.lua.

S = "runscenarios.py"

mutate("Ask.lua",
       "\t\t\torder[i], order[j] = order[j], order[i]\n",
       "\t\t\torder[i] = order[j]\n",
       "ask-order: an arrow loses the blessing it moves",
       expect="ask-blessing: the arrows move a blessing and the reset puts back Automatic", script=S)

mutate("Ask.lua",
       "\tProfile().ask.blessingOrder = nil\n\treturn true\n",
       "\treturn true\n",
       "ask-order: Back to Automatic keeps the order",
       expect="ask-blessing: the arrows move a blessing and the reset puts back Automatic", script=S)

mutate("Options/Who.lua",
       "\t\thidden = function() return askOrderHidden() or not ns.Ask.HasBlessingOrder() end,\n",
       "\t\thidden = askOrderHidden,\n",
       "ask-order: Back to Automatic shown with Automatic in use",
       expect="ask-blessing: the arrows move a blessing and the reset puts back Automatic", script=S)

mutate("Options/Who.lua",
       "\t\tfunc = function() askMove(1) end,\n",
       "\t\tfunc = function() askMove(-1) end,\n",
       "ask-order: the arrow down moves a blessing up",
       expect="ask-blessing: the arrows move a blessing and the reset puts back Automatic", script=S)

mutate("Ask.lua",
       "\tif rec and rec.name and now - rec.at < rec.seconds then return rec.name end\n",
       "\tif rec and rec.name then return nil end\n",
       "ask-order: a blessing another paladin gave holds this one back",
       expect="ask-blessing: a blessing another paladin gave leaves this one asked for the next", script=S)

mutate("Ask.lua",
       "\tif rec and rec.name and now - rec.at < rec.seconds then return rec.name end\n",
       "\tif rec and rec.name then return rec.name end\n",
       "ask-order: a giver named long ago still counts",
       expect="ask-blessing: a worn blessing from nobody known holds the ask back", script=S)

mutate("Ask.lua",
       "\t\tname = type(name) == \"string\" and name or nil, at = GetTime(), seconds = seconds,\n",
       "\t\tname = type(name) == \"string\" and name or rawget(givers, buff.class .. \"\\0\" .. buff.key) and givers[buff.class .. \"\\0\" .. buff.key].name, at = GetTime(), seconds = seconds,\n",
       "ask-order: a landing that names nobody keeps the last giver",
       expect="ask-blessing: a worn blessing from nobody known holds the ask back", script=S)

mutate("Ask.lua",
       "\t\t\t\t\tif giver == name then return nil end\n",
       "",
       "ask-order: the paladin who gave the blessing is asked for another",
       expect="ask-blessing: a blessing this paladin gave holds the ask back", script=S)

mutate("Ask.lua",
       "\t\task.blessingOrder = Repaired({ legacy }, HasMana(), values)\n",
       "\t\task.blessingOrder = Repaired(ask.blessingOrder, HasMana(), values)\n",
       "ask-order: the blessing chosen before the order is forgotten",
       expect="ask-blessing: a choice that is no blessing goes back to Automatic", script=S)

mutate("Ask.lua",
       "\tfor _, key in ipairs(AutoBlessings(hasMana, values)) do\n\t\tif not seen[key] then\n",
       "\tfor _, key in ipairs({}) do\n\t\tif not seen[key] then\n",
       "ask-order: a saved order loses the blessings it does not name",
       expect="ask-blessing: a choice that is no blessing goes back to Automatic", script=S)

mutate("Favours.lua",
       "\t\tif landed and ns.AskNoteGiver then ns.AskNoteGiver(seen.name, seen.key) end\n",
       "",
       "ask-order: a favour's caster is not kept for an ask",
       expect="ask-blessings: a blessing the combat log names from another paladin frees this one", script=S)

mutate("Commands.lua",
       "\t\t\tpath = { \"ask\" }, key = \"blessing\" }\n",
       "\t\t\tpath = { \"ask\" }, key = \"blessingOld\" }\n",
       "ask-order: an older string's blessing is not read",
       expect="ask-blessing: a choice that is no blessing goes back to Automatic", script=S)

mutate("Commands.lua",
       "\t\t\t\tif not key:match(\"^[%w_]+$\") or #out >= 16 then return nil end\n\t\t\t\tout[#out + 1] = key\n",
       "\t\t\t\tif not key:match(\"^[%w_]+$\") or #out >= 16 then return nil end\n",
       "ask-order: a string's order is read as nothing",
       expect="ask-blessing: a choice that is no blessing goes back to Automatic", script=S)
