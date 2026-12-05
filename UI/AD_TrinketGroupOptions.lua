-- AD_TrinketGroupOptions: a Trinket Group's editor: its Trinkets and Swapping tabs and Appearance > Layout.
-- The group editor in UI\AD_Options.lua calls Options.TrinketGroupRows; the runtime is NS.TrinketGroup. The worn
-- slots and bag trinkets are icons of the group, edited in the icon editor every icon has.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local TGO = {}
Options.TrinketGroupOptions = TGO

TGO.TABS = { "Trinkets", "Swapping", "Appearance", "Position", "Load Conditions" }
TGO.SECS = { "Layout", "Container", "Visibility" }
TGO.SWAP_SUBS = { "Slots", "While", "Rules" }
-- the strips translate each name; a one-word name reaches the key list only through a Tr literal
NS.AT.Tr("Trinkets")
NS.AT.Tr("Swapping")
NS.AT.Tr("Slots")
NS.AT.Tr("While")
NS.AT.Tr("Layout")
NS.AT.Tr("Equipped")
NS.AT.Tr("Bags")
TGO.LAYOUT = { "dir", "wornShow", "bagShow", "bagPlace", "bagOffX", "bagOffY", "spacing", "size", "bagSize",
    "slotBadge", "notes" }
TGO.RULES = { "auto", "readyAt", "waitBuff", "notDead", "notCasting" }
TGO.ROWS = 14
TGO.ORDER_ROWS = 6
TGO.WHILE_ROWS = 6
TGO.INK = { ready = { 0.44, 0.80, 0.50 }, wait = { 0.66, 0.72, 0.80 }, away = { 0.94, 0.54, 0.59 } }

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

function TGO.SwapSub()
    local ui = Options.ui
    local s = ui and ui.trinketSwapSub
    for _, x in ipairs(TGO.SWAP_SUBS) do
        if x == s then return s end
    end
    return "Slots"
end

local prevSubs = Options.GroupSubsFor
function Options.GroupSubsFor(g, tab)
    if g and g.groupKind == "trinket" and tab == "Swapping" then
        return { list = TGO.SWAP_SUBS, pick = TGO.SwapSub(), set = function(n)
            if Options.ui then Options.ui.trinketSwapSub = n end
        end }
    end
    if prevSubs then return prevSubs(g, tab) end
    return nil
end

local function TG() return NS.TrinketGroup end

