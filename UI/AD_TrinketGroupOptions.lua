-- AD_TrinketGroupOptions: a Trinket Group's editor: its Trinkets and Swapping tabs and Appearance > Icons.
-- The group editor in UI\AD_Options.lua calls Options.TrinketGroupRows; the runtime is NS.TrinketGroup.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local TGO = {}
Options.TrinketGroupOptions = TGO

TGO.TABS = { "Trinkets", "Swapping", "Appearance", "Position", "Load Conditions" }
-- the strip translates each name; a one-word name reaches the key list only through a Tr literal
NS.AT.Tr("Trinkets")
NS.AT.Tr("Swapping")
TGO.SECS = { "Icons", "Container", "Visibility" }
TGO.SCREEN = { "wornShow", "bagShow", "bagPlace" }
TGO.ICONS = { "size", "bagSize", "spacing", "slotBadge", "cdNumbers", "notes" }
TGO.RULES = { "auto", "readyAt", "waitBuff", "notDead", "notCasting" }
TGO.ROWS = 12
TGO.ORDER_ROWS = 8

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

-- Every trinket the player wears or carries, worn first.
function TGO.List()
    local t = TG()
    return t and t.Owned() or {}
end

function TGO.UseWord(id)
    local t = TG()
    local u = t and t.UseOf(id)
    if u == false then return NS.AT.Tr("Passive") end
    if u == nil then return "" end
    return NS.AT.Tr("Use")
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

