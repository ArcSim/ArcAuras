-- The two small on-screen checklist boxes and their options. See design\REWORK.md.
-- Raid night: do the bags cover the night. Stock: do the bags and the bank cover it.
local ADDON, NS = ...

local AT = NS.AT
local COL = AT.COL
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local T = {}
NS.Tracker = T

-- A look file after the theme may set a look of its own (NS.Look); without one, or with the Arc look picked, the theme's
-- own stands. The box reads the look's tokens only, never its name: Look.box dresses it, and a token left
-- nil is a piece not drawn (no header band, no rules). Every colour below is chosen here, once the look is settled: the
-- player's own pick is known only after the saves load, and may take the look back to the theme's.
local Look = NS.Look or {}
local BOX, DRESSED
local INK = {}
T.INK = INK
local function Hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255,
    tonumber(h:sub(5, 6), 16) / 255 } end
local function Light(c) return c ~= nil and (0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]) > 0.5 end
local function SameC(a, b)
    return math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01
end
local function ReadLook()
    BOX = Look.box
    DRESSED = BOX ~= nil
    local v
    if DRESSED then
        -- the look's box: its fill and edge (each with its alpha, the edge its width or art), its header band and line,
        -- its inks, rules, done rows, words' drop shadow; On / Off, tags and quality from the look's roles. A box whose
        -- page you cannot see through casts a soft shadow, unless the look says.
        local opaque = (BOX.bgAlpha or 1) >= 1
        -- under the mouse the X and the fold arrow take the look's accent, or the box's ink when that accent is the
        -- heading's own colour: a hover must show
        local headInk = BOX.headInk or COL.ink
        local hot = Look.titleAccent
        if not hot or SameC(hot, headInk) then hot = BOX.ink or COL.ink end
        v = {
            bg = BOX.bg or COL.bg, bgAlpha = BOX.bgAlpha or 1,
            edge = BOX.edge or COL.line2, edgeAlpha = BOX.edgeAlpha or 1,
            edgeW = BOX.edgeW or 1, edgeArt = BOX.edgeArt, edgeSize = BOX.edgeSize,
            head = BOX.head, headEdge = BOX.headEdge, headInk = headInk,
            headDim = BOX.dim or Look.titleDim or COL.dim, headHot = hot,
            name = BOX.ink or COL.ink, ink = BOX.ink or COL.ink, dim = BOX.dim or COL.dim, tick = BOX.tick or COL.arc,
            rowRule = BOX.rowRule, done = BOX.doneAlpha, shadow = BOX.shadow == true,
            boxShadow = (BOX.boxShadow == nil and opaque) or BOX.boxShadow == true,
            on = Look.go or COL.arc, off = Look.bad or COL.dangerInk, faint = BOX.dim or COL.dim,
            edgeOff = Look.bad or COL.danger, overArt = Light(BOX.ink) and BOX.ink or Hex("FFF3D6"),
            tags = Look.tags, quality = Look.quality,
        }
    else
        v = {
            bg = COL.bg, bgAlpha = 1, edge = COL.line2, head = COL.panel, headInk = COL.ink, headDim = COL.dim,
            headHot = COL.ink, ink = COL.ink, dim = COL.dim, tick = COL.arc,
            on = COL.arc, off = COL.dangerInk, faint = COL.faint, edgeOff = COL.danger, overArt = COL.ink,
        }
    end
    -- the same table every time: whatever holds it sees the look now in force
    for k in pairs(INK) do INK[k] = nil end
    for k, c in pairs(v) do INK[k] = c end
end
if NS.OnLook then NS.OnLook(ReadLook) else ReadLook() end
-- a tag's colour in this look
local function TagInk(tag)
    return (INK.tags and INK.tags[tag.key]) or tag.color
end

-- Lengths in box units; every one becomes whole physical pixels at the box's own scale.
local L = {
    -- the widest a box gets: 360, and the room of the cog beside the X (its width and its gap), so a title fits as before
    minW = 170, maxW = 383,
    hdrH = 20, rowH = 16, rowGap = 2,
    pad = 5, gap = 4, edge = 2,
    icon = 14, check = 12, chev = 16,
    -- the Use button at a line's end: its width, its art's end caps, the room above and below it
    useW = 35, useCap = 8, useIn = 1,
    maxRows = 14,
    -- first spots, in UI units: the Raid night box this far from the right edge, Stock this far left of it
    edgeGap = 30, spotGap = 12,
    -- the quiet look: one icon, its count this far in from the bottom-right
    quiet = 28, countIn = 2,
    -- the icon's hover list stops at this many lines
    tipLines = 10,
    -- the Icons layout: one square per line, this far apart; the check and the count this far in
    cell = 26, cellGap = 2, cellCheck = 10, cellIn = 1,
    -- the widest a tag's heading can be ("Defensive 888/888" at its size), for the first spots of an Icons box
    headW = 120,
}
T.L = L

local DIM = 0.4
local CHECK_ATLAS = "checkmark-minimal"
-- use: only the Raid night box has Click to use; it starts on, and turning it off saves false
local DEFAULTS = { show = "off", lock = false, scale = 1, done = "dim", collapsed = false, look = "full", use = true,
    layout = "list", dir = "down", per = 0 }
-- the weapon slots an oil goes on: a click the main hand, a right-click the off hand
local MAIN_HAND, OFF_HAND = 16, 17
local SCALES = { 0.75, 0.85, 1, 1.15, 1.3, 1.5 }
-- every setting a box keeps; the first version kept the Raid night box's flat in ConsumePlannerDB.tracker
local KEYS = { "show", "lock", "scale", "done", "collapsed", "x", "y" }

local function NewBox(kind, label)
    return { kind = kind, label = label, tab = label, rows = {}, measure = {}, geo = { tries = 0 },
        placeDue = false, dragging = false }
end
local boxes = { night = NewBox("night", "Raid night"), stock = NewBox("stock", "Stock") }
T.boxes = boxes

-- ── settings ────────────────────────────────────────────────────────────────
-- Show was once Off / Always / In a group / In a raid group: the two group modes become Show on plus the Group
-- condition, so nothing Arc set changes what shows.
local function MigrateShow(b)
    local s = b.show
    if s ~= "group" and s ~= "raid" then return end
    if type(b.when) ~= "table" then b.when = {} end
    b.when.group = s
    b.show = "always"
end

function T.Migrate(t)
    if type(t.night) ~= "table" then
        local night = {}
        for _, k in ipairs(KEYS) do
            night[k] = t[k]
            t[k] = nil
        end
        t.night = night
    end
    if type(t.stock) ~= "table" then t.stock = {} end
    MigrateShow(t.night)
    MigrateShow(t.stock)
end

local function Settings(X)
    local t = NS.db and NS.db.tracker
    if type(t) ~= "table" then return nil end
    T.Migrate(t)
    return t[X.kind]
end

local function Opt(X, k)
    local t = Settings(X)
    local v = t and t[k]
    if v == nil then v = DEFAULTS[k] end
    return v
end

local function SetOpt(X, k, v)
    local t = Settings(X)
    if not t then return end
    t[k] = v
    NS.Changed("tracker")
end

local function ValidScale(s)
    for _, v in ipairs(SCALES) do
        if v == s then return s end
    end
    return 1
end

local function InGroup()
    if IsInGroup then return IsInGroup() and true or false end
    return (GetNumGroupMembers and GetNumGroupMembers() or 0) > 0
end

local function InRaid()
    if IsInRaid then return IsInRaid() and true or false end
    return false
end

-- ── load conditions ─────────────────────────────────────────────────────────
-- A box shows while Show is on and every condition it sets holds; a condition left on Any decides nothing. Each is
-- a plain read or a flag our own events set, so a fight changes nothing about how they are told.
local W = { combat = InCombatLockdown() and true or false }
-- a ready check closes itself this long after the time it gave (at most READY_MAX); a countdown whose length reads
-- secret runs COUNT_FALLBACK
local READY_FALLBACK, READY_MAX, COUNT_FALLBACK, COUNT_MAX = 40, 60, 10, 3600
local PLAYER_COUNTDOWN = 2
do
    local e = type(Enum) == "table" and type(Enum.StartTimerType) == "table" and Enum.StartTimerType.PlayerCountdown
    if type(e) == "number" then PLAYER_COUNTDOWN = e end
end

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function Seconds(v, fallback, cap)
    if Plain(v) and type(v) == "number" then return max(0, min(v, cap)) end
    return fallback
end

-- Both run until a time: an end event moves that time to now, so the last end is always known.
local function ReadyUp() return W.readyUntil ~= nil and GetTime() < W.readyUntil end
local function Counting() return W.countUntil ~= nil and GetTime() < W.countUntil end

local function LastEnd()
    local now = GetTime()
    local a = W.readyUntil and W.readyUntil <= now and W.readyUntil or nil
    local b = W.countUntil and W.countUntil <= now and W.countUntil or nil
    if a and b then return max(a, b) end
    return a or b
end

-- near a pull: a ready check up or a countdown running, or one ended less than n seconds ago ("during": none after)
local function NearPull(n)
    if ReadyUp() or Counting() then return true end
    if type(n) ~= "number" then return false end
    local e = LastEnd()
    return e ~= nil and GetTime() < e + n
end

local function InInstance()
    if not IsInInstance then return false, "none" end
    local inside, kind = IsInInstance()
    return inside and true or false, kind
end

local function YesNo(v, now)
    if v == "yes" then return now end
    if v == "no" then return not now end
    return true
end

-- each condition's test; keys are saved, never renamed
local TEST = {
    group = function(v)
        if v == "solo" then return not InGroup() end
        if v == "group" then return InGroup() end
        if v == "raid" then return InRaid() end
        return true
    end,
    inst = function(v)
        local inside, kind = InInstance()
        if v == "raid" then return inside and kind == "raid" end
        if v == "dungeon" then return inside and kind == "party" end
        if v == "either" then return inside and (kind == "raid" or kind == "party") end
        if v == "none" then return not inside end
        return true
    end,
    rest = function(v) return YesNo(v, IsResting and IsResting() and true or false) end,
    combat = function(v) return YesNo(v, W.combat) end,
    ready = function(v) return YesNo(v, ReadyUp()) end,
    count = function(v) return YesNo(v, Counting()) end,
    near = function(v) return NearPull(v) end,
}
local CONDS = { "group", "inst", "rest", "combat", "ready", "count", "near" }
T.CONDS = CONDS

local function When(X)
    local t = Settings(X)
    local c = t and t.when
    return type(c) == "table" and c or nil
end

-- whether a box's Show and its conditions want it on screen now
function T.Wanted(kind)
    local X = boxes[kind]
    if Opt(X, "show") ~= "always" then return false end
    local c = When(X)
    if not c then return true end
    for _, k in ipairs(CONDS) do
        local v = c[k]
        if v ~= nil and v ~= "any" and not TEST[k](v) then return false end
    end
    return true
end

-- one timer at the next time a condition turns by itself: a countdown's zero, a ready check closing, a pull
-- window's end
local edge
local function NextEdge()
    local now, soon = GetTime(), nil
    local function At(t)
        if t and t > now and (not soon or t < soon) then soon = t end
    end
    At(W.readyUntil)
    At(W.countUntil)
    local e = LastEnd()
    if e then
        for _, X in pairs(boxes) do
            local c = When(X)
            if c and type(c.near) == "number" then At(e + c.near) end
        end
    end
    return soon
end

