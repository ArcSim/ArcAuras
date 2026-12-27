-- Arc UI theme: window chrome, controls and a row layout engine for hand-built
-- options panels. A panel is CreateWindow -> NewPage -> Section -> rows ->
-- LayoutPage. Everything hangs off one table (AT) because a big single-file
-- addon can sit near Lua's 200-local limit.

local AT = {}

-- Other addons carry copies of this file, generated from it by the
-- arc-theme-sync tool, which compares this number to find stale copies.
-- Bump it on every change and never edit a copy.
AT.VERSION = 49

-- The addon this copy loads in: a palette's font file sits in its folder.
local THEME_ADDON = ...

AT.WHITE = "Interface\\Buttons\\WHITE8X8"
AT.DISCORD = "https://discord.gg/yMZmnFjUTd"

AT.COL = {
    bg       = { 0.043, 0.059, 0.102 },  -- window body, always opaque
    panel    = { 0.063, 0.094, 0.153 },  -- title bar, pullouts, header bars
    well     = { 0.039, 0.067, 0.125 },  -- sunken input fields and dropdowns
    line     = { 0.114, 0.165, 0.247 },  -- 1px borders and hairlines
    line2    = { 0.165, 0.231, 0.341 },  -- brighter: window outline, checkbox
    box      = { 0.055, 0.078, 0.130 },  -- section box fill, a step above bg
    ink      = { 0.950, 0.970, 1.000 },  -- near-white primary text
    dim      = { 0.700, 0.780, 0.880 },  -- secondary text, hints, idle tabs
    faint    = { 0.550, 0.650, 0.780 },  -- placeholder text, off-state knob
    arc      = { 0.247, 0.788, 0.949 },  -- the accent (#3FC9F2)
    arcDeep  = { 0.078, 0.353, 0.451 },  -- deep teal, hover borders
    btn      = { 0.110, 0.161, 0.243 },  -- raised navy button fill
    btnHover = { 0.150, 0.205, 0.295 },  -- button fill on hover
    steel    = { 0.298, 0.400, 0.549 },  -- button border, cyan on hover
    blurple  = { 0.345, 0.396, 0.949 },  -- Discord #5865F2
    -- Roles the accent and a few fixed colours play. Each holds the colour
    -- that role always drew, so a palette can move one without the others.
    title    = { 0.247, 0.788, 0.949 },  -- section titles and headings
    chev     = { 0.247, 0.788, 0.949 },  -- chevrons and carets at rest
    rule     = { 0.247, 0.788, 0.949 },  -- the line under a tab strip or header bar
    hair     = { 0.165, 0.231, 0.341 },  -- the hairline under a section title
    lead     = { 0.247, 0.788, 0.949 },  -- pane header names, accent-worded buttons
    leadEdge = { 0.247, 0.788, 0.949 },  -- the edge of an accent-bordered button
    focus    = { 0.078, 0.353, 0.451 },  -- hover and focus borders
    fill     = { 0.247, 0.788, 0.949 },  -- slider, progress and scroll fills
    sel      = { 0.055, 0.165, 0.227 },  -- a selected list row's fill
    head     = { 0.063, 0.094, 0.153 },  -- a fold header bar, a step off the page
    word     = { 0.835, 0.886, 0.949 },  -- a window title's plain words
    discord  = { 0.447, 0.537, 0.855 },  -- the Discord button's word
    -- Delete buttons: one red on every palette (none sets its own)
    danger      = { 0.784, 0.286, 0.302 },  -- delete button border
    dangerInk   = { 1.000, 0.780, 0.780 },  -- delete button words
    dangerFill  = { 0.243, 0.082, 0.098 },  -- delete button fill
    dangerHover = { 0.380, 0.114, 0.133 },  -- delete button fill on hover
    dangerEdge  = { 0.949, 0.420, 0.435 },  -- delete button border on hover
    go          = { 0.122, 0.329, 0.184 },  -- add / new / create button fill
    goHover     = { 0.165, 0.420, 0.239 },  -- add / new / create button fill on hover
    goEdge      = { 0.435, 0.796, 0.498 },  -- add / new / create button border
}

-- Layout constants, in pixels. Spacing comes from the row height, not padding.
AT.LAY = {
    rowH = 24, descH = 20, hdr = 22,
    ctrl = 230,          -- fallback when a section can't measure its column
    gap  = 18,           -- between section blocks; any less and a titled
                         -- block doesn't read as separate from the one above
    fieldW = 180,
    colKeep = 110,       -- a label column keeps this much before a control gives up width
    holdRoom = 160,      -- a page's top rows stay put while this much is left to scroll
    sliderW = 110,       -- the slider; with the [-][value][+] stepper
                         -- the cluster is ~190px, like ArcSkin's range rows
    -- AT.Card: a card is cardMin to cardMax wide (a wide pane leaves the rest
    -- empty rather than stretch it), cards sit cardGap apart, and the header
    -- line is cardHead tall.
    cardMin = 300, cardMax = 440, cardGap = 12, cardHead = 30,
}

local COL, WHITE, LAY = AT.COL, AT.WHITE, AT.LAY

-- Translation hook. An addon sets AT.L to its lookup; every string a caller
-- hands the theme goes through it where it is drawn, so the caller's keys,
-- tab names and stored values stay English. Words with no translation come
-- back as they were.
AT.L = function(s) return s end

-- AT.L for anything: only a non-empty string reaches the hook, and a hook
-- that answers with no string leaves the words as they were.
local function Tr(s)
    if type(s) ~= "string" or s == "" then return s end
    local r = AT.L(s)
    if type(r) ~= "string" then return s end
    return r
end
AT.Tr = Tr

-- Characters, not bytes: a Korean syllable is three bytes.
local function TextLen(s)
    if type(s) ~= "string" then return 0 end
    if type(strlenutf8) == "function" then return strlenutf8(s) end
    local _, n = s:gsub("[^\128-\191]", "")
    return n
end
AT.TextLen = TextLen

-- string.upper changes only the 26 Latin letters and can split a multibyte
-- one, so words holding any other letter keep their own case.
local function Upper(s)
    if type(s) ~= "string" or s:find("[\128-\255]") then return s end
    return s:upper()
end

-- A font string's full width, never its cut-off one; 0 when unmeasured.
local function TextW(fs)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth()
    if type(w) ~= "number" then return 0 end
    return w
end

-- Drawing rules a palette can switch. A palette may also set mute: category
-- colours lose that share of their saturation (see Mute below).
AT.LOOK = {
    tabs = "chip",       -- or "underline": words, a 2px accent bar under the open tab;
                         -- or "folder": words, the open tab a block joined to its page
    sections = "plain",  -- or "boxed": every titled section a header band over a box
    selBar = false,      -- a selected row is its fill and the left bar alone
    pill = "outline",    -- or "soft": a wash of the pill's colour, no edge
    sliderFill = false,  -- a slider's track fills up to its thumb
}
-- A forced language (GAME_LOCALE) on another client needs that language's
-- game font: the client's own lacks its glyphs. Every client ships these.
local LANG_FONT = { koKR = "Fonts\\2002.TTF", zhCN = "Fonts\\ARKai_T.ttf",
    zhTW = "Fonts\\blei00d.TTF", ruRU = "Fonts\\FRIZQT___CYR.TTF" }
local function Forced()
    local g = GAME_LOCALE
    return type(g) == "string" and g or nil
end
local function TextLang() return Forced() or GetLocale() end
local function BaseFont()
    local forced = Forced()
    if forced and forced ~= GetLocale() and LANG_FONT[forced] then return LANG_FONT[forced] end
    return STANDARD_TEXT_FONT
end
AT.BaseFont = BaseFont
-- Every panel text's font; a palette can name a file of its own.
AT.FONT = BaseFont()
AT.PALETTE = "classic"
AT._muted = {}

-- Palettes. classic is the table above as it loaded. A palette's col names
-- colours as hex digits or { r, g, b }; a key it leaves out keeps classic.
-- font: a file in the addon's folder, used where the client loads it.
-- muted: the exact colour Mute gives for a classic colour, by its hex.
AT.PALETTES = { classic = { col = {}, look = {} } }
for k, c in pairs(COL) do AT.PALETTES.classic.col[k] = { c[1], c[2], c[3] } end
for k, v in pairs(AT.LOOK) do AT.PALETTES.classic.look[k] = v end
AT.PALETTES.ink = {
    col = {
        bg = "0B111C", panel = "101826", well = "080D16", box = "0C121D",
        line = "1A2537", line2 = "243250",
        ink = "E4ECF7", dim = "A3B3C9", faint = "74859D",
        arc = "5B9DF0", arcDeep = "16294A",
        btn = "141E2F", btnHover = "1A273B", steel = "273752",
        title = "A3B6D1", chev = "A3B6D1", rule = "1A2537", hair = "1A2537",
        lead = "E4ECF7", leadEdge = "273752", focus = "5B9DF0", fill = "2E66B0",
        sel = "142540", word = "E4ECF7", discord = "E4ECF7", head = "18233A",
    },
    look = { tabs = "folder", sections = "boxed", selBar = true, pill = "soft", sliderFill = true, mute = 0.62 },
    font = "Fonts\\Expressway.ttf",
    muted = { F2C14E = "D2B46C", B58CF2 = "A897DE" },
}
-- Lighter palettes that draw by ink's rules; each keeps well < bg < box <
-- panel and the line steps, so every surface reads as it does in ink.
for key, col in pairs({
    dusk = {
        bg = "101826", panel = "172133", well = "0C1320", box = "121A28",
        line = "223049", line2 = "2D3D5C",
        ink = "E6EDF8", dim = "A9B8CD", faint = "7B8CA5",
        arc = "5B9DF0", arcDeep = "1B3256",
        btn = "1A2539", btnHover = "213049", steel = "32456A",
        title = "AFC0D8", chev = "AFC0D8", rule = "223049", hair = "223049",
        lead = "E6EDF8", leadEdge = "32456A", focus = "5B9DF0", fill = "2E6AB8",
        sel = "1A3253", word = "E6EDF8", discord = "E6EDF8", head = "1E2A40",
    },
    graphite = {
        bg = "1A1D24", panel = "22262F", well = "15181E", box = "1C1F26",
        line = "2F343F", line2 = "3A404C",
        ink = "E9ECF1", dim = "B2B9C4", faint = "848C99",
        arc = "5B9DF0", arcDeep = "233A58",
        btn = "262B34", btnHover = "2E333E", steel = "464D5B",
        title = "B6BFCC", chev = "B6BFCC", rule = "2F343F", hair = "2F343F",
        lead = "E9ECF1", leadEdge = "464D5B", focus = "5B9DF0", fill = "2E66B0",
        sel = "233651", word = "E9ECF1", discord = "E9ECF1", head = "2A2F3A",
    },
}) do
    local ink = AT.PALETTES.ink
    AT.PALETTES[key] = { col = col, look = ink.look, font = ink.font, muted = ink.muted }
end

-- A colour as { r, g, b } from six hex digits or a table.
function AT.RGB(v)
    if type(v) == "string" then
        return { tonumber(v:sub(1, 2), 16) / 255, tonumber(v:sub(3, 4), 16) / 255,
            tonumber(v:sub(5, 6), 16) / 255 }
    end
    return v
end

-- A colour as the six hex digits a |c code takes.
function AT.Hex(c)
    return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- A window title: the first word in the accent, the rest in the title's ink.
function AT.Brand(first, rest)
    return "|cff" .. AT.Hex(COL.arc) .. first .. "|r|cff" .. AT.Hex(COL.word) .. rest .. "|r"
end

-- Whether a font string took the font: SetFont's answer can be false for a
-- font that loads, so the probe starts on the game's font and reads back.
-- The read-back names whichever path loaded that file first, so a font that
-- moved off the game's font counts even when the path is not ours. A hidden
-- string reads the old face for a file no shown text has drawn yet.
function AT.FontTook(fs, path, size, flags)
    if type(path) ~= "string" or path == "" then return false end
    local base = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    fs:SetFont(base, size or 12, flags or "")
    fs:SetFont(path, size or 12, flags or "")
    local got = fs:GetFont()
    if type(got) ~= "string" then return false end
    local function norm(s) return (s:gsub("/", "\\"):lower()) end
    return norm(got) == norm(path) or norm(got) ~= norm(base)
end

-- A palette's font ships in the addon's own folder. The game loads a font file
-- once a shown text draws with it, so no test on a hidden string can judge it
-- before the window opens: the file is used as it is.
local function FontLoads(path)
    return type(path) == "string" and path ~= ""
end

-- Fills the colour and look tables in place, never new ones (files hold them
-- and their colours in locals), and sets the font. Call it before any window
-- is built: nothing already drawn repaints. Korean and Chinese clients keep
-- the game's font, whose glyphs a Latin font lacks.
function AT.UsePalette(name)
    local p = AT.PALETTES[name] or AT.PALETTES.classic
    local base = AT.PALETTES.classic
    for k, c in pairs(base.col) do
        local v, t = AT.RGB(p.col[k] or c), COL[k]
        t[1], t[2], t[3] = v[1], v[2], v[3]
    end
    for k in pairs(AT.LOOK) do AT.LOOK[k] = nil end
    for k, v in pairs(base.look) do AT.LOOK[k] = v end
    for k, v in pairs(p.look or {}) do AT.LOOK[k] = v end
    AT.FONT = BaseFont()
    local cjk = { koKR = true, zhCN = true, zhTW = true }
    if p.font and THEME_ADDON and not cjk[TextLang()] then
        local path = "Interface\\AddOns\\" .. THEME_ADDON .. "\\" .. p.font
        if FontLoads(path) then AT.FONT = path end
    end
    AT._muted = {}
    AT.PALETTE = AT.PALETTES[name] and name or "classic"
end

-- The font a palette would use here, for drawing a sample of it.
function AT.PaletteFont(name)
    local p = AT.PALETTES[name]
    local cjk = { koKR = true, zhCN = true, zhTW = true }
    if p and p.font and THEME_ADDON and not cjk[TextLang()] then
        local path = "Interface\\AddOns\\" .. THEME_ADDON .. "\\" .. p.font
        if FontLoads(path) then return path end
    end
    return BaseFont()
end

-- A window's finish: "flat", or "soft" (a light top and a shaded foot)
-- drawn over the whole window. Like the palette, set before a window is
-- built.
AT.FINISH = "flat"
function AT.UseFinish(finish)
    AT.FINISH = (finish == "soft") and finish or "flat"
end

-- The finish sits over everything in the window and takes no mouse, so it
-- shades every surface the same way and never catches a click.
function AT.DressWindow(p)
    if AT.FINISH ~= "soft" then return end
    local o = CreateFrame("Frame", nil, p)
    o:SetPoint("TOPLEFT", 1, -1)
    o:SetPoint("BOTTOMRIGHT", -1, 1)
    o:SetFrameLevel(p:GetFrameLevel() + 500)
    o:EnableMouse(false)
    p._atFinish = o
    local top = o:CreateTexture(nil, "OVERLAY")
    top:SetTexture(WHITE)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT")
    top:SetHeight(220)
    top:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.05))
    local foot = o:CreateTexture(nil, "OVERLAY")
    foot:SetTexture(WHITE)
    foot:SetPoint("BOTTOMLEFT"); foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(180)
    foot:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.10), CreateColor(0, 0, 0, 0))
    o.top, o.foot = top, foot
end

