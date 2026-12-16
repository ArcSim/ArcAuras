-- The sequencer: one slot's rules (or the sets' sequence) as cards, top to bottom, the first that can go on is worn.
-- One panel object per host (the docked one beside the character sheet, the one inside the Smart Gear window):
--   local s = ns.Sequencer:Create(parent)   -- fills parent
--   s:Show("slot13") / s:Show("sets") / s:Hide() / s:SetCloser(fn)
local ADDON, ns = ...
local S = {}
ns.Sequencer = S
local Panel = {}
Panel.__index = Panel

local PAD, HEAD_H, SCOPE_H, CAP_H = 10, 50, 30, 18
-- the Rules / Tracker tabs (board SeqC) and the tracker box: its head strip, the made icon's size choices
local TAB_H, BOX_H, MAKE_W = 30, 24, 130
local SIZES = { 28, 32, 36, 40, 44, 48, 52, 56, 64 }
local CARD_PAD, ROW_H, GAP, TOP_H = 8, 20, 5, 28
local STAYS = { 0, 10, 15, 20, 30 }
local SECS = { 10, 20, 30, 45, 60 }

local function AT() return ns.AT end
local function R() return ns.Rules end
local function C(k) return AT().COL[k] end

local function Text(parent, size, colKey, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT().FONT, size, flags or "")
    local c = C(colKey)
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function QualityRGB(q)
    local t = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if t then return t.r, t.g, t.b end
    return 1, 1, 1
end

