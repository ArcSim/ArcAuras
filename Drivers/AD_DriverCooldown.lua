-- Cooldown driver and the attach point for every icon kind; aura icons go on
-- to NS.DriverAura. Spell state is read off two hidden shadow Cooldowns
-- (Driver.Shown), never from cooldown numbers, which are secret in combat.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("DriverCooldown") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("DriverCooldown") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store = NS.Store
local Events = NS.Events
local Factory = NS.Factory
local AMMO_SLOT = NS.AMMO_SLOT or INVSLOT_AMMO or 0

local Driver = {}
NS.DriverCooldown = Driver

local attached = {}      -- [iconId] = { rec, frame, sCD, sCharge, isCharge }
local shadowCache = {}   -- [iconId] = { sCD, sCharge } kept across detach
local rangeTicker        -- fallback 0.25s range pulse, alive only while attached
local rangeIcons = {}    -- [sid] = { [iconId] = a }: icons whose range tint rides that spell's check

local function MakeShadow()
    local w = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
    w:SetSize(1, 1)
    w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -100, -100)
    w:SetAlpha(0)
    w:EnableMouse(false)
    w:SetHideCountdownNumbers(true)
    w:SetDrawEdge(false)
    w:SetDrawBling(false)
    w:Show()
    return w
end
Driver.MakeShadow = MakeShadow

-- the shadows' state and feeds live in Core\AD_Shadows.lua (NS.Shadows)
local SH = NS.Shadows
Driver.FeedShadow, Driver.ClearShadow, Driver.Shown, Driver.ShadowScripts = SH.Feed, SH.Clear, SH.Shown, SH.Scripts

-- A wand shot locks every spell for about a second and the game does not flag
-- it as the GCD: isOnGCD stays false and the ignoreGCD read is live. Casting
-- anything else stops the wand, so while a wand shot is the latest cast, a new
-- cooldown can only be that lock.
local WAND_SHOTS = { [5019] = true }
local WAND_LOCK_MAX = 3      -- seconds; longer than any wand's lock
local WAND_CAST_GAP = 0.25   -- a cast this close before the shot may still be landing its cooldown
local wandShotAt, otherCastAt = 0, 0

function Driver.IsWandShot(spellID)
    if issecretvalue and issecretvalue(spellID) then return false end
    return WAND_SHOTS[spellID] == true
end

-- Every player cast is noted here; the cooldown bars call it too. A secret
-- spell ID counts as another cast, so a real cooldown is never ignored.
function Driver.NoteCast(spellID)
    SH.NoteCast(spellID)
    if Driver.IsWandShot(spellID) then
        wandShotAt = GetTime()
    else
        otherCastAt = GetTime()
    end
end

function Driver.WandLocked()
    return wandShotAt - otherCastAt > WAND_CAST_GAP
        and GetTime() - wandShotAt < WAND_LOCK_MAX
end

-- Forward declarations, above every user: a closure compiled before its local
-- is declared reads the (nil) global of that name instead.
local Feed
local PlayReadyAlert
local FeedUsability

-- Every alert plays through here. Callers fire it on verified shadow edges
-- only, since a sound cannot be taken back.
local function PlayAlert(rec, enKey, soundKey)
    if Store.Resolve(rec, "alerts", enKey) ~= true then return end
    -- An inert record is silent too, not just hidden.
    if NS.Conditions and NS.Conditions.IsInert(rec) then return end
    local name = Store.Resolve(rec, "alerts", soundKey)
    if type(name) == "string" and name ~= "" and NS.Sounds then
        NS.Sounds.Play(name, Store.Resolve(rec, "alerts", "soundChannel"))
    end
    -- its words, in the voice every spoken line of Arc Auras uses
    local say = Store.Resolve(rec, "alerts", (soundKey:gsub("Sound$", "Speech")))
    local CU = NS.DriverCustom
    if type(say) == "string" and say ~= "" and CU and CU.Speak then CU.Speak(say) end
end
Driver.PlayAlert = PlayAlert

-- Usability pass state: a pass reads the target once and IsSpellUsable once
-- per spell. An icon's settings are re-read only after a change (AD_DIRTY).
local cfgGen = 0
local inPass, passTarget = false, false

-- Is there a target: false only on a plain no. UnitExists can answer a secret
-- boolean in combat on Forever, and testing one throws; unknown lets the range
-- read run, which answers nil with no target. Only the fallback range read asks.
local function MaybeTarget()
    local e = UnitExists("target")
    if issecretvalue and issecretvalue(e) then return true end
    return e == true
end
local passU, passM = {}, {}   -- [sid] = this pass's usable / no-mana keys
Events.OnMessage("AD_DIRTY", "adcd_cfg", function() cfgGen = cfgGen + 1 end)

-- Range rides SPELL_RANGE_CHECK_UPDATE through NS.DriverRange (loaded after
-- this file). A client without C_Spell.EnableSpellRangeCheck sends no such
-- event: there the fallback pulse reads IsSpellInRange instead.
local function RangeByEvent()
    return NS.DriverRange ~= nil and C_Spell.EnableSpellRangeCheck ~= nil
end

-- The range engine counts wants per spell, so releasing an icon's check never
-- turns off a range bar's check on the same spell.
local function SetRangeWant(a, want)
    local old = a.rangeSid
    if old == want then return end
    local id = a.rec.id
    a.rangeKey = a.rangeKey or ("adcd:" .. id)
    a.rangeSid = want
    if old then
        local set = rangeIcons[old]
        if set then
            set[id] = nil
            if next(set) == nil then rangeIcons[old] = nil end
        end
        NS.DriverRange.WantSpellRange(a.rangeKey, old, false)
    end
    if want then
        local set = rangeIcons[want]
        if not set then
            set = {}
            rangeIcons[want] = set
        end
        set[id] = a
        NS.DriverRange.WantSpellRange(a.rangeKey, want, true)
    end
end

-- The settings the feeds read per icon, cached until the next change. A
-- refresh also drops the frame's skip signatures, so the setters rerun.
-- Range is read only for an icon with an out-of-range look: any one of them
-- needs the state, not just the tint.
local function RangeWanted(rec)
    local function S(field) return Store.Resolve(rec, "states", field) end
    if S("rangeTint") ~= false or S("rangeShadow") == true or S("rangeDesaturate") == true
        or S("rangeGlow") == true or (S("rangeAlpha") or 1) < 1 then
        return true
    end
    local OL = NS.OwnLooks
    local list = OL and OL.Effective and OL.Effective(rec)
    if type(list) == "table" then
        for i = 1, #list do
            local l = list[i]
            if type(l) == "table" and l.state == "range" then return true end
        end
    end
    return false
end
Driver.RangeWanted = RangeWanted

local function UsabCfg(a)
    if a.cfgGen == cfgGen then return end
    a.cfgGen = cfgGen
    local rec = a.rec
    a.rangeOn = RangeWanted(rec)
    a.edgeOn = Store.Resolve(rec, "alerts", "usableSoundEnabled") == true
    a.kbOn = Factory.KeybindEnabled(rec)
    a.kbByName = Store.Resolve(rec, "keybind", "keybindByName") == true
    a.frame._adUsabSig = nil
    a.frame._adStateSig = nil
end

-- IsSpellUsable's answers as plain keys: 1 true, 2 false, 3 secret, 0 other.
-- A secret is only tested, never compared.
local function Key(v)
    if issecretvalue and issecretvalue(v) then return 3 end
    return (v == true and 1) or (v == false and 2) or 0
end

-- The spell an icon reads: the one its last feed resolved, or before that
-- feed, the record's own resolve.
local function EffOf(a)
    return a.effSid or Store.RecordSpellID(a.rec.driver)
end

local function UsableKeys(sid)
    if inPass and passU[sid] then return passU[sid], passM[sid] end
    local u, m = C_Spell.IsSpellUsable(sid)
    u, m = Key(u), Key(m)
    if inPass then passU[sid], passM[sid] = u, m end
    return u, m
end

-- Can it be pressed now: usable (IsSpellUsable is plain on Forever) and off
-- its real cooldown (the GCD is ignored). nil when the read is secret.
local function UsableNow(a)
    local sid = EffOf(a)
    if not (sid and C_Spell.IsSpellUsable) then return nil end
    local u = UsableKeys(sid)
    if u == 3 then return nil end
    return u == 1 and not a.frame._adOnCooldown
end

-- "Play a sound when usable" on the edge into pressable, from either side (a
-- dodge lighting Mongoose Bite, its cooldown ending after one). Never on the
-- first read; re-checked after 0.15s, as the GCD filter can fake an edge.
local function EdgeFrom(a, now)
    if now == nil then return end
    if a.usableLast == false and now then
        local id = a.rec.id
        C_Timer.After(0.15, function()
            local live = attached[id]
            if live and UsableNow(live) == true then
                PlayAlert(live.rec, "usableSoundEnabled", "usableSound")
            end
        end)
    end
    a.usableLast = now
end

local function UsableEdge(a)
    UsabCfg(a)
    if not a.edgeOn then
        a.usableLast = nil
        return
    end
    EdgeFrom(a, UsableNow(a))
end

