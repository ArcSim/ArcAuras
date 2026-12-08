-- GENERATED from the class data files. Never hand-edit.
local ADDON, NS = ...

local D = NS.Data
local I, G, T, S = D.ITEMS, D.GET, D.TEMPLATES, D.STACK

I["3387"] = { name = "Limited Invulnerability Potion", item = 3387, rule = "fixed", n = 10, note = "immune to physical attacks for 6 sec", price = 16987 }
I["3824"] = { name = "Shadow Oil", item = 3824, rule = "time", mins = 30, death = false, note = "15% chance of a Shadow Bolt on hit, scales with spell power", price = 4490 }
I["3826"] = { name = "Troll's Blood Elixir", item = 3826, rule = "time", mins = 60, death = true, note = "12 health every 5 sec, a small extra", price = 921 }
I["3829"] = { name = "Frost Oil", item = 3829, rule = "time", mins = 30, death = false, note = "10% chance of a Frostbolt on hit; Shadow Oil is the other pick", price = 3649 }
I["4392"] = { name = "Advanced Target Dummy", item = 4392, rule = "fixed", n = 5, note = "pulls nearby enemies for 15 sec", price = 6479, prof = "Engineering" }
I["5342"] = { name = "Raptor Punch", item = 5342, rule = "time", mins = 5, death = true, note = "MM +0.4%, Survival +0.1% (sim): 4 Intellect for 5 min, mana for MM", price = 184 }
I["5634"] = { name = "Free Action Potion", item = 5634, rule = "fixed", n = 5, note = "immune to stuns and slows for 30 sec", price = 2479 }
I["6373"] = { name = "Elixir of Fire Power", item = 6373, rule = "time", mins = 30, death = true, note = "+10 fire spell damage, stacks with Greater Arcane", price = 192 }
I["7676"] = { name = "Thistle Tea", item = 7676, rule = "pull", n = 1, long = 1, note = "100 energy, on the rune cooldown", price = 1367 }
I["8410"] = { name = "R.O.I.D.S.", item = 8410, rule = "time", mins = 60, death = true, note = "+25 Strength for 1 h; one Blasted Lands buff at a time" }
I["8411"] = { name = "Lung Juice Cocktail", item = 8411, rule = "time", mins = 60, death = true, note = "+25 Stamina for 1 h; one Blasted Lands buff at a time" }
I["8412"] = { name = "Ground Scorpok Assay", item = 8412, rule = "time", mins = 60, death = true, note = "+25 Agility for 1 h; one Blasted Lands buff at a time" }
I["8423"] = { name = "Cerebral Cortex Compound", item = 8423, rule = "time", mins = 60, death = true, note = "Ele +0.3% / +0.7%, Elehance +1.1% / +1.2%. Not yet checked beside Arcane Intellect." }
I["8424"] = { name = "Gizzard Gum", item = 8424, rule = "time", mins = 60, death = true, note = "+25 Spirit for 1 h, stacks with raid buffs (not yet checked)" }
I["8928"] = { name = "Instant Poison VI", item = 8928, rule = "time", mins = 30, death = false, note = "main hand, Asn +7.9%, Sub +2.1%, Combat +6.7% SS / +3.3% BS. 30 min or 250 charges: Assassination and Combat SS use 40-50 a 2 min boss, so reapply every 5-6 pulls", price = 399 }
I["8952"] = { name = "Roasted Quail", item = 8952, rule = "fixed", n = 10, note = "assumes a happy pet (+25% pet damage)", price = 260 }
I["9036"] = { name = "Magic Resistance Potion", item = 9036, rule = "fixed", n = 15, note = "+50 to all resistances for 3 min", price = 2694 }
I["9088"] = { name = "Gift of Arthas", item = 9088, rule = "time", mins = 30, death = true, note = "attackers can catch a disease that makes them take 8 more damage a hit", price = 10077 }
I["9155"] = { name = "Arcane Elixir", item = 9155, also = { 13454 }, rule = "time", mins = 30, death = true, note = "+20 spell damage; Greater Arcane Elixir counts too", price = 5789 }
I["9206"] = { name = "Elixir of Greater Strength", item = 9206, also = { 12451 }, rule = "time", mins = 60, death = true, note = "+25 Strength; Juju Power replaces it and counts too", price = 9535 }
I["9224"] = { name = "Potion of Demon Slaying", item = 9224, rule = "fixed", n = 10, note = "melee: +180 attack power against demons for 5 min", price = 13000 }
I["9264"] = { name = "Elixir of Shadow Power", item = 9264, rule = "time", mins = 30, death = true, note = "+40 shadow spell damage, stacks with Greater Arcane", price = 22044 }
I["10646"] = { name = "Goblin Sapper Charge", item = 10646, rule = "pull", n = 1, long = 1, note = "engineers: Asn +0.2%, Sub +0.2%, Combat +0.1% SS / +0.2% BS beside Dense Dynamite", price = 6498, prof = "Engineering" }
I["12217"] = { name = "Dragonbreath Chili", item = 12217, rule = "time", mins = 10, death = true, note = "fire breath on melee hits, scales with spell power; stacks with Well Fed", price = 5999 }
I["12404"] = { name = "Dense Sharpening Stone", item = 12404, also = { 12643 }, rule = "time", mins = 30, death = false, note = "+8 weapon damage; Dense Weightstone (maces, staves) counts too", price = 957 }
I["12451"] = { name = "Juju Power", item = 12451, rule = "time", mins = 30, death = true, note = "+30 Strength; replaces Elixir of Greater Strength" }
I["12460"] = { name = "Juju Might", item = 12460, rule = "time", mins = 10, death = true, note = "+40 attack power for 10 min; Winterfall Firewater is the buyable one" }
I["12662"] = { name = "Demonic Rune", item = 12662, also = { 20520 }, rule = "pull", n = 1, long = 2, note = "MM and BM mana (sim, lists); Dark Rune is the same effect" }
I["12820"] = { name = "Winterfall Firewater", item = 12820, also = { 246948, 12460 }, rule = "time", mins = 20, death = true, note = "+35 attack power for 20 min; Distilled Firewater is the same, Juju Might counts too", price = 9013 }
I["13442"] = { name = "Mighty Rage Potion", item = 13442, rule = "pull", n = 2, long = 3, note = "45 to 75 rage and +60 Strength for 20 sec", price = 16490 }
I["13443"] = { name = "Superior Mana Potion", item = 13443, rule = "pull", n = 1, long = 2, note = "BM / MM wipe nights: the cheaper mana potion (sim, lists)", price = 8600 }
I["13444"] = { name = "Major Mana Potion", item = 13444, rule = "pull", n = 1, long = 2, note = "1350 to 2250 mana", price = 18596 }
I["13445"] = { name = "Elixir of Greater Defense", item = 13445, rule = "time", mins = 60, death = true, note = "tanks: +450 armor; does not stack with Phalanx's armor", price = 2070 }
I["13452"] = { name = "Elixir of the Mongoose", item = 13452, rule = "time", mins = 30, death = true, note = "+25 Agility and 2% crit (only one elixir's 2% crit counts)", price = 11298 }
I["13454"] = { name = "Greater Arcane Elixir", item = 13454, rule = "time", mins = 60, death = true, note = "+35 spell damage", price = 21500 }
I["13455"] = { name = "Greater Stoneshield Potion", item = 13455, rule = "pull", n = 2, long = 3, note = "+2000 armor for 2 min, the tank potion", price = 8900 }
I["13456"] = { name = "Greater Frost Protection Potion", item = 13456, rule = "fixed", n = 5, note = "absorbs 1950 to 3250 frost damage", price = 6999 }
I["13457"] = { name = "Greater Fire Protection Potion", item = 13457, rule = "fixed", n = 5, note = "absorbs 1950 to 3250 fire damage", price = 14492 }
I["13458"] = { name = "Greater Nature Protection Potion", item = 13458, rule = "fixed", n = 5, note = "absorbs 1950 to 3250 nature damage", price = 12265 }
I["13459"] = { name = "Greater Shadow Protection Potion", item = 13459, rule = "fixed", n = 5, note = "absorbs 1950 to 3250 shadow damage", price = 11000 }
I["13461"] = { name = "Greater Arcane Protection Potion", item = 13461, rule = "fixed", n = 5, note = "absorbs 1950 to 3250 arcane damage", price = 14960 }
I["13510"] = { name = "Flask of the Titans", item = 13510, rule = "time", mins = 120, death = false, note = "+1200 health for 2 h, stays through death", price = 357964 }
I["13511"] = { name = "Flask of Distilled Wisdom", item = 13511, rule = "time", mins = 120, death = false, note = "+2000 mana for 2 h, the healers' flask", price = 354889 }
I["13512"] = { name = "Flask of Supreme Power", item = 13512, rule = "time", mins = 120, death = false, note = "+150 spell damage for 2 h, stays through death", price = 363898 }
I["13603"] = { name = "Major Spellstone", item = 13603, rule = "time", mins = 120, death = false, note = "+21 shadow damage and 2% haste on the weapon, stacks with Wizard Oil" }
I["13701"] = { name = "Major Firestone", item = 13701, rule = "time", mins = 120, death = false, note = "+21 fire damage and 2% spell crit on the weapon, stacks with Wizard Oil" }
I["13933"] = { name = "Lobster Stew", item = 13933, also = { 13935 }, rule = "time", mins = 15, death = false, note = "+28 spell damage; Baked Salmon is the same. Well Fed stays through death", price = 1095 }
I["14530"] = { name = "Heavy Runecloth Bandage", item = 14530, rule = "fixed", n = 20, note = "heals 2504 over 8 sec; needs First Aid 225", price = 1020, prof = "First Aid" }
I["18042"] = { name = "Thorium Headed Arrow", item = 18042, rule = "fixed", n = 2000, note = "the cheap arrow; 36 (Survival) to 51 (MM) a minute of combat", price = 29 }
I["18284"] = { name = "Kreeg's Stout Beatdown", item = 18284, rule = "time", mins = 15, death = true, note = "+25 Spirit, -5 Intellect; stacks with Well Fed", price = 1500 }
I["18588"] = { name = "Ez-Thro Dynamite II", item = 18588, also = { 260814 }, rule = "pull", n = 2, long = 4, note = "213 to 287 fire damage, anyone can use it; SAF-T Clever counts too", price = 1900 }
I["18641"] = { name = "Dense Dynamite", item = 18641, rule = "pull", n = 2, long = 4, note = "engineers: the same damage as SAF-T Clever Dynamite for 0.27g", price = 2696, prof = "Engineering" }
I["20520"] = { name = "Dark Rune", item = 20520, also = { 12662 }, rule = "pull", n = 0, long = 2, note = "900 to 1500 mana, its own cooldown beside potions; Demonic Rune counts too", price = 26499 }
I["20746"] = { name = "Lesser Wizard Oil", item = 20746, also = { 20750, 20749 }, rule = "time", mins = 30, death = false, note = "+16 spell damage; Wizard Oil counts too", price = 1228 }
I["20747"] = { name = "Lesser Mana Oil", item = 20747, rule = "time", mins = 30, death = false, note = "10 mana every 5 sec and +20 healing; beats Wizard Oil for healers", price = 1743 }
I["20748"] = { name = "Brilliant Mana Oil", item = 20748, rule = "time", mins = 30, death = false, note = "15 mana every 5 sec and +30 healing" }
I["20749"] = { name = "Brilliant Wizard Oil", item = 20749, rule = "time", mins = 30, death = false, note = "Ele +1.5% over Wizard Oil, Elehance +2.7%, Melee Ele +3.2% (4 min), Enh +1.1% / +1.3% on the swap weapon." }
I["20750"] = { name = "Wizard Oil", item = 20750, also = { 20749 }, rule = "time", mins = 30, death = false, note = "+24 spell damage; Brilliant Wizard Oil counts too", price = 10093 }
I["20844"] = { name = "Deadly Poison V", item = 20844, rule = "time", mins = 30, death = false, note = "off hand, Asn +21.9%, Sub +6.1%, Combat +12.6% SS / +8.0% BS. 30 min or 240 charges: Assassination uses ~48 a 2 min boss, so reapply every 5 pulls", price = 600 }
I["21151"] = { name = "Rumsey Rum Black Label", item = 21151, rule = "time", mins = 15, death = true, note = "+15 Stamina, stacks with Well Fed", price = 938 }
I["21546"] = { name = "Elixir of Holy Power", item = 21546, rule = "time", mins = 30, death = true, note = "+40 holy spell damage (Forever's rework of Greater Firepower)", price = 10959 }
I["247755"] = { name = "Elixir of Minor Force", item = 247755, rule = "time", mins = 30, death = true, note = "+1 physical damage a hit, cheap", price = 97 }
I["249870"] = { name = "Sage's Tea", item = 249870, rule = "time", mins = 15, death = false, note = "+44 healing for healers. Well Fed stays through death", price = 3500 }
I["250067"] = { name = "Bat Hachee", item = 250067, rule = "time", mins = 15, death = false, note = "Enh +0.9% / +0.9%. Well Fed stays through death.", price = 1568 }
I["250069"] = { name = "Flank au Poivre", item = 250069, also = { 250072 }, rule = "time", mins = 15, death = false, note = "+20 Agility; Swiftstrike Steak is the same. Well Fed stays through death", price = 1399 }
I["250070"] = { name = "Bear Bruscitti", item = 250070, also = { 20452, 250071 }, rule = "time", mins = 15, death = false, note = "+20 Strength; Smoked Desert Dumplings and Steaming Stag Steak are the same. Well Fed stays through death", price = 1711 }
I["250072"] = { name = "Swiftstrike Steak", item = 250072, rule = "time", mins = 15, death = false, note = "Asn +1.2%, Sub +1.2%, Combat +1.2% SS / +1.2% BS (sim, 2 min boss)", price = 2055 }
I["250081"] = { name = "Clam Linguine", item = 250081, also = { 250068 }, rule = "time", mins = 15, death = false, note = "+20 Stamina; Savory Turtle Stew is the same. Well Fed stays through death", price = 1244 }
I["250329"] = { name = "Elixir of the Phalanx", item = 250329, rule = "time", mins = 30, death = true, note = "+400 health and +500 armor", price = 19950 }
I["250333"] = { name = "Greater Cleric's Elixir", item = 250333, rule = "time", mins = 30, death = true, note = "+40 healing, the only elixir that adds healing", price = 19986 }
I["250335"] = { name = "Elixir of Greater Fortitude", item = 250335, also = { 250329 }, rule = "time", mins = 30, death = true, note = "+400 health; Elixir of the Phalanx counts too", price = 19900 }
I["250337"] = { name = "Elixir of the Owl", item = 250337, rule = "time", mins = 30, death = true, note = "only its 2% crit counts (Arcane Intellect overwrites its Intellect); Mongoose, Grizzly, Whale or Sages give the same crit", price = 31019 }
I["250340"] = { name = "Lesser Mageblood Elixir", item = 250340, also = { 250341 }, rule = "time", mins = 30, death = true, note = "6 mana every 5 sec; Greater Mageblood counts too", price = 1636 }
I["250341"] = { name = "Greater Mageblood Elixir", item = 250341, rule = "time", mins = 30, death = true, note = "20 mana every 5 sec", price = 25477 }
I["250343"] = { name = "Elixir of Nature Power", item = 250343, rule = "time", mins = 30, death = true, note = "+40 nature spell damage, stacks with Greater Arcane", price = 19998 }
I["250348"] = { name = "Elixir of the Whale", item = 250348, also = { 250338 }, rule = "time", mins = 30, death = true, note = "+25 Spirit and 2% crit; Elixir of Sages is the same, any 2% crit elixir gives the crit", price = 24968 }
I["250351"] = { name = "Elixir of the Grizzly", item = 250351, rule = "time", mins = 30, death = true, note = "+25 Strength and 2% crit (overrides Juju Power)", price = 22037 }
I["250936"] = { name = "Superior Spellblasting Potion", item = 250936, also = { 250937 }, rule = "pull", n = 2, long = 3, note = "+33 spell damage for 30 sec; Major counts too", price = 7000 }
I["250937"] = { name = "Major Spellblasting Potion", item = 250937, rule = "pull", n = 2, long = 3, note = "+47 spell damage for 30 sec, on every potion cooldown", price = 19799 }
I["250941"] = { name = "Greater Frenzy Potion", item = 250941, rule = "pull", n = 2, long = 3, note = "-0.3% against Major Frenzy (sim)", price = 8342 }
I["250943"] = { name = "Major Frenzy Potion", item = 250943, rule = "pull", n = 2, long = 3, note = "Survival +0.6%, BM +0.5% (sim); MM loses 2.6% with it: it takes the mana potion's cooldown", price = 29857 }
I["250954"] = { name = "Potion of Elemental Purging", item = 250954, rule = "fixed", n = 15, note = "casters: +105 spell damage against elementals for 5 min", price = 13394 }
I["250955"] = { name = "Potion of Beast Slaying", item = 250955, rule = "fixed", n = 15, note = "melee: +180 attack power against beasts for 5 min", price = 4498 }
I["260814"] = { name = "SAF-T Clever Dynamite", item = 260814, rule = "pull", n = 2, long = 4, note = "340 to 460 fire damage, needs no profession", price = 22755 }
I["274274"] = { name = "Flask of Natural Aggression", item = 274274, rule = "time", mins = 120, death = false, note = "Survival Auto Weave +1.8%, BM +1.8%, MM +1.8% (sim, 2 min)" }
I["274275"] = { name = "Flask of Natural Precision", item = 274275, rule = "time", mins = 120, death = false, note = "Survival Kick Weave +1.9% (sim, 2 min); Aggression there -0.3%" }
I["274387"] = { name = "Swiftfeather Arrow", item = 274387, rule = "fixed", n = 2000, note = "+0.9% Survival, +1.4% BM, +1.7% MM over Thorium Headed Arrow (sim); 2,000 is about 40 (MM) to 56 (Survival) minutes of combat" }
I["277499"] = { name = "Scroll of Greater Cryoblast", item = 277499, rule = "pull", n = 2, long = 4, note = "448 to 568 frost damage, explosive cooldown, stand still", price = 783 }
I["277500"] = { name = "Scroll of Imbue Greater Flame", item = 277500, rule = "time", mins = 60, death = false, note = "+20 fire damage on a staff, stacks with Wizard Oil", price = 4235 }
I["277502"] = { name = "Scroll of Imbue Precision", item = 277502, rule = "time", mins = 60, death = false, note = "+1% crit on a staff, stacks with Wizard Oil", price = 1588 }