-- a small bordered tag (USE, PASSIVE, Worn ...)
local function Pill(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetHeight(14)
    AT().Skin(f, C("panel"), C("line"))
    f.fs = Text(f, 9, "dim")
    f.fs:SetPoint("CENTER", 0, 0)
    function f:Set(text, col)
        self.fs:SetText(text)
        local c = type(col) == "table" and col or C(col or "dim")
        self.fs:SetTextColor(c[1], c[2], c[3])
        self:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        self:SetWidth(math.floor((self.fs:GetStringWidth() or 20) + 10 + 0.5))
        self:Show()
    end
    return f
end

local WORN = { 0.659, 0.824, 0.416 }  -- the board's worn green (#A8D26A)

-- what an And line's second picker reads: its picks, or Any
local ANY = { dungeon = "Any dungeon", raidInstance = "Any raid", class = "Any class", spec = "Any spec",
    biome = "Any biome" }
local function WhichWord(l)
    if not ANY[l.k] then return nil end
    local picks = ns.Rules.LinePicks(l)
    if #picks == 0 then return ANY[l.k] end
    return #picks > 1 and (picks[1].name .. " +" .. (#picks - 1)) or picks[1].name
end

local function TinyButton(parent, label)
    local b = AT().MakeQuietButton(parent, label, 20)
    b:SetSize(20, 20)
    return b
end

-- one card
local function NewCard(panel)
    local content = panel.content
    local c = CreateFrame("Frame", nil, content, "BackdropTemplate")
    AT().Skin(c, C("box"), C("line"))
    c.edge = c:CreateTexture(nil, "ARTWORK")
    c.edge:SetTexture(AT().WHITE)
    c.edge:SetPoint("TOPLEFT", 1, -1); c.edge:SetPoint("BOTTOMLEFT", 1, 1); c.edge:SetWidth(3)

    c.num = Text(c, 11, "faint")
    c.num:SetPoint("TOPLEFT", CARD_PAD + 2, -(CARD_PAD + 8))
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(TOP_H, TOP_H)
    c.icon:SetPoint("TOPLEFT", CARD_PAD + 16, -CARD_PAD)
    c.name = Text(c, 12, "ink")
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 0)
    c.name:SetPoint("RIGHT", c, "RIGHT", -(CARD_PAD + 72), 0)
    c.tag = Pill(c)
    c.tag:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 8, 0)
    c.state = Pill(c)
    c.state:SetPoint("LEFT", c.tag, "RIGHT", 6, 0)

    c.x = TinyButton(c, "x")
    c.x:SetPoint("TOPRIGHT", -CARD_PAD, -(CARD_PAD + 4))
    c.down = TinyButton(c, "v")
    c.down:SetPoint("RIGHT", c.x, "LEFT", -4, 0)
    c.up = TinyButton(c, "^")
    c.up:SetPoint("RIGHT", c.down, "LEFT", -4, 0)
    c.x:SetScript("OnClick", function() R().Remove(panel.key, c.i) end)
    c.up:SetScript("OnClick", function() R().Move(panel.key, c.i, -1) end)
    c.down:SetScript("OnClick", function() R().Move(panel.key, c.i, 1) end)

    local indent = CARD_PAD + 16
    c.goLabel = Text(c, 11, "dim")
    c.goLabel:SetText("Goes on")
    c.go = AT().MakeDropdown(panel.frame, c, 150, function()
        return R().GoChoices(panel:Entry(c.i), panel.key == "sets")
    end, function() return R().GoOf(panel:Entry(c.i)) end,
    function(v) R().SetGo(panel.key, c.i, v) end)
    -- a place in Goes on keeps its picks beside it (which dungeons / raids)
    c.goWhich = AT().MakeDropdown(panel.frame, c, 140, function() return panel:WhichItems(c.i, 1) end,
        function() local l = R().GoLine(panel:Entry(c.i)); return l and WhichWord(l) end,
        function(v) panel:PickWhich(c.i, 1, v) end)
    c.secs = AT().MakeDropdown(panel.frame, c, 62, function()
        local out = {}
        for _, s in ipairs(SECS) do out[#out + 1] = { value = s, text = s .. " s", raw = true } end
        return out
    end, function() local x = panel:Entry(c.i); return x and x.n end,
    function(v) local x = panel:Entry(c.i); R().SetGo(panel.key, c.i, x and x.on or "early", v) end)

    c.ands = {}
    c.addAnd = AT().MakeQuietButton(c, "+ And", 56)
    c.addAnd:SetScript("OnClick", function() R().AddAnd(panel.key, c.i, "dungeon") end)
    c.stayLabel = Text(c, 11, "dim")
    c.stayLabel:SetText("Stays")
    c.stay = AT().MakeDropdown(panel.frame, c, 62, function()
        local out = {}
        for _, s in ipairs(STAYS) do out[#out + 1] = { value = s, text = s .. " s", raw = true } end
        return out
    end, function() local x = panel:Entry(c.i); return x and x.stay end,
    function(v) R().SetStay(panel.key, c.i, v) end)
    c.stayAfter = Text(c, 11, "dim")
    c.stayAfter:SetText("after use")
    c.indent = indent
    return c
end

-- one "And" line of a card
local function NewAnd(panel, c)
    local a = CreateFrame("Frame", nil, c)
    a:SetHeight(ROW_H)
    a.label = Text(a, 11, "dim")
    a.label:SetText("And")
    a.label:SetPoint("LEFT", 0, 0)
    a.kind = AT().MakeDropdown(panel.frame, a, 104, function()
        local out = {}
        for _, k in ipairs(R().Kinds()) do out[#out + 1] = { value = k, text = R().KIND_WORD[k] or k } end
        return out
    end, function() local l = panel:And(c.i, a.j); return l and l.k end,
    function(v) R().SetAnd(panel.key, c.i, a.j, v) end)
    a.kind:SetPoint("LEFT", 52, 0)
    a.which = AT().MakeDropdown(panel.frame, a, 140, function() return panel:WhichItems(c.i, a.j) end,
        function() local l = panel:And(c.i, a.j); return l and WhichWord(l) end,
        function(v) panel:PickWhich(c.i, a.j, v) end)
    a.which:SetPoint("LEFT", a.kind, "RIGHT", 6, 0)
    a.x = TinyButton(a, "x")
    a.x:SetPoint("LEFT", a.which, "RIGHT", 6, 0)
    a.x:SetScript("OnClick", function() R().RemoveAnd(panel.key, c.i, a.j) end)
    return a
end

-- The on-screen icon pair (the sheet tab uses it too): "+ Show on screen" while the slot has none, "Icon settings"
-- once it has one; neither for the sets or without Arc Auras' engine. A click in combat waits, painted quiet.
function S.PaintIcon(make, edit, key)
    local can = R().CanIcon(key)
    local has = can and R().IconOf(key) ~= nil
    edit:SetShown(has)
    make:SetShown(can and not has)
    if can and not has then
        local waits = R().IconWaits(key)
        make:SetLabel(waits and "Shows after combat" or "+ Show on screen", 112)
        AT().PaintGo(make, not waits)
    end
end

-- the panel
function S:Create(parent)
    local p = setmetatable({ cards = {}, addRows = {}, addOpen = false }, Panel)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetAllPoints(parent)
    AT().Skin(f, C("panel"), C("line2"))
    p.frame = f

    local head = CreateFrame("Frame", nil, f, "BackdropTemplate")
    head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(HEAD_H)
    AT().Skin(head, C("head"), C("line2"))
    p.title = Text(head, 15, "ink")
    p.title:SetPoint("TOPLEFT", PAD + 2, -9)
    p.sub = Text(head, 11, "dim")
    p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -4)
    p.sub:SetPoint("RIGHT", head, "RIGHT", -170, 0)
    p.close = TinyButton(head, "x")
    p.close:SetPoint("RIGHT", -PAD, 0)
    p.close:Hide()
    p.auto = AT().MakeCheckbox(head)
    p.autoLabel = Text(head, 12, "ink")
    p.autoLabel:SetText("Swaps on its own")
    p.autoLabel:SetPoint("RIGHT", -PAD, 0)
    p.auto:SetPoint("RIGHT", p.autoLabel, "LEFT", -6, 0)
    p.auto:SetScript("OnClick", function()
        R().SetAuto(p.key, not R().Get(p.key).auto)
    end)

    -- Rules / Tracker: the slot's on-screen icon has its own tab
    local tabs = CreateFrame("Frame", nil, f)
    tabs:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0); tabs:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    tabs:SetHeight(TAB_H)
    p.tabs, p.head, p.tab = tabs, head, "rules"
    p.tabRow = AT().TabRow(tabs)
    p.tabRow._openFill = C("panel")
    p.tabRow:SetPoint("TOPLEFT", PAD, -(TAB_H - 24))
    p.tabRow:SetPoint("TOPRIGHT", -PAD, -(TAB_H - 24))
    p.tabRow:SetHeight(24)
    -- a green dot on Tracker while this slot has one
    p.tabDot = tabs:CreateTexture(nil, "OVERLAY", nil, 7)
    p.tabDot:SetTexture(AT().WHITE)
    p.tabDot:SetSize(6, 6)
    local good = C("good") or WORN
    p.tabDot:SetVertexColor(good[1], good[2], good[3], 1)

    local scope = CreateFrame("Frame", nil, f)
    scope:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, 0); scope:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", 0, 0)
    scope:SetHeight(SCOPE_H)
    p.scopeRow = scope
    local rule = scope:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(AT().WHITE); rule:SetVertexColor(C("line")[1], C("line")[2], C("line")[3], 1)
    rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetHeight(1)
    p.scopeLabel = Text(scope, 11, "dim")
    p.scopeLabel:SetText("Rules for")
    p.scopeLabel:SetPoint("LEFT", PAD + 2, 0)
    p.scope = AT().MakeDropdown(f, scope, 140, function()
        local out = {}
        for _, s in ipairs(R().Scopes()) do out[#out + 1] = { value = s, text = R().ScopeWord(s), raw = true } end
        return out
    end, function() return R().Get(p.key).scope end, function(v) R().SetScope(p.key, v) end)
    p.scope:SetPoint("LEFT", p.scopeLabel, "RIGHT", 8, 0)
    -- the note has the row to itself: the icon buttons live on the Tracker tab
    p.scopeNote = Text(scope, 10, "faint")
    p.scopeNote:SetPoint("LEFT", p.scope, "RIGHT", 8, 0)
    p.scopeNote:SetPoint("RIGHT", scope, "RIGHT", -PAD, 0)

    p.caption = Text(f, 10, "faint")
    p.caption:SetPoint("TOPLEFT", scope, "BOTTOMLEFT", PAD + 2, -8)

    local host, content = AT().MakeScroll(f)
    host:SetPoint("TOPLEFT", scope, "BOTTOMLEFT", PAD, -(8 + CAP_H))
    host:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    p.host, p.content = host, content

    p.empty = Text(content, 12, "dim")
    p.empty:SetWordWrap(true)
    p.add = AT().MakeGoButton(content, "+ Add an item", 120)
    p.add:SetScript("OnClick", function() p.addOpen = not p.addOpen; p:Draw() end)
    p.addBox = CreateFrame("Frame", nil, content, "BackdropTemplate")
    AT().Skin(p.addBox, C("well"), C("line"))
    p.addNone = Text(p.addBox, 11, "dim")

    p:BuildTracker()
    R().OnChange(function() if f:IsShown() and p.key then p:Draw() end end)
    f:Hide()
    return p
end

-- The Tracker tab: the slot's on-screen icon in one box (make it, or what it shows and its size, lock, remove; in
-- Arc Auras its editor), then every slot that has one.
function Panel:BuildTracker()
    local p, f = self, self.frame
    local trk = CreateFrame("Frame", nil, f)
    trk:SetPoint("TOPLEFT", self.tabs, "BOTTOMLEFT", PAD, -8)
    trk:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    trk:Hide()
    p.trk = trk
    local host, content = AT().MakeScroll(trk)
    host:SetAllPoints(trk)
    p.trkHost, p.trkContent = host, content

    local box = CreateFrame("Frame", nil, content, "BackdropTemplate")
    AT().Skin(box, C("well"), C("line"))
    p.box = box
    local bh = CreateFrame("Frame", nil, box, "BackdropTemplate")
    AT().Skin(bh, C("btn"), C("line"))
    bh:SetPoint("TOPLEFT"); bh:SetPoint("TOPRIGHT"); bh:SetHeight(BOX_H)
    p.boxCap = Text(bh, 10, "dim")
    p.boxCap:SetPoint("LEFT", 8, 0)
    p.boxCap:SetText("TRACKER ON SCREEN")
    p.boxState = Text(bh, 10, "faint")
    p.boxState:SetPoint("RIGHT", -8, 0)

    -- none yet
    p.noneText = Text(box, 11, "dim")
    p.noneText:SetWordWrap(true)
    p.noneText:SetPoint("TOPLEFT", 8, -(BOX_H + 10))
    p.make = AT().MakeGoButton(box, "+ Create tracker", MAKE_W)
    p.make:SetPoint("TOPRIGHT", -8, -(BOX_H + 10))
    p.make:SetScript("OnClick", function()
        if not R().IconWaits(p.key) then R().MakeIcon(p.key) end
        p:Draw()
    end)

    -- made: its picture, what it shows, its controls
    p.pic = CreateFrame("Frame", nil, box, "BackdropTemplate")
    AT().Skin(p.pic, C("well"), C("line"))
    p.pic:SetPoint("TOPLEFT", 8, -(BOX_H + 10))
    p.pic.icon = p.pic:CreateTexture(nil, "ARTWORK")
    p.pic.icon:SetPoint("TOPLEFT", 1, -1); p.pic.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    p.pic.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p.what = Text(box, 11, "ink")
    p.what:SetPoint("TOPLEFT", p.pic, "TOPRIGHT", 12, -2)
    p.what:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    p.sizeLabel = Text(box, 11, "dim")
    p.sizeLabel:SetText("Size")
    p.sizeLabel:SetPoint("TOPLEFT", p.what, "BOTTOMLEFT", 0, -12)
    p.size = AT().MakeDropdown(f, box, 60, function()
        local out = {}
        for _, v in ipairs(SIZES) do out[#out + 1] = { value = v, text = tostring(v), raw = true } end
        return out
    end, function() return R().IconSize() end, function(v) R().SetIconSize(v); p:Draw() end)
    p.size:SetPoint("LEFT", p.sizeLabel, "RIGHT", 8, 0)
    p.lock = AT().MakeCheckbox(box)
    p.lock:SetPoint("LEFT", p.size, "RIGHT", 14, 0)
    p.lock:SetScript("OnClick", function() R().SetIconLocked(not R().IconLocked()); p:Draw() end)
    p.lockLabel = Text(box, 11, "ink")
    p.lockLabel:SetText("Locked")
    p.lockLabel:SetPoint("LEFT", p.lock, "RIGHT", 6, 0)
    p.remove = AT().MakeSmallButton(box, "Remove", 70)
    p.remove:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    p.remove:SetPoint("TOP", p.size, "TOP", 0, 0)
    p.remove:SetScript("OnClick", function() R().RemoveIcon(p.key); p:Draw() end)
    -- in Arc Auras its look and place are Arc Auras' own: its editor
    p.iconEdit = AT().MakeSmallButton(box, "Icon settings", 112)
    p.iconEdit:SetPoint("TOPLEFT", p.what, "BOTTOMLEFT", 0, -10)
    p.iconEdit:SetScript("OnClick", function() if not R().EditIcon(p.key) then p:Draw() end end)

    -- every tracker you have
    p.listCap = Text(content, 10, "faint")
    p.listCap:SetText("YOUR TRACKERS")
    p.listNone = Text(content, 11, "dim")
    p.listNone:SetText("None yet.")
    p.listRows = {}
end

function Panel:NewTrackerRow()
    local p = self
    local row = CreateFrame("Button", nil, self.trkContent, "BackdropTemplate")
    AT().Skin(row, C("panel"), C("line"))
    row:SetHeight(36)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(26, 26); row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.word = Text(row, 11, "dim")
    row.word:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
    row.word:SetWidth(78)
    row.name = Text(row, 11, "ink")
    row.name:SetPoint("LEFT", row.word, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row:SetScript("OnClick", function() p:Pick(row.key) end)
    return row
end

-- a slot from the tracker list: the window picks it (its socket lights); on its own the panel shows it
function Panel:SetPicker(fn) self.picker = fn end

function Panel:Pick(key)
    if self.picker then self.picker(key) else self:Show(key) end
end

function Panel:DrawTracker()
    local key = self.key
    local width = math.floor(self.trkHost:GetWidth() + 0.5)
    if width < 200 then width = 380 end
    local has = R().IconOf(key) ~= nil
    local own = R().OwnIcon(key)
    local word = R().WORD[key] or key
    local st = has and (C("good") or WORN) or C("faint")
    self.boxState:SetText(has and "SHOWN" or "NONE")
    self.boxState:SetTextColor(st[1], st[2], st[3])

    self.noneText:SetShown(not has); self.make:SetShown(not has)
    self.pic:SetShown(has); self.what:SetShown(has)
    for _, w in ipairs({ self.sizeLabel, self.size, self.lock, self.lockLabel, self.remove }) do w:SetShown(has and own) end
    self.iconEdit:SetShown(has and not own)
    local boxH
    if not has then
        local waits = R().IconWaits(key)
        self.make:SetLabel(waits and "Shows after combat" or "+ Create tracker", MAKE_W)
        AT().PaintGo(self.make, not waits)
        self.noneText:SetText("Show " .. word .. "'s swap on your screen: what it wears and its cooldown.")
        self.noneText:SetWidth(width - 16 - MAKE_W - 12)
        boxH = BOX_H + 10 + 30 + 10
    else
        local id = R().IconPicture(key)
        local sz = own and R().IconSize() or 36
        self.pic:SetSize(sz, sz)
        local info = id and R().Item(id)
        self.pic.icon:SetTexture(info and info.icon or 134400)
        self.what:SetText("Shows " .. (info and info.name or ("what " .. word .. " wears")) .. " and its cooldown.")
        if own then
            self.size.Refresh()
            self.lock:SetOn(R().IconLocked())
        end
        boxH = BOX_H + 10 + math.max(sz, 16 + 12 + 22) + 10
    end
    self.box:ClearAllPoints()
    self.box:SetPoint("TOPLEFT", 0, 0)
    self.box:SetSize(width, boxH)

    local y = boxH + 16
    self.listCap:ClearAllPoints(); self.listCap:SetPoint("TOPLEFT", 2, -y)
    y = y + 18
    local list = R().IconSlots()
    for _, r in ipairs(self.listRows) do r:Hide() end
    self.listNone:SetShown(#list == 0)
    if #list == 0 then
        self.listNone:ClearAllPoints(); self.listNone:SetPoint("TOPLEFT", 2, -y)
        y = y + 20
    end
    for n, k in ipairs(list) do
        local row = self.listRows[n] or self:NewTrackerRow()
        self.listRows[n] = row
        row.key = k
        local id = R().IconPicture(k)
        local info = id and R().Item(id)
        row.icon:SetTexture(info and info.icon or 134400)
        row.word:SetText(R().WORD[k] or k)
        row.name:SetText(info and info.name or "empty")
        if info then row.name:SetTextColor(QualityRGB(info.quality)) end
        local e = k == key and C("arc") or C("line")
        row:SetBackdropBorderColor(e[1], e[2], e[3], 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetWidth(width)
        row:Show()
        y = y + 36 + 6
    end
    self.trkContent:SetSize(width, math.max(1, y))
    if self.trkHost.UpdateScroll then self.trkHost:UpdateScroll() end
end

function Panel:SetCloser(fn)
    self.close:SetShown(fn ~= nil)
    self.close:SetScript("OnClick", fn)
    self.autoLabel:ClearAllPoints()
    if fn then self.autoLabel:SetPoint("RIGHT", self.close, "LEFT", -12, 0)
    else self.autoLabel:SetPoint("RIGHT", -PAD, 0) end
end

function Panel:Entry(i)
    local seq = R().Get(self.key).seq
    return seq[i]
end

function Panel:And(i, j)
    local x = self:Entry(i)
    return x and x.ands and x.ands[j]
end

-- an And line's picks (several at once): places hold Any, what the line holds and the instance you stand in;
-- Class every class; Spec your class's specs (retail); Biome every biome (Forever)
function Panel:WhichItems(i, j)
    local l = self:And(i, j)
    if not (l and ANY[l.k]) then return {} end
    local out, have = {}, {}
    self._whichText = {}
    local function add(v, text)
        self._whichText[v] = text
        out[#out + 1] = { value = v, text = text, raw = true, check = have[v] == true }
    end
    local picks = R().LinePicks(l)
    for _, p in ipairs(picks) do have[p.value] = true end
    out[#out + 1] = { value = "any", text = ANY[l.k], raw = true, check = #picks == 0 }
    if l.k == "dungeon" or l.k == "raidInstance" then
        for _, p in ipairs(picks) do add(p.value, p.name) end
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

function Panel:PickWhich(i, j, v)
    local l = self:And(i, j)
    if not l then return end
    if v == "any" then R().SetAnd(self.key, i, j, nil, {}) return end
    local picks, found = {}, false
    for _, p in ipairs(R().LinePicks(l)) do
        if p.value == v then found = true else picks[#picks + 1] = p end
    end
    if not found then
        local name = ((self._whichText or {})[v] or tostring(v)):gsub(" %(here%)$", "")
        picks[#picks + 1] = { value = v, name = name }
    end
    R().SetAnd(self.key, i, j, nil, picks)
end

function Panel:Show(key)
    self.key = key
    self.addOpen = false
    self.frame:Show()
    self:Draw()
end

function Panel:Hide()
    self.frame:Hide()
    AT().CloseDropdown()
end

function Panel:Draw()
    local key = self.key
    if not key then return end
    local rules = R().Get(key)
    local isSets = key == "sets"
    self.title:SetText(R().WORD[key] or key)
    local worn = not isSets and R().Wearing(key)
    self.sub:SetText(isSets and "A slot's own sequence wins for that slot"
        or (worn and ("Wearing " .. R().Item(worn).name) or "Nothing worn"))
    self.auto:SetOn(rules.auto)
    self.scope.Refresh()
    -- the tabs only where a slot can have an icon (never the sets)
    local hasTabs = R().CanIcon(key)
    local tab = hasTabs and self.tab or "rules"
    self.tabs:SetShown(hasTabs)
    self.scopeRow:ClearAllPoints()
    local over = hasTabs and self.tabs or self.head
    self.scopeRow:SetPoint("TOPLEFT", over, "BOTTOMLEFT", 0, 0)
    self.scopeRow:SetPoint("TOPRIGHT", over, "BOTTOMRIGHT", 0, 0)
    if hasTabs then
        local p = self
        self.tabRow:Set({ "Rules", "Tracker" }, tab == "tracker" and "Tracker" or "Rules", function(name)
            p.tab = name == "Tracker" and "tracker" or "rules"
            AT().CloseDropdown()
            p:Draw()
        end, 12)
        local tb = self.tabRow._tabs and self.tabRow._tabs[2]
        local dot = tb and R().IconOf(key) ~= nil
        self.tabDot:SetShown(dot and true or false)
        if dot then
            self.tabDot:ClearAllPoints()
            self.tabDot:SetPoint("LEFT", tb.fs, "RIGHT", 5, 0)
        end
    else
        self.tabDot:Hide()
    end
    local rulesTab = tab == "rules"
    self.scopeRow:SetShown(rulesTab)
    self.caption:SetShown(rulesTab)
    self.host:SetShown(rulesTab)
    self.trk:SetShown(not rulesTab)
    if not rulesTab then
        self:DrawTracker()
        return
    end
    local keep = rules.scope ~= "char" and R().KeepOwn(key, rules.scope) or 0
    local notes = { char = "Only you use these", spec = "This spec on all your characters",
        class = "All your " .. ((UnitClass("player")) or "class") .. "s share these", account = "All your characters share these" }
    self.scopeNote:SetText(keep > 0 and (keep .. (keep == 1 and " character keeps" or " characters keep") .. " their own rules")
        or notes[rules.scope] or "")
    self.caption:SetText(isSets and "SETS, TOP TO BOTTOM: THE FIRST ONE THAT CAN GO ON IS WORN"
        or "TOP TO BOTTOM: THE FIRST ONE THAT CAN GO ON IS WORN")

    local width = math.floor(self.host:GetWidth() + 0.5)
    if width < 200 then width = 380 end
    local y = 0
    for _, card in ipairs(self.cards) do card:Hide() end
    self.empty:SetShown(#rules.seq == 0)
    if #rules.seq == 0 then
        self.empty:ClearAllPoints()
        self.empty:SetPoint("TOPLEFT", 4, -4); self.empty:SetWidth(width - 8)
        self.empty:SetText(isSets and "No set has a rule yet: sets go on only when you pick them."
            or "No sequence yet: this slot keeps what you wear.")
        y = 28
    end
    for i, x in ipairs(rules.seq) do
        local c = self.cards[i] or NewCard(self)
        self.cards[i] = c
        c.i = i
        local info, tag
        if isSets then
            info = R().SetInfo(x.set) or { name = "set " .. tostring(x.set), icon = 134400 }
            c.name:SetText(info.name)
            local g = C("title"); c.name:SetTextColor(g[1], g[2], g[3])
            tag = "SET"
        else
            info = R().Item(x.id)
            c.name:SetText(info.name)
            c.name:SetTextColor(QualityRGB(info.quality))
            tag = info.trinket and (info.use and "USE" or "PASSIVE") or string.upper((R().WORD[key] or ""):gsub(" %d$", ""))
        end
        c.icon:SetTexture(info.icon)
        c.num:SetText(i)
        c.tag:Set(tag, "dim")
        local isWorn = not isSets and x.id == worn
        if isWorn then c.state:Set("Worn", WORN) else c.state:Hide() end
        local e = isWorn and WORN or C("line")
        c.edge:SetVertexColor(e[1], e[2], e[3], 1)
        c.up:SetAlpha(i == 1 and 0.35 or 1)
        c.down:SetAlpha(i == #rules.seq and 0.35 or 1)

        -- Goes on line
        local ly = CARD_PAD + TOP_H + GAP
        c.goLabel:ClearAllPoints(); c.goLabel:SetPoint("TOPLEFT", c.indent, -(ly + 4))
        c.go:ClearAllPoints(); c.go:SetPoint("TOPLEFT", c.indent + 52, -ly)
        c.go.Refresh()
        c.secs:SetShown(x.on == "early")
        c.secs:ClearAllPoints(); c.secs:SetPoint("LEFT", c.go, "RIGHT", 6, 0)
        c.secs.Refresh()
        local gl = R().GoLine(x)
        local gw = gl and WhichWord(gl)
        c.goWhich:SetShown(gw ~= nil)
        if gw then
            c.goWhich:ClearAllPoints(); c.goWhich:SetPoint("LEFT", c.go, "RIGHT", 6, 0)
            c.goWhich.Refresh()
        end
        ly = ly + ROW_H

        -- And lines (the first is Goes on's own when Goes on names a place)
        for _, a in ipairs(c.ands) do a:Hide() end
        for j, l in ipairs(x.ands or {}) do
            if not (gl and j == 1) then
                local a = c.ands[j] or NewAnd(self, c)
                c.ands[j] = a
                a.j = j
                ly = ly + GAP
                a:ClearAllPoints()
                a:SetPoint("TOPLEFT", c.indent, -ly); a:SetPoint("RIGHT", c, "RIGHT", -CARD_PAD, 0)
                a.kind.Refresh()
                local w = WhichWord(l)
                a.which:SetShown(w ~= nil)
                if w then a.which.Refresh() end
                a:Show()
            end
            ly = ly + ((gl and j == 1) and 0 or ROW_H)
        end

        -- + And, Stays
        ly = ly + GAP
        c.addAnd:ClearAllPoints(); c.addAnd:SetPoint("TOPLEFT", c.indent, -ly)
        -- in its biome an item stays for as long as the biome does
        local showStay = not isSets and info.use and x.on ~= "biome"
        c.stayLabel:SetShown(showStay); c.stay:SetShown(showStay); c.stayAfter:SetShown(showStay)
        if showStay then
            c.stayLabel:ClearAllPoints(); c.stayLabel:SetPoint("LEFT", c.addAnd, "RIGHT", 14, 0)
            c.stay:ClearAllPoints(); c.stay:SetPoint("LEFT", c.stayLabel, "RIGHT", 6, 0)
            c.stay.Refresh()
            c.stayAfter:ClearAllPoints(); c.stayAfter:SetPoint("LEFT", c.stay, "RIGHT", 6, 0)
        end
        ly = ly + ROW_H + CARD_PAD

        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 0, -y)
        c:SetSize(width, ly)
        c:Show()
        y = y + ly + 8
    end

    -- + Add, and its list
    self.add:ClearAllPoints()
    self.add:SetPoint("TOPLEFT", 0, -y)
    self.add:SetWidth(width)
    self.add:SetLabel(isSets and "+ Add a set" or "+ Add an item", width)
    y = y + 26
    for _, r in ipairs(self.addRows) do r:Hide() end
    self.addBox:SetShown(self.addOpen)
    if self.addOpen then
        local list = R().Fits(key)
        local by = 4
        self.addNone:SetShown(#list == 0)
        if #list == 0 then
            self.addNone:ClearAllPoints(); self.addNone:SetPoint("TOPLEFT", 10, -8)
            self.addNone:SetText(isSets and "Every set is in the sequence." or "Nothing else in your bags fits this slot.")
            by = 30
        end
        for n, it in ipairs(list) do
            local row = self.addRows[n] or self:NewAddRow()
            self.addRows[n] = row
            row.id = it.id
            if isSets then
                local s = R().SetInfo(it.id) or { name = tostring(it.id), icon = 134400 }
                row.icon:SetTexture(s.icon); row.name:SetText(s.name)
                local g = C("title"); row.name:SetTextColor(g[1], g[2], g[3])
                row.where:SetText("set")
            else
                local info = R().Item(it.id)
                row.icon:SetTexture(info.icon); row.name:SetText(info.name)
                row.name:SetTextColor(QualityRGB(info.quality))
                row.where:SetText(it.where)
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.addBox, "TOPLEFT", 2, -by)
            row:SetWidth(width - 4)
            row:Show()
            by = by + 28
        end
        self.addBox:ClearAllPoints()
        self.addBox:SetPoint("TOPLEFT", 0, -(y + 4))
        self.addBox:SetSize(width, by + 4)
        y = y + by + 12
    end
    self.content:SetSize(width, math.max(1, y))
    if self.host.UpdateScroll then self.host:UpdateScroll() end
end

function Panel:NewAddRow()
    local row = CreateFrame("Button", nil, self.addBox)
    row:SetHeight(26)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 6, 0)
    row.name = Text(row, 11, "ink")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -60, 0)
    row.where = Text(row, 10, "faint")
    row.where:SetPoint("RIGHT", -8, 0)
    -- hover lights the row's fill under its icon and name: an opaque fill in the HIGHLIGHT layer draws over them and
    -- a hover fill in the HIGHLIGHT layer would draw over the row's icon and name
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetTexture(AT().WHITE); hl:SetAllPoints()
    local s = C("sel"); hl:SetVertexColor(s[1], s[2], s[3], 1)
    hl:Hide()
    row.hover = hl
    row:SetScript("OnEnter", function() hl:Show() end)
    row:SetScript("OnLeave", function() hl:Hide() end)
    row:SetScript("OnHide", function() hl:Hide() end)
    row:SetScript("OnClick", function()
        if R().Add(self.key, row.id) then self.addOpen = false; self:Draw() end
    end)
    return row
end