-- Keybinds (spells and custom timers)
-- The bars are walked in a fixed order instead of FindSpellActionButtons: its
-- order is undefined (a spell on two bars can report the side bar's key), and
-- it misses macro slots, other ranks and override forms.
local KB_BARS = {
    { start = 1,   binding = "ACTIONBUTTON",          button = "ActionButton" },            -- main bar wins ties
    { start = 61,  binding = "MULTIACTIONBAR1BUTTON", button = "MultiBarBottomLeftButton" },
    { start = 49,  binding = "MULTIACTIONBAR2BUTTON", button = "MultiBarBottomRightButton" },
    { start = 25,  binding = "MULTIACTIONBAR3BUTTON", button = "MultiBarRightButton" },
    { start = 37,  binding = "MULTIACTIONBAR4BUTTON", button = "MultiBarLeftButton" },
    { start = 145, binding = "MULTIACTIONBAR5BUTTON", button = "MultiBar5Button" },
    { start = 157, binding = "MULTIACTIONBAR6BUTTON", button = "MultiBar6Button" },
    { start = 169, binding = "MULTIACTIONBAR7BUTTON", button = "MultiBar7Button" },
}

local kbCache, kbDirty = {}, true
local kbExtraEvents = {}   -- the optional events that were registered

-- The cache keeps a key's own words; each icon writes them its way
-- (Factory.KeyText).
local function KBShort(key)
    if not key or key == "" then return nil end
    return key
end

-- First write wins, so the walk order breaks ties.
local function KBRemember(id, txt)
    if id == nil then return end
    if issecretvalue and issecretvalue(id) then return end
    if kbCache[id] == nil then kbCache[id] = txt end
end

-- One button: the slot it shows (`.action` is the paged slot), its key and
-- whether it is visible. Fields are read with rawget: an action bar addon's
-- proxies throw on a plain index. No button means an addon owns the bar.
local function KBSlot(bar, i)
    local name = bar.button .. i
    local btn = _G[name]
    if btn and btn.IsForbidden and Store.PlainBool(btn:IsForbidden(), true) then btn = nil end
    local slot = bar.start + i - 1
    local bindingAction = bar.binding .. i
    if btn then
        local paged = rawget(btn, "action")
        if type(paged) == "number" and paged > 0 then slot = paged end
        local ba = rawget(btn, "bindingAction")
        if type(ba) == "string" and ba ~= "" then bindingAction = ba end
    end
    local key = GetBindingKey(bindingAction)
    if not key and btn then key = GetBindingKey("CLICK " .. name .. ":LeftButton") end
    local visible = (btn == nil) or Store.PlainBool(btn:IsVisible(), true)
    return slot, key, visible
end

local function KBRememberSlot(slot, txt)
    local atype, id, sub = GetActionInfo(slot)
    -- Macro slots count as the spell they cast, or macros would get no key.
    -- The client hands back that spell as the id with "spell" as the third
    -- return; only an older one returns the macro index.
    if atype == "macro" and id then
        if not (issecretvalue and issecretvalue(sub)) and sub == "spell" then
            atype = "spell"
        else
            local said = not (issecretvalue and issecretvalue(sub)) and sub or nil
            local cast = said ~= "item" and GetMacroSpell and GetMacroSpell(id) or nil
            if cast then
                id, atype = cast, "spell"
            else
                id, atype = Store.MacroItem(slot, id, said), "item"
            end
        end
    end
    if atype == "spell" and id
        and not (issecretvalue and issecretvalue(id)) then
        -- filed under the forms the one matcher compares: the ID, its base
        -- form, and on ranked realms its name (ranks share only a name)
        for _, k in ipairs(Store.SeenKeys(id, NS.IsForever == true)) do KBRemember(k, txt) end
    elseif atype == "item" and id and not (issecretvalue and issecretvalue(id)) then
        KBRemember("item:" .. tostring(id), txt)
    end
end

local function KBWalk(wantVisible)
    local has = HasAction or (C_ActionBar and C_ActionBar.HasAction)
    for _, bar in ipairs(KB_BARS) do
        for i = 1, 12 do
            local slot, key, visible = KBSlot(bar, i)
            if visible == wantVisible and ((not has) or has(slot)) then
                local txt = KBShort(key)
                if txt then KBRememberSlot(slot, txt) end
            end
        end
    end
end

-- Action buttons from other bar layouts, found by global name: EnumerateFrames
-- returns half-built button objects. `.action` is read with rawget, since their
-- proxies throw on a plain index.
local ADDON_BUTTONS = {
    { prefix = "ElvUI_Bar", bars = 15, buttons = 12 },
    { prefix = "BT4Button", bars = 1, buttons = 180 },
    { prefix = "DominosActionButton", bars = 1, buttons = 180 },
}
local addonButtons, addonButtonsBuilt = {}, false

local function ForbiddenFrame(f)
    return f.IsForbidden ~= nil and Store.PlainBool(f:IsForbidden(), true)
end

local function BuildAddonButtons()
    addonButtonsBuilt = true
    wipe(addonButtons)
    for _, info in ipairs(ADDON_BUTTONS) do
        for bar = 1, info.bars do
            for i = 1, info.buttons do
                local name = (info.bars > 1) and (info.prefix .. bar .. "Button" .. i)
                    or (info.prefix .. i)
                local btn = _G[name]
                if type(btn) == "table" and btn.IsVisible and not ForbiddenFrame(btn) then
                    addonButtons[#addonButtons + 1] = { btn = btn, name = name }
                end
            end
        end
    end
end

local function AddonButtonKey(btn, name)
    local hk = rawget(btn, "HotKey")
    if hk and hk.GetText then
        local t = hk:GetText()
        if issecretvalue and issecretvalue(t) then t = nil end
        if type(t) == "string" then
            t = t:gsub("[%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
            local up = t:upper()
            if t ~= "" and up ~= "UNBOUND" and up ~= "RANGE"
                and not t:match("^[%.…]+$") and not t:find("%.%.") then
                return t
            end
        end
    end
    local gh = rawget(btn, "GetHotkey")
    if type(gh) == "function" then
        local k = gh(btn)
        if type(k) == "string" and k ~= "" and not k:match("^[%.…]+$") then return k end
    end
    local ba = rawget(btn, "bindingAction")
    if type(ba) == "string" and ba ~= "" then
        local k = GetBindingKey(ba)
        if k then return k end
    end
    local cn = rawget(btn, "commandName")
    if type(cn) == "string" and cn ~= "" then
        local k = GetBindingKey(cn)
        if k then return k end
    end
    return GetBindingKey("CLICK " .. name .. ":LeftButton")
end

local function KBWalkAddons()
    if not addonButtonsBuilt or #addonButtons == 0 then BuildAddonButtons() end
    for _, e in ipairs(addonButtons) do
        local btn = e.btn
        if not ForbiddenFrame(btn) and Store.PlainBool(btn:IsVisible(), true) then
            local slot = tonumber(rawget(btn, "action"))
            if slot and slot > 0 and HasAction and HasAction(slot) then
                local txt = KBShort(AddonButtonKey(btn, e.name))
                if txt then KBRememberSlot(slot, txt) end
            end
        end
    end
end

local function KBRebuild()
    kbDirty = false
    wipe(kbCache)
    if not (GetActionInfo and GetBindingKey) then return end
    -- Visible buttons first, so a copy the client auto-placed in a hidden
    -- main-bar slot cannot outrank the key in use. Hidden Blizzard buttons come
    -- last; their keys still work.
    KBWalk(true)
    KBWalkAddons()
    KBWalk(false)
end

-- An icon with several spells (driver.spellAlts) turns to the one just cast:
-- the cast is the player's own, plain in combat. Its art, cooldown, charges,
-- usability, range and key follow at once. Procs are kept per spell (a.procs,
-- from the overlay events), so the new spell's own proc shows.
function Driver.CastChoice(d, cast, shown, eff)
    for _, id in ipairs(Store.SpellChoices(d)) do
        if Store.SpellMatch(id, cast, (id == shown) and eff or nil) then return id end
    end
    return nil
end

-- true when it turned (and fed); the shadows held the old spell, so the
-- last-of-two-charges verdict is not read from them
function Driver.TurnTo(a, cast)
    local d = a.rec.driver
    local shown = Store.ShownSpell(d)
    local pick = Driver.CastChoice(d, cast, shown, a.effSid)
    if not pick or pick == shown then return false end
    Store.PickSpell(d, pick)
    if Store.ShownSpell(d) == shown then return false end
    a.icdToZero, a.lockUntil, a.chg = nil, nil, nil
    a.frame._adUsabSig = nil
    a.frame._adStateSig = nil
    Factory.RefreshArt(a.frame, a.rec)
    Factory.SetProcGlow(a.frame, a.rec, (a.procs and a.procs[pick]) == true)
    Feed(a)
    FeedUsability(a)
    return true
end

-- The game's own answer to "is this spell's proc up now", nil when it cannot say.
function Driver.Overlayed(sid)
    local O = C_SpellActivationOverlay
    if not (sid and O and O.IsSpellOverlayed) then return nil end
    local v = O.IsSpellOverlayed(sid)
    if issecretvalue and issecretvalue(v) then return nil end
    return v == true
end

-- A spell that turns into its override with the proc (Heart Strike into
-- Vampiric Strike) can be announced before the icon follows: once it has,
-- the glow is asked of the game, as its Cooldown Manager does. On the first
-- feed it only lights.
function Driver.RecheckProc(a, first)
    local d = a.rec.driver
    if not d or Store.HasSpellAlts(d) or not a.frame then return end
    local lit = Driver.Overlayed(a.effSid)
    if lit ~= true and d.spellID ~= a.effSid and Driver.Overlayed(d.spellID) == true then lit = true end -- raw-id: the proc may sit on the base form the resolve moved off
    if lit ~= true and a.procSid and Driver.Overlayed(a.procSid) == true then lit = true end -- raw-id: the id the game lit, asked back as it named it
    if lit == nil or (first and not lit) then return end
    if lit ~= (a.frame._adProcLit or false) then Factory.SetProcGlow(a.frame, a.rec, lit) end
end

-- A lit icon, at any proc's end: true once the game says every spell its glow
-- may stand for is off (the one that lit it, the shown one, the tracked one).
-- A hide can name a form the icon no longer matches (a proc form that turned
-- back first), so the name alone would leave the glow on.
function Driver.ProcGone(a)
    local d = a.rec.driver
    for _, sid in ipairs({ a.procSid or false, a.effSid or false, d.spellID or false }) do -- raw-id: every form the proc may sit on
        if sid then
            local v = Driver.Overlayed(sid) -- raw-id: each form asked as the game names it
            if v ~= false then return false end
        end
    end
    return true
end

-- the overlay events, kept per spell for an icon with several
function Driver.NoteProc(a, spellID, on)
    local d = a.rec.driver
    local shown = Store.ShownSpell(d)
    local id = Driver.CastChoice(d, spellID, shown, a.effSid)
    if not id then return false end
    a.procs = a.procs or {}
    a.procs[id] = on or nil
    return id == shown
end

-- At any proc's end, the spells an icon with several still counts as lit are
-- asked of the game: one it says is off is dropped, so a hide named under
-- another form never leaves it lit for its next turn. True: the shown one went.
function Driver.PruneProcs(a)
    if not a.procs then return false end
    local shown, went = Store.ShownSpell(a.rec.driver), false
    for id in pairs(a.procs) do
        if Driver.Overlayed(id) == false then -- raw-id: the alt CastChoice kept, asked as is
            a.procs[id] = nil
            if id == shown then went = true end
        end
    end
    return went
end

-- The key of a tracked spell, looked up by the one matcher's keys: `eff`
-- (the rank / override its feed resolved, what the bar most likely holds),
-- the spell, its override and base forms, then (byName, ranked realms) its
-- name, which matches whichever rank the bar holds.
local function KeybindFor(sid, eff, byName)
    if not sid then return nil end
    if kbDirty then KBRebuild() end
    for _, k in ipairs(Store.WantKeys(sid, eff, (byName and NS.IsForever == true) or false)) do
        local txt = kbCache[k]
        if txt then return txt end
    end
    return nil
end

-- The item an item or trinket icon holds now, and the spell a totem icon
-- drops (the totem bar's pick for one following a slot).
local function KeyItemOf(rec)
    if rec.kind == "item" then return Driver.LiveItem(rec) end
    local slot = rec.driver and tonumber(rec.driver.slotID)
    if rec.kind == "trinket" and slot and GetInventoryItemID then
        local id = GetInventoryItemID("player", slot)
        if issecretvalue and issecretvalue(id) then return nil end
        return id
    end
    return nil
end
Driver.HeldItem = KeyItemOf
local function KeySpellOfTotem(rec)
    local DT = NS.DriverTotem
    local bar = DT and DT.BarShows and DT.BarShows(rec)
    return bar or (rec.driver and Store.RecordSpellID(rec.driver)) or nil
end

-- The raw key of an icon of any kind that shows one; nil when none.
local function RawKeyFor(rec, live)
    local kind = rec.kind
    if kind == "item" or kind == "trinket" then
        local id = KeyItemOf(rec)
        if not id then return nil end
        if kbDirty then KBRebuild() end
        local key = kbCache["item:" .. tostring(id)]
        if key or not (C_Item and C_Item.GetItemSpell) then return key end
        -- a macro can report its item as the spell the item casts
        local _, use = C_Item.GetItemSpell(id)
        if use == nil or (issecretvalue and issecretvalue(use)) then return nil end
        return kbCache[use]
    end
    local byName = Store.Resolve(rec, "keybind", "keybindByName") == true
    if kind == "totem" then
        return KeybindFor(KeySpellOfTotem(rec), nil, byName)
    end
    -- the spell it shows now (one of several, Store.ShownSpell)
    local sid = rec.driver and Store.ShownSpell(rec.driver)
    if not sid then return nil end
    local eff = (live and live.effSid) or Store.RecordSpellID(rec.driver)
    return KeybindFor(sid, eff, byName)
end

local function ApplyKeybind(a)
    local rec = a.rec
    local kind = rec.kind
    if kind ~= "spell" and kind ~= "timer" and kind ~= "item" and kind ~= "trinket" and kind ~= "totem" then return end
    local on
    if kind == "spell" or kind == "timer" then
        UsabCfg(a)
        on = a.kbOn
    else
        on = Factory.KeybindEnabled(rec)
    end
    local txt
    if on then txt = Factory.KeyText(rec, RawKeyFor(rec, a)) end
    -- an item, trinket or totem that never showed a key has nothing to clear
    if kind ~= "spell" and kind ~= "timer" then
        if txt == nil and not a.frame._adKeyShown then return end
        a.frame._adKeyShown = (txt ~= nil) or nil
    end
    Factory.SetKeybindText(a.frame, txt)
end

-- The key an icon shows, for the options preview; nil when keybinds are off
-- for it or no bar holds it.
function Driver.KeybindTextFor(rec)
    if not (rec and rec.driver and Factory.KeybindEnabled(rec)) then return nil end
    return Factory.KeyText(rec, RawKeyFor(rec, attached[rec.id]))
end

-- /adkeys <spell id or name>: every bar button that holds the spell (any
-- rank), with its key and whether it is visible.
SLASH_ADKEYS1 = "/adkeys"
SlashCmdList.ADKEYS = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "" then
        print("|cff3fc9f2Arc Auras keys:|r /adkeys <spell id or name> - list the bar buttons that hold it")
        return
    end
    local wantID = tonumber(msg)
    local wantName = (not wantID) and msg:lower() or nil
    if wantID and C_Spell.GetSpellName then
        local nm = C_Spell.GetSpellName(wantID) -- raw-id: the ID typed after /adkeys
        if nm and nm ~= "" then wantName = nm:lower() end
    end
    print(("|cff3fc9f2Arc Auras keys|r for %s (cache %s, by-name index %s)"):format(
        msg, kbDirty and "stale" or "built", NS.IsForever and "on" or "off"))
    local n = 0
    for _, bar in ipairs(KB_BARS) do
        for i = 1, 12 do
            local slot, key, visible = KBSlot(bar, i)
            local atype, id, sub = GetActionInfo(slot)
            if atype == "macro" and id then
                if not (issecretvalue and issecretvalue(sub)) and sub == "spell" then atype = "spell"
                elseif GetMacroSpell then id, atype = GetMacroSpell(id), "spell" end
            end
            if atype == "spell" and id and not (issecretvalue and issecretvalue(id)) then
                local nm = C_Spell.GetSpellName and C_Spell.GetSpellName(id) -- raw-id: a bar slot's own spell
                if id == wantID or (wantName and nm and nm:lower() == wantName) then
                    n = n + 1
                    print(("  %s%d (slot %d): %s [%d], key %s, %s"):format(
                        bar.button, i, slot, nm or "?", id, key or "none",
                        visible and "visible" or "HIDDEN"))
                end
            end
        end
    end
    if not addonButtonsBuilt or #addonButtons == 0 then BuildAddonButtons() end
    for _, e in ipairs(addonButtons) do
        local btn = e.btn
        if not ForbiddenFrame(btn) then
            local slot = tonumber(rawget(btn, "action"))
            if slot and slot > 0 and HasAction and HasAction(slot) then
                local atype, id, sub = GetActionInfo(slot)
                if atype == "macro" and id then
                    if not (issecretvalue and issecretvalue(sub)) and sub == "spell" then atype = "spell"
                    elseif GetMacroSpell then id, atype = GetMacroSpell(id), "spell" end
                end
                if atype == "spell" and id and not (issecretvalue and issecretvalue(id)) then
                    local nm = C_Spell.GetSpellName and C_Spell.GetSpellName(id) -- raw-id: a bar slot's own spell
                    if id == wantID or (wantName and nm and nm:lower() == wantName) then
                        n = n + 1
                        print(("  %s (addon, slot %d): %s [%d], key %s, %s"):format(
                            e.name, slot, nm or "?", id, tostring(AddonButtonKey(btn, e.name) or "none"),
                            Store.PlainBool(btn:IsVisible(), true) and "visible" or "HIDDEN"))
                    end
                end
            end
        end
    end
    if n == 0 then print("  not on any action bar button (Blizzard or addon)") end
end

-- The two shadows as the state reads them: m = every charge spent (or the
-- cooldown runs), c = a charge coming back. A charge spell that locks itself
-- after each cast (a hard ICD, Zenith) shows its main cooldown with a charge
-- in hand; with Ignore hard ICD that reads as a charge coming back, unless the
-- cast that started it spent the last of two charges (a.icdToZero). Skip short
-- locks does the same for the first LOCK_GRACE seconds after a cast only
-- (a.lockUntil, plain game time): Shimmer's half second never shows.
local LOCK_GRACE = 1
Driver.LOCK_GRACE = LOCK_GRACE

-- The charge cap as a plain number, or nil (never secret; guarded anyway).
local function PlainCap(a)
    local mx = a.maxCharges
    if issecretvalue and issecretvalue(mx) then return nil end
    return type(mx) == "number" and mx or nil
end

-- A spell's kind follows its own charge count (an icon's or a watch's table).
-- No talent moves it in combat, so a count that rises there on a spell that
-- had charges is a proc's extra one (Storm Unleashed gives Crash Lightning a
-- second for a while): the spell keeps its kind, Ready while a charge is in hand.
local function LearnCharges(t, sid)
    local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    local mx = info and info.maxCharges
    if issecretvalue and issecretvalue(mx) then mx = nil end
    mx = type(mx) == "number" and mx or 0
    local extra = t.ownSid == sid and (t.ownMax or 0) >= 1 and mx > t.ownMax and InCombatLockdown()
    if not extra then t.ownSid, t.ownMax = sid, mx end
    t.isCharge = t.ownMax > 1
    t.hasCharges = info ~= nil
    return info
end

-- A cast's first LOCK_GRACE seconds: the cooldown update may not have landed
-- yet, so its verdict holds and the count is not reset to full.
local function CastFresh(a)
    return a.castAt ~= nil and GetTime() - a.castAt < LOCK_GRACE
end

-- Does this cast spend one of the icon's charges? Not when it is a spell that
-- stands in for the icon's own and has no charges (Zenith Stomp over Zenith).
function Driver.SpendsCharge(a, spellID)
    if spellID == a.effSid then return true end -- raw-id: SpellMatch passed it, this asks which form
    if not C_Spell.GetBaseSpell then return true end
    local base = C_Spell.GetBaseSpell(spellID) -- raw-id: a cast the game reported
    if issecretvalue and issecretvalue(base) then return true end
    if not base or base == spellID then return true end
    return C_Spell.GetSpellCharges(spellID) ~= nil -- raw-id: a cast the game reported
end

local function ShadowState(a)
    local m = Driver.Shown(a.sCD)
    local c = a.isCharge and Driver.Shown(a.sCharge) or false
    if m and c and not a.icdToZero then
        if Store.Resolve(a.rec, "states", "ignoreHardICD") == true then
            m = false
        elseif a.lockUntil and GetTime() < a.lockUntil
            and Store.Resolve(a.rec, "states", "skipShortLocks") == true then
            m = false
        end
    end
    return m, c
end

local function PushState(a)
    local m, c = ShadowState(a)
    -- m: the main cooldown runs (for a charge spell, every charge is spent).
    -- c: a charge is recharging. Only every charge back is Ready: Recharging
    -- (c without m) has a look of its own, which SetState reads off the flag.
    -- Desaturation follows m alone: a charge spell desaturates only when spent.
    local dim = m or c
    -- Ready sound on the dim-to-ready edge, re-checked after 0.15s because the
    -- GCD filter can report a transient edge. A first push never fires.
    if a.lastDim == true and dim == false then
        local id = a.rec.id
        C_Timer.After(0.15, function()
            local live = attached[id]
            if live and not Driver.Shown(live.sCD) then
                PlayReadyAlert(live.rec)
            end
        end)
    end
    a.lastDim = dim
    -- Other alerts come from shadow edges, not secret numbers: cooldown start,
    -- recharge start, and a charge back while the spell stays castable.
    if a.lastM ~= nil then
        if m and a.lastM == false then
            PlayAlert(a.rec, "cooldownSoundEnabled", "cooldownSound")
        end
        if a.isCharge then
            if c and a.lastC == false then
                PlayAlert(a.rec, "rechargeSoundEnabled", "rechargeSound")
            end
            if c == false and a.lastC == true and m == false then
                PlayAlert(a.rec, "chargeGainedSoundEnabled", "chargeGainedSound")
            end
        end
    end
    a.lastM, a.lastC = m, c
    -- Every GCD feeds every icon: SetState repaints only when a plain input
    -- it reads moved. ApplyStyle, a settings change and a re-attach drop
    -- f._adStateSig; a proc, a usability code or a combat edge is in it.
    local f = a.frame
    UsabCfg(a)
    local sig = (dim and "d" or "-") .. (m and "m" or "-") .. (f._adProcLit and "p" or "-")
        .. (f._adRecharging and "r" or "-")
        .. (InCombatLockdown() and "c" or "-") .. (f._adUsability or "") .. (f._adUsabAlso or "")
        .. "|" .. (f._adGlowLaneOnly or "")
    if f._adStateSig ~= sig then
        f._adStateSig = sig
        Factory.SetState(f, a.rec, dim, m)
    end
    -- a state write moves what the usability skip froze: its next feed paints
    f._adUsabSig = nil
    UsableEdge(a)
end

local function QueueState(a)
    Events.Coalesce("adcd_state_" .. a.rec.id, function()
        local live = attached[a.rec.id]
        if live then PushState(live) end
    end)
end

-- A charge spell's main cooldown can end with a recharge still running and no
-- event (Shimmer's lock after each cast): a whole feed moves the swipe onto it.
local function QueueFeed(a)
    if not a.isCharge then return QueueState(a) end
    Events.Coalesce("adcd_feed_" .. a.rec.id, function()
        local live = attached[a.rec.id]
        if live then Feed(live) end
    end)
end

-- Skip short locks: a lock still running when its grace ends is a long one,
-- so the icon re-reads and shows it.
local function ArmLockEnd(a)
    local id = a.rec.id
    C_Timer.After(LOCK_GRACE, function()
        local live = attached[id]
        if live and Driver.Shown(live.sCD) and Driver.Shown(live.sCharge) then Feed(live) end
    end)
end

-- One re-feed at the GCD's end. 61304 is the GCD; its numbers read plain in
-- normal play but are guarded, with a 0.3s fallback. Chained GCDs re-arm.
local function PostGCDDelay()
    local delay = 0.3
    local cd = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(61304)
    if cd then
        local s, d = cd.startTime, cd.duration
        if not (issecretvalue and (issecretvalue(s) or issecretvalue(d)))
            and type(s) == "number" and type(d) == "number" and d > 0 then
            local rem = (s + d) - GetTime()
            if rem > 0 and rem < 2 then delay = rem + 0.05 end
        end
    end
    return delay
end

-- Every icon that hid one GCD shares one timer and one read of its end; a
-- feed from it that finds the next GCD queues itself for that one.
local postGCD, postGCDRun, postGCDQueued = {}, {}, false
local function SchedulePostGCDRepush(a)
    postGCD[a.rec.id] = true
    if postGCDQueued then return end
    postGCDQueued = true
    C_Timer.After(PostGCDDelay(), function()
        postGCDQueued = false
        postGCD, postGCDRun = postGCDRun, postGCD
        for id in pairs(postGCDRun) do
            local live = attached[id]
            if live then Feed(live) end
        end
        wipe(postGCDRun)
    end)
end

-- Does the icon keep some of the recharge back until no charge is left?
function Driver.WaitsForNone(rec)
    return Store.Resolve(rec, "swipe", "swipeWaitForNoCharges") == true
        or Store.Resolve(rec, "swipe", "edgeWaitForNoCharges") == true
        or Store.Resolve(rec, "text", "hideDurWithCharges") == true
end

-- Whether the stack text shows a stand-in spell's casts left; not while the
-- Count text already does.
function Driver.ShowsUses(a, sid)
    if Store.Resolve(a.rec, "text", "ammoText") == true
        and (Store.Resolve(a.rec, "text", "countSource") or "reagent") == "reagent" then return false end
    return Store.StandsIn(sid, Store.ShownSpell(a.rec.driver))
end

-- An icon's last updates for /arcauras why: a few reused slots, nothing made per update.
Driver.LOG_N = 8
function Driver.Note(a, why, shown)
    local i = (a.logI or 0) % Driver.LOG_N + 1
    a.logI = i
    if not a.logT then a.logT, a.logW, a.logC = {}, {}, {} end
    a.logT[i], a.logW[i], a.logC[i] = GetTime(), why, shown
end

Feed = function(a, why)
    Driver.Note(a, why or "feed")
    local d = a.rec.driver
    local sid = d and d.spellID
    if not sid or not C_Spell.GetSpellCooldownDuration then return end
    -- Auto rank's known rank, then the override (Stormstrike to Windstrike);
    -- ignoreSpellOverride opts out. SPELLS_CHANGED and talent edits re-feed.
    sid = Store.RecordSpellID(d) or sid
    -- a new rank / override takes over the range check at the end of this feed
    local rangeMoved = a.rangeSid ~= nil and a.rangeSid ~= sid
    local prevSid = a.effSid
    a.effSid = sid
    if prevSid ~= sid then
        Driver.RecheckProc(a, prevSid == nil)
        -- the count text reads the spell it turned into
        if prevSid ~= nil then Driver.CountTurned(a) end
    end
    -- charges are the current rank's or override's: re-read when it changes
    local info
    if a.chargeSid ~= sid then
        a.chargeSid, a.chg = sid, nil
        info = LearnCharges(a, sid)
        a.maxCharges = info and info.maxCharges or nil
    elseif a.hasCharges then
        -- the cap is the game's own, read each feed: a proc's extra charge moves
        -- it with no SPELLS_CHANGED; the kind stays as learned. A gap in the
        -- charge info keeps the last one.
        info = C_Spell.GetSpellCharges(sid)
        local mx = info and info.maxCharges
        if type(mx) == "number" and not (issecretvalue and issecretvalue(mx)) then a.maxCharges = mx end
    end
    -- our count starts from the game's whenever it reads plain (it is secret
    -- in instances), so a fight that never fills the spell still knows its
    -- last charge; never in a cast's first moment, which may predate the cast
    local cur = a.isCharge and info and info.currentCharges
    if type(cur) == "number" and not (issecretvalue and issecretvalue(cur)) and not CastFresh(a) then
        a.chg = cur
    end
    -- the tooltip shows this rank / override too (our own frame field)
    a.frame._adEffSid = sid
    -- a new charge cap (a talent, an override) moves the charges state's bar range
    local cap = a.maxCharges
    if issecretvalue and issecretvalue(cap) then cap = nil end
    cap = cap or false
    if a.capSeen ~= nil and a.capSeen ~= cap and NS.DriverAura and NS.DriverAura.ChargeCapMoved then
        NS.DriverAura.ChargeCapMoved(a.rec, a.frame)
    end
    a.capSeen = cap

    -- isOnGCD (never secret) backs up ignoreGCD, which is unproven on Forever:
    -- a spell waiting only on the GCD skips the main shadow and, with the GCD
    -- swipe hidden, the swipe.
    local cdInfo = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid)
    local onGcd = cdInfo and cdInfo.isOnGCD
    if issecretvalue and issecretvalue(onGcd) then onGcd = nil end
    onGcd = (onGcd == true)
    -- The cast that spent the last charge holds it spent below. That ends when a
    -- charge is handed back mid GCD: the game called the spell spent, a charges
    -- update came after that, and only the GCD is left. Without that update it may
    -- be the cooldown's own last moments, which the game calls the GCD too.
    if a.isCharge and a.icdToZero then
        local on = cdInfo and cdInfo.isActive
        if issecretvalue and issecretvalue(on) then on = nil end
        if onGcd then
            if a.spentAt and (Driver.chargesAt or 0) > a.spentAt then a.icdToZero = nil end
        elseif on == true and not a.spentAt then
            a.spentAt = GetTime()
        end
    end
    -- isEnabled false is a toggle that is on (Stealth's cooldown starts when
    -- you leave it). Like Blizzard's button, that counts as ready.
    local en = cdInfo and cdInfo.isEnabled
    if issecretvalue and issecretvalue(en) then en = nil end
    local disabled = (en == false)

    -- The wand's lock is ignored like the GCD. A cooldown already running keeps
    -- its own timing (the lock could only stretch its tail): nothing is re-pushed.
    -- Running means the last pushed state says so: a new shadow shows before
    -- its first feed. On the wand's own icon the lock is its real cooldown.
    local wandLock = Driver.WandLocked() and not Driver.IsWandShot(sid)
    local hold = wandLock and a.lastM == true and Driver.Shown(a.sCD)
    local wandGCD = wandLock and not hold
    if wandGCD then onGcd = true end
    -- its own cast's GCD, called its cooldown: what the cast fed stays
    local ride = onGcd and not wandLock and not a.isCharge and SH.Rides(sid) and Driver.Shown(a.sCD)
    hold = hold or ride

    -- Shadows always ignore the GCD: state must not see it.
    if not hold then
        local mainDur = C_Spell.GetSpellCooldownDuration(sid, true)
        -- the time left to ready, for On cooldown's timed opacity (Factory.SetState)
        a.frame._adTimedDur = mainDur
        -- the cast that spent the last charge starts the GCD too, and the game
        -- may call the spell on the GCD in that update: the verdict wins
        local feedMain = mainDur and (not onGcd or (a.isCharge and a.icdToZero)) and not disabled
        -- the verdict outruns the GCD flag only while the cast is fresh
        Driver.FeedShadow(a.sCD, feedMain and mainDur or nil, sid, "main", feedMain and onGcd and CastFresh(a))
    end
    if a.isCharge and C_Spell.GetSpellChargeDuration then
        Driver.FeedShadow(a.sCharge, C_Spell.GetSpellChargeDuration(sid, true), sid, "charge")
    end

    -- the last cast's verdict holds only while both shadows run, or until they
    -- first do (the cooldown update may land after the cast); nothing coming
    -- back = every charge
    local fresh = CastFresh(a)
    local both = Driver.Shown(a.sCD) and a.isCharge and Driver.Shown(a.sCharge)
    if both then a.bothSeen = true end
    if not both and not (fresh and not a.bothSeen) then
        a.icdToZero = nil
    end
    if a.isCharge and not fresh and not Driver.Shown(a.sCharge) then a.chg = PlainCap(a) end
    local m, c = ShadowState(a)
    -- How this GCD spin draws; the wand's lock has its own look.
    local look = Store.Resolve(a.rec, "swipe", wandGCD and "wandSwipe" or "gcdSwipe")
    local noGCD = (look or "hidden") == "hidden"
    -- whether a GCD start must feed this icon (SPELL_UPDATE_COOLDOWN below)
    if not wandGCD then a.drawsGCD = not noGCD end

    -- Visible swipe. The shadows ignore the GCD, so a duration that lands while
    -- both are clear is the GCD (or a GCD-length blip): pureGCD draws it as an
    -- edge only, not the dark fill.
    local cooldown = a.frame.cooldown
    local pureGCD = false
    local overGCD   -- the GCD over a recharge
    local wantsGCD = a.isCharge and c and not noGCD and not disabled
        and Store.Resolve(a.rec, "swipe", "gcdOnRecharge") == true
    if hold then
        -- the running cooldown keeps the swipe it was given
    elseif a.frame._adPhaseUp then
        -- its totem or a set duration runs on it; their end re-feeds (Drivers\AD_DriverPhase.lua)
    elseif a.isCharge then
        if c and not m then
            local dur = C_Spell.GetSpellChargeDuration(sid, true)
            if dur then cooldown:SetCooldownFromDurationObject(dur, true)
            else cooldown:Clear() end
            -- the recharge has the swipe, so the GCD gets one over it where the
            -- player wants both; a lock of the spell's own that reads as
            -- recharging is no GCD
            if wantsGCD and not Driver.Shown(a.sCD) then
                overGCD = C_Spell.GetSpellCooldownDuration(sid)
            end
        elseif m then
            local dur = C_Spell.GetSpellCooldownDuration(sid, true)
            -- The last charge just pressed, and a proc may have handed it straight
            -- back: with GCD while recharging on, both swipes run as the game gives
            -- them, right either way. The look waits for the answer.
            if wantsGCD and onGcd and a.icdToZero and SH.Hidden(a.sCD) then
                overGCD = C_Spell.GetSpellCooldownDuration(sid)
                if not Driver.WaitsForNone(a.rec) then dur = C_Spell.GetSpellChargeDuration(sid, true) end
            end
            if dur then cooldown:SetCooldownFromDurationObject(dur, true)
            else cooldown:Clear() end
        else
            local dur = C_Spell.GetSpellCooldownDuration(sid, noGCD and true or nil)
            if dur and not (noGCD and onGcd) and not disabled then
                cooldown:SetCooldownFromDurationObject(dur, true)
                pureGCD = true
            else cooldown:Clear() end
        end
    else
        local dur = C_Spell.GetSpellCooldownDuration(sid, noGCD and true or nil)
        if dur and not (noGCD and onGcd) and not disabled then
            cooldown:SetCooldownFromDurationObject(dur, true)
            pureGCD = not m
        else cooldown:Clear() end
    end
    -- hidden GCD: one settled re-feed at its end picks up whatever real
    -- cooldown started underneath it (none can start under the wand's lock)
    if (noGCD or ride) and onGcd and not wandGCD then SchedulePostGCDRepush(a) end
    -- Recharging (a charge left, another on its way): the wait-for-no-charges
    -- options can suppress the dark fill and edge there.
    Factory.SetGCDPresentation(a.frame, a.rec, pureGCD, a.isCharge and c and not m, wandGCD)
    if overGCD or a.frame._adGcdCd then Factory.SetRechargeGCD(a.frame, a.rec, overGCD, wandGCD) end

    -- the count shows while the game gives it more than one charge, a proc's
    -- extra one included, as the action bar does
    local charges = a.isCharge or (PlainCap(a) or 0) > 1
    if a.standSid ~= sid then
        a.standSid, a.standsIn = sid, Driver.ShowsUses(a, sid)
    end
    if charges or not a.standsIn then
        Factory.SetChargeText(a.frame, a.rec, sid, charges)
    else
        Factory.SetUseCount(a.frame, sid)
    end
    -- charges-available flag for hide-duration-with-charges (shadow-derived)
    a.frame._adChargesAvail = (a.isCharge and c and not m) or nil
    Factory.ApplyDurationVis(a.frame, a.rec)
    ApplyKeybind(a)

    PushState(a)
    if rangeMoved then FeedUsability(a) end
end

local function FeedAll()
    for _, a in pairs(attached) do Feed(a) end
end

-- Which icons a SPELL_UPDATE_COOLDOWN moves, the Cooldown Manager's rule
-- (NeedsCooldownUpdate): no spell named, or a secret one, moves every icon; a
-- named spell or its base moves the icons on it; a GCD start also moves the
-- icons that draw the GCD. Everything else keeps its running shadows, whose
-- own end pushes the state. A frame's events are fed once. Forever keeps the
-- full feed: its ranks share a cooldown under other IDs.
local cdAll, cdGCD, cdSpells = false, false, {}
local GCD_CAT = Constants and Constants.SpellCooldownConsts
    and Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY

local function CdNamed(a)
    if a.effSid and cdSpells[a.effSid] then return true end
    local d = a.rec.driver
    if type(d) ~= "table" then return false end
    if d.spellID and cdSpells[d.spellID] then return true end
    if Store.HasSpellAlts(d) then
        for _, id in ipairs(Store.SpellChoices(d)) do
            if cdSpells[id] then return true end
        end
    end
    return false
end

local function FeedCdMoved()
    local all, gcd = cdAll, cdGCD
    cdAll, cdGCD = false, false
    if all then
        FeedAll()
    else
        for _, a in pairs(attached) do
            -- an icon not fed yet has no known look: fed
            if CdNamed(a) or (gcd and a.drawsGCD ~= false) then Feed(a) end
        end
    end
    wipe(cdSpells)
end

local function NoteCdEvent(spellID, baseSpellID, startCat)
    if NS.IsForever == true or spellID == nil or (issecretvalue and (issecretvalue(spellID)
        or issecretvalue(baseSpellID) or issecretvalue(startCat))) then
        cdAll = true
    else
        cdSpells[spellID] = true
        if baseSpellID then cdSpells[baseSpellID] = true end
        if GCD_CAT == nil or startCat == GCD_CAT then cdGCD = true end
    end
    Events.Coalesce("adcd_cdmoved", FeedCdMoved)
end

-- A one-charge spell gets its charge back from a proc too (Crash Lightning's
-- Storm Unleashed), with no cooldown update for it: every spell with charges reads.
local function FeedCharges()
    for _, a in pairs(attached) do
        if a.hasCharges then Feed(a) end
    end
end

-- A wand shot's own update: only the icons tracking the wand itself (the update
-- carries their cooldown) or drawing its lock re-read.
local function FeedWandLooks()
    for _, a in pairs(attached) do
        local sid = a.effSid or (a.rec.driver and a.rec.driver.spellID)
        if Driver.IsWandShot(sid)
            or (Store.Resolve(a.rec, "swipe", "wandSwipe") or "hidden") ~= "hidden" then
            Feed(a)
        end
    end
end

-- Items and trinkets
-- Item cooldowns are plain on retail 12.x, the one place SetCooldown is
-- allowed. They are unproven on Forever, so the plain path sits behind a
-- secrecy check: tonumber, compares and SetCooldown all throw on a secret.

local attachedItems = {}   -- [iconId] = { rec, frame }

-- An item icon with several items (driver.itemIDs, its first first) shows one:
-- the first you carry and are high enough level to use, else its first, out of
-- stock. Counts are plain (GetItemCount has no secret return); a secret one
-- still keeps the last pick.
Driver.liveItems = {}      -- [iconId] = the item it shows

function Driver.ItemUsable(id)
    local lvl = C_Item and C_Item.GetItemInfo and select(5, C_Item.GetItemInfo(id))
    if type(lvl) ~= "number" or (issecretvalue and issecretvalue(lvl)) or lvl <= 1 then return true end
    local me = UnitLevel and UnitLevel("player")
    if type(me) ~= "number" or (issecretvalue and issecretvalue(me)) then return true end
    return me >= lvl
end

-- true carried and usable, false not, nil unreadable
function Driver.ItemReady(id)
    local c = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, false, true)
    if type(c) ~= "number" or (issecretvalue and issecretvalue(c)) then return nil end
    return c > 0 and Driver.ItemUsable(id)
end

-- An item icon by its spell category (driver.category, the Cooldown Manager's
-- potions and healthstones): the item that last started the category's
-- cooldown, which every item in it shares. Its plain answer is kept on the
-- record (driver.itemID), so a later secret one (cooldowns restricted) still
-- has an item to read the shared cooldown from.
function Driver.CategoryItem(d)
    local f = C_Spell and C_Spell.GetLastCategoryCooldownSource
    if not f then return nil end
    local _, iid = f(d.category)
    if type(iid) ~= "number" or (issecretvalue and issecretvalue(iid)) or iid <= 0 then return nil end
    if d.itemID ~= iid then d.itemID = iid end
    return iid
end

-- A combat potion's buff on its icon, as the Cooldown Manager shows it: its
-- "On this icon" aura (driver.overlay with learn) gathers every potion buff it
-- can know before the drink, so the duration shows in combat from the first
-- one: each potion in your bags and the one last used from the category.
-- Plain reads only; a new ID re-sends the filters, which waits out combat. An
-- instant heal leaves no buff, so an extra ID never lights.
Driver.POTION_CAT = 4
Driver.POTION_IDS_MAX = 16
function Driver.PotionOverlay()
    return { on = true, learn = true, auraType = "buff", unit = "player" }
end

-- adds ids the overlay lacks (the cap keeps the oldest); true when it changed
function Driver.LearnInto(ov, ids)
    local list = Store.AuraIDList(ov)
    local have, added = {}, false
    for _, v in ipairs(list) do have[v] = true end
    for _, id in ipairs(ids) do
        if not have[id] and #list < Driver.POTION_IDS_MAX then
            list[#list + 1] = id
            have[id] = true
            added = true
        end
    end
    if added then
        ov.spellID = list[1]
        ov.spellIDs = (#list > 1) and list or nil
    end
    return added
end

-- the use spell of every potion in your bags (item data not loaded yet: skipped)
function Driver.BagPotionSpells()
    local out, seen = {}, {}
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemID and C_Item and C_Item.GetItemInfoInstant
        and C_Item.GetItemSpell) then
        return out
    end
    local consumable = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
    local potion = (Enum and Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Potion) or 1
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
            local iid = C.GetContainerItemID(bag, slot)
            if type(iid) == "number" and not (issecretvalue and issecretvalue(iid)) and not seen[iid] then
                seen[iid] = true
                local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(iid)
                if classID == consumable and subID == potion then
                    local _, sid = C_Item.GetItemSpell(iid)
                    if type(sid) == "number" and not (issecretvalue and issecretvalue(sid)) then
                        out[#out + 1] = sid -- raw-id: an item's use spell
                    end
                end
            end
        end
    end
    return out
end

-- Every learning combat potion icon takes what can be known now. A combat
-- potion icon made before this (an older import) gets the aura once; one
-- switched off keeps it off.
function Driver.LearnPotions()
    if not Store.EachRecord then return end
    local bag
    Store.EachRecord(function(id, rec)
        local d = rec.type == "icon" and rec.kind == "item" and type(rec.driver) == "table" and rec.driver
        if not (d and d.category) then return end
        if d.category == Driver.POTION_CAT and d.overlay == nil then
            d.overlay = Driver.PotionOverlay()
            Store.Dirty("style", id)
        end
        local ov = type(d.overlay) == "table" and d.overlay
        if not (ov and ov.learn == true) then return end
        bag = bag or Driver.BagPotionSpells()
        local ids = {}
        local f = C_Spell and C_Spell.GetLastCategoryCooldownSource
        local sid = f and f(d.category)
        if type(sid) == "number" and not (issecretvalue and issecretvalue(sid)) and sid > 0 then
            ids[1] = sid -- raw-id: the spell that last started the category
        end
        for _, v in ipairs(bag) do ids[#ids + 1] = v end
        if Driver.LearnInto(ov, ids) then Store.Dirty("style", id) end
    end)
end

local function QueueLearn()
    Events.Coalesce("adcd_potion", Driver.LearnPotions)
end
Events.On("PLAYER_ENTERING_WORLD", "adcd_potion", QueueLearn)
Events.On("BAG_UPDATE_DELAYED", "adcd_potion", QueueLearn)
Events.On("PLAYER_REGEN_ENABLED", "adcd_potion", QueueLearn)
Driver.QueueLearnPotions = QueueLearn

-- A trinket's on-use buff on its icon, as the Cooldown Manager shows it: its
-- "On this icon" aura (driver.overlay with worn) takes the buff IDs of the
-- trinket in the slot now, so it follows a swap as the icon's cooldown does.
-- Plain reads only; trinkets swap out of combat, and a new set re-sends the
-- filters, which waits out combat. IDs typed by hand end the following.
function Driver.TrinketOverlay()
    return { on = true, worn = true, auraType = "buff", unit = "player" }
end

-- the Manager's entries for the slot (the IDs it matches the buff by), then the
-- worn trinket's use spell; empty while nothing can be read
function Driver.WornBuffIDs(slot)
    local out, seen = {}, {}
    local function Add(v)
        if type(v) == "number" and not (issecretvalue and issecretvalue(v)) and v > 0 and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    local CV, M = C_CooldownViewer, NS.CDMMirror
    if CV and CV.GetCooldownViewerCategorySet and CV.GetCooldownViewerCooldownInfo and M then
        for _, name in ipairs({ "EquipSlotEssential", "EquipSlotTracked" }) do
            local set = CV.GetCooldownViewerCategorySet(M.Cat(name), true)
            if type(set) == "table" and M.Plain(set) then
                for i = 1, #set do
                    local info = M.Plain(set[i]) and M.CopyInfo(CV.GetCooldownViewerCooldownInfo(set[i]))
                    if info and info.equipSlot == slot then
                        for _, v in ipairs(M.AuraIDs(info)) do Add(v) end
                    end
                end
            end
        end
    end
    local iid = GetInventoryItemID and GetInventoryItemID("player", slot)
    if type(iid) == "number" and not (issecretvalue and issecretvalue(iid)) and C_Item and C_Item.GetItemSpell then
        local _, sid = C_Item.GetItemSpell(iid)
        Add(sid) -- raw-id: an item's use spell
    end
    return out
end

function Driver.LearnTrinkets()
    if not Store.EachRecord then return end
    local bySlot = {}
    Store.EachRecord(function(id, rec)
        local d = rec.type == "icon" and rec.kind == "trinket" and type(rec.driver) == "table" and rec.driver
        local ov = d and type(d.overlay) == "table" and d.overlay
        if not (ov and ov.worn == true) then return end
        local slot = tonumber(d.slotID) or 13
        bySlot[slot] = bySlot[slot] or Driver.WornBuffIDs(slot)
        local ids = bySlot[slot]
        -- nothing readable now (item data not in yet): the last set stays
        if #ids == 0 or table.concat(Store.AuraIDList(ov), ",") == table.concat(ids, ",") then return end
        local own = {}
        for i, v in ipairs(ids) do own[i] = v end
        ov.spellID = own[1]
        ov.spellIDs = (#own > 1) and own or nil
        Store.Dirty("style", id)
    end)
end

local function QueueTrinkets()
    Events.Coalesce("adcd_trinket", Driver.LearnTrinkets)
end
Events.On("PLAYER_ENTERING_WORLD", "adcd_trinket", QueueTrinkets)
Events.On("PLAYER_EQUIPMENT_CHANGED", "adcd_trinket", QueueTrinkets)
if C_CooldownViewer then Events.On("COOLDOWN_VIEWER_DATA_LOADED", "adcd_trinket", QueueTrinkets) end
Driver.QueueLearnTrinkets = QueueTrinkets

-- the item to show, or nil while a read is unreadable
function Driver.PickItem(d)
    if d.category then return Driver.CategoryItem(d) end
    local first = tonumber(d.itemID)
    if not first then return nil end
    local ok = Driver.ItemReady(first)
    if ok == nil then return nil end
    if ok then return first end
    if type(d.itemIDs) == "table" then
        for _, v in ipairs(d.itemIDs) do
            local id = tonumber(v)
            if id and id ~= first then
                local r = Driver.ItemReady(id)
                if r == nil then return nil end
                if r then return id end
            end
        end
    end
    return first
end

-- the item an icon shows now: its pick when it has several, else its item
function Driver.LiveItem(rec)
    local d = rec and rec.driver
    if not (type(d) == "table" and rec.kind == "item") then return nil end
    if type(d.itemIDs) ~= "table" and not d.category then return tonumber(d.itemID) end
    return Driver.liveItems[rec.id] or tonumber(d.itemID)
end

-- An item you carry but can't use now (a Healthstone used this fight, the
-- wrong zone, a missing requirement): the game's own answer, its Can't use it
-- state, as Blizzard's buttons tint it (IsUsableItem has no secret return; a
-- secret one keeps the last). Out of stock wins, so an empty bag never reads
-- as can't use. The game says no for an item with no use of its own too (a
-- passive trinket, an Ankh): "nouse", which wears no Can't use it look and is
-- not usable either. So does one whose data still loads, until it is known.
function Driver.ItemUsabilityCode(a)
    local rec, f = a.rec, a.frame
    if rec.kind ~= "item" or f._adItemEmpty or not (C_Item and C_Item.IsUsableItem) then
        return nil
    end
    local iid = Driver.LiveItem(rec)
    if not iid then return nil end
    local usable = C_Item.IsUsableItem(iid)
    if issecretvalue and issecretvalue(usable) then return f._adUsability end
    if usable ~= false then return nil end
    local use = Driver.ItemHasUse(iid)
    if use == nil then return f._adUsability or "nouse" end
    return use and "unusable" or "nouse"
end

-- A trinket with no use spell. Item data not loaded yet reads as on-use, so a
-- real one is never hidden: the game is asked for it, and its arrival
-- re-feeds the trinket icons (GET_ITEM_INFO_RECEIVED in EnsureEvents).
Driver.itemDataWanted = false
-- A trinket slot set to skip some trinkets (driver.skipItems, item IDs): one
-- of them in the slot hides the icon as a passive one does, and frees its
-- cell in a dynamic group. A secret id is never one of them.
function Driver.SkipsItem(rec, itemID)
    local list = rec and rec.driver and rec.driver.skipItems
    if type(list) ~= "table" or (issecretvalue and issecretvalue(itemID)) then return false end
    for _, v in ipairs(list) do
        if v == itemID then return true end
    end
    return false
end

-- A trinket item (its equip slot), plain from the item's static data.
function Driver.IsTrinketItem(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant) or (issecretvalue and issecretvalue(itemID)) then return false end
    local _, _, _, loc = C_Item.GetItemInfoInstant(itemID)
    return loc == "INVTYPE_TRINKET"
end

function Driver.IsPassiveItem(itemID)
    if not (C_Item and C_Item.GetItemSpell) then return false end
    if C_Item.GetItemSpell(itemID) ~= nil then return false end
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        Driver.itemDataWanted = true
        return false
    end
    return true
end

-- Whether an item has a use of its own: nil while its data loads. Kept once
-- known: an item's use never changes.
Driver.itemUse = {}   -- [itemID] = true | false
function Driver.ItemHasUse(itemID)
    local use = Driver.itemUse[itemID]
    if use ~= nil then return use end
    if not (C_Item and C_Item.GetItemSpell) then return true end
    if Driver.IsPassiveItem(itemID) then
        use = false
    elseif C_Item.GetItemSpell(itemID) ~= nil then
        use = true
    end
    Driver.itemUse[itemID] = use
    return use
end

-- Whether an item is worn: true or false, nil on a secret read.
function Driver.Worn(itemID)
    local IE = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
    if not IE then return nil end
    local on = IE(itemID)
    if issecretvalue and issecretvalue(on) then return nil end
    return on == true
end

-- onCd is always plain here: from plain numbers or the widget's IsShown.
local function FinishItemState(a, onCd)
    local rec = a.rec
    if a.lastOn == true and onCd == false then
        PlayReadyAlert(rec)
    end
    if a.lastOn == false and onCd == true then
        PlayAlert(rec, "cooldownSoundEnabled", "cooldownSound")
    end
    a.lastOn = onCd
    Factory.SetState(a.frame, rec, onCd, onCd)
end

-- The cooldown an item icon reads, the same read as FeedItem's.
local function ReadItemCd(a)
    local rec = a.rec
    local d = rec.driver or {}
    if rec.kind == "trinket" then return GetInventoryItemCooldown("player", d.slotID or 13) end
    if rec.kind ~= "item" then return nil end
    local iid = d.itemID
    if type(d.itemIDs) == "table" or d.category ~= nil then iid = Driver.liveItems[rec.id] or d.itemID end
    if iid and C_Container and C_Container.GetItemCooldown then return C_Container.GetItemCooldown(iid) end
end

-- What a feed read, an item-GCD blip kept as no cooldown. A secret read keeps
-- nothing, so the next bag cooldown event feeds again.
local function NoteItemCd(a, start, duration, enable)
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enable)) then
        a.cdKnown = false
        return
    end
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    if duration <= 1.5 then start, duration = 0, 0 end
    a.cdKnown, a.cdStart, a.cdDur, a.cdEnable = true, start, duration, enable
