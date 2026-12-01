# Mutations for tests/scenarios/passer-sight.lua (issue 90, Undercity): a
# passer-by the game refuses for line of sight is held half a minute, then two
# and five (Queue.lua StoodAway, PASSER_SIGHT_STEPS), told by the press's entry
# reason (Clicks.lua FailPendingClick, RememberSettled, UnsettleLateRefusal).

S = "runscenarios.py"

# The passer-by steps never used.
mutate("Queue.lua",
       "\t\tif r.passer and OneOf(why, SIGHT) then\n",
       "\t\tif false then\n",
       "passer-sight: a passer-by out of sight keeps the short steps",
       expect="a passer-by out of sight was held only", script=S)

# A favour owed held as a stranger is.
mutate("Queue.lua",
       "if not (debt and LiveExpiry(debt) > now) then steps = PASSER_SIGHT_STEPS end",
       "steps = PASSER_SIGHT_STEPS",
       "passer-sight: a favour owed out of sight is held long",
       expect="a favour owed out of sight was held", script=S)

# The record never learns it is a passer-by.
mutate("Queue.lua",
       "r.passer = passer == true",
       "r.passer = false",
       "passer-sight: the record forgets the passer-by",
       expect="a passer-by out of sight was held only", script=S)

# The settled press forgets its entry reason: the late refusal cannot tell.
mutate("Clicks.lua",
       "passer = pending.reason == \"nearby\",",
       "passer = false,",
       "passer-sight: the late refusal cannot see a passer-by",
       expect="said late, was held only", script=S)

# The refusal before the settle is not told either.
mutate("Clicks.lua",
       "pending.group and pending.group.members, pending.reason == \"nearby\")",
       "pending.group and pending.group.members)",
       "passer-sight: the refusal before the settle cannot see a passer-by",
       expect="refused before the settle was held only", script=S)

# The re-filing is not written to the trail.
mutate("Queue.lua",
       "\t\t\t\tns.Trail(\"refused\", (\"the game's reason came after the refusal: %s -- where they stand, held %ds\")\n"
       "\t\t\t\t\t:format(tostring(lastErrorId or \"an error with no id\"), math.max(0, math.ceil(r.blockUntil - now))), newest)\n",
       "\t\t\t\tdo end\n",
       "passer-sight: the late re-filing is not on the trail",
       expect="the trail does not say a late out of sight", script=S)