-- A category colour (a kind pill, a kind's thumbnail) as the palette shows
-- it: unchanged in classic; in a muting palette its saturation drops by
-- the look's mute share with hue and lightness kept, or to the palette's
-- named value.
function AT.Mute(c)
    local k = AT.LOOK.mute
    if not (k and c) then return c end
    local key = AT.Hex(c):upper()
    local m = AT._muted[key]
    if m then return m end
    local named = (AT.PALETTES[AT.PALETTE] or {}).muted
    if named and named[key] then
        m = AT.RGB(named[key])
    else
        local hi = math.max(c[1], c[2], c[3])
        local lo = math.min(c[1], c[2], c[3])
        local mid = (hi + lo) / 2
        m = { mid + (c[1] - mid) * k, mid + (c[2] - mid) * k, mid + (c[3] - mid) * k }
    end
    AT._muted[key] = m
    return m
end

-- A word in a skinned box painted in its colour by the pill style: an edge
-- over the box's own fill (edgeA, default 1), or a soft wash with no edge.
function AT.PaintPill(f, fs, c, edgeA)
    if AT.LOOK.pill == "soft" then
        f:SetBackdropColor(c[1], c[2], c[3], 0.14)
        f:SetBackdropBorderColor(c[1], c[2], c[3], 0)
    else
        f:SetBackdropBorderColor(c[1], c[2], c[3], edgeA or 1)
    end
    fs:SetTextColor(c[1], c[2], c[3])
end

-- One physical pixel in a frame's effective UI units. A literal edgeSize = 1
-- rounds to zero on one side at fractional effective scales, so edges are
-- sized in real pixels.
function AT.Px(f)
    local _, physH = GetPhysicalScreenSize()
    local scale = (f and f.GetEffectiveScale and f:GetEffectiveScale())
        or (UIParent:GetEffectiveScale()) or 1
    if not physH or physH <= 0 or scale <= 0 then return 1 end
    return (768 / physH) / scale
end

-- Hairline width for a frame: one device pixel when a UI unit is a whole
-- number of device pixels. At a fractional scale a one-pixel strip can fall
-- between two pixel columns and vanish, so there it is two, which always
-- covers one solid column. Skin borders use it; SetUIScale re-applies it.
AT.skinned = AT.skinned or setmetatable({}, { __mode = "k" })
function AT.Hairline(f)
    local px = AT.Px(f)
    -- The frame's own total factor, not AT.uiScale: auto-fit alone is
    -- fractional on most screens.
    local v = (AT.ScaleFactor and AT.ScaleFactor(f)) or (AT.uiScale or 1)
    if math.abs(v - math.floor(v + 0.5)) < 0.01 then return px end
    return px * 2
end

-- Panel scale: a personal multiplier on top of auto-fit. It scales the whole
-- window, so text and controls grow together and the layout holds. The 0.85
-- default sits a touch below the auto-fit target.
AT.UI_SCALE_DEFAULT = 0.85
AT.UI_SCALE_MIN = 0.2
AT.uiScale = AT.UI_SCALE_DEFAULT
AT.windows = AT.windows or {}

-- Auto-fit. At one unit per physical pixel a window covers designH / physH of
-- the screen (37% at 1440p, 25% at 4K). Instead, a panel built REF_H units
-- tall fills TARGET_H of the screen height at any resolution or UI scale.
AT.TARGET_H = 0.60        -- share of screen height a reference panel fills
AT.REF_H = 540            -- design height of a typical options panel
AT.MAX_W, AT.MAX_H = 0.94, 0.92   -- hard caps as a share of the screen

-- On-screen height is design height * scale (in UIParent units), so the scale
-- for TARGET_H is TARGET_H * UIParent height / design height. Auto-fit, the
-- saved uiScale and a large design size multiply, so the result is capped
-- against both screen axes last: a panel can't grow past the screen.
function AT.FitScale(designW, designH)
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if not (uw and uh and uh > 0) then return AT.Px(UIParent) * (AT.uiScale or 1) end
    if not designH or designH <= 0 then return AT.Px(UIParent) * (AT.uiScale or 1) end
    -- Against max(this window, REF_H): a taller window shrinks to the target
    -- instead of overflowing, and a small popup keeps the reference scale so
    -- it stays in proportion to the main panel.
    local ref = designH > AT.REF_H and designH or AT.REF_H
    local s = (AT.TARGET_H * uh / ref) * (AT.uiScale or 1)
    -- Floor at the pixel-perfect scale first, then cap: flooring after the
    -- caps could push an oversized window back past the screen. A panel scale
    -- below the default lowers the floor with it, so a player who asks for a
    -- small window gets one; at the default and above the floor is unchanged.
    local floor = AT.Px(UIParent)
    local u = AT.uiScale or 1
    if u < AT.UI_SCALE_DEFAULT then floor = floor * u / AT.UI_SCALE_DEFAULT end
    if s < floor then s = floor end
    local capH = AT.MAX_H * uh / designH
    if s > capH then s = capH end
    if designW and designW > 0 then
        local capW = AT.MAX_W * uw / designW
        if s > capW then s = capW end
    end
    return s
end

-- The scale a window gets from the size it was designed at. A window made
-- with scaleH is fitted as if it were at least that tall, so a smaller window
-- (a picker) draws at the scale of the bigger one it opens from.
function AT.ScaleFor(w)
    if not w then return AT.Px(UIParent) * (AT.uiScale or 1) end
    local h = w._designH
    if w._scaleH and w._scaleH > h then h = w._scaleH end
    return AT.FitScale(w._designW, h)
end

-- Device pixels per UI unit of a frame, a window or any child. Read this, not
-- AT.uiScale, to know whether units land on whole pixels: auto-fit is
-- fractional on most screens (1.6 at 1440p) with the slider at 1.
function AT.ScaleFactor(f)
    local _, physH = GetPhysicalScreenSize()
    if not physH or physH <= 0 then return AT.uiScale or 1 end
    local s = (f and f.GetEffectiveScale and f:GetEffectiveScale())
        or (UIParent and UIParent:GetEffectiveScale()) or 1
    return s * (physH / 768)
end

-- Scale of a default-sized panel, for callers with no window in hand.
function AT.WinScale()
    return AT.FitScale(460, 540)
end

function AT.SetUIScale(v)
    v = tonumber(v) or 1
    if v < AT.UI_SCALE_MIN then v = AT.UI_SCALE_MIN elseif v > 2 then v = 2 end
    AT.uiScale = v
    for _, w in ipairs(AT.windows) do
        if w and w.SetScale then
            -- Each window's scale comes from its own design size and clamp.
            local target = AT.ScaleFor(w)
            -- A SetPoint offset is in the frame's own scaled space (screen
            -- position = offset * scale), so rescaling alone slides the window
            -- toward its anchor; re-offsetting by the ratio keeps it put.
            local old = w:GetScale() or 1
            local ratio = (target > 0) and (old / target) or 1
            local pt, rel, relPt, x, y = w:GetPoint()
            w:SetScale(target)
            if pt and x and y and ratio ~= 1 then
                w:ClearAllPoints()
                w:SetPoint(pt, rel or UIParent, relPt or pt, x * ratio, y * ratio)
            end
            if w:IsShown() then AT.SnapWindow(w) end
        end
    end
    -- Edge strips were sized for the old scale; re-size them once per change.
    for f in pairs(AT.skinned) do
        local e = f._atEdges
        if e then
            local px = AT.Hairline(f)
            e.top:SetHeight(px)
            e.bottom:SetHeight(px)
            e.left:SetWidth(px)
            e.right:SetWidth(px)
        end
    end
end

-- Flat fill plus a one-pixel edge. The edge is four color-texture strips, not
-- a backdrop edge: a backdrop edge drops a side when the frame rests at a
-- fractional pixel position, while plain textures stay whole. The fill is one
-- texture too: SetBackdrop builds nine pieces per frame, and a panel skins
-- thousands. The frame's SetBackdropColor and SetBackdropBorderColor are
-- replaced to recolor them.
local EDGE_KEYS = { "top", "bottom", "left", "right" }
function AT.Skin(f, bg, borderCol)
    if not f._atEdges then
        -- the backdrop's own center sat here: BACKGROUND, sublevel 0
        local fill = f:CreateTexture(nil, "BACKGROUND")
        fill:SetTexture(WHITE)
        fill:SetAllPoints()
        f._atFill = fill
        f.SetBackdropColor = function(self, r, g, b, a)
            self._atFill:SetVertexColor(r, g, b, a or 1)
        end
        local e = {}
        for _, k in ipairs(EDGE_KEYS) do
            local t = f:CreateTexture(nil, "BORDER")
            t:SetColorTexture(1, 1, 1, 1)
            -- Default texel sampling on purpose: snapping a one-pixel strip
            -- to the grid can collapse it to zero rows at some fractional
            -- positions. Unsnapped, it only renders a little soft there.
            e[k] = t
        end
        e.top:SetPoint("TOPLEFT", 0, 0)
        e.top:SetPoint("TOPRIGHT", 0, 0)
        e.bottom:SetPoint("BOTTOMLEFT", 0, 0)
        e.bottom:SetPoint("BOTTOMRIGHT", 0, 0)
        e.left:SetPoint("TOPLEFT", 0, 0)
        e.left:SetPoint("BOTTOMLEFT", 0, 0)
        e.right:SetPoint("TOPRIGHT", 0, 0)
        e.right:SetPoint("BOTTOMRIGHT", 0, 0)
        f._atEdges = e
        f.SetBackdropBorderColor = function(self, r, g, b, a)
            for _, t in pairs(self._atEdges) do
                t:SetVertexColor(r, g, b, a or 1)
            end
        end
    end
    AT.skinned[f] = true
    local px = AT.Hairline(f)
    f._atEdges.top:SetHeight(px)
    f._atEdges.bottom:SetHeight(px)
    f._atEdges.left:SetWidth(px)
    f._atEdges.right:SetWidth(px)
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    local b = borderCol or COL.line
    f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

-- A window's edges sit this share of a pixel past the grid, never on it: a
-- child exactly half a pixel off then rounds the same way wherever the window
-- is, instead of flipping with float error as the window moves.
AT.GRID_BIAS = 1 / 64
-- Clamp slack on a clamped window's right and top, in units: room for the
-- bias past those screen edges, so the client's clamp never nudges a window
-- off the grid. Placement itself never uses more than the bias.
AT.CLAMP_SLACK = 1

-- v (a length in a frame's units) in whole physical pixels
function AT.PixelSize(f, v)
    local px = AT.Px(f)
    if px <= 0 then return v end
    return math.floor(v / px + 0.5) * px
end

local function GiveSlack(p)
    if p._atSlack or not (p.IsClampedToScreen and p:IsClampedToScreen()) then return end
    local l, r, t, b = p:GetClampRectInsets()
    p:SetClampRectInsets(l or 0, (r or 0) - AT.CLAMP_SLACK, (t or 0) - AT.CLAMP_SLACK, b or 0)
    p._atSlack = AT.CLAMP_SLACK
end

-- The whole pixel count nearest v that a clamp range [lo, hi] allows; a
-- window too big for the range keeps its hi end (the top) or lo end (the left).
local function Fit(n, lo, hi, keepHi)
    local nlo, nhi = math.ceil(lo - 0.001), math.floor(hi + 0.001)
    if nlo > nhi then return keepHi and nhi or nlo end
    if n < nlo then return nlo elseif n > nhi then return nhi end
    return n
end

-- A window's top-left corner on the biased grid, in physical pixels from the
-- screen's bottom-left. A clamped window stays on the screen by its clamp
-- rect; only the bias may pass the right and top edges.
local function GridCorner(p, l, t, px)
    local B = AT.GRID_BIAS
    local nl, nt = math.floor(l - B + 0.5), math.floor(t - B + 0.5)
    local sw, sh = GetPhysicalScreenSize()
    if p.IsClampedToScreen and p:IsClampedToScreen() and sw and sh and sw > 0 and sh > 0 then
        local il, ir, it, ib = p:GetClampRectInsets()
        local slack = p._atSlack or 0
        il, ir = (il or 0) / px, ((ir or 0) + slack) / px
        it, ib = ((it or 0) + slack) / px, (ib or 0) / px
        local w, h = p:GetWidth() / px, p:GetHeight() / px
        nl = Fit(nl, -il - B, sw - w - ir, false)
        nt = Fit(nt, h - ib - B, sh - it, true)
    end
    return nl + B, nt + B
end

local function PlaceCorner(p, gl, gt, px)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", gl * px, gt * px)
end

-- Pins a window's rect to the physical pixel grid, so everything inside has
-- an aligned origin and hairlines stay whole at rest. Show, drag, release,
-- fold and resize all place through here, so none of them moves a pixel.
function AT.SnapWindow(p)
    local px = AT.Px(p)
    local l, t = p:GetLeft(), p:GetTop()
    if not (l and t) or px <= 0 then return end
    GiveSlack(p)
    p:SetSize(AT.PixelSize(p, p:GetWidth()), AT.PixelSize(p, p:GetHeight()))
    local gl, gt = GridCorner(p, l / px, t / px, px)
    PlaceCorner(p, gl, gt, px)
end

-- Dragging a window. The client's own mover puts its corner wherever the
-- cursor lands, between pixels, and each child then rounds to the grid on its
-- own, so text and edges jump apart mid-drag. This steps the corner a whole
-- pixel at a time instead, so the window crosses the grid as one piece. The
-- one driver runs only while a drag is held.
local mover = CreateFrame("Frame")
mover:Hide()
local drag = {}

local function DragTo(p)
    local px = AT.Px(p)
    local _, sh = GetPhysicalScreenSize()
    if px <= 0 or not (sh and sh > 0) then return end
    -- the cursor counts 768 to the screen's height, whatever the scale
    local cx, cy = GetCursorPosition()
    local k = sh / 768
    local gl, gt = GridCorner(p, drag.l + (cx - drag.cx) * k, drag.t + (cy - drag.cy) * k, px)
    if gl == drag.gl and gt == drag.gt then return end
    drag.gl, drag.gt = gl, gt
    PlaceCorner(p, gl, gt, px)
end

-- OnDragStart(self, button) and OnDragStop(self) take these as they are.
function AT.StartDrag(p, button)
    local px = AT.Px(p)
    local l, t = p:GetLeft(), p:GetTop()
    if not (l and t) or px <= 0 then
        -- no rect to read yet: the client's mover, placed on the grid on release
        drag.native = p
        p:StartMoving()
        return
    end
    GiveSlack(p)
    local cx, cy = GetCursorPosition()
    drag.p, drag.l, drag.t, drag.cx, drag.cy = p, l / px, t / px, cx, cy
    drag.gl, drag.gt, drag.button = nil, nil, button or "LeftButton"
    mover:Show()
end

function AT.StopDrag(p)
    if not p then return end
    if drag.native == p then
        drag.native = nil
        p:StopMovingOrSizing()
    elseif drag.p == p then
        if p:IsShown() then DragTo(p) end
        drag.p = nil
        mover:Hide()
    end
    if p:IsShown() then AT.SnapWindow(p) end
end

mover:SetScript("OnUpdate", function()
    local p = drag.p
    if not p then mover:Hide() return end
    -- a drag the client never closed: the window hid, or the button came up
    -- somewhere OnDragStop does not fire
    if not (p:IsShown() and IsMouseButtonDown(drag.button)) then
        AT.StopDrag(p)
        return
    end
    DragTo(p)
end)
local Skin = AT.Skin

-- One dropdown pullout open at a time, panel-wide. Windows close it on
-- mouse down and on hide.
AT.openDropdown = nil
function AT.CloseDropdown()
    if AT.openDropdown then AT.openDropdown:Hide(); AT.openDropdown = nil end
end

-- A scroll inside the open pullout (its own list) leaves it open.
function AT.CloseDropdownOutside(f)
    local d = AT.openDropdown
    if not d then return end
    while f do
        if f == d then return end
        f = f:GetParent()
    end
    AT.CloseDropdown()
end

-- Controls

-- Square checkbox. Only the mark toggles; the box never recolours. The
-- checkmark-minimal atlas is green, so it is desaturated before tinting. The
-- 20px mark overhangs the 18px box slightly, as Blizzard's does.
function AT.MakeCheckbox(parent)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    c:SetSize(18, 18); Skin(c, COL.well, COL.line2)
    c.check = c:CreateTexture(nil, "OVERLAY")
    c.check:SetAtlas("checkmark-minimal")
    c.check:SetDesaturated(true)
    c.check:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    c.check:SetSize(20, 20); c.check:SetPoint("CENTER"); c.check:Hide()
    c.glow = c:CreateTexture(nil, "ARTWORK")
    c.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    c.glow:SetBlendMode("ADD")
    c.glow:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 0.55)
    c.glow:SetPoint("TOPLEFT", -3, 3); c.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    c.glow:Hide()
    function c:SetHover(on) self.glow:SetShown(on and true or false) end
    function c:SetOn(on) self.check:SetShown(on and true or false) end
    return c
end

-- A button's words never spill past its edges: it grows past the width it was
-- given when its text needs more (a longer language) and keeps that width
-- otherwise. A width the caller set since the last fit, or minW, becomes the
-- new floor. Words fit while they keep 2 clear of each edge; a button that has
-- to grow gives them 8 a side.
local BTN_FIT, BTN_PAD = 4, 16
local function FitButton(b, minW)
    local cur = b:GetWidth() or 0
    if minW then b._atMinW = minW
    elseif b._atW ~= nil and cur ~= b._atW then b._atMinW = cur end
    local tw = TextW(b.fs)
    local w = b._atMinW or cur
    if tw > 0 and math.ceil(tw) + BTN_FIT > w then w = math.ceil(tw) + BTN_PAD end
    if w ~= cur then b:SetWidth(w) end
    b._atW = w
    -- Words can measure 0 right after the font is set: fit again on show.
    local t = b.fs:GetText()
    if tw <= 0 and type(t) == "string" and t ~= "" and not b._atFitHook then
        b._atFitHook = true
        b:HookScript("OnShow", FitButton)
    end
end

-- The width a button's words and its own floor ask for now (FitButton's rule),
-- and the least its words need.
local function ButtonNeed(b)
    local cur = b:GetWidth() or 0
    if b._atW ~= nil and cur ~= b._atW then b._atMinW = cur end
    local tw = TextW(b.fs)
    local full = b._atMinW or cur
    if tw > 0 and math.ceil(tw) + BTN_FIT > full then full = math.ceil(tw) + BTN_PAD end
    return full, (tw > 0) and math.min(full, math.ceil(tw) + BTN_PAD) or full
end

-- Raised button: navy fill and a steel border, cyan only on hover.
-- b:SetLabel(text, minW) changes the words and fits the button to them.
function AT.MakeSmallButton(parent, label, w)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 92, 22); Skin(b, COL.btn, COL.steel)
    local bevel = b:CreateTexture(nil, "ARTWORK")
    bevel:SetTexture(WHITE); bevel:SetVertexColor(1, 1, 1, 0.06)
    bevel:SetPoint("TOPLEFT", 1, -1); bevel:SetPoint("TOPRIGHT", -1, -1); bevel:SetHeight(1)
    b.fs = b:CreateFontString(nil, "OVERLAY")
    b.fs:SetFont(AT.FONT, 11, "")
    b.fs:SetPoint("CENTER")
    b.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    b.fs:SetText(Tr(label) or "")
    b._atMinW = w or 92
    FitButton(b)
    function b:SetLabel(text, minW)
        self.fs:SetText(Tr(text) or "")
        FitButton(self, minW)
    end
    b:SetScript("OnEnter", function()
        b:SetBackdropColor(COL.btnHover[1], COL.btnHover[2], COL.btnHover[3], 1)
        b:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    end)
    b:SetScript("OnLeave", function()
        b:SetBackdropColor(COL.btn[1], COL.btn[2], COL.btn[3], 1)
        b:SetBackdropBorderColor(COL.steel[1], COL.steel[2], COL.steel[3], 1)
    end)
    return b
end

-- Quiet button for secondary or destructive actions, so they don't compete
-- with the primary one. Same geometry, so mixed rows line up; the fill and
-- text drop a step and lift to the normal look on hover.
function AT.MakeQuietButton(parent, label, w)
    local b = AT.MakeSmallButton(parent, label, w)
    b:SetBackdropColor(0, 0, 0, 0)
    b:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
    b.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    b:SetScript("OnEnter", function()
        b:SetBackdropColor(COL.btnHover[1], COL.btnHover[2], COL.btnHover[3], 1)
        b:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
        b.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    end)
    b:SetScript("OnLeave", function()
        b:SetBackdropColor(0, 0, 0, 0)
        b:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
        b.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    end)
    return b
