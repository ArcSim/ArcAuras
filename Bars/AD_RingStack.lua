-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- AD_RingStack: a bar drawn as a ring (Bars.Ring): one round fill, or an arc per stack,
-- charge or point.
-- Owns the arcs: their angles, the colour layers of an aura ring, the segments' own
-- background and border, a charge bar's arcs and countdown, a resource bar's points,
-- the tick marks. Bars\AD_Bars.lua styles the ring and builds the game's buttons.
-- An aura's count is never read: the game fills every live arc, or the hidden bar whose
-- edge uncovers a still one.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("RingStack") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Bars = NS.Bars
local Schema = NS.Schema
local function R(rec, section, field) return NS.Store.Resolve(rec, section, field) end

local RG = {}
Bars.Ring = RG

local WHITE = "Interface\\Buttons\\WHITE8x8"
local BASE = { 0.247, 0.788, 0.949, 1 }
-- arcs that meet share this much of a turn, so no seam shows
RG.HAIR = 0.003
-- a segment keeps at least this share of its place, whatever the gap and border
RG.MIN_ARC = 0.2
-- a mask's reach: over any ring, up to the edge that cuts it
RG.REACH = 8000

-- Where a ring starts, as the game counts it: a share of the turn, clockwise
-- from the bottom.
function RG.Start(rec)
    return (((tonumber(R(rec, "fill", "ringStart")) or 0) + 180) % 360) / 360
end

-- The end offset that leaves an arc this long. It counts from the arc's start,
-- and the game's own value draws the whole turn: 0 means what is cut off, 1
-- what is left on. Asked once, from a texture of ours.
function RG.EndOf(len)
    if RG.whole == nil then
        local t = CreateFrame("Frame"):CreateTexture()
        t:SetTexture(Bars.RING_ART.medium)
        t:SetRadialProgressBarPercent(1)
        RG.whole = t:GetRadialProgressBarEndOffset() == 1 and 1 or 0
    end
    len = math.max(0, math.min(1, len))
    return RG.whole == 1 and len or 1 - len
end

-- An arc's length. A whole turn is the game's own value: written only over a
-- shorter one.
function RG.Length(tex, len)
    if not (tex and tex.SetRadialProgressBarEndOffset) then return end
    if len >= 1 and not tex._adArcLen then return end
    if tex._adArcLen == len then return end
    tex._adArcLen = len
    tex:SetRadialProgressBarEndOffset(RG.EndOf(len))
end

-- A still arc from a to b, shares of the turn along the way the ring runs.
function RG.Still(t, rec, a, b, art)
    art = art or Bars.RingArt(rec)
    if t._adArt ~= art then
        t._adArt = art
        t:SetTexture(art)
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    local from = RG.Start(rec)
    -- drawn clockwise either way: a ring that runs back starts at its far end
    if R(rec, "fill", "ringDir") == "ccw" then from = from - b else from = from + a end
    t:SetRadialProgressBarStartOffset(from % 1)
    t:SetRadialProgressBarReverse(false)
    t:SetRadialProgressBarFeather(0)
    RG.Length(t, b - a)
    t:SetRadialProgressBarPercent(1)
end

-- A live arc: a bar whose own fill runs from a to b of the turn. Its value
-- fills that arc, whatever its length.
function RG.Live(bar, rec, a, b)
    local art = Bars.RingArt(rec)
    if bar._adRingArt ~= art then
        bar._adRingArt = art
        bar:SetStatusBarTexture(art)
        local t = bar:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    bar:SetOrientation("HORIZONTAL")
    bar:SetReverseFill(false)
    bar:SetRotatesTexture(false)
    local t = bar:GetStatusBarTexture()
    Bars.DressRing(bar, t, rec, true)
    if t.SetRadialProgressBarStartOffset then
        t:SetRadialProgressBarStartOffset((RG.Start(rec) + (R(rec, "fill", "ringDir") == "ccw" and -a or a)) % 1)
    end
    RG.Length(t, b - a)
    return t
end

-- Back to a straight bar or a plain texture: true when it was an arc, so the
-- caller gives it its own picture again. The next arc writes its length anew.
function RG.Flat(f)
    if not (f and (f._adRingArt or f._adArt)) then return false end
    if f._adRingArt then
        local t = f:GetStatusBarTexture()
        Bars.DressRing(f, t, nil, false)
        f._adRingArt, t._adArcLen = nil, -1
    else
        if f.ClearRadialProgressBar then f:ClearRadialProgressBar() end
        f._adArt, f._adArcLen = nil, -1
    end
    return true
end

-- Part i of n with gap shares between two of them, half before and half after.
function RG.Part(i, n, gap)
    if n <= 1 then return 0, 1 end
    return (i - 1) / n + gap / 2, i / n - gap / 2
end

-- A box at a place of the turn, in the middle of the ring's band and as wide as
-- it, in whole pixels: where a text of one arc stands.
function RG.Mid(f, entry, at)
    local rec = entry.rec
    local w, h = RG.Box(entry)
    local px = Bars.StripPx(entry.shell, 1)
    local k = Bars.RING_RATIO[R(rec, "fill", "ringThick")] or Bars.RING_RATIO.medium
    local turn = (tonumber(R(rec, "fill", "ringStart")) or 0) / 360
        + (R(rec, "fill", "ringDir") == "ccw" and -at or at)
    local mid = (1 + k) / 2 * 127 / 128
    local size = math.max(px, math.floor(math.min(w, h) / 2 * (1 - k) / px + 0.5) * px)
    local x = w / 2 * (1 + mid * math.sin(turn * 2 * math.pi)) - size / 2
    local y = h / 2 * (1 - mid * math.cos(turn * 2 * math.pi)) - size / 2
    f:ClearAllPoints()
    f:SetSize(size, size)
    f:SetPoint("TOPLEFT", entry.shell.fill, "TOPLEFT", math.floor(x / px + 0.5) * px, -math.floor(y / px + 0.5) * px)
