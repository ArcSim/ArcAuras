-- AD_MySoundsOptions: My sounds in the options: the Settings section (a row per sound: Remove, name, file, Play; + Add sound), the add box that + Add new sound... opens under any sound dropdown, and Add it for a stored sound this PC lacks.
-- AD_Options and the sound rows of the other option files call in behind nil checks: Options.MySounds.SettingsRows, Hook, WarnRow and AddIt.
local ADDON, NS = ...
local Options = NS.Options
if not Options then return end
local AT = NS.AT
local COL = AT.COL
local Tr = AT.Tr

local MSO = {}
Options.MySounds = MSO

-- the board's sizes in panel units (its px / 1.17)
MSO.RM_W, MSO.NAME_W, MSO.FILE_W, MSO.PLAY_W, MSO.GAP = 19, 154, 205, 52, 7
MSO.ROW_H, MSO.CAP_H, MSO.MISS_H, MSO.ADD_H, MSO.EMPTY_H = 27, 19, 20, 32, 24
MSO.LIST_W = MSO.RM_W + MSO.NAME_W + MSO.FILE_W + MSO.PLAY_W + 3 * MSO.GAP
MSO.FOOT_H = 21
MSO.BOX_PAD = 9
MSO.BOX_W = 2 * MSO.BOX_PAD + MSO.NAME_W + MSO.FILE_W + MSO.PLAY_W + 2 * MSO.GAP + 62
-- the board's amber for a sound that cannot play here
MSO.AMBER = { 0.949, 0.757, 0.306 }
MSO.PLAY_SECS = 2
MSO.PENDING = "\001pending"

local function MS() return NS.MySounds end
local function S() return NS.Sounds end

local function Trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function MSO.MissText(file)
    return Tr("Not found. Put %s in Interface\\ArcAurasSounds and restart the game (not /reload)."):format(file or "")
end

-- What a stored name needs said under its row: "absent" (no list here has
-- it: Add it), "missing" (one of My sounds whose last Play found no file),
-- else nil. A pure read: the search calls it.
function MSO.WarnOf(name)
    if type(name) ~= "string" or name == "" then return nil end
    local Snd, M = S(), MS()
    if Snd and Snd.Known and not Snd.Known(name) then return "absent" end
    if M and M.Find(name) and M.missing[name] then return "missing" end
    return nil
end

-- the Play state shared by every row and the box: one clip at a time
MSO.playing = nil
local function Relay(pg)
    if pg then AT.LayoutPage(pg) end
    if MSO.box and MSO.box:IsShown() and MSO.box._sync then MSO.box._sync() end
end
function MSO.Play(key, path, pg)
    local Snd = S()
    if not Snd then return false end
    if MSO.playing == key then
        Snd.StopPreview()
        MSO.playing = nil
        Relay(pg)
        return true
    end
    local ok = Snd.PreviewFile(path, "Master") == true
    MSO.playing = ok and key or nil
    if ok and C_Timer then
        C_Timer.After(MSO.PLAY_SECS, function()
            if MSO.playing == key then
                MSO.playing = nil
                Relay(pg)
            end
        end)
    end
    Relay(pg)
    return ok
end

local function Box(parent, w)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(w, 20)
    AT.Skin(box, COL.well, COL.line)
    box:SetFont(AT.FONT, 12, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetTextColor(COL.ink[1], COL.ink[2], COL.ink[3])
    box:SetAutoFocus(false)
    box.hint = box:CreateFontString(nil, "OVERLAY")
    box.hint:SetFont(AT.FONT, 12, "")
    box.hint:SetPoint("LEFT", 6, 0)
    box.hint:SetPoint("RIGHT", -6, 0)
    box.hint:SetJustifyH("LEFT")
    box.hint:SetWordWrap(false)
    box.hint:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    function box:SetHint(text)
        self.hint:SetText(text or "")
        self.hint:SetShown((self:GetText() or "") == "")
    end
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(COL.focus[1], COL.focus[2], COL.focus[3], 1)
    end)
    box:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

local function Caps(parent, text, x)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(AT.FONT, 9, "")
    fs:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    fs:SetPoint("BOTTOMLEFT", x, 2)
    fs:SetText(Tr(text))
    return fs
end