end

local function ItemCdMoved(a)
    if not a.cdKnown then return true end
    -- A category icon follows the item that last started the category: a new
    -- one (the first potion of the session included) moves it. Secret when
    -- cooldowns are restricted: then the shared cooldown below still moves.
    local d = a.rec.driver
    if a.rec.kind == "item" and type(d) == "table" and d.category and C_Spell and C_Spell.GetLastCategoryCooldownSource then
        local _, src = C_Spell.GetLastCategoryCooldownSource(d.category)
        if not (issecretvalue and issecretvalue(src)) and type(src) == "number" and src > 0
            and src ~= (Driver.liveItems[a.rec.id] or d.itemID) then
            return true
        end
    end
    local start, duration, enable = ReadItemCd(a)
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enable)) then return true end
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    if duration <= 1.5 then start, duration = 0, 0 end
    return start ~= a.cdStart or duration ~= a.cdDur or enable ~= a.cdEnable
end

-- seconds after each loading screen for the two extra item passes
Driver.ART_PASSES = { 1, 3 }

-- The art follows the item an icon shows. After a loading screen the slot or
-- the item's data can come a feed after the restyle, with no equipment event,
-- so a stand-in picture (the question mark, an empty slot's art while the
-- slot holds an item) is read again on each feed until the item's own comes.
-- A restyle during one can paint the stand-in over an item already followed.
function Driver.StandInArt(rec, tex)
    return tex == Factory.QUESTION_MARK
        or (rec.kind == "trinket" and tex == Factory.TRINKET_EMPTY)
        or (rec.kind == "ammo" and Factory.AmmoEmptyTexture ~= nil and tex == Factory.AmmoEmptyTexture())
