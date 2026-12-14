-- The Blizzard look, the game's own window: the metal frame on dark rock, an
-- inset page, the game's tabs, red buttons and checkboxes, the auction house
-- list's stripes, white words with the game font's shadow. The standalone starts
-- in it. A copy bundled under another folder starts in the Arc look, and wears
-- this one once its player turns it on.
-- Runs right after the theme file: a palette only paints what is built after it.
local ADDON, NS = ...
local AT = NS.AT

local Look = { game = false }
NS.Look = Look
-- What draws reads the look through NS.OnLook: at once, and again when the player's own pick (known only once the
-- addon's saves load) takes the look back to the Arc look.
local hooks = {}
function NS.OnLook(fn)
    hooks[#hooks + 1] = fn
    fn()
end

local HOSTED = ADDON ~= "ConsumePlanner"
local DEFAULT = HOSTED and "arc" or "game"

AT.PALETTES.game = {
    col = {
        bg = "171717", panel = "1C1A16", well = "0B0B0B", box = "101010",
        line = "3A3326", line2 = "5E5034",
        ink = "FFFFFF", dim = "C8C8C8", faint = "A0A0A0",
        arc = "FFD100", arcDeep = "6E5A1E",
        btn = "7E1F1A", btnHover = "9A2A22", steel = "5E5034",
        title = "FFD100", chev = "FFD100", rule = "5E4E2C", hair = "4E4430",
        lead = "FFD100", leadEdge = "B8933A", focus = "B8933A", fill = "D9A520",
        sel = "3A2E10", head = "24201A", word = "FFD100", discord = "FFD100",
        go = "7E1F1A", goHover = "9A2A22", goEdge = "B8933A",
        danger = "B8933A", dangerInk = "FFD100", dangerFill = "7E1F1A",
        dangerHover = "9A2A22", dangerEdge = "B8933A",
    },
    look = { tabs = "folder", sections = "plain" },
}
AT.UsePalette("game")

local RGB, COL, WHITE = AT.RGB, AT.COL, AT.WHITE
Look.game = true
-- What the palette cannot say: text roles, done rows, the list box, the row
-- art, the bar, and the Raid night box (a tooltip).
Look.go, Look.bad, Look.info = RGB("62D462"), RGB("FF5E5E"), RGB("5CB6FF")
Look.doneAlpha, Look.doneInk = 0.55, RGB("C8C8C8")
Look.listBg, Look.listEdge = { 0, 0, 0, 0.35 }, RGB("3A3326")
-- the list's rows part by stripes, not rules
Look.rowRule = { 0, 0, 0, 0 }
Look.rowArt = { stripe = "auctionhouse-rowstripe-1", hover = "auctionhouse-ui-row-highlight",
    select = "auctionhouse-ui-row-select" }
Look.bar, Look.track, Look.barTex = RGB("D9A520"), RGB("0A0A0A"), "Interface\\TargetingFrame\\UI-StatusBar"
Look.pageShows, Look.plainTitles = true, true
Look.titleInk, Look.titleAccent, Look.titleDim = RGB("FFD100"), RGB("FFD100"), RGB("A6A6A6")
Look.btnInk, Look.btnOff = RGB("FFD100"), RGB("9A9A9A")
-- the tags and item quality on a dark page, for every surface (the box, the bank view, Buy Consumes); rare and epic
-- a shade lighter than the game's so they read at 4.5:1 on the window's dark
Look.tags = { damage = RGB("F2A65A"), utility = RGB("B58CF2"), defensive = RGB("5B9DF0") }
Look.quality = { [0] = RGB("9D9D9D"), [1] = RGB("FFFFFF"), [2] = RGB("1EFF00"), [3] = RGB("3A92F0"),
    [4] = RGB("B565F5"), [5] = RGB("FF8000"), [6] = RGB("E6CC80"), [7] = RGB("00CCFF") }
-- a list update's kinds, as the review rows' chips show them: words, edge
Look.kinds = { New = { RGB("62D462"), RGB("3E7A3E") }, Changed = { RGB("FFD100"), RGB("8C7644") },
    Replaced = { RGB("FFD100"), RGB("8C7644") }, Removed = { RGB("FF7A6E"), RGB("8A3A32") },
    yours = { RGB("7CC4FF"), RGB("3A5E86") } }
-- the Raid night box as a tooltip (design\GAMELOOK.md): no header band, no rules
Look.box = {
    bg = RGB("000000"), bgAlpha = 0.7, edge = RGB("B0B0B0"), edgeAlpha = 0.9, edgeW = 2,
    edgeArt = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    headInk = RGB("FFD100"), ink = RGB("FFFFFF"), dim = RGB("BFBFBF"), tick = RGB("FFD100"),
    doneAlpha = 0.5, shadow = true,
}

local function Tint(t, c, a) t:SetVertexColor(c[1], c[2], c[3], a or 1) end
-- the title's middle below the window's top, as the game's frames place theirs
local TITLE_Y = 11
Look.titleY = TITLE_Y

-- The player picks this look or the Arc look: on the Settings tab, or for a bundled copy on the page of the addon it
-- ships in. The pick is saved for every character and takes effect after a reload, before any window is built. Only a
-- pick other than the copy's own first look is saved.
local function Saved()
    local db = rawget(_G, "ConsumePlannerDB")
    return type(db) == "table" and db or nil
end
NS.LookChoice = {
    hosted = HOSTED,
    items = { { value = "game", text = "Blizzard" }, { value = "arc", text = "Arc" } },
    get = function()
        local db = Saved()
        local v = db and db.theme
        return (v == "game" or v == "arc") and v or DEFAULT
    end,
    set = function(v)
        local db = Saved()
        if db then db.theme = (v == "game" or v == "arc") and v ~= DEFAULT and v or nil end
    end,
    live = function() return Look.game and "game" or "arc" end,
}
-- the one switch for a bundled copy's look, by name, for the page of the addon it ships in
if HOSTED then
    local LC = NS.LookChoice
    _G[ADDON .. "Look"] = {
        IsOn = function() return LC.get() == "game" end,
        SetOn = function(on) LC.set(on and "game" or "arc") end,
        NeedsReload = function() return LC.get() ~= LC.live() end,
    }
end
local loaded = CreateFrame("Frame")
loaded:RegisterEvent("ADDON_LOADED")
loaded:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    if NS.LookChoice.get() ~= "arc" then return end
    for k in pairs(Look) do Look[k] = nil end
    Look.game = false
    AT.UsePalette("classic")
    for _, fn in ipairs(hooks) do fn() end
end)

