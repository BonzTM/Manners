-- Manners -- the combat prompt's rows for your own self-buffs (GitHub issue 86:
-- "whenever my inner fire is gone I want to refresh it mid fight"). One row per
-- family of a fixed list, built from the class's own-buff families (Buffs.lua),
-- off until switched on, lit in a fight only once the buff is found gone
-- (Prompt/MomentsSense.lua, Sense.owngone). Loaded after ActionsData.lua so the
-- generated rows keep their ranks and slots as they were.
--
-- A row: { key = "own_<family>", category = "self_buff", own = "<family>",
-- ranks = every rank of the family, best first, needs = fight, usable, owngone }.
-- No `stop` and no `self`: a bare /cast, which lands on you alone.

local ns = assert(MannersAPI and MannersAPI:ModuleContext("combat"), "Manners module API is missing")

-- Inner Fire, the shaman's Lightning or Water Shield, the mage's armor, the
-- warlock's Demon Skin or Armor, and Shadowguard where the client has it.
local FAMILIES = { "innerfire", "shield", "armor", "demonarmor", "shadowguard" }
local NEEDS = { "fight", "usable", "owngone" }
local LAST_SLOT = 64

local function Ranks(family)
	local out, seen = {}, {}
	for _, spell in ipairs(family.spells or {}) do
		if not spell.item then
			for _, id in ipairs(spell.ranks or {}) do
				if not seen[id] then
					seen[id] = true
					out[#out + 1] = id
				end
			end
		end
	end
	return out
end

local function AddOwnBuffs()
	local own = ns.OWN_BUFFS
	if type(own) ~= "table" or type(ns.MOMENTS) ~= "table" then return end
	for class, families in pairs(own) do
		for _, wanted in ipairs(FAMILIES) do
			for _, family in ipairs(families) do
				if family.key == wanted then
					local ranks = Ranks(family)
					local list = ns.MOMENTS[class] or {}
					ns.MOMENTS[class] = list
					local last = 0
					for _, row in ipairs(list) do last = math.max(last, row.slot or 0) end
					if #ranks > 0 and last < LAST_SLOT then
						local row = { key = "own_" .. family.key, slot = last + 1, category = "self_buff",
							own = family.key, ranks = ranks, needs = NEEDS }
						list[#list + 1] = row
						ns.MOMENT_DEFAULTS[row.key] = false
						ns.MOMENT_KEYS[#ns.MOMENT_KEYS + 1] = row.key
					end
				end
			end
		end
	end
end

AddOwnBuffs()
