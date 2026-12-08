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
local SUPERIOR_SB, DARK_RUNE, MAJOR_MANA = 250936, 20520, 13444

-- template notes as earlier versions wrote them: an untouched one takes the new text
local OLD_NOTES = {
    ["+2.8% DPS on 4 minute bosses, two a pull; nothing on 2 minute ones. Demonic Rune counts too."] = "rune",
    ["+1.1% DPS. Wizard Oil gives 0.5% more and counts too."] = "lwoil",
    ["+1.6% DPS. Lesser Wizard Oil gives 0.5% less."] = "woil",
    ["+0.7% DPS. Two a pull, three on 4 minute bosses. Major Spellblasting counts too."] = "ssb",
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

-- Lists made from a template take each data change since they were made (db.tv). A line the player already changed
-- is left as it is; an untouched template note takes the new text.
local function PatchTemplates(db)
    local tv = db.tv or 1
    if tv >= D.TEMPLATE_VERSION then return end
    for _, l in ipairs(C.Lists()) do
        if tv < 2 then Version2(l) end
        if tv < 3 then Version3(l) end
        if l.from then
            for _, line in ipairs(l.lines) do
                local key = OLD_NOTES[line.note or ""]
                if key and D.ITEMS[key].item == line.item then line.note = D.ITEMS[key].note end
            end
        end
    end
    db.tv = D.TEMPLATE_VERSION
end

local function InitDB()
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
    if event == "PLAYER_ENTERING_WORLD" then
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
