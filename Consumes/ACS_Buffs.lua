-- Which consumable buffs and weapon oils are on the player.
-- Auras are read between pulls; while the game keeps them hidden (combat) the last read stands, a timer at each
-- expiry takes a buff off, a death takes off what a death removes, and your own use of an item puts its buff on.
-- Weapon enchants are never hidden and are read at any time. See design\REWORK.md.
local ADDON, NS = ...

local B = {}
NS.Buffs = B

local max, floor = math.max, math.floor
local huge = math.huge

-- What the consumables leave on you, from Forever's own data (build 1.60.1.71427). The seconds are the server's hotfixed
-- ones: the client's files still say 30 minutes for most elixirs.
-- AURA: item = { buff spell, use spell, seconds } for flasks, elixirs, potions, and drinks and meals that are their own
-- buff; FOOD: item = its Well Fed spell, or the buff a meal gives in its place once it is eaten;
-- ENCHANT: item = the temporary weapon enchant its use puts on; WELL_FED: every Well Fed spell.
local AURA = {
    [5265] = { 5909, 5909, 600 }, [5342] = { 6114, 6114, 300 }, [6657] = { 8213, 8213, 3600 },
    [12217] = { 15852, 15852, 600 }, [20709] = { 25037, 25037, 900 }, [21114] = { 25722, 25722, 900 },
    [21151] = { 25804, 25804, 900 }, [287416] = { 1322587, 1322587, 1200 }, [287972] = { 25722, 25722, 900 },
    [6373] = { 7844, 7844, 3600 }, [8423] = { 10692, 10692, 3600 },
    [13452] = { 17538, 17538, 3600 }, [13454] = { 17539, 17539, 3600 }, [13512] = { 17628, 17628, 7200 },
    [250337] = { 1250940, 1250940, 3600 }, [250338] = { 1250941, 1250941, 3600 },
    [250340] = { 1250944, 1250944, 3600 }, [250341] = { 1250948, 1250948, 3600 },
    [250343] = { 1250972, 1250972, 3600 }, [250348] = { 1250981, 1250981, 3600 },
    [250351] = { 1250986, 1250986, 3600 }, [250954] = { 1252558, 1252558, 300 }, [250955] = { 1252559, 1252559, 300 },
    [281234] = { 1310655, 1310655, 600 },
}
local FOOD = {
    [724] = 1248422, [733] = 1248688, [787] = 1249519, [1017] = 1248420, [1082] = 1248421, [2680] = 1248420,
    [2681] = 1248422, [2682] = 1248421, [2683] = 1248421, [2684] = 1248420, [2685] = 1248422, [2687] = 1248422,
    [2888] = 1248422, [3220] = 1248422, [3662] = 1248420, [3663] = 1248406, [3664] = 1248420, [3665] = 1248406,
    [3666] = 1248406, [3726] = 1248422, [3727] = 1248420, [3728] = 1248420, [3729] = 1248406, [4457] = 1248421,
    [4592] = 1249519, [4593] = 1249521, [4594] = 1249521, [5095] = 1249520, [5472] = 1248406, [5474] = 1248406,
    [5476] = 1249521, [5477] = 1248421, [5479] = 1248406, [5480] = 1248422, [5525] = 1248406, [5526] = 1248406,
    [5527] = 1248406, [6038] = 1248406, [6290] = 1249519, [6316] = 1249521, [6887] = 1249520, [6888] = 1248406,
    [6890] = 1248422, [7806] = 19705, [7807] = 19705, [7808] = 19705, [8364] = 1249519, [8957] = 1249521,
    [10841] = 1249907, [11584] = 19705, [11950] = 18191, [13810] = 18125, [13813] = 18141, [19318] = 23697,
    [21023] = 25661, [23176] = 29040, [232436] = 470361, [232438] = 470367,
    [12209] = 1248420, [12210] = 1248421, [12212] = 1248420, [12213] = 1248406,
    [12214] = 1248406, [12215] = 1248406, [12216] = 1248421, [12218] = 1248406, [12224] = 1248421,
    [13851] = 1248420, [13927] = 1249519, [13928] = 1249523, [13929] = 1249523, [13930] = 1249521,
    [13931] = 1249520, [13932] = 1249519, [13933] = 1249520, [13934] = 1249519, [13935] = 1249520,
    [16766] = 1248406, [16971] = 19710, [17197] = 19705, [17198] = 19705, [17222] = 1248406, [18045] = 1248420,
    [18254] = 1248421, [20074] = 1248420, [20452] = 1248422, [21072] = 1249520, [21217] = 1249520, [206177] = 19705,
    [238637] = 1225778, [238638] = 1225779, [238639] = 1225780, [249865] = 1249927, [249866] = 1249927,
    [249867] = 1249927, [249868] = 1249927, [249869] = 1249927, [249870] = 1249927, [249871] = 1249926,
    [249872] = 1249926, [249873] = 1249926, [249874] = 1249926, [249875] = 1249926, [249876] = 1249926,
    [250065] = 1248422, [250066] = 1248421, [250067] = 1248421, [250068] = 1248406, [250069] = 1248420,
    [250070] = 1248422, [250071] = 1248422, [250072] = 1248420, [250073] = 1248421, [250074] = 1248422,
    [250075] = 1248421, [250076] = 1248421, [250077] = 1248421, [250078] = 1248406, [250079] = 1248421,
    [250080] = 1248406, [250081] = 1248406, [263509] = 1248406, [263512] = 1248421, [267341] = 1294007,
    [268912] = 1248406, [268913] = 1248406, [274971] = 1249520, [274976] = 1248422, [286152] = 1319310,
    [287973] = 1248420, [287974] = 1249523,
}
local ENCHANT = {
    [2862] = 40, [2863] = 13, [2871] = 14, [2896] = 10, [2927] = 11, [3239] = 19, [3240] = 20, [3241] = 21,
    [3824] = 25, [3829] = 26, [6529] = 263, [6530] = 264, [6532] = 265, [6533] = 266, [6811] = 264, [7307] = 265,
    [7964] = 483, [7965] = 484, [12404] = 1643, [12643] = 1703, [18262] = 2506, [20744] = 2623, [20745] = 2624,
    [20746] = 2626, [20747] = 2625, [20748] = 2629, [20749] = 2628, [20750] = 2627, [23122] = 2684, [23123] = 2685,
    [202316] = 22, [211845] = 7098, [217345] = 7254, [217346] = 7255, [217347] = 7256, [226374] = 7542,
    [228980] = 7602, [232611] = 7644, [234444] = 7651, [259846] = 263, [268880] = 263, [287978] = 40,
    [287979] = 2626, [287980] = 2506, [291005] = 8773,
}
local WELL_FED = {
    19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 1225778, 1225779, 1225780, 1225782,
    1248406, 1248420, 1248421, 1248422, 1248688, 1249519, 1249520, 1249521, 1249523, 1249907, 1249926, 1249927,
    1283082, 1294007, 1302064, 1319310,
}
local FOOD_SUB = 5
-- what is used in the fight has no buff to wait for: explosives, potions and bandages among the consumables, and the
-- trade goods (runes). The few potions that last are in AURA.
local FIGHT_SUB = { [0] = true, [1] = true, [7] = true }
local TRADE_GOODS = 7
B.AURA, B.FOOD, B.ENCHANT, B.WELL_FED = AURA, FOOD, ENCHANT, WELL_FED