-- The game font's drop shadow on every word of a frame, once each; a frame
-- whose regions and children did not change since the last pass is skipped.
local function Shade(f)
    local n = select("#", f:GetRegions()) + select("#", f:GetChildren())
    if f._shadeN ~= n then
        f._shadeN = n
        for _, r in ipairs({ f:GetRegions() }) do
            if r:GetObjectType() == "FontString" and not r._shaded then
                r._shaded = true
                r:SetShadowOffset(1, -1)
                r:SetShadowColor(0, 0, 0, 0.9)
            end
        end
    end
    for _, c in ipairs({ f:GetChildren() }) do Shade(c) end
end
Look.Shade = Shade

-- A window title, all in the game's gold.
local brand = AT.Brand
function AT.Brand(first, rest)
    if not Look.game then return brand(first, rest) end
    return "|cff" .. AT.Hex(Look.titleAccent) .. first .. rest .. "|r"
end

-- The game's red button (UIPanelButtonTemplate): three slices of one texture,
-- its pressed and greyed states and its glow, gold words, grey while it cannot
-- act. The theme's fill, edges and bevel step aside; the words keep their place.
local BTN = "Interface\\Buttons\\UI-Panel-Button-"
local SLICE = { { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }
local function Slices(b, layer, file, blend)
    local t = {}
    for i = 1, 3 do
        local s = b:CreateTexture(nil, layer)
        s:SetTexture(file)
        s:SetTexCoord(SLICE[i][1], SLICE[i][2], 0, 0.6875)
        if blend then s:SetBlendMode(blend) end
        t[i] = s
    end
    t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("BOTTOMLEFT")
    t[3]:SetPoint("TOPRIGHT"); t[3]:SetPoint("BOTTOMRIGHT")
    t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT"); t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
    return t
end

-- the same art for a frame that only looks like a button
Look.redArt, Look.Slices = BTN, Slices

local function Caps(b)
    local a = b._art
    if not a then return end
    local e = math.min(12, (b:GetWidth() or 24) / 2)
    for _, set in ipairs({ a.up, a.hl }) do
        set[1]:SetWidth(e)
        set[3]:SetWidth(e)
    end
end

local function ArtState(b)
    local a = b._art
    if not a then return end
    local off = not b:IsEnabled() or b._goOn == false
    local file = BTN .. (off and "Disabled" or (a.down and "Down" or "Up"))
    for i = 1, 3 do a.up[i]:SetTexture(file) end
    if b.fs and a.set then
        local c = off and Look.btnOff or Look.btnInk
        a.set(b.fs, c[1], c[2], c[3])
    end
end

local function Dress(b)
    if b._art then return b end
    local skin = { [b._atFill or false] = true }
    for _, e in pairs(b._atEdges or {}) do skin[e] = true end
    for _, r in ipairs({ b:GetRegions() }) do
        if r:GetObjectType() == "Texture" and not skin[r] then r:Hide() end
    end
    if b._atFill then b._atFill:Hide() end
    for _, e in pairs(b._atEdges or {}) do e:Hide() end
    local a = { up = Slices(b, "BACKGROUND", BTN .. "Up"), hl = Slices(b, "HIGHLIGHT", BTN .. "Highlight", "ADD") }
    b._art = a
    if b.fs then
        a.set = b.fs.SetTextColor
        b.fs.SetTextColor = function() end
        b.fs:SetShadowOffset(1, -1)
        b.fs:SetShadowColor(0, 0, 0, 0.9)
    end
    for _, k in ipairs({ "SetEnabled", "Enable", "Disable" }) do
        local f = b[k]
        b[k] = function(self, ...)
            f(self, ...)
            ArtState(self)
        end
    end
    local setW = b.SetWidth
    b.SetWidth = function(self, w)
        setW(self, w)
        Caps(self)
    end
    b:HookScript("OnMouseDown", function(self) a.down = true ArtState(self) end)
    b:HookScript("OnMouseUp", function(self) a.down = nil ArtState(self) end)
    b:HookScript("OnShow", function(self) a.down = nil ArtState(self) end)
    Caps(b)
    ArtState(b)
    return b
end
Look.Dress = Dress

local makeSmall = AT.MakeSmallButton
function AT.MakeSmallButton(parent, label, w)
    if not Look.game then return makeSmall(parent, label, w) end
    return Dress(makeSmall(parent, label, w))
end

local paintGo = AT.PaintGo
function AT.PaintGo(b, on)
    paintGo(b, on)
    if Look.game then ArtState(b) end
end

-- The board's quiet button: no fill, a gold-brown edge, dim words; white on a
-- faint gold under the mouse. It drops the red art the small button put on.
local QUIET_EDGE = RGB("B8933A")
local makeQuiet = AT.MakeQuietButton
function AT.MakeQuietButton(parent, label, w)
    local b = makeQuiet(parent, label, w)
    if not Look.game then return b end
    local a = b._art
    if a then
        for _, set in ipairs({ a.up, a.hl }) do for _, t in ipairs(set) do t:Hide() end end
        if a.set then b.fs.SetTextColor = a.set end
        b._art = nil
    end
    if b._atFill then b._atFill:Show() end
    for _, e in pairs(b._atEdges or {}) do e:Show() end
    local function Rest()
        b:SetBackdropColor(0, 0, 0, 0)
        b:SetBackdropBorderColor(QUIET_EDGE[1], QUIET_EDGE[2], QUIET_EDGE[3], 1)
        b.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    end
    b:SetScript("OnEnter", function()
        b:SetBackdropColor(1, 0.82, 0, 0.15)
        b:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
        b.fs:SetTextColor(1, 1, 1)
    end)
    b:SetScript("OnLeave", Rest)
    Rest()
    return b
end

-- The game's own checkbox from its options panel (checkbox-minimal with its
-- tick, checkmark-minimal), a little larger than the 18 it clicks in, as the
-- game draws it; a soft light under the mouse.
local makeCheck = AT.MakeCheckbox
function AT.MakeCheckbox(parent)
    local c = makeCheck(parent)
    if not Look.game then return c end
    if c._atFill then c._atFill:Hide() end
    for _, e in pairs(c._atEdges or {}) do e:Hide() end
    local box = c:CreateTexture(nil, "BACKGROUND")
    box:SetAtlas("checkbox-minimal")
    box:SetPoint("TOPLEFT", -6, 6)
    box:SetPoint("BOTTOMRIGHT", 6, -5)
    c.artBox = box
    c.check:SetAtlas("checkmark-minimal")
    c.check:SetDesaturated(false)
    c.check:SetVertexColor(1, 1, 1, 1)
    c.check:ClearAllPoints()
    c.check:SetPoint("CENTER", 0, 0)
    c.check:SetSize(30, 29)
    c.glow:SetTexture(WHITE)
    c.glow:SetBlendMode("ADD")
    c.glow:SetVertexColor(1, 1, 1, 0.1)
    c.glow:ClearAllPoints()
    c.glow:SetAllPoints()
    return c
