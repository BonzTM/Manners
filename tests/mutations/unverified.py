# "Unverified" offers and the fight that makes them: the last reading of a
# buff worn kept past a refusal of that same id while its timer runs, whose
# cast it was and a stronger rank with it, and dropped on a death (Core.lua,
# lastWorn), a refusal asked again sooner in the seconds after a fight and at
# once when one ends (REFUSAL_SECONDS, ns.ForgetRefusals), nothing written in
# those seconds trusted past them (trustedTo, stamped as it is written), a probe
# made in a fight or while the client withheld made again as it ends, and once
# more a few seconds on (caps.probedInFight), its refusals still accounted for
# meanwhile (info.probeHidden), nobody offered unverified in the first
# seconds after a fight but on a refusal for good, nor a top-up off the last
# reading (Core.lua, UNVERIFIED_SECONDS; Queue.lua), and "Only offer people
# whose buffs can be read" (filters.verifiedOnly), none of which holds back
# somebody owed or who asked. Each fault put back is caught by the scenario in
# tests/scenarios/unverified.lua that names it.
#
# Run by selftest.py with mutate() in scope.

S = "runscenarios.py"

# ------------------------------------------------ the last reading
mutate("Core.lua",
       "\t\t\t\t\thas, expires, mine, over = true, kept.expires, kept.mine, kept.over\n",
       "\t\t\t\t\thas = nil\n",
       "unverified: the last reading is not used",
       expect="though she was read wearing it with half an hour left", script=S)

mutate("Core.lua",
       "\t\t\tif has == nil and keptRefused and kept.expires > now then\n",
       "\t\t\tif has == nil and keptRefused then\n",
       "unverified: the last reading outlives its timer",
       expect="whose time ran out half an hour ago", script=S)

mutate("Core.lua",
       "\t\t\tif has == nil and keptRefused and kept.expires > now then\n",
       "\t\t\tif has ~= true and kept.expires > now then\n",
       "unverified: a reading of no buff leaves the last one standing",
       expect="taken for wearing the buff she was last read without", script=S)

# ------------------------------------------------ asked again
mutate("Core.lua",
       "\t\t\tif has == nil then trustedTo = now + REFUSAL_SECONDS end\n",
       "\t\t\tif has == nil then trustedTo = now + READING_SECONDS end\n",
       "unverified: a refusal is trusted as long as a reading",
       expect="a refusal just after a fight was trusted past a second", script=S)

# What is written in the wait is not trusted past it (the stamp is fixed as the
# answer is written, capped at the wait's end): a refusal, and the last reading
# standing in for one, each by its own scenario.
mutate("Core.lua",
       "\t\t\tif trustedTo > windowEnds then trustedTo = windowEnds end\n",
       "\t\t\tif has ~= nil and trustedTo > windowEnds then trustedTo = windowEnds end\n",
       "unverified: a refusal written late in the wait outlives it",
       expect="on a refusal written before the wait ended", script=S)

mutate("Core.lua",
       "\t\t\tif trustedTo > windowEnds then trustedTo = windowEnds end\n",
       "\t\t\tif has == nil and trustedTo > windowEnds then trustedTo = windowEnds end\n",
       "unverified: the last reading kept in the wait outlives it",
       expect="was still held back on what was last read of her", script=S)

# A stale reading rewritten in place is trusted afresh, or the walk reads its
# source (ReadingSource) as long gone and offers the refused unverified.
mutate("Core.lua",
       "\t\t\tcached.trustedTo = trustedTo\n",
       "",
       "unverified: a rewritten reading keeps its old stamp",
       expect="was offered unverified two seconds after the fight", script=S)

mutate("Core.lua",
       "\t\t\tif entry.has == nil or entry.src == \"kept\" then perUnit[key] = nil end\n",
       "\t\t\tif entry.src == \"kept\" then perUnit[key] = nil end\n",
       "unverified: the fight's refusals are kept past it",
       expect="unverified: the fight's refusals are asked again as it ends", script=S)

