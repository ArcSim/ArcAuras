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
-- the conditions a trinket may be worn while (the conditions module's keys)
TG.WHILE = { "mounted", "flying", "swimming", "resting", "instance", "openWorld", "raidInstance", "dungeon", "battleground",
    "arena", "encounter" }
TG.QUEUED = { 0.95, 0.76, 0.31 }
TG.GREEN = { 0.44, 0.80, 0.50 }
TG.RED = { 0.94, 0.54, 0.59 }
TG.NOTE = { 0.66, 0.72, 0.80 }
TG.GRIP = 10

TG.views = {}     -- [groupId] = { gf, group, edit, sig, frames = { [recId] = icon frame }, ov = { [recId] = overlay } }
TG.catchers = {}  -- [groupId] = { [slot] = the secure button over that worn slot }
TG.queue = {}     -- [slot] = itemID clicked in combat, worn when combat ends
TG.hold = {}      -- [slot] = { id, at }: a trinket the player put on; auto swapping leaves the slot to it
TG.prev = {}      -- [slot] = what a Wear While rule took off, put back when it ends
TG.bags = {}      -- { { id, bag, slot }, ... } the trinkets in the bags at the last look
TG.spellOf = {}   -- [itemID] = its use spell, true for one with no ID, false for a passive trinket
TG.smart = {}     -- [recId] = a Smart Trinket icon that is drawn now
TG.face = {}      -- [recId] = its face layer: the corner picture, the flip, the QUEUED band, the note
TG.smartCatch = {} -- [recId] = its secure button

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
    if type(t.seq) ~= "table" then TG.Migrate(g, t) end
    t.seq.slot13 = t.seq.slot13 or {}
    t.seq.slot14 = t.seq.slot14 or {}
    t.auto = t.auto or {}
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
-- icons) an item icon per trinket it tracked. A new group starts with nothing tracked: the player picks from what
-- they carry.
function TG.Sync(g)
    local S = Store()
    local t = TG.Conf(g)
    local m = TG.Members(g)
    for _, slot in ipairs(TG.SLOTS) do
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

-- Tracking a trinket makes its item icon; letting it go deletes that icon (its look goes with it) and takes it
-- out of its sequence.
function TG.SetTracked(g, id, on)
    local rec = TG.Members(g).items[id]
    if on and not rec then
        Store().NewTrinketMember(g.id, "item", { itemID = id }, TG.Name(id))
    elseif not on and rec then
        Store().Delete(rec.id)
        -- every copy of it goes
        for _, s in ipairs(TG.SLOTS) do
            local L = TG.Conf(g).seq[s]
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

TG.EARLY = 30
TG.STAY = 20
TG.SEQ_MAX = 8
TG.GO_USE = { "ready", "early", "always", "key", "click" }
TG.GO_PASSIVE = { "always", "key", "click" }

function TG.NewEntry(id, on)
    local use = TG.UseOf(id) ~= false
    return { id = id, on = on or (use and "early" or "always"), n = TG.EARLY, stay = TG.STAY }
end

-- Any time while a condition holds: the old While rule as an And line.
function TG.WhileEntry(id, when)
    local e = TG.NewEntry(id, "always")
    e.ands = { { k = when or "mounted" } }
    return e
end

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

local function UseEntry(id, n, stay)
    local e = TG.NewEntry(id, (n == 0) and "ready" or "early")
    e.n = (n and n > 0) and n or TG.EARLY
    e.stay = stay or TG.STAY
    return e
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
                Put(slot, UseEntry(id, (t.inAt and t.inAt[id]) or ready, keep or (wait and TG.STAY or 0)))
            end
        end
    end
    for _, slot in ipairs(TG.SLOTS) do
        local fb = t.fallback and t.fallback[slot]
        if fb then Put(slot, TG.NewEntry(fb, "always")) end
    end
    local auto = RS(g, "auto") == true
    t.seq, t.auto = seq, { slot13 = auto, slot14 = auto }
    t.order, t.slotOf, t.fallback, t.whileRules, t.keep, t.inAt = nil, nil, nil, nil, nil, nil
end

