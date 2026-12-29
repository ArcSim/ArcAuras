-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_ExtAuraTrig: an icon's triggers on an aura (Core\AD_ExtTriggers.lua).
-- An aura reads secret in combat, so nothing is read: the game's own aura
-- button, shown exactly while the aura is up, carries each look. A trigger
-- slot gets up to three lanes, each a container of ours on the trigger's unit
-- holding the aura's IDs (one buff slot, one debuff slot):
--   top  its glow: on the button while Active; on its layer, which the button
--        clears, while Missing
--   art  its grey out and tint: a copy of the art on the button while Active;
--        on its layer, which the button clears, while Missing
--   cut  an Active opacity: on the stage the icon's own look rides
--        (Drivers\AD_DriverAura.lua), the button clears the look (at 0) or
--        its art and lays a copy at the opacity
-- Lanes are kept once made (engine frames cannot go) and parked when unused.
-- Called from AD_DriverCooldown's Attach and Detach, and AD_Init's prebuild.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("ExtAuraTrig") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store = NS.Store
local Events = NS.Events

local XA = {}
NS.ExtAuraTrig = XA

-- Rungs over the holder: the art layer between its art and its swipe, the
-- glow layer over the swipe; inside a layer, its glow, then the buttons over
-- every piece they clear.
XA.ART_AT, XA.TOP_AT = 1, 6
XA.GLOW, XA.BUTTON = 1, 5
-- the cut over the icon's stage: at 0 over every piece of it, else between
-- its art and its swipe (Factory.CHARGE_LOW: the swipe goes up a rung)
XA.CUT_WHOLE = 122
-- how far an eraser reaches past its button: the layer or stage holds this
-- icon's pieces alone
XA.REACH = 400
XA.PARTS = { "top", "art", "cut" }
XA.FILTERS = { { tag = "h", filter = "HELPFUL", harmful = false }, { tag = "d", filter = "HARMFUL", harmful = true } }

XA.attached = {}   -- [iconId] = { rec, frame }
XA.lanes = {}      -- [iconId] = { [slot] = { [part .. ":" .. unit] = lane } }, kept
XA.inCombat = InCombatLockdown() and true or false
XA.inLoad = false

local WHITE = { 1, 1, 1, 1 }

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function AurasSecret()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local v = C_Secrets.ShouldAurasBeSecret()
    if not Plain(v) then return true end
    return v == true
end

local function EditMode()
    local E = NS.LayoutEngine
    return E ~= nil and E.IsEditMode ~= nil and E.IsEditMode() == true
end

local function R(rec, k, part) return Store.Resolve(rec, "states", "xt" .. k .. part) end

-- What slot k asks of each lane: { top, art, cut } as booleans, or nil.
function XA.Wants(rec, k)
    local XT = NS.ExtTriggers
    if not (XT and XT.Kind(rec, k) == "aura" and XT.TakesAura(rec)) then return nil end
    local active = XT.AuraState(rec, k) == "active"
    local cut = active and R(rec, k, "AlphaOn") == true
    local look = R(rec, k, "Desaturate") == true or R(rec, k, "TintEnabled") == true
    -- a glow another trigger can hide may be drawn by Drivers\AD_GlowOrder.lua instead
    local GO = NS.GlowOrder
    return { top = R(rec, k, "Glow") == true and not (GO and GO.Owns(rec, k)), art = look and not cut, cut = cut }
end

