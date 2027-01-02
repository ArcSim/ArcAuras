-- Anchoring: bars, groups and free icons pin to a group, bar, free icon, layout,
-- named frame or the cursor; bars also to the target's nameplate, or by spell to
-- an action button or Cooldown Manager icon (Core\AD_SpellAnchor.lua).
-- An `anchor` section uses only: anchorEnabled, anchorTargetKind/Id/Frame,
-- anchorSrcPoint/DstPoint, anchorOffsetX/Y, anchorMatchWidth(Adjust), bars also
-- anchorMatchHeight(Adjust) and anchorMeasure. A family's anchorTargetKind values are what it may pick.

local ADDON, NS = ...
local CreateFrame = NS.Perf and NS.Perf.Frames("Anchor") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store = NS.Store

local Anchor = {}
NS.Anchor = Anchor

local providers = {}   -- kind -> function(id) -> frame|nil
local sources = {}     -- recId -> frame, the sources ApplyAll walks

local DEFAULT_SRC, DEFAULT_DST = "TOP", "BOTTOM"

-- a record's live frame by its kind ("icon", "bar", "group", "layout"), or nil
function Anchor.FrameOf(kind, id)
    local get = providers[kind]
    return get and id and get(id) or nil
end

function Anchor.RegisterProvider(kind, fn)
    providers[kind] = fn
end

local function R(rec, field)
    return Store.Resolve(rec, "anchor", field)
end

-- the kinds that name no record: nothing to look up by id
local NO_ID = { frame = true, nameplate = true, mouse = true, action = true, cdm = true }
-- the kinds found by spell, whose spell ids sit in anchorTargetFrame
local SPELL_KIND = { action = true, cdm = true }
-- the kinds whose target is one of the game's frames: never a size hook
-- (a named frame gets only its show / hide watch, WatchFrame)
local GAME_TARGET = { frame = true, action = true, cdm = true }

-- May this record pick that target kind? Its family's schema list answers, so
-- the pick list, the setter and the pin can never disagree.
local allowSets = {}   -- family -> { [kind] = true }

-- The game's Cooldown Manager switched off (its own option, or Settings >
-- Cooldown Manager here): its icons are gone, so nothing pins to them.
function Anchor.CDMOff()
    local v = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("cooldownViewerEnabled")
    return v == "0"
end

function Anchor.Allows(rec, kind)
    if kind == "cdm" and Anchor.CDMOff() then return false end
    local fam = rec and Store.FamilyOf(rec)
    if not fam then return false end
    local set = allowSets[fam]
    if not set then
        set = {}
        local sec = NS.Schema and NS.Schema[fam] and NS.Schema[fam].anchor
        local def = sec and sec.fields and sec.fields.anchorTargetKind
        for _, v in ipairs((def and def.values) or {}) do set[v] = true end
        allowSets[fam] = set
    end
    return set[kind] == true
end

function Anchor.IsEnabled(rec)
    if rec == nil or R(rec, "anchorEnabled") ~= true then return false end
    -- A group member's cell places it: an anchor it kept from being free
    -- must not pull it out of the group.
    if rec.type == "icon" and rec.groupId ~= nil then return false end
    local kind = R(rec, "anchorTargetKind") or "group"
    -- A kind the family does not offer (an import from elsewhere) places free.
    if not Anchor.Allows(rec, kind) then return false end
    -- Enabled with nothing picked (target id 0 on a record kind) is a half
    -- state a stale save can carry. It places free, so it must read as not
    -- anchored everywhere.
    if not NO_ID[kind] and (R(rec, "anchorTargetId") or 0) == 0 then return false end
    return true
end

local function TargetRecord(rec)
    local kind = R(rec, "anchorTargetKind") or "group"
    if NO_ID[kind] then return nil end
    return Store.Get(R(rec, "anchorTargetId") or 0)
end

-- The anchor list: the first pick, then up to three more (anchorBackup1..3,
-- a pick value as PickGet gives it; a named frame's name in
-- anchorBackup<n>Frame), tried in order, before the record's own position.
-- The points, offsets and match apply to whichever wins. Only a first pick
-- that can be missing has more (not the cursor or the nameplate), and the
-- others are records or named frames. The panel edits it as slots 1..4.
Anchor.BACKUPS = 3
Anchor.BACKUP_KINDS = { group = true, bar = true, icon = true, layout = true, frame = true }

function Anchor.BackupsOK(rec)
    if not Anchor.IsEnabled(rec) then return false end
    local kind = R(rec, "anchorTargetKind") or "group"
    return kind ~= "mouse" and kind ~= "nameplate"
end

-- backup i as (kind, id, frame name), or nil when unset or not this family's
function Anchor.Backup(rec, i)
    local v = R(rec, "anchorBackup" .. i)
    if type(v) ~= "string" or v == "" or v == "none" then return nil end
    if v == "frame" then
        if not Anchor.Allows(rec, "frame") then return nil end
        local n = R(rec, "anchorBackup" .. i .. "Frame")
        if type(n) ~= "string" or n == "" then return nil end
        return "frame", nil, n
    end
    local kind, id = v:match("^(%a+):(%d+)$")
    if not (kind and Anchor.BACKUP_KINDS[kind] and Anchor.Allows(rec, kind)) then return nil end
    return kind, tonumber(id), nil
end

-- every record rec may pin to (its first pick and its backups), for the loop
-- check, the placing order and "Anchored to this"
local function CandidateIds(rec)
    local out = {}
    if not Anchor.IsEnabled(rec) then return out end
    local kind = R(rec, "anchorTargetKind") or "group"
    if not NO_ID[kind] then out[#out + 1] = R(rec, "anchorTargetId") or 0 end
    if Anchor.BackupsOK(rec) then
        for i = 1, Anchor.BACKUPS do
            local k, id = Anchor.Backup(rec, i)
            if k and id then out[#out + 1] = id end
        end
    end
    return out
end
Anchor.CandidateIds = CandidateIds

local function IsPlateKind(rec)
    return (R(rec, "anchorTargetKind") or "group") == "nameplate"
end

local function IsMouseKind(rec)
    return (R(rec, "anchorTargetKind") or "group") == "mouse"
end

local function IsSpellKind(rec)
    return SPELL_KIND[R(rec, "anchorTargetKind") or "group"] == true
end

-- a plain number, or nil when the game keeps it secret
local function Plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

-- the edit session, as the layout engine reports it (registered, so this
-- module never reaches back into the engine)
local editModeCheck
function Anchor.SetEditModeCheck(fn) editModeCheck = fn end
local function Editing() return editModeCheck ~= nil and editModeCheck() == true end

-- The engine's free placement (registered too), for a spell pin whose target
-- leaves the screen between two rebuilds: the frame goes back to its own spot.
local freePlacer
function Anchor.SetFreePlacer(fn) freePlacer = fn end

-- the nameplate the current target wears (a forbidden one is never ours)
function Anchor.TargetPlate()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    if plate and not (plate.IsForbidden and plate:IsForbidden()) then return plate end
    return nil
end

-- Mouse cursor
local mouseProxy                 -- the 1x1 frame on the cursor
local mouseFollowers = {}        -- [frame] = true while it is pinned to it
local mouseTicking = false
local mouseLastX, mouseLastY

local function PlaceMouseProxy()
    local x, y = GetCursorPosition()
    if x == mouseLastX and y == mouseLastY then return end
    mouseLastX, mouseLastY = x, y
    local sc = UIParent:GetEffectiveScale()
    if not sc or sc <= 0 then sc = 1 end
    mouseProxy:ClearAllPoints()
    mouseProxy:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / sc, y / sc)
end

-- runs only while some follower is on screen; the last one going stops it, and
-- a follower showing again restarts it (the OnShow hook in Register)
local function MouseTick()
    for fr in pairs(mouseFollowers) do
        if fr:IsVisible() then
            PlaceMouseProxy()
            return
        end
    end
    mouseTicking = false
    mouseProxy:SetScript("OnUpdate", nil)
end

local function ArmMouse()
    if mouseTicking or not mouseProxy then return end
    mouseTicking = true
    mouseLastX, mouseLastY = nil, nil
    PlaceMouseProxy()
    mouseProxy:SetScript("OnUpdate", MouseTick)
end

local function EnsureMouseProxy()
    if mouseProxy then return mouseProxy end
    mouseProxy = CreateFrame("Frame", nil, UIParent)
    mouseProxy:SetSize(1, 1)
    mouseProxy:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 0, 0)
    return mouseProxy
