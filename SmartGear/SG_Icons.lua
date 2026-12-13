-- Smart Gear's own on-screen icons: one per slot that swaps, a view of that slot's rules. With Arc Auras' engine
-- offering MakeIcon, Arc Auras draws them instead and nothing here is drawn (the saved spots stay).
--   SmartGearDB.icons[charKey][key] = { x, y }   the icon's top-left corner in whole physical pixels from the
--                                                 screen's bottom-left, so every path lands on the same pixel
--   SmartGearDB.iconSize (36), SmartGearDB.iconLock (true): account-wide
-- Each icon is a secure item button on UIParent (a click uses what the slot wears), made, moved, shown and hidden
-- out of combat only; a change asked for in combat waits for PLAYER_REGEN_ENABLED.
local ADDON, ns = ...
local I = {}
ns.Icons = I

I.SIZE_MIN, I.SIZE_MAX, I.SIZE_DEFAULT = 24, 64, 36
I.btns = {}

local waits = {}     -- [key] = true: made once combat ends
local dirty = false  -- a layout asked for in combat
local listeners = {}

-- the empty slot's picture, as the character sheet shows it
local EMPTY = { slot1 = "Head", slot2 = "Neck", slot3 = "Shoulder", slot15 = "Chest", slot5 = "Chest",
    slot9 = "Wrists", slot10 = "Hands", slot6 = "Waist", slot7 = "Legs", slot8 = "Feet", slot11 = "Finger",
    slot12 = "Finger", slot13 = "Trinket", slot14 = "Trinket", slot16 = "MainHand", slot17 = "SecondaryHand",
    slot18 = "Ranged" }

local function DB()
    SmartGearDB = SmartGearDB or {}
    return SmartGearDB
end

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function SlotOf(key) return tonumber(tostring(key):match("^slot(%d+)$")) end

function I.OnChange(cb) listeners[#listeners + 1] = cb end

local function Changed(key)
    for _, cb in ipairs(listeners) do cb(key) end
end

-- Arc Auras draws the icons while its engine offers MakeIcon
function I.EngineDraws()
    local R = ns.Rules
    local tg = R and R.Engine and R.Engine()
    return tg ~= nil and type(tg.MakeIcon) == "function"
end

-- a slot that swaps: never the sets, Shirt or Tabard; the ranged slot only where the game has one (Forever)
function I.Can(key)
    local R = ns.Rules
    if type(key) ~= "string" or not R then return false end
    if key == "slot18" and not R.IsForever() then return false end
    for _, k in ipairs(R.SLOTS) do
        if k == key then return true end
    end
    return false
end

-- this character's icons; nil until one is made unless make
local function Mine(make)
    local db = DB()
    if type(db.icons) ~= "table" then
        if not make then return nil end
        db.icons = {}
    end
    local ck = ns.Rules.CharKey()
    local t = db.icons[ck]
    if type(t) ~= "table" then
        if not make then return nil end
        t = {}
        db.icons[ck] = t
    end
    return t
end

function I.Of(key)
    if not I.Can(key) then return nil end
    local t = Mine(false)
    local rec = t and t[key]
    return type(rec) == "table" and rec or nil
end

function I.Size()
    local v = tonumber(DB().iconSize) or I.SIZE_DEFAULT
    if v < I.SIZE_MIN then v = I.SIZE_MIN elseif v > I.SIZE_MAX then v = I.SIZE_MAX end
    return v
end

function I.SetSize(v)
    v = math.floor((tonumber(v) or I.SIZE_DEFAULT) + 0.5)
    if v < I.SIZE_MIN then v = I.SIZE_MIN elseif v > I.SIZE_MAX then v = I.SIZE_MAX end
    DB().iconSize = v
    I.Layout()
end

function I.Locked() return DB().iconLock ~= false end

function I.SetLocked(v) DB().iconLock = v and true or false end

-- the icon's side in whole physical pixels at its scale
local function SidePx(b)
    local px = ns.AT.Px(b)
    return math.max(1, math.floor(I.Size() / px + 0.5)), px
end

-- The one placement path (make, login, drag, size, UI scale): the side and corner in whole physical pixels, kept on
-- the screen.
local function Place(b, rec)
    local n, px = SidePx(b)
    local sw, sh = GetPhysicalScreenSize()
    local x, y = math.floor((tonumber(rec.x) or 0) + 0.5), math.floor((tonumber(rec.y) or 0) + 0.5)
    if sw and sh and sw > 0 and sh > 0 then
        if x > sw - n then x = sw - n end
        if x < 0 then x = 0 end
        if y > sh then y = sh end
        if y < n then y = n end
    end
    b:SetSize(n * px, n * px)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * px, y * px)
    -- the edges: one physical pixel, the picture and its swipe inside them
    local e = b.edges
    e[1]:SetHeight(px); e[2]:SetHeight(px); e[3]:SetWidth(px); e[4]:SetWidth(px)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", px, -px)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -px, px)
