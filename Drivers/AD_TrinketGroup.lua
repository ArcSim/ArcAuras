-- AD_TrinketGroup: the Trinket Group, a group kind that shows the two worn trinket slots and the bag trinkets it tracks.
-- It alone places a Trinket Group's icons (the layout engine calls it as the "trinket" kind) and swaps trinkets for it:
-- each worn slot is a trinket icon and each tracked bag trinket an item icon, so every look, text and effect comes from
-- the icons' own editor. Item cooldowns read plain; the game swaps trinkets only out of combat, so a click in combat
-- queues the swap for combat end, and a worn slot uses its trinket through a secure button laid over it out of combat.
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
-- the conditions a trinket may be worn while (the conditions module's keys)
TG.WHILE = { "mounted", "flying", "swimming", "resting", "instance", "openWorld" }
TG.QUEUED = { 0.95, 0.76, 0.31 }
TG.GREEN = { 0.44, 0.80, 0.50 }
TG.RED = { 0.94, 0.54, 0.59 }
TG.NOTE = { 0.66, 0.72, 0.80 }
TG.GRIP = 10

TG.views = {}     -- [groupId] = { gf, group, edit, sig, frames = { [recId] = icon frame }, ov = { [recId] = overlay } }
TG.catchers = {}  -- [groupId] = { [slot] = the secure button over that worn slot }
TG.queue = {}     -- [slot] = itemID clicked in combat, worn when combat ends
TG.hold = {}      -- [slot] = itemID the player put on; auto swapping leaves the slot to it
TG.prev = {}      -- [slot] = what a Wear While rule took off, put back when it ends
TG.bags = {}      -- { { id, bag, slot }, ... } the trinkets in the bags at the last look
TG.spellOf = {}   -- [itemID] = its use spell, true for one with no ID, false for a passive trinket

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
        TG.Ask(id)
        return nil
    end
    TG.spellOf[id] = v
    return v
end

function TG.IsUse(id)
    local v = TG.UseOf(id)
    return v ~= nil and v ~= false
end

-- An item the game has not loaded (one in the bank, one typed in): asked for once, every view and the panel
-- redrawn when it comes.
function TG.Ask(id)
    TG.asked = TG.asked or {}
    if TG.asked[id] then return end
    TG.asked[id] = true
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    TG.frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
end

function TG.Name(id)
    local n = C_Item.GetItemNameByID(id)
    if n and Plain(n) then return n end
    TG.Ask(id)
    return Tr("Item") .. " " .. id
end

function TG.Art(id)
    local tex = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if not tex then TG.Ask(id) end
    return tex or 134400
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
    if not TG.scanned then TG.ScanBags() end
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

-- Where a trinket is now: "slot13", "slot14", "bag" or "away" (the bank, or not carried).
function TG.Where(id)
    for _, slot in ipairs(TG.SLOTS) do
        if TG.Worn(slot) == id then return slot end
    end
    return TG.InBags(id) and "bag" or "away"
end

-- The group's picks and icons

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
    t.whileRules = t.whileRules or {}
    return t
end

-- The group's icons: { slot13 = rec, slot14 = rec, items = { [itemID] = rec } }.
function TG.Members(g)
    local out = { items = {} }
    for _, rec in ipairs(Store().IconsOf(g)) do
        local d = rec.driver or {}
        if rec.kind == "trinket" and (d.slotID == 13 or d.slotID == 14) then
            out[d.slotID == 13 and "slot13" or "slot14"] = out[d.slotID == 13 and "slot13" or "slot14"] or rec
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
-- icons) an item icon per trinket it tracked. A new group tracks every trinket the player carries, each slot
-- falling back to the passive one it wears.
function TG.Sync(g)
    local S = Store()
    local t = TG.Conf(g)
    local m = TG.Members(g)
    for _, slot in ipairs(TG.SLOTS) do
        if not m[slot] then S.NewTrinketMember(g.id, "trinket", { slotID = TG.INV[slot] }, TG.WORD[slot]) end
    end
    if not t.seeded then
        for _, o in ipairs(TG.Owned()) do
            t.tracked[o.id] = true
            if o.where ~= "bag" and TG.UseOf(o.id) == false then t.fallback[o.where] = o.id end
        end
        t.seeded = true
    end
    if not t.membersMade then
        for id in pairs(t.tracked) do
            if not m.items[id] then S.NewTrinketMember(g.id, "item", { itemID = id }, TG.Name(id)) end
        end
        t.membersMade = true
        t.tracked = {}
    end
end

