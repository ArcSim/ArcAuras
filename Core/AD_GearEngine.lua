-- AD_GearEngine: Smart Gear's swap engine. The slots' rules (per character, class and spec, class or account), their
-- sequences and And lines, the settle that wears the first entry that can go on, Equipment Manager sets, keys and the
-- queue for combat end. The Smart Gear addon ships this same file: whichever copy loads first runs and the other uses
-- it. What it needs from its addon (the saved rules, condition reads, talents, words) comes through one host
-- (TG.SetHost); with none set it reads the game itself. Views (groups, icons) hook in by name through Call.
local ADDON, NS = ...
local MAJOR, MINOR = "SmartGearEngine-1", 2
local TG
if LibStub then
    TG = LibStub:NewLibrary(MAJOR, MINOR)
    if not TG then
        NS.GearEngine = LibStub(MAJOR)
        return
    end
else
    TG = NS.GearEngine or {}
end
NS.GearEngine = TG
TG.MINOR = MINOR
local C_Timer = NS.Perf and NS.Perf.Timers("AD_GearEngine") or C_Timer
local CreateFrame = NS.Perf and NS.Perf.Frames("GearEngine") or function(...) return CreateFrame(...) end

-- a view's own function by name, when its addon draws one (a group's repaint, the Smart Gear Icons' faces)
local function Call(name, ...)
    local f = rawget(TG, name)
    if f then return f(...) end
end
local function H() return TG.host or TG.ownHost end
local function Tr(s)
    local h = H()
    return (h and h.Tr) and h.Tr(s) or s
end

TG.SLOTS = { "slot13", "slot14" }
TG.INV = { slot13 = 13, slot14 = 14 }
TG.OTHER = { slot13 = "slot14", slot14 = "slot13", slot11 = "slot12", slot12 = "slot11" }
TG.WORD = { slot13 = "Slot 1", slot14 = "Slot 2" }
-- every other gear slot a group can swap, in the character sheet's order (retail has no ranged slot)
TG.GEAR = { "slot1", "slot2", "slot3", "slot15", "slot5", "slot9", "slot10", "slot6", "slot7", "slot8", "slot11", "slot12",
    "slot16", "slot17" }