end

-- Add / New / Create: the raised button in green, so the way to make something
-- stands out. AT.Go turns any small button green; AT.PaintGo(b, false) shows it
-- quiet while it cannot act (a Create waiting on its form).
function AT.PaintGo(b, on)
    if on ~= nil then b._goOn = on and true or false end
    local fill, edge, ink = COL.btn, COL.line, COL.faint
    if b._goOn ~= false then
        fill, edge, ink = b._goHot and COL.goHover or COL.go, COL.goEdge, COL.ink
    end
    b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    b.fs:SetTextColor(ink[1], ink[2], ink[3])
end

function AT.Go(b)
    b._go = true
    b:SetScript("OnEnter", function() b._goHot = true AT.PaintGo(b) end)
    b:SetScript("OnLeave", function() b._goHot = nil AT.PaintGo(b) end)
    AT.PaintGo(b)
    return b
end

function AT.MakeGoButton(parent, label, w)
    return AT.Go(AT.MakeSmallButton(parent, label, w))
end

-- Delete button: the raised button in red, so a delete never looks like the
-- buttons beside it. Same geometry, so mixed rows line up.
function AT.MakeDangerButton(parent, label, w)
    local b = AT.MakeSmallButton(parent, label, w)
    b:SetBackdropColor(COL.dangerFill[1], COL.dangerFill[2], COL.dangerFill[3], 1)
    b:SetBackdropBorderColor(COL.danger[1], COL.danger[2], COL.danger[3], 1)
    b.fs:SetTextColor(COL.dangerInk[1], COL.dangerInk[2], COL.dangerInk[3])
    b:SetScript("OnEnter", function()
        b:SetBackdropColor(COL.dangerHover[1], COL.dangerHover[2], COL.dangerHover[3], 1)
        b:SetBackdropBorderColor(COL.dangerEdge[1], COL.dangerEdge[2], COL.dangerEdge[3], 1)
        b.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    end)
    b:SetScript("OnLeave", function()
        b:SetBackdropColor(COL.dangerFill[1], COL.dangerFill[2], COL.dangerFill[3], 1)
        b:SetBackdropBorderColor(COL.danger[1], COL.danger[2], COL.danger[3], 1)
        b.fs:SetTextColor(COL.dangerInk[1], COL.dangerInk[2], COL.dangerInk[3])
    end)
    return b
end

-- The check a see-through colour shows over: light cells on the swatch's own
-- dark well, built on first use.
local function SwatchCheck(b, w, h)
    if b._check then return b._check end
    local cells, s, iw, ih = {}, 4, w - 2, h - 2
    for r = 0, math.ceil(ih / s) - 1 do
        for c = 0, math.ceil(iw / s) - 1 do
            if (r + c) % 2 == 0 then
                local t = b:CreateTexture(nil, "ARTWORK")
                t:SetTexture(WHITE)
                t:SetVertexColor(COL.faint[1], COL.faint[2], COL.faint[3], 1)
                t:SetPoint("TOPLEFT", 1 + c * s, -1 - r * s)
                t:SetSize(math.min(s, iw - c * s), math.min(s, ih - r * s))
                cells[#cells + 1] = t
            end
        end
    end
    b._check = cells
    return cells
end

function AT.MakeSwatch(parent, w, h)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    w, h = w or 24, h or 14
    b:SetSize(w, h); Skin(b, COL.well)
    b.tex = b:CreateTexture(nil, "OVERLAY")
    b.tex:SetTexture(WHITE)
    b.tex:SetPoint("TOPLEFT", 1, -1); b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    -- a: the opacity to show, over the check; nil draws the colour solid
    function b:SetColor(c, a)
        if a ~= nil or self._check then
            for _, t in ipairs(SwatchCheck(self, w, h)) do t:SetShown(a ~= nil) end
        end
        self.tex:SetVertexColor(c[1], c[2], c[3], a or 1)
    end
    b:SetScript("OnEnter", function() b:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    b:SetScript("OnLeave", function() b:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)
    return b
end

-- Chevron drawn from two rotated 1.5px bars, for dropdowns and tree carets.
-- :SetDown(true) points down, false points right; :SetDir("up" / "down" /
-- "left" / "right") points any way; :SetColor(c) tints it. Mouse-transparent.
function AT.MakeChevron(parent)
    local arrow = CreateFrame("Frame", nil, parent)
    arrow:SetSize(12, 12)
    local a1 = arrow:CreateTexture(nil, "OVERLAY")
    a1:SetTexture(WHITE); a1:SetSize(7, 1.5)
    local a2 = arrow:CreateTexture(nil, "OVERLAY")
    a2:SetTexture(WHITE); a2:SetSize(7, 1.5)
    function arrow:SetDown(down)
        a1:ClearAllPoints(); a2:ClearAllPoints()
        if down then
            a1:SetPoint("CENTER", -2, 0.5); a1:SetRotation(math.rad(-50))
            a2:SetPoint("CENTER", 2, 0.5); a2:SetRotation(math.rad(50))
        else
            -- the same shape turned a quarter: tip on the right
            a1:SetPoint("CENTER", -0.5, 2); a1:SetRotation(math.rad(-40))
            a2:SetPoint("CENTER", -0.5, -2); a2:SetRotation(math.rad(40))
        end
    end
    -- the two missing directions are the mirror images of SetDown's pair
    function arrow:SetDir(dir)
        if dir == "down" or dir == "right" then
            arrow:SetDown(dir == "down")
            return
        end
        a1:ClearAllPoints(); a2:ClearAllPoints()
        if dir == "up" then
            a1:SetPoint("CENTER", -2, -0.5); a1:SetRotation(math.rad(50))
            a2:SetPoint("CENTER", 2, -0.5); a2:SetRotation(math.rad(-50))
        else
            -- "left": tip on the left
            a1:SetPoint("CENTER", 0.5, 2); a1:SetRotation(math.rad(40))
            a2:SetPoint("CENTER", 0.5, -2); a2:SetRotation(math.rad(-40))
        end
    end
    function arrow:SetColor(c)
        a1:SetVertexColor(c[1], c[2], c[3], 1)
        a2:SetVertexColor(c[1], c[2], c[3], 1)
    end
    arrow:SetDown(true); arrow:SetColor(COL.chev)
    return arrow
end

-- Drag handle between two panes. axis "x": a 12-wide vertical strip dragged
-- sideways; "y": a 12-tall one dragged up and down. The caller anchors it and
-- gets cb.onStart(), cb.onDrag(delta) and cb.onStop(); delta is in the strip's
-- units from the press point, right and up positive.
function AT.MakeSplitter(parent, axis, cb)
    cb = cb or {}
    local s = CreateFrame("Frame", nil, parent)
    s:EnableMouse(true)
    if axis == "x" then s:SetWidth(12) else s:SetHeight(12) end
    s.line = s:CreateTexture(nil, "ARTWORK")
    s.dots = {}
    for i = -1, 1 do
        local d = s:CreateTexture(nil, "OVERLAY")
        d:SetSize(3, 3)
        if axis == "x" then d:SetPoint("CENTER", 0, i * 6)
        else d:SetPoint("CENTER", i * 6, 0) end
        s.dots[#s.dots + 1] = d
    end
    local function place()
        local px = AT.Hairline(s)
        s.line:ClearAllPoints()
        if axis == "x" then
            s.line:SetPoint("TOP", 0, 0); s.line:SetPoint("BOTTOM", 0, 0); s.line:SetWidth(px)
        else
            s.line:SetPoint("LEFT", 0, 0); s.line:SetPoint("RIGHT", 0, 0); s.line:SetHeight(px)
        end
    end
    local function paint(hot)
        local l = hot and COL.arc or COL.line
        s.line:SetColorTexture(l[1], l[2], l[3], 1)
        local c = hot and COL.arc or COL.faint
        for _, d in ipairs(s.dots) do d:SetColorTexture(c[1], c[2], c[3], hot and 1 or 0.85) end
    end
    place()
    paint(false)
    s:SetScript("OnShow", place)
    s:SetScript("OnEnter", function() paint(true) end)
    s:SetScript("OnLeave", function() if not s._drag then paint(false) end end)
    s:SetScript("OnMouseDown", function()
        s._drag = true
        paint(true)
        local x0, y0 = GetCursorPosition()
        local sc = s:GetEffectiveScale()
        if cb.onStart then cb.onStart() end
        s:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local d = ((axis == "x") and (x - x0) or (y - y0)) / sc
            if d ~= s._last then
                s._last = d
                if cb.onDrag then cb.onDrag(d) end
            end
        end)
    end)
    s:SetScript("OnMouseUp", function()
        s._drag, s._last = nil, nil
        s:SetScript("OnUpdate", nil)
        paint(false)
        if cb.onStop then cb.onStop() end
    end)
    return s
end

-- An item's words as drawn: translated unless the item says raw = true (a
-- name the player typed). Its value is never touched.
local function ItemText(it)
    if it.raw then return it.text end
    return Tr(it.text)
end

-- rows a list draws at once; a longer one scrolls, with a bar (AT.ListBar)
AT.LIST_ROWS = 18

function AT.MakeDropdown(owner, parent, w, itemsFn, get, set, onSelect)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or LAY.fieldW, 20); Skin(b, COL.well)
    local vf = b:CreateFontString(nil, "OVERLAY")
    vf:SetFont(AT.FONT, 11, "")
    vf:SetPoint("LEFT", 8, 0); vf:SetPoint("RIGHT", -18, 0); vf:SetJustifyH("LEFT")
    -- itemsFn() -> { {value=,text=}, ... }, re-read on every open. The field
    -- is one line: bounded text wraps by default and would spill over the box.
    vf:SetWordWrap(false)
    vf:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    local arrow = AT.MakeChevron(b)
    arrow:SetPoint("RIGHT", -5, 0)
    b:SetScript("OnEnter", function() b:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    b:SetScript("OnLeave", function() b:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)

    -- With no w, the field fits the longest option name plus insets, clamped
    -- to 80-300 so a runaway name can't eat the row. The pullout copies the
    -- field width.
    local function SizeToItems(items)
        if w then return end
        local fs = AT._measureFS
        if not fs then
            fs = UIParent:CreateFontString(nil, "ARTWORK")
            fs:SetFont(AT.FONT, 11, ""); fs:Hide()
            AT._measureFS = fs
        end
        local widest = 0
        for _, it in ipairs(items or itemsFn() or {}) do
            fs:SetText(ItemText(it) or "")
            local tw = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth())
                or fs:GetStringWidth() or 0
            if tw > widest then widest = tw end
        end
        -- The insets take 26 (8 text + 18 chevron): round up and keep a few
        -- pixels of slack so the text never touches the bound.
        local want = math.ceil(widest) + 30
        if want < 80 then want = 80 end
        if want > 300 then want = 300 end
        -- a narrow column may hold it shorter (_capW, the layout's)
        b._fullW = want
        b:SetWidth(math.min(want, b._capW or want))
    end

    -- Re-reads the value and re-sizes to the current items: a list that
    -- depends on the selected record holds only a placeholder at build time.
    -- LayoutPage calls this on every sync through row._sync.
    function b.Refresh()
        local cur = get()
        local items = itemsFn() or {}
        SizeToItems(items)
        for _, it in ipairs(items) do
            if it.value == cur then vf:SetText(ItemText(it)) return end
        end
        vf:SetText(cur ~= nil and tostring(cur) or "")
    end
    b.Refresh()

    b:SetScript("OnClick", function()
        if AT.openDropdown and AT.openDropdown._owner == b then AT.CloseDropdown() return end
        AT.CloseDropdown()
        local items = itemsFn() or {}
        SizeToItems(items)
        local vis = math.min(#items, AT.LIST_ROWS)
        local list = CreateFrame("Frame", nil, owner, "BackdropTemplate")
        list:SetFrameLevel(owner:GetFrameLevel() + 30)
        list:SetWidth(math.max(b:GetWidth() or 0, b._fullW or 0)); list:SetHeight(vis * 20 + 2)
        Skin(list, COL.panel, COL.focus)
        list:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -1)
        list._owner = b
        list:SetClampedToScreen(true)
        list:EnableMouse(true); list:EnableMouseWheel(true)
        local off, maxOff = 0, math.max(0, #items - vis)
        -- the pick in the middle, so the rows above it show too
        for i, it in ipairs(items) do
            if it.value == get() then off = math.min(maxOff, math.max(0, i - math.ceil(vis / 2))) end
        end
        local rows, bar = {}, nil
        local textR = (maxOff > 0) and -(AT.ScrollW + 6) or -6
        for i = 1, vis do
            local ib = CreateFrame("Button", nil, list)
            ib:SetHeight(20)
            ib:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
            ib:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * 20)
            ib:SetHighlightTexture(WHITE)
            ib:GetHighlightTexture():SetVertexColor(COL.arcDeep[1], COL.arcDeep[2], COL.arcDeep[3], 0.5)
            ib.t = ib:CreateFontString(nil, "OVERLAY")
            ib.t:SetFont(AT.FONT, 11, "")
            ib.t:SetPoint("LEFT", 8, 0); ib.t:SetPoint("RIGHT", textR, 0); ib.t:SetJustifyH("LEFT")
            ib.t:SetWordWrap(false)
            -- a tick box for items that carry check (a list of several picks)
            ib.box = CreateFrame("Frame", nil, ib, "BackdropTemplate")
            ib.box:SetSize(12, 12); ib.box:SetPoint("LEFT", 7, 0); Skin(ib.box, COL.well, COL.line2)
            ib.tick = ib.box:CreateTexture(nil, "OVERLAY")
            ib.tick:SetAtlas("checkmark-minimal"); ib.tick:SetDesaturated(true)
            ib.tick:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            ib.tick:SetSize(14, 14); ib.tick:SetPoint("CENTER")
            rows[i] = ib
        end
        local function draw()
            for i = 1, vis do
                local it, ib = items[i + off], rows[i]
                if it then
                    ib.t:SetText(ItemText(it))
                    local multi = it.check ~= nil
                    ib.box:SetShown(multi)
                    ib.tick:SetShown(it.check == true)
                    ib.t:SetPoint("LEFT", multi and 25 or 8, 0)
                    if (multi and it.check) or (not multi and it.value == get()) then ib.t:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
                    else ib.t:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]) end
                    ib:SetScript("OnClick", function()
                        set(it.value); b.Refresh()
                        -- a tick list stays open: each click ticks or unticks one
                        if multi and AT.openDropdown == list then
                            items = itemsFn() or {}
                            draw()
                        else
                            AT.CloseDropdown()
                        end
                        if onSelect then onSelect(it.value) end
                    end)
                    ib:Show()
                else ib:Hide() end
            end
            if bar then bar.Paint() end
        end
        local function go(n)
            off = math.min(maxOff, math.max(0, n)); draw()
        end
        list:SetScript("OnMouseWheel", function(_, d) go(off - d * 3) end)
        if maxOff > 0 then
            bar = AT.ListBar(list, function() return off, maxOff, vis, 20 end, go)
        end
        draw()
        list._rows, list._bar = rows, bar
        AT.openDropdown = list
    end)
    return b
end

-- Window chrome

-- Scroll bar width, a pick read when windows are built. Thin is the original
-- bar; a wider one grows inward, so pages and lists keep that much more room
-- on their right (AT.ScrollExtra).
AT.SCROLL_SIZES = { thin = 5, normal = 7, wide = 10 }
AT.ScrollW = AT.SCROLL_SIZES.normal
function AT.UseScrollWidth(key)
    AT.ScrollW = AT.SCROLL_SIZES[key] or AT.SCROLL_SIZES.normal
end
function AT.ScrollExtra() return AT.ScrollW - AT.SCROLL_SIZES.thin end

-- Mouse drag for a scroll bar, shared by MakeScroll and MakeScrollable. geo()
-- returns the numbers the last paint drew with (max offset, thumb travel,
-- thumb height, offset); scrollTo(off) is the scroll's own setter, so all that
-- follows the wheel follows a drag too. The strip is a click target 7 wider than
-- the track (padL / padR past its edges) and draws nothing.
local function WireScrollDrag(track, thumb, padL, padR, geo, scrollTo, wheel)
    local hit = CreateFrame("Frame", nil, track)
    hit:SetPoint("TOPLEFT", track, "TOPLEFT", -padL, 0)
    hit:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", padR, 0)
    hit:EnableMouse(true)
    -- A mouse-enabled strip may swallow the wheel: hand it to the scroll.
    hit:EnableMouseWheel(true)
    hit:SetScript("OnMouseWheel", function(_, d) wheel(d) end)
    local hover, dragging, top, es, grab = false, false, 0, 1, 0
    local function Paint()
        local c, a = COL.fill, 0.8
        if hover or dragging then c, a = COL.arc, 1 end
        thumb:SetVertexColor(c[1], c[2], c[3], a)
    end
    local function Stop()
        if not dragging then return end
        dragging = false
        hit:SetScript("OnUpdate", nil)
        Paint()
    end
    -- The thumb's top goes to the cursor less the grab point. The offset is
    -- snapped to whole device pixels so the content rests crisp after a drag;
    -- scrollTo clamps it to the ends.
    local function Follow()
        local over, travel = geo()
        if over <= 0 or travel <= 0 then return Stop() end
        local _, cy = GetCursorPosition()
        local px = AT.Px(track)
        scrollTo(math.floor((top - cy / es - grab) / travel * over / px + 0.5) * px)
    end
    -- Polled only while a drag runs: a release outside the strip or the
    -- window still ends it.
    local function Tick()
        if not IsMouseButtonDown("LeftButton") then return Stop() end
        Follow()
    end
    hit:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        AT.CloseDropdownOutside(track)
        local over, travel, th, off = geo()
        es, top = track:GetEffectiveScale(), track:GetTop()
        if over <= 0 or travel <= 0 or not (es and es > 0 and top) then return end
        local _, cy = GetCursorPosition()
        grab = top - cy / es - travel * (off / over)
        dragging = true
        -- Off the thumb: its middle jumps to the click and drags from there.
        if grab < 0 or grab > th then
            grab = th / 2
            Follow()
        end
        Paint()
        hit:SetScript("OnUpdate", Tick)
    end)
    hit:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then Stop() end
    end)
    hit:SetScript("OnEnter", function() hover = true; Paint() end)
    hit:SetScript("OnLeave", function() hover = false; Paint() end)
    hit:SetScript("OnHide", function() hover = false; Stop(); Paint() end)
    return hit
