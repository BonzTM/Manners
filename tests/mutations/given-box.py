# The small box of buffs given (LedgerBox.lua, GitHub issue 87).
S = "runscenarios.py"
OFF = "given-box: off by default, nothing on screen"
ON = "given-box: switched on, it counts today's and every buff given"

mutate("Core.lua",
       "\t\tgivenBox = false,\n",
       "\t\tgivenBox = true,\n",
       "given-box: the box is on by default",
       expect=OFF, script=S)
mutate("LedgerBox.lua",
       "\tlocal total = (t.returned or 0) + (t.group or 0) + (t.strangers or 0)\n",
       "\tlocal total = (t.group or 0) + (t.strangers or 0)\n",
       "given-box: returned favours are left out of the count in all",
       expect=ON, script=S)
mutate("Ledger.lua",
       "\tif ns.LedgerBox then ns.Guard(\"given box\", ns.LedgerBox.Refresh) end\n",
       "",
       "given-box: the ledger's changes never reach the box",
       expect=ON, script=S)
mutate("LedgerBox.lua",
       "\tif not Wanted() then\n\t\tif box then box:Hide() end\n\t\treturn\n\tend\n",
       "\tif not Wanted() then\n\t\treturn\n\tend\n",
       "given-box: switching it off leaves the box up",
       expect=ON, script=S)