-- Trinkets tab: what shows on screen, then every trinket with its tick, its use and its slot.
local function TrinketRows(pg, G, vis, kit)
    local AT = NS.AT
    local Tr = AT.Tr
    AT.Section(pg, "On Screen", { visibleFn = vis })
    AT.RowDesc(pg, "The Trinket Group module is off: switch it on in Modules to draw this group.", 20, function()
        return vis() and not (TG() and TG().On())
    end)
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, vis, TGO.SCREEN)
    AT.Section(pg, "Bag Trinkets", { visibleFn = vis })
    local any = function() return vis() and #TGO.List() > 0 end
    local head = AT.AddRow(pg, 20, any)
    -- one-word titles go through Tr here so the key list reads them
    local cols = { { Tr("Show"), 10 }, { Tr("Trinket"), 40 }, { Tr("Use"), 290 }, { Tr("Now"), 360 }, { Tr("Goes in"), 430 } }
    for _, c in ipairs(cols) do
        local fs = Text(head, c[2], nil, 11)
        fs:SetText(c[1])
        fs:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
    end
    for i = 1, TGO.ROWS do
        local row = AT.AddRow(pg, 26, function() return vis() and i <= #TGO.List() end)
        local box = AT.MakeCheckbox(row)
        box:SetPoint("LEFT", 10, 0)
        row._art = Art(row, 40)
        row._name = Text(row, 64, 220)
        row._use = Text(row, 290, 66)
        row._now = Text(row, 360, 66)
        row._dd = AT.MakeDropdown(kit.win, row, 110, function()
            return {
                { value = "either", text = Tr("Either slot") },
                { value = "slot13", text = Tr("Slot 1") },
                { value = "slot14", text = Tr("Slot 2") },
            }
        end, function()
            local g, e = G(), TGO.List()[i]
            return (g and e and TG().Conf(g).slotOf[e.id]) or "either"
        end, function(v)
            local g, e = G(), TGO.List()[i]
            if g and e then TG().SetSlotOf(g, e.id, v) end
            AT.LayoutPage(pg)
        end)
        row._dd:SetPoint("LEFT", 430, 0)
        box:SetScript("OnClick", function()
            local g, e = G(), TGO.List()[i]
            if not (g and e) then return end
            TG().SetTracked(g, e.id, not TG().Conf(g).tracked[e.id])
            AT.LayoutPage(pg)
        end)
        row._sync = function()
            local g, e = G(), TGO.List()[i]
            if not (g and e) then return end
            box:SetOn(TG().Conf(g).tracked[e.id] == true)
            row._art:SetTexture(C_Item.GetItemIconByID(e.id))
            row._name:SetText(TG().Name(e.id))
            Quality(row._name, e.id)
            row._use:SetText(TGO.UseWord(e.id))
            row._now:SetText((e.where == "slot13" and Tr("Slot 1")) or (e.where == "slot14" and Tr("Slot 2")) or Tr("Bags"))
            row._dd.Refresh()
        end
    end
    AT.RowDesc(pg, "No trinkets worn or in your bags.", 20, function() return vis() and #TGO.List() == 0 end)
    AT.RowDesc(pg, "Ticked trinkets show by the slots while in your bags. Click one to wear it (in combat it waits); right-click: the other slot.", 34, any)
end

-- Swapping tab: each slot's order, what it wears when none is ready, then the rules.
local function SlotRows(pg, G, vis, kit, slot)
    local AT = NS.AT
    local Tr = AT.Tr
    local function List()
        local g = G()
        return g and TG().OrderFor(g, slot) or {}
    end
    AT.Section(pg, TG() and TG().WORD[slot] or slot, { visibleFn = vis })
    for i = 1, TGO.ORDER_ROWS do
        local row = AT.AddRow(pg, 26, function() return vis() and i <= #List() end)
        local num = Text(row, 10, 16, 11)
        num:SetText(tostring(i))
        num:SetTextColor(AT.COL.dim[1], AT.COL.dim[2], AT.COL.dim[3])
        row._art = Art(row, 30)
        row._name = Text(row, 54, 230)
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
        row._up, row._down = Arrow("up", 300), Arrow("down", 326)
        row._sync = function()
            local id = List()[i]
            if not id then return end
            row._art:SetTexture(C_Item.GetItemIconByID(id))
            row._name:SetText(TG().Name(id))
            Quality(row._name, id)
            row._up:SetAlpha(i > 1 and 1 or 0.35)
            row._down:SetAlpha(i < #List() and 1 or 0.35)
        end
    end
    AT.RowDesc(pg, "No use trinket goes in this slot. Tick one on the Trinkets tab.", 20, function()
        return vis() and #List() == 0
    end)
    AT.RowDropdown(pg, kit.win, "When none is ready", function()
        local g = G()
        return (g and TG().Conf(g).fallback[slot]) or 0
    end, function(v)
        local g = G()
        if g then TG().SetFallback(g, slot, (v ~= 0) and v or nil) end
        AT.LayoutPage(pg)
    end, function()
        local out = { { value = 0, text = Tr("Keep what is worn") } }
        local g = G()
        for _, e in ipairs(TGO.List()) do
            if g and TG().Conf(g).tracked[e.id] and TG().UseOf(e.id) == false then
                out[#out + 1] = { value = e.id, text = TG().Name(e.id) }
            end
        end
        return out
    end, vis)
end

function Options.TrinketGroupRows(pg, ctx, tabFn, kit)
    local AT = NS.AT
    local function G()
        local g = ctx()
        return (g and g.groupKind == "trinket" and TG()) and g or nil
    end
    local function OnTab(name)
        return function() return tabFn() == name and G() ~= nil end
    end
    TrinketRows(pg, G, OnTab("Trinkets"), kit)
    Options.BuildYield()
    local swapVis = OnTab("Swapping")
    SlotRows(pg, G, swapVis, kit, "slot13")
    SlotRows(pg, G, swapVis, kit, "slot14")
    AT.Section(pg, "Rules", { visibleFn = swapVis })
    kit.SectionRows(pg, "iconGroup", "trinketSwap", G, swapVis, TGO.RULES)
    Options.BuildYield()
    local iconsVis = function() return tabFn() == "Appearance" and G() ~= nil and kit.subFn() == "Icons" end
    AT.Section(pg, "Icons", { visibleFn = iconsVis })
    kit.SectionRows(pg, "iconGroup", "trinketGroup", G, iconsVis, TGO.ICONS)
    Options.LookBlock("iconGroup", "Appearance", "Icons", "trinketGroup", TGO.ICONS, "Icons")
    kit.PushBar(pg, G, "trinketGroup", iconsVis, TGO.ICONS)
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