end

-- Scroll region: a plain ScrollFrame with a thin track and a thumb shown only
-- on overflow. Returns host, content: set the content's height after laying
-- out its children, then call host:UpdateScroll(). Pass an existing region (a
-- multiline EditBox) as child to scroll it instead of a new frame.
-- The bar of a list that draws only some of its rows: it shows there is more,
-- and drags. state() returns the rows above, the rows that do not fit, the rows
-- drawn and a row's height; go(n) puts n rows above. The list calls Paint.
function AT.ListBar(list, state, go)
    local track = CreateFrame("Frame", nil, list, "BackdropTemplate")
    track:SetWidth(AT.ScrollW)
    track:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -2)
    track:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -2, 2)
    Skin(track, COL.well, COL.well)
    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(COL.fill[1], COL.fill[2], COL.fill[3], 0.8)
    -- what the last paint drew, for the drag
    local sb = { over = 0, travel = 0, th = 0, off = 0, rowH = 1 }
    local hit = WireScrollDrag(track, thumb, 5, 2,
        function() return sb.over, sb.travel, sb.th, sb.off * sb.rowH end,
        function(v) go(math.floor(v / sb.rowH + 0.5)) end,
        function(d) go(sb.off - d * 3) end)
    track.thumb, track.hit = thumb, hit
    function track.Paint()
        local off, more, vis, rowH = state()
        if more <= 0 then
            sb.over = 0
            track:Hide()
            return
        end
        -- over the rows, which are the list's own children
        track:SetFrameLevel(list:GetFrameLevel() + 3)
        hit:SetFrameLevel(track:GetFrameLevel() + 1)
        local h = (list:GetHeight() or 0) - 4
        local th = math.max(20, h * vis / (vis + more))
        sb.over, sb.travel, sb.th, sb.off, sb.rowH = more * rowH, h - th, th, off, rowH
        local y = -(h - th) * off / more
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", 0, y)
        thumb:SetPoint("TOPRIGHT", 0, y)
        track:Show()
    end
    return track
end

-- The x at a search box's right end, there while the box holds words: a click
-- empties it and leaves the cursor in it. Call it after the box's SetScripts,
-- which would drop its hook; left is the box's own text inset (6).
function AT.ClearX(eb, left)
    local x = CreateFrame("Button", nil, eb)
    x:SetSize(20, 20)
    x:SetPoint("RIGHT", 0, 0)
    local fs = x:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 12, "")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText("x")
    local function Ink(c) fs:SetTextColor(c[1], c[2], c[3]) end
    Ink(COL.dim)
    x:SetScript("OnEnter", function() Ink(COL.arc) end)
    x:SetScript("OnLeave", function() Ink(COL.dim) end)
    x:SetScript("OnClick", function()
        eb:SetText("")
        eb:SetFocus()
    end)
    eb:SetTextInsets(left or 6, 20, 0, 0)
    local function Sync() x:SetShown((eb:GetText() or "") ~= "") end
    eb:HookScript("OnTextChanged", Sync)
    Sync()
    eb._clearX = x
    return x
end

function AT.MakeScroll(parent, child)
    local host = CreateFrame("ScrollFrame", nil, parent)
    local content = child or CreateFrame("Frame", nil, host)
    if not child then content:SetSize(1, 1) end
    host:SetScrollChild(content)
    local track = CreateFrame("Frame", nil, host, "BackdropTemplate")
    track:SetWidth(AT.ScrollW)
    track:SetPoint("TOPRIGHT", host, "TOPRIGHT", 2, 0)
    track:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 2, 0)
    Skin(track, COL.well, COL.well)
    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(COL.fill[1], COL.fill[2], COL.fill[3], 0.8)
    thumb:SetPoint("TOPLEFT", 0, 0)
    thumb:SetPoint("TOPRIGHT", 0, 0)
    track:Hide()
    -- One way to move it: the wheel and the bar's drag both land here.
    local function ScrollTo(cur)
        local over = (content:GetHeight() or 0) - (host:GetHeight() or 0)
        if over <= 0 then return end
        if cur < 0 then cur = 0 elseif cur > over then cur = over end
        host:SetVerticalScroll(cur)
        host:UpdateScroll()
        AT.CloseDropdownOutside(host)
    end
    local function Wheel(delta)
        ScrollTo((host:GetVerticalScroll() or 0) - delta * 32)
    end
    -- what the last paint drew, for the drag
    local sb = { over = 0, travel = 0, th = 0 }
    -- centred on the track: a ScrollFrame clips only its scroll child
    local hit = WireScrollDrag(track, thumb, 3.5, 3.5,
        function() return sb.over, sb.travel, sb.th, host:GetVerticalScroll() or 0 end,
        ScrollTo, Wheel)
    host._atScroll = { track = track, thumb = thumb, hit = hit }
    function host:UpdateScroll()
        local viewH = host:GetHeight() or 0
        local contentH = content:GetHeight() or 0
        local over = contentH - viewH
        if over <= 1 or viewH <= 0 then
            host:SetVerticalScroll(0)
            track:Hide()
            sb.over = 0
            return
        end
        track:Show()
        hit:SetFrameLevel(track:GetFrameLevel() + 1)
        local cur = math.min(host:GetVerticalScroll() or 0, over)
        if cur < 0 then cur = 0 end
        host:SetVerticalScroll(cur)
        local thumbH = math.max(20, viewH * (viewH / contentH))
        sb.over, sb.travel, sb.th = over, viewH - thumbH, thumbH
        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", 0, -(viewH - thumbH) * (cur / over))
        thumb:SetPoint("TOPRIGHT", 0, -(viewH - thumbH) * (cur / over))
    end
    host:EnableMouseWheel(true)
    host:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
    host:SetScript("OnSizeChanged", function() host:UpdateScroll() end)
    return host, content
end

function AT.CreateWindow(globalName, opts)
    opts = opts or {}
    local minW, minH = opts.minW or 400, opts.minH or 480
    local p = CreateFrame("Frame", globalName, UIParent, "BackdropTemplate")
    p:SetSize(math.max(minW, opts.w or 460), math.max(minH, opts.h or 540))
    p:SetPoint("CENTER", 0, 40)
    -- Pages clip rather than scroll, so minW / minH matter. The design size
    -- drives this window's own fit and clamp (AT.FitScale).
    p._designW = math.max(minW, opts.w or 460)
    p._designH = math.max(minH, opts.h or 540)
    -- opts.scaleH: the height the scale is fitted for; the size and resize
    -- bounds stay as given
    p._scaleH = opts.scaleH
    p:SetScale(AT.ScaleFor(p))
    AT.windows[#AT.windows + 1] = p
    p:RegisterEvent("UI_SCALE_CHANGED")
    p:RegisterEvent("DISPLAY_SIZE_CHANGED")
    p:SetScript("OnEvent", function(self)
        -- the screen itself changed, so the clamp has to be recomputed
        self:SetScale(AT.ScaleFor(self))
        if self:IsShown() then AT.SnapWindow(self) end
    end)
    p:SetFrameStrata("DIALOG"); p:SetToplevel(true); p:SetClampedToScreen(true)
    p:SetMovable(true); p:EnableMouse(true); p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", AT.StartDrag)
    p:SetScript("OnDragStop", AT.StopDrag)
    p:SetScript("OnMouseDown", AT.CloseDropdown)
    p:SetScript("OnHide", AT.CloseDropdown)
    p:SetScript("OnShow", function(self) AT.SnapWindow(self) end)
    Skin(p, COL.bg, COL.line2)
    if globalName then tinsert(UISpecialFrames, globalName) end

    local bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(30)
    Skin(bar, COL.panel)
    local t1 = bar:CreateFontString(nil, "OVERLAY")
    t1:SetFont(AT.FONT, 14, ""); t1:SetPoint("LEFT", 12, 0)
    t1:SetText(Tr(opts.title) or AT.Brand("Arc", " Addon"))
    if opts.version then
        local ver = bar:CreateFontString(nil, "OVERLAY")
        ver:SetFont(AT.FONT, 10, "")
        ver:SetPoint("LEFT", t1, "RIGHT", 8, -1)
        ver:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        ver:SetText(opts.version)
    end
    local close = CreateFrame("Button", nil, bar, "BackdropTemplate")
    close:SetSize(18, 18); close:SetPoint("RIGHT", -6, 0); Skin(close, COL.well, COL.line2)
    local cx = close:CreateFontString(nil, "OVERLAY")
    cx:SetFont(AT.FONT, 12, ""); cx:SetPoint("CENTER", 0, 0); cx:SetText("x")
    cx:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    close:SetScript("OnEnter", function()
        cx:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
        close:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    end)
    close:SetScript("OnLeave", function()
        cx:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        close:SetBackdropBorderColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
    end)
    close:SetScript("OnClick", function() p:Hide() end)
    p.titleBar, p.titleText = bar, t1

    if opts.resizable ~= false then
        p:SetResizable(true)
        if p.SetResizeBounds then p:SetResizeBounds(minW, minH, opts.maxW or 900, opts.maxH or 1000) end
        local grip = CreateFrame("Button", nil, p)
        grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -2, 2); grip:EnableMouse(true)
        local gt = grip:CreateTexture(nil, "OVERLAY")
        gt:SetAllPoints(); gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        gt:SetVertexColor(COL.faint[1], COL.faint[2], COL.faint[3], 0.8)
        grip:SetScript("OnEnter", function() gt:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1) end)
        grip:SetScript("OnLeave", function() gt:SetVertexColor(COL.faint[1], COL.faint[2], COL.faint[3], 0.8) end)
        local sizing
        grip:SetScript("OnMouseDown", function()
            AT.CloseDropdown()
            -- Pin the top-left first: a CENTER-anchored frame grows
            -- symmetrically, so sizing from the corner would lurch the window.
            local l, t = p:GetLeft(), p:GetTop()
            if l and t then
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
            end
            -- Manual sizing instead of StartSizing: on a scaled window the
            -- client can compute StartSizing's grab offset in the wrong
            -- coordinate space, and the frame balloons as the drag begins.
            local cx, cy = GetCursorPosition()
            sizing = { w = p:GetWidth(), h = p:GetHeight(), x = cx, y = cy }
            local maxW, maxH = opts.maxW or 900, opts.maxH or 1000
            grip:SetScript("OnUpdate", function()
                if not sizing then return end
                local nx, ny = GetCursorPosition()
                local es = p:GetEffectiveScale()
                if not es or es <= 0 then return end
                local w = sizing.w + (nx - sizing.x) / es
                local h = sizing.h - (ny - sizing.y) / es
                if w < minW then w = minW elseif w > maxW then w = maxW end
                if h < minH then h = minH elseif h > maxH then h = maxH end
                -- whole pixels, so the edges and what hangs off them step
                -- together, as a drag does
                p:SetSize(AT.PixelSize(p, w), AT.PixelSize(p, h))
            end)
        end)
        grip:SetScript("OnMouseUp", function()
            grip:SetScript("OnUpdate", nil)
            sizing = nil
            AT.SnapWindow(p)
            if opts.onResize then opts.onResize(p:GetWidth(), p:GetHeight()) end
            if p.RefreshActive then p:RefreshActive() end
        end)
    end
    AT.DressWindow(p)
    -- Frames are created shown, so a toggle-style opener would close the new
    -- window at once. It starts hidden; the caller shows it.
    p:Hide()
    return p
end

-- Chip tabs on one continuous cyan line. tabs = { "General", "Alerts" }; the
-- caller makes each pages[name] with NewPage. Returns select(name). A chip
-- shows its name through AT.L; p._tabs, pages and select keep the name.
function AT.AddTabs(p, tabs, pages, y)
    y = y or -34
    p._tabs = {}
    local x = 10
    local under = AT.LOOK.tabs == "underline"
    local folder = AT.LOOK.tabs == "folder"
    local function repaint(active)
        for name, d in pairs(p._tabs) do
            local sel = (name == active)
            pages[name]:SetShown(sel)
            if under then
                -- the words on the window, the open one underlined
                local c = sel and COL.ink or COL.dim
                d.fs:SetTextColor(c[1], c[2], c[3])
                d.ul:SetShown(sel)
                if sel and pages[name].Refresh then pages[name]:Refresh() end
            elseif folder then
                -- the open tab joined to its page over the line, the rest words
                local c = sel and COL.ink or COL.dim
                d.fs:SetTextColor(c[1], c[2], c[3])
                if sel then
                    Skin(d.chip, COL.panel, COL.line2)
                    local e = d.chip._atEdges
                    for _, t in pairs(e) do t:Show() end
                    e.bottom:Hide()
                    e.top:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
                    e.top:SetHeight(2)
                    if pages[name].Refresh then pages[name]:Refresh() end
                else
                    -- a closed tab set back: the well's fill, line2 edges,
                    -- its foot the line's colour
                    Skin(d.chip, COL.well, COL.line2)
                    local e = d.chip._atEdges
                    for _, t in pairs(e) do t:Show() end
                    e.bottom:SetVertexColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
                end
            elseif sel then
                Skin(d.chip, COL.panel, COL.arc)
                d.fs:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
                if pages[name].Refresh then pages[name]:Refresh() end
            else
                Skin(d.chip, COL.well, COL.line)
                d.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
            end
        end
        p._activeTab = active
    end
    local function select(name) repaint(name) end
    for _, name in ipairs(tabs) do
        local tb = CreateFrame("Button", nil, p, "BackdropTemplate")
        tb:SetHeight(24)
        local fs = tb:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 12, ""); fs:SetPoint("CENTER"); fs:SetText(Tr(name))
        tb:SetWidth(math.max(70, (fs:GetStringWidth() or 40) + 22))
        tb:SetPoint("TOPLEFT", x, y); x = x + tb:GetWidth() + 3
        tb:SetScript("OnClick", function() AT.CloseDropdown(); select(name) end)
        -- a closed folder tab lifts under the mouse; its foot stays the line
        local function Hover(on)
            local e = tb._atEdges
            if folder and e then
                local f, c = on and COL.head or COL.well, on and COL.steel or COL.line2
                tb:SetBackdropColor(f[1], f[2], f[3], 1)
                for _, t in ipairs({ e.top, e.left, e.right }) do t:SetVertexColor(c[1], c[2], c[3], 1) end
            elseif not under then
                local c = on and COL.focus or COL.line
                tb:SetBackdropBorderColor(c[1], c[2], c[3], 1)
            end
        end
        tb:SetScript("OnEnter", function()
            if p._activeTab ~= name then
                Hover(true)
                fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
            end
        end)
        tb:SetScript("OnLeave", function()
            if p._activeTab ~= name then
                Hover(false)
                fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
            end
        end)
        p._tabs[name] = { chip = tb, fs = fs }
        if under then
            local ul = tb:CreateTexture(nil, "OVERLAY")
            ul:SetTexture(WHITE)
            ul:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            ul:SetPoint("BOTTOMLEFT", 0, 0); ul:SetPoint("BOTTOMRIGHT", 0, 0)
            ul:SetHeight(2)
            ul:Hide()
            p._tabs[name].ul = ul
        end
    end
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    -- folder tabs: the line runs under the tabs' last row, so the open one
    -- (a child, drawn over it) breaks it where it joins its page
    local lc = folder and COL.line2 or COL.rule
    line:SetVertexColor(lc[1], lc[2], lc[3], 1)
    local ly = folder and (y - 23) or (y - 25)
    line:SetPoint("TOPLEFT", 10, ly); line:SetPoint("TOPRIGHT", -10, ly)
    line:SetHeight(1)
    p.SelectTab = select
    function p:RefreshActive()
        if self._activeTab and pages[self._activeTab] and pages[self._activeTab].Refresh then
            pages[self._activeTab]:Refresh()
        end
    end
    return select
end

-- Row engine

function AT.NewPage(parent)
    local pg = CreateFrame("Frame", nil, parent)
    -- One flat panel-colored body per page, so section boxes nest inside it
    -- instead of floating on the bare window background.
    pg._bg = pg:CreateTexture(nil, "BACKGROUND", nil, -8)
    pg._bg:SetTexture(WHITE)
    pg._bg:SetVertexColor(COL.panel[1], COL.panel[2], COL.panel[3], 1)
    pg._bg:SetAllPoints()
    pg._rows, pg._sections, pg._curSection = {}, {}, nil
    function pg:Refresh() AT.LayoutPage(self) end
    pg:Hide()
    return pg
end

function AT.AddRow(pg, h, visibleFn)
    local sec = pg._curSection
    local flows = sec == nil and pg._rowsFlow == true
    local row = CreateFrame("Frame", nil, (sec and sec.box) or (flows and AT.PageBody(pg)) or pg)
    h = h or LAY.rowH
    row:SetHeight(h); row._h = h; row._visibleFn = visibleFn
    -- The row's page, so a control that had to guess its size on the first
    -- pass (a tab strip) can ask for the next-frame re-pass.
    row._pg = pg
    row._ctrlX = (sec and sec.ctrlX) or LAY.ctrl
    row._sec, row._flows = sec, flows
    if sec then sec.rows[#sec.rows + 1] = row else pg._rows[#pg._rows + 1] = row end
    return row
end

-- A button (or any piece) after a row's control: placed there, and counted when
-- the section's column is measured, so a narrow column never cuts it off.
function AT.RowTrail(row, b, gap)
    local list = row._colTrails or {}
    local prev = list[#list]
    gap = gap or 6
    b:SetPoint("LEFT", prev and prev.b or row._colCtrl, "RIGHT", gap, 0)
    list[#list + 1] = { b = b, gap = gap }
    row._colTrails = list
end
-- what trails a row's control: the width its builder names, and its buttons
local function TrailW(r)
    local w = r._colTrail or 0
    for _, t in ipairs(r._colTrails or {}) do
        if t.b:IsShown() then w = w + t.gap + (t.b:GetWidth() or 0) end
    end
    return w
end

-- The width a row has for its own layout: its section's, not the page's, so a
-- row in one of two columns fits its column. nil until a width is known.
function AT.RowRoom(row)
    local w = row._sec and row._sec._boxW
    if not w then
        w = row._pg and row._pg:GetWidth() or 0
        if w < 60 then return nil end
        w = w - 12
    end
    return w - 12
end

function AT.RowLabel(row, text)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 12, ""); fs:SetPoint("LEFT", 10, 0)
    fs:SetWordWrap(false); fs:SetJustifyH("LEFT")
    fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]); fs:SetText(Tr(text))
    -- the column pass may wrap it (LayRows): its anchors are known
    fs._atRowLabel = true
    return fs