end

local function UnpinMouse(frame)
    if frame._adMousePin then
        frame._adMousePin = nil
        mouseFollowers[frame] = nil
    end
end

-- Pins one source to the proxy. Cursor coordinates are plain and only our own
-- frames move, so this works in combat. While the options window is open it
-- stays at its own spot instead, so the panel stays clickable. Returns true
-- when pinned.
local function ApplyMouse(rec, frame)
    if Editing() then
        UnpinMouse(frame)
        return false
    end
    EnsureMouseProxy()
    PlaceMouseProxy()
    frame:ClearAllPoints()
    frame:SetPoint(R(rec, "anchorSrcPoint") or DEFAULT_SRC, mouseProxy, "CENTER",
        R(rec, "anchorOffsetX") or 0, R(rec, "anchorOffsetY") or 0)
    frame._adMousePin = true
    mouseFollowers[frame] = true
    ArmMouse()
    return true
end

-- Stand-in nameplate for the bar editor's preview, as plain numbers

-- The plate's size in UIParent units (the real target plate's if not secret,
-- else the nameplate size setting, else the classic default) and where the
-- health bar sits in it: above the cast bar's room, as UpdateAnchors in
-- Blizzard_NamePlateUnitFrame lays it out. NamePlateSetupOptions is only read.
function Anchor.PlateShape()
    local w, h, k = 110, 45, 1
    local measured = false
    local se = Plain(UIParent:GetEffectiveScale())
    local plate = Anchor.TargetPlate()
    if plate and se and se > 0 then
        local pw, ph = Plain(plate:GetWidth()), Plain(plate:GetHeight())
        local pe = Plain(plate:GetEffectiveScale())
        if pw and ph and pe and pw > 0 and ph > 0 and pe > 0 then
            w, h, k = pw * pe / se, ph * pe / se, pe / se
            measured = true
        end
    end
    if not measured and C_NamePlate and C_NamePlate.GetNamePlateSize then
        local nw, nh = C_NamePlate.GetNamePlateSize()
        nw, nh = Plain(nw), Plain(nh)
        if nw and nh and nw > 0 and nh > 0 then w, h = nw, nh end
    end
    local o = type(NamePlateSetupOptions) == "table" and NamePlateSetupOptions or nil
    local function Opt(key, def)
        local v = o and Plain(o[key])
        return (type(v) == "number" and v >= 0) and v or def
    end
    return {
        w = w, h = h,
        hpBottom = (Opt("castBarHeight", 10) + Opt("castBarToHealthBarSpacing", 2)) * k,
        hpHeight = math.max(4, Opt("healthBarHeight", 10) * k),
        hpInset = Opt("insetWidth", 6) * k,
    }
end

-- the points and offsets a bar pins to the plate with (the live pin's own
-- defaults), so the preview places it exactly as the game will
function Anchor.PlatePoints(rec)
    return R(rec, "anchorSrcPoint") or DEFAULT_SRC, R(rec, "anchorDstPoint") or DEFAULT_DST,
        R(rec, "anchorOffsetX") or 0, R(rec, "anchorOffsetY") or 0
end