end
I.Place = Place

-- a new icon: the screen's centre, stepped aside past any icon already there so two never stack
local function FreeSpot(t)
    local n = SidePx(UIParent)
    local sw, sh = GetPhysicalScreenSize()
    sw, sh = sw or 1920, sh or 1080
    local x, y = math.floor((sw - n) / 2), math.floor((sh + n) / 2)
    local step = n + 4
    for _ = 1, 40 do
        local taken = false
        for _, r in pairs(t) do
            if type(r) == "table" and r.x == x and r.y == y then taken = true break end
        end
        if not taken then break end
        x = x + step
        if x > sw - n then x, y = 0, y - step end
    end
    return { x = x, y = y }
end

-- the cooldown of what the slot wears (the pictured item); a secret read keeps the last swipe
local function Cooldown(b, key)
    local s, d, e = GetInventoryItemCooldown("player", SlotOf(key))
    if not (Plain(s) and Plain(d) and Plain(e)) then return end
    if type(s) == "number" and type(d) == "number" and d > 0 and e ~= 0 and e ~= false then
        b.cd:SetCooldown(s, d)
    else
        b.cd:Clear()
    end
end

-- The face of an icon: with the engine, the shared Smart Gear face (Engine/GearFace.lua); without it the worn item's
-- picture, or the empty slot's.
function I.Face(b, key)
    local tg = ns.Rules and ns.Rules.Engine and ns.Rules.Engine()
    if tg and tg.FaceDraw and tg.MainOf then
        -- the worn item pictured big, as on the group icons; the shared Smart Gear face adds the bag badge while the
        -- slot's use item waits, QUEUED and the flip. Its corner would repeat the picture.
        local main = tg.MainOf(key)
        local tex = GetInventoryItemTexture("player", SlotOf(key))
        if tex then
            b.icon:SetTexture(tex)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (EMPTY[key] or "Trinket"))
            b.icon:SetTexCoord(0, 1, 0, 1)
        end
        b.main = main
        local c = ns.AT.COL.line2
        for _, t in ipairs(b.edges) do t:SetVertexColor(c[1], c[2], c[3], 1) end
        local px = ns.AT.Px(b)
        tg.FaceDraw("sg:" .. key, b, key, { main = main, corner = false, px = px,
            snap = function(v) return math.floor(v / px + 0.5) * px end })
        Cooldown(b, key)
        return
    end
    local tex = GetInventoryItemTexture("player", SlotOf(key))
    if tex then
        b.icon:SetTexture(tex)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (EMPTY[key] or "Trinket"))
        b.icon:SetTexCoord(0, 1, 0, 1)
    end
    local c = ns.AT.COL.line2
    for _, t in ipairs(b.edges) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    Cooldown(b, key)
end

-- a drop: the client's mover left the corner between pixels; it goes to the nearest whole pixel and is saved
local function Dropped(b)
    local rec = I.Of(b.key)
    local l, t = b:GetLeft(), b:GetTop()
    if not (rec and l and t) then return end
    local px = ns.AT.Px(b)
    rec.x, rec.y = math.floor(l / px + 0.5), math.floor(t / px + 0.5)
    if InCombatLockdown() then dirty = true return end
    Place(b, rec)
end

