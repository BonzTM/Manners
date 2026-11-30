# Mutations for the ask-blessing order list's pictures (Options/Window/WidgetsOrder.lua,
# IconOf). Each names the scenario in tests/scenarios/order-icons.lua.

S = "runscenarios.py"
ICONS = "order-icons: blessings listed on a mage have their spell's picture, not a question mark"
W = "Options/Window/WidgetsOrder.lua"

mutate(W,
       "\tfor _, id in ipairs(buff and buff.group or {}) do ids[#ids + 1] = id end\n",
       "\tfor _, id in ipairs(buff and buff.group or {}) do ids[#ids + 1] = id end\n\tids = {}\n",
       "order-icons: the spell's picture is never asked for",
       expect=ICONS, script=S)
mutate(W,
       "\t\tif type(texture) == \"number\" or type(texture) == \"string\" then return texture end\n",
       "",
       "order-icons: the spell's picture is found and thrown away",
       expect=ICONS, script=S)
