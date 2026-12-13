-- Smart Gear window: every gear slot as a brass socket around the player's silhouette, each piped into a rail; the
-- whole pipe lights for the picked slot and for each slot that would swap at the place previewed. A click on a socket
-- opens that slot's rules in the panel on the right. Reads gear and rules only through SG.Rules.
local ADDON, ns = ...
local SG = ns
local AT = ns.AT
local COL = AT.COL
local Win = {}
SG.Window = Win

-- Every length below is the board's (canvas "Smart Gear: the character window", boards Main / Rails / Dwarf), drawn
-- at K times the code's units; U() turns one into whole physical pixels of the window.
Win.K = 1.17
local B = {
    title = 32, bar = 60, area = 768, foot = 36, left = 690, right = 500,
    sock = 60, ring = 4, shade = 2, glow = 12, icon = 40, badge = 18, badgeOff = 6,
    colL = 146, colR = 484, top = 20, step = 76, botX = 215, botStep = 100, botY = 630,
    labL = 0, labR = 552, labWL = 140, labWR = 138, labDY = 6, labWB = 110, labDXB = 25, labDYB = 64,
    -- wide enough that the shoulders are never cut at its sides; same height and centre
    MODEL = { 200, 30, 290, 566 },
    chipH = 28, chipPad = 12, chipGap = 8, barPad = 14, box = 21,
}
Win.BOARD = B

-- The silhouette: the live model fogged to one colour. Not yet seen in game (the /sgprobe probe decides); these
-- three numbers are the only place to change it.
Win.FOG = { color = { 0.72, 0.53, 0.17 }, near = 0, far = 0.1 }
-- The camera's distance (1 = the game's own framing, which leaves a short race small in the frame).
Win.CAM = 0.85

-- The sockets' colours. No connecting lines, so it reads like the character sheet.
local function Hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 } end
local PIPE = {
    under = Hex("140B04"), underW = 9,
    rail = Hex("8A6A40"), railW = 5, railHi = Hex("C9A26A"), railHiW = 1.5,
    stub = Hex("5E4A34"), stubOn = Hex("C2843C"), stubSel = Hex("F0A93A"), stubW = 5, stubSelW = 6,
    shine = Hex("7E6A52"), shineOn = Hex("F6D29A"), shineW = 1.5,
    lit = Hex("C2843C"), litSel = Hex("F0A93A"), litW = 6,
    flow = Hex("FFE3A0"), flowW = 3, dash = 6, gap = 10,
    node = Hex("5E4A34"), nodeOn = Hex("B8862B"),
    ring = Hex("B8862B"), shade = Hex("4A3418"), well = Hex("140D07"), good = Hex("A8D26A"),
    -- a slot with no rules dims, so the slots that have a sequence stand out
    dimRing = Hex("3E2E1E"), dimW = 2, dimIcon = 0.45, dimText = 0.5, swapGlow = 0.2, selGlow = 0.35,
}
Win.PIPE = PIPE

local LEFT = { "slot1", "slot2", "slot3", "slot15", "slot5", "slot4", "slot19", "slot9" }
local RIGHT = { "slot10", "slot6", "slot7", "slot8", "slot11", "slot12", "slot13", "slot14" }
local BOTTOM = { "slot16", "slot17", "slot18" }
local WORD = { slot1 = "Head", slot2 = "Neck", slot3 = "Shoulder", slot15 = "Back", slot5 = "Chest", slot4 = "Shirt",
    slot19 = "Tabard", slot9 = "Wrist", slot10 = "Hands", slot6 = "Waist", slot7 = "Legs", slot8 = "Feet",
    slot11 = "Ring 1", slot12 = "Ring 2", slot13 = "Trinket 1", slot14 = "Trinket 2", slot16 = "Main Hand",
    slot17 = "Off Hand", slot18 = "Ranged" }
-- the game never swaps these, so they show greyed
Win.NOSWAP = { slot4 = true, slot19 = true }
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local TITLE_ICON = "Interface\\Icons\\Trade_Engineering"

local function Rules() return SG.Rules end

-- Forever keeps the ranged slot; retail has none, and its character sheet has no ranged button.
function Win.HasRanged() return _G.CharacterRangedSlot ~= nil end

local function Word(key)
    local R = Rules()
    return (R and R.WORD and R.WORD[key]) or WORD[key] or key
end

-- Whole pixels. The window and the page body each keep their own grid; a body's methods read it first.
local px = 1
local function Use(o) if o.px then px = o.px end end
local function N(v) return math.floor(v / Win.K / px + 0.5) end
local function U(v) return N(v) * px end
local function F(v) return math.floor(v / Win.K + 0.5) end