local function ArmEdge()
    if edge then edge:Cancel() end
    edge = nil
    local t = NextEdge()
    if not t then return end
    edge = C_Timer.NewTimer(t - GetTime() + 0.01, function()
        edge = nil
        T.Update()
        ArmEdge()
    end)
end
T.ArmEdge = ArmEdge

local function Open(tab)
    if NS.Open then NS.Open(tab) end
end

local function Locked() return InCombatLockdown() and true or false end

-- A box holding item buttons is the game's to guard in combat: nothing may move, size, show or hide it until the
-- fight ends, so it changes only its words, colours and fading then.
local function Frozen(X) return X.armed and Locked() end

local function Quiet(X) return Opt(X, "look") == "icon" end

-- whether a box's rows use their item on a click: the Raid night box, in the full look, with Click to use on
local function WantsUse(X) return X.kind == "night" and Opt(X, "use") and not Quiet(X) and true or false end

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return (f and f(id)) or 0
end

-- What a click uses for a line: its own item if the bags hold one, else the first item that counts for it there.
local function UseItem(line)
    if Count(line.item) > 0 then return line.item end
    for _, id in ipairs(line.also or {}) do
        if Count(id) > 0 then return id end
    end
    return nil
end

local function IsWeaponItem(id)
    return NS.Buffs ~= nil and NS.Buffs.Kind(id) == "enchant"
end

-- whether a line is a buff (an aura or a weapon enchant), told or not
local function IsBuff(line)
    if not NS.Buffs then return false end
    local a, e = NS.Buffs.Kinds(line)
    return (a or e) and true or false
end

-- a line's buff on you (Raid night box only): "on" and seconds left, "off", or nil (not a buff, or not told yet)
local function BuffOf(X, line)
    if X.kind ~= "night" or not NS.Buffs then return nil end
    return NS.Buffs.State(line)
end

-- What a row shows: the count, whether it is done, whether it is checked, whether the count is unsure (a bank never
-- counted), and its buff. A Raid night row whose buff is not on you is never done: it still has to be used.
local function RowState(X, r)
    if X.kind == "stock" then
        local unsure = r.bank == nil and not r.covered
        return min(r.have, r.need), r.covered, r.covered, unsure
    end
    local st, left = BuffOf(X, r.line)
    return min(r.bags, r.need), r.inBags and st ~= "off", r.inBags, false, st, left
end

-- Whether a done row fades. Raid night, Dimmed: only while its buff is on you, so a packed potion, which has no buff to
-- wait for, stays bright. Hidden, a done row is on its way off the box and fades until it can leave.
local function Fades(X, done, st)
    return done and (X.kind == "stock" or Opt(X, "done") == "hide" or st == "on")
end

-- the buff column's words: On, the minutes left once short, No buff; blank while it cannot be told. "No buff" and not
-- "Missing": the count beside it can say the bags hold it all.
T.SHORT = 300
T.NO_BUFF = "No buff"
local function BuffText(st, left)
    if st == "on" and left and left <= T.SHORT then return ("%dm"):format(ceil(left / 60)), INK.ink end
    if st == "on" then return "On", INK.on end
    if st == "off" then return T.NO_BUFF, INK.off end
    return "", INK.dim
end

-- on an icon only the minutes once short: no buff is its red edge, On with time to spare needs no word
local function IconBuff(st, left)
    if st == "on" and left and left <= T.SHORT then return ("%dm"):format(ceil(left / 60)), INK.ink end
    return "", INK.dim
end

-- ── pixels ──────────────────────────────────────────────────────────────────
-- Device pixels per box unit, from the settings rather than a read of the box.
local function Factor(scale)
    local _, physH = GetPhysicalScreenSize()
    local ui = UIParent:GetEffectiveScale() or 1
    if not physH or physH <= 0 then physH = 768 end
    return ui * scale * physH / 768
end

local function P(v, f)
    local n = floor(v * f + 0.5)
    if n < 1 then n = 1 end
    return n
end

-- ── building ────────────────────────────────────────────────────────────────
local function NewText(parent, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, size, "")
    fs:SetWordWrap(false)
    fs:SetJustifyV("MIDDLE")
    return fs
end

local function Shade(fs, px)
    if not INK.shadow then return end
    fs:SetShadowColor(0, 0, 0, 0.95)
    fs:SetShadowOffset(px, -px)
end