local function Slots(rec)
    local XT = NS.ExtTriggers
    local out = {}
    if not XT then return out end
    for _, k in ipairs(XT.Order(rec)) do
        if XT.Kind(rec, k) == "aura" then out[#out + 1] = k end
    end
    return out
end

-- The icon's look rides its stage for an Active opacity (DriverAura stages it whole).
function XA.WantsCut(rec)
    if not (rec and rec.type == "icon") then return false end
    for _, k in ipairs(Slots(rec)) do
        local w = XA.Wants(rec, k)
        if w and w.cut then return true end
    end
    return false
end

-- An Active opacity between 0 and 1 lays a copy of the art under the swipe,
-- so the swipe goes up a rung (Factory.ChargeCopyOn).
local function CutAlpha(rec, k)
    local a = tonumber(R(rec, k, "Alpha")) or 0
    if a < 0 then a = 0 elseif a > 1 then a = 1 end
    return a
end
function XA.CopyOn(rec)
    if EditMode() then return false end
    for _, k in ipairs(Slots(rec)) do
        local w = XA.Wants(rec, k)
        if w and w.cut and CutAlpha(rec, k) > 0 then return true end
    end
    return false
end

-- Building

local function IDMap(ids)
    local m = {}
    for _, id in ipairs(ids or {}) do m[id] = true end
    if next(m) == nil then m[0] = true end
    return m
end

local function CanBuild()
    if XA.inLoad then return true end
    return not (XA.inCombat or InCombatLockdown() or AurasSecret())
end

local function Eraser(b)
    local t = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetColorTexture(0, 0, 0, 0)
    t:SetBlendMode("DISABLE")
    t:Hide()
    return t
end

local function HolderSize(f)
    local h = f and f:GetHeight()
    if type(h) ~= "number" or not Plain(h) or h <= 0 then h = 36 end
    local w = f and f:GetWidth()
    if type(w) ~= "number" or not Plain(w) or w <= 0 then w = h end
    return w, h
end

-- the icon's art on a texture: its picture, crop, padding and shape
local function PaintCopy(t, host, rec, f, kS)
    local Factory = NS.Factory
    local pad = (Store.Resolve(rec, "appearance", "padding") or 0) * kS
    t:SetTexture(Factory.GetTexture(rec))
    if Factory.BoxTexCoords then t:SetTexCoord(Factory.BoxTexCoords(rec, f, pad)) end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", host, "TOPLEFT", pad, -pad)
    t:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -pad, pad)
    if Factory.ShapeTex then Factory.ShapeTex(t, Factory.MaskOf(rec)) end
    t:SetShown(Store.Resolve(rec, "appearance", "forceHideIcon") ~= true)
    return pad
end

-- the trigger's grey and tint on a copy, at alpha a (vertex alpha is its alpha)
local function LookCopy(t, rec, k, a)
    t:SetDesaturated(R(rec, k, "Desaturate") == true)
    local tc = R(rec, k, "TintEnabled") == true and R(rec, k, "TintColor") or WHITE
    if type(tc) ~= "table" then tc = WHITE end
    t:SetVertexColor(tc[1] or 1, tc[2] or 1, tc[3] or 1, a)
end

-- The holder's Active dim, which the copies wear as the holder's art does.
local function ShownAlpha(f)
    local a = f and (f._adShownAlpha or f._adStateAlpha) or 1
    if type(a) ~= "number" or not Plain(a) then a = 1 end
    return a
end

local function GlowSrc(k) return { sec = "states", pre = "xt" .. k, key = "xa" .. k } end

