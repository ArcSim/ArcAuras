-- AD_GameCount: a resource count the game refuses to addon bars but draws itself (retail only): Vengeance's soul fragments.
-- The game fills a bar of its own by the buff's stacks, one per cell or one over the whole fill, in the cell's or fill's look.
-- Our own cells stand empty under it; while the count can be read the layer is unseen and the bar fills as any other.
local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("GameCount") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
if NS.IsForever == true then return end
local Bars = NS.Bars
local K = Bars and Bars.Kit
local RP = Bars and Bars.ResPowers
if not (K and RP and NS.Caps) then return end
local R = K.R
local Events = NS.Events

local GC = {}
Bars.GameCount = GC

GC.KEY = "adgamecount"
GC.FILTER = "HELPFUL"

-- Whether this bar's count may need the game to draw it.
function GC.Wants(e)
    return NS.Caps.rule == true and not e.isPreview and e.powerType == RP.FRAGMENTS
end

-- The login window's question, before the bar knows its power.
function GC.WantsLanes(rec)
    return NS.Caps.rule == true and rec.type == "bar" and rec.barKind == "resource"
        and NS.Store.CurSpecID() == RP.SPEC_OF[RP.FRAGMENTS]
end

local function CanCreate()
    local DA = NS.DriverAura
    if not (DA and DA.IsAvailable and DA.IsAvailable() == true) then return false end
    return not (K.AuraSecretNow() and not Bars.loadWindow)
end

-- The look of piece i: a cell's lit look, or the whole fill's.
local function Dress(e, box, i)
    local s = box.slots[i]
    local b, bar, shell = s.button, s.bar, e.shell
    local p = box.cells and e.pips[i] or nil
    local on = p and p.litBar or shell.fill
    local lvl = on:GetFrameLevel() + 1
    b:SetFrameLevel(lvl)
    bar:SetFrameLevel(lvl + 1)
    if e.ring and Bars.Ring then
        -- a point's own arc, or the whole turn
        if s.masked then s.tex:RemoveMaskTexture(s.mask) end
        local arc = p and p.arc
        s.tex, s.masked = Bars.Ring.Live(bar, e.rec, arc and arc[1] or 0, arc and arc[2] or 1), nil
        if s.sheen then s.sheen:Hide() end
        if p then bar:SetStatusBarColor(p.pr or 1, p.pg or 1, p.pb or 1, p.pa or 1)
        else bar:SetStatusBarColor(e.cr or 1, e.cg or 1, e.cb or 1, e.ca or 1) end
        return
    end
    if Bars.Ring and Bars.Ring.Flat(bar) then s.path = nil end
    bar:SetOrientation(R(e.rec, "fill", "orientation") == "VERTICAL" and "VERTICAL" or "HORIZONTAL")
    bar:SetReverseFill(R(e.rec, "fill", "reverseFill") == true)
    local path = p and p.litPath or e.texApplied or K.WHITE
    if s.path ~= path then
        s.path = path
        bar:SetStatusBarTexture(path)
        local t = bar:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        s.tex, s.masked = t, nil
    end
    if p then
        bar:SetStatusBarColor(p.pr or 1, p.pg or 1, p.pb or 1, p.pa or 1)
        s.tex:SetRotation(p.rot or 0)
        -- a square cell is the bar's own rect and needs no cut
        if p.cut then
            local m = s.mask
            m:SetTexture(p.cut, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "LINEAR")
            m:ClearAllPoints()
            m:SetPoint("CENTER", b, "CENTER", 0, 0)
            m:SetSize(p.cutW, p.cutH)
            m:SetRotation(p.rot or 0)
            if not s.masked then
                s.tex:AddMaskTexture(m)
                s.masked = true
            end
        elseif s.masked then
            s.tex:RemoveMaskTexture(s.mask)
            s.masked = nil
        end
    else
        bar:SetStatusBarColor(e.cr or 1, e.cg or 1, e.cb or 1, e.ca or 1)
        bar:SetRotatesTexture(R(e.rec, "fill", "rotateTexture") == true)
        s.sheen:ClearAllPoints()
        s.sheen:SetAllPoints(s.tex)
        K.ApplySheen(s.sheen, e.rec, path)
        s.sheen:SetShown(R(e.rec, "fill", "useGradient") ~= false)
    end
end