# The last reading standing in for a refusal goes with the refusals, or a
# reading kept in the fight holds back somebody readable after it.
mutate("Core.lua",
       "\t\t\tif entry.has == nil or entry.src == \"kept\" then perUnit[key] = nil end\n",
       "\t\t\tif entry.has == nil then perUnit[key] = nil end\n",
       "unverified: the fight's kept readings outlive it",
       expect="unverified: a kept reading goes with the fight's refusals", script=S)

mutate("Core.lua",
       "\tns.ForgetRefusals()\n\tif ns.ForgetUnreadPassersBy then ns.ForgetUnreadPassersBy() end\n",
       "\tif ns.ForgetUnreadPassersBy then ns.ForgetUnreadPassersBy() end\n",
       "unverified: nothing is forgotten as a fight ends",
       expect="unverified: the fight's refusals are asked again as it ends", script=S)

# ------------------------------------------------ the probe
mutate("Core.lua",
       "\tif not info or not (info.readable or info.probeHidden) then return nil, nil end\n",
       "\tif not info or not info.readable then return nil, nil end\n",
       "unverified: a probe made in a fight leaves what it refuses unaccounted",
       expect="once a probe made there took the buff for secret", script=S)

mutate("Core.lua",
       "\tif caps.probedInFight then\n\t\tns.Guard(\"ProbeCapabilities\", ns.ProbeCapabilities)\n",
       "\tif false then\n\t\tns.Guard(\"ProbeCapabilities\", ns.ProbeCapabilities)\n",
       "unverified: a probe made in a fight is kept",
       expect="still unreadable three seconds after the fight", script=S)

mutate("Core.lua",
       "\t\tcaps.probedInFight = InCombatLockdown() == true or caps.aurasSecretNow == true\n",
       "\t\tcaps.probedInFight = true\n",
       "unverified: every fight probes again",
       expect="a fight with no probe in it probed again", script=S)

# ------------------------------------------------ the wait and the switch
mutate("Queue.lua",
       "(f.verifiedOnly or (src == \"withheld\" and ns.AtFightEdge(now, unit)))",
       "(f.verifiedOnly or false)",
       "unverified: no wait after a fight",
       expect="was offered unverified as the fight ended", script=S)

mutate("Core.lua",
       "ns.UNVERIFIED_SECONDS = 5\n",
       "ns.UNVERIFIED_SECONDS = 1e9\n",
       "unverified: the wait never ends",
       expect="still unreadable, is never offered again after a fight", script=S)

mutate("Queue.lua",
       "(f.verifiedOnly or (src == \"withheld\"",
       "(false or (src == \"withheld\"",
       "unverified: the switch does nothing",
       expect="was offered unverified with the switch on", script=S)

mutate("Queue.lua",
       "\t\tif checked and reason ~= \"owed\" and reason ~= \"asked\"\n",
       "\t\tif checked and reason ~= \"asked\"\n",
       "unverified: a favour is held back unread",
       expect="was not offered back with her buffs unreadable", script=S)

# ------------------------------------------------ passers-by remembered
mutate("Queue.lua",
       "\t\tif memo.reason == \"nearby\" and memo.withheld then passing[name] = nil end\n",
       "",
       "unverified: passers-by remembered unread outlive the fight",
       expect="a passer-by remembered unread is still remembered after the fight", script=S)

mutate("Queue.lua",
       "\t\tif memo.reason == \"nearby\" and memo.withheld then passing[name] = nil end\n",
       "\t\tif memo.reason == \"nearby\" then passing[name] = nil end\n",
       "unverified: every passer-by goes with the fight",
       expect="remembered as needing the buff was let go with the fight", script=S)

mutate("Queue.lua",
       "\t\t\tor (db.filters.verifiedOnly and nearby and memo.checked and memo.known == nil)\n",
       "",
       "unverified: the switch offers the remembered unread",
       expect="remembered unread, was offered by name with the switch on", script=S)