end

-- The game's dropdown (WowStyle1DropdownTemplate): its dark text holder and its
-- gold arrow button, lit under the mouse. The field keeps its size and words.
local makeDropdown = AT.MakeDropdown
function AT.MakeDropdown(owner, parent, w, itemsFn, get, set, onSelect)
    local b = makeDropdown(owner, parent, w, itemsFn, get, set, onSelect)
    if not Look.game then return b end
    if b._atFill then b._atFill:Hide() end
    for _, e in pairs(b._atEdges or {}) do e:Hide() end
    for _, k in ipairs({ b:GetChildren() }) do
        if k:GetObjectType() == "Frame" then k:Hide() end
    end
    local holder = b:CreateTexture(nil, "BACKGROUND")
    holder:SetAtlas("common-dropdown-textholder")
    holder:SetPoint("TOPLEFT", -6, 5)
    holder:SetPoint("BOTTOMRIGHT", 6, -7)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    arrow:SetAtlas("common-dropdown-a-button", true)
    arrow:SetSize((arrow:GetWidth() or 0) * 0.8, (arrow:GetHeight() or 0) * 0.8)
    arrow:SetPoint("RIGHT", 1, -2)
    b:HookScript("OnEnter", function() arrow:SetAtlas("common-dropdown-a-button-hover") end)
    b:HookScript("OnLeave", function() arrow:SetAtlas("common-dropdown-a-button") end)
    b.artHolder, b.artArrow = holder, arrow
    return b