local function Mark(parent)
    local m = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    m:SetSize(12, 12)
    AT.Skin(m, { 0.165, 0.141, 0.086 }, { 0.478, 0.388, 0.192 })
    m.t = m:CreateFontString(nil, "OVERLAY")
    m.t:SetFont(AT.FONT, 9, "")
    m.t:SetPoint("CENTER", 0, 0)
    m.t:SetText("!")
    m.t:SetTextColor(MSO.AMBER[1], MSO.AMBER[2], MSO.AMBER[3])
    return m
end

-- the box pieces, shared with the Custom... path box (UI\AD_CustomSound.lua)
MSO.Box, MSO.Caps, MSO.Mark = Box, Caps, Mark

-- Settings > My sounds

function MSO.SettingsRows(pg, owner)
    local M = MS()
    if not M then return end
    AT.Section(pg, "My sounds")
    -- one unsaved row: + Add sound shows it, a good name saves it
    local function List() return M.List() end
    local function Count() return #List() + (MSO.pending and 1 or 0) end
    local function Entry(i)
        local list = List()
        if list[i] then return list[i], false end
        if MSO.pending and i == #list + 1 then return MSO.pending, true end
    end
    local function FileOf(e)
        return M.FileFor(e.name, e.file) or ""
    end

    local cap = AT.AddRow(pg, MSO.CAP_H, function() return Count() > 0 end)
    Caps(cap, "NAME", 10 + MSO.RM_W + MSO.GAP)
    Caps(cap, "FILE IN INTERFACE\\ARCAURASSOUNDS", 10 + MSO.RM_W + MSO.NAME_W + 2 * MSO.GAP)

    local empty = AT.AddRow(pg, MSO.EMPTY_H, function() return Count() == 0 end)
    local ew = empty:CreateFontString(nil, "OVERLAY")
    ew:SetFont(AT.FONT, 11, "")
    ew:SetPoint("LEFT", 10, 0)
    ew:SetTextColor(COL.faint[1], COL.faint[2], COL.faint[3])
    ew:SetText(Tr("No sounds of your own yet."))

    MSO.rows = {}
    for i = 1, M.MAX + 1 do
        local row = AT.AddRow(pg, MSO.ROW_H, function() return i <= Count() end)
        local rm = AT.MakeDangerButton(row, "x", MSO.RM_W)
        rm:SetSize(MSO.RM_W, MSO.RM_W)
        rm:SetPoint("LEFT", 10, 0)
        local name = Box(row, MSO.NAME_W)
        name:SetPoint("LEFT", rm, "RIGHT", MSO.GAP, 0)
        local file = Box(row, MSO.FILE_W)
        file:SetPoint("LEFT", name, "RIGHT", MSO.GAP, 0)
        local play = AT.MakeSmallButton(row, "Play", MSO.PLAY_W)
        play:SetPoint("LEFT", file, "RIGHT", MSO.GAP, 0)
        local playing = row:CreateFontString(nil, "OVERLAY")
        playing:SetFont(AT.FONT, 11, "")
        playing:SetPoint("LEFT", play, "RIGHT", 8, 0)
        playing:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
        playing:SetText(Tr("Playing"))
        local function Key(e, pend) return pend and MSO.PENDING or e.name end
        local function Save(which, text)
            local e, pend = Entry(i)
            if not e then return end
            if pend then
                e[which] = text
                if M.CleanName(e.name) then
                    local n = M.Add(e.name, e.file)
                    if n then
                        if MSO.pendingMissing then M.missing[n] = true end
                        MSO.pending, MSO.pendingMissing = nil, nil
                    end
                end
            elseif which == "name" then
                M.Set(i, text, nil)
            else
                M.Set(i, nil, text)
            end
            AT.LayoutPage(pg)
        end
        name:SetScript("OnEditFocusLost", function(self)
            self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
            Save("name", self:GetText() or "")
        end)
        file:SetScript("OnEditFocusLost", function(self)
            self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
            Save("file", self:GetText() or "")
        end)
        name:SetScript("OnTabPressed", function() file:SetFocus() end)
        name:SetScript("OnEscapePressed", function(self) self._revert = true self:ClearFocus() end)
        file:SetScript("OnEscapePressed", function(self) self._revert = true self:ClearFocus() end)
        -- the unsaved row keeps what is typed, so a re-lay never wipes it
        name:HookScript("OnTextChanged", function(self, user)
            if not user then return end
            local e, pend = Entry(i)
            if pend then e.name = self:GetText() or "" end
            file:SetHint(Trim(self:GetText()) ~= "" and (Trim(self:GetText()) .. ".ogg") or "file.ogg")
        end)
        file:HookScript("OnTextChanged", function(self, user)
            if not user then return end
            local e, pend = Entry(i)
            if pend then e.file = self:GetText() or "" end
        end)
        rm:SetScript("OnClick", function()
            AT.CloseDropdown()
            local e, pend = Entry(i)
            if not e then return end
            if MSO.playing == Key(e, pend) then MSO.Play(Key(e, pend), nil, pg) end
            if pend then MSO.pending, MSO.pendingMissing = nil, nil else M.Remove(i) end
            AT.LayoutPage(pg)
        end)
        AT.Tooltip(rm, "Remove", "Takes this sound off the list. The file stays in the folder.")
        play:SetScript("OnClick", function()
            AT.CloseDropdown()
            local e, pend = Entry(i)
            if not e then return end
            local f = FileOf(e)
            local key = Key(e, pend)
            local ok = f ~= "" and MSO.Play(key, M.FOLDER .. f, pg)
            if MSO.playing ~= key then
                if pend then MSO.pendingMissing = not ok or nil
                else M.missing[e.name] = (not ok) or nil end
            end
            AT.LayoutPage(pg)
        end)
        AT.Tooltip(play, "Play", "Hear the file once. A new file needs a game restart before it plays.")
        row._sync = function()
            local e, pend = Entry(i)
            if not e then return end
            if not name:HasFocus() then AT.BoxText(name, e.name or "") end
            if not file:HasFocus() then AT.BoxText(file, e.file or "") end
            local n = Trim(e.name)
            name:SetHint(Tr("Name"))
            file:SetHint(n ~= "" and (n .. ".ogg") or "file.ogg")
            local miss = (pend and MSO.pendingMissing) or (not pend and M.missing[e.name])
            local edge = miss and MSO.AMBER or COL.line
            if not file:HasFocus() then file:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1) end
            local on = MSO.playing == Key(e, pend)
            play:SetLabel(on and "Stop" or "Play", MSO.PLAY_W)
            playing:SetShown(on)
        end
        row._name, row._file, row._play = name, file, play
        MSO.rows[i] = row

        local mr = AT.AddRow(pg, MSO.MISS_H, function()
            local e, pend = Entry(i)
            if not e then return false end
            if pend then return MSO.pendingMissing == true end
            return M.missing[e.name] == true
        end)
        local mk = Mark(mr)
        mk:SetPoint("LEFT", 10 + MSO.RM_W + MSO.GAP, 0)
        local mt = mr:CreateFontString(nil, "OVERLAY")
        mt:SetFont(AT.FONT, 11, "")
        mt:SetPoint("LEFT", mk, "RIGHT", 6, 0)
        mt:SetTextColor(MSO.AMBER[1], MSO.AMBER[2], MSO.AMBER[3])
        mr._sync = function()
            local e = Entry(i)
            if e then mt:SetText(MSO.MissText(FileOf(e))) end
        end
        mr._line = mt
    end

    local add = AT.AddRow(pg, MSO.ADD_H)
    local ab = AT.MakeGoButton(add, "+ Add sound", 96)
    ab:SetPoint("RIGHT", add, "LEFT", 10 + MSO.LIST_W, 0)
    ab:SetScript("OnClick", function()
        AT.CloseDropdown()
        if MSO.pending or #List() >= M.MAX then
            local r = MSO.rows[Count()]
            if r and MSO.pending then r._name:SetFocus() end
            return
        end
        MSO.pending, MSO.pendingMissing = { name = "", file = "" }, nil
        AT.LayoutPage(pg)
        local r = MSO.rows[Count()]
        if r then r._name:SetFocus() end
    end)
    AT.Tooltip(ab, "+ Add sound", "A name and a file of yours. Every sound list shows it.")
    -- the search finds the row by the button's words
    add.button = ab
    add._sync = function() AT.PaintGo(ab, #List() < M.MAX) end
    MSO.page = pg
end

-- + Add new sound... in a sound dropdown, and the box it opens

-- dd: an AT dropdown of sounds; get / set: its row's value. Adds the list's
-- last row; the box saves into My sounds and picks the new name with set.
function MSO.Hook(dd, get, set, owner)
    if not dd or dd._adMySounds then return end
    dd._adMySounds = { get = get, set = set, owner = owner }
    dd:HookScript("OnClick", function(self) MSO.Foot(self) end)
    dd:HookScript("OnHide", function(self)
        if MSO.box and MSO.box._dd == self then MSO.CloseBox() end
        if Options.CustomSound then Options.CustomSound.Close(self) end
    end)
end

-- One row under the theme's open list: a line above it, a green word.
local function FootRow(list, y, text, onClick)
    local f = CreateFrame("Button", nil, list)
    f:SetHeight(MSO.FOOT_H - 1)
    f:SetPoint("BOTTOMLEFT", 1, y)
    f:SetPoint("BOTTOMRIGHT", -1, y)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetTexture(AT.WHITE)
    line:SetVertexColor(COL.line2[1], COL.line2[2], COL.line2[3], 1)
    line:SetPoint("TOPLEFT", 0, 1)
    line:SetPoint("TOPRIGHT", 0, 1)
    line:SetHeight(1)
    f:SetHighlightTexture(AT.WHITE)
    f:GetHighlightTexture():SetVertexColor(COL.go[1], COL.go[2], COL.go[3], 0.8)
    f.t = f:CreateFontString(nil, "OVERLAY")
    f.t:SetFont(AT.FONT, 11, "")
    f.t:SetPoint("LEFT", 8, 0)
    f.t:SetTextColor(COL.goEdge[1], COL.goEdge[2], COL.goEdge[3])
    f.t:SetText(Tr(text))
    f:SetScript("OnClick", onClick)
    return f
end

-- The rows that end every sound list: + Add new sound..., then Custom...
-- (a path to a file already on the PC) where UI\AD_CustomSound.lua is loaded.
function MSO.Foot(dd)
    local list = AT.openDropdown
    if not (list and list._owner == dd and dd._adMySounds) or list._adFoot then return end
    local CS = Options.CustomSound
    local rows = CS and 2 or 1
    list:SetHeight(list:GetHeight() + MSO.FOOT_H * rows)
    local y = 1 + (rows - 1) * MSO.FOOT_H
    list._adFoot = FootRow(list, y, "+ Add new sound...", function()
        AT.CloseDropdown()
        MSO.OpenBox(dd)
    end)
    if CS then
        list._adCustom = FootRow(list, 1, "Custom...", function()
            AT.CloseDropdown()
            CS.OpenBox(dd)
        end)
    end
    return list._adFoot
end

local function MakeBox(owner)
    local b = CreateFrame("Frame", nil, owner, "BackdropTemplate")
    AT.Skin(b, COL.bg, COL.line2)
    b:SetWidth(MSO.BOX_W)
    b:EnableMouse(true)
    local P = MSO.BOX_PAD
    local c1 = Caps(b, "NAME", P)
    c1:ClearAllPoints()
    c1:SetPoint("TOPLEFT", P, -6)
    local c2 = Caps(b, "FILE IN INTERFACE\\ARCAURASSOUNDS", P)
    c2:ClearAllPoints()
    c2:SetPoint("TOPLEFT", P + MSO.NAME_W + MSO.GAP, -6)
    b.name = Box(b, MSO.NAME_W)
    b.name:SetPoint("TOPLEFT", P, -19)
    b.file = Box(b, MSO.FILE_W)
    b.file:SetPoint("LEFT", b.name, "RIGHT", MSO.GAP, 0)
    b.play = AT.MakeSmallButton(b, "Play", MSO.PLAY_W)
    b.play:SetPoint("LEFT", b.file, "RIGHT", MSO.GAP, 0)
    b.playing = b:CreateFontString(nil, "OVERLAY")
    b.playing:SetFont(AT.FONT, 11, "")
    b.playing:SetPoint("LEFT", b.play, "RIGHT", 6, 0)
    b.playing:SetTextColor(COL.arc[1], COL.arc[2], COL.arc[3])
    b.playing:SetText(Tr("Playing"))
    b.mark = Mark(b)
    b.mark:SetPoint("TOPLEFT", P, -47)
    b.miss = b:CreateFontString(nil, "OVERLAY")
    b.miss:SetFont(AT.FONT, 11, "")
    b.miss:SetPoint("TOPLEFT", b.mark, "TOPRIGHT", 6, 0)
    b.miss:SetWidth(MSO.BOX_W - 2 * P - 18)
    b.miss:SetJustifyH("LEFT")
    b.miss:SetWordWrap(true)
    b.miss:SetTextColor(MSO.AMBER[1], MSO.AMBER[2], MSO.AMBER[3])
    b.cancel = AT.MakeQuietButton(b, "Cancel", 60)
    b.add = AT.MakeGoButton(b, "Add", 60)
    b.name:SetScript("OnTabPressed", function() b.file:SetFocus() end)
    b.file:SetScript("OnTabPressed", function() b.name:SetFocus() end)
    local function lost(self) self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1) end
    b.name:SetScript("OnEditFocusLost", lost)
    b.file:SetScript("OnEditFocusLost", lost)
    b.name:SetScript("OnEscapePressed", function() MSO.CloseBox() end)
    b.file:SetScript("OnEscapePressed", function() MSO.CloseBox() end)
    b.name:HookScript("OnTextChanged", function(_, user) if user then b.missing = nil end b._sync() end)
    b.file:HookScript("OnTextChanged", function(_, user) if user then b.missing = nil end b._sync() end)
    b.play:SetScript("OnClick", function()
        local M = MS()
        local f = M and M.FileFor(b.name:GetText(), b.file:GetText())
        local ok = f ~= nil and MSO.Play(MSO.PENDING .. "box", M.FOLDER .. f)
        if MSO.playing ~= MSO.PENDING .. "box" then b.missing = not ok or nil end
        b._sync()
    end)
    b.cancel:SetScript("OnClick", function() MSO.CloseBox() end)
    b.add:SetScript("OnClick", function() MSO.AddFromBox() end)
    b._sync = function()
        local M = MS()
        local n = Trim(b.name:GetText())
        b.file:SetHint(n ~= "" and (n .. ".ogg") or "file.ogg")
        b.name:SetHint(Tr("Name"))
        local on = MSO.playing == MSO.PENDING .. "box"
        b.play:SetLabel(on and "Stop" or "Play", MSO.PLAY_W)
        b.playing:SetShown(on)
        local f = M and M.FileFor(b.name:GetText(), b.file:GetText())
        b.mark:SetShown(b.missing == true)
        b.miss:SetShown(b.missing == true)
        b.miss:SetText(MSO.MissText(f or ""))
        local edge = b.missing and MSO.AMBER or COL.line
        if not b.file:HasFocus() then b.file:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1) end
        AT.PaintGo(b.add, M ~= nil and M.CleanName(b.name:GetText()) ~= nil and f ~= nil)
        local y = 45
        if b.missing then y = y + math.max(16, math.ceil(b.miss:GetStringHeight() or 12) + 4) end
        b.cancel:ClearAllPoints()
        b.cancel:SetPoint("TOPLEFT", MSO.BOX_PAD, -(y + 4))
        b.add:ClearAllPoints()
        b.add:SetPoint("TOPRIGHT", -MSO.BOX_PAD, -(y + 4))
        b:SetHeight(y + 4 + 22 + MSO.BOX_PAD)
    end
    return b
