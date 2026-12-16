-- AD_TrinketGroupOptions: a Trinket Group's editor: its Trinkets and Swapping tabs and Appearance > Layout.
-- The group editor in UI\AD_Options.lua calls Options.TrinketGroupRows; the runtime is NS.TrinketGroup. The worn
-- slots and bag trinkets are icons of the group, edited in the icon editor every icon has.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local TGO = {}
Options.TrinketGroupOptions = TGO

TGO.TABS = { "Display", "Appearance", "Position", "Load Conditions" }
-- a slot's folder is its worn icon's editor with these tabs (Tracking reads "Worn Icon")
TGO.SLOT_TABS = { "Swapping", "Tracking", "Bag Icons", "Appearance", "Effects", "Text" }
TGO.SECS = { "Layout", "Container", "Visibility" }
-- the strips translate each name; a one-word name reaches the key list only through a Tr literal
NS.AT.Tr("Trinkets")
NS.AT.Tr("Gear")
NS.AT.Tr("Swapping")
NS.AT.Tr("While")
NS.AT.Tr("Else")
NS.AT.Tr("Change")
NS.AT.Tr("buff")
NS.AT.Tr("Layout")
NS.AT.Tr("Display")
NS.AT.Tr("Equipped")
NS.AT.Tr("Bags")
NS.AT.Tr("Swamp")
NS.AT.Tr("Forest")
NS.AT.Tr("Wasteland")
NS.AT.Tr("Snowy")
NS.AT.Tr("Mountain")
NS.AT.Tr("Desert")
NS.AT.Tr("Haunted")
TGO.LAYOUT = { "dir", "wornShow", "spacing" }
-- the Display tab: how each slot's sequence shows, by style
TGO.STYLES = { { "bags", "Slots and bag row" }, { "corner", "Next in the corner" }, { "row", "Sequence row" } }
TGO.BAGS = { "bagShow", "bagPlace", "bagOffX", "bagOffY", "bagSize", "notes" }
TGO.CORNER = { "cornerAt", "cornerSize" }
TGO.ROW = { "rowShow", "rowSize", "rowPassive", "rowMark" }
TGO.EVERY = { "size", "slotBadge", "bagBadge" }
TGO.SCREEN = { "onScreen" }
TGO.DISPLAY = { "onScreen", "style", "bagShow", "bagPlace", "bagOffX", "bagOffY", "bagSize", "notes", "cornerAt", "cornerSize", "rowDir",
    "rowShow", "rowSize", "rowPassive", "rowMark", "size", "slotBadge", "bagBadge" }
-- the picker's small drawings: x, y, size in a 76 x 38 box
TGO.MINI = {
    bags = { { 8, 2, 12 }, { 22, 2, 12 }, { 12, 18, 18 } },
    corner = { { 22, 8, 24 }, { 40, 4, 10 } },
    row = { { 4, 10, 18 }, { 25, 13, 12 }, { 40, 13, 12 }, { 55, 13, 12 } },
}
TGO.ROWS = 14
TGO.CARDS = 8
TGO.CARD_H = 100
TGO.CARD_H2 = 76
TGO.LINE_X = 58
TGO.GO_W = 140
TGO.HERE_W = 44
TGO.KIND_W = 128
TGO.ADD_W = 56
TGO.AND_ROWS = 4
TGO.LINE_H = 24
TGO.LINE_Y = 42
TGO.TOP_R = 108
TGO.KEY_MAXW = 120
TGO.CARD_MIN = 340
TGO.PICK_W = 220
TGO.SECS_W = 34
TGO.PICK_CARD = 128
TGO.PICK_PAD = 10
TGO.PICK_GAP = 8
TGO.INK = { ready = { 0.44, 0.80, 0.50 }, wait = { 0.66, 0.72, 0.80 }, away = { 0.94, 0.54, 0.59 },
    kept = { 0.95, 0.76, 0.31 }, whileTag = { 0.95, 0.50, 0.74 } }
TGO.addPick = {}
TGO.WORD = { slot13 = "Trinket 1", slot14 = "Trinket 2" }

local prevTabs = Options.GroupTabsFor
function Options.GroupTabsFor(g, tabs)
    if g and g.groupKind == "trinket" then return TGO.TABS end
    if prevTabs then return prevTabs(g, tabs) end
    return tabs
end

local prevSecs = Options.GroupSecsFor
function Options.GroupSecsFor(g, secs)
    if g and g.groupKind == "trinket" then return TGO.SECS end
    if prevSecs then return prevSecs(g, secs) end
    return secs
end

local function TG() return NS.TrinketGroup end

-- A slot's word in the editor: Trinket 1 / Trinket 2, else the gear slot's name.
function TGO.SlotWord(slot)
    if slot == "slot13" then return "Trinket 1" end
    if slot == "slot14" then return "Trinket 2" end
    return TG() and TG().GEAR_WORD[slot] or slot
end