end

-- Segments

-- a ring split into a segment per stack
function RG.CellsOn(entry)
    local rec = entry.rec
    if not Bars.RingOn(rec) then return false end
    if entry.kind == "resource" then return R(rec, "resource", "style") == "pips" end
    if entry.mode ~= "stack" or R(rec, "stacklook", "style") ~= "segmented" then return false end
    if entry.kind == "timer" then return true end
    if entry.kind ~= "aura" or NS.AuraAppWindow ~= true then return false end
    return (tonumber(Bars.MaxStacksFor(rec)) or 5) <= Bars.SEG_MAX
end

function RG.Count(entry)
    local n
    if entry.kind == "resource" then n = Bars.PointCount(entry)
    else n = entry.kind == "timer" and entry.cellCount or Bars.MaxStacksFor(entry.rec) end
    return math.max(1, math.min(Bars.SEG_MAX, math.floor(tonumber(n) or 1)))
end

-- the ring's size inside its border, from the settings
function RG.Box(entry)
    local rec = entry.rec
    local LE, w, h = NS.LayoutEngine, nil, nil
    if LE and LE.BarSize then w, h = LE.BarSize(rec, entry.holder) end
    local sc = R(rec, "size", "scale") or 1
    w = w or (R(rec, "size", "width") or 100) * sc
    h = h or (R(rec, "size", "height") or 100) * sc
    local inset = 2 * (entry.fillInset or 0)
    return math.max(1, w - inset), math.max(1, h - inset)
end

-- the share of a turn a length takes along the middle of the ring's band
function RG.Share(entry, len)
    local w, h = RG.Box(entry)
    local k = Bars.RING_RATIO[R(entry.rec, "fill", "ringThick")] or Bars.RING_RATIO.medium
    local r = math.min(w, h) / 2 * (1 + k) / 2
    return len / (2 * math.pi * math.max(1, r))
end

-- Segment i of n: where it runs from and to, and its border's share at each
-- end. The gap lies half before and half after it, so the ring's start sits in
-- the middle of one; a gap under 0 makes neighbours overlap.
function RG.Span(entry, i, n)
    if n <= 1 then return 0, 1, 0 end
    local room = 1 / n
    local gap
    if entry.kind == "resource" then gap = tonumber(R(entry.rec, "resource", "pipSpacing")) or 4
    else gap = tonumber(R(entry.rec, "stacklook", "segGap")) or 2 end
    gap = gap * Bars.StripPx(entry.shell, 1)
    gap = math.max(-room, math.min(RG.Share(entry, gap), room * (1 - RG.MIN_ARC)))
    local edge = 0
    if entry.ringRim then
        edge = math.min(RG.Share(entry, entry.ringRim.px), (room - gap) * (1 - RG.MIN_ARC) / 2)
    end
    return (i - 1) * room + gap / 2, i * room - gap / 2, edge
end

-- One segment's own look on a host: its background, its border along the
-- ring's two edges and across its two ends.
local function Cell(h, i)
    h._adCells = h._adCells or {}
    local c = h._adCells[i]
    if c then return c end
    if not h._adHole then
        h._adHole, h._adCut = h:CreateMaskTexture(), h:CreateMaskTexture()
    end
    c = { bg = h:CreateTexture(nil, "BACKGROUND", nil, 1) }
    c.rim = h:CreateTexture(nil, "BACKGROUND", nil, 2)
    c.rim:AddMaskTexture(h._adHole)
    c.rim:AddMaskTexture(h._adCut)
    c.a = h:CreateTexture(nil, "BACKGROUND", nil, 3)
    c.b = h:CreateTexture(nil, "BACKGROUND", nil, 3)
    h._adCells[i] = c
    return c
end

-- on the game's button they are made before it is handed over
function RG.Make(h, n)
    for i = 1, n do Cell(h, i) end
end

function RG.Dress(h, outer, fill, entry, on)
    local rec = entry.rec
    local n = on and entry.ringN or 0
    local rim, g = entry.ringRim, entry.ringBg
    for i = 1, n do
        local c = Cell(h, i)
        local a, b, edge = RG.Span(entry, i, n)
        c.bg:SetAllPoints(fill)
        RG.Still(c.bg, rec, a + edge, b - edge)
        c.bg:SetVertexColor(g[1], g[2], g[3], g[4])
        c.bg:Show()
        if rim then
            local k = rim.rgba
            c.rim:SetAllPoints(outer)
            RG.Still(c.rim, rec, a, b, Bars.RING_DISC)
            c.rim:SetVertexColor(k[1], k[2], k[3], k[4])
            if edge > 0 then
                c.a:SetAllPoints(fill)
                RG.Still(c.a, rec, a, a + edge)
                c.a:SetVertexColor(k[1], k[2], k[3], k[4])
                c.b:SetAllPoints(fill)
                RG.Still(c.b, rec, b - edge, b)
                c.b:SetVertexColor(k[1], k[2], k[3], k[4])
            end
        end
        c.rim:SetShown(rim ~= nil)
        c.a:SetShown(rim ~= nil and edge > 0)
        c.b:SetShown(rim ~= nil and edge > 0)
    end
    if n > 0 and rim then Bars.PlaceRingCuts(h._adHole, h._adCut, fill, rec, rim.px) end
    for i = n + 1, #(h._adCells or {}) do
        for _, t in pairs(h._adCells[i]) do t:Hide() end
    end
