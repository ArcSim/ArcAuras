local ADDON, NS = ...

local D, C = NS.Data, NS.Core

-- ── the change bus: every piece of UI listens here, nothing polls ─────────
local subs = {}
function NS.OnChange(fn) subs[#subs + 1] = fn end
function NS.Changed(what)
    for _, fn in ipairs(subs) do fn(what) end
end

-- item names and icons arrive in bursts: one change for the whole burst
local itemsDue = false
local function ItemsArrived()
    if itemsDue then return end
    itemsDue = true
    C_Timer.After(0, function()
        itemsDue = false
        NS.Changed("items")
    end)
end

-- ── saved data ─────────────────────────────────────────────────────────────
-- The first version kept one of three elemental shaman lists per character (plan) and the boss length (len 2: 4
-- minutes); those lists are now templates, made into the character's own lists with the same counts.
local function Suffix(len) return len == 2 and "-4" or "-2" end

local function TemplateList(oldPlan, len)
    for _, t in ipairs(D.TEMPLATES) do
        if t.old == oldPlan then
            for _, l in ipairs(C.Lists()) do
                if l.from == t.id .. Suffix(len) then return l end
            end
        end
    end
    return nil
end

local WIZARD, LESSER, BRILLIANT, CORTEX = 20750, 20746, 20749, 8423
local BRILLIANT_MANA = 20748
local SUPERIOR_SB, DARK_RUNE, MAJOR_MANA = 250936, 20520, 13444
local FIRE_POWER, DEMONIC_RUNE = 6373, 12662
local LESSER_MAGEBLOOD = 250340
local LOBSTER_STEW = 13933

-- template notes as earlier versions wrote them: an untouched one takes the new text
local OLD_NOTES = {
    ["+2.8% DPS on 4 minute bosses, two a pull; nothing on 2 minute ones. Demonic Rune counts too."] = "rune",
    ["+1.1% DPS. Wizard Oil gives 0.5% more and counts too."] = "lwoil",
    ["+1.6% DPS. Lesser Wizard Oil gives 0.5% less."] = "woil",
    ["+0.7% DPS. Two a pull, three on 4 minute bosses. Major Spellblasting counts too."] = "ssb",
    ["+2.8% DPS on 4 minute bosses, two a pull; nothing on 2 minute ones. Demonic Rune counts too: farm it and make "
        .. "it the item to get."] = "rune",
    ["4 minute bosses: two a pull in place of Spellblasting and Dark Runes, the same or more DPS for about half the "
        .. "gold. Nothing on 2 minute bosses."] = "mmana",
    ["4 minute bosses: two a pull in place of Spellblasting, the same or more DPS for about half the gold. Nothing on "
        .. "2 minute bosses."] = "mmana",
    ["+0.7% DPS, two a pull on 2 minute bosses; on 4 minute ones Major Mana Potions take the potion cooldown. Major "
        .. "Spellblasting counts too."] = "ssb",
    ["+6.3% DPS over Major Spellblasting on an Elemental boss; one lasts 5 minutes. Shares the potion cooldown."] =
        "purge",
    ["+6.3% DPS over Major Spellblasting on an Elemental boss; one lasts 5 minutes. Stacks with Major Spellblasting "
        .. "at 2:00 (+0.45%); shares the potion cooldown."] = "purge",
    ["Mana: pays only past 2 minute fights (+0.9% DPS on 4 minute bosses)."] = "gmb",
    ["4 minute bosses: two a pull in place of Spellblasting tie Superior Spellblasting with Greater Mageblood. Shares "
        .. "the potion cooldown. Nothing on 2 minute bosses."] = "mmana",
    ["+2.8% DPS on 4 minute bosses, two a pull (+0.4% beside two Major Mana on wipe nights); nothing on 2 minute ones. "
        .. "Demonic Rune counts too: farm it (free); one shared cooldown."] = "rune",
    ["+1.9% DPS. Baked Salmon is the same and counts too. Well Fed stays through death."] = "food",
    ["+2.4% DPS. Arcane Elixir (30 minutes) gives 1.0% less."] = "gae",
    ["+35 attack power for 20 min; Distilled Firewater is the same, Juju Might counts too"] = "12820",
    ["+0.3% DPS (+0.7% on 4 minute bosses). Check once: with Arcane Intellect up, use one; Intellect should rise by "
        .. "25."] = "cortex",
    ["Ele +0.3% / +0.7%, Elehance +1.1% / +1.2%. Not yet checked beside Arcane Intellect."] = "8423",
}

local function HasAlso(line, id)
    for _, a in ipairs(line.also or {}) do
        if a == id then return true end
    end
    return false
end

-- Version 2: kill nights take Brilliant Wizard Oil for Wizard Oil and the Cortex as a new line after the elixirs;
-- every Wizard Oil or Lesser Wizard Oil line counts the better oil.
local function Version2(l)
    if (l.from or ""):find("^ele%-kill%-") then
        local long = l.from:find("%-4$") ~= nil
        for i, line in ipairs(l.lines) do
            if line.item == WIZARD and not C.LineOf(l, BRILLIANT) then l.lines[i] = C.TemplateLine("bwoil", long) end
        end
        if not C.LineOf(l, CORTEX) then
            local at = #l.lines + 1
            for i, line in ipairs(l.lines) do
                if line.item == 13933 then at = i break end
            end
            table.insert(l.lines, at, C.TemplateLine("cortex", long))
        end
    end
    if l.from then
        for _, line in ipairs(l.lines) do
            if (line.item == WIZARD or line.item == LESSER) and not HasAlso(line, BRILLIANT) then
                line.also = line.also or {}
                line.also[#line.also + 1] = BRILLIANT
            end
        end
    end
end

-- Version 3: on the wipe nights Major Mana Potions take the potion cooldown on long bosses, in place of Superior
-- Spellblasting there and of the Dark Rune line. Only lines still at their version 2 counts change.
local function Version3(l)
    local from = l.from or ""
    if not (from:find("^ele%-wipeflask%-") or from:find("^ele%-noflask%-")) then return end
    local long = from:find("%-4$") ~= nil
    local runeAt
    for i, line in ipairs(l.lines) do
        if line.item == SUPERIOR_SB and line.rule == "pull" and line.n == (long and 3 or 2) then
            line.n = long and 0 or 2
        end
        if line.item == DARK_RUNE and line.rule == "pull" and line.n == (long and 2 or 0) then runeAt = i end
    end
    if runeAt and not C.LineOf(l, MAJOR_MANA) then l.lines[runeAt] = C.TemplateLine("mmana", long) end
end

-- A template list's line for an item in `by` (item -> template key) becomes that key's item in its own place, keeping
-- its counts; where the list already has that item, the line goes.
local function SwapLines(l, by)
    for i = #l.lines, 1, -1 do
        local line = l.lines[i]
        local src = by[line.item] and D.ITEMS[by[line.item]]
        if src then
            local has = false
            for _, x in ipairs(l.lines) do
                if x.item == src.item then has = true end
            end
            if has then
                table.remove(l.lines, i)
            else
                line.item, line.name, line.note, line.price, line.get = src.item, src.name, src.note, src.price, src.get
                line.also = nil
                if src.also then
                    line.also = {}
                    for j, id in ipairs(src.also) do line.also[j] = id end
                end
            end
        end
    end
end
-- Version 4: Brilliant Wizard Oil and Brilliant Mana Oil are not in the game yet (their formula needs Zandalar
-- reputation, which only Zul'Gurub gives): the oil a player can get stands in. The better oil stays in the also lists.
local STAND_IN = { [BRILLIANT] = "woil", [BRILLIANT_MANA] = "20747" }
local function Version4(l)
    if l.from then SwapLines(l, STAND_IN) end
end

-- Version 5: on the wipe nights the Dark Rune back beside the Major Mana (Demonic Runes are farmed, so it costs
-- nothing). A list that already has one keeps its own.
local function Has(l, id)
    for _, x in ipairs(l.lines) do
        if x.item == id then return true end
    end
    return false
end
local function After(l, id)
    for i, line in ipairs(l.lines) do
        if line.item == id then return i + 1 end
    end
    return #l.lines + 1
end
local function Version5(l)
    local from = l.from or ""
    if not from:find("^ele%-") then return end
    local long = from:find("%-4$") ~= nil
    local wipe = from:find("^ele%-wipeflask%-") or from:find("^ele%-noflask%-")
    if wipe and not Has(l, DARK_RUNE) and not Has(l, DEMONIC_RUNE) then
        table.insert(l.lines, After(l, MAJOR_MANA), C.TemplateLine("rune", long))
    end
end

-- Version 6: the wipe nights take Wizard Oil for Lesser Wizard Oil. An oil stays on through wipes, so a wipe night
-- uses as many as a kill night, and Lesser loses 0.5% to save about 5 gold a night.
local function Version6(l)
    local from = l.from or ""
    if from:find("^ele%-wipeflask%-") or from:find("^ele%-noflask%-") then SwapLines(l, { [LESSER] = "woil" }) end
end

-- Version 7: the wipe nights drink a damage potion every pull: Greater Mageblood for Lesser, no Major Mana, Superior
-- Spellblasting at its own counts again. A potion line the player changed keeps its counts.
local function Version7(l)
    local from = l.from or ""
    if not (from:find("^ele%-wipeflask%-") or from:find("^ele%-noflask%-")) then return end
    local long = from:find("%-4$") ~= nil
    SwapLines(l, { [LESSER_MAGEBLOOD] = "gmb" })
    for i = #l.lines, 1, -1 do
        local line = l.lines[i]
        if line.item == MAJOR_MANA and line.rule == "pull" and line.n == (long and 2 or 0) then
            table.remove(l.lines, i)
        elseif line.item == SUPERIOR_SB and line.rule == "pull" and line.n == (long and 0 or 2) then
            line.n = long and 3 or 2
        end
    end
end

-- Version 8: Elixir of Fire Power leaves the Elemental lists (worth too little there); the casters' wipe nights take
-- Wizard Oil for Lesser Wizard Oil, since an oil stays on through wipes.
local CASTER_WIPES = {
    ["druid-balance-balance-wipe-night"] = true, ["mage-fire-fire-wipe-night"] = true,
    ["mage-arcane-arcane-wipe-night"] = true, ["mage-frost-frost-wipe-night"] = true,
    ["priest-shadow-shadow-wipe-night"] = true, ["warlock-affliction-affliction-wipe-night"] = true,
    ["warlock-demonology-demo-wipe-night"] = true, ["warlock-destruction-destro-wipe-night"] = true,
}
local function Version8(l)
    local from = l.from or ""
    if from:find("^ele%-") then
        for i = #l.lines, 1, -1 do
            if l.lines[i].item == FIRE_POWER then table.remove(l.lines, i) end
        end
    elseif CASTER_WIPES[from:match("^(.-)%-[24]$") or ""] then
        SwapLines(l, { [LESSER] = "20750" })
    end
end

-- Version 9: the Elemental bosses list drinks Major Spellblasting at 2:00, once the potion cooldown is back: its buff
-- stacks with Purging's. It goes after the Purging line, at the template's count.
local PURGING, MAJOR_SB = 250954, 250937
local function Version9(l)
    local from = l.from or ""
    if not from:find("^ele%-elebosses%-") or Has(l, MAJOR_SB) then return end
    local line = C.TemplateLineOf(from, "msb")
    if line then table.insert(l.lines, After(l, PURGING), line) end
end

-- Version 12: Well Fed is lost on death after all, so the Elemental food line that version 11 kept through deaths
-- takes a meal for each death again. Only a save that ran version 11 has such a line.
local function Version12(l)
    if not (l.from or ""):find("^ele%-") then return end
    for _, line in ipairs(l.lines) do
        if line.item == LOBSTER_STEW and line.rule == "time" and line.mins == 15 and line.death == false then
            line.death = true
        end
    end
end

-- Version 13: a list keeps its template's lines as its base, so a later template change is offered as an update and
-- a line the player changed is told apart. Every older list was brought up to version 12 above.
local function Version13(l)
    if l.from and not l.base then l.base = D.BASES12[l.from] end
end

-- Version 14: a fixed count for an item with charges counts its charges; before, it counted whole ones.
local function Version14(l)
    for _, line in ipairs(l.lines) do
        local per = D.CHARGES[line.item]
        if per and line.rule == "fixed" then line.n = (line.n or 0) * per end
    end
end

-- Lists made from a template take each data change since they were made (db.tv). A line the player already changed
-- is left as it is; an untouched template note takes the new text.
local function PatchTemplates(db)
    local tv = db.tv or 1
    if tv >= D.TEMPLATE_VERSION then return end
    for _, l in ipairs(C.Lists()) do
        if tv < 2 then Version2(l) end
        if tv < 3 then Version3(l) end
        if tv < 4 then Version4(l) end
        if tv < 5 then Version5(l) end
        if tv < 6 then Version6(l) end
        if tv < 7 then Version7(l) end
        if tv < 8 then Version8(l) end
        if tv < 9 then Version9(l) end
        if tv == 11 then Version12(l) end
        if tv < 13 then Version13(l) end
        if tv < 14 then Version14(l) end
        if l.from then
            for _, line in ipairs(l.lines) do
                local key = OLD_NOTES[line.note or ""]
                if key and D.ITEMS[key].item == line.item then line.note = D.ITEMS[key].note end
            end
        end
    end
    db.tv = D.TEMPLATE_VERSION
end

-- From the bundled copy to the standalone. Each has saved data of its own, so the copy leaves its data in a table the
-- addon it ships in saves, and the standalone takes it the first time it starts: the account's once, and each
-- character's own part the first time that character is met.
local CARRY = "ArcAuras_ConsumesCarry"
local BUNDLED = ADDON ~= "ConsumePlanner"
-- what this session had to make: nothing of the player's is in it yet
local newDB, newChar = false, false

-- The live tables, not copies: the game writes them out as they are when the session ends.
local function LeaveCarry()
    local me = C.Me()
    if not (BUNDLED and NS.db and me) then return end
    local c = rawget(_G, CARRY)
    if type(c) ~= "table" then
        c = {}
        _G[CARRY] = c
    end
    c.account = NS.db
    if type(c.chars) ~= "table" then c.chars = {} end
    c.chars[me] = NS.cdb
end

local function Copied(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copied(x) end
    return t
end

local function TakeCarry()
    local c = rawget(_G, CARRY)
    if BUNDLED or type(c) ~= "table" then return false end
    local took = false
    if newDB and type(c.account) == "table" and type(c.account.lists) == "table" then
        ConsumePlannerDB = Copied(c.account)
        -- the copy starts in another look than the standalone: its pick stays with it
        ConsumePlannerDB.theme = nil
        ConsumePlannerDB.carried = true
        newDB, took = false, true
    end
    local me = C.Me()
    local mine = me and type(c.chars) == "table" and c.chars[me]
    if newChar and type(mine) == "table" and type(ConsumePlannerDB) == "table" and ConsumePlannerDB.carried then
        ConsumePlannerCharDB = Copied(mine)
        newChar, took = false, true
    end
    return took
end

local function InitDB()
    newDB = type(ConsumePlannerDB) ~= "table" or type(ConsumePlannerDB.lists) ~= "table"
    newChar = type(ConsumePlannerCharDB) ~= "table" or next(ConsumePlannerCharDB) == nil
    TakeCarry()
    ConsumePlannerDB = type(ConsumePlannerDB) == "table" and ConsumePlannerDB or {}
    ConsumePlannerCharDB = type(ConsumePlannerCharDB) == "table" and ConsumePlannerCharDB or {}
    local db, cdb = ConsumePlannerDB, ConsumePlannerCharDB
    NS.db, NS.cdb = db, cdb
    local oldPlan, oldLen = cdb.plan, cdb.len
    -- a character met for the first time starts on the ready-made list that fits it, once its talents can be read
    if cdb.list == nil and cdb.start == nil and not oldPlan then cdb.start = true end
    if type(db.lists) ~= "table" then
        db.v, db.lists, db.order, db.nextId, db.tv = 2, {}, {}, 1, D.TEMPLATE_VERSION
        if not oldPlan then db.firstEmpty = C.NewList(D.FIRST_LIST).id end
    end
    PatchTemplates(db)
    if type(db.tracker) ~= "table" then db.tracker = {} end
    if oldPlan then
        if not TemplateList(D.TEMPLATES[1].old, oldLen) then
            for _, t in ipairs(D.TEMPLATES) do
                if t.old then C.FromTemplate(t.id .. Suffix(oldLen)) end
            end
        end
        local l = TemplateList(oldPlan, oldLen) or TemplateList("noflask", oldLen)
        if l and not C.List(cdb.list) then cdb.list = l.id end
    end
    cdb.plan, cdb.len = nil, nil
    for k, v in pairs(D.DEFAULTS) do
        if cdb[k] == nil then cdb[k] = v end
    end
    if not C.List(cdb.list) then cdb.list = db.order[1] end
    -- the other characters see this one's last bank and mail count
    local me = C.Mine()
    if me then
        me.bank = me.bank or cdb.bank
        me.mail = me.mail or cdb.mail
    end
end

SLASH_CONSUMEPLANNER1 = "/consumes"
SLASH_CONSUMEPLANNER2 = "/consumeplanner"
SlashCmdList.CONSUMEPLANNER = function() if NS.Toggle then NS.Toggle() end end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("BANKFRAME_OPENED")
ev:RegisterEvent("BANKFRAME_CLOSED")
ev:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:RegisterEvent("MAIL_SHOW")
ev:RegisterEvent("MAIL_INBOX_UPDATE")
ev:RegisterEvent("MAIL_CLOSED")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            InitDB()
            -- loaded late (a bundled copy): the world is entered already
            if IsLoggedIn and IsLoggedIn() then C.StartCharacter() end
            C.ScanBags()
            NS.Changed("loaded")
        end
        return
    end
    if not NS.cdb then return end
    if event == "PLAYER_LOGOUT" then
        LeaveCarry()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        -- the other addon's saves can arrive after ours: until the world is entered, what was made here is still empty
        if (newDB or newChar) and ConsumePlannerDB == NS.db and TakeCarry() then
            InitDB()
            NS.Changed("loaded")
        end
        newDB, newChar = false, false
        C.StartCharacter()
        return
    end
    if event == "GET_ITEM_INFO_RECEIVED" then
        ItemsArrived()
    elseif event == "MAIL_SHOW" then
        C.mailOpen = true
        C.ScanMail()
        NS.Changed("mail")
    elseif event == "MAIL_INBOX_UPDATE" then
        if C.ScanMail() then NS.Changed("mail") end
    elseif event == "MAIL_CLOSED" then
        C.mailOpen = false
        NS.Changed("mail")
    elseif event == "BANKFRAME_OPENED" then
        C.bankOpen = true
        C.ScanBank()
        NS.Changed("bank")
    elseif event == "BANKFRAME_CLOSED" then
        C.bankOpen = false
        NS.Changed("bank")
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if C.ScanBank() then NS.Changed("bank") end
    elseif event == "BAG_UPDATE_DELAYED" then
        C.ScanBank()
        C.ScanBags()
        NS.Changed("bags")
    elseif event == "AUCTION_HOUSE_SHOW" then
        C.ahOpen = true
        NS.Changed("ah")
    elseif event == "AUCTION_HOUSE_CLOSED" then
        C.ahOpen = false
        NS.Changed("ah")
    end
end)
