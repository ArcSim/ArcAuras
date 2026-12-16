-- The character sheet: a brass swap icon on every gear slot that can swap and on every Equipment Manager set row, and
-- a Smart Gear tab beside the sheet's own side tabs. A swap icon (or the tab) opens that slot's sequence in the sheet's
-- right pane, where Stats, Titles and the Equipment Manager live.
-- Nothing of Blizzard's is rewired: our icons, tab and pane are frames we create (an icon is a child of its slot, so a
-- skin that moves a slot carries it along); their panes are never hidden, ours covers them; the set rows and the side
-- tabs are reached through hooksecurefunc; a missing or hidden slot is skipped.
local ADDON, ns = ...
local Sheet = {}
ns.Sheet = Sheet

local SLOTS = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterBackSlot",
    "CharacterChestSlot", "CharacterWristSlot", "CharacterHandsSlot", "CharacterWaistSlot", "CharacterLegsSlot",
    "CharacterFeetSlot", "CharacterFinger0Slot", "CharacterFinger1Slot", "CharacterTrinket0Slot",
    "CharacterTrinket1Slot", "CharacterMainHandSlot", "CharacterSecondaryHandSlot", "CharacterRangedSlot" }
local ICON = 18
-- a slot with a sequence is strong yellow, one with nothing is grey and desaturated; the one being edited glows
local RING_ON, RING_OFF, RING_OPEN = { 1.0, 0.80, 0.0 }, { 0.32, 0.32, 0.32 }, { 1.0, 0.90, 0.45 }
local INK_ON, INK_OFF = { 1.0, 0.86, 0.25 }, { 0.55, 0.55, 0.55 }
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ARROWS = "Interface\\Buttons\\UI-RefreshButton"
local TAB_ICON = "Interface\\Icons\\Trade_Engineering"
local TABS_FILE = "Interface\\PaperDollInfoFrame\\PaperDollSidebarTabs"
-- the board's colours for the pane (board Page, variant tab)
local BRASS_BG, BRASS_EDGE, BRASS_INK = { 0.200, 0.145, 0.102 }, { 0.722, 0.525, 0.169 }, { 0.941, 0.663, 0.227 }
local WORN = { 0.659, 0.824, 0.416 }
local PAD, CPAD, CIC, GAP = 10, 8, 28, 6

local icons = {}    -- key -> our swap button on that slot
local setIcons = {} -- a set row (theirs) -> our swap button on it
Sheet.icons, Sheet.setIcons = icons, setIcons

local function On() return not ns.db or ns.db.sheetIcons ~= false end
local function AT() return ns.AT end
local function R() return ns.Rules end
local function C(k) return AT().COL[k] end

