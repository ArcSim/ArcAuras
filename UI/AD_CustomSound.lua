-- AD_CustomSound: the Custom... box under any sound dropdown: a path to a sound file already on this PC.
-- Called from the list foot of UI\AD_MySoundsOptions.lua (Options.CustomSound.OpenBox); the stored value is the normalised path, played by NS.Sounds.
-- A path is plain text: nothing here reads game state, so it works in and out of combat.
local ADDON, NS = ...
local Options = NS.Options
local MSO = Options and Options.MySounds
if not MSO then return end
local AT = NS.AT
local COL = AT.COL
local Tr = AT.Tr

local CS = {}
Options.CustomSound = CS

-- The short line under the box for each refusal.
CS.WHY = {
    outside = "The path must start with Interface\\.",
    ext = "Only .ogg, .mp3 and .wav files.",
    dots = "A path cannot step up with ..",
    long = "That path is too long.",
}
CS.NOT_PLAYED = "That file did not play. Check the path."
CS.SAMPLE = "Interface\\AddOns\\YourAddon\\Sounds\\file.ogg"

-- Pure: the path a typed text stands for, or nil and the line to show.
function CS.Check(text)
    local S = NS.Sounds
    if not S then return nil end
    local path, why = S.NormalizePath(text)
    if path then return path end
    return nil, CS.WHY[why]
end

local function Make(owner)
    local P = MSO.BOX_PAD
    local b = CreateFrame("Frame", nil, owner, "BackdropTemplate")
    AT.Skin(b, COL.bg, COL.line2)
    b:EnableMouse(true)
    local cap = MSO.Caps(b, "SOUND FILE PATH", P)
    cap:ClearAllPoints()
    cap:SetPoint("TOPLEFT", P, -6)
    b.play = AT.MakeSmallButton(b, "Play", MSO.PLAY_W)
    b.play:SetPoint("TOPRIGHT", -P, -19)
    b.path = MSO.Box(b, 100)
    b.path:SetPoint("TOPLEFT", P, -19)
    b.path:SetPoint("RIGHT", b.play, "LEFT", -MSO.GAP, 0)
    b.mark = MSO.Mark(b)
    b.mark:SetPoint("TOPLEFT", P, -47)
    b.miss = b:CreateFontString(nil, "OVERLAY")
    b.miss:SetFont(AT.FONT, 11, "")
    b.miss:SetPoint("TOPLEFT", b.mark, "TOPRIGHT", 6, 0)
    b.miss:SetJustifyH("LEFT")
    b.miss:SetWordWrap(true)
    b.miss:SetTextColor(MSO.AMBER[1], MSO.AMBER[2], MSO.AMBER[3])
    b.cancel = AT.MakeQuietButton(b, "Cancel", 60)
    b.use = AT.MakeGoButton(b, "Use", 60)
    AT.Tooltip(b.play, "Play", "Hear the file once.")
    b.path:SetScript("OnEscapePressed", function() CS.Close() end)
    b.path:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        CS.Apply()
    end)
    b.path:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
    end)
    b.path:HookScript("OnTextChanged", function(_, user)
        if user then b.note = nil end
        b._sync()
    end)
    b.play:SetScript("OnClick", function()
        local path = CS.Check(b.path:GetText())
        if not path then return end
        b.note = NS.Sounds.PreviewFile(path, "Master") ~= true and CS.NOT_PLAYED or nil
        b._sync()
    end)
    b.cancel:SetScript("OnClick", function() CS.Close() end)
    b.use:SetScript("OnClick", function() CS.Apply() end)
    b._sync = function()
        local text = b.path:GetText() or ""
        local path, why = CS.Check(text)
        local line = b.note or (text:match("%S") and why) or nil
        b.path:SetHint(CS.SAMPLE)
        b.mark:SetShown(line ~= nil)
        b.miss:SetShown(line ~= nil)
        b.miss:SetWidth(math.max(40, (b:GetWidth() or 300) - 2 * P - 18))
        b.miss:SetText(line and Tr(line) or "")
        local edge = line and MSO.AMBER or COL.line
        if not b.path:HasFocus() then b.path:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1) end
        AT.PaintGo(b.use, path ~= nil)
        AT.PaintGo(b.play, path ~= nil)
        local y = 45
        if line then y = y + math.max(16, math.ceil(b.miss:GetStringHeight() or 12) + 4) end
        b.cancel:ClearAllPoints()
        b.cancel:SetPoint("TOPLEFT", P, -(y + 4))
        b.use:ClearAllPoints()
        b.use:SetPoint("TOPRIGHT", -P, -(y + 4))
        b:SetHeight(y + 4 + 22 + P)
    end
    return b
end

-- Opens the box under the dropdown dd; a stored path comes filled in to edit.
function CS.OpenBox(dd)
    local h = dd and dd._adMySounds
    if not h then return end
    MSO.CloseBox()
    local owner = h.owner or dd:GetParent()
    local b = CS.box
    if not b then
        b = Make(owner)
        CS.box = b
    elseif b:GetParent() ~= owner then
        b:SetParent(owner)
    end
    b._dd = dd
    b:SetFrameLevel(owner:GetFrameLevel() + 40)
    local w = MSO.BOX_W
    local ow = owner.GetWidth and owner:GetWidth()
    if ow and ow > 0 then w = math.min(w, ow - 20) end
    b:SetWidth(w)
    b:ClearAllPoints()
    local left, right = dd.GetLeft and dd:GetLeft(), owner.GetRight and owner:GetRight()
    local oleft = owner.GetLeft and owner:GetLeft()
    local off = 0
    if left and right then
        off = math.min(0, right - 4 - (left + w))
        if oleft then off = math.max(off, oleft + 4 - left) end
    end
    b:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", off, -3)
    local cur = h.get and h.get()
    AT.BoxText(b.path, NS.Sounds and NS.Sounds.NormalizePath(cur) or "")
    b.note = nil
    b:Show()
    b._sync()
    b.path:SetFocus()
end

-- dd given: closes only when the box belongs to that dropdown.
function CS.Close(dd)
    local b = CS.box
    if not b or (dd and b._dd ~= dd) then return end
    if NS.Sounds then NS.Sounds.StopPreview() end
    b.path:ClearFocus()
    b._dd = nil
    b:Hide()
end

-- Use: the normalised path goes to the row that opened the box.
function CS.Apply()
    local b = CS.box
    if not (b and b._dd) then return end
    local path = CS.Check(b.path:GetText())
    if not path then
        b._sync()
        return
    end
    local dd = b._dd
    local h = dd._adMySounds
    CS.Close()
    if h and h.set then h.set(path) end
    if dd.Refresh then dd.Refresh() end
    local row = dd:GetParent()
    if row and row._pg then AT.LayoutPage(row._pg) end
    if MSO.page then AT.LayoutPage(MSO.page) end
end
