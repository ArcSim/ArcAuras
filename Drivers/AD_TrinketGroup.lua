-- AD_TrinketGroup: the Trinket Group, a group kind that shows the two worn trinket slots and the bag trinkets it tracks.
-- It alone draws inside a Trinket Group's frame (the layout engine calls it as the "trinket" kind) and swaps trinkets for it.
-- Item cooldowns read plain; the game swaps trinkets only out of combat, so a click in combat queues the swap for combat
-- end, and a worn slot uses its trinket through a secure button laid over its icon while out of combat.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("AD_TrinketGroup") or C_Timer
local CreateFrame = NS.Perf and NS.Perf.Frames("TrinketGroup") or function(...) return CreateFrame(...) end

local TG = {}
NS.TrinketGroup = TG

TG.SLOTS = { "slot13", "slot14" }
TG.INV = { slot13 = 13, slot14 = 14 }
TG.OTHER = { slot13 = "slot14", slot14 = "slot13" }
TG.WORD = { slot13 = "Slot 1", slot14 = "Slot 2" }
-- putting a use trinket on locks it this long; a cooldown no longer than this counts as ready
TG.LOCK = 30
-- how long a used trinket's buff is taken to last when its aura cannot be read
TG.BUFF_GUESS = 20
TG.GOLD = { 0.95, 0.76, 0.30 }
TG.QUEUED = { 0.95, 0.76, 0.31 }
TG.GREEN = { 0.44, 0.80, 0.50 }
TG.NOTE = { 0.66, 0.72, 0.80 }

TG.views = {}     -- [groupId] = what the group draws: { gf, group, edit, worn = { [slot] = icon }, bag = { icon, ... } }
TG.catchers = {}  -- [groupId] = { [slot] = the secure button over that worn icon }
TG.queue = {}     -- [slot] = itemID clicked in combat, worn when combat ends
TG.hold = {}      -- [slot] = itemID the player put on; auto swapping leaves the slot to it
TG.bags = {}      -- { { id, bag, slot }, ... } the trinkets in the bags at the last look
TG.spellOf = {}   -- [itemID] = its use spell, true for one with no ID, false for a passive trinket
TG.shown = {}     -- [icon] = the cooldown it shows, so a repaint never restarts the swipe

local function Store() return NS.Store end
local function Engine() return NS.LayoutEngine end
local function R(g, f) return Store().Resolve(g, "trinketGroup", f) end
local function RS(g, f) return Store().Resolve(g, "trinketSwap", f) end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Tr(s) return (NS.AT and NS.AT.Tr) and NS.AT.Tr(s) or s end

local function Snap(v, g)
    local E = Engine()
    return (E and E.Snap) and E.Snap(v, g) or math.floor(v + 0.5)
end

local function Px(g)
    local E = Engine()
    return (E and E.UIPx and E.UIPx(g)) or 1
end

local EquipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName

function TG.On()
    local S = Store()
    return S ~= nil and S.GetSetting("trinketGroup") ~= false
end

-- Reads

function TG.Worn(slot)
    local id = GetInventoryItemID("player", TG.INV[slot])
    if id and Plain(id) then return id end
    return nil
end

function TG.IsTrinket(id)
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    return loc == "INVTYPE_TRINKET"
end

-- Seconds left on a trinket's cooldown (0 when ready), then its start and duration; nil when the game hides
-- it. Worn ones read their slot, the rest their item.
function TG.Left(id, slot)
    local s, d
    if slot then
        s, d = GetInventoryItemCooldown("player", TG.INV[slot])
    else
        s, d = C_Container.GetItemCooldown(id)
    end
    if not (Plain(s) and Plain(d)) then return nil end
    if type(s) ~= "number" or type(d) ~= "number" or s <= 0 or d <= 1.5 then return 0, 0, 0 end
    local left = s + d - GetTime()
    if left <= 0 then return 0, 0, 0 end
    return left, s, d
end

