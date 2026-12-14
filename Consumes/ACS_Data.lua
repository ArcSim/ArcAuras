local ADDON, NS = ...

local D = {}
NS.Data = D

-- The elemental shaman lists from the Forever sims, as templates anyone can start from. Prices: copper from the
-- last scan, until the auction house gives a newer one. also: better or equal items that count for the line. n: so many
-- a pull on 2 minute bosses, long: on 4 minute ones, rounded up from what the sim uses.
D.ITEMS = {
    flask = { name = "Flask of Supreme Power", item = 13512, rule = "time", mins = 120, death = false, price = 428995,
        note = "+10.4% DPS. No cheaper flask does this; Flask of Distilled Wisdom is only mana." },
    nature = { name = "Elixir of Nature Power", item = 250343, rule = "time", mins = 30, death = true, price = 29989,
        note = "+2.4% DPS. Nothing cheaper does the same." },
    gae = { name = "Greater Arcane Elixir", item = 13454, rule = "time", mins = 60, death = true, price = 29000,
        note = "+2.4% DPS. Arcane Elixir (30 minutes) gives 1.0% less." },
    crit = { name = "Elixir of the Mongoose", item = 13452, also = { 250337, 250351, 250348, 250338 }, rule = "time",
        mins = 30, death = true, price = 11324,
        note = "+1.3% DPS for its 2% crit. Owl, Grizzly, Whale and Sages give the same crit and count too." },
    gmb = { name = "Greater Mageblood Elixir", item = 250341, rule = "time", mins = 30, death = true, price = 37500,
        note = "Mana: nothing under a 3:30 kill, +1.2% DPS at 4:00, +2.1% to +3.0% from 4:30." },
    lmb = { name = "Lesser Mageblood Elixir", item = 250340, also = { 250341 }, rule = "time", mins = 30, death = true,
        price = 4189,
        note = "Mana: pays only past 2 minute fights (+0.4% DPS on 4 minute bosses). Greater Mageblood counts too." },
    food = { name = "Lobster Stew", item = 13933, also = { 13935 }, rule = "time", mins = 15, death = true, price = 860,
        note = "+1.9% DPS. Baked Salmon is the same and counts too." },
    woil = { name = "Wizard Oil", item = 20750, also = { 20749 }, rule = "time", mins = 30, death = false, price = 13895,
        note = "+1.6% DPS. Lesser Wizard Oil gives 0.5% less. Brilliant Wizard Oil counts too." },
    lwoil = { name = "Lesser Wizard Oil", item = 20746, also = { 20750, 20749 }, rule = "time", mins = 30,
        death = false, price = 1695,
        note = "+1.1% DPS. Wizard Oil gives 0.5% more and counts too, so does Brilliant Wizard Oil." },
    bwoil = { name = "Brilliant Wizard Oil", item = 20749, rule = "time", mins = 30, death = false,
        note = "Not in the game yet. Once it is: +1.5% DPS over Wizard Oil." },
    cortex = { name = "Cerebral Cortex Compound", item = 8423, rule = "time", mins = 60, death = true,
        note = "+0.3% DPS (+0.7% on 4 minute bosses). Check once: with Arcane Intellect up, use one; Intellect "
            .. "should rise by 25." },
    msb = { name = "Major Spellblasting Potion", item = 250937, rule = "pull", n = 2, long = 3, price = 25000,
        note = "+1.0% DPS. Two a pull, three on 4 minute bosses." },
    ssb = { name = "Superior Spellblasting Potion", item = 250936, also = { 250937 }, rule = "pull", n = 2, long = 3,
        price = 14782,
        note = "+0.7% DPS, 0.3% under Major Spellblasting. Two a pull, three on 4 minute bosses. Major Spellblasting "
            .. "counts too." },
    -- one potion cooldown with Spellblasting: on long wipe-night bosses mana beats it for about half the gold
    mmana = { name = "Major Mana Potion", item = 13444, rule = "pull", n = 0, long = 2, price = 26500,
        note = "Beats Spellblasting past a 4:15 kill: +0.8% DPS at 4:30, +2.9% at 6 minutes, +4.8% at 14. Shares the "
            .. "potion cooldown." },
    rune = { name = "Dark Rune", item = 20520, also = { 12662 }, rule = "pull", n = 0, long = 2, price = 25090,
        note = "Nothing under a 3:00 kill, +3.4% to +4.0% DPS from 4:00. Demonic Rune counts too: farm it (free); one "
            .. "shared cooldown." },
    -- Dense and Solid Dynamite need Engineering; these two hit the same and need no profession
    clever = { name = "SAF-T Clever Dynamite", item = 260814, rule = "pull", n = 2, long = 4, price = 24995,
        note = "+0.9% DPS. Two a pull, four on 4 minute bosses. Needs no profession." },
    ezthro = { name = "Ez-Thro Dynamite II", item = 18588, also = { 260814 }, rule = "pull", n = 2, long = 4,
        price = 5098,
        note = "+0.6% DPS. Two a pull, four on 4 minute bosses. SAF-T Clever Dynamite counts too." },
    purge = { name = "Potion of Elemental Purging", item = 250954, rule = "fixed", n = 5, price = 16973,
        note = "+6.4% DPS on Ancient of Decay and Well of Sorrow, about +3% on Bandalar's Treants; one lasts 5 "
            .. "minutes. Stacks with the second potion at 2:00; shares the potion cooldown." },
}

