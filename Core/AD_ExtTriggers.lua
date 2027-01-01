-- AD_ExtTriggers: an icon's triggers on another spell's cooldown or on an
-- aura (a condition comes next). Each is a numbered slot of the icon's own
-- fields (Schema.EXT_SLOTS: xt<k>Kind, Spell, Follow, State, Unit, its look,
-- its glow and sound rows); states.xtOrder lists the slots in use, top first.
-- A spell's state comes from the shared spell watches (plain flags, in combat
-- too); Factory.SetState lays each look of the highest slot that holds it over
-- every state's, Core\AD_StateFx.lua draws its glow and plays its sound. An
-- aura's is never read: Drivers\AD_ExtAuraTrig.lua hangs its looks on the
-- aura's game button.
local ADDON, NS = ...

local XT = {}
NS.ExtTriggers = XT

local Store = NS.Store
local Schema = NS.Schema

XT.SLOTS = Schema.EXT_SLOTS or 6
XT.KINDS = { spell = true, aura = true, ["while"] = true }
XT.SPELL_STATES = { "ready", "recharge", "nocharges", "cooldown" }
XT.AURA_STATES = { "active", "missing" }
XT.UNITS = { "player", "target", "focus", "pet" }
XT.UNIT_WORD = { player = "You", target = "Target", focus = "Focus", pet = "Pet" }
-- an aura trigger rides the aura's game button over the icon's own look
-- (Drivers\AD_ExtAuraTrig.lua): the kinds whose look is the cooldown icon's
XT.AURA_KINDS = { spell = true, item = true, trinket = true, totem = true, timer = true }

local function Tr(s)
    local AT = NS.AT
    return (AT and AT.Tr) and AT.Tr(s) or s
end

local function R(rec, k, part) return Store.Resolve(rec, "states", "xt" .. k .. part) end

-- the icon kinds that take them: every kind its state paints (not an aura
-- icon); and the bar kinds with glows (Bars\AD_BarTriggers.lua)
function XT.Takes(rec)
    if not rec or rec._adMulti or rec._adDefaults then return false end
    if rec.type == "bar" then
        local sec = Schema.bar and Schema.bar.states
        return sec ~= nil and sec.kinds[rec.barKind or ""] == true
    end
    if rec.type ~= "icon" then return false end
    local def = Schema.icon.states.fields.xt1Kind
    return def.kinds[rec.kind or ""] == true
end

function XT.Kind(rec, k)
    local v = R(rec, k, "Kind")
    return XT.KINDS[v or ""] and v or nil
end

-- an aura trigger can go on it: its kind, and the game's aura buttons here
function XT.TakesAura(rec)
    if not XT.Takes(rec) then return false end
    if rec.type ~= "bar" and not XT.AURA_KINDS[rec.kind or ""] then return false end
    local DA = NS.DriverAura
    return DA ~= nil and DA.IsAvailable ~= nil and DA.IsAvailable() == true
end

-- an aura trigger's state: Active (d) or Missing
function XT.AuraState(rec, k)
    return R(rec, k, "State") == "missing" and "missing" or "active"
end

-- its unit, You by default
function XT.Unit(rec, k)
    local u = R(rec, k, "Unit")
    return XT.UNIT_WORD[u or ""] and u or "player"
end

-- the aura IDs it watches: the picked one and, on ranked realms, your ranks
function XT.AuraIDs(rec, k)
    local sid = tonumber(R(rec, k, "Spell"))
    if not sid or sid <= 0 then return nil end
    local ids = Store.TrackedAuraIDs and Store.TrackedAuraIDs({ spellID = sid }) or { sid }
    return #ids > 0 and ids or nil
end

function XT.Key(k) return "xt" .. k end
function XT.SlotOf(key)
    local n = type(key) == "string" and tonumber(key:match("^xt(%d+)$"))
    return (n and n >= 1 and n <= XT.SLOTS) and n or nil
