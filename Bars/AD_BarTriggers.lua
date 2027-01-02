-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_BarTriggers: a bar's triggers on another spell or an aura, the icons'
-- numbered slots (Core\AD_ExtTriggers.lua, saved in the bar's states section).
-- Each has an opacity (a spell's only), a fill colour and a glow.
-- A spell's state is plain (the shared spell watches): its opacity goes into
-- the bar's one alpha writer (AD_Bars ApplyVisibility), its fill colour and
-- glow are frames of ours shown while it holds. A While trigger's conditions
-- are plain too: its fill colour the same way, its opacity the conditions'
-- fade (Core\AD_Conditions.lua), as Fade when's.
-- An aura is never read: its fill colour and glow ride lanes of the bar glows'
-- make (Bars\AD_BarGlow.lua G.MakeLane), the look on the game's button while
-- Active, on a layer the button clears while Missing.
-- A fill colour is the bar's texture in the trigger's colour over the fill's
-- rect, cut to the fill texture's reach, as a resource bar's colour rules are:
-- it follows the bar with no Lua per change. The top trigger sits highest.
-- AD_Bars calls Styled, Relayout, Visible, Release and Alpha at fixed points.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("BarTriggers") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
if not Bars then return end
local K = Bars.Kit
local Store = NS.Store
local Events = NS.Events

local BT = {}
Bars.Triggers = BT

BT.state = {}   -- [barId] = { id, entry, anchor, rect, mask, base, strata, up, miss, retired, gen, fill, glow }
BT.MASK = "Interface\\Buttons\\WHITE8X8"
-- how far past the bar a missing fill lane's eraser reaches
BT.REACH = 2
BT.WHATS = { "fill", "glow" }
BT.LANE_KINDS = { "up", "miss" }
BT.inCombat = InCombatLockdown() and true or false

local function XT() return NS.ExtTriggers end
local function G() return Bars.Glow end
local function R(rec, k, part) return Store.Resolve(rec, "states", "xt" .. k .. part) end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

-- the fill colour needs the bar's own single fill: not an aura bar (the
-- game draws its fill), a ring, cells or a charge bar's segments
function BT.FillOK(rec)
    if not rec or rec.barKind == "aura" then return false end
    if Bars.RingOn and Bars.RingOn(rec) then return false end
    local e = K.live and K.live[rec.id]
    if e and (e.pipsOn or e.isCharge) then return false end
    return true
end

-- What slot k asks for: { alpha, fill, glow } and its kind, or nil.
function BT.Wants(rec, k)
    local X = XT()
    local kind = X and X.Kind(rec, k)
    if not kind then return nil end
    if kind == "aura" and not X.TakesAura(rec) then return nil end
    -- a While trigger's opacity is the conditions' fade
    return {
        alpha = kind == "spell" and R(rec, k, "AlphaOn") == true,
        fill = R(rec, k, "FillOn") == true and BT.FillOK(rec),
        glow = R(rec, k, "Glow") == true,
    }, kind
end

-- the slots in use, top first; empty for a bar that takes none
local NONE = {}
local function Order(rec)
    local X = XT()
    if not (X and rec and X.Takes(rec)) then return NONE end
    return X.Order(rec)
end

-- A spell trigger's opacity: the highest one that holds and sets it, else 1.
function BT.Alpha(e)
    local rec = e and e.rec
    if not rec or e.isPreview then return 1 end
    local X = XT()
    for _, k in ipairs(Order(rec)) do
        if X.Kind(rec, k) == "spell" and R(rec, k, "AlphaOn") == true and X.Holds(nil, rec, k) == true then
            local a = tonumber(R(rec, k, "Alpha")) or 0
            if a < 0 then a = 0 elseif a > 1 then a = 1 end
            return a
        end
    end
    return 1
end

-- A bar wants lanes built in the login window: an aura trigger with a look.
function BT.WantsLanes(rec)
    for _, k in ipairs(Order(rec)) do
        local w, kind = BT.Wants(rec, k)
        if w and kind == "aura" and (w.fill or w.glow) then return true end
    end
    return false
end

local function State(id)
    local st = BT.state[id]
    if not st then
        st = { id = "bt" .. tostring(id), up = {}, miss = {}, retired = {}, gen = 0, fill = {}, glow = {} }
        BT.state[id] = st
    end
    return st
end

-- Our frames on UIParent the looks anchor to, re-pointed at the current
-- shell with no button write: the bar's rect, the fill's rect, the fill
-- texture's reach.
local function Followers(st, e)
    local sh = e.shell
    if not st.anchor then
        st.anchor = CreateFrame("Frame", nil, UIParent)
        st.rect = CreateFrame("Frame", nil, UIParent)
        st.mask = CreateFrame("Frame", nil, UIParent)
        for _, f in ipairs({ st.anchor, st.rect, st.mask }) do f:EnableMouse(false) end
    end
    if st.anchorOf ~= sh then
        st.anchorOf = sh
        st.anchor:ClearAllPoints()
        st.anchor:SetPoint("TOPLEFT", sh, "TOPLEFT", 0, 0)
        st.anchor:SetPoint("BOTTOMRIGHT", sh, "BOTTOMRIGHT", 0, 0)
    end
    if st.rectOf ~= sh.fill then
        st.rectOf = sh.fill
        st.rect:ClearAllPoints()
        st.rect:SetPoint("TOPLEFT", sh.fill, "TOPLEFT", 0, 0)
        st.rect:SetPoint("BOTTOMRIGHT", sh.fill, "BOTTOMRIGHT", 0, 0)
    end
    -- a texture swap hands the fill a new texture object
    if sh.fillTex and st.maskOf ~= sh.fillTex then
        st.maskOf = sh.fillTex
        st.mask:ClearAllPoints()
        st.mask:SetPoint("TOPLEFT", sh.fillTex, "TOPLEFT", 0, 0)
        st.mask:SetPoint("BOTTOMRIGHT", sh.fillTex, "BOTTOMRIGHT", 0, 0)
    end
end

-- a fill layer: the bar's texture over the fill's rect, cut to the fill's reach
local function MakeLayer(host, st)
    local L = {}
    L.tex = host:CreateTexture(nil, "ARTWORK")
    L.tex:SetPoint("TOPLEFT", st.rect, "TOPLEFT", 0, 0)
    L.tex:SetPoint("BOTTOMRIGHT", st.rect, "BOTTOMRIGHT", 0, 0)
    L.mask = host:CreateMaskTexture()
    L.mask:SetTexture(BT.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
    L.mask:SetPoint("TOPLEFT", st.mask, "TOPLEFT", 0, 0)
    L.mask:SetPoint("BOTTOMRIGHT", st.mask, "BOTTOMRIGHT", 0, 0)
    L.tex:AddMaskTexture(L.mask)
    return L
end

-- the look a fill layer wears: the bar's texture, turned as the fill turns
local function FillLook(rec, k)
    local standing = (K.R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local c = R(rec, k, "FillColor")
    if type(c) ~= "table" then c = { 0.85, 0.2, 0.2, 1 } end
    return { path = K.ResolveBarTexture(K.R(rec, "fill", "texture")),
        rot = standing and K.R(rec, "fill", "rotateTexture") == true, c = c }
end

local function PaintLayer(L, look)
    local c = look.c
    local sig = look.path .. (look.rot and ":r:" or ":l:") .. c[1] .. "," .. c[2] .. "," .. c[3] .. "," .. (c[4] or 1)
    if L.sig == sig then return end
    L.sig = sig
    L.tex:SetTexture(look.path)
    if look.rot then L.tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) else L.tex:SetTexCoord(0, 1, 0, 1) end
    L.tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
end

-- the glow's look, in the bar glows' shape
local function GlowLook(rec, k)
    local c = R(rec, k, "GlowColor")
    if type(c) ~= "table" then c = { 0.95, 0.95, 0.32, 1 } end
    return { style = (R(rec, k, "GlowType") == "autocast") and "autocast" or "pixel",
        r = c[1] or 1, g = c[2] or 1, b = c[3] or 1, a = c[4] or 1, combat = false,
        speed = 0.25, lines = 12, th = 2, len = 0, parts = 8, scale = 1, xo = 0, yo = 0 }
end

-- slot k's place over the fill: the top trigger highest, one more step up over
-- a look of the bar's kind that sits between them (st.lift)
local function FillRung(st, pos)
    local X = XT()
    return Bars.LADDER.rule + ((X and X.SLOTS or 6) - pos) + (pos <= (st.lift or 0) and 1 or 0)
end

-- A spell trigger's looks: our own frames, shown while it holds.

local function SpellFill(st, e, k, pos, look)
    local hosts = st.fill
    local h = hosts[k]
    if not look then
        if h then
            h._want = false
            h:Hide()
        end
        return
    end
    if not h then
        h = CreateFrame("Frame", nil, UIParent)
        h:EnableMouse(false)
        h:SetAllPoints(st.anchor)
        h.layer = MakeLayer(h, st)
        hosts[k] = h
    end
    if st.strata then h:SetFrameStrata(st.strata) end
    h:SetFrameLevel((st.base or 1) + FillRung(st, pos))
    PaintLayer(h.layer, look)
    h._want = true
end

local function SpellGlow(st, e, k, look)
    local Gm = G()
    local h = st.glow[k]
    if not look then
        if h then
            h._look = nil
            Gm.Unpaint(h)
            h:Hide()
        end
        return
    end
    if not h then
        h = CreateFrame("Frame", nil, UIParent)
        h:EnableMouse(false)
        st.glow[k] = h
    end
    if st.strata then h:SetFrameStrata(st.strata) end
    h:SetFrameLevel((st.base or 1) + Bars.LADDER.glow)
    local gm = Gm.Geom(e, look)
    Gm.Place(h, st.anchor, gm)
    h._look, h._gm = look, gm
end

-- An aura trigger's lanes, keyed "<k><f|g>" per aura type.

-- a fill lane's button: the layer on it (up), or the piece that covers the layer (miss)
local function WireFill(lane, b)
    local st = lane.st
    b:EnableMouse(false)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", st.anchor, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", st.anchor, "BOTTOMRIGHT", 0, 0)
    G().LevelButton(lane, b)
    if lane.kind == "miss" then
        local er = b:CreateTexture(nil, "BACKGROUND", nil, -8)
        er:SetColorTexture(0, 0, 0, 0)
        er:SetBlendMode("DISABLE")
        er:SetPoint("TOPLEFT", st.anchor, "TOPLEFT", -BT.REACH, BT.REACH)
        er:SetPoint("BOTTOMRIGHT", st.anchor, "BOTTOMRIGHT", BT.REACH, -BT.REACH)
        lane.cover = er
        return
    end
    lane.layer = MakeLayer(b, st)
    if lane.flook then PaintLayer(lane.layer, lane.flook) end
end

-- the aura's shape: its IDs on its unit, buff or debuff, any caster
local function Shape(rec, k, harmful)
    local X = XT()
    return { spellID = tonumber(R(rec, k, "Spell")) or 0, unit = X.Unit(rec, k),
        auraType = harmful and "debuff" or "buff" }
end

local function LaneKey(k, what, harmful) return tostring(k) .. ((what == "fill") and "f" or "g") .. (harmful and "d" or "b") end

-- One aura lane of `kind` for slot k's look `what`: made, kept in step, or parked.
local function SlotLane(st, e, k, pos, what, kind, harmful, on)
    local Gm = G()
    local key = LaneKey(k, what, harmful)
    local lane = st[kind][key]
    if not on then
        if lane and lane.on then
            lane.on = false
            Gm.Refilter(lane, true)
            Gm.Hold(lane)
        end
        return
    end
    local rec = e.rec
    local shape = Shape(rec, k, harmful)
    local unit = shape.unit
    if lane and lane.unit ~= unit then
        Gm.Retire(st, lane)
        lane = nil
    end
    local glook = (what == "glow") and GlowLook(rec, k) or nil
    local gm = glook and Gm.Geom(e, glook) or nil
    local flook = (what == "fill") and FillLook(rec, k) or nil
    local rung = (what == "fill") and (FillRung(st, pos) + ((kind == "miss") and 1 or 0)) or nil
    if not lane then
        local extra = { shape = shape, flook = flook, rung = rung }
        if what == "fill" then extra.wire = WireFill end
        lane = Gm.MakeLane(st, key, kind, shape, unit, harmful, glook, gm, extra)
        if not lane then
            st.pending = true
            return
        end
        -- a missing fill lane's layer: our own frames under its button
        if what == "fill" and kind == "miss" then lane.flayer = MakeLayer(lane.host, st) end
    end
    lane.shape, lane.look, lane.gm, lane.flook, lane.rung, lane.on = shape, glook, gm, flook, rung, true
    lane.slot = k
    Gm.Hold(lane)
    Gm.Refilter(lane, false)
    local DA = NS.DriverAura
    local b = lane.frame
    local LE = NS.LayoutEngine
    if LE and LE.FollowScale and (not b or DA.IsAccessible(b)) then
        LE.FollowScale(lane.stage or lane.container, e.shell)
    end
    if kind == "miss" then
        if what == "glow" then
            Gm.PaintMiss(lane)
        else
            local lvl = (st.base or 1) + FillRung(st, pos)
            if st.strata then lane.stage:SetFrameStrata(st.strata) end
            lane.stage:SetFrameLevel(lvl)
            lane.host:SetFrameLevel(lvl)
            PaintLayer(lane.flayer, flook)
        end
    end
    if b then
        if DA.IsAccessible(b) then
            Gm.LevelButton(lane, b)
            if kind == "up" and what == "glow" then Gm.PaintUp(lane) end
            if kind == "up" and what == "fill" and lane.layer then PaintLayer(lane.layer, flook) end
        else
            st.pending = true
        end
    end
end

-- The live pass, at the end of every EnsureBar.
function BT.Styled(e)
    if e.isPreview then return end
    local rec = e.rec
    local id = rec.id
    local order = Order(rec)
    local st = BT.state[id]
    if #order == 0 and not st then return end
    st = st or State(id)
    st.entry, st.rec = e, rec
    Followers(st, e)
    local lvl = e.shell.fill:GetFrameLevel()
    st.base = (type(lvl) == "number" and Plain(lvl)) and lvl or 1
    st.strata = e.shell:GetFrameStrata()
    st.pending = nil
    local KT = Bars.KINDS[rec.barKind]
    st.lift = KT and KT.FillLift and KT.FillLift(rec) or 0
    local X = XT()
    local seen = {}
    for pos, k in ipairs(order) do
        local w, kind = BT.Wants(rec, k)
        if w then
            seen[k] = true
            if kind == "spell" or kind == "while" then
                -- watched, so a turn repaints (Core\AD_ExtTriggers.lua)
                X.Holds(nil, rec, k)
                SpellFill(st, e, k, pos, w.fill and FillLook(rec, k) or nil)
                SpellGlow(st, e, k, w.glow and GlowLook(rec, k) or nil)
                for _, what in ipairs(BT.WHATS) do
                    for _, kd in ipairs(BT.LANE_KINDS) do
                        for _, hm in ipairs({ false, true }) do SlotLane(st, e, k, pos, what, kd, hm, false) end
                    end
                end
            else
                SpellFill(st, e, k, pos, nil)
                SpellGlow(st, e, k, nil)
                local up = X.AuraState(rec, k) == "active"
                for _, hm in ipairs({ false, true }) do
                    SlotLane(st, e, k, pos, "fill", "up", hm, up and w.fill)
                    SlotLane(st, e, k, pos, "fill", "miss", hm, (not up) and w.fill)
                    SlotLane(st, e, k, pos, "glow", "up", hm, up and w.glow)
                    SlotLane(st, e, k, pos, "glow", "miss", hm, (not up) and w.glow)
                end
            end
        end
    end
    -- slots gone: everything of theirs off
    for k = 1, (X and X.SLOTS or 6) do
        if not seen[k] then
            SpellFill(st, e, k, 0, nil)
            SpellGlow(st, e, k, nil)
            for _, what in ipairs(BT.WHATS) do
                for _, kd in ipairs(BT.LANE_KINDS) do
                    for _, hm in ipairs({ false, true }) do SlotLane(st, e, k, 0, what, kd, hm, false) end
                end
            end
        end
    end
    G().SyncEvents()
    BT.SyncEvents()
    BT.Visible(e)
end

-- The bar's size moved: the glows' geometry follows.
function BT.Relayout(e)
    local st = BT.state[e.rec and e.rec.id]
    if st and st.entry == e then BT.Styled(e) end
end

-- A spell trigger turned (its watch): the fill, glow and opacity follow.
function BT.Changed(id)
    local e = K.live and K.live[id]
    if not e then return end
    if Bars.ApplyVisibility then Bars.ApplyVisibility(e) else BT.Visible(e) end
end

-- The flags that hide the bar may be secret: a look of ours hides by them too.
local Fade = Bars.FadeBy

-- The bar's shown alpha onto every look of ours that hangs off UIParent; a
-- spell trigger's looks only while it holds.
function BT.Visible(e)
    if e.isPreview then return end
    local st = BT.state[e.rec.id]
    if not (st and st.entry == e) then return end
    local a = 0
    local sh = e.shell
    if sh and sh:IsVisible() then
        a = sh:GetEffectiveAlpha() or 1
        if not Plain(a) then
            a = (e.holder and e.holder:GetEffectiveAlpha()) or 1
            if not Plain(a) then a = 1 end
        end
    end
    local gate, show = e.shellGate, e.shellShow
    local X = XT()
    local rec = e.rec
    -- a fill color under another of the bar's own colors (a cast bar's) goes
    -- while that one shows, by a plain answer or its own flag
    local KT = Bars.KINDS and Bars.KINDS[e.kind]
    local Under = KT and KT.FillUnder
    for k, h in pairs(st.fill) do
        local kd = X.Kind(rec, k)
        local on = h._want and h.layer ~= nil and (kd == "spell" or kd == "while") and X.Holds(nil, rec, k) == true
            and R(rec, k, "FillOn") == true
        local under, flag, imp
        if Under then under, flag, imp = Under(e, X.Key(k)) end
        h:SetShown(on and a > 0 and not under)
        if gate ~= nil then flag = gate end
        Fade(h, a, flag, imp, show)
    end
    for k, h in pairs(st.glow) do
        local kd = X.Kind(rec, k)
        local on = h._look ~= nil and (kd == "spell" or kd == "while") and R(rec, k, "Glow") == true
            and X.Holds(nil, rec, k) == true and a > 0
        if on then
            h:Show()
            Fade(h, a, gate, nil, show)
            G().Paint(h, h._look, h._gm)
            G().Wake(h)
        else
            G().Unpaint(h)
            h:Hide()
        end
    end
    for _, kind in ipairs(BT.LANE_KINDS) do
        for _, lane in pairs(st[kind]) do
            local la, lg, imp = lane.on and a or 0, gate, nil
            if Under and lane.flook then
                local under, flag, over = Under(e, X.Key(lane.slot))
                if under then la = 0 end
                if lg == nil then lg = flag end
                imp = over
            end
            local f = (kind == "up") and lane.container or lane.stage
            if kind ~= "up" then
                if lane.halpha ~= la then
                    lane.halpha = la
                    lane.host:SetAlpha(la)
                end
                la = (la > 0) and 1 or 0
            end
            if (lg ~= nil or imp ~= nil or show ~= nil) and la > 0 and f.SetAlphaFromBoolean then
                Fade(f, la, lg, imp, show)
                lane.alpha = nil
            elseif lane.alpha ~= la then
                lane.alpha = la
                f:SetAlpha(la)
            end
        end
    end