local function NewCheck(parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetAtlas(CHECK_ATLAS)
    t:SetDesaturated(true)
    t:SetVertexColor(INK.tick[1], INK.tick[2], INK.tick[3], 1)
    t:Hide()
    return t
end

local function CountLine(X, r)
    local C = NS.Core
    local bags = C.CountText(r.line, r.bags)
    if X.kind ~= "stock" then return ("%s in bags of %d: %s"):format(bags, r.need, C.ToDo(r)) end
    if r.bank == nil then return ("%s in bags of %d, the bank not counted yet"):format(bags, r.need) end
    return ("%s in bags and %d in the bank of %d: %s"):format(bags, r.bank, r.need, C.ToDo(r))
end

local function BuffLine(X, r)
    local st, left = BuffOf(X, r.line)
    if st == "off" then return "Not on you." end
    if st == "on" and left then return ("On you, %d min left."):format(ceil(left / 60)) end
    if st == "on" then return "On you." end
    return nil
end

-- what a click does on a row whose item buttons are on
local function UseHint(b)
    local u = b.use
    local hint
    if not u._item then
        hint = "None in your bags."
    elseif IsWeaponItem(u._item) then
        hint = "Click: on your main hand. Right-click: your off hand."
    else
        hint = "Click to use it."
    end
    if NS.Core.ahOpen then hint = hint .. " Shift-click to search the auction house." end
    if b.X.cells and not Opt(b.X, "lock") then hint = hint .. " Shift-drag to move." end
    return hint
end

-- the row's own tooltip, from the row or from its item button on top of it
local function RowEnter(self)
    local b = self.row or self
    local r = b.r
    local item = b.kind == "item" and r
    local note = b.kind == "empty" and b.noLines
    local drag = b.X.cells and not (b.use and b.use:GetParent() == b) and not Opt(b.X, "lock")
    -- a heading, the more note or nothing needed: nothing to say, no tooltip
    if not (item or note or drag) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if item then
        GameTooltip:SetItemByID(r.line.item)
        GameTooltip:AddLine(CountLine(b.X, r), 1, 1, 1)
        local bl = BuffLine(b.X, r)
        if bl then GameTooltip:AddLine(bl, 1, 1, 1) end
        if b.use and b.use:GetParent() == b then
            GameTooltip:AddLine(UseHint(b), 0.75, 0.82, 0.92, true)
        elseif NS.Core.ahOpen then
            GameTooltip:AddLine("Click to search the auction house.", 0.75, 0.82, 0.92)
        end
    elseif note then
        GameTooltip:AddLine("The cog opens the window, where you add items to this list.", 1, 1, 1)
    end
    -- the Icons layout has no title strip: its icons move it
    if drag then GameTooltip:AddLine("Drag to move.", 0.75, 0.82, 0.92) end
    GameTooltip:Show()
end

local function SavePos(X, frame)
    local box = frame or X.frame
    local l, t = box:GetLeft(), box:GetTop()
    local db = Settings(X)
    if not (l and t and db) then return end
    local s = box:GetScale()
    db.x, db.y = l * s, t * s
end

-- Moving a box: from its title strip, or in the Icons layout (no strip) from any icon. An icon holding an item
-- button moves only with Shift held, which makes its click use nothing.
local function BeginDrag(X, button)
    if Opt(X, "lock") or Frozen(X) then return end
    X.dragging = true
    AT.StartDrag(X.frame, button)
end

local function EndDrag(X)
    if not X.dragging then return end
    X.dragging, X.dragEnd = false, GetTime()
    AT.StopDrag(X.frame)
    SavePos(X)
    T.Place(X)
end

-- the release that ends a drag is not a click
local function JustDragged(X) return X.dragging or X.dragEnd == GetTime() end

local function CellDragStart(self, button)
    local b = self.row or self
    if not b.X.cells then return end
    if self.row and not IsShiftKeyDown() then return end
    BeginDrag(b.X, button)
end

local function CellDragStop(self) EndDrag((self.row or self).X) end

-- After the game's own click on an item button: a shift-click (which uses nothing) searches the auction house while
-- it is open. Nothing on a line opens the window: the cog does. Both halves of a click arrive; the down one is ignored.
local function UsePostClick(self, _, down)
    if down then return end
    local b = self.row
    if JustDragged(b.X) then return end
    if IsShiftKeyDown() and NS.Core.ahOpen and b.r then NS.Core.SearchOne(b.r.line) end
end

-- the item a row's button uses, and the weapon slots for an oil; nothing in the bags: the button does nothing
local function SetUse(u, line)
    local id = UseItem(line)
    local weapon = id and IsWeaponItem(id)
    local key = id and (id .. (weapon and "w" or "")) or "none"
    if u._key == key then return end
    u._key, u._item = key, id
    if id then
        u:SetAttribute("type", "item")
        u:SetAttribute("item", "item:" .. id)
    else
        u:SetAttribute("type", "")
        u:SetAttribute("item", nil)
    end
    u:SetAttribute("target-slot1", weapon and MAIN_HAND or nil)
    u:SetAttribute("target-slot2", weapon and OFF_HAND or nil)
end

-- Out of combat a click takes what the bags hold at that moment, whatever the last setup read; the game reads the
-- attributes after this. In a fight the setup from the pull stands.
local function UsePreClick(self)
    local r = self.row and self.row.r
    if r and not Locked() then SetUse(self, r.line) end
end

-- The game's item button over a row, out of combat only. Mouse clicks act on the release whatever the
-- "cast on key down" setting says, so both halves are registered and useOnKeyDown is off.
local function UseButton(b)
    if b.use then return b.use end
    local u = CreateFrame("Button", nil, b, "SecureActionButtonTemplate")
    u.row = b
    u:RegisterForClicks("AnyUp", "AnyDown")
    u:SetAttribute("useOnKeyDown", false)
    -- a shift-click uses nothing: it is ours (the empty value is the game's no-op)
    u:SetAttribute("shift-type*", "")
    u:SetScript("PreClick", UsePreClick)
    u:SetScript("PostClick", UsePostClick)
    u:RegisterForDrag("LeftButton")
    u:SetScript("OnDragStart", CellDragStart)
    u:SetScript("OnDragStop", CellDragStop)
    u:HookScript("OnEnter", RowEnter)
    u:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- the line's Use answers the mouse for it
    u:HookScript("OnEnter", function() T.UseMouse(b, true) end)
    u:HookScript("OnLeave", function() T.UseMouse(b, false) end)
    u:HookScript("OnMouseDown", function() T.UseMouse(b, true, true) end)
    u:HookScript("OnMouseUp", function() T.UseMouse(b, true) end)
    u:HookScript("OnHide", function() T.UseMouse(b, false) end)
    b.use = u
    return u
end

-- A line that should use its item and still gets the mouse itself: its button did not take it, whatever left it so
-- (none, parked, hidden, no place on screen). The box is set up again as the mouse comes on (in a fight the layout
-- waits), so the click that follows uses the item.
local function RowEnterRepair(self)
    local X = self.X
    if WantsUse(X) and self.kind == "item" and self.r then T.Layout(X) end
    RowEnter(self)
end

-- a click on a line: an auction house search while the auction house is open, nothing else (the cog opens the window)
local function RowClick(self)
    if JustDragged(self.X) then return end
    if self.kind == "item" and self.r and NS.Core.ahOpen then NS.Core.SearchOne(self.r.line) end
end

local function NewRow(X)
    local b = CreateFrame("Button", nil, X.rowsHost)
    b.X = X
    b:RegisterForClicks("LeftButtonUp")
    b:RegisterForDrag("LeftButton")
    -- the Icons layout's square: this shows round the picture as its edge
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetTexture(AT.WHITE)
    b.edge:SetAllPoints()
    b.edge:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.name = NewText(b, 11)
    b.name:SetJustifyH("LEFT")
    b.count = NewText(b, 11)
    b.count:SetJustifyH("RIGHT")
    b.buff = NewText(b, 11)
    b.buff:SetJustifyH("RIGHT")
    b.buff:Hide()
    b.check = NewCheck(b)
    -- a tag's heading: its name in its colour, then how many of its lines are done
    b.hname = NewText(b, 10)
    b.hname:SetJustifyH("LEFT")
    b.hname:Hide()
    b.hcount = NewText(b, 10)
    b.hcount:SetJustifyH("LEFT")
    b.hcount:SetTextColor(INK.faint[1], INK.faint[2], INK.faint[3])
    -- a rule under each line when the look has one, one physical pixel at the row's bottom
    if INK.rowRule then
        b.rule = b:CreateTexture(nil, "BORDER")
        b.rule:SetTexture(AT.WHITE)
        b.rule:SetVertexColor(INK.rowRule[1], INK.rowRule[2], INK.rowRule[3], 1)
        b.rule:Hide()
    end
    b.hcount:Hide()
    b:SetScript("OnEnter", RowEnterRepair)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", RowClick)
    b:SetScript("OnDragStart", CellDragStart)
    b:SetScript("OnDragStop", CellDragStop)
    b:Hide()
    X.rows[#X.rows + 1] = b
    return b
end

local function HeaderTip(X)
    local s = {}
    if not Opt(X, "lock") then s[#s + 1] = "Drag to move." end
    if X.kind == "stock" and not NS.Core.BankAt() then s[#s + 1] = "Open your bank once to count it." end
    if X.kind == "night" and NS.Buffs then
        local b = NS.Buffs.Summary(NS.Core.Active())
        if b.total > 0 then s[#s + 1] = ("On you: %d of %d."):format(b.on, b.total) end
    end
    return table.concat(s, " ")
end

-- The X: the box goes until its show-when conditions next turn on, a Track pick, or Show on the Tracker tab. A box
-- holding item buttons in a fight is hidden by its secure closer; the rest of the change waits for the fight's end.
-- Told as a tracker change, so the Tracker tab's Show reads off at once.
local function Dismiss(X)
    X.dismissed = true
    GameTooltip:Hide()
    NS.Changed("tracker")
end

local CLOSE_TIP = "Hides this box. It comes back when its show-when conditions next turn on, or with Show on the "
    .. "Tracker tab."
local function CloseEnter(x)
    x:Paint(INK.headHot)
    GameTooltip:SetOwner(x, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Hide", 1, 1, 1)
    GameTooltip:AddLine(CLOSE_TIP, 0.75, 0.82, 0.92, true)
    GameTooltip:Show()
end

local function CloseLeave(x)
    x:Paint(DRESSED and INK.headInk or COL.chev)
    GameTooltip:Hide()
end

-- the cog's glyph: the game's white settings cog, else its grey gear (both take the X's ink)
local COG_ATLAS, COG_FILE = "GM-icon-settings", "Interface\\WorldMap\\GEAR_64GREY"
local function CogEnter(cog)
    cog:Paint(INK.headHot)
    GameTooltip:SetOwner(cog, "ANCHOR_RIGHT")
    GameTooltip:AddLine(("Options: opens the %s tab."):format(cog.X.tab), 1, 1, 1)
    GameTooltip:Show()
end

local function CogLeave(cog)
    cog:Paint(DRESSED and INK.headInk or COL.chev)
    GameTooltip:Hide()
end

local function Build(X)
    -- unnamed: the client would restore a named, moved frame from its layout cache over the saved spot
    local box = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    box:SetFrameStrata("MEDIUM")
    box:SetMovable(true)
    box:SetSize(L.minW, L.hdrH)
    box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    AT.Skin(box, INK.bg, INK.edge)
    box:SetBackdropColor(INK.bg[1], INK.bg[2], INK.bg[3], INK.bgAlpha)
    box:Hide()
    X.frame = box
    -- A dressed look's edge sits on a rim over the rows, so its width moves nothing: the rows keep the theme's inset in
    -- every look. Flat lines, or the look's edge art; the rim takes no clicks.
    if DRESSED then
        local rim = CreateFrame("Frame", nil, box, INK.edgeArt and "BackdropTemplate" or nil)
        rim:SetAllPoints()
        rim:SetFrameLevel(box:GetFrameLevel() + 20)
        rim:EnableMouse(false)
        if INK.edgeArt then
            rim:SetBackdrop({ edgeFile = INK.edgeArt, edgeSize = INK.edgeSize or 12 })
            rim:SetBackdropBorderColor(INK.edge[1], INK.edge[2], INK.edge[3], INK.edgeAlpha)
        else
            rim.edges = {}
            for _, k in ipairs({ "top", "bottom", "left", "right" }) do
                local t = rim:CreateTexture(nil, "BORDER")
                t:SetTexture(AT.WHITE)
                t:SetVertexColor(INK.edge[1], INK.edge[2], INK.edge[3], INK.edgeAlpha)
                rim.edges[k] = t
            end
            local e = rim.edges
            e.top:SetPoint("TOPLEFT"); e.top:SetPoint("TOPRIGHT")
            e.bottom:SetPoint("BOTTOMLEFT"); e.bottom:SetPoint("BOTTOMRIGHT")
            e.left:SetPoint("TOPLEFT"); e.left:SetPoint("BOTTOMLEFT")
            e.right:SetPoint("TOPRIGHT"); e.right:SetPoint("BOTTOMRIGHT")
        end
        X.rim = rim
    end
    -- a soft shadow under a box you cannot see through, a few layers fading out (drawn below its page)
    if DRESSED and INK.boxShadow then
        X.shadow = {}
        for i, a in ipairs({ 0.10, 0.07, 0.05, 0.03, 0.02 }) do
            local t = box:CreateTexture(nil, "BACKGROUND", nil, -8)
            t:SetTexture(AT.WHITE)
            t:SetVertexColor(0, 0, 0, a)
            X.shadow[i] = t
        end
    end

    local header = CreateFrame("Button", nil, box)
    header:RegisterForClicks("LeftButtonUp")
    header:RegisterForDrag("LeftButton")
    header.fill = header:CreateTexture(nil, "BACKGROUND")
    header.fill:SetTexture(AT.WHITE)
    if INK.head then
        header.fill:SetVertexColor(INK.head[1], INK.head[2], INK.head[3], 1)
    else
        -- no band: the title, the fold arrow and the X sit on the box's own fill
        header.fill:Hide()
    end
    header.fill:SetAllPoints()
    -- a dressed header band may close on a line of its own
    if INK.headEdge then
        header.rule = header:CreateTexture(nil, "BORDER")
        header.rule:SetTexture(AT.WHITE)
        header.rule:SetVertexColor(INK.headEdge[1], INK.headEdge[2], INK.headEdge[3], 1)
    end
    header.name = NewText(header, 12)
    header.name:SetJustifyH("LEFT")
    header.name:SetTextColor(INK.headInk[1], INK.headInk[2], INK.headInk[3])
    header.count = NewText(header, 12)
    header.count:SetJustifyH("RIGHT")
    header.check = NewCheck(header)
    if DRESSED then header.check:SetVertexColor(INK.headInk[1], INK.headInk[2], INK.headInk[3], 1) end
    header:SetScript("OnDragStart", function(_, button) BeginDrag(X, button) end)
    header:SetScript("OnDragStop", function() EndDrag(X) end)
    AT.Tooltip(header, function() return header.name:GetText() or "" end, function() return HeaderTip(X) end)
    X.header = header

    local cb = CreateFrame("Button", nil, header)
    cb:RegisterForClicks("LeftButtonUp")
    cb.arrow = AT.MakeChevron(cb)
    cb.arrow:SetPoint("CENTER")
    cb:SetScript("OnClick", function()
        -- folding resizes the box, which a fight with item buttons on it does not allow
        if Frozen(X) then return end
        SetOpt(X, "collapsed", not Opt(X, "collapsed"))
    end)
    local chev = DRESSED and INK.headInk or COL.chev
    cb.arrow:SetColor(chev)
    cb:SetScript("OnEnter", function() cb.arrow:SetColor(INK.headHot) end)
    cb:SetScript("OnLeave", function() cb.arrow:SetColor(chev) end)
    header.collapse = cb

    -- the X, its two strokes crossed like the chevron's
    local x = CreateFrame("Button", nil, box)
    x:RegisterForClicks("LeftButtonUp")
    x.strokes = {}
    for i, deg in ipairs({ 45, -45 }) do
        local t = x:CreateTexture(nil, "OVERLAY")
        t:SetTexture(AT.WHITE)
        t:SetSize(8, 1.5)
        t:SetPoint("CENTER")
        t:SetRotation(math.rad(deg))
        x.strokes[i] = t
    end
    function x:Paint(c)
        for _, t in ipairs(self.strokes) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    end
    x:Paint(DRESSED and INK.headInk or COL.chev)
    x:SetScript("OnClick", function() Dismiss(X) end)
    x:SetScript("OnEnter", CloseEnter)
    x:SetScript("OnLeave", CloseLeave)
    X.close = x

    -- the cog: the one way from a box into the window, on the box's tab. It only opens a window, so it works in a
    -- fight too, and the layout that places it waits like the X.
    local cog = CreateFrame("Button", nil, box)
    cog.X = X
    cog:RegisterForClicks("LeftButtonUp")
    cog.art = cog:CreateTexture(nil, "OVERLAY")
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(COG_ATLAS) then
        cog.art:SetAtlas(COG_ATLAS)
    else
        cog.art:SetTexture(COG_FILE)
        cog.art:SetDesaturated(true)
    end
    function cog:Paint(c) self.art:SetVertexColor(c[1], c[2], c[3], 1) end
    cog:Paint(DRESSED and INK.headInk or COL.chev)
    cog:SetScript("OnClick", function() Open(X.tab) end)
    cog:SetScript("OnEnter", CogEnter)
    cog:SetScript("OnLeave", CogLeave)
    X.cog = cog

    X.rowsHost = CreateFrame("Frame", nil, box)
    -- one measuring string per size, its font set once: a font set just before a measure can read 0
    X.measure[10], X.measure[11], X.measure[12] = NewText(box, 10), NewText(box, 11), NewText(box, 12)
    for _, m in pairs(X.measure) do m:Hide() end
    -- item buttons not in use wait here, so the box holds none and stays free in combat
    X.park = CreateFrame("Frame", nil, UIParent)
    X.park:Hide()
end

-- Item buttons on the first n rows (items only) while the box wants them, none otherwise; out of combat only, so an
-- item that changed in combat (the last of one kind used up) is set when the fight ends.
local function SyncUse(X, n)
    if Locked() then
        X.useDue = true
        return
    end
    X.useDue = false
    local want = WantsUse(X)
    local armed = false
    for i, b in ipairs(X.rows) do
        if want and i <= n and b.kind == "item" and b.r then
            local u = UseButton(b)
            -- on its line and covering it: a new button has its parent but no place yet, and a frame with no place has
            -- no size, so the line under it would take the click
            if u:GetParent() ~= b or u:GetNumPoints() == 0 then
                u:SetParent(b)
                u:ClearAllPoints()
                u:SetAllPoints(b)
            end
            u:Show()
            SetUse(u, b.r.line)
            armed = true
        elseif b.use and b.use:GetParent() == b then
            b.use:Hide()
            b.use:ClearAllPoints()
            b.use:SetParent(X.park)
        end
    end
    X.armed = armed
    -- the secure closer sits over the X only while the box holds item buttons: they make the box the game's to
    -- guard, and only a secure click may hide it in a fight. Parked otherwise, so a box without them stays free.
    local c = X.sclose
    if armed and X.close then
        if not c then
            c = CreateFrame("Button", nil, X.park, "SecureHandlerClickTemplate")
            c:RegisterForClicks("LeftButtonUp")
            c:SetAttribute("_onclick", [=[local box = self:GetFrameRef("box") if box then box:Hide(true) end]=])
            SecureHandlerSetFrameRef(c, "box", X.frame)
            c:HookScript("OnClick", function() Dismiss(X) end)
            c:HookScript("OnEnter", function() CloseEnter(X.close) end)
            c:HookScript("OnLeave", function() CloseLeave(X.close) end)
            X.sclose = c
        end
        if c:GetParent() ~= X.frame then
            c:SetParent(X.frame)
            c:ClearAllPoints()
            c:SetAllPoints(X.close)
        end
        c:SetFrameLevel(X.close:GetFrameLevel() + 2)
        c:Show()
    elseif c and c:GetParent() ~= X.park then
        c:Hide()
        c:ClearAllPoints()
        c:SetParent(X.park)
    end
end

-- The Use button at a line's end. It shows that a line can be pressed. Paint only: the game's item button lies over
-- the whole line and takes the click, so this one may come, go and change in a fight, when the game's cannot.
local function NewUseArt(b)
    local a = CreateFrame("Frame", nil, b)
    a:EnableMouse(false)
    -- a finished line fades, its button does not
    a:SetIgnoreParentAlpha(true)
    if Look.Slices then
        a.up = Look.Slices(a, "BACKGROUND", Look.redArt .. "Up")
        a.lit = Look.Slices(a, "ARTWORK", Look.redArt .. "Highlight", "ADD")
    end
    a.fill = a:CreateTexture(nil, "BACKGROUND")
    a.fill:SetTexture(AT.WHITE)
    a.fill:SetAllPoints()
    a.edges = {}
    for i = 1, 4 do
        a.edges[i] = a:CreateTexture(nil, "BORDER")
        a.edges[i]:SetTexture(AT.WHITE)
    end
    a.fs = NewText(a, 10)
    a.fs:SetJustifyH("CENTER")
    a.fs:SetText("Use")
    a:Hide()
    b.useArt = a
    return a
end

-- where it stands: the line's end, whole pixels
local function PlaceUse(b, w, f, px)
    local a = b.useArt or NewUseArt(b)
    local inset, pad, h = P(L.useIn, f), P(L.pad, f), P(L.rowH, f)
    a:ClearAllPoints()
    a:SetPoint("TOPRIGHT", b, "TOPRIGHT", -pad * px, -inset * px)
    a:SetSize(w * px, (h - 2 * inset) * px)
    local t, bt, l, r = a.edges[1], a.edges[2], a.edges[3], a.edges[4]
    for _, e in ipairs(a.edges) do e:ClearAllPoints() end
    t:SetPoint("TOPLEFT") t:SetPoint("TOPRIGHT") t:SetHeight(px)
    bt:SetPoint("BOTTOMLEFT") bt:SetPoint("BOTTOMRIGHT") bt:SetHeight(px)
    l:SetPoint("TOPLEFT", 0, -px) l:SetPoint("BOTTOMLEFT", 0, px) l:SetWidth(px)
    r:SetPoint("TOPRIGHT", 0, -px) r:SetPoint("BOTTOMRIGHT", 0, px) r:SetWidth(px)
    for _, set in ipairs({ a.up, a.lit }) do
        set[1]:SetWidth(P(L.useCap, f) * px)
        set[3]:SetWidth(P(L.useCap, f) * px)
    end
    a.px = px
    Shade(a.fs, px)
end

local function Show3(set, on)
    for _, t in ipairs(set or {}) do t:SetShown(on) end
end

-- On a line whose click would use something right now: the game's button is on it, set to an item the bags still
-- hold. Quiet while that item's buff is on you.
local function PaintUse(b)
    local a, u = b.useArt, b.use
    if not a then return end
    local on = u ~= nil and u:GetParent() == b and b.kind == "item" and b._mode == "list" and b.r ~= nil
        and u._item ~= nil and Count(u._item) > 0
    a:SetShown(on)
    if not on then return end
    local quiet, hot = BuffOf(b.X, b.r.line) == "on", a.hot == true
    a.quiet = quiet
    local red = a.up ~= nil and not quiet
    Show3(a.up, red)
    Show3(a.lit, red and hot)
    if red then
        for _, t in ipairs(a.up) do t:SetTexture(Look.redArt .. (a.down and "Down" or "Up")) end
    end
    -- in a look with red buttons the quiet one lights in the title's gold, as that look's other quiet buttons do
    local gold = a.up ~= nil
    local fill = gold and INK.headInk or (hot and COL.btnHover or COL.btn)
    local edge = (hot and not gold) and COL.arc or COL.steel
    local ink = red and Look.btnInk or ((quiet and not hot) and INK.dim or INK.ink)
    a.fill:SetShown(not red and (hot or not quiet))
    a.fill:SetVertexColor(fill[1], fill[2], fill[3], gold and 0.16 or 1)
    for _, e in ipairs(a.edges) do
        e:SetShown(not red)
        e:SetVertexColor(edge[1], edge[2], edge[3], 1)
    end
    a.fs:SetTextColor(ink[1], ink[2], ink[3])
    local drop = a.down and -(a.px or 0) or 0
    a.fs:ClearAllPoints()
    a.fs:SetPoint("TOPLEFT", a, "TOPLEFT", 0, drop)
    a.fs:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", 0, drop)
end

function T.UseMouse(b, hot, down)
    local a = b.useArt
    if not a then return end
    a.hot, a.down = hot or nil, down or nil
    PaintUse(b)
end

-- ── layout ──────────────────────────────────────────────────────────────────
local function Measure(X, text, size)
    local fs = X.measure[size]
    fs:SetText(text)
    local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
    if w <= 0 and text ~= "" then
        -- a font that has not drawn yet measures 0: guess, and measure again next frame
        X.geo.guessed = true
        w = AT.TextLen(text) * size * 0.55
    end
    return w
end

local function Digits(n) return ("8"):rep(#tostring(n)) end

local function QualityColor(line)
    local q = NS.Core.Quality(line)
    -- a look with quality colours of its own (common reads as the box's ink), as the window draws them
    if INK.quality then
        local c = (q and INK.quality[q]) or INK.name
        return c[1], c[2], c[3]
    end
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
    return COL.ink[1], COL.ink[2], COL.ink[3]
end

-- the tag every surface shows, through the core; a core without tags shows every line
local function TagShown()
    local C = NS.Core
    return C.TagShown and C.TagShown() or "all"
end

-- the night's lines in the shown tags' groups, in heading order: { tag, rows } each (one group, no tag, without tags)
local function Groups(all)
    local C = NS.Core
    if C.ByTag then return C.ByTag(all) end
    return { { rows = all } }
end

-- whether a line counts as done for a box's heading and header: in the bags (Raid night), covered (Stock)
local function Got(X, r) return (X.kind == "stock" and r.covered or r.inBags) and true or false end

-- What a box shows: under each shown tag's heading ({ kind = "head", tag, got, total }) its lines ({ kind = "item",
-- r }); with one tag picked, a line naming it first ({ kind = "tagline" }). The header counts the shown lines; all is
-- every line of the night, for widths that never follow the chip. At most L.maxRows lines, the last "+N more".
local function Plan(X)
    local C = NS.Core
    local list = C.Active()
    local all = C.Rows(list)
    local groups = Groups(all)
    local lines = {}
    for _, g in ipairs(groups) do
        for _, r in ipairs(g.rows) do lines[#lines + 1] = r end
    end
    local sum = C.Summary(lines)
    local hide = Opt(X, "done") == "hide"
    local shown = {}
    if #all == 0 or #lines == 0 then
        local noLines = not (list and #list.lines > 0)
        local t = C.Tag and C.Tag(TagShown())
        local text = noLines and "Empty list: add items with the cog" or "Nothing needed for this night"
        if #all > 0 and t then text = ("No %s lines on this list"):format(t.name) end
        shown[1] = { kind = "empty", noLines = noLines, text = text }
        return list, all, sum, shown, lines
    end
    local visible = 0
    for _, g in ipairs(groups) do
        for _, r in ipairs(g.rows) do
            local _, done = RowState(X, r)
            if not (hide and done) then visible = visible + 1 end
        end
    end
    local keep = visible > L.maxRows and (L.maxRows - 1) or visible
    local t = C.Tag and C.Tag(TagShown())
    if t then shown[1] = { kind = "tagline", tag = t, text = t.name .. " only" } end
    local kept = 0
    for _, g in ipairs(groups) do
        if kept >= keep and keep < visible then break end
        if g.tag then
            local got = 0
            for _, r in ipairs(g.rows) do if Got(X, r) then got = got + 1 end end
            shown[#shown + 1] = { kind = "head", tag = g.tag, got = got, total = #g.rows }
        end
        for _, r in ipairs(g.rows) do
            local _, done = RowState(X, r)
            if not (hide and done) then
                if kept >= keep then break end
                kept = kept + 1
                shown[#shown + 1] = { kind = "item", r = r }
            end
        end
    end
    if keep < visible then shown[#shown + 1] = { kind = "more", text = ("+%d more"):format(visible - keep) } end
    return list, all, sum, shown, lines
end
T.Plan = function(kind)
    local _, _, _, shown = Plan(boxes[kind])
    return shown
end

-- Words in the room they have: at their own size, or as much smaller as it takes, so a count never runs into what is
-- beside it. The box is sized before anything is looted, so its room never follows the count.
local MIN_SIZE = 4
local function SetFitted(X, fs, text, size, room, flags)
    local s = size
    local w = Measure(X, text, size)
    if w > room then s = max(MIN_SIZE, floor(size * room / w * 2) / 2) end
    if fs._fit ~= s or fs._flags ~= flags then
        fs._fit, fs._flags = s, flags
        fs:SetFont(AT.FONT, s, flags)
    end
    fs:SetText(text)
end

-- A row's words, colours, check and fading. fade: a done row fades (else it is off the box). Returns the seconds until
-- its buff words next change: the 5 minute mark, then each whole minute.
local function PaintRow(X, b, r, fade)
    local have, rowDone, checked, unsure, st, left = RowState(X, r)
    b.icon:SetTexture(NS.Core.Icon(r.line))
    b.icon:SetDesaturated(st == "off")
    b.name:SetText(NS.Core.Name(r.line))
    b.name:SetTextColor(QualityColor(r.line))
    -- an icon whose buff is not on you wears a red edge
    local ec = st == "off" and INK.edgeOff or COL.line2
    b.edge:SetVertexColor(ec[1], ec[2], ec[3], 1)
    if b.buff:IsShown() then
        local t, c
        if b._mode == "icons" then
            t, c = IconBuff(st, left)
            -- the check, when there is one, stands right of the minutes
            local room = checked and b.buffRoom or b.artRoom
            b.buff:SetWidth(room)
            SetFitted(X, b.buff, t, 10, room, "OUTLINE")
        else
            t, c = BuffText(st, left)
            b.buff:SetText(t)
        end
        b.buff:SetTextColor(c[1], c[2], c[3])
    end
    local icons = b._mode == "icons"
    SetFitted(X, b.count, ("%d/%d"):format(have, r.need), icons and 10 or 11, b.countRoom, icons and "OUTLINE" or "")
    local c = unsure and INK.faint or (checked and INK.dim or INK.ink)
    -- over an item's picture (the Icons look) a dressed count wears a light ink
    if DRESSED and icons then c = INK.overArt end
    b.count:SetTextColor(c[1], c[2], c[3])
    b.check:SetShown(checked)
    b:SetAlpha((fade and Fades(X, rowDone, st)) and (INK.done or DIM) or 1)
    if st == "on" and left then
        return left > T.SHORT and (left - T.SHORT) or (left - (ceil(left / 60) - 1) * 60)
    end
    return nil
end

local function PaintHeader(X, list, sum)
    local header = X.header
    header.name:SetText(X.label .. ": " .. (list and list.name or "no list"))
    local got = X.kind == "stock" and sum.covered or sum.inBags
    header.count:SetText(("%d/%d"):format(got, sum.total))
    local done = sum.total > 0 and got == sum.total
    local cc
    if DRESSED then cc = done and INK.headInk or INK.headDim else cc = done and COL.arc or COL.dim end
    header.count:SetTextColor(cc[1], cc[2], cc[3])
    header.check:SetShown(done)
end

-- a buff's minutes step down on a timer at each change, never every frame
local function Tick(X, soon)
    if X.tick then X.tick:Cancel() end
    X.tick = nil
    if not soon then return end
    X.tick = C_Timer.NewTimer(soon + 0.05, function()
        X.tick = nil
        if X.frame:IsShown() then T.Layout(X) end
    end)
end

-- In combat with item buttons on: the same rows in the same places, only their words, colours and fading change;
-- a row that is done fades rather than leaving. Everything else waits for the end of the fight.
local function Soft(X)
    local list, all, sum, shown = Plan(X)
    PaintHeader(X, list, sum)
    local by, heads = {}, {}
    for _, r in ipairs(all) do by[r.line] = r end
    for _, s2 in ipairs(shown) do
        if s2.kind == "head" then heads[s2.tag] = s2 end
    end
    local soon
    for _, b in ipairs(X.rows) do
        if b:IsShown() and b.kind == "item" and b.r then
            b.r = by[b.r.line] or b.r
            local due = PaintRow(X, b, b.r, true)
            if due and (not soon or due < soon) then soon = due end
            PaintUse(b)
        elseif b:IsShown() and b.kind == "head" and heads[b.tag] then
            local h = heads[b.tag]
            b.hcount:SetText(("%d/%d"):format(h.got, h.total))
        end
    end
    Tick(X, soon)
end

-- ── layouts ─────────────────────────────────────────────────────────────────
-- List: icon, name, count and check per line, under the title strip. Icons only: one square per line with its
-- count, check and buff on it, no title strip. Either way the lines go Down or Across, Per line to a line.
local PERS = { 0, 2, 3, 4, 5, 6, 8, 10 }
local function IconsOnly(X) return Opt(X, "layout") == "icons" end
local function Across(X) return Opt(X, "dir") == "across" end
local function Per(X)
    local p = Opt(X, "per")
    for _, v in ipairs(PERS) do
        if v == p then return p end
    end
    return 0
end

-- cell i's column and row when `along` go in a line
local function Cell(i, along, across)
    local a, l = (i - 1) % along, floor((i - 1) / along)
    if across then return a, l end
    return l, a
end

-- the fonts and alignments of a row's words for its layout, set when the layout changes
local function SetMode(b, mode)
    if b._mode == mode then return end
    b._mode = mode
    local icons = mode == "icons"
    b.count:SetJustifyV(icons and "BOTTOM" or "MIDDLE")
    b.buff:SetFont(AT.FONT, icons and 10 or 11, icons and "OUTLINE" or "")
    b.buff._fit, b.buff._flags = nil, nil
    b.buff:SetJustifyH(icons and "LEFT" or "RIGHT")
    b.buff:SetJustifyV(icons and "TOP" or "MIDDLE")
    b.name:SetJustifyH(icons and "CENTER" or "LEFT")
end

-- The entries in blocks, top to bottom: a heading (or the tag's line) and the cells under it. A note, or a list
-- without tags, is one block with no heading.
local function Blocks(shown)
    local blocks, cur = {}, nil
    for i, s in ipairs(shown) do
        if s.kind == "head" or s.kind == "tagline" then
            cur = { head = i, cells = {} }
            blocks[#blocks + 1] = cur
        else
            if not cur then
                cur = { cells = {} }
                blocks[#blocks + 1] = cur
            end
            cur.cells[#cur.cells + 1] = i
        end
    end
    return blocks
end

-- One pass for every reason a box changes: the same settings give the same pixels.
function T.Layout(X)
    local box = X.frame
    if not box then return end
    if Frozen(X) then return Soft(X) end
    local header, rowsHost, rows, geo = X.header, X.rowsHost, X.rows, X.geo
    local scale = ValidScale(Opt(X, "scale"))
    local f = Factor(scale)
    local px = 1 / f
    local list, all, sum, shown = Plan(X)
    geo.guessed = false
    local icons, across, per = IconsOnly(X), Across(X), Per(X)
    X.cells = icons
    -- icons have no title strip to hang the tag's line under: their headings name it
    if icons and shown[1] and shown[1].kind == "tagline" then table.remove(shown, 1) end

    -- the box's own hairline: one pixel where a unit is whole pixels, else two; on paper the board's leather edge in
    -- whole physical pixels
    local B = (math.abs(f - floor(f + 0.5)) < 0.01) and 1 or 2
    local pad, gap, edge = P(L.pad, f), P(L.gap, f), P(L.edge, f)
    local Hh, Rh, G = P(L.hdrH, f), P(L.rowH, f), P(L.rowGap, f)
    local I, K, Cb = P(L.icon, f), P(L.check, f), P(L.chev, f)
    local Sq, SG, SK, SI = P(L.cell, f), P(L.cellGap, f), P(L.cellCheck, f), P(L.cellIn, f)

    -- widths from every row the list needs and every tag's heading, never the counts or the chip, so neither looting
    -- nor a tag picked ever widens the box
    local nameW, cw, noteW = 0, 0, 0
    local allSum = NS.Core.Summary(all)
    for _, r in ipairs(all) do
        nameW = max(nameW, ceil(Measure(X, NS.Core.Name(r.line), 11) * f))
        cw = max(cw, ceil(Measure(X, Digits(r.need) .. "/" .. Digits(r.need), 11) * f))
    end
    for _, s in ipairs(shown) do
        if s.kind == "more" or s.kind == "empty" then noteW = max(noteW, ceil(Measure(X, s.text, 11) * f)) end
    end
    local title = X.label .. ": " .. (list and list.name or "no list")
    local titleW = ceil(Measure(X, title, 12) * f)
    cw = max(cw, ceil(Measure(X, Digits(allSum.total) .. "/" .. Digits(allSum.total), 12) * f))
    local hnW, hcW, tagW = 0, 0, 0
    hcW = ceil(Measure(X, Digits(allSum.total) .. "/" .. Digits(allSum.total), 10) * f)
    for _, t in ipairs(NS.Core.TAGS or {}) do
        hnW = max(hnW, ceil(Measure(X, t.name, 10) * f))
        tagW = max(tagW, ceil(Measure(X, t.name .. " only", 10) * f))
    end
    local hgap = gap + gap
    -- the buff column, whenever the list has a buff line: what is on you changes its words, never its place
    local bw = 0
    if X.kind == "night" then
        for _, r in ipairs(all) do
            if IsBuff(r.line) then
                for _, w in ipairs({ "88m", T.NO_BUFF, "On" }) do bw = max(bw, ceil(Measure(X, w, 11) * f)) end
                break
            end
        end
    end
    -- the Icons layout has no title strip, so nothing to fold it by
    local collapsed = not icons and Opt(X, "collapsed") and true or false
    local n = collapsed and 0 or #shown
    local blocks = collapsed and {} or Blocks(shown)
    local maxCols = 1
    for _, bl in ipairs(blocks) do
        local nb = #bl.cells
        bl.along = (per > 0 and per < nb) and per or max(nb, 1)
        local lines = nb > 0 and ceil(nb / bl.along) or 0
        if across then
            bl.cols, bl.downs = min(nb, bl.along), lines
        else
            bl.cols, bl.downs = lines, min(nb, bl.along)
        end
        maxCols = max(maxCols, bl.cols)
    end
    -- the X's room at the title strip's right end, always there, so nothing shifts and the name keeps its room; one
    -- column of rows keeps it too, so their counts and checks stand under the strip's
    -- the cog stands left of the X, as far from it as the X from its other neighbour (G2), and takes room the same way
    local G2 = pad + gap - edge
    local xw = Cb + gap + Cb + G2
    local cx = (not icons and maxCols <= 1) and xw or 0
    -- the Use buttons stand in that room; several columns have none, so they make their own
    local uw = (WantsUse(X) and not icons) and max(P(L.useW, f), ceil(Measure(X, "Use", 10) * f) + 2 * pad) or 0
    if uw > 0 then cx = max(cx, uw + gap) end
    local right = pad + cx + K + gap + cw + gap
    local hRight = pad + xw + K + gap + cw + gap
    local rowRight = right + (bw > 0 and (bw + gap) or 0)
    local rowNeed = pad + I + gap + nameW + rowRight
    local noteNeed = pad + noteW + pad
    local hdrNeed = edge + Cb + edge + titleW + hRight
    -- a heading's words start where a cell's do: inside the hairline in Icons, at the pad in a list
    local hin = icons and B or pad
    local headNeed = max(hin + hnW + hgap + hcW + hin, hin + tagW + hin)

    local W, H, cellW, cellH, gx, gy
    if icons then
        -- an empty list's one note keeps its words whole
        local note = n == 1 and shown[1].kind == "empty"
        cellW, cellH, gx, gy = note and max(Sq, noteNeed) or Sq, Sq, SG, SG
        W = max(1, maxCols * cellW + max(0, maxCols - 1) * gx)
        if #blocks > 0 and blocks[1].head then W = max(W, headNeed) end
    else
        cellH, gx, gy = Rh, G, G
        local rowW = max(rowNeed, noteNeed, headNeed)
        if maxCols <= 1 then
            W = min(max(max(rowW, hdrNeed) + 2 * B, P(L.minW, f)), P(L.maxW, f))
            cellW = W - 2 * B
        else
            cellW = min(max(rowNeed, noteNeed), P(L.maxW, f) - 2 * B)
            W = max(max(maxCols * cellW + (maxCols - 1) * gx, hdrNeed, headNeed) + 2 * B, P(L.minW, f))
        end
    end
    -- each block's place: its heading a whole row across, then its cells in their lines
    local fullW = icons and W or (W - 2 * B)
    local y = 0
    for _, bl in ipairs(blocks) do
        if bl.head then
            bl.headY = y
            y = y + Rh + gy
        end
        bl.top = y
        if bl.downs > 0 then y = y + bl.downs * cellH + (bl.downs - 1) * gy + gy end
    end
    local gridH = y > 0 and (y - gy) or 0
    if icons then
        H = max(1, gridH)
    else
        local bodyH = n > 0 and (pad + gridH + pad) or 0
        H = B + Hh + bodyH + B
    end
    geo.W, geo.H, geo.f, geo.B, geo.scale = W, H, f, B, scale
    -- an Icons box's X sits just past its top-right corner: the screen's edge keeps that much room
    if icons then geo.W = W + SG + Cb end

    box:SetScale(scale)
    box:SetSize(W * px, H * px)
    -- icons stand on their own: no box behind them, nothing to catch a click between them
    box._atFill:SetShown(not icons)
    local e = box._atEdges
    e.top:SetHeight(B * px); e.bottom:SetHeight(B * px)
    e.left:SetWidth(B * px); e.right:SetWidth(B * px)
    for _, t in pairs(e) do t:SetShown(not icons and not DRESSED) end
    if X.rim then
        X.rim:SetShown(not icons)
        local re = X.rim.edges
        if re then
            local E = P(INK.edgeW, f) * px
            re.top:SetHeight(E); re.bottom:SetHeight(E)
            re.left:SetWidth(E); re.right:SetWidth(E)
        end
    end
    header:SetShown(not icons)
    Shade(header.name, px)
    Shade(header.count, px)

    if not icons then
        local inner = W - 2 * B
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", box, "TOPLEFT", B * px, -B * px)
        header:SetSize(inner * px, Hh * px)
        local cb = header.collapse
        cb:ClearAllPoints()
        cb:SetPoint("TOPLEFT", header, "TOPLEFT", edge * px, -floor((Hh - Cb) / 2) * px)
        cb:SetSize(Cb * px, Cb * px)
        cb.arrow:SetDown(not collapsed)
        header.name:ClearAllPoints()
        header.name:SetPoint("TOPLEFT", header, "TOPLEFT", (edge + Cb + edge) * px, 0)
        header.name:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -hRight * px, 0)
        header.count:ClearAllPoints()
        header.count:SetPoint("TOPRIGHT", header, "TOPRIGHT", -(pad + xw + K + gap) * px, 0)
        header.count:SetSize(cw * px, Hh * px)
        header.check:ClearAllPoints()
        header.check:SetPoint("TOPRIGHT", header, "TOPRIGHT", -(pad + xw) * px, -floor((Hh - K) / 2) * px)
        header.check:SetSize(K * px, K * px)
        if header.rule then
            header.rule:ClearAllPoints()
            header.rule:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
            header.rule:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
            header.rule:SetHeight(px)
        end
    end
    -- the shadow: the box's rect a little lower, each layer a little wider, in whole pixels
    if X.shadow then
        for i, t in ipairs(X.shadow) do
            local sp, dy = 2 * i, 4
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", box, "TOPLEFT", -sp * px, (sp - dy) * px)
            t:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", sp * px, (-dy - sp) * px)
            t:SetShown(not icons)
        end
    end
    local close = X.close
    close:ClearAllPoints()
    if icons then
        close:SetPoint("TOPLEFT", box, "TOPLEFT", (W + SG) * px, 0)
    else
        close:SetPoint("TOPRIGHT", box, "TOPRIGHT", -(B + edge) * px, -(B + floor((Hh - Cb) / 2)) * px)
    end
    close:SetSize(Cb * px, Cb * px)
    close:Show()
    -- the cog: left of the X on the strip; in the Icons look (no strip) under the X, beside the squares
    local cog = X.cog
    cog:ClearAllPoints()
    if icons then
        cog:SetPoint("TOPLEFT", box, "TOPLEFT", (W + SG) * px, -(Cb + SG) * px)
    else
        cog:SetPoint("TOPRIGHT", box, "TOPRIGHT", -(B + edge + Cb + G2) * px, -(B + floor((Hh - Cb) / 2)) * px)
    end
    cog:SetSize(Cb * px, Cb * px)
    -- the gear fills about half of its picture, so the picture overhangs the button evenly on every side: the strip's
    -- height (a pixel short when the two differ by an odd count), the gear a little taller than the X
    local over = floor((Hh - Cb) / 2)
    cog.art:ClearAllPoints()
    cog.art:SetPoint("TOPLEFT", cog, "TOPLEFT", -over * px, over * px)
    cog.art:SetSize((Cb + 2 * over) * px, (Cb + 2 * over) * px)
    cog:Show()
    -- above the title strip (a button across the whole strip) and the rim, never level with them: the client picks
    -- either of two frames on one level, so the X would lose clicks to the strip; the secure closer above the X
    close:SetFrameLevel((X.rim or header):GetFrameLevel() + 2)
    cog:SetFrameLevel(close:GetFrameLevel())
    if X.sclose and X.sclose:GetParent() == box then X.sclose:SetFrameLevel(close:GetFrameLevel() + 2) end
    PaintHeader(X, list, sum)

    rowsHost:ClearAllPoints()
    if icons then
        rowsHost:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
        rowsHost:SetSize(W * px, H * px)
    else
        rowsHost:SetPoint("TOPLEFT", box, "TOPLEFT", B * px, -(B + Hh + pad) * px)
        rowsHost:SetSize((W - 2 * B) * px, max(1, gridH) * px)
    end
    rowsHost:SetShown(n > 0)

    -- where each entry goes, in pixels from the rows host's top-left: x, y, width, height
    local spot = {}
    for _, bl in ipairs(blocks) do
        if bl.head then spot[bl.head] = { 0, bl.headY, fullW, Rh } end
        for j, i in ipairs(bl.cells) do
            local cx, cy = Cell(j, bl.along, across)
            spot[i] = { cx * (cellW + gx), bl.top + cy * (cellH + gy), cellW, cellH }
        end
    end

    local hide = Opt(X, "done") == "hide"
    local mode = icons and "icons" or "list"
    local soon
    for i = 1, n do
        local s = shown[i]
        local sp = spot[i]
        local b = rows[i] or NewRow(X)
        SetMode(b, mode)
        b.kind, b.r, b.noLines, b.tag = s.kind, s.r, s.noLines, s.tag
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", rowsHost, "TOPLEFT", sp[1] * px, -sp[2] * px)
        b:SetSize(sp[3] * px, sp[4] * px)
        b.name:ClearAllPoints()
        b.count:ClearAllPoints()
        b.check:ClearAllPoints()
        b.icon:ClearAllPoints()
        b.buff:ClearAllPoints()
        b.hname:ClearAllPoints()
        b.hcount:ClearAllPoints()
        b.buff:Hide()
        b.hname:Hide()
        b.hcount:Hide()
        for _, fs in ipairs({ b.name, b.count, b.buff, b.hname, b.hcount }) do Shade(fs, px) end
        if b.rule then
            b.rule:ClearAllPoints()
            b.rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
            b.rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
            b.rule:SetHeight(px)
            b.rule:SetShown(s.kind == "item" and not icons)
        end
        b.edge:SetShown(icons and s.kind ~= "head" and s.kind ~= "tagline")
        if s.kind == "head" or s.kind == "tagline" then
            local c = TagInk(s.tag)
            b.icon:Hide()
            b.name:Hide()
            b.count:Hide()
            b.check:Hide()
            b.hname:SetPoint("TOPLEFT", b, "TOPLEFT", hin * px, 0)
            b.hname:SetSize((s.kind == "head" and hnW or tagW) * px, Rh * px)
            b.hname:SetText(s.kind == "head" and s.tag.name or s.text)
            b.hname:SetTextColor(c[1], c[2], c[3])
            b.hname:Show()
            if s.kind == "head" then
                b.hcount:SetPoint("TOPLEFT", b, "TOPLEFT", (hin + hnW + hgap) * px, 0)
                b.hcount:SetSize(hcW * px, Rh * px)
                b.hcount:SetText(("%d/%d"):format(s.got, s.total))
                b.hcount:Show()
            end
            b:SetAlpha(1)
        elseif s.kind == "item" and icons then
            local r = s.r
            local art = Sq - 2 * B
            b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", B * px, -B * px)
            b.icon:SetSize(art * px, art * px)
            b.icon:Show()
            b.name:Hide()
            -- the count sits in the bottom-right and reaches at most to the square's left edge
            b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -(B + SI) * px, (B + SI) * px)
            b.countRoom = (Sq - B - SI) * px
            b.count:SetSize(b.countRoom, (art - 2 * SI) * px)
            b.artRoom, b.buffRoom = (art - 2 * SI) * px, (art - 2 * SI - SK) * px
            b.count:Show()
            b.check:SetPoint("TOPRIGHT", b, "TOPRIGHT", -(B + SI) * px, -(B + SI) * px)
            b.check:SetSize(SK * px, SK * px)
            if X.kind == "night" and IsBuff(r.line) then
                b.buff:SetPoint("TOPLEFT", b, "TOPLEFT", (B + SI) * px, -(B + SI) * px)
                b.buff:SetSize(b.buffRoom, (art - 2 * SI) * px)
                b.buff:Show()
            end
            local due = PaintRow(X, b, r, not hide)
            if due and (not soon or due < soon) then soon = due end
        elseif s.kind == "item" then
            local r = s.r
            b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", pad * px, -floor((Rh - I) / 2) * px)
            b.icon:SetSize(I * px, I * px)
            b.icon:Show()
            b.name:SetPoint("TOPLEFT", b, "TOPLEFT", (pad + I + gap) * px, 0)
            b.name:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -rowRight * px, 0)
            b.name:Show()
            if bw > 0 and IsBuff(r.line) then
                b.buff:SetPoint("TOPRIGHT", b, "TOPRIGHT", -right * px, 0)
                b.buff:SetSize(bw * px, Rh * px)
                b.buff:Show()
            end
            b.count:SetPoint("TOPRIGHT", b, "TOPRIGHT", -(pad + cx + K + gap) * px, 0)
            b.countRoom = cw * px
            b.count:SetSize(b.countRoom, Rh * px)
            b.count:Show()
            b.check:SetPoint("TOPRIGHT", b, "TOPRIGHT", -(pad + cx) * px, -floor((Rh - K) / 2) * px)
            b.check:SetSize(K * px, K * px)
            local due = PaintRow(X, b, r, not hide)
            if due and (not soon or due < soon) then soon = due end
        else
            b.icon:SetDesaturated(false)
            b.icon:Hide()
            b.count:Hide()
            b.check:Hide()
            b.edge:SetVertexColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
            local inset = icons and B or pad
            b.name:SetPoint("TOPLEFT", b, "TOPLEFT", inset * px, 0)
            b.name:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset * px, 0)
            -- an icon's "more" note is its number only
            b.name:SetText(icons and s.kind == "more" and s.text:match("^%+%d+") or s.text)
            b.name:SetTextColor(INK.dim[1], INK.dim[2], INK.dim[3])
            b.name:Show()
            b:SetAlpha(1)
        end
        b:Show()
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    SyncUse(X, n)
    for i = 1, n do
        local b = rows[i]
        if uw > 0 and b.use and b.kind == "item" then PlaceUse(b, uw, f, px) end
        PaintUse(b)
    end
    Tick(X, soon)

    if not geo.guessed then
        geo.tries = 0
    elseif geo.tries < 3 then
        geo.tries = geo.tries + 1
        C_Timer.After(0, function() if box:IsShown() then T.Layout(X) end end)
    end
end

-- ── the quiet look: one icon while something needs doing ────────────────────
-- What needs doing: Raid night, a row the bags do not cover or whose buff is off; Stock, a row bags and bank do not
-- cover.
local function Needs(X)
    local out = {}
    local lines = {}
    for _, g in ipairs(Groups(NS.Core.Rows(NS.Core.Active()))) do
        for _, r in ipairs(g.rows) do lines[#lines + 1] = r end
    end
    for _, r in ipairs(lines) do
        local have, _, _, unsure, st = RowState(X, r)
        local short = (X.kind == "stock" and not r.covered) or (X.kind == "night" and not r.inBags)
        if short or st == "off" then
            out[#out + 1] = { r = r, have = have, short = short, off = st == "off", unsure = unsure }
        end
    end
    return out
end
T.Needs = function(kind) return Needs(boxes[kind]) end

local function NeedLine(X, n)
    local name = NS.Core.Name(n.r.line)
    if not n.short then return ("%s: not on you"):format(name) end
    local s = ("%s: %d/%d"):format(name, n.have, n.r.need)
    if n.unsure then s = s .. ", the bank not counted" end
    if n.off then s = s .. ", not on you" end
    return s
end

local function IconEnter(self)
    local X = self.X
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local list = NS.Core.Active()
    GameTooltip:AddLine(X.label .. ": " .. (list and list.name or "no list"), 1, 1, 1)
    local needs = Needs(X)
    for i, n in ipairs(needs) do
        if i > L.tipLines then
            GameTooltip:AddLine(("+%d more"):format(#needs - L.tipLines), 0.75, 0.82, 0.92)
            break
        end
        GameTooltip:AddLine(NeedLine(X, n), 1, 1, 1)
    end
    if not Opt(X, "lock") then GameTooltip:AddLine("Drag to move.", 0.75, 0.82, 0.92) end
    GameTooltip:Show()
end

local function BuildIcon(X)
    local q = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    q.X = X
    q:SetFrameStrata("MEDIUM")
    q:SetMovable(true)
    q:SetSize(L.quiet, L.quiet)
    q:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    AT.Skin(q, INK.bg, INK.edge)
    q:RegisterForClicks("LeftButtonUp")
    q:RegisterForDrag("LeftButton")
    q.art = q:CreateTexture(nil, "ARTWORK")
    q.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    q.count = q:CreateFontString(nil, "OVERLAY")
    q.count:SetFont(AT.FONT, 12, "OUTLINE")
    q.count:SetJustifyH("RIGHT")
    q.count:SetJustifyV("BOTTOM")
    q.count:SetTextColor(INK.overArt[1], INK.overArt[2], INK.overArt[3])
    q:SetScript("OnDragStart", function(_, button)
        if Opt(X, "lock") then return end
        X.dragging = true
        AT.StartDrag(q, button)
    end)
    q:SetScript("OnDragStop", function()
        if not X.dragging then return end
        X.dragging, X.dragEnd = false, GetTime()
        AT.StopDrag(q)
        SavePos(X, q)
        T.PlaceIcon(X)
    end)
    q:SetScript("OnEnter", IconEnter)
    q:SetScript("OnLeave", function() GameTooltip:Hide() end)
    q:Hide()
    X.quiet = q
    X.igeo = {}
end

-- the icon in whole pixels: its edge, the art inside it, the count in the art's bottom-right
local function LayoutIcon(X, needs)
    local q, geo = X.quiet, X.igeo
    local scale = ValidScale(Opt(X, "scale"))
    local f = Factor(scale)
    local px = 1 / f
    local B = (math.abs(f - floor(f + 0.5)) < 0.01) and 1 or 2
    local S, cin = P(L.quiet, f), P(L.countIn, f)
    geo.W, geo.H, geo.f, geo.B, geo.scale = S, S, f, B, scale
    q:SetScale(scale)
    q:SetSize(S * px, S * px)
    local e = q._atEdges
    e.top:SetHeight(B * px); e.bottom:SetHeight(B * px)
    e.left:SetWidth(B * px); e.right:SetWidth(B * px)
    q.art:ClearAllPoints()
    q.art:SetPoint("TOPLEFT", q, "TOPLEFT", B * px, -B * px)
    q.art:SetSize((S - 2 * B) * px, (S - 2 * B) * px)
    q.art:SetTexture(NS.Core.Icon(needs[1].r.line))
    q.count:ClearAllPoints()
    q.count:SetPoint("TOPLEFT", q, "TOPLEFT", B * px, -B * px)
    q.count:SetSize((S - 2 * B - cin) * px, (S - 2 * B - cin) * px)
    q.count:SetText(tostring(#needs))
end
-- ── placing ─────────────────────────────────────────────────────────────────
local function HasSpot(X)
    local db = Settings(X)
    return db and db.x and db.y and true or false
end

-- The most a box can cover, in UI units, from its settings alone: every line it can show, at its widest.
local function Extent(X)
    local n, per = L.maxRows, Per(X)
    local along = (per > 0 and per < n) and per or n
    local lines = ceil(n / along)
    local cw, ch, g = L.maxW, L.rowH, L.rowGap
    if IconsOnly(X) then cw, ch, g = L.cell, L.cell, L.cellGap end
    local cols, downs = lines, along
    if Across(X) then cols, downs = along, lines end
    local w, h = cols * cw + (cols - 1) * g, downs * ch + (downs - 1) * g
    -- a heading for each tag, and the tag's line in a list
    local heads = #(NS.Core.TAGS or {})
    if IconsOnly(X) then
        h = h + heads * (L.rowH + L.cellGap)
        if heads > 0 then w = max(w, L.headW) end
    else
        h = h + (heads + 1) * (L.rowH + L.rowGap) + L.hdrH + 2 * L.pad + 4
    end
    local s = ValidScale(Opt(X, "scale"))
    return w * s, h * s
end
T.Extent = function(kind) return Extent(boxes[kind]) end

-- The first spots, in UI units from the screen's bottom-left: the Raid night box near the right edge, Stock to its
-- left, or under it when the screen has no room there. Each leaves room for the most its box can cover, so neither
-- ever covers the other.
local function FirstSpot(X)
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    local nw, nh = Extent(boxes.night)
    local nightLeft, top = uw - L.edgeGap - nw, uh * 0.7
    if X.kind == "night" then return nightLeft, top end
    local sw = Extent(X)
    local left = nightLeft - L.spotGap - sw
    if left >= 0 then return left, top end
    return max(0, uw - L.edgeGap - sw), top - nh - L.spotGap
end

-- A frame's top-left from the saved spot, on the theme's biased grid and on the screen. Dragging and its release
-- place through the same grid, so a release moves nothing.
local function PlaceFrame(X, frame, geo)
    local db = Settings(X)
    local scale, f = geo.scale or 1, geo.f or Factor(1)
    local px = 1 / f
    local x, y = db and db.x, db and db.y
    if not (x and y) then x, y = FirstSpot(X) end
    local bias = AT.GRID_BIAS
    local nl = floor(x / scale * f - bias + 0.5)
    local nt = floor(y / scale * f - bias + 0.5)
    local sw, sh = GetPhysicalScreenSize()
    if sw and sh and sw > 0 and sh > 0 then
        nl = max(0, min(nl, sw - (geo.W or 0)))
        nt = min(sh, max(nt, geo.H or 0))
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (nl + bias) * px, (nt + bias) * px)
end

function T.Place(X)
    if not X.frame or Frozen(X) then return end
    PlaceFrame(X, X.frame, X.geo)
end

function T.PlaceIcon(X)
    if not X.quiet then return end
    PlaceFrame(X, X.quiet, X.igeo)
end

-- The quiet look: the icon while something needs doing, nothing on screen while all is well. It is placed on every
-- pass (the same spot gives the same pixels), never while it is being dragged.
local function UpdateIcon(X)
    local needs = Needs(X)
    if #needs == 0 then
        if X.quiet then X.quiet:Hide() end
        return
    end
    if not X.quiet then BuildIcon(X) end
    LayoutIcon(X, needs)
    if not X.dragging then T.PlaceIcon(X) end
    X.quiet:Show()
end

-- follow: a setting changed, and a box still on its first spot follows the other box's scale
local function UpdateBox(X, follow)
    if not Settings(X) then return end
    if Frozen(X) then
        -- item buttons in combat: the same box, its words and colours only, until the fight ends
        T.Layout(X)
        return
    end
    local raw = T.Wanted(X.kind)
    -- the X holds the box off until its conditions next turn on
    if raw and not X.lastRaw then X.dismissed = false end
    X.lastRaw = raw
    local wanted = raw and not X.dismissed
    if not wanted or Quiet(X) then
        if X.frame then
            X.frame:Hide()
            -- the full box off screen gives its item buttons back, so a fight never finds it guarded
            if X.armed then SyncUse(X, 0) end
        end
        if wanted then UpdateIcon(X) elseif X.quiet then X.quiet:Hide() end
        return
    end
    if X.quiet then X.quiet:Hide() end
    local fresh = not X.frame
    if fresh then Build(X) end
    local was = X.geo.f
    -- back on screen: the spot may have moved meanwhile (the quiet icon dragged); the same spot moves nothing
    local back = not X.frame:IsShown()
    T.Layout(X)
    -- a new scale or screen moves the pixel grid under the saved spot
    if fresh or back or X.placeDue or X.geo.f ~= was or (follow and not HasSpot(X)) then
        X.placeDue = false
        T.Place(X)
    end
    X.frame:Show()
end

function T.Update(follow)
    UpdateBox(boxes.night, follow)
    UpdateBox(boxes.stock, follow)
end

local function PlaceAll()
    boxes.night.placeDue, boxes.stock.placeDue = true, true
end

-- Places both boxes again from their saved spots and redraws them. Safe at any time; the boxes set themselves up
-- at "loaded" and never wait for a login event, so a copy loaded after login works the same.
function T.Refresh()
    PlaceAll()
    T.Update()
end

local WATCH = { loaded = true, bags = true, bank = true, list = true, night = true, items = true, active = true,
    tracker = true, buffs = true, tag = true }
NS.OnChange(function(what)
    if not WATCH[what] then return end
    if what == "loaded" then PlaceAll() end
    -- a pull window's length may have changed
    if what == "tracker" then ArmEdge() end
    T.Update(what == "tracker")
end)

-- a countdown of this many seconds from now; none left ends one that runs
local function Countdown(left)
    local s = Seconds(left, COUNT_FALLBACK, COUNT_MAX)
    if s > 0 then
        W.countUntil = GetTime() + s
    elseif Counting() then
        W.countUntil = GetTime()
    end
end
local function EndReady() if ReadyUp() then W.readyUntil = GetTime() end end
local function EndCount() if Counting() then W.countUntil = GetTime() end end

-- The conditions' own events, the game's ready check and pull countdown (both payloads may read secret while chat
-- is locked down: then the fallback lengths).
local COND_EVENT = {
    READY_CHECK = function(_, left)
        local s = (Plain(left) and type(left) == "number") and min(max(left, 0) + 1, READY_MAX) or READY_FALLBACK
        W.readyUntil = GetTime() + s
    end,
    READY_CHECK_FINISHED = EndReady,
    GROUP_LEFT = EndReady,
    START_PLAYER_COUNTDOWN = function(_, left) Countdown(left) end,
    CANCEL_PLAYER_COUNTDOWN = EndCount,
    START_TIMER = function(kind, left)
        if Plain(kind) and kind == PLAYER_COUNTDOWN then Countdown(left) end
    end,
    STOP_TIMER_OF_TYPE = function(kind)
        if Plain(kind) and kind == PLAYER_COUNTDOWN then EndCount() end
    end,
}
-- these move the pixel grid under the saved spots
local REPLACE = { PLAYER_ENTERING_WORLD = true, UI_SCALE_CHANGED = true, DISPLAY_SIZE_CHANGED = true }

local ev = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_UPDATE_RESTING",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "READY_CHECK",
    "READY_CHECK_FINISHED", "GROUP_LEFT", "START_PLAYER_COUNTDOWN", "CANCEL_PLAYER_COUNTDOWN", "START_TIMER",
    "STOP_TIMER_OF_TYPE" }) do
    ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event, ...)
    local cond = COND_EVENT[event]
    if cond then
        cond(...)
        ArmEdge()
        T.Update()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        W.combat = true
        -- a box with item buttons being dragged as a fight starts is set down while it still may move
        for _, X in pairs(boxes) do
            if X.armed and X.dragging and not Locked() then
                X.dragging, X.dragEnd = false, GetTime()
                AT.StopDrag(X.frame)
                SavePos(X)
                T.Place(X)
            end
        end
        -- the game guards nothing until this event is over: a box shown or hidden for the fight changes now
        T.Update()
        return
    end
    -- the end of a fight: everything that waited (places, sizes, rows, item buttons, conditions) lands now
    if event == "PLAYER_REGEN_ENABLED" then W.combat = false end
    if REPLACE[event] then PlaceAll() end
    T.Update()
end)
-- a saved UIParent scale set by another addon fires no event
hooksecurefunc(UIParent, "SetScale", function()
    PlaceAll()
    T.Update()
end)

-- ── options ─────────────────────────────────────────────────────────────────
local ANY = { value = "any", text = "Any" }
local DONE_ITEMS = { { value = "dim", text = "Dimmed" }, { value = "hide", text = "Hidden" } }
local LOOK_ITEMS = { { value = "full", text = "Full box" }, { value = "icon", text = "Icon when needed" } }
local LAYOUT_ITEMS = { { value = "list", text = "List" }, { value = "icons", text = "Icons only" } }
local DIR_ITEMS = { { value = "down", text = "Down" }, { value = "across", text = "Across" } }
local PER_ITEMS = { { value = 0, text = "All" } }
for _, v in ipairs(PERS) do
    if v > 0 then PER_ITEMS[#PER_ITEMS + 1] = { value = v, text = tostring(v) } end
end
local BOX_ITEMS = { { value = "night", text = "Raid night" }, { value = "stock", text = "Stock" } }
local SCALE_ITEMS = {}
for i, s in ipairs(SCALES) do SCALE_ITEMS[i] = { value = s, text = ("%d%%"):format(floor(s * 100 + 0.5)) } end
-- the conditions, in their order on the page: label, choices, tooltip (none where the choices say it all)
local COND_ROWS = {
    { key = "group", label = "Group", items = { ANY, { value = "solo", text = "Solo" },
        { value = "group", text = "In a group" }, { value = "raid", text = "In a raid group" } },
        tip = "In a group counts a raid group too." },
    { key = "inst", label = "Instance", items = { ANY, { value = "raid", text = "Raid" },
        { value = "dungeon", text = "Dungeon" }, { value = "either", text = "Raid or dungeon" },
        { value = "none", text = "Not in an instance" } } },
    { key = "rest", label = "Resting", items = { ANY, { value = "yes", text = "Resting" },
        { value = "no", text = "Not resting" } }, tip = "Resting: in a town or an inn." },
    { key = "combat", label = "Combat", items = { ANY, { value = "yes", text = "In combat" },
        { value = "no", text = "Out of combat" } } },
    { key = "ready", label = "Ready check", items = { ANY, { value = "yes", text = "Up" },
        { value = "no", text = "Not up" } } },
    { key = "count", label = "Pull countdown", items = { ANY, { value = "yes", text = "Running" },
        { value = "no", text = "Not running" } }, tip = "The game's own pull countdown." },
    { key = "near", label = "Near a pull", items = { ANY, { value = "during", text = "While one runs" },
        { value = 15, text = "Until 15 s after" }, { value = 30, text = "Until 30 s after" },
        { value = 60, text = "Until 1 min after" }, { value = 120, text = "Until 2 min after" } },
        tip = "A ready check or pull countdown: while it runs, or until this long after it ends. Shows the box right "
            .. "before a pull." },
}
local LOOK_TIP = "Icon when needed: one small icon, only while something needs doing. Nothing on screen when all "
    .. "is well."
local LAYOUT_TIP = "Icons only: each item's picture with its count and check on it, no names and no title strip."
local PER_TIP = "How many go in a line before the next line starts."
local USE_TIP = "Use on each item you carry; a click anywhere on the line works (oils: right-click for the off hand). "
    .. "In a fight the box holds still."
local TIPS = {
    night = { show = "A small box on screen: are the night's items in your bags. Shows while every condition on the "
        .. "right holds.", done = "Dimmed: a packed line fades while its buff is on you. Hidden: what your bags cover leaves the "
        .. "box, unless its buff is off." },
    stock = { show = "A small box on screen: do your bags and bank hold the night's items. Shows while every "
        .. "condition on the right holds.", done = "Items your bags and bank already cover for the night: faded, or "
        .. "off the box." },
}

local function Owner(f)
    while f and f:GetParent() and f:GetParent() ~= UIParent do f = f:GetParent() end
    return f
end

function T.ResetPosition(kind)
    local X = boxes[kind or "night"]
    local db = Settings(X)
    if not db then return end
    db.x, db.y = nil, nil
    X.placeDue = true
    NS.Changed("tracker")
end

-- A condition's value for the options: "any" when it decides nothing.
function T.GetWhen(kind, key)
    local c = When(boxes[kind])
    local v = c and c[key]
    if v == nil then return "any" end
    return v
end

-- Sets one condition ("any" clears it); saves and applies.
function T.SetWhen(kind, key, v)
    local X = boxes[kind]
    local t = X and TEST[key] and Settings(X)
    if not t then return nil end
    if type(t.when) ~= "table" then t.when = {} end
    if v == "any" then v = nil end
    t.when[key] = v
    NS.Changed("tracker")
    return true
end

-- Show a box: kind "night" / "stock", mode "off" / "always" / "group" / "raid" (Show on, and the Group condition;
-- Always clears it). Saves and applies; nil for a kind or mode it does not know, or before the saved data is ready.
local MODES = { off = true, always = true, group = true, raid = true }
function T.SetShow(kind, mode)
    local X = boxes[kind]
    local t = X and MODES[mode] and Settings(X)
    if not t then return nil end
    X.dismissed = false
    if mode == "off" then
        t.show = "off"
    else
        t.show = "always"
        if type(t.when) ~= "table" then t.when = {} end
        t.when.group = mode ~= "always" and mode or nil
    end
    NS.Changed("tracker")
    return true
end

-- which box the Tracker page sets up
T.edit = "night"

-- One box's two sections side by side: how it looks on the left, when it shows on the right. Only the box picked
-- at the top of the page shows them.
local function BoxOptions(page, owner, X)
    local function mine() return T.edit == X.kind end
    local function shown() return Opt(X, "show") == "always" end
    local function full() return shown() and not Quiet(X) end
    local function grid() return full() and not (Opt(X, "layout") == "list" and Opt(X, "dir") == "down") end
    local function relayout() AT.LayoutPage(page) end
    -- a new layout or look takes the same spot; the edges of the screen may hold it differently
    local function Moved(k) return function(v)
        X.placeDue = true
        SetOpt(X, k, v)
    end end
    local o = {}
    AT.Section(page, X.label .. " box", { side = "L", visibleFn = mine })
    o.show = AT.RowToggle(page, "Show", function() return shown() and not X.dismissed end,
        function(v)
            if v then X.dismissed = false end
            SetOpt(X, "show", v and "always" or "off")
        end, nil, TIPS[X.kind].show)
    o.look = AT.RowDropdown(page, owner, "Look", function() return Opt(X, "look") end, Moved("look"),
        function() return LOOK_ITEMS end, shown, relayout)
    AT.Tooltip(o.look._colCtrl, "Look", LOOK_TIP)
    o.layout = AT.RowDropdown(page, owner, "Layout", function() return Opt(X, "layout") end, Moved("layout"),
        function() return LAYOUT_ITEMS end, full, relayout)
    AT.Tooltip(o.layout._colCtrl, "Layout", LAYOUT_TIP)
    o.dir = AT.RowDropdown(page, owner, "Direction", function() return Opt(X, "dir") end, Moved("dir"),
        function() return DIR_ITEMS end, full, relayout)
    o.per = AT.RowDropdown(page, owner, "Per line", function() return Per(X) end, Moved("per"),
        function() return PER_ITEMS end, grid, relayout)
    AT.Tooltip(o.per._colCtrl, "Per line", PER_TIP)
    if X.kind == "night" then
        o.use = AT.RowToggle(page, "Click to use", function() return Opt(X, "use") end,
            function(v) SetOpt(X, "use", v and true or false) end, full, USE_TIP)
    end
    o.lock = AT.RowToggle(page, "Lock", function() return Opt(X, "lock") end,
        function(v) SetOpt(X, "lock", v and true or false) end, shown, "Stops the box moving when you drag it.")
    o.scale = AT.RowDropdown(page, owner, "Scale", function() return ValidScale(Opt(X, "scale")) end,
        function(v) SetOpt(X, "scale", v) end, function() return SCALE_ITEMS end, shown, relayout)
    o.done = AT.RowDropdown(page, owner, "Done items", function() return Opt(X, "done") end,
        function(v) SetOpt(X, "done", v) end, function() return DONE_ITEMS end, full, relayout)
    AT.Tooltip(o.done._colCtrl, "Done items", TIPS[X.kind].done)
    o.reset = AT.RowButton(page, "Reset", function() T.ResetPosition(X.kind) end, shown, 80, "Position", true)

    AT.Section(page, X.label .. ": show when", { side = "R", visibleFn = mine })
    o.when = {}
    for _, c in ipairs(COND_ROWS) do
        local row = AT.RowDropdown(page, owner, c.label, function() return T.GetWhen(X.kind, c.key) end,
            function(v) T.SetWhen(X.kind, c.key, v) end, function() return c.items end, shown, relayout)
        if c.tip then AT.Tooltip(row._colCtrl, c.label, c.tip) end
        o.when[c.key] = row
    end
    return o
end

-- The Tracker page: a picker for the box to set up, then that box's look and its conditions side by side.
function T.BuildOptions(page)
    local owner = Owner(page)
    AT.Section(page, "On-screen boxes")
    local pick = AT.RowDropdown(page, owner, "Box", function() return T.edit end, function(v) T.edit = v end,
        function() return BOX_ITEMS end, nil, function() AT.LayoutPage(page) end)
    T.optionRows = {
        pick = pick,
        night = BoxOptions(page, owner, boxes.night),
        stock = BoxOptions(page, owner, boxes.stock),
    }
    return T.optionRows
end
