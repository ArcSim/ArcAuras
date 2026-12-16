local ADDON, NS = ...

local D = NS.Data
local C = {}
NS.Core = C

-- character bank (-2 and tabs 6-14) and account bank (-3 and tabs 15-23); empty ones report 0 slots
local BANK = { -2, -3 }
for b = 6, 23 do BANK[#BANK + 1] = b end
C.BANK = BANK

C.bankOpen = false
C.ahOpen = false

local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local QUESTION = 134400

-- each list's count of changes its template offers, until a list changes
local WEAK = { __mode = "k" }
local updCount = setmetatable({}, WEAK)

local function Changed(what)
    if what == "list" then updCount = setmetatable({}, WEAK) end
    if NS.Changed then NS.Changed(what) end
end

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function Clamp(v, lo, hi, whole)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if whole then v = floor(v) end
    return max(lo, min(hi, v))
end

-- ── lists ──────────────────────────────────────────────────────────────────

local function DB() return NS.db end

function C.Lists()
    local db, out = DB(), {}
    if not db then return out end
    for _, id in ipairs(db.order) do
        if db.lists[id] then out[#out + 1] = db.lists[id] end
    end
    return out
end

function C.List(id)
    local db = DB()
    return db and id ~= nil and db.lists[id] or nil
end

function C.Active()
    local list = NS.cdb and C.List(NS.cdb.list)
    return list or C.Lists()[1]
end

function C.SetActive(id)
    if not (NS.cdb and C.List(id)) then return nil end
    NS.cdb.list = id
    Changed("active")
    return true
end

local function NameTaken(name, except)
    for _, l in ipairs(C.Lists()) do
        if l ~= except and l.name:lower() == name:lower() then return true end
    end
    return false
end

-- trimmed, cut to the limit, and "Raid night 2" when the name is taken
local function UniqueName(name, except)
    name = Trim(name):sub(1, D.LIMITS.name)
    if name == "" then name = D.FIRST_LIST end
    if not NameTaken(name, except) then return name end
    local base = name:sub(1, D.LIMITS.name - 3)
    for i = 2, 99 do
        local n = base .. " " .. i
        if not NameTaken(n, except) then return n end
    end
    return base .. " " .. time()
end

local function CopyLine(l)
    local c = { item = l.item, rule = l.rule, mins = l.mins, death = l.death, n = l.n, note = l.note, price = l.price,
        name = l.name, get = l.get, cap = l.cap, prof = l.prof, each = l.each, carry = l.carry, tag = l.tag,
        stack = l.stack }
    if l.also then
        c.also = {}
        for i, id in ipairs(l.also) do c.also[i] = id end
    end
    return c
end

function C.NewList(name, lines)
    local db = DB()
    if not db then return nil, "Not loaded yet." end
    if #db.order >= D.LIMITS.lists then return nil, ("At most %d lists."):format(D.LIMITS.lists) end
    local id = "l" .. db.nextId
    db.nextId = db.nextId + 1
    local list = { id = id, name = UniqueName(name), lines = {} }
    for i, l in ipairs(lines or {}) do
        if i > D.LIMITS.lines then break end
        list.lines[i] = CopyLine(l)
    end
    db.lists[id] = list
    db.order[#db.order + 1] = id
    Changed("list")
    return list
end

function C.CopyList(id)
    local src = C.List(id)
    if not src then return nil, "No such list." end
    return C.NewList(src.name, src.lines)
end

function C.RenameList(id, name)
    local list = C.List(id)
    if not list then return nil, "No such list." end
    if Trim(name) == "" then return nil, "A list needs a name." end
    list.name = UniqueName(name, list)
    Changed("list")
    return true
end

-- what db.gone knows a ready-made list by: its template, whatever the boss length
local function ReadyKey(from)
    local t = from and C.Template(from)
    return t and t.base.id or from
end

-- a ready-made list the player deleted is not offered again (made again from the template picker, it is)
local function SetGone(from, on)
    local db, key = DB(), ReadyKey(from)
    if not key then return end
    if on then
        db.gone = db.gone or {}
        db.gone[key] = true
    elseif db.gone then
        db.gone[key] = nil
        if next(db.gone) == nil then db.gone = nil end
    end
end

local function Offered(t)
    local gone = DB() and DB().gone
    return C.ShowOn("ready") and not (gone and gone[t.base.id])
end

-- The class's ready-made lists the list menu offers: not one already made, nor one the player deleted, none with the
-- offer switched off. The template picker has them all either way.
function C.ReadyLists(class)
    local out, made = {}, {}
    for _, l in ipairs(C.Lists()) do if l.from then made[l.from] = true end end
    for _, t in ipairs(C.ClassTemplates(class)) do
        if Offered(t) and not made[t.id] then out[#out + 1] = t end
    end
    return out
end

function C.DeleteList(id)
    local db = DB()
    if not C.List(id) then return nil, "No such list." end
    if #db.order <= 1 then return nil, "The last list stays." end
    SetGone(db.lists[id].from, true)
    db.lists[id] = nil
    for i, v in ipairs(db.order) do
        if v == id then table.remove(db.order, i) break end
    end
    if NS.cdb and NS.cdb.list == id then NS.cdb.list = db.order[1] end
    Changed("list")
    return true
end

-- a template line's count a pull: the template's own count for that item, else the item's; long: on 4 minute bosses
local function PullCount(t, key, long)
    local src, c = D.ITEMS[key], t.counts and t.counts[key]
    local n = c and c.n
    if n == nil then n = src.n end
    local l = c and c.long
    if l == nil then l = src.long end
    if long and l ~= nil then return l end
    return n
end

-- whether boss length changes anything on the template (a pull item used more or less on 4 minute bosses)
local function HasLong(t)
    for _, key in ipairs(t.keys) do
        local src = D.ITEMS[key]
        if src and src.rule == "pull" and PullCount(t, key, true) ~= PullCount(t, key, false) then return true end
    end
    return false
end

-- The picker's templates: each once, for 4 minute bosses;
-- { id, name, note, long, base }. A template whose counts change with boss length keeps the "-4" id, and its 2 minute
-- variant ("-2") stays reachable through C.Template for the first-version migration, never in the picker.
local templates, hidden
function C.Templates()
    if not templates then
        templates, hidden = {}, {}
        for _, t in ipairs(D.TEMPLATES) do
            local e = { base = t, name = t.name, note = t.note, class = t.class, spec = t.spec }
            if HasLong(t) then
                e.id, e.long = t.id .. "-4", true
                hidden[t.id .. "-2"] = { id = t.id .. "-2", base = t, long = false, name = t.name, note = t.note,
                    class = t.class, spec = t.spec }
            else
                e.id, e.long = t.id, false
            end
            templates[#templates + 1] = e
        end
    end
    return templates
end

-- the classes that have templates: the player's own first, then by name, the lists for any class last
function C.TemplateClasses()
    local out, seen = {}, {}
    for _, t in ipairs(C.Templates()) do
        if t.class and not seen[t.class] then
            seen[t.class] = true
            out[#out + 1] = t.class
        end
    end
    local mine = UnitClass and UnitClass("player")
    local function Rank(c)
        if c == mine then return 0 end
        if c == "Any" then return 2 end
        return 1
    end
    table.sort(out, function(a, b)
        if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
        return a < b
    end)
    return out
end

-- what an item shares: { cd, secs, own, slot, slotAlso, proof } or nil (D.STACK)
function C.Stack(item)
    return item and D.STACK[item] or nil
end

-- ── tags and what stacks ───────────────────────────────────────────────────

-- in heading order
C.TAGS = {
    { key = "damage", name = "Damage", color = { 0.949, 0.651, 0.353 } },
    { key = "utility", name = "Utility", color = { 0.710, 0.549, 0.949 } },
    { key = "defensive", name = "Defensive", color = { 0.357, 0.616, 0.941 } },
}
local TAG = {}
for i, t in ipairs(C.TAGS) do
    t.order = i
    TAG[t.key] = t
end

function C.Tag(key) return TAG[key] end

-- The template rule, read from the item's data name (English in every client): Free Action, Limited
-- Invulnerability, slaying and purging potions, explosives and the dummy are Utility; protection, resistance,
-- bandages, healing and the tank items are Defensive; the rest helps the damage.
local UTILITY = { "Free Action", "Limited Invulnerability", "Slaying", "Purging", "Dynamite", "Bomb", "Sapper",
    "Target Dummy" }
local DEFENSIVE = { "Protection", "Resistance", "Bandage", "Healing", "Health", "Stoneshield", "Defense", "Phalanx",
    "Fortitude", "Arthas", "Rum" }
local function RuleTag(name)
    for _, w in ipairs(UTILITY) do if name:find(w, 1, true) then return "utility" end end
    for _, w in ipairs(DEFENSIVE) do if name:find(w, 1, true) then return "defensive" end end
    return "damage"
end

local itemTag
local function ItemTag(item)
    if not itemTag then
        itemTag = {}
        for _, i in pairs(D.ITEMS) do
            if i.item and i.name then itemTag[i.item] = RuleTag(i.name) end
        end
    end
    return itemTag[item] or "damage"
end
C.ItemTag = ItemTag

-- a line's own tag, else its item's by the rule
function C.LineTag(line)
    if not line then return "damage" end
    if TAG[line.tag] then return line.tag end
    return ItemTag(line.item)
end

-- only a tag other than the item's own is kept, so a list with the rule's tags exports as before
function C.SetLineTag(line, key)
    if not (line and TAG[key]) then return nil end
    if key == ItemTag(line.item) then line.tag = nil else line.tag = key end
    Changed("list")
    return true
end

-- the tag every surface shows, "all" or a tag; one choice per character
function C.TagShown()
    local t = NS.cdb and NS.cdb.tagShown
    return TAG[t] and t or "all"
end

function C.SetTagShown(key)
    if not NS.cdb or (key ~= "all" and not TAG[key]) then return nil end
    NS.cdb.tagShown = key ~= "all" and key or nil
    Changed("tag")
    return true
end

-- rows in groups by tag, in heading order, list order inside; empty groups left out
function C.ByTag(rows, key)
    key = key or C.TagShown()
    local groups = {}
    for _, t in ipairs(C.TAGS) do
        if key == "all" or key == t.key then
            local g = { tag = t, rows = {} }
            for _, r in ipairs(rows) do
                if (r.tag or C.LineTag(r.line)) == t.key then g.rows[#g.rows + 1] = r end
            end
            if #g.rows > 0 then groups[#groups + 1] = g end
        end
    end
    return groups
end

function C.TagCounts(rows)
    local n = { all = #rows, damage = 0, utility = 0, defensive = 0 }
    for _, r in ipairs(rows) do
        local t = r.tag or C.LineTag(r.line)
        n[t] = n[t] + 1
    end
    return n
end

-- what the addon adds to the game's own frames, for every character: "ah" (the Raid consumes button or the Buy
-- Consumes tab) and "bank" (its tab or bar), and "ready", the ready-made lists in the list menu; shown unless the
-- player hides it
local PLACES = { ah = true, bank = true, ready = true }

function C.ShowOn(where)
    local h = NS.db and NS.db.hide
    return PLACES[where] == true and not (h and h[where])
end

function C.SetShowOn(where, on)
    if not (NS.db and PLACES[where]) then return nil end
    if on then
        if NS.db.hide then
            NS.db.hide[where] = nil
            if next(NS.db.hide) == nil then NS.db.hide = nil end
        end
    else
        NS.db.hide = NS.db.hide or {}
        NS.db.hide[where] = true
    end
    Changed("show")
    return true
end

-- the item-list look in the window, for every character
C.LOOKS = { "table", "progress", "grouped", "grid" }
local LOOK = { table = true, progress = true, grouped = true, grid = true }

function C.Look()
    local l = NS.db and NS.db.look
    return LOOK[l] and l or "table"
end

function C.SetLook(key)
    if not (NS.db and LOOK[key]) then return nil end
    NS.db.look = key ~= "table" and key or nil
    Changed("look")
    return true
end

-- "Potion" from "Potion"; "Rune / Tea / Dummy" from "Rune, Thistle Tea, Target Dummy"; a slot's words before any
-- bracket
local function Clean(t) return ((tostring(t):match("^([^(]*)") or ""):gsub("%s+$", "")) end
local function CdName(cd)
    local out = {}
    for part in Clean(cd):gmatch("[^,]+") do out[#out + 1] = part:match("(%S+)%s*$") end
    return table.concat(out, " / ")
end
local function Span(secs)
    if secs >= 3600 then return floor(secs / 3600) .. " h" end
    if secs >= 60 then return floor(secs / 60) .. " min" end
    return secs .. " s"
end

-- what a line's item shares, as a small mark: its slot (assumed when nothing proves it), else its shared cooldown
-- The choices for what a line stacks with: every slot and shared cooldown the data knows, as "slot:<name>" and
-- "cd:<name>", sorted by their words, with the text their mark shows. Built once.
local groups
function C.StackChoices()
    if groups then return groups end
    groups = {}
    local seen = {}
    for _, s in pairs(D.STACK) do
        if s.slot and not seen["slot:" .. s.slot] then
            seen["slot:" .. s.slot] = true
            groups[#groups + 1] = { key = "slot:" .. s.slot, slot = s.slot, text = Clean(s.slot) }
        end
        if s.cd and not seen["cd:" .. s.cd] then
            seen["cd:" .. s.cd] = true
            groups[#groups + 1] = { key = "cd:" .. s.cd, cd = s.cd, secs = s.secs or 0,
                text = CdName(s.cd) .. " " .. Span(s.secs or 0) }
        end
    end
    table.sort(groups, function(a, b) return a.text < b.text end)
    return groups
end

local function Choice(key)
    for _, g in ipairs(C.StackChoices()) do if g.key == key then return g end end
    return nil
end

-- what a line stacks with: the player's own choice ("none", or a slot or cooldown that counts as proven), else the
-- item's data
function C.LineStack(line)
    if type(line) ~= "table" then return C.Stack(line) end
    if line.stack == "none" then return nil end
    local g = line.stack and Choice(line.stack)
    if g then return g.slot and { slot = g.slot, proof = 3 } or { cd = g.cd, secs = g.secs } end
    return C.Stack(line.item)
end

-- nil or "auto": back to the item's data
function C.SetLineStack(line, key)
    if not line then return nil end
    if key == nil or key == "auto" then
        line.stack = nil
    elseif key == "none" or Choice(key) then
        line.stack = key
    else
        return nil
    end
    Changed("list")
    return true
end

-- a line (its own choice counts) or an item id
function C.Mark(x)
    local s = C.LineStack(x)
    if not s then return nil end
    if s.slot then
        local guess = s.proof == 0
        return { text = Clean(s.slot) .. (guess and " · assumed" or ""), assumed = guess }
    end
    if s.cd then return { text = CdName(s.cd) .. " " .. Span(s.secs or 0), assumed = false } end
    return nil
end

local function Names(xs, except)
    local out = {}
    for _, x in ipairs(xs) do
        if x ~= except then out[#out + 1] = C.Name(x.line) end
    end
    return out
end

-- Two lines asked of one slot, or two of one cooldown every pull, on the night's whole list (a tag shown never hides
-- one): { all, shown (at most three lines of words), byItem }. Soft: the slot is only assumed.
function C.Clashes(list, night)
    local out = { all = {}, shown = {}, byItem = {} }
    local rows = C.Rows(list, night)
    local bySlot, byCd, slots, cds = {}, {}, {}, {}
    local function Add(map, order, key, r)
        local xs = map[key]
        if not xs then
            xs = {}
            map[key] = xs
            order[#order + 1] = key
        end
        for _, x in ipairs(xs) do if x.line.item == r.line.item then return end end
        xs[#xs + 1] = r
    end
    for _, r in ipairs(rows) do
        local s = C.LineStack(r.line)
        if s then
            if s.slot then Add(bySlot, slots, s.slot, r) end
            local perPull = r.line.rule == "pull" and (r.line.n or 0) > 0
            if s.cd and perPull then Add(byCd, cds, s.cd, r) end
        end
    end
    for _, slot in ipairs(slots) do
        local xs = bySlot[slot]
        if #xs >= 2 then
            local soft = false
            for _, x in ipairs(xs) do if C.LineStack(x.line).proof == 0 then soft = true end end
            out.all[#out.all + 1] = { soft = soft, text = ("One slot (%s), %d asked: %s%s"):format(Clean(slot), #xs,
                table.concat(Names(xs), " and "), soft and " · assumed" or "") }
            for _, x in ipairs(xs) do
                out.byItem[x.line.item] = { soft = soft, text = ("Shares the %s slot with %s: one stays on.%s"):format(
                    Clean(slot), table.concat(Names(xs, x), ", "), soft and " Assumed." or "") }
            end
        end
    end
    for _, cd in ipairs(cds) do
        local xs = byCd[cd]
        if #xs >= 2 then
            local secs = C.LineStack(xs[1].line).secs or 0
            out.all[#out.all + 1] = { soft = false, text = ("One cooldown (%s, %s), each every pull: %s"):format(
                CdName(cd), Span(secs), table.concat(Names(xs), " and ")) }
            for _, x in ipairs(xs) do
                if not out.byItem[x.line.item] then
                    out.byItem[x.line.item] = { soft = false, text = ("Every pull on the %s cooldown with %s."):format(
                        CdName(cd), table.concat(Names(xs, x), ", ")) }
                end
            end
        end
    end
    if #out.all > 3 then
        out.shown = { out.all[1], out.all[2], { soft = true, text = ("and %d more on this night"):format(#out.all - 2) } }
    else
        for i, c in ipairs(out.all) do out.shown[i] = c end
    end
    return out
end

-- the player's class as the templates name it ("SHAMAN" -> "Shaman"), the same in every client language
function C.PlayerClass()
    local token = UnitClass and select(2, UnitClass("player"))
    if type(token) ~= "string" or token == "" then return nil end
    return token:sub(1, 1) .. token:sub(2):lower()
end

-- the talent trees by the game's own tree ids, so the client's language never matters; a feral druid gets the cat
-- list (the game gives no role to tell a bear)
local SPEC_BY_ID = {
    [81] = "Arcane", [41] = "Fire", [61] = "Frost", [161] = "Arms", [164] = "Fury", [163] = "Protection",
    [182] = "Assassination", [181] = "Combat", [183] = "Subtlety", [201] = "Discipline", [202] = "Holy",
    [203] = "Shadow", [261] = "Elemental", [263] = "Enhancement", [262] = "Restoration", [283] = "Balance",
    [281] = "Feral (cat)", [282] = "Restoration", [302] = "Affliction", [303] = "Demonology", [301] = "Destruction",
    [361] = "Beast Mastery", [363] = "Marksmanship", [362] = "Survival", [382] = "Holy", [383] = "Protection",
    [381] = "Retribution",
}

-- the tree with the most points spent (a tie goes to the first), as the templates name it; nil with none spent
function C.PlayerSpec()
    local S = C_SpecializationInfo
    if not (S and S.GetSpecializationInfo) then return nil end
    local best, most = nil, 0
    for i = 1, 3 do
        local id, _, _, _, _, _, points = S.GetSpecializationInfo(i)
        if SPEC_BY_ID[id] and type(points) == "number" and points > most then best, most = SPEC_BY_ID[id], points end
    end
    return best
end

-- the ready-made list a character starts on: its tree's first, else its class's first; nil for a class with none.
-- spec false: the class's first.
function C.StarterTemplate(class, spec)
    class = class or C.PlayerClass()
    if not class then return nil end
    if spec == nil then spec = C.PlayerSpec() end
    local first
    for _, t in ipairs(C.Templates()) do
        if t.class == class then
            first = first or t
            if spec and t.spec == spec then return t end
        end
    end
    return first
end

-- A character the addon has not met starts on the ready-made list that fits it: one made from that template already,
-- else a new one, in place of a fresh install's empty first list while that is still untouched. Characters met
-- before keep their pick.
function C.StartCharacter()
    local db, cdb = DB(), NS.cdb
    if not (db and cdb and cdb.start) then return nil end
    cdb.start = nil
    local t = C.StarterTemplate()
    if not t then return nil end
    for _, l in ipairs(C.Lists()) do
        if l.from == t.id then
            C.SetActive(l.id)
            return l
        end
    end
    if not Offered(t) then return nil end
    local empty = db.firstEmpty and C.List(db.firstEmpty)
    local list = C.FromTemplate(t.id)
    if not list then return nil end
    if empty and #empty.lines == 0 then C.DeleteList(empty.id) end
    db.firstEmpty = nil
    C.SetActive(list.id)
    return list
end

-- a class's own lists, then the lists for any class that fit it (D.SHARED_FOR)
function C.ClassTemplates(class)
    local out = {}
    for _, t in ipairs(C.Templates()) do
        if t.class == class then out[#out + 1] = t end
    end
    if #out > 0 and class ~= "Any" then
        for _, t in ipairs(C.Templates()) do
            local fits = t.class == "Any" and D.SHARED_FOR[t.base.id]
            if fits and fits[class] then out[#out + 1] = t end
        end
    end
    return out
end

function C.Template(id)
    for _, t in ipairs(C.Templates()) do
        if t.id == id then return t end
    end
    return hidden[id]
end

-- one template line as a list made from the template gets it
local function TemplateLineFor(t, key)
    local line = CopyLine(D.ITEMS[key])
    if line.rule == "pull" or line.rule == "fixed" then line.n = PullCount(t.base, key, t.long) end
    -- a template whose counts differ from the item's says so on its own line
    local note = t.base.notes and t.base.notes[key]
    if note then line.note = note end
    -- on a lasting line the template's count is a fixed carry (a raid list's "x20"); its `each` how many go on at a
    -- time (a stone on each of two weapons)
    local c = t.base.counts and t.base.counts[key]
    if line.rule == "time" and c and c.n then line.carry = c.n end
    local each = t.base.each and t.base.each[key]
    if line.rule == "time" and each and each > 1 then line.each = each end
    local also = t.base.also and t.base.also[key]
    if also then
        line.also = nil
        for _, id in ipairs(also) do
            line.also = line.also or {}
            line.also[#line.also + 1] = id
        end
    end
    return line
end

-- the line a list made from template tid has for key, for a list made before the template had it
function C.TemplateLineOf(tid, key)
    local t = C.Template(tid)
    if not t or not D.ITEMS[key] then return nil end
    return TemplateLineFor(t, key)
end

function C.FromTemplate(tid)
    local t = C.Template(tid)
    if not t then return nil, "No such template." end
    local lines = {}
    for i, key in ipairs(t.base.keys) do lines[i] = TemplateLineFor(t, key) end
    local list, why = C.NewList(t.base.list, lines)
    if list then
        list.from = tid
        list.base = C.LinesText(lines)
        SetGone(tid, false)
    end
    return list, why
end

-- ── updates from a template or an import string ──────────────────────────────

-- what makes two lines the same amount of the same items: their IDs and amount, never the tag or the words
local function Key(l)
    local ids = { tostring(l.item) }
    for _, a in ipairs(l.also or {}) do ids[#ids + 1] = tostring(a) end
    return table.concat(ids, ",") .. ":" .. NS.Share.Amount(l)
end

-- lines as the text a list keeps as its base: the template's lines when the list was made or last updated
function C.LinesText(lines)
    local out = {}
    for i, l in ipairs(lines or {}) do out[i] = Key(l) end
    return table.concat(out, ";")
end

local function BaseLines(list)
    if not list.base then return nil end
    if list.base == "" then return {} end
    local t = NS.Share.Decode("ACS1:x|" .. list.base)
    return t and t.lines
end

-- two lines are one line when they count an item in common
local function Pair(l, lines)
    local ids = { [l.item] = true }
    for _, a in ipairs(l.also or {}) do ids[a] = true end
    for i, o in ipairs(lines) do
        if ids[o.item] then return o, i end
        for _, a in ipairs(o.also or {}) do
            if ids[a] then return o, i end
        end
    end
end

-- the lines a list made from its template would have today
local function TemplateLines(list)
    local t = list.from and C.Template(list.from)
    if not t then return nil end
    local out = {}
    for i, key in ipairs(t.base.keys) do out[i] = TemplateLineFor(t, key) end
    return out
end

local function Counts(l)
    local n = 1 + #(l.also or {})
    return n == 1 and "Counts 1 item" or ("Counts " .. n .. " items")
end

-- the review's rows: what the source would change on the list. A line the player changed (it differs from the
-- list's base) starts unticked; a line the player added or removed is left alone.
local function Rows(list, theirs, base)
    local rows = {}
    for i, t in ipairs(theirs) do
        local m = Pair(t, list.lines)
        local b = base and Pair(t, base)
        if m then
            if Key(m) ~= Key(t) and not (b and Key(b) == Key(t)) then
                local yours = base ~= nil and (b == nil or Key(b) ~= Key(m))
                rows[#rows + 1] = { kind = m.item ~= t.item and "Replaced" or "Changed", yours = yours, tick = not yours,
                    mine = m, theirs = t, at = i, src = theirs }
            end
        elseif not b then
            rows[#rows + 1] = { kind = "New", yours = false, tick = true, theirs = t, at = i, src = theirs }
        end
    end
    for _, m in ipairs(list.lines) do
        if not Pair(m, theirs) then
            local b = base and Pair(m, base)
            if b or not base then
                local yours = b ~= nil and Key(b) ~= Key(m)
                rows[#rows + 1] = { kind = "Removed", yours = yours, tick = base ~= nil and not yours, mine = m,
                    src = theirs }
            end
        end
    end
    for _, r in ipairs(rows) do
        local m, t = r.mine, r.theirs
        local shown = r.kind == "Removed" and m or t
        r.name, r.item = C.Name(shown), shown.item
        if r.kind == "New" then
            r.now, r.update = "Not on it", C.RuleText(t)
        elseif r.kind == "Removed" then
            r.now, r.update = C.RuleText(m), "Off the list"
        elseif r.kind == "Replaced" then
            r.now, r.update = C.Name(m), C.Name(t)
        elseif C.RuleText(m) ~= C.RuleText(t) then
            r.now, r.update = C.RuleText(m), C.RuleText(t)
        else
            r.now, r.update = Counts(m), Counts(t)
        end
    end
    return rows
end

-- the number of changes the list's template offers it now; 0 without a template or when nothing differs
function C.UpdateCount(list)
    if not (list and list.from) then return 0 end
    local n = updCount[list]
    if n then return n end
    local theirs = TemplateLines(list)
    if not theirs or C.LinesText(theirs) == list.base then
        n = 0
    else
        n = #Rows(list, theirs, BaseLines(list))
    end
    updCount[list] = n
    return n
end

function C.AnyUpdate()
    for _, l in ipairs(C.Lists()) do
        if C.UpdateCount(l) > 0 then return true end
    end
    return false
end

-- "Its template: Elemental: Wipe night with the flask", or nil for a list with no template
function C.UpdateSource(list)
    local t = list and list.from and C.Template(list.from)
    if not t then return nil end
    local name = t.base.list or t.name
    if t.spec and t.class ~= "Any" then
        local short, after = name:match("^(%a+)%s+(.+)$")
        if short and #short >= 3 and #short < #t.spec and t.spec:lower():sub(1, #short) == short:lower() then
            name = after
        end
        name = t.spec .. ": " .. name
    end
    return "Its template: " .. name
end

-- the review's rows from the list's template (text nil) or from an import string; nil and why when the string
-- cannot be read. Each row: { kind, yours, tick, name, item, now, update }.
function C.UpdateRows(list, text)
    if not list then return nil, "No such list." end
    if text == nil then
        local theirs = TemplateLines(list)
        if not theirs then return nil, "This list has no template." end
        return Rows(list, theirs, BaseLines(list))
    end
    local t, why = NS.Share.Decode(text)
    if not t then return nil, why end
    return Rows(list, t.lines, BaseLines(list))
end

-- takes the ticked rows (ticks[i] for rows[i]); from its template the base becomes today's template, so an update
-- the player has seen stops being offered, ticked or not
function C.ApplyUpdate(list, rows, ticks, text)
    if not (list and rows) then return nil end
    for i, r in ipairs(rows) do
        if ticks[i] and r.mine and r.kind ~= "New" then
            for j, l in ipairs(list.lines) do
                if l == r.mine then
                    if r.kind == "Removed" then
                        table.remove(list.lines, j)
                    else
                        local c = CopyLine(r.theirs)
                        c.tag = l.tag
                        -- the same item keeps what the source does not say: an import string carries no words or price
                        if c.item == l.item then
                            for _, k in ipairs({ "note", "price", "name", "get", "cap", "prof", "stack" }) do
                                if c[k] == nil then c[k] = l[k] end
                            end
                        end
                        list.lines[j] = c
                    end
                    break
                end
            end
        end
    end
    for i, r in ipairs(rows) do
        if ticks[i] and r.kind == "New" and #list.lines < D.LIMITS.lines then
            local at = 1
            for k = r.at - 1, 1, -1 do
                local _, j = Pair(r.src[k], list.lines)
                if j then
                    at = j + 1
                    break
                end
            end
            table.insert(list.lines, at, CopyLine(r.theirs))
        end
    end
    if text == nil then
        local theirs = TemplateLines(list)
        if theirs then list.base = C.LinesText(theirs) end
    end
    Changed("list")
    return true
end

-- a fresh copy of one template line, with its 4 minute count when long
function C.TemplateLine(key, long)
    local src = D.ITEMS[key]
    if not src then return nil end
    local line = CopyLine(src)
    if long and src.long then line.n = src.long end
    return line
end

-- ── items ──────────────────────────────────────────────────────────────────

local function Instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    return f(id)
end

-- "12345", "item:12345" or a pasted item link
function C.ItemIdFrom(text)
    if type(text) == "number" then text = tostring(text) end
    if type(text) ~= "string" then return nil end
    local s = Trim(text)
    local id = s:match("^(%d+)$") or s:match("item:(%d+)")
    id = tonumber(id)
    if not id or id < 1 or id > 9999999 then return nil end
    return id
end

function C.IsItem(id)
    return type(id) == "number" and Instant(id) ~= nil
end

local requested = {}
local function Request(id)
    if requested[id] then return end
    requested[id] = true
    local f = C_Item and C_Item.RequestLoadItemDataByID
    if f then f(id) end
end

function C.Name(line)
    local f = C_Item and C_Item.GetItemNameByID
    local n = f and f(line.item)
    if type(n) == "string" and n ~= "" then return n end
    Request(line.item)
    return line.name or ("Item " .. line.item)
end

function C.Icon(line)
    local f = C_Item and C_Item.GetItemIconByID
    local icon = f and f(line.item)
    if icon then return icon end
    local _, _, _, _, i = Instant(line.item)
    return i or QUESTION
end

function C.Quality(line)
    local f = C_Item and C_Item.GetItemQualityByID
    local q = f and f(line.item)
    if type(q) == "number" then return q end
    Request(line.item)
    return nil
end

local CONSUMABLE, POTION, ELIXIR, FLASK, FOOD, ENHANCE = 0, 1, 2, 3, 5, 6
local TRADEGOODS, EXPLOSIVES = 7, 2

local function Readable(t)
    return type(t) == "string" and not (issecretvalue and issecretvalue(t))
end

-- the longest "for N min / hour / sec" on the item's tooltip, in minutes; and whether it goes on a weapon
local function TooltipDuration(id)
    if InCombatLockdown and InCombatLockdown() then return nil end
    local get = C_TooltipInfo and C_TooltipInfo.GetItemByID
    local data = get and get(id)
    local lines = type(data) == "table" and data.lines
    if type(lines) ~= "table" then return nil end
    local best, weapon
    for _, l in ipairs(lines) do
        local t = type(l) == "table" and l.leftText
        if Readable(t) then
            local low = t:lower()
            if low:find("weapon", 1, true) then weapon = true end
            for n, unit in low:gmatch("for (%d+) (%a+)") do
                n = tonumber(n)
                local m = unit:find("^hour") and n * 60 or unit:find("^min") and n or unit:find("^sec") and n / 60
                if m and (not best or m > best) then best = m end
            end
        end
    end
    return best, weapon
end

-- How one item is used up in a raid night, read from its tooltip, else from its kind. Anything under 5 minutes is a
-- combat item: so many a pull.
function C.GuessRule(id)
    local _, _, _, _, _, class, sub = Instant(id)
    local mins, weapon = TooltipDuration(id)
    local isFlask = class == CONSUMABLE and sub == FLASK
    local keeps = isFlask or weapon or (class == CONSUMABLE and sub == ENHANCE)
    if mins then
        if mins >= 5 then return { rule = "time", mins = floor(mins + 0.5), death = not keeps } end
        return { rule = "pull", n = 1 }
    end
    if class == CONSUMABLE then
        if sub == FLASK then return { rule = "time", mins = 120, death = false } end
        if sub == ELIXIR then return { rule = "time", mins = 60, death = true } end
        if sub == FOOD then return { rule = "time", mins = 15, death = true } end
        if sub == ENHANCE then return { rule = "time", mins = 30, death = false } end
        if sub == POTION then return { rule = "pull", n = 1 } end
    end
    if class == TRADEGOODS and sub == EXPLOSIVES then return { rule = "pull", n = 1 } end
    return { rule = "fixed", n = 1 }
end

-- the line that already holds this item, as its own or as one that counts for it
function C.LineOf(list, id)
    for i, l in ipairs(list.lines) do
        if l.item == id then return l, i, true end
        for _, a in ipairs(l.also or {}) do
            if a == id then return l, i, false end
        end
    end
    return nil
end

function C.AddItem(list, id)
    id = C.ItemIdFrom(id)
    if not (list and id and C.IsItem(id)) then return nil, "Not an item ID." end
    local held, _, own = C.LineOf(list, id)
    if held then
        if own then return nil, "Already on this list." end
        return nil, ("Already counts for %s."):format(C.Name(held))
    end
    if #list.lines >= D.LIMITS.lines then return nil, ("At most %d items on a list."):format(D.LIMITS.lines) end
    local line = C.GuessRule(id)
    line.item = id
    list.lines[#list.lines + 1] = line
    Changed("list")
    return line
end

function C.RemoveLine(list, index)
    if not (list and list.lines[index]) then return nil end
    table.remove(list.lines, index)
    Changed("list")
    return true
end

function C.MoveLine(list, from, to)
    local n = list and #list.lines or 0
    if not (list and list.lines[from]) then return nil end
    to = max(1, min(n, to))
    if to == from then return true end
    local line = table.remove(list.lines, from)
    table.insert(list.lines, to, line)
    Changed("list")
    return true
end

local RULES = { time = true, pull = true, fixed = true }

function C.SetLine(line, f)
    if type(line) ~= "table" or type(f) ~= "table" then return nil, "Nothing to change." end
    if f.rule ~= nil then
        if not RULES[f.rule] then return nil, "Unknown amount rule." end
        line.rule = f.rule
        if line.rule == "time" and not line.mins then line.mins, line.death = 60, true end
        if line.rule ~= "time" and not line.n then line.n = 1 end
    end
    if f.each ~= nil then
        local v = Clamp(f.each, 1, D.LIMITS.each, true)
        if not v then return nil, "How many at a time must be a number." end
        line.each = v > 1 and v or nil
    end
    -- a fixed carry for a lasting line; 0 or "" goes back to the formula
    if f.carry ~= nil then
        local v = f.carry == "" and 0 or Clamp(f.carry, 0, D.LIMITS.n, true)
        if not v then return nil, "The count must be a number." end
        line.carry = v > 0 and v or nil
    end
    if f.mins ~= nil then
        local v = Clamp(f.mins, 1, D.LIMITS.mins, true)
        if not v then return nil, "Minutes must be a number." end
        line.mins = v
    end
    if f.death ~= nil then line.death = f.death and true or false end
    if f.n ~= nil then
        local v = Clamp(f.n, 0, D.LIMITS.n, true)
        if not v then return nil, "The count must be a number." end
        line.n = v
    end
    if f.also ~= nil then
        local seen, also = { [line.item] = true }, {}
        for _, v in ipairs(type(f.also) == "table" and f.also or {}) do
            local id = C.ItemIdFrom(v)
            if id and not seen[id] and #also < D.LIMITS.also then
                seen[id] = true
                also[#also + 1] = id
            end
        end
        line.also = #also > 0 and also or nil
    end
    if f.note ~= nil then
        local s = Trim(f.note):sub(1, D.LIMITS.note)
        line.note = s ~= "" and s or nil
    end
    -- the most one is worth paying, in copper; 0 or "" clears it
    if f.cap ~= nil then
        local v = f.cap == "" and 0 or Clamp(f.cap, 0, D.LIMITS.cap, true)
        if not v then return nil, "The price cap must be a number." end
        line.cap = v > 0 and v or nil
    end
    Changed("list")
    return true
end

local function Minutes(m)
    if m % 60 == 0 then
        local h = floor(m / 60)
        return h == 1 and "1 hour" or (h .. " hours")
    end
    return m .. " min"
end

-- Items with charges. A weapon oil goes on five times before it is gone. A line for such an item counts charges
-- everywhere (the need, the bags, the bank); what to take, buy or make is told in items.
local function Per(id) return D.CHARGES[id] or 1 end

-- how many charges a new one of the line's item holds; nil for an item used up at once
function C.Charges(line) return line and D.CHARGES[line.item] or nil end

-- "8 charges", or "8" for an item used up at once
function C.CountText(line, n)
    if not C.Charges(line) then return tostring(n) end
    return n .. (n == 1 and " charge" or " charges")
end

-- The game's line for the charges left, "%d |4Charge:Charges;": what stands before and after the number, the plural
-- as each of its words and as it is written.
local function ChargeWords()
    local fmt = rawget(_G, "ITEM_SPELL_CHARGES")
    local pre, post = (type(fmt) == "string" and fmt or ""):match("^(.-)%%d(.*)$")
    if not pre then return {} end
    local out = { { pre, post } }
    local a, forms, z = post:match("^(.-)|4(.-);(.*)$")
    for w in (forms or ""):gmatch("[^:]+") do out[#out + 1] = { pre, a .. w .. z } end
    return out
end

local function ChargesIn(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for _, w in ipairs(ChargeWords()) do
        local pre, post = w[1], w[2]
        if text:sub(1, #pre) == pre and (post == "" or text:sub(-#post) == post) then
            local n = text:sub(#pre + 1, #text - #post):match("^%d+$")
            if n then return tonumber(n) end
        end
    end
    return nil
end

-- the charges left on one held item, off its own tooltip; a new one's when that cannot be read
local function ChargesLeft(id, get, a, b)
    local per = Per(id)
    local data = get and get(a, b)
    for _, l in ipairs(type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
        local t = type(l) == "table" and l.leftText
        if type(t) == "string" and not (issecretvalue and issecretvalue(t)) then
            local n = ChargesIn(t)
            if n then return max(1, min(per, n)) end
        end
    end
    return per
end

-- the charges left on the item in a bag or bank slot
function C.SlotCharges(bag, slot, id)
    return ChargesLeft(id, C_TooltipInfo and C_TooltipInfo.GetBagItem, bag, slot)
end

-- What a place holds: counts, the items by ID; uses, the charges left on each one that has charges, the fewest first.
local function Hold(part, id, n, charges)
    part.counts[id] = (part.counts[id] or 0) + n
    if not charges then return end
    local t = part.uses[id] or {}
    part.uses[id] = t
    local at = #t + 1
    while at > 1 and t[at - 1] > charges do at = at - 1 end
    table.insert(t, at, charges)
end

function C.ReadBags(bags)
    local part = { at = time(), counts = {}, uses = {} }
    for _, bag in ipairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id then
                Hold(part, id, info.stackCount or 1, D.CHARGES[id] and C.SlotCharges(bag, slot, id) or nil)
            end
        end
    end
    return part
end

-- every ID that counts for a line, its own item first
function C.Ids(line)
    local t = { line.item }
    for _, a in ipairs(line.also or {}) do t[#t + 1] = a end
    return t
end

-- How much of `short` these places cover and how many items that takes: the line's own item before the others, partly
-- used ones before full ones. A place counted before charges were kept holds full ones.
function C.Draw(parts, line, short)
    local got, items = 0, 0
    for _, part in ipairs(parts) do
        for _, id in ipairs(C.Ids(line)) do
            local n, per = part.counts[id] or 0, Per(id)
            if per == 1 then
                n = min(n, short - got)
                got, items = got + n, items + n
            else
                local left = part.uses and part.uses[id]
                for i = 1, n do
                    if got >= short then break end
                    got, items = got + (left and left[i] or per), items + 1
                end
            end
        end
    end
    return min(got, short), items
end

function C.RuleText(line)
    if line.rule == "time" then
        if line.carry then return "Carry " .. line.carry .. ", lasts " .. Minutes(line.mins or 60) end
        local each = (line.each or 1) > 1 and (", " .. line.each .. " at a time") or ""
        return "Lasts " .. Minutes(line.mins or 60) .. each .. (line.death and ", again after a death" or "")
    end
    if line.rule == "pull" then return (line.n or 0) .. " a pull" end
    return "Carry " .. C.CountText(line, line.n or 0)
end

-- ── how a line's item is got ──────────────────────────────────────────────

local GETS = { buy = "Buy %d", craft = "Have %d made", turnin = "Turn in for %d", farm = "Farm %d" }

-- The line's own pick, else what the data knows of the item, else the auction house; the words on how, and what one
-- takes when it is made or turned in.
function C.How(line)
    local known = D.GET[line.item]
    local kind = line.get or (known and known.get) or "buy"
    local mats = (kind == "craft" or kind == "turnin") and known and known.mats or nil
    return kind, known and known.how or nil, mats
end

function C.SetGet(line, kind)
    if not (line and GETS[kind]) then return nil, "Unknown way to get it." end
    local known = D.GET[line.item]
    line.get = kind ~= ((known and known.get) or "buy") and kind or nil
    Changed("list")
    return true
end

-- One of the items that count for a line becomes the one to get (a farmed one in place of a bought one, say); the
-- old one counts for it instead. The scan price and name belonged to the old item.
function C.SetMain(line, id)
    for i, a in ipairs(line and line.also or {}) do
        if a == id then
            line.also[i], line.item = line.item, id
            line.get, line.price, line.name = nil, nil, nil
            Changed("list")
            return true
        end
    end
    return nil, "Not one of this line's items."
end

-- "Buy 4", "Have 4 made", "Turn in for 4", "Farm 4"
function C.GetText(line, n)
    return GETS[(C.How(line))]:format(n)
end

-- the materials for n of a made or turned-in line: { item, n, name, price }
function C.Mats(line, n)
    local _, _, mats = C.How(line)
    local out = {}
    for i, m in ipairs(mats or {}) do
        local f = C_Item and C_Item.GetItemNameByID
        local name = f and f(m.item)
        if type(name) ~= "string" then
            Request(m.item)
            name = m.name or ("Item " .. m.item)
        end
        out[i] = { item = m.item, n = m.n * (n or 1), name = name, price = m.price }
    end
    return out
end

-- the items that count for the line and what the data says of getting them: { item, kind, how }
function C.AlsoHow(line)
    local out = {}
    for _, id in ipairs(line.also or {}) do
        local known = D.GET[id]
        if known then out[#out + 1] = { item = id, kind = known.get, how = known.how } end
    end
    return out
end

-- ── the night and the counts ──────────────────────────────────────────────

function C.Night()
    local db = NS.cdb or D.DEFAULTS
    return { hrs = db.hrs, pulls = db.pulls, deaths = db.deaths }
end

function C.SetNight(key, v)
    if not (NS.cdb and D.LIMITS[key] and (key == "hrs" or key == "pulls" or key == "deaths")) then return nil end
    v = Clamp(v, 0, D.LIMITS[key], key ~= "hrs")
    if not v then return nil end
    NS.cdb[key] = v
    Changed("night")
    return true
end

-- how many one night takes: what is lost on death is taken again after every death
function C.Need(line, night)
    night = night or C.Night()
    local h, p, d = max(0, night.hrs or 0), max(0, night.pulls or 0), max(0, night.deaths or 0)
    if line.rule == "time" then
        -- carry: a fixed count for the night in place of the formula; each: how many go on at a time
        if line.carry then return line.carry end
        local mins = max(1, line.mins or 60)
        return (ceil(h * 60 / mins - 1e-9) + (line.death and d or 0)) * max(1, line.each or 1)
    end
    if line.rule == "pull" then return p * (line.n or 0) end
    if line.rule == "fixed" then return line.n or 0 end
    return 0
end

-- how many times the bags' items of this ID can be used: the charges left where it has them
local function ItemCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return (f and f(id, false, D.CHARGES[id] ~= nil)) or 0
end

function C.Bags(line)
    local n = 0
    for _, id in ipairs(C.Ids(line)) do n = n + ItemCount(id) end
    return n
end

-- how many times what a place holds for a line can be used
local function CountIn(part, line)
    local counts = part and part.counts
    if not counts then return 0 end
    local n = 0
    for _, id in ipairs(C.Ids(line)) do
        local left = part.uses and part.uses[id]
        if left then
            for _, u in ipairs(left) do n = n + u end
        else
            n = n + (counts[id] or 0) * Per(id)
        end
    end
    return n
end

-- nil until the bank has been open once on this character
function C.Bank(line)
    local bank = NS.cdb and NS.cdb.bank
    if not bank then return nil end
    return CountIn(bank, line)
end

function C.BankAt()
    local bank = NS.cdb and NS.cdb.bank
    return bank and bank.at
end

-- The bank can only be read while it is open, so its last count is kept per character: every item in it, so an
-- item added to a list later is counted too.
function C.ScanBank()
    if not C.bankOpen or not NS.cdb then return nil end
    NS.cdb.bank = C.ReadBags(BANK)
    local me = C.Mine()
    if me then me.bank = NS.cdb.bank end
    return true
end

-- ── the mailbox and the other characters ──────────────────────────────────

C.mailOpen = false

function C.Me()
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    if type(name) ~= "string" or name == "" then return nil end
    return name .. "-" .. (type(realm) == "string" and realm or "")
end

-- this character's stock as the others see it: { bags, bank, mail }, each { at, counts }
function C.Mine()
    local db, key = NS.db, C.Me()
    if not (db and key) then return nil end
    if type(db.chars) ~= "table" then db.chars = {} end
    if type(db.chars[key]) ~= "table" then db.chars[key] = {} end
    return db.chars[key]
end

-- every item in the bags, kept so the other characters know what this one holds
function C.ScanBags()
    local me = C.Mine()
    if not me then return nil end
    me.bags = C.ReadBags({ 0, 1, 2, 3, 4 })
    return true
end

-- The mailbox, like the bank, can only be read while it is open: every attachment, kept per character.
function C.ScanMail()
    if not (C.mailOpen and NS.cdb) then return nil end
    local part = { at = time(), counts = {}, uses = {} }
    local read = C_TooltipInfo and C_TooltipInfo.GetInboxItem
    local n = (GetInboxNumItems and GetInboxNumItems()) or 0
    local attachments = tonumber(rawget(_G, "ATTACHMENTS_MAX_RECEIVE")) or 16
    for i = 1, n do
        for a = 1, attachments do
            local _, id, _, count = GetInboxItem(i, a)
            if type(id) == "number" then
                Hold(part, id, count or 1, D.CHARGES[id] and ChargesLeft(id, read, i, a) or nil)
            end
        end
    end
    NS.cdb.mail = part
    local me = C.Mine()
    if me then me.mail = NS.cdb.mail end
    return true
end

-- nil until the mailbox has been open once on this character
function C.Mail(line)
    local mail = NS.cdb and NS.cdb.mail
    if not mail then return nil end
    return CountIn(mail, line)
end

function C.MailAt()
    local mail = NS.cdb and NS.cdb.mail
    return mail and mail.at
end

-- What the other characters of this realm hold of a line (bags, bank and mail as each last saw them): the total and
-- { name, n, parts } most first. Only they can mail it over.
function C.Alts(line)
    local db, me = NS.db, C.Me()
    local realm = me and me:match("%-(.*)$")
    local total, by = 0, {}
    for key, c in pairs(db and type(db.chars) == "table" and db.chars or {}) do
        if key ~= me and type(c) == "table" and key:match("%-(.*)$") == realm then
            local n = CountIn(c.bags, line) + CountIn(c.bank, line) + CountIn(c.mail, line)
            if n > 0 then
                total = total + n
                local parts = {}
                for _, where in ipairs({ "bags", "bank", "mail" }) do
                    if c[where] and c[where].counts then parts[#parts + 1] = c[where] end
                end
                by[#by + 1] = { name = key:match("^(.-)%-") or key, key = key, n = n, parts = parts }
            end
        end
    end
    table.sort(by, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.key < b.key
    end)
    return total, by
end

local function API() return Auctionator and Auctionator.API and Auctionator.API.v1 end

local function LivePrice(id)
    local api = API()
    local live = api and api.GetAuctionPriceByItemID and api.GetAuctionPriceByItemID(ADDON, id)
    if type(live) == "number" and live > 0 then return live end
    return nil
end

-- Copper for one, or nil, and whether it all came from the auction house data on this PC. A made or turned-in item
-- costs its materials; a farmed one costs nothing to buy.
function C.Price(line)
    local kind, _, mats = C.How(line)
    if kind == "farm" then return nil, false end
    if mats then
        local sum, all = 0, true
        for _, m in ipairs(mats) do
            local p = LivePrice(m.item)
            if not p then all = false end
            p = p or m.price
            if not p then return nil, false end
            sum = sum + p * m.n
        end
        return sum, all
    end
    if kind ~= "buy" then return nil, false end
    local live = LivePrice(line.item)
    if live then return live, true end
    return line.price, false
end

-- One row per line the night needs at least one of. need, bags, bank, mail, alts, have and missing count uses (the
-- charges of an item that has them); fromBank, fromMail, fromAlts, altsFrom and buy count items.
function C.Rows(list, night)
    list = list or C.Active()
    night = night or C.Night()
    local rows = {}
    if not list then return rows end
    for i, line in ipairs(list.lines) do
        local need = C.Need(line, night)
        if need > 0 then
            -- what is short in the bags comes from the bank, then the mailbox, then the other characters; only the
            -- rest is bought, made or farmed
            local bags, bank, mail = C.Bags(line), C.Bank(line), C.Mail(line)
            local alts, altsBy = C.Alts(line)
            local have = bags + (bank or 0) + (mail or 0)
            local short = max(0, need - bags)
            local function From(parts)
                local got, items = C.Draw(parts, line, short)
                short = short - got
                return items
            end
            local fromBank = From({ bank and NS.cdb.bank })
            local fromMail = From({ mail and NS.cdb.mail })
            local fromAlts, altsFrom = 0, {}
            for _, a in ipairs(altsBy) do
                if short <= 0 then break end
                local n = From(a.parts)
                altsFrom[#altsFrom + 1] = { name = a.name, n = n }
                fromAlts = fromAlts + n
            end
            local buy = ceil(short / Per(line.item))
            local price, live = C.Price(line)
            rows[#rows + 1] = {
                line = line, index = i, need = need, bags = bags, bank = bank, mail = mail, alts = alts, have = have,
                missing = max(0, need - have), fromBank = fromBank, fromMail = fromMail, fromAlts = fromAlts,
                altsFrom = altsFrom, buy = buy,
                inBags = bags >= need, covered = have >= need, price = price, live = live, get = (C.How(line)),
                tag = C.LineTag(line), cost = price and buy * price or nil,
                overCap = (price and line.cap and price > line.cap) and true or false,
            }
        end
    end
    return rows
end

-- lines short after bags and bank: buy (auction house), make (made or turned in), farm; gold: what buying them and
-- the materials of the made ones cost
function C.Summary(rows)
    local s = { total = #rows, inBags = 0, covered = 0, take = 0, mail = 0, alts = 0, buy = 0, make = 0, farm = 0,
        gold = 0 }
    for _, r in ipairs(rows) do
        if r.inBags then s.inBags = s.inBags + 1 end
        if r.covered then s.covered = s.covered + 1 end
        if r.fromBank > 0 and not r.inBags then s.take = s.take + 1 end
        if (r.fromMail or 0) > 0 then s.mail = s.mail + 1 end
        if (r.fromAlts or 0) > 0 then s.alts = s.alts + 1 end
        if r.buy > 0 then
            local kind = r.get or "buy"
            if kind == "farm" then s.farm = s.farm + 1
            elseif kind == "buy" then s.buy = s.buy + 1
            else s.make = s.make + 1 end
        end
        if r.cost then s.gold = s.gold + r.cost end
    end
    return s
end

-- "3 more (bank not counted)", "3 more charges (bank not counted)"
local function More(r)
    local n = r.need - r.bags
    return ("%d more%s (bank not counted)"):format(n, C.Charges(r.line) and (n == 1 and " charge" or " charges") or "")
end

-- What to do so this character owns enough (bags, bank and mail): "Have it", else get it from the other characters
-- and buy, make or farm the rest.
function C.StockToDo(r)
    if r.covered then return "Have it" end
    if r.bank == nil then return More(r) end
    local parts = {}
    for _, a in ipairs(r.altsFrom or {}) do parts[#parts + 1] = ("get %d from %s"):format(a.n, a.name) end
    if r.buy > 0 or #parts == 0 then parts[#parts + 1] = C.GetText(r.line, r.buy):lower() end
    local s = table.concat(parts, ", ")
    return s:sub(1, 1):upper() .. s:sub(2)
end

-- "Take 2 from the bank, collect 3 from the mail, get 4 from Arcalt, buy 1"
function C.ToDo(r)
    if r.inBags then return "Ready" end
    if r.bank == nil then return More(r) end
    local parts = {}
    if r.fromBank > 0 then parts[#parts + 1] = ("take %d from the bank"):format(r.fromBank) end
    if (r.fromMail or 0) > 0 then parts[#parts + 1] = ("collect %d from the mail"):format(r.fromMail) end
    for _, a in ipairs(r.altsFrom or {}) do parts[#parts + 1] = ("get %d from %s"):format(a.n, a.name) end
    if r.buy > 0 or #parts == 0 then parts[#parts + 1] = C.GetText(r.line, r.buy):lower() end
    local s = table.concat(parts, ", ")
    return s:sub(1, 1):upper() .. s:sub(2)
end

function C.Gold(copper)
    return ("%.2fg"):format((copper or 0) / 10000)
end

-- the same in a narrow column: from 1000 gold on, without the silver and copper it has no room for
function C.GoldCell(copper)
    copper = copper or 0
    if copper < 10000000 then return C.Gold(copper) end
    local g = floor(copper / 10000 + 0.5)
    return g < 100000 and ("%dg"):format(g) or ("%dk"):format(floor(g / 1000))
end

-- ── the auction house ─────────────────────────────────────────────────────

-- What a row sends to the auction house: the item itself, the materials of a made or turned-in one, nothing for a
-- farmed one.
local function SearchNames(r, names, seen)
    local kind = C.How(r.line)
    if kind == "farm" then return end
    local list = (kind == "buy") and { C.Name(r.line) } or {}
    for _, m in ipairs(C.Mats(r.line, 1)) do list[#list + 1] = m.name end
    for _, n in ipairs(list) do
        if not seen[n] then
            seen[n] = true
            names[#names + 1] = n
        end
    end
end

-- What to buy at the auction house for these rows, one entry per item: the items bought there and the materials of
-- the made and turned-in ones, each with how many, the price of one, and the lines it is for. Farmed lines buy
-- nothing.
function C.ShopList(rows)
    local out, at = {}, {}
    local function Add(id, name, n, price, live, forName)
        local e = at[id]
        if not e then
            e = { item = id, name = name, n = 0, price = price, live = live, forWhat = {} }
            at[id] = e
            out[#out + 1] = e
        end
        e.n = e.n + n
        if forName then e.forWhat[#e.forWhat + 1] = forName end
        return e
    end
    for _, r in ipairs(rows) do
        if r.buy > 0 then
            local kind = C.How(r.line)
            if kind == "buy" then
                local p, live = C.Price(r.line)
                local e = Add(r.line.item, C.Name(r.line), r.buy, p, live, nil)
                e.cap = r.line.cap
                e.overCap = (p and e.cap and p > e.cap) and true or false
            elseif kind ~= "farm" then
                for _, m in ipairs(C.Mats(r.line, r.buy)) do
                    local p = LivePrice(m.item)
                    Add(m.item, m.name, m.n, p or m.price, p ~= nil, C.Name(r.line))
                end
            end
        end
    end
    return out
end

-- The names to search: what is missing, or the whole list once nothing is; and how many of each to buy (the
-- shopping list's counts, materials added up), so a shopping list can fill in the quantity.
function C.SearchList(rows)
    local names, seen = {}, {}
    for _, r in ipairs(rows) do
        if r.missing > 0 then SearchNames(r, names, seen) end
    end
    if #names == 0 then
        for _, r in ipairs(rows) do SearchNames(r, names, seen) end
    end
    local qty = {}
    for _, e in ipairs(C.ShopList(rows)) do qty[e.name] = (qty[e.name] or 0) + e.n end
    return names, qty
end

-- whether C.Search sends every name at once (a shopping-list addon is there), so the UI never names it
function C.CanSearchAll()
    local api = API()
    return api ~= nil and api ~= false and (api.MultiSearchAdvanced ~= nil or api.MultiSearchExact ~= nil)
end

-- With a shopping list every name is searched at once, each with how many to buy when known (a click on a result
-- then fills in the quantity); the game's own search bar takes one, so each press moves to the next name.
function C.Search(names, qty)
    if not C.ahOpen or #names == 0 then return nil end
    local api = API()
    if api and api.MultiSearchAdvanced then
        local terms = {}
        for _, n in ipairs(names) do
            -- the shopping list refuses a term with ; or ^ or wrapped in quotes
            if not n:find("[;%^\"]") then
                local q = qty and qty[n]
                terms[#terms + 1] = { searchString = n, isExact = true, quantity = (q and q > 0) and q or nil }
            end
        end
        if #terms == 0 then return nil end
        api.MultiSearchAdvanced(ADDON, terms)
        return "all"
    end
    if api and api.MultiSearchExact then
        api.MultiSearchExact(ADDON, names)
        return "all"
    end
    local ah = AuctionHouseFrame
    local bar = ah and ah.SearchBar
    if not bar then return nil end
    C.nextSearch = (C.nextSearch or 0) % #names + 1
    if not bar:IsShown() and ah.SetDisplayMode and AuctionHouseFrameDisplayMode then
        ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    end
    bar:SetSearchText(names[C.nextSearch])
    bar:StartSearch()
    return "one", names[C.nextSearch]
end

-- one line: its row on the active list when it has one (so the count and a made item's materials go along)
function C.SearchOne(line)
    C.nextSearch = 0
    for _, r in ipairs(C.Rows()) do
        if r.line == line then return C.Search(C.SearchList({ r })) end
    end
    return C.Search({ C.Name(line) })
end
