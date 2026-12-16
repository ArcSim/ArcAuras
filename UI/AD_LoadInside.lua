-- AD_LoadInside: a layout's Load Conditions tab, second view: everything the layout holds, each one's load rules in words, and Copy / Turn on / Clear for the ticked ones.
-- AD_LoadTab's LT.Rows calls LI.Rows for layouts behind a nil check; every write goes through NS.Store.
-- Load rules are saved data and plain reads, so nothing here touches a secret value.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local LI = {}
Options.LoadInside = LI

LI.ROW_H = 24
LI.ROWS = 10
LI.HEAD_H = 24
LI.CHIPS_H = 30
LI.FOOT_H = 40
LI.NAME_W = 230
LI.COUNT_W = 44
-- per page: which view, the chip, the ticks, the Copy source, and with icons
LI.mode, LI.chip, LI.ticks, LI.src, LI.withIcons, LI.forId = {}, {}, {}, {}, {}, {}

-- The fade layer (Visibility) and the item's own code stay where they are:
-- only load rules are copied or cleared.
LI.KEEP = { showWhen = true, showWhenAll = true, fadeWhen = true, fadeWhenAll = true, fadeAlpha = true,
    fadeTime = true, fadeDelay = true, rangeMode = true, rangeSpell = true, code = true }

local function Tr(s) return NS.AT.Tr(s) end
local function Copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Copy(x) end
    return out
end

function LI.Mode(pg) return LI.mode[pg] or "own" end

-- What the layout holds, in the panel's order: groups, free icons, bars.
function LI.Members(layout)
    return layout and NS.Store.MembersOf(layout) or {}
end

-- A record's load rules alone, copied: never its Never load (Copy turns targets on).
function LI.LoadRules(rec)
    local out = {}
    for k, v in pairs(rec.c or {}) do
        if not LI.KEEP[k] and k ~= "never" then out[k] = Copy(v) end
    end
    return out
end

-- Replaces a record's load rules with rules (nil: none, the layout decides).
function LI.SetRules(rec, rules)
    local c = rec.c
    for k in pairs(c) do
        if not LI.KEEP[k] then c[k] = nil end
    end
    for k, v in pairs(rules or {}) do c[k] = Copy(v) end
end