end

-- the slots in use, top first: the stored order, then any not in it. Every
-- trigger field is the icon's own (no default, no layout value), so an icon
-- with none set has none: the paint asks that first, with no lookup.
local EMPTY = setmetatable({}, { __newindex = function() end })
function XT.Order(rec)
    if not XT.Takes(rec) then return EMPTY end
    local own = rec.o and rec.o.states
    if not own then return EMPTY end
    local any = false
    for k = 1, XT.SLOTS do
        if XT.KINDS[own["xt" .. k .. "Kind"] or ""] then
            any = true
            break
        end
    end
    if not any then return EMPTY end
    local out, seen = {}, {}
    local s = Store.Resolve(rec, "states", "xtOrder")
    if type(s) == "string" then
        for n in s:gmatch("%d+") do
            local k = tonumber(n)
            if k and k >= 1 and k <= XT.SLOTS and not seen[k] and XT.Kind(rec, k) then
                seen[k] = true
                out[#out + 1] = k
            end
        end
    end
    for k = 1, XT.SLOTS do
        if not seen[k] and XT.Kind(rec, k) then out[#out + 1] = k end
    end
    return out
end

local function WriteOrder(rec, list)
    Store.SetOverride(rec, "states", "xtOrder", #list > 0 and table.concat(list, ",") or nil)
end
XT.WriteOrder = WriteOrder

-- Spell watches: one owner per icon and slot; a change repaints the icon.
local owners = {}   -- [recId] = { [k] = owner }
local function Repaint(id)
    local rec = Store.Get(id)
    if rec and rec.type == "bar" then
        local BT = NS.Bars and NS.Bars.Triggers
        if BT then BT.Changed(id) end
        return
    end
    local F = NS.Factory
    local f = F and F.frames and F.frames[id]
    if f and rec and f._adRecId == id then F.SetState(f, rec, f._adOnCooldown, f._adDesatState) end
end
local function OwnerOf(rec, k)
    local id = rec.id
    if not id then return nil end
    local t = owners[id]
    if not t then
        t = {}
        owners[id] = t
    end
    local o = t[k]
    if not o then
        o = { id = id, k = k }
        local key = "adxt" .. id
        local function paint() Repaint(id) end
        o.fn = function()
            local E = NS.Events
            if E and E.Coalesce then E.Coalesce(key, paint) else paint() end
        end
        t[k] = o
    end
    return o
end
local function Unwatch(id, k)
    local t = owners[id]
    local o = t and t[k]
    if not o then return end
    local D = NS.DriverCooldown
    if D and D.UnwatchSpell then D.UnwatchSpell(o) end
    local C = NS.Conditions
    if C and C.Watch then C.Watch(o, nil) end
    t[k] = nil
    if next(t) == nil then owners[id] = nil end
end

-- a spell's state for the slot: ready, recharging, none left, and whether it
-- has charges; nil while unknown (no spell, not known, not read yet)
local function SpellRead(rec, k)
    local D = NS.DriverCooldown
    local sid = tonumber(R(rec, k, "Spell"))
    if not (D and D.WatchSpell and sid and sid > 0) then return nil end
    local o = OwnerOf(rec, k)
    if not o then return nil end
    local follow = R(rec, k, "Follow") ~= false
    D.WatchSpell(o, sid, follow, o.fn)
    local ready, rech, none = D.SpellState(o)
    if not (ready or rech or none) then return nil end
    return ready, rech, none
end

-- A While trigger's conditions: the keys as a set, and every-one-must-hold.
function XT.Conds(rec, k)
    local set, list = {}, {}
    local s = R(rec, k, "Conds")
    if type(s) == "string" then
        for key in s:gmatch("[^,%s]+") do
            if not set[key] then
                set[key] = true
                list[#list + 1] = key
            end
        end
    end
    return set, list
end

-- Its conditions hold now (plain reads through the conditions module); nil
-- with none this client can answer, so it decides nothing.
local function WhileRead(rec, k)
    local C = NS.Conditions
    if not (C and C.Read) then return nil end
    local _, list = XT.Conds(rec, k)
    local n, hit = 0, 0
    for _, key in ipairs(list) do
        local v = C.Read(key)
        if v ~= nil then
            n = n + 1
            if v then hit = hit + 1 end
        end
    end
    if n == 0 then return nil end
    if R(rec, k, "All") == true then return hit == n end
    return hit > 0
end

-- The slot holds: true / false, nil while not known. A trigger with no
-- answer never holds (it changes nothing).
function XT.Holds(f, rec, k)
    if not (rec and k) or not XT.Takes(rec) then return nil end
    local kind = XT.Kind(rec, k)
    if kind == "spell" then
        local ready, rech, none = SpellRead(rec, k)
        if ready == nil then return nil end
        local st = R(rec, k, "State")
        if st == "ready" then return ready end
        if st == "recharge" then return rech end
        if st == "nocharges" then return none end
        -- On cooldown: any cooldown running, a charge spell's recharge too
        return none or rech
    end
    if kind == "while" then
        -- a turn after the conditions' pass repaints its grey, tint or fill
        local C = NS.Conditions
        local o = OwnerOf(rec, k)
        local now = WhileRead(rec, k)
        if o and C and C.Watch then
            o.last = now
            if not o.wfn then
                o.wfn = function()
                    local r = Store.Get(o.id)
                    if r and XT.Kind(r, o.k) == "while" and WhileRead(r, o.k) ~= o.last then o.fn() end
                end
            end
            C.Watch(o, (XT.Conds(rec, k)), o.wfn)
        end
        return now
    end
    -- an aura is secret in combat: never read, its game button draws its looks
    return nil
end

-- A While trigger's opacity goes through the conditions' fade (Core\AD_Conditions.lua
-- FadeTarget), as Fade when's does: the highest that holds and sets one, or nil.
function XT.WhileAlpha(rec)
    for _, k in ipairs(XT.Order(rec)) do
        if XT.Kind(rec, k) == "while" and R(rec, k, "AlphaOn") == true and WhileRead(rec, k) == true then
            local a = tonumber(R(rec, k, "Alpha")) or 0
            if a < 0 then a = 0 elseif a > 1 then a = 1 end
            return a
        end
    end
    return nil
end

-- every While trigger's keys, so the conditions' pass arms their events
local NOKEYS = {}
function XT.WhileKeys(rec)
    local out
    for _, k in ipairs(XT.Order(rec)) do
        if XT.Kind(rec, k) == "while" then
            out = out or {}
            for key in pairs((XT.Conds(rec, k))) do out[key] = true end
        end
    end
    return out or NOKEYS
end

-- The looks of the slots that hold, each the highest's that sets it:
-- opacity (nil = none), grey out, tint colour.
function XT.Looks(f, rec)
    local order = XT.Order(rec)
    if #order == 0 then return nil end
    local a, g, tc, ak
    for _, k in ipairs(order) do
        if XT.Holds(f, rec, k) == true then
            -- a While trigger's opacity is the conditions' fade
            if a == nil and XT.Kind(rec, k) ~= "while" and R(rec, k, "AlphaOn") == true then
                a, ak = tonumber(R(rec, k, "Alpha")) or 0, k
                if a < 0 then a = 0 elseif a > 1 then a = 1 end
            end
            if g == nil and R(rec, k, "Desaturate") == true then g = true end
            if tc == nil and R(rec, k, "TintEnabled") == true then
                local c = R(rec, k, "TintColor")
                if type(c) == "table" then tc = c end
            end
        end
    end
    return a, g, tc, ak
end

-- a frame back in the pool, or the icon gone: its watches go
function XT.Drop(id)
    local t = id and owners[id]
    if not t then return end
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    for _, k in ipairs(ks) do Unwatch(id, k) end
end
XT._owners = owners

-- Editing

-- a new trigger of a kind on a free slot, on top of the list; its key, or nil
-- when every slot is in use
function XT.Add(rec, kind)
    if not XT.KINDS[kind] then return nil end
    if not (kind == "aura" and XT.TakesAura(rec) or kind ~= "aura" and XT.Takes(rec)) then return nil end
    for k = 1, XT.SLOTS do
        if not XT.Kind(rec, k) then
            XT.ClearFields(rec, k)
            Store.SetOverride(rec, "states", "xt" .. k .. "Kind", kind)
            if kind == "aura" then Store.SetOverride(rec, "states", "xt" .. k .. "State", "active") end
            -- a While trigger fades through the conditions' pass, which reads rec.c
            if kind == "while" then rec.c = rec.c or {} end
            local list = XT.Order(rec)
            local out = { k }
            for _, x in ipairs(list) do
                if x ~= k then out[#out + 1] = x end
            end
            WriteOrder(rec, out)
            return XT.Key(k)
        end
    end
    return nil
end

-- Fade when's home is a While trigger: an item's saved Fade when list and its
-- opacity become one, at the bottom of its list, on load (Conditions.Normalize).
-- Exact: its opacity goes through the same fade (FadeTarget takes the lower of
-- the two), so nothing on screen changes. Fade time and delay stay the item's;
-- Full opacity when and the range rule stay with the old card, and the opacity
-- they fade to stays while either is set.
function XT.FoldFade(rec)
    local c = rec and rec.c
    if not (c and type(c.fadeWhen) == "table" and next(c.fadeWhen) ~= nil) then return false end
    if not XT.Takes(rec) then return false end
    rec.o = rec.o or {}
    local own = rec.o.states or {}
    local free
    for k = 1, XT.SLOTS do
        if not XT.KINDS[own["xt" .. k .. "Kind"] or ""] then
            free = k
            break
        end
    end
    if not free then return false end
    local keys = {}
    for key, on in pairs(c.fadeWhen) do
        if on == true and type(key) == "string" then keys[#keys + 1] = key end
    end
    table.sort(keys)
    if #keys == 0 then return false end
    rec.o.states = own
    local pre = "xt" .. free
    own[pre .. "Kind"] = "while"
    own[pre .. "Conds"] = table.concat(keys, ",")
    if c.fadeWhenAll == true then own[pre .. "All"] = true end
    own[pre .. "AlphaOn"] = true
    local a = tonumber(c.fadeAlpha) or 0
    if a ~= 0 then own[pre .. "Alpha"] = a end
    -- at the bottom: the stored order, then this one
    local list = {}
    for n in tostring(own.xtOrder or ""):gmatch("%d+") do
        local k = tonumber(n)
        if k and k ~= free then list[#list + 1] = k end
    end
    for k = 1, XT.SLOTS do
        local seen = false
        for _, x in ipairs(list) do if x == k then seen = true end end
        if not seen and k ~= free and XT.KINDS[own["xt" .. k .. "Kind"] or ""] then list[#list + 1] = k end
    end
    list[#list + 1] = free
    own.xtOrder = table.concat(list, ",")
    c.fadeWhen, c.fadeWhenAll = nil, nil
    local keep = (type(c.showWhen) == "table" and next(c.showWhen) ~= nil) or c.rangeMode ~= nil
    if not keep then c.fadeAlpha = nil end
    return true
end

-- every field of the slot back to nothing
function XT.ClearFields(rec, k)
    local pre = "xt" .. k
    local sch = (rec.type == "bar") and Schema.bar or Schema.icon
    for _, sec in ipairs({ "states", "alerts" }) do
        for name in pairs(sch[sec] and sch[sec].fields or {}) do
            if name:sub(1, #pre) == pre and name:sub(#pre + 1, #pre + 1):match("%u") then
                if rec.o and rec.o[sec] and rec.o[sec][name] ~= nil then Store.SetOverride(rec, sec, name, nil) end
            end
        end
    end
    if rec.barKind == "cast" then Store.DropBarFx(rec, XT.Key(k)) end
end

-- the trigger removed: its slot free, out of the list
function XT.Remove(rec, k)
    if not (rec and k) then return end
    local list = XT.Order(rec)
    XT.ClearFields(rec, k)
    if rec.id then Unwatch(rec.id, k) end
    local out = {}
    for _, x in ipairs(list) do
        if x ~= k then out[#out + 1] = x end
    end
    WriteOrder(rec, out)
end

-- one step up or down among the triggers; false where it cannot go
function XT.CanMove(rec, k, dir)
    local list = XT.Order(rec)
    for i, x in ipairs(list) do
        if x == k then return list[i + ((dir == "up") and -1 or 1)] ~= nil end
    end
    return false
end
function XT.Move(rec, k, dir)
    local list = XT.Order(rec)
    for i, x in ipairs(list) do
        if x == k then
            local j = i + ((dir == "up") and -1 or 1)
            if not list[j] then return false end
            list[i], list[j] = list[j], list[i]
            WriteOrder(rec, list)
            return true
        end
    end
    return false
end

-- Words

function XT.SpellName(sid)
    sid = tonumber(sid)
    if not sid or sid <= 0 then return nil end
    local CS = C_Spell
    local n = CS and CS.GetSpellName and CS.GetSpellName(sid) -- raw-id: the picked ID's own name in the panel; the watch resolves the rank
    if issecretvalue and issecretvalue(n) then n = nil end
    if type(n) == "string" and n ~= "" then return n end
    return Tr("Spell") .. " " .. sid
end

-- whether the slot's spell has charges (the charge states apply only then)
function XT.Charged(rec, k)
    local D = NS.DriverCooldown
    local sid = tonumber(R(rec, k, "Spell"))
    if not (D and D.SpellCharges and sid and sid > 0) then return false end
    return D.SpellCharges(sid, R(rec, k, "Follow") ~= false) == true
end

XT.STATE_CHIP = { ready = "Ready", recharge = "Recharging", nocharges = "No charges left", cooldown = "On cooldown",
    active = "Active", missing = "Missing" }
-- whole lines per state, so each language orders its own words
XT.NAME_FMT = { ready = "%s ready", recharge = "%s recharging", nocharges = "%s out of charges",
    cooldown = "%s on cooldown" }
XT.WHEN_FMT = { ready = "While %s is ready", recharge = "While %s is recharging",
    nocharges = "While %s is out of charges", cooldown = "While %s is on cooldown" }

XT.AURA_NAME_FMT = { active = "%s active", missing = "%s missing" }
XT.AURA_WHEN_FMT = {
    active = { player = "While %s is up on you", target = "While %s is up on your target",
        focus = "While %s is up on your focus", pet = "While %s is up on your pet" },
    missing = { player = "While %s is missing on you", target = "While %s is missing on your target",
        focus = "While %s is missing on your focus", pet = "While %s is missing on your pet" },
}

-- its name in the list: "Astral Shift ready", "Hot Hand active"; none yet:
-- "A spell's cooldown", "An aura"
function XT.Label(rec, k)
    local kind = XT.Kind(rec, k)
    if kind == "spell" then
        local n = XT.SpellName(R(rec, k, "Spell"))
        if not n then return Tr("A spell's cooldown") end
        return Tr(XT.NAME_FMT[R(rec, k, "State")] or XT.NAME_FMT.ready):format(n)
    end
    if kind == "aura" then
        local n = XT.SpellName(R(rec, k, "Spell"))
        if not n then return Tr("An aura") end
        return Tr(XT.AURA_NAME_FMT[XT.AuraState(rec, k)]):format(n)
    end
    if kind == "while" then
        local words = XT.CondWords(rec, k)
        if #words == 0 then return Tr("A condition") end
        return table.concat(words, R(rec, k, "All") == true and Tr(" and ") or Tr(" or "))
    end
    return Tr("Trigger")
end

-- a While trigger's conditions in their words, in its order
function XT.CondWords(rec, k)
    local C = NS.Conditions
    local out = {}
    local _, list = XT.Conds(rec, k)
    for _, key in ipairs(list) do
        local d = C and C.ByKey and C.ByKey(key)
        out[#out + 1] = Tr((d and d.text) or key)
    end
    return out
end

-- its when: "While Astral Shift is ready", "While Hot Hand is up on you"
function XT.When(rec, k)
    local kind = XT.Kind(rec, k)
    if kind == "spell" then
        local n = XT.SpellName(R(rec, k, "Spell"))
        if not n then return Tr("Pick a spell") end
        return Tr(XT.WHEN_FMT[R(rec, k, "State")] or XT.WHEN_FMT.ready):format(n)
    end
    if kind == "aura" then
        local n = XT.SpellName(R(rec, k, "Spell"))
        if not n then return Tr("Pick an aura") end
        return Tr(XT.AURA_WHEN_FMT[XT.AuraState(rec, k)][XT.Unit(rec, k)]):format(n)
    end
    if kind == "while" then
        local words = XT.CondWords(rec, k)
        if #words == 0 then return Tr("Pick a condition") end
        if #words == 1 then return Tr("While %s"):format(words[1]) end
        return Tr(R(rec, k, "All") == true and "While all of these hold" or "While any of these holds")
    end
    return ""
end

-- The Effects tab's states for the slots in use, top first: one per slot,
-- its look, glow and sound fields (UI\AD_EditorTabs.lua ET.StatesFor). An
-- aura's has no sound (its own icon plays the aura's), and while missing no
-- opacity (the game's button shows only while the aura is up).
local SLOT_STATES, AURA_ACTIVE, AURA_MISSING, WHILE_STATES = {}, {}, {}, {}
for k = 1, XT.SLOTS do
    local pre = "xt" .. k
    local function State(alpha, sound, glow)
        return {
            key = pre, ext = k, label = "Trigger",
            labelFn = function(r) return XT.Label(r, k) end,
            whenFn = function(r) return XT.When(r, k) end,
            alpha = alpha and { "states", pre .. "Alpha", on = pre .. "AlphaOn" } or nil,
            grey = { "states", pre .. "Desaturate" },
            tint = { "states", pre .. "TintColor", on = pre .. "TintEnabled" },
            onTip = "On: this opacity while it holds. Off: the icon keeps its own.",
            fx = { glow = (glow ~= false) and { "states." .. pre .. "Glow" } or nil,
                sound = sound and { "alerts." .. pre .. "SoundEnabled" } or nil },
        }
    end
    SLOT_STATES[k] = State(true, true)
    AURA_ACTIVE[k] = State(true, false)
    AURA_MISSING[k] = State(false, false)
    -- a While trigger: opacity, grey and tint (a sound for a condition is a Sound item's)
    WHILE_STATES[k] = State(true, false, false)
end
XT.SLOT_STATES, XT.AURA_ACTIVE, XT.AURA_MISSING, XT.WHILE_STATES = SLOT_STATES, AURA_ACTIVE, AURA_MISSING, WHILE_STATES

function XT.StateOf(rec, k)
    if XT.Kind(rec, k) == "while" then return WHILE_STATES[k] end
    if XT.Kind(rec, k) == "aura" then
        return XT.AuraState(rec, k) == "missing" and AURA_MISSING[k] or AURA_ACTIVE[k]
    end
    return SLOT_STATES[k]
end

function XT.States(rec)
    local out = {}
    for _, k in ipairs(XT.Order(rec)) do out[#out + 1] = XT.StateOf(rec, k) end
    return out
end