end

-- Lit arcs, where Lua counts the stacks (a custom bar, the preview). A run is
-- { from, to, color } in stacks: one per segment, or one per colour on a
-- preview's ring whose stack colours keep their places.
function RG.LitOn(entry)
    if entry.kind == "resource" then return false end   -- its cells keep their own bars (RG.Points)
    if entry.ringCells then return entry.kind == "timer" or entry.isPreview == true end
    return entry.isPreview == true and entry.kind == "aura" and entry.mode == "stack" and entry.ring == true
        and Bars.StackSegmented(entry.rec)
end

function RG.Runs(entry)
    local rec, runs = entry.rec, {}
    if entry.ringCells then
        for i, c in ipairs((Bars.StackCellPlan(rec, entry.ringN))) do
            runs[i] = { from = i - 1, to = i, color = c.color }
        end
        return runs, entry.ringN
    end
    local M = math.max(1, tonumber(Bars.MaxStacksFor(rec)) or 1)
    local at, color = 0, R(rec, "fill", "color") or BASE
    local function To(to, nextColor)
        if to > at then runs[#runs + 1] = { from = at, to = to, color = color } end
        at, color = math.max(at, to), nextColor
    end
    for _, b in ipairs(Bars.StackBands(rec, M) or {}) do To(b.from - 1, b.color) end
    local top = Bars.StackMaxColor(rec)
    if top then To(M - 1, top) end
    To(M)
    return runs, M
end

-- tint: a time colour over the lit arcs; above: only where no stack colour holds
function RG.Feed(entry, count, tint, above)
    if entry.kind == "timer" and entry.ringCells and entry.ringN ~= RG.Count(entry) then RG.Layout(entry) end
    entry.ringLitTo = count
    local M = entry.ringOf
    for i, run in ipairs(entry.ringRuns or {}) do
        local t = entry.ringLit[i]
        local on = count > run.from
        if on and not entry.ringCells then
            RG.Still(t, entry.rec, math.max(0, run.from / M - RG.HAIR), math.min(count, run.to) / M)
            local c = tint and (not above or (run.from == 0 and #entry.ringRuns > 1)) and tint or run.color
            t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        end
        t:SetShown(on)
    end
end

function RG.Layout(entry)
    local shell, rec = entry.shell, entry.rec
    local cells, lit = entry.ringCells == true, RG.LitOn(entry)
    entry.ringN = cells and RG.Count(entry) or 0
    local h = entry.ringHost
    if not h then
        if not (cells or lit) then return end
        h = CreateFrame("Frame", nil, shell)
        h:SetAllPoints(shell)
        entry.ringHost, entry.ringLit = h, {}
    end
    h:SetFrameLevel(shell.fill:GetFrameLevel())
    -- the segments' own look, unless the game's button wears it
    RG.Dress(h, shell, shell.fill, entry, entry.ringEach == true and entry.chromeOwned ~= true)
    entry.ringRuns, entry.ringOf = nil, nil
    if lit then entry.ringRuns, entry.ringOf = RG.Runs(entry) end
    for i, run in ipairs(entry.ringRuns or {}) do
        local t = entry.ringLit[i]
        if not t then
            -- a later one draws over the one before it
            t = h:CreateTexture(nil, i <= 16 and "ARTWORK" or "OVERLAY", nil, (i - 1) % 16 - 8)
            t:SetAllPoints(shell.fill)
            entry.ringLit[i] = t
        end
        if cells then
            local a, b, edge = RG.Span(entry, i, entry.ringN)
            RG.Still(t, rec, a + edge, b - edge)
            t:SetVertexColor(run.color[1], run.color[2], run.color[3], run.color[4] or 1)
        end
    end
    for i = #(entry.ringRuns or {}) + 1, #entry.ringLit do entry.ringLit[i]:Hide() end
    if lit then RG.Feed(entry, entry.ringLitTo or 0) end
end

-- What a style pass settles: whether the ring is split, and who wears the
-- background and border (rim = { px, rgba } or nil). True when each segment does.
function RG.Style(entry, bg, rim)
    entry.ringCells = RG.CellsOn(entry) or nil
    entry.ringEach = entry.ringCells and (entry.kind == "resource" or not Schema.SegWhole(entry.rec)) or nil
    entry.ringBg = bg
    entry.ringRim = entry.ringEach and rim or nil
    entry.ringN = entry.ringCells and RG.Count(entry) or 0
    return entry.ringEach == true
end

-- An aura ring's layers, over the bar's own fill. Every fill starts at 0, so
-- the game never hides one: a layer it first shows in a fight draws one stale
-- frame. rung = the level over the fill.
--   cover  = a fill over the stacks under a step, full at that step less one, in the
--            colour below it; the fill beneath wears the colour of the last step
--   pop    = a still arc that shows from maxA stacks on
--   tcover = the fill in a time colour, uncovered under that time left
--   late   = a time fill with its first part cut away

-- The hidden bar's edge stands past the ring from T stacks on and before it at
-- T - 1, a tenth of the ring clear each time (span windows long, pivot pv).
local function Pop(T, a, b, color)
    return { kind = "pop", maxA = T, imm = true, a = a, b = b, pv = (T - 0.5) / T, span = 2.2 * T, color = color }
end

function RG.Plan(entry, M)
    local rec = entry.rec
    local base = R(rec, "fill", "color") or BASE
    local layers, fill, rung = {}, base, 2
    local function Put(L, at)
        if not at then
            rung = rung + 1
            at = rung
        end
        L.ring, L.minA, L.x0, L.x1, L.rung = true, 0, 0, 1, at
        layers[#layers + 1] = L
    end
    if RG.CellsOn(entry) then
        for i, c in ipairs((Bars.StackCellPlan(rec, M))) do
            local L = Pop(i, (i - 1) / M, i / M, c.color)
            L.cell, L.n, L.over = i, M, c.over
            Put(L, c.over and i or Bars.CELL_RUNG)
        end
        return layers, base
    end
    local half = Bars.FoldHalf(rec, M)
    local N = half or M
    local keep = Bars.StackSegmented(rec)
    local first, second, under = {}, {}, {}
    for _, b in ipairs(Bars.StackBands(rec, M) or {}) do
        local to = (half and b.from > half) and second or first
        to[#to + 1] = b
        if to == first and (keep or b.from < N) then under[#under + 1] = b end
    end
    if #under > 0 then
        fill = under[#under].color
        for k = #under, 1, -1 do
            local T = under[k].from
            Put({ kind = "cover", maxA = T - 1, len = (T - 1) / N, color = k > 1 and under[k - 1].color or base })
        end
    end
    local maxC = NS.AuraAppWindow == true and Bars.StackMaxColor(rec) or nil
    -- Stacks above Time left: a time colour takes the stacks under the first step alone
    local above = (#first > 0 or half ~= nil or maxC ~= nil) and Bars.StacksAbove(rec)
    local times = Bars.TimeFillOn(rec) and Bars.DurationBands(rec, R(rec, "thresholds", "threshRef") or 30) or {}
    local function Times(top)
        for i = #times, 1, -1 do
            Put({ kind = "tcover", f = times[i].f, maxA = top, len = top / N, color = times[i].color })
        end
    end
    if above then Times(#first > 0 and first[1].from - 1 or N) end
    if not keep then
        for _, b in ipairs(first) do Put(Pop(b.from, 0, b.from / N, b.color)) end
    end
    if half then
        rung = rung + 1
        local lap = R(rec, "stacklook", "foldColor") or { 1, 0.5, 0, 1 }
        for k = half + 1, M do
            local c = lap
            for _, b in ipairs(second) do if b.from <= k then c = b.color end end
            Put(Pop(k, math.max(0, (k - half - 1) / half - RG.HAIR), (k - half) / half, c), rung)
        end
        for _, b in ipairs(second) do Put(Pop(b.from, 0, (b.from - half) / half, b.color)) end
    end
    if maxC then Put(Pop(M, keep and math.max(0, (M - 1) / M - RG.HAIR) or 0, 1, maxC)) end
    if not above then Times(N) end
    return layers, fill, above
end

-- A time ring's colours. The fill wears the colour of its shortest lengths;
-- each step up is two pieces in the colour above it, as one button follows the
-- time with one bar: the fill past the step (late), and up to it a still arc
-- that shows only while the fill is longer (a pop by time).
RG.CUT_MAX = 64
function RG.TimePlan(rec)
    local bands = Bars.TimeFillOn(rec) and Bars.DurationBands(rec, R(rec, "thresholds", "threshRef") or 30)
    if not bands then return {} end
    local base = R(rec, "fill", "color") or BASE
    local n, steps, low = #bands, {}, base
    if (R(rec, "fill", "fillMode") or "drain") == "drain" then
        low = bands[1].color
        for i, b in ipairs(bands) do steps[i] = { b.f, i < n and bands[i + 1].color or base } end
    else
        -- the elapsed time: the least urgent colour comes first
        for i = n, 1, -1 do steps[#steps + 1] = { 1 - bands[i].f, bands[i].color } end
    end
    local layers, rung = {}, 2
    for _, s in ipairs(steps) do
        local cut = math.max(s[1] - RG.HAIR, 1 / RG.CUT_MAX)
        layers[#layers + 1] = { kind = "late", ring = true, side = "cut", f = s[1], cut = cut, len = 1,
            color = s[2], rung = rung + 1 }
        layers[#layers + 1] = { kind = "pop", ring = true, side = "time", f = s[1], imm = true,
            a = 0, b = math.max(s[1], cut), color = s[2], rung = rung + 2 }
        rung = rung + 2
    end
    return layers, low
end

-- A place of the turn (clockwise from the top) as an angle on screen: a ring
-- wider than tall is a round picture stretched, its places with it.
function RG.OnScreen(a, w, h)
    if w == h then return a end
    local t = a * 2 * math.pi
    local s = math.atan2(w * math.sin(t), h * math.cos(t)) / (2 * math.pi)
    -- the same lap the place was on
    return s + math.floor(a - s + 0.5)
end

-- The two cuts that take the first `cut` of a turn away: one picture, a clear
-- wedge of 1 / n of a turn clockwise from the top, turned to both ends of it.
function RG.Wedges(rec, cut, w, h)
    local a = (tonumber(R(rec, "fill", "ringStart")) or 0) / 360
    local b = a + cut
    if R(rec, "fill", "ringDir") == "ccw" then a, b = a - cut, a end
    a, b = RG.OnScreen(a, w, h), RG.OnScreen(b, w, h)
    local n = 2
    while 1 / n > b - a and n < RG.CUT_MAX do n = n * 2 end
    return n, a, math.max(a, b - 1 / n)
end

-- A late layer's cuts, made before the binding, on a square around the ring
-- (RG.LayLayer), so a turned picture still covers it.
function RG.WireCuts(s, bar, square)
    s.cuts = {}
    for i = 1, 2 do
        s.cuts[i] = bar:CreateMaskTexture()
        s.cuts[i]:SetAllPoints(square)
        s.tex:AddMaskTexture(s.cuts[i])
    end
end

function RG.TurnCuts(entry, s, L)
    local w, h = RG.Box(entry)
    local n, a, b = RG.Wedges(entry.rec, L.cut, w, h)
    for i, m in ipairs(s.cuts) do
        m:SetTexture(Bars.RING_DIR .. "AD_RingWedge_" .. n, "CLAMPTOWHITE", "CLAMPTOWHITE")
        m:SetRotation(-2 * math.pi * (i == 1 and a or b))
    end
end

-- what the build bakes in: the pieces, never their colours
function RG.Sig(entry, layers, M)
    local out = { "G" .. M .. ((RG.CellsOn(entry) and not Schema.SegWhole(entry.rec)) and "e" or "") }
    for _, L in ipairs(layers) do
        out[#out + 1] = string.format("%s:%d:%d:%.4f:%.4f", L.kind, L.maxA, L.rung, L.a or 0, L.f or L.len or L.b or 0)
    end
    return table.concat(out, ",")
end

-- a layer's two frames: the ring, and the hidden bar that uncovers it
function RG.LayLayer(lay, fill, L, W, H)
    lay.host:ClearAllPoints()
    lay.host:SetAllPoints(fill)
    if L.kind == "pop" and L.span then
        local long = W * L.span
        lay.stepRect:ClearAllPoints()
        lay.stepRect:SetSize(long, H)
        lay.stepRect:SetPoint("TOPLEFT", fill, "TOPLEFT", -long * L.pv, 0)
    elseif L.kind == "late" then
        local side = math.max(W, H) * 1.25
        lay.stepRect:ClearAllPoints()
        lay.stepRect:SetSize(side, side)
        lay.stepRect:SetPoint("CENTER", fill, "CENTER", 0, 0)
    elseif L.kind == "tcover" or L.kind == "pop" then
        Bars.TimeGateRect(lay.stepRect, fill, W, H, L.f, false, false)
    end
end

-- A pop on the game's button, made before the binding: bar = the hidden bar the
-- game fills, win = the ring's place. The mask ends on that bar's fill edge.
function RG.Wire(s, bar, win)
    bar:SetStatusBarColor(1, 1, 1, 0)
    local t = bar:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints(win)
    local m = bar:CreateMaskTexture()
    m:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
    m:SetSize(RG.REACH, RG.REACH)
    m:SetPoint("RIGHT", s.tex, "RIGHT", 0, 0)
    t:AddMaskTexture(m)
    s.arc, s.arcMask = t, m
end

-- a layer's colour and angles (accessible passes only)
function RG.StyleLayer(entry, s, L)
    local c = L.color or BASE
    if L.kind ~= "pop" then
        s.bar:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
        RG.Length(s.tex, L.len)
        if s.cuts then RG.TurnCuts(entry, s, L) end
        return
    end
    s.bar:SetStatusBarColor(1, 1, 1, 0)
    local a, b = L.a, L.b
    if L.cell then
        local edge
        a, b, edge = RG.Span(entry, L.cell, L.n)
        a, b = a + edge, b - edge
    end
    RG.Still(s.arc, entry.rec, a, b)
    s.arc:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
end

-- Charges: an arc per charge. Each keeps its two bars (the refill, and full
-- over it), fed like a straight charge's.

-- A charge's border: the arc's two rims and its two ends, four pieces that meet
-- and never lie over each other, so a see-through colour is even.
local function Rim(entry, i)
    local f = entry.ringRims
    if not f then
        f = CreateFrame("Frame", nil, entry.slotHost)
        f:EnableMouse(false)
        f:SetAllPoints(entry.shell.fill)
        f.holes = { f:CreateMaskTexture(), f:CreateMaskTexture(), f:CreateMaskTexture() }
        entry.ringRims = f
    end
    local r = f[i]
    if r then return r end
    r = {}
    for k = 1, 4 do
        r[k] = f:CreateTexture(nil, "OVERLAY")
        -- the outer rim, the inner rim, both ends
        r[k]:AddMaskTexture(f.holes[math.min(k, 3)])
    end
    f[i] = r
    return r
end

-- a picture of the ring's rect pulled in by dx, dy
local function Pull(t, fill, dx, dy)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", fill, "TOPLEFT", dx, -dy)
    t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -dx, dy)
end

function RG.SlotsOff(entry, from)
    for i = from, #(entry.slotList or {}) do
        local s = entry.slotList[i]
        if s.arc then s.arc:Hide() end
        local r = entry.ringRims and entry.ringRims[i]
        for k = 1, r and 4 or 0 do r[k]:Hide() end
    end
    if from <= 1 then RG.Countdowns(entry, 0) end
end

-- gapPx: the whole pixels between two charges; under 0 they share that much
-- of their border, drawn by the one before.
function RG.Slots(entry, n, gapPx)
    local rec, shell = entry.rec, entry.shell
    local fill = shell.fill
    local w, h = RG.Box(entry)
    local key = Bars.RING_ART[R(rec, "fill", "ringThick")] and R(rec, "fill", "ringThick") or "medium"
    local k = Bars.RING_RATIO[key]
    local edgeOn = R(rec, "segments", "chargeBorderOn") == true
    local th, edge, gap = 0, 0, 0
    if edgeOn then
        th = math.min(Bars.StripPx(shell, R(rec, "segments", "chargeBorderThickness") or 1),
            math.min(w, h) / 2 * (1 - k) / 2)
    end
    if n > 1 then
        gap = math.min(RG.Share(entry, gapPx * Bars.StripPx(shell, 1)), (1 - RG.MIN_ARC) / n)
        edge = math.min(RG.Share(entry, th), (1 / n - gap) / 2)
        gap = math.max(gap, -edge)
    end
    local cut = math.max(0, -gap)
    local bgC = R(rec, "look", "bgColor") or { 0.039, 0.067, 0.125, 1 }
    local bgA = (R(rec, "look", "bgShow") ~= false) and (R(rec, "look", "bgAlpha") or 1) or 0
    local bc = R(rec, "segments", "chargeBorderColor") or { 0, 0, 0, 1 }
    for i = 1, n do
        local s = entry.slotList[i]
        local a, b = RG.Part(i, n, gap)
        s.bg:Hide()
        s.sheen:Hide()
        if s.edge then s.edge:Hide() end
        if not s.arc then
            s.arc = entry.slotHost:CreateTexture(nil, "BACKGROUND")
            s.arc:SetAllPoints(fill)
        end
        RG.Still(s.arc, rec, a, b)
        s.arc:SetVertexColor(bgC[1], bgC[2], bgC[3], bgA)
        s.arc:Show()
        for _, sb in ipairs({ s.recharge, s.full }) do
            sb:ClearAllPoints()
            sb:SetAllPoints(fill)
            sb._adTex = nil
            RG.Live(sb, rec, a, b)
            sb:Show()
        end
        if edgeOn then
            local r = Rim(entry, i)
            for j = 1, 4 do
                local t, from, to = r[j], a + cut, b
                if j == 3 then to = a + edge elseif j == 4 then from = b - edge end
                RG.Still(t, rec, from, to, Bars.RING_DISC)
                t:SetVertexColor(bc[1], bc[2], bc[3], bc[4] or 1)
                t:SetShown(to - from > 1e-6)
            end
        end
    end
    local f = entry.ringRims
    if f and edgeOn then
        f:SetFrameLevel(fill:GetFrameLevel() + Bars.LADDER.border)
        -- where a picture's rect goes so its circle has this radius: o = the
        -- disc's radius in half a rect, c = the hole's
        local o, c = 127 / 128, Bars.RING_INNER[key]
        local function At(t, of, inner)
            local function D(side)
                local r = inner and side / 2 * c + th or side / 2 * o - th
                return side / 2 - r / of
            end
            Pull(t, fill, D(w), D(h))
        end
        for j = 1, 3 do
            f.holes[j]:SetTexture(Bars.RING_DIR .. "AD_RingHole_" .. key, "CLAMPTOWHITE", "CLAMPTOWHITE")
        end
        At(f.holes[1], c, false)
        Pull(f.holes[2], fill, 0, 0)
        At(f.holes[3], c, true)
        for i = 1, n do
            Pull(f[i][1], fill, 0, 0)
            At(f[i][2], o, true)
            At(f[i][3], o, false)
            At(f[i][4], o, false)
        end
    elseif f then
        for i = 1, n do for j = 1, f[i] and 4 or 0 do f[i][j]:Hide() end end
    end
    RG.SlotsOff(entry, n + 1)
    -- where the charges' own texts stand
    entry.ringMid = entry.ringMid or {}
    for i = 1, n do
        local m = entry.ringMid[i] or CreateFrame("Frame", nil, shell.overlay)
        entry.ringMid[i] = m
        RG.Mid(m, entry, (i - 0.5) / n)
    end
    RG.Mid(RG.LastBox(entry), entry, (n - 0.5) / n)
    RG.Countdowns(entry, n)
end

-- the last charge's box, where the Ready words stand
function RG.LastBox(entry)
    local b = entry.ringLast
    if not b then
        b = CreateFrame("Frame", nil, entry.shell.overlay)
        b:SetSize(1, 1)
        entry.ringLast = b
    end
    return b
end

-- The countdown on the charge that refills: a copy on every charge's arc, each
-- seen through a window of its own. The windows ride the edge of a hidden bar
-- the count fills, a window's length apart, so one lies over the ring at any
-- count and nothing is read.
RG.CLEAR = 300
function RG.OwnTexts(entry)
    local rec = entry.rec
    return entry.ring == true and entry.kind == "cooldown" and entry.mode == "stack"
        and R(rec, "text", "durOnCharge") == true
        and (entry.isPreview == true or (R(rec, "text", "durPinTo") or "own") == "own")
end

function RG.Countdowns(entry, n)
    local pool = entry.ringTexts
    if n > 0 and not RG.OwnTexts(entry) then n = 0 end
    if n == 0 and not pool then return end
    if not pool then
        pool = {}
        entry.ringTexts = pool
    end
    entry.ringTextN = n
    if n > 0 then
        local w, h = RG.Box(entry)
        local long = w + 2 * RG.CLEAR
        Bars.ChargeBox(entry)
        local bar = entry.chargeBox.bar
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", entry.shell.fill, "TOPLEFT", -long, RG.CLEAR)
        bar:SetSize(long * n, h + 2 * RG.CLEAR)
        bar:SetMinMaxValues(-1, n - 1)
        for i = 1, n do
            local win = pool[i]
            if not win then
                win = CreateFrame("Frame", nil, entry.shell.overlay)
                win:SetClipsChildren(true)
                win.cd = Bars.Kit.TextCooldown(entry.shell, win)
                pool[i] = win
            end
            win:ClearAllPoints()
            win:SetPoint("TOPLEFT", bar:GetStatusBarTexture(), "TOPRIGHT", -RG.CLEAR - long * (i - 1), 0)
            win:SetSize(long, h + 2 * RG.CLEAR)
            win:Show()
        end
        RG.StyleCountdowns(entry)
    end
    for i = n + 1, #pool do
        pool[i].cd:Clear()
        pool[i]:Hide()
    end
end

function RG.StyleCountdowns(entry)
    for i = 1, entry.ringTextN or 0 do
        Bars.StyleCountdown(entry, entry.ringTexts[i].cd, "durcd" .. i, entry.ringMid[i],
            R(entry.rec, "text", "durShow") ~= false)
    end
end

-- dur: the game's own timer; else a plain start and length, or none
function RG.FeedCountdowns(entry, dur, start, len)
    for i = 1, entry.ringTextN or 0 do
        local cd = entry.ringTexts[i].cd
        if dur then cd:SetCooldownFromDurationObject(dur, true)
        elseif start then cd:SetCooldown(start, len)
        else cd:Clear() end
    end
end

-- Points: a resource bar's cells as arcs. A cell keeps its parts, the dim copy
-- and the lit bar with its window of the power; the ring's own host draws its
-- background and border (RG.Dress).

-- a cell's masks let everything through: an arc needs no cut
function RG.Open(m, over)
    m:SetTexture(WHITE, "CLAMPTOWHITE", "CLAMPTOWHITE")
    m:SetRotation(0)
    m:ClearAllPoints()
    m:SetAllPoints(over)
end

function RG.Points(entry, n, Ensure)
    local rec, fill = entry.rec, entry.shell.fill
    entry.pipsW, entry.pipsH, entry.segTrim, entry.segPx = nil, nil, nil, nil
    fill:SetValue(0)
    RG.Layout(entry)
    local low = fill:GetFrameLevel()
    for i = 1, n do
        local p = Ensure(entry, i)
        local a, b, edge = RG.Span(entry, i, n)
        a, b = a + edge, b - edge
        p.arc = { a, b }
        p.f:SetFrameLevel(low + 2)
        p.litBar:SetFrameLevel(low + 3)
        p.f:ClearAllPoints()
        p.f:SetAllPoints(entry.pipHost)
        p.border:Hide()
        p.bg:Hide()
        p.art:Hide()
        RG.Open(p.maskInner, fill)
        RG.Open(p.maskLit, fill)
        p.dim:ClearAllPoints()
        p.dim:SetAllPoints(fill)
        p.dim:SetRotation(0)
        RG.Still(p.dim, rec, a, b)
        p.dim:Show()
        local lb = p.litBar
        lb:ClearAllPoints()
        lb:SetAllPoints(fill)
        RG.Live(lb, rec, a, b)
        lb:Show()
        local lo, hi = i - 0.5, i
        if Bars.ResPowers then lo, hi = Bars.ResPowers.PipWindow(entry.powerType, i) end
        lb:SetMinMaxValues(lo, hi)
        -- the lit look, for a layer the game draws over this cell
        p.litPath, p.cut, p.rot = Bars.RingArt(rec), nil, 0
        p.f:Show()
    end
end

-- a cell back in a row: its pictures are made again
function RG.PointFlat(p)
    if not p.arc then return end
    p.arc, p.litPath = nil, nil
    RG.Flat(p.litBar)
    RG.Flat(p.dim)
end

-- an arc's own box, for its countdown
function RG.ArcBox(entry, c, parent, a, b)
    c.mid = c.mid or CreateFrame("Frame", nil, parent)
    RG.Mid(c.mid, entry, (a + b) / 2)
    return c.mid
end

-- An icon at a place of the turn: outside the ring (TOP), inside it (BOTTOM) or
-- on its band, by a corner on whole pixels. ox, oy: the player's nudge.
function RG.PlaceIcon(f, entry, at, side, size, gap, ox, oy)
    local rec, fill = entry.rec, entry.shell.fill
    local w, h = RG.Box(entry)
    local px = Bars.StripPx(entry.shell, 1)
    local k = Bars.RING_RATIO[R(rec, "fill", "ringThick")] or Bars.RING_RATIO.medium
    local turn = ((tonumber(R(rec, "fill", "ringStart")) or 0) / 360
        + (R(rec, "fill", "ringDir") == "ccw" and -at or at)) * 2 * math.pi
    local sin, cos = math.sin(turn), math.cos(turn)
    -- how far a square reaches towards the ring from its middle
    local reach = gap + size / 2 * (math.abs(sin) + math.abs(cos))
    local o = 127 / 128
    local function Out(half)
        if side == "TOP" then return half * o + reach end
        if side == "BOTTOM" then return math.max(0, half * o * k - reach) end
        return half * o * (1 + k) / 2
    end
    local x = w / 2 + Out(w / 2) * sin - size / 2 + ox
    local y = h / 2 - Out(h / 2) * cos - size / 2 - oy
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", fill, "TOPLEFT", math.floor(x / px + 0.5) * px, -math.floor(y / px + 0.5) * px)
end

-- the ring's band, in the units its sizes are in
function RG.Band(entry)
    local w, h = RG.Box(entry)
    local k = Bars.RING_RATIO[R(entry.rec, "fill", "ringThick")] or Bars.RING_RATIO.medium
    return math.min(w, h) / 2 * (1 - k)
end

-- A mark that runs round the ring over a plain stretch of time (a mana bar's
-- sparks), n pixels long: a slice that follows the clock while its frame shows.
local function Turn(f)
    local p = (GetTime() - f.from) / f.len
    if p >= 1 then
        f:Hide()
        return
    end
    if p < 0 then p = 0 end
    if f.drain then p = 1 - p end
    RG.Still(f.tex, f.entry.rec, p - f.half, p + f.half, Bars.RING_DISC)
end

function RG.Sweep(f, entry, from, len, drain, n, c)
    local shell, key = entry.shell, R(entry.rec, "fill", "ringThick")
    if not f then
        f = CreateFrame("Frame", nil, shell)
        f:SetAllPoints(shell.fill)
        f.tex, f.hole = f:CreateTexture(nil, "ARTWORK"), f:CreateMaskTexture()
        f.tex:SetAllPoints(f)
        f.tex:SetBlendMode("ADD")
        f.hole:SetAllPoints(f)
        f.tex:AddMaskTexture(f.hole)
        f:SetScript("OnUpdate", Turn)
    end
    f:SetFrameLevel(shell.fill:GetFrameLevel() + Bars.LADDER.fillMarks)
    f.hole:SetTexture(Bars.RING_DIR .. "AD_RingHole_" .. (Bars.RING_ART[key] and key or "medium"),
        "CLAMPTOWHITE", "CLAMPTOWHITE")
    f.entry, f.from, f.len, f.drain = entry, from, len, drain
    f.half = RG.Share(entry, Bars.StripPx(shell, n)) / 2
    f.tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    f:Show()
    Turn(f)
    return f
end

-- Tick marks: thin arcs across the ring's band. fracs: where along the turn;
-- from: the number each came from, for a colour each. nil takes them off.
function RG.Marks(entry, fracs, from)
    local rec, list = entry.rec, nil
    if fracs then
        local c = R(rec, "ticks", "tickColor") or { 0, 0, 0, 1 }
        local cols = from and Bars.TickColors(rec, c)
        list = {}
        for i = 1, math.min(#fracs, 100) do
            list[i] = { at = fracs[i], color = cols and cols[math.min(math.max(from[i] or 1, 1), 6)] or c }
        end
    end
    entry.ringMarks = list
    RG.DrawMarks(entry.shell.overlay, entry.shell.fill, entry, entry.chromeOwned ~= true)
end

-- On a host over the ring: the bar's own, or its copy on the game's button.
-- A mark is a slice of a disc with a hole in it, so both ends follow the ring.
function RG.DrawMarks(h, fill, entry, on)
    local rec, list = entry.rec, on and entry.ringMarks or {}
    if #list > 0 then
        if not h._adMarks then h._adMarks, h._adMarkHole = {}, h:CreateMaskTexture() end
        local key = R(rec, "fill", "ringThick")
        if not Bars.RING_ART[key] then key = "medium" end
        -- the mark's two radii, the ring's outer edge = 1
        local k = Bars.RING_RATIO[key]
        local long = (1 - k) * (R(rec, "ticks", "tickHeight") or 100) / 100
        local place = R(rec, "ticks", "tickHeightAnchor") or "center"
        local outer = place == "start" and 1 or place == "end" and k + long or (1 + k + long) / 2
        local W, H = entry.shell.fill:GetWidth() or 0, entry.shell.fill:GetHeight() or 0
        local function Span(t, scale)
            local x, y = W * (1 - scale) / 2, H * (1 - scale) / 2
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", fill, "TOPLEFT", x, -y)
            t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -x, y)
        end
        h._adMarkHole:SetTexture(Bars.RING_DIR .. "AD_RingHole_" .. key, "CLAMPTOWHITE", "CLAMPTOWHITE")
        Span(h._adMarkHole, (outer - long) / k)
        local tn = math.max(1, math.floor((R(rec, "ticks", "tickThickness") or 2) + 0.5))
        local half = RG.Share(entry, Bars.StripPx(entry.shell, tn)) / 2
        -- a resource bar's mark may start or end at its spot instead
        local lean = 0
        if entry.kind == "resource" then
            local ta = R(rec, "ticks", "tickThicknessAnchor")
            lean = ta == "start" and half or ta == "end" and -half or 0
        end
        for i, m in ipairs(list) do
            local t = h._adMarks[i]
            if not t then
                t = h:CreateTexture(nil, "ARTWORK", nil, 1)
                t:AddMaskTexture(h._adMarkHole)
                h._adMarks[i] = t
            end
            Span(t, outer)
            RG.Still(t, rec, m.at - half + lean, m.at + half + lean, Bars.RING_DISC)
            t:SetVertexColor(m.color[1], m.color[2], m.color[3], m.color[4] or 1)
            t:Show()
        end
    end
    for i = #list + 1, #(h._adMarks or {}) do h._adMarks[i]:Hide() end
end