end

function Driver.FollowArt(a, iid)
    local f = a.frame
    if f._adLiveItem == iid and not f._adArtWait
        and not (iid ~= nil and f._adArt ~= nil and Driver.StandInArt(a.rec, f._adArt)) then
        return
    end
    f._adLiveItem = iid
    local tex = Factory.GetTexture(a.rec)
    if issecretvalue and issecretvalue(tex) then
        f.icon:SetTexture(tex)
        f._adArt, f._adArtWait = nil, nil
        return
    end
    if tex ~= f._adArt then
        f.icon:SetTexture(tex)
        f._adArt = tex
    end
    f._adArtWait = (iid ~= nil and Driver.StandInArt(a.rec, tex)) or nil
    -- its data arriving later fires GET_ITEM_INFO_RECEIVED: a feed then
    if f._adArtWait then Driver.itemDataWanted = true end
end

local function FeedItem(a, why)
    local rec = a.rec
    local d = rec.driver or {}
    -- several items: the one it shows gives the art, cooldown and count
    local iid = d.itemID
    local several = rec.kind == "item" and (type(d.itemIDs) == "table" or d.category ~= nil)
    if several then
        local pick = Driver.PickItem(d)
        if pick then Driver.liveItems[rec.id] = pick end
        iid = Driver.liveItems[rec.id] or d.itemID
    end
    if rec.kind == "item" then Driver.FollowArt(a, iid) end
    local start, duration, enable
    if rec.kind == "trinket" then
        start, duration, enable = GetInventoryItemCooldown("player", d.slotID or 13)
    elseif C_Container and C_Container.GetItemCooldown and iid then
        start, duration, enable = C_Container.GetItemCooldown(iid)
    end
    NoteItemCd(a, start, duration, enable)
    -- Count first, whatever the cooldown secrecy: SetText takes it raw (a
    -- secret-safe sink); the empty flag changes only on a plain count. With
    -- several items, none you can use reads as out of stock.
    if rec.kind == "item" and iid and C_Item and C_Item.GetItemCount then
        local cnt = C_Item.GetItemCount(iid, false, true)
        if Store.Resolve(rec, "text", "stackText") ~= false then
            a.frame.stackText:SetText(cnt)
        end
        Driver.Note(a, why or "feed", (issecretvalue and issecretvalue(cnt)) and "secret" or cnt)
        if cnt ~= nil and not (issecretvalue and issecretvalue(cnt)) then
            a.cnt, a.cntItem = cnt, iid
            if several then
                local r = Driver.ItemReady(iid)
                if r ~= nil then a.frame._adItemEmpty = not r end
            else
                a.frame._adItemEmpty = (cnt == 0)
            end
        end
    elseif rec.kind ~= "item" then
        Driver.Note(a, why or "feed")
    end
    -- an item worn in a slot: on or off, a plain read (a secret keeps the last)
    if rec.kind == "item" then
        if iid and not several and NS.Schema.Wearable(iid) then
            local on = Driver.Worn(iid)
            if on ~= nil then a.frame._adUnworn = (not on) or nil end
        else
            a.frame._adUnworn = nil
        end
        -- a passive trinket has no use, so it is never "ready" (no Ready glow); other items keep theirs
        a.frame._adNoUse = (iid and not several and Driver.IsTrinketItem(iid) and Driver.IsPassiveItem(iid)) or nil
    end
    if rec.kind == "trinket" then
        -- The item id is plain, and a secret compared with nil still gives a
        -- plain false, so this is legal either way.
        local iid = GetInventoryItemID("player", d.slotID or 13)
        a.frame._adItemEmpty = (iid == nil) or nil
        a.frame._adPassive = (iid ~= nil and ((Store.Resolve(rec, "trinket", "onlyOnUse") == true
            and Driver.IsPassiveItem(iid)) or Driver.SkipsItem(rec, iid))) or nil
        -- the trinket worn here has no use: never "ready" (no Ready glow)
        a.frame._adNoUse = (iid ~= nil and not (issecretvalue and issecretvalue(iid)) and Driver.IsPassiveItem(iid)) or nil
        -- the art follows the item worn (Driver.FollowArt)
        if not (issecretvalue and issecretvalue(iid)) then Driver.FollowArt(a, iid) end
    end
    -- Ammo: the equipped stack. GetInventoryItemCount has no secrecy annotation
    -- and Blizzard's item buttons compare it; it still goes to SetText raw.
    if rec.kind == "ammo" then
        local cnt = GetInventoryItemCount("player", AMMO_SLOT)
        if Store.Resolve(rec, "text", "stackText") ~= false then
            a.frame.stackText:SetText(cnt or "")
            Factory.AmmoCountColor(a.frame.stackText, rec, "stackColor")
        end
        local aid = GetInventoryItemID("player", AMMO_SLOT)
        a.frame._adItemEmpty = (aid == nil) or nil
        -- the art follows the ammo worn (Driver.FollowArt)
        if not (issecretvalue and issecretvalue(aid)) then Driver.FollowArt(a, aid) end
    end
    -- the state paint below carries it (after the empty flag, which wins)
    if rec.kind == "item" then a.frame._adUsability = Driver.ItemUsabilityCode(a) end
    -- its totem or a set duration runs on the cooldown: the last state holds
    -- until their end re-feeds (Drivers\AD_DriverPhase.lua)
    if a.frame._adPhaseUp then
        FinishItemState(a, a.lastOn == true)
        return
    end
    -- Secret item cooldowns (spell ones are secret on Forever) go through a
    -- duration object, which accepts secrets; the state is read back off the
    -- widget and OnCooldownDone re-feeds at expiry. No arithmetic on a secret.
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration)
        or issecretvalue(enable)) then
        if a.held then
            a.held = nil
            if a.frame.cooldown.Resume then a.frame.cooldown:Resume() end
        end
        if C_DurationUtil and C_DurationUtil.CreateDuration then
            local durObj = a.durObj
            if not durObj then
                durObj = C_DurationUtil.CreateDuration()
                a.durObj = durObj
            end
            durObj:SetTimeFromStart(start, duration)
            -- a widget that carries a script refuses a secret duration
            a.frame.cooldown:SetScript("OnCooldownDone", nil)
            a.frame.cooldown:SetCooldownFromDurationObject(durObj)
            local id = rec.id
            a.frame.cooldown:SetScript("OnCooldownDone", function(w)
                w:SetScript("OnCooldownDone", nil)
                local live = attachedItems[id]
                if live then FeedItem(live, "cooldown done") end
            end)
            FinishItemState(a, Driver.Shown(a.frame.cooldown))
        end
        return
    end
    start = tonumber(start) or 0
    duration = tonumber(duration) or 0
    -- A potion or healthstone used in combat: the game holds its cooldown
    -- until combat ends and reports it not enabled. Not ready: its timer
    -- shows held full, and runs from combat's end (PLAYER_REGEN_ENABLED).
    local cd = a.frame.cooldown
    if (enable == 0 or enable == false) and duration > 1.5 then
        cd:SetCooldown(GetTime(), duration)
        if cd.Pause then cd:Pause() end
        a.held = true
        FinishItemState(a, true)
        return
    end
    if a.held then
        a.held = nil
        if cd.Resume then cd:Resume() end
    end
    -- >1.5s filters the item-GCD blip, the standard item-cooldown rule
    local onCd = (enable == 1 or enable == true) and duration > 1.5
        and (start + duration - GetTime()) > 0
    if onCd then
        a.frame.cooldown:SetCooldown(start, duration)
        -- item events do not reliably fire at expiry: one settle re-check
        if not a.expiryQueued then
            a.expiryQueued = true
            local rem = start + duration - GetTime()
            C_Timer.After(math.max(rem, 0) + 0.05, function()
                a.expiryQueued = nil
                local live = attachedItems[rec.id]
                if live then FeedItem(live, "cooldown end") end
            end)
        end
    else
        a.frame.cooldown:Clear()
    end
    FinishItemState(a, onCd)