end

-- The one-version "new" mark: a small cyan-outlined word for a tab chip, a
-- card or a row; the caller anchors it. SetText sizes it to the text in whole
-- units and returns the width, plus true when the text measured 0 (a guess).
function AT.NewChip(parent, text)
    local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    c:SetHeight(14)
    Skin(c, { 0, 0, 0, 0 }, COL.arc)
    c.fs = c:CreateFontString(nil, "OVERLAY")
    c.fs:SetFont(AT.FONT, 8, "")
    c.fs:SetPoint("CENTER", 0, 0)
    AT.PaintPill(c, c.fs, COL.arc)
    function c:SetText(t)
        t = Tr(t or "NEW")
        local fs = self.fs
        fs:SetText(t)
        local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth())
            or fs:GetStringWidth() or 0
        local guessed = false
        if type(w) ~= "number" or w <= 0 then
            w = TextLen(t) * 8 * 0.62
            guessed = true
        end
        local cw = math.ceil(w) + 8
        self:SetWidth(cw)
        return cw, guessed
    end
    c:SetText(text)
    return c
end

-- Tab strip: chips on one cyan line. Unselected chips sit under the line (+1)
-- so it hides their bottom edges; the selected one sits above it (+3) with no
-- bottom edge, opening into the page below. Chips wrap when the strip is too
-- narrow. Set() is pooled and idempotent: call it from a _sync.
-- Set(names, active, onClick, fontSize, badges): optional badges map a chip's
-- name to a mark inside it. Chips show names through AT.L; all else keys on them.
function AT.TabRow(parent)
    local strip = CreateFrame("Frame", nil, parent)
    strip._tabs = {}
    -- tabs that stay in view can be clicked far down a page: the next one
    -- opens at its top
    local function ToTop()
        if AT.Held(parent) then parent._pg._scrollOff = 0 end
    end
    strip._lineF = CreateFrame("Frame", nil, strip)
    strip._lineF:SetPoint("TOPLEFT", 0, -23)
    strip._lineF:SetPoint("TOPRIGHT", 0, -23)
    strip._lineF:SetHeight(1)
    strip._line = strip._lineF:CreateTexture(nil, "OVERLAY")
    strip._line:SetTexture(WHITE)
    strip._line:SetAllPoints()
    -- folder tabs sit on the brighter line their open tab's sides share
    local lc = (AT.LOOK.tabs == "folder") and COL.line2 or COL.rule
    strip._line:SetVertexColor(lc[1], lc[2], lc[3], (AT.LOOK.tabs == "chip") and 0.9 or 1)
    local function Edge(t)
        local e = t:CreateTexture(nil, "OVERLAY")
        e:SetTexture(WHITE)
        return e
    end
    -- Underline tabs keep every chip's size, place and level but draw no fill
    -- or edges: the words sit on the page, the open one over a 2px accent bar.
    local function Bare(tb, on)
        tb.bg:Hide()
        for _, e in ipairs({ tb.eL, tb.eT, tb.eR, tb.eB }) do e:Hide() end
        if not tb.ul then
            tb.ul = tb:CreateTexture(nil, "OVERLAY")
            tb.ul:SetTexture(WHITE)
            tb.ul:SetPoint("BOTTOMLEFT", 0, 0)
            tb.ul:SetPoint("BOTTOMRIGHT", 0, 0)
            tb.ul:SetHeight(2)
        end
        tb.ul:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
        tb.ul:SetShown(on)
    end
    -- Folder tabs: an idle tab is a closed tab set back behind the page, so
    -- it reads as something to pick and never as the page itself: the well's
    -- darker fill (the open tab wears the page's), a line2 top and sides, and
    -- the strip's line, drawn over it, closes its foot. Under the mouse it
    -- comes forward: the header band's fill, steel edges, ink words.
    local function FolderIdle(tb, hot)
        if tb.ul then tb.ul:Hide() end
        local f = hot and COL.head or COL.well
        tb.bg:SetVertexColor(f[1], f[2], f[3], 1)
        tb.bg:Show()
        local hw = AT.Hairline(tb)
        tb.eL:SetWidth(hw); tb.eR:SetWidth(hw); tb.eT:SetHeight(hw)
        local e = hot and COL.steel or COL.line2
        for _, x in ipairs({ tb.eL, tb.eT, tb.eR }) do
            x:SetVertexColor(e[1], e[2], e[3], 1)
            x:Show()
        end
        tb.eB:Hide()
        local c = hot and COL.ink or COL.dim
        tb.fs:SetTextColor(c[1], c[2], c[3])
    end
    local function PaintIdle(tb)
        if tb._active then return end
        if AT.LOOK.tabs == "folder" then
            FolderIdle(tb, false)
            return
        end
        if AT.LOOK.tabs == "underline" then
            Bare(tb, false)
            tb.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
            return
        end
        tb.bg:SetVertexColor(COL.well[1], COL.well[2], COL.well[3], 1)
        tb.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        for _, e in ipairs({ tb.eL, tb.eT, tb.eR, tb.eB }) do
            e:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1)
            e:Show()
        end
    end
    function strip:Set(names, active, onClick, fontSize, badges)
        self._lineF:SetFrameLevel(self:GetFrameLevel() + 2)
        -- The selected chip's fill: the window bg, or set strip._openFill =
        -- COL.panel when the strip sits on a panel-bodied page.
        local open = self._openFill or COL.bg
        local chipH = 24
        local x, rowY = 0, 0
        -- On the first layout pass the strip has no width yet, so walk up the
        -- parents. Only the strip's own width is reliable: a parent's can be
        -- wider, and the 500 fallback is a number. Either counts as a guess.
        local maxW, guessed
        local probe = self
        for depth = 1, 4 do
            if not probe then break end
            local w = probe:GetWidth()
            if w and w > 50 then
                maxW = w
                if depth > 1 then guessed = true end
                break
            end
            probe = probe:GetParent()
        end
        if not maxW then guessed = true end
        maxW = (maxW or 500) - 4
        for i = 1, math.max(#names, #self._tabs) do
            local name, tb = names[i], self._tabs[i]
            if name and not tb then
                tb = CreateFrame("Button", nil, self)
                tb.bg = tb:CreateTexture(nil, "BACKGROUND")
                tb.bg:SetTexture(WHITE)
                tb.bg:SetAllPoints()
                tb.fs = tb:CreateFontString(nil, "OVERLAY")
                tb.fs:SetPoint("CENTER", 0, 0)
                tb.eL, tb.eT, tb.eR, tb.eB = Edge(tb), Edge(tb), Edge(tb), Edge(tb)
                tb.eL:SetPoint("TOPLEFT"); tb.eL:SetPoint("BOTTOMLEFT"); tb.eL:SetWidth(1)
                tb.eT:SetPoint("TOPLEFT"); tb.eT:SetPoint("TOPRIGHT"); tb.eT:SetHeight(1)
                tb.eR:SetPoint("TOPRIGHT"); tb.eR:SetPoint("BOTTOMRIGHT"); tb.eR:SetWidth(1)
                tb.eB:SetPoint("BOTTOMLEFT"); tb.eB:SetPoint("BOTTOMRIGHT"); tb.eB:SetHeight(1)
                self._tabs[i] = tb
            end
            if tb then
                if name then
                    tb:SetHeight(chipH)
                    tb.fs:SetFont(AT.FONT, fontSize or 12, "")
                    local shown = Tr(name)
                    tb.fs:SetText(shown)
                    -- A FontString can measure 0 right after SetFont:
                    -- estimate, and count it as a guess.
                    local sw = tb.fs:GetStringWidth()
                    if type(sw) == "number" and sw <= 0 then
                        sw = TextLen(shown) * (fontSize or 12) * 0.55
                        guessed = true
                    end
                    local w = math.floor((sw or 40) + 24 + 0.5)
                    -- A mark widens its chip rather than squeezing the label:
                    -- the label keeps the left inset, the mark the right one.
                    local badge = badges and badges[name]
                    if badge then
                        tb.badge = tb.badge or AT.NewChip(tb)
                        local bw, bGuess = tb.badge:SetText(badge)
                        if bGuess then guessed = true end
                        w = w + 4 + bw
                        tb.fs:ClearAllPoints()
                        tb.fs:SetPoint("LEFT", 12, 0)
                        tb.badge:ClearAllPoints()
                        tb.badge:SetPoint("RIGHT", -12, 0)
                        tb.badge:Show()
                        tb._badged = true
                    elseif tb._badged then
                        -- a pooled chip that wore a mark goes back to plain
                        tb.badge:Hide()
                        tb.fs:ClearAllPoints()
                        tb.fs:SetPoint("CENTER", 0, 0)
                        tb._badged = nil
                    end
                    tb:SetWidth(w)
                    if x + w > maxW and x > 0 then x = 0; rowY = rowY - (chipH + 4) end
                    tb:ClearAllPoints()
                    tb:SetPoint("TOPLEFT", x, rowY)
                    x = x + w + 5
                    local on = (name == active)
                    tb._active = on
                    tb:SetFrameLevel(self:GetFrameLevel() + (on and 3 or 1))
                    -- over the chip's own fill whatever level the chip took
                    if tb._badged then tb.badge:SetFrameLevel(tb:GetFrameLevel() + 1) end
                    if on and AT.LOOK.tabs == "underline" then
                        Bare(tb, true)
                        tb.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
                    elseif on and AT.LOOK.tabs == "folder" then
                        -- a tab joined to its page: the page's fill under it,
                        -- line2 sides, a 2px accent top and no bottom edge
                        if tb.ul then tb.ul:Hide() end
                        tb.bg:SetVertexColor(open[1], open[2], open[3], 1)
                        tb.bg:Show()
                        tb.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
                        local hw = AT.Hairline(tb)
                        tb.eL:SetWidth(hw); tb.eR:SetWidth(hw); tb.eT:SetHeight(2)
                        tb.eL:SetVertexColor(COL.line2[1], COL.line2[2], COL.line2[3], 1); tb.eL:Show()
                        tb.eR:SetVertexColor(COL.line2[1], COL.line2[2], COL.line2[3], 1); tb.eR:Show()
                        tb.eT:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1); tb.eT:Show()
                        tb.eB:Hide()
                    elseif on then
                        -- open bottom: fill continuous with whatever sits
                        -- under the line, arc side/top edges
                        tb.bg:SetVertexColor(open[1], open[2], open[3], 1)
                        tb.fs:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
                        tb.eL:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1); tb.eL:Show()
                        tb.eT:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1); tb.eT:Show()
                        tb.eR:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1); tb.eR:Show()
                        tb.eB:Hide()
                    else
                        PaintIdle(tb)
                    end
                    tb:SetScript("OnClick", function()
                        AT.CloseDropdown()
                        ToTop()
                        if onClick then onClick(name) end
                    end)
                    tb:SetScript("OnEnter", function(s)
                        if not s._active and AT.LOOK.tabs == "folder" then
                            FolderIdle(s, true)
                        elseif not s._active then
                            if AT.LOOK.tabs == "chip" then
                                for _, e in ipairs({ s.eL, s.eT, s.eR, s.eB }) do
                                    e:SetVertexColor(COL.focus[1], COL.focus[2], COL.focus[3], 1)
                                end
                            end
                            s.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
                        end
                    end)
                    tb:SetScript("OnLeave", function(s) PaintIdle(s) end)
                    tb:Show()
                else
                    tb:Hide()
                end
            end
        end
        -- Pin the line to the last chip row's bottom edge, 1px up so it
        -- overlays the chip bottoms.
        local h = -rowY + chipH
        self._lineF:ClearAllPoints()
        self._lineF:SetPoint("TOPLEFT", 0, -(h - 1))
        self._lineF:SetPoint("TOPRIGHT", 0, -(h - 1))
        -- A guess lays the page out again on the next frame (LayoutPage's
        -- capped re-pass). Only for a row that will show: a hidden one would
        -- use up the page's three tries.
        if guessed then
            local row = self:GetParent()
            local pg = row and row._pg
            if pg and ((not row._visibleFn) or row._visibleFn()) then
                pg._sizeUnresolved = true
            end
        end
        return h, guessed == true
    end
    return strip
end

function AT.Tooltip(region, title, body)
    region:HookScript("OnEnter", function(self)
        -- A body function that returns nil means no tooltip right now. Two
        -- steps on purpose: `f() or body` would hand back the function.
        local b = body
        if type(b) == "function" then b = b() end
        if type(b) ~= "string" or b == "" then return end
        local t = title
        if type(t) == "function" then t = t() end
        if type(t) ~= "string" then t = "" end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Tr(t), 1, 1, 1)
        GameTooltip:AddLine(Tr(b), 0.75, 0.82, 0.92, true)
        GameTooltip:Show()
    end)
    region:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- opts = { visibleFn, side = "L"/"R", under = true, ctrlX, collapsible = false, store = table }