-- A Smart Trinket's one sequence (made from its old order, passive and While rules once).
function TG.SmartSeq(rec)
    local sm = rec.smart
    if type(sm.seq) ~= "table" then
        local seq = {}
        for _, w in ipairs(sm.whiles or {}) do
            local e = TG.WhileEntry(w.id, w.when)
            seq[#seq + 1] = e
        end
        local ready = sm.readyAt or TG.EARLY
        for _, id in ipairs(sm.order or {}) do
            local keep = sm.keep and sm.keep[id]
            seq[#seq + 1] = UseEntry(id, (sm.inAt and sm.inAt[id]) or ready, keep or ((sm.waitBuff ~= false) and TG.STAY or 0))
        end
        if sm.passive then seq[#seq + 1] = TG.NewEntry(sm.passive, "always") end
        sm.seq = seq
        sm.order, sm.passive, sm.whiles, sm.keep, sm.inAt = nil, nil, nil, nil, nil
    end
    return sm.seq
end

-- o: a Trinket Group or a Smart Trinket icon.
function TG.Seq(o, slot)
    if type(o.smart) == "table" then return TG.SmartSeq(o) end
    return TG.Conf(o).seq[slot]
end

-- A group's slots it shows and swaps (Equipped slots), and each slot's own Swaps on its own.
function TG.SlotOn(g, slot)
    for _, s in ipairs(TG.WornList(g)) do
        if s == slot then return true end
    end
    return false
end

function TG.SetSlotOn(g, slot, on)
    local keep = TG.OTHER[slot]
    if not on and not TG.SlotOn(g, keep) then return end
    Store().SetOverride(g, "trinketGroup", "wornShow", on and "both" or keep)
    Changed()
    TG.Kick()
end

function TG.SlotAuto(o, slot)
    if type(o.smart) == "table" then return o.smart.auto ~= false end
    return TG.Conf(o).auto[slot] == true
end

function TG.SetSlotAuto(o, slot, on)
    if type(o.smart) == "table" then
        o.smart.auto = on == true
    else
        TG.Conf(o).auto[slot] = on == true
    end
    Changed()
    TG.Kick()
end

-- The slot whose sequence holds a trinket, and its place there.
function TG.SeqSlotOf(g, id)
    local t = TG.Conf(g)
    for _, slot in ipairs(TG.SLOTS) do
        for i, e in ipairs(t.seq[slot]) do
            if e.id == id then return slot, i end
        end
    end
    return nil
end

local function SeqChanged(o)
    if type(o.smart) == "table" and TG.SmartChanged then
        TG.SmartChanged(o)
    else
        Changed()
    end
    TG.WatchWhile()
    TG.SyncKeys()
    TG.Kick()
end

-- Adds a trinket to a slot's sequence: a While one at the top, a use one above the first Any time entry (which would
-- hide it), a passive one at the end. Returns "added", "other" (in the other slot's sequence), "already" or "full".
function TG.SeqAdd(o, slot, id, asWhile)
    local L = TG.Seq(o, slot)
    for _, e in ipairs(L) do
        if e.id == id then return "already" end
    end
    if type(o.smart) ~= "table" then
        if TG.SeqSlotOf(o, id) then return "other" end
        if not TG.Members(o).items[id] then TG.SetTracked(o, id, true) end
    end
    if #L >= TG.SEQ_MAX then return "full" end
    local e = asWhile and TG.WhileEntry(id, "mounted") or TG.NewEntry(id)
    if asWhile then
        table.insert(L, 1, e)
    elseif e.on ~= "always" then
        local at = #L + 1
        for i, x in ipairs(L) do
            if x.on == "always" and not TG.HasCondition(x) then
                at = i
                break
            end
        end
        table.insert(L, at, e)
    else
        L[#L + 1] = e
    end
    SeqChanged(o)
    return "added"
end

function TG.SeqRemove(o, slot, i)
    table.remove(TG.Seq(o, slot), i)
    SeqChanged(o)
end

function TG.SeqMove(o, slot, i, dir)
    local L = TG.Seq(o, slot)
    local j = i + dir
    if j < 1 or j > #L then return end
    L[i], L[j] = L[j], L[i]
    SeqChanged(o)
end

function TG.SeqSet(o, slot, i, field, value)
    local e = TG.Seq(o, slot)[i]
    if not e then return end
    if field == "n" or field == "stay" then
        value = tonumber(value)
        value = value and math.max(0, math.min(600, math.floor(value + 0.5))) or (field == "n" and TG.EARLY or TG.STAY)
    end
    e[field] = value
    SeqChanged(o)
end

-- A card with a condition And line (a place or a While: never only class or talents) sits at the top, under the
-- ones already there: it wins while its lines hold.
function TG.HasCondition(e)
    for _, l in ipairs(e.ands or {}) do
        if l.k ~= "class" and l.k ~= "talents" then return true end
    end
    return false
end

local function ToTop(L, i)
    local e = L[i]
    if not (e and TG.HasCondition(e)) then return end
    for k = 1, i - 1 do
        if not TG.HasCondition(L[k]) then
            table.remove(L, i)
            local at = 1
            while L[at] and TG.HasCondition(L[at]) do at = at + 1 end
            table.insert(L, at, e)
            return
        end
    end
end

-- Sets when an entry goes on: "ready", "early", "always", "key" or "click". Older callers' "while:<condition>" and
-- "place:here" become Any time with that one condition line (class and talent lines stay).
function TG.SeqGo(o, slot, i, value)
    local L = TG.Seq(o, slot)
    local e = L[i]
    if not e or type(value) ~= "string" then return end
    local w = value:match("^while:(.+)$")
    if w or value == "place:here" then
        local keep = {}
        for _, l in ipairs(e.ands or {}) do
            if l.k == "class" or l.k == "talents" then keep[#keep + 1] = l end
        end
        local line = { k = w or "place" }
        if not w then
            local pid, pname = TG.Here()
            line.pid, line.pname = (pid > 0) and pid or nil, pname
        end
        table.insert(keep, 1, line)
        e.on, e.ands = "always", keep
        ToTop(L, i)
    elseif e.on ~= value then
        e.on = value
    else
        return
    end
    SeqChanged(o)
end

-- And lines: up to TG.AND_MAX per card, every one must hold.
TG.AND_MAX = 4
TG.AND_KINDS = { "dungeon", "raidInstance", "battleground", "arena", "encounter", "place", "mounted", "flying", "swimming",
    "resting", "instance", "openWorld", "class", "talents" }

local function Line(o, slot, i, j)
    local e = TG.Seq(o, slot)[i]
    return e, e and e.ands and e.ands[j]
end

-- A new line (In a dungeon unless kind says), or line j turned to another kind (its picks go).
function TG.AndAdd(o, slot, i, kind)
    local L = TG.Seq(o, slot)
    local e = L[i]
    if not e then return false end
    e.ands = e.ands or {}
    if #e.ands >= TG.AND_MAX then return false end
    e.ands[#e.ands + 1] = { k = kind or "dungeon" }
    if kind == "place" then TG.AndPlace(o, slot, i, #e.ands, nil) end
    ToTop(L, i)
    SeqChanged(o)
    return true
end

function TG.AndKind(o, slot, i, j, kind)
    local L = TG.Seq(o, slot)
    local e, l = Line(o, slot, i, j)
    if not (l and kind) or l.k == kind then return end
    e.ands[j] = { k = kind }
    if kind == "place" then TG.AndPlace(o, slot, i, j, nil) end
    ToTop(L, i)
    SeqChanged(o)
end

function TG.AndDrop(o, slot, i, j)
    local e, l = Line(o, slot, i, j)
    if not l then return end
    table.remove(e.ands, j)
    if #e.ands == 0 then e.ands = nil end
    SeqChanged(o)
end

-- In a dungeon / In a raid instance: any one (pid nil clears the picks), or ticks one instance on or off.
TG.WHICH = { dungeon = false, raidInstance = true }
TG.WHICH_MAX = 40
function TG.AndWhich(o, slot, i, j, pid, pname)
    local _, l = Line(o, slot, i, j)
    if not l or TG.WHICH[l.k] == nil then return end
    if not pid then
        l.pids, l.pnames = nil, nil
    else
        local ids, names = l.pids or {}, l.pnames or {}
        local at
        for k, v in ipairs(ids) do
            if v == pid then at = k end
        end
        if at then
            table.remove(ids, at)
            table.remove(names, at)
        elseif #ids < TG.WHICH_MAX then
            names[#ids + 1] = pname or tostring(pid)
            ids[#ids + 1] = pid
        end
        l.pids, l.pnames = (#ids > 0) and ids or nil, (#ids > 0) and names or nil
    end
    SeqChanged(o)
end

-- In a place: the place picked from the list, or where the player stands now (pid nil: "here").
function TG.AndPlace(o, slot, i, j, pid, pname)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "place") then return end
    if pid == nil then
        local hid, hname = TG.Here()
        pid, pname = (hid > 0) and hid or nil, hname
    end
    l.pid, l.pname = pid, pname
    SeqChanged(o)
end

-- A typed place name: trimmed, at most 60 letters; empty takes where the player stands.
function TG.AndPlaceName(o, slot, i, j, text)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "place") then return end
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    if text == "" then return TG.AndPlace(o, slot, i, j, nil) end
    l.pid, l.pname = nil, text:sub(1, 60)
    SeqChanged(o)
end

-- Class: ticks one class on or off (tag nil clears: any class).
function TG.AndClass(o, slot, i, j, tag)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "class") then return end
    if not tag then
        l.classes = nil
    else
        l.classes = l.classes or {}
        l.classes[tag] = (not l.classes[tag]) or nil
        if not next(l.classes) then l.classes = nil end
    end
    SeqChanged(o)
end

-- Talents: what the talent picker edits for line j (the Load Conditions talent shape on the line itself).
function TG.AndTalents(o, slot, i, j)
    local function L()
        local _, l = Line(o, slot, i, j)
        return (l and l.k == "talents") and l or nil
    end
    return {
        talentTarget = true, many = true,
        State = function(node)
            local l = L()
            if not l then return nil end
            local st = (l.talents and l.talents[node] and "req") or (l.talentsNot and l.talentsNot[node] and "not") or nil
            return st, l.talentEntry and l.talentEntry[node]
        end,
        Set = function(node, state, entry)
            local l = L()
            if not l then return end
            if l.talents then l.talents[node] = nil end
            if l.talentsNot then l.talentsNot[node] = nil end
            if l.talentEntry then l.talentEntry[node] = nil end
            if state == "req" or state == "not" then
                local f = (state == "req") and "talents" or "talentsNot"
                l[f] = l[f] or {}
                l[f][node] = true
                if entry then
                    l.talentEntry = l.talentEntry or {}
                    l.talentEntry[node] = entry
                end
            end
            for _, f in ipairs({ "talents", "talentsNot", "talentEntry" }) do
                if l[f] and not next(l[f]) then l[f] = nil end
            end
            SeqChanged(o)
        end,
        List = function()
            local l, out = L(), {}
            for node in pairs((l and l.talents) or {}) do out[#out + 1] = { nodeID = node } end
            for node in pairs((l and l.talentsNot) or {}) do out[#out + 1] = { nodeID = node, excluded = true } end
            table.sort(out, function(a, c) return a.nodeID < c.nodeID end)
            return out
        end,
        Clear = function()
            local l = L()
            if not l then return end
            l.talents, l.talentsNot, l.talentEntry = nil, nil, nil
            SeqChanged(o)
        end,
        Mode = function() local l = L() return (l and l.talentMode == "any") and "any" or "all" end,
        SetMode = function(m)
            local l = L()
            if not l then return end
            l.talentMode = (m == "any") and "any" or nil
            SeqChanged(o)
        end,
    }
end

-- Whether one And line holds now (every read plain; class and talents change out of combat only).
function TG.LineHolds(l)
    local k = l.k
    if k == "place" then return TG.InPlace(l) end
    if k == "class" then
        if not l.classes then return true end
        local _, tag = UnitClass("player")
        return tag ~= nil and l.classes[tag] == true
    end
    if k == "talents" then return NS.Store == nil or NS.Store.TalentsMet(l) end
    if TG.WHICH[k] ~= nil and type(l.pids) == "table" and #l.pids > 0 then
        local here = TG.Here()
        for _, pid in ipairs(l.pids) do
            if pid == here then return true end
        end
        return false
    end
    return TG.Holds(k)
end

-- The first line that does not hold, or nil when every one does.
function TG.AndMiss(e)
    for _, l in ipairs(e.ands or {}) do
        if not TG.LineHolds(l) then return l end
    end
    return nil
end

-- Trinkets tab: a trinket moves to the other slot's sequence (its settings kept), or out of both.
function TG.MoveToSlot(g, id, slot)
    local from, i = TG.SeqSlotOf(g, id)
    if from == slot then return end
    local t = TG.Conf(g)
    local e = from and table.remove(t.seq[from], i) or TG.NewEntry(id)
    if slot == "slot13" or slot == "slot14" then
        local L = t.seq[slot]
        local at = #L + 1
        if e.on ~= "always" then
            for k, x in ipairs(L) do
                if x.on == "always" and not TG.HasCondition(x) then
                    at = k
                    break
                end
            end
        end
        table.insert(L, at, e)
    end
    SeqChanged(g)
end

-- Keys: an entry set to "On its key" goes on while its key is toggled on. One plain button per bound key, clicked by
-- an override binding (set out of combat only); a press in combat still toggles, the swap waits for combat to end.
TG.keyOn = {}
TG.keyBtns = {}

function TG.KeyId(o, id)
    return tostring(o.id) .. ":" .. tostring(id)
end

function TG.SyncKeys()
    if InCombatLockdown() then
        TG.keysPending = true
        return
    end
    TG.keysPending = nil
    TG.keyOwner = TG.keyOwner or CreateFrame("Frame")
    ClearOverrideBindings(TG.keyOwner)
    if not TG.armed then return end
    local n = 0
    local function Bind(o, e)
        if e.on ~= "key" or type(e.key) ~= "string" or e.key == "" then return end
        n = n + 1
        local name = "ArcAurasTrinketKey" .. n
        local b = TG.keyBtns[n]
        if not b then
            b = CreateFrame("Button", name, UIParent)
            TG.keyBtns[n] = b
        end
        -- set on every pass: a button of the pool may have served the other kind of key before
        b:SetScript("OnClick", function(self)
            TG.keyOn[self._tgKey] = not TG.keyOn[self._tgKey] or nil
            TG.Kick()
        end)
        b._tgKey = TG.KeyId(o, e.id)
        SetOverrideBindingClick(TG.keyOwner, false, e.key, name)
    end
    -- an owner's own key: Swaps on its own on or off
    local function BindAuto(o, key)
        if type(key) ~= "string" or key == "" then return end
        n = n + 1
        local name = "ArcAurasTrinketKey" .. n
        local b = TG.keyBtns[n]
        if not b then
            b = CreateFrame("Button", name, UIParent)
            TG.keyBtns[n] = b
        end
        b._tgAuto = o
        b:SetScript("OnClick", function(self) TG.ToggleAuto(self._tgAuto) end)
        SetOverrideBindingClick(TG.keyOwner, false, key, name)
    end
    for _, v in pairs(TG.views) do
        for _, slot in ipairs(TG.SLOTS) do
            for _, e in ipairs(TG.Conf(v.group).seq[slot]) do Bind(v.group, e) end
        end
        BindAuto(v.group, TG.Conf(v.group).autoKey)
    end
    for _, rec in pairs(TG.smart) do
        for _, e in ipairs(TG.SmartSeq(rec)) do Bind(rec, e) end
        BindAuto(rec, rec.smart.autoKey)
    end
end

-- The Swaps on its own key: every slot the owner shows goes off when any swaps on its own, else all go on; the
-- game's message area says which (in combat too: the swaps themselves wait for combat end).
function TG.ToggleAuto(o)
    local slots = type(o.smart) == "table" and { o.smart.slot } or TG.WornList(o)
    local any = false
    for _, s in ipairs(slots) do
        if TG.SlotAuto(o, s) then any = true end
    end
    for _, s in ipairs(slots) do TG.SetSlotAuto(o, s, not any) end
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(any and Tr("Trinket swapping off") or Tr("Trinket swapping on"), 1, 0.82, 0)
    end
    return not any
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

-- Swapping

-- Who swaps each slot: every drawn, active Trinket Group (each slot it shows with Swaps on its own) and Smart Trinket
-- (its slot, Swaps on its own), the lowest id first; a slot has one owner and the others only show. The options panel
-- being open changes nothing: the player sets a sequence up and watches it work.
-- { slot13 = owner, slot14 = owner }, an owner being { id, group = g } or { id, smart = rec }.
function TG.Owners()
    local C = NS.Conditions
    local list = {}
    for id, v in pairs(TG.views) do
        local g = v.group
        if not (C and C.IsInert(g)) then list[#list + 1] = { id = id, group = g } end
    end
    for id, rec in pairs(TG.smart) do
        if rec.smart and rec.smart.auto ~= false and not (C and C.IsInert(rec)) then list[#list + 1] = { id = id, smart = rec } end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    local out = {}
    for _, o in ipairs(list) do
        if o.group then
            for _, s in ipairs(TG.SLOTS) do
                if TG.SlotOn(o.group, s) and TG.SlotAuto(o.group, s) then out[s] = out[s] or o end
            end
        else
            local s = o.smart.smart.slot
            out[s] = out[s] or o
        end
    end
    return out
end

-- Whether a group swaps any slot (its notes say what happens next only then).
function TG.Owns(g)
    local o = TG.Owners()
    return (o.slot13 and o.slot13.group == g) or (o.slot14 and o.slot14.group == g) or false
end

function TG.Equip(id, slot, manual)
    if InCombatLockdown() or CursorHasItem() or not EquipByName then return false end
    EquipByName(id, TG.INV[slot])
    local at = GetTime()
    TG.pending = { slot = slot, id = id, at = at }
    if manual then TG.hold[slot] = { id = id, at = at } end
    C_Timer.After(2, function()
        if TG.pending and TG.pending.at == at then
            TG.pending = nil
            TG.Kick()
        end
    end)
    return true
end

local function Ready(left, dur, readyAt)
    return left ~= nil and (left <= readyAt or (dur or 0) <= TG.LOCK)
end
TG.Ready = Ready

function TG.Holds(when)
    local C = NS.Conditions
    return C ~= nil and C.Read ~= nil and C.Read(when) == true
end

-- Wakes the settle once a kept-on trinket's time is up.
function TG.Wake(sec)
    local at = GetTime() + sec
    if TG.wakeAt and TG.wakeAt > GetTime() and TG.wakeAt <= at + 0.05 then return end
    TG.wakeAt = at
    C_Timer.After(sec + 0.1, function()
        if TG.wakeAt == at then TG.wakeAt = nil end
        TG.Kick()
    end)
end

-- When each slot last changed what it wears (a trinket put on while it still cooled down was not used there).
TG.wornAt = {}

-- Whether a worn use trinket was used since it went on: a cooldown longer than the equip lock that started since.
function TG.UsedSince(id, slot)
    local _, s, d = TG.Left(id, slot)
    return s ~= nil and s > 0 and (d or 0) > TG.LOCK and s >= (TG.wornAt[slot] or 0) - 0.5
end

-- Seconds a worn use trinket is still kept on after its use (counted from its cooldown start: no aura read), or nil.
function TG.KeptLeft(e, slot)
    if not TG.UsedSince(e.id, slot) then return nil end
    local _, s = TG.Left(e.id, slot)
    local left = (e.stay or 0) - (GetTime() - s)
    return left > 0 and left or nil
end

-- Whether an entry can go on in this slot now (or, worn, stay on).
function TG.CanGo(o, slot, e)
    local id, cur = e.id, TG.Worn(slot)
    if TG.Worn(TG.OTHER[slot]) == id then return false end
    if id ~= cur and not TG.InBags(id) then return false end
    local l, _, d = TG.Left(id, (id == cur) and slot or nil)
    if l == nil then return false end
    local on = e.on
    if id == cur and TG.IsUse(id) then
        local kept = TG.KeptLeft(e, slot)
        if kept then
            TG.Wake(kept)
            return true
        end
        -- used and its time is up: one that only a click or its key puts on lets the slot go
        if (on == "click" or on == "key") and TG.UsedSince(id, slot) then
            TG.keyOn[TG.KeyId(o, id)] = nil
            return false
        end
    end
    -- every And line must hold (after Stays: a trinket in use keeps its time)
    if e.ands and TG.AndMiss(e) then return false end
    if on == "ready" then return Ready(l, d, 0) end
    if on == "early" then return Ready(l, d, e.n or TG.EARLY) end
    if on == "always" then return true end
    if on == "key" then return TG.keyOn[TG.KeyId(o, id)] == true end
    return id == cur
end

-- The entry that goes on next in a slot: the first one (not worn) that can go on now, else the use trinket closest
-- to its time.
function TG.NextOf(o, slot)
    local cur, best, wait = TG.Worn(slot), nil, math.huge
    for _, e in ipairs(TG.Seq(o, slot)) do
        if e.id ~= cur and TG.InBags(e.id) and TG.Worn(TG.OTHER[slot]) ~= e.id then
            if TG.CanGo(o, slot, e) then return e.id end
            if TG.IsUse(e.id) and (e.on == "early" or e.on == "ready") then
                local l = TG.Left(e.id) or math.huge
                local w = l - ((e.on == "early") and (e.n or TG.EARLY) or 0)
                if w < wait then best, wait = e.id, w end
            end
        end
    end
    return best
end

-- One slot under its owner: a trinket the player put on stays until it leaves the slot or is used after going on;
-- else the first entry that can go on. Returns true once it sent a swap.
local function SlotSwap(o, slot)
    local owner = o.group or o.smart
    local cur = TG.Worn(slot)
    if cur and TG.Left(cur, slot) == nil then return false end
    local h = TG.hold[slot]
    if h then
        local _, s, d = TG.Left(h.id, slot)
        if h.id ~= cur or ((d or 0) > TG.LOCK and (s or 0) > h.at) then TG.hold[slot] = nil end
    end
    if TG.hold[slot] then return false end
    for _, e in ipairs(TG.Seq(owner, slot)) do
        if TG.CanGo(owner, slot, e) then
            if e.id == cur then return false end
            TG.Equip(e.id, slot, false)
            return true
        end
    end
    return false
end

-- An owner's Not while dead / Not while casting (both on unless switched off).
function TG.Guards(o)
    if type(o.smart) == "table" then return o.smart.notDead ~= false, o.smart.notCasting ~= false end
    return RS(o, "notDead") ~= false, RS(o, "notCasting") ~= false
end

function TG.SetGuard(o, field, on)
    if type(o.smart) == "table" then
        o.smart[field] = on == true
    else
        Store().SetOverride(o, "trinketSwap", field, on == true)
    end
    Changed()
    TG.Kick()
end

-- Out of combat: a queued click goes on first, then each slot under its owner, not while dead or casting unless the
-- owner allows it. One swap at a time; the next waits for the slot to change.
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
    local owners = TG.Owners()
    if not (owners.slot13 or owners.slot14) then return end
    local dead = UnitIsDeadOrGhost("player")
    local casting = UnitCastingInfo("player") or UnitChannelInfo("player")
    local wait = false
    for _, slot in ipairs(TG.SLOTS) do
        local o = owners[slot]
        if o then
            local nd, nc = TG.Guards(o.group or o.smart)
            if (nd and dead) or (nc and casting) then
                wait = true
            elseif SlotSwap(o, slot) then
                return
            end
        end
    end
    if wait then TG.Retry() end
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

-- The words a While condition shows: the conditions module's own label.
-- Where the player is: the instance's id inside one (0 outside), and the zone's name.
function TG.Here()
    local _, itype, _, _, _, _, _, iid = GetInstanceInfo()
    local inside = itype ~= nil and itype ~= "none"
    return (inside and tonumber(iid)) or 0, GetRealZoneText and GetRealZoneText() or ""
end

-- An "In a place" line: the same instance (by its id), else a name the player typed or took with Here, matched
-- against every name the game gives where the player stands (zone, area, minimap, instance), case ignored.
function TG.InPlace(e)
    local pid = TG.Here()
    if (e.pid or 0) > 0 then return pid == e.pid end
    local want = type(e.pname) == "string" and e.pname:lower() or ""
    if want == "" then return false end
    local inst = GetInstanceInfo and GetInstanceInfo()
    for _, n in ipairs({ GetRealZoneText and GetRealZoneText(), GetZoneText and GetZoneText(),
        GetSubZoneText and GetSubZoneText(), GetMinimapZoneText and GetMinimapZoneText(), inst }) do
        if type(n) == "string" and n ~= "" and n:lower() == want then return true end
    end
    return false
end

-- The instances an And line names, for words: the first, and "+n" for the rest.
function TG.WhichWords(e)
    local names = type(e.pnames) == "table" and e.pnames or {}
    if #names == 0 then return nil end
    return (#names > 1) and (names[1] .. " +" .. (#names - 1)) or names[1]
end

-- The dungeons and raids a Dungeon or Raid line can name: { pid, pname, raid } each. Retail reads the current
-- expansion from the journal; Forever (no journal) keeps its own list: every instance its client gives boss
-- encounters, the original ones and Forever's own, named in the client's language. Built once, when asked.
TG.FOREVER_PLACES = {
    { 409, "Molten Core", true }, { 249, "Onyxia's Lair", true }, { 469, "Blackwing Lair", true }, { 309, "Zul'Gurub", true },
    { 509, "Ruins of Ahn'Qiraj", true }, { 531, "Ahn'Qiraj Temple", true }, { 533, "Naxxramas", true },
    { 2789, "The Tainted Scar", true }, { 2791, "Storm Cliffs", true }, { 2804, "The Crystal Vale", true },
    { 2832, "Nightmare Grove", true }, { 2856, "Scarlet Enclave", true },
    { 389, "Ragefire Chasm" }, { 43, "Wailing Caverns" }, { 36, "Deadmines" }, { 33, "Shadowfang Keep" },
    { 48, "Blackfathom Deeps" }, { 34, "Stormwind Stockade" }, { 90, "Gnomeregan" }, { 47, "Razorfen Kraul" },
    { 189, "Scarlet Monastery" }, { 129, "Razorfen Downs" }, { 70, "Uldaman" }, { 209, "Zul'Farrak" }, { 349, "Maraudon" },
    { 109, "Sunken Temple" }, { 230, "Blackrock Depths" }, { 229, "Blackrock Spire" }, { 429, "Dire Maul" },
    { 329, "Stratholme" }, { 289, "Scholomance" },
    { 2720, "The Searing Basin" }, { 2784, "Demon Fall Canyon" }, { 2875, "Karazhan Crypts" }, { 2921, "Naxxramas" },
    { 2959, "City of Dalaran" }, { 2970, "The Drowned City" }, { 2974, "Blackmaw Hold" }, { 2994, "Alcaz Prison" },
    { 2998, "Excavation Site: Wetlands" }, { 2999, "Ruins of Lordaeron" }, { 3001, "The Shaper's Terrace" },
    { 3039, "Krol'dok Stronghold" }, { 3065, "The Hall of Thanes" },
}

function TG.PlaceList()
    if TG.places then return TG.places end
    local out = {}
    local EJ = EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_GetInstanceInfo
    if not NS.IsForever and EJ then
        local tiers = EJ_GetNumTiers() or 0
        local was = EJ_GetCurrentTier and EJ_GetCurrentTier()
        if tiers > 0 then
            EJ_SelectTier(tiers)
            for _, raid in ipairs({ true, false }) do
                local i = 1
                while true do
                    local jid, name = EJ_GetInstanceByIndex(i, raid)
                    if not jid then break end
                    local mapID = select(10, EJ_GetInstanceInfo(jid))
                    if name and tonumber(mapID) then out[#out + 1] = { pid = tonumber(mapID), pname = name, raid = raid } end
                    i = i + 1
                end
            end
            if was then EJ_SelectTier(was) end
        end
    end
    if #out == 0 then
        for _, p in ipairs(TG.FOREVER_PLACES) do
            local name = GetRealZoneText and GetRealZoneText(p[1])
            out[#out + 1] = { pid = p[1], pname = (type(name) == "string" and name ~= "") and name or p[2], raid = p[3] == true }
        end
    end
    TG.places = out
    return out
end

-- An action button that always shows and uses the trinket worn in a slot: an account macro the game runs itself
-- (so it works in combat), made or set right here and put on the cursor for the player to drop on a button.
TG.MACRO = { slot13 = "Arc Trinket 1", slot14 = "Arc Trinket 2" }
TG.MACRO_ICON = "INV_Misc_QuestionMark"

function TG.MacroBody(slot)
    local n = (slot == "slot14") and 14 or 13
    return "#showtooltip " .. n .. "\n/use " .. n
end

function TG.FindMacro(name)
    local numAccount = GetNumMacros and GetNumMacros() or 0
    for i = 1, numAccount do
        if GetMacroInfo(i) == name then return i end
    end
    return nil
end

-- "picked", "combat" (the game allows no macro change in combat) or "full" (no room for an account macro)
function TG.PickupMacro(slot)
    if slot ~= "slot13" and slot ~= "slot14" then return "full" end
    if InCombatLockdown() then return "combat" end
    local name, body = TG.MACRO[slot], TG.MacroBody(slot)
    local idx = TG.FindMacro(name)
    if idx then
        local _, _, have = GetMacroInfo(idx)
        if have ~= body then EditMacro(idx, name, TG.MACRO_ICON, body) end
    else
        local cap = tonumber(MacroConsts and MacroConsts.MAX_ACCOUNT_MACROS) or tonumber(MAX_ACCOUNT_MACROS) or 120
        if (GetNumMacros() or 0) >= cap then return "full" end
        CreateMacro(name, TG.MACRO_ICON, body, false)
        idx = TG.FindMacro(name)
        if not idx then return "full" end
    end
    PickupMacro(idx)
    return "picked"
end

function TG.DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = TG.DeepCopy(x) end
    return t
end

-- A copy of an entry right under it: the same trinket with its own rules and place in the order.
function TG.SeqCopy(o, slot, i)
    local L = TG.Seq(o, slot)
    local e = L[i]
    if not e or #L >= TG.SEQ_MAX then return false end
    table.insert(L, i + 1, TG.DeepCopy(e))
    SeqChanged(o)
    return true
end

-- The entry a slot wears now on behalf of: the first that can go on of the worn trinket's entries, else its first.
function TG.ActiveOf(o, slot)
    local cur = TG.Worn(slot)
    local first
    for i, e in ipairs(TG.Seq(o, slot)) do
        if e.id == cur then
            first = first or i
            if TG.CanGo(o, slot, e) then return i end
        end
    end
    return first
end

-- The words of a condition a trinket goes on in: a place reads as it is ("In a dungeon"), the rest after "While".
function TG.GoWord(key)
    for _, d in ipairs((NS.Conditions and NS.Conditions.VOCAB) or {}) do
        if d.key == key then
            if d.cat == "place" then return Tr(d.text) end
            return Tr("While %s"):format(Tr(d.text))
        end
    end
    return key
end

-- An And line in words, for its card's wait: "In Stratholme +2", "In Orgrimmar", "Class", "Talents", "Mounted".
function TG.LineWord(l)
    if l.k == "class" then return Tr("Class") end
    if l.k == "talents" then return Tr("Talents") end
    if l.k == "place" then return Tr("In %s"):format(l.pname or "") end
    local some = TG.WHICH[l.k] ~= nil and TG.WhichWords(l)
    return some and Tr("In %s"):format(some) or TG.WhenWord(l.k)
end

function TG.WhenWord(key)
    for _, d in ipairs((NS.Conditions and NS.Conditions.VOCAB) or {}) do
        if d.key == key then return Tr(d.text) end
    end
    return key
end

-- What an entry is doing for its slot, for the panel: the words and a colour key ("worn", "kept", "cool", "next",
-- "ready", "dim", "bank"). short: the strip's few letters.
function TG.Tag(o, slot, e, short)
    local id = e.id
    local w = TG.Where(id)
    if w == slot then
        if not TG.IsUse(id) then return Tr("Worn"), "worn" end
        local kept = TG.KeptLeft(e, slot)
        if kept then return Tr(short and "Kept %s" or "Kept on %s"):format(TG.Mmss(kept)), "kept" end
        local l = TG.Left(id, slot)
        if l and l > 0 then
            if short then return TG.Mmss(l), "cool" end
            return Tr("Worn, cooling %s"):format(TG.Mmss(l)), "cool"
        end
        return Tr(short and "Ready" or "Worn, ready"), "worn"
    end
    if w == "slot13" or w == "slot14" then return Tr("In %s"):format(Tr(TG.WORD[w])), "dim" end
    if w == "away" then return Tr(short and "Bank" or "In bank"), "bank" end
    if not short then
        local miss = e.ands and TG.AndMiss(e)
        if miss then return Tr("Waits: %s"):format(TG.LineWord(miss)), "dim" end
        if e.on == "key" and not TG.keyOn[TG.KeyId(o, id)] then
            local k = (type(e.key) == "string" and e.key ~= "") and (GetBindingText and GetBindingText(e.key) or e.key) or Tr("its key")
            return Tr("Waits for %s"):format(k), "dim"
        end
        if e.on == "click" then return Tr("On a click"), "dim" end
    end
    local early = (e.on == "early") and (e.n or TG.EARLY) or 0
    local l = TG.IsUse(id) and TG.Left(id) or 0
    local back = (l or 0) - early
    if TG.NextOf(o, slot) == id then
        if back > 0 then return Tr("Next in %s"):format(TG.Mmss(back)), "next" end
        return Tr("Next"), "next"
    end
    if back > 0 then
        if short then return TG.Mmss(back), "cool" end
        return Tr("Back in %s"):format(TG.Mmss(back)), "cool"
    end
    if TG.IsUse(id) then return Tr(short and "Ready" or "In bags, ready"), "ready" end
    return Tr(short and "Passive" or "In bags"), "dim"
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
    local slot, i = TG.SeqSlotOf(g, id)
    local owner = slot and TG.Owners()[slot]
    if not (owner and owner.group == g) then return nil end
    local e = TG.Conf(g).seq[slot][i]
    if not (TG.IsUse(id) and (e.on == "early" or e.on == "ready")) then return nil end
    local left, _, d = TG.Left(id)
    if left == nil or left <= 0 then return nil end
    local n = (e.on == "early") and (e.n or TG.EARLY) or 0
    if Ready(left, d, n) then
        if InCombatLockdown() then return Tr("After combat"), TG.GREEN end
        return Tr("Swaps in now"), TG.GREEN
    end
    return Tr("Back in %s"):format(TG.Mmss(left - n)), nil
end

-- Under a worn slot: its use trinket cools down, nothing else can go on, and its Any time trinket is in the bank.
function TG.SlotNote(g, slot)
    local owner = TG.Owners()[slot]
    if not (owner and owner.group == g) then return nil end
    local cur = TG.Worn(slot)
    if not (cur and TG.IsUse(cur)) then return nil end
    local l = TG.Left(cur, slot)
    if not (l and l > 0) then return nil end
    local away = false
    for _, e in ipairs(TG.Conf(g).seq[slot]) do
        if e.id ~= cur and TG.CanGo(g, slot, e) then return nil end
        if e.on == "always" and TG.Where(e.id) == "away" then away = true end
    end
    if away then return Tr("Passive not in bags"), TG.RED end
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
    local m = TG.Members(g)
    local size, gap = Snap(R(g, "size") or 36, g), Snap(R(g, "spacing") or 4, g)
    local down = R(g, "dir") == "down"
    local worn = TG.WornList(g)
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
        return (i == 1) and -1 or 1, 0
    end
    if d == "right" then return 1, 0 end
    if d == "left" then return -1, 0 end
    if n == 1 then return 0, 1 end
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
            for _, e in ipairs(TG.Seq(g, slot)) do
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
    local seq = TG.SmartSeq(rec)
    for _, e in ipairs(seq) do
        if TG.UseOf(e.id) ~= false then return e.id end
    end
    return (seq[1] and seq[1].id) or (rec.driver and rec.driver.itemID)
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
    if any and TG.On() then
        if not TG.scanned then TG.ScanBags() end
        TG.Arm(true)
        TG.WatchWhile()
        TG.SyncKeys()
        TG.Repaint()
        TG.Kick()
    elseif not next(TG.views) then
        TG.Arm(false)
        for id, face in pairs(TG.face) do
            if not found[id] then face:Hide() end
        end
        TG.SyncCatchers()
    end
end

-- Face A: the icon is always the slot's use trinket; while another trinket is worn its picture sits in the corner,
-- and when the use trinket goes back on the face flips once.
function TG.SmartFace(rec)
    local f = NS.Factory and NS.Factory.frames[rec.id]
    if not f then return end
    local face = TG.face[rec.id]
    if not face then
        face = CreateFrame("Frame", nil, f)
        face.edge = face:CreateTexture(nil, "OVERLAY", nil, 1)
        face.edge:SetColorTexture(0.05, 0.07, 0.12, 1)
        face.corner = face:CreateTexture(nil, "OVERLAY", nil, 2)
        face.corner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        face.band = face:CreateTexture(nil, "OVERLAY", nil, 3)
        face.band:SetColorTexture(TG.QUEUED[1], TG.QUEUED[2], TG.QUEUED[3], 0.9)
        face.band:SetPoint("TOPLEFT")
        face.band:SetPoint("TOPRIGHT")
        face.word = face:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        face.word:SetFont(STANDARD_TEXT_FONT, 8, "")
        face.word:SetTextColor(0.1, 0.08, 0.02)
        face.word:SetPoint("CENTER", face.band, "CENTER", 0, 0)
        face.word:SetText(Tr("QUEUED"))
        face.note = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        face.note:SetWordWrap(false)
        face.note:SetPoint("TOP", face, "BOTTOM", 0, -2)
        -- a small bag in the corner while the use trinket waits in the bags
        face.bag = face:CreateTexture(nil, "OVERLAY", nil, 2)
        face.bag:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
        face.flip = face:CreateTexture(nil, "OVERLAY", nil, 4)
        face.flip:SetAllPoints(face)
        face.flip:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        face.flip:Hide()
        face.anim = face.flip:CreateAnimationGroup()
        local sc = face.anim:CreateAnimation("Scale")
        sc:SetScaleFrom(0.05, 1)
        sc:SetScaleTo(1, 1)
        sc:SetDuration(0.3)
        face.anim:SetScript("OnFinished", function() face.flip:Hide() end)
        TG.face[rec.id] = face
    end
    if face:GetParent() ~= f then face:SetParent(f) end
    face:ClearAllPoints()
    face:SetAllPoints(f)
    face:SetFrameLevel(f:GetFrameLevel() + 30)
    local sm = rec.smart
    local slot, main = sm.slot, TG.SmartMain(rec)
    local worn = TG.Worn(slot)
    local size = f:GetWidth() or 36
    local px = (Engine() and Engine().UIPx and Engine().UIPx(rec)) or 1
    local cs = Snap(math.max(10, size * 0.42), rec)
    local showCorner = sm.corner ~= false and worn ~= nil and worn ~= main
    face.edge:ClearAllPoints()
    face.edge:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", 0, 0)
    face.edge:SetSize(cs + px, cs + px)
    face.corner:ClearAllPoints()
    face.corner:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", 0, 0)
    face.corner:SetSize(cs, cs)
    face.edge:SetShown(showCorner)
    face.corner:SetShown(showCorner)
    local bs = Snap(math.max(8, size * 0.34), rec)
    face.bag:ClearAllPoints()
    face.bag:SetPoint("TOPLEFT", face, "TOPLEFT", px, -px)
    face.bag:SetSize(bs, bs)
    face.bag:SetShown(main ~= nil and worn ~= main and TG.Where(main) == "bag")
    if showCorner then face.corner:SetTexture(GetInventoryItemTexture("player", TG.INV[slot])) end
    local queued = main ~= nil and TG.queue[slot] == main
    face.band:SetHeight(Snap(math.max(9, size * 0.26), rec))
    face.band:SetShown(queued)
    face.word:SetShown(queued)
    local text, col
    if queued then
        text, col = Tr("Goes on after combat"), TG.QUEUED
    elseif sm.auto ~= false and worn == main and TG.IsUse(main) then
        local l = TG.Left(main, slot)
        if l and l > 0 then
            local away, other = false, false
            for _, e in ipairs(TG.SmartSeq(rec)) do
                if e.id ~= main and TG.CanGo(rec, slot, e) then other = true end
                if e.on == "always" and TG.Where(e.id) == "away" then away = true end
            end
            if away and not other then text, col = Tr("Passive not in bags"), TG.RED end
        end
    end
    col = col or TG.NOTE
    face.note:SetText(text or "")
    face.note:SetTextColor(col[1], col[2], col[3])
    face.note:SetShown(text ~= nil)
    -- the use trinket just went back on: the face turns over once
    local was = face._worn
    face._worn = worn
    if sm.anim ~= "none" and was ~= nil and was ~= main and worn == main and main then
        face.flip:SetTexture(TG.Art(main))
        face.flip:Show()
        face.anim:Stop()
        face.anim:Play()
    end
    face:Show()
end

-- A click on a Smart Trinket: its secure button uses what the slot wears; then, when the use trinket is not on, it
-- goes on (queued in combat).
function TG.SmartClick(rec)
    if not (rec and rec.smart) or TG.smartEdit or not TG.On() then return end
    local slot, main = rec.smart.slot, TG.SmartMain(rec)
    if not main or TG.Worn(slot) == main then return end
    if TG.queue[slot] == main then
        TG.queue[slot] = nil
    elseif InCombatLockdown() then
        TG.queue[slot] = main
    elseif TG.InBags(main) or TG.Worn(TG.OTHER[slot]) == main then
        TG.Equip(main, slot, true)
    end
    TG.Repaint()
end

function TG.SmartCatcher(id)
    local c = TG.smartCatch[id]
    if c then return c end
    c = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    c:RegisterForClicks("AnyUp", "AnyDown")
    c:SetAttribute("type", "item")
    c._tgId = id
    c:HookScript("PostClick", function(self, _, down)
        if down then return end
        TG.SmartClick(TG.smart[self._tgId])
    end)
    c:SetScript("OnEnter", function(self)
        local rec = TG.smart[self._tgId]
        local main = rec and TG.SmartMain(rec)
        if not main then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(main)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:Hide()
    TG.smartCatch[id] = c
    return c
end

-- Lays each Smart Trinket's secure button over its icon (out of combat only), using its slot.
function TG.SyncSmartCatchers()
    for id in pairs(TG.smart) do TG.SmartCatcher(id) end
    for id, c in pairs(TG.smartCatch) do
        local rec = TG.smart[id]
        local f = rec and NS.Factory and NS.Factory.frames[id]
        local live = f ~= nil and not TG.smartEdit and TG.On() and f:IsShown()
            and not (NS.Conditions and NS.Conditions.IsInert(rec))
        local l, bt = live and f:GetLeft(), live and f:GetBottom()
        if l and bt then
            local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
            c:SetAttribute("item", tostring(TG.INV[rec.smart.slot]))
            c:SetFrameStrata(f:GetFrameStrata())
            c:SetFrameLevel(f:GetFrameLevel() + 40)
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, bt * k)
            c:SetSize(f:GetWidth() * k, f:GetHeight() * k)
            c:Show()
        else
            c:Hide()
        end
    end
end

-- A new Smart Trinket starts with an empty sequence: the player picks its trinkets on its Swapping tab. Until then
-- it shows what Slot 1 wears.
function TG.NewSmart(dest, layoutId)
    if not TG.scanned then TG.ScanBags() end
    local w = TG.Worn("slot13")
    local rec = Store().NewIcon("item", { itemID = w }, dest, layoutId, Tr("Smart Trinket Icon"))
    if not rec then return nil end
    rec.smart = { slot = "slot13", seq = {}, auto = true, corner = true, anim = "flip" }
    Changed()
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

-- A typed item ID joins the sequence. Returns "added", "already", "full", "notTrinket" or "bad".
function TG.SmartAdd(rec, text)
    local id = tonumber(text and tostring(text):match("^%s*(%d+)%s*$"))
    if not id or id <= 0 then return "bad" end
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    if loc == nil then
        TG.Ask(id)
        return "bad", id
    end
    if loc ~= "INVTYPE_TRINKET" then return "notTrinket", id end
    return TG.SeqAdd(rec, rec.smart.slot, id), id
end

-- Events, only while a group or a Smart Trinket is drawn

TG.frame = CreateFrame("Frame")
TG.EVENTS = { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }

function TG.Arm(on)
    if on == TG.armed then return end
    TG.armed = on
    for _, e in ipairs(TG.EVENTS) do
        if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
    end
    -- a talent change may make a Talents line hold (only the events this client has)
    local cat = NS.TalentCatalog
    for _, e in ipairs((cat and cat.ValidEvents and cat.ValidEvents()) or {}) do
        TG.talentEvents[e] = true
        if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
    end
    if not on then
        TG.Tick(false)
        if NS.Conditions and NS.Conditions.Watch then NS.Conditions.Watch("TrinketGroup", nil) end
        TG.SyncKeys()
    end
end

-- The conditions the drawn sequences' While entries name, watched through the conditions module.
function TG.WatchWhile()
    local C = NS.Conditions
    if not (C and C.Watch) then return end
    local keys = {}
    for _, v in pairs(TG.views) do
        for _, slot in ipairs(TG.SLOTS) do
            for _, e in ipairs(TG.Conf(v.group).seq[slot]) do
                for _, l in ipairs(e.ands or {}) do keys[l.k] = true end
            end
        end
    end
    for _, rec in pairs(TG.smart) do
        for _, e in ipairs(TG.SmartSeq(rec)) do
            for _, l in ipairs(e.ands or {}) do keys[l.k] = true end
        end
    end
    -- the conditions module watches its own keys; places, classes and talents are read here
    keys.place, keys.class, keys.talents = nil, nil, nil
    C.Watch("TrinketGroup", next(keys) and keys or nil, TG.Kick)
end

TG.talentEvents = {}
TG.frame:SetScript("OnEvent", function(_, event, a1)
    if TG.talentEvents[event] then
        TG.Kick()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if a1 ~= 13 and a1 ~= 14 then return end
        TG.wornAt[a1 == 13 and "slot13" or "slot14"] = GetTime()
        TG.pending = nil
        TG.ScanBags()
        TG.Kick()
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
        or event == "PLAYER_ENTERING_WORLD" then
        -- a place entry may hold now (an area inside a zone too)
        TG.Kick()
    elseif event == "BAG_UPDATE_DELAYED" then
        TG.ScanBags()
        TG.Kick()
    elseif event == "BAG_UPDATE_COOLDOWN" then
        -- a trinket was just used: its Stays time starts now
        TG.Kick()
    elseif event == "PLAYER_REGEN_DISABLED" then
        TG.SyncCatchers()
        TG.Repaint()
    elseif event == "PLAYER_REGEN_ENABLED" then
        for _, s in ipairs(TG.SLOTS) do
            if TG.hold[s] and not TG.IsUse(TG.hold[s].id) then TG.hold[s] = nil end
        end
        if TG.keysPending then TG.SyncKeys() end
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
    TG.SyncKeys()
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
    if next(TG.views) == nil and next(TG.smart) == nil then
        TG.Arm(false)
    else
        TG.WatchWhile()
        TG.SyncKeys()
    end
end

if NS.Events and NS.Events.OnMessage then NS.Events.OnMessage("AD_VISIBILITY", "TrinketGroup", TG.ScanSmart) end

if NS.LayoutEngine and NS.LayoutEngine.RegisterGroupKind then
    NS.LayoutEngine.RegisterGroupKind("trinket", { place = TG.Place, release = TG.Release })
end
