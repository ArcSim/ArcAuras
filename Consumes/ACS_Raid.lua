-- The question when the player joins a group or a raid, or enters a raid instance: track a list or not.
local ADDON, NS = ...

local AT = NS.AT
local C = NS.Core
local COL = AT.COL

local R = {}
NS.Raid = R

-- When to ask: "off", "group" (a party or a raid), "raid", "instance" (a raid instance). Saved with the account in
-- ConsumePlannerDB.ask.when; nothing saved reads as "raid", and a chosen Off stays off. The visit already asked about
-- is saved with the character (ConsumePlannerCharDB.asked = the trigger it was for), so a reload, a zone change or a
-- roster change never asks twice.
R.WHEN = { "off", "group", "raid", "instance" }
R.WHEN_TEXT = { off = "Off", group = "When I join a group (party or raid)", raid = "When I join a raid",
    instance = "When I enter a raid instance" }
local LEAD = { group = "You joined a group.", raid = "You joined a raid.", instance = "You entered a raid." }

local pop, pick, askedFor
-- waiting: asked and not answered; combat hides the question and brings it back after
local waiting, combatHide = false, false

local function Opts()
    local db = NS.db
    if not db then return nil end
    if type(db.ask) ~= "table" then db.ask = {} end
    return db.ask
end

function R.When()
    local o = Opts()
    local w = o and o.when
    if R.WHEN_TEXT[w] then return w end
    return "raid"
end

function R.SetWhen(w)
    local o = Opts()
    if o and R.WHEN_TEXT[w] then o.when = w end
end

-- whether the player is where the trigger asks
local function Meets(w)
    if w == "group" then return type(IsInGroup) == "function" and IsInGroup() and true or false end
    if w == "raid" then return type(IsInRaid) == "function" and IsInRaid() and true or false end
    if w == "instance" and type(IsInInstance) == "function" then
        local inside, kind = IsInInstance()
        return inside and kind == "raid" or false
    end
    return false
end

-- Which events say for sure that a trigger no longer holds. A roster change knows the group; entering the world
-- knows the instance, and the group only on a first login. The load knows neither for sure.
local function Sure(event, w, initialLogin)
    if event == "GROUP_ROSTER_UPDATE" then return w ~= "instance" end
    if event == "PLAYER_ENTERING_WORLD" then return w == "instance" or initialLogin == true end
    return false
end

-- the active list first, then the rest in their order
local function Items()
    local items, active = {}, C.Active()
    if active then items[1] = { value = active.id, text = active.name, raw = true } end
    for _, l in ipairs(C.Lists()) do
        if l ~= active then items[#items + 1] = { value = l.id, text = l.name, raw = true } end
    end
    return items
end

-- answered: the question goes and stays gone for this visit
local function Close()
    waiting = false
    if pop and pop:IsShown() then pop:Hide() end
end

-- Track: the list becomes the active one, and the Raid night box shows for the same trigger
function R.Track(id)
    if id and C.List(id) and (not C.Active() or C.Active().id ~= id) then C.SetActive(id) end
    local T = NS.Tracker
    if T and T.SetShow then T.SetShow("night", askedFor == "group" and "group" or "raid") end
    Close()
end

local function Build()
    pop = AT.CreateWindow(ADDON .. "RaidAsk", {
        title = AT.Brand("Consume", " Planner"), w = 360, h = 132, minW = 360, minH = 132, resizable = false,
    })
    local q = pop:CreateFontString(nil, "OVERLAY")
    q:SetFont(AT.FONT, 13, "")
    q:SetPoint("TOPLEFT", 16, -44)
    q:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    local dd = AT.MakeDropdown(pop, pop, 328, Items, function() return pick end, function(v) pick = v end)
    dd:SetPoint("TOPLEFT", 16, -68)
    local no = AT.MakeQuietButton(pop, "Not now", 90)
    no:SetPoint("BOTTOMLEFT", 16, 12)
    local go = AT.MakeGoButton(pop, "Track", 90)
    go:SetPoint("BOTTOMRIGHT", -16, 12)
    no:SetScript("OnClick", function()
        AT.CloseDropdown()
        Close()
    end)
    go:SetScript("OnClick", function()
        AT.CloseDropdown()
        R.Track(pick)
    end)
    AT.Tooltip(go, "Track", "Makes it your list and shows the Raid night box at the same times.")
    AT.Tooltip(no, "Not now", "Asks again the next time.")
    -- Esc or the close box: the question and everything it opened go, and it counts as an answer
    pop:HookScript("OnHide", function()
        AT.CloseDropdown()
        local owner = GameTooltip:GetOwner()
        if owner == go or owner == no then GameTooltip:Hide() end
        if not combatHide then waiting = false end
    end)
    R.frame, R.dropdown, R.track, R.notNow, R.question = pop, dd, go, no, q
end

local function Show()
    if not waiting or InCombatLockdown() then return end
    if not pop then Build() end
    local a = C.Active()
    pick = a and a.id
    R.question:SetText((LEAD[askedFor] or "") .. " Track a list tonight?")
    R.dropdown.Refresh()
    pop:Show()
end

-- Where the trigger holds and this visit was not asked yet: ask (after combat if in it). Where it surely no longer
-- holds: forget the visit, and take down a question still up for it.
local function Check(event, initialLogin)
    if not NS.cdb then return end
    local w = R.When()
    if w == "off" then return end
    if not Meets(w) then
        if Sure(event, w, initialLogin) then
            if NS.cdb.asked == w then NS.cdb.asked = nil end
            if waiting and askedFor == w then Close() end
        end
        return
    end
    if NS.cdb.asked == w then return end
    NS.cdb.asked = w
    askedFor = w
    waiting = true
    Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event, initialLogin)
    if event == "PLAYER_REGEN_DISABLED" then
        if pop and pop:IsShown() then
            combatHide = true
            pop:Hide()
            combatHide = false
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        Show()
    else
        Check(event, initialLogin)
    end
end)

-- a copy loaded late, already where its trigger holds, asks from here
NS.OnChange(function(what)
    if what == "loaded" then Check("loaded") end
end)

function R.Waiting() return waiting end
