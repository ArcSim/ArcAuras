-- AD_Interrupts: each class's interrupt spells, the one list for both games.
-- Kick Assist reads IT.RETAIL for its kick; the castbars ask IT.Mine for the spell whose cooldown says "your interrupt is ready".
-- Plain data and spellbook reads only.
local ADDON, NS = ...

local IT = {}
NS.Interrupts = IT

-- Per class, spec overrides by specialization ID; missing = no interrupt.
-- Demonology's Felguard stops casts with Axe Toss, not Spell Lock.
-- own: the forms your own button casts, asked before the pet's spell.
IT.RETAIL = {
    DEATHKNIGHT = { default = 47528 },
    DEMONHUNTER = { default = 183752 },
    DRUID       = { default = 106839, [102] = 78675 },
    EVOKER      = { default = 351338 },
    HUNTER      = { default = 147362, [255] = 187707 },
    MAGE        = { default = 2139 },
    MONK        = { default = 116705 },
    PALADIN     = { default = 96231 },
    PRIEST      = { [258] = 15487 },
    ROGUE       = { default = 1766 },
    SHAMAN      = { default = 57994 },
    WARLOCK     = { default = 19647, [266] = 89766, own = { 119914, 119910, 132409 } },
    WARRIOR     = { default = 6552 },
}

-- WoW Forever, first rank of each; the rank you know is found by its name.
-- Spells of one class here share a cooldown, so any one you know answers.
IT.FOREVER = {
    DRUID   = { 410176, 1238122, 16979 },  -- Skull Bash, Feral Charge, its bear form
    MAGE    = { 2139 },                    -- Counterspell
    PALADIN = { 425609 },                  -- Rebuke
    PRIEST  = { 15487 },                   -- Silence
    ROGUE   = { 1766 },                    -- Kick
    SHAMAN  = { 8042 },                    -- Earth Shock
    WARLOCK = { 19244 },                   -- Spell Lock (Felhunter)
    WARRIOR = { 6552, 72 },                -- Pummel, Shield Bash
}

-- The spell of a class and spec on retail, or nil.
function IT.Spell(class, spec)
    local d = class and IT.RETAIL[class]
    return d and ((spec and d[spec]) or d.default) or nil
end

local list = {}
local function Candidates()
    wipe(list)
    local _, class = UnitClass("player")
    if NS.IsForever == true then
        for _, id in ipairs(class and IT.FOREVER[class] or {}) do list[#list + 1] = id end
        return list
    end
    local d = class and IT.RETAIL[class]
    for _, id in ipairs(d and d.own or {}) do list[#list + 1] = id end
    list[#list + 1] = IT.Spell(class, NS.Store.CurSpecID())
    return list
end

-- The interrupt you have right now (your pet's counts), or nil. One the
-- spellbook cannot tell about stands in only when no other is known.
function IT.Mine()
    local maybe
    for _, id in ipairs(Candidates()) do
        local known = NS.Store.KnowsSpell(id)
        if known then return id end
        if known == nil then maybe = maybe or id end
    end
    return maybe
end
