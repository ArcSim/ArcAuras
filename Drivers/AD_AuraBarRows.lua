-- AD_AuraBarRows: the Aura Bar Group in play. With Close gaps on, each member aura bar is drawn
-- on the buttons of aura groups in containers of its own (one per colour layer), chained like a
-- Dynamic aura group's pieces, so a bar whose aura is down takes no room, in combat too.
-- A segmented bar keeps one container: its segments share the one button (ABR.Cells).
-- With the options open, or Close gaps off, the group lays its bars out as a Bar Group does.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("AuraBarRows") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames
local Store = NS.Store

local ABR = {}
NS.AuraBarRows = ABR
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function AR() return NS.DriverAuraRows end
local function Engine() return NS.LayoutEngine end

-- the chain pieces need the game's aura groups and the Dynamic rows' chaining
function ABR.Available()
    local ar = AR()
    return ar ~= nil and ar.Shape ~= nil and ar.Step ~= nil
        and AnchorUtil ~= nil and AnchorUtil.FlowLayoutAxis ~= nil
end

-- The Aura Bar Group a bar sits in, if any.
function ABR.GroupOf(rec)
    local g = rec and rec.type == "bar" and Store.BarGroupOf(rec.id)
    return (g and g.groupKind == "aurabar") and g or nil
end

-- An aura bar in an Aura Bar Group that closes its gaps: it packs whenever the options are shut.
function ABR.Packs(rec)
    if not (rec and rec.barKind == "aura" and ABR.Available()) then return false end
    local g = ABR.GroupOf(rec)
    return g ~= nil and Store.Resolve(g, "barStack", "closeGaps") == true
end

-- Whether an aura bar is drawn on chain pieces now: it packs, and the options are shut.
function ABR.On(rec)
    if not ABR.Packs(rec) then return false end
    local E = Engine()
    return not (E and E.IsEditMode and E.IsEditMode())
end

local function Shape(rec)
    local E = Engine()
    local g = ABR.GroupOf(rec)
    local w, h = E.BarSize(rec)
    local sp = E.Snap and E.Snap(Store.Resolve(g, "barStack", "spacing") or 0, g) or 0
    local grow = Store.Resolve(g, "barStack", "grow") or "down"
    local center = Store.Resolve(g, "barStack", "align") == "center"
    return w, h, sp, grow, center
end

-- What a chain composition is built with: a change builds a new one.
function ABR.Sig(rec)
    local w, h, sp, grow, center = Shape(rec)
    return "chain:" .. w .. ":" .. h .. ":" .. sp .. ":" .. grow .. (center and ":c" or "")
end

-- The proxy: the one container the aura bar runtime (Bars\AD_Bars.lua AuraBarEnsure) builds on,
-- speaking the slot calls it makes. Each slot becomes a container of its own with one aura
-- group of one button the size of the bar; the layers after the first sit on the first's corner.
local P = {}
P.__index = P

function ABR.Proxy(entry)
    local w, h, sp, grow, center = Shape(entry.rec)
    return setmetatable({ entry = entry, cs = {}, pieces = {}, byKey = {}, copies = {}, extra = {}, w = w, h = h,
        sx = sp, sy = sp, grow = grow, center = center, unit = "player", enabled = true, shown = false,
        _adChain = true }, P)
end

function P.SetSize() end
function P.SetPoint() end
function P.ClearAllPoints() end