end

-- The game's input box border (InputBoxTemplate: common-search-border, three
-- slices a little taller than the box); the box keeps its size and words.
local function Field(box)
    if not Look.game or box.artLeft then return box end
    if box._atFill then box._atFill:Hide() end
    for _, e in pairs(box._atEdges or {}) do e:Hide() end
    local h = (box:GetHeight() or 18) + 2
    local l = box:CreateTexture(nil, "BACKGROUND")
    l:SetAtlas("common-search-border-left")
    l:SetSize(8, h)
    l:SetPoint("LEFT", -5, 0)
    local r = box:CreateTexture(nil, "BACKGROUND")
    r:SetAtlas("common-search-border-right")
    r:SetSize(8, h)
    r:SetPoint("RIGHT", 0, 0)
    local m = box:CreateTexture(nil, "BACKGROUND")
    m:SetAtlas("common-search-border-middle")
    m:SetHeight(h)
    m:SetPoint("LEFT", l, "RIGHT")
    m:SetPoint("RIGHT", r, "LEFT")
    box.artLeft, box.artMid, box.artRight = l, m, r
    return box
end
Look.Field = Field

local rowInput = AT.RowInput
function AT.RowInput(...)
    local row = rowInput(...)
    local box = row._colCtrl
    if Look.game and box and box:GetObjectType() == "EditBox" then Field(box) end
    return row
