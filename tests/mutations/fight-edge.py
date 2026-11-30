# The edges of a fight and the withheld reads around them (GitHub issue 79):
# nobody offered "unverified" at the pull's own repaint, on your own fight
# flag or the member's, nor in the seconds after a fight (Core.lua,
# AtFightEdge; Queue.lua), and a withheld member offered again once the edge
# has passed. Each fault put back is caught by tests/scenarios/fight-edge.lua.
#
# Run by selftest.py with mutate() in scope.

S = "runscenarios.py"

mutate("Core.lua",
       "\tif P and P.armedForFight == true then return true end\n",
       "",
       "fight-edge: the pull's repaint offers the unread",
       expect="the pull armed", script=S)

mutate("Core.lua",
       "return type(unit) == \"string\" and plain(fighting(unit)) == true",
       "return false",
       "fight-edge: the member's own fight flag ignored",
       expect="already fighting", script=S)

mutate("Core.lua",
       "return type(unit) == \"string\" and plain(fighting(unit)) == true",
       "return type(unit) == \"string\"",
       "fight-edge: every withheld member held for good",
       expect="once the hunter's fight was over", script=S)

mutate("Core.lua",
       "\tif plain(fighting(\"player\")) == true then return true end\n",
       "",
       "fight-edge: your own fight flag ignored",
       expect="own fight flag", script=S)

mutate("Queue.lua",
       "ns.AtFightEdge(now, unit)",
       "(ns.fightEndedAt ~= nil and now - ns.fightEndedAt < ns.UNVERIFIED_SECONDS)",
       "fight-edge: only the wake after a fight waits",
       expect="already fighting", script=S)

mutate("Queue.lua",
       "(src == \"withheld\" and ns.AtFightEdge(now, unit))",
       "(src == \"withheld\" and true)",
       "fight-edge: a withheld member never offered again",
       expect="never offered once", script=S)