-- Why a member can never load inside this layout, or nil: the two rule sets
-- leave no class / spec, character or faction they both allow.
function LI.Conflict(layout, rec)
    local Store = NS.Store
    local lc, rc = layout.c or {}, rec.c or {}
    local specless = Store.Specless and Store.Specless()
    local meet = false
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if specless or #cls.specs == 0 then
            if Store.ClassConditionState(layout, cls.tag) and Store.ClassConditionState(rec, cls.tag) then meet = true end
        else
            for _, sp in ipairs(cls.specs) do
                if Store.SpecConditionState(layout, cls.tag, sp.id) and Store.SpecConditionState(rec, cls.tag, sp.id) then
                    meet = true
                end
            end
        end
        if meet then break end
    end
    if not meet and #Store.ClassSpecMatrix() > 0 then
        return specless and "Can never load: no class fits both it and the layout."
            or "Can never load: no class or spec fits both it and the layout."
    end
    local function Disjoint(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return false end
        for k in pairs(a) do if b[k] then return false end end
        return true
    end
    if Disjoint(lc.chars, rc.chars) then return "Can never load: no character fits both it and the layout." end
    if Disjoint(lc.factions, rc.factions) then return "Can never load: no faction fits both it and the layout." end
    return nil
end

-- The chips: All, Switched off, Can never load (when any), then each spec
-- (each class on a spec-less realm) a member is limited to.
function LI.Chips(layout)
    local Store = NS.Store
    local members = LI.Members(layout)
    local out = { { key = "all", text = "All", n = #members } }
    local off, bad = 0, 0
    for _, m in ipairs(members) do
        if m.c and m.c.never == true then off = off + 1 end
        if LI.Conflict(layout, m) then bad = bad + 1 end
    end
    out[#out + 1] = { key = "off", text = "Switched off", n = off, warn = true }
    if bad > 0 then out[#out + 1] = { key = "bad", text = "Can never load", n = bad, warn = true } end
    local specless = Store.Specless and Store.Specless()
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        local parts = (specless or #cls.specs == 0) and { { id = cls.tag, name = cls.name } } or cls.specs
        for _, sp in ipairs(parts) do
            local n = 0
            for _, m in ipairs(members) do
                local c = m.c or {}
                local limited = specless and c.classes or c.specs
                local on = specless and Store.ClassConditionState(m, cls.tag) or (not specless and Store.SpecConditionState(m, cls.tag, sp.id))
                if limited and on then n = n + 1 end
            end
            if n > 0 and #out < 9 then out[#out + 1] = { key = "s:" .. tostring(sp.id), text = sp.name, n = n, raw = true, tag = cls.tag, id = sp.id } end
        end
    end
    return out
end

function LI.Matches(layout, m, chip)
    local Store = NS.Store
    if chip == nil or chip.key == "all" then return true end
    if chip.key == "off" then return m.c ~= nil and m.c.never == true end
    if chip.key == "bad" then return LI.Conflict(layout, m) ~= nil end
    local c = m.c or {}
    if Store.Specless and Store.Specless() then return c.classes ~= nil and Store.ClassConditionState(m, chip.tag) end
    return c.specs ~= nil and Store.SpecConditionState(m, chip.tag, chip.id)
end

-- The rows the table shows now, and the chip in use (the saved key may be gone).
function LI.Shown(pg, layout)
    local chips = LI.Chips(layout)
    local key = LI.chip[pg]
    if key == nil then
        -- opens on what needs a look: switched off first, then can never load
        key = (chips[2].n > 0 and "off") or (chips[3] and chips[3].key == "bad" and "bad") or "all"
    end
    local chip
    for _, ch in ipairs(chips) do if ch.key == key then chip = ch end end
    chip = chip or chips[1]
    local out = {}
    for _, m in ipairs(LI.Members(layout)) do
        if LI.Matches(layout, m, chip) then out[#out + 1] = m end
    end
    return out, chips, chip
end

-- The ticked records still in the layout, and the icons of the ticked groups.
function LI.Ticked(pg, layout)
    local Store = NS.Store
    local recs, icons = {}, {}
    local ticks = LI.ticks[pg] or {}
    for _, m in ipairs(LI.Members(layout)) do
        if ticks[m.id] then
            recs[#recs + 1] = m
            if m.type == "group" then
                for _, ic in ipairs(Store.IconsOf(m)) do icons[#icons + 1] = ic end
            end
        end
    end
    return recs, icons
end

function LI.SourceItems(layout)
    local out = { { value = "layout", text = "This layout" } }
    for _, m in ipairs(LI.Members(layout)) do
        if m.type == "group" then out[#out + 1] = { value = m.id, text = m.name or "?", raw = true } end
    end
    return out
end

function LI.Source(pg, layout)
    local v = LI.src[pg]
    if v and v ~= "layout" then
        local rec = NS.Store.Get(v)
        if rec and NS.Store.LayoutOf(rec) == layout then return rec end
    end
    LI.src[pg] = "layout"
    return layout
end

-- The actions on the ticked rows (and their icons when asked, for Copy and Clear)
function LI.DoCopy(pg, layout)
    local recs, icons = LI.Ticked(pg, layout)
    local rules = LI.LoadRules(LI.Source(pg, layout))
    for _, r in ipairs(recs) do LI.SetRules(r, rules) end
    if LI.withIcons[pg] then for _, ic in ipairs(icons) do LI.SetRules(ic, rules) end end
    NS.Store.Dirty("load")
end

function LI.DoClear(pg, layout)
    local recs, icons = LI.Ticked(pg, layout)
    for _, r in ipairs(recs) do LI.SetRules(r, nil) end
    if LI.withIcons[pg] then for _, ic in ipairs(icons) do LI.SetRules(ic, nil) end end
    NS.Store.Dirty("load")
end

function LI.DoTurnOn(pg, layout)
    local recs = LI.Ticked(pg, layout)
    for _, r in ipairs(recs) do NS.Store.SetNever(r, false) end
end

-- What a Copy or Clear will replace, said on its button's tooltip.
function LI.ReplaceWords(pg, layout)
    local recs, icons = LI.Ticked(pg, layout)
    local n = #recs + (LI.withIcons[pg] and #icons or 0)
    return Tr("Replaces the load conditions of %d items. Their Visibility and Custom Code stay."):format(n)
end

local function Refresh(pg)
    NS.AT.LayoutPage(pg)
    Options.RefreshAll()
end

-- The switch under the card: this layout's own rules, or what it holds.
function LI.Rows(pg, ctx, vis)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local sw = AT.AddRow(pg, 32, vis)
    local own = AT.MakeSmallButton(sw, "This layout", 110)
    own:SetPoint("LEFT", 0, 0)
    local inside = AT.MakeSmallButton(sw, "", 150)
    inside:SetPoint("LEFT", own, "RIGHT", 6, 0)
    local offTag = CreateFrame("Frame", nil, sw, "BackdropTemplate")
    offTag:SetHeight(16)
    offTag.fs = offTag:CreateFontString(nil, "OVERLAY")
    offTag.fs:SetFont(AT.FONT, 10, "")
    offTag.fs:SetPoint("CENTER", 0, 0)
    offTag:SetPoint("LEFT", inside, "RIGHT", 8, 0)
    local function Paint(b, on)
        local fill, edge, ink = COL.btn, COL.steel, COL.dim
        if on then fill, edge, ink = COL.sel, COL.arc, COL.ink end
        b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
        b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
        b.fs:SetTextColor(ink[1], ink[2], ink[3])
    end
    own:SetScript("OnClick", function() LI.mode[pg] = "own"; Refresh(pg) end)
    inside:SetScript("OnClick", function() LI.mode[pg] = "inside"; Refresh(pg) end)
    AT.Tooltip(own, "This layout", "Where the layout itself loads.")
    AT.Tooltip(inside, "Inside it", "Everything the layout holds, with its load conditions: copy, turn on or clear them for many at once.")
    own:HookScript("OnLeave", function() Paint(own, LI.Mode(pg) == "own") end)
    inside:HookScript("OnLeave", function() Paint(inside, LI.Mode(pg) == "inside") end)
    sw._adOwn, sw._adInside, sw._adOffTag = own, inside, offTag
    sw._adSearch = function() return { "This layout", "Inside it", "Switched off", "Copy from" } end
    sw._sync = function()
        local l = ctx()
        if not l then return end
        if LI.forId[pg] ~= l.id then
            LI.forId[pg], LI.ticks[pg], LI.chip[pg], LI.src[pg] = l.id, {}, nil, nil
        end
        own:SetLabel(Tr("This layout"), 110)
        inside:SetLabel(Tr("Inside it (%d)"):format(#LI.Members(l)), 130)
        Paint(own, LI.Mode(pg) == "own")
        Paint(inside, LI.Mode(pg) == "inside")
        local n = Options.OffCount and Options.OffCount(l) or 0
        offTag:SetShown(n > 0)
        if n > 0 then
            offTag.fs:SetText(Tr("%d off"):format(n))
            AT.PaintPill(offTag, offTag.fs, AT.Mute(COL.danger), 0.7)
            offTag:SetWidth((offTag.fs:GetStringWidth() or 20) + 12)
        end
    end
    LI.TableRow(pg, ctx, function() return vis() and LI.Mode(pg) == "inside" end)
    return sw
end

-- The table: chips, a header with tick-all, the list (it scrolls inside), the action bar.
function LI.TableRow(pg, ctx, vis)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local listH = LI.ROWS * LI.ROW_H
    local row = AT.AddRow(pg, LI.CHIPS_H + LI.HEAD_H + listH + 8 + LI.FOOT_H, vis)
    row._adChips = {}
    -- header
    local head = CreateFrame("Frame", nil, row, "BackdropTemplate")
    head:SetHeight(LI.HEAD_H)
    AT.Skin(head, COL.head, COL.line)
    local all = AT.MakeCheckbox(head)
    all:SetPoint("LEFT", 8, 0)
    local function Cap(text, x)
        local fs = head:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 10, "")
        fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        fs:SetPoint("LEFT", x, 0)
        fs._key = text
        return fs
    end
    local capName = Cap("INSIDE", 34)
    local capRule = Cap("ITS LOAD CONDITIONS", 34 + LI.NAME_W + 10)
    local capN = head:CreateFontString(nil, "OVERLAY")
    capN:SetFont(AT.FONT, 10, "")
    capN:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    capN:SetPoint("RIGHT", -14, 0)
    -- the list
    local host, content = AT.MakeScroll(row)
    host:SetHeight(listH)
    -- the header and the list under the chips, which take `top`
    local function Place(top)
        if row._adTop == top then return end
        row._adTop = top
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 0, -top)
        head:SetPoint("TOPRIGHT", 0, -top)
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", 0, -(top + LI.HEAD_H))
        host:SetPoint("TOPRIGHT", 0, -(top + LI.HEAD_H))
        row._h = top + LI.HEAD_H + listH + 8 + LI.FOOT_H
        row:SetHeight(row._h)
    end
    Place(LI.CHIPS_H)
    local well = CreateFrame("Frame", nil, row, "BackdropTemplate")
    well:SetAllPoints(host)
    well:SetFrameLevel(math.max(0, host:GetFrameLevel() - 1))
    AT.Skin(well, COL.well, COL.line)
    row._adPool, row._adHost, row._adContent = {}, host, content
    local empty = content:CreateFontString(nil, "OVERLAY")
    empty:SetFont(AT.FONT, 11, "")
    empty:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    empty:SetPoint("TOPLEFT", 10, -8)
    -- the action bar
    local foot = CreateFrame("Frame", nil, row, "BackdropTemplate")
    foot:SetPoint("BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", 0, 0)
    foot:SetHeight(LI.FOOT_H)
    AT.Skin(foot, COL.panel, COL.line2)
    local count = foot:CreateFontString(nil, "OVERLAY")
    count:SetFont(AT.FONT, 11, "")
    count:SetPoint("LEFT", 10, 0)
    local fromW = foot:CreateFontString(nil, "OVERLAY")
    fromW:SetFont(AT.FONT, 11, "")
    fromW:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    fromW:SetPoint("LEFT", 84, 0)
    -- the list opens on the window: the page would clip it under this last row
    local lk = Options.LoadKit
    local ddOwner = (lk and lk.Owner and lk.Owner()) or foot
    local dd = AT.MakeDropdown(ddOwner, foot, 170, function() return LI.SourceItems(ctx()) end,
        function() return LI.src[pg] or "layout" end,
        function(v) LI.src[pg] = v; Refresh(pg) end)
    dd:SetPoint("LEFT", fromW, "RIGHT", 8, 0)
    local icons = AT.MakeCheckbox(foot)
    icons:SetPoint("LEFT", dd, "RIGHT", 10, 0)
    local iconsW = foot:CreateFontString(nil, "OVERLAY")
    iconsW:SetFont(AT.FONT, 11, "")
    iconsW:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    iconsW:SetPoint("LEFT", icons, "RIGHT", 6, 0)
    local copy = AT.MakeSmallButton(foot, "Copy", 64)
    copy:SetPoint("LEFT", iconsW, "RIGHT", 10, 0)
    local clear = AT.MakeSmallButton(foot, "Clear their rules", 120)
    clear:SetPoint("RIGHT", -8, 0)
    local on = AT.MakeGoButton(foot, "Turn on", 76)
    on:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    icons:SetScript("OnClick", function() LI.withIcons[pg] = not LI.withIcons[pg] or nil; Refresh(pg) end)
    copy:SetScript("OnClick", function()
        if #LI.Ticked(pg, ctx()) > 0 then LI.DoCopy(pg, ctx()); Refresh(pg) end
    end)
    clear:SetScript("OnClick", function()
        if #LI.Ticked(pg, ctx()) > 0 then LI.DoClear(pg, ctx()); Refresh(pg) end
    end)
    on:SetScript("OnClick", function()
        if #LI.Ticked(pg, ctx()) > 0 then LI.DoTurnOn(pg, ctx()); Refresh(pg) end
    end)
    AT.Tooltip(copy, "Copy", function() return LI.ReplaceWords(pg, ctx()) end)
    AT.Tooltip(clear, "Clear their rules", function()
        return LI.ReplaceWords(pg, ctx()) .. " " .. Tr("With none of their own, the layout decides.")
    end)
    AT.Tooltip(on, "Turn on", "Unticks Never load on the ticked ones.")
    AT.Tooltip(icons, "And their icons", "Copy and Clear reach the icons inside the ticked groups too.")
    all:SetScript("OnClick", function()
        local l = ctx()
        local shown = LI.Shown(pg, l)
        local t = LI.ticks[pg] or {}
        local every = #shown > 0
        for _, m in ipairs(shown) do if not t[m.id] then every = false end end
        for _, m in ipairs(shown) do t[m.id] = (not every) or nil end
        LI.ticks[pg] = t
        Refresh(pg)
    end)
    row._adAll, row._adCopy, row._adClear, row._adOn, row._adIcons, row._adSrc = all, copy, clear, on, icons, dd
    row._adCount = count

    local function Line(i)
        local b = row._adPool[i]
        if b then return b end
        b = CreateFrame("Button", nil, content, "BackdropTemplate")
        b:SetHeight(LI.ROW_H)
        AT.Skin(b, COL.well, COL.well)
        b.box = AT.MakeCheckbox(b)
        b.box:SetPoint("LEFT", 8, 0)
        b.name = b:CreateFontString(nil, "OVERLAY")
        b.name:SetFont(AT.FONT, 12, "")
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(false)
        b.name:SetPoint("LEFT", 34, 0)
        b.name:SetWidth(LI.NAME_W)
        b.n = b:CreateFontString(nil, "OVERLAY")
        b.n:SetFont(AT.FONT, 11, "")
        b.n:SetJustifyH("RIGHT")
        b.n:SetPoint("RIGHT", -12, 0)
        b.n:SetWidth(LI.COUNT_W)
        b.n:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        b.rule = b:CreateFontString(nil, "OVERLAY")
        b.rule:SetFont(AT.FONT, 11, "")
        b.rule:SetJustifyH("LEFT")
        b.rule:SetWordWrap(false)
        b.rule:SetPoint("LEFT", 34 + LI.NAME_W + 10, 0)
        b.rule:SetPoint("RIGHT", b.n, "LEFT", -8, 0)
        local function Flip()
            local t = LI.ticks[pg] or {}
            t[b._id] = (not t[b._id]) or nil
            LI.ticks[pg] = t
            Refresh(pg)
        end
        b:SetScript("OnClick", Flip)
        b.box:SetScript("OnClick", Flip)
        AT.Tooltip(b, function() return b._tipT end, function() return b._tip end)
        row._adPool[i] = b
        return b
    end

    row._sync = function()
        local l = ctx()
        if not l then return end
        local LT = Options.LoadTab
        local shown, chips, chip = LI.Shown(pg, l)
        LI.chip[pg] = chip.key
        -- chips
        for _, c in ipairs(row._adChips) do c:Hide() end
        local x, line = 0, 0
        local room = AT.RowRoom(row)
        for i, ch in ipairs(chips) do
            local c = row._adChips[i]
            if not c then
                c = AT.MakeSmallButton(row, "", 60)
                c:SetHeight(22)
                c:SetScript("OnClick", function() LI.chip[pg] = c._key; Refresh(pg) end)
                row._adChips[i] = c
            end
            c._key = ch.key
            local words = ch.raw and ch.text or Tr(ch.text)
            c:SetLabel(("%s  %d"):format(words, ch.n), 40)
            local cur = ch.key == chip.key
            local fill, edge, ink = COL.btn, COL.steel, COL.dim
            if cur then fill, edge, ink = COL.sel, COL.arc, COL.ink end
            if ch.warn and ch.n > 0 and not cur then ink = COL.dangerInk end
            c:SetBackdropColor(fill[1], fill[2], fill[3], 1)
            c:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
            c.fs:SetTextColor(ink[1], ink[2], ink[3])
            c:ClearAllPoints()
            -- a narrow window wraps the chips, and what is under them moves down
            if room and x > 0 and x + c:GetWidth() > room then x, line = 0, line + 1 end
            c:SetPoint("TOPLEFT", row, "TOPLEFT", x, -2 - line * 26)
            c:Show()
            x = x + c:GetWidth() + 6
        end
        Place(LI.CHIPS_H + line * 26)
        capName:SetText(Tr("INSIDE"))
        capRule:SetText(Tr("ITS LOAD CONDITIONS"))
        capN:SetText(Tr("ICONS"))
        -- rows
        local ticks = LI.ticks[pg] or {}
        local every = #shown > 0
        for _, b in ipairs(row._adPool) do b:Hide() end
        for i, m in ipairs(shown) do
            local b = Line(i)
            b._id = m.id
            local t = ticks[m.id] == true
            if not t then every = false end
            b.box:SetOn(t)
            local fill = t and COL.sel or COL.well
            AT.Skin(b, fill, fill)
            b.name:SetText(m.name or "?")
            local off = m.c ~= nil and m.c.never == true
            local why = LI.Conflict(l, m)
            local nameInk = off and COL.faint or COL.ink
            b.name:SetTextColor(nameInk[1], nameInk[2], nameInk[3])
            local words, ink
            if off then
                words, ink = Tr("Switched off: Never load is on."), COL.dangerInk
            elseif why then
                words, ink = Tr(why), COL.dangerInk
            else
                words, ink = (LT and LT.Sentence(m, true)) or "", COL.dim
            end
            b.rule:SetText(words)
            b.rule:SetTextColor(ink[1], ink[2], ink[3])
            b._tipT, b._tip = m.name, words
            local n = (m.type == "group") and #Store.IconsOf(m) or nil
            b.n:SetText(n and tostring(n) or "")
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * LI.ROW_H))
            b:SetPoint("RIGHT", host, "RIGHT", -10, 0)
            b:Show()
        end
        all:SetOn(every)
        content:SetHeight(math.max(1, #shown * LI.ROW_H))
        content:SetWidth(math.max(1, (host:GetWidth() or 0) - 10))
        if host.UpdateScroll then host:UpdateScroll() end
        empty:SetShown(#shown == 0)
        empty:SetText(Tr("Nothing here."))
        -- the bar
        local recs = LI.Ticked(pg, l)
        local nT = #recs
        count:SetText(Tr("%d ticked"):format(nT))
        local ci = nT > 0 and COL.ink or COL.faint
        count:SetTextColor(ci[1], ci[2], ci[3])
        fromW:SetText(Tr("Copy from"))
        iconsW:SetText(Tr("and their icons"))
        icons:SetOn(LI.withIcons[pg] == true)
        LI.Source(pg, l)
        if dd.Refresh then dd.Refresh() end
        copy:SetEnabled(nT > 0)
        clear:SetEnabled(nT > 0)
        on:SetEnabled(nT > 0)
    end
    return row
end
