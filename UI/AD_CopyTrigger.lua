-- AD_CopyTrigger: a trigger's Copy to... window on the Effects tab: hands that one trigger to the icons or bars ticked.
-- Owns the window, the copy and its Undo; UI\AD_EffectsTab.lua and UI\AD_BarEffects.lua put Copy to... and the Undo line in the trigger's head.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local Tr = NS.AT.Tr

local CY = {}
Options.CopyTrigger = CY

CY.W, CY.H, CY.PAD = 520, 620, 10
CY.LINE_H, CY.LINE_GAP, CY.LABEL_W = 22, 6, 56
CY.LAY_H, CY.GROUP_H, CY.ICON_H, CY.CANT_H = 20, 24, 20, 18
CY.FOOT_H = 40
CY.DIM = 0.45
-- a quick pick's whole phrase per kind, so a translation never glues a word in
CY.KIND_IN = { spell = "All CD icons in %s", item = "All item icons in %s", trinket = "All trinket icons in %s",
    aura = "All aura icons in %s", timer = "All custom icons in %s", totem = "All totem icons in %s",
    enchant = "All enchant icons in %s", stance = "All stance icons in %s", ammo = "All ammo icons in %s",
    special = "All Arc Proc icons in %s" }
-- an effect in the Copy button's words
CY.FX_NOUN = { look = "look", glow = "glow", sound = "sound", art = "icon", swipe = "swipe", border = "border" }

local function EF() return Options.EffectsTab end
local function ET() return Options.EditorTabs end
local function Store() return NS.Store end

local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end

-- The copy

-- Triggers on another spell, an aura or a While (Core\AD_ExtTriggers.lua): a
-- numbered slot of the item's own "xt<k>..." fields. Its copy is the whole
-- trigger, into a free slot of each target, on top of its list: the target's
-- other triggers never move.
local function XT() return NS.ExtTriggers end
function CY.ExtSlot(c) return c and c.st and tonumber(c.st.ext) or nil end

-- each effect's fields by the part after "xt<k>", per family; the rest of a
-- slot (its kind, spell, state, unit, conditions) is the trigger itself
CY.EXT_FX = {
    icon = { order = { "look", "glow", "sound" },
        on = { look = { "AlphaOn", "Desaturate", "TintEnabled" }, glow = { "Glow" }, sound = { "SoundEnabled" } } },
    bar = { order = { "alpha", "fill", "glow" },
        on = { alpha = { "AlphaOn" }, fill = { "FillOn" }, glow = { "Glow" } } },
}
local LOOK_PARTS = { AlphaOn = true, Alpha = true, Desaturate = true, TintEnabled = true, TintColor = true,
    KeepText = true, KeepSwipe = true, KeepLabels = true }
function CY.ExtFxOfPart(fam, sec, part)
    if fam == "bar" then
        if part == "AlphaOn" or part == "Alpha" then return "alpha" end
        if part == "FillOn" or part == "FillColor" then return "fill" end
        if part:sub(1, 4) == "Glow" then return "glow" end
        return nil
    end
    if sec == "alerts" then return "sound" end
    if LOOK_PARTS[part] then return "look" end
    if part:sub(1, 4) == "Glow" then return "glow" end
    return nil
end

local function Fam(r) return (r and r.type == "bar") and "bar" or "icon" end

