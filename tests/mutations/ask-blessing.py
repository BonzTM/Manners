# Mutations for the blessings to ask a paladin for (GitHub issue 57, then the
# order): Ask.lua's Want asks for the first of ask.blessingOrder you lack, and
# the clamp drops a key that is no blessing. Caught by tests/scenarios/ask-blessing.lua.

S = "runscenarios.py"

mutate("Ask.lua",
       "\t\t\tfor i, key in ipairs(Ask.BlessingOrder(me.hasMana == true)) do\n",
       "\t\t\tfor i, key in ipairs(AutoBlessings(me.hasMana == true, Ask.Blessings())) do\n",
       "ask-blessing: the chosen blessing ignored",
       expect="ask-blessing: a druid who chose Might asks a paladin for Might", script=S)

mutate("Ask.lua",
       "\t\tif type(key) == \"string\" and values[key] and not seen[key] then\n",
       "\t\tif type(key) == \"string\" and not seen[key] then\n",
       "ask-blessing: a choice of no blessing kept",
       expect="ask-blessing: a choice that is no blessing goes back to Automatic", script=S)

mutate("Options/Window/Layout.lua",
       "\t\t\t\t\t\t\"who.askOrderNote\", \"who.askOrderPick\", \"who.askOrderUp\", \"who.askOrderDown\",\n",
       "\t\t\t\t\t\t\"who.askOrderNote\", \"who.askOrderUp\", \"who.askOrderDown\",\n",
       "ask-blessing: the choice drawn nowhere",
       expect="ask-blessing: a druid who chose Might asks a paladin for Might", script=S)