-- The group's strip: "Equipped" over Slot 1 and Slot 2 (marked 1 and 2), then after a gap "Bags" over its bag
-- trinkets, the ones in the bags first; one worn now or not carried is faded (its look shows while it is in the bags).
local prevMarks = Options.StripMarksFor
function Options.StripMarksFor(g, icons)
    if not (g and g.groupKind == "trinket" and TG()) then
        if prevMarks then return prevMarks(g, icons) end
        return nil
    end
    local t = TG()
    local m = t.Members(g)
    local out = { list = {} }
    for i, slot in ipairs(t.SLOTS) do
        if m[slot] then
            out.list[#out.list + 1] = m[slot]
            out[m[slot].id] = { badge = tostring(i), caption = (#out.list == 1) and "Equipped" or nil }
        end
    end
    local items = {}
    for id, rec in pairs(m.items) do items[#items + 1] = { rec = rec, bag = t.Where(id) == "bag", name = t.Name(id) } end
    table.sort(items, function(a, b)
        if a.bag ~= b.bag then return a.bag end
        return a.name < b.name
    end)
    for i, e in ipairs(items) do
        out.list[#out.list + 1] = e.rec
        out[e.rec.id] = { gap = i == 1, caption = (i == 1) and "Bags" or nil, dim = not e.bag }
    end
    return out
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
            if not seen[id] then away[#away + 1] = { id = id, where = "away" } end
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
    for _, d in ipairs((NS.Conditions and NS.Conditions.VOCAB) or {}) do
        if d.key == key then return NS.AT.Tr(d.text) end
    end
    return key
end

-- Trinkets tab: every trinket with its tick, its use, where it is and its slot.
local function TrinketRows(pg, G, vis, kit)
    local AT = NS.AT
    local Tr = AT.Tr
    AT.Section(pg, "Trinkets To Track", { visibleFn = vis })
    AT.RowDesc(pg, "The Trinket Group module is off: switch it on in Modules to draw this group.", 20, function()
        return vis() and not (TG() and TG().On())
    end)
    local any = function() return vis() and #TGO.List(G()) > 0 end
    local head = AT.AddRow(pg, 20, any)
    -- one-word titles go through Tr here so the key list reads them
    local cols = { { Tr("Show"), 10 }, { Tr("Trinket"), 40 }, { Tr("Use"), 290 }, { Tr("Now"), 360 }, { Tr("Goes in"), 450 } }
    for _, c in ipairs(cols) do
        local fs = Text(head, c[2], nil, 11)
        fs:SetText(c[1])
        fs:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
    end
    for i = 1, TGO.ROWS do
        local function E() return TGO.List(G())[i] end
        local row = AT.AddRow(pg, 26, function() return vis() and E() ~= nil end)
        local box = AT.MakeCheckbox(row)
        box:SetPoint("LEFT", 10, 0)
        row._art = Art(row, 40)
        row._name = Text(row, 64, 220)
        row._use = Text(row, 290, 66)
        row._now = Text(row, 360, 86)
        row._dd = AT.MakeDropdown(kit.win, row, 110, function()
            return {
                { value = "either", text = Tr("Either slot") },
                { value = "slot13", text = Tr("Slot 1") },
                { value = "slot14", text = Tr("Slot 2") },
            }
        end, function()
            local g, e = G(), E()
            return (g and e and TG().Conf(g).slotOf[e.id]) or "either"
        end, function(v)
            local g, e = G(), E()
            if g and e then TG().SetSlotOf(g, e.id, v) end
            AT.LayoutPage(pg)
        end)
        row._dd:SetPoint("LEFT", 450, 0)
        box:SetScript("OnClick", function()
            local g, e = G(), E()
            if not (g and e) then return end
            TG().SetTracked(g, e.id, not TG().Tracked(g)[e.id])
            AT.LayoutPage(pg)
        end)
        row._sync = function()
            local g, e = G(), E()
            if not (g and e) then return end
            box:SetOn(TG().Tracked(g)[e.id] == true)
            row._art:SetTexture(TG().Art(e.id))
            row._name:SetText(TG().Name(e.id))
            Quality(row._name, e.id)
            row._use:SetText(TGO.UseWord(e.id))
            row._now:SetText(TGO.WhereWord(e.where))
            Ink(row._now, e.where == "away" and "away" or "wait")
            row._dd.Refresh()
        end
    end
    AT.RowDesc(pg, "No trinkets worn or in your bags.", 20, function() return vis() and not any() end)
    AT.RowDesc(pg, "Ticked trinkets show by the slots while in your bags. Click one to wear it (in combat it waits); right-click: the other slot.", 34, any)
end

-- Swapping > Slots: add a trinket by its item ID, then each slot: what it wears, its use trinkets in order with
-- where each is, and the passive it wears while those are on cooldown.
local function AddRows(pg, G, vis)
    local AT = NS.AT
    local Tr = AT.Tr
    AT.Section(pg, "Add a Trinket", { visibleFn = vis })
    local row = AT.RowInput(pg, "Item ID", function() return TGO.idText or "" end,
        function(v) TGO.idText = v end, vis, nil, "For one in your bank, too", true)
    local add = AT.MakeGoButton(row, "+ Add", 70)
    add:SetPoint("LEFT", row._colCtrl, "RIGHT", 8, 0)
    add:SetScript("OnClick", function()
        local g = G()
        if not g then return end
        local res, id = TG().AddByID(g, TGO.idText)
        local name = id and TG().Name(id) or ""
        if res == "added" then
            TGO.idNote, TGO.idInk = Tr("%s added."):format(name), "ready"
            TGO.idText = ""
        elseif res == "already" then
            TGO.idNote, TGO.idInk = Tr("%s is already in the group."):format(name), "wait"
        elseif res == "notTrinket" then
            TGO.idNote, TGO.idInk = Tr("%s is not a trinket."):format(name), "away"
        else
            TGO.idNote, TGO.idInk = Tr("Type a trinket's item ID."), "away"
        end
        AT.LayoutPage(pg)
    end)
    local note = AT.AddRow(pg, 20, function() return vis() and TGO.idNote ~= nil end)
    note._fs = Text(note, 10, 600)
    note._sync = function()
        note._fs:SetText(TGO.idNote or "")
        Ink(note._fs, TGO.idInk)
    end
end

local function SlotRows(pg, G, vis, kit, slot)
    local AT = NS.AT
    local Tr = AT.Tr
    local function List()
        local g = G()
        return g and TG().OrderFor(g, slot) or {}
    end
    AT.Section(pg, TG() and TG().WORD[slot] or slot, { visibleFn = vis })
    local now = AT.AddRow(pg, 22, vis)
    now._fs = Text(now, 10, 600)
    now._sync = function()
        local cur = TG().Worn(slot)
        if not cur then
            now._fs:SetText(Tr("Nothing worn here"))
            Ink(now._fs, "away")
            return
        end
        local words, key = TG().StateOf(G(), cur, slot)
        now._fs:SetText(Tr("Wearing %s: %s"):format(TG().Name(cur), words))
        Ink(now._fs, key)
    end
    AT.RowDesc(pg, "Use trinkets, the first ready one goes on:", 18, vis)
    for i = 1, TGO.ORDER_ROWS do
        local row = AT.AddRow(pg, 26, function() return vis() and i <= #List() end)
        local num = Text(row, 10, 16, 11)
        num:SetText(tostring(i))
        num:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
        row._art = Art(row, 30)
        row._name = Text(row, 54, 210)
        row._state = Text(row, 270, 190, 11)
        local function Arrow(dir, x)
            local b = AT.MakeSmallButton(row, "", 22)
            b:SetPoint("LEFT", x, 0)
            local ch = AT.MakeChevron(b)
            ch:SetPoint("CENTER")
            ch:SetDir(dir)
            b:SetScript("OnClick", function()
                local g, id = G(), List()[i]
                if g and id then TG().Move(g, slot, id, dir == "up" and -1 or 1) end
                AT.LayoutPage(pg)
            end)
            return b
        end
        row._up, row._down = Arrow("up", 470), Arrow("down", 496)
        row._sync = function()
            local id = List()[i]
            if not id then return end
            row._art:SetTexture(TG().Art(id))
            row._name:SetText(TG().Name(id))
            Quality(row._name, id)
            local words, key = TG().StateOf(G(), id, slot)
            row._state:SetText(words)
            Ink(row._state, key)
            row._up:SetAlpha(i > 1 and 1 or 0.35)
            row._down:SetAlpha(i < #List() and 1 or 0.35)
        end
    end
    AT.RowDesc(pg, "None: this slot keeps its passive trinket.", 20, function() return vis() and #List() == 0 end)
    AT.RowDesc(pg, "Passive, worn while those are on cooldown:", 18, vis)
    local p = AT.AddRow(pg, 26, vis)
    p._art = Art(p, 30)
    p._name = Text(p, 54, 210)
    p._state = Text(p, 270, 190, 11)
    p._dd = AT.MakeDropdown(kit.win, p, 160, function()
        local out = { { value = 0, text = Tr("Keep what is worn") } }
        local g = G()
        local seen = {}
        for _, e in ipairs(TGO.List(g)) do
            if TG().UseOf(e.id) == false and not seen[e.id] then
                seen[e.id] = true
                out[#out + 1] = { value = e.id, text = TG().Name(e.id) }
            end
        end
        return out
    end, function()
        local g = G()
        return (g and TG().Conf(g).fallback[slot]) or 0
    end, function(v)
        local g = G()
        if g then
            TG().SetFallback(g, slot, (v ~= 0) and v or nil)
            if v ~= 0 and not TG().Tracked(g)[v] then TG().SetTracked(g, v, true) end
        end
        AT.LayoutPage(pg)
    end)
    p._dd:SetPoint("LEFT", 470, 0)
    p._sync = function()
        local g = G()
        local fb = g and TG().Conf(g).fallback[slot]
        p._art:SetShown(fb ~= nil)
        if fb then
            p._art:SetTexture(TG().Art(fb))
            p._name:SetText(TG().Name(fb))
            Quality(p._name, fb)
            local words, key = TG().StateOf(g, fb, slot)
            p._state:SetText(words)
            Ink(p._state, key)
        else
            p._name:SetText(Tr("Keep what is worn"))
            p._name:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
            p._state:SetText("")
        end
        p._dd.Refresh()
    end
    AT.RowDesc(pg, "Take it out of your bank: the group can only swap in what you carry.", 20, function()
        local g = G()
        local fb = g and TG().Conf(g).fallback[slot]
        return vis() and fb ~= nil and TG().Where(fb) == "away"
    end)
end

-- Swapping > While: a trinket worn in a slot while a condition holds; the slot's own trinket comes back after.
local function WhileRows(pg, G, vis, kit)
    local AT = NS.AT
    local Tr = AT.Tr
    local function Rules()
        local g = G()
        return g and TG().Conf(g).whileRules or {}
    end
    AT.Section(pg, "Wear While", { visibleFn = vis })
    AT.RowDesc(pg, "Out of combat, like every swap; the slot's own trinket comes back when the condition ends.", 20, vis)
    for i = 1, TGO.WHILE_ROWS do
        local row = AT.AddRow(pg, 28, function() return vis() and Rules()[i] ~= nil end)
        local rm = AT.MakeDangerButton(row, "Remove", 66)
        rm:SetPoint("LEFT", 10, 0)
        rm:SetScript("OnClick", function()
            local g = G()
            if g then TG().RemoveWhile(g, i) end
            AT.LayoutPage(pg)
        end)
        row._art = Art(row, 84)
        row._name = Text(row, 108, 180)
        local inW = Text(row, 292, 20, 11)
        inW:SetText(Tr("in"))
        row._slot = AT.MakeDropdown(kit.win, row, 80, function()
            return { { value = "slot13", text = Tr("Slot 1") }, { value = "slot14", text = Tr("Slot 2") } }
        end, function() local r = Rules()[i] return r and r.slot or "slot13" end, function(v)
            local g = G()
            if g then TG().SetWhile(g, i, "slot", v) end
            AT.LayoutPage(pg)
        end)
        row._slot:SetPoint("LEFT", 314, 0)
        local whileW = Text(row, 400, 40, 11)
        whileW:SetText(Tr("while"))
        row._when = AT.MakeDropdown(kit.win, row, 130, function()
            local out = {}
            local t = TG()
            for _, k in ipairs(t and t.WHILE or {}) do out[#out + 1] = { value = k, text = TGO.WhenWord(k) } end
            return out
        end, function() local r = Rules()[i] return r and r.when or "mounted" end, function(v)
            local g = G()
            if g then TG().SetWhile(g, i, "when", v) end
            AT.LayoutPage(pg)
        end)
        row._when:SetPoint("LEFT", 440, 0)
        row._state = Text(row, 580, 170, 11)
        row._sync = function()
            local r = Rules()[i]
            if not r then return end
            row._art:SetTexture(TG().Art(r.id))
            row._name:SetText(TG().Name(r.id))
            Quality(row._name, r.id)
            row._slot.Refresh()
            row._when.Refresh()
            local w = TG().Where(r.id)
            if w == r.slot then
                row._state:SetText(Tr("Worn now"))
                Ink(row._state, "ready")
            elseif w == "away" then
                row._state:SetText(Tr("Not in bags"))
                Ink(row._state, "away")
            else
                row._state:SetText(Tr("Waits in bags"))
                Ink(row._state, "wait")
            end
        end
    end
    AT.RowDesc(pg, "No trinket is worn on a condition yet.", 20, function() return vis() and #Rules() == 0 end)
    local add = AT.AddRow(pg, 30, function() return vis() and #Rules() < TGO.WHILE_ROWS end)
    local lbl = AT.RowLabel(add, "Add a trinket")
    local dd = AT.MakeDropdown(kit.win, add, 220, function()
        local out = {}
        for _, e in ipairs(TGO.List(G())) do out[#out + 1] = { value = e.id, text = TG().Name(e.id) } end
        return out
    end, function()
        local list = TGO.List(G())
        if TGO.whilePick == nil and list[1] then TGO.whilePick = list[1].id end
        return TGO.whilePick
    end, function(v) TGO.whilePick = v end)
    dd:SetPoint("LEFT", add._ctrlX, 0)
    local go = AT.MakeGoButton(add, "+ Add", 70)
    go:SetPoint("LEFT", dd, "RIGHT", 8, 0)
    go:SetScript("OnClick", function()
        local g = G()
        if g and TGO.whilePick then TG().AddWhile(g, TGO.whilePick) end
        AT.LayoutPage(pg)
    end)
    add._colLabel, add._colCtrl = lbl, dd
    add._sync = dd.Refresh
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
    end, vis)
    AT.Tooltip(prow, "Hide passive trinkets", "Hidden ones stay tracked, so they still swap in. A hidden slot keeps its spot.")
    kit.PushBar(pg, G, "trinketGroup", vis, TGO.LAYOUT)
end

function Options.TrinketGroupRows(pg, ctx, tabFn, kit)
    local function G()
        local g = ctx()
        return (g and g.groupKind == "trinket" and TG()) and g or nil
    end
    local function OnTab(name)
        return function() return tabFn() == name and G() ~= nil end
    end
    local function OnSub(name)
        return function() return tabFn() == "Swapping" and G() ~= nil and TGO.SwapSub() == name end
    end
    TrinketRows(pg, G, OnTab("Trinkets"), kit)
    Options.BuildYield()
    local slots = OnSub("Slots")
    AddRows(pg, G, slots)
    SlotRows(pg, G, slots, kit, "slot13")
    SlotRows(pg, G, slots, kit, "slot14")
    Options.BuildYield()
    WhileRows(pg, G, OnSub("While"), kit)
    local rules = OnSub("Rules")
    NS.AT.Section(pg, "Rules", { visibleFn = rules })
    kit.SectionRows(pg, "iconGroup", "trinketSwap", G, rules, TGO.RULES)
    Options.BuildYield()
    LayoutRows(pg, G, function() return tabFn() == "Appearance" and G() ~= nil and kit.subFn() == "Layout" end, kit)
end

-- The module: on until switched off; off, Add > Group has no Trinket Group and none draws.
local MOD = Options.Modules
if MOD then
    MOD.Register({
        key = "trinketGroup",
        switch = "trinketGroup",
        name = "Trinket Group",
        desc = "A group of your two trinket slots and the bag trinkets you pick: click one to wear it.",
        -- two worn slots, a smaller bag trinket over them
        glyph = {
            { 1, 9, 8, 2, "arc" }, { 1, 17, 8, 2, "arc" }, { 1, 9, 2, 10, "arc" }, { 7, 9, 2, 10, "arc" },
            { 11, 9, 8, 2, "arc" }, { 11, 17, 8, 2, "arc" }, { 11, 9, 2, 10, "arc" }, { 17, 9, 2, 10, "arc" },
            { 7, 1, 6, 6, "dim" },
        },
        isOn = function() return NS.Store.GetSetting("trinketGroup") ~= false end,
        setOn = function(v)
            NS.Store.SetSetting("trinketGroup", v and true or false)
            Options.RefreshAll()
        end,
        build = function(pg, m)
            local AT = NS.AT
            AT.Section(pg, m.name)
            local row = AT.RowToggle(pg, "Trinket Group", m.isOn, m.setOn, MOD.Always,
                "Adds the Trinket Group to Add > Group. Off, no Trinket Group draws or swaps.")
            MOD.Stamp(row, m, m.switch, "bool", MOD.Always, true)
            AT.RowDesc(pg, "Make one from Add > Group > Trinket Group, inside any layout.", 20, m.isOn)
        end,
    })
end
