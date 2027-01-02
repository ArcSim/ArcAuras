-- AD_TrinketGroup: Smart Gear's views in Arc Auras over the swap engine (Core\AD_GearEngine.lua, the same table):
-- the Smart Gear Group, a group kind that puts slot icons together (the worn slots, the bag items they swap, the
-- corner and row looks), and the Smart Gear Icon (an item icon of one slot). It alone places a group's icons (the
-- layout engine calls it as the "trinket" kind); every look, text and effect comes from the icons' own editor. The
-- game swaps gear only out of combat, so a click in combat queues the swap for combat end, and a worn slot uses its
-- item through a secure button laid over it out of combat.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("AD_TrinketGroup") or C_Timer
local CreateFrame = NS.Perf and NS.Perf.Frames("TrinketGroup") or function(...) return CreateFrame(...) end

local TG = NS.GearEngine
NS.TrinketGroup = TG


TG.GRIP = 10

TG.views = {}     -- [groupId] = { gf, group, edit, sig, frames = { [recId] = icon frame }, ov = { [recId] = overlay } }
TG.catchers = {}  -- [groupId] = { [slot] = the secure button over that worn slot }
TG.smart = {}     -- [recId] = a Smart Trinket icon that is drawn now

local function Store() return NS.Store end
local function Engine() return NS.LayoutEngine end
local function R(g, f) return Store().Resolve(g, "trinketGroup", f) end
local function RS(g, f) return Store().Resolve(g, "trinketSwap", f) end
local function Tr(s) return (NS.AT and NS.AT.Tr) and NS.AT.Tr(s) or s end

local function Snap(v, g)
    local E = Engine()
    return (E and E.Snap) and E.Snap(v, g) or math.floor(v + 0.5)
end

function TG.Conf(g)
    local t = g.trinket
    if type(t) ~= "table" then
        t = {}
        g.trinket = t
    end
    t.tracked = t.tracked or {}
    if Store().OldTrinketShape(t) then TG.Migrate(g, t) end
    t.gear = t.gear or {}
    return t
end