-- One button dressed for its lane: written at its birth and while it can be.
local function StyleButton(lane, b)
    local DA = NS.DriverAura
    if not (b and DA and DA.IsAccessible and DA.IsAccessible(b)) then
        lane.stylePending = true
        return false
    end
    local a = XA.attached[lane.id]
    local rec = (a and a.rec) or Store.Get(lane.id)
    local f = a and a.frame
    if not rec then return false end
    local k, part = lane.k, lane.part
    local w, h = HolderSize(f)
    local kS = h / 36
    local active = NS.ExtTriggers.AuraState(rec, k) == "active"
    b:EnableMouse(false)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", lane.parent, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", lane.parent, "BOTTOMRIGHT", 0, 0)
    b:SetFrameStrata(lane.parent:GetFrameStrata())
    local e = b._adXaErase or Eraser(b)
    b._adXaErase = e
    local R0 = XA.REACH
    if part == "cut" then
        local L = f and f:GetFrameLevel()
        if type(L) ~= "number" or not Plain(L) then L = lane.parent:GetFrameLevel() end
        local ca = CutAlpha(rec, k)
        local low = NS.Factory.CHARGE_LOW and NS.Factory.CHARGE_LOW.cut or 2
        b:SetFrameLevel(L + (ca > 0 and low or XA.CUT_WHOLE))
        e:ClearAllPoints()
        if ca > 0 then
            -- the art cleared, its copy at the opacity over the spot
            local pad = (Store.Resolve(rec, "appearance", "padding") or 0) * kS
            e:SetPoint("TOPLEFT", b, "TOPLEFT", pad, -pad)
            e:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -pad, pad)
            local c = b._adXaCopy or b:CreateTexture(nil, "ARTWORK")
            b._adXaCopy = c
            PaintCopy(c, b, rec, f, kS)
            LookCopy(c, rec, k, ca * ShownAlpha(f))
        else
            e:SetPoint("TOPLEFT", b, "TOPLEFT", -R0, R0)
            e:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", R0, -R0)
            if b._adXaCopy then b._adXaCopy:Hide() end
        end
        e:Show()
        return true
    end
    b:SetFrameLevel(lane.level or (lane.parent:GetFrameLevel() + XA.BUTTON))
    -- what it was dressed for: a layer lights only while every button matches
    -- its trigger (an eraser outside a held picture paints black)
    b._adXaMode = active and "active" or "missing"
    if active then
        e:Hide()
    else
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", b, "TOPLEFT", -R0, R0)
        e:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", R0, -R0)
        e:Show()
    end
    -- drawn in a flattened layer, its glow blends (Factory.GlowBlend)
    b._adFlat = true
    if part == "top" then
        NS.Factory.SetAuraButtonGlow(b, rec, active and R(rec, k, "Glow") == true, w, h, ShownAlpha(f),
            nil, nil, nil, GlowSrc(k))
    elseif part == "art" then
        local c = b._adXaCopy
        if active then
            c = c or b:CreateTexture(nil, "ARTWORK")
            b._adXaCopy = c
            PaintCopy(c, b, rec, f, kS)
            LookCopy(c, rec, k, ShownAlpha(f))
        elseif c then
            c:Hide()
        end
    end
    lane.stylePending = nil
    return true
end