-- The use trinkets a slot swaps between, first first: the saved order, then the others that may go there.
function TG.OrderFor(g, slot)
    local t = TG.Conf(g)
    local tracked, out, seen = TG.Tracked(g), {}, {}
    local function Fits(id)
        local so = t.slotOf[id]
        return tracked[id] == true and (so == nil or so == slot) and TG.UseOf(id) ~= false
    end
    for _, id in ipairs(t.order[slot]) do
        if not seen[id] and Fits(id) then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    local rest = {}
    for id in pairs(tracked) do
        if not seen[id] and Fits(id) then
            seen[id] = true
            rest[#rest + 1] = id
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
    for _, slot in ipairs(TG.SLOTS) do
        if TG.Conf(g).fallback[slot] == id then return slot end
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

-- Tracking a trinket makes its item icon; letting it go deletes that icon (its look goes with it).
function TG.SetTracked(g, id, on)
    local rec = TG.Members(g).items[id]
    if on and not rec then
        Store().NewTrinketMember(g.id, "item", { itemID = id }, TG.Name(id))
    elseif not on and rec then
        Store().Delete(rec.id)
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

function TG.AddWhile(g, id)
    local rules = TG.Conf(g).whileRules
    if #rules >= 12 or not id then return end
    rules[#rules + 1] = { id = id, slot = TG.SlotFor(g, id), when = "mounted" }
    if not TG.Members(g).items[id] then TG.SetTracked(g, id, true) end
    Changed()
end

function TG.SetWhile(g, i, field, value)
    local r = TG.Conf(g).whileRules[i]
    if not r then return end
    r[field] = value
    Changed()
end

function TG.RemoveWhile(g, i)
    table.remove(TG.Conf(g).whileRules, i)
    Changed()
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

function TG.Holds(when)
    local C = NS.Conditions
    return C ~= nil and C.Read ~= nil and C.Read(when) == true
end

-- Wear While: a rule whose condition holds wears its trinket in its slot; when it ends, what it took off goes back
-- (else the slot's passive). Returns true once it sent a swap, and the slots it decides this pass.
local function WhileSwap(g)
    local t = TG.Conf(g)
    local held = {}
    for _, r in ipairs(t.whileRules) do
        local slot, other = r.slot, TG.OTHER[r.slot]
        if TG.Holds(r.when) then
            held[slot] = true
            if TG.Worn(slot) ~= r.id and (TG.InBags(r.id) or TG.Worn(other) == r.id) then
                TG.prev[slot] = TG.prev[slot] or TG.Worn(slot)
                TG.Equip(r.id, slot, false)
                return true, held
            end
        elseif TG.Worn(slot) == r.id and not held[slot] then
            local back = TG.prev[slot] or t.fallback[slot]
            if back and back ~= r.id and (TG.InBags(back) or TG.Worn(other) == back) then
                held[slot] = true
                TG.prev[slot] = nil
                TG.Equip(back, slot, false)
                return true, held
            end
        end
    end
    return false, held
end

-- Out of combat: a queued click goes on first, then the driving group's Wear While rules, then its rotation wears
-- in each slot the first ready trinket of its order, else its fallback. One swap at a time; the next waits for the
-- slot to change.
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
    local sent, held = WhileSwap(g)
    if sent then return end
    local t, readyAt = TG.Conf(g), RS(g, "readyAt") or 30
    for _, slot in ipairs(TG.SLOTS) do
        local cur, other = TG.Worn(slot), TG.Worn(TG.OTHER[slot])
        local curLeft, _, curDur = 0, 0, 0
        if cur then curLeft, _, curDur = TG.Left(cur, slot) end
        if curLeft ~= nil and not held[slot] then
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

-- What a slot or a trinket is doing, for the panel: the words and a colour key ("ready", "wait", "away").
function TG.StateOf(g, id, slot)
    local w = TG.Where(id)
    local readyAt = RS(g, "readyAt") or 30
    if w == slot or (slot == nil and (w == "slot13" or w == "slot14")) then
        if not TG.IsUse(id) then return Tr("Worn now"), "ready" end
        local l = TG.Left(id, w)
        if l and l > 0 then return Tr("Worn, %s left"):format(TG.Mmss(l)), "wait" end
        return Tr("Worn, ready"), "ready"
    end
    if w == "slot13" or w == "slot14" then return Tr("Worn in %s"):format(Tr(TG.WORD[w])), "wait" end
    if w == "away" then return Tr("In your bank or not carried"), "away" end
    local l = TG.Left(id)
    if TG.IsUse(id) and l and l > readyAt then return Tr("In bags, back in %s"):format(TG.Mmss(l - readyAt)), "wait" end
    return Tr("In bags, ready"), "ready"
end

-- Clicks

function TG.ClickBag(ov, button)
    local v = ov._tgView
    local id = ov._tgId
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

local function Tooltip(ov)
    if not ov._tgId then return end
    GameTooltip:SetOwner(ov, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(ov._tgId)
    GameTooltip:Show()
end

-- Drawing

function TG.Mmss(n)
    n = math.ceil(n)
    return ("%d:%02d"):format(math.floor(n / 60), n % 60)
end

-- A worn slot's or a bag trinket's own size, in the group's units.
function TG.IconUnits(g, rec)
    if rec and rec.kind == "item" then return Snap(R(g, "bagSize") or 28, g) end
    return Snap(R(g, "size") or 36, g)
end

function TG.WornList(g)
    local w = R(g, "wornShow")
    if w == "slot13" or w == "slot14" then return { w } end
    return { "slot13", "slot14" }
end

-- The worn slots' box, which is the group frame: the bag row and the notes hang outside it, so the slots never move.
function TG.FrameSize(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local n = #TG.WornList(g)
    local long = n * size + (n - 1) * gap
    if R(g, "dir") == "down" then return size, long end
    return long, size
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
    return Tr("Back in %s"):format(TG.Mmss(left - readyAt)), nil
end

-- Under a worn slot: its passive is in the bank while its use trinket waits.
function TG.SlotNote(g, slot)
    if RS(g, "auto") ~= true or TG.Driver() ~= g then return nil end
    local cur, fb = TG.Worn(slot), TG.Conf(g).fallback[slot]
    if not (cur and fb and fb ~= cur and TG.IsUse(cur)) then return nil end
    local l = TG.Left(cur, slot)
    if l and l > (RS(g, "readyAt") or 30) and TG.Where(fb) == "away" then return Tr("Passive not in bags"), TG.RED end
    return nil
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
        if w == "bag" and noPassive and TG.UseOf(id) == false then
            w = "hidden"
        end
        if w == "bag" then
            local left = TG.Left(id) or 0
            local queued = TG.queue.slot13 == id or TG.queue.slot14 == id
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
    ov:Show()
    return ov
end

-- Paints one overlay; returns whether its note counts down.
local function PaintOverlay(v, ov, rec)
    local g = v.group
    local slot = rec.kind == "trinket" and (rec.driver.slotID == 13 and "slot13" or "slot14") or nil
    local id = slot and TG.Worn(slot) or rec.driver.itemID
    ov._tgId, ov._tgSlot = (not slot) and id or nil, slot
    -- a worn slot's clicks and tooltip are its secure button's
    ov:EnableMouse(slot == nil and not v.edit)
    ov.badge:SetShown(slot ~= nil and R(g, "slotBadge") == true)
    ov.badge:SetText(slot == "slot14" and "2" or "1")
    local queued = not slot and (TG.queue.slot13 == id or TG.queue.slot14 == id)
    ov.band:SetShown(queued)
    ov.word:SetShown(queued)
    local text, col
    if R(g, "notes") == true then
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

-- Places a group's icons where they belong when what shows changed; repaints the overlays every time. Returns
-- whether a note counts down.
function TG.Draw(v)
    local g, gf = v.group, v.gf
    local E = Engine()
    if not (g and gf and E and E.PlaceKindIcon) then return false end
    local m = TG.Members(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local down = R(g, "dir") == "down"
    local worn = TG.WornList(g)
    local bag = TG.BagList(g, v.edit)
    local bx, by, across, bsz, bgap = TG.BagSpot(v, #bag)
    local parts = { tostring(v.edit), size, gap, tostring(down), bx, by, tostring(across) }
    for _, s in ipairs(worn) do parts[#parts + 1] = s end
    for _, rec in ipairs(bag) do parts[#parts + 1] = rec.id end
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
            local f = E.PlaceKindIcon(rec, gf, across and (bx + step) or bx, across and by or (by + step), bsz, bsz)
            v.frames[rec.id] = f
            on[rec.id] = true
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
        TG.Grip(v, bx, by, across, bsz, #bag)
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
        TG.Tick(false)
        if NS.Conditions and NS.Conditions.Watch then NS.Conditions.Watch("TrinketGroup", nil) end
    end
end

-- The conditions the drawn groups' Wear While rules name, watched through the conditions module.
function TG.WatchWhile()
    local C = NS.Conditions
    if not (C and C.Watch) then return end
    local keys = {}
    for _, v in pairs(TG.views) do
        for _, r in ipairs(TG.Conf(v.group).whileRules) do keys[r.when] = true end
    end
    C.Watch("TrinketGroup", next(keys) and keys or nil, TG.Kick)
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
        TG.spellOf[a1] = nil
        TG.Repaint()
        local O = NS.Options
        local E = Engine()
        if O and O.RefreshAll and E and E.IsEditMode and E.IsEditMode() then O.RefreshAll() end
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
    TG.Sync(group)
    local v = TG.views[group.id] or { frames = {}, ov = {} }
    TG.views[group.id] = v
    if v.edit ~= (editMode == true) or v.gf ~= gf then v.sig = nil end
    v.group, v.gf, v.edit = group, gf, editMode == true
    v.sig = nil
    gf:SetSize(TG.FrameSize(group))
    TG.Arm(true)
    TG.WatchWhile()
    TG.Draw(v)
    TG.Repaint()
    TG.Kick()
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
    if next(TG.views) == nil then TG.Arm(false) else TG.WatchWhile() end
end

if NS.LayoutEngine and NS.LayoutEngine.RegisterGroupKind then
    NS.LayoutEngine.RegisterGroupKind("trinket", { place = TG.Place, release = TG.Release })
end