-- Refuses a loop. It walks every pick each record may take, backups too, as
-- whichever is there at the time is the one it pins to, and a loop can mix
-- kinds (bar -> group -> bar).
function Anchor.CreatesCycle(startId, targetRec)
    local stack, seen, guard = { targetRec }, {}, 0
    while #stack > 0 do
        guard = guard + 1
        -- a web that wide: treat it as a loop rather than risk one
        if guard > 64 then return true end
        local cursor = table.remove(stack)
        if cursor.id == startId then return true end
        if not seen[cursor.id] then
            seen[cursor.id] = true
            for _, id in ipairs(CandidateIds(cursor)) do
                local nxt = Store.Get(id)
                if nxt then stack[#stack + 1] = nxt end
            end
            -- a grouped icon goes where its group puts it
            if cursor.type == "icon" and cursor.groupId ~= nil then
                local g = Store.Get(cursor.groupId)
                if g then stack[#stack + 1] = g end
            end
        end
    end
    return false
end

-- The game names the plates it makes NamePlate1, NamePlate2 ... under
-- NamePlateDriverFrame.
local function IsPlateName(n)
    return n == "NamePlateDriverFrame" or n:match("^NamePlate%d+$") ~= nil
end

-- Why a named frame cannot be a target, or nil when it can. A frame pinned to
-- a secret position reads secret sizes itself (GetSize is secret whenever the
-- anchoring is), and our glows, drags and text scaling read them. A plate, or
-- anything inside one, can turn secret at any time, so it is refused by name
-- up the parents. A forbidden frame answers only IsForbidden, so that is asked
-- first, and every other read can be secret.
local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end
function Anchor.FrameProblem(t)
    if type(t) ~= "table" or not t.GetObjectType then return "missing" end
    local f, depth = t, 0
    while f ~= nil and depth < 32 do
        depth = depth + 1
        if f.IsForbidden then
            local fb = f:IsForbidden()
            if Secret(fb) or fb then return "forbidden" end
        end
        local n = f.GetName and f:GetName()
        if type(n) == "string" and not Secret(n) and IsPlateName(n) then return "plate" end
        if f == UIParent or f == WorldFrame then break end
        local p = f.GetParent and f:GetParent()
        if Secret(p) then return "secret" end
        f = p
    end
    if t.IsAnchoringSecret then
        local s = t:IsAnchoringSecret()
        if Secret(s) or s then return "secret" end
    end
    return nil
end

-- A named game frame shows and hides on its own (the pet frame with your pet),
-- and what is pinned to it follows at once, not at the next rebuild. Its
-- OnShow and OnHide are hooked once, out of combat: a hook runs after the
-- game's own script and leaves it alone, and only our own frames move.
local watchedFrames = {}   -- game frame -> true
-- does rec name this frame anywhere: its first pick or a backup
local function NamesFrame(rec, name)
    if Anchor.IsFramePick(rec) and R(rec, "anchorTargetFrame") == name then return true end
    if not Anchor.BackupsOK(rec) then return false end
    for i = 1, Anchor.BACKUPS do
        local k, _, n = Anchor.Backup(rec, i)
        if k == "frame" and n == name then return true end
    end
    return false
end
local function PlaceOnFrame(name)
    for id, frame in pairs(sources) do
        local rec = Store.Get(id)
        if rec and frame:IsShown() and NamesFrame(rec, name) then
            if not Anchor.Apply(rec, frame) and freePlacer then freePlacer(rec, frame) end
        end
    end
end
local function WatchFrame(t, name)
    if watchedFrames[t] or InCombatLockdown() then return end
    watchedFrames[t] = true
    local function Changed()
        NS.Events.Coalesce("adanchor_frame:" .. name, function() PlaceOnFrame(name) end)
    end
    t:HookScript("OnShow", Changed)
    t:HookScript("OnHide", Changed)
end

-- A matched group measured by its icons: what is pinned sits on their box (the
-- engine's IconsArea) in place of the group's frame, size and edges both.
function Anchor.ByIcons(rec)
    return R(rec, "anchorMeasure") == "icons"
        and (R(rec, "anchorMatchWidth") == true or R(rec, "anchorMatchHeight") == true)
end

-- One pick's frame, or nil while it is not there: a named frame (by name) or
-- a record (by id).
local function PickTarget(rec, kind, tid, name)
    if kind == "frame" then
        if type(name) ~= "string" or name == "" then return nil end
        local t = _G[name]
        -- a forbidden frame would taint us the moment we anchor to it
        if Anchor.FrameProblem(t) then return nil end
        WatchFrame(t, name)
        -- an engine-owned frame's shown state can be secret
        local shown = t.IsShown and t:IsShown()
        if Secret(shown) then return nil end
        if shown then return t end
        -- hidden: what is pinned stays where the frame sits while that reads
        -- plain, else it goes to its own spot
        if Plain(t:GetLeft()) and Plain(t:GetBottom()) then return t end
        return nil
    end
    tid = tid or 0
    if tid == 0 or tid == rec.id then return nil end
    local trec = Store.Get(tid)
    if not trec then return nil end                  -- target was deleted
    if Anchor.CreatesCycle(rec.id, trec) then return nil end
    local get = providers[kind]
    if not get then return nil end
    local t = get(tid)
    if t and t.IsShown and t:IsShown() then
        if kind == "group" and providers.groupIcons and Anchor.ByIcons(rec) then
            return providers.groupIcons(tid) or t
        end
        return t
    end
    return nil
end

-- What a source pins to now: (frame, kind, n) for its first pick (n 0) or the
-- first backup that is there (n 1..3), or nil for its own position.
function Anchor.Effective(rec)
    if not Anchor.IsEnabled(rec) then return nil end
    local kind = R(rec, "anchorTargetKind") or "group"
    local t
    if kind == "nameplate" then return Anchor.TargetPlate(), kind, 0 end
    if kind == "mouse" then return EnsureMouseProxy(), kind, 0 end
    if SPELL_KIND[kind] then
        -- the button or icon holding the spell now; nil while none is on screen
        local SA = NS.SpellAnchor
        t = SA and SA.Resolve(kind, R(rec, "anchorTargetFrame")) or nil
    else
        t = PickTarget(rec, kind, R(rec, "anchorTargetId"), R(rec, "anchorTargetFrame"))
    end
    -- In a list, a pick its load rules hold back (Loads only while: drawn at 0,
    -- still shown) is passed over; with every pick held back the first one there
    -- stays, as a single pick does.
    local list = Anchor.Backup(rec, 1) ~= nil
    local heldT, heldK, heldN
    if t then
        if not (list and Anchor.HeldBack(kind, R(rec, "anchorTargetId"))) then return t, kind, 0 end
        heldT, heldK, heldN = t, kind, 0
    end
    for i = 1, Anchor.BACKUPS do
        local k, id, n = Anchor.Backup(rec, i)
        if k then
            t = PickTarget(rec, k, id, n)
            if t then
                if not Anchor.HeldBack(k, id) then return t, k, i end
                if not heldT then heldT, heldK, heldN = t, k, i end
            end
        end
    end
    if heldT then return heldT, heldK, heldN end
    return nil
end

-- A record pick its load rules hold back: inert (Load When) itself, or under an
-- inert group or layout. Never while the options window draws everything.
function Anchor.HeldBack(kind, id)
    if kind == "frame" or SPELL_KIND[kind] or not id then return false end
    local C = NS.Conditions
    local trec = Store.Get(id)
    return (trec ~= nil and C ~= nil and C.IsInert ~= nil and C.IsInert(trec)) and true or false
end

-- the frame a source should pin to, or nil to fall back to free placement
function Anchor.ResolveTarget(rec)
    return (Anchor.Effective(rec))
end

-- register a source for the post-pass. Called by whoever built the frame.
function Anchor.Register(rec, frame)
    if not (rec and frame) then return end
    sources[rec.id] = frame
    -- A cursor follower that was hidden (load conditions, visibility) pins
    -- itself or wakes the ticker as soon as it shows again.
    if not frame._adAnchorShowHooked then
        frame._adAnchorShowHooked = true
        frame:HookScript("OnShow", function(self)
            if self._adMousePin then
                ArmMouse()
                return
            end
            local r = Store.Get(self._adRecId)
            if r and Anchor.IsEnabled(r) and IsMouseKind(r) and not Editing() then
                Anchor.Apply(r, self)
            end
            -- a spell pin shown later (a load condition) finds its button now
            if r and Anchor.IsEnabled(r) and IsSpellKind(r) then Anchor.PlaceSpellPin(r, self) end
        end)
    end
end

function Anchor.Unregister(id)
    sources[id] = nil
end

function Anchor.ClearSources()
    for k in pairs(sources) do sources[k] = nil end
end

-- Nameplate watch, armed by the first nameplate pin.
local plateWatch = false
local function ReapplyPlates()
    for id, frame in pairs(sources) do
        local rec = Store.Get(id)
        if rec and Anchor.IsEnabled(rec) and IsPlateKind(rec) then
            Anchor.Apply(rec, frame)
        end
    end
end
local function ArmPlateWatch()
    if plateWatch or not (NS.Events and NS.Events.On) then return end
    plateWatch = true
    for _, ev in ipairs({ "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED" }) do
        -- An event this client does not know throws when registered.
        if (not (C_EventUtils and C_EventUtils.IsEventValid))
            or C_EventUtils.IsEventValid(ev) then
            NS.Events.On(ev, "adanchor_plate", function(event)
                if event == "NAME_PLATE_UNIT_REMOVED" then
                    -- the plate is still assigned while this fires: settle
                    -- on the next frame, when it is really gone
                    NS.Events.Coalesce("adanchor_plate", ReapplyPlates)
                else
                    ReapplyPlates()
                end
            end)
        end
    end
end

-- Pins a source to the target's nameplate, hidden when there is none or while
-- the options window is open (the plate moves with the camera, so the preview
-- shows a stand-in). Only our own frames move or hide, so it works in combat.
-- The plate's position can be secret (IsAnchoringSecret) and so can a frame
-- pinned to it: `_adPlatePin` tells drags, Match width and the bars runtime
-- not to do math on its rect, which would throw. Returns true when pinned.
local function ApplyPlate(rec, frame)
    ArmPlateWatch()
    frame._adPlatePin = nil
    local plate = (not Editing()) and Anchor.TargetPlate() or nil
    if not plate then
        if frame:IsShown() then
            frame._adPlateHid = true
            frame:Hide()
        end
        return false
    end
    frame:ClearAllPoints()
    frame:SetPoint(
        R(rec, "anchorSrcPoint") or DEFAULT_SRC,
        plate,
        R(rec, "anchorDstPoint") or DEFAULT_DST,
        R(rec, "anchorOffsetX") or 0,
        R(rec, "anchorOffsetY") or 0)
    frame._adPlatePin = plate
    if frame._adPlateHid then
        frame._adPlateHid = nil
        frame:Show()
    end
    return true
end

-- Half a pixel is a tie that a float rect read tips either way, so rounding
-- leans up by a sliver no common pixel fraction lands on: one spot always
-- snaps to one pixel, as the layout engine's Snap does.
local TIE = 0.0058

-- A matched size on this frame's physical pixel grid, so its border stays sharp.
local function SnapSize(frame, v)
    local _, sh = GetPhysicalScreenSize()
    local es = frame:GetEffectiveScale()
    if type(sh) ~= "number" or type(es) ~= "number" or sh <= 0 or es <= 0 then return v end
    local ppu = sh / 768 * es
    return math.floor(v * ppu + 0.5 + TIE) / ppu
end

-- A group's container padding on each side, which a match leaves out: the
-- match follows its icons' size and spacing. Negative padding lets the icons
-- overhang the frame, so the frame alone would come up short.
local function GroupPadding(rec)
    if (R(rec, "anchorTargetKind") or "group") ~= "group" then return 0 end
    local g = Store.Get(R(rec, "anchorTargetId") or 0)
    if not (g and g.type == "group") then return 0 end
    return tonumber(Store.Resolve(g, "arrangement", "containerPadding")) or 0
end

-- Match width / height take the target's size in this frame's own units, as
-- the two may sit in layouts of different scales. A standing bar swaps them:
-- its width runs along its long side. A group's icons box carries its size as
-- numbers, its padding already out. Returns the size given to the frame's
-- own width and height (nil = none given: not matched, or no target size yet).
local function MatchSize(rec, frame, target)
    local ts, fs = target:GetEffectiveScale(), frame:GetEffectiveScale()
    local k = (type(ts) == "number" and type(fs) == "number" and fs > 0) and ts / fs or 1
    local standing = rec.type == "bar" and Store.BarStanding ~= nil and Store.BarStanding(rec)
    local boxW, boxH = target._adIconsW, target._adIconsH
    local pad2 = boxW and 0 or 2 * GroupPadding(rec)
    local mw, mh
    if R(rec, "anchorMatchWidth") == true then
        local adj = R(rec, "anchorMatchWidthAdjust") or 0
        local v
        if standing then v = boxH or target:GetHeight() else v = boxW or target:GetWidth() end
        if v and v > 0 then
            v = SnapSize(frame, math.max(1, (v - pad2) * k + adj))
            if standing then
                frame:SetHeight(v)
                mh = v
            else
                frame:SetWidth(v)
                mw = v
            end
        end
    end
    if R(rec, "anchorMatchHeight") == true then
        local adj = R(rec, "anchorMatchHeightAdjust") or 0
        local v
        if standing then v = boxW or target:GetWidth() else v = boxH or target:GetHeight() end
        if v and v > 0 then
            v = SnapSize(frame, math.max(1, (v - pad2) * k + adj))
            if standing then
                frame:SetWidth(v)
                mw = v
            else
                frame:SetHeight(v)
                mh = v
            end
        end
    end
    return mw, mh
end

-- The size a match gave, kept on the frame per axis of its own (nil = its own
-- size), refreshed by every anchor pass: what is drawn from numbers (a bar's
-- glows) takes it from here, never from a rect read. A change tells the
-- frame's owner (`_adOnMatch`), which gives it that size and redraws.
local function Matched(frame, w, h)
    if frame._adMatchW == w and frame._adMatchH == h then return end
    frame._adMatchW, frame._adMatchH = w, h
    if frame._adOnMatch then frame._adOnMatch(frame) end
end

-- Every edge on a physical pixel, as the engine's SnapPlacement does for a free
-- frame: a whole-unit offset is a whole pixel only at UI scale 1, and a TOP or
-- CENTER point puts an odd-sized frame's sides between pixels. A bar between
-- pixels rounds its background and its fill to different edges, so a line of
-- the background shows. The anchor's offset takes the bottom-left's sub-pixel
-- remainder, measured from the typed spot (a re-snap after a size change must
-- not stack on the last shift); a secret or unresolved rect is left there.
local function SnapAnchored(rec, frame, target)
    local src, dst = R(rec, "anchorSrcPoint") or DEFAULT_SRC, R(rec, "anchorDstPoint") or DEFAULT_DST
    local x, y = R(rec, "anchorOffsetX") or 0, R(rec, "anchorOffsetY") or 0
    frame:SetPoint(src, target, dst, x, y)
    frame._adSnapDX = nil
    local left, bottom = Plain(frame:GetLeft()), Plain(frame:GetBottom())
    local s = Plain(frame:GetEffectiveScale())
    local _, physH = GetPhysicalScreenSize()
    if not (left and bottom and s and physH) or s <= 0 or physH <= 0 then return end
    local px = (768 / physH) / s
    -- the left edge leans left at a tie and the bottom up, as the engine's
    -- SnapPlacement: a centred frame's spare pixel falls right and below
    local dx = left - math.floor(left / px + 0.5 - TIE) * px
    local dy = bottom - math.floor(bottom / px + 0.5 + TIE) * px
    if dx ~= 0 or dy ~= 0 then frame:SetPoint(src, target, dst, x - dx, y - dy) end
    -- the shift, as the engine's SnapPlacement keeps it: a dynamic group's
    -- centred rows add it back (the engine's onSnap places them again)
    frame._adSnapDX, frame._adSnapDY = dx, dy
    frame._adSnapW, frame._adSnapH = Plain(frame:GetWidth()), Plain(frame:GetHeight())
    if Anchor.onSnap then Anchor.onSnap(rec, frame) end
end

-- A match follows its target live (a group grows with its auras, a pips bar
-- with its maximum), not only at the next rebuild. Our own frames only: a
-- named frame is Blizzard's, and nothing of ours hooks it.
local matchers = {}   -- target frame -> { [source recId] = true }
local function FollowSize(rec, target)
    local set = matchers[target]
    if not set then
        set = {}
        matchers[target] = set
        target:HookScript("OnSizeChanged", function(t)
            for id in pairs(matchers[t]) do
                local r, f = Store.Get(id), sources[id]
                -- a source that moved to another target left a stale entry
                if r and f and f:IsShown() and Anchor.ResolveTarget(r) == t then
                    Matched(f, MatchSize(r, f, t))
                    SnapAnchored(r, f, t)
                end
            end
        end)
    end
    set[rec.id] = true
end

-- A spell pin draws over the button or icon it rides: the target's strata when
-- that is higher (not while the options window is open, which holds displays at
-- MEDIUM), and a level above the target's own layers.
local STRATA_RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
    FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
Anchor.ABOVE_TARGET = 10
local function RaiseOver(frame, target)
    local ts = Plain(target:GetFrameStrata())
    local fs = frame:GetFrameStrata()
    if ts and not Editing() and (STRATA_RANK[ts] or 0) > (STRATA_RANK[fs] or 0) then
        frame:SetFrameStrata(ts)
        fs = ts
        -- texts with a strata of their own keep it
        if NS.TextAnchor then NS.TextAnchor.Restrata(frame) end
    end
    local tl = Plain(target:GetFrameLevel())
    if ts == fs and type(tl) == "number" then
        local want = math.min(9000, tl + Anchor.ABOVE_TARGET)
        if (frame:GetFrameLevel() or 0) < want then frame:SetFrameLevel(want) end
    end
end
-- a pinned text's carrier draws over its target the same way (Core\AD_TextAnchor.lua)
Anchor.RaiseOver = RaiseOver

-- Places one source. Returns true when it anchored, false when the caller
-- should fall back to its own free placement.
function Anchor.Apply(rec, frame)
    if not (rec and frame) then return false end
    -- a pin on a Cooldown Manager icon holds where it is while the game locks
    -- its icons (12.2: cooldowns or auras secret); it looks again after
    if Anchor.IsEnabled(rec) and R(rec, "anchorTargetKind") == "cdm" then
        local SA = NS.SpellAnchor
        if SA and SA.Hold and SA.Hold() then return true end
    end
    -- a nameplate or the cursor never matches a size
    if Anchor.IsEnabled(rec) and IsPlateKind(rec) then
        UnpinMouse(frame)
        Matched(frame, nil, nil)
        return ApplyPlate(rec, frame)
    end
    if Anchor.IsEnabled(rec) and IsMouseKind(rec) then
        frame._adPlatePin = nil
        if frame._adPlateHid then
            frame._adPlateHid = nil
            frame:Show()
        end
        Matched(frame, nil, nil)
        return ApplyMouse(rec, frame)
    end
    -- anything else: this frame is on neither the cursor nor a nameplate
    UnpinMouse(frame)
    frame._adPlatePin = nil
    if frame._adPlateHid then
        frame._adPlateHid = nil
        frame:Show()
    end
    -- the first pick, else the first backup there (its kind decides the rest)
    local target, kind = Anchor.Effective(rec)
    -- free again: its owner gives it its own size
    if not target then
        Matched(frame, nil, nil)
        return false
    end
    frame:ClearAllPoints()
    frame:SetPoint(
        R(rec, "anchorSrcPoint") or DEFAULT_SRC,
        target,
        R(rec, "anchorDstPoint") or DEFAULT_DST,
        R(rec, "anchorOffsetX") or 0,
        R(rec, "anchorOffsetY") or 0)
    if SPELL_KIND[kind] then RaiseOver(frame, target) end
    local mw, mh
    if R(rec, "anchorMatchWidth") == true or R(rec, "anchorMatchHeight") == true then
        mw, mh = MatchSize(rec, frame, target)
        if not GAME_TARGET[kind] then FollowSize(rec, target) end
    end
    -- the final size before the snap, which measures the corner
    Matched(frame, mw, mh)
    SnapAnchored(rec, frame, target)
    return true
end

-- A spell pin, placed: on its target, else back at its own spot.
function Anchor.PlaceSpellPin(rec, frame)
    if Anchor.Apply(rec, frame) then return true end
    if freePlacer then freePlacer(rec, frame) end
    return false
end

-- Every shown bar that rides a spell's button or icon looks again
-- (Core\AD_SpellAnchor.lua asks after a bar or Cooldown Manager change).
function Anchor.ReapplySpellPins()
    for id, frame in pairs(sources) do
        local rec = Store.Get(id)
        if rec and frame:IsShown() and Anchor.IsEnabled(rec) and IsSpellKind(rec) then
            Anchor.PlaceSpellPin(rec, frame)
        end
    end
end

-- The spell finder's events and hooks follow the pins that exist.
function Anchor.SyncSpellPins()
    local SA = NS.SpellAnchor
    if not (SA and SA.Sync) then return end
    local wantAction, wantCDM = false, false
    for id in pairs(sources) do
        local rec = Store.Get(id)
        if rec and Anchor.IsEnabled(rec) then
            local kind = R(rec, "anchorTargetKind") or "group"
            if kind == "action" then wantAction = true end
            if kind == "cdm" then wantCDM = true end
        end
    end
    SA.Sync(wantAction, wantCDM)
end

-- Post-pass, run once the engine has built every frame and registered each
-- source: a target may not exist yet while its source is built (a later
-- layout, or later in the same rebuild). A target that is itself anchored is
-- placed first, so a match reads its final size, not the one its own match
-- is about to change.
function Anchor.ApplyAll()
    local done = {}
    local function Place(id, frame)
        if done[id] then return end
        done[id] = true
        local rec = Store.Get(id)
        if not (rec and frame.IsShown and frame:IsShown()) then return end
        -- whichever pick wins, it is placed first (backups too)
        for _, tid in ipairs(CandidateIds(rec)) do
            if sources[tid] then Place(tid, sources[tid]) end
        end
        Anchor.Apply(rec, frame)
    end
    for id, frame in pairs(sources) do Place(id, frame) end
    Anchor.SyncSpellPins()
end

-- Drag support: dragging an anchored thing edits its offsets, never its free
-- position, so it stays attached to its target.

local function PointXY(f, point)
    if not (f and f.GetLeft) then return nil end
    local l, b = Plain(f:GetLeft()), Plain(f:GetBottom())
    local w, h = Plain(f:GetWidth()), Plain(f:GetHeight())
    -- a secret rect (a nameplate, or anything pinned to one) has no point
    -- we may do math on
    if not (l and b and w and h) then return nil end
    local x = (point:find("LEFT") and l)
        or (point:find("RIGHT") and (l + w))
        or (l + w / 2)
    local y = (point:find("BOTTOM") and b)
        or (point:find("TOP") and (b + h))
        or (b + h / 2)
    return x, y
end
Anchor.PointXY = PointXY

function Anchor.SaveOffsets(rec, frame)
    -- A nameplate pick is placed with its offset sliders: the plate's rect
    -- can be secret, and the bar hides while this window is open.
    if IsPlateKind(rec) or (frame and frame._adPlatePin) then return false end
    -- the cursor: the offsets are typed; a drag (only possible while the
    -- window is open, when it sits at its own spot) moves that spot
    if IsMouseKind(rec) or (frame and frame._adMousePin) then return false end
    local target = Anchor.ResolveTarget(rec)
    if not target then return false end
    local sp = R(rec, "anchorSrcPoint") or DEFAULT_SRC
    local dp = R(rec, "anchorDstPoint") or DEFAULT_DST
    local sx, sy = PointXY(frame, sp)
    local tx, ty = PointXY(target, dp)
    if not (sx and tx) then return false end
    -- an offset counts in the frame's own units; the target may sit in a
    -- layout of another scale (or be the game's)
    local ts, fs = Plain(target:GetEffectiveScale()), Plain(frame:GetEffectiveScale())
    if ts and fs and fs > 0 then tx, ty = tx * ts / fs, ty * ts / fs end
    Store.SetOverride(rec, "anchor", "anchorOffsetX", math.floor(sx - tx + 0.5))
    Store.SetOverride(rec, "anchor", "anchorOffsetY", math.floor(sy - ty + 0.5))
    return true
end

-- Options support: one list builder, so every anchor dropdown offers the same
-- targets under the same legality checks (no self, no cycle).

local KIND_LABEL = { layout = "Layout", group = "Group", bar = "Bar", icon = "Icon" }
local PREFIX_WORD = KIND_LABEL

-- A bar kind with no place on screen (a wheel opens at the cursor) is no target.
function Anchor.Placeless(rec)
    local B = NS.Bars
    local K = rec and rec.type == "bar" and B and B.KINDS and B.KINDS[rec.barKind]
    return type(K) == "table" and K.noHolder == true
end

-- The layout a record sits in (its group's, else its own); a layout is its own.
local function LayoutOf(r)
    if r.type == "layout" then return r end
    local g = r.groupId and Store.Get(r.groupId)
    return Store.Get((g and g.layoutId) or r.layoutId)
end

-- Another layout that does not load on this character: its items are nothing
-- to anchor to here.
function Anchor.OffLayout(rec, other)
    local lay = LayoutOf(other)
    if not lay or lay == LayoutOf(rec) or type(lay.c) ~= "table" then return false end
    return not Store.IsLoaded(lay)
end

-- A grouped icon is picked on screen (Pick Frame), so the list holds only the
-- ones rec already uses, each with its group's name: a list of every icon in
-- every group would bury the rest. Items of a layout that does not load here
-- are left out, unless rec already uses one.
function Anchor.TargetChoices(rec, kind)
    local out = {}
    if not (rec and Store.EachRecord) then return out end
    local mine = {}
    for _, tid in ipairs(CandidateIds(rec)) do mine[tid] = true end
    Store.EachRecord(function(id, other)
        local grouped = kind == "icon" and other.groupId ~= nil
        if id ~= rec.id and other.type == kind
            and (not grouped or mine[id])
            and (mine[id] or not Anchor.OffLayout(rec, other))
            and not Anchor.Placeless(other)
            and not Anchor.CreatesCycle(rec.id, other) then
            local text = other.name or ((KIND_LABEL[kind] or "Record") .. " " .. id)
            local g = grouped and Store.Get(other.groupId)
            if g and g.name then text = text .. " (" .. g.name .. ")" end
            out[#out + 1] = { value = id, text = text }
        end
    end)
    table.sort(out, function(a, b) return (a.text or "") < (b.text or "") end)
    return out
end

-- One-pick target selection: an anchor is one choice, not enable, kind and
-- target on three rows. Every anchor panel lists and writes picks through
-- these, so no family can drift from another.

local PREFIX = { group = "Group", bar = "Bar", icon = "Icon", layout = "Layout" }
local PICK_ORDER = { "group", "bar", "icon", "layout" }
-- The picks that name no record, in list order. Only bars offer the plate: a
-- bar's runtime is guarded against a secret rect, and an icon's glows and
-- text scaling are not.
local SPECIAL_PICKS = {
    { value = "nameplate", text = "Target's nameplate" },
    { value = "mouse", text = "Mouse cursor" },
    { value = "action", text = "Action bar button (by spell)" },
    { value = "cdm", text = "Cooldown Manager icon (by spell)" },
}

-- everything this record may legally anchor to, in one flat list
function Anchor.PickList(rec)
    local items = { { value = "none", text = "None (free position)" } }
    if not rec then return items end
    for _, s in ipairs(SPECIAL_PICKS) do
        if Anchor.Allows(rec, s.value) then items[#items + 1] = { value = s.value, text = s.text } end
    end
    for _, kind in ipairs(PICK_ORDER) do
        if Anchor.Allows(rec, kind) then
            for _, it in ipairs(Anchor.TargetChoices(rec, kind)) do
                items[#items + 1] = {
                    value = kind .. ":" .. it.value,
                    text = (PREFIX[kind] or "?") .. ":  " .. (it.text or ""),
                }
            end
        end
    end
    if Anchor.Allows(rec, "frame") then
        items[#items + 1] = { value = "frame", text = "Named frame..." }
    end
    return items
end

-- A backup's choices: None, the records rec may pick and Named frame.
function Anchor.BackupList(rec)
    local out = { { value = "none", text = "None" } }
    for _, it in ipairs(Anchor.PickList(rec)) do
        local kind = it.value:match("^(%a+):%d+$")
        if (kind and Anchor.BACKUP_KINDS[kind]) or it.value == "frame" then out[#out + 1] = it end
    end
    return out
end

function Anchor.BackupGet(rec, i)
    local v = rec and R(rec, "anchorBackup" .. i)
    if type(v) ~= "string" or v == "" then return "none" end
    return v
end

-- None clears the backup and every one after it, so the list never has a gap.
function Anchor.BackupSet(rec, i, v)
    if not rec then return end
    if v == nil or v == "none" then
        for j = i, Anchor.BACKUPS do
            Store.SetOverride(rec, "anchor", "anchorBackup" .. j, "")
            Store.SetOverride(rec, "anchor", "anchorBackup" .. j .. "Frame", "")
        end
        return
    end
    if v ~= "frame" then
        local kind = tostring(v):match("^(%a+):%d+$")
        if not (kind and Anchor.BACKUP_KINDS[kind] and Anchor.Allows(rec, kind)) then return end
    elseif not Anchor.Allows(rec, "frame") then
        return
    end
    Store.SetOverride(rec, "anchor", "anchorBackup" .. i, v)
end

-- The panel's slots: 1 is the first pick, 2..4 the ones after it. The list
-- never has a gap.
Anchor.SLOTS = Anchor.BACKUPS + 1

-- the field holding slot s's frame name (or, first, a spell pin's spell)
function Anchor.SlotNameKey(s)
    if s == 1 then return "anchorTargetFrame" end
    return "anchorBackup" .. (s - 1) .. "Frame"
end

-- slot s as (pick value, frame name)
function Anchor.SlotGet(rec, s)
    local v = (s == 1) and Anchor.PickGet(rec) or Anchor.BackupGet(rec, s - 1)
    local n = rec and R(rec, Anchor.SlotNameKey(s))
    return v, (type(n) == "string") and n or ""
end

-- the slots in use: the first, then each set one after it
function Anchor.SlotCount(rec)
    if not (rec and Anchor.BackupsOK(rec)) then return 1 end
    local n = 1
    for i = 1, Anchor.BACKUPS do
        if Anchor.BackupGet(rec, i) == "none" then break end
        n = i + 1
    end
    return n
end

-- the first slot takes any pick, the others a record or a named frame
function Anchor.SlotTakes(rec, s, v)
    if not (rec and v) then return false end
    if s == 1 then return true end
    if v == "frame" then return Anchor.Allows(rec, "frame") end
    local kind = tostring(v):match("^(%a+):%d+$")
    return kind ~= nil and Anchor.BACKUP_KINDS[kind] == true and Anchor.Allows(rec, kind)
end

-- Writes slot s; name (optional) is its frame name. A first pick that can
-- have no list (none, the cursor, the nameplate) clears the others, so none
-- waits hidden behind it.
function Anchor.SlotSet(rec, s, v, name)
    if not Anchor.SlotTakes(rec, s, v) then return false end
    if s == 1 then
        Anchor.PickSet(rec, v)
        if name ~= nil and GAME_TARGET[v] then
            Store.SetOverride(rec, "anchor", "anchorTargetFrame", name)
        end
        if not Anchor.BackupsOK(rec) then Anchor.BackupSet(rec, 1, "none") end
        return true
    end
    Store.SetOverride(rec, "anchor", "anchorBackup" .. (s - 1), v)
    if name ~= nil then Store.SetOverride(rec, "anchor", Anchor.SlotNameKey(s), name) end
    return true
end

-- Swaps two slots; false when one cannot hold the other's pick (a spell pin
-- stays first).
function Anchor.SlotSwap(rec, a, b)
    local va, na = Anchor.SlotGet(rec, a)
    local vb, nb = Anchor.SlotGet(rec, b)
    if not (Anchor.SlotTakes(rec, a, vb) and Anchor.SlotTakes(rec, b, va)) then return false end
    Anchor.SlotSet(rec, a, vb, nb)
    Anchor.SlotSet(rec, b, va, na)
    return true
end

-- Takes slot s out; the ones after it move up. The last one gone, it uses
-- its own position.
function Anchor.SlotRemove(rec, s)
    if not rec then return end
    local n = Anchor.SlotCount(rec)
    if s < 1 or s > n then return end
    if n == 1 then
        Anchor.SlotSet(rec, 1, "none")
        return
    end
    for j = s, n - 1 do
        local v, nm = Anchor.SlotGet(rec, j + 1)
        Anchor.SlotSet(rec, j, v, nm)
    end
    Anchor.BackupSet(rec, n - 1, "none")
end

-- What slot s offers: every pick for the first, records and Named frame for
-- the others, never a record another slot already holds.
function Anchor.SlotChoices(rec, s)
    local out = {}
    if not rec then return out end
    local used = {}
    for j = 1, Anchor.SlotCount(rec) do
        if j ~= s then
            local v = Anchor.SlotGet(rec, j)
            if v ~= "frame" then used[v] = true end
        end
    end
    local list = (s == 1) and Anchor.PickList(rec) or Anchor.BackupList(rec)
    for _, it in ipairs(list) do
        if not used[it.value] and (s == 1 or it.value ~= "none") then out[#out + 1] = it end
    end
    return out
end

-- Adds a slot at the end: the first record no slot holds, else a named frame
-- to fill in. False when the list is full or can have no more.
function Anchor.SlotAdd(rec)
    if not (rec and Anchor.BackupsOK(rec)) then return false end
    local n = Anchor.SlotCount(rec)
    if n >= Anchor.SLOTS then return false end
    local pick = "frame"
    for _, it in ipairs(Anchor.SlotChoices(rec, n + 1)) do
        if it.value ~= "frame" then
            pick = it.value
            break
        end
    end
    return Anchor.SlotSet(rec, n + 1, pick, "")
end

-- One slot's word for its row: "use" (it holds the record now), "there" (on
-- screen, after the one in use) or "away"; nil while nothing is anchored.
function Anchor.SlotState(rec, s)
    if not (rec and Anchor.IsEnabled(rec)) then return nil end
    local t, _, n = Anchor.Effective(rec)
    if t and n == s - 1 then return "use" end
    if s == 1 then return "away" end
    local k, id, nm = Anchor.Backup(rec, s - 1)
    if k and PickTarget(rec, k, id, nm) then return "there" end
    return "away"
end

function Anchor.PickGet(rec)
    if not (rec and Anchor.IsEnabled(rec)) then return "none" end
    local kind = R(rec, "anchorTargetKind") or "group"
    if NO_ID[kind] then return kind end
    local id = R(rec, "anchorTargetId") or 0
    if id == 0 then return "none" end
    return kind .. ":" .. id
end

-- One setter writes all three fields, so a pick never lands half-applied.
function Anchor.PickSet(rec, v)
    if not rec then return end
    if v == nil or v == "none" then
        Store.SetOverride(rec, "anchor", "anchorEnabled", false)
        return
    end
    if NO_ID[v] then
        if not Anchor.Allows(rec, v) then return end
        -- a frame name and a spell list share anchorTargetFrame: a switch
        -- between those kinds starts it empty
        local old = R(rec, "anchorTargetKind") or "group"
        if old ~= v and GAME_TARGET[old] and GAME_TARGET[v] then
            Store.SetOverride(rec, "anchor", "anchorTargetFrame", "")
        end
        Store.SetOverride(rec, "anchor", "anchorEnabled", true)
        Store.SetOverride(rec, "anchor", "anchorTargetKind", v)
        return
    end
    local kind, id = tostring(v):match("^(%a+):(%d+)$")
    if not kind or not PREFIX[kind] or not Anchor.Allows(rec, kind) then return end
    Store.SetOverride(rec, "anchor", "anchorEnabled", true)
    Store.SetOverride(rec, "anchor", "anchorTargetKind", kind)
    Store.SetOverride(rec, "anchor", "anchorTargetId", tonumber(id))
end

-- The Arc Auras frames Pick Frame can offer for rec (UI\AD_FramePicker.lua),
-- as frame -> { value, text } in PickList's words, for every target rec may
-- pick. rec's own frame and a target that would close a loop map to { why }
-- instead, so the picker stops there rather than walking on to the layout
-- behind. A grouped icon is marked member: its walk goes on to its group,
-- which stays the click, and offers the icon as the Shift-click.
function Anchor.PickFrames(rec)
    local map = {}
    if not (rec and Store.EachRecord) then return map end
    for _, kind in ipairs(PICK_ORDER) do
        local get = providers[kind]
        if get and Anchor.Allows(rec, kind) then
            Store.EachRecord(function(id, other)
                if other.type ~= kind then return end
                local f = get(id)
                if not f then return end
                local it
                if id == rec.id then
                    it = { why = "self" }
                elseif Anchor.CreatesCycle(rec.id, other) then
                    it = { why = "loop" }
                else
                    it = { value = kind .. ":" .. id,
                        text = PREFIX[kind] .. ":  " .. (other.name or ((KIND_LABEL[kind] or "Record") .. " " .. id)) }
                end
                it.member = (kind == "icon" and other.groupId ~= nil) or nil
                map[f] = it
            end)
        end
    end
    return map
end

function Anchor.IsFramePick(rec)
    return rec ~= nil and Anchor.IsEnabled(rec)
        and (R(rec, "anchorTargetKind") or "group") == "frame"
end

function Anchor.IsPlatePick(rec)
    return rec ~= nil and Anchor.IsEnabled(rec) and IsPlateKind(rec)
end

function Anchor.IsMousePick(rec)
    return rec ~= nil and Anchor.IsEnabled(rec) and IsMouseKind(rec)
end

function Anchor.IsSpellPick(rec)
    return rec ~= nil and Anchor.IsEnabled(rec) and IsSpellKind(rec)
end

-- Everything anchored to this record, sorted by name. Ids are unique across
-- record types, so the target id alone identifies the link.
function Anchor.DependentsOf(rec)
    local out = {}
    if not (rec and Store.EachRecord) then return out end
    Store.EachRecord(function(id, other)
        if id ~= rec.id then
            -- its first pick or a backup
            for _, tid in ipairs(CandidateIds(other)) do
                if tid == rec.id then
                    out[#out + 1] = other
                    break
                end
            end
        end
    end)
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

-- The panel's words, as drawn: the addon's in the client's language, one
-- whole line per case with the name filled in (NS.AT read late: a core-only
-- load has no theme).
local function Tr(s)
    local AT = NS.AT
    if AT and AT.Tr then return AT.Tr(s) end
    return s
end

-- a slot's words: "Bar: Mana", "Frame: ElvUF_Player", "Action button: Moonfire"
local function TargetWords(kind, id, name)
    if kind == "frame" then return Tr("Frame: %s"):format(name or "?") end
    local t = Store.Get(id or 0)
    return Tr("%s: %s"):format(Tr(PREFIX_WORD[kind] or ""), (t and t.name) or "?")
end
function Anchor.SlotWords(rec, s)
    if s == 1 then
        local kind = R(rec, "anchorTargetKind") or "group"
        if SPELL_KIND[kind] then
            local SA = NS.SpellAnchor
            local p = SA and SA.Parse(R(rec, "anchorTargetFrame"))
            local what = Tr((kind == "action") and "Action button" or "Cooldown Manager icon")
            if p and p.cid then return Tr("%s: cooldown ID %s"):format(what, p.cid) end
            if p then return Tr("%s: %s"):format(what, SA.NameOf(p.list[1]) or Tr("spell %s"):format(p.list[1])) end
            return what
        end
        return TargetWords(kind, R(rec, "anchorTargetId"), R(rec, "anchorTargetFrame"))
    end
    local k, id, n = Anchor.Backup(rec, s - 1)
    if not k then return nil end
    return TargetWords(k, id, n)
end

-- a one-line summary for the panel: what this is actually pinned to now
function Anchor.DescribePick(rec)
    if not (rec and Anchor.IsEnabled(rec)) then
        return Tr("Free: it sits at its own Position.")
    end
    -- a list: which slot holds it, and the ones before it that are away
    if Anchor.SlotCount(rec) > 1 then
        local t, _, n = Anchor.Effective(rec)
        if not t then return Tr("None of its anchors is there: it sits at its own Position.") end
        local line = Tr("On anchor %d, %s."):format(n + 1, Anchor.SlotWords(rec, n + 1) or "?")
        if n == 1 then return line .. " " .. Tr("Anchor 1 is not there.") end
        if n > 1 then return line .. " " .. Tr("Anchors 1 to %d are not there."):format(n) end
        return line
    end
    if Anchor.IsPlatePick(rec) then
        if Editing() then
            return Tr("Pins to your target's nameplate. The preview above shows it on a stand-in; place it with the offsets.")
        end
        if Anchor.TargetPlate() then
            return Tr("Pinned to your target's nameplate. Place it with the offsets below.")
        end
        return Tr("Pins to your target's nameplate. Nothing targeted now: hidden while you play.")
    end
    if Anchor.IsMousePick(rec) then
        if Editing() then
            return Tr("Follows your cursor while you play, and stays put while this window is open. My point and the offsets set its place by the cursor.")
        end
        return Tr("Follows your mouse cursor.")
    end
    if Anchor.IsSpellPick(rec) then
        local SA = NS.SpellAnchor
        local p = SA and SA.Parse(R(rec, "anchorTargetFrame"))
        if not p then return Tr("No spell entered yet, so it stays at its own spot.") end
        local t = Anchor.ResolveTarget(rec)
        if p.cid then
            if R(rec, "anchorTargetKind") ~= "cdm" then
                return Tr("A cooldown ID names a Cooldown Manager icon, so it stays at its own spot.")
            end
            if t then return Tr("On the Cooldown Manager icon with cooldown ID %s."):format(p.cid) end
            return Tr("No Cooldown Manager icon with cooldown ID %s is shown now, so it stays at its own spot."):format(p.cid)
        end
        local nm = SA.NameOf(p.list[1]) or Tr("spell %s"):format(p.list[1])
        if R(rec, "anchorTargetKind") == "action" then
            if t then
                local n = t.GetName and t:GetName()
                if Secret(n) or type(n) ~= "string" then n = nil end
                if n then return Tr("On the action button holding %s (%s)."):format(nm, n) end
                return Tr("On the action button holding %s."):format(nm)
            end
            return Tr("%s is not on a shown action button now, so it stays at its own spot."):format(nm)
        end
        if t then return Tr("On the Cooldown Manager icon for %s."):format(nm) end
        return Tr("%s is not in your Cooldown Manager now, so it stays at its own spot."):format(nm)
    end
    if Anchor.IsFramePick(rec) then
        local n = R(rec, "anchorTargetFrame")
        if type(n) ~= "string" or n == "" then
            return Tr("Named frame: no name entered yet, so it stays free.")
        end
        local why = Anchor.FrameProblem(_G[n])
        if why == "missing" then return Tr("No frame called %s exists, so it stays free."):format(n) end
        if why == "plate" then return Tr("%s is a nameplate, so it stays free."):format(n) end
        if why then return Tr("The game protects %s, so it stays free."):format(n) end
        local t = Anchor.ResolveTarget(rec)
        if t == nil then return Tr("%s is hidden now, so it stays free."):format(n) end
        local shown = t:IsShown()
        if not Secret(shown) and not shown then
            return Tr("Anchored to the frame %s. It is hidden now, so this stays where it sits."):format(n)
        end
        return Tr("Anchored to the frame %s."):format(n)
    end
    local t = Store.Get(R(rec, "anchorTargetId") or 0)
    if not t then return Tr("That anchor target no longer exists, so it stays free.") end
    return Tr("Anchored to %s."):format(t.name or Tr("it"))
end

-- /arcui plate: what the nameplate pin sees on this client, including whether
-- the plate's position and width read secret. Returns the readout's lines.
function Anchor.PlateReport()
    local function Say(v)
        if issecretvalue and issecretvalue(v) then return "secret" end
        return tostring(v)
    end
    local out = {}
    local plate = Anchor.TargetPlate()
    out[#out + 1] = "target nameplate: " .. (plate and "found" or "none")
    if plate then
        out[#out + 1] = "  its position hidden by the game: "
            .. Say(plate.IsAnchoringSecret and plate:IsAnchoringSecret())
        out[#out + 1] = "  its width readable: " .. Say(Plain(plate:GetWidth()) ~= nil)
    end
    local n = 0
    for id, frame in pairs(sources) do
        local rec = Store.Get(id)
        if rec and Anchor.IsPlatePick(rec) then
            n = n + 1
            local state = (frame._adPlatePin and "pinned")
                or (frame:IsShown() and "at its own spot")
                or (Editing() and "hidden while the options window is open")
                or "hidden"
            out[#out + 1] = "  " .. (rec.name or ("bar " .. id)) .. ": " .. state
                .. ", position hidden " .. Say(frame.IsAnchoringSecret and frame:IsAnchoringSecret())
                .. ", width readable " .. Say(Plain(frame:GetWidth()) ~= nil)
        end
    end
    out[#out + 1] = "bars set to the target's nameplate: " .. n
    return out
end

-- A load rule that turns (a form, combat) changes which pick of a list is there:
-- each list re-places when its pick changed, nothing else moves.
function Anchor.RecheckLists()
    for id, frame in pairs(sources) do
        local rec = Store.Get(id)
        if rec and frame.IsShown and frame:IsShown() and Anchor.BackupsOK(rec) and Anchor.Backup(rec, 1) then
            local t = Anchor.Effective(rec)
            if t ~= frame._adListPick then
                frame._adListPick = t
                Anchor.Apply(rec, frame)
            end
        end
    end
end
if NS.Events and NS.Events.OnMessage then
    NS.Events.OnMessage("AD_VISIBILITY", "adanchor_list", function() Anchor.RecheckLists() end)
end

-- The game's own option flips the Cooldown Manager too: pins on its icons re-place.
if NS.Events and NS.Events.On
    and not (C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid("CVAR_UPDATE")) then
    NS.Events.On("CVAR_UPDATE", "adanchor_cdm", function(_, name)
        if name == "cooldownViewerEnabled" and NS.LayoutEngine and NS.LayoutEngine.QueueRebuild then
            NS.LayoutEngine.QueueRebuild()
        end
    end)
end