if NS.IsForever then TG.GEAR[#TG.GEAR + 1] = "slot18" end
TG.GEAR_WORD = { slot1 = "Head", slot2 = "Neck", slot3 = "Shoulder", slot15 = "Back", slot5 = "Chest", slot9 = "Wrist",
    slot10 = "Hands", slot6 = "Waist", slot7 = "Legs", slot8 = "Feet", slot11 = "Ring 1", slot12 = "Ring 2",
    slot16 = "Main Hand", slot17 = "Off Hand", slot18 = "Ranged" }
TG.BADGE = { slot13 = "T1", slot14 = "T2", slot1 = "H", slot2 = "N", slot3 = "S", slot15 = "B", slot5 = "C", slot9 = "W",
    slot10 = "G", slot6 = "BT", slot7 = "L", slot8 = "F", slot11 = "R1", slot12 = "R2", slot16 = "MH", slot17 = "OH", slot18 = "R" }
-- what each slot takes, by the item's equip location
TG.FITS = { slot1 = { "INVTYPE_HEAD" }, slot2 = { "INVTYPE_NECK" }, slot3 = { "INVTYPE_SHOULDER" }, slot15 = { "INVTYPE_CLOAK" },
    slot5 = { "INVTYPE_CHEST", "INVTYPE_ROBE" }, slot9 = { "INVTYPE_WRIST" }, slot10 = { "INVTYPE_HAND" },
    slot6 = { "INVTYPE_WAIST" }, slot7 = { "INVTYPE_LEGS" }, slot8 = { "INVTYPE_FEET" }, slot11 = { "INVTYPE_FINGER" },
    slot12 = { "INVTYPE_FINGER" }, slot13 = { "INVTYPE_TRINKET" }, slot14 = { "INVTYPE_TRINKET" },
    slot16 = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND" },
    slot17 = { "INVTYPE_WEAPON", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE" },
    slot18 = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" } }
-- the Swapping tab's slot tabs: trinkets first, the two rings as one tab
TG.TABS = { { key = "trinkets", word = "Trinkets", slots = { "slot13", "slot14" } } }
TG.ALL = { "slot13", "slot14" }
TG.FIT = {}
for _, s in ipairs(TG.GEAR) do
    TG.INV[s] = tonumber(s:sub(5))
    TG.WORD[s] = TG.GEAR_WORD[s]
    TG.ALL[#TG.ALL + 1] = s
    if s == "slot11" then
        TG.TABS[#TG.TABS + 1] = { key = "rings", word = "Rings", slots = { "slot11", "slot12" } }
    elseif s ~= "slot12" then
        TG.TABS[#TG.TABS + 1] = { key = s, word = TG.GEAR_WORD[s], slots = { s } }
    end
end
for _, locs in pairs(TG.FITS) do
    for _, loc in ipairs(locs) do TG.FIT[loc] = true end
end
-- every rules key: the slots, then the Equipment Manager sets
TG.KEYS = {}
for _, s in ipairs(TG.ALL) do TG.KEYS[#TG.KEYS + 1] = s end
TG.KEYS[#TG.KEYS + 1] = "sets"
-- putting a use trinket on locks it this long; a cooldown no longer than this counts as ready
TG.LOCK = 30
-- the conditions a trinket may be worn while (the conditions module's keys)
TG.WHILE = { "mounted", "flying", "swimming", "resting", "instance", "openWorld", "raidInstance", "dungeon", "battleground",
    "arena", "encounter" }
TG.QUEUED = { 0.95, 0.76, 0.31 }
TG.GREEN = { 0.44, 0.80, 0.50 }
TG.RED = { 0.94, 0.54, 0.59 }
TG.NOTE = { 0.66, 0.72, 0.80 }
TG.queue = TG.queue or {}     -- [slot] = itemID clicked in combat, worn when combat ends
TG.hold = TG.hold or {}      -- [slot] = { id, at }: a trinket the player put on; auto swapping leaves the slot to it
TG.prev = TG.prev or {}      -- [slot] = what a Wear While rule took off, put back when it ends
TG.bags = TG.bags or {}      -- { { id, bag, slot }, ... } the trinkets in the bags at the last look
TG.spellOf = TG.spellOf or {}   -- [itemID] = its use spell, true for one with no ID, false for a passive trinket
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local EquipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName

function TG.On() return H().On() ~= false end

-- Reads

function TG.Worn(slot)
    local inv = slot and TG.INV[slot]
    if not inv then return nil end
    local id = GetInventoryItemID("player", inv)
    if id and Plain(id) then return id end
    return nil
end

function TG.IsTrinket(id)
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    return loc == "INVTYPE_TRINKET"
end

-- Whether an item goes in a slot (by its equip location).
function TG.Fits(id, slot)
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    for _, l in ipairs(TG.FITS[slot] or {}) do
        if l == loc then return true end
    end
    return false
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
            if id and Plain(id) then
                local _, _, _, loc = C_Item.GetItemInfoInstant(id)
                if loc and TG.FIT[loc] then
                    TG.bags[#TG.bags + 1] = { id = id, bag = bag, slot = s, trinket = loc == "INVTYPE_TRINKET" or nil }
                end
            end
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
        if b.trinket and not seen[b.id] then
            seen[b.id] = true
            out[#out + 1] = { id = b.id, where = "bag" }
        end
    end
    return out
end

-- What fits a gear slot, worn there (or in its pair) or in the bags, once each: { { id, where }, ... }.
function TG.OwnedFor(slot)
    if not TG.scanned then TG.ScanBags() end
    local out, seen = {}, {}
    for _, s in ipairs({ slot, TG.OTHER[slot] }) do
        local id = TG.Worn(s)
        if id and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, where = s }
        end
    end
    for _, b in ipairs(TG.bags) do
        if not seen[b.id] and TG.Fits(b.id, slot) then
            seen[b.id] = true
            out[#out + 1] = { id = b.id, where = "bag" }
        end
    end
    return out
end

-- Where an item is now: the slot it is worn in ("slot13", "slot2" ...), "bag" or "away" (the bank, or not carried).
function TG.Where(id)
    for _, slot in ipairs(TG.ALL) do
        if TG.Worn(slot) == id then return slot end
    end
    return TG.InBags(id) and "bag" or "away"
end

-- The group's picks and icons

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

function TG.UseEntry(id, n, stay)
    local e = TG.NewEntry(id, (n == 0) and "ready" or "early")
    e.n = (n and n > 0) and n or TG.EARLY
    e.stay = stay or TG.STAY
    return e
end

-- Rules belong to the slot (the host's Gear table): one sequence per slot ("slot13" ... or "sets", the Equipment
-- Manager sets), per character by default; a character uses the most specific rules it has: its own, its class and
-- spec (retail), its class, the account. Groups and icons only show and edit them. o in the calls below is the view
-- being edited (a group, an icon or nil); it only picks what repaints.
TG.SCOPES = { "char", "spec", "class", "account" }
TG.RANK = { char = 1, spec = 2, class = 3, account = 4 }
TG.listeners = TG.listeners or {}
local SPARE = {}

function TG.Scopes()
    local out = {}
    for _, s in ipairs(TG.SCOPES) do
        if s ~= "spec" or not NS.IsForever then out[#out + 1] = s end
    end
    return out
end

-- This character's entry (its class and spec kept for the scope picker's counts).
function TG.Me()
    local key = H().CharKey()
    if key == nil or key == "?" then return SPARE, "?" end
    local g = H().Gear()
    g.char = g.char or {}
    local c = g.char[key]
    if not c then
        c = {}
        g.char[key] = c
    end
    c.slots, c.pick = c.slots or {}, c.pick or {}
    local _, cls = UnitClass("player")
    if type(cls) == "string" and Plain(cls) then c.class = cls end
    local sp = not NS.IsForever and H().SpecID()
    if sp then c.spec = sp end
    return c, key
end

-- One scope's rules table for this character; create makes it.
function TG.Bucket(scope, create)
    local c = TG.Me()
    if c == SPARE then
        SPARE.slots = SPARE.slots or {}
        return SPARE.slots
    end
    if scope == "char" then return c.slots end
    local g = H().Gear()
    if scope == "account" then
        if create and not g.account then g.account = {} end
        return g.account
    end
    local k
    if scope == "class" then k = c.class end
    if scope == "spec" and not NS.IsForever and c.class and c.spec then k = c.class .. ":" .. c.spec end
    if not k then return nil end
    g[scope] = g[scope] or {}
    if create and not g[scope][k] then g[scope][k] = {} end
    return g[scope][k]
end

local function Has(r) return type(r) == "table" and type(r.seq) == "table" and #r.seq > 0 end

-- The rules this character uses for a slot and their scope; a scope with no entries is passed over.
function TG.RulesFor(slot)
    for _, s in ipairs(TG.SCOPES) do
        local b = TG.Bucket(s)
        local r = b and b[slot]
        if Has(r) then return r, s end
    end
    return nil
end

function TG.ScopeOf(slot)
    local _, s = TG.RulesFor(slot)
    return s
end

-- The rules shown before any entry exists: the ones at the scope this character picked for the slot.
function TG.Peek(slot)
    local r = TG.RulesFor(slot)
    if r then return r end
    local b = TG.Bucket(TG.Me().pick[slot] or "char")
    return b and b[slot]
end

-- The rules this character edits: the ones it uses, else new ones at its picked scope.
function TG.Edit(slot)
    local r, s = TG.RulesFor(slot)
    if r then return r, s end
    s = TG.Me().pick[slot] or "char"
    local b = TG.Bucket(s, true)
    if not b then
        s = "char"
        b = TG.Bucket(s, true)
    end
    b[slot] = b[slot] or {}
    b[slot].seq = b[slot].seq or {}
    return b[slot], s
end

-- A slot's sequence to read (never made by reading).
function TG.List(slot)
    local r = TG.RulesFor(slot)
    return r and r.seq or {}
end

-- The sequence the panel edits.
function TG.Seq(o, slot)
    if not (TG.INV[slot] or slot == "sets") then return {} end
    return (TG.Edit(slot)).seq
end

-- Other characters that keep their own rules for a slot under a scope (their own beat a wider one).
function TG.KeepOwn(slot, scope)
    local me, key = TG.Me()
    local n = 0
    for k, c in pairs(H().Gear().char or {}) do
        if k ~= key and type(c) == "table" and Has(c.slots and c.slots[slot]) then
            local reach = scope == "account" or (scope == "class" and c.class == me.class)
                or (scope == "spec" and c.class == me.class and c.spec == me.spec)
            if reach then n = n + 1 end
        end
    end
    return n
end

-- Who a slot's rules are for. Wider moves them there; narrower copies them down (the wider ones stay for the
-- others). Returns how many other characters keep their own.
function TG.SetScope(slot, scope)
    if not TG.RANK[scope] or (scope == "spec" and NS.IsForever) then return 0 end
    local c = TG.Me()
    local r, from = TG.RulesFor(slot)
    local to = TG.Bucket(scope, true)
    if not to then return 0 end
    if r and from ~= scope then
        if TG.RANK[scope] > TG.RANK[from] then
            to[slot] = r
            TG.Bucket(from)[slot] = nil
        else
            to[slot] = TG.DeepCopy(r)
        end
    end
    c.pick[slot] = (scope ~= "char") and scope or nil
    TG.RulesChanged(nil, slot)
    return TG.KeepOwn(slot, scope)
end

-- fn(slot) after any rules change, the panel's or another addon's.
function TG.Listen(fn)
    TG.listeners[#TG.listeners + 1] = fn
end

-- Swaps on its own: the slot's.
function TG.SlotAuto(o, slot)
    local r = TG.Peek(slot)
    return r ~= nil and r.auto == true
end

function TG.SetSlotAuto(o, slot, on)
    TG.Edit(slot).auto = (on == true) or nil
    TG.RulesChanged(o, slot)
end

-- Not while dead / Not while casting: the slot's, both on unless switched off.
function TG.SlotGuards(slot)
    local r = TG.Peek(slot)
    return not (r and r.notDead == false), not (r and r.notCasting == false)
end

function TG.SetSlotGuard(slot, field, on)
    if field ~= "notDead" and field ~= "notCasting" then return end
    local r = TG.Edit(slot)
    if on == false then r[field] = false else r[field] = nil end
    TG.RulesChanged(nil, slot)
end

-- The slots a view shows: an icon its own, a group its worn and gear slots, one slot's own key { slotView = key }.
function TG.ViewSlots(o)
    if type(o) ~= "table" then return {} end
    if type(o.smart) == "table" then return { o.smart.slot } end
    if TG.INV[o.slotView or ""] then return { o.slotView } end
    return Call("GroupSlots", o) or {}
end

-- The first slot whose sequence holds an item, and its place there (the two trinket slots, or the two rings, may both
-- hold one).
function TG.SeqSlotOf(g, id)
    for _, slot in ipairs(TG.ALL) do
        for i, e in ipairs(TG.List(slot)) do
            if e.id == id then return slot, i end
        end
    end
    return nil
end

function TG.RulesChanged(o, slot)
    local r = slot and TG.Peek(slot)
    -- a stamp that always moves forward, so a mirrored copy can tell which is newer
    if r then r.at = math.max(time and time() or 0, (tonumber(r.at) or 0) + 1) end
    Call("OnRules", o, slot)
    for _, fn in ipairs(TG.listeners) do fn(slot) end
    TG.Refresh()
end

local function SeqChanged(o, slot) TG.RulesChanged(o, slot) end

-- Adds a trinket to a slot's sequence: a While one at the top, a use one above the first Any time entry (which would
-- hide it), a passive one at the end. Returns "added", "already" or "full". The paired slot may hold it too: the slot
-- wearing it keeps it (CanGo), else the first slot takes it.
function TG.SeqAdd(o, slot, id, asWhile)
    local L = TG.Seq(o, slot)
    for _, e in ipairs(L) do
        if e.id == id then return "already" end
    end
    -- a group shows what its slots swap as item icons
    Call("Track", o, id)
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
    SeqChanged(o, slot)
    return "added"
end

function TG.SeqRemove(o, slot, i)
    table.remove(TG.Seq(o, slot), i)
    SeqChanged(o, slot)
end

function TG.SeqMove(o, slot, i, dir)
    local L = TG.Seq(o, slot)
    local j = i + dir
    if j < 1 or j > #L then return end
    L[i], L[j] = L[j], L[i]
    SeqChanged(o, slot)
end

function TG.SeqSet(o, slot, i, field, value)
    local e = TG.Seq(o, slot)[i]
    if not e then return end
    if field == "n" or field == "stay" then
        value = tonumber(value)
        value = value and math.max(0, math.min(600, math.floor(value + 0.5))) or (field == "n" and TG.EARLY or TG.STAY)
    end
    e[field] = value
    SeqChanged(o, slot)
end

-- A card with a condition And line (a place or a While: never only class or talents) sits at the top, under the
-- ones already there: it wins while its lines hold.
function TG.HasCondition(e)
    if e.on == "biome" then return true end
    for _, l in ipairs(e.ands or {}) do
        if not TG.WHO_LINE[l.k] then return true end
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

-- Sets when an entry goes on: "ready", "early", "always", "biome", "key" or "click". Older callers' "while:<condition>" and
-- "place:here" become Any time with that one condition line (class and talent lines stay).
function TG.SeqGo(o, slot, i, value)
    local L = TG.Seq(o, slot)
    local e = L[i]
    if not e or type(value) ~= "string" then return end
    local w = value:match("^while:(.+)$")
    if w or value == "place:here" then
        local keep = {}
        for _, l in ipairs(e.ands or {}) do
            if TG.WHO_LINE[l.k] then keep[#keep + 1] = l end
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
        if value == "biome" then ToTop(L, i) end
    else
        return
    end
    SeqChanged(o, slot)
end

-- And lines: up to TG.AND_MAX per card, every one must hold.
TG.AND_MAX = 4
TG.AND_KINDS = { "dungeon", "raidInstance", "battleground", "arena", "encounter", "place", "mounted", "flying", "swimming",
    "resting", "instance", "openWorld", "class", "talents" }
-- who a line is about, not where or when: a card with only these never rises to the top
TG.WHO_LINE = { class = true, talents = true, spec = true }
if not NS.IsForever then TG.AND_KINDS[#TG.AND_KINDS + 1] = "spec" end
-- biomes are Forever's: next to Location
if NS.IsForever then table.insert(TG.AND_KINDS, 7, "biome") end

-- A new Biome line starts with the item's own biomes ticked.
local function NewLine(e, kind)
    local l = { k = kind }
    local own = kind == "biome" and e.id and TG.BiomeOf(e.id)
    if own then
        l.biomes = {}
        for b in pairs(own) do l.biomes[b] = true end
    end
    return l
end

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
    e.ands[#e.ands + 1] = NewLine(e, kind or "dungeon")
    if kind == "place" then TG.AndPlace(o, slot, i, #e.ands, nil) end
    ToTop(L, i)
    SeqChanged(o, slot)
    return true
end

function TG.AndKind(o, slot, i, j, kind)
    local L = TG.Seq(o, slot)
    local e, l = Line(o, slot, i, j)
    if not (l and kind) or l.k == kind then return end
    e.ands[j] = NewLine(e, kind)
    if kind == "place" then TG.AndPlace(o, slot, i, j, nil) end
    ToTop(L, i)
    SeqChanged(o, slot)
end

function TG.AndDrop(o, slot, i, j)
    local e, l = Line(o, slot, i, j)
    if not l then return end
    table.remove(e.ands, j)
    if #e.ands == 0 then e.ands = nil end
    SeqChanged(o, slot)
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
    SeqChanged(o, slot)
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
    SeqChanged(o, slot)
end

-- A typed place name: trimmed, at most 60 letters; empty takes where the player stands.
function TG.AndPlaceName(o, slot, i, j, text)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "place") then return end
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    if text == "" then return TG.AndPlace(o, slot, i, j, nil) end
    l.pid, l.pname = nil, text:sub(1, 60)
    SeqChanged(o, slot)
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
    SeqChanged(o, slot)
end

-- Spec (retail): one spec on or off for line j; none picked holds for every spec.
function TG.AndSpec(o, slot, i, j, specID)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "spec") then return end
    specID = tonumber(specID)
    if not specID then
        l.specs = nil
    else
        l.specs = l.specs or {}
        l.specs[specID] = (not l.specs[specID]) or nil
        if not next(l.specs) then l.specs = nil end
    end
    SeqChanged(o, slot)
end

-- Biome: ticks one biome on or off for line j (key nil clears: any place).
function TG.AndBiome(o, slot, i, j, key)
    local _, l = Line(o, slot, i, j)
    if not (l and l.k == "biome") then return end
    if not key then
        l.biomes = nil
    else
        l.biomes = l.biomes or {}
        l.biomes[key] = (not l.biomes[key]) or nil
        if not next(l.biomes) then l.biomes = nil end
    end
    SeqChanged(o, slot)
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
            SeqChanged(o, slot)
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
            SeqChanged(o, slot)
        end,
        Mode = function() local l = L() return (l and l.talentMode == "any") and "any" or "all" end,
        SetMode = function(m)
            local l = L()
            if not l then return end
            l.talentMode = (m == "any") and "any" or nil
            SeqChanged(o, slot)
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
    if k == "talents" then return H().TalentsMet(l) ~= false end
    -- Forever has no specs: a spec line made on retail is passed over there, never false
    if k == "spec" then
        if NS.IsForever or not l.specs then return true end
        local id = H().SpecID()
        return id ~= nil and l.specs[id] == true
    end
    if k == "biome" then return not l.biomes or TG.InBiome(l.biomes) end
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
    local e = from and table.remove(TG.List(from), i) or TG.NewEntry(id)
    if from then SeqChanged(g, from) end
    if slot == "slot13" or slot == "slot14" then
        local L = TG.Seq(g, slot)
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
    SeqChanged(g, slot)
end

-- Keys: an entry set to "On its key" goes on while its key is toggled on. One plain button per bound key, clicked by
-- an override binding (set out of combat only); a press in combat still toggles, the swap waits for combat to end.
TG.keyOn = TG.keyOn or {}
TG.keyBtns = TG.keyBtns or {}

-- A key entry's toggle, by its slot and item (a set by its name).
function TG.KeyId(slot, id)
    return tostring(slot) .. ":" .. tostring(id)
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
    local function Bind(slot, e)
        if e.on ~= "key" or type(e.key) ~= "string" or e.key == "" then return end
        n = n + 1
        local name = "SmartGearKey" .. n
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
        b._tgKey = TG.KeyId(slot, e.set or e.id)
        SetOverrideBindingClick(TG.keyOwner, false, e.key, name)
    end
    -- an owner's own key: Swaps on its own on or off
    local function BindAuto(o, key)
        if type(key) ~= "string" or key == "" then return end
        n = n + 1
        local name = "SmartGearKey" .. n
        local b = TG.keyBtns[n]
        if not b then
            b = CreateFrame("Button", name, UIParent)
            TG.keyBtns[n] = b
        end
        b._tgAuto = o
        b:SetScript("OnClick", function(self) TG.ToggleAuto(self._tgAuto) end)
        SetOverrideBindingClick(TG.keyOwner, false, key, name)
    end
    for _, slot in ipairs(TG.KEYS) do
        for _, e in ipairs(TG.List(slot)) do Bind(slot, e) end
    end
    for _, p in ipairs(Call("AutoKeys") or {}) do BindAuto(p[1], p[2]) end
end

-- The Swaps on its own key: every slot the owner shows goes off when any swaps on its own, else all go on; the
-- game's message area says which (in combat too: the swaps themselves wait for combat end).
function TG.ToggleAuto(o)
    local slots = TG.ViewSlots(o)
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

-- Whether a slot swaps on its own (its rules have entries and Swaps on its own is on).
function TG.Swaps(slot)
    local r = TG.RulesFor(slot)
    return r ~= nil and r.auto == true
end

-- Whether a group shows a slot that swaps (its notes say what happens next only then).
function TG.Owns(g)
    for _, s in ipairs(TG.ViewSlots(g)) do
        if TG.Swaps(s) then return true end
    end
    return false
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
    return H().Read(when) == true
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
TG.wornAt = TG.wornAt or {}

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

-- Whether an entry can go on in this slot now (or, worn, stay on). An item the paired slot wears never can, unless
-- cross: then it counts as carried (the two slots trade in one swap).
function TG.CanGo(o, slot, e, cross)
    if e.set then return TG.SetCanGo(e) end
    local id, cur = e.id, TG.Worn(slot)
    local other = TG.Worn(TG.OTHER[slot]) == id
    if other and not cross then return false end
    if id ~= cur and not other and not TG.InBags(id) then return false end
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
            TG.keyOn[TG.KeyId(slot, id)] = nil
            return false
        end
    end
    -- every And line must hold (after Stays: a trinket in use keeps its time)
    if e.ands and TG.AndMiss(e) then return false end
    if on == "ready" then return Ready(l, d, 0) end
    if on == "early" then return Ready(l, d, e.n or TG.EARLY) end
    if on == "always" then return true end
    if on == "biome" then return TG.InItsBiome(id) end
    if on == "key" then return TG.keyOn[TG.KeyId(slot, id)] == true end
    return id == cur
end

-- The entry that goes on next in a slot: the first one (not worn) that can go on now, else the use trinket closest
-- to its time.
function TG.NextOf(o, slot)
    local cur, best, wait = TG.Worn(slot), nil, math.huge
    for _, e in ipairs(TG.List(slot)) do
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
local function SlotSwap(r, slot)
    local cur = TG.Worn(slot)
    if cur and TG.Left(cur, slot) == nil then return false end
    local h = TG.hold[slot]
    if h then
        local _, s, d = TG.Left(h.id, slot)
        if h.id ~= cur or ((d or 0) > TG.LOCK and (s or 0) > h.at) then TG.hold[slot] = nil end
    end
    if TG.hold[slot] then return false end
    for _, e in ipairs(r.seq) do
        if TG.CanGo(nil, slot, e) then
            if e.id == cur then return false end
            TG.Equip(e.id, slot, false)
            return true
        end
    end
    return TG.Trade(slot, cur)
end

-- Two paired slots each wanting what the other wears (both lists hold both items) would wait on each other for good:
-- when this slot's first wanted item is worn next door and the other slot's first wanted item is ours, they trade.
function TG.First(slot, cross)
    for _, e in ipairs(TG.List(slot)) do
        if not e.set and TG.CanGo(nil, slot, e, cross) then return e.id end
    end
    return nil
end

function TG.Trade(slot, cur)
    local pair = TG.OTHER[slot]
    if not (pair and cur) then return false end
    local want = TG.First(slot, true)
    local r = TG.RulesFor(pair)
    if not (want and want ~= cur and TG.Worn(pair) == want and r and r.auto == true and not TG.hold[pair]) then return false end
    -- the other slot's own Not while dead / casting hold it too
    local casting = UnitCastingInfo("player") or UnitChannelInfo("player")
    if (r.notDead ~= false and UnitIsDeadOrGhost("player")) or (r.notCasting ~= false and casting) then return false end
    if TG.First(pair, true) ~= cur then return false end
    TG.Equip(want, slot, false)
    return true
end

-- A view's Not while dead / Not while casting: its first slot's (setting one sets every slot it shows).
function TG.Guards(o)
    local s = TG.ViewSlots(o)[1]
    if not s then return true, true end
    return TG.SlotGuards(s)
end

function TG.SetGuard(o, field, on)
    for _, s in ipairs(TG.ViewSlots(o)) do TG.SetSlotGuard(s, field, on) end
end

-- Equipment Manager sets: one sequence ("sets") like a slot's; the first set that can go on is put on once (and
-- again only after another held or none did). A slot's own rules then win for that slot.
function TG.EquipSets()
    local E = C_EquipmentSet
    local out = {}
    if not (E and E.GetEquipmentSetIDs) then return out end
    for _, id in ipairs(E.GetEquipmentSetIDs() or {}) do
        local name, icon = E.GetEquipmentSetInfo(id)
        if type(name) == "string" and Plain(name) then out[#out + 1] = { id = id, name = name, icon = icon } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function TG.SetID(name)
    local E = C_EquipmentSet
    local id = type(name) == "string" and E and E.GetEquipmentSetID and E.GetEquipmentSetID(name)
    return type(id) == "number" and id or nil
end

-- A set joins the sets' sequence (Any time). Returns "added", "already", "full" or "bad".
function TG.SetAdd(o, name)
    if type(name) ~= "string" or name == "" then return "bad" end
    local L = TG.Seq(o, "sets")
    for _, e in ipairs(L) do
        if e.set == name then return "already" end
    end
    if #L >= TG.SEQ_MAX then return "full" end
    L[#L + 1] = { set = name, on = "always" }
    SeqChanged(o, "sets")
    return "added"
end

function TG.SetCanGo(e)
    if not TG.SetID(e.set) then return false end
    if e.ands and TG.AndMiss(e) then return false end
    if e.on == "always" then return true end
    if e.on == "key" then return TG.keyOn[TG.KeyId("sets", e.set)] == true end
    return TG.setClick == e.set
end

-- A click on a set: it goes on (after combat).
function TG.ClickSet(name)
    TG.setClick = name
    TG.Kick()
end

function TG.SetSwap(dead, casting)
    local r = TG.RulesFor("sets")
    local want
    for _, e in ipairs(r and r.seq or {}) do
        if (r.auto == true or TG.setClick == e.set) and TG.SetCanGo(e) then
            want = e.set
            break
        end
    end
    if not want then
        TG.setOn, TG.setClick = nil, nil
        return false
    end
    if want == TG.setOn and TG.setClick == nil then return false end
    if (r.notDead ~= false and dead) or (r.notCasting ~= false and casting) then return false end
    local id = TG.SetID(want)
    if not (id and C_EquipmentSet.UseEquipmentSet) then return false end
    TG.setOn, TG.setClick = want, nil
    C_EquipmentSet.UseEquipmentSet(id)
    local at = GetTime()
    TG.pending = { set = want, at = at }
    C_Timer.After(3, function()
        if TG.pending and TG.pending.at == at then
            TG.pending = nil
            TG.Kick()
        end
    end)
    return true
end

-- Out of combat: a queued click goes on first, then a set, then each slot that swaps on its own, not while dead or
-- casting unless its rules allow it. One swap at a time; the next waits for the slot to change.
function TG.Settle()
    if not TG.On() or InCombatLockdown() or TG.pending or CursorHasItem() then return end
    for _, slot in ipairs(TG.ALL) do
        local id = TG.queue[slot]
        if id then
            TG.queue[slot] = nil
            if TG.Worn(slot) ~= id and (TG.InBags(id) or TG.Worn(TG.OTHER[slot]) == id) then
                TG.Equip(id, slot, true)
                return
            end
        end
    end
    local dead = UnitIsDeadOrGhost("player")
    local casting = UnitCastingInfo("player") or UnitChannelInfo("player")
    if TG.SetSwap(dead, casting) then return end
    local wait = false
    for _, slot in ipairs(TG.ALL) do
        local r = TG.RulesFor(slot)
        if r and r.auto == true then
            if (r.notDead ~= false and dead) or (r.notCasting ~= false and casting) then
                wait = true
            elseif SlotSwap(r, slot) then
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
        Call("Repaint")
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

-- Forever's biomes: fixed lists of places where some items' bonuses are stronger ("in Snowy areas"). zones: open zones,
-- by area id; maps: whole instances, by map id; rooms: [area id] = its instance, for one area inside an instance (below
-- zero: a whole zone of it). A place may be in several.
-- biome data: written by the generator, never by hand
TG.BIOMES = {
    { key = "forest", word = "Forest and Grassland", short = "Forest",
        zones = { 1, 8, 10, 11, 12, 15, 16, 28, 33, 38, 40, 44, 45, 47, 85, 130, 139, 141, 148, 215, 267, 331, 357,
            361, 406, 490, 493, 616, 618, 1519, 1657, 16591, 16593, 16603, 16651, 16756, 17065 },
        maps = { 30, 33, 309, 429, 489, 529, 2974, 2981, 2997, 2998, 3039, 3049 },
        rooms = { [16667] = -3001, [17183] = 3052, [17185] = 3052, [17188] = 3052 } },
    { key = "swamp", word = "Swamp",
        zones = { 8, 11, 15, 148, 357, 490, 16591 },
        maps = { 43, 109, 349, 2970, 2998 },
        rooms = { [16667] = -3001, [16805] = 2981, [17183] = 3052, [17185] = 3052, [17187] = 3052, [17188] = 3052 } },
    { key = "wasteland", word = "Wasteland",
        zones = { 3, 4, 14, 17, 28, 40, 41, 46, 51, 85, 130, 139, 361, 405, 440, 1377, 1497, 1637, 16651 },
        maps = { 47, 129, 209, 329, 2999 },
        rooms = { [17181] = 3052, [17182] = 3052 } },
    { key = "snowy", word = "Snowy",
        zones = { 1, 36, 618 },
        maps = { 30 },
        rooms = { [16587] = 2981, [17179] = 3052, [17184] = 3052, [17186] = 3052 } },
    { key = "mountain", word = "Mountain",
        zones = { 1, 3, 16, 17, 25, 33, 36, 38, 41, 44, 45, 46, 47, 51, 215, 267, 400, 406, 616, 618, 1638, 16593 },
        maps = { 30, 529, 2974, 2981, 3039, 3049 } },
    { key = "desert", word = "Desert",
        zones = { 3, 4, 14, 17, 400, 405, 440, 1377, 1637, 3478 },
        maps = { 70, 209, 509, 531 },
        rooms = { [16017] = -2832, [16115] = -2853 } },
    { key = "haunted", word = "Haunted",
        zones = { 8, 10, 28, 41, 85, 130, 139, 361, 1497, 16651, 16756, 17065 },
        maps = { 33, 109, 129, 189, 209, 289, 309, 329, 349, 429, 533, 2921, 2970, 2999, 3065, 3109 },
        rooms = { [16590] = 2981, [16805] = 2981, [17180] = 3052 } },
}
TG.BIOME_ITEMS = {
    ["forest"] = { 18470, 19120, 21565, 21566, 21567, 21568, 270225, 270226, 270275, 270276, 271903, 271904, 271905,
        271906, 272059, 272060, 272061, 272062, 277910, 278211, 278480, 279891, 279892, 287043 },
    ["swamp"] = { 12930, 278250 },
    ["wasteland"] = { 277950, 278253 },
    ["wasteland haunted"] = { 11302, 20512 },
    ["snowy"] = { 249469, 274760, 278223, 278224, 278316, 278611, 278656 },
    ["mountain"] = { 11819, 227967, 278268, 278915, 278920 },
    ["desert"] = { 274648, 277844, 286556 },
    ["haunted"] = { 18472, 278433, 278450 },
}
-- end of biome data

local biomeOf = {}
for keys, ids in pairs(TG.BIOME_ITEMS) do
    local set = {}
    for k in keys:gmatch("%S+") do set[k] = true end
    for _, id in ipairs(ids) do biomeOf[id] = set end
end

-- The biomes an item has a bonus in ({ snowy = true }), or nil; always nil on retail, which has none.
function TG.BiomeOf(id)
    return NS.IsForever and biomeOf[id] or nil
end

-- An area's name in the client's own language.
local areaName = {}
local function AreaName(id)
    if not areaName[id] then
        local n = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
        if type(n) ~= "string" or n == "" then return nil end
        areaName[id] = n
    end
    return areaName[id]
end

-- The biomes the player stands in, as a set. Asked again only when the instance, zone or area changed.
local hereKey, hereSet
function TG.BiomesHere()
    local map, zone = TG.Here()
    local sub = GetSubZoneText and GetSubZoneText() or ""
    local key = map .. "/" .. zone .. "/" .. sub
    if key == hereKey then return hereSet end
    local set, unknown = {}, false
    local function Is(area, text)
        if text == "" then return false end
        local n = AreaName(area)
        if not n then unknown = true end
        return n == text
    end
    for _, b in ipairs(TG.BIOMES) do
        local on = false
        if map > 0 then
            for _, m in ipairs(b.maps) do on = on or m == map end
            for area, m in pairs(b.rooms or {}) do
                if m == map then on = on or Is(area, sub) elseif m == -map then on = on or Is(area, zone) end
            end
        else
            for _, area in ipairs(b.zones) do on = on or Is(area, zone) end
        end
        if on then set[b.key] = true end
    end
    -- nothing kept while the client still lacked a name or the zone's
    if zone ~= "" and not unknown then hereKey, hereSet = key, set end
    return set
end

-- Whether the player stands in any of these biomes. Passed over on retail, never false.
function TG.InBiome(set)
    if not NS.IsForever then return true end
    local here = TG.BiomesHere()
    for k in pairs(set or {}) do
        if here[k] then return true end
    end
    return false
end

function TG.InItsBiome(id)
    return TG.InBiome(biomeOf[id])
end

-- Biomes in a few words: the first in the list's order, and "+n" for the rest; nil for none.
function TG.BiomeWords(set)
    local first, n = nil, 0
    for _, b in ipairs(TG.BIOMES) do
        if set and set[b.key] then first, n = first or Tr(b.short or b.word), n + 1 end
    end
    return first and (n > 1 and first .. " +" .. (n - 1) or first) or nil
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
    SeqChanged(o, slot)
    return true
end

-- The entry a slot wears now on behalf of: the first that can go on of the worn trinket's entries, else its first.
function TG.ActiveOf(o, slot)
    local cur = TG.Worn(slot)
    local first
    for i, e in ipairs(TG.List(slot)) do
        if e.id == cur then
            first = first or i
            if TG.CanGo(o, slot, e) then return i end
        end
    end
    return first
end

-- The words of a condition a trinket goes on in: a place reads as it is ("In a dungeon"), the rest after "While".
function TG.GoWord(key)
    for _, d in ipairs(H().Vocab() or {}) do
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
    if l.k == "spec" then return Tr("Spec") end
    if l.k == "place" then return Tr("In %s"):format(l.pname or "") end
    if l.k == "biome" then return TG.BiomeWords(l.biomes) or Tr("Biome") end
    local some = TG.WHICH[l.k] ~= nil and TG.WhichWords(l)
    return some and Tr("In %s"):format(some) or TG.WhenWord(l.k)
end

function TG.WhenWord(key)
    for _, d in ipairs(H().Vocab() or {}) do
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
    if TG.INV[w] then return Tr("In %s"):format(Tr(TG.WORD[w])), "dim" end
    if w == "away" then return Tr(short and "Bank" or "In bank"), "bank" end
    if not short then
        local miss = e.ands and TG.AndMiss(e)
        if miss then return Tr("Waits: %s"):format(TG.LineWord(miss)), "dim" end
        if e.on == "key" and not TG.keyOn[TG.KeyId(slot, id)] then
            local k = (type(e.key) == "string" and e.key ~= "") and (GetBindingText and GetBindingText(e.key) or e.key) or Tr("its key")
            return Tr("Waits for %s"):format(k), "dim"
        end
        if e.on == "click" then return Tr("On a click"), "dim" end
        if e.on == "biome" and not TG.InItsBiome(id) then return Tr("Waits for its biome"), "dim" end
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

function TG.Mmss(n)
    n = math.ceil(n)
    return ("%d:%02d"):format(math.floor(n / 60), n % 60)
end

-- Whether an item waits in the queue for combat's end.
function TG.Queued(id)
    for _, s in ipairs(TG.ALL) do
        if TG.queue[s] == id then return true end
    end
    return false
end

-- What happens next, under a bag trinket.
function TG.NoteFor(g, id)
    for _, s in ipairs(TG.ALL) do
        if TG.queue[s] == id then return Tr("Queued for %s"):format(Tr(TG.WORD[s])), TG.QUEUED end
    end
    local slot, i = TG.SeqSlotOf(g, id)
    if not (slot and TG.Swaps(slot)) then return nil end
    local e = TG.List(slot)[i]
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
    if not TG.Swaps(slot) then return nil end
    local cur = TG.Worn(slot)
    if not (cur and TG.IsUse(cur)) then return nil end
    local l = TG.Left(cur, slot)
    if not (l and l > 0) then return nil end
    local away = false
    for _, e in ipairs(TG.List(slot)) do
        if e.id ~= cur and TG.CanGo(g, slot, e) then return nil end
        if e.on == "always" and TG.Where(e.id) == "away" then away = true end
    end
    if away then return Tr("Passive not in bags"), TG.RED end
    return nil
end

TG.frame = TG.frame or CreateFrame("Frame")
TG.EVENTS = { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }
-- only where this client has them: a set finished going on, a spec change (retail)
TG.EVENTS_IF = { "EQUIPMENT_SWAP_FINISHED", "PLAYER_SPECIALIZATION_CHANGED" }

-- Whether anything swaps or shows: a drawn view, any slot that swaps on its own, or sets.
function TG.Live()
    if not TG.On() then return false end
    if Call("Shown") then return true end
    for _, k in ipairs(TG.KEYS) do
        local r = TG.RulesFor(k)
        if r and (r.auto == true or k == "sets") then return true end
    end
    return false
end

-- Events, watches and keys follow what is live; then a settle.
function TG.Refresh()
    if TG.Live() then
        if not TG.scanned then TG.ScanBags() end
        TG.Arm(true)
        TG.WatchWhile()
        TG.SyncKeys()
        TG.Kick()
    else
        TG.Arm(false)
    end
end

function TG.Arm(on)
    if on == TG.armed then return end
    TG.armed = on
    for _, e in ipairs(TG.EVENTS) do
        if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
    end
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    for _, e in ipairs(TG.EVENTS_IF) do
        if valid and valid(e) then
            if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
        end
    end
    -- a talent change may make a Talents line hold (only the events this client has)
    for _, e in ipairs(H().TalentEvents() or {}) do
        TG.talentEvents[e] = true
        if on then TG.frame:RegisterEvent(e) else TG.frame:UnregisterEvent(e) end
    end
    if not on then
        Call("Tick", false)
        H().Watch(nil)
        TG.SyncKeys()
    end
end

-- The conditions the drawn sequences' While entries name, watched through the conditions module.
function TG.WatchWhile()
    local keys = {}
    for _, slot in ipairs(TG.KEYS) do
        for _, e in ipairs(TG.List(slot)) do
            for _, l in ipairs(e.ands or {}) do keys[l.k] = true end
        end
    end
    -- the conditions module watches its own keys; places, biomes, classes, specs and talents are read here
    keys.place, keys.class, keys.talents, keys.spec, keys.biome = nil, nil, nil, nil, nil
    H().Watch(next(keys) and keys or nil, TG.Kick)
end

TG.talentEvents = TG.talentEvents or {}
TG.frame:SetScript("OnEvent", function(_, event, a1)
    if TG.talentEvents[event] then
        TG.Kick()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        local key = "slot" .. tostring(a1)
        if not TG.INV[key] then return end
        TG.wornAt[key] = GetTime()
        -- a set changes many slots: it waits for the set to finish
        if not (TG.pending and TG.pending.set) then TG.pending = nil end
        TG.ScanBags()
        TG.Kick()
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
        or event == "PLAYER_ENTERING_WORLD" then
        -- a place entry may hold now (an area inside a zone too)
        TG.Kick()
    elseif event == "EQUIPMENT_SWAP_FINISHED" then
        if TG.pending and TG.pending.set then TG.pending = nil end
        TG.ScanBags()
        TG.Kick()
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        -- other rules may be this character's now (class and spec), and spec lines may hold
        if a1 == nil or a1 == "player" then TG.Refresh() end
    elseif event == "PLAYER_LOGIN" then
        TG.Refresh()
    elseif event == "BAG_UPDATE_DELAYED" then
        TG.ScanBags()
        TG.Kick()
    elseif event == "BAG_UPDATE_COOLDOWN" then
        -- a trinket was just used: its Stays time starts now
        TG.Kick()
    elseif event == "PLAYER_REGEN_DISABLED" then
        Call("SyncCatchers")
        Call("Repaint")
    elseif event == "PLAYER_REGEN_ENABLED" then
        for _, s in ipairs(TG.ALL) do
            if TG.hold[s] and not TG.IsUse(TG.hold[s].id) then TG.hold[s] = nil end
        end
        if TG.keysPending then TG.SyncKeys() end
        TG.Kick()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        TG.spellOf[a1] = nil
        Call("Repaint")
        Call("ItemInfo")
    end
end)

-- The group kind

-- slots swap by their own rules with nothing drawn too
TG.frame:RegisterEvent("PLAYER_LOGIN")

-- Another addon's copy of the rules (Smart Gear's own saved table, the same shape as Store.Gear's char / spec / class /
-- account): each rules entry, the newer by its stamp wins on both sides, so removing either addon loses nothing.
local function SyncRules(a, b)
    for k, r in pairs(b) do
        local x = a[k]
        if type(r) == "table" and (type(x) ~= "table" or (tonumber(r.at) or 0) > (tonumber(x.at) or 0)) then a[k] = TG.DeepCopy(r) end
    end
    for k, x in pairs(a) do
        local r = b[k]
        if type(x) == "table" and (type(r) ~= "table" or (tonumber(x.at) or 0) > (tonumber(r.at) or 0)) then b[k] = TG.DeepCopy(x) end
    end
end

function TG.Mirror(other)
    if type(other) ~= "table" then return end
    local mine = H().Gear()
    for _, f in ipairs({ "spec", "class" }) do
        mine[f] = type(mine[f]) == "table" and mine[f] or {}
        other[f] = type(other[f]) == "table" and other[f] or {}
        for key in pairs(other[f]) do mine[f][key] = mine[f][key] or {} end
        for key, b in pairs(mine[f]) do
            other[f][key] = type(other[f][key]) == "table" and other[f][key] or {}
            SyncRules(b, other[f][key])
        end
    end
    mine.account = type(mine.account) == "table" and mine.account or {}
    other.account = type(other.account) == "table" and other.account or {}
    SyncRules(mine.account, other.account)
    mine.char = type(mine.char) == "table" and mine.char or {}
    other.char = type(other.char) == "table" and other.char or {}
    for key in pairs(other.char) do mine.char[key] = mine.char[key] or {} end
    for key, c in pairs(mine.char) do
        local o = type(other.char[key]) == "table" and other.char[key] or {}
        other.char[key] = o
        c.slots = type(c.slots) == "table" and c.slots or {}
        o.slots = type(o.slots) == "table" and o.slots or {}
        SyncRules(c.slots, o.slots)
        c.class, c.spec = c.class or o.class, c.spec or o.spec
        o.class, o.spec = c.class, c.spec
        c.pick = type(c.pick) == "table" and c.pick or (type(o.pick) == "table" and TG.DeepCopy(o.pick)) or {}
        o.pick = TG.DeepCopy(c.pick)
    end
    TG.RulesChanged(nil)
end


-- The picture a slot's icon shows: its list's first use item, else its first item.
function TG.MainOf(key)
    local list = TG.List(key)
    for _, e in ipairs(list) do
        if e.id and TG.UseOf(e.id) ~= false then return e.id end
    end
    return list[1] and list[1].id
end

-- The host: what the engine asks its addon (On, Gear, CharKey, SpecID, Read, Watch, TalentsMet, TalentEvents, Vocab,
-- Tr). Arc Auras sets its own; without one the engine reads the game and keeps its rules in SmartGearDB.gear.
function TG.SetHost(h) TG.host = h end

local own = {}
TG.ownHost = own
function own.On() return true end
function own.Gear()
    if type(SmartGearDB) ~= "table" then SmartGearDB = {} end
    if type(SmartGearDB.gear) ~= "table" then SmartGearDB.gear = {} end
    return SmartGearDB.gear
end
-- the bare name on Forever (its realm names shift), "Name-Realm" on retail
function own.CharKey()
    local name = UnitName("player")
    if not Plain(name) or name == nil or name == "" or name == UNKNOWNOBJECT then return "?" end
    if NS.IsForever then return name end
    local realm = GetRealmName()
    if not realm or realm == "" then return "?" end
    return name .. "-" .. realm
end
-- retail's spec ID; a starter spec (below level 10) counts as none
function own.SpecID()
    local SI = C_SpecializationInfo
    local idx = SI and SI.GetSpecialization and SI.GetSpecialization()
    if type(idx) ~= "number" then return nil end
    local n = GetNumSpecializations and GetNumSpecializations()
    if n and idx > n then return nil end
    local id = SI.GetSpecializationInfo and SI.GetSpecializationInfo(idx)
    return type(id) == "number" and id or nil
end
local function Kind()
    local _, t = GetInstanceInfo()
    return t or "none"
end
own.READ = {
    mounted = function() return IsMounted and IsMounted() end,
    flying = function() return IsFlying and IsFlying() end,
    swimming = function() return IsSwimming and IsSwimming() end,
    resting = function() return IsResting and IsResting() end,
    instance = function() return Kind() ~= "none" end,
    openWorld = function() return Kind() == "none" end,
    dungeon = function() return Kind() == "party" end,
    raidInstance = function() return Kind() == "raid" end,
    battleground = function() return Kind() == "pvp" end,
    arena = function() return Kind() == "arena" end,
    encounter = function() return own.fight == true end,
}
function own.Read(key)
    local f = own.READ[key]
    if not f then return false end
    local v = f()
    return Plain(v) and v == true
end
-- watched keys are read every half second while any is watched; a boss pull comes by its events
function own.Watch(keys, fn)
    own.keys, own.fn = keys, fn
    own.seen = {}
    if keys then
        for k in pairs(keys) do own.seen[k] = own.Read(k) end
    end
    local f = own.frame
    if not f then
        f = CreateFrame("Frame")
        own.frame = f
        f:SetScript("OnEvent", function(_, event)
            own.fight = event == "ENCOUNTER_START"
            if own.fn then own.fn() end
        end)
        f:RegisterEvent("ENCOUNTER_START")
        f:RegisterEvent("ENCOUNTER_END")
    end
    if keys and not own.ticker then
        own.ticker = C_Timer.NewTicker(0.5, function()
            local moved = false
            for k in pairs(own.keys or {}) do
                local v = own.Read(k)
                if v ~= own.seen[k] then
                    own.seen[k] = v
                    moved = true
                end
            end
            if moved and own.fn then own.fn() end
        end)
    elseif not keys and own.ticker then
        own.ticker:Cancel()
        own.ticker = nil
    end
end
-- a Talents line: every required node taken and every excluded one not (or one of them with "any"); picks made for
-- another class or spec do not count
local function Taken(nodeID)
    local CT, TR = C_ClassTalents, C_Traits
    local cfg = CT and CT.GetActiveConfigID and CT.GetActiveConfigID()
    local info = cfg and TR and TR.GetNodeInfo and TR.GetNodeInfo(cfg, nodeID)
    if not info then return false, nil end
    local rank = info.activeRank or info.ranksPurchased or 0
    return rank > 0, info.activeEntry and info.activeEntry.entryID
end
function own.TalentsMet(c)
    if not ((c.talents and next(c.talents)) or (c.talentsNot and next(c.talentsNot))) then return true end
    local _, cls = UnitClass("player")
    local spec = not NS.IsForever and own.SpecID()
    local function Counts(id)
        local tc = c.talentClass and c.talentClass[id]
        if tc ~= nil and tc ~= cls then return false end
        local ts = c.talentSpec and c.talentSpec[id]
        return ts == nil or NS.IsForever or ts == spec
    end
    local function Met(id)
        local on, entry = Taken(id)
        local want = c.talentEntry and c.talentEntry[id]
        return on and (want == nil or entry == want)
    end
    local any, all, counted = false, true, false
    for id in pairs(c.talents or {}) do
        if Counts(id) then
            counted = true
            if Met(id) then any = true else all = false end
        end
    end
    for id in pairs(c.talentsNot or {}) do
        if Counts(id) then
            counted = true
            if not Met(id) then any = true else all = false end
        end
    end
    if counted and ((c.talentMode == "any" and not any) or (c.talentMode ~= "any" and not all)) then return false end
    return true
end
own.TALENT_EVENTS = { "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_COMBAT_CONFIG_CHANGED",
    "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "TRAIT_SUB_TREE_CHANGED" }
function own.TalentEvents()
    local out, valid = {}, C_EventUtils and C_EventUtils.IsEventValid
    for _, e in ipairs(own.TALENT_EVENTS) do
        if not valid or valid(e) then out[#out + 1] = e end
    end
    return out
end
own.VOCAB = {
    { key = "mounted", cat = "move", text = "Mounted" }, { key = "flying", cat = "move", text = "Flying" },
    { key = "swimming", cat = "move", text = "Swimming" }, { key = "resting", cat = "player", text = "Resting" },
    { key = "instance", cat = "place", text = "In an instance" }, { key = "openWorld", cat = "place", text = "Open world" },
    { key = "dungeon", cat = "place", text = "In a dungeon" }, { key = "raidInstance", cat = "place", text = "In a raid instance" },
    { key = "battleground", cat = "place", text = "In a battleground" }, { key = "arena", cat = "place", text = "In an arena" },
    { key = "encounter", cat = "place", text = "Boss encounter" },
}
function own.Vocab() return own.VOCAB end
