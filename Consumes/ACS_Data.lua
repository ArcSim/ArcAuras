local ADDON, NS = ...

local D = {}
NS.Data = D

-- The elemental shaman lists from the Forever sims, as templates anyone can start from. Prices: copper from the
-- last scan, until the auction house gives a newer one. also: better or equal items that count for the line. n: so many
-- a pull on 2 minute bosses, long: on 4 minute ones, rounded up from what the sim uses.
D.ITEMS = {
    flask = { name = "Flask of Supreme Power", item = 13512, rule = "time", mins = 120, death = false, price = 363900,
        note = "+10.4% DPS. No cheaper flask does this; Flask of Distilled Wisdom is only mana." },
    nature = { name = "Elixir of Nature Power", item = 250343, rule = "time", mins = 30, death = true, price = 20000,
        note = "+2.4% DPS. Nothing cheaper does the same." },
    gae = { name = "Greater Arcane Elixir", item = 13454, rule = "time", mins = 60, death = true, price = 21500,
        note = "+2.4% DPS. Arcane Elixir (30 minutes) gives 1.0% less." },
    crit = { name = "Elixir of the Mongoose", item = 13452, also = { 250337, 250351, 250348, 250338 }, rule = "time",
        mins = 30, death = true, price = 11300,
        note = "+1.3% DPS for its 2% crit. Owl, Grizzly, Whale and Sages give the same crit and count too." },
    gmb = { name = "Greater Mageblood Elixir", item = 250341, rule = "time", mins = 30, death = true, price = 25500,
        note = "Mana: pays only past 2 minute fights (+0.9% DPS on 4 minute bosses)." },
    lmb = { name = "Lesser Mageblood Elixir", item = 250340, also = { 250341 }, rule = "time", mins = 30, death = true,
        price = 1600,
        note = "Mana: pays only past 2 minute fights (+0.4% DPS on 4 minute bosses). Greater Mageblood counts too." },
    food = { name = "Lobster Stew", item = 13933, also = { 13935 }, rule = "time", mins = 15, death = true, price = 1100,
        note = "+1.9% DPS. Baked Salmon is the same and counts too." },
    woil = { name = "Wizard Oil", item = 20750, also = { 20749 }, rule = "time", mins = 30, death = false, price = 10100,
        note = "+1.6% DPS. Lesser Wizard Oil gives 0.5% less. Brilliant Wizard Oil counts too." },
    lwoil = { name = "Lesser Wizard Oil", item = 20746, also = { 20750, 20749 }, rule = "time", mins = 30,
        death = false, price = 1200,
        note = "+1.1% DPS. Wizard Oil gives 0.5% more and counts too, so does Brilliant Wizard Oil." },
    bwoil = { name = "Brilliant Wizard Oil", item = 20749, rule = "time", mins = 30, death = false,
        note = "+1.5% DPS over Wizard Oil. Without an enchanter to make it, Wizard Oil is the fallback." },
    cortex = { name = "Cerebral Cortex Compound", item = 8423, rule = "time", mins = 60, death = true,
        note = "+0.3% DPS (+0.7% on 4 minute bosses). Check once: with Arcane Intellect up, use one; Intellect "
            .. "should rise by 25." },
    msb = { name = "Major Spellblasting Potion", item = 250937, rule = "pull", n = 2, long = 3, price = 19800,
        note = "+1.0% DPS. Two a pull, three on 4 minute bosses." },
    ssb = { name = "Superior Spellblasting Potion", item = 250936, also = { 250937 }, rule = "pull", n = 2, long = 0,
        price = 7000,
        note = "+0.7% DPS, two a pull on 2 minute bosses; on 4 minute ones Major Mana Potions take the potion "
            .. "cooldown. Major Spellblasting counts too." },
    -- one potion cooldown with Spellblasting: on long wipe-night bosses mana beats it for about half the gold
    mmana = { name = "Major Mana Potion", item = 13444, rule = "pull", n = 0, long = 2, price = 18600,
        note = "4 minute bosses: two a pull in place of Spellblasting and Dark Runes, the same or more DPS for about "
            .. "half the gold. Nothing on 2 minute bosses." },
    rune = { name = "Dark Rune", item = 20520, also = { 12662 }, rule = "pull", n = 0, long = 2, price = 26500,
        note = "+2.8% DPS on 4 minute bosses, two a pull; nothing on 2 minute ones. Demonic Rune counts too: farm it "
            .. "and make it the item to get." },
    -- Dense and Solid Dynamite need Engineering; these two hit the same and need no profession
    clever = { name = "SAF-T Clever Dynamite", item = 260814, rule = "pull", n = 2, long = 4, price = 22800,
        note = "+0.9% DPS. Two a pull, four on 4 minute bosses. Needs no profession." },
    ezthro = { name = "Ez-Thro Dynamite II", item = 18588, also = { 260814 }, rule = "pull", n = 2, long = 4,
        price = 1900,
        note = "+0.6% DPS. Two a pull, four on 4 minute bosses. SAF-T Clever Dynamite counts too." },
}

-- Every list is a whole raid night: one line for each job; lists differ only in the flask and the pick per job.
-- Each comes for 2 and for 4 minute bosses (C.Templates). old: its id in the first version's saved data.
D.TEMPLATES = {
    { id = "ele-kill", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Kill night", list = "Kill night",
        old = "kill",
        note = "The best of everything, for the pulls you mean to kill.",
        keys = { "flask", "nature", "gae", "crit", "gmb", "cortex", "food", "bwoil", "msb", "rune", "clever" } },
    { id = "ele-wipeflask", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Wipe night with the flask",
        list = "Wipe night with the flask", old = "wipeflask",
        note = "Everything, the cheaper pick where it loses little. The flask and oil stay on through wipes.",
        keys = { "flask", "nature", "gae", "crit", "lmb", "food", "lwoil", "ssb", "mmana", "ezthro" } },
    { id = "ele-noflask", class = "Shaman", spec = "Elemental", name = "Elemental Shaman: Wipe night without the flask",
        list = "Wipe night without the flask", old = "noflask",
        note = "Everything but the flask, the cheaper pick where it loses little.",
        keys = { "nature", "gae", "crit", "lmb", "food", "lwoil", "ssb", "mmana", "ezthro" } },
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
        how = "An enchanter makes it (Enchanting 300, formula from Rin'wosho on Yojamba Isle at Zandalar Honored). "
            .. "Bring the materials.",
        mats = { { item = 14344, n = 2, price = 27000, name = "Large Brilliant Shard" },
            { item = 4625, n = 3, price = 2300, name = "Firebloom" },
            { item = 18256, n = 1, price = 5200, name = "Imbued Vial" } } },
    [8423] = { get = "turnin",
        how = "Bloodmage Lynnore in the Blasted Lands: one per turn-in of Infallible Mind (The Basilisk's Bite "
            .. "first). Binds when picked up.",
        mats = { { item = 8394, n = 10, price = 9100, name = "Basilisk Brain" },
            { item = 8396, n = 2, price = 17600, name = "Vulture Gizzard" } } },
    [12662] = { get = "farm",
        how = "Drops from demons in Felwood, Azshara and the Blasted Lands. Binds when picked up." },
}
-- saved template lists are brought up to this (ACS_Main)
D.TEMPLATE_VERSION = 3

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
D.LIMITS = { hrs = 12, pulls = 60, deaths = 40, mins = 1440, n = 99, lines = 60, lists = 50, name = 40, also = 10,
    note = 200, cap = 99999999, each = 10 }