-- ── reading the game ────────────────────────────────────────────────────────
local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end

local function Instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    return f(id)
end

local function UseSpell(id)
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not f then return nil end
    local _, spell = f(id)
    if spell == nil or Secret(spell) then return nil end
    return tonumber(spell)
end

-- true while aura reads come back hidden (combat)
local function AurasHidden()
    local f = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if not f then return false end
    local v = f()
    if Secret(v) then return true end
    return v == true
end

-- a spell whose aura the game never hides can be read in combat too
local function Readable(sid)
    if not AurasHidden() then return true end
    local f = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
    if not f then return false end
    local v = f(sid)
    return not Secret(v) and v == false
end

-- { ends, dur } while on (ends 0: no end), false while off, nil when the answer is hidden
local function ReadAura(sid)
    local f = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not f then return nil end
    local a = f(sid)
    if a == nil then return false end
    if Secret(a) then return nil end
    local ends, dur = a.expirationTime, a.duration
    if Secret(ends) or Secret(dur) then return nil end
    return { ends = tonumber(ends) or 0, dur = tonumber(dur) or 0 }
end

-- The enchants on both hands, { [enchantID] = ends }; nil when the game answers hidden.
local function ReadHands(now)
    local out = {}
    local function note(id, ms)
        id = tonumber(id)
        if id then out[id] = max(out[id] or 0, now + (tonumber(ms) or 0) / 1000) end
    end
    if C_Item and C_Item.GetWeaponEnchantInfo then
        for slot = 0, 1 do
            local list = C_Item.GetWeaponEnchantInfo(slot)
            if list ~= nil then
                if Secret(list) then return nil end
                for _, e in ipairs(list) do
                    if Secret(e.hasEnchant) or Secret(e.timeLeft) or Secret(e.enchantID) then return nil end
                    if e.hasEnchant == true then note(e.enchantID, e.timeLeft) end
                end
            end
        end
        return out
    end
    if GetWeaponEnchantInfo then
        local hasM, expM, _, idM, hasO, expO, _, idO = GetWeaponEnchantInfo()
        if Secret(hasM) or Secret(expM) or Secret(idM) or Secret(hasO) or Secret(expO) or Secret(idO) then return nil end
        if hasM then note(idM, expM) end
        if hasO then note(idO, expO) end
    end
    return out