-- A lane: a container on the trigger's unit, born on its parent (its own
-- layer, the icon's stage for a cut, or `into` for an Active glow over an
-- aura on the icon's stage), a buff and a debuff slot on the aura's IDs, both
-- off until lit.
local function BuildLane(rec, k, part, unit, ids, into)
    local DA = NS.DriverAura
    if not (DA and DA.CreateIconContainer and DA.FilterSig and DA.EraserAvailable and DA.EraserAvailable()) then
        return nil
    end
    if not CanBuild() then return nil end
    local parent, stage
    if into then
        parent = into
    elseif part == "cut" then
        parent = DA.XCutPrep and DA.XCutPrep(rec)
        if not parent then return nil end
    else
        stage = CreateFrame("Frame", nil, UIParent)
        stage:SetSize(1, 1)
        stage:SetPoint("TOP", UIParent, "TOP", 0, -80)
        stage:SetFlattensRenderLayers(true)
        -- hidden until in use; its glows draw in it (Factory.GlowBlend)
        stage:Hide()
        stage:SetAlpha(0)
        stage._adFlat = true
        parent = stage
    end
    local c = DA.CreateIconContainer(unit, parent)
    if not c then
        if stage then stage:Hide() end
        return nil
    end
    local lane = { id = rec.id, k = k, part = part, unit = unit, parent = parent, stage = stage,
        container = c, keys = {}, buttons = {}, lit = {}, inStage = into ~= nil }
    local map = IDMap(ids)
    lane.sig = DA.FilterSig(map)
    for _, F in ipairs(XA.FILTERS) do
        local key = "adxa" .. tostring(rec.id) .. "_" .. k .. part .. "_" .. unit .. F.tag
        lane.keys[#lane.keys + 1] = { key = key, harmful = F.harmful }
        c:AddAuraSlot(key, F.filter, {
            maxFrameCount = 1,
            initializeFrame = function(b)
                b:EnableMouse(false)
                lane.buttons[key] = b
                StyleButton(lane, b)
            end,
            candidateFilters = { includeSpellIDs = map },
        })
        DA.SlotOn(c, key, false)
        lane.lit[key] = false
    end
    return lane
end

-- The slots on the aura's IDs; parked on the never-matching id. A filter
-- equal to the last one sent is never sent again: each send restarts the slot.
local function Aim(lane, ids)
    local map = IDMap(ids)
    local sig = NS.DriverAura.FilterSig(map)
    if lane.sig == sig then
        lane.aimPending = nil
        return
    end
    if XA.inCombat or InCombatLockdown() then
        lane.aimPending = ids or false
        return
    end
    lane.sig, lane.aimPending = sig, nil
    for _, s in ipairs(lane.keys) do
        lane.container:SetAuraSlotCandidateFilters(s.key, { includeSpellIDs = map })
    end
end

-- Its slots listen only while it can show something (a slot switch is legal in combat).
-- ids as a set: a target or focus slot side-parks on them (DriverAura.SlotOn).
local function Light(lane, on, ids)
    local DA = NS.DriverAura
    local map = ids and IDMap(ids) or nil
    for _, s in ipairs(lane.keys) do
        if lane.lit[s.key] ~= (on == true) or on then
            DA.SlotOn(lane.container, s.key, on == true, s.harmful, map, lane.unit)
            lane.lit[s.key] = on == true
        end
    end
end

local function StyleLane(lane)
    local any = false
    for _, b in pairs(lane.buttons) do
        if StyleButton(lane, b) then any = true end
    end
    return any
end

-- Its own layer on the holder, `at` rungs over it.
local function Stand(lane, f, at)
    local st = lane.stage
    if not st then return end
    st:ClearAllPoints()
    st:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    st:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    st:SetFrameStrata(f:GetFrameStrata())
    if NS.LayoutEngine and NS.LayoutEngine.FollowScale then NS.LayoutEngine.FollowScale(st, f) end
    local lvl = f:GetFrameLevel()
    if type(lvl) ~= "number" or not Plain(lvl) then lvl = 1 end
    st:SetFrameLevel(lvl + at)
end

-- A Missing look on its layer: the art's copy, or the glow under the buttons.
local function PaintLayer(lane, rec, f, missing)
    local st = lane.stage
    local k = lane.k
    local w, h = HolderSize(f)
    local kS = h / 36
    if lane.part == "art" then
        local t = lane.cover
        if missing then
            t = t or st:CreateTexture(nil, "ARTWORK")
            lane.cover = t
            PaintCopy(t, st, rec, f, kS)
            LookCopy(t, rec, k, ShownAlpha(f))
        elseif t then
            t:Hide()
        end
    elseif lane.part == "top" then
        local face = lane.face
        if not face and missing then
            face = CreateFrame("Frame", nil, st)
            face:SetAllPoints(st)
            face:EnableMouse(false)
            face._adFlat = true
            lane.face = face
        end
        if face then
            face:SetFrameLevel(st:GetFrameLevel() + XA.GLOW)
            NS.Factory.SetAuraButtonGlow(face, rec, missing and R(rec, k, "Glow") == true, w, h, ShownAlpha(f),
                nil, st:GetFrameLevel() + XA.GLOW, nil, GlowSrc(k))
        end
    end
end

local function LanesOf(id, k)
    local L = XA.lanes[id]
    if not L then
        L = {}
        XA.lanes[id] = L
    end
    local S = L[k]
    if not S then
        S = {}
        L[k] = S
    end
    return S
end

local function Park(lane)
    Light(lane, false)
    if lane.stage then
        lane.stage:SetAlpha(0)
        lane.stage:Hide()
        NS.Factory.HoldPicture(lane.stage, false)
        if lane.face then NS.Factory.SetAuraButtonGlow(lane.face, Store.Get(lane.id) or {}, false) end
    end
    lane.on = false
end

-- Running

-- An Active glow over an aura on the icon's stage goes in that stage, under
-- the aura's texts (DriverAura.XGlowStage): its inner frame and button level.
local function GlowInto(rec, k, part)
    if part ~= "top" or NS.ExtTriggers.AuraState(rec, k) ~= "active" then return nil end
    local DA = NS.DriverAura
    if not (DA and DA.XGlowStage) then return nil end
    return DA.XGlowStage(rec)
end

-- One slot's lanes: built, aimed, dressed and lit as it asks.
local function SyncSlot(a, k, w)
    local rec, f = a.rec, a.frame
    local XT = NS.ExtTriggers
    local unit = XT.Unit(rec, k)
    local ids = XT.AuraIDs(rec, k)
    local missing = XT.AuraState(rec, k) == "missing"
    local S = LanesOf(rec.id, k)
    local DA = NS.DriverAura
    local ea = f:GetEffectiveAlpha()
    if type(ea) ~= "number" or not Plain(ea) then ea = 1 end
    local vis = f:IsVisible() == true
    local hush = NS.Factory.Hushed(f, "xt" .. k)
    local kept = {}
    for _, part in ipairs(XA.PARTS) do
        local shown = vis and not (hush and part == "top")
        if w and w[part] and ids then
            local key = part .. ":" .. unit
            local into, intoLvl = GlowInto(rec, k, part)
            local lane
            if into then
                local ik = "topin:" .. unit
                lane = S[ik]
                if not lane then
                    lane = BuildLane(rec, k, part, unit, ids, into)
                    S[ik] = lane
                end
                -- not built yet (combat): its own layer meanwhile, if it has one
                if lane then key = ik else a.buildPending = true end
            end
            lane = lane or S[key]
            if not lane and not into then
                lane = BuildLane(rec, k, part, unit, ids)
                S[key] = lane
                if not lane then a.buildPending = true end
            end
            if lane then
                kept[key] = true
                Aim(lane, ids)
                if lane.inStage then
                    -- the stage's level follows its holder: the button follows at the next restyle
                    if lane.level ~= intoLvl then
                        lane.level = intoLvl
                        lane.stylePending = true
                    end
                    if a.restyle or lane.stylePending then StyleLane(lane) end
                    Light(lane, shown, ids)
                    lane.on = shown
                elseif part == "cut" then
                    local _, st, holds = DA.XCutStage(rec)
                    if a.restyle or lane.stylePending then StyleLane(lane) end
                    -- its eraser shows only inside the stage's picture
                    local on = shown and holds == true and not EditMode() and lane.parent == (st and st._adDim)
                    Light(lane, on, ids)
                    lane.on = on
                else
                    Stand(lane, f, part == "art" and XA.ART_AT or (XA.TOP_AT + NS.Factory.Rise(rec)))
                    if a.restyle or lane.stylePending then StyleLane(lane) end
                    PaintLayer(lane, rec, f, missing)
                    -- a Missing look's layer clears it inside its own picture
                    local pic = true
                    if missing then
                        NS.Factory.HoldPicture(lane.stage, shown)
                        pic = NS.Factory.HoldsPicture(lane.stage)
                    else
                        NS.Factory.HoldPicture(lane.stage, false)
                    end
                    local want = missing and "missing" or "active"
                    local dressed = true
                    for _, b in pairs(lane.buttons) do
                        if b._adXaMode ~= want then dressed = false end
                    end
                    local on = shown and pic and dressed
                    lane.stage:SetShown(on)
                    lane.stage:SetAlpha(on and ea or 0)
                    Light(lane, on, ids)
                    lane.on = on
                end
            end
        end
    end
    for key, lane in pairs(S) do
        if not kept[key] and lane.on ~= false then Park(lane) end
        if not kept[key] then Aim(lane, nil) end
    end
end

function XA.Sync(a)
    local rec = a.rec
    local seen = {}
    for _, k in ipairs(Slots(rec)) do
        seen[k] = true
        SyncSlot(a, k, XA.Wants(rec, k))
    end
    for k, S in pairs(XA.lanes[rec.id] or {}) do
        if not seen[k] then
            for _, lane in pairs(S) do
                if lane.on ~= false then Park(lane) end
                Aim(lane, nil)
            end
        end
    end
    a.restyle = nil
end

-- A hidden holder hides its layers; shown again, they take its fade back.
local function HookHolder(f)
    if f._adXAHooked then return end
    f._adXAHooked = true
    local function sync(self)
        local a = XA.attached[self._adRecId]
        if a and a.frame == self then XA.Sync(a) end
    end
    f:HookScript("OnHide", sync)
    f:HookScript("OnShow", sync)
end

local function Any(rec)
    return #Slots(rec) > 0
end

function XA.OnEvent(ev)
    if ev == "PLAYER_REGEN_DISABLED" then
        XA.inCombat = true
        return
    end
    XA.inCombat = false
    -- what waited on combat or secrecy: builds, filters, buttons
    for id, L in pairs(XA.lanes) do
        if not XA.attached[id] then
            for _, S in pairs(L) do
                for _, lane in pairs(S) do
                    if lane.aimPending ~= nil then Aim(lane, lane.aimPending or nil) end
                end
            end
        end
    end
    for _, a in pairs(XA.attached) do
        a.restyle = true
        a.buildPending = nil
        XA.Sync(a)
    end
end

function XA.EnsureEvents()
    if XA.live then return end
    XA.live = true
    Events.On("PLAYER_REGEN_DISABLED", "adextaura", XA.OnEvent)
    Events.On("PLAYER_REGEN_ENABLED", "adextaura", XA.OnEvent)
    Events.On("PLAYER_ENTERING_WORLD", "adextaura", XA.OnEvent)
    if not XA.heard then
        XA.heard = true
        -- a group, layout or condition fade reaches the layers
        Events.OnMessage("AD_VISIBILITY", "adextaura", function()
            for _, a in pairs(XA.attached) do XA.Sync(a) end
        end)
    end
end

-- shared with the glows' order (Drivers\AD_GlowOrder.lua)
function XA.IDMap(ids) return IDMap(ids) end
XA.CanBuild, XA.HolderSize, XA.Aim = CanBuild, HolderSize, Aim
XA.Plain, XA.ShownAlpha = Plain, ShownAlpha

-- Every (re)style of an icon that takes triggers lands here, after its own
-- driver attached (its stage made, its look staged).
function XA.Attach(rec, f)
    local DA = NS.DriverAura
    local XT = NS.ExtTriggers
    if not (rec and f and XT and DA and XT.TakesAura(rec)) then return end
    local had = XA.attached[rec.id] ~= nil or XA.lanes[rec.id] ~= nil
    if not Any(rec) and not had then return end
    -- the stage the icon's look rides for a cut, or back home
    if DA.SyncCut then DA.SyncCut(rec, f) end
    if not Any(rec) then
        XA.Detach(rec.id)
        return
    end
    local a = XA.attached[rec.id] or {}
    XA.attached[rec.id] = a
    a.rec, a.frame = rec, f
    a.restyle = true
    XA.EnsureEvents()
    HookHolder(f)
    XA.Sync(a)
end

-- Released or detached: every lane parked, before the stage gives its picture back.
function XA.Detach(id)
    XA.attached[id] = nil
    for _, S in pairs(XA.lanes[id] or {}) do
        for _, lane in pairs(S) do
            if lane.on ~= false then Park(lane) end
        end
    end
    if next(XA.attached) or not XA.live then return end
    XA.live = false
    Events.Off("PLAYER_REGEN_DISABLED", "adextaura")
    Events.Off("PLAYER_REGEN_ENABLED", "adextaura")
    Events.Off("PLAYER_ENTERING_WORLD", "adextaura")
end

-- Load-window prebuild (AD_Init, after the aura driver's): every saved icon
-- with an aura trigger that can load here gets its lanes made parked, legal
-- even on a reload into combat or an instance.
function XA.PreBuild()
    local XT = NS.ExtTriggers
    local DA = NS.DriverAura
    if not (XT and DA and DA.IsAvailable and DA.IsAvailable() and Store.EachRecord) then return end
    XA.inLoad = true
    Store.EachRecord(function(id, rec)
        if rec.type == "icon" and XT.TakesAura(rec) and not Store.NeverLoadsHere(rec) then
            for _, k in ipairs(Slots(rec)) do
                local w = XA.Wants(rec, k)
                local ids = XT.AuraIDs(rec, k)
                if w and ids then
                    local S = LanesOf(id, k)
                    local unit = XT.Unit(rec, k)
                    for _, part in ipairs(XA.PARTS) do
                        local into = w[part] and GlowInto(rec, k, part)
                        local key = (into and "topin" or part) .. ":" .. unit
                        if w[part] and not S[key] then S[key] = BuildLane(rec, k, part, unit, ids, into or nil) end
                    end
                end
            end
        end
    end)
    XA.inLoad = false
end