G[8410] = G[8410] or { get = "turnin", how = "Bloodmage Drazial (Blasted Lands 50.6, 14.2, level 45+): Snickerfang Jowls once, then Rage of Ages (repeatable), one each.", mats = { { item = 8391, n = 3, price = 898 }, { item = 8392, n = 2, price = 5295 }, { item = 8393, n = 1, price = 6287 } } }
G[8411] = G[8411] or { get = "turnin", how = "Bloodmage Drazial (Blasted Lands 50.6, 14.2, level 45+): A Boar's Vitality once, then Spirit of the Boar (repeatable), one each.", mats = { { item = 8392, n = 3, price = 5295 }, { item = 8393, n = 2, price = 6287 }, { item = 8394, n = 1, price = 9080 } } }
G[8412] = G[8412] or { get = "turnin", how = "Bloodmage Drazial (Blasted Lands 50.6, 14.2, level 45+): The Decisive Striker once, then Salt of the Scorpok (repeatable), one each.", mats = { { item = 8393, n = 3, price = 6287 }, { item = 8396, n = 2, price = 17579 }, { item = 8392, n = 1, price = 5295 } } }
G[8424] = G[8424] or { get = "turnin", how = "Bloodmage Lynnore (Blasted Lands 50.6, 14.3, level 45+): Vulture's Vigor once, then Spiritual Domination (repeatable), one each.", mats = { { item = 8396, n = 10, price = 17579 }, { item = 8391, n = 2, price = 898 } } }
G[8928] = G[8928] or { get = "craft", how = "Rogue Poisons skill (trainer recipe): 4 Dust of Deterioration (vendor) + 1 Crystal Vial; Alterac Valley's reagent vendors (Kurdrum Barleybeard, Yaelika Farclaw) sell it too. Main hand", mats = { { item = 8924, n = 4, price = 100 }, { item = 8925, n = 1, price = 478 } } }
G[12451] = G[12451] or { get = "turnin", how = "Witch Doctor Mau'ari, Everlook (Winterspring 61.9, 38.3), level 55+: Winterfall E'ko, one Juju Power each (repeatable).", mats = { { item = 12431, n = 1, price = 15030 } } }
G[12460] = G[12460] or { get = "turnin", how = "Witch Doctor Mau'ari, Everlook (Winterspring 61.9, 38.3), level 55+: Frostmaul E'ko, one Juju Might each (repeatable).", mats = { { item = 12436, n = 1, price = 32000 } } }
G[13603] = G[13603] or { get = "craft", how = "The warlock makes it with a Soul Shard (Create Spellstone). Binds when picked up." }
G[13701] = G[13701] or { get = "craft", how = "The warlock makes it with a Soul Shard (Create Firestone). Binds when picked up." }
G[20748] = G[20748] or { get = "craft", how = "An enchanter makes it (Enchanting 300; Formula: Brilliant Mana Oil from Rin'wosho the Trader, Yojamba Isle, Zandalar Tribe): bring the materials. Not seen on the AH.", mats = { { item = 14344, n = 2, price = 27000 }, { item = 8831, n = 3, price = 821 }, { item = 18256, n = 1, price = 5199 } } }
G[20844] = G[20844] or { get = "craft", how = "Rogue Poisons skill (trainer recipe): 7 Deathweed + 1 Crystal Vial; Alterac Valley's reagent vendors (Kurdrum Barleybeard, Yaelika Farclaw) sell it too. Off hand", mats = { { item = 5173, n = 7, price = 50 }, { item = 8925, n = 1, price = 478 } } }
G[274274] = G[274274] or { get = "craft", how = "Alchemy 300, Recipe: Flask of Natural Aggression (274278). +30 Stamina; the 2% crit only in Mount Hyjal, Hyjal Summit and the Barrow Deeps", mats = { { item = 248822, n = 1, price = 92472 }, { item = 248821, n = 18, price = 4899 }, { item = 13465, n = 6, price = 1786 }, { item = 18256, n = 1, price = 5199 } } }
G[274275] = G[274275] or { get = "craft", how = "Alchemy 300, Recipe: Flask of Natural Precision (274279). +30 Stamina; the 2% less dodge / parry only in Mount Hyjal, Hyjal Summit and the Barrow Deeps", mats = { { item = 248822, n = 1, price = 92472 }, { item = 248823, n = 12, price = 4900 }, { item = 13463, n = 9, price = 5097 }, { item = 18256, n = 1, price = 5199 } } }
G[274387] = G[274387] or { get = "craft", how = "Engineering 300, Schematic: Swiftfeather Arrow (274389): 8 Heavy Thorium Bar, 5 Light Feather and 1 Elemental Air for 200; anyone can shoot them", mats = { { item = 251291, n = 0.04, price = 3499 }, { item = 17056, n = 0.025, price = 930 }, { item = 7069, n = 0.005, price = 4599 } } }