end

-- The bar left: everything of ours parks and goes dark, kept for its return;
-- the spell watches go with it.
function BT.Release(e)
    local st = BT.state[e.rec and e.rec.id]
    if not (st and st.entry == e) then return end
    st.entry = nil
    local Gm = G()
    for _, kind in ipairs(BT.LANE_KINDS) do
        for _, lane in pairs(st[kind]) do
            lane.on = false
            Gm.Refilter(lane, true)
            lane.alpha = 0
            lane.container:SetAlpha(0)
            if lane.stage then lane.stage:SetAlpha(0) end
            Gm.Hold(lane)
        end
    end
    for _, h in pairs(st.fill) do h:Hide() end
    for _, h in pairs(st.glow) do
        Gm.Unpaint(h)
        h:Hide()
    end
    local X = XT()
    if X and X.Drop then X.Drop(e.rec.id) end
    Gm.SyncEvents()
    BT.SyncEvents()
end

-- Events: a lane waiting for auras to be plain, or a button to be written,
-- builds or dresses at the next settle edge.
function BT.Settle()
    for _, st in pairs(BT.state) do
        if st.pending and st.entry and not K.AuraSecretNow() then
            st.pending = nil
            BT.Styled(st.entry)
        end
    end
    BT.SyncEvents()
end

function BT.SyncEvents()
    local pending = false
    for _, st in pairs(BT.state) do
        if st.pending and st.entry then pending = true end
    end
    if pending and not BT.armed then
        BT.armed = true
        Events.On("PLAYER_REGEN_ENABLED", "adbartrig", BT.Settle)
        Events.On("PLAYER_ENTERING_WORLD", "adbartrig", BT.Settle)
    elseif not pending and BT.armed then
        BT.armed = false
        Events.Off("PLAYER_REGEN_ENABLED", "adbartrig")
        Events.Off("PLAYER_ENTERING_WORLD", "adbartrig")
    end
end

-- The visibility pass repaints after every change.
Events.OnMessage("AD_VISIBILITY", "adbartrig", function()
    for _, st in pairs(BT.state) do
        if st.entry then BT.Visible(st.entry) end
    end
end)