end

-- Opens the box under dd. A stored name no list here has comes filled in.
function MSO.OpenBox(dd)
    local h = dd and dd._adMySounds
    if not (h and MS()) then return end
    local owner = h.owner or dd:GetParent()
    local b = MSO.box
    if not b then
        b = MakeBox(owner)
        MSO.box = b
    elseif b:GetParent() ~= owner then
        b:SetParent(owner)
    end
    if Options.CustomSound then Options.CustomSound.Close() end
    b._dd = dd
    -- over the window's pages and an open list, as the theme's lists sit
    b:SetFrameLevel(owner:GetFrameLevel() + 40)
    b:ClearAllPoints()
    local right = owner.GetRight and owner:GetRight()
    local left = dd.GetLeft and dd:GetLeft()
    if right and left and left + MSO.BOX_W > right then
        b:SetPoint("TOPRIGHT", dd, "BOTTOMRIGHT", 0, -3)
    else
        b:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -3)
    end
    local cur = h.get and h.get()
    local absent = MSO.WarnOf(cur) == "absent"
    AT.BoxText(b.name, absent and cur or "")
    AT.BoxText(b.file, absent and (cur .. ".ogg") or "")
    b.missing = nil
    b:Show()
    b._sync()
    b.name:SetFocus()
end

function MSO.CloseBox()
    local b = MSO.box
    if not b then return end
    if MSO.playing == MSO.PENDING .. "box" then MSO.Play(MSO.PENDING .. "box") end
    b.name:ClearFocus()
    b.file:ClearFocus()
    b._dd = nil
    b:Hide()
