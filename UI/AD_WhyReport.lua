-- AD_WhyReport: "/arcauras why <name or ID>", a read-only window with a report on
-- one item (icon, group, bar or layout) a player can copy into a bug report: what
-- it is, whether it loads and is drawn, what each driver holds for it with its last
-- updates, the game's own reads next to what is shown, and the next-frame queue.
-- No name: the item open in the editor. Built only when asked; it reads, never writes.
local ADDON, NS = ...
local Store = NS.Store

local WR = {}
NS.WhyReport = WR

local function P(v)
    if issecretvalue and issecretvalue(v) then return "secret" end
    if type(v) == "number" and v ~= math.floor(v) then return ("%.2f"):format(v) end
    return tostring(v)
end
local function YN(v)
    if issecretvalue and issecretvalue(v) then return "secret" end
    return v and "yes" or "no"
end

-- Whether a record tracks this spell or item ID.
local function Tracks(r, n)
    local d = type(r.driver) == "table" and r.driver or nil
    if not d then return false end
    if tonumber(d.spellID) == n or tonumber(d.itemID) == n then return true end
    if type(d.itemIDs) == "table" then
        for _, v in pairs(d.itemIDs) do if tonumber(v) == n then return true end end
    end
    return false
end

-- The records an argument names: an ID, else the spell or item it tracks, else
-- names equal to it, else names holding it.
function WR.Find(arg)
    arg = tostring(arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if arg == "" then
        local id = NS.Options and NS.Options.EditingId and NS.Options.EditingId()
        local rec = id and Store.Get(id)
        return rec and { rec } or {}
    end
    local n = tonumber(arg)
    local rec = (n and Store.Get(n)) or Store.Get(arg)
    if rec then return { rec } end
    if n then
        local hit = {}
        Store.EachRecord(function(_, r) if Tracks(r, n) then hit[#hit + 1] = r end end)
        if hit[1] then
            table.sort(hit, function(a, b) return tostring(a.id) < tostring(b.id) end)
            return hit
        end
    end
    local want, exact, part = arg:lower(), {}, {}
    Store.EachRecord(function(_, r)
        local name = type(r.name) == "string" and r.name:lower() or nil
        if name == want then exact[#exact + 1] = r
        elseif name and name:find(want, 1, true) then part[#part + 1] = r end
    end)
    local out = exact[1] and exact or part
    table.sort(out, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return out
end

local function Named(rec)
    if not rec then return "none" end
    return ('"%s" (ID %s)'):format(tostring(rec.name or "?"), tostring(rec.id))
end

local function DriverLine(d)
    if type(d) ~= "table" then return nil end
    local parts = {}
    for _, k in ipairs({ "spellID", "itemID", "category", "slotID", "unit", "auraType", "dispelType", "powerType" }) do
        if d[k] ~= nil then parts[#parts + 1] = k .. " " .. P(d[k]) end
    end
    if type(d.itemIDs) == "table" then parts[#parts + 1] = "items " .. table.concat(d.itemIDs, ",") end
    if type(d.units) == "table" then parts[#parts + 1] = "units " .. table.concat(d.units, ",") end
    if type(d.auraIDs) == "table" then parts[#parts + 1] = "auras " .. table.concat(d.auraIDs, ",") end
    return #parts > 0 and ("Tracks: " .. table.concat(parts, ", ")) or nil
end

local function FrameLine(label, f)
    if not f then return label .. ": not made" end
    local line = ("%s: shown %s, visible %s, alpha %s"):format(label, YN(f:IsShown()), YN(f:IsVisible()),
        P(f:GetEffectiveAlpha()))
    if f.stackText then
        local t = f.stackText:GetText()
        line = line .. (', count on screen "%s"'):format(P(t or ""))
    end
    return line
end

-- The cooldown driver's data (DriverCooldown.Report) in words.
function WR.DriverLines(r, out)
    out[#out + 1] = ("Cooldown driver: %s (events %s)"):format(r.which and ("fed as " .. r.which) or "not attached",
        r.events and "on" or "off")
    if not r.which then return end
    out[#out + 1] = ("  its frame is the one on screen: %s"):format(P(r.frameMatch))
    if r.itemID ~= nil then
        out[#out + 1] = ("  item %s: game count %s (with uses %s), last count it wrote %s"):format(P(r.itemID),
            P(r.count), P(r.countUses), P(r.wrote))
    end
    if r.stateLine then out[#out + 1] = r.stateLine end
    if r.shownSpell ~= nil then
        out[#out + 1] = ("  showing spell %s, the last cast of its %s spells"):format(P(r.shownSpell), P(r.spellCount))
    end
    out[#out + 1] = ("  last %d updates, newest first:"):format(#(r.log or {}))
    for _, l in ipairs(r.log or {}) do
        out[#out + 1] = ("    %.1f s ago  %s%s"):format(l[1], tostring(l[2]),
            l[3] ~= nil and ("  count " .. P(l[3])) or "")
    end
end

-- The aura driver's data (DriverAura.Report) in words.
function WR.AuraLines(r, out)
    if not r.attached then
        out[#out + 1] = "Aura driver: not attached"
        return
    end
    local slots = {}
    for _, s in ipairs(r.slots or {}) do
        slots[#slots + 1] = tostring(s.unit) .. (s.harmful and " debuff" or " buff") .. (s.quiet and " (quiet)" or "")
    end
    out[#out + 1] = ("Aura driver: attached%s, %d slot(s)%s%s"):format(r.parked and ", parked" or "", #slots,
        #slots > 0 and (": " .. table.concat(slots, ", ")) or "", r.shared and ", shared" or "")
end

-- The next-frame queue's data (Events.Report) in words.
function WR.QueueLines(q, out)
    local wait = q.waiting or {}
    local shown = {}
    for i = 1, math.min(#wait, 12) do shown[i] = wait[i] end
    out[#out + 1] = ("Next-frame queue: %s, %d runs, last %s"):format(
        q.askedAgo and ("a run asked for %.1f s ago"):format(q.askedAgo) or "idle", q.runs or 0,
        q.ranAgo and ("%.1f s ago"):format(q.ranAgo) or "never")
    out[#out + 1] = ("  waiting: %d%s; kept from a run that threw: %d"):format(#wait,
        #wait > 0 and (" (" .. table.concat(shown, ", ") .. ")") or "", q.held or 0)
end

-- One record's lines.
function WR.Lines(rec)
    local E, C = NS.LayoutEngine, NS.Conditions
    local out = {}
    local kind = rec.kind or rec.barKind or rec.groupKind or ""
    out[#out + 1] = ("%s %s, kind %s%s"):format(tostring(rec.type), Named(rec), tostring(kind),
        rec.barMode and (", mode " .. tostring(rec.barMode)) or "")
    out[#out + 1] = DriverLine(rec.driver)
    local g = rec.groupId and Store.Get(rec.groupId)
    if g then
        local packs = Store.Resolve(g, "arrangement", "dynamicLayout") == true
        out[#out + 1] = ("In group %s, %s group, packs %s, places itself %s"):format(Named(g),
            tostring(g.groupKind or "icon"), YN(packs), YN(E and E.HandlerFor and E.HandlerFor(g) ~= nil))
    end
    local lay = rec.layoutId and Store.Get(rec.layoutId)
    if lay then out[#out + 1] = "In layout " .. Named(lay) end
    out[#out + 1] = ("Loads here %s, waits on Load When %s, held by an import %s"):format(YN(Store.IsLoaded(rec)),
        YN(C and C.IsInert and C.IsInert(rec)), YN(E and E.Held and E.Held(rec)))
    if rec.type == "icon" then
        out[#out + 1] = FrameLine("Frame", NS.Factory and NS.Factory.frames[rec.id])
        local DC = NS.DriverCooldown
        if DC and DC.Report then WR.DriverLines(DC.Report(rec.id), out) end
        local DA = NS.DriverAura
        if rec.kind == "aura" and DA and DA.Report then WR.AuraLines(DA.Report(rec.id), out) end
    elseif rec.type == "group" then
        out[#out + 1] = FrameLine("Group frame", E and E.GetGroupFrame and E.GetGroupFrame(rec.id))
        local icons = Store.IconsOf and Store.IconsOf(rec) or {}
        out[#out + 1] = ("Icons: %d"):format(#icons)
        for i, r in ipairs(icons) do
            if i > 20 then out[#out + 1] = "  ..." break end
            local f = NS.Factory and NS.Factory.frames[r.id]
            out[#out + 1] = ("  %s %s, loads %s, shown %s"):format(Named(r), tostring(r.kind),
                YN(Store.IsLoaded(r)), f and YN(f:IsShown()) or "not made")
        end
    elseif rec.type == "bar" then
        out[#out + 1] = FrameLine("Bar frame", E and E.GetBarFrame and E.GetBarFrame(rec.id))
    elseif rec.type == "layout" then
        out[#out + 1] = FrameLine("Layout frame", E and E.GetLayoutFrame and E.GetLayoutFrame(rec.id))
    end
    return out
end

-- The whole report for an argument.
function WR.Text(arg)
    local E = NS.LayoutEngine
    local ver = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?"
    local out = {
        ("Arc Auras %s on %s, %s"):format(tostring(ver), NS.IsForever and "WoW Forever" or "retail",
            date and date("%Y-%m-%d %H:%M:%S") or ""),
        ("In combat %s, editing %s, move mode %s"):format(YN(InCombatLockdown()),
            YN(E and E.IsEditMode and E.IsEditMode()), YN(E and E.IsMoveMode and E.IsMoveMode())),
    }
    local recs = WR.Find(arg)
    if #recs == 0 then
        out[#out + 1] = ""
        out[#out + 1] = (tostring(arg or "") ~= "" and ('Nothing is named "%s".'):format(tostring(arg)))
            or "Type an icon's name or ID after /arcauras why, or open the icon in the editor first."
    end
    for i, rec in ipairs(recs) do
        if i > 5 then
            out[#out + 1] = ""
            out[#out + 1] = ("%d more match; type the ID to pick one."):format(#recs - 5)
            break
        end
        out[#out + 1] = ""
        for _, l in ipairs(WR.Lines(rec)) do out[#out + 1] = l end
    end
    out[#out + 1] = ""
    if NS.Events and NS.Events.Report then WR.QueueLines(NS.Events.Report(), out) end
    return table.concat(out, "\n")
end

function WR.Refresh()
    local w = WR.win
    if not w then return end
    WR.text = WR.Text(WR.arg)
    w.edit:SetText(WR.text)
    if w.scroll and w.scroll.UpdateScroll then w.scroll:UpdateScroll() end
end

function WR.Build()
    local AT = NS.AT
    if WR.win or not (AT and AT.CreateWindow) then return WR.win end
    local w = AT.CreateWindow("ArcAurasWhyReport", {
        w = 720, h = 480, minW = 480, minH = 300, maxW = 1400, maxH = 1100,
        title = "|cff3fc9f2Arc|r Auras report",
    })
    w:SetFrameStrata("DIALOG")
    local edit = CreateFrame("EditBox", nil, w)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(660)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- read-only: a typed change puts the report back
    edit:SetScript("OnTextChanged", function(self, typed)
        if typed then self:SetText(WR.text or "") end
    end)
    local scroll = AT.MakeScroll(w, edit)
    scroll:SetPoint("TOPLEFT", 14, -42)
    scroll:SetPoint("BOTTOMRIGHT", -18, 50)
    scroll:HookScript("OnSizeChanged", function(_, sw) if sw and sw > 0 then edit:SetWidth(sw - 8) end end)
    w.edit, w.scroll = edit, scroll
    local function Btn(label, width, x, fn)
        local b = AT.MakeSmallButton(w, label, width)
        b:SetPoint("BOTTOMLEFT", x, 12)
        b:SetScript("OnClick", fn)
        return b
    end
    Btn("Select all", 90, 14, function() edit:SetFocus() edit:HighlightText() end)
    Btn("Refresh", 90, 110, function() WR.Refresh() end)
    WR.win = w
    return w
end

function WR.Open(arg)
    WR.arg = arg
    local w = WR.Build()
    if not w then return end
    w:Show()
    WR.Refresh()
end