end

-- Every item icon's Can't use it state, on the usability pass and the edges
-- that move it (combat, the zone, a boss fight, the item's own use); a repaint
-- only on a change.
local function FeedItemUsability()
    for _, a in pairs(attachedItems) do
        if a.rec.kind == "item" then Factory.SetUsability(a.frame, a.rec, Driver.ItemUsabilityCode(a)) end
    end
end

-- The game's answer lags its event a little (a Healthstone's once-per-combat
-- lock reads usable on the cast itself): read now and once more just after.
Driver.ITEM_USAB_LAG = 0.15
local itemUsabLater = false
local function FeedItemUsabilitySoon()
    FeedItemUsability()
    if itemUsabLater or next(attachedItems) == nil then return end
    itemUsabLater = true
    C_Timer.After(Driver.ITEM_USAB_LAG, function()
        itemUsabLater = false
        FeedItemUsability()
    end)
end

-- The usability pass runs many times a second in combat, and the game's item
-- answer is a slow read that moves on few edges (each read at once above):
-- from the pass, items are read at most every ITEM_USAB_GAP, the last request
-- always served.
Driver.ITEM_USAB_GAP = 1
local itemPassAt, itemPassGen, itemPassArmed = -math.huge, 0, false
-- a read stands any waiting one down
local function ItemPassRead()
    itemPassAt, itemPassArmed, itemPassGen = GetTime(), false, itemPassGen + 1
    FeedItemUsability()
end
local function ItemUsabilityFromPass()
    if next(attachedItems) == nil then return end
    local wait = itemPassAt + Driver.ITEM_USAB_GAP - GetTime()
    if wait <= 0 then
        ItemPassRead()
        return
    end
    if itemPassArmed then return end
    itemPassArmed = true
    local gen = itemPassGen
    C_Timer.After(wait, function()
        if gen == itemPassGen then ItemPassRead() end
    end)
end

-- the cast is an item icon's use spell; an item's use spell never changes, so
-- it is read once (an item still loading answers nothing and is read again)
local useSpellOf = {}   -- [itemID] = its use spell
function Driver.IsItemUseSpell(spellID)
    if not (spellID and C_Item and C_Item.GetItemSpell) then return false end
    for _, a in pairs(attachedItems) do
        local iid = a.rec.kind == "item" and Driver.LiveItem(a.rec)
        if iid then
            local sid = useSpellOf[iid]
            if sid == nil then
                local _, s = C_Item.GetItemSpell(iid)
                if type(s) == "number" and not (issecretvalue and issecretvalue(s)) then
                    useSpellOf[iid] = s
                    sid = s
                end
            end
            if sid == spellID then return true end
        end
    end
    return false
end

-- Usability and range (spells)
-- A secret boolean (restricted content) throws on a test: check it first.
-- A feed whose plain inputs match the frame's last signature stops before the
-- setters; every other writer of these visuals drops f._adUsabSig.
local CODE_N = { range = 1, nomana = 2, unusable = 3 }

FeedUsability = function(a)
    -- the tracked rank / override: mana cost and range belong to it
    local sid = EffOf(a)
    if not sid then return end
    UsabCfg(a)
    local f = a.frame
    local code
    if RangeByEvent() then
        -- the engine's last plain answer: out only on checksRange true, isInRange false
        SetRangeWant(a, a.rangeOn and sid or nil)
        if a.rangeOn and NS.DriverRange.SpellOut(sid) then code = "range" end
    elseif a.rangeOn and C_Spell.IsSpellInRange then
        local target = passTarget
        if not inPass then target = MaybeTarget() end
        if target then
            local inRange = C_Spell.IsSpellInRange(sid, "target")
            if not (issecretvalue and issecretvalue(inRange)) and inRange == false then
                code = "range"
            end
        end
    end
    -- out of range and can't use it can hold together: also = the second
    local u, also
    if C_Spell.IsSpellUsable then
        local m
        u, m = UsableKeys(sid)
        -- a secret in either answer leaves the icon usable
        if u ~= 3 and m ~= 3 then
            local use = (m == 1 and "nomana") or (u == 2 and "unusable") or nil
            if code then also = use else code = use end
        end
    end
    -- the usable sound's input: pressable now, nil when unknown
    local now
    if a.edgeOn and u and u ~= 3 then now = u == 1 and not f._adOnCooldown end
    local sig = sid * 64 + (CODE_N[also] or 0) * 16 + (CODE_N[code] or 0) + (now == nil and 0 or (now and 4 or 8))
    if f._adUsabSig == sig then return end
    f._adUsabSig = sig
    Factory.SetUsability(f, a.rec, code, also)
    if a.edgeOn then EdgeFrom(a, now) else a.usableLast = nil end