-- `under` on a left section stacks it under the left section above it in the
-- same row (right sections already stack); the right column keeps the row's top.
-- A collapsible section has a clickable header bar, arrow on the left; shut,
-- it keeps a cyan underline. Its open/shut state is saved in `store` (any
-- table you own) under the title. The title shows through AT.L; sec.key keeps
-- the words as passed, the key the store uses.
-- `hold` keeps the section in view on a scrolling page, with the page's top
-- rows; held sections come before the others.
function AT.Section(pg, text, opts)
    opts = opts or {}
    local titled = (text ~= nil and text ~= "")
    local home = opts.hold and pg or AT.PageBody(pg)
    -- A plain section is an invisible layout container on the page's one
    -- panel, set apart by its header and spacing rather than a box.
    local box = CreateFrame("Frame", nil, home, "BackdropTemplate")
    box:SetClipsChildren(true)
    local sec = {
        box = box, rows = {}, visibleFn = opts.visibleFn, side = opts.side, hold = opts.hold,
        under = (opts.side == "L" and opts.under == true) or nil,
        ctrlX = opts.ctrlX or LAY.ctrl, collapsed = false, f = 1, store = opts.store,
        key = text,
    }
    if titled and opts.collapsible then
        -- A collapsible section is a real box: something you open and shut
        -- has to show what it contains.
        local bar = CreateFrame("Button", nil, home, "BackdropTemplate")
        bar:SetHeight(LAY.hdr); Skin(bar, COL.head, COL.line)
        local arrow = AT.MakeChevron(bar)
        arrow:SetPoint("LEFT", 7, 0)
        local title = bar:CreateFontString(nil, "OVERLAY")
        title:SetFont(AT.FONT, 11, "")
        title:SetPoint("LEFT", arrow, "RIGHT", 6, 0)
        title:SetTextColor(COL.title[1], COL.title[2], COL.title[3]); title:SetText(Tr(text))
        local rule = bar:CreateTexture(nil, "OVERLAY")
        rule:SetTexture(WHITE)
        rule:SetVertexColor(COL.rule[1], COL.rule[2], COL.rule[3], 1)
        rule:SetPoint("BOTTOMLEFT", 1, 1); rule:SetPoint("BOTTOMRIGHT", -1, 1)
        rule:SetHeight(1); rule:Hide()
        -- the body is a real container while it is open
        Skin(box, COL.box, COL.line)
        sec.hit, sec.title, sec.arrow, sec.rule = bar, title, arrow, rule
        sec.boxed = true
        local function paint(hot)
            local c = hot and COL.ink or COL.title
            title:SetTextColor(c[1], c[2], c[3])
            arrow:SetColor(hot and COL.ink or COL.chev)
            local f = hot and COL.btnHover or COL.head
            bar:SetBackdropColor(f[1], f[2], f[3], 1)
        end
        bar:SetScript("OnEnter", function() paint(true) end)
        bar:SetScript("OnLeave", function() paint(false) end)
        bar:SetScript("OnClick", function()
            AT.CloseDropdown()
            sec.collapsed = not sec.collapsed
            if sec.store then
                sec.store.secCollapsed = sec.store.secCollapsed or {}
                sec.store.secCollapsed[text] = sec.collapsed or nil
            end
            PlaySound(sec.collapsed and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
                                     or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, "Master")
            sec.page = pg
            AT.anims = AT.anims or {}
            AT.anims[sec] = true
            if not AT.animDriver then
                AT.animDriver = CreateFrame("Frame")
                AT.animDriver:SetScript("OnUpdate", function(drv, elapsed)
                    local pages, any = {}, false
                    for s in pairs(AT.anims) do
                        local target = s.collapsed and 0 or 1
                        local f = s.f or (1 - target)
                        local step = elapsed / 0.16
                        if f < target then f = math.min(target, f + step)
                        else f = math.max(target, f - step) end
                        s.f = f
                        if f == target then AT.anims[s] = nil else any = true end
                        if s.page then pages[s.page] = true end
                    end
                    for p2 in pairs(pages) do AT.LayoutPage(p2) end
                    if not any then drv:SetScript("OnUpdate", nil); AT.animDriver = nil end
                end)
            end
        end)
        if sec.store and (sec.store.secCollapsed or {})[text] then
            sec.collapsed, sec.f = true, 0
        end
    elseif titled and AT.LOOK.sections == "boxed" then
        -- Every titled section a box: a header band over a bordered body,
        -- the collapsible section's look without its fold. Same geometry as
        -- the plain title and hairline, so nothing on the page moves.
        local band = CreateFrame("Frame", nil, home, "BackdropTemplate")
        band:SetHeight(LAY.hdr); Skin(band, COL.head, COL.line)
        local title = band:CreateFontString(nil, "OVERLAY")
        title:SetFont(AT.FONT, 11, "")
        title:SetPoint("LEFT", 10, 0)
        title:SetTextColor(COL.title[1], COL.title[2], COL.title[3]); title:SetText(Tr(text))
        Skin(box, COL.box, COL.line)
        sec.band, sec.title = band, title
        sec.boxed = true
    elseif titled then
        local t = home:CreateFontString(nil, "OVERLAY")
        t:SetFont(AT.FONT, 10, "")
        t:SetTextColor(COL.title[1], COL.title[2], COL.title[3])
        t:SetText(Upper(Tr(text)))
        sec.title = t
        -- A 10px title alone doesn't read as a boundary, so a hairline under
        -- it spans the section and gives the block a visible top edge.
        local hr = home:CreateTexture(nil, "ARTWORK")
        hr:SetTexture(WHITE)
        hr:SetVertexColor(COL.hair[1], COL.hair[2], COL.hair[3], 1)
        sec.hr = hr
        -- No buttons on a section title: a header sits right under the
        -- previous section's content, so a button there has no clear owner.
        -- Actions go in rows (AT.RowButton).
    end
    pg._sections[#pg._sections + 1] = sec
    pg._curSection = sec
    return box
end

-- What a piece placed on a page by hand is made on: the part that scrolls, or
-- the page itself. Both have the page's own rect.
function AT.PageBody(pg)
    return pg._flow or pg
end

-- On a page of bare rows: the rows so far stay in view, the ones added after
-- this scroll.
function AT.HoldRows(pg)
    pg._rowsFlow = true
end

-- Whether a row keeps its place while its page scrolls.
function AT.Held(row)
    local pg, sec = row._pg, row._sec
    if not (pg and pg._scroll) or pg._loose then return false end
    if sec then return sec.hold == true end
    return not row._flows
end

-- Page scrolling in place: LayoutPage flows the sections from the scroll
-- offset and clips them. Pages get re-parented at runtime (the icon editor
-- moves between panes), which a scroll child would have to follow; an offset
-- doesn't care. The page's top rows (its Editing line, its tabs) and its held
-- sections keep their place: the rest is clipped under them.
function AT.MakeScrollable(pg)
    if not pg or pg._scroll then return pg end
    pg:SetClipsChildren(true)
    pg:EnableMouseWheel(true)
    pg._scrollOff = 0
    -- the clip under the held rows, and in it a frame on the page's own rect
    -- for the sections, so their offsets are the page's
    local view = CreateFrame("Frame", nil, pg)
    view:SetClipsChildren(true)
    view:SetPoint("TOPLEFT", 0, 0)
    view:SetPoint("BOTTOMRIGHT", 0, 0)
    local flow = CreateFrame("Frame", nil, view)
    flow:SetAllPoints(pg)
    pg._view, pg._flow, pg._hold = view, flow, 0
    local track = CreateFrame("Frame", nil, pg, "BackdropTemplate")
    track:SetWidth(AT.ScrollW)
    track:SetPoint("TOPRIGHT", -1, -3)
    track:SetPoint("BOTTOMRIGHT", -1, 3)
    Skin(track, COL.well, COL.well)
    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(COL.fill[1], COL.fill[2], COL.fill[3], 0.8)
    thumb:SetPoint("TOPLEFT", 0, 0)
    thumb:SetPoint("TOPRIGHT", 0, 0)
    track:Hide()
    local function overflow()
        local pageH = pg:GetHeight() or 0
        return math.max(0, (pg._contentH or 0) - pageH), pageH - pg._hold
    end
    -- One way to move the page: the wheel and the bar's drag both land here.
    local function ScrollTo(cur)
        local over = overflow()
        if cur < 0 then cur = 0 elseif cur > over then cur = over end
        if cur == pg._scrollOff then return end
        pg._scrollOff = cur
        AT.CloseDropdown()
        AT.LayoutPage(pg)
    end
    local function Wheel(delta)
        -- A page left scrolled past a shorter end still turns back.
        if overflow() <= 0 and (pg._scrollOff or 0) <= 0 then return end
        ScrollTo((pg._scrollOff or 0) - delta * 36)
    end
    pg:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
    -- what the last paint drew, for the drag
    local sc = { track = track, thumb = thumb, overflow = overflow, over = 0, travel = 0, th = 0 }
    -- The page clips its children, so the strip ends at the page's edge
    -- and reaches left instead: all of it takes clicks.
    sc.hit = WireScrollDrag(track, thumb, 6, 1,
        function() return sc.over, sc.travel, sc.th, pg._scrollOff or 0 end,
        ScrollTo, Wheel)
    -- how much of the page's top stays put: the clip and the bar start under it
    sc.hold = function(h)
        if pg._hold == h then return end
        pg._hold = h
        view:SetPoint("TOPLEFT", 0, -h)
        track:SetPoint("TOPRIGHT", -1, -3 - h)
    end
    sc.paint = function()
        local over, viewH = overflow()
        if over <= 1 or viewH <= 0 then
            sc.over = 0
            track:Hide()
            return
        end
        -- Set on every paint: a re-parented page takes a new base level,
        -- and a level fixed at build time would sink under the rows.
        track:SetFrameLevel(flow:GetFrameLevel() + 30)
        sc.hit:SetFrameLevel(flow:GetFrameLevel() + 31)
        track:Show()
        local th = math.max(20, viewH * (viewH / ((pg._contentH or viewH) - pg._hold)))
        local travel = math.max(0, viewH - th - 6)
        local t = -travel * ((pg._scrollOff or 0) / over)
        sc.over, sc.travel, sc.th = over, travel, th
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", 0, t)
        thumb:SetPoint("TOPRIGHT", 0, t)
    end
    pg._scroll = sc
    return pg
end

-- A label too long for the capped column wraps onto more lines and its row
-- grows to hold them, rather than losing its end; it goes back to one line
-- once it fits. Only AT.RowLabel labels, whose anchors are known.
local function FitLabel(r, col)
    local fs = r._colLabel
    if not fs._atRowLabel then return end
    local avail = col - 16
    local wrap = avail > 20 and TextW(fs) > avail + 0.5
    -- a row its own code re-sized since the last fit: that is its height now
    if r._atWrapH ~= nil and r._h ~= r._atWrapH then r._atBaseH = r._h end
    if wrap then
        local baseH = r._atBaseH or r._h
        r._atBaseH = baseH
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", 10, 0)
        fs:SetWidth(avail)
        fs:SetWordWrap(true)
        local h = fs:GetStringHeight()
        if type(h) ~= "number" then h = 0 end
        local want = math.max(baseH, math.ceil(h + 10))
        if r._h ~= want then r._h = want; r:SetHeight(want) end
        r._atWrapH = want
        fs._atWrapped = true
    elseif fs._atWrapped then
        fs._atWrapped = nil
        fs:SetWordWrap(false)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", 10, 0)
        fs:SetWidth(0)
        if r._atBaseH and r._h == r._atWrapH then r._h = r._atBaseH; r:SetHeight(r._h) end
        r._atBaseH, r._atWrapH = nil, nil
    end
end

-- One section's rows inside its box: each row's _sync, the label column, the
-- rows top down, the controls on the column. bw: the box's width when the
-- caller knows it (a card), else measured. synced: the rows' _sync already ran
-- this pass. Returns the rows' full height.
local function LayRows(pg, sec, side, bw, synced)
    -- An anchored frame has no width until the client lays it out, so on the
    -- first pass the box measures 0. Derive it from the page (sized by the
    -- window) with the section insets.
    bw = bw or sec.box:GetWidth() or 0
    if bw <= 60 then
        local pw = (pg:GetWidth() or 0) - (pg._leadX or 0)
        if pw > 60 then bw = (side and (pw / 2) or pw) - 12 end
    end
    -- a page that narrows this box once its rows are laid says by how much
    if pg._boxTrim and bw > 60 then bw = bw - (pg._boxTrim(sec) or 0) end
    -- what a row's own sync may fit itself to (AT.RowRoom)
    sec._boxW = (bw > 60) and bw or nil
    -- Sync before measuring: a label that arrives in _sync would otherwise be
    -- measured empty and squeeze the column.
    if not synced then
        for _, r in ipairs(sec.rows) do
            if r._sync then r._sync() end
        end
    end
    -- Unbounded width: GetStringWidth reports the truncated width, and the
    -- column would ratchet down pass after pass.
    local col
    for _, r in ipairs(sec.rows) do
        if r._colLabel and ((not r._visibleFn) or r._visibleFn()) then
            local fs = r._colLabel
            local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth())
                   or fs:GetStringWidth() or 0
            w = 10 + w + 16
            if not col or w > col then col = w end
        end
    end
    if col then
        -- Still unknown: ask for one more pass on the next frame.
        if bw <= 60 then pg._sizeUnresolved = true end
        local capped = false
        if bw > 60 then
            -- Cap the column so the widest control fits, with what trails it
            -- (_colTrail: a slider's stepper): the box clips its children, so
            -- an overhanging one is cut off. A control that can give up width
            -- (_colMin) does so before the labels lose the room to read.
            local widest = 34
            local keep = math.min(col, LAY.colKeep)
            for _, r in ipairs(sec.rows) do
                if r._colCtrl and ((not r._visibleFn) or r._visibleFn()) then
                    local trail = TrailW(r)
                    if r._colMin then
                        -- a width its own code set since the last pass is its full one
                        local cur = r._colCtrl:GetWidth() or 0
                        local full = r._colCtrl._fullW
                            or (r._colSet ~= nil and cur ~= r._colSet and cur) or r._colFull or cur
                        r._colFull = full
                        local room = math.floor(bw - 12 - trail - keep)
                        local want = math.max(math.min(r._colMin, full), math.min(full, room))
                        r._colCtrl._capW = (want < full) and want or nil
                        if cur ~= want then r._colCtrl:SetWidth(want) end
                        r._colSet = want
                        -- a control of several pieces lays them out in it
                        if r._colLay then r._colLay(want) end
                    end
                    local cw = (r._colCtrl:GetWidth() or 0) + trail
                    if cw > widest then widest = cw end
                end
            end
            local cap = bw - widest - 12
            if col > cap then col = math.max(12, cap); capped = true end
        end
        -- Only a capped column can be too narrow for a label; a label wrapped
        -- on an earlier pass goes back to one line once it fits.
        for _, r in ipairs(sec.rows) do
            local fs = r._colLabel
            if fs and r._colCtrl and (capped or fs._atWrapped)
                and ((not r._visibleFn) or r._visibleFn()) then
                FitLabel(r, col)
            end
        end
    end
    -- Rows go down after the labels: a wrapped label makes its row taller.
    local by = -2
    for _, row in ipairs(sec.rows) do
        if (not row._visibleFn) or row._visibleFn() then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", sec.box, "TOPLEFT", 6, by)
            row:SetPoint("TOPRIGHT", sec.box, "TOPRIGHT", -6, by)
            row:Show(); by = by - row._h
        else row:Hide() end
    end
    if col then
        for _, r in ipairs(sec.rows) do
            if r._colCtrl then
                r._colCtrl:ClearAllPoints()
                r._colCtrl:SetPoint("LEFT", r, "LEFT", col, 0)
                -- _colFill = true stretches the control to the row's right
                -- edge; a frame stops it at that frame.
                if r._colFill == true then
                    r._colCtrl:SetPoint("RIGHT", r, "RIGHT", -12, 0)
                elseif r._colFill then
                    r._colCtrl:SetPoint("RIGHT", r._colFill, "LEFT", -8, 0)
                end
                local fs = r._colLabel
                if fs and not fs._atWrapped then fs:SetPoint("RIGHT", r, "LEFT", col - 6, 0) end
            end
        end
    end
    return math.max(10, -by + 3)
end

-- The narrowest a card can be with nothing cut: its header line, or its widest
-- label beside its widest control and what trails that control (_colTrail).
function AT.CardNeed(sec)
    local function W(fs)
        local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
        return math.ceil(w)
    end
    local lab, ctrl = 0, 0
    for _, r in ipairs(sec.rows) do
        if (not r._visibleFn) or r._visibleFn() then
            if r._colLabel then
                local w = W(r._colLabel)
                if w > lab then lab = w end
            end
            if r._colCtrl then
                local w = math.max(r._colFull or 0, r._colCtrl:GetWidth() or 0) + TrailW(r)
                if w > ctrl then ctrl = w end
            end
        end
    end
    -- the row insets, the label's margins and the column's right margin
    local need = lab + ctrl + 50
    local c = sec.card
    if c then
        local head = 6 + 8 + 18 + 8 + W(c.title) + 16 + W(c.note) + 8 + 6
        if head > need then need = head end
    end
    return need
end

-- A run of card sections from y down: the hidden ones hidden, the rest in
-- lines of as many as fit (up to three) at one width between the cardMin and
-- cardMax widths, left aligned, each line as tall as its tallest card. A wide
-- pane leaves the rest of the line empty. Returns the y under them.
function AT.LayoutCards(pg, run, y)
    local shown = {}
    for _, sec in ipairs(run) do
        local vis = (not sec.visibleFn) or sec.visibleFn()
        if vis then
            vis = false
            for _, r in ipairs(sec.rows) do
                if (not r._visibleFn) or r._visibleFn() then vis = true break end
            end
        end
        if vis then shown[#shown + 1] = sec else sec.box:Hide() end
    end
    if #shown == 0 then return y end
    -- every row synced first: the widths below read their words
    for _, sec in ipairs(shown) do
        for _, r in ipairs(sec.rows) do
            if r._sync then r._sync() end
        end
    end
    local pw = pg:GetWidth() or 0
    if pw <= 60 then
        -- no width on the first pass: one to a line now, the next pass lines them up
        pg._sizeUnresolved = true
        pw = LAY.cardMax + 12
    end
    local L0 = pg._leadX or 0
    local avail = pw - 12 - L0 - (pg._scroll and AT.ScrollExtra() or 0)
    local need = LAY.cardMin
    for _, sec in ipairs(shown) do
        local n = AT.CardNeed(sec)
        if n > need then need = n end
    end
    local per, w = 1, math.floor(math.min(avail, math.max(LAY.cardMax, need)))
    for k = 3, 2, -1 do
        local kw = math.min(LAY.cardMax, math.floor((avail - (k - 1) * LAY.cardGap) / k))
        if kw >= need then
            per, w = k, kw
            break
        end
    end
    local idx = 1
    while idx <= #shown do
        if idx > 1 then y = y - LAY.cardGap end
        local last = math.min(#shown, idx + per - 1)
        local lineH = 0
        for k = idx, last do
            local sec = shown[k]
            sec.box:ClearAllPoints()
            sec.box:SetPoint("TOPLEFT", pg, "TOPLEFT", 6 + L0 + (k - idx) * (w + LAY.cardGap), y)
            sec.box:SetWidth(w)
            sec.box:Show()
            -- the rows, and a little room under the last one
            local h = LayRows(pg, sec, nil, w, true) + 5
            if h > lineH then lineH = h end
        end
        for k = idx, last do shown[k].box:SetHeight(lineH) end
        y = y - lineH
        idx = last + 1
    end
    return y - LAY.gap
end

-- Flows the rows, sizes each box to its visible rows and aligns controls on
-- one column per section; call it after anything shows or hides a row. Each
-- pass runs row._sync (builders set it; custom rows set their own) and hides
-- any row or section whose visibleFn returns false. Cards (AT.Card) that follow
-- each other flow in lines (AT.LayoutCards).
-- A lead column: a frame pinned at the left under the page's top rows (a
-- header, its tabs) while visibleFn holds, every section and card then
-- starting w + gap to its right; the two halves of a side-by-side pair split
-- what is left. It scrolls only as far as its own end needs. layout() lays the
-- frame's own contents and returns its height. Whole units keep it on the
-- pixel grid.
function AT.SetLead(pg, frame, w, gap, visibleFn, layout)
    pg._lead = { frame = frame, w = math.floor(w + 0.5), gap = math.floor((gap or 12) + 0.5),
        visibleFn = visibleFn, layout = layout }
end

local function HideSection(sec)
    if sec.hit then sec.hit:Hide() end
    if sec.band then sec.band:Hide() end
    if sec.title then sec.title:Hide() end
    if sec.hr then sec.hr:Hide() end
    sec.box:Hide()
end

-- A section with every row hidden paints nothing: no title, no empty box, no
-- gap.
local function SectionShows(sec)
    if sec.visibleFn and not sec.visibleFn() then return false end
    for _, r in ipairs(sec.rows) do
        if (not r._visibleFn) or r._visibleFn() then return true end
    end
    return false
end

-- One section, its title and its rows from topY down, in its column. Returns
-- the y under it.
local function LaySection(pg, sec, topY, L0, extra)
    local side = sec.side
    local hdrH = 0
    local function span(f, top)
        f:ClearAllPoints()
        if side == "L" then
            f:SetPoint("TOPLEFT", 6 + L0, top); f:SetPoint("TOPRIGHT", pg, "TOP", -6 + L0 / 2, top)
        elseif side == "R" then
            f:SetPoint("TOPLEFT", pg, "TOP", 6 + L0 / 2, top); f:SetPoint("TOPRIGHT", -6 - extra, top)
        else
            f:SetPoint("TOPLEFT", 6 + L0, top); f:SetPoint("TOPRIGHT", -6 - extra, top)
        end
    end
    if sec.hit then
        span(sec.hit, topY); sec.hit:Show(); hdrH = LAY.hdr
        -- A hidden section hides its title too; show it again with the bar.
        if sec.title then sec.title:Show() end
        sec.arrow:SetDown(not sec.collapsed)
        sec.rule:SetShown(sec.collapsed)
    elseif sec.band then
        span(sec.band, topY); sec.band:Show(); hdrH = LAY.hdr
        sec.title:Show()
    elseif sec.title then
        sec.title:ClearAllPoints()
        if side == "R" then sec.title:SetPoint("TOPLEFT", pg, "TOP", 12 + L0 / 2, topY - 2)
        else sec.title:SetPoint("TOPLEFT", 12 + L0, topY - 2) end
        sec.title:Show(); hdrH = LAY.hdr
        if sec.hr then
            span(sec.hr, topY - hdrH + 5)   -- same edges as the box
            sec.hr:SetHeight(AT.Hairline(pg))
            sec.hr:Show()
        end
    end
    local boxTop = topY - hdrH
    span(sec.box, boxTop)
    local fullH = LayRows(pg, sec, side)
    local f = sec.f or 1
    local shownH = (f >= 1) and fullH or math.max(2, math.floor(fullH * f + 0.5))
    sec.box:SetShown(not (sec.collapsed and f <= 0))
    sec.box:SetHeight(shownH)
    return boxTop - (sec.box:IsShown() and shownH or 0) - LAY.gap
end

function AT.LayoutPage(pg)
    if not (pg and pg._sections) then return end
    local lead = pg._lead
    local off = 0
    if pg._scroll then
        -- Clamped against the last measured content; it is one pass stale only
        -- when content shrinks under the scroll, and the next pass fixes it.
        local over = pg._scroll.overflow()
        off = pg._scrollOff or 0
        if off > over then off = over elseif off < 0 then off = 0 end
        pg._scrollOff = off
    end
    local secs = pg._sections
    -- the top rows and the held sections stay put while the rest scrolls; on a
    -- page too low to leave the rest its room they scroll along
    local loose = pg._loose == true
    local y = -4 + (loose and off or 0)
    -- a wider scroll bar keeps the page's right edge clear of it
    local extra = pg._scroll and AT.ScrollExtra() or 0
    local function BareRows(flows)
        for _, row in ipairs(pg._rows) do
            if row._flows == flows then
                if row._sync then row._sync() end
                if (not row._visibleFn) or row._visibleFn() then
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 2, y); row:SetPoint("TOPRIGHT", -2 - extra, y)
                    row:Show(); y = y - row._h
                else row:Hide() end
            end
        end
    end
    BareRows(false)
    for _, sec in ipairs(secs) do
        if sec.hold then
            if SectionShows(sec) then y = LaySection(pg, sec, y, 0, extra) else HideSection(sec) end
        end
    end
    if pg._scroll then
        local held = -y + (loose and off or 0)
        local pageH = pg:GetHeight() or 0
        local want = (#secs == 0 and not pg._rowsFlow) or (pageH > 0 and pageH - held < LAY.holdRoom)
        if want ~= loose and not pg._reholding then
            pg._loose, pg._reholding = want, true
            AT.LayoutPage(pg)
            pg._reholding = nil
            return
        end
        -- nothing up there: the page scrolls from its top edge
        pg._scroll.hold((loose or held <= 4) and 0 or held)
        if not loose then y = y + off end
    end
    if pg._rowsFlow then BareRows(true) end
    -- the lead after the top rows' syncs: a tab row's sync can move the tab
    -- the lead belongs to
    local leadOn = lead ~= nil and ((not lead.visibleFn) or lead.visibleFn() == true)
    local L0 = leadOn and (lead.w + lead.gap) or 0
    pg._leadX = L0
    local leadTop = y
    local pairTopY, pairBottomY
    local i = 1
    while i <= #secs do
        local sec = secs[i]
        i = i + 1
        local side = sec.side
        if sec.hold then
            -- laid with the top rows
        elseif sec.card then
            -- this card and the ones right after it, in lines
            local run = { sec }
            while i <= #secs and secs[i].card do
                run[#run + 1] = secs[i]
                i = i + 1
            end
            y = AT.LayoutCards(pg, run, y)
            pairTopY, pairBottomY = nil, nil
        elseif not SectionShows(sec) then
            HideSection(sec)
            -- a hidden right section leaves the column to the next one; a
            -- hidden left one stacked under another keeps its row
            if side == "L" and not sec.under then pairTopY, pairBottomY = y, y end
        else
            local topY = (side == "R" and pairTopY) or y
            local bottom = LaySection(pg, sec, topY, L0, extra)
            if side == "L" and sec.under and pairTopY then
                -- under the left section above: the row keeps its top for the right column
                pairBottomY, y = bottom, bottom
            elseif side == "L" then pairTopY, pairBottomY, y = topY, bottom, bottom
            elseif side == "R" then
                -- right sections in a row stack in the right column; the page
                -- goes on under the lower of the two columns
                y = math.min(pairBottomY or bottom, bottom)
                pairTopY, pairBottomY = bottom, y
            else
                y = bottom
                pairTopY, pairBottomY = nil, nil
            end
        end
    end
    -- _contentH is the full laid-out height, so add the scroll offset back.
    pg._contentH = -y + 8 + off
    if lead and lead.frame then
        if leadOn then
            lead.frame:ClearAllPoints()
            lead.frame:SetPoint("TOPLEFT", AT.PageBody(pg), "TOPLEFT", 6, leadTop)
            lead.frame:SetWidth(lead.w)
            local h = math.floor(((lead.layout and lead.layout()) or lead.frame:GetHeight() or 0) + 0.5)
            lead.frame:SetHeight(math.max(1, h))
            lead.frame:Show()
            -- the page is as tall as the longer column
            pg._contentH = math.max(pg._contentH, -leadTop + h + 8 + off)
            if off > 0 and not loose then
                -- what of it hangs past the page's end is all it scrolls
                local _, viewH = pg._scroll.overflow()
                local stay = off - math.min(off, math.max(0, h + 8 - viewH))
                lead.frame:SetPoint("TOPLEFT", AT.PageBody(pg), "TOPLEFT", 6, leadTop - stay)
            end
        else
            lead.frame:Hide()
        end
    end
    if pg._scroll then
        -- The clamp above had the last pass's height. Content that just got
        -- shorter (a bigger window flows more cards to a line) would leave the
        -- page scrolled past its end with no bar, so lay it out once more.
        if (pg._scrollOff or 0) > pg._scroll.overflow() and not pg._reclamping then
            pg._reclamping = true
            AT.LayoutPage(pg)
            pg._reclamping = nil
            return
        end
        pg._scroll.paint()
    end

    -- Something was laid out against an unresolved width, so run once more
    -- on the next frame. One re-pass is queued at a time, three in a row at
    -- most, so a page that can never resolve (hidden, zero-width parent)
    -- doesn't spin. The count resets after a pass that resolves. A page out
    -- of sight skips it: showing it lays it out again.
    if pg._sizeUnresolved then
        if not pg._relayoutQueued and (pg._relayoutTries or 0) < 3 then
            pg._relayoutQueued = true
            pg._relayoutTries = (pg._relayoutTries or 0) + 1
            C_Timer.After(0, function()
                pg._relayoutQueued = nil
                pg._sizeUnresolved = nil
                if pg:IsVisible() then AT.LayoutPage(pg) end
            end)
        end
    else
        pg._relayoutTries = nil
    end
end

-- Cards

-- A card: a boxed section headed by a switch, a title and a note at the right
-- (what it does, or when it fires). Off, its rows keep their places, dimmed
-- and closed to the mouse; on, its border turns deep teal. Cards in a row flow
-- in lines (AT.LayoutCards); add its rows after it, as for any section.
-- spec = { title, note (words, or a function giving them), isOn(), setOn(v),
--   visibleFn, tip = { title, body } for the switch, offTip (the dimmed rows') }
AT.CARD_DIM = 0.4
AT.CardMethods = AT.CardMethods or {}
AT.CardMethods.__index = AT.CardMethods

function AT.Card(pg, spec)
    local box = AT.Section(pg, nil, { visibleFn = spec.visibleFn })
    local sec = pg._curSection
    Skin(box, COL.box, COL.line)
    local c = setmetatable({ pg = pg, sec = sec, box = box, spec = spec }, AT.CardMethods)
    sec.card = c
    local head = AT.AddRow(pg, LAY.cardHead, spec.visibleFn)
    c.head = head
    local cb = AT.MakeCheckbox(head)
    cb:SetPoint("LEFT", 8, 0)
    local title = head:CreateFontString(nil, "OVERLAY")
    title:SetFont(AT.FONT, 14, "")
    title:SetPoint("LEFT", cb, "RIGHT", 8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    title:SetText(Tr(spec.title or ""))
    local note = head:CreateFontString(nil, "OVERLAY")
    note:SetFont(AT.FONT, 11, "")
    note:SetPoint("RIGHT", -8, 0)
    note:SetJustifyH("RIGHT")
    note:SetWordWrap(false)
    note:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    c.check, c.title, c.note = cb, title, note
    local function flip()
        AT.CloseDropdown()
        local v = not c:On()
        if spec.setOn then spec.setOn(v) end
        PlaySound(v and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF, "Master")
        AT.LayoutPage(pg)
    end
    cb:SetScript("OnClick", flip)
    -- the whole header clicks, as a toggle row does
    head:EnableMouse(true)
    head:SetScript("OnMouseUp", flip)
    head:HookScript("OnEnter", function() cb:SetHover(true) end)
    head:HookScript("OnLeave", function() cb:SetHover(false) end)
    cb:HookScript("OnEnter", function() cb:SetHover(true) end)
    cb:HookScript("OnLeave", function() cb:SetHover(false) end)
    if spec.tip then
        AT.Tooltip(head, spec.tip[1], spec.tip[2])
        AT.Tooltip(cb, spec.tip[1], spec.tip[2])
    end
    -- over the rows while the card is off, so no click reaches them
    local block = CreateFrame("Frame", nil, box)
    block:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -(2 + LAY.cardHead))
    block:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
    block:EnableMouse(true)
    block:Hide()
    AT.Tooltip(block, spec.title or "", spec.offTip or "Off. Tick the box at the top of the card to change these.")
    c.block = block
    head._sync = function() c:Sync() end
    return c
end

function AT.CardMethods:On()
    local f = self.spec.isOn
    return f ~= nil and f() == true
end

function AT.CardMethods:NoteText()
    local n = self.spec.note
    if type(n) == "function" then n = n() end
    return type(n) == "string" and n or ""
end

-- The rows under the header.
function AT.CardMethods:Rows()
    local out = {}
    for _, r in ipairs(self.sec.rows) do
        if r ~= self.head then out[#out + 1] = r end
    end
    return out
end

-- Runs as the header row's _sync, ahead of the card's rows.
function AT.CardMethods:Sync()
    local on = self:On()
    self.check:SetOn(on)
    local b = on and COL.arcDeep or COL.line
    self.box:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    self.note:SetText(Tr(self:NoteText()))
    for _, r in ipairs(self.sec.rows) do
        if r ~= self.head then r:SetAlpha(on and 1 or AT.CARD_DIM) end
    end
    self.block:SetFrameLevel(self.box:GetFrameLevel() + 20)
    self.block:SetShown(not on)
end

-- Row builders

-- The checkbox sits next to its label until LayoutPage aligns it to the
-- column. The whole row clicks; desc becomes a hover tooltip.
function AT.RowToggle(pg, label, get, set, visibleFn, desc)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local lbl = AT.RowLabel(row, label)
    local cb = AT.MakeCheckbox(row)
    cb:SetPoint("LEFT", lbl, "RIGHT", 14, 0)
    cb:SetOn(get())
    local function flip()
        AT.CloseDropdown()
        set(not get()); cb:SetOn(get())
        PlaySound(get() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                         or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF, "Master")
        AT.LayoutPage(pg)
    end
    cb:SetScript("OnClick", flip)
    row:EnableMouse(true); row:SetScript("OnMouseUp", flip)
    row:HookScript("OnEnter", function() cb:SetHover(true) end)
    row:HookScript("OnLeave", function() cb:SetHover(false) end)
    -- The checkbox is a child Button that takes the mouse, so hover and the
    -- tooltip are hooked on it too.
    cb:HookScript("OnEnter", function() cb:SetHover(true) end)
    cb:HookScript("OnLeave", function() cb:SetHover(false) end)
    if desc then AT.Tooltip(row, label, desc); AT.Tooltip(cb, label, desc) end
    row._colLabel, row._colCtrl = lbl, cb
    row._sync = function() cb:SetOn(get()) end
    return row
end

-- A box's text set from code, cursor at the start: a box filled before it has
-- a size otherwise keeps the text scrolled out of sight until it changes.
function AT.BoxText(box, s)
    box:SetText(s)
    box:SetCursorPosition(0)
end

-- desc and hint may be strings or functions. hint is dim placeholder text
-- shown while the box is empty: it shows what is in effect without
-- pre-filling, which would save a value the user never set. live = true
-- commits on every user keystroke or paste, not only on focus lost.
function AT.RowInput(pg, label, get, set, visibleFn, desc, hint, live)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local lbl = AT.RowLabel(row, label)
    -- A fixed 160 wide on the control column, not pinned to the row's far
    -- edge where the field drifts away from its label.
    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(160, 18); box:SetPoint("LEFT", row._ctrlX, 0); Skin(box, COL.well)
    box:SetFont(AT.FONT, 11, ""); box:SetTextInsets(6, 6, 0, 0)
    box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]); box:SetAutoFocus(false)
    AT.BoxText(box, get() or "")
    local hintFS
    if hint then
        hintFS = box:CreateFontString(nil, "OVERLAY")
        hintFS:SetFont(AT.FONT, 11, "")
        hintFS:SetPoint("LEFT", 6, 0); hintFS:SetPoint("RIGHT", -6, 0)
        hintFS:SetJustifyH("LEFT")
        hintFS:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    end
    -- A hint function's second return true draws its words as given (a name
    -- the player typed, a spell's name); every other hint is translated.
    local function syncHint()
        if not hintFS then return end
        local h, raw
        if type(hint) == "function" then h, raw = hint() else h = hint end
        h = h or ""
        hintFS:SetText(raw == true and h or Tr(h))
        hintFS:SetShown((box:GetText() or "") == "")
    end
    syncHint()
    box:SetScript("OnTextChanged", function(self, userInput)
        syncHint()
        if live and userInput then set(self:GetText() or "") end
    end)
    -- The box takes the mouse too, so the tooltip is hooked on it as well.
    if desc then AT.Tooltip(row, label, desc); AT.Tooltip(box, label, desc) end
    local function commit() set(box:GetText() or ""); AT.BoxText(box, get() or ""); syncHint() end
    box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
    box:SetScript("OnEscapePressed", function() AT.BoxText(box, get() or ""); box:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    box:SetScript("OnEditFocusLost", function() commit(); box:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)
    row._colLabel, row._colCtrl = lbl, box
    row._colMin = 90
    row._sync = function()
        if not box:HasFocus() then AT.BoxText(box, get() or "") end
        syncHint()
    end
    return row
end

function AT.RowDropdown(pg, owner, label, get, set, itemsFn, visibleFn, onSelect)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local lbl = AT.RowLabel(row, label)
    local dd = AT.MakeDropdown(owner, row, nil, itemsFn, get, set, onSelect)
    dd:SetPoint("LEFT", row._ctrlX, 0)
    row._colLabel, row._colCtrl = lbl, dd
    row._colMin = 90
    row._sync = dd.Refresh
    return row
end

-- opts.alpha: the picker shows its opacity slider, the value is
-- { r, g, b, a } (one without an a reads as opts.alphaDefault, else 1) and
-- the swatch shows the opacity. Without it the value is { r, g, b }.
function AT.RowColor(pg, label, get, set, visibleFn, opts)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local lbl = AT.RowLabel(row, label)
    local sw = AT.MakeSwatch(row)
    sw:SetPoint("LEFT", row._ctrlX, 0)
    local alpha = opts ~= nil and opts.alpha == true
    local function A(c) return c[4] or (opts and opts.alphaDefault) or 1 end
    local function refresh()
        local c = get()
        sw:SetColor(c, alpha and A(c) or nil)
    end
    refresh()
    sw:SetScript("OnClick", function()
        AT.CloseDropdown()
        if not ColorPickerFrame.SetupColorPickerAndShow then return end
        local c = get()
        local was = { c[1], c[2], c[3], c[4] }
        -- The setup's own colour and opacity writes are not picks, and one
        -- change can arrive through both callbacks.
        local ready, last = false, nil
        local function pick()
            if not ready then return end
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local v = { r, g, b }
            if alpha then v[4] = ColorPickerFrame:GetColorAlpha() or A(was) end
            if last and last[1] == v[1] and last[2] == v[2] and last[3] == v[3] and last[4] == v[4] then
                return
            end
            last = v
            set(v); refresh()
        end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c[1], g = c[2], b = c[3], hasOpacity = alpha, opacity = alpha and A(c) or nil,
            swatchFunc = pick, opacityFunc = alpha and pick or nil,
            cancelFunc = function()
                set({ was[1], was[2], was[3], alpha and was[4] or nil }); refresh()
            end,
        })
        ready = true
    end)
    row._colLabel, row._colCtrl = lbl, sw
    row._sync = refresh
    return row
end

-- A palette whose look has sliderFill fills a skinned slider's track from its left
-- edge to the thumb's middle, under the thumb. Call it after the thumb is set.
function AT.SliderFill(s)
    if s.fill or not AT.LOOK.sliderFill then return s.fill end
    local fill = s:CreateTexture(nil, "BORDER", nil, 1)
    fill:SetTexture(WHITE)
    fill:SetVertexColor(COL.fill[1], COL.fill[2], COL.fill[3], 1)
    fill:SetPoint("TOPLEFT", s, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", s:GetThumbTexture(), "BOTTOM", 0, 1)
    s.fill = fill
    return fill
end

-- A - or + button that keeps stepping while it is held. The press takes one
-- step; after HOLD_WAIT seconds the steps repeat, HOLD_FROM a second, and the
-- rate doubles every HOLD_DOUBLE seconds up to top. With the mouse off the
-- button the run waits and starts slow again when it comes back.
-- step(n) takes n steps at once. o (all optional): top = steps a second at
-- most (a number, or a function read as the run starts), every = the least
-- seconds between two calls, begin() before the first step, done(gone) after
-- the last (gone: the button was hidden, so leave the page alone).
AT.HOLD_WAIT, AT.HOLD_FROM, AT.HOLD_DOUBLE = 0.4, 10, 0.5
AT.HOLD_TOP, AT.HOLD_EVERY = 20, 0.1

-- The top rate for a range of this many steps: about three seconds end to end.
function AT.HoldTop(steps)
    return math.max(8, math.min(300, (tonumber(steps) or 0) / 3))
end

function AT.HoldRepeat(b, step, o)
    o = o or {}
    local every = o.every or AT.HOLD_EVERY
    local pressed, held, t, owed, since, top = false, false, 0, 0, 0, nil
    local pump = CreateFrame("Frame", nil, b)
    pump:Hide()
    local function stop(gone)
        if not held then return end
        held = false
        pump:Hide()
        if o.done then o.done(gone) end
    end
    pump:SetScript("OnUpdate", function(_, dt)
        -- a release the button never heard of, or a button switched off
        if not IsMouseButtonDown("LeftButton") or not b:IsEnabled() then return stop() end
        if not b:IsMouseOver(4, -4, -4, 4) then
            t, owed = AT.HOLD_WAIT, 0
            return
        end
        -- one slow frame is not a leap
        dt = math.min(dt, 0.1)
        local was = t
        t, since = t + dt, since + dt
        if t < AT.HOLD_WAIT then return end
        if was < AT.HOLD_WAIT then owed = 1 end
        top = top or (type(o.top) == "function" and o.top()) or tonumber(o.top) or AT.HOLD_TOP
        owed = owed + dt * math.min(top, AT.HOLD_FROM * 2 ^ ((t - AT.HOLD_WAIT) / AT.HOLD_DOUBLE))
        if owed < 1 or since < every then return end
        local n = math.floor(owed)
        owed, since = owed - n, 0
        step(n)
    end)
    b:HookScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not b:IsEnabled() then return end
        stop()
        pressed, held = true, true
        t, owed, since, top = 0, 0, 0, nil
        if o.begin then o.begin() end
        step(1)
        if held then pump:Show() end
    end)
    b:HookScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then stop() end
    end)
    b:HookScript("OnHide", function() stop(true) end)
    -- the press has stepped already; a click without one steps here
    b:SetScript("OnClick", function()
        if pressed then pressed = false return end
        if o.begin then o.begin() end
        step(1)
        if o.done then o.done() end
    end)
end

-- A slider's writes while it is dragged. The thumb, its fill and the value box
-- follow the mouse every frame; `set` runs at most every SLIDER_DRAG_EVERY
-- seconds and once more on release, so a costly setter (a glow rebuilt, a page
-- laid out) never holds the thumb back. Returns write(v), for OnValueChanged,
-- held(), true mid-drag: a refresh then leaves the thumb where the mouse has it,
-- and grab(on), which starts and ends a drag by hand (a held stepper).
AT.SLIDER_DRAG_EVERY = 0.1
function AT.SliderDrag(s, set)
    local dragging, pending, last = false, nil, 0
    local pump = CreateFrame("Frame", nil, s)
    pump:Hide()
    local function flush()
        if pending == nil then return end
        local v = pending
        pending = nil
        last = GetTime()
        set(v)
    end
    pump:SetScript("OnUpdate", function(self)
        if pending == nil then
            self:Hide()
        elseif GetTime() - last >= AT.SLIDER_DRAG_EVERY then
            flush()
        end
    end)
    local function stop()
        dragging = false
        pump:Hide()
        flush()
    end
    s:HookScript("OnMouseDown", function() dragging = true end)
    s:HookScript("OnMouseUp", stop)
    -- a page laid out mid-drag can hide the row: the last value still lands
    s:HookScript("OnHide", stop)
    local function write(v)
        if not dragging then
            set(v)
            return
        end
        pending = v
        pump:Show()
    end
    local function grab(on)
        if on then dragging = true else stop() end
    end
    return write, function() return dragging end, grab
end

-- THE slider, the one build every slider uses: a filled track, then the
-- [-][value][+] stepper, its writes paced by AT.SliderDrag. The stepper and
-- the box are the slider's own children, so showing, hiding, fading or
-- anchoring the slider takes them along. o = { lo, hi (numbers, or functions
-- re-read on every refresh), step, get, set, fmt(v) -> text, parse(text) -> v }.
-- Returns the slider and its refresh; s.minus, s.box and s.plus are its parts.
-- s.onStepped(), when set, runs after a - or + is let go and its last write: a
-- setter that waits for the mouse button (a window's own scale) lands there.
AT.SLIDER_TRAIL = 78   -- what follows the track: 8 + 14 + 2 + 38 + 2 + 14
function AT.MakeSlider(parent, w, o)
    local step, get, set = o.step or 1, o.get, o.set
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    local box = CreateFrame("EditBox", nil, s, "BackdropTemplate")
    local settingUp = true
    local function fmt(v)
        v = tonumber(v) or 0
        if o.fmt then return o.fmt(v) end
        if step >= 1 then return ("%d"):format(math.floor(v + 0.5)) end
        return ("%.1f"):format(v)
    end
    local function bounds()
        local lo = (type(o.lo) == "function") and o.lo() or o.lo
        local hi = (type(o.hi) == "function") and o.hi() or o.hi
        lo, hi = tonumber(lo) or 0, tonumber(hi) or 0
        if hi < lo then hi = lo end
        return lo, hi
    end
    local function clamp(v)
        local lo, hi = bounds()
        if v < lo then v = lo elseif v > hi then v = hi end
        if step >= 1 then v = math.floor(v + 0.5) end
        return v
    end
    local write, held, grab   -- AT.SliderDrag's, set once the slider is made
    local function refresh()
        -- a drag in hand keeps its thumb and its box: the setter lags it
        if held and held() then return end
        settingUp = true
        local lo, hi = bounds()
        s:SetMinMaxValues(lo, hi)
        local v = tonumber(get()) or lo
        s:SetValue(math.max(lo, math.min(hi, v)))
        if not box:HasFocus() then AT.BoxText(box, fmt(v)) end
        settingUp = false
    end
    local function setVal(v) set(clamp(v)); refresh() end
    local function arrow(glyph, delta)
        local b = CreateFrame("Button", nil, s, "BackdropTemplate")
        b:SetSize(14, 14); Skin(b, COL.well)
        local g = b:CreateFontString(nil, "OVERLAY")
        g:SetFont(AT.FONT, 11, ""); g:SetPoint("CENTER")
        g:SetTextColor(COL.lead[1], COL.lead[2], COL.lead[3]); g:SetText(glyph)
        -- A held run moves the thumb and the box each frame and writes at the
        -- pace of a drag. It counts whole steps from where it started, so a
        -- fine step never drifts.
        local base, total, at
        AT.HoldRepeat(b, function(n)
            total = total + n
            local lo, hi = bounds()
            local v = clamp(base + total * delta)
            if v <= lo or v >= hi then base, total = v, 0 end
            if v == at then return end
            at = v
            settingUp = true
            s:SetValue(v)
            settingUp = false
            AT.BoxText(box, fmt(v))
            write(v)
        end, {
            every = 0,
            top = function()
                local lo, hi = bounds()
                return AT.HoldTop((hi - lo) / step)
            end,
            begin = function()
                AT.CloseDropdown()
                -- a number being typed counts first
                if box:HasFocus() then box:ClearFocus() end
                base, total, at = tonumber(get()) or (bounds()), 0, nil
                grab(true)
            end,
            done = function(gone)
                grab(false)
                if not gone then refresh() end
                if s.onStepped then s.onStepped() end
            end,
        })
        b:SetScript("OnEnter", function() b:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
        b:SetScript("OnLeave", function() b:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)
        return b
    end
    local plus = arrow("+", step)
    local minus = arrow("-", -step)
    box:SetSize(38, 16); Skin(box, COL.well)
    box:SetFont(AT.FONT, 11, "")
    box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    box:SetJustifyH("CENTER"); box:SetAutoFocus(false)
    local function commitTyped(self)
        local n = (o.parse or tonumber)(self:GetText() or "")
        if n then setVal(n) else refresh() end
    end
    box:SetScript("OnEnterPressed", function(self) commitTyped(self); self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", commitTyped)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(w, 10)
    minus:SetPoint("LEFT", s, "RIGHT", 8, 0)
    box:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    plus:SetPoint("LEFT", box, "RIGHT", 2, 0)
    Skin(s, COL.well)
    s:SetThumbTexture(WHITE)
    local th = s:GetThumbTexture()
    th:SetSize(8, 10); th:SetVertexColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
    AT.SliderFill(s)
    s:SetMinMaxValues(bounds()); s:SetValueStep(step); s:SetObeyStepOnDrag(true)
    write, held, grab = AT.SliderDrag(s, set)
    s:SetScript("OnValueChanged", function(_, v)
        if settingUp then return end
        if step >= 1 then
            v = math.floor(v + 0.5)
        else
            local lo = bounds()
            v = lo + math.floor((v - lo) / step + 0.5) * step
        end
        if not box:HasFocus() then AT.BoxText(box, fmt(v)) end
        write(v)
    end)
    s.minus, s.box, s.plus = minus, box, plus
    refresh()
    return s, refresh
end

-- A slider's clicks on or off: the track, its stepper and its box together.
function AT.SliderMouse(s, on)
    s:EnableMouse(on)
    for _, p in ipairs({ s.minus or false, s.box or false, s.plus or false }) do
        if p then p:EnableMouse(on) end
    end
end

-- A fixed, Blizzard-length slider with a [-][value][+] stepper after it.
-- minV and maxV may be functions, re-read on every sync, so the range can
-- follow the record.
function AT.RowSlider(pg, label, get, set, minV, maxV, step, isPct, visibleFn)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local lbl = AT.RowLabel(row, label)
    -- isPct: true shows a 0-1 value as a percent ("8%"); a format string
    -- ("%.2f") shows the raw value with it and takes typed values as they are.
    local fmtStr = type(isPct) == "string" and isPct or nil
    if fmtStr then isPct = false end
    local s, refresh = AT.MakeSlider(row, LAY.sliderW, {
        lo = minV, hi = maxV, step = step, get = get, set = set,
        fmt = function(v)
            if fmtStr then return fmtStr:format(v)
            elseif isPct then return ("%.0f%%"):format(v * 100)
            elseif step < 1 then return ("%.1f"):format(v)
            else return ("%d"):format(math.floor(v + 0.5)) end
        end,
        -- a typed "8%" reads as 8
        parse = function(text)
            local n = tonumber((tostring(text or ""):gsub("%%", ""):match("^%s*(.-)%s*$")))
            if n and isPct then n = n / 100 end
            return n
        end,
    })
    s:SetPoint("LEFT", row._ctrlX, 0)
    row._colLabel, row._colCtrl = lbl, s
    -- the stepper cluster after the slider: a card's width counts it
    row._colTrail = AT.SLIDER_TRAIL
    row._colMin = 50
    row._sync = refresh
    return row
end

-- An action row: the button sits on the control column like any control.
-- rowLabel (optional, preferred) puts text on the left so the row reads as
-- part of its section; quiet = true for secondary or destructive actions,
-- "go" for the green add / new look.
function AT.RowButton(pg, label, onClick, visibleFn, w, rowLabel, quiet)
    local row = AT.AddRow(pg, LAY.rowH, visibleFn)
    local make = AT.MakeSmallButton
    if quiet == "go" then make = AT.MakeGoButton elseif quiet then make = AT.MakeQuietButton end
    local b = make(row, label, w or 150)
    b:SetScript("OnClick", function() AT.CloseDropdown(); onClick() end)
    if rowLabel then
        local lbl = AT.RowLabel(row, rowLabel)
        row._colLabel = lbl
    end
    -- LayoutPage pins _colCtrl to the column, label or not.
    row._colCtrl = b
    row.button = b
    return row
end

-- Several related buttons on one line, aligned to one edge.
-- list = { { label = s, onClick = fn, quiet = bool, go = bool, visibleFn = fn, w = n }, ... }
-- align = "right" (default) or "left"
function AT.RowActions(pg, list, align, visibleFn)
    local row = AT.AddRow(pg, LAY.rowH + 4, visibleFn)
    local made = {}
    for i, spec in ipairs(list) do
        local make = AT.MakeSmallButton
        if spec.go then make = AT.MakeGoButton elseif spec.quiet then make = AT.MakeQuietButton end
        local b = make(row, spec.label, spec.w or 150)
        b:SetScript("OnClick", function() AT.CloseDropdown() spec.onClick() end)
        made[i] = { btn = b, vis = spec.visibleFn }
    end
    -- Re-packed every pass, so a button showing or hiding leaves no hole.
    row._sync = function()
        local shown = {}
        for _, m in ipairs(made) do
            if (not m.vis) or m.vis() then shown[#shown + 1] = m.btn else m.btn:Hide() end
        end
        -- a narrow column: the buttons give up their spare width, not their words
        local room, need = AT.RowRoom(row), 24 + 8 * (#shown - 1)
        for _, b in ipairs(shown) do need = need + (ButtonNeed(b)) end
        local tight = room ~= nil and need > room + 12
        for _, b in ipairs(shown) do
            local full, least = ButtonNeed(b)
            local w = tight and least or full
            if b:GetWidth() ~= w then b:SetWidth(w) end
            b._atW = w   -- the layout's width, not a new floor
        end
        local prev
        for _, b in ipairs(shown) do
            b:ClearAllPoints()
            if align == "left" then
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
                else b:SetPoint("LEFT", 12, 0) end
            else
                if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0)
                else b:SetPoint("RIGHT", -12, 0) end
            end
            b:Show()
            prev = b
        end
    end
    return row
end

-- A hairline between two parts of one section that don't need two headers.
function AT.RowDivider(pg, visibleFn)
    local row = AT.AddRow(pg, 9, visibleFn)
    local line = row:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    line:SetVertexColor(COL.hair[1], COL.hair[2], COL.hair[3], 1)
    line:SetPoint("LEFT", 12, 0)
    line:SetPoint("RIGHT", -12, 0)
    line:SetHeight(1)
    row._sync = function() line:SetHeight(AT.Hairline(row)) end
    return row
end

function AT.RowDesc(pg, text, h, visibleFn)
    local row = AT.AddRow(pg, h or LAY.descH, visibleFn)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, "")
    fs:SetPoint("TOPLEFT", 10, -2)
    fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3]); fs:SetText(Tr(text))
    -- The text wraps and the row grows to hold it (h is a minimum). The width
    -- comes from the page: the row itself is unsized on the first pass.
    row._minH = h or LAY.descH
    row._sync = function()
        local w = AT.RowRoom(row)
        -- No width yet: flag the page so LayoutPage runs again once it exists.
        if not w then pg._sizeUnresolved = true return end
        fs:SetWidth(w - 12)
        local want = math.max(row._minH, math.floor((fs:GetStringHeight() or 12) + 8))
        if row._h ~= want then row._h = want row:SetHeight(want) end
    end
    return row
end

-- Discord footer

-- Addons cannot open URLs, so the button shows a copy popup with the invite
-- selected for Ctrl+C. Reserve ~34px at the window bottom for the footer band.
function AT.AddDiscordFooter(p, globalName)
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    line:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1)
    line:SetPoint("BOTTOMLEFT", 10, 32); line:SetPoint("BOTTOMRIGHT", -10, 32)
    line:SetHeight(1)
    local b = CreateFrame("Button", nil, p, "BackdropTemplate")
    b:SetSize(84, 20); b:SetPoint("BOTTOMLEFT", 10, 9); Skin(b, COL.well)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, ""); fs:SetPoint("CENTER")
    fs:SetText("|cff" .. AT.Hex(COL.discord):upper() .. "Discord|r")
    local hint = p:CreateFontString(nil, "OVERLAY")
    hint:SetFont(AT.FONT, 11, "")
    hint:SetPoint("LEFT", b, "RIGHT", 10, 0)
    hint:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    hint:SetText(Tr("Questions or help? Join the Arc UI Discord"))
    b:SetScript("OnEnter", function()
        b:SetBackdropBorderColor(COL.blurple[1], COL.blurple[2], COL.blurple[3], 1)
    end)
    b:SetScript("OnLeave", function()
        b:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
    end)
    b:SetScript("OnClick", function()
        if not AT.copyPopup then
            local d = CreateFrame("Frame", globalName, UIParent, "BackdropTemplate")
            d:SetSize(300, 70); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true)
            Skin(d, COL.panel, COL.arc)
            local t = d:CreateFontString(nil, "OVERLAY")
            t:SetFont(AT.FONT, 12, ""); t:SetPoint("TOP", 0, -10)
            t:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
            t:SetText(Tr("Press Ctrl+C to copy, then open it in your browser"))
            local eb = CreateFrame("EditBox", nil, d, "BackdropTemplate")
            eb:SetSize(272, 22); eb:SetPoint("TOP", 0, -32); Skin(eb, COL.well)
            eb:SetFont(AT.FONT, 12, ""); eb:SetTextInsets(6, 6, 0, 0)
            eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]); eb:SetAutoFocus(false)
            eb:SetScript("OnEscapePressed", function() d:Hide() end)
            eb:SetScript("OnEnterPressed", function() d:Hide() end)
            eb:SetScript("OnEditFocusLost", function() d:Hide() end)
            if globalName then tinsert(UISpecialFrames, globalName) end
            d.box = eb; AT.copyPopup = d
        end
        AT.copyPopup:ClearAllPoints()
        AT.copyPopup:SetPoint("CENTER", p, "CENTER", 0, 0)
        AT.copyPopup:Show(); AT.copyPopup:Raise()
        AT.copyPopup.box:SetText(AT.DISCORD)
        AT.copyPopup.box:SetFocus(); AT.copyPopup.box:HighlightText()
    end)
    return b
end

-- A toc-loaded file's return value is discarded, so AT goes on the addon
-- namespace.
local _ADDON, NS = ...
NS.AT = AT
