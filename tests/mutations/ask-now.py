# Mutations for "Ask for my missing buffs now" (Ask.lua, Ask.Now; issue 89): each
# undoes one promise of the one-minute window and is caught by the scenario in
# tests/scenarios/ask-now.lua that names it.

S = "runscenarios.py"

CITY = "ask-now: in a city with Ask in cities and inns too off, the button puts the ask first for the next press"
AHEAD = "ask-now: the ask comes ahead of passers-by waiting for your buff, without the half-minute or the two-minute wait"
BACK = "ask-now: after a minute the usual rules are back: last on the prompt, held in a city"
OFF = "ask-now: works with Ask people for a buff I'm missing off and changes no setting"
FIGHT = "ask-now: never in a fight or a battleground, and the menu entry is greyed in a fight"

# The window passes the city and the rest.
mutate("Ask.lua",
       "\tif open then return nil end\n",
       "",
       "ask-now: the window does not pass the city rule",
       expect=CITY, script=S)

# And the half minute somebody must stay.
mutate("Ask.lua",
       "\tif not pointed and not Ask.NowOpen(now) and now - since < Ask.ARRIVE_SECONDS then return nil end",
       "\tif not pointed and now - since < Ask.ARRIVE_SECONDS then return nil end",
       "ask-now: the window waits for the half minute",
       expect=AHEAD, script=S)

# The ask leads: its own priority, and its place in the queue.
mutate("Ask.lua",
       "\t\tpriority = Ask.NowOpen(now) and Ask.NOW_PRIORITY or Ask.PRIORITY,\n",
       "\t\tpriority = Ask.PRIORITY,\n",
       "ask-now: the ask in the window ranks last",
       expect=AHEAD, script=S)

mutate("Ask.lua",
       "\t\ttable.insert(queue, 1, entry)\n",
       "\t\tqueue[#queue + 1] = entry\n",
       "ask-now: the ask in the window is put at the end of the queue",
       expect=AHEAD, script=S)

# The window works with the switch off, in the buff-giving path and the prompt's own gate.
mutate("Queue.lua",
       "\tif ns.AskWanted and ns.AskWanted() and ns.AskInto then return ns.AskInto(queue, rejected) end\n",
       "\tif ns.AskLive and ns.AskLive() and ns.AskInto then return ns.AskInto(queue, rejected) end\n",
       "ask-now: the window asks nobody of a class with buffs while asking is off",
       expect=OFF, script=S)

mutate("Core.lua",
       "\tif ns.AskWanted and ns.AskWanted() then return true end\n",
       "\tif ns.AskLive and ns.AskLive() then return true end\n",
       "ask-now: no prompt in the window for a class with nothing to give",
       expect=OFF, script=S)

# The fight and the battleground still hold inside the window.
mutate("Ask.lua",
       "\tif InCombatLockdown() or (prompt and prompt.armedForFight == true) then return \"fight\" end\n",
       "\tif not open and (InCombatLockdown() or (prompt and prompt.armedForFight == true)) then return \"fight\" end\n",
       "ask-now: the window passes the fight check",
       expect=FIGHT, script=S)

mutate("Ask.lua",
       "\tif ns.InBattleground() then return \"battle\" end\n",
       "\tif not open and ns.InBattleground() then return \"battle\" end\n",
       "ask-now: the window passes the battleground check",
       expect=FIGHT, script=S)

# The menu entry is greyed in a fight.
mutate("Options/Launcher.lua",
       "\tif fight then HeldForFight(askNow) end\n",
       "",
       "ask-now: the menu entry is not held for a fight",
       expect=FIGHT, script=S)

# The window ends: at a minute, and not before.
mutate("Ask.lua",
       "(now or GetTime()) < Ask.nowUntil",
       "(now or GetTime()) <= Ask.nowUntil",
       "ask-now: the window is still open at a minute",
       expect=BACK, script=S)

mutate("Ask.lua",
       "return Ask.nowUntil ~= nil and (now or GetTime()) < Ask.nowUntil",
       "return Ask.nowUntil ~= nil",
       "ask-now: the window never ends",
       expect=BACK, script=S)