end

-- One read per spell per pass. An icon is fed only when an input of its last
-- feed moved: the spell, its usable and no-mana answers, its cooldown flag,
-- the settings, or a writer dropped its signature. Range answers arrive by
-- their own event and feed their icons there; the fallback range read feeds all.
local function FeedUsabilityAll()
    wipe(passU)
    wipe(passM)
    local byEvent = RangeByEvent()
    -- one target read per pass, for the fallback's range reads only
    inPass, passTarget = true, (not byEvent) and MaybeTarget()
    for _, a in pairs(attached) do
        local f = a.frame
        local sid = EffOf(a)
        local gate
        if byEvent and sid and C_Spell.IsSpellUsable then
            local u, m = UsableKeys(sid)
            gate = sid * 32 + u * 4 + m + (f._adOnCooldown and 16 or 0)
        end
        if gate == nil or gate ~= a.usabGate or f._adUsabSig == nil or a.cfgGen ~= cfgGen then
            FeedUsability(a)
        end
        a.usabGate = gate
    end
    inPass = false
    ItemUsabilityFromPass()
end

-- A range answer moved: repaint only the icons on that spell.
local function OnSpellRange(sid)
    local set = rangeIcons[sid]
    if not set then return end
    for _, a in pairs(set) do
        a.frame._adUsabSig = nil
        FeedUsability(a)
    end
end

PlayReadyAlert = function(rec)
    PlayAlert(rec, "readySoundEnabled", "readySound")
end

-- Totems
-- GetTotemDuration(slot) gives a duration object while the slot is live and
-- nothing when empty, so a shadow's IsShown() is the state. GetTotemInfo's
-- haveTotem is a secret boolean. A live totem shows as ready. An icon that
-- follows one totem by spell asks NS.DriverTotem which slot holds it.

local attachedTotems = {}     -- [iconId] = { rec, frame, shadow }
local totemShadowCache = {}   -- [iconId] = shadow, kept across detach

local function FeedTotem(a)
    local DT = NS.DriverTotem
    local slot
    if DT then slot = DT.SlotFor(a.rec) else slot = (a.rec.driver and a.rec.driver.slot) or 1 end
    local dur = slot and GetTotemDuration and GetTotemDuration(slot)
    if not (slot and dur and a.shadow.SetCooldownFromDurationObject) then dur = nil end
    Driver.FeedShadow(a.shadow, dur, slot, "totem")
    if dur then a.frame.cooldown:SetCooldownFromDurationObject(dur, true) else a.frame.cooldown:Clear() end
    -- totem art follows the live totem (display-only field, safe sink); an
    -- empty slot's art reads the shadow through Driver.TotemLive
    a.frame.icon:SetTexture(Factory.GetTexture(a.rec))
    local active = Driver.Shown(a.shadow)
    Factory.SetState(a.frame, a.rec, not active, not active)
    if DT then DT.Pulse(a.frame, a.rec, slot, active) end
    -- the Out of range look shows only while the totem is out
    if NS.TotemRange then NS.TotemRange.Feed(a.rec, a.frame, active) end
    -- an Any icon counts every one of its totems out (two hawks: "2"), and
    -- the count drives its Totems at a count look
    Factory.SetStack(a.frame, DT and DT.Count(a.rec) or nil)
    Factory.FeedChargeGate(a.frame)
end

-- Whether a totem icon's slot is live, from its shadow (a plain boolean); nil
-- before the icon is fed. Factory's totem art reads it on every repaint.
function Driver.TotemLive(rec)
    local a = rec and attachedTotems[rec.id]
    if not (a and a.shadow) then return nil end
    return Driver.Shown(a.shadow)
end

local function FeedAllTotems()
    for _, a in pairs(attachedTotems) do FeedTotem(a) end
end
Driver.FeedTotems = FeedAllTotems

local function FeedAllItems()
    for _, a in pairs(attachedItems) do FeedItem(a, "all items") end
end

-- The bag cooldown event comes with every global cooldown: an item icon is fed
-- only when its own cooldown moved (an item used, a cooldown run out), and
-- then the Can't use it states are read. Counts ride BAG_UPDATE_DELAYED.
local function FeedMovedItems()
    local moved = false
    for _, a in pairs(attachedItems) do
        if ItemCdMoved(a) then
            moved = true
            FeedItem(a, "cooldown moved")
        end
    end
    if moved then FeedItemUsabilitySoon() end
end

-- The Count text on spell icons: ammo (arrows on Auto Shot), reagents (the
-- casts left) or an item's count. Factory.ApplyStyle owns the look and
-- Show/Hide; this sets only the number, which may be secret (type() only).
local function ApplyAmmoText(a)
    local f, rec = a.frame, a.rec
    if not (f and f.ammoText) then return end
    if Store.Resolve(rec, "text", "ammoText") ~= true then
        f.ammoText:SetText("")
        return
    end
    local n = Factory.CountValue(rec, EffOf(a))
    if type(n) == "number" then f.ammoText:SetText(n) else f.ammoText:SetText("") end
    Factory.AmmoCountColor(f.ammoText, rec, "ammoColor")
end

local function FeedAmmoAll()
    for _, a in pairs(attached) do ApplyAmmoText(a) end
    FeedAllItems()
end

Driver.CountTurned = ApplyAmmoText

-- A spell's casts left move as it is cast, with no bag event. The game can call
-- a spell a stand-in only while it is one, so one that was not is asked again.
function Driver.FeedCastCounts()
    for _, a in pairs(attached) do
        ApplyAmmoText(a)
        local sid = a.effSid
        if sid and not a.isCharge and (PlainCap(a) or 0) <= 1 then
            if not a.standsIn then a.standsIn = Driver.ShowsUses(a, sid) end
            if a.standsIn then Factory.SetUseCount(a.frame, sid) end
        end
    end
end

-- Whether an item icon can show itemID: its item (a category icon keeps its last used there) or one of its list.
function Driver.ItemShows(rec, itemID)
    local d = rec.driver
    if type(d) ~= "table" then return false end
    if d.itemID == itemID then return true end
    if type(d.itemIDs) == "table" then
        for _, id in ipairs(d.itemIDs) do
            if id == itemID then return true end
        end
    end
    return false
end

-- The game names the item whose count changed: the icons that can show it update at once, the bag pass stays
-- behind as the catch-all.
function Driver.OnItemCount(_, itemID)
    if type(itemID) ~= "number" or (issecretvalue and issecretvalue(itemID)) then return end
    for _, a in pairs(attachedItems) do
        if a.rec.kind == "item" and Driver.ItemShows(a.rec, itemID) then FeedItem(a, "count event") end
    end
end

-- Some count changes never send BAG_UPDATE_DELAYED (items a spell makes or spends). BAG_UPDATE re-reads each item
-- icon's count and feeds only the icons whose count or shown item moved; never on the bag cooldown event, which
-- comes with every global cooldown.
function Driver.RecountItems()
    local F = C_Item and C_Item.GetItemCount
    if not F then return end
    for _, a in pairs(attachedItems) do
        local d = a.rec.driver
        if a.rec.kind == "item" and type(d) == "table" then
            local iid = d.itemID
            if type(d.itemIDs) == "table" or d.category ~= nil then iid = Driver.PickItem(d) or Driver.liveItems[a.rec.id] or iid end
            local c = iid and F(iid, false, true)
            if c ~= nil and not (issecretvalue and (issecretvalue(c) or issecretvalue(iid)))
                and (c ~= a.cnt or iid ~= a.cntItem) then
                FeedItem(a, "bag recount")
            end
        end
    end
end
local function QueueRecount() Events.Coalesce("adcd_recount", Driver.RecountItems) end

local USAB_GAP = 0.25   -- out of combat, seconds between usability passes at most
Driver.USAB_COMBAT_GAP = 0.1   -- in combat
-- The bag event comes with every global cooldown, and each check reads every
-- item's cooldown: in combat it runs at most this often (its last request
-- always runs). An item just used is checked the next frame.
Driver.ITEM_COMBAT_GAP = 0.25
Driver.ITEM_USED_SECS = 1
local itemUsedAt = -math.huge
local function QueueMovedItems(urgent)
    Events.CoalesceCapped("adcd_moveditems", FeedMovedItems, 0, urgent, Driver.ITEM_COMBAT_GAP)
end
-- A talent that replaces a spell moves what Store.TrackedSpellID answers;
-- SPELLS_CHANGED should follow, these catch a client that sends only them.
Driver.TALENT_EVENTS = { "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }
Driver.ITEM_USAB_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_START",
    "ENCOUNTER_END" }
local function EventValid(e)
    return (not (C_EventUtils and C_EventUtils.IsEventValid)) or C_EventUtils.IsEventValid(e) == true