end

-- ── what an item leaves on you ──────────────────────────────────────────────
-- "aura", { spell IDs } or "enchant", { enchant IDs }, or nil when nothing lasting is known.
-- An item the tables do not know: a food counts any Well Fed, what is used in the fight nothing, anything else the aura
-- of its use spell.
function B.Kind(id)
    local a = AURA[id]
    if a then return "aura", { a[1] } end
    if FOOD[id] then return "aura", { FOOD[id] } end
    if ENCHANT[id] then return "enchant", { ENCHANT[id] } end
    local _, _, _, _, _, class, sub = Instant(id)
    if class == 0 and sub == FOOD_SUB then return "aura", WELL_FED end
    if class == TRADE_GOODS or (class == 0 and FIGHT_SUB[sub]) then return nil end
    local spell = UseSpell(id)
    if spell then return "aura", { spell } end
    return nil
end

-- The auras and the enchants that count for a "time" line: its item and every item that counts for it.
function B.Kinds(line)
    if not line or line.rule ~= "time" then return nil end
    local auras, enchants
    local function add(id)
        local kind, ids = B.Kind(id)
        if kind == "aura" then
            auras = auras or {}
            for _, s in ipairs(ids) do auras[#auras + 1] = s end
        elseif kind == "enchant" then
            enchants = enchants or {}
            for _, e in ipairs(ids) do enchants[#enchants + 1] = e end
        end
    end
    add(line.item)
    for _, x in ipairs(line.also or {}) do add(x) end
    return auras, enchants
end

-- ── what is on you ──────────────────────────────────────────────────────────
local on = {}        -- [spell] = { ends, dur } while the aura is on
local seen = {}      -- [spell] = true once read plain since load
local hands = {}     -- [enchant] = ends
local handsRead = false
local watched = {}   -- [spell] = true: every aura a list line counts
local deathLost = {} -- [spell] = true: a death takes it off
local casts = {}     -- [use spell] = { aura, secs }: using the item puts this aura on
local timer
local sig = ""

local function Signature()
    local keys = {}
    for s, a in pairs(on) do keys[#keys + 1] = ("a%d:%d"):format(s, floor(a.ends)) end
    for e, ends in pairs(hands) do keys[#keys + 1] = ("e%d:%d"):format(e, floor(ends)) end
    for s in pairs(seen) do keys[#keys + 1] = "s" .. s end
    if handsRead then keys[#keys + 1] = "h" end
    table.sort(keys)
    return table.concat(keys, ",")
end

local Settle

-- One timer, at the soonest end of anything on you, so a buff that runs out in combat goes off on time.
local function Arm(now)
    if timer then timer:Cancel() end
    timer = nil
    local soon = huge
    for _, a in pairs(on) do if a.ends > now and a.ends < soon then soon = a.ends end end
    for _, ends in pairs(hands) do if ends > now and ends < soon then soon = ends end end
    if soon < huge then timer = C_Timer.NewTimer(soon - now + 0.05, function() Settle() end) end
end

-- drops what has run out, tells the bus when anything changed, and arms the next end
function Settle()
    local now = GetTime()
    for s, a in pairs(on) do if a.ends > 0 and a.ends <= now then on[s] = nil end end
    for e, ends in pairs(hands) do if ends > 0 and ends <= now then hands[e] = nil end end
    Arm(now)
    local s = Signature()
    if s ~= sig then
        sig = s
        if NS.Changed then NS.Changed("buffs") end
    end
end

local function ScanAuras()
    for s in pairs(watched) do
        if Readable(s) then
            local r = ReadAura(s)
            if r then
                on[s] = r
                seen[s] = true
            elseif r == false then
                on[s] = nil
                seen[s] = true
            end
        end
    end
end

local function ScanHands()
    local h = ReadHands(GetTime())
    if h == nil then return end
    hands, handsRead = h, true
end

function B.Scan()
    ScanAuras()
    ScanHands()
    Settle()
end

-- Every aura the lists count, which ones a death takes off, and which use spell puts which aura on.
function B.Rebuild()
    wipe(watched)
    wipe(deathLost)
    wipe(casts)
    local C = NS.Core
    for _, list in ipairs(C and C.Lists() or {}) do
        for _, line in ipairs(list.lines) do
            local auras = B.Kinds(line)
            for _, s in ipairs(auras or {}) do
                watched[s] = true
                if line.death then deathLost[s] = true end
            end
            if auras then
                local ids = { line.item }
                for _, x in ipairs(line.also or {}) do ids[#ids + 1] = x end
                for _, id in ipairs(ids) do
                    local a = AURA[id]
                    if a then
                        casts[a[2]] = { aura = a[1], secs = a[3] }
                    elseif not FOOD[id] and not ENCHANT[id] then
                        local use = UseSpell(id)
                        if use then casts[use] = { aura = use, secs = (line.mins or 60) * 60 } end
                    end
                end
            end
        end
    end
end

-- "on" and the seconds left (nil: no end), or "off", or nil: not a buff line, or nothing read yet to tell.
function B.State(line)
    local auras, enchants = B.Kinds(line)
    if not (auras or enchants) then return nil end
    local now = GetTime()
    local known, best = false, nil
    local function take(ends)
        local left = (ends == 0) and huge or (ends - now)
        if left > 0 and (best == nil or left > best) then best = left end
    end
    for _, s in ipairs(auras or {}) do
        if seen[s] then known = true end
        if on[s] then take(on[s].ends) end
    end
    if enchants then
        if handsRead then known = true end
        for _, e in ipairs(enchants) do
            if hands[e] then take(hands[e]) end
        end
    end
    if best then return "on", (best < huge) and best or nil end
    if not known then return nil end
    return "off"
end

-- { on, off, total } over a list's buff lines that can be told
function B.Summary(list)
    local s = { on = 0, off = 0, total = 0 }
    for _, line in ipairs(list and list.lines or {}) do
        local st = B.State(line)
        if st then
            s.total = s.total + 1
            if st == "on" then s.on = s.on + 1 else s.off = s.off + 1 end
        end
    end
    return s
end

-- ── events ──────────────────────────────────────────────────────────────────
local ev = CreateFrame("Frame")
local function Rescan() B.Scan() end

ev:SetScript("OnEvent", function(_, event, _, _, spell)
    if not NS.db then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- your own use of an item: its buff is on from now, even while auras read hidden
        if spell == nil or Secret(spell) then return end
        local c = casts[spell]
        if not c then return end
        local had = on[c.aura]
        local dur = (had and had.dur > 0) and had.dur or c.secs
        on[c.aura] = { ends = GetTime() + dur, dur = dur }
        seen[c.aura] = true
        Settle()
    elseif event == "PLAYER_DEAD" then
        for s in pairs(deathLost) do on[s] = nil end
        ScanHands()
        Settle()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- auras can stay hidden a moment after combat ends
        B.Scan()
        C_Timer.After(0.5, Rescan)
        C_Timer.After(2, Rescan)
    else
        B.Scan()
    end
end)
ev:RegisterUnitEvent("UNIT_AURA", "player")
ev:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:RegisterEvent("WEAPON_ENCHANT_CHANGED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("PLAYER_DEAD")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")

-- set up at "loaded" with no wait for a login event, so a copy loaded after login reads at once
local REBUILD = { loaded = true, list = true, active = true, items = true }
NS.OnChange(function(what)
    if not REBUILD[what] then return end
    B.Rebuild()
    B.Scan()
end)