-- A trinket with a use; nil while the game has not loaded the item yet (asked for, and redrawn when it comes).
function TG.UseOf(id)
    local v = TG.spellOf[id]
    if v ~= nil then return v end
    local name, spellID = C_Item.GetItemSpell(id)
    if name then
        v = spellID or true
    elseif C_Item.GetItemNameByID(id) then
        v = false
    else
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        TG.WantInfo()
        return nil
    end
    TG.spellOf[id] = v
    return v
end

function TG.IsUse(id)
    local v = TG.UseOf(id)
    return v ~= nil and v ~= false
end

function TG.ScanBags()
    wipe(TG.bags)
    local last = tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4
    for bag = 0, last do
        for s = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, s)
            if id and Plain(id) and TG.IsTrinket(id) then TG.bags[#TG.bags + 1] = { id = id, bag = bag, slot = s } end
        end
    end
    TG.scanned = true
end

function TG.InBags(id)
    for _, b in ipairs(TG.bags) do
        if b.id == id then return true end
    end
    return false
end

-- Every trinket worn or in the bags, once each: { { id, where = "slot13" | "slot14" | "bag" }, ... }.
function TG.Owned()
    if not TG.scanned then TG.ScanBags() end
    local out, seen = {}, {}
    for _, slot in ipairs(TG.SLOTS) do
        local id = TG.Worn(slot)
        if id and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, where = slot }
        end
    end
    for _, b in ipairs(TG.bags) do
        if not seen[b.id] then
            seen[b.id] = true
            out[#out + 1] = { id = b.id, where = "bag" }
        end
    end
    return out
end

function TG.Name(id)
    local n = C_Item.GetItemNameByID(id)
    return (n and Plain(n)) and n or ("Item " .. id)
end

-- The group's picks

function TG.Conf(g)
    local t = g.trinket
    if type(t) ~= "table" then
        t = {}
        g.trinket = t
    end
    t.tracked = t.tracked or {}
    t.slotOf = t.slotOf or {}
    t.order = t.order or {}
    t.order.slot13 = t.order.slot13 or {}
    t.order.slot14 = t.order.slot14 or {}
    t.fallback = t.fallback or {}
    return t
end

-- A new group tracks every trinket the player carries, each slot falling back to the passive one it wears.
function TG.Seed(g)
    local t = TG.Conf(g)
    if t.seeded then return end
    for _, o in ipairs(TG.Owned()) do
        t.tracked[o.id] = true
        if o.where ~= "bag" and TG.UseOf(o.id) == false then t.fallback[o.where] = o.id end
    end
    t.seeded = true
end

-- The use trinkets a slot swaps between, first first: the saved order, then the others that may go there.
function TG.OrderFor(g, slot)
    local t = TG.Conf(g)
    local owned, out, seen = TG.Owned(), {}, {}
    local function Fits(id)
        local so = t.slotOf[id]
        return t.tracked[id] == true and (so == nil or so == slot) and TG.UseOf(id) ~= false
    end
    for _, id in ipairs(t.order[slot]) do
        if not seen[id] and Fits(id) then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    local rest = {}
    for _, o in ipairs(owned) do
        if not seen[o.id] and Fits(o.id) then
            seen[o.id] = true
            rest[#rest + 1] = o.id
        end
    end
    table.sort(rest, function(a, b) return TG.Name(a) < TG.Name(b) end)
    for _, id in ipairs(rest) do out[#out + 1] = id end
    return out
end

-- The slot a bag trinket goes in: its own pick, else the one whose trinket does least now (empty, passive,
-- longest cooldown left, then Slot 1).
function TG.SlotFor(g, id)
    local so = TG.Conf(g).slotOf[id]
    if so then return so end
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

function TG.SetTracked(g, id, on)
    TG.Conf(g).tracked[id] = on and true or nil
    Changed()
end

function TG.SetSlotOf(g, id, slot)
    TG.Conf(g).slotOf[id] = (slot == "slot13" or slot == "slot14") and slot or nil
    Changed()
end

function TG.SetFallback(g, slot, id)
    TG.Conf(g).fallback[slot] = id
    Changed()
end

-- Moves a trinket one place up (-1) or down (1) in a slot's order.
function TG.Move(g, slot, id, dir)
    local list = TG.OrderFor(g, slot)
    for i, x in ipairs(list) do
        if x == id then
            local j = i + dir
            if j < 1 or j > #list then return end
            list[i], list[j] = list[j], list[i]
            TG.Conf(g).order[slot] = list
            Changed()
            return
        end
    end
end

-- Swapping

-- The group whose rules swap trinkets: the first drawn, active one with Swap on its own.
function TG.Driver()
    local best
    for id, v in pairs(TG.views) do
        local g = v.group
        if not v.edit and RS(g, "auto") == true and not (NS.Conditions and NS.Conditions.IsInert(g)) then
            if not best or id < best.id then best = g end
        end
    end
    return best
end

function TG.Equip(id, slot, manual)
    if InCombatLockdown() or CursorHasItem() or not EquipByName then return false end
    EquipByName(id, TG.INV[slot])
    local at = GetTime()
    TG.pending = { slot = slot, id = id, at = at }
    if manual then TG.hold[slot] = id end
    C_Timer.After(2, function()
        if TG.pending and TG.pending.at == at then
            TG.pending = nil
            TG.Kick()
        end
    end)
    return true
end

-- A used trinket's buff is still up: its aura when that reads, else the first seconds of its cooldown.
function TG.BuffUp(id, slot)
    local spell = TG.UseOf(id)
    local _, s, d = TG.Left(id, slot)
    if not s or s == 0 or d <= TG.LOCK then return false end
    if type(spell) == "number" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local a = C_UnitAuras.GetPlayerAuraBySpellID(spell) -- raw-id: the trinket's own use spell, as the game names it
        if Plain(a) then return a ~= nil end
    end
    return GetTime() - s < TG.BUFF_GUESS
end

local function Ready(left, dur, readyAt)
    return left ~= nil and (left <= readyAt or (dur or 0) <= TG.LOCK)
end

-- Out of combat: a queued click goes on first, then the driving group's rules wear in each slot the first
-- ready trinket of its order, else its fallback. One swap at a time; the next waits for the slot to change.
function TG.Settle()
    if not TG.On() or InCombatLockdown() or TG.pending or CursorHasItem() then return end
    for _, slot in ipairs(TG.SLOTS) do
        local id = TG.queue[slot]
        if id then
            TG.queue[slot] = nil
            if TG.Worn(slot) ~= id and (TG.InBags(id) or TG.Worn(TG.OTHER[slot]) == id) then
                TG.Equip(id, slot, true)
                return
            end
        end
    end
    local g = TG.Driver()
    if not g then return end
    if RS(g, "notDead") and UnitIsDeadOrGhost("player") then return TG.Retry() end
    if RS(g, "notCasting") and (UnitCastingInfo("player") or UnitChannelInfo("player")) then return TG.Retry() end
    local t, readyAt = TG.Conf(g), RS(g, "readyAt") or 30
    for _, slot in ipairs(TG.SLOTS) do
        local cur, other = TG.Worn(slot), TG.Worn(TG.OTHER[slot])
        local curLeft, _, curDur = 0, 0, 0
        if cur then curLeft, _, curDur = TG.Left(cur, slot) end
        if curLeft ~= nil then
            local curBusy = cur ~= nil and TG.IsUse(cur) and not Ready(curLeft, curDur, readyAt)
            if TG.hold[slot] and (TG.hold[slot] ~= cur or curBusy) then TG.hold[slot] = nil end
            local waiting = RS(g, "waitBuff") and cur and TG.BuffUp(cur, slot)
            if not TG.hold[slot] and not waiting then
                local pick
                for _, id in ipairs(TG.OrderFor(g, slot)) do
                    if id ~= other and (id == cur or TG.InBags(id)) then
                        local l, _, d
                        if id == cur then l, d = curLeft, curDur else l, _, d = TG.Left(id) end
                        if Ready(l, d, readyAt) then
                            pick = id
                            break
                        end
                    end
                end
                local fb = t.fallback[slot]
                if fb and (fb == other or not (fb == cur or TG.InBags(fb))) then fb = nil end
                local want = pick or fb
                if want and want ~= cur and (pick or not cur or curBusy) then
                    TG.Equip(want, slot, false)
                    return
                end
            end
        end
    end
end

function TG.Retry()
    if TG.retrying then return end
    TG.retrying = true
    C_Timer.After(1, function()
        TG.retrying = false
        TG.Kick()
    end)
end

-- One settle and repaint a moment after a burst of events.
function TG.Kick()
    if TG.kicked then return end
    TG.kicked = true
    C_Timer.After(0.2, function()
        TG.kicked = false
        TG.Settle()
        TG.Repaint()
    end)
end

-- Clicks

function TG.ClickBag(icon, button)
    local v = icon._tgView
    local id = icon._tgId
    if not (v and id) or v.edit or not TG.On() then return end
    if NS.Conditions and NS.Conditions.IsInert(v.group) then return end
    for _, s in ipairs(TG.SLOTS) do
        if TG.queue[s] == id then
            TG.queue[s] = nil
            TG.Repaint()
            return
        end
    end
    local slot = TG.SlotFor(v.group, id)
    if button == "RightButton" then slot = TG.OTHER[slot] end
    if InCombatLockdown() then
        TG.queue[slot] = id
        TG.Repaint()
        return
    end
    TG.Equip(id, slot, true)
end

local function Tooltip(icon)
    if not icon._tgId then return end
    GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
    if icon._tgSlot then
        GameTooltip:SetInventoryItem("player", TG.INV[icon._tgSlot])
    else
        GameTooltip:SetItemByID(icon._tgId)
    end
    GameTooltip:Show()
end

-- Drawing

local function Edge(b)
    local t = b:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 1, 1, 1)
    return t
end

function TG.MakeIcon(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.edges = { Edge(b), Edge(b), Edge(b), Edge(b) }
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetDrawEdge(false)
    b.cd:SetSwipeColor(0, 0, 0, 0.7)
    b.top = CreateFrame("Frame", nil, b)
    b.top:SetAllPoints(b)
    b.top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
    b.badge = b.top:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.band = b.top:CreateTexture(nil, "ARTWORK")
    b.band:SetColorTexture(TG.QUEUED[1], TG.QUEUED[2], TG.QUEUED[3], 0.9)
    b.word = b.top:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.word:SetFont(STANDARD_TEXT_FONT, 8, "")
    b.word:SetTextColor(0.1, 0.08, 0.02)
    b.word:SetText(Tr("QUEUED"))
    b.note = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.note:SetWordWrap(false)
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", TG.ClickBag)
    return b
end

-- Sizes and places one icon: a square of `size` at (x, y) from the group frame's top-left, its border one
-- physical pixel (two while it glows), every length whole pixels.
local function Lay(b, gf, g, x, y, size, glow)
    local px = Px(g)
    local th = glow and px * 2 or px
    b:SetSize(size, size)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", gf, "TOPLEFT", x, y)
    local e = b.edges
    e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(th)
    e[2]:ClearAllPoints(); e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(th)
    e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", 0, -th); e[3]:SetPoint("BOTTOMLEFT", 0, th); e[3]:SetWidth(th)
    e[4]:ClearAllPoints(); e[4]:SetPoint("TOPRIGHT", 0, -th); e[4]:SetPoint("BOTTOMRIGHT", 0, th); e[4]:SetWidth(th)
    b.art:ClearAllPoints()
    b.art:SetPoint("TOPLEFT", th, -th)
    b.art:SetPoint("BOTTOMRIGHT", -th, th)
    b.cd:ClearAllPoints()
    b.cd:SetPoint("TOPLEFT", th, -th)
    b.cd:SetPoint("BOTTOMRIGHT", -th, th)
    local bh = Snap(math.max(10, size * 0.3), g)
    b.band:ClearAllPoints()
    b.band:SetPoint("BOTTOMLEFT", th, th)
    b.band:SetPoint("BOTTOMRIGHT", -th, th)
    b.band:SetHeight(bh)
    b.word:ClearAllPoints()
    b.word:SetPoint("CENTER", b.band, "CENTER", 0, 0)
    b.badge:ClearAllPoints()
    b.badge:SetPoint("TOPLEFT", th + px, -th - px)
    b.note:ClearAllPoints()
    b.note:SetPoint("TOP", b, "BOTTOM", 0, -Snap(2, g))
end

local function Mmss(n)
    n = math.ceil(n)
    return ("%d:%02d"):format(math.floor(n / 60), n % 60)
end

-- What happens next, under a bag trinket.
function TG.NoteFor(g, id)
    for _, s in ipairs(TG.SLOTS) do
        if TG.queue[s] == id then return Tr("Queued for %s"):format(Tr(TG.WORD[s])), TG.QUEUED end
    end
    if RS(g, "auto") ~= true or TG.Driver() ~= g then return nil end
    local listed = false
    for _, s in ipairs(TG.SLOTS) do
        for _, x in ipairs(TG.OrderFor(g, s)) do
            if x == id then listed = true end
        end
    end
    if not listed then return nil end
    local left, _, d = TG.Left(id)
    if left == nil or left <= 0 then return nil end
    local readyAt = RS(g, "readyAt") or 30
    if Ready(left, d, readyAt) then
        if InCombatLockdown() then return Tr("After combat"), TG.GREEN end
        return Tr("Swaps in now"), TG.GREEN
    end
    return Tr("Back in %s"):format(Mmss(left - readyAt)), nil
end

local function Quality(id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if q and C_Item.GetItemQualityColor then
        local r, gg, b = C_Item.GetItemQualityColor(q)
        if r then return r, gg, b end
    end
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.5, 0.5, 0.5
end

local function EmptyArt()
    local _, tex = GetInventorySlotInfo("Trinket0Slot")
    return tex or 136528
end

-- Paints one icon: its art, cooldown, border, badge, queued band and note. Returns whether a note counts down.
local function Paint(b, g, id, slot, alpha)
    b._tgId, b._tgSlot = id, slot
    local left, s, d = 0, 0, 0
    if id then left, s, d = TG.Left(id, slot) end
    if id then
        b.art:SetTexture((slot and GetInventoryItemTexture("player", TG.INV[slot])) or C_Item.GetItemIconByID(id))
        b.art:SetDesaturated(false)
    else
        b.art:SetTexture(EmptyArt())
        b.art:SetDesaturated(true)
    end
    if left ~= nil then
        local was = TG.shown[b]
        if s > 0 then
            if not (was and was[1] == s and was[2] == d) then
                b.cd:SetCooldown(s, d)
                TG.shown[b] = { s, d }
            end
        elseif was then
            b.cd:Clear()
            TG.shown[b] = nil
        end
    end
    b.cd:SetHideCountdownNumbers(R(g, "cdNumbers") ~= true)
    local glow = slot ~= nil and id ~= nil and left == 0 and TG.IsUse(id)
    local r, gg, bb = 0.3, 0.3, 0.3
    if glow then r, gg, bb = TG.GOLD[1], TG.GOLD[2], TG.GOLD[3]
    elseif id then r, gg, bb = Quality(id) end
    for _, e in ipairs(b.edges) do e:SetVertexColor(r, gg, bb, 1) end
    b.badge:SetShown(slot ~= nil and R(g, "slotBadge") == true)
    b.badge:SetText(slot == "slot14" and "2" or "1")
    local queued = false
    for _, q in ipairs(TG.SLOTS) do
        if id and TG.queue[q] == id then queued = true end
    end
    b.band:SetShown(queued)
    b.word:SetShown(queued)
    local text, col
    if id and not slot and R(g, "notes") == true then text, col = TG.NoteFor(g, id) end
    col = col or TG.NOTE
    b.note:SetText(text or "")
    b.note:SetTextColor(col[1], col[2], col[3])
    b.note:SetShown(text ~= nil)
    b:SetAlpha(alpha or 1)
    b:Show()
    return glow, text ~= nil and text:find("%d:%d%d") ~= nil
end

-- The bag trinkets the group shows, by name: every tracked one in the bags; with the panel open the ones its
-- Show pick hides now are kept, faint, so they can be set up.
function TG.BagList(g, edit)
    local t, out = TG.Conf(g), {}
    local show = R(g, "bagShow")
    if show == "never" and not edit then return out end
    local ids, seen = {}, {}
    for _, b in ipairs(TG.bags) do
        if t.tracked[b.id] and not seen[b.id] and TG.Worn("slot13") ~= b.id and TG.Worn("slot14") ~= b.id then
            seen[b.id] = true
            ids[#ids + 1] = b.id
        end
    end
    table.sort(ids, function(a, b) return TG.Name(a) < TG.Name(b) end)
    for _, id in ipairs(ids) do
        local left = TG.Left(id) or 0
        local queued = TG.queue.slot13 == id or TG.queue.slot14 == id
        local on = show == "always" or (show == "cd" and left > 0) or (show == "ready" and left == 0) or queued
        if on or edit then out[#out + 1] = { id = id, faint = not on } end
    end
    return out
end

function TG.WornList(g)
    local w = R(g, "wornShow")
    if w == "slot13" or w == "slot14" then return { w } end
    return { "slot13", "slot14" }
end

-- The worn row's size, which is the group frame's: the slots and the notes' line under them.
function TG.FrameSize(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local n = #TG.WornList(g)
    local noteH = R(g, "notes") == true and Snap(14, g) or 0
    return n * size + (n - 1) * gap, size + noteH
end

-- Draws a group's icons: the worn row fills its frame, the bag row hangs off the side it is set to.
function TG.Draw(v)
    local g, gf = v.group, v.gf
    if not (g and gf) then return false end
    local size, bsz = Snap(R(g, "size") or 36, g), Snap(R(g, "bagSize") or 28, g)
    local gap = Snap(R(g, "spacing") or 4, g)
    local noteH = R(g, "notes") == true and Snap(14, g) or 0
    local ticking = false
    local used = {}
    local wornW = 0
    for i, slot in ipairs(TG.WornList(g)) do
        local b = v.worn[slot]
        if not b then
            b = TG.MakeIcon(gf)
            b._tgView = v
            b:SetScript("OnClick", nil)
            v.worn[slot] = b
        end
        if b:GetParent() ~= gf then b:SetParent(gf) end
        used[b] = true
        local id = TG.Worn(slot)
        local glow = id ~= nil and TG.IsUse(id) and (TG.Left(id, slot) == 0)
        Lay(b, gf, g, (i - 1) * (size + gap), 0, size, glow)
        -- its secure button over it takes the clicks and shows the tooltip
        b:EnableMouse(false)
        Paint(b, g, id, slot, 1)
        wornW = i * size + (i - 1) * gap
    end
    for slot, b in pairs(v.worn) do
        if not used[b] then b:Hide() end
    end
    local list = TG.BagList(g, v.edit)
    local m = #list
    local bagW, bagH = m * bsz + math.max(0, m - 1) * gap, bsz + noteH
    local place = R(g, "bagPlace")
    local E = Engine()
    local function Mid(a, b) return (E and E.FloorPx) and E.FloorPx((a - b) / 2, g) or math.floor((a - b) / 2) end
    local bx, by
    if place == "below" then bx, by = Mid(wornW, bagW), -(size + noteH + gap)
    elseif place == "left" then bx, by = -(bagW + gap), 0
    elseif place == "right" then bx, by = wornW + gap, 0
    else bx, by = Mid(wornW, bagW), bagH + gap end
    for i, e in ipairs(list) do
        local b = v.bag[i]
        if not b then
            b = TG.MakeIcon(gf)
            b._tgView = v
            v.bag[i] = b
        end
        if b:GetParent() ~= gf then b:SetParent(gf) end
        Lay(b, gf, g, bx + (i - 1) * (bsz + gap), by, bsz, false)
        b:EnableMouse(not v.edit)
        local _, counts = Paint(b, g, e.id, nil, e.faint and 0.3 or 1)
        ticking = ticking or counts
    end
    for i = m + 1, #v.bag do v.bag[i]:Hide() end
    return ticking
end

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
    for gid, v in pairs(TG.views) do
        if not v.edit then
            for _, slot in ipairs(TG.WornList(v.group)) do TG.Catcher(gid, slot) end
        end
    end
    for gid, set in pairs(TG.catchers) do
        local v = TG.views[gid]
        for slot, c in pairs(set) do
            local b = v and v.worn[slot]
            local live = v ~= nil and not v.edit and TG.On() and b ~= nil and b:IsShown()
                and not (NS.Conditions and NS.Conditions.IsInert(v.group))
            local l, bt = live and b:GetLeft(), live and b:GetBottom()
            if l and bt then
                local k = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
                c:SetFrameStrata(b:GetFrameStrata())
                c:SetFrameLevel(b:GetFrameLevel() + 10)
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

-- Events, only while a group is drawn

TG.frame = CreateFrame("Frame")
TG.EVENTS = { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED" }

function TG.Arm(on)
    if on == TG.armed then return end
    TG.armed = on
    for _, e in ipairs(TG.EVENTS) do
        if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
    end
    if not on then
        TG.frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        TG.Tick(false)
    end
end

function TG.WantInfo()
    if TG.armed then TG.frame:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
end

TG.frame:SetScript("OnEvent", function(_, event, a1)
    if event == "PLAYER_EQUIPMENT_CHANGED" then
        if a1 ~= 13 and a1 ~= 14 then return end
        TG.pending = nil
        TG.ScanBags()
        TG.Kick()
    elseif event == "BAG_UPDATE_DELAYED" then
        TG.ScanBags()
        TG.Kick()
    elseif event == "BAG_UPDATE_COOLDOWN" then
        TG.Repaint()
    elseif event == "PLAYER_REGEN_DISABLED" then
        TG.SyncCatchers()
        TG.Repaint()
    elseif event == "PLAYER_REGEN_ENABLED" then
        for _, s in ipairs(TG.SLOTS) do
            if TG.hold[s] and not TG.IsUse(TG.hold[s]) then TG.hold[s] = nil end
        end
        TG.Kick()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        TG.frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        TG.Repaint()
    end
end)

-- The group kind

function TG.Place(group, gf, editMode)
    if not TG.On() then
        TG.Release(group)
        gf:SetSize(1, 1)
        return
    end
    if not TG.scanned then TG.ScanBags() end
    TG.Seed(group)
    local v = TG.views[group.id] or { worn = {}, bag = {} }
    TG.views[group.id] = v
    v.group, v.gf, v.edit = group, gf, editMode == true
    gf:SetSize(TG.FrameSize(group))
    TG.Arm(true)
    TG.Draw(v)
    TG.Repaint()
    TG.Kick()
end

function TG.Release(group)
    local v = TG.views[group.id]
    if v then
        for _, b in pairs(v.worn) do b:Hide() end
        for _, b in ipairs(v.bag) do b:Hide() end
        TG.views[group.id] = nil
    end
    TG.SyncCatchers()
    if next(TG.views) == nil then TG.Arm(false) end
end

if NS.LayoutEngine and NS.LayoutEngine.RegisterGroupKind then
    NS.LayoutEngine.RegisterGroupKind("trinket", { place = TG.Place, release = TG.Release })
end
