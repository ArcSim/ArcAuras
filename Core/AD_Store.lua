-- Account-wide record store for layouts, groups, icons and bars. A value
-- resolves rec.o -> its layout's inh -> newDefaults[familyKey] -> the schema
-- default (no global tier); a record shows everywhere unless rec.c narrows it.
--
-- ArcAurasDB = {
--   nextId      = counter, only ever incremented; ids are never reused
--   records     = { [id] = rec }
--   newDefaults = { [familyKey] = { [section] = { [field] = value } } }
--   settings    = addon-wide settings
--   ui          = panel state (expanded nodes, selection)
-- }
-- rec = { id, type = "layout"|"group"|"icon"|"bar"|"reminder", name, v = schema version,
--   layout: pos={x,y}, members={childId,...},
--           inh = { [family] = { [section] = { [field] = value } } }
--           (the layout tier: looks its icons, groups and bars follow)
--   group:  layoutId, groupKind="cooldown"|"aura"|"reminder", pos={x,y},
--           members={iconId,...} (a reminder group's are reminder ids and
--           its aura reminders' icon ids); stacks = { { ids = {iconId,...}
--           top first, at = the member holding the cell, name }, ... }
--           or nil (Store.CleanStacks)
--   icon:   kind, driver={...}, and groupId + gpos={row,col} in a group,
--           or layoutId + pos={x,y} when free; ownLooks = { { state, when,
--           alpha, grey, tint, tintColor, glow }, ... } (Core\AD_OwnLooks.lua)
--   reminder: groupId (a reminder group), kind="spell"|"item"|"enchant",
--           driver={spellID|itemID|hand}, triggers={...} (Store.CleanTriggers)
--   bar:    layoutId, barKind, barMode, driver={...}, pos={x,y}; a wheel
--           also wheelKey, its key, which no string or copy carries
--   o = { [section] = { [field] = value } }  sparse overrides
--   c = { never = true|nil (Never load), specs, classes, chars, talents, factions = set|nil, talentMode,
--         plus the conditions module's loadWhen/loadNever/showWhen/fadeWhen =
--         set|nil, loadWhenAll/showWhenAll, fadeAlpha/fadeTime/fadeDelay } }

local ADDON, NS = ...
local Schema = NS.Schema
local Events = NS.Events

local Store = {}
NS.Store = Store

local DB   -- ArcAurasDB, valid after Store.Init

-- The character identity behind "Only this character". Retail: "Name-Realm"
-- (the home realm is stable). Forever: the bare name. Names are unique there,
-- UnitName("player") returns the whole "First Last", and GetRealmName() shifts
-- with the server/shard hierarchy as you zone or join and leave groups, so a
-- realm-keyed lock would hide its record at random. Cached once a real name
-- reads back.
local charKey
local function CharKey()
    if charKey then return charKey end
    local name = UnitName("player")
    -- Secret check first: a secret must not reach the comparisons below.
    if issecretvalue and issecretvalue(name) then return "?" end
    if name == nil or name == "" or name == UNKNOWNOBJECT then return "?" end
    if NS.IsForever == true then
        charKey = name
    else
        local realm = GetRealmName()
        if not realm or realm == "" then return name .. "-?" end
        charKey = name .. "-" .. realm
    end
    return charKey
end
Store.CharKey = CharKey

-- Forever locks are keyed by the bare name (above). Folds "Name-Realm" keys
-- (older saves, retail imports) down to the name. Names
-- never contain "-", so the first hyphen is always the name/realm seam.
local function FoldCharKeys(chars)
    local stale
    for k in pairs(chars) do
        if type(k) == "string" and k:find("-", 1, true) then
            stale = stale or {}
            stale[#stale + 1] = k
        end
    end
    if not stale then return end
    for _, k in ipairs(stale) do
        chars[k] = nil
        chars[k:match("^([^-]*)")] = true
    end
end

local function ClassTag()
    local _, tag = UnitClass("player")
    return tag
end
Store.ClassTag = ClassTag

-- Spec reads go through C_SpecializationInfo: the bare globals are deprecated
-- aliases that exist only while a CVar keeps them. A starter spec (below
-- level 10) sits past the class's spec count and no matrix box shows it, so it
-- reads as no spec at all.
local function SpecIndex()
    local SI = C_SpecializationInfo
    local idx = SI and SI.GetSpecialization and SI.GetSpecialization()
    if type(idx) ~= "number" then return nil end
    local n = GetNumSpecializations and GetNumSpecializations()
    if type(n) == "number" and idx > n then return nil end
    return idx
end

function Store.CurSpecID()
    local idx = SpecIndex()
    if not idx then return nil end
    local id = C_SpecializationInfo.GetSpecializationInfo(idx)
    return type(id) == "number" and id > 0 and id or nil
end

-- "TANK", "HEALER" or "DAMAGER" for the current spec; nil while unknown.
function Store.CurSpecRole()
    local idx = SpecIndex()
    if not idx then return nil end
    local _, _, _, _, role = C_SpecializationInfo.GetSpecializationInfo(idx)
    return type(role) == "string" and role or nil
end

-- The active hero talent tree's subTreeID, or nil before one is chosen.
function Store.CurHeroID()
    local CT = C_ClassTalents
    local id = CT and CT.GetActiveHeroTalentSpec and CT.GetActiveHeroTalentSpec()
    return type(id) == "number" and id or nil
end

-- WoW Forever is spec-less: load conditions there are class checkboxes
-- writing c.classes, and a retail record's spec, role and hero keys are
-- ignored, since a gate that can never pass would hide the record for good.
-- The flavor flag alone decides: Forever ships the spec API too, and it
-- answers nothing useful there.
local function Specless()
    return NS.IsForever == true
end
Store.Specless = Specless

-- Init and normalize

function Store.Init()
    ArcAurasDB = ArcAurasDB or {}
    DB = ArcAurasDB
    -- An Arc UI Forever setup moves in whole, before the defaults below fill gaps.
    local moved = NS.Migrate and NS.Migrate.FromArcUI(DB)
    DB.nextId = DB.nextId or 0
    DB.records = DB.records or {}
    DB.newDefaults = DB.newDefaults or {}
    DB.ui = DB.ui or { expanded = {} }
    DB.ui.expanded = DB.ui.expanded or {}
    DB.settings = DB.settings or {}
    DB.gear = DB.gear or {}
    if DB.settings.showTooltips == nil then DB.settings.showTooltips = true end
    if DB.settings.clickThrough == nil then DB.settings.clickThrough = true end
    -- the sidebar's eye and lock sit in fixed columns now: the old hover switch goes
    DB.settings.railAllButtons = nil
    -- Eyes saved by older versions can draw a loaded group's unloaded members
    -- while editing, and nothing tells them from a player's own clicks: every
    -- eye starts over once per account, then follows the Settings switch.
    if not DB.eyesReset then
        DB.settings.unloadedShow = nil
        DB.eyesReset = true
    end
    -- An import stored the game's own font as each text's own empty value, so
    -- the Defaults page's and the layout's font never reached those texts:
    -- once per saved table, an imported item's empty font follows again.
    if not DB.importFontsFreed then
        Store.FreeImportedFonts()
        DB.importFontsFreed = true
    end
    -- a bar keeps the look it had before its settings started to draw: once per
    -- saved table for each step, and on a setup that just moved in
    for _, step in ipairs(Store.LOOK_STEPS) do
        if moved or not DB[step.key] then
            Store.KeepLooks(step)
            DB[step.key] = true
        end
    end
    -- Moving a Bar Group to another layout used to leave its bars behind, and
    -- the cleanup below then drops them from its list: once per saved table,
    -- bars still listed follow their group.
    if not DB.barsFollowed then
        for _, g in pairs(DB.records) do
            if type(g) == "table" and g.type == "group" and Store.IsBarGroup(g) then Store.BringBars(g) end
        end
        DB.barsFollowed = true
    end
    Store.AdoptSmartGear()
    Store.Normalize()
end

-- Smart Gear is one switch for its groups, icons and swapping, off for a new player. A player who already has a Smart
-- Gear Group or Smart Gear Icon finds it on (off if they had switched the old group module off); the old switch goes.
function Store.AdoptSmartGear()
    local old = DB.settings.trinketGroup
    DB.settings.trinketGroup = nil
    local sg = type(DB.smartGear) == "table" and DB.smartGear or nil
    if sg and sg.on ~= nil then return end
    for _, r in pairs(DB.records) do
        if type(r) == "table" and ((r.type == "group" and r.groupKind == "trinket") or (r.type == "icon" and type(r.smart) == "table")) then
            DB.smartGear = sg or {}
            DB.smartGear.on = old ~= false
            return
        end
    end
end

-- Settings that drew nothing until a version learned to: a bar made before it
-- that reads one on gets what it drew until then as its own value. run(rec,
-- read, own): read(section, field) is what the bar reads, own(section, field,
-- value) writes. In this order, once per saved table (the key) and on every
-- string made before: by a version older than `v`, or with a `looks` (the
-- payload's Store.LOOKS) under the step's. A new step takes the next `looks`.
Store.LOOKS = 1
Store.LOOK_STEPS = {
    -- an aura's stack bar had no Time left colours
    { key = "stackTimeKept", v = "3.3.6", run = function(r, read, own)
        if r.barKind == "aura" and r.barMode == "stack" and read("thresholds", "threshEnabled") == true then
            own("thresholds", "threshEnabled", false)
        end
    end },
    -- a stack bar was straight whatever its Shape said
    { key = "stackShapeKept", v = "3.5.8", run = function(r, read, own)
        if r.barMode == "stack" and Schema.CanRing(r.barKind) and read("fill", "shape") == "ring" then
            own("fill", "shape", "bar")
        end
    end },
    -- so was a charge or resource bar
    { key = "pointShapeKept", looks = 1, run = function(r, read, own)
        if (r.barKind == "resource" or (r.barKind == "cooldown" and r.barMode == "stack"))
            and read("fill", "shape") == "ring" then
            own("fill", "shape", "bar")
        end
    end },
    -- a totem bar too; a time ring had no tick marks, an aura's no Time left colours
    { key = "ringLookKept", v = "3.5.8", run = function(r, read, own)
        if r.barMode == "stack" or not Schema.CanRing(r.barKind) or read("fill", "shape") ~= "ring" then return end
        if r.barKind == "totembar" then
            own("fill", "shape", "bar")
            return
        end
        if read("ticks", "ticksShow") == true then own("ticks", "ticksShow", false) end
        if r.barKind == "aura" and read("thresholds", "threshEnabled") == true then own("thresholds", "threshEnabled", false) end
    end },
    -- a castbar had no Time left colours and centred its tick marks
    { key = "castLookKept", looks = 1, run = function(r, read, own)
        if r.barKind ~= "cast" then return end
        if read("thresholds", "threshEnabled") == true then own("thresholds", "threshEnabled", false) end
        if (read("ticks", "tickThicknessAnchor") or "center") ~= "center" then own("ticks", "tickThicknessAnchor", "center") end
    end },
}

-- One step on one bar. Returns how many settings that took.
local function LookStep(step, r, read)
    local n = 0
    step.run(r, read, function(sec, field, v)
        r.o = type(r.o) == "table" and r.o or {}
        r.o[sec] = type(r.o[sec]) == "table" and r.o[sec] or {}
        r.o[sec][field] = v
        n = n + 1
    end)
    return n
end

-- What a bar outside the account reads: its own value, then its layout's
-- (find(id) gives the layout), then base's (the saved defaults). Nothing here
-- has passed Normalize, so every table is looked at first.
local function RawReader(r, find, base)
    local function At(t, sec, field)
        t = type(t) == "table" and t[sec]
        if type(t) == "table" then return t[field] end
    end
    return function(sec, field)
        local v = At(r.o, sec, field)
        if v ~= nil then return v end
        local lay = r.layoutId ~= nil and find(r.layoutId)
        local inh = type(lay) == "table" and lay.inh
        v = At(type(inh) == "table" and inh.bar, sec, field)
        if v ~= nil then return v end
        return At(base, sec, field)
    end
end

-- A step over the account's bars, and over the ones an update's undo would
-- bring back (a step with a version came out before, its undos may be newer).
-- Returns how many settings that took.
function Store.KeepLooks(step)
    local n = 0
    for _, r in pairs(DB.records) do
        if r.type == "bar" then
            n = n + LookStep(step, r, function(sec, field) return Store.Resolve(r, sec, field) end)
        end
    end
    for _, u in pairs(not step.v and type(DB.undo) == "table" and DB.undo or {}) do
        local recs = type(u) == "table" and type(u.recs) == "table" and u.recs or {}
        local function find(id) return recs[id] or DB.records[id] end
        for _, r in pairs(recs) do
            if type(r) == "table" and r.type == "bar" then
                n = n + LookStep(step, r, RawReader(r, find, DB.newDefaults["bar:" .. tostring(r.barKind)]))
            end
        end
    end
    return n
end

-- A string's bars read as they drew where it was made, so an import, an update
-- and a preview of it all show that.
function Store.KeepStringLooks(payload)
    local has = tonumber(payload.looks) or 0
    local byId = {}
    for _, r in ipairs(payload.records) do
        if type(r) == "table" and r.id ~= nil then byId[r.id] = r end
    end
    for _, step in ipairs(Store.LOOK_STEPS) do
        local old
        if step.v then
            old = has == 0 and Store.VersionBefore(payload.made, step.v)
        else
            old = has < step.looks
        end
        for _, r in ipairs(old and payload.records or {}) do
            if type(r) == "table" and r.type == "bar" then
                LookStep(step, r, RawReader(r, function(id) return byId[id] end))
            end
        end
    end
end

-- A bar's effect triggers in its Effects order, top first (higher wins):
-- names as the bar's saved fill.fxOrder places them, the rest after in
-- BAR_FX_DEFAULT's order, then as given. Today's winner sits on top.
Store.BAR_FX_DEFAULT = { "Time left", "Stacks" }
function Store.BarFxSeq(rec, names)
    if rec and rec.barKind == "cast" then return Store.CastFxSeq(rec, names) end
    local have, seq, placed = {}, {}, {}
    for _, n in ipairs(names) do have[n] = true end
    local s = rec and Store.Resolve(rec, "fill", "fxOrder")
    if type(s) == "string" then
        for k in s:gmatch("[^,]+") do
            if have[k] and not placed[k] then
                seq[#seq + 1] = k
                placed[k] = true
            end
        end
    end
    for _, k in ipairs(Store.BAR_FX_DEFAULT) do
        if have[k] and not placed[k] then
            seq[#seq + 1] = k
            placed[k] = true
        end
    end
    for _, k in ipairs(names) do
        if not placed[k] then
            seq[#seq + 1] = k
            placed[k] = true
        end
    end
    return seq
end
-- true when trigger a sits above trigger b on the bar (its look wins)
function Store.BarFxFirst(rec, a, b)
    return Store.BarFxSeq(rec, { a, b })[1] == a
end

-- A cast bar's triggers that color its fill, top first. names = the ones the
-- caller has, spell and aura triggers ("xt<k>") in their own order (xtOrder),
-- which holds whatever fxOrder says. One the saved order lacks starts in its
-- place: can't be interrupted on top, a trigger beside its neighbours or right
-- under that, then your interrupt's cooldown, an important cast, the stages,
-- the time left, and the channel last.
Store.CAST_FX = { lock = "Can't be interrupted", kick = "Your interrupt is on cooldown", important = "Important cast",
    stages = "Empowered stages", time = "Time left", channel = "Channeling" }
function Store.CastFxSeq(rec, names)
    local F = Store.CAST_FX
    local have, seq, placed, xts = {}, {}, {}, {}
    for _, n in ipairs(names) do
        have[n] = true
        if n:find("^xt%d+$") then xts[#xts + 1] = n end
    end
    local s = Store.Resolve(rec, "fill", "fxOrder")
    if type(s) == "string" then
        for k in s:gmatch("[^,]+") do
            if have[k] and not placed[k] then
                seq[#seq + 1] = k
                placed[k] = true
            end
        end
    end
    local function At(n)
        for i, k in ipairs(seq) do if k == n then return i end end
        return nil
    end
    local function Put(n, i)
        table.insert(seq, i, n)
        placed[n] = true
    end
    -- each right over the first one below it that is there
    local under = { F.channel, F.time, F.stages, F.important, F.kick }
    for i, n in ipairs(under) do
        if have[n] and not placed[n] then
            local at
            for j = i - 1, 1, -1 do at = at or At(under[j]) end
            Put(n, at or #seq + 1)
        end
    end
    if have[F.lock] and not placed[F.lock] then Put(F.lock, 1) end
    for i = #xts, 1, -1 do
        if not placed[xts[i]] then
            local at = xts[i + 1] and At(xts[i + 1])
            for j = i - 1, 1, -1 do
                if at then break end
                if placed[xts[j]] then at = At(xts[j]) + 1 end
            end
            Put(xts[i], at or (seq[1] == F.lock and 2 or 1))
        end
    end
    local n = 0
    for i, k in ipairs(seq) do
        if k:find("^xt%d+$") then
            n = n + 1
            seq[i] = xts[n]
        end
    end
    return seq
end
-- A trigger gone from the bar: its place in the order goes with it, so it
-- starts in its first place when it comes back.
function Store.DropBarFx(rec, name)
    local s = rec and Store.Resolve(rec, "fill", "fxOrder")
    if type(s) ~= "string" or s == "" then return end
    local out = {}
    for k in s:gmatch("[^,]+") do if k ~= name then out[#out + 1] = k end end
    local t = table.concat(out, ",")
    if t ~= s then Store.SetOverride(rec, "fill", "fxOrder", t ~= "" and t or nil) end
end

-- Drops every empty font an imported item holds as its own (the game's font
-- is also what an unset font reads, so nothing changes until a default or a
-- layout sets one). Returns how many it dropped.
function Store.FreeImportedFonts()
    local n = 0
    for _, r in pairs(DB.records or {}) do
        local fam = r.imported ~= nil and type(r.o) == "table" and Schema[Store.FamilyOf(r)]
        if fam then
            for section, vals in pairs(r.o) do
                local sec = fam[section]
                if type(vals) == "table" and sec and sec.fields then
                    for field, v in pairs(vals) do
                        local def = sec.fields[field]
                        if v == "" and def and def.font then
                            vals[field] = nil
                            n = n + 1
                        end
                    end
                    if next(vals) == nil then r.o[section] = nil end
                end
            end
        end
    end
    return n
end

-- Called at PLAYER_LOGIN. If the client (re)assigns the SavedVariables global
-- after our ADDON_LOADED init (a late apply), every read and write would go to
-- an orphaned table while the real data sits in the global: re-point and
-- normalize again.
function Store.AdoptLiveSV()
    local adopted = false
    if ArcAurasDB ~= DB then
        Store.Init()
        adopted = true
    end
    -- names this client cannot draw, once per saved table (Store.LocalizeAll):
    -- at login the game's spell names read
    if DB and Store.localizedDB ~= DB then
        Store.localizedDB = DB
        Store.LocalizeAll()
    end
    return adopted
end

function Store.GetSetting(k)
    return DB and DB.settings and DB.settings[k]
end

function Store.SetSetting(k, v)
    if not (DB and DB.settings) then return end
    DB.settings[k] = v
    Store.Dirty("style")
end

-- Whether an element that fails Store.IsLoaded shows while editing (its eye
-- button). settings.unloadedShow[id] is the element's own choice; one whose eye
-- was never clicked follows settings.showUnloaded ("Show unloaded items while
-- editing"). Ids are never reused, so a deleted record's entry is inert.
function Store.UnloadedShown(rec)
    if not (rec and DB and DB.settings) then return false end
    local own = DB.settings.unloadedShow and DB.settings.unloadedShow[rec.id]
    if own ~= nil then return own == true end
    return DB.settings.showUnloaded == true
end

-- Whether an unloaded element is drawn while editing: its eye, but only while
-- the sidebar's View lists it. "This character" lists only what loads here; a
-- one-class view folds the other classes' items into a count, where their eyes
-- cannot be reached. The screen draws what the menu lists.
function Store.UnloadedDrawn(rec)
    local RV = NS.Options and NS.Options.RailView
    local view = RV and RV() or Store.GetSetting("railView")
    if view == "char" then return false end
    local only = type(view) == "string" and view:match("^only:(.+)$")
    if only then
        local cls, limited = Store.ClassesOf(rec)
        if limited then
            local listed = false
            for _, tag in ipairs(cls) do
                if tag == only then listed = true break end
            end
            if not listed then return false end
        end
    end
    return Store.UnloadedShown(rec)
end

function Store.SetUnloadedShown(rec, on)
    if not (rec and DB and DB.settings) then return end
    DB.settings.unloadedShow = DB.settings.unloadedShow or {}
    DB.settings.unloadedShow[rec.id] = on and true or false
    Store.Dirty("style", rec.id)
end

-- the Settings switch is the show-all / hide-all: flipping it sends every
-- element's eye back to following it
function Store.ResetUnloadedShown()
    if not (DB and DB.settings) then return end
    DB.settings.unloadedShow = nil
    Store.Dirty("style")
end

-- A loaded element hidden on screen while the panel is open, so what sits
-- under it can be edited (its eye). Never saved: closing the panel clears it.
local editHidden = {}

function Store.EditHidden(rec)
    return rec ~= nil and editHidden[rec.id] == true
end

function Store.SetEditHidden(rec, on)
    if not rec then return end
    editHidden[rec.id] = on and true or nil
    Store.Dirty("style", rec.id)
end

-- A layout's or group's eye reaches everything under it: each item below gets
-- the same answer, drawn or not while the window is open (an unloaded one
-- through its own eye, a loaded one through edit-hidden). A shared layout
-- whose items each carry their own class checks then shows whole. One item
-- can still be flipped on its own afterwards. A loaded parent's eye only hides
-- or shows what loads here: turning it back on must not draw items the menu
-- marks as not loaded on this character.
function Store.SetEyeTree(rec, on)
    if not (rec and DB and DB.settings) then return end
    local list = (rec.type == "layout") and Store.LayoutDescendants(rec)
        or (rec.type == "group") and Store.GroupMembers(rec) or {}
    if #list == 0 then return end
    local reachUnloaded = not Store.IsLoaded(rec)
    for _, d in ipairs(list) do
        if Store.IsLoaded(d) then
            editHidden[d.id] = (not on) and true or nil
        elseif reachUnloaded then
            DB.settings.unloadedShow = DB.settings.unloadedShow or {}
            DB.settings.unloadedShow[d.id] = on and true or false
        end
    end
    Store.Dirty("style")
end

function Store.ClearEditHidden()
    if next(editHidden) == nil then return end
    wipe(editHidden)
    Store.Dirty("style")
end

-- A layout's or group's lock (beside its eye): a layout's holds the spots of
-- everything in it on screen while the window is open; a group's holds the
-- group itself. Icons in a group still move under either. The panel still edits both. Saved for the account,
-- never part of a share string.
function Store.LockedSelf(rec)
    local L = DB and DB.settings and DB.settings.locked
    return rec ~= nil and L ~= nil and L[rec.id] == true
end

-- the record's layout carries a lock
function Store.LayoutLocked(rec)
    if not rec then return false end
    local g = rec.groupId and Store.Get(rec.groupId)
    local lid = (g and g.layoutId) or rec.layoutId
    return lid ~= nil and Store.LockedSelf(Store.Get(lid))
end

-- the record or its layout carries a lock. A lock holds spots, so what sits in
-- a group moves inside it whatever its group or layout holds.
function Store.Locked(rec)
    if not rec then return false end
    if Store.LockedSelf(rec) then return true end
    return rec.groupId == nil and Store.LayoutLocked(rec)
end

function Store.SetLocked(rec, on)
    if not (rec and DB and DB.settings) then return end
    local L = DB.settings.locked or {}
    L[rec.id] = on and true or nil
    DB.settings.locked = next(L) and L or nil
    Store.Dirty("style", rec.id)
end

-- Folds dynamicCooldowns into dynamicCollapse on a group arrangement table (a
-- record's overrides or a saved default bucket): true ("show only icons on
-- cooldown") becomes "ready". An explicit dynamicCollapse wins.
local function FoldDynamicCooldowns(a)
    if a.dynamicCooldowns == nil then return end
    if a.dynamicCooldowns == true and a.dynamicCollapse == nil then
        a.dynamicCollapse = "ready"
    end
    a.dynamicCooldowns = nil
end

-- Folds the "hide when" keys (group and layout Visibility, bar Behavior's
-- combat hides) into the conditions module's c.fadeWhen. The hides were
-- alpha-only, so a fade to the hidden opacity (fade time 0 by default) looks
-- the same; "all must match" has no fade twin, so it reads as any-match. Kept
-- here, not in that module, so it runs even when the module has not loaded.
local HIDE_WHEN_KEYS = {
    hideInCombat = "inCombat", hideOutOfCombat = "outOfCombat",
    hideMounted = "mounted", hideInVehicle = "vehicle", hideDead = "dead",
    hideResting = "resting", hideSolo = "solo", hideInGroup = "party",
    hideInRaid = "raid", hideInInstance = "instance",
    hideInEncounter = "encounter", hideInPetBattle = "petBattle",
    hidePvP = "pvp", hideNoTarget = "noTarget", hideHasTarget = "hasTarget",
    hideCasting = "casting", hideNotCasting = "notCasting",
    hideStealthed = "stealthed", hideFlying = "flying",
    hideSwimming = "swimming", hideAlways = "always",
    hideInCasterForm = "formCaster", hideInCatForm = "formCat",
    hideInBearForm = "formBear", hideInMoonkinForm = "formMoonkin",
    hideInTravelForm = "formTravel", hideInTreeForm = "formTree",
    hideInBattleStance = "stanceBattle", hideInDefensiveStance = "stanceDefensive",
    hideInBerserkerStance = "stanceBerserker", hideInNoStance = "stanceNone",
    hideInShadowform = "shadowform", hideInNoShadowform = "noShadowform",
}

local function FoldHideWhen(rec)
    local o, c = rec.o, rec.c
    local src
    if rec.type == "group" or rec.type == "layout" then
        src = o.visibility
    elseif rec.type == "bar" then
        src = o.behavior
    end
    if type(src) ~= "table" then return end
    local any = false
    for old, new in pairs(HIDE_WHEN_KEYS) do
        if src[old] == true then
            c.fadeWhen = c.fadeWhen or {}
            c.fadeWhen[new] = true
            any = true
        end
    end
    if any and c.fadeAlpha == nil and tonumber(src.hiddenAlpha) then
        c.fadeAlpha = tonumber(src.hiddenAlpha)
    end
    if rec.type == "bar" then
        -- Only the combat hides retire. Hidden opacity stays (the fade got a
        -- copy) because the bar's state hides still use it.
        src.hideInCombat, src.hideOutOfCombat = nil, nil
        if next(src) == nil then o.behavior = nil end
    else
        o.visibility = nil
    end
end

-- "Never while: Always" is Never load said another way; as Never load it shows
-- in the box, the sidebar and the sentence, and frees what it held.
local function FoldNeverAlways(rec)
    local c = rec.c
    local ln = type(c) == "table" and c.loadNever
    if type(ln) ~= "table" or ln.always ~= true then return end
    c.never = true
    ln.always = nil
    if next(ln) == nil then c.loadNever = nil end
end
Store._foldNeverAlways = FoldNeverAlways   -- used by the offline tests

-- Folds the Segments block of a resource or aura bar below rec.v 2: a counted
-- bar (aura stacks, combo points) that showed dividers gets tick marks in
-- "Every point" mode, and an aura bar with segmentsShow false gets
-- stackcolors.scPosition = false. Ticks come on once: a later "off" stores
-- nothing, and the stamp keeps this from re-arming them.
local function FoldBarMarks(rec)
    if rec.type ~= "bar" or (rec.v or 1) >= 2 then return end
    local o = rec.o
    if rec.barKind == "resource" or rec.barKind == "aura" then
        local seg = o.segments
        local shown = not seg or seg.segmentsShow ~= false
        local d = rec.driver or {}
        local counted = (rec.barKind == "aura" and rec.barMode == "stack")
            or (rec.barKind == "resource" and d.powerType == 4)
        if counted and shown then
            o.ticks = o.ticks or {}
            if o.ticks.ticksShow == nil then o.ticks.ticksShow = true end
            if o.ticks.tickMode == nil then o.ticks.tickMode = "all" end
            if seg and seg.dividerColor and o.ticks.tickColor == nil then
                o.ticks.tickColor = seg.dividerColor
            end
        end
        if rec.barKind == "aura" and seg and seg.segmentsShow == false then
            o.stackcolors = o.stackcolors or {}
            if o.stackcolors.scPosition == nil then o.stackcolors.scPosition = false end
        end
        o.segments = nil
    end
end

-- An aura stack bar whose stack colours keep their places (the old "Keep each
-- stack's own color" box) is a Banded bar: its Style names it. The drawing
-- reads either, so nothing on screen changes; idempotent.
function Store.FoldBanded(rec)
    if rec.type ~= "bar" or rec.barKind ~= "aura" or rec.barMode ~= "stack" then return end
    local sc = rec.o and rec.o.stackcolors
    if not (sc and sc.scPosition == true) then return end
    local sl = rec.o.stacklook
    local s = sl and sl.style
    if s == nil or s == "bar" then
        rec.o.stacklook = sl or {}
        rec.o.stacklook.style = "banded"
    end
end

-- Folds a resource bar's resource.textFormat into text.resFormat. It must run
-- before the unknown-field strip in Normalize drops the retired key. It acts
-- only while that key exists, so it needs no version stamp.
local function FoldResFormat(rec)
    if rec.type ~= "bar" then return end
    local res = rec.o and rec.o.resource
    if not (res and res.textFormat ~= nil) then return end
    rec.o.text = rec.o.text or {}
    if rec.o.text.resFormat == nil then rec.o.text.resFormat = res.textFormat end
    res.textFormat = nil
    if next(res) == nil then rec.o.resource = nil end
end

-- Folds an aura icon's old label switches into "only while the aura is up":
-- "on cooldown" off meant exactly that on an aura icon. It acts only while the
-- old keys exist, so it needs no version stamp.
-- Snaps a stored "M:SS until" seconds value onto the dropdown's choices. 60
-- or less never showed M:SS, so it takes the default; above that, the nearest
-- choice. A value already on the list stays, so no version stamp.
local function FoldAbbrevIn(text)
    local v = text and text.durationAbbrev
    if type(v) ~= "number" then return end
    local def = Schema.icon.text.fields.durationAbbrev
    local best, gap
    for _, c in ipairs(def.values) do
        if c == v then return end
        if c > 60 and (not gap or math.abs(c - v) < gap) then best, gap = c, math.abs(c - v) end
    end
    if v <= 60 or best == def.d then best = nil end
    text.durationAbbrev = best
end

local function FoldDurationAbbrev(rec)
    if rec.type == "icon" and rec.o.text then
        FoldAbbrevIn(rec.o.text)
        if next(rec.o.text) == nil then rec.o.text = nil end
    elseif rec.type == "layout" and rec.inh and rec.inh.icon and rec.inh.icon.text then
        FoldAbbrevIn(rec.inh.icon.text)
        if next(rec.inh.icon.text) == nil then rec.inh.icon.text = nil end
    end
end

-- Folds the retired "Hide GCD swipe" switch into the GCD look: off drew the GCD
-- as an edge, on is the new default. It acts only while the old key exists, so
-- it needs no version stamp.
local function FoldGCDSwipeIn(swipe)
    if not (swipe and swipe.noGCDSwipe ~= nil) then return end
    if swipe.noGCDSwipe == false and swipe.gcdSwipe == nil then swipe.gcdSwipe = "edge" end
    swipe.noGCDSwipe = nil
end

local function FoldGCDSwipe(rec)
    if rec.type == "icon" and rec.o.swipe then
        FoldGCDSwipeIn(rec.o.swipe)
        if next(rec.o.swipe) == nil then rec.o.swipe = nil end
    elseif rec.type == "layout" and rec.inh and rec.inh.icon and rec.inh.icon.swipe then
        FoldGCDSwipeIn(rec.inh.icon.swipe)
        if next(rec.inh.icon.swipe) == nil then rec.inh.icon.swipe = nil end
    end
end

-- Folds the retired "Usability tints" switch into the switches of the two
-- rows it served. It acts only while the old key exists, so it needs no
-- version stamp.
local function FoldUsabilityTintIn(st)
    if not (st and st.usabilityTint ~= nil) then return end
    if st.unusableTintEnabled == nil then st.unusableTintEnabled = st.usabilityTint end
    if st.resourceTintEnabled == nil then st.resourceTintEnabled = st.usabilityTint end
    st.usabilityTint = nil
end

local function FoldUsabilityTint(rec)
    if rec.type == "icon" and rec.o.states then
        FoldUsabilityTintIn(rec.o.states)
    elseif rec.type == "layout" and rec.inh and rec.inh.icon and rec.inh.icon.states then
        FoldUsabilityTintIn(rec.inh.icon.states)
    end
end

local function FoldAuraLabels(rec)
    if rec.type ~= "icon" or rec.kind ~= "aura" then return end
    local lab = rec.o and rec.o.label
    if not lab then return end
    for _, suf in ipairs({ "", "2", "3" }) do
        local rdy, cd = lab["labelShowReady" .. suf], lab["labelShowCooldown" .. suf]
        if cd == false and rdy ~= false and lab["labelActiveOnly" .. suf] == nil then
            lab["labelActiveOnly" .. suf] = true
        end
        lab["labelShowReady" .. suf], lab["labelShowCooldown" .. suf] = nil, nil
    end
    if next(lab) == nil then rec.o.label = nil end
end

-- the families a layout's inh can carry (Schema family keys)
local LAYOUT_FAMILIES = { icon = true, iconGroup = true, bar = true }

-- At most n bytes, and never half a letter: a cut inside a multibyte letter
-- (a Korean syllable is three bytes) backs off to that letter's start.
function Store.CutText(s, n)
    if #s <= n then return s end
    local i = n + 1
    while i > 1 do
        local b = s:byte(i)
        if b < 128 or b >= 192 then break end
        i = i - 1
    end
    return s:sub(1, i - 1)
end

-- one stored value against its schema field: the typed coercion Normalize
-- gives a record's overrides and a layout's values alike (nil = drop it)
local function CleanValue(def, v)
    if def.t == "id" then return tonumber(v) end
    if def.t == "text" or def.t == "sound" then
        if type(v) ~= "string" then return nil end
        local most = def.maxLen or 120
        if #v > most then return Store.CutText(v, most) end
        return v
    end
    if def.t == "num" or def.t == "int" then
        v = tonumber(v)
        if not v then return nil end
        if def.min and v < def.min then v = def.min end
        if def.max and v > def.max then v = def.max end
        if def.t == "int" then v = math.floor(v + 0.5) end
        return v
    end
    return v
end
Store.CleanValue = CleanValue

-- Cleans a layout's inh like overrides, keeping only the fields that inherit.
local function CleanLayoutValues(rec)
    if rec.inh == nil then return end
    if type(rec.inh) ~= "table" then rec.inh = nil return end
    for family, secs in pairs(rec.inh) do
        local fam = LAYOUT_FAMILIES[family] and Schema[family]
        if not fam or type(secs) ~= "table" then
            rec.inh[family] = nil
        else
            for section, values in pairs(secs) do
                local sec = fam[section]
                if not sec or type(values) ~= "table" then
                    secs[section] = nil
                else
                    for field, v in pairs(values) do
                        local def = sec.fields and sec.fields[field]
                        if not (def and Schema.Inherits(def, sec)) then
                            values[field] = nil
                        else
                            values[field] = CleanValue(def, v)
                        end
                    end
                    if next(values) == nil then secs[section] = nil end
                end
            end
            if next(secs) == nil then rec.inh[family] = nil end
        end
    end
    if next(rec.inh) == nil then rec.inh = nil end
end

-- A layout's own placement beside its pos: the scale its container takes and
-- a strata for it and everything in it. nil is the default (1, and each
-- element its own strata), so a layout never set stores nothing.
Store.LAYOUT_SCALE_MIN, Store.LAYOUT_SCALE_MAX = 0.5, 2
Store.LAYOUT_STRATAS = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
local LAYOUT_STRATA_OK = { BACKGROUND = true, LOW = true, MEDIUM = true, HIGH = true, DIALOG = true }
-- Or a shift instead: every element moves that many steps from its own
-- strata, held at the ends. The picker lists them in this order.
Store.LAYOUT_STRATA_SHIFTS = { -1, -2, 1, 2 }
local LAYOUT_SHIFT_OK = { [-2] = true, [-1] = true, [1] = true, [2] = true }
-- The screen spot a layout keeps its distance from when the resolution or UI
-- scale changes; nil is the screen's middle. The picker lists them in this order.
Store.LAYOUT_PINS = { "TOP", "BOTTOM", "LEFT", "RIGHT", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local LAYOUT_PIN_OK = {}
for _, p in ipairs(Store.LAYOUT_PINS) do LAYOUT_PIN_OK[p] = true end

-- 0.5 to 2 in whole 0.05 steps (twentieths); nil for 1 or nothing usable
local function CleanLayoutScale(s)
    s = tonumber(s)
    if not s or s ~= s then return nil end
    s = math.max(Store.LAYOUT_SCALE_MIN, math.min(Store.LAYOUT_SCALE_MAX, s))
    s = math.floor(s * 20 + 0.5) / 20
    if s == 1 then return nil end
    return s
end

-- A resource bar's looks (Core\AD_Looks.lua) cleaned like its overrides: a
-- known mode, number keys (a talent's: 1 with it, 0 without), known fields
-- that a look may carry and its own state rows; empty ones go. The talent its
-- looks follow is a node ID, its choice an entry ID.
function Store.CleanLooks(rec, fam)
    local lk = rec.looks
    if lk == nil then return end
    if type(lk) ~= "table" or rec.type ~= "bar" or rec.barKind ~= "resource" or not fam then
        rec.looks = nil
        return
    end
    local known = false
    for _, mode in ipairs(Schema.LOOK_MODES) do
        if lk.by == mode then known = true end
    end
    if not known then lk.by = nil end
    local function Id(v)
        return (type(v) == "number" and v > 0 and v == math.floor(v)) and v or nil
    end
    lk.talentNode = Id(lk.talentNode)
    lk.talentEntry = lk.talentNode and Id(lk.talentEntry) or nil
    for _, mode in ipairs(Schema.LOOK_MODES) do
        local sets = lk[mode]
        if type(sets) ~= "table" then
            lk[mode] = nil
        else
            for key, set in pairs(sets) do
                if type(key) ~= "number" or type(set) ~= "table"
                    or (mode == "talent" and key ~= 1 and key ~= 0) then
                    sets[key] = nil
                else
                    for section, values in pairs(set) do
                        local sec = fam[section]
                        if section == "resColors" then
                            -- the look's own state rows; an empty list is a look with none
                            set[section] = (type(values) == "table") and (Store.CleanResStates(values) or {}) or nil
                        elseif not sec or Schema.LOOK_SKIP[section] or type(values) ~= "table" then
                            set[section] = nil
                        else
                            for field, v in pairs(values) do
                                local def = sec.fields and sec.fields[field]
                                -- a switch the look turns off stays false, not dropped
                                if def then values[field] = CleanValue(def, v) else values[field] = nil end
                            end
                            if next(values) == nil then set[section] = nil end
                        end
                    end
                    if next(set) == nil then sets[key] = nil end
                end
            end
            if next(sets) == nil then lk[mode] = nil end
        end
    end
    local keep = lk.by ~= nil
    for _, mode in ipairs(Schema.LOOK_MODES) do
        if lk[mode] then keep = true end
    end
    if not keep then rec.looks = nil end
end

-- Own looks (Core\AD_OwnLooks.lua) of one icon kind cleaned: a state the kind
-- offers, at least one known condition, an opacity 0-1, switches true or
-- false and a colour of numbers 0-1, only the columns the state has. A value
-- left out is the state's own. Bad entries go; an empty list stays one (it
-- means none, not "follow"), a list of nothing but bad entries goes. nil for
-- a kind with none.
function Store.CleanLookList(kind, list)
    local states = kind and Schema.OWN_LOOK_STATES and Schema.OWN_LOOK_STATES[kind]
    if type(list) ~= "table" or not states then return nil end
    if next(list) == nil then return {} end
    local okKey = {}
    for _, k in ipairs(Schema.OWN_LOOK_CONDITIONS) do okKey[k] = true end
    if Schema.OWN_LOOK_STATE_KINDS and Schema.OWN_LOOK_STATE_KINDS[kind] then
        for _, k in ipairs(Schema.OWN_LOOK_STATE_PARTS) do okKey[k] = true end
    end
    local function Unit(v)
        if type(v) ~= "number" or v ~= v then return nil end
        return math.max(0, math.min(1, v))
    end
    local function Bool(v)
        if v == true or v == false then return v end
        return nil
    end
    local out = {}
    for _, l in ipairs(list) do
        if #out < Schema.OWN_LOOK_MAX and type(l) == "table" and type(l.state) == "string" and states[l.state] then
            local when, seen = {}, {}
            for _, k in ipairs(type(l.when) == "table" and l.when or {}) do
                if type(k) == "string" and okKey[k] and not seen[k] then
                    seen[k] = true
                    when[#when + 1] = k
                end
            end
            if #when > 0 then
                local st = states[l.state]
                local look = { state = l.state, when = when }
                if st.a then look.alpha = Unit(l.alpha) end
                if st.g then look.grey = Bool(l.grey) end
                if st.t then
                    look.tint = Bool(l.tint)
                    local c = l.tintColor
                    if type(c) == "table" and Unit(c[1]) and Unit(c[2]) and Unit(c[3]) then
                        look.tintColor = { Unit(c[1]), Unit(c[2]), Unit(c[3]), Unit(c[4]) or 1 }
                    end
                end
                if st.glow then look.glow = Bool(l.glow) end
                out[#out + 1] = look
            end
        end
    end
    return (#out > 0) and out or nil
end

-- An icon's own list, or a layout's per icon kind (rec.ownLooks[kind]);
-- anything else has none.
function Store.CleanOwnLooks(rec)
    local v = rec.ownLooks
    if v == nil then return end
    if rec.type == "icon" then
        rec.ownLooks = Store.CleanLookList(rec.kind, v)
    elseif rec.type == "layout" and type(v) == "table" then
        local out = {}
        for kind, list in pairs(v) do
            local l = type(kind) == "string" and Store.CleanLookList(kind, list) or nil
            if l then out[kind] = l end
        end
        rec.ownLooks = (next(out) ~= nil) and out or nil
    else
        rec.ownLooks = nil
    end
end

-- A layout's own looks for an icon kind: what its icons of that kind wear
-- while they hold no list of their own (an empty one is none).
function Store.LayoutOwnLooks(layout, kind)
    local lo = layout and kind and layout.ownLooks
    local l = type(lo) == "table" and lo[kind] or nil
    return type(l) == "table" and l or nil
end

-- Sets (nil drops) that list, as given. True when the stored table changed.
function Store.SetLayoutOwnLooks(layout, kind, list)
    if not (layout and layout.type == "layout" and kind and Schema.OWN_LOOK_STATES[kind]) then return false end
    local lo = type(layout.ownLooks) == "table" and layout.ownLooks or {}
    local old = lo[kind]
    if type(list) ~= "table" then list = nil end
    lo[kind] = list
    layout.ownLooks = (next(lo) ~= nil) and lo or nil
    if old ~= list then Store.Dirty("style") end
    return old ~= list
end

-- The own looks an icon follows without a list of its own: its layout's for
-- its kind, else the Defaults page's; and where they come from.
function Store.InheritedOwnLooks(rec)
    local kind = rec and rec.kind
    if not kind then return nil, nil end
    local l = Store.LayoutOwnLooks(Store.LayoutOf(rec), kind)
    if l then return l, "layout" end
    l = Store.DefaultOwnLooks and Store.DefaultOwnLooks(kind)
    if l then return l, "defaults" end
    return nil, nil
end

-- Two lists of looks alike, entry by entry; none and an empty list are alike.
function Store.SameLooks(a, b)
    if type(a) ~= "table" or #a == 0 then a = nil end
    if type(b) ~= "table" or #b == 0 then b = nil end
    if a == nil or b == nil then return a == b end
    if #a ~= #b then return false end
    local function Same(x, y)
        if type(x) ~= "table" or type(y) ~= "table" then return x == y end
        for k, v in pairs(x) do
            if not Same(v, y[k]) then return false end
        end
        for k in pairs(y) do
            if x[k] == nil then return false end
        end
        return true
    end
    for i = 1, #a do
        if not Same(a[i], b[i]) then return false end
    end
    return true
end

-- The part a page's parts carry to take an icon kind's own looks in (Defaults
-- page: Make them follow, reset, copy).
Store.OWN_LOOKS_PART = "ownLooks"

-- An aura group's full look per type (rec.fullLooks[type][section][field],
-- Store.TypeLookProxy) cleaned like overrides: known types, the fields a
-- type's look may carry (Schema.TYPE_FULL_FIELDS); empty ones go.
function Store.CleanTypeLooks(rec)
    local fl = rec.fullLooks
    if fl == nil then return end
    if type(fl) ~= "table" or rec.type ~= "group" or rec.groupKind ~= "aura" then
        rec.fullLooks = nil
        return
    end
    for key, set in pairs(fl) do
        if not Schema.TYPE_KEYS[key] or type(set) ~= "table" then
            fl[key] = nil
        else
            for section, values in pairs(set) do
                local allow, sec = Schema.TYPE_FULL_FIELDS[section], Schema.icon[section]
                if not (allow and sec) or type(values) ~= "table" then
                    set[section] = nil
                else
                    for field, v in pairs(values) do
                        local def = allow[field] and sec.fields[field]
                        -- a switch kept off stays false, not dropped
                        if def then values[field] = CleanValue(def, v) else values[field] = nil end
                    end
                    if next(values) == nil then set[section] = nil end
                end
            end
            if next(set) == nil then fl[key] = nil end
        end
    end
    if next(fl) == nil then rec.fullLooks = nil end
end

-- A who-set kept usable: keys of one type (a whole positive number, or a
-- string) with true as the value. An empty set stays: it means nowhere, like
-- an empty class set.
local function CleanSet(t, keyType)
    if type(t) ~= "table" then return nil end
    for k, v in pairs(t) do
        local bad = type(k) ~= keyType or v ~= true
        if not bad and keyType == "number" and (k <= 0 or k % 1 ~= 0) then bad = true end
        if bad then t[k] = nil end
    end
    return t
end

-- A per-node talent table (a choice's option, a pick's class or spec) keeps
-- only nodes in one of the two sets, with a value `ok` accepts.
local function CleanTalentTags(c, key, ok)
    local t = c[key]
    if t == nil then return end
    if type(t) ~= "table" then
        c[key] = nil
        return
    end
    for k, v in pairs(t) do
        local listed = (c.talents and c.talents[k]) or (c.talentsNot and c.talentsNot[k])
        if not listed or not ok(v) then t[k] = nil end
    end
    if next(t) == nil then c[key] = nil end
end

local function WholeID(v) return type(v) == "number" and v > 0 and v % 1 == 0 end
local function ClassTagOK(v) return type(v) == "string" and v:match("^%u+$") ~= nil end

-- The who keys, shape-checked on both flavors and never dropped by flavor: a
-- retail record's spec, role and hero sets ride through a Forever save, and
-- a Forever record's talent nodes through a retail one.
local function CleanWho(rec)
    local c = rec.c
    c.classes = CleanSet(c.classes, "string")
    c.specs = CleanSet(c.specs, "number")
    c.roles = CleanSet(c.roles, "string")
    c.heroes = CleanSet(c.heroes, "number")
    c.talents = CleanSet(c.talents, "number")
    c.talentsNot = CleanSet(c.talentsNot, "number")
    -- talent sets never gate while empty, so an empty one is nothing
    if c.talents and next(c.talents) == nil then c.talents = nil end
    if c.talentsNot and next(c.talentsNot) == nil then c.talentsNot = nil end
    -- a named choice and a pick's class / spec tags belong to a listed node
    CleanTalentTags(c, "talentEntry", WholeID)
    CleanTalentTags(c, "talentClass", ClassTagOK)
    CleanTalentTags(c, "talentSpec", WholeID)
    if c.talentMode ~= nil and c.talentMode ~= "any" then c.talentMode = nil end
    -- the Known Spell rule: a mode, a whole positive spell ID, the rank switch
    if c.knownMode ~= "known" and c.knownMode ~= "unknown" then c.knownMode = nil end
    local ks = tonumber(c.knownSpell)
    c.knownSpell = (ks and ks > 0) and math.floor(ks) or nil
    if c.knownRank ~= true then c.knownRank = nil end
    -- Never load: kept, never shown, until it is switched off
    if c.never ~= true then c.never = nil end
    -- the Custom Code rule's shape (Core\AD_CustomCode.lua)
    if NS.CustomCode then NS.CustomCode.Clean(c) end
end

-- Normalize enforces the schema: drops dangling member ids, clamps typed fields
-- and discards overrides for unknown fields. Runs at login and after every
-- import. The folds run before the unknown-field strip at the end of the loop,
-- which would otherwise drop the retired keys they carry.
-- Permanent item IDs (rec.uid): kept for life and carried in exports, so a
-- later string can find the items an earlier one made. 12 random characters
-- (62^12 values), redrawn when this account already has the draw.
local UID_CHARS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function ValidUid(u)
    return type(u) == "string" and #u >= 8 and #u <= 24 and u:find("^[0-9A-Za-z]+$") ~= nil
end

local function UidSet()
    local s = {}
    for _, r in pairs(DB.records) do
        if ValidUid(r.uid) then s[r.uid] = true end
    end
    return s
end

local function NewUid(taken)
    taken = taken or UidSet()
    while true do
        local t = {}
        for i = 1, 12 do
            local n = math.random(1, 62)
            t[i] = UID_CHARS:sub(n, n)
        end
        local u = table.concat(t)
        if not taken[u] then
            taken[u] = true
            return u
        end
    end
end

-- Every record has one and no two share one: the oldest record keeps a shared
-- ID, the others and any malformed one get fresh ones.
local function EnsureUids()
    local ids = {}
    for id in pairs(DB.records) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
    local taken = {}
    for _, id in ipairs(ids) do
        local r = DB.records[id]
        if ValidUid(r.uid) and not taken[r.uid] then taken[r.uid] = true else r.uid = nil end
        -- the export time of the string it came in with (0: an older string)
        local imp = tonumber(r.imported)
        r.imported = (imp and imp >= 0) and imp or nil
    end
    for _, id in ipairs(ids) do
        local r = DB.records[id]
        if not r.uid then r.uid = NewUid(taken) end
    end
    -- rec.pack: the uid of the layout (or lone group) it came in with, so an
    -- update takes away its own pack's items only. A record from before this
    -- was kept came with its container when both carry the same import time.
    Store.ForgetBarGroups()
    for _, id in ipairs(ids) do
        local r = DB.records[id]
        if r.imported == nil then
            r.pack = nil
        elseif not ValidUid(r.pack) then
            local lay = Store.LayoutOf(r)
            local g = (r.groupId and DB.records[r.groupId]) or (r.type == "bar" and Store.BarGroupOf(id)) or nil
            r.pack = (lay and lay.imported == r.imported and lay.uid) or (g and g.imported == r.imported and g.uid) or r.uid
        end
    end
end
Store.ValidUid = ValidUid

-- The share format this version writes and reads: a string that needs more is
-- refused by name. Raise it only when an older version would import a new
-- string wrongly, never for new settings an older one can simply skip.
Store.FORMAT = 1

-- The game a string is for: spell and item IDs differ between the two, so an
-- import on the other one warns first. A string with no mark is Forever's
-- (every one made before the mark was, no retail build having shipped).
function Store.Game()
    return NS.IsForever == true and "forever" or "retail"
end

Store.GAME_NAMES = { forever = "WoW Forever", retail = "Retail" }

-- The game a string's payload was made for, when it is not this one.
function Store.OtherGame(payload)
    local g = type(payload) == "table" and payload.game or nil
    if type(g) ~= "string" or g == "" then g = "forever" end
    if g == Store.Game() then return nil end
    return g
end

function Store.GameName(g)
    return Store.GAME_NAMES[g] or tostring(g)
end

-- The maker's screen and scale, carried in a share string so a look report
-- (a border, a tick, a gap) can be measured as it was drawn. Plain numbers only.
function Store.DisplayInfo()
    local d = {}
    if GetPhysicalScreenSize then
        local w, h = GetPhysicalScreenSize()
        if type(w) == "number" and type(h) == "number" then d.w, d.h = w, h end
    end
    if UIParent and UIParent.GetScale then
        local s, e = UIParent:GetScale(), UIParent:GetEffectiveScale()
        if type(s) == "number" then d.ui = math.floor(s * 10000 + 0.5) / 10000 end
        if type(e) == "number" then d.es = math.floor(e * 10000 + 0.5) / 10000 end
    end
    local CV = (C_CVar and C_CVar.GetCVar) or GetCVar
    if CV then
        local use, rs = CV("useUiScale"), CV("RenderScale")
        if type(use) == "string" then d.use = use end
        if type(rs) == "string" then d.rs = rs end
    end
    return next(d) and d or nil
end

function Store.AddonVersion()
    local G = C_AddOns and C_AddOns.GetAddOnMetadata
    local v = G and G(ADDON, "Version")
    return (type(v) == "string" and v:find("^%d") ~= nil) and v or nil
end

local function VersionNums(v)
    if type(v) ~= "string" then return nil end
    local t = {}
    for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return #t > 0 and t or nil
end

-- Whether a string's maker was older than version v; one that names none is.
function Store.VersionBefore(made, v)
    local a, b = VersionNums(made), VersionNums(v)
    if not a then return true end
    for i = 1, #b do
        local x = a[i] or 0
        if x ~= b[i] then return x < b[i] end
    end
    return false
end

-- The version that made a string, when it is newer than this one: what this
-- version does not know yet is left out of an import.
function Store.NewerMaker(made)
    local a, b = VersionNums(made), VersionNums(Store.AddonVersion())
    if not (a and b) then return nil end
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return (x > y) and made or nil end
    end
    return nil
end

function Store.Normalize()
    -- the account's bar skins (Core\AD_BarSkins.lua), before the bars that wear them
    if DB.skins ~= nil then
        if type(DB.skins) ~= "table" then DB.skins = nil
        elseif NS.BarSkins then NS.BarSkins.CleanLib(DB.skins) end
    end
    -- Save-as-Default buckets are not records, so the loop below never sees
    -- them: their retired keys are folded here.
    local nd = DB.newDefaults and DB.newDefaults["iconGroup:cooldown"]
    if nd and nd.arrangement then FoldDynamicCooldowns(nd.arrangement) end
    for key, bucket in pairs(DB.newDefaults or {}) do
        if type(bucket) == "table" then
            FoldAbbrevIn(bucket.text)
            FoldGCDSwipeIn(bucket.swipe)
            FoldUsabilityTintIn(bucket.states)
            -- an icon kind's own looks; none is no list here (nothing to follow below it)
            if bucket.ownLooks ~= nil then
                local kind = type(key) == "string" and key:match("^icon:(.+)$")
                local l = kind and Store.CleanLookList(kind, bucket.ownLooks)
                bucket.ownLooks = (l and #l > 0) and l or nil
            end
        end
    end
    -- A reminder lives only in a reminder group, and a reminder group holds
    -- reminders and aura reminders (aura icons, Store.NewAuraReminder) only:
    -- an orphaned reminder goes, and any other icon found in one (an early
    -- build filled them with icons) becomes a free icon of its layout.
    for _, g in pairs(DB.records) do
        if g.type == "group" and g.groupKind == "trinket" and type(g.members) == "table" then
            local lay = DB.records[g.layoutId]
            for i = #g.members, 1, -1 do
                local mid = g.members[i]
                local m = DB.records[mid]
                if m and m.type == "icon" and m.kind ~= "trinket" and m.kind ~= "item" then
                    table.remove(g.members, i)
                    if lay and type(lay.members) == "table" then
                        m.groupId, m.gpos, m.layoutId = nil, nil, lay.id
                        m.pos = { x = 0, y = -60 }
                        lay.members[#lay.members + 1] = mid
                    else
                        DB.records[mid] = nil
                    end
                end
            end
        end
    end
    for id, rec in pairs(DB.records) do
        if rec.type == "reminder" then
            local g = DB.records[rec.groupId]
            if not (g and g.type == "group" and g.groupKind == "reminder") then DB.records[id] = nil end
        end
    end
    for _, g in pairs(DB.records) do
        if g.type == "group" and g.groupKind == "reminder" and type(g.members) == "table" then
            local lay = DB.records[g.layoutId]
            for i = #g.members, 1, -1 do
                local mid = g.members[i]
                local m = DB.records[mid]
                if m and m.type == "icon" and m.kind ~= "aura" then
                    table.remove(g.members, i)
                    if lay and type(lay.members) == "table" then
                        m.groupId, m.gpos, m.layoutId = nil, nil, lay.id
                        m.pos = { x = 0, y = -60 }
                        lay.members[#lay.members + 1] = mid
                    else
                        DB.records[mid] = nil
                    end
                end
            end
        end
    end
    for id, rec in pairs(DB.records) do
        rec.id = id
        rec.o = rec.o or {}
        rec.c = rec.c or {}
        if NS.IsForever == true and rec.c.chars then FoldCharKeys(rec.c.chars) end
        -- A reminder: a spell or an item with a whole positive ID, or a weapon
        -- enchant on a hand, its triggers kept usable for its kind. It has no
        -- cell and no position of its own.
        if rec.type == "reminder" then
            rec.gpos, rec.pos, rec.layoutId = nil, nil, nil
            if rec.kind ~= "item" and rec.kind ~= "enchant" then rec.kind = "spell" end
            local d = type(rec.driver) == "table" and rec.driver or {}
            if rec.kind == "enchant" then
                local ids, seen = {}, {}
                local function Add(v)
                    local n = tonumber(v)
                    if n and n > 0 and n == math.floor(n) and not seen[n] then
                        seen[n] = true
                        ids[#ids + 1] = n
                    end
                end
                Add(d.enchantID)
                if type(d.enchantIDs) == "table" then
                    for _, v in ipairs(d.enchantIDs) do Add(v) end
                end
                rec.driver = { hand = (d.hand == "off") and "off" or "main", enchantID = ids[1],
                    enchantIDs = (#ids > 1) and ids or nil }
            else
                local key = (rec.kind == "item") and "itemID" or "spellID"
                local n = tonumber(d[key])
                rec.driver = { [key] = (n and n > 0) and math.floor(n) or nil }
            end
            rec.triggers = Store.CleanTriggers(rec.triggers, rec.kind)
        end
        -- Bars are always free layout children: no grid cell, and pos must be
        -- plain numbers. A malformed kind falls back to cooldown.
        if rec.type == "bar" then
            rec.gpos = nil
            -- "swing" and "aura" stay legal where the client lacks their
            -- backends: validity is per schema, not per client, or syncing
            -- between machines would rewrite records. "timer" and power
            -- "stack" are dormant legacy kinds: legal, but not creatable.
            if rec.barKind ~= "timer" and rec.barKind ~= "stack"
                and rec.barKind ~= "swing" and rec.barKind ~= "aura"
                and rec.barKind ~= "resource" and rec.barKind ~= "health"
                and rec.barKind ~= "cast" and rec.barKind ~= "enchant"
                and rec.barKind ~= "range" and rec.barKind ~= "text"
                and rec.barKind ~= "texture" and rec.barKind ~= "wheel"
                and rec.barKind ~= "special" and rec.barKind ~= "sound"
                and rec.barKind ~= "cdmbar" and rec.barKind ~= "totembar" then
                rec.barKind = "cooldown"
            end
            -- a timer (custom) bar fills with its timer or with its stacks
            if rec.barKind == "cooldown" or rec.barKind == "aura" or rec.barKind == "timer" then
                if rec.barMode ~= "stack" then rec.barMode = "duration" end
            else
                rec.barMode = nil
            end
            rec.pos = rec.pos or {}
            rec.pos.x = tonumber(rec.pos.x) or 0
            rec.pos.y = tonumber(rec.pos.y) or 0
            rec.driver = rec.driver or {}
            if rec.barKind == "timer" then Store.CleanCustom(rec.driver, true) end
            -- A range bar: an unknown preset falls to the class default at
            -- runtime, its spell is a positive ID or nothing, and a custom
            -- preset keeps its own bands only while one is left.
            if rec.barKind == "range" then
                local d = rec.driver
                local p = d.preset
                if p ~= "hunter" and p ~= "melee" and p ~= "caster" and p ~= "custom" then d.preset = nil end
                local sid = tonumber(d.spellID)
                d.spellID = (sid and sid > 0) and math.floor(sid) or nil
                d.bands = Store.CleanRangeBands(d.bands)
                if d.preset == "custom" and not d.bands then d.preset = nil end
            end
            -- A swing bar's ability colours: every rule kept, its fields made
            -- usable (Bars\AD_SwingColors.lua reads them as they are).
            -- A resource bar's state rows, the same way (Bars\AD_ResColors.lua),
            -- after its old colour settings became rows.
            if rec.barKind == "resource" then
                Store.ConvertResStates(rec)
                rec.driver.resColors = Store.CleanResStates(rec.driver.resColors)
            end
            if rec.barKind == "swing" then
                rec.driver.swingColors = Store.CleanSwingColors(rec.driver.swingColors)
                rec.driver.swingAbilIDs, rec.driver.swingAbilRanks =
                    Store.CleanSwingAbils(rec.driver.swingAbilIDs, rec.driver.swingAbilRanks)
                -- the out-of-range check's own spell: a whole positive ID or none
                local rs = tonumber(rec.driver.rangeSpell)
                rec.driver.rangeSpell = (rs and rs > 0) and math.floor(rs) or nil
            end
            -- A health bar's unit token is handed to every health call, so
            -- an unknown one (hand-edited or damaged) falls back to the
            -- player rather than reaching the API.
            if rec.barKind == "health" then
                local ok = false
                for _, u in ipairs(NS.Schema.HEALTH_UNITS or {}) do
                    if rec.driver.unit == u then ok = true break end
                end
                if not ok then rec.driver.unit = "player" end
            end
            if rec.barKind == "cast" then
                local ok = false
                for _, u in ipairs(NS.Schema.CAST_UNITS or {}) do
                    if rec.driver.unit == u then ok = true break end
                end
                if not ok then rec.driver.unit = "player" end
            end
            -- a text element: its source and the fields that source reads
            if rec.barKind == "text" then Store.CleanText(rec.driver) end
            if rec.barKind == "texture" then Store.CleanTexture(rec.driver) end
            if rec.barKind == "wheel" then Store.CleanWheel(rec) end
            if rec.barKind == "sound" then Store.CleanSound(rec.driver) end
            -- a deck bar names its tracker by id (Bars\AD_SpecialBar.lua)
            if rec.barKind == "special" and type(rec.driver.tracker) ~= "string" then rec.driver.tracker = nil end
            -- a Cooldown Manager bar names its entry by cooldown ID (Bars\AD_CDMBar.lua)
            if rec.barKind == "cdmbar" then
                local cd = tonumber(rec.driver.cooldownID)
                rec.driver.cooldownID = (cd and cd > 0) and math.floor(cd) or nil
            end
            -- a totem bar follows its spell's totem, else its slot (Bars\AD_TotemBar.lua)
            if rec.barKind == "totembar" then
                local sid = tonumber(rec.driver.spellID)
                rec.driver.spellID = (sid and sid > 0) and math.floor(sid) or nil
                local slot = tonumber(rec.driver.slot)
                rec.driver.slot = (slot and slot >= 1 and slot <= 4) and math.floor(slot) or nil
            end
        end
        if rec.type == "icon" and rec.kind == "timer" then
            rec.driver = rec.driver or {}
            Store.CleanCustom(rec.driver, false)
        end
        -- a spell icon's other spells: whole positive IDs, once each, never
        -- its own spell; none = no list
        if rec.type == "icon" and rec.kind == "spell" and type(rec.driver) == "table"
            and rec.driver.spellAlts ~= nil then
            local d, out, seen = rec.driver, {}, {}
            seen[tonumber(d.spellID) or 0] = true
            if type(d.spellAlts) == "table" then
                for _, v in ipairs(d.spellAlts) do
                    v = tonumber(v)
                    v = v and v > 0 and math.floor(v) or nil
                    if v and not seen[v] then
                        seen[v] = true
                        out[#out + 1] = v
                    end
                end
            end
            d.spellAlts = (#out > 0) and out or nil
        end
        if rec.type == "icon" and rec.kind == "spell" and type(rec.driver) == "table" then
            Store.CleanTrackOpts(rec.driver)
        end
        if rec.type == "icon" and rec.kind ~= "aura" and type(rec.driver) == "table" then
            Store.FoldAuraParts(rec)
        end
        -- a stance icon's pick is a whole positive spell ID or none
        if rec.type == "icon" and rec.kind == "stance" then
            local d = type(rec.driver) == "table" and rec.driver or {}
            local sid = tonumber(d.spellID)
            d.spellID = (sid and sid > 0) and math.floor(sid) or nil
            rec.driver = d
        end
        -- gpos is an icon's persistent (row, col) in its group's static
        -- grid; anything malformed auto-places on the next render.
        if rec.gpos then
            local r0, c0 = tonumber(rec.gpos.row), tonumber(rec.gpos.col)
            if r0 and c0 and r0 >= 0 and c0 >= 0 then
                rec.gpos.row = math.floor(r0)
                rec.gpos.col = math.floor(c0)
            else
                rec.gpos = nil
            end
        end
        if rec.members then
            local clean = {}
            -- a Bar Group lists bars of its own layout, each once
            local bars, seen = rec.type == "group" and Store.IsBarGroup(rec), {}
            for _, mid in ipairs(rec.members) do
                local m = DB.records[mid]
                if m and not (bars and (m.type ~= "bar" or m.layoutId ~= rec.layoutId or seen[mid]
                    or not Store.BarGroupTakes(rec, m))) then
                    seen[mid] = true
                    clean[#clean + 1] = mid
                end
            end
            rec.members = clean
        end
        -- Folds a group's slotSize (square px) into iconSize, which uses the
        -- same 36-base unit.
        if rec.type == "group" and rec.o.arrangement and rec.o.arrangement.slotSize then
            if rec.o.arrangement.iconSize == nil then
                rec.o.arrangement.iconSize = rec.o.arrangement.slotSize
            end
            rec.o.arrangement.slotSize = nil
        end
        -- Folds "Only show icons on cooldown" into "Also count as empty",
        -- before the unknown-field strip below drops the retired key.
        if rec.type == "group" and rec.o.arrangement then
            FoldDynamicCooldowns(rec.o.arrangement)
        end
        -- Folds a bar's group-only anchor keys into the anchor* fields
        -- AD_Anchor reads. It runs before the unknown-field strip below,
        -- which would drop them and leave every anchored bar free.
        if rec.type == "bar" and rec.o and rec.o.anchor then
            local a = rec.o.anchor
            if a.toGroupId ~= nil then
                if a.toGroupId ~= 0 then
                    a.anchorEnabled = true
                    a.anchorTargetKind = "group"
                    a.anchorTargetId = a.toGroupId
                end
                a.toGroupId = nil
            end
            local moved = { point = "anchorSrcPoint", relPoint = "anchorDstPoint",
                offsetX = "anchorOffsetX", offsetY = "anchorOffsetY",
                matchWidth = "anchorMatchWidth",
                matchWidthAdjust = "anchorMatchWidthAdjust" }
            for from, to in pairs(moved) do
                if a[from] ~= nil then
                    if a[to] == nil then a[to] = a[from] end
                    a[from] = nil
                end
            end
        end
        -- These fold before the strip below drops the retired keys they read.
        FoldHideWhen(rec)
        FoldNeverAlways(rec)
        FoldBarMarks(rec)
        Store.FoldBanded(rec)
        FoldResFormat(rec)
        FoldAuraLabels(rec)
        FoldDurationAbbrev(rec)
        FoldGCDSwipe(rec)
        FoldUsabilityTint(rec)
        Schema.FoldUnitAuraCap(rec)
        -- A record from before every offset default went to 0 keeps its
        -- look: all of them once, then an import from an older string (it
        -- carries its v; a new record has none until this stamp).
        if (rec.v or 0) < 3 and (not DB.offsetsZero or rec.v ~= nil) then Store.KeepOldOffsets(rec) end
        -- The same for the color bands that became a count (v 4).
        if (rec.v or 0) < 4 and (not DB.bandCounts or rec.v ~= nil) then Store.KeepOldBands(rec) end
        -- Recharging with a look of its own (v 5); a v1 import still carries
        -- the retired switches, so they fold whatever its v.
        local st = rec.o and rec.o.states
        if ((rec.v or 0) < 5 and (not DB.rechargeOwn or rec.v ~= nil))
            or (st and (st.waitForNoCharges ~= nil or st.rechargeAlphaEnabled ~= nil)) then
            Store.KeepRechargeLook(rec)
        end
        -- Per-record schema version that versioned folds key off; a new one
        -- bumps it and runs before this stamp.
        rec.v = 5
        CleanWho(rec)
        if NS.Conditions then NS.Conditions.Normalize(rec) end
        -- Only a layout carries looks for the things inside it.
        if rec.type == "layout" then
            CleanLayoutValues(rec)
            rec.scale = CleanLayoutScale(rec.scale)
            rec.strata = LAYOUT_STRATA_OK[rec.strata] and rec.strata or nil
            -- a fixed strata and a shift exclude each other: the fixed one stays
            local n = rec.strataShift
            rec.strataShift = (rec.strata == nil and type(n) == "number" and LAYOUT_SHIFT_OK[n]) and n or nil
            rec.centerSet = (rec.centerSet == true) or nil
            rec.pin = LAYOUT_PIN_OK[rec.pin] and rec.pin or nil
        else
            rec.inh, rec.centerSet, rec.pin = nil, nil, nil
        end
        local family = Store.FamilyOf(rec)
        if family then
            local fam = Schema[family]
            for section, values in pairs(rec.o) do
                local sec = fam[section]
                if not sec then
                    rec.o[section] = nil
                else
                    for field, v in pairs(values) do
                        local def = sec.fields and sec.fields[field]
                        if not def then
                            values[field] = nil
                        else
                            values[field] = CleanValue(def, v)
                        end
                    end
                    if next(values) == nil then rec.o[section] = nil end
                end
            end
        end
        Store.CleanLooks(rec, family and Schema[family])
        if NS.BarSkins then NS.BarSkins.CleanRec(rec) end
        Store.CleanTypeLooks(rec)
        Store.CleanOwnLooks(rec)
        Store.CleanTrinket(rec)
        Store.CleanSmart(rec)
    end
    -- icon stacks, once every member list and member is clean; only a group
    -- has them
    for _, rec in pairs(DB.records) do
        if rec.stacks ~= nil then
            if rec.type == "group" then Store.CleanStacks(rec) else rec.stacks = nil end
        end
    end
    -- a custom item's saved runtime state goes with its record
    if type(DB.runtime) == "table" then
        for _, perChar in pairs(DB.runtime) do
            if type(perChar) == "table" then
                for id in pairs(perChar) do
                    if not DB.records[id] then perChar[id] = nil end
                end
            end
        end
    end
    Store.CleanGear()
    DB.offsetsZero = true
    DB.bandCounts = true
    DB.rechargeOwn = true
    EnsureUids()
    Store.CleanPackExtras()
end

-- Identity

local function NewId()
    DB.nextId = DB.nextId + 1
    return DB.nextId
end


function Store.Get(id) return id and DB.records[id] or nil end

function Store.FamilyOf(rec)
    if rec.type == "icon" then return "icon" end
    if rec.type == "group" then return "iconGroup" end
    if rec.type == "layout" then return "layout" end
    if rec.type == "bar" then return "bar" end
    if rec.type == "reminder" then return "reminder" end
end

function Store.KindOf(rec)
    if rec.type == "icon" or rec.type == "reminder" then return rec.kind end
    if rec.type == "group" then return rec.groupKind end
    if rec.type == "bar" then return rec.barKind end
end

-- familyKey buckets newDefaults per kind where kinds differ
local function FamilyKey(rec)
    local kind = Store.KindOf(rec)
    return Store.FamilyOf(rec) .. (kind and (":" .. kind) or "")
end

-- Layout tier: a layout's inh[family][section][field] holds the looks its
-- icons, groups and bars follow wherever they set nothing of their own. Only
-- fields Schema.Inherits allows get there (SetLayoutValue refuses the rest,
-- Normalize drops them). A grouped icon follows its group's layout.
local FAMILY_OF_TYPE = { icon = "icon", group = "iconGroup", bar = "bar" }
local TYPE_OF_FAMILY = { icon = "icon", iconGroup = "group", bar = "bar" }

-- the looks `rec`'s layout sets for its family, or nil (the hot path:
-- Resolve asks this for every value an item does not set itself)
local function InhOf(rec)
    local lid = rec.layoutId
    if lid == nil then
        local gid = rec.groupId
        if gid == nil then return nil end
        local g = DB.records[gid]
        lid = g and g.layoutId
        if lid == nil then return nil end
    end
    local lay = DB.records[lid]
    local inh = lay and lay.inh
    return inh and inh[FAMILY_OF_TYPE[rec.type]]
end

-- Writes each old offset default (Schema.OLD_OFFSETS) a record relied on as
-- its own value, so it looks as it did. Not a bar text's X along an outer top
-- or bottom edge: that old inset was the misalignment being fixed. An anchor
-- offset only while anchored. A value set anywhere (the record, its layout, a
-- saved default) is left alone.
local OUTER_EDGE = { OUTERTOP = true, OUTERBOTTOM = true, OUTERTOPLEFT = true, OUTERTOPRIGHT = true,
    OUTERBOTTOMLEFT = true, OUTERBOTTOMRIGHT = true }
function Store.KeepOldOffsets(rec)
    if rec.type ~= "icon" and rec.type ~= "bar" then return end
    local family = Store.FamilyOf(rec)
    local list, fam = Schema.OLD_OFFSETS[family], Schema[family]
    if not (list and fam and rec.o) then return end
    local inh, nd = InhOf(rec), DB.newDefaults and DB.newDefaults[FamilyKey(rec)]
    local kind = Store.KindOf(rec)
    for _, e in ipairs(list) do
        local section, field = e[1], e[2]
        local sec = fam[section]
        local def = sec and sec.fields[field]
        local own = rec.o[section]
        local set = (own and own[field] ~= nil) or (inh and inh[section] and inh[section][field] ~= nil)
            or (nd and nd[section] and nd[section][field] ~= nil)
        local keep = def ~= nil and not set and Schema.Applies(def, sec, kind, rec.barMode)
        if keep and e[4] and OUTER_EDGE[Store.Resolve(rec, section, e[4])] then keep = false end
        if keep and e[5] and Store.Resolve(rec, section, e[5]) ~= true then keep = false end
        if keep then
            rec.o[section] = own or {}
            rec.o[section][field] = e[3]
        end
    end
end

-- Color bands became a count (one band when switched on, "+ Add band" for
-- more) and some band defaults moved (Schema.OLD_BANDS). A record
-- that colored before keeps what it showed: its count (the old default, or
-- every band whose value was above 0) and each shown band's old value and
-- color where nothing was set. Only the record is written; a count set
-- anywhere (record, layout, saved default) is left alone.
local function SameValue(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for i = 1, 4 do
        if (a[i] or 1) ~= (b[i] or 1) then return false end
    end
    return true
end
function Store.KeepOldBands(rec)
    if rec.type ~= "icon" and rec.type ~= "bar" then return end
    local family = Store.FamilyOf(rec)
    local list, fam = Schema.OLD_BANDS and Schema.OLD_BANDS[family], Schema[family]
    if not (list and fam and rec.o) then return end
    local inh, nd = InhOf(rec), DB.newDefaults and DB.newDefaults[FamilyKey(rec)]
    local kind = Store.KindOf(rec)
    -- a value set on the record, its layout or a saved default, else nil
    local function SetVal(section, field)
        local t = rec.o[section]
        if t and t[field] ~= nil then return t[field] end
        t = inh and inh[section]
        if t and t[field] ~= nil then return t[field] end
        t = nd and nd[section]
        if t and t[field] ~= nil then return t[field] end
    end
    local function Put(section, field, v)
        rec.o[section] = rec.o[section] or {}
        rec.o[section][field] = v
    end
    for _, b in ipairs(list) do
        local section = b.section
        local sec = fam[section]
        local cdef = sec and sec.fields[b.count]
        if cdef and Schema.Applies(cdef, sec, kind, rec.barMode)
            and Store.Resolve(rec, section, b.toggle) == true and SetVal(section, b.count) == nil then
            local n = b.oldCount
            if not n then
                n = 0
                for i = 1, 3 do
                    local v = SetVal(section, b.value:format(i))
                    if v == nil then v = b.vals[i] end
                    if (tonumber(v) or 0) > 0 then n = i end
                end
                -- the shown bands keep their old defaults where nothing was set
                for i = 1, n do
                    for _, e in ipairs({ { b.value:format(i), b.vals[i] }, { b.color:format(i), b.cols[i] } }) do
                        local def = sec.fields[e[1]]
                        if def and SetVal(section, e[1]) == nil and not SameValue(def.d, e[2]) then
                            Put(section, e[1], type(e[2]) == "table" and { e[2][1], e[2][2], e[2][3], e[2][4] } or e[2])
                        end
                    end
                end
            end
            if n > 0 and n ~= cdef.d then Put(section, b.count, n) end
        end
    end
end

-- Recharging became a state with its own look (rec.v 5). It used to copy
-- No charges' look, or Ready's with the old Wait for no charges, and had its
-- own opacity only while switched on. A save from before keeps what it showed:
-- the copied opacity, tint, grey out and glow go into Recharging's own fields,
-- then the two retired switches go.
function Store.KeepRechargeLook(rec)
    local st = rec.o and rec.o.states
    if rec.type ~= "icon" or Store.KindOf(rec) ~= "spell" then
        if st then st.waitForNoCharges, st.rechargeAlphaEnabled = nil, nil end
        return
    end
    local inh, nd = InhOf(rec), DB.newDefaults and DB.newDefaults[FamilyKey(rec)]
    local fields = Schema.icon.states.fields
    -- the record's value, its layout's, a saved default's, else the schema's
    local function Val(field)
        for _, t in ipairs({ st or false, (inh and inh.states) or false, (nd and nd.states) or false }) do
            if t and t[field] ~= nil then return t[field] end
        end
        local def = fields[field]
        if def then return def.d end
    end
    local function Put(field, v)
        local def = fields[field]
        if not def or SameValue(def.d, v) then return end
        rec.o.states = rec.o.states or {}
        rec.o.states[field] = type(v) == "table" and { v[1], v[2], v[3], v[4] } or v
    end
    local from = (Val("waitForNoCharges") == true) and "ready" or "cooldown"
    -- a value it held while switched off never showed: the copied look replaces it
    if Val("rechargeAlphaEnabled") ~= true then
        if st then st.rechargeAlpha = nil end
        Put("rechargeAlpha", Val(from .. "Alpha"))
    end
    if Val("rechargeTintEnabled") ~= true and Val(from .. "TintEnabled") == true then
        Put("rechargeTintEnabled", true)
        Put("rechargeTintColor", Val(from .. "TintColor"))
    end
    -- No charges' grey out never reached a recharging icon (it waits for the last charge)
    if from == "ready" and Val("readyDesaturate") == true then Put("rechargeDesaturate", true) end
    if Val("rechargeGlow") ~= true and Val(from .. "Glow") == true then
        for _, s in ipairs({ "", "Type", "Color", "CombatOnly", "Intensity", "Length", "Level", "Lines",
            "MoveX", "MoveY", "Particles", "Scale", "Speed", "Strata", "Thickness", "XOffset", "YOffset" }) do
            if st then st["rechargeGlow" .. s] = nil end
            local v = Val(from .. "Glow" .. s)
            if v ~= nil then Put("rechargeGlow" .. s, v) end
        end
    end
    st = rec.o.states
    if st then
        st.waitForNoCharges, st.rechargeAlphaEnabled = nil, nil
        if next(st) == nil then rec.o.states = nil end
    end
end

-- the layout whose looks `rec` follows (nil for a layout itself)
function Store.LayoutOf(rec)
    if not rec or rec.type == "layout" or rec._adLayoutTier then return nil end
    local lid = rec.layoutId
    if lid == nil and rec.groupId then
        local g = DB.records[rec.groupId]
        lid = g and g.layoutId
    end
    local lay = lid and DB.records[lid]
    if lay and lay.type == "layout" then return lay end
end

-- A layout's scale: its container's, so every group, icon, bar, text and gap
-- in it grows together from the layout's own point. 1 when unset.
function Store.LayoutScale(layout)
    return (layout and CleanLayoutScale(layout.scale)) or 1
end

-- Clamped to 0.5 - 2 in 0.05 steps; 1 stores nothing.
function Store.SetLayoutScale(layout, s)
    if not (layout and layout.type == "layout") then return end
    s = CleanLayoutScale(s)
    if layout.scale == s then return end
    layout.scale = s
    Store.Dirty("style", layout.id)
end

-- A layout's spot: its centre's offset from the screen spot it is pinned to
-- (the screen's centre unless set), in UIParent units, whatever its scale.
function Store.LayoutPos(layout)
    local p = layout and type(layout.pos) == "table" and layout.pos
    if not p then return 0, 0 end
    return tonumber(p.x) or 0, tonumber(p.y) or 0
end

-- Whole units; an axis given as nothing usable keeps its value. exact keeps a
-- fraction: a pin change, which must move nothing, can leave one.
function Store.SetLayoutPos(layout, x, y, exact)
    if not (layout and layout.type == "layout") then return end
    local function Whole(v, keep)
        v = tonumber(v)
        if not v or v ~= v or v == math.huge or v == -math.huge then return keep end
        return exact and v or math.floor(v + 0.5)
    end
    local ox, oy = Store.LayoutPos(layout)
    x, y = Whole(x, ox), Whole(y, oy)
    if type(layout.pos) ~= "table" then layout.pos = {} end
    if layout.pos.x == x and layout.pos.y == y then return end
    layout.pos.x, layout.pos.y = x, y
    Store.Dirty("style", layout.id)
end

-- nil: each element keeps its own strata (the default). Set, the layout and
-- every element in it take that one.
function Store.LayoutStrata(layout)
    local v = layout and layout.strata
    return (v and LAYOUT_STRATA_OK[v]) and v or nil
end

-- nil is "each element its own", which also drops a shift.
function Store.SetLayoutStrata(layout, v)
    if not (layout and layout.type == "layout") then return end
    v = (v and LAYOUT_STRATA_OK[v]) and v or nil
    if layout.strata == v and layout.strataShift == nil then return end
    layout.strata, layout.strataShift = v, nil
    Store.Dirty("style", layout.id)
end

-- nil: no shift (the default, nothing stored). Set, every element in the
-- layout moves that many steps from its own strata; a fixed strata wins.
function Store.LayoutStrataShift(layout)
    if not layout or Store.LayoutStrata(layout) then return nil end
    local n = layout.strataShift
    return (type(n) == "number" and LAYOUT_SHIFT_OK[n]) and n or nil
end

-- A shift clears the fixed strata; nil clears the shift alone.
function Store.SetLayoutStrataShift(layout, n)
    if not (layout and layout.type == "layout") then return end
    n = tonumber(n)
    n = (n and LAYOUT_SHIFT_OK[n]) and n or nil
    local strata = (n == nil) and layout.strata or nil
    if layout.strataShift == n and layout.strata == strata then return end
    layout.strataShift, layout.strata = n, strata
    Store.Dirty("style", layout.id)
end

-- true once the player has picked the layout's center point; Center then puts
-- that point on the screen's middle. nil (the default) centers what's shown.
function Store.LayoutCenterSet(layout)
    return layout ~= nil and layout.type == "layout" and layout.centerSet == true
end

-- Anything truthy sets it; nil or false forgets it. Nothing on screen moves.
function Store.SetLayoutCenterSet(layout, on)
    if not (layout and layout.type == "layout") then return end
    local v = on and true or nil
    if layout.centerSet == v then return end
    layout.centerSet = v
    Store.Dirty("style", layout.id)
end

-- One of LAYOUT_PINS, or nil for the screen's middle (the default).
function Store.LayoutPin(layout)
    local v = layout and layout.type == "layout" and layout.pin
    return (v and LAYOUT_PIN_OK[v]) and v or nil
end

-- Anything not in LAYOUT_PINS stores nil. Alone this moves the layout, as its
-- pos counts from the new spot; Engine.SetLayoutPin keeps it in place.
function Store.SetLayoutPin(layout, v)
    if not (layout and layout.type == "layout") then return end
    v = (v and LAYOUT_PIN_OK[v]) and v or nil
    if layout.pin == v then return end
    layout.pin = v
    Store.Dirty("style", layout.id)
end

-- Resolution: record -> layout -> newDefaults -> schema default

-- An icon of a Dynamic aura group (not one showing every aura on a unit),
-- where a field's `dyn` default applies.
function Store.InDynamicAuraGroup(rec)
    local gid = rec and rec.type == "icon" and rec.groupId
    local g = gid and DB.records[gid]
    if not (g and g.type == "group" and g.groupKind == "aura") then return false end
    if Store.Resolve(g, "arrangement", "dynamicLayout") ~= true then return false end
    return not (Store.ShowsAll and Store.ShowsAll(g))
end

-- An aura icon set up for its missing state: Active hidden, a text or glow
-- kept to the aura's absence, or its own Missing look changed.
function Store.MissingSetUp(rec)
    if not (rec and rec.kind == "aura") then return false end
    local R = function(s, f) return Store.Resolve(rec, s, f) end
    if (R("auraActive", "activeAlpha") or 1) <= 0 then return true end
    for _, suf in ipairs({ "", "2", "3" }) do
        local t = R("label", "labelText" .. suf)
        if R("label", "labelMissingOnly" .. suf) == true and t ~= nil and t ~= "" then return true end
    end
    for k = 1, Schema.AURA_GLOW_SLOTS or 1 do
        local suf = (k > 1) and tostring(k) or ""
        if R("auraActive", "activeGlow" .. suf) == true and R("auraActive", "activeGlowWhen" .. suf) == "missing" then
            return true
        end
    end
    for f, v in pairs(rec.o.auraMissing or {}) do
        if f ~= "showWhileMissing" and v ~= nil then return true end
    end
    return false
end

-- What `rec` reads for each field with a `dyn` default, so a move can keep it.
function Store.DynReadings(rec)
    local fam = rec and Schema[Store.FamilyOf(rec)]
    if not fam then return nil end
    local out
    for section, sec in pairs(fam) do
        if type(sec) == "table" and type(sec.fields) == "table" then
            for field, def in pairs(sec.fields) do
                if type(def) == "table" and def.dyn ~= nil then
                    out = out or {}
                    out[#out + 1] = { section, field, Store.Resolve(rec, section, field) }
                end
            end
        end
    end
    return out
end

-- An icon brought into a Dynamic aura group keeps those readings (a missing
-- icon dragged in stays one), stored only where the group's default differs.
function Store.KeepDynReadings(rec, readings)
    if not (readings and Store.InDynamicAuraGroup(rec)) then return end
    for _, r in ipairs(readings) do
        if Store.Resolve(rec, r[1], r[2]) ~= r[3] then Store.SetOverride(rec, r[1], r[2], r[3]) end
    end
end

-- A group that lines bars up: the Bar Group, or the Aura Bar Group (aura bars
-- only, packed by the game's own aura groups: Drivers\AD_AuraBarRows.lua).
function Store.IsBarGroup(g)
    return g ~= nil and (g.groupKind == "bar" or g.groupKind == "aurabar")
end

-- Whether a bar can go into this bar group: an Aura Bar Group takes aura bars only.
function Store.BarGroupTakes(g, bar)
    if not (Store.IsBarGroup(g) and bar and bar.type == "bar") then return false end
    return g.groupKind ~= "aurabar" or bar.barKind == "aura"
end

-- The Bar Group each bar sits in ([barId] = group), rebuilt after any change
-- to the tree. Bars stay on their layout; the group lists them in its order.
local barGroupOf
function Store.BarGroupOf(barId)
    if not barGroupOf then
        barGroupOf = {}
        for _, g in pairs(DB.records) do
            if g.type == "group" and Store.IsBarGroup(g) and type(g.members) == "table" then
                for _, mid in ipairs(g.members) do barGroupOf[mid] = g end
            end
        end
    end
    return barGroupOf[barId]
end
function Store.ForgetBarGroups() barGroupOf = nil end

-- What a Bar Group sets on its bars: their size (a standing bar is as long as
-- the width and as thick as the height) and their direction.
local function BarGroupValue(g, section, field)
    local up = Store.Resolve(g, "barStack", "barDir") == "vertical"
    if section == "size" then
        if field == "width" then return Store.Resolve(g, "barStack", up and "barH" or "barW") end
        if field == "height" then return Store.Resolve(g, "barStack", up and "barW" or "barH") end
        if field == "scale" then return 1 end
    elseif section == "fill" and field == "orientation" then
        return up and "VERTICAL" or "HORIZONTAL"
    end
end

function Store.Resolve(rec, section, field)
    if rec.type == "bar" and (section == "size" or section == "fill") then
        local g = Store.BarGroupOf(rec.id)
        if g then
            local v = BarGroupValue(g, section, field)
            if v ~= nil then return v end
        end
    end
    -- a resource bar's look for the power or spec in play (Core\AD_Looks.lua)
    local lk = rec.looks
    if lk then
        local L = NS.Looks
        local v = L and L.Value(rec, lk, section, field)
        if v ~= nil then return v end
    end
    -- a bar's skin in play (Core\AD_BarSkins.lua)
    if rec.skins then
        local S = NS.BarSkins
        local v = S and S.Value(rec, section, field)
        if v ~= nil then return v end
    end
    local o = rec.o[section]
    if o and o[field] ~= nil then return o[field] end
    -- A reminder follows its group field by field: what it leaves unset reads
    -- the group's value, live, so SetOverride keeps it sparse against that.
    if rec.type == "reminder" then
        local g = DB.records[rec.groupId]
        local gs = g and g.type == "group" and Schema.iconGroup[section]
        if gs and gs.fields[field] then return Store.Resolve(g, section, field) end
    end
    local li = InhOf(rec)
    li = li and li[section]
    if li and li[field] ~= nil then return li[field] end
    local nd = DB.newDefaults[FamilyKey(rec)]
    nd = nd and nd[section]
    if nd and nd[field] ~= nil then return nd[field] end
    local fam = Schema[Store.FamilyOf(rec)]
    local def = fam and fam[section] and fam[section].fields[field]
    -- The default inside a Dynamic aura group (`dyn`), same place and rules
    -- as dk: such a group packs what shows, so a Missing look starts off.
    if def and def.dyn ~= nil and Store.InDynamicAuraGroup(rec)
        and not (def.dynUnless and def.dynUnless(rec)) then return def.dyn end
    -- Per-kind default (`dk = { kind = value }`), e.g. a swing bar fills while
    -- the other timed bars drain. It sits after the saved default and before
    -- the plain one, so a hand-set value wins and SetOverride, which compares
    -- against this, keeps the record sparse.
    if def and def.dk then
        local v = def.dk[Store.KindOf(rec)]
        if v ~= nil then return v end
    end
    -- Per-unit default (`du = { unit = value }`, on rec.driver.unit), same
    -- place and rules as dk: a party member's health bar starts clickable.
    if def and def.du then
        local d = rec.driver
        local v = d and d.unit and def.du[d.unit]
        if v ~= nil then return v end
    end
    -- a field that reads another one's answer until it is set (Schema.KEEP)
    if def and def.like then return def.like(rec) end
    return def and def.d
end

-- Where a section's values are saved for a record, in reading order: its own,
-- its layout's, the kind's saved defaults (each a table or nil).
function Store.SavedTables(rec, section)
    local li, nd = InhOf(rec), DB.newDefaults[FamilyKey(rec)]
    return rec.o and rec.o[section], li and li[section], nd and nd[section]
end

-- Which of a trigger's slots have `part` saved anywhere (pre .. part, pre .. 2 ..
-- part, ...), lowest first. Every other slot sits at its default, so a redraw asks
-- only these. The list is shared when empty: read it, never write to it.
local slotKeys, NO_SLOTS = {}, {}
function Store.SlotsSaved(rec, section, pre, part, slots)
    local own, lay, kind = Store.SavedTables(rec, section)
    if not (own or lay or kind) then return NO_SLOTS end
    local byPart = slotKeys[pre]
    if not byPart then byPart = {} slotKeys[pre] = byPart end
    local keys = byPart[part]
    if not keys then keys = {} byPart[part] = keys end
    local out
    for n = 1, slots or 1 do
        local k = keys[n]
        if not k then
            k = pre .. (n > 1 and n or "") .. part
            keys[n] = k
        end
        if (own and own[k] ~= nil) or (lay and lay[k] ~= nil) or (kind and kind[k] ~= nil) then
            out = out or {}
            out[#out + 1] = n
        end
    end
    return out or NO_SLOTS
end

function Store.SetOverride(rec, section, field, value)
    -- the layout editor's rows write through a proxy (Store.LayoutProxy):
    -- the value lands in the layout, for everything inside it
    if rec._adLayoutTier then
        Store.SetLayoutValue(rec._adLayout, rec._adFamily, section, field, value)
        return
    end
    -- the Defaults page's rows (Store.DefaultsProxy / DefaultsAllProxy): the
    -- kind's saved default, or every kind's on an All row, under the page's batch
    if rec._adDefaults then
        if rec._adKinds then
            Store.SetDefaultAll(rec._adFamily, rec._adKinds, section, field, value, rec._adBatch, true)
        else
            Store.SetDefaultValue(rec._adFamily, rec._adKind, section, field, value, rec._adBatch, true)
        end
        return
    end
    -- a type's full look on a show-all group (Store.TypeLookProxy)
    if rec._adTypeLook then
        Store.SetTypeLookValue(rec._adGroup, rec._adType, section, field, value)
        return
    end
    -- a multi proxy (Store.MultiProxy): the write lands on every record of
    -- the selection the field applies to, each through its own SetOverride,
    -- so records stay sparse and Dirty fires once per record; a table value
    -- is copied per record, so no two records share one colour
    if rec._adMulti then
        for _, id in ipairs(rec._adIds) do
            local r = DB.records[id]
            if r and Store.MultiTakes(rec, r, section, field) then
                local v = value
                if type(v) == "table" then
                    v = {}
                    for k, x in pairs(value) do v[k] = x end
                end
                Store.SetOverride(r, section, field, v)
            end
        end
        return
    end
    -- a look the options are editing takes the write (Core\AD_Looks.lua)
    if rec.looks and NS.Looks and NS.Looks.Set(rec, section, field, value) then return end
    -- a skin entry the options are editing takes the parts its skin holds
    if rec.skins and NS.BarSkins and NS.BarSkins.Set(rec, section, field, value) then return end
    rec.o[section] = rec.o[section] or {}
    -- storing the resolved-default value is a no-op: keep the record sparse
    local without = rec.o[section][field]
    rec.o[section][field] = nil
    -- against the record's own chain: a look or skin in play is not its default
    local looks, skins = rec.looks, rec.skins
    rec.looks, rec.skins = nil, nil
    local base = Store.Resolve(rec, section, field)
    rec.looks, rec.skins = looks, skins
    if value == base then
        if next(rec.o[section]) == nil then rec.o[section] = nil end
    else
        rec.o[section] = rec.o[section] or {}
        rec.o[section][field] = value
    end
    if without ~= value then Store.Dirty("style", rec.id) end
end

function Store.ClearSection(rec, section)
    if rec.o[section] then
        rec.o[section] = nil
        Store.Dirty("style", rec.id)
    end
end

-- Standing bars: a bar stands when taller than wide. That is derived, never
-- stored, so it cannot drift or be copied onto a bar without its size.
function Store.BarStanding(rec)
    local w = Store.Resolve(rec, "size", "width") or 0
    local h = Store.Resolve(rec, "size", "height") or 0
    return h > w
end

-- Stands a bar up or lays it down: width and height swap, a side icon moves to
-- the matching end (a vertical fill starts at the bottom, a horizontal one at
-- the left: LEFT <-> BOTTOM, RIGHT <-> TOP), and the gradient and texture turn.
-- No-op if it has that shape already or is a pips bar (cells size themselves).
function Store.SetBarStanding(rec, stand)
    if not rec or rec.type ~= "bar" then return end
    stand = stand == true
    if Store.BarStanding(rec) == stand then return end
    if rec.barKind == "resource" and Store.Resolve(rec, "resource", "style") == "pips" then return end
    if rec.barKind == "timer" and rec.barMode == "stack" then
        local s = Store.Resolve(rec, "stacklook", "style")
        if s == "pips" or s == "icons" then return end
    end
    local w = Store.Resolve(rec, "size", "width")
    local h = Store.Resolve(rec, "size", "height")
    Store.SetOverride(rec, "size", "width", h)
    Store.SetOverride(rec, "size", "height", w)
    if Schema.Applies(nil, Schema.bar.icon, Store.KindOf(rec), rec.barMode) then
        local turn = stand and { LEFT = "BOTTOM", RIGHT = "TOP" } or { BOTTOM = "LEFT", TOP = "RIGHT" }
        local side = Store.Resolve(rec, "icon", "iconSide")
        if side and turn[side] then Store.SetOverride(rec, "icon", "iconSide", turn[side]) end
    end
    local gd = Store.Resolve(rec, "fill", "gradientDir")
    Store.SetOverride(rec, "fill", "gradientDir", gd == "HORIZONTAL" and "VERTICAL" or "HORIZONTAL")
    Store.SetOverride(rec, "fill", "rotateTexture", Store.Resolve(rec, "fill", "rotateTexture") ~= true)
end

-- A bar becomes a ring or a straight bar again (fill.shape). A ring starts
-- square at RING_SIZE with its time in the middle, on a stack or charge bar its
-- count with the time below, on a resource bar its first text; back to a bar, a
-- square size and the time's place return to the bar's defaults. written: the
-- editor has stored the shape already.
Store.RING_SIZE = 100
function Store.SetBarShape(rec, shape, written)
    -- several bars at once: each its own size and text
    if rec and rec._adMulti then
        for _, id in ipairs(rec._adIds or {}) do Store.SetBarShape(DB.records[id], shape, written) end
        return
    end
    if not rec or rec.type ~= "bar" or not Schema.CanRing(rec.barKind) then return end
    local ring, stack = shape == "ring", rec.barMode == "stack"
    if not written then Store.SetOverride(rec, "fill", "shape", ring and "ring" or "bar") end
    local w = Store.Resolve(rec, "size", "width")
    local h = Store.Resolve(rec, "size", "height")
    if ring then
        if w ~= h then
            Store.SetOverride(rec, "size", "width", Store.RING_SIZE)
            Store.SetOverride(rec, "size", "height", Store.RING_SIZE)
        end
        if rec.barKind == "resource" then
            if Store.Resolve(rec, "text", "resAnchor") ~= "CENTER" then
                Store.SetOverride(rec, "text", "resAnchor", "CENTER")
            end
        elseif stack then
            Store.SetOverride(rec, "text", "stkAnchor", "CENTER")
            -- in the middle or on the ring itself: under it, out of the way;
            -- on the charge that refills it has a place of its own
            local at = Store.Resolve(rec, "text", "durAnchor")
            if rec.barKind == "cooldown" and Store.Resolve(rec, "text", "durOnCharge") == true then
                if at == "RIGHT" then Store.SetOverride(rec, "text", "durAnchor", "CENTER") end
            elseif at == "CENTER" or at == "RIGHT" then
                Store.SetOverride(rec, "text", "durAnchor", "OUTERBOTTOM")
            end
            -- a row of cells becomes the ring's segments
            local s = Store.Resolve(rec, "stacklook", "style")
            if s == "pips" or s == "icons" then Store.SetOverride(rec, "stacklook", "style", "segmented") end
        else
            Store.SetOverride(rec, "text", "durAnchor", "CENTER")
            if Store.Resolve(rec, "text", "stkAnchor") == "CENTER" then
                Store.SetOverride(rec, "text", "stkAnchor", "OUTERBOTTOM")
            end
        end
    else
        if w == h then Store.ResetSection(rec, "size", { "width", "height" }) end
        if rec.barKind ~= "resource" and Store.Resolve(rec, "text", "durAnchor") == (stack and "OUTERBOTTOM" or "CENTER") then
            Store.ResetSection(rec, "text", { "durAnchor" })
        end
    end
end

-- Mouse tiers: an icon frame's mouse behavior is the icon's own tri-state, then
-- its group's, its layout's, then the addon settings. "inherit" (the
-- default everywhere) defers to the tier above.
local function MouseTri(rec, field)
    if not rec then return nil end
    local v = Store.Resolve(rec, "mouse", field)
    if v == "on" then return true end
    if v == "off" then return false end
    return nil
end

-- An on / off mouse setting of an icon through its tiers; Settings last, on
-- while nothing is set there.
function Store.MouseOn(rec, field)
    local grp = rec.groupId and DB.records[rec.groupId] or nil
    local lid = rec.layoutId or (grp and grp.layoutId)
    local lay = lid and DB.records[lid] or nil
    local on = MouseTri(rec, field)
    if on == nil then on = MouseTri(grp, field) end
    if on == nil then on = MouseTri(lay, field) end
    if on == nil then on = Store.GetSetting(field) ~= false end
    return on
end

-- The tooltip through the same tiers: "on" (while you play), "edit" (only
-- while the options window is open) or "off"; the Settings pair last.
local function TipTier(rec)
    if not rec then return nil end
    local v = Store.Resolve(rec, "mouse", "showTooltip")
    if v == "on" or v == "off" or v == "edit" then return v end
    return nil
end
function Store.TipMode(rec)
    local grp = rec.groupId and DB.records[rec.groupId] or nil
    local lid = rec.layoutId or (grp and grp.layoutId)
    local lay = lid and DB.records[lid] or nil
    local m = TipTier(rec) or TipTier(grp) or TipTier(lay)
    if m then return m end
    if Store.GetSetting("showTooltips") == false then return "off" end
    if Store.GetSetting("tooltipsEditOnly") == true then return "edit" end
    return "on"
end

-- tips: a tooltip while you play
function Store.MouseFor(rec)
    return Store.TipMode(rec) == "on", Store.MouseOn(rec, "clickThrough")
end

-- Push model

-- Every push, save, reset and forget takes `fields`, the fields its sub-panel
-- shows, so a push never drags a neighbouring sub-panel's rows along (two
-- blocks can share one schema section: Background and Border both live in a
-- bar's `look`). nil means the whole section.
local function FieldList(sec, fields)
    if fields then return fields end
    local list = {}
    for field in pairs(sec.fields) do list[#list + 1] = field end
    return list
end

-- Copies this record's resolved `fields` of `section` onto every target they
-- apply to (by kind and mode; a field's pushWhen(target, rec) narrows it per
-- target). Returns how many targets took at least one.
-- What a push hands over for one field: nil for a `pushUnset` field nothing
-- sets here, so the copy keeps following its own bar as this one does.
local function PushValue(rec, section, field, def)
    if def.pushUnset then
        local own, lay, kind = Store.SavedTables(rec, section)
        if not ((own and own[field] ~= nil) or (lay and lay[field] ~= nil) or (kind and kind[field] ~= nil)) then
            return nil
        end
    end
    return Store.Resolve(rec, section, field)
end

local function PushInto(rec, section, targets, fields)
    local family = Store.FamilyOf(rec)
    local sec = Schema[family][section]
    if not (sec and sec.push) then return 0 end
    local list = FieldList(sec, fields)
    local touched = 0
    for _, target in ipairs(targets) do
        if target ~= rec and Store.FamilyOf(target) == family
            and Schema.Applies(nil, sec, Store.KindOf(target), target.barMode) then
            local hit = false
            for _, field in ipairs(list) do
                local def = sec.fields[field]
                if def and Schema.Applies(def, sec, Store.KindOf(target), target.barMode)
                    and (def.pushWhen == nil or def.pushWhen(target, rec) == true) then
                    Store.SetOverride(target, section, field, PushValue(rec, section, field, def))
                    hit = true
                end
            end
            if hit then touched = touched + 1 end
        end
    end
    if touched > 0 then Store.Dirty("style") end
    return touched
end

-- ... onto every record of the family (the [Push to All] button)
function Store.PushToAll(rec, section, fields)
    local targets = {}
    for _, target in pairs(DB.records) do targets[#targets + 1] = target end
    return PushInto(rec, section, targets, fields)
end

-- ... onto the given record ids only (the [Push to v] pick)
function Store.PushTo(rec, section, ids, fields)
    local targets = {}
    for _, id in ipairs(ids or {}) do
        local t = DB.records[id]
        if t then targets[#targets + 1] = t end
    end
    return PushInto(rec, section, targets, fields)
end

-- Saves this record's resolved `fields` (nil: the whole section) as the
-- defaults of its family and kind, through Store.SetDefaultValue: what makes
-- an item itself (noDefault) never goes, and every item that follows the old
-- default keeps it under `batch` until the player answers.
function Store.SaveAsDefault(rec, section, fields, batch)
    local family = Store.FamilyOf(rec)
    local sec = Schema[family] and Schema[family][section]
    local kind = Store.KindOf(rec)
    if not (sec and sec.push and kind) then return end
    for _, field in ipairs(FieldList(sec, fields)) do
        local def = sec.fields[field]
        if def and not def.noDefault and Schema.Applies(def, sec, kind) then
            Store.SetDefaultValue(family, kind, section, field, PushValue(rec, section, field, def), batch)
        end
    end
end

-- this record's `fields` back to the resolved defaults (a saved default
-- still applies; the addon default when there is none) - the [Reset] button
function Store.ResetSection(rec, section, fields)
    local o = rec.o[section]
    if not o then return false end
    local family = Store.FamilyOf(rec)
    local sec = Schema[family] and Schema[family][section]
    if not sec then return false end
    local changed = false
    for _, field in ipairs(FieldList(sec, fields)) do
        if o[field] ~= nil then
            o[field] = nil
            changed = true
        end
    end
    if next(o) == nil then rec.o[section] = nil end
    if changed then Store.Dirty("style", rec.id) end
    return changed
end

-- Drops the saved default for `fields`, so they read the shipped value again;
-- items that followed it keep it under `batch` until the player answers.
function Store.ForgetDefault(rec, section, fields, batch)
    local nd = DB.newDefaults[FamilyKey(rec)]
    local bucket = nd and nd[section]
    if not bucket then return false end
    local family, kind = Store.FamilyOf(rec), Store.KindOf(rec)
    local sec = Schema[family][section]
    if not (sec and kind) then return false end
    local changed = false
    for _, field in ipairs(FieldList(sec, fields)) do
        if bucket[field] ~= nil and Store.SetDefaultValue(family, kind, section, field, nil, batch) then
            changed = true
        end
    end
    return changed
end

-- True when any of these rows has a saved default (gates the Forget button).
function Store.HasDefault(rec, section, fields)
    local nd = DB.newDefaults[FamilyKey(rec)]
    local bucket = nd and nd[section]
    if not bucket then return false end
    local sec = Schema[Store.FamilyOf(rec)][section]
    if not sec then return false end
    for _, field in ipairs(FieldList(sec, fields)) do
        if bucket[field] ~= nil then return true end
    end
    return false
end

-- Defaults tier: the Defaults page (UI\AD_DefaultsOptions.lua) edits the saved
-- defaults of one family and kind through a proxy whose overrides are that
-- bucket, as the layout editor edits a layout. A change ASKS: every item it
-- would restyle gets its old value as its own (a pin) at once, and the pins
-- wait in a named batch until the player answers Change them too (they go) or
-- Only new (they stay). No answer is Only new.
do
    -- one local for the block's helpers and session state
    local DF = { TYPE = { icon = "icon", iconGroup = "group", bar = "bar" },
        batches = {}, proxies = {}, all = {}, tpl = {} }

    function DF.Copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = DF.Copy(x) end
        return t
    end

    function DF.Field(family, section, field)
        local sec = Schema[family] and Schema[family][section]
        return sec and sec.fields[field], sec
    end

    -- A kind's creation template as { [section] = { [field] = value } }, read
    -- off a blank record of the kind (no driver: a player castbar, no power).
    function Store.KindTemplate(family, kind)
        local key = family .. ":" .. tostring(kind)
        local t = DF.tpl[key]
        if t then return t end
        t = {}
        local function put(section, field, v)
            t[section] = t[section] or {}
            t[section][field] = v
        end
        if family == "icon" and Store.IconTemplate then
            Store.IconTemplate({ type = "icon", kind = kind, driver = {}, o = {}, c = {} }, put)
        elseif family == "bar" and Store.BarTemplate then
            local mode = (kind == "cooldown" or kind == "aura" or kind == "timer") and "duration" or nil
            Store.BarTemplate({ type = "bar", barKind = kind, barMode = mode, driver = {}, o = {}, c = {} }, put)
        end
        DF.tpl[key] = t
        return t
    end

    -- What a new item of the kind is born with: its creation template, the
    -- per-kind default, else the plain one.
    function Store.ArcDefault(family, kind, section, field)
        local def = DF.Field(family, section, field)
        if not def then return nil end
        local t = Store.KindTemplate(family, kind)[section]
        if t and t[field] ~= nil then return t[field] end
        if def.dk and kind and def.dk[kind] ~= nil then return def.dk[kind] end
        -- a field that follows another ships with no value of its own
        if def.like then return nil end
        return def.d
    end

    -- The saved default of a kind (nil: it reads the shipped value).
    function Store.DefaultValue(family, kind, section, field)
        local bucket = DB.newDefaults[family .. ":" .. tostring(kind)]
        local vals = bucket and bucket[section]
        if vals then return vals[field] end
    end

    -- A saved default that differs from the shipped value (an old Save as Default
    -- may hold one that equals it).
    function Store.DefaultChanged(family, kind, section, field)
        local v = Store.DefaultValue(family, kind, section, field)
        return v ~= nil and not SameValue(v, Store.ArcDefault(family, kind, section, field))
    end

    -- The proxy the page's rows read and write: Resolve walks it as an item
    -- with no layout, its overrides a read-only view of the bucket over the
    -- kind's creation template, so it reads what a new item gets.
    function Store.DefaultsProxy(family, kind)
        local t = DF.TYPE[family]
        if not (t and kind) then return nil end
        local key = family .. ":" .. kind
        local px = DF.proxies[key]
        if not px then
            px = { type = t, _adDefaults = true, _adFamily = family, _adKind = kind, _adBatch = key,
                driver = {}, c = {} }
            if t == "icon" then px.kind = kind elseif t == "group" then px.groupKind = kind else px.barKind = kind end
            local views = {}
            px.o = setmetatable({}, { __newindex = function() end, __index = function(_, section)
                local view = views[section]
                if not view then
                    view = setmetatable({}, { __newindex = function() end, __index = function(_, field)
                        local b = DB.newDefaults[key]
                        local vals = b and b[section]
                        if vals and vals[field] ~= nil then return vals[field] end
                        local tv = Store.KindTemplate(family, kind)[section]
                        if tv then return tv[field] end
                    end })
                    views[section] = view
                end
                return view
            end })
            DF.proxies[key] = px
        end
        return px
    end

    -- Several kinds at once (the "All bars" row): a row reads the first kind
    -- it applies to, and a write lands on every kind it applies to.
    function Store.DefaultsAllProxy(family, kinds)
        local t = DF.TYPE[family]
        if not (t and kinds and kinds[1]) then return nil end
        local sig = family .. "=" .. table.concat(kinds, ",")
        local px = DF.all[sig]
        if not px then
            px = { type = t, _adDefaults = true, _adFamily = family, _adKinds = kinds, _adBatch = "all:" .. family,
                driver = {}, c = {} }
            if t == "icon" then px.kind = kinds[1] elseif t == "group" then px.groupKind = kinds[1]
            else px.barKind = kinds[1] end
            local views = {}
            px.o = setmetatable({}, { __newindex = function() end, __index = function(_, section)
                local view = views[section]
                if not view then
                    view = setmetatable({}, { __newindex = function() end, __index = function(_, field)
                        local def, sec = DF.Field(family, section, field)
                        if not def then return nil end
                        for _, k in ipairs(kinds) do
                            if Schema.Applies(def, sec, k) then
                                return Store.Resolve(Store.DefaultsProxy(family, k), section, field)
                            end
                        end
                    end })
                    views[section] = view
                end
                return view
            end })
            DF.all[sig] = px
        end
        return px
    end

    -- The kinds of `kinds` a field applies to.
    function Store.DefaultKinds(family, kinds, section, field)
        local def, sec = DF.Field(family, section, field)
        local out = {}
        if not def then return out end
        for _, k in ipairs(kinds or {}) do
            if Schema.Applies(def, sec, k) then out[#out + 1] = k end
        end
        return out
    end

    -- Every item of a family and kind.
    function Store.DefaultsItems(family, kind)
        local key, out = family .. ":" .. kind, {}
        for _, r in pairs(DB.records) do
            if FamilyKey(r) == key then out[#out + 1] = r end
        end
        return out
    end

    function DF.Batch(name)
        if not name then return nil end
        local b = DF.batches[name]
        if not b then
            b = { pins = {}, pinned = {}, owned = {}, fields = {}, nFields = 0, kinds = {}, nKinds = 0 }
            DF.batches[name] = b
        end
        return b
    end

    -- a change counted once per batch, and its kind
    function DF.Count(b, key, fk)
        if not b then return end
        if not b.fields[fk] then
            b.fields[fk] = true
            b.nFields = b.nFields + 1
        end
        if not b.kinds[key] then
            b.kinds[key] = true
            b.nKinds = b.nKinds + 1
        end
    end

    -- "icon:<kind>", made once per kind (the lookup runs on every state write)
    DF.iconKey = setmetatable({}, { __index = function(t, kind)
        local v = "icon:" .. tostring(kind)
        t[kind] = v
        return v
    end })

    -- An icon kind's own looks on the Defaults page (Core\AD_OwnLooks.lua): a
    -- list in the kind's bucket, nil while none is saved (the shipped: none).
    function Store.DefaultOwnLooks(kind)
        if kind == nil then return nil end
        local b = DB.newDefaults[DF.iconKey[kind]]
        local l = b and b.ownLooks
        return type(l) == "table" and l or nil
    end

    -- Sets (nil or empty drops) the kind's own looks, as SetDefaultValue sets a
    -- value: each icon that read the old list through the defaults (no list of
    -- its own, none from its layout) keeps it as its own, filed under `batch`.
    -- True when it changed.
    function Store.SetDefaultOwnLooks(kind, list, batch)
        if not (kind and Schema.OWN_LOOK_STATES and Schema.OWN_LOOK_STATES[kind]) then return false end
        local key = DF.iconKey[kind]
        local old = Store.DefaultOwnLooks(kind)
        local new = (type(list) == "table" and #list > 0) and DF.Copy(list) or nil
        if Store.SameLooks(old, new) then return false end
        local followers = {}
        for _, r in pairs(DB.records) do
            if r.type == "icon" and r.kind == kind and r.ownLooks == nil then
                local _, src = Store.InheritedOwnLooks(r)
                if src ~= "layout" then followers[#followers + 1] = r end
            end
        end
        local bucket = DB.newDefaults[key]
        if new then
            bucket = bucket or {}
            DB.newDefaults[key] = bucket
            bucket.ownLooks = new
        elseif bucket then
            bucket.ownLooks = nil
            if next(bucket) == nil then DB.newDefaults[key] = nil end
        end
        local b = DF.Batch(batch)
        for _, r in ipairs(followers) do
            -- none before is pinned as an empty list: none, not "follow"
            r.ownLooks = DF.Copy(old) or {}
            if b then
                b.pins[#b.pins + 1] = { id = r.id, looks = true, v = DF.Copy(old) or {} }
                b.pinned[r.id] = true
            end
        end
        DF.Count(b, key, key .. "|ownLooks")
        Store.Dirty("style")
        return true
    end

    -- Sets (nil drops) one saved default of a kind: push sections only, never
    -- a noDefault field (only dropping an old one), stored only where it
    -- differs from the shipped value. Each item of the kind whose look it would
    -- change keeps its old value as its own, filed under `batch`. True when it
    -- changed. With `own` (a row of the Defaults page) the batch also pins the
    -- items that hold their own other value for the row, and the items that
    -- read other than the kind with nothing of their own (born before their
    -- kind's starting value), so Change them too reaches every item.
    function Store.SetDefaultValue(family, kind, section, field, value, batch, own)
        local def, sec = DF.Field(family, section, field)
        if not (def and sec.push and kind) then return false end
        if def.noDefault and value ~= nil then return false end
        local key = family .. ":" .. kind
        local bucket = DB.newDefaults[key]
        local old = bucket and bucket[section] and bucket[section][field]
        local new = value
        if new ~= nil and SameValue(new, Store.ArcDefault(family, kind, section, field)) then new = nil end
        local changed = not SameValue(old, new)
        if not (changed or own) then return false end
        -- what every item reads now; a value an item was born with (its
        -- template's) follows the kind while nothing is saved, so it lets go
        -- here and is pinned below like any follower (not where its layout
        -- sets the row: the layout's look wins there)
        local tv = Store.KindTemplate(family, kind)[section]
        tv = tv and tv[field]
        local recs, before = {}, {}
        for _, r in pairs(DB.records) do
            if FamilyKey(r) == key and Schema.Applies(def, sec, kind, r.barMode) then
                recs[#recs + 1] = r
                before[#recs] = Store.Resolve(r, section, field)
                local o, li = r.o[section], InhOf(r)
                li = li and li[section]
                if old == nil and tv ~= nil and o and SameValue(o[field], tv) and not (li and li[field] ~= nil) then
                    o[field] = nil
                    if next(o) == nil then r.o[section] = nil end
                end
            end
        end
        if not changed then
            -- nothing to store: only the own and unborn items below
        elseif new == nil then
            bucket[section][field] = nil
            if next(bucket[section]) == nil then bucket[section] = nil end
            if next(bucket) == nil then DB.newDefaults[key] = nil end
        else
            bucket = bucket or {}
            DB.newDefaults[key] = bucket
            bucket[section] = bucket[section] or {}
            bucket[section][field] = DF.Copy(new)
        end
        local b = DF.Batch(batch)
        -- what the page shows for the kind now
        local pageV = new
        if pageV == nil then pageV = Store.ArcDefault(family, kind, section, field) end
        local pinned = false
        for i, r in ipairs(recs) do
            local o, li = r.o[section], own and InhOf(r)
            li = li and li[section]
            local mine = o and o[field]
            local free = not (li and li[field] ~= nil)
            local pin
            if not SameValue(Store.Resolve(r, section, field), before[i]) then
                r.o[section] = r.o[section] or {}
                r.o[section][field] = DF.Copy(before[i])
                pin = { v = DF.Copy(before[i]) }
            elseif own and free and mine ~= nil and not SameValue(mine, pageV) then
                pin = { v = DF.Copy(mine), own = true }
            elseif own and free and mine == nil and tv ~= nil and def.dyn == nil
                and not SameValue(before[i], pageV) then
                -- born before its kind's starting value: pinned as it reads now
                r.o[section] = r.o[section] or {}
                r.o[section][field] = DF.Copy(before[i])
                pin = { v = DF.Copy(before[i]) }
            end
            if pin then
                pinned = true
                if b then
                    pin.id, pin.section, pin.field = r.id, section, field
                    pin.family, pin.kind, pin.tv = family, kind, tv
                    b.pins[#b.pins + 1] = pin
                    b.pinned[r.id] = true
                    if pin.own then b.owned[r.id] = true end
                end
            end
        end
        if not (changed or pinned) then return false end
        if b then
            local fk = key .. "|" .. section .. "." .. field
            if not b.fields[fk] then
                b.fields[fk] = true
                b.nFields = b.nFields + 1
            end
            if not b.kinds[key] then
                b.kinds[key] = true
                b.nKinds = b.nKinds + 1
            end
        end
        Store.Dirty("style")
        return true
    end

    -- An All row's write: every kind of `kinds` the field applies to.
    function Store.SetDefaultAll(family, kinds, section, field, value, batch, own)
        local n = 0
        for _, k in ipairs(Store.DefaultKinds(family, kinds, section, field)) do
            if Store.SetDefaultValue(family, k, section, field, DF.Copy(value), batch, own) then n = n + 1 end
        end
        return n
    end

    -- What a batch waits on: { changes, items, own, kinds }, nil when nothing
    -- does (a batch that pinned no item is done at once). `own`: how many of
    -- the items hold their own value for a changed row.
    function Store.DefaultsPending(name)
        local b = name and DF.batches[name]
        if not b then return nil end
        local items, own = 0, 0
        for id in pairs(b.pinned) do
            if DB.records[id] then
                items = items + 1
                if b.owned[id] then own = own + 1 end
            end
        end
        if items == 0 then
            DF.batches[name] = nil
            return nil
        end
        return { changes = b.nFields, items = items, own = own, kinds = b.nKinds }
    end

    -- The answer: follow (Change them too) drops every pin the item still
    -- holds as it was; Only new keeps them, minus any the new default made
    -- equal to what the item reads anyway.
    function Store.AnswerDefaults(name, follow)
        local b = name and DF.batches[name]
        DF.batches[name] = nil
        if not b then return 0 end
        local n = 0
        for _, p in ipairs(b.pins) do
            local r = DB.records[p.id]
            local o = (r and not p.looks) and r.o[p.section] or nil
            local cur = o and o[p.field]
            -- an own-looks pin: the list the icon was given, while it still holds it
            local lc = (p.looks and r) and r.ownLooks or nil
            if lc ~= nil and Store.SameLooks(lc, p.v) then
                r.ownLooks = nil
                if not follow and not Store.SameLooks((Store.InheritedOwnLooks(r)), lc) then
                    r.ownLooks = lc
                else
                    n = n + 1
                end
            elseif cur ~= nil and SameValue(cur, p.v) then
                o[p.field] = nil
                if not follow and not SameValue(Store.Resolve(r, p.section, p.field), cur) then
                    o[p.field] = cur
                else
                    n = n + 1
                    -- nothing saved now: it follows the kind as born (its template's value)
                    if follow and p.tv ~= nil and Store.DefaultValue(p.family, p.kind, p.section, p.field) == nil then
                        o[p.field] = DF.Copy(p.tv)
                    end
                end
                if next(o) == nil then r.o[p.section] = nil end
            end
        end
        if n > 0 then Store.Dirty("style") end
        return n
    end

    -- The saved defaults of a kind that differ from the shipped value, as
    -- { section, field } pairs.
    function Store.DefaultsChanged(family, kind)
        local out = {}
        local bucket = DB.newDefaults[family .. ":" .. tostring(kind)]
        for section, vals in pairs(bucket or {}) do
            if type(vals) == "table" then
                for field in pairs(vals) do
                    if DF.Field(family, section, field) and Store.DefaultChanged(family, kind, section, field) then
                        out[#out + 1] = { section, field }
                    end
                end
            end
        end
        -- an icon kind's own looks count as one (the shipped value is none)
        if family == "icon" and Store.DefaultOwnLooks(kind) then out[#out + 1] = { Store.OWN_LOOKS_PART } end
        return out
    end

    -- Every saved default of a kind back to the shipped value (asks through
    -- `batch`); an icon kind's own looks too, with no parts or the own-looks part.
    function Store.ResetDefaults(family, kind, parts, batch)
        local n = 0
        local bucket = DB.newDefaults[family .. ":" .. tostring(kind)]
        if not bucket then return 0 end
        local list, looks = {}, parts == nil
        if parts then
            for _, p in ipairs(parts) do
                if p.section == Store.OWN_LOOKS_PART then
                    looks = true
                else
                    for _, f in ipairs(p.fields) do list[#list + 1] = { p.section, f } end
                end
            end
        else
            for section, vals in pairs(bucket) do
                if section ~= Store.OWN_LOOKS_PART then
                    for field in pairs(type(vals) == "table" and vals or {}) do list[#list + 1] = { section, field } end
                end
            end
        end
        for _, e in ipairs(list) do
            if Store.SetDefaultValue(family, kind, e[1], e[2], nil, batch) then n = n + 1 end
        end
        if looks and family == "icon" and Store.SetDefaultOwnLooks(kind, nil, batch) then n = n + 1 end
        return n
    end

    -- A page's rows of one kind onto other kinds, each where the row applies
    -- and is not what makes an item itself. Returns how many kinds took one.
    function Store.CopyDefaults(family, from, targets, parts, batch)
        local src = Store.DefaultsProxy(family, from)
        local took = 0
        for _, k in ipairs(targets or {}) do
            local hit = false
            if k ~= from then
                for _, p in ipairs(parts or {}) do
                    if p.section == Store.OWN_LOOKS_PART then
                        -- the looks whose state the kind has; none of them: the kind keeps its own
                        local have = family == "icon" and Store.DefaultOwnLooks(from)
                        local l = have and Store.CleanLookList(k, DF.Copy(have))
                        if family == "icon" and Schema.OWN_LOOK_STATES[k] and (not have or (l and #l > 0)) then
                            Store.SetDefaultOwnLooks(k, l, batch)
                            hit = true
                        end
                    end
                    for _, f in ipairs(p.fields) do
                        local def, sec = DF.Field(family, p.section, f)
                        if def and sec.push and not def.noDefault and Schema.Applies(def, sec, k) then
                            Store.SetDefaultValue(family, k, p.section, f, Store.Resolve(src, p.section, f), batch)
                            hit = true
                        end
                    end
                end
            end
            if hit then took = took + 1 end
        end
        return took
    end

    -- The items of a kind holding their own value for a row of `parts` that
    -- reads the default (its layout does not set it). A value the item was
    -- born with (its template's) counts as following while nothing is saved:
    -- it shows what the page shows. Make them follow drops exactly those values.
    function DF.OwnWalk(family, kind, parts, drop)
        local n = 0
        local tpl = Store.KindTemplate(family, kind)
        for _, r in ipairs(Store.DefaultsItems(family, kind)) do
            local inh, hit = InhOf(r), false
            for _, p in ipairs(parts or {}) do
                -- an icon's own list where its layout hands it none
                if p.section == Store.OWN_LOOKS_PART and family == "icon" and r.ownLooks ~= nil
                    and select(2, Store.InheritedOwnLooks(r)) ~= "layout" then
                    hit = true
                    if drop then r.ownLooks = nil end
                end
                local o = r.o[p.section]
                local li = inh and inh[p.section]
                local tv = tpl[p.section]
                for _, f in ipairs(p.fields) do
                    local def, sec = DF.Field(family, p.section, f)
                    local born = tv and tv[f] ~= nil and o and SameValue(o[f], tv[f])
                        and Store.DefaultValue(family, kind, p.section, f) == nil
                    if o and o[f] ~= nil and def and Schema.Applies(def, sec, kind, r.barMode)
                        and not (li and li[f] ~= nil) and not born then
                        hit = true
                        if drop then
                            -- with nothing saved it follows the kind as born
                            local bornV = tv and tv[f]
                            if bornV ~= nil and Store.DefaultValue(family, kind, p.section, f) == nil then
                                o[f] = DF.Copy(bornV)
                            else
                                o[f] = nil
                            end
                        end
                    end
                end
                if drop and o and next(o) == nil then r.o[p.section] = nil end
            end
            if hit then n = n + 1 end
        end
        if drop and n > 0 then Store.Dirty("style") end
        return n
    end
    function Store.DefaultsOwnCount(family, kind, parts) return DF.OwnWalk(family, kind, parts, false) end
    function Store.DefaultsFollow(family, kind, parts) return DF.OwnWalk(family, kind, parts, true) end
end

-- Layout tier: writing, counting, resetting

-- What every item of `family` falls back to without a layout value, when that
-- is one value for all of them (no per-kind default, no saved default for any
-- kind). Storing exactly that changes nothing, so it stays unstored.
local function LayoutBase(family, section, field, def)
    if def.dk or def.du then return nil, false end
    for key, bucket in pairs(DB.newDefaults) do
        if key == family or key:sub(1, #family + 1) == family .. ":" then
            local b = bucket[section]
            if b and b[field] ~= nil then return nil, false end
        end
    end
    return def.d, true
end

-- Sets (nil drops) one look the layout hands to everything inside it; only
-- fields that inherit. Restyles every item of the layout.
function Store.SetLayoutValue(layout, family, section, field, value)
    if not (layout and layout.type == "layout" and LAYOUT_FAMILIES[family]) then return false end
    local sec = Schema[family] and Schema[family][section]
    local def = sec and sec.fields[field]
    if not (def and Schema.Inherits(def, sec)) then return false end
    -- the family table is never pruned here: the editor's proxy reads it
    layout.inh = layout.inh or {}
    layout.inh[family] = layout.inh[family] or {}
    local fi = layout.inh[family]
    local vals = fi[section] or {}
    local old = vals[field]
    local base, uniform = LayoutBase(family, section, field, def)
    if value == nil or (uniform and value == base) then
        vals[field] = nil
    else
        vals[field] = value
    end
    fi[section] = (next(vals) ~= nil) and vals or nil
    if old ~= vals[field] then
        Store.Dirty("style")
        -- the panel offers it to items that keep their own (UI\AD_LayoutFollow.lua)
        Events.Fire("AD_LAYOUT_LOOK", layout.id, family, section, field)
    end
    return true
end

function Store.LayoutValue(layout, family, section, field)
    local fi = layout and layout.inh and layout.inh[family]
    local vals = fi and fi[section]
    if vals then return vals[field] end
end

-- Editor proxy: a stand-in record whose overrides are the layout's values for
-- one family, so the item editors' generic rows can edit a layout (SetOverride
-- routes its writes here). .o re-points on every call, so a Normalize that
-- pruned the table never leaves a stale one behind.
local proxies = setmetatable({}, { __mode = "k" })
function Store.LayoutProxy(layout, family)
    if not (layout and layout.type == "layout" and LAYOUT_FAMILIES[family]) then return nil end
    layout.inh = layout.inh or {}
    layout.inh[family] = layout.inh[family] or {}
    local byFam = proxies[layout]
    if not byFam then
        byFam = {}
        proxies[layout] = byFam
    end
    local px = byFam[family]
    if not px then
        px = { type = TYPE_OF_FAMILY[family], _adLayoutTier = true, _adLayout = layout,
            _adFamily = family, c = {} }
        byFam[family] = px
    end
    px.o = layout.inh[family]
    return px
end

-- Editor proxy for several records at once (UI\AD_MultiSelect.lua's Edit
-- together): reads are the first record's, a write lands on every record the
-- field applies to (SetOverride). One table, its fields re-pointed on every
-- call, so the rows' ctx() allocates nothing. applies(rec, section, field,
-- def): the caller's row test; without one, the schema's kind gate.
local multiProxy = { _adMulti = true }
function Store.MultiProxy(ids, applies)
    local first = ids and DB.records[ids[1]]
    if not first then return nil end
    local px = multiProxy
    px._adIds, px._adApplies = ids, applies
    px.type, px.kind, px.barKind, px.barMode = first.type, first.kind, first.barKind, first.barMode
    px.groupKind, px.layoutId, px.groupId = first.groupKind, first.layoutId, first.groupId
    px.o, px.c, px.driver = first.o, first.c, first.driver
    return px
end

-- Whether record `r` takes a write of `field` made through a multi proxy.
function Store.MultiTakes(px, r, section, field)
    if Store.FamilyOf(r) ~= Store.FamilyOf(px) then return false end
    local fam = Schema[Store.FamilyOf(r)]
    local sec = fam and fam[section]
    local def = sec and sec.fields[field]
    if not def then return false end
    if px._adApplies then return px._adApplies(r, section, field, def) == true end
    return Schema.Applies(def, sec, Store.KindOf(r), r.barMode)
end

-- Editor proxy for one type's full look on a group showing every aura: an
-- aura icon of the group whose overrides are that type's (g.fullLooks[key]),
-- so the icon rows edit it and every value it leaves alone reads the
-- group's layout, then the defaults, as the group's own buttons do.
-- SetOverride routes its writes to SetTypeLookValue. Like the runtime's look
-- record it has no holder and no lane (_adNoHolder: DriverAura's gates).
local typeProxies = setmetatable({}, { __mode = "k" })
local NO_LOOK = setmetatable({}, { __newindex = function() end })
function Store.TypeLookProxy(g, key)
    if not (g and g.type == "group" and g.id and DB.records[g.id] == g and Schema.TYPE_KEYS[key]) then
        return nil
    end
    local byKey = typeProxies[g]
    if not byKey then
        byKey = {}
        typeProxies[g] = byKey
    end
    local px = byKey[key]
    if not px then
        px = { type = "icon", kind = "aura", _adTypeLook = true, _adNoHolder = true, _adGroup = g, _adType = key,
            c = {}, driver = {} }
        byKey[key] = px
    end
    px.groupId = g.id
    px.o = (g.fullLooks and g.fullLooks[key]) or NO_LOOK
    local unit, harmful = Schema.UnitAuraShape(g)
    px.driver.unit, px.driver.auraType = unit, harmful and "debuff" or "buff"
    return px
end

-- A write to a type's full look, kept only where it differs from what the
-- type reads without it; a field the look may not carry is refused.
function Store.SetTypeLookValue(g, key, section, field, value)
    local allow = Schema.TYPE_FULL_FIELDS[section]
    local px = Store.TypeLookProxy(g, key)
    if not (px and allow and allow[field]) then return false end
    px.o = NO_LOOK
    local base = Store.Resolve(px, section, field)
    local fl = g.fullLooks or {}
    local set = fl[key] or {}
    local s = set[section] or {}
    local old = s[field]
    if value == nil or value == base then s[field] = nil else s[field] = value end
    set[section] = (next(s) ~= nil) and s or nil
    fl[key] = (next(set) ~= nil) and set or nil
    g.fullLooks = (next(fl) ~= nil) and fl or nil
    px.o = (g.fullLooks and g.fullLooks[key]) or NO_LOOK
    if old ~= s[field] then Store.Dirty("style", g.id) end
    return true
end

-- Drops one type's full look (its Reset).
function Store.ClearTypeLook(g, key)
    local fl = g and g.fullLooks
    if not (fl and fl[key]) then return end
    fl[key] = nil
    if next(fl) == nil then g.fullLooks = nil end
    Store.Dirty("style", g.id)
end

-- the rows of `fields` (nil = the whole section) the layout sets
local function LayoutSetFields(layout, family, section, fields)
    local out = {}
    local sec = Schema[family] and Schema[family][section]
    local fi = layout and layout.inh and layout.inh[family]
    local vals = sec and fi and fi[section]
    if not vals then return out, sec end
    for _, f in ipairs(FieldList(sec, fields)) do
        if vals[f] ~= nil then out[#out + 1] = f end
    end
    return out, sec
end

-- Every item of `family` that follows `layout`, grouped icons included.
function Store.LayoutItems(layout, family)
    local out = {}
    if not (layout and layout.type == "layout") then return out end
    local groups, freeIcons, bars = Store.ChildrenOf(layout)
    if family == "icon" then
        for _, ic in ipairs(freeIcons) do out[#out + 1] = ic end
        for _, g in ipairs(groups) do
            for _, ic in ipairs(Store.IconsOf(g)) do out[#out + 1] = ic end
        end
    elseif family == "iconGroup" then
        for _, g in ipairs(groups) do out[#out + 1] = g end
    elseif family == "bar" then
        for _, b in ipairs(bars) do out[#out + 1] = b end
    end
    return out
end

function Store.LayoutSetCount(layout, family, section, fields)
    return #(LayoutSetFields(layout, family, section, fields))
end

-- For the count warning: how many of the layout's items keep their own value
-- for a row the layout sets, so they do not follow it.
function Store.LayoutOwnCount(layout, family, section, fields)
    local list, sec = LayoutSetFields(layout, family, section, fields)
    if #list == 0 then return 0 end
    local n = 0
    for _, item in ipairs(Store.LayoutItems(layout, family)) do
        local o = item.o[section]
        if o then
            for _, fld in ipairs(list) do
                if o[fld] ~= nil and Schema.Applies(sec.fields[fld], sec, Store.KindOf(item), item.barMode) then
                    n = n + 1
                    break
                end
            end
        end
    end
    return n
end

-- The items themselves, for one row the layout sets (the look popup names
-- how many and which row).
function Store.LayoutOwners(layout, family, section, field)
    local list, sec = LayoutSetFields(layout, family, section, { field })
    local out = {}
    if #list == 0 then return out end
    for _, item in ipairs(Store.LayoutItems(layout, family)) do
        local o = item.o[section]
        if o and o[field] ~= nil and Schema.Applies(sec.fields[field], sec, Store.KindOf(item), item.barMode) then
            out[#out + 1] = item
        end
    end
    return out
end

-- ... and make them follow: drop their own values for the rows the layout
-- sets. Returns how many items changed.
function Store.FollowLayout(layout, family, section, fields)
    local list = LayoutSetFields(layout, family, section, fields)
    if #list == 0 then return 0 end
    local n = 0
    for _, item in ipairs(Store.LayoutItems(layout, family)) do
        local o = item.o[section]
        if o then
            local hit = false
            for _, fld in ipairs(list) do
                if o[fld] ~= nil then
                    o[fld] = nil
                    hit = true
                end
            end
            if next(o) == nil then item.o[section] = nil end
            if hit then n = n + 1 end
        end
    end
    if n > 0 then Store.Dirty("style") end
    return n
end

-- the layout stops setting these rows (its items fall back to their own
-- defaults). Returns true when anything was set.
function Store.ClearLayoutValues(layout, family, section, fields)
    local list = LayoutSetFields(layout, family, section, fields)
    if #list == 0 then return false end
    local vals = layout.inh[family][section]
    for _, fld in ipairs(list) do vals[fld] = nil end
    if next(vals) == nil then layout.inh[family][section] = nil end
    Store.Dirty("style")
    return true
end

-- An item's view: its layout, how many of these rows (that apply to it) the
-- layout sets, and how many of those the item changes here.
function Store.LayoutStatus(rec, section, fields)
    local lay = Store.LayoutOf(rec)
    if not lay then return nil, 0, 0 end
    local family = Store.FamilyOf(rec)
    local list, sec = LayoutSetFields(lay, family, section, fields)
    local o = rec.o[section]
    local setN, ownN = 0, 0
    for _, fld in ipairs(list) do
        if Schema.Applies(sec.fields[fld], sec, Store.KindOf(rec), rec.barMode) then
            setN = setN + 1
            if o and o[fld] ~= nil then ownN = ownN + 1 end
        end
    end
    return lay, setN, ownN
end

-- the item's "Reset to layout": drop its own values for the rows its layout
-- sets (a row the layout leaves alone keeps the item's value)
function Store.ResetToLayout(rec, section, fields)
    local lay = Store.LayoutOf(rec)
    local o = rec and rec.o[section]
    if not (lay and o) then return false end
    local list = LayoutSetFields(lay, Store.FamilyOf(rec), section, fields)
    local changed = false
    for _, fld in ipairs(list) do
        if o[fld] ~= nil then
            o[fld] = nil
            changed = true
        end
    end
    if next(o) == nil then rec.o[section] = nil end
    if changed then Store.Dirty("style", rec.id) end
    return changed
end

-- Load conditions (the sharing model)

-- A required node is met when taken and, when the record names a choice, when
-- that entry is the active one. Negated, the same test serves the excluded set.
local function TalentMet(c, cat, nodeID)
    if not cat.IsTaken(nodeID) then return false end
    local want = c.talentEntry and c.talentEntry[nodeID]
    if want and cat.ActiveEntry then return cat.ActiveEntry(nodeID) == want end
    return true
end

-- A pick made in a talent picker carries the class it was made for
-- (c.talentClass) and, on retail, the spec of a spec or hero tree node
-- (c.talentSpec): it counts only there. An untagged pick counts everywhere.
local function TalentCounts(c, nodeID)
    local tc = c.talentClass and c.talentClass[nodeID]
    if tc ~= nil and tc ~= ClassTag() then return false end
    local ts = c.talentSpec and c.talentSpec[nodeID]
    if ts ~= nil and not Specless() and ts ~= Store.CurSpecID() then return false end
    return true
end

-- Known-spell gates: "Only load once learned" (driver.onlyKnown, a Tracking
-- toggle) and the Known Spell rule (c.knownMode / knownSpell / knownRank, Load
-- Conditions). One spellbook read: true / false, or nil when the answer is
-- secret. The spellbook API carries no secret return on either client; the
-- pet's book counts too.
local function BookHas(id)
    local function Answer(v)
        if issecretvalue and issecretvalue(v) then return nil end
        return v == true
    end
    local SB = C_SpellBook
    if not (SB and SB.IsSpellKnown) then
        if IsPlayerSpell then return Answer(IsPlayerSpell(id)) end
        return true
    end
    local bank = Enum and Enum.SpellBookSpellBank
    local a = Answer(SB.IsSpellKnown(id, bank and bank.Player))
    if a ~= false then return a end
    if SB.IsSpellInSpellBook then
        a = Answer(SB.IsSpellInSpellBook(id, bank and bank.Player, true))
        if a ~= false then return a end
    end
    if bank and bank.Pet then return Answer(SB.IsSpellKnown(id, bank.Pet)) end
    return false
end
Store.BookHas = BookHas

local function PlainNum(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == "number" and v or nil
end

-- A game frame's yes / no (IsShown, IsVisible, IsForbidden) can be secret in
-- combat and a boolean test on it throws: a secret reads as `ifSecret`.
function Store.PlainBool(v, ifSecret)
    if issecretvalue and issecretvalue(v) then return ifSecret == true end
    return v == true
end

-- ONE RESOLVE PER QUESTION. Every ID handed to the game goes through the
-- entry point for its question, so no reader can drift onto an ID the others
-- left (skill arcdisplay-drivers; tools\spell_resolve_audit.lua checks it):
-- a spell's live state or face: Store.TrackedSpellID / Store.RecordSpellID;
-- an aura's IDs: DriverAura.TrackedIDs / IncludeMap; a spell the game reports
-- against a tracked one: Store.SpellMatch (SeenKeys / WantKeys for lookups);
-- the spellbook: Store.KnowsSpell.

-- a spell's override now, else the spell itself
local function OverrideOf(id)
    local CS = C_Spell
    local ov = CS and CS.GetOverrideSpell and PlainNum(CS.GetOverrideSpell(id))
    if ov and ov > 0 then return ov end
    return id
end

-- Names are spell data: kept once read plain.
Store.spellNameOf = {}
local function NameOf(id)
    local nm = Store.spellNameOf[id]
    if nm == nil then
        local CS = C_Spell
        nm = CS and CS.GetSpellName and CS.GetSpellName(id)
        if (issecretvalue and issecretvalue(nm)) or type(nm) ~= "string" or nm == "" then return nil end
        Store.spellNameOf[id] = nm
    end
    return nm
end

-- the base form of an override form now, nil for none
local function BaseOf(id)
    local CS = C_Spell
    local b = CS and CS.GetBaseSpell and PlainNum(CS.GetBaseSpell(id))
    if b and b > 0 and b ~= id then return b end
    return nil
end

-- A spell standing in for another under its own name (Thunder Blast over
-- Thunder Clap), or one the book does not hold. `typed` = the spell its icon is
-- set to. Its number on the game's button is how many casts are left, not
-- charges. A talent's upgrade of the same name is no stand-in.
function Store.StandsIn(sid, typed)
    sid = PlainNum(sid)
    if not sid then return false end
    local nm = NameOf(sid)
    local function Other(id)
        local o = id and id ~= sid and NameOf(id)
        return nm ~= nil and o and o ~= nm
    end
    if Other(PlainNum(typed)) or Other(BaseOf(sid)) then return true end
    return BookHas(sid) == false
end

-- The matcher's copy: a base form moves only with the spec or talents, so it
-- is kept until SPELLS_CHANGED or a talent event (a cast loop reads none).
Store.baseOf = {}
local function MatchBase(id)
    local b = Store.baseOf[id]
    if b == nil then
        local CS = C_Spell
        local v = CS and CS.GetBaseSpell and CS.GetBaseSpell(id)
        if issecretvalue and issecretvalue(v) then return nil end
        b = (type(v) == "number" and v > 0 and v ~= id) and v or false
        Store.baseOf[id] = b
    end
    return b or nil
end
do
    local function Forget() Store.baseOf = {} end
    local EU = C_EventUtils
    for _, e in ipairs({ "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
        if not (EU and EU.IsEventValid) or EU.IsEventValid(e) == true then Events.On(e, "adstore_base", Forget) end
    end
end

-- the rank the spell's own name finds (on ranked realms, the one you know)
local function RankByName(sid)
    local CS = C_Spell
    if not (CS and CS.GetSpellIDForSpellIdentifier) then return nil end
    local nm = NameOf(sid)
    if not nm then return nil end
    local rid = PlainNum(CS.GetSpellIDForSpellIdentifier(nm))
    if rid and rid > 0 then return rid end
    return nil
end

-- Whether the player knows a spell: true / false, or nil when it cannot be
-- told (a secret or malformed ID, a secret read never answered before), which
-- never gates. On ranked realms any rank counts, found by its name, unless
-- `exact` (this rank: this spell ID); a replacement form counts through its
-- base. The last answer per spell is kept: a secret read reuses it, and
-- Store.KnownChanged compares with it.
Store.knownSeen, Store.knownExactSeen = {}, {}
function Store.KnowsSpell(sid, exact)
    sid = PlainNum(sid)
    if not sid then return nil end
    local known = BookHas(sid)
    if known == false and not exact then
        if NS.IsForever == true then
            local rid = RankByName(sid)
            if rid and rid ~= sid then known = BookHas(rid) end
        end
        if known == false then
            local base = BaseOf(sid)
            if base then known = BookHas(base) end
        end
        -- a spell a talent replaced counts through its replacement
        if known == false then
            local ov = OverrideOf(sid)
            if ov ~= sid then known = BookHas(ov) end
        end
    end
    local seen = exact and Store.knownExactSeen or Store.knownSeen
    if known == nil then return seen[sid] end
    seen[sid] = known
    return known
end

-- Whether the Cooldown Manager lists one of its entries (a cooldown ID) as
-- learned, as it decides what it shows: true, false, or nil while the game
-- can't say (the last plain answer then stands, and none never gates).
Store.cdmKnownSeen = {}
function Store.CdmKnown(id)
    id = PlainNum(id)
    if not id then return nil end
    local CV = C_CooldownViewer
    local info = CV and CV.GetCooldownViewerCooldownInfo and CV.GetCooldownViewerCooldownInfo(id)
    local k
    if type(info) == "table" then k = info.isKnown end
    if issecretvalue and issecretvalue(k) then k = nil end
    if type(k) ~= "boolean" then return Store.cdmKnownSeen[id] end
    Store.cdmKnownSeen[id] = k
    return k
end

-- SPELLS_CHANGED (AD_Conditions): true when a spell some record waits on has a
-- new answer, so the load pass runs again. Re-reading refreshes the answers.
function Store.KnownChanged()
    local changed = false
    for id, was in pairs(Store.cdmKnownSeen) do
        if Store.CdmKnown(id) ~= was then changed = true end
    end
    for sid, was in pairs(Store.knownSeen) do
        if Store.KnowsSpell(sid) ~= was then changed = true end
    end
    for sid, was in pairs(Store.knownExactSeen) do
        if Store.KnowsSpell(sid, true) ~= was then changed = true end
    end
    return changed
end

-- Auto rank (a spell followed by name to the rank you know): on by default
-- on Forever, where ranks exist, so only off (false) is stored. A true saved
-- before keeps working anywhere.
-- One spell's own Tracking settings on an icon with several spells
-- (driver.spellOpts[sid]); a setting it does not hold is the icon's own field.
Store.SPELL_OPT_FIELDS = { noOverride = "ignoreSpellOverride", learned = "onlyKnown", exact = "knownExact",
    autoRank = "autoRank" }
local function PerSpell(d, sid)
    local t = type(d) == "table" and d.spellOpts
    sid = tonumber(sid)
    return (type(t) == "table" and sid) and t[sid] or nil
end
function Store.SpellOpt(d, sid, key)
    if type(d) ~= "table" then return nil end
    local p = PerSpell(d, sid)
    if p and p[key] ~= nil then return p[key] end
    return d[Store.SPELL_OPT_FIELDS[key]]
end
-- A one-spell icon writes its own field; with more spells, the spell's entry
-- (cleared when it matches the icon's own).
function Store.SetSpellOpt(d, sid, key, v)
    if type(d) ~= "table" or not Store.SPELL_OPT_FIELDS[key] then return end
    sid = tonumber(sid)
    local field = Store.SPELL_OPT_FIELDS[key]
    if not (sid and Store.HasSpellAlts(d)) then
        d[field] = v
        if sid and type(d.spellOpts) == "table" and d.spellOpts[sid] then d.spellOpts[sid][key] = nil end
        return
    end
    d.spellOpts = type(d.spellOpts) == "table" and d.spellOpts or {}
    local p = d.spellOpts[sid] or {}
    -- an entry holds a plain on or off; auto rank is on unless off
    local function On(x) if key == "autoRank" then return x ~= false end return x == true end
    if On(v) == On(d[field]) then p[key] = nil else p[key] = On(v) end
    d.spellOpts[sid] = next(p) and p or nil
    if not next(d.spellOpts) then d.spellOpts = nil end
end

function Store.AutoRankOn(d, sid)
    if type(d) ~= "table" then return false end
    local v = Store.SpellOpt(d, sid, "autoRank")
    if v == false then return false end
    return v == true or NS.IsForever == true
end

-- Whether the book shows a spell; a replaced spell's slot is hidden. nil
-- when it cannot be asked.
local function OnBookPage(id)
    local SB = C_SpellBook
    if not (SB and SB.FindSpellBookSlotForSpell) then return nil end
    local slot = SB.FindSpellBookSlotForSpell(id)
    if issecretvalue and issecretvalue(slot) then return nil end
    return slot ~= nil
end

-- On ranked realms a talent can replace a spell under a new ID (Vanguard's
-- Charge) while the name still finds an old rank. The client answers nothing
-- for a spell you do not know (range reads nil), so the rank by name yields
-- to the typed spell's own resolve when that rank is unknown, or when the
-- typed spell is known and replaced right now: overridden, itself a
-- replacement form, or on the book's page where that rank is not.
local function RankReplaced(sid, own, rid)
    if BookHas(rid) == false then return true end
    if BookHas(own) ~= true then return false end
    if own ~= sid then return true end
    if BaseOf(sid) then return true end
    return OnBookPage(rid) == false and OnBookPage(own) == true
end

-- The one spell ID every reader of a tracked spell hands the game (cooldown,
-- charges, range, usability, art, tooltip, keybind, label): `follow` (Auto
-- rank) = the rank you know, found by the spell's own name; then its override
-- unless `noOverride`. nil for no spell. Nothing is cached: an override can
-- move without SPELLS_CHANGED.
function Store.TrackedSpellID(sid, follow, noOverride)
    sid = PlainNum(sid)
    if not sid or sid <= 0 then return nil end
    local own = noOverride and sid or OverrideOf(sid)
    local rid = follow and RankByName(sid) or nil
    if not rid or rid == sid then return own end
    local rank = noOverride and rid or OverrideOf(rid)
    -- retail has no ranks: the name's answer stands as it always did
    if NS.IsForever ~= true or rank == own or rank ~= rid then return rank end
    if RankReplaced(sid, own, rid) then return own end
    return rank
end

-- A spell icon with more spells (driver.spellAlts, after driver.spellID)
-- shows one at a time: the last of them cast (Store.PickSpell, from the
-- cooldown driver's cast event), else the first one known. The pick is
-- runtime only, keyed by the driver table, and goes when that spell does.
local spellPick = setmetatable({}, { __mode = "k" })

-- its spells in order: spellID, then the others
function Store.SpellChoices(d)
    local out = {}
    if type(d) ~= "table" then return out end
    local first = tonumber(d.spellID)
    local seen = {}
    if first then
        out[1] = first
        seen[first] = true
    end
    if type(d.spellAlts) == "table" then
        for _, v in ipairs(d.spellAlts) do
            v = tonumber(v)
            if v and not seen[v] then
                seen[v] = true
                out[#out + 1] = v
            end
        end
    end
    return out
end

function Store.HasSpellAlts(d)
    return type(d) == "table" and type(d.spellAlts) == "table" and #d.spellAlts > 0
end

-- the spell the icon shows now (its own ID on a one-spell icon)
function Store.ShownSpell(d)
    if type(d) ~= "table" then return nil end
    if not Store.HasSpellAlts(d) then return d.spellID end
    local choices = Store.SpellChoices(d)
    local pk = spellPick[d]
    if pk and Store.KnowsSpell(pk) ~= false then
        -- only while it is still one of its spells
        for _, id in ipairs(choices) do
            if id == pk then return pk end
        end
    end
    for _, id in ipairs(choices) do
        if Store.KnowsSpell(id) == true then return id end
    end
    return d.spellID
end

function Store.PickSpell(d, id)
    if type(d) == "table" then spellPick[d] = tonumber(id) end
end

-- A record's spell as the game is asked about it now, with the record's own
-- Auto rank and Ignore override switches (`d` = its driver; `sid` another
-- spell of the same record, default the one it shows). No record: a typed
-- spell follows the rank you know on ranked realms, as a record does by default.
function Store.RecordSpellID(d, sid)
    if type(d) ~= "table" then d = nil end
    sid = sid or (d and Store.ShownSpell(d))
    -- a typed box can leave the number as text
    if type(sid) == "string" then sid = tonumber(sid) end
    if d then return Store.TrackedSpellID(sid, Store.AutoRankOn(d, sid), Store.SpellOpt(d, sid, "noOverride") == true) end
    return Store.TrackedSpellID(sid, NS.IsForever == true, false)
end

-- The form replacing a record's pinned spell right now (Ignore override on,
-- an override in effect: Shimmer for Blink), or nil. The bar and the game's
-- current art show that form; the icon keeps the pinned spell's own.
function Store.PinnedReplacedBy(d)
    if type(d) ~= "table" or Store.SpellOpt(d, Store.ShownSpell(d), "noOverride") ~= true then return nil end
    local sid = Store.RecordSpellID(d)
    if not sid then return nil end
    local ov = OverrideOf(sid)
    if ov ~= sid then return ov end
    return nil
end

-- The one matcher: does a spell the game reports (`got`: a cast, a press, a
-- bar slot, a proc) stand for a tracked one (`want`, and `eff`, the ID it
-- resolved to when the caller holds it)? Either may be the other's override
-- or base form; with `byName` (ranked realms when nil) any spell of the same
-- name counts, as ranks share only a name. Names and base forms come from
-- their caches and `eff` already holds the override, so a cast loop over fed
-- icons reads nothing and builds no table; without `eff` one override read.
function Store.SpellMatch(want, got, eff, byName)
    want, got, eff = PlainNum(want), PlainNum(got), PlainNum(eff)
    if not (want and got) then return false end
    if got == want or got == eff then return true end
    local ov = (not eff) and OverrideOf(want) or nil
    if got == ov then return true end
    local bw, bg, be = MatchBase(want), MatchBase(got), eff and MatchBase(eff)
    if got == bw or got == be then return true end
    if bg and (bg == want or bg == eff or bg == ov or bg == bw or bg == be) then return true end
    if byName == nil then byName = NS.IsForever == true end
    if byName then
        local nm = NameOf(want)
        if nm and (nm == NameOf(got) or (bg and nm == NameOf(bg))) then return true end
    end
    return false
end

-- The item a macro on an action button uses now, nil for none. The macro is
-- asked by its name on the button, since the id the button reports (`id`,
-- `sub`: GetActionInfo's) is not always the item. Macros that share a name are
-- told apart by that id or by the button's picture.
local function MacroUses(which)
    local _, link = GetMacroItem(which)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link)) then return nil end
    return tonumber(link:match("item:(%d+)"))
end
function Store.MacroItem(slot, id, sub)
    local said = not (issecretvalue and issecretvalue(sub)) and sub == "item" and PlainNum(id) or nil
    local textOf = (C_ActionBar and C_ActionBar.GetActionText) or GetActionText
    local name = textOf and textOf(slot)
    if not GetMacroItem or type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return said end
    local pic = GetActionTexture and GetActionTexture(slot)
    if issecretvalue and issecretvalue(pic) then pic = nil end
    local function Fits(item)
        return item == said or (pic ~= nil and C_Item.GetItemIconByID(item) == pic)
    end
    -- the game reads a name made of digits as a macro's number
    local digits = tonumber(name) ~= nil
    local item = not digits and MacroUses(name) or nil
    if item and Fits(item) then return item end
    if not (item or said or digits) or not (GetNumMacros and GetMacroInfo) then return item or said end
    local consts = Constants and Constants.MacroConsts
    local cap = tonumber(consts and consts.MAX_ACCOUNT_MACROS) or tonumber(MAX_ACCOUNT_MACROS) or 120
    local account, own = GetNumMacros()
    account, own = tonumber(account) or 0, tonumber(own) or 0
    local same, only = 0, nil
    for i = 1, cap + own do
        if (i <= account or i > cap) and GetMacroInfo(i) == name then
            local uses = MacroUses(i)
            if uses and Fits(uses) then return uses end
            same, only = same + 1, uses
        end
    end
    return (same == 1 and only) or said
end

-- Keys for a lookup table of seen spells (a bar slot's spell, filed for its
-- keybind or art), the forms Store.SpellMatch compares: the ID, its base form
-- and, with byName, "n:" .. their names.
function Store.SeenKeys(got, byName, out)
    out = out or {}
    got = PlainNum(got)
    if not got then return out end
    local bg = MatchBase(got)
    out[#out + 1] = got
    if bg then out[#out + 1] = bg end
    if byName == nil then byName = NS.IsForever == true end
    if byName then
        local nm = NameOf(got)
        if nm then out[#out + 1] = "n:" .. nm end
        nm = bg and NameOf(bg)
        if nm then out[#out + 1] = "n:" .. nm end
    end
    return out
end

-- The keys to look a tracked spell up by, best first: the resolved ID (else
-- the override now), the spell, the base forms, then its name.
function Store.WantKeys(want, eff, byName, out)
    out = out or {}
    want, eff = PlainNum(want), PlainNum(eff)
    if not want then return out end
    if eff then out[#out + 1] = eff end
    out[#out + 1] = want
    local ov = (not eff) and OverrideOf(want) or want
    if ov ~= want then out[#out + 1] = ov end
    local bw, be = MatchBase(want), eff and MatchBase(eff)
    if bw then out[#out + 1] = bw end
    if be and be ~= bw then out[#out + 1] = be end
    if byName == nil then byName = NS.IsForever == true end
    if byName then
        local nm = NameOf(want)
        if nm then out[#out + 1] = "n:" .. nm end
    end
    return out
end

-- An aura's typed IDs in order, primary first, deduped, plain positive
-- numbers: what the record says, before any rank follow.
function Store.AuraIDList(d)
    local out, seen = {}, {}
    local function add(v)
        v = tonumber(v)
        if v and v > 0 and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    d = type(d) == "table" and d or {}
    add(d.spellID)
    if type(d.spellIDs) == "table" then
        for _, v in ipairs(d.spellIDs) do add(v) end
    end
    return out
end

-- One aura's own type, unit and caster on a spell icon's aura with several
-- (overlay.per[id]); one it does not hold is the shape's own. Caster "any" is
-- anyone, so it can differ from a shape cast by you.
Store.AURA_OPT_KEYS = { auraType = true, unit = true, caster = true }
local SHAPE_UNITS = { player = true, target = true, focus = true, pet = true,
    party1 = true, party2 = true, party3 = true, party4 = true }
local function BaseAuraOpt(d, key)
    if key == "auraType" then return d.auraType == "debuff" and "debuff" or "buff" end
    if key == "unit" then
        if SHAPE_UNITS[d.unit] then return d.unit end
        return (d.auraType == "debuff" and "target") or (d.auraType == "petbuff" and "pet") or "player"
    end
    local c = d.caster
    if c == "mine" or c == "others" then return c end
    return d.ownOnly and "mine" or "any"
end
function Store.AuraOpt(d, id, key)
    if type(d) ~= "table" or not Store.AURA_OPT_KEYS[key] then return nil end
    local p = type(d.per) == "table" and d.per[tonumber(id) or 0]
    if p and p[key] ~= nil then return p[key] end
    return BaseAuraOpt(d, key)
end
-- The first aura writes the shape itself (the icon's other readers follow it);
-- a later one its own entry, cleared when it matches the shape's.
function Store.SetAuraOpt(d, id, key, v)
    if type(d) ~= "table" or not Store.AURA_OPT_KEYS[key] then return end
    id = tonumber(id)
    local ids = Store.AuraIDList(d)
    if not id or id == ids[1] then
        if key == "caster" then d.caster = (v ~= "any") and v or nil; d.ownOnly = nil
        elseif key == "unit" then d.unit, d.unit2, d.units = v, nil, nil
        else d.auraType = v end
        return
    end
    d.per = type(d.per) == "table" and d.per or {}
    local p = d.per[id] or {}
    if v == BaseAuraOpt(d, key) then p[key] = nil else p[key] = v end
    d.per[id] = next(p) and p or nil
    if not next(d.per) then d.per = nil end
end
-- A cooldown icon's aura in parts (once per icon, overlay.partsV): the old
-- "Only its glows" leaves the cooldown seen with no aura time, stacks or
-- swipe; a hidden duration or stack text hides the aura's own the same way.
-- Every look stays as it was.
function Store.FoldAuraParts(rec)
    local ov = rec.driver.overlay
    if type(ov) ~= "table" or ov.partsV == 1 or type(rec.o) ~= "table" then return end
    ov.partsV = 1
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    if R("auraActive", "activeShows") == "glows" then
        Store.SetOverride(rec, "auraActive", "overlayCover", false)
        Store.SetOverride(rec, "text", "auraTime", false)
        Store.SetOverride(rec, "text", "auraStacks", false)
        Store.SetOverride(rec, "auraSwipe", "swipeShow", false)
    else
        if R("text", "durationText") == false then Store.SetOverride(rec, "text", "auraTime", false) end
        if R("text", "stackText") == false then Store.SetOverride(rec, "text", "auraStacks", false) end
    end
    if rec.o and rec.o.auraActive and rec.o.auraActive.activeShows ~= nil then
        Store.SetOverride(rec, "auraActive", "activeShows", nil)
    end
end

-- A spell icon's per-spell and per-aura settings: only for spells and auras it
-- still has, only known keys and values; none = no table.
local AURA_OPT_OK = { auraType = { buff = true, debuff = true }, unit = SHAPE_UNITS,
    caster = { any = true, mine = true, others = true } }
function Store.CleanTrackOpts(d)
    if type(d.spellOpts) == "table" then
        local keep = {}
        for _, id in ipairs(Store.SpellChoices(d)) do keep[id] = true end
        local out = {}
        for k, p in pairs(d.spellOpts) do
            local id = tonumber(k)
            if id and keep[id] and type(p) == "table" then
                local q = {}
                for key in pairs(Store.SPELL_OPT_FIELDS) do
                    if type(p[key]) == "boolean" then q[key] = p[key] end
                end
                if next(q) then out[id] = q end
            end
        end
        d.spellOpts = next(out) and out or nil
    elseif d.spellOpts ~= nil then
        d.spellOpts = nil
    end
    local ov = d.overlay
    if type(ov) ~= "table" or ov.per == nil then return end
    local ids = Store.AuraIDList(ov)
    local keep = {}
    for i = 2, #ids do keep[ids[i]] = true end
    local out = {}
    if type(ov.per) == "table" then
        for k, p in pairs(ov.per) do
            local id = tonumber(k)
            if id and keep[id] and type(p) == "table" then
                local q = {}
                for key, ok in pairs(AURA_OPT_OK) do
                    if ok[p[key]] then q[key] = p[key] end
                end
                if next(q) then out[id] = q end
            end
        end
    end
    ov.per = next(out) and out or nil
end

-- The auras by their type, unit and caster, in list order: one group unless
-- some aura holds its own. { unit, harmful, caster, ids }
function Store.AuraGroups(d)
    local out, byKey = {}, {}
    for _, id in ipairs(Store.AuraIDList(d)) do
        local u, t, c = Store.AuraOpt(d, id, "unit"), Store.AuraOpt(d, id, "auraType"), Store.AuraOpt(d, id, "caster")
        local key = u .. ":" .. t .. ":" .. c
        local g = byKey[key]
        if not g then
            g = { unit = u, harmful = t == "debuff", caster = c, ids = {} }
            byKey[key] = g
            out[#out + 1] = g
        end
        g.ids[#g.ids + 1] = id
    end
    return out
end

-- Follow my rank for auras (ranked realms; on unless driver.followRank is
-- false): a buff's ranks are unrelated IDs that share only a name, so the
-- rank you know of each typed aura is watched too. Aura IDs are not cast IDs:
-- no override ever applies. The answer only adds to the typed IDs, so an
-- unknown or stale rank can never take a typed one's place, and nothing is
-- added for a rank you do not know or a secret read. Kept until
-- SPELLS_CHANGED (a rank learned), which the aura driver handles: it wipes
-- this, then resends the filters whose followed IDs moved.
-- Names across languages. A name is text from its maker's client, and the
-- client's font draws Latin plus its own script only: a Korean name on an
-- English client is a row of boxes. A name holding letters of a script this
-- client cannot draw is fixed: a record named after its spell or item takes
-- this client's name for it, anything else a plain name. Symbols are no
-- script and never count, so a decorated name stays as typed.
Store.OWN_SCRIPT = { ruRU = "cyrillic", koKR = "hangul", zhCN = "cjk", zhTW = "cjk" }
function Store.ScriptOf(cp)
    if cp < 0x0250 or (cp >= 0x1E00 and cp <= 0x1EFF) then return "latin" end
    if cp >= 0x0400 and cp <= 0x052F then return "cyrillic" end
    if (cp >= 0x1100 and cp <= 0x11FF) or (cp >= 0x3130 and cp <= 0x318F) or (cp >= 0xAC00 and cp <= 0xD7AF) then
        return "hangul"
    end
    if (cp >= 0x2E80 and cp <= 0x9FFF) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFF00 and cp <= 0xFFEF) then
        return "cjk"
    end
    return "other"
end
-- true when the text holds letters this client's font cannot draw (WoW's Lua
-- has no utf8 library: the bytes are read by hand)
function Store.ForeignName(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
    local own = Store.OWN_SCRIPT[GetLocale and GetLocale() or "enUS"]
    local i, n = 1, #text
    while i <= n do
        local c = text:byte(i)
        local cp, len = c, 1
        local function B(k) return (text:byte(i + k) or 0x80) % 0x40 end
        if c >= 0xF0 then
            cp, len = (c % 0x08) * 0x40000 + B(1) * 0x1000 + B(2) * 0x40 + B(3), 4
        elseif c >= 0xE0 then
            cp, len = (c % 0x10) * 0x1000 + B(1) * 0x40 + B(2), 3
        elseif c >= 0xC0 then
            cp, len = (c % 0x20) * 0x40 + B(1), 2
        end
        local s = Store.ScriptOf(cp)
        if s ~= "latin" and s ~= "other" and s ~= own then return true end
        i = i + len
    end
    return false
end
-- this client's name for the spell or item a record shows, or nil
function Store.LocalName(rec)
    local d = type(rec) == "table" and type(rec.driver) == "table" and rec.driver or nil
    if not d then return nil end
    local sid = tonumber(d.spellID)
    if not sid and type(d.auraIDs) == "table" then sid = tonumber(d.auraIDs[1]) end
    if not sid and d.cooldownID and C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo then
        local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(d.cooldownID)
        local s = type(info) == "table" and info.spellID
        if s and not (issecretvalue and issecretvalue(s)) then sid = tonumber(s) end
    end
    if sid and sid > 0 then return NameOf(sid) end
    local iid = tonumber(d.itemID)
    if iid and iid > 0 and C_Item and C_Item.GetItemNameByID then
        local nm = C_Item.GetItemNameByID(iid)
        if type(nm) == "string" and nm ~= "" and not (issecretvalue and issecretvalue(nm)) then return nm end
    end
    return nil
end
-- a readable name in the client's language: a layout by its class, else its
-- kind and its place among its kind
function Store.PlainName(rec)
    local AT = NS.AT
    local Tr = (AT and AT.Tr) or function(s) return s end
    if rec.type == "layout" then
        local cls, limited = Store.ClassesOf(rec)
        local names = LOCALIZED_CLASS_NAMES_MALE
        local cn = limited and #cls == 1 and type(names) == "table" and names[cls[1]]
        if type(cn) == "string" and cn ~= "" then return Tr("%s layout"):format(cn) end
        return Tr("Imported layout")
    end
    local parent = Store.Get(rec.groupId) or Store.Get(rec.layoutId)
    local n = 0
    if parent then
        local list = (parent.type == "group") and Store.IconsOf(parent) or Store.MembersOf(parent)
        for _, m in ipairs(list) do
            if m.type == rec.type then n = n + 1 end
            if m == rec then break end
        end
    end
    n = math.max(1, n)
    if rec.type == "group" then return Tr("Group %d"):format(n) end
    if rec.type == "bar" then return Tr("Bar %d"):format(n) end
    return Tr("Icon %d"):format(n)
end
-- fixes one record's name if this client cannot draw it, or (auto: its maker's
-- name was just the spell's) whenever this client has a name for its spell
function Store.LocalizeName(rec, auto)
    if type(rec) ~= "table" or type(rec.name) ~= "string" then return false end
    -- a copy's " (import)" stays on whatever name it gets
    local base, tail = rec.name:match("^(.-)( %(import%))$")
    if not base then base, tail = rec.name, "" end
    local foreign = Store.ForeignName(base)
    if not (foreign or auto) then return false end
    local nm = Store.LocalName(rec)
    if not nm then
        if not foreign then return false end
        -- an item's name can still be on its way from the server: the next
        -- pass tries again (a spell's is in the client, so none = no such spell)
        if type(rec.driver) == "table" and rec.driver.itemID then return false end
        nm = Store.PlainName(rec)
    end
    nm = nm .. tail
    if nm == rec.name then return false end
    rec.name = nm
    return true
end

-- Every record once a session (login): names already in the account that
-- this client cannot draw, from an import made before this fix or on another
-- client. Returns how many it renamed.
function Store.LocalizeAll()
    local n = 0
    for _, rec in pairs(DB.records) do
        if Store.LocalizeName(rec, false) then n = n + 1 end
    end
    if n > 0 then Store.Dirty("tree") end
    return n
end

Store.auraRankOf = {}   -- [id] = your rank of that spell, false for none
function Store.AuraRank(id)
    local v = Store.auraRankOf[id]
    if v ~= nil then return v or nil end
    local CS = C_Spell
    if not (CS and CS.GetSpellIDForSpellIdentifier) then return nil end
    local nm = NameOf(id)
    if not nm then
        local raw = CS.GetSpellName and CS.GetSpellName(id)
        if issecretvalue and issecretvalue(raw) then return nil end
    end
    local top = nm and CS.GetSpellIDForSpellIdentifier(nm) or nil
    if issecretvalue and issecretvalue(top) then return nil end
    if type(top) ~= "number" or top <= 0 then
        top = false
    elseif top ~= id then
        local known = Store.KnowsSpell(top, true)
        if known == nil then return nil end
        if not known then top = false end
    end
    Store.auraRankOf[id] = top
    return top or nil
end

-- THE aura entry point: the IDs the game is asked to watch for an aura
-- record (`d` its driver, or any { spellID, spellIDs, followRank } shape):
-- the typed ones, then your rank of each while it follows your rank.
function Store.TrackedAuraIDs(d)
    local ids = Store.AuraIDList(d)
    if not (NS.IsForever == true and type(d) == "table" and d.followRank ~= false) then return ids end
    local out, seen = {}, {}
    for _, id in ipairs(ids) do
        seen[id] = true
        out[#out + 1] = id
    end
    for _, id in ipairs(ids) do
        local v = Store.AuraRank(id)
        if v and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    -- a totem's buff: every rank, as any shaman's rank may be the one on you
    local TR = NS.TotemRange
    if TR and TR.BuffRanks then
        for _, id in ipairs(ids) do
            for _, b in ipairs(TR.BuffRanks(id) or {}) do
                if not seen[b] then
                    seen[b] = true
                    out[#out + 1] = b
                end
            end
        end
    end
    return out
end

-- An aura's full length guessed from its spell's tooltip ("over 24 sec",
-- "Lasts 30 min"), in whole seconds; the game keeps a live aura's length from
-- addons. English tooltips only. Second answer: a spell whose text is not
-- loaded yet (its ID), to try again once it is.
local LEN_LEAD = { "for ", "over ", "lasts ", "" }
local LEN_UNIT = { sec = 1, second = 1, seconds = 1, min = 60, minute = 60, minutes = 60,
    hr = 3600, hour = 3600, hours = 3600 }
local function LengthIn(text)
    local low = text:lower()
    for _, lead in ipairs(LEN_LEAD) do
        local init = 1
        while true do
            local s, e, n, unit = low:find(lead .. "(%d+%.?%d*) (%a+)", init)
            if not s then break end
            init = e + 1
            local k = LEN_UNIT[unit]
            -- "every 3 sec" is a tick, not the length
            if k and not (lead == "" and low:sub(math.max(1, s - 6), s - 1) == "every ") then
                local v = math.floor(tonumber(n) * k + 0.5)
                if v > 0 then return v end
            end
        end
    end
    return nil
end
Store.AuraLengthIn = LengthIn

function Store.GuessAuraSeconds(d)
    local loc = GetLocale and GetLocale()
    if type(loc) ~= "string" or loc:sub(1, 2) ~= "en" then return nil end
    local get = C_Spell and C_Spell.GetSpellDescription
    if not get then return nil end
    local waiting
    for _, id in ipairs(Store.TrackedAuraIDs(d)) do
        local text = get(id)
        if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
            if text ~= "" then
                local v = LengthIn(text)
                if v then return v end
            elseif not waiting then
                waiting = id
            end
        end
    end
    return nil, waiting
end

-- Fills an empty aura length with the tooltip's guess: get() reads the field,
-- put(v, late) writes it. A spell whose text is still loading fills once it
-- loads (late = true), if the field is still empty then.
function Store.FillAuraLength(d, get, put)
    local function Empty()
        local cur = tonumber(get())
        return not (cur and cur > 0)
    end
    if type(d) ~= "table" or not Empty() then return false end
    local v, waiting = Store.GuessAuraSeconds(d)
    if v then
        put(v)
        return true
    end
    local SP = waiting and Spell and Spell.CreateFromSpellID and Spell:CreateFromSpellID(waiting)
    if SP and SP.ContinueOnSpellLoad then
        SP:ContinueOnSpellLoad(function()
            if not Empty() then return end
            local v2 = Store.GuessAuraSeconds(d)
            if v2 then put(v2, true) end
        end)
    end
    return false
end

-- Two aura IDs name the same aura: the same ID, or (a buff's ranks share
-- only a name) the same name. Never an override or base form: aura IDs are
-- not cast IDs.
function Store.SameAura(a, b)
    a, b = PlainNum(a), PlainNum(b)
    if not (a and b) then return false end
    if a == b then return true end
    local na = NameOf(a)
    return na ~= nil and na == NameOf(b)
end

-- The same IDs as an aura filter's include map. No IDs gets the never-
-- matching ID 0, never an empty set: a HELPFUL slot with no ID filter shows
-- an arbitrary buff.
function Store.AuraIncludeMap(d)
    local m = {}
    for _, id in ipairs(Store.TrackedAuraIDs(d)) do m[id] = true end
    if next(m) == nil then m[0] = true end
    return m
end

-- The Known Spell rule's setters: "known" / "unknown" / nil, the spell, the
-- exact-rank switch. Each is a load pass.
function Store.SetKnownMode(rec, mode)
    if mode ~= "known" and mode ~= "unknown" then mode = nil end
    if rec.c.knownMode == mode then return end
    rec.c.knownMode = mode
    Store.Dirty("load")
end

function Store.SetKnownSpell(rec, id)
    id = tonumber(id)
    id = (id and id > 0) and math.floor(id) or nil
    if rec.c.knownSpell == id then return end
    rec.c.knownSpell = id
    Store.Dirty("load")
end

function Store.SetNever(rec, on)
    on = (on == true) or nil
    if rec.c.never == on then return end
    rec.c.never = on
    Store.Dirty("load")
end

function Store.SetKnownRank(rec, on)
    on = (on == true) or nil
    if rec.c.knownRank == on then return end
    rec.c.knownRank = on
    Store.Dirty("load")
end

local function IsAuraIcon(rec)
    return rec ~= nil and rec.type == "icon" and rec.kind == "aura"
end

-- "Only load once learned" (driver.onlyKnown): false when the spell is not
-- learned, else true or nil (off, or no answer, which never gates).
function Store.LearnedGate(rec)
    local d = rec and rec.driver
    if not d then return nil end
    -- a spell icon with spells of their own settings: loaded while any of them
    -- counts (one not set to wait, or one you know)
    if rec.kind == "spell" and type(d.spellOpts) == "table" and Store.HasSpellAlts(d) then
        local gated, ok = false, false
        for _, id in ipairs(Store.SpellChoices(d)) do
            if Store.SpellOpt(d, id, "learned") == true then
                gated = true
                if Store.KnowsSpell(id, Store.SpellOpt(d, id, "exact") == true) ~= false then ok = true end
            else
                ok = true
            end
        end
        if not gated then return nil end
        return ok
    end
    if d.onlyKnown ~= true then return nil end
    if rec.kind == "aura" and d.cdmID then
        -- a Cooldown Manager aura: learned as the Cooldown Manager answers it, since
        -- the aura's own id is often no spell you learn (a proc's buff)
        if Store.CdmKnown(d.cdmID) == false then return false end
        return true
    end
    if not d.spellID then return nil end
    -- an icon with several spells is known while any of them is
    local ids = Store.HasSpellAlts(d) and Store.SpellChoices(d) or { d.spellID }
    for _, id in ipairs(ids) do
        if Store.KnowsSpell(id, d.knownExact == true) ~= false then return true end
    end
    return false
end

-- An aura icon not learned yet: loaded, its missing look hidden, so it shows
-- only while the game finds its aura (a wrong answer never hides a live buff).
function Store.AuraDormant(rec)
    return IsAuraIcon(rec) and Store.LearnedGate(rec) == false
end

-- The talent leg of a condition set c (a record's load conditions, or any table of the same shape): "all" needs
-- every required node taken and every excluded one absent; "any" needs one of either. Only the picks that count on
-- this character take part; with none, talents do not gate.
function Store.TalentsMet(c)
    if not ((c.talents and next(c.talents)) or (c.talentsNot and next(c.talentsNot))) then return true end
    local cat = NS.TalentCatalog
    if not cat then return true end
    local anyHit, allOK, counted = false, true, false
    for nodeID in pairs(c.talents or {}) do
        if TalentCounts(c, nodeID) then
            counted = true
            if TalentMet(c, cat, nodeID) then anyHit = true else allOK = false end
        end
    end
    for nodeID in pairs(c.talentsNot or {}) do
        if TalentCounts(c, nodeID) then
            counted = true
            if not TalentMet(c, cat, nodeID) then anyHit = true else allOK = false end
        end
    end
    if counted and ((c.talentMode == "any" and not anyHit) or (c.talentMode ~= "any" and not allOK)) then return false end
    return true
end

-- The first load rule `rec` fails on this character ("never", "class", "char", "faction", "spec", "role",
-- "hero", "talent", "learned", "weapon", "known"), or nil when it loads. The sidebar names the miss; IsLoaded
-- is this answer, so the two never disagree.
local function LoadMiss(rec)
    local c = rec.c
    if c.never == true then return "never" end
    if c.classes then
        local tag = ClassTag()
        if not (tag and c.classes[tag]) then return "class" end
    end
    if c.chars and not c.chars[CharKey()] then return "char" end
    -- faction (the conditions module caches the plain read; unknown = pass)
    if c.factions and NS.Conditions then
        local fac = NS.Conditions.PlayerFaction()
        if fac and not c.factions[fac] then return "faction" end
    end
    -- Spec, role and hero talent are retail's; a spec-less client ignores them.
    -- All three change out of combat only, so releasing on a miss is safe.
    if not Specless() then
        if c.specs then
            local spec = Store.CurSpecID()
            if spec then
                if not c.specs[spec] then return "spec" end
            else
                -- no spec yet (below level 10): a class with every spec ticked still loads
                local any, all = Store.ClassConditionState(rec, ClassTag())
                if not (any and all) then return "spec" end
            end
        end
        if c.roles then
            local role = Store.CurSpecRole()
            if not (role and c.roles[role]) then return "role" end
        end
        if c.heroes then
            local hero = Store.CurHeroID()
            if not (hero and c.heroes[hero]) then return "hero" end
        end
    end
    -- Talents: the build-level gate, and the only one that means anything on
    -- a spec-less client. "all" needs every required node taken and every
    -- excluded one absent; "any" needs one of either. Only the picks that
    -- count on this character take part; with none, talents do not gate.
    if not Store.TalentsMet(c) then return "talent" end
    -- Known spells: the Tracking toggle, then the Known Spell rule (any record).
    -- An answer that cannot be told never gates. An aura icon is never held
    -- back by the toggle: it stays loaded and shows while its aura is up
    -- (Store.AuraDormant hides only its missing look).
    local d = rec.driver
    if not IsAuraIcon(rec) and Store.LearnedGate(rec) == false then return "learned" end
    -- A weapon enchant icon's Tracking toggle: only while its hand holds a weapon
    if d and d.onlyArmed == true and rec.kind == "enchant" and NS.DriverEnchant
        and NS.DriverEnchant.WeaponFor(d) == nil then
        return "weapon"
    end
    local km = c.knownMode
    if (km == "known" or km == "unknown") and c.knownSpell then
        local has = Store.KnowsSpell(c.knownSpell, c.knownRank == true)
        if has ~= nil and has ~= (km == "known") then return "known" end
    end
    return nil
end
Store.LoadMiss = LoadMiss

function Store.IsLoaded(rec)
    return LoadMiss(rec) == nil
end

-- True when `rec` cannot load on this character this session: it, its group or
-- its layout is set to Never load, or kept to other characters or classes.
-- Spec, talents and the rest change within a session, so they never count, and
-- an identity the client cannot tell yet counts as a match.
function Store.NeverLoadsHere(rec)
    local me, tag = CharKey(), ClassTag()
    local named = me ~= "?" and me:sub(-2) ~= "-?"
    local fac = NS.Conditions and NS.Conditions.PlayerFaction and NS.Conditions.PlayerFaction()
    local g = rec and rec.groupId and DB.records[rec.groupId]
    local lay = rec and DB.records[(g and g.layoutId) or rec.layoutId]
    for _, r in ipairs({ rec, g or false, lay or false }) do
        local c = r and r.c
        if c then
            if c.never == true then return true end
            if c.classes and tag and not c.classes[tag] then return true end
            if c.chars and named and not c.chars[me] then return true end
            -- the class's own specs swap in a session; another class's never do
            if c.specs and tag and Store.SpecsElsewhere(c.specs, tag) then return true end
            if c.factions and fac and not c.factions[fac] then return true end
        end
    end
    return false
end

-- Talent conditions

-- A node's state on a record: "req" (must have), "not" (must not have) or nil,
-- plus the choice entry the record names for it, and the class and spec the
-- pick was made for (nil when untagged).
function Store.TalentState(rec, nodeID)
    local c = rec.c
    local entry = c.talentEntry and c.talentEntry[nodeID]
    local tc = c.talentClass and c.talentClass[nodeID]
    local ts = c.talentSpec and c.talentSpec[nodeID]
    if c.talents and c.talents[nodeID] then return "req", entry, tc, ts end
    if c.talentsNot and c.talentsNot[nodeID] then return "not", entry, tc, ts end
    return nil, entry
end

-- One node's value in a per-node talent table; nil drops it, and an empty
-- table goes.
local function SetTalentTag(c, key, nodeID, v)
    local t = c[key]
    if v ~= nil then
        t = t or {}
        t[nodeID] = v
    elseif t then
        t[nodeID] = nil
    end
    if t and next(t) == nil then t = nil end
    c[key] = t
end

local function SetWhoKey(c, list, nodeID, on)
    local set = c[list]
    if on then
        set = set or {}
        set[nodeID] = true
    elseif set then
        set[nodeID] = nil
    end
    if set and next(set) == nil then set = nil end
    c[list] = set
end

-- Writes a node's state; a node is never in both sets. entryID (a choice
-- node's option) and the pick's tags (classTag; specID for a retail spec or
-- hero tree node) ride along with a state and go with it. A write without
-- tags leaves the node untagged.
local function WriteTalent(c, nodeID, state, entryID, classTag, specID)
    SetWhoKey(c, "talents", nodeID, state == "req")
    SetWhoKey(c, "talentsNot", nodeID, state == "not")
    SetTalentTag(c, "talentEntry", nodeID, state and entryID or nil)
    SetTalentTag(c, "talentClass", nodeID, state and classTag or nil)
    SetTalentTag(c, "talentSpec", nodeID, state and specID or nil)
end

function Store.SetTalentState(rec, nodeID, state, entryID, classTag, specID)
    WriteTalent(rec.c, nodeID, state, entryID, classTag, specID)
    Store.Dirty("load")
end

function Store.RemoveTalent(rec, nodeID)
    Store.SetTalentState(rec, nodeID, nil)
end

function Store.ToggleTalent(rec, nodeID)
    local state, _, tc, ts = Store.TalentState(rec, nodeID)
    Store.SetTalentState(rec, nodeID, (state ~= "req") and "req" or nil, nil, tc, ts)
end

function Store.ClearTalents(rec)
    local c = rec.c
    if not (c.talents or c.talentsNot or c.talentEntry or c.talentClass or c.talentSpec) then return end
    c.talents, c.talentsNot, c.talentEntry, c.talentClass, c.talentSpec = nil, nil, nil, nil, nil
    Store.Dirty("load")
end

function Store.SetTalentMode(rec, mode)
    rec.c.talentMode = (mode == "any") and "any" or nil   -- "all" is the default
    Store.Dirty("load")
end

-- The chosen nodes, untagged first, then by class tag, spec and name, each
-- with taken and known flags; an excluded node carries excluded = true, a
-- named choice its entry and name. class / spec: the pick's tags; owner: its
-- tag, else the class whose tree holds it (nil while unknown); here: it
-- counts on this character; named: some tree read this session has it.
function Store.TalentList(rec)
    local out = {}
    local cat = NS.TalentCatalog
    local c = rec.c
    local function add(nodeID, excluded)
        local known = cat and cat.Known(nodeID)
        local entry = c.talentEntry and c.talentEntry[nodeID]
        local tc = c.talentClass and c.talentClass[nodeID]
        local name = known and known.name or ("Talent " .. nodeID)
        local icon = known and known.icon or 134400
        local ei = entry and cat and cat.EntryInfo and cat.EntryInfo(nodeID, entry)
        if ei then
            if ei.name and ei.name ~= name then name = name .. ": " .. ei.name end
            icon = ei.icon or icon
        end
        local taken = cat and cat.IsTaken(nodeID) or false
        if taken and entry and cat.ActiveEntry then taken = cat.ActiveEntry(nodeID) == entry end
        -- known = in your own tree; another class's node the picker read
        -- lends its name only
        out[#out + 1] = {
            nodeID = nodeID, name = name, icon = icon, taken = taken,
            known = known ~= nil and known.viewClass == nil, excluded = excluded or nil, entryID = entry,
            class = tc, spec = c.talentSpec and c.talentSpec[nodeID],
            owner = tc or (known and (known.viewClass or ClassTag())) or nil,
            here = TalentCounts(c, nodeID), named = known ~= nil,
        }
    end
    for nodeID in pairs(c.talents or {}) do add(nodeID, false) end
    for nodeID in pairs(c.talentsNot or {}) do
        if not (c.talents and c.talents[nodeID]) then add(nodeID, true) end
    end
    table.sort(out, function(a, b)
        if (a.class or "") ~= (b.class or "") then return (a.class or "") < (b.class or "") end
        if (a.spec or 0) ~= (b.spec or 0) then return (a.spec or 0) < (b.spec or 0) end
        if a.name ~= b.name then return a.name < b.name end
        return a.nodeID < b.nodeID
    end)
    return out
end

-- The picks one picker's tree shows: made for its class (or, untagged, found
-- in its tree) and, given a spec, not made for another spec.
function Store.TalentPicksOf(rec, classTag, specID)
    local out = {}
    if not classTag then return out end
    for _, e in ipairs(Store.TalentList(rec)) do
        if e.owner == classTag and (specID == nil or e.spec == nil or e.spec == specID) then
            out[#out + 1] = e
        end
    end
    return out
end

-- A picker's Clear all: only the picks its tree shows, so another class's
-- picks stay.
function Store.ClearTalentsOf(rec, classTag, specID)
    local list = Store.TalentPicksOf(rec, classTag, specID)
    if #list == 0 then return end
    for _, e in ipairs(list) do WriteTalent(rec.c, e.nodeID, nil) end
    Store.Dirty("load")
end

-- Role and hero talent conditions (retail). Both follow the matrix's rule:
-- every box checked is no restriction, the set materializes on the first
-- uncheck and collapses to nil when every box is back. An empty set is nowhere.

Store.ROLES = { "TANK", "HEALER", "DAMAGER" }

function Store.RoleOn(rec, role)
    local set = rec and rec.c and rec.c.roles
    if type(set) ~= "table" then return true end
    return set[role] == true
end

function Store.ToggleRole(rec, role)
    if not rec then return end
    local set, full = {}, true
    for _, r in ipairs(Store.ROLES) do
        if Store.RoleOn(rec, r) then set[r] = true end
    end
    if set[role] then set[role] = nil else set[role] = true end
    for _, r in ipairs(Store.ROLES) do
        if not set[r] then full = false end
    end
    rec.c.roles = (not full) and set or nil
    Store.Dirty("load")
end

-- Back to any role / any hero tree: the Load Conditions tab's remove.
function Store.ClearRoles(rec)
    if not (rec and rec.c.roles) then return end
    rec.c.roles = nil
    Store.Dirty("load")
end

function Store.ClearHeroes(rec)
    if not (rec and rec.c.heroes) then return end
    rec.c.heroes = nil
    Store.Dirty("load")
end

-- The hero trees the set is measured against: the player's class's, from the
-- talent catalog ({ id, name, ... } each); none before the trees are known.
function Store.HeroTrees()
    local cat = NS.TalentCatalog
    return (cat and cat.HeroTrees and cat.HeroTrees()) or {}
end

function Store.HeroOn(rec, id)
    local set = rec and rec.c and rec.c.heroes
    if type(set) ~= "table" then return true end
    return set[id] == true
end

function Store.ToggleHero(rec, id)
    if not rec then return end
    local trees = Store.HeroTrees()
    local set, full = {}, true
    for _, t in ipairs(trees) do
        if Store.HeroOn(rec, t.id) then set[t.id] = true end
    end
    if set[id] then set[id] = nil else set[id] = true end
    for _, t in ipairs(trees) do
        if not set[t.id] then full = false end
    end
    rec.c.heroes = (not full) and set or nil
    Store.Dirty("load")
end

-- Class/spec load matrix: every class and its specs, for the load-conditions
-- UI and the toggle logic below.

-- Class IDs to walk. On WoW Forever they keep their retail numbers with gaps:
-- GetNumClasses() returns 9, but the classes are 1-5, 7-9 and 11: counting to
-- it misses Druid, and a class edit would stop the record loading for Druids.
-- Forever has C_SpecializationInfo.GetAllClassIDs() ({1,2,3,4,5,7,8,9,11});
-- retail lacks it, and there GetNumClasses() is the highest ID.
local function ClassIDs()
    local all = C_SpecializationInfo and C_SpecializationInfo.GetAllClassIDs
        and C_SpecializationInfo.GetAllClassIDs()
    if type(all) == "table" and #all > 0 then return all end
    local ids = {}
    for ci = 1, (GetNumClasses and GetNumClasses() or 0) do ids[#ids + 1] = ci end
    return ids
end

local classMatrix
function Store.ClassSpecMatrix()
    if classMatrix then return classMatrix end
    classMatrix = {}
    for _, ci in ipairs(ClassIDs()) do
        local name, tag, classID = GetClassInfo(ci)
        if name and tag and classID then
            local specs = {}
            -- the flavor decides the matrix's shape, never a spec count probe
            local SI = C_SpecializationInfo
            local n = 0
            if not Specless() and SI and SI.GetNumSpecializationsForClassID then
                n = SI.GetNumSpecializationsForClassID(classID) or 0
            end
            for si = 1, n do
                local sid, sname = GetSpecializationInfoForClassID(classID, si)
                if sid then
                    specs[#specs + 1] = { id = sid, name = sname or ("Spec " .. si) }
                end
            end
            classMatrix[#classMatrix + 1] =
                { classID = classID, tag = tag, name = name, specs = specs }
        end
    end
    -- a client that could not answer yet is asked again next time
    if #classMatrix == 0 then
        local empty = classMatrix
        classMatrix = nil
        return empty
    end
    return classMatrix
end

-- True when a spec set names only other classes' specs (retail): a gate that
-- can never pass on this class. A spec the client cannot place keeps it
-- loadable, and so does an empty set.
local specClass
function Store.SpecsElsewhere(specs, tag)
    if Specless() or type(specs) ~= "table" or not tag then return false end
    if not specClass then
        local m = Store.ClassSpecMatrix()
        if #m == 0 then return false end
        specClass = {}
        for _, cls in ipairs(m) do
            for _, s in ipairs(cls.specs) do specClass[s.id] = cls.tag end
        end
    end
    local any = false
    for sid, on in pairs(specs) do
        if on then
            local cls = specClass[sid]
            if not cls or cls == tag then return false end
            any = true
        end
    end
    return any
end

-- The classes a record's own load conditions hold it to, sorted, and whether
-- they hold it at all (false = every class). A spec set counts as its specs'
-- classes where specs gate (retail); with both, the classes both allow.
function Store.ClassesOf(rec)
    local c = rec and rec.c
    if not c then return {}, false end
    local set, limited = {}, false
    if c.classes then
        limited = true
        for tag, on in pairs(c.classes) do
            if on then set[tag] = true end
        end
    end
    if c.specs and not Specless() then
        if not specClass then
            specClass = {}
            for _, cls in ipairs(Store.ClassSpecMatrix()) do
                for _, s in ipairs(cls.specs) do specClass[s.id] = cls.tag end
            end
        end
        local from = {}
        for sid, on in pairs(c.specs) do
            local tag = on and specClass[sid]
            if tag then from[tag] = true end
        end
        if limited then
            for tag in pairs(set) do
                if not from[tag] then set[tag] = nil end
            end
        else
            set, limited = from, true
        end
    end
    local out = {}
    for tag in pairs(set) do out[#out + 1] = tag end
    table.sort(out)
    return out, limited
end

-- effective state = what the player experiences. No conditions = on
-- everywhere; a legacy c.classes gate reads as "all that class's specs".
local function EffSpecOn(rec, classTag, specID)
    local c = rec.c
    if c.classes and not c.classes[classTag] then return false end
    if c.specs then return c.specs[specID] == true end
    return true
end

-- Class-level effective state (spec-less realms): c.classes is the layer, and
-- a c.specs remnant from a retail import is ignored, matching IsLoaded.
local function EffClassOn(rec, classTag)
    local c = rec.c
    if c.classes then return c.classes[classTag] == true end
    return true
end

function Store.SpecConditionState(rec, classTag, specID)
    return EffSpecOn(rec, classTag, specID)
end

function Store.ClassConditionState(rec, classTag)
    if Specless() then
        local on = EffClassOn(rec, classTag)
        return on, on
    end
    local any, all = false, true
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if cls.tag == classTag then
            for _, sp in ipairs(cls.specs) do
                if EffSpecOn(rec, classTag, sp.id) then any = true else all = false end
            end
        end
    end
    return any, all
end

-- Writers materialize the effective set across every class, edit it, then
-- collapse a full set back to nil (everywhere). A legacy class layer folds
-- into the spec set on the first matrix write.
local function MaterializeSpecSet(rec)
    local set = {}
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        for _, sp in ipairs(cls.specs) do
            if EffSpecOn(rec, cls.tag, sp.id) then set[sp.id] = true end
        end
    end
    return set
end

local function WriteSpecSet(rec, set)
    -- with no class known there is no "every box" to be full of
    local matrix = Store.ClassSpecMatrix()
    local full = #matrix > 0
    for _, cls in ipairs(matrix) do
        for _, sp in ipairs(cls.specs) do
            if not set[sp.id] then full = false end
        end
    end
    rec.c.classes = nil
    -- a full set is no restriction: stored, it would leave out any spec added
    -- later and read as a list instead of Shared
    if full then rec.c.specs = nil else rec.c.specs = set end
    Store.Dirty("load")
end

-- Class-set twins of the spec writers, for spec-less realms. The first matrix
-- write folds any imported spec layer away (it is ignored here).
local function MaterializeClassSet(rec)
    local set = {}
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if EffClassOn(rec, cls.tag) then set[cls.tag] = true end
    end
    return set
end

local function WriteClassSet(rec, set)
    local matrix = Store.ClassSpecMatrix()
    local full = #matrix > 0
    for _, cls in ipairs(matrix) do
        if not set[cls.tag] then full = false end
    end
    rec.c.specs = nil
    if full then rec.c.classes = nil else rec.c.classes = set end
    Store.Dirty("load")
end

function Store.SetSpecCondition(rec, specID, on)
    local set = MaterializeSpecSet(rec)
    set[specID] = on and true or nil
    WriteSpecSet(rec, set)
end

-- Whole-matrix writer: true clears every restriction (everywhere); false
-- writes an explicit empty set (nowhere), so the user can then tick just
-- the classes or specs they want.
function Store.SetAllSpecs(rec, on)
    rec.c.classes = nil
    rec.c.specs = nil
    if not on then
        if Specless() then rec.c.classes = {} else rec.c.specs = {} end
    end
    Store.Dirty("load")
end

-- The boxes a record allows, as IsLoaded reads them, or nil for everywhere:
-- a spec-less client the class set itself, retail the effective spec boxes
-- (a legacy class layer folds in).
local function AllowedSet(rec)
    if Specless() then return rec.c.classes end
    if not (rec.c.classes or rec.c.specs) then return nil end
    return MaterializeSpecSet(rec)
end

-- A group's icons and reminders whose own class and spec boxes leave out
-- some the group allows: an import made on one class keeps its boxes on every
-- item, so ticking another class on the group alone does not load them there.
-- A group that loads everywhere leaves its items' own boxes alone.
function Store.ClassSpecStrays(group)
    local out = {}
    if not (group and group.type == "group" and group.c) then return out end
    local want = AllowedSet(group)
    if not want then return out end
    for _, rec in ipairs(Store.GroupMembers(group)) do
        local have = rec.c and AllowedSet(rec)
        if have then
            for k, on in pairs(want) do
                if on and not have[k] then
                    out[#out + 1] = rec
                    break
                end
            end
        end
    end
    return out
end

-- Gives each record the group's class and spec boxes: one copy, no link.
function Store.MatchClassSpecs(group, recs)
    local function Copy(t)
        if type(t) ~= "table" then return nil end
        local o = {}
        for k, v in pairs(t) do o[k] = v end
        return o
    end
    for _, rec in ipairs(recs or {}) do
        if rec.c then
            rec.c.classes = Copy(group.c.classes)
            rec.c.specs = Copy(group.c.specs)
        end
    end
    Store.Dirty("load")
end

-- Everything under a layout: its groups, bars and free icons in member order,
-- each group followed by its icons and reminders.
function Store.LayoutDescendants(layout)
    local out = {}
    if not (layout and layout.type == "layout") then return out end
    for _, m in ipairs(Store.MembersOf(layout)) do
        out[#out + 1] = m
        if m.type == "group" then
            for _, ic in ipairs(Store.GroupMembers(m)) do out[#out + 1] = ic end
        end
    end
    return out
end

-- A layout's class / spec boxes and talent checks, offered to the items inside
-- it (UI\AD_LayoutFollow.lua). An item follows a change only where it carried
-- exactly the layout's old checks (a shared layout made on one class puts
-- them on every item); checks of its own stay, and so does its Load When.
do
    local function CopySet(t)
        if type(t) ~= "table" then return nil end
        local o = {}
        for k, v in pairs(t) do o[k] = v end
        return o
    end
    local function NonEmpty(t)
        return (type(t) == "table" and next(t) ~= nil) and t or nil
    end
    local function SameSet(a, b)
        if a == nil or b == nil then return a == b end
        for k, v in pairs(a) do if b[k] ~= v then return false end end
        for k, v in pairs(b) do if a[k] ~= v then return false end end
        return true
    end
    local function Mode(w) return w.talentMode == "any" and "any" or "all" end
    local function HasCls(w) return w.classes ~= nil or w.specs ~= nil end
    local function HasTal(w) return NonEmpty(w.talents) ~= nil or NonEmpty(w.talentsNot) ~= nil end
    local function ClsSame(a, b) return SameSet(a.classes, b.classes) and SameSet(a.specs, b.specs) end
    -- the talent sets plus the per-node tables that ride with them; a choice's
    -- option is copied but not compared, as items followed before carry none
    local TAL_KEYS = { "talents", "talentsNot", "talentEntry", "talentClass", "talentSpec" }
    local function TalSame(a, b)
        for _, k in ipairs(TAL_KEYS) do
            if k ~= "talentEntry" and not SameSet(NonEmpty(a[k]), NonEmpty(b[k])) then return false end
        end
        return Mode(a) == Mode(b)
    end
    local function CopyTal(to, from)
        for _, k in ipairs(TAL_KEYS) do to[k] = CopySet(from[k]) end
        to.talentMode = from.talentMode
    end

    -- the checks themselves, copied
    function Store.WhoOf(rec)
        local c = rec and rec.c or {}
        local w = { classes = CopySet(c.classes), specs = CopySet(c.specs) }
        CopyTal(w, c)
        return w
    end

    -- The items that carried the layout's old checks (old = Store.WhoOf before
    -- the change), each { rec, cls, tal }: which half to bring along. A half
    -- the layout did not set before, or did not change, moves nothing.
    function Store.WhoFollowers(layout, old)
        local out = {}
        if not (layout and layout.type == "layout" and old) then return out end
        local new = Store.WhoOf(layout)
        local cls = HasCls(old) and not ClsSame(old, new)
        local tal = HasTal(old) and not TalSame(old, new)
        if not (cls or tal) then return out end
        for _, d in ipairs(Store.LayoutDescendants(layout)) do
            local w = Store.WhoOf(d)
            local e = { rec = d, cls = cls and ClsSame(w, old), tal = tal and TalSame(w, old) }
            if e.cls or e.tal then out[#out + 1] = e end
        end
        return out
    end

    function Store.ApplyWho(layout, list)
        local c = layout.c or {}
        for _, e in ipairs(list or {}) do
            local dc = e.rec.c
            if dc then
                if e.cls then dc.classes, dc.specs = CopySet(c.classes), CopySet(c.specs) end
                if e.tal then CopyTal(dc, c) end
            end
        end
        Store.Dirty("load")
    end

    -- Items whose own class or spec boxes leave out some of the layout's (the
    -- group rule): a layout that loads everywhere leaves its items' boxes alone.
    function Store.LayoutClassStrays(layout)
        local out = {}
        if not (layout and layout.type == "layout" and layout.c) then return out end
        local want = AllowedSet(layout)
        if not want then return out end
        for _, rec in ipairs(Store.LayoutDescendants(layout)) do
            local have = rec.c and AllowedSet(rec)
            if have then
                for k, on in pairs(want) do
                    if on and not have[k] then
                        out[#out + 1] = rec
                        break
                    end
                end
            end
        end
        return out
    end

    -- "Match the layout": its class and spec boxes, and its talent checks when
    -- it has any (an item's own talent gate stays under a layout with none).
    function Store.MatchLayout(layout, recs)
        local c = layout.c or {}
        local tal = HasTal(c)
        for _, rec in ipairs(recs or {}) do
            if rec.c then
                rec.c.classes, rec.c.specs = CopySet(c.classes), CopySet(c.specs)
                if tal then CopyTal(rec.c, c) end
            end
        end
        Store.Dirty("load")
    end
end

function Store.SetClassSpecs(rec, classTag, on)
    if Specless() then
        local set = MaterializeClassSet(rec)
        set[classTag] = on and true or nil
        WriteClassSet(rec, set)
        return
    end
    local set = MaterializeSpecSet(rec)
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if cls.tag == classTag then
            for _, sp in ipairs(cls.specs) do
                set[sp.id] = on and true or nil
            end
        end
    end
    WriteSpecSet(rec, set)
end

-- derived badge text: no conditions = Shared; else the spec names
function Store.BadgeText(rec)
    -- the words as drawn: the addon's in the client's language (NS.AT read
    -- late: a core-only load has no theme), the game's names as they are
    local AT = NS.AT
    local Tr = (AT and AT.Tr) or function(s) return s end
    local c = rec.c
    local parts = {}
    if c.classes then
        -- class sets are first-class on spec-less realms: name them
        local n = 0
        for _ in pairs(c.classes) do n = n + 1 end
        if n == 0 then
            parts[#parts + 1] = Tr("nowhere")
        elseif n > 3 then
            parts[#parts + 1] = Tr("%d classes"):format(n)
        else
            for tag in pairs(c.classes) do
                local nm
                for _, cls in ipairs(Store.ClassSpecMatrix()) do
                    if cls.tag == tag then nm = cls.name end
                end
                parts[#parts + 1] = nm or tag
            end
            table.sort(parts)
        end
    end
    if c.specs and Specless() then
        -- retail import remnant: ignored by IsLoaded here, so say nothing
    elseif c.specs then
        -- matrix sets can span many classes: compress long lists
        local n = 0
        for _ in pairs(c.specs) do n = n + 1 end
        if n == 0 then
            parts[#parts + 1] = Tr("nowhere")
        elseif n > 4 then
            parts[#parts + 1] = Tr("%d specs"):format(n)
        else
            local names = {}
            local byID = GetSpecializationInfoForSpecID or GetSpecializationInfoByID
            for specID in pairs(c.specs) do
                local name
                if byID then
                    local _, nm = byID(specID)
                    name = nm
                end
                names[#names + 1] = name or tostring(specID)
            end
            table.sort(names)
            for _, nm in ipairs(names) do parts[#parts + 1] = nm end
        end
    end
    -- role and hero sets are ignored on a spec-less client, like the specs
    if c.roles and not Specless() then
        local words = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
        local names = {}
        for role in pairs(c.roles) do names[#names + 1] = Tr(words[role] or role) end
        table.sort(names)
        parts[#parts + 1] = (#names == 0) and Tr("nowhere") or table.concat(names, ", ")
    end
    if c.heroes and not Specless() then
        local n, names = 0, {}
        local cat = NS.TalentCatalog
        for id in pairs(c.heroes) do
            n = n + 1
            local nm = cat and cat.HeroName and cat.HeroName(id)
            names[#names + 1] = nm or Tr("hero %s"):format(id)
        end
        if n == 0 then
            parts[#parts + 1] = Tr("nowhere")
        elseif n > 2 then
            parts[#parts + 1] = Tr("%d hero trees"):format(n)
        else
            table.sort(names)
            parts[#parts + 1] = table.concat(names, ", ")
        end
    end
    if c.chars then parts[#parts + 1] = Tr("chars") end
    if c.factions then
        local list = {}
        for fac in pairs(c.factions) do list[#list + 1] = Tr(fac) end
        table.sort(list)
        parts[#parts + 1] = (#list == 0) and Tr("nowhere") or table.concat(list, ", ")
    end
    if #parts == 0 then return Tr("Shared"), false end
    return table.concat(parts, ", "), true
end

function Store.ToggleCharCondition(rec)
    local c = rec.c
    local me = CharKey()
    if not c.chars then
        c.chars = { [me] = true }
    elseif c.chars[me] then
        c.chars = nil                    -- back to all characters
    else
        c.chars[me] = true
    end
    Store.Dirty("load")
end

-- Drops the whole character lock. A server rename or transfer orphans CharKey
-- snapshots, and an orphaned lock hides the record on every character; the
-- options panel offers this as the way out when it detects that state.
function Store.ClearCharCondition(rec)
    if rec.c.chars then
        rec.c.chars = nil
        Store.Dirty("load")
    end
end

-- Creating, moving and deleting records

-- The screen centre's offset from a layout's centre, in the layout's own
-- units: its container carries the layout's scale, so UIParent's centre is
-- divided by it first. 0, 0 while the frame has no rect.
local function ScreenCentreIn(layoutId)
    local LE = NS.LayoutEngine
    local lf = LE and LE.GetLayoutFrame and LE.GetLayoutFrame(layoutId)
    if not (lf and lf.GetCenter) then return 0, 0 end
    local ux, uy = UIParent:GetCenter()
    local lx, ly = lf:GetCenter()
    if not (ux and lx) then return 0, 0 end
    local k = 1
    if lf.GetEffectiveScale then
        local ls, us = lf:GetEffectiveScale(), UIParent:GetEffectiveScale()
        if type(ls) == "number" and type(us) == "number" and ls > 0 and us > 0 then k = ls / us end
    end
    return math.floor(ux / k - lx + 0.5), math.floor(uy / k - ly + 0.5)
end

-- Where a new thing appears: the screen centre in its parent's coordinates (a
-- layout's pos is from the screen centre; a group's, free icon's or bar's from
-- its layout's centre). Always the centre, even on top of another item: a new
-- item must be found where the player looks, never stepped down the screen. A
-- layout frame with no rect yet falls back to the layout's own centre.
local function CenterSpot(layoutId)
    if not layoutId then return 0, 0 end
    return ScreenCentreIn(layoutId)
end

function Store.NewLayout(name)
    local id = NewId()
    local sx, sy = CenterSpot(nil)
    DB.records[id] = {
        id = id, type = "layout",
        name = name or ("Layout " .. id),
        pos = { x = sx, y = sy },
        members = {}, o = {}, c = {},
    }
    Store.Dirty("tree")
    return DB.records[id]
end

-- The starter layout: three empty groups in a column under the character,
-- where cooldown rows usually sit. Offsets and icon sizes are for a screen
-- 1080 units tall and scale with this one, so the column lands in the same
-- place at any UI scale.
-- role: stamped on the group (starterRole), how it is found again whatever
-- its name says
local STARTER_ROWS = {
    { name = "Cooldowns", role = "cooldowns", kind = "cooldown", y = -275, size = 42 },
    { name = "Utility", role = "utility", kind = "cooldown", y = -320, size = 36 },
    { name = "Buffs", role = "buffs", kind = "aura", y = -365, size = 32 },
}
-- the New Layout page draws the template's preview from these
Store.STARTER_ROWS = STARTER_ROWS

function Store.NewStarterLayout(name)
    local rec = Store.NewLayout(name or "Starter Layout")
    -- the screen centre exactly: the placement is the point of the template
    rec.pos = { x = 0, y = 0 }
    local h = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if type(h) ~= "number" or h <= 0 then h = 768 end
    local k = h / 1080
    for _, row in ipairs(STARTER_ROWS) do
        local g = Store.NewGroup(rec.id, row.name, row.kind)
        g.starterRole = row.role
        g.pos = { x = 0, y = math.floor(row.y * k + 0.5) }
        local px = math.floor(row.size * k + 0.5)
        Store.SetOverride(g, "arrangement", "iconWidth", px)
        Store.SetOverride(g, "arrangement", "iconHeight", px)
    end
    return rec
end

-- Creation default for NewIcon and NewBar: the new record loads only for its
-- creator's spec (class on spec-less realms, where a spec set could never
-- pass); the user widens it from Load Conditions. Groups and layouts stay
-- shared: only the leaves are locked.
local function ScopeToCreator(rec)
    local spec = (not Specless()) and Store.CurSpecID() or nil
    if spec then
        rec.c.specs = { [spec] = true }
        return
    end
    -- spec-less realms, and a retail starter spec no matrix box shows
    local tag = ClassTag()
    if tag then rec.c.classes = { [tag] = true } end
end

-- A creation-template value: the record gets it unless a saved default or its
-- layout's look sets that field; both win over the template.
local function TemplateSet(rec, section, field, value)
    local nd = DB.newDefaults[FamilyKey(rec)]
    if nd and nd[section] and nd[section][field] ~= nil then return end
    local li = InhOf(rec)
    if li and li[section] and li[section][field] ~= nil then return end
    rec.o[section] = rec.o[section] or {}
    rec.o[section][field] = value
end

-- A custom bar switched to its stacks gets the stack marks a new stack bar is
-- born with, unless its ticks were set by hand; switched back to its timer,
-- those marks go (every point of a timer is every second).
function Store.StackModeTicks(rec, toStack)
    local o = rec.o and rec.o.ticks
    if toStack then
        if o and o.ticksShow ~= nil then return end
        TemplateSet(rec, "ticks", "ticksShow", true)
        TemplateSet(rec, "ticks", "tickMode", "all")
    elseif o and o.ticksShow == true and o.tickMode == "all" then
        o.ticksShow, o.tickMode = nil, nil
        if next(o) == nil then rec.o.ticks = nil end
    end
end

-- ArcUI v1's pulse spot, 120 above the screen centre, measured from the
-- layout's centre as CenterSpot does (no step-down: it is the one spot).
local function PulseSpot(layoutId)
    local x, y = ScreenCentreIn(layoutId)
    return x, y + 120
end

function Store.NewGroup(layoutId, name, groupKind)
    local layout = Store.Get(layoutId)
    if not layout or layout.type ~= "layout" then return nil end
    local id = NewId()
    local kind = (groupKind == "aura" or groupKind == "reminder" or groupKind == "bar" or groupKind == "aurabar"
        or groupKind == "trinket")
        and groupKind or "cooldown"
    local sx, sy
    if kind == "reminder" then
        sx, sy = PulseSpot(layoutId)
    else
        sx, sy = CenterSpot(layoutId)
    end
    local rec = {
        id = id, type = "group",
        name = name or ("Group " .. id),
        groupKind = kind,
        layoutId = layoutId,
        pos = { x = sx, y = sy },
        members = {}, o = {}, c = {},
    }
    DB.records[id] = rec
    -- v1's pulse window sat over the rest of the UI
    if kind == "reminder" then TemplateSet(rec, "frame", "strata", "HIGH") end
    -- a Bar Group is made to pack its bars
    if kind == "bar" or kind == "aurabar" then TemplateSet(rec, "barStack", "closeGaps", true) end
    -- a new Trinket Group puts each bag trinket over the slot it swaps into, with no notes under the icons and a bag
    -- badge on the trinkets in the bags
    if kind == "trinket" then
        TemplateSet(rec, "trinketGroup", "bagPlace", "slot")
        TemplateSet(rec, "trinketGroup", "notes", false)
        TemplateSet(rec, "trinketGroup", "bagBadge", true)
    end
    layout.members[#layout.members + 1] = id
    Store.Dirty("tree")
    return rec
end

-- An aura group that shows every aura on one unit (Drivers\AD_DriverUnitAuras.lua)
-- instead of its own aura icons; the icons it had stay its members, undrawn.
function Store.ShowsAll(group)
    return group ~= nil and group.type == "group" and group.groupKind == "aura"
        and Store.Resolve(group, "unitAuras", "shows") == "unit"
end

-- Which icons a group takes: an aura group aura icons (none while it shows
-- every aura on a unit), a cooldown group any (aura icons sit in it as solid
-- slots), a reminder group none (its members are made for it: reminders by
-- Store.NewReminder, aura reminders by Store.NewAuraReminder; its row is no
-- grid, so nothing drags or moves in).
function Store.GroupTakes(group, kind)
    if not group then return false end
    if group.groupKind == "aura" then return kind == "aura" and not Store.ShowsAll(group) end
    if group.groupKind == "reminder" or Store.IsBarGroup(group) or group.groupKind == "trinket" then return false end
    return true
end

-- A Trinket Group's picks (Drivers\AD_TrinketGroup.lua), item IDs only: tracked = { [itemID] = true },
-- slotOf = { [itemID] = "slot13" | "slot14" } (none = either slot), order = { slot13 = { itemID, ... },
-- slot14 = { ... } } (each slot's swap order), fallback = { slot13 = itemID, slot14 = itemID },
-- seeded (the first draw ticked what the player carried).
-- A trinket's seconds by item ID (swap in at, keep on after use): whole seconds, 0 to 600.
function Store.CleanKeep(src)
    local out = {}
    for k, v in pairs(type(src) == "table" and src or {}) do
        local id, n = tonumber(k), tonumber(v)
        if id and id > 0 and id == math.floor(id) and n and n >= 0 and n <= 600 then out[id] = math.floor(n) end
    end
    return out
end

-- A slot's sequence (Drivers\AD_TrinketGroup.lua): up to 8 entries { id, on, n, stay, key, ands }. on is the timing;
-- ands, up to 4 lines that must all hold: { k = kind } plus, by kind, pids / pnames (the dungeons or raids it names,
-- side by side), pid / pname (a place), classes (a set of class tags), biomes (a set of biome keys) or the Load Conditions talent shape (talents,
-- talentsNot, talentEntry, talentMode). A trinket may sit in one slot's list more than once (copies with their own
-- rules); seen: items to leave out. Entries saved before And lines
-- (on = "while" with w, on = "place") become Any time with that one line.
Store.SEQ_ON = { ready = true, early = true, always = true, ["while"] = true, key = true, click = true, place = true,
    biome = true }
Store.SEQ_AND = { dungeon = true, raidInstance = true, battleground = true, arena = true, encounter = true, place = true,
    mounted = true, flying = true, swimming = true, resting = true, instance = true, openWorld = true, class = true,
    talents = true, spec = true, biome = true }
Store.SET_ON = { always = true, key = true, click = true }
Store.SEQ_AND_MAX = 4

local function CleanName(v) return (type(v) == "string" and #v <= 64 and v ~= "") and v or nil end
local function CleanNum(v)
    v = tonumber(v)
    return (v and v > 0) and math.floor(v) or nil
end

function Store.CleanAndLine(l)
    if type(l) ~= "table" or not Store.SEQ_AND[l.k] then return nil end
    local x = { k = l.k }
    if l.k == "dungeon" or l.k == "raidInstance" then
        local ids, names = {}, {}
        for i, v in ipairs(type(l.pids) == "table" and l.pids or {}) do
            v = CleanNum(v)
            if v and #ids < 40 then
                ids[#ids + 1] = v
                names[#ids] = CleanName(type(l.pnames) == "table" and l.pnames[i]) or tostring(v)
            end
        end
        if #ids > 0 then x.pids, x.pnames = ids, names end
    elseif l.k == "place" then
        x.pid, x.pname = CleanNum(l.pid), CleanName(l.pname)
    elseif l.k == "class" then
        local set, n = {}, 0
        for tag, on in pairs(type(l.classes) == "table" and l.classes or {}) do
            if on == true and type(tag) == "string" and #tag <= 16 and n < 13 then set[tag], n = true, n + 1 end
        end
        if n > 0 then x.classes = set end
    elseif l.k == "biome" then
        local set, n = {}, 0
        for key, on in pairs(type(l.biomes) == "table" and l.biomes or {}) do
            if on == true and type(key) == "string" and #key <= 16 and n < 12 then set[key], n = true, n + 1 end
        end
        if n > 0 then x.biomes = set end
    elseif l.k == "spec" then
        local set, n = {}, 0
        for id, on in pairs(type(l.specs) == "table" and l.specs or {}) do
            id = CleanNum(id)
            if on == true and id and n < 40 then set[id], n = true, n + 1 end
        end
        if n > 0 then x.specs = set end
    elseif l.k == "talents" then
        for _, f in ipairs({ "talents", "talentsNot" }) do
            local set, n = {}, 0
            for node, on in pairs(type(l[f]) == "table" and l[f] or {}) do
                node = CleanNum(node)
                if on == true and node and n < 40 then set[node], n = true, n + 1 end
            end
            if n > 0 then x[f] = set end
        end
        local ent = {}
        for node, id in pairs(type(l.talentEntry) == "table" and l.talentEntry or {}) do
            node, id = CleanNum(node), CleanNum(id)
            if node and id and ((x.talents and x.talents[node]) or (x.talentsNot and x.talentsNot[node])) then ent[node] = id end
        end
        if next(ent) then x.talentEntry = ent end
        if l.talentMode == "any" then x.talentMode = "any" end
    end
    return x
end

function Store.CleanSeq(src, seen)
    local out = {}
    seen = seen or {}
    local function Secs(v, d)
        v = tonumber(v)
        return (v and v >= 0 and v <= 600) and math.floor(v) or d
    end
    local mine, sets = {}, {}
    for _, e in ipairs(type(src) == "table" and src or {}) do
        local id = type(e) == "table" and tonumber(e.id)
        -- an Equipment Manager set, by its name
        local set = type(e) == "table" and CleanName(e.set)
        if set and not sets[set] and Store.SET_ON[e.on] and #out < 8 then
            sets[set] = true
            local ands = {}
            for _, l in ipairs(type(e.ands) == "table" and e.ands or {}) do
                local x = Store.CleanAndLine(l)
                if x and #ands < Store.SEQ_AND_MAX then ands[#ands + 1] = x end
            end
            out[#out + 1] = { set = set, on = e.on,
                key = (type(e.key) == "string" and #e.key <= 32 and e.key ~= "") and e.key or nil,
                ands = (#ands > 0) and ands or nil }
        elseif id and id > 0 and id == math.floor(id) and not seen[id] and Store.SEQ_ON[e.on] and #out < 8 then
            mine[id] = true
            local on = e.on
            local ands = {}
            -- an entry from before And lines: its condition is its first line
            if on == "while" then
                local single = CleanNum(e.pid)
                ands[1] = Store.CleanAndLine({ k = (type(e.w) == "string" and e.w) or "mounted",
                    pids = e.pids or (single and { single }), pnames = e.pnames or (single and { e.pname }) })
                on = "always"
            elseif on == "place" then
                ands[1] = Store.CleanAndLine({ k = "place", pid = e.pid, pname = e.pname })
                on = "always"
            end
            for _, l in ipairs(type(e.ands) == "table" and e.ands or {}) do
                local x = Store.CleanAndLine(l)
                if x and #ands < Store.SEQ_AND_MAX then ands[#ands + 1] = x end
            end
            out[#out + 1] = { id = id, on = on, n = Secs(e.n, 30), stay = Secs(e.stay, 20),
                key = (type(e.key) == "string" and #e.key <= 32 and e.key ~= "") and e.key or nil,
                ands = (#ands > 0) and ands or nil }
        end
    end
    for id in pairs(mine) do seen[id] = true end
    return out
end

-- The gear slots a Smart Gear Group may swap besides its trinkets (Drivers\AD_TrinketGroup.lua TG.GEAR, both games).
Store.GEAR_SLOTS = { "slot1", "slot2", "slot3", "slot15", "slot5", "slot9", "slot10", "slot6", "slot7", "slot8", "slot11",
    "slot12", "slot16", "slot17", "slot18" }

-- Swap rules belong to the slot (Core\AD_GearEngine.lua TG.RulesFor): DB.gear = {
--   char = { [charKey] = { class, spec, slots = { [key] = rules }, pick = { [key] = scope } } },
--   spec = { ["CLASS:specID"] = { [key] = rules } }, class = { [CLASS] = { [key] = rules } }, account = { [key] = rules },
--   seed = { [recId] = { [key] = rules } } (a group's or Smart Trinket's sequences from before, taken once per character),
--   took = { [charKey] = { ["recId:key"] = true } } }
-- key = an inventory slot ("slot13") or "sets" (Equipment Manager sets); rules = { seq, auto, notDead, notCasting, at }.
Store.RULE_SCOPES = { char = true, spec = true, class = true, account = true }

function Store.Gear()
    DB.gear = type(DB.gear) == "table" and DB.gear or {}
    return DB.gear
end

local function RuleKey(k)
    if k == "sets" then return true end
    local n = type(k) == "string" and tonumber(k:match("^slot(%d+)$"))
    return n ~= nil and n >= 1 and n <= 19
end
Store.RuleKey = RuleKey

-- One slot's rules, clean; nil when it holds nothing a default would not.
function Store.CleanSlotRules(r)
    if type(r) ~= "table" then return nil end
    local out = { seq = Store.CleanSeq(r.seq), auto = r.auto == true or nil, at = tonumber(r.at) }
    if r.notDead == false then out.notDead = false end
    if r.notCasting == false then out.notCasting = false end
    -- an emptied one keeps its stamp, so a mirrored copy (Smart Gear's own saved table) learns it was emptied
    if #out.seq == 0 and not out.auto and out.notDead == nil and out.notCasting == nil and not out.at then return nil end
    return out
end

-- A bucket's keys in one fixed order, so an item listed under two slots always stays in the same one.
local function RuleOrder(b)
    local out, seen = {}, {}
    for _, k in ipairs({ "slot13", "slot14" }) do
        if b[k] ~= nil then out[#out + 1], seen[k] = k, true end
    end
    for _, k in ipairs(Store.GEAR_SLOTS) do
        if b[k] ~= nil and not seen[k] then out[#out + 1], seen[k] = k, true end
    end
    local rest = {}
    for k in pairs(b) do
        if not seen[k] and RuleKey(k) then rest[#rest + 1] = k end
    end
    table.sort(rest)
    for _, k in ipairs(rest) do out[#out + 1] = k end
    return out
end

-- An item once per slot; the paired slot (the other trinket or ring) may hold it too.
local function CleanBucket(b)
    if type(b) ~= "table" then return {} end
    local out = {}
    for _, k in ipairs(RuleOrder(b)) do
        local r = b[k]
        if type(r) == "table" then
            out[k] = Store.CleanSlotRules({ seq = Store.CleanSeq(r.seq, {}), auto = r.auto, notDead = r.notDead,
                notCasting = r.notCasting, at = r.at })
        end
    end
    return out
end

function Store.CleanGear()
    local g = Store.Gear()
    local out = { char = {}, spec = {}, class = {}, account = CleanBucket(g.account), seed = {}, took = {} }
    for key, c in pairs(type(g.char) == "table" and g.char or {}) do
        if type(key) == "string" and type(c) == "table" then
            local pick = {}
            for k, s in pairs(type(c.pick) == "table" and c.pick or {}) do
                if RuleKey(k) and Store.RULE_SCOPES[s] and s ~= "char" then pick[k] = s end
            end
            out.char[key] = { class = type(c.class) == "string" and c.class or nil, spec = tonumber(c.spec),
                slots = CleanBucket(c.slots), pick = pick }
        end
    end
    for _, f in ipairs({ "spec", "class" }) do
        for key, b in pairs(type(g[f]) == "table" and g[f] or {}) do
            if type(key) == "string" then out[f][key] = CleanBucket(b) end
        end
    end
    for id, b in pairs(type(g.seed) == "table" and g.seed or {}) do
        id = tonumber(id)
        -- a seed lives while its group or icon does
        if id and DB.records[id] then out.seed[id] = CleanBucket(b) end
    end
    for key, t in pairs(type(g.took) == "table" and g.took or {}) do
        if type(key) == "string" and type(t) == "table" then
            out.took[key] = {}
            for k, v in pairs(t) do
                if v == true and type(k) == "string" then out.took[key][k] = true end
            end
        end
    end
    DB.gear = out
end

-- A record's sequences from before rules belonged to the slot: kept as a seed (seq / auto per slot key, the
-- owner's Not while dead / casting), taken by each character the first time it draws that record.
function Store.SeedRules(recId, seq, auto, notDead, notCasting)
    if not (DB and recId) then return end
    local g = Store.Gear()
    g.seed = type(g.seed) == "table" and g.seed or {}
    local raw = {}
    for k, q in pairs(type(seq) == "table" and seq or {}) do
        if RuleKey(k) then raw[k] = { seq = q } end
    end
    for k, on in pairs(type(auto) == "table" and auto or {}) do
        if RuleKey(k) and on == true then
            raw[k] = raw[k] or { seq = {} }
            raw[k].auto = true
        end
    end
    for _, r in pairs(raw) do r.notDead, r.notCasting = notDead, notCasting end
    local b = CleanBucket(raw)
    if next(b) then g.seed[recId] = b end
end

-- Saved before sequences (orders, While rules, a fallback): kept until the record draws and becomes sequences.
function Store.OldTrinketShape(t)
    return type(t.seq) ~= "table" and (t.order ~= nil or t.whileRules ~= nil or t.slotOf ~= nil or t.fallback ~= nil)
end

function Store.OldSmartShape(t)
    return type(t.seq) ~= "table" and (t.order ~= nil or t.whiles ~= nil or t.passive ~= nil)
end

function Store.CleanTrinket(rec)
    local t = rec.trinket
    if t == nil then return end
    if rec.type ~= "group" or rec.groupKind ~= "trinket" or type(t) ~= "table" then
        rec.trinket = nil
        return
    end
    local function Id(v)
        v = tonumber(v)
        return (v and v > 0 and v == math.floor(v)) and v or nil
    end
    if not Store.OldTrinketShape(t) then
        local tracked = {}
        for k, v in pairs(type(t.tracked) == "table" and t.tracked or {}) do
            if v == true and Id(k) then tracked[Id(k)] = true end
        end
        local gearOn = type(t.gear) == "table" and t.gear or {}
        -- rules belong to the slot now: a group's own sequences become a seed each character takes once
        local sw = type(rec.o) == "table" and type(rec.o.trinketSwap) == "table" and rec.o.trinketSwap or {}
        if type(t.seq) == "table" then
            Store.SeedRules(rec.id, t.seq, type(t.auto) == "table" and t.auto or {}, sw.notDead, sw.notCasting)
        end
        -- the group's swap switches went into its seed (here or when its old shape became sequences)
        sw.notDead, sw.notCasting, sw.auto = nil, nil, nil
        if type(rec.o) == "table" and rec.o.trinketSwap and next(rec.o.trinketSwap) == nil then rec.o.trinketSwap = nil end
        rec.trinket = { tracked = tracked, seeded = t.seeded == true or nil, membersMade = t.membersMade == true or nil,
            hideBagPassive = t.hideBagPassive == true or nil,
            autoKey = (type(t.autoKey) == "string" and #t.autoKey <= 32 and t.autoKey ~= "") and t.autoKey or nil, gear = {} }
        for _, s in ipairs(Store.GEAR_SLOTS) do
            if gearOn[s] == true then rec.trinket.gear[s] = true end
        end
        -- each slot's own Swaps on its own key, and bag items kept out of the bag row (still in their list)
        local keys, hide = type(t.slotKeys) == "table" and t.slotKeys or {}, type(t.hideBag) == "table" and t.hideBag or {}
        for s, k in pairs(keys) do
            local ok = s == "slot13" or s == "slot14"
            for _, gs in ipairs(Store.GEAR_SLOTS) do
                if gs == s then ok = true end
            end
            if not ok then k = nil end
            if type(k) == "string" and k ~= "" and #k <= 32 then
                rec.trinket.slotKeys = rec.trinket.slotKeys or {}
                rec.trinket.slotKeys[s] = k
            end
        end
        for k, v in pairs(hide) do
            if v == true and Id(k) then
                rec.trinket.hideBag = rec.trinket.hideBag or {}
                rec.trinket.hideBag[Id(k)] = true
            end
        end
        return
    end
    -- saved before sequences: kept as it was until the group draws and turns it into sequences
    local out = { tracked = {}, slotOf = {}, order = {}, fallback = {}, seeded = t.seeded == true or nil,
        membersMade = t.membersMade == true or nil, hideBagPassive = t.hideBagPassive == true or nil, whileRules = {},
        keep = Store.CleanKeep(t.keep), inAt = Store.CleanKeep(t.inAt) }
    for _, r in ipairs(type(t.whileRules) == "table" and t.whileRules or {}) do
        if type(r) == "table" and Id(r.id) and (r.slot == "slot13" or r.slot == "slot14")
            and type(r.when) == "string" and #r.when <= 32 and #out.whileRules < 12 then
            out.whileRules[#out.whileRules + 1] = { id = Id(r.id), slot = r.slot, when = r.when }
        end
    end
    for k, v in pairs(type(t.tracked) == "table" and t.tracked or {}) do
        if v == true and Id(k) then out.tracked[Id(k)] = true end
    end
    for k, v in pairs(type(t.slotOf) == "table" and t.slotOf or {}) do
        if Id(k) and (v == "slot13" or v == "slot14" or v == "none") then out.slotOf[Id(k)] = v end
    end
    for _, slot in ipairs({ "slot13", "slot14" }) do
        local list, seen = {}, {}
        local src = type(t.order) == "table" and t.order[slot]
        for _, v in ipairs(type(src) == "table" and src or {}) do
            local id = Id(v)
            if id and not seen[id] and #list < 40 then
                seen[id] = true
                list[#list + 1] = id
            end
        end
        out.order[slot] = list
        out.fallback[slot] = type(t.fallback) == "table" and Id(t.fallback[slot]) or nil
    end
    rec.trinket = out
end

-- A Smart Gear Icon (Drivers\AD_TrinketGroup.lua): an item icon of its slot's first use item that swaps that slot for
-- you. rec.smart = { slot = "slot13" | "slot14" | any Store.GEAR_SLOTS slot, autoKey, corner (the worn item's
-- picture while the use item waits), anim ("flip" | "none") }; one saved before sequences keeps its old order /
-- passive / whiles until it draws. Item icons only.
function Store.CleanSmart(rec)
    local t = rec.smart
    if t == nil then return end
    if rec.type ~= "icon" or rec.kind ~= "item" or type(t) ~= "table" then
        rec.smart = nil
        return
    end
    local function Id(v)
        v = tonumber(v)
        return (v and v > 0 and v == math.floor(v)) and v or nil
    end
    if not Store.OldSmartShape(t) then
        local slot = (t.slot == "slot14") and "slot14" or "slot13"
        for _, g in ipairs(Store.GEAR_SLOTS) do
            if t.slot == g then slot = g end
        end
        -- rules belong to the slot now: the icon's own sequence becomes a seed each character takes once
        if type(t.seq) == "table" then
            Store.SeedRules(rec.id, { [slot] = t.seq }, { [slot] = t.auto ~= false }, t.notDead, t.notCasting)
        end
        rec.smart = { slot = slot,
            autoKey = (type(t.autoKey) == "string" and #t.autoKey <= 32 and t.autoKey ~= "") and t.autoKey or nil,
            corner = t.corner ~= false, anim = (t.anim == "none") and "none" or "flip" }
        return
    end
    local order, seen = {}, {}
    for _, v in ipairs(type(t.order) == "table" and t.order or {}) do
        local id = Id(v)
        if id and not seen[id] and #order < 12 then
            seen[id] = true
            order[#order + 1] = id
        end
    end
    local ready = tonumber(t.readyAt)
    local whiles = {}
    for _, w in ipairs(type(t.whiles) == "table" and t.whiles or {}) do
        if type(w) == "table" and Id(w.id) and type(w.when) == "string" and #w.when <= 32 and #whiles < 6 then
            whiles[#whiles + 1] = { id = Id(w.id), when = w.when }
        end
    end
    rec.smart = {
        slot = (t.slot == "slot14") and "slot14" or "slot13",
        order = order,
        passive = Id(t.passive),
        auto = t.auto ~= false,
        readyAt = (ready == 0 or ready == 15 or ready == 60) and ready or 30,
        waitBuff = t.waitBuff ~= false,
        notDead = t.notDead ~= false,
        notCasting = t.notCasting ~= false,
        keep = Store.CleanKeep(t.keep),
        inAt = Store.CleanKeep(t.inAt),
        whiles = whiles,
        corner = t.corner ~= false,
        anim = (t.anim == "none") and "none" or "flip",
    }
end

-- A Trinket Group's own icons, made for it and never moved in from elsewhere: a worn slot is a trinket
-- icon (driver.slotID 13 / 14), a bag trinket an item icon (driver.itemID). Never locked to the creator.
function Store.NewTrinketMember(groupId, kind, driver, name)
    local g = Store.Get(groupId)
    if not (g and g.type == "group" and g.groupKind == "trinket") then return nil end
    if kind ~= "trinket" and kind ~= "item" then return nil end
    local id = NewId()
    local rec = {
        id = id, type = "icon", kind = kind, groupId = groupId,
        name = name or ("Icon " .. id),
        driver = driver or {}, o = {}, c = {},
    }
    g.members[#g.members + 1] = id
    Store.IconTemplate(rec, function(sec, fld, v) TemplateSet(rec, sec, fld, v) end)
    DB.records[id] = rec
    Store.Dirty("tree")
    return rec
end

-- A Bar Group's bars, in its order.
function Store.BarsOf(group)
    local out = {}
    for _, mid in ipairs(type(group.members) == "table" and group.members or {}) do
        local rec = DB.records[mid]
        if rec and rec.type == "bar" then out[#out + 1] = rec end
    end
    return out
end


-- A reminder group's reminders, in its member order.
function Store.RemindersOf(group)
    local out = {}
    for _, mid in ipairs(group.members or {}) do
        local rec = DB.records[mid]
        if rec and rec.type == "reminder" then out[#out + 1] = rec end
    end
    return out
end

-- A new trigger: ArcUI v1's (when ready, 3 seconds for the timed types) with
-- its sound off until picked, as every new option starts off. A weapon
-- enchant's starts on "when it's missing".
function Store.NewTrigger(kind)
    if kind == "enchant" then return { type = "enchant_missing", soundDisabled = true } end
    return { type = "when_ready", seconds = 3, soundDisabled = true }
end

-- A reminder made for a reminder group: kind "spell" or "item" and its ID, or
-- "enchant" and its hand ("main" or "off"). It loads for its creator's class
-- or spec, like a new icon, and starts with one trigger. Returns the record,
-- or nil (not a reminder group, no ID).
function Store.NewReminder(groupId, kind, id, name)
    local g = Store.Get(groupId)
    if not (g and g.type == "group" and g.groupKind == "reminder") then return nil end
    local driver
    if kind == "enchant" then
        local hand = (id == "off") and "off" or "main"
        driver = { hand = hand }
        name = name or ((hand == "off") and "Off Hand Enchant" or "Main Hand Enchant")
    else
        kind = (kind == "item") and "item" or "spell"
        id = tonumber(id)
        if not (id and id > 0) then return nil end
        id = math.floor(id)
        driver = { [(kind == "item") and "itemID" or "spellID"] = id }
        name = name or (((kind == "item") and "Item " or "Spell ") .. id)
    end
    local rid = NewId()
    local rec = {
        id = rid, type = "reminder", kind = kind, groupId = groupId,
        name = name, driver = driver,
        triggers = { Store.NewTrigger(kind) },
        o = {}, c = {},
    }
    ScopeToCreator(rec)
    g.members[#g.members + 1] = rid
    DB.records[rid] = rec
    Store.Dirty("tree")
    return rec
end

-- An aura reminder: an aura icon made for a reminder group, in the row beside
-- its pulse (Drivers\AD_DriverReminders.lua), showing only while its aura is
-- missing (Active opacity 0). Store.GroupTakes lets nothing else into a
-- reminder group, so this is the only way in. driver: an aura icon's.
function Store.NewAuraReminder(groupId, driver, name)
    local g = Store.Get(groupId)
    if not (g and g.type == "group" and g.groupKind == "reminder") then return nil end
    local id = NewId()
    local rec = {
        id = id, type = "icon", kind = "aura", groupId = groupId,
        name = name or ("Icon " .. id),
        driver = driver or {}, o = {}, c = {},
    }
    ScopeToCreator(rec)
    g.members[#g.members + 1] = id
    DB.records[id] = rec
    Store.SetOverride(rec, "auraActive", "activeAlpha", 0)
    Store.Dirty("tree")
    return rec
end

-- A reminder's triggers, cleaned: at most Schema.REMINDER_MAX_TRIGGERS, each
-- with a type its kind has and its outputs in range. A list left empty gets
-- one new trigger, so a reminder always has something to fire.
function Store.CleanTriggers(list, kind)
    local ench = kind == "enchant"
    local function Num(v, lo, hi)
        v = tonumber(v)
        if not v then return nil end
        if v < lo then v = lo elseif v > hi then v = hi end
        return v
    end
    local function Str(v, max)
        if type(v) ~= "string" or v == "" then return nil end
        return v:sub(1, max)
    end
    local types, anims, glows, curves = {}, {}, {}, { NONE = true, OUT = true, IN = true, IN_OUT = true }
    for _, v in ipairs(ench and Schema.REMINDER_ENCHANT_TRIGGERS or Schema.REMINDER_TRIGGERS) do types[v] = true end
    -- an item's use has no usable state to read
    if kind == "item" then
        for v in pairs(Schema.REMINDER_SPELL_ONLY) do types[v] = nil end
    end
    for _, v in ipairs(Schema.REMINDER_ANIMS) do anims[v] = true end
    for _, v in ipairs(Schema.REMINDER_GLOWS) do glows[v] = true end
    local out = {}
    for _, t in ipairs(type(list) == "table" and list or {}) do
        if #out >= Schema.REMINDER_MAX_TRIGGERS then break end
        if type(t) == "table" then
            local ty = types[t.type] and t.type or (ench and "enchant_missing" or "when_ready")
            -- an enchant can run for half an hour, so its warning can be that early
            local long = ty == "enchant_expiring"
            local c = {
                type = ty,
                seconds = Num(t.seconds, 0.1, long and 3600 or 600) or (ench and 60 or 3),
                soundDisabled = (t.soundDisabled == true) and true or nil,
                -- a weapon enchant has no proc glow to wait for
                requireProc = (not ench and t.requireProc == true) and true or nil,
                sound = Str(t.sound, 120),
                tts = Str(t.tts, 200),
                animStyle = (anims[t.animStyle] and t.animStyle ~= "default") and t.animStyle or nil,
                glowType = (glows[t.glowType] and t.glowType ~= "none") and t.glowType or nil,
            }
            -- nil = shown (v1's own reading); only an explicit false hides it
            if t.showIcon == false then c.showIcon = false end
            if ty == "enchant_charges" then c.count = math.floor(Num(t.count, 1, 999) or 5) end
            -- "Fire even while on cooldown" is When usable's alone; "Clear when
            -- it ends" belongs to the two types whose moment can end
            if ty == "when_usable" and t.ignoreCooldown == true then c.ignoreCooldown = true end
            if (ty == "when_usable" or ty == "on_proc") and t.clearOnEnd == true then c.clearOnEnd = true end
            local p = Num(t.priority, 0, 5)
            c.priority = (p and p >= 1) and math.floor(p + 0.5) or nil
            if type(t.glowColor) == "table" then
                c.glowColor = { Num(t.glowColor[1], 0, 1) or 0, Num(t.glowColor[2], 0, 1) or 0,
                    Num(t.glowColor[3], 0, 1) or 0, Num(t.glowColor[4], 0, 1) or 1 }
            end
            if t.overrideAnim == true then
                c.overrideAnim = true
                c.pulseDuration = Num(t.pulseDuration, 0.1, 600)
                c.animFadeSmoothing = curves[t.animFadeSmoothing] and t.animFadeSmoothing or nil
                c.animFlashSpeed = Num(t.animFlashSpeed, 0.03, 0.30)
                c.animZoomStart = Num(t.animZoomStart, 0.30, 1)
                c.animZoomPeak = Num(t.animZoomPeak, 1, 1.50)
                c.animZoomPopTime = Num(t.animZoomPopTime, 0.04, 0.40)
                c.animZoomSettleTime = Num(t.animZoomSettleTime, 0.02, 0.30)
            end
            out[#out + 1] = c
        end
    end
    if #out == 0 then out[1] = Store.NewTrigger(kind) end
    return out
end

-- Creation templates: the looks a new icon or bar of a kind is born with,
-- written on the record only (a saved default or its layout's look wins:
-- TemplateSet). put(section, field, value). The Defaults page reads them as a
-- kind's shipped values (Store.KindTemplate).
function Store.IconTemplate(rec, put)
    local kind = rec.kind
    -- a duration runs out towards 0, so its swipe fills as it goes; a spell
    -- or item cooldown keeps the normal one (it clears when usable)
    if kind == "totem" or kind == "enchant" or kind == "timer" then put("swipe", "reverse", true) end
    -- an ammo count is the icon's number: a new one starts in the centre
    if kind == "ammo" then put("text", "stackAnchor", "CENTER") end
end

-- destGroupId places the icon in a group; destGroupId == nil makes it a
-- free-position icon of layoutId
function Store.NewIcon(kind, driver, destGroupId, layoutId, name)
    local id = NewId()
    local rec = {
        id = id, type = "icon", kind = kind,
        name = name or ("Icon " .. id),
        driver = driver or {}, o = {}, c = {},
    }
    ScopeToCreator(rec)
    if destGroupId then
        local group = Store.Get(destGroupId)
        if not group or group.type ~= "group" then return nil end
        if not Store.GroupTakes(group, kind) then return nil end
        rec.groupId = destGroupId
        group.members[#group.members + 1] = id
    else
        local layout = Store.Get(layoutId)
        if not layout or layout.type ~= "layout" then return nil end
        rec.layoutId = layoutId
        local sx, sy = CenterSpot(layoutId)
        rec.pos = { x = sx, y = sy }
        layout.members[#layout.members + 1] = id
    end
    Store.IconTemplate(rec, function(sec, fld, v) TemplateSet(rec, sec, fld, v) end)
    DB.records[id] = rec
    Store.Dirty("tree")
    return rec
end

-- A range bar's own bands, cleaned: each { text, color, off, checks }, a check
-- { kind = "spell", id, want } or { kind = "yd", yd, want } with yd one of
-- Schema.RANGE_YARDS; at most RANGE_MAX_BANDS bands of RANGE_MAX_CHECKS checks.
-- A spell check with no ID yet is dropped. nil when no band is left.
function Store.CleanRangeBands(list)
    if type(list) ~= "table" then return nil end
    local yards = {}
    for _, y in ipairs(Schema.RANGE_YARDS or {}) do yards[y] = true end
    local maxB, maxC = Schema.RANGE_MAX_BANDS or 8, Schema.RANGE_MAX_CHECKS or 4
    local function Unit(v, dflt)
        v = tonumber(v)
        if not v then return dflt end
        return math.max(0, math.min(1, v))
    end
    local out = {}
    for _, b in ipairs(list) do
        if type(b) == "table" and #out < maxB then
            local c = type(b.color) == "table" and b.color or {}
            local nb = {
                text = (type(b.text) == "string") and Store.CutText(b.text, 40) or "",
                color = { Unit(c[1], 0.5), Unit(c[2], 0.5), Unit(c[3], 0.5), Unit(c[4], 1) },
                off = (b.off == true) or nil,
                checks = {},
            }
            for _, k in ipairs(type(b.checks) == "table" and b.checks or {}) do
                if type(k) == "table" and #nb.checks < maxC then
                    local want = k.want == true
                    if k.kind == "spell" then
                        local id = tonumber(k.id)
                        if id and id > 0 then
                            nb.checks[#nb.checks + 1] = { kind = "spell", id = math.floor(id), want = want }
                        end
                    elseif k.kind == "yd" and yards[tonumber(k.yd) or 0] then
                        nb.checks[#nb.checks + 1] = { kind = "yd", yd = tonumber(k.yd), want = want }
                    end
                end
            end
            out[#out + 1] = nb
        end
    end
    if #out == 0 then return nil end
    return out
end

-- A swing bar's ability colours (rec.driver.swingColors), in priority order:
-- at most Schema.SWING_COLOR_MAX rules, each a positive spell ID or none yet
-- (kept, so a rule being set up survives), when it applies ("queued" or
-- "cast") and a colour. nil when there are none.
function Store.CleanSwingColors(list)
    if type(list) ~= "table" then return nil end
    local max = Schema.SWING_COLOR_MAX or 8
    local d = Schema.SWING_COLOR_DEFAULT or { 1, 0.55, 0.15, 1 }
    local function Unit(v, dflt)
        v = tonumber(v)
        if not v then return dflt end
        return math.max(0, math.min(1, v))
    end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and #out < max then
            local id = tonumber(r.id)
            local c = type(r.color) == "table" and r.color or {}
            out[#out + 1] = {
                id = (id and id > 0) and math.floor(id) or nil,
                when = (r.when == "cast") and "cast" or "queued",
                color = { Unit(c[1], d[1]), Unit(c[2], d[2]), Unit(c[3], d[3]), Unit(c[4], 1) },
            }
        end
    end
    if #out == 0 then return nil end
    return out
end

-- A resource bar's state rows (Conditions > By State, Bars\AD_ResColors.lua):
-- each kept up to the cap, its "when" one the runtime knows, its colours in
-- range, its spells whole positive IDs, its value a whole number, its glow
-- sparse. The aura pick (the aura icons' shape) is kept as it is, as the bar
-- glows keep theirs. A rule from before the table (one spell, one colour)
-- takes this shape.
Store.RES_STATE_WHEN = { enough = true, usable = true, ready = true, recharging = true, cooldown = true,
    up = true, missing = true, below = true, above = true, full = true, ["while"] = true }
Store.RES_SPELL_WHEN = { enough = true, usable = true, ready = true, recharging = true, cooldown = true }
local function ResUnit(v, dflt)
    v = tonumber(v)
    if not v then return dflt end
    return math.max(0, math.min(1, v))
end
local function ResColor(c, d)
    if type(c) ~= "table" then return nil end
    return { ResUnit(c[1], d[1]), ResUnit(c[2], d[2]), ResUnit(c[3], d[3]), ResUnit(c[4], 1) }
end

-- a row's glow: its style and colour, then only the tuning that differs from
-- the bar glows' defaults, each in the bar glows' range
function Store.CleanRowGlow(g)
    if type(g) ~= "table" then return nil end
    local gf = Schema.bar.glows.fields
    local out = { style = (g.style == "autocast") and "autocast" or "pixel",
        color = ResColor(g.color, gf.barGlowColor.d) or nil,
        combat = (g.combat == true) or nil }
    for key, field in pairs(Schema.RES_GLOW_KEYS) do
        local def = gf[field]
        local v = tonumber(g[key])
        if v and def then
            if def.t == "int" then v = math.floor(v + 0.5) end
            v = math.max(def.min, math.min(def.max, v))
            if v ~= def.d then out[key] = v end
        end
    end
    return out
end

function Store.CleanResStates(list)
    if type(list) ~= "table" then return nil end
    local max = Schema.RES_STATE_MAX or 12
    local maxSp = Schema.RES_STATE_SPELLS or 8
    local d = Schema.RES_COLOR_DEFAULT or { 0.66, 0.42, 1, 1 }
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and #out < max then
            -- the rule shape before the table: one spell, one colour
            if r.fill == nil and type(r.color) == "table" then r.fill = r.color end
            if r.rowSpells == nil and r.cdSpellID ~= nil then r.rowSpells = { r.cdSpellID } end -- raw-id: typed IDs, each resolved when a row is read
            if r.follow == nil and r.cdFollowRank == false then r.follow = false end
            r.color, r.cdSpellID, r.cdFollowRank = nil, nil, nil
            r.when = Store.RES_STATE_WHEN[r.when] and r.when or "enough"
            local w = r.when
            if Store.RES_SPELL_WHEN[w] then
                local ids = {}
                for _, v in ipairs(type(r.rowSpells) == "table" and r.rowSpells or {}) do
                    local n = tonumber(v)
                    if n and n > 0 and #ids < maxSp then ids[#ids + 1] = math.floor(n) end
                end
                r.rowSpells = (#ids > 0) and ids or nil
                if r.follow ~= false then r.follow = nil end
                r.mark = (r.mark == true) or nil
            else
                r.rowSpells, r.follow, r.mark = nil, nil, nil
            end
            if w == "below" or w == "above" then
                local v = tonumber(r.value)
                r.value = v and math.max(0, math.floor(v + 0.5)) or 50
                r.units = (r.units == true) or nil
            else
                r.value, r.units = nil, nil
            end
            -- a condition row's one condition key; a key this client lacks is kept, it decides nothing here
            if w == "while" and type(r.cond) == "string" and r.cond:match("^[%w_]+$") and #r.cond <= 40 then
                -- kept
            else
                r.cond = nil
            end
            r.fill = ResColor(r.fill, d)
            -- the gradient's end under that fill (nil: the bar's own)
            r.grad = r.fill and ResColor(r.grad, d) or nil
            -- an aura row's state is never read, so it has no text colour
            r.text = (w ~= "up" and w ~= "missing") and ResColor(r.text, { 1, 1, 1, 1 }) or nil
            r.glow = Store.CleanRowGlow(r.glow)
            -- the one power the row is for; none: all of them
            if type(r.power) ~= "number" then r.power = nil end
            out[#out + 1] = r
        end
    end
    if #out == 0 then return nil end
    return out
end

-- Before the States table a resource bar coloured itself in four places:
-- Power Colors, Text Colors, the colour rules and the cost ticks' spells, and
-- glowed from the Glows sub-tab. Once per bar (rec.driver.statesV) and for
-- each of its looks, those become rows that show what they showed, read
-- through the bar's layout and saved defaults as the bar read them; the bar's
-- own copies of them go. Runs in Normalize (logins and imports) and before
-- any read of a bar's rows.
Store.RES_STATES_V = 1
local function ResCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = ResCopy(x) end
    return t
end
local function ResSame(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not ResSame(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end
-- the sections a look or the bar may carry that the rows replace
local RES_MOVED = { powerthresholds = true, ptextcolors = true, glows = true }

-- One band set (Power Colors "pth", Text Colors "ptx") as rows, in the order
-- that gives each value the band it had: at or below, the lowest value on
-- top; at or above, the highest. key: "fill" or "text".
local function BandRows(R, sec, pre, key, rows)
    if R(sec, pre .. "Enabled") ~= true then return end
    local below = (R(sec, pre .. "Direction") or "below") ~= "above"
    local units = R(sec, pre .. "Absolute") == true
    local n = math.floor(tonumber(R(sec, pre .. "Count")) or 3)
    n = math.max(1, math.min(4, n))
    local bands, at = {}, {}
    for i = 2, 1 + n do
        local v = math.floor((tonumber(R(sec, pre .. i .. "Value")) or 0) + 0.5)
        -- the curve drew no band at 0 or at the full bar
        if v > 0 and (units or v < 100) then
            -- a value two bands share keeps the later one
            if at[v] then bands[at[v]].c = R(sec, pre .. i .. "Color")
            else
                bands[#bands + 1] = { v = v, c = R(sec, pre .. i .. "Color") }
                at[v] = #bands
            end
        end
    end
    table.sort(bands, function(a, b)
        if below then return a.v < b.v end
        return a.v > b.v
    end)
    for _, b in ipairs(bands) do
        rows[#rows + 1] = { when = below and "below" or "above", value = b.v, units = units or nil,
            [key] = ResCopy(type(b.c) == "table" and b.c or { 1, 1, 1, 1 }) }
    end
end

-- The rows that show what a resource bar's old settings show, read through
-- Store.Resolve as the bar (or the look being read) reads them now.
local function OldResRows(rec)
    local function R(s, f) return Store.Resolve(rec, s, f) end
    local rows = {}
    -- the colour rules first: they won over the bands
    local rules = rec.driver and rec.driver.resColors
    if R("rescolors", "resColorsOn") == true and type(rules) == "table" then
        for _, r in ipairs(rules) do
            if type(r) == "table" then rows[#rows + 1] = ResCopy(r) end
        end
    end
    -- the full colour was the curve's last step, over every band
    if R("powerthresholds", "pthFullEnabled") == true then
        rows[#rows + 1] = { when = "full", fill = ResCopy(R("powerthresholds", "pthFullColor") or { 0, 1, 0, 1 }) }
    end
    BandRows(R, "powerthresholds", "pth", "fill", rows)
    BandRows(R, "ptextcolors", "ptx", "text", rows)
    -- each switched-on glow: its trigger and the aura or spell it watched
    local picks = rec.driver and rec.driver.glows
    local count = math.max(1, math.min(3, math.floor(tonumber(R("glows", "barGlowCount")) or 1)))
    local gf = Schema.bar.glows.fields
    for k = 1, count do
        local suf = (k > 1) and tostring(k) or ""
        if R("glows", "barGlow" .. suf) == true then
            local when = R("glows", "barGlowWhen" .. suf) or "up"
            local pick = type(picks) == "table" and type(picks[k]) == "table" and picks[k] or {}
            local glow = { style = (R("glows", "barGlowType" .. suf) == "autocast") and "autocast" or "pixel",
                color = ResCopy(R("glows", "barGlowColor" .. suf) or gf.barGlowColor.d),
                combat = R("glows", "barGlowCombatOnly" .. suf) == true or nil }
            for key, field in pairs(Schema.RES_GLOW_KEYS) do glow[key] = R("glows", field .. suf) end
            local row
            if when == "up" or when == "missing" then
                row = { when = when, glow = glow }
                for key, v in pairs(pick) do
                    if key ~= "own" and key ~= "cdOwn" and key ~= "cdSpellID" and key ~= "cdFollowRank" then
                        row[key] = ResCopy(v)
                    end
                end
            else
                local sid = tonumber(pick.cdSpellID)
                if sid and sid > 0 then
                    row = { when = when, rowSpells = { math.floor(sid) }, glow = glow }
                    if pick.cdFollowRank == false then row.follow = false end
                end
            end
            if row then rows[#rows + 1] = row end
        end
    end
    -- the cost ticks' spells: one row that marks them, while ticks showed
    local list = R("ticks", "tickSpells")
    if R("ticks", "ticksShow") == true and type(list) == "string" and list ~= "" then
        local ids = {}
        for id in list:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
        if #ids > 0 then rows[#rows + 1] = { when = "enough", rowSpells = ids, mark = true } end
    end
    return Store.CleanResStates(rows)
end

-- "Color the text too" coloured the texts only while the bands drew
local function OldTextFill(rec)
    local function R(s, f) return Store.Resolve(rec, s, f) end
    return R("powerthresholds", "pthText") == true
        and (R("powerthresholds", "pthEnabled") == true or R("powerthresholds", "pthFullEnabled") == true)
end

-- what the rows replace, out of one section table set (the bar's overrides or a look's)
local function DropOld(set)
    if type(set) ~= "table" then return end
    for s in pairs(RES_MOVED) do set[s] = nil end
    if type(set.ticks) == "table" then
        set.ticks.tickSpells = nil
        if next(set.ticks) == nil then set.ticks = nil end
    end
    if type(set.rescolors) == "table" then
        set.rescolors.resColorsOn = nil
        if next(set.rescolors) == nil then set.rescolors = nil end
    end
end

-- a look's set carries something the rows replace
local function TouchesOld(set)
    for s in pairs(RES_MOVED) do
        if set[s] ~= nil then return true end
    end
    return (type(set.ticks) == "table" and (set.ticks.tickSpells ~= nil or set.ticks.ticksShow ~= nil))
        or (type(set.rescolors) == "table" and set.rescolors.resColorsOn ~= nil)
end

function Store.ConvertResStates(rec)
    if not (rec and rec.type == "bar" and rec.barKind == "resource") then return end
    if type(rec.driver) ~= "table" then rec.driver = {} end
    local d = rec.driver
    if d.statesV == Store.RES_STATES_V then return end
    d.statesV = Store.RES_STATES_V
    rec.o = rec.o or {}
    local LK = NS.Looks
    local editing = LK and LK.editing[rec.id]
    -- the bar's own settings, no look in play
    if LK then LK.editing[rec.id] = LK.BASE end
    local base = OldResRows(rec)
    local baseText = OldTextFill(rec)
    -- each look that changed what the rows replace: its own rows where they differ
    local lk = type(rec.looks) == "table" and rec.looks or nil
    if lk and LK then
        local by = lk.by
        for _, mode in ipairs(Schema.LOOK_MODES) do
            local sets = lk[mode]
            if type(sets) == "table" then
                for key, set in pairs(sets) do
                    if type(set) == "table" and TouchesOld(set) then
                        lk.by = mode
                        LK.editing[rec.id] = key
                        local rows = OldResRows(rec)
                        if not ResSame(rows, base) then set.resColors = rows or {} end
                        local tf = OldTextFill(rec)
                        if tf ~= baseText then
                            set.rescolors = type(set.rescolors) == "table" and set.rescolors or {}
                            set.rescolors.resTextFill = tf
                        end
                        DropOld(set)
                    end
                end
            end
        end
        lk.by = by
    end
    if LK then LK.editing[rec.id] = editing end
    d.resColors = base
    d.glows = nil
    DropOld(rec.o)
    if baseText then
        rec.o.rescolors = rec.o.rescolors or {}
        rec.o.rescolors.resTextFill = true
    end
end

-- A swing bar's next-swing abilities: the spell IDs in order (whole positive
-- ones; none = nil) and each one's rank pick by position (0 any rank, -1 the
-- highest, 1..SWING_ABIL_MAX_RANK that rank; anything else reads 0), the picks
-- nil while every one is "any rank". Nothing is capped: the list is the
-- player's, the editor's limit only stops adding.
function Store.CleanSwingAbils(ids, picks)
    if type(ids) ~= "table" then return nil, nil end
    local maxRank = Schema.SWING_ABIL_MAX_RANK or 20
    local outI, outP, any = {}, {}, false
    for i, id in ipairs(ids) do
        local n = tonumber(id)
        if n and n > 0 then
            local p = math.floor(tonumber(type(picks) == "table" and picks[i] or 0) or 0)
            if p < -1 or p > maxRank then p = 0 end
            outI[#outI + 1], outP[#outP + 1] = math.floor(n), p
            if p ~= 0 then any = true end
        end
    end
    if #outI == 0 then return nil, nil end
    return outI, any and outP or nil
end

-- A custom item's rules (rec.driver.rules on a timer icon or bar), cleaned: at
-- most Schema.CUSTOM_MAX_RULES, each with a known trigger and action, every
-- number in range. nil stays nil (a record that never had rules); an empty
-- list stays a list, so a bar whose migrated rule was removed is not folded again.
function Store.CleanRules(list)
    if type(list) ~= "table" then return nil end
    local whens = {}
    for _, g in ipairs(Schema.CUSTOM_TRIGGER_GROUPS) do
        for _, k in ipairs(g.list) do whens[k] = true end
    end
    for _, k in ipairs(Schema.CUSTOM_TARGET_TRIGGERS) do whens[k] = true end
    -- the Sound item's own triggers: a condition's edge and an aura's moments
    for _, g in ipairs(Schema.SOUND_TRIGGER_GROUPS or {}) do
        for _, k in ipairs(g.list) do whens[k] = true end
    end
    local units = {}
    for _, u in ipairs(Schema.SOUND_AURA_UNITS or {}) do units[u] = true end
    local acts, modes = {}, {}
    for _, v in ipairs(Schema.CUSTOM_ACTIONS) do acts[v] = true end
    for _, v in ipairs(Schema.CUSTOM_DECK_ACTIONS or {}) do acts[v] = true end
    for _, v in ipairs(Schema.CUSTOM_START_MODES) do modes[v] = true end
    local function Whole(v, lo, hi)
        v = tonumber(v)
        if not v then return nil end
        v = math.floor(v)
        if v < lo or v > hi then return nil end
        return v
    end
    local function Num(v, lo, hi)
        v = tonumber(v)
        if not v then return nil end
        if v < lo then v = lo elseif v > hi then v = hi end
        return v
    end
    local function Str(v, max)
        if type(v) ~= "string" or v == "" then return nil end
        return v:sub(1, max)
    end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and #out < Schema.CUSTOM_MAX_RULES then
            local c = {
                when = whens[r.when] and r.when or "cast",
                spellID = Whole(r.spellID, 1, 1e9),
                pet = (r.pet == true) and true or nil,
                ignoreCooldown = (r.ignoreCooldown == true) and true or nil,
                slot = Whole(r.slot, 1, 4),
                srcId = Whole(r.srcId, 1, 1e12),
                combat = (r.combat == "in" or r.combat == "out") and r.combat or nil,
                talent = Whole(r.talent, 1, 1e9),
                spec = Whole(r.spec, 1, 1e6),
                spellReady = Whole(r.spellReady, 1, 1e9),
                stacksMin = Whole(r.stacksMin, 0, 999),
                stacksMax = Whole(r.stacksMax, 0, 999),
                withinRule = Whole(r.withinRule, 1, Schema.CUSTOM_MAX_RULES),
                timer = (r.timer == "running" or r.timer == "idle") and r.timer or nil,
                act = acts[r.act] and r.act or "start",
                secs = Num(r.secs, 0, Schema.CUSTOM_MAX_SECONDS or 7200),
                mode = modes[r.mode] and r.mode or nil,
                n = Whole(r.n, 1, 999),
                restartToo = (r.restartToo == true) and true or nil,
                sound = Str(r.sound, 120),
                text = Str(r.text, 200),
                quiet = Num(r.quiet, 0, 3600),
            }
            if c.withinRule then
                c.withinSecs = Num(r.withinSecs, 0.1, 600) or 1
                c.withinNot = (r.withinNot == true) and true or nil
            end
            -- the spells a trigger hears past its first: the list keeps the
            -- first in front and is set only for two or more
            if c.spellID and type(r.spellIDs) == "table" then
                local ids, seen = { c.spellID }, { [c.spellID] = true }
                for _, v in ipairs(r.spellIDs) do
                    local n = Whole(v, 1, 1e9)
                    if n and not seen[n] and #ids < (Schema.CUSTOM_RULE_MAX_SPELLS or 13) then
                        seen[n] = true
                        ids[#ids + 1] = n
                    end
                end
                c.spellIDs = (#ids > 1) and ids or nil
            end
            -- a talent's choice option and its reverse live only with a talent
            if c.talent then
                c.talentEntry = Whole(r.talentEntry, 1, 1e9)
                c.talentNot = (r.talentNot == true) and true or nil
            end
            -- a condition's edge names its key; an aura's moment its unit and ids
            if c.when == "cond_on" or c.when == "cond_off" then c.cond = Str(r.cond, 40) end
            if c.when == "aura_gain" or c.when == "aura_stack" or c.when == "aura_lost" then
                c.unit = units[r.unit] and r.unit or nil
                local ids, seen = {}, {}
                for _, v in ipairs(type(r.auraIDs) == "table" and r.auraIDs or {}) do
                    local n = Whole(v, 1, 1e9)
                    if n and not seen[n] and #ids < 10 then
                        seen[n] = true
                        ids[#ids + 1] = n
                    end
                end
                c.auraIDs = (#ids > 0) and ids or nil
            end
            out[#out + 1] = c
        end
    end
    return out
end

-- A custom item's driver made usable: the art spell, how it shows, its default
-- seconds, its stack cap, the clear-on-end switch, its stack timers and idle
-- count, and its rules. A bar from
-- before the rule engine (a spell and seconds, its trigger "cast" or unset)
-- becomes one rule that does the same; its aura triggers never worked and fold
-- to nothing.
function Store.CleanCustom(d, isBar)
    local sid = tonumber(d.spellID)
    d.spellID = (sid and sid > 0) and math.floor(sid) or nil
    local dur = tonumber(d.duration)
    d.duration = (dur and dur > 0) and math.min(dur, Schema.CUSTOM_MAX_SECONDS or 7200) or nil
    local ms = tonumber(d.maxStacks)
    d.maxStacks = (ms and ms >= 1) and math.floor(math.min(ms, 999)) or nil
    d.clearOnEnd = (d.clearOnEnd == true) and true or nil
    -- each stack running out on its own; the count shown while idle at 0
    d.stackTimers = (d.stackTimers == true) and true or nil
    local ic = tonumber(d.idleCount)
    d.idleCount = (ic and ic >= 1) and math.floor(math.min(ic, 999)) or nil
    -- a Custom Icon's cooldown while its timer is idle (no spell: the art's),
    -- kept while switched off; its art following the spell that starts it
    d.cdOn = (not isBar and d.cdOn == true) and true or nil
    local cs = tonumber(d.cdSpell)
    d.cdSpell = (not isBar and cs and cs > 0) and math.floor(cs) or nil
    d.artFollow = (not isBar and d.artFollow == true) and true or nil
    -- deck mode, a Custom Icon's own: the cards and procs a deck holds (kept
    -- while switched off) and what deals a new one
    d.deck = (not isBar and d.deck == true) and true or nil
    local dc = tonumber(d.deckSize)
    d.deckSize = (not isBar and dc and dc >= 1) and math.floor(math.min(dc, Schema.CUSTOM_DECK_MAX_CARDS or 1000)) or nil
    local dp = tonumber(d.deckProcs)
    d.deckProcs = (not isBar and dp and dp >= 1) and math.floor(math.min(dp, d.deckSize or Schema.CUSTOM_DECK_MAX_CARDS or 1000)) or nil
    d.deckRaid = (not isBar and d.deckRaid == true) and true or nil
    d.deckKey = (not isBar and d.deckKey == true) and true or nil
    local ok = not isBar and d.showWhile == Schema.CUSTOM_DECK_SHOW_WHILE
    for _, v in ipairs(Schema.CUSTOM_SHOW_WHILE) do
        if d.showWhile == v then ok = true end
    end
    if not ok then d.showWhile = nil end
    if isBar and d.rules == nil then
        local trig = d.triggerType
        if (trig == nil or trig == "cast") and d.spellID and d.duration then
            d.rules = { { when = "cast", spellID = d.spellID, act = "start", secs = d.duration, mode = "restart" } }
        elseif trig ~= nil then
            d.rules = {}
        end
    end
    d.triggerType = nil
    d.rules = Store.CleanRules(d.rules)
end

-- A text element's driver made usable (Bars\AD_TextElement.lua): a known source
-- (else the typed words), its value choice, whole positive ids, the aura shape
-- the aura driver reads, and its own rules through CleanCustom when it has any.
local TEXT_SOURCE_SET, TEXT_SHOW_SET, TEXT_UNIT_SET = {}, {}, {}
for _, s in ipairs(Schema.TEXT_SOURCES or {}) do TEXT_SOURCE_SET[s] = true end
-- the health bars' units: you, your target, focus, pet and party members 1-4
for _, u in ipairs(Schema.HEALTH_UNITS or { "player", "target", "focus", "pet" }) do TEXT_UNIT_SET[u] = true end
for _, s in ipairs(Schema.TEXT_SHOWS or {}) do TEXT_SHOW_SET[s] = true end
for _, s in ipairs(Schema.TEXT_READOUTS or {}) do TEXT_SHOW_SET[s] = true end
-- the states custom words show on, per source (nil = the first: ready, up)
local TEXT_WHEN_SET = { spellText = {}, auraText = {} }
for _, w in ipairs(Schema.TEXT_SPELL_WHEN or {}) do TEXT_WHEN_SET.spellText[w] = true end
for _, w in ipairs(Schema.TEXT_AURA_WHEN or {}) do TEXT_WHEN_SET.auraText[w] = true end
function Store.CleanText(d)
    if not TEXT_SOURCE_SET[d.source] then d.source = "static" end
    d.text = (type(d.text) == "string" and d.text ~= "") and Store.CutText(d.text, 120) or nil
    local whenSet = TEXT_WHEN_SET[d.source]
    if not (whenSet and whenSet[d.when]) then d.when = nil end
    -- "When little time is left": a share of the aura (1-99%), or seconds
    -- against the aura's length typed in
    if d.timeUnit ~= "sec" then d.timeUnit = nil end
    local pct = tonumber(d.timePct)
    d.timePct = (pct and pct >= 1 and pct <= 99) and math.floor(pct) or nil
    local sec = tonumber(d.timeSec)
    d.timeSec = (sec and sec > 0) and math.min(3600, sec) or nil
    local len = tonumber(d.auraLen)
    d.auraLen = (len and len > 0) and math.min(36000, len) or nil
    local function Whole(v)
        v = tonumber(v)
        return (v and v > 0) and math.floor(v) or nil
    end
    -- mana is power 0, so the power keeps 0; nothing below 0 (the picker's Automatic)
    local pt = tonumber(d.powerType)
    d.powerType = (pt and pt >= 0) and math.floor(pt) or nil
    if not TEXT_SHOW_SET[d.show] then d.show = nil end
    if not TEXT_UNIT_SET[d.unit] then d.unit = nil end
    d.spellID = Whole(d.spellID)
    -- on by default (Store.AutoRankOn): keep a switched-off false
    if d.autoRank ~= true and d.autoRank ~= false then d.autoRank = nil end
    -- the aura shape: a list only past one id, the primary in spellID
    if type(d.spellIDs) == "table" then
        local out, seen = {}, {}
        for _, v in ipairs(d.spellIDs) do
            local n = Whole(v)
            if n and not seen[n] then
                seen[n] = true
                out[#out + 1] = n
            end
        end
        if not d.spellID then d.spellID = out[1] end
        d.spellIDs = (#out > 1) and out or nil
    else
        d.spellIDs = nil
    end
    if d.auraType ~= "buff" and d.auraType ~= "debuff" then d.auraType = nil end
    if d.caster ~= "mine" and d.caster ~= "others" then d.caster = nil end
    d.rangeFrom = Whole(d.rangeFrom)
    d.srcId = Whole(d.srcId)
    -- an Arc Proc's readout: the tracker by its id, the template its counts fill
    if d.source == "proc" then
        if type(d.tracker) ~= "string" or d.tracker == "" or #d.tracker > 40 then d.tracker = nil end
        d.template = (type(d.template) == "string" and d.template ~= "") and Store.CutText(d.template, 120) or nil
    else
        d.tracker, d.template = nil, nil
    end
    if d.source == "rules" or d.rules ~= nil then
        if d.source == "rules" and type(d.rules) ~= "table" then d.rules = {} end
        Store.CleanCustom(d, false)
    else
        d.duration, d.maxStacks, d.clearOnEnd, d.showWhile = nil, nil, nil, nil
    end
end

-- A texture's driver made usable (Bars\AD_TextureElement.lua): a known source,
-- whole positive ids, the aura shape the aura driver reads, the cooldown's
-- active state, and its own rules through CleanCustom when it has any.
local TEXTURE_SOURCE_SET = {}
for _, s in ipairs(Schema.TEXTURE_SOURCES or {}) do TEXTURE_SOURCE_SET[s] = true end
local TEXTURE_UNIT_SET = { player = true, target = true, focus = true, pet = true,
    party1 = true, party2 = true, party3 = true, party4 = true }
-- A wheel (Bars\AD_Wheel.lua): 3 to 10 spots, each a spell or an item by a
-- whole positive ID, and its key a binding name or none.
function Store.CleanWheel(rec)
    local d = rec.driver
    local n = tonumber(d.count)
    d.count = n and math.max(3, math.min(10, math.floor(n))) or nil
    local out = {}
    if type(d.spots) == "table" then
        for spot, v in pairs(d.spots) do
            local k = tonumber(spot)
            local id = type(v) == "table" and tonumber(v.id) or nil
            if k and k >= 1 and k <= 10 and k == math.floor(k) and id and id > 0
                and (v.t == "spell" or v.t == "item") then
                out[k] = { t = v.t, id = math.floor(id) }
            end
        end
    end
    d.spots = out
    local key = rec.wheelKey
    if type(key) ~= "string" or key == "" or #key > 40 or key:find("%c") then rec.wheelKey = nil end
end

-- A Sound item (Bars\AD_SoundItem.lua): its rules, each a sound or a spoken
-- line (an aura's moment is played by the game from a file, so never speech),
-- the timer's and stacks' fields gone, and its Play in switches (true = silent
-- there). A Custom item's own fields mean nothing on it.
function Store.CleanSound(d)
    d.rules = Store.CleanRules(d.rules) or {}
    for _, r in ipairs(d.rules) do
        if r.act ~= "speak" or r.when == "aura_gain" or r.when == "aura_stack" or r.when == "aura_lost" then
            r.act = "sound"
        end
        r.secs, r.mode, r.n, r.restartToo = nil, nil, nil, nil
        r.stacksMin, r.stacksMax, r.timer = nil, nil, nil
    end
    if d.skipSolo ~= true then d.skipSolo = nil end
    if d.skipParty ~= true then d.skipParty = nil end
    if d.skipRaid ~= true then d.skipRaid = nil end
    -- the game channel it plays on; Master (the default) stays unwritten
    local CH = { SFX = true, Music = true, Ambience = true, Dialog = true }
    if not CH[d.channel] then d.channel = nil end
    d.spellID, d.duration, d.maxStacks, d.clearOnEnd, d.showWhile = nil, nil, nil, nil, nil
end

function Store.CleanTexture(d)
    if not TEXTURE_SOURCE_SET[d.source] then d.source = "aura" end
    local function Whole(v)
        v = tonumber(v)
        return (v and v > 0) and math.floor(v) or nil
    end
    d.spellID = Whole(d.spellID)
    -- on by default (Store.AutoRankOn): keep a switched-off false
    if d.autoRank ~= true and d.autoRank ~= false then d.autoRank = nil end
    if type(d.spellIDs) == "table" then
        local out, seen = {}, {}
        for _, v in ipairs(d.spellIDs) do
            local n = Whole(v)
            if n and not seen[n] then
                seen[n] = true
                out[#out + 1] = n
            end
        end
        if not d.spellID then d.spellID = out[1] end
        d.spellIDs = (#out > 1) and out or nil
    else
        d.spellIDs = nil
    end
    if d.auraType ~= "buff" and d.auraType ~= "debuff" then d.auraType = nil end
    if not TEXTURE_UNIT_SET[d.unit] then d.unit = nil end
    if d.caster ~= "mine" and d.caster ~= "others" then d.caster = nil end
    if d.cdActive ~= "cooldown" and d.cdActive ~= "charges" then d.cdActive = nil end
    -- your power's type: mana is 0; none = the power you use now
    local pt = tonumber(d.powerType)
    d.powerType = (d.source == "power" and pt and pt >= 0) and math.floor(pt) or nil
    if d.source == "rules" or d.rules ~= nil then
        if d.source == "rules" and type(d.rules) ~= "table" then d.rules = {} end
        Store.CleanCustom(d, false)
    else
        d.duration, d.maxStacks, d.clearOnEnd, d.showWhile = nil, nil, nil, nil
    end
end

-- A new bar's creation template (Store.IconTemplate's note).
function Store.BarTemplate(rec, put)
    local barKind = rec.barKind
    if barKind == "cooldown" or barKind == "aura" or barKind == "enchant" or barKind == "special"
        or barKind == "cdmbar" or barKind == "totembar" then
        put("icon", "iconShow", true)
    end
    -- A deck bar marks where each proc landed.
    if barKind == "special" then put("ticks", "ticksShow", true) end
    -- A stack bar marks every stack, so its count reads at a glance (a
    -- cooldown's charges draw slots instead).
    if rec.barMode == "stack" and (barKind == "aura" or barKind == "timer") then
        put("ticks", "ticksShow", true)
        put("ticks", "tickMode", "all")
    end
    -- Name text shows on spell bars. A resource or swing bar's name is just its
    -- power or hand, and a player health bar's is your own, so it stays off
    -- there; other health bars show their unit's live name.
    local hpUnit = barKind == "health" and (rec.driver.unit or "player") or nil
    if barKind ~= "resource" and barKind ~= "swing" and barKind ~= "text" and barKind ~= "texture"
        and barKind ~= "wheel" and barKind ~= "sound" and hpUnit ~= "player" then
        put("text", "nameShow", true)
    end
    -- A text element is born as a small box; its look is the schema's (white, 14).
    if barKind == "text" then
        put("size", "width", 140)
        put("size", "height", 24)
    end
    -- A texture is born as a square picture.
    if barKind == "texture" then
        put("size", "width", 64)
        put("size", "height", 64)
    end
    -- A health bar is born green with incoming heals and absorb shields on;
    -- both are one click off in Heals & Shields (the schema defaults stay off).
    if barKind == "health" then
        put("fill", "color", { 0.18, 0.8, 0.3, 1 })
        put("healpred", "healShow", true)
        put("healpred", "absorbShow", true)
        put("healpred", "absorbOverflow", true)
    end
    -- A castbar is born looking like one; every piece is still one click away,
    -- as the schema defaults stay off. A target or focus bar also greys and
    -- shields casts you cannot interrupt. The player's bar does not: nobody
    -- interrupts your casts, so the grey would read as a fault.
    if barKind == "cast" then
        put("size", "width", 220)
        put("size", "height", 20)
        put("fill", "color", { 1, 0.7, 0.1, 1 })
        put("fill", "castChannelOn", true)
        put("look", "borderThickness", 2)
        put("icon", "iconShow", true)
        put("icon", "iconFollowBar", true)
        put("text", "nameAnchor", "LEFT")
        put("text", "nameOffsetX", 4)
        put("text", "nameOffsetY", 0)
        put("text", "nameColor", { 1, 1, 1, 1 })
        put("text", "durDecimalsEnabled", true)
        put("cast", "sparkOn", true)
        put("cast", "holdOn", true)
        if (rec.driver.unit or "player") ~= "player" then
            put("fill", "castLockOn", true)
            put("icon", "iconShield", true)
        end
    end
    -- A range bar reads its band's name, white and centred on the plate.
    if barKind == "range" then
        put("look", "borderThickness", 3)
        put("text", "nameAnchor", "CENTER")
        put("text", "nameOffsetX", 0)
        put("text", "nameOffsetY", 0)
        put("text", "nameSize", 12)
        put("text", "nameColor", { 1, 1, 1, 1 })
    end
    if rec.barMode == "stack" then put("text", "stkAnchor", "CENTER") end
    -- A counted bar (aura stacks, a point power: combo points, holy power,
    -- chi, shards, runes, Maelstrom Weapon ...) is born with one tick mark per
    -- point; mana-sized powers stay clean.
    local pt = barKind == "resource" and rec.driver.powerType or nil
    local RP = NS.Bars and NS.Bars.ResPowers
    local point = pt ~= nil and (pt == 4 or (RP ~= nil and RP.IsPoint(pt)))
    if (barKind == "aura" and rec.barMode == "stack") or point then
        put("ticks", "ticksShow", true)
        put("ticks", "tickMode", "all")
    end
    if pt ~= nil then
        -- runes and essence are born as pips: their recharge timers live in the cells
        if pt == 5 or pt == 19 then put("resource", "style", "pips") end
        -- stagger in Blizzard's light / moderate / heavy colours
        if pt == 100 then
            put("powerthresholds", "pthEnabled", true)
            put("powerthresholds", "pthCount", 2)
            put("powerthresholds", "pthDirection", "above")
            put("powerthresholds", "pth2Value", 30)
            put("powerthresholds", "pth2Color", { 1, 0.98, 0.72, 1 })
            put("powerthresholds", "pth3Value", 60)
            put("powerthresholds", "pth3Color", { 1, 0.42, 0.42, 1 })
        end
        -- a rogue's charged points show in their own colour
        if pt == 4 and ClassTag() == "ROGUE" and NS.IsForever ~= true then
            put("resource", "chargedShow", true)
        end
    end
end

-- Bars are always free layout children, never group members: group attachment
-- is the anchor section. driver by kind: cooldown {spellID}, aura {spellID, auraType,
-- unit, caster, maxStacks}, swing {swingType, swingAbilIDs, swingColors, rangeSpell},
-- resource {powerType}, health and cast {unit}, range {preset, spellID, bands}, legacy
-- timer {spellID, duration, triggerType}, legacy stack {powerType}; the bars runtime
-- validates it. barMode ("duration"|"stack") is the cooldown/aura sub-type, fixed at creation.
function Store.NewBar(layoutId, barKind, driver, name, barMode)
    local layout = Store.Get(layoutId)
    if not layout or layout.type ~= "layout" then return nil end
    if barKind ~= "timer" and barKind ~= "stack" and barKind ~= "swing"
        and barKind ~= "aura" and barKind ~= "resource" and barKind ~= "health"
        and barKind ~= "cast" and barKind ~= "enchant" and barKind ~= "range"
        and barKind ~= "text" and barKind ~= "texture" and barKind ~= "wheel"
        and barKind ~= "special" and barKind ~= "sound" and barKind ~= "cdmbar"
        and barKind ~= "totembar" then
        barKind = "cooldown"
    end
    local id = NewId()
    local rec = {
        id = id, type = "bar", barKind = barKind,
        name = name or ("Bar " .. id),
        layoutId = layoutId,
        driver = driver or {}, o = {}, c = {},
    }
    if barKind == "cooldown" or barKind == "aura" or barKind == "timer" then
        rec.barMode = (barMode == "stack") and "stack" or "duration"
    end
    ScopeToCreator(rec)
    -- Creation template, written on the record only: the schema defaults
    -- stay off and a saved default wins (Store.BarTemplate).
    Store.BarTemplate(rec, function(sec, fld, v) TemplateSet(rec, sec, fld, v) end)
    -- a druid's combo points show in Cat Form only, as the game's do; the
    -- condition sits in Visibility, one click to remove
    if barKind == "resource" and rec.driver.powerType == 4 and ClassTag() == "DRUID" then
        rec.c.showWhen = { formCat = true }
    end
    -- at the screen centre; a bar already there pushes the new one down
    -- one row (24px bar + the name above it + a gap = 42)
    local sx, sy = CenterSpot(layoutId)
    rec.pos = { x = sx, y = sy }
    layout.members[#layout.members + 1] = id
    DB.records[id] = rec
    Store.Dirty("tree")
    return rec
end

local function removeFrom(list, id)
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == id then table.remove(list, i) end
    end
end

-- Icon stacks: several icons of one group share one cell, drawn over each
-- other. group.stacks = { { ids = { id, ... } top first, at = the member whose
-- gpos is the stack's cell, name = text | nil (the members' names joined) },
-- ... }. Every member stays a normal icon of the group with its own record and
-- shows by its own settings.

local function StackIndex(list, id)
    for i, v in ipairs(list) do
        if v == id then return i end
    end
end

-- the setters take a group record or its id
local function GroupArg(g)
    if type(g) ~= "table" then g = DB.records[g] end
    return (g and g.type == "group") and g or nil
end

local function CleanStackName(v)
    if type(v) == "number" then v = tostring(v) end
    if type(v) ~= "string" then return nil end
    v = v:gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if v == "" then return nil end
    return Store.CutText(v, 60)
end

-- A static grid only: a Dynamic aura group packs its icons, one showing every
-- aura on a unit draws none of them, and a reminder group has no cells.
function Store.CanStackGroup(group)
    if not (group and group.type == "group") then return false end
    if group.groupKind == "cooldown" then return true end
    if group.groupKind ~= "aura" or Store.ShowsAll(group) then return false end
    return Store.Resolve(group, "arrangement", "dynamicLayout") ~= true
end

-- any icon but the ones drawn from many parts of their own: a Group Buff, an
-- Arc Proc, a Smart Gear slot
local NO_STACK = { groupbuff = true, special = true }
local function Stackable(rec)
    return rec ~= nil and rec.type == "icon" and not NO_STACK[rec.kind] and type(rec.smart) ~= "table"
end

-- its kind can sit in a stack, whatever its group
Store.Stackable = Stackable

function Store.CanStackRec(rec)
    if not Stackable(rec) then return false end
    return Store.CanStackGroup(rec.groupId and DB.records[rec.groupId])
end

-- the stack holding `rec` in its group, the group and the stack's index, or nil
function Store.StackOf(rec)
    local g = rec and rec.type == "icon" and rec.groupId and DB.records[rec.groupId]
    -- a group that packs its auras keeps its stacks, apart until it stops
    if not (g and type(g.stacks) == "table" and Store.CanStackGroup(g)) then return nil end
    for i, st in ipairs(g.stacks) do
        if type(st) == "table" and type(st.ids) == "table" and StackIndex(st.ids, rec.id) then return st, g, i end
    end
    return nil
end

-- the name a stack shows: its own, else its members' names joined
function Store.StackName(st)
    if type(st) ~= "table" then return "" end
    if st.name ~= nil then return st.name end
    local names = {}
    for _, id in ipairs(type(st.ids) == "table" and st.ids or {}) do
        local r = DB.records[id]
        names[#names + 1] = tostring(r and r.name or "?")
    end
    return table.concat(names, " + ")
end

-- Keeps a group's stacks to the rules: icons listed in its members that can
-- stack there, each in one stack at most, two or more per stack, `at` one of
-- them (else the first); no stacks leaves no field. `leaver` (optional): a
-- record taken out of every stack; when it held a stack's cell, the next
-- member takes that cell, so the stack stays where it was.
function Store.CleanStacks(group, leaver)
    if type(group) ~= "table" or group.stacks == nil then return end
    local list = group.stacks
    if type(list) ~= "table" or not (group.groupKind == "cooldown" or group.groupKind == "aura") then
        group.stacks = nil
        return
    end
    local listed = {}
    for _, mid in ipairs(type(group.members) == "table" and group.members or {}) do listed[mid] = true end
    local gone = leaver and leaver.id
    local out, used = {}, {}
    for _, st in ipairs(list) do
        if type(st) == "table" and type(st.ids) == "table" then
            local ids, here = {}, {}
            for _, id in ipairs(st.ids) do
                if id ~= gone and listed[id] and not used[id] and not here[id] and Stackable(DB.records[id]) then
                    here[id] = true
                    ids[#ids + 1] = id
                end
            end
            -- the cell goes on even when one icon is left, so it stays put
            if gone ~= nil and st.at == gone and ids[1] then
                local gp = leaver.gpos
                DB.records[ids[1]].gpos = (type(gp) == "table") and { row = gp.row, col = gp.col } or nil
            end
            if #ids >= 2 then
                for _, id in ipairs(ids) do used[id] = true end
                local at = st.at
                if not here[at] then at = ids[1] end
                local name = CleanStackName(st.name)
                -- the same table, so a hold on it stays good; unknown keys go
                for k in pairs(st) do st[k] = nil end
                st.ids, st.at, st.name = ids, at, name -- raw-id: record ids, never a spell
                -- every icon of it carries its cell, so a grid that grows or
                -- loses a line moves the whole stack
                local gp = DB.records[at].gpos
                for _, id in ipairs(ids) do
                    DB.records[id].gpos = (type(gp) == "table") and { row = gp.row, col = gp.col } or nil
                end
                out[#out + 1] = st
            end
        end
    end
    group.stacks = (#out > 0) and out or nil
end

-- a group's stacks re-pointed through an id map (copies, imports, updates);
-- an id with no number in the map drops out. Store.CleanStacks tidies after.
local function RemapStacks(rec, map)
    if type(rec.stacks) ~= "table" then return end
    for _, st in ipairs(rec.stacks) do
        if type(st) == "table" and type(st.ids) == "table" then
            local ids = {}
            for _, old in ipairs(st.ids) do
                local nid = map[old]
                if type(nid) == "number" then ids[#ids + 1] = nid end
            end
            st.ids = ids -- raw-id: record ids, never a spell
            local at = map[st.at]
            st.at = (type(at) == "number") and at or nil
        end
    end
end

-- Stacks the dropped icon onto the target, on top: a new stack in the target's
-- cell, or one icon more on the target's stack. It leaves any other
-- stack first. Both must be stackable icons of `group`. Returns the stack, or
-- nil for a pair that cannot stack.
function Store.MakeStack(group, targetId, droppedId)
    group = GroupArg(group)
    if not (group and Store.CanStackGroup(group)) or targetId == droppedId then return nil end
    local listed = type(group.members) == "table" and group.members or {}
    for _, id in ipairs({ targetId, droppedId }) do
        local r = DB.records[id]
        if not (r and r.groupId == group.id and StackIndex(listed, id) and Stackable(r)) then return nil end
    end
    local st = Store.StackOf(DB.records[targetId])
    if st and StackIndex(st.ids, droppedId) then return st end
    if Store.StackOf(DB.records[droppedId]) then Store.CleanStacks(group, DB.records[droppedId]) end
    st = Store.StackOf(DB.records[targetId])
    if st then
        table.insert(st.ids, 1, droppedId)
    else
        st = { ids = { droppedId, targetId }, at = targetId } -- raw-id: record ids, never a spell
        if type(group.stacks) ~= "table" then group.stacks = {} end
        group.stacks[#group.stacks + 1] = st
    end
    Store.CleanStacks(group)
    Store.Dirty("tree")
    return st
end

-- Makes one stack of exactly these icons of the group, top first, in the cell
-- of `at`; each leaves any other stack first. One icon alone is no stack.
-- Returns the stack, or nil.
function Store.PutStack(group, ids, at, name)
    group = GroupArg(group)
    if not group then return nil end
    for _, id in ipairs(ids) do
        local rec = DB.records[id]
        local st = type(group.stacks) == "table" and Store.StackOf(rec)
        if st then
            local gp = rec.gpos
            Store.CleanStacks(group, rec)
            rec.gpos = gp
        end
    end
    local st
    if #ids >= 2 and Store.CanStackGroup(group) then
        local list = {}
        for i, id in ipairs(ids) do list[i] = id end
        st = { ids = list, at = at or list[1], name = name } -- raw-id: record ids, never a spell
        if type(group.stacks) ~= "table" then group.stacks = {} end
        group.stacks[#group.stacks + 1] = st
        Store.CleanStacks(group)
    end
    Store.Dirty("tree")
    return st
end

-- A glow's own strata; in a stack every piece keeps its icon's layer
-- (Core\AD_Stacks.lua).
function Store.GlowStrata(rec, sec, field)
    local s = Store.Resolve(rec, sec, field) or "inherit"
    return NS.Stacks and NS.Stacks.Strata(rec, s) or s
end

-- one icon back to a separate icon of its group, in the first free cell
function Store.Unstack(id)
    local rec = DB.records[id]
    local st, g = Store.StackOf(rec)
    if not st then return false end
    Store.CleanStacks(g, rec)
    rec.gpos = nil
    Store.Dirty("tree")
    return true
end

-- the whole stack back to separate icons: the cell owner keeps the cell, the
-- others take the first free cells
function Store.SplitStack(group, index)
    group = GroupArg(group)
    local list = group and group.stacks
    local st = type(list) == "table" and list[index]
    if type(st) ~= "table" then return false end
    for _, id in ipairs(type(st.ids) == "table" and st.ids or {}) do
        local r = DB.records[id]
        if r and id ~= st.at then r.gpos = nil end
    end
    table.remove(list, index)
    if #list == 0 then group.stacks = nil end
    Store.Dirty("tree")
    return true
end

-- a member up (delta < 0) or down the priority order, held at the ends
function Store.MoveInStack(group, index, id, delta)
    group = GroupArg(group)
    local st = group and type(group.stacks) == "table" and group.stacks[index]
    local ids = type(st) == "table" and type(st.ids) == "table" and st.ids
    local k = ids and StackIndex(ids, id)
    delta = tonumber(delta)
    if not (k and delta) then return false end
    delta = (delta < 0) and math.ceil(delta) or math.floor(delta)
    local to = math.max(1, math.min(#ids, k + delta))
    if to == k then return false end
    table.remove(ids, k)
    table.insert(ids, to, id)
    Store.Dirty("tree")
    return true
end

-- a stack's name (nil, "" or blank: its members' names); any other key is
-- refused
function Store.SetStackField(group, index, key, value)
    group = GroupArg(group)
    local st = group and type(group.stacks) == "table" and group.stacks[index]
    if type(st) ~= "table" then return false end
    if key == "name" then
        value = CleanStackName(value)
    else
        return false
    end
    if st[key] ~= value then
        st[key] = value
        Store.Dirty("tree", group.id)
    end
    return true
end

-- A pack item the player deletes stays deleted when the pack updates: its uid
-- goes on its layout's packGone, with the uid of the container it sat in (a
-- string that still carries that container but not the item has dropped it,
-- so the entry can go). A group takes its pack items with it.
function Store.RememberDeleted(rec)
    local lay = rec and Store.LayoutOf(rec)
    if not lay then return end
    local function Keep(r, box)
        if r and r.imported ~= nil and ValidUid(r.uid) then
            lay.packGone = type(lay.packGone) == "table" and lay.packGone or {}
            lay.packGone[r.uid] = (box and ValidUid(box.uid)) and box.uid or true
        end
    end
    Keep(rec, (rec.groupId ~= nil) and DB.records[rec.groupId] or lay)
    if rec.type == "group" then
        for _, mid in ipairs(type(rec.members) == "table" and rec.members or {}) do Keep(DB.records[mid], rec) end
    end
end

-- packDrop: the pack removed it (an update), so nothing is remembered
function Store.Delete(id, packDrop)
    local rec = Store.Get(id)
    if not rec then return end
    if not packDrop then Store.RememberDeleted(rec) end
    if rec.type == "layout" then
        -- its pack info and its undo go with it
        if type(DB.packInfo) == "table" then DB.packInfo[id] = nil end
        if type(DB.undo) == "table" then DB.undo[id] = nil end
        for _, mid in ipairs(rec.members or {}) do
            local child = DB.records[mid]
            if child then
                -- a Bar Group's bars are the layout's own members
                if child.type == "group" and not Store.IsBarGroup(child) then
                    for _, iid in ipairs(child.members or {}) do
                        DB.records[iid] = nil
                    end
                end
                DB.records[mid] = nil
            end
        end
    elseif rec.type == "group" then
        -- a Bar Group's bars stay on the layout, free
        if not Store.IsBarGroup(rec) then
            for _, iid in ipairs(rec.members or {}) do
                DB.records[iid] = nil
            end
        end
        local layout = Store.Get(rec.layoutId)
        if layout then removeFrom(layout.members, id) end
    elseif rec.type == "icon" or rec.type == "reminder" then
        if rec.groupId then
            local group = Store.Get(rec.groupId)
            if group then
                removeFrom(group.members, id)
                Store.CleanStacks(group, rec)
            end
        elseif rec.layoutId then
            local layout = Store.Get(rec.layoutId)
            if layout then removeFrom(layout.members, id) end
        end
    elseif rec.type == "bar" then
        local bg = Store.BarGroupOf(id)
        if bg then removeFrom(bg.members, id) end
        -- bars have no members: just unlink from the layout
        local layout = Store.Get(rec.layoutId)
        if layout then removeFrom(layout.members, id) end
    end
    DB.records[id] = nil
    Store.Dirty("tree")
end

-- Puts a bar in a Bar Group of its own layout (at `index`, else last), or with
-- no group takes it out of the one it is in. It stays on its layout either way.
function Store.MoveBar(barId, groupId, index)
    local rec = Store.Get(barId)
    if not rec or rec.type ~= "bar" then return false end
    local dest = groupId and Store.Get(groupId)
    if groupId and not (dest and dest.type == "group" and Store.IsBarGroup(dest)
        and dest.layoutId == rec.layoutId and Store.BarGroupTakes(dest, rec)) then return false end
    local from = Store.BarGroupOf(barId)
    if from then removeFrom(from.members, barId) end
    if dest then
        local n = #dest.members + 1
        table.insert(dest.members, math.max(1, math.min(tonumber(index) or n, n)), barId)
    end
    barGroupOf = nil
    Store.Dirty("tree")
    return true
end

-- A Bar Group's bars sit on its layout beside it, so they follow it there,
-- listed right after it in its order.
function Store.BringBars(group)
    local dest = Store.Get(group.layoutId)
    if not (dest and dest.type == "layout" and type(dest.members) == "table") then return end
    local at = #dest.members
    for i, mid in ipairs(dest.members) do
        if mid == group.id then at = i break end
    end
    for _, bid in ipairs(type(group.members) == "table" and group.members or {}) do
        local bar = DB.records[bid]
        if bar and bar.type == "bar" and bar.layoutId ~= dest.id then
            local src = Store.Get(bar.layoutId)
            if src then removeFrom(src.members, bid) end
            bar.layoutId = dest.id
            at = at + 1
            table.insert(dest.members, at, bid)
        end
    end
end

-- Moves an icon into a group (destGroupId, optional cell {row, col}) or to a
-- free spot on a layout (layoutId + pos); a group takes what Store.GroupTakes
-- allows. With no cell, the icon takes the first free cell on the next render.
function Store.MoveIcon(iconId, destGroupId, layoutId, pos, cell)
    local rec = Store.Get(iconId)
    if not rec or rec.type ~= "icon" then return false end
    local dest
    if destGroupId then
        dest = Store.Get(destGroupId)
        if not dest or dest.type ~= "group" then return false end
        if not Store.GroupTakes(dest, rec.kind) then return false end
    else
        local layout = Store.Get(layoutId)
        if not layout or layout.type ~= "layout" then return false end
    end
    local keep = Store.DynReadings(rec)
    if rec.groupId then
        local g = Store.Get(rec.groupId)
        if g then
            removeFrom(g.members, iconId)
            -- leaving the group leaves its stack; a move inside it moves the stack
            if g.id ~= destGroupId then Store.CleanStacks(g, rec) end
        end
    elseif rec.layoutId then
        local l = Store.Get(rec.layoutId)
        if l then removeFrom(l.members, iconId) end
    end
    if destGroupId then
        rec.groupId, rec.layoutId, rec.pos = destGroupId, nil, nil
        rec.gpos = cell and { row = cell.row, col = cell.col } or nil
        dest.members[#dest.members + 1] = iconId
    else
        rec.groupId = nil
        rec.gpos = nil
        rec.layoutId = layoutId
        rec.pos = {
            x = math.floor(((pos and pos.x) or 0) + 0.5),
            y = math.floor(((pos and pos.y) or 0) + 0.5),
        }
        local layout = Store.Get(layoutId)
        layout.members[#layout.members + 1] = iconId
    end
    Store.KeepDynReadings(rec, keep)
    Store.Dirty("tree")
    return true
end

-- exchange two members' grid cells (the static-grid swap drop); cellA and
-- cellB, when given, are the cells they are drawn in (the engine's, which
-- may be a free cell for now), and each takes the other's for good
function Store.SwapCells(groupId, idA, idB, cellA, cellB)
    local a, b = Store.Get(idA), Store.Get(idB)
    if not (a and b and a.groupId == groupId and b.groupId == groupId) then
        return false
    end
    if cellA and cellB then
        a.gpos = { row = cellB.row, col = cellB.col }
        b.gpos = { row = cellA.row, col = cellA.col }
        Store.Dirty("tree")
        return true
    end
    a.gpos, b.gpos = b.gpos, a.gpos
    Store.Dirty("tree")
    return true
end

-- exchange two members' positions inside one group (the drop "swap" mode)
function Store.SwapInGroup(groupId, idA, idB)
    local g = Store.Get(groupId)
    if not (g and g.members) then return false end
    local ia, ib
    for i, mid in ipairs(g.members) do
        if mid == idA then ia = i end
        if mid == idB then ib = i end
    end
    if not (ia and ib) then return false end
    g.members[ia], g.members[ib] = g.members[ib], g.members[ia]
    Store.Dirty("tree")
    return true
end

-- Rename, duplicate, re-home

-- Any record. Everything finds records by id, never by name (no driver, bar or
-- engine path reads rec.name), so a rename is display-only: the rail, cards,
-- headers and on-screen handles follow on the tree refresh.
function Store.Rename(id, name)
    local rec = Store.Get(id)
    if not rec then return false end
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return false end
    if #name > 60 then name = Store.CutText(name, 60) end
    if rec.name == name then return true end
    rec.name = name
    Store.Dirty("tree", id)
    return true
end

local function CopyDeep(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, val in pairs(v) do t[k] = CopyDeep(val) end
    return t
end

-- The icons an Aura Group could not hold if `g` became one.
function Store.NotAuraIcons(g)
    local out = {}
    for _, id in ipairs(type(g) == "table" and type(g.members) == "table" and g.members or {}) do
        local r = DB.records[id]
        if r and r.type == "icon" and r.kind ~= "aura" then out[#out + 1] = r end
    end
    return out
end

-- An Icon Group becomes an Aura Group or back. An Aura Group holds aura icons only: the
-- others move to a new Icon Group in the same layout with the same look and conditions,
-- returned second, each in its own cell. Every icon keeps what it showed, and the old
-- kind's own settings go, as the Arc UI import does.
function Store.SetGroupKind(groupId, kind)
    local g = Store.Get(groupId)
    if not (g and g.type == "group" and (g.groupKind == "aura" or g.groupKind == "cooldown")) then return false end
    if kind ~= "aura" and kind ~= "cooldown" then return false end
    if g.groupKind == kind then return true end
    local keep = {}
    for _, id in ipairs(g.members) do
        local r = DB.records[id]
        if r and r.type == "icon" then keep[id] = Store.DynReadings(r) end
    end
    local out, new = (kind == "aura") and Store.NotAuraIcons(g) or {}, nil
    if #out > 0 then
        new = Store.NewGroup(g.layoutId, Store.CutText(tostring(g.name) .. " 2", 60), "cooldown")
        if not new then return false end
        new.o, new.c = CopyDeep(g.o or {}), CopyDeep(g.c or {})
        -- its own spot under the first: a pin to the same place would stack them
        new.o.anchor = nil
        if type(g.pos) == "table" and not (type(g.o) == "table" and g.o.anchor) then
            new.pos = { x = tonumber(g.pos.x) or 0, y = (tonumber(g.pos.y) or 0) - 60 }
        end
        for _, r in ipairs(out) do
            Store.MoveIcon(r.id, new.id, nil, nil, r.gpos)
        end
    end
    g.groupKind = kind
    local F = Schema.iconGroup
    for section, list in pairs(type(g.o) == "table" and g.o or {}) do
        local sec = type(F) == "table" and F[section]
        if type(list) == "table" and type(sec) == "table" and type(sec.fields) == "table" then
            for field in pairs(list) do
                local def = sec.fields[field]
                if type(def) == "table" and def.kinds and not def.kinds[kind] then list[field] = nil end
            end
        end
    end
    Store.CleanStacks(g)
    for id, readings in pairs(keep) do
        local r = DB.records[id]
        if r and r.groupId == g.id then Store.KeepDynReadings(r, readings) end
    end
    Store.Dirty("tree")
    return true, new
end

-- Re-points anchor targets that travelled with a copy or an import (map = old
-- id -> new id). A target outside the copied set stays when `keep` (a
-- same-account duplicate still sees the original) and is dropped otherwise: a
-- foreign id would anchor to whatever local record happens to own it.
local function RemapAnchors(rec, map, keep)
    local a = rec.o and rec.o.anchor
    if type(a) ~= "table" then return end
    -- the backups name records as "kind:id"; one pointing outside an import goes
    -- with every one after it, so the list keeps no gap
    for i = 1, 3 do
        local key = "anchorBackup" .. i
        local kind, id = tostring(a[key] or ""):match("^(%a+):(%d+)$")
        id = tonumber(id)
        if kind and id then
            if map[id] then
                a[key] = kind .. ":" .. map[id]
            elseif not keep then
                for j = i, 3 do
                    a["anchorBackup" .. j] = nil
                    a["anchorBackup" .. j .. "Frame"] = nil
                end
                break
            end
        end
    end
    if a.anchorTargetKind == "frame" then return end
    local tid = tonumber(a.anchorTargetId)
    if not tid or tid == 0 then return end
    if map[tid] then
        a.anchorTargetId = map[tid]
    elseif not keep then
        a.anchorTargetId = nil
        a.anchorEnabled = nil
    end
end

-- A custom item's "another item's timer ended" rules name a record by id: the
-- same rule as anchors (a copied source re-points, an outside one is kept on a
-- duplicate and dropped on an import).
local function RemapRules(rec, map, keep)
    local d = rec.driver
    if type(d) ~= "table" then d = {} end
    local rules = d.rules
    if type(rules) == "table" then
        for _, r in ipairs(rules) do
            if type(r) == "table" and r.when == "chain" then
                local sid = tonumber(r.srcId)
                if sid and map[sid] then
                    r.srcId = map[sid]
                elseif sid and not keep then
                    r.srcId = nil
                end
            end
        end
    end
    -- a text element pointing at a custom item or a range bar: the same rule
    if rec.type == "bar" and rec.barKind == "text" then
        for _, k in ipairs({ "srcId", "rangeFrom" }) do
            local id = tonumber(d[k])
            if id and map[id] then
                d[k] = map[id]
            elseif id and not keep then
                d[k] = nil
            end
        end
    end
    -- a text riding one of our items ("<x>PinTo" = "item", its "<x>PinTarget" =
    -- "icon:12"): the same rule; one that loses its item goes back home
    for _, sec in pairs(rec.o or {}) do
        if type(sec) == "table" then
            for k, v in pairs(sec) do
                local pre, n
                if type(k) == "string" then pre, n = k:match("^(.-)PinTo(%d*)$") end
                if pre and v == "item" then
                    local tk = pre .. "PinTarget" .. n
                    local kind, id = tostring(sec[tk] or ""):match("^(%a+):(%d+)$")
                    id = tonumber(id)
                    if id and map[id] then
                        sec[tk] = kind .. ":" .. map[id]
                    elseif id and not keep then
                        sec[k], sec[tk] = nil, nil
                    end
                end
            end
        end
    end
end

-- deep copy under a fresh id; the caller wires parents and children
local function CloneRecord(rec, map, made)
    local c = CopyDeep(rec)
    c.id = NewId()
    -- one key opens one wheel: a copy starts without it
    c.wheelKey = nil
    -- a copy is the player's own new item: its own ID, from no pack
    c.uid = NewUid()
    c.imported, c.pack = nil, nil
    c.packGone = nil
    map[rec.id] = c.id
    made[#made + 1] = c
    return c
end

local function Nudge(pos, dx, dy)
    return { x = (tonumber(pos and pos.x) or 0) + dx, y = (tonumber(pos and pos.y) or 0) + dy }
end

-- clone every icon (a reminder group: every reminder) of `group` under its
-- clone `gc`
local function CloneIcons(group, gc, map, made)
    gc.members = {}
    for _, iid in ipairs(group.members or {}) do
        local icon = DB.records[iid]
        if icon and (icon.type == "icon" or icon.type == "reminder") then
            local ic = CloneRecord(icon, map, made)
            ic.groupId = gc.id
            gc.members[#gc.members + 1] = ic.id
            DB.records[ic.id] = ic
        end
    end
    -- its stacks hold the copies
    if gc.stacks ~= nil then
        RemapStacks(gc, map)
        Store.CleanStacks(gc)
    end
end

-- clone every bar of the Bar Group `group` onto `layout`, listed in its clone
-- `gc` in the same order
local function CloneBars(group, gc, layout, map, made)
    gc.members = {}
    for _, bid in ipairs(group.members or {}) do
        local bar = DB.records[bid]
        if bar and bar.type == "bar" then
            local bc = CloneRecord(bar, map, made)
            bc.layoutId = layout.id
            DB.records[bc.id] = bc
            layout.members[#layout.members + 1] = bc.id
            gc.members[#gc.members + 1] = bc.id
        end
    end
end

-- Copy and paste in one step: a layout with everything in it, a group with its
-- icons, or a lone icon or bar, under fresh ids with " copy" on the name and
-- nudged off the original. Anchors between copied records re-point to the
-- copies; anchors to anything else hold. Returns the copy, or nil.
function Store.Duplicate(id)
    local rec = Store.Get(id)
    if not rec then return nil end
    local map, made = {}, {}
    local copy = CloneRecord(rec, map, made)
    copy.name = tostring(rec.name or "") .. " copy"
    if rec.type == "layout" then
        copy.members = {}
        copy.pos = Nudge(rec.pos, 24, -24)
        for _, mid in ipairs(rec.members or {}) do
            local child = DB.records[mid]
            if child then
                local cc = CloneRecord(child, map, made)
                cc.layoutId = copy.id
                copy.members[#copy.members + 1] = cc.id
                if child.type == "group" then CloneIcons(child, cc, map, made) end
                DB.records[cc.id] = cc
            end
        end
        -- a Bar Group's copy lists the copies of its bars
        for _, mid in ipairs(rec.members or {}) do
            local child = DB.records[mid]
            local cc = child and Store.IsBarGroup(child) and DB.records[map[mid]]
            if cc then
                cc.members = {}
                for _, bid in ipairs(child.members or {}) do
                    if map[bid] then cc.members[#cc.members + 1] = map[bid] end
                end
            end
        end
    elseif rec.type == "group" then
        local layout = Store.Get(rec.layoutId)
        if not layout then return nil end
        copy.pos = Nudge(rec.pos, 24, -24)
        if Store.IsBarGroup(rec) then
            CloneBars(rec, copy, layout, map, made)
        else
            CloneIcons(rec, copy, map, made)
        end
        layout.members[#layout.members + 1] = copy.id
    elseif rec.type == "icon" then
        if rec.groupId then
            local g = Store.Get(rec.groupId)
            if not g then return nil end
            copy.gpos = nil
            g.members[#g.members + 1] = copy.id
        else
            local l = Store.Get(rec.layoutId)
            if not l then return nil end
            copy.pos = Nudge(rec.pos, 42, 0)
            l.members[#l.members + 1] = copy.id
        end
    elseif rec.type == "bar" then
        local l = Store.Get(rec.layoutId)
        if not l then return nil end
        copy.pos = Nudge(rec.pos, 0, -22)
        l.members[#l.members + 1] = copy.id
    elseif rec.type == "reminder" then
        local g = Store.Get(rec.groupId)
        if not g then return nil end
        g.members[#g.members + 1] = copy.id
    else
        return nil
    end
    DB.records[copy.id] = copy
    barGroupOf = nil
    for _, r in ipairs(made) do
        RemapAnchors(r, map, true)
        RemapRules(r, map, true)
    end
    Store.Dirty("tree")
    return copy
end

-- Puts a group, bar or icon into `layoutId` before the member `beforeId`, or at
-- the end when nil (an unknown beforeId, or the record itself, also appends).
-- This is the writer behind the rail's drop line: a reorder inside one layout,
-- or a landing in another at that exact spot. Groups and bars keep pos,
-- settings and members (a Bar Group's bars come along); an icon becomes a free icon there at its old offset (a
-- group icon has none, so it takes the free-icon default).
function Store.PlaceInLayout(id, layoutId, beforeId)
    local rec, dest = Store.Get(id), Store.Get(layoutId)
    if not (rec and dest and dest.type == "layout") then return false end
    if rec.type ~= "group" and rec.type ~= "bar" and rec.type ~= "icon" then return false end
    if rec.type == "icon" and rec.groupId then
        local g = Store.Get(rec.groupId)
        if g then
            removeFrom(g.members, id)
            Store.CleanStacks(g, rec)
        end
        rec.groupId, rec.gpos = nil, nil
        local p = rec.pos
        rec.pos = {
            x = math.floor((tonumber(p and p.x) or 0) + 0.5),
            y = math.floor((tonumber(p and p.y) or -60) + 0.5),
        }
    else
        local src = Store.Get(rec.layoutId)
        if src then removeFrom(src.members, id) end
    end
    rec.layoutId = layoutId
    local at = #dest.members + 1
    if beforeId and beforeId ~= id then
        for i, mid in ipairs(dest.members) do
            if mid == beforeId then at = i break end
        end
    end
    table.insert(dest.members, at, id)
    if Store.IsBarGroup(rec) then Store.BringBars(rec) end
    Store.Dirty("tree")
    return true
end

-- Re-home a group, bar or icon under another layout, at the end (the
-- editors' "Move to" and a drop on a layout's header row). A no-op when it
-- already lives there as a layout child.
function Store.MoveToLayout(id, layoutId)
    local rec = Store.Get(id)
    if not rec then return false end
    if rec.type == "icon" then
        if not rec.groupId and rec.layoutId == layoutId then return true end
    elseif rec.layoutId == layoutId then
        return true
    end
    -- a bar leaves its Bar Group with its layout
    if rec.type == "bar" and Store.BarGroupOf(id) then Store.MoveBar(id, nil) end
    return Store.PlaceInLayout(id, layoutId, nil)
end

-- a bar whose Bar Group is in the set goes where the group goes
local function RidesBarGroup(rec, set)
    local bg = rec.type == "bar" and Store.BarGroupOf(rec.id)
    return bg ~= nil and bg ~= false and set[bg.id] == true
end

-- Moves a selection at once (UI\AD_MultiSelect.lua): target = { layoutId }
-- puts each record free in that layout as Move to does, { groupId } puts
-- icons into that group (Store.GroupTakes decides). An icon or a bar whose
-- group is in the set rides with it and is not moved on its own; a layout or a
-- reminder never moves. Returns the ids moved and the ids refused.
function Store.MoveMany(ids, target)
    local set, moved, refused = {}, {}, {}
    for _, id in ipairs(ids or {}) do set[id] = true end
    for _, id in ipairs(ids or {}) do
        local rec = DB.records[id]
        local ok = false
        if rec and (rec.type == "group" or rec.type == "bar" or rec.type == "icon") then
            if (rec.type == "icon" and rec.groupId and set[rec.groupId]) or RidesBarGroup(rec, set) then
                ok = nil
            elseif target.groupId then
                ok = Store.MoveIcon(id, target.groupId)
            elseif target.layoutId then
                ok = Store.MoveToLayout(id, target.layoutId)
            end
        end
        if ok then moved[#moved + 1] = id elseif ok == false then refused[#refused + 1] = id end
    end
    return moved, refused
end

-- Copies a selection at once (UI\AD_MultiSelect.lua's Copy and Duplicate):
-- target = { layoutId } / { groupId } as MoveMany, or nil for each copy
-- beside its original as Store.Duplicate makes it. A group brings its icons or
-- bars (one whose group is in the set rides with that copy); a
-- layout never copies, a reminder only beside its original. One id map over
-- the whole set, so anchors and chain rules between selected records re-point
-- to the copies. A copy that lands where its original lives takes " copy" and
-- Duplicate's nudge; one that lands elsewhere keeps its name and position, as
-- a move would. Returns the copies and the ids refused.
function Store.CopyMany(ids, target)
    local set, map, made, copies, refused = {}, {}, {}, {}, {}
    for _, id in ipairs(ids or {}) do set[id] = true end
    local toGroup = target and target.groupId and Store.Get(target.groupId)
    local toLayout = target and target.layoutId and Store.Get(target.layoutId)
    if toGroup and toGroup.type ~= "group" then toGroup = nil end
    if toLayout and toLayout.type ~= "layout" then toLayout = nil end
    -- the copy's home and whether that is its original's own, or nil when
    -- the target cannot take it
    local function Home(rec)
        if not target then
            if rec.groupId then return Store.Get(rec.groupId), true end
            return Store.Get(rec.layoutId), true
        end
        if toGroup then
            if rec.type ~= "icon" or not Store.GroupTakes(toGroup, rec.kind) then return nil end
            return toGroup, rec.groupId == toGroup.id
        end
        if not toLayout or rec.type == "reminder" then return nil end
        if rec.type == "icon" then return toLayout, not rec.groupId and rec.layoutId == toLayout.id end
        return toLayout, rec.layoutId == toLayout.id
    end
    for _, id in ipairs(ids or {}) do
        local rec = DB.records[id]
        local t = rec and rec.type
        local ok = false
        if rec and (((t == "icon" or t == "reminder") and rec.groupId and set[rec.groupId]) or RidesBarGroup(rec, set)) then
            ok = nil
        elseif t == "group" or t == "bar" or t == "icon" or t == "reminder" then
            local home, same = Home(rec)
            if home and home.members then
                local keep = (t == "icon" and home.type == "group") and Store.DynReadings(rec) or nil
                local c = CloneRecord(rec, map, made)
                if same then c.name = tostring(rec.name or "") .. " copy" end
                if t == "group" then
                    c.layoutId = home.id
                    if same then c.pos = Nudge(rec.pos, 24, -24) end
                    if Store.IsBarGroup(rec) then
                        CloneBars(rec, c, home, map, made)
                    else
                        CloneIcons(rec, c, map, made)
                    end
                elseif t == "bar" then
                    c.layoutId = home.id
                    if same then c.pos = Nudge(rec.pos, 0, -22) end
                elseif home.type == "group" then
                    -- into a group: the first free cell on the next render
                    c.groupId, c.layoutId, c.pos, c.gpos = home.id, nil, nil, nil
                else
                    -- free in a layout; a grouped icon takes PlaceInLayout's spot
                    local p = rec.pos
                    if same then
                        c.pos = Nudge(p, 42, 0)
                    elseif rec.groupId then
                        c.pos = {
                            x = math.floor((tonumber(p and p.x) or 0) + 0.5),
                            y = math.floor((tonumber(p and p.y) or -60) + 0.5),
                        }
                    end
                    c.groupId, c.gpos, c.layoutId = nil, nil, home.id
                end
                home.members[#home.members + 1] = c.id
                DB.records[c.id] = c
                Store.KeepDynReadings(c, keep)
                copies[#copies + 1] = c
                ok = true
            end
        end
        if ok == false then refused[#refused + 1] = id end
    end
    -- A stack travels only whole: when every icon of it was copied on its own
    -- into one group, the copies stack there too (a copied group brought its
    -- stacks along).
    local srcs, seenSrc = {}, {}
    for _, id in ipairs(ids or {}) do
        local rec = DB.records[id]
        local gid = rec and rec.type == "icon" and map[id] and rec.groupId
        if gid and not set[gid] and not seenSrc[gid] then
            seenSrc[gid] = true
            srcs[#srcs + 1] = DB.records[gid]
        end
    end
    for _, g in ipairs(srcs) do
        for _, st in ipairs(type(g.stacks) == "table" and g.stacks or {}) do
            local whole = type(st) == "table" and type(st.ids) == "table" and #st.ids >= 2
            local cids, home = {}, nil
            for _, sid in ipairs(whole and st.ids or {}) do
                local c = map[sid] and DB.records[map[sid]]
                if not (c and c.groupId and (home == nil or c.groupId == home)) then
                    whole = false
                    break
                end
                home = c.groupId
                cids[#cids + 1] = c.id
            end
            local hg = whole and DB.records[home]
            if hg then
                if type(hg.stacks) ~= "table" then hg.stacks = {} end
                hg.stacks[#hg.stacks + 1] = { ids = cids, at = map[st.at], name = st.name } -- raw-id: record ids
                Store.CleanStacks(hg)
            end
        end
    end
    for _, r in ipairs(made) do
        RemapAnchors(r, map, true)
        RemapRules(r, map, true)
    end
    if #copies > 0 then Store.Dirty("tree") end
    return copies, refused
end

-- Grow arrows add or remove one row or column on a visual edge: "bottom",
-- "left" or "right" (no top pair, the title bar owns that edge). Growth
-- directions flip logical to visual, so a visual edge is either the start of
-- its logical axis (index 0: every cell shifts one step) or its end (nothing
-- shifts). The engine then moves the group half a step so the icons stay put.
local GRID_MAX = 20   -- the schema's rows/cols max

-- An aura group's rows also grow as its icons wrap, so its row arrows count
-- the rows the editor draws (its icons as LayoutEngine's ShowsRec picks them).
-- A group showing every aura on a unit keeps its Rows with its other settings.
local function GridSize(g)
    if Store.ShowsAll(g) then
        return math.max(1, Store.Resolve(g, "unitAuras", "rows") or 1),
            math.max(1, Store.Resolve(g, "arrangement", "cols") or 6)
    end
    local rows = math.max(1, Store.Resolve(g, "arrangement", "rows") or 1)
    local cols = math.max(1, Store.Resolve(g, "arrangement", "cols") or 6)
    if g.groupKind == "aura" then
        for _, rec in ipairs(Store.IconsOf(g)) do
            local gp = rec.gpos
            local drawn
            if Store.IsLoaded(rec) then drawn = not Store.EditHidden(rec) else drawn = Store.UnloadedDrawn(rec) end
            if drawn and gp and gp.row and gp.col and gp.col < cols and gp.row >= rows then rows = gp.row + 1 end
        end
    end
    return rows, cols
end

-- axis ("row" | "col") and whether the edge is that axis's logical start
local function EdgeAxis(g, edge)
    if edge == "bottom" then
        return "row", Store.Resolve(g, "arrangement", "growthV") == "UP"
    end
    local leftFill = Store.Resolve(g, "arrangement", "growthH") == "LEFT"
    if edge == "left" then return "col", not leftFill end
    return "col", leftFill
end

-- can this arrow act? ok, reason ("max" | "min" | "full" | "cap"), and the
-- limit or the loaded count
function Store.GridEdgeCheck(groupId, edge, add)
    local g = Store.Get(groupId)
    if not (g and g.type == "group") then return false end
    local rows, cols = GridSize(g)
    local axis = EdgeAxis(g, edge)
    local n = (axis == "row") and rows or cols
    local showsAll = Store.ShowsAll(g)
    if add then
        local max = (showsAll and axis == "row") and Schema.iconGroup.unitAuras.fields.rows.max or GRID_MAX
        if n >= max then return false, "max", max end
        -- past the most it shows, a new line would stay empty
        if showsAll and rows * cols >= (Schema.UNIT_AURA_MAX or 40) then
            return false, "cap", Schema.UNIT_AURA_MAX or 40
        end
        return true
    end
    if n <= 1 then return false, "min" end
    if showsAll then return true end
    -- an aura group's icons wrap onto another row, so a column never runs out of cells
    if g.groupKind == "aura" and axis == "col" then return true end
    -- Never shrink below the icons: the static grid would grow the line back,
    -- so the click would look like it did nothing. Unloaded icons do not
    -- count; they re-home when they return.
    local live = 0
    for _, rec in ipairs(Store.IconsOf(g)) do
        if Store.IsLoaded(rec) then live = live + 1 end
    end
    local cap = (axis == "row") and ((rows - 1) * cols) or (rows * (cols - 1))
    if live > cap then return false, "full", live end
    return true
end

-- Grow-arrow writer: resizes the axis and keeps every cell on its visual spot.
-- Icons in a removed line get gpos = nil and take the first free cell on the
-- next render.
function Store.GridEdge(groupId, edge, add)
    if not Store.GridEdgeCheck(groupId, edge, add) then return false end
    local g = Store.Get(groupId)
    local rows, cols = GridSize(g)
    local axis, atStart = EdgeAxis(g, edge)
    if Store.ShowsAll(g) then
        -- no cells of its own: the counts are the grid
        if axis == "row" then
            Store.SetOverride(g, "unitAuras", "rows", rows + (add and 1 or -1))
        else
            Store.SetOverride(g, "arrangement", "cols", cols + (add and 1 or -1))
        end
        Store.Dirty("tree")
        return true
    end
    local field = (axis == "row") and "row" or "col"
    local last = ((axis == "row") and rows or cols) - 1
    for _, rec in ipairs(Store.IconsOf(g)) do
        local gp = rec.gpos
        if gp and gp[field] then
            if add then
                if atStart then gp[field] = gp[field] + 1 end
            elseif gp[field] == (atStart and 0 or last) then
                rec.gpos = nil
            elseif atStart and gp[field] > 0 then
                gp[field] = gp[field] - 1
            end
        end
    end
    Store.SetOverride(g, "arrangement", (axis == "row") and "rows" or "cols",
        last + 1 + (add and 1 or -1))
    Store.Dirty("tree")
    return true
end

-- Queries

-- Layouts in the account's order (DB.layoutOrder, set by dragging them in the
-- sidebar); a layout the order does not name yet comes after, oldest first.
function Store.Layouts()
    local out = {}
    for _, rec in pairs(DB.records) do
        if rec.type == "layout" then out[#out + 1] = rec end
    end
    local rank = {}
    if type(DB.layoutOrder) == "table" then
        for i, id in ipairs(DB.layoutOrder) do
            if rank[id] == nil then rank[id] = i end
        end
    end
    table.sort(out, function(a, b)
        local ra, rb = rank[a.id], rank[b.id]
        if ra and rb then return ra < rb end
        if ra or rb then return ra ~= nil end
        return a.id < b.id
    end)
    return out
end

-- Moves a layout before another (beforeId nil = to the end) and saves the
-- whole order, so it holds on every character. False when nothing moves.
function Store.PlaceLayout(id, beforeId)
    local rec = DB.records[id]
    if not (rec and rec.type == "layout") or id == beforeId then return false end
    if beforeId ~= nil then
        local b = DB.records[beforeId]
        if not (b and b.type == "layout") then return false end
    end
    local order = {}
    for _, l in ipairs(Store.Layouts()) do
        if l.id ~= id then order[#order + 1] = l.id end
    end
    local at = #order + 1
    for i, lid in ipairs(order) do
        if lid == beforeId then at = i break end
    end
    table.insert(order, at, id)
    local same = type(DB.layoutOrder) == "table" and #DB.layoutOrder == #order
    if same then
        for i, lid in ipairs(order) do
            if DB.layoutOrder[i] ~= lid then same = false break end
        end
    end
    if same then return false end
    DB.layoutOrder = order
    Store.Dirty("tree")
    return true
end

function Store.ChildrenOf(layout)
    local groups, freeIcons, bars = {}, {}, {}
    for _, mid in ipairs(layout.members or {}) do
        local rec = DB.records[mid]
        if rec then
            if rec.type == "group" then groups[#groups + 1] = rec
            elseif rec.type == "icon" then freeIcons[#freeIcons + 1] = rec
            elseif rec.type == "bar" then bars[#bars + 1] = rec end
        end
    end
    return groups, freeIcons, bars
end

function Store.IconsOf(group)
    local out = {}
    for _, mid in ipairs(group.members or {}) do
        local rec = DB.records[mid]
        if rec and rec.type == "icon" then out[#out + 1] = rec end
    end
    return out
end

-- A group's icons and reminders in its member order: what the panel lists
-- under it (a reminder group holds both, its aura reminders being icons).
function Store.GroupMembers(group)
    local out = {}
    for _, mid in ipairs(group.members or {}) do
        local rec = DB.records[mid]
        if rec and (rec.type == "icon" or rec.type == "reminder") then out[#out + 1] = rec end
    end
    return out
end

-- A layout's children in its own member order, kinds mixed: the panel's order
-- (rail, layout page, export picker), which the rail drag rearranges. The
-- engine reads ChildrenOf, split by kind, so drawing never depends on it.
function Store.MembersOf(layout)
    local out = {}
    for _, mid in ipairs(layout.members or {}) do
        local rec = DB.records[mid]
        if rec and (rec.type == "group" or rec.type == "icon" or rec.type == "bar") then
            out[#out + 1] = rec
        end
    end
    return out
end

function Store.UI() return DB.ui end

-- the account's bar skins by id (Core\AD_BarSkins.lua)
function Store.SkinLib()
    DB.skins = DB.skins or {}
    return DB.skins
end

-- A custom item's live state for this character (its timer's end and its
-- stacks), kept so a /reload picks it up where it was. Written by
-- Drivers\AD_DriverCustom.lua; plain numbers only.
function Store.Runtime(recId)
    local rt = DB.runtime
    local perChar = rt and rt[CharKey()]
    return perChar and perChar[recId] or nil
end

function Store.SetRuntime(recId, state)
    if not recId then return end
    DB.runtime = DB.runtime or {}
    local key = CharKey()
    local perChar = DB.runtime[key]
    if not perChar then
        if state == nil then return end
        perChar = {}
        DB.runtime[key] = perChar
    end
    perChar[recId] = state
end

-- iterate every record (drivers prebuild from this at ADDON_LOADED)
function Store.EachRecord(fn)
    for id, rec in pairs(DB.records) do
        fn(id, rec)
    end
end

-- The scratch store: the settings search's stand-ins (one record of every kind,
-- UI\AD_Options.lua Options.Search) live in a table of their own, never in the
-- save. Between ScratchEnter and ScratchLeave every record read and write goes
-- there and Dirty is silent, so nothing draws, saves or refreshes a stand-in;
-- the save's other parts (settings, defaults) read through as they are.
-- settings: a table read in place of the save's settings while in (the search
-- reads every module switched on), nil to read the save's. SC.real: the save
-- while in, SC.db: the scratch table.
local SC = {}
Store.scratch = SC
function Store.ScratchEnter(settings)
    if SC.real or not DB then return end
    SC.real = DB
    if not SC.db then
        -- ids far past the save's, so no cache keyed by id mixes the two
        SC.db = setmetatable({ nextId = 2000000000, records = {} }, {
            __index = function(_, k) return SC.real and SC.real[k] end })
    end
    rawset(SC.db, "settings", settings)
    DB = SC.db
    barGroupOf = nil
end
function Store.ScratchLeave()
    if not SC.real then return end
    DB = SC.real
    SC.real = nil
    barGroupOf = nil
end
function Store.InScratch() return SC.real ~= nil end
-- the save's settings table, to copy from (never to write through)
function Store.Settings()
    local db = SC.real or DB
    return db and db.settings
end
-- the stand-ins made again (a new save, a new client language)
function Store.ScratchReset()
    if not SC.real then SC.db = nil end
end

-- Change notification

-- what: "tree" (records added/removed/moved), "style" (option values),
-- "load" (conditions). One coalesced rebuild per frame.
function Store.Dirty(what, id)
    if what == "tree" then barGroupOf = nil end
    -- a stand-in changes nothing anyone draws
    if SC.real then return end
    Events.Fire("AD_DIRTY", what, id)
end

-- Import and export use their own serializer: foreign text must never reach
-- loadstring. Tokens:
--   n<num>;  b1/b0  s<len>:<bytes>  t <k><v>... e
-- Only string/number keys and string/number/boolean/table values survive, the
-- shapes records hold. The result is LibDeflate-compressed, EncodeForPrint'ed
-- and prefixed "!AUI2!"; import also accepts the older "!AD1!" (same payload).

local function SerVal(v, out)
    local t = type(v)
    if t == "number" then
        out[#out + 1] = "n" .. string.format("%.17g", v) .. ";"
    elseif t == "boolean" then
        out[#out + 1] = v and "b1" or "b0"
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "table" then
        out[#out + 1] = "t"
        for k, val in pairs(v) do
            local kt, vt = type(k), type(val)
            if (kt == "string" or kt == "number")
                and (vt == "string" or vt == "number"
                     or vt == "boolean" or vt == "table") then
                SerVal(k, out)
                SerVal(val, out)
            end
        end
        out[#out + 1] = "e"
    end
end

-- A big string's read is a long step: run in the options window's slices it
-- pauses here (Store.Pause, which the window sets); anywhere else it runs
-- straight through.
local deserN = 0
local function Pause()
    local p = Store.Pause
    if p then p() end
end

local function DeserVal(str, pos, depth)
    depth = (depth or 0) + 1
    if depth > 32 or not pos or pos > #str then return nil, nil, "corrupt data" end
    local c = str:sub(pos, pos)
    if c == "n" then
        local e = str:find(";", pos + 1, true)
        if not e then return nil, nil, "corrupt number" end
        local num = tonumber(str:sub(pos + 1, e - 1))
        if not num then return nil, nil, "corrupt number" end
        return num, e + 1
    elseif c == "b" then
        return str:sub(pos + 1, pos + 1) == "1", pos + 2
    elseif c == "s" then
        local col = str:find(":", pos + 1, true)
        if not col then return nil, nil, "corrupt string" end
        local len = tonumber(str:sub(pos + 1, col - 1))
        if not len or len < 0 or len > #str then return nil, nil, "corrupt string" end
        local s = str:sub(col + 1, col + len)
        if #s ~= len then return nil, nil, "truncated string" end
        return s, col + len + 1
    elseif c == "t" then
        local tbl = {}
        pos = pos + 1
        local guard = 0
        while true do
            if pos > #str then return nil, nil, "unterminated table" end
            if str:sub(pos, pos) == "e" then return tbl, pos + 1 end
            guard = guard + 1
            if guard > 200000 then return nil, nil, "corrupt table" end
            deserN = deserN + 1
            if deserN % 256 == 0 then Pause() end
            local k, np, err = DeserVal(str, pos, depth)
            if err then return nil, nil, err end
            local v
            v, np, err = DeserVal(str, np, depth)
            if err then return nil, nil, err end
            if k ~= nil then tbl[k] = v end
            pos = np
        end
    end
    return nil, nil, "corrupt token"
end

local function GetDeflate()
    return (LibStub and LibStub:GetLibrary("LibDeflate", true)) or _G.LibDeflate
end

-- An item exported without its layout must look the same wherever it lands, so
-- the copy takes the layout's value for every row that applies to its kind and
-- that it does not set itself. `orig` is the live record it was copied from.
-- A character list names the maker's characters: never anyone else's.
local function DropPersonal(rec)
    if type(rec.c) == "table" then rec.c.chars = nil end
    -- someone else's code arrives off, until its new owner reads it and turns it on
    if type(rec.c) == "table" and type(rec.c.code) == "table" then rec.c.code.armed = nil end
    -- a wheel's key is its maker's own binding
    rec.wheelKey = nil
    -- the pack items its player deleted are theirs to keep out
    rec.packGone = nil
end

-- The maker's Save as Default looks (newDefaults) sit under every record's own
-- and its layout's, and no string carries them: an exported record takes the
-- ones it follows. `lay`: its layout when that travels too (its looks win).
local function BakeDefaults(copy, orig, lay)
    local nd = DB.newDefaults and DB.newDefaults[FamilyKey(orig)]
    if type(nd) ~= "table" then return end
    local fam = Schema[Store.FamilyOf(orig)]
    local famKey = FAMILY_OF_TYPE[orig.type]
    local linh = lay and type(lay.inh) == "table" and famKey and lay.inh[famKey] or nil
    copy.o = copy.o or {}
    for section, vals in pairs(nd) do
        local sec = fam and fam[section]
        if sec and type(vals) == "table" then
            for field, v in pairs(vals) do
                local def = sec.fields[field]
                local byLayout = linh and linh[section] and linh[section][field] ~= nil
                if def and not byLayout and Schema.Applies(def, sec, Store.KindOf(orig), orig.barMode) then
                    local o = copy.o[section] or {}
                    if o[field] == nil then o[field] = CopyDeep(v) end
                    copy.o[section] = o
                end
            end
        end
    end
end

local function BakeLook(copy, orig)
    local fi = InhOf(orig)
    if not fi then return end
    local fam = Schema[Store.FamilyOf(orig)]
    copy.o = copy.o or {}
    for section, vals in pairs(fi) do
        local sec = fam and fam[section]
        if sec then
            for field, v in pairs(vals) do
                local def = sec.fields[field]
                if def and Schema.Applies(def, sec, Store.KindOf(orig), orig.barMode) then
                    local o = copy.o[section] or {}
                    if o[field] == nil then o[field] = CopyDeep(v) end
                    copy.o[section] = o
                end
            end
        end
    end
end

-- Exports any set of records: each id, and a group's icons with it. A layout
-- in the set carries its own settings, position and conditions; which of its
-- children come along is the caller's pick, so its member list is trimmed to
-- the set. Whole records go (o, c, gpos, driver), so an import is a faithful
-- clone. Returns the string and the record count, or nil and a reason.
-- keep (optional): a record test; one that fails it stays out of the string,
-- and so does a left-out icon of a group that goes in.
function Store.Export(ids, keep)
    if type(ids) ~= "table" then ids = { ids } end
    local LD = GetDeflate()
    if not LD then return nil, "LibDeflate did not load" end
    local seen, recs = {}, {}
    local taken
    local function add(rec)
        if not rec or seen[rec.id] then return end
        if keep and not keep(rec) then return end
        seen[rec.id] = true
        -- the ID is saved on the item itself, so every later export of it
        -- carries the same one
        if not ValidUid(rec.uid) then
            taken = taken or UidSet()
            rec.uid = NewUid(taken)
        end
        local cp = CopyDeep(rec)
        cp.pack = nil
        -- a name that is just its spell's or item's: the importing client
        -- names it in its own language (Store.LocalizeName)
        if type(rec.name) == "string" and Store.LocalName(rec) == rec.name then cp.nameAuto = true end
        recs[#recs + 1] = cp
        if rec.type == "group" then
            for _, mid in ipairs(rec.members or {}) do add(DB.records[mid]) end
        end
    end
    for _, id in ipairs(ids) do add(DB.records[id]) end
    if #recs == 0 then return nil, "nothing ticked to export" end
    for _, rec in ipairs(recs) do
        -- a layout or group lists only the members that travel with it
        if rec.type == "layout" or rec.type == "group" then
            local m = {}
            for _, mid in ipairs(rec.members or {}) do
                if seen[mid] then m[#m + 1] = mid end
            end
            rec.members = m
            -- and only the stacks of those members (a stack short of two goes)
            if rec.type == "group" then Store.CleanStacks(rec) end
        end
        if rec.type ~= "layout" then
            -- its layout is not in the string: its looks travel baked in
            local orig = DB.records[rec.id]
            local lay = orig and Store.LayoutOf(orig)
            if lay and not seen[lay.id] then BakeLook(rec, orig) end
            -- so do the maker's own saved defaults, which no string carries
            if orig then BakeDefaults(rec, orig, lay and seen[lay.id] and lay or nil) end
            -- an icon's inherited own looks likewise: its layout's when that
            -- stays home, the defaults' unless the layout that goes has a list
            if orig and orig.type == "icon" and orig.ownLooks == nil then
                local ll = Store.LayoutOwnLooks(lay, orig.kind)
                local bake
                if ll then
                    if not seen[lay.id] then bake = ll end
                else
                    bake = Store.DefaultOwnLooks(orig.kind)
                end
                if bake then rec.ownLooks = CopyDeep(bake) end
            end
        end
        DropPersonal(rec)
    end
    -- at: when it was made, so a later string can tell newer from older;
    -- made / need: the version that made it and the format it needs; looks:
    -- the settings that draw where it was made (Store.LOOK_STEPS);
    -- game: the game it was made on; info: the maker's pack name, version,
    -- notes and link; disp: the maker's screen and scale (older versions skip both)
    local exIds = {}
    for i, rec in ipairs(recs) do exIds[i] = rec.id end
    local infoLay = Store.PackInfoLayout(exIds)
    local payload = { v = 1, kind = "adlayout", records = recs, at = time and time() or 0,
        made = Store.AddonVersion(), need = Store.FORMAT, looks = Store.LOOKS, game = Store.Game(), disp = Store.DisplayInfo(),
        info = infoLay and Store.CleanPackInfo(Store.PackInfo(infoLay.id)) or nil,
        skins = NS.BarSkins and NS.BarSkins.ForExport(recs) or nil }
    local out = {}
    SerVal(payload, out)
    local comp = LD:CompressDeflate(table.concat(out))
    return "!AUI2!" .. LD:EncodeForPrint(comp), #recs
end

function Store.ExportLayout(layoutId)
    local layout = DB.records[layoutId]
    if not layout or layout.type ~= "layout" then return nil, "no such layout" end
    local ids = { layoutId }
    for _, mid in ipairs(layout.members or {}) do ids[#ids + 1] = mid end
    return Store.Export(ids)
end

-- Every imported id is remapped to a fresh one, so imports never collide with
-- existing records, and Normalize() clamps every override against the schema,
-- so a tampered string degrades to defaults. Each layout in the string becomes
-- a new one; anything whose parent is not in it lands in the target:
-- `targetLayoutId`, else the first imported layout, else a new "Imported" one.
-- `opts.emptyGroups` brings each group in without its icons. A reminder that
-- comes without its group joins `opts.reminderGroupId` (a Reminder group),
-- else a new one in the target.
-- Returns { layouts, items, target, dropped = icons and reminders left out,
-- reminders, reminderGroup, refused = names of reminders the group had }, or
-- nil and a reason.
-- The string's payload, or nil and a reason. A string that needs a newer
-- format than this version reads (payload.need) is refused by name; one
-- made by a newer version still imports, what this one does not know left
-- out (Store.NewerMaker says so).
local function DecodeString(text)
    text = tostring(text or ""):gsub("%s+", "")
    if text == "" then return nil, "paste an export string first" end
    local body
    if text:sub(1, 6) == "!AUI2!" then
        body = text:sub(7)
    elseif text:sub(1, 5) == "!AD1!" then
        body = text:sub(6)
    else
        return nil, "not an Arc Auras export string"
    end
    local LD = GetDeflate()
    if not LD then return nil, "LibDeflate did not load" end
    local comp = LD:DecodeForPrint(body)
    if not comp then return nil, "corrupt string (bad characters)" end
    local raw = LD:DecompressDeflate(comp)
    if not raw then return nil, "corrupt string (bad compression)" end
    local payload, _, err = DeserVal(raw, 1)
    if err or type(payload) ~= "table" or payload.v ~= 1
        or payload.kind ~= "adlayout" or type(payload.records) ~= "table" then
        return nil, err or "corrupt string (bad payload)"
    end
    local need = tonumber(payload.need)
    if need and need > Store.FORMAT then
        return nil, ("this string was made with Arc Auras %s and needs a newer version: update Arc Auras to import it")
            :format(tostring(payload.made or "(newer)"))
    end
    Store.KeepStringLooks(payload)
    return payload
end

-- Each record of a string with its outermost container there: its layout, else
-- its group (a Bar Group lists its bars), else itself. Also the Bar Group of
-- each bar, by the string's own ids.
local function PackRoots(recs)
    local byId, box, out = {}, {}, {}
    for _, r in ipairs(recs) do
        if type(r) == "table" and r.id ~= nil then byId[r.id] = r end
    end
    for _, r in pairs(byId) do
        if r.type == "group" and Store.IsBarGroup(r) then
            for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do
                if byId[mid] and byId[mid].type == "bar" then box[mid] = r end
            end
        end
    end
    for _, r in ipairs(recs) do
        local top = type(r) == "table" and r or nil
        for _ = 1, top and 2 or 0 do
            top = byId[top.layoutId or false] or byId[top.groupId or false] or box[top.id or false] or top
        end
        if top then out[r] = top end
    end
    return out, box
end

function Store.Import(text, targetLayoutId, opts)
    local payload, err = DecodeString(text)
    if not payload then return nil, err end

    local VALID = { layout = true, group = true, icon = true, bar = true, reminder = true }
    -- opts.emptyGroups: a group in the string arrives without its icons (an
    -- icon exported alone, its group left home, still comes in). A reminder
    -- exported alone is set aside for a Reminder group here (`lone`).
    local dropIn, groupsIn, lone = {}, {}, {}
    for _, rec in ipairs(payload.records) do
        if type(rec) == "table" and rec.type == "group" and rec.id ~= nil then
            groupsIn[rec.id] = true
            if opts and opts.emptyGroups then dropIn[rec.id] = true end
        end
    end
    local map, newRecs, layouts, dropped = {}, {}, {}, 0
    -- An item keeps the ID it came with, so a later version of the string
    -- can find it; one this account already has (the same string twice, or
    -- a player's own export back) comes in as a copy with a fresh ID, and
    -- opts.asCopy gives every item a fresh one (a copy linked to no pack).
    local taken = UidSet()
    local at = tonumber(payload.at)
    at = (at and at >= 0) and math.floor(at) or 0
    local copied = {}
    for _, rec in ipairs(payload.records) do
        if type(rec) == "table" then
            if ValidUid(rec.uid) and not taken[rec.uid] and not (opts and opts.asCopy) then
                taken[rec.uid] = true
            else
                rec.uid = NewUid(taken)
                copied[rec] = true
            end
            rec.imported = at
            DropPersonal(rec)
        end
    end
    -- a copy belongs to no pack, so no update takes it away
    for rec, top in pairs((PackRoots(payload.records))) do
        rec.pack = copied[rec] and rec.uid or top.uid
    end
    for _, rec in ipairs(payload.records) do
        if type(rec) == "table" and rec.id ~= nil and VALID[rec.type] then
            if (rec.type == "icon" or rec.type == "reminder") and rec.groupId ~= nil and dropIn[rec.groupId] then
                dropped = dropped + 1
            elseif rec.type == "reminder" and not groupsIn[rec.groupId] then
                lone[#lone + 1] = rec
            else
                local nid = NewId()
                map[rec.id] = nid
                rec.id = nid
                newRecs[#newRecs + 1] = rec
                if rec.type == "layout" then layouts[#layouts + 1] = rec end
            end
        end
    end
    if #newRecs == 0 and #lone == 0 then return nil, "string holds nothing to import" end

    -- layouts first, so loose records have somewhere to land. A first import
    -- is the pack as its maker left it (a later update compares against it);
    -- a copy of one already here is named so and nudged off it.
    for _, rec in ipairs(layouts) do
        if type(rec.members) ~= "table" then rec.members = {} end
        rec.pos = type(rec.pos) == "table" and rec.pos or {}
        if copied[rec] then
            rec.name = tostring(rec.name or "Layout") .. " (import)"
            rec.pos.x = (tonumber(rec.pos.x) or 0) + 24
            rec.pos.y = (tonumber(rec.pos.y) or 0) - 24
        elseif rec.name == nil then
            rec.name = "Layout"
        end
        DB.records[rec.id] = rec
    end
    local target = Store.Get(targetLayoutId)
    if target and target.type ~= "layout" then target = nil end
    local items = {}
    for _, rec in ipairs(newRecs) do
        if type(rec.members) == "table" then
            local m = {}
            for _, old in ipairs(rec.members) do
                if map[old] then m[#m + 1] = map[old] end
            end
            rec.members = m
        end
        -- stacks the same way; Normalize below keeps them to the rules
        if rec.stacks ~= nil then RemapStacks(rec, map) end
        if rec.groupId ~= nil then rec.groupId = map[rec.groupId] end
        if rec.layoutId ~= nil then rec.layoutId = map[rec.layoutId] end
        RemapAnchors(rec, map, false)
        RemapRules(rec, map, false)
        if rec.type ~= "layout" and not rec.groupId and not rec.layoutId then
            -- a loose record (its parent is not in the string): a free
            -- child of the target layout rather than vanishing
            if not target then
                target = layouts[1] or Store.NewLayout("Imported")
                if type(target.members) ~= "table" then target.members = {} end
            end
            rec.layoutId = target.id
            rec.gpos = nil
            if rec.type == "icon" and type(rec.pos) ~= "table" then
                rec.pos = { x = 0, y = -60 }
            end
            target.members[#target.members + 1] = rec.id
            items[#items + 1] = rec
        end
        if rec.type ~= "layout" then DB.records[rec.id] = rec end
    end
    -- A lone reminder joins the picked Reminder group, else a new one placed
    -- like any. A group keeps one reminder per spell, item or hand (the Add
    -- window's rule): one it has already stays out, named in `refused`.
    local reminders, refused, rgroup = {}, {}, nil
    if #lone > 0 then
        rgroup = Store.Get(opts and opts.reminderGroupId)
        if not (rgroup and rgroup.type == "group" and rgroup.groupKind == "reminder") then rgroup = nil end
        local function Key(r)
            local d = type(r.driver) == "table" and r.driver or {}
            if r.kind == "enchant" then return "enchant:" .. ((d.hand == "off") and "off" or "main") end
            local item = r.kind == "item"
            local n = tonumber(d[item and "itemID" or "spellID"])
            return (item and "item:" or "spell:") .. tostring(n and math.floor(n) or "?")
        end
        for _, rec in ipairs(lone) do
            local have = false
            for _, r in ipairs(rgroup and Store.RemindersOf(rgroup) or {}) do
                if Key(r) == Key(rec) then have = true end
            end
            if have then
                refused[#refused + 1] = tostring(rec.name or "?")
            else
                if not rgroup then
                    if not target then
                        target = layouts[1] or Store.NewLayout("Imported")
                        if type(target.members) ~= "table" then target.members = {} end
                    end
                    rgroup = Store.NewGroup(target.id, "Reminders", "reminder")
                end
                rec.id = NewId()
                rec.groupId = rgroup.id
                rgroup.members[#rgroup.members + 1] = rec.id
                DB.records[rec.id] = rec
                reminders[#reminders + 1] = rec
            end
        end
        if #newRecs == 0 and #reminders == 0 then
            return nil, ("\"%s\" already has a reminder for %s: pick another Reminder group, or a new one.")
                :format(tostring(rgroup and rgroup.name or "?"), table.concat(refused, ", "))
        end
    end
    -- the skins its bars wear, the ones this account lacks
    if NS.BarSkins then NS.BarSkins.TakeIn(payload.skins) end
    -- names in this client's language (Store.LocalizeName); the maker's tag
    -- read before Normalize, which keeps no field it does not know
    local auto = {}
    for _, list in ipairs({ newRecs, reminders }) do
        for _, rec in ipairs(list) do
            if rec.nameAuto then auto[rec] = true end
            rec.nameAuto = nil
        end
    end
    Store.Normalize()
    for _, list in ipairs({ newRecs, reminders }) do
        for _, rec in ipairs(list) do Store.LocalizeName(rec, auto[rec]) end
    end
    Store.Dirty("tree")
    return { layouts = layouts, items = items, target = target, dropped = dropped,
        reminders = reminders, reminderGroup = rgroup, refused = refused }
end

-- One bar skin as a share string of its own (Core\AD_BarSkins.lua); the
-- layout import refuses it by its prefix.
Store.SKIN_PREFIX = "!ADSK1!"
function Store.ExportSkin(skin)
    local LD = GetDeflate()
    if not LD then return nil, "LibDeflate did not load" end
    if type(skin) ~= "table" then return nil, "no such skin" end
    local out = {}
    SerVal({ v = 1, kind = "adskin", skin = skin, made = Store.AddonVersion() }, out)
    return Store.SKIN_PREFIX .. LD:EncodeForPrint(LD:CompressDeflate(table.concat(out)))
end

-- The skin a share string holds (uncleaned), or nil and a reason.
function Store.DecodeSkin(text)
    text = tostring(text or ""):gsub("%s+", "")
    if text == "" then return nil, "paste a skin string first" end
    local n = #Store.SKIN_PREFIX
    if text:sub(1, n) ~= Store.SKIN_PREFIX then return nil, "not an Arc Auras skin string" end
    local LD = GetDeflate()
    if not LD then return nil, "LibDeflate did not load" end
    local comp = LD:DecodeForPrint(text:sub(n + 1))
    local raw = comp and LD:DecompressDeflate(comp)
    if not raw then return nil, "corrupt string" end
    local payload, _, err = DeserVal(raw, 1)
    if err or type(payload) ~= "table" or payload.v ~= 1 or payload.kind ~= "adskin"
        or type(payload.skin) ~= "table" then
        return nil, err or "corrupt string"
    end
    return payload.skin
end

-- One-layout form of Import: the first imported layout, or where the loose
-- items landed.
function Store.ImportLayout(text)
    local res, err = Store.Import(text)
    if not res then return nil, err end
    return res.layouts[1] or res.target
end

-- A string's records, read and left out of the account (the New Layout page
-- draws a shared layout from them): the payload, or nil and why. Its ids are
-- the maker's, so nothing here may look them up in the account.
function Store.Peek(text)
    return DecodeString(text)
end

-- Pack updates: a string's items find the ones an earlier version of it made
-- (rec.uid). The player updates the chosen parts of each in place, adds what
-- is new and removes pack items the string no longer has, or imports a copy.
-- The parts follow the editor tabs; Size & Position (placement, anchors,
-- sizes, strata, mouse) starts off, so the player's own placement stays.
Store.UPDATE_PARTS = { "tracking", "appearance", "showhide", "glows", "sounds", "text", "load", "names",
    "arrange", "position" }
Store.UPDATE_PART_LABELS = { tracking = "Tracking", appearance = "Appearance", showhide = "Conditions",
    glows = "Glows", sounds = "Sounds", text = "Text", load = "Load Conditions", names = "Names",
    arrange = "Group layout", position = "Size & Position" }
Store.UPDATE_PART_OFF = { position = true }

-- Every settings section's part, by family; t_adupdate fails on a section
-- missing here, so no setting is ever skipped by an update.
local PART_OF_SECTION = {
    icon = { alerts = "sounds", anchor = "position", appearance = "appearance", auraActive = "showhide",
        auraMissing = "showhide", auraSwipe = "appearance", groupBuff = "tracking", keybind = "text",
        label = "text", mouse = "position", outOfStock = "showhide", position = "position",
        pulse = "appearance", special = "appearance", stance = "tracking", states = "showhide",
        swipe = "appearance", text = "text", trinket = "tracking" },
    bar = { abilcolors = "appearance", anchor = "position", behavior = "showhide", cast = "appearance",
        deck = "appearance",
        fill = "appearance", frame = "position", glows = "glows", healpred = "appearance",
        healththresholds = "appearance",
        icon = "appearance", look = "appearance", powerthresholds = "appearance", ptextcolors = "text",
        rescolors = "appearance",
        predict = "appearance",
        range = "appearance", regen = "appearance", resource = "appearance", segments = "appearance",
        stacklook = "appearance",
        size = "position", states = "showhide",
        stackcolors = "appearance", texlook = "appearance", texstate = "showhide", pictext = "text",
        text = "text", textel = "text",
        thresholds = "appearance", ticks = "appearance", wheel = "appearance" },
    iconGroup = { anchor = "position", arrangement = "arrange", audio = "sounds", frame = "position",
        keybind = "text", look = "appearance", mouse = "position", timers = "text", pulse = "appearance",
        typeLook = "appearance", unitAuras = "tracking", barStack = "arrange",
        trinketGroup = "appearance", trinketSwap = "tracking" },
    layout = { mouse = "position" },
    reminder = { pulse = "appearance" },
}
-- fields whose part is not their section's
local PART_OF_FIELD = {
    ["bar.size.opacity"] = "appearance", ["bar.behavior.clickable"] = "position",
    ["bar.behavior.gcdMode"] = "tracking", ["iconGroup.arrangement.iconSize"] = "position",
    ["iconGroup.arrangement.iconWidth"] = "position", ["iconGroup.arrangement.iconHeight"] = "position",
    ["iconGroup.pulse.size"] = "position", ["reminder.pulse.size"] = "position",
}
-- a deck bar's two texts update with the texts, its colours and marks with the look
for f in pairs(Schema.bar.deck and Schema.bar.deck.fields or {}) do
    if f:find("^pos%u") or (f:find("^proc%u") and f ~= "procTicks") then PART_OF_FIELD["bar.deck." .. f] = "text" end
end
Store.PART_OF_SECTION = PART_OF_SECTION

-- nil: a section no part knows (kept as the player has it)
function Store.PartOf(family, section, field)
    local p = field and PART_OF_FIELD[family .. "." .. section .. "." .. field]
    if p then return p end
    if type(field) == "string" then
        if field:find("Glow", 1, true) then return "glows" end
        if field:find("[Ss]ound") or field:find("^tts") then return "sounds" end
    end
    local fam = PART_OF_SECTION[family]
    return fam and fam[section] or nil
end

-- the record's own keys; placement (pos, gpos, groupId, layoutId) and the
-- member order are handled apart. A layout's scale, strata, strata shift, set
-- center and pin are the player's own spot like its pos: Size & Position,
-- which starts off.
local PART_OF_KEY = { name = "names", driver = "tracking", triggers = "tracking", kind = "tracking",
    barKind = "tracking", barMode = "tracking", groupKind = "tracking", ownLooks = "showhide",
    scale = "position", strata = "position", strataShift = "position", centerSet = "position",
    pin = "position" }

-- conditions: the fade and show rules are Conditions, the rest is Load;
-- a character list is the player's own (nil: never updated)
local function CondPart(key)
    if key == "chars" then return nil end
    if key:find("^fade") or key:find("^showWhen") or key:find("^range") then return "showhide" end
    return "load"
end

local function SameData(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not SameData(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- One part of a record as flat keys, for telling what an update changes.
-- uidOf: a member id's uid, so a member order reads the same on both sides.
local function PartSlice(rec, part, uidOf)
    local fam = Store.FamilyOf(rec)
    local out = {}
    for k, p in pairs(PART_OF_KEY) do
        if p == part and rec[k] ~= nil then out["." .. k] = rec[k] end
    end
    -- a maker's name that is just the spell's reads as this client's name for
    -- it, so a translated name is no change (Store.LocalizeName)
    if part == "names" and rec.nameAuto and out[".name"] ~= nil then
        out[".name"] = Store.LocalName(rec) or out[".name"]
    end
    for s, vals in pairs(type(rec.o) == "table" and rec.o or {}) do
        if type(vals) == "table" then
            for f, v in pairs(vals) do
                if Store.PartOf(fam, s, f) == part then out[s .. "." .. f] = v end
            end
        end
    end
    for k, v in pairs(type(rec.c) == "table" and rec.c or {}) do
        if CondPart(k) == part then out["c." .. k] = v end
    end
    if rec.type == "layout" and type(rec.inh) == "table" then
        for fk, secs in pairs(rec.inh) do
            for s, vals in pairs(type(secs) == "table" and secs or {}) do
                for f, v in pairs(type(vals) == "table" and vals or {}) do
                    if Store.PartOf(fk, s, f) == part then out["inh." .. fk .. "." .. s .. "." .. f] = v end
                end
            end
        end
    end
    if part == "position" then
        out[".barGroup"] = rec.barGroup
        out[".pos"], out[".gpos"] = rec.pos, rec.gpos
        out[".groupId"], out[".layoutId"] = rec.groupId, rec.layoutId
    elseif part == "arrange" and type(rec.members) == "table" then
        -- the order of the members both sides have (uidOf skips the rest):
        -- items added or dropped are Add / Remove, never a change of order
        local m = {}
        for _, mid in ipairs(rec.members) do
            local u = uidOf(mid)
            if u then m[#m + 1] = u end
        end
        out[".members"] = m
        -- its stacks the same way: only the members both sides have, so the
        -- player's own icons and stacks are no change
        local sl = {}
        for _, st in ipairs(type(rec.stacks) == "table" and rec.stacks or {}) do
            local ids = {}
            for _, id in ipairs(type(st) == "table" and type(st.ids) == "table" and st.ids or {}) do
                local u = uidOf(id)
                if u then ids[#ids + 1] = u end
            end
            if #ids >= 2 then
                sl[#sl + 1] = { ids = ids, at = uidOf(st.at) or ids[1], name = st.name } -- raw-id: uids
            end
        end
        if #sl > 0 then out[".stacks"] = sl end
    end
    return out
end

-- A copy of an incoming record whose links read as local ids: anchors, rules,
-- its container (one not in the string reads as the player's own, since an
-- update cannot move it there), members through their uids. A bar's Bar Group
-- (barBox: the string's, by bar) reads the same way, as `barGroup` on the copy.
local function LocalView(inc, loc, map, barBox)
    local v = CopyDeep(inc)
    DropPersonal(v)
    RemapAnchors(v, map, false)
    RemapRules(v, map, false)
    for _, k in ipairs({ "groupId", "layoutId" }) do
        if v[k] ~= nil then v[k] = map[v[k]] end
    end
    if v.groupId == nil and v.layoutId == nil and inc.groupId == nil and inc.layoutId == nil then
        v.groupId, v.layoutId = loc.groupId, loc.layoutId
    elseif (inc.groupId ~= nil and v.groupId == nil) or (inc.layoutId ~= nil and v.layoutId == nil) then
        v.groupId, v.layoutId = loc.groupId, loc.layoutId
    end
    if loc.type == "bar" then
        local box = barBox and barBox[inc.id]
        local bg = Store.BarGroupOf(loc.id)
        if box or inc.layoutId == nil or map[inc.layoutId] == nil then
            v.barGroup = (box and map[box.id]) or (bg and bg.id) or nil
        end
    end
    return v
end

local SHARE_TYPES = { layout = true, group = true, icon = true, bar = true, reminder = true }

-- What a string would do here, without doing it: nil and a reason for a bad
-- string, else { items = { { inc, loc, status, parts } }, gone, counts,
-- relation, at, localAt, made, newer, info (the maker's pack info), uids }.
-- relation new: nothing of it is here (a plain import); older: made before
-- the copy here was. Status deleted: a new item the player deleted from the
-- pack, left out unless ApplyUpdate's opts.revive.
function Store.PlanUpdate(text)
    local payload, err = DecodeString(text)
    if not payload then return nil, err end
    local byUid = {}
    for _, r in pairs(DB.records) do
        if ValidUid(r.uid) then byUid[r.uid] = r end
    end
    local inc, inUids = {}, {}
    for _, r in ipairs(payload.records) do
        if type(r) == "table" and r.id ~= nil and SHARE_TYPES[r.type] then
            inc[#inc + 1] = r
            if ValidUid(r.uid) then inUids[r.uid] = true end
        end
    end
    -- incoming id -> local id; a new record reads as a mark of its own, so a
    -- link to it always differs from the player's
    local map, incUid = {}, {}
    for _, r in ipairs(inc) do
        local loc = ValidUid(r.uid) and byUid[r.uid] or nil
        map[r.id] = (loc and loc.type == r.type) and loc.id or ("new:" .. tostring(r.id))
        incUid[r.id] = r.uid
    end
    local at = tonumber(payload.at)
    local roots, barBox = PackRoots(inc)
    local plan = { payload = payload, items = {}, gone = {}, map = map, roots = roots, barBox = barBox,
        at = (at and at >= 0) and math.floor(at) or 0, made = payload.made,
        newer = Store.NewerMaker(payload.made), otherGame = Store.OtherGame(payload),
        info = Store.CleanPackInfo(payload.info), uids = inUids,
        matched = 0, changed = 0, new = 0, same = 0, deleted = 0 }
    local localAt
    -- the layouts here that the string carries: an item under one of them was
    -- exported with its looks inherited, any other with them baked in
    local layIn = {}
    for _, r in ipairs(inc) do
        if r.type == "layout" and type(map[r.id]) == "number" then layIn[map[r.id]] = true end
    end
    for _, r in ipairs(inc) do
        Pause()
        local lid = map[r.id]
        local loc = type(lid) == "number" and DB.records[lid] or nil
        local item = { inc = r, loc = loc, name = r.name, type = r.type, parts = {} }
        if loc then
            plan.matched = plan.matched + 1
            local view = LocalView(r, loc, map, barBox)
            -- the local side read as an export of it would read (the maker's
            -- own items inherit what their string carries baked in)
            local mine = loc
            if loc.type ~= "layout" then
                mine = CopyDeep(loc)
                local lay = Store.LayoutOf(loc)
                local carried = lay and layIn[lay.id]
                if lay and not carried then BakeLook(mine, loc) end
                BakeDefaults(mine, loc, carried and lay or nil)
                local bg = loc.type == "bar" and Store.BarGroupOf(loc.id)
                mine.barGroup = bg and bg.id or nil
            end
            -- a container's order counts only the members it holds on both
            -- sides (one kept elsewhere by the player is not a change)
            local here, there = {}, {}
            for _, mid in ipairs(type(loc.members) == "table" and loc.members or {}) do
                local m = DB.records[mid]
                if m and m.uid then here[m.uid] = true end
            end
            for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do
                if incUid[mid] then there[incUid[mid]] = true end
            end
            local localUid = function(mid)
                local m = DB.records[mid]
                local u = m and m.uid
                return (u and there[u]) and u or nil
            end
            local viewUid = function(mid)
                local u = incUid[mid]
                return (u and here[u]) and u or nil
            end
            local any = false
            for _, p in ipairs(Store.UPDATE_PARTS) do
                if not SameData(PartSlice(mine, p, localUid), PartSlice(view, p, viewUid)) then
                    item.parts[p] = true
                    any = true
                end
            end
            item.status = any and "changed" or "same"
            if any then plan.changed = plan.changed + 1 else plan.same = plan.same + 1 end
            local la = tonumber(loc.imported)
            if la and la > 0 and (not localAt or la > localAt) then localAt = la end
        else
            item.status = "new"
            plan.new = plan.new + 1
        end
        plan.items[#plan.items + 1] = item
    end
    -- a pack item this player deleted stays out (Store.Delete keeps its uid on
    -- its layout), and so does a new item inside one
    local dead = Store.DeletedUids()
    if next(dead) then
        local byInc = {}
        for _, item in ipairs(plan.items) do byInc[item.inc.id] = item end
        local moved = true
        while moved do
            moved = false
            for _, item in ipairs(plan.items) do
                local inc = item.inc
                local box = byInc[inc.groupId] or byInc[inc.layoutId]
                if item.status == "new" and (dead[inc.uid] or (box and box.status == "deleted")) then
                    item.status = "deleted"
                    plan.new = plan.new - 1
                    plan.deleted = plan.deleted + 1
                    moved = true
                end
            end
        end
    end
    -- the pack's own items the string no longer has, inside what it matched
    -- (one that came in with another string is not the pack's)
    local seen = {}
    for _, item in ipairs(plan.items) do
        local loc = item.loc
        if loc and (loc.type == "layout" or loc.type == "group") then
            for _, mid in ipairs(loc.members or {}) do
                local m = DB.records[mid]
                if m and not seen[mid] and m.imported ~= nil and m.pack == loc.pack and not inUids[m.uid] then
                    seen[mid] = true
                    plan.gone[#plan.gone + 1] = m
                end
            end
        end
    end
    plan.localAt = localAt
    if plan.matched == 0 then
        plan.relation = "new"
    elseif plan.changed == 0 and plan.new == 0 and #plan.gone == 0 then
        plan.relation = "same"
    elseif localAt and plan.at > 0 and plan.at < localAt then
        plan.relation = "older"
    else
        plan.relation = "update"
    end
    return plan
end

local function Contains(list, id)
    for _, v in ipairs(list or {}) do
        if v == id then return true end
    end
    return false
end

-- Size & Position's placement: the container the string puts it in (when
-- that container is in the string) and its spot there.
local function Place(loc, view)
    if loc.type == "icon" then
        if view.groupId ~= nil and view.groupId ~= loc.groupId then
            if not Store.MoveIcon(loc.id, view.groupId, nil, nil, view.gpos) then return end
        elseif view.groupId == nil and view.layoutId ~= nil and (loc.groupId ~= nil or loc.layoutId ~= view.layoutId) then
            if not Store.MoveIcon(loc.id, nil, view.layoutId, view.pos) then return end
        end
    elseif (loc.type == "bar" or loc.type == "group") and view.layoutId ~= nil and view.layoutId ~= loc.layoutId then
        Store.MoveToLayout(loc.id, view.layoutId)
    end
    if loc.groupId ~= nil then
        loc.gpos = CopyDeep(view.gpos)
    else
        loc.pos = CopyDeep(view.pos)
    end
end

-- Puts a bar in a Bar Group (on its layout first) where the string lists it:
-- after the nearest bar before it that is there, else before the nearest after.
local function JoinBarGroup(bar, g, order, map)
    if Store.BarGroupOf(bar.id) == g or not Store.BarGroupTakes(g, bar) then return end
    if bar.layoutId ~= g.layoutId and not Store.MoveToLayout(bar.id, g.layoutId) then return end
    local at, here, index = {}, 1, nil
    for i, mid in ipairs(g.members) do at[mid] = i end
    for i, iid in ipairs(order) do
        if map[iid] == bar.id then here = i end
    end
    for i = here - 1, 1, -1 do
        local k = at[map[order[i]] or false]
        if k then index = k + 1 break end
    end
    for i = here + 1, index and 0 or #order do
        local k = at[map[order[i]] or false]
        if k then index = k break end
    end
    Store.MoveBar(bar.id, g.id, index)
end

-- One part of a matched record, from its local view.
local function ApplyPart(loc, view, part, map)
    local fam = Store.FamilyOf(loc)
    for k, p in pairs(PART_OF_KEY) do
        if p == part then loc[k] = CopyDeep(view[k]) end
    end
    local secs = {}
    for s in pairs(type(loc.o) == "table" and loc.o or {}) do secs[s] = true end
    for s in pairs(type(view.o) == "table" and view.o or {}) do secs[s] = true end
    for s in pairs(secs) do
        local lo, vo = loc.o and loc.o[s], view.o and view.o[s]
        local fields = {}
        for f in pairs(type(lo) == "table" and lo or {}) do fields[f] = true end
        for f in pairs(type(vo) == "table" and vo or {}) do fields[f] = true end
        for f in pairs(fields) do
            if Store.PartOf(fam, s, f) == part then
                -- a false from the string must survive: it switches a setting off
                local v
                if type(vo) == "table" then v = vo[f] end
                loc.o = loc.o or {}
                if v == nil then
                    if type(loc.o[s]) == "table" then loc.o[s][f] = nil end
                else
                    loc.o[s] = type(loc.o[s]) == "table" and loc.o[s] or {}
                    loc.o[s][f] = CopyDeep(v)
                end
            end
        end
        if loc.o and type(loc.o[s]) == "table" and next(loc.o[s]) == nil then loc.o[s] = nil end
    end
    local keys = {}
    for k in pairs(type(loc.c) == "table" and loc.c or {}) do keys[k] = true end
    for k in pairs(type(view.c) == "table" and view.c or {}) do keys[k] = true end
    for k in pairs(keys) do
        if CondPart(k) == part then
            loc.c = loc.c or {}
            loc.c[k] = CopyDeep(view.c and view.c[k])
        end
    end
    if loc.type == "layout" then
        local fks = {}
        for fk in pairs(type(loc.inh) == "table" and loc.inh or {}) do fks[fk] = true end
        for fk in pairs(type(view.inh) == "table" and view.inh or {}) do fks[fk] = true end
        for fk in pairs(fks) do
            local ls = loc.inh and loc.inh[fk] or {}
            local vs = view.inh and view.inh[fk] or {}
            local ss = {}
            for s in pairs(ls) do ss[s] = true end
            for s in pairs(vs) do ss[s] = true end
            for s in pairs(ss) do
                local fields = {}
                for f in pairs(type(ls[s]) == "table" and ls[s] or {}) do fields[f] = true end
                for f in pairs(type(vs[s]) == "table" and vs[s] or {}) do fields[f] = true end
                for f in pairs(fields) do
                    if Store.PartOf(fk, s, f) == part then
                        local v
                        if type(vs[s]) == "table" then v = vs[s][f] end
                        loc.inh = loc.inh or {}
                        loc.inh[fk] = loc.inh[fk] or {}
                        loc.inh[fk][s] = loc.inh[fk][s] or {}
                        loc.inh[fk][s][f] = CopyDeep(v)
                    end
                end
            end
        end
    end
    if part == "position" then
        Place(loc, view)
    elseif part == "arrange" and type(loc.members) == "table" then
        -- the string's order for members in both, the player's own after them
        local order, set = {}, {}
        for _, iid in ipairs(type(view.members) == "table" and view.members or {}) do
            local lid = map[iid]
            if type(lid) == "number" and Contains(loc.members, lid) and not set[lid] then
                order[#order + 1] = lid
                set[lid] = true
            end
        end
        for _, id in ipairs(loc.members) do
            if not set[id] then order[#order + 1] = id end
        end
        loc.members = order
        -- the string's stacks, then the player's own (no item of the string's
        -- group in them); a mixed one is the string's. Normalize tidies.
        if loc.type == "group" and (loc.stacks ~= nil or view.stacks ~= nil) then
            local carried = {}
            for _, iid in ipairs(type(view.members) == "table" and view.members or {}) do
                if type(map[iid]) == "number" then carried[map[iid]] = true end
            end
            local v = { stacks = CopyDeep(view.stacks) }
            RemapStacks(v, map)
            local list = type(v.stacks) == "table" and v.stacks or {}
            for _, st in ipairs(type(loc.stacks) == "table" and loc.stacks or {}) do
                local own = type(st) == "table" and type(st.ids) == "table"
                for _, id in ipairs(own and st.ids or {}) do
                    if carried[id] then own = false end
                end
                if own then list[#list + 1] = st end
            end
            loc.stacks = list
        end
    end
end

-- Applies a plan. opts: parts = { [part] = true } (default: all but Size &
-- Position), add (new items, on), remove (pack items the string dropped, on),
-- skip = { [uid] = true } (items left alone), revive (items the player deleted
-- from the pack come back, off), targetLayoutId (where new loose items land).
-- A group the pack dropped stays, as the player's, while it holds their own
-- items or one the string still has. Returns { updated,
-- added, removed, target, undo = the layout its undo is kept under }.
function Store.ApplyUpdate(plan, opts)
    opts = opts or {}
    -- every record as it was, for the undo (only what changes is kept)
    local before = CopyDeep(DB.records)
    local parts = opts.parts
    if not parts then
        parts = {}
        for _, p in ipairs(Store.UPDATE_PARTS) do
            if not Store.UPDATE_PART_OFF[p] then parts[p] = true end
        end
    end
    local map = {}
    for _, item in ipairs(plan.items) do
        if item.loc then map[item.inc.id] = item.loc.id end
    end
    local adds = {}
    for i, item in ipairs(plan.items) do
        if (item.status == "new" and opts.add ~= false) or (item.status == "deleted" and opts.revive) then
            map[item.inc.id] = NewId()
            adds[#adds + 1] = { item = item, i = i }
        end
    end
    local RANK = { layout = 1, group = 2 }
    table.sort(adds, function(a, b)
        local ra, rb = RANK[a.item.type] or 3, RANK[b.item.type] or 3
        if ra ~= rb then return ra < rb end
        return a.i < b.i
    end)
    local target = Store.Get(opts.targetLayoutId)
    if target and target.type ~= "layout" then target = nil end
    if not target then
        for _, item in ipairs(plan.items) do
            if item.loc and item.loc.type == "layout" then target = item.loc break end
        end
    end
    local taken = UidSet()
    local res = { updated = 0, added = 0, removed = 0 }
    for _, a in ipairs(adds) do
        local rec = CopyDeep(a.item.inc)
        rec.id = map[a.item.inc.id]
        if ValidUid(rec.uid) and not taken[rec.uid] then taken[rec.uid] = true else rec.uid = NewUid(taken) end
        rec.imported = plan.at
        local top = plan.roots[a.item.inc]
        local tl = top ~= a.item.inc and DB.records[map[top.id] or false]
        rec.pack = tl and (tl.pack or tl.uid) or rec.uid
        DropPersonal(rec)
        RemapAnchors(rec, map, false)
        RemapRules(rec, map, false)
        -- a new container fills as its items arrive; matched ones join it
        -- only through Size & Position
        if type(rec.members) == "table" then rec.members = {} end
        -- its stacks name the local ids; Normalize keeps what joined
        if rec.stacks ~= nil then RemapStacks(rec, map) end
        rec.groupId = rec.groupId ~= nil and map[rec.groupId] or nil
        rec.layoutId = rec.layoutId ~= nil and map[rec.layoutId] or nil
        DB.records[rec.id] = rec
        if rec.type ~= "layout" then
            local parent = (rec.groupId and DB.records[rec.groupId]) or (rec.layoutId and DB.records[rec.layoutId])
            if not parent then
                target = target or Store.NewLayout("Imported")
                if type(target.members) ~= "table" then target.members = {} end
                rec.groupId, rec.gpos, rec.layoutId = nil, nil, target.id
                if type(rec.pos) ~= "table" then rec.pos = { x = 0, y = -60 } end
                parent = target
            end
            parent.members = type(parent.members) == "table" and parent.members or {}
            if not Contains(parent.members, rec.id) then parent.members[#parent.members + 1] = rec.id end
        end
        res.added = res.added + 1
    end
    -- a Bar Group lists its bars, a bar names no group: a new bar joins its
    -- group here, one the player has does through Size & Position (below)
    local function JoinBars(want)
        for _, item in ipairs(plan.items) do
            local g, order = DB.records[map[item.inc.id] or false], item.inc.members
            if g and Store.IsBarGroup(g) and type(order) == "table" then
                for _, iid in ipairs(order) do
                    local bar = want[iid] and DB.records[map[iid] or false]
                    if bar then JoinBarGroup(bar, g, order, map) end
                end
            end
        end
    end
    local newBars, moveBars = {}, {}
    for _, a in ipairs(adds) do newBars[a.item.inc.id] = true end
    Store.ForgetBarGroups()
    JoinBars(newBars)
    for _, item in ipairs(plan.items) do
        local loc = item.loc
        if loc and DB.records[loc.id] == loc then
            if item.status == "changed" and not (opts.skip and opts.skip[item.inc.uid]) then
                local view = LocalView(item.inc, loc, map, plan.barBox)
                if loc.type == "bar" and parts.position and item.parts.position then
                    if view.barGroup ~= nil then
                        moveBars[item.inc.id] = true
                    elseif Store.BarGroupOf(loc.id) then
                        Store.MoveBar(loc.id, nil)
                    end
                end
                local touched = false
                for _, p in ipairs(Store.UPDATE_PARTS) do
                    if parts[p] and item.parts[p] then
                        ApplyPart(loc, view, p, map)
                        touched = true
                    end
                end
                if touched then res.updated = res.updated + 1 end
            end
            loc.imported = plan.at
            local top = plan.roots[item.inc]
            local tl = DB.records[map[top.id] or false]
            loc.pack = (top.type == "layout" and tl and tl.uid) or loc.pack or (tl and tl.uid) or loc.uid
        end
    end
    JoinBars(moveBars)
    if opts.remove ~= false then
        for _, m in ipairs(plan.gone) do
            -- own: something the pack never had lives in it; held: something
            -- the string still has (Size & Position off, or Keep mine)
            local own, held, dropped = false, false, {}
            if m.type == "group" then
                for _, mid in ipairs(m.members or {}) do
                    local r = DB.records[mid]
                    if r and plan.uids[r.uid] then
                        held = true
                    elseif r and (r.imported == nil or r.pack ~= m.pack) then
                        own = true
                    elseif r then
                        dropped[#dropped + 1] = mid
                    end
                end
            end
            if not (own or held) and m.type ~= "layout" and DB.records[m.id] == m then
                -- the pack dropped it, the player did not: nothing to keep out
                Store.Delete(m.id, true)
                res.removed = res.removed + 1
            elseif own or held then
                -- the pack let it go: it is the player's now, never offered for
                -- removal again
                m.imported, m.pack = nil, nil
                -- with nothing of the player's in it, what the pack dropped goes
                for _, mid in ipairs(own and {} or dropped) do
                    Store.Delete(mid, true)
                    res.removed = res.removed + 1
                end
            end
        end
    end
    Store.PruneDeleted(plan.uids)
    res.target = target
    -- names in this client's language, as an import's (Store.LocalizeName): a
    -- maker's spell-only name is followed on a new record, or on one whose
    -- names this update took; any name this client cannot draw is fixed
    local named = {}
    for _, item in ipairs(plan.items) do
        local id = map[item.inc.id]
        local live = id and DB.records[id]
        if live then
            local took = item.loc == nil or (item.loc == live and parts.names and item.parts and item.parts.names
                and item.status == "changed" and not (opts.skip and opts.skip[item.inc.uid]))
            named[#named + 1] = { live, took and item.inc.nameAuto == true }
            live.nameAuto = nil
        end
    end
    Store.Normalize()
    for _, p in ipairs(named) do Store.LocalizeName(p[1], p[2]) end
    res.undo = Store.KeepUndo(plan, res, before)
    Store.Dirty("tree")
    return res
end

-- The maker's pack info: a name, a version, notes and a link, typed on the
-- export side, kept per layout (DB.packInfo[layoutId], never in a record) and
-- carried in the string's payload as `info`. Plain text, capped; nil when
-- nothing is set.
Store.PACK_INFO_CAPS = { name = 60, version = 20, notes = 300, link = 200 }

function Store.CleanPackInfo(t)
    if type(t) ~= "table" then return nil end
    local out, any = {}, false
    for k, cap in pairs(Store.PACK_INFO_CAPS) do
        local v = t[k]
        if type(v) == "number" then v = tostring(v) end
        if type(v) == "string" then
            v = v:gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
            -- a cut never leaves half a character behind
            if #v > cap then v = v:sub(1, cap):gsub("[\192-\255][\128-\191]*$", "") end
            if v ~= "" then
                out[k] = v
                any = true
            end
        end
    end
    return any and out or nil
end

function Store.PackInfo(layoutId)
    local t = type(DB.packInfo) == "table" and DB.packInfo[layoutId] or nil
    return type(t) == "table" and t or nil
end

function Store.SetPackInfo(layoutId, key, value)
    local lay = DB.records[layoutId]
    if not (lay and lay.type == "layout" and Store.PACK_INFO_CAPS[key]) then return false end
    if type(DB.packInfo) ~= "table" then DB.packInfo = {} end
    local cur = DB.packInfo[layoutId] or {}
    cur[key] = value
    DB.packInfo[layoutId] = Store.CleanPackInfo(cur)
    if next(DB.packInfo) == nil then DB.packInfo = nil end
    return true
end

-- The layout whose pack info a set of records carries: the first layout in
-- it, else the layout of its first record that has one.
function Store.PackInfoLayout(ids)
    if type(ids) ~= "table" then ids = { ids } end
    for _, id in ipairs(ids) do
        local r = DB.records[id]
        if r and r.type == "layout" then return r end
    end
    for _, id in ipairs(ids) do
        local lay = DB.records[id] and Store.LayoutOf(DB.records[id])
        if lay then return lay end
    end
end

-- Every uid the player deleted from a pack, over all layouts.
function Store.DeletedUids()
    local out = {}
    for _, r in pairs(DB.records) do
        if r.type == "layout" and type(r.packGone) == "table" then
            for u in pairs(r.packGone) do out[u] = true end
        end
    end
    return out
end

-- After a string is applied: a deleted item it no longer has, from a container
-- it still carries, is gone from the pack too, so it needs keeping out no more.
function Store.PruneDeleted(uids)
    if type(uids) ~= "table" then return end
    for _, r in pairs(DB.records) do
        if r.type == "layout" and type(r.packGone) == "table" then
            for u, box in pairs(r.packGone) do
                if box ~= true and uids[box] and not uids[u] then r.packGone[u] = nil end
            end
            if next(r.packGone) == nil then r.packGone = nil end
        end
    end
end

-- The layout an update's undo is kept under: the first layout it matched,
-- else the layout of the first item it matched, else where it put new items.
local function UndoKey(plan, res)
    for _, item in ipairs(plan.items) do
        local loc = item.loc
        if loc and loc.type == "layout" and DB.records[loc.id] == loc then return loc.id end
    end
    for _, item in ipairs(plan.items) do
        local loc = item.loc
        local lay = loc and DB.records[loc.id] == loc and Store.LayoutOf(loc)
        if lay then return lay.id end
    end
    local t = res and res.target
    return (t and DB.records[t.id] == t) and t.id or nil
end

-- One undo per layout (DB.undo[layoutId]): every record the update changed or
-- removed, as it was, and the ids it added. The next update of that layout
-- replaces it, and so does a later update touching the same records (the
-- older undo would put back what that one changed). Returns its layout id.
function Store.KeepUndo(plan, res, before)
    local recs, added, removed, touched, n = {}, {}, {}, {}, 0
    for id, old in pairs(before) do
        local now = DB.records[id]
        if now == nil or not SameData(old, now) then
            recs[id] = old
            touched[id] = true
            n = n + 1
            if now == nil then removed[#removed + 1] = id end
        end
    end
    for id in pairs(DB.records) do
        if before[id] == nil then
            added[#added + 1] = id
            touched[id] = true
        end
    end
    -- a bar names no Bar Group: one the update only moved between them is kept too
    local wasIn = {}
    for id, old in pairs(before) do
        if old.type == "group" and Store.IsBarGroup(old) then
            for _, mid in ipairs(type(old.members) == "table" and old.members or {}) do wasIn[mid] = id end
        end
    end
    Store.ForgetBarGroups()
    for id, old in pairs(before) do
        if old.type == "bar" and DB.records[id] and recs[id] == nil then
            local bg = Store.BarGroupOf(id)
            if wasIn[id] ~= (bg and bg.id or nil) then
                recs[id] = old
                touched[id] = true
                n = n + 1
            end
        end
    end
    if n == 0 and #added == 0 then return nil end
    local key = UndoKey(plan, res)
    if not key then return nil end
    table.sort(added, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
    if type(DB.undo) ~= "table" then DB.undo = {} end
    for k, u in pairs(DB.undo) do
        local hit = k == key or type(u) ~= "table"
        if not hit then
            for id in pairs(type(u.recs) == "table" and u.recs or {}) do
                if touched[id] then
                    hit = true
                    break
                end
            end
            for _, id in ipairs(type(u.added) == "table" and u.added or {}) do
                if touched[id] then
                    hit = true
                    break
                end
            end
        end
        if hit then DB.undo[k] = nil end
    end
    table.sort(removed, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
    local info = plan.info
    DB.undo[key] = { when = time and time() or 0, made = plan.at, version = info and info.version,
        pack = info and info.name, recs = recs, added = added, removed = removed }
    return key
end

-- What a layout's undo would put back, or nil: { when, made, version, pack,
-- count = the records it touches }.
function Store.UndoInfo(layoutId)
    local u = type(DB.undo) == "table" and DB.undo[layoutId] or nil
    if type(u) ~= "table" then return nil end
    local n = #(type(u.added) == "table" and u.added or {})
    for _ in pairs(type(u.recs) == "table" and u.recs or {}) do n = n + 1 end
    return { when = u.when, made = u.made, version = u.version, pack = u.pack, count = n }
end

-- Undoes a layout's last update: the records it changed or removed come back
-- as they were (ids and uids too) and what it added goes. What the player
-- deleted since stays deleted (and remembered), and an added container holding
-- something the player made since stays, as theirs. Returns { restored,
-- removed, kept }, or nil and a reason.
function Store.UndoUpdate(layoutId)
    local u = type(DB.undo) == "table" and DB.undo[layoutId] or nil
    if type(u) ~= "table" then return nil, "nothing to undo" end
    DB.undo[layoutId] = nil
    if next(DB.undo) == nil then DB.undo = nil end
    local recs = {}
    local byUpdate = {}
    for _, id in ipairs(type(u.removed) == "table" and u.removed or {}) do byUpdate[id] = true end
    for id, old in pairs(type(u.recs) == "table" and u.recs or {}) do
        -- one the update changed and the player deleted since stays deleted
        if DB.records[id] ~= nil or byUpdate[id] then recs[id] = old end
    end
    local addedSet = {}
    for _, id in ipairs(type(u.added) == "table" and u.added or {}) do addedSet[id] = true end
    -- an added container stays while it holds something the player made since
    local stays = {}
    for _ = 1, 3 do
        for id in pairs(addedSet) do
            local r = DB.records[id]
            if r and not stays[id] then
                for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do
                    if DB.records[mid] and ((not addedSet[mid] and recs[mid] == nil) or stays[mid]) then
                        stays[id] = true
                    end
                end
            end
        end
    end
    local res = { restored = 0, removed = 0, kept = 0 }
    -- the bars each Bar Group lists before anything comes back
    local listed, nowIn = {}, {}
    for id, r in pairs(DB.records) do
        if r.type == "group" and Store.IsBarGroup(r) then
            listed[id] = type(r.members) == "table" and r.members or {}
            for _, mid in ipairs(listed[id]) do nowIn[mid] = id end
        end
    end
    for id in pairs(addedSet) do
        local r = DB.records[id]
        if r and stays[id] then
            r.imported, r.pack = nil, nil
            res.kept = res.kept + 1
        elseif r then
            DB.records[id] = nil
            res.removed = res.removed + 1
        end
    end
    local since = {}
    for id, old in pairs(recs) do
        local now = DB.records[id]
        if now and now.type == "layout" and type(now.packGone) == "table" then since[id] = now.packGone end
        DB.records[id] = CopyDeep(old)
        res.restored = res.restored + 1
    end
    for id, gone in pairs(since) do
        local r = DB.records[id]
        r.packGone = type(r.packGone) == "table" and r.packGone or {}
        for uid, box in pairs(gone) do
            if r.packGone[uid] == nil then r.packGone[uid] = box end
        end
    end
    for _ = 1, 3 do
        for id in pairs(recs) do
            local r = DB.records[id]
            if r and r.type ~= "layout" then
                local p = r.groupId or r.layoutId
                if p == nil or not DB.records[p] then
                    DB.records[id] = nil
                    res.restored = res.restored - 1
                end
            end
        end
    end
    -- A Bar Group that came back lists the bars it had, less any the update
    -- never touched and the player has since put in another, then the bars they
    -- put in it since. Any other Bar Group gives up the bars that went back.
    local home = {}
    for id in pairs(recs) do
        local r = DB.records[id]
        if r and r.type == "group" and Store.IsBarGroup(r) then
            for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do home[mid] = id end
        end
    end
    for id, r in pairs(DB.records) do
        if r.type == "group" and Store.IsBarGroup(r) then
            local out = {}
            if recs[id] ~= nil then
                for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do
                    local k = nowIn[mid]
                    local moved = recs[mid] == nil and k ~= nil and k ~= id and recs[k] == nil and DB.records[k] ~= nil
                    if not moved then out[#out + 1] = mid end
                end
            end
            for _, mid in ipairs(listed[id] or {}) do
                local back = recs[mid] ~= nil and (home[mid] ~= nil or stays[id] or recs[id] ~= nil)
                if not back and home[mid] ~= id then out[#out + 1] = mid end
            end
            r.members = out
        end
    end
    -- a container touched here lists exactly the records that point at it:
    -- its own order first, then the rest by id
    local kids = {}
    for id, r in pairs(DB.records) do
        local p = (r.type ~= "layout") and (r.groupId or r.layoutId) or nil
        if p ~= nil then
            kids[p] = kids[p] or {}
            kids[p][#kids[p] + 1] = id
        end
    end
    local fix = {}
    for id, r in pairs(DB.records) do
        if r.type == "layout" or (r.type == "group" and not Store.IsBarGroup(r)) then
            if recs[id] ~= nil or stays[id] then
                fix[id] = true
            else
                for _, mid in ipairs(type(r.members) == "table" and r.members or {}) do
                    if recs[mid] ~= nil or addedSet[mid] then
                        fix[id] = true
                        break
                    end
                end
            end
        end
    end
    for id in pairs(recs) do
        local r = DB.records[id]
        local p = r and r.type ~= "layout" and (r.groupId or r.layoutId)
        if p and DB.records[p] then fix[p] = true end
    end
    for cid in pairs(fix) do
        local c = DB.records[cid]
        local want, list, rest = {}, {}, {}
        for _, kid in ipairs(kids[cid] or {}) do want[kid] = true end
        for _, mid in ipairs(type(c.members) == "table" and c.members or {}) do
            if want[mid] then
                list[#list + 1] = mid
                want[mid] = nil
            end
        end
        for kid in pairs(want) do rest[#rest + 1] = kid end
        table.sort(rest, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
        for _, kid in ipairs(rest) do list[#list + 1] = kid end
        c.members = list
    end
    Store.Normalize()
    Store.Dirty("tree")
    return res
end

-- Media a string names that this client lacks: shared-media names no loaded
-- addon provides (sounds, fonts, bar textures and borders) and pictures in the
-- folder of an addon that is not installed. Each draws or plays the default
-- here until the player adds it.
function Store.MediaKnown(kind, v)
    if type(v) ~= "string" or v == "" then return true end
    if kind == "sound" then
        if v:find("^kit:%d+$") then return true end
        local S = NS.Sounds
        return not S or S.PathFor(v) ~= nil
    end
    if kind == "picture" then
        if tonumber(v) then return true end
        local _, e = v:lower():find("^interface[\\/]addons[\\/]")
        local folder = e and v:sub(e + 1):match("^([^\\/]+)")
        if not folder or folder:lower() == tostring(ADDON):lower() then return true end
        local C = C_AddOns
        if C and C.DoesAddOnExist then return C.DoesAddOnExist(folder) == true end
        return true
    end
    local B = NS.Bars
    if not B then return true end
    local own = (kind == "font" and B.BUILTIN_FONTS) or (kind == "border" and B.BUILTIN_BORDERS)
        or (kind == "statusbar" and B.BUILTIN_TEXTURES) or nil
    if own and own[v] then return true end
    local lsm = B.GetLSM and B.GetLSM()
    return lsm ~= nil and lsm:Fetch(kind, v, true) ~= nil
end

-- A sorted list of names (a picture by its file name), empty when none.
function Store.MissingMedia(payload)
    local out, seen = {}, {}
    local function Check(kind, v)
        if Store.MediaKnown(kind, v) then return end
        local n = (kind == "picture") and (v:match("([^\\/]+)$") or v) or v
        if not seen[n] then
            seen[n] = true
            out[#out + 1] = n
        end
    end
    local function Values(family, secs)
        local fam = Schema[family]
        if type(fam) ~= "table" or type(secs) ~= "table" then return end
        for s, vals in pairs(secs) do
            local sec = fam[s]
            if type(sec) == "table" and type(sec.fields) == "table" and type(vals) == "table" then
                for f, v in pairs(vals) do
                    local def = sec.fields[f]
                    if def and type(v) == "string" then
                        local kind = (def.t == "sound" and "sound") or (def.font and "font") or def.media
                            or (def.picture and "picture") or nil
                        if kind then Check(kind, v) end
                    end
                end
            end
        end
    end
    local list = type(payload) == "table" and payload.records
    for _, r in ipairs(type(list) == "table" and list or {}) do
        if type(r) == "table" and SHARE_TYPES[r.type] then
            local family = Store.FamilyOf(r)
            Values(family, r.o)
            if r.type == "layout" and type(r.inh) == "table" then
                for fk, secs in pairs(r.inh) do Values(fk, secs) end
            end
            if type(r.looks) == "table" then
                for _, by in ipairs({ "power", "spec", "talent" }) do
                    for _, look in pairs(type(r.looks[by]) == "table" and r.looks[by] or {}) do Values(family, look) end
                end
            end
            if type(r.fullLooks) == "table" then
                for _, look in pairs(r.fullLooks) do Values("icon", look) end
            end
            local d = type(r.driver) == "table" and r.driver or {}
            for _, rules in ipairs({ d.rules or false, r.triggers or false }) do
                for _, x in ipairs(type(rules) == "table" and rules or {}) do
                    if type(x) == "table" and type(x.sound) == "string" then Check("sound", x.sound) end
                end
            end
        end
    end
    table.sort(out)
    return out
end

-- Normalize's pass over the pack extras: pack info and undos only for layouts
-- that exist, deleted-item entries only on layouts and never for an item that
-- is back.
function Store.CleanPackExtras()
    if type(DB.packInfo) == "table" then
        for id, t in pairs(DB.packInfo) do
            local lay = DB.records[id]
            DB.packInfo[id] = (lay and lay.type == "layout") and Store.CleanPackInfo(t) or nil
        end
    end
    if type(DB.packInfo) ~= "table" or next(DB.packInfo) == nil then DB.packInfo = nil end
    if type(DB.undo) == "table" then
        for id, u in pairs(DB.undo) do
            local lay = DB.records[id]
            if not (lay and lay.type == "layout" and type(u) == "table" and type(u.recs) == "table"
                and type(u.added) == "table" and type(u.removed) == "table") then
                DB.undo[id] = nil
            end
        end
    end
    if type(DB.undo) ~= "table" or next(DB.undo) == nil then DB.undo = nil end
    local live = {}
    for _, r in pairs(DB.records) do
        if ValidUid(r.uid) then live[r.uid] = true end
    end
    for _, r in pairs(DB.records) do
        if r.packGone ~= nil then
            if r.type ~= "layout" or type(r.packGone) ~= "table" then
                r.packGone = nil
            else
                for u, box in pairs(r.packGone) do
                    if not ValidUid(u) or live[u] or not (box == true or ValidUid(box)) then r.packGone[u] = nil end
                end
                if next(r.packGone) == nil then r.packGone = nil end
            end
        end
    end
end