S[3387] = { cd = "Potion", secs = 120 }
S[3824] = { slot = "Weapon oil / stone", proof = 0 }
S[3829] = { slot = "Weapon oil / stone", proof = 0 }
S[4392] = { cd = "Rune, Thistle Tea, Target Dummy", secs = 120 }
S[5634] = { cd = "Potion", secs = 120 }
S[7676] = { cd = "Rune, Thistle Tea, Target Dummy", secs = 120, own = 300 }
S[8410] = { cd = "Blasted Lands buff", secs = 3600, slot = "Blasted Lands buff", proof = 1 }
S[8411] = { cd = "Blasted Lands buff", secs = 3600, slot = "Blasted Lands buff", proof = 1 }
S[8412] = { cd = "Blasted Lands buff", secs = 3600, slot = "Blasted Lands buff", proof = 1 }
S[8423] = { cd = "Blasted Lands buff", secs = 3600, slot = "Blasted Lands buff", proof = 1 }
S[8424] = { cd = "Blasted Lands buff", secs = 3600, slot = "Blasted Lands buff", proof = 1 }
S[8928] = { slot = "Weapon imbue: main hand", proof = 0 }
S[9036] = { cd = "Potion", secs = 120 }
S[9155] = { slot = "Elixir spell damage", proof = 1 }
S[9206] = { slot = "Strength (elixir / Juju)", proof = 3 }
S[9224] = { cd = "Potion", secs = 120 }
S[10646] = { cd = "Explosive", secs = 60, own = 300 }
S[12404] = { slot = "Weapon oil / stone", proof = 0 }
S[12451] = { cd = "Juju Power (own cooldown)", secs = 60, slot = "Strength (elixir / Juju)", proof = 3 }
S[12460] = { cd = "Juju Might (own cooldown)", secs = 60, slot = "Attack power juju", proof = 0 }
S[12662] = { cd = "Rune, Thistle Tea, Target Dummy", secs = 120 }
S[12820] = { cd = "Winterfall Firewater (own cooldown)", secs = 60, slot = "Attack power juju", proof = 0 }
S[13442] = { cd = "Potion", secs = 120 }
S[13443] = { cd = "Potion", secs = 120 }
S[13444] = { cd = "Potion", secs = 120 }
S[13445] = { slot = "Elixir armor", proof = 1 }
S[13452] = { slot = "Elixir crit 2%", proof = 3 }
S[13454] = { slot = "Elixir spell damage", proof = 1 }
S[13455] = { cd = "Potion", secs = 120 }
S[13456] = { cd = "Potion", secs = 120 }
S[13457] = { cd = "Potion", secs = 120 }
S[13458] = { cd = "Potion", secs = 120 }
S[13459] = { cd = "Potion", secs = 120 }
S[13461] = { cd = "Potion", secs = 120 }
S[13510] = { slot = "Flask", proof = 2 }
S[13511] = { slot = "Flask", proof = 2 }
S[13512] = { slot = "Flask", proof = 2 }
S[13603] = { slot = "Weapon imbue: main hand", proof = 0 }
S[13701] = { slot = "Weapon imbue: main hand", proof = 0 }
S[13933] = { slot = "Well Fed", proof = 0 }
S[14530] = { cd = "Bandage (Recently Bandaged)", secs = 60 }
S[18588] = { cd = "Explosive", secs = 60 }
S[18641] = { cd = "Explosive", secs = 60 }
S[20520] = { cd = "Rune, Thistle Tea, Target Dummy", secs = 120 }
S[20746] = { slot = "Weapon oil / stone", proof = 0 }
S[20747] = { slot = "Weapon oil / stone", proof = 0 }
S[20748] = { slot = "Weapon oil / stone", proof = 0 }
S[20749] = { slot = "Weapon oil / stone", proof = 0 }
S[20750] = { slot = "Weapon oil / stone", proof = 0 }
S[20844] = { slot = "Weapon imbue: off hand", proof = 0 }
S[249870] = { slot = "Well Fed", proof = 0 }
S[250067] = { slot = "Well Fed", proof = 0 }
S[250069] = { slot = "Well Fed", proof = 0 }
S[250070] = { slot = "Well Fed", proof = 0 }
S[250072] = { slot = "Well Fed", proof = 0 }
S[250081] = { slot = "Well Fed", proof = 0 }
S[250329] = { slot = "Elixir health", slotAlso = { "Elixir armor" }, proof = 1 }
S[250335] = { slot = "Elixir health", proof = 1 }
S[250337] = { slot = "Elixir crit 2%", proof = 3 }
S[250340] = { slot = "Elixir mana regen", proof = 1 }
S[250341] = { slot = "Elixir mana regen", proof = 1 }
S[250348] = { slot = "Elixir crit 2%", proof = 3 }
S[250351] = { slot = "Elixir crit 2%", slotAlso = { "Strength (elixir / Juju)" }, proof = 3 }
S[250936] = { cd = "Potion", secs = 120 }
S[250937] = { cd = "Potion", secs = 120 }
S[250941] = { cd = "Potion", secs = 120 }
S[250943] = { cd = "Potion", secs = 120 }
S[250954] = { cd = "Potion", secs = 120 }
S[250955] = { cd = "Potion", secs = 120 }
S[260814] = { cd = "Explosive", secs = 60 }
S[274274] = { slot = "Flask", proof = 0 }
S[274275] = { slot = "Flask", proof = 0 }
S[277499] = { cd = "Explosive", secs = 60 }
S[277500] = { slot = "Weapon imbue: main hand", proof = 0 }
S[277502] = { slot = "Weapon imbue: main hand", proof = 0 }