-- every container the proxy made, the copy and the glow pieces included
local function All(px)
    local out = {}
    for _, c in ipairs(px.cs) do out[#out + 1] = c end
    for _, q in ipairs(px.copies) do out[#out + 1] = q.c end
    for _, c in ipairs(px.extra) do out[#out + 1] = c end
    return out
end

function P:SetUnit(u)
    self.unit = u
    for _, c in ipairs(All(self)) do c:SetUnit(u) end
end

function P:SetEnabled(v)
    self.enabled = v and true or false
    for _, c in ipairs(All(self)) do c:SetEnabled(self.enabled) end
end

function P:Show()
    self.shown = true
    for _, c in ipairs(All(self)) do c:Show() end
end

function P:Hide()
    self.shown = false
    for _, c in ipairs(All(self)) do c:Hide() end
end

function P:IsShown() return self.shown end

-- the bar's own pieces only: the copy draws nothing
function P:SetAlpha(a)
    for _, c in ipairs(self.cs) do c:SetAlpha(a) end
end

function P:UpdateAllAuras()
    for _, c in ipairs(All(self)) do
        if type(c.UpdateAllAuras) == "function" then c:UpdateAllAuras() end
    end
end

-- the slot's filters go to every container that slot made
function P:SetAuraSlotCandidateFilters(k, f)
    if k == self.key0 then self.cf0 = f end
    local key = AR().KEY
    for _, c in ipairs(self.byKey[k] or {}) do c:SetAuraGroupCandidateFilters(key, f) end
end

function P:NewContainer(filter, cf, init, copy)
    if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    local c = CreateFrame("AuraContainer", nil, copy and UIParent or self.entry.shell, "CustomAuraContainerTemplate")
    if not c or type(c.AddAuraGroup) ~= "function" then
        if c then c:Hide() end
        return nil
    end
    c:SetSize(1, 1)
    c:SetUnit(self.unit)
    c:SetEnabled(self.enabled)
    c:EnableMouse(false)
    if self.shown then c:Show() else c:Hide() end
    local px = self
    c:AddAuraGroup(AR().KEY, filter, {
        maxFrameCount = 1,
        candidateFilters = cf,
        initializeFrame = function(b)
            b:SetSize(px.w, px.h)
            b:EnableMouse(false)
            if init then init(b) end
        end,
        layout = { elementSpacing = 0, lineSpacing = 0, groupSpacing = 0, groupLineSpacing = 0 },
    })
    return c
end

function P:AddAuraSlot(k, filter, opts)
    local ar = AR()
    local c = self:NewContainer(filter, opts and opts.candidateFilters, opts and opts.initializeFrame)
    if not c then return end
    local piece = { c = c }
    self.cs[#self.cs + 1] = c
    self.pieces[#self.pieces + 1] = piece
    self.byKey[k] = { c }
    ar.Shape(piece, self.w, self.h, self.sx, self.sy, self.grow)
    if #self.pieces == 1 then
        -- a glow piece is born on the base slot's aura (P:AddGlow)
        self.key0, self.filter0, self.cf0 = k, filter, opts and opts.candidateFilters
        -- somewhere until the group lays its chain (ABR.Lay)
        c:SetPoint("TOPLEFT", self.entry.shell, "TOPLEFT", 0, 0)
        -- a centred line measures itself on a half-scale copy that draws nothing
        if self.center then
            local q = self:NewContainer(filter, opts and opts.candidateFilters, nil, true)
            if q then
                self.copies[#self.copies + 1] = { c = q, copy = true }
                self.byKey[k][2] = q
            end
        end
    else
        local corner = ar.CORNER[self.grow]
        c:SetPoint(corner, self.cs[1], corner)
    end
end

-- A glow piece: a container on the bar's own aura, on its base piece's corner, its one button
-- the bar's size. It shows exactly while the bar does; its own opacity carries the glow's
-- condition (a container's opacity is ours to set in combat). Not one of the bar's layers:
-- the bar's opacity never reaches it, its filters do.
function P:AddGlow(init)
    if not (self.key0 and self.cs[1]) then return nil end
    local c = self:NewContainer(self.filter0, self.cf0, init)
    if not c then return nil end
    c:SetAlpha(0)
    local ar = AR()
    local piece = { c = c, glow = true }
    self.pieces[#self.pieces + 1] = piece
    self.extra[#self.extra + 1] = c
    local list = self.byKey[self.key0]
    list[#list + 1] = c
    ar.Shape(piece, self.w, self.h, self.sx, self.sy, self.grow)
    local corner = ar.CORNER[self.grow]
    c:SetPoint(corner, self.cs[1], corner)
    return c
end

-- A mirror of the shell's geometry on a chain button: every piece of the bar the runtime builds
-- anchors here, so it moves with the button the game places.
function ABR.Geo(entry, b)
    local g = b._adGeo
    if g then return g end
    local CF = CreateFrame
    g = CF("Frame", nil, b)
    g:SetAllPoints(b)
    g.fill = CF("Frame", nil, g)
    NS.Bars.AnchorFill(g.fill, g, entry.fillInset or 0, entry.fillTrim)
    g.box = CF("Frame", nil, g)
    NS.Bars.PlaceBox(g, entry.fillTrim)
    g.overlay = CF("Frame", nil, g)
    g.overlay:SetAllPoints(g)
    local sh = entry.shell
    if sh and sh.overlay then g.overlay:SetFrameLevel(sh.overlay:GetFrameLevel()) end
    g.layers = {}
    b._adGeo = g
    return g
end

-- Segments on a packed bar. One container per segment would wake once per segment on every aura
-- change, so they share the bar's own: a hidden bar follows the stacks, and each segment is
-- uncovered by a mask hung on its end. A stack moves that end by more than the bar's width, so
-- segment i's mark passes the whole bar when stack i comes, with an eighth of it clear both ways.
ABR.STEP = 1.25

-- the hidden bar; px = the bar's proxy (its size), n = its segments
function ABR.Drive(bar, geo, px, n)
    bar:SetPoint("TOPLEFT", geo, "TOPLEFT", 0, 0)
    bar:SetSize(px.w * ABR.STEP * n, px.h)
    bar:SetStatusBarColor(1, 1, 1, 0)
end

-- One record per segment, styled and laid like the layers of a bar that does not pack. Made in
-- the button's init window, before its bar (s.bar) is handed to the game.
function ABR.Cells(s, px, plan, base)
    local Bars, geo, b, out = NS.Bars, s.geo, s.button, {}
    local w = px.w
    local reach = w * ABR.STEP * (#plan + 1)
    for i, L in ipairs(plan) do
        local f = Bars.CreateFrame(L.ring and "Frame" or "StatusBar", nil, b)
        f:SetFrameLevel(base + Bars.AuraRung(plan, i))
        local m = f:CreateMaskTexture()
        m:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
        m:SetSize(reach, math.max(reach, px.h * 4))
        m:SetPoint("RIGHT", s.tex, "RIGHT", w * (1 + (ABR.STEP - 1) / 2 - ABR.STEP * i), 0)
        local c = { i = i, button = b, geo = geo }
        local t
        if L.ring then
            -- an arc spans the ring (RG.StyleLayer), its bar stays the hidden one
            t = f:CreateTexture(nil, "ARTWORK")
            t:SetAllPoints(geo.fill)
            c.bar, c.tex, c.texApplied, c.arc, c.arcMask = s.bar, s.tex, WHITE, t, m
        else
            f:SetMinMaxValues(0, 1)
            f:SetStatusBarTexture(WHITE)
            f:SetValue(1)
            t = f:GetStatusBarTexture()
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            c.bar, c.tex, c.mask, c.cell = f, t, m, true
        end
        t:AddMaskTexture(m)
        out[i] = c
    end
    return out
end

-- segment i's cell on a chain button's mirror, where the cells' layout put it on the shell
function ABR.CellAt(e, geo, i)
    local p = e.pips[i]
    geo.cells = geo.cells or {}
    local c = geo.cells[i]
    if not c then
        c = CreateFrame("Frame", nil, geo)
        geo.cells[i] = c
    end
    c:ClearAllPoints()
    c:SetSize(p.w, p.h)
    c:SetPoint(p.pt, geo.fill, p.pt, p.ox, p.oy)
    return c
end

-- each straight segment inside its own cell's border (the arcs of a ring span it)
function ABR.LayCells(e, slots)
    local th = e.cellDress and e.cellDress.th or 0
    for _, s in ipairs(slots) do
        if s.cell and e.pips and e.pips[s.i] and e.pips[s.i].pt then
            local c = ABR.CellAt(e, s.geo, s.i)
            s.bar:ClearAllPoints()
            s.bar:SetPoint("TOPLEFT", c, "TOPLEFT", th, -th)
            s.bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -th, th)
        end
    end
end

-- A composition stands: its group lays the chain again.
function ABR.Built(entry)
    local g = ABR.GroupOf(entry.rec)
    if g and NS.BarGroups and NS.BarGroups.Mark then NS.BarGroups.Mark(g) end
end

-- the colour layers sit on the base piece's corner, in the way it grows now
local function Follow(ar, e, dir, grid)
    local px = e.px
    local corner = ar.CORNER[dir]
    for j = 2, #px.pieces do
        local L = px.pieces[j]
        ar.Shape(L, e.w, e.h, grid.sx, grid.sy, dir)
        L.c:ClearAllPoints()
        L.c:SetPoint(corner, e.p.c, corner)
    end
end

local function Step(ar, e, a, dir, cell, grid)
    a = ar.Step(e.p, nil, nil, a, dir, cell, e, grid)
    Follow(ar, e, dir, grid)
    return a
end

-- the half-scale copies, chained back across the line from `a`; their far end, or nil when a
-- bar has no copy (its composition was built before Center was picked)
local function CopyLine(ar, gf, list, grid, dir, a, horizontal)
    local E = Engine()
    for i = #list, 1, -1 do
        local e = list[i]
        local q = e.px.copies[1]
        if not q then return nil end
        if E and E.FollowScale then E.FollowScale(q.c, gf, ar.COPY_SCALE) else q.c:SetScale(ar.COPY_SCALE) end
        a = ar.Step(q, nil, nil, a, dir, horizontal and (e.w + grid.sx) or (e.h + grid.sy), e, grid)
    end
    return a
end

-- The group's chain from its frame: in screen order, packed toward the side Grow and Alignment
-- name, Center from the far end of its half-scale copy (the Dynamic rows' way).
function ABR.Lay(group, gf)
    local ar = AR()
    local Bars = NS.Bars
    if not (ar and gf and Bars and Bars.EntryOf) then return end
    local list = {}
    for _, rec in ipairs(Store.BarsOf(group)) do
        local e = Bars.EntryOf(rec.id)
        local px = e and e.auraSub and e.auraSub.container
        if px and px._adChain and px.pieces[1] then
            list[#list + 1] = { p = px.pieces[1], px = px, w = px.w, h = px.h, rec = rec }
        end
    end
    local n = #list
    if n == 0 then return end
    local E = Engine()
    local R = function(f) return Store.Resolve(group, "barStack", f) end
    local grow = R("grow") or "down"
    local vertical = grow == "down" or grow == "up"
    local reversed = grow == "up" or grow == "left"
    local screen = list
    if reversed then
        screen = {}
        for i = n, 1, -1 do screen[#screen + 1] = list[i] end
    end
    local sp = E.Snap and E.Snap(R("spacing") or 0, group) or 0
    local pad = E.Snap and E.Snap(R("padding") or 0, group) or 0
    local grid = { sx = sp, sy = sp, pad = pad, k = group, boxW = gf:GetWidth() or 0, boxH = gf:GetHeight() or 0 }
    local align = R("align") or "start"
    local side
    if align == "center" then
        side = "center"
    elseif (align == "start") ~= reversed then
        side = vertical and "top" or "left"
    else
        side = vertical and "bottom" or "right"
    end
    if vertical then
        if side == "bottom" then
            local a = { f = gf, pt = "BOTTOMLEFT", x = pad, y = pad }
            for i = n, 1, -1 do a = Step(ar, screen[i], a, "up", screen[i].h + sp, grid) end
            return
        end
        local a
        if side == "center" then
            if n == 1 then
                local e = screen[1]
                local y0 = ar.FloorPx((grid.boxH - e.h) / 2, group)
                ar.Shape(e.p, e.w, e.h, sp, sp, "down")
                e.p.c:ClearAllPoints()
                e.p.c:SetPoint("TOPLEFT", gf, "TOPLEFT", pad, -y0)
                Follow(ar, e, "down", grid)
                return
            end
            local c = CopyLine(ar, gf, screen, grid, "up", { f = gf, pt = "LEFT", x = pad / ar.COPY_SCALE, y = 0 }, false)
            if c then
                a = { f = c.f, pt = c.pt, x = c.x * ar.COPY_SCALE, y = c.y * ar.COPY_SCALE - sp / 2 + ar.Lean(group) }
            end
        end
        a = a or { f = gf, pt = "TOPLEFT", x = pad, y = -pad }
        for _, e in ipairs(screen) do a = Step(ar, e, a, "down", e.h + sp, grid) end
        return
    end
    if side == "right" then
        local a = { f = gf, pt = "TOPRIGHT", x = -pad, y = -pad }
        for i = n, 1, -1 do a = Step(ar, screen[i], a, "left", screen[i].w + sp, grid) end
        return
    end
    local a
    if side == "center" then
        if n == 1 then
            local e = screen[1]
            local x0 = ar.FloorPx((grid.boxW - e.w) / 2, group)
            ar.Shape(e.p, e.w, e.h, sp, sp, "right")
            e.p.c:ClearAllPoints()
            e.p.c:SetPoint("TOPLEFT", gf, "TOPLEFT", x0, -pad)
            Follow(ar, e, "right", grid)
            return
        end
        local c = CopyLine(ar, gf, screen, grid, "left", { f = gf, pt = "TOP", x = 0, y = -pad / ar.COPY_SCALE }, true)
        if c then
            a = { f = c.f, pt = c.pt, x = c.x * ar.COPY_SCALE + sp / 2 - ar.Lean(group), y = c.y * ar.COPY_SCALE }
        end
    end
    a = a or { f = gf, pt = "TOPLEFT", x = pad, y = -pad }
    for _, e in ipairs(screen) do a = Step(ar, e, a, "right", e.w + sp, grid) end
end

-- Glows on a packed bar. Only what can show exactly while the bar shows follows it: a glow on
-- the bar's own aura, and a cooldown-state glow (its states gate the glow piece's opacity).
-- A glow on another aura, while an aura is missing, or the stack "0" has no spot on a packed
-- bar: those stay dark while it packs.
function ABR.GlowGate(rec, k, kind)
    local G = NS.Bars.Glow
    if kind == "cd" then return "cd" end
    if kind == "up" and G and G.AuraOwn(rec, k) then return "up" end
    return nil
end

local function CanMake()
    local DA = NS.DriverAura
    if not (DA and DA.IsAvailable and DA.IsAvailable() == true) then return false end
    return not (NS.Bars.Kit.AuraSecretNow() and not NS.Bars.loadWindow)
end

local function Unwatch(lane)
    local DC = NS.DriverCooldown
    if lane._adWatch and DC and DC.UnwatchSpell then DC.UnwatchSpell(lane._adWatch) end
    lane._adWatch = nil
end

-- dark for good: switched off, or its bar was built anew (a new base piece)
local function Drop(st, k)
    local lane = st.chain and st.chain[k]
    if not lane then return end
    Unwatch(lane)
    lane.container:SetAlpha(0)
    lane.container:Hide()
    st.chain[k] = nil
end

function ABR.SlotGlow(st, e, k, gate, look)
    local G = NS.Bars.Glow
    st.chain = st.chain or {}
    local px = e.auraSub and e.auraSub.container
    if not (px and px._adChain) then px = nil end
    local lane = st.chain[k]
    -- another time left is another piece (Bars\AD_BarGlow.lua G.SlotLane)
    if lane and (not look or lane.px ~= px or lane.look.frac ~= look.frac) then
        Drop(st, k)
        lane = nil
    end
    if not (look and px) then return end
    if not lane then
        if not CanMake() then
            st.pending = true
            return
        end
        lane = { slot = k, kind = "up", st = st, px = px, look = look, gm = G.Geom(e, look) }
        local c = px:AddGlow(function(b)
            b:EnableMouse(false)
            lane.frame = b
            G.LevelButton(lane, b)
            local host = CreateFrame("Frame", nil, b)
            host:EnableMouse(false)
            lane.host = host
            G.PaintUp(lane)
        end)
        if not c then
            st.pending = true
            return
        end
        lane.container = c
        st.chain[k] = lane
    end
    lane.gate, lane.look, lane.gm = gate, look, G.Geom(e, look)
    lane._adWhen, lane._adCombat = look.when, look.combat
    -- a cooldown-state glow reads the bar's own states, or a watch on its spell
    Unwatch(lane)
    lane._adOwn = nil
    if gate == "cd" then
        local own, sid, follow = G.CdSpell(e.rec, k)
        local DC = NS.DriverCooldown
        if own then
            lane._adOwn = true
        elseif sid and DC and DC.WatchSpell then
            local key = "adbarglowchain:" .. tostring(st.id) .. ":" .. k
            local id = st.id
            DC.WatchSpell(key, sid, follow, function()
                local s = G.state[id]
                if s and s.entry then ABR.GlowAlpha(s) end
            end)
            lane._adWatch = key
        end
    end
    local b = lane.frame
    local DA = NS.DriverAura
    if b and DA.IsAccessible(b) then
        G.LevelButton(lane, b)
        G.PaintUp(lane)
    elseif b then
        st.pending = true
    end
end

-- each glow piece's opacity: on, its combat gate, and a cooldown glow's state (the bar's own
-- opacity reaches it through the shell it hangs from)
function ABR.GlowAlpha(st)
    local G = NS.Bars.Glow
    if not (st and st.chain and G) then return end
    local combatOK = G.ForCombat()
    for _, lane in pairs(st.chain) do
        local want = lane.look ~= nil and st.entry ~= nil and not (lane._adCombat and not combatOK)
        if want and lane.gate == "cd" then
            local ready, rech, oncd = G.CdStates(st, lane)
            want = (lane._adWhen == "ready" and ready) or (lane._adWhen == "recharging" and rech)
                or (lane._adWhen == "cooldown" and oncd) or false
        end
        local a = want and 1 or 0
        if lane.alpha ~= a then
            lane.alpha = a
            lane.container:SetAlpha(a)
        end
    end
end

-- the bar left: its glow pieces go dark and stop watching
function ABR.ReleaseGlows(st)
    for k in pairs(st.chain or {}) do Drop(st, k) end
end