end

-- A list's box framed as the auction house frames its lists: the list's own
-- background (auctionhouse-background-index) under the rows and the inset edge
-- (InsetFrameTemplate) over them. Rows, sizes and the scroll stay as they are.
function Look.ListFrame(box, sub)
    if not Look.game then return end
    if box._atFill then box._atFill:Hide() end
    for _, e in pairs(box._atEdges or {}) do e:Hide() end
    local bg = box:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAtlas("auctionhouse-background-index")
    bg:SetAllPoints()
    if sub and sub._bg then sub._bg:SetAlpha(0) end
    local edge = CreateFrame("Frame", nil, box)
    edge:SetAllPoints()
    edge:SetFrameLevel((sub and sub:GetFrameLevel() or box:GetFrameLevel()) + 5)
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
        NineSliceUtil.ApplyLayoutByName(edge, "InsetFrameTemplate")
    end
    box.artBg, box.artEdge = bg, edge
end

-- The window: the game's metal frame without a portrait over dark rock, the
-- title centred in gold, the game's red close button, and an inset page under
-- the pages. The theme's own edges step aside; no size or place changes.
local createWindow = AT.CreateWindow
function AT.CreateWindow(globalName, opts)
    local p = createWindow(globalName, opts)
    if not Look.game then return p end
    local e = p._atEdges
    for _, t in pairs(e or {}) do t:Hide() end
    local rock = p:CreateTexture(nil, "BACKGROUND", nil, 1)
    rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
    rock:SetHorizTile(true)
    rock:SetVertTile(true)
    rock:SetAllPoints()
    p._artRock = rock
    local frame = CreateFrame("Frame", nil, p)
    frame:SetAllPoints()
    frame:SetFrameLevel(p:GetFrameLevel() + 20)
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
        NineSliceUtil.ApplyLayoutByName(frame, "ButtonFrameTemplateNoPortrait")
    end
    p._artFrame = frame
    local bar = p.titleBar
    -- the title and the close button stand over the frame's art, as the game's title does
    bar:SetFrameLevel(frame:GetFrameLevel() + 2)
    bar:SetBackdropColor(0, 0, 0, 0)
    for _, t in pairs(bar._atEdges or {}) do t:Hide() end
    p.titleText:ClearAllPoints()
    -- where the game's own title sits in the metal band: 11 below the frame's top, not the bar's middle
    p.titleText:SetPoint("CENTER", bar, "TOP", 0, -(TITLE_Y - 1))
    p.titleText:SetFont(AT.FONT, 14, "")
    for _, r in ipairs({ bar:GetRegions() }) do
        if r:GetObjectType() == "FontString" and r ~= p.titleText then
            r:SetTextColor(Look.titleDim[1], Look.titleDim[2], Look.titleDim[3])
        end
    end
    for _, close in ipairs({ bar:GetChildren() }) do
        if close._atFill then close._atFill:Hide() end
        for _, t in pairs(close._atEdges or {}) do t:Hide() end
        for _, r in ipairs({ close:GetRegions() }) do
            if r:GetObjectType() == "FontString" then r:Hide() end
        end
        local art = {}
        for k, atlas in pairs({ up = "RedButton-Exit", down = "RedButton-exit-pressed" }) do
            local t = close:CreateTexture(nil, "ARTWORK")
            t:SetAtlas(atlas)
            t:SetPoint("TOPLEFT", -3, 3)
            t:SetPoint("BOTTOMRIGHT", 3, -3)
            art[k] = t
        end
        art.down:Hide()
        local hl = close:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAtlas("RedButton-Highlight")
        hl:SetBlendMode("ADD")
        hl:SetPoint("TOPLEFT", -3, 3)
        hl:SetPoint("BOTTOMRIGHT", 3, -3)
        close:SetScript("OnEnter", nil)
        close:SetScript("OnLeave", nil)
        close:HookScript("OnMouseDown", function() art.up:Hide() art.down:Show() end)
        close:HookScript("OnMouseUp", function() art.down:Hide() art.up:Show() end)
        close._art = art
        close:SetFrameLevel(bar:GetFrameLevel() + 1)
        p.closeButton = close
    end
    -- the inset page (InsetFrameTemplate) from under the tabs to over the footer
    local inset = CreateFrame("Frame", nil, p)
    inset:SetPoint("TOPLEFT", 7, -58)
    inset:SetPoint("BOTTOMRIGHT", -7, 36)
    inset:SetFrameLevel(p:GetFrameLevel())
    local marble = inset:CreateTexture(nil, "BACKGROUND", nil, -6)
    marble:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
    marble:SetHorizTile(true)
    marble:SetVertTile(true)
    marble:SetAllPoints()
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
        NineSliceUtil.ApplyLayoutByName(inset, "InsetFrameTemplate")
    end
    p._artInset = inset
    Shade(bar)
    return p
