-- AD_LoadTab: every item's Load Conditions tab: one sentence of where it loads, then only the rules in use, each added from a menu.
-- AD_Options' ConditionRows calls LT.Rows behind a nil check; every write goes through NS.Store, NS.Conditions and NS.LoadRules.
-- Every rule is a plain read, and the editors change saved data only, so nothing here touches a secret value.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end

local LT = {}
Options.LoadTab = LT

LT.SLOTS = 24
LT.ROW_H = 30
LT.ADD_H = 32
LT.MENU_CAT_W, LT.MENU_ITEM_W, LT.MENU_ITEM_H = 150, 190, 22
-- the editor open under a rule, per page; the who rules added this session
-- but still empty, per record (never saved)
LT.open, LT.added = {}, {}

LT.WHO = { "role", "hero", "talents", "faction", "char", "level", "known", "sets" }
LT.WHO_WORDS = { role = "Role", hero = "Hero Talents", talents = "Talents", faction = "Faction",
    char = "Only this character", level = "Level and Zone", known = "Known Spell", sets = "Set Pieces" }

local function K() return Options.LoadKit or {} end
local function Tr(s) return NS.AT.Tr(s) end
local function Refresh(pg)
    NS.AT.LayoutPage(pg)
    Options.RefreshAll()
end

-- The sentence

function LT.English()
    local l = GetLocale and GetLocale()
    return l == nil or l:sub(1, 2) == "en"
end

-- a condition's words inside the sentence: lower case in English, unless the
-- first word carries a capital of its own (PvP)
function LT.Lower(s)
    if not LT.English() then return s end
    local first, rest = s:match("^(%S+)(.*)$")
    if not first then return s end
    local tail = first:sub(2)
    if tail ~= tail:lower() then return s end
    return first:sub(1, 1):lower() .. tail .. rest
end

function LT.Join(list, word)
    if #list <= 1 then return list[1] or "" end
    return table.concat(list, " " .. Tr(word) .. " ")
end

