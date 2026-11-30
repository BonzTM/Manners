# Mutations for the Neon look of the combat cards (Modules/Combat/MomentsCard.lua,
# Moments.lua's CardSize and Place, Init.lua's repair, the two controls in
# Modules/Combat/Options.lua). Caught by tests/scenarios/combat-neon.lua; each
# undoes one rule.

S = "runscenarios.py"
CARD = "Modules/Combat/MomentsCard.lua"
MOM = "Modules/Combat/Moments.lua"
OPT = "Modules/Combat/Options.lua"
INIT = "Modules/Combat/Init.lua"

mutate(MOM,
       "\t\treturn Card.NeonWidth(h), h, scale\n",
       "\t\treturn w, h, scale\n",
       "combat-neon: the card is not a square",
       expect="combat-neon: the card is a square of the slider's height", script=S)

mutate(CARD,
       "\t\tcard.shot:SetBlendMode(\"ADD\")\n",
       "\t\tcard.shot:SetBlendMode(\"BLEND\")\n",
       "combat-neon: the frame is not ADD blended",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\t\tOver(card.shot, card.anchor, NEON_INNER, side)\n",
       "\t\tcard.shot:SetAllPoints(card.anchor)\n",
       "combat-neon: the frame stops at the square, its bloom cut",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\tlocal at = { l = 0, t = 0, r = h / w, b = 1 }\n",
       "\tlocal at = { l = 0, t = 0, r = 0.5, b = 1 }\n",
       "combat-neon: the icon does not fill the square",
       expect="combat-neon: the painted frame is the neon texture", script=S)

mutate(CARD,
       "\tlocal text = Card.NeonText()\n\tlocal at =",
       "\tlocal text = true\n\tlocal at =",
       "combat-neon: the words show without the toggle",
       expect="combat-neon: the name and reason sit beside the square only with the toggle", script=S)

mutate(CARD,
       "\tif Card.NeonText() then return math.floor(h * NEON_TEXT_WIDE + 0.5) end\n\treturn h\n",
       "\treturn h\n",
       "combat-neon: the card is not wider with the words",
       expect="combat-neon: the name and reason sit beside the square only with the toggle", script=S)

mutate(MOM,
       "\tlocal dx, dy = W + ROW_GAP, 0\n",
       "\tlocal dx, dy = H + ROW_GAP, 0\n",
       "combat-neon: the row steps by the card's height, not its width",
       expect="combat-neon: the row's spacing uses the square's width", script=S)

mutate(CARD,
       "\t\tif not on then\n\t\t\tneon:Stop()\n",
       "\t\tif false then\n\t\t\tneon:Stop()\n",
       "combat-neon: the glow pulses on a dark card",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\tif level == \"none\" or steady then\n\t\t\tneon:Stop()\n",
       "\t\tif steady then\n\t\t\tneon:Stop()\n",
       "combat-neon: the glow pulses with the alert off",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\t\t\tfade:SetToAlpha(NEON_LOW)\n\t\t\t\tfade:SetDuration(NEON_HALF)\n\t\t\tend\n\t\t\tslot.neonLevel = level",
       "\t\t\t\tfade:SetToAlpha(0.1)\n\t\t\t\tfade:SetDuration(NEON_HALF)\n\t\t\tend\n\t\t\tslot.neonLevel = level",
       "combat-neon: the pulse dips to near nothing",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\t\tpulse:Stop()\n\t\tflare:Hide()\n\t\tif not on then\n\t\t\tneon:Stop()",
       "\t\tpulse:Stop()\n\t\tflare:Hide()\n\t\tslot.button:SetAttribute(\"type1\", nil)\n\t\tif not on then\n\t\t\tneon:Stop()",
       "combat-neon: the glow writes on the secure button in a fight",
       expect="combat-neon: the glow pulses only while the card is lit", script=S)

mutate(CARD,
       "\tif key == \"same\" or key == Card.NEON then return true end\n",
       "\tif key == \"same\" then return true end\n",
       "combat-neon: Neon is reset to the Manners look",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate(CARD,
       "\treturn type(key) == \"string\" and Looks.Allowed()[key] == true\n",
       "\treturn true\n",
       "combat-neon: an unknown look is kept",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate("Core.lua",
       "alert = \"pulse\", alertSound = false, neonText = false,",
       "alert = \"pulse\", alertSound = false, neonText = true,",
       "combat-neon: the name beside the icon is on by default",
       expect="combat-neon: an unknown look still falls back", script=S)

mutate(OPT,
       "width = \"full\", hidden = function() return Off() or not NeonLook() end,\n",
       "width = \"full\", hidden = Off,\n",
       "combat-neon: the name toggle shows with every look",
       expect="combat-neon: the controls", script=S)

mutate("Modules/Combat/Options.lua",
       "type(value) == \"string\" and (ns.Looks.COMBAT_ONLY[value] or ns.Looks.Allowed()[value]) and value or \"same\"",
       "type(value) == \"string\" and ns.Looks.Allowed()[value] and value or \"same\"",
       "combat-neon: choosing Neon in the gallery sets nothing",
       expect="choosing Neon in the gallery did not set the look", script=S)

# --- Neon is a look of the gallery, on the Alarm shelf, and never the Manners prompt's ---
LOOKS = "Looks/Looks.lua"
CARD = "Modules/Combat/MomentsCard.lua"

mutate(LOOKS,
       "\tif withCombat then\n",
       "\tif true then\n",
       "combat-neon: the Manners prompt's gallery lists Neon",
       expect="the Manners prompt's gallery lists Neon", script=S)
mutate(OPT,
       "\tlocal values, sorting = ns.Looks.Choices(true)\n",
       "\tlocal values, sorting = ns.Looks.Choices()\n",
       "combat-neon: the combat prompt's look list has no Neon",
       expect="Neon is not in the gallery", script=S)
mutate("Options/Window/WidgetsTheme.lua",
       "\t\tlocal _, values = ns.Looks.Choices(combat)\n",
       "\t\tlocal _, values = ns.Looks.Choices(false)\n",
       "combat-neon: the window's combat gallery draws no Neon card",
       expect="the combat prompt's gallery has no Neon card", script=S)
mutate(CARD,
       "\tslot.tag:SetPoint(\"TOPRIGHT\", mark, \"TOPLEFT\", h - 4 * k, -3 * k)\n",
       "",
       "combat-neon: the PREVIEW tag floats at the card's far right",
       expect="the tag is not pinned to the icon square", script=S)
mutate(CARD,
       "\tslot.tag:SetPoint(\"TOPRIGHT\", slot.mark, \"TOPRIGHT\", -4, -3)\n",
       "",
       "combat-neon: the PREVIEW tag stays on the square with another look",
       expect="the tag did not go back to the card's right", script=S)
mutate(LOOKS,
       "\talarm = { \"neon\" },\n",
       "\talarm = {},\n",
       "combat-neon: Neon is on no shelf of its own",
       expect="Neon is not on the Alarm shelf", script=S)