end

-- Add: saved into My sounds (a name already there is just picked) and
-- picked for the row the box opened from.
function MSO.AddFromBox()
    local b, M = MSO.box, MS()
    if not (b and M and b._dd) then return end
    local n = M.Add(b.name:GetText(), b.file:GetText())
    if not n then
        b._sync()
        return
    end
    if b.missing then M.missing[n] = true end
    local dd = b._dd
    local h = dd._adMySounds
    MSO.CloseBox()
    if h and h.set then h.set(n) end
    if dd.Refresh then dd.Refresh() end
    local row = dd:GetParent()
    if row and row._pg then AT.LayoutPage(row._pg) end
    if MSO.page then AT.LayoutPage(MSO.page) end
end

-- The line under a sound row (Options.SoundRow): a stored name this PC lacks
-- with Add it, or one of My sounds whose file was not found.
function MSO.WarnRow(pg, dd, get, visible)
    local row = AT.AddRow(pg, MSO.MISS_H + 2, function()
        return (visible == nil or visible()) and MSO.WarnOf(get()) ~= nil
    end)
    local mk = Mark(row)
    mk:SetPoint("LEFT", row._ctrlX or 10, 0)
    local t = row:CreateFontString(nil, "OVERLAY")
    t:SetFont(AT.FONT, 11, "")
    t:SetPoint("LEFT", mk, "RIGHT", 6, 0)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(true)
    t:SetTextColor(MSO.AMBER[1], MSO.AMBER[2], MSO.AMBER[3])
    local go = AT.MakeGoButton(row, "Add it", 50)
    go:SetHeight(19)
    go:SetPoint("LEFT", t, "RIGHT", 6, 0)
    go:SetScript("OnClick", function()
        AT.CloseDropdown()
        MSO.OpenBox(dd)
    end)
    AT.Tooltip(go, "Add it", "Adds this name to My sounds, with a file of yours.")
    row._sync = function()
        local w = MSO.WarnOf(get())
        mk:ClearAllPoints()
        mk:SetPoint("LEFT", row._ctrlX or 10, 0)
        if w == "absent" then
            t:SetText(Tr("Not on this PC."))
        else
            local it = MS() and MS().Find(get())
            t:SetText(MSO.MissText(it and (it.file ~= "" and it.file or (it.name .. ".ogg")) or ""))
        end
        go:SetShown(w == "absent")
        -- a long file name wraps in a narrow column and the row grows to hold it
        local room = AT.RowRoom(row)
        local tw = t.GetUnboundedStringWidth and t:GetUnboundedStringWidth() or t:GetStringWidth() or 0
        local left = room and (room - (row._ctrlX or 10) - (mk:GetWidth() or 0) - 12 - (w == "absent" and 56 or 0))
        local wrap = left ~= nil and tw > left
        t:SetWidth(wrap and math.max(60, left) or 0)
        local h = MSO.MISS_H + 2
        if wrap then h = math.max(h, math.ceil((t:GetStringHeight() or 12) + 8)) end
        if row._h ~= h then row._h = h row:SetHeight(h) end
    end
    return row
end

-- Add it for a sound pair of the editors (UI\AD_EditorTabs.lua): shown while
-- the stored name is one this PC lacks.
function MSO.AddIt(parent, dd)
    local go = AT.MakeGoButton(parent, "Add it", 50)
    go:SetScript("OnClick", function()
        AT.CloseDropdown()
        MSO.OpenBox(dd)
    end)
    AT.Tooltip(go, "Add it", "Adds this name to My sounds, with a file of yours.")
    go:Hide()
    return go
end
