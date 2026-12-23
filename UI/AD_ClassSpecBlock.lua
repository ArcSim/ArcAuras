-- AD_ClassSpecBlock: the Load Conditions tab's "Loads for (Class and Spec)" block: a strip of class icons, a line per picked class with its spec icons, and that class's talent tree drawn in place under them.
-- AD_LoadTab's LT.Rows calls CS.Rows; every write goes through NS.Store's class, spec, hero and talent setters.
-- Only saved load rules change here: no secret value is read and no game frame is touched.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local CS = {}
Options.ClassSpec = CS

CS.ICON, CS.GAP = 31, 5
CS.LINE_H, CS.LINE_ICON, CS.NAME_W = 34, 22, 79
CS.CHIP_H, CS.CHIP_ICON = 26, 19
CS.TALENT_W = 96
-- the tree: node size and scale per game (retail's three grids are wider)
CS.NODE, CS.SCALE = 17, 0.36
CS.NODE_F, CS.SCALE_F = 22, 0.53
CS.PAD, CS.HDR, CS.TOP, CS.GUT = 7, 19, 32, 5
CS.PICK_MIN, CS.PICK_ROWS, CS.PICK_H = 150, 10, 21
CS.RED = { 0.95, 0.38, 0.38 }
-- the game's class icons (the same files on retail and WoW Forever)
CS.CLASS_ICON = { WARRIOR = 626008, PALADIN = 626003, HUNTER = 626000, ROGUE = 626005, PRIEST = 626004,
    DEATHKNIGHT = 625998, SHAMAN = 626006, MAGE = 626001, WARLOCK = 626007, MONK = 626002, DRUID = 625999,
    DEMONHUNTER = 1260827, EVOKER = 4574311 }
-- per page: the class whose tree shows, and its spec tab (retail)
CS.open, CS.spec = {}, {}

local function Tr(s) return NS.AT.Tr(s) end
local function Refresh(pg)
    NS.AT.LayoutPage(pg)
    Options.RefreshAll()
end
local function ClassColor(tag)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[tag]
    if c then return { c.r, c.g, c.b } end
    return NS.AT.COL.ink
end

function CS.SpecIcon(id)
    if not (GetSpecializationInfoForSpecID and id) then return nil end
    local _, _, _, icon = GetSpecializationInfoForSpecID(id)
    return icon
end

-- every class and spec checked: no class rule at all
function CS.Every(r)
    local Store = NS.Store
    if not r then return true end
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if not Store.ClassConditionState(r, cls.tag) then return false end
        for _, sp in ipairs(cls.specs) do
            if not Store.SpecConditionState(r, cls.tag, sp.id) then return false end
        end
    end
    return true
end

-- What an item loads under, nearest first: its group (a bar's Bar Group),
-- then its layout. It shows only where each of them loads too.
function CS.Parents(r)
    local Store = NS.Store
    local out = {}
    if not r or r.type == "layout" then return out end
    local g = (r.groupId and Store.Get(r.groupId))
        or (r.type == "bar" and Store.BarGroupOf and Store.BarGroupOf(r.id)) or nil
    if g then out[#out + 1] = g end
    local lay = Store.Get((g and g.layoutId) or r.layoutId)
    if lay and lay ~= r then out[#out + 1] = lay end
    return out
end

-- A spec (or, with no specID, a class) every parent loads for; else the
-- nearest parent that leaves it out.
function CS.ParentOK(tag, specID, parents)
    local Store = NS.Store
    for _, p in ipairs(parents) do
        local ok
        if specID then ok = Store.SpecConditionState(p, tag, specID)
        else ok = Store.ClassConditionState(p, tag) end
        if not ok then return false, p end
    end
    return true
end

-- A class the parents load for at all: one of its specs where it has them.
function CS.ParentClassOK(cls, parents)
    if #cls.specs == 0 then return CS.ParentOK(cls.tag, nil, parents) end
    local first
    for _, sp in ipairs(cls.specs) do
        local ok, p = CS.ParentOK(cls.tag, sp.id, parents)
        if ok then return true end
        first = first or p
    end
    return false, first
end

-- Where it really loads: its own boxes and its parents' together.
function CS.EffSpec(r, tag, specID, parents)
    return NS.Store.SpecConditionState(r, tag, specID) and (CS.ParentOK(tag, specID, parents))
end
function CS.EffClass(r, cls, parents)
    if #cls.specs == 0 then
        return NS.Store.ClassConditionState(r, cls.tag) and (CS.ParentOK(cls.tag, nil, parents))
    end
    for _, sp in ipairs(cls.specs) do
        if CS.EffSpec(r, cls.tag, sp.id, parents) then return true end
    end
    return false
end

function CS.ParentName(p)
    if p.type == "layout" then return Tr("the %s layout"):format(p.name or "") end
    return Tr("the %s group"):format(p.name or "")
end

-- The sentence's last words when a parent narrows the item's own classes:
-- "Classes set by the Shaman layout." (it has no class rule of its own) or
-- "Left out by the Shaman layout: Warrior." ("" when nothing is narrowed).
function CS.LimitWords(r)
    local Store = NS.Store
    local parents = CS.Parents(r)
    if #parents == 0 then return "" end
    local by, order, out = {}, {}, {}
    local function blocked(p)
        if not by[p] then by[p] = true order[#order + 1] = p end
    end
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if #cls.specs == 0 then
            if Store.ClassConditionState(r, cls.tag) then
                local ok, p = CS.ParentOK(cls.tag, nil, parents)
                if not ok then blocked(p) out[#out + 1] = cls.name end
            end
        else
            local own, cut, whole = 0, {}, true
            for _, sp in ipairs(cls.specs) do
                if Store.SpecConditionState(r, cls.tag, sp.id) then
                    own = own + 1
                    local ok, p = CS.ParentOK(cls.tag, sp.id, parents)
                    if ok then whole = false else blocked(p) cut[#cut + 1] = sp end
                end
            end
            if own > 0 and #cut > 0 then
                if whole then out[#out + 1] = cls.name
                else
                    for _, sp in ipairs(cut) do
                        out[#out + 1] = Options.TalentClassLabel and Options.TalentClassLabel(cls.tag, sp.id) or sp.name
                    end
                end
            end
        end
    end
    if #order == 0 then return "" end
    local names = {}
    for _, p in ipairs(parents) do
        if by[p] then names[#names + 1] = CS.ParentName(p) end
    end
    local who = table.concat(names, " " .. Tr("and") .. " ")
    if CS.Every(r) then return Tr("Classes set by %s."):format(who) end
    return Tr("Left out by %s: %s."):format(who, table.concat(out, ", "))
end

function CS.Picked(r, tag)
    return r ~= nil and not CS.Every(r) and NS.Store.ClassConditionState(r, tag)
end

-- From every class a click keeps only that class; after that a click adds
-- or takes off one class with all its specs.
function CS.ClickClass(r, tag)
    local Store = NS.Store
    if not r then return end
    if CS.Every(r) then
        Store.SetAllSpecs(r, false)
        Store.SetClassSpecs(r, tag, true)
    else
        Store.SetClassSpecs(r, tag, not Store.ClassConditionState(r, tag))
    end
end

function CS.ClickSpec(r, tag, specID)
    local Store = NS.Store
    if not r then return end
    Store.SetSpecCondition(r, specID, not Store.SpecConditionState(r, tag, specID))
end

-- The hero tree box: on = load only while this hero tree is chosen.
function CS.HeroOnly(r, id)
    local set = r and r.c and r.c.heroes
    return type(set) == "table" and set[id] == true
end
function CS.SetHeroOnly(r, id, on)
    if not (r and r.c) then return end
    local set = {}
    if type(r.c.heroes) == "table" then
        for k, v in pairs(r.c.heroes) do set[k] = v end
    end
    set[id] = on and true or nil
    r.c.heroes = next(set) ~= nil and set or nil
    NS.Store.Dirty("load")
end

-- The picks a class's tree shows, from the record's list.
function CS.PicksOf(r, tag)
    local out = {}
    for _, e in ipairs(r and NS.Store.TalentList(r) or {}) do
        if e.owner == tag then out[#out + 1] = e end
    end
    return out
end

-- The state one button shows: a choice option shows only the option the
-- record names; a pick made for another spec shows nothing here.
function CS.StateOf(r, nodeID, entryID, specShown)
    local state, named, _, spec = NS.Store.TalentState(r, nodeID)
    if entryID and named and named ~= entryID then return nil end
    if spec and specShown and spec ~= specShown then return nil end
    return state
end

-- A click: required, then excluded, then off; a right click clears. A
-- spec or hero node's pick carries the spec shown.
function CS.Cycle(r, e, entryID, tag, specShown, right)
    if not (r and e) then return end
    local cur = CS.StateOf(r, e.nodeID, entryID, specShown)
    local nxt
    if not right then
        if cur == nil then nxt = "req" elseif cur == "req" then nxt = "not" end
    end
    local spec = (e.home == "spec" or e.home == "hero") and specShown or nil
    NS.Store.SetTalentState(r, e.nodeID, nxt, entryID, tag, spec)
end

-- The block

function CS.Rows(pg, ctx, tabVisible)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local matrix = Store.ClassSpecMatrix()
    AT.Section(pg, "Loads for (Class and Spec)", { visibleFn = tabVisible })
    local sec = pg._curSection
    -- the words in brackets in the dim colour
    if sec and sec.title then
        local t = Tr("Loads for (Class and Spec)")
        local d = COL.faint
        local hex = ("|cff%02x%02x%02x"):format(math.floor(d[1] * 255 + 0.5), math.floor(d[2] * 255 + 0.5), math.floor(d[3] * 255 + 0.5))
        sec.title:SetText((t:gsub("(%b())", hex .. "%1|r")))
        -- the search names it without the colour codes
        sec.searchTitle = t
    end
    local every
    if sec and sec.band then
        every = AT.MakeSmallButton(sec.band, "Every class", 76)
        every:SetHeight(19)
        every.fs:SetFont(AT.FONT, 10, "")
        every:SetPoint("RIGHT", -6, 0)
        every:SetFrameLevel(sec.band:GetFrameLevel() + 2)
        AT.Tooltip(every, "Every class", "Loads for every class and spec again.")
        every:SetScript("OnClick", function()
            local r = ctx()
            if r then Store.SetAllSpecs(r, true) end
            CS.open[pg] = nil
            Refresh(pg)
        end)
        every:Hide()
    end
    CS.StripRow(pg, ctx, tabVisible, matrix, every)
    AT.RowDesc(pg, "Every class and spec. Click a class to load only for it.", 18, function()
        local r = ctx()
        return tabVisible() and CS.Every(r) and CS.LimitWords(r) == ""
    end)
    AT.RowDesc(pg, "Every class it can load for. Click a class to load only for it.", 18, function()
        local r = ctx()
        return tabVisible() and CS.Every(r) and CS.LimitWords(r) ~= ""
    end)
    for _, cls in ipairs(matrix) do
        Options.BuildYield()
        CS.ClassLine(pg, ctx, function() return tabVisible() and CS.Picked(ctx(), cls.tag) end, cls)
    end
    CS.TreeRow(pg, ctx, function()
        local tag = CS.open[pg]
        -- the settings search walks the tree of your own class as open
        local S = Options.Search
        if tag == nil and S ~= nil and S.indexing == true then tag = NS.Store.ClassTag() end
        return tabVisible() and tag ~= nil and CS.Picked(ctx(), tag)
    end)
end

-- One class icon: the strip's square, art and lock. Placed by its row.
function CS.ClassButton(parent, tag)
    local AT = NS.AT
    local COL = AT.COL
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(CS.ICON, CS.ICON)
    AT.Skin(b, COL.well, COL.line)
    local tex = b:CreateTexture(nil, "ARTWORK")
    local px = 2 * AT.Px(b)
    tex:SetPoint("TOPLEFT", px, -px)
    tex:SetPoint("BOTTOMRIGHT", -px, px)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture(CS.CLASS_ICON[tag] or 134400)
    b.tex = tex
    -- the lock of a class the group or layout it sits in leaves out
    local lock = b:CreateTexture(nil, "OVERLAY")
    lock:SetSize(14, 14)
    lock:SetPoint("BOTTOMRIGHT", -1, 1)
    lock:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-LOCK")
    lock:Hide()
    b.lock = lock
    b._adClass = tag
    return b
end

-- Its look: lit in the class colour, on (every class) in steel, else grey.
function CS.PaintClass(b, tag, lit, on, locked)
    local COL = NS.AT.COL
    local edge = lit and ClassColor(tag) or (on and COL.steel or COL.line)
    b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    b.tex:SetDesaturated(not on)
    local v = on and 1 or (locked and 0.35 or 0.5)
    b.tex:SetVertexColor(v, v, v)
    b.lock:SetShown(locked and true or false)
end

-- the strip: one icon per class, lit where it loads
function CS.StripRow(pg, ctx, vis, matrix, every)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local row = AT.AddRow(pg, CS.ICON + 6, vis)
    local icons = {}
    for i, cls in ipairs(matrix) do
        local b = CS.ClassButton(row, cls.tag)
        b:SetPoint("LEFT", (i - 1) * (CS.ICON + CS.GAP), 0)
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            if b._adLocked then
                CS.AskAdd(pg, ctx, cls.tag, nil, cls.name)
                return
            end
            CS.ClickClass(ctx(), cls.tag)
            Refresh(pg)
        end)
        b:SetScript("OnEnter", function()
            local r = ctx()
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            local cc = ClassColor(cls.tag)
            GameTooltip:AddLine(cls.name, cc[1], cc[2], cc[3])
            local words
            local okP, by = CS.ParentClassOK(cls, CS.Parents(r))
            if not okP then
                GameTooltip:AddLine(Tr("Left out by %s."):format(CS.ParentName(by)), COL.dim[1], COL.dim[2], COL.dim[3], true)
                GameTooltip:AddLine(Tr("Click to add it there too."), COL.arc[1], COL.arc[2], COL.arc[3], true)
                GameTooltip:Show()
                return
            end
            if CS.Every(r) then words = "Click to load only for it."
            elseif Store.ClassConditionState(r, cls.tag) then words = "Loads for it. Click to take it off."
            else words = "Click to load for it too." end
            GameTooltip:AddLine(Tr(words), COL.dim[1], COL.dim[2], COL.dim[3], true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        icons[i] = b
    end
    row._adClassIcons = icons
    row._adSearch = function()
        local out = { "Class and Spec", "Every class" }
        for _, cls in ipairs(matrix) do out[#out + 1] = cls.name end
        return out
    end
    row._sync = function()
        local r = ctx()
        if not r then return end
        local all = CS.Every(r)
        local parents = CS.Parents(r)
        if every then every:SetShown(vis() and not all) end
        for i, cls in ipairs(matrix) do
            local b = icons[i]
            local locked = not CS.ParentClassOK(cls, parents)
            local lit = not locked and not all and Store.ClassConditionState(r, cls.tag)
            local on = lit or (all and not locked)
            CS.PaintClass(b, cls.tag, lit, on, locked)
            b._adLit, b._adLocked = lit, locked
        end
    end
    return row
end

-- A class pick kept as class tags in one text field ("" = every class), for
-- rows that count members by class (a Group Buff's Track classes).
function CS.PickSet(v)
    local set = {}
    if type(v) == "string" then
        for tag in v:gmatch("%u+") do set[tag] = true end
    end
    return set
end

-- The strip's own clicks: from every class a click keeps only that class,
-- then one adds or takes off a class; taking off the last is every class again.
function CS.PickClick(v, tag)
    local set = CS.PickSet(v)
    if next(set) == nil then set[tag] = true
    elseif set[tag] then set[tag] = nil
    else set[tag] = true end
    local tags = {}
    for t in pairs(set) do tags[#tags + 1] = t end
    table.sort(tags)
    return table.concat(tags, ",")
end

-- A row of the class icons writing a pick to `section.field` of ctx(): the
-- label on top with "Every class" beside it while a pick is set, the icons on
-- their own line under it at the row's full width, so the strip never narrows
-- the section's label column.
CS.PICK_LABEL_H = 22
function CS.PickRow(pg, ctx, vis, section, field, label, tip)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local matrix = Store.ClassSpecMatrix()
    local row = AT.AddRow(pg, CS.PICK_LABEL_H + CS.ICON + 6, vis)
    local lbl = AT.RowLabel(row, label)
    lbl:ClearAllPoints()
    lbl:SetPoint("TOPLEFT", 10, -4)
    local strip = CreateFrame("Frame", nil, row)
    strip:SetSize(math.max(1, #matrix * (CS.ICON + CS.GAP) - CS.GAP), CS.ICON)
    strip:SetPoint("TOPLEFT", 10, -CS.PICK_LABEL_H)
    local function get()
        local r = ctx()
        local v = r and Store.Resolve(r, section, field)
        return type(v) == "string" and v or ""
    end
    local function put(v)
        local r = ctx()
        if not r then return end
        Store.SetOverride(r, section, field, v)
        Refresh(pg)
    end
    local icons = {}
    for i, cls in ipairs(matrix) do
        local b = CS.ClassButton(strip, cls.tag)
        b:SetPoint("LEFT", (i - 1) * (CS.ICON + CS.GAP), 0)
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            put(CS.PickClick(get(), cls.tag))
        end)
        b:SetScript("OnEnter", function()
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            local cc = ClassColor(cls.tag)
            GameTooltip:AddLine(cls.name, cc[1], cc[2], cc[3])
            local set = CS.PickSet(get())
            local words
            if next(set) == nil then words = "Every class counts. Click to count only this one."
            elseif set[cls.tag] then words = "Counted. Click to take it off."
            else words = "Click to count it too." end
            GameTooltip:AddLine(Tr(words), COL.dim[1], COL.dim[2], COL.dim[3], true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        icons[i] = b
    end
    local every = AT.MakeSmallButton(row, "Every class", 76)
    every:SetHeight(17)
    every.fs:SetFont(AT.FONT, 10, "")
    every:SetPoint("LEFT", lbl, "RIGHT", 10, 0)
    every:SetScript("OnClick", function()
        AT.CloseDropdown()
        put("")
    end)
    AT.Tooltip(every, "Every class", "Counts every class again.")
    -- a label for the search and the column, no control in the column
    row._colLabel = lbl
    if tip then AT.Tooltip(row, label, tip) end
    row._adClassIcons, row._adEvery = icons, every
    row._sync = function()
        local set = CS.PickSet(get())
        local all = next(set) == nil
        for i, cls in ipairs(matrix) do
            local lit = not all and set[cls.tag] == true
            CS.PaintClass(icons[i], cls.tag, lit, all or lit, false)
        end
        every:SetShown(not all)
    end
    return row
end

-- a picked class: its icon and name, its spec icons, its Talents
function CS.ClassLine(pg, ctx, vis, cls)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local cc = ClassColor(cls.tag)
    local row = AT.AddRow(pg, CS.LINE_H + 4, vis)
    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, -2)
    box:SetPoint("BOTTOMRIGHT", 0, 2)
    AT.Skin(box, COL.box, COL.line)
    local edge = box:CreateTexture(nil, "ARTWORK")
    edge:SetTexture(AT.WHITE)
    edge:SetPoint("TOPLEFT", 0, 0)
    edge:SetPoint("BOTTOMLEFT", 0, 0)
    edge:SetWidth(3 * AT.Px(box))
    edge:SetVertexColor(cc[1], cc[2], cc[3], 1)
    local ic = box:CreateTexture(nil, "ARTWORK")
    ic:SetSize(CS.LINE_ICON, CS.LINE_ICON)
    ic:SetPoint("LEFT", 9, 0)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetTexture(CS.CLASS_ICON[cls.tag] or 134400)
    local name = box:CreateFontString(nil, "OVERLAY")
    name:SetFont(AT.FONT, 13, "")
    name:SetPoint("LEFT", ic, "RIGHT", 9, 0)
    name:SetWidth(CS.NAME_W)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetTextColor(cc[1], cc[2], cc[3])
    name:SetText(cls.name)
    -- a long class name is drawn smaller, never cut
    for size = 12, 10, -1 do
        if (name:GetUnboundedStringWidth() or 0) <= CS.NAME_W then break end
        name:SetFont(AT.FONT, size, "")
    end
    local chips = {}
    local x = 9 + CS.LINE_ICON + 9 + CS.NAME_W + 8
    for i, sp in ipairs(cls.specs) do
        local b = CreateFrame("Button", nil, box, "BackdropTemplate")
        b:SetHeight(CS.CHIP_H)
        AT.Skin(b, COL.well, COL.line)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetSize(CS.CHIP_ICON, CS.CHIP_ICON)
        t:SetPoint("LEFT", 3, 0)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:SetTexture(CS.SpecIcon(sp.id) or 134400)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetPoint("LEFT", t, "RIGHT", 6, 0)
        fs:SetText(sp.name)
        b:SetWidth(3 + CS.CHIP_ICON + 6 + math.ceil(fs:GetStringWidth() or 60) + 8)
        b:SetPoint("LEFT", box, "LEFT", x, 0)
        x = x + b:GetWidth() + 5
        b.tex, b.fs = t, fs
        b._adSpecChip = sp.id
        b:SetScript("OnClick", function()
            AT.CloseDropdown()
            if b._adLocked then
                CS.AskAdd(pg, ctx, cls.tag, sp.id, Options.TalentClassLabel and Options.TalentClassLabel(cls.tag, sp.id) or sp.name)
                return
            end
            CS.ClickSpec(ctx(), cls.tag, sp.id)
            if CS.open[pg] == cls.tag then CS.spec[pg] = sp.id end
            Refresh(pg)
        end)
        b:SetScript("OnEnter", function()
            local r = ctx()
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            GameTooltip:AddLine(Options.TalentClassLabel and Options.TalentClassLabel(cls.tag, sp.id) or sp.name, 1, 1, 1)
            local okP, by = CS.ParentOK(cls.tag, sp.id, CS.Parents(r))
            local on = r and Store.SpecConditionState(r, cls.tag, sp.id)
            if not okP then
                GameTooltip:AddLine(Tr("Left out by %s."):format(CS.ParentName(by)), COL.dim[1], COL.dim[2], COL.dim[3], true)
                GameTooltip:AddLine(Tr("Click to add it there too."), COL.arc[1], COL.arc[2], COL.arc[3], true)
            else
                GameTooltip:AddLine(Tr(on and "Loads in this spec. Click to leave it out." or "Click to load in this spec too."),
                    COL.dim[1], COL.dim[2], COL.dim[3], true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        chips[i] = b
    end
    local note = box:CreateFontString(nil, "OVERLAY")
    note:SetFont(AT.FONT, 11, "")
    note:SetPoint("LEFT", box, "LEFT", x + 4, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(false)
    note:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    local tb = AT.MakeSmallButton(box, "Talents", CS.TALENT_W)
    tb:SetHeight(22)
    tb.fs:SetFont(AT.FONT, 11, "")
    tb:SetPoint("RIGHT", -6, 0)
    tb._adTalentClass = cls.tag
    tb:SetScript("OnClick", function()
        AT.CloseDropdown()
        if CS.open[pg] == cls.tag then
            CS.open[pg] = nil
        else
            CS.open[pg] = cls.tag
            CS.spec[pg] = Options.TalentDefaultSpec and Options.TalentDefaultSpec(ctx(), cls.tag) or nil
        end
        Refresh(pg)
    end)
    AT.Tooltip(tb, "Talents", "Shows this class's talent tree here: click a talent to require it, again to exclude it, again to drop it.")
    note:SetPoint("RIGHT", tb, "LEFT", -8, 0)
    row._adClassLine, row._adChips, row._adTalents, row._adNote = cls.tag, chips, tb, note
    row._adSearch = function() return { cls.name, "Talents" } end
    row._sync = function()
        local r = ctx()
        if not r then return end
        local parents = CS.Parents(r)
        local okC, by = CS.ParentClassOK(cls, parents)
        note:SetText(okC and "" or Tr("Left out by %s."):format(CS.ParentName(by)))
        name:SetTextColor((okC and cc or COL.faint)[1], (okC and cc or COL.faint)[2], (okC and cc or COL.faint)[3])
        ic:SetDesaturated(not okC)
        for i, sp in ipairs(cls.specs) do
            local b = chips[i]
            local locked = not CS.ParentOK(cls.tag, sp.id, parents)
            local on = not locked and Store.SpecConditionState(r, cls.tag, sp.id)
            local bg, bd = on and COL.sel or COL.well, on and COL.steel or COL.line
            b:SetBackdropColor(bg[1], bg[2], bg[3], 1)
            b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
            local ink = on and COL.ink or COL.faint
            b.fs:SetTextColor(ink[1], ink[2], ink[3])
            b.tex:SetDesaturated(not on)
            local v = on and 1 or 0.5
            b.tex:SetVertexColor(v, v, v)
            b._adOn, b._adLocked = on, locked
        end
        local n = #CS.PicksOf(r, cls.tag)
        local open = CS.open[pg] == cls.tag
        tb:SetLabel(open and "Fold talents" or (n > 0 and Tr("Talents (%d)"):format(n) or "Talents"))
        local c = (n > 0 and not open) and COL.arc or COL.ink
        tb.fs:SetTextColor(c[1], c[2], c[3])
    end
    return row
end

-- The tree

-- the row the tree is drawn in: header, panels of bands, the picked list
function CS.TreeRow(pg, ctx, vis)
    local AT = NS.AT
    local COL = AT.COL
    local kit = Options.EffectsTab and Options.EffectsTab.Kit
    local row = AT.AddRow(pg, 60, vis)
    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, -2)
    box:SetPoint("BOTTOMRIGHT", 0, 2)
    AT.Skin(box, COL.well, COL.steel)
    local T = { row = row, box = box, bands = {}, nodes = {}, lines = {}, picks = {}, tabs = {} }
    row._adTree = T
    T.title = box:CreateFontString(nil, "OVERLAY")
    T.title:SetFont(AT.FONT, 12, "")
    T.title:SetPoint("TOPLEFT", CS.PAD, -CS.PAD - 3)
    T.fold = AT.MakeSmallButton(box, "Fold", 44)
    T.fold:SetHeight(19)
    T.fold.fs:SetFont(AT.FONT, 10, "")
    T.fold:SetPoint("TOPRIGHT", -CS.PAD, -CS.PAD)
    T.fold:SetScript("OnClick", function()
        CS.open[pg] = nil
        Refresh(pg)
    end)
    T.clear = AT.MakeSmallButton(box, "Clear all", 62)
    T.clear:SetHeight(19)
    T.clear.fs:SetFont(AT.FONT, 10, "")
    T.clear:SetPoint("RIGHT", T.fold, "LEFT", -5, 0)
    AT.Tooltip(T.clear, "Clear all", "Drops every talent picked for this class; other classes keep theirs.")
    T.clear:SetScript("OnClick", function()
        local r = ctx()
        if r and CS.open[pg] then NS.Store.ClearTalentsOf(r, CS.open[pg]) end
        Refresh(pg)
    end)
    T.count = box:CreateFontString(nil, "OVERLAY")
    T.count:SetFont(AT.FONT, 11, "")
    T.count:SetPoint("RIGHT", T.clear, "LEFT", -8, 0)
    T.count:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    T.empty = box:CreateFontString(nil, "OVERLAY")
    T.empty:SetFont(AT.FONT, 11, "")
    T.empty:SetPoint("TOPLEFT", CS.PAD, -CS.TOP)
    T.empty:SetPoint("RIGHT", -CS.PAD, 0)
    T.empty:SetJustifyH("LEFT")
    T.empty:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    -- connector lines above the bands, under the nodes
    T.lineHost = CreateFrame("Frame", nil, box)
    T.lineHost:SetAllPoints(box)
    T.nodeLevel = box:GetFrameLevel() + 6
    T.lineHost:SetFrameLevel(box:GetFrameLevel() + 4)
    -- the picked list
    T.pickHead = box:CreateFontString(nil, "OVERLAY")
    T.pickHead:SetFont(AT.FONT, 10, "")
    T.pickHead:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    T.pickNone = box:CreateFontString(nil, "OVERLAY")
    T.pickNone:SetFont(AT.FONT, 11, "")
    T.pickNone:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    T.hint = box:CreateFontString(nil, "OVERLAY")
    T.hint:SetFont(AT.FONT, 10, "")
    T.hint:SetJustifyH("LEFT")
    T.hint:SetWordWrap(true)
    T.hint:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    T.matchLbl = box:CreateFontString(nil, "OVERLAY")
    T.matchLbl:SetFont(AT.FONT, 11, "")
    T.matchLbl:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    T.match = AT.MakeSmallButton(box, "Any one of them", 104)
    T.match:SetHeight(19)
    T.match.fs:SetFont(AT.FONT, 10, "")
    AT.Tooltip(T.match, "Match", "All of them: every pick must hold. Any one of them: one is enough.")
    T.match:SetScript("OnClick", function()
        local r = ctx()
        if r and r.c then
            r.c.talentMode = (r.c.talentMode ~= "any") and "any" or nil
            NS.Store.Dirty("load")
        end
        Refresh(pg)
    end)
    for i = 1, CS.PICK_ROWS do
        local p = CreateFrame("Frame", nil, box)
        p:SetHeight(CS.PICK_H)
        p.ic = p:CreateTexture(nil, "ARTWORK")
        p.ic:SetSize(17, 17)
        p.ic:SetPoint("LEFT", 0, 0)
        p.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        p.st = p:CreateFontString(nil, "OVERLAY")
        p.st:SetFont(AT.FONT, 10, "")
        p.x = (kit and kit.RedX) and kit.RedX(p, 17) or AT.MakeSmallButton(p, "x", 17)
        p.x:SetSize(17, 17)
        p.x:SetPoint("RIGHT", 0, 0)
        AT.Tooltip(p.x, "Remove", "Takes this talent off the rule.")
        p.st:SetPoint("RIGHT", p.x, "LEFT", -6, 0)
        p.name = p:CreateFontString(nil, "OVERLAY")
        p.name:SetFont(AT.FONT, 11, "")
        p.name:SetPoint("LEFT", p.ic, "RIGHT", 6, 0)
        p.name:SetPoint("RIGHT", p.st, "LEFT", -6, 0)
        p.name:SetJustifyH("LEFT")
        p.name:SetWordWrap(false)
        p.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        p.x:SetScript("OnClick", function()
            local r = ctx()
            if r and p.nodeID then NS.Store.SetTalentState(r, p.nodeID, nil) end
            Refresh(pg)
        end)
        p:Hide()
        T.picks[i] = p
    end
    row._adSearch = function() return { "Talents", "Clear all" } end
    row._sync = function() CS.Draw(pg, ctx, T) end
    row:SetScript("OnSizeChanged", function(_, w)
        if row._adPlacing or not Options.WidthMoved(row, w) then return end
        row._adPlacing = true
        if CS.Draw(pg, ctx, T) then Options.Relayout(pg) end
        row._adPlacing = nil
    end)
    return row
end

-- one band: a header strip with its name (a hero tree's box on the right)
-- over a body that clips; Forever's carry the classic tree art
function CS.Band(T, i, pg, ctx)
    local AT = NS.AT
    local COL = AT.COL
    local b = T.bands[i]
    if b then return b end
    b = CreateFrame("Frame", nil, T.box, "BackdropTemplate")
    AT.Skin(b, COL.box, COL.line)
    b.hdr = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.hdr:SetPoint("TOPLEFT", 0, 0)
    b.hdr:SetPoint("TOPRIGHT", 0, 0)
    b.hdr:SetHeight(CS.HDR)
    AT.Skin(b.hdr, COL.head, COL.line)
    b.title = b.hdr:CreateFontString(nil, "OVERLAY")
    b.title:SetFont(AT.FONT, 10, "")
    b.title:SetPoint("LEFT", 5, 0)
    b.title:SetWordWrap(false)
    b.chk = AT.MakeCheckbox(b.hdr)
    b.chk:SetSize(12, 12)
    b.chk:SetPoint("RIGHT", -4, 0)
    b.chk:SetScript("OnClick", function()
        local r = ctx()
        if r and b.heroID then CS.SetHeroOnly(r, b.heroID, not CS.HeroOnly(r, b.heroID)) end
        Refresh(pg)
    end)
    AT.Tooltip(b.chk, "Only this hero tree", "Loads only while this hero tree is the one chosen.")
    b.title:SetPoint("RIGHT", b.chk, "LEFT", -4, 0)
    b.body = CreateFrame("Frame", nil, b)
    b.body:SetPoint("TOPLEFT", 1, -CS.HDR)
    b.body:SetPoint("BOTTOMRIGHT", -1, 1)
    b.body:SetClipsChildren(true)
    b.art = {}
    for q = 1, 4 do b.art[q] = b.body:CreateTexture(nil, "BACKGROUND") end
    b.shade = b.body:CreateTexture(nil, "BORDER")
    b.shade:SetAllPoints(b.body)
    b.shade:SetColorTexture(COL.well[1], COL.well[2], COL.well[3], 0.55)
    T.bands[i] = b
    return b
end

-- the tree art in its true shape (256 + 44 by 256 + 75), covering the body
local QUADS = { { "TopLeft", 0, 1, 0, 1 }, { "TopRight", 1, 0.6875, 0, 1 },
    { "BottomLeft", 0, 1, 1, 0.5859375 }, { "BottomRight", 1, 0.6875, 1, 0.5859375 } }
function CS.Art(b, background, w, h)
    local k = math.max(w / 300, h / 331)
    local aw, ah = math.floor(300 * k + 0.5), math.floor(331 * k + 0.5)
    local cx, cy = math.floor(256 * k + 0.5), math.floor(256 * k + 0.5)
    for q, d in ipairs(QUADS) do
        local t = b.art[q]
        if background then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", b.body, "TOPLEFT", d[2] == 1 and cx or 0, d[4] == 1 and -cy or 0)
            t:SetSize(d[2] == 1 and (aw - cx) or cx, d[4] == 1 and (ah - cy) or cy)
            t:SetTexture("Interface\\TalentFrame\\" .. background .. "-" .. d[1])
            t:SetTexCoord(0, d[3], 0, d[5])
            t:SetVertexColor(0.82, 0.88, 1, 1)
            t:Show()
        else
            t:Hide()
        end
    end
    b.shade:SetShown(background ~= nil)
end

-- one node button (a choice option is one half of its node)
function CS.Node(T, i, pg, ctx)
    local AT = NS.AT
    local COL = AT.COL
    local n = T.nodes[i]
    if n then return n end
    n = {}
    n.ring = CreateFrame("Frame", nil, T.box, "BackdropTemplate")
    AT.Skin(n.ring, COL.arc, COL.arc)
    n.ring:SetFrameLevel(T.nodeLevel)
    n.btn = CreateFrame("Button", nil, T.box, "BackdropTemplate")
    AT.Skin(n.btn, COL.well, { 0, 0, 0 })
    n.btn:SetFrameLevel(T.nodeLevel + 1)
    n.btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    n.ic = n.btn:CreateTexture(nil, "ARTWORK")
    n.ic:SetPoint("TOPLEFT", 1, -1)
    n.ic:SetPoint("BOTTOMRIGHT", -1, 1)
    if n.btn.CreateLine then
        for k, corners in ipairs({ { "TOPLEFT", "BOTTOMRIGHT" }, { "TOPRIGHT", "BOTTOMLEFT" } }) do
            local ln = n.btn:CreateLine(nil, "OVERLAY")
            ln:SetColorTexture(CS.RED[1], CS.RED[2], CS.RED[3], 0.95)
            ln:SetThickness(2)
            ln:SetStartPoint(corners[1], k == 1 and 3 or -3, -3)
            ln:SetEndPoint(corners[2], k == 1 and -3 or 3, 3)
            ln:Hide()
            n["x" .. k] = ln
        end
    end
    n.btn:SetScript("OnClick", function(_, button)
        AT.CloseDropdown()
        CS.Cycle(ctx(), n.e, n.entryID, CS.open[pg], T.specShown, button == "RightButton")
        Refresh(pg)
    end)
    n.btn:SetScript("OnEnter", function() CS.NodeTip(n, ctx(), T) end)
    n.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    T.nodes[i] = n
    return n
end

function CS.NodeTip(n, r, T)
    local e = n.e
    if not e then return end
    local COL = NS.AT.COL
    GameTooltip:SetOwner(n.btn, "ANCHOR_RIGHT")
    GameTooltip:AddLine(n.opt and n.opt.name or e.name, 1, 1, 1)
    if n.opt then GameTooltip:AddLine(Tr("One option of a choice talent"), COL.dim[1], COL.dim[2], COL.dim[3]) end
    local entryID = n.entryID or e.entryID
    if entryID and GameTooltip.AppendInfo then
        GameTooltip:AddLine(" ")
        GameTooltip:AppendInfo("GetTraitEntry", entryID, 1)
    end
    GameTooltip:AddLine(" ")
    local state = r and CS.StateOf(r, e.nodeID, n.entryID, T.specShown) or nil
    if state == "req" then
        GameTooltip:AddLine(Tr("Required: click to exclude it instead."), COL.arc[1], COL.arc[2], COL.arc[3])
    elseif state == "not" then
        GameTooltip:AddLine(Tr("Excluded: click to drop the condition."), CS.RED[1], CS.RED[2], CS.RED[3])
    else
        GameTooltip:AddLine(Tr("Click to require this talent."), COL.arc[1], COL.arc[2], COL.arc[3])
    end
    GameTooltip:AddLine(Tr("Right-click clears it."), COL.faint[1], COL.faint[2], COL.faint[3])
    GameTooltip:Show()
end

-- The trees a class shows: retail's class, hero and spec panels, Forever's
-- classic trees; or the words of why none can show.
function CS.Source(r, tag, spec)
    local cat = NS.TalentCatalog
    local src
    if InCombatLockdown and InCombatLockdown() then
        -- in combat only your live tree or a view read before: setting one up waits
        src = CS.CombatSource(r, tag, spec)
    else
        src = Options.TalentPickSource and Options.TalentPickSource(r, tag, spec) or {}
    end
    local out = { specID = src.specID, empty = src.empty }
    if NS.IsForever == true then
        local list, groups, bounds
        if src.view then list, groups, bounds = src.view.entries, src.view.groups, src.view.bounds
        elseif cat and not src.empty then list, groups, bounds = cat.Layout() end
        if list and #list > 0 and bounds and bounds.minX then
            out.forever = { list = list, groups = groups or {}, bounds = bounds }
        end
    else
        local P
        if src.view then P = src.view.panels elseif cat and cat.Panels and not src.empty then P = cat.Panels() end
        if P and (#P.class.list + #P.spec.list + #P.hero) > 0 then out.panels = P end
        out.live = src.view == nil
    end
    return out
end

function CS.CombatSource(r, tag, spec)
    local Store, cat = NS.Store, NS.TalentCatalog
    local out = {}
    local cls = Options.TalentClassRow and Options.TalentClassRow(tag)
    if cls and #cls.specs > 0 then
        out.specID = spec or (Options.TalentDefaultSpec and Options.TalentDefaultSpec(r, tag)) or cls.specs[1].id
    end
    local live = tag == Store.ClassTag() and (out.specID == nil or out.specID == Store.CurSpecID())
    if live then return out end
    out.view = cat and cat.ViewCached and cat.ViewCached(tag, out.specID) or nil
    if not out.view then out.empty = Tr("This tree shows once combat ends.") end
    return out
end

-- Draws the tree of the class open on this page; true when the row's height changed.
function CS.Draw(pg, ctx, T)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local r, tag = ctx(), CS.open[pg]
    if not (r and tag) then return false end
    local cls = Options.TalentClassRow and Options.TalentClassRow(tag)
    local cc = ClassColor(tag)
    T.title:SetText(Tr("%s talents"):format(cls and cls.name or tag))
    T.title:SetTextColor(cc[1], cc[2], cc[3])
    local src = CS.Source(r, tag, CS.spec[pg])
    if src.specID then CS.spec[pg] = src.specID end
    T.specShown = src.specID
    -- the spec tabs (retail), after the title
    local x = CS.PAD + math.ceil(T.title:GetStringWidth() or 80) + 10
    local specs = cls and cls.specs or {}
    for i, sp in ipairs(specs) do
        local t = T.tabs[i]
        if not t then
            t = CreateFrame("Button", nil, T.box, "BackdropTemplate")
            t:SetHeight(20)
            AT.Skin(t, COL.box, COL.line)
            t.ic = t:CreateTexture(nil, "ARTWORK")
            t.ic:SetSize(15, 15)
            t.ic:SetPoint("LEFT", 2, 0)
            t.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            t.fs = t:CreateFontString(nil, "OVERLAY")
            t.fs:SetFont(AT.FONT, 11, "")
            t.fs:SetPoint("LEFT", t.ic, "RIGHT", 5, 0)
            T.tabs[i] = t
        end
        t.ic:SetTexture(CS.SpecIcon(sp.id) or 134400)
        local on = Store.SpecConditionState(r, tag, sp.id)
        t.ic:SetDesaturated(not on)
        t.fs:SetText(sp.name)
        t:SetWidth(2 + 15 + 5 + math.ceil(t.fs:GetStringWidth() or 60) + 8)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", T.box, "TOPLEFT", x, -CS.PAD)
        x = x + t:GetWidth() + 5
        local sel = sp.id == src.specID
        local bg, bd, ink = sel and COL.sel or COL.box, sel and COL.arc or COL.line, sel and COL.ink or COL.dim
        t:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        t:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
        t.fs:SetTextColor(ink[1], ink[2], ink[3])
        t._adSpecTab, t._adSel = sp.id, sel
        t:SetScript("OnClick", function()
            CS.spec[pg] = sp.id
            Refresh(pg)
        end)
        t:Show()
    end
    for i = #specs + 1, #T.tabs do T.tabs[i]:Hide() end

    -- the picks of this class: the count, Clear all, the list. A pick of a
    -- tree not read yet is named from its view, once a session, never in combat.
    local cat = NS.TalentCatalog
    if cat and cat.LoadNames then
        for _, e in ipairs(CS.PicksOf(r, tag)) do
            if e.class and not e.named then cat.LoadNames(e.class, e.spec) end
        end
    end
    local picks = CS.PicksOf(r, tag)
    local req, exc = 0, 0
    for _, e in ipairs(picks) do
        if e.excluded then exc = exc + 1 else req = req + 1 end
    end
    T.count:SetText(Tr("%d required, %d excluded"):format(req, exc))

    -- the bands, by game
    local cols = {}
    if src.panels then
        local P = src.panels
        if #P.class.list > 0 then
            cols[#cols + 1] = { { name = P.class.name or (cls and cls.name) or tag, list = P.class.list, b = P.class.bounds } }
        end
        local hero = {}
        for _, h in ipairs(P.hero) do
            if #h.list > 0 then
                hero[#hero + 1] = { name = h.name, list = h.list, b = h.bounds, hero = h.id, dim = src.live and not h.active }
            end
        end
        if #hero > 0 then cols[#cols + 1] = hero end
        if #P.spec.list > 0 then
            cols[#cols + 1] = { { name = P.spec.name or "", list = P.spec.list, b = P.spec.bounds } }
        end
    elseif src.forever then
        local F = src.forever
        local shown = {}
        for _, g in ipairs(F.groups) do
            if g.minX and g.maxX then shown[#shown + 1] = g end
        end
        if #shown == 0 then shown[1] = { minX = F.bounds.minX, maxX = F.bounds.maxX, name = "" } end
        local lists = {}
        for gi in ipairs(shown) do lists[gi] = {} end
        -- each node in its tree; one whose group matches none joins the nearest by X
        for _, e in ipairs(F.list) do
            local at, best
            for gi, g in ipairs(shown) do
                if g.groupID ~= nil and g.groupID == e.groupID then at = gi break end
                local d = math.max(g.minX - (e.posX or 0), (e.posX or 0) - g.maxX, 0)
                if not best or d < best then best, at = d, gi end
            end
            local l = lists[at]
            l[#l + 1] = e
        end
        for gi, g in ipairs(shown) do
            cols[#cols + 1] = { { name = g.name or "", list = lists[gi], b = { minX = g.minX, maxX = g.maxX,
                minY = F.bounds.minY, maxY = F.bounds.maxY }, art = g.background } }
        end
    end
    local forever = src.forever ~= nil
    local NODE = forever and CS.NODE_F or CS.NODE
    local s = forever and CS.SCALE_F or CS.SCALE
    -- band sizes at the board's scale; a narrow pane scales the trees down
    local function measure(sc, nd)
        local widths, colH, total = {}, 0, 0
        for ci, col in ipairs(cols) do
            local w, h = 0, 0
            for k, band in ipairs(col) do
                local b = band.b or {}
                local bw = math.floor(((b.maxX or 0) - (b.minX or 0)) / 10 * sc + nd + CS.PAD * 2 + 0.5)
                local bh = math.floor(((b.maxY or 0) - (b.minY or 0)) / 10 * sc + nd + CS.PAD * 2 + 0.5) + CS.HDR
                band.w, band.h = bw, bh
                w = math.max(w, bw)
                h = h + bh + (k > 1 and CS.GUT or 0)
            end
            widths[ci] = w
            colH = math.max(colH, h)
            total = total + w + (ci > 1 and CS.GUT or 0)
        end
        return widths, colH, total
    end
    local rowW = T.row:GetWidth() or 0
    if rowW < 90 then rowW = (pg:GetWidth() or 0) - 24 end
    local widths, colH, total = measure(s, NODE)
    local room = rowW - CS.PAD * 2 - CS.GUT - CS.PICK_MIN
    if room > 60 and total > room then
        -- the paddings do not shrink, so step down until the trees fit
        local s0, n0 = s, NODE
        for _ = 1, 12 do
            s = s * room / total
            NODE = math.max(12, math.floor(n0 * s / s0 + 0.5))
            widths, colH, total = measure(s, NODE)
            if total <= room then break end
        end
    end
    T.empty:SetShown(#cols == 0)
    T.empty:SetText(src.empty or Tr("No talent tree on this character yet."))

    local bi, ni, li = 0, 0, 0
    local byID = {}
    local left = CS.PAD
    for ci, col in ipairs(cols) do
        local top = CS.TOP
        for _, band in ipairs(col) do
            bi = bi + 1
            local b = CS.Band(T, bi, pg, ctx)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", T.box, "TOPLEFT", left, -top)
            b:SetSize(widths[ci], band.h)
            b.title:SetText(band.name)
            local ink = band.dim and COL.faint or COL.ink
            b.title:SetTextColor(ink[1], ink[2], ink[3])
            b.heroID = band.hero
            b.chk:SetShown(band.hero ~= nil)
            if band.hero then b.chk:SetOn(CS.HeroOnly(r, band.hero)) end
            CS.Art(b, forever and band.art or nil, widths[ci] - 2, band.h - CS.HDR - 1)
            b:Show()
            local bb = band.b or {}
            local ox = left + math.floor((widths[ci] - band.w) / 2) + CS.PAD
            local oy = top + CS.HDR + CS.PAD
            for _, e in ipairs(band.list or {}) do
                local nx = math.floor(ox + ((e.posX or 0) - (bb.minX or 0)) / 10 * s + 0.5)
                local ny = math.floor(oy + ((e.posY or 0) - (bb.minY or 0)) / 10 * s + 0.5)
                byID[e.nodeID] = { x = nx + NODE / 2, y = ny + NODE / 2, e = e }
                local opts = (type(e.entries) == "table" and #e.entries > 1) and e.entries or nil
                local parts = opts and 2 or 1
                for k = 1, parts do
                    ni = ni + 1
                    local n = CS.Node(T, ni, pg, ctx)
                    local opt = opts and opts[k] or nil
                    n.e, n.opt, n.entryID, n.dim = e, opt, opt and opt.entryID or nil, band.dim
                    local half = opts and math.floor(NODE / 2) or NODE
                    n.btn:ClearAllPoints()
                    n.btn:SetPoint("TOPLEFT", T.box, "TOPLEFT", nx + (k - 1) * half, -ny)
                    n.btn:SetSize(opts and (k == 1 and half or NODE - half) or NODE, NODE)
                    n.ic:SetTexture(opt and opt.icon or e.icon or 134400)
                    if opts then
                        n.ic:SetTexCoord(0.29, 0.71, 0.08, 0.92)
                    else
                        n.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    end
                    n.ring:ClearAllPoints()
                    n.ring:SetPoint("TOPLEFT", n.btn, "TOPLEFT", -2, 2)
                    n.ring:SetPoint("BOTTOMRIGHT", n.btn, "BOTTOMRIGHT", 2, -2)
                    n.btn:Show()
                end
            end
            top = top + band.h + CS.GUT
        end
        left = left + widths[ci] + CS.GUT
    end
    for i = bi + 1, #T.bands do T.bands[i]:Hide() end
    for i = ni + 1, #T.nodes do
        T.nodes[i].e = nil
        T.nodes[i].btn:Hide()
        T.nodes[i].ring:Hide()
    end

    -- per node: rings, crosses, taken colour
    local picked = {}
    for i = 1, ni do
        local n = T.nodes[i]
        local e = n.e
        local state = CS.StateOf(r, e.nodeID, n.entryID, src.specID)
        if state then picked[e.nodeID] = true end
        local rc = state == "not" and CS.RED or COL.arc
        n.ring:SetBackdropColor(rc[1], rc[2], rc[3], 1)
        n.ring:SetBackdropBorderColor(rc[1], rc[2], rc[3], 1)
        n.ring:SetShown(state ~= nil)
        if n.x1 then
            n.x1:SetShown(state == "not")
            n.x2:SetShown(state == "not")
        end
        local taken = e.taken == true and (not n.entryID or e.activeEntryID == n.entryID)
        n.ic:SetDesaturated(not taken)
        local v = n.dim and 0.55 or 1
        n.ic:SetVertexColor(v, v, v)
        n.state = state
    end
    -- connector lines (retail ships them), lit where both ends are picked
    if T.lineHost.CreateLine then
        for _, from in pairs(byID) do
            for _, target in ipairs(from.e.edges or {}) do
                local to = byID[target]
                if to then
                    li = li + 1
                    local ln = T.lines[li]
                    if not ln then
                        ln = T.lineHost:CreateLine(nil, "OVERLAY")
                        T.lines[li] = ln
                    end
                    ln:SetThickness(2)
                    if picked[from.e.nodeID] and picked[target] then
                        ln:SetColorTexture(COL.arc[1], COL.arc[2], COL.arc[3], 0.8)
                    else
                        ln:SetColorTexture(COL.line2[1], COL.line2[2], COL.line2[3], 0.9)
                    end
                    ln:SetStartPoint("TOPLEFT", T.box, from.x, -from.y)
                    ln:SetEndPoint("TOPLEFT", T.box, to.x, -to.y)
                    ln:Show()
                end
            end
        end
    end
    for i = li + 1, #T.lines do T.lines[i]:Hide() end

    -- the picked list beside the trees
    local px = (#cols > 0) and left + 4 or CS.PAD
    local pw = math.max(CS.PICK_MIN, rowW - px - CS.PAD)
    local py = CS.TOP
    T.pickHead:ClearAllPoints()
    T.pickHead:SetPoint("TOPLEFT", T.box, "TOPLEFT", px, -py)
    T.pickHead:SetText(Tr("PICKED"))
    py = py + 16
    for i, p in ipairs(T.picks) do
        local e = picks[i]
        p:SetShown(e ~= nil)
        if e then
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", T.box, "TOPLEFT", px, -py)
            p:SetWidth(pw)
            p.nodeID = e.nodeID
            p.ic:SetTexture(e.icon or 134400)
            local label = e.name
            for _, sp in ipairs(specs) do
                if e.spec == sp.id then label = label .. " (" .. sp.name .. ")" end
            end
            p.name:SetText(label)
            local c = e.excluded and CS.RED or COL.arc
            p.st:SetText(e.excluded and Tr("excluded") or Tr("required"))
            p.st:SetTextColor(c[1], c[2], c[3])
            py = py + CS.PICK_H
        end
    end
    T.pickNone:ClearAllPoints()
    T.pickNone:SetPoint("TOPLEFT", T.box, "TOPLEFT", px, -py)
    T.pickNone:SetText(Tr("None: any build."))
    T.pickNone:SetShown(#picks == 0)
    if #picks == 0 then py = py + 18 end
    T.hint:ClearAllPoints()
    T.hint:SetPoint("TOPLEFT", T.box, "TOPLEFT", px, -(py + 6))
    T.hint:SetWidth(pw)
    T.hint:SetText(Tr("Click: required, again: excluded, again: off."))
    py = py + 6 + math.ceil(T.hint:GetStringHeight() or 12)
    local multi = #Store.TalentList(r) > 1
    T.matchLbl:SetShown(multi)
    T.match:SetShown(multi)
    if multi then
        T.matchLbl:ClearAllPoints()
        T.matchLbl:SetPoint("TOPLEFT", T.box, "TOPLEFT", px, -(py + 10))
        T.matchLbl:SetText(Tr("Match"))
        T.match:ClearAllPoints()
        T.match:SetPoint("LEFT", T.matchLbl, "RIGHT", 8, 0)
        T.match:SetLabel(r.c.talentMode == "any" and "Any one of them" or "All of them")
        py = py + 10 + 19
    end

    local h = math.max(CS.TOP + (#cols > 0 and colH or 18), py) + CS.PAD + 4
    if T.row._h ~= h then
        T.row._h = h
        T.row:SetHeight(h)
        return true
    end
    return false
end

-- Adding a class (or spec) the group or layout above leaves out

-- Every record under a parent: a layout's groups, bars and free icons with
-- each group's members; a group's members.
function CS.Under(p)
    local Store = NS.Store
    if p.type == "layout" then return Store.LayoutDescendants(p) end
    local out = {}
    for _, mid in ipairs(p.members or {}) do
        local rec = Store.Get(mid)
        if rec then out[#out + 1] = rec end
    end
    return out
end

-- Whether a record's own boxes (and the parents between it and p) let the
-- class or spec through: those are the ones a wider p would start loading.
function CS.Grows(x, p, tag, specID)
    local Store = NS.Store
    local own = specID and Store.SpecConditionState(x, tag, specID) or (not specID and Store.ClassConditionState(x, tag))
    if not own then return false end
    for _, q in ipairs(CS.Parents(x)) do
        if q == p then break end
        local ok = specID and Store.SpecConditionState(q, tag, specID) or (not specID and Store.ClassConditionState(q, tag))
        if not ok then return false end
    end
    return true
end

-- The parents leaving it out, and per parent the other records a wider
-- parent would start loading there (never the record itself or its chain).
function CS.AddPlan(r, tag, specID)
    local Store = NS.Store
    local parents = CS.Parents(r)
    local chain = { [r] = true }
    for _, p in ipairs(parents) do chain[p] = true end
    -- what sits in the record follows it
    if r.type == "group" then
        for _, x in ipairs(CS.Under(r)) do chain[x] = true end
    end
    local plan = { r = r, tag = tag, specID = specID, blockers = {}, others = {}, n = 0 }
    for _, p in ipairs(parents) do
        local ok
        if specID then ok = Store.SpecConditionState(p, tag, specID) else ok = Store.ClassConditionState(p, tag) end
        if not ok then
            plan.blockers[#plan.blockers + 1] = p
            local list = {}
            for _, x in ipairs(CS.Under(p)) do
                if not chain[x] and x.c and CS.Grows(x, p, tag, specID) then list[#list + 1] = x end
            end
            plan.others[p] = list
            plan.n = plan.n + #list
        end
    end
    return plan
end

-- Widens every parent that left it out; with keep, each other record that
-- would start loading there is held to where it loads now (one with no class
-- rule of its own gets the parent's old boxes, one with its own loses the
-- added class or spec). The record gains it too when it has boxes of its own.
function CS.ApplyAdd(plan, keep)
    local Store = NS.Store
    local r, tag, specID = plan.r, plan.tag, plan.specID
    local function Copy(t)
        if type(t) ~= "table" then return nil end
        local o = {}
        for k, v in pairs(t) do o[k] = v end
        return o
    end
    for _, p in ipairs(plan.blockers) do
        if keep then
            local oldC, oldS = Copy(p.c.classes), Copy(p.c.specs)
            for _, x in ipairs(plan.others[p] or {}) do
                if CS.Every(x) then
                    x.c.classes, x.c.specs = Copy(oldC), Copy(oldS)
                elseif specID then
                    Store.SetSpecCondition(x, specID, false)
                else
                    Store.SetClassSpecs(x, tag, false)
                end
            end
        end
        if specID then Store.SetSpecCondition(p, specID, true) else Store.SetClassSpecs(p, tag, true) end
    end
    if not CS.Every(r) then
        if specID then Store.SetSpecCondition(r, specID, true) else Store.SetClassSpecs(r, tag, true) end
    end
    Store.Dirty("load")
end

-- The ask: which parents leave it out, the keep box (with how many items it
-- holds back), Cancel on the left, the green Add on the right.
function CS.AskAdd(pg, ctx, tag, specID, label)
    local AT = NS.AT
    local COL = AT.COL
    local r = ctx()
    if not r then return end
    local plan = CS.AddPlan(r, tag, specID)
    if #plan.blockers == 0 then return end
    local d = CS.dialog
    if not d then
        d = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:EnableMouse(true)
        d:SetSize(380, 150)
        AT.Skin(d, COL.box, COL.arc)
        d.title = d:CreateFontString(nil, "OVERLAY")
        d.title:SetFont(AT.FONT, 13, "")
        d.title:SetPoint("TOPLEFT", 14, -14)
        d.title:SetPoint("RIGHT", -14, 0)
        d.title:SetJustifyH("LEFT")
        d.title:SetWordWrap(true)
        d.title:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        d.ask = d:CreateFontString(nil, "OVERLAY")
        d.ask:SetFont(AT.FONT, 12, "")
        d.ask:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -6)
        d.ask:SetPoint("RIGHT", -14, 0)
        d.ask:SetJustifyH("LEFT")
        d.ask:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        d.keep = AT.MakeCheckbox(d)
        d.keep:SetPoint("TOPLEFT", d.ask, "BOTTOMLEFT", 0, -10)
        d.keepFs = d:CreateFontString(nil, "OVERLAY")
        d.keepFs:SetFont(AT.FONT, 12, "")
        d.keepFs:SetPoint("LEFT", d.keep, "RIGHT", 6, 0)
        d.keepFs:SetPoint("RIGHT", d, "RIGHT", -14, 0)
        d.keepFs:SetJustifyH("LEFT")
        d.keepFs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        d.keep:SetScript("OnClick", function() d.keepOn = not d.keepOn; d.keep:SetOn(d.keepOn) end)
        AT.Tooltip(d.keep, "Keep the others", "The other items in it keep loading where they load now; only this one gains the class.")
        d.cancel = AT.MakeSmallButton(d, "Cancel", 86)
        d.cancel:SetPoint("BOTTOMLEFT", 14, 12)
        d.cancel:SetScript("OnClick", function() d:Hide() end)
        d.add = AT.MakeGoButton(d, "Add to layout", 120)
        d.add:SetPoint("BOTTOMRIGHT", -14, 12)
        d:EnableKeyboard(true)
        d:SetScript("OnKeyDown", function(_, key)
            if key == "ESCAPE" then
                d:SetPropagateKeyboardInput(false)
                d:Hide()
            else
                d:SetPropagateKeyboardInput(true)
            end
        end)
        CS.dialog = d
    end
    local names = {}
    for _, p in ipairs(plan.blockers) do names[#names + 1] = CS.ParentName(p) end
    local who = table.concat(names, " " .. Tr("and") .. " ")
    d.title:SetText(Tr("Left out by %s: %s."):format(who, label))
    d.ask:SetText((#plan.blockers > 1 and Tr("Add %s to them too?") or Tr("Add %s to it too?")):format(label))
    local word
    if #plan.blockers > 1 then word = Tr("Add to both")
    elseif plan.blockers[1].type == "layout" then word = Tr("Add to layout")
    else word = Tr("Add to group") end
    d.add:SetLabel(word)
    -- the others are held to the nearest blocker's classes as they are now
    local words = Options.LoadTab and Options.LoadTab.ClassWords and Options.LoadTab.ClassWords(plan.blockers[1]) or ""
    d.keepOn = true
    d.keep:SetOn(true)
    if plan.n == 1 then d.keepFs:SetText(Tr("Keep the other item to %s"):format(words))
    else d.keepFs:SetText(Tr("Keep the other %d items to %s"):format(plan.n, words)) end
    d.keep:SetShown(plan.n > 0)
    d.keepFs:SetShown(plan.n > 0)
    d:SetHeight(plan.n > 0 and 150 or 122)
    d.plan = plan
    d.add:SetScript("OnClick", function()
        CS.ApplyAdd(d.plan, d.keepOn and d.plan.n > 0)
        d:Hide()
        Refresh(pg)
    end)
    local owner = Options.LoadKit and Options.LoadKit.Owner and Options.LoadKit.Owner()
    d:ClearAllPoints()
    d:SetPoint("CENTER", owner or UIParent, "CENTER", 0, 0)
    -- the dialog goes with the window that asked
    if owner and not d._adHooked then
        d._adHooked = true
        owner:HookScript("OnHide", function() d:Hide() end)
    end
    d:Show()
end

-- The rules of the group and layout above: they apply here too

-- One line per parent with rules of a kind: "who" (its other who rules and
-- Never load), "when" (Loads only while) or "never" (Never while).
function CS.Inherited(r, kind)
    local LT, C = Options.LoadTab, NS.Conditions
    local out = {}
    if not (r and LT) then return out end
    for _, p in ipairs(CS.Parents(r)) do
        local words
        if kind == "who" then
            local ex = LT.Extras(p)
            if p.c and p.c.never == true then table.insert(ex, 1, Tr("Never load is on")) end
            if #ex > 0 then words = table.concat(ex, ", ") end
        elseif C then
            local list = kind == "when" and "loadWhen" or "loadNever"
            local w = LT.Words(p, list)
            if LT.CodeIn(p, kind == "when" and "load" or "never") then w[#w + 1] = Tr("its code answers yes") end
            if #w > 0 then
                local all = kind == "when" and C.MatchAll(p, list)
                words = LT.Join(w, all and "and" or "or")
            end
        end
        if words then out[#out + 1] = { p = p, name = CS.ParentName(p), words = words } end
    end
    return out
end

-- The dim lines under a section's own rules.
function CS.InheritRow(pg, ctx, vis, kind)
    local AT = NS.AT
    local COL = AT.COL
    local row = AT.AddRow(pg, 22, function()
        return vis() and #CS.Inherited(ctx(), kind) > 0
    end)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 11, "")
    fs:SetPoint("TOPLEFT", 10, -4)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    row._adInherit, row._adInheritText = kind, fs
    row._sync = function()
        local lines = {}
        for _, e in ipairs(CS.Inherited(ctx(), kind)) do
            lines[#lines + 1] = Tr("From %s: %s."):format(e.name, e.words)
        end
        fs:SetText(table.concat(lines, "\n"))
        local w = row:GetWidth() or 0
        if w < 90 then w = (pg:GetWidth() or 0) - 24 end
        if w > 90 then fs:SetWidth(w - 20) end
        local want = math.max(22, math.floor((fs:GetStringHeight() or 12) + 10))
        if row._h ~= want then
            row._h = want
            row:SetHeight(want)
        end
    end
    return row
end

-- The sentence's words for them: "Also from the Shaman layout: Horde only,
-- while in combat, never while mounted." per parent ("" when none).
function CS.InheritWords(r)
    local out = {}
    for _, p in ipairs(CS.Parents(r)) do
        local parts = {}
        for _, kind in ipairs({ "who", "when", "never" }) do
            for _, e in ipairs(CS.Inherited(r, kind)) do
                if e.p == p then
                    if kind == "who" then parts[#parts + 1] = e.words
                    elseif kind == "when" then parts[#parts + 1] = Tr("while %s"):format(e.words)
                    else parts[#parts + 1] = Tr("never while %s"):format(e.words) end
                end
            end
        end
        if #parts > 0 then out[#out + 1] = Tr("Also from %s: %s."):format(CS.ParentName(p), table.concat(parts, ", ")) end
    end
    return table.concat(out, " ")
end
