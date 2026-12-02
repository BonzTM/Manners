# Mutations for a campsite's Boosted Intellect, Stamina and Spirit read through
# Camp Benefits (Core.lua, UnitHasBuff's blocker loop and ns.CampBenefitsAura;
# Buffs.lua, CAMP_FEATURE). Each is caught by the scenario in
# tests/scenarios/campbenefits.lua that names it.

S = "runscenarios.py"

mutate("Core.lua",
       "\t\t\t\tcamp = ns.CampBenefitsAura(unit, feature)\n",
       "\t\t\t\tcamp = nil\n",
       "campbenefits: Camp Benefits never read for a camping buff",
       expect="campbenefits: Camp Benefits naming the Incense Candle holds your own Arcane Intellect off with the switch on",
       script=S)

mutate("Buffs.lua",
       "[1229513] = 1307251",
       "[1229513] = 1307244",
       "campbenefits: Arcane Intellect looked up under the First Aid Kit's line",
       expect="campbenefits: Camp Benefits naming the Incense Candle holds your own Arcane Intellect off with the switch on",
       script=S)

mutate("Core.lua",
       "\t\t\t\t\tlocal wearing = camp or aura\n",
       "\t\t\t\t\tlocal wearing = aura\n",
       "campbenefits: a camp found through Camp Benefits does not hold the buff off",
       expect="campbenefits: Camp Benefits naming the Incense Candle holds Arcane Intellect off somebody else with the switch on",
       script=S)