end

-- A window's pages let the inset show through.
local newPage = AT.NewPage
function AT.NewPage(parent)
    local pg = newPage(parent)
    if Look.game and parent and parent._artInset then pg._bg:SetAlpha(0) end
    return pg
end

-- The game's top tabs (PanelTopTabButtonTemplate): the tab art turned upside
-- down to three quarters of its height, the open tab's own art, a glow under
-- the mouse; gold words on a closed tab, white on the open one.
local TAB_ART = {
    off = { "uiframe-tab-left", "_uiframe-tab-center", "uiframe-tab-right" },
    on = { "uiframe-activetab-left", "_uiframe-activetab-center", "uiframe-activetab-right" },
}
local TAB_X = { off = { -3, 7 }, on = { -1, 8 } }
local function TabSet(chip, kind, layer, blend)
    local t = {}
    for i = 1, 3 do
        local s = chip:CreateTexture(nil, layer)
        s:SetAtlas(TAB_ART[kind == "hl" and "off" or kind][i], true)
        s:SetTexCoord(0, 1, 1, 0.25)
        s:SetHeight((s:GetHeight() or 0) * 0.75)
        if blend then
            s:SetBlendMode(blend)
            s:SetAlpha(0.4)
        end
        t[i] = s
    end
    local x = TAB_X[kind == "hl" and "off" or kind]
    t[1]:SetPoint("BOTTOMLEFT", chip, "BOTTOMLEFT", x[1], 0)
    t[3]:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", x[2], 0)
    t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT")
    t[2]:SetPoint("TOPRIGHT", t[3], "TOPLEFT")
    return t
end