-- Every list is a whole raid night: one line for each job; lists differ only in the flask and the pick per job.
-- Each comes for 2 and for 4 minute bosses (C.Templates). old: its id in the first version's saved data.
D.TEMPLATES = {
    { id = "ele-kill", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Kill night", list = "Kill night",
        old = "kill",
        note = "Bosses that die by about 4:15 (Anara, Gharalis, Amethrax, Chillhowl, Tracker Stillwind, Kathris). Runes "
            .. "pay from a 3:00 kill, Greater Mageblood from 3:30.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "cortex", "food", "woil", "msb", "rune", "clever" } },
    -- counts: 5 minute kill (n) and 8 minute kill (long, the picker's)
    { id = "ele-long", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Long bosses",
        list = "Long bosses",
        note = "Bosses past 4:15 (Khalith, Tangleclaw, Council, Sylvestris, Nythus, Minderel, Battalion, Wild King): "
            .. "Major Mana in place of Spellblasting, +0.8% at 4:30 to +4% at 8 minutes. Counts for an 8 minute kill.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "cortex", "food", "woil", "mmana", "rune", "clever" },
        counts = { mmana = { n = 2, long = 4 }, rune = { n = 3, long = 5 }, clever = { n = 5, long = 8 } },
        notes = {
            mmana = "Four on an 8 minute kill, two on 5, in place of Spellblasting: +0.8% DPS at 4:30, +4% at 8 "
                .. "minutes.",
            rune = "Five on an 8 minute kill, three on 5. Demonic Rune counts too: farm it (free); one shared cooldown.",
            clever = "+0.9% DPS. Eight on an 8 minute kill, five on 5. Needs no profession.",
        } },
    -- counts: 11 minute kill (n) and 14 minute kill (long, the picker's)
    { id = "ele-onyxia", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Onyxia", list = "Onyxia",
        note = "Onyxia runs 11 to 14 minutes: Major Mana on every potion cooldown in place of Spellblasting (+4.6%), "
            .. "Dark Runes +3.8%. Counts for a 14 minute kill.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "cortex", "food", "woil", "mmana", "rune", "clever" },
        counts = { mmana = { n = 5, long = 7 }, rune = { n = 6, long = 7 }, clever = { n = 11, long = 14 } },
        notes = {
            mmana = "One on every potion cooldown: +4.6% DPS over Spellblasting on a 14 minute kill, +4.3% on 11.",
            rune = "+3.8% DPS on a 14 minute kill, +3.6% on 11. Demonic Rune counts too: farm it (free); one shared "
                .. "cooldown.",
            clever = "Fourteen on a 14 minute kill, eleven on 11. Needs no profession.",
        } },
    -- counts: Well of Sorrow (n) and Ancient of Decay (long, the picker's)
    { id = "ele-elebosses", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Elemental bosses",
        list = "Elemental bosses",
        note = "Ancient of Decay, Well of Sorrow and Bandalar's Treants: a Potion of Elemental Purging at the pull (it "
            .. "lasts 5 minutes). At 2:00 Major Mana on Ancient of Decay and Bandalar, Major Spellblasting on Well of "
            .. "Sorrow and Old Gloomlurker. Counts for Ancient of Decay.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "cortex", "food", "woil", "purge", "msb", "mmana", "rune",
            "clever" },
        counts = { msb = { n = 1, long = 0 }, mmana = { n = 0, long = 2 }, rune = { n = 2, long = 3 },
            clever = { n = 4, long = 5 } },
        notes = {
            msb = "One at 2:00 on Well of Sorrow and Old Gloomlurker, once the potion cooldown is back; it stacks with "
                .. "Purging.",
            mmana = "Two on Ancient of Decay and Bandalar, from 2:00 in place of Spellblasting: +1.2% DPS on a 4:33 "
                .. "kill.",
            clever = "+0.9% DPS. Five on Ancient of Decay, four on Well of Sorrow. Needs no profession.",
        } },
    { id = "ele-wipeflask", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Wipe night with the flask",
        list = "Wipe night with the flask", old = "wipeflask",
        note = "Damage potions every pull; Superior is 0.3% under Major. Greater Mageblood keeps the mana up on long "
            .. "bosses (+0.8%). Flask and oil stay on through wipes. Runes: farmed.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "food", "woil", "ssb", "rune", "ezthro" } },
    { id = "ele-noflask", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Wipe night without the flask",
        list = "Wipe night without the flask", old = "noflask",
        note = "No flask. Damage potions every pull; Superior is 0.3% under Major. Greater Mageblood keeps the mana up "
            .. "on long bosses (+0.9%). The oil stays on through wipes. Runes: farmed.",
        keys = { "nature", "gae", "crit", "gmb", "food", "woil", "ssb", "rune", "ezthro" } },
}

-- What stacks, by item id, filled by ACS_Templates: cd (a cooldown several items share) with secs and own (an item's
-- own longer one), slot (buffs that do not stack together) with slotAlso and proof (3 seen in game, 2 the game's own
-- text, 1 listed by players, 0 assumed).
D.STACK = {}

-- Items the auction house does not sell, and how they are got instead: an enchanter makes it, a quest turns
-- materials into it, or it is farmed (binds when picked up). mats: what one takes, with the last scan price in
-- copper until the auction house gives a newer one.
D.GET = {
    [20749] = { get = "craft",
        how = "Not in the game yet: its formula needs Zandalar Honored, and only Zul'Gurub gives Zandalar "
            .. "reputation. Once it is, an enchanter makes it (Enchanting 300) from these materials.",
        mats = { { item = 14344, n = 2, price = 27000, name = "Large Brilliant Shard" },
            { item = 4625, n = 3, price = 2300, name = "Firebloom" },
            { item = 18256, n = 1, price = 5200, name = "Imbued Vial" } } },
    [8423] = { get = "turnin",
        how = "Bloodmage Lynnore in the Blasted Lands: one per turn-in of Infallible Mind (The Basilisk's Bite "
            .. "first). Binds when picked up.",
        mats = { { item = 8394, n = 10, price = 7700, name = "Basilisk Brain" },
            { item = 8396, n = 2, price = 16500, name = "Vulture Gizzard" } } },
    [12662] = { get = "farm",
        how = "Drops from demons in Felwood, Azshara and the Blasted Lands. Binds when picked up." },
}
-- Items that go on several times before they are gone: how many charges a new one holds, for every such item.
D.CHARGES = {}
for n, ids in pairs({
    [2] = { 224893, 227286 },
    [3] = { 4546, 15723, 15778, 20387, 21267, 21325, 23379, 191272, 226856 },
    [4] = { 12906 },
    [5] = { 1187, 1262, 1402, 1851, 4376, 4386, 4388, 5880, 7667, 10831, 11582, 12300, 12323, 12815, 15875, 20397,
        20398, 20399, 20409, 20410, 20411, 20413, 20414, 20744, 20745, 20746, 20747, 20748, 20749, 20750, 23163, 224806,
        228980, 232611, 274918, 275633, 275688, 278194, 287979 },
    [6] = { 279395 },
    [8] = { 4403, 260802 },
    [10] = { 1191, 3251, 4381, 15736, 15826, 18637, 21813, 21829, 21833 },
    [20] = { 16991, 18149, 18150 },
    [88] = { 21713 },
}) do
    for _, id in ipairs(ids) do D.CHARGES[id] = n end
end

-- saved template lists are brought up to this (ACS_Main)
D.TEMPLATE_VERSION = 14

-- The lists for any class also show under each class they fit, after its own: a player looks under their class
-- first. A list for any class not named here shows under Any alone.
local ALL = { Druid = true, Hunter = true, Mage = true, Paladin = true, Priest = true, Rogue = true, Shaman = true,
    Warlock = true, Warrior = true }
D.SHARED_FOR = {
    ["any-protection-and-utility-utility-carry-list"] = ALL,
    ["any-melee-and-tanks-melee-guild-raid-list"] = { Druid = true, Hunter = true, Paladin = true, Rogue = true,
        Shaman = true, Warrior = true },
    ["any-casters-and-healers-caster-guild-raid-list"] = { Druid = true, Mage = true, Paladin = true, Priest = true,
        Shaman = true, Warlock = true },
}

D.PRICE_FROM = "last known price"
D.FIRST_LIST = "Raid night"
D.LASTS = { 15, 30, 60, 120 }
D.DEFAULTS = { hrs = 3, pulls = 10, deaths = 6, tab = "Checklist" }
D.LIMITS = { hrs = 12, pulls = 60, deaths = 40, mins = 1440, n = 9999, lines = 60, lists = 50, name = 40, also = 10,
    note = 200, cap = 99999999, each = 10 }