-- The other gear slots a group swaps, in the character sheet's order.
function TG.GearOf(g)
    local on, out = TG.Conf(g).gear, {}
    for _, s in ipairs(TG.GEAR) do
        if on[s] then out[#out + 1] = s end
    end
    return out
end

-- Every slot a group swaps: its trinket slots (the ones it shows), then its gear slots.
function TG.GroupSlots(g)
    local out = {}
    for _, s in ipairs(TG.WornList(g)) do out[#out + 1] = s end
    for _, s in ipairs(TG.GearOf(g)) do out[#out + 1] = s end
    return out
end

-- The group's icons: { slot13 = rec, slot14 = rec, slot2 = rec ..., items = { [itemID] = rec } }.
function TG.Members(g)
    local out = { items = {} }
    for _, rec in ipairs(Store().IconsOf(g)) do
        local d = rec.driver or {}
        local key = rec.kind == "trinket" and tonumber(d.slotID) and ("slot" .. tonumber(d.slotID))
        if key and TG.INV[key] then
            out[key] = out[key] or rec
        elseif rec.kind == "item" and d.itemID then
            out.items[d.itemID] = out.items[d.itemID] or rec
        end
    end
    return out
end

-- The trinkets the group tracks: its item icons.
function TG.Tracked(g)
    local out = {}
    for id in pairs(TG.Members(g).items) do out[id] = true end
    return out
end

-- Makes what the group is missing: an icon per worn slot, and (once, for a group saved before its trinkets were
-- icons) an item icon per trinket it tracked. A new group starts with nothing tracked: the player picks from what
-- they carry.
function TG.Sync(g)
    local S = Store()
    local t = TG.Conf(g)
    local m = TG.Members(g)
    for _, slot in ipairs(TG.SLOTS) do
        if not m[slot] then S.NewTrinketMember(g.id, "trinket", { slotID = TG.INV[slot] }, TG.WORD[slot]) end
    end
    for _, slot in ipairs(TG.GearOf(g)) do
        if not m[slot] then S.NewTrinketMember(g.id, "trinket", { slotID = TG.INV[slot] }, TG.WORD[slot]) end
    end
    t.seeded = true
    if not t.membersMade then
        for id in pairs(t.tracked) do
            if not m.items[id] then S.NewTrinketMember(g.id, "item", { itemID = id }, TG.Name(id)) end
        end
        t.membersMade = true
        t.tracked = {}
    end
end

-- The slot a bag trinket goes in: its sequence's slot, else the one whose trinket does least now (empty, passive,
-- longest cooldown left, then Slot 1).
function TG.SlotFor(g, id)
    local so = TG.SeqSlotOf(g, id)
    if so then
        -- in both paired slots' lists: the one it goes into next
        local pair = TG.OTHER[so]
        if pair and TG.NextOf(g, so) ~= id and TG.NextOf(g, pair) == id then
            for _, e in ipairs(TG.List(pair)) do
                if e.id == id then return pair end
            end
        end
        return so
    end
    if not TG.IsTrinket(id) then
        for _, s in ipairs(TG.GearOf(g)) do
            if TG.Fits(id, s) then return s end
        end
        for _, s in ipairs(TG.GEAR) do
            if TG.Fits(id, s) then return s end
        end
    end
    local function Score(slot)
        local cur = TG.Worn(slot)
        if not cur then return 3 end
        if not TG.IsUse(cur) then return 2 end
        local l = TG.Left(cur, slot) or 0
        if l > 0 then return 1 + math.min(l, 9999) / 10000 end
        return 0
    end
    return Score("slot14") > Score("slot13") and "slot14" or "slot13"
end

-- Writes from the panel

local function Changed()
    local S = Store()
    if S and S.Dirty then S.Dirty("style") end
end

-- Tracking a trinket makes its item icon; letting it go deletes that icon (its look goes with it) and takes it
-- out of its sequence.
function TG.SetTracked(g, id, on)
    local rec = TG.Members(g).items[id]
    if on and not rec then
        Store().NewTrinketMember(g.id, "item", { itemID = id }, TG.Name(id))
    elseif not on and rec then
        Store().Delete(rec.id)
        -- every copy of it goes
        for _, s in ipairs(TG.ALL) do
            local L = TG.List(s)
            for k = #L, 1, -1 do
                if L[k].id == id then table.remove(L, k) end
            end
        end
    end
    Changed()
end

-- A typed item ID: tracked when it is a trinket. Returns "added", "already", "notTrinket" or "bad".
function TG.AddByID(g, text)
    local id = tonumber(text and tostring(text):match("^%s*(%d+)%s*$"))
    if not id or id <= 0 then return "bad" end
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    if loc == nil then
        TG.Ask(id)
        return "bad", id
    end
    if loc ~= "INVTYPE_TRINKET" then return "notTrinket", id end
    if TG.Members(g).items[id] then return "already", id end
    TG.SetTracked(g, id, true)
    return "added", id
end

-- Sequences: each slot one list, top to bottom; the slot wears the first entry that can go on now. A trinket is in
-- one slot's sequence only. An entry: { id, on, n, stay, key, ands }: on = "ready" (when it is ready), "early" (n s
-- before it is ready), "always" (any time: whatever can fill in, use or passive), "key" (while its key is toggled on),
-- "click" (only when clicked); ands = And lines that must all hold too; stay = seconds a used trinket stays on after
-- use.

-- A group saved before sequences: its old orders, passives, While rules and seconds become entries (a trinket
-- that went in either slot joins the slot it is worn in, else the first that listed it); then the old keys go.
local function OldOrder(g, t, slot)
    local out, seen = {}, {}
    local tracked = TG.Tracked(g)
    for id, on in pairs(t.tracked or {}) do
        if on == true then tracked[id] = true end
    end
    local function Fits(id)
        local so = t.slotOf and t.slotOf[id]
        return tracked[id] == true and (so == nil or so == slot) and TG.UseOf(id) ~= false
    end
    for _, id in ipairs((t.order and t.order[slot]) or {}) do
        if not seen[id] and Fits(id) then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    local rest = {}
    for id in pairs(tracked) do
        if not seen[id] and Fits(id) then rest[#rest + 1] = id end
    end
    table.sort(rest, function(a, b) return TG.Name(a) < TG.Name(b) end)
    for _, id in ipairs(rest) do out[#out + 1] = id end
    return out
end

function TG.Migrate(g, t)
    local seq, seen = { slot13 = {}, slot14 = {} }, {}
    local function Put(slot, e)
        if seen[e.id] or not seq[slot] then return end
        seen[e.id] = true
        seq[slot][#seq[slot] + 1] = e
    end
    for _, r in ipairs(t.whileRules or {}) do
        local e = TG.WhileEntry(r.id, r.when)
        Put(r.slot, e)
    end
    local lists = { slot13 = OldOrder(g, t, "slot13"), slot14 = OldOrder(g, t, "slot14") }
    local both = {}
    for _, id in ipairs(lists.slot13) do both[id] = 1 end
    for _, id in ipairs(lists.slot14) do both[id] = (both[id] or 0) + 2 end
    local wait = RS(g, "waitBuff") ~= false
    local ready = RS(g, "readyAt") or TG.EARLY
    for _, slot in ipairs(TG.SLOTS) do
        for _, id in ipairs(lists[slot]) do
            local home = slot
            if both[id] == 3 then home = (TG.Worn("slot14") == id) and "slot14" or "slot13" end
            if home == slot then
                local keep = t.keep and t.keep[id]
                Put(slot, TG.UseEntry(id, (t.inAt and t.inAt[id]) or ready, keep or (wait and TG.STAY or 0)))
            end
        end
    end
    for _, slot in ipairs(TG.SLOTS) do
        local fb = t.fallback and t.fallback[slot]
        if fb then Put(slot, TG.NewEntry(fb, "always")) end
    end
    local auto = RS(g, "auto") == true
    Store().SeedRules(g.id, seq, { slot13 = auto, slot14 = auto }, RS(g, "notDead"), RS(g, "notCasting"))
    t.order, t.slotOf, t.fallback, t.whileRules, t.keep, t.inAt = nil, nil, nil, nil, nil, nil
end

-- A Smart Trinket's one sequence (made from its old order, passive and While rules once).
function TG.SmartSeq(rec)
    local sm = rec.smart
    if Store().OldSmartShape(sm) then
        local seq = {}
        for _, w in ipairs(sm.whiles or {}) do
            local e = TG.WhileEntry(w.id, w.when)
            seq[#seq + 1] = e
        end
        local ready = sm.readyAt or TG.EARLY
        for _, id in ipairs(sm.order or {}) do
            local keep = sm.keep and sm.keep[id]
            seq[#seq + 1] = TG.UseEntry(id, (sm.inAt and sm.inAt[id]) or ready, keep or ((sm.waitBuff ~= false) and TG.STAY or 0))
        end
        if sm.passive then seq[#seq + 1] = TG.NewEntry(sm.passive, "always") end
        local slot = (sm.slot == "slot14") and "slot14" or "slot13"
        Store().SeedRules(rec.id, { [slot] = seq }, { [slot] = sm.auto ~= false }, sm.notDead, sm.notCasting)
        sm.order, sm.passive, sm.whiles, sm.keep, sm.inAt = nil, nil, nil, nil, nil
        sm.seq, sm.auto, sm.readyAt, sm.waitBuff, sm.notDead, sm.notCasting = nil, nil, nil, nil, nil, nil
    end
    return TG.List(sm.slot)
end

-- A group's or Smart Trinket's sequences from before rules belonged to the slot: each character takes them the
-- first time it draws that record, for each slot it has no rules for yet (one that swapped on its own first, then
-- by id, as the old owner rule did).
function TG.TakeSeeds()
    local S = Store()
    local g = S.Gear()
    if type(g.seed) ~= "table" or next(g.seed) == nil then return end
    local c, key = TG.Me()
    if key == "?" then return end
    g.took = g.took or {}
    local took = g.took[key] or {}
    g.took[key] = took
    local list = {}
    for id, v in pairs(TG.views) do list[#list + 1] = { id = id, slots = TG.GroupSlots(v.group) } end
    for id, rec in pairs(TG.smart) do
        TG.SmartSeq(rec)
        list[#list + 1] = { id = id, slots = { rec.smart.slot } }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    local changed
    for pass = 1, 2 do
        for _, v in ipairs(list) do
            local seed = g.seed[v.id]
            for _, slot in ipairs(seed and v.slots or {}) do
                local r, k = seed[slot], v.id .. ":" .. slot
                if r and not took[k] and (pass == 1) == (r.auto == true) then
                    took[k] = true
                    if not TG.RulesFor(slot) then
                        c.slots[slot] = TG.DeepCopy(r)
                        changed = true
                    end
                end
            end
        end
    end
    if changed then TG.RulesChanged(nil) end
end

-- A group's slots it shows and swaps (Equipped slots), and each slot's own Swaps on its own.
function TG.SlotOn(g, slot)
    if TG.GEAR_WORD[slot] then return TG.Conf(g).gear[slot] == true end
    for _, s in ipairs(TG.WornList(g)) do
        if s == slot then return true end
    end
    return false
end

function TG.SetSlotOn(g, slot, on)
    if TG.GEAR_WORD[slot] then
        TG.Conf(g).gear[slot] = on and true or nil
        if on then TG.Sync(g) end
        Changed()
        TG.WatchWhile()
        TG.Kick()
        return
    end
    local keep = TG.OTHER[slot]
    if not on and not TG.SlotOn(g, keep) then return end
    Store().SetOverride(g, "trinketGroup", "wornShow", on and "both" or keep)
    Changed()
    TG.Kick()
end

function TG.SetAutoKey(o, key)
    key = (type(key) == "string" and key ~= "") and key or nil
    if type(o.smart) == "table" then o.smart.autoKey = key else TG.Conf(o).autoKey = key end
    Changed()
    TG.SyncKeys()
end

function TG.AutoKey(o)
    if type(o.smart) == "table" then return o.smart.autoKey end
    return TG.Conf(o).autoKey
end

-- One slot's own Swaps on its own key in a group (its slot folder's This Slot box).
function TG.SlotKey(g, slot)
    local k = TG.Conf(g).slotKeys
    return k and k[slot]
end

function TG.SetSlotKey(g, slot, key)
    local t = TG.Conf(g)
    key = (type(key) == "string" and key ~= "") and key or nil
    t.slotKeys = t.slotKeys or {}
    t.slotKeys[slot] = key
    if next(t.slotKeys) == nil then t.slotKeys = nil end
    Changed()
    TG.SyncKeys()
end

-- Whether a bag item shows in the group's bag row (it stays in its list either way).
function TG.BagShown(g, id)
    local h = TG.Conf(g).hideBag
    return not (h and h[id])
end

function TG.SetBagShown(g, id, on)
    local t = TG.Conf(g)
    t.hideBag = t.hideBag or {}
    t.hideBag[id] = (not on) or nil
    if next(t.hideBag) == nil then t.hideBag = nil end
    Changed()
end

-- Swapping

function TG.ClickBag(ov, button)
    local v = ov._tgView
    local id = ov._tgId
    if not (v and id) or v.edit or not TG.On() then return end
    if NS.Conditions and NS.Conditions.IsInert(v.group) then return end
    for _, s in ipairs(TG.ALL) do
        if TG.queue[s] == id then
            TG.queue[s] = nil
            TG.Repaint()
            return
        end
    end
    local slot = TG.SlotFor(v.group, id)
    if button == "RightButton" and TG.OTHER[slot] then slot = TG.OTHER[slot] end
    if InCombatLockdown() then
        TG.queue[slot] = id
        TG.Repaint()
        return
    end
    TG.Equip(id, slot, true)
end

local function Tooltip(ov)
    if not ov._tgId then return end
    GameTooltip:SetOwner(ov, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(ov._tgId)
    GameTooltip:Show()
end

-- Drawing

-- A worn slot's or a bag trinket's own size, in the group's units.
function TG.IconUnits(g, rec)
    if rec and rec.kind == "item" then return Snap(R(g, "bagSize") or 28, g) end
    return Snap(R(g, "size") or 36, g)
end

-- The worn slots the group draws, in order: its trinket slots, then its gear slots.
function TG.ShownSlots(g)
    return TG.GroupSlots(g)
end

-- "icons", or "none": nothing of the group on screen while the options window is shut, and it still swaps.
function TG.Bare(g)
    return R(g, "onScreen") == "none"
end

-- A worn slot's mark: 1 and 2 while the group swaps only trinkets, a short word per slot once it swaps more.
function TG.BadgeOf(g, slot)
    if #TG.GearOf(g) == 0 then return slot == "slot14" and "2" or "1" end
    return TG.BADGE[slot] or ""
end

function TG.WornList(g)
    local w = R(g, "wornShow")
    if w == "slot13" or w == "slot14" then return { w } end
    return { "slot13", "slot14" }
end

-- The worn slots' box, which is the group frame: the bag row and the notes hang outside it, so the slots never move.
function TG.FrameSize(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local n = #TG.ShownSlots(g)
    local long = n * size + (n - 1) * gap
    if R(g, "dir") == "down" then return size, long end
    return long, size
end

-- Passive trinkets hidden on screen: in the slots through the slot icons' own "Only on-use trinkets", in the bag
-- row through the group's own pick.
function TG.SlotPassivesHidden(g)
    local m = TG.Members(g)
    local rec = m.slot13 or m.slot14
    return rec ~= nil and Store().Resolve(rec, "trinket", "onlyOnUse") == true
end

function TG.BagPassivesHidden(g)
    return TG.Conf(g).hideBagPassive == true
end

-- The bag trinkets the group shows, by name: every tracked one in the bags (not a passive one while passives are
-- hidden); with the panel open every tracked one, so each can be set up.
function TG.BagList(g, edit)
    local show = R(g, "bagShow")
    local m = TG.Members(g)
    local out = {}
    if show == "never" and not edit then return out end
    local noPassive = not edit and TG.BagPassivesHidden(g)
    for id, rec in pairs(m.items) do
        local w = TG.Where(id)
        if w == "bag" and ((noPassive and TG.UseOf(id) == false) or (not edit and not TG.BagShown(g, id))) then
            w = "hidden"
        end
        if w == "bag" then
            local left = TG.Left(id) or 0
            local queued = TG.Queued(id)
            local on = show == "always" or (show == "cd" and left > 0) or (show == "ready" and left == 0) or queued
            if on or edit then out[#out + 1] = rec end
        elseif edit and w == "away" then
            out[#out + 1] = rec
        end
    end
    table.sort(out, function(a, b) return TG.Name(a.driver.itemID) < TG.Name(b.driver.itemID) end)
    return out
end

-- Our thin layer over an icon: the slot number, the QUEUED band, the note under it, and for a bag trinket the
-- click that wears it.
function TG.Overlay(v, f, rec)
    local ov = v.ov[rec.id]
    if not ov then
        ov = CreateFrame("Button", nil, v.gf)
        ov:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ov.badge = ov:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        ov.badge:SetPoint("TOPLEFT", 2, -2)
        ov.band = ov:CreateTexture(nil, "ARTWORK")
        ov.band:SetColorTexture(TG.QUEUED[1], TG.QUEUED[2], TG.QUEUED[3], 0.9)
        ov.band:SetPoint("BOTTOMLEFT")
        ov.band:SetPoint("BOTTOMRIGHT")
        ov.word = ov:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ov.word:SetFont(STANDARD_TEXT_FONT, 8, "")
        ov.word:SetTextColor(0.1, 0.08, 0.02)
        ov.word:SetPoint("CENTER", ov.band, "CENTER", 0, 0)
        ov.word:SetText(Tr("QUEUED"))
        ov.note = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ov.note:SetWordWrap(false)
        ov.note:SetPoint("TOP", ov, "BOTTOM", 0, -2)
        -- the bag badge: this trinket waits in the bags
        ov.bagBadge = ov:CreateTexture(nil, "OVERLAY")
        ov.bagBadge:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
        ov.bagBadge:Hide()
        -- the next one's yellow edge: four strips laid on the icon's own edge
        ov.mark = {}
        for k = 1, 4 do
            local t = ov:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(TG.QUEUED[1], TG.QUEUED[2], TG.QUEUED[3], 1)
            ov.mark[k] = t
        end
        ov:SetScript("OnEnter", Tooltip)
        ov:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ov:SetScript("OnClick", TG.ClickBag)
        v.ov[rec.id] = ov
    end
    ov._tgView = v
    if ov:GetParent() ~= v.gf then ov:SetParent(v.gf) end
    ov:ClearAllPoints()
    ov:SetAllPoints(f)
    ov:SetFrameLevel(f:GetFrameLevel() + 30)
    ov.band:SetHeight(Snap(math.max(9, (f:GetHeight() or 28) * 0.28), v.group))
    local bb = Snap(math.max(8, (f:GetWidth() or 28) * 0.42), v.group)
    ov.bagBadge:SetSize(bb, bb)
    ov.bagBadge:ClearAllPoints()
    ov.bagBadge:SetPoint("TOPLEFT", ov, "TOPLEFT", Snap(1, v.group), -Snap(1, v.group))
    local th = Snap(2, v.group)
    local m1, m2, m3, m4 = ov.mark[1], ov.mark[2], ov.mark[3], ov.mark[4]
    for _, t in ipairs(ov.mark) do t:ClearAllPoints() end
    m1:SetPoint("TOPLEFT"); m1:SetPoint("TOPRIGHT"); m1:SetHeight(th)
    m2:SetPoint("BOTTOMLEFT"); m2:SetPoint("BOTTOMRIGHT"); m2:SetHeight(th)
    m3:SetPoint("TOPLEFT"); m3:SetPoint("BOTTOMLEFT"); m3:SetWidth(th)
    m4:SetPoint("TOPRIGHT"); m4:SetPoint("BOTTOMRIGHT"); m4:SetWidth(th)
    ov:Show()
    return ov
end

-- Paints one overlay; returns whether its note counts down.
local function PaintOverlay(v, ov, rec)
    local g = v.group
    local slot = rec.kind == "trinket" and tonumber(rec.driver.slotID) and ("slot" .. tonumber(rec.driver.slotID)) or nil
    if slot and not TG.INV[slot] then slot = nil end
    local id = slot and TG.Worn(slot) or rec.driver.itemID
    ov._tgId, ov._tgSlot = (not slot) and id or nil, slot
    -- a worn slot's clicks and tooltip are its secure button's
    ov:EnableMouse(slot == nil and not v.edit)
    ov.badge:SetShown(slot ~= nil and R(g, "slotBadge") == true)
    ov.badge:SetText(slot and TG.BadgeOf(g, slot) or "")
    local queued = not slot and TG.Queued(id)
    ov.band:SetShown(queued)
    ov.word:SetShown(queued)
    ov.bagBadge:SetShown(slot == nil and R(g, "bagBadge") == true and TG.Where(id) == "bag")
    local marked = v.marks ~= nil and v.marks[rec.id] == true
    for _, t in ipairs(ov.mark) do t:SetShown(marked) end
    local text, col
    if R(g, "notes") == true and TG.Style(g) == "bags" then
        if slot then text, col = TG.SlotNote(g, slot) else text, col = TG.NoteFor(g, id) end
    end
    col = col or TG.NOTE
    ov.note:SetText(text or "")
    ov.note:SetTextColor(col[1], col[2], col[3])
    ov.note:SetShown(text ~= nil)
    return text ~= nil and text:find("%d:%d%d") ~= nil
end

local function Release(rec)
    if NS.Factory then NS.Factory.Release(rec.id) end
    if NS.DriverCooldown then NS.DriverCooldown.Detach(rec.id) end
end

-- The bag row's spot from the worn box's top-left (y down), its own direction, and the X / Y offset (the drag's live
-- one while it moves).
function TG.BagSpot(v, n)
    local g = v.group
    local E = Engine()
    local bsz, gap = Snap(R(g, "bagSize") or 28, g), Snap(R(g, "spacing") or 4, g)
    local ww, wh = TG.FrameSize(g)
    local side = R(g, "bagPlace")
    local across = side == "above" or side == "below"
    local len = n * bsz + math.max(0, n - 1) * gap
    local function Mid(a, b) return (E and E.FloorPx) and E.FloorPx((a - b) / 2, g) or math.floor((a - b) / 2) end
    local x, y
    if side == "below" then x, y = Mid(ww, len), wh + gap
    elseif side == "left" then x, y = -(bsz + gap), 0
    elseif side == "right" then x, y = ww + gap, 0
    else x, y = Mid(ww, len), -(bsz + gap) end
    local ox = v.dragX or (R(g, "bagOffX") or 0)
    local oy = v.dragY or (R(g, "bagOffY") or 0)
    return x + Snap(ox, g), y - Snap(oy, g), across, bsz, gap
end

-- The slot a bag trinket swaps into: the slot whose sequence holds it, else the one that would take it first.
function TG.BagSlot(g, id)
    return TG.SlotFor(g, id)
end

-- Over its slot: each bag trinket centred over the slot it swaps into (beside it, on the left, while the slots go
-- down), the next one for that slot further out, a note's line kept free under each; then the X / Y offset.
function TG.SlotSpots(v, bag, worn)
    local g = v.group
    local E = Engine()
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local bsz = Snap(R(g, "bagSize") or 28, g)
    local down = R(g, "dir") == "down"
    local noteH = R(g, "notes") == true and Snap(14, g) or 0
    local ox = Snap(v.dragX or (R(g, "bagOffX") or 0), g)
    local oy = Snap(v.dragY or (R(g, "bagOffY") or 0), g)
    local function Mid(a, b) return (E and E.FloorPx) and E.FloorPx((a - b) / 2, g) or math.floor((a - b) / 2) end
    local at, count, out = {}, {}, {}
    for i, s in ipairs(worn) do at[s] = i end
    for k, rec in ipairs(bag) do
        local i = at[TG.BagSlot(g, rec.driver.itemID)] or 1
        count[i] = (count[i] or 0) + 1
        local n, base = count[i], (i - 1) * (size + gap)
        local x, y
        if down then
            x, y = -n * (bsz + gap), base + Mid(size, bsz)
        else
            x, y = base + Mid(size, bsz), -n * (bsz + gap + noteH)
        end
        out[k] = { x = x + ox, y = y - oy }
    end
    return out
end

-- Places a group's icons where they belong when what shows changed; repaints the overlays every time. Returns
-- whether a note counts down.
function TG.Draw(v)
    local g, gf = v.group, v.gf
    local E = Engine()
    if not (g and gf and E and E.PlaceKindIcon) then return false end
    -- Nothing on screen: every icon goes (the click spots with them), the swapping carries on
    if TG.Bare(g) and not v.edit then
        if v.sig ~= "bare" then
            v.sig = "bare"
            for _, rec in ipairs(Store().IconsOf(g)) do
                Release(rec)
                v.frames[rec.id] = nil
            end
            for _, ov in pairs(v.ov) do ov:Hide() end
            if v.grip then v.grip:Hide() end
        end
        return false
    end
    local m = TG.Members(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local down = R(g, "dir") == "down"
    local worn = TG.ShownSlots(g)
    local style = TG.Style(g)
    local places = style ~= "bags" and TG.StylePlaces(v, worn, size, gap) or nil
    local bag = places and {} or TG.BagList(g, v.edit)
    local bx, by, across, bsz, bgap = TG.BagSpot(v, #bag)
    local spots = R(g, "bagPlace") == "slot" and TG.SlotSpots(v, bag, worn) or nil
    local parts = { tostring(v.edit), size, gap, tostring(down), bx, by, tostring(across), style }
    for _, s in ipairs(worn) do parts[#parts + 1] = s end
    for i, rec in ipairs(bag) do
        parts[#parts + 1] = rec.id
        if spots then parts[#parts + 1] = spots[i].x .. ":" .. spots[i].y end
    end
    v.marks = {}
    for _, p in ipairs(places or {}) do
        parts[#parts + 1] = p.rec.id .. "@" .. p.x .. ":" .. p.y .. ":" .. p.z
        if p.next then v.marks[p.rec.id] = true end
    end
    local sig = table.concat(parts, ",")
    if sig ~= v.sig then
        v.sig = sig
        local on = {}
        for i, slot in ipairs(worn) do
            local rec = m[slot]
            if rec then
                local step = (i - 1) * (size + gap)
                local f = E.PlaceKindIcon(rec, gf, down and 0 or step, down and step or 0, size, size)
                v.frames[rec.id] = f
                on[rec.id] = true
            end
        end
        for i, rec in ipairs(bag) do
            local step = (i - 1) * (bsz + bgap)
            local x, y = across and (bx + step) or bx, across and by or (by + step)
            if spots then x, y = spots[i].x, spots[i].y end
            local f = E.PlaceKindIcon(rec, gf, x, y, bsz, bsz)
            v.frames[rec.id] = f
            on[rec.id] = true
        end
        for _, p in ipairs(places or {}) do
            local f = E.PlaceKindIcon(p.rec, gf, p.x, p.y, p.z, p.z)
            -- a corner icon sits over its slot's icon
            local slotF = v.frames[m.slot13 and m.slot13.id or 0] or v.frames[m.slot14 and m.slot14.id or 0]
            if f and slotF and style == "corner" then f:SetFrameLevel(slotF:GetFrameLevel() + 8) end
            v.frames[p.rec.id] = f
            on[p.rec.id] = true
        end
        for _, rec in ipairs(Store().IconsOf(g)) do
            if not on[rec.id] then
                Release(rec)
                v.frames[rec.id] = nil
            end
        end
        for id, ov in pairs(v.ov) do
            if not v.frames[id] then ov:Hide() end
        end
        if places then
            TG.Grip(v, 0, 0, true, bsz, 0)
        elseif spots and spots[1] then
            TG.Grip(v, spots[1].x, spots[1].y, true, bsz, #bag)
        else
            TG.Grip(v, bx, by, across, bsz, #bag)
        end
    end
    local ticking = false
    for _, rec in ipairs(Store().IconsOf(g)) do
        local f = v.frames[rec.id]
        if f then
            local ov = TG.Overlay(v, f, rec)
            if PaintOverlay(v, ov, rec) then ticking = true end
        end
    end
    return ticking
end

-- How each slot's sequence shows: "bags" (the slots and the bag row), "corner" (the next one small in a corner of its
-- slot) or "row" (the rest of the sequence in a line from its slot).
function TG.Style(g)
    local s = R(g, "style")
    return (s == "corner" or s == "row") and s or "bags"
end

-- The way a slot's row grows: away from the other slot (one slot alone: right, or down when the slots go down), or
-- down / up (right / left when the slots go down). A pick for the other direction reads as away.
function TG.RowStep(g, i, n)
    local d, down = R(g, "rowDir") or "out", R(g, "dir") == "down"
    if not down then
        if d == "down" then return 0, 1 end
        if d == "up" then return 0, -1 end
        if n == 1 then return 1, 0 end
        -- three slots or more: sideways a row would run into the next slot
        if n > 2 then return 0, -1 end
        return (i == 1) and -1 or 1, 0
    end
    if d == "right" then return 1, 0 end
    if d == "left" then return -1, 0 end
    if n == 1 then return 0, 1 end
    if n > 2 then return -1, 0 end
    return 0, (i == 1) and -1 or 1
end

-- The corner and row styles' icons, from the worn box's top-left (y down): { rec, x, y, z, next } each, on whole units.
function TG.StylePlaces(v, worn, size, gap)
    local g = v.group
    local style = TG.Style(g)
    local m = TG.Members(g)
    local down = R(g, "dir") == "down"
    local out = {}
    for i, slot in ipairs(worn) do
        local step = (i - 1) * (size + gap)
        local sx, sy = down and 0 or step, down and step or 0
        local nxt = TG.NextOf(g, slot)
        if style == "corner" then
            local rec = nxt and m.items[nxt]
            if rec then
                local z = Snap(size * (R(g, "cornerSize") or 40) / 100, g)
                local o = Snap(z * 0.2, g)
                local at = R(g, "cornerAt") or "tr"
                local right, bottom = at == "tr" or at == "br", at == "br" or at == "bl"
                out[#out + 1] = { rec = rec, x = right and (sx + size - z + o) or (sx - o),
                    y = bottom and (sy + size - z + o) or (sy - o), z = z, next = false }
            end
        else
            local cur, other = TG.Worn(slot), TG.Worn(TG.OTHER[slot])
            local list = {}
            local most = ({ next1 = 1, next2 = 2 })[R(g, "rowShow") or "all"] or TG.SEQ_MAX
            for _, e in ipairs(TG.List(slot)) do
                local rec = m.items[e.id]
                if rec and e.id ~= cur and e.id ~= other and TG.InBags(e.id) and #list < most
                    and (R(g, "rowPassive") ~= false or TG.UseOf(e.id) ~= false) then
                    list[#list + 1] = rec
                end
            end
            local r = Snap(size * (R(g, "rowSize") or 70) / 100, g)
            local mid = Snap((size - r) / 2, g)
            local dx, dy = TG.RowStep(g, i, #worn)
            for k, rec in ipairs(list) do
                local x, y
                if dx == 1 then x, y = sx + size + gap + (k - 1) * (r + gap), sy + mid
                elseif dx == -1 then x, y = sx - k * (r + gap), sy + mid
                elseif dy == 1 then x, y = sx + mid, sy + size + gap + (k - 1) * (r + gap)
                else x, y = sx + mid, sy - k * (r + gap) end
                out[#out + 1] = { rec = rec, x = x, y = y, z = r, next = R(g, "rowMark") ~= false and rec.driver.itemID == nxt }
            end
        end
    end
    return out
end

-- With the window open, a grip at the bag row's start drags the whole row; it lets go on whole units.
function TG.Grip(v, bx, by, across, bsz, n)
    local grip = v.grip
    if not grip then
        grip = CreateFrame("Button", nil, v.gf)
        grip.tex = grip:CreateTexture(nil, "ARTWORK")
        grip.tex:SetAllPoints(grip)
        grip.tex:SetColorTexture(0.36, 0.62, 0.94, 0.55)
        grip:SetScript("OnMouseDown", function(self) TG.DragStart(self._tgView) end)
        grip:SetScript("OnMouseUp", function(self) TG.DragStop(self._tgView) end)
        grip:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(Tr("Drag to move the bag trinkets"))
            GameTooltip:Show()
        end)
        grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        v.grip = grip
    end
    grip._tgView = v
    if not (v.edit and n > 0) then
        grip:Hide()
        return
    end
    local g = v.group
    local w = Snap(TG.GRIP / 2, g)
    grip:ClearAllPoints()
    if across then
        grip:SetSize(w, bsz)
        grip:SetPoint("TOPLEFT", v.gf, "TOPLEFT", bx - w - Snap(2, g), -by)
    else
        grip:SetSize(bsz, w)
        grip:SetPoint("TOPLEFT", v.gf, "TOPLEFT", bx, -(by - w - Snap(2, g)))
    end
    grip:SetFrameLevel(v.gf:GetFrameLevel() + 40)
    grip:Show()
end

function TG.DragStart(v)
    if not v or InCombatLockdown() then return end
    local x, y = GetCursorPosition()
    local k = v.gf:GetEffectiveScale()
    v.drag = { x = x / k, y = y / k, ox = R(v.group, "bagOffX") or 0, oy = R(v.group, "bagOffY") or 0 }
    TG.dragView = v
    TG.dragger:Show()
end

-- The live offset while the row moves, whole units.
function TG.DragMove(v, dx, dy)
    if not (v and v.drag) then return end
    v.dragX = math.floor(v.drag.ox + dx + 0.5)
    v.dragY = math.floor(v.drag.oy + dy + 0.5)
    TG.Draw(v)
end

function TG.DragStop(v)
    v = v or TG.dragView
    TG.dragger:Hide()
    TG.dragView = nil
    if not (v and v.drag) then return end
    local x, y = v.dragX, v.dragY
    v.drag, v.dragX, v.dragY = nil, nil, nil
    if x ~= nil then
        Store().SetOverride(v.group, "trinketGroup", "bagOffX", math.max(-200, math.min(200, x)))
        Store().SetOverride(v.group, "trinketGroup", "bagOffY", math.max(-200, math.min(200, y)))
        Changed()
    end
end

TG.dragger = CreateFrame("Frame")
TG.dragger:Hide()
TG.dragger:SetScript("OnUpdate", function()
    local v = TG.dragView
    if not (v and v.drag) then return end
    if not IsMouseButtonDown("LeftButton") then return TG.DragStop(v) end
    local x, y = GetCursorPosition()
    local k = v.gf:GetEffectiveScale()
    TG.DragMove(v, x / k - v.drag.x, y / k - v.drag.y)
end)

-- Repaints every drawn group on the next frame (events come in bursts); a note that counts down keeps a
-- one-second ticker alive, gone with the last one.
function TG.Repaint()
    if TG.painting then return end
    TG.painting = true
    C_Timer.After(0, function()
        TG.painting = false
        local ticking = false
        for _, v in pairs(TG.views) do
            if TG.Draw(v) then ticking = true end
        end
        for _, rec in pairs(TG.smart) do TG.SmartFace(rec) end
        TG.Tick(ticking)
        TG.SyncCatchers()
    end)
end

function TG.Tick(on)
    if on and not TG.ticker then
        TG.ticker = C_Timer.NewTicker(1, function()
            TG.Settle()
            TG.Repaint()
        end)
    elseif not on and TG.ticker then
        TG.ticker:Cancel()
        TG.ticker = nil
    end
end

-- The worn slots' secure buttons: born on UIParent so nothing of ours turns protected, laid over each worn
-- icon out of combat and left as they are in combat.
function TG.Catcher(gid, slot)
    TG.catchers[gid] = TG.catchers[gid] or {}
    local c = TG.catchers[gid][slot]
    if c then return c end
    c = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    c:RegisterForClicks("AnyUp", "AnyDown")
    c:SetAttribute("type", "item")
    c:SetAttribute("item", tostring(TG.INV[slot]))
    c._tgSlot = slot
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetInventoryItem("player", TG.INV[slot])
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:Hide()
    TG.catchers[gid][slot] = c
    return c
end

function TG.SyncCatchers()
    if InCombatLockdown() then
        TG.catchersStale = true
        return
    end
    TG.catchersStale = nil
    TG.SyncSmartCatchers()
    for gid, v in pairs(TG.views) do
        if not v.edit then
            for _, slot in ipairs(TG.WornList(v.group)) do TG.Catcher(gid, slot) end
        end
    end
    for gid, set in pairs(TG.catchers) do
        local v = TG.views[gid]
        local m = v and TG.Members(v.group)
        for slot, c in pairs(set) do
            local rec = m and m[slot]
            local b = rec and v.frames[rec.id]
            local live = v ~= nil and not v.edit and TG.On() and b ~= nil and b:IsShown()
                and not (NS.Conditions and NS.Conditions.IsInert(v.group))
            local l, bt = live and b:GetLeft(), live and b:GetBottom()
            if l and bt then
                local k = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
                c:SetFrameStrata(b:GetFrameStrata())
                c:SetFrameLevel(b:GetFrameLevel() + 40)
                c:ClearAllPoints()
                c:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, bt * k)
                c:SetSize(b:GetWidth() * k, b:GetHeight() * k)
                c:Show()
            else
                c:Hide()
            end
        end
    end
end

-- Smart Trinket: one item icon of a slot's first use trinket that swaps that slot for you

-- Its face: the first use trinket of its sequence, else its first trinket, else what it showed.
function TG.SmartMain(rec)
    local sm = rec.smart
    if not sm then return rec.driver and rec.driver.itemID end
    TG.SmartSeq(rec)
    return TG.MainOf(sm.slot) or (rec.driver and rec.driver.itemID)
end

-- Every Smart Trinket the factory draws now (asked after each rebuild); events run while one or a group is drawn.
function TG.ScanSmart()
    local F, S = NS.Factory, Store()
    local found = {}
    if F and F.frames and S then
        for id in pairs(F.frames) do
            local rec = S.Get(id)
            if rec and rec.kind == "item" and type(rec.smart) == "table" then found[id] = rec end
        end
    end
    TG.smart = found
    local E = Engine()
    TG.smartEdit = (E and E.IsEditMode and E.IsEditMode()) == true
    local any = next(TG.views) ~= nil or next(found) ~= nil
    if any and TG.On() then TG.TakeSeeds() end
    TG.Refresh()
    if any and TG.On() then
        TG.Repaint()
    elseif not next(TG.views) then
        for id, face in pairs(TG.face) do
            if not found[id] then face:Hide() end
        end
        TG.SyncCatchers()
    end
end

-- Face A (Core\AD_GearFace.lua): the icon is always the slot's use item; while another item is worn its picture sits
-- in the corner, and when the use item goes back on the face flips once.
function TG.SmartFace(rec)
    local f = NS.Factory and NS.Factory.frames[rec.id]
    if not f then return end
    local sm = rec.smart
    local px = (Engine() and Engine().UIPx and Engine().UIPx(rec)) or 1
    TG.FaceDraw(rec.id, f, sm.slot, { main = TG.SmartMain(rec), corner = sm.corner ~= false, anim = sm.anim, px = px,
        snap = function(v) return Snap(v, rec) end, view = rec })
end

-- A click on a Smart Gear Icon: its secure button uses what the slot wears; then, when the use item is not on, it goes
-- on (queued in combat).
function TG.SmartClick(rec)
    if not (rec and rec.smart) or TG.smartEdit or not TG.On() then return end
    TG.FaceClick(rec.smart.slot, TG.SmartMain(rec))
end

function TG.SmartCatcher(id)
    return TG.FaceCatcher(id, function()
        local rec = TG.smart[id]
        if not rec then return nil end
        return rec.smart.slot, TG.SmartMain(rec)
    end, function() TG.SmartClick(TG.smart[id]) end)
end

-- Lays each Smart Gear Icon's secure button over its icon (out of combat only), using its slot.
function TG.SyncSmartCatchers()
    for id in pairs(TG.smart) do TG.SmartCatcher(id) end
    for id in pairs(TG.faceCatch) do
        local rec = TG.smart[id]
        local f = rec and NS.Factory and NS.Factory.frames[id]
        local live = f ~= nil and not TG.smartEdit and TG.On() and not (NS.Conditions and NS.Conditions.IsInert(rec))
        TG.FaceLay(id, live and f or nil, rec and rec.smart.slot)
    end
end

-- A new Smart Gear Icon shows its slot's list, or what the slot wears while the list is empty. slot: any of TG.ALL,
-- else Trinket 1.
function TG.NewSmart(dest, layoutId, slot)
    if not TG.scanned then TG.ScanBags() end
    if not TG.INV[slot or ""] then slot = "slot13" end
    local rec = Store().NewIcon("item", { itemID = TG.Worn(slot) }, dest, layoutId, Tr("Smart Gear Icon"))
    if not rec then return nil end
    rec.smart = { slot = slot, corner = true, anim = "flip" }
    -- swapping is what it is for: a slot with no rules yet starts swapping on its own
    if TG.Peek(slot) == nil then TG.Edit(slot).auto = true end
    TG.SmartChanged(rec)
    return rec
end

-- The icon follows its sequence's first use trinket.
function TG.SmartChanged(rec)
    local main = TG.SmartMain(rec)
    if main and rec.driver.itemID ~= main then
        rec.driver.itemID = main
        rec.driver.itemIDs = nil
        rec.name = TG.Name(main)
        Store().Dirty("tree")
    end
    Changed()
end

function TG.SmartSet(rec, field, value)
    rec.smart[field] = value
    TG.SmartChanged(rec)
    TG.Kick()
end

-- A typed item ID joins the sequence. Returns "added", "already", "full", "notTrinket", "notFit" or "bad".
function TG.SmartAdd(rec, text)
    local id = tonumber(text and tostring(text):match("^%s*(%d+)%s*$"))
    if not id or id <= 0 then return "bad" end
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    if loc == nil then
        TG.Ask(id)
        return "bad", id
    end
    local slot = rec.smart.slot
    if not TG.Fits(id, slot) then return (slot == "slot13" or slot == "slot14") and "notTrinket" or "notFit", id end
    return TG.SeqAdd(rec, slot, id), id
end

-- Events, only while a group or a Smart Trinket is drawn

function TG.Place(group, gf, editMode)
    if not TG.On() then
        TG.Release(group)
        gf:SetSize(1, 1)
        return
    end
    if not TG.scanned then TG.ScanBags() end
    TG.Sync(group)
    local v = TG.views[group.id] or { frames = {}, ov = {} }
    TG.views[group.id] = v
    if v.edit ~= (editMode == true) or v.gf ~= gf then v.sig = nil end
    v.group, v.gf, v.edit = group, gf, editMode == true
    v.sig = nil
    if TG.Bare(group) and not v.edit then
        gf:SetSize(1, 1)
    else
        gf:SetSize(TG.FrameSize(group))
    end
    TG.TakeSeeds()
    TG.Refresh()
    TG.Draw(v)
    TG.Repaint()
end

function TG.Release(group)
    local v = TG.views[group.id]
    if v then
        for _, rec in ipairs(Store().IconsOf(group)) do Release(rec) end
        for _, ov in pairs(v.ov) do ov:Hide() end
        if v.grip then v.grip:Hide() end
        TG.views[group.id] = nil
    end
    TG.SyncCatchers()
    TG.Refresh()
end

if NS.Events and NS.Events.OnMessage then NS.Events.OnMessage("AD_VISIBILITY", "TrinketGroup", TG.ScanSmart) end
-- A slot's icons on screen, for Smart Gear's "Show on screen": its Smart Gear Icons and its icon in each Smart Gear
-- Group that shows the slot (a group only puts slot icons together), loaded ones first, then by id.
function TG.IconsOf(key)
    local S, out = Store(), {}
    if not (S and TG.INV[key or ""]) then return out end
    S.EachRecord(function(_, rec)
        if rec.type == "icon" and rec.kind == "item" and type(rec.smart) == "table" and rec.smart.slot == key then
            out[#out + 1] = rec
        elseif rec.type == "group" and rec.groupKind == "trinket" and TG.SlotOn(rec, key)
            and S.Resolve(rec, "trinketGroup", "onScreen") ~= "none" then
            out[#out + 1] = TG.Members(rec)[key]
        end
    end)
    local up = {}
    for _, rec in ipairs(out) do up[rec] = S.IsLoaded(rec) == true end
    table.sort(out, function(a, b)
        if up[a] ~= up[b] then return up[a] end
        return a.id < b.id
    end)
    return out
end

function TG.IconOf(key) return TG.IconsOf(key)[1] end

-- A new Smart Gear Icon of a slot, in the given layout or the first one this character loads. Nil for "sets".
function TG.MakeIcon(key, layoutId)
    local S = Store()
    if not (S and TG.INV[key or ""]) then return nil end
    if not layoutId then
        for _, l in ipairs(S.Layouts()) do
            if S.IsLoaded(l) then
                layoutId = l.id
                break
            end
        end
    end
    if not layoutId then return nil end
    return TG.NewSmart(nil, layoutId, key)
end

-- Opens an icon's editor in the options window (out of combat).
function TG.JumpTo(rec)
    local O = NS.Options
    if not (rec and O and O.Open and O.SelectIconHome) or InCombatLockdown() then return false end
    O.Open()
    O.SelectIconHome(rec)
    return true
end

-- The engine's host in Arc Auras: its saved rules, the conditions module's reads and watches, the talent catalog and
-- the panel's words. Then the hooks the engine calls by name: repaints, tracking, keys, what is drawn.
TG.SetHost({
    -- Smart Gear's one switch (Modules\AD_SmartGear.lua); the standalone, when it runs, is on by being there
    On = function()
        local SG = NS.SmartGear
        if SG and SG.IsOn then return SG.Standalone() or SG.IsOn() end
        return true
    end,
    Gear = function() return Store().Gear() end,
    CharKey = function() return Store().CharKey() end,
    SpecID = function()
        local S = Store()
        return S and S.CurSpecID and S.CurSpecID() or nil
    end,
    Read = function(k)
        local C = NS.Conditions
        return C ~= nil and C.Read ~= nil and C.Read(k) == true
    end,
    Watch = function(keys, fn)
        local C = NS.Conditions
        if C and C.Watch then C.Watch("TrinketGroup", keys, fn) end
    end,
    TalentsMet = function(l) return NS.Store == nil or NS.Store.TalentsMet(l) end,
    TalentEvents = function()
        local cat = NS.TalentCatalog
        return (cat and cat.ValidEvents and cat.ValidEvents()) or {}
    end,
    Vocab = function() return (NS.Conditions and NS.Conditions.VOCAB) or {} end,
    Tr = Tr,
})

-- Smart Gear's switch turned: the groups and icons draw or go, and swapping arms or stops.
local SG = NS.SmartGear
if SG and SG.OnSwitch then
    SG.OnSwitch(function()
        Changed()
        TG.Refresh()
        -- what the search offers (the Add window's Smart Gear squares) follows the switch
        local O = NS.Options
        if O and O.Search and O.Search.Stale then O.Search.Stale() end
    end)
end

-- Rules changed: the Smart Gear Icons follow their slot's first use item, and the groups redraw.
function TG.OnRules(o, slot)
    if type(o) == "table" and type(o.smart) == "table" then
        TG.SmartChanged(o)
    else
        for _, rec in pairs(TG.smart) do
            if slot == nil or rec.smart.slot == slot then TG.SmartChanged(rec) end
        end
        Changed()
    end
end

-- A group shows what its slots swap as item icons.
function TG.Track(o, id)
    if type(o) == "table" and o.type == "group" and not TG.Members(o).items[id] then TG.SetTracked(o, id, true) end
end

-- Each view's own Swaps on its own key: { view, key }.
function TG.AutoKeys()
    local out = {}
    for _, v in pairs(TG.views) do
        out[#out + 1] = { v.group, TG.Conf(v.group).autoKey }
        for slot, key in pairs(TG.Conf(v.group).slotKeys or {}) do out[#out + 1] = { { slotView = slot }, key } end
    end
    for _, rec in pairs(TG.smart) do out[#out + 1] = { rec, rec.smart.autoKey } end
    return out
end

function TG.Shown() return next(TG.views) ~= nil or next(TG.smart) ~= nil end

-- An item's data came in: the open panel redraws.
function TG.ItemInfo()
    local O, E = NS.Options, Engine()
    if O and O.RefreshAll and E and E.IsEditMode and E.IsEditMode() then O.RefreshAll() end
end

if NS.LayoutEngine and NS.LayoutEngine.RegisterGroupKind then
    NS.LayoutEngine.RegisterGroupKind("trinket", { place = TG.Place, release = TG.Release,
        -- its slots, on screen or not (Engine.IconsBox)
        box = function(g)
            local w, h = TG.FrameSize(g)
            return w, h, 0
        end,
        bare = function(g) return TG.On() and TG.Bare(g) and not (TG.views[g.id] and TG.views[g.id].edit) end })
end
