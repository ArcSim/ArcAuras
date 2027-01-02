-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_BarGlow: up to three glows around any bar (Bars.Glow), one module for every kind that draws one.
-- Owns the glow frames and the aura lanes they ride; AD_Bars calls in at fixed points.
-- An aura bar's "0" in its stack text's place while its aura is missing rides a lane of the same make.
-- A kind opts in with one entry in Schema.BAR_GLOW_KINDS (what it tracks of its own, its marks' rung).
-- Aura presence is never read: the game shows a lane's button exactly while its aura is up.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("BarGlow") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
local Store = NS.Store
local Events = NS.Events
local K = Bars.Kit

local G = {}
Bars.Glow = G

-- [barKind] = { own, ownOff, marks }: the one kind table, the schema's
G.KINDS = (NS.Schema and NS.Schema.BAR_GLOW_KINDS) or {}
G.CD_WHEN = { ready = true, recharging = true, cooldown = true }
-- zero: an aura bar's "0" in its stack text's place while its aura is missing
G.LANE_KINDS = { "up", "miss", "zero", "stk" }
-- An icon's glow laps its 36 x 36 rect once per period; a bar's lap is
-- stretched by its own perimeter, so both move at the same pixels a second.
G.ICON_PERIM = 144
-- the most dots a Pixel glow round a ring draws, all its lines together
G.RING_DOTS = 480
-- how far past the glow rect the missing lane's button reaches (sparkles overhang)
G.REACH = 32
-- how far past the "0" the zero lane's button reaches (outline and shadow)
G.ZERO_REACH = 8
G.state = {}    -- [barId] = { anchor, cd = {}, up = {}, miss = {}, zero = {}, retired = {}, gen }
G.queue = {}    -- [lane] = parked, filter edits waiting out combat
G.inCombat = InCombatLockdown() and true or false

local function Suf(k) return (k > 1) and tostring(k) or "" end
local function GR(rec, section, field, k) return Store.Resolve(rec, section, field .. Suf(k)) end

function G.Slots() return (NS.Schema and NS.Schema.BAR_GLOW_SLOTS) or 3 end

-- A kind whose glows are its state rows (the kind table's rows: resource
-- bars, Bars\AD_ResColors.lua): glow k is the k-th row that carries a glow,
-- its trigger the row's own state, its look the row's glow.
function G.FromRows(rec)
    local d = rec and G.KINDS[rec.barKind]
    return d ~= nil and d.rows == true
end

-- glow k's row and its place in the list, or nil
function G.Row(rec, k)
    local CRm = Bars.ResColor
    local idx = CRm and CRm.GlowRows(rec)
    local i = idx and idx[k]
    if not i then return nil end
    return CRm.RowsOf(rec)[i], i
end

-- a row's glow as a look, each unset key at the bar glows' default
function G.RowLook(r)
    local g = r and r.glow
    if type(g) ~= "table" then return nil end
    local S = NS.Schema
    local gf = S.bar.glows.fields
    local function V(key)
        local v = g[key]
        if v == nil then v = gf[S.RES_GLOW_KEYS[key]].d end
        return v
    end
    local c = type(g.color) == "table" and g.color or gf.barGlowColor.d
    return {
        when = r.when,
        style = (g.style == "autocast") and "autocast" or "pixel",
        r = c[1] or 1, g = c[2] or 1, b = c[3] or 1, a = (c[4] or 1) * V("intensity"),
        combat = g.combat == true,
        speed = math.max(0.05, V("speed")),
        lines = math.max(1, math.floor(V("lines"))),
        th = math.max(1, math.floor(V("th"))),
        len = V("len"),
        parts = math.max(1, math.floor(V("parts"))),
        scale = V("scale"),
        xo = math.floor(V("xo") + 0.5),
        yo = math.floor(V("yo") + 0.5),
    }
end

function G.Count(rec)
    if G.FromRows(rec) then
        local CRm = Bars.ResColor
        local idx = CRm and CRm.GlowRows(rec)
        return idx and #idx or 0
    end
    local n = tonumber(Store.Resolve(rec, "glows", "barGlowCount")) or 1
    if n < 1 then n = 1 end
    return math.min(G.Slots(), math.floor(n))
end

-- Three triggers of the bar's own carry a glow, on the slots past the numbered
-- ones: Stacks (from a stack count on), Time left (under a time left) and
-- Important cast (a target's or focus's castbar).
G.TRIG = {
    stacks = { sec = "stackcolors", on = "scGlow", style = "scGlowType", color = "scGlowColor" },
    time = { sec = "thresholds", on = "threshGlow", style = "threshGlowType", color = "threshGlowColor" },
    important = { sec = "fill", on = "castImpGlow", style = "castImpGlowType", color = "castImpGlowColor" },
}
function G.All() return G.Slots() + 3 end
function G.Trig(k)
    local n = k - G.Slots()
    return (n == 1 and "stacks") or (n == 2 and "time") or (n == 3 and "important") or nil
end

-- the share of the aura's length Time left's glow starts under
function G.TimeFrac(rec)
    local at = tonumber(Store.Resolve(rec, "thresholds", "threshGlowAt")) or 5
    local whole = 100
    if Store.Resolve(rec, "thresholds", "threshAsSeconds") == true then
        whole = tonumber(Store.Resolve(rec, "thresholds", "threshRef")) or 30
    end
    return at / math.max(1, whole)
end

function G.TrigOn(rec, what)
    local t = G.TRIG[what]
    if G.FromRows(rec) or not G.KINDS[rec.barKind] then return false end
    if Store.Resolve(rec, t.sec, t.on) ~= true then return false end
    if what == "important" then
        local S = NS.Schema
        return S.IMPORTANT_KINDS[rec.barKind] == true and S.OtherCast(rec)
            and Store.Resolve(rec, t.sec, "castImpOn") == true
    end
    if what == "time" then
        return rec.barKind == "aura" and Store.Resolve(rec, t.sec, "threshEnabled") == true
    end
    if Store.Resolve(rec, t.sec, "scEnabled") ~= true and Store.Resolve(rec, t.sec, "maxColorEnabled") ~= true then
        return false
    end
    if rec.barKind == "totembar" then
        local S = NS.Schema
        return S ~= nil and S.TotemBarCounts ~= nil and S.TotemBarCounts(rec) == true
    end
    return (rec.barKind == "aura" or rec.barKind == "timer") and rec.barMode == "stack"
end

-- its look, the numbered glows' defaults behind it; need / frac: what it waits for
function G.TrigLook(rec, what)
    local t = G.TRIG[what]
    local gf = NS.Schema.bar.glows.fields
    local c = Store.Resolve(rec, t.sec, t.color) or gf.barGlowColor.d
    local look = { when = "up", combat = false,
        style = (Store.Resolve(rec, t.sec, t.style) == "autocast") and "autocast" or "pixel",
        r = c[1] or 1, g = c[2] or 1, b = c[3] or 1, a = c[4] or 1,
        speed = gf.barGlowSpeed.d, lines = gf.barGlowLines.d, th = gf.barGlowThickness.d, len = gf.barGlowLength.d,
        parts = gf.barGlowParticles.d, scale = gf.barGlowScale.d, xo = gf.barGlowXOffset.d, yo = gf.barGlowYOffset.d }
    if what == "time" then
        local f = G.TimeFrac(rec)
        -- the whole length: nothing to wait for
        look.frac = f < 1 and f or nil
    elseif what == "important" then
        look.important = true
    else
        look.need = math.max(1, math.floor(tonumber(Store.Resolve(rec, "stackcolors", "scGlowFrom")) or 5))
    end
    return look
end

function G.On(rec, k)
    local what = G.Trig(k)
    if what then return G.TrigOn(rec, what) end
    if G.FromRows(rec) then return G.Row(rec, k) ~= nil end
    return G.KINDS[rec.barKind] ~= nil and k <= G.Count(rec) and GR(rec, "glows", "barGlow", k) == true
end

-- The thing of its own this bar's Track offers first: "aura", "spell" or nil,
-- from the kind table (a cooldown bar in GCD tracker mode has no spell).
function G.OwnFamily(rec)
    local d = rec and G.KINDS[rec.barKind]
    if not (d and d.own) then return nil end
    if d.ownOff and Store.Resolve(rec, "behavior", d.ownOff) == true then return nil end
    return d.own
end

-- a row glow's state other than an aura's is judged by the rows ("row")
function G.When(rec, k)
    if G.FromRows(rec) then
        local r = G.Row(rec, k)
        local w = r and r.when
        return (w == "up" or w == "missing") and w or "row"
    end
    return GR(rec, "glows", "barGlowWhen", k) or "up"
end

-- What glow k tracks, read off its Glow when: "aura" (up, missing) or "spell"
-- (ready, recharging, on cooldown), or on a castbar "cast" (while casting).
-- Saved glows need no Track field of their own.
function G.Family(rec, k)
    local when = G.When(rec, k)
    if when == "casting" and rec.barKind == "cast" then return "cast" end
    return G.CD_WHEN[when] and "spell" or "aura"
end

-- What drives glow k: "up" / "miss" (an aura lane), "cd" (a spell's cooldown
-- states), "row" (a state row the rows judge), or nil when its trigger
-- cannot run here. "cnt": a count Lua can read (a Custom bar's, a totem bar's),
-- a castbar's cast, or an important one, whose flag may be secret.
function G.Kind(rec, k)
    local what = G.Trig(k)
    if what then
        if what == "important" or (what == "stacks" and rec.barKind ~= "aura") then return "cnt" end
        if not (NS.Schema and NS.Schema.BarGlowAuraOK(false)) then return nil end
        -- a count's gate needs the game's stack window
        return (what == "time" or NS.AuraAppWindow == true) and "up" or nil
    end
    local when = G.When(rec, k)
    if when == "row" then return "row" end
    if when == "casting" then return rec.barKind == "cast" and "cnt" or nil end
    local S = NS.Schema
    if not S then return nil end
    if G.CD_WHEN[when] then return S.BarGlowCdOK(rec) and "cd" or nil end
    if when == "up" or when == "missing" then
        if not S.BarGlowAuraOK(when == "missing") then return nil end
        return (when == "missing") and "miss" or "up"
    end
    -- a stack count: the glow rides the button, cut away under the count
    if when == "stacks" then return S.BarGlowAuraOK(true) and "stk" or nil end
    return nil
end

-- glow k's own record, rec.driver.glows[k]: the aura pick and, apart, the
-- spell pick. Made fresh on an aura bar it keeps "This bar's aura", so a
-- spell picked first never turns the aura pick to another one.
function G.GlowRec(rec, k, make)
    if not (rec and rec.driver) then return nil end
    local list = rec.driver.glows
    if type(list) ~= "table" then
        if not make then return nil end
        list = {}
        rec.driver.glows = list
    end
    local g = list[k]
    if type(g) ~= "table" then
        if not make then return nil end
        g = {}
        if G.OwnFamily(rec) == "aura" then g.own = true end
        list[k] = g
    end
    return g
end

-- a bar with an aura of its own watches it unless "Another aura" was picked
function G.AuraOwn(rec, k)
    if G.OwnFamily(rec) ~= "aura" then return false end
    local g = G.GlowRec(rec, k, false)
    return g == nil or g.own == true
end

-- a bar with a spell of its own (a cooldown bar outside GCD tracker mode)
function G.OwnSpell(rec)
    return G.OwnFamily(rec) == "spell"
end

-- The spell glow k's cooldown states read: own (the bar's, unless "Another
-- spell" was picked), else the glow's pick: own, spellID, follow my rank.
function G.CdSpell(rec, k)
    local g = G.GlowRec(rec, k, false)
    if G.OwnSpell(rec) and (g == nil or g.cdOwn ~= false) then return true, nil, nil end
    local sid = g and tonumber(g.cdSpellID)
    if sid and sid <= 0 then sid = nil end
    return false, sid and math.floor(sid), not (g and g.cdFollowRank == false)
end

-- Recharging needs a spell with charges (maxCharges is never secret).
function G.SpellHasCharges(rec, k)
    local own, sid, follow = G.CdSpell(rec, k)
    if own then return G.IsChargeBar(rec) end
    local DC = NS.DriverCooldown
    return sid ~= nil and DC ~= nil and DC.SpellCharges ~= nil and DC.SpellCharges(sid, follow) == true
end

-- A saved Recharging on a spell with no charges: the card says so.
function G.StaleRecharge(rec, k)
    if G.When(rec, k) ~= "recharging" then return false end
    local own, sid = G.CdSpell(rec, k)
    if not (own or sid) then return false end
    return not G.SpellHasCharges(rec, k)
end

-- Track: what the glow follows. "own" (the bar's aura or spell), "cast" (a
-- castbar's casts), "aura" or "spell"; several bars at once pick only the kind
-- of thing.
function G.Track(rec, k)
    local fam = G.Family(rec, k)
    if rec._adMulti or fam == "cast" then return fam end
    if fam == "aura" then return G.AuraOwn(rec, k) and "own" or "aura" end
    return (G.CdSpell(rec, k)) and "own" or "spell"
end

function G.TrackChoices(rec)
    if NS.Schema.AllCast(rec) then return { "cast", "aura", "spell" } end
    if rec._adMulti then return { "aura", "spell" } end
    local own = G.OwnFamily(rec)
    if own == "aura" then return { "own", "aura", "spell" } end
    if own == "spell" then return { "own", "spell", "aura" } end
    return { "aura", "spell" }
end

-- A new Track: Glow when moves to that thing's first state only when the kind
-- of thing changes; the aura pick and the spell pick stay as they were.
G.FIRST_WHEN = { aura = "up", spell = "ready", cast = "casting" }
function G.SetTrack(rec, k, v)
    local fam = v
    if v == "own" then fam = G.OwnFamily(rec) end
    local first = G.FIRST_WHEN[fam]
    if not first then return end
    if G.Family(rec, k) ~= fam then
        Store.SetOverride(rec, "glows", "barGlowWhen" .. Suf(k), first)
    end
    if rec._adMulti then return end
    if fam == "aura" and G.OwnFamily(rec) == "aura" then
        local g = G.GlowRec(rec, k, v ~= "own")
        if g then g.own = (v == "own") or nil end
    elseif fam == "spell" and G.OwnSpell(rec) then
        local g = G.GlowRec(rec, k, v ~= "own")
        if g then
            if v == "own" then g.cdOwn = nil else g.cdOwn = false end
        end
    end
end

function G.Look(rec, k)
    local what = G.Trig(k)
    if what then return G.TrigLook(rec, what) end
    if G.FromRows(rec) then return G.RowLook((G.Row(rec, k))) end
    local c = GR(rec, "glows", "barGlowColor", k) or { 0.95, 0.95, 0.32, 1 }
    local when = GR(rec, "glows", "barGlowWhen", k) or "up"
    return {
        when = when,
        casting = when == "casting" or nil,
        style = (GR(rec, "glows", "barGlowType", k) == "autocast") and "autocast" or "pixel",
        r = c[1] or 1, g = c[2] or 1, b = c[3] or 1,
        a = (c[4] or 1) * (GR(rec, "glows", "barGlowIntensity", k) or 1),
        combat = GR(rec, "glows", "barGlowCombatOnly", k) == true,
        speed = math.max(0.05, GR(rec, "glows", "barGlowSpeed", k) or 0.25),
        lines = math.max(1, math.floor(GR(rec, "glows", "barGlowLines", k) or 12)),
        th = math.max(1, math.floor(GR(rec, "glows", "barGlowThickness", k) or 2)),
        len = GR(rec, "glows", "barGlowLength", k) or 0,
        parts = math.max(1, math.floor(GR(rec, "glows", "barGlowParticles", k) or 8)),
        scale = GR(rec, "glows", "barGlowScale", k) or 1,
        xo = math.floor((GR(rec, "glows", "barGlowXOffset", k) or 0) + 0.5),
        yo = math.floor((GR(rec, "glows", "barGlowYOffset", k) or 0) + 0.5),
    }
end

-- The aura glow k watches, in the aura icons' shape: an aura bar's own aura
-- unless "Another aura" was picked, else the glow's own record.
function G.Shape(rec, k)
    if G.FromRows(rec) then return (G.Row(rec, k)) or {} end
    if G.AuraOwn(rec, k) then return rec.driver or {} end
    return G.GlowRec(rec, k, false) or {}
end

-- the aura a lane watches: the zero always the bar's own; a bar trigger's
-- lane carries its own (Bars\AD_BarTriggers.lua)
function G.LaneShape(lane)
    if lane.shape then return lane.shape end
    local rec = lane.st.rec
    if not rec then return nil end
    if lane.kind == "zero" then return rec.driver or {} end
    return G.Shape(rec, lane.slot)
end

-- An aura bar's stack text shown on the bar with Stack hides at zero off:
-- a "0" in its place while the bar's aura is missing.
function G.WantsZero(e)
    local rec = e and e.rec
    if not (rec and rec.barKind == "aura" and rec.driver and rec.driver.spellID) then return false end
    if Store.Resolve(rec, "text", "stkHideAtZero") ~= false then return false end
    return K.AuraTextWanted ~= nil and K.AuraTextWanted(e, "stk") == true
end

-- How far past the bar the "0" can reach, in whole pixels: its offset and a
-- box twice its size (an outside anchor hangs it past the edge), plus its margin.
function G.ZeroReach(e)
    local rec = e.rec
    local x = tonumber(Store.Resolve(rec, "text", "stkOffsetX")) or 0
    local y = tonumber(Store.Resolve(rec, "text", "stkOffsetY")) or 0
    local size = tonumber(Store.Resolve(rec, "text", "stkSize")) or 12
    local m = math.max(math.abs(x), math.abs(y)) + 2 * size + G.ZERO_REACH
    local px = K.Px(e.shell)
    return math.ceil(m / px - 1e-6) * px
end

-- A cooldown bar on a spell with charges.
function G.IsChargeBar(rec)
    if not rec then return false end
    local e = K.live[rec.id]
    if e and e.isCharge ~= nil then return e.isCharge == true end
    -- the spell the bar reads (its rank, its override), as the bar's feed does
    local sid = NS.Store.RecordSpellID(rec.driver)
    local info = sid and C_Spell and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    local mx = info and info.maxCharges
    if issecretvalue and issecretvalue(mx) then return false end
    return type(mx) == "number" and mx > 1
end

-- True when a glow of this bar rides an aura lane (the login prebuild asks).
function G.WantsLanes(rec)
    if not (rec and rec.type == "bar" and G.KINDS[rec.barKind]) then return false end
    for k = 1, G.All() do
        if G.On(rec, k) then
            local kd = G.Kind(rec, k)
            if kd == "up" or kd == "miss" or kd == "stk" then return true end
        end
    end
    return false
end

-- Geometry, never read back from a rect: the size the layout engine gives
-- the holder (Engine.BarSize: the settings, or an anchor's match per axis), a
-- pips row from the numbers LayoutPips laid, the editor pane from the settings
-- on its own grid. Offsets and thickness in whole pixels of the live grid.
-- the bar's drawn box: its size less the fill's equal-parts trim
local function LessTrim(e, w, h)
    local t = e.fillTrim
    if not t then return w, h end
    if t[3] then return w, math.max(1, h - t[1] - t[2]) end
    return math.max(1, w - t[1] - t[2]), h
end

function G.BarSize(e)
    if e.pipsOn and e.pipsW and e.pipsH then return e.pipsW, e.pipsH end
    local rec = e.rec
    local LE = NS.LayoutEngine
    -- the live bar, and Play on screen drawn on the live bar's own frame
    if LE and LE.BarSize and (not e.isPreview or (LE.GetBarFrame and LE.GetBarFrame(rec.id) == e.holder)) then
        return LessTrim(e, LE.BarSize(rec, e.holder))
    end
    local w = Store.Resolve(rec, "size", "width") or 220
    local h = Store.Resolve(rec, "size", "height") or 16
    local sc = Store.Resolve(rec, "size", "scale") or 1
    local px = K.Px(e.shell)
    local function S(v) return math.max(px, math.floor(v / px + 0.5) * px) end
    return LessTrim(e, S(math.max(1, w * sc)), S(math.max(1, h * sc)))
end

function G.Geom(e, look)
    local px = K.Px(e.shell)
    local bw, bh = G.BarSize(e)
    -- an inward offset never turns the rect inside out
    local function Off(n, span)
        local most = math.floor((span / px - 1) / 2)
        if n < -most then n = -most end
        return n * px
    end
    local ox, oy = Off(look.xo, bw), Off(look.yo, bh)
    return { ox = ox, oy = oy, W = bw + 2 * ox, H = bh + 2 * oy, th = Bars.StripPx(e.shell, look.th),
        ring = Bars.RingOn(e.rec) or nil }
end

-- corner anchors at whole-pixel offsets
function G.Place(host, rel, gm)
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", rel, "TOPLEFT", -gm.ox, gm.oy)
    host:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", gm.ox, -gm.oy)
end

-- The art: the icons' Pixel and Autocast builders, on a ring the ones that run
-- round a circle, redrawn only when the look or the size changes (a redraw
-- restarts the loops).
function G.Paint(host, look, gm)
    local A = NS.Factory and NS.Factory.GlowArt
    if not A then return end
    local round = gm.ring and NS.Factory.GlowShaped or nil
    -- the way round it: a ring's outline or the bar's four sides
    local way = round and math.pi * (gm.W + gm.H) / 2 or 2 * (gm.W + gm.H)
    local period = (1 / look.speed) * way / G.ICON_PERIM
    local sig = table.concat({ look.style, gm.W, gm.H, gm.th, look.lines, look.len, look.parts,
        look.scale, period, look.r, look.g, look.b, look.a }, ":") .. (round and ":o" or "")
    if host._adBarSig == sig then return end
    host._adBarSig = sig
    A.hide(host, round and "shaped" or look.style)
    if round then
        round(host, look.style, "circle", gm.W, gm.H, gm.W, gm.H, { r = look.r, g = look.g, bl = look.b, a = look.a,
            speed = 1 / period, lines = look.lines, th = gm.th, len = look.len, dots = G.RING_DOTS,
            parts = look.parts, scale = look.scale })
    elseif look.style == "autocast" then
        A.autocast(host, gm.W, gm.H, look.parts, look.scale, period, look.r, look.g, look.b, look.a)
    else
        A.pixel(host, gm.W, gm.H, look.lines, gm.th, period, look.r, look.g, look.b, look.a, look.len)
    end
end

function G.Unpaint(host)
    local A = NS.Factory and NS.Factory.GlowArt
    if A and host._adBarSig then A.hide(host, nil) end
    host._adBarSig = nil
end

-- loops a hidden host held stay as they were; start any that stopped
function G.Wake(host)
    for _, it in ipairs(host._adPix or {}) do
        if it.strip:IsShown() and not it.ag:IsPlaying() then it.ag:Play() end
    end
    for _, it in ipairs(host._adSpk or {}) do
        if it.tex:IsShown() and not it.ag:IsPlaying() then it.ag:Play() end
    end
    for _, pool in pairs(host._adShaped and host._adShaped.riders or {}) do
        for _, it in ipairs(pool) do
            if it.tex:IsShown() and not it.ag:IsPlaying() then it.ag:Play() end
        end
    end
end

-- Combat-only glows show while the options window is open, as icons' do.
function G.ForCombat()
    return G.inCombat or K.IsEditMode()
end

local function State(id)
    local st = G.state[id]
    if not st then
        st = { cd = {}, row = {}, cnt = {}, up = {}, miss = {}, zero = {}, stk = {}, retired = {}, gen = 0 }
        G.state[id] = st
    end
    return st
end

-- Lanes (one container each, made once, never shown or hidden again: a
-- glow switched off parks its filter and goes to alpha 0).
-- A lane on a bar's own aura, where the bar watches several units, has a mate per
-- further unit: a container and a button of its own in the lane's one layer, all
-- else read through the lane (its look, geometry, stage, state).

-- the lane and its mates, the first unit first
function G.Each(lane)
    local out = { lane }
    for _, m in ipairs(lane.mates or {}) do out[#out + 1] = m end
    return out
end

-- what a lane on the bar's own aura watches: { unit, harmful } per unit, the
-- first on top; the glow's own aura has one unit
function G.LaneUnits(lane, shape, own, rec)
    local BU = Bars.Units
    local held = lane ~= nil and lane.on == true and lane.mates ~= nil
    local ABR = NS.AuraBarRows
    local packs = own and ABR ~= nil and rec ~= nil and ABR.Packs(rec)
    local list = (own and not packs and BU and BU.Room(1, held)) and BU.Want(shape) or nil
    if list and #list > 1 then return list end
    local unit, harmful = NS.DriverAura.LaneOf(shape)
    return { { unit = unit, harmful = harmful } }
end
function G.UnitSig(list)
    local t = {}
    for i, l in ipairs(list) do t[i] = l.unit .. (l.harmful and ":h" or ":b") end
    return table.concat(t, ",")
end

-- Filter edits are data only; sent outside combat, and never resent unchanged.
function G.Refilter(lane, parked)
    if InCombatLockdown() then
        G.queue[lane] = parked and true or false
        return
    end
    G.queue[lane] = nil
    for _, m in ipairs(lane.mates or {}) do G.FilterLane(m, parked) end
    G.FilterLane(lane, parked)
end
function G.FilterLane(lane, parked)
    local DA = NS.DriverAura
    local shape = (not parked) and G.LaneShape(lane) or nil
    if not shape then parked = true end
    local c = lane.container
    if not parked and c.SetAuraSlotFilterString then
        local f = DA.FilterForLane(shape, lane)
        if lane.fstr ~= f then
            lane.fstr = f
            c:SetAuraSlotFilterString(lane.key, f)
        end
    end
    local ids = parked and { [0] = true } or DA.IncludeMap(shape)
    local sig = DA.FilterSig(ids)
    if lane.filterSig ~= sig then
        lane.filterSig = sig
        c:SetAuraSlotCandidateFilters(lane.key, { includeSpellIDs = ids })
    end
    -- parked, it stops listening too (Drivers\AD_DriverAura.lua SlotOn)
    DA.SlotOn(c, lane.key, not parked, lane.harmful, ids, lane.unit)
end

-- The init window, the one write that always lands: the button follows the
-- bar's rect at its rung. An up lane's glow is drawn on it; a missing lane's
-- button gets the piece that covers its glow, a zero lane's the piece that
-- covers its "0".
function G.WireLane(lane, b)
    -- a bar trigger's fill lane dresses its own button
    if lane.wire then return lane.wire(lane, b) end
    local st = lane.st
    b:EnableMouse(false)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", st.anchor, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", st.anchor, "BOTTOMRIGHT", 0, 0)
    G.LevelButton(lane, b)
    if lane.kind == "stk" then
        -- the glow on the button (it shows while the aura is up); a hidden bar the
        -- game fills by the stacks, and on its fill edge the piece that cuts the
        -- glow away while the count is under the rule. Nothing is read.
        local host = CreateFrame("Frame", nil, b)
        host:EnableMouse(false)
        host._adFlat = true
        local gate = CreateFrame("StatusBar", nil, b)
        gate:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        gate:GetStatusBarTexture():SetColorTexture(0, 0, 0, 0)
        gate:EnableMouse(false)
        local cut = CreateFrame("Frame", nil, b)
        cut:SetAllPoints(b)
        cut:EnableMouse(false)
        lane.host, lane.gate, lane.cut = host, gate, cut
        lane.low, lane.high = NS.Factory.CountPiece(cut), NS.Factory.CountPiece(cut)
        G.CoverUnder(lane, b, host)
        G.PaintStk(lane)
        return
    end
    if lane.kind ~= "up" then
        local er = b:CreateTexture(nil, "BACKGROUND", nil, -8)
        er:SetColorTexture(0, 0, 0, 0)
        er:SetBlendMode("DISABLE")
        -- a zero lane's rides the "0" itself: a new place, size or font needs no button write
        local to, m = lane.host, G.REACH
        if lane.kind == "zero" then to, m = lane.zero, G.ZERO_REACH end
        er:SetPoint("TOPLEFT", to, "TOPLEFT", -m, m)
        er:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", m, -m)
        lane.cover = er
        return
    end
    local host = CreateFrame("Frame", nil, b)
    host:EnableMouse(false)
    -- drawn in a layer of its own (Factory.GlowBlend)
    if lane.stage then host._adFlat = true end
    lane.host = host
    G.CoverUnder(lane, b, host)
    G.PaintUp(lane)
end

-- on a unit over others: the piece under its glow that covers theirs
function G.CoverUnder(lane, b, host)
    if not lane.over then return end
    local er = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    er:SetColorTexture(0, 0, 0, 0)
    er:SetBlendMode("DISABLE")
    er:SetPoint("TOPLEFT", host, "TOPLEFT", -G.REACH, G.REACH)
    er:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", G.REACH, -G.REACH)
end

-- a lane button's rung: over the glow it carries, the glow its piece covers,
-- or the "0" its piece covers
function G.BtnRung(kind)
    local L = Bars.LADDER
    if kind == "zero" then return L.zeroBtn end
    -- a stack count's button carries its glow, as an up lane's does
    return (kind == "miss") and L.missBtn or L.glow
end

-- a lane's own rung: with several units, a step over the next unit's
G.UNIT_STEP = 5
function G.RungOf(lane)
    return (lane.rung or G.BtnRung(lane.kind)) + (lane.step or 0)
end

function G.LevelButton(lane, b)
    local st = lane.st
    local lvl = (st.base or 1) + G.RungOf(lane)
    if st.strata then b:SetFrameStrata(st.strata) end
    b:SetFrameLevel(lvl)
    lane.level, lane.strata = lvl, st.strata
end

-- an up lane's glow, on its button (accessible passes only)
function G.PaintUp(lane)
    local host, b = lane.host, lane.frame
    if not (host and b and lane.look and lane.gm) then return end
    -- several units: a level over the button, whose covering piece lies under it
    host:SetFrameLevel((lane.level or 1) + (lane.step and 1 or 0))
    G.Place(host, b, lane.gm)
    G.Paint(host, lane.look, lane.gm)
    G.Gate(lane)
end

-- A glow that waits for a time left or a stack count: its art is cut to the
-- fill of a hidden bar the game drives on the same button. Nothing is read.
function G.Gate(lane)
    local look, F = lane.look, NS.Factory
    if look.frac and F.ApplyTimeGate then
        F.ApplyTimeGate(lane.frame, lane.host, look.frac, lane.gm.W, lane.gm.H, 0, 0)
    elseif look.need then
        G.CountGate(lane, look.need)
    end
end

-- the count's window: 0 .. n + 1 on the bar, a count over n + 1 reads as full
function G.CountGate(lane, n)
    local b, host, F = lane.frame, lane.host, NS.Factory
    if not (b.SetApplicationBar and Enum and Enum.StatusBarInterpolation and F.CountMask) then return end
    local gate = b._adCountBar
    if not gate then
        gate = CreateFrame("StatusBar", nil, b)
        gate:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        gate:GetStatusBarTexture():SetColorTexture(0, 0, 0, 0)
        gate:EnableMouse(false)
        b._adCountBar = gate
    end
    if gate._adTop ~= n then
        gate._adTop = n
        b:SetApplicationBar(gate, { minApplications = 0, maxApplications = n + 1,
            interpolation = Enum.StatusBarInterpolation.Immediate })
    end
    local gm = F.CountGeom({ kind = "least", a = n, max = n, inside = true }, lane.gm.W, lane.gm.H, G.REACH)
    gate:ClearAllPoints()
    gate:SetSize(gm.barW, gm.gh)
    gate:SetPoint("TOPLEFT", host, "TOPLEFT", gm.barX, gm.m)
    gate:Show()
    local fill = gate:GetStatusBarTexture()
    for _, pair in ipairs(F.GlowTextures(host)) do
        F.SetGated(pair[1], F.CountMask(pair[2], fill, gm))
    end
end

-- a stack count lane's glow and its gate, on its button (accessible passes
-- only): the bar runs 0 .. need + 1, a count over it reads as full, and the one
-- piece covers the glow and its reach at every count under need.
function G.PaintStk(lane)
    local b, st = lane.frame, lane.st
    if not (b and lane.host and lane.look and lane.gm and lane.need) then return end
    local n = lane.need
    if lane.top ~= n and b.SetApplicationBar and Enum and Enum.StatusBarInterpolation then
        lane.top = n
        b:SetApplicationBar(lane.gate, { minApplications = 0, maxApplications = n + 1,
            interpolation = Enum.StatusBarInterpolation.Immediate })
    end
    local lvl = (lane.level or 1) + (lane.step and 1 or 0)
    lane.host:SetFrameLevel(lvl)
    lane.gate:SetFrameLevel(lvl)
    lane.cut:SetFrameLevel(lvl + 1)
    G.Place(lane.host, b, lane.gm)
    G.Paint(lane.host, lane.look, lane.gm)
    local w, h = st.w or 1, st.h or 1
    local gm = NS.Factory.CountGeom({ kind = "least", a = n, max = n }, w, h, G.REACH)
    NS.Factory.PlaceCountGate(lane.gate, lane.low, lane.high, b, gm)
    lane.gate:Show()
    lane.cut:Show()
end

-- The layer a glow in the game's button draws in sits where the glow belongs:
-- it is one picture at its own level, whatever the levels inside it are.
function G.LevelStage(lane)
    local s, st = lane.stage, lane.st
    if not s then return end
    if st.strata then s:SetFrameStrata(st.strata) end
    s:SetFrameLevel((st.base or 1) + Bars.LADDER.glow)
end

-- a missing lane's glow: our own frames, writable any time
function G.PaintMiss(lane)
    local st = lane.st
    if not (lane.look and lane.gm) then return end
    local lvl = (st.base or 1) + Bars.LADDER.glow
    if st.strata then lane.stage:SetFrameStrata(st.strata) end
    lane.stage:SetFrameLevel(lvl)
    lane.host:SetFrameLevel(lvl)
    G.Place(lane.host, st.anchor, lane.gm)
    G.Paint(lane.host, lane.look, lane.gm)
end

-- a zero lane's "0": our own frames, writable any time, on the stack text's
-- rung in its style, the stage reaching as far as the text can
function G.PaintZero(lane)
    local st = lane.st
    local e = st.entry
    local stage = lane.stage
    local lvl = (st.base or 1) + Bars.LADDER.stkZero
    if lane.slvl ~= lvl or lane.sstrata ~= st.strata then
        lane.slvl, lane.sstrata = lvl, st.strata
        if st.strata then stage:SetFrameStrata(st.strata) end
        stage:SetFrameLevel(lvl)
        lane.host:SetFrameLevel(lvl)
    end
    if not e then return end
    K.StyleAuraText(lane.zero, e, "stk")
    local m = G.ZeroReach(e)
    if lane.reach ~= m then
        lane.reach = m
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", st.anchor, "TOPLEFT", -m, m)
        stage:SetPoint("BOTTOMRIGHT", st.anchor, "BOTTOMRIGHT", m, -m)
    end
end

-- false = not now (auras secret outside the login window, or no engine)
local function CanCreate()
    local DA = NS.DriverAura
    if not (DA and DA.IsAvailable and DA.IsAvailable() == true) then return false end
    return not (K.AuraSecretNow() and not Bars.loadWindow)
end

-- look, gm: the glow's look and geometry, in place before the button can be born;
-- extra: a bar trigger's own fields (its shape, wiring, rung), in place as well
-- units: the bar's own list when it watches several (G.LaneUnits)
function G.MakeLane(st, k, kind, shape, unit, harmful, look, gm, extra, units)
    if not CanCreate() then return nil end
    local DA = NS.DriverAura
    local many = units ~= nil and #units > 1
    local lane = { kind = kind, slot = k, unit = unit, harmful = harmful, st = st,
        look = look, gm = gm, on = true, combat = look and look.combat }
    for f, v in pairs(extra or {}) do lane[f] = v end
    lane.usig = units and G.UnitSig(units) or nil
    if many then lane.step, lane.over = (#units - 1) * G.UNIT_STEP, true end
    local parent
    if kind ~= "up" or many then
        if not DA.EraserAvailable() then return nil end
        local stage = CreateFrame("Frame", nil, UIParent)
        stage:SetFlattensRenderLayers(true)
        -- hidden until the lane is on: the picture comes then (G.Hold)
        stage:Hide()
        stage:SetAlpha(0)
        stage:EnableMouse(false)
        stage:SetPoint("TOPLEFT", st.anchor, "TOPLEFT", 0, 0)
        stage:SetPoint("BOTTOMRIGHT", st.anchor, "BOTTOMRIGHT", 0, 0)
        local host = CreateFrame("Frame", nil, stage)
        host:EnableMouse(false)
        lane.stage, lane.host = stage, host
        if kind == "up" or kind == "stk" then G.LevelStage(lane) end
        if kind == "zero" then
            local fs = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetWordWrap(false)
            lane.zero = fs
            -- styled before its text, and on its rung before the container
            -- is born, so the button is born on its rung too
            G.PaintZero(lane)
            fs:SetText("0")
        else
            -- drawn in the stage (Factory.GlowBlend)
            host._adFlat = true
        end
        parent = stage
    end
    local c = DA.CreateIconContainer(unit, parent)
    if not c then
        if lane.stage then
            lane.stage:Hide()
            NS.Factory.GiveBuffer(lane.stage)
        end
        return nil
    end
    c:SetAlpha(kind == "up" and 0 or 1)
    lane.container = c
    for i = 2, many and #units or 1 do
        local mc = DA.CreateIconContainer(units[i].unit, parent)
        if mc then
            mc:SetAlpha(kind == "up" and 0 or 1)
            lane.mates = lane.mates or {}
            -- its own frames start unset, never the lane's
            lane.mates[#lane.mates + 1] = setmetatable({ unit = units[i].unit, harmful = units[i].harmful,
                container = mc, frame = false, top = false, level = false, strata = false, mates = false,
                filterSig = false, fstr = false, step = (#units - i) * G.UNIT_STEP, over = i < #units },
                { __index = lane })
        end
    end
    st.gen = st.gen + 1
    local ids = DA.IncludeMap(shape)
    -- in place before the slots: an initializer can run inside AddAuraSlot
    st[kind][k] = lane
    for _, l in ipairs(G.Each(lane)) do
        l.key = ((kind == "zero") and "adbarzero" or ("adbarglow" .. k)) .. "_" .. tostring(st.id) .. "_" .. l.unit
            .. (l.harmful and "_h" or "_b") .. "_g" .. st.gen
        l.filterSig = DA.FilterSig(ids)
        l.fstr = DA.FilterForLane(shape, l)
        l.container:AddAuraSlot(l.key, l.fstr, {
            maxFrameCount = 1,
            initializeFrame = function(b)
                l.frame = b
                G.WireLane(l, b)
            end,
            candidateFilters = { includeSpellIDs = ids },
        })
    end
    return lane
end

-- parked for good (its unit or aura type changed): a new lane takes its place
-- A staged lane holds its picture while on and shows only while it holds one;
-- off, it gives it back hidden. A refused one stays out until its next turn on.
function G.Hold(lane)
    local s = lane.stage
    if not s then return end
    NS.Factory.HoldPicture(s, lane.on == true)
    s:SetShown(NS.Factory.HoldsPicture(s))
end

function G.Retire(st, lane)
    lane.on, lane.retired = false, true
    st[lane.kind][lane.slot] = nil
    st.retired[#st.retired + 1] = lane
    G.Refilter(lane, true)
    for _, l in ipairs(G.Each(lane)) do l.container:SetAlpha(0) end
    if lane.stage then
        lane.stage:SetAlpha(0)
        -- never shown again: hidden, it gives its picture back
        lane.stage:Hide()
        NS.Factory.GiveBuffer(lane.stage)
    end
end

-- One glow slot's aura lane of `kind`: made, kept in step with the settings
-- and the aura, or parked.
function G.SlotLane(st, e, k, kind, look)
    local lane = st[kind][k]
    if not look then
        if lane and lane.on then
            lane.on = false
            G.Refilter(lane, true)
            G.Hold(lane)
        end
        return
    end
    local DA = NS.DriverAura
    local shape = G.Shape(e.rec, k)
    local units = G.LaneUnits(lane, shape, G.AuraOwn(e.rec, k), e.rec)
    -- another time left is another lane: a new range would let go of a running time
    if lane and (lane.usig ~= G.UnitSig(units) or (lane.look and lane.look.frac) ~= look.frac) then
        G.Retire(st, lane)
        lane = nil
    end
    local gm = G.Geom(e, look)
    if not lane then
        lane = G.MakeLane(st, k, kind, shape, units[1].unit, units[1].harmful, look, gm, nil, units)
        if not lane then
            st.pending = true
            return
        end
    end
    lane.look, lane.gm, lane.on, lane.combat = look, gm, true, look.combat
    if kind == "stk" then
        lane.need = math.max(1, math.floor(tonumber(GR(e.rec, "glows", "barGlowStacks", k)) or 2))
    end
    G.Hold(lane)
    G.Refilter(lane, false)
    if kind == "up" or kind == "stk" then G.LevelStage(lane) end
    local b = lane.frame
    -- born on UIParent: the bar's layout scale, so the glow counts in its units
    local LE = NS.LayoutEngine
    if LE and LE.FollowScale and (not b or DA.IsAccessible(b)) then
        LE.FollowScale(lane.stage or lane.container, e.shell)
    end
    if kind == "miss" then G.PaintMiss(lane) end
    for _, l in ipairs(G.Each(lane)) do
        b = l.frame
        if b then
            if DA.IsAccessible(b) then
                if l.level ~= (st.base or 1) + G.RungOf(l) or l.strata ~= st.strata then
                    G.LevelButton(l, b)
                end
                if kind == "up" then G.PaintUp(l) end
                if kind == "stk" then G.PaintStk(l) end
            else
                st.pending = true
            end
        end
    end
end

-- An aura bar's "0" (G.WantsZero): a lane of its own on the bar's own aura,
-- made, kept in step with the settings, or parked.
function G.SlotZero(st, e, on)
    local lane = st.zero[1]
    if not on then
        if lane and lane.on then
            lane.on = false
            G.Refilter(lane, true)
            G.Hold(lane)
        end
        return
    end
    local DA = NS.DriverAura
    local shape = e.rec.driver
    local units = G.LaneUnits(lane, shape, true, e.rec)
    if lane and lane.usig ~= G.UnitSig(units) then
        G.Retire(st, lane)
        lane = nil
    end
    if not lane then
        lane = G.MakeLane(st, 1, "zero", shape, units[1].unit, units[1].harmful, nil, nil, nil, units)
        if not lane then
            st.pending = true
            return
        end
    end
    lane.on = true
    G.Hold(lane)
    G.Refilter(lane, false)
    local b = lane.frame
    -- born on UIParent: the bar's layout scale, so the "0" counts in its units
    local LE = NS.LayoutEngine
    if LE and LE.FollowScale and (not b or DA.IsAccessible(b)) then
        LE.FollowScale(lane.stage, e.shell)
    end
    G.PaintZero(lane)
    for _, l in ipairs(G.Each(lane)) do
        b = l.frame
        if b and (l.level ~= (st.base or 1) + G.RungOf(l) or l.strata ~= st.strata) then
            if DA.IsAccessible(b) then G.LevelButton(l, b) else st.pending = true end
        end
    end
end

-- Another spell's states ride a shared watch (DriverCooldown.WatchSpell),
-- one per spell for every glow naming it, keyed per bar and slot.
function G.WatchKey(id, k) return "adbarglow:" .. tostring(id) .. ":" .. k end

function G.Unwatch(st, k)
    local host = st.cd[k]
    if host then host._adWatch = nil end
    local DC = NS.DriverCooldown
    if DC and DC.UnwatchSpell then DC.UnwatchSpell(G.WatchKey(st.id, k)) end
end

-- the watch's change reaches only its own glow
function G.WatchFn(st, k)
    st.wfn = st.wfn or {}
    local fn = st.wfn[k]
    if not fn then
        local id = st.id
        fn = function()
            local s = G.state[id]
            if s and s.entry then G.CdShow(s, k) end
        end
        st.wfn[k] = fn
    end
    return fn
end

-- A cooldown-state glow: a plain frame of ours over the bar.
function G.SlotCd(st, e, k, look)
    local host = st.cd[k]
    if not look then
        if host then
            G.Unpaint(host)
            host:Hide()
            host._adWhen = nil
        end
        G.Unwatch(st, k)
        return
    end
    if not host then
        host = CreateFrame("Frame", nil, e.shell)
        host:EnableMouse(false)
        host:Hide()
        st.cd[k] = host
    end
    if host:GetParent() ~= e.shell then host:SetParent(e.shell) end
    host:SetFrameLevel((st.base or 1) + Bars.LADDER.glow)
    local gm = G.Geom(e, look)
    G.Place(host, e.shell, gm)
    G.Paint(host, look, gm)
    host._adWhen, host._adCombat = look.when, look.combat
    local own, sid, follow = G.CdSpell(e.rec, k)
    host._adOwn = own
    local DC = NS.DriverCooldown
    if own or not sid or not (DC and DC.WatchSpell) then
        G.Unwatch(st, k)
    else
        local key = G.WatchKey(st.id, k)
        DC.WatchSpell(key, sid, follow, G.WatchFn(st, k))
        host._adWatch = key
    end
    G.CdShow(st, k)
end

-- the states glow k reads: the bar's own (CooldownPushState) or its watch's
function G.CdStates(st, host)
    if host._adOwn then
        local e = st.entry
        return e.glowReady, e.glowRech, e.glowCd
    end
    local DC = NS.DriverCooldown
    if host._adWatch and DC and DC.SpellState then return DC.SpellState(host._adWatch) end
    return false, false, false
end

function G.CdShow(st, k)
    local host = st.cd[k]
    if not host then return end
    local e = st.entry
    local want = false
    if host._adWhen ~= nil and e ~= nil then
        local ready, rech, oncd = G.CdStates(st, host)
        want = ((host._adWhen == "ready" and ready) or (host._adWhen == "recharging" and rech)
            or (host._adWhen == "cooldown" and oncd)) and (not host._adCombat or G.ForCombat())
    end
    want = want and true or false
    if want ~= (host:IsShown() == true) then
        host:SetShown(want)
        if want then G.Wake(host) end
    end
end

-- A glow from a count Lua can read (a Custom bar's stacks, a totem bar's totems
-- out): a plain frame of ours over the bar, shown at the count. A castbar's
-- shows with every cast, an important cast's with its alpha by the cast's flag;
-- on the bar's own frame both go with a cast the player asked not to see.
function G.SlotCount(st, e, k, look)
    local host = st.cnt[k]
    if not look then
        if host then
            G.Unpaint(host)
            host:Hide()
            host._adNeed, host._adImp, host._adCast = nil, nil, nil
        end
        return
    end
    if not host then
        host = CreateFrame("Frame", nil, e.shell)
        host:EnableMouse(false)
        host:Hide()
        st.cnt[k] = host
    end
    if host:GetParent() ~= e.shell then host:SetParent(e.shell) end
    host:SetFrameLevel((st.base or 1) + Bars.LADDER.glow)
    local gm = G.Geom(e, look)
    G.Place(host, e.shell, gm)
    G.Paint(host, look, gm)
    host._adNeed, host._adImp, host._adCast, host._adCombat = look.need, look.important, look.casting, look.combat
    G.CountShow(st)
end

function G.CountShow(st)
    local e = st.entry
    local n = e and e.glowCount or 0
    for _, host in pairs(st.cnt) do
        local want = host._adNeed ~= nil and n >= host._adNeed
        if host._adImp then
            want = e ~= nil and e.castOn == true and e.castImp ~= nil and host.SetAlphaFromBoolean ~= nil
            if want then host:SetAlphaFromBoolean(e.castImp, 1, 0) end
        elseif host._adCast then
            want = e ~= nil and e.castOn == true and (not host._adCombat or G.ForCombat())
        end
        if want ~= (host:IsShown() == true) then
            host:SetShown(want)
            if want then G.Wake(host) end
        end
    end
end

-- the bar's count, from its painter; kept, as the first one comes before the glows are laid
function G.Counted(e, count)
    e.glowCount = tonumber(count) or 0
    local st = G.state[e.rec and e.rec.id]
    if st and st.entry == e then G.CountShow(st) end
end

-- a cast of the bar's unit started or ended
function G.CastTurn(e)
    local st = G.state[e.rec and e.rec.id]
    if st and st.entry == e then G.CountShow(st) end
end

-- A state row's glow (any row but an aura's): a plain frame of ours over the
-- bar, shown while its row holds (Bars\AD_ResColors.lua judges it, e.crRows).
function G.SlotRow(st, e, k, look, row)
    local host = st.row[k]
    if not look then
        if host then
            G.Unpaint(host)
            host:Hide()
            host._adRow = nil
        end
        return
    end
    if not host then
        host = CreateFrame("Frame", nil, e.shell)
        host:EnableMouse(false)
        host:Hide()
        st.row[k] = host
    end
    if host:GetParent() ~= e.shell then host:SetParent(e.shell) end
    host:SetFrameLevel((st.base or 1) + Bars.LADDER.glow)
    local gm = G.Geom(e, look)
    G.Place(host, e.shell, gm)
    G.Paint(host, look, gm)
    host._adRow, host._adCombat = row, look.combat
    G.RowShow(st, k)
end

function G.RowShow(st, k)
    local host = st.row[k]
    if not host then return end
    local e = st.entry
    -- _adRow is the row's place in the list; a row left out for another power has none
    local CRm = Bars.ResColor
    local rr = CRm and CRm.Built(e, host._adRow)
    local hid = rr ~= nil and rr.hidden == true
    local want = (rr ~= nil and (rr.hold == true or hid)) and (not host._adCombat or G.ForCombat())
    want = want and true or false
    if want ~= (host:IsShown() == true) then
        host:SetShown(want)
        if want then G.Wake(host) end
    end
    G.RowAlpha(host, e, rr, want and hid)
end

-- A row that reads secret keeps its glow shown and takes the client's alpha
-- (1 where the row holds, Bars\AD_ResColors.lua CR.HiddenAlpha); any other
-- row's glow is back at full alpha.
function G.RowAlpha(host, e, rr, hid)
    if hid then
        local CRm = Bars.ResColor
        local a = CRm and CRm.HiddenAlpha(e, rr)
        if a ~= nil then host:SetAlpha(a) else host:SetAlpha(0) end
        host._adHid = true
    elseif host._adHid then
        host._adHid = nil
        host:SetAlpha(1)
    end
end

-- The rows' word that a row's state moved: its glow follows.
function G.RowsHeld(e)
    local st = G.state[e.rec and e.rec.id]
    if not (st and st.entry == e) then return end
    for k in pairs(st.row) do G.RowShow(st, k) end
end

-- Every power tick while a row with a glow reads secret: those glows take
-- the client's alpha again (ResourceRefresh).
function G.RowsAlpha(e)
    local st = G.state[e.rec and e.rec.id]
    if not (st and st.entry == e) then return end
    local CRm = Bars.ResColor
    for _, host in pairs(st.row) do
        if host._adHid and host:IsShown() then
            G.RowAlpha(host, e, CRm and CRm.Built(e, host._adRow), true)
        end
    end
end

-- The live pass, at the end of every EnsureBar (and a pips bar's resize).
function G.Styled(e)
    if e.isPreview then return end
    local rec = e.rec
    local id = rec.id
    local st = G.state[id]
    local any = false
    if G.KINDS[rec.barKind] then
        for k = 1, G.All() do
            if G.On(rec, k) then any = true end
        end
    end
    local zero = G.WantsZero(e)
    if not (any or zero or st) then return end
    st = st or State(id)
    st.id, st.rec, st.entry = id, rec, e
    -- the size this pass lays, which G.Relayout compares against
    st.w, st.h = G.BarSize(e)
    if not st.anchor then
        st.anchor = CreateFrame("Frame", nil, UIParent)
        st.anchor:EnableMouse(false)
    end
    if st.anchorShell ~= e.shell then
        st.anchorShell = e.shell
        st.anchor:ClearAllPoints()
        st.anchor:SetPoint("TOPLEFT", e.shell.box or e.shell, "TOPLEFT", 0, 0)
        st.anchor:SetPoint("BOTTOMRIGHT", e.shell.box or e.shell, "BOTTOMRIGHT", 0, 0)
    end
    local lvl = e.shell.fill:GetFrameLevel()
    st.base = (type(lvl) == "number") and lvl or 1
    st.strata = e.shell:GetFrameStrata()
    st.pending = nil
    local n = G.Count(rec)
    st.hasCd, st.combat = false, false
    -- a bar packed in an Aura Bar Group rides the game's aura groups: its glows ride them too
    -- (Drivers\AD_AuraBarRows.lua), and the ones with no spot there stay dark
    local ABR = NS.AuraBarRows
    for k = 1, G.All() do
        local kind = ((k <= n or G.Trig(k)) and G.On(rec, k)) and G.Kind(rec, k) or nil
        local look = kind and G.Look(rec, k) or nil
        if look and look.combat then st.combat = true end
        local gate = (e.chain and ABR) and ABR.GlowGate(rec, k, kind) or nil
        if e.chain then kind = nil end
        G.SlotCd(st, e, k, (kind == "cd") and look or nil)
        if kind == "cd" or gate == "cd" then st.hasCd = true end
        G.SlotCount(st, e, k, (kind == "cnt") and look or nil)
        G.SlotRow(st, e, k, (kind == "row") and look or nil, (kind == "row") and select(2, G.Row(rec, k)) or nil)
        G.SlotLane(st, e, k, "up", (kind == "up") and look or nil)
        G.SlotLane(st, e, k, "miss", (kind == "miss") and look or nil)
        G.SlotLane(st, e, k, "stk", (kind == "stk") and look or nil)
        if ABR then ABR.SlotGlow(st, e, k, gate, gate and look or nil) end
    end
    G.SlotZero(st, e, zero and not e.chain)
    G.SyncEvents()
    G.Visible(e)
end

-- The bar's size moved (a pips row laid itself, an anchor's match changed):
-- the glows are laid again by the same pass, only when the numbers differ.
function G.Relayout(e)
    local st = G.state[e.rec and e.rec.id]
    if not (st and st.entry == e) then return end
    local w, h = G.BarSize(e)
    if w ~= st.w or h ~= st.h then G.Styled(e) end
end

-- The layout engine's word that bar `id` took a new size from its anchor's
-- match (Engine.BarSize): the live glows follow at once, and Play on screen's
-- copy when it draws on that bar.
function G.Sized(id)
    local st = G.state[id]
    if st and st.entry then G.Relayout(st.entry) end
    local PV = Bars._PV
    local se = PV and PV.se
    if se and se.rec and se.rec.id == id then G.Preview(se) end
end

-- 12.1.0 shows an unfiltered aura on such a lane: it stays out.
function G.Blind(lane)
    if not NS.AuraEngine1210 then return false end
    local DA = NS.DriverAura
    local shape = G.LaneShape(lane)
    return DA ~= nil and DA.LaneBlindFor ~= nil and shape ~= nil
        and DA.LaneBlindFor(lane.unit, lane.harmful, shape) == true
end

-- The lanes hang off UIParent: they take the bar's shown alpha, the combat
-- gate and, on 12.1.0, the blind check through their own alpha. A shell hidden
-- by a flag that may be secret (e.shellGate and e.shellShow, Bars.Kit.ShellAlpha:
-- a castbar's casts that cannot be interrupted, its important casts) is copied
-- C-side, never read.
function G.Visible(e)
    if e.isPreview then return end
    local st = G.state[e.rec.id]
    if not (st and st.entry == e) then return end
    local a = 0
    local sh = e.shell
    if sh and sh:IsVisible() then
        a = sh:GetEffectiveAlpha() or 1
        if issecretvalue and issecretvalue(a) then
            -- the holder's alpha is ours and plain; the shell's own goes through the gate
            a = (e.holder and e.holder:GetEffectiveAlpha()) or 1
            if issecretvalue(a) then a = 1 end
        end
    end
    local gate, show = e.shellGate, e.shellShow
    local combatOK = G.ForCombat()
    -- a state row left out for another power: its lane stays made and filtered, unseen
    local CRm = e.crOff ~= nil and G.FromRows(e.rec) and Bars.ResColor or nil
    for _, kind in ipairs(G.LANE_KINDS) do
        for _, lane in pairs(st[kind]) do
            local la = a
            if not lane.on or (lane.combat and not combatOK) then la = 0 end
            if CRm and CRm.Off(e, select(2, G.Row(e.rec, lane.slot))) then la = 0 end
            local staged = lane.stage ~= nil
            if not staged and G.Blind(lane) then la = 0 end
            local f = lane.stage or lane.container
            -- a stage only shows or hides; its fade rides the host, or where
            -- the glow is in the game's button the container
            local onBtn = kind == "stk" or kind == "up"
            local fade = la
            if staged then
                if not onBtn and e.restHid then
                    lane.halpha = nil
                    lane.host:SetAlpha(Bars.Rest.Of(e, la))
                elseif not onBtn and lane.halpha ~= la then
                    lane.halpha = la
                    lane.host:SetAlpha(la)
                end
                la = (la > 0) and 1 or 0
            end
            if (gate ~= nil or show ~= nil) and la > 0 and f.SetAlphaFromBoolean then
                Bars.FadeBy(f, la, gate, nil, show)
                -- the next plain write must land
                lane.alpha = nil
            elseif e.restHid and not staged then
                lane.alpha = nil
                f:SetAlpha(Bars.Rest.Of(e, la))
            elseif lane.alpha ~= la then
                lane.alpha = la
                f:SetAlpha(la)
            end
            for _, l in ipairs(staged and G.Each(lane) or {}) do
                local ca = G.Blind(l) and 0 or 1
                if onBtn then ca = ca * fade end
                if onBtn and e.restHid then
                    l.calpha = nil
                    l.container:SetAlpha(Bars.Rest.Of(e, ca))
                elseif rawget(l, "calpha") ~= ca then
                    l.calpha = ca
                    l.container:SetAlpha(ca)
                end
            end
        end
    end
    for k in pairs(st.cd) do G.CdShow(st, k) end
    for k in pairs(st.row) do G.RowShow(st, k) end
    if e.kind == "cast" then G.CountShow(st) end
    if st.chain and NS.AuraBarRows then NS.AuraBarRows.GlowAlpha(st) end
end

-- The bar's cooldown states, from its two hidden cooldowns (CooldownPushState),
-- kept on the entry: the first push comes before the glows are laid.
function G.CooldownState(e, ready, rech, oncd)
    e.glowReady, e.glowRech, e.glowCd = ready == true, rech == true, oncd == true
    local st = G.state[e.rec.id]
    if not (st and st.hasCd and st.entry == e) then return end
    for k in pairs(st.cd) do G.CdShow(st, k) end
    if st.chain and NS.AuraBarRows then NS.AuraBarRows.GlowAlpha(st) end
end

-- A target, focus, pet or party swap (Drivers\AD_DriverAura.lua): its lanes re-judge.
function G.SyncUnit(unit)
    for _, st in pairs(G.state) do
        local hit = false
        for _, kind in ipairs(G.LANE_KINDS) do
            for _, lane in pairs(st[kind]) do
                for _, l in ipairs(G.Each(lane)) do
                    if l.unit == unit then hit = true end
                end
            end
        end
        if hit and st.entry then G.Visible(st.entry) end
    end
end

-- The bar left (unloaded, removed or rebuilt as another kind): its lanes
-- park and go dark, kept for its return.
function G.Release(e)
    local st = G.state[e.rec and e.rec.id]
    if not (st and st.entry == e) then return end
    st.entry, st.hasCd = nil, false
    if st.chain and NS.AuraBarRows then NS.AuraBarRows.ReleaseGlows(st) end
    for _, kind in ipairs(G.LANE_KINDS) do
        for _, lane in pairs(st[kind]) do
            lane.on = false
            G.Refilter(lane, true)
            -- kept in step, so the bar's return lights a staged lane's button again
            lane.alpha = 0
            for _, l in ipairs(G.Each(lane)) do
                l.calpha = 0
                l.container:SetAlpha(0)
            end
            if lane.stage then lane.stage:SetAlpha(0) end
            G.Hold(lane)
        end
    end
    for k, host in pairs(st.cd) do
        G.Unpaint(host)
        host:Hide()
        host._adWhen = nil
        -- a spell watch goes with the bar: no events left behind for it
        G.Unwatch(st, k)
    end
    for _, host in pairs(st.row) do
        G.Unpaint(host)
        host:Hide()
        host._adRow = nil
    end
    for k in pairs(st.cnt) do G.SlotCount(st, e, k, nil) end
    G.SyncEvents()
end

-- Events: combat edges only while a glow waits for combat, a filter edit
-- waits it out, or a lane waits for auras to be plain again.
local function EachLive(fn)
    for _, st in pairs(G.state) do
        if st.entry then fn(st) end
    end
end

function G.Settle()
    for lane, parked in pairs(G.queue) do G.Refilter(lane, parked) end
    EachLive(function(st)
        if st.pending and not K.AuraSecretNow() then
            st.pending = nil
            G.Styled(st.entry)
        end
    end)
    G.SyncEvents()
end

function G.SyncEvents()
    local combat, pending = next(G.queue) ~= nil, false
    EachLive(function(st)
        if st.combat then combat = true end
        if st.pending then pending = true end
    end)
    if combat or pending then
        if not G.armed then
            G.armed = true
            G.inCombat = InCombatLockdown() and true or false
            Events.On("PLAYER_REGEN_DISABLED", "adbarglow", function()
                G.inCombat = true
                EachLive(function(st) G.Visible(st.entry) end)
            end)
            Events.On("PLAYER_REGEN_ENABLED", "adbarglow", function()
                G.inCombat = false
                G.Settle()
                EachLive(function(st) if st.entry then G.Visible(st.entry) end end)
            end)
        end
    elseif G.armed then
        G.armed = false
        Events.Off("PLAYER_REGEN_DISABLED", "adbarglow")
        Events.Off("PLAYER_REGEN_ENABLED", "adbarglow")
    end
    if pending and not G.pewArmed then
        G.pewArmed = true
        Events.On("PLAYER_ENTERING_WORLD", "adbarglow", function() G.Settle() end)
    elseif not pending and G.pewArmed then
        G.pewArmed = false
        Events.Off("PLAYER_ENTERING_WORLD", "adbarglow")
    end
end

-- The visibility pass (conditions -> alpha) repaints after every change.
Events.OnMessage("AD_VISIBILITY", "adbarglow", function()
    for _, st in pairs(G.state) do
        if st.entry then G.Visible(st.entry) end
    end
end)

-- Follow my rank (Forever): a rank learned sends a glow's ids again when they
-- changed. Next frame, after the aura driver has forgotten the old ranks.
Events.On("SPELLS_CHANGED", "adbarglow_rank", function()
    if NS.IsForever ~= true or next(G.state) == nil then return end
    Events.Coalesce("adbarglow_rank", function()
        EachLive(function(st)
            for _, kind in ipairs(G.LANE_KINDS) do
                for _, lane in pairs(st[kind]) do
                    if lane.on then G.Refilter(lane, false) end
                end
            end
        end)
        G.SyncEvents()
    end)
end)

-- The editor preview: every switched-on glow, drawn plain around the
-- preview bar while the Glows sub-tab is open (G.PreviewOpen, set by
-- UI\AD_BarGlowOptions.lua). It never touches an engine lane.
function G.Preview(e)
    local open = G.PreviewOpen ~= nil and G.PreviewOpen() == true
    local rec = e.rec
    e.pvGlow = e.pvGlow or {}
    local lvl = e.shell.fill:GetFrameLevel()
    lvl = (type(lvl) == "number") and lvl or 1
    -- a bar whose glows are its rows shows the glow of the row its table has open
    -- (both named by the row's place in the list), unless it is for another power
    local rows = rec and G.FromRows(rec)
    local CRm = Bars.ResColor
    local sel = rows and CRm and CRm.PreviewRow(rec)
    -- a trigger's own (Stacks, Time left, Important cast) while its Glow is the open effect
    local trig = rec and G.PreviewTrig and G.PreviewTrig(rec) or nil
    for k = 1, G.All() do
        local host = e.pvGlow[k]
        local what = G.Trig(k)
        local show = open
        if what then show = what == trig end
        local look = (show and rec and G.On(rec, k) and G.Kind(rec, k)) and G.Look(rec, k) or nil
        if look and rows and (select(2, G.Row(rec, k)) ~= sel or CRm.Off(e, sel)) then look = nil end
        if look then
            if not host then
                host = CreateFrame("Frame", nil, e.shell)
                host:EnableMouse(false)
                e.pvGlow[k] = host
            end
            if host:GetParent() ~= e.shell then host:SetParent(e.shell) end
            host:SetFrameLevel(lvl + Bars.LADDER.glow)
            local gm = G.Geom(e, look)
            G.Place(host, e.shell, gm)
            G.Paint(host, look, gm)
            host:Show()
            G.Wake(host)
        elseif host then
            G.Unpaint(host)
            host:Hide()
        end
    end
end

function G.PreviewPark(e)
    for _, host in pairs(e.pvGlow or {}) do
        G.Unpaint(host)
        host:Hide()
    end
end

-- the Glows sub-tab opened or closed: the preview follows at once
function G.PreviewSync()
    local PV = Bars._PV
    if not PV then return end
    if PV.e then G.Preview(PV.e) end
    if PV.se then G.Preview(PV.se) end
end