-- Everything that decides a piece's look, as one string: a change that cannot
-- be written now waits for the end of the restriction.
local function LookSig(e, box)
    local t = { tostring(R(e.rec, "fill", "orientation")), tostring(R(e.rec, "fill", "reverseFill")),
        tostring(R(e.rec, "fill", "rotateTexture")), tostring(e.texApplied) }
    if not box.cells then
        t[#t + 1] = tostring(R(e.rec, "fill", "useGradient")) .. tostring(R(e.rec, "fill", "gradientDir"))
        for _, v in ipairs(R(e.rec, "fill", "gradientColor") or {}) do t[#t + 1] = tostring(v) end
    end
    if e.ring then
        for _, k in ipairs({ "ringThick", "ringStart", "ringDir" }) do t[#t + 1] = tostring(R(e.rec, "fill", k)) end
    end
    for i = 1, box.n do
        local p = box.cells and e.pips[i] or nil
        local on = p and p.litBar or e.shell.fill
        t[#t + 1] = tostring(on:GetFrameLevel())
        if p then
            for _, k in ipairs({ "litPath", "pr", "pg", "pb", "pa", "cut", "cutW", "cutH", "rot" }) do
                t[#t + 1] = tostring(p[k])
            end
            if p.arc then t[#t + 1] = p.arc[1] .. "-" .. p.arc[2] end
        else
            for _, k in ipairs({ "cr", "cg", "cb", "ca" }) do t[#t + 1] = tostring(e[k]) end
        end
    end
    return table.concat(t, "|")
end

-- The button's first moment, the one write that always lands: placed on its
-- cell, its bar built inside it, dressed, then handed to the game.
local function Wire(e, box, i, b)
    local on = box.cells and e.pips[i].litBar or e.shell.fill
    b:EnableMouse(false)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", on, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", 0, 0)
    local bar = CreateFrame("StatusBar", nil, b)
    bar:SetAllPoints(b)
    bar:EnableMouse(false)
    local s = { button = b, bar = bar, mask = bar:CreateMaskTexture() }
    if not box.cells then s.sheen = bar:CreateTexture(nil, "OVERLAY") end
    box.slots[i] = s
    Dress(e, box, i)
    -- a cell is full from its own count up and empty below it
    b:SetApplicationBar(bar, { minApplications = box.cells and i - 1 or 0,
        maxApplications = box.cells and i or box.top, interpolation = Enum.StatusBarInterpolation.Immediate })
    s.ready = true
end

local function Build(e, cells, n, top)
    local DA = NS.DriverAura
    local c = DA.CreateIconContainer("player", e.shell)
    if not c then return nil end
    c:SetAlpha(0)
    local box = { container = c, cells = cells, n = n, top = top, slots = {}, keys = {}, on = true, shown = false }
    for i = 1, n do
        local key = "adgamecount_" .. tostring(e.rec.id) .. "_" .. (cells and "c" or "b") .. i
        box.keys[i] = key
        c:AddAuraSlot(key, GC.FILTER, {
            maxFrameCount = 1,
            initializeFrame = function(b) Wire(e, box, i, b) end,
            candidateFilters = { includeSpellIDs = { [RP.SPELL.fragments] = true } },
        })
    end
    box.sig = LookSig(e, box)
    return box
end

local function Switch(box, on)
    if box.on == on then return end
    box.on = on
    for _, key in ipairs(box.keys) do NS.DriverAura.SlotOn(box.container, key, on) end
end

local function Reveal(box, on)
    if box.shown == on then return end
    box.shown = on
    box.container:SetAlpha(on and 1 or 0)
end

local function Ready(box)
    for i = 1, box.n do
        local s = box.slots[i]
        if not (s and s.ready) then return false end
    end
    return true
end

-- The end of every build of the bar. Cells and a plain fill keep a layer each,
-- made when first worn.
function GC.Styled(e)
    if e.isPreview then return end
    local old = e.gcBox
    e.gcBox, e.gcPending = nil, nil
    if GC.Wants(e) then
        -- the colors first: the pieces wear them
        K.ResourceRefresh(e)
        local cells = e.pipsOn == true and (e.pipCount or 0) > 0
        local n = cells and e.pipCount or 1
        local kind = cells and ("cells" .. n) or "fill"
        e.gcBoxes = e.gcBoxes or {}
        local box = e.gcBoxes[kind]
        if not box then
            if CanCreate() then
                box = Build(e, cells, n, RP.Max(RP.FRAGMENTS))
                e.gcBoxes[kind] = box
            else
                e.gcPending = true
            end
        elseif box.sig ~= LookSig(e, box) then
            local DA = NS.DriverAura
            local open = Ready(box)
            for i = 1, box.n do open = open and DA.IsAccessible(box.slots[i].button) end
            if open then
                for i = 1, box.n do Dress(e, box, i) end
                box.sig = LookSig(e, box)
            else
                e.gcPending = true
            end
        end
        e.gcBox = box
    end
    if old and old ~= e.gcBox then
        Reveal(old, false)
        Switch(old, false)
    end
    if e.gcBox then
        Switch(e.gcBox, true)
        K.ResourceRefresh(e)
    end
    GC.SyncEvents()
end

-- The count read for this refresh, and what our own cells and texts take of
-- it: a readable count goes on as it is; else the game's layer shows, ours
-- stand empty, and the texts take the hidden count, which a text may.
function GC.Take(e, cur)
    if not GC.Wants(e) then return cur, nil end
    local box = e.gcBox
    if cur ~= nil then
        if box then Reveal(box, false) end
        return cur, nil
    end
    local words = C_Spell.GetSpellCastCount and C_Spell.GetSpellCastCount(RP.SPELL.soulCleave) or nil
    if not (box and Ready(box)) then return nil, words end
    Reveal(box, true)
    return 0, words
end

function GC.Release(e)
    if e.isPreview then return end
    for _, box in pairs(e.gcBoxes or {}) do
        Reveal(box, false)
        Switch(box, false)
    end
    e.gcBox, e.gcPending = nil, nil
    GC.SyncEvents()
end

function GC.Settle()
    if K.AuraSecretNow() then return end
    for _, e in pairs(K.live) do
        if e.gcPending then GC.Styled(e) end
    end
end

-- The edges a waiting build or look needs, only while one waits.
function GC.SyncEvents()
    local waits = false
    for _, e in pairs(K.live) do
        if e.gcPending then waits = true end
    end
    if waits == (GC.armed == true) then return end
    GC.armed = waits
    for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
        if waits then Events.On(ev, GC.KEY, GC.Settle) else Events.Off(ev, GC.KEY) end
    end
end