local function Text(parent, size, rgb, wrap)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT().FONT, size, "")
    fs:SetTextColor(rgb[1], rgb[2], rgb[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(wrap and true or false)
    return fs
end

-- A texture cut to a circle. The mask goes on again after every new picture, and the icon's own square bevel is
-- cropped off so the circle cuts inside the art.
local function RoundIcon(parent, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    local m = parent:CreateMaskTexture()
    m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(t)
    t:AddMaskTexture(m)
    t._mask = m
    function t:SetIcon(file)
        self:SetTexture(file)
        self:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        self:RemoveMaskTexture(self._mask)
        self:AddMaskTexture(self._mask)
    end
    return t
end
Sheet.RoundIcon = RoundIcon

local function QualityRGB(q)
    local t = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if t then return { t.r, t.g, t.b } end
    return { 1, 1, 1 }
end

-- a round brass button: ring, dark face, the circular arrows
local function MakeIcon(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:SetFrameLevel(parent:GetFrameLevel() + 5)
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetTexture(CIRCLE); b.ring:SetAllPoints()
    b.face = b:CreateTexture(nil, "BORDER")
    b.face:SetTexture(CIRCLE)
    b.face:SetPoint("TOPLEFT", 2, -2); b.face:SetPoint("BOTTOMRIGHT", -2, 2)
    b.face:SetVertexColor(0.114, 0.086, 0.063, 1)
    b.arrows = b:CreateTexture(nil, "ARTWORK")
    b.arrows:SetTexture(ARROWS)
    b.arrows:SetPoint("TOPLEFT", 3, -3); b.arrows:SetPoint("BOTTOMRIGHT", -3, 3)
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture(CIRCLE); b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("TOPLEFT", -3, 3); b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    b.glow:SetVertexColor(RING_OPEN[1], RING_OPEN[2], RING_OPEN[3], 0.45)
    b.glow:Hide()
    function b:Paint(lit, open)
        local r = open and RING_OPEN or lit and RING_ON or RING_OFF
        local k = (lit or open) and INK_ON or INK_OFF
        self.ring:SetVertexColor(r[1], r[2], r[3], 1)
        self.arrows:SetVertexColor(k[1], k[2], k[3], 1)
        self.arrows:SetDesaturated(not (lit or open))
        self.glow:SetShown(open and true or false)
    end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Swap rules: " .. (self.set or R().WORD[self.key] or ""), 1, 1, 1)
        GameTooltip:AddLine(self.key == "sets" and "Click to give this set rules." or "Click to set when this slot swaps.", 0.82, 0.74, 0.58)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self) Sheet:Toggle(self.key, self.set) end)
    return b
end

-- the side tab
-- Forever's side tabs are 42 px check buttons centred over the pane; retail's are 33 x 35 buttons at the right edge.
local function Forever() local t = _G.PaperDollSidebarTab1 return t and t.GetObjectType and t:GetObjectType() == "CheckButton" end

local function TheirTabs()
    local out = {}
    for i = 1, 6 do
        local t = _G["PaperDollSidebarTab" .. i]
        if t and t:IsShown() then out[#out + 1] = t end
    end
    return out
end

function Sheet:MakeTab()
    local host = _G.PaperDollSidebarTabs
    if self.tab or not host then return self.tab end
    local t = CreateFrame("Button", nil, host)
    if Forever() then
        t:SetSize(42, 42)
        t.icon = RoundIcon(t, "BACKGROUND")
        t.icon:SetSize(30, 30); t.icon:SetPoint("CENTER")
        t.frame = t:CreateTexture(nil, "BORDER")
        t.frame:SetAtlas("UI-Character-Info-StatTab", true); t.frame:SetPoint("CENTER")
        t.sel = t:CreateTexture(nil, "OVERLAY")
        t.sel:SetAtlas("UI-Character-Info-StatTab-Selected", true); t.sel:SetPoint("CENTER")
    else
        t:SetSize(33, 35)
        t.bg = t:CreateTexture(nil, "BACKGROUND")
        t.bg:SetTexture(TABS_FILE); t.bg:SetSize(50, 43); t.bg:SetPoint("BOTTOMLEFT", -9, -2)
        t.icon = RoundIcon(t, "ARTWORK")
        t.icon:SetSize(24, 24); t.icon:SetPoint("BOTTOM", 1, 4)
        t.hider = t:CreateTexture(nil, "OVERLAY")
        t.hider:SetTexture(TABS_FILE); t.hider:SetSize(34, 19); t.hider:SetPoint("BOTTOM")
        t.hider:SetTexCoord(0.015625, 0.546875, 0.11328125, 0.1875)
        local hl = t:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture(TABS_FILE); hl:SetSize(31, 31); hl:SetPoint("TOPLEFT", 2, -3)
        hl:SetTexCoord(0.015625, 0.5, 0.1953125, 0.31640625)
    end
    t.icon:SetIcon(TAB_ICON)
    function t:SetOn(on)
        if self.sel then self.sel:SetShown(on) end
        if self.bg then
            if on then self.bg:SetTexCoord(0.015625, 0.796875, 0.7890625, 0.95703125)
            else self.bg:SetTexCoord(0.015625, 0.796875, 0.61328125, 0.78125) end
            self.hider:SetShown(not on)
        end
    end
    t:SetOn(false)
    t:SetScript("OnClick", function() if not Sheet.open then Sheet:Open(Sheet.last or "slot13") end end)
    t:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Smart Gear", 1, 1, 1)
        GameTooltip:AddLine("When each slot swaps, and to what.", 0.82, 0.74, 0.58)
        GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.tab = t
    self:PlaceTab()
    return t
end

-- after their last tab on Forever (they stand centred), before their first on retail (they stand at the right edge)
function Sheet:PlaceTab()
    local t = self.tab
    if not t then return end
    local theirs = TheirTabs()
    if #theirs == 0 then return end
    local big = Forever()
    local pick = theirs[1]
    for _, x in ipairs(theirs) do
        local a, b = x:GetLeft(), pick:GetLeft()
        if a and b and ((big and a > b) or (not big and a < b)) then pick = x end
    end
    t:ClearAllPoints()
    if big then t:SetPoint("LEFT", pick, "RIGHT", 0, 0)
    else t:SetPoint("RIGHT", pick, "LEFT", -4, 0) end
end

-- Their tabs read "not picked" while our pane covers theirs, and go back to the game's own state after. Only the
-- tabs' looks change (checked state, their textures' shown state and coordinates); no field, script or anchor.
function Sheet:PaintTheirTabs()
    local ours = self.open ~= nil
    for i = 1, 6 do
        local t = _G["PaperDollSidebarTab" .. i]
        if t and t:IsShown() then
            local pane = _G.GetPaperDollSideBarFrame and GetPaperDollSideBarFrame(i)
            local picked = (not ours) and pane ~= nil and pane:IsShown() and true or false
            if t:GetObjectType() == "CheckButton" then t:SetChecked(picked)
            elseif t.Hider and t.TabBg then
                t.Hider:SetShown(not picked)
                if t.Highlight then t.Highlight:SetShown(not picked) end
                if picked then t.TabBg:SetTexCoord(0.015625, 0.796875, 0.7890625, 0.95703125)
                else t.TabBg:SetTexCoord(0.015625, 0.796875, 0.61328125, 0.78125) end
            end
        end
    end
    if self.tab then self.tab:SetOn(ours) end
end

-- the pane (board Page, variant tab)
local function NewCard(p)
    local c = CreateFrame("Frame", nil, p.content, "BackdropTemplate")
    AT().Skin(c, C("box"), C("line"))
    c.edge = c:CreateTexture(nil, "ARTWORK")
    c.edge:SetTexture(AT().WHITE)
    c.edge:SetPoint("TOPLEFT", 1, -1); c.edge:SetPoint("BOTTOMLEFT", 1, 1); c.edge:SetWidth(3)
    c.icon = RoundIcon(c)
    c.icon:SetSize(CIC, CIC)
    c.icon:SetPoint("TOPLEFT", CPAD, -6)
    c.x = AT().MakeQuietButton(c, "x", 20)
    c.x:SetSize(20, 20)
    c.x:SetPoint("TOPRIGHT", -6, -6)
    c.x:SetScript("OnClick", function() R().Remove(p.key, c.i) end)
    c.name = Text(c, 13, C("ink"), true)
    if c.name.SetMaxLines then c.name:SetMaxLines(2) end
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 0)
    c.name:SetPoint("RIGHT", c.x, "LEFT", -6, 0)
    c.goLabel = Text(c, 12, C("dim"))
    c.goLabel:SetText("Goes on")
    c.go = AT().MakeDropdown(p.frame, c, 100, function()
        return R().GoChoices(p:Entry(c.i), p.key == "sets")
    end, function() return R().GoOf(p:Entry(c.i)) end,
    function(v) R().SetGo(p.key, c.i, v) end)
    -- a place in Goes on keeps its picks under it (which dungeons / raids)
    c.goWhich = AT().MakeDropdown(p.frame, c, 100, function() return p:WhichItems(c.i, 1) end,
        function() local l = R().GoLine(p:Entry(c.i)); return l and Sheet.WhichWord(l) end,
        function(v) p:PickWhich(c.i, 1, v) end)
    c.rows = {}
    c.addAnd = AT().MakeQuietButton(c, "+ And", 56)
    c.addAnd:SetScript("OnClick", function() R().AddAnd(p.key, c.i, "dungeon") end)
    return c
end

-- one And line of a card, as the window's: And [kind] [x], its picks under it
local function NewAndRow(p, c)
    local a = CreateFrame("Frame", nil, c)
    a.label = Text(a, 12, C("dim"))
    a.label:SetText("And")
    a.kind = AT().MakeDropdown(p.frame, a, 100, function()
        local out = {}
        for _, k in ipairs(R().Kinds()) do out[#out + 1] = { value = k, text = R().KIND_WORD[k] or k } end
        return out
    end, function() local l = p:And(c.i, a.j); return l and l.k end,
    function(v) R().SetAnd(p.key, c.i, a.j, v) end)
    a.which = AT().MakeDropdown(p.frame, a, 100, function() return p:WhichItems(c.i, a.j) end,
        function() local l = p:And(c.i, a.j); return l and Sheet.WhichWord(l) end,
        function(v) p:PickWhich(c.i, a.j, v) end)
    a.x = AT().MakeQuietButton(a, "x", 20)
    a.x:SetSize(20, 20)
    a.x:SetScript("OnClick", function() R().RemoveAnd(p.key, c.i, a.j) end)
    return a
end

-- what an And line's picker reads: its picks, or Any (nil for a line with nothing to pick)
local ANY = { dungeon = "Any dungeon", raidInstance = "Any raid", class = "Any class", spec = "Any spec",
    biome = "Any biome" }
function Sheet.WhichWord(l)
    if not ANY[l.k] then return nil end
    local picks = R().LinePicks(l)
    if #picks == 0 then return ANY[l.k] end
    return #picks > 1 and (picks[1].name .. " +" .. (#picks - 1)) or picks[1].name
end

function Sheet:Pane()
    if self.pane then return self.pane end
    local spot = PaperDollFrame and PaperDollFrame.EquipmentManagerPane
    if not spot then return nil end
    local p = { cards = {} }
    local f = CreateFrame("Frame", nil, PaperDollFrame, "BackdropTemplate")
    f:SetAllPoints(spot)
    f:SetFrameLevel(PaperDollFrame:GetFrameLevel() + 60)
    f:EnableMouse(true)
    AT().Skin(f, C("panel"), C("line2"))
    p.frame = f
    p.title = Text(f, 16, C("ink"))
    p.title:SetPoint("TOPLEFT", PAD, -PAD)
    -- Swaps on its own, at the header's right as in the window
    p.autoLabel = Text(f, 12, C("ink"))
    p.autoLabel:SetText("Swaps on its own")
    p.autoLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -(PAD + 3))
    p.auto = AT().MakeCheckbox(f)
    p.auto:SetPoint("RIGHT", p.autoLabel, "LEFT", -6, 0)
    p.auto:SetScript("OnClick", function() R().SetAuto(p.key, not R().Get(p.key).auto) end)
    p.title:SetPoint("RIGHT", p.auto, "LEFT", -8, 0)
    p.count = Text(f, 11, C("faint"))
    p.count:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -3)

    p.open = CreateFrame("Button", nil, f, "BackdropTemplate")
    AT().Skin(p.open, BRASS_BG, BRASS_EDGE)
    p.open:SetHeight(28)
    p.open:SetPoint("BOTTOMLEFT", PAD, PAD); p.open:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    p.open.fs = Text(p.open, 13, BRASS_INK)
    p.open.fs:SetJustifyH("CENTER")
    p.open.fs:SetPoint("CENTER")
    p.open.fs:SetText("Open Smart Gear")
    p.open:SetScript("OnClick", function()
        if ns.Window and ns.Window.Open then ns.Window:Open(p.key) end
    end)

    -- the slot's on-screen icon, the same pair as the rules panel's (ns.Sequencer.PaintIcon)
    p.iconMake = AT().MakeGoButton(f, "+ Show on screen", 112)
    p.iconMake:SetScript("OnClick", function() R().MakeIcon(p.key) end)
    p.iconEdit = AT().MakeSmallButton(f, "Icon settings", 112)
    p.iconEdit:SetScript("OnClick", function() if not R().EditIcon(p.key) then Sheet:DrawPane() end end)
    for _, b in ipairs({ p.iconMake, p.iconEdit }) do
        b:SetPoint("BOTTOMLEFT", p.open, "TOPLEFT", 0, 6); b:SetPoint("BOTTOMRIGHT", p.open, "TOPRIGHT", 0, 6)
    end

    local host, content = AT().MakeScroll(f)
    host:SetPoint("TOPLEFT", p.count, "BOTTOMLEFT", 0, -8)
    host:SetPoint("BOTTOMRIGHT", p.open, "TOPRIGHT", 0, 8)
    p.host, p.content = host, content
    p.empty = CreateFrame("Frame", nil, content, "BackdropTemplate")
    AT().Skin(p.empty, C("panel"), C("line"))
    p.empty.fs = Text(p.empty, 12, C("dim"), true)
    p.empty.fs:SetPoint("TOPLEFT", 8, -8)
    p.add = AT().MakeDropdown(f, content, 100, function()
        local out = {}
        for _, it in ipairs(R().Fits(p.key)) do
            local name = p.key == "sets" and it.id or R().Item(it.id).name
            out[#out + 1] = { value = it.id, text = name, raw = true }
        end
        return out
    end, function() return p.key == "sets" and "+ Add a set" or "+ Add an item" end,
    function(v) R().Add(p.key, v) end)

    function p:Entry(i) return R().Get(self.key).seq[i] end
    function p:And(i, j) local x = self:Entry(i); return x and x.ands and x.ands[j] end
    -- a line's picks, several at once: Any, what it holds, the instance you stand in; Class every class; Spec yours
    function p:WhichItems(i, j)
        local l = self:And(i, j)
        if not (l and ANY[l.k]) then return {} end
        local out, have = {}, {}
        self._whichText = {}
        local function add(v, text)
            self._whichText[v] = text
            out[#out + 1] = { value = v, text = text, raw = true, check = have[v] == true }
        end
        local picks = R().LinePicks(l)
        for _, pk in ipairs(picks) do have[pk.value] = true end
        out[#out + 1] = { value = "any", text = ANY[l.k], raw = true, check = #picks == 0 }
        if l.k == "dungeon" or l.k == "raidInstance" then
            for _, pk in ipairs(picks) do add(pk.value, pk.name) end
            local name, itype, _, _, _, _, _, iid = GetInstanceInfo()
            local want = l.k == "dungeon" and "party" or "raid"
            if itype == want and iid and not have[iid] then add(iid, name .. " (here)") end
        elseif l.k == "class" then
            for _, token in ipairs(CLASS_SORT_ORDER or {}) do
                add(token, (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]) or token)
            end
        elseif l.k == "spec" and GetNumSpecializations then
            for n = 1, GetNumSpecializations() do
                local id, name = GetSpecializationInfo(n)
                if id then add(id, name) end
            end
        elseif l.k == "biome" then
            for _, b in ipairs(R().Biomes()) do add(b.key, b.word) end
        end
        return out
    end
    function p:PickWhich(i, j, v)
        local l = self:And(i, j)
        if not l then return end
        if v == "any" then R().SetAnd(self.key, i, j, nil, {}) return end
        local picks, found = {}, false
        for _, pk in ipairs(R().LinePicks(l)) do
            if pk.value == v then found = true else picks[#picks + 1] = pk end
        end
        if not found then
            local name = ((self._whichText or {})[v] or tostring(v)):gsub(" %(here%)$", "")
            picks[#picks + 1] = { value = v, name = name }
        end
        R().SetAnd(self.key, i, j, nil, picks)
    end
    R().OnChange(function() if f:IsShown() and p.key then Sheet:DrawPane() end end)
    f:Hide()
    self.pane = p
    return p
end

function Sheet:DrawPane()
    local p = self.pane
    local key = p.key
    local isSets = key == "sets"
    local seq = R().Get(key).seq
    p.title:SetText(R().WORD[key] or key)
    p.auto:SetOn(R().Get(key).auto)
    ns.Sequencer.PaintIcon(p.iconMake, p.iconEdit, key)
    local btn = p.iconEdit:IsShown() and p.iconEdit or p.iconMake:IsShown() and p.iconMake or p.open
    p.host:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", 0, 8)
    local n = #seq
    p.count:SetText(isSets and (n .. (n == 1 and " set" or " sets") .. " in the sequence")
        or (n .. (n == 1 and " item" or " items") .. " in its sequence"))
    -- the pane's own width, from the game's pane it covers
    local width = math.floor(p.host:GetWidth() + 0.5)
    if width < 120 then width = 180 end
    local worn = not isSets and R().Wearing(key)
    local y = 0
    for i, x in ipairs(seq) do
        local c = p.cards[i] or NewCard(p)
        p.cards[i] = c
        c.i = i
        local name, icon, rgb
        if isSets then
            local s = R().SetInfo(x.set) or { name = tostring(x.set), icon = 134400 }
            name, icon, rgb = s.name, s.icon, C("title")
        else
            local info = R().Item(x.id)
            name, icon, rgb = info.name, info.icon, QualityRGB(info.quality)
        end
        c.icon:SetIcon(icon)
        c.name:SetText(name)
        c.name:SetTextColor(rgb[1], rgb[2], rgb[3])
        local focus = isSets and self.focus ~= nil and x.set == self.focus
        local e = (not isSets and x.id == worn) and WORN or C("line")
        c.edge:SetVertexColor(e[1], e[2], e[3], 1)
        local b = focus and BRASS_INK or C("line")
        c:SetBackdropBorderColor(b[1], b[2], b[3], 1)
        c.focus = focus
        c:SetWidth(width)
        local nameH = math.max(CIC, math.ceil(c.name:GetStringHeight() or 14))
        local gy = 6 + nameH + 6
        c.goLabel:ClearAllPoints()
        c.goLabel:SetPoint("TOPLEFT", c, "TOPLEFT", CPAD, -(gy + 4))
        local lw = math.ceil(c.goLabel:GetStringWidth() or 44)
        c.go:ClearAllPoints()
        c.go:SetPoint("TOPLEFT", c, "TOPLEFT", CPAD + lw + 6, -gy)
        c.go:SetWidth(width - CPAD * 2 - lw - 6)
        c.go.Refresh()
        local ddx, ddw = CPAD + lw + 6, width - CPAD * 2 - lw - 6
        local ly = gy + 20
        local gl = R().GoLine(x)
        local gw = gl and Sheet.WhichWord(gl)
        c.goWhich:SetShown(gw ~= nil)
        if gw then
            ly = ly + 4
            c.goWhich:ClearAllPoints(); c.goWhich:SetPoint("TOPLEFT", c, "TOPLEFT", ddx, -ly)
            c.goWhich:SetWidth(ddw); c.goWhich.Refresh()
            ly = ly + 20
        end
        -- the And lines, each editable (the first is Goes on's own when Goes on names a place)
        for _, a in pairs(c.rows) do a:Hide() end
        for j, l in ipairs(x.ands or {}) do
            if not (gl and j == 1) then
                local a = c.rows[j] or NewAndRow(p, c)
                c.rows[j] = a
                a.j = j
                ly = ly + 5
                local w = Sheet.WhichWord(l)
                a:ClearAllPoints()
                a:SetPoint("TOPLEFT", c, "TOPLEFT", CPAD, -ly)
                a:SetSize(width - CPAD * 2, w and 44 or 20)
                a.label:ClearAllPoints(); a.label:SetPoint("TOPLEFT", 0, -4)
                a.x:ClearAllPoints(); a.x:SetPoint("TOPRIGHT", 0, 0)
                a.kind:ClearAllPoints(); a.kind:SetPoint("TOPLEFT", a, "TOPLEFT", ddx - CPAD, 0)
                a.kind:SetWidth(ddw - 26); a.kind.Refresh()
                a.which:SetShown(w ~= nil)
                if w then
                    a.which:ClearAllPoints(); a.which:SetPoint("TOPLEFT", a, "TOPLEFT", ddx - CPAD, -24)
                    a.which:SetWidth(ddw - 26); a.which.Refresh()
                end
                a:Show()
                ly = ly + (w and 44 or 20)
            end
        end
        local roomForAnd = #(x.ands or {}) < 4
        c.addAnd:SetShown(roomForAnd)
        if roomForAnd then
            ly = ly + 5
            c.addAnd:ClearAllPoints(); c.addAnd:SetPoint("TOPLEFT", c, "TOPLEFT", CPAD, -ly)
            ly = ly + 20
        end
        local h = ly + 7
        c:SetHeight(h)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, -y)
        c:Show()
        y = y + h + GAP
    end
    for i = n + 1, #p.cards do p.cards[i]:Hide() end
    p.empty:SetShown(n == 0)
    if n == 0 then
        p.empty.fs:SetWidth(width - 16)
        p.empty.fs:SetText(isSets and "No set has a rule yet: sets go on only when you pick them."
            or "No sequence yet: this slot keeps what you wear.")
        local h = math.ceil(p.empty.fs:GetStringHeight() or 28) + 16
        p.empty:ClearAllPoints()
        p.empty:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, 0)
        p.empty:SetSize(width, h)
        y = h + GAP
    end
    p.add:ClearAllPoints()
    p.add:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, -y)
    p.add:SetWidth(width)
    p.add.Refresh()
    y = y + 20 + GAP
    p.content:SetSize(width, math.max(1, y))
    if p.host.UpdateScroll then p.host:UpdateScroll() end
end

-- open / close
-- The pane needs the sheet's right side; with it folded away (retail's collapsed sheet) the window opens instead.
local function RoomOnSheet()
    local tabs = _G.PaperDollSidebarTabs
    return tabs ~= nil and tabs:IsVisible() and PaperDollFrame ~= nil and PaperDollFrame.EquipmentManagerPane ~= nil
end

function Sheet:Open(key, set)
    if not On() then return end
    if not RoomOnSheet() then
        if ns.Window and ns.Window.Open then ns.Window:Open(key) end
        return
    end
    local p = self:Pane()
    if not p then return end
    self.open, self.focus, self.last = key, set, key
    p.key = key
    p.frame:Show()
    self:DrawPane()
    self:PaintTheirTabs()
    self:Paint()
end

function Sheet:Close()
    local was = self.open
    self.open, self.focus = nil, nil
    if self.pane then self.pane.frame:Hide() end
    AT().CloseDropdown()
    if was then self:PaintTheirTabs() end
    self:Paint()
end

-- the same icon again closes; another slot's (or another set's) icon switches
function Sheet:Toggle(key, set)
    if self.open == key and self.focus == set then self:Close() else self:Open(key, set) end