-- the class (and on retail spec) words: every class, or the ones on
function LT.ClassWords(r)
    local Store = NS.Store
    local on, all = {}, true
    local specless = Store.Specless and Store.Specless()
    for _, cls in ipairs(Store.ClassSpecMatrix()) do
        if Store.ClassConditionState(r, cls.tag) then
            local specs, every = {}, true
            if not specless then
                for _, sp in ipairs(cls.specs) do
                    if Store.SpecConditionState(r, cls.tag, sp.id) then specs[#specs + 1] = sp.name
                    else every = false end
                end
            end
            if every or #specs == 0 then
                on[#on + 1] = cls.name
            else
                on[#on + 1] = Tr("%s (%s)"):format(cls.name, table.concat(specs, ", "))
                all = false
            end
        else
            all = false
        end
    end
    if all then return Tr("every class") end
    if #on == 0 then return Tr("no class") end
    return table.concat(on, ", ")
end

-- every other who rule in use, a few words each
function LT.Extras(r)
    local Store, C = NS.Store, NS.Conditions
    local c = r.c
    local out = {}
    local specless = Store.Specless and Store.Specless()
    if c.roles and not specless then
        local names = {}
        for _, role in ipairs(Store.ROLES or {}) do
            if c.roles[role] then
                local w = Options.RetailWho and Options.RetailWho.ROLE_WORDS[role] or role
                names[#names + 1] = Tr(w)
            end
        end
        out[#out + 1] = #names == 0 and Tr("no role") or Tr("as %s"):format(LT.Join(names, "or"))
    end
    if c.heroes and not specless then
        local names, cat = {}, NS.TalentCatalog
        for id in pairs(c.heroes) do
            names[#names + 1] = (cat and cat.HeroName and cat.HeroName(id)) or Tr("hero %s"):format(id)
        end
        table.sort(names)
        out[#out + 1] = #names == 0 and Tr("no hero tree") or LT.Join(names, "or")
    end
    local nt = #Store.TalentList(r)
    if nt == 1 then out[#out + 1] = Tr("with 1 talent rule")
    elseif nt > 1 then out[#out + 1] = Tr("with %d talent rules"):format(nt) end
    if c.factions then
        local on = {}
        for _, f in ipairs(C and C.FACTIONS or {}) do
            if c.factions[f] then on[#on + 1] = f end
        end
        out[#out + 1] = (#on == 0 and Tr("no faction")) or (on[1] == "Horde" and Tr("Horde only")) or Tr("Alliance only")
    end
    if c.chars then
        out[#out + 1] = c.chars[Store.CharKey()] and Tr("this character only") or Tr("another character only")
    end
    local lo, hi = tonumber(c.levelMin), tonumber(c.levelMax)
    if lo and hi then
        out[#out + 1] = (lo == hi) and Tr("level %d only"):format(lo) or Tr("levels %d to %d"):format(lo, hi)
    elseif lo then
        out[#out + 1] = Tr("level %d and up"):format(lo)
    elseif hi then
        out[#out + 1] = Tr("level %d and below"):format(hi)
    end
    local listed = type(c.zones) == "table" and c.zones[1] ~= nil
    if listed and c.zoneMode == "in" then out[#out + 1] = Tr("in the listed zones")
    elseif listed and c.zoneMode == "out" then out[#out + 1] = Tr("outside the listed zones") end
    if (c.knownMode == "known" or c.knownMode == "unknown") and c.knownSpell then
        local nm = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(c.knownSpell) -- raw-id: the typed spell, for the editor's words
        if issecretvalue and issecretvalue(nm) then nm = nil end
        local what = (type(nm) == "string" and nm ~= "") and nm or Tr("spell %s"):format(c.knownSpell)
        out[#out + 1] = (c.knownMode == "known") and Tr("once you know %s"):format(what) or Tr("until you know %s"):format(what)
    end
    if C and C.SetRule and not specless then
        local id, n = C.SetRule(r)
        if id then out[#out + 1] = Tr("wearing %d of %s"):format(n, C.SetName(id)) end
    end
    return out
end

-- the checked conditions of a list, in the vocabulary's order; foreign ones
-- (the other game version's) carry foreign = true
function LT.Keys(r, list)
    local C = NS.Conditions
    local out = {}
    if not (r and C and C.VOCAB) then return out end
    for _, d in ipairs(C.VOCAB) do
        if C.Has(r, list, d.key) then
            out[#out + 1] = { key = d.key, d = d, foreign = d.avail ~= nil and not d.avail() }
        end
    end
    return out
end

function LT.Words(r, list)
    local out = {}
    for _, e in ipairs(LT.Keys(r, list)) do
        if not e.foreign then out[#out + 1] = LT.Lower(Tr(e.d.text)) end
    end
    return out
end

-- The whole sentence. whenOn: the Load When lists apply to this record.
function LT.Sentence(r, whenOn)
    if not r then return "" end
    if r.c.never == true then return Tr("Never loads: Never load is on.") end
    local C = NS.Conditions
    local who = LT.ClassWords(r)
    local ex = LT.Extras(r)
    if #ex > 0 then who = who .. ", " .. table.concat(ex, ", ") end
    local w = (whenOn and C) and LT.Words(r, "loadWhen") or {}
    local code = whenOn and LT.CodeIn(r, "load")
    local s
    if #w > 0 and code then
        s = Tr("Loads for %s while %s, and while its code answers yes."):format(who,
            LT.Join(w, C.MatchAll(r, "loadWhen") and "and" or "or"))
    elseif #w > 0 then
        s = Tr("Loads for %s while %s."):format(who, LT.Join(w, C.MatchAll(r, "loadWhen") and "and" or "or"))
    elseif code then
        s = Tr("Loads for %s while its code answers yes."):format(who)
    else
        s = Tr("Loads for %s."):format(who)
    end
    local n = (whenOn and C) and LT.Words(r, "loadNever") or {}
    if whenOn and LT.CodeIn(r, "never") then n[#n + 1] = Tr("its code answers yes") end
    if #n > 0 then s = s .. " " .. Tr("Never while %s."):format(LT.Join(n, "or")) end
    return s
end

-- The who rules

-- A who rule shows while it holds something, or once added from the menu.
function LT.WhoUsed(r, key)
    if not r then return false end
    local Store, C, LR = NS.Store, NS.Conditions, NS.LoadRules
    local c = r.c
    local added = LT.added[r.id]
    if added and added[key] then return true end
    if key == "role" then return c.roles ~= nil end
    if key == "hero" then return c.heroes ~= nil end
    if key == "talents" then return #Store.TalentList(r) > 0 end
    if key == "faction" then return c.factions ~= nil end
    if key == "char" then return c.chars ~= nil end
    if key == "level" then return LR ~= nil and (LR.Has(r) or c.zoneMode ~= nil) end
    if key == "known" then return c.knownMode ~= nil end
    if key == "sets" then return c.setID ~= nil end
    return false
end

-- Offered on this client: the retail-only ones nowhere else, the set pieces
-- and level rules only where their module loaded.
function LT.WhoOffered(key)
    local retail = NS.IsForever ~= true
    if key == "role" or key == "hero" then return retail and Options.RetailWhoRows ~= nil end
    if key == "sets" then return retail and Options.SetPiecesRows ~= nil end
    if key == "level" then return Options.LoadRuleRows ~= nil and NS.LoadRules ~= nil end
    return true
end

function LT.WhoRemove(r, key)
    local Store, C, LR = NS.Store, NS.Conditions, NS.LoadRules
    if key == "role" then Store.ClearRoles(r)
    elseif key == "hero" then Store.ClearHeroes(r)
    elseif key == "talents" then Store.ClearTalents(r)
    elseif key == "faction" then C.ClearFactions(r)
    elseif key == "char" then Store.ClearCharCondition(r)
    elseif key == "level" then LR.Clear(r)
    elseif key == "known" then Store.SetKnownMode(r, "off")
    elseif key == "sets" then C.SetSetID(r, nil) end
    if LT.added[r.id] then LT.added[r.id][key] = nil end
end

function LT.WhoAdd(r, key, pg)
    LT.added[r.id] = LT.added[r.id] or {}
    LT.added[r.id][key] = true
    if key == "char" then
        if not r.c.chars then NS.Store.ToggleCharCondition(r) end
        LT.open[pg] = nil
    else
        LT.open[pg] = key
    end
end

-- a who rule's detail words
function LT.WhoDetail(r, key)
    local Store, C = NS.Store, NS.Conditions
    local c = r.c
    if key == "class" then return LT.ClassWords(r) end
    if key == "talents" then
        local sum = Options.TalentSummary and Options.TalentSummary(r) or ""
        return sum ~= "" and sum or Tr("none picked, any build")
    end
    if key == "faction" then
        local on = {}
        for _, f in ipairs(C.FACTIONS or {}) do
            if C.FactionOn(r, f) then on[#on + 1] = Tr(f) end
        end
        if #on == #(C.FACTIONS or {}) then return Tr("both") end
        return #on == 0 and Tr("none") or table.concat(on, ", ")
    end
    if key == "char" then
        if c.chars and c.chars[Store.CharKey()] then return Store.CharKey() end
        local names = {}
        for k in pairs(c.chars or {}) do names[#names + 1] = k end
        table.sort(names)
        return Tr("Locked to another character: %s"):format(table.concat(names, ", "))
    end
    if key == "level" then return Options.LoadRuleText and Options.LoadRuleText(r) or "" end
    if key == "known" then return Options.KnownRuleText and Options.KnownRuleText(r) or "" end
    if key == "sets" then
        local id, n = C.SetRule(r)
        if not id then return Tr("No set rule.") end
        return Tr("at least %d of %s"):format(n, C.SetName(id))
    end
    if key == "role" or key == "hero" then
        local ex = {}
        local roles, heroes = c.roles, c.heroes
        if key == "role" then
            for _, role in ipairs(Store.ROLES or {}) do
                if Store.RoleOn(r, role) then
                    ex[#ex + 1] = Tr(Options.RetailWho and Options.RetailWho.ROLE_WORDS[role] or role)
                end
            end
            if roles == nil then return Tr("any role") end
        else
            for _, t in ipairs(Store.HeroTrees()) do
                if Store.HeroOn(r, t.id) then ex[#ex + 1] = t.name end
            end
            if heroes == nil then return Tr("any hero tree") end
        end
        return #ex == 0 and Tr("none") or table.concat(ex, ", ")
    end
    return ""
end

-- Drawing

-- A rule: a box with its group's accent on the left edge, its name, its
-- detail, Change (or Done while its editor is open) and a red x.
-- spec = { key, name(r), detail(r), group = "who" | "when" | "never",
-- editable, removable(r), remove(r) }
function LT.RuleRow(pg, vis, spec)
    local AT, COL = NS.AT, NS.AT.COL
    local kit = Options.EffectsTab and Options.EffectsTab.Kit
    local row = AT.AddRow(pg, LT.ROW_H, vis)
    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, -2)
    box:SetPoint("BOTTOMRIGHT", 0, 2)
    AT.Skin(box, COL.box, COL.line)
    local edge = box:CreateTexture(nil, "ARTWORK")
    edge:SetTexture(AT.WHITE)
    edge:SetPoint("TOPLEFT", 0, 0)
    edge:SetPoint("BOTTOMLEFT", 0, 0)
    edge:SetWidth(3 * AT.Px(box))
    local ink = LT.Accent(spec.group)
    edge:SetVertexColor(ink[1], ink[2], ink[3], 1)
    local name = box:CreateFontString(nil, "OVERLAY")
    name:SetFont(AT.FONT, 12, "")
    name:SetPoint("LEFT", 12, 0)
    name:SetWordWrap(false)
    name:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    local x
    if kit and kit.RedX then
        x = kit.RedX(box, 18)
    else
        x = AT.MakeSmallButton(box, "x", 18)
        x:SetSize(18, 18)
    end
    x:SetPoint("RIGHT", -6, 0)
    AT.Tooltip(x, "Remove", "Takes this rule off.")
    local btn
    if spec.editable then
        btn = AT.MakeSmallButton(box, "Change", 60)
        btn:SetHeight(20)
        btn.fs:SetFont(AT.FONT, 10, "")
        btn:SetScript("OnClick", function()
            AT.CloseDropdown()
            LT.open[pg] = (LT.open[pg] ~= spec.key) and spec.key or nil
            Refresh(pg)
        end)
    end
    local detail = box:CreateFontString(nil, "OVERLAY")
    detail:SetFont(AT.FONT, 11, "")
    detail:SetPoint("LEFT", name, "RIGHT", 10, 0)
    detail:SetJustifyH("LEFT")
    detail:SetWordWrap(false)
    detail:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    row._adRule = spec.key
    row._adRuleName, row._adRuleDetail, row._adRuleX, row._adRuleBtn = name, detail, x, btn
    row._sync = function()
        local r = spec.ctx()
        if not r then return end
        name:SetText(spec.name(r))
        detail:SetText(spec.detail and spec.detail(r) or "")
        local canX = spec.removable == nil or spec.removable(r)
        x:SetShown(canX)
        local right = canX and x or nil
        if btn then
            btn:ClearAllPoints()
            if right then btn:SetPoint("RIGHT", right, "LEFT", -6, 0) else btn:SetPoint("RIGHT", -6, 0) end
            btn:SetLabel(LT.open[pg] == spec.key and "Done" or (spec.editWord or "Change"))
            right = btn
        end
        detail:ClearAllPoints()
        detail:SetPoint("LEFT", name, "RIGHT", 10, 0)
        if right then detail:SetPoint("RIGHT", right, "LEFT", -8, 0) else detail:SetPoint("RIGHT", -8, 0) end
    end
    x:SetScript("OnClick", function()
        local r = spec.ctx()
        AT.CloseDropdown()
        if r then spec.remove(r) end
        if LT.open[pg] == spec.key then LT.open[pg] = nil end
        Refresh(pg)
    end)
    return row
end

function LT.Accent(group)
    local COL = NS.AT.COL
    local kit = Options.EffectsTab and Options.EffectsTab.Kit
    if group == "never" then return COL.danger end
    if group == "when" then return COL.arc end
    return (kit and kit.GREEN) or COL.arc
end

-- + Load for... / + Load while... / + Never while...: a dashed green button;
-- fill(menu, button) lays its menu out
function LT.AddRow(pg, vis, word, tip, fill, search)
    local AT, COL = NS.AT, NS.AT.COL
    local kit = Options.EffectsTab and Options.EffectsTab.Kit
    local row = AT.AddRow(pg, LT.ADD_H, vis)
    local b = CreateFrame("Button", nil, row)
    b:SetHeight(22)
    b:SetPoint("LEFT", 0, 0)
    b.fs = b:CreateFontString(nil, "OVERLAY")
    b.fs:SetFont(AT.FONT, 12, "")
    b.fs:SetPoint("LEFT", 10, 0)
    local green = (kit and kit.GREEN) or COL.arc
    local greenEdge = (kit and kit.GREEN_EDGE) or COL.line2
    b.fs:SetTextColor(green[1], green[2], green[3])
    b.fs:SetText(Tr(word))
    b:SetWidth(math.ceil(b.fs:GetStringWidth() or 60) + 20)
    local dash = kit and kit.DashEdge and kit.DashEdge(b)
    if dash then dash:Lay(b:GetWidth(), 22, greenEdge) end
    local owner = K().Owner and K().Owner() or nil
    local menu = kit and kit.Menu and kit.Menu(b, owner)
    b._adMenu = menu
    if menu and dash then menu:HookScript("OnHide", function() dash:Color(greenEdge) end) end
    b:SetScript("OnEnter", function() if dash then dash:Color(green) end end)
    b:SetScript("OnLeave", function() if dash then dash:Color((menu and menu:IsShown()) and green or greenEdge) end end)
    AT.Tooltip(b, word, tip)
    b:SetScript("OnClick", function()
        if not menu then return end
        if AT.openDropdown == menu then
            AT.CloseDropdown()
            return
        end
        AT.CloseDropdown()
        fill(menu, b, true)
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
        AT.openDropdown = menu
        menu:Show()
    end)
    row._sync = function()
        b.fs:SetText(Tr(word))
        b:SetWidth(math.ceil(b.fs:GetStringWidth() or 60) + 20)
        if dash then dash:Lay(b:GetWidth(), 22, (menu and menu:IsShown()) and green or greenEdge) end
    end
    row._adSearch = search
    row._adAdd = b
    return row
end

-- lays a menu out from columns: each { w, items = { { text, title, on, cur, pick } } }
function LT.FillMenu(menu, cols)
    local COL = NS.AT.COL
    local kit = Options.EffectsTab and Options.EffectsTab.Kit
    local mid = (kit and kit.MidInk and kit.MidInk()) or COL.dim
    local n, x, tall = 0, 1, 0
    for _, col in ipairs(cols) do
        local y = -3
        local per = col.rows or #col.items
        for i, it in ipairs(col.items) do
            n = n + 1
            local b = menu:Item(n, LT.MENU_ITEM_H)
            b:Show()
            b:ClearAllPoints()
            local cx = x + math.floor((i - 1) / per) * col.w
            local cy = y - ((i - 1) % per) * LT.MENU_ITEM_H
            b:SetPoint("TOPLEFT", menu, "TOPLEFT", cx, cy)
            b:SetWidth(col.w - 2)
            b:SetHeight(LT.MENU_ITEM_H)
            b._fs:ClearAllPoints()
            b._fs:SetPoint("LEFT", it.title and 9 or 14, 0)
            b._fs:SetText(it.text)
            local ink = it.title and COL.faint or (it.cur and COL.arc) or (it.on and mid) or COL.faint
            b._fs:SetTextColor(ink[1], ink[2], ink[3])
            -- the kit's leave paints every item mid ink: the picked category keeps its accent
            b._adInk = ink
            if not b._adHooked then
                b._adHooked = true
                b:HookScript("OnLeave", function(self)
                    local c = self._adInk
                    if c then self._fs:SetTextColor(c[1], c[2], c[3]) end
                end)
            end
            b:EnableMouse(it.on == true or it.cur == true)
            b._adPick = it.pick
            b._adText = it.text
            b._adOn = it.on == true
            b:SetScript("OnClick", function(self) if self._adPick then self._adPick() end end)
            tall = math.max(tall, 3 + math.min(i, per) * LT.MENU_ITEM_H + 3)
        end
        local ncol = math.max(1, math.ceil(#col.items / per))
        x = x + ncol * col.w
    end
    for i = n + 1, #menu._items do menu._items[i]:Hide() end
    menu:SetSize(x + 1, math.max(tall, 28))
    menu._adCount = n
end

-- a list's menu: the categories on the left (the first one picked each time
-- it opens), the picked one's conditions on the right (two columns when
-- long); a condition already in either list is greyed
function LT.WhileMenu(pg, ctx, list, state)
    local C = NS.Conditions
    return function(menu, b, fresh)
        local r = ctx()
        if not r then return end
        if fresh then state.cat = nil end
        local cats = {}
        for _, cat in ipairs(C.CATEGORIES) do
            local items = {}
            for _, d in ipairs(C.VOCAB) do
                if d.cat == cat.id and C.Offered(d, r, list) then items[#items + 1] = d end
            end
            if #items > 0 then cats[#cats + 1] = { cat = cat, items = items } end
        end
        -- the player's own code, one per item, in either list
        local CC = NS.CustomCode
        if CC then cats[#cats + 1] = { cat = { id = "code", text = "Custom Code" }, code = true } end
        if #cats == 0 then return end
        local cur = state.cat
        local found = false
        for _, e in ipairs(cats) do if e.cat.id == cur then found = true end end
        if not found then cur = cats[1].cat.id end
        state.cat = cur
        local left, right = {}, {}
        for _, e in ipairs(cats) do
            local on = e.cat.id == cur
            left[#left + 1] = { text = Tr(e.cat.text), on = true, cur = on, pick = function()
                state.cat = e.cat.id
                LT.WhileMenu(pg, ctx, list, state)(menu, b)
            end }
            if on and e.code then
                local has = CC.Get(r) ~= nil
                right[#right + 1] = { text = Tr(list == "loadNever" and "Never load while its code answers yes"
                    or "Load while its code answers yes"), on = not has, pick = function()
                    NS.AT.CloseDropdown()
                    local rr = ctx()
                    if rr and not CC.Get(rr) then CC.New(rr, list == "loadNever" and "never" or "load") end
                    LT.open[pg] = "code"
                    Refresh(pg)
                end }
            elseif on then
                for _, d in ipairs(e.items) do
                    local used = C.Has(r, "loadWhen", d.key) or C.Has(r, "loadNever", d.key)
                    right[#right + 1] = { text = Tr(d.text), on = not used, pick = function()
                        NS.AT.CloseDropdown()
                        local rr = ctx()
                        if rr and not C.Has(rr, list, d.key) then C.Toggle(rr, list, d.key) end
                        Refresh(pg)
                    end }
                end
            end
        end
        LT.FillMenu(menu, { { w = LT.MENU_CAT_W, items = left },
            { w = LT.MENU_ITEM_W, items = right, rows = (#right > 7) and math.ceil(#right / 2) or #right } })
    end
end

function LT.WhoMenu(pg, ctx)
    return function(menu)
        local r = ctx()
        if not r then return end
        local items = {}
        for _, key in ipairs(LT.WHO) do
            if LT.WhoOffered(key) then
                local used = LT.WhoUsed(r, key)
                items[#items + 1] = { text = Tr(LT.WHO_WORDS[key]), on = not used, pick = function()
                    NS.AT.CloseDropdown()
                    local rr = ctx()
                    if rr then LT.WhoAdd(rr, key, pg) end
                    Refresh(pg)
                end }
            end
        end
        LT.FillMenu(menu, { { w = LT.MENU_ITEM_W, items = items } })
    end
end

-- The tab

function LT.Rows(pg, ctx, tabVisible, isLayout)
    local AT, Store, C = NS.AT, NS.Store, NS.Conditions
    local COL = AT.COL
    local uiStore = Store.UI()
    local matrix = Store.ClassSpecMatrix()
    local anySpecs = false
    for _, cls in ipairs(matrix) do
        if #cls.specs > 0 then anySpecs = true break end
    end
    local loadVisible = tabVisible
    local open = function(key) return LT.open[pg] == key end

    AT.Section(pg, nil)
    LT.SentenceRow(pg, ctx, loadVisible)

    -- every rule folds away while Never load is on: none of them can load it
    tabVisible = function()
        local r = ctx()
        return loadVisible() and not (r ~= nil and r.c ~= nil and r.c.never == true)
    end
    local whenVis = function()
        if not (tabVisible() and C) then return false end
        local r = ctx()
        local inGroup, packed = false, false
        if K().InAuraGroup then inGroup, packed = K().InAuraGroup(r) end
        -- a wheel's key cannot change in combat, so it takes no Load When rules
        return not packed and not (r and r.type == "bar" and r.barKind == "wheel")
    end

    -- Loads for
    Options.BuildYield()
    AT.Section(pg, "Loads for", { visibleFn = tabVisible })
    LT.RuleRow(pg, tabVisible, { key = "class", ctx = ctx, group = "who", editable = true,
        name = function() return Tr(anySpecs and "Class and spec" or "Class") end,
        detail = function(r) return LT.ClassWords(r) end,
        removable = function() return false end, remove = function() end })
    LT.ClassEditor(pg, ctx, function() return tabVisible() and open("class") end, matrix, anySpecs)
    LT.StrayRows(pg, ctx, tabVisible, anySpecs)
    if isLayout and Options.LayoutFollow then
        Options.LayoutFollow.Rows(pg, ctx, tabVisible, anySpecs)
    end
    local function who(key, editable, editor)
        if not LT.WhoOffered(key) then return end
        local vis = function() return tabVisible() and LT.WhoUsed(ctx(), key) end
        LT.RuleRow(pg, vis, { key = key, ctx = ctx, group = "who", editable = editable,
            name = function() return Tr(LT.WHO_WORDS[key]) end,
            detail = function(r) return LT.WhoDetail(r, key) end,
            remove = function(r) LT.WhoRemove(r, key) end })
        if editor then editor(function() return vis() and open(key) end) end
    end
    who("role", true, function(v) Options.RetailWhoRows(pg, ctx, v, uiStore, { bare = true, part = "role" }) end)
    who("hero", true, function(v) Options.RetailWhoRows(pg, ctx, v, uiStore, { bare = true, part = "hero" }) end)
    who("talents", true, function(v) LT.TalentEditor(pg, ctx, v, matrix) end)
    who("faction", true, function(v) LT.FactionEditor(pg, ctx, v) end)
    who("char", false)
    who("level", true, function(v) Options.LoadRuleRows(pg, ctx, v, uiStore, K().Owner and K().Owner(), true) end)
    who("known", true, function(v) LT.KnownEditor(pg, ctx, v) end)
    who("sets", true, function(v) Options.SetPiecesRows(pg, ctx, v, uiStore, K().Owner and K().Owner(), true) end)
    local whoSearch = function()
        local out = { "Classes", "Class and Spec", "Check all", "Uncheck all" }
        for _, key in ipairs(LT.WHO) do
            if LT.WhoOffered(key) then out[#out + 1] = LT.WHO_WORDS[key] end
        end
        return out
    end
    LT.AddRow(pg, tabVisible, "+ Load for...", "Load it only for a role, talents, a faction, this character, a level or zone, or a known spell.",
        LT.WhoMenu(pg, ctx), whoSearch)

    if C then
        LT.ListRows(pg, ctx, whenVis, "loadWhen", "Loads only while", "+ Load while...",
            "Load it only while one of these holds (or all of them, by Match).",
            "Nothing here: it loads all the time.")
        LT.ListRows(pg, ctx, whenVis, "loadNever", "Never while", "+ Never while...",
            "Keep it unloaded while any of these holds. This wins over Loads only while.",
            "Nothing here.")
        AT.Section(pg, nil)
        -- A packed member keeps its own rules: they apply again once its group's
        -- Close gaps is off. saved: the note for a member that has some.
        local packedNote = function(saved)
            local r = ctx()
            local _, packed = false, false
            if K().InAuraGroup then _, packed = K().InAuraGroup(r) end
            if not (tabVisible() and packed) then return false end
            local own = (C.RangeRule ~= nil and C.RangeRule(r) ~= nil) or (C.SetRule ~= nil and C.SetRule(r) ~= nil)
                or (NS.LoadRules ~= nil and NS.LoadRules.Has(r))
                or (NS.CustomCode ~= nil and NS.CustomCode.Get(r) ~= nil)
            for _, list in ipairs(C.LISTS or {}) do
                if C.Count(r, list) > 0 then own = true end
            end
            return own == saved
        end
        AT.RowDesc(pg, "With Close gaps on, set Loads only while and Never while on the Aura Group.", 20,
            function() return packedNote(false) end)
        AT.RowDesc(pg, "This icon's own rules wait until Close gaps is off: set these on the Aura Group.", 20,
            function() return packedNote(true) end)
        AT.RowDesc(pg, "A wheel loads by class, spec, talents and spells: its key cannot change during combat.", 20,
            function()
                local r = ctx()
                return tabVisible() and r ~= nil and r.type == "bar" and r.barKind == "wheel"
            end)
    else
        AT.Section(pg, nil)
        AT.RowDesc(pg, K().COND_RESTART or "Type /reload once to turn these on.", 20, tabVisible)
    end
    AT.Section(pg, nil)
end

-- the card on top: the sentence, and Never load beside it
function LT.SentenceRow(pg, ctx, vis)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local row = AT.AddRow(pg, 64, vis)
    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", 0, 6)
    AT.Skin(box, COL.box, COL.steel)
    local cap = box:CreateFontString(nil, "OVERLAY")
    cap:SetFont(AT.FONT, 10, "")
    cap:SetPoint("TOPLEFT", 12, -9)
    cap:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    local fs = box:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 13, "")
    fs:SetPoint("TOPLEFT", 12, -25)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    local cb = AT.MakeCheckbox(box)
    local nl = box:CreateFontString(nil, "OVERLAY")
    nl:SetFont(AT.FONT, 12, "")
    nl:SetPoint("TOPRIGHT", -12, -9)
    nl:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    cb:SetPoint("RIGHT", nl, "LEFT", -6, 0)
    cb:SetScript("OnClick", function()
        local r = ctx()
        if r and r.c then Store.SetNever(r, not (r.c.never == true)) end
        Refresh(pg)
    end)
    cb:HookScript("OnEnter", function() cb:SetHover(true) end)
    cb:HookScript("OnLeave", function() cb:SetHover(false) end)
    AT.Tooltip(cb, "Never load", "Keeps it without loading it anywhere, until you untick this.")
    row._adSentence, row._adNever = fs, cb
    row._adSearch = function() return { "Never load", "Where it shows" } end
    row._sync = function()
        local r = ctx()
        if not r then return end
        cap:SetText(Tr("WHERE IT SHOWS"))
        nl:SetText(Tr("Never load"))
        cb:SetOn(r.c ~= nil and r.c.never == true)
        local C = NS.Conditions
        local whenOn = C ~= nil
        if whenOn and K().InAuraGroup then
            local _, packed = K().InAuraGroup(r)
            if packed then whenOn = false end
        end
        if r.type == "bar" and r.barKind == "wheel" then whenOn = false end
        fs:SetText(LT.Sentence(r, whenOn))
        local w = row:GetWidth() or 0
        if w < 90 then w = (pg:GetWidth() or 0) - 24 end
        local roomR = math.ceil((nl:GetStringWidth() or 60)) + 18 + 6 + 24
        if w > 90 then fs:SetWidth(math.max(120, w - 24 - roomR)) end
        local want = math.max(58, math.floor((fs:GetStringHeight() or 14) + 25 + 12 + 6))
        if row._h ~= want then
            row._h = want
            row:SetHeight(want)
        end
    end
    return row
end

-- A Loads only while / Never while list: Match once two are in, a rule per
-- condition, an empty line, + Load while... and its menu.
function LT.ListRows(pg, ctx, vis, list, title, word, tip, emptyWords)
    local AT, C = NS.AT, NS.Conditions
    Options.BuildYield()
    AT.Section(pg, title, { visibleFn = vis })
    if list == "loadWhen" then
        AT.RowDropdown(pg, K().Owner and K().Owner(), "Match",
            function()
                local r = ctx()
                return (r and C.MatchAll(r, list)) and "all" or "any"
            end,
            function(v)
                local r = ctx()
                if r then C.SetMatchAll(r, list, v == "all") end
                Options.RefreshAll()
            end,
            function() return {
                { value = "any", text = "Any one of them" },
                { value = "all", text = "All of them" },
            } end,
            function()
                if not vis() then return false end
                local r = ctx()
                return r ~= nil and C.Count(r, list) > 1
            end)
    end
    for i = 1, LT.SLOTS do
        Options.BuildYield()
        local slotVis = function()
            if not vis() then return false end
            return LT.Keys(ctx(), list)[i] ~= nil
        end
        LT.RuleRow(pg, slotVis, { key = list .. i, ctx = ctx, group = (list == "loadNever") and "never" or "when",
            editable = false,
            name = function(r)
                local e = LT.Keys(r, list)[i]
                return e and Tr(e.d.text) or ""
            end,
            detail = function(r)
                local e = LT.Keys(r, list)[i]
                if not e then return "" end
                if e.foreign then return Tr("For the other game version: ignored here.") end
                for _, cat in ipairs(C.CATEGORIES) do
                    if cat.id == e.d.cat then return Tr(cat.text) end
                end
                return ""
            end,
            remove = function(r)
                local e = LT.Keys(r, list)[i]
                if e then C.Toggle(r, list, e.key) end
            end })
    end
    local use = (list == "loadNever") and "never" or "load"
    if NS.CustomCode then LT.CodeRows(pg, ctx, vis, use) end
    AT.RowDesc(pg, emptyWords, 22, function()
        if not vis() then return false end
        local r = ctx()
        return r ~= nil and LT.Keys(r, list)[1] == nil and not LT.CodeIn(r, use)
    end)
    if list == "loadWhen" then
        -- the game plays an aura icon's sounds itself, so unloading cannot stop them
        AT.RowDesc(pg, "Unloaded, it is hidden; its aura sounds still play.", 20, function()
            if not vis() then return false end
            local r = ctx()
            return r ~= nil and r.kind == "aura" and C.Count(r, list) > 0
        end)
    end
    local state = {}
    LT.AddRow(pg, vis, word, tip, LT.WhileMenu(pg, ctx, list, state), function()
        local r = ctx()
        local out = NS.CustomCode and { "Custom Code" } or {}
        for _, d in ipairs(C.VOCAB) do
            if C.Offered(d, r, list) then out[#out + 1] = d.text end
        end
        return out
    end)
end

-- Editors under a rule

-- the class (and spec) boxes, Check all / Uncheck all, each class's Talents
function LT.ClassEditor(pg, ctx, tabVisible, matrix, anySpecs)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    AT.RowDesc(pg, "Every box checked = shows everywhere.", 18, tabVisible)
    local btnRow = AT.AddRow(pg, 24, tabVisible)
    local allB = AT.MakeSmallButton(btnRow, "Check all", 76)
    allB:SetPoint("LEFT", 4, 0)
    allB:SetHeight(18)
    allB.fs:SetFont(AT.FONT, 10, "")
    local noneB = AT.MakeSmallButton(btnRow, "Uncheck all", 86)
    noneB:SetPoint("LEFT", allB, "RIGHT", 6, 0)
    noneB:SetHeight(18)
    noneB.fs:SetFont(AT.FONT, 10, "")
    AT.Tooltip(allB, "Check all", "Show everywhere - clears every class and spec restriction.")
    AT.Tooltip(noneB, "Uncheck all", "Clears the whole matrix so you can check just the classes or specs you want.")
    allB:SetScript("OnClick", function()
        local r = ctx()
        if r then Store.SetAllSpecs(r, true) end
        Refresh(pg)
    end)
    noneB:SetScript("OnClick", function()
        local r = ctx()
        if r then Store.SetAllSpecs(r, false) end
        Refresh(pg)
    end)
    if anySpecs then
        -- Each row reads box, name, Talents button, then the spec columns, laid
        -- out from measured widths so nothing clips or overlaps and the columns
        -- line up across rows. Too narrow for that on one line (Druid's four
        -- specs at the window's minimum width), every class row takes two:
        -- name and button above, the specs below.
        local lines, lastKey = {}, nil
        local function At(f, row, x, line)
            f:ClearAllPoints()
            f:SetPoint("LEFT", row, "TOPLEFT", x, -11 - (line - 1) * 22)
        end
        local function PlaceClassRows()
            if #lines == 0 then return false end
            local w = lines[1].row:GetWidth() or 0
            if w < 90 then w = (pg:GetWidth() or 0) - 24 end
            if w < 90 then w = 10000 end
            local key = math.floor(w) .. "|" .. #lines .. "|" .. tostring(AT.FONT)
            if key == lastKey then return false end
            local nameW, specW = 0, 0
            for _, l in ipairs(lines) do
                nameW = math.max(nameW, math.ceil(l.fs:GetStringWidth() or 0))
                for _, c in ipairs(l.cells) do
                    specW = math.max(specW, math.ceil(c.fs:GetStringWidth() or 0))
                end
            end
            -- a font that has not measured yet places now and measures again
            lastKey = (nameW > 0 and specW > 0) and key or nil
            local btnX = 28 + nameW + 6
            local x0 = btnX + lines[1].tb:GetWidth() + 8
            local step = math.max(104, 30 + specW)
            local need = 0
            for _, l in ipairs(lines) do
                local n = #l.cells
                if n > 0 then
                    local last = math.ceil(l.cells[n].fs:GetStringWidth() or 0)
                    need = math.max(need, x0 + (n - 1) * step + 22 + last)
                end
            end
            local narrow = need > w - 4
            local h = narrow and 44 or 22
            local changed = false
            for _, l in ipairs(lines) do
                At(l.tb, l.row, btnX, 1)
                for i, c in ipairs(l.cells) do
                    if narrow then At(c.cb, l.row, 28 + (i - 1) * step, 2)
                    else At(c.cb, l.row, x0 + (i - 1) * step, 1) end
                end
                if l.row._h ~= h then
                    l.row._h = h
                    l.row:SetHeight(h)
                    changed = true
                end
            end
            return changed
        end
        for _, cls in ipairs(matrix) do
            Options.BuildYield()
            local row = AT.AddRow(pg, 22, tabVisible)
            local cb = AT.MakeCheckbox(row)
            cb:SetPoint("LEFT", row, "TOPLEFT", 4, -11)
            local fs = row:CreateFontString(nil, "OVERLAY")
            fs:SetFont(AT.FONT, 10, "")
            fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
            fs:SetText(cls.name)
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls.tag]
            if cc then fs:SetTextColor(cc.r, cc.g, cc.b)
            else fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3]) end
            cb:SetScript("OnClick", function()
                local r = ctx()
                if r then
                    local any = Store.ClassConditionState(r, cls.tag)
                    Store.SetClassSpecs(r, cls.tag, not any)
                end
                Refresh(pg)
            end)
            cb:HookScript("OnEnter", function() cb:SetHover(true) end)
            cb:HookScript("OnLeave", function() cb:SetHover(false) end)
            local tb = Options.TalentClassButton(row, ctx, cls.tag, cls.name)
            row._spec = {}
            row._adClass = cls.tag
            lines[#lines + 1] = { row = row, fs = fs, tb = tb, cells = row._spec }
            for si, sp in ipairs(cls.specs) do
                local cell = { cb = AT.MakeCheckbox(row) }
                cell.fs = row:CreateFontString(nil, "OVERLAY")
                cell.fs:SetFont(AT.FONT, 10, "")
                cell.fs:SetPoint("LEFT", cell.cb, "RIGHT", 4, 0)
                cell.fs:SetText(sp.name)
                cell.fs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
                cell.cb:SetScript("OnClick", function()
                    local r = ctx()
                    if r then
                        Store.SetSpecCondition(r, sp.id,
                            not Store.SpecConditionState(r, cls.tag, sp.id))
                    end
                    Refresh(pg)
                end)
                cell.cb:HookScript("OnEnter", function() cell.cb:SetHover(true) end)
                cell.cb:HookScript("OnLeave", function() cell.cb:SetHover(false) end)
                row._spec[si] = cell
            end
            row._sync = function()
                PlaceClassRows()
                local r = ctx()
                if not r then return end
                local any = Store.ClassConditionState(r, cls.tag)
                cb:SetOn(any)
                for si, sp in ipairs(cls.specs) do
                    row._spec[si].cb:SetOn(Store.SpecConditionState(r, cls.tag, sp.id))
                end
                tb.SetCount(Options.TalentClassCounts(r)[cls.tag])
            end
            -- a pane resize can change one line into two, and with it the height
            row:SetScript("OnSizeChanged", function(_, w)
                if row._adPlacing or not Options.WidthMoved(row, w) then return end
                row._adPlacing = true
                if PlaceClassRows() then Options.Relayout(pg) end
                row._adPlacing = nil
            end)
        end
    else
        -- No specs (WoW Forever): the class toggles go in one grid that follows
        -- the panel width: three columns while a cell holds the box, the
        -- longest name and the Talents button whole, else two.
        local row = AT.AddRow(pg, 22, tabVisible)
        row._adClassGrid = true
        local cells = {}
        for _, cls in ipairs(matrix) do
            local cell = CreateFrame("Frame", nil, row)
            cell:SetHeight(22)
            local cb = AT.MakeCheckbox(cell)
            cb:SetPoint("LEFT", 0, 0)
            local fs = cell:CreateFontString(nil, "OVERLAY")
            fs:SetFont(AT.FONT, 11, "")
            fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
            fs:SetText(cls.name)
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls.tag]
            if cc then fs:SetTextColor(cc.r, cc.g, cc.b)
            else fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]) end
            -- placed by place(): after the longest name, so the buttons line up
            local tb = Options.TalentClassButton(cell, ctx, cls.tag, cls.name)
            cb:SetScript("OnClick", function()
                local rr = ctx()
                if rr then
                    Store.SetClassSpecs(rr, cls.tag,
                        not Store.ClassConditionState(rr, cls.tag))
                end
                Refresh(pg)
            end)
            cb:HookScript("OnEnter", function() cb:SetHover(true) end)
            cb:HookScript("OnLeave", function() cb:SetHover(false) end)
            cells[#cells + 1] = { f = cell, cb = cb, tag = cls.tag, tb = tb, fs = fs }
        end
        row._adCells = cells
        -- OnSizeChanged catches the first real width; placing only from _sync
        -- would leave the cells at the left edge until the next layout pass.
        local lastKey
        local function place()
            if #cells == 0 then return false end
            local w = row:GetWidth() or 0
            if w < 90 then w = (pg:GetWidth() or 0) - 24 end
            if w < 90 then w = 10000 end
            local nameW = 0
            for _, c in ipairs(cells) do
                nameW = math.max(nameW, math.ceil(c.fs:GetStringWidth() or 0))
            end
            local btnX = 18 + 6 + nameW + 6
            local ncol = (math.floor(w / 3) - 8 >= btnX + cells[1].tb:GetWidth()) and 3 or 2
            local key = math.floor(w) .. "|" .. ncol .. "|" .. btnX
            if key == lastKey then return false end
            -- a font that has not measured yet places now and measures again
            lastKey = nameW > 0 and key or nil
            local cw = math.floor(w / ncol)
            for i, c in ipairs(cells) do
                c.f:ClearAllPoints()
                c.f:SetPoint("TOPLEFT", row, "TOPLEFT", ((i - 1) % ncol) * cw + 4,
                    -math.floor((i - 1) / ncol) * 22)
                c.f:SetWidth(cw - 8)
                c.tb:ClearAllPoints()
                c.tb:SetPoint("LEFT", c.f, "LEFT", btnX, 0)
            end
            local want = math.ceil(#cells / ncol) * 22
            if row._h == want then return false end
            row._h = want
            row:SetHeight(want)
            return true
        end
        row:SetScript("OnSizeChanged", function(_, w)
            if row._adPlacing or not Options.WidthMoved(row, w) then return end
            row._adPlacing = true
            if place() then Options.Relayout(pg) end
            row._adPlacing = nil
        end)
        row._sync = function()
            place()
            local rr = ctx()
            if not rr then return end
            local counts = Options.TalentClassCounts(rr)
            for _, cell in ipairs(cells) do
                cell.cb:SetOn(Store.ClassConditionState(rr, cell.tag))
                cell.tb.SetCount(counts[cell.tag])
            end
        end
    end
end

-- A group's own icons can carry class boxes of their own (an import made on
-- another class): they load only where both allow. Say so, and offer the
-- group's boxes, one copy on demand.
function LT.StrayRows(pg, ctx, tabVisible, anySpecs)
    local AT, Store = NS.AT, NS.Store
    -- whole sentences per case: [specs?][icons?][one?]
    local STRAY = anySpecs and {
        [true] = { [true] = "%d icon in this group has class and spec checks that leave out some of the group's specs.",
            [false] = "%d icons in this group have class and spec checks that leave out some of the group's specs." },
        [false] = { [true] = "%d item in this group has class and spec checks that leave out some of the group's specs.",
            [false] = "%d items in this group have class and spec checks that leave out some of the group's specs." },
    } or {
        [true] = { [true] = "%d icon in this group has class checks that leave out some of the group's classes.",
            [false] = "%d icons in this group have class checks that leave out some of the group's classes." },
        [false] = { [true] = "%d item in this group has class checks that leave out some of the group's classes.",
            [false] = "%d items in this group have class checks that leave out some of the group's classes." },
    }
    local function Strays()
        local r = ctx()
        return (r and r.type == "group") and Store.ClassSpecStrays(r) or {}
    end
    local strayVis = function() return tabVisible() and #Strays() > 0 end
    local note = AT.RowDesc(pg, "", 20, strayVis)
    local fs = note:GetRegions()
    local sync = note._sync
    note._sync = function()
        local list = Strays()
        local icons = true
        for _, rec in ipairs(list) do
            if rec.type ~= "icon" then icons = false end
        end
        local n = #list
        if fs then fs:SetText(Tr(STRAY[icons][n == 1]):format(n)) end
        if sync then sync() end
    end
    local row = AT.RowButton(pg, "Match the group", function()
        local r = ctx()
        if not (r and r.type == "group") then return end
        Store.MatchClassSpecs(r, Store.ClassSpecStrays(r))
        Refresh(pg)
    end, strayVis, 150, anySpecs and "Their own class and spec checks" or "Their own class checks")
    AT.Tooltip(row.button, "Match the group", anySpecs
        and "Copies this group's class and spec checks onto those icons, so they load wherever the group does."
        or "Copies this group's class checks onto those icons, so they load wherever the group does.")
end

-- the picks per class, Match, one row per pick with Remove; each class's
-- Talents button picks them
function LT.TalentEditor(pg, ctx, tabVisible, matrix)
    local AT, Store = NS.AT, NS.Store
    local COL = AT.COL
    local haveTree = function()
        local cat = NS.TalentCatalog
        return cat ~= nil and #cat.All() > 0
    end
    AT.RowDesc(pg, "No talent tree on this character: talent conditions do not apply.",
        20, function() return tabVisible() and not haveTree() end)
    -- the Talents buttons of the classes it loads for (every class: yours)
    local btnRow = AT.AddRow(pg, 26, tabVisible)
    local btns = {}
    for i, cls in ipairs(matrix) do
        local tb = Options.TalentClassButton(btnRow, ctx, cls.tag, cls.name)
        btns[i] = { tb = tb, tag = cls.tag, name = cls.name }
    end
    btnRow._adTalentButtons = btns
    btnRow._sync = function()
        local r = ctx()
        if not r then return end
        local counts = Options.TalentClassCounts(r)
        local all = true
        for _, b in ipairs(btns) do
            if not Store.ClassConditionState(r, b.tag) then all = false end
        end
        local x = 10
        for _, b in ipairs(btns) do
            local show = all and (b.tag == Store.ClassTag()) or (not all and Store.ClassConditionState(r, b.tag))
            b.tb:SetShown(show)
            if show then
                b.tb:ClearAllPoints()
                b.tb:SetPoint("LEFT", x, 0)
                -- the class named, since several can show; its picks counted in the accent
                local n = counts[b.tag] or 0
                b.tb:SetLabel(n > 0 and Tr("%s talents (%d)"):format(b.name, n) or Tr("%s talents"):format(b.name))
                local c = n > 0 and COL.arc or COL.ink
                b.tb.fs:SetTextColor(c[1], c[2], c[3])
                x = x + b.tb:GetWidth() + 6
            end
        end
    end

    local pickRow = AT.AddRow(pg, 24, tabVisible)
    local pickFs = pickRow:CreateFontString(nil, "OVERLAY")
    pickFs:SetFont(AT.FONT, 11, "")
    pickFs:SetPoint("TOPLEFT", 10, -5)
    pickFs:SetJustifyH("LEFT")
    pickFs:SetJustifyV("TOP")
    pickFs:SetWordWrap(true)
    pickFs:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    pickRow._adPickText = pickFs
    pickRow._adSearch = function() return { "Talents" } end
    pickRow._sync = function()
        local r = ctx()
        -- another class's (or retail spec's) picks are named from its tree,
        -- read once a session while this list shows, never in combat
        local T = NS.TalentCatalog
        if r and T and T.LoadNames then
            for _, e in ipairs(Store.TalentList(r)) do
                if e.class and not e.named then T.LoadNames(e.class, e.spec) end
            end
        end
        local sum = Options.TalentSummary(r)
        pickFs:SetText(sum ~= "" and Tr("Talents: %s"):format(sum)
            or Tr("Talents: none, shows on any build. The Talents button by a class picks its talents."))
        local w = pickRow:GetWidth() or 0
        if w < 90 then w = (pg:GetWidth() or 0) - 24 end
        if w > 90 then pickFs:SetWidth(w - 20) end
        local want = math.max(24, math.floor((pickFs:GetStringHeight() or 12) + 10))
        if pickRow._h ~= want then
            pickRow._h = want
            pickRow:SetHeight(want)
        end
    end

    local haveMulti = function()
        local r = ctx()
        return r ~= nil and #Store.TalentList(r) > 1
    end
    AT.RowDropdown(pg, K().Owner and K().Owner(), "Match",
        function()
            local r = ctx()
            return (r and r.c.talentMode == "any") and "any" or "all"
        end,
        function(v)
            local r = ctx()
            if r then Store.SetTalentMode(r, v) end
            Options.RefreshAll()
        end,
        function() return {
            { value = "all", text = "Need all of them" },
            { value = "any", text = "Need any one" },
        } end,
        function() return tabVisible() and haveMulti() end)

    for i = 1, 10 do
        Options.BuildYield()
        local row = AT.AddRow(pg, 22, function()
            if not tabVisible() then return false end
            local r = ctx()
            if not r then return false end
            return #Store.TalentList(r) >= i
        end)
        local tex = row:CreateTexture(nil, "ARTWORK")
        tex:SetSize(16, 16)
        tex:SetPoint("LEFT", 10, 0)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local nameFs = row:CreateFontString(nil, "OVERLAY")
        nameFs:SetFont(AT.FONT, 11, "")
        nameFs:SetPoint("LEFT", 32, 0)
        nameFs:SetPoint("RIGHT", -150, 0)
        nameFs:SetJustifyH("LEFT")
        nameFs:SetWordWrap(false)
        local del = AT.MakeSmallButton(row, "Remove", 62)
        del:SetPoint("RIGHT", -8, 0)
        del:SetHeight(18)
        del.fs:SetFont(AT.FONT, 10, "")
        -- beside the button, which grows to fit its words
        local stateFs = row:CreateFontString(nil, "OVERLAY")
        stateFs:SetFont(AT.FONT, 10, "")
        stateFs:SetPoint("RIGHT", del, "LEFT", -4, 0)
        stateFs:SetJustifyH("RIGHT")
        row._sync = function()
            local r = ctx()
            if not r then return end
            local e = Store.TalentList(r)[i]
            if not e then return end
            tex:SetTexture(e.icon)
            -- a pick made for a class says so, in that class's colour
            local label = ""
            if e.class then
                local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
                local hex = cc and (cc.colorStr or string.format("ff%02x%02x%02x",
                    math.floor((cc.r or 1) * 255 + 0.5), math.floor((cc.g or 1) * 255 + 0.5),
                    math.floor((cc.b or 1) * 255 + 0.5)))
                label = Options.TalentClassLabel(e.class, e.spec) .. ": "
                if hex then label = "|c" .. hex .. label .. "|r" end
            end
            nameFs:SetText(label .. e.name)
            if e.class and not e.here then
                -- made for another class or spec: not tested on this character
                nameFs:SetTextColor(0.7, 0.78, 0.88)
                stateFs:SetText(Tr(e.excluded and "excluded" or "required"))
                stateFs:SetTextColor(0.55, 0.65, 0.78)
            elseif not e.known then
                -- stored from another class or a changed tree: say so rather
                -- than quietly reading as "not taken"
                nameFs:SetTextColor(0.55, 0.65, 0.78)
                stateFs:SetText(Tr("not in this tree"))
                stateFs:SetTextColor(0.55, 0.65, 0.78)
            elseif e.excluded then
                -- a must-not-have: met while the node is not taken
                if e.taken then
                    nameFs:SetTextColor(0.7, 0.78, 0.88)
                    stateFs:SetText(Tr("excluded, taken"))
                    stateFs:SetTextColor(0.95, 0.62, 0.30)
                else
                    nameFs:SetTextColor(0.95, 0.97, 1)
                    stateFs:SetText(Tr("excluded"))
                    stateFs:SetTextColor(0.48, 0.85, 0.56)
                end
            elseif e.taken then
                nameFs:SetTextColor(0.95, 0.97, 1)
                stateFs:SetText(Tr("taken"))
                stateFs:SetTextColor(0.48, 0.85, 0.56)
            else
                nameFs:SetTextColor(0.7, 0.78, 0.88)
                stateFs:SetText(Tr("not taken"))
                stateFs:SetTextColor(0.95, 0.62, 0.30)
            end
            del:SetScript("OnClick", function()
                local rr = ctx()
                if rr then Store.RemoveTalent(rr, e.nodeID) end
                Refresh(pg)
            end)
        end
    end
end

-- the two faction boxes: both checked is every faction
function LT.FactionEditor(pg, ctx, tabVisible)
    local AT, C = NS.AT, NS.Conditions
    local COL = AT.COL
    local facRow = AT.AddRow(pg, 24, tabVisible)
    local facCells = {}
    for i, fac in ipairs(C.FACTIONS) do
        local cb = AT.MakeCheckbox(facRow)
        cb:SetPoint("LEFT", 10 + (i - 1) * 150, 0)
        local fs = facRow:CreateFontString(nil, "OVERLAY")
        fs:SetFont(AT.FONT, 11, "")
        fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        fs:SetText((fac == "Alliance" and FACTION_ALLIANCE)
            or (fac == "Horde" and FACTION_HORDE) or fac)
        local fc = PLAYER_FACTION_COLORS
            and PLAYER_FACTION_COLORS[(fac == "Horde") and 0 or 1]
        if fc and fc.r then fs:SetTextColor(fc.r, fc.g, fc.b)
        else fs:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3]) end
        cb:SetScript("OnClick", function()
            local r = ctx()
            if r then C.ToggleFaction(r, fac) end
            Refresh(pg)
        end)
        cb:HookScript("OnEnter", function() cb:SetHover(true) end)
        cb:HookScript("OnLeave", function() cb:SetHover(false) end)
        facCells[i] = { cb = cb, fac = fac }
    end
    facRow._adFaction = facCells
    facRow._sync = function()
        local r = ctx()
        if not r then return end
        for _, cell in ipairs(facCells) do
            cell.cb:SetOn(C.FactionOn(r, cell.fac))
        end
    end
end

-- the Known Spell rule: known or not, the spell, this rank only (Forever)
function LT.KnownEditor(pg, ctx, tabVisible)
    local AT, Store = NS.AT, NS.Store
    AT.RowDropdown(pg, K().Owner and K().Owner(), "Load only while",
        function() local r = ctx() return (r and r.c.knownMode) or "off" end,
        function(v)
            local r = ctx()
            if r then Store.SetKnownMode(r, v) end
            Options.RefreshAll()
        end,
        function() return {
            { value = "off", text = "No spell rule" },
            { value = "known", text = "I know this spell" },
            { value = "unknown", text = "I don't know this spell" },
        } end,
        tabVisible)
    local knownOn = function()
        local r = ctx()
        return tabVisible() and r ~= nil and r.c.knownMode ~= nil
    end
    AT.RowInput(pg, "Spell",
        function()
            local r = ctx()
            return (r and r.c.knownSpell) and tostring(r.c.knownSpell) or ""
        end,
        function(v)
            local r = ctx()
            if not r then return end
            local DR = NS.DriverRange
            Store.SetKnownSpell(r, (DR and DR.ParseSpell(v)) or tonumber(v))
            Options.RefreshAll()
        end,
        knownOn, "A spell ID, a link, or the name of a spell you know. Any rank of it counts unless Only this rank is on.",
        "e.g. 1495")
    AT.RowToggle(pg, "Only this rank",
        function() local r = ctx() return r ~= nil and r.c.knownRank == true end,
        function(v)
            local r = ctx()
            if r then Store.SetKnownRank(r, v) end
        end,
        function() return knownOn() and NS.IsForever == true end,
        "Counts only this exact rank (this spell ID), not any rank of the spell.")
end

-- Custom Code (Core\AD_CustomCode.lua): one per item, in Loads only while or Never while

function LT.CodeIn(r, use)
    local CC = NS.CustomCode
    local k = CC and r and CC.Get(r)
    return k ~= nil and k.use == use
end

LT.RUN_WORDS = { { "events", "On game events" }, { "0.1", "Every 0.1 sec" }, { "0.25", "Every 0.25 sec" }, { "0.5", "Every 0.5 sec" } }
LT.CODE_LINES = 8
-- amber: a line that needs the player
LT.WARN = { 0.95, 0.62, 0.30 }

-- the editor's status line: words, and "dim" / "warn" / "bad"
function LT.CodeState(r)
    local CC = NS.CustomCode
    local k = CC.Get(r)
    if not k then return "", "dim" end
    if not k.armed then
        return Tr("Off until you read it and press Turn it on: code that came in an import never runs by itself."), "warn"
    end
    local kind, err, hidden = CC.Answer(r)
    if kind == "empty" then return Tr("Type the code: it answers yes or no, for example return UnitIsPlayer(\"target\")"), "dim" end
    if kind == "error" then return Tr("Stopped after an error: %s"):format(err or "?"), "bad" end
    local base = (k.use == "never") and Tr("Stays unloaded while the code answers yes.") or Tr("Loads only while the code answers yes.")
    if kind == "hidden" then
        return base .. " " .. Tr("The game hides what it reads right now: it waits for an answer it can read."), "warn"
    end
    if kind == "wait" then return base .. " " .. Tr("Not run yet."), "dim" end
    local now = (kind == "yes") and Tr("Answer now: yes.") or Tr("Answer now: no.")
    if hidden then now = now .. " " .. Tr("The game hides what it reads right now: this is its last answer.") end
    return base .. " " .. now, "dim"
end

function LT.CodeDetail(r)
    local CC = NS.CustomCode
    local k = CC.Get(r)
    if not k then return "" end
    if not k.armed then return Tr("off until you turn it on") end
    local kind = CC.Answer(r)
    if kind == "empty" then return Tr("no code yet") end
    if kind == "error" then return Tr("stopped after an error") end
    return (k.text:match("^%s*([^\n]*)") or ""):sub(1, 80)
end

-- the rule and, under Edit, its editor: status, the code, Check it, Events, the buttons
function LT.CodeRows(pg, ctx, vis, use)
    local AT, CC = NS.AT, NS.CustomCode
    local COL = AT.COL
    local ruleVis = function() return vis() and LT.CodeIn(ctx(), use) end
    LT.RuleRow(pg, ruleVis, { key = "code", ctx = ctx, group = (use == "never") and "never" or "when", editable = true,
        editWord = "Edit", name = function() return Tr("Custom Code") end,
        detail = function(r) return LT.CodeDetail(r) end,
        remove = function(r) CC.Remove(r) end })
    local edVis = function() return ruleVis() and LT.open[pg] == "code" end

    -- the status line, wrapped, in the colour of its news
    local st = AT.AddRow(pg, 24, edVis)
    local stFs = st:CreateFontString(nil, "OVERLAY")
    stFs:SetFont(AT.FONT, 11, "")
    stFs:SetPoint("TOPLEFT", 10, -5)
    stFs:SetJustifyH("LEFT")
    stFs:SetJustifyV("TOP")
    stFs:SetWordWrap(true)
    st._adCodeStatus = stFs
    st._sync = function()
        local r = ctx()
        if not r then return end
        local words, kind = LT.CodeState(r)
        stFs:SetText(words)
        local c = (kind == "bad" and COL.dangerInk) or (kind == "warn" and LT.WARN) or COL.dim
        stFs:SetTextColor(c[1], c[2], c[3])
        local w = st:GetWidth() or 0
        if w < 90 then w = (pg:GetWidth() or 0) - 24 end
        if w > 90 then stFs:SetWidth(w - 20) end
        local want = math.max(24, math.floor((stFs:GetStringHeight() or 12) + 10))
        if st._h ~= want then
            st._h = want
            st:SetHeight(want)
        end
    end

    -- the code: a multi-line box, saved when it loses focus
    local box = AT.AddRow(pg, LT.CODE_LINES * 15 + 16, edVis)
    local well = CreateFrame("Frame", nil, box, "BackdropTemplate")
    well:SetPoint("TOPLEFT", 10, -4)
    well:SetPoint("BOTTOMRIGHT", -12, 4)
    AT.Skin(well, COL.well, COL.line)
    local sf = CreateFrame("ScrollFrame", nil, well)
    sf:SetPoint("TOPLEFT", 6, -5)
    sf:SetPoint("BOTTOMRIGHT", -6, 5)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(CC.TEXT_MAX)
    eb:SetAutoFocus(false)
    eb:SetFont(AT.FONT, 12, "")
    eb:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    -- a 0 width draws nothing; the scroll frame's size sets the real one
    eb:SetWidth(1)
    local function Save()
        local r = ctx()
        if r then CC.SetText(r, eb:GetText() or "") end
    end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() well:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1) end)
    eb:SetScript("OnEditFocusLost", function()
        well:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
        Save()
        Refresh(pg)
    end)
    sf:SetScrollChild(eb)
    sf:SetScript("OnSizeChanged", function(_, w) if w and w > 1 then eb:SetWidth(w) end end)
    well:EnableMouse(true)
    well:SetScript("OnMouseDown", function() eb:SetFocus() end)
    box._adCodeBox, box._adCodeSave = eb, Save
    box._adSearch = function() return { "Custom Code" } end
    box._sync = function()
        local r = ctx()
        local k = r and CC.Get(r)
        if k and not eb:HasFocus() then
            eb:SetText(k.text)
            eb:SetCursorPosition(0)
            sf:SetVerticalScroll(0)
        end
        local w = sf:GetWidth() or 0
        if w > 1 then eb:SetWidth(w) end
    end

    local owner = K().Owner and K().Owner()
    AT.RowDropdown(pg, owner, "Check it",
        function()
            local k = CC.Get(ctx())
            return (k and k.run) or "events"
        end,
        function(v)
            local r = ctx()
            if r then CC.SetRun(r, v) end
            Refresh(pg)
        end,
        function()
            local out = {}
            for _, e in ipairs(LT.RUN_WORDS) do out[#out + 1] = { value = e[1], text = e[2] } end
            return out
        end,
        edVis)
    local evVis = function()
        local k = edVis() and CC.Get(ctx())
        return k and k.run == "events" or false
    end
    AT.RowInput(pg, "Events",
        function()
            local k = CC.Get(ctx())
            return (k and k.events) or ""
        end,
        function(v)
            local r = ctx()
            if r then CC.SetEvents(r, v) end
            Refresh(pg)
        end,
        evVis, "The game events that run it, by commas: PLAYER_TARGET_CHANGED, UNIT_TARGET. None: it runs once, and on Test now.",
        "PLAYER_TARGET_CHANGED")
    local badRow = AT.RowDesc(pg, "", 20, function()
        if not evVis() then return false end
        local _, bad = CC.Events(CC.Get(ctx()))
        return #bad > 0
    end)
    do
        -- the events it leaves out, named
        local fs = badRow:GetRegions()
        local sync = badRow._sync
        badRow._adCodeBad = true
        badRow._sync = function()
            local _, bad = CC.Events(CC.Get(ctx()))
            if fs then fs:SetText(Tr("Not events the game hands an addon, left out: %s."):format(table.concat(bad, ", "))) end
            if sync then sync() end
        end
    end

    -- Test now, and the switches a stopped or imported code needs
    local btns = AT.AddRow(pg, 28, edVis)
    local test = AT.MakeSmallButton(btns, "Test now", 80)
    test:SetPoint("LEFT", 10, 0)
    test:SetHeight(20)
    AT.Tooltip(test, "Test now", "Runs the code once and shows what it answers.")
    test:SetScript("OnClick", function()
        local r = ctx()
        if not r then return end
        if eb:HasFocus() then Save() end
        CC.Test(r)
        Refresh(pg)
    end)
    local again = AT.MakeSmallButton(btns, "Turn back on", 100)
    again:SetPoint("LEFT", test, "RIGHT", 8, 0)
    again:SetHeight(20)
    AT.Tooltip(again, "Turn back on", "Runs the code again from the start. Fix what stopped it first.")
    again:SetScript("OnClick", function()
        local r = ctx()
        if r then CC.Restart(r) end
        Refresh(pg)
    end)
    local arm = AT.MakeSmallButton(btns, "Turn it on", 90)
    arm:SetPoint("LEFT", test, "RIGHT", 8, 0)
    arm:SetHeight(20)
    AT.Tooltip(arm, "Turn it on", "Lets this code run. Read it first: code runs as Arc Auras on your computer.")
    arm:SetScript("OnClick", function()
        local r = ctx()
        if r then CC.SetArmed(r, true) end
        Refresh(pg)
    end)
    btns._adCodeTest, btns._adCodeAgain, btns._adCodeArm = test, again, arm
    btns._sync = function()
        local r = ctx()
        local k = r and CC.Get(r)
        if not k then return end
        local kind = CC.Answer(r)
        test:SetShown(k.armed == true)
        again:SetShown(k.armed == true and kind == "error")
        arm:SetShown(not k.armed)
        arm:ClearAllPoints()
        if k.armed then arm:SetPoint("LEFT", test, "RIGHT", 8, 0) else arm:SetPoint("LEFT", 10, 0) end
    end
end
