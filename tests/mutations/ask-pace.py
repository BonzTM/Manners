# Mutations for the pace of asking (Ask.lua: db.ask.rest, targetNow,
# minLevel; Core.lua's defaults and clamp). Caught by
# tests/scenarios/ask-pace.lua; each undoes one rule.

S = "runscenarios.py"

DEFAULTS = "ask-pace: out of the box the rest is two minutes, a target waits it out, and anybody is asked"
SLIDER = "ask-pace: the wait between asks changes the rest, and 0 is none"
THROUGH = "ask-pace: with the target switch on, the person you target is offered through the wait"
NEAR = "ask-pace: with the target switch on, somebody only near you still waits the rest out"
BLOCK = "ask-pace: with the target switch on, a not-now block on the person you target holds"
FIGHT = "ask-pace: with the target switch on, nobody is asked in a fight"
PALADIN = "ask-pace: with the target switch on, a second paladin is offered the blessing the first was asked for"
LEVEL = "ask-pace: the lowest level holds back a lower one, lets a higher one and an unknown one through"
REPAIR = "ask-pace: the three settings are put right when damaged"

mutate("Ask.lua",
       "\tlocal rest = ask and type(ask.rest) == \"number\" and ask.rest or Ask.REST_SECONDS\n",
       "\tlocal rest = Ask.REST_SECONDS\n",
       "ask-pace: the wait slider is ignored",
       expect=SLIDER, script=S)

mutate("Ask.lua",
       "\tif pointed == true and ask and ask.targetNow == true then return nil end\n",
       "",
       "ask-pace: a target is held by the rest with the switch on",
       expect=THROUGH, script=S)

mutate("Ask.lua",
       "\tif pointed == true and ask and ask.targetNow == true then return nil end\n",
       "\tif pointed == true then return nil end\n",
       "ask-pace: a target passes the rest with the switch off",
       expect=DEFAULTS, script=S)

mutate("Ask.lua",
       "\t\tif resting and not pointed then return false end\n",
       "",
       "ask-pace: somebody not targeted passes the rest",
       expect=NEAR, script=S)

mutate("Ask.lua",
       "\tme.bypass = pointed == true and ask ~= nil and ask.targetNow == true\n",
       "\tme.bypass = false\n",
       "ask-pace: a second paladin is held by the first's ask with the switch on",
       expect=PALADIN, script=S)

mutate("Ask.lua",
       "\tme.bypass = pointed == true and ask ~= nil and ask.targetNow == true\n",
       "\tme.bypass = true\n",
       "ask-pace: a second paladin passes the first's ask with the switch off",
       expect=PALADIN, script=S)

mutate("Ask.lua",
       "\tif ns.IsBlocked(full, mine.key, now) then return nil end\n",
       "",
       "ask-pace: a not-now block does not hold a target",
       expect=BLOCK, script=S)

mutate("Ask.lua",
       "\tif type(lowest) == \"number\" and lowest > 0 and level and level < lowest then return nil end\n",
       "",
       "ask-pace: the lowest level is ignored",
       expect=LEVEL, script=S)

mutate("Ask.lua",
       "\tif type(lowest) == \"number\" and lowest > 0 and level and level < lowest then return nil end\n",
       "\tif type(lowest) == \"number\" and lowest > 0 and (not level or level < lowest) then return nil end\n",
       "ask-pace: an unknown level is held back by the lowest level",
       expect=LEVEL, script=S)

mutate("Ask.lua",
       "\tif type(lowest) == \"number\" and lowest > 0 and level and level < lowest then return nil end\n",
       "\tif type(lowest) == \"number\" and lowest > 0 and level and level <= lowest + 10 then return nil end\n",
       "ask-pace: a level just over the lowest is held back",
       expect=LEVEL, script=S)

mutate("Ask.lua",
       "\t\tif resting and not pointed then return false end\n",
       "\t\tif resting then return false end\n",
       "ask-pace: the target is held by the rest in the scan",
       expect=THROUGH, script=S)

mutate("Core.lua",
       "\t{ \"ask\", \"rest\", 0, 600 },\n",
       "",
       "ask-pace: the wait is never repaired",
       expect=REPAIR, script=S)

mutate("Core.lua",
       "\t{ \"ask\", \"minLevel\", 0, ns.MaxPlayerLevel },\n",
       "",
       "ask-pace: the lowest level is never repaired",
       expect=REPAIR, script=S)

mutate("Core.lua",
       "\t\t\trest = 120,\n",
       "\t\t\trest = 60,\n",
       "ask-pace: the wait starts at a minute",
       expect=DEFAULTS, script=S)

mutate("Core.lua",
       "\t\t\ttargetNow = false,\n",
       "\t\t\ttargetNow = true,\n",
       "ask-pace: the target switch starts on",
       expect=DEFAULTS, script=S)

mutate("Ask.lua",
       "\tif type(fighting) == \"function\" and plain(fighting(\"player\")) == true then return \"fight\" end\n",
       "\tif not pointed and type(fighting) == \"function\" and plain(fighting(\"player\")) == true then return \"fight\" end\n",
       "ask-pace: a target is asked in a fight",
       expect=FIGHT, script=S)