end
local registered = false
local function EnsureEvents()
    if registered then return end
    registered = true
    Events.On("SPELL_UPDATE_COOLDOWN", "adcd", function(_, spellID, baseSpellID, _, startCat)
        -- a wand shot's own update carries only its lock
        if Driver.IsWandShot(spellID) or Driver.IsWandShot(baseSpellID) then
            Events.Coalesce("adcd_feedwand", FeedWandLooks)
            return
        end
        NoteCdEvent(spellID, baseSpellID, startCat)
    end)
    Events.On("SPELL_UPDATE_CHARGES", "adcd", function()
        Driver.chargesAt = GetTime()
        Events.Coalesce("adcd_feedcharges", FeedCharges)
    end)
    Events.On("UNIT_SPELLCAST_SUCCEEDED", "adcd", function(_, unit, _, spellID)
        if unit ~= "player" then return end
        Driver.NoteCast(spellID)
        -- an item used: its Can't use it state may follow (a Healthstone)
        if Driver.IsItemUseSpell(spellID) then
            Events.Coalesce("adcd_itemusab", FeedItemUsabilitySoon)
            itemUsedAt = GetTime()
            QueueMovedItems(true)
        end
        for _, a in pairs(attached) do
            -- an icon with several spells turns to the one just cast (and feeds)
            local turned = a.rec.driver and Store.HasSpellAlts(a.rec.driver) and Driver.TurnTo(a, spellID)
            -- the cast carries the rank / override id (Auto rank)
            if not turned and a.rec.driver
                and Store.SpellMatch(Store.ShownSpell(a.rec.driver), spellID, a.effSid) then
                -- Before the feed, the shadows still hold the state the cast
                -- came from: a cast while a charge was coming back spent the
                -- last of two (the cooldown events only queue their feeds).
                -- Three or more: our own count says (a.chg, nil = not known).
                local spends = a.isCharge and Driver.SpendsCharge(a, spellID)
                if spends then
                    if a.chg then a.chg = math.max(a.chg - 1, 0) end
                    if a.maxCharges == 2 then
                        a.icdToZero = Driver.Shown(a.sCharge)
                    elseif a.chg then
                        a.icdToZero = a.chg == 0
                    else
                        a.icdToZero = nil
                    end
                    a.castAt, a.bothSeen, a.spentAt = GetTime(), nil, nil
                end
                -- the grace only while a charge is known to be left: with no
                -- count it would hold every last charge in colour for a second
                if spends and not a.icdToZero and (a.maxCharges == 2 or a.chg ~= nil)
                    and Store.Resolve(a.rec, "states", "skipShortLocks") == true then
                    a.lockUntil = GetTime() + LOCK_GRACE
                    ArmLockEnd(a)
                elseif spends then
                    a.lockUntil = nil
                end
                Feed(a)
            end
        end
    end, { "player" })
    Events.On("BAG_UPDATE_COOLDOWN", "adcd", function()
        QueueMovedItems(GetTime() - itemUsedAt < Driver.ITEM_USED_SECS)
    end)
    Events.On("BAG_UPDATE", "adcd", QueueRecount)
    -- a cooldown held through combat starts as it ends
    Events.On("PLAYER_REGEN_ENABLED", "adcd_held", function()
        Events.Coalesce("adcd_feeditems", FeedAllItems)
    end)
    Events.On("BAG_UPDATE_DELAYED", "adcd", function()
        -- item counts move without a cooldown event
        Events.Coalesce("adcd_feedammo", FeedAmmoAll)
    end)
    if EventValid("ITEM_COUNT_CHANGED") then Events.On("ITEM_COUNT_CHANGED", "adcd", Driver.OnItemCount) end
    if EventValid("SPELL_UPDATE_USES") then
        Events.On("SPELL_UPDATE_USES", "adcd_uses", function()
            Events.Coalesce("adcd_castcounts", Driver.FeedCastCounts)
        end)
    end
    -- Ammo shrinks as you shoot; Blizzard's paper doll tracks it by this event.
    Events.On("UNIT_INVENTORY_CHANGED", "adcd_ammo", function(_, unit)
        if unit and unit ~= "player" then return end
        Events.Coalesce("adcd_feedammo", FeedAmmoAll)
    end, { "player" })
    -- SPELL_UPDATE_USABLE comes ten times a second while power moves: the pass
    -- runs at most every USAB_GAP out of combat and USAB_COMBAT_GAP in it (a
    -- tint is only a look, and the last request always runs); a new target and
    -- combat's start run it the next frame.
    Events.On("SPELL_UPDATE_USABLE", "adcd", function()
        Events.CoalesceCapped("adcd_usab", FeedUsabilityAll, USAB_GAP, false, Driver.USAB_COMBAT_GAP)
    end)
    Events.On("PLAYER_TARGET_CHANGED", "adcd_usab", function()
        Events.CoalesceCapped("adcd_usab", FeedUsabilityAll, USAB_GAP, true)
    end)
    Events.On("PLAYER_REGEN_DISABLED", "adcd_usab", function()
        Events.CoalesceCapped("adcd_usab", FeedUsabilityAll, USAB_GAP, true)
    end)
    Events.On("PLAYER_TOTEM_UPDATE", "adcd_totem", function()
        Events.Coalesce("adcd_feedtotems", FeedAllTotems)
    end)
    -- Range answers arrive by event. The 0.25 s pulse is only the fallback for
    -- a client without C_Spell.EnableSpellRangeCheck, which has no such event.
    if RangeByEvent() then
        NS.DriverRange.OnSpellRange("adcd", OnSpellRange)
    elseif not rangeTicker and C_Timer and C_Timer.NewTicker then
        rangeTicker = C_Timer.NewTicker(0.25, function()
            if MaybeTarget() then FeedUsabilityAll() end
        end)
    end
    Events.On("PLAYER_EQUIPMENT_CHANGED", "adcd_items", function()
        Events.Coalesce("adcd_feedammo", FeedAmmoAll)
    end)
    -- a level can make a better item of a several-item icon usable
    Events.On("PLAYER_LEVEL_UP", "adcd_items", function()
        Events.Coalesce("adcd_feeditems", FeedAllItems)
    end)
    -- a trinket read as on-use while its data loaded: settle it now
    Events.On("GET_ITEM_INFO_RECEIVED", "adcd_items", function()
        if not Driver.itemDataWanted then return end
        Driver.itemDataWanted = false
        Events.Coalesce("adcd_feeditems", FeedAllItems)
    end)
    -- an item's usability moves with combat, the zone and a boss fight
    -- (the usability pass catches the rest, at most every ITEM_USAB_GAP)
    for _, e in ipairs(Driver.ITEM_USAB_EVENTS) do
        if EventValid(e) then
            Events.On(e, "adcd_itemusab", function() Events.Coalesce("adcd_itemusab", FeedItemUsabilitySoon) end)
        end
    end
    -- The cache must be stale before icons re-resolve; KeybindFor rebuilds it.
    local function KBAll()
        for _, a in pairs(attached) do ApplyKeybind(a) end
        for _, a in pairs(attachedItems) do ApplyKeybind(a) end
        for _, a in pairs(attachedTotems) do ApplyKeybind(a) end
    end
    local function KBRefresh()
        kbDirty = true
        Events.Coalesce("adcd_kb_all", KBAll)
    end
    Events.On("PLAYER_ENTERING_WORLD", "adcd", function()
        -- addon bars build at their own login step: re-discover them and
        -- re-read every key after each loading screen
        addonButtonsBuilt = false
        kbDirty = true
        Events.Coalesce("adcd_feedall", FeedAll)
        Events.Coalesce("adcd_feedammo", FeedAmmoAll)
        -- item, trinket and ammo slots can fill seconds later with no event:
        -- two more item passes (a pass is a few reads per item icon), and the
        -- keys with them: a macro names no item until its data is in
        for _, t in ipairs(Driver.ART_PASSES) do
            C_Timer.After(t, function()
                Events.Coalesce("adcd_feeditems", FeedAllItems)
                KBRefresh()
            end)
        end
    end)
    local function Relearn()
        -- Charges can change with talents or spec. A charge spell has
        -- maxCharges > 1: single-charge spells return a charges table too.
        for _, a in pairs(attached) do
            local sid = EffOf(a)
            local info = LearnCharges(a, sid)
            a.maxCharges = info and info.maxCharges or nil
            a.chargeSid, a.chg = sid, nil
            a.standSid = nil
        end
        -- the feed re-resolves each spell and moves its range check with it
        Events.Coalesce("adcd_feedall", FeedAll)
    end
    Events.On("SPELLS_CHANGED", "adcd", Relearn)
    for _, e in ipairs(Driver.TALENT_EVENTS) do
        if EventValid(e) then Events.On(e, "adcd", Relearn) end
    end
    Events.On("UPDATE_BINDINGS", "adcd_kb", function()
        kbDirty = true
        KBAll()
    end)
    Events.On("ACTIONBAR_SLOT_CHANGED", "adcd_kb", KBRefresh)
    -- Paging and stance swaps change slots without a slot event for each, an
    -- edited macro or a swapped trinket changes what a button uses. The events
    -- are probed, since Forever throws on registering one it lacks.
    for _, e in ipairs({ "ACTIONBAR_PAGE_CHANGED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS", "PLAYER_EQUIPMENT_CHANGED" }) do
        if (not (C_EventUtils and C_EventUtils.IsEventValid))
            or C_EventUtils.IsEventValid(e) then
            kbExtraEvents[#kbExtraEvents + 1] = e
            Events.On(e, "adcd_kb", KBRefresh)
        end
    end
    -- Proc overlays. The payload can be the override or another rank, so it
    -- goes through the one matcher with the last effective id.
    -- A spell that turned with the proc is fed first, so the event meets
    -- the spell it names.
    Events.On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "adcd", function(_, spellID)
        for _, a in pairs(attached) do
            local d = a.rec.driver
            if d and Store.HasSpellAlts(d) then
                if Driver.NoteProc(a, spellID, true) then Factory.SetProcGlow(a.frame, a.rec, true) end
            elseif d then
                Driver.FollowTurn(a)
                if Store.SpellMatch(d.spellID, spellID, a.effSid) then
                    a.procSid = spellID
                    Factory.SetProcGlow(a.frame, a.rec, true)
                end
            end
        end
    end)
    Events.On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "adcd", function(_, spellID)
        for _, a in pairs(attached) do
            local d = a.rec.driver
            if d and Store.HasSpellAlts(d) then
                local off = Driver.NoteProc(a, spellID, false)
                if Driver.PruneProcs(a) or off then Factory.SetProcGlow(a.frame, a.rec, false) end
            elseif d then
                Driver.FollowTurn(a)
                if Store.SpellMatch(d.spellID, spellID, a.effSid)
                    or (a.frame and a.frame._adProcLit and Driver.ProcGone(a)) then
                    a.procSid = nil
                    Factory.SetProcGlow(a.frame, a.rec, false)
                end
            end
        end
    end)
    -- An override comes and goes with no cooldown event (a proc's form):
    -- the icons it turned follow the next frame, not at the next GCD.
    if EventValid("SPELL_UPDATE_ICON") then
        Events.On("SPELL_UPDATE_ICON", "adcd", function()
            Events.Coalesce("adcd_turns", function()
                for _, a in pairs(attached) do Driver.FollowTurn(a) end
            end)
        end)
    end
end

-- Feeds an icon whose spell now resolves to another (its override came or went).
function Driver.FollowTurn(a)
    local d = a.rec.driver
    if not d or a.effSid == nil or Store.HasSpellAlts(d) then return end
    local live = Store.RecordSpellID(d) or d.spellID
    if live ~= a.effSid then Feed(a) end -- raw-id: the resolve now against the feed's, both RecordSpellID's
end

local function MaybeReleaseEvents()
    if not registered or next(attached) or next(attachedItems)
        or next(attachedTotems) then return end
    registered = false
    Events.Off("PLAYER_TOTEM_UPDATE", "adcd_totem")
    Events.Off("SPELL_UPDATE_COOLDOWN", "adcd")
    Events.Off("SPELL_UPDATE_CHARGES", "adcd")
    Events.Off("UNIT_SPELLCAST_SUCCEEDED", "adcd")
    Events.Off("BAG_UPDATE_COOLDOWN", "adcd")
    Events.Off("PLAYER_REGEN_ENABLED", "adcd_held")
    Events.Off("BAG_UPDATE_DELAYED", "adcd")
    Events.Off("ITEM_COUNT_CHANGED", "adcd")
    Events.Off("BAG_UPDATE", "adcd")
    Events.Off("UNIT_INVENTORY_CHANGED", "adcd_ammo")
    Events.Off("SPELL_UPDATE_USABLE", "adcd")
    Events.Off("PLAYER_TARGET_CHANGED", "adcd_usab")
    Events.Off("PLAYER_REGEN_DISABLED", "adcd_usab")
    if rangeTicker then
        rangeTicker:Cancel()
        rangeTicker = nil
    end
    if NS.DriverRange then NS.DriverRange.OnSpellRange("adcd", nil) end
    Events.Off("PLAYER_EQUIPMENT_CHANGED", "adcd_items")
    Events.Off("PLAYER_LEVEL_UP", "adcd_items")
    Events.Off("GET_ITEM_INFO_RECEIVED", "adcd_items")
    for _, e in ipairs(Driver.ITEM_USAB_EVENTS) do Events.Off(e, "adcd_itemusab") end
    Events.Off("PLAYER_ENTERING_WORLD", "adcd")
    Events.Off("SPELLS_CHANGED", "adcd")
    for _, e in ipairs(Driver.TALENT_EVENTS) do Events.Off(e, "adcd") end
    Events.Off("UPDATE_BINDINGS", "adcd_kb")
    Events.Off("ACTIONBAR_SLOT_CHANGED", "adcd_kb")
    for _, e in ipairs(kbExtraEvents) do Events.Off(e, "adcd_kb") end
    wipe(kbExtraEvents)
    Events.Off("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "adcd")
    Events.Off("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "adcd")
    Events.Off("SPELL_UPDATE_ICON", "adcd")
end

function Driver.Attach(rec, f)
    if rec.kind ~= "spell" then
        if rec.kind == "aura" and NS.DriverAura then
            -- aura icons ride the engine-owned AuraContainer backend
            NS.DriverAura.Attach(rec, f)
            if NS.AuraSounds then NS.AuraSounds.Attach(rec) end
            -- its totem first, when it shows one (Drivers\AD_DriverPhase.lua)
            if NS.DriverPhase then NS.DriverPhase.Attach(rec, f) end
        elseif rec.kind == "trinket" or rec.kind == "item" or rec.kind == "ammo" then
            local ai = attachedItems[rec.id]
            if not ai then
                ai = {}
                attachedItems[rec.id] = ai
            end
            ai.rec, ai.frame = rec, f
            EnsureEvents()
            FeedItem(ai, "attach")
            ApplyKeybind(ai)
            -- what shows over an item's or a trinket's cooldown, as on a spell icon
            if rec.kind ~= "ammo" then
                if NS.DriverAura and NS.DriverAura.AttachOverlay then NS.DriverAura.AttachOverlay(rec, f) end
                if NS.AuraSounds then NS.AuraSounds.Attach(rec) end
                if NS.DriverPhase then NS.DriverPhase.Attach(rec, f) end
            end
        elseif rec.kind == "totem" then
            local at = attachedTotems[rec.id]
            if not at then
                local shadow = totemShadowCache[rec.id]
                if not shadow then
                    shadow = MakeShadow()
                    totemShadowCache[rec.id] = shadow
                end
                at = { shadow = shadow }
                attachedTotems[rec.id] = at
            end
            at.rec, at.frame = rec, f
            EnsureEvents()
            -- the slot pairing reads every slot first
            if NS.DriverTotem then NS.DriverTotem.Attach(rec) end
            if NS.TotemRange then NS.TotemRange.Attach(rec, f) end
            -- a click or a key that drops the totem bar's pick
            if NS.TotemButton then NS.TotemButton.Attach(rec, f) end
            -- a Totems at a count look gets its stage before the first feed
            if NS.DriverAura and NS.DriverAura.SyncCountGate then NS.DriverAura.SyncCountGate(rec, f) end
            FeedTotem(at)
            ApplyKeybind(at)
        elseif rec.kind == "enchant" and NS.DriverEnchant then
            NS.DriverEnchant.Attach(rec, f)
        elseif rec.kind == "timer" and NS.DriverCustom then
            -- a Custom Icon: its rules feed it (Drivers\AD_DriverCustom.lua),
            -- its "Aura on this icon" the engine's button over it, as a spell's
            NS.DriverCustom.Attach(rec, f)
            if NS.DriverAura and NS.DriverAura.AttachOverlay then NS.DriverAura.AttachOverlay(rec, f) end
            if NS.AuraSounds then NS.AuraSounds.Attach(rec) end
        elseif rec.kind == "special" and NS.SpecialIcon then
            -- a Special Aura: its tracker feeds it (Core\AD_SpecialIcon.lua)
            NS.SpecialIcon.Attach(rec, f)
        elseif rec.kind == "groupbuff" and NS.DriverGroupBuff then
            -- a Group Buff: who in the group has it (Drivers\AD_DriverGroupBuff.lua)
            NS.DriverGroupBuff.Attach(rec, f)
        elseif rec.kind == "stance" and NS.DriverStance then
            -- a Stance icon: the stance bar (Drivers\AD_DriverStance.lua)
            NS.DriverStance.Attach(rec, f)
        else
            Factory.SetState(f, rec, false)
        end
        -- its triggers on an aura, over the look its driver set up
        if NS.GlowOrder then NS.GlowOrder.Attach(rec, f) end
        if NS.ExtAuraTrig then NS.ExtAuraTrig.Attach(rec, f) end
        return
    end
    local a = attached[rec.id]
    if not a then
        local cache = shadowCache[rec.id]
        if not cache then
            cache = { sCD = MakeShadow(), sCharge = MakeShadow() }
            shadowCache[rec.id] = cache
        end
        a = { rec = rec, frame = f, sCD = cache.sCD, sCharge = cache.sCharge }
        attached[rec.id] = a
        -- State flips ride the shadows' OnShow/OnHide, which fire because the
        -- shadows are shown under UIParent: a hidden parent freezes IsShown and
        -- swallows both. OnCooldownDone backs up the expiry.
        local function bump() QueueState(a) end
        local function ended() QueueFeed(a) end
        Driver.ShadowScripts(a.sCD, { OnShow = bump, OnHide = ended, OnCooldownDone = ended })
        Driver.ShadowScripts(a.sCharge, { OnCooldownDone = function()
            local live = attached[rec.id]
            if not live then return end
            -- a charge came back
            local cap = PlainCap(live)
            if live.chg and cap then live.chg = math.min(live.chg + 1, cap) end
            Feed(live)   -- next charge re-feeds or lands full
        end })
    else
        a.rec, a.frame = rec, f
    end
    -- a (re)attach re-reads the settings and paints the usability in full;
    -- the feed re-reads the charges from the current rank or override
    a.cfgGen = nil
    a.chargeSid, a.chg = nil, nil
    a.standSid = nil
    local sid = EffOf(a)
    local info = LearnCharges(a, sid)
    a.maxCharges = info and info.maxCharges or nil
    EnsureEvents()
    Feed(a)
    FeedUsability(a)
    ApplyAmmoText(a)
    -- Aura on this icon: the aura driver lays its engine button over the holder
    -- while the option is on, and parks it when off.
    if NS.DriverAura and NS.DriverAura.AttachOverlay then
        NS.DriverAura.AttachOverlay(rec, f)
    end
    -- the aura's sounds, played by the game (Drivers\AD_AuraSounds.lua)
    if NS.AuraSounds then NS.AuraSounds.Attach(rec) end
    -- its totem or a set duration instead: our own button (Drivers\AD_DriverPhase.lua)
    if NS.DriverPhase then NS.DriverPhase.Attach(rec, f) end
    -- its triggers on an aura, over the look its driver set up
    if NS.GlowOrder then NS.GlowOrder.Attach(rec, f) end
    if NS.ExtAuraTrig then NS.ExtAuraTrig.Attach(rec, f) end
end

function Driver.Detach(id)
    -- Every kind is released here. The aura driver parks its slots: engine
    -- slots cannot be destroyed. An aura trigger's lanes park first: their
    -- erasers must be off before the stage gives its picture back.
    if NS.GlowOrder then NS.GlowOrder.Detach(id) end
    if NS.ExtAuraTrig then NS.ExtAuraTrig.Detach(id) end
    if NS.DriverAura then NS.DriverAura.Detach(id) end
    if NS.DriverPhase then NS.DriverPhase.Detach(id) end
    if NS.AuraSounds then NS.AuraSounds.Detach(id) end
    attachedItems[id] = nil
    local at = attachedTotems[id]
    if at and NS.DriverTotem then NS.DriverTotem.Detach(id, at.frame) end
    if NS.TotemRange then NS.TotemRange.Detach(id) end
    if NS.TotemButton then NS.TotemButton.Detach(id) end
    attachedTotems[id] = nil
    if NS.DriverEnchant then NS.DriverEnchant.Detach(id) end
    if NS.DriverCustom then NS.DriverCustom.Detach(id) end
    if NS.SpecialIcon then NS.SpecialIcon.Detach(id) end
    if NS.DriverGroupBuff then NS.DriverGroupBuff.Detach(id) end
    if NS.DriverStance then NS.DriverStance.Detach(id) end
    local a = attached[id]
    if a then
        SetRangeWant(a, nil)
        if a.frame then
            a.frame._adEffSid = nil
            a.frame._adUsabSig = nil
            a.frame._adStateSig = nil
        end
        Driver.ShadowScripts(a.sCD, nil)
        Driver.ShadowScripts(a.sCharge, nil)
        Driver.ClearShadow(a.sCD)
        Driver.ClearShadow(a.sCharge)
        attached[id] = nil
    end
    MaybeReleaseEvents()
end

function Driver.Refeed(id)
    local a = attached[id]
    if a then Feed(a) end
    local ai = attachedItems[id]
    if ai then FeedItem(ai, "refeed") end
    local at = attachedTotems[id]
    if at then FeedTotem(at) end
    if NS.DriverEnchant then NS.DriverEnchant.Refeed(id) end
    if NS.DriverCustom then NS.DriverCustom.Refeed(id) end
    if NS.SpecialIcon then NS.SpecialIcon.Refeed(id) end
    if NS.DriverGroupBuff then NS.DriverGroupBuff.Refeed(id) end
    if NS.DriverStance then NS.DriverStance.Refeed(id) end
end

-- /adstate's spell line: what this driver last decided, next to the game's reads now.
function Driver.StateLine(id)
    local a = attached[id]
    if not a then return nil end
    local function P(v)
        if issecretvalue and issecretvalue(v) then return "secret" end
        return tostring(v)
    end
    local sid = a.effSid
    local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    local cd = sid and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid)
    local usable = sid and C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(sid)
    return ("  diag spell %s: charges %s (max %s) | game: max %s, now %s | cooldown shown %s, recharge shown %s | onGCD %s, enabled %s, usable %s"):format(
        P(sid), P(a.isCharge), P(a.maxCharges), P(info and info.maxCharges), P(info and info.currentCharges),
        P(Driver.Shown(a.sCD)), P(Driver.Shown(a.sCharge)), P(cd and cd.isOnGCD), P(cd and cd.isEnabled), P(usable))
end

-- /arcauras why (UI\AD_WhyReport.lua words it): what this driver holds for an
-- icon, the game's reads now next to what it wrote, its last updates newest first.
function Driver.Report(id)
    local a, which = attached[id], "spell"
    if not a then a, which = attachedItems[id], "item" end
    if not a then a, which = attachedTotems[id], "totem" end
    local r = { events = registered, which = a and which or nil }
    if not a then return r end
    local f = NS.Factory and NS.Factory.frames[id]
    r.frameMatch = f ~= nil and a.frame == f
    if which == "item" and a.rec.kind == "item" then
        local iid = Driver.liveItems[id] or (a.rec.driver and a.rec.driver.itemID)
        local F = C_Item and C_Item.GetItemCount
        r.itemID, r.wrote = iid, a.cnt
        if F and iid then r.count, r.countUses = F(iid), F(iid, false, true) end
    elseif which == "spell" then
        r.stateLine = Driver.StateLine(id)
        -- an icon with more spells shows the one cast last
        if Store.HasSpellAlts(a.rec.driver) then
            r.shownSpell, r.spellCount = Store.ShownSpell(a.rec.driver), #Store.SpellChoices(a.rec.driver)
        end
    end
    r.log = {}
    local now, n = GetTime(), a.logT and #a.logT or 0
    for k = 0, n - 1 do
        local i = ((a.logI or 1) - 1 - k) % Driver.LOG_N + 1
        if a.logT[i] then r.log[#r.log + 1] = { now - a.logT[i], a.logW[i], a.logC[i] } end
    end
    return r
end

-- A spell icon whose spell has charges (its current rank or override once
-- fed): the options offer the Recharging look only there.
function Driver.IsCharge(rec)
    if not (rec and rec.kind == "spell") then return false end
    -- the settings search's charge-spell stand-in (never a saved record)
    if rec.standInCharge == true then return true end
    local a = attached[rec.id]
    if a and a.chargeSid then return a.isCharge == true end
    local sid = Store.RecordSpellID(rec.driver)
    local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    return (info and (info.maxCharges or 0) > 1) == true
end

-- A spell icon's charge cap (maxCharges never reads secret), or nil: the
-- charges state's bar range (DriverAura.ChargesState).
function Driver.ChargeMax(rec)
    if not (rec and rec.kind == "spell") then return nil end
    local a = attached[rec.id]
    local mx
    if a and a.chargeSid then
        mx = a.maxCharges
    else
        local sid = Store.RecordSpellID(rec.driver)
        local info = sid and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
        mx = info and info.maxCharges
    end
    if type(mx) ~= "number" or (issecretvalue and issecretvalue(mx)) then return nil end
    return mx
end

-- Spell watches: Ready / Recharging / On cooldown of any spell, for things
-- that are not icons (a bar glow naming a spell). One watch per spell and rank
-- mode, shared by every owner naming it: two shadows fed by the icon feed's
-- rules (ignoreGCD plus isOnGCD, isEnabled false is ready, the wand's lock, one
-- re-feed at the GCD's end). Events only while a watch exists; nothing runs
-- between them. A spell the player does not know has no state.
local watches = {}        -- [key] = w
local watchOf = {}        -- [owner] = key
local watchShadows = {}   -- [key] = { sCD, sCharge }: frames outlive a dropped watch
local watchArmed = false
local watchCast
Driver.spellWatches = watches

local WatchFeed   -- forward: the GCD-end timer and the charge expiry call it

local function WatchKey(sid, follow, noOv) return sid .. (follow and "r" or "x") .. (noOv and "o" or "") end

-- Follow my rank exists only where ranks do.
local function WatchFollow(follow) return follow ~= false and NS.IsForever == true end

-- Owners hear only a real change of what SpellState answers.
local function WatchPush(w)
    local m = Driver.Shown(w.sCD)
    local c = (w.isCharge == true and Driver.Shown(w.sCharge)) or false
    local kn = w.known ~= false
    if w.m == m and w.c == c and w.kn == kn then return end
    w.m, w.c, w.kn = m, c, kn
    for _, fn in pairs(w.subs) do fn() end
end

-- the rank you know (Follow my rank), then its override: the icons' resolve
local function WatchResolve(w)
    return Store.TrackedSpellID(w.sid, w.follow, w.noOv == true) or w.sid
end

-- maxCharges is never secret on either client
local function ChargesOf(sid)
    local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    local mx = info and info.maxCharges
    if issecretvalue and issecretvalue(mx) then return false end
    return type(mx) == "number" and mx > 1
end

-- any rank counts on ranked realms unless pinned to this one; a replacement
-- form counts through its base; an unreadable answer never hides a state
local function WatchKnown(w)
    w.known = Store.KnowsSpell(w.sid, NS.IsForever == true and not w.follow) ~= false
end

local function WatchPostGCD(w)
    if w.postGCD then return end
    w.postGCD = true
    C_Timer.After(PostGCDDelay(), function()
        w.postGCD = nil
        if watches[w.key] == w then WatchFeed(w) end
    end)
end

WatchFeed = function(w)
    if not C_Spell.GetSpellCooldownDuration then return end
    if not w.known then
        Driver.ClearShadow(w.sCD)
        Driver.ClearShadow(w.sCharge)
        WatchPush(w)
        return
    end
    local sid = WatchResolve(w)
    w.eff = sid
    if w.chargeSid ~= sid then
        w.chargeSid = sid
        LearnCharges(w, sid)
    end
    local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(sid)
    local onGcd = info and info.isOnGCD
    if issecretvalue and issecretvalue(onGcd) then onGcd = nil end
    onGcd = onGcd == true
    local en = info and info.isEnabled
    if issecretvalue and issecretvalue(en) then en = nil end
    -- the wand's lock is the GCD; a cooldown already running keeps its snapshot
    local wandLock = Driver.WandLocked() and not Driver.IsWandShot(sid)
    local hold = wandLock and w.m == true and Driver.Shown(w.sCD)
    local wandGCD = wandLock and not hold
    if wandGCD then onGcd = true end
    if not hold then
        local main = C_Spell.GetSpellCooldownDuration(sid, true)
        Driver.FeedShadow(w.sCD, (main and not onGcd and en ~= false) and main or nil, sid, "main")
    end
    local chDur = w.isCharge and C_Spell.GetSpellChargeDuration and C_Spell.GetSpellChargeDuration(sid, true)
    Driver.FeedShadow(w.sCharge, chDur or nil, sid, "charge")
    -- the filtered read stands; the GCD's end re-reads what started under it
    if onGcd and not wandGCD then WatchPostGCD(w) end
    WatchPush(w)
end

local function WatchFeedAll()
    for _, w in pairs(watches) do WatchFeed(w) end
end

local function WatchFeedCharges()
    for _, w in pairs(watches) do
        if w.hasCharges then WatchFeed(w) end
    end
end

-- a wand shot's own update carries only its lock
local function WatchFeedWand()
    for _, w in pairs(watches) do
        if Driver.IsWandShot(w.eff or w.sid) then WatchFeed(w) end
    end
end

-- talents and ranks: charges, the rank known and the override read again
local function WatchRelearn()
    for _, w in pairs(watches) do
        w.chargeSid = nil
        WatchKnown(w)
    end
    WatchFeedAll()
end

-- a cast lands its cooldown before SPELL_UPDATE_COOLDOWN inside a charge's
-- GCD: the watches on that spell read now
local function WatchOnCast(spellID)
    Driver.NoteCast(spellID)
    if issecretvalue and issecretvalue(spellID) then return end
    for _, w in pairs(watches) do
        if Store.SpellMatch(w.sid, spellID, w.eff) then WatchFeed(w) end
    end
end

local function ArmWatches(on)
    if on == watchArmed then return end
    watchArmed = on
    if not on then
        Events.Off("SPELL_UPDATE_COOLDOWN", "adcd_watch")
        Events.Off("SPELL_UPDATE_CHARGES", "adcd_watch")
        Events.Off("SPELLS_CHANGED", "adcd_watch")
        for _, e in ipairs(Driver.TALENT_EVENTS) do Events.Off(e, "adcd_watch") end
        Events.Off("PLAYER_ENTERING_WORLD", "adcd_watch")
        if watchCast then watchCast:UnregisterAllEvents() end
        return
    end
    Events.On("SPELL_UPDATE_COOLDOWN", "adcd_watch", function(_, spellID, baseSpellID)
        if Driver.IsWandShot(spellID) or Driver.IsWandShot(baseSpellID) then
            Events.Coalesce("adcd_watch_wand", WatchFeedWand)
            return
        end
        Events.Coalesce("adcd_watch_feed", WatchFeedAll)
    end)
    Events.On("SPELL_UPDATE_CHARGES", "adcd_watch", function()
        Events.Coalesce("adcd_watch_charges", WatchFeedCharges)
    end)
    local function Learn() Events.Coalesce("adcd_watch_learn", WatchRelearn) end
    Events.On("SPELLS_CHANGED", "adcd_watch", Learn)
    for _, e in ipairs(Driver.TALENT_EVENTS) do
        if EventValid(e) then Events.On(e, "adcd_watch", Learn) end
    end
    Events.On("PLAYER_ENTERING_WORLD", "adcd_watch", function()
        Events.Coalesce("adcd_watch_feed", WatchFeedAll)
    end)
    -- its own frame, the player's casts only
    if not watchCast then
        watchCast = CreateFrame("Frame")
        watchCast:SetScript("OnEvent", function(_, _, _, _, spellID) WatchOnCast(spellID) end)
    end
    watchCast:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
end

local function NewWatch(key, sid, follow, noOv)
    local sh = watchShadows[key]
    if not sh then
        sh = { sCD = MakeShadow(), sCharge = MakeShadow() }
        watchShadows[key] = sh
    end
    local w = { key = key, sid = sid, follow = follow, noOv = noOv, sCD = sh.sCD, sCharge = sh.sCharge, subs = {}, n = 0,
        pushKey = "adcd_wpush_" .. key, feedKey = "adcd_wfeed_" .. key }
    w.pushFn = function() if watches[key] == w then WatchPush(w) end end
    w.feedFn = function() if watches[key] == w then WatchFeed(w) end end
    -- shown under UIParent, so OnShow / OnHide fire; OnCooldownDone backs up the expiry
    local function bump() Events.Coalesce(w.pushKey, w.pushFn) end
    Driver.ShadowScripts(w.sCD, { OnShow = bump, OnHide = bump, OnCooldownDone = bump })
    -- the next charge re-reads, or the spell lands full
    Driver.ShadowScripts(w.sCharge, { OnCooldownDone = function() Events.Coalesce(w.feedKey, w.feedFn) end })
    watches[key] = w
    WatchKnown(w)
    WatchFeed(w)
    return w
end

local function DropWatch(w)
    watches[w.key] = nil
    Driver.ShadowScripts(w.sCD, nil)
    Driver.ShadowScripts(w.sCharge, nil)
    Driver.ClearShadow(w.sCD)
    Driver.ClearShadow(w.sCharge)
end

-- owner: the caller's own key; fn() runs on every change of its state.
-- follow: Follow my rank (ranked realms; nil = on); noOverride: the owner's
-- Ignore override. A new spell moves the owner.
function Driver.WatchSpell(owner, sid, follow, fn, noOverride)
    sid = tonumber(sid)
    if not sid or sid <= 0 then
        Driver.UnwatchSpell(owner)
        return nil
    end
    sid = math.floor(sid)
    follow = WatchFollow(follow)
    noOverride = noOverride == true
    local key = WatchKey(sid, follow, noOverride)
    local old = watchOf[owner]
    local w = watches[key]
    if old ~= key then
        if not w then w = NewWatch(key, sid, follow, noOverride) end
        w.n = w.n + 1
        watchOf[owner] = key
        -- the new one first, so the events never drop in between
        local ow = old and watches[old]
        if ow then
            ow.subs[owner] = nil
            ow.n = ow.n - 1
            if ow.n <= 0 then DropWatch(ow) end
        end
    end
    w.subs[owner] = fn
    ArmWatches(true)
    return w
end

function Driver.UnwatchSpell(owner)
    local key = watchOf[owner]
    if not key then return end
    watchOf[owner] = nil
    local w = watches[key]
    if w then
        w.subs[owner] = nil
        w.n = w.n - 1
        if w.n <= 0 then DropWatch(w) end
    end
    if next(watches) == nil then ArmWatches(false) end
end

-- ready, recharging, on cooldown: ready = every charge back (a plain spell
-- off cooldown); recharging = a charge used, not all; on cooldown = none
-- left. All false while unknown, unwatched or not yet read.
function Driver.SpellState(owner)
    local key = watchOf[owner]
    local w = key and watches[key]
    if not (w and w.kn and w.m ~= nil) then return false, false, false end
    local m, c = w.m, w.c
    return not m and not c, c and not m, m
end

-- Our own count of a spell icon's charges (a cast takes one, a recharge's end
-- gives one back, full while none recharges), or nil while not known: where
-- the game's count is secret and may not reach a bar, the looks follow this.
function Driver.PlainCharges(id)
    local a = id and attached[id]
    if not (a and a.isCharge) then return nil end
    local n = a.chg
    if type(n) ~= "number" or (issecretvalue and issecretvalue(n)) then return nil end
    return n
end

-- Whether a spell (its rank and override as a watch would read it) has charges.
function Driver.SpellCharges(sid, follow, noOverride)
    sid = tonumber(sid)
    if not sid or sid <= 0 then return false end
    sid = math.floor(sid)
    follow = WatchFollow(follow)
    noOverride = noOverride == true
    local w = watches[WatchKey(sid, follow, noOverride)]
    if w and w.chargeSid then return w.isCharge == true end
    return ChargesOf(WatchResolve({ sid = sid, follow = follow, noOv = noOverride }))
end