mutate("Queue.lua",
       "\t\telseif rejected[name] == \"unread\" then",
       "\t\telseif false then",
       "unverified: an older memory offers somebody just refused",
       expect="from what was remembered of her", script=S)

# ------------------------------------------------ what the last reading keeps
mutate("Core.lua",
       "\t\t\tif has == nil and keptRefused and kept.expires > now then\n",
       "\t\t\tif has == nil and true and kept.expires > now then\n",
       "unverified: a refusal of any id keeps the last reading",
       expect="read without the buff she wore, was not offered", script=S)

mutate("Core.lua",
       "\t\tForgetAllWorn(guid)\n",
       "",
       "unverified: the last reading outlives a death",
       expect="was taken for wearing the buff she died with", script=S)

mutate("Core.lua",
       "has, expires, mine, over = true, kept.expires, kept.mine, kept.over",
       "has, expires, mine, over = true, kept.expires, nil, kept.over",
       "unverified: the last reading forgets whose cast it was",
       expect="last read wearing your own cast with forty minutes left, was offered", script=S)

# A kept top-up is never offered (Queue.lua), so the timer shows only where it
# decides something else: a group member's favour paid up by your own cast.
mutate("Core.lua",
       "has, expires, mine, over = true, kept.expires, kept.mine, kept.over",
       "has, expires, mine, over = true, nil, kept.mine, kept.over",
       "unverified: the last reading forgets its timer",
       expect="last read wearing your own cast with forty minutes left, was offered", script=S)

mutate("Core.lua",
       "has, expires, mine, over = true, kept.expires, kept.mine, kept.over",
       "has, expires, mine, over = true, kept.expires, kept.mine, nil",
       "unverified: the last reading forgets a stronger rank",
       expect="last read wearing a rank stronger than yours, was offered", script=S)

mutate("Queue.lua",
       "(has and src == \"kept\")",
       "false",
       "unverified: a top-up offered off the last reading",
       expect="off what was last read of her", script=S)

# ------------------------------------------------ who is offered unread
mutate("Queue.lua",
       "\t\tif checked and reason ~= \"owed\" and reason ~= \"asked\"\n",
       "\t\tif checked and reason ~= \"owed\"\n",
       "unverified: a request is held back unread",
       expect="who asked, was not offered with her buffs unreadable", script=S)

mutate("Queue.lua",
       "\t\tif memo.reason == \"nearby\" and memo.withheld then passing[name] = nil end\n",
       "\t\tif memo.withheld then passing[name] = nil end\n",
       "unverified: the fight's end lets go of a request",
       expect="remembered unread, was let go of as the fight ended", script=S)

mutate("Queue.lua",
       "(db.filters.verifiedOnly and nearby and memo.checked and memo.known == nil)",
       "(db.filters.verifiedOnly and memo.checked and memo.known == nil)",
       "unverified: the switch lets go of a request",
       expect="remembered unread, was not offered by name with the switch on", script=S)

mutate("Queue.lua",
       "\t\tif checked and reason ~= \"owed\"",
       "\t\tif reason ~= \"owed\"",
       "unverified: the switch holds back the unread",
       expect="offering whatever they wear, Anna was not offered", script=S)

mutate("Queue.lua",
       "(src == \"withheld\" and ns.AtFightEdge(now, unit))",
       "(ns.AtFightEdge(now, unit))",
       "unverified: a refusal for good waits after a fight",
       expect="refused for good, was not offered unverified as the fight ended", script=S)

mutate("Queue.lua",
       "if has == nil and src == \"withheld\" then queue[#queue].withheld = true end",
       "if has == nil then queue[#queue].withheld = true end",
       "unverified: every refusal is taken for withheld",
       expect="refused for good, was let go of as a passer-by", script=S)

mutate("Queue.lua",
       "\t\t\trejected[full] = \"unread\"\n",
       "\t\t\trejected[full] = true\n",
       "unverified: a refusal is a verdict",
       expect="was forgotten as a passer-by", script=S)

