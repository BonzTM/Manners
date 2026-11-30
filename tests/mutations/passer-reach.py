# A passer-by who walked out of reach is not pressed, and a /target that finds
# nobody casts nothing (issue 84): the far branch's reach verdict, the short
# linger, the guarded cast and its bar-macro shape, the press the scan turned
# down, and the unanswered guarded press. Each fault put back is caught by the
# scenario in tests/scenarios/passer-reach.lua that names it.
#
# Run by selftest.py with mutate() in scope.

S = "runscenarios.py"

# ------------------------------------------------ the memory
mutate("Queue.lua",
       "\t\t\tif memo and memo.buff and ns.ReachNow(unit, memo.buff) == false then\n",
       "\t\t\tif false then\n",
       "passer-reach: the far-branch reach verdict removed",
       expect="somebody measured out of the spell's reach was still offered", script=S)

mutate("Queue.lua",
       "\t\telseif nearby and now - memo.seen >= SHORT_LINGER_SECONDS and rejected[name] ~= \"unread\"\n",
       "\t\telseif false and now - memo.seen >= SHORT_LINGER_SECONDS and rejected[name] ~= \"unread\"\n",
       "passer-reach: SHORT_LINGER branch removed",
       expect="a passer-by past Nearby was still offered 3.6 seconds on", script=S)

mutate("Queue.lua",
       "\tmemo.plate = type(entry.unit) == \"string\" and entry.unit:find(\"^nameplate\") ~= nil\n",
       "\tmemo.plate = false\n",
       "passer-reach: memo.plate never set",
       expect="a passer-by whose nameplate went was still offered 3.6 seconds on", script=S)

# ------------------------------------------------ the press
mutate("Prompt/Press.lua",
       "\t\tand not (verdicts == true or (type(verdicts) == \"table\" and verdicts[S.current.name] == true)) then\n",
       "\t\tthen\n",
       "passer-reach: the Press.lua verdict clause removed",
       expect="a press the scan had just found out of reach still armed a cast", script=S)

mutate("Prompt/Macro.lua",
       "local guard = entry.reason ~= \"self\" and not entry.inGroup and not entry.courtesy and HelpReads()",
       "local guard = false",
       "passer-reach: guard forced off",
       expect="a cast at a stranger carried no [help]", script=S)

mutate("Prompt/Macro.lua",
       "local guard = entry.reason ~= \"self\" and not entry.inGroup and not entry.courtesy and HelpReads()",
       "local guard = entry.reason ~= \"self\" and not entry.courtesy and HelpReads()",
       "passer-reach: guard extended to inGroup",
       expect="got the guarded cast", script=S)

mutate("Clicks.lua",
       "local spell = arg:match(\"^%[help%] (.+)$\") or arg",
       "local spell = arg",
       "passer-reach: Shaped's [help] acceptance removed",
       expect="passer-reach: the bar macro keeps the guarded cast as Manners' own", script=S)

mutate("Clicks.lua",
       "\t\tif pending.reason == \"nearby\" then ns.passersBy[pending.name] = nil end\n",
       "",
       "passer-reach: the ExpirePendingClick memory drop removed",
       expect="a guarded press nobody answered left the passer-by in memory", script=S)

mutate("Prompt/Macro.lua",
       "\thelpReads = ok and ((a == \"1\" and b == \"0\") or (a == \"0\" and b == \"1\")) or false\n",
       "\thelpReads = true\n",
       "passer-reach: HelpReads always true",
       expect="a client that does not read [help] was handed it", script=S)