-- The slots a group's strip and sidebar walk: the ones it swaps, then any other slot it still has an icon for.
function TGO.SlotOrder(g, m)
    local t, out, seen = TG(), {}, {}
    for _, sl in ipairs(t.GroupSlots(g)) do
        out[#out + 1] = sl
        seen[sl] = true
    end
    for _, sl in ipairs(t.ALL) do
        if not seen[sl] and m[sl] then out[#out + 1] = sl end
    end
    return out
end

-- The group's strip: one lane per slot, its list's items in order (numbered, each saying what it does), then the
-- tracked items in no slot's list. A lane square opens its slot's Bag Icons; a loose one offers the slots.
local prevMarks = Options.StripMarksFor
function Options.StripMarksFor(g, icons)
    if not (g and g.groupKind == "trinket" and TG()) then
        if prevMarks then return prevMarks(g, icons) end
        return nil
    end
    local t = TG()
    local m = t.Members(g)
    local out = { list = {}, step = 64, tagH = 18 }
    local used, lists = {}, {}
    local order = TGO.SlotOrder(g, m)
    for _, slot in ipairs(order) do
        local here = {}
        for _, e in ipairs(t.List(slot)) do
            if e.id and not here[e.id] then
                here[e.id] = true
                lists[e.id] = (lists[e.id] or 0) + 1
            end
        end
    end
    for _, slot in ipairs(order) do
        local first = true
        for i, e in ipairs(t.List(slot)) do
            local rec = e.id and m.items[e.id]
            -- one icon is one square: an item in both paired slots' lists sits in the lane it goes into next
            if rec and lists[e.id] > 1 and t.SlotFor(g, e.id) ~= slot then rec = nil end
            if rec and not used[rec.id] then
                used[rec.id] = true
                out.list[#out.list + 1] = rec
                local tag, key = t.Tag(g, slot, e, true)
                out[rec.id] = { gap = first and #out.list > 1, caption = first and TGO.SlotWord(slot) or nil, badge = tostring(i),
                    dim = t.Where(e.id) ~= "bag" and t.Worn(slot) ~= e.id, tag = tag, tagKey = key,
                    click = function() return m[slot] and { icon = m[slot], tab = "Bag Icons" } or nil end }
                first = false
            end
        end
    end
    local loose = {}
    for id, rec in pairs(m.items) do
        if not used[rec.id] then loose[#loose + 1] = { rec = rec, id = id, name = t.Name(id) } end
    end
    table.sort(loose, function(a, b) return a.name < b.name end)
    for i, e in ipairs(loose) do
        out.list[#out.list + 1] = e.rec
        out[e.rec.id] = { gap = i == 1 and #out.list > 1, caption = i == 1 and "Not in a list" or nil, tag = NS.AT.Tr("NO SLOT"),
            tagKey = "kept", click = function(b) TGO.OpenLoose(g, e.id, b) end }
    end
    return out
end

-- A loose item's menu: put it in a slot's list, or stop tracking it.
function TGO.OpenLoose(g, id, b)
    local AT = NS.AT
    TGO.looseG, TGO.looseId = g, id
    if not TGO.looseList then
        TGO.looseList = AT.MakeDropdown(TGO.win or b:GetParent(), b:GetParent(), 190, function()
            local out, gg = {}, TGO.looseG
            for _, slot in ipairs(gg and TG().GroupSlots(gg) or {}) do
                if TG().Fits(TGO.looseId, slot) then
                    out[#out + 1] = { value = slot, text = AT.Tr("Add to %s's list"):format(AT.Tr(TGO.SlotWord(slot))) }
                end
            end
            out[#out + 1] = { value = "untrack", text = "Stop tracking it" }
            return out
        end, function() return nil end, function(v)
            local gg, tid = TGO.looseG, TGO.looseId
            if not (gg and tid) then return end
            if v == "untrack" then
                TG().SetTracked(gg, tid, false)
            elseif type(v) == "string" then
                TG().SeqAdd(gg, v, tid)
            end
            if Options.RefreshAll then Options.RefreshAll() end
        end)
        TGO.looseList:SetAlpha(0)
        TGO.looseList:EnableMouse(false)
    end
    TGO.looseList:SetParent(b:GetParent())
    TGO.looseList:ClearAllPoints()
    TGO.looseList:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    TGO.looseList:GetScript("OnClick")(TGO.looseList)
end

-- The folders: Group Settings, then one per slot the group swaps (its worn icon's editor), and an icon opened from
-- a list or the sidebar as an extra folder; + Add a slot at the strip's end.
local prevFolders = Options.GroupFoldersFor
function Options.GroupFoldersFor(g, icon)
    if not (g and g.groupKind == "trinket" and TG()) then
        if prevFolders then return prevFolders(g, icon) end
        return nil
    end
    local t, Tr = TG(), NS.AT.Tr
    local m = t.Members(g)
    TGO.subG = g
    local list, bySlot, pick = { "Group Settings" }, {}, "Group Settings"
    for _, slot in ipairs(t.GroupSlots(g)) do
        if m[slot] then
            local w = Tr(TGO.SlotWord(slot))
            list[#list + 1] = w
            bySlot[w] = m[slot]
            if icon and icon.id == m[slot].id then pick = w end
        end
    end
    local extra
    if icon and pick == "Group Settings" then
        extra = Tr("Icon: %s"):format(icon.name)
        list[#list + 1] = extra
        pick = extra
    end
    -- a slot just added opens once its icon is made
    local go
    if TGO.openSlot and m[TGO.openSlot] then
        go = { icon = m[TGO.openSlot], tab = "Swapping" }
        TGO.openSlot = nil
    end
    return { list = list, pick = pick, button = TGO.AddSlotButton, go = go, set = function(name)
        if name == "Group Settings" then return { group = true } end
        if bySlot[name] then return { icon = bySlot[name] } end
        return nil
    end }
end

-- A slot's folder: its worn icon, with the slot's own tabs.
function TGO.SlotIconTabs(r)
    if r and r.kind == "trinket" and TGO.MemberOf(r) and TGO.MemberSlot(r) then return TGO.SLOT_TABS end
    return nil
end

local prevWords = Options.IconTabWords
function Options.IconTabWords(r)
    if TGO.SlotIconTabs(r) then return { Tracking = "Worn Icon" } end
    if prevWords then return prevWords(r) end
    return nil
end

-- The sidebar: each slot's worn icon, its list under it numbered (an item in both paired slots' lists under each),
-- then the tracked items in no list. info is by row.
local prevRail = Options.GroupRailOrder
function Options.GroupRailOrder(g, icons)
    if not (g and g.groupKind == "trinket" and TG()) then
        if prevRail then return prevRail(g, icons) end
        return nil
    end
    local t = TG()
    local m = t.Members(g)
    local here, out, info, used = {}, {}, {}, {}
    for _, ic in ipairs(icons) do here[ic.id] = true end
    local function Put(rec, o)
        out[#out + 1] = rec
        info[#out] = o
        used[rec.id] = true
    end
    for _, slot in ipairs(TGO.SlotOrder(g, m)) do
        local s = m[slot]
        if s and here[s.id] and not used[s.id] then
            Put(s, { label = NS.AT.Tr(TGO.SlotWord(slot)) })
            local inList = {}
            for i, e in ipairs(t.List(slot)) do
                local rec = e.id and m.items[e.id]
                if rec and here[rec.id] and not inList[rec.id] then
                    inList[rec.id] = true
                    Put(rec, { indent = 52, label = i .. "  " .. rec.name })
                end
            end
        end
    end
    for _, ic in ipairs(icons) do
        if not used[ic.id] and ic.kind ~= "item" then Put(ic, nil) end
    end
    local first = true
    for _, ic in ipairs(icons) do
        if not used[ic.id] and ic.kind == "item" then
            Put(ic, { indent = 52, head = first and "Not in a list" or nil })
            first = false
        end
    end
    return { icons = out, info = info }
end

-- Every trinket the player wears or carries, worn first, then the ones the group tracks that are elsewhere.
function TGO.List(g)
    local t = TG()
    if not t then return {} end
    local out, seen = {}, {}
    for _, e in ipairs(t.Owned()) do
        seen[e.id] = true
        out[#out + 1] = e
    end
    if g then
        local away = {}
        for id in pairs(t.Tracked(g)) do
            local s = t.SeqSlotOf(g, id)
            -- an item a gear slot swaps is no trinket
            if not seen[id] and not (s and t.GEAR_WORD[s]) then away[#away + 1] = { id = id, where = "away" } end
        end
        table.sort(away, function(a, b) return t.Name(a.id) < t.Name(b.id) end)
        for _, e in ipairs(away) do out[#out + 1] = e end
    end
    return out
end

function TGO.UseWord(id)
    local t = TG()
    local u = t and t.UseOf(id)
    if u == false then return NS.AT.Tr("Passive") end
    if u == nil then return "" end
    return NS.AT.Tr("Use")
end

function TGO.WhereWord(w)
    local Tr = NS.AT.Tr
    if w == "slot13" then return Tr("Slot 1") end
    if w == "slot14" then return Tr("Slot 2") end
    if TG() and TG().GEAR_WORD[w] then return Tr(TG().GEAR_WORD[w]) end
    if w == "bag" then return Tr("Bags") end
    return Tr("Not in bags")
end

local function Art(row, x)
    local tex = row:CreateTexture(nil, "ARTWORK")
    tex:SetSize(18, 18)
    tex:SetPoint("LEFT", x, 0)
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return tex
end

local function Text(row, x, w, size)
    local AT = NS.AT
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size or 12, "")
    fs:SetPoint("LEFT", x, 0)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetTextColor(AT.COL.ink[1], AT.COL.ink[2], AT.COL.ink[3])
    return fs
end

local function Quality(fs, id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then fs:SetTextColor(c.r, c.g, c.b) end
end

local function Ink(fs, key)
    local c = TGO.INK[key] or TGO.INK.wait
    fs:SetTextColor(c[1], c[2], c[3])
end

-- The words a condition shows: the conditions module's own label for its key.
function TGO.WhenWord(key)
    return TG().WhenWord(key)
end

local function GuardRows(pg, o, vis)
    local AT = NS.AT
    AT.Section(pg, "Swapping Rules", { visibleFn = vis })
    local function Row(field, label, desc)
        AT.RowToggle(pg, label, function()
            local x = o()
            if not x then return false end
            local nd, nc = TG().Guards(x)
            if field == "notDead" then return nd end
            return nc
        end, function(v)
            local x = o()
            if x then TG().SetGuard(x, field, v) end
            AT.LayoutPage(pg)
        end, vis, desc)
    end
    Row("notDead", "Not while dead", "Swaps wait until you are alive again.")
    Row("notCasting", "Not while casting", "Swaps wait until your cast ends, so it is never broken.")
    -- a key that switches Swaps on its own on and off
    local row = AT.AddRow(pg, 28, vis)
    local lbl = AT.RowLabel(row, "Swaps on its own key")
    local kb = AT.MakeSmallButton(row, "", 110)
    kb:SetHeight(20)
    kb:SetPoint("LEFT", row._ctrlX, 0)
    kb:SetScript("OnClick", function(self)
        self.fs:SetText(AT.Tr("Press a key"))
        TGO.CatchKey(self, function(k)
            local x = o()
            if x then TG().SetAutoKey(x, k) end
            AT.LayoutPage(pg)
        end)
    end)
    AT.Tooltip(kb, "Swaps on its own key", "Press it to switch swapping on or off. Escape here clears it.")
    row._colLabel, row._colCtrl, row._keyBtn = lbl, kb, kb
    row._sync = function()
        local x = o()
        local k = x and TG().AutoKey(x)
        if not kb:IsKeyboardEnabled() then
            TGO.FitKey(kb, k and (GetBindingText and GetBindingText(k) or k) or AT.Tr("Set key"), 110, 160)
        end
    end
end

-- A key-catch row: get() the bound key, set(key) on a press (Escape clears).
function TGO.KeyRow(pg, vis, get, set, tip)
    local AT = NS.AT
    local row = AT.AddRow(pg, 28, vis)
    local lbl = AT.RowLabel(row, "Swaps on its own key")
    local kb = AT.MakeSmallButton(row, "", 110)
    kb:SetHeight(20)
    kb:SetPoint("LEFT", row._ctrlX, 0)
    kb:SetScript("OnClick", function(self)
        self.fs:SetText(AT.Tr("Press a key"))
        TGO.CatchKey(self, function(k)
            set(k)
            AT.LayoutPage(pg)
        end)
    end)
    AT.Tooltip(kb, "Swaps on its own key", tip)
    row._colLabel, row._colCtrl, row._keyBtn = lbl, kb, kb
    row._sync = function()
        local k = get()
        if not kb:IsKeyboardEnabled() then
            TGO.FitKey(kb, k and (GetBindingText and GetBindingText(k) or k) or AT.Tr("Set key"), 110, 160)
        end
    end
    return row
end

-- An action button per slot that always shows and uses the trinket worn there: Put on a bar puts its macro on the
-- cursor and the player clicks the action button it goes on. slots(): the slots offered now.
TGO.BAR_NOTE = { picked = "Click an action button to put it there.", combat = "Out of combat only.",
    full = "Your account macros are full: make room for one." }
local function BarRows(pg, slots, vis)
    local AT = NS.AT
    AT.Section(pg, "On Your Action Bars", { visibleFn = vis })
    for _, slot in ipairs({ "slot13", "slot14" }) do
        local function V()
            if not vis() then return false end
            for _, s in ipairs(slots()) do
                if s == slot then return true end
            end
            return false
        end
        local row = AT.AddRow(pg, 28, V)
        local lbl = AT.RowLabel(row, slot == "slot13" and "Slot 1 button" or "Slot 2 button")
        local b = AT.MakeSmallButton(row, "Put on a bar", 110)
        b:SetHeight(20)
        b:SetPoint("LEFT", row._ctrlX, 0)
        b:SetScript("OnClick", function()
            local t = TG()
            TGO.barNote = t and TGO.BAR_NOTE[t.PickupMacro(slot)] or nil
            AT.LayoutPage(pg)
        end)
        AT.Tooltip(b, "Put on a bar", "A button that shows and uses the trinket you wear in this slot, whichever it is.")
        row._colLabel, row._colCtrl, row._barBtn = lbl, b, b
    end
    local note = AT.AddRow(pg, 20, function() return vis() and TGO.barNote ~= nil end)
    note._fs = Text(note, 10, 340, 11)
    note._sync = function()
        note._fs:SetText(TGO.barNote and AT.Tr(TGO.barNote) or "")
        Ink(note._fs, "wait")
    end
end
TGO.BarRows = BarRows

-- A trinket in a pick list: its name and where it is.
function TGO.PickText(id)
    return ("%s (%s)"):format(TG().Name(id), TGO.WhereWord(TG().Where(id)))
end

-- Use trinkets first, then passive ones, each kept in its order (worn, then bags, then the rest).
function TGO.UseFirst(list)
    local use, rest = {}, {}
    for _, id in ipairs(list) do
        if TG().UseOf(id) == false then rest[#rest + 1] = id else use[#use + 1] = id end
    end
    for _, id in ipairs(rest) do use[#use + 1] = id end
    return use
end

-- Tags and captions read in capitals in English; other languages keep their own case.
function TGO.Caps(s)
    local loc = GetLocale and GetLocale() or "enUS"
    if loc == "enUS" or loc == "enGB" then return s:upper() end
    return s
end

local function Rgb(h)
    return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255 }
end
-- ink, edge, fill (nil: none) of each tag
TGO.TAG = {
    worn = { Rgb("#6FCB7F"), Rgb("#2F6B3A"), Rgb("#132A19") }, kept = { Rgb("#5BC8E8"), Rgb("#2A6A80"), Rgb("#0F2630") },
    cool = { Rgb("#A9B8CD"), Rgb("#3A4A66"), Rgb("#121A28") }, next = { Rgb("#F2C14E"), Rgb("#7A6331"), Rgb("#2A2416") },
    ready = { Rgb("#6FCB7F"), Rgb("#2F6B3A") }, dim = { Rgb("#7B8CA5"), Rgb("#2D3D5C") }, bank = { Rgb("#F08A96"), Rgb("#8A3A44"), Rgb("#2A1418") },
    use = { Rgb("#E0B85A"), Rgb("#7A6331") }, passive = { Rgb("#8FA6C8"), Rgb("#3A4A66") },
}
TGO.CARD = { fill = Rgb("#1A2539"), wornFill = Rgb("#1B2E44"), edge = Rgb("#3B5175"), worn = Rgb("#6FCB7F"), next = Rgb("#F2C14E") }

-- A small framed word.
function TGO.Tag(parent)
    local AT = NS.AT
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetHeight(14)
    AT.Skin(f, { 0, 0, 0, 0 }, AT.COL.line)
    f.fs = f:CreateFontString(nil, "OVERLAY")
    f.fs:SetFont(AT.FONT, 9, "")
    f.fs:SetPoint("CENTER", 0, 0)
    -- maxW: never wider than this (a strip cell); a longer word is cut
    function f:Set(text, key, maxW)
        local c = TGO.TAG[key] or TGO.TAG.dim
        self.fs:SetWidth(0)
        self.fs:SetWordWrap(false)
        self.fs:SetText(TGO.Caps(text or ""))
        self.fs:SetTextColor(c[1][1], c[1][2], c[1][3])
        self:SetBackdropBorderColor(c[2][1], c[2][2], c[2][3], 1)
        if c[3] then self:SetBackdropColor(c[3][1], c[3][2], c[3][3], 1) else self:SetBackdropColor(0, 0, 0, 0) end
        local w = math.ceil((self.fs:GetStringWidth() or 20) + 10)
        if maxW and w > maxW then
            w = maxW
            self.fs:SetWidth(maxW - 8)
        end
        self:SetWidth(w)
    end
    return f
end

-- A row's picture in a quality-coloured edge.
local function Pic(parent, size)
    local AT = NS.AT
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(size, size)
    AT.Skin(f, AT.COL.well, AT.COL.line)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    function f:Paint(id)
        self.tex:SetShown(id ~= nil)
        if id then self.tex:SetTexture(TG().Art(id)) end
        local q = id and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if c then
            self:SetBackdropBorderColor(c.r * 0.6, c.g * 0.6, c.b * 0.6, 1)
        else
            self:SetBackdropBorderColor(AT.COL.line[1], AT.COL.line[2], AT.COL.line[3], 1)
        end
    end
    return f
end

-- A small seconds field: empty goes back to its default.
local function Secs(parent, get, set, title, body)
    local AT = NS.AT
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(TGO.SECS_W, 20)
    AT.Skin(box, AT.COL.well, TGO.CARD.edge)
    box:SetFont(AT.FONT, 11, "")
    box:SetTextInsets(4, 4, 0, 0)
    box:SetJustifyH("CENTER")
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetAutoFocus(false)
    box:SetTextColor(AT.COL.ink[1], AT.COL.ink[2], AT.COL.ink[3])
    function box.Fill()
        if not box:HasFocus() then AT.BoxText(box, tostring(get() or "")) end
    end
    box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
    box:SetScript("OnEscapePressed", function()
        AT.BoxText(box, tostring(get() or ""))
        box:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(AT.COL.focus[1], AT.COL.focus[2], AT.COL.focus[3], 1) end)
    box:SetScript("OnEditFocusLost", function()
        box:SetBackdropBorderColor(TGO.CARD.edge[1], TGO.CARD.edge[2], TGO.CARD.edge[3], 1)
        local s = box:GetText() or ""
        set(s ~= "" and tonumber(s) or nil)
        box.Fill()
    end)
    AT.Tooltip(box, title, body)
    return box
end

local function Words(parent, text, size)
    local AT = NS.AT
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size or 11, "")
    fs:SetText(AT.Tr(text))
    fs:SetWordWrap(false)
    return fs
end

-- The Goes on choices for an entry: when it may go on (a passive one has no cooldown to wait for, and only an item
-- with a biome bonus has a biome).
function TGO.GoItems(id)
    local Tr = NS.AT.Tr
    local out = {}
    if TG().UseOf(id) ~= false then
        out[#out + 1] = { value = "ready", text = Tr("When it is ready") }
        out[#out + 1] = { value = "early", text = Tr("Before it is ready") }
    end
    out[#out + 1] = { value = "always", text = Tr("Any time") }
    if TG().BiomeOf(id) then out[#out + 1] = { value = "biome", text = Tr("In its biome") } end
    out[#out + 1] = { value = "key", text = Tr("On its key") }
    out[#out + 1] = { value = "click", text = Tr("Only on a click") }
    return out
end

-- An And line's kinds, in short words ("And" stands before them): places, Whiles, Class and Talents.
function TGO.KindWord(k)
    local Tr = NS.AT.Tr
    if k == "dungeon" then return Tr("Dungeon") end
    if k == "raidInstance" then return Tr("Raid") end
    if k == "battleground" then return Tr("Battleground") end
    if k == "arena" then return Tr("Arena") end
    if k == "encounter" then return Tr("Boss fight") end
    if k == "place" then return Tr("Location") end
    if k == "biome" then return Tr("Biome") end
    if k == "mounted" then return Tr("Mounted") end
    if k == "flying" then return Tr("Flying") end
    if k == "swimming" then return Tr("Swimming") end
    if k == "resting" then return Tr("Resting") end
    if k == "instance" then return Tr("Instance") end
    if k == "openWorld" then return Tr("Open world") end
    if k == "class" then return Tr("Class") end
    if k == "talents" then return Tr("Talents") end
    if k == "spec" then return Tr("Spec") end
    return k
end

function TGO.KindItems()
    local out = {}
    local t = TG()
    for _, k in ipairs(t and t.AND_KINDS or {}) do out[#out + 1] = { value = k, text = TGO.KindWord(k), raw = true } end
    return out
end

-- The Where menu of an In a dungeon / In a raid instance line, a tick list: Any (no picks), then each one the game
-- lists (its own words) and any picked one it no longer lists.
function TGO.WhichItems(l)
    local Tr = NS.AT.Tr
    local t = TG()
    local raid = t.WHICH[l.k]
    local on = {}
    for k, pid in ipairs(type(l.pids) == "table" and l.pids or {}) do on[pid] = (l.pnames and l.pnames[k]) or tostring(pid) end
    local out = { { value = "any", text = Tr("Any"), check = next(on) == nil } }
    for _, p in ipairs(t.PlaceList()) do
        if p.raid == raid then
            out[#out + 1] = { value = "pid:" .. p.pid, text = p.pname, raw = true, check = on[p.pid] ~= nil }
            on[p.pid] = nil
        end
    end
    for pid, name in pairs(on) do out[#out + 1] = { value = "pid:" .. pid, text = name, raw = true, check = true } end
    return out
end

-- A Biome line's tick list: Any, then every biome.
function TGO.BiomeItems(l)
    local Tr = NS.AT.Tr
    local set = l.biomes or {}
    local out = { { value = "any", text = Tr("Any"), check = next(set) == nil } }
    for _, b in ipairs(TG().BIOMES) do
        out[#out + 1] = { value = b.key, text = Tr(b.word), raw = true, check = set[b.key] == true }
    end
    return out
end

-- The field's own words: Any, the one biome, or how many.
function TGO.BiomeWord(l)
    local Tr = NS.AT.Tr
    local n = 0
    for _ in pairs(l.biomes or {}) do n = n + 1 end
    if n > 1 then return Tr("%d biomes"):format(n) end
    return TG().BiomeWords(l.biomes) or Tr("Any")
end

-- A Class line's tick list: Any class, then every class in its own colour (the game's names).
function TGO.ClassItems(l)
    local Tr = NS.AT.Tr
    local set = l.classes or {}
    local out = { { value = "any", text = Tr("Any"), check = next(set) == nil } }
    for _, c in ipairs(NS.Store.ClassSpecMatrix()) do
        local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.tag]
        local text = (col and col.colorStr) and ("|c" .. col.colorStr .. c.name .. "|r") or c.name
        out[#out + 1] = { value = c.tag, text = text, raw = true, check = set[c.tag] == true }
    end
    return out
end

function TGO.ClassWord(l)
    local Tr = NS.AT.Tr
    local tags = {}
    for tag in pairs(l.classes or {}) do tags[#tags + 1] = tag end
    if #tags == 0 then return Tr("Any") end
    if #tags > 1 then return Tr("%d classes"):format(#tags) end
    for _, c in ipairs(NS.Store.ClassSpecMatrix()) do
        if c.tag == tags[1] then
            local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.tag]
            return (col and col.colorStr) and ("|c" .. col.colorStr .. c.name .. "|r") or c.name
        end
    end
    return tags[1]
end

-- A Spec line's tick list (retail): Any, then your class's specs, then any picked spec of another class.
function TGO.SpecItems(l)
    local Tr = NS.AT.Tr
    local set = l.specs or {}
    local out = { { value = "any", text = Tr("Any"), check = next(set) == nil } }
    local _, mine = UnitClass("player")
    local left = {}
    for id in pairs(set) do left[id] = true end
    for _, c in ipairs(NS.Store.ClassSpecMatrix()) do
        for _, sp in ipairs(c.specs or {}) do
            if c.tag == mine or set[sp.id] then
                out[#out + 1] = { value = sp.id, text = sp.name, raw = true, check = set[sp.id] == true }
                left[sp.id] = nil
            end
        end
    end
    for id in pairs(left) do out[#out + 1] = { value = id, text = tostring(id), raw = true, check = true } end
    return out
end

function TGO.SpecWord(l)
    local Tr = NS.AT.Tr
    local ids = {}
    for id in pairs(l.specs or {}) do ids[#ids + 1] = id end
    if #ids == 0 then return Tr("Any") end
    if #ids > 1 then return Tr("%d specs"):format(#ids) end
    for _, c in ipairs(NS.Store.ClassSpecMatrix()) do
        for _, sp in ipairs(c.specs or {}) do
            if sp.id == ids[1] then return sp.name end
        end
    end
    return tostring(ids[1])
end

-- A Talents line in words: "Any", the one talent ("Not ..." when excluded), or "3 talents (all of)".
function TGO.TalentWord(l)
    local Tr = NS.AT.Tr
    local n, one, oneNot = 0, nil, false
    for node in pairs(l.talents or {}) do n, one = n + 1, node end
    for node in pairs(l.talentsNot or {}) do n, one, oneNot = n + 1, node, true end
    if n == 0 then return Tr("Any") end
    if n == 1 then
        local nm = (Options.TalentPickName and Options.TalentPickName(one, l.talentEntry and l.talentEntry[one])) or tostring(one)
        return oneNot and Tr("Not %s"):format(nm) or nm
    end
    if l.talentMode == "any" then return Tr("%d talents (any of)"):format(n) end
    return Tr("%d talents (all of)"):format(n)
end

-- A key button as wide as its words (at least minW), never past maxW.
function TGO.FitKey(b, text, minW, maxW)
    b.fs:SetText(text or "")
    local tw = b.fs:GetStringWidth() or 0
    b:SetWidth(math.min(maxW, math.max(minW, math.ceil(tw) + 16)))
end

-- Waits for the next key press (with its modifiers) and gives it to done; Escape clears it.
function TGO.CatchKey(b, done)
    b:EnableKeyboard(true)
    if b.SetPropagateKeyboardInput then b:SetPropagateKeyboardInput(false) end
    b:SetScript("OnKeyDown", function(self, key)
        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then return end
        self:EnableKeyboard(false)
        self:SetScript("OnKeyDown", nil)
        if key == "ESCAPE" then return done(nil) end
        local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
        done(mods .. key)
    end)
end

-- A line label: 20 high, its line's fields centred on it, placed by the card's sync.
local function Label(card, text, col)
    local fs = Words(card, text)
    fs:SetHeight(20)
    fs:SetJustifyV("MIDDLE")
    fs:SetTextColor(col[1], col[2], col[3])
    return fs
end

-- One And line's widgets: the label, its kind, its field (Which list, place box + Here, class list or Talents) and
-- its x. j: the line's place on the card.
local function AndLine(card, win, A, i, j, E, Redo)
    local AT = NS.AT
    local Tr = AT.Tr
    local green = TGO.TAG.worn[1]
    local function L()
        local e = E()
        return e and e.ands and e.ands[j]
    end
    local w = { label = Label(card, "And", green) }
    w.kind = AT.MakeDropdown(win, card, TGO.KIND_W, TGO.KindItems, function()
        local l = L()
        return l and l.k or ""
    end, function(v)
        A.tg("AndKind", i, j, v)
        Redo()
    end)
    w.kind:SetPoint("LEFT", w.label, "LEFT", TGO.LINE_X, 0)
    AT.Tooltip(w.kind, "And", "Must hold too. A place or a While moves the card to the top.")
    w.which = AT.MakeDropdown(win, card, TGO.KIND_W, function()
        local l = L()
        return l and TGO.WhichItems(l) or {}
    end, function()
        local l = L()
        if not l then return "" end
        return TG().WhichWords(l) or Tr("Any")
    end, function(v)
        local l = L()
        local pid = type(v) == "string" and tonumber(v:match("^pid:(%d+)$"))
        local pname
        for _, p in ipairs(pid and TG().PlaceList() or {}) do
            if p.pid == pid then pname = p.pname end
        end
        for k, x in ipairs((pid and l and l.pids) or {}) do
            if x == pid then pname = pname or l.pnames[k] end
        end
        A.tg("AndWhich", i, j, pid, pname)
        Redo()
    end)
    w.which:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    AT.Tooltip(w.which, "Where", "Any one, or tick the ones it goes on in.")
    w.class = AT.MakeDropdown(win, card, TGO.KIND_W, function()
        local l = L()
        return l and TGO.ClassItems(l) or {}
    end, function()
        local l = L()
        return l and TGO.ClassWord(l) or ""
    end, function(v)
        A.tg("AndClass", i, j, v ~= "any" and v or nil)
        Redo()
    end)
    w.class:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    AT.Tooltip(w.class, "Class", "Any class, or tick the ones it goes on for.")
    w.biome = AT.MakeDropdown(win, card, TGO.KIND_W, function()
        local l = L()
        return l and TGO.BiomeItems(l) or {}
    end, function()
        local l = L()
        return l and TGO.BiomeWord(l) or ""
    end, function(v)
        A.tg("AndBiome", i, j, v ~= "any" and v or nil)
        Redo()
    end)
    w.biome:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    AT.Tooltip(w.biome, "Biome", "Tick the biomes it goes on in, as item bonuses name them.")
    w.spec = AT.MakeDropdown(win, card, TGO.KIND_W, function()
        local l = L()
        return l and TGO.SpecItems(l) or {}
    end, function()
        local l = L()
        return l and TGO.SpecWord(l) or ""
    end, function(v)
        A.tg("AndSpec", i, j, v ~= "any" and v or nil)
        Redo()
    end)
    w.spec:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    AT.Tooltip(w.spec, "Spec", "Any spec, or tick the ones it goes on in.")
    w.talents = AT.MakeSmallButton(card, "", TGO.KIND_W)
    w.talents:SetHeight(20)
    w.talents:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    w.talents:SetScript("OnClick", function()
        local t = A.tg("AndTalents", i, j)
        if t and Options.OpenTalentPicker then Options.OpenTalentPicker(function() return t end) end
    end)
    AT.Tooltip(w.talents, "Talents", "Opens your talent tree: click a talent to need it, again for must not have it.")
    w.pbox = CreateFrame("EditBox", nil, card, "BackdropTemplate")
    w.pbox:SetSize(TGO.KIND_W, 20)
    AT.Skin(w.pbox, AT.COL.well, TGO.CARD.edge)
    w.pbox:SetFont(AT.FONT, 11, "")
    w.pbox:SetTextInsets(5, 5, 0, 0)
    w.pbox:SetMaxLetters(60)
    w.pbox:SetAutoFocus(false)
    w.pbox:SetTextColor(AT.COL.ink[1], AT.COL.ink[2], AT.COL.ink[3])
    w.pbox:SetPoint("LEFT", w.kind, "RIGHT", 4, 0)
    w.pbox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    w.pbox:SetScript("OnEscapePressed", function(self)
        local l = L()
        AT.BoxText(self, l and l.pname or "")
        self._cancel = true
        self:ClearFocus()
    end)
    w.pbox:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(AT.COL.focus[1], AT.COL.focus[2], AT.COL.focus[3], 1) end)
    w.pbox:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(TGO.CARD.edge[1], TGO.CARD.edge[2], TGO.CARD.edge[3], 1)
        if self._cancel then self._cancel = nil return end
        A.tg("AndPlaceName", i, j, self:GetText() or "")
        Redo()
    end)
    AT.Tooltip(w.pbox, "In a place", "A zone, city, area or instance, typed as the game names it.")
    w.here = AT.MakeSmallButton(card, "Here", TGO.HERE_W)
    w.here:SetHeight(20)
    w.here:SetPoint("LEFT", w.pbox, "RIGHT", 4, 0)
    w.here:SetScript("OnClick", function()
        A.tg("AndPlace", i, j, nil)
        Redo()
    end)
    AT.Tooltip(w.here, "Here", "Takes the zone or instance you stand in now.")
    local K = Options.EffectsTab and Options.EffectsTab.Kit
    w.drop = (K and K.RedX) and K.RedX(card, 18) or AT.MakeDangerButton(card, "x", 18)
    w.drop:SetSize(18, 18)
    w.drop:SetScript("OnClick", function()
        A.tg("AndDrop", i, j)
        Redo()
    end)
    AT.Tooltip(w.drop, "Remove", "Takes this And off the card.")
    -- shows the line at row n (0: hidden), its field as wide as the card leaves room for
    function w.Place(n, cw)
        local l = L()
        local on = n > 0 and l ~= nil
        for _, f in ipairs({ w.label, w.kind, w.which, w.class, w.biome, w.spec, w.talents, w.pbox, w.here, w.drop }) do f:SetShown(on) end
        if not on then return end
        w.label:ClearAllPoints()
        w.label:SetPoint("TOPLEFT", 10, -(TGO.LINE_Y + n * TGO.LINE_H))
        w.drop:ClearAllPoints()
        w.drop:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -(TGO.LINE_Y + n * TGO.LINE_H) - 1)
        local fw = math.max(40, cw - 10 - TGO.LINE_X - TGO.KIND_W - 4 - 4 - 18 - 8)
        local which, place = TG().WHICH[l.k] ~= nil, l.k == "place"
        w.which:SetShown(which)
        w.class:SetShown(l.k == "class")
        w.biome:SetShown(l.k == "biome")
        w.spec:SetShown(l.k == "spec")
        w.talents:SetShown(l.k == "talents")
        w.pbox:SetShown(place)
        w.here:SetShown(place)
        w.kind.Refresh()
        w.which:SetWidth(fw)
        w.class:SetWidth(fw)
        w.biome:SetWidth(fw)
        w.spec:SetWidth(fw)
        w.talents:SetWidth(fw)
        w.pbox:SetWidth(fw - 4 - TGO.HERE_W)
        if which then w.which.Refresh() end
        if l.k == "class" then w.class.Refresh() end
        if l.k == "biome" then w.biome.Refresh() end
        if l.k == "spec" then w.spec.Refresh() end
        if l.k == "talents" then w.talents.fs:SetText(TGO.TalentWord(l)) end
        if place and not w.pbox:HasFocus() then AT.BoxText(w.pbox, l.pname or "") end
    end
    return w
end

-- One card of a sequence: its place, picture, name with its tags, arrows, and its lines: Goes on (+ And), Key, the
-- And lines and, for a use trinket, how long it stays after use.
local function Card(pg, win, vis, A, i)
    local AT = NS.AT
    local Tr = AT.Tr
    local function E() return A.list()[i] end
    local function Redo() AT.LayoutPage(pg) end
    local row = AT.AddRow(pg, TGO.CARD_H2 + (TGO.AND_ROWS + 2) * TGO.LINE_H, function() return vis() and A.on() and E() ~= nil end)
    -- the card's own height, set at each sync: a passive card is shorter than the row it was built in
    local card = CreateFrame("Frame", nil, row, "BackdropTemplate")
    card:SetPoint("TOPLEFT", 8, -4)
    card:SetPoint("TOPRIGHT", -8, -4)
    card:SetHeight(TGO.CARD_H - 8)
    row._card = card
    AT.Skin(card, TGO.CARD.fill, TGO.CARD.edge)
    card.accent = card:CreateTexture(nil, "OVERLAY")
    card.accent:SetPoint("TOPLEFT", 0, 0)
    card.accent:SetPoint("BOTTOMLEFT", 0, 0)
    card.accent:SetWidth(3)
    card.accent:SetColorTexture(1, 1, 1, 1)
    local K = Options.EffectsTab and Options.EffectsTab.Kit
    local rm = (K and K.RedX) and K.RedX(card, 18) or AT.MakeDangerButton(card, "x", 18)
    rm:SetSize(18, 18)
    rm:SetPoint("TOPLEFT", 8, -11)
    rm:SetScript("OnClick", function()
        A.remove(i)
        Redo()
    end)
    AT.Tooltip(rm, "Remove", "Takes it out of this sequence.")
    local num = Words(card, "", 12)
    num:SetPoint("TOPLEFT", 30, -14)
    num:SetWidth(14)
    num:SetJustifyH("CENTER")
    num:SetText(tostring(i))
    num:SetTextColor(AT.COL.ink[1], AT.COL.ink[2], AT.COL.ink[3])
    local pic = Pic(card, 28)
    pic:SetPoint("TOPLEFT", 48, -6)
    local function Arrow(dir)
        local b = AT.MakeSmallButton(card, "", 20)
        b:SetHeight(20)
        local ch = AT.MakeChevron(b)
        ch:SetPoint("CENTER")
        ch:SetDir(dir)
        b:SetScript("OnClick", function()
            A.move(i, dir == "up" and -1 or 1)
            Redo()
        end)
        return b
    end
    local down = Arrow("down")
    down:SetPoint("TOPRIGHT", -6, -8)
    local up = Arrow("up")
    up:SetPoint("RIGHT", down, "LEFT", -4, 0)
    -- a copy of this card right under it: the same trinket with its own rules
    local copy = AT.MakeSmallButton(card, "Copy", 46)
    copy:SetHeight(20)
    copy:SetPoint("RIGHT", up, "LEFT", -6, 0)
    copy:SetScript("OnClick", function()
        A.copy(i)
        Redo()
    end)
    AT.Tooltip(copy, "Copy", "The same trinket again, right under it, with its own Goes on and place in the order.")
    local name = card:CreateFontString(nil, "OVERLAY")
    name:SetFont(AT.FONT, 12, "")
    name:SetPoint("TOPLEFT", 84, -7)
    name:SetPoint("TOPRIGHT", copy, "TOPLEFT", -8, 1)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row._name = name
    local role, state = TGO.Tag(card), TGO.Tag(card)
    role:SetPoint("TOPLEFT", 84, -23)
    state:SetPoint("LEFT", role, "RIGHT", 4, 0)
    local green = TGO.TAG.worn[1]
    -- Goes on [when] [seconds] ............ [+ And]
    local goes = Label(card, "Goes on", green)
    goes:SetPoint("TOPLEFT", 10, -TGO.LINE_Y)
    local dd = AT.MakeDropdown(win, card, TGO.GO_W, function()
        local e = E()
        return e and TGO.GoItems(e.id) or {}
    end, function()
        local e = E()
        return e and e.on or ""
    end, function(v)
        A.go(i, v)
        Redo()
    end)
    dd:SetPoint("LEFT", goes, "LEFT", TGO.LINE_X, 0)
    AT.Tooltip(dd, "Goes on", "The slot wears the first trinket of its sequence that can go on. + And adds what must hold too.")
    local early = Secs(card, function() local e = E() return e and e.n end, function(n) A.set(i, "n", n) Redo() end,
        "Before it is ready", "Seconds left on its cooldown when it goes on. Putting one on locks it for 30 s, so 30 loses nothing.")
    early:SetPoint("LEFT", dd, "RIGHT", 4, 0)
    local earlyS = Words(card, "s")
    earlyS:SetPoint("LEFT", early, "RIGHT", 3, 0)
    earlyS:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
    local addAnd = AT.MakeGoButton(card, "+ And", TGO.ADD_W)
    addAnd:SetHeight(20)
    addAnd:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -TGO.LINE_Y)
    addAnd:SetScript("OnClick", function()
        A.tg("AndAdd", i, "dungeon")
        Redo()
    end)
    AT.Tooltip(addAnd, "+ And", "Adds a condition that must hold too: a place, a While, a class or talents.")
    -- Key [the key] on a card that goes on by its key
    local keyL = Label(card, "Key", green)
    local key = AT.MakeSmallButton(card, "", 76)
    key:SetHeight(20)
    key:SetPoint("LEFT", keyL, "LEFT", TGO.LINE_X, 0)
    key:SetScript("OnClick", function(self)
        self.fs:SetText(Tr("Press a key"))
        TGO.CatchKey(self, function(k)
            A.set(i, "key", k or "")
            Redo()
        end)
    end)
    AT.Tooltip(key, "On its key", "Press its key to put it on, again to take it off. In combat it waits for combat to end.")
    local lines = {}
    for j = 1, TGO.AND_ROWS do lines[j] = AndLine(card, win, A, i, j, E, Redo) end
    local stays = Label(card, "Stays", TGO.TAG.next[1])
    stays:SetPoint("BOTTOMLEFT", 10, 8)
    local stay = Secs(card, function() local e = E() return e and e.stay end, function(n) A.set(i, "stay", n) Redo() end,
        "Stays", "Seconds it stays on after you use it, counted from the use. 0: off right away.")
    stay:SetPoint("LEFT", stays, "LEFT", TGO.LINE_X, 0)
    local after = Words(card, "s after use")
    after:SetPoint("LEFT", stay, "RIGHT", 4, 0)
    after:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
    row._parts = { rm = rm, pic = pic, copy = copy, up = up, down = down, role = role, state = state, dd = dd, early = early,
        addAnd = addAnd, key = key, stay = stay }
    for j, w in ipairs(lines) do
        for _, f in ipairs({ "kind", "which", "class", "biome", "spec", "talents", "pbox", "here", "drop" }) do row._parts["and" .. j .. f] = w[f] end
    end
    row._lines = lines
    row._sync = function()
        local e = E()
        if not e then return end
        local t = TG()
        local use = t.UseOf(e.id) ~= false
        pic:Paint(e.id)
        name:SetText(t.Name(e.id))
        Quality(name, e.id)
        local o, slot = A.owner(), A.slot()
        local gearWord = t.GEAR_WORD[slot]
        role:Set(use and Tr("Use") or Tr(gearWord or "Passive"), use and "use" or "passive")
        local words, k = t.Tag(o, slot, e)
        -- the state tag stops short of Copy and the arrows, whatever its words (the narrowest card before a layout)
        local cw = card:GetWidth() or 0
        if cw <= 0 then cw = (row:GetWidth() or 0) - 16 end
        if cw <= 0 then cw = TGO.CARD_MIN end
        state:Set(words, k, math.max(30, cw - TGO.TOP_R - 84 - (role:GetWidth() or 0) - 4))
        -- of copies of the worn trinket, only the one in charge lights up
        local worn = t.Worn(slot) == e.id and t.ActiveOf(o, slot) == i
        local nextUp = not worn and t.NextOf(o, slot) == e.id
        local fill = worn and TGO.CARD.wornFill or TGO.CARD.fill
        local edge = (worn and TGO.CARD.worn) or (nextUp and TGO.CARD.next) or TGO.CARD.edge
        card:SetBackdropColor(fill[1], fill[2], fill[3], 1)
        card:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        card.accent:SetShown(worn or nextUp)
        card.accent:SetVertexColor(edge[1], edge[2], edge[3], 1)
        dd.Refresh()
        early:SetShown(e.on == "early")
        earlyS:SetShown(e.on == "early")
        early.Fill()
        local nAnd = e.ands and #e.ands or 0
        addAnd:SetShown(nAnd < t.AND_MAX)
        -- the lines under Goes on: Key, then the And lines
        local n = 0
        local isKey = e.on == "key"
        keyL:SetShown(isKey)
        key:SetShown(isKey)
        if isKey then
            n = n + 1
            keyL:ClearAllPoints()
            keyL:SetPoint("TOPLEFT", 10, -(TGO.LINE_Y + n * TGO.LINE_H))
            if not key:IsKeyboardEnabled() then
                TGO.FitKey(key, (type(e.key) == "string" and e.key ~= "") and (GetBindingText and GetBindingText(e.key) or e.key) or Tr("Set key"),
                    76, TGO.KEY_MAXW)
            end
        end
        for j, w in ipairs(lines) do
            if j <= nAnd then
                n = n + 1
                w.Place(n, cw)
            else
                w.Place(0, cw)
            end
        end
        -- Stays does nothing on an Any time card (it can always go on), nor on one worn for as long as its biome
        local stayLine = use and e.on ~= "always" and e.on ~= "biome"
        stays:SetShown(stayLine)
        stay:SetShown(stayLine)
        after:SetShown(stayLine)
        row._h = TGO.CARD_H2 + n * TGO.LINE_H + (stayLine and TGO.LINE_H or 0)
        row:SetHeight(row._h)
        card:SetHeight(row._h - 8)
        stay.Fill()
        up:SetAlpha(i > 1 and 1 or 0.35)
        down:SetAlpha(i < #A.list() and 1 or 0.35)
        TGO.Live(pg)
    end
end

-- One slot's sequence on its page: a header with its x (drop the slot), Swaps on its own and what it wears, a
-- caption, the cards top to bottom, and the pick list to add one. A: the slot's reads and writes.
local function Sequence(pg, win, vis, A, side)
    local AT = NS.AT
    local Tr = AT.Tr
    local function Redo() AT.LayoutPage(pg) end
    AT.Section(pg, A.title(), { visibleFn = function() return vis() and A.on() end, side = side })
    local sec = pg._curSection
    local head = sec.band
    if not head then
        local hr = AT.AddRow(pg, 24, vis)
        head = hr
    end
    local K = Options.EffectsTab and Options.EffectsTab.Kit
    local drop = (K and K.RedX) and K.RedX(head, 16) or AT.MakeDangerButton(head, "x", 16)
    drop:SetSize(16, 16)
    drop:SetPoint("LEFT", 6, 0)
    drop:SetScript("OnClick", function()
        A.setOn(false)
        Redo()
    end)
    AT.Tooltip(drop, "Remove this slot", "The group stops showing and swapping it. + Use brings it back.")
    local title = Words(head, A.title(), 12)
    title:SetTextColor(AT.COL.title[1], AT.COL.title[2], AT.COL.title[3])
    title:SetPoint("LEFT", 28, 0)
    if sec.title then sec.title:SetAlpha(0) end
    local box = AT.MakeCheckbox(head)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", title, "RIGHT", 12, 0)
    local boxW = Words(head, "Swaps on its own")
    boxW:SetPoint("LEFT", box, "RIGHT", 6, 0)
    boxW:SetTextColor(AT.COL.ink[1], AT.COL.ink[2], AT.COL.ink[3])
    box:SetScript("OnClick", function()
        A.setAuto(not A.auto())
        Redo()
    end)
    AT.Tooltip(box, "Swaps on its own", "Out of combat only: the game allows no trinket swap in combat. Off: only your clicks swap.")
    local wear = Words(head, "")
    wear:SetPoint("RIGHT", -10, 0)
    wear:SetPoint("LEFT", boxW, "RIGHT", 10, 0)
    wear:SetJustifyH("RIGHT")
    wear:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])

    local cap = AT.AddRow(pg, 22, function() return vis() and A.on() end)
    local capFs = Words(cap, "", 10)
    capFs:SetPoint("BOTTOMLEFT", 12, 3)
    capFs:SetTextColor(AT.COL.faint[1], AT.COL.faint[2], AT.COL.faint[3])
    cap._sync = function()
        local on = A.on()
        drop:SetShown(on and A.canDrop())
        title:SetPoint("LEFT", (on and A.canDrop()) and 28 or 10, 0)
        title:SetText(Tr(A.title()))
        box:SetShown(on)
        boxW:SetShown(on)
        box:SetOn(A.auto())
        wear:SetShown(on)
        local cur = TG().Worn(A.slot())
        -- "Wearing X" while it fits, else the name alone
        wear:SetText(cur and Tr("Wearing %s"):format(TG().Name(cur)) or Tr("Empty"))
        local room = wear:GetWidth() or 0
        local tw = (wear.GetUnboundedStringWidth and wear:GetUnboundedStringWidth()) or wear:GetStringWidth() or 0
        if cur and room > 0 and tw > room then wear:SetText(TG().Name(cur)) end
        capFs:SetText(TGO.Caps(A.auto() and Tr("The first one that can go on is worn") or Tr("Swaps only when you click an icon")))
    end
    for i = 1, TGO.CARDS do Card(pg, win, vis, A, i) end
    AT.RowDesc(pg, "No trinkets yet: pick what this slot swaps below.", 30, function()
        return vis() and A.on() and #A.list() == 0 and not A.gear()
    end)
    AT.RowDesc(pg, "Nothing yet: pick what this slot swaps below.", 30, function()
        return vis() and A.on() and #A.list() == 0 and A.gear()
    end)

    local add = AT.AddRow(pg, 28, function() return vis() and A.on() end)
    local key = A.key
    local function Pick()
        local cur = TGO.addPick[key]
        for _, id in ipairs(A.cands()) do
            if id == cur then return cur end
        end
        return nil
    end
    local pick = AT.MakeDropdown(win, add, TGO.PICK_W, function()
        local out = {}
        local use, pas = {}, {}
        for _, id in ipairs(A.cands()) do
            if TG().UseOf(id) == false then pas[#pas + 1] = id else use[#use + 1] = id end
        end
        local function Group(list, head2)
            if #list == 0 then return end
            out[#out + 1] = { value = "head:" .. head2, text = "|cff7b8ca5" .. TGO.Caps(Tr(head2)) .. "|r" }
            for _, id in ipairs(list) do out[#out + 1] = { value = id, text = TGO.PickText(id) } end
        end
        if A.gear() then
            -- one list: what fits this slot, worn or in the bags
            for _, id in ipairs(A.cands()) do out[#out + 1] = { value = id, text = TGO.PickText(id) } end
        else
            Group(use, "Use trinkets")
            Group(pas, "Passive trinkets")
        end
        if #out == 0 then out[1] = { value = 0, text = Tr("Nothing to add") } end
        return out
    end, function()
        local p = Pick()
        return p or Tr(A.gear() and "Pick an item you carry" or "Pick a trinket you carry")
    end, function(v)
        if type(v) == "number" and v > 0 then TGO.addPick[key] = v end
    end)
    local addB = AT.AddRow(pg, 30, function() return vis() and A.on() end)
    local go = AT.MakeGoButton(addB, "+ Add", 60)
    go:SetScript("OnClick", function()
        local id = Pick()
        if id then
            A.add(id, false)
            TGO.addPick[key] = nil
        end
        Redo()
    end)
    AT.Tooltip(go, "+ Add", "A use trinket goes above the first Any time one; a passive one at the end.")
    local gw = AT.MakeGoButton(addB, "+ Add a While", 104)
    gw:SetPoint("RIGHT", -10, 0)
    go:SetPoint("RIGHT", gw, "LEFT", -6, 0)
    pick:SetPoint("LEFT", 10, 0)
    pick:SetPoint("RIGHT", -10, 0)
    gw:SetScript("OnClick", function()
        local id = Pick()
        if id then
            A.add(id, true)
            TGO.addPick[key] = nil
        end
        Redo()
    end)
    AT.Tooltip(gw, "+ Add a While", "At the top: worn while a condition holds, like Carrot on a Stick while mounted.")
    add._sync = function() pick.Refresh() end
    addB._sync = function()
        local full = #A.list() >= TG().SEQ_MAX
        go:SetEnabled(Pick() ~= nil and not full)
        gw:SetEnabled(Pick() ~= nil and not full)
    end

    return sec
end

-- While the Swapping page shows, its tags count down: one layout a second, gone when the page hides.
function TGO.Live(pg)
    if TGO.ticker then return end
    TGO.ticker = C_Timer.NewTicker(1, function()
        if not (pg:IsVisible() and TG() and TG().armed) then
            TGO.ticker:Cancel()
            TGO.ticker = nil
            return
        end
        NS.AT.LayoutPage(pg)
        if Options.RefreshGroupStrip then Options.RefreshGroupStrip() end
    end)
end

-- A Trinket Group slot's reads and writes for its sequence.
-- slot: "slot13" / "slot14", or a function giving the slot now (an icon of the group: its slot, or the slot whose
-- sequence holds its trinket); member: drawn on that icon's own page (no x to drop the slot there).
local function GroupSlot(G, slot, member, def)
    local A = { key = member and "member" or slot }
    def = def or "slot13"
    local function S() if type(slot) == "function" then return slot() end return slot end
    local function Word(s) return TGO.WORD[s] or (s and TG() and TG().WORD[s]) or "" end
    function A.title() return Word(S() or def) end
    function A.slot() return S() or def end
    -- a gear slot (not a trinket slot)
    function A.gear() local s, t = S(), TG() return s ~= nil and t ~= nil and t.GEAR_WORD[s] ~= nil end
    function A.owner() return G() end
    function A.list() local g, s = G(), S() return (g and s) and TG().Seq(g, s) or {} end
    function A.on() local g, s = G(), S() return g ~= nil and s ~= nil and TG().SlotOn(g, s) end
    function A.canDrop()
        local g, s = G(), S()
        if member or not (g and s) then return false end
        -- a gear slot can always go; one trinket slot stays
        return A.gear() or TG().SlotOn(g, TG().OTHER[s])
    end
    function A.setOn(v) local g, s = G(), S() if g and s then TG().SetSlotOn(g, s, v) end end
    function A.auto() local g, s = G(), S() return g ~= nil and s ~= nil and TG().SlotAuto(g, s) end
    function A.setAuto(v) local g, s = G(), S() if g and s then TG().SetSlotAuto(g, s, v) end end
    function A.remove(i) local g, s = G(), S() if g and s then TG().SeqRemove(g, s, i) end end
    function A.move(i, d) local g, s = G(), S() if g and s then TG().SeqMove(g, s, i, d) end end
    function A.set(i, f, v) local g, s = G(), S() if g and s then TG().SeqSet(g, s, i, f, v) end end
    function A.go(i, v) local g, s = G(), S() if g and s then TG().SeqGo(g, s, i, v) end end
    -- any of the runtime's sequence writers on this slot: A.tg("AndAdd", i, kind)
    function A.tg(f, ...) local g, s = G(), S() if g and s then return TG()[f](g, s, ...) end end
    function A.copy(i) local g, s = G(), S() if g and s then TG().SeqCopy(g, s, i) end end
    function A.add(id, asWhile) local g, s = G(), S() if g and s then TG().SeqAdd(g, s, id, asWhile) end end
    -- what the player carries, not in this slot's sequence yet (the paired slot's items too)
    function A.cands()
        local g = G()
        if not g then return {} end
        local out, skip = {}, {}
        for _, e in ipairs(TG().Seq(g, S())) do skip[e.id] = true end
        local src = A.gear() and TG().OwnedFor(S()) or TGO.List(g)
        for _, e in ipairs(src) do
            if not skip[e.id] then
                skip[e.id] = true
                out[#out + 1] = e.id
            end
        end
        return TGO.UseFirst(out)
    end
    return A
end

-- A Smart Trinket's reads and writes for its one sequence.
local function SmartSlot(R)
    local A = { key = "smart" }
    local function sm() local r = R() return r and r.smart end
    function A.slot() local s = sm() return s and s.slot or "slot13" end
    function A.title() return TGO.WORD[A.slot()] end
    function A.owner() return R() end
    function A.list() local r = R() return r and TG().SmartSeq(r) or {} end
    function A.on() return R() ~= nil end
    function A.canDrop() return false end
    function A.gear() return false end
    function A.setOn() end
    function A.auto() local s = sm() return s ~= nil and s.auto ~= false end
    function A.setAuto(v) local r = R() if r then TG().SetSlotAuto(r, A.slot(), v) end end
    function A.remove(i) local r = R() if r then TG().SeqRemove(r, A.slot(), i) end end
    function A.move(i, d) local r = R() if r then TG().SeqMove(r, A.slot(), i, d) end end
    function A.set(i, f, v) local r = R() if r then TG().SeqSet(r, A.slot(), i, f, v) end end
    function A.go(i, v) local r = R() if r then TG().SeqGo(r, A.slot(), i, v) end end
    function A.tg(f, ...) local r = R() if r then return TG()[f](r, A.slot(), ...) end end
    function A.copy(i) local r = R() if r then TG().SeqCopy(r, A.slot(), i) end end
    function A.add(id, asWhile) local r = R() if r then TG().SeqAdd(r, A.slot(), id, asWhile) end end
    function A.cands()
        local skip, out = {}, {}
        for _, e in ipairs(A.list()) do skip[e.id] = true end
        -- a gear slot offers what fits it, a trinket slot the trinkets carried
        local sl = A.slot()
        for _, e in ipairs(TG().GEAR_WORD[sl] and TG().OwnedFor(sl) or TGO.List(nil)) do
            if not skip[e.id] then
                skip[e.id] = true
                out[#out + 1] = e.id
            end
        end
        return TGO.UseFirst(out)
    end
    return A
end
TGO.GroupSlot, TGO.SmartSlot = GroupSlot, SmartSlot

-- An icon of a Smart Gear Group: its Swapping tab draws the sequence it belongs to (a worn slot's icon: that slot;
-- a bag trinket: the slot whose sequence holds it), the same cards as the group's Swapping tab.
function TGO.MemberOf(r)
    local g = r and r.type == "icon" and r.groupId and NS.Store.Get(r.groupId)
    if not (g and g.groupKind == "trinket" and (r.kind == "trinket" or r.kind == "item")) then return nil end
    return g
end

function TGO.MemberSlot(r)
    local g = TGO.MemberOf(r)
    if not (g and TG()) then return nil end
    local d = r.driver or {}
    if r.kind == "trinket" then
        local s = tonumber(d.slotID or d.slot)
        local key = s and ("slot" .. s)
        return (key and TG().INV[key]) and key or nil
    end
    return d.itemID and (TG().SeqSlotOf(g, d.itemID)) or nil
end

-- Passive trinkets hidden on screen: each slot icon's own "Only on-use trinkets" (a hidden one keeps its spot); the
-- bag row leaves passive ones out. They stay tracked, so they still swap in.
-- "none", "slots", "bags" or "both"
function TGO.PassivesWhere(g)
    local s, b = TG().SlotPassivesHidden(g), TG().BagPassivesHidden(g)
    if s and b then return "both" end
    if s then return "slots" end
    if b then return "bags" end
    return "none"
end

function TGO.SetPassivesWhere(g, where)
    local m = TG().Members(g)
    local slots = where == "slots" or where == "both"
    for _, slot in ipairs(TG().SLOTS) do
        if m[slot] then NS.Store.SetOverride(m[slot], "trinket", "onlyOnUse", slots) end
    end
    TG().Conf(g).hideBagPassive = (where == "bags" or where == "both") or nil
    NS.Store.Dirty("style")
end

-- Appearance > Layout: the slots and the bag row, and whether passive trinkets show on screen (each slot icon's
-- own "Only on-use trinkets").
local function LayoutRows(pg, G, vis, kit)
    local AT = NS.AT
    local Tr = AT.Tr
    AT.Section(pg, "Layout", { visibleFn = vis })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, vis, TGO.LAYOUT)
    Options.LookBlock("iconGroup", "Appearance", "Layout", "trinketGroup", TGO.LAYOUT, "Layout")
    kit.PushBar(pg, G, "trinketGroup", vis, TGO.LAYOUT)
end

-- The Style cards' width in a column this wide: all three always fit, padding included (a column not measured yet
-- takes the widest card).
function TGO.PickCardW(colW)
    if not colW or colW <= 60 then return TGO.PICK_CARD end
    local w = math.floor((colW - 2 * TGO.PICK_PAD - 2 * TGO.PICK_GAP) / 3)
    return math.max(60, math.min(TGO.PICK_CARD, w))
end

-- Display: how each slot's sequence shows on screen. A Style picker (three pictures), the picked style's own options,
-- and what every style shares.
local function DisplayRows(pg, G, vis, kit)
    local AT = NS.AT
    local Tr = AT.Tr
    AT.Section(pg, "On Screen", { visibleFn = vis, side = "L" })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, vis, TGO.SCREEN)
    Options.LookBlock("iconGroup", "Display", "On Screen", "trinketGroup", TGO.SCREEN)
    -- with nothing on screen the looks below have nothing to draw
    local all = vis
    vis = function()
        local g = all() and G()
        return g ~= nil and g ~= false and not TG().Bare(g)
    end
    local function Style()
        local g = G()
        return g and TG().Style(g) or "bags"
    end
    local function Set(field, v)
        local g = G()
        if not g then return end
        NS.Store.SetOverride(g, "trinketGroup", field, v)
        NS.Store.Dirty("style")
        AT.LayoutPage(pg)
    end
    AT.Section(pg, "Style", { visibleFn = vis, side = "L" })
    local pick = AT.AddRow(pg, 104, vis)
    local cards = {}
    for k, st in ipairs(TGO.STYLES) do
        local c = CreateFrame("Button", nil, pick, "BackdropTemplate")
        c:SetSize(TGO.PICK_CARD, 92)
        AT.Skin(c, AT.COL.box, AT.COL.line2)
        for _, mn in ipairs(TGO.MINI[st[1]]) do
            local t = c:CreateTexture(nil, "ARTWORK")
            t:SetColorTexture(0.353, 0.616, 0.961, 1)
            t:SetSize(mn[3], mn[3])
            t:SetPoint("TOPLEFT", c, "TOP", -38 + mn[1], -12 - mn[2])
        end
        local fs = c:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetPoint("BOTTOM", 0, 8)
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(true)
        fs:SetText(Tr(st[2]))
        c:SetScript("OnClick", function() Set("style", st[1]) end)
        cards[k] = { c = c, fs = fs, id = st[1] }
    end
    pick._cards = cards
    pick._sync = function()
        -- the cards share the column: sized from its width on every pass (the first one from the page's, as the
        -- section layout does, before the row has a width of its own)
        local w = pick:GetWidth() or 0
        if w <= 60 then w = ((pg:GetWidth() or 0) - (pg._leadX or 0)) / 2 - 12 end
        local cw = TGO.PickCardW(w)
        for k, x in ipairs(cards) do
            x.c:SetWidth(cw)
            x.c:ClearAllPoints()
            x.c:SetPoint("TOPLEFT", TGO.PICK_PAD + (k - 1) * (cw + TGO.PICK_GAP), -6)
            x.fs:SetWidth(cw - 8)
        end
        local s = Style()
        for _, x in ipairs(cards) do
            local on = x.id == s
            local e = on and AT.COL.arc or AT.COL.line2
            local f = on and AT.COL.sel or AT.COL.box
            x.c:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            x.c:SetBackdropColor(f[1], f[2], f[3], 1)
            local ink = on and AT.COL.ink or AT.COL.dim
            x.fs:SetTextColor(ink[1], ink[2], ink[3])
        end
    end
    local function On(id) return function() return vis() and Style() == id end end
    AT.Section(pg, "Slots and Bag Row", { visibleFn = On("bags"), side = "R" })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, On("bags"), TGO.BAGS)
    Options.LookBlock("iconGroup", "Display", "Slots and Bag Row", "trinketGroup", TGO.BAGS)
    local prow = AT.RowDropdown(pg, kit.win, "Hide passive trinkets", function()
        local g = G()
        return g and TGO.PassivesWhere(g) or "none"
    end, function(v)
        local g = G()
        if g then TGO.SetPassivesWhere(g, v) end
        AT.LayoutPage(pg)
    end, function()
        return { { value = "none", text = Tr("Nowhere") }, { value = "slots", text = Tr("In the slots") },
            { value = "bags", text = Tr("In the bags") }, { value = "both", text = Tr("Both") } }
    end, On("bags"))
    AT.Tooltip(prow, "Hide passive trinkets", "Hidden ones stay tracked, so they still swap in. A hidden slot keeps its spot.")
    AT.Section(pg, "Next in the Corner", { visibleFn = On("corner"), side = "R" })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, On("corner"), TGO.CORNER)
    Options.LookBlock("iconGroup", "Display", "Next in the Corner", "trinketGroup", TGO.CORNER)
    AT.Section(pg, "Sequence Row", { visibleFn = On("row"), side = "R" })
    -- the way it grows, offered for the way the slots run
    local grow = AT.RowDropdown(pg, kit.win, "Grows", function()
        local g = G()
        local d = g and NS.Store.Resolve(g, "trinketGroup", "rowDir") or "out"
        local slotsDown = g and NS.Store.Resolve(g, "trinketGroup", "dir") == "down"
        local ok = slotsDown and (d == "right" or d == "left") or (not slotsDown and (d == "down" or d == "up"))
        return ok and d or "out"
    end, function(v) Set("rowDir", v) end, function()
        local g = G()
        if g and NS.Store.Resolve(g, "trinketGroup", "dir") == "down" then
            return { { value = "out", text = Tr("Outward") }, { value = "right", text = Tr("To the right") },
                { value = "left", text = Tr("To the left") } }
        end
        return { { value = "out", text = Tr("Outward") }, { value = "down", text = Tr("Down") }, { value = "up", text = Tr("Up") } }
    end, On("row"))
    AT.Tooltip(grow, "Grows", "Outward: away from the other slot.")
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, On("row"), TGO.ROW)
    Options.LookBlock("iconGroup", "Display", "Sequence Row", "trinketGroup", TGO.ROW)
    AT.Section(pg, "Every Style", { visibleFn = vis, side = "R" })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, vis, TGO.EVERY)
    Options.LookBlock("iconGroup", "Display", "Every Style", "trinketGroup", TGO.EVERY)
    AT.Section(pg, "", { visibleFn = all })
    kit.PushBar(pg, G, "trinketGroup", all, TGO.DISPLAY)
end

function Options.TrinketGroupRows(pg, ctx, tabFn, kit)
    local function G()
        local g = ctx()
        return (g and g.groupKind == "trinket" and TG()) and g or nil
    end
    local function OnTab(name)
        return function() return tabFn() == name and G() ~= nil end
    end
    TGO.win = kit.win
    local disp = OnTab("Display")
    NS.AT.RowDesc(pg, "Smart Gear is off: switch it on in Modules to draw this group.", 20, function()
        return disp() and not (TG() and TG().On())
    end)
    Options.BuildYield()
    DisplayRows(pg, G, disp, kit)
    -- the group's own key switches every slot it swaps; each slot's own key is in its folder
    NS.AT.Section(pg, "Every Slot", { visibleFn = disp })
    TGO.KeyRow(pg, disp, function() local g = G() return g and TG().AutoKey(g) end,
        function(k) local g = G() if g then TG().SetAutoKey(g, k) end end, "Press it to switch every slot's swapping on or off. Escape here clears it.")
    Options.BuildYield()
    LayoutRows(pg, G, function() return tabFn() == "Appearance" and G() ~= nil and kit.subFn() == "Layout" end, kit)
end

-- What + Add a slot offers: every slot the group does not swap yet, a trinket slot it dropped too.
function TGO.AddTabs(g)
    local t, out = TG(), {}
    for _, sl in ipairs(t.ALL) do
        if not t.SlotOn(g, sl) then out[#out + 1] = { key = sl, word = TGO.SlotWord(sl), slots = { sl } } end
    end
    return out
end

-- Adds a slot to the group; its folder opens once its icon is made.
function TGO.AddTab(g, key)
    if TG().INV[key] then
        TG().SetSlotOn(g, key, true)
        TGO.openSlot = key
    end
end

-- The green + Add a slot at the right end of the sub-tab strip: a list of the slots to add.
function TGO.AddSlotButton(row)
    if TGO.addSlotBtn then return TGO.addSlotBtn end
    local AT = NS.AT
    local function G() return TGO.subG end
    local b = AT.MakeGoButton(row, "+ Add a slot", 104)
    local list = AT.MakeDropdown(TGO.win or row, row, 150, function()
        local g, out = G(), {}
        for _, tab in ipairs(g and TGO.AddTabs(g) or {}) do out[#out + 1] = { value = tab.key, text = tab.word } end
        if #out == 0 then out[1] = { value = 0, text = "Every slot is added" } end
        return out
    end, function() return nil end, function(v)
        local g = G()
        if g and type(v) == "string" then TGO.AddTab(g, v) end
        if Options.RefreshAll then Options.RefreshAll() end
    end)
    list:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    list:SetAlpha(0)
    list:EnableMouse(false)
    b:SetScript("OnClick", function() list:GetScript("OnClick")(list) end)
    AT.Tooltip(b, "+ Add a slot", "Swap another gear slot by its own list, like a neck for raids and another for dungeons.")
    b._list = list
    TGO.addSlotBtn = b
    return b
end

-- A Smart Trinket's Swapping tab: its sequence on the left, its slot, an item ID to add and its face on the right.
-- The rest of its editor is the item icon's own.
function Options.TrinketMemberRows(pg, ctx, vis, win, bagVis)
    local AT = NS.AT
    local Tr = AT.Tr
    local function G() return TGO.MemberOf(ctx()) end
    local function V() return vis() and G() ~= nil end
    local function Slot() return TGO.MemberSlot(ctx()) end
    Sequence(pg, win, function() return V() and Slot() ~= nil end, GroupSlot(G, Slot, true), "L")
    AT.RowDesc(pg, "Not in a list: add it to a slot's list from the strip above.", 30, function()
        return V() and Slot() == nil
    end)
    -- a slot's folder: the slot's own switches beside its list
    local function TV() return V() and TGO.SlotIconTabs(ctx()) ~= nil end
    AT.Section(pg, "This Slot", { visibleFn = TV, side = "R" })
    local guards = { { "notDead", "Not while dead", "Swaps wait until you are alive again." },
        { "notCasting", "Not while casting", "Swaps wait until your cast ends, so it is never broken." } }
    for _, f in ipairs(guards) do
        AT.RowToggle(pg, f[2], function()
            local sl = Slot()
            if not sl then return false end
            local nd, nc = TG().SlotGuards(sl)
            if f[1] == "notDead" then return nd end
            return nc
        end, function(v)
            local sl = Slot()
            if sl then TG().SetSlotGuard(sl, f[1], v) end
            AT.LayoutPage(pg)
        end, TV, f[3])
    end
    TGO.KeyRow(pg, TV, function() local g, sl = G(), Slot() return g and sl and TG().SlotKey(g, sl) end,
        function(k) local g, sl = G(), Slot() if g and sl then TG().SetSlotKey(g, sl, k) end end,
        "Press it to switch this slot's swapping on or off. Escape here clears it.")
    -- a trinket slot's action button that always uses what the slot wears
    local function BarV()
        local sl = Slot()
        return TV() and (sl == "slot13" or sl == "slot14")
    end
    local bar = AT.AddRow(pg, 28, BarV)
    local barLbl = AT.RowLabel(bar, "Trinket 1 button")
    local bb = AT.MakeSmallButton(bar, "Put on a bar", 110)
    bb:SetHeight(20)
    bb:SetPoint("LEFT", bar._ctrlX, 0)
    bb:SetScript("OnClick", function()
        local sl = Slot()
        TGO.barNote = sl and TGO.BAR_NOTE[TG().PickupMacro(sl)] or nil
        AT.LayoutPage(pg)
    end)
    AT.Tooltip(bb, "Put on a bar", "A button that shows and uses the trinket you wear in this slot, whichever it is.")
    bar._colLabel, bar._colCtrl, bar._barBtn = barLbl, bb, bb
    bar._sync = function()
        local sl = Slot()
        barLbl:SetText(Tr("%s button"):format(Tr(TGO.SlotWord(sl or "slot13"))))
    end
    local barNote = AT.AddRow(pg, 20, function() return BarV() and TGO.barNote ~= nil end)
    barNote._fs = Text(barNote, 10, 340, 11)
    barNote._sync = function()
        barNote._fs:SetText(TGO.barNote and Tr(TGO.barNote) or "")
        Ink(barNote._fs, "wait")
    end
    -- an item by its ID (one in the bank, too) joins this slot's list
    local add = AT.RowInput(pg, "Item ID", function() return TGO.idText or "" end,
        function(v) TGO.idText = v end, TV, nil, "For one in your bank, too", true)
    local go = AT.MakeGoButton(add, "+ Add", 60)
    AT.RowTrail(add, go, 8)
    go:SetScript("OnClick", function()
        local g, sl = G(), Slot()
        if not (g and sl) then return end
        local res, id = TGO.AddToSlot(g, sl, TGO.idText)
        local name = id and TG().Name(id) or ""
        if res == "added" then
            TGO.idNote, TGO.idInk, TGO.idText = Tr("%s added."):format(name), "ready", ""
        elseif res == "already" then
            TGO.idNote, TGO.idInk = Tr("%s is already here."):format(name), "wait"
        elseif res == "full" then
            TGO.idNote, TGO.idInk = Tr("The sequence is full."), "away"
        elseif res == "notFit" then
            TGO.idNote, TGO.idInk = Tr("%s does not go in this slot."):format(name), "away"
        else
            TGO.idNote, TGO.idInk = Tr("Type an item ID."), "away"
        end
        AT.LayoutPage(pg)
    end)
    local note = AT.AddRow(pg, 20, function() return TV() and TGO.idNote ~= nil end)
    note._fs = Text(note, 10, 340)
    note._sync = function()
        note._fs:SetText(TGO.idNote or "")
        Ink(note._fs, TGO.idInk)
    end
    TGO.BagIconRows(pg, ctx, function() return bagVis ~= nil and bagVis() and G() ~= nil and TGO.SlotIconTabs(ctx()) ~= nil end, win)
end

-- A typed item ID into a slot's list: tracked by the group, then added. Returns SeqAdd's answer, "notFit" or "bad".
function TGO.AddToSlot(g, slot, text)
    local t = TG()
    local id = tonumber(text and tostring(text):match("^%s*(%d+)%s*$"))
    if not id or id <= 0 then return "bad" end
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    if loc == nil then
        t.Ask(id)
        return "bad", id
    end
    if not t.Fits(id, slot) then return "notFit", id end
    local res = t.SeqAdd(g, slot, id)
    if res == "added" then t.SetTracked(g, id, true) end
    return res, id
end

-- A slot's Bag Icons tab: its list's items with whether each shows in the bag row (a click on one opens its own
-- icon), and where the bag row shows them.
TGO.BAG_SHOW = { { "always", "Always" }, { "cd", "While on cooldown" }, { "ready", "While ready" }, { "never", "Never" } }
TGO.BAG_SIT = { { "slot", "Over its slot" }, { "above", "Above the slots" }, { "below", "Below the slots" },
    { "left", "Left of the slots" }, { "right", "Right of the slots" } }
function TGO.BagIconRows(pg, ctx, vis, win)
    local AT = NS.AT
    local Tr = AT.Tr
    local function G() return TGO.MemberOf(ctx()) end
    local function List()
        local sl = TGO.MemberSlot(ctx())
        return sl and TG().List(sl) or {}
    end
    AT.Section(pg, "Its List In Your Bags", { visibleFn = vis, side = "L" })
    for i = 1, TG() and TG().SEQ_MAX or 8 do
        local function E() return List()[i] end
        local row = AT.AddRow(pg, 28, function() return vis() and E() ~= nil and E().id ~= nil end)
        local box = AT.MakeCheckbox(row)
        box:SetPoint("LEFT", 10, 0)
        row._box = box
        row._num = Text(row, 36, 14)
        row._art = Art(row, 54)
        local name = CreateFrame("Button", nil, row)
        name:SetPoint("LEFT", 78, 0)
        name:SetSize(170, 20)
        row._name = Text(name, 0, 170)
        row._tag = Text(row, 254, 110, 10)
        box:SetScript("OnClick", function()
            local g, e = G(), E()
            if not (g and e) then return end
            TG().SetBagShown(g, e.id, not TG().BagShown(g, e.id))
            AT.LayoutPage(pg)
        end)
        AT.Tooltip(box, "Show", "Shows it in the bag row while it is in your bags. It stays in the list either way.")
        name:SetScript("OnClick", function()
            local g, e = G(), E()
            local rec = g and e and TG().Members(g).items[e.id]
            if rec then Options.GoTo({ icon = rec, tab = "Tracking" }) end
        end)
        row._sync = function()
            local g, e = G(), E()
            if not (g and e) then return end
            box:SetOn(TG().BagShown(g, e.id))
            row._num:SetText(tostring(i))
            row._art:SetTexture(TG().Art(e.id))
            row._name:SetText(TG().Name(e.id))
            Quality(row._name, e.id)
            local tag, key = TG().Tag(g, TGO.MemberSlot(ctx()), e, true)
            row._tag:SetText(tag or "")
            Ink(row._tag, key == "worn" and "ready" or (key == "bank" and "away" or "wait"))
        end
    end
    AT.RowDesc(pg, "Nothing in its list yet: add items on its Swapping tab.", 20, function() return vis() and #List() == 0 end)
    AT.Section(pg, "Bag Icons", { visibleFn = vis, side = "R" })
    local function Pick(field, choices)
        return function()
            local out = {}
            for _, c in ipairs(choices) do out[#out + 1] = { value = c[1], text = Tr(c[2]) } end
            return out
        end
    end
    local function Get(field) return function() local g = G() return g and NS.Store.Resolve(g, "trinketGroup", field) end end
    local function Set(field)
        return function(v)
            local g = G()
            if g then NS.Store.SetOverride(g, "trinketGroup", field, v) end
            AT.LayoutPage(pg)
        end
    end
    AT.RowDropdown(pg, win, "Show", Get("bagShow"), Set("bagShow"), Pick("bagShow", TGO.BAG_SHOW), vis)
    AT.RowDropdown(pg, win, "Sit", Get("bagPlace"), Set("bagPlace"), Pick("bagPlace", TGO.BAG_SIT), vis)
    AT.RowToggle(pg, "Bag badge", function() local g = G() return g ~= nil and NS.Store.Resolve(g, "trinketGroup", "bagBadge") == true end,
        Set("bagBadge"), vis, "A small bag on each item waiting in your bags.")
end

function Options.SmartTrinketRows(pg, ctx, vis, win, trackVis)
    local AT = NS.AT
    local Tr = AT.Tr
    local function R()
        local r = ctx()
        return (r and r.kind == "item" and type(r.smart) == "table" and TG()) and r or nil
    end
    local function V() return vis() and R() ~= nil end
    local function Redo() AT.LayoutPage(pg) end
    if trackVis then
        GuardRows(pg, R, function() return trackVis() and R() ~= nil end)
        BarRows(pg, function() local r = R() return r and { r.smart.slot or "slot13" } or {} end,
            function() return trackVis() and R() ~= nil end)
    end
    Sequence(pg, win, V, SmartSlot(R), "L")
    AT.Section(pg, "Smart Gear Icon", { visibleFn = V, side = "R" })
    AT.RowDropdown(pg, win, "Gear slot", function() local r = R() return r and r.smart.slot or "slot13" end,
        function(v) local r = R() if r then TG().SmartSet(r, "slot", v) end Redo() end,
        function()
            local items = { { value = "slot13", text = Tr("Trinket 1") }, { value = "slot14", text = Tr("Trinket 2") } }
            local T = TG()
            for _, s in ipairs(T and T.GEAR or {}) do items[#items + 1] = { value = s, text = Tr(T.GEAR_WORD[s]) } end
            return items
        end, V)
    local add = AT.RowInput(pg, "Item ID", function() return TGO.smartText or "" end,
        function(v) TGO.smartText = v end, V, nil, "For one in your bank, too", true)
    local go = AT.MakeGoButton(add, "+ Add", 60)
    AT.RowTrail(add, go, 8)
    go:SetScript("OnClick", function()
        local r = R()
        if not r then return end
        local res, id = TG().SmartAdd(r, TGO.smartText)
        local name = id and TG().Name(id) or ""
        if res == "added" then
            TGO.smartNote, TGO.smartInk, TGO.smartText = Tr("%s added."):format(name), "ready", ""
        elseif res == "already" then
            TGO.smartNote, TGO.smartInk = Tr("%s is already here."):format(name), "wait"
        elseif res == "full" then
            TGO.smartNote, TGO.smartInk = Tr("The sequence is full."), "away"
        elseif res == "notTrinket" then
            TGO.smartNote, TGO.smartInk = Tr("%s is not a trinket."):format(name), "away"
        elseif res == "notFit" then
            TGO.smartNote, TGO.smartInk = Tr("%s does not go in this slot."):format(name), "away"
        else
            TGO.smartNote, TGO.smartInk = Tr("Type an item ID."), "away"
        end
        Redo()
    end)
    local note = AT.AddRow(pg, 20, function() return V() and TGO.smartNote ~= nil end)
    note._fs = Text(note, 10, 300)
    note._sync = function()
        note._fs:SetText(TGO.smartNote or "")
        Ink(note._fs, TGO.smartInk)
    end
    AT.Section(pg, "Face", { visibleFn = V, side = "R" })
    AT.RowToggle(pg, "Corner picture", function() local r = R() return r ~= nil and r.smart.corner ~= false end,
        function(v) local r = R() if r then TG().SmartSet(r, "corner", v == true) end Redo() end, V,
        "While another item is worn, its picture sits in the corner.")
    AT.RowDropdown(pg, win, "Swap animation", function() local r = R() return r and r.smart.anim or "flip" end,
        function(v) local r = R() if r then TG().SmartSet(r, "anim", v) end Redo() end,
        function() return { { value = "flip", text = Tr("Flip") }, { value = "none", text = Tr("None") } } end, V)
end