-- What each slot shows.
local function Item(id)
    local R = Rules()
    if R and R.Item then return R.Item(id) end
    local name, _, q, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
    return { id = id, name = name or ("item " .. id), quality = q or 1, icon = icon or 134400 }
end

local function Worn(key)
    local R = Rules()
    if R and R.Wearing then return R.Wearing(key) end
    return GetInventoryItemID("player", tonumber(key:match("%d+")))
end

local function Seq(key)
    local R = Rules()
    local e = R and R.Get and R.Get(key)
    return (e and e.seq) or {}
end

-- what the slot would wear at the previewed place: the rules' pick, else what it wears now
function Win:Wears(key)
    if Win.NOSWAP[key] then return nil end
    local R = Rules()
    local pick = R and R.Preview and R.Preview(key, self.place)
    return pick or Worn(key)
end

function Win:Swaps(key)
    if Win.NOSWAP[key] then return false end
    local R = Rules()
    local pick = R and R.Preview and R.Preview(key, self.place)
    return pick ~= nil and pick ~= Worn(key)
end

local function QualityRGB(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return COL.ink[1], COL.ink[2], COL.ink[3]
end

-- The places the PREVIEW row offers.
-- Here is where the player stands now; the dungeon and raid chips name the first ones the rules mention, else any.
local function HerePlace()
    local inInstance, kind = IsInInstance()
    local id = select(8, GetInstanceInfo())
    if inInstance and kind == "party" then return { kind = "dungeon", id = id }, "dungeon" end
    if inInstance and kind == "raid" then return { kind = "raid", id = id }, "raid" end
    return { kind = "world" }, "open world"
end

function Win:Places()
    local R = Rules()
    local named = (R and R.PreviewPlaces and R.PreviewPlaces()) or {}
    local here, hereWord = HerePlace()
    local d, r = named.dungeon, named.raid
    return {
        { key = "here", label = "Here", kindWord = hereWord, place = here },
        { key = "dungeon", label = d and d.name or "Dungeon", kindWord = d and "dungeon" or nil,
            place = { kind = "dungeon", id = d and d.id or nil } },
        { key = "raid", label = r and r.name or "Raid", kindWord = r and "raid" or nil,
            place = { kind = "raid", id = r and r.id or nil } },
    }
end

-- Drawing helpers.
local function Tex(parent, layer, sub, rgb, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(AT.WHITE)
    if rgb then t:SetVertexColor(rgb[1], rgb[2], rgb[3], a or 1) end
    return t
end

local function Disc(parent, layer, sub, rgb, a)
    local t = Tex(parent, layer, sub, rgb, a)
    local m = parent:CreateMaskTexture()
    m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(t)
    t:AddMaskTexture(m)
    t._mask = m
    return t
end

local function Paint(t, rgb, a) t:SetVertexColor(rgb[1], rgb[2], rgb[3], a or 1) end

local function Text(parent, size, rgb, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(AT.FONT, F(size), "")
    fs:SetTextColor(rgb[1], rgb[2], rgb[3])
    return fs
end


-- The window.
function Win:Build()
    if self.frame then return self.frame end
    self.sel = self.sel or "slot13"
    self.placeKey = self.placeKey or "here"
    local w
    if self.embedded then
        -- the page body: made inside its host at its fitted scale, never moved there from the screen; no title bar,
        -- drag, ESC or theme scale handler
        w = CreateFrame("Frame", ADDON .. "Page", self.host)
        w:SetScale(self.embedScale or 1)
        AT.Skin(w, COL.bg, COL.line2)
        w.titleBar = CreateFrame("Frame", nil, w)
        w.titleText = w.titleBar:CreateFontString(nil, "OVERLAY")
        w:RegisterEvent("UI_SCALE_CHANGED")
        w:RegisterEvent("DISPLAY_SIZE_CHANGED")
    else
        w = AT.CreateWindow(ADDON .. "Window", { title = AT.Brand("Smart", " Gear"),
            w = 1017, h = 752, minW = 1017, minH = 752, resizable = false })
    end
    self.frame = w

    local bar = w.titleBar
    self.icon = bar:CreateTexture(nil, "ARTWORK")
    self.icon:SetTexture(TITLE_ICON)
    self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    w.titleText:ClearAllPoints()
    w.titleText:SetPoint("LEFT", self.icon, "RIGHT", 6, 0)
    self.who = Text(bar, 13, COL.dim)

    -- the PREVIEW row
    local pv = CreateFrame("Frame", nil, w)
    self.preview = pv
    -- the preview row and the rules header are one band (board C): the same fill, one line under both
    pv.bg = Tex(pv, "BACKGROUND", 0, COL.head)
    pv.bg:SetAllPoints()
    pv.rule = Tex(pv, "BORDER", 0, COL.line)
    pv.word = Text(pv, 13, COL.faint)
    pv.word:SetText("PREVIEW")
    pv.summary = Text(pv, 15, COL.dim)
    pv.summary:SetJustifyH("RIGHT")
    self.chips = {}
    for i = 1, 3 do
        local c = CreateFrame("Button", nil, pv)
        AT.Skin(c, COL.btn, COL.line)
        c.label = Text(c, 15, COL.ink)
        c.kind = Text(c, 12, COL.ink)
        c.kind:SetAlpha(0.8)
        c:SetScript("OnClick", function() self:Pick(c.key) end)
        self.chips[i] = c
    end
    -- in a host's page the sheet switch sits at the preview row's end (the window keeps it in its Settings view)
    if self.embedded then
        local sw = AT.MakeCheckbox(pv)
        sw.label = Text(pv, 15, COL.ink)
        sw.label:SetText("Sheet icons")
        sw:SetScript("OnClick", function()
            local St = SG.Settings
            St.SetSheetIcons(not St.SheetIcons())
            sw:SetOn(St.SheetIcons())
        end)
        AT.Tooltip(sw, "Sheet icons", "A swap icon on each gear slot of your character sheet. A click opens that slot's rules.")
        pv.sheet = sw
    end

    -- the left area: body and sockets
    local area = CreateFrame("Frame", nil, w)
    self.area = area
    -- the preview's line lives at the foot of the left side (Layout puts it there)
    pv.summary:SetParent(area)
    pv.summary:SetJustifyH("LEFT")
    local model = CreateFrame("PlayerModel", nil, area)
    self.model = model
    local canvas = CreateFrame("Frame", nil, area)
    canvas:SetAllPoints(area)
    canvas:SetFrameLevel(model:GetFrameLevel() + 2)
    self.canvas = canvas
    self.sockets = {}
    local function add(key, col, i)
        if key == "slot18" and not Win.HasRanged() then return end
        self:NewSocket(key, col, i)
    end
    for i, key in ipairs(LEFT) do add(key, "L", i - 1) end
    for i, key in ipairs(RIGHT) do add(key, "R", i - 1) end
    for i, key in ipairs(BOTTOM) do add(key, "B", i - 1) end

    -- the right panel: the slot's rules, or the settings
    local panel = CreateFrame("Frame", nil, w)
    self.panel = panel
    panel.bg = Tex(panel, "BACKGROUND", 0, COL.panel)
    panel.bg:SetAllPoints()
    panel.edge = Tex(panel, "BORDER", 0, COL.line)

    -- the footer: Discord on the left, Settings on the right
    local foot = CreateFrame("Frame", nil, w)
    self.foot = foot
    if self.embedded then
        -- the host has its own Discord line
        foot.line = Tex(foot, "BORDER", 0, COL.line)
    else
        local discord = AT.AddDiscordFooter(foot, ADDON .. "CopyLink")
        foot.line = (foot:GetRegions())
        foot.discord = discord
    end
    foot.bg = Tex(foot, "BACKGROUND", 0, COL.panel)
    foot.bg:SetAllPoints()
    foot.settings = AT.MakeSmallButton(foot, "Settings", 92)
    foot.settings:SetScript("OnClick", function() self:ShowSettings(not self.settingsOn) end)

    -- the theme's show / screen handlers snap the window to the screen; embedded in a host's page it stays where the
    -- host puts it
    w:SetScript("OnShow", function(f)
        if not self.embedded then AT.SnapWindow(f) end
        self:Layout(); self:DressModel()
    end)
    w:HookScript("OnHide", function()
        if self.model then self.model:ClearModel() end
        self.dressed = nil
    end)
    local R = Rules()
    if R and R.OnChange then
        R.OnChange(function() if w:IsVisible() then self:Refresh() end end)
    end
    -- the model follows the gear: an equip or a look change dresses it again
    w:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    w:RegisterUnitEvent("UNIT_MODEL_CHANGED", "player")
    w:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    w:SetScript("OnEvent", function(f, event)
        local screen = event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED"
        if screen and not self.embedded then
            f:SetScale(AT.ScaleFor(f))
            if f:IsShown() then AT.SnapWindow(f) end
        end
        -- a body out of sight lays out when it shows again (OnShow dresses its model then)
        if not f:IsVisible() then return end
        if event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_MODEL_CHANGED" then
            self:DressModel()
            if event == "UNIT_MODEL_CHANGED" then return end
        end
        -- a new screen or UI scale moves the pixel grid: lay out again
        if screen then self:Layout() else self:Refresh() end
    end)
    self:MountSequencer()
    return w
end

function Win:NewSocket(key, col, i)
    local area, canvas = self.area, self.canvas
    local off = Win.NOSWAP[key] == true
    local s = CreateFrame("Button", nil, area)
    s.key, s.col, s.i, s.off = key, col, i, off
    s:SetFrameLevel(canvas:GetFrameLevel() + 2)
    s.glow = Disc(s, "BACKGROUND", 0, COL.arc, 0.35)
    s.shade = Disc(s, "BACKGROUND", 1, PIPE.shade)
    s.ring = Disc(s, "BORDER", 0, PIPE.ring)
    s.well = Disc(s, "BORDER", 1, PIPE.well)
    -- the wider well that leaves only a thin ring: a slot with no rules
    s.thin = Disc(s, "BORDER", 1, PIPE.well)
    s.icon = Disc(s, "ARTWORK", 0)
    s.badge = CreateFrame("Frame", nil, s)
    s.badge.bg = Disc(s.badge, "ARTWORK", 0, PIPE.good)
    s.badge.n = Text(s.badge, 11, COL.bg)
    s.badge.n:SetPoint("CENTER", 0, 0)
    s.word = Text(area, 12, COL.faint)
    s.name = Text(area, 15, COL.ink)
    s.name:SetWordWrap(true)
    if s.name.SetMaxLines then s.name:SetMaxLines(2) end
    local align = col == "L" and "RIGHT" or col == "R" and "LEFT" or "CENTER"
    s.word:SetJustifyH(align)
    s.name:SetJustifyH(align)
    s.name:SetJustifyV("TOP")
    if off then
        s:Disable()
        s:SetAlpha(0.45)
        s.word:SetAlpha(0.45)
        s.name:SetAlpha(0.45)
    end
    s:SetScript("OnClick", function() self:Select(key) end)
    s:SetScript("OnEnter", function()
        local id = self:Wears(key)
        if not id then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) end
        GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.sockets[#self.sockets + 1] = s
    self.sockets[key] = s
end

-- Socket top-left in whole pixels of the left area; every gap in a column is the same whole step.
function Win:SocketPx(col, i)
    Use(self)
    if col == "L" then return N(B.colL), N(B.top) + i * N(B.step) end
    if col == "R" then return N(B.colR), N(B.top) + i * N(B.step) end
    return N(B.botX) + i * N(B.botStep), N(B.botY)
end

-- Layout: the one path for the first open, every open and every scale change.
function Win:Layout()
    local w = self.frame
    if not w then return end
    local bar = w.titleBar
    if self.embedded and self.embedScale then w:SetScale(self.embedScale) end
    px = AT.Px(w)
    if px <= 0 then px = 1 end
    self.px = px
    -- the page body has no edge of its own (board C: the Arc Auras window's edge is the only border)
    if self.embedded and w._atEdges then for _, e in pairs(w._atEdges) do e:Hide() end end
    -- levels set by hand never follow a parent that moves or rises (a page moved between panes): set them again
    self.canvas:SetFrameLevel(self.model:GetFrameLevel() + 2)
    for _, s in ipairs(self.sockets) do s:SetFrameLevel(self.canvas:GetFrameLevel() + 2) end
    local hair = AT.Hairline(w)
    local TT = self.embedded and 0 or U(B.title)
    -- the page has no footer: the host carries Discord, and Smart Gear's one setting is a row of the host's page
    local FT = self.embedded and 0 or U(B.foot)
    local W, H = U(B.left) + U(B.right), TT + U(B.bar) + U(B.area) + FT
    -- in a page with its room known the body fills it edge to edge (board C): the rules panel takes the extra width,
    -- the left side the extra height; a whole pixel short so the corner's snap never pushes it out
    local xw, xh = 0, 0
    if self.embedded and self.roomW and self.roomH then
        local s = self.embedScale or 1
        xw = math.max(0, (math.floor(self.roomW / s / px) - 1) * px - W)
        xh = math.max(0, (math.floor(self.roomH / s / px) - 1) * px - H)
        W, H = W + xw, H + xh
    end
    self.extraW, self.extraH = xw, xh
    w:SetSize(W, H)
    if self.embedded then self:PlaceInHost() elseif w:IsShown() then AT.SnapWindow(w) end
    bar:SetShown(not self.embedded)

    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", w, "TOPLEFT", px, -px)
    bar:SetPoint("TOPRIGHT", w, "TOPRIGHT", -px, -px)
    bar:SetHeight(U(B.title) - px)
    local ic = U(18)
    self.icon:SetSize(ic, ic)
    self.icon:ClearAllPoints()
    self.icon:SetPoint("LEFT", bar, "LEFT", U(12), 0)
    self.who:ClearAllPoints()
    self.who:SetPoint("RIGHT", bar, "RIGHT", -U(12 + 20 + 12), 0)

    local pv = self.preview
    pv:ClearAllPoints()
    pv:SetPoint("TOPLEFT", w, "TOPLEFT", 0, -TT)
    -- the header row runs the whole width; the slot's rules start under it
    pv:SetSize(W, U(B.bar))
    pv.rule:ClearAllPoints()
    pv.rule:SetPoint("BOTTOMLEFT", pv, "BOTTOMLEFT", 0, 0)
    pv.rule:SetPoint("BOTTOMRIGHT", pv, "BOTTOMRIGHT", 0, 0)
    pv.rule:SetHeight(hair)
    pv.word:ClearAllPoints()
    pv.word:SetPoint("LEFT", pv, "LEFT", U(B.barPad), 0)
    if pv.sheet then
        pv.sheet.label:ClearAllPoints()
        pv.sheet.label:SetPoint("RIGHT", pv, "RIGHT", -U(B.barPad), 0)
        pv.sheet:SetSize(U(B.box), U(B.box))
        pv.sheet:ClearAllPoints()
        pv.sheet:SetPoint("RIGHT", pv.sheet.label, "LEFT", -U(6), 0)
    end

    local area = self.area
    area:ClearAllPoints()
    area:SetPoint("TOPLEFT", w, "TOPLEFT", 0, -(TT + U(B.bar)))
    area:SetSize(U(B.left), U(B.area) + xh)
    local M = B.MODEL
    self.model:ClearAllPoints()
    self.model:SetPoint("TOPLEFT", area, "TOPLEFT", U(M[1]), -U(M[2]))
    self.model:SetSize(U(M[3]), U(M[4]))
    -- the preview's line sits at the foot of the left area, under the weapons
    pv.summary:ClearAllPoints()
    pv.summary:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", U(B.barPad), U(B.barPad))
    pv.summary:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -U(B.barPad), U(B.barPad))
    pv.summary:SetShown(not self.embedded)

    local panel = self.panel
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", w, "TOPLEFT", U(B.left), -(TT + U(B.bar)))
    panel:SetSize(U(B.right) + xw, U(B.area) + xh)
    panel.edge:ClearAllPoints()
    panel.edge:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.edge:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    panel.edge:SetWidth(hair)
    self:DressSequencer(hair)

    local foot = self.foot
    foot:ClearAllPoints()
    foot:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 0, 0)
    foot:SetSize(W, math.max(FT, px))
    foot:SetShown(not self.embedded)
    if foot.line then
        foot.line:ClearAllPoints()
        foot.line:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, 0)
        foot.line:SetPoint("TOPRIGHT", foot, "TOPRIGHT", 0, 0)
        foot.line:SetHeight(hair)
    end
    -- the host has its own Discord line
    if foot.discord then foot.discord:SetShown(not self.embedded) end
    if foot.discord then
        foot.discord:ClearAllPoints()
        foot.discord:SetPoint("LEFT", foot, "LEFT", U(12), 0)
    end
    foot.settings:ClearAllPoints()
    foot.settings:SetPoint("RIGHT", foot, "RIGHT", -U(12), 0)

    -- sockets and labels
    local S, R2 = N(B.sock), N(B.ring)
    for _, s in ipairs(self.sockets) do
        local x, y = self:SocketPx(s.col, s.i)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", area, "TOPLEFT", x * px, -y * px)
        s:SetSize(S * px, S * px)
        local function ring(t, d)
            local o = (d - S) / 2
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", s, "TOPLEFT", -math.floor(o) * px, math.floor(o) * px)
            t:SetSize(d * px, d * px)
        end
        ring(s.glow, S + 2 * N(B.glow))
        ring(s.shade, S + 2 * N(B.shade))
        ring(s.ring, S)
        ring(s.well, S - 2 * R2)
        ring(s.thin, S - 2 * N(PIPE.dimW))
        local I = N(B.icon)
        if (S - I) % 2 ~= 0 then I = I + 1 end
        ring(s.icon, I)
        local bd = N(B.badge)
        s.badge:ClearAllPoints()
        s.badge:SetPoint("TOPRIGHT", s, "TOPRIGHT", N(B.badgeOff) * px, N(B.badgeOff) * px)
        s.badge:SetSize(bd * px, bd * px)
        s.badge.bg:SetAllPoints(s.badge)
        local lx, ly, lw
        if s.col == "L" then lx, ly, lw = N(B.labL), y + N(B.labDY), N(B.labWL)
        elseif s.col == "R" then lx, ly, lw = N(B.labR), y + N(B.labDY), N(B.labWR)
        else lx, ly, lw = x - N(B.labDXB), y + N(B.labDYB), N(B.labWB) end
        s.word:ClearAllPoints()
        s.word:SetPoint("TOPLEFT", area, "TOPLEFT", lx * px, -ly * px)
        s.word:SetWidth(lw * px)
        s.name:ClearAllPoints()
        s.name:SetPoint("TOPLEFT", s.word, "BOTTOMLEFT", 0, 0)
        s.name:SetWidth(lw * px)
    end
    if self.settingsPage and self.settingsPage:IsShown() then AT.LayoutPage(self.settingsPage) end
    self:Refresh()
end

-- Content: what each socket wears.
function Win:Refresh()
    local w = self.frame
    if not (w and w:IsVisible()) then return end
    Use(self)
    local places = self:Places()
    local place
    for i, p in ipairs(places) do
        if p.key == self.placeKey then place = p end
        self.chips[i].key, self.chips[i].data = p.key, p
    end
    place = place or places[1]
    self.place = place.place
    self:DrawChips(places)
    if self.preview.sheet then self.preview.sheet:SetOn(SG.Settings.SheetIcons()) end
    local name = UnitName("player") or ""
    local cls = select(1, UnitClass("player")) or ""
    self.who:SetText(("%s, level %s %s"):format(name, tostring(UnitLevel("player") or ""), cls))

    local nRules, nSwap = 0, 0
    for _, s in ipairs(self.sockets) do
        local key = s.key
        local id = self:Wears(key)
        local sw = self:Swaps(key)
        local n = s.off and 0 or #Seq(key)
        if n > 0 then nRules = nRules + 1 end
        if sw then nSwap = nSwap + 1 end
        local sel = self.sel == key
        s.swaps, s.lit, s.itemID = sw, n > 0 and not s.off, id
        s.word:SetText(sw and (Word(key):upper() .. "  SWAPS") or Word(key):upper())
        local wc = sw and COL.arc or COL.faint
        s.word:SetTextColor(wc[1], wc[2], wc[3])
        if s.off then
            s.name:SetText("not swapped")
            s.name:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        elseif id then
            local it = Item(id)
            s.name:SetText(it.name)
            s.name:SetTextColor(QualityRGB(it.quality))
        else
            s.name:SetText("empty")
            s.name:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        end
        if id then
            s.icon:SetTexture(Item(id).icon)
            -- crop the icon's square bevel and put the round mask on again after the new picture
            s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            s.icon:RemoveMaskTexture(s.icon._mask)
            s.icon:AddMaskTexture(s.icon._mask)
            s.icon:SetVertexColor(1, 1, 1, 1)
            s.icon:Show()
        else
            s.icon:Hide()
        end
        -- no rules: thin dark ring, grey icon, faded words; rules: brass; swaps here or picked: the accent and a glow
        local dim = n == 0 and not s.off
        Paint(s.ring, (sel or sw) and COL.arc or dim and PIPE.dimRing or PIPE.ring)
        s.thin:SetShown(dim and not sel)
        s.icon:SetDesaturated(dim)
        s.icon:SetAlpha(dim and PIPE.dimIcon or 1)
        if not s.off then
            s.word:SetAlpha(dim and PIPE.dimText or 1)
            s.name:SetAlpha(dim and PIPE.dimText or 1)
        end
        Paint(s.glow, COL.arc, sel and PIPE.selGlow or PIPE.swapGlow)
        s.glow:SetShown(sel or sw)
        s.badge:SetShown(n > 0)
        s.badge.n:SetText(tostring(n))
        Paint(s.badge.bg, sw and COL.arc or PIPE.good)
    end
    local pv = self.preview
    if self.placeKey == "here" then
        pv.summary:SetText(("%d slots have a sequence. Swaps wait for the end of combat."):format(nRules))
    else
        pv.summary:SetText(("In %s: %d %s when you get there."):format(place.label, nSwap,
            nSwap == 1 and "slot swaps" or "slots swap"))
    end
    self.nRules, self.nSwap = nRules, nSwap
end

function Win:DrawChips(places)
    Use(self)
    local pv = self.preview
    local x = N(B.barPad) + math.ceil((pv.word:GetStringWidth() or 0) / px) + N(4) + N(B.chipGap)
    local H = N(B.chipH)
    local guessed = false
    for i, c in ipairs(self.chips) do
        local p = places[i]
        local on = p.key == self.placeKey
        c.label:SetText(p.label)
        c.kind:SetText(p.kindWord or "")
        c.kind:SetShown(p.kindWord ~= nil)
        local ink = on and COL.bg or COL.ink
        c.label:SetTextColor(ink[1], ink[2], ink[3])
        c.kind:SetTextColor(ink[1], ink[2], ink[3])
        c:SetBackdropColor((on and COL.arc or COL.btn)[1], (on and COL.arc or COL.btn)[2], (on and COL.arc or COL.btn)[3], 1)
        local edge = on and COL.arc or COL.line
        c:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        local lw = math.ceil((c.label:GetStringWidth() or 0) / px)
        local kw = p.kindWord and math.ceil((c.kind:GetStringWidth() or 0) / px) or 0
        local width = N(B.chipPad) * 2 + lw + (kw > 0 and (N(6) + kw) or 0)
        c:ClearAllPoints()
        c:SetPoint("LEFT", pv, "LEFT", x * px, 0)
        c:SetSize(width * px, H * px)
        c.label:ClearAllPoints()
        c.label:SetPoint("LEFT", c, "LEFT", N(B.chipPad) * px, 0)
        c.kind:ClearAllPoints()
        c.kind:SetPoint("LEFT", c.label, "RIGHT", N(6) * px, 0)
        x = x + width + N(B.chipGap)
        if lw == 0 and p.label ~= "" then guessed = true end
    end
    -- words can measure 0 right after their font is set: measure once more on the next frame
    if guessed and not self.chipRetry then
        self.chipRetry = true
        C_Timer.After(0, function()
            self.chipRetry = nil
            if self.frame and self.frame:IsShown() then self:DrawChips(self:Places()) end
        end)
    end
end

-- The silhouette.
function Win:DressModel()
    local m = self.model
    if not (m and m.SetUnit) then return end
    m:SetUnit("player")
    self.dressed = true
    if m.SetCamDistanceScale then m:SetCamDistanceScale(Win.CAM) end
    local fog = Win.FOG
    if m.SetFogColor and m.SetFogNear and m.SetFogFar then
        m:SetFogColor(fog.color[1], fog.color[2], fog.color[3], 1)
        m:SetFogNear(fog.near)
        m:SetFogFar(fog.far)
    end
end

-- Actions.
function Win:Pick(placeKey)
    self.placeKey = placeKey
    self:Refresh()
end

function Win:Select(key)
    if Win.NOSWAP[key] then return end
    self.sel = key
    if self.settingsOn then self:ShowSettings(false) end
    self:Refresh()
    if self.seq then self.seq:Show(key) end
end

-- The rules panel is the sheet worker's sequencer, mounted once it is loaded; until then the panel stays empty.
-- The rules panel inside the window's one frame (board C): no box of its own, under the full-width header row, its
-- header flush with one line under it, its words a step larger. The sequencer draws its panel; the window lays it into
-- its own grid here, on every layout.
Win.SEQ_K = 15 / 13
function Win:DressSequencer(hair)
    local q = self.seq
    if not (q and q.frame and q.title) then return end
    local f, head = q.frame, q.title:GetParent()
    local k = Win.SEQ_K
    f:SetScale(k)
    if f._atEdges then for _, e in pairs(f._atEdges) do e:Hide() end end
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    -- the slot's name as large as the board's (23 board px)
    q.title:SetFont(AT.FONT, math.floor(23 / Win.K / k + 0.5), "")
    local e = head._atEdges
    if e then
        e.top:Hide(); e.left:Hide(); e.right:Hide()
        e.bottom:Show()
        e.bottom:SetHeight(hair / k)
        e.bottom:SetVertexColor(COL.line[1], COL.line[2], COL.line[3], 1)
    end
    if head.SetBackdropColor then head:SetBackdropColor(COL.head[1], COL.head[2], COL.head[3], 1) end
end

function Win:MountSequencer()
    if self.seq or not self.panel then return self.seq end
    local Q = SG.Sequencer
    if not (Q and Q.Create) then return nil end
    self.seq = Q:Create(self.panel)
    -- a row of the Tracker tab's list picks its slot here, so its socket lights too
    if self.seq and self.seq.SetPicker then self.seq:SetPicker(function(key) self:Select(key) end) end
    if self.seq and not self.settingsOn then self.seq:Show(self.sel) end
    if self.px and self.seq then
        self:DressSequencer(AT.Hairline(self.frame))
    end
    return self.seq
end

function Win:ShowSettings(on)
    self.settingsOn = on and true or false
    if on and not self.settingsPage then
        local St = SG.Settings
        if St and St.Build then self.settingsPage = St.Build(self.panel, self.embedded) end
    end
    if self.settingsPage then
        self.settingsPage:SetShown(self.settingsOn)
        if self.settingsOn then AT.LayoutPage(self.settingsPage) end
    end
    if self.seq then
        if self.settingsOn then self.seq:Hide() else self.seq:Show(self.sel) end
    end
    self.foot.settings:SetLabel(self.settingsOn and "Rules" or "Settings")
end

-- embedded in a host's page (the Arc Auras module page)
-- A second body of the window, built inside the host from the start: no title bar, drag or Discord line, scaled to fit
-- maxW x maxH of the host, its corner on the screen's pixel grid. The window itself never
-- moves into the page: a frame moved from the screen into a page did not follow the page's scale in game (sockets,
-- pipes and the rules header drew outside it). Returns the height it takes, in the host's units.
local function Natural()
    return (B.left + B.right) / Win.K, (B.bar + B.area) / Win.K
end

-- The page body shares the window's methods and the board's numbers, never its frames or state.
local SHARED = { K = true, PIPE = true, NOSWAP = true, BOARD = true, FOG = true, CAM = true }
local Body = { __index = function(_, k)
    local v = rawget(Win, k)
    if type(v) == "function" or SHARED[k] then return v end
end }

function Win:Embed(host, maxW, maxH)
    local p = Win.page
    if not p then
        p = setmetatable({ embedded = true }, Body)
        Win.page = p
    end
    local nw, nh = Natural()
    -- two of the host's pixels spare: whole pixels and the corner's snap to the grid each round by under one
    local hp = 2 * AT.Px(host)
    -- with the page's room known it fills it; a side not known yet counts as its own size, so a width alone never
    -- grows it past that
    local s = math.min((maxW and maxW - hp or nw) / nw, (maxH and maxH - hp or nh) / nh)
    if s <= 0 then s = 1 end
    p.embedScale = s
    p.roomW, p.roomH = maxW, maxH
    if p.host ~= host then
        p.host = host
        -- a page built again hands a new host: the body follows it once
        if p.frame then p.frame:SetParent(host) end
    end
    local w = p:Build()
    p:MountSequencer()
    if w:IsShown() then p:Layout() else w:Show() end
    -- a body made inside a page already in sight never gets an OnShow: its model is dressed here
    if not p.dressed and w:IsVisible() then p:DressModel() end
    if p.seq and not p.settingsOn then p.seq:Show(p.sel) end
    return w:GetHeight() * s
end

function Win:PlaceInHost()
    Use(self)
    local w, host = self.frame, self.host
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    local l, t = w:GetLeft(), w:GetTop()
    if not (l and t) or px <= 0 then return end
    w:ClearAllPoints()
    -- the next grid line inward, so the corner never leaves the host
    w:SetPoint("TOPLEFT", host, "TOPLEFT", math.ceil(l / px - 1e-6) * px - l, math.floor(t / px + 1e-6) * px - t)
end

-- its own window: the slash command, the sheet's Open Smart Gear
function Win:Open(key)
    local w = self:Build()
    if key and not Win.NOSWAP[key] then self.sel = key end
    self:MountSequencer()
    if not w:IsShown() then w:Show() else w:Raise() end
    if self.seq and not self.settingsOn then self.seq:Show(self.sel) end
end

function Win:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

-- a host's page reaches the embed through a global named after this folder (ADDON .. "_Embed")
_G[ADDON .. "_Embed"] = function(host, maxW, maxH) return Win:Embed(host, maxW, maxH) end

SLASH_SMARTGEAR1 = "/smartgear"
SlashCmdList.SMARTGEAR = function() Win:Toggle() end
