-- Bar runtime: the shell shared by cooldown, aura, timer, swing, resource and
-- health bars. Bars.EnsureBar(rec, holder) runs on every rebuild with the
-- holder sized and placed; this file owns what is inside it and its alpha (a
-- pips bar also sizes it). Near the 200-local limit: new helpers go on Bars.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Bars") or C_Timer   -- /arcperf times what they run
local Store = NS.Store
local Events = NS.Events
local AT = NS.AT

local Bars = {}
NS.Bars = Bars
-- frames on the game's aura buttons go through /arcperf's stand-in, which marks
-- them for its sweep (Core\AD_Perf.lua); a field, as the file is at the 200-local ceiling
Bars.CreateFrame = NS.Perf and NS.Perf.Frames("Bars") or function(...) return CreateFrame(...) end

-- Kind registry: a bar kind in its own file (Bars\AD_Castbar.lua) registers a
-- handler and uses the helpers in Bars.Kit. The seam calls it at fixed points,
-- after the built-in kinds. Optional fields: Build(e) (widgets, once per entry,
-- live and preview), Ensure(e) (after ApplyStyle), Refresh(e), Relayout(e)
-- (size change), Release(e) (after leaving `live`), TickUnit(e) -> max,
-- integerUnit, TickFractions(e) -> the marks themselves (fractions from the
-- fill's start, nil = none), ownsName (writes the Name text itself), Styled(e) (end of
-- ApplyStyle), Diag(e) -> one /adbars diag line, PreviewModes(rec),
-- PreviewBuild(e), PreviewApply(e, loop, t, fresh), FillUnder(e, name) and
-- FillLift(rec) (its own fill looks among the bar's triggers, Bars\AD_BarTriggers.lua).
Bars.KINDS = {}
function Bars.RegisterKind(kind, handler) Bars.KINDS[kind] = handler end

-- A bar pinned to a nameplate (Core\AD_Anchor.lua) can have a secret rect, and
-- math on its size or edges throws. Layout passes that read the rect check this
-- first and keep the last layout; a rebuild lays the bar out free before the
-- anchor pass pins it, so only event-driven re-layouts are skipped.
function Bars.RectHidden(r)
    if not (r and r.GetWidth and issecretvalue) then return false end
    return issecretvalue(r:GetWidth()) and true or false
end

-- f's alpha from up to three flags that may be secret, judged by the game:
-- hide and over take the look away while true, show while false. Each is only
-- nil-tested; one flag alone is one call.
function Bars.FadeBy(f, a, hide, over, show)
    if not f.SetAlphaFromBoolean then return f:SetAlpha(a) end
    local pick = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if show ~= nil then
        if hide == nil and over == nil then return f:SetAlphaFromBoolean(show, a, 0) end
        if pick then a = pick(show, a, 0) end
    end
    if over ~= nil then
        if hide == nil then return f:SetAlphaFromBoolean(over, 0, a) end
        if pick then a = pick(over, 0, a) end
    end
    if hide ~= nil then return f:SetAlphaFromBoolean(hide, 0, a) end
    f:SetAlpha(a)
end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local EDGE_KEYS = { "top", "bottom", "left", "right" }
local GCD_SPELL = 61304

-- Status-bar timer API (12.0+). Enum tables are guarded (indexing a missing one
-- errors); without the API bars fall back to SetValue. Forever has no `None`
-- member, so the gate takes any interpolation member plus both directions.
local INTERP_SMOOTH = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
-- The no-interpolation member: `None` on some clients, `Immediate` on Forever.
local INTERP_NONE = Enum.StatusBarInterpolation
    and (Enum.StatusBarInterpolation.None or Enum.StatusBarInterpolation.Immediate)
local INTERP_ANY = INTERP_NONE or INTERP_SMOOTH
local DIR_REMAIN = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
local DIR_ELAPSED = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
local HAS_TIMER_API = (INTERP_ANY ~= nil) and (DIR_ELAPSED ~= nil) and (DIR_REMAIN ~= nil)

-- A capability probe: Forever's build number is lower than retail's.
local HAS_SWING = (C_SwingTimer ~= nil)

-- Bar textures by key: built-ins plus LibSharedMedia's (probed, not bundled).
local BUILTIN_TEXTURES = {
    ["Flat"] = WHITE,
    ["Blizzard"] = "Interface\\TargetingFrame\\UI-StatusBar",
    ["Blizzard Raid"] = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    ["Character Skills"] = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
    -- the addon's own (Textures\Bars), a gradient each way
    ["Gradient Up"] = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Bars\\Gradient_Up",
    ["Gradient Down"] = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Bars\\Gradient_Down",
    ["Gradient Left"] = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Bars\\Gradient_Left",
    ["Gradient Right"] = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Bars\\Gradient_Right",
}
Bars.BUILTIN_TEXTURES = BUILTIN_TEXTURES
-- the order the texture pickers list them in
Bars.BUILTIN_TEXTURE_ORDER = { "Flat", "Blizzard", "Blizzard Raid", "Character Skills",
    "Gradient Up", "Gradient Down", "Gradient Left", "Gradient Right" }

local function GetLSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true) or nil
end
Bars.GetLSM = GetLSM

-- Bar borders: "" is Flat (1px strips), a key an edge file drawn as a backdrop.
-- The built-ins carry LSM's own names, so with LSM loaded each is listed once.
local BUILTIN_BORDERS = {
    ["Blizzard Tooltip"] = "Interface\\Tooltips\\UI-Tooltip-Border",
    ["Blizzard Dialog"] = "Interface\\DialogFrame\\UI-DialogBox-Border",
    ["Blizzard Dialog Gold"] = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    ["Blizzard Party"] = "Interface\\CharacterFrame\\UI-Party-Border",
    ["Blizzard Achievement Wood"] = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder",
    ["Blizzard Chat Bubble"] = "Interface\\Tooltips\\ChatBubble-Backdrop",
}
local BUILTIN_BORDER_ORDER = { "Blizzard Tooltip", "Blizzard Dialog", "Blizzard Dialog Gold",
    "Blizzard Party", "Blizzard Achievement Wood", "Blizzard Chat Bubble" }
Bars.BUILTIN_BORDERS = BUILTIN_BORDERS
Bars.BUILTIN_BORDER_ORDER = BUILTIN_BORDER_ORDER

-- How deep each known edge file's drawn line reaches in from its outer side, as
-- a share of the edge size (measured on the game's pictures). The rest of the
-- tile is see-through, so the line's inner side must meet the fill.
Bars.EDGE_REACH = {
    ["interface\\tooltips\\ui-tooltip-border"] = 5 / 16,
    ["interface\\dialogframe\\ui-dialogbox-border"] = 14 / 32,
    ["interface\\dialogframe\\ui-dialogbox-gold-border"] = 14 / 32,
    ["interface\\achievementframe\\ui-achievement-woodborder"] = 24 / 64,
    -- opaque or shaded to the inner side: the whole tile stays outside the fill
    ["interface\\characterframe\\ui-party-border"] = 1,
    ["interface\\tooltips\\chatbubble-backdrop"] = 1,
    ["interface\\buttons\\white8x8"] = 1,
}

-- How far an edge frame reaches past the bar, in whole pixels: a known file's
-- line meets the fill (never a gap); any other file keeps two thirds outside.
function Bars.EdgeOut(edgeFile, px, unit)
    local key = type(edgeFile) == "string"
        and edgeFile:lower():gsub("/", "\\"):gsub("%.blp$", ""):gsub("%.tga$", "") or nil
    local reach = key and Bars.EDGE_REACH[key]
    if reach then return math.floor((px / unit) * reach + 1e-6) * unit end
    return math.floor((px / unit) * 2 / 3 + 0.5) * unit
end

-- nil = Flat strips
local function ResolveBorder(key)
    if not key or key == "" then return nil end
    if BUILTIN_BORDERS[key] then return BUILTIN_BORDERS[key] end
    local lsm = GetLSM()
    if lsm then
        local path = lsm:Fetch("border", key, true)
        if path and path ~= "" then return path end
    end
    return nil
end

local function ResolveBarTexture(key)
    if not key or key == "" then return WHITE end
    if BUILTIN_TEXTURES[key] then return BUILTIN_TEXTURES[key] end
    local lsm = GetLSM()
    if lsm then
        local path = lsm:Fetch("statusbar", key, true)
        if path then return path end
    end
    return WHITE
end

-- Bar fonts: one per bar (text.font, "" = the default face).
local BUILTIN_FONTS = {
    ["Default"] = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
    ["Arial Narrow"] = "Fonts\\ARIALN.TTF",
    ["Skurri"] = "Fonts\\skurri.ttf",
    ["Morpheus"] = "Fonts\\MORPHEUS.ttf",
    -- ours: the face many UI packs use, so a layout matches them out of the box
    ["Expressway"] = "Interface\\AddOns\\" .. ADDON .. "\\Fonts\\Expressway.ttf",
}
local BUILTIN_FONT_ORDER = { "Default", "Arial Narrow", "Skurri", "Morpheus", "Expressway" }
Bars.BUILTIN_FONTS = BUILTIN_FONTS
Bars.BUILTIN_FONT_ORDER = BUILTIN_FONT_ORDER

-- Faces with no Korean or Chinese letters: on those clients they leave the
-- picks, and a saved one draws the game's face (the saved name stays).
-- Skurri and Morpheus have no Cyrillic: a Russian client draws their _CYR
-- files, each proven once at its first draw, else the game's face.
Bars.LATIN_FONTS = { ["Arial Narrow"] = true, Skurri = true, Morpheus = true, Expressway = true }
Bars.CYR_FONTS = { Skurri = "Fonts\\SKURRI_CYR.TTF", Morpheus = "Fonts\\MORPHEUS_CYR.TTF" }
function Bars.LocaleFonts(loc)
    if loc == "koKR" or loc == "zhCN" or loc == "zhTW" then
        for k in pairs(Bars.LATIN_FONTS) do BUILTIN_FONTS[k] = BUILTIN_FONTS.Default end
        for i = #BUILTIN_FONT_ORDER, 1, -1 do
            if Bars.LATIN_FONTS[BUILTIN_FONT_ORDER[i]] then table.remove(BUILTIN_FONT_ORDER, i) end
        end
    elseif loc == "ruRU" then
        for k, path in pairs(Bars.CYR_FONTS) do BUILTIN_FONTS[k] = path end
        Bars.cyrPending = true
    end
end
Bars.LocaleFonts(GetLocale and GetLocale())

function Bars.ProveCyrFonts()
    Bars.cyrPending = nil
    if not (UIParent and UIParent.CreateFontString) then return end
    local fs = UIParent:CreateFontString(nil, "OVERLAY")
    fs:Hide()
    for k, path in pairs(Bars.CYR_FONTS) do
        if BUILTIN_FONTS[k] == path and not fs:SetFont(path, 12, "") then BUILTIN_FONTS[k] = BUILTIN_FONTS.Default end
    end
end

local function ResolveFont(key)
    if not key or key == "" then return BUILTIN_FONTS["Default"] end
    if BUILTIN_FONTS[key] then
        if Bars.cyrPending and Bars.CYR_FONTS[key] then Bars.ProveCyrFonts() end
        return BUILTIN_FONTS[key]
    end
    local lsm = GetLSM()
    if lsm then
        local path = lsm:Fetch("font", key, true)
        if path then return path end
    end
    -- a name no media addon has registered yet: asked again later
    if Bars.FontMissed then Bars.FontMissed(key) end
    return BUILTIN_FONTS["Default"]
end
-- Also used by the icon texts.
Bars.ResolveFont = ResolveFont

local live = {}          -- [barId] = entry
function Bars.EntryOf(id) return live[id] end
local sharedArmed = false
local lsmOwner, lsmHooked = {}, false   -- the media library's callback owner

-- defined with the runtimes below; the resource cast-preview and swing
-- handlers close over it
local ForEach

-- Levels over the fill (F), bottom to top. The aura composition (Bars.AuraRung):
-- the game's buttons draw nothing and share F+1, the base fill is on F+2 and each
-- layer one over the last: up to 15 (5 flip bands = 10, a max-colour layer, 3
-- time covers, the shade) = F+17, the re-show cover on F+18. Then the border
-- style's frame, the bar glows, a while-missing glow's button over its glow,
-- a kind's own marks that ride a frame of their own (a swing bar's off-hand
-- mark and label, a resource bar's recharge countdowns), and the overlay host
-- (ticks, texts) over all of them.
Bars.LADDER = { aura = 1, auraTop = 18, border = 19, glow = 20, missBtn = 21, marks = 22, overlay = 23,
    -- an aura bar's stack text rides a host one over the overlay; the "0"
    -- shown while its aura is missing sits on that rung, its button one over
    stkZero = 24, zeroBtn = 25,
    -- a resource bar: its colour rules' layers from here up (two rungs each,
    -- Bars\AD_ResColors.lua), and the cost preview and regen marks over them
    rule = 10, fillMarks = 18,
    -- a ranged swing bar's windup overlay, just over its fill
    windup = 2,
    -- a castbar's empowered stage colours, just over its fill
    stages = 2 }

-- The texture the picker window is trying on one bar: read before the
-- record, so the bar shows it without a write (Bars.PreviewTexture).
local texPreview

local function R(rec, section, field)
    local p = texPreview
    if p and p.id == rec.id and p.field == field and p.section == section then return p.key end
    return Store.Resolve(rec, section, field)
end

-- A cooldown bar's ready words as drawn: the shipped "Ready" in the client's
-- words, a text the bar sets itself exactly as typed. Worked out only when
-- the words or their owner change, so a fight costs two compares.
function Bars.ReadyWords(entry, rec)
    local v = R(rec, "text", "readyText") or "Ready"
    local o = rec.o and rec.o.text
    local own = o ~= nil and o.readyText ~= nil
    if entry.readyRaw ~= v or entry.readyOwn ~= own then
        entry.readyRaw, entry.readyOwn = v, own
        local T = NS.AT and NS.AT.Tr
        entry.readyShown = (not own and v == "Ready" and T) and T(v) or v
    end
    return entry.readyShown
end

-- A preview frame carries _adPxRef, the real bar's frame, and measures in its
-- pixels, so a zoomed preview keeps the real bar's proportions.
local function Px(f)
    if not (AT and AT.Px) then return 1 end
    return AT.Px((f and f._adPxRef) or f)
end

-- A border n real pixels thick, never thinner than one screen pixel of f
-- (a zoomed-out preview would draw it too thin to show).
function Bars.StripPx(f, n)
    if not n or n <= 0 then return 0 end
    local own = (AT and AT.Px) and AT.Px(f) or 1
    return math.max(Px(f) * n, own)
end

local function IsEditMode()
    local LE = NS.LayoutEngine
    return (LE and LE.IsEditMode and LE.IsEditMode()) and true or false
end

-- How many of a section's three bands are in use (1-3; absent = all three).
-- top: the section's own cap (stack colors take five, power colors four, the rest three)
local function BandCount(rec, section, field, top)
    top = top or 3
    local n = tonumber(R(rec, section, field)) or 3
    if n < 1 then n = 1 elseif n > top then n = top end
    return math.floor(n)
end

-- Shell: background, 1px strip border, inset fill, overlay host. Strips keep
-- the default texel sampling: SetSnapToPixelGrid can collapse a 1px strip to
-- nothing, and a backdrop edge drops a side at fractional positions.

local function BuildShell(holder)
    local f = CreateFrame("Frame", nil, holder)
    f:SetAllPoints(holder)
    f:EnableMouse(false)

    -- the drawn box: the frame less the fill's equal-parts trim (Bars.PlaceBox)
    local box = CreateFrame("Frame", nil, f)
    box:SetAllPoints(f)
    box:EnableMouse(false)
    f.box = box

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(box)
    f.bg = bg

    local edges = {}
    for _, k in ipairs(EDGE_KEYS) do
        edges[k] = f:CreateTexture(nil, "BORDER")
    end
    edges.top:SetPoint("TOPLEFT", box, "TOPLEFT")
    edges.top:SetPoint("TOPRIGHT", box, "TOPRIGHT")
    edges.bottom:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT")
    edges.bottom:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT")
    edges.left:SetPoint("TOPLEFT", box, "TOPLEFT")
    edges.left:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT")
    edges.right:SetPoint("TOPRIGHT", box, "TOPRIGHT")
    edges.right:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT")
    f.edges = edges

    local fill = CreateFrame("StatusBar", nil, f)
    fill:SetStatusBarTexture(WHITE)
    fill:SetStatusBarColor(1, 1, 1, 1)
    -- A StatusBar with no range renders full. Start every bar empty so one the
    -- engine is not driving yet reads as idle, not as a full aura.
    fill:SetMinMaxValues(0, 1)
    fill:SetValue(0)
    local tex = fill:GetStatusBarTexture()
    -- Exact-edge sampling on the fill, so slot boundaries land where the math
    -- puts them (only 1px strips need the default sampling).
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    f.fill = fill
    f.fillTex = tex

    local overlay = CreateFrame("Frame", nil, f)
    overlay:SetAllPoints(fill)
    -- Above the charge-slot stack, the aura colour layers, the border, the
    -- glows and a kind's marks on frames of their own.
    overlay:SetFrameLevel(fill:GetFrameLevel() + Bars.LADDER.overlay)
    f.overlay = overlay

    -- Sheen: a plain texture over the fill (statusbar fill textures drop a
    -- gradient on redraw). Aura bars put theirs on the engine-drawn fill.
    local sheen = overlay:CreateTexture(nil, "BACKGROUND")
    sheen:SetAllPoints(tex)
    sheen:SetTexture(WHITE)
    if sheen.SetGradient and CreateColor then
        sheen:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.22), CreateColor(1, 1, 1, 0.14))
    else
        sheen:SetAlpha(0)
    end
    f.sheen = sheen

    f.dividers = {}
    f.ticks = {}
    f.texts = {}

    -- Divider stride and recharge slot width come from the live fill width,
    -- which is unresolved on the first build and can change at any time.
    f:SetScript("OnSizeChanged", function(self)
        if self._adResize then self._adResize() end
    end)

    return f
end

-- Ring bars (fill.shape "ring", Schema.BarRing): the fill is a ring picture
-- the game fills radially (StatusBar Radial mode) from the same timer; the
-- background is that picture dimmed. No sheen. An aura ring's colours, a stack
-- bar's segments and the tick marks are arcs of the turn (Bars\AD_RingStack.lua).
-- inner / outer radius per thickness, as ring_bars.lua draws them (thin to thick)
Bars.RING_RATIO = { xthin = 0.93, thin = 0.86, slim = 0.82, narrow = 0.78, medium = 0.72, bold = 0.63, thick = 0.54 }
Bars.RING_ART = {}
for key in pairs(Bars.RING_RATIO) do
    Bars.RING_ART[key] = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Rings\\AD_Ring_" .. key
end
function Bars.RingOn(rec)
    local RM = Enum and Enum.StatusBarRenderMode
    return RM ~= nil and RM.Radial ~= nil and NS.Schema.BarRing(rec)
end
function Bars.RingArt(rec)
    return Bars.RING_ART[R(rec, "fill", "ringThick")] or Bars.RING_ART.medium
end
-- A ring's border: a band of the border colour from its inner edge less the
-- thickness to its outer edge plus it, with the ring's own band cut out, so
-- only its two edges show. Three masks: the disc (outside), the hole (inside,
-- its rect pulled in so its circle shrinks by the thickness), the cut (the
-- ring). RING_INNER: inner / outer radius, as ring_bars.lua draws them.
Bars.RING_DIR = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Rings\\"
Bars.RING_DISC = Bars.RING_DIR .. "AD_RingDisc"
Bars.RING_INNER = {}
for key, k in pairs(Bars.RING_RATIO) do Bars.RING_INNER[key] = k * 127 / 128 end
function Bars.RingEdge(frame)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    t:SetTexture(WHITE)
    t._adMasks = {}
    for i = 1, 3 do
        local m = frame:CreateMaskTexture()
        t:AddMaskTexture(m)
        t._adMasks[i] = m
    end
    return t
end
function Bars.PlaceRingCuts(hole, cut, fill, rec, b)
    local key = R(rec, "fill", "ringThick")
    if not Bars.RING_ART[key] then key = "medium" end
    local d = b / Bars.RING_INNER[key]
    hole:SetTexture(Bars.RING_DIR .. "AD_RingHole_" .. key, "CLAMPTOWHITE", "CLAMPTOWHITE")
    hole:ClearAllPoints()
    hole:SetPoint("TOPLEFT", fill, "TOPLEFT", d, -d)
    hole:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -d, d)
    cut:SetTexture(Bars.RING_DIR .. "AD_RingCut_" .. key, "CLAMPTOWHITE", "CLAMPTOWHITE")
    cut:ClearAllPoints()
    cut:SetAllPoints(fill)
end
-- outer: the bar's rect; fill: the ring's (pulled in by the thickness b)
function Bars.PlaceRingEdge(t, outer, fill, rec, b, c, on)
    if not (t and on) then
        if t then t:Hide() end
        return
    end
    local m = t._adMasks
    m[1]:SetTexture(Bars.RING_DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m[1]:ClearAllPoints()
    m[1]:SetAllPoints(outer)
    Bars.PlaceRingCuts(m[2], m[3], fill, rec, b)
    t:ClearAllPoints()
    t:SetAllPoints(outer)
    t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    t:Show()
end
-- The render mode, and on a ring where it starts and which way it runs:
-- degrees clockwise from the top; the texture's offset counts from the bottom.
-- The end offset keeps the game's default, the whole turn: it measures from
-- the start, so the start's own value there drew half a ring.
function Bars.DressRing(bar, tex, rec, on)
    local RM = Enum and Enum.StatusBarRenderMode
    if not (bar.SetRenderMode and RM) then return end
    bar:SetRenderMode(on and RM.Radial or RM.Linear)
    if on and tex and tex.SetRadialProgressBarStartOffset then
        local off = (((tonumber(R(rec, "fill", "ringStart")) or 0) + 180) % 360) / 360
        tex:SetRadialProgressBarStartOffset(off)
        tex:SetRadialProgressBarReverse(R(rec, "fill", "ringDir") == "ccw")
        tex:SetRadialProgressBarFeather(0)
    elseif not on and bar._adRing and tex and tex.ClearRadialProgressBar then
        tex:ClearRadialProgressBar()
    end
    bar._adRing = on or nil
end

local function BarColorOf(rec)
    local c = R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 }
    return c[1], c[2], c[3], c[4] or 1
end

-- An aura composition may give the base fill a band colour (the segmented style
-- paints the top band from the base).
local function FillBaseColor(entry)
    local c = entry.auraFillColor
    if c then return c[1], c[2], c[3], c[4] or 1 end
    return BarColorOf(entry.rec)
end

-- Bar math: pure helpers, exported on Bars for the offline harness.

-- Each stack its own colour, where a bar draws a cell per stack: [i] = stack
-- i's colour, a hole = the bar's own; nil while the bar colours by steps.
-- (text: for the stack number, whatever the fill does)
function Bars.StackEach(rec, text)
    if R(rec, "stackcolors", "scEnabled") ~= true or not NS.Schema.EachStackOn(rec) then return nil end
    if not text and not Bars.StackFillOn(rec) then return nil end
    return NS.Schema.StackList(R(rec, "stackcolors", "scEachColors"))
end

-- the stack-colour bands of an aura stack bar: sorted ascending, each
-- { from = stack, color }, only bands inside (1, max]; nil when off. Equal
-- starts keep the later band.
local function StackBands(rec, maxStacks, text)
    if R(rec, "stackcolors", "scEnabled") ~= true or Bars.StackEach(rec, text) then return nil end
    if not text and not Bars.StackFillOn(rec) then return nil end
    local list = {}
    for i = 2, 1 + BandCount(rec, "stackcolors", "scCount", NS.Schema.STACK_COLORS) do
        local v = R(rec, "stackcolors", "sc" .. i .. "Value") or 0
        if v > 1 and v <= maxStacks then
            list[#list + 1] = { from = v, n = i,
                color = R(rec, "stackcolors", "sc" .. i .. "Color") or { 1, 1, 1, 1 } }
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.from < b.from end)
    local out = {}
    for _, b in ipairs(list) do
        if out[#out] and out[#out].from == b.from then out[#out] = b else out[#out + 1] = b end
    end
    return out
end
Bars.StackBands = StackBands

-- Stacks' Fill color: off, its steps colour the number alone
function Bars.StackFillOn(rec) return R(rec, "stackcolors", "scFill") ~= false end
-- the fill's colour at the maximum, or nil
function Bars.StackMaxColor(rec, text)
    if R(rec, "stackcolors", "maxColorEnabled") ~= true then return nil end
    if not text and not Bars.StackFillOn(rec) then return nil end
    return R(rec, "stackcolors", "maxColor") or { 0, 1, 0, 1 }
end

-- The stack number's colours (Stacks' Text color): { from, color } from the
-- lowest count up, color false on the text's own; nil while it is off.
function Bars.StackTextBands(rec, maxStacks)
    if R(rec, "stackcolors", "scText") ~= true then return nil end
    local M = math.max(1, math.floor(tonumber(maxStacks) or 1))
    local top = Bars.StackMaxColor(rec, true)
    local out = {}
    local function Add(from, color)
        if not (top and from >= M) then out[#out + 1] = { from = from, color = color } end
    end
    local each = Bars.StackEach(rec, true)
    if each then
        for i = 1, M do Add(i, each[i] or false) end
    else
        for _, b in ipairs(StackBands(rec, M, true) or {}) do Add(b.from, b.color) end
    end
    if top then out[#out + 1] = { from = M, color = top } end
    return #out > 0 and out or nil
end

-- The number of a bar whose count Lua can read (a Custom bar, a totem bar, the
-- preview): the colour of the highest step reached, else its own.
function Bars.PaintStackText(e, count, maxStacks)
    local fs = e.shell and e.shell.texts and e.shell.texts.stk
    if not fs then return end
    local c
    for _, b in ipairs(Bars.StackTextBands(e.rec, maxStacks) or {}) do
        if count >= b.from then c = b.color or nil end
    end
    if not c and not e.stkTinted then return end
    e.stkTinted = c ~= nil or nil
    c = c or R(e.rec, "text", "stkColor") or { 0.95, 0.97, 1, 1 }
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

-- A count Lua can read (a Custom stack bar's): the colour the whole fill
-- wears, the highest step reached, nil for the bar's own.
-- On a folded bar (half = its stacks per lap) the second answer is the second
-- lap's colour: a step past the middle colours that lap alone.
function Bars.StackFlipColor(rec, count, maxStacks, half)
    local M = math.max(1, tonumber(maxStacks) or 1)
    local c, lap = nil, half and (R(rec, "stacklook", "foldColor") or { 1, 0.5, 0, 1 }) or nil
    for _, b in ipairs(StackBands(rec, M) or {}) do
        if count >= b.from then
            if half and b.from > half then lap = b.color else c = b.color end
        end
    end
    if count >= M and Bars.StackMaxColor(rec) then
        c = Bars.StackMaxColor(rec)
        if half then lap = c end
    end
    return c, lap
end

-- The second lap of a bar whose count Lua reads (a custom bar, the preview):
-- one fill over the bar's own, from the middle on. No half: it goes.
function Bars.LapBar(entry, half, count, color)
    local lb = entry.lapBar
    if not half then
        if lb then lb:Hide() end
        return
    end
    local shell, rec = entry.shell, entry.rec
    if not lb then
        lb = CreateFrame("StatusBar", nil, shell)
        entry.lapBar = lb
    end
    lb:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
    lb:ClearAllPoints()
    lb:SetAllPoints(shell.fill)
    local ring = Bars.RingOn(rec)
    lb:SetOrientation(not ring and R(rec, "fill", "orientation") == "VERTICAL" and "VERTICAL" or "HORIZONTAL")
    lb:SetReverseFill(not ring and R(rec, "fill", "reverseFill") == true)
    local path = ring and Bars.RingArt(rec) or ResolveBarTexture(R(rec, "fill", "texture"))
    if entry.lapPath ~= path then
        entry.lapPath = path
        lb:SetStatusBarTexture(path)
    end
    Bars.DressRing(lb, lb:GetStatusBarTexture(), rec, ring)
    lb:SetMinMaxValues(half, 2 * half)
    lb:SetValue(count)
    lb:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
    lb:Show()
end

-- A step's colour on the time text: its own, else the step's fill colour.
function Bars.StepText(rec, i, color)
    return R(rec, "thresholds", "thresh" .. i .. "Text") or color
end

-- Blend between steps: each step's colour is reached at its time, and above the
-- highest one the bar's own fades in over the gap to the step under it (over
-- its own length when it is alone), and is there by a full bar where the full
-- time is known.
function Bars.BlendOn(rec)
    return R(rec, "thresholds", "threshBlend") == true and rec.barKind ~= "aura"
end
function Bars.BlendLead(bands, full)
    local n = #bands
    local top = bands[n].value
    local lead = (n > 1 and top > bands[n - 1].value) and (top - bands[n - 1].value) or top
    if full then lead = math.max(math.min(lead, full - top), 1e-4) end
    return lead
end
function Bars.Mix(a, b, k)
    return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k,
        (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * k
end
-- The blended colour at `x` left, for a time that is plain. bands = lowest
-- first; key = "color" or "text"; rest = the bar's own past them; full = the
-- whole time, or nil.
function Bars.BlendAt(bands, x, key, rest, full)
    local a = bands[1]
    if x <= a.value then return Bars.Mix(a[key], a[key], 0) end
    for i = 2, #bands do
        local b = bands[i]
        if x <= b.value then return Bars.Mix(a[key], b[key], (x - a.value) / (b.value - a.value)) end
        a = b
    end
    return Bars.Mix(a[key], rest, math.min(1, (x - a.value) / Bars.BlendLead(bands, full)))
end

-- The time bands of a duration bar, sorted ascending by fraction of the full
-- duration (0 = expired): each { f, secs, color, text }; nil when off. `ref` is the
-- full duration in seconds the values convert against (seconds mode needs it
-- for the fraction, percent mode for the seconds).
local function DurationBands(rec, ref)
    if R(rec, "thresholds", "threshEnabled") ~= true then return nil end
    local asSec = R(rec, "thresholds", "threshAsSeconds") ~= false
    ref = tonumber(ref) or 0
    local list = {}
    for i = 2, 1 + BandCount(rec, "thresholds", "threshCount") do
        local v = R(rec, "thresholds", "thresh" .. i .. "Value") or 0
        if v > 0 then
            local f, secs
            if asSec then
                secs = v
                f = ref > 0 and (v / ref) or nil
            else
                f = v / 100
                secs = ref > 0 and (v / 100 * ref) or nil
            end
            if f and f > 0.001 and f < 0.999 then
                local c = R(rec, "thresholds", "thresh" .. i .. "Color") or { 1, 1, 1, 1 }
                list[#list + 1] = { f = f, secs = secs, color = c, text = Bars.StepText(rec, i, c) }
            end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.f < b.f end)
    local out = {}
    for _, b in ipairs(list) do
        if out[#out] and math.abs(out[#out].f - b.f) < 0.0005 then out[#out] = b else out[#out + 1] = b end
    end
    return out
end
Bars.DurationBands = DurationBands

-- Time left's Fill color effect: off leaves the fill to the other colours
-- while the steps still colour the text.
function Bars.TimeFillOn(rec)
    return R(rec, "thresholds", "threshFill") ~= false
end

-- An aura stack bar ordered Stacks above Time left: a stack colour beats a
-- time band while both hold.
function Bars.StacksAbove(rec)
    return Store.BarFxFirst(rec, "Stacks", "Time left") == true
end

-- A folded stack bar's stacks per lap (half its maximum, an odd one rounded
-- up, as a resource bar's fold); nil while it runs straight through.
function Bars.FoldHalf(rec, maxStacks)
    local M = tonumber(maxStacks) or 0
    if M < 2 or R(rec, "stacklook", "foldOn") ~= true or not NS.Schema.StackFoldable(rec) then return nil end
    if rec.barKind == "aura" and Bars.StackSegmented(rec) then return nil end
    return math.ceil(M / 2)
end

-- Aura stack composition: the extra engine-driven fills a bar needs and where
-- they sit. Each layer: { kind, minA, maxA (the engine's applications window),
-- x0, x1 (fractions of the bar), color, imm }; every layer starts at count 0,
-- so the engine never hides one (a fill first shown mid-fight drew one stale
-- frame, the bar flashing full at the first threshold after a reload) and the
-- geometry alone decides what shows:
--   band  = a saturating overlay on [x0..x1], full at maxA
--   track = a full-length fill masked to [f..1] (side "high"): paints [f..count]
--   step  = an overhanging fill masked to [0..f]: empty below maxA, full at it
--           (its edge crosses the window between maxA - 1 and maxA: pv, span)
--   a step with long = 2 is a folded bar's second lap: two bars long, its
--           origin one bar before the start, so its edge enters past the middle
-- Returns the layers and the base fill colour.
local function StackLayerPlan(rec, maxStacks, segmented)
    -- A step filling the window [0..f] once the count reaches T: on the
    -- window's scale its edge sits at span * (count / T - pv), so -1.1 at
    -- T - 1 (empty) and +1.1 from T (full), a margin each side.
    local function StackStep(T, f, color)
        return { kind = "step", side = "low", f = f, pv = (T - 0.5) / T, span = 2.2 * T,
            minA = 0, maxA = T, x0 = 0, x1 = f, color = color, imm = true }
    end
    local M = math.max(1, maxStacks or 1)
    local bands = StackBands(rec, M)
    local layers = {}
    local baseColor = R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 }
    local fillColor = baseColor
    local half = not segmented and Bars.FoldHalf(rec, M) or nil
    local lapped = false
    local function Lap(f, side, color)
        layers[#layers + 1] = { kind = "step", side = side, f = f, pv = 0.5, long = 2, minA = 0, maxA = 2 * half,
            x0 = (side == "high") and f or 0, x1 = 1, color = color }
    end
    -- the second lap over every colour of the first, under its own
    local function SecondLap()
        if half and not lapped then
            lapped = true
            Lap(1, "low", R(rec, "stacklook", "foldColor") or { 1, 0.5, 0, 1 })
        end
    end
    if bands then
        if segmented then
            -- Position colouring: the base paints the top band's colour
            -- and each boundary gets a saturating overlay painting the
            -- colour below it over [0 .. boundary); the largest boundary
            -- at the bottom of the stack, the smallest on top.
            fillColor = bands[#bands].color
            for k = #bands, 1, -1 do
                local T = bands[k].from
                layers[#layers + 1] = { kind = "band", minA = 0, maxA = T - 1,
                    x0 = 0, x1 = (T - 1) / M,
                    color = (k > 1) and bands[k - 1].color or baseColor }
            end
        else
            -- Flip colouring: at count >= T the whole fill takes the band
            -- colour. P paints [T .. count]; Q paints [0 .. T] once the count
            -- reaches T (the wipe hides inside one integer step). Higher
            -- bands draw on top.
            local full = half or M
            for k = 1, #bands do
                local T, c = bands[k].from, bands[k].color
                if half and T > half then
                    -- past the middle a step colours the second lap alone
                    SecondLap()
                    local f = (T - half) / half
                    if f < 1 then Lap(f, "high", c) end
                    layers[#layers + 1] = StackStep(T, f, c)
                elseif half then
                    if T < full then
                        layers[#layers + 1] = { kind = "track", side = "high", f = T / full, minA = 0, maxA = full,
                            x0 = T / full, x1 = 1, color = c }
                    end
                    layers[#layers + 1] = StackStep(T, T / full, c)
                elseif T < M then
                    layers[#layers + 1] = { kind = "track", side = "high", f = T / M, minA = 0, maxA = M,
                        x0 = T / M, x1 = 1, color = c }
                    layers[#layers + 1] = StackStep(T, T / M, c)
                else
                    layers[#layers + 1] = StackStep(T, 1, c)
                end
            end
        end
    end
    SecondLap()
    -- offered where the setting is (clients with the applications window)
    if Bars.StackMaxColor(rec) and NS.AuraAppWindow == true then
        -- continuous: the whole fill at max; segmented: the last segment
        local c = Bars.StackMaxColor(rec)
        if segmented then
            layers[#layers + 1] = { kind = "track", side = "high", f = (M - 1) / M, minA = 0, maxA = M,
                x0 = (M - 1) / M, x1 = 1, color = c, imm = true }
        else
            layers[#layers + 1] = StackStep(M, 1, c)
        end
    end
    return layers, fillColor
end
Bars.StackLayerPlan = StackLayerPlan

-- A step's mask edge past its window: one pixel into the next band (same
-- colour, so no gap shows), but cut exactly at the bar's end, where its
-- overhang runs on and that pixel would sit on the border.
function Bars.StepMaskFar(L)
    return (L and L.f or 0) >= 0.9999 and "exact" or "over"
end

-- Colour by position (each cell keeps its band) or the flip model; clients
-- without the applications window keep position colouring, as they always had.
function Bars.StackSegmented(rec)
    return NS.AuraAppWindow ~= true or R(rec, "stacklook", "style") == "banded"
        or R(rec, "stackcolors", "scPosition") == true
end

-- Segmented aura stack bars: one cell per stack, each its own fill the game lights
-- from its stack window (i - 1 .. i), whole pixels apart. Off on a ring (its
-- segments are arcs), past 20 stacks, and on clients with no stack window.
Bars.SEG_MAX = 20
function Bars.AuraSegmented(entry)
    local rec = entry and entry.rec
    if not (rec and rec.barKind == "aura" and entry.mode == "stack") then return false end
    if NS.AuraAppWindow ~= true or R(rec, "stacklook", "style") ~= "segmented" then return false end
    if Bars.RingOn and Bars.RingOn(rec) then return false end
    -- the reader is a local defined further down: through its export, at run time
    local M = tonumber(Bars.MaxStacksFor and Bars.MaxStacksFor(rec)) or 5
    return M <= Bars.SEG_MAX
end

-- The cells, each in its stack's colour: the base, a stack colour from its
-- count on, Max stacks on the last.
function Bars.StackCellPlan(rec, maxStacks)
    local M = math.max(1, maxStacks or 1)
    local base = R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 }
    local bands, each = StackBands(rec, M), Bars.StackEach(rec)
    local maxC = Bars.StackMaxColor(rec)
    local over = NS.Schema.SegOverlap(rec) or nil
    local layers = {}
    for i = 1, M do
        local c = each and each[i] or base
        for _, b in ipairs(bands or {}) do
            if b.from <= i then c = b.color end
        end
        if maxC and i == M then c = maxC end
        layers[i] = { kind = "cell", i = i, n = M, minA = i - 1, maxA = i,
            x0 = (i - 1) / M, x1 = i / M, color = c, imm = true, over = over }
    end
    return layers, base
end

-- Cell i's span in whole physical pixels along a fill of totalPx pixels: the
-- room left after the gaps is shared by one rounding, so every gap is exactly
-- gapPx, every cell within a pixel of the others, and the last ends at the end.
-- A gap under 0 overlaps them, each start still a pixel past the one before.
function Bars.SegSpan(i, n, totalPx, gapPx)
    gapPx = math.max(gapPx, math.min(0, n - totalPx))
    local room = math.max(n, totalPx - (n - 1) * gapPx)
    -- every cell the same width; the pixels n does not divide go to the ends
    local w = math.floor(room / n)
    local a = math.floor((room - w * n) / 2) + (i - 1) * (w + gapPx)
    return a, a + w
end

-- Aura duration composition. Each layer is a full fill clipped by a mask
-- (AuraMaskRect). Fractions are of the full duration; a drain bar paints the
-- remaining fraction from the origin, a fill bar the elapsed fraction. Each
-- layer: { kind = "track"|"step", side = "low"|"high", f, color, imm }:
--   track = a full-length fill clipped to one side of f (follows the base)
--   step  = an overhanging fill clipped to [0..f]: empty below f, full above
--           it, the whole window crossed within 0.05% of the aura's life.
local function DurationLayerPlan(bands, drain, baseColor)
    if not bands or #bands == 0 then return nil end
    local layers, n = {}, #bands
    if drain then
        -- Base c0; track(low, f_i, c_i) for i = n..1, then step(low, f_i,
        -- the colour above f_i) for i = 1..n. Below f_1 the top track wins;
        -- between f_i and f_i+1 step_i repaints [0..X_i] in c_i+1 exactly where
        -- track_i+1 already paints c_i+1; above f_n step_n restores the base.
        for i = n, 1, -1 do
            layers[#layers + 1] = { kind = "track", side = "low", f = bands[i].f, color = bands[i].color }
        end
        for i = 1, n do
            layers[#layers + 1] = { kind = "step", side = "low", f = bands[i].f,
                color = (i < n) and bands[i + 1].color or baseColor, imm = true }
        end
    else
        -- Fill (value = elapsed): band i applies once elapsed >= 1 - f_i.
        -- Pairs from the least urgent up: track(high, q_i) paints the fill
        -- beyond q_i, step(low, q_i) covers [0..q_i] once it is reached.
        for i = n, 1, -1 do
            local q = 1 - bands[i].f
            layers[#layers + 1] = { kind = "track", side = "high", f = q, color = bands[i].color }
            layers[#layers + 1] = { kind = "step", side = "low", f = q, color = bands[i].color, imm = true }
        end
    end
    return layers
end
Bars.DurationLayerPlan = DurationLayerPlan

-- Time left colours on a stack bar, over its stack colours: per band, the
-- stack fill in the band's colour (kind "tcover"), seen through a mask that a
-- hidden time step opens once the time left is under the band. The least
-- urgent band first, so the most urgent draws on top.
-- Stacks above Time left (second return true): the covers go under every
-- layer that paints a stack colour. Flip: under all of them, so a time band
-- shows only while no step holds. Position: the base fill wears the top
-- colour, so the covers ride over the base-coloured cells under the first
-- step only (a saturating window like that step's own overlay), under the
-- max colour's segment.
function Bars.TimeCoverPlan(layers, rec, M, segmented)
    if not Bars.TimeFillOn(rec) then return layers end
    local bands = DurationBands(rec, R(rec, "thresholds", "threshRef") or 30)
    if not bands then return layers end
    local above = #layers > 0 and Bars.StacksAbove(rec)
    local top, x1, at = M, 1, #layers + 1
    if above then
        at = 1
        if segmented then
            local sb = StackBands(rec, M)
            top = (sb and sb[1].from or M) - 1
            -- no cell keeps the base colour: a stack colour always wins
            if top < 1 then return layers, true end
            x1 = top / M
            while layers[at] and layers[at].kind == "band" do at = at + 1 end
        end
    end
    for i = #bands, 1, -1 do
        table.insert(layers, at, { kind = "tcover", f = bands[i].f, minA = 0, maxA = top,
            x0 = 0, x1 = x1, color = bands[i].color })
        at = at + 1
    end
    return layers, above
end

-- tick positions as fractions of the bar (0 < p < 1) from the ticks section.
-- unitMax = the bar's full value in its own unit (stacks / seconds / power)
-- or nil when unknown; integerUnit = discrete units; costs = extra fractions
-- already resolved (resource spell costs). Custom mode also returns from[i]:
-- the nth number typed that mark i draws (0 = a cost mark), which Color each
-- tick paints by; every other mode wears one colour.
local function TickFractions(rec, unitMax, integerUnit, costs)
    if R(rec, "ticks", "ticksShow") ~= true then return nil end
    local mode = R(rec, "ticks", "tickMode") or "percent"
    -- "pertick" marks come in through costs from a player castbar; a push or
    -- a unit change can leave the value on any other bar
    if mode == "pertick" and not (rec.barKind == "cast"
        and ((rec.driver and rec.driver.unit) or "player") == "player") then
        mode = "percent"
    end
    local out, src = {}, {}
    local function add(p, k)
        if p and p > 0.0005 and p < 0.9995 then
            out[#out + 1] = p
            src[#src + 1] = k or 0
        end
    end
    if mode == "all" then
        -- one per unit while that is a sane count, else percent steps
        if unitMax and integerUnit and unitMax >= 2 and unitMax <= 60 then
            for i = 1, math.floor(unitMax) - 1 do add(i / unitMax) end
        else
            mode = "percent"
        end
    end
    if mode == "percent" then
        local pct = R(rec, "ticks", "tickPercent") or 25
        if pct < 1 then pct = 1 end
        for i = 1, math.floor(100 / pct) do add(i * pct / 100) end
    elseif mode == "custom" then
        local asPct = R(rec, "ticks", "tickAsPercent") == true
        local scale = R(rec, "ticks", "tickScale") or 0
        if scale <= 0 then scale = unitMax or 0 end
        for k, n in ipairs(NS.Schema.TickValues(R(rec, "ticks", "tickValues"))) do
            if asPct then add(n / 100, k) elseif scale > 0 then add(n / scale, k) end
        end
    end
    for _, p in ipairs(costs or {}) do add(p, 0) end
    if #out == 0 then return nil end
    -- in spot order; a spot several numbers share keeps the lowest of them
    -- and wears the colour of the first one typed
    local order = {}
    for i = 1, #out do order[i] = i end
    table.sort(order, function(a, b)
        if out[a] ~= out[b] then return out[a] < out[b] end
        return a < b
    end)
    local dd, from = {}, {}
    for _, i in ipairs(order) do
        local p, k, n = out[i], src[i], #dd
        if n == 0 or math.abs(dd[n] - p) > 0.0005 then
            dd[n + 1], from[n + 1] = p, k
        elseif k > 0 and (from[n] == 0 or k < from[n]) then
            from[n] = k
        end
    end
    return dd, (mode == "custom") and from or nil
end
Bars.TickFractions = TickFractions

-- Text runs: flat-prefixed fields in Schema.bar.text. pin: the run whose
-- PinTo / PinTarget it follows (Ready and texts 2 and 3 ride with their first).

local TEXT_DEFS = {
    { key = "dur",   pin = "dur", show = "durShow",   size = "durSize",   anchor = "durAnchor",
      x = "durOffsetX", y = "durOffsetY", colour = "durColor", outline = "durOutline", shadow = "durShadow",
      strata = "durStrata" },
    { key = "stk",   pin = "stk", show = "stkShow",   size = "stkSize",   anchor = "stkAnchor",
      x = "stkOffsetX", y = "stkOffsetY", colour = "stkColor", outline = "stkOutline", shadow = "stkShadow",
      strata = "stkStrata" },
    { key = "name",  pin = "name", show = "nameShow",  size = "nameSize",  anchor = "nameAnchor",
      x = "nameOffsetX", y = "nameOffsetY", colour = "nameColor", outline = "nameOutline", shadow = "nameShadow",
      strata = "nameStrata" },
    -- a target's or focus's castbar: its name, and who it casts at (Bars\AD_CastUnit.lua)
    { key = "caster", pin = "caster", other = true, show = "casterShow", size = "casterSize", anchor = "casterAnchor",
      x = "casterOffsetX", y = "casterOffsetY", colour = "casterColor", outline = "casterOutline", shadow = "casterShadow",
      strata = "casterStrata" },
    { key = "castAt", pin = "castAt", other = true, show = "castAtShow", size = "castAtSize", anchor = "castAtAnchor",
      x = "castAtOffsetX", y = "castAtOffsetY", colour = "castAtColor", outline = "castAtOutline", shadow = "castAtShadow",
      strata = "castAtStrata" },
    -- ready shares the duration text's styling, and its place until it has one
    { key = "ready", pin = "dur", show = "readyShow", size = "durSize",   anchor = "readyAnchor",
      x = "readyOffsetX", y = "readyOffsetY", colour = "readyColor", outline = "durOutline", shadow = "durShadow",
      strata = "durStrata" },
    -- own run: a resource bar has no duration run to borrow and no stack run
    { key = "res",   pin = "res", show = "resShow",   size = "resSize",   anchor = "resAnchor",
      x = "resOffsetX", y = "resOffsetY", colour = "resColor", outline = "resOutline", shadow = "resShadow",
      strata = "resStrata" },
    { key = "hp",    pin = "hp", show = "hpShow",    size = "hpSize",    anchor = "hpAnchor",
      x = "hpOffsetX", y = "hpOffsetY", colour = "hpColor", outline = "hpOutline", shadow = "hpShadow",
      strata = "hpStrata" },
    -- Texts 2 and 3 of a resource or health bar, shown while its text count
    -- reaches them; they share text 1's outline and shadow.
    { key = "res2", pin = "res", show = "resShow", countField = "resCount", count = 2, size = "res2Size",
      anchor = "res2Anchor", x = "res2OffsetX", y = "res2OffsetY", colour = "res2Color",
      outline = "resOutline", shadow = "resShadow", strata = "resStrata" },
    { key = "res3", pin = "res", show = "resShow", countField = "resCount", count = 3, size = "res3Size",
      anchor = "res3Anchor", x = "res3OffsetX", y = "res3OffsetY", colour = "res3Color",
      outline = "resOutline", shadow = "resShadow", strata = "resStrata" },
    { key = "hp2", pin = "hp", show = "hpShow", countField = "hpCount", count = 2, size = "hp2Size",
      anchor = "hp2Anchor", x = "hp2OffsetX", y = "hp2OffsetY", colour = "hp2Color",
      outline = "hpOutline", shadow = "hpShadow", strata = "hpStrata" },
    { key = "hp3", pin = "hp", show = "hpShow", countField = "hpCount", count = 3, size = "hp3Size",
      anchor = "hp3Anchor", x = "hp3OffsetX", y = "hp3OffsetY", colour = "hp3Color",
      outline = "hpOutline", shadow = "hpShadow", strata = "hpStrata" },
}
local TEXT_DEF_BY_KEY = {}
for _, def in ipairs(TEXT_DEFS) do TEXT_DEF_BY_KEY[def.key] = def end

-- Each text run owns a Font object its strings inherit; face, size, outline and
-- shadow are written to the object, so every string using it re-renders. That
-- reaches engine-bound aura texts while their buttons are forbidden in combat,
-- and the Cooldown widget, which re-applies its countdown font on every start,
-- takes ours through SetCountdownFont.
local fontObjects = {}      -- [name] = Font
local function FontObjectFor(entry, runKey)
    if not CreateFont then return nil end
    local name = "ArcUIv2BarFont_" .. tostring(entry.rec.id) .. "_" .. runKey
    local fo = fontObjects[name]
    if not fo then
        fo = CreateFont(name)
        fontObjects[name] = fo
    end
    return fo
end

-- The game loads a font file only once a shown text draws with it, so the path
-- goes straight onto our texts: a test on a hidden string reads the old face
-- for a file nothing has drawn yet, and waiting on that answer would keep the
-- file from ever loading.
local function ProvenFontPath(path)
    if type(path) == "string" and path ~= "" then return path end
    return BUILTIN_FONTS["Default"]
end
-- A named font for any text (icons too): its file, or the default face while
-- the name waits for its media addon.
function Bars.FontFor(key)
    return ProvenFontPath(ResolveFont(key), 12, "")
end

-- the recipe written to the run's Font object (or, on a client without
-- CreateFont, straight onto the string); returns the object
local function FontRecipe(entry, runKey, size, outline, shadow, fs)
    local rec = entry.rec
    size = size or 12
    local flags = (outline and outline ~= "NONE") and outline or ""
    local path = ProvenFontPath(ResolveFont(R(rec, "text", "font")), size, flags)
    local fo = FontObjectFor(entry, runKey)
    local target = fo or fs
    if not target then return nil end
    target:SetFont(path, size, flags)
    if shadow then
        target:SetShadowColor(0, 0, 0, 1)
        target:SetShadowOffset(1, -1)
    else
        target:SetShadowOffset(0, 0)
    end
    return fo
end

local function StyleFont(fs, entry, runKey, size, outline, shadow)
    local fo = FontRecipe(entry, runKey, size, outline, shadow, fs)
    if fo and fs:GetFontObject() ~= fo then fs:SetFontObject(fo) end
    return fo
end

-- Aura texts inherit their Font objects, so refreshing the objects reaches them
-- even while the engine forbids the buttons.
local function RefreshAuraFonts(entry)
    local rec = entry.rec
    for _, key in ipairs({ "dur", "stk" }) do
        local def = TEXT_DEF_BY_KEY[key]
        FontRecipe(entry, key, R(rec, "text", def.size) or 12,
            R(rec, "text", def.outline) or "OUTLINE", R(rec, "text", def.shadow) == true, nil)
    end
end

-- text anchors: the nine frame points, plus the OUTER family that hangs the
-- text off the bar's edge (above / below / left / right)
local OUTER_POINTS = {
    OUTERTOP = { "BOTTOM", "TOP" }, OUTERBOTTOM = { "TOP", "BOTTOM" },
    OUTERLEFT = { "RIGHT", "LEFT" }, OUTERRIGHT = { "LEFT", "RIGHT" },
    -- The corners: the text's near corner on the bar's far corner, so it runs
    -- inward along the edge (above-left reads left to right).
    OUTERTOPLEFT = { "BOTTOMLEFT", "TOPLEFT" }, OUTERTOPRIGHT = { "BOTTOMRIGHT", "TOPRIGHT" },
    OUTERBOTTOMLEFT = { "TOPLEFT", "BOTTOMLEFT" }, OUTERBOTTOMRIGHT = { "TOPRIGHT", "BOTTOMRIGHT" },
}
-- a kind's pinned text keeps the same point pairs (Bars\AD_SpecialBar.lua)
Bars.OUTER_POINTS = OUTER_POINTS
local function PlaceText(fs, host, anchor, x, y)
    fs:ClearAllPoints()
    local o = OUTER_POINTS[anchor]
    if o then
        fs:SetPoint(o[1], host, o[2], x or 0, y or 0)
    else
        anchor = anchor or "CENTER"
        fs:SetPoint(anchor, host, anchor, x or 0, y or 0)
    end
end

-- defined in the cooldown section; the text and icon builders need them early
local SpellIDFor, CooldownRefSeconds

-- Countdown colour bands in seconds, for the shared formatter. Percent
-- thresholds convert against the cooldown reference or the aura's duration.
local function TextBands(entry)
    local rec = entry.rec
    if R(rec, "thresholds", "threshEnabled") ~= true
        or R(rec, "thresholds", "threshText") ~= true then return nil end
    local ref
    if entry.kind == "aura" then
        ref = R(rec, "thresholds", "threshRef") or 30
    else
        -- The same reference as the fill curve and the tick scale
        -- (CooldownRefSeconds), else 30 s, so the three always agree.
        ref = (CooldownRefSeconds and CooldownRefSeconds(entry)) or 30
    end
    local bands = DurationBands(rec, ref)
    if not bands then return nil end
    -- Haste moves a length the game tells at almost every cast, and each colour
    -- recipe is kept: a share's step goes to a tenth of a second, and the full
    -- time, which only shapes a blend's top, to a half.
    local told = entry.kind == "cooldown" and ref == entry.cdLenPlain
    local share = told and R(rec, "thresholds", "threshAsSeconds") == false
    if told then ref = math.floor(ref * 2 + 0.5) / 2 end
    local out = {}
    for _, b in ipairs(bands) do
        local t = b.secs
        if t and share then t = math.floor(t * 10 + 0.5) / 10 end
        -- two steps on one tenth: the lower one covers both
        if t and t > 0 and not (out[#out] and out[#out].t == t) then
            out[#out + 1] = { t = t, c = b.text, value = t, text = b.text }
        end
    end
    if #out == 0 then return nil end
    if Bars.BlendOn(rec) then return Bars.BlendRules(out, R(rec, "text", "durColor") or { 0.95, 0.97, 1, 1 }, ref) end
    return out
end
-- The same blend as a curve's points, for a time the game keeps.
function Bars.BlendPoints(curve, bands, key, rest, full)
    local was
    local function Put(x, c)
        if x == was then return end
        was = x
        curve:AddPoint(x, CreateColor(c[1], c[2], c[3], c[4] or 1))
    end
    Put(0, bands[1][key])
    for _, b in ipairs(bands) do Put(b.value, b[key]) end
    local past = bands[#bands].value + Bars.BlendLead(bands, full)
    Put(past, rest)
    Put(past + 1e6, rest)
end
-- The countdown's format takes a colour per stretch of time, so a blend is a
-- run of short stretches between two steps, each in the colour of its middle.
Bars.BLEND_RUNS = 8
function Bars.BlendRules(bands, rest, full)
    local out, N = { { t = bands[1].t, c = bands[1].c } }, Bars.BLEND_RUNS
    for i = 1, #bands do
        local lo = bands[i].t
        local hi = bands[i + 1] and bands[i + 1].t or lo + Bars.BlendLead(bands, full)
        for k = 1, N do
            out[#out + 1] = { t = lo + (hi - lo) * k / N,
                c = { Bars.BlendAt(bands, lo + (hi - lo) * (k - 0.5) / N, "text", rest, full) } }
        end
    end
    return out
end

-- Whether a text run renders. Store.Resolve ignores `kinds`, so a run that does
-- not apply to this bar kind still resolves to its default and would render an
-- empty fontstring; this uses the options panel's rule. A cooldown bar's
-- duration text is drawn by its Cooldown widget.
local function TextRunWanted(entry, def)
    local rec = entry.rec
    local want = R(rec, "text", def.show)
    if want == nil then want = false end
    local secDef = NS.Schema and NS.Schema.bar and NS.Schema.bar.text
    if want and secDef and NS.Schema.Applies then
        local fDef = secDef.fields and secDef.fields[def.show]
        if not NS.Schema.Applies(fDef, secDef, entry.kind, rec.barMode) then
            want = false
        end
    end
    if def.key == "dur" and entry.kind == "cooldown" then want = false end
    if want and def.other and not (NS.Schema and NS.Schema.OtherCast(rec)) then want = false end
    if want and def.countField and (R(rec, "text", def.countField) or 1) < def.count then
        want = false
    end
    return want
end

-- The custom name text, or nil; it wins over the bar's name and the unit's.
local function BarCustomName(rec)
    local v = R(rec, "text", "nameText")
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

-- The bar's own timer rounding, else the Settings choice.
local function BarRounding(rec)
    local v = R(rec, "text", "durRounding")
    if v == "up" or v == "down" then return v end
    return (NS.Factory and NS.Factory.TimerRounding and NS.Factory.TimerRounding()) or "up"
end

-- The countdown text's style on the Cooldown that draws it. slot names its pin
-- and strata hosts; on = the frame its anchor counts from.
function Bars.StyleCountdown(entry, cd, slot, on, show)
    local shell, rec = entry.shell, entry.rec
    cd:SetHideCountdownNumbers(not show)
    -- Decimals and colour bands come from the shared formatter, applied by
    -- the engine to the real remaining time. Pushed only on change (the
    -- Factory caches by recipe, so identity is the signature); nil = stock.
    if cd.SetCountdownFormatter then
        local fmt
        local decOn = show and R(rec, "text", "durDecimalsEnabled") == true
        local bands = show and TextBands(entry) or nil
        -- TimerFormatter: the options recipe, or a plain one when the
        -- Settings > Timers rounding is "down" (the stock rounds up)
        if NS.Factory and NS.Factory.TimerFormatter then
            fmt = NS.Factory.TimerFormatter(
                decOn and (R(rec, "text", "durDecimalThreshold") or 10) or 0, bands,
                show and (R(rec, "text", "durAbbrev") or 0) or 0, nil, BarRounding(rec))
        end
        local sig = fmt or "stock"
        if cd._adFmtSig ~= sig then
            cd._adFmtSig = sig
            cd:SetCountdownFormatter(fmt)
        end
    end
    local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
    if fs then
        if show then
            local fo = StyleFont(fs, entry, "durcd", R(rec, "text", "durSize") or 12,
                R(rec, "text", "durOutline") or "OUTLINE",
                R(rec, "text", "durShadow") == true)
            -- the widget re-applies its countdown Font object on every
            -- cooldown start: hand it ours by name and the face sticks
            if fo and cd.SetCountdownFont and cd._adFontName ~= fo:GetName() then
                cd._adFontName = fo:GetName()
                cd:SetCountdownFont(fo:GetName())
            end
            local c = R(rec, "text", "durColor") or { 0.95, 0.97, 1, 1 }
            fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            local an = R(rec, "text", "durAnchor") or "RIGHT"
            local dx, dy = R(rec, "text", "durOffsetX"), R(rec, "text", "durOffsetY")
            -- pinned, it rides a carrier under the widget, which still hides
            -- it with itself (the editor's preview keeps it on the bar)
            local TA = NS.TextAnchor
            if TA and not entry.isPreview then
                local o = OUTER_POINTS[an]
                TA.Place(fs, shell, "bar:" .. slot, R(rec, "text", "durPinTo"), R(rec, "text", "durPinTarget"),
                    o and o[1] or an, o and o[2] or an, dx or 0, dy or 0,
                    function() PlaceText(fs, on, an, dx, dy) end)
            else
                PlaceText(fs, on, an, dx, dy)
            end
            if NS.TextDrag and not entry.isPreview then
                NS.TextDrag.Note(fs, rec, "bar", "text", "durOffsetX", "durOffsetY", 1, shell)
            end
            -- the countdown on its own strata: a child of the widget, which
            -- keeps driving it (the editor's preview keeps it home)
            if TA and TA.Strata then
                TA.Strata(shell, fs, "bar:" .. slot, (not entry.isPreview) and R(rec, "text", "durStrata") or nil,
                    cd)
            end
        end
    end
end

local function ApplyTexts(entry)
    local shell, rec = entry.shell, entry.rec
    for _, def in ipairs(TEXT_DEFS) do
        local fs = shell.texts[def.key]
        local want = TextRunWanted(entry, def)
        -- Aura duration and stack texts are engine bindings on the button; only
        -- the editor preview (no engine button) writes them here.
        if entry.kind == "aura" and not entry.isPreview and (def.key == "dur" or def.key == "stk") then
            want = false
        end
        if want and not fs then
            fs = shell.overlay:CreateFontString(nil, "OVERLAY")
            fs:SetWordWrap(false)
            shell.texts[def.key] = fs
        end
        if fs then
            if want then
                StyleFont(fs, entry, def.key, R(rec, "text", def.size) or 12,
                    R(rec, "text", def.outline) or "OUTLINE",
                    R(rec, "text", def.shadow) == true)
                local c = R(rec, "text", def.colour) or { 1, 1, 1, 1 }
                fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
                local an = R(rec, "text", def.anchor) or "CENTER"
                local tx, ty = R(rec, "text", def.x) or 0, R(rec, "text", def.y) or 0
                -- the Ready words stand where the countdown ends
                local on = def.key == "ready" and Bars.ChargeBox(entry) or shell.overlay
                -- a run may ride another frame (Core\AD_TextAnchor.lua); the
                -- editor's preview bar always keeps it on the bar
                local TA = (not entry.isPreview) and NS.TextAnchor or nil
                if TA then
                    local o = OUTER_POINTS[an]
                    TA.Place(fs, shell, "bar:" .. def.key, R(rec, "text", def.pin .. "PinTo"),
                        R(rec, "text", def.pin .. "PinTarget"), o and o[1] or an, o and o[2] or an, tx, ty,
                        function() PlaceText(fs, on, an, tx, ty) end)
                else
                    PlaceText(fs, on, an, tx, ty)
                end
                if TA and TA.Strata then
                    TA.Strata(shell, fs, "bar:" .. def.key, R(rec, "text", def.strata), shell.overlay)
                end
                if NS.TextDrag and not entry.isPreview then
                    NS.TextDrag.Note(fs, rec, "bar", "text", def.x, def.y, 1, shell)
                end
                fs:Show()
            else
                fs:SetText("")
                fs:Hide()
            end
        end
    end
    -- Static text, except a health bar's live unit name (HB.Name writes it) and
    -- a registered kind that writes its own (a cast bar's spell).
    local nameFS = shell.texts.name
    local customName = BarCustomName(rec)
    local ownKind = Bars.KINDS[entry.kind]
    if nameFS and nameFS:IsShown() and (customName or not ((entry.kind == "health"
        and (R(rec, "text", "nameSource") or "unit") == "unit")
        or (ownKind and ownKind.ownsName))) then
        nameFS:SetText(customName or rec.name or "")
    end

    -- A durObj's remaining time is secret and cannot become a string in Lua,
    -- so a Cooldown widget with the swipe off renders the countdown C-side from
    -- the same durObj; its fontstring takes the bar's duration-text style.
    if entry.durCD then
        -- on a ring each charge has its own copy (Bars\AD_RingStack.lua)
        local own = Bars.Ring and Bars.Ring.OwnTexts(entry)
        -- on the bar, or on the charge that refills
        Bars.StyleCountdown(entry, entry.durCD, "durcd", Bars.ChargeBox(entry) or entry.durCD,
            not own and R(rec, "text", "durShow") ~= false)
        if Bars.Ring then Bars.Ring.StyleCountdowns(entry) end
    end
    -- a charge count in its colour for a spell that can't be used
    if entry.kind == "cooldown" and Bars.StackUsable then Bars.StackUsable.Styled(entry) end
end

-- "Stack hides at zero": a charge count is secret in restricted content, so
-- `count == 0` throws. C_StringUtil.TruncateWhenZero blanks a zero without Lua
-- reading it (the icons do the same for hideChargeAtZero).
local function StackCount(rec, count)
    if count ~= nil and R(rec, "text", "stkHideAtZero") == true and (not NS.Caps or NS.Caps.OK(count, "Format"))
        and C_StringUtil and C_StringUtil.TruncateWhenZero then
        return C_StringUtil.TruncateWhenZero(count)
    end
    return count
end

local function SetRunText(shell, key, value)
    local fs = shell.texts[key]
    if fs and fs:IsShown() then
        -- SetText is a secret-safe sink; callers may pass secret counts
        fs:SetText(value)
    end
end

-- Segments: n-1 dividers straddling each boundary, on the overlay host

local function LayoutDividers(shell, rec, n)
    if Bars.RectHidden(shell.fill) then return end   -- pinned to a nameplate
    local show = R(rec, "segments", "segmentsShow")
    local count = (show and n and n > 1) and (n - 1) or 0
    -- Along the fill axis: a vertical bar's segments stack bottom to top.
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local len = (vertical and shell.fill:GetHeight() or shell.fill:GetWidth()) or 0
    local stride = (count > 0 and len > 0) and (len / n) or 0
    local c = R(rec, "segments", "dividerColor") or { 0.039, 0.067, 0.125, 1 }
    -- segmentSpacing is the divider's width in whole physical pixels, down to
    -- one, placed like a tick mark (LayoutTicks): snapped to its pixel, edges
    -- on whole pixels, an odd width's spare pixel right of it or below it.
    local px = Px(shell)
    local k = math.max(1, math.floor((R(rec, "segments", "segmentSpacing") or 2) + 0.5))
    local thick = Bars.StripPx(shell, k)
    local lead = vertical and (k - math.floor(k / 2)) or math.floor(k / 2)
    local lenPx = math.floor(len / px + 0.5)
    for i = 1, count do
        local d = shell.dividers[i]
        if not d then
            d = shell.overlay:CreateTexture(nil, "ARTWORK")
            shell.dividers[i] = d
        end
        d:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        d:ClearAllPoints()
        -- a fill that holds equal parts lays them part, divider, part; else on the spot
        local ev = Bars.EvenAt(lenPx, n, k, i)
        local at = (ev or (math.floor(stride * i / px + 0.5) - lead)) * px
        if vertical then
            d:SetPoint("BOTTOMLEFT", shell.fill, "BOTTOMLEFT", 0, at)
            d:SetPoint("BOTTOMRIGHT", shell.fill, "BOTTOMRIGHT", 0, at)
            d:SetHeight(thick)
        else
            d:SetPoint("TOPLEFT", shell.fill, "TOPLEFT", at, 0)
            d:SetPoint("BOTTOMLEFT", shell.fill, "BOTTOMLEFT", at, 0)
            d:SetWidth(thick)
        end
        d:Show()
    end
    for i = count + 1, #shell.dividers do
        shell.dividers[i]:Hide()
    end
end

-- Style: the single writer of a bar's styled properties

-- defined with the aura runtime; ApplyStyle re-pushes the composition's
-- styling (colours, texture, fonts) while the engine buttons are accessible
local AuraRestyle
-- defined with the aura runtime too: mirrors the shell's chrome onto the
-- button-owned copies (Hide when inactive, see AuraOwnChromeBuild)
local AuraOwnChromeSync

-- While the engine's base button owns an aura bar's chrome, the shell's copies
-- are hidden with Hide/Show, not alpha: a texture's alpha and tint share one
-- channel that SetColorTexture does not rewrite, so a border silenced by alpha
-- would stay invisible in the next edit session. The owned copies are anchored
-- from geometry, not to these originals. The icon frame uses alpha: a frame's
-- alpha is its own channel, and its regions stay anchor targets.
local function ApplyChromeOwnership(entry)
    local sh = entry.shell
    local own = entry.chromeOwned == true
    sh.bg:SetShown(not own)
    for _, k in ipairs(EDGE_KEYS) do sh.edges[k]:SetShown(not own) end
    if sh.ringEdge then sh.ringEdge:SetShown(not own and entry.ringEdge ~= nil) end
    for i = 1, entry.tickCount or 0 do
        if sh.ticks[i] then sh.ticks[i]:SetShown(not own) end
    end
    if entry.ringMarks then Bars.Ring.DrawMarks(sh.overlay, sh.fill, entry, not own) end
    if entry.iconF then entry.iconF:SetAlpha(own and 0 or 1) end
    if own then
        if sh.borderF then sh.borderF:Hide() end
        if sh.texts.name then sh.texts.name:Hide() end
    end
end

-- Bar icon: a textured square with a strip border, anchored outside the bar's
-- edge (left, right, top or bottom), so the bar's own size never changes.
local function ApplyBarIcon(entry)
    local shell, rec = entry.shell, entry.rec
    local show = R(rec, "icon", "iconShow") == true
    local f = entry.iconF
    if not show then
        if f then f:Hide() end
        return
    end
    if not f then
        f = CreateFrame("Frame", nil, shell)
        f.tex = f:CreateTexture(nil, "ARTWORK")
        f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.edges = {}
        for _, k in ipairs(EDGE_KEYS) do
            f.edges[k] = f:CreateTexture(nil, "OVERLAY")
        end
        f.edges.top:SetPoint("TOPLEFT")
        f.edges.top:SetPoint("TOPRIGHT")
        f.edges.bottom:SetPoint("BOTTOMLEFT")
        f.edges.bottom:SetPoint("BOTTOMRIGHT")
        f.edges.left:SetPoint("TOPLEFT")
        f.edges.left:SetPoint("BOTTOMLEFT")
        f.edges.right:SetPoint("TOPRIGHT")
        f.edges.right:SetPoint("BOTTOMRIGHT")
        entry.iconF = f
    end
    -- Own size by default; "Match the bar's size" follows the bar's thickness
    -- (its short side). From the settings, not the rect, snapped to whole
    -- pixels; a stored 0 also means follow.
    local size = R(rec, "icon", "iconSize") or 24
    if R(rec, "icon", "iconFollowBar") == true or size <= 0 then
        local bw = R(rec, "size", "width") or 193
        local bh = R(rec, "size", "height") or 24
        size = math.min(bw, bh) * (R(rec, "size", "scale") or 1)
    end
    local ipx = Px(shell)
    size = math.max(ipx, math.floor(size / ipx + 0.5) * ipx)
    f:SetSize(size, size)
    local side = R(rec, "icon", "iconSide") or "LEFT"
    local gap = R(rec, "icon", "iconSpacing") or 2
    local ox = R(rec, "icon", "iconOffsetX") or 0
    local oy = R(rec, "icon", "iconOffsetY") or 0
    f:ClearAllPoints()
    -- beside the drawn box, so the gap holds when the fill is trimmed
    local box = shell.box or shell
    if side == "RIGHT" then
        f:SetPoint("LEFT", box, "RIGHT", gap + ox, oy)
    elseif side == "TOP" then
        f:SetPoint("BOTTOM", box, "TOP", ox, gap + oy)
    elseif side == "BOTTOM" then
        f:SetPoint("TOP", box, "BOTTOM", ox, -gap + oy)
    else
        f:SetPoint("RIGHT", box, "LEFT", -gap + ox, oy)
    end
    local tex
    local ov = R(rec, "icon", "iconOverride") or 0
    if ov and ov > 0 then
        tex = (C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ov)) or ov -- raw-id: an art pick, not a tracked spell
    else
        local sid = SpellIDFor and SpellIDFor(rec)
        tex = sid and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)
    end
    f.tex:SetTexture(tex or 134400)
    local bOn = R(rec, "icon", "iconBorderEnabled") ~= false
    local bc = R(rec, "icon", "iconBorderColor") or { 0, 0, 0, 1 }
    local bpx = Bars.StripPx(shell, R(rec, "icon", "iconBorderThickness") or 1)
    entry.iconEdgeRGBA = { bc[1], bc[2], bc[3], bOn and (bc[4] or 1) or 0 }   -- for the owned copies
    for _, k in ipairs(EDGE_KEYS) do
        local t = f.edges[k]
        t:SetColorTexture(bc[1], bc[2], bc[3], bOn and (bc[4] or 1) or 0)
        if k == "top" or k == "bottom" then t:SetHeight(bpx) else t:SetWidth(bpx) end
    end
    local ti = bOn and bpx or 0
    f.tex:ClearAllPoints()
    f.tex:SetPoint("TOPLEFT", ti, -ti)
    f.tex:SetPoint("BOTTOMRIGHT", -ti, ti)
    f:Show()
end

-- Gradient overlay: a plain texture over the fill (statusbar fill textures do
-- not hold gradients), clear at one side and the end colour at the other (the
-- bottom for VERTICAL, the far end for HORIZONTAL). Plain sources only.
-- `path` = the fill's texture: the end colour wears it, so a strong end colour
-- keeps the bar's pattern. A turned texture keeps the plain layer: the turn is
-- the fill's own and the layer cannot follow it. `own` = an end colour worn in
-- place of the bar's (a resource bar's state row), kept as tex._adEnd.
local function ApplySheen(tex, rec, path, own)
    if not (tex.SetGradient and CreateColor) then return end
    local art = (type(path) == "string" and path ~= "" and R(rec, "fill", "rotateTexture") ~= true) and path or WHITE
    if tex._adSheenArt ~= art then
        tex._adSheenArt = art
        tex:SetTexture(art)
    end
    tex._adEnd = own
    local c = own or R(rec, "fill", "gradientColor") or { 0, 0, 0, 0.45 }
    local clear = CreateColor(c[1], c[2], c[3], 0)
    local full = CreateColor(c[1], c[2], c[3], c[4] or 0.45)
    if (R(rec, "fill", "gradientDir") or "VERTICAL") == "HORIZONTAL" then
        tex:SetGradient("HORIZONTAL", clear, full)
    else
        tex:SetGradient("VERTICAL", full, clear)
    end
end

-- Cells: a resource bar's pips, or a custom bar's stacks drawn as pips, icons
-- or segments; one renderer (LayoutPips) draws them all. nil = a plain bar.
local function CellStyle(entry)
    local rec = entry.rec
    if entry.kind == "resource" then
        return (R(rec, "resource", "style") == "pips") and "pips" or nil
    end
    -- a ring's segments are arcs (Bars\AD_RingStack.lua)
    if entry.kind == "timer" and entry.mode == "stack" and not Bars.RingOn(rec) then
        local s = R(rec, "stacklook", "style")
        if s == "pips" or s == "icons" or s == "segmented" then return s end
    end
    -- an aura bar's segments wear the same cells; the game lights their fills
    if entry.kind == "aura" and Bars.AuraSegmented(entry) then return "segmented" end
    return nil
end
Bars.CellStyle = CellStyle

-- Segments inside one border and background, the bar's own.
function Bars.SegWhole(rec)
    return NS.Schema.SegWhole(rec)
end

-- where each kind keeps its cell settings
local RES_CELL = { sec = "resource", shape = "pipShape", w = "pipWidth", h = "pipHeight", gap = "pipSpacing",
    tint = "pipEmptyTint" }
local STACK_CELL = { sec = "stacklook", shape = "cellShape", w = "cellWidth", h = "cellHeight", gap = "cellSpacing",
    tint = "cellEmptyTint" }

local function ApplyStyle(entry)
    local shell, rec = entry.shell, entry.rec

    -- Pips (one cell per item): the shell's own background, border and sheen
    -- stand down, since every cell carries them (LayoutPips).
    local cellStyle = CellStyle(entry)
    local pipsOn = cellStyle ~= nil
    entry.pipsOn = pipsOn
    local ring = Bars.RingOn(rec)
    entry.ring = ring
    -- cells that wear the background and border themselves
    local ownDress = pipsOn and not ring and not (cellStyle == "segmented" and Bars.SegWhole(rec))
    if ownDress or ring or not pipsOn then entry.segTrim = nil end

    -- The background defaults to the fill's texture, dimmed, so the empty
    -- part of the bar shows the pattern faintly; a ring's is its picture.
    local bgShow = R(rec, "look", "bgShow") ~= false and not ownDress
    local bgC = R(rec, "look", "bgColor") or { 0.039, 0.067, 0.125, 1 }
    local bgKey = R(rec, "look", "bgTexture")
    local bgPath = ring and Bars.RingArt(rec)
        or ResolveBarTexture((bgKey == nil or bgKey == "") and R(rec, "fill", "texture") or bgKey)
    shell.bg:SetTexture(bgPath)
    -- a ring's background is the ring itself, inside its border like the fill
    -- (on the whole frame it covered the outer edge and missed the inner one)
    shell.bg:ClearAllPoints()
    shell.bg:SetAllPoints(ring and shell.fill or shell.box or shell)
    -- The opacity slider is the only alpha: the colour picker cannot show the
    -- colour's own, so a hidden one would cap the slider below 100.
    local bgA = R(rec, "look", "bgAlpha") or 1
    shell.bg:SetVertexColor(bgC[1], bgC[2], bgC[3], bgShow and bgA or 0)
    -- kept for a kind that paints the same background elsewhere (a castbar's
    -- idle icon box)
    entry.bgPath, entry.bgRGBA = bgPath, { bgC[1], bgC[2], bgC[3], bgShow and bgA or 0 }

    local borderOn = R(rec, "look", "borderEnabled") ~= false and not ownDress
    local bc = R(rec, "look", "borderColor") or { 0.114, 0.165, 0.247, 1 }
    if R(rec, "look", "useClassColorBorder") == true then
        local _, tag = UnitClass("player")
        local cc = tag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[tag]
        if cc then bc = { cc.r, cc.g, cc.b, 1 } end
    end
    local th = R(rec, "look", "borderThickness") or 1
    local px = Bars.StripPx(shell, th)
    -- Border style: Flat is the 1px strips (default); any other is an edge
    -- file drawn as a backdrop at the thickness, on the border rung: over
    -- every fill layer, under the glows and the texts.
    -- A ring's border is its own ring edge (flat, the thickness, the colour).
    local edgeFile = not ring and ResolveBorder(R(rec, "look", "borderStyle")) or nil
    local strips = borderOn and not edgeFile and not ring
    -- The resolved strip colour, kept for the button-owned copies: a colour set
    -- with SetColorTexture does not read back through GetVertexColor.
    entry.edgeRGBA = { bc[1], bc[2], bc[3], strips and (bc[4] or 1) or 0 }
    for _, k in ipairs(EDGE_KEYS) do
        local t = shell.edges[k]
        t:SetColorTexture(bc[1], bc[2], bc[3], strips and (bc[4] or 1) or 0)
        if k == "top" or k == "bottom" then t:SetHeight(px) else t:SetWidth(px) end
    end
    -- An edge file's inner part is see-through (a dialog keeps its content
    -- under it), so the pattern sits outside the bar up to its drawn line, in
    -- whole pixels, and the fill keeps its size.
    local edgeOut = 0
    if borderOn and edgeFile then
        edgeOut = Bars.EdgeOut(edgeFile, px, Px(shell))
    end
    entry.edgeOut = edgeOut
    -- a ring split into segments: each may wear the background and border itself
    local ringEach = Bars.Ring ~= nil and Bars.Ring.Style(entry, entry.bgRGBA,
        borderOn and { px = px, rgba = { bc[1], bc[2], bc[3], bc[4] or 1 } } or nil)
    if ringEach then shell.bg:SetVertexColor(bgC[1], bgC[2], bgC[3], 0) end
    if borderOn and edgeFile then
        local bf = shell.borderF
        if not bf then
            bf = CreateFrame("Frame", nil, shell, BackdropTemplateMixin and "BackdropTemplate" or nil)
            bf:EnableMouse(false)
            shell.borderF = bf
        end
        bf:ClearAllPoints()
        bf:SetPoint("TOPLEFT", shell.box or shell, "TOPLEFT", -edgeOut, edgeOut)
        bf:SetPoint("BOTTOMRIGHT", shell.box or shell, "BOTTOMRIGHT", edgeOut, -edgeOut)
        bf:SetFrameLevel(shell.fill:GetFrameLevel() + Bars.LADDER.border)
        if bf.SetBackdrop then
            if bf._adEdge ~= edgeFile or bf._adSize ~= px then
                bf._adEdge, bf._adSize = edgeFile, px
                bf:SetBackdrop({ edgeFile = edgeFile, edgeSize = px })
            end
            bf:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4] or 1)
        end
        bf:Show()
    elseif shell.borderF then
        shell.borderF:Hide()
    end
    entry.borderFWanted = (borderOn and edgeFile ~= nil) or false

    -- The fill sits inside the border plus fillInset; in pips style the fill
    -- (the pip host) spans the whole frame.
    local inset = ((borderOn and not edgeFile) and px or 0)
        + ((ownDress or ring) and 0 or Px(shell) * (R(rec, "fill", "fillInset") or 0))
    -- kept for a swing bar's off-hand track, which splits this rect
    entry.fillInset = inset
    -- a counted bar's fill gives up its few spare pixels so every part is equal
    Bars.PlaceFill(entry, pipsOn or ring, true)
    -- a ring's border, kept for the button-owned copy too
    entry.ringEdge = ring and borderOn and not ringEach
        and { px = px, rgba = { bc[1], bc[2], bc[3], bc[4] or 1 } } or nil
    if entry.ringEdge and not shell.ringEdge then shell.ringEdge = Bars.RingEdge(shell) end
    if shell.ringEdge then
        Bars.PlaceRingEdge(shell.ringEdge, shell, shell.fill, rec, px, bc, entry.ringEdge ~= nil)
    end
    shell.fill:SetOrientation(ring and "HORIZONTAL" or R(rec, "fill", "orientation") or "HORIZONTAL")
    shell.fill:SetReverseFill(not ring and R(rec, "fill", "reverseFill") == true)

    -- A texture swap creates a new texture object: refresh the cached ref and
    -- re-apply sampling and the sheen anchor. While an aura composition has
    -- colour layers the base fill goes flat and its shade layer carries the
    -- texture for all of them, so no seam shows two shades.
    local texPath = (ring and Bars.RingArt(rec))
        or (entry.auraSplit and WHITE or ResolveBarTexture(R(rec, "fill", "texture")))
    if entry.texApplied ~= texPath then
        entry.texApplied = texPath
        shell.fill:SetStatusBarTexture(texPath)
        local t = shell.fill:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        shell.fillTex = t
    end
    Bars.DressRing(shell.fill, shell.fillTex, rec, ring)
    shell.sheen:ClearAllPoints()
    shell.sheen:SetAllPoints(shell.fillTex)
    ApplySheen(shell.sheen, rec, entry.texApplied)
    shell.fill:SetRotatesTexture(not ring and R(rec, "fill", "rotateTexture") == true)

    if Bars.Ring and (ring or entry.ringHost) then Bars.Ring.Layout(entry) end

    -- Fill colour goes through SetStatusBarColor, reasserted here and after
    -- every refresh write; the curve ticker owns it while it runs.
    if not entry.colorTicking then
        shell.fill:SetStatusBarColor(FillBaseColor(entry))
    end
    if entry.kind == "aura" and AuraRestyle then AuraRestyle(entry) end
    -- an aura bar's sheen rides its engine-drawn fill (AuraStyleSlot); a
    -- pips bar has no continuous fill to shade
    shell.sheen:SetShown(R(rec, "fill", "useGradient") ~= false and entry.kind ~= "aura" and not pipsOn and not ring)

    ApplyBarIcon(entry)
    ApplyTexts(entry)
    if entry.kind == "aura" then
        RefreshAuraFonts(entry)
        -- Last, so the owned copies take the freshly painted values: the
        -- shell's chrome goes silent while the button owns it.
        ApplyChromeOwnership(entry)
        if AuraOwnChromeSync then AuraOwnChromeSync(entry) end
    end
    -- a kind in its own file puts back what this pass reset while it is
    -- showing something (a castbar's spell icon and colours, mid-cast)
    local KS = Bars.KINDS[entry.kind]
    if KS and KS.Styled then KS.Styled(entry) end
    -- a main-hand swing bar's off-hand track (Bars\AD_SwingOffhand.lua)
    if entry.kind == "swing" and Bars.SwingOH then Bars.SwingOH.Styled(entry) end
    -- a swing bar's closing halves and ticks (Bars\AD_SwingClosing.lua), after
    -- the off-hand pass, which may have split the fill
    if entry.kind == "swing" and Bars.SwingClose then Bars.SwingClose.Styled(entry) end
    -- a ranged swing bar's Auto Shot windup (Bars\AD_SwingWindup.lua), after
    -- the closing pass: its mirror half gets a zone too
    if entry.kind == "swing" and Bars.SwingWindup then Bars.SwingWindup.Styled(entry) end
    -- the spark on a swing or timer bar's moving edge (Bars\AD_BarSpark.lua),
    -- after the closing pass: its mirror half gets one too
    if (entry.kind == "swing" or entry.kind == "timer") and Bars.Spark then Bars.Spark.Styled(entry) end
    -- a swing bar's out-of-range dim (Bars\AD_SwingRange.lua)
    if entry.kind == "swing" and Bars.SwingRange then Bars.SwingRange.Styled(entry) end
    -- a health bar's click area (Bars\AD_ClickUnit.lua)
    if entry.kind == "health" and Bars.ClickUnit then Bars.ClickUnit.Styled(entry) end
    -- a mana bar's five-second rule (Bars\AD_ManaRegen.lua)
    if entry.kind == "resource" and Bars.ManaRegen then Bars.ManaRegen.Styled(entry) end
    -- a main-hand swing bar's next-swing ability markers (Bars\AD_SwingAbilities.lua),
    -- they ride the main fill as the two passes above left it
    if entry.kind == "swing" and Bars.SwingAbil then Bars.SwingAbil.Styled(entry) end
    -- a swing bar's ability colours (Bars\AD_SwingColors.lua), last: its hook
    -- takes over the fill colour this pass wrote, and the closing mirror too
    if entry.kind == "swing" and Bars.SwingColor then Bars.SwingColor.Styled(entry) end
end

-- Visibility: opacity x state hides x conditions; edit mode always wins

local function ApplyVisibility(entry)
    local rec = entry.rec
    local hidden = false
    if entry.stateHidden then hidden = true end
    if IsEditMode() then hidden = false end
    local alpha
    if hidden then
        alpha = R(rec, "behavior", "hiddenAlpha") or 0
    else
        alpha = R(rec, "size", "opacity") or 1
        -- A swing bar's out-of-range dim (Bars\AD_SwingRange.lua), Blizzard's
        -- own 0.4; never in edit sessions.
        if entry.rangeDimmed and not IsEditMode() then alpha = alpha * 0.4 end
    end
    -- Conditions: 0 while the bar is inert, else its Visibility fade; 1 in edit
    -- sessions.
    if NS.Conditions then alpha = alpha * NS.Conditions.AlphaFor(rec) end
    -- a trigger on another spell's opacity (Bars\AD_BarTriggers.lua); never in edit sessions
    if Bars.Triggers and not IsEditMode() then alpha = alpha * Bars.Triggers.Alpha(entry) end
    entry.holder:SetAlpha(alpha)
    if entry.unitHeld then Bars.Units.Fade(entry) end
    if entry.kind == "aura" and entry.traceAlpha ~= alpha and not (issecretvalue and issecretvalue(alpha)) then
        entry.traceAlpha = alpha
        Bars.Trace(entry, "alpha " .. alpha .. (entry.stateHidden and " (hidden)" or ""))
    end
    -- the bar glows' lanes hang off UIParent and take this alpha (Bars\AD_BarGlow.lua)
    if Bars.Glow then Bars.Glow.Visible(entry) end
    -- so do a resource bar's colour rule layers (Bars\AD_ResColors.lua)
    if Bars.ResColor and entry.kind == "resource" then Bars.ResColor.Visible(entry) end
    -- and a bar trigger's lanes (Bars\AD_BarTriggers.lua)
    if Bars.Triggers then Bars.Triggers.Visible(entry) end
    -- a Bar Group packs on what this decided (Drivers\AD_BarGroups.lua)
    if Bars.ShownHook then Bars.ShownHook(entry) end
end

-- a bar trigger's spell turning repaints the opacity through it
Bars.ApplyVisibility = ApplyVisibility

-- The conditions module paints bars through this writer, since the holder
-- alpha is set only here; every bar kind gets Load when and Visibility.
if NS.Conditions then
    NS.Conditions.RegisterSubject("bar", {
        each = function(fn)
            for id in pairs(live) do fn(id) end
        end,
        apply = function(rec)
            local e = live[rec.id]
            if e and e.holder then ApplyVisibility(e) end
        end,
    })
end

-- Cooldown runtime: the dual-shadow model, same rules as the cooldown driver

local function MakeShadow()
    local w = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
    w:SetSize(1, 1)
    w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -100, -100)
    w:SetAlpha(0)
    w:EnableMouse(false)
    w:SetHideCountdownNumbers(true)
    w:SetDrawEdge(false)
    w:SetDrawBling(false)
    w:Show()      -- a hidden parent would freeze IsShown transitions
    return w
end

-- assigns the forward-declared local above (ApplyBarIcon closes over it)
function SpellIDFor(rec)
    if R(rec, "behavior", "gcdMode") then return GCD_SPELL end
    local d = rec.driver
    if not d then return nil end
    -- The icons' resolve on each feed: the known rank (ranked realms), then the
    -- talent override unless ignoreSpellOverride pins the spell; SPELLS_CHANGED
    -- re-feeds cover rank-ups and flips.
    return Store.RecordSpellID(d)
end

-- The plain full cooldown length (seconds) that thresholds, text bands and the
-- tick scale convert against, or nil: the typed "Cooldown length", else the
-- last plain length CooldownRefresh saw for this spell (the real, modified
-- one; secret ones are skipped), else GetSpellBaseCooldown, a legacy global
-- with no C_Spell form that is 0 for charge spells. Callers fall back to 30 s
-- (curve, text) or skip (ticks).
function CooldownRefSeconds(entry)
    local rec = entry.rec
    local typed = tonumber(R(rec, "thresholds", "threshCdSeconds")) or 0
    if typed > 0 then return typed end
    local sid = SpellIDFor(rec)
    if sid and entry.cdLenSid == sid and entry.cdLenPlain then
        return entry.cdLenPlain
    end
    if sid and GetSpellBaseCooldown then
        local ms = GetSpellBaseCooldown(sid)
        if ms and not (issecretvalue and issecretvalue(ms))
            and type(ms) == "number" and ms > 0 then
            return ms / 1000
        end
    end
    return nil
end

-- Threshold color curve (cooldown bars). The remaining time is secret, so
-- durObj:EvaluateRemainingPercent(curve) maps it C-side to a color for
-- SetVertexColor. Curves interpolate, so steps get epsilon gaps. Domain: the
-- remaining fraction, 0 = ready, 1 = full duration.

local function BuildCooldownCurve(entry)
    local rec = entry.rec
    if R(rec, "thresholds", "threshEnabled") ~= true then return nil, nil end
    -- the curve only colours the fill; the text bands are TextBands'
    if not Bars.TimeFillOn(rec) then return nil, nil end
    -- Probe the table, not just the method: indexing a missing table errors.
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then
        return nil, nil
    end
    local base = R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 }
    local asSec = R(rec, "thresholds", "threshAsSeconds") ~= false
    -- Seconds mode needs a plain reference duration to place the points:
    -- CooldownRefSeconds, else 30 s. It is part of the hash, so a newly taught
    -- length rebuilds the curve. Percent mode needs none and is exact.
    local ref = 30
    if asSec then
        ref = CooldownRefSeconds(entry) or 30
    end
    local bands = {}
    for i = 2, 1 + BandCount(rec, "thresholds", "threshCount") do
        local v = R(rec, "thresholds", "thresh" .. i .. "Value") or 0
        if v > 0 then
            bands[#bands + 1] = {
                value = v,
                color = R(rec, "thresholds", "thresh" .. i .. "Color") or { 1, 1, 1, 1 },
            }
        end
    end
    if #bands == 0 then return nil, nil end
    table.sort(bands, function(a, b) return a.value > b.value end)

    -- the alphas too, or an opacity-only edit keeps the old curve
    local hash = (asSec and "s" or "p") .. string.format("%.1f", ref)
    for _, b in ipairs(bands) do
        hash = hash .. string.format("|%g:%.2f,%.2f,%.2f,%.2f", b.value, b.color[1], b.color[2], b.color[3],
            b.color[4] or 1)
    end
    hash = hash .. string.format("|%.2f,%.2f,%.2f,%.2f", base[1], base[2], base[3], base[4] or 1)
    local blend = Bars.BlendOn(rec)
    if blend then hash = hash .. "|blend" end
    if entry.curve and entry.curveHash == hash then return entry.curve, hash end

    local curve = C_CurveUtil.CreateColorCurve()
    local EPS = 0.0001
    if blend then
        local up = {}
        for i = #bands, 1, -1 do
            up[#up + 1] = { value = asSec and (bands[i].value / ref) or (bands[i].value / 100), color = bands[i].color }
        end
        Bars.BlendPoints(curve, up, "color", base, 1)
        return curve, hash
    end
    local lowest = bands[#bands]
    curve:AddPoint(0, CreateColor(lowest.color[1], lowest.color[2], lowest.color[3], lowest.color[4] or 1))
    for i = #bands, 1, -1 do
        local b = bands[i]
        local pct = asSec and (b.value / ref) or (b.value / 100)
        if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
        local nextC = (i == 1) and base or bands[i - 1].color
        if pct > EPS then
            curve:AddPoint(pct - EPS, CreateColor(b.color[1], b.color[2], b.color[3], b.color[4] or 1))
        end
        curve:AddPoint(pct, CreateColor(nextC[1], nextC[2], nextC[3], nextC[4] or 1))
    end
    curve:AddPoint(1, CreateColor(base[1], base[2], base[3], base[4] or 1))
    return curve, hash
end

-- A charge bar's own colour per charge: [i] = colour, one never picked wears
-- the bar's; nil while the option is off.
function Bars.ChargeColors(rec)
    if R(rec, "segments", "chargeColorsOn") ~= true then return nil end
    return NS.Schema.StackList(R(rec, "segments", "chargeColors"))
end

-- Reassert the base colors on every colored surface: the restore path after
-- the curve ticker, and the per-refresh writer for stack slots.
local function ReassertBaseColors(entry)
    local rec = entry.rec
    local r, g, b, a = BarColorOf(rec)
    entry.shell.fill:SetStatusBarColor(r, g, b, a)
    if entry.slotList then
        local rcOn = R(rec, "segments", "rechargeColorEnabled") == true
        local rc = rcOn and (R(rec, "segments", "rechargeColor") or { r, g, b, 0.55 })
        local each = not rc and Bars.ChargeColors(rec) or nil
        for i = 1, entry.slots or 0 do
            local s = entry.slotList[i]
            if s then
                local c = rc or (each and each[i])
                if c then
                    s.recharge:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
                else
                    s.recharge:SetStatusBarColor(r, g, b, a)
                end
            end
        end
    end
end

local function StopColorTicker(entry, restore)
    if entry.colorTicking then
        entry.colorTicking = nil
        entry.shell.fill:SetScript("OnUpdate", nil)
    end
    if restore then ReassertBaseColors(entry) end
end

local function StartColorTicker(entry)
    local sid = SpellIDFor(entry.rec)
    if not (sid and entry.curve) then return end
    -- the fallback animator owns the fill's OnUpdate slot; curve colors sit
    -- out while it drives (degraded mode on clients without the timer API)
    if entry.fbRunning then return end
    -- The source (charge or plain cooldown) is fixed at setup and every tick
    -- takes a fresh durObj from it; switching sources mid-run flickers. Stack
    -- mode colors each slot's recharge texture (the SetStatusBarColor channel).
    local useCharge = entry.isCharge
    local targets = {}
    if entry.mode == "stack" and entry.slotList then
        for i = 1, entry.slots or 0 do
            local s = entry.slotList[i]
            if s then targets[#targets + 1] = s.recharge:GetStatusBarTexture() end
        end
    else
        targets[1] = entry.shell.fillTex
    end
    if #targets == 0 then return end
    entry.colorTicking = true
    local acc = 1   -- first frame paints immediately
    entry.shell.fill:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.05 then return end   -- 20fps: color bands, not motion
        acc = 0
        local durObj
        if useCharge then
            durObj = C_Spell.GetSpellChargeDuration and C_Spell.GetSpellChargeDuration(sid, true)
        else
            durObj = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(sid, true)
        end
        if durObj then
            local col
            if NS.Caps then col = NS.Caps.LeftShare(durObj, entry.curve)
            else col = durObj:EvaluateRemainingPercent(entry.curve) end
            if col then
                -- all four: a three-value write resets the texture's alpha to 1
                for i = 1, #targets do
                    targets[i]:SetVertexColor(col:GetRGBA())
                end
            end
        end
    end)
end

local function CooldownBuild(entry)
    local shell = entry.shell
    entry.sCD = entry.sCD or MakeShadow()
    entry.sCharge = entry.sCharge or MakeShadow()

    -- Cooldown expiry fires no reliable event, so the shadow's OnCooldownDone
    -- triggers a refresh (nothing is read in the hook), coalesced so a Clear()
    -- inside our own feed cannot re-enter the refresh synchronously.
    if not entry.doneHooked then
        entry.doneHooked = true
        local barId = entry.rec.id
        local function onDone()
            local e2 = live[barId]
            if not e2 or e2.feeding then return end
            Events.Coalesce("adbars_done" .. barId, function()
                if live[barId] then Bars.Refresh(barId) end
            end)
        end
        NS.Shadows.Scripts(entry.sCD, { OnCooldownDone = onDone })
        NS.Shadows.Scripts(entry.sCharge, { OnCooldownDone = onDone })
    end

    if not entry.slotHost then
        entry.slotHost = CreateFrame("Frame", nil, shell)
        entry.slotHost:SetAllPoints(shell.fill)
        entry.slotHost:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
        entry.slotList = {}
    end

    if not entry.durCD then
        -- Text only: the client renders the countdown from a secret durObj.
        local dcd = CreateFrame("Cooldown", nil, shell.overlay, "CooldownFrameTemplate")
        dcd:SetAllPoints(shell.overlay)
        dcd:SetDrawSwipe(false)
        dcd:SetDrawEdge(false)
        dcd:SetDrawBling(false)
        dcd:SetHideCountdownNumbers(false)
        -- The widget draws numbers only above its minimum duration, which hides
        -- a 2 s cooldown by default. The GCD never reaches it (ignoreGCD feed).
        if dcd.SetMinimumCountdownDuration then dcd:SetMinimumCountdownDuration(0) end
        dcd:EnableMouse(false)
        dcd:Show()
        entry.durCD = dcd
    end
end

-- Charge-slot model (stack mode). Each slot: a dim bg texture, a rechargeBar
-- (engine-fed, level +1) and a fullBar (level +2) whose min/max (i-0.5, i) and
-- SetValue(count) render full or empty straight from the possibly secret count,
-- with no Lua compare. An offscreen 1px detector per slot shares the min/max;
-- its texture width is piped into the next slot's SetAlpha, so only the active
-- refill slot shows past the full ones.

local function EnsureSlot(entry, i)
    local s = entry.slotList[i]
    if s then return s end
    local host = entry.slotHost
    s = {}
    s.bg = host:CreateTexture(nil, "BACKGROUND")
    s.recharge = CreateFrame("StatusBar", nil, host)
    s.recharge:SetFrameLevel(host:GetFrameLevel() + 1)
    s.recharge:SetMinMaxValues(0, 1)
    s.recharge:SetValue(0)
    s.full = CreateFrame("StatusBar", nil, host)
    s.full:SetFrameLevel(host:GetFrameLevel() + 2)
    s.full:SetMinMaxValues(i - 0.5, i)
    s.full:SetValue(0)
    -- Slot gradient (the shell sheen rides the continuous fill, which stack
    -- mode never paints), re-anchored when LayoutSlots swaps the texture.
    s.sheen = s.full:CreateTexture(nil, "OVERLAY")
    s.sheen:SetTexture(WHITE)
    if not (s.sheen.SetGradient and CreateColor) then s.sheen:SetAlpha(0) end
    s.detector = CreateFrame("StatusBar", nil, UIParent)
    s.detector:SetSize(1, 10)
    s.detector:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -500, 500)
    s.detector:SetStatusBarTexture(WHITE)
    s.detector:SetStatusBarColor(1, 1, 1, 1)
    s.detector:SetAlpha(0)
    s.detector:SetMinMaxValues(i - 0.5, i)
    s.detector:SetValue(0)
    s.detector:Show()
    s.detectorTex = s.detector:GetStatusBarTexture()
    entry.slotList[i] = s
    return s
end

-- The whole pixels between two charges. Under 0 they share that much of their
-- border, never more than it is thick: past that two borders would cross.
function Bars.ChargeGap(rec)
    local g = math.floor((tonumber(R(rec, "segments", "segmentSpacing")) or 1) + 0.5)
    if g >= 0 then return g end
    if R(rec, "segments", "chargeBorderOn") ~= true then return 0 end
    local th = math.floor((tonumber(R(rec, "segments", "chargeBorderThickness")) or 1) + 0.5)
    return -math.min(-g, math.max(1, th))
end

-- One charge's border: strips inside its box, whole pixels, the sides between
-- the top and the bottom so a see-through colour is even at the corners. `cut`
-- is what the charge before already draws of it.
function Bars.ChargeEdge(entry, s, w, h, on, cut)
    local f = s.edge
    if not on then
        if f then f:Hide() end
        return
    end
    if not f then
        f = CreateFrame("Frame", nil, entry.slotHost)
        f:EnableMouse(false)
        f:SetAllPoints(s.bg)
        for k = 1, 4 do f[k] = f:CreateTexture(nil, "OVERLAY") end
        s.edge = f
    end
    f:SetFrameLevel(entry.shell.fill:GetFrameLevel() + Bars.LADDER.border)
    local rec, px = entry.rec, Px(entry.shell)
    local c = R(rec, "segments", "chargeBorderColor") or { 0, 0, 0, 1 }
    local half = math.floor(math.min(w, h) / px / 2 + 0.01) * px
    local th = math.max(px, math.min(Bars.StripPx(entry.shell, R(rec, "segments", "chargeBorderThickness") or 1), half))
    for k = 1, 4 do
        local t = f[k]
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        t:ClearAllPoints()
        if k <= 2 then
            local side = (k == 1) and "TOP" or "BOTTOM"
            t:SetPoint(side .. "LEFT", f, side .. "LEFT", cut, 0)
            t:SetSize(math.max(px, w - cut), th)
            t:SetShown(k == 1 or h > th)
        else
            local side = (k == 3) and "LEFT" or "RIGHT"
            local own = (k == 3) and th - cut or th
            t:SetPoint("TOP" .. side, f, "TOP" .. side, (k == 3) and cut or 0, -th)
            t:SetSize(math.max(px, own), math.max(px, h - 2 * th))
            t:SetShown(h - 2 * th > px / 2 and own > px / 2 and (k == 3 or w > th))
        end
    end
    f:Show()
end

-- The charge that refills, as a box for the countdown: one charge wide, on the
-- edge of a hidden bar the count fills, so nothing is read. That bar starts one
-- charge early (no charges left still has an edge) and ends at the last one.
function Bars.ChargeBox(entry)
    if entry.mode ~= "stack" or not entry.slotHost
        or R(entry.rec, "text", "durOnCharge") ~= true then return nil end
    local box = entry.chargeBox
    if not box then
        local bar = CreateFrame("StatusBar", nil, entry.slotHost)
        bar:SetStatusBarTexture(WHITE)
        bar:SetStatusBarColor(1, 1, 1, 0)
        bar:SetMinMaxValues(-1, 0)
        bar:SetValue(0)
        local t = bar:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        box = CreateFrame("Frame", nil, bar)
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", t, "TOPRIGHT", 0, 0)
        box.bar = bar
        entry.chargeBox = box
    end
    if entry.ring and Bars.Ring then return Bars.Ring.LastBox(entry) end
    return box
end

local function HideSlots(entry)
    for _, s in pairs(entry.slotList or {}) do
        if s.edge then s.edge:Hide() end
        s.bg:Hide()
        s.recharge:Hide()
        s.full:Hide()
        s.detector:SetValue(0)
    end
    if Bars.Ring then Bars.Ring.SlotsOff(entry, 1) end
end

local function LayoutSlots(entry)
    if entry.mode ~= "stack" or not entry.slotHost then return end
    local rec = entry.rec
    local n = entry.slots or 1
    if entry.ring and Bars.Ring then
        for i = 1, n do EnsureSlot(entry, i) end
        for i = n + 1, #entry.slotList do
            local s = entry.slotList[i]
            s.recharge:Hide()
            s.full:Hide()
            s.detector:SetValue(0)
        end
        Bars.Ring.Slots(entry, n, R(rec, "segments", "segmentsShow") ~= false and Bars.ChargeGap(rec) or 0)
        return
    end
    if entry.ringMid then Bars.Ring.SlotsOff(entry, 1) end
    if Bars.RectHidden(entry.shell.fill) then return end   -- pinned to a nameplate
    local totalW = entry.shell.fill:GetWidth() or 0
    local totalH = entry.shell.fill:GetHeight() or 0
    if totalW <= 0 or totalH <= 0 then return end
    local px = Px(entry.shell)
    local gap = 0
    if n > 1 and R(rec, "segments", "segmentsShow") ~= false then
        gap = Bars.ChargeGap(rec)
        if gap < 0 then
            -- no more than half a charge, as thick as its border gets
            gap = -math.min(Bars.StripPx(entry.shell, -gap),
                math.floor(math.min(totalW / n, totalH) / px / 2 + 0.01) * px)
        else
            gap = gap * px
        end
    end
    local slotW = math.max((totalW - gap * (n - 1)) / n, 1)
    local texPath = ResolveBarTexture(R(rec, "fill", "texture"))
    -- the slot backgrounds follow the bar's Background block: its texture
    -- (the fill's by default) and its toggle (off = alpha 0, like the shell)
    local bgKey = R(rec, "look", "bgTexture")
    local bgTex = ResolveBarTexture((bgKey == nil or bgKey == "") and R(rec, "fill", "texture") or bgKey)
    local bgC = R(rec, "look", "bgColor") or { 0.039, 0.067, 0.125, 1 }
    local bgA = (R(rec, "look", "bgShow") ~= false) and (R(rec, "look", "bgAlpha") or 1) or 0
    local rot = R(rec, "fill", "rotateTexture") == true
    local gradientOn = R(rec, "fill", "useGradient") ~= false
    local step = slotW + gap
    local box = Bars.ChargeBox(entry)
    if box then
        box:SetSize(slotW, totalH)
        box.bar:ClearAllPoints()
        box.bar:SetPoint("TOPLEFT", entry.slotHost, "TOPLEFT", -step, 0)
        box.bar:SetSize(step * n, totalH)
        box.bar:SetMinMaxValues(-1, n - 1)
    end
    local edgeOn = R(rec, "segments", "chargeBorderOn") == true
    for i = 1, n do
        local s = EnsureSlot(entry, i)
        local x, w = (i - 1) * step, slotW
        if edgeOn then
            -- parts that may differ by a pixel: a border still wants whole ones
            local right = math.floor((x + slotW) / px + 0.5) * px
            x = math.floor(x / px + 0.5) * px
            w = math.max(px, right - x)
        end
        s.bg:ClearAllPoints()
        s.bg:SetPoint("TOPLEFT", entry.slotHost, "TOPLEFT", x, 0)
        s.bg:SetSize(w, totalH)
        s.bg:SetTexture(bgTex)
        s.bg:SetVertexColor(bgC[1], bgC[2], bgC[3], bgA)
        s.bg:Show()
        for _, sb in ipairs({ s.recharge, s.full }) do
            sb:ClearAllPoints()
            sb:SetPoint("TOPLEFT", entry.slotHost, "TOPLEFT", x, 0)
            sb:SetSize(w, totalH)
            sb:SetOrientation("HORIZONTAL")
            sb:SetRotatesTexture(rot)
            if Bars.Ring then Bars.Ring.Flat(sb) end
            if sb._adTex ~= texPath then
                sb._adTex = texPath
                sb:SetStatusBarTexture(texPath)
                local t = sb:GetStatusBarTexture()
                if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
                if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
                if sb == s.full and s.sheen then
                    s.sheen:ClearAllPoints()
                    s.sheen:SetAllPoints(t)
                end
            end
            sb:Show()
        end
        if s.sheen then
            ApplySheen(s.sheen, rec, texPath)
            s.sheen:SetShown(gradientOn)
        end
        Bars.ChargeEdge(entry, s, w, totalH, edgeOn, (i > 1 and gap < 0) and -gap or 0)
    end
    for i = n + 1, #entry.slotList do
        local s = entry.slotList[i]
        if s.edge then s.edge:Hide() end
        s.bg:Hide()
        s.recharge:Hide()
        s.full:Hide()
        s.detector:SetValue(0)
    end
end

-- Mode-aware geometry:
--   duration  continuous engine-driven fill, no slots
--   stack     the charge-slot model above (a single-charge spell gets one slot)
local function CooldownChargeState(entry)
    local sid = SpellIDFor(entry.rec)
    local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    -- maxCharges > 1 marks a charge spell (single-charge spells return a
    -- chargeInfo table too); maxCharges is not secret on 12.0.1 and later.
    local maxCharges = (info and info.maxCharges) or 0
    entry.isCharge = maxCharges > 1
    entry.maxCharges = entry.isCharge and maxCharges or 0

    if entry.mode == "stack" then
        local slots = entry.isCharge and maxCharges or 1
        local segs = R(entry.rec, "segments", "segmentCount") or 0
        if segs > 0 then slots = segs end     -- manual override
        entry.slots = slots
        -- the continuous fill never paints in stack mode - slots render
        entry.shell.fill:SetMinMaxValues(0, 1)
        entry.shell.fill:SetValue(0)
        LayoutSlots(entry)
        -- "/max" suffix: maxCharges is non-secret, the count is never read
        local maxFS = entry.shell.texts.stkMax
        local wantMax = entry.isCharge and R(entry.rec, "text", "stkShowMax") == true
            and R(entry.rec, "text", "stkShow") ~= false
        if wantMax and not maxFS then
            maxFS = entry.shell.overlay:CreateFontString(nil, "OVERLAY")
            entry.shell.texts.stkMax = maxFS
        end
        if maxFS then
            if wantMax and entry.shell.texts.stk then
                StyleFont(maxFS, entry, "stkMax", R(entry.rec, "text", "stkSize") or 12,
                    R(entry.rec, "text", "stkOutline") or "OUTLINE",
                    R(entry.rec, "text", "stkShadow") == true)
                local c = R(entry.rec, "text", "stkColor") or { 0.95, 0.97, 1, 1 }
                maxFS:SetTextColor(c[1], c[2], c[3], c[4] or 1)
                maxFS:ClearAllPoints()
                maxFS:SetPoint("LEFT", entry.shell.texts.stk, "RIGHT", 1, 0)
                maxFS:SetText("/" .. maxCharges)
                maxFS:Show()
            else
                maxFS:Hide()
            end
        end
    else
        entry.slots = 0
        HideSlots(entry)
        entry.shell.fill:SetMinMaxValues(0, 1)
        if entry.shell.texts.stkMax then entry.shell.texts.stkMax:Hide() end
    end
    -- charge-ness may have flipped (talent swap): the color ticker's frozen
    -- source and targets are stale - stop it, the next refresh restarts it
    StopColorTicker(entry, false)
    if Bars.StackUsable then Bars.StackUsable.Styled(entry) end
end

local function CooldownPushState(entry)
    local Shown = NS.Shadows.Shown
    local m = Shown(entry.sCD)
    local c = entry.isCharge and Shown(entry.sCharge) or false
    -- hideWhenReady needs two consecutive ready reads: one transient ready
    -- read mid-GCD must not blink the bar away.
    local rec = entry.rec
    local ready = not m and not c
    local wantHide = false
    if R(rec, "behavior", "hideWhenFullCharges") and entry.isCharge and ready then
        wantHide = true          -- charge bars hide without the debounce
    elseif R(rec, "behavior", "hideWhenReady") and ready then
        if entry.pendingReady then
            wantHide = true      -- second consecutive read confirms it
        else
            entry.pendingReady = true
            wantHide = entry.stateHidden or false
        end
    else
        entry.pendingReady = false
    end
    -- The GCD tracker is inverted (shown while on the GCD), with no debounce.
    if R(rec, "behavior", "gcdMode") then
        wantHide = ready
        entry.pendingReady = false
    end
    entry.stateHidden = wantHide
    entry.busy = not ready
    ApplyVisibility(entry)

    local readyFS = entry.shell.texts.ready
    if readyFS and readyFS:IsShown() then
        readyFS:SetText(ready and Bars.ReadyWords(entry, rec) or "")
    end
    -- the bar glows' cooldown states (Bars\AD_BarGlow.lua): ready, recharging
    -- (a charge used, not all), on cooldown; the GCD tracker has none
    if Bars.Glow and not R(rec, "behavior", "gcdMode") then
        Bars.Glow.CooldownState(entry, ready, c and not m, m)
    end
end

local function CooldownSchedulePostGCD(entry)
    if entry.postGCDQueued then return end
    entry.postGCDQueued = true
    local delay = 0.3
    local cd = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(GCD_SPELL)
    if cd then
        local s, d = cd.startTime, cd.duration
        if not (issecretvalue and (issecretvalue(s) or issecretvalue(d)))
            and type(s) == "number" and type(d) == "number" and d > 0 then
            local rem = (s + d) - GetTime()
            if rem > 0 and rem < 2 then delay = rem + 0.05 end
        end
    end
    C_Timer.After(delay, function()
        entry.postGCDQueued = nil
        if live[entry.rec.id] then Bars.Refresh(entry.rec.id) end
    end)
end

-- Where the game refuses its secret charge count to a bar (its tag rule):
-- what the cooldowns say plainly. c = a charge recharging, m = the spell on
-- cooldown, mx = its charge cap. None recharging = full, on cooldown = none,
-- one of two recharging = one; nil when that does not settle it.
function Bars.PlainChargeCount(c, m, mx)
    if type(mx) ~= "number" or (issecretvalue and issecretvalue(mx)) then return nil end
    if not c then return mx end
    if m then return 0 end
    if mx == 2 then return 1 end
    return nil
end

local function FeedStatusBarTimer(bar, durObj, smooth, drain)
    if not (HAS_TIMER_API and bar.SetTimerDuration and durObj) then return false end
    -- Fall back to whatever interpolation exists rather than fail the feed.
    local interp = smooth and (INTERP_SMOOTH or INTERP_ANY) or (INTERP_NONE or INTERP_ANY)
    local dir = drain and DIR_REMAIN or DIR_ELAPSED
    if interp == nil or dir == nil then return false end
    bar:SetTimerDuration(durObj, interp, dir)
    if bar.SetToTargetValue then bar:SetToTargetValue() end   -- kills the 0->100 pop
    return true
end

-- Plain-time fallback for clients without the engine timer feed: the fill
-- animates from plain cooldown numbers, guarded with issecretvalue, and holds
-- still rather than guess when they are secret. One animator per entry on
-- shell.fill's OnUpdate (the fill, or every slot's rechargeBar in stack mode),
-- stopped as soon as the cooldown ends or the engine path takes over.

local function StopPlainFallback(entry)
    if entry.fbRunning then
        entry.fbRunning = nil
        entry.shell.fill:SetScript("OnUpdate", nil)
    end
end

local function StartPlainFallback(entry, sid, srcCharge, drain)
    local s, d
    if srcCharge then
        local ci = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
        s = ci and ci.cooldownStartTime
        d = ci and ci.cooldownDuration
    else
        local cd = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid)
        s = cd and cd.startTime
        d = cd and cd.duration
    end
    if s == nil or d == nil then return false end
    if issecretvalue and (issecretvalue(s) or issecretvalue(d)) then return false end
    if type(s) ~= "number" or type(d) ~= "number" or d <= 0 then return false end
    entry.fbEnd = s + d
    entry.fbDur = d
    entry.fbDrain = drain
    if entry.fbRunning then return true end     -- retargeted via fbEnd/fbDur
    entry.fbRunning = true
    local barId = entry.rec.id
    entry.shell.fill:SetScript("OnUpdate", function(bar)
        local e2 = live[barId]
        if not e2 or not e2.fbRunning then
            bar:SetScript("OnUpdate", nil)
            return
        end
        local remaining = e2.fbEnd - GetTime()
        if remaining <= 0 then
            StopPlainFallback(e2)
            Bars.Refresh(barId)                 -- the ready edge
            return
        end
        if e2.mode == "stack" then
            local frac = 1 - (remaining / e2.fbDur)   -- refill rises
            for i = 1, e2.slots or 0 do
                local sl = e2.slotList and e2.slotList[i]
                if sl then
                    sl.recharge:SetMinMaxValues(0, 1)
                    sl.recharge:SetValue(frac)
                end
            end
        else
            bar:SetMinMaxValues(0, e2.fbDur)
            bar:SetValue(e2.fbDrain and remaining or (e2.fbDur - remaining))
        end
    end)
    return true
end

-- While a real cooldown runs (the shadows ignore the GCD), the refresh passes
-- the full length it saw: the recharge length for charge spells, else the
-- cooldown length. Kept only when plain (it is secret in combat on Forever,
-- in instances on retail); the 1.5 s floor drops a stray GCD read. Keyed by
-- spell, so an edited or overridden spell never inherits it.
local OnCooldownLengthLearned   -- defined after LayoutTicks, which it re-runs
local function TeachCooldownLength(entry, sid, len)
    if len == nil or (issecretvalue and issecretvalue(len)) then return end
    if type(len) ~= "number" or len <= 1.5 then return end
    if entry.cdLenSid == sid and entry.cdLenPlain == len then return end
    entry.cdLenSid, entry.cdLenPlain = sid, len
    OnCooldownLengthLearned(entry)
end

-- Slot i shows once slot i - 1 is full: the detector's width goes straight into
-- SetAlpha, never compared. That width moves at layout, one frame after its
-- value, so a refresh reads it now and again on the next frame.
function Bars.SlotShares(entry)
    for i = 2, entry.slots or 0 do
        local s, prev = entry.slotList[i], entry.slotList[i - 1]
        if s then
            local w = prev and prev.detectorTex and prev.detectorTex:GetWidth() or 1
            s.recharge:SetAlpha(w)
            s.full:SetAlpha(w)
        end
    end
end

local function CooldownRefresh(entry)
    local rec = entry.rec
    local sid = SpellIDFor(rec)
    if not sid or not C_Spell.GetSpellCooldownDuration then return end

    -- The wand's lock is ignored like the GCD (DriverCooldown.WandLocked). A
    -- cooldown already running keeps its own timing: nothing to re-read.
    -- cdLive marks one this refresh accepted: a new shadow shows before its
    -- first feed. On the wand's own bar the lock is its real cooldown.
    local dc = NS.DriverCooldown
    local wandLock = dc ~= nil and dc.WandLocked() and not dc.IsWandShot(sid)
    if wandLock and entry.cdLive and NS.Shadows.Shown(entry.sCD) then return end
    -- its own cast's GCD, called its cooldown: the bar keeps what the cast fed
    if not wandLock and NS.Shadows.Rides(sid) and entry.cdLive and NS.Shadows.Shown(entry.sCD) then
        CooldownSchedulePostGCD(entry)
        return
    end

    -- shadows always read ignoreGCD=true: state must never see the GCD.
    -- entry.feeding brackets the feeds so OnCooldownDone (fired by Clear)
    -- can never re-enter this refresh synchronously.
    entry.feeding = true
    local mainDur = C_Spell.GetSpellCooldownDuration(sid, true)
    if wandLock then mainDur = nil end
    NS.Shadows.Feed(entry.sCD, mainDur, sid, R(rec, "behavior", "gcdMode") and "gcd" or "main")
    entry.cdLive = NS.Shadows.Shown(entry.sCD)
    local chargeDur
    if entry.isCharge and C_Spell.GetSpellChargeDuration then
        chargeDur = C_Spell.GetSpellChargeDuration(sid, true)
        NS.Shadows.Feed(entry.sCharge, chargeDur, sid, "charge")
    end
    entry.feeding = nil

    local m = NS.Shadows.Shown(entry.sCD)
    local c = entry.isCharge and NS.Shadows.Shown(entry.sCharge) or false
    local smooth = R(rec, "fill", "smoothing") ~= false
    local drain = (R(rec, "fill", "fillMode") or "drain") == "drain"

    if entry.mode == "stack" then
        -- The possibly secret count goes into every slot's fullBar and
        -- detector through SetValue; the widget's min/max does the comparing.
        -- Slot 1 always shows; slot i's alpha is the previous detector's width.
        -- A nil chargeInfo is mid-GCD: keep the last state to avoid flicker.
        local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
        local n = entry.slots or 1
        local count
        if entry.isCharge then
            count = info and info.currentCharges
            -- a secret the game refuses to a bar: what the cooldowns say
            -- plainly, else the last state stays
            if count ~= nil and NS.SinkOK and not NS.SinkOK(count) then
                count = Bars.PlainChargeCount(c, m, entry.maxCharges)
            end
        else
            count = m and 0 or 1     -- one slot: full exactly when ready
        end
        local fullOn = R(rec, "segments", "fullColorEnabled") == true
        local fc = fullOn and (R(rec, "segments", "fullColor") or { 0.482, 0.847, 0.561, 1 })
        local each = not fc and Bars.ChargeColors(rec) or nil
        local br, bg2, bb, ba = BarColorOf(rec)
        local byCount = NS.Caps and NS.Caps.rule
        if count ~= nil and entry.chargeBox then entry.chargeBox.bar:SetValue(count) end
        for i = 1, n do
            local s = entry.slotList[i]
            if s then
                if count ~= nil then
                    s.full:SetValue(count)
                    s.detector:SetValue(count)
                end
                local c1 = fc or (each and each[i])
                if c1 then
                    s.full:SetStatusBarColor(c1[1], c1[2], c1[3], c1[4] or 1)
                else
                    s.full:SetStatusBarColor(br, bg2, bb, ba)
                end
                if i == 1 then
                    s.recharge:SetAlpha(1)
                    s.full:SetAlpha(1)
                elseif byCount then
                    -- a hidden width is no opacity here: the count's own curve,
                    -- the last look kept while the count is unknown
                    local w = NS.Caps.From(count, i - 1)
                    if w == nil and not s.shareSet then w = 0 end
                    if w ~= nil then
                        s.shareSet = true
                        s.recharge:SetAlpha(w)
                        s.full:SetAlpha(w)
                    end
                end
            end
        end
        if not byCount and n > 1 then
            Bars.SlotShares(entry)
            Events.Coalesce("adbars_slots_" .. tostring(rec.id), function()
                if live[rec.id] == entry and entry.mode == "stack" then Bars.SlotShares(entry) end
            end)
        end
        if not entry.colorTicking then ReassertBaseColors(entry) end
        -- The recharge animation runs on every slot (full ones are covered);
        -- charge slots take the possibly secret recharge length as their max.
        local rDur = entry.isCharge and chargeDur or mainDur
        local running = entry.isCharge and c or m
        if running and rDur then
            local engineFed = true
            for i = 1, n do
                local s = entry.slotList[i]
                if s then
                    if entry.isCharge and info and (not NS.SinkOK or NS.SinkOK(info.cooldownDuration)) then
                        s.recharge:SetMinMaxValues(0, info.cooldownDuration)
                    else
                        s.recharge:SetMinMaxValues(0, 1)
                    end
                    if not FeedStatusBarTimer(s.recharge, rDur, smooth, false) then
                        engineFed = false
                    end
                end
            end
            if engineFed then
                StopPlainFallback(entry)
            elseif not StartPlainFallback(entry, sid, entry.isCharge, false) then
                -- secret numbers + no engine path: hold static, never guess
                for i = 1, n do
                    local s = entry.slotList[i]
                    if s then s.recharge:SetValue(0) end
                end
            end
        elseif not running then
            StopPlainFallback(entry)
            for i = 1, n do
                local s = entry.slotList[i]
                if s then s.recharge:SetValue(0) end
            end
        end
        if entry.isCharge and info then
            SetRunText(entry.shell, "stk", StackCount(rec, info.currentCharges))
        end
    else
        -- Duration mode: charge spells ride the charge duration, all others
        -- (single-charge too) the main cooldown; never switched mid-run.
        local src = entry.isCharge and chargeDur or mainDur
        local active = entry.isCharge and c or m
        if R(rec, "fill", "fillMode") == "solid" then
            -- Solid: a still block while the shadow shows (the GCD never feeds
            -- it), empty when ready; the duration itself is never read.
            StopPlainFallback(entry)
            entry.shell.fill:SetMinMaxValues(0, 1)
            entry.shell.fill:SetValue(active and 1 or 0)
        elseif active then
            if FeedStatusBarTimer(entry.shell.fill, src, smooth, drain) then
                StopPlainFallback(entry)
            elseif not StartPlainFallback(entry, sid, entry.isCharge, drain) then
                -- secret numbers + no engine path: hold static, never guess
                entry.shell.fill:SetValue(drain and 1 or 0)
            end
        else
            StopPlainFallback(entry)
            entry.shell.fill:SetMinMaxValues(0, 1)
            -- A plain SetValue overrides the timer binding: full when ready, or
            -- empty with idleEmpty on.
            entry.shell.fill:SetValue(R(rec, "fill", "idleEmpty") == true and 0 or 1)
        end
        -- Reassert the fill colour after the value write (the ticker owns it
        -- while a threshold curve runs).
        if not entry.colorTicking then
            entry.shell.fill:SetStatusBarColor(BarColorOf(rec))
        end
        -- charge spells keep their count text in duration mode
        if entry.isCharge then
            local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
            if info then SetRunText(entry.shell, "stk", StackCount(rec, info.currentCharges)) end
        end
    end

    -- the GCD can stand over a cooldown that has just started (a charge
    -- spell's last charge): read again once it is over
    local cdInfo = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid)
    local onGcd = cdInfo and cdInfo.isOnGCD
    if issecretvalue and issecretvalue(onGcd) then onGcd = nil end
    if onGcd == true then CooldownSchedulePostGCD(entry) end
    if not entry.isCharge then
        if m and cdInfo then TeachCooldownLength(entry, sid, cdInfo.duration) end
    elseif c and C_Spell.GetSpellCharges then
        local info = C_Spell.GetSpellCharges(sid)
        if info then TeachCooldownLength(entry, sid, info.cooldownDuration) end
    end

    -- The threshold color ticker runs only while something is running and a
    -- curve exists; ready restores the base color.
    if entry.curve then
        if m or c then
            if not entry.colorTicking then StartColorTicker(entry) end
        else
            StopColorTicker(entry, true)
        end
    else
        StopColorTicker(entry, false)
    end

    -- Duration text: the text-only Cooldown gets the same durObj (the charge
    -- timer while a charge recharges, else the full cooldown), rendered C-side.
    if entry.durCD then
        local textDur = mainDur
        if entry.isCharge and c and not m then textDur = chargeDur end
        if textDur then
            entry.durCD:SetCooldownFromDurationObject(textDur, true)
        else
            entry.durCD:Clear()
        end
        if Bars.Ring then Bars.Ring.FeedCountdowns(entry, textDur) end
    end

    CooldownPushState(entry)
    -- A first ready read waits for a second before Hide when ready hides the
    -- bar. A spell that stays ready sends no further event (a reload, or a
    -- cooldown ending quietly), so the second read is scheduled here.
    if entry.pendingReady and not entry.stateHidden then CooldownSchedulePostGCD(entry) end
end

-- Timer runtime: plain GetTime math; OnUpdate only while running

local function TimerStop(entry)
    entry.running = false
    entry.shell.fill:SetScript("OnUpdate", nil)
    entry.shell.fill:SetValue(0)
    if Bars.Spark then Bars.Spark.Sync(entry) end
    SetRunText(entry.shell, "dur", "")
    entry.shell.fill:SetStatusBarColor(BarColorOf(entry.rec))
    -- the text bands may have recoloured the countdown: restore its colour
    local fs = entry.shell.texts.dur
    if fs then
        local c = R(entry.rec, "text", "durColor") or { 0.95, 0.97, 1, 1 }
        fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
    entry.stateHidden = R(entry.rec, "behavior", "hideWhenInactive") and true or false
    ApplyVisibility(entry)
end

-- Timer thresholds compare plainly: the remaining time is our own GetTime math,
-- never secret. Bands sort ascending; the smallest band the value fits wins.
local function BuildPlainBands(rec)
    if R(rec, "thresholds", "threshEnabled") ~= true then return nil end
    local bands = {}
    for i = 2, 1 + BandCount(rec, "thresholds", "threshCount") do
        local v = R(rec, "thresholds", "thresh" .. i .. "Value") or 0
        if v > 0 then
            local c = R(rec, "thresholds", "thresh" .. i .. "Color") or { 1, 1, 1, 1 }
            bands[#bands + 1] = { value = v, color = c, text = Bars.StepText(rec, i, c) }
        end
    end
    if #bands == 0 then return nil end
    local fill = Bars.TimeFillOn(rec)
    -- neither the fill nor the text takes a step: nothing to colour
    if not fill and R(rec, "thresholds", "threshText") ~= true then return nil end
    table.sort(bands, function(a, b) return a.value < b.value end)
    return {
        asSeconds = R(rec, "thresholds", "threshAsSeconds") ~= false,
        base = R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 },
        bands = bands,
        fill = fill,
        -- the countdown text takes the band colour too (plain math here)
        text = R(rec, "thresholds", "threshText") == true,
        textBase = R(rec, "text", "durColor") or { 0.95, 0.97, 1, 1 },
        blend = Bars.BlendOn(rec),
    }
end

-- one GetTime fill loop shared by the timer and swing runtimes; onDone is
-- the runtime's own idle transition
local function RunTimedFill(entry, duration, onDone)
    duration = tonumber(duration) or 0
    if duration <= 0 then return end
    local shell, rec = entry.shell, entry.rec
    entry.duration = duration
    entry.endTime = GetTime() + duration
    entry.running = true
    entry.textAcc = 1
    entry.stateHidden = false
    ApplyVisibility(entry)

    local drain = (R(rec, "fill", "fillMode") or "drain") == "drain"
    shell.fill:SetMinMaxValues(0, duration)
    shell.fill:SetValue(drain and duration or 0)
    shell.fill:SetStatusBarColor(BarColorOf(rec))
    -- the spark rides the fill's edge while it runs (Bars\AD_BarSpark.lua)
    if Bars.Spark then Bars.Spark.Sync(entry) end
    -- decimals below the threshold only (mirrors the shared formatter's
    -- band recipe; this text is our own GetTime math, so plain formatting)
    local decOn = R(rec, "text", "durDecimalsEnabled") == true
    local decTo = R(rec, "text", "durDecimalThreshold") or 10
    -- whole seconds round the way Settings > Timers says (up by default)
    local roundDown = BarRounding(rec) == "down"
    local abbrev = R(rec, "text", "durAbbrev") or 0

    shell.fill:SetScript("OnUpdate", function(bar, elapsed)
        local remaining = entry.endTime - GetTime()
        if remaining <= 0 then
            onDone(entry)
            return
        end
        bar:SetValue(drain and remaining or (entry.duration - remaining))
        entry.textAcc = (entry.textAcc or 0) + elapsed
        if entry.textAcc >= 0.05 then
            entry.textAcc = 0
            SetRunText(shell, "dur", NS.Factory.FormatCountdown(remaining,
                decOn and decTo or 0, abbrev, roundDown))
            local pt = entry.plainThresh
            if pt then
                local x = pt.asSeconds and remaining
                    or (remaining / entry.duration * 100)
                local fs = pt.text and shell.texts.dur
                if pt.blend then
                    local full = pt.asSeconds and entry.duration or 100
                    if pt.fill ~= false then bar:SetStatusBarColor(Bars.BlendAt(pt.bands, x, "color", pt.base, full)) end
                    if fs then fs:SetTextColor(Bars.BlendAt(pt.bands, x, "text", pt.textBase, full)) end
                    return
                end
                local col, tc = pt.base, pt.textBase
                for i = 1, #pt.bands do
                    if x <= pt.bands[i].value then
                        col, tc = pt.bands[i].color, pt.bands[i].text
                        break
                    end
                end
                if pt.fill ~= false then
                    bar:SetStatusBarColor(col[1], col[2], col[3], col[4] or 1)
                end
                if fs then fs:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1) end
            end
        end
    end)
end

local function TimerStart(entry, duration)
    -- Bands are fixed at start; a settings change lands on the next trigger.
    entry.plainThresh = BuildPlainBands(entry.rec)
    RunTimedFill(entry,
        tonumber(duration) or tonumber(entry.rec.driver and entry.rec.driver.duration) or 0,
        TimerStop)
end

-- Stack runtime, legacy power bars: UnitPower into SetValue (secret-safe)

local function StackRefresh(entry)
    local rec = entry.rec
    local pt = rec.driver and rec.driver.powerType
    if not pt then return end
    -- UnitPowerMax is SecretWhenUnitPowerMaxRestricted: a secret max is never
    -- compared and the last plain one stands (1 until one has been seen).
    local maxv = UnitPowerMax("player", pt)
    if maxv ~= nil and not (issecretvalue and issecretvalue(maxv)) and maxv > 0 then
        entry.plainMax = maxv
    end
    maxv = entry.plainMax or 1
    entry.shell.fill:SetMinMaxValues(0, maxv)
    local cur = UnitPower("player", pt)
    if cur ~= nil then
        entry.shell.fill:SetValue(cur)   -- displayed, never compared
        SetRunText(entry.shell, "stk", StackCount(rec, cur))
    end
    entry.shell.fill:SetStatusBarColor(BarColorOf(rec))
    local segs = R(rec, "segments", "segmentCount") or 0
    if segs == 0 then segs = maxv end
    if segs ~= entry.segments then
        entry.segments = segs
        Bars.EvenFill(entry)
        LayoutDividers(entry.shell, rec, segs)
    end
end

-- Resource runtime: the player's primary power bar (mana, rage, energy).
-- Forever is Classic-era on the modern engine: UnitPower and UnitPowerMax can
-- be secret, and combat secrecy is broader than on retail. So the value is
-- never read back: SetMinMaxValues takes the last plain max (the widget needs
-- a real range), SetValue takes the power raw, the colour keys off the power
-- type (UnitPowerType is not secret) and texts use secret-safe formatters.
-- Power colours are our own: PowerBarColor does not exist on Forever
-- (PowerBarColorUtil.lua loads only on mainline).

-- id -> { token, name, color, frequent, classic }. `frequent` types ride
-- UNIT_POWER_FREQUENT, the rest UNIT_POWER_UPDATE (never both), so mana skips
-- the fast-regen rate. The runtime reads POWER_ALL, so a record synced from
-- another machine keeps its colour where that power does not exist locally.
local POWER_ALL = {
    -- mana: frequent on Forever only (Bars.PowerFrequent)
    [0] = { token = "MANA",        name = "Mana",        color = { 0, 0.5, 1 },     foreverFrequent = true, classic = true },
    [1] = { token = "RAGE",        name = "Rage",        color = { 1, 0, 0 },      frequent = true, classic = true },
    [2] = { token = "FOCUS",       name = "Focus",       color = { 1, 0.5, 0.25 }, frequent = true },
    [3] = { token = "ENERGY",      name = "Energy",      color = { 1, 1, 0 },      frequent = true, classic = true },
    -- Combo points: Blizzard's own colour. They ride UNIT_POWER_FREQUENT
    -- (token COMBO_POINTS) as Blizzard's combo frame does: the throttled
    -- UNIT_POWER_UPDATE could leave a point unshown until the next one.
    -- Target-bound on Forever, see ResourceCurrent.
    [4] = { token = "COMBO_POINTS", name = "Combo Points", color = { 1, 0.96, 0.41 }, frequent = true, classic = true },
    [6] = { token = "RUNIC_POWER", name = "Runic Power", color = { 0, 0.82, 1 },   frequent = true },
    -- The retail powers, in Blizzard's PowerBarColor colours; their readers
    -- and the per-class picker live in Bars\AD_ResourcePowers.lua. The point
    -- powers ride UNIT_POWER_FREQUENT as Blizzard's class bars do. Pain is a
    -- legacy type kept so an old record still renders; the picker skips it.
    [5]  = { token = "RUNES",          name = "Runes",          color = { 0.5, 0.5, 0.5 } },
    [7]  = { token = "SOUL_SHARDS",    name = "Soul Shards",    color = { 0.5, 0.32, 0.55 },     frequent = true },
    [8]  = { token = "LUNAR_POWER",    name = "Astral Power",   color = { 0.3, 0.52, 0.9 },      frequent = true },
    [9]  = { token = "HOLY_POWER",     name = "Holy Power",     color = { 0.95, 0.9, 0.6 },      frequent = true },
    [11] = { token = "MAELSTROM",      name = "Maelstrom",      color = { 0, 0.5, 1 },           frequent = true },
    [12] = { token = "CHI",            name = "Chi",            color = { 0.71, 1, 0.92 },       frequent = true },
    [13] = { token = "INSANITY",       name = "Insanity",       color = { 0.4, 0, 0.8 },         frequent = true },
    [16] = { token = "ARCANE_CHARGES", name = "Arcane Charges", color = { 0.1, 0.1, 0.98 },      frequent = true },
    [17] = { token = "FURY",           name = "Fury",           color = { 0.788, 0.259, 0.992 }, frequent = true },
    [18] = { token = "PAIN",           name = "Pain",           color = { 1, 0.61, 0 },          frequent = true, legacy = true },
    [19] = { token = "ESSENCE",        name = "Essence",        color = { 0, 0.8, 0.8 },         frequent = true },
    -- stagger: a pseudo id (no Enum.PowerType), read against the player's health
    [100] = { token = "STAGGER",       name = "Stagger",        color = { 0.52, 1, 0.52 } },
    -- pseudo ids for the resources the game keeps as an aura or a spell count
    -- (Bars\AD_ResourcePowers.lua reads them); their tokens never match a power event
    [101] = { token = "MAELSTROM_WEAPON", name = "Maelstrom Weapon", color = { 0, 0.5, 1 } },
    [102] = { token = "SOUL_FRAGMENTS",   name = "Soul Fragments",   color = { 0.34, 0.06, 0.46 } },
    [103] = { token = "SOUL_FRAGMENTS_DEVOURER", name = "Soul Fragments", color = { 0.35, 0.25, 0.73 } },
}
Bars.POWER_ALL = POWER_ALL
-- Another language shows the game's own word for a power, its token's global
-- (as the unit frames show it); English keeps the words above, and so does a
-- pseudo resource, which has no global.
function Bars.LocalePowerNames(loc)
    if loc == nil or loc == "enUS" or loc == "enGB" then return end
    for id, info in pairs(POWER_ALL) do
        local w = id <= 100 and _G[info.token]
        if type(w) == "string" and w ~= "" then
            info.en = info.en or info.name
            info.name = w
        end
    end
end
Bars.LocalePowerNames(GetLocale and GetLocale())
-- seconds after your cast for the second combo point read (a late server update)
Bars.COMBO_LATE = 0.3

-- POWER_INFO is what the options panel may offer on this client; Classic has
-- only a handful (druids switch with form: the picker's Automatic entry). Runic
-- power is left out (no Death Knights), and so is focus, which belongs to the
-- pet in this era. Both stay in POWER_ALL so synced records still render.
-- NS.IsForever is set by Core\AD_Forever.lua, which loads before this file.
local POWER_INFO = {}
for id, info in pairs(POWER_ALL) do
    if info.classic or NS.IsForever ~= true then POWER_INFO[id] = info end
end
Bars.POWER_INFO = POWER_INFO

local cachedMax = {}        -- [powerType] = last plain max (secret ones dropped)
local formPending = false   -- one settle timer for shapeshift, never a stack

-- The max a resource entry lays its cells, ticks and absolute bands out
-- against. The editor preview uses the range it paints (PV.ResourceRange),
-- since the live cache is empty without this power. Combo points with no
-- plain max yet (a login in combat, a class without them) lay out 5.
function Bars.PlainMax(entry)
    if entry.isPreview and entry.lastMax then return entry.lastMax end
    local pt = entry.powerType
    local m = pt and cachedMax[pt]
    if m == nil and pt then
        -- every point power has a fallback count (Bars\AD_ResourcePowers.lua)
        m = (Bars.ResPowers and Bars.ResPowers.FallbackMax(pt)) or (pt == 4 and 5) or nil
    end
    return m
end

-- Events.On calls RegisterEvent directly, and Forever throws on an event name
-- it does not have, so every power event goes through the probe.
local function SafeOn(event, key, fn, units)
    if C_EventUtils and C_EventUtils.IsEventValid
        and not C_EventUtils.IsEventValid(event) then return end
    Events.On(event, key, fn, units)
end
-- the player alone: no other unit's event reaches Lua (Events.On's units)
local PLAYER = { "player" }

-- defined with the resource runtime below (ticks and the refresh read them)
local ResourceCostFractions, ResourceCostList, PredictLayout, EnsurePredictEvents

-- Ticks: laid out once per size or setting change, never per update

-- the bar's full value in its own unit, whether that unit is discrete, and
-- any extra tick fractions (resource spell costs). nil = unknown (duration
-- bars whose length only the engine knows): custom ticks then need percent
-- or a typed scale, and "all" falls back to percent.
local AuraMaxStacks   -- the aura maximum reader (typed > game > 5), defined with the aura runtime

local function TickUnit(entry)
    local rec, kind = entry.rec, entry.kind
    if kind == "cooldown" then
        if entry.mode == "stack" then return entry.slots or 1, true end
        -- the same reference the thresholds use; nil until something plain
        -- is known (typed, taught by a cast, or the base cooldown)
        local ref = CooldownRefSeconds(entry)
        if ref then return ref, true end
        return nil, false
    elseif kind == "aura" then
        if entry.mode == "stack" then
            -- The same maximum the composition uses, so "Every point" marks
            -- match the cells: typed, else the game's, else 5.
            local m = AuraMaxStacks and AuraMaxStacks(rec)
                or tonumber(rec.driver and rec.driver.maxStacks) or 5
            m = math.max(1, math.floor(m))
            return Bars.FoldHalf(rec, m) or m, true
        end
        return nil, false
    elseif kind == "timer" then
        -- the custom engine knows the bar's unit (its seconds, or its stacks)
        local CU = NS.DriverCustom
        if CU and CU.BarTickUnit then return CU.BarTickUnit(entry) end
        return tonumber(rec.driver and rec.driver.duration), true
    elseif kind == "resource" then
        local range = Bars.PlainMax(entry)
        -- folded: "Every point" marks the half the fill shows
        if Bars.ResCells then range = Bars.ResCells.FillRange(entry, range) end
        return range, true, ResourceCostFractions and ResourceCostFractions(entry, range) or nil
    elseif kind == "health" then
        -- health points: the plain cached max (custom ticks typed in health
        -- need it; "Every point" falls back to percent at any real maximum)
        return entry.hpMax, true
    elseif kind == "stack" then
        return entry.segments, true
    elseif kind == "swing" then
        -- The swing length in seconds: the last PLAYER_SWING duration, else the
        -- hand's attack speed while it reads plain; it can be secret in combat.
        local len = entry.swingLen
        if not len then
            local st = (rec.driver and rec.driver.swingType) or 0
            local v
            if st == 2 then
                v = UnitRangedDamage and UnitRangedDamage("player")
            elseif UnitAttackSpeed then
                local mh, oh = UnitAttackSpeed("player")
                if st == 1 then v = oh else v = mh end
            end
            if v ~= nil and not (issecretvalue and issecretvalue(v))
                and type(v) == "number" and v > 0 then
                len = v
            end
        end
        return len, false
    end
    local KT = Bars.KINDS[kind]
    if KT and KT.TickUnit then return KT.TickUnit(entry) end
    return nil, false
end

-- Equal segments: how many equal parts a counted bar's fill is cut into (its
-- charge slots, dividers or "Every point" marks) and the whole pixels of the
-- mark or gap between two parts; nil when nothing cuts it into equal parts.
function Bars.EvenParts(entry)
    local rec, kind = entry.rec, entry.kind
    if not rec or kind == "swing" or Bars.RingOn(rec) then return nil end
    -- Equal parts off: the bar keeps its exact length, parts may differ by a pixel
    if R(rec, "size", "evenParts") == false then return nil end
    local KT = Bars.KINDS[kind]
    if KT and KT.TickFractions then return nil end
    local n, gap = 1, 0
    if kind == "cooldown" and entry.mode == "stack" then
        n = math.floor(tonumber(entry.slots) or 1)
        if n > 1 and R(rec, "segments", "segmentsShow") ~= false then
            gap = Bars.ChargeGap(rec)
        end
    elseif kind == "stack" and R(rec, "segments", "segmentsShow")
        and math.floor(tonumber(entry.segments) or 1) > 1 then
        n = math.floor(tonumber(entry.segments) or 1)
        gap = math.max(1, math.floor((R(rec, "segments", "segmentSpacing") or 2) + 0.5))
    elseif R(rec, "ticks", "ticksShow") == true and R(rec, "ticks", "tickMode") == "all"
        and (kind ~= "resource" or (R(rec, "ticks", "tickThicknessAnchor") or "center") == "center") then
        local u, integer = TickUnit(entry)
        u = tonumber(u)
        if u and integer and u >= 2 and u <= 60 and u == math.floor(u) then
            n = u
            gap = math.max(1, math.floor((R(rec, "ticks", "tickThickness") or 2) + 0.5))
        end
    end
    -- a bar-style rune or essence bar with no marks: its recharge slots are
    -- the parts, side by side
    local RC = Bars.ResCells
    if n < 2 and kind == "resource" and not entry.pipsOn and RC and RC.Recharges(entry) then
        local m = Bars.PlainMax(entry)
        n = (m and m >= 1 and m <= 20) and RC.CellCount(entry, math.floor(m)) or 1
        gap = 0
    end
    if n < 2 or n > 60 then return nil end
    return n, gap
end

-- Whether a bar can be cut into equal parts at all, from its settings alone:
-- the Equal parts switch shows only there
function Bars.CanEvenParts(rec)
    if not rec or rec.barKind == "swing" or Bars.RingOn(rec) then return false end
    local k = rec.barKind
    if k == "cooldown" and rec.barMode == "stack" then return true end
    if k == "stack" and R(rec, "segments", "segmentsShow") then return true end
    if k == "resource" and R(rec, "resource", "style") ~= "pips" and R(rec, "resource", "style") ~= "segmented"
        and R(rec, "resource", "style") ~= "icons" and NS.IsForever ~= true then
        local pt = NS.Schema and NS.Schema.ResPower and NS.Schema.ResPower(rec)
        if pt == 5 or pt == 19 then return true end
    end
    return R(rec, "ticks", "ticksShow") == true and R(rec, "ticks", "tickMode") == "all"
end

-- Where mark i of n starts on a fill of lenPx whole pixels, marks of k pixels
-- between equal parts (part, mark, part ... part): nil unless the fill holds
-- the parts exactly, so a fill not trimmed yet keeps the spot placement.
function Bars.EvenAt(lenPx, n, k, i)
    local w = (lenPx - (n - 1) * k) / n
    if w < 1 or w ~= math.floor(w) then return nil end
    return i * (w + k) - k
end

-- The whole pixels the fill gives up at its start and its far end so its
-- length less the gaps divides by the parts: at most parts - 1, split.
function Bars.EvenTrim(entry, off)
    local shell, rec = entry.shell, entry.rec
    -- segments inside one border: the cells' layout worked the spare pixels out
    local st = entry.segTrim
    if st and shell then return st[1], st[2] end
    if off or not shell then return 0, 0 end
    -- a bar nothing cuts into equal parts never reads a rect
    local n, gap = Bars.EvenParts(entry)
    if not n or Bars.RectHidden(shell) then return 0, 0 end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local px = Px(shell)
    local len = ((vertical and shell:GetHeight() or shell:GetWidth()) or 0) - 2 * (entry.fillInset or 0)
    local room = math.floor(len / px + 0.5) - (n - 1) * gap
    if room < 2 * n then return 0, 0 end
    local spare = room % n
    local a = math.floor(spare / 2)
    return a * px, (spare - a) * px
end

-- The drawn box (background, border, side icon, glows) takes the same trim, so
-- the border meets the fill with no strip of background between them.
function Bars.PlaceBox(shell, trim)
    local box = shell and shell.box
    if not box then return end
    local a, b = trim and trim[1] or 0, trim and trim[2] or 0
    box:ClearAllPoints()
    if trim and trim[3] then
        box:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, -b)
        box:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", 0, a)
    else
        box:SetPoint("TOPLEFT", shell, "TOPLEFT", a, 0)
        box:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", -b, 0)
    end
end

-- trim = { start, far end, vertical } in frame units, or nil
function Bars.AnchorFill(fill, host, inset, trim)
    local a, b = trim and trim[1] or 0, trim and trim[2] or 0
    fill:ClearAllPoints()
    if trim and trim[3] then
        fill:SetPoint("TOPLEFT", host, "TOPLEFT", inset, -(inset + b))
        fill:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -inset, inset + a)
    else
        fill:SetPoint("TOPLEFT", host, "TOPLEFT", inset + a, -inset)
        fill:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -(inset + b), inset)
    end
end

-- Lays the fill inside its border and padding, trimmed to equal parts. A
-- changed trim lays the marks again next frame, once the fill has its size.
-- force re-anchors anyway (a style pass that cleared the points).
function Bars.PlaceFill(entry, off, force)
    local a, b = Bars.EvenTrim(entry, off)
    local vertical = (R(entry.rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local t = entry.fillTrim
    local same = (a + b == 0 and not t) or (t ~= nil and t[1] == a and t[2] == b and t[3] == vertical)
    if same and not force then return false end
    entry.fillTrim = (a + b > 0) and { a, b, vertical } or nil
    Bars.AnchorFill(entry.shell.fill, entry.shell, entry.fillInset or 0, entry.fillTrim)
    Bars.PlaceBox(entry.shell, entry.fillTrim)
    if not same then
        NS.Events.Coalesce("adbars_even" .. tostring(entry), function()
            local fn = entry.shell and entry.shell._adResize
            if fn then fn() end
        end)
    end
    return not same
end

-- a count or a size changed: trim again
function Bars.EvenFill(entry)
    if entry.fillInset == nil or not entry.shell then return false end
    return Bars.PlaceFill(entry, entry.pipsOn or Bars.RingOn(entry.rec))
end

-- Cost icons: each "cost ticks" spell gets its icon at its tick, above, below
-- or on the bar. "Dim icons you cannot afford" never compares the power: a 1px
-- detector StatusBar with the window (cost - 0.5, cost) is fed the possibly
-- secret value, and its texture width goes straight into the lit copy's
-- SetAlpha. A desaturated copy underneath keeps an unaffordable spell visible.
-- An item mark's icon (Bars\AD_ItemTicks.lua) is the same icon the other way
-- round: lit up to its mark, dim past it, where the item would go to waste.

-- One icon's lit copy for the power now. A detector's width moves one frame
-- after its value: again = only read it.
function Bars.FeedCostIcon(entry, ci, cur, again)
    if ci.row then
        if again then return end
        local a
        if entry.isPreview then
            a = ((entry.pvShare or 0) <= ci.row.share) and 1 or 0
        else
            -- the client's answer from the power percent: a secret power is never read
            local CRm = Bars.ResColor
            a = CRm and CRm.HiddenAlpha(entry, ci.row)
        end
        if a ~= nil then ci.lit:SetAlpha(a) else ci.lit:SetAlpha(1) end
    elseif ci.dims and NS.Caps and NS.Caps.rule then
        if again then return end
        local a = NS.Caps.From(cur, ci.from)
        ci.lit:SetAlpha(a == nil and 1 or a)
    elseif ci.dims then
        if not again then ci.det:SetValue(cur) end
        ci.lit:SetAlpha(ci.detTex:GetWidth() or 1)
    end
end

local function EnsureCostIcon(entry, i)
    entry.costIcons = entry.costIcons or {}
    local ci = entry.costIcons[i]
    if ci then return ci end
    local shell = entry.shell
    local f = CreateFrame("Frame", nil, shell)
    f:SetFrameLevel(shell.overlay:GetFrameLevel() + 1)
    f:EnableMouse(false)
    local dim = f:CreateTexture(nil, "ARTWORK")
    dim:SetAllPoints()
    dim:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dim:SetDesaturated(true)
    local lit = f:CreateTexture(nil, "ARTWORK", nil, 1)
    lit:SetAllPoints()
    lit:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local det = CreateFrame("StatusBar", nil, UIParent)
    det:SetSize(1, 10)
    det:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -500, 500)
    det:SetStatusBarTexture(WHITE)
    det:SetStatusBarColor(1, 1, 1, 1)
    det:SetAlpha(0)
    det:Show()
    ci = { f = f, dim = dim, lit = lit, det = det, detTex = det:GetStatusBarTexture() }
    entry.costIcons[i] = ci
    return ci
end

local function LayoutCostIcons(entry)
    local list = entry.costIcons
    local rec, shell = entry.rec, entry.shell
    if Bars.RectHidden(shell.fill) then return end   -- pinned to a nameplate
    local ticksOn = R(rec, "ticks", "ticksShow") == true
    local want = ticksOn and R(rec, "ticks", "tickSpellIcons") == true
    local range = Bars.PlainMax(entry)
    local items = want and ResourceCostList and ResourceCostList(entry, range) or nil
    local IT = Bars.ItemTicks
    if ticksOn and IT and not entry.pipsOn then items = IT.Icons(entry, range, items) end
    local fill = shell.fill
    local W, H = fill:GetWidth() or 0, fill:GetHeight() or 0
    if not items or W <= 1 or H <= 1 then
        for _, ci in ipairs(list or {}) do ci.f:Hide() end
        entry.costIconsOn = false
        return
    end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local side = R(rec, "ticks", "tickIconSide") or "TOP"
    local size = R(rec, "ticks", "tickIconSize") or 0
    local ring = Bars.Ring ~= nil and entry.ring == true
    if size <= 0 then size = ring and Bars.Ring.Band(entry) or (vertical and W or H) end
    local px = Px(shell)
    local len = vertical and H or W
    local dimOn = R(rec, "ticks", "tickIconDim") == true
    -- whole pixels, placed by a corner: the icon's middle sits on its spot as
    -- a tick's does (a spare pixel right of it, below on a standing bar)
    local k = math.max(1, math.floor(size / px + 0.5))
    size = k * px
    local lead = (vertical == rev) and math.floor(k / 2) or (k - math.floor(k / 2))
    local gap = math.max(1, math.floor(2 / px + 0.5)) * px
    local mid = math.floor((math.floor((vertical and W or H) / px + 0.5) - k) / 2) * px
    -- the player's nudge in whole pixels; screen axes, so +X is right and +Y up on every side and fill
    local ox = math.floor((tonumber(R(rec, "ticks", "tickIconX")) or 0) / px + 0.5) * px
    local oy = math.floor((tonumber(R(rec, "ticks", "tickIconY")) or 0) / px + 0.5) * px
    local n, feeds = 0, false
    for _, it in ipairs(items) do
        if n >= 20 then break end
        n = n + 1
        local ci = EnsureCostIcon(entry, n)
        local tex = it.tex or (C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(it.eff)) or 134400
        ci.dim:SetTexture(tex)
        ci.lit:SetTexture(tex)
        ci.f:SetSize(size, size)
        -- on the tick position, measured from the fill origin
        local pos = (math.floor(len * it.frac / px + 0.5) - lead) * px
        ci.f:ClearAllPoints()
        if ring then
            Bars.Ring.PlaceIcon(ci.f, entry, it.frac, side, size, gap, ox, oy)
        elseif vertical then
            local y = rev and -pos or pos
            local edge = rev and "TOP" or "BOTTOM"
            if side == "TOP" then
                ci.f:SetPoint(edge .. "LEFT", fill, edge .. "RIGHT", gap + ox, y + oy)     -- beside, to the right
            elseif side == "BOTTOM" then
                ci.f:SetPoint(edge .. "RIGHT", fill, edge .. "LEFT", -gap + ox, y + oy)    -- beside, to the left
            else
                ci.f:SetPoint(edge .. "LEFT", fill, edge .. "LEFT", mid + ox, y + oy)
            end
        else
            local x = rev and -pos or pos
            local edge = rev and "RIGHT" or "LEFT"
            if side == "TOP" then
                ci.f:SetPoint("BOTTOM" .. edge, fill, "TOP" .. edge, x + ox, gap + oy)
            elseif side == "BOTTOM" then
                ci.f:SetPoint("TOP" .. edge, fill, "BOTTOM" .. edge, x + ox, -gap + oy)
            else
                ci.f:SetPoint("TOP" .. edge, fill, "TOP" .. edge, x + ox, -mid + oy)
            end
        end
        -- the lit copy is full once the value reaches the cost and gone half a
        -- unit below it; without dimming it simply stays on
        if it.cost then
            ci.det:SetMinMaxValues(it.cost - 0.5, it.cost)
            ci.from = it.cost
        end
        ci.off = it.off == true
        ci.dims = it.litTo == nil and not ci.off and dimOn
        if it.litTo then
            ci.row = ci.row or { when = "below" }
            ci.row.share = it.litTo
        else
            ci.row = nil
        end
        if ci.off then
            -- an item not ready (Always show): grey alone, fed nothing, so no power is read
            ci.dim:SetAlpha(0.35)
            ci.dim:Show()
            ci.lit:SetAlpha(0)
        elseif ci.row or ci.dims then
            feeds = true
            ci.dim:SetAlpha(0.35)
            ci.dim:Show()
            -- an item that just came back waits for no power event
            if ci.row then Bars.FeedCostIcon(entry, ci) end
        else
            ci.dim:Hide()
            ci.lit:SetAlpha(1)
        end
        ci.f:Show()
    end
    for i = n + 1, #(list or {}) do entry.costIcons[i].f:Hide() end
    entry.costIconsOn = feeds
    entry.costIconCount = n
end

-- Color each tick's six colours (c = the first), nil while it is off
function Bars.TickColors(rec, c)
    if R(rec, "ticks", "tickColorEach") ~= true then return nil end
    return { c, R(rec, "ticks", "tickColor2") or c, R(rec, "ticks", "tickColor3") or c,
        R(rec, "ticks", "tickColor4") or c, R(rec, "ticks", "tickColor5") or c,
        R(rec, "ticks", "tickColor6") or c }
end

local function LayoutTicks(entry)
    local shell, rec = entry.shell, entry.rec
    if Bars.RectHidden(shell.fill) then return end   -- pinned to a nameplate
    local pool = shell.ticks
    if entry.kind == "resource" then LayoutCostIcons(entry) end
    -- A charge-slot cooldown bar has no ticks (its slot gaps are the marks);
    -- a pips bar draws cells. Other counted bars draw "Every point" marks
    -- from the live maximum.
    local fracs, from, markCols
    local ring = Bars.Ring ~= nil and Bars.RingOn(rec)
    if not (entry.mode == "stack" and entry.kind == "cooldown")
        and (not entry.pipsOn or entry.segPx) and not (ring and entry.ringEach) then
        local unitMax, integerUnit, costs = TickUnit(entry)
        fracs, from = TickFractions(rec, unitMax, integerUnit, costs)
    end
    -- a kind in its own file may hand its own marks (a deck bar's procs, a
    -- castbar's empowered stages), with the colour sources Color each tick
    -- reads, or a colour of its own per mark
    local KT = Bars.KINDS[entry.kind]
    if KT and KT.TickFractions then fracs, from, markCols = KT.TickFractions(entry) end
    -- a ring's marks run across its band: none of the strips below
    if ring or entry.ringMarks then
        Bars.Ring.Marks(entry, ring and fracs or nil, from)
        if ring then fracs = nil end
    end
    if not fracs then
        for _, t in ipairs(pool) do t:Hide() end
        entry.tickCount = 0
        if entry.kind == "aura" and entry.chromeOwned and AuraOwnChromeSync then
            AuraOwnChromeSync(entry)
        end
        return
    end
    local fill = shell.fill
    local W, H = fill:GetWidth() or 0, fill:GetHeight() or 0
    -- No rect yet (the resize hook re-runs us), or a bar too thin for its
    -- border to leave a fill: hide the marks, or the last layout's would stand
    -- at their old size on a one-pixel bar.
    if W <= 0 or H <= 0 then
        for _, t in ipairs(pool) do t:Hide() end
        entry.tickCount = 0
        if entry.kind == "aura" and entry.chromeOwned and AuraOwnChromeSync then
            AuraOwnChromeSync(entry)
        end
        return
    end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local px = Px(shell)
    -- A mark is the picked whole number of physical pixels, down to one. A
    -- bar at rest sits on whole pixels, so a mark whose edges do too draws
    -- crisp; a one-pixel mark may shimmer only while the bar is dragged.
    -- SetSnapToPixelGrid is no fix: strips keep the default sampling.
    local tn = math.max(1, math.floor((R(rec, "ticks", "tickThickness") or 2) + 0.5))
    local thick = Bars.StripPx(shell, tn)
    -- pixels before the mark's spot, counted from the fill origin: centring
    -- an odd count would put both edges on half pixels, so its spare pixel
    -- goes right of the spot (below on a standing bar), either fill direction;
    -- a resource or cast bar's mark may start or end at its spot instead
    local lead = (vertical == rev) and math.floor(tn / 2) or (tn - math.floor(tn / 2))
    if entry.kind == "resource" or entry.kind == "cast" then
        local ta = R(rec, "ticks", "tickThicknessAnchor")
        if ta == "start" then lead = 0 elseif ta == "end" then lead = tn end
    end
    local hp = (R(rec, "ticks", "tickHeight") or 100) / 100
    local anchor = R(rec, "ticks", "tickHeightAnchor") or "center"
    local c = R(rec, "ticks", "tickColor") or { 0, 0, 0, 1 }
    entry.tickRGBA = c   -- for the button-owned copies (see ApplyStyle's edgeRGBA)
    -- Color each tick: the nth number typed wears colour n (the Tick color
    -- first, the sixth past six), a cost mark the Tick color. Colour only: a
    -- mark's spot and size never depend on it.
    local cols = from and Bars.TickColors(rec, c)
    entry.tickRGBAs = (cols or markCols) and {} or nil
    local len = vertical and H or W
    local cross = vertical and W or H
    local tickCross = math.max(px, math.floor(cross * hp / px + 0.5) * px)
    -- marks at i / m that a fill holding m equal parts can carry are laid
    -- part, mark, part (every part the same width); else each on its spot
    local evenM = #fracs + 1
    if markCols or lead ~= ((vertical == rev) and math.floor(tn / 2) or (tn - math.floor(tn / 2))) then
        evenM = nil
    else
        for i, p in ipairs(fracs) do
            if math.abs(p - i / evenM) > 1e-6 then evenM = nil break end
        end
    end
    local lenPx = math.floor(len / px + 0.5)
    local n = 0
    for _, p in ipairs(fracs) do
        if n >= 100 then break end
        n = n + 1
        local t = pool[n]
        if not t then
            t = shell.overlay:CreateTexture(nil, "ARTWORK", nil, 1)
            pool[n] = t
        end
        local tc = c
        if markCols then
            tc = markCols[n] or c
            entry.tickRGBAs[n] = tc
        elseif cols then
            tc = cols[math.min(math.max(from[n] or 1, 1), 6)]
            entry.tickRGBAs[n] = tc
        end
        t:SetColorTexture(tc[1], tc[2], tc[3], tc[4] or 1)
        t:ClearAllPoints()
        -- from the snapped position, measured from the fill origin
        local ev = evenM and Bars.EvenAt(lenPx, evenM, tn, n)
        -- between two segments: centred in their gap
        local sp = entry.segPx
        if sp and evenM == entry.pipCount then ev = n * (sp[1] + sp[2]) - sp[2] + math.floor((sp[2] - tn) / 2) end
        local pos = (ev or (math.floor(len * p / px + 0.5) - lead)) * px
        if vertical then
            t:SetSize(tickCross, thick)
            local y = rev and -pos or pos
            local edge = rev and "TOP" or "BOTTOM"
            if anchor == "start" then
                t:SetPoint(edge .. "LEFT", fill, edge .. "LEFT", 0, y)
            elseif anchor == "end" then
                t:SetPoint(edge .. "RIGHT", fill, edge .. "RIGHT", 0, y)
            else
                t:SetPoint(edge, fill, edge, 0, y)
            end
        else
            t:SetSize(thick, tickCross)
            local x = rev and -pos or pos
            local edge = rev and "RIGHT" or "LEFT"
            if anchor == "start" then
                t:SetPoint("TOP" .. edge, fill, "TOP" .. edge, x, 0)
            elseif anchor == "end" then
                t:SetPoint("BOTTOM" .. edge, fill, "BOTTOM" .. edge, x, 0)
            else
                t:SetPoint(edge, fill, edge, x, 0)
            end
        end
        -- a registered kind may hold its marks back (a castbar's "tick marks
        -- on channels only" while a cast that is not a channel shows)
        t:SetShown(not entry.ticksOff)
    end
    for i = n + 1, #pool do pool[i]:Hide() end
    entry.tickCount = n
    if entry.kind == "aura" and entry.chromeOwned then
        ApplyChromeOwnership(entry)
        if AuraOwnChromeSync then AuraOwnChromeSync(entry) end
    end
end

-- A newly taught cooldown length moves every seconds-mode reference: rebuild
-- the threshold curve (the running ticker reads entry.curve on every paint),
-- re-hand the countdown formatter and re-lay the ticks. Runs once per spell
-- per session, and again only if the real length changes.
function OnCooldownLengthLearned(entry)
    if entry.kind ~= "cooldown" then return end
    if entry.curve or R(entry.rec, "thresholds", "threshEnabled") == true then
        entry.curve, entry.curveHash = BuildCooldownCurve(entry)
        if not entry.curve then StopColorTicker(entry, false) end
    end
    ApplyTexts(entry)
    LayoutTicks(entry)
end

-- Resource runtime, continued

local function PowerColorOf(rec, pt)
    if R(rec, "resource", "usePowerColor") == false then
        -- pips have their own point colour (Fill is hidden in that style)
        if R(rec, "resource", "style") == "pips" then
            local c = R(rec, "resource", "pointColor") or { 0.247, 0.788, 0.949, 1 }
            return c[1], c[2], c[3], c[4] or 1
        end
        return BarColorOf(rec)
    end
    -- runes take the spec's colour
    if Bars.ResPowers then
        local rr, rg, rb = Bars.ResPowers.Color(pt)
        if rr then return rr, rg, rb, 1 end
    end
    local info = POWER_ALL[pt]
    if info then
        local c = info.color
        return c[1], c[2], c[3], 1
    end
    -- an unlisted type: UnitPowerType's rgb returns are not secret and exist
    -- on Forever, where the PowerBarColor global does not
    local _, _, r, g, b = UnitPowerType("player")
    if r then return r, g, b, 1 end
    return BarColorOf(rec)
end

-- The colour a bar's fill shows while no state row holds, for the editor's
-- swatches: a resource bar's power colour unless Color by is Fill color.
-- pt: the power to show it for (the editor's Preview as), else the bar's.
function Bars.FillColorOf(rec, pt)
    if rec and rec.barKind == "resource" then
        local d = rec.driver
        if pt == nil then pt = d and d.powerType end
        if pt == nil or pt < 0 then pt = UnitPowerType("player") end
        return PowerColorOf(rec, pt)
    end
    return BarColorOf(rec)
end

-- Which power this bar tracks: an explicit choice, else the live display power
-- (UnitPowerType is not secret and follows druid forms).
local function ResourceSyncType(entry)
    local d = entry.rec.driver
    local want = d and d.powerType
    if want == nil or want < 0 then want = UnitPowerType("player") end
    if want == nil or entry.powerType == want then return false end
    entry.powerType = want
    entry.lastMax = nil
    entry.cr, entry.cg, entry.cb = nil, nil, nil
    return true
end

-- A curve's colour object for the power now, straight from the client; it
-- may be secret (restricted power), so it only goes into colour setters.
local function CurveColor(entry, curve)
    local RP = Bars.ResPowers
    local col
    if RP and RP.Pseudo(entry.powerType) then
        -- stagger: the curve takes the plain percent; no power API knows it
        col = RP.CurveColor(entry.powerType, curve)
    elseif NS.Caps then
        col = NS.Caps.Power(entry.powerType, curve)
    else
        col = UnitPowerPercent("player", entry.powerType, false, curve)
    end
    if col ~= nil and type(col) ~= "number" and col.GetRGBA then return col end
    return nil
end

-- A number curve's answer for the power now (a glow's alpha), possibly secret,
-- so it only goes into SetAlpha.
local function CurveValue(entry, curve)
    local RP = Bars.ResPowers
    if RP and RP.Pseudo(entry.powerType) then return RP.CurveColor(entry.powerType, curve) end
    if NS.Caps then return NS.Caps.Power(entry.powerType, curve) end
    return UnitPowerPercent("player", entry.powerType, false, curve)
end

-- A curve's plain answer for the power now, or nil; the fifth return is
-- true when the client answered secret (restricted power). The States
-- table's power rows ask theirs (Bars\AD_ResColors.lua).
local function CurveRGBA(entry, curve)
    local col = CurveColor(entry, curve)
    if col then
        local cr, cg, cb, ca = col:GetRGBA()
        if cr ~= nil and not (issecretvalue and (issecretvalue(cr) or issecretvalue(ca))) then
            return cr, cg, cb, ca or 1
        end
        return nil, nil, nil, nil, true
    end
    return nil
end

-- the fill colour for this refresh: the highest States row that holds and
-- colours the fill (Bars\AD_ResColors.lua), else the power colour. Power rows
-- the game keeps secret colour it through the client's curve over that
-- plain colour; the fifth return says the colour is the client's (secret).
local function ResourceColor(entry)
    local rec = entry.rec
    local CRm = Bars.ResColor
    local rc = CRm and entry.crRows and CRm.Pick(entry)
    local r, g, b, a
    if rc then r, g, b, a = rc[1], rc[2], rc[3], rc[4] or 1 else r, g, b, a = PowerColorOf(rec, entry.powerType) end
    -- kept plain: the texts fall back to it while the fill's colour is secret
    entry.cuR, entry.cuG, entry.cuB, entry.cuA = r, g, b, a or 1
    if entry.crHidden and not entry.pipsOn then
        local col = CRm.HiddenColor(entry, "fill", r, g, b, a or 1)
        if col then
            local hr, hg, hb, ha = col:GetRGBA()
            return hr, hg, hb, ha, true
        end
    end
    return r, g, b, a
end


-- Power can read secret, and a rule formatter's FormatNumber takes a secret
-- only from untainted code (it threw on mana in combat). These two C_StringUtil
-- calls take secrets from addon code, so the text is rounded and joined C-side.
local function SecretSafeText(v, suffix)
    local SU = C_StringUtil
    if not (SU and SU.RoundToNearestString and SU.WrapString) then return nil end
    return SU.WrapString(SU.RoundToNearestString(v), nil, suffix)
end

-- "47%" (or "47" with bare): the client scales the value through a 0..100
-- curve first
local pctCurve
local function PercentText(pt, bare)
    if Bars.ResPowers and Bars.ResPowers.Pseudo(pt) then return Bars.ResPowers.PercentText(pt, bare) end
    if not (UnitPowerPercent and C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
    if not pctCurve then
        pctCurve = C_CurveUtil.CreateCurve()
        pctCurve:AddPoint(0, 0)
        pctCurve:AddPoint(1, 100)
    end
    local v = UnitPowerPercent("player", pt, false, pctCurve)
    if v == nil then return nil end
    return SecretSafeText(v, (not bare) and "%" or nil)
end

-- "1234 / 5000": the range is plain (the cached max)
local function ValueMaxText(cur, range)
    return SecretSafeText(cur, " / " .. tostring(range))
end

-- The resource readouts: text 1 ("res"), then 2 and 3 as the count allows,
-- each with its own format; every path hands the value straight to a sink.
local RES_RUNS = {
    { key = "res",  fmt = "resFormat",  n = 1 },
    { key = "res2", fmt = "res2Format", n = 2 },
    { key = "res3", fmt = "res3Format", n = 3 },
}

local function ResourceRunText(entry, key, fmt, cur, range, change)
    local shell = entry.shell
    if fmt == "none" then
        SetRunText(shell, key, "")
        return
    end
    -- Destruction's shards in tenths ("3.4"); whole shards when that fails
    local RP = Bars.ResPowers
    if (fmt == "value" or fmt == "valuemax") and RP and RP.Decimal(entry)
        and RP.ShardText(shell.texts[key], range, fmt == "valuemax", change) then
        return
    end
    local s
    if fmt == "abbreviated" and AbbreviateNumbers and (not NS.Caps or NS.Caps.OK(cur, "Format")) then
        s = AbbreviateNumbers(cur)
    elseif fmt == "percent" or fmt == "pctnum" then
        s = PercentText(entry.powerType, fmt == "pctnum")
    elseif fmt == "valuemax" then
        s = ValueMaxText(cur, range)
    end
    if change then
        if s == nil then
            s = SecretSafeText(cur, change)
        elseif C_StringUtil and C_StringUtil.WrapString then
            s = C_StringUtil.WrapString(s, nil, change)
        end
    end
    if s == nil then s = cur end   -- the raw value is always a legal SetText
    SetRunText(shell, key, s)
end

local function ResourceText(entry, cur, range)
    local rec = entry.rec
    local count = R(rec, "text", "resCount") or 1
    for _, run in ipairs(RES_RUNS) do
        if run.n <= count then
            ResourceRunText(entry, run.key, R(rec, "text", run.fmt) or "value", cur, range,
                run.n == 1 and entry.chText or nil)
        end
    end
end

-- The readouts' colour: the highest States row that holds and colours the
-- texts (e.crText, read by CR.Pick), else the fill's colour with "Texts take
-- the bar's color", else each text's own. Written when it changes, and
-- whenever the bar's colour was repainted (a restyle re-sets the texts).
local function ResourceTextTint(entry, r, g, b, barMoved)
    local rec, shell = entry.rec, entry.shell
    local mode, tr, tg, tb, ta = "own", nil, nil, nil, nil
    local t = entry.crText
    local CRm = Bars.ResColor
    local textFill = t == nil and R(rec, "rescolors", "resTextFill") == true
    if entry.crHidden and CRm and CRm.TextHidden(entry, textFill) then
        -- power rows the game keeps secret: each text takes the client's
        -- colour every pass, never compared; the cache is cleared so the
        -- plain colours paint again after
        entry.txMode = nil
        for _, run in ipairs(RES_RUNS) do
            local fs = shell.texts[run.key]
            if fs then
                local c = t or R(rec, "text", TEXT_DEF_BY_KEY[run.key].colour) or { 0.95, 0.97, 1, 1 }
                local col = CRm.HiddenColor(entry, (t or textFill) and "text" or run.key, c[1], c[2], c[3], c[4] or 1, textFill)
                if col then
                    fs:SetTextColor(col:GetRGBA())
                else
                    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
                end
            end
        end
        return
    end
    if t then
        mode, tr, tg, tb, ta = "x", t[1], t[2], t[3], t[4] or 1
    elseif R(rec, "rescolors", "resTextFill") == true then
        mode, tr, tg, tb, ta = "b", r, g, b, 1
    end
    if not barMoved and entry.txMode == mode and entry.txr == tr and entry.txg == tg
        and entry.txb == tb and entry.txa == ta then
        return
    end
    entry.txMode, entry.txr, entry.txg, entry.txb, entry.txa = mode, tr, tg, tb, ta
    for _, run in ipairs(RES_RUNS) do
        local fs = shell.texts[run.key]
        if fs then
            if mode ~= "own" then
                fs:SetTextColor(tr, tg, tb, ta)
            else
                local c = R(rec, "text", TEXT_DEF_BY_KEY[run.key].colour) or { 0.95, 0.97, 1, 1 }
                fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            end
        end
    end
end

-- The cell count of a pips resource bar: the plain max while it is a small
-- count (combo points 5, not mana 5000). Resource bars have no typed count.
local function ResourceSegmentCount(entry, range)
    return (range and range >= 2 and range <= 20) and math.floor(range) or 1
end
-- the cells it lays: half of them when folded
function Bars.PointCount(entry)
    local n = ResourceSegmentCount(entry, Bars.PlainMax(entry))
    return Bars.ResCells and Bars.ResCells.CellCount(entry, n) or n
end

-- The current value. Combo points on Forever are target-bound (classic rules):
-- GetComboPoints("player", "target"), refreshed on PLAYER_TARGET_CHANGED since
-- a target swap fires no power event. Everything else is UnitPower. Both can be
-- secret, so the value only ever goes into a sink.
local function ResourceCurrent(pt)
    if pt == 4 and NS.IsForever == true and GetComboPoints then
        return GetComboPoints("player", "target")
    end
    -- shards and stagger have their own reads (Bars\AD_ResourcePowers.lua)
    if Bars.ResPowers and Bars.ResPowers.Owns(pt) then return Bars.ResPowers.Current(pt) end
    return UnitPower("player", pt)
end

-- Pips: one cell per point; the bar's own background, border, fill and sheen
-- stand down (ApplyStyle). Each cell, from the back: a border texture, a
-- background texture inset by the border thickness, a dim texture (the point
-- colour at the "Empty pip tint"), and on its own frame the lit StatusBar with
-- the window (i-0.5, i), fed the possibly secret value so the widget renders it
-- full or empty with no read. A detector width piped into a frame alpha would
-- lag a step (the width only moves at layout). Shapes: square, circle (portrait
-- alpha mask), diamond (rotated 45 degrees at 1/sqrt(2)). No border styles.
-- our own circle, so the border ring's hole (its exact inverse) meets it with no seam
local PIP_CIRCLE_MASK = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Shapes\\AD_ShapeMask_circle"
Bars.PIP_CIRCLE_MASK = PIP_CIRCLE_MASK   -- the essence cells' filling layer wears the same mask
Bars.PIP_HOLE = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Shapes\\AD_ShapeHole_"

local function EnsurePip(entry, i)
    entry.pips = entry.pips or {}
    local p = entry.pips[i]
    if p then return p end
    local shell = entry.shell
    if not entry.pipHost then
        entry.pipHost = CreateFrame("Frame", nil, shell)
        entry.pipHost:SetAllPoints(shell.fill)
        entry.pipHost:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
    end
    local f = CreateFrame("Frame", nil, entry.pipHost)
    local border = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    local dim = f:CreateTexture(nil, "ARTWORK")
    -- an icon cell's picture (a custom bar's icons): lit by its plain count
    local art = f:CreateTexture(nil, "ARTWORK", nil, 1)
    art:Hide()
    -- the lit layer: a StatusBar whose window (i-0.5, i) turns the fed value
    -- into full / empty with no Lua read (the charge-slot model)
    local litBar = CreateFrame("StatusBar", nil, f)
    litBar:SetFrameLevel(f:GetFrameLevel() + 1)
    litBar:SetStatusBarTexture(WHITE)
    litBar:SetMinMaxValues(i - 0.5, i)
    litBar:SetValue(0)
    -- masks live on the frame that owns the texture they clip
    local maskOuter = f:CreateMaskTexture()
    local maskInner = f:CreateMaskTexture()
    local maskLit = litBar:CreateMaskTexture()
    -- the border is a ring: its inside is cut away, so a see-through background shows what lies behind
    local maskHole = f:CreateMaskTexture()
    border:AddMaskTexture(maskOuter)
    border:AddMaskTexture(maskHole)
    bg:AddMaskTexture(maskInner)
    dim:AddMaskTexture(maskInner)
    art:AddMaskTexture(maskInner)
    p = { f = f, border = border, bg = bg, dim = dim, art = art, litBar = litBar,
        maskOuter = maskOuter, maskInner = maskInner, maskLit = maskLit, maskHole = maskHole }
    entry.pips[i] = p
    return p
end

-- the colour of pip i of n: the max colour on the last cell, else the
-- position band it falls in (stack colours), else this refresh's bar colour;
-- each with its alpha, which the lit cell draws
local function PipColor(entry, i, n, r, g, b, a)
    local rec = entry.rec
    local top = i == n and Bars.StackMaxColor(rec)
    if top then
        local c = top
        return c[1], c[2], c[3], c[4] or 1
    end
    if R(rec, "stackcolors", "scEnabled") == true then
        local each = Bars.StackEach(rec)
        local own = each and each[i]
        if own then return own[1], own[2], own[3], own[4] or 1 end
        local bands = StackBands(rec, n)
        if bands then
            for k = #bands, 1, -1 do
                if i >= bands[k].from then
                    local c = bands[k].color
                    return c[1], c[2], c[3], c[4] or 1
                end
            end
        end
    end
    return r, g, b, a or 1
end

-- Colours only: lit or unlit comes from the value fed to each lit bar. The
-- dim copy keeps the Empty pip tint as its own alpha.
local function PaintPips(entry)
    local n = entry.pipCount or 0
    if n == 0 then return end
    local res = entry.kind == "resource"
    local r, g, b, a = entry.cr, entry.cg, entry.cb, entry.ca
    if not r then
        if res then r, g, b, a = PowerColorOf(entry.rec, entry.powerType) else r, g, b, a = BarColorOf(entry.rec) end
    end
    local CF = res and RES_CELL or STACK_CELL
    local tint = R(entry.rec, CF.sec, CF.tint)
    if tint == nil then tint = 0 end
    for i = 1, n do
        local p = entry.pips[i]
        local pr, pg, pb, pa = PipColor(entry, i, n, r, g, b, a)
        p.litBar:SetStatusBarColor(pr, pg, pb, pa)
        p.dim:SetVertexColor(pr, pg, pb, tint)
        -- kept for the recharging shade (runes, essence), which repaints after this
        p.pr, p.pg, p.pb, p.pa, p.tinted = pr, pg, pb, pa, nil
    end
    -- second laps and charged points paint over these
    if res and Bars.ResCells then Bars.ResCells.Painted(entry) end
end

-- Resource pips while power rows read secret (Bars\AD_ResColors.lua): each pip
-- that wears the bar's colour takes the client's curve colour every pass; a
-- pip's own max or band colour stays. p.pr.. keep the plain colour. Pips the
-- resource powers own (runes, essence) shade their recharging cells from it
-- and are left plain. True when it painted, so the plain pass repaints after.
local PIP_OWN = {}
local function HiddenPips(entry)
    local CRm = Bars.ResColor
    local n = entry.pipCount or 0
    if n == 0 or not (CRm and entry.crHidden) then return false end
    local RP = Bars.ResPowers
    if RP and (RP.OwnsPips(entry) or entry.powerType == RP.ESSENCE) then return false end
    local col = CRm.HiddenColor(entry, "pip", entry.cuR, entry.cuG, entry.cuB, entry.cuA)
    if not col then return false end
    local tint = R(entry.rec, RES_CELL.sec, RES_CELL.tint)
    if tint == nil then tint = 0 end
    local r, g, b, a = col:GetRGBA()
    for i = 1, n do
        local p = entry.pips[i]
        if p and PipColor(entry, i, n, PIP_OWN, 0, 0, 1) == PIP_OWN then
            p.litBar:SetStatusBarColor(r, g, b, a)
            p.dim:SetVertexColor(r, g, b, tint)
        end
    end
    if Bars.ResCells then Bars.ResCells.Painted(entry) end
    return true
end

-- An icon cell's picture: the custom bar's own (a file or an atlas), else its
-- icon's art (the Icon block's override, else the art spell), cropped as icons are.
local function CellArt(rec)
    local v = R(rec, "stacklook", "iconArt")
    if type(v) == "string" and v ~= "" then
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(v)
        if type(info) == "table" and info.file then
            return info.file, info.leftTexCoord or 0, info.rightTexCoord or 1, info.topTexCoord or 0,
                info.bottomTexCoord or 1
        end
        return tonumber(v) or v, 0, 1, 0, 1
    end
    local tex
    local ov = R(rec, "icon", "iconOverride") or 0
    if ov > 0 then
        tex = (C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ov)) or ov -- raw-id: an art pick, not a tracked spell
    else
        local sid = SpellIDFor and SpellIDFor(rec)
        tex = sid and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)
    end
    return tex or 134400, 0.08, 0.92, 0.08, 0.92
end

-- A count into every cell: each lit bar renders full or empty by its window
-- (a power may be secret: SetValue is a sink). Icons light from a custom bar's
-- plain count; an unlit one keeps its own opacity, greyed.
local function FeedCells(entry, v)
    if entry.cellStyle == "icons" then
        local rec = entry.rec
        local dimA = R(rec, "stacklook", "iconDim") or 0.25
        local grey = R(rec, "stacklook", "iconColorUnlit") ~= true
        local cnt = (type(v) == "number" and not (issecretvalue and issecretvalue(v))) and v or 0
        for i = 1, entry.pipCount or 0 do
            local p = entry.pips[i]
            if p then
                local lit = cnt >= i
                p.art:SetVertexColor(1, 1, 1, lit and 1 or dimA)
                p.art:SetDesaturated(grey and not lit)
            end
        end
        return
    end
    for i = 1, entry.pipCount or 0 do
        local p = entry.pips[i]
        if p then p.litBar:SetValue(v) end
    end
end

-- After the cells took their places, in a row or round a ring: each one's extra
-- layers (recharge text, second lap), then the paint.
function Bars.PipsPlaced(entry, n)
    local res = entry.kind == "resource"
    for i = n + 1, #(entry.pips or {}) do entry.pips[i].f:Hide() end
    entry.pipCount = n
    if res and Bars.ResCells then Bars.ResCells.PipsLaid(entry) end
    PaintPips(entry)
    if res and Bars.ResPowers then Bars.ResPowers.PipsLaid(entry) end   -- re-windowed rune cells feed again
end

-- Geometry, dress and shape for every cell, on size or setting changes only:
-- the Border and Background blocks dress each cell, the Fill texture lights it.
local function LayoutPips(entry)
    local rec, shell = entry.rec, entry.shell
    local style = CellStyle(entry)
    local on = style ~= nil
    entry.pipsOn = on
    entry.cellStyle = style
    local res = entry.kind == "resource"
    if not on then
        for _, p in ipairs(entry.pips or {}) do p.f:Hide() end
        entry.pipCount = 0
        entry.pipsW, entry.pipsH = nil, nil
        entry.segTrim, entry.segPx = nil, nil
        if entry.ringHost then Bars.Ring.Layout(entry) end
        -- bar style: recharge slots, charged marks, the fold's second lap
        if res and Bars.ResCells then Bars.ResCells.BarLaid(entry) end
        return
    end
    local CF = res and RES_CELL or STACK_CELL
    local fill = shell.fill
    local n
    if res then
        n = Bars.PointCount(entry)
    elseif entry.kind == "aura" then
        n = math.floor(tonumber(Bars.MaxStacksFor(rec)) or 5)
    else
        -- a custom bar's Max stacks, else the count it holds (its engine sets it)
        n = math.floor(tonumber(entry.cellCount) or 1)
    end
    if n > 20 then n = 20 elseif n < 1 then n = 1 end
    -- a resource ring: an arc per point
    if entry.ring and res and Bars.Ring then
        Bars.Ring.Points(entry, n, EnsurePip)
        Bars.PipsPlaced(entry, n)
        return
    end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local px = Px(shell)
    -- Whole pixels throughout: the bar's scale multiplies the cell sizes, which
    -- would put edges on fractional pixels and soften them. Square textures
    -- anchor at the cell's corner with pixel offsets; circles and diamonds keep
    -- the centre anchor (rotation and the mask need it; their edges are soft).
    local function P(v) return math.max(px, math.floor(v / px + 0.5) * px) end
    local segs = style == "segmented"
    local whole = segs and Bars.SegWhole(rec)
    local gap = math.floor((px * (R(rec, CF.sec, segs and "segGap" or CF.gap) or (segs and 2 or 4))) / px + 0.5) * px
    local sc = R(rec, "size", "scale") or 1
    -- each cell's length along the row: one size; segments split the bar's own
    -- size (the engine's) into equal cells with equal gaps, the pixels the
    -- count does not divide left at the two ends
    local along, cross
    local lens = {}
    local endPad = 0
    if segs then
        local LE = NS.LayoutEngine
        local bw, bh
        if LE and LE.BarSize then bw, bh = LE.BarSize(rec, entry.holder) end
        bw = P(bw or (R(rec, "size", "width") or 220) * sc)
        bh = P(bh or (R(rec, "size", "height") or 16) * sc)
        local total = vertical and bh or bw
        cross = vertical and bw or bh
        if whole then
            -- inside the bar's own border and padding
            local frame = 2 * (entry.fillInset or 0)
            total, cross = total - frame, math.max(px, cross - frame)
            -- a gap the bar has no room for gives way before the segments do
            local most = (n > 1) and math.max(0, math.floor((total / px - n) / (n - 1))) or 0
            gap = math.min(gap, most * px)
            -- overlapping: each start stays a pixel past the one before
            if gap < 0 then gap = math.max(gap, math.min(0, n * px - total)) end
        end
        local inner = total - gap * (n - 1)
        local base = math.max(px, math.floor(inner / n / px) * px)
        local spare = math.max(0, math.floor((inner - base * n) / px + 0.5))
        for i = 1, n do lens[i] = base end
        endPad = spare * px
        along = base
        if whole then
            -- the border closes up on the segments: the spare pixels leave the bar
            local a = math.floor(spare / 2)
            entry.segTrim = { a * px, (spare - a) * px }
            entry.segPx = { math.floor(base / px + 0.5), math.floor(gap / px + 0.5) }
            endPad = 0
            Bars.PlaceFill(entry, true)
        end
    else
        local pw = P(px * (R(rec, CF.sec, CF.w) or 28) * sc)
        local ph = P(px * (R(rec, CF.sec, CF.h) or 28) * sc)
        along = vertical and ph or pw
        cross = vertical and pw or ph
        for i = 1, n do lens[i] = along end
    end
    local envAlong = gap * (n - 1) + endPad
    for i = 1, n do envAlong = envAlong + lens[i] end
    -- the size the row gives the bar, for whatever lays out around it (the glows)
    entry.pipsW = vertical and cross or envAlong
    entry.pipsH = vertical and envAlong or cross
    -- The pips size the bar (Bar Size is hidden in this style) to the row of
    -- cells plus gaps. A CENTER-anchored frame grows around its centre and can
    -- land its corner on a half pixel, so the corner is re-snapped the way the
    -- engine's SnapPlacement does, unless an anchor owns the position.
    local holder = entry.holder
    if whole then
        -- the bar keeps its own size
        entry.pipsW, entry.pipsH = nil, nil
        holder = nil
    else
        entry.segTrim, entry.segPx = nil, nil
    end
    -- pinned to a nameplate (secret rect): the rebuild already sized it free
    if holder and not Bars.RectHidden(holder) then
        local wantW = vertical and cross or envAlong
        local wantH = vertical and envAlong or cross
        local hw, hh = holder:GetWidth() or 0, holder:GetHeight() or 0
        if math.abs(hw - wantW) > 0.5 or math.abs(hh - wantH) > 0.5 then
            holder:SetSize(wantW, wantH)
            if not (NS.Anchor and NS.Anchor.IsEnabled and NS.Anchor.IsEnabled(rec))
                and holder:GetNumPoints() == 1 then
                local pt, relTo, relPt, ox, oy = holder:GetPoint(1)
                local l, b = holder:GetLeft(), holder:GetBottom()
                if pt and relTo and l and b then
                    -- the engine's rounding, where a half-pixel tie never flips
                    local LE = NS.LayoutEngine
                    local Round = (LE and LE.PixRound) or function(v, p) return math.floor(v / p + 0.5) * p end
                    local dx = l - Round(l, px)
                    local dy = b - Round(b, px)
                    if dx ~= 0 or dy ~= 0 then
                        holder:SetPoint(pt, relTo, relPt, (ox or 0) - dx, (oy or 0) - dy)
                    end
                end
            end
        end
    end
    -- The cells need no rect: they anchor to the pip host (the fill, spanning
    -- the frame in pips style) at offsets known here, so they are right as soon
    -- as the frame has its size. The fill's rect reads 0 until layout runs.
    local shape = (not segs) and R(rec, CF.sec, CF.shape) or "square"
    local square = shape == "square"
    local rot = (shape == "diamond") and (math.pi / 4) or 0
    local borderOn = R(rec, "look", "borderEnabled") ~= false and not whole
    local bc = R(rec, "look", "borderColor") or { 0.114, 0.165, 0.247, 1 }
    if R(rec, "look", "useClassColorBorder") == true then
        local _, tag = UnitClass("player")
        local cc = tag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[tag]
        if cc then bc = { cc.r, cc.g, cc.b, 1 } end
    end
    local th = borderOn and P(px * (R(rec, "look", "borderThickness") or 1)) or 0
    -- a border that would swallow the cell leaves one pixel of inside
    local small = math.min(along, cross)
    if th * 2 >= small then
        th = math.max(0, math.floor((small - px) / 2 / px) * px)
    end
    local icons = style == "icons"
    local artFile, al, ar, at0, ab = nil, 0, 1, 0, 1
    if icons then artFile, al, ar, at0, ab = CellArt(rec) end
    local bgShow = R(rec, "look", "bgShow") ~= false and not whole
    local bgC = R(rec, "look", "bgColor") or { 0.039, 0.067, 0.125, 1 }
    local bgA = bgShow and (R(rec, "look", "bgAlpha") or 1) or 0
    local bgKey = R(rec, "look", "bgTexture")
    local fillPath = ResolveBarTexture(R(rec, "fill", "texture"))
    local bgPath = ResolveBarTexture((bgKey == nil or bgKey == "") and R(rec, "fill", "texture") or bgKey)
    local maskPath = (shape == "circle") and PIP_CIRCLE_MASK or WHITE
    -- Hide when inactive: an aura bar's cell backgrounds and borders are drawn
    -- by copies on the game's button (AuraOwnChromeSync), from these values
    local owned = entry.kind == "aura" and entry.chromeOwned == true
    entry.cellDress = { bgPath = bgPath, bg = { bgC[1], bgC[2], bgC[3], bgA },
        bc = { bc[1], bc[2], bc[3], borderOn and (bc[4] or 1) or 0 }, th = th }
    fill:SetValue(0)
    local at = math.floor(endPad / px / 2 + 0.25) * px
    for i = 1, n do
        local p = EnsurePip(entry, i)
        if p.arc then Bars.Ring.PointFlat(p) end
        local cell = lens[i]
        if i > 1 then at = at + lens[i - 1] + gap end
        -- overlapping segments climb, each over the one before; the rest share a level
        local low = fill:GetFrameLevel()
        p.f:SetFrameLevel(gap < 0 and low or low + 2)
        p.litBar:SetFrameLevel(gap < 0 and low + i or low + 3)
        p.f:ClearAllPoints()
        -- corner anchors, never LEFT / BOTTOM: a centred anchor halves an
        -- odd size difference into a half pixel
        if vertical then
            p.pt, p.ox, p.oy = rev and "TOPLEFT" or "BOTTOMLEFT", 0, rev and -at or at
        else
            p.pt, p.ox, p.oy = rev and "TOPRIGHT" or "TOPLEFT", rev and -at or at, 0
        end
        -- kept for a packed bar's copy of the cell (Drivers\AD_AuraBarRows.lua)
        p.w, p.h = vertical and cross or cell, vertical and cell or cross
        p.f:SetSize(p.w, p.h)
        p.f:SetPoint(p.pt, entry.pipHost, p.pt, p.ox, p.oy)
        -- outer size: a square is the cell; a circle the smaller side; a
        -- diamond that side scaled so its corners touch the cell's edges
        local cw, chh = (vertical and cross or cell), (vertical and cell or cross)
        local ow, oh
        if square then
            ow, oh = cw, chh
        else
            local s = P(math.min(cw, chh) * ((shape == "diamond") and 0.7071 or 1))
            ow, oh = s, s
        end
        local iw, ih = math.max(px, ow - 2 * th), math.max(px, oh - 2 * th)
        local function PlaceTex(t, w, h, inset)
            t:ClearAllPoints()
            if square then
                t:SetPoint("TOPLEFT", p.f, "TOPLEFT", inset, -inset)
            else
                t:SetPoint("CENTER", p.f, "CENTER", 0, 0)
            end
            t:SetSize(w, h)
            t:SetRotation(rot)
        end
        PlaceTex(p.border, ow, oh, 0)
        p.border:SetTexture(WHITE)
        p.border:SetVertexColor(bc[1], bc[2], bc[3], borderOn and (bc[4] or 1) or 0)
        PlaceTex(p.bg, iw, ih, th)
        PlaceTex(p.dim, iw, ih, th)
        if gap < 0 and i < n then
            -- its empty tint ends where the next one starts, so none is drawn twice
            local far = -gap
            p.dim:ClearAllPoints()
            p.dim:SetPoint("TOPLEFT", p.f, "TOPLEFT", (not vertical and rev) and far or 0, (vertical and not rev) and -far or 0)
            p.dim:SetSize(vertical and iw or iw - far, vertical and ih - far or ih)
        end
        p.bg:SetTexture(bgPath)
        p.bg:SetVertexColor(bgC[1], bgC[2], bgC[3], bgA)
        p.border:SetShown(not owned)
        p.bg:SetShown(not owned)
        p.dim:SetTexture(fillPath)
        -- icons: the picture in the cell instead of the dim copy and the lit bar
        -- (a rotated diamond keeps the whole picture: a crop would undo the turn)
        if icons then
            PlaceTex(p.art, iw, ih, th)
            p.art:SetTexture(artFile)
            if rot == 0 then p.art:SetTexCoord(al, ar, at0, ab) end
            p.art:Show()
        else
            p.art:Hide()
        end
        p.dim:SetShown(not icons)
        -- the lit bar fills the inset rect; swapping its texture makes a new
        -- texture object, so the mask and rotation go on whatever is current
        local lb = p.litBar
        lb:ClearAllPoints()
        if square then
            lb:SetPoint("TOPLEFT", p.f, "TOPLEFT", th, -th)
        else
            lb:SetPoint("CENTER", p.f, "CENTER", 0, 0)
        end
        lb:SetSize(iw, ih)
        lb:SetShown(not icons)
        lb:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
        lb:SetReverseFill(rev)
        if p.litPath ~= fillPath then
            p.litPath = fillPath
            lb:SetStatusBarTexture(fillPath)
        end
        local lt = lb:GetStatusBarTexture()
        if p.litTex ~= lt then
            p.litTex = lt
            lt:AddMaskTexture(p.maskLit)
        end
        lt:SetRotation(rot)
        -- the cell's window in the fill's units (tenths for soul shards)
        local wlo, whi = i - 0.5, i
        if res and Bars.ResPowers then wlo, whi = Bars.ResPowers.PipWindow(entry.powerType, i) end
        lb:SetMinMaxValues(wlo, whi)
        -- Masks: the circle mask on circles, else plain white oversized by a
        -- pixel each side, so a mask edge never sits on the texture's edge
        -- (that softens it). A bilinear mask fades its outer half texel across
        -- the cell (an 8x8 mask blurs about 4px of a 60px cell), so squares
        -- sample NEAREST; the circle keeps its smooth edge, and a diamond's
        -- rotated edge resamples either way.
        for _, m in ipairs({ p.maskOuter, p.maskInner, p.maskLit }) do
            m:SetTexture(maskPath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE",
                square and "NEAREST" or "LINEAR")
            m:ClearAllPoints()
            m:SetRotation(rot)
        end
        if square then
            p.maskOuter:SetPoint("TOPLEFT", p.f, "TOPLEFT", -px, px)
            p.maskOuter:SetSize(ow + 2 * px, oh + 2 * px)
            p.maskInner:SetPoint("TOPLEFT", p.f, "TOPLEFT", th - px, -(th - px))
            p.maskInner:SetSize(iw + 2 * px, ih + 2 * px)
            p.maskLit:SetPoint("TOPLEFT", lb, "TOPLEFT", -px, px)
            p.maskLit:SetSize(iw + 2 * px, ih + 2 * px)
        else
            p.maskOuter:SetPoint("CENTER", p.f, "CENTER", 0, 0)
            p.maskOuter:SetSize(ow, oh)
            p.maskInner:SetPoint("CENTER", p.f, "CENTER", 0, 0)
            p.maskInner:SetSize(iw, ih)
            p.maskLit:SetPoint("CENTER", lb, "CENTER", 0, 0)
            p.maskLit:SetSize(iw, ih)
        end
        -- the lit look, for a layer the game draws over this cell
        p.cut = not square and maskPath or nil
        p.cutW, p.cutH, p.rot = iw, ih, rot
        -- the ring's hole: exactly the background's rect, kept outside it (CLAMPTOWHITE)
        local hole = p.maskHole
        hole:SetTexture(Bars.PIP_HOLE .. ((shape == "circle") and "circle" or "square"), "CLAMPTOWHITE", "CLAMPTOWHITE",
            square and "NEAREST" or "LINEAR")
        PlaceTex(hole, iw, ih, th)
        p.f:Show()
    end
    Bars.PipsPlaced(entry, n)
end

-- The per-tick path: max, colour, value and text only; re-running visibility
-- and layout per power tick costs idle CPU. Setters are memoised; segments,
-- ticks and the cost preview re-lay only when the plain max changes.
local function ResourceRefresh(entry)
    local shell, rec = entry.shell, entry.rec
    local pt = entry.powerType
    if not pt then return end

    local RP = Bars.ResPowers
    local maxv = RP and RP.Max(pt) or UnitPowerMax("player", pt)
    local plainMax = (maxv ~= nil and not (issecretvalue and issecretvalue(maxv))) and maxv or nil
    if plainMax and plainMax > 0 then
        cachedMax[pt] = plainMax
    end
    -- a retail power this character lacks keeps the bar hidden (a secret max
    -- decides nothing); the classic powers show their empty bar as before
    if RP then
        local miss = RP.Missing(pt, plainMax)
        if miss ~= (entry.stateHidden == true) then
            entry.stateHidden = miss
            ApplyVisibility(entry)
        end
    end
    -- no plain max read yet: a point power's own count, never 100 (3 holy
    -- power would draw as 3 %)
    local range = cachedMax[pt] or Bars.PlainMax(entry) or 100
    -- the fill's units per point: tenths for Destruction's shards, so a spec
    -- swap re-ranges the bar too
    local scale = RP and RP.Scale(pt) or 1
    if entry.lastMax ~= range or entry.lastScale ~= scale then
        entry.lastMax, entry.lastScale = range, scale
        -- folded: the fill runs to the middle, the second lap lights past it
        local RC = Bars.ResCells
        shell.fill:SetMinMaxValues(0, ((RC and RC.FillRange(entry, range)) or range) * scale)
        -- No dividers on a resource bar: tick marks are its per-point marks,
        -- and a pips bar draws its own cells.
        if entry.segments ~= 1 then
            entry.segments = 1
            LayoutDividers(shell, rec, 1)
        end
        -- the equal-parts trim needs the count: styling ran before it was known
        Bars.EvenFill(entry)
        LayoutPips(entry)
        LayoutTicks(entry)
        PredictLayout(entry)
    end

    local r, g, b, a, hidden = ResourceColor(entry)
    if entry.crEnds then Bars.ResColor.PaintEnds(entry) end
    if hidden then
        -- the client's colour for secret power is never compared: painted
        -- every pass, the cache cleared so the plain colour paints again after
        entry.cr, entry.cg, entry.cb, entry.ca = nil, nil, nil, nil
        shell.fill:SetStatusBarColor(r, g, b, a)
        if Bars.ResCells then Bars.ResCells.Painted(entry) end
        ResourceTextTint(entry, nil, nil, nil, true)
    else
        local barMoved = entry.cr ~= r or entry.cg ~= g or entry.cb ~= b or entry.ca ~= a
        if barMoved then
            -- the alpha rides along: the pips paint from this cache
            entry.cr, entry.cg, entry.cb, entry.ca = r, g, b, a
            shell.fill:SetStatusBarColor(r, g, b, a)
            if entry.pipsOn then
                PaintPips(entry)
            elseif Bars.ResCells then
                Bars.ResCells.Painted(entry)   -- the bar-style slots wear it too
            end
        end
        -- pips under power rows that read secret take the client's colour
        -- every pass; back on plain power the plain colours paint again
        if entry.pipsOn then
            if HiddenPips(entry) then
                entry.pipsHidden = true
            elseif entry.pipsHidden then
                entry.pipsHidden = nil
                if not barMoved then PaintPips(entry) end
            end
        end
        -- the texts: a row's colour, the bar's colour, or their own colours
        ResourceTextTint(entry, r, g, b, barMoved)
    end
    -- text 1 wears the cast's color over any other; its own comes back with the next pass
    if entry.chText and shell.texts.res then
        local c = entry.chColor
        shell.texts.res:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        entry.txMode = nil
    end
    -- glows of rows that read secret follow the power through the client's alpha
    if entry.crGlowHidden and Bars.Glow and Bars.Glow.RowsAlpha then Bars.Glow.RowsAlpha(entry) end
    if entry.restOn then Bars.Rest.Feed(entry) end

    local cur, words = ResourceCurrent(pt), nil
    -- a count only the game may draw: our own cells stand empty under its
    -- layer, and the texts take the count as it is
    if Bars.GameCount then cur, words = Bars.GameCount.Take(entry, cur) end
    if cur == nil then
        if words ~= nil then ResourceText(entry, words, range) end
        return
    end
    -- Displayed, never compared; smoothing is the engine's interpolation.
    -- Pips keep the continuous fill empty and light their cells instead.
    if not entry.pipsOn then
        local interp = (R(rec, "fill", "smoothing") ~= false) and INTERP_SMOOTH or INTERP_NONE
        -- under bar-style rune / essence slots the count steps, never glides
        if words ~= nil or (Bars.ResCells and Bars.ResCells.NoSmooth(entry)) then interp = INTERP_NONE end
        local shown = (Bars.ResCells and Bars.ResCells.SlotsDrawAll(entry)) and 0 or cur
        if interp then shell.fill:SetValue(shown, interp) else shell.fill:SetValue(shown) end
    end
    -- the readout may take another read of the same power (whole shards)
    if words == nil then words = (RP and RP.Owns(pt) and RP.TextValue(pt, cur)) or cur end
    ResourceText(entry, words, range)
    if entry.pipsOn and not (RP and RP.OwnsPips(entry)) then
        -- the value straight into every lit bar: the widget lights the cell
        -- whose window it falls in, nothing is read back
        for i = 1, entry.pipCount or 0 do
            local p = entry.pips[i]
            if p then p.litBar:SetValue(cur) end
        end
    end
    -- second laps and charged marks take the same value
    if Bars.ResCells then Bars.ResCells.Feed(entry, cur) end
    -- Cost icons: the value into every detector, each detector's width into its
    -- lit copy's alpha (never compared). The width moves at layout, one tick
    -- after SetValue, so it is read now and again on the next frame.
    if entry.costIconsOn then
        for i = 1, entry.costIconCount or 0 do
            local ci = entry.costIcons[i]
            if ci then Bars.FeedCostIcon(entry, ci, cur) end
        end
        if NS.Events and NS.Events.Coalesce then
            NS.Events.Coalesce("adbars_cost_" .. tostring(rec.id), function()
                if not entry.costIconsOn then return end
                for i = 1, entry.costIconCount or 0 do
                    local ci = entry.costIcons[i]
                    if ci then Bars.FeedCostIcon(entry, ci, nil, true) end
                end
            end)
        end
    end
    if RP then RP.Refresh(entry) end   -- rune cells run their own timers
end

-- full (re)setup for one resource bar: type, range, segments, ticks, colour;
-- true when the power it shows moved
local function ResourceEnsure(entry)
    local moved = ResourceSyncType(entry)
    entry.lastMax = nil      -- re-derive the range: segments, ticks, preview
    entry.cr, entry.cg, entry.cb = nil, nil, nil
    entry.txMode = nil
    entry.stateHidden = false     -- the refresh hides a power the character lacks
    if Bars.Rest then Bars.Rest.Sync(entry) end
    ResourceRefresh(entry)
    ApplyVisibility(entry)
    EnsurePredictEvents()
    if Bars.ResPowers then Bars.ResPowers.Sync() end
    return moved
end

-- The shown power changed (a druid's form): a bar with a look per power is
-- styled again whole, since its colors, texts and ticks may all differ; the
-- rest only re-read their power. Not the editor's preview: it shows the look
-- being edited.
function Bars.FormChanged(entry)
    local lk = entry.rec and entry.rec.looks
    if lk and lk.by == "power" and entry.holder and not entry.isPreview then
        Bars.EnsureBar(entry.rec, entry.holder)
    else
        -- a States row for one power: the new power runs its own rows
        if ResourceEnsure(entry) and Bars.ResColor then Bars.ResColor.PowerMoved(entry) end
    end
end

-- Which of the two power events serves this power. Forever regenerates mana
-- between the server's updates (its own player frame redraws it every frame),
-- so mana fills smoothly there only on the frequent event.
function Bars.PowerFrequent(pt)
    local info = POWER_ALL[pt]
    if not info then return false end
    if info.foreverFrequent and NS.IsForever == true then return true end
    return info.frequent == true
end

local function ResourceIsFrequent(entry)
    return Bars.PowerFrequent(entry.powerType)
end

-- Spell costs: plain numbers (GetSpellPowerCost is not secret)
local function SpellCostFor(spellID, pt)
    if not (spellID and pt and C_Spell.GetSpellPowerCost) then return nil end
    local costs = C_Spell.GetSpellPowerCost(spellID)
    if type(costs) ~= "table" then return nil end
    for _, c in ipairs(costs) do
        if c.type == pt then
            local v = c.cost
            if v ~= nil and not (issecretvalue and issecretvalue(v)) and type(v) == "number" and v > 0 then
                -- five shards is the most you can hold: a bigger cost came in tenths
                if pt == 7 and v > 5 then v = v / 10 end
                return v
            end
        end
    end
    return nil
end

-- the cost marks (a States row's COST MARK, Bars\AD_ResColors.lua) resolved
-- against this bar's power: one { eff, cost, frac } per spell that costs it,
-- each read as the rank you know (a higher rank costs more) or its override
-- (re-laid on SPELLS_CHANGED)
function ResourceCostList(entry, range)
    if not range or range <= 0 then return nil end
    local CRm = Bars.ResColor
    local spells = CRm and CRm.MarkSpells(entry.rec, entry.powerType)
    if not spells then return nil end
    local out = {}
    for _, sid in ipairs(spells) do
        local cost = SpellCostFor(sid, entry.powerType)
        if cost then out[#out + 1] = { eff = sid, cost = cost, frac = cost / range } end
    end
    if #out == 0 then return nil end
    return out
end

function ResourceCostFractions(entry, range)
    local items = ResourceCostList(entry, range)
    local out = {}
    for i, it in ipairs(items or {}) do out[i] = it.frac end
    -- item marks (Bars\AD_ItemTicks.lua) ride the same list
    local IT = Bars.ItemTicks
    if IT then IT.Fractions(entry, range, out) end
    if #out == 0 then return nil end
    return out
end

-- A cost can move with an aura (a cost cut while a cooldown or form runs):
-- the cost marks and icons re-lay when a cost they show changed.
local function ResourceCostsMoved()
    ForEach("resource", function(e)
        local rec = e.rec
        if R(rec, "ticks", "ticksShow") ~= true then return end
        local CRm = Bars.ResColor
        if not (CRm and CRm.HasMarks(rec)) then return end
        local items = ResourceCostList(e, 1)
        local sig = ""
        for _, it in ipairs(items or {}) do sig = sig .. tostring(it.eff) .. ":" .. tostring(it.cost) .. "," end
        if e.costSig ~= sig then
            e.costSig = sig
            LayoutTicks(e)
        end
    end)
end
Bars.ResourceCostsMoved = ResourceCostsMoved

-- Spell cost preview: on UNIT_SPELLCAST_START (the player's casts are not
-- secret) the spell's cost becomes a texture anchored to the fill edge, which
-- the engine places from the secret value, running back by cost/max; a clipping
-- host keeps it inside the bar. Instant casts never start, so they never draw.
-- The gain preview is its mirror: what the cast will add runs forward from the
-- same edge, the clip stopping it at full (Bars.GainFor: learned, the game
-- reports no gain).
local predictArmed = false

-- One strip at the fill edge, amount/range long: back from it (a cost) or
-- forward (a gain); hidden for no amount.
function Bars.PredictStrip(entry, key, amount, forward, range, W, H, color, alpha)
    local tex = entry[key]
    if not amount then
        if tex then tex:Hide() end
        return
    end
    if not tex then
        tex = entry.predClip:CreateTexture(nil, "ARTWORK")
        entry[key] = tex
    end
    local rec = entry.rec
    tex:SetColorTexture(color[1], color[2], color[3], alpha)
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local frac = math.min(1, amount / range)
    local ft = entry.shell.fillTex
    tex:ClearAllPoints()
    if vertical then
        tex:SetSize(W, math.max(1, H * frac))
        if forward then
            if rev then tex:SetPoint("TOP", ft, "BOTTOM") else tex:SetPoint("BOTTOM", ft, "TOP") end
        elseif rev then tex:SetPoint("BOTTOM", ft, "BOTTOM") else tex:SetPoint("TOP", ft, "TOP") end
    else
        tex:SetSize(math.max(1, W * frac), H)
        if forward then
            if rev then tex:SetPoint("RIGHT", ft, "LEFT") else tex:SetPoint("LEFT", ft, "RIGHT") end
        elseif rev then tex:SetPoint("LEFT", ft, "LEFT") else tex:SetPoint("RIGHT", ft, "RIGHT") end
    end
    tex:Show()
end

function PredictLayout(entry)
    local shell, rec = entry.shell, entry.rec
    if Bars.RectHidden(shell.fill) then return end   -- pinned to a nameplate
    -- a cast's cost, else a queued ability's while that is asked for
    local cost = entry.predCost
    if not cost and R(rec, "predict", "predictQueued") == true then cost = entry.predQCost end
    if R(rec, "predict", "predictEnabled") ~= true then cost = nil end
    local gain = R(rec, "predict", "predictGain") == true and entry.predGain or nil
    -- a folded fill shows two laps: a cost or a gain has no single place on it
    local folded = Bars.ResCells and Bars.ResCells.Folded(entry)
    local range = entry.lastMax or (entry.powerType and cachedMax[entry.powerType]) or 0
    local fill = shell.fill
    local W, H = fill:GetWidth() or 0, fill:GetHeight() or 0
    -- nor has it on a ring: a strip there would need the angle of a hidden power
    -- nor on cells, whose fill stands empty
    if folded or entry.ring or entry.pipsOn or range <= 0 or W <= 1 or H <= 1 then cost, gain = nil, nil end
    if (cost or gain) and not entry.predClip then
        local clip = CreateFrame("Frame", nil, shell)
        clip:SetAllPoints(fill)
        -- over a colour rule's layers (Bars\AD_ResColors.lua)
        clip:SetFrameLevel(fill:GetFrameLevel() + Bars.LADDER.fillMarks)
        clip:SetClipsChildren(true)
        entry.predClip = clip
    end
    Bars.PredictStrip(entry, "predTex", cost, false, range, W, H,
        R(rec, "predict", "predictColor") or { 1, 1, 1, 1 }, R(rec, "predict", "predictAlpha") or 0.5)
    Bars.PredictStrip(entry, "gainTex", gain, true, range, W, H,
        R(rec, "predict", "predictGainColor") or { 0.48, 0.85, 0.56, 1 }, R(rec, "predict", "predictGainAlpha") or 0.5)
end

-- A spell's gain, learned from your own casts (the game reports none): the
-- power read as it starts, and the first rise within GAIN_WAIT after it lands
-- (a later rise, like an Overload landing, is not its own). Only while power
-- is plain; once learned it draws with secret power too. [power:spell] = gain.
Bars.GAIN_WAIT = 0.5
function Bars.Gains()
    local St = NS.Store
    local u = St and St.UI and St.UI()
    if not u then
        Bars.gainsLocal = Bars.gainsLocal or {}
        return Bars.gainsLocal
    end
    u.powerGains = u.powerGains or {}
    return u.powerGains
end
function Bars.GainFor(pt, spellID)
    if not (pt and spellID) then return nil end
    local g = Bars.Gains()[pt .. ":" .. spellID]
    return (type(g) == "number" and g > 0) and g or nil
end
-- the player's power in points, or nil while it is secret
function Bars.PlainPower(pt)
    local RP = Bars.ResPowers
    if RP and RP.Pseudo(pt) then return nil end
    -- Destruction's shards come in tenths, and a cast adds two or three of those
    local scale = RP and RP.Scale(pt) or 1
    local v
    if scale > 1 then v = UnitPower("player", pt, true) else v = UnitPower("player", pt) end
    if type(v) ~= "number" or (issecretvalue and issecretvalue(v)) then return nil end
    return v / scale
end

-- The change beside text 1 while a cast runs, in that text's own terms.
function Bars.ChangeWord(entry, n)
    local fmt = R(entry.rec, "text", "resFormat")
    if fmt == "percent" or fmt == "pctnum" then
        local max = entry.lastMax or 0
        if max <= 0 then return nil end
        return math.floor(n / max * 100 + 0.5) .. (fmt == "percent" and "%" or "")
    end
    if fmt == "abbreviated" and AbbreviateNumbers then return AbbreviateNumbers(n) end
    n = math.floor(n * 10 + 0.5) / 10
    return n == math.floor(n) and ("%d"):format(n) or ("%.1f"):format(n)
end
function Bars.SyncChange(entry)
    local rec = entry.rec
    local text, color
    if R(rec, "text", "resChange") == true and R(rec, "text", "resShow") ~= false then
        local cost = entry.predCost or entry.predQCost
        local n = cost or entry.predGain
        local word = n and Bars.ChangeWord(entry, n)
        if word then
            text = (cost and " (-" or " (+") .. word .. ")"
            if cost then color = R(rec, "text", "resCostColor") else color = R(rec, "text", "resGainColor") end
        end
    end
    if text == entry.chText and color == entry.chColor then return end
    entry.chText, entry.chColor = text, color
    ResourceRefresh(entry)
end
-- the cast landed: its powers are watched for their first rise
function Bars.GainLanded(spellID)
    local c = Bars.gainCast
    if not (c and c.castID == spellID) then return end
    Bars.gainCast = nil
    c.untilT = GetTime() + Bars.GAIN_WAIT
    Bars.gainWait = c
    Bars.GainCheck()
    -- once more a moment later, should the rise come with no power event
    if Bars.gainWait == c and C_Timer then C_Timer.After(0.25, Bars.GainCheck) end
end
function Bars.GainCheck()
    local w = Bars.gainWait
    if not w then return end
    if GetTime() > w.untilT then
        Bars.gainWait = nil
        return
    end
    local left = false
    for pt, base in pairs(w.base) do
        local now = Bars.PlainPower(pt)
        if now and now > base then
            Bars.Gains()[pt .. ":" .. w.castID] = now - base
            w.base[pt] = nil
        elseif now then
            left = true
        else
            w.base[pt] = nil
        end
    end
    if not left then Bars.gainWait = nil end
end

local function PredictStart(spellID)
    local base
    ForEach("resource", function(e)
        local cost = R(e.rec, "predict", "predictEnabled") == true
        local gain = R(e.rec, "predict", "predictGain") == true
        local words = R(e.rec, "text", "resChange") == true
        cost, gain = cost or words, gain or words
        if cost then e.predCost = SpellCostFor(spellID, e.powerType) end -- raw-id: the cast the game reports
        if gain then
            e.predGain = Bars.GainFor(e.powerType, spellID)
            -- a spell that costs none of this power is learned as it lands
            local pt = e.powerType
            local now = pt and not SpellCostFor(spellID, pt) and Bars.PlainPower(pt) -- raw-id: the cast the game reports
            if now then
                base = base or {}
                base[pt] = now
            end
        end
        if cost or gain then PredictLayout(e) end
        if words then Bars.SyncChange(e) end
    end)
    Bars.gainCast = base and { castID = spellID, base = base } or nil -- raw-id: the cast the game reports
    Bars.predSpell = spellID
end

local function PredictClear()
    ForEach("resource", function(e)
        if e.predCost or e.predGain then
            e.predCost, e.predGain = nil, nil
            PredictLayout(e)
        end
        Bars.SyncChange(e)
    end)
end

local function AnyPredict()
    for _, e in pairs(live) do
        if e.kind == "resource" and (R(e.rec, "predict", "predictEnabled") == true
            or R(e.rec, "predict", "predictGain") == true or R(e.rec, "text", "resChange") == true) then
            return true
        end
    end
    return false
end

-- A next-swing ability queued (WoW Forever: the current spell, plain, with
-- its own event): its cost stays marked until the swing lands or it is
-- cancelled (Drivers\AD_DriverToggle.lua reads which one).
local function PredictQueue()
    local DT = NS.DriverToggle
    local q = DT and DT.ReadQueued and DT.ReadQueued()
    ForEach("resource", function(e)
        local want = q and R(e.rec, "predict", "predictEnabled") == true
            and R(e.rec, "predict", "predictQueued") == true
        local c = want and SpellCostFor(q, e.powerType) or nil -- raw-id: the ability the game reports queued
        if e.predQCost ~= c then
            e.predQCost = c
            PredictLayout(e)
            Bars.SyncChange(e)
        end
    end)
end

local PREDICT_END_EVENTS = { "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }

-- armed only while a resource bar wants the preview; own subscriber key, so
-- the shared "adbars" cast handler is untouched
function EnsurePredictEvents()
    if predictArmed or not AnyPredict() then return end
    predictArmed = true
    SafeOn("UNIT_SPELLCAST_START", "adbarspred", function(_, unit, _, spellID)
        if unit == "player" then PredictStart(spellID) end
    end, PLAYER)
    for _, ev in ipairs(PREDICT_END_EVENTS) do
        SafeOn(ev, "adbarspred", function(event, unit, _, spellID)
            if unit ~= "player" then return end
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                Bars.GainLanded(spellID)
            elseif Bars.gainCast and Bars.gainCast.castID == spellID then
                Bars.gainCast = nil
            end
            -- another spell's end (a key pressed mid-cast fails, an off-GCD
            -- spell lands) leaves the cast's previews standing
            if spellID ~= nil and Bars.predSpell ~= nil and spellID ~= Bars.predSpell then return end
            Bars.predSpell = nil
            PredictClear()
        end, PLAYER)
    end
    -- a landed cast's gain arrives with the power
    SafeOn("UNIT_POWER_UPDATE", "adbarsgain", function(_, unit)
        if unit == "player" and Bars.gainWait then Bars.GainCheck() end
    end, PLAYER)
    if NS.IsForever then
        SafeOn("CURRENT_SPELL_CAST_CHANGED", "adbarspred", PredictQueue)
        PredictQueue()
    end
end

local function ReleasePredictEvents()
    if not predictArmed or AnyPredict() then return end
    predictArmed = false
    Events.Off("UNIT_SPELLCAST_START", "adbarspred")
    for _, ev in ipairs(PREDICT_END_EVENTS) do Events.Off(ev, "adbarspred") end
    Events.Off("UNIT_POWER_UPDATE", "adbarsgain")
    Events.Off("CURRENT_SPELL_CAST_CHANGED", "adbarspred")
end

-- Health runtime: one unit's health (rec.driver.unit) with incoming heals,
-- absorb shields and heal absorbs drawn against it. On Forever everything it
-- reads can be secret: UnitHealth, UnitHealthPercent and heal or absorb
-- amounts always, UnitHealthMax for units that are not player-controlled,
-- UnitExists in combat (the docs call it plain). Nothing is compared or
-- truth-tested; values only go into secret-safe sinks. NumericRuleFormatter's
-- FormatNumber is untainted-only: never pass it health. Target of target is
-- not offered (no events; it would need polling). One table (HB): near the
-- 200-local limit.

local HB = {}
HB.KEY = "adbarshp"
HB.PREVIEW = 0.65        -- the edit-session preview: this much health
HB.EPS = 0.0001          -- curve step width (curves interpolate)
HB.SHIELD_FILL = "Interface\\RaidFrame\\Shield-Fill"
HB.SHIELD_STRIPES = "Interface\\RaidFrame\\Shield-Overlay"
HB.SHIELD_GLOW = "Interface\\RaidFrame\\Shield-Overshield"
HB.PREVIEW_NAMES = { player = "Player", target = "Target", focus = "Focus", pet = "Pet",
    party1 = "Party 1", party2 = "Party 2", party3 = "Party 3", party4 = "Party 4" }

function HB.Unit(entry)
    local d = entry.rec.driver
    return (d and d.unit) or "player"
end

function HB.Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- The unit is plainly not there (edit-session preview only; a secret answer
-- never counts as missing).
function HB.Missing(unit)
    if unit == "player" then return false end
    local ex = UnitExists(unit)
    if issecretvalue and issecretvalue(ex) then return false end
    return not ex
end

-- 0..1 -> 0..100 for the percent text (Blizzard's own constant when present)
function HB.Scale()
    if HB.scale == nil then
        if CurveConstants and CurveConstants.ScaleTo100 then
            HB.scale = CurveConstants.ScaleTo100
        elseif C_CurveUtil and C_CurveUtil.CreateCurve then
            local c = C_CurveUtil.CreateCurve()
            c:AddPoint(0, 0)
            c:AddPoint(1, 100)
            HB.scale = c
        else
            HB.scale = false
        end
    end
    return HB.scale or nil
end

-- Colour sources
function HB.ClassColor(unit)
    local _, token = UnitClass(unit)
    if token == nil then return nil end
    if not (issecretvalue and issecretvalue(token)) then
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
        return c and CreateColor(c.r, c.g, c.b, 1) or nil
    end
    -- a secret class token: the class colour API takes it as-is
    if C_ClassColor and C_ClassColor.GetClassColor then
        return C_ClassColor.GetClassColor(token)
    end
    return nil
end

-- reaction (hostile / neutral / friendly), grey when another player tapped
-- it; a secret reaction falls back to the selection colour, a pure sink
function HB.ReactionColor(unit)
    local pc = HB.Plain(UnitPlayerControlled and UnitPlayerControlled(unit))
    local td = HB.Plain(UnitIsTapDenied and UnitIsTapDenied(unit))
    if pc == false and td == true then return CreateColor(0.5, 0.5, 0.5, 1) end
    local r = HB.Plain(UnitReaction and UnitReaction(unit, "player"))
    local c = r and FACTION_BAR_COLORS and FACTION_BAR_COLORS[r]
    if c then return CreateColor(c.r, c.g, c.b, 1) end
    if UnitSelectionColor then return CreateColor(UnitSelectionColor(unit)) end
    return nil
end

-- the gradient: empty -> half -> full, plain colours, cached by recipe. The
-- colours' alphas ride the points and the recipe, so opacity edits show.
function HB.GradientCurve(entry)
    local rec = entry.rec
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local lo = R(rec, "fill", "gradLowColor") or { 1, 0.15, 0.15, 1 }
    local mid = R(rec, "fill", "gradMidColor") or { 1, 0.82, 0.1, 1 }
    local hi = R(rec, "fill", "gradHighColor") or { 0.2, 0.85, 0.3, 1 }
    local hash = string.format("%.3f,%.3f,%.3f,%.3f|%.3f,%.3f,%.3f,%.3f|%.3f,%.3f,%.3f,%.3f",
        lo[1], lo[2], lo[3], lo[4] or 1, mid[1], mid[2], mid[3], mid[4] or 1,
        hi[1], hi[2], hi[3], hi[4] or 1)
    if entry.hpGrad and entry.hpGradHash == hash then return entry.hpGrad end
    local c = C_CurveUtil.CreateColorCurve()
    c:AddPoint(0, CreateColor(lo[1], lo[2], lo[3], lo[4] or 1))
    c:AddPoint(0.5, CreateColor(mid[1], mid[2], mid[3], mid[4] or 1))
    c:AddPoint(1, CreateColor(hi[1], hi[2], hi[3], hi[4] or 1))
    entry.hpGrad, entry.hpGradHash = c, hash
    return c
end

-- A colour or opacity curve's answer for the unit's health now.
function HB.Ask(unit, curve)
    if NS.Caps then return NS.Caps.Health(unit, curve) end
    return UnitHealthPercent(unit, true, curve)
end

-- the fill colour for this refresh, painted straight onto the fill. Every
-- path ends in a setter that takes secrets; nothing is read back.
function HB.PaintBase(entry, unit, preview)
    local rec, fill = entry.rec, entry.shell.fill
    local mode = R(rec, "fill", "colorMode") or "fill"
    local col
    if mode == "gradient" then
        local curve = HB.GradientCurve(entry)
        if curve then
            if preview then col = curve:Evaluate(HB.PREVIEW)
            else col = HB.Ask(unit, curve) end
        end
    elseif mode == "class" then
        if unit == "player" or preview then
            col = HB.ClassColor("player")
        else
            -- class for a player, reaction for a creature; an unknown
            -- (secret) answer picks between the two C-side
            local isPlayer = UnitIsPlayer(unit)
            local cc, rc = HB.ClassColor(unit), HB.ReactionColor(unit)
            if issecretvalue and issecretvalue(isPlayer) then
                local tex = entry.shell.fillTex
                if cc and rc and tex.SetVertexColorFromBoolean then
                    tex:SetVertexColorFromBoolean(isPlayer, cc, rc)
                    return
                end
                col = rc or cc
            elseif isPlayer then
                col = cc or rc
            else
                col = rc
            end
        end
    elseif mode == "reaction" then
        if preview then
            local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[2]
            col = CreateColor(c and c.r or 1, c and c.g or 0.1, c and c.b or 0.1, 1)
        else
            col = HB.ReactionColor(unit)
        end
    end
    if col and mode == "gradient" and col.GetRGBA then
        -- all four: the gradient colours' own alphas
        fill:SetStatusBarColor(col:GetRGBA())
    elseif col and col.GetRGB then
        fill:SetStatusBarColor(col:GetRGB())
    else
        fill:SetStatusBarColor(BarColorOf(rec))
    end
end

-- Threshold bands: textures over the fill, alpha from a step curve.
-- The bands in play, ascending: { p = 0..1, color }; nil when off.
function HB.Bands(rec)
    if R(rec, "healththresholds", "hpthEnabled") ~= true then return nil end
    local list = {}
    for i = 2, 1 + BandCount(rec, "healththresholds", "hpthCount") do
        local v = tonumber(R(rec, "healththresholds", "hpth" .. i .. "Value")) or 0
        if v > 0 and v < 100 then
            list[#list + 1] = { p = v / 100,
                color = R(rec, "healththresholds", "hpth" .. i .. "Color") or { 1, 0, 0, 1 },
                fin = R(rec, "healththresholds", "hpth" .. i .. "End") }
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.p < b.p end)
    local dd = {}
    for _, b in ipairs(list) do
        if dd[#dd] and math.abs(dd[#dd].p - b.p) < 0.0005 then dd[#dd] = b else dd[#dd + 1] = b end
    end
    return dd
end

-- One band's step curve: `on` while the band holds, 0 elsewhere.
function HB.StepCurve(p, below, on)
    local c = NS.Caps and NS.Caps.AlphaCurve() or C_CurveUtil.CreateCurve()
    if below then
        c:AddPoint(0, on)
        c:AddPoint(p, on)
        c:AddPoint(p + HB.EPS, 0)
        c:AddPoint(1, 0)
    else
        c:AddPoint(0, 0)
        c:AddPoint(p - HB.EPS, 0)
        c:AddPoint(p, on)
        c:AddPoint(1, on)
    end
    return c
end

-- (Re)build the band textures and their alpha curves. The textures live on the
-- fill, under the sheen, covering the fill texture, so a band paints only the
-- filled part. "Below": the lowest band that holds wins; "above": the highest.
function HB.BuildBands(entry)
    local rec, shell = entry.rec, entry.shell
    local bands = HB.Bands(rec)
    local below = (R(rec, "healththresholds", "hpthDirection") or "below") ~= "above"
    local texPath = ResolveBarTexture(R(rec, "fill", "texture"))
    entry.hpBandTex = entry.hpBandTex or {}
    local n = (bands and C_CurveUtil and C_CurveUtil.CreateCurve) and #bands or 0
    local hash = (below and "b" or "a") .. texPath
    for k = 1, n do
        local b = bands[k]
        hash = hash .. string.format("|%.3f:%.2f,%.2f,%.2f,%.2f", b.p, b.color[1], b.color[2], b.color[3],
            b.color[4] or 1)
    end
    if entry.hpBandHash ~= hash then
        entry.hpBandHash = hash
        -- Two curves a band: the pulse keeps the 0 / 1 gate, the texture shows
        -- the colour's alpha while the band holds (the same curve at alpha 1).
        entry.hpBandCurves, entry.hpBandFills = {}, {}
        for k = 1, n do
            local b = bands[k]
            local a = b.color[4] or 1
            entry.hpBandCurves[k] = HB.StepCurve(b.p, below, 1)
            entry.hpBandFills[k] = (a == 1) and entry.hpBandCurves[k] or HB.StepCurve(b.p, below, a)
        end
    end
    for k = 1, n do
        local b = bands[k]
        local t = entry.hpBandTex[k]
        if not t then
            t = shell.fill:CreateTexture(nil, "ARTWORK")
            entry.hpBandTex[k] = t
        end
        t:SetDrawLayer("ARTWORK", below and (1 + n - k) or k)
        -- Re-anchored every pass: a texture swap makes a new fill texture.
        t:ClearAllPoints()
        t:SetAllPoints(shell.fillTex)
        t:SetTexture(texPath)
        t:SetVertexColor(b.color[1], b.color[2], b.color[3], 1)
        t:Show()
    end
    for k = n + 1, #entry.hpBandTex do entry.hpBandTex[k]:Hide() end
    entry.hpBandN = n
    HB.BuildEnds(entry, n > 0 and bands or nil, below)
    HB.BuildPulse(entry, bands, below, texPath)
end

-- The gradient's end follows the thresholds: a layer per end colour in play,
-- the bar's own first, each one's opacity a curve that holds 1 only where its
-- thresholds win. With one end for all the shell's own gradient stays.
function HB.BuildEnds(entry, bands, below)
    local rec, shell = entry.rec, entry.shell
    local function Key(c) return string.format("%.3f,%.3f,%.3f,%.3f", c[1], c[2], c[3], c[4] or 1) end
    local own = R(rec, "fill", "gradientColor") or { 0, 0, 0, 0.45 }
    local ends, at = { own }, { [Key(own)] = 1 }
    -- each stretch of health from empty to full: its end colour's layer
    local seg, hash = {}, below and "b" or "a"
    if bands and R(rec, "fill", "useGradient") ~= false then
        for k, b in ipairs(bands) do
            local c = b.fin or own
            local key = Key(c)
            if not at[key] then
                ends[#ends + 1] = c
                at[key] = #ends
            end
            seg[k] = at[key]
            hash = hash .. string.format("|%.3f:%d", b.p, seg[k])
        end
    end
    local n = #ends > 1 and #ends or 0
    if n > 0 then
        if below then seg[#seg + 1] = 1 else table.insert(seg, 1, 1) end
        if entry.hpEndHash ~= hash then
            entry.hpEndHash = hash
            entry.hpEndCurves = {}
            for i = 1, n do
                local c = NS.Caps and NS.Caps.AlphaCurve() or C_CurveUtil.CreateCurve()
                local function V(k) return seg[k] == i and 1 or 0 end
                c:AddPoint(0, V(1))
                for k, b in ipairs(bands) do
                    c:AddPoint(below and b.p or (b.p - HB.EPS), V(k))
                    c:AddPoint(below and (b.p + HB.EPS) or b.p, V(k + 1))
                end
                c:AddPoint(1, V(#seg))
                entry.hpEndCurves[i] = c
            end
        end
    end
    entry.hpEnds = entry.hpEnds or {}
    for i = 1, n do
        local L = entry.hpEnds[i]
        if not L then
            L = CreateFrame("Frame", nil, shell)
            L:EnableMouse(false)
            L:SetAllPoints(shell.fill)
            L.tex = L:CreateTexture(nil, "ARTWORK")
            entry.hpEnds[i] = L
        end
        L:SetFrameLevel(shell.fill:GetFrameLevel() + Bars.LADDER.marks)
        -- re-anchored every pass: a texture swap makes a new fill texture
        L.tex:ClearAllPoints()
        L.tex:SetAllPoints(shell.fillTex)
        ApplySheen(L.tex, rec, entry.texApplied, ends[i])
        L:Show()
    end
    for i = n + 1, #entry.hpEnds do entry.hpEnds[i]:Hide() end
    entry.hpEndN = n
    shell.sheen:SetShown(n == 0 and R(rec, "fill", "useGradient") ~= false)
end

function HB.PaintEnds(entry, unit, preview)
    for i = 1, entry.hpEndN or 0 do
        local a
        local c = entry.hpEndCurves[i]
        if preview then a = c:Evaluate(HB.PREVIEW) else a = HB.Ask(unit, c) end
        -- no answer: the bar's own end stays
        if a == nil then a = (i == 1) and 1 or 0 end
        entry.hpEnds[i]:SetAlpha(a)
    end
end

-- "Pulse at the last threshold": the band that wins when all hold (the lowest
-- below, the highest above) throbs. Health is secret, so the loop plays in a
-- frame whose alpha that band's curve sets; nothing reads the health.
function HB.BuildPulse(entry, bands, below, texPath)
    local n = entry.hpBandN or 0
    local p = entry.hpPulse
    if n == 0 or R(entry.rec, "healththresholds", "hpthPulse") ~= true then
        if p then
            p.ag:Stop()
            p:Hide()
        end
        entry.hpPulseK = nil
        return
    end
    if not p then
        p = CreateFrame("Frame", nil, entry.shell.fill)
        p.tex = p:CreateTexture(nil, "ARTWORK")
        p.tex:SetAllPoints(p)
        p.tex:SetBlendMode("ADD")
        p.ag = p.tex:CreateAnimationGroup()
        p.ag:SetLooping("BOUNCE")
        local a = p.ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0)
        a:SetToAlpha(0.8)
        a:SetDuration(0.5)
        entry.hpPulse = p
    end
    local k = below and 1 or n
    entry.hpPulseK = k
    -- re-anchored every pass: a texture swap makes a new fill texture
    p:ClearAllPoints()
    p:SetAllPoints(entry.shell.fillTex)
    p.tex:SetTexture(texPath)
    local c = bands[k].color
    p.tex:SetVertexColor(c[1], c[2], c[3], 1)
    p:Show()
    if not p.ag:IsPlaying() then p.ag:Play() end
end

function HB.PaintBands(entry, unit, preview)
    local curves = entry.hpBandCurves
    local fills = entry.hpBandFills or curves
    for k = 1, entry.hpBandN or 0 do
        local t, c = entry.hpBandTex[k], fills and fills[k]
        if t and c then
            local a
            if preview then a = c:Evaluate(HB.PREVIEW) else a = HB.Ask(unit, c) end
            if a == nil then a = 0 end
            t:SetAlpha(a)
        end
    end
    HB.PaintEnds(entry, unit, preview)
    local pc = entry.hpPulseK and curves and curves[entry.hpPulseK]
    if pc and entry.hpPulse then
        local a
        if preview then a = pc:Evaluate(HB.PREVIEW) else a = HB.Ask(unit, pc) end
        if a == nil then a = 0 end
        entry.hpPulse:SetAlpha(a)
    end
end

-- Health text. "Color the health text too": one colour curve from the text's
-- own colour and the bands (all plain), evaluated from the secret percent.
function HB.TextCurve(entry)
    local rec = entry.rec
    if R(rec, "healththresholds", "hpthText") ~= true then return nil end
    local bands = HB.Bands(rec)
    if not (bands and C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local base = R(rec, "text", "hpColor") or { 0.95, 0.97, 1, 1 }
    local below = (R(rec, "healththresholds", "hpthDirection") or "below") ~= "above"
    -- the alphas too (the points carry them), or an opacity-only edit keeps
    -- the old curve
    local hash = (below and "b" or "a") .. string.format("|%.2f,%.2f,%.2f,%.2f", base[1], base[2], base[3],
        base[4] or 1)
    for _, b in ipairs(bands) do
        hash = hash .. string.format("|%.3f:%.2f,%.2f,%.2f,%.2f", b.p, b.color[1], b.color[2], b.color[3],
            b.color[4] or 1)
    end
    if entry.hpTextCurve and entry.hpTextHash == hash then return entry.hpTextCurve end
    local curve = C_CurveUtil.CreateColorCurve()
    local function P(x, c) curve:AddPoint(x, CreateColor(c[1], c[2], c[3], c[4] or 1)) end
    if below then
        P(0, bands[1].color)
        for i = 1, #bands do
            P(bands[i].p, bands[i].color)
            P(bands[i].p + HB.EPS, bands[i + 1] and bands[i + 1].color or base)
        end
        P(1, base)
    else
        P(0, base)
        for i = 1, #bands do
            P(bands[i].p - HB.EPS, bands[i - 1] and bands[i - 1].color or base)
            P(bands[i].p, bands[i].color)
        end
        P(1, bands[#bands].color)
    end
    entry.hpTextCurve, entry.hpTextHash = curve, hash
    return curve
end

-- The health readouts: text 1 ("hp"), then 2 and 3 as the count allows.
HB.RUNS = {
    { key = "hp",  fmt = "hpFormat",  n = 1 },
    { key = "hp2", fmt = "hp2Format", n = 2 },
    { key = "hp3", fmt = "hp3Format", n = 3 },
}

function HB.Text(entry, unit, preview)
    local count = R(entry.rec, "text", "hpCount") or 1
    local col
    local curve = HB.TextCurve(entry)
    if curve then
        if preview then col = curve:Evaluate(HB.PREVIEW)
        else col = HB.Ask(unit, curve) end
    end
    for _, run in ipairs(HB.RUNS) do
        local fs = entry.shell.texts[run.key]
        if run.n <= count and fs and fs:IsShown() then
            HB.TextRun(fs, R(entry.rec, "text", run.fmt) or "value", unit, preview)
            if col and col.GetRGBA then fs:SetTextColor(col:GetRGBA()) end
        end
    end
end

-- one readout in one format; every live value goes straight into a sink
function HB.TextRun(fs, fmt, unit, preview)
    if fmt == "none" then
        fs:SetText("")
        return
    end
    if preview then
        local max = 10000
        local cur = math.floor(max * HB.PREVIEW + 0.5)
        if fmt == "percent" then fs:SetFormattedText("%.0f%%", HB.PREVIEW * 100)
        elseif fmt == "pctnum" then fs:SetFormattedText("%.0f", HB.PREVIEW * 100)
        elseif fmt == "abbreviated" and AbbreviateNumbers then fs:SetText(AbbreviateNumbers(cur))
        elseif fmt == "valuemax" then fs:SetFormattedText("%d / %d", cur, max)
        else fs:SetText(cur) end
    elseif fmt == "percent" and HB.Scale() and UnitHealthPercent then
        fs:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, HB.Scale()))
    elseif fmt == "pctnum" and HB.Scale() and UnitHealthPercent then
        fs:SetFormattedText("%.0f", UnitHealthPercent(unit, true, HB.Scale()))
    elseif fmt == "abbreviated" and AbbreviateNumbers then
        fs:SetText(AbbreviateNumbers(UnitHealth(unit)))
    elseif fmt == "valuemax" then
        fs:SetFormattedText("%d / %d", UnitHealth(unit), UnitHealthMax(unit))
    else
        fs:SetText(UnitHealth(unit))
    end
end

-- the Name run on a health bar showing its unit's name (ApplyTexts leaves it
-- alone then): the live name, secret in instances, straight into SetText
function HB.Name(entry, unit, preview)
    local fs = entry.shell.texts.name
    if not (fs and fs:IsShown()) then return end
    if (R(entry.rec, "text", "nameSource") or "unit") ~= "unit" then return end
    if BarCustomName(entry.rec) then return end   -- the custom name owns the run
    if preview then
        -- the stand-in name is the addon's own word: the client's language
        local T = AT and AT.Tr
        local nm, n = HB.PREVIEW_NAMES[unit], unit:match("^party(%d)$")
        if n and T then nm = T("Party %s"):format(n) elseif nm and T then nm = T(nm) end
        fs:SetText(nm or unit)
    else
        fs:SetText(UnitName(unit))
    end
end

-- Heals, shields, heal absorbs: one calculator per bar. Incoming heals clamp at
-- the missing health (the clip frame ends at the bar's end), shields at what is
-- left after heals (so its clamped flag means "more shield than room"), heal
-- absorbs at the current health. Enum tables are guarded.
function HB.Calc(entry)
    if entry.hpCalc == nil then
        entry.hpCalc = false
        if CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction then
            local c = CreateUnitHealPredictionCalculator()
            if c then
                local E = Enum
                local m = E.UnitIncomingHealClampMode and E.UnitIncomingHealClampMode.MissingHealth
                if m ~= nil and c.SetIncomingHealClampMode then c:SetIncomingHealClampMode(m) end
                if c.SetIncomingHealOverflowPercent then c:SetIncomingHealOverflowPercent(1) end
                m = E.UnitDamageAbsorbClampMode and E.UnitDamageAbsorbClampMode.MissingHealth
                if m ~= nil and c.SetDamageAbsorbClampMode then c:SetDamageAbsorbClampMode(m) end
                m = E.UnitHealAbsorbClampMode and E.UnitHealAbsorbClampMode.CurrentHealth
                if m ~= nil and c.SetHealAbsorbClampMode then c:SetHealAbsorbClampMode(m) end
                entry.hpCalc = c
            end
        end
    end
    return entry.hpCalc or nil
end

-- A status bar texture swap makes a new texture object: cache the path and
-- re-apply exact-edge sampling on the new object.
function HB.SetTex(bar, path)
    if bar._adTex == path then return end
    bar._adTex = path
    bar:SetStatusBarTexture(path)
    local t = bar:GetStatusBarTexture()
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
end

-- the overlay frames, made the first time any overlay is on
function HB.Overlays(entry)
    local o = entry.hpOv
    if o then return o end
    local shell = entry.shell
    local clip = CreateFrame("Frame", nil, shell)
    clip:SetAllPoints(shell.fill)
    clip:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
    clip:SetClipsChildren(true)
    local function Bar(level)
        local b = CreateFrame("StatusBar", nil, clip)
        b:SetFrameLevel(clip:GetFrameLevel() + level)
        HB.SetTex(b, WHITE)
        b:SetMinMaxValues(0, 1)
        b:SetValue(0)
        return b
    end
    o = { clip = clip }
    o.all = Bar(1)          -- everyone's heals, in the other-heals colour
    o.mine = Bar(2)         -- yours, over the first stretch of the same edge
    o.absorb = Bar(3)       -- shields, after all heals
    o.healAbsorb = Bar(4)   -- heal absorbs, backward from the health edge
    o.stripes = o.absorb:CreateTexture(nil, "ARTWORK", nil, 2)
    -- the over-shield glow sits at the bar's end, outside the clip, under
    -- the texts on the overlay host
    o.glow = shell.overlay:CreateTexture(nil, "ARTWORK", nil, 2)
    o.glow:SetTexture(HB.SHIELD_GLOW)
    o.glow:SetBlendMode("ADD")
    o.glow:SetAlpha(0)
    o.glow:Hide()
    entry.hpOv = o
    return o
end

-- The over-shield (healpred.absorbOver): the whole shield from the bar's far
-- end, in a clip frame the size of the health fill, so only the part that does
-- not fit shows, over the end of the health. Made the first time it is on.
function HB.OverShield(entry)
    local o = entry.hpOv
    if o.over then return o.over end
    local shell = entry.shell
    local clip = CreateFrame("Frame", nil, shell)
    clip:SetAllPoints(shell.fillTex)
    clip:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
    clip:SetClipsChildren(true)
    local b = CreateFrame("StatusBar", nil, clip)
    b:SetFrameLevel(clip:GetFrameLevel() + 3)
    HB.SetTex(b, WHITE)
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    o.overClip, o.over = clip, b
    o.overStripes = b:CreateTexture(nil, "ARTWORK", nil, 2)
    return b
end

-- which point of an overlay meets which point of the thing it follows:
-- FWD = past the health edge (heals, shields), BACK = back into the health
-- (heal absorbs); per orientation and fill direction
HB.FWD = {
    H  = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } },
    HR = { { "TOPRIGHT", "TOPLEFT" }, { "BOTTOMRIGHT", "BOTTOMLEFT" } },
    V  = { { "BOTTOMLEFT", "TOPLEFT" }, { "BOTTOMRIGHT", "TOPRIGHT" } },
    VR = { { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } },
}
HB.BACK = {
    H  = { { "TOPRIGHT", "TOPRIGHT" }, { "BOTTOMRIGHT", "BOTTOMRIGHT" } },
    HR = { { "TOPLEFT", "TOPLEFT" }, { "BOTTOMLEFT", "BOTTOMLEFT" } },
    V  = { { "TOPLEFT", "TOPLEFT" }, { "TOPRIGHT", "TOPRIGHT" } },
    VR = { { "BOTTOMLEFT", "BOTTOMLEFT" }, { "BOTTOMRIGHT", "BOTTOMRIGHT" } },
}

function HB.Place(bar, anchor, pts, vertical, reverse, W, H)
    bar:ClearAllPoints()
    bar:SetPoint(pts[1][1], anchor, pts[1][2])
    bar:SetPoint(pts[2][1], anchor, pts[2][2])
    if vertical then bar:SetHeight(H) else bar:SetWidth(W) end
    bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    bar:SetReverseFill(reverse)
end

-- Geometry, on style and size changes only; skipped until the fill has a size
-- (the resize hook re-runs it).
function HB.Layout(entry)
    local o = entry.hpOv
    if not o then return end
    local shell, rec = entry.shell, entry.rec
    local fill = shell.fill
    if Bars.RectHidden(fill) then return end   -- pinned to a nameplate
    local W, H = fill:GetWidth() or 0, fill:GetHeight() or 0
    if W <= 1 or H <= 1 then return end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local key = (vertical and "V" or "H") .. (rev and "R" or "")
    local fwd, back = HB.FWD[key], HB.BACK[key]
    local edge = shell.fillTex
    HB.Place(o.all, edge, fwd, vertical, rev, W, H)
    HB.Place(o.mine, edge, fwd, vertical, rev, W, H)
    -- shields start where all heals end (or at the health edge without them)
    local after = o.healOn and o.all:GetStatusBarTexture() or edge
    HB.Place(o.absorb, after, fwd, vertical, rev, W, H)
    HB.Place(o.healAbsorb, edge, back, vertical, not rev, W, H)
    o.stripes:ClearAllPoints()
    o.stripes:SetAllPoints(o.absorb:GetStatusBarTexture())
    if o.over then
        -- a texture swap makes a new fill texture: the clip follows it
        o.overClip:ClearAllPoints()
        o.overClip:SetAllPoints(edge)
        HB.Place(o.over, fill, back, vertical, not rev, W, H)
        o.overStripes:ClearAllPoints()
        o.overStripes:SetAllPoints(o.over:GetStatusBarTexture())
    end
    -- the glow straddles the bar's far end (Blizzard's 16px, 7 inside)
    local g = o.glow
    g:ClearAllPoints()
    -- Texcoords first: setting them can reset a rotation.
    if vertical then
        g:SetTexCoord(0, 1, 0, 1)
        if g.SetRotation then g:SetRotation(math.pi / 2) end
        if rev then
            g:SetPoint("TOPLEFT", fill, "BOTTOMLEFT", 0, 7)
            g:SetPoint("TOPRIGHT", fill, "BOTTOMRIGHT", 0, 7)
        else
            g:SetPoint("BOTTOMLEFT", fill, "TOPLEFT", 0, -7)
            g:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT", 0, -7)
        end
        g:SetHeight(16)
    else
        if rev then g:SetTexCoord(1, 0, 0, 1) else g:SetTexCoord(0, 1, 0, 1) end
        if g.SetRotation then g:SetRotation(0) end
        if rev then
            g:SetPoint("TOPRIGHT", fill, "TOPLEFT", 7, 0)
            g:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", 7, 0)
        else
            g:SetPoint("TOPLEFT", fill, "TOPRIGHT", -7, 0)
            g:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", -7, 0)
        end
        g:SetWidth(16)
    end
end

-- colours, textures and which overlays show (style passes only)
function HB.StyleOverlays(entry)
    local rec = entry.rec
    local healOn = R(rec, "healpred", "healShow") == true
    local absOn = R(rec, "healpred", "absorbShow") == true
    local haOn = R(rec, "healpred", "healAbsorbShow") == true
    if not (healOn or absOn or haOn) then
        if entry.hpOv then
            entry.hpOv.clip:Hide()
            entry.hpOv.glow:Hide()
            if entry.hpOv.overClip then entry.hpOv.overClip:Hide() end
        end
        return
    end
    local o = HB.Overlays(entry)
    o.healOn, o.absOn, o.haOn = healOn, absOn, haOn
    local texPath = ResolveBarTexture(R(rec, "fill", "texture"))
    local rotate = R(rec, "fill", "rotateTexture") == true
    HB.SetTex(o.all, texPath)
    HB.SetTex(o.mine, texPath)
    HB.SetTex(o.healAbsorb, texPath)
    local ha = R(rec, "healpred", "healAlpha") or 0.6
    local mc = R(rec, "healpred", "healMyColor") or { 0.35, 1, 0.55, 1 }
    local oc = R(rec, "healpred", "healOtherColor") or { 0.1, 0.75, 0.4, 1 }
    o.mine:SetStatusBarColor(mc[1], mc[2], mc[3], ha)
    o.all:SetStatusBarColor(oc[1], oc[2], oc[3], ha)
    o.all:SetShown(healOn)
    o.mine:SetShown(healOn)
    local stripes = (R(rec, "healpred", "absorbStyle") or "stripes") == "stripes"
    HB.SetTex(o.absorb, stripes and HB.SHIELD_FILL or texPath)
    local ac = R(rec, "healpred", "absorbColor") or { 0.8, 0.93, 1, 1 }
    local aa = R(rec, "healpred", "absorbAlpha") or 0.55
    o.absorb:SetStatusBarColor(ac[1], ac[2], ac[3], aa)
    o.absorb:SetShown(absOn)
    -- the stripes tile at their own size (never stretched, no maths on the
    -- secret width): a plain texture over the shield's fill texture
    o.stripes:SetTexture(HB.SHIELD_STRIPES, "REPEAT", "REPEAT")
    if o.stripes.SetHorizTile then o.stripes:SetHorizTile(true) end
    if o.stripes.SetVertTile then o.stripes:SetVertTile(true) end
    o.stripes:SetVertexColor(ac[1], ac[2], ac[3], math.min(1, aa + 0.25))
    o.stripes:SetShown(absOn and stripes)
    o.glowOn = absOn and R(rec, "healpred", "absorbOverflow") == true
    o.glow:SetVertexColor(ac[1], ac[2], ac[3], 1)
    o.glow:SetShown(o.glowOn)
    local hc = R(rec, "healpred", "healAbsorbColor") or { 0.55, 0.05, 0.2, 1 }
    o.healAbsorb:SetStatusBarColor(hc[1], hc[2], hc[3], R(rec, "healpred", "healAbsorbAlpha") or 0.7)
    o.healAbsorb:SetShown(haOn)
    for _, b in ipairs({ o.all, o.mine, o.absorb, o.healAbsorb }) do b:SetRotatesTexture(rotate) end
    o.overOn = absOn and R(rec, "healpred", "absorbOver") == true
    if o.overOn then HB.OverShield(entry) end
    if o.over then
        HB.SetTex(o.over, stripes and HB.SHIELD_FILL or texPath)
        o.over:SetStatusBarColor(ac[1], ac[2], ac[3], aa)
        o.over:SetRotatesTexture(rotate)
        o.overStripes:SetTexture(HB.SHIELD_STRIPES, "REPEAT", "REPEAT")
        if o.overStripes.SetHorizTile then o.overStripes:SetHorizTile(true) end
        if o.overStripes.SetVertTile then o.overStripes:SetVertTile(true) end
        o.overStripes:SetVertexColor(ac[1], ac[2], ac[3], math.min(1, aa + 0.25))
        o.overStripes:SetShown(stripes)
        o.overClip:SetShown(o.overOn)
    end
    o.clip:Show()
    HB.Layout(entry)
end

-- Opacity 1 past full health, 0 up to it.
function HB.PastFull()
    if not HB.pastFull then
        HB.pastFull = NS.Caps.AlphaCurve()
        HB.pastFull:AddPoint(1, 0)
        HB.pastFull:AddPoint(1 + HB.EPS, 1)
        HB.pastFull:AddPoint(1e6, 1)
    end
    return HB.pastFull
end

-- the amounts, straight into the overlays (every one of them secret)
function HB.Predict(entry, unit, preview)
    local o = entry.hpOv
    if not (o and o.clip:IsShown()) then return end
    local bars = { o.all, o.mine, o.absorb, o.healAbsorb }
    if preview then
        for _, b in ipairs(bars) do b:SetMinMaxValues(0, 1) end
        o.all:SetValue(0.2)
        o.mine:SetValue(0.12)
        o.absorb:SetValue(o.healOn and 0.15 or 0.35)
        o.healAbsorb:SetValue(0.08)
        if o.glowOn then o.glow:SetAlpha(1) end
        if o.overOn then
            o.over:SetMinMaxValues(0, 1)
            o.over:SetValue(0.45)
        end
        return
    end
    local maxv = UnitHealthMax(unit)
    local all, mine, absorb, clamped, healAbsorb
    local calc = HB.Calc(entry)
    if calc then
        UnitGetDetailedHealPrediction(unit, "player", calc)
        all, mine = calc:GetIncomingHeals()
        absorb, clamped = calc:GetDamageAbsorbs()
        healAbsorb = calc:GetHealAbsorbs()
    end
    -- no calculator on this client, or its trimmed amounts are kept from bars:
    -- the raw amounts, clipped at the end
    local C = NS.Caps
    if not calc or (C and not (C.OK(all, "Scalar") and C.OK(mine, "Scalar") and C.OK(absorb, "Scalar")
        and C.OK(healAbsorb, "Scalar"))) then
        all = UnitGetIncomingHeals and UnitGetIncomingHeals(unit)
        mine = UnitGetIncomingHeals and UnitGetIncomingHeals(unit, "player")
        absorb = UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(unit)
        healAbsorb = UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs(unit)
    end
    -- nil checks only (a secret number is never compared)
    if all == nil then all = 0 end
    if mine == nil then mine = 0 end
    if absorb == nil then absorb = 0 end
    if healAbsorb == nil then healAbsorb = 0 end
    local pm = HB.Plain(maxv)
    if pm ~= nil and pm <= 0 then maxv = 1 end
    for _, b in ipairs(bars) do b:SetMinMaxValues(0, maxv) end
    if o.healOn then
        o.all:SetValue(all)
        o.mine:SetValue(mine)
    end
    if o.absOn then o.absorb:SetValue(absorb) end
    if o.haOn then o.healAbsorb:SetValue(healAbsorb) end
    if o.overOn then
        -- the uncapped total: the clip leaves only what does not fit
        local total
        if calc and calc.GetTotalDamageAbsorbs then
            total = calc:GetTotalDamageAbsorbs()
        elseif UnitGetTotalAbsorbs then
            total = UnitGetTotalAbsorbs(unit)
        end
        if total == nil then total = 0 end
        o.over:SetMinMaxValues(0, maxv)
        o.over:SetValue(total)
    end
    if o.glowOn then
        if clamped ~= nil and o.glow.SetAlphaFromBoolean and (not C or C.OK(clamped, "Toggle")) then
            o.glow:SetAlphaFromBoolean(clamped, 1, 0)
        else
            -- health and shields together past full health say the same
            local a = C and C.rule and calc and C.At(HB.PastFull(), calc:GetEffectiveHealthPercent())
            o.glow:SetAlpha(a or 0)
        end
    end
end

-- The bar. The shell's alpha follows the unit's existence (the holder's is
-- ApplyVisibility's); always shown for the player and in edit sessions.
function HB.Gate(entry, unit)
    local shell = entry.shell
    if unit == "player" or IsEditMode() then
        shell:SetAlpha(1)
        return
    end
    local ex = UnitExists(unit)
    if issecretvalue and issecretvalue(ex) then
        if shell.SetAlphaFromBoolean then shell:SetAlphaFromBoolean(ex, 1, 0) else shell:SetAlpha(1) end
    else
        shell:SetAlpha(ex and 1 or 0)
    end
end

-- the value pass: every UNIT_HEALTH / UNIT_MAXHEALTH. snap = a new unit
-- (never animate one unit's health into another's)
function HB.Values(entry, snap)
    local shell, rec = entry.shell, entry.rec
    local unit, preview = entry.hpUnit or HB.Unit(entry), entry.hpPreview
    local fill = shell.fill
    if preview then
        fill:SetMinMaxValues(0, 1)
        fill:SetValue(HB.PREVIEW)
    else
        local maxv = UnitHealthMax(unit)
        local pm = HB.Plain(maxv)
        if pm ~= nil then
            if pm <= 0 then
                maxv = 1
            elseif entry.hpMax ~= pm then
                -- the last plain maximum: value / max text and ticks typed
                -- in health points need it; a secret one is fed, never kept
                entry.hpMax = pm
                LayoutTicks(entry)
            end
        end
        fill:SetMinMaxValues(0, maxv)
        local cur = UnitHealth(unit)
        local interp = (R(rec, "fill", "smoothing") ~= false) and INTERP_SMOOTH or nil
        if interp and not snap then
            fill:SetValue(cur, interp)
        else
            fill:SetValue(cur)
            if fill.SetToTargetValue then fill:SetToTargetValue() end
        end
    end
    if (R(rec, "fill", "colorMode") or "fill") == "gradient" then
        HB.PaintBase(entry, unit, preview)
    end
    HB.PaintBands(entry, unit, preview)
    HB.Text(entry, unit, preview)
    HB.Predict(entry, unit, preview)
end

function HB.Refresh(entry, snap)
    local unit = HB.Unit(entry)
    if entry.hpUnit ~= unit then
        entry.hpUnit = unit
        entry.hpMax = nil
        snap = true
    end
    entry.hpPreview = IsEditMode() and HB.Missing(unit) or false
    HB.Gate(entry, unit)
    HB.PaintBase(entry, unit, entry.hpPreview)
    HB.Name(entry, unit, entry.hpPreview)
    HB.Values(entry, snap)
end

-- a different unit behind the same token (new target, new pet, roster)
function HB.Swap(entry)
    entry.hpMax = nil
    HB.Refresh(entry, true)
end

-- style + setup, after ApplyStyle on every rebuild
function HB.Ensure(entry)
    HB.BuildBands(entry)
    HB.StyleOverlays(entry)
    entry.stateHidden = false
    ApplyVisibility(entry)
    HB.Refresh(entry, true)
    HB.Arm()
end

function HB.ForUnit(unit, fn)
    if unit == nil or (issecretvalue and issecretvalue(unit)) then return end
    for _, e in pairs(live) do
        if e.kind == "health" and e.hpUnit == unit then fn(e) end
    end
end

HB.VALUE_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
HB.PREDICT_EVENTS = { "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
HB.LOOK_EVENTS = { "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION" }
HB.SWAP_EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_PET",
    "GROUP_ROSTER_UPDATE" }

-- Armed while any health bar exists, released with the last one. Unit events
-- come only for the units a health bar can follow (Schema.HEALTH_UNITS): a
-- nameplate's or a raid member's health never reaches Lua. Forever throws on
-- an unknown event name, so every one goes through the probe.
function HB.Arm()
    if HB.armed then return end
    HB.armed = true
    local units = NS.Schema.HEALTH_UNITS
    for _, ev in ipairs(HB.VALUE_EVENTS) do
        SafeOn(ev, HB.KEY, function(_, unit) HB.ForUnit(unit, HB.Values) end, units)
    end
    for _, ev in ipairs(HB.PREDICT_EVENTS) do
        SafeOn(ev, HB.KEY, function(_, unit)
            HB.ForUnit(unit, function(e) HB.Predict(e, e.hpUnit, e.hpPreview) end)
        end, units)
    end
    for _, ev in ipairs(HB.LOOK_EVENTS) do
        SafeOn(ev, HB.KEY, function(_, unit)
            HB.ForUnit(unit, function(e) HB.PaintBase(e, e.hpUnit, e.hpPreview) end)
        end, units)
    end
    SafeOn("UNIT_NAME_UPDATE", HB.KEY, function(_, unit)
        HB.ForUnit(unit, function(e) HB.Name(e, e.hpUnit, e.hpPreview) end)
    end, units)
    SafeOn("PLAYER_TARGET_CHANGED", HB.KEY, function() HB.ForUnit("target", HB.Swap) end)
    SafeOn("PLAYER_FOCUS_CHANGED", HB.KEY, function() HB.ForUnit("focus", HB.Swap) end)
    SafeOn("UNIT_PET", HB.KEY, function(_, unit)
        if unit == "player" then HB.ForUnit("pet", HB.Swap) end
    end, PLAYER)
    SafeOn("GROUP_ROSTER_UPDATE", HB.KEY, function()
        for i = 1, 4 do HB.ForUnit("party" .. i, HB.Swap) end
    end)
end

function HB.Disarm()
    if not HB.armed then return end
    for _, e in pairs(live) do
        if e.kind == "health" then return end
    end
    HB.armed = false
    for _, list in ipairs({ HB.VALUE_EVENTS, HB.PREDICT_EVENTS, HB.LOOK_EVENTS, HB.SWAP_EVENTS }) do
        for _, ev in ipairs(list) do Events.Off(ev, HB.KEY) end
    end
    Events.Off("UNIT_NAME_UPDATE", HB.KEY)
end

-- Swing runtime: C_SwingTimer (Forever), capability-probed; see
-- Blizzard_SwingTimer.lua. PLAYER_SWING's duration is plain, so the fill is
-- the shared GetTime loop. Its range check never answers on Forever, so the
-- out-of-range dim reads spell range instead (Bars\AD_SwingRange.lua). Without
-- the API the bar keeps its settings and stays hidden outside edit sessions.

local swingArmed = false

-- does the configured hand exist right now? (Blizzard's gate: main hand
-- always, off hand via UnitAttackSpeed's second return, ranged via speed)
local function SwingHandExists(swingType)
    if swingType == 1 then
        local _, off = UnitAttackSpeed("player")
        return off ~= nil
    elseif swingType == 2 then
        local speed = UnitRangedDamage and UnitRangedDamage("player")
        if speed == nil then return false end
        -- Secret in combat on Forever and cannot be compared; it is still a
        -- value, so the hand counts as present rather than hiding the bar.
        if issecretvalue and issecretvalue(speed) then return true end
        return speed > 0
    end
    return true
end

local function SwingIdle(entry)
    entry.running = false
    entry.shell.fill:SetScript("OnUpdate", nil)
    local drain = (R(entry.rec, "fill", "fillMode") or "drain") == "drain"
    -- Between swings a drain bar is empty and a fill bar is full, unless
    -- idleEmpty asks for an empty bar either way.
    local empty = drain or R(entry.rec, "fill", "idleEmpty") == true
    entry.shell.fill:SetMinMaxValues(0, 1)
    entry.shell.fill:SetValue(empty and 0 or 1)
    entry.shell.fill:SetStatusBarColor(BarColorOf(entry.rec))
    if Bars.Spark then Bars.Spark.Sync(entry) end
    SetRunText(entry.shell, "dur", "")
    local st = (entry.rec.driver and entry.rec.driver.swingType) or 0
    if not HAS_SWING or not SwingHandExists(st) then
        entry.stateHidden = true          -- no API here, or no weapon in that hand
    else
        entry.stateHidden = R(entry.rec, "behavior", "hideWhenInactive") and true or false
    end
    ApplyVisibility(entry)
end

local function EnsureSwingEvents()
    if swingArmed or not HAS_SWING then return end
    swingArmed = true
    Events.On("PLAYER_SWING", "adbarsswing", function(_, swingDuration, swingType)
        ForEach("swing", function(e)
            local st = (e.rec.driver and e.rec.driver.swingType) or 0
            if st == swingType then
                RunTimedFill(e, swingDuration, SwingIdle)
                -- the tick unit follows the swing's length (haste moves it):
                -- re-lay only when it really changed
                if not (issecretvalue and issecretvalue(swingDuration))
                    and type(swingDuration) == "number"
                    and math.abs((e.swingLen or 0) - swingDuration) > 0.01 then
                    e.swingLen = swingDuration
                    LayoutTicks(e)
                end
            end
        end)
    end)
    -- hand-existence re-gates (weapon swapped, form changed attack speed)
    Events.On("WEAPON_SLOT_CHANGED", "adbarsswing", function()
        ForEach("swing", function(e)
            if not e.running then SwingIdle(e) end
        end)
    end)
    Events.On("UNIT_ATTACK_SPEED", "adbarsswing", function(_, unit)
        if unit and unit ~= "player" then return end
        ForEach("swing", function(e)
            if not e.running then SwingIdle(e) end
        end)
    end, PLAYER)
end

local function ReleaseSwingEvents()
    if not swingArmed then return end
    for _, e in pairs(live) do
        if e.rec.barKind == "swing" then return end
    end
    swingArmed = false
    for _, ev in ipairs({
        "PLAYER_SWING", "WEAPON_SLOT_CHANGED", "UNIT_ATTACK_SPEED",
    }) do
        Events.Off(ev, "adbarsswing")
    end
end

local function SwingRefresh(entry)
    if entry.running then
        ApplyVisibility(entry)
    else
        SwingIdle(entry)
    end
end

-- Aura runtime. One AuraContainer per aura bar with one AddAuraSlot at
-- creation; later changes go through the slot filters or a fresh container.
-- initializeFrame builds the driven widgets on the engine button, which fills
-- them from the secret aura time and count with no reads or ticks. Everything
-- handed over comes from plain rec/cfg values; nothing is read back. Presence
-- is the one thing the engine cannot hand us: a nil check on the aura fetch
-- drives hideWhenInactive, off UNIT_AURA. Harmful lanes on a friendly target
-- park, since identity filters are skipped there.

local auraTargetArmed = false

local function AuraEngineUp()
    return NS.DriverAura and NS.DriverAura.IsAvailable
        and NS.DriverAura.IsAvailable() == true
end

-- On Forever this probe can return a secret boolean, and a truth test on it
-- throws exactly when restrictions are on; a secret answer means they are.
local function AuraSecretNow()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local v = C_Secrets.ShouldAurasBeSecret()
    if issecretvalue and issecretvalue(v) then return true end
    return v == true
end

-- The bar's aura lane, read as the aura icons read theirs (ShapeOf): the unit,
-- harmful, who cast it. A bar without a unit keeps the older shape (a debuff
-- on the target, a buff on you), so its signature does not change.
local function AuraShape(d)
    if NS.DriverAura and NS.DriverAura.ShapeOf then return NS.DriverAura.ShapeOf(d) end
    local debuff = (d.auraType or "buff") == "debuff"
    return debuff and "target" or "player", debuff, d.ownOnly and "mine" or nil
end

-- the engine filter for a bar's lane: HARMFUL or HELPFUL, plus the caster
-- token - |PLAYER = yours / your pet's / your vehicle's, |!PLAYER = anyone
-- else's (AuraUtil's negation)
local function AuraFilter(d)
    local _, harmful, caster = AuraShape(d)
    local f = harmful and "HARMFUL" or "HELPFUL"
    if caster == "mine" then return f .. "|PLAYER" end
    if caster == "others" then return f .. "|!PLAYER" end
    return f
end

-- The lanes an aura bar runs on: its one unit, or one per unit and aura type
-- (Bars\AD_BarUnits.lua). A packing group's bar rides the group's own button, one
-- unit, and looks the same while the options are open.
function Bars.AuraLanes(entry)
    local BU, ABR = Bars.Units, NS.AuraBarRows
    local list = BU and not entry.chain and not (ABR and ABR.Packs(entry.rec)) and BU.Lanes(entry) or nil
    if list then return list end
    local unit, harmful = AuraShape(entry.rec.driver)
    return { { unit = unit, harmful = harmful } }
end
-- the engine filter of one lane
function Bars.LaneFilter(d, lane)
    local f = AuraFilter(d)
    return (lane.harmful and "HARMFUL" or "HELPFUL") .. f:gsub("^%u+", "")
end
-- every slot of a lane, its text slot too
function Bars.LaneSlots(l, fn)
    for _, k in ipairs(l.keys) do fn(l.container, k) end
    if l.tc then fn(l.tc, l.tkey) end
end
-- the lane of a composition on your own buffs, whose comings read plain
function Bars.OwnLane(sub)
    for _, l in ipairs(sub and sub.lanes or {}) do
        if l.unit == "player" and not l.harmful then return l end
    end
    return nil
end
function Bars.HasUnit(sub, unit)
    for _, l in ipairs(sub and sub.lanes or {}) do
        if l.unit == unit then return true end
    end
    return false
end
-- a lane follows a token that can name someone else
function Bars.OffPlayer(sub)
    for _, l in ipairs(sub and sub.lanes or {}) do
        if l.unit ~= "player" then return true end
    end
    return false
end

-- Presence without secrets: a table-or-nil fetch is nil-testable, and the
-- by-name fetch takes the engine's filter string, so own-only presence matches
-- own-only display. Returns true, false or nil (unknown): both fetches return
-- nothing while the aura is secret (all of combat on Forever, restricted
-- instances on retail, where a plain nil comes back buff or not). Guards: the
-- ShouldAurasBeSecret window, then the zero-value return shape (select("#")).
local function AuraFetchCount(...) return select("#", ...), (...) end
function Bars.PresentOn(entry, lane)
    local d = entry.rec.driver or {}
    -- the bar's aura or, while it follows your rank, your rank of it
    local ids = Store.TrackedAuraIDs(d)
    local sid = ids[1]
    if not sid then return false end
    if AuraSecretNow() then return nil end
    local unit, harmful, caster = lane.unit, lane.harmful, select(3, AuraShape(d))
    local n, data
    -- By name with the lane's own filter string, so a caster choice narrows
    -- presence as it narrows the display; by ID covers any-caster buffs on you.
    if unit ~= "player" or harmful or caster ~= nil then
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
            and C_Spell.GetSpellName) then return false end
        local nm = C_Spell.GetSpellName(sid)
        if issecretvalue and issecretvalue(nm) then return nil end
        if not nm then return false end
        n, data = AuraFetchCount(C_UnitAuras.GetAuraDataBySpellName(
            unit, nm, Bars.LaneFilter(d, lane)))
    else
        if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
        for _, id in ipairs(ids) do
            n, data = AuraFetchCount(C_UnitAuras.GetPlayerAuraBySpellID(id))
            if n == 0 or data ~= nil then break end
        end
    end
    if n == 0 then return nil end
    return data ~= nil
end
-- on any of its units: one plain yes answers, one unknown leaves it open
local function AuraPresent(entry)
    local some = false
    for _, lane in ipairs(entry.auraLanes or Bars.AuraLanes(entry)) do
        local p = Bars.PresentOn(entry, lane)
        if p == true then return true end
        if p == nil then some = nil end
    end
    return some
end

local function AuraPresentText(entry)
    local p = AuraPresent(entry)
    if p == nil then return "unknown" end
    return tostring(p)
end

-- Hostility gate: a harmful slot on an assistable target or focus must be
-- parked, or the identity filter (skipped there) matches the wrong auras.
-- Returns true, false or nil (unknown): on Forever UnitExists and UnitCanAssist
-- can be secret in combat, and comparing one throws. Unknown never flips a
-- park; the target watch settles it when combat ends.
local function TargetHostileNow(unit)
    unit = unit or "target"
    if not UnitExists then return false end
    local exists = UnitExists(unit)
    if issecretvalue and issecretvalue(exists) then return nil end
    if exists ~= true then return false end
    if not UnitCanAssist then return true end
    -- immune and uninteractable friendlies count as friendly, as the
    -- engine's own filter reads them
    local assist = UnitCanAssist("player", unit, true, true)
    if issecretvalue and issecretvalue(assist) then return nil end
    return assist ~= true
end

-- The bar's aura, and your rank of it while it follows your rank (Forever):
-- the aura icons' own id map, and that map as a comparable string.
function Bars.AuraIDs(d)
    return Store.AuraIncludeMap(d)
end
function Bars.AuraIDSig(d)
    local DA = NS.DriverAura
    if DA and DA.FilterSig then return DA.FilterSig(Bars.AuraIDs(d)) end
    return tostring(d.spellID)
end

local function AuraSlotFilters(entry, parked)
    local d = entry.rec.driver or {}
    return { includeSpellIDs = parked and { [0] = true } or Bars.AuraIDs(d) }
end

-- lane nil = every lane of the composition
local function AuraSetParked(entry, parked, lane)
    local sub = entry.auraSub
    if not sub then return end
    -- candidate filters are data-only (combat-legal by the engine contract);
    -- every slot of a lane parks together
    local f
    for _, l in ipairs(sub.lanes) do
        if (lane == nil or lane == l) and l.parked ~= parked then
            f = f or AuraSlotFilters(entry, parked)
            Bars.CoverQuiet()
            Bars.LaneSlots(l, function(c, k) c:SetAuraSlotCandidateFilters(k, f) end)
            l.parked = parked
        end
    end
end

-- The hide-when-inactive verdict off the non-secret presence. The engine
-- bindings own the fill value and the dur / stk texts and empty themselves when
-- the aura ends (the engine hides its button too). The shell's own fill stays
-- at 0 on an aura bar; it is only a rect.
local function AuraPresenceSync(entry)
    -- the button owns the chrome: the engine hides the whole bar with the
    -- aura, the holder never does
    if entry.chromeOwned then
        entry.stateHidden = false
        ApplyVisibility(entry)
        return
    end
    local present = AuraPresent(entry)
    if present == nil then
        -- Unknown (auras secret): never hide on a refused lookup. The engine
        -- keeps painting the truth and hides it when the aura ends; "hide when
        -- inactive" resumes on the first plain verdict (combat end re-syncs).
        entry.stateHidden = false
    else
        entry.stateHidden = (not present)
            and R(entry.rec, "behavior", "hideWhenInactive") == true or false
    end
    ApplyVisibility(entry)
end

local function ArmAuraTargetWatch()
    if auraTargetArmed then return end
    auraTargetArmed = true
    -- Every lane off the player on `unit` (nil = all): re-decide its park and
    -- nudge its slots, since a container refreshes only on UNIT_AURA of its
    -- unit and goes stale when the token points at someone else. Runs on each
    -- swap and again at combat end, because a change in combat cannot decide
    -- (the answer is secret) and the combat-end rebuild skips a composition it
    -- already has. Returns false while a park is still unknown.
    local function SyncParks(unit)
        local settled = true
        ForEach("aura", function(e)
            local sub = e.auraSub
            local hit = false
            for _, l in ipairs(sub and sub.lanes or {}) do
                if l.unit ~= "player" and (unit == nil or l.unit == unit) then
                    hit = true
                    if l.hostilePark then
                        local hostile = TargetHostileNow(l.unit)
                        if hostile == nil then settled = false else AuraSetParked(e, not hostile, l) end
                    end
                    if type(l.container.UpdateAllAuras) == "function" then
                        Bars.CoverQuiet()
                        l.container:UpdateAllAuras()
                        if l.tc then l.tc:UpdateAllAuras() end
                    end
                end
            end
            if hit then
                AuraPresenceSync(e)
                Bars.AuraBlindSync(e)
            end
        end)
        return settled
    end
    -- the client throws on an event name it does not have (focus is not
    -- promised everywhere): probe each one first
    local function valid(ev)
        return (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(ev)
    end
    Events.On("PLAYER_TARGET_CHANGED", "adbarsaura", function() SyncParks("target") end)
    if valid("PLAYER_FOCUS_CHANGED") then
        Events.On("PLAYER_FOCUS_CHANGED", "adbarsaura", function() SyncParks("focus") end)
    end
    if valid("UNIT_PET") then
        Events.On("UNIT_PET", "adbarsaura", function(_, u)
            if u == nil or u == "player" then SyncParks("pet") end
        end, PLAYER)
    end
    if valid("GROUP_ROSTER_UPDATE") then
        Events.On("GROUP_ROSTER_UPDATE", "adbarsaura", function()
            for i = 1, 4 do SyncParks("party" .. i) end
        end)
    end
    if NS.AuraEngine1210 then
        -- 12.1.0 containers never re-read a side change (a duel, mind control) themselves
        local function turned(_, u)
            if u == "target" or u == "focus" then SyncParks(u) end
        end
        -- every unit's flags change all fight long; only these two park a lane
        local sides = { "target", "focus" }
        if valid("UNIT_FACTION") then Events.On("UNIT_FACTION", "adbarsaura", turned, sides) end
        if valid("UNIT_FLAGS") then Events.On("UNIT_FLAGS", "adbarsaura", turned, sides) end
    end
    -- secrecy can lift a beat after the event: an unknown answer gets two
    -- more looks, then waits for the next swap
    Events.On("PLAYER_REGEN_ENABLED", "adbarsaura", function()
        if SyncParks() then return end
        C_Timer.After(0.3, function()
            if not SyncParks() then C_Timer.After(1, SyncParks) end
        end)
    end)
end

local function ReleaseAuraTargetWatch()
    if not auraTargetArmed then return end
    for _, e in pairs(live) do
        if Bars.OffPlayer(e.auraSub) then return end
    end
    auraTargetArmed = false
    Events.Off("PLAYER_TARGET_CHANGED", "adbarsaura")
    Events.Off("PLAYER_FOCUS_CHANGED", "adbarsaura")
    Events.Off("UNIT_PET", "adbarsaura")
    Events.Off("GROUP_ROSTER_UPDATE", "adbarsaura")
    Events.Off("UNIT_FACTION", "adbarsaura")
    Events.Off("UNIT_FLAGS", "adbarsaura")
    Events.Off("PLAYER_REGEN_ENABLED", "adbarsaura")
end

-- The engine fill's own alpha, the container's: 0 on a 12.1.0 lane the engine
-- cannot filter (AuraBlindSync); PRIME_ALPHA while it is primed (Bars.PrimeAura).
function Bars.AuraFillAlpha(e)
    local sub, DA = e.auraSub, NS.DriverAura
    if not sub then return end
    local own = Bars.OwnLane(sub)
    for _, l in ipairs(sub.lanes) do
        local blind = NS.AuraEngine1210 and DA and DA.LaneBlind and DA.LaneBlind(l.unit, l.harmful, e.rec)
        local a = 1
        if blind then
            a = 0
        elseif l == own and sub.returnVeil then
            -- a lane over others stays drawn, faintly: its covering piece holds
            a = #sub.lanes > 1 and Bars.PRIME_ALPHA or 0
        elseif l == sub.priming then
            a = Bars.PRIME_ALPHA
        end
        l.container:SetAlpha(a)
        if l.tc then l.tc:SetAlpha(a) end
    end
end

-- The game draws a re-shown fill once at its last length before the new one
-- (a full bar for a frame when 1 stack comes back after a spend to 0). A buff
-- on you that the game leaves readable says when it comes back, so the fill
-- sits out those frames; a rebuild never trips it, since the buff never left.
Bars.RETURN_VEIL_HOPS = 3
function Bars.PlainAdded(a)
    if a == nil or (issecretvalue and (issecretvalue(a) or issecretvalue(a.spellId)
        or issecretvalue(a.auraInstanceID))) then return nil end
    return a.spellId, a.auraInstanceID
end
-- your buff's plain instance now: id, false (gone) or nil (cannot tell)
function Bars.PlainInstance(e)
    if not Bars.OwnLane(e.auraSub) or e.chain then return nil end
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    for id in pairs(Bars.AuraIDs(e.rec.driver or {})) do
        if id ~= 0 then
            local n, data = AuraFetchCount(C_UnitAuras.GetPlayerAuraBySpellID(id))
            if n == 0 then return nil end
            if data ~= nil then
                local sid, inst = Bars.PlainAdded(data)
                return sid and inst or nil
            end
        end
    end
    return false
end
function Bars.ReturnVeil(e)
    local sub = e.auraSub
    if not sub then return end
    local tok = (sub.returnVeil or 0) + 1
    sub.returnVeil = tok
    Bars.Trace(e, "veil=on")
    Bars.AuraFillAlpha(e)
    local hops = Bars.RETURN_VEIL_HOPS
    local function Hop()
        if sub.returnVeil ~= tok then return end
        hops = hops - 1
        if hops > 0 then C_Timer.After(0, Hop) return end
        sub.returnVeil = nil
        if e.auraSub == sub then
            Bars.Trace(e, "veil=off")
            Bars.AuraFillAlpha(e)
        end
    end
    C_Timer.After(0, Hop)
end
-- The re-show cover (built in Wire on the base slot's button): any aura bar's
-- fill, secret or not. COVER_TIME is how long the game shows it on each re-show;
-- COVER_QUIET how long it stays shrunk after a refresh event, past the
-- refresh's own cover.
Bars.COVER_TIME, Bars.COVER_QUIET = 0.05, 0.15
Bars.COVER_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }
Bars.COVER_UNIT_EVENTS = { "UNIT_FLAGS", "UNIT_FACTION" }
Bars.COVER_UNITS = { "player", "target", "focus" }
function Bars.CoverWanted(e)
    return not e.chain and not e.pipsOn and not e.ringCells and (not e.ring or e.mode == "stack" or e.auraSplit == true)
end
-- the cover's color: the bar's background, solid unless it is mostly see-through
function Bars.PaintCover(t, e)
    local c = e.bgRGBA
    local a = c and c[4] or 0
    t:SetTexture(e.bgPath or WHITE)
    t:SetVertexColor(c and c[1] or 0, c and c[2] or 0, c and c[3] or 0, a >= 0.5 and 1 or a)
end
function Bars.CoverPlace(e)
    local w, fill = e.coverHost, e.shell and e.shell.fill
    if not (w and fill) then return end
    w:ClearAllPoints()
    if Bars.coverQuiet then
        w:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
        w:SetSize(0.001, 0.001)
    else
        w:SetAllPoints(fill)
    end
end
function Bars.CoverAnchor(e)
    if not e.coverHost then e.coverHost = Bars.CreateFrame("Frame", nil, e.shell) end
    Bars.CoverPlace(e)
    return e.coverHost
end
-- a refresh is coming: every cover shrinks away until it has drawn
function Bars.CoverQuiet()
    local tok = (Bars.coverQuiet or 0) + 1
    local was = Bars.coverQuiet
    Bars.coverQuiet = tok
    if not was then ForEach("aura", Bars.CoverPlace) end
    C_Timer.After(Bars.COVER_QUIET, function()
        if Bars.coverQuiet ~= tok then return end
        Bars.coverQuiet = nil
        ForEach("aura", Bars.CoverPlace)
    end)
end
function Bars.EventValid(ev)
    return (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(ev)
end
function Bars.ArmCover()
    if Bars.coverArmed then return end
    Bars.coverArmed = true
    for _, ev in ipairs(Bars.COVER_EVENTS) do
        if Bars.EventValid(ev) then Events.On(ev, "adbarscover", Bars.CoverQuiet) end
    end
    for _, ev in ipairs(Bars.COVER_UNIT_EVENTS) do
        if Bars.EventValid(ev) then Events.On(ev, "adbarscover", Bars.CoverQuiet, Bars.COVER_UNITS) end
    end
end
function Bars.DisarmCover()
    if not Bars.coverArmed then return end
    Bars.coverArmed = nil
    for _, ev in ipairs(Bars.COVER_EVENTS) do Events.Off(ev, "adbarscover") end
    for _, ev in ipairs(Bars.COVER_UNIT_EVENTS) do Events.Off(ev, "adbarscover") end
end

-- Only an ADD of the bar's own buff, read plain, after it was gone: a lifted
-- restriction or a full refresh never veils a bar that is showing.
function Bars.WatchReturns(info)
    local full, added, removed = true, nil, nil
    if type(info) == "table" and not (issecretvalue and issecretvalue(info)) then
        local f = info.isFullUpdate
        full = (issecretvalue and issecretvalue(f)) or f == true
        added, removed = info.addedAuras, info.removedAuraInstanceIDs
        if issecretvalue and issecretvalue(added) then added = nil end
        if issecretvalue and issecretvalue(removed) then removed = nil end
    end
    if not (full or added or removed) then return end
    ForEach("aura", function(e)
        if not Bars.OwnLane(e.auraSub) or e.chain then return end
        if full then
            e.plainInst = Bars.PlainInstance(e)
            return
        end
        if removed and e.plainInst then
            for _, inst in ipairs(removed) do
                if not (issecretvalue and issecretvalue(inst)) and inst == e.plainInst then
                    e.plainInst = false
                end
            end
        end
        if added then
            local ids = Bars.AuraIDs(e.rec.driver or {})
            for _, a in ipairs(added) do
                local sid, inst = Bars.PlainAdded(a)
                if sid and ids[sid] then
                    if e.plainInst == false and not IsEditMode() then Bars.ReturnVeil(e) end
                    e.plainInst = inst
                end
            end
        end
    end)
end

-- 12.1.0: a target or focus lane the engine cannot filter by spell shows the
-- first aura it finds, so the bar's engine fill hides there instead.
function Bars.AuraBlindSync(e)
    local sub, DA = e.auraSub, NS.DriverAura
    if not (sub and NS.AuraEngine1210 and DA and DA.LaneBlind) then return end
    Bars.AuraFillAlpha(e)
end

-- Priming. A fresh bar shows a full fill for a moment the first time its aura
-- appears (the first stack after a reload), drawn inside the game's buttons
-- where no code of ours runs. So a new composition is drawn once unseen: with
-- its aura gone (or unknown), its slots take any buff on you for PRIME_SHOW
-- with the fill at PRIME_ALPHA, then their own filter string and filters come
-- back, and the fill shows PRIME_SETTLE later. Not 0: the game skips drawing
-- what is fully clear, so the bar texture would load at the first real stack
-- and the plain colour layers would show a lighter fill before it. A live
-- aura is never hidden: a composition whose aura is up has drawn already. You
-- only, outside edit sessions. Only the container's own calls (filters, its
-- alpha).
Bars.PRIME_DELAY, Bars.PRIME_SHOW, Bars.PRIME_SETTLE, Bars.PRIME_ALPHA = 2, 0.3, 0.1, 0.01
function Bars.PrimeAura(e)
    local sub = e and e.auraSub
    if not (sub and sub.needsPrime) or sub.priming or IsEditMode() then return end
    local l
    for _, x in ipairs(sub.lanes) do
        if x.unit == "player" then l = x break end
    end
    if not l then
        sub.needsPrime = nil
        return
    end
    -- over other units' lanes it would cover them: only while all are known gone
    local up = AuraPresent(e)
    if up == true or (up == nil and #sub.lanes > 1) then
        sub.needsPrime = nil
        Bars.Trace(e, "prime=skip-aura-up")
        return
    end
    sub.needsPrime, sub.priming = nil, l
    Bars.AuraFillAlpha(e)
    Bars.LaneSlots(l, function(c, k)
        if c.SetAuraSlotFilterString then c:SetAuraSlotFilterString(k, "HELPFUL") end
        c:SetAuraSlotCandidateFilters(k, {})
    end)
    Bars.Trace(e, "prime=any-buff")
    Bars.PrimeTexture(e, true)
    C_Timer.After(Bars.PRIME_SHOW, function()
        if e.auraSub ~= sub then return end
        local fs, cf = Bars.LaneFilter(e.rec.driver or {}, l), AuraSlotFilters(e, l.parked)
        Bars.LaneSlots(l, function(c, k)
            if c.SetAuraSlotFilterString then c:SetAuraSlotFilterString(k, fs) end
            c:SetAuraSlotCandidateFilters(k, cf)
        end)
        Bars.Trace(e, "prime=own-filters")
        C_Timer.After(Bars.PRIME_SETTLE, function()
            sub.priming = nil
            if e.auraSub == sub then Bars.AuraFillAlpha(e) end
            Bars.PrimeTexture(e, false)
            Bars.Trace(e, "prime=done")
        end)
    end)
end

-- The bar texture drawn once on a region of our shell as well, at PRIME_ALPHA:
-- the slots' fills can sit at 0 through the prime (a buff with no stacks), and
-- a texture never drawn loads at its first real show.
function Bars.PrimeTexture(e, on)
    local sh = e and e.shell
    if not sh then return end
    local t = e.primeTex
    if not on then
        if t then t:Hide() end
        return
    end
    if not t then
        t = sh:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetAllPoints(sh)
        e.primeTex = t
    end
    t:SetTexture(Bars.RingOn(e.rec) and Bars.RingArt(e.rec) or ResolveBarTexture(R(e.rec, "fill", "texture")))
    t:SetAlpha(Bars.PRIME_ALPHA)
    t:Show()
end

function Bars.PrimeSoon(e)
    C_Timer.After(Bars.PRIME_DELAY, function() Bars.PrimeAura(e) end)
end

-- /adbars diag: what an aura bar did since it was made, newest last, with the
-- game's clock, to follow a moment such as the first stack after a reload.
-- A few table writes on rare edges; printed only by the command.
Bars.TRACE_MAX = 40
function Bars.Trace(e, what)
    if not e then return end
    local t = e.auraTrace
    if not t then
        t = {}
        e.auraTrace = t
    end
    if #t >= Bars.TRACE_MAX then table.remove(t, 1) end
    t[#t + 1] = ("%.3f %s"):format(GetTime(), what)
end

-- The composition: driven widgets live on the engine's buttons.
-- SetDurationBar, SetApplicationBar, SetDurationText and SetApplicationCount
-- accept only the aura button or a descendant (checked in
-- AuraContainerUtil.ValidateInboundScriptObjectInternal); an addon frame
-- throws inside initializeFrame and nothing is driven. So each slot's
-- StatusBar, mask and sheen, and the base slot's text host, are created on
-- the button in the init window. After that no button is moved: it follows
-- our window frame, its bar our fill or overhang frame, so a resize only
-- re-lays our frames. Styling is re-pushed while the hierarchy is accessible
-- (it is forbidden while auras are secret). Structure and binding recipes
-- are baked into the composition signature: a change parks the old container
-- for a fresh one (containers are never destroyed).

local AURA_STEP_DELTA = 0.0005      -- the step wipe, as a fraction of the aura's life
local AURA_STEP_MAXLEN = 120000     -- the overhang cap in pixels
local AURA_MASK_PAD = 400           -- a mask's reach past an edge that cuts nothing

-- The client's own stack maximum (GetSpellMaxCumulativeAuraApplications). It
-- is secret while auras are restricted, so the last plain answer per spell
-- serves. A 0 or 1 means the client does not know it as a stacking aura:
-- unknown for a stack bar. Never returns a secret.
local maxStackCache = {}
local function ClientMaxStacks(spellID)
    if not spellID or not (C_Spell and C_Spell.GetSpellMaxCumulativeAuraApplications) then
        return nil
    end
    local n = C_Spell.GetSpellMaxCumulativeAuraApplications(spellID)
    if n ~= nil and not (issecretvalue and issecretvalue(n))
        and type(n) == "number" and n >= 2 then
        n = math.floor(n)
        maxStackCache[spellID] = n
        return n
    end
    return maxStackCache[spellID]
end
Bars.ClientMaxStacks = ClientMaxStacks

-- a typed maximum wins; else the client's; else 5 (an unknown aura while
-- restricted - the first plain answer re-plans the composition)
AuraMaxStacks = function(rec)   -- forward-declared above TickUnit (the seam reads it too)
    local d = rec.driver or {}
    local m = tonumber(d.maxStacks)
    if not m or m < 1 then m = ClientMaxStacks(Store.TrackedAuraIDs(d)[1]) end
    if not m or m < 1 then m = 5 end
    return math.floor(m)
end

-- the bar's stack maximum for the editor (the stack threshold sliders run
-- 2..this): aura = the aura maximum; resource = the plain cached power max
function Bars.MaxStacksFor(rec)
    if not rec then return 5 end
    if rec.barKind == "aura" then return AuraMaxStacks(rec) end
    if rec.barKind == "resource" then
        local d = rec.driver or {}
        local pt = d.powerType
        if pt == nil or pt < 0 then pt = UnitPowerType and UnitPowerType("player") end
        local m = pt and cachedMax[pt]
        if m and m >= 2 and m <= 20 then return math.floor(m) end
    end
    -- a custom bar's own Max stacks
    if rec.barKind == "timer" then
        local m = tonumber(rec.driver and rec.driver.maxStacks)
        if m and m >= 1 then return math.floor(m) end
    end
    return 5
end

-- The cells a bar draws one per stack: a folded row draws half, twenty at most.
function Bars.StackCells(rec)
    local n = tonumber(Bars.MaxStacksFor(rec)) or 5
    if rec.barKind == "resource" and R(rec, "resource", "foldOn") == true and NS.Schema.Foldable(rec)
        and Bars.ResCells then
        n = Bars.ResCells.Half(n)
    end
    return math.max(1, math.min(NS.Schema.STACK_CELLS, math.floor(n)))
end

-- how many charge colours the editor offers: the bar's charges as drawn, else
-- the spell's, and never fewer than were picked
function Bars.ChargeCells(rec)
    local n = tonumber(R(rec, "segments", "segmentCount")) or 0
    if n <= 0 then
        local e = live[rec.id]
        local sid = SpellIDFor(rec)
        local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
        n = (e and e.mode == "stack" and e.slots) or (info and info.maxCharges) or 1
    end
    for i in pairs(NS.Schema.StackList(R(rec, "segments", "chargeColors"))) do if i > n then n = i end end
    return math.max(1, math.min(NS.Schema.STACK_CELLS, math.floor(n)))
end

-- the countdown text recipe: decimals, M:SS and colour bands, one shared formatter
-- (bindings are init-only, so the recipe is part of the composition sig)
local function AuraDurFormatter(entry)
    if not (NS.Factory and NS.Factory.TimerFormatter) then return nil end
    local rec = entry.rec
    local decTo = (R(rec, "text", "durDecimalsEnabled") == true)
        and (R(rec, "text", "durDecimalThreshold") or 10) or 0
    -- a stack bar's time left colours its text too (Time left's Text color)
    local bands = TextBands(entry)
    -- stock "down": the engine's own duration text drops the fraction, so
    -- the default "up" rounding needs a formatter here (Settings > Timers)
    return NS.Factory.TimerFormatter(decTo, bands, R(rec, "text", "durAbbrev") or 0, "down",
        BarRounding(rec))
end

-- The stack count from 1: the engine's default hides 0 and 1; this one hides
-- only 0.
local auraCountFmt
-- its colours by count: a rule of the game's number format per step, so the
-- count is never read; one formatter per set of steps
Bars.countFmts = {}
function Bars.StackTextRecipe(entry)
    if entry.mode ~= "stack" then return "", nil end
    local bands = Bars.StackTextBands(entry.rec, AuraMaxStacks(entry.rec))
    if not bands then return "", nil end
    local sig = {}
    for i, b in ipairs(bands) do sig[i] = b.from .. ":" .. (b.color and Bars.ColorKey(b.color):sub(1, 6) or "own") end
    return table.concat(sig, ","), bands
end
local function AuraCountFormatter(entry)
    local sig, bands = Bars.StackTextRecipe(entry)
    if bands and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        local f = Bars.countFmts[sig]
        if not f then
            f = C_StringUtil.CreateNumericRuleFormatter()
            f:AddBreakpoint({ threshold = 0, format = "" })
            if bands[1].from > 1 then f:AddBreakpoint({ threshold = 1, format = "%d" }) end
            for _, b in ipairs(bands) do
                f:AddBreakpoint({ threshold = b.from,
                    format = b.color and ("|cff" .. Bars.ColorKey(b.color):sub(1, 6) .. "%d|r") or "%d" })
            end
            Bars.countFmts[sig] = f
        end
        return f
    end
    if auraCountFmt ~= nil then return auraCountFmt or nil end
    if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        local f = C_StringUtil.CreateNumericRuleFormatter()
        f:AddBreakpoint({ threshold = 0, format = "" })
        f:AddBreakpoint({ threshold = 1, format = "%d" })
        auraCountFmt = f
    else
        auraCountFmt = false
    end
    return auraCountFmt or nil
end

-- The text runs the engine renders on the button, by the shell's rule.
local function AuraTextWanted(entry, key)
    return TextRunWanted(entry, TEXT_DEF_BY_KEY[key]) == true
end

local function ColorKey(c)
    c = c or {}
    return string.format("%02x%02x%02x%02x",
        math.floor((c[1] or 1) * 255 + 0.5), math.floor((c[2] or 1) * 255 + 0.5),
        math.floor((c[3] or 1) * 255 + 0.5), math.floor((c[4] or 1) * 255 + 0.5))
end
Bars.ColorKey = ColorKey

-- Computed before styling on every rebuild: the layer plan, whether the base
-- fill goes flat, the base colour and the composition signature (lane, filter,
-- structure, binding recipes). Colours and the spell id stay out of it: they
-- are pushed live or retargeted through the filters.
local function AuraPlan(entry)
    local rec = entry.rec
    local d = rec.driver or {}
    local texPath = ResolveBarTexture(R(rec, "fill", "texture"))
    local drain = (R(rec, "fill", "fillMode") or "drain") == "drain"
    local layers, fillColor, parts = {}, nil, {}
    if entry.mode == "stack" and Bars.AuraSegmented(entry) then
        local M = AuraMaxStacks(rec)
        layers, fillColor = Bars.StackCellPlan(rec, M)
        parts[#parts + 1] = "Q" .. M .. ":" .. (tonumber(R(rec, "stacklook", "segGap")) or 2)
            .. (Bars.SegWhole(rec) and "w" or "")
        for _, L in ipairs(layers) do
            parts[#parts + 1] = "c" .. L.minA .. ":" .. ColorKey(L.color)
        end
        if not Bars.TimeFillOn(rec) then parts[#parts + 1] = "nf" end
        for _, b in ipairs(TextBands(entry) or {}) do
            parts[#parts + 1] = string.format("b%.1f:%s", b.t, ColorKey(b.c))
        end
    elseif entry.mode == "stack" and Bars.Ring and Bars.RingOn(rec) then
        local M = AuraMaxStacks(rec)
        local above
        layers, fillColor, above = Bars.Ring.Plan(entry, M)
        parts[#parts + 1] = Bars.Ring.Sig(entry, layers, M)
        if above then parts[#parts + 1] = "oS" end
        if not Bars.TimeFillOn(rec) then parts[#parts + 1] = "nf" end
        for _, b in ipairs(TextBands(entry) or {}) do
            parts[#parts + 1] = string.format("b%.1f:%s", b.t, ColorKey(b.c))
        end
    elseif entry.mode == "stack" then
        local M = AuraMaxStacks(rec)
        local segmented = Bars.StackSegmented(rec)
        layers, fillColor = StackLayerPlan(rec, M, segmented)
        -- a folded bar's own fill runs over its first lap, a time colour with it
        local half = not segmented and Bars.FoldHalf(rec, M) or nil
        local _, above = Bars.TimeCoverPlan(layers, rec, half or M, segmented)
        parts[#parts + 1] = "S" .. M .. (segmented and "g" or "c") .. (half and "f" or "")
        for _, L in ipairs(layers) do
            parts[#parts + 1] = string.format("%s:%d:%d:%.4f:%.4f", L.kind, L.minA, L.maxA, L.x0, L.x1)
                .. (L.kind == "tcover" and string.format(":%.4f", L.f) or "") .. (L.long and "l" or "")
        end
        -- the order and Fill color decide the levels and the covers, set at init
        if above then parts[#parts + 1] = "oS" end
        if not Bars.TimeFillOn(rec) then parts[#parts + 1] = "nf" end
        -- the duration text takes the time steps here too
        for _, b in ipairs(TextBands(entry) or {}) do
            parts[#parts + 1] = string.format("b%.1f:%s", b.t, ColorKey(b.c))
        end
    else
        local bands = DurationBands(rec, R(rec, "thresholds", "threshRef") or 30)
        local fillOn = Bars.TimeFillOn(rec)
        if Bars.Ring and Bars.RingOn(rec) then
            layers, fillColor = Bars.Ring.TimePlan(rec)
        else
            layers = DurationLayerPlan(fillOn and bands or nil, drain,
                R(rec, "fill", "color") or { 0.247, 0.788, 0.949, 1 }) or {}
        end
        parts[#parts + 1] = "D" .. (drain and "d" or "f")
        for _, L in ipairs(layers) do
            parts[#parts + 1] = string.format("%s:%s:%.4f", L.kind, L.side, L.f)
        end
        if not fillOn then parts[#parts + 1] = "nf" end
        -- the text formatter bakes the band seconds and colours
        if R(rec, "thresholds", "threshText") == true and bands then
            for _, b in ipairs(bands) do
                parts[#parts + 1] = string.format("b%.1f:%s", b.secs or 0, ColorKey(b.text))
            end
        end
    end
    -- the text bindings are init-only too: their recipe joins the signature,
    -- the Settings > Timers rounding with it
    parts[#parts + 1] = "t" .. ((R(rec, "text", "durDecimalsEnabled") == true)
        and (R(rec, "text", "durDecimalThreshold") or 10) or 0)
        .. BarRounding(rec) .. "a" .. (R(rec, "text", "durAbbrev") or 0)
    parts[#parts + 1] = (R(rec, "fill", "smoothing") ~= false) and "sm" or "im"
    parts[#parts + 1] = "d" .. (AuraTextWanted(entry, "dur") and 1 or 0)
        .. "k" .. (AuraTextWanted(entry, "stk") and 1 or 0)
    local textSteps = AuraTextWanted(entry, "stk") and Bars.StackTextRecipe(entry) or ""
    if textSteps ~= "" then parts[#parts + 1] = "kc" .. textSteps end
    -- Orientation and reverse are baked into the layer masks at init
    -- (AuraMaskRect cuts one axis and pads the other), so a flip builds a
    -- fresh composition instead of restyling the old one.
    parts[#parts + 1] = ((R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL" and "V" or "H")
        .. ((R(rec, "fill", "reverseFill") == true) and "r" or "")
    -- a ring's render mode and picture are set at init with its start and way
    if Bars.RingOn(rec) then
        parts[#parts + 1] = "R" .. Bars.RingArt(rec) .. ":" .. (tonumber(R(rec, "fill", "ringStart")) or 0)
            .. ":" .. (R(rec, "fill", "ringDir") or "cw")
    end
    local split = #layers > 0
    entry.auraCells = (#layers > 0 and (layers[1].kind == "cell" or layers[1].cell ~= nil)) or nil
    local shade = split and texPath ~= WHITE and not entry.auraCells and not Bars.RingOn(rec)
    if shade then layers[#layers + 1] = { kind = "shade" } end
    entry.auraPlan = layers
    entry.auraSplit = split
    entry.auraFillColor = fillColor
    -- Button-owned chrome: Hide when inactive hands the bar's chrome to the
    -- base button (built at init, so it joins the signature); an edit session
    -- keeps the shell's copies so an absent aura can still be placed.
    entry.chromeOwned = R(rec, "behavior", "hideWhenInactive") == true and not IsEditMode()
    -- In an Aura Bar Group that packs, the whole bar rides the game's aura group
    -- buttons (Drivers\AD_AuraBarRows.lua): every piece of it lives on the button.
    local ABR = NS.AuraBarRows
    entry.chain = (ABR ~= nil and ABR.On(rec)) or nil
    if entry.chain then entry.chromeOwned = true end
    -- its segments share the one button (ABR.Cells)
    entry.auraPack = entry.chain and entry.auraCells or nil
    entry.auraLanes = Bars.AuraLanes(entry)
    if #entry.auraLanes > 1 then parts[#parts + 1] = "u" .. Bars.Units.Sig(entry.auraLanes) end
    Events.Coalesce("adbars_auraunits", function() Bars.SyncAuraUnits() end)
    entry.auraSig = (AuraShape(d))
        .. "|" .. AuraFilter(d) .. "|" .. table.concat(parts, "|") .. (shade and "|sh" or "")
        .. (entry.chromeOwned and "|own" or "") .. (entry.chain and ("|" .. ABR.Sig(rec)) or "")
end

-- Per layer, pooled: the window the engine button takes and the step overhang
-- its bar takes. Plain frames, born spanning the fill so an early anchor has a
-- rect. No clipping anywhere: a clipping ancestor blanks engine buttons, so the
-- masks clip instead.
local function AuraLayerHost(entry, i, geo)
    if geo and geo ~= entry.shell then
        local gl = geo.layers[i]
        if gl then return gl end
        local host = CreateFrame("Frame", nil, geo)
        host:SetAllPoints(geo.fill)
        local step = CreateFrame("Frame", nil, geo)
        step:SetAllPoints(geo.fill)
        gl = { host = host, stepRect = step }
        geo.layers[i] = gl
        return gl
    end
    entry.auraLayers = entry.auraLayers or {}
    local lay = entry.auraLayers[i]
    if lay then return lay end
    local host = CreateFrame("Frame", nil, entry.shell)
    host:SetAllPoints(entry.shell.fill)
    local step = CreateFrame("Frame", nil, entry.shell)
    step:SetAllPoints(entry.shell.fill)
    lay = { host = host, stepRect = step }
    entry.auraLayers[i] = lay
    return lay
end

-- The level over the fill of layer i's bar (0 = the base fill): one rung per
-- layer, the later ones on top. Segments share one, over their own cells'
-- backgrounds and borders, so a long row stays under the ticks and texts;
-- overlapping ones climb from the first rung, their cells moved under it.
Bars.CELL_RUNG = 4
function Bars.AuraRung(plan, i)
    local L = i > 0 and plan and plan[i] or nil
    if L and L.rung then return L.rung end
    if L and L.kind == "cell" then return L.over and L.i or Bars.CELL_RUNG end
    return 2 + i
end
-- the re-show cover's: over the highest layer
function Bars.CoverRung(plan)
    local top = Bars.AuraRung(plan, #(plan or {}))
    local L = plan and plan[1]
    if L and L.over then return top + 1 end
    return math.min(top + 1, Bars.LADDER.auraTop)
end

-- anchor a frame to the window [a..b] (pixels from the fill origin) along
-- the fill axis, full cross-axis, for any orientation / reverse
local function AuraAxisRect(f, fill, a, b, vertical, rev)
    f:ClearAllPoints()
    if vertical then
        if rev then
            f:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -a)
            f:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT", 0, -b)
        else
            f:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, a)
            f:SetPoint("TOPRIGHT", fill, "BOTTOMRIGHT", 0, b)
        end
    else
        if rev then
            f:SetPoint("TOPRIGHT", fill, "TOPRIGHT", -a, 0)
            f:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", -b, 0)
        else
            f:SetPoint("TOPLEFT", fill, "TOPLEFT", a, 0)
            f:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", b, 0)
        end
    end
end

-- The mask window over the button rect (the button is the layer window).
-- Along the fill axis the origin and far edges each "pad" (400px out, nothing
-- to cut), cut "exact" (the overhang at the bar origin) or reach "over" 1px
-- into the neighbour (both paint the same colour, so overlap is free and a gap
-- is not). The cross-axis edges always pad. Anchored once, at init.
local function AuraMaskRect(mask, btn, vertical, rev, originMode, farMode, px)
    local function Ext(mode)
        if mode == "pad" then return AURA_MASK_PAD end
        if mode == "over" then return px end
        return 0
    end
    local o, f = Ext(originMode), Ext(farMode)
    local l, r, t, b
    if vertical then
        l, r = AURA_MASK_PAD, AURA_MASK_PAD
        if rev then t, b = o, f else b, t = o, f end
    else
        t, b = AURA_MASK_PAD, AURA_MASK_PAD
        if rev then r, l = o, f else l, r = o, f end
    end
    mask:ClearAllPoints()
    mask:SetPoint("TOPLEFT", btn, "TOPLEFT", -l, t)
    mask:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", r, -b)
end

local function AuraStyleText(fs, entry, def)
    local rec = entry.rec
    StyleFont(fs, entry, def.key, R(rec, "text", def.size) or 12,
        R(rec, "text", def.outline) or "OUTLINE", R(rec, "text", def.shadow) == true)
    local c = R(rec, "text", def.colour) or { 1, 1, 1, 1 }
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    PlaceText(fs, fs._adOverlay or entry.shell.overlay, R(rec, "text", def.anchor) or "CENTER",
        R(rec, "text", def.x), R(rec, "text", def.y))
end

-- The wired slot of layer i (0 = base) of an aura bar's live composition.
function Bars.SlotOf(entry, i)
    local sub = entry.auraSub
    for _, sl in ipairs(sub and sub.slots or {}) do
        if sl.i == i then return sl end
    end
end

-- A frame of the shell, as its twin on a chain button's mirror A (Drivers\AD_AuraBarRows.lua
-- ABR.Geo); anything else, or every frame while A is the shell, as it is.
function Bars.GeoRel(A, sh, rel)
    if A == sh or rel == nil then return rel end
    if rel == sh or rel == sh:GetParent() then return A end
    if rel == sh.fill then return A.fill end
    if rel == sh.overlay then return A.overlay end
    return rel
end

-- dst takes src's points, its shell frames read as the mirror's (from -> to: one more swap)
function Bars.CopyPoints(dst, src, A, sh, from, to)
    dst:ClearAllPoints()
    for i = 1, src:GetNumPoints() do
        local pt, rel, rp, x, y = src:GetPoint(i)
        if from ~= nil and rel == from then rel = to else rel = Bars.GeoRel(A, sh, rel) end
        dst:SetPoint(pt, rel, rp, x, y)
    end
end

-- The only writer of a slot's styled properties, from plain sources: at init
-- and on rebuilds while the hierarchy is accessible. s.i = layer index (0 =
-- base), s.bar the driven statusbar, s.tex its fill texture, then optional
-- s.mask / s.sheen / s.dur / s.stk.
local function AuraStyleSlot(entry, s)
    local rec = entry.rec
    -- the hidden bar a packed bar's segments hang on keeps its own look
    if s.drive then return Bars.StyleTexts(entry, s) end
    local L = (s.i > 0) and entry.auraPlan and entry.auraPlan[s.i] or nil
    local kind = L and L.kind or "base"
    local bar = s.bar
    local ring = Bars.RingOn(rec)
    bar:SetOrientation(ring and "HORIZONTAL" or R(rec, "fill", "orientation") or "HORIZONTAL")
    bar:SetReverseFill(not ring and R(rec, "fill", "reverseFill") == true)
    bar:SetRotatesTexture(not ring and R(rec, "fill", "rotateTexture") == true)
    -- Colour/texture split: with colour layers the base and every layer go
    -- flat and the shade carries the texture, MOD-blended over them, so no
    -- seam shows two shades; otherwise the base carries the user's texture.
    -- A ring's base and every fill over it carry the ring picture.
    local texPath = ring and Bars.RingArt(rec) or ResolveBarTexture(R(rec, "fill", "texture"))
    -- segmented: every cell wears the texture, the base under them is see-through
    local want = (kind == "shade" or kind == "cell" or (kind == "base" and not entry.auraSplit)) and texPath or WHITE
    if ring then want = kind == "pop" and WHITE or texPath end
    if s.texApplied ~= want then
        s.texApplied = want
        bar:SetStatusBarTexture(want)
        -- a swap can create a new texture object: re-read it (init window
        -- or an accessible rebuild, both allowed) and re-attach the exact-edge
        -- sampling, the mask and the sheen
        local t = bar:GetStatusBarTexture()
        if t ~= s.tex then
            s.tex = t
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            if s.mask and t.AddMaskTexture then t:AddMaskTexture(s.mask) end
            if s.sheen then
                s.sheen:ClearAllPoints()
                s.sheen:SetAllPoints(t)
            end
        end
        if s.tex.SetBlendMode then s.tex:SetBlendMode(kind == "shade" and "MOD" or "BLEND") end
    end
    if kind == "base" or (ring and kind ~= "pop") then Bars.DressRing(bar, s.tex, rec, ring) end
    if L and L.ring then
        Bars.Ring.StyleLayer(entry, s, L)
    elseif kind == "shade" then
        bar:SetStatusBarColor(1, 1, 1, 1)
    elseif kind == "base" and entry.auraCells then
        local r, g, b = FillBaseColor(entry)
        bar:SetStatusBarColor(r, g, b, 0)
    elseif kind == "base" then
        bar:SetStatusBarColor(FillBaseColor(entry))
    else
        local c = L.color or { 1, 1, 1, 1 }
        bar:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
    end
    if s.sheen then
        ApplySheen(s.sheen, rec, s.texApplied)
        s.sheen:SetShown(R(rec, "fill", "useGradient") ~= false and not ring and not (entry.auraCells and kind == "base"))
    end
    Bars.StyleTexts(entry, s)
end
function Bars.StyleTexts(entry, s)
    if s.dur then AuraStyleText(s.dur, entry, TEXT_DEF_BY_KEY.dur) end
    if s.stk then AuraStyleText(s.stk, entry, TEXT_DEF_BY_KEY.stk) end
end
-- every wired slot of a composition, the text slots of several units too
function Bars.LiveSlots(sub)
    if #sub.lanes == 1 then return sub.slots end
    local out = {}
    for _, l in ipairs(sub.lanes) do
        for _, s in ipairs(l.slots) do out[#out + 1] = s end
        if l.texts then out[#out + 1] = l.texts end
    end
    return out
end

-- Access probe: the engine forbids its button hierarchy while auras are secret
-- (any call errors). Without CanBeAccessedInContext, use the secrecy probe.
local function AuraTouchable(b)
    if b.CanBeAccessedInContext then return b:CanBeAccessedInContext() == true end
    return not AuraSecretNow()
end

-- Button-owned chrome: with Hide when inactive on, the background, border,
-- ticks, name and icon are built as children of the base engine button, so the
-- engine shows and hides the whole bar with the aura, in combat too, with no
-- presence reads (those fail closed under secrecy). Each copy takes its
-- original's geometry; only colours, textures, text and the border style are
-- mirrored, while the button is accessible. The shell's originals go silent.
-- lane: a bar on several units draws them in two layers (Bars\AD_BarUnits.lua),
-- so this builds the low half; Bars.OwnChromeHigh follows on the lane's text button.
local function AuraOwnChromeBuild(entry, b, s, lane)
    local sh = entry.shell
    local A = s.geo or sh
    -- the lane's two buttons share one set, whichever is born first
    local oc = lane and lane.own or {}
    if lane then lane.own = oc end
    s.own = oc
    local lvl = b:GetFrameLevel()
    local rung = lane and lane.border or sh.fill:GetFrameLevel() + Bars.LADDER.border
    -- background: the button's own level, under its bar (one level up)
    oc.bgHost = Bars.CreateFrame("Frame", nil, b)
    oc.bgHost:SetAllPoints(A)
    oc.bgHost:SetFrameLevel(lvl)
    oc.bg = oc.bgHost:CreateTexture(nil, "BACKGROUND")
    oc.bg:SetAllPoints(A.box or A)
    -- segmented: each cell's background and border, under the cells' fills
    if entry.pipsOn then
        oc.cells = {}
        for i = 1, entry.pipCount or 0 do
            local cc = { bg = oc.bgHost:CreateTexture(nil, "BACKGROUND", nil, 1), edges = {} }
            for _, k in ipairs(EDGE_KEYS) do cc.edges[k] = oc.bgHost:CreateTexture(nil, "BACKGROUND", nil, 2) end
            oc.cells[i] = cc
        end
    end
    -- a ring's border (a ring builds a new composition, so this one stays one)
    if Bars.RingOn(entry.rec) then oc.ringEdge = Bars.RingEdge(oc.bgHost) end
    if entry.ringEach then Bars.Ring.Make(oc.bgHost, entry.ringN) end
    -- border strips + the border-style backdrop, on the border rung (under
    -- the glows); the strips take the shell's own corner anchors
    -- (BuildShell's), their thickness follows in the sync
    oc.borderHost = Bars.CreateFrame("Frame", nil, b)
    oc.borderHost:SetAllPoints(A)
    oc.borderHost:SetFrameLevel(rung)
    oc.edges = {}
    for _, k in ipairs(EDGE_KEYS) do
        oc.edges[k] = oc.borderHost:CreateTexture(nil, "BORDER")
    end
    local AB = A.box or A
    oc.edges.top:SetPoint("TOPLEFT", AB, "TOPLEFT")
    oc.edges.top:SetPoint("TOPRIGHT", AB, "TOPRIGHT")
    oc.edges.bottom:SetPoint("BOTTOMLEFT", AB, "BOTTOMLEFT")
    oc.edges.bottom:SetPoint("BOTTOMRIGHT", AB, "BOTTOMRIGHT")
    oc.edges.left:SetPoint("TOPLEFT", AB, "TOPLEFT")
    oc.edges.left:SetPoint("BOTTOMLEFT", AB, "BOTTOMLEFT")
    oc.edges.right:SetPoint("TOPRIGHT", AB, "TOPRIGHT")
    oc.edges.right:SetPoint("BOTTOMRIGHT", AB, "BOTTOMRIGHT")
    oc.borderF = Bars.CreateFrame("Frame", nil, b, BackdropTemplateMixin and "BackdropTemplate" or nil)
    oc.borderF:SetAllPoints(A)
    oc.borderF:SetFrameLevel(rung)
    oc.borderF:EnableMouse(false)
    oc.borderF:Hide()
    if not lane then Bars.OwnChromeHigh(entry, b, s, oc, sh.overlay:GetFrameLevel()) end
    AuraOwnChromeSync(entry)
end

-- The marks, the name and the icon, on button b from level ovl up.
function Bars.OwnChromeHigh(entry, b, s, oc, ovl)
    local sh = entry.shell
    local A = s.geo or sh
    -- ticks: one copy per laid mark, anchored over it
    oc.tickHost = Bars.CreateFrame("Frame", nil, b)
    oc.tickHost:SetAllPoints(A.overlay)
    oc.tickHost:SetFrameLevel(ovl)
    oc.ticks = {}
    -- the name, above the engine's own text host
    oc.textHost = Bars.CreateFrame("Frame", nil, b)
    oc.textHost:SetAllPoints(A.overlay)
    oc.textHost:SetFrameLevel(ovl + 2)
    oc.name = oc.textHost:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    oc.name:SetWordWrap(false)
    -- the icon, when the shell has one (ApplyStyle ran before the slot)
    local f = entry.iconF
    if f then
        oc.iconHost = Bars.CreateFrame("Frame", nil, b)
        oc.iconHost:SetFrameLevel(ovl)
        oc.icon = oc.iconHost:CreateTexture(nil, "ARTWORK")
        if s.geo then
            -- on a chain button: the icon keeps its place beside the bar
            Bars.CopyPoints(oc.iconHost, f, s.geo, sh)
            Bars.CopyPoints(oc.icon, f.tex, s.geo, sh, f, oc.iconHost)
        else
            oc.iconHost:SetAllPoints(f)
            oc.icon:SetAllPoints(f.tex)
        end
        oc.iconEdges = {}
        for _, k in ipairs(EDGE_KEYS) do
            local t = oc.iconHost:CreateTexture(nil, "OVERLAY")
            if s.geo then
                Bars.CopyPoints(t, f.edges[k], s.geo, sh, f, oc.iconHost)
            else
                t:SetAllPoints(f.edges[k])
            end
            oc.iconEdges[k] = t
        end
    end
end

-- Segmented: each cell's background and border copy, on its cell's own rect,
-- in the values the cells' layout last drew (entry.cellDress).
function Bars.OwnCellsSync(entry, oc, geo)
    local dr = entry.cellDress
    for i, cc in ipairs(oc.cells or {}) do
        local p = entry.pips and entry.pips[i]
        local on = p ~= nil and dr ~= nil and entry.pipsOn == true and i <= (entry.pipCount or 0)
        if on then
            local th, b, g = dr.th or 0, dr.bc, dr.bg
            local f = geo and NS.AuraBarRows.CellAt(entry, geo, i) or p.f
            cc.bg:SetTexture(dr.bgPath)
            cc.bg:SetVertexColor(g[1], g[2], g[3], g[4])
            cc.bg:ClearAllPoints()
            cc.bg:SetPoint("TOPLEFT", f, "TOPLEFT", th, -th)
            cc.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -th, th)
            local E = cc.edges
            for _, k in ipairs(EDGE_KEYS) do
                E[k]:SetColorTexture(b[1], b[2], b[3], b[4])
                E[k]:ClearAllPoints()
                E[k]:SetShown(th > 0)
            end
            -- top and bottom full width, the sides between them: no corner drawn twice
            E.top:SetPoint("TOPLEFT", f, "TOPLEFT")
            E.top:SetPoint("TOPRIGHT", f, "TOPRIGHT")
            E.top:SetHeight(th)
            E.bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT")
            E.bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
            E.bottom:SetHeight(th)
            E.left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -th)
            E.left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, th)
            E.left:SetWidth(th)
            E.right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -th)
            E.right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, th)
            E.right:SetWidth(th)
        end
        cc.bg:SetShown(on)
        if not on then for _, k in ipairs(EDGE_KEYS) do cc.edges[k]:Hide() end end
    end
end

-- assigns the forward-declared local: the mirror pass, from the shell's
-- painted values (never from the record twice). Skipped while the button
-- hierarchy is forbidden - the next accessible style pass catches up.
AuraOwnChromeSync = function(entry)
    local sub = entry.auraSub
    for _, l in ipairs(sub and sub.lanes or {}) do
        for _, sl in ipairs(l.slots) do
            if sl.i == 0 and sl.own and AuraTouchable(sl.button) then Bars.OwnChromeSync(entry, sl, sl.own) end
        end
    end
end

-- one lane's copies
function Bars.OwnChromeSync(entry, s, oc)
    local sh, rec = entry.shell, entry.rec
    local A = s.geo or sh
    -- pinned to a nameplate (secret rect): colours still copy, the sizes and
    -- points copied on the last plain pass stand
    local rectOK = not Bars.RectHidden(sh.fill)
    -- a chain button's mirror takes the fill's equal-parts trim too
    if rectOK and A ~= sh and A.fill then
        Bars.AnchorFill(A.fill, A, entry.fillInset or 0, entry.fillTrim)
        Bars.PlaceBox(A, entry.fillTrim)
    end
    oc.bg:SetTexture(sh.bg:GetTexture())
    oc.bg:SetVertexColor(sh.bg:GetVertexColor())
    -- a ring's background sits on the ring, inside its border (ApplyStyle)
    oc.bg:ClearAllPoints()
    oc.bg:SetAllPoints(entry.ring and A.fill or A.box or A)
    if oc.ringEdge then
        local re = entry.ringEdge
        Bars.PlaceRingEdge(oc.ringEdge, A, A.fill, rec, re and re.px or 1, re and re.rgba or { 0, 0, 0, 1 }, re ~= nil)
    end
    for _, k in ipairs(EDGE_KEYS) do
        local srcE, t = sh.edges[k], oc.edges[k]
        local e = entry.edgeRGBA or { 0, 0, 0, 1 }
        t:SetColorTexture(e[1], e[2], e[3], e[4])
        if rectOK then
            if k == "top" or k == "bottom" then t:SetHeight(srcE:GetHeight()) else t:SetWidth(srcE:GetWidth()) end
        end
    end
    local bf = sh.borderF
    if bf and entry.borderFWanted and oc.borderF.SetBackdrop then
        if oc.borderF._adEdge ~= bf._adEdge or oc.borderF._adSize ~= bf._adSize then
            oc.borderF._adEdge, oc.borderF._adSize = bf._adEdge, bf._adSize
            oc.borderF:SetBackdrop({ edgeFile = bf._adEdge, edgeSize = bf._adSize })
        end
        local o = entry.edgeOut or 0
        oc.borderF:ClearAllPoints()
        oc.borderF:SetPoint("TOPLEFT", A.box or A, "TOPLEFT", -o, o)
        oc.borderF:SetPoint("BOTTOMRIGHT", A.box or A, "BOTTOMRIGHT", o, -o)
        oc.borderF:SetBackdropBorderColor(bf:GetBackdropBorderColor())
        oc.borderF:Show()
    else
        oc.borderF:Hide()
    end
    Bars.OwnCellsSync(entry, oc, s.geo)
    if oc.bgHost._adCells then Bars.Ring.Dress(oc.bgHost, A, A.fill, entry, entry.ringEach == true) end
    -- the marks, name and icon are not built yet
    if not oc.tickHost then return end
    local n = entry.tickCount or 0
    for i = 1, n do
        local srcT = sh.ticks[i]
        local t = oc.ticks[i]
        if not t then
            t = oc.tickHost:CreateTexture(nil, "ARTWORK", nil, 1)
            oc.ticks[i] = t
        end
        -- the mark's single point and explicit size are data, readable
        -- while the original is hidden (not while the rect is secret)
        if rectOK then
            local p, rel, rp, x, y = srcT:GetPoint(1)
            t:ClearAllPoints()
            if p then t:SetPoint(p, Bars.GeoRel(A, sh, rel), rp, x, y) end
            t:SetSize(srcT:GetSize())
        end
        -- each copy wears its original's colour (Color each tick)
        local tc = (entry.tickRGBAs and entry.tickRGBAs[i]) or entry.tickRGBA or { 0, 0, 0, 1 }
        t:SetColorTexture(tc[1], tc[2], tc[3], tc[4] or 1)
        t:Show()
    end
    for i = n + 1, #oc.ticks do oc.ticks[i]:Hide() end
    if (entry.ringMarks or oc.tickHost._adMarks) and rectOK then
        Bars.Ring.DrawMarks(oc.tickHost, A.fill, entry, true)
    end
    local def = TEXT_DEF_BY_KEY.name
    if TextRunWanted(entry, def) then
        StyleFont(oc.name, entry, "name", R(rec, "text", def.size) or 12,
            R(rec, "text", def.outline) or "OUTLINE", R(rec, "text", def.shadow) == true)
        local c = R(rec, "text", def.colour) or { 1, 1, 1, 1 }
        oc.name:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        PlaceText(oc.name, A.overlay, R(rec, "text", def.anchor) or "CENTER",
            R(rec, "text", def.x), R(rec, "text", def.y))
        oc.name:SetText(BarCustomName(rec) or rec.name or "")
        oc.name:Show()
    else
        oc.name:Hide()
    end
    local f = entry.iconF
    if oc.icon and f then
        if R(rec, "icon", "iconShow") == true then
            oc.icon:SetTexture(f.tex:GetTexture())
            oc.icon:SetTexCoord(f.tex:GetTexCoord())
            for _, k in ipairs(EDGE_KEYS) do
                local ie = entry.iconEdgeRGBA or { 0, 0, 0, 1 }
                oc.iconEdges[k]:SetColorTexture(ie[1], ie[2], ie[3], ie[4])
            end
            oc.iconHost:Show()
        else
            oc.iconHost:Hide()
        end
    end
end

-- Assigns the forward-declared local: ApplyStyle re-pushes a live composition's
-- styling on every rebuild (colour pickers stream edits; a rebuild per edit
-- would churn containers). Skipped while a swap is pending (the old structure
-- would take the new plan) or the hierarchy is forbidden.
function AuraRestyle(entry)
    local sub = entry.auraSub
    if not sub or sub.sig ~= entry.auraSig then return end
    for _, s in ipairs(Bars.LiveSlots(sub)) do
        if not AuraTouchable(s.button) then return end
        if s.bar then AuraStyleSlot(entry, s) else Bars.StyleTexts(entry, s) end
        if s.coverTex then Bars.PaintCover(s.coverTex, entry) end
    end
end

-- Geometry for every layer: only our window and overhang frames (the engine
-- widgets follow them). A composition awaiting its swap keeps its own plan.
local function AuraLayoutLayers(entry)
    local shell, rec = entry.shell, entry.rec
    local sub = entry.auraSub
    local plan = (sub and sub.sig ~= entry.auraSig) and sub.plan or entry.auraPlan
    if not plan or #plan == 0 then return end
    -- a packed bar's segments stand where its cells do: no size read
    if sub and sub.pack then
        local s = sub.slots[1]
        if s and AuraTouchable(s.button) then NS.AuraBarRows.LayCells(entry, sub.slots) end
        return
    end
    local fill = shell.fill
    if Bars.RectHidden(fill) then return end   -- pinned to a nameplate
    local W, H = fill:GetWidth() or 0, fill:GetHeight() or 0
    if W <= 1 or H <= 1 then return end
    local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
    local rev = R(rec, "fill", "reverseFill") == true
    local len, cross = vertical and H or W, vertical and W or H
    local px = Px(shell)
    local function Snap(v) return math.floor(v / px + 0.5) * px end
    for i, L in ipairs(plan) do
        local lay = AuraLayerHost(entry, i)
        -- a chain layer's windows ride its own button (Drivers\AD_AuraBarRows.lua),
        -- written only while the button can be touched
        local fill = fill
        if entry.chain then
            local sl = Bars.SlotOf(entry, i)
            if sl and sl.geo and AuraTouchable(sl.button) then
                lay, fill = AuraLayerHost(entry, i, sl.geo), sl.geo.fill
            else
                lay = nil
            end
        end
        if lay then
            if L.ring then
                Bars.Ring.LayLayer(lay, fill, L, W, H)
            elseif L.kind == "shade" then
                AuraAxisRect(lay.host, fill, 0, len, vertical, rev)
            elseif L.kind == "tcover" then
                -- a cover held to the base-coloured cells ends where that step's overlay does
                AuraAxisRect(lay.host, fill, 0, (L.x1 < 1) and Snap(len * L.x1) or len, vertical, rev)
                -- the time step: its fill edge crosses the bar origin when the
                -- time left reaches the band and clears the bar end within
                -- len / Lg of the aura's life
                Bars.TimeGateRect(lay.stepRect, fill, len, cross, L.f, vertical, rev)
            elseif L.kind == "band" then
                AuraAxisRect(lay.host, fill, Snap(len * L.x0), Snap(len * L.x1), vertical, rev)
            elseif L.kind == "cell" and entry.pipsOn and entry.pips and entry.pips[L.i] then
                -- inside its own cell's border, as a custom bar's segment
                lay.host:ClearAllPoints()
                lay.host:SetAllPoints(entry.pips[L.i].litBar)
            elseif L.kind == "cell" then
                local gapPx = math.floor((tonumber(R(rec, "stacklook", "segGap")) or 2) + 0.5)
                local a, b = Bars.SegSpan(L.i, L.n, math.floor(len / px + 0.5), gapPx)
                AuraAxisRect(lay.host, fill, a * px, b * px, vertical, rev)
            else
                local X = Snap(len * L.f)
                if L.side == "high" then
                    AuraAxisRect(lay.host, fill, X, len, vertical, rev)
                else
                    AuraAxisRect(lay.host, fill, 0, X, vertical, rev)
                end
                if L.kind == "step" then
                    -- the overhang: Lg long, its origin Lg*f before the bar
                    -- origin, so its fill edge crosses the bar origin at the
                    -- threshold and sweeps the window within X/Lg (0.05%) of
                    -- the aura's life; a stack step crosses it between two
                    -- counts (span windows long, pivot pv)
                    local Lg, back
                    if L.long then
                        Lg = len * L.long
                        back = Lg * L.pv
                    elseif L.span then
                        Lg = math.min(AURA_STEP_MAXLEN, math.max(1, X * L.span))
                        back = Lg * L.pv
                    else
                        Lg = math.min(AURA_STEP_MAXLEN, math.max(len, X / AURA_STEP_DELTA))
                        back = Lg * L.f
                    end
                    local sr = lay.stepRect
                    sr:ClearAllPoints()
                    if vertical then
                        sr:SetSize(cross, Lg)
                        if rev then
                            sr:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, back)
                        else
                            sr:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, -back)
                        end
                    else
                        sr:SetSize(Lg, cross)
                        if rev then
                            sr:SetPoint("TOPRIGHT", fill, "TOPRIGHT", back, 0)
                        else
                            sr:SetPoint("TOPLEFT", fill, "TOPLEFT", -back, 0)
                        end
                    end
                end
            end
        end
    end
end

Bars.LayoutAuraLayers = AuraLayoutLayers

-- The time step of a stack bar's time colour: Lg long, its origin Lg * f
-- before the bar origin, so its fill edge sits at Lg * (left - f).
function Bars.TimeGateLength(len)
    return math.min(AURA_STEP_MAXLEN, math.max(len, len / AURA_STEP_DELTA))
end

function Bars.TimeGateRect(sr, fill, len, cross, f, vertical, rev)
    local Lg = Bars.TimeGateLength(len)
    local back = Lg * f
    sr:ClearAllPoints()
    if vertical then
        sr:SetSize(cross, Lg)
        if rev then
            sr:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, back)
        else
            sr:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, -back)
        end
    else
        sr:SetSize(Lg, cross)
        if rev then
            sr:SetPoint("TOPRIGHT", fill, "TOPRIGHT", back, 0)
        else
            sr:SetPoint("TOPLEFT", fill, "TOPLEFT", -back, 0)
        end
    end
end

-- The cover's window: from the time step's fill edge towards the bar end,
-- long enough to reach the end from the step's origin, so the cover shows
-- while the edge sits before the bar origin and none of it once the edge is
-- past the end.
function Bars.TimeGateMask(m, gateTex, vertical, rev)
    m:ClearAllPoints()
    local long, wide = 2 * AURA_STEP_MAXLEN, 8000
    if vertical then
        m:SetSize(wide, long)
        if rev then
            m:SetPoint("TOP", gateTex, "BOTTOM", 0, 0)
        else
            m:SetPoint("BOTTOM", gateTex, "TOP", 0, 0)
        end
    else
        m:SetSize(long, wide)
        if rev then
            m:SetPoint("RIGHT", gateTex, "LEFT", 0, 0)
        else
            m:SetPoint("LEFT", gateTex, "RIGHT", 0, 0)
        end
    end
end

-- The colour layers of an aura bar. A stack bar's per-stack marks are ticks
-- ("Every point", laid by the seam), not dividers.
local function AuraLayoutAll(entry)
    -- segmented: the cells first, each segment's fill rides its cell
    LayoutPips(entry)
    AuraLayoutLayers(entry)
    if entry.segments ~= 1 then
        entry.segments = 1
        LayoutDividers(entry.shell, entry.rec, 1)
    end
end

function Bars.HideLanes(sub)
    for _, l in ipairs(sub.lanes) do
        l.container:Hide()
        if l.tc then l.tc:Hide() end
    end
end

-- Creates the containers and slots once per composition; false means retry on a
-- later rebuild (engine absent or auras secret-restricted; EnsureBar re-runs on
-- every rebuild, REGEN and PEW included). AuraPlan has already run.
local function AuraBarEnsure(entry)
    local rec = entry.rec
    local d = rec.driver or {}
    local wantSig = entry.auraSig
    if not d.spellID or not wantSig then return false end
    local sub = entry.auraSub
    if sub then
        if sub.sig == wantSig then
            -- a new id, or a new rank of it while the bar follows your rank
            local idSig = Bars.AuraIDSig(d)
            if sub.idSig ~= idSig then
                sub.idSig, sub.spellID = idSig, d.spellID
                Bars.Trace(entry, "new ids")
                local f = AuraSlotFilters(entry, false)
                Bars.CoverQuiet()
                for _, l in ipairs(sub.lanes) do
                    if not l.parked then
                        Bars.LaneSlots(l, function(c, k) c:SetAuraSlotCandidateFilters(k, f) end)
                    end
                end
            end
            if entry.unitHeld then Bars.Units.Place(entry) end
            return true
        end
        -- a new composition cannot be created while the engine is absent or
        -- auras are secret-restricted: keep the old one running (a stale
        -- look beats a dead bar); the next rebuild swaps it
        if not AuraEngineUp() or (AuraSecretNow() and not Bars.loadWindow) then return true end
        AuraSetParked(entry, true)
        Bars.HideLanes(sub)
        entry.auraSub = nil
    end

    if not AuraEngineUp() then return false end
    -- Creation is blocked while auras are secret-restricted, except inside
    -- the login window (Bars.loadWindow, AD_AuraBarPrebuild); rebuilds retry.
    if AuraSecretNow() and not Bars.loadWindow then return false end

    if C_AddOns and C_AddOns.IsAddOnLoaded
        and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    local shell = entry.shell
    -- Several units: a lane each, in layers of their own (Bars\AD_BarUnits.lua)
    local want, BU = entry.auraLanes, Bars.Units
    if #want > 1 and not BU.Hold(entry) then want = { want[1] } end
    local many = #want > 1
    if not many and entry.unitHeld then BU.Release(entry) end
    -- parented to the shell: the holder's alpha (opacity, hide when
    -- inactive, conditions) reaches the engine-drawn fill through it
    local function Box(unit, parent)
        local c = entry.chain and NS.AuraBarRows.Proxy(entry)
            or Bars.CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
        if not c or type(c.AddAuraSlot) ~= "function" then return nil end
        c:SetSize(1, 1)
        c:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, 0)
        c:SetUnit(unit)
        c:SetEnabled(true)
        c:Show()
        return c
    end
    local c = Box(want[1].unit, many and entry.unitFill._adDim or shell)
    if not c then return false end

    entry.auraGen = (entry.auraGen or 0) + 1
    Bars.Trace(entry, "build composition " .. entry.auraGen)
    local barId = rec.id
    local keyBase = "adbar" .. barId .. "_g" .. entry.auraGen
    -- A harmful lane on a unit that can be friendly (target, focus) parks while
    -- that unit is assistable: the engine skips spell-ID filters there. Unknown
    -- hostility (a secret answer) parks too, until the next swap or combat end.
    -- Debuffs on you, your pet or party are offered only for never-secret ids,
    -- which the engine always honours.
    local plan = entry.auraPlan or {}
    local rungs = Bars.CoverRung(plan)
    local wantDur = AuraTextWanted(entry, "dur")
    local wantStk = AuraTextWanted(entry, "stk")
    local function Lane(l, n, box)
        local w = want[n]
        l.container, l.keys, l.slots = box, {}, {}
        l.unit, l.harmful = w.unit, w.harmful
        l.hostilePark = w.harmful and (w.unit == "target" or w.unit == "focus")
        l.parked = l.hostilePark and not TargetHostileNow(w.unit)
        if many then
            l.over = n < #want
            l.base, l.tbase = BU.Levels(entry, n, #want, rungs)
            l.border = l.base + rungs + 1
            if wantDur or wantStk or entry.chromeOwned then
                l.tc = Box(w.unit, entry.unitText._adDim)
                l.tkey = keyBase .. "_t" .. n
            end
        end
        return l
    end
    -- The sub exists before the slots: the initializer runs inside
    -- AddAuraSlot and must already find it. It is its own first lane.
    sub = Lane({ spellID = d.spellID, idSig = Bars.AuraIDSig(d), sig = wantSig, plan = plan,
        pack = entry.auraPack }, 1, c)
    sub.lanes = { sub }
    for n = 2, #want do
        local box = Box(want[n].unit, entry.unitFill._adDim)
        if box then sub.lanes[#sub.lanes + 1] = Lane({}, n, box) end
    end
    entry.auraSub = sub
    entry.plainInst = Bars.PlainInstance(entry)
    Bars.AuraBlindSync(entry)

    -- Hand-over options, baked at init and in the signature: probed enum
    -- members for direction and interpolation (nil = engine default).
    local smooth = R(rec, "fill", "smoothing") ~= false
    local interp = smooth and (INTERP_SMOOTH or INTERP_ANY) or (INTERP_NONE or INTERP_ANY)
    local drain = (R(rec, "fill", "fillMode") or "drain") == "drain"
    local dir = drain and DIR_REMAIN or DIR_ELAPSED
    local M = AuraMaxStacks(rec)
    M = Bars.FoldHalf(rec, M) or M   -- the bar's own fill: one lap
    local durFmt = AuraDurFormatter(entry)
    local countFmt = AuraCountFormatter(entry)
    local stackMode = entry.mode == "stack"
    -- the sheen rides the top fill: the shade layer when there is one
    local topIndex = 0
    for i, L in ipairs(plan) do
        if L.kind == "shade" then topIndex = i end
    end

    local function Live()
        local e2 = live[barId]
        if e2 and e2.auraSub == sub then return e2 end
        return nil
    end

    -- The init window: the one moment the button hierarchy is ours to build.
    -- Everything made here descends from the button (the engine checks), is
    -- anchored to our frames and is never moved again.
    -- The dur and stk texts on button b, on a host of their own at `level`. Font
    -- before the binding: SetDurationText and SetApplicationCount write text on
    -- attach, and a FontString without a font throws "Font not set" in
    -- the initializer, aborting AddAuraSlot before the slot registers.
    local function WireTexts(e2, b, sh, s, level)
        local th = Bars.CreateFrame("Frame", nil, b)
        th:SetAllPoints(sh.overlay)
        th:SetFrameLevel(level)
        if wantDur then
            local fs = th:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetWordWrap(false)
            fs._adOverlay = sh.overlay
            AuraStyleText(fs, e2, TEXT_DEF_BY_KEY.dur)
            s.dur = fs
            b:SetDurationText(fs, durFmt and { textFormatter = durFmt } or {})
        end
        if wantStk then
            local fs = th:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetWordWrap(false)
            fs._adOverlay = sh.overlay
            AuraStyleText(fs, e2, TEXT_DEF_BY_KEY.stk)
            s.stk = fs
            b:SetApplicationCount(fs, countFmt and { formatter = countFmt } or {})
        end
    end

    -- A lane's text button (several units): the texts, and with Hide when
    -- inactive the marks, the name and the icon.
    local function WireText(b, lane)
        local e2 = Live()
        if not e2 then return end
        local sh = e2.shell
        b:EnableMouse(false)
        b:SetAlpha(1)
        b:SetFrameLevel(lane.tbase)
        b:ClearAllPoints()
        b:SetAllPoints(sh.overlay)
        if lane.over then BU.Cover(b, e2.unitText) end
        local s = { i = "text", button = b }
        if wantDur or wantStk then WireTexts(e2, b, sh, s, lane.tbase + 2) end
        if e2.chromeOwned then
            lane.own = lane.own or {}
            Bars.OwnChromeHigh(e2, b, s, lane.own, lane.tbase + 1)
        end
        lane.texts = s
    end

    local function Wire(b, i, lane)
        local e2 = Live()
        if not e2 then return end
        e2.auraWired = (e2.auraWired or 0) + 1   -- /adbars diag: the engine reached us
        Bars.Trace(e2, "wire slot " .. i)
        -- a chain bar anchors to a mirror of the shell on its own button
        local sh = e2.chain and NS.AuraBarRows.Geo(e2, b) or e2.shell
        local L = (i > 0) and plan[i] or nil
        local kind = L and L.kind or "base"
        b:EnableMouse(false)
        b:SetAlpha(1)
        -- No shown animation: the game's full rebuild on every combat start,
        -- end and stun counts as the aura appearing and replays one (a hold
        -- blinked the bar each time), and our code never runs in its plays.
        -- The first draw is primed instead (Bars.PrimeAura).
        -- The button's level first: SetFrameLevel on a parent shifts its
        -- children by the delta.
        local base = lane.base or e2.shell.fill:GetFrameLevel()
        b:SetFrameLevel(base + Bars.LADDER.aura)
        -- under this lane's own look, over every lane below it
        if i == 0 and lane.over then BU.Cover(b, e2.unitFill) end
        -- the button is the layer window: base and shade span the fill,
        -- every other layer takes its window frame. A chain button is placed by
        -- the game's flow layout, so its window is a frame of its own inside it.
        local win = b
        if e2.chain then
            win = (L and kind ~= "shade") and AuraLayerHost(e2, i, sh).host or sh.fill
        else
            b:ClearAllPoints()
            if L and kind ~= "shade" then
                b:SetAllPoints(AuraLayerHost(e2, i).host)
            else
                b:SetAllPoints(sh.fill)
            end
        end
        local s = { i = i, button = b, geo = e2.chain and sh or nil, drive = sub.pack }

        local rung = base + Bars.AuraRung(plan, i)
        local bar = Bars.CreateFrame("StatusBar", nil, b)
        bar:SetFrameLevel(rung)
        s.bar = bar
        if s.drive then
            NS.AuraBarRows.Drive(bar, sh, lane.container, #plan)
        elseif kind == "track" or (kind == "tcover" and L.x1 >= 1) then
            bar:SetAllPoints(sh.fill)                          -- full length, masked to the window
        elseif kind == "step" or kind == "pop" then
            bar:SetAllPoints(AuraLayerHost(e2, i, sh).stepRect)    -- the overhang, masked to [0..X]
        else
            bar:SetAllPoints(win)
        end
        -- The range before any binding: the engine's timer maps onto the bar's
        -- range, and SetMinMaxValues after a timer push drops the timer.
        bar:SetMinMaxValues(0, 1)
        -- A path: this client's SetStatusBarTexture takes an asset, and a
        -- texture object leaves no fill. The object is read back here, in the
        -- init window (the one allowed read); exact-edge sampling for seams.
        -- A ring's picture and render mode go on before the binding.
        local ringArt = not s.drive and ((i == 0 or (L.ring and kind ~= "pop")) and Bars.RingOn(rec))
            and Bars.RingArt(rec) or nil
        bar:SetStatusBarTexture(ringArt or WHITE)
        local t = bar:GetStatusBarTexture()
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        s.tex = t
        if ringArt then
            s.texApplied = ringArt
            Bars.DressRing(bar, t, rec, true)
            if L then Bars.Ring.Length(t, L.len) end
        end

        local cells = s.drive and NS.AuraBarRows.Cells(s, lane.container, plan, base)
        if kind == "pop" then
            Bars.Ring.Wire(s, bar, win)
        elseif kind == "late" then
            Bars.Ring.WireCuts(s, bar, AuraLayerHost(e2, i, sh).stepRect)
        elseif kind == "track" or kind == "step" then
            local m = bar:CreateMaskTexture()
            -- CLAMPTOBLACKADDITIVE masks out everything outside the rect.
            -- NEAREST, since bilinear fades the outer half texel of the 8x8
            -- into a soft edge about 12px wide on a bar.
            m:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
            if m.SetSnapToPixelGrid then m:SetSnapToPixelGrid(false) end
            if m.SetTexelSnappingBias then m:SetTexelSnappingBias(0) end
            local vertical = (R(rec, "fill", "orientation") or "HORIZONTAL") == "VERTICAL"
            local rev = R(rec, "fill", "reverseFill") == true
            local px = Px(e2.shell)
            if kind == "step" and L.side == "high" then
                AuraMaskRect(m, win, vertical, rev, "over", "exact", px)
            elseif kind == "step" then
                AuraMaskRect(m, win, vertical, rev, "exact", Bars.StepMaskFar(L), px)
            elseif L.side == "high" then
                AuraMaskRect(m, win, vertical, rev, "over", "pad", px)
            else
                AuraMaskRect(m, win, vertical, rev, "pad", "over", px)
            end
            t:AddMaskTexture(m)
            s.mask = m
        elseif kind == "tcover" then
            -- the hidden time step whose fill edge carries the cover's window
            local gate = Bars.CreateFrame("StatusBar", nil, b)
            gate:SetFrameLevel(rung)
            gate:SetAllPoints(AuraLayerHost(e2, i, sh).stepRect)
            gate:SetMinMaxValues(0, 1)
            gate:SetStatusBarTexture(WHITE)
            gate:SetStatusBarColor(1, 1, 1, 0)
            local vertical = not L.ring and R(rec, "fill", "orientation") == "VERTICAL"
            local rev = not L.ring and R(rec, "fill", "reverseFill") == true
            gate:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
            gate:SetReverseFill(rev)
            local m = bar:CreateMaskTexture()
            m:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
            if m.SetSnapToPixelGrid then m:SetSnapToPixelGrid(false) end
            if m.SetTexelSnappingBias then m:SetTexelSnappingBias(0) end
            Bars.TimeGateMask(m, gate:GetStatusBarTexture(), vertical, rev)
            t:AddMaskTexture(m)
            s.mask, s.gate = m, gate
        end

        -- The sheen rides the fill texture, covering only the filled part; it
        -- is anchored to GetStatusBarTexture before the bar is bound.
        if i == topIndex and not cells then
            local sn = bar:CreateTexture(nil, "OVERLAY")
            sn:SetAllPoints(t)
            sn:SetTexture(WHITE)
            if not (sn.SetGradient and CreateColor) then sn:SetAlpha(0) end
            s.sheen = sn   -- the gradient recipe lands in AuraStyleSlot below
        end

        -- the binding: stack layers take an applications window (shown from
        -- minA, full at maxA); duration layers the base's direction + timer
        local li = (cells or (L and L.imm)) and (INTERP_NONE or interp) or interp
        if stackMode then
            local win = L and kind ~= "shade"
            local o = { maxApplications = cells and #plan or win and L.maxA or M }
            -- 12.1.0 does not know the field; every layer it gets starts at 0
            if NS.AuraAppWindow == true then o.minApplications = win and L.minA or 0 end
            if li then o.interpolation = li end
            b:SetApplicationBar(bar, o)
            if s.gate then
                -- the time left, whatever the fill mode: the bands are "under"
                local g = {}
                if DIR_REMAIN then g.direction = DIR_REMAIN end
                local gi = INTERP_NONE or interp
                if gi then g.interpolation = gi end
                b:SetDurationBar(s.gate, g)
            end
        else
            local o = {}
            if dir then o.direction = dir end
            if li then o.interpolation = li end
            b:SetDurationBar(bar, o)
        end

        -- The game draws a re-shown fill once at its last length (a full bar
        -- when 1 stack comes back after a spend to 0). The game shows this
        -- background-coloured cover for a moment each time the button shows;
        -- it rides a frame of ours that shrinks away around the game's own
        -- refreshes, which re-show the button with the right length.
        if i == 0 and Bars.CoverWanted(e2) then
            local cov = Bars.CreateFrame("Frame", nil, b)
            cov:SetFrameLevel(base + Bars.CoverRung(plan))
            cov:SetAllPoints(Bars.CoverAnchor(e2))
            cov:SetAlpha(0)
            local ct = cov:CreateTexture(nil, "ARTWORK")
            ct:SetAllPoints(cov)
            Bars.PaintCover(ct, e2)
            local ag = cov:CreateAnimationGroup()
            local an = ag:CreateAnimation("Alpha")
            an:SetTarget(cov)
            an:SetFromAlpha(1)
            an:SetToAlpha(1)
            an:SetDuration(Bars.COVER_TIME)
            b:AddAuraShownAnimation(ag)
            s.cover, s.coverTex = cov, ct
            Bars.ArmCover()
        end

        -- One unit: the texts ride the base slot, above the overlay.
        if i == 0 and not many and (wantDur or wantStk) then
            WireTexts(e2, b, sh, s, sh.overlay:GetFrameLevel() + 1)
        end

        -- Button-owned chrome (Hide when inactive): the engine shows and hides
        -- the whole bar with the aura.
        if i == 0 and e2.chromeOwned then AuraOwnChromeBuild(e2, b, s, many and lane or nil) end

        AuraStyleSlot(e2, s)
        -- The record lands last: /adbars diag's `slots` counts only fully
        -- wired slots, so wired > slots means an initializer threw (the engine
        -- calls it through securecallfunction: silent with scriptErrors off).
        lane.slots[#lane.slots + 1] = s
        for _, c in ipairs(cells or {}) do
            AuraStyleSlot(e2, c)
            lane.slots[#lane.slots + 1] = c
        end
        if cells then NS.AuraBarRows.LayCells(e2, cells) end
    end

    -- slot 0: the base fill (one unit: the texts too); one slot per colour layer,
    -- none for the segments of a packed bar: they ride slot 0's button
    for n, lane in ipairs(sub.lanes) do
        local filter = Bars.LaneFilter(d, lane)
        local cf = { includeSpellIDs = lane.parked and { [0] = true } or Bars.AuraIDs(d) }
        local box = lane.container
        for i = 0, sub.pack and 0 or #plan do
            local k = keyBase .. (n > 1 and ("_u" .. n) or "") .. "_" .. i
            lane.keys[#lane.keys + 1] = k
            box:AddAuraSlot(k, filter, {
                initializeFrame = function(b) Wire(b, i, lane) end,
                candidateFilters = cf,
            })
        end
        if lane.tc then
            lane.tc:AddAuraSlot(lane.tkey, filter, {
                initializeFrame = function(b) WireText(b, lane) end,
                candidateFilters = cf,
            })
            if type(lane.tc.UpdateAllAuras) == "function" then lane.tc:UpdateAllAuras() end
        end
        -- a fresh composition takes over from the retired container: ask the
        -- engine for a full pass now
        if type(box.UpdateAllAuras) == "function" then box:UpdateAllAuras() end
    end
    if Bars.OffPlayer(sub) then ArmAuraTargetWatch() end
    if entry.chain then NS.AuraBarRows.Built(entry) end
    sub.needsPrime = true
    Bars.PrimeSoon(entry)
    return true
end

local function AuraBarRelease(entry)
    if entry.auraSub then
        Bars.Trace(entry, "release composition")
        AuraSetParked(entry, true)
        Bars.HideLanes(entry.auraSub)
        entry.auraSub = nil
    end
    if entry.unitHeld then Bars.Units.Release(entry) end
    ReleaseAuraTargetWatch()
end

-- Shared events: one registration set for every bar

-- assigns the forward-declared local above (the swing handlers close over it)
function ForEach(kind, fn)
    for _, e in pairs(live) do
        if not kind or e.rec.barKind == kind then fn(e) end
    end
end

-- the units an aura lane can watch (Drivers\AD_DriverAura.lua), and you for
-- the cost marks: a nameplate's or a raid member's auras never reach Lua
local function AuraUnitList()
    local list, seen = { "player", "target" }, { player = true, target = true }
    local units = NS.DriverAura and NS.DriverAura.AURA_UNITS
    for u in pairs(units or {}) do
        if not seen[u] then
            seen[u] = true
            list[#list + 1] = u
        end
    end
    return list
end

-- An aura bar shows and hides with the engine's button: Hide when inactive
-- hands that button the bar's chrome, and a bar without it never hides. Only a
-- bar built inside an edit session keeps its own chrome and needs presence,
-- so the lanes' units are heard only while such a bar lives; the player
-- always, for the cost marks.
local function NeedsPresence(e)
    return not e.chromeOwned and not IsEditMode() and R(e.rec, "behavior", "hideWhenInactive") == true
end
Bars.NeedsPresence = NeedsPresence

local function OnUnitAura(_, unit, info)
    -- your auras can move a spell's cost: the cost marks follow, read plain
    -- next frame (the aura itself is never read)
    if unit == "player" then
        Events.Coalesce("adbars_costs", ResourceCostsMoved)
        Bars.WatchReturns(info)
    end
    ForEach("aura", function(e)
        local sub = e.auraSub
        if Bars.HasUnit(sub, unit) and NeedsPresence(e) then AuraPresenceSync(e) end
    end)
end

local auraUnitsWide = nil
function Bars.SyncAuraUnits()
    if not sharedArmed then return end
    local wide = false
    ForEach("aura", function(e) if NeedsPresence(e) then wide = true end end)
    if wide == auraUnitsWide then return end
    auraUnitsWide = wide
    Events.On("UNIT_AURA", "adbars", OnUnitAura, wide and AuraUnitList() or PLAYER)
end

-- Restyles every bar once (coalesced): a style pass paints each bar's own
-- colours, so what its power, health or count colours goes back on after it.
function Bars.RestyleAll()
    Events.Coalesce("adbars_media", function()
        ForEach(nil, function(e)
            ApplyStyle(e)
            if e.kind == "resource" then ResourceEnsure(e)
            elseif e.kind == "health" then HB.Ensure(e) end
            local K = Bars.KINDS[e.kind]
            if K and K.Refresh and not K.Styled then K.Refresh(e) end
        end)
    end)
end

-- A media addon can register a font name after a text asked for it. Each
-- such name is asked again on a timer, at every loading screen, when any addon
-- loads and when the media library registers a font; once one is known, every
-- bar and icon restyles. A restyle that misses again starts the tries over.
Bars.FONT_TRIES = { 0.5, 2, 5, 15, 30, 60 }
function Bars.FontMissed(what)
    local m = Bars.missedFonts
    if not m then
        m = {}
        Bars.missedFonts = m
        if Events and Events.On then
            Events.On("PLAYER_ENTERING_WORLD", "adfonts", Bars.FontRecheck)
            Events.On("ADDON_LOADED", "adfonts", Bars.FontRecheck)
        end
    end
    m[what] = true
    Bars.FontHookLSM()
    if not Bars.fontTry then
        Bars.fontTry = 1
        Bars.FontRetry()
    end
end

function Bars.FontHookLSM()
    if Bars.fontLSMHooked then return end
    local lsm = GetLSM()
    if not (lsm and lsm.RegisterCallback) then return end
    Bars.fontLSMHooked = true
    Bars.fontLSMOwner = {}
    lsm.RegisterCallback(Bars.fontLSMOwner, "LibSharedMedia_Registered", function(_, mediatype)
        if mediatype == "font" then Bars.FontRecheck() end
    end)
end

-- Every waiting name the media library knows now leaves the list; true when any did.
function Bars.FontRecheck()
    local m = Bars.missedFonts
    if not (m and next(m)) then return false end
    Bars.FontHookLSM()
    local lsm = GetLSM()
    local list = {}
    for what in pairs(m) do list[#list + 1] = what end
    local took = false
    for _, what in ipairs(list) do
        if lsm and lsm:Fetch("font", what, true) then
            m[what] = nil
            took = true
        end
    end
    if took then
        Bars.RestyleAll()
        if Store and Store.Dirty then Store.Dirty("style") end
    end
    return took
end

function Bars.FontRetry()
    local delay = Bars.FONT_TRIES[Bars.fontTry]
    if not (delay and C_Timer and C_Timer.After) then
        Bars.fontTry = nil
        return
    end
    C_Timer.After(delay, function()
        Bars.FontRecheck()
        if next(Bars.missedFonts) and Bars.fontTry < #Bars.FONT_TRIES then
            Bars.fontTry = Bars.fontTry + 1
            Bars.FontRetry()
        else
            Bars.fontTry = nil
        end
    end)
end

local function EnsureSharedEvents()
    if sharedArmed then return end
    sharedArmed = true

    -- Late media: a font from an addon that loads after us
    -- falls back to the default face on the first style pass, so every bar
    -- restyles once (coalesced) when LSM announces a font, statusbar or border.
    local lsm = GetLSM()
    if lsm and lsm.RegisterCallback and not lsmHooked then
        lsmHooked = true
        lsm.RegisterCallback(lsmOwner, "LibSharedMedia_Registered", function(_, mediatype)
            if mediatype ~= "font" and mediatype ~= "statusbar" and mediatype ~= "border" then return end
            Bars.RestyleAll()
        end)
    end

    Events.On("SPELL_UPDATE_COOLDOWN", "adbars", function(_, spellID, baseSpellID)
        -- a wand shot's own update carries only its lock: only the bars tracking
        -- the wand itself re-read (it is their cooldown)
        local dc = NS.DriverCooldown
        if dc and (dc.IsWandShot(spellID) or dc.IsWandShot(baseSpellID)) then
            Events.Coalesce("adbars_cdwand", function()
                ForEach("cooldown", function(e)
                    if dc.IsWandShot(SpellIDFor(e.rec)) then CooldownRefresh(e) end
                end)
            end)
            return
        end
        Events.Coalesce("adbars_cd", function() ForEach("cooldown", CooldownRefresh) end)
    end)
    Events.On("SPELL_UPDATE_CHARGES", "adbars", function()
        Events.Coalesce("adbars_charges", function()
            ForEach("cooldown", function(e) if e.isCharge then CooldownRefresh(e) end end)
        end)
    end)
    Events.On("SPELLS_CHANGED", "adbars", function()
        Events.Coalesce("adbars_spells", function()
            ForEach("cooldown", function(e)
                CooldownChargeState(e)
                CooldownRefresh(e)
            end)
            -- spell costs (cost ticks) follow ranks and talents
            ForEach("resource", LayoutTicks)
        end)
    end)
    Events.On("PLAYER_ENTERING_WORLD", "adbars", function()
        Events.Coalesce("adbars_all", function()
            ForEach(nil, function(e) Bars.Refresh(e.rec.id) end)
        end)
        -- a new aura bar's first draw, unseen (Bars.PrimeAura)
        ForEach("aura", function(e)
            if e.auraSub and e.auraSub.needsPrime then Bars.PrimeSoon(e) end
        end)
    end)
    -- the player's own casts are non-secret even in combat: the cooldown
    -- re-feed that SPELL_UPDATE_COOLDOWN misses inside a charge GCD (a timer
    -- bar's casts are its rules', Drivers\AD_DriverCustom.lua)
    Events.On("UNIT_SPELLCAST_SUCCEEDED", "adbars", function(_, unit, _, spellID)
        if unit ~= "player" then return end
        if NS.DriverCooldown then NS.DriverCooldown.NoteCast(spellID) end
        ForEach("cooldown", function(e)
            if SpellIDFor(e.rec) == spellID then CooldownRefresh(e) end
        end)
    end, PLAYER)
    -- the player for the cost marks; the aura lanes' units only while a bar
    -- needs presence (Bars.SyncAuraUnits)
    auraUnitsWide = nil
    Bars.SyncAuraUnits()
    -- Power events: each type rides exactly one of the two value events, so
    -- mana skips the fast-regen rate and energy misses no tick. The payload
    -- token filters before any work.
    Events.On("UNIT_POWER_FREQUENT", "adbars", function(_, unit, token)
        if unit ~= "player" then return end
        ForEach("stack", StackRefresh)
        ForEach("resource", function(e)
            if not ResourceIsFrequent(e) then return end
            local info = POWER_ALL[e.powerType]
            if token and info and info.token ~= token then return end
            ResourceRefresh(e)
            -- Target-bound combo points: the event can come a frame before
            -- GetComboPoints answers the new count, so read once more.
            if e.powerType == 4 and NS.IsForever == true then
                Events.Coalesce("adbars_cp_" .. tostring(e.rec.id), function()
                    if live[e.rec.id] == e then ResourceRefresh(e) end
                end)
            end
        end)
    end, PLAYER)
    SafeOn("UNIT_POWER_UPDATE", "adbars", function(_, unit, token)
        if unit ~= "player" then return end
        ForEach("resource", function(e)
            if ResourceIsFrequent(e) then return end
            local info = POWER_ALL[e.powerType]
            if token and info and info.token ~= token then return end
            ResourceRefresh(e)
        end)
    end, PLAYER)
    Events.On("UNIT_MAXPOWER", "adbars", function(_, unit)
        if unit ~= "player" then return end
        ForEach("stack", StackRefresh)
        ForEach("resource", function(e)
            e.lastMax = nil           -- force the range re-read
            ResourceRefresh(e)
        end)
    end, PLAYER)
    -- the displayed power changed (druid form, vehicle): re-resolve the type
    SafeOn("UNIT_DISPLAYPOWER", "adbars", function(_, unit)
        if unit ~= "player" then return end
        ForEach("resource", Bars.FormChanged)
    end, PLAYER)
    -- a shapeshift lands a moment before the new power's max is readable, so
    -- the form event gets one settle delay
    SafeOn("UPDATE_SHAPESHIFT_FORM", "adbars", function()
        if formPending then return end
        formPending = true
        C_Timer.After(0.1, function()
            formPending = false
            ForEach("resource", Bars.FormChanged)
        end)
    end)
    -- Classic combo points live on the target: a swap changes the count
    -- without a power event (own key; the aura target watch has its own).
    if NS.IsForever == true then
        Events.On("PLAYER_TARGET_CHANGED", "adbarsres", function()
            ForEach("resource", function(e)
                if e.powerType == 4 then ResourceRefresh(e) end
            end)
        end)
        -- The first point on a new mob moves the points there; with the count
        -- unchanged (1 left on the last mob) no power event fires, and
        -- COMBO_TARGET_CHANGED never does. Your cast fires before the count
        -- updates, so read a frame later, and again for a late server update.
        Events.On("UNIT_SPELLCAST_SUCCEEDED", "adbarsres", function(_, unit)
            if unit ~= "player" then return end
            ForEach("resource", function(e)
                if e.powerType ~= 4 then return end
                local function Reread()
                    if live[e.rec.id] == e then ResourceRefresh(e) end
                end
                Events.Coalesce("adbars_cp_" .. tostring(e.rec.id), Reread)
                C_Timer.After(Bars.COMBO_LATE, Reread)
            end)
        end, PLAYER)
    end
end

local function ReleaseSharedEvents()
    if not sharedArmed or next(live) then return end
    sharedArmed = false
    auraUnitsWide = nil
    Bars.DisarmCover()
    for _, ev in ipairs({
        "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "SPELLS_CHANGED",
        "PLAYER_ENTERING_WORLD", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_AURA",
        "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER",
        -- the probe-registered ones too (Events.Off is a no-op for an event
        -- that never registered, so the probe needs no mirror here)
        "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM",
    }) do
        Events.Off(ev, "adbars")
    end
    Events.Off("PLAYER_TARGET_CHANGED", "adbarsres")
    Events.Off("UNIT_SPELLCAST_SUCCEEDED", "adbarsres")
end

-- Engine seam

-- re-read the driver and repaint one bar
function Bars.Refresh(barId)
    local e = live[barId]
    if not e then return end
    local kind = e.rec.barKind
    if kind == "cooldown" then
        CooldownRefresh(e)
    elseif kind == "stack" then
        StackRefresh(e)
        ApplyVisibility(e)
    elseif kind == "resource" then
        -- A full refresh re-resolves the type and busts the setter memos;
        -- without it a resource bar would take the timer path and hide itself.
        if ResourceEnsure(e) and Bars.ResColor then Bars.ResColor.PowerMoved(e) end
    elseif kind == "health" then
        -- Same reason: without it a health bar would fall to the timer path.
        HB.Ensure(e)
    elseif kind == "swing" then
        SwingRefresh(e)
        if Bars.SwingOH then Bars.SwingOH.Refresh(e) end
    elseif kind == "aura" then
        if e.auraSub then
            AuraPresenceSync(e)
        else
            e.stateHidden = true
            ApplyVisibility(e)
        end
    elseif Bars.KINDS[kind] then
        local KR = Bars.KINDS[kind]
        if KR.Refresh then KR.Refresh(e) end
    else
        if not e.running then
            e.stateHidden = R(e.rec, "behavior", "hideWhenInactive") and true or false
        end
        ApplyVisibility(e)
    end
end

-- Shows key as one bar's section.field until it is cleared (key nil), then
-- restyles only that bar: a pick being tried costs no engine rebuild.
function Bars.PreviewTexture(id, section, field, key)
    local was = texPreview
    if key ~= nil and id then
        texPreview = { id = id, section = section, field = field, key = key }
    else
        texPreview = nil
    end
    local tid = id or (was and was.id)
    local e = tid and live[tid]
    if e and e.holder then Bars.EnsureBar(e.rec, e.holder) end
    -- a preview moved to another bar leaves the first one as it was
    local old = was and was.id ~= tid and live[was.id]
    if old and old.holder then Bars.EnsureBar(old.rec, old.holder) end
end

-- Called on every engine rebuild; the holder is already sized and placed.
function Bars.EnsureBar(rec, holder)
    if not (rec and holder) then return end
    local e = live[rec.id]

    -- A kind or mode change is a different bar: tear down first (aura too,
    -- since the engine widget slots differ per mode).
    if e and (e.kind ~= rec.barKind
        or ((rec.barKind == "cooldown" or rec.barKind == "aura" or rec.barKind == "timer")
            and e.mode ~= (rec.barMode or "duration"))) then
        Bars.Release(rec.id)
        e = nil
    end

    if not e then
        e = { rec = rec, holder = holder, kind = rec.barKind,
            mode = rec.barMode or "duration" }
        e.shell = BuildShell(holder)
        live[rec.id] = e
        if rec.barKind == "cooldown" then CooldownBuild(e) end
        local KB = Bars.KINDS[rec.barKind]
        if KB and KB.Build then KB.Build(e) end
        e.shell._adResize = function()
            local cur = live[rec.id]
            if not cur then return end
            Bars.EvenFill(cur)
            if cur.kind == "cooldown" and cur.mode == "stack" then
                LayoutSlots(cur)
            elseif cur.kind == "stack" then
                LayoutDividers(cur.shell, cur.rec, cur.segments or 1)
            elseif cur.kind == "resource" then
                LayoutPips(cur)
                PredictLayout(cur)
            elseif cur.kind == "health" then
                HB.Layout(cur)
            elseif cur.kind == "aura" then
                AuraLayoutAll(cur)
            elseif Bars.KINDS[cur.kind] and Bars.KINDS[cur.kind].Relayout then
                Bars.KINDS[cur.kind].Relayout(cur)
            end
            LayoutTicks(cur)
            if Bars.Glow then Bars.Glow.Relayout(cur) end
            if Bars.Triggers then Bars.Triggers.Relayout(cur) end
        end
        EnsureSharedEvents()
    end

    -- the record and holder can both be re-created between rebuilds
    e.rec = rec
    if e.holder ~= holder then
        e.holder = holder
        e.shell:SetParent(holder)
        e.shell:SetAllPoints(holder)
    end

    -- Rebuild the threshold curve before styling: with no curve the ticker
    -- stops here, so ApplyStyle writes the base colour.
    if rec.barKind == "cooldown" then
        e.curve, e.curveHash = BuildCooldownCurve(e)
        if not e.curve then StopColorTicker(e, false) end
    else
        e.curve, e.curveHash = nil, nil
    end
    -- The aura composition plan before styling too: ApplyStyle needs to know
    -- whether the base fill goes flat and which colour it carries.
    if rec.barKind == "aura" then AuraPlan(e) end

    ApplyStyle(e)

    if rec.barKind == "cooldown" then
        CooldownChargeState(e)
        CooldownRefresh(e)
    elseif rec.barKind == "stack" then
        e.segments = nil          -- force a divider rebuild at the new width
        StackRefresh(e)
        ApplyVisibility(e)
    elseif rec.barKind == "resource" then
        ResourceEnsure(e)
    elseif rec.barKind == "health" then
        HB.Ensure(e)
    elseif rec.barKind == "swing" then
        LayoutDividers(e.shell, rec, 1)
        -- Threshold colours: the shared GetTime fill loop reads plainThresh
        -- every tick, so a settings change shows on the next one.
        e.plainThresh = BuildPlainBands(rec)
        EnsureSwingEvents()
        if e.running then
            ApplyVisibility(e)
        else
            SwingIdle(e)
        end
    elseif rec.barKind == "aura" then
        -- The engine drives the fill and every colour layer. AuraBarEnsure
        -- retries each rebuild while the engine or creation is unavailable.
        AuraLayoutAll(e)
        if AuraBarEnsure(e) then
            AuraPresenceSync(e)
        else
            -- no engine (or deferred): styled shell, edit sessions only
            e.shell.fill:SetMinMaxValues(0, 1)
            e.shell.fill:SetValue(0)
            e.stateHidden = true
            ApplyVisibility(e)
        end
    elseif Bars.KINDS[rec.barKind] then
        local KE = Bars.KINDS[rec.barKind]
        if KE.Ensure then KE.Ensure(e) end
    else
        e.shell.fill:SetMinMaxValues(0, 1)
        if not e.running then
            e.shell.fill:SetValue(0)
            e.stateHidden = R(rec, "behavior", "hideWhenInactive") and true or false
        end
        LayoutDividers(e.shell, rec, 1)
        ApplyVisibility(e)
    end

    -- ticks last: every kind's unit (slots, max stacks, range) is known now
    LayoutTicks(e)

    -- stays hidden while Play on screen draws the preview on this frame
    e.shell:SetShown(Bars.screenRecId ~= rec.id)
    -- the glows last: every size (a pips row's too) and level is settled
    if Bars.Glow then Bars.Glow.Styled(e) end
    -- its triggers on another spell or an aura (Bars\AD_BarTriggers.lua)
    if Bars.Triggers then Bars.Triggers.Styled(e) end
    -- a resource bar's colour rules, on the settled fill (Bars\AD_ResColors.lua)
    if e.kind == "resource" and Bars.ResColor then Bars.ResColor.Styled(e) end
    if e.kind == "resource" and Bars.GameCount then Bars.GameCount.Styled(e) end
end

function Bars.EachLive(fn)
    for _, e in pairs(live) do fn(e) end
end

function Bars.Release(barId)
    local e = live[barId]
    if not e then return end
    if e.shell then
        if e.shell._adTint then e.shell._adTint:Hide() end
        e.shell.fill:SetScript("OnUpdate", nil)
        e.shell:Hide()
        e.shell:SetParent(UIParent)
        e.shell:ClearAllPoints()
        -- its pinned texts come home with it
        if NS.TextAnchor then NS.TextAnchor.Release(e.shell) end
    end
    local dcd = NS.Shadows
    if e.sCD then
        dcd.Scripts(e.sCD, nil)
        dcd.Clear(e.sCD)
    end
    if e.sCharge then
        dcd.Scripts(e.sCharge, nil)
        dcd.Clear(e.sCharge)
    end
    -- offscreen detectors are UIParent children: hide them with the entry
    if e.slotList then
        for _, s in pairs(e.slotList) do
            if s.detector then s.detector:Hide() end
        end
    end
    if e.predTex then e.predTex:Hide() end
    -- a hidden frame's animation keeps running
    if e.hpPulse then e.hpPulse.ag:Stop() end
    e.predCost, e.predGain, e.chText, e.chColor = nil, nil, nil, nil
    -- cost-icon detectors are UIParent children too
    if e.costIcons then
        for _, ci in ipairs(e.costIcons) do ci.det:Hide() ci.f:Hide() end
    end
    if e.pips then
        for _, p in ipairs(e.pips) do p.f:Hide() end
    end
    live[barId] = nil          -- out of `live` first: the aura release scans it
    Events.Coalesce("adbars_auraunits", function() Bars.SyncAuraUnits() end)
    AuraBarRelease(e)
    HB.Disarm()                -- the last health bar takes its events with it
    if e.kind == "resource" and Bars.ResPowers then Bars.ResPowers.Release(e) end
    if e.kind == "resource" and Bars.ManaRegen then Bars.ManaRegen.Release(e) end
    if e.kind == "resource" and Bars.Rest then Bars.Rest.Release(e) end
    local KX = Bars.KINDS[e.kind]
    if KX and KX.Release then KX.Release(e) end
    if e.kind == "swing" and Bars.SwingOH then Bars.SwingOH.Release(e) end
    if e.kind == "swing" and Bars.SwingClose then Bars.SwingClose.Release(e) end
    if e.kind == "swing" and Bars.SwingWindup then Bars.SwingWindup.Release(e) end
    if (e.kind == "swing" or e.kind == "timer") and Bars.Spark then Bars.Spark.Release(e) end
    if e.kind == "swing" and Bars.SwingRange then Bars.SwingRange.Release(e) end
    if e.kind == "health" and Bars.ClickUnit then Bars.ClickUnit.Release(e) end
    if e.kind == "swing" and Bars.SwingAbil then Bars.SwingAbil.Release(e) end
    if e.kind == "swing" and Bars.SwingColor then Bars.SwingColor.Release(e) end
    if Bars.Glow then Bars.Glow.Release(e) end
    if Bars.Triggers then Bars.Triggers.Release(e) end
    if e.kind == "resource" and Bars.ResColor then Bars.ResColor.Release(e) end
    if e.kind == "resource" and Bars.GameCount then Bars.GameCount.Release(e) end
    if e.kind == "cooldown" and Bars.StackUsable then Bars.StackUsable.Release(e) end
    ReleaseSharedEvents()
    ReleaseSwingEvents()
    ReleasePredictEvents()
end

-- test hook: start a timer bar by hand
function Bars.StartTimer(barId, seconds)
    local e = live[barId]
    if e and e.kind == "timer" then TimerStart(e, seconds) end
end

-- Editor preview: built by the live pipeline (BuildShell, ApplyStyle, the
-- layouts), then fed simulated plain values so every style setting shows while
-- the bar's states loop. A preview entry is never in `live`, so no game event,
-- coalesce key or Bars.Refresh reaches it. It gets its own _adResize, no
-- CooldownBuild shadows (their OnCooldownDone refreshes the live bar) and no
-- aura container (containers are never destroyed, and creation is refused
-- while auras are secret); an aura preview is the shell, coloured from the
-- plain value. Colours and texts come from the plain fraction, never
-- UnitPowerPercent or a duration object. Entries are cached per kind and mode
-- and re-pointed at the selected record; frames are never destroyed.
local PV = { cache = {}, screenCache = {}, mode = "loop", t = 0, acc = 0 }

-- the chips the pane offers for this bar: "static" and, where the bar has
-- states to play, "loop"
function Bars.PreviewModes(rec)
    local k, stack = rec.barKind, rec.barMode == "stack"
    local KP = Bars.KINDS[k]
    if KP and KP.PreviewModes then return KP.PreviewModes(rec) end
    if k == "health" then
        return { { key = "static", text = "Preview",
            tip = "The health preview: 65% health with incoming heals and shields, in your colours and texts." } }
    elseif k == "stack" then
        -- the legacy stack kind (dormant, not creatable): its styled look only
        return { { key = "static", text = "Preview", tip = "The bar's look." } }
    elseif k == "resource" then
        return {
            { key = "static", text = "Static", tip = "The bar at 60%, standing still." },
            { key = "loop", text = "Fill loop",
              tip = "The value runs from empty to full and back: threshold colours, pips and every text follow it." },
        }
    elseif k == "cooldown" and stack then
        return {
            { key = "static", text = "Full", tip = "Every charge ready." },
            { key = "loop", text = "Charge loop",
              tip = "Every charge spent, then each one recharges in turn: slot fills, recharge colour, count and countdown." },
        }
    elseif k == "cooldown" then
        return {
            { key = "static", text = "Ready", tip = "The ready look, with the Ready text when it is on." },
            { key = "loop", text = "Cooldown loop",
              tip = "Ready, then a short cooldown, then ready again: the fill, threshold colours and countdown text." },
        }
    elseif k == "aura" and stack then
        return {
            { key = "static", text = "Stacks", tip = "The aura at 3 stacks." },
            { key = "loop", text = "Stack loop",
              tip = "The stacks climb to the maximum and drop: stack colours, the max colour and the count." },
        }
    elseif k == "aura" then
        return {
            { key = "static", text = "Aura up", tip = "The aura with 60% of its duration left." },
            { key = "loop", text = "Aura loop",
              tip = "The aura counts down, drops off, and comes back: threshold colours and the duration text." },
        }
    elseif k == "swing" then
        local modes = {
            { key = "static", text = "Idle", tip = "The bar between swings." },
            { key = "loop", text = "Swing loop", tip = "Swing after swing at your weapon's speed." },
        }
        if Bars.SwingWindup and Bars.SwingWindup.On(rec) then
            modes[3] = { key = "wait", text = "Waiting on you",
                tip = "The reload is done but you are moving: the shot waits for you to stop." }
        end
        return modes
    elseif k == "timer" and stack then
        return {
            { key = "static", text = "Stacks", tip = "The bar at 3 stacks, or at its Max stacks when that is lower." },
            { key = "loop", text = "Stack loop",
              tip = "The stacks climb to Max stacks, then clear: the fill and the count." },
        }
    end
    return {
        { key = "static", text = "Idle", tip = "The bar with no timer running." },
        { key = "loop", text = "Timer loop", tip = "The timer runs out, rests, and starts again." },
    }
end

function Bars.PreviewTicking()
    return PV.e ~= nil and PV.mode == "loop" and PV.e.kind ~= "health" and PV.e.kind ~= "stack"
end

-- The power a resource preview shows: on an Automatic bar the one its States
-- table previews as (Bars\AD_ResColors.lua, CR.previewPower), else the bar's
-- own, as ResourceSyncType resolves it.
function PV.PowerAs(e)
    local CRm = Bars.ResColor
    local pt = CRm and CRm.ForPower(e.rec) and tonumber(CRm.previewPower) or nil
    if pt ~= nil then return pt end
    local d = e.rec.driver
    pt = d and d.powerType
    if pt == nil or pt < 0 then pt = UnitPowerType("player") end
    return pt
end

-- the plain maximum of a resource bar's power (the live cache, else a
-- plain read, else a sensible sample)
function PV.ResourceRange(e)
    local pt = e.powerType
    local m = pt and cachedMax[pt]
    if not m and pt and UnitPowerMax then
        local RP = Bars.ResPowers
        local v = RP and RP.Max(pt) or UnitPowerMax("player", pt)
        if v ~= nil and not (issecretvalue and issecretvalue(v)) and v > 0 then
            cachedMax[pt] = v      -- the same plain value ResourceRefresh keeps
            m = v
        end
    end
    return m or (Bars.ResPowers and Bars.ResPowers.FallbackMax(pt)) or ((pt == 4) and 5 or 100)
end

-- the swing length a preview runs: the hand's plain speed, else 2.6 s
function PV.SwingLen(rec)
    local st = (rec.driver and rec.driver.swingType) or 0
    local v
    if st == 2 then
        v = UnitRangedDamage and UnitRangedDamage("player")
    elseif UnitAttackSpeed then
        local mh, oh = UnitAttackSpeed("player")
        v = (st == 1) and oh or mh
    end
    if v ~= nil and not (issecretvalue and issecretvalue(v)) and type(v) == "number" and v > 0 then
        return v
    end
    return 2.6
end

-- a preview length in seconds for duration kinds: the bar's own reference,
-- kept short enough to watch
function PV.Length(e)
    local rec, v = e.rec, nil
    if e.kind == "cooldown" then
        v = CooldownRefSeconds(e)
    elseif e.kind == "aura" then
        v = R(rec, "thresholds", "threshRef")
    elseif e.kind == "timer" then
        v = tonumber(rec.driver and rec.driver.duration)
    end
    v = tonumber(v) or 8
    if v < 3 then v = 3 elseif v > 12 then v = 12 end
    return v
end

-- the countdown as the live text would read it (plain math: the preview's
-- own clock). The aura engine's stock text adds " s"; decimals, M:SS or
-- colour bands switch it to the shared formatter's bare numbers.
function PV.DurText(e, remaining)
    if remaining <= 0 then return "" end
    local rec = e.rec
    local decOn = R(rec, "text", "durDecimalsEnabled") == true
    local decTo = R(rec, "text", "durDecimalThreshold") or 10
    local abbrev = R(rec, "text", "durAbbrev") or 0
    local down = BarRounding(rec) == "down"
    if decOn or abbrev > 60 or TextBands(e) ~= nil then
        return NS.Factory.FormatCountdown(remaining, decOn and decTo or 0, abbrev, down)
    end
    local s = down and math.floor(remaining) or math.ceil(remaining)
    return tostring(s) .. " s"
end

-- the duration band colour a plain remaining fraction falls in (the timer
-- rule: the smallest band the value fits under wins)
function PV.DurationColor(e, frac, ref)
    local bands = DurationBands(e.rec, ref)
    if bands then
        for _, b in ipairs(bands) do
            if frac <= b.f then return b.color, true, b.text end
        end
    end
    return { BarColorOf(e.rec) }, false
end

-- the stack colour a plain count shows (flip: the highest band reached;
-- the max colour on top at the maximum); second: whether a stack step holds
function PV.StackColor(e, count, M, half)
    local c, lap = Bars.StackFlipColor(e.rec, count, M, half)
    return c or { BarColorOf(e.rec) }, c ~= nil, lap
end

-- the cooldown parts a preview needs: the text-only Cooldown and the slot
-- host, never the dual shadows (they refresh the live bar by id)
function PV.CooldownParts(e)
    local shell = e.shell
    if not e.slotHost then
        e.slotHost = CreateFrame("Frame", nil, shell)
        e.slotHost:SetAllPoints(shell.fill)
        e.slotHost:SetFrameLevel(shell.fill:GetFrameLevel() + 1)
        e.slotList = {}
    end
    if not e.durCD then
        local dcd = CreateFrame("Cooldown", nil, shell.overlay, "CooldownFrameTemplate")
        dcd:SetAllPoints(shell.overlay)
        dcd:SetDrawSwipe(false)
        dcd:SetDrawEdge(false)
        dcd:SetDrawBling(false)
        dcd:SetHideCountdownNumbers(false)
        -- As on the live bar: the widget only draws numbers for a total
        -- duration above its minimum, and 0 shows every cooldown.
        if dcd.SetMinimumCountdownDuration then dcd:SetMinimumCountdownDuration(0) end
        dcd:EnableMouse(false)
        dcd:Show()
        e.durCD = dcd
    end
end

-- the size-dependent layouts, closed over the preview entry
function PV.Relayout(e)
    if e.kind == "cooldown" and e.mode == "stack" then
        LayoutSlots(e)
    elseif e.kind == "resource" then
        LayoutPips(e)
    elseif e.kind == "health" then
        HB.Layout(e)
    elseif e.kind == "aura" or e.kind == "timer" or e.kind == "swing" then
        LayoutDividers(e.shell, e.rec, 1)
        -- a custom or aura stack bar's cells, or none
        if e.kind == "timer" or e.kind == "aura" then LayoutPips(e) end
    elseif Bars.KINDS[e.kind] and Bars.KINDS[e.kind].Relayout then
        Bars.KINDS[e.kind].Relayout(e)
    end
    LayoutTicks(e)
end

-- Painting one moment, per kind

function PV.PaintResource(e, cur)
    local shell, rec = e.shell, e.rec
    local range = PV.ResourceRange(e)
    if e.lastMax ~= range then
        e.lastMax = range
        shell.fill:SetMinMaxValues(0, (Bars.ResCells and Bars.ResCells.FillRange(e, range)) or range)
        LayoutPips(e)
        LayoutTicks(e)
    end
    local r, g, b, a = PowerColorOf(rec, e.powerType)
    -- the States rows on the sample, and the row the table has open
    -- (Bars\AD_ResColors.lua)
    e.pvShare = (range > 0) and (cur / range) or nil
    local rc = Bars.ResColor and e.crRows and Bars.ResColor.Pick(e)
    if rc then r, g, b, a = rc[1], rc[2], rc[3], rc[4] or 1 end
    if e.crEnds then Bars.ResColor.PaintEnds(e) end
    -- as live: the pips paint from this cache, alpha included
    e.cr, e.cg, e.cb, e.ca = r, g, b, a
    shell.fill:SetStatusBarColor(r, g, b, a or 1)
    if e.pipsOn then
        PaintPips(e)
        for i = 1, e.pipCount or 0 do
            local p = e.pips[i]
            if p then p.litBar:SetValue(cur) end
        end
    else
        shell.fill:SetValue(cur)
    end
    -- as live: second laps, charged marks, and a sample recharge on the next point
    if Bars.ResCells then Bars.ResCells.PreviewPaint(e, cur) end
    -- a preview's cost icons read as affordable (their detectors stay idle);
    -- an item's follows the sample, a grey one (not ready) stays grey
    for i = 1, e.costIconCount or 0 do
        local ci = e.costIcons and e.costIcons[i]
        if ci and ci.row then Bars.FeedCostIcon(e, ci) elseif ci and not ci.off then ci.lit:SetAlpha(1) end
    end
    -- as live: a row's text colour, else the fill's with "Texts take the bar's color"
    local tinted = R(rec, "rescolors", "resTextFill") == true
    local ta = 1
    local t = e.crText
    if t then
        tinted = true
        r, g, b, ta = t[1], t[2], t[3], t[4] or 1
    end
    local count = R(rec, "text", "resCount") or 1
    for _, run in ipairs(RES_RUNS) do
        local fs = shell.texts[run.key]
        if fs and run.n <= count then
            local fmt = R(rec, "text", run.fmt) or "value"
            local s
            if fmt == "none" then s = ""
            elseif fmt == "abbreviated" and AbbreviateNumbers then s = AbbreviateNumbers(cur)
            elseif fmt == "percent" then s = string.format("%d%%", math.floor(cur / range * 100 + 0.5))
            elseif fmt == "pctnum" then s = string.format("%d", math.floor(cur / range * 100 + 0.5))
            elseif fmt == "valuemax" then s = string.format("%d / %d", cur, range)
            else s = tostring(cur) end
            SetRunText(shell, run.key, s)
            if tinted then
                fs:SetTextColor(r, g, b, ta or 1)
            else
                local c = R(rec, "text", TEXT_DEF_BY_KEY[run.key].colour) or { 0.95, 0.97, 1, 1 }
                fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            end
        end
    end
end

function PV.PaintHealth(e)
    local unit = HB.Unit(e)
    e.hpUnit, e.hpPreview = unit, true
    e.shell:SetAlpha(1)
    HB.PaintBase(e, unit, true)
    HB.Name(e, unit, true)
    HB.Values(e, true)
end

-- a cooldown's continuous fill at `remaining` of `len` (0 = ready)
function PV.PaintCooldown(e, remaining, len, started)
    local shell, rec = e.shell, e.rec
    local mode = R(rec, "fill", "fillMode") or "drain"
    local solid = mode == "solid"
    local readyFS = shell.texts.ready
    if remaining <= 0 then
        shell.fill:SetMinMaxValues(0, 1)
        shell.fill:SetValue((solid or R(rec, "fill", "idleEmpty") == true) and 0 or 1)
        shell.fill:SetStatusBarColor(BarColorOf(rec))
        if e.durCD then e.durCD:Clear() end
        if readyFS and readyFS:IsShown() then readyFS:SetText(Bars.ReadyWords(e, rec)) end
        return
    end
    if solid then
        shell.fill:SetMinMaxValues(0, 1)
        shell.fill:SetValue(1)
    else
        shell.fill:SetMinMaxValues(0, len)
        shell.fill:SetValue(mode == "drain" and remaining or (len - remaining))
    end
    if e.curve then
        local col = e.curve:Evaluate(remaining / len)
        if col then shell.fill:SetStatusBarColor(col:GetRGBA()) end
    else
        shell.fill:SetStatusBarColor(BarColorOf(rec))
    end
    -- plain numbers on our own Cooldown widget: the countdown renders C-side
    -- with the bar's formatter, exactly as live (nothing here is secret)
    if started and e.durCD then e.durCD:SetCooldown(started, len) end
    if readyFS and readyFS:IsShown() then readyFS:SetText("") end
end

-- the charge slots with `count` full and the next one `p` of the way back
function PV.PaintCharges(e, count, p, rechargeStart, len)
    local rec = e.rec
    local n = e.slots or 1
    local fullOn = R(rec, "segments", "fullColorEnabled") == true
    local fc = fullOn and (R(rec, "segments", "fullColor") or { 0.482, 0.847, 0.561, 1 })
    local each = not fc and Bars.ChargeColors(rec) or nil
    local br, bg2, bb, ba = BarColorOf(rec)
    ReassertBaseColors(e)
    if e.chargeBox then e.chargeBox.bar:SetValue(count) end
    for i = 1, n do
        local s = e.slotList[i]
        if s then
            s.full:SetValue(count)
            local c1 = fc or (each and each[i])
            if c1 then s.full:SetStatusBarColor(c1[1], c1[2], c1[3], c1[4] or 1)
            else s.full:SetStatusBarColor(br, bg2, bb, ba) end
            -- the cascade, plain: every slot up to the recharging one shows
            local a = (i <= count + 1) and 1 or 0
            s.recharge:SetAlpha(a)
            s.full:SetAlpha(a)
            s.recharge:SetMinMaxValues(0, 1)
            s.recharge:SetValue((i == count + 1) and p or 0)
            if i == count + 1 and e.curve and p > 0 then
                local col = e.curve:Evaluate(1 - p)
                if col then s.recharge:GetStatusBarTexture():SetVertexColor(col:GetRGBA()) end
            end
        end
    end
    SetRunText(e.shell, "stk", StackCount(rec, count))
    -- started once per charge (rechargeStart); the ticks after it let it run
    if e.durCD then
        if count >= n then e.durCD:Clear()
        elseif rechargeStart then e.durCD:SetCooldown(rechargeStart, len) end
        if Bars.Ring and (count >= n or rechargeStart) then
            Bars.Ring.FeedCountdowns(e, nil, count < n and rechargeStart or nil, len)
        end
    end
end

-- an aura at `remaining` of `len` (duration) or `count` of `M` (stack)
function PV.PaintAuraDuration(e, remaining, len)
    local shell, rec = e.shell, e.rec
    local drain = (R(rec, "fill", "fillMode") or "drain") == "drain"
    shell.fill:SetMinMaxValues(0, len)
    shell.fill:SetValue(remaining <= 0 and 0 or (drain and remaining or (len - remaining)))
    local col, hit, txt = PV.DurationColor(e, remaining / len, len)
    local fc = (hit and not Bars.TimeFillOn(rec)) and { BarColorOf(rec) } or col
    shell.fill:SetStatusBarColor(fc[1], fc[2], fc[3], fc[4] or 1)
    SetRunText(shell, "dur", PV.DurText(e, remaining))
    SetRunText(shell, "stk", remaining > 0 and StackCount(rec, 2) or "")
    local fs = shell.texts.dur
    if fs then
        local tc = (hit and R(rec, "thresholds", "threshText") == true) and txt
            or (R(rec, "text", "durColor") or { 0.95, 0.97, 1, 1 })
        fs:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
    end
end

-- a custom bar in stack mode, as CU.PaintBar draws it live: the fill to Max
-- stacks in the bar's colour, the count, and its timer's time left.
-- restart: true = a new stack starts it over, false = none shows, nil = it runs on
function PV.PaintTimerStack(e, count, M, restart)
    local shell, rec = e.shell, e.rec
    local half = Bars.FoldHalf(rec, M)
    shell.fill:SetMinMaxValues(0, half or M)
    -- cells light one by one; the bar's own fill stays empty under them
    shell.fill:SetValue((e.pipsOn or e.ringCells) and 0 or count)
    if e.pipsOn then FeedCells(e, count) end
    if e.ringCells then Bars.Ring.Feed(e, count) end
    local col, _, lap = PV.StackColor(e, count, M, half)
    shell.fill:SetStatusBarColor(col[1], col[2], col[3], col[4] or 1)
    Bars.LapBar(e, half, count, lap)
    SetRunText(shell, "dur", "")
    SetRunText(shell, "stk", StackCount(rec, count))
    Bars.PaintStackText(e, count, M)
    if not e.durCD then return end
    if restart == true and count > 0 then
        e.durCD:SetCooldown(GetTime(), e.pvLen or 8)
    elseif restart == false or count == 0 then
        e.durCD:Clear()
    end
end

-- remaining / len: the preview's own time left; a time band it is under wins
-- over the stack colour (Stacks above: only while no stack step holds) unless
-- Fill color is off, as the live bar draws it; the duration text follows the
-- steps with Text color
function PV.PaintAuraStack(e, count, M, remaining, len)
    local shell, rec = e.shell, e.rec
    local half = Bars.FoldHalf(rec, M)
    shell.fill:SetMinMaxValues(0, half or M)
    -- segmented: the cells light one by one, the one fill stays empty under them
    shell.fill:SetValue((e.pipsOn or e.ringRuns) and 0 or count)
    if e.pipsOn then
        PaintPips(e)
        FeedCells(e, count)
    end
    local col, held, lap = PV.StackColor(e, count, M, half)
    local tint, above
    if remaining and len and len > 0 then
        local tc, hit, txt = PV.DurationColor(e, remaining / len, len)
        if hit and Bars.TimeFillOn(rec) then
            -- a time colour covers both laps; under the stacks' own it stays below the second
            tint, above = tc, Bars.StacksAbove(rec)
            if not (held and above) then col = tc end
            if lap and not above then lap = tc end
        end
        SetRunText(shell, "dur", PV.DurText(e, remaining))
        local fs = shell.texts.dur
        if fs then
            local c = (hit and R(rec, "thresholds", "threshText") == true) and txt
                or (R(rec, "text", "durColor") or { 0.95, 0.97, 1, 1 })
            fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        end
    end
    shell.fill:SetStatusBarColor(col[1], col[2], col[3], col[4] or 1)
    if e.ringRuns then Bars.Ring.Feed(e, count, tint, above) end
    Bars.LapBar(e, half, count, lap)
    SetRunText(shell, "stk", StackCount(rec, count))
    Bars.PaintStackText(e, count, M)
end

-- The current moment of the current mode

-- a triangle wave 0..1..0 over `period` seconds
function PV.Tri(t, period)
    local x = (t % period) / period
    return (x < 0.5) and (x * 2) or (2 - x * 2)
end

function PV.Apply(e, fresh)
    local rec, loop, t = e.rec, PV.mode == "loop", PV.t
    local kind = e.kind
    if kind == "health" then
        PV.PaintHealth(e)
    elseif kind == "resource" then
        local range = PV.ResourceRange(e)
        local cur
        if loop then
            local f = PV.Tri(t, 4)
            cur = math.floor(f * range + 0.5)
        else
            cur = math.floor(range * 0.6 + 0.5)
        end
        PV.PaintResource(e, cur)
    elseif kind == "cooldown" and e.mode == "stack" then
        local n = e.slots or 1
        local len = e.pvLen or 8
        if not loop then
            PV.PaintCharges(e, n, 0, nil, len)
        else
            -- spend everything, recharge one slot at a time, hold full
            local cycle = n * len + 1.5
            local x = t % cycle
            local count = math.min(n, math.floor(x / len))
            local p = (count < n) and ((x - count * len) / len) or 0
            local start = (count < n) and (GetTime() - (x - count * len)) or nil
            if fresh or count ~= e.pvCount then
                e.pvCount = count
                PV.PaintCharges(e, count, p, start, len)
            else
                PV.PaintCharges(e, count, p, nil, len)
            end
        end
    elseif kind == "cooldown" then
        local len = e.pvLen or 8
        if not loop then
            PV.PaintCooldown(e, 0, len)
        else
            local cycle = len + 1.5
            local x = t % cycle
            if x < 1.5 then
                e.pvCdOn = nil
                PV.PaintCooldown(e, 0, len)
            else
                local elapsed = x - 1.5
                local started
                if fresh or not e.pvCdOn then
                    e.pvCdOn = true
                    started = GetTime() - elapsed
                end
                PV.PaintCooldown(e, len - elapsed, len, started)
            end
        end
    elseif kind == "aura" and e.mode == "stack" then
        local M = e.pvM or 5
        local count
        if loop then
            local step = 0.5
            local cycle = (M + 1) * step + 1
            local x = t % cycle
            count = math.min(M, math.floor(x / step))
        else
            count = math.min(3, M)
        end
        local len = e.pvLen or 8
        PV.PaintAuraStack(e, count, M, loop and (len - t % len) or len, len)
    elseif kind == "aura" then
        local len = e.pvLen or 8
        if loop then
            local x = t % (len + 1)
            PV.PaintAuraDuration(e, (x < len) and (len - x) or 0, len)
        else
            PV.PaintAuraDuration(e, len * 0.6, len)
        end
    elseif kind == "timer" and e.mode == "stack" then
        local M = e.pvM or 5
        local count
        if loop then
            local step = 0.5
            local x = t % ((M + 1) * step + 1)
            count = math.min(M, math.floor(x / step))
        else
            count = math.min(3, M)
        end
        -- a new stack restarts the time left; a still frame has no clock
        local restart = false
        if loop then
            restart = nil
            if fresh or count > (e.pvCount or 0) then restart = true end
            e.pvCount = count
        end
        PV.PaintTimerStack(e, count, M, restart)
    elseif kind == "swing" or kind == "timer" then
        -- the live GetTime loop itself (RunTimedFill); the tick restarts it
        if not loop then
            e.shell.fill:SetScript("OnUpdate", nil)
            if kind == "swing" then SwingIdle(e) else TimerStop(e) end
            -- a ranged bar's windup held while moving (Bars\AD_SwingWindup.lua)
            if kind == "swing" and PV.mode == "wait" and Bars.SwingWindup then Bars.SwingWindup.PreviewWait(e) end
        elseif fresh or not (e.running or e.pvRestartAt) then
            PV.RunTimed(e)
        end
        if kind == "swing" and Bars.SwingOH then Bars.SwingOH.Preview(e, loop, fresh) end
    elseif Bars.KINDS[kind] and Bars.KINDS[kind].PreviewApply then
        Bars.KINDS[kind].PreviewApply(e, loop, t, fresh)
    end
end

function PV.RunTimed(e)
    e.pvRestartAt = nil
    local len = (e.kind == "swing") and e.swingLen or (e.pvLen or 8)
    RunTimedFill(e, len, function(done)
        if done.kind == "swing" then SwingIdle(done) else TimerStop(done) end
        done.pvRestartAt = GetTime() + ((done.kind == "swing") and 0.35 or 0.8)
    end)
end

-- The API the options pane drives

-- (re)build the preview for `rec` on `holder` and paint the current moment.
-- Called on every pane refresh (settings changes arrive coalesced).
function Bars.PreviewBuild(rec, holder)
    return PV.Build(rec, holder, false)
end

-- screen = the Play on screen copy, drawn on the real bar's own frame: that
-- frame's size and opacity stay the live bar's, and it needs no pixel ref.
function PV.Build(rec, holder, screen)
    if not (rec and holder) then return nil end
    local mode = rec.barMode or "duration"
    local key = tostring(rec.barKind) .. ":" .. mode
    local cache = screen and PV.screenCache or PV.cache
    local e = cache[key]
    local cur = PV.e
    if screen then cur = PV.se end
    if cur and cur ~= e then
        if screen then
            PV.se = nil
            PV.Park(cur)
        else
            Bars.PreviewRelease()
        end
    end
    if not screen then
        local LE = NS.LayoutEngine
        holder._adPxRef = (LE and LE.GetBarFrame and LE.GetBarFrame(rec.id)) or UIParent
        -- the holder's size, the way the engine's PlaceBar sets it (scale
        -- multiplies width / height, never SetScale - the pane owns SetScale)
        local w = R(rec, "size", "width") or 220
        local h = R(rec, "size", "height") or 16
        local sc = R(rec, "size", "scale") or 1
        local px = Px(holder)
        local function Snap(v) return math.max(px, math.floor(v / px + 0.5) * px) end
        holder:SetSize(Snap(math.max(1, w * sc)), Snap(math.max(1, h * sc)))
    end
    if not e then
        e = { holder = holder, kind = rec.barKind, mode = mode, isPreview = true }
        e.shell = BuildShell(holder)
        if e.kind == "cooldown" then PV.CooldownParts(e) end
        -- a kind in its own file builds its widgets on the preview entry too
        local KB = Bars.KINDS[e.kind]
        if KB and KB.Build then KB.Build(e) end
        e.shell._adResize = function()
            if PV.e == e or PV.se == e then
                Bars.EvenFill(e)
                PV.Relayout(e)
            end
        end
        cache[key] = e
    end
    local newRec = e.rec ~= rec
    e.rec, e.holder = rec, holder
    if e.shell:GetParent() ~= holder then
        e.shell:SetParent(holder)
        e.shell:ClearAllPoints()
        e.shell:SetAllPoints(holder)
    end
    e.shell._adPxRef = (not screen) and holder._adPxRef or nil
    if newRec then
        e.lastMax, e.cr, e.cg, e.cb, e.segments = nil, nil, nil, nil, nil
        e.pvCount, e.pvCdOn, e.running = nil, nil, nil
    end
    -- The game's countdown keeps the font size it had when its cooldown last
    -- started, so after a zoom the countdown restarts at the same moment.
    local es = holder:GetEffectiveScale()
    if e.pvScale ~= es then
        e.pvScale = es
        e.pvCdOn, e.pvCount = nil, nil
        if e.durCD then e.durCD._adFontName = nil end
        for i = 1, e.ringTextN or 0 do e.ringTexts[i].cd._adFontName = nil end
    end
    if screen then PV.se = e else PV.e = e end
    -- the recipes styling reads, as EnsureBar builds them (no aura plan: the
    -- preview's base fill keeps its texture and carries the band colours)
    if e.kind == "cooldown" then
        e.curve, e.curveHash = BuildCooldownCurve(e)
    else
        e.curve, e.curveHash = nil, nil
    end
    if e.kind == "resource" then
        ResourceSyncType(e)
        -- the power picked to preview as: its range, colour and States rows
        local pt = PV.PowerAs(e)
        if pt ~= nil and pt ~= e.powerType then e.powerType, e.cr, e.cg, e.cb = pt, nil, nil, nil end
        e.lastMax = nil
    end
    if e.kind == "swing" then e.swingLen = PV.SwingLen(rec) end
    if e.kind == "swing" or e.kind == "timer" then e.plainThresh = BuildPlainBands(rec) end
    -- the loop's length and an aura's maximum, read once per build (the
    -- loop paints 30 times a second and must not re-ask the game)
    e.pvLen = PV.Length(e)
    e.pvM = (e.kind == "aura" and e.mode == "stack") and math.max(1, AuraMaxStacks(rec)) or nil
    -- a custom bar's Max stacks, else a sample five
    if e.kind == "timer" and e.mode == "stack" then
        local cap = tonumber(rec.driver and rec.driver.maxStacks)
        e.pvM = (cap and cap >= 1) and math.floor(cap) or 5
        e.cellCount = e.pvM
    end
    ApplyStyle(e)
    -- the live aura sheen rides the engine fill; the preview uses the shell's
    if e.kind == "aura" then
        e.shell.sheen:SetShown(R(rec, "fill", "useGradient") ~= false and not e.ring and not e.pipsOn)
    end
    if e.kind == "cooldown" then
        CooldownChargeState(e)
    elseif e.kind == "health" then
        HB.BuildBands(e)
        HB.StyleOverlays(e)
    elseif Bars.KINDS[e.kind] and Bars.KINDS[e.kind].PreviewBuild then
        Bars.KINDS[e.kind].PreviewBuild(e)
    end
    e.stateHidden = false
    if not screen then ApplyVisibility(e) end
    PV.Relayout(e)
    e.shell:Show()
    -- a resource bar's colour rules: the preview wears the first one's colour
    if e.kind == "resource" and Bars.ResColor then Bars.ResColor.Styled(e) end
    PV.Apply(e, newRec)
    -- the bar glows, while their sub-tab is open (Bars\AD_BarGlow.lua)
    if Bars.Glow then Bars.Glow.Preview(e) end
    return e
end

-- "static", "loop" or "wait" (a ranged swing bar's windup held): the loop
-- clock starts over
function Bars.PreviewSetMode(mode)
    PV.mode = (mode == "static" or mode == "wait") and mode or "loop"
    PV.t, PV.acc = 0, 0
    for _, e in pairs({ pane = PV.e, screen = PV.se }) do
        e.pvCount, e.pvCdOn, e.pvRestartAt = nil, nil, nil
        e.shell.fill:SetScript("OnUpdate", nil)
        e.running = nil
        PV.Apply(e, true)
    end
end

function Bars.PreviewMode() return PV.mode end

-- A resource bar's States table opened another row: the preview wears it now,
-- its glow too (Bars\AD_ResColors.lua, CR.previewSel). Another power to
-- preview as (CR.previewPower) builds it again for that power.
function Bars.PreviewRepaint()
    for _, e in pairs({ pane = PV.e, screen = PV.se }) do
        if e.kind == "resource" then
            local pt = PV.PowerAs(e)
            if pt ~= nil and pt ~= e.powerType and e.rec and e.holder then
                PV.Build(e.rec, e.holder, e == PV.se)
            else
                PV.Apply(e, false)
                if Bars.Glow then Bars.Glow.Preview(e) end
            end
        end
    end
end

-- the pane's OnUpdate while a loop runs: ~30 paints a second, and the
-- swing / timer loops restart after their rest. The Play on screen copy
-- runs on the same clock.
function Bars.PreviewTick(elapsed)
    if not PV.e or PV.mode ~= "loop" then return end
    PV.t = PV.t + (elapsed or 0)
    PV.acc = PV.acc + (elapsed or 0)
    local paint = PV.acc >= 0.033
    if paint then PV.acc = 0 end
    PV.TickOne(PV.e, paint)
    PV.TickOne(PV.se, paint)
end

function PV.TickOne(e, paint)
    if not e then return end
    if e.kind == "swing" or (e.kind == "timer" and e.mode ~= "stack") then
        if not e.running and e.pvRestartAt and GetTime() >= e.pvRestartAt then PV.RunTimed(e) end
        -- the off-hand track keeps its own clock, half a swing behind
        if e.kind == "swing" and Bars.SwingOH then Bars.SwingOH.Preview(e, true, false) end
    elseif paint then
        PV.Apply(e, false)
    end
end

-- stops an entry's loops and hides it; its frames stay cached
function PV.Park(e)
    e.shell.fill:SetScript("OnUpdate", nil)
    e.running, e.pvRestartAt = nil, nil
    if e.durCD then e.durCD:Clear() end
    if Bars.Ring then Bars.Ring.FeedCountdowns(e) end
    e.shell:Hide()
    -- UIParent children (slot and cost detectors) hide with the entry
    for _, s in pairs(e.slotList or {}) do if s.detector then s.detector:Hide() end end
    for _, ci in ipairs(e.costIcons or {}) do ci.det:Hide() ci.f:Hide() end
    if Bars.Glow then Bars.Glow.PreviewPark(e) end
end

function Bars.PreviewRelease()
    local e = PV.e
    if not e then return end
    PV.e = nil
    PV.Park(e)
end

-- Play on screen: the preview loop on the bar's real frame, in its real place
-- and size. The live shell hides meanwhile; EnsureBar keeps it hidden.
function Bars.PreviewScreenStart(rec)
    local LE = NS.LayoutEngine
    local f = rec and LE and LE.GetBarFrame and LE.GetBarFrame(rec.id)
    if not f then return false end
    if Bars.screenRecId and Bars.screenRecId ~= rec.id then Bars.PreviewScreenStop() end
    Bars.screenRecId = rec.id
    local le = live[rec.id]
    if le then
        le.shell:Hide()
        if Bars.Glow then Bars.Glow.Visible(le) end
        if Bars.ResColor and le.kind == "resource" then Bars.ResColor.Visible(le) end
        if Bars.Triggers then Bars.Triggers.Visible(le) end
    end
    PV.Build(rec, f, true)
    return true
end

function Bars.PreviewScreenStop()
    local id = Bars.screenRecId
    Bars.screenRecId = nil
    local e = PV.se
    if e then
        PV.se = nil
        PV.Park(e)
    end
    local le = id and live[id]
    if le then
        le.shell:Show()
        if Bars.Glow then Bars.Glow.Visible(le) end
        if Bars.ResColor and le.kind == "resource" then Bars.ResColor.Visible(le) end
        if Bars.Triggers then Bars.Triggers.Visible(le) end
    end
end

-- with an id: whether that bar is playing on screen
function Bars.PreviewScreenOn(id)
    return Bars.screenRecId ~= nil and (id == nil or Bars.screenRecId == id)
end

-- offline harness access
Bars._PV = PV

-- /adbars diag: what the timer path finds on this client, so a missing engine
-- piece shows directly. The addon never prints unprompted; these prints answer
-- the typed command, and no print belongs anywhere else.
SLASH_ADBARS1 = "/adbars"
SlashCmdList.ADBARS = function(msg)
    if msg ~= "diag" then
        print("|cff3fc9f2Arc Auras bars:|r /adbars diag - print the timer-path diagnosis")
        return
    end
    local count, fill = 0, nil
    for _, e in pairs(live) do
        count = count + 1
        if e.kind == "cooldown" and not fill then fill = e.shell.fill end
    end
    print("|cff3fc9f2Arc Auras bars diag|r")
    print("  live bars: " .. count)
    print("  HAS_TIMER_API: " .. tostring(HAS_TIMER_API))
    print("  interp smooth/none: " .. tostring(INTERP_SMOOTH) .. " / " .. tostring(INTERP_NONE))
    print("  dir remain/elapsed: " .. tostring(DIR_REMAIN) .. " / " .. tostring(DIR_ELAPSED))
    print("  fill:SetTimerDuration: " .. tostring(fill ~= nil and fill.SetTimerDuration ~= nil))
    print("  C_Spell.GetSpellCooldownDuration: " .. tostring(C_Spell.GetSpellCooldownDuration ~= nil))
    print("  GetSpellBaseCooldown (legacy global): " .. tostring(GetSpellBaseCooldown ~= nil))
    -- The health bars' client pieces: the heal calculator, the boolean-to-alpha
    -- and -colour sinks, the percent scale curve.
    print("  health: calculator=" .. tostring(CreateUnitHealPredictionCalculator ~= nil)
        .. " detailed=" .. tostring(UnitGetDetailedHealPrediction ~= nil)
        .. " alphaFromBool=" .. tostring(UIParent.SetAlphaFromBoolean ~= nil)
        .. " scaleTo100=" .. tostring(CurveConstants ~= nil and CurveConstants.ScaleTo100 ~= nil))
    for _, e in pairs(live) do
        if e.kind == "cooldown" then
            print(("  %s [%s] m=%s c=%s fallback=%s curveTick=%s cdRef=%s taught=%s"):format(
                tostring(e.rec.name), tostring(e.mode),
                tostring(e.sCD ~= nil and NS.Shadows.Shown(e.sCD)),
                tostring(e.sCharge ~= nil and NS.Shadows.Shown(e.sCharge)),
                tostring(e.fbRunning or false), tostring(e.colorTicking or false),
                tostring(CooldownRefSeconds(e)), tostring(e.cdLenPlain)))
        elseif e.kind == "aura" then
            -- every value through S(): a secret must never reach tostring
            local function S(v)
                if issecretvalue and issecretvalue(v) then return "<secret>" end
                return tostring(v)
            end
            local d = e.rec.driver or {}
            local sub = e.auraSub
            local s1 = sub and sub.slots[1]
            print(("  %s [aura %s] id=%s %s%s layers=%d bound=%s wired=%s slots=%s touch=%s unit=%s parked=%s shown=%s present=%s split=%s"):format(
                tostring(e.rec.name), tostring(e.mode), S(d.spellID), tostring(d.auraType or "buff"),
                " cast-by-" .. tostring(select(3, AuraShape(d)) or "anyone"), e.auraPlan and #e.auraPlan or 0,
                tostring(sub ~= nil), tostring(e.auraWired or 0), tostring(sub and #sub.slots or 0),
                tostring(s1 and AuraTouchable(s1.button) or false), tostring(sub and sub.unit),
                tostring(sub and sub.parked or false),
                tostring(sub and sub.container:IsShown() or false),
                AuraPresentText(e), tostring(e.auraSplit or false)))
            print(("    smooth=%s hideInactive=%s chromeOwned=%s compositions=%s now=%.3f"):format(
                tostring(R(e.rec, "fill", "smoothing") ~= false), tostring(R(e.rec, "behavior", "hideWhenInactive") == true),
                tostring(e.chromeOwned or false), tostring(e.auraGen or 0), GetTime()))
            for _, l in ipairs(e.auraTrace or {}) do print("    " .. l) end
        elseif e.kind == "resource" then
            -- secret=: whether this client hands the value secret right now;
            -- the probe reads, never compares
            local v = e.powerType and ResourceCurrent(e.powerType)
            print(("  %s [resource pt=%s] range=%s segments=%s states=%s cost=%s secret=%s pips=%s"):format(
                tostring(e.rec.name), tostring(e.powerType), tostring(e.lastMax),
                tostring(e.segments), tostring(e.crRows and #e.crRows or 0), tostring(e.predCost),
                tostring(issecretvalue and issecretvalue(v) or false),
                tostring(e.pipsOn and (e.pipCount or 0) or false)))
        elseif e.kind == "health" then
            -- every game value through S(): a secret must never reach tostring
            local function S(v)
                if issecretvalue and issecretvalue(v) then return "<secret>" end
                return tostring(v)
            end
            local u = e.hpUnit or "player"
            local o = e.hpOv
            print(("  %s [health %s] exists=%s max=%s plainMax=%s calc=%s heals=%s shields=%s healAbsorbs=%s glow=%s bands=%d preview=%s"):format(
                tostring(e.rec.name), u, S(UnitExists(u)), S(UnitHealthMax(u)), tostring(e.hpMax),
                tostring(e.hpCalc and true or false), tostring(o and o.healOn or false),
                tostring(o and o.absOn or false), tostring(o and o.haOn or false),
                tostring(o and o.glowOn or false), e.hpBandN or 0, tostring(e.hpPreview or false)))
            local click = Bars.ClickUnit and Bars.ClickUnit.Diag(e)
            if click then print("  " .. click) end
        elseif e.kind == "swing" and e.srange and Bars.SwingRange then
            print("  " .. Bars.SwingRange.Diag(e))
        elseif Bars.KINDS[e.kind] and Bars.KINDS[e.kind].Diag then
            print("  " .. Bars.KINDS[e.kind].Diag(e))
        end
    end
end

-- Kit: the shared helpers a bar kind in its own file uses instead of copies.
-- Set here at the end, where every one of them exists.
Bars.Kit = {
    StackFlipColor = Bars.StackFlipColor,
    R = R, Px = Px, IsEditMode = IsEditMode, live = live, ForEach = ForEach,
    ApplyStyle = ApplyStyle, ApplyTexts = ApplyTexts, ApplyVisibility = ApplyVisibility,
    SetRunText = SetRunText, StyleFont = StyleFont, PlaceText = PlaceText,
    LayoutTicks = LayoutTicks, BarColorOf = BarColorOf, BarRounding = BarRounding,
    FeedStatusBarTimer = FeedStatusBarTimer, SafeOn = SafeOn,
    ResourceRefresh = ResourceRefresh, LayoutPips = LayoutPips,
    ResolveBarTexture = ResolveBarTexture, WHITE = WHITE,
    SwingHandExists = SwingHandExists, ApplySheen = ApplySheen, MakeShadow = MakeShadow,
    -- the swing bars' idle look (the windup ends a held or cancelled shot with it)
    SwingIdle = SwingIdle,
    -- the timer bars' plain GetTime fill, idle and bands (the custom engine
    -- drives them), and the stack helpers its stack mode paints with
    RunTimedFill = RunTimedFill, TimerStop = TimerStop, BuildPlainBands = BuildPlainBands,
    LayoutDividers = LayoutDividers, StackCount = StackCount,
    -- an aura bar's engine texts: whether a run shows, and its style on any
    -- string (the stack text's "0" while the aura is missing, Bars\AD_BarGlow.lua)
    AuraTextWanted = AuraTextWanted,
    StyleAuraText = function(fs, entry, key) AuraStyleText(fs, entry, TEXT_DEF_BY_KEY[key]) end,
    -- a custom bar's stacks as cells (pips, icons, segments)
    LayoutPips = LayoutPips, PaintPips = PaintPips, FeedCells = FeedCells, CellStyle = CellStyle,
    -- a Cooldown that draws only its countdown, in the bar's duration text
    -- style (ApplyTexts styles any entry's durCD): the game draws the numbers
    -- (parent: its own place under the overlay)
    TextCooldown = function(shell, parent)
        local dcd = CreateFrame("Cooldown", nil, parent or shell.overlay, "CooldownFrameTemplate")
        dcd:SetAllPoints(shell.overlay)
        dcd:SetDrawSwipe(false)
        dcd:SetDrawEdge(false)
        dcd:SetDrawBling(false)
        dcd:SetHideCountdownNumbers(false)
        if dcd.SetMinimumCountdownDuration then dcd:SetMinimumCountdownDuration(0) end
        dcd:EnableMouse(false)
        dcd:Show()
        return dcd
    end,
    -- the text elements' readers (Bars\AD_TextElement.lua): the current power,
    -- the health percent scale, the font probe and the aura engine's gates
    ResourceCurrent = ResourceCurrent, HealthScale = HB.Scale, ProvenFontPath = ProvenFontPath,
    AuraSecretNow = AuraSecretNow, AuraEngineUp = AuraEngineUp,
    -- a resource curve's plain answer for the power now (the States power
    -- rows), and its colour object for the setters when power reads secret
    CurveRGBA = CurveRGBA, CurveColor = CurveColor, CurveValue = CurveValue,
    -- a running swing's start, length and end (GetTime plus PLAYER_SWING's
    -- plain duration), or nil between swings
    SwingClock = function(e)
        local endT, dur = e.endTime, e.duration
        if not (e.running and endT and dur) or GetTime() >= endT then return nil end
        return endT - dur, dur, endT
    end,
    -- A kind that hides its shell by a flag that may be secret (a castbar's
    -- casts that cannot be interrupted): the alpha is set C-side and the flag
    -- kept on the entry, so whatever hangs off UIParent for this bar can copy
    -- it. nil = shown. Only nil-checked: a secret boolean throws on a test.
    -- show: a second flag the bar needs true to be seen (its important casts).
    ShellAlpha = function(e, flag, show)
        local sh = e.shell
        if not sh.SetAlphaFromBoolean then flag, show = nil, nil end
        Bars.FadeBy(sh, 1, flag, nil, show)
        local had = e.shellGate ~= nil or e.shellShow ~= nil
        e.shellGate, e.shellShow = flag, show
        if show ~= nil then had = true end
        if (had or flag ~= nil) and Bars.Glow then Bars.Glow.Visible(e) end
        if (had or flag ~= nil) and Bars.ResColor and e.kind == "resource" then Bars.ResColor.Visible(e) end
        if (had or flag ~= nil) and Bars.Triggers then Bars.Triggers.Visible(e) end
    end,
}
-- the timer (custom) bar kind: its engine loads before this file, so the host
-- registers it here
if NS.DriverCustom and NS.DriverCustom.BarKind then Bars.RegisterKind("timer", NS.DriverCustom.BarKind) end