local function NewButton(key)
    local slot = SlotOf(key)
    local b = CreateFrame("Button", ADDON .. "Icon_" .. key, UIParent, "SecureActionButtonTemplate")
    b.key = key
    b:SetFrameStrata("MEDIUM")
    b:SetAttribute("type", "item")
    b:SetAttribute("item", tostring(slot))
    -- with the game's "cast on key down" on, an up-only button does nothing on a mouse click
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)
    b.cd:SetDrawEdge(false)
    local e = {}
    for i = 1, 4 do
        e[i] = b:CreateTexture(nil, "OVERLAY")
        e[i]:SetTexture(ns.AT.WHITE)
    end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT")
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT")
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT")
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT")
    b.edges = e
    b:SetScript("OnDragStart", function(self)
        if I.Locked() or InCombatLockdown() then return end
        self.moving = true
        self:StartMoving()
    end)
    b:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        -- our saved spot is the only one: the client's own layout cache would place it again at login
        self:SetUserPlaced(false)
        Dropped(self)
    end)
    -- after the secure click used what is worn: the slot's use item goes on (queued in combat), the face's click
    b:HookScript("PostClick", function(_, _, down)
        if down then return end
        local tg = ns.Rules.Engine()
        if tg and tg.FaceClick then tg.FaceClick(key, b.main) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetInventoryItem("player", slot)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    I.btns[key] = b
    return b
end

local function Show(key, rec)
    local b = I.btns[key] or NewButton(key)
    Place(b, rec)
    I.Face(b, key)
    b:Show()
    return b
end

-- Every icon of this character placed and shown, the rest hidden: the one layout path.
function I.Layout()
    if InCombatLockdown() then dirty = true return end
    dirty = false
    local engine = I.EngineDraws()
    for key, b in pairs(I.btns) do
        if engine or not I.Of(key) then b:Hide() end
    end
    if engine then return end
    for _, key in ipairs(ns.Rules.SLOTS) do
        local rec = I.Of(key)
        if rec then Show(key, rec) end
    end
end

-- A slot's icon: made (saved and shown) out of combat; asked in combat, it is made once combat ends.
function I.Make(key)
    if not I.Can(key) or I.EngineDraws() then return nil end
    if InCombatLockdown() then
        waits[key] = true
        return nil
    end
    waits[key] = nil
    local t = Mine(true)
    local rec = t[key]
    if type(rec) ~= "table" then
        rec = FreeSpot(t)
        t[key] = rec
    end
    Show(key, rec)
    Changed(key)
    return rec
end

function I.Waits(key) return waits[key] == true end

-- The record goes now; the button hides now, or once combat ends.
function I.Remove(key)
    waits[key] = nil
    local t = Mine(false)
    if not (t and t[key]) then return false end
    t[key] = nil
    local b = I.btns[key]
    if b then
        if InCombatLockdown() then dirty = true else b:Hide() end
    end
    Changed(key)
    return true
end

local function Faces()
    for key, b in pairs(I.btns) do
        if b:IsShown() then I.Face(b, key) end
    end
end

local function Cooldowns()
    for key, b in pairs(I.btns) do
        if b:IsShown() then Cooldown(b, key) end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_EQUIPMENT_CHANGED" then
        Faces()
    elseif event == "PLAYER_REGEN_ENABLED" then
        local list = {}
        for key in pairs(waits) do list[#list + 1] = key end
        for _, key in ipairs(list) do I.Make(key) end
        if dirty then I.Layout() end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        I.Layout()
    else
        Cooldowns()
    end
end)

-- On our own engine (no Arc Auras), our icons are its views: an icon that is up keeps the engine armed (a slot that
-- swaps only on a click or key) and every engine repaint redraws their faces. Arc Auras' views stay as they were.
function I.AnyShown()
    if I.EngineDraws() then return false end
    for _, b in pairs(I.btns) do
        if b:IsShown() then return true end
    end
    return false
end

local function HookEngine()
    local tg = ns.Rules and ns.Rules.Engine and ns.Rules.Engine()
    if not tg or I.EngineDraws() or I.hooked == tg then return end
    I.hooked = tg
    local shown, repaint = rawget(tg, "Shown"), rawget(tg, "Repaint")
    tg.Shown = function(...)
        if I.AnyShown() then return true end
        if shown then return shown(...) end
    end
    tg.Repaint = function(...)
        Faces()
        if repaint then return repaint(...) end
    end
end
I.HookEngine = HookEngine

-- the engine looks again at what is live once an icon comes or goes
I.OnChange(function()
    local tg = I.hooked
    if tg and tg.Refresh then tg.Refresh() end
end)

ns.Ready(function()
    HookEngine()
    I.Layout()
end)