end

-- icons
local function SetName(setID)
    if not (C_EquipmentSet and setID ~= nil) then return nil end
    return (C_EquipmentSet.GetEquipmentSetInfo(setID))
end

-- a set row lights when its set (kept by name) is in the sets' sequence
local function SetLit(name)
    for _, x in ipairs(R().Get("sets").seq) do
        if x.set == name then return true end
    end
    return false
end

-- lit = has rules; open = the one being edited (only the set row clicked, never all of them)
function Sheet:Paint()
    for key, b in pairs(icons) do b:Paint(R().Has(key), self.open == key) end
    for _, b in pairs(setIcons) do
        if b.set then b:Paint(SetLit(b.set), self.open == "sets" and self.focus == b.set) end
    end
end

function Sheet:Build()
    if self.built or not CharacterFrame then return end
    self.built = true
    for _, name in ipairs(SLOTS) do
        local slot = _G[name]
        local id = slot and slot.GetID and slot:GetID()
        if id and id > 0 then
            local key = "slot" .. id
            local b = MakeIcon(slot, ICON)
            b.key = key
            b:SetPoint("TOPRIGHT", slot, "TOPRIGHT", 5, 5)
            icons[key] = b
        end
    end
    if _G.PaperDollEquipmentManagerPane_InitButton then
        hooksecurefunc("PaperDollEquipmentManagerPane_InitButton", function(button)
            local b = setIcons[button]
            if not b then
                b = MakeIcon(button, ICON + 2)
                b.key = "sets"
                b:SetPoint("RIGHT", button, "RIGHT", -30, 0)
                setIcons[button] = b
            end
            b.set = SetName(button.setID)
            b:SetShown(On() and b.set ~= nil)
            if b.set then b:Paint(SetLit(b.set), Sheet.open == "sets" and Sheet.focus == b.set) end
        end)
    end
    self:MakeTab()
    if _G.PaperDollFrame_SetSidebar then
        -- one of their tabs was picked: ours steps back
        hooksecurefunc("PaperDollFrame_SetSidebar", function() if Sheet.open then Sheet:Close() end end)
    end
    if _G.PaperDollFrame_UpdateSidebarTabs then
        hooksecurefunc("PaperDollFrame_UpdateSidebarTabs", function()
            Sheet:PlaceTab()
            if Sheet.open then Sheet:PaintTheirTabs() end
        end)
    end
    if PaperDollFrame then PaperDollFrame:HookScript("OnHide", function() Sheet:Close() end) end
    R().OnChange(function() Sheet:Paint() end)
    self:Refresh()
end

-- the setting "Icons on the character sheet", live: the icons and the tab
function Sheet:Refresh()
    if not self.built then return end
    local on = On()
    for _, b in pairs(icons) do b:SetShown(on) end
    for _, b in pairs(setIcons) do b:SetShown(on and b.set ~= nil) end
    if self.tab then self.tab:SetShown(on) end
    if not on then self:Close() end
    self:Paint()
end

ns.Ready(function() Sheet:Build() end)
