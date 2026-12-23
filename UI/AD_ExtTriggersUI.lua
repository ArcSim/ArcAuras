-- AD_ExtTriggersUI: the source rows under the head of a trigger on another
-- spell or an aura (Core\AD_ExtTriggers.lua) on the Effects tab: the spell or
-- aura (its list: the layout's cooldown or aura icons, or a typed name or ID),
-- Follow my rank or the aura's unit, and the state it waits for.
-- UI\AD_EffectsTab.lua lays them under the head.
local ADDON, NS = ...

local Options = NS.Options
local AT = NS.AT
local Tr = AT.Tr
local COL = AT.COL
local Store = NS.Store

local XU = {}
Options.ExtTriggersUI = XU

XU.LINE_H = 30
XU.LIST_ROWS, XU.LIST_ROW_H = 10, 22
XU.DD_W, XU.POP_W = 210, 270

local function R(r, k, part) return Store.Resolve(r, "states", "xt" .. k .. part) end
local function Set(r, k, part, v) Store.SetOverride(r, "states", "xt" .. k .. part, v) end

local function SpellTex(sid)
    local CS = C_Spell
    local t = CS and CS.GetSpellTexture and CS.GetSpellTexture(sid) -- raw-id: the picked ID's own art in the panel
    if issecretvalue and issecretvalue(t) then t = nil end
    return t or 134400
end
XU.SpellTex = SpellTex

-- the cooldown icons of the record's layout, one row per spell name (its own
-- spell left out), in name order
function XU.LayoutSpells(r)
    local out, seen = {}, {}
    local lay = r and Store.LayoutOf(r)
    if not lay then return out end
    local XT = NS.ExtTriggers
    local own = r.driver and Store.ShownSpell and Store.ShownSpell(r.driver)
    local ownName = own and XT.SpellName(own)
    for _, m in ipairs(Store.LayoutDescendants(lay)) do
        if m.type == "icon" and m.kind == "spell" and m.id ~= r.id and type(m.driver) == "table" then
            local sid = tonumber(Store.ShownSpell and Store.ShownSpell(m.driver) or m.driver.spellID)
            local name = sid and sid > 0 and XT.SpellName(sid)
            if name and name ~= ownName and not seen[name] then
                seen[name] = true
                out[#out + 1] = { sid = sid, name = name }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- the aura icons of the record's layout, one row per aura name, in name order
function XU.LayoutAuras(r)
    local out, seen = {}, {}
    local lay = r and Store.LayoutOf(r)
    if not lay then return out end
    local XT = NS.ExtTriggers
    for _, m in ipairs(Store.LayoutDescendants(lay)) do
        if m.type == "icon" and m.kind == "aura" and m.id ~= r.id and type(m.driver) == "table" then
            local sid = tonumber((Store.AuraIDList(m.driver) or {})[1])
            local name = sid and sid > 0 and XT.SpellName(sid)
            if name and not seen[name] then
                seen[name] = true
                out[#out + 1] = { sid = sid, name = name }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- a typed name or ID: the spell's ID, or nil
function XU.Resolve(text)
    if type(text) ~= "string" then return nil end
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local n = tonumber(text)
    if n then
        n = math.floor(n)
        return n > 0 and n or nil
    end
    local CS = C_Spell
    local info = CS and CS.GetSpellInfo and CS.GetSpellInfo(text) -- raw-id: a typed name to its ID
    local id = type(info) == "table" and info.spellID or nil
    if issecretvalue and issecretvalue(id) then return nil end
    return tonumber(id)
end

-- the rows a filter leaves, a typed number or a known name first when the
-- list lacks it
function XU.Filter(list, text)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$"):lower() or ""
    if text == "" then return list end
    local out = {}
    for _, e in ipairs(list) do
        if e.name:lower():find(text, 1, true) or tostring(e.sid) == text
            or (e.cat and e.cat:lower():find(text, 1, true)) then out[#out + 1] = e end
    end
    return out
end

-- the spell list opens for a trigger just added, once its rows are laid
local want = {}
function XU.WantPicker(r, key) if r and r.id then want[r.id] = key end end

-- The spell list: a field to type in, the layout's cooldowns under it,
-- ten rows at most before it scrolls.
local pop
local function Pop(owner)
    if pop then return pop end
    pop = CreateFrame("Frame", nil, owner or UIParent, "BackdropTemplate")
    AT.Skin(pop, COL.panel, COL.line2)
    pop:SetFrameStrata("DIALOG")
    pop:SetToplevel(true)
    pop:EnableMouse(true)
    pop:SetClampedToScreen(true)
    -- the wheel over its box or edges stays here: the page behind would scroll and close it
    pop:EnableMouseWheel(true)
    pop:SetScript("OnMouseWheel", function() end)
    pop:Hide()
    local eb = CreateFrame("EditBox", nil, pop, "BackdropTemplate")
    AT.Skin(eb, COL.well, COL.line)
    eb:SetFont(AT.FONT, 12, "")
    eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    eb:SetTextInsets(8, 8, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetHeight(22)
    eb:SetPoint("TOPLEFT", pop, "TOPLEFT", 8, -8)
    eb:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -8, -8)
    local hint = eb:CreateFontString(nil, "OVERLAY")
    hint:SetFont(AT.FONT, 12, "")
    hint:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    hint:SetPoint("LEFT", eb, "LEFT", 8, 0)
    hint:SetText(Tr("Type a name or ID"))
    pop.eb, pop.hint = eb, hint
    local cap = pop:CreateFontString(nil, "OVERLAY")
    cap:SetFont(AT.FONT, 10, "")
    cap:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    cap:SetPoint("TOPLEFT", eb, "BOTTOMLEFT", 2, -8)
    pop.cap = cap
    local host, content = AT.MakeScroll(pop)
    host:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", -2, -4)
    host:SetPoint("RIGHT", pop, "RIGHT", -8, 0)
    pop.host, pop.content = host, content
    pop.rows = {}
    local none = pop:CreateFontString(nil, "OVERLAY")
    none:SetFont(AT.FONT, 12, "")
    none:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    none:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -6)
    none:SetWidth(XU.POP_W - 20)
    none:SetJustifyH("LEFT")
    pop.none = none
    eb:SetScript("OnTextChanged", function(self)
        hint:SetShown((self:GetText() or "") == "")
        if pop.Fill then pop.Fill() end
    end)
    eb:SetScript("OnEscapePressed", function() pop:Hide() end)
    eb:SetScript("OnEnterPressed", function()
        if pop.onEnter then pop.onEnter() end
    end)
    pop:SetScript("OnHide", function()
        eb:ClearFocus()
        if AT.openDropdown == pop then AT.openDropdown = nil end
    end)
    return pop
end
XU.Pop = function() return pop end

-- Each open lifts the list over its field and the window's pages, as the
-- theme's dropdown lists are; made once, it would stay a level over the window.
function XU.Lift(p, owner, b)
    local base = (owner or UIParent):GetFrameLevel() or 0
    local bl = b and b:GetFrameLevel() or 0
    p:SetFrameLevel(math.min(9000, math.max(base + 30, bl + 10)))
end

local function ListRow(i)
    local rw = pop.rows[i]
    if rw then return rw end
    rw = CreateFrame("Button", nil, pop.content)
    rw:SetHeight(XU.LIST_ROW_H)
    rw.hot = rw:CreateTexture(nil, "BACKGROUND")
    rw.hot:SetTexture(AT.WHITE)
    rw.hot:SetAllPoints()
    rw.hot:SetVertexColor(COL.btnHover[1], COL.btnHover[2], COL.btnHover[3], 1)
    rw.hot:Hide()
    rw.art = rw:CreateTexture(nil, "ARTWORK")
    rw.art:SetSize(14, 14)
    rw.art:SetPoint("LEFT", rw, "LEFT", 8, 0)
    rw.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    rw.name = rw:CreateFontString(nil, "OVERLAY")
    rw.name:SetFont(AT.FONT, 12, "")
    rw.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    rw.name:SetPoint("LEFT", rw.art, "RIGHT", 8, 0)
    rw.name:SetWordWrap(false)
    rw.id = rw:CreateFontString(nil, "OVERLAY")
    rw.id:SetFont(AT.FONT, 11, "")
    rw.id:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    rw.id:SetPoint("RIGHT", rw, "RIGHT", -8, 0)
    rw.name:SetPoint("RIGHT", rw.id, "LEFT", -6, 0)
    rw.name:SetJustifyH("LEFT")
    rw:SetScript("OnEnter", function(self) self.hot:Show() end)
    rw:SetScript("OnLeave", function(self) self.hot:Hide() end)
    rw:SetScript("OnClick", function(self) if pop.onPick and self.sid then pop.onPick(self.sid) end end)
    pop.rows[i] = rw
    return rw
end

-- Opens the list under the field b. o: rid and k name what it picks for (a
-- second click on that field shuts it), all its rows { sid, name, cat }, cap
-- the words over them, empty / miss the words with no row at all or none left.
-- pick(sid) takes a row; enter(text, first) what Enter does. find(text, show):
-- rows from beyond the list for a typed text, show(rows, words) now or later,
-- under capFound (already translated); have[sid] leaves a row out.
function XU.OpenList(owner, b, o, Relay)
    local p = Pop(owner)
    if p:IsShown() and p.k == o.k and p.rid == o.rid then
        p:Hide()
        return
    end
    AT.CloseDropdown()
    p.k, p.rid, p.conds = o.k, o.rid, o.conds
    local all, first = o.all, nil
    local more, words, asked, turn = nil, nil, "", 0
    p.onPick = function(sid)
        o.pick(sid)
        p:Hide()
        if Relay then Relay() end
    end
    p.onEnter = function()
        if o.enter then return o.enter(p.eb:GetText(), first) end
        if first then p.onPick(first.sid) end
    end
    local function Draw(text)
        local list = XU.Filter(all, text)
        if more then
            local out, seen = {}, {}
            for _, from in ipairs({ list, more }) do
                for _, e in ipairs(from) do
                    if not seen[e.sid] and not (o.have and o.have[e.sid]) then
                        seen[e.sid] = true
                        out[#out + 1] = e
                    end
                end
            end
            list = out
        end
        first = list[1]
        p.cap:SetText(more and o.capFound or Tr(o.cap))
        local w = XU.POP_W - 16
        for i, e in ipairs(list) do
            local rw = ListRow(i)
            rw.sid = e.sid
            rw.art:SetTexture(not o.conds and SpellTex(e.sid) or nil)
            rw.name:SetText(e.name)
            rw.id:SetText(e.cat or tostring(e.sid))
            rw:ClearAllPoints()
            rw:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, -(i - 1) * XU.LIST_ROW_H)
            rw:SetWidth(w - (#list > XU.LIST_ROWS and (AT.ScrollW + 4) or 0))
            rw:Show()
        end
        for i = #list + 1, #p.rows do p.rows[i]:Hide() end
        local shown = math.min(#list, XU.LIST_ROWS)
        p.content:SetSize(w, math.max(1, #list * XU.LIST_ROW_H))
        p.host:SetHeight(math.max(1, shown * XU.LIST_ROW_H))
        p.host:SetShown(shown > 0)
        p.none:SetShown(shown == 0)
        p.none:SetText(words or Tr((#all == 0 and not more) and o.empty or o.miss))
        local listH = shown > 0 and shown * XU.LIST_ROW_H or math.max(18, math.ceil(p.none:GetStringHeight() or 0) + 6)
        p:SetHeight(8 + 22 + 8 + 12 + 4 + listH + 8)
        p.host:UpdateScroll()
    end
    function p.Fill()
        local text = (p.eb:GetText() or ""):match("^%s*(.-)%s*$")
        if o.find and text ~= asked then
            asked, more, words = text, nil, nil
            turn = turn + 1
            local mine, late = turn, false
            if text ~= "" then
                o.find(text, function(rows, say)
                    -- an answer to an older text, or to a list opened before
                    if mine ~= turn or p.k ~= o.k or p.rid ~= o.rid then return end
                    more, words = rows, say
                    if late and p:IsShown() then Draw(asked) end
                end)
            end
            late = true
        end
        Draw(text)
    end
    p:SetWidth(XU.POP_W)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    p.eb:SetText("")
    p.Fill()
    p.host:SetVerticalScroll(0)
    XU.Lift(p, owner, b)
    p:Show()
    AT.openDropdown = p
    p.eb:SetFocus()
end

-- Opens the list under the field b for slot k of r.
function XU.OpenPicker(owner, b, r, k, Relay)
    local aura = NS.ExtTriggers.Kind(r, k) == "aura"
    local rid = r.id
    local function pick(sid)
        local rr = Store.Get(rid)
        if rr and aura then
            Set(rr, k, "Spell", sid)
        elseif rr then
            XU.SetSpell(rr, k, sid)
        end
    end
    XU.OpenList(owner, b, { rid = rid, k = k, all = aura and XU.LayoutAuras(r) or XU.LayoutSpells(r),
        cap = aura and "AURAS IN THIS LAYOUT" or "COOLDOWNS IN THIS LAYOUT",
        empty = aura and "No aura icons in this layout" or "No other cooldown icons in this layout",
        miss = "None match: press Enter to use it",
        pick = pick,
        enter = function(text)
            local id = XU.Resolve(text)
            if id then pop.onPick(id) end
        end }, Relay)
end

-- how many found rows a list draws
XU.FOUND = 40

-- The spells a trigger can take: the layout's cooldowns, then the spellbook by
-- a typed name; Enter takes a typed name or ID the list lacks.
function XU.OpenSpellList(owner, b, r, k, have, pick, Relay)
    local BGO = Options.BarGlowOptions
    local all = {}
    for _, e in ipairs(XU.LayoutSpells(r)) do if not have[e.sid] then all[#all + 1] = e end end
    XU.OpenList(owner, b, { rid = r.id, k = k, all = all, have = have, pick = pick,
        cap = "COOLDOWNS IN THIS LAYOUT", capFound = Options.ResStateOptions.Upper(Tr("Spells")),
        empty = "No other cooldown icons in this layout",
        miss = "Nothing in your spellbook has that name: its spell ID still works",
        find = function(text, show)
            local out = {}
            for _, e in ipairs(NS.SpellCatalog and NS.SpellCatalog.Search(text, XU.FOUND) or {}) do
                out[#out + 1] = { sid = e.spellID, name = e.name }
            end
            show(out)
        end,
        enter = function(text, first)
            local id = BGO and BGO.ParseSpell(text) or XU.Resolve(text)
            if not id and (text or "") ~= "" and first then id = first.sid end
            if id then pop.onPick(id) end
        end }, Relay)
end

-- The auras a trigger can take: the layout's aura icons, then the game's own
-- list by a typed name; Enter takes every ID typed. pick(ids).
function XU.OpenAuraList(owner, b, r, k, have, pick, Relay)
    local SN = NS.SpellNames
    local all = {}
    for _, e in ipairs(XU.LayoutAuras(r)) do if not have[e.sid] then all[#all + 1] = e end end
    XU.OpenList(owner, b, { rid = r.id, k = k, all = all, have = have,
        cap = "AURAS IN THIS LAYOUT", capFound = Options.ResStateOptions.Upper(Tr("Auras")),
        empty = "No aura icons in this layout", miss = "No spell has that name",
        pick = function(sid) pick({ sid }) end,
        find = function(text, show)
            if not text:find("%a") and not text:find("[\128-\255]") then
                local out = {}
                for _, id in ipairs(Options.ParseSpellIDs(text)) do
                    local nm = NS.ExtTriggers.SpellName(id)
                    if nm then out[#out + 1] = { sid = id, name = nm } end
                end
                show(out)
                return
            end
            if not SN then return end
            SN.Search(text, function(state, results, pct)
                if state == "short" then
                    show({}, Tr("Keep typing: at least 3 letters of the name"))
                elseif state == "loading" then
                    show({}, Tr("Reading the game's spell list (once): %d%%"):format(pct or 0))
                else
                    local out = {}
                    for i = 1, math.min(#results, XU.FOUND) do
                        out[i] = { sid = results[i].pick, name = results[i].name }
                    end
                    show(out)
                end
            end)
        end,
        enter = function(text, first)
            local ids = Options.ParseSpellIDs(text or "")
            if not ids[1] then ids[1] = XU.Resolve(text) or ((text or "") ~= "" and first and first.sid) or nil end
            if not ids[1] then return end
            pick(ids)
            pop:Hide()
            if Relay then Relay() end
        end }, Relay)
end

-- a spell picked: a spell with no charges never recharges
function XU.SetSpell(r, k, sid)
    Set(r, k, "Spell", sid)
    local XT = NS.ExtTriggers
    local st = R(r, k, "State")
    if (st == "recharge" or st == "nocharges") and not XT.Charged(r, k) then Set(r, k, "State", "cooldown") end
end

-- A While trigger's conditions: the conditions module's list, by its
-- groups' order, the ones this client offers and the trigger has not.
function XU.CondList(r, k)
    local C = NS.Conditions
    local XT = NS.ExtTriggers
    local out = {}
    if not (C and C.VOCAB and XT) then return out end
    local have = XT.Conds(r, k)
    local catWord, catRank = {}, {}
    for i, c in ipairs(C.CATEGORIES or {}) do
        catWord[c.id], catRank[c.id] = c.text, i
    end
    for i, d in ipairs(C.VOCAB) do
        if not have[d.key] and (not C.Offered or C.Offered(d, r, "fadeWhen")) then
            out[#out + 1] = { sid = d.key, name = Tr(d.text or d.key), cat = Tr(catWord[d.cat] or ""),
                rank = (catRank[d.cat] or 99) * 1000 + i }
        end
    end
    table.sort(out, function(a, b) return a.rank < b.rank end)
    return out
end

-- a condition added to slot k's list, or one taken off
function XU.AddCond(r, k, key)
    local XT = NS.ExtTriggers
    local _, list = XT.Conds(r, k)
    list[#list + 1] = key
    Set(r, k, "Conds", table.concat(list, ","))
end
function XU.RemoveCond(r, k, key)
    local XT = NS.ExtTriggers
    local _, list = XT.Conds(r, k)
    local out = {}
    for _, x in ipairs(list) do if x ~= key then out[#out + 1] = x end end
    Set(r, k, "Conds", #out > 0 and table.concat(out, ",") or nil)
end

-- Opens the condition list under b for slot k of r: a field to filter it,
-- ten rows at most before it scrolls; Enter takes the first one shown.
function XU.OpenConds(owner, b, r, k, Relay)
    local rid = r.id
    XU.OpenCondList(owner, b, r, k, XU.CondList(r, k), function(key)
        local rr = Store.Get(rid)
        if rr and type(key) == "string" then XU.AddCond(rr, k, key) end
    end, Relay)
end
-- the same list over any set of conditions: { sid = key, name, cat }
function XU.OpenCondList(owner, b, r, k, list, pick, Relay)
    XU.OpenList(owner, b, { rid = r.id, k = k, conds = true, all = list, cap = "CONDITIONS",
        empty = "None match", miss = "None match", pick = pick }, Relay)
end

-- The rows: SPELL [its field] Follow my rank, or AURA [its field] on [unit]
-- / WHILE IT IS [its states]; a While trigger: WHILE [its conditions, "or"]
-- + Or..., and while it sets an opacity, how it fades.
function XU.MakeRow(row, owner, Rec, Relay)
    local K = Options.EffectsTab and Options.EffectsTab.Kit
    local w = CreateFrame("Frame", nil, row)
    w:Hide()
    local fill = w:CreateTexture(nil, "BACKGROUND")
    fill:SetTexture(AT.WHITE)
    fill:SetAllPoints()
    local edge = K and K.Edges(w)
    local function Cap(text)
        local fs = w:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 10, "")
        fs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
        fs:SetText(Tr(text))
        return fs
    end
    local capSrc, capAura, capState = Cap("SPELL"), Cap("AURA"), Cap("WHILE IT IS")
    local capWhile, capFade = Cap("WHILE"), Cap("FADES")
    -- a While trigger's condition chips, their joiners, + Or..., and its fade line
    local RED = { 0.94, 0.54, 0.59 }
    local condChips, joins = {}, {}
    local function CondChip(i)
        local ch = condChips[i]
        if ch then return ch end
        ch = CreateFrame("Button", nil, w, "BackdropTemplate")
        AT.Skin(ch, COL.box, COL.arc)
        ch:SetHeight(22)
        ch.fs = ch:CreateFontString(nil, "OVERLAY")
        ch.fs:SetFont(AT.FONT, 12, "")
        ch.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        ch.fs:SetPoint("LEFT", ch, "LEFT", 9, 0)
        ch.x = ch:CreateFontString(nil, "OVERLAY")
        ch.x:SetFont(AT.FONT, 12, "")
        ch.x:SetTextColor(RED[1], RED[2], RED[3])
        ch.x:SetText("x")
        ch.x:SetPoint("RIGHT", ch, "RIGHT", -7, 0)
        ch:SetScript("OnClick", function(self)
            local r, c = Rec(), w._card
            if not (r and c and c.st and c.st.ext and self._key) then return end
            AT.CloseDropdown()
            XU.RemoveCond(r, c.st.ext, self._key)
            Relay()
        end)
        AT.Tooltip(ch, "Remove this condition", "Takes it off this trigger.")
        condChips[i] = ch
        return ch
    end
    local function Join(i)
        local fs = joins[i]
        if fs then return fs end
        fs = w:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 12, "")
        fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        joins[i] = fs
        return fs
    end
    local addCond = CreateFrame("Button", nil, w, "BackdropTemplate")
    AT.Skin(addCond, { 0, 0, 0 }, { 0.243, 0.478, 0.267 })
    addCond:SetBackdropColor(0, 0, 0, 0)
    addCond:SetHeight(22)
    addCond.fs = addCond:CreateFontString(nil, "OVERLAY")
    addCond.fs:SetFont(AT.FONT, 12, "")
    addCond.fs:SetTextColor(0.435, 0.796, 0.498)
    addCond.fs:SetPoint("CENTER")
    addCond:SetScript("OnClick", function(self)
        local r, c = Rec(), w._card
        if r and c and c.st and c.st.ext then XU.OpenConds(owner, self, r, c.st.ext, Relay) end
    end)
    AT.Tooltip(addCond, "Add a condition", "It holds while any of its conditions is true.")
    w.addCond, w.condChips = addCond, condChips
    -- how a While trigger's opacity fades: the item's fade time and delay
    local function Num(label, field)
        local l = w:CreateFontString(nil, "OVERLAY")
        l:SetFont(AT.FONT, 12, "")
        l:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        l:SetText(Tr(label))
        local eb = CreateFrame("EditBox", nil, w, "BackdropTemplate")
        AT.Skin(eb, COL.well, COL.line)
        eb:SetFont(AT.FONT, 12, "")
        eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        eb:SetTextInsets(6, 6, 0, 0)
        eb:SetAutoFocus(false)
        eb:SetSize(44, 22)
        local function Commit(self)
            local r = Rec()
            local C = NS.Conditions
            if r and C and C.SetFade then C.SetFade(r, field, tonumber(self:GetText())) end
            self:ClearFocus()
            Relay()
        end
        eb:SetScript("OnEnterPressed", Commit)
        eb:SetScript("OnEditFocusLost", function(self)
            local r = Rec()
            local C = NS.Conditions
            if r and C and C.GetFade and tonumber(self:GetText()) ~= C.GetFade(r, field) then Commit(self) end
        end)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        return l, eb
    end
    local overL, overEB = Num("over", "fadeTime")
    local afterL, afterEB = Num("s, after", "fadeDelay")
    local secL = w:CreateFontString(nil, "OVERLAY")
    secL:SetFont(AT.FONT, 12, "")
    secL:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    secL:SetText(Tr("s"))
    AT.Tooltip(overEB, "Fade time", "Seconds it takes to fade out. Fading back in is instant.")
    AT.Tooltip(afterEB, "Delay", "Seconds it waits before it starts to fade.")
    w.overEB, w.afterEB = overEB, afterEB
    local fadeParts = { capFade, overL, overEB, afterL, afterEB, secL }
    -- the spell's field
    local dd = CreateFrame("Button", nil, w, "BackdropTemplate")
    AT.Skin(dd, COL.well, COL.line)
    dd:SetSize(XU.DD_W, 22)
    dd.art = dd:CreateTexture(nil, "ARTWORK")
    dd.art:SetSize(16, 16)
    dd.art:SetPoint("LEFT", dd, "LEFT", 6, 0)
    dd.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dd.chev = AT.MakeChevron(dd)
    dd.chev:SetPoint("RIGHT", dd, "RIGHT", -6, 0)
    dd.id = dd:CreateFontString(nil, "OVERLAY")
    dd.id:SetFont(AT.FONT, 11, "")
    dd.id:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    dd.id:SetPoint("RIGHT", dd.chev, "LEFT", -6, 0)
    dd.name = dd:CreateFontString(nil, "OVERLAY")
    dd.name:SetFont(AT.FONT, 12, "")
    dd.name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    dd.name:SetPoint("LEFT", dd.art, "RIGHT", 7, 0)
    dd.name:SetPoint("RIGHT", dd.id, "LEFT", -6, 0)
    dd.name:SetJustifyH("LEFT")
    dd.name:SetWordWrap(false)
    dd:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    dd:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end)
    dd:SetScript("OnClick", function(self)
        local r, c = Rec(), w._card
        if r and c and c.st and c.st.ext then XU.OpenPicker(owner, self, r, c.st.ext, Relay) end
    end)
    AT.Tooltip(dd, "Spell or aura", "What this trigger follows. Pick one of the layout's icons, or type a name or ID.")
    w.dd = dd
    -- an aura's unit
    local onFs = w:CreateFontString(nil, "OVERLAY")
    onFs:SetFont(AT.FONT, 12, "")
    onFs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    onFs:SetText(Tr("on"))
    local function UnitItems()
        local XT = NS.ExtTriggers
        local out = {}
        for _, u in ipairs(XT.UNITS) do out[#out + 1] = { value = u, text = XT.UNIT_WORD[u] } end
        return out
    end
    local unitDD = AT.MakeDropdown(owner, w, 110, UnitItems,
        function()
            local r, c = Rec(), w._card
            return (r and c and c.st and c.st.ext) and NS.ExtTriggers.Unit(r, c.st.ext) or "player"
        end,
        function(v)
            local r, c = Rec(), w._card
            if not (r and c and c.st and c.st.ext) then return end
            Set(r, c.st.ext, "Unit", v ~= "player" and v or nil)
            Relay()
        end)
    unitDD:SetHeight(22)
    AT.Tooltip(unitDD, "Unit", "Whose auras it watches.")
    w.unitDD = unitDD
    -- Follow my rank (ranked realms)
    local fol = AT.MakeCheckbox(w)
    local folFs = w:CreateFontString(nil, "OVERLAY")
    folFs:SetFont(AT.FONT, 12, "")
    folFs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    folFs:SetText(Tr("Follow my rank"))
    folFs:SetPoint("LEFT", fol, "RIGHT", 8, 0)
    fol:SetScript("OnClick", function()
        local r, c = Rec(), w._card
        if not (r and c and c.st and c.st.ext) then return end
        if R(r, c.st.ext, "Follow") ~= false then Set(r, c.st.ext, "Follow", false) else Set(r, c.st.ext, "Follow", nil) end
        Relay()
    end)
    fol:SetScript("OnEnter", function(self) self:SetHover(true) end)
    fol:SetScript("OnLeave", function(self) self:SetHover(false) end)
    AT.Tooltip(fol, "Follow my rank", "Reads the rank of this spell you know, as its own icon does.")
    w.fol = fol
    -- the state chips
    local chips = {}
    local function Chip(i)
        local ch = chips[i]
        if ch then return ch end
        ch = CreateFrame("Button", nil, w, "BackdropTemplate")
        AT.Skin(ch, COL.btn, COL.line)
        ch:SetHeight(22)
        ch.fs = ch:CreateFontString(nil, "OVERLAY")
        ch.fs:SetFont(AT.FONT, 12, "")
        ch.fs:SetPoint("CENTER")
        ch:SetScript("OnClick", function(self)
            local r, c = Rec(), w._card
            if not (r and c and c.st and c.st.ext and self._ok) then return end
            AT.CloseDropdown()
            Set(r, c.st.ext, "State", self._state)
            Relay()
        end)
        ch:SetScript("OnEnter", function(self)
            if self._ok and not self._on then self:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1) end
        end)
        ch:SetScript("OnLeave", function(self) if w._paint then w._paint(self) end end)
        chips[i] = ch
        return ch
    end
    local function PaintChip(ch)
        if not ch._ok then
            ch:SetBackdropColor(0, 0, 0, 0)
            ch:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 0.6)
            ch.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        elseif ch._on then
            ch:SetBackdropColor(COL.box[1], COL.box[2], COL.box[3], 1)
            ch:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
            ch.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        else
            ch:SetBackdropColor(COL.btn[1], COL.btn[2], COL.btn[3], 1)
            ch:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
            ch.fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
        end
    end
    w._paint = PaintChip
    w.chips = chips

    -- Lays the rows for card c, pw wide; returns their height (0: not one).
    function w:Lay(r, c, pw)
        local XT = NS.ExtTriggers
        local k = c and c.st and c.st.ext
        local kind = k and XT and XT.Kind(r, k)
        if not (kind == "spell" or kind == "aura" or kind == "while") then
            self:Hide()
            if pop and pop:IsShown() then pop:Hide() end
            return 0
        end
        if kind == "while" then return self:LayWhile(r, c, k, pw) end
        for _, ch in ipairs(condChips) do ch:Hide() end
        for _, fs in ipairs(joins) do fs:Hide() end
        addCond:Hide()
        capWhile:Hide()
        for _, x in ipairs(fadeParts) do x:Hide() end
        capState:Show()
        local aura = kind == "aura"
        self._card = c
        local H = XU.LINE_H
        self:SetSize(pw, H * 2)
        fill:SetVertexColor(COL.well[1], COL.well[2], COL.well[3], 1)
        if edge then
            edge:Lay()
            edge:Color(COL.line, { b = true, l = true, r = true })
        end
        local capW = math.ceil(math.max(capSrc:GetStringWidth() or 0, capAura:GetStringWidth() or 0,
            capState:GetStringWidth() or 0)) + 12
        capW = math.max(capW, 56)
        local x0 = 10 + capW
        local cap = aura and capAura or capSrc
        capSrc:SetShown(not aura)
        capAura:SetShown(aura)
        cap:ClearAllPoints()
        cap:SetPoint("LEFT", self, "TOPLEFT", 10, -H / 2)
        capState:ClearAllPoints()
        capState:SetPoint("LEFT", self, "TOPLEFT", 10, -H * 1.5)
        -- the spell
        local sid = tonumber(R(r, k, "Spell"))
        local has = sid and sid > 0
        dd.art:SetTexture(has and SpellTex(sid) or 134400)
        dd.art:SetDesaturated(not has)
        dd.name:SetText(has and XT.SpellName(sid) or Tr(aura and "Pick an aura" or "Pick a spell"))
        dd.name:SetTextColor((has and COL.ink or COL.faint)[1], (has and COL.ink or COL.faint)[2],
            (has and COL.ink or COL.faint)[3])
        dd.id:SetText(has and tostring(sid) or "")
        local ddW = math.min(XU.DD_W, pw - x0 - 10)
        dd:SetWidth(ddW)
        dd:ClearAllPoints()
        dd:SetPoint("LEFT", self, "TOPLEFT", x0, -H / 2)
        dd:Show()
        local ranked = NS.IsForever == true and not aura
        local folX = x0 + ddW + 16
        local folOK = ranked and folX + 18 + 8 + (folFs:GetStringWidth() or 0) <= pw - 10
        -- an aura's unit after its field
        local onX = x0 + ddW + 10
        local unitOK = aura and onX + (onFs:GetStringWidth() or 0) + 8 + 110 <= pw - 10
        onFs:SetShown(unitOK)
        unitDD:SetShown(unitOK)
        if unitOK then
            onFs:ClearAllPoints()
            onFs:SetPoint("LEFT", self, "TOPLEFT", onX, -H / 2)
            unitDD:ClearAllPoints()
            unitDD:SetPoint("LEFT", onFs, "RIGHT", 8, 0)
            unitDD.Refresh()
        end
        fol:SetShown(folOK)
        folFs:SetShown(folOK)
        if folOK then
            fol:ClearAllPoints()
            fol:SetPoint("LEFT", self, "TOPLEFT", folX, -H / 2)
            fol:SetOn(R(r, k, "Follow") ~= false)
        end
        -- the states: the charge ones only for a charge spell
        local charged = not aura and XT.Charged(r, k)
        local cur = aura and XT.AuraState(r, k) or R(r, k, "State")
        local states = aura and XT.AURA_STATES or XT.SPELL_STATES
        local x, line = x0, 0
        for i, st in ipairs(states) do
            local ch = Chip(i)
            ch._state = st
            ch._ok = aura or charged or (st ~= "recharge" and st ~= "nocharges")
            ch._on = cur == st
            ch.fs:SetText(Tr(XT.STATE_CHIP[st]))
            local cw = math.ceil(ch.fs:GetStringWidth() or 0) + 24
            ch:SetWidth(cw)
            ch:ClearAllPoints()
            -- a narrow card wraps its chips onto another line
            if x > x0 and x + cw > pw - 10 then x, line = x0, line + 1 end
            ch:SetPoint("LEFT", self, "TOPLEFT", x, -H * (1.5 + line))
            PaintChip(ch)
            ch:Show()
            x = x + cw + 6
        end
        for i = #states + 1, #chips do chips[i]:Hide() end
        self:SetSize(pw, H * (2 + line))
        self:Show()
        -- a trigger just added opens its list once
        if r.id and want[r.id] == c.key then
            want[r.id] = nil
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    if dd:IsVisible() and w._card and w._card.key == c.key then XU.OpenPicker(owner, dd, r, k, Relay) end
                end)
            end
        end
        return H * (2 + line)
    end

    -- A While trigger: WHILE [chips joined by "or"] [+ Or...], and while it sets
    -- an opacity, FADES over [time] s, after [delay] s.
    function w:LayWhile(r, c, k, pw)
        local XT = NS.ExtTriggers
        self._card = c
        local H = XU.LINE_H
        local fadeOn = R(r, k, "AlphaOn") == true
        fill:SetVertexColor(COL.well[1], COL.well[2], COL.well[3], 1)
        if edge then
            edge:Lay()
            edge:Color(COL.line, { b = true, l = true, r = true })
        end
        for _, x in ipairs({ capSrc, capAura, capState, dd, fol, folFs, onFs, unitDD }) do x:Hide() end
        for _, ch in ipairs(chips) do ch:Hide() end
        local capW = math.max(56, math.ceil(math.max(capWhile:GetStringWidth() or 0, capFade:GetStringWidth() or 0)) + 12)
        local x0 = 10 + capW
        capWhile:ClearAllPoints()
        capWhile:SetPoint("LEFT", self, "TOPLEFT", 10, -H / 2)
        capWhile:Show()
        local _, list = XT.Conds(r, k)
        local words = XT.CondWords(r, k)
        local joiner = Tr(R(r, k, "All") == true and "and" or "or")
        local x, line = x0, 0
        -- a narrow card wraps its chips onto another line
        local function At(fs, cw)
            if x > x0 and x + cw > pw - 10 then x, line = x0, line + 1 end
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", self, "TOPLEFT", x, -H * (0.5 + line))
        end
        for i, key in ipairs(list) do
            local ch = CondChip(i)
            ch._key = key
            ch.fs:SetText(words[i])
            local cw = math.ceil(ch.fs:GetStringWidth() or 0) + 9 + 8 + 14
            ch:SetWidth(cw)
            At(ch, cw)
            ch:Show()
            x = x + cw + 6
            local j = Join(i)
            if i < #list then
                j:SetText(joiner)
                At(j, math.ceil(j:GetStringWidth() or 0))
                j:Show()
                x = x + math.ceil(j:GetStringWidth() or 0) + 6
            else
                j:Hide()
            end
        end
        for i = #list + 1, #condChips do condChips[i]:Hide() end
        for i = #list + 1, #joins do joins[i]:Hide() end
        addCond.fs:SetText(Tr(#list > 0 and "+ Or..." or "+ Pick a condition"))
        addCond:SetWidth(math.ceil(addCond.fs:GetStringWidth() or 0) + 20)
        At(addCond, addCond:GetWidth() or 0)
        addCond:Show()
        local rows = 1 + line + (fadeOn and 1 or 0)
        self:SetSize(pw, H * rows)
        -- the fade line
        for _, p in ipairs(fadeParts) do p:SetShown(fadeOn) end
        if fadeOn then
            local C = NS.Conditions
            capFade:ClearAllPoints()
            capFade:SetPoint("LEFT", self, "TOPLEFT", 10, -H * (1.5 + line))
            overL:ClearAllPoints()
            overL:SetPoint("LEFT", self, "TOPLEFT", x0, -H * (1.5 + line))
            overEB:ClearAllPoints()
            overEB:SetPoint("LEFT", overL, "RIGHT", 6, 0)
            afterL:ClearAllPoints()
            afterL:SetPoint("LEFT", overEB, "RIGHT", 6, 0)
            afterEB:ClearAllPoints()
            afterEB:SetPoint("LEFT", afterL, "RIGHT", 6, 0)
            secL:ClearAllPoints()
            secL:SetPoint("LEFT", afterEB, "RIGHT", 6, 0)
            if C and C.GetFade then
                if not overEB:HasFocus() then overEB:SetText(string.format("%g", C.GetFade(r, "fadeTime"))) end
                if not afterEB:HasFocus() then afterEB:SetText(string.format("%g", C.GetFade(r, "fadeDelay"))) end
            end
        end
        self:Show()
        -- a trigger just added opens its list once
        if r.id and want[r.id] == c.key then
            want[r.id] = nil
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    if addCond:IsVisible() and w._card and w._card.key == c.key then XU.OpenConds(owner, addCond, r, k, Relay) end
                end)
            end
        end
        return H * rows
    end
    return w
end
