-- Smart Gear rules: one sequence per gear slot (and one for equipment sets), the only place the UI reads or edits
-- them. With Arc Auras' engine present (LibStub "SmartGearEngine-1") every read and edit is its call; without it,
-- Smart Gear's own copy in SmartGearDB.gear, in exactly the engine's shape so TG.Mirror can merge the two:
--   gear.char[charKey] = { class, spec, slots = { [key] = rules }, pick = { [key] = scope } }
--   gear.spec["CLASS:specID"][key], gear.class[CLASS][key], gear.account[key] = rules
--   rules = { seq, auto, notDead, notCasting, at }   (at only moves forward; an emptied entry keeps its stamp)
-- A character uses the most specific scope that has entries for a key: its own, spec, class, account.
local ADDON, ns = ...
local R = {}
ns.Rules = R

R.MAX = 8
R.SCOPES = { "char", "spec", "class", "account" }
R.SLOTS = { "slot1", "slot2", "slot3", "slot15", "slot5", "slot9", "slot10", "slot6", "slot7", "slot8", "slot11",
    "slot12", "slot13", "slot14", "slot16", "slot17", "slot18" }
-- what each slot takes, by the item's equip location
R.FITS = { slot1 = { "INVTYPE_HEAD" }, slot2 = { "INVTYPE_NECK" }, slot3 = { "INVTYPE_SHOULDER" }, slot15 = { "INVTYPE_CLOAK" },
    slot5 = { "INVTYPE_CHEST", "INVTYPE_ROBE" }, slot9 = { "INVTYPE_WRIST" }, slot10 = { "INVTYPE_HAND" },
    slot6 = { "INVTYPE_WAIST" }, slot7 = { "INVTYPE_LEGS" }, slot8 = { "INVTYPE_FEET" }, slot11 = { "INVTYPE_FINGER" },
    slot12 = { "INVTYPE_FINGER" }, slot13 = { "INVTYPE_TRINKET" }, slot14 = { "INVTYPE_TRINKET" },
    slot16 = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND" },
    slot17 = { "INVTYPE_WEAPON", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE" },
    slot18 = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" } }
R.WORD = { slot1 = "Head", slot2 = "Neck", slot3 = "Shoulder", slot15 = "Back", slot5 = "Chest", slot4 = "Shirt",
    slot19 = "Tabard", slot9 = "Wrist", slot10 = "Hands", slot6 = "Waist", slot7 = "Legs", slot8 = "Feet",
    slot11 = "Ring 1", slot12 = "Ring 2", slot13 = "Trinket 1", slot14 = "Trinket 2", slot16 = "Main Hand",
    slot17 = "Off Hand", slot18 = "Ranged", sets = "Equipment sets" }
-- the slot whose sequence may not hold the same item (an item is in one slot's sequence only)
R.PAIR = { slot11 = "slot12", slot12 = "slot11", slot13 = "slot14", slot14 = "slot13", slot16 = "slot17", slot17 = "slot16" }

R.GO = { "ready", "early", "always", "key", "click" }
R.GO_WORD = { ready = "When it is ready", early = "Before it is ready", always = "Any time", key = "On its key",
    click = "Only on a click", biome = "In its biome" }
R.KIND_WORD = { dungeon = "Dungeon", raidInstance = "Raid", battleground = "Battleground", arena = "Arena",
    openWorld = "Open world", mounted = "Mounted", swimming = "Swimming", resting = "Resting", class = "Class",
    talents = "Talents", spec = "Spec", biome = "Biome" }
R.SCOPE_WORD = { char = "This character", spec = "This spec", class = "Every %s", account = "Every character" }
-- Goes on can name a place or a While itself: that is Any time with the place as the first line (the engine's shape)
R.GO_PLACE_WORD = { dungeon = "In a dungeon", raidInstance = "In a raid", battleground = "In a battleground",
    arena = "In an arena", openWorld = "In the open world", mounted = "While mounted", swimming = "While swimming",
    resting = "While resting" }
R.WHO = { class = true, talents = true, spec = true }

local listeners = {}
local keepOwn = {}

-- the one live engine: Arc Auras' when it is loaded (LibStub), else our own copy (Engine\GearEngine.lua);
-- nil only when neither loaded. o (the view) is always nil from here.
local function E()
    local L = _G.LibStub
    local lib = type(L) == "table" and L.GetLibrary and L:GetLibrary("SmartGearEngine-1", true) or nil
    return lib or ns.GearEngine
end
R.Engine = E

-- WoW Forever (toc 1.x) keys a character by its bare name, retail by Name-Realm, as the engine does
function R.IsForever()
    local toc = select(4, GetBuildInfo())
    return type(toc) == "number" and toc < 100000
end

function R.CharKey()
    local name = UnitName("player") or "?"
    if R.IsForever() then return name end
    return name .. "-" .. (GetRealmName and GetRealmName() or "")
end

function R.Class()
    local _, class = UnitClass("player")
    return class or "?"
end

-- retail only: Forever has no specializations, so the spec step never exists there
function R.SpecID()
    if R.IsForever() or not (GetSpecialization and GetSpecializationInfo) then return nil end
    local idx = GetSpecialization()
    if not idx or idx == 0 then return nil end
    return GetSpecializationInfo(idx)
end

function R.SpecKey()
    local id = R.SpecID()
    return id and (R.Class() .. ":" .. tostring(id)) or nil
end

local function DB()
    SmartGearDB = SmartGearDB or {}
    local g = SmartGearDB.gear
    if type(g) ~= "table" then g = {}; SmartGearDB.gear = g end
    g.char = g.char or {}
    g.spec = g.spec or {}
    g.class = g.class or {}
    g.account = g.account or {}
    return g
end

-- this character's entry, with its class and spec kept current
local function Me()
    local g = DB()
    local key = R.CharKey()
    local c = g.char[key]
    if not c then c = { slots = {}, pick = {} }; g.char[key] = c end
    c.slots = c.slots or {}
    c.pick = c.pick or {}
    c.class = R.Class()
    c.spec = R.SpecID()
    return c
end

-- the key -> rules table of a scope for this character
local function Bucket(scope, make)
    local g = DB()
    if scope == "char" then return Me().slots end
    if scope == "account" then return g.account end
    local k = scope == "spec" and R.SpecKey() or scope == "class" and R.Class() or nil
    if not k then return nil end
    local t = g[scope][k]
    if not t and make then t = {}; g[scope][k] = t end
    return t
end

-- the scopes this character can use, most specific first
function R.Scopes()
    local tg = E()
    if tg then return tg.Scopes() end
    local out = { "char" }
    if R.SpecKey() then out[#out + 1] = "spec" end
    out[#out + 1] = "class"
    out[#out + 1] = "account"
    return out
end

-- the rules that hold for this character: the most specific scope with entries for the key
local function Find(key)
    for _, scope in ipairs(R.Scopes()) do
        local b = Bucket(scope, false)
        local r = b and b[key]
        if r and r.seq and #r.seq > 0 then return r, scope end
    end
    return nil, Me().pick[key] or "char"
end

local function Stamp(r) r.at = math.max(time(), (r.at or 0) + 1) end

local function Fire(key)
    for _, cb in ipairs(listeners) do cb(key) end
end

function R.OnChange(cb) listeners[#listeners + 1] = cb end

function R.Get(key)
    local tg = E()
    if tg then
        local r = tg.RulesFor(key)
        return { seq = r and r.seq or {}, auto = not r or r.auto == true, scope = tg.ScopeOf(key) or "char" }
    end
    local r, scope = Find(key)
    if not r then return { seq = {}, auto = true, scope = scope } end
    return { seq = r.seq, auto = r.auto == true, scope = scope }
end

function R.Has(key)
    return #R.Get(key).seq > 0
end

-- the entry this character writes to: where its rules live now, else the scope it picked, else its own
local function Own(key)
    local r, scope = Find(key)
    if r then return r, scope end
    local b = Bucket(scope, true) or Me().slots
    r = b[key]
    if not r then r = { seq = {}, auto = true }; b[key] = r end
    r.seq = r.seq or {}
    return r, scope
end

local function Touch(r, key)
    Stamp(r)
    Fire(key)
end

-- facts the cards show
function R.Item(id)
    local name, _, quality, _, _, _, _, _, equipLoc, icon = C_Item.GetItemInfo(id)
    if not name and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    local spell = C_Item.GetItemSpell and C_Item.GetItemSpell(id)
    local trinket = equipLoc == "INVTYPE_TRINKET"
    return { id = id, name = name or ("item " .. id), quality = quality or 1,
        icon = icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400,
        equipLoc = equipLoc, trinket = trinket, use = trinket and spell ~= nil }
end

-- a set by its name (how rules keep it: an ID changes when a set is remade) or by its ID
function R.SetInfo(set)
    if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo) then return nil end
    local id = set
    if type(set) == "string" then
        id = C_EquipmentSet.GetEquipmentSetID and C_EquipmentSet.GetEquipmentSetID(set)
        if not id then
            for _, sid in ipairs(C_EquipmentSet.GetEquipmentSetIDs and C_EquipmentSet.GetEquipmentSetIDs() or {}) do
                if C_EquipmentSet.GetEquipmentSetInfo(sid) == set then id = sid break end
            end
        end
        if not id then return { name = set, icon = 134400 } end
    end
    local name, icon = C_EquipmentSet.GetEquipmentSetInfo(id)
    if not name then return nil end
    return { id = id, name = name, icon = icon or 134400 }
end

function R.Wearing(slot)
    local n = tonumber(tostring(slot):match("%d+"))
    return n and GetInventoryItemID("player", n) or nil
end

local function FitsLoc(slot, equipLoc)
    for _, loc in ipairs(R.FITS[slot] or {}) do
        if loc == equipLoc then return true end
    end
    return false
end

-- what can be added to a key: for a slot, the worn item and every bag item that fits; for "sets", the sets
function R.Fits(key)
    local out = {}
    local taken = {}
    for _, x in ipairs(R.Get(key).seq) do taken[x.id or x.set] = true end
    if key == "sets" then
        local ids = C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs and C_EquipmentSet.GetEquipmentSetIDs() or {}
        for _, id in ipairs(ids) do
            local name = C_EquipmentSet.GetEquipmentSetInfo(id)
            if name and not taken[name] then out[#out + 1] = { id = name, where = "set" } end
        end
        return out
    end
    local worn = R.Wearing(key)
    if worn and not taken[worn] then out[#out + 1] = { id = worn, where = "Worn" }; taken[worn] = true end
    -- one item may sit in both paired slots' sequences (a trinket in slot 1 here, in slot 2 there), so the paired
    -- slot's worn item is offered too; the engine never takes one the other slot is wearing
    local pair = R.PAIR[key]
    local other = pair and R.Wearing(pair)
    if other and not taken[other] and FitsLoc(key, select(9, C_Item.GetItemInfo(other))) then
        out[#out + 1] = { id = other, where = R.WORD[pair] or pair }
        taken[other] = true
    end
    local bags = tonumber(NUM_BAG_SLOTS) or 4
    for bag = 0, bags do
        local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
        for s = 1, n do
            local id = C_Container.GetContainerItemID(bag, s)
            if id and not taken[id] then
                local loc = select(9, C_Item.GetItemInfo(id))
                if FitsLoc(key, loc) then out[#out + 1] = { id = id, where = "Bags" }; taken[id] = true end
            end
        end
    end
    return out
end

-- The engine's biomes in its order, { key, word (a list row), short (a closed field) }; empty on retail, which has
-- none, and without the engine.
function R.Biomes()
    local tg = E()
    local out = {}
    if not (tg and R.IsForever() and type(tg.BIOMES) == "table" and type(tg.AndBiome) == "function") then return out end
    local h = tg.host or tg.ownHost
    for _, b in ipairs(tg.BIOMES) do
        out[#out + 1] = { key = b.key, word = h and h.Tr and h.Tr(b.word) or b.word,
            short = tg.BiomeWords({ [b.key] = true }) or b.word }
    end
    return out
end

-- Whether an item has a bonus in some biome (always no on retail).
function R.HasBiome(id)
    local tg = E()
    return id ~= nil and tg ~= nil and type(tg.BiomeOf) == "function" and R.IsForever() and tg.BiomeOf(id) ~= nil
end

-- the And kinds offered here; Spec only where specs exist, Biome only on Forever. Talents comes with the engine's
-- talent picker; a saved talents line still shows and holds.
function R.Kinds()
    local out = { "dungeon", "raidInstance", "battleground", "arena", "openWorld" }
    if #R.Biomes() > 0 then out[#out + 1] = "biome" end
    for _, k in ipairs({ "mounted", "swimming", "resting", "class" }) do out[#out + 1] = k end
    if R.SpecKey() then out[#out + 1] = "spec" end
    return out
end

-- an And line in the engine's shape, and its picks as one list { value, name } whatever the kind
local function NewLine(kind)
    if kind == "dungeon" or kind == "raidInstance" then return { k = kind, pids = {}, pnames = {} } end
    if kind == "class" then return { k = kind, classes = {} } end
    if kind == "spec" then return { k = kind, specs = {} } end
    return { k = kind }
end

function R.LinePicks(l)
    local out = {}
    if l.k == "dungeon" or l.k == "raidInstance" then
        for n, p in ipairs(l.pids or {}) do out[#out + 1] = { value = p, name = (l.pnames and l.pnames[n]) or tostring(p) } end
    elseif l.k == "class" then
        for tag in pairs(l.classes or {}) do
            local nm = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[tag]
            out[#out + 1] = { value = tag, name = type(nm) == "string" and nm or tag }
        end
        table.sort(out, function(a, b) return a.name < b.name end)
    elseif l.k == "spec" then
        for id in pairs(l.specs or {}) do
            local _, name = GetSpecializationInfoByID and GetSpecializationInfoByID(id)
            out[#out + 1] = { value = id, name = type(name) == "string" and name or tostring(id) }
        end
        table.sort(out, function(a, b) return a.name < b.name end)
    elseif l.k == "biome" then
        for _, b in ipairs(R.Biomes()) do
            if l.biomes and l.biomes[b.key] then out[#out + 1] = { value = b.key, name = b.short } end
        end
    end
    return out
end

-- edits
-- With the engine present every edit is its call (o = nil); without it, Smart Gear's own copy.

-- an And line's picks as the engine keeps them: one toggle per pick that changes
local function EngineToggles(tg, key, i, j, l, picks)
    local want, have = {}, {}
    for _, p in ipairs(picks) do want[p.value] = true end
    for _, p in ipairs(R.LinePicks(l)) do have[p.value] = true end
    local function toggle(v, name)
        if l.k == "class" then tg.AndClass(nil, key, i, j, v)
        elseif l.k == "spec" then tg.AndSpec(nil, key, i, j, v)
        elseif l.k == "biome" then tg.AndBiome(nil, key, i, j, v)
        else tg.AndWhich(nil, key, i, j, v, name) end
    end
    if #picks == 0 and (l.k == "dungeon" or l.k == "raidInstance") then
        tg.AndWhich(nil, key, i, j, nil)
        return
    end
    for v in pairs(have) do if want[v] == nil then toggle(v) end end
    for _, p in ipairs(picks) do if not have[p.value] then toggle(p.value, p.name) end end
end

local ENGINE = {
    Add = function(tg, key, id)
        local fresh = tg.Peek(key) == nil
        local res = key == "sets" and tg.SetAdd(nil, id) or tg.SeqAdd(nil, key, id)
        -- a slot's first item: swapping is what Smart Gear is for, so it swaps on its own (as a new Smart Gear Icon does)
        if res == "added" and fresh then tg.SetSlotAuto(nil, key, true) end
        return res == "added"
    end,
    Remove = function(tg, key, i) tg.SeqRemove(nil, key, i) end,
    Move = function(tg, key, i, dir) tg.SeqMove(nil, key, i, dir) end,
    SetGo = function(tg, key, i, on, n)
        tg.SeqGo(nil, key, i, on)
        if n then tg.SeqSet(nil, key, i, "n", n) end
    end,
    SetStay = function(tg, key, i, s) tg.SeqSet(nil, key, i, "stay", s) end,
    AddAnd = function(tg, key, i, kind) tg.AndAdd(nil, key, i, kind or "dungeon") end,
    SetAnd = function(tg, key, i, j, kind, picks)
        local x = R.Get(key).seq[i]
        local l = x and x.ands and x.ands[j]
        if not l then return end
        if kind and kind ~= l.k then tg.AndKind(nil, key, i, j, kind); return end
        if picks then EngineToggles(tg, key, i, j, l, picks) end
    end,
    RemoveAnd = function(tg, key, i, j) tg.AndDrop(nil, key, i, j) end,
    SetAuto = function(tg, key, on) tg.SetSlotAuto(nil, key, on and true or false) end,
    SetScope = function(tg, key, scope) keepOwn[key] = tg.SetScope(key, scope) or 0 end,
}
for name, fn in pairs(ENGINE) do
    ENGINE[name] = function(...)
        local tg = E()
        if not tg then return false, nil end
        return true, fn(tg, ...)
    end
end

function R.Add(key, id)
    local via, res = ENGINE.Add(key, id)
    if via then return res end
    local r = Own(key)
    if #r.seq >= R.MAX then return false end
    for _, x in ipairs(r.seq) do if (x.id or x.set) == id then return false end end
    if key == "sets" then
        r.seq[#r.seq + 1] = { set = id, on = "always", ands = {} }
    else
        local use = R.Item(id).use
        local entry = { id = id, on = use and "ready" or "always", n = 30, stay = use and 20 or 0, ands = {} }
        -- a use item goes above the first Any time entry, so the always-on fallback stays last
        local at
        if use then
            for i, x in ipairs(r.seq) do if x.on == "always" then at = i break end end
        end
        table.insert(r.seq, at or (#r.seq + 1), entry)
    end
    Touch(r, key)
    return true
end

function R.Remove(key, i)
    if ENGINE.Remove(key, i) then return end
    local r = Own(key)
    if not r.seq[i] then return end
    table.remove(r.seq, i)
    Touch(r, key)
end

function R.Move(key, i, dir)
    if ENGINE.Move(key, i, dir) then return end
    local r = Own(key)
    local j = i + dir
    if not r.seq[i] or not r.seq[j] then return end
    r.seq[i], r.seq[j] = r.seq[j], r.seq[i]
    Touch(r, key)
end

-- the line Goes on shows as its own choice: an Any time entry's first line when it is a place or a While
function R.GoLine(x)
    local l = x and x.on == "always" and x.ands and x.ands[1]
    if l and not R.WHO[l.k] and R.GO_PLACE_WORD[l.k] then return l end
    return nil
end

function R.GoOf(x)
    local l = R.GoLine(x)
    if l then return "while:" .. l.k end
    return x and x.on
end

-- Goes on's choices for an entry: the cooldown ones for a use item, Any time, its biome for an item that has one, the
-- places and Whiles, key, click
function R.GoChoices(x, isSets)
    local out = {}
    local use = x and x.id and not isSets and R.Item(x.id).use
    for _, on in ipairs(R.GO) do
        if use or (on ~= "ready" and on ~= "early") then out[#out + 1] = { value = on, text = R.GO_WORD[on] } end
        if on == "always" then
            if x and not isSets and R.HasBiome(x.id) then
                out[#out + 1] = { value = "biome", text = R.GO_WORD.biome }
            end
            for _, k in ipairs(R.Kinds()) do
                if R.GO_PLACE_WORD[k] then out[#out + 1] = { value = "while:" .. k, text = R.GO_PLACE_WORD[k] } end
            end
        end
    end
    return out
end

-- on = "while:<kind>" puts that place first (a place already there changes kind, the other lines stay); leaving a
-- place for another choice drops its line
function R.SetGo(key, i, on, n)
    local cur = R.Get(key).seq[i]
    if not cur then return end
    local kind = type(on) == "string" and on:match("^while:(.+)$")
    local had = R.GoLine(cur)
    if kind then
        if had then
            if had.k ~= kind then R.SetAnd(key, i, 1, kind) end
            return
        end
        if ENGINE.SetGo(key, i, on) then return end
        local r = Own(key)
        local x = r.seq[i]
        local keep = { NewLine(kind) }
        for _, l in ipairs(x.ands or {}) do
            if R.WHO[l.k] then keep[#keep + 1] = l end
        end
        x.on, x.ands = "always", keep
        Touch(r, key)
        return
    end
    if had then
        R.RemoveAnd(key, i, 1)
        if on == "always" then return end
    end
    if ENGINE.SetGo(key, i, on, n) then return end
    local r = Own(key)
    local x = r.seq[i]
    if not x then return end
    x.on = on
    if n then x.n = n end
    Touch(r, key)
end

function R.SetStay(key, i, s)
    if ENGINE.SetStay(key, i, s) then return end
    local r = Own(key)
    local x = r.seq[i]
    if not x then return end
    x.stay = s
    Touch(r, key)
end

function R.AddAnd(key, i, kind)
    if ENGINE.AddAnd(key, i, kind) then return end
    local r = Own(key)
    local x = r.seq[i]
    if not x then return end
    x.ands = x.ands or {}
    x.ands[#x.ands + 1] = NewLine(kind or "dungeon")
    Touch(r, key)
end

-- kind: a new kind (its picks start empty); picks: the whole list of { value, name } the line now holds
function R.SetAnd(key, i, j, kind, picks)
    if ENGINE.SetAnd(key, i, j, kind, picks) then return end
    local r = Own(key)
    local x = r.seq[i]
    local l = x and x.ands and x.ands[j]
    if not l then return end
    if kind and kind ~= l.k then
        x.ands[j] = NewLine(kind)
    elseif picks then
        if l.k == "dungeon" or l.k == "raidInstance" then
            l.pids, l.pnames = {}, {}
            for _, p in ipairs(picks) do l.pids[#l.pids + 1] = p.value; l.pnames[#l.pnames + 1] = p.name end
        elseif l.k == "class" then
            l.classes = {}
            for _, p in ipairs(picks) do l.classes[p.value] = true end
        elseif l.k == "spec" then
            l.specs = {}
            for _, p in ipairs(picks) do l.specs[p.value] = true end
        end
    end
    Touch(r, key)
end

function R.RemoveAnd(key, i, j)
    if ENGINE.RemoveAnd(key, i, j) then return end
    local r = Own(key)
    local x = r.seq[i]
    if not (x and x.ands and x.ands[j]) then return end
    table.remove(x.ands, j)
    Touch(r, key)
end

function R.SetAuto(key, on)
    if ENGINE.SetAuto(key, on) then return end
    local r = Own(key)
    r.auto = on and true or nil
    Touch(r, key)
end

-- Widening moves this character's rules up to the wider scope (characters with their own keep theirs); narrowing
-- copies the wider rules down to this character and leaves them for the others. A key with no rules yet only
-- remembers the pick. The narrower copies left behind are emptied, not dropped, so their stamp travels.
function R.SetScope(key, scope)
    if ENGINE.SetScope(key, scope) then Fire(key) return end
    local me = Me()
    me.pick[key] = scope ~= "char" and scope or nil
    local r, from = Find(key)
    if r and from ~= scope then
        local rank = {}
        for n, s in ipairs(R.SCOPES) do rank[s] = n end
        local dest = Bucket(scope, true)
        if dest then
            local copy = CopyTable(r)
            copy.at = math.max(time(), (r.at or 0) + 1, (dest[key] and dest[key].at or 0) + 1)
            dest[key] = copy
            for _, s in ipairs(R.SCOPES) do
                if rank[s] < rank[scope] then
                    local b = Bucket(s, false)
                    if b and b[key] and #(b[key].seq or {}) > 0 then
                        b[key].seq = {}
                        Stamp(b[key])
                    end
                end
            end
        end
    end
    Fire(key)
end

-- how many other characters keep their own rules for this key when it is widened to scope
function R.KeepOwn(key, scope)
    if E() then return keepOwn[key] or 0 end
    local g = DB()
    local me, class, spec = R.CharKey(), R.Class(), R.SpecID()
    local n = 0
    for ck, c in pairs(g.char) do
        local r = ck ~= me and c.slots and c.slots[key]
        if r and r.seq and #r.seq > 0 and (scope == "account" or (c.class == class and (scope ~= "spec" or c.spec == spec))) then
            n = n + 1
        end
    end
    return n
end

function R.ScopeWord(scope)
    local w = R.SCOPE_WORD[scope] or scope
    if scope == "class" then
        local name = UnitClass("player")
        return w:format(name or "class")
    end
    return w
end

-- the window's PREVIEW row
-- Whether one of these biomes is at a previewed place: where you stand for the open world or the instance you are in,
-- else the instances that are one biome throughout (one with biomes only in some rooms cannot be known from outside).
local function BiomeAt(set, place)
    local tg = E()
    if not (tg and tg.BIOMES and R.IsForever()) then return true end
    local here = place.kind == "world" or (place.id ~= nil and place.id == select(8, GetInstanceInfo()))
    if here then return tg.InBiome(set) == true end
    for _, b in ipairs(tg.BIOMES) do
        if set and set[b.key] then
            for _, map in ipairs(b.maps or {}) do if map == place.id then return true end end
        end
    end
    return false
end

-- What a slot would wear at a place, judged on the place lines alone: anything the preview cannot know (a key, a
-- click, mounted) counts as not holding; class and spec are judged for this character.
local function HoldsAt(x, place)
    if x.on == "key" or x.on == "click" then return false end
    if x.on == "biome" and not BiomeAt(R.HasBiome(x.id) and E().BiomeOf(x.id) or nil, place) then return false end
    for _, a in ipairs(x.ands or {}) do
        local pids = a.pids or {}
        local function at(kind)
            if place.kind ~= kind then return false end
            if #pids == 0 then return true end
            for _, p in ipairs(pids) do if p == place.id then return true end end
            return false
        end
        if a.k == "dungeon" then if not at("dungeon") then return false end
        elseif a.k == "raidInstance" then if not at("raid") then return false end
        elseif a.k == "openWorld" then if place.kind ~= "world" then return false end
        elseif a.k == "class" then if next(a.classes or {}) and not (a.classes or {})[R.Class()] then return false end
        elseif a.k == "spec" then
            local id = R.SpecID()
            if id and next(a.specs or {}) and not a.specs[id] then return false end
        elseif a.k == "biome" then if a.biomes and not BiomeAt(a.biomes, place) then return false end
        elseif a.k ~= "talents" then return false
        end
    end
    return true
end

function R.Preview(key, place)
    local e = R.Get(key)
    if not e.auto then return nil end
    for _, x in ipairs(e.seq) do
        if HoldsAt(x, place) then return x.id end
    end
    return nil
end

-- the first dungeon and raid any And line names, for the preview chips
function R.PreviewPlaces()
    local out = {}
    for _, key in ipairs(R.SLOTS) do
        for _, x in ipairs(R.Get(key).seq) do
            for _, a in ipairs(x.ands or {}) do
                local kind = a.k == "dungeon" and "dungeon" or a.k == "raidInstance" and "raid" or nil
                if kind and not out[kind] and a.pids and a.pids[1] then
                    out[kind] = { id = a.pids[1], name = (a.pnames and a.pnames[1]) or tostring(a.pids[1]) }
                end
            end
        end
    end
    return out
end

-- on-screen icons
-- A slot's on-screen icon is the engine's Smart Gear Icon while the engine offers MakeIcon; without it, Smart Gear's
-- own (ns.Icons). Making one builds a secure button, so a click in combat waits for combat's end.
local iconWait = {}

local function EngineIcons()
    local tg = E()
    return tg ~= nil and type(tg.MakeIcon) == "function"
end

-- Smart Gear's own icons, only while the engine draws none
local function OwnIcons()
    if EngineIcons() then return nil end
    return ns.Icons
end

function R.CanIcon(key)
    if key == nil or key == "sets" then return false end
    if EngineIcons() then return true end
    local own = ns.Icons
    return own ~= nil and own.Can(key) == true
end

function R.IconOf(key)
    if not R.CanIcon(key) then return nil end
    local own = OwnIcons()
    if own then return own.Of(key) end
    return E().IconOf(key)
end

function R.IconWaits(key) return iconWait[key] == true end

function R.MakeIcon(key)
    if not R.CanIcon(key) then return nil end
    if InCombatLockdown() then
        iconWait[key] = true
        Fire(key)
        return nil
    end
    iconWait[key] = nil
    local own = OwnIcons()
    -- its change reaches the listeners through ns.Icons.OnChange
    if own then return own.Make(key) end
    local rec = E().MakeIcon(key)
    Fire(key)
    return rec
end

-- Icon settings: the engine's editor for its icon; our own icons' rows are in the window's settings
function R.EditIcon(key)
    local rec = R.IconOf(key)
    if not rec then return false end
    if OwnIcons() then
        local win = ns.Window
        if not (win and win.Open and win.ShowSettings) then return false end
        win:Open()
        win:ShowSettings(true)
        return true
    end
    if type(E().JumpTo) ~= "function" then return false end
    return E().JumpTo(rec) == true
end

-- The tracker tab's own controls: Smart Gear's own icons only (one size and lock for all of them); Arc Auras'
-- icons change in Arc Auras' editor.
function R.OwnIcon(key) return OwnIcons() ~= nil and R.IconOf(key) ~= nil end
function R.IconSize() return ns.Icons and ns.Icons.Size() or 36 end
function R.IconLocked() return ns.Icons ~= nil and ns.Icons.Locked() end

function R.SetIconSize(v)
    if not OwnIcons() then return end
    ns.Icons.SetSize(v)
    Fire()
end

function R.SetIconLocked(v)
    if not OwnIcons() then return end
    ns.Icons.SetLocked(v)
    Fire()
end

function R.RemoveIcon(key)
    local own = OwnIcons()
    if not own then return false end
    return own.Remove(key) == true
end

-- the item the Tracker tab shows for a slot: what it wears now
function R.IconPicture(key)
    return R.Wearing(key)
end

-- every slot that has an on-screen icon, in the window's order
function R.IconSlots()
    local out = {}
    for _, key in ipairs(R.SLOTS) do
        if R.IconOf(key) then out[#out + 1] = key end
    end
    return out
end

-- the engine's mirror, and changes from the game
-- TG.Mirror merges our copy and the engine's, the newer stamp winning per entry both ways: at login (so rules set
-- while Arc Auras was off come in) and at logout (so removing either addon loses nothing).
local function Mirror()
    local tg = E()
    -- the engine on its own host already keeps its rules in our table
    if tg and tg.Mirror and tg.host then tg.Mirror(DB()) end
end
R.Mirror = Mirror

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
if C_EquipmentSet then ev:RegisterEvent("EQUIPMENT_SETS_CHANGED") end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then Mirror() return end
    if event == "PLAYER_REGEN_ENABLED" then
        for key in pairs(iconWait) do R.MakeIcon(key) end
        return
    end
    Fire(nil)
end)
ns.Ready(function()
    Me()
    Mirror()
    -- the engine tells us about every rules change, its panels' edits included
    local tg = E()
    if tg and tg.Listen then tg.Listen(function(key) Fire(key) end) end
    -- our own icons made, removed or made at combat's end repaint their slot's buttons
    local own = ns.Icons
    if own and own.OnChange then own.OnChange(function(key) Fire(key) end) end
end)