# ------------------------------------------------ the fight's end
mutate("Core.lua",
       "\t\tlocal trustedTo = now + READING_SECONDS\n",
       "\t\tlocal trustedTo = now + ((has == nil and not InCombatLockdown()) and REFUSAL_SECONDS or READING_SECONDS)\n",
       "unverified: every refusal out of a fight is asked again sooner",
       expect="out of any fight's wake was asked again", script=S)

# The repaint is a scan: before the fight's refusals are dropped and its end
# noted, it offers from the fight's last scan.
_FORGET = "\tns.ForgetRefusals()\n\tif ns.ForgetUnreadPassersBy then ns.ForgetUnreadPassersBy() end\n"
_REPAINT = ("\t-- A buff that landed after the fight's last tick, walked now so its favour\n"
            "\t-- is filed before the repaint below offers anybody.\n"
            "\tns.FlushOwnScan()\n"
            "\t-- Secure frames cannot be restyled or retargeted in combat, so what was\n"
            "\t-- deferred is flushed here. ApplyStyle ends in a Refresh; with nothing\n"
            "\t-- deferred, a Refresh alone takes the hold off now rather than at the next\n"
            "\t-- scan. The macro stops being built for a fight first, so that Refresh\n"
            "\t-- drops the hand-back for somebody already the target.\n"
            "\tif ns.Prompt then ns.Prompt.armedForFight = false end\n"
            "\t-- Requests held through the fight get their minute from now, before the\n"
            "\t-- Refresh below so it can offer them.\n"
            "\tns.Guard(\"requests after the fight\", ns.RequestsAfterFight)\n"
            "\t-- A prompt the fight took off the screen is armed afresh and shown by the\n"
            "\t-- repaint below, as any repaint arms and shows it (Prompt/Fight.lua).\n"
            "\tif ns.Prompt then ns.Guard(\"fight hide release\", ns.Prompt.ReleaseFightHide, ns.Prompt) end\n"
            "\t-- The rota let go; the repaint below arms the prompt afresh (Prompt/Fight.lua).\n"
            "\tif ns.Prompt then ns.Guard(\"fight rota release\", ns.Prompt.ReleaseFightRota, ns.Prompt) end\n"
            "\t-- The prompt's break-free line off before the repaint below, and the\n"
            "\t-- break-free button armed for the next fight (Prompt/BreakFree.lua).\n"
            "\tif ns.BreakFree then ns.Guard(\"break free release\", ns.BreakFree.Release, ns.BreakFree) end\n"
            "\tif ns.Prompt and ns.Prompt.pendingStyle then\n"
            "\t\tns.Prompt:ApplyStyle()\n"
            "\telseif ns.Prompt then\n"
            "\t\tns.Guard(\"combat release\", ns.Prompt.Refresh, ns.Prompt)\n"
            "\tend\n")
mutate("Core.lua",
       _FORGET + _REPAINT,
       _REPAINT + _FORGET,
       "unverified: the fight's end repaints before forgetting",
       expect="the repaint as the fight ended put Anna on the prompt", script=S)

mutate("Core.lua",
       "\t\tif caps.probedInFight and C_Timer and C_Timer.After then\n",
       "\t\tif false then\n",
       "unverified: no second probe after a fight",
       expect="still unreadable three seconds after the fight", script=S)

mutate("Core.lua",
       "\t\tcaps.probedInFight = InCombatLockdown() == true or caps.aurasSecretNow == true\n",
       "\t\tcaps.probedInFight = InCombatLockdown() == true\n",
       "unverified: a probe made while withheld is kept",
       expect="still unreadable three seconds after the fight", script=S)

# A probe keeps the answers read under the last one: a reading from before a
# probe that hid the buff passes for a verdict on somebody nobody can read.
mutate("Core.lua",
       "\t\tif ns.ForgetAuraCache then ns.ForgetAuraCache() end\n",
       "",
       "unverified: a probe keeps what was read under the last one",
       expect="outranked the debt owed to", script=S)