local addTabs = AT.AddTabs
function AT.AddTabs(p, tabs, pages, y)
    if not Look.game then return addTabs(p, tabs, pages, y) end
    local had = {}
    for _, r in ipairs({ p:GetRegions() }) do had[r] = true end
    addTabs(p, tabs, pages, y)
    -- the tabs stand on the inset's own edge, not the theme's line
    for _, r in ipairs({ p:GetRegions() }) do
        if not had[r] and r:GetObjectType() == "Texture" then
            r:Hide()
            p._artTabLine = r
        end
    end
    for _, d in pairs(p._tabs) do
        d.art = { off = TabSet(d.chip, "off", "BACKGROUND"), on = TabSet(d.chip, "on", "BACKGROUND"),
            hl = TabSet(d.chip, "hl", "HIGHLIGHT", "ADD") }
    end
    local function Paint()
        for name, d in pairs(p._tabs) do
            local on = name == p._activeTab
            if d.chip._atFill then d.chip._atFill:Hide() end
            for _, t in pairs(d.chip._atEdges or {}) do t:Hide() end
            for i = 1, 3 do
                d.art.off[i]:SetShown(not on)
                d.art.on[i]:SetShown(on)
                d.art.hl[i]:SetShown(not on)
            end
            if on then d.fs:SetTextColor(1, 1, 1) else d.fs:SetTextColor(1, 0.82, 0) end
        end
    end
    local select = p.SelectTab
    p.SelectTab = function(name)
        select(name)
        Paint()
    end
    for _, d in pairs(p._tabs) do
        d.chip:HookScript("OnClick", Paint)
        d.chip:SetScript("OnEnter", nil)
        d.chip:SetScript("OnLeave", nil)
        Shade(d.chip)
    end
    Paint()
    return p.SelectTab
end

-- Section titles as written, in the game's gold, a step larger, over the
-- options panel's divider (Options_HorizontalDivider) in place of the hairline.
local section = AT.Section
function AT.Section(pg, text, opts)
    local box = section(pg, text, opts)
    if not Look.game then return box end
    local sec = pg._curSection
    if sec and sec.title and sec.hr then
        sec.title:SetFont(AT.FONT, 13, "")
        sec.title:SetText(AT.Tr(text))
        sec.hr:SetAtlas("Options_HorizontalDivider", true)
        sec.hr:SetVertexColor(1, 1, 1, 1)
        sec.hrH = sec.hr:GetHeight() or 0
    end
    return box
end

-- Every layout shades the page's new words and gives each divider its own height back (the theme sets a hairline).
local layoutPage = AT.LayoutPage
function AT.LayoutPage(pg)
    layoutPage(pg)
    if not Look.game then return end
    for _, sec in ipairs(pg._sections or {}) do
        if sec.hrH and sec.hrH > 0 and sec.hr:IsShown() then
            -- centred on the hairline's spot, so the rows under it keep clear
            local h = math.min(sec.hrH, 6)
            local a, ra, rpa, xa, ya = sec.hr:GetPoint(1)
            local b, rb, rpb, xb, yb = sec.hr:GetPoint(2)
            if a and b then
                sec.hr:ClearAllPoints()
                sec.hr:SetPoint(a, ra, rpa, xa, ya + h / 2)
                sec.hr:SetPoint(b, rb, rpb, xb, yb + h / 2)
            end
            sec.hr:SetHeight(h)
        end
    end
    Shade(pg)
end

-- The footer: no line of its own (the inset's edge parts it), the Discord
-- button in the red art.
local footer = AT.AddDiscordFooter
function AT.AddDiscordFooter(p, globalName)
    if not Look.game then return footer(p, globalName) end
    local had = {}
    for _, r in ipairs({ p:GetRegions() }) do had[r] = true end
    local b = footer(p, globalName)
    for _, r in ipairs({ p:GetRegions() }) do
        if not had[r] then
            if r:GetObjectType() == "Texture" then
                r:Hide()
                p._artFootLine = r
            else
                r:SetShadowOffset(1, -1)
                r:SetShadowColor(0, 0, 0, 0.9)
            end
        end
    end
    return Dress(b)
end