T[#T + 1] = { id = "druid-feral-cat-cat-kill-night", class = "Druid", spec = "Feral (cat)", name = "Feral (cat): Kill night", list = "Cat Kill night", note = "Every consumable for a boss you mean to kill. No flask for cats. Engineers add Goblin Sapper Charge.", keys = { "13452", "12451", "12460", "250341", "250329", "8412", "18284", "250069", "12217", "12404", "13442", "7676", "260814" } }
T[#T + 1] = { id = "druid-feral-cat-cat-wipe-night", class = "Druid", spec = "Feral (cat)", name = "Feral (cat): Wipe night", list = "Cat Wipe night", note = "The buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "13452", "9206", "12820", "250069", "12404", "13442", "7676", "18588" } }
T[#T + 1] = { id = "druid-feral-bear-bear-kill-night", class = "Druid", spec = "Feral (bear)", name = "Feral (bear): Kill night", list = "Bear Kill night", note = "Every consumable for a boss you mean to kill. Flask of Natural Precision has no known source yet, so Titans.", keys = { "13510", "12451", "13452", "12460", "250329", "9088", "247755", "250341", "8411", "21151", "250081", "12217", "12404", "13455" } }
T[#T + 1] = { id = "druid-feral-bear-bear-wipe-night", class = "Druid", spec = "Feral (bear)", name = "Feral (bear): Wipe night", list = "Bear Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9206", "13452", "12820", "250329", "9088", "250081", "12404", "13455" } }
T[#T + 1] = { id = "druid-balance-balance-kill-night", class = "Druid", spec = "Balance", name = "Balance: Kill night", list = "Balance Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "250343", "250337", "250341", "13933", "20750", "250937", "13444", "20520" } }
T[#T + 1] = { id = "druid-balance-balance-wipe-night", class = "Druid", spec = "Balance", name = "Balance: Wipe night", list = "Balance Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "250343", "250337", "250340", "13933", "20746", "250936", "13444", "20520" } }
T[#T + 1] = { id = "druid-restoration-resto-raid-night", class = "Druid", spec = "Restoration", name = "Restoration: Raid night", list = "Resto Raid night", note = "The raid checklist, Cerebral Cortex Compound left out (Intellect).", keys = { "13444", "20520", "13511", "250341", "20747", "8424", "18284", "249870", "250333", "250348", "250329", "3826" } }
T[#T + 1] = { id = "druid-restoration-resto-wipe-night", class = "Druid", spec = "Restoration", name = "Restoration: Wipe night", list = "Resto Wipe night", note = "No flask; the checklist's first items; the rest can be skipped.", keys = { "13444", "20520", "250341", "20747", "18284", "249870", "250333", "250348" } }
T[#T + 1] = { id = "hunter-survival-sv-kill-night", class = "Hunter", spec = "Survival", name = "Survival Auto Weave: Kill night", list = "SV Kill night", note = "2H Auto Weave 1329 / 1242 DPS (2 / 4 min boss); no explosive: a throw loses on Auto Weave; engineers add Goblin Sapper Charge (+0.6%)", keys = { "274274", "13452", "8412", "12460", "12451", "250069", "12217", "12404", "250943", "274387", "8952" } }
T[#T + 1] = { id = "hunter-survival-sv-kick-kill-night", class = "Hunter", spec = "Survival", name = "Survival Kick Weave / Pure Melee: Kill night", list = "SV Kick Kill night", note = "DW Kick Weave 1181 / 1104 DPS; stones on both hands", keys = { "274275", "13452", "8412", "12460", "12451", "250069", "12217", "12404", "250943", "260814", "274387", "8952" } }
T[#T + 1] = { id = "hunter-survival-sv-wipe-night", class = "Hunter", spec = "Survival", name = "Survival: Wipe night", list = "SV Wipe night", note = "2H Auto Weave 1275 / 1191 DPS; nothing a death takes that costs much", keys = { "274274", "13452", "12820", "250069", "12404", "250941", "18042", "8952" } }
T[#T + 1] = { id = "hunter-beast-mastery-bm-kill-night", class = "Hunter", spec = "Beast Mastery", name = "Beast Mastery: Kill night", list = "BM Kill night", note = "BM Turret 1043 / 1011 DPS; the mana potion and Mageblood carry long fights", keys = { "274274", "13452", "250341", "8412", "12460", "250069", "250943", "13444", "12662", "260814", "274387", "8952" } }
T[#T + 1] = { id = "hunter-beast-mastery-bm-wipe-night", class = "Hunter", spec = "Beast Mastery", name = "Beast Mastery: Wipe night", list = "BM Wipe night", note = "BM Turret 988 / 912 DPS; a Dark Rune adds +1.8% / +4.7%", keys = { "274274", "13452", "250340", "250069", "250941", "13443", "18588", "18042", "8952" } }
T[#T + 1] = { id = "hunter-marksmanship-mm-kill-night", class = "Hunter", spec = "Marksmanship", name = "Marksmanship: Kill night", list = "MM Kill night", note = "MM Turret 1096 / 1052 DPS; mana first: no Frenzy Potion", keys = { "274274", "13452", "250341", "8412", "12460", "250069", "13444", "12662", "260814", "5342", "274387", "8952" } }
T[#T + 1] = { id = "hunter-marksmanship-mm-wipe-night", class = "Hunter", spec = "Marksmanship", name = "Marksmanship: Wipe night", list = "MM Wipe night", note = "MM Turret 1011 / 898 DPS; a Dark Rune adds +3.4% / +6.8%", keys = { "274274", "13452", "250340", "250069", "13443", "18588", "5342", "18042", "8952" } }
T[#T + 1] = { id = "mage-fire-fire-kill-night", class = "Mage", spec = "Fire", name = "Fire: Kill night", list = "Fire Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "6373", "250337", "250341", "250335", "13933", "20750", "277500", "250937", "13444", "20520", "277499" } }
T[#T + 1] = { id = "mage-fire-fire-wipe-night", class = "Mage", spec = "Fire", name = "Fire: Wipe night", list = "Fire Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "6373", "250337", "250340", "13933", "20746", "277500", "250936", "13444", "20520", "277499" } }
T[#T + 1] = { id = "mage-arcane-arcane-kill-night", class = "Mage", spec = "Arcane", name = "Arcane: Kill night", list = "Arcane Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "250337", "250341", "250335", "13933", "20750", "277502", "250937", "13444", "20520", "277499" } }
T[#T + 1] = { id = "mage-arcane-arcane-wipe-night", class = "Mage", spec = "Arcane", name = "Arcane: Wipe night", list = "Arcane Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "250337", "250340", "13933", "20746", "277502", "250936", "13444", "20520", "277499" } }
T[#T + 1] = { id = "mage-frost-frost-kill-night", class = "Mage", spec = "Frost", name = "Frost: Kill night", list = "Frost Kill night", note = "Every consumable for a boss you mean to kill. Elixir of Frost Power is not on the auction house.", keys = { "13512", "13454", "250337", "250341", "250335", "13933", "20750", "277502", "250937", "13444", "20520", "277499" } }
T[#T + 1] = { id = "mage-frost-frost-wipe-night", class = "Mage", spec = "Frost", name = "Frost: Wipe night", list = "Frost Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "250337", "250340", "13933", "20746", "277502", "250936", "13444", "20520", "277499" } }
T[#T + 1] = { id = "paladin-retribution-ret-kill-night", class = "Paladin", spec = "Retribution", name = "Retribution: Kill night", list = "Ret Kill night", note = "Every consumable for a boss you mean to kill. Shadow Oil for one target; Wizard Oil for AoE.", keys = { "13512", "21546", "13454", "250351", "250329", "12460", "8410", "21151", "13933", "12217", "3824", "250937", "20520" } }
T[#T + 1] = { id = "paladin-retribution-ret-wipe-night", class = "Paladin", spec = "Retribution", name = "Retribution: Wipe night", list = "Ret Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "21546", "9155", "250351", "12820", "13933", "3824", "250936", "20520" } }
T[#T + 1] = { id = "paladin-holy-holy-pala-raid-night", class = "Paladin", spec = "Holy", name = "Holy: Raid night", list = "Holy Pala Raid night", note = "Every consumable for a raid.", keys = { "13511", "250333", "250341", "250337", "20747", "249870", "13444", "20520" } }
T[#T + 1] = { id = "paladin-holy-holy-pala-wipe-night", class = "Paladin", spec = "Holy", name = "Holy: Wipe night", list = "Holy Pala Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "250333", "250341", "20747", "249870", "13444", "20520" } }
T[#T + 1] = { id = "paladin-protection-prot-pala-kill-night", class = "Paladin", spec = "Protection", name = "Protection: Kill night", list = "Prot Pala Kill night", note = "Every consumable for a boss you mean to kill. Flask of Natural Precision has no known source yet, so Titans.", keys = { "13510", "13454", "21546", "12451", "13452", "250329", "9088", "250341", "8411", "21151", "250081", "12217", "3829", "13455", "20520" } }
T[#T + 1] = { id = "paladin-protection-prot-pala-wipe-night", class = "Paladin", spec = "Protection", name = "Protection: Wipe night", list = "Prot Pala Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "21546", "9206", "13452", "250329", "9088", "250340", "250081", "3829", "13455", "20520" } }
T[#T + 1] = { id = "priest-shadow-shadow-kill-night", class = "Priest", spec = "Shadow", name = "Shadow: Kill night", list = "Shadow Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "9264", "250337", "250341", "250335", "13933", "20750", "250937", "13444", "20520" } }
T[#T + 1] = { id = "priest-shadow-shadow-wipe-night", class = "Priest", spec = "Shadow", name = "Shadow: Wipe night", list = "Shadow Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "9264", "250337", "250340", "13933", "20746", "250936", "13444", "20520" } }
T[#T + 1] = { id = "priest-holy-holy-raid-night", class = "Priest", spec = "Holy", name = "Holy: Raid night", list = "Holy Raid night", note = "The mana list. Greater Cleric's Elixir and Sage's Tea for Discipline. Runn Tum Tuber gives Intellect, which Arcane Intellect may overwrite.", keys = { "13511", "250333", "250341", "249870", "20748", "13444", "20520" } }
T[#T + 1] = { id = "priest-holy-holy-wipe-night", class = "Priest", spec = "Holy", name = "Holy: Wipe night", list = "Holy Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly. Lesser Mana Oil needs no enchanter.", keys = { "250333", "250341", "249870", "20747", "13444", "20520" } }
T[#T + 1] = { id = "priest-discipline-disc-raid-night", class = "Priest", spec = "Discipline", name = "Discipline: Raid night", list = "Disc Raid night", note = "Every consumable for a raid.", keys = { "13511", "250333", "250341", "250348", "249870", "20747", "18284", "13444", "20520" } }
T[#T + 1] = { id = "priest-discipline-disc-wipe-night", class = "Priest", spec = "Discipline", name = "Discipline: Wipe night", list = "Disc Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "250333", "250341", "249870", "20747", "13444", "20520" } }
T[#T + 1] = { id = "rogue-assassination-asn-kill-night", class = "Rogue", spec = "Assassination", name = "Assassination: Kill night", list = "Asn Kill night", note = "1130 / 1094 DPS (2 / 4 min boss), no profession needed; Juju Power over Elixir of Ferocity (+0.4%)", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-assassination-asn-kill-night-flask", class = "Rogue", spec = "Assassination", name = "Assassination: Kill night with flask", list = "Asn Kill night + flask", note = "1146 / 1110 DPS; Flask of Natural Precision adds +1.4%, only from an alchemist with its recipe", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217", "274275" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-assassination-asn-kill-night-eng", class = "Rogue", spec = "Assassination", name = "Assassination: Kill night, engineer", list = "Asn Kill night (Eng)", note = "1132 / 1096 DPS, +0.2% over the kill night; Dense Dynamite + Goblin Sapper Charge need Engineering", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "8412", "12217", "18641", "10646" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-assassination-asn-wipe-night", class = "Rogue", spec = "Assassination", name = "Assassination: Wipe night", list = "Asn Wipe night", note = "1089 / 1054 DPS, -3.7% against the kill night; cheap lines and what a death keeps (food, stones, poisons)", keys = { "250072", "7676", "12404", "13452", "12820", "8928", "20844", "18588" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-subtlety-sub-kill-night", class = "Rogue", spec = "Subtlety", name = "Subtlety: Kill night", list = "Sub Kill night", note = "1180 / 1163 DPS (2 / 4 min boss), no profession needed; Juju Power over Elixir of Ferocity (+0.4%); Undead: health feeds Touch of the Grave, so Flask of the Titans adds +0.3% (Natural Precision still wins)", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-subtlety-sub-kill-night-flask", class = "Rogue", spec = "Subtlety", name = "Subtlety: Kill night with flask", list = "Sub Kill night + flask", note = "1198 / 1181 DPS; Flask of Natural Precision adds +1.6%, only from an alchemist with its recipe", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217", "274275" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-subtlety-sub-kill-night-eng", class = "Rogue", spec = "Subtlety", name = "Subtlety: Kill night, engineer", list = "Sub Kill night (Eng)", note = "1182 / 1163 DPS, +0.2% over the kill night; Dense Dynamite + Goblin Sapper Charge need Engineering", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "8412", "12217", "18641", "10646" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-subtlety-sub-wipe-night", class = "Rogue", spec = "Subtlety", name = "Subtlety: Wipe night", list = "Sub Wipe night", note = "1132 / 1117 DPS, -4.1% against the kill night; cheap lines and what a death keeps (food, stones, poisons)", keys = { "250072", "7676", "12404", "13452", "12820", "8928", "20844", "18588" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-combat-combat-kill-night", class = "Rogue", spec = "Combat", name = "Combat: Kill night", list = "Combat Kill night", note = "Swords 1081 / 1056, Daggers 1016 / 972 DPS (2 / 4 min boss), no profession needed; Juju Power over Elixir of Ferocity (+0.4%); one list for Sword and Dagger Combat", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-combat-combat-kill-night-flask", class = "Rogue", spec = "Combat", name = "Combat: Kill night with flask", list = "Combat Kill night + flask", note = "Swords 1098 / 1073, Daggers 1030 / 987 DPS; Flask of Natural Precision adds Swords +1.5%, Daggers +1.4%, only from an alchemist with its recipe", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "260814", "8412", "12217", "274275" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-combat-combat-kill-night-eng", class = "Rogue", spec = "Combat", name = "Combat: Kill night, engineer", list = "Combat Kill night (Eng)", note = "Swords 1082 / 1057, Daggers 1018 / 973 DPS, Swords +0.1%, Daggers +0.2% over the kill night; Dense Dynamite + Goblin Sapper Charge need Engineering", keys = { "250072", "7676", "12404", "13452", "12451", "12460", "8928", "20844", "250943", "8412", "12217", "18641", "10646" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "rogue-combat-combat-wipe-night", class = "Rogue", spec = "Combat", name = "Combat: Wipe night", list = "Combat Wipe night", note = "Swords 1035 / 1012, Daggers 972 / 932 DPS, Swords -4.2%, Daggers -4.3% against the kill night; cheap lines and what a death keeps (food, stones, poisons)", keys = { "250072", "7676", "12404", "13452", "12820", "8928", "20844", "18588" }, also = { ["12404"] = {  } }, each = { ["12404"] = 2 } }
T[#T + 1] = { id = "any-melee-and-tanks-melee-guild-raid-list", class = "Any", spec = "Melee and tanks", name = "Melee and tanks: raid list", list = "Melee raid list", note = "Pick the lines for your class: Holy Power for Rets, Thistle Tea for rogues, Stoneshield, Defense and Gift of Arthas for tanks; Sapper, Dense Dynamite and the dummy need Engineering.", keys = { "13510", "13452", "12451", "12820", "21151", "250329", "250070", "10646", "18641", "12404", "13442", "250943", "21546", "8410", "3387", "5634", "14530", "4392", "9088", "12217", "13455", "13445", "7676", "13456", "13461", "13457", "13459", "13458", "9036", "9224", "250955" }, counts = { ["3387"] = { n = 10 }, ["4392"] = { n = 5 }, ["5634"] = { n = 5 }, ["7676"] = { n = 20 }, ["8410"] = { n = 1 }, ["9036"] = { n = 15 }, ["9088"] = { n = 20 }, ["9224"] = { n = 10 }, ["10646"] = { n = 20 }, ["12217"] = { n = 25 }, ["12404"] = { n = 40 }, ["12451"] = { n = 20 }, ["12820"] = { n = 20 }, ["13442"] = { n = 20 }, ["13445"] = { n = 20 }, ["13452"] = { n = 20 }, ["13455"] = { n = 40 }, ["13456"] = { n = 5 }, ["13457"] = { n = 5 }, ["13458"] = { n = 5 }, ["13459"] = { n = 5 }, ["13461"] = { n = 5 }, ["13510"] = { n = 4 }, ["14530"] = { n = 20 }, ["18641"] = { n = 20 }, ["21151"] = { n = 20 }, ["21546"] = { n = 20 }, ["250070"] = { n = 40 }, ["250329"] = { n = 20 }, ["250943"] = { n = 20 }, ["250955"] = { n = 15 } } }
T[#T + 1] = { id = "any-casters-and-healers-caster-guild-raid-list", class = "Any", spec = "Casters and healers", name = "Casters and healers: raid list", list = "Caster raid list", note = "One flask: Supreme Power for damage, Distilled Wisdom for healers; Cleric's Elixir for healers, Spellblasting for warlocks; Sapper needs Engineering.", keys = { "13512", "13511", "250333", "13454", "250348", "250937", "9264", "20750", "13444", "20520", "21151", "250335", "13933", "10646", "18588", "3387", "5634", "8411", "14530", "13456", "13461", "13457", "13459", "13458", "9036", "250954" }, counts = { ["3387"] = { n = 10 }, ["5634"] = { n = 5 }, ["8411"] = { n = 1 }, ["9036"] = { n = 15 }, ["9264"] = { n = 20 }, ["10646"] = { n = 20 }, ["13444"] = { n = 40 }, ["13454"] = { n = 20 }, ["13456"] = { n = 5 }, ["13457"] = { n = 5 }, ["13458"] = { n = 5 }, ["13459"] = { n = 5 }, ["13461"] = { n = 5 }, ["13511"] = { n = 4 }, ["13512"] = { n = 4 }, ["13933"] = { n = 40 }, ["14530"] = { n = 20 }, ["18588"] = { n = 20 }, ["20520"] = { n = 10 }, ["20750"] = { n = 20 }, ["21151"] = { n = 20 }, ["250333"] = { n = 20 }, ["250335"] = { n = 20 }, ["250348"] = { n = 20 }, ["250937"] = { n = 20 }, ["250954"] = { n = 15 } } }
T[#T + 1] = { id = "shaman-enhancement-enh-raid-night", class = "Shaman", spec = "Enhancement", name = "Enhancement: Raid night", list = "Enh Raid night", note = "The usual set; Mongoose in place of Sages + Cunning, Firewater for Juju Might. Sapper: engineers only.", keys = { "13512", "13452", "250343", "13454", "12451", "12820", "8410", "12217", "250067", "3829", "20749", "13444", "20520", "10646" }, counts = { ["20520"] = { n = 1, long = 2 } } }
T[#T + 1] = { id = "shaman-restoration-resto-raid-night", class = "Shaman", spec = "Restoration", name = "Restoration: Raid night", list = "Resto Raid night", note = "Not simmed. Mana potions and runes on cooldown.", keys = { "13511", "250333", "250341", "250337", "249870", "20747", "13444", "20520", "8423", "8424" }, counts = { ["20520"] = { n = 1, long = 2 } }, also = { ["250337"] = { 250348, 250338 } } }
T[#T + 1] = { id = "any-protection-and-utility-utility-carry-list", class = "Any", spec = "Protection and utility", name = "Protection and utility: carry list", list = "Utility carry list", note = "For every raider: protection potions, Free Action, Limited Invulnerability, bandages; the slaying potions are boss-specific (melee: Demon and Beast, casters: Elemental).", keys = { "13456", "13461", "13457", "13459", "13458", "9036", "3387", "5634", "14530", "9224", "250955", "250954" } }
T[#T + 1] = { id = "warlock-affliction-affliction-kill-night", class = "Warlock", spec = "Affliction", name = "Affliction: Kill night", list = "Affliction Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "9264", "250337", "250341", "250335", "13933", "20750", "13603", "250937", "13444", "20520", "260814" } }
T[#T + 1] = { id = "warlock-affliction-affliction-wipe-night", class = "Warlock", spec = "Affliction", name = "Affliction: Wipe night", list = "Affliction Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "9264", "250337", "250340", "13933", "20746", "13603", "250936", "20520", "18588" } }
T[#T + 1] = { id = "warlock-demonology-demo-kill-night", class = "Warlock", spec = "Demonology", name = "Demonology: Kill night", list = "Demo Kill night", note = "Every consumable for a boss you mean to kill. Fire build: Major Firestone in place of the Spellstone.", keys = { "13512", "13454", "9264", "6373", "250337", "250341", "250335", "13933", "20750", "13603", "250937", "13444", "20520", "260814" } }
T[#T + 1] = { id = "warlock-demonology-demo-wipe-night", class = "Warlock", spec = "Demonology", name = "Demonology: Wipe night", list = "Demo Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "9264", "250337", "250340", "13933", "20746", "13603", "250936", "20520", "18588" } }
T[#T + 1] = { id = "warlock-destruction-destro-kill-night", class = "Warlock", spec = "Destruction", name = "Destruction: Kill night", list = "Destro Kill night", note = "Every consumable for a boss you mean to kill.", keys = { "13512", "13454", "9264", "6373", "250337", "250341", "250335", "13933", "20750", "13701", "250937", "13444", "20520", "260814" } }
T[#T + 1] = { id = "warlock-destruction-destro-wipe-night", class = "Warlock", spec = "Destruction", name = "Destruction: Wipe night", list = "Destro Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9155", "9264", "6373", "250337", "250340", "13933", "20746", "13701", "250936", "20520", "18588" } }
T[#T + 1] = { id = "warrior-fury-fury-kill-night", class = "Warrior", spec = "Fury", name = "Fury: Kill night", list = "Fury Kill night", note = "Every consumable for a boss you mean to kill. Engineers add Goblin Sapper Charge.", keys = { "13510", "12451", "13452", "12460", "250329", "247755", "8410", "21151", "250070", "12217", "12404", "13442", "260814" } }
T[#T + 1] = { id = "warrior-fury-fury-wipe-night", class = "Warrior", spec = "Fury", name = "Fury: Wipe night", list = "Fury Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9206", "13452", "12820", "250329", "250070", "12404", "13442", "18588" } }
T[#T + 1] = { id = "warrior-arms-arms-kill-night", class = "Warrior", spec = "Arms", name = "Arms: Kill night", list = "Arms Kill night", note = "Every consumable for a boss you mean to kill. Engineers add Goblin Sapper Charge.", keys = { "13510", "12451", "13452", "12460", "247755", "250329", "8410", "21151", "250070", "12217", "12404", "13442", "260814" } }
T[#T + 1] = { id = "warrior-arms-arms-wipe-night", class = "Warrior", spec = "Arms", name = "Arms: Wipe night", list = "Arms Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9206", "13452", "12820", "250329", "250070", "12404", "13442", "18588" } }
T[#T + 1] = { id = "warrior-protection-prot-kill-night", class = "Warrior", spec = "Protection", name = "Protection: Kill night", list = "Prot Kill night", note = "Every consumable for a boss you mean to kill. Flask of Natural Precision has no known source yet, so Titans.", keys = { "13510", "12451", "13452", "12460", "250329", "9088", "247755", "8411", "21151", "250081", "12217", "12404", "13455" } }
T[#T + 1] = { id = "warrior-protection-prot-wipe-night", class = "Warrior", spec = "Protection", name = "Protection: Wipe night", list = "Prot Wipe night", note = "No flask; the buyable or cheaper pick where the best one is a turn-in or costly.", keys = { "9206", "13452", "12820", "250329", "9088", "250081", "12404", "13455" } }
