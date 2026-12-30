-- Arc Auras, all rights reserved: do not copy or adapt this code into another addon without permission.
-- Group Buff icons: how many in your party or raid have a buff (any rank the
-- icon lists). Between pulls the count is read and shown as have / total; in
-- combat buffs read secret, so the count stops and the icon steps aside.
-- With "Show in combat" the count goes on for a buff the game leaves readable
-- (retail's raid buffs); any other the game draws instead, with no number.
-- Remind while Nobody has it: a buff you keep on one member (a beacon, a
-- shield, a soulstone) shows while no one in the group carries it.
-- Called through Driver.Attach / Detach / Refeed in AD_DriverCooldown.
local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("DriverGroupBuff") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("DriverGroupBuff") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store = NS.Store
local Events = NS.Events
local Factory = NS.Factory

local GB = {}
NS.DriverGroupBuff = GB

-- the client's words; English while the theme is not loaded
local function Tr(s)
    local AT = NS.AT
    return AT and AT.Tr and AT.Tr(s) or s
end

GB.EVENTS = { "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION",
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
-- What moves the count: heard only while it is read, so in combat only for an
-- icon whose count goes on (GB.SyncListen).
GB.COUNT_EVENTS = { "UNIT_AURA", "UNIT_HEALTH" }
-- A raid layer holds this many members, each owning every PER-th stripe of
-- its icon, so one member's lack shows the whole icon, faint.
GB.PER = 5
-- A stripe's height in UI units.
GB.STRIPE = 2
-- Secrecy can lift a moment after combat ends: the count is read again then.
GB.RETRY = { 0.5, 2 }
-- Seconds between two reads in combat, where a raid's buffs never stand still.
GB.PACE = 0.25
GB.attached = {}   -- [iconId] = { rec, frame, roster, state, have, total, sets, slotsSig }
GB.sets = {}       -- [iconId] = { party = set, raid = set }, kept: engine frames cannot go
GB.dirty = {}      -- units whose buffs changed since the last flush
GB.full = false    -- a whole recount is due
GB.dead = {}       -- [unit] = the last dead read, so only a death or a revive recounts
GB.inCombat = InCombatLockdown() and true or false

local UNIT_OK = { player = true }
for i = 1, 4 do UNIT_OK["party" .. i] = true end
for i = 1, 40 do UNIT_OK["raid" .. i] = true end

-- the same members as unit lists: a nameplate's auras or health never reach Lua
local GROUP_UNITS = {}
for u in pairs(UNIT_OK) do GROUP_UNITS[#GROUP_UNITS + 1] = u end
table.sort(GROUP_UNITS)

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function AurasSecret()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local v = C_Secrets.ShouldAurasBeSecret()
    if not Plain(v) then return true end
    return v == true
end

-- the buff's IDs as its containers watch them: your rank of each too
function GB.IDs(rec)
    return Store.TrackedAuraIDs(rec.driver or {})
end

-- The IDs the game lets anyone read in combat, or nil when its count cannot go
-- on. A hidden ID that shares an open one's name is only a copy the name search
-- brought along; a hidden buff of another name would read as missing.
function GB.OpenIDs(rec)
    local S = C_Secrets
    local never = Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret
    if not (S and S.GetSpellAuraSecrecy and never) then return nil end
    local open, shut, named = {}, {}, {}
    for _, id in ipairs(GB.IDs(rec)) do
        local free = S.GetSpellAuraSecrecy(id) == never
        if free and S.ShouldSpellAuraBeSecret then
            local now = S.ShouldSpellAuraBeSecret(id)
            free = Plain(now) and now ~= true
        end
        local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        if free then
            open[#open + 1] = id
            if name then named[name] = true end
        else
            shut[#shut + 1] = name or false
        end
    end
    if #open == 0 then return nil end
    for _, name in ipairs(shut) do
        if not named[name] then return nil end
    end
    return open
end

-- Show in combat on, and a buff the game leaves readable: the IDs its count
-- goes on with through a fight. Else nil.
function GB.Live(rec)
    if Store.Resolve(rec, "groupBuff", "combatShow") ~= true then return nil end
    return GB.OpenIDs(rec)
end

function GB.AnyLive()
    for _, a in pairs(GB.attached) do
        if GB.Live(a.rec) then return true end
    end
    return false
end

-- Remind while nobody has it (a buff kept on one member), else while anyone lacks it.
function GB.Nobody(rec) return Store.Resolve(rec, "groupBuff", "remind") == "nobody" end

-- Whose copy counts: nil (anyone), "mine" or "others", as an aura icon's Cast by.
function GB.Caster(rec)
    local c = rec.driver and rec.driver.caster
    if c == "mine" or c == "others" then return c end
    return nil
end

-- The classes it counts (groupBuff.trackClasses): a set of class tags, or nil
-- for every class. Each stored string is parsed once.
local picks = {}
function GB.Pick(rec)
    local v = Store.Resolve(rec, "groupBuff", "trackClasses")
    if type(v) ~= "string" or v == "" then return nil end
    local set = picks[v]
    if set == nil then
        set = {}
        for tag in v:gmatch("%u+") do set[tag] = true end
        if next(set) == nil then set = false end
        picks[v] = set
    end
    return set or nil
end

local function Text(v)
    if not Plain(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- Each member's class, kept per unit: read where the game shows it (between
-- pulls, and in the open world), so a name hidden in combat never drops or
-- swaps a member. [unit] = { guid, class, self }
GB.member = {}

local function MyGUID() return Text(UnitGUID and UnitGUID("player")) end

-- Reads a member only when the unit names someone new; nothing readable keeps
-- what the place held (an instance hides names in combat).
local function ReadMember(u, me)
    local g = Text(UnitGUID and UnitGUID(u))
    local m = GB.member[u]
    if g and m and m.guid == g and m.class then return end
    local tag
    if u == "player" then
        tag = Text(Store.ClassTag and Store.ClassTag())
    else
        local _, t = UnitClass(u)
        tag = Text(t)
    end
    if not (g or tag) then return end
    GB.member[u] = { guid = g, class = tag, self = u == "player" or (g ~= nil and g == me) }
end

-- The roster moved: only members who changed are read; a place no one holds is forgotten.
function GB.ReadMembers()
    local units = GB.Units()
    if not units then return end
    local me, here = MyGUID(), {}
    for _, u in ipairs(units) do
        here[u] = true
        ReadMember(u, me)
    end
    for u in pairs(GB.member) do
        if not here[u] then GB.member[u] = nil end
    end
end

-- Any icon with a class pick: only then are members' classes read at all.
function GB.NeedClasses()
    for _, a in pairs(GB.attached) do
        if GB.Pick(a.rec) then return true end
    end
    return false
end

-- Counted by the class pick: everyone with no pick; else a member whose kept
-- class is lit, or you with Always include yourself. A member whose class was
-- never read (joined mid-fight with a hidden name) stays out until it is.
function GB.Allowed(rec, unit)
    local pick = GB.Pick(rec)
    if not pick then return true end
    local m = GB.member[unit]
    if not (m and m.class) and not GB.inCombat then
        ReadMember(unit, MyGUID())
        m = GB.member[unit]
    end
    if not m then return false end
    if m.self and Store.Resolve(rec, "groupBuff", "includeSelf") == true then return true end
    return m.class ~= nil and pick[m.class] == true
end

-- The group now: a raid's raid1..N (you among them), else you and party1-4;
-- nil while the roster reads secret. Second value: a raid.
function GB.Units()
    local raid = IsInRaid and IsInRaid() or false
    if not Plain(raid) then return nil end
    local out = {}
    if raid then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        if not Plain(n) then return nil end
        for i = 1, math.min(40, n) do out[i] = "raid" .. i end
    else
        out[1] = "player"
        local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
        if not Plain(n) then return nil end
        for i = 1, math.min(4, n) do out[#out + 1] = "party" .. i end
    end
    return out, raid == true
end

-- Counted: there, online and alive. nil while any of it reads secret.
function GB.Counted(unit)
    local ex = UnitExists(unit)
    if not Plain(ex) then return nil end
    if not ex then return false end
    local on, dead = UnitIsConnected(unit), UnitIsDeadOrGhost(unit)
    if not (Plain(on) and Plain(dead)) then return nil end
    return on == true and not dead
end

-- Carries any of the ids (cast as `caster` wants): true or false, nil while
-- the answer is secret.
function GB.Has(unit, ids, caster)
    local get = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    if not get then return nil end
    for _, id in ipairs(ids) do
        local a = get(unit, id)
        if a ~= nil then
            if not Plain(a) then return nil end
            if caster == nil then return true end
            local mine = a.isFromPlayerOrPlayerPet
            if not Plain(mine) then return nil end
            if (mine == true) == (caster == "mine") then return true end
        end
    end
    return false
end

-- How a count reads now: every ID while buffs read plain, the open ones alone
-- while they are hidden, nil when nothing can be read.
local function Plan(a)
    local open, hidden = GB.Live(a.rec), AurasSecret()
    if hidden and not open then return nil end
    return { ids = GB.IDs(a.rec), open = open, hidden = hidden, caster = GB.Caster(a.rec) }
end

-- One member's state: "has", "lacks", "out" (not counted), or nil (secret).
-- a.blind: who was last seen with a hidden copy alone. No fight shows that copy,
-- so they keep it until one does not.
local function Read(a, unit, p)
    local c = GB.Counted(unit)
    if c == nil then return nil end
    if not c or not GB.Allowed(a.rec, unit) then return "out" end
    local h = GB.Has(unit, p.open or p.ids, p.caster)
    if h == nil then return nil end
    if h then
        a.blind[unit] = nil
    elseif p.hidden then
        h = a.blind[unit] == true
    elseif p.open then
        h = GB.Has(unit, p.ids, p.caster)
        if h == nil then return nil end
        a.blind[unit] = h or nil
    end
    return h and "has" or "lacks"
end

local function Tally(a)
    local have, total = 0, 0
    for _, u in ipairs(a.roster) do
        local s = a.state[u]
        if s == "has" then have, total = have + 1, total + 1
        elseif s == "lacks" then total = total + 1 end
    end
    a.have, a.total = have, total
end

-- The whole group read again; a secret answer keeps the last count.
function GB.Recount(a)
    local p = Plan(a)
    local units = p and GB.Units()
    if not units or #p.ids == 0 then return end
    local state = {}
    for _, u in ipairs(units) do
        local s = Read(a, u, p)
        if s == nil then return end
        state[u] = s
    end
    a.roster, a.state = units, state
    Tally(a)
end

-- Only the members whose buffs changed. True when the count moved.
function GB.Update(a, dirty)
    if not a.roster or (GB.inCombat and not GB.Live(a.rec)) then return false end
    local p = Plan(a)
    if not p then return false end
    local any = false
    for u in pairs(dirty) do
        if a.state[u] ~= nil then
            local s = Read(a, u, p)
            if s == nil then break end
            if a.state[u] ~= s then
                a.state[u] = s
                any = true
            end
        end
    end
    if any then Tally(a) end
    return any
end

-- The count's words, as groupBuff.countShows picks: have / total, how many
-- lack it, or have.
function GB.CountText(rec, have, total)
    local shows = Store.Resolve(rec, "groupBuff", "countShows")
    if shows == "missing" then return tostring(total - have) end
    if shows == "have" then return tostring(have) end
    return have .. "/" .. total
end

-- The editor preview's stand-in count: four of five.
function GB.SampleText(rec) return GB.CountText(rec, 4, 5) end

-- The icon: its count between pulls, and its two states (someone lacks it,
-- everyone has it; or nobody has it, someone has it). In combat the holder
-- steps aside for the layers, unless its count goes on.
function GB.Paint(a)
    local rec, f = a.rec, a.frame
    local aside = GB.inCombat and not GB.Live(rec)
    f._adGBHidden = aside or nil
    local text = ""
    if not aside and a.total and Store.Resolve(rec, "text", "stackText") ~= false then
        text = GB.CountText(rec, a.have, a.total)
    end
    f.stackText:SetText(text)
    local all = a.total ~= nil and a.have >= a.total
    if GB.Nobody(rec) then all = a.total ~= nil and a.have > 0 end
    Factory.SetState(f, rec, all, all)
    GB.SyncLayers(a)
end

function GB.Feed(a)
    GB.Recount(a)
    GB.Paint(a)
end

function GB.Flush()
    local full, dirty = GB.full, GB.dirty
    GB.full, GB.dirty = false, {}
    GB.readAt = GetTime()
    if full and GB.NeedClasses() then GB.ReadMembers() end
    for _, a in pairs(GB.attached) do
        local all = full or not a.roster
        local moved = false
        if all then GB.Recount(a) else moved = GB.Update(a, dirty) end
        -- a fight paints only what moved
        if all or moved or not GB.inCombat then GB.Paint(a) end
    end
end

-- In combat a member's change waits out GB.PACE since the last read; the first
-- one after a pause is read at once.
function GB.Mark(unit)
    if unit then GB.dirty[unit] = true else GB.full = true end
    if unit and GB.inCombat then
        local now = GetTime()
        local wait = (GB.readAt or 0) + GB.PACE - now
        if wait > 0 then
            if GB.due and now < GB.due + 1 then return end
            C_Timer.After(wait, function()
                GB.due = nil
                Events.Coalesce("adgb_flush", GB.Flush)
            end)
            GB.due = now + wait
            return
        end
    end
    Events.Coalesce("adgb_flush", GB.Flush)
end

-- The combat layers
-- Built out of combat and kept for the icon's life; no one who is not there reads as missing.

local function Eraser(parent, drawLayer)
    local t = parent:CreateTexture(nil, drawLayer or "BACKGROUND", nil, drawLayer and 7 or -8)
    t:SetColorTexture(0, 0, 0, 0)
    t:SetBlendMode("DISABLE")
    return t
end

-- A member's share: the whole layer, or its stripes (every PER-th, from its
-- place k), laid on `anchor`. box: the layer's height, and how far its look
-- reaches past it (mx across, my up and down), all of which the share covers.
-- `pool` keeps the textures.
local BOX0 = { h = 36, mx = 0, my = 0 }
local function LayShare(pool, parent, anchor, kind, k, box, drawLayer)
    local mx, my = box.mx or 0, box.my or 0
    local n = 0
    if kind == "party" then
        n = 1
        local t = pool[1] or Eraser(parent, drawLayer)
        pool[1] = t
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", anchor, "TOPLEFT", -mx, my)
        t:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", mx, -my)
        t:Show()
    else
        local s = GB.STRIPE
        local h = box.h + 2 * my
        local j = k - 1
        while j * s < h do
            n = n + 1
            local t = pool[n] or Eraser(parent, drawLayer)
            pool[n] = t
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", anchor, "TOPLEFT", -mx, my - j * s)
            t:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", mx, my - j * s)
            t:SetHeight(math.min(s, h - j * s))
            t:Show()
            j = j + GB.PER
        end
    end
    for i = n + 1, #pool do pool[i]:Hide() end
end

-- The set this icon needs: per member ("party" whole layers, "raid"
-- stripes) while anyone lacks it, or one layer every member wipes
-- ("anyParty", "anyRaid") while it reminds of nobody.
function GB.KindFor(rec, raid)
    if GB.Nobody(rec) then return raid and "anyRaid" or "anyParty" end
    return raid and "raid" or "party"
end
local function ShareOf(kind) return (kind == "raid") and "raid" or "party" end

local function IsAccessible(b)
    local DA = NS.DriverAura
    if DA and DA.IsAccessible then return DA.IsAccessible(b) end
    return b ~= nil
end

-- Its engine button's level is set outright: children keep theirs when the layer's level moves.
local function StyleButton(slot, layer, set)
    local b = slot.button
    if not (b and IsAccessible(b)) then return false end
    local st = layer.stage
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", st, "TOPLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", st, "BOTTOMRIGHT", 0, 0)
    b:SetFrameStrata(st:GetFrameStrata())
    b:SetFrameLevel(st:GetFrameLevel() + 2)
    slot.share = slot.share or {}
    LayShare(slot.share, b, b, ShareOf(set.kind), slot.k, set.box or BOX0)
    return true
end

function GB.BuildSet(a, kind)
    local DA = NS.DriverAura
    if not (DA and DA.CreateIconContainer and DA.IncludeMap and DA.EraserAvailable
        and DA.EraserAvailable()) then return nil end
    if GB.inCombat or InCombatLockdown() or AurasSecret() then return nil end
    local set = { kind = kind, layers = {}, parked = false }
    local units = {}
    if kind == "party" or kind == "anyParty" then
        units = { "player", "party1", "party2", "party3", "party4" }
    else
        for i = 1, 40 do units[i] = "raid" .. i end
    end
    local per = (kind == "party") and 1 or (kind == "raid") and GB.PER or #units
    local ids = DA.IncludeMap(a.rec.driver or {})
    local filter = DA.FilterForLane(a.rec.driver or {}, { harmful = false })
    set.sig, set.filter = DA.FilterSig(ids), filter
    for li = 1, math.ceil(#units / per) do
        local st = CreateFrame("Frame", nil, UIParent)
        st:SetSize(1, 1)
        st:SetPoint("TOP", UIParent, "TOP", 0, -80)
        st:SetFlattensRenderLayers(true)
        -- hidden until its set is in use: the picture comes then (GB.SyncLayers)
        st:SetAlpha(0)
        st:Hide()
        local art = st:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        local layer = { stage = st, art = art, slots = {} }
        for k = 1, per do
            local unit = units[(li - 1) * per + k]
            if unit then
                local slot = { unit = unit, k = k, pre = {} }
                local c = DA.CreateIconContainer(unit, st)
                if c then
                    slot.container = c
                    slot.key = "adgb" .. tostring(a.rec.id) .. "_" .. unit
                    c:AddAuraSlot(slot.key, filter, {
                        maxFrameCount = 1,
                        initializeFrame = function(b)
                            b:EnableMouse(false)
                            slot.button = b
                            StyleButton(slot, layer, set)
                        end,
                        candidateFilters = { includeSpellIDs = ids },
                    })
                end
                layer.slots[#layer.slots + 1] = slot
            end
        end
        set.layers[#set.layers + 1] = layer
    end
    return set
end

-- Park or re-aim every slot of a set: the never-matching id while parked.
local function AimSet(set, rec, parked)
    local DA = NS.DriverAura
    set.parked = parked and true or false
    local ids = parked and { [0] = true } or DA.IncludeMap(rec.driver or {})
    local sig = DA.FilterSig(ids)
    local filter = DA.FilterForLane(rec.driver or {}, { harmful = false })
    if set.sig == sig and set.filter == filter then return end
    local newIDs, newFilter = set.sig ~= sig, set.filter ~= filter
    set.sig, set.filter = sig, filter
    for _, layer in ipairs(set.layers) do
        for _, slot in ipairs(layer.slots) do
            local c = slot.container
            if c then
                if newFilter and c.SetAuraSlotFilterString then c:SetAuraSlotFilterString(slot.key, filter) end
                if newIDs then c:SetAuraSlotCandidateFilters(slot.key, { includeSpellIDs = ids }) end
                -- parked, it stops listening too (Drivers\AD_DriverAura.lua SlotOn);
                -- a member the class pick leaves out stays off (GB.SyncLayers)
                DA.SlotOn(c, slot.key, not parked and not slot.rest)
            end
        end
    end
end

-- The custom texts a layer carries: those shown while someone lacks it (the
-- first of a group buff's two states).
function GB.LayerTexts(rec)
    local out = {}
    for _, suf in ipairs({ "", "2", "3" }) do
        local t = Store.Resolve(rec, "label", "labelText" .. suf)
        if t ~= nil and t ~= "" and Store.Resolve(rec, "label", "labelShowReady" .. suf) ~= false then
            out[#out + 1] = suf
        end
    end
    return out
end

-- How far a layer's look reaches past the icon (an outside border, the
-- shadow, the texts' offsets and words), with a unit to spare: mx across
-- (free, the stripes are full width), my up and down.
function GB.Reach(rec, w, h, kS, texts)
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    local art = R("appearance", "forceHideIcon") ~= true
    local mx, my = 1, 1
    if art and R("appearance", "borderEnabled") then
        local out = math.max(0, -(R("appearance", "borderInset") or 0)) + 1
        mx, my = math.max(mx, out), math.max(my, out)
    end
    if art and R("appearance", "shadowEnabled") == true then
        local size = R("appearance", "shadowSize") or 1
        mx = math.max(mx, math.ceil(w * 0.18 * size) + 1)
        my = math.max(my, math.ceil(h * 0.16 * size) + 1)
    end
    for _, suf in ipairs(texts) do
        local t = R("label", "labelText" .. suf) or ""
        local size = (R("label", "labelSize" .. suf) or 12) * NS.Factory.TextK(rec, kS)
        mx = math.max(mx, math.ceil(math.abs(R("label", "labelX" .. suf) or 0) * kS + math.max(#t * size * 0.7, size)))
        my = math.max(my, math.ceil(math.abs(R("label", "labelY" .. suf) or 0) * kS + size * 1.5))
    end
    return mx, my
end

-- A layer wears the icon's look while someone lacks it, as the holder does (Factory.ApplyStyle).
local function PaintLook(layer, rec, w, h, kS, texts)
    local R = function(s, k) return Store.Resolve(rec, s, k) end
    local st, art = layer.stage, layer.art
    local hideArt = R("appearance", "forceHideIcon") == true
    local alpha = R("states", "readyAlpha") or 1
    local textA = (alpha > 0 and R("states", "preserveDurationText") ~= false) and 1 or alpha
    art:SetTexture(Factory.GetTexture(rec))
    if Factory.IconTexCoords then
        local pad = (R("appearance", "padding") or 0) * kS
        art:SetTexCoord(Factory.IconTexCoords(rec, (w or 0) - 2 * pad, (h or 0) - 2 * pad))
    end
    local pad = (R("appearance", "padding") or 0) * kS
    art:ClearAllPoints()
    art:SetPoint("TOPLEFT", st, "TOPLEFT", pad, -pad)
    art:SetPoint("BOTTOMRIGHT", st, "BOTTOMRIGHT", -pad, pad)
    if Factory.ShapeTex then Factory.ShapeTex(art, Factory.MaskOf(rec)) end
    -- a Masque skin's picture and layers (the border and shadow below stand aside)
    if Factory.SkinArt then
        local plan = Factory.SkinPlan(rec)
        Factory.SkinArt(art, rec, plan, st, w, h)
        Factory.SkinLayers(plan, st, st, st, art, w, h, alpha, hideArt)
    end
    art:SetAlpha(alpha)
    art:SetShown(not hideArt)
    if Factory.ApplyShadow then
        Factory.ApplyShadow(st, "_adShadow", art, rec, math.max(1, w - 2 * pad), math.max(1, h - 2 * pad),
            alpha, R("appearance", "shadowEnabled") == true and not hideArt)
    end
    local edges = layer.edges
    if R("appearance", "borderEnabled") and not hideArt and Factory.PaintBorderEdges then
        if not edges then
            edges = {}
            local bias = art.GetTexelSnappingBias and art:GetTexelSnappingBias()
            for _, k in ipairs({ "top", "bottom", "left", "right" }) do
                local t = st:CreateTexture(nil, "OVERLAY", nil, 5)
                t:SetColorTexture(1, 1, 1, 1)
                if type(bias) == "number" and Plain(bias) and t.SetTexelSnappingBias then
                    t:SetTexelSnappingBias(bias)
                end
                edges[k] = t
            end
            layer.edges = edges
        end
        Factory.PaintBorderEdges(edges, st, rec, alpha)
    elseif edges then
        for _, t in pairs(edges) do t:Hide() end
    end
    local want = {}
    for _, suf in ipairs(texts) do want[suf] = true end
    layer.texts = layer.texts or {}
    for i, suf in ipairs({ "", "2", "3" }) do
        local fs = layer.texts[i]
        if want[suf] and Factory.StyleLabel then
            if not fs then
                fs = st:CreateFontString(nil, "OVERLAY")
                fs:SetDrawLayer("OVERLAY", 6)
                layer.texts[i] = fs
            end
            Factory.StyleLabel(fs, rec, suf, kS, st)
            fs:SetAlpha(textA)
            fs:Show()
        elseif fs then
            fs:SetText("")
            fs:Hide()
        end
    end
end

-- Stands the set on the holder at its size and level, dresses each layer in
-- the icon's look, and lays the shares again, as far as the look reaches
-- (buttons only when reachable: out of combat).
local function PlaceSet(a, set)
    local f, rec = a.frame, a.rec
    local h = f:GetHeight()
    if type(h) ~= "number" or not Plain(h) or h <= 0 then h = 36 end
    local w = f:GetWidth()
    if type(w) ~= "number" or not Plain(w) or w <= 0 then w = h end
    local kS = h / 36
    local texts = GB.LayerTexts(rec)
    local mx, my = GB.Reach(rec, w, h, kS, texts)
    set.box = { h = h, mx = mx, my = my }
    local lvl = f:GetFrameLevel()
    if type(lvl) ~= "number" or not Plain(lvl) then lvl = 1 end
    for _, layer in ipairs(set.layers) do
        local st = layer.stage
        st:ClearAllPoints()
        st:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        st:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        st:SetFrameStrata(f:GetFrameStrata())
        st:SetFrameLevel(lvl)
        -- born on UIParent: the icon's layout scale, so its look counts in the icon's units
        if NS.LayoutEngine and NS.LayoutEngine.FollowScale then NS.LayoutEngine.FollowScale(st, f) end
        PaintLook(layer, rec, w, h, kS, texts)
        for _, slot in ipairs(layer.slots) do
            if set.kind == "raid" then LayShare(slot.pre, st, st, "raid", slot.k, set.box, "OVERLAY") end
            StyleButton(slot, layer, set)
        end
    end
end

-- Which slots hold a member now. Out of combat every read is plain; in combat
-- the group's size still is, and a unit's online flag when it reads plain.
local function Present(unit, raid, n)
    local idx = tonumber(unit:match("%d+$"))
    if unit == "player" then return true end
    if (raid and unit:sub(1, 4) ~= "raid") or (not raid and unit:sub(1, 5) ~= "party") then return false end
    if idx and n and idx > n then return false end
    local on = UnitIsConnected(unit)
    if on == nil or not Plain(on) then return true end
    return on == true
end

local function GroupSize(raid)
    local n
    if raid then n = GetNumGroupMembers and GetNumGroupMembers() else
        n = GetNumSubgroupMembers and GetNumSubgroupMembers() end
    if not Plain(n) then return nil end
    return tonumber(n)
end

-- A slot the class pick leaves out is switched off, so it stops listening;
-- back in, on again. Legal in combat (a slot switch has no combat check).
local function Rest(slot, off)
    off = off and true or false
    if (slot.rest or false) == off then return end
    slot.rest = off
    local DA = NS.DriverAura
    if slot.container and DA and DA.SlotOn then DA.SlotOn(slot.container, slot.key, not off) end
end

-- The game draws it in combat only where its own count cannot go on.
function GB.WantsLayers(rec)
    return Store.Resolve(rec, "groupBuff", "combatShow") == true and not GB.OpenIDs(rec)
end

-- The layers' alpha: the holder's fade in combat when switched on, for the set this group needs.
function GB.SyncLayers(a)
    local sets = GB.sets[a.rec.id]
    if not sets then return end
    local want = GB.WantsLayers(a.rec)
    local raid = IsInRaid and IsInRaid() or false
    if not Plain(raid) then raid = a.raid or false end
    a.raid = raid
    local active = want and sets[GB.KindFor(a.rec, raid)] or nil
    local ea = a.frame:GetEffectiveAlpha()
    if type(ea) ~= "number" or not Plain(ea) then ea = 1 end
    local shown = GB.inCombat and a.frame:IsVisible()
    local n = GroupSize(raid)
    local F = NS.Factory
    local pick = GB.Pick(a.rec)
    -- a set not in use gives its pictures back first, so the one in use finds the room
    local order = {}
    for _, set in pairs(sets) do
        if set ~= active then order[#order + 1] = set end
    end
    order[#order + 1] = active
    for _, set in ipairs(order) do
        local on = set == active
        -- the set in use holds a picture for every layer, or none: a set missing
        -- some would show the wrong count
        local need = 0
        for _, layer in ipairs(set.layers) do
            if not F.HoldsPicture(layer.stage) then need = need + 1 end
        end
        local held = on and F.BufferRoom(need)
        for _, layer in ipairs(set.layers) do
            F.HoldPicture(layer.stage, held)
            local any = false
            for _, slot in ipairs(layer.slots) do
                local here = on and Present(slot.unit, raid, n)
                -- a member the class pick leaves out: its slot rests (no copy of
                -- theirs wipes an any layer), and a per-member layer reads it as not there
                local left = pick ~= nil and here and not GB.Allowed(a.rec, slot.unit)
                if on and not set.parked then Rest(slot, left) end
                if left and (set.kind == "party" or set.kind == "raid") then here = false end
                if here then any = true end
                if set.kind == "raid" then
                    for _, t in ipairs(slot.pre) do t:SetShown(not here) end
                end
            end
            local vis = held and shown and any
            layer.stage:SetShown(vis)
            layer.stage:SetAlpha(vis and ea or 0)
        end
    end
end

-- The sets this icon needs, built and aimed out of combat.
function GB.EnsureSets(a)
    if GB.inCombat or InCombatLockdown() then
        a.setsPending = true
        return
    end
    a.setsPending = nil
    local want = GB.WantsLayers(a.rec)
    local sets = GB.sets[a.rec.id]
    if want then
        local raid = IsInRaid and IsInRaid() or false
        if not Plain(raid) then return end
        local kind = GB.KindFor(a.rec, raid)
        sets = sets or {}
        GB.sets[a.rec.id] = sets
        if not sets[kind] then
            sets[kind] = GB.BuildSet(a, kind)
            if not sets[kind] then a.setsPending = true end
        end
    end
    for kind, set in pairs(sets or {}) do
        local raid = IsInRaid and IsInRaid() or false
        local live = want and Plain(raid) and kind == GB.KindFor(a.rec, raid)
        AimSet(set, a.rec, not live)
        if live then PlaceSet(a, set) end
    end
end

-- A roster change: unit tokens now point at other members.
function GB.RefreshContainers()
    for _, sets in pairs(GB.sets) do
        for _, set in pairs(sets) do
            for _, layer in ipairs(set.layers) do
                for _, slot in ipairs(layer.slots) do
                    local c = slot.container
                    if c and type(c.UpdateAllAuras) == "function" then c:UpdateAllAuras() end
                end
            end
        end
    end
end

-- Events

-- Click to announce takes clicks between pulls only (Factory.MouseTips reads
-- GB.inCombat): each combat edge sets the holder's mouse again.
function GB.SyncMouse(a)
    if Store.Resolve(a.rec, "groupBuff", "announce") ~= true or not Factory.ApplyMouse then return end
    local E = NS.LayoutEngine
    Factory.ApplyMouse(a.frame, (E and E.IsEditMode and E.IsEditMode()) == true, a.rec)
end

function GB.OnEvent(ev, unit)
    if unit ~= nil and not Plain(unit) then unit = Events.heard end
    if ev == "PLAYER_REGEN_DISABLED" then
        GB.inCombat = true
        GB.SyncListen()
        for _, a in pairs(GB.attached) do
            GB.Paint(a)
            GB.SyncMouse(a)
        end
        return
    end
    if ev == "PLAYER_REGEN_ENABLED" then
        GB.inCombat = false
        GB.SyncListen()
        for _, a in pairs(GB.attached) do
            if a.setsPending then GB.EnsureSets(a) end
            GB.SyncMouse(a)
        end
        GB.Mark(nil)
        for _, t in ipairs(GB.RETRY) do C_Timer.After(t, function() GB.Mark(nil) end) end
        return
    end
    if ev == "GROUP_ROSTER_UPDATE" then
        GB.RefreshContainers()
        if not GB.inCombat then
            for _, a in pairs(GB.attached) do GB.EnsureSets(a) end
        end
        GB.Mark(nil)
        return
    end
    if ev == "PLAYER_ENTERING_WORLD" then
        GB.Mark(nil)
        return
    end
    if not UNIT_OK[unit] then return end
    if GB.inCombat then
        -- hidden buffs: only an offline flag moves the layers
        if ev == "UNIT_CONNECTION" then
            for _, a in pairs(GB.attached) do GB.SyncLayers(a) end
        end
        if not GB.listening then return end
    end
    if ev == "UNIT_HEALTH" then
        -- only a death or a revive changes the count
        local dead = UnitIsDeadOrGhost(unit)
        if not Plain(dead) or GB.dead[unit] == dead then return end
        GB.dead[unit] = dead
    end
    GB.Mark(unit)
end

-- Forever throws on registering an event it lacks, so each is probed.
local function Valid(ev)
    return not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(ev)
end

function GB.ListenCounts(on)
    GB.listening = on
    for _, ev in ipairs(GB.COUNT_EVENTS) do
        if on and Valid(ev) then
            Events.On(ev, "adgroupbuff", GB.OnEvent, GROUP_UNITS)
        else
            Events.Off(ev, "adgroupbuff")
        end
    end
end

-- Heard between pulls; in combat only while some icon's count goes on.
function GB.SyncListen()
    local on = not GB.inCombat or GB.AnyLive()
    if on ~= GB.listening then GB.ListenCounts(on) end
end

function GB.EnsureEvents()
    if GB.live then return end
    GB.live = true
    -- the combat edges were not heard while nothing was armed
    GB.inCombat = InCombatLockdown() and true or false
    for _, ev in ipairs(GB.EVENTS) do
        if Valid(ev) then
            Events.On(ev, "adgroupbuff", GB.OnEvent, ev:find("^UNIT_") and GROUP_UNITS or nil)
        end
    end
    -- a group, layout or condition fade reaches the layers
    Events.OnMessage("AD_VISIBILITY", "adgroupbuff", function()
        for _, a in pairs(GB.attached) do GB.SyncLayers(a) end
    end)
end

-- A hidden holder hides its layers; shown again, they take its fade back.
local function HookHolder(f)
    if f._adGBHooked then return end
    f._adGBHooked = true
    f:HookScript("OnHide", function(self)
        local a = GB.attached[self._adRecId]
        if a and a.frame == self then GB.SyncLayers(a) end
    end)
    f:HookScript("OnShow", function(self)
        local a = GB.attached[self._adRecId]
        if a and a.frame == self then GB.SyncLayers(a) end
    end)
    -- Click to announce: the holder takes clicks only while it is on (Factory.MouseTips)
    f:HookScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" then return end
        local a = GB.attached[self._adRecId]
        if not (a and a.frame == self) or Store.Resolve(a.rec, "groupBuff", "announce") ~= true then return end
        local E = NS.LayoutEngine
        if E and E.IsEditMode and E.IsEditMode() then return end
        if GB.Announce(a.rec) then GB.ShowSaid(self, a.rec) end
    end)
end

function GB.Attach(rec, f)
    local a = GB.attached[rec.id] or { state = {}, blind = {} }
    GB.attached[rec.id] = a
    a.rec, a.frame = rec, f
    GB.EnsureEvents()
    GB.SyncListen()
    HookHolder(f)
    if GB.Pick(rec) then GB.ReadMembers() end
    GB.EnsureSets(a)
    GB.Feed(a)
end

function GB.Detach(id)
    local a = GB.attached[id]
    if not a then return end
    GB.attached[id] = nil
    local sets = GB.sets[id]
    for _, set in pairs(sets or {}) do
        for _, layer in ipairs(set.layers) do
            layer.stage:SetAlpha(0)
            NS.Factory.HoldPicture(layer.stage, false)
        end
        if not InCombatLockdown() then AimSet(set, a.rec, true) end
    end
    if not GB.live then return end
    if next(GB.attached) then
        GB.SyncListen()
        return
    end
    GB.live = false
    for _, ev in ipairs(GB.EVENTS) do Events.Off(ev, "adgroupbuff") end
    GB.ListenCounts(false)
end

function GB.Refeed(id)
    local a = GB.attached[id]
    if a then GB.Feed(a) end
end

-- Click to announce

GB.SAY_GAP = 2     -- seconds before a click may send again
GB.SAID_FOR = 5    -- seconds the tooltip keeps a click's answer
GB.SAY_MAX = 250   -- a chat line holds 255 bytes
GB.SENT = { RAID = "Sent to raid.", PARTY = "Sent to party.", INSTANCE_CHAT = "Sent to instance.", SAY = "Sent to say." }

-- Where the line goes: raid, else party, else say. A Dungeon Finder group
-- only reaches its members through instance chat. nil while any read is secret.
function GB.Channel()
    local inst, home = LE_PARTY_CATEGORY_INSTANCE, LE_PARTY_CATEGORY_HOME
    if inst and home and IsInGroup then
        local i, h = IsInGroup(inst), IsInGroup(home)
        if not (Plain(i) and Plain(h)) then return nil end
        if i and not h then return "INSTANCE_CHAT" end
    end
    local raid = IsInRaid and IsInRaid()
    if not Plain(raid) then return nil end
    if raid then return "RAID" end
    local grp = IsInGroup and IsInGroup()
    if not Plain(grp) then return nil end
    return grp and "PARTY" or "SAY"
end

-- The game locks addon chat in a keystone, an encounter, a rated match; an
-- unreadable answer counts as locked. Either API may be missing.
function GB.ChatLocked()
    local CI = C_ChatInfo
    if CI and CI.InChatMessagingLockdown then
        local v = CI.InChatMessagingLockdown()
        if not Plain(v) or v == true then return true end
    end
    local RA = C_RestrictedActions
    local t = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Chat
    if RA and RA.IsAddOnRestrictionActive and t ~= nil then
        local v = RA.IsAddOnRestrictionActive(t)
        if not Plain(v) or v == true then return true end
    end
    return false
end

-- Who to name: those lacking it, or those carrying it while it reminds of nobody.
local function Names(a, want)
    local names = {}
    for _, u in ipairs(a.roster or {}) do
        if a.state[u] == want then
            local nm = UnitName(u)
            if type(nm) == "string" and Plain(nm) then names[#names + 1] = nm end
        end
    end
    return names
end

-- The line a click sends: the icon's name, have / total, then who lacks it.
-- The name loses any colour codes or bars the chat would refuse.
function GB.AnnounceText(rec)
    local a = GB.attached[rec.id]
    if not (a and a.total) then return nil end
    local name = tostring(rec.name or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "")
    local head = name .. " " .. a.have .. "/" .. a.total
    local nobody = GB.Nobody(rec)
    local names = Names(a, nobody and "has" or "lacks")
    if #names == 0 then return head end
    local fmt = Tr(nobody and "Has it: %s" or "Missing: %s")
    local list = names[1]
    for i = 2, #names do
        local nxt = list .. ", " .. names[i]
        if #head + #fmt + #nxt > GB.SAY_MAX then
            list = list .. ", ..."
            break
        end
        list = nxt
    end
    return head .. " " .. fmt:format(list)
end

local function Said(a, words)
    a.said, a.saidAt = words, GetTime()
    return words
end

-- A click with Click to announce on: one line to the group, between pulls
-- only, at most once per SAY_GAP. Returns the answer the tooltip shows, nil
-- for a click too soon after the last line.
function GB.Announce(rec)
    local a = GB.attached[rec.id]
    if not a then return nil end
    if GB.inCombat or InCombatLockdown() then return Said(a, "Not in combat.") end
    local now = GetTime()
    if a.sentAt and now - a.sentAt < GB.SAY_GAP then return nil end
    local msg = GB.AnnounceText(rec)
    if not msg then return Said(a, "No count yet.") end
    local ch = GB.Channel()
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not (ch and send) or GB.ChatLocked() then return Said(a, "Chat is locked here.") end
    send(msg, ch)
    a.sentAt = now
    return Said(a, GB.SENT[ch])
end

-- The click's answer, a few seconds under the buff's name.
local function SaidLine(a)
    if not (a and a.said and GetTime() - (a.saidAt or 0) < GB.SAID_FOR) then return end
    local c = NS.AT and NS.AT.COL and NS.AT.COL.arc or { 0.25, 0.79, 0.95 }
    GameTooltip:AddLine(Tr(a.said), c[1], c[2], c[3])
end

-- After a click: the tooltip in place takes the answer; with tooltips off, a
-- small one holds just the name and the answer until the mouse leaves.
function GB.ShowSaid(f, rec)
    if GameTooltip:IsOwned(f) then
        Factory.ShowTooltip(f, rec)
        return
    end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    GameTooltip:SetText(rec.name or "")
    SaidLine(GB.attached[rec.id])
    GameTooltip:Show()
end

-- The tooltip's lines under the buff's name: a click's answer, the last count,
-- and who lacks it (who has it, while it reminds of nobody) when names read
-- plain (between pulls).
function GB.TooltipLines(rec)
    local a = GB.attached[rec.id]
    SaidLine(a)
    if not (a and a.total) then
        GameTooltip:AddLine(Tr("Counts your party or raid between pulls."), 1, 1, 1, true)
        return
    end
    GameTooltip:AddLine(Tr("%d of %d have it"):format(a.have, a.total), 1, 1, 1)
    if GB.inCombat and not GB.Live(rec) then
        GameTooltip:AddLine(Tr("In combat the count waits for the fight to end."), 0.7, 0.7, 0.7, true)
        return
    end
    local nobody = GB.Nobody(rec)
    local names = Names(a, nobody and "has" or "lacks")
    if #names > 0 then
        GameTooltip:AddLine(Tr(nobody and "Has it: %s" or "Missing: %s"):format(table.concat(names, ", ")), 1, 0.82, 0, true)
    end
end