-- every field of slot k the family's schema has: { sec, part }
function CY.SlotParts(fam, k)
    local S = NS.Schema
    local sch = (fam == "bar") and S.bar or S.icon
    local pre, out = "xt" .. k, {}
    for _, sec in ipairs({ "states", "alerts" }) do
        local names = {}
        for name in pairs(sch[sec] and sch[sec].fields or {}) do
            if name:sub(1, #pre) == pre and name:sub(#pre + 1, #pre + 1):match("%u") then names[#names + 1] = name end
        end
        table.sort(names)
        for _, name in ipairs(names) do out[#out + 1] = { sec, name:sub(#pre + 1) } end
    end
    return out
end

local function Own(r, sec, f)
    local o = r and r.o and r.o[sec]
    return o and o[f]
end

-- the slot's effects that are on, in the family's order
function CY.ExtFx(r, k)
    local def = CY.EXT_FX[Fam(r)]
    local out = {}
    for _, fx in ipairs(def.order) do
        local sec = (fx == "sound") and "alerts" or "states"
        for _, part in ipairs(def.on[fx]) do
            if Own(r, sec, "xt" .. k .. part) == true then
                out[#out + 1] = fx
                break
            end
        end
    end
    return out
end

-- the slot names what it waits on: a spell or an aura, or a condition
function CY.ExtSourceSet(r, k)
    local X = XT()
    local kind = X and X.Kind(r, k)
    if not kind then return false end
    if kind == "while" then
        local _, list = X.Conds(r, k)
        return list ~= nil and #list > 0
    end
    return (tonumber(Store().Resolve(r, "states", "xt" .. k .. "Spell")) or 0) > 0
end

-- a free slot on the target, or nil when all are in use
function CY.FreeSlot(t)
    local X = XT()
    for k = 1, X.SLOTS do
        if not X.Kind(t, k) then return k end
    end
    return nil
end

-- can the target hold this trigger: its family and kind ("kind"), a free slot ("full")
function CY.ExtWhy(src, c, t)
    local X, k = XT(), CY.ExtSlot(c)
    if not (X and k and t) or t == src or t.type ~= src.type then return "kind" end
    if t._adMulti or t._adDefaults or t._adLayoutTier then return "kind" end
    local kind = X.Kind(src, k)
    local ok = (kind == "aura") and X.TakesAura(t) or (kind ~= "aura" and X.Takes(t))
    if not ok then return "kind" end
    if not CY.FreeSlot(t) then return "full" end
    return nil
end

-- the trigger into a free slot of t: its own fields, those of the effects
-- picked, on top of t's list; what Undo needs
function CY.CopyExt(src, k, t, fxOn)
    local S, X = Store(), XT()
    local j = CY.FreeSlot(t)
    if not j then return nil end
    local fam = Fam(src)
    local entry = { id = t.id, ext = j, order = Copy(Own(t, "states", "xtOrder")), hadC = t.c ~= nil }
    X.ClearFields(t, j)
    for _, p in ipairs(CY.SlotParts(fam, k)) do
        local fx = CY.ExtFxOfPart(fam, p[1], p[2])
        local v = Own(src, p[1], "xt" .. k .. p[2])
        if v ~= nil and (not fx or fxOn[fx]) then S.SetOverride(t, p[1], "xt" .. j .. p[2], Copy(v)) end
    end
    -- a While trigger fades through the conditions' pass, which reads rec.c
    if X.Kind(t, j) == "while" then t.c = t.c or {} end
    local list = { j }
    for _, x in ipairs(X.Order(t)) do
        if x ~= j then list[#list + 1] = x end
    end
    S.SetOverride(t, "states", "xtOrder", table.concat(list, ","))
    return entry
end

-- Copy to... is on one icon's plain trigger that does something: not an own
-- look, a count state, the fade rules or a combined trigger. A trigger on
-- another spell, an aura or a While has it on icons and bars once it names
-- what it waits on.
function CY.CardOK(r, c)
    if not (r and c and c.st) then return false end
    if r._adMulti or r._adDefaults or r._adLayoutTier then return false end
    local k = CY.ExtSlot(c)
    if k then
        local X = XT()
        return (r.type == "icon" or r.type == "bar") and X ~= nil and X.Takes(r) and CY.ExtSourceSet(r, k)
    end
    if r.type ~= "icon" then return false end
    if c.i or c.isCount or c.isWhile or c.st.combo then return false end
    return #CY.FxOf(r, c) > 0
end

-- the effects the card has, in tab order
function CY.FxOf(r, c)
    local k = CY.ExtSlot(c)
    if k then return CY.ExtFx(r, k) end
    local E, out = EF(), {}
    if not (E and E.Allowed) then return out end
    for _, fx in ipairs(E.Allowed(r, c)) do
        if fx ~= "when" and E.Has(r, c, fx) then out[#out + 1] = fx end
    end
    return out
end

-- the same trigger on another icon: its state by key, as a card
function CY.CardOn(t, key)
    local E = EF()
    for _, st in ipairs((E and E.States(t)) or {}) do
        if st.key == key then return { key = st.key, st = st, kind = st.overlay and "aura" or "state" } end
    end
    return nil
end

local function KeysOf(r, st, fx)
    for _, f in ipairs(EF().FxFor(r, st)) do
        if f.kind == fx then return f.keys end
    end
    return {}
end

-- an aura glow slot's key: "auraActive.activeGlow" plus "", "2", "3" or "4"
local function SlotSfx(key) return type(key) == "string" and key:match("^auraActive%.activeGlow(%d*)$") or nil end
local function SlotLit(r, sfx) return Store().Resolve(r, "auraActive", "activeGlow" .. sfx) == true end
-- a slot nothing holds: off, no combined trigger in it, and drawn for this icon
local function SlotFree(r, sfx)
    if SlotLit(r, sfx) then return false end
    for _, f in ipairs({ "activeGlowState", "activeGlowAnd" }) do
        local v = Store().Resolve(r, "auraActive", f .. sfx)
        if type(v) == "string" and v ~= "" then return false end
    end
    return ET().KeyDef(r, "auraActive.activeGlow" .. sfx) ~= nil
end
CY.SlotFree = SlotFree

-- a state's look fields: its rule, else its cells, its clock and its look rows
function CY.LookFields(r, st)
    local E, out = EF(), {}
    local function Add(sec, f) if sec and f then out[#out + 1] = { sec, f } end end
    local rule = E.RULES[st.key]
    if rule then
        for _, f in ipairs(rule.fields) do Add(rule.section, f) end
        return out
    end
    if st.alpha then Add(st.alpha[1], st.alpha[2]); Add(st.alpha[1], st.alpha.on) end
    if st.grey then Add(st.grey[1], st.grey[2]) end
    if st.tint then Add(st.tint[1], st.tint[2]); Add(st.tint[1], st.tint.on) end
    if st.timed then
        for _, f in ipairs(st.timed.fields or {}) do Add(st.timed[1], f) end
    end
    local keep = E.KeepDef and E.KeepDef(r, st)
    if keep then
        for _, f in ipairs(keep.fields) do Add(keep.section, f) end
    end
    local shows = ET().blockShows
    for _, def in ipairs(E.lookRows[st.key] or {}) do
        if shows and shows(r, def) then
            for _, f in ipairs(def.fields) do Add(def.section, f) end
        end
    end
    return out
end

local function FieldOn(t, sec, f)
    local S = NS.Schema
    local sd = S.icon[sec]
    local fd = sd and sd.fields[f]
    return fd ~= nil and S.Applies(fd, sd, Store().KindOf(t)) == true
end

-- What one effect copies onto one icon: { sec, from, to } each, or { sec, to,
-- off = true } for a glow of the target's on this trigger the source has no
-- twin for. Glow slots of an aura go to the target's own slots for this
-- trigger first, then to free ones; a glow's aura pick (For) stays the icon's.
function CY.Pairs(src, c, t, fx)
    local out = {}
    local tc = CY.CardOn(t, c.st.key)
    if not tc or t == src then return out end
    if fx == "look" then
        local ok = false
        for _, a in ipairs(EF().Allowed(t, tc)) do if a == "look" then ok = true end end
        if not ok then return out end
        for _, p in ipairs(CY.LookFields(src, c.st)) do
            if FieldOn(t, p[1], p[2]) then out[#out + 1] = { p[1], p[2], p[2] } end
        end
        return out
    end
    local sk, tk = KeysOf(src, c.st, fx), KeysOf(t, tc.st, fx)
    local KeyDef = ET().KeyDef
    if SlotSfx(sk[1]) or SlotSfx(tk[1]) then
        local from, mine, to, used = {}, {}, {}, {}
        for _, k in ipairs(sk) do
            local s = SlotSfx(k)
            if s and SlotLit(src, s) then from[#from + 1] = s end
        end
        for _, k in ipairs(tk) do
            local s = SlotSfx(k)
            if s and SlotLit(t, s) then mine[#mine + 1] = s; to[#to + 1] = s; used[s] = true end
        end
        for k = 1, NS.Schema.AURA_GLOW_SLOTS do
            local s = (k > 1) and tostring(k) or ""
            if not used[s] and SlotFree(t, s) then to[#to + 1] = s; used[s] = true end
        end
        for i, s in ipairs(from) do
            local d = to[i]
            local def = d and KeyDef(src, "auraActive.activeGlow" .. s)
            if not def then break end
            for _, f in ipairs(def.fields) do
                local base = (s == "") and f or (f:sub(-#s) == s and f:sub(1, #f - #s) or nil)
                if base and base ~= "activeGlowFor" and FieldOn(t, def.section, base .. d) then
                    out[#out + 1] = { def.section, f, base .. d }
                end
            end
        end
        for i = #from + 1, #mine do
            out[#out + 1] = { "auraActive", nil, "activeGlow" .. mine[i], off = true }
        end
        return out
    end
    local has = {}
    for _, k in ipairs(tk) do has[k] = true end
    for _, k in ipairs(sk) do
        local def, tdef = KeyDef(src, k), has[k] and KeyDef(t, k)
        if def and tdef then
            local tf = {}
            for _, f in ipairs(tdef.fields) do tf[f] = true end
            for _, f in ipairs(def.fields) do
                if tf[f] and FieldOn(t, def.section, f) then out[#out + 1] = { def.section, f, f } end
            end
        end
    end
    return out
end

-- the icon can take at least one of the effects
function CY.Takes(src, c, t, fxs)
    if CY.ExtSlot(c) then return CY.ExtWhy(src, c, t) == nil end
    if not (t and t.type == "icon" and t ~= src) then return false end
    if not CY.CardOn(t, c.st.key) then return false end
    for _, fx in ipairs(fxs) do
        if #CY.Pairs(src, c, t, fx) > 0 then return true end
    end
    return false
end

-- The effects onto the icons: each replaces the same effect there and nothing
-- else. Returns how many icons changed and what Undo puts back: every
-- field's own value before, exactly as it was saved.
function CY.Copy(src, c, ids, fxs)
    local S = Store()
    local snap, n = {}, 0
    local k = CY.ExtSlot(c)
    if k then
        local on = {}
        for _, fx in ipairs(fxs or {}) do on[fx] = true end
        for _, id in ipairs(ids or {}) do
            local t = S.Get(id)
            local e = t and CY.Takes(src, c, t, fxs) and CY.CopyExt(src, k, t, on)
            if e then
                n = n + 1
                snap[#snap + 1] = e
            end
        end
        if n > 0 then S.Dirty("style") end
        return n, snap
    end
    for _, id in ipairs(ids or {}) do
        local t = S.Get(id)
        if t and CY.Takes(src, c, t, fxs) then
            local saved, seen = {}, {}
            for _, fx in ipairs(fxs) do
                for _, p in ipairs(CY.Pairs(src, c, t, fx)) do
                    local sec, to = p[1], p[3]
                    local k = sec .. "." .. to
                    if not seen[k] then
                        seen[k] = true
                        local o = t.o and t.o[sec]
                        saved[#saved + 1] = { sec, to, Copy(o and o[to]) }
                    end
                    if p.off then S.SetOverride(t, sec, to, false)
                    else S.SetOverride(t, sec, to, Copy(S.Resolve(src, sec, p[2]))) end
                end
            end
            if #saved > 0 then
                n = n + 1
                snap[#snap + 1] = { id = id, fields = saved }
            end
        end
    end
    if n > 0 then S.Dirty("style") end
    return n, snap
end

function CY.Undo(snap)
    local S = Store()
    for _, e in ipairs(snap or {}) do
        local t = S.Get(e.id)
        if t and e.ext then
            -- a copied trigger: its slot freed, the list and rec.c as they were
            XT().Remove(t, e.ext)
            S.SetOverride(t, "states", "xtOrder", Copy(e.order))
            if not e.hadC and type(t.c) == "table" and next(t.c) == nil then t.c = nil end
        elseif t then
            for _, f in ipairs(e.fields) do S.SetOverride(t, f[1], f[2], Copy(f[3])) end
        end
    end
    S.Dirty("style")
end

-- The last copy, for the trigger head's line and its Undo: { id, key, n, snap }
-- (undone = true once it was put back).
CY.last = nil
function CY.LastFor(r, c)
    local l = CY.last
    if l and r and c and l.id == r.id and l.key == c.key then return l end
    return nil
end
function CY.UndoLast()
    local l = CY.last
    if not (l and l.snap) then return false end
    CY.Undo(l.snap)
    CY.last = { id = l.id, key = l.key, undone = true, bar = l.bar }
    return true
end
function CY.DoneWords(l)
    if l.undone then return Tr("Undone") end
    if l.bar then return l.n == 1 and Tr("Copied to 1 bar") or Tr("Copied to %d bars"):format(l.n) end
    return l.n == 1 and Tr("Copied to 1 icon") or Tr("Copied to %d icons"):format(l.n)
end

-- The list

-- every icon (or bar) of a layout by fold: its groups, then the free ones
function CY.Folds(lay, fam)
    local S = Store()
    local out = {}
    local groups, free, bars = S.ChildrenOf(lay)
    local bar = fam == "bar"
    for _, g in ipairs(groups) do
        local list = bar and S.BarsOf(g) or S.IconsOf(g)
        if #list > 0 then out[#out + 1] = { id = g.id, name = g.name or "?", icons = list } end
    end
    local loose = bar and bars or free
    if #loose > 0 then
        out[#out + 1] = { id = "f" .. tostring(lay.id), name = bar and Tr("Free bars") or Tr("Free icons"), icons = loose, free = true }
    end
    return out
end

-- the fold an icon or a bar sits in
function CY.FoldOf(rec)
    if rec.type == "bar" then
        local g = Store().BarGroupOf and Store().BarGroupOf(rec.id)
        if g then return g.id end
    elseif rec.groupId then
        return rec.groupId
    end
    local lay = Store().LayoutOf(rec)
    return "f" .. tostring(lay and lay.id)
end

local function Has(set, k) return set[k] == true end

-- The window's rows from its state: { kind = "lay" | "group" | "icon" | "cant" }.
-- One layout at a time (or all, a header over each); a fold is one line until
-- opened; icons that can't take the trigger are one dim line, Show all lists
-- them greyed; a search opens every fold it finds a name in.
function CY.Rows(s)
    local S = Store()
    local rows = {}
    local word = CY.TrigWord(s.src, s.c)
    local fxs = CY.Picked(s)
    local fam = Fam(s.src)
    local q = (s.q or ""):lower()
    local lays = {}
    if s.lay == "all" then lays = S.Layouts() else lays = { S.Get(s.lay) } end
    for _, lay in ipairs(lays) do
        if lay then
            if s.lay == "all" then rows[#rows + 1] = { kind = "lay", name = lay.name or "?" } end
            for _, f in ipairs(CY.Folds(lay, fam)) do
                local icons = {}
                for _, ic in ipairs(f.icons) do
                    if q == "" or tostring(ic.name or ""):lower():find(q, 1, true) then icons[#icons + 1] = ic end
                end
                if #icons > 0 then
                    local ok, cant, ticked, full = {}, 0, 0, {}
                    for _, ic in ipairs(icons) do
                        if CY.Takes(s.src, s.c, ic, fxs) then
                            ok[#ok + 1] = ic
                            if Has(s.ticks, ic.id) then ticked = ticked + 1 end
                        elseif ic ~= s.src and CY.ExtSlot(s.c) and CY.ExtWhy(s.src, s.c, ic) == "full" then
                            full[ic] = true
                        elseif ic ~= s.src then
                            cant = cant + 1
                        end
                    end
                    local open = q ~= "" or Has(s.open, f.id)
                    rows[#rows + 1] = { kind = "group", id = f.id, name = f.name, ok = ok, ticked = ticked, open = open,
                        none = #ok == 0, fullOnly = #ok == 0 and cant == 0 and next(full) ~= nil, word = word }
                    if open then
                        for _, ic in ipairs(icons) do
                            local takes = false
                            for _, x in ipairs(ok) do if x == ic then takes = true end end
                            if ic == s.src then
                                rows[#rows + 1] = { kind = "icon", rec = ic, ok = false, note = (fam == "bar") and Tr("this bar") or Tr("this icon") }
                            elseif full[ic] then
                                -- named, never hidden: every trigger slot of it is in use
                                rows[#rows + 1] = { kind = "icon", rec = ic, ok = false, full = true,
                                    note = Tr("all %d triggers in use"):format(XT().SLOTS) }
                            elseif takes then
                                rows[#rows + 1] = { kind = "icon", rec = ic, ok = true, note = "" }
                            elseif s.showAll then
                                rows[#rows + 1] = { kind = "icon", rec = ic, ok = false, note = Tr("no %s trigger"):format(word) }
                            end
                        end
                        if not s.showAll and cant > 0 then
                            rows[#rows + 1] = { kind = "cant", text = Tr("+%d can't take %s"):format(cant, word) }
                        end
                    end
                end
            end
        end
    end
    return rows
end

-- the trigger's name: a slot's own words (Core\AD_ExtTriggers.lua), else its state's
function CY.TrigWord(r, c)
    local k = CY.ExtSlot(c)
    if k then return XT().Label(r, k) end
    return Tr(ET().StateWord(r, c.st))
end

-- the effects picked in the Copies row, in tab order
function CY.Picked(s)
    local out = {}
    for _, fx in ipairs(s.fxs) do
        if s.fxOn[fx] then out[#out + 1] = fx end
    end
    return out
end

-- the ticked icons that still take what is picked, and how many folds hold them
function CY.TickedIds(s)
    local S = Store()
    local ids, folds, nf = {}, {}, 0
    local fxs = CY.Picked(s)
    for id in pairs(s.ticks) do
        local t = S.Get(id)
        if t and CY.Takes(s.src, s.c, t, fxs) then
            ids[#ids + 1] = id
            local f = CY.FoldOf(t)
            if not folds[f] then folds[f] = true; nf = nf + 1 end
        end
    end
    table.sort(ids)
    return ids, nf
end

-- the Copy button's words: what it copies, to how many icons in how many folds
function CY.ButtonWords(s)
    local ids, nf = CY.TickedIds(s)
    local fxs = CY.Picked(s)
    if CY.ExtSlot(s.c) then
        -- the whole trigger: its name, to how many icons or bars
        local w, n = CY.TrigWord(s.src, s.c), #ids
        if s.src.type == "bar" then
            if n == 0 then return Tr("Copy %s to 0 bars"):format(w) end
            if n == 1 then return Tr("Copy %s to 1 bar"):format(w) end
            if nf == 1 then return Tr("Copy %s to %d bars in 1 group"):format(w, n) end
            return Tr("Copy %s to %d bars in %d groups"):format(w, n, nf)
        end
        if n == 0 then return Tr("Copy %s to 0 icons"):format(w) end
        if n == 1 then return Tr("Copy %s to 1 icon"):format(w) end
        if nf == 1 then return Tr("Copy %s to %d icons in 1 group"):format(w, n) end
        return Tr("Copy %s to %d icons in %d groups"):format(w, n, nf)
    end
    local trig = Tr(ET().StateWord(s.src, s.c.st))
    local noun = Tr((#fxs == 1 and CY.FX_NOUN[fxs[1]]) or "effects")
    local n = #ids
    if n == 0 then return Tr("Copy %s's %s to 0 icons"):format(trig, noun) end
    if n == 1 then return Tr("Copy %s's %s to 1 icon"):format(trig, noun) end
    if nf == 1 then return Tr("Copy %s's %s to %d icons in 1 group"):format(trig, noun, n) end
    return Tr("Copy %s's %s to %d icons in %d groups"):format(trig, noun, n, nf)
end

-- a Copies box's words: the effect, a glow with its style
CY.EXT_WORD = { look = "Look", glow = "Glow", sound = "Sound", alpha = "Opacity", fill = "Fill color" }
function CY.FxWords(r, c, fx)
    if CY.ExtSlot(c) then return Tr(CY.EXT_WORD[fx] or fx) end
    local word = Tr(EF().FX_WORD[fx] or fx)
    if fx ~= "glow" then return word end
    local KeyDef = ET().KeyDef
    for _, k in ipairs(KeysOf(r, c.st, fx)) do
        local def = KeyDef(r, k)
        if def and ET().FxLit(r, k) then
            local sw = def.fields[1]
            local tf = sw and NS.Schema.icon[def.section].fields[sw .. "Type"]
            local sfx = SlotSfx(k)
            if sfx and sfx ~= "" then tf = NS.Schema.icon[def.section].fields["activeGlowType" .. sfx] end
            local v = tf and Store().Resolve(r, def.section, sfx and ("activeGlowType" .. sfx) or (sw .. "Type"))
            local label = tf and tf.labels and v ~= nil and tf.labels[v]
            if label then return word .. " (" .. Tr(label) .. ")" end
            return word
        end
    end
    return word
end

-- The quick picks: this icon's fold, every icon of its kind in its layout, none.
function CY.Quick(s)
    local S = Store()
    local fxs = CY.Picked(s)
    local lay = S.LayoutOf(s.src)
    local mine, kind = {}, {}
    local home = CY.FoldOf(s.src)
    local bar = s.src.type == "bar"
    for _, f in ipairs(lay and CY.Folds(lay, Fam(s.src)) or {}) do
        for _, ic in ipairs(f.icons) do
            if CY.Takes(s.src, s.c, ic, fxs) then
                if f.id == home then mine[#mine + 1] = ic.id end
                if bar or ic.kind == s.src.kind then kind[#kind + 1] = ic.id end
            end
        end
    end
    local phrase = bar and "All bars in %s" or CY.KIND_IN[s.src.kind] or "All icons like it in %s"
    return {
        { text = Tr("This group"), ids = mine },
        { text = Tr(phrase):format(lay and lay.name or "?"), ids = kind },
        { text = Tr("None"), ids = {} },
    }
end

-- The window

CY.s = nil
function CY.IsOpen() return CY.win ~= nil and CY.win:IsShown() == true end

local function TextW(fs)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth()
    return type(w) == "number" and w or 0
end

local function Font(parent, size, col)
    local AT = NS.AT
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size, "")
    fs:SetJustifyH("LEFT")
    if col then fs:SetTextColor(col[1], col[2], col[3]) end
    return fs
end

-- a tick box that can also show "some" (a dash)
local function Box(parent)
    local AT, COL = NS.AT, NS.AT.COL
    local b = AT.MakeCheckbox(parent)
    b.dash = b:CreateTexture(nil, "OVERLAY")
    b.dash:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    b.dash:SetSize(8, 2)
    b.dash:SetPoint("CENTER", 0, 0)
    b.dash:Hide()
    function b:SetState(on, part)
        self:SetOn(on and not part)
        self.dash:SetShown(part and true or false)
    end
    return b
end

function CY.MakeRow(parent)
    local AT, COL = NS.AT, NS.AT.COL
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("LeftButtonUp")
    r.hover = r:CreateTexture(nil, "BACKGROUND")
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(COL.sel[1], COL.sel[2], COL.sel[3], 1)
    r.hover:Hide()
    r.chev = AT.MakeChevron(r)
    r.box = Box(r)
    r.name = Font(r, 12, COL.ink)
    r.name:SetWordWrap(false)
    r.pill = CreateFrame("Frame", nil, r, "BackdropTemplate")
    r.pill:SetHeight(13)
    AT.Skin(r.pill, COL.box, COL.line)
    r.pill.fs = r.pill:CreateFontString(nil, "OVERLAY")
    r.pill.fs:SetFont(AT.FONT, 9, "")
    r.pill.fs:SetPoint("CENTER", 0, 0)
    r.note = Font(r, 10, COL.faint)
    r.note:SetWordWrap(false)
    r.count = Font(r, 10, COL.faint)
    r.count:SetJustifyH("RIGHT")
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    r.line:SetPoint("BOTTOMLEFT", 0, 0)
    r.line:SetPoint("BOTTOMRIGHT", 0, 0)
    r:SetScript("OnClick", function() CY.RowClick(r, false) end)
    r.box:SetScript("OnClick", function() CY.RowClick(r, true) end)
    local function Hot(on)
        local d = r._adRow
        r.hover:SetShown(on and d ~= nil and (d.kind == "group" or (d.kind == "icon" and d.ok)))
    end
    r:SetScript("OnEnter", function() Hot(true) end)
    r:SetScript("OnLeave", function() Hot(false) end)
    return r
end

-- a row's look from its data
function CY.FillRow(r, d, w)
    local AT, COL = NS.AT, NS.AT.COL
    r._adRow = d
    r.chev:Hide(); r.box:Hide(); r.pill:Hide(); r.note:Hide(); r.count:Hide(); r.line:Hide()
    r.name:ClearAllPoints()
    r:SetAlpha(1)
    local h
    if d.kind == "lay" then
        h = CY.LAY_H
        r.name:SetFont(AT.FONT, 10, "")
        r.name:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        local word = d.name
        r.name:SetText(word:find("[\128-\255]") and word or word:upper())
        r.name:SetPoint("BOTTOMLEFT", 2, 3)
        r.line:SetHeight(AT.Hairline(r))
        r.line:Show()
    elseif d.kind == "cant" then
        h = CY.CANT_H
        r.name:SetFont(AT.FONT, 10, "")
        r.name:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        r.name:SetText(d.text)
        r.name:SetPoint("LEFT", 44, 0)
    elseif d.kind == "group" then
        h = CY.GROUP_H
        r.chev:Show()
        r.chev:ClearAllPoints()
        r.chev:SetPoint("LEFT", 2, 0)
        r.chev:SetDown(d.open)
        r.box:Show()
        r.box:ClearAllPoints()
        r.box:SetPoint("LEFT", 18, 0)
        r.box:SetState(not d.none and d.ticked == #d.ok, d.ticked > 0 and d.ticked < #d.ok)
        r.box:SetAlpha(d.none and CY.DIM or 1)
        r.name:SetFont(AT.FONT, 12, "")
        r.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        r.name:SetText(d.name)
        r.name:SetPoint("LEFT", 42, 0)
        r.count:Show()
        r.count:ClearAllPoints()
        r.count:SetPoint("RIGHT", -6, 0)
        r.count:SetText((d.fullOnly and Tr("no free trigger")) or (d.none and Tr("none can take %s"):format(d.word))
            or Tr("%d of %d"):format(d.ticked, #d.ok))
        local c = d.ticked > 0 and COL.arc or COL.faint
        r.count:SetTextColor(c[1], c[2], c[3])
        r.name:SetWidth(math.max(40, w - 42 - math.ceil(TextW(r.count)) - 14))
        r.line:SetHeight(AT.Hairline(r))
        r.line:Show()
        if d.none then r.name:SetAlpha(0.55) else r.name:SetAlpha(1) end
    else
        h = CY.ICON_H
        r.box:Show()
        r.box:ClearAllPoints()
        r.box:SetPoint("LEFT", 24, 0)
        r.box:SetState(d.ok and CY.s and CY.s.ticks[d.rec.id] == true, false)
        r.name:SetFont(AT.FONT, 12, "")
        r.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        r.name:SetText(d.rec.name or "?")
        r.name:SetPoint("LEFT", 48, 0)
        local text, c = Options.RecPillText(d.rec)
        r.pill.fs:SetText(Tr(text))
        r.pill:SetWidth(math.ceil(TextW(r.pill.fs)) + 10)
        AT.PaintPill(r.pill, r.pill.fs, c, 0.45)
        -- the kind tag right after the name, then the note
        local room = w - 48 - r.pill:GetWidth() - 8 - 8
        local note = d.note ~= "" and d.note or nil
        if note then
            r.note:SetText(note)
            room = room - math.ceil(TextW(r.note)) - 8
        end
        local nw = math.max(30, math.min(math.ceil(TextW(r.name)), room))
        r.name:SetWidth(nw)
        r.pill:ClearAllPoints()
        r.pill:SetPoint("LEFT", r.name, "LEFT", nw + 6, 0)
        r.pill:Show()
        if note then
            r.note:ClearAllPoints()
            r.note:SetPoint("LEFT", r.pill, "RIGHT", 6, 0)
            r.note:Show()
        end
        r:SetAlpha(d.ok and 1 or CY.DIM)
        r.name:SetAlpha(1)
    end
    r:SetHeight(h)
    return h
end

-- a click: a group's box ticks its icons (all, or none when all are); the
-- rest of a group's line opens or shuts it; an icon's line ticks it
function CY.RowClick(r, onBox)
    local s, d = CY.s, r._adRow
    if not (s and d) then return end
    NS.AT.CloseDropdown()
    if d.kind == "group" then
        if onBox then
            if d.none then return end
            local all = d.ticked == #d.ok
            for _, ic in ipairs(d.ok) do s.ticks[ic.id] = (not all) or nil end
        else
            s.open[d.id] = (not s.open[d.id]) or nil
        end
    elseif d.kind == "icon" then
        if not d.ok then return end
        s.ticks[d.rec.id] = (not s.ticks[d.rec.id]) or nil
    else
        return
    end
    CY.Refill()
end

-- Builds the window once; every open refills it.
function CY.Build()
    if CY.win then return CY.win end
    local AT, COL = NS.AT, NS.AT.COL
    local win = AT.CreateWindow(nil, {
        w = CY.W, h = CY.H, minW = CY.W, minH = CY.H, resizable = false,
        scaleH = Options.MAIN_H, title = Tr("Copy to"),
    })
    CY.win = win
    win:Hide()
    win:HookScript("OnHide", function() CY.Teardown() end)
    -- Esc shuts this window only, never the options window under it
    win:EnableKeyboard(true)
    win:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    local x0, top = CY.PAD, 1 + 30 + CY.PAD
    local function Label(text, y)
        local fs = Font(win, 11, COL.dim)
        fs:SetPoint("TOPLEFT", win, "TOPLEFT", x0, -(y + 4))
        fs:SetText(Tr(text))
        return fs
    end
    -- Copies: a box per effect the trigger has
    Label("Copies", top)
    CY.fxBoxes = {}
    -- Layout and the search
    local y2 = top + CY.LINE_H + CY.LINE_GAP
    Label("Layout", y2)
    local lay = AT.MakeDropdown(win, win, 190, function() return CY.LayItems() end,
        function() return CY.s and CY.s.lay end,
        function(v) if CY.s then CY.s.lay = v; CY.Refill() end end)
    lay:SetPoint("TOPLEFT", win, "TOPLEFT", x0 + CY.LABEL_W, -y2)
    CY.layDD = lay
    local search = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    search:SetPoint("TOPLEFT", lay, "TOPRIGHT", 8, 0)
    search:SetPoint("TOPRIGHT", win, "TOPRIGHT", -CY.PAD, -y2)
    search:SetHeight(20)
    AT.Skin(search, COL.box)
    search:SetFont(AT.FONT, 11, "")
    search:SetTextInsets(6, 6, 0, 0)
    search:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    search:SetAutoFocus(false)
    local hint = Font(search, 10, COL.faint)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(Tr("Search icons..."))
    search:SetScript("OnTextChanged", function(self)
        local q = self:GetText() or ""
        hint:SetShown(q == "")
        if CY.s and CY.s.q ~= q then
            CY.s.q = q
            CY.Refill()
        end
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    AT.ClearX(search)
    CY.search, CY.hint = search, hint
    -- the quick picks and Show all
    local y3 = y2 + CY.LINE_H + CY.LINE_GAP
    Label("Pick", y3)
    CY.quick = {}
    for i = 1, 3 do
        local b = AT.MakeSmallButton(win, "", 60)
        b:SetScript("OnClick", function()
            local q = CY.qList and CY.qList[i]
            if not (q and CY.s) then return end
            wipe(CY.s.ticks)
            for _, id in ipairs(q.ids) do CY.s.ticks[id] = true end
            CY.Refill()
        end)
        CY.quick[i] = b
    end
    CY.quick[1]:SetPoint("TOPLEFT", win, "TOPLEFT", x0 + CY.LABEL_W, -y3)
    for i = 2, 3 do CY.quick[i]:SetPoint("LEFT", CY.quick[i - 1], "RIGHT", 6, 0) end
    local all = CreateFrame("Button", nil, win)
    all:SetSize(80, CY.LINE_H)
    all:SetPoint("TOPRIGHT", win, "TOPRIGHT", -CY.PAD, -y3)
    all.box = AT.MakeCheckbox(all)
    all.box:SetPoint("LEFT", 0, 0)
    all.fs = Font(all, 11, COL.dim)
    all.fs:SetPoint("LEFT", all.box, "RIGHT", 6, 0)
    all.fs:SetText(Tr("Show all"))
    all:SetWidth(18 + 6 + math.ceil(TextW(all.fs)) + 2)
    local function FlipAll()
        if not CY.s then return end
        CY.s.showAll = not CY.s.showAll
        CY.Refill()
    end
    all:SetScript("OnClick", FlipAll)
    all.box:SetScript("OnClick", FlipAll)
    AT.Tooltip(all, "Show all", "Also lists the icons that can't take this trigger, greyed, with why.")
    CY.allBtn = all
    -- the list, one fixed height; it scrolls inside
    local listTop = y3 + CY.LINE_H + CY.LINE_GAP + 2
    local sep = win:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    sep:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -(listTop - 4))
    sep:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -(listTop - 4))
    sep:SetHeight(AT.Hairline(win))
    local host, content = AT.MakeScroll(win)
    host:SetPoint("TOPLEFT", win, "TOPLEFT", CY.PAD, -listTop)
    host:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(CY.PAD + 8), CY.FOOT_H + 6)
    CY.host, CY.content = host, content
    CY.pool = {}
    CY.empty = Font(content, 11, COL.faint)
    CY.empty:SetPoint("TOPLEFT", 4, -12)
    CY.empty:SetText(Tr("No icon here matches."))
    -- the foot: what stays, Cancel, Copy
    local foot = win:CreateTexture(nil, "ARTWORK")
    foot:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    foot:SetPoint("BOTTOMLEFT", 1, CY.FOOT_H)
    foot:SetPoint("BOTTOMRIGHT", -1, CY.FOOT_H)
    foot:SetHeight(AT.Hairline(win))
    local copy = AT.MakeSmallButton(win, "", 120)
    copy:SetPoint("BOTTOMRIGHT", -CY.PAD, (CY.FOOT_H - 22) / 2)
    copy.fs:SetTextColor(COL.lead[1], COL.lead[2], COL.lead[3])
    copy:SetScript("OnClick", function() CY.DoCopy() end)
    CY.copyBtn = copy
    local cancel = AT.MakeQuietButton(win, "Cancel", 64)
    cancel:SetPoint("RIGHT", copy, "LEFT", -7, 0)
    cancel:SetScript("OnClick", function() win:Hide() end)
    CY.cancelBtn = cancel
    local stay = Font(win, 11, COL.dim)
    stay:SetPoint("LEFT", win, "BOTTOMLEFT", CY.PAD, CY.FOOT_H / 2)
    stay:SetText(Tr("Their other triggers stay as they are."))
    CY.stay = stay
    return win
end

-- the Layout list: the icon's own first, the others, then all of them
function CY.LayItems()
    local S, s = Store(), CY.s
    local out = {}
    if not s then return out end
    local mine = S.LayoutOf(s.src)
    if mine then out[#out + 1] = { value = mine.id, raw = true, text = Tr("%s (this layout)"):format(mine.name or "?") } end
    for _, l in ipairs(S.Layouts()) do
        if l ~= mine then out[#out + 1] = { value = l.id, raw = true, text = l.name or "?" } end
    end
    out[#out + 1] = { value = "all", text = "All layouts" }
    return out
end

-- the Copies boxes, one per effect the trigger has
function CY.FillFx()
    local AT, COL, s = NS.AT, NS.AT.COL, CY.s
    for _, b in ipairs(CY.fxBoxes) do b:Hide() end
    local x = CY.PAD + CY.LABEL_W
    for i, fx in ipairs(s.fxs) do
        local b = CY.fxBoxes[i]
        if not b then
            b = CreateFrame("Button", nil, CY.win)
            b:SetHeight(CY.LINE_H)
            b.box = AT.MakeCheckbox(b)
            b.box:SetPoint("LEFT", 0, 0)
            b.fs = Font(b, 11, COL.ink)
            b.fs:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
            local function Flip()
                local f = b._adFx
                if not (CY.s and f) then return end
                CY.s.fxOn[f] = not CY.s.fxOn[f]
                CY.Refill()
            end
            b:SetScript("OnClick", Flip)
            b.box:SetScript("OnClick", Flip)
            CY.fxBoxes[i] = b
        end
        b._adFx = fx
        b.fs:SetText(CY.FxWords(s.src, s.c, fx))
        b:SetWidth(18 + 6 + math.ceil(TextW(b.fs)) + 2)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", CY.win, "TOPLEFT", x, -(1 + 30 + CY.PAD))
        b.box:SetOn(s.fxOn[fx])
        b:Show()
        x = x + b:GetWidth() + 14
    end
    -- a trigger with no effect yet copies itself alone
    if not CY.fxNone then
        CY.fxNone = Font(CY.win, 11, COL.dim)
        CY.fxNone:SetPoint("TOPLEFT", CY.win, "TOPLEFT", CY.PAD + CY.LABEL_W, -(1 + 30 + CY.PAD + 4))
        CY.fxNone:SetText(Tr("The trigger, no effects yet"))
    end
    CY.fxNone:SetShown(#s.fxs == 0)
end

-- Everything from the state: the boxes, the picks, the rows, the button.
function CY.Refill()
    local s = CY.s
    if not (s and CY.win) then return end
    CY.FillFx()
    CY.layDD.Refresh()
    CY.qList = CY.Quick(s)
    for i, b in ipairs(CY.quick) do
        local q = CY.qList[i]
        b:SetLabel(q.text)
    end
    CY.allBtn.box:SetOn(s.showAll)
    local rows = CY.Rows(s)
    local w = math.max(100, (CY.host:GetWidth() or (CY.W - 2 * CY.PAD - 8)))
    CY.content:SetWidth(w)
    local y = 0
    for i, d in ipairs(rows) do
        local r = CY.pool[i]
        if not r then
            r = CY.MakeRow(CY.content)
            CY.pool[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", CY.content, "TOPLEFT", 0, -y)
        r:SetPoint("TOPRIGHT", CY.content, "TOPRIGHT", 0, -y)
        y = y + CY.FillRow(r, d, w)
        r:Show()
    end
    for i = #rows + 1, #CY.pool do CY.pool[i]:Hide() end
    local any = false
    for _, d in ipairs(rows) do if d.kind ~= "lay" then any = true end end
    CY.empty:SetShown(not any)
    CY.content:SetHeight(math.max(y, 1))
    CY.host:UpdateScroll()
    local ids = CY.TickedIds(s)
    CY.copyBtn:SetLabel(CY.ButtonWords(s))
    CY.copyBtn:SetEnabled(#ids > 0)
    CY.copyBtn:SetAlpha(#ids > 0 and 1 or CY.DIM)
end

-- Opens over the options window for one icon's trigger: its own layout, its
-- own fold open, nothing ticked, every effect it has to copy. done(): the
-- caller's redraw after a copy.
function CY.Open(r, c, done)
    if InCombatLockdown() or not CY.CardOK(r, c) then return end
    local AT = NS.AT
    AT.CloseDropdown()
    local win = CY.Build()
    local lay = Store().LayoutOf(r)
    local fxs = CY.FxOf(r, c)
    local on = {}
    for _, fx in ipairs(fxs) do on[fx] = true end
    CY.s = { src = r, c = c, lay = lay and lay.id or "all", open = { [CY.FoldOf(r)] = true }, ticks = {},
        showAll = false, q = "", fxs = fxs, fxOn = on, done = done }
    if win.titleText then
        local w = CY.TrigWord(r, c)
        win.titleText:SetText(CY.ExtSlot(c) and Tr("Copy %s to..."):format(w) or Tr("Copy %s's effects to..."):format(w))
    end
    CY.search:SetText("")
    CY.Refill()
    local main = _G.ArcUIv2Options
    win:ClearAllPoints()
    if main and main:IsShown() then
        win:SetFrameLevel(main:GetFrameLevel() + 40)
        win:SetPoint("CENTER", main, "CENTER", 0, 0)
        if not CY.hooked then
            -- the options window going (closed, or combat) takes this one with it
            CY.hooked = true
            main:HookScript("OnHide", function()
                if CY.IsOpen() then CY.win:Hide() end
            end)
        end
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    if win.SetPropagateKeyboardInput then win:SetPropagateKeyboardInput(true) end
    win:Show()
    if win:IsShown() then AT.SnapWindow(win) end
end

function CY.DoCopy()
    local s = CY.s
    if not s then return end
    local ids = CY.TickedIds(s)
    if #ids == 0 then return end
    local n, snap = CY.Copy(s.src, s.c, ids, CY.Picked(s))
    CY.last = { id = s.src.id, key = s.c.key, n = n, snap = snap, bar = s.src.type == "bar" }
    local done = s.done
    CY.win:Hide()
    if done then done() end
end

-- Every exit (Cancel, the x, Esc, Copy, the options window closing) ends here:
-- nothing ticked is kept.
function CY.Teardown()
    NS.AT.CloseDropdown()
    if CY.search and CY.search.ClearFocus then CY.search:ClearFocus() end
    CY.s = nil
end
