-- AD_GearFace: a Smart Gear slot icon's face and click, on any plain frame: the slot's use item as the picture, what
-- the slot wears in the corner while that waits, a QUEUED band, a bag badge, a one-time flip when it goes back on,
-- and a note under it. The click is a secure button laid over the frame out of combat that uses what the slot wears,
-- then puts the use item on (queued in combat). The Smart Gear addon ships this same file next to the engine.
local ADDON, NS = ...
local FACE_MINOR = 1
local TG = NS.GearEngine
if not TG or (TG.faceMinor or 0) >= FACE_MINOR then return end
TG.faceMinor = FACE_MINOR
local CreateFrame = NS.Perf and NS.Perf.Frames("GearFace") or function(...) return CreateFrame(...) end

TG.face = TG.face or {}           -- [id] = a face layer
TG.faceCatch = TG.faceCatch or {} -- [id] = its secure button

local function Tr(s)
    local h = TG.host or TG.ownHost
    return (h and h.Tr) and h.Tr(s) or s
end

-- Draws (or redraws) the face on frame f. o: { main (the picture's item), corner (false hides the worn picture),
-- anim ("none" stops the flip), px (one physical pixel in f's units), snap (rounds a length to whole pixels), view
-- (passed to CanGo) }.
function TG.FaceDraw(id, f, key, o)
    o = o or {}
    local face = TG.face[id]
    if not face then
        face = CreateFrame("Frame", nil, f)
        face.edge = face:CreateTexture(nil, "OVERLAY", nil, 1)
        face.edge:SetColorTexture(0.05, 0.07, 0.12, 1)
        face.corner = face:CreateTexture(nil, "OVERLAY", nil, 2)
        face.corner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        face.band = face:CreateTexture(nil, "OVERLAY", nil, 3)
        face.band:SetColorTexture(TG.QUEUED[1], TG.QUEUED[2], TG.QUEUED[3], 0.9)
        face.band:SetPoint("TOPLEFT")
        face.band:SetPoint("TOPRIGHT")
        face.word = face:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        face.word:SetFont(STANDARD_TEXT_FONT, 8, "")
        face.word:SetTextColor(0.1, 0.08, 0.02)
        face.word:SetPoint("CENTER", face.band, "CENTER", 0, 0)
        face.word:SetText(Tr("QUEUED"))
        face.note = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        face.note:SetWordWrap(false)
        face.note:SetPoint("TOP", face, "BOTTOM", 0, -2)
        -- a small bag in the corner while the use item waits in the bags
        face.bag = face:CreateTexture(nil, "OVERLAY", nil, 2)
        face.bag:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
        face.flip = face:CreateTexture(nil, "OVERLAY", nil, 4)
        face.flip:SetAllPoints(face)
        face.flip:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        face.flip:Hide()
        face.anim = face.flip:CreateAnimationGroup()
        local sc = face.anim:CreateAnimation("Scale")
        sc:SetScaleFrom(0.05, 1)
        sc:SetScaleTo(1, 1)
        sc:SetDuration(0.3)
        face.anim:SetScript("OnFinished", function() face.flip:Hide() end)
        TG.face[id] = face
    end
    if face:GetParent() ~= f then face:SetParent(f) end
    face:ClearAllPoints()
    face:SetAllPoints(f)
    face:SetFrameLevel(f:GetFrameLevel() + 30)
    local main = o.main
    if main == nil then main = TG.MainOf(key) end
    local snap = o.snap or function(v) return math.floor(v + 0.5) end
    local px = o.px or 1
    local worn = TG.Worn(key)
    local size = f:GetWidth() or 36
    local cs = snap(math.max(10, size * 0.42))
    local showCorner = o.corner ~= false and worn ~= nil and worn ~= main
    face.edge:ClearAllPoints()
    face.edge:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", 0, 0)
    face.edge:SetSize(cs + px, cs + px)
    face.corner:ClearAllPoints()
    face.corner:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", 0, 0)
    face.corner:SetSize(cs, cs)
    face.edge:SetShown(showCorner)
    face.corner:SetShown(showCorner)
    local bs = snap(math.max(8, size * 0.34))
    face.bag:ClearAllPoints()
    face.bag:SetPoint("TOPLEFT", face, "TOPLEFT", px, -px)
    face.bag:SetSize(bs, bs)
    face.bag:SetShown(main ~= nil and worn ~= main and TG.Where(main) == "bag")
    if showCorner then face.corner:SetTexture(GetInventoryItemTexture("player", TG.INV[key])) end
    local queued = main ~= nil and TG.queue[key] == main
    face.band:SetHeight(snap(math.max(9, size * 0.26)))
    face.band:SetShown(queued)
    face.word:SetShown(queued)
    local text, col
    if queued then
        text, col = Tr("Goes on after combat"), TG.QUEUED
    elseif TG.Swaps(key) and worn == main and TG.IsUse(main) then
        local l = TG.Left(main, key)
        if l and l > 0 then
            local away, other = false, false
            for _, e in ipairs(TG.List(key)) do
                if e.id ~= main and TG.CanGo(o.view, key, e) then other = true end
                if e.on == "always" and TG.Where(e.id) == "away" then away = true end
            end
            if away and not other then text, col = Tr("Passive not in bags"), TG.RED end
        end
    end
    col = col or TG.NOTE
    face.note:SetText(text or "")
    face.note:SetTextColor(col[1], col[2], col[3])
    face.note:SetShown(text ~= nil)
    -- the use item just went back on: the face turns over once
    local was = face._worn
    face._worn = worn
    if o.anim ~= "none" and was ~= nil and was ~= main and worn == main and main then
        face.flip:SetTexture(TG.Art(main))
        face.flip:Show()
        face.anim:Stop()
        face.anim:Play()
    end
    face:Show()
    return face
end

-- A click on the face: when the use item is not on, it goes on (queued in combat; a second click clears the queue).
function TG.FaceClick(key, main)
    if main == nil then main = TG.MainOf(key) end
    if not main or TG.Worn(key) == main then return end
    if TG.queue[key] == main then
        TG.queue[key] = nil
    elseif InCombatLockdown() then
        TG.queue[key] = main
    elseif TG.InBags(main) or TG.Worn(TG.OTHER[key]) == main then
        TG.Equip(main, key, true)
    end
    local f = rawget(TG, "Repaint")
    if f then f() end
end

-- The secure button for face id: it uses what the slot wears. who() returns the slot key and the picture's item;
-- click() runs after a click (TG.FaceClick by default).
function TG.FaceCatcher(id, who, click)
    local c = TG.faceCatch[id]
    if c then
        c._tgWho, c._tgClick = who, click
        return c
    end
    c = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    c:RegisterForClicks("AnyUp", "AnyDown")
    c:SetAttribute("type", "item")
    c._tgWho, c._tgClick = who, click
    c:HookScript("PostClick", function(self, _, down)
        if down then return end
        if self._tgClick then
            self._tgClick()
        else
            local key, main = self._tgWho()
            if key then TG.FaceClick(key, main) end
        end
    end)
    c:SetScript("OnEnter", function(self)
        local _, main = self._tgWho()
        if not main then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(main)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:Hide()
    TG.faceCatch[id] = c
    return c
end

-- Lays a face's button over its frame (out of combat only), or hides it when f is nil or hidden. It is born on
-- UIParent and placed by measuring, so nothing of the frame's turns protected.
function TG.FaceLay(id, f, key)
    local c = TG.faceCatch[id]
    if not c or InCombatLockdown() then return end
    local l, bt = f and f:IsShown() and f:GetLeft(), f and f:IsShown() and f:GetBottom()
    if l and bt and TG.INV[key] then
        local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        c:SetAttribute("item", tostring(TG.INV[key]))
        c:SetFrameStrata(f:GetFrameStrata())
        c:SetFrameLevel(f:GetFrameLevel() + 40)
        c:ClearAllPoints()
        c:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, bt * k)
        c:SetSize(f:GetWidth() * k, f:GetHeight() * k)
        c:Show()
    else
        c:Hide()
    end
end
