-- Load conditions and visibility fades for every record type, kept on rec.c.
-- A record failing "who" (Store.IsLoaded) is released; one failing "when" goes
-- inert: invisible, no mouse or sounds, out of its dynamic cell, frames kept.
-- While the options panel is open, everything shows active and fully visible.

local ADDON, NS = ...
local C_Timer = NS.Perf and NS.Perf.Timers("Conditions") or C_Timer   -- /arcperf times what they run
local CreateFrame = NS.Perf and NS.Perf.Frames("Conditions") or function(...) return CreateFrame(...) end   -- /arcperf counts each file's frames and its sweep skips those on the game's aura buttons
local Store = NS.Store
local Events = NS.Events

local Conditions = {}
NS.Conditions = Conditions

local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- World reads

-- Last plain answer per guarded read: a restricted moment returns a secret,
-- and a condition must not flip on a value it can't read.
local lastPlain = {}
local function Plain(key, v)
    if IsSecret(v) then return lastPlain[key] == true end
    local b = v and true or false
    lastPlain[key] = b
    return b
end

-- Combat and encounter state are flags set by their own, always armed events.
-- InCombatLockdown still reads false while PLAYER_REGEN_DISABLED is delivered.
local inCombat = false
local encounterActive = false
-- a ready check under way; the number tells a late fallback timer it is stale
local readyCheck, readyCheckNo = false, 0
-- worn pieces per item set, counted once per pass
local setMemo = {}

-- The stance bar's spell ID names the form, one table per game version:
-- Forever's classic IDs or retail's. GetShapeshiftFormID is the druid fallback.
-- Retail forms with no condition row yet (stealth, shadowdance, ghostwolf, the
-- paladin auras) read as their own name, never as "other".
local FORM_BY_SPELL
if NS.IsForever == true then
    FORM_BY_SPELL = {
        [768] = "cat", [5487] = "bear", [9634] = "bear", [24858] = "moonkin",
        [783] = "travel", [1066] = "travel", [33943] = "travel", [40120] = "travel",
        [33891] = "tree",
        [2457] = "battle", [71] = "defensive", [2458] = "berserker",
        [15473] = "shadowform",
    }
else
    -- Treant Form is a cosmetic look with every caster spell open, so it reads as
    -- caster form; a warrior spec's two stances are the same three IDs.
    FORM_BY_SPELL = {
        [768] = "cat", [5487] = "bear", [24858] = "moonkin", [197625] = "moonkin",
        [783] = "travel", [276012] = "travel", [165962] = "travel", [276029] = "travel",
        [210053] = "travel", [33891] = "tree", [114282] = "none",
        [386164] = "battle", [386208] = "defensive", [386196] = "berserker",
        -- Voidform takes Shadowform's place on the bar and is one
        [232698] = "shadowform", [194249] = "shadowform",
        [1784] = "stealth", [115191] = "stealth", [158188] = "stealth",
        [185313] = "shadowdance", [185422] = "shadowdance",
        [2645] = "ghostwolf", [317706] = "ghostwolf",
        [465] = "devotion", [183435] = "retribution", [317920] = "concentration",
        [32223] = "crusader",
    }
end
-- Form 36 is Treant Form, the cosmetic look, so it is not Tree of Life here.
local FORM_BY_ID = {
    [1] = "cat", [5] = "bear", [8] = "bear", [31] = "moonkin", [35] = "moonkin",
    [3] = "travel", [4] = "travel", [27] = "travel", [29] = "travel",
    [2] = "tree",
}
Conditions.FORM_BY_SPELL, Conditions.FORM_BY_ID = FORM_BY_SPELL, FORM_BY_ID
local function CurrentForm()
    local idx = GetShapeshiftForm and GetShapeshiftForm()
    if IsSecret(idx) then return "unknown" end
    if type(idx) ~= "number" or idx == 0 then return "none" end
    if GetShapeshiftFormInfo then
        local _, _, _, spellID = GetShapeshiftFormInfo(idx)
        if type(spellID) == "number" and not IsSecret(spellID) then
            local f = FORM_BY_SPELL[spellID]
            if f then return f end
        end
    end
    if GetShapeshiftFormID then
        local fid = GetShapeshiftFormID()
        if type(fid) == "number" and not IsSecret(fid) then
            local f = FORM_BY_ID[fid]
            if f then return f end
        end
    end
    -- a retail priest's bar holds one form, whatever spell stands for it
    if NS.IsForever ~= true and UnitClass and select(2, UnitClass("player")) == "PRIEST" then return "shadowform" end
    return "other"
end

local memo = {}
local formMemo

local function Form()
    if not formMemo then formMemo = CurrentForm() end
    return formMemo
end

local function InstanceType()
    if not IsInInstance then return "none" end
    local inside, kind = IsInInstance()
    if IsSecret(inside) or IsSecret(kind) then return lastPlain.instanceType or "none" end
    if not inside then kind = "none" end
    lastPlain.instanceType = kind or "none"
    return lastPlain.instanceType
end

local function GroupKind()
    local raid = IsInRaid and IsInRaid()
    local grp = IsInGroup and IsInGroup()
    if IsSecret(raid) or IsSecret(grp) then return lastPlain.groupKind or "solo" end
    local g = raid and "raid" or (grp and "party" or "solo")
    lastPlain.groupKind = g
    return g
end

-- Another member of your party or raid has this class. A member's class
-- reads secret while the game restricts unit identity; the last plain answer
-- holds until it reads again (a roster rarely changes in a fight).
local function ClassInGroup(tag)
    local key = "class" .. tag
    local kind = GroupKind()
    if kind == "solo" then
        lastPlain[key] = false
        return false
    end
    local units = {}
    if kind == "raid" then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        if IsSecret(n) then return lastPlain[key] == true end
        for i = 1, math.min(40, n) do units[i] = "raid" .. i end
    else
        for i = 1, 4 do units[i] = "party" .. i end
    end
    local found = 0
    for _, u in ipairs(units) do
        local _, c = UnitClass(u)
        if IsSecret(c) then return lastPlain[key] == true end
        if c == tag then found = found + 1 end
    end
    -- a raid lists you among its members
    if kind == "raid" then
        local _, mine = UnitClass("player")
        if IsSecret(mine) then return lastPlain[key] == true end
        if mine == tag then found = found - 1 end
    end
    lastPlain[key] = found > 0
    return found > 0
end

-- SecretWhenUnitSpellCastRestricted: the returns are only nil-tested, which a
-- secret allows (the first return is a string, not a boolean).
local function Casting()
    local n = UnitCastingInfo and UnitCastingInfo("player")
    if n then return true end
    n = UnitChannelInfo and UnitChannelInfo("player")
    if n then return true end
    return false
end

local function Flying()
    if C_PlayerInfo and C_PlayerInfo.GetGlidingInfo then
        local gliding = C_PlayerInfo.GetGlidingInfo()
        if not IsSecret(gliding) and gliding == true then return true end
    end
    return Plain("flying", IsFlying and IsFlying())
end

-- On a skyriding mount, on the ground too: the game's own "can glide" flag,
-- plain, with an event of its own.
local function Skyriding()
    if not (C_PlayerInfo and C_PlayerInfo.GetGlidingInfo) then return false end
    local _, canGlide = C_PlayerInfo.GetGlidingInfo()
    return Plain("skyriding", canGlide)
end

local function InVehicle()
    return Plain("vehicle", UnitInVehicle and UnitInVehicle("player"))
        or Plain("vehicleUI", UnitHasVehicleUI and UnitHasVehicleUI("player"))
        or Plain("taxi", UnitOnTaxi and UnitOnTaxi("player"))
end

local function Dead()
    return Plain("dead", UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end

local function HasTarget()
    return Plain("hasTarget", UnitExists and UnitExists("target"))
end
-- Pet happiness: 1 unhappy, 2 content, 3 happy; nil with no hunter pet out. It
-- has no secrecy annotation; a secret read keeps the last real answer.
local lastMood
function Conditions.PetMood()
    local h = C_PetInfo and C_PetInfo.GetPetHappiness and C_PetInfo.GetPetHappiness()
    if IsSecret(h) then return lastMood end
    lastMood = type(h) == "number" and h or nil
    return lastMood
end
-- At or below the Settings line; an empty slot is out of stock, not low.
local function AmmoLow()
    local F = NS.Factory
    local n = F and F.AmmoCount and F.AmmoCount()
    return n ~= nil and n <= (Store.GetSetting("ammoLowAt") or Conditions.AMMO_LOW_AT)
end
Conditions.AMMO_LOW_AT = 400

-- UnitIsDead has no secrecy annotation; Plain keeps the last real answer anyway.
local function HasPet()
    return Plain("hasPet", UnitExists and UnitExists("pet"))
end

local function PetDead()
    return HasPet() and Plain("petDead", UnitIsDead and UnitIsDead("pet"))
end

-- The pet bar's stance buttons carry tokens; the lit one is the stance.
Conditions.PET_SLOTS = 10
local function PetPassive()
    if not GetPetActionInfo then return false end
    for i = 1, Conditions.PET_SLOTS do
        local name, _, isToken, isActive = GetPetActionInfo(i)
        if IsSecret(name) or IsSecret(isToken) or IsSecret(isActive) then
            return lastPlain.petPassive == true
        end
        if isToken and name == "PET_MODE_PASSIVE" then
            lastPlain.petPassive = isActive and true or false
            return lastPlain.petPassive
        end
    end
    lastPlain.petPassive = false
    return false
end

-- An idle pet: out and alive with nothing targeted.
local function PetIdle()
    if not HasPet() or PetDead() then return false end
    return not Plain("petTarget", UnitExists and UnitExists("pettarget"))
end

-- Melee Attack swinging, an auto-repeat shot (Auto Shot, a wand's Shoot)
-- repeating: the toggle driver's state, kept from plain events.
local function Swinging()
    local DT = NS.DriverToggle
    return DT ~= nil and DT.Swinging() == true
end

local function Shooting()
    local DT = NS.DriverToggle
    return DT ~= nil and DT.Shooting() == true
end

-- A living target you can attack, with neither going. UnitCanAttack and
-- UnitIsDead have no secrecy annotation; Plain keeps the last real answer.
local function NotAttacking()
    if Swinging() or Shooting() or not HasTarget() then return false end
    if not Plain("targetHostile", UnitCanAttack and UnitCanAttack("player", "target")) then return false end
    return not Plain("targetDead", UnitIsDead and UnitIsDead("target"))
end

-- A corpse or a ghost targeted (UnitIsDeadOrGhost has no secrecy annotation).
-- The last answer lets the target's health events queue a pass only on a flip.
local targetDeadSeen = false
function Conditions.TargetDead()
    local d = HasTarget() and Plain("targetDeadOrGhost", UnitIsDeadOrGhost and UnitIsDeadOrGhost("target")) or false
    targetDeadSeen = d
    return d
end

local function Moving()
    return Plain("moving", IsPlayerMoving and IsPlayerMoving())
end

-- Forever's Auto Shot and wands only fire while you stand still.
local function MovingShooting()
    return Shooting() and Moving()
end

-- How far the target is, from the range engine's checks: no spell reaches 8 or
-- 10 yards. Measured on Forever, plain in combat on a hostile target:
-- interact 2 is true only inside about 8 yards, item 9621 inside 10.
Conditions.NEAR = { [8] = { "interact", 2 }, [10] = { "item", 9621 } }

-- true inside, false outside, nil with no answer: no target, a friendly or dead
-- one, the check not read yet. The engine never stores a secret: a secret read
-- leaves its last plain answer.
function Conditions.Near(yd)
    local DR, chk = NS.DriverRange, Conditions.NEAR[yd]
    if not (DR and chk) then return nil end
    if chk[1] == "item" then return DR.Item(chk[2]) end
    return DR.Interact(chk[2])
end

-- a row's read; no answer holds neither way, so no target reads false for both
function Conditions.NearIs(yd, inside)
    return function() return Conditions.Near(yd) == inside end
end

-- A warlock's demon by spells only it brings to the pet spellbook, a plain
-- read: the pet's family reads secret in instances. Retail's IDs.
Conditions.DEMONS = {
    imp = { 89808, 3110 },          -- Singe Magic, Firebolt
    voidwalker = { 17767, 17735 },  -- Shadow Bulwark, Suffering
    felhunter = { 19647, 19505 },   -- Spell Lock, Devour Magic
    sayaad = { 6358 },              -- Seduction
    felguard = { 89766, 30213 },    -- Axe Toss, Legion Strike
}
local function DemonIs(name)
    return function()
        local SB = C_SpellBook
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
        if not (SB and SB.IsSpellInSpellBook and bank) or not HasPet() then return false end
        for _, id in ipairs(Conditions.DEMONS[name]) do
            if Plain("demon" .. id, SB.IsSpellInSpellBook(id, bank)) then return true end
        end
        return false
    end
end

-- The game's own armor figure: any of its slots marked damaged or broken. Off
-- where the game's rules turn repairs off.
Conditions.ALERT_SLOTS = 11
-- A shield in the off hand, as the macro's [equipped:Shield] reads it. A swap
-- can come in combat; the off hand's item and its slot type read plain (an
-- unexpected secret keeps the last plain answer).
local OFF_HAND = 17
local function ShieldOn()
    local id = GetInventoryItemID and GetInventoryItemID("player", OFF_HAND)
    if IsSecret(id) then return lastPlain.shield == true end
    if not id then
        lastPlain.shield = false
        return false
    end
    local GI = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local loc = GI and select(4, GI(id))
    if IsSecret(loc) then return lastPlain.shield == true end
    return Plain("shield", loc == "INVTYPE_SHIELD")
end
Conditions.ShieldOn = ShieldOn

local function NeedsRepair()
    local GR = C_GameRules
    local rule = Enum and Enum.GameRule and Enum.GameRule.RepairArmorDisabled
    if GR and GR.IsGameRuleActive and rule then
        local off = GR.IsGameRuleActive(rule)
        if not IsSecret(off) and off == true then return false end
    end
    if not GetInventoryAlertStatus then return false end
    for i = 1, Conditions.ALERT_SLOTS do
        local st = GetInventoryAlertStatus(i)
        if IsSecret(st) then return lastPlain.repair == true end
        if type(st) == "number" and st > 0 then
            lastPlain.repair = true
            return true
        end
    end
    lastPlain.repair = false
    return false
end

-- How long a ready check may stay open when its own time left reads secret.
Conditions.READY_CHECK_MAX = 40

-- Rows of one game version key off the flavor flag, never an API probe:
-- Forever ships most retail APIs and answers nothing useful through them.
local function Retail() return NS.IsForever ~= true end
local function Forever() return NS.IsForever == true end

-- Blizzard's DifficultyUtil.ID values for the rows below.
local DIFF = { dungeonNormal = 1, dungeonHeroic = 2, keystone = 8, dungeonMythic = 23,
    dungeonTimewalk = 24, raidLFR = 17, raidNormal = 14, raidHeroic = 15, raidMythic = 16,
    raidTimewalk = 33 }

-- The instance's plain difficultyID; 0 outside one, or while it reads secret.
local function Difficulty()
    if not GetInstanceInfo then return 0 end
    local _, _, id = GetInstanceInfo()
    if IsSecret(id) then return lastPlain.difficulty or 0 end
    lastPlain.difficulty = type(id) == "number" and id or 0
    return lastPlain.difficulty
end

local function DiffIs(id)
    return function() return Difficulty() == id end
end

-- A keystone run, from the key going in to the dungeon being left; the
-- timer's own flag also covers a key already slotted in a lobby.
local function MythicPlus()
    local CM = C_ChallengeMode
    if Plain("keyActive", CM and CM.IsChallengeModeActive and CM.IsChallengeModeActive()) then
        return true
    end
    return Difficulty() == DIFF.keystone
end

-- Blizzard's own "in a delve": every lair is a delve, not every delve a lair.
local function InDelve()
    local D = C_DelvesUI
    if not (D and D.HasActiveDelve) then return false end
    if not Plain("delve", D.HasActiveDelve()) then return false end
    return not Plain("lair", D.IsInLair and D.IsInLair())
end

local function RatedPvP()
    local P = C_PvP
    if not P then return false end
    return Plain("ratedBG", P.IsRatedBattleground and P.IsRatedBattleground())
        or Plain("ratedArena", P.IsRatedArena and P.IsRatedArena())
        or Plain("ratedShuffle", P.IsRatedSoloShuffle and P.IsRatedSoloShuffle())
        or Plain("ratedSoloRBG", P.IsRatedSoloRBG and P.IsRatedSoloRBG())
end

local function WarMode()
    local P = C_PvP
    return Plain("warMode", P and P.IsWarModeActive and P.IsWarModeActive())
end

-- The assigned group role, else the spec's own: PlayerUtil's effective-role
-- rule. The player's identity is never restricted, but a secret still keeps
-- the last plain answer.
local function Role()
    local r = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")
    if IsSecret(r) then return lastPlain.role end
    if type(r) ~= "string" or r == "NONE" or r == "" then
        r = Store.CurSpecRole and Store.CurSpecRole() or nil
    end
    lastPlain.role = r
    return r
end

local function RoleIs(name)
    return function() return Role() == name end
end

local function Leader()
    return Plain("leader", UnitIsGroupLeader and UnitIsGroupLeader("player"))
end

local function Assistant()
    return Plain("assistant", UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
end

-- Your own threat on anything you fight: 3 or 2 is tanking it, 1 is about to
-- pull it. One unit's threat state is not secret (the API's own rule), but a
-- secret still keeps the last plain answer.
local function Threat()
    local s = UnitThreatSituation and UnitThreatSituation("player")
    if IsSecret(s) then return lastPlain.threat end
    s = type(s) == "number" and s or 0
    lastPlain.threat = s
    return s
end

-- Vocabulary. key: what rec.c stores (saved, so never renamed). text: follows
-- the list name ("Load when", "Fade when"). ev: the events that change it.
-- poll: no event reports it. class: only that class's panel lists it.
-- avail: the client has the system. negOnly: only the never and fade lists.
-- toggle: reads the toggle driver, which then keeps its events armed.
-- near: yards the range engine checks (Conditions.NEAR); its pulse runs a pass
-- on each change, so the row needs no events of its own.

local CAST_EV = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP" }
local TARGET_EV = { "PLAYER_TARGET_CHANGED", "UNIT_FACTION" }
local GROUP_EV = { "GROUP_ROSTER_UPDATE" }
local PLACE_EV = { "ZONE_CHANGED_NEW_AREA" }   -- plus the always-armed PLAYER_ENTERING_WORLD
local FORM_EV = { "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS" }
local DEAD_EV = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }
local VEHICLE_EV = { "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "VEHICLE_UPDATE" }
local MOOD_EV = { "UNIT_HAPPINESS", "UNIT_PET" }
local PET_HP_EV = { "UNIT_PET", "UNIT_HEALTH" }
local PET_BAR_EV = { "UNIT_PET", "PET_BAR_UPDATE", "PET_UI_UPDATE" }
local DEMON_EV = { "UNIT_PET", "PET_BAR_UPDATE", "SPELLS_CHANGED" }
local PET_TARGET_EV = { "UNIT_PET", "UNIT_HEALTH", "UNIT_TARGET" }
local ATTACK_EV = { "PLAYER_TARGET_CHANGED", "UNIT_FACTION", "PLAYER_TARGET_DIED" }
-- the target's health brings a revive while it stays targeted
local TARGET_DEAD_EV = { "PLAYER_TARGET_CHANGED", "PLAYER_TARGET_DIED", "UNIT_HEALTH" }
local MOVE_EV = { "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }
local REPAIR_EV = { "UPDATE_INVENTORY_ALERTS", "UPDATE_INVENTORY_DURABILITY" }
local AMMO_EV = { "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }
local DIFF_EV = { "PLAYER_DIFFICULTY_CHANGED", "ZONE_CHANGED_NEW_AREA" }
local KEY_EV = { "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
    "PLAYER_DIFFICULTY_CHANGED", "ZONE_CHANGED_NEW_AREA" }
local DELVE_EV = { "ACTIVE_DELVE_DATA_UPDATE", "ZONE_CHANGED_NEW_AREA" }
local PVP_EV = { "PVP_MATCH_ACTIVE", "PVP_MATCH_INACTIVE", "ZONE_CHANGED_NEW_AREA" }
local WARMODE_EV = { "WAR_MODE_STATUS_UPDATE", "PLAYER_FLAGS_CHANGED" }
local ROLE_EV = { "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "GROUP_ROSTER_UPDATE",
    "PLAYER_SPECIALIZATION_CHANGED" }
local LEADER_EV = { "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE" }
local THREAT_EV = { "UNIT_THREAT_SITUATION_UPDATE", "PLAYER_REGEN_ENABLED" }
local GEAR_EV = { "PLAYER_EQUIPMENT_CHANGED" }

local function FormIs(name)
    return function() return Form() == name end
end

-- The power you are using (a druid's form picks it; UnitPowerType is plain),
-- so a bar that follows your power can stand down for one of them.
local POWER_EV = { "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM" }
local function PowerIs(pt)
    return function()
        local p = UnitPowerType and UnitPowerType("player")
        if IsSecret(p) then return lastPlain.power == pt end
        lastPlain.power = p
        return p == pt
    end
end

local VOCAB = {
    { key = "inCombat", cat = "combat", text = "In combat",
        read = function() return inCombat end },
    { key = "outOfCombat", cat = "combat", text = "Out of combat",
        read = function() return not inCombat end },
    { key = "hasAggro", cat = "combat", text = "You have aggro", ev = THREAT_EV,
        read = function() return (Threat() or 0) >= 2 end },
    { key = "nearAggro", cat = "combat", text = "High threat", ev = THREAT_EV,
        read = function() return Threat() == 1 end },
    { key = "autoRepeatOn", cat = "combat", text = "Auto Shot or Shoot", toggle = true, read = Shooting },
    { key = "meleeOn", cat = "combat", text = "Melee attack is on", toggle = true, read = Swinging },
    { key = "notAttacking", cat = "combat", text = "Not attacking", toggle = true, ev = ATTACK_EV,
        read = NotAttacking },
    { key = "mounted", cat = "move", text = "Mounted",
        ev = { "PLAYER_MOUNT_DISPLAY_CHANGED", "COMPANION_UPDATE" },
        read = function() return Plain("mounted", IsMounted and IsMounted()) end },
    { key = "flying", cat = "move", text = "Flying", poll = true, read = Flying },
    { key = "skyriding", cat = "move", text = "Skyriding", avail = Retail,
        ev = { "PLAYER_CAN_GLIDE_CHANGED", "PLAYER_MOUNT_DISPLAY_CHANGED" }, read = Skyriding },
    { key = "swimming", cat = "move", text = "Swimming", poll = true,
        read = function() return Plain("swimming", IsSwimming and IsSwimming()) end },
    { key = "vehicle", cat = "move", text = "Vehicle or taxi", ev = VEHICLE_EV,
        read = InVehicle },
    { key = "indoors", cat = "move", text = "Indoors", poll = true,
        read = function() return Plain("indoors", IsIndoors and IsIndoors()) end },
    { key = "outdoors", cat = "move", text = "Outdoors", poll = true,
        read = function() return Plain("outdoors", IsOutdoors and IsOutdoors()) end },
    { key = "moving", cat = "move", text = "Moving", ev = MOVE_EV, read = Moving },
    -- retail shoots on the move
    { key = "movingShooting", cat = "move", text = "Moving, shooting", toggle = true, avail = Forever,
        ev = MOVE_EV, read = MovingShooting },
    { key = "dead", cat = "player", text = "Dead or a ghost", ev = DEAD_EV, read = Dead },
    { key = "alive", cat = "player", text = "Alive", ev = DEAD_EV,
        read = function() return not Dead() end },
    { key = "resting", cat = "player", text = "Resting", ev = { "PLAYER_UPDATE_RESTING" },
        read = function() return Plain("resting", IsResting and IsResting()) end },
    { key = "stealthed", cat = "player", text = "Stealthed", ev = { "UPDATE_STEALTH" },
        read = function() return Plain("stealthed", IsStealthed and IsStealthed()) end },
    { key = "casting", cat = "player", text = "Casting", ev = CAST_EV, read = Casting },
    { key = "notCasting", cat = "player", text = "Not casting", ev = CAST_EV,
        read = function() return not Casting() end },
    { key = "hasPet", cat = "player", text = "Pet is out", ev = { "UNIT_PET" }, read = HasPet },
    { key = "petDead", cat = "player", text = "Pet is dead", ev = PET_HP_EV, read = PetDead },
    { key = "petPassive", cat = "player", text = "Pet is on Passive", ev = PET_BAR_EV, read = PetPassive },
    { key = "petNoTarget", cat = "player", text = "Pet has no target", ev = PET_TARGET_EV, read = PetIdle },
    { key = "demonImp", cat = "player", class = "WARLOCK", text = "Imp is out", avail = Retail,
        ev = DEMON_EV, read = DemonIs("imp") },
    { key = "demonVoidwalker", cat = "player", class = "WARLOCK", text = "Voidwalker is out", avail = Retail,
        ev = DEMON_EV, read = DemonIs("voidwalker") },
    { key = "demonFelhunter", cat = "player", class = "WARLOCK", text = "Felhunter is out", avail = Retail,
        ev = DEMON_EV, read = DemonIs("felhunter") },
    { key = "demonSayaad", cat = "player", class = "WARLOCK", text = "Sayaad is out", avail = Retail,
        ev = DEMON_EV, read = DemonIs("sayaad") },
    { key = "demonFelguard", cat = "player", class = "WARLOCK", text = "Felguard is out", avail = Retail,
        ev = DEMON_EV, read = DemonIs("felguard") },
    -- pet mood and ammo are Forever's: retail has neither
    { key = "petHappy", cat = "player", class = "HUNTER", text = "Pet is happy", ev = MOOD_EV,
        avail = Forever, read = function() return Conditions.PetMood() == 3 end },
    { key = "petNotHappy", cat = "player", class = "HUNTER", text = "Pet is not happy", ev = MOOD_EV,
        avail = Forever, read = function()
            local h = Conditions.PetMood()
            return h ~= nil and h < 3
        end },
    { key = "petUnhappy", cat = "player", class = "HUNTER", text = "Pet is unhappy", ev = MOOD_EV,
        avail = Forever, read = function() return Conditions.PetMood() == 1 end },
    { key = "ammoLow", cat = "player", class = "HUNTER", text = "Ammo is low", ev = AMMO_EV,
        avail = Forever, read = AmmoLow },
    -- SecretWhenUnitIdentityRestricted: Plain keeps the last real answer
    { key = "pvp", cat = "player", text = "PvP flagged",
        ev = { "UNIT_FACTION", "PLAYER_FLAGS_CHANGED" },
        read = function() return Plain("pvp", UnitIsPVP and UnitIsPVP("player")) end },
    { key = "needsRepair", cat = "player", text = "Gear needs repair", ev = REPAIR_EV, read = NeedsRepair },
    { key = "shieldOn", cat = "player", text = "Shield equipped", ev = GEAR_EV, read = ShieldOn },
    { key = "shieldOff", cat = "player", text = "No shield equipped", ev = GEAR_EV,
        read = function() return not ShieldOn() end },
    { key = "hasTarget", cat = "target", text = "Have a target", ev = TARGET_EV,
        read = HasTarget },
    { key = "noTarget", cat = "target", text = "No target", ev = TARGET_EV,
        read = function() return not HasTarget() end },
    { key = "targetHostile", cat = "target", text = "Target is hostile", ev = TARGET_EV,
        read = function()
            return HasTarget()
                and Plain("targetHostile", UnitCanAttack and UnitCanAttack("player", "target"))
        end },
    { key = "targetFriendly", cat = "target", text = "Target is friendly", ev = TARGET_EV,
        read = function()
            return HasTarget()
                and Plain("targetFriendly", UnitIsFriend and UnitIsFriend("player", "target"))
        end },
    { key = "targetDead", cat = "target", text = "Target is dead", ev = TARGET_DEAD_EV,
        evUnit = { UNIT_HEALTH = "target" }, read = function() return Conditions.TargetDead() end },
    -- Forever only: retail's item and interact checks are unproven in combat
    { key = "targetIn8", cat = "target", text = "Target in 8 yd", avail = Forever, near = 8,
        read = Conditions.NearIs(8, true) },
    { key = "targetPast8", cat = "target", text = "Target past 8 yd", avail = Forever, near = 8,
        read = Conditions.NearIs(8, false) },
    { key = "targetIn10", cat = "target", text = "Target in 10 yd", avail = Forever, near = 10,
        read = Conditions.NearIs(10, true) },
    { key = "targetPast10", cat = "target", text = "Target past 10 yd", avail = Forever, near = 10,
        read = Conditions.NearIs(10, false) },
    { key = "hasFocus", cat = "target", text = "Have a focus", ev = { "PLAYER_FOCUS_CHANGED" },
        read = function() return Plain("hasFocus", UnitExists and UnitExists("focus")) end },
    { key = "solo", cat = "group", text = "Solo", ev = GROUP_EV,
        read = function() return GroupKind() == "solo" end },
    { key = "party", cat = "group", text = "In a party", ev = GROUP_EV,
        read = function() return GroupKind() == "party" end },
    { key = "raid", cat = "group", text = "In a raid group", ev = GROUP_EV,
        read = function() return GroupKind() == "raid" end },
    { key = "shamanInGroup", cat = "group", text = "Shaman in my group", ev = GROUP_EV,
        read = function() return ClassInGroup("SHAMAN") end },
    { key = "roleTank", cat = "group", text = "Tank role", avail = Retail, ev = ROLE_EV,
        read = RoleIs("TANK") },
    { key = "roleHealer", cat = "group", text = "Healer role", avail = Retail, ev = ROLE_EV,
        read = RoleIs("HEALER") },
    { key = "roleDamage", cat = "group", text = "Damage role", avail = Retail, ev = ROLE_EV,
        read = RoleIs("DAMAGER") },
    { key = "groupLeader", cat = "group", text = "Group leader", ev = LEADER_EV, read = Leader },
    { key = "groupAssistant", cat = "group", text = "Group assistant", ev = LEADER_EV, read = Assistant },
    { key = "groupLeadOrAssist", cat = "group", text = "Leader / assistant", ev = LEADER_EV,
        read = function() local l, a = Leader(), Assistant() return l or a end },
    { key = "readyCheck", cat = "group", text = "Ready check", read = function() return readyCheck end },
    { key = "instance", cat = "place", text = "In an instance", ev = PLACE_EV,
        read = function() return InstanceType() ~= "none" end },
    { key = "openWorld", cat = "place", text = "Open world", ev = PLACE_EV,
        read = function() return InstanceType() == "none" end },
    { key = "dungeon", cat = "place", text = "In a dungeon", ev = PLACE_EV,
        read = function() return InstanceType() == "party" end },
    { key = "raidInstance", cat = "place", text = "In a raid instance", ev = PLACE_EV,
        read = function() return InstanceType() == "raid" end },
    { key = "battleground", cat = "place", text = "In a battleground", ev = PLACE_EV,
        read = function() return InstanceType() == "pvp" end },
    { key = "arena", cat = "place", text = "In an arena", ev = PLACE_EV,
        read = function() return InstanceType() == "arena" end },
    { key = "encounter", cat = "place", text = "Boss encounter",
        read = function() return encounterActive end },
    -- a raid's pull alone (a dungeon boss's is not one)
    { key = "raidEncounter", cat = "place", text = "Raid encounter",
        read = function() return encounterActive and InstanceType() == "raid" end },
    { key = "petBattle", cat = "place", text = "Pet battle",
        avail = function() return C_PetBattles ~= nil and C_PetBattles.IsInBattle ~= nil end,
        ev = { "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE" },
        read = function()
            return Plain("petBattle", C_PetBattles and C_PetBattles.IsInBattle
                and C_PetBattles.IsInBattle())
        end },
    { key = "delve", cat = "place", text = "In a delve", avail = Retail, ev = DELVE_EV,
        read = InDelve },
    { key = "scenario", cat = "place", text = "In a scenario", avail = Retail, ev = PLACE_EV,
        read = function() return InstanceType() == "scenario" end },
    { key = "ratedPvP", cat = "place", text = "Rated PvP", avail = Retail, ev = PVP_EV,
        read = RatedPvP },
    { key = "warMode", cat = "place", text = "War Mode on", avail = Retail, ev = WARMODE_EV,
        read = WarMode },
    { key = "mythicPlus", cat = "difficulty", text = "Mythic+ keystone", avail = Retail,
        ev = KEY_EV, read = MythicPlus },
    { key = "dungeonNormal", cat = "difficulty", text = "Normal dungeon", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.dungeonNormal) },
    { key = "dungeonHeroic", cat = "difficulty", text = "Heroic dungeon", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.dungeonHeroic) },
    { key = "dungeonMythic", cat = "difficulty", text = "Mythic 0 dungeon", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.dungeonMythic) },
    { key = "timewalking", cat = "difficulty", text = "Timewalking", avail = Retail,
        ev = DIFF_EV, read = function()
            local d = Difficulty()
            return d == DIFF.dungeonTimewalk or d == DIFF.raidTimewalk
        end },
    { key = "raidLFR", cat = "difficulty", text = "Raid Finder", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.raidLFR) },
    { key = "raidNormal", cat = "difficulty", text = "Normal raid", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.raidNormal) },
    { key = "raidHeroic", cat = "difficulty", text = "Heroic raid", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.raidHeroic) },
    { key = "raidMythic", cat = "difficulty", text = "Mythic raid", avail = Retail,
        ev = DIFF_EV, read = DiffIs(DIFF.raidMythic) },
    { key = "formCaster", cat = "form", class = "DRUID", text = "Caster form",
        ev = FORM_EV, read = FormIs("none") },
    { key = "formCat", cat = "form", class = "DRUID", text = "Cat Form",
        ev = FORM_EV, read = FormIs("cat") },
    { key = "formBear", cat = "form", class = "DRUID", text = "Bear Form",
        ev = FORM_EV, read = FormIs("bear") },
    { key = "formMoonkin", cat = "form", class = "DRUID", text = "Moonkin Form",
        ev = FORM_EV, read = FormIs("moonkin") },
    -- Travel, Aquatic and the flight forms all read as one
    { key = "formTravel", cat = "form", class = "DRUID", text = "Travel forms",
        ev = FORM_EV, read = FormIs("travel") },
    { key = "formTree", cat = "form", class = "DRUID", text = "Tree of Life",
        ev = FORM_EV, read = FormIs("tree") },
    { key = "powerMana", cat = "form", class = "DRUID", text = "Using mana",
        ev = POWER_EV, read = PowerIs(0) },
    { key = "powerRage", cat = "form", class = "DRUID", text = "Using rage",
        ev = POWER_EV, read = PowerIs(1) },
    { key = "powerEnergy", cat = "form", class = "DRUID", text = "Using energy",
        ev = POWER_EV, read = PowerIs(3) },
    { key = "powerAstral", cat = "form", class = "DRUID", text = "Using astral power", avail = Retail,
        ev = POWER_EV, read = PowerIs(8) },
    { key = "stanceBattle", cat = "form", class = "WARRIOR", text = "Battle Stance",
        ev = FORM_EV, read = FormIs("battle") },
    { key = "stanceDefensive", cat = "form", class = "WARRIOR", text = "Defensive Stance",
        ev = FORM_EV, read = FormIs("defensive") },
    { key = "stanceBerserker", cat = "form", class = "WARRIOR", text = "Berserker Stance",
        ev = FORM_EV, read = FormIs("berserker") },
    { key = "stanceNone", cat = "form", class = "WARRIOR", text = "No stance",
        ev = FORM_EV, read = FormIs("none") },
    { key = "shadowform", cat = "form", class = "PRIEST", text = "In Shadowform",
        ev = FORM_EV, read = FormIs("shadowform") },
    { key = "noShadowform", cat = "form", class = "PRIEST", text = "Out of Shadowform",
        ev = FORM_EV, read = function() return Form() ~= "shadowform" end },
    { key = "always", cat = "other", text = "Always", negOnly = true,
        read = function() return true end },
}
Conditions.VOCAB = VOCAB

Conditions.CATEGORIES = {
    { id = "combat", text = "Combat" },
    { id = "move", text = "Movement" },
    { id = "player", text = "Player" },
    { id = "target", text = "Target" },
    { id = "group", text = "Group" },
    { id = "place", text = "Place" },
    { id = "difficulty", text = "Difficulty" },
    { id = "form", text = "Forms and Stances" },
    { id = "other", text = "Other" },
}

local BY_KEY = {}
for _, d in ipairs(VOCAB) do BY_KEY[d.key] = d end
function Conditions.ByKey(key) return BY_KEY[key] end

-- rec.c lists; <list>All = true means all must hold (the two positive ones,
-- and Fade when: faded only while every checked one holds).
local LISTS = { "loadWhen", "loadNever", "showWhen", "fadeWhen" }
Conditions.LISTS = LISTS
local MATCH_LISTS = { loadWhen = true, showWhen = true, fadeWhen = true }

-- fadeAlpha is 0-1 (0 = hidden); fadeTime and fadeDelay are in seconds.
local FADE_DEFAULT = { fadeAlpha = 0, fadeTime = 0, fadeDelay = 0 }
local FADE_MAX = { fadeAlpha = 1, fadeTime = 3, fadeDelay = 10 }
Conditions.FADE_MAX = FADE_MAX

-- Faction is a "who" condition; these are UnitFactionGroup's English tags.
Conditions.FACTIONS = { "Alliance", "Horde" }

local factionTag
function Conditions.PlayerFaction()
    if factionTag then return factionTag end
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if IsSecret(f) or type(f) ~= "string" or f == "" then return nil end
    factionTag = f
    return f
end

-- Evaluation

local function Is(key)
    local v = memo[key]
    if v == nil then
        local d = BY_KEY[key]
        v = (d ~= nil and d.read() == true) or false
        memo[key] = v
    end
    return v
end

-- Fresh world reads for everything evaluated after this. The engine calls it
-- as a rebuild starts, and every pass calls it.
function Conditions.Refresh()
    wipe(memo)
    formMemo = nil
    wipe(setMemo)
end

-- A key this client cannot evaluate decides nothing: one saved by a newer
-- version, or a row of the other game version (a Forever record's pet mood on
-- retail, a retail record's keystone on Forever). Read as false, either would
-- block the record for good.
local function Live(key)
    local d = BY_KEY[key]
    if d and d.avail and not d.avail() then return nil end
    return d
end

-- A key's answer for a watcher, as this pass read it; nil (unknown) while the
-- client cannot evaluate it or the shapeshift form reads secret.
function Conditions.Read(key)
    local d = Live(key)
    if not d then return nil end
    if d.cat == "form" and Form() == "unknown" then return nil end
    return Is(key)
end

local function SetHas(set)
    if type(set) ~= "table" then return false end
    for key in pairs(set) do
        if Live(key) then return true end
    end
    return false
end

local function SetAny(set)
    if type(set) ~= "table" then return false end
    for key in pairs(set) do
        if Live(key) and Is(key) then return true end
    end
    return false
end

local function SetMatch(set, all)
    local n, hit = 0, 0
    for key in pairs(set) do
        if Live(key) then
            n = n + 1
            if Is(key) then hit = hit + 1 end
        end
    end
    if n == 0 then return true end
    if all then return hit == n end
    return hit > 0
end

local EMPTY = {}

-- Target range, a Visibility rule of its own: full opacity only while the target
-- is in (or out of) range of one spell, besides Full Opacity When. With no target,
-- or a spell that cannot check it, it holds neither way. NS.DriverRange answers.
local function RuleOf(c)
    local mode = c.rangeMode
    local id = tonumber(c.rangeSpell)
    if (mode ~= "in" and mode ~= "out") or not id or id <= 0 then return nil end
    return id, mode
end

function Conditions.RangeRule(rec)
    return RuleOf((rec and rec.c) or EMPTY)
end

-- Without the range engine loaded the rule is left out.
local function RangeHolds(rec)
    local id, mode = Conditions.RangeRule(rec)
    local DR = NS.DriverRange
    if not (id and DR) then return true end
    local v = DR.Spell(id)
    if v == nil then return false end
    return v == (mode == "in")
end

-- Set pieces, a load rule of its own (retail only): the record goes inert
-- unless the character wears at least N pieces of one item set. Armor never
-- changes in combat and both reads are plain (GetInventoryItemID, the set id
-- C_Item.GetItemInfo returns); an item whose data is not cached yet counts as
-- no piece until GET_ITEM_INFO_RECEIVED runs the pass again.
local SET_SLOTS = 19
local SET_EV = { "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" }
local function SetRuleOf(c)
    if NS.IsForever == true then return nil end
    local id, n = tonumber(c.setID), tonumber(c.setPieces)
    if not id or id <= 0 then return nil end
    if not n or n < 1 then n = 1 end
    return math.floor(id), math.floor(n)
end

function Conditions.SetRule(rec)
    return SetRuleOf((rec and rec.c) or EMPTY)
end

-- the set an item belongs to, or nil: none, unknown yet, or secret
local function ItemSetOf(itemID)
    local GI = C_Item and C_Item.GetItemInfo
    if not (itemID and GI) then return nil end
    local setID = select(16, GI(itemID))
    if IsSecret(setID) or type(setID) ~= "number" or setID <= 0 then return nil end
    return setID
end

function Conditions.SetPiecesWorn(setID)
    local n = setMemo[setID]
    if n then return n end
    n = 0
    for slot = 1, SET_SLOTS do
        local itemID = GetInventoryItemID and GetInventoryItemID("player", slot)
        if itemID and not IsSecret(itemID) and ItemSetOf(itemID) == setID then n = n + 1 end
    end
    setMemo[setID] = n
    return n
end

-- The sets on the worn gear, { id, name } each, for a picker.
function Conditions.WornSets()
    local out, seen = {}, {}
    for slot = 1, SET_SLOTS do
        local itemID = GetInventoryItemID and GetInventoryItemID("player", slot)
        local setID = (itemID and not IsSecret(itemID)) and ItemSetOf(itemID) or nil
        if setID and not seen[setID] then
            seen[setID] = true
            out[#out + 1] = { id = setID, name = Conditions.SetName(setID) }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function Conditions.SetName(setID)
    local GS = C_Item and C_Item.GetItemSetInfo
    local name = GS and GS(setID)
    if IsSecret(name) or type(name) ~= "string" or name == "" then return "Set " .. tostring(setID) end
    return name
end

local function SetHolds(rec)
    local id, n = Conditions.SetRule(rec)
    if not id then return true end
    return Conditions.SetPiecesWorn(id) >= n
end

-- The "when" half of the load layer ("who" is Store.IsLoaded). Failing it only
-- makes a record inert, keeping its frames so it can return in combat: aura
-- engine slots can't be created while auras are secret.
local function WhenOK(rec)
    local c = rec.c or EMPTY
    if SetHas(c.loadWhen) and not SetMatch(c.loadWhen, c.loadWhenAll == true) then
        return false
    end
    if SetAny(c.loadNever) then return false end
    if not SetHolds(rec) then return false end
    -- level and zone (Core\AD_LoadRules.lua)
    if NS.LoadRules and not NS.LoadRules.Holds(rec) then return false end
    -- the player's own code (Core\AD_CustomCode.lua)
    if NS.CustomCode and not NS.CustomCode.Holds(rec) then return false end
    return true
end

local function FadeValue(c, k)
    local v = tonumber(c[k])
    if not v then return FADE_DEFAULT[k] end
    if v < 0 then v = 0 elseif v > FADE_MAX[k] then v = FADE_MAX[k] end
    return v
end

-- The Fade when list holds right now (the bar Effects tab's While).
function Conditions.WhileHolds(rec)
    local c = rec and rec.c
    return c ~= nil and SetHas(c.fadeWhen) and SetMatch(c.fadeWhen, c.fadeWhenAll == true)
end

-- "Full opacity when" decides if it has entries; "Fade when" always wins.
local function FadeTarget(rec)
    local c = rec.c or EMPTY
    local full = true
    if SetHas(c.showWhen) then full = SetMatch(c.showWhen, c.showWhenAll == true) end
    if full and not RangeHolds(rec) then full = false end
    if full and SetHas(c.fadeWhen) and SetMatch(c.fadeWhen, c.fadeWhenAll == true) then full = false end
    local target = full and 1 or FadeValue(c, "fadeAlpha")
    -- an item's While triggers fade it the same way (Core\AD_ExtTriggers.lua): the lower wins
    local XT = NS.ExtTriggers
    local w = XT and XT.WhileAlpha and XT.WhileAlpha(rec)
    if w ~= nil and w < target then target = w end
    return target
end

local function EditMode()
    local E = NS.LayoutEngine
    return E ~= nil and E.IsEditMode ~= nil and E.IsEditMode() == true
end

-- Fade state per live record: cur (painted alpha), target, inert, wait (end of
-- the delay), since (when the lower target began), rate, time, pass, edit.
local st = {}
local passNo = 0

local Kick   -- forward-declared; Evaluate's delay timer calls it

local function Evaluate(rec, now, edit)
    local s = st[rec.id]
    local fresh = s == nil
    if fresh then
        s = { cur = 1, target = 1, time = 0 }
        st[rec.id] = s
    end
    local wasInert = s.inert
    if edit then
        s.inert, s.target, s.cur, s.wait, s.rate, s.since = false, 1, 1, nil, nil, nil
    else
        s.inert = not WhenOK(rec)
        local c = rec.c or EMPTY
        local target = FadeTarget(rec)
        local time = FadeValue(c, "fadeTime")
        -- A changed fade time re-times whatever glide is left.
        if time ~= s.time then s.time, s.rate = time, nil end
        if fresh or target >= s.cur then
            -- Fading in is instant, and a record seen for the first time starts
            -- settled, so a login plays no fade.
            s.cur, s.target, s.wait, s.rate, s.since = target, target, nil, nil, nil
        else
            -- A lower target waits out the delay (re-read every pass) from when
            -- it began, then glides for the fade time.
            if target ~= s.target then
                s.target, s.rate, s.since = target, nil, now
            end
            local wait = (s.since or now) + FadeValue(c, "fadeDelay")
            if wait > now then
                if s.wait ~= wait then C_Timer.After(wait - now + 0.02, Kick) end
                s.wait = wait
            else
                s.wait = nil
                if s.time <= 0 then s.cur = s.target end
            end
        end
    end
    s.pass, s.edit = passNo, edit
    return wasInert ~= nil and wasInert ~= s.inert
end

-- Fade driver: an OnUpdate that runs only while something glides

local driver = CreateFrame("Frame")
local driving = false
local subjects, subjectOrder = {}, {}

local function ApplyOne(rec)
    local sub = subjects[rec.type]
    if sub and sub.apply then sub.apply(rec) end
end

local function Due(s, now)
    return s.cur > s.target and not (s.wait and now < s.wait)
end

local function Glide(_, elapsed)
    local now = GetTime()
    local gliding, painted = false, false
    for id, s in pairs(st) do
        if Due(s, now) then
            s.wait = nil
            if (s.time or 0) <= 0 then
                s.cur = s.target
            else
                s.rate = s.rate or ((s.cur - s.target) / s.time)
                s.cur = math.max(s.target, s.cur - s.rate * elapsed)
            end
            local rec = Store.Get(id)
            if rec then
                ApplyOne(rec)
                painted = true
            end
            if s.cur > s.target then gliding = true end
        end
    end
    if painted then Events.Fire("AD_VISIBILITY") end
    if not gliding then
        driver:SetScript("OnUpdate", nil)
        driving = false
        -- A finished fade can land on 0: one more pass re-checks the mouse.
        Conditions.Queue()
    end
end

Kick = function()
    if driving then return end
    local now = GetTime()
    for _, s in pairs(st) do
        if Due(s, now) then
            driving = true
            driver:SetScript("OnUpdate", Glide)
            return
        end
    end
end

-- Events, armed only for the conditions live records use

local armed, invalid = {}, {}
-- the units each armed unit event was registered for
local armedUnits = {}
local inUse, polled, pollLast = {}, {}, {}
local pollTicker
-- The spells live records' target range rules read.
local rangeUse = {}
-- whether a live record reads a set-pieces rule (its gear events arm then)
local setUse = false

local function EventValid(e)
    if invalid[e] then return false end
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(e) then
        invalid[e] = true
        return false
    end
    return true
end

-- Unit events arrive for every unit; only these units move a condition.
local UNIT_ARG = {
    UNIT_ENTERED_VEHICLE = "player", UNIT_EXITED_VEHICLE = "player",
    UNIT_SPELLCAST_START = "player", UNIT_SPELLCAST_STOP = "player",
    UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player",
    UNIT_SPELLCAST_EMPOWER_START = "player", UNIT_SPELLCAST_EMPOWER_STOP = "player",
    UNIT_PET = "player", UNIT_INVENTORY_CHANGED = "player", UNIT_DISPLAYPOWER = "player",
    UNIT_HAPPINESS = "pet", UNIT_HEALTH = "pet", UNIT_TARGET = "pet", PLAYER_SPECIALIZATION_CHANGED = "player",
    UNIT_THREAT_SITUATION_UPDATE = "player",   -- the aggro rows read your own threat
    UNIT_FACTION = "either",   -- the PvP flag (player) or hostility (target)
}

-- the same as unit lists: the game delivers only those units' events
local UNITS_OF = { player = { "player" }, pet = { "pet" }, target = { "target" }, either = { "player", "target" } }

local function OnEvent(event, unit)
    -- a secret token is never one of ours
    if IsSecret(unit) then return end
    local ok = armedUnits[event]
    if ok then
        if not ok[unit] then return end
    elseif UNIT_ARG[event] == "player" and unit ~= "player" then
        -- a plain registration hears every unit
        return
    end
    -- every hit on the target fires its health: only a death or a revive counts
    if event == "UNIT_HEALTH" and unit == "target" then
        local was = targetDeadSeen
        if Conditions.TargetDead() == was then return end
    end
    Conditions.Queue()
    -- A taxi or vehicle can settle a moment after the control events.
    if event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
        C_Timer.After(0.3, Conditions.Queue)
    end
end

local function PollTick()
    local changed = false
    for key in pairs(polled) do
        local v = BY_KEY[key].read() == true
        if pollLast[key] ~= v then
            pollLast[key] = v
            changed = true
        end
    end
    if changed then Conditions.Queue() end
end

local function Arm()
    local want, toggle = {}, false
    wipe(polled)
    -- each event with the unit lists its rows hear it for (a row's own evUnit, else UNIT_ARG's)
    local function Want(e, u)
        local set = want[e] or {}
        want[e] = set
        u = u or UNIT_ARG[e]
        if u then set[u] = true end
    end
    for key in pairs(inUse) do
        local d = BY_KEY[key]
        if d.ev then
            for _, e in ipairs(d.ev) do Want(e, d.evUnit and d.evUnit[e]) end
        end
        if d.poll then polled[key] = true end
        if d.toggle then toggle = true end
    end
    if setUse then
        for _, e in ipairs(SET_EV) do Want(e) end
    end
    for e, set in pairs(want) do
        if armed[e] ~= nil or EventValid(e) then
            -- unit events only (a UNIT_ name): PLAYER_SPECIALIZATION_CHANGED
            -- keeps its plain registration
            local units, toks
            if e:find("^UNIT_") and next(set) ~= nil then
                units, toks = {}, {}
                for u in pairs(set) do
                    for _, tok in ipairs(UNITS_OF[u] or {}) do
                        if not toks[tok] then
                            toks[tok] = true
                            units[#units + 1] = tok
                        end
                    end
                end
                table.sort(units)
            end
            local sig = units and table.concat(units, " ") or ""
            if armed[e] ~= sig then
                Events.On(e, "adcond", OnEvent, units)
                armed[e] = sig
                armedUnits[e] = toks
            end
        end
    end
    for e in pairs(armed) do
        if not want[e] then
            Events.Off(e, "adcond")
            armed[e] = nil
            armedUnits[e] = nil
        end
    end
    -- Flying, swimming, indoors and outdoors have no event, so they poll.
    if next(polled) then
        if not pollTicker then pollTicker = C_Timer.NewTicker(0.3, PollTick) end
    elseif pollTicker then
        pollTicker:Cancel()
        pollTicker = nil
        wipe(pollLast)
    end
    -- The range engine watches the rules' spells by event: no timer. The
    -- distance rows' checks ride its pulse, which runs only while the target
    -- is attackable and alive.
    local DR = NS.DriverRange
    if DR then
        local need, seen = { spells = {} }, {}
        for id in pairs(rangeUse) do need.spells[#need.spells + 1] = id end
        for key in pairs(inUse) do
            local chk = Conditions.NEAR[BY_KEY[key].near or 0]
            local field = chk and (chk[1] == "item" and "items" or "interact")
            if field and not seen[field .. chk[2]] then
                seen[field .. chk[2]] = true
                need[field] = need[field] or {}
                table.insert(need[field], chk[2])
                need.gate = true
            end
        end
        -- Where UnitCanAttack reads secret (instances), a harmful spell's answer
        -- tells the engine the target is hostile: the class's own early one.
        local RB = NS.RangeBars
        local g = need.gate and RB and RB.GATE_SPELL and RB.GATE_SPELL[Store.ClassTag() or ""]
        if g then need.spells[#need.spells + 1] = g end
        if #need.spells > 0 or need.gate then
            DR.Use("adcond", need, Conditions.Queue)
        else
            DR.Drop("adcond")
        end
    end
    -- The auto attack rows: the toggle driver keeps its events armed for
    -- them and runs a pass on every change.
    local DT = NS.DriverToggle
    if DT and DT.Use then DT.Use("adcond", toggle and Conditions.Queue or nil) end
end

-- Subjects. A record type joins by registering once, from the module that owns
-- its frames: each(fn) calls fn(id) for every live record of the type, and
-- apply(rec) paints one from AlphaFor, IsInert and MouseBlocked.

function Conditions.RegisterSubject(recType, sub)
    if not subjects[recType] then subjectOrder[#subjectOrder + 1] = recType end
    subjects[recType] = sub
end

-- Watchers: another module's keys, read through Conditions.Read after every
-- pass (the Sound item's condition triggers); their events arm as a live
-- record's do. No keys drops the watcher.
Conditions.watchers = {}

function Conditions.Watch(owner, keys, fn)
    local old, new = Conditions.watchers[owner], nil
    if keys and next(keys) ~= nil then
        new = { keys = {}, fn = fn }
        for k in pairs(keys) do new.keys[k] = true end
    end
    Conditions.watchers[owner] = new
    -- a pass arms the events; the same set needs none
    local same = (old == nil) == (new == nil)
    if same and old then
        for k in pairs(old.keys) do if not new.keys[k] then same = false end end
        for k in pairs(new.keys) do if not old.keys[k] then same = false end end
    end
    if not same then Conditions.Queue() end
end

local function CollectKeys(c)
    for _, list in ipairs(LISTS) do
        local set = c[list]
        if type(set) == "table" then
            for key in pairs(set) do
                if Live(key) then inUse[key] = true end
            end
        end
    end
    local id = RuleOf(c)
    if id then rangeUse[id] = true end
    if SetRuleOf(c) then setUse = true end
    if NS.LoadRules then NS.LoadRules.Collect(c) end
end

-- Evaluate every live record, then paint, since a painter reads its parents'
-- results. Alphas are written before AD_VISIBILITY fires; listeners read them.
function Conditions.Pass()
    passNo = passNo + 1
    Conditions.Refresh()
    local edit = EditMode()
    local now = GetTime()
    wipe(inUse)
    wipe(rangeUse)
    setUse = false
    if NS.LoadRules then NS.LoadRules.BeginPass() end
    local CC = NS.CustomCode
    if CC then CC.BeginPass() end
    local flipped = false
    for _, recType in ipairs(subjectOrder) do
        subjects[recType].each(function(id)
            local rec = Store.Get(id)
            if rec and rec.c then
                if Evaluate(rec, now, edit) and rec.type == "icon" then flipped = true end
                CollectKeys(rec.c)
                -- its While triggers' keys arm their events too
                local XT = NS.ExtTriggers
                if XT and XT.WhileKeys then
                    for key in pairs(XT.WhileKeys(rec)) do
                        if Live(key) then inUse[key] = true end
                    end
                end
                if CC then CC.Collect(rec) end
            end
        end)
    end
    for _, w in pairs(Conditions.watchers) do
        for key in pairs(w.keys) do
            if Live(key) then inUse[key] = true end
        end
    end
    for _, recType in ipairs(subjectOrder) do
        local sub = subjects[recType]
        sub.each(function(id)
            local rec = Store.Get(id)
            if rec and rec.c then sub.apply(rec) end
        end)
    end
    for id, s in pairs(st) do
        if s.pass ~= passNo then st[id] = nil end
    end
    Arm()
    if NS.LoadRules then NS.LoadRules.Arm() end
    if CC then CC.Arm() end
    Kick()
    -- An icon that went inert or came back leaves or retakes its dynamic
    -- cell; the engine re-places only its dynamic groups.
    if flipped then Events.Fire("AD_DYNEDGE") end
    -- Aura displays hang off UIParent, not these frames, so their drivers
    -- copy the effective alphas whenever they change.
    Events.Fire("AD_VISIBILITY")
    -- the reads are fresh now: a watcher compares them with its last ones
    for _, w in pairs(Conditions.watchers) do w.fn() end
end

function Conditions.Queue()
    Events.Coalesce("ad_cond", Conditions.Pass)
end

-- Queries for the painters and drivers

local function OwnInert(rec)
    local s = st[rec.id]
    -- A state painted during an edit session says nothing about play mode.
    if s and s.pass == passNo and not s.edit then return s.inert == true end
    -- Not evaluated yet (mid-rebuild): answer from the live world.
    return not WhenOK(rec)
end

-- Ancestors: an icon's group and layout, a group's or bar's layout.
local function Parents(rec)
    local g = rec.groupId and Store.Get(rec.groupId) or nil
    local lid = rec.layoutId or (g and g.layoutId)
    local l = (lid and lid ~= rec.id) and Store.Get(lid) or nil
    return g, l
end

-- Own when-layer only: an inert icon leaves its dynamic cell.
function Conditions.IsOwnInert(rec)
    if not rec or EditMode() then return false end
    return OwnInert(rec)
end

-- Inert itself or under an inert group or layout: no sounds, no mouse.
function Conditions.IsInert(rec)
    if not rec or EditMode() then return false end
    if OwnInert(rec) then return true end
    local g, l = Parents(rec)
    return (g ~= nil and OwnInert(g)) or (l ~= nil and OwnInert(l))
end

-- Own condition opacity: 0 while inert, else the fade. Frames inherit their
-- parents' alpha, so a painter must not multiply the chain.
function Conditions.AlphaFor(rec)
    if not rec or EditMode() then return 1 end
    if OwnInert(rec) then return 0 end
    local s = st[rec.id]
    if s then return s.cur end
    return FadeTarget(rec)
end

-- True when the record's own condition opacity is only ever 0 or 1: it never
-- fades to a value between nor glides through one (a shared aura container
-- can hide a member, never dim it alone).
function Conditions.OwnFadeBinary(rec)
    if not rec then return true end
    local c = rec.c or EMPTY
    if FadeValue(c, "fadeAlpha") == 0 and FadeValue(c, "fadeTime") == 0 then return true end
    return not (SetHas(c.showWhen) or SetHas(c.fadeWhen) or Conditions.RangeRule(rec) ~= nil)
end

-- The whole chain: an icon under a group faded to nothing ignores the mouse too.
function Conditions.MouseBlocked(rec)
    if not rec or EditMode() then return false end
    if Conditions.AlphaFor(rec) <= 0 then return true end
    local g, l = Parents(rec)
    if g and Conditions.AlphaFor(g) <= 0 then return true end
    if l and Conditions.AlphaFor(l) <= 0 then return true end
    return false
end

-- Editing API for the Load Conditions and Visibility tabs

-- A row is offered when the client has the system. A class-only row shows for
-- its class, or wherever it is checked, so the choice can be seen and cleared.
function Conditions.Offered(d, rec, list)
    if d.avail and not d.avail() then return false end
    if d.negOnly and (list == "loadWhen" or list == "showWhen") then return false end
    -- the Never load box says it
    if d.key == "always" and list == "loadNever" then return false end
    if d.class and d.class ~= Store.ClassTag() then
        return rec ~= nil and Conditions.Has(rec, list, d.key)
    end
    return true
end

function Conditions.Has(rec, list, key)
    local set = rec and rec.c and rec.c[list]
    return type(set) == "table" and set[key] == true
end

function Conditions.Count(rec, list)
    local set = rec and rec.c and rec.c[list]
    local n = 0
    if type(set) == "table" then
        for key in pairs(set) do
            if Live(key) then n = n + 1 end
        end
    end
    return n
end

-- How many checked keys are rows of the other game version: saved, ignored
-- here, and worth one line in the panel.
function Conditions.Foreign(rec, list)
    local set = rec and rec.c and rec.c[list]
    local n = 0
    if type(set) == "table" then
        for key in pairs(set) do
            if BY_KEY[key] and not Live(key) then n = n + 1 end
        end
    end
    return n
end

function Conditions.Toggle(rec, list, key)
    if not (rec and BY_KEY[key]) then return end
    local c = rec.c
    local set = type(c[list]) == "table" and c[list] or {}
    if set[key] then set[key] = nil else set[key] = true end
    c[list] = next(set) and set or nil
    Store.Dirty("load", rec.id)
end

function Conditions.Clear(rec, list)
    if not (rec and rec.c[list]) then return end
    rec.c[list] = nil
    Store.Dirty("load", rec.id)
end

function Conditions.MatchAll(rec, list)
    return rec ~= nil and rec.c[list .. "All"] == true
end

function Conditions.SetMatchAll(rec, list, all)
    if not (rec and MATCH_LISTS[list]) then return end
    rec.c[list .. "All"] = all and true or nil
    Store.Dirty("load", rec.id)
end

function Conditions.GetFade(rec, k)
    return FadeValue(rec and rec.c or EMPTY, k)
end

function Conditions.SetFade(rec, k, v)
    if not (rec and FADE_DEFAULT[k] ~= nil) then return end
    v = tonumber(v) or FADE_DEFAULT[k]
    if v < 0 then v = 0 elseif v > FADE_MAX[k] then v = FADE_MAX[k] end
    if v == FADE_DEFAULT[k] then v = nil end
    if rec.c[k] == v then return end
    rec.c[k] = v
    Store.Dirty("load", rec.id)
end

-- No set means every faction.
function Conditions.FactionOn(rec, fac)
    local set = rec and rec.c and rec.c.factions
    if type(set) ~= "table" then return true end
    return set[fac] == true
end

function Conditions.ToggleFaction(rec, fac)
    if not rec then return end
    local set, full = {}, true
    for _, f in ipairs(Conditions.FACTIONS) do
        if Conditions.FactionOn(rec, f) then set[f] = true end
    end
    if set[fac] then set[fac] = nil else set[fac] = true end
    for _, f in ipairs(Conditions.FACTIONS) do
        if not set[f] then full = false end
    end
    rec.c.factions = (not full) and set or nil
    Store.Dirty("load", rec.id)
end

-- Back to every faction.
function Conditions.ClearFactions(rec)
    if not (rec and rec.c.factions) then return end
    rec.c.factions = nil
    Store.Dirty("load", rec.id)
end

-- "in", "out", or nil for no target range rule.
function Conditions.SetRangeMode(rec, mode)
    if not rec then return end
    if mode ~= "in" and mode ~= "out" then mode = nil end
    if rec.c.rangeMode == mode then return end
    rec.c.rangeMode = mode
    Store.Dirty("load", rec.id)
end

function Conditions.SetRangeSpell(rec, id)
    if not rec then return end
    id = tonumber(id)
    id = (id and id > 0) and math.floor(id) or nil
    if rec.c.rangeSpell == id then return end
    rec.c.rangeSpell = id
    Store.Dirty("load", rec.id)
end

-- The set-pieces rule: an item set id (nil = no rule) and the pieces needed.
function Conditions.SetSetID(rec, id)
    if not rec then return end
    id = tonumber(id)
    id = (id and id > 0) and math.floor(id) or nil
    if rec.c.setID == id then return end
    rec.c.setID = id
    Store.Dirty("load", rec.id)
end

function Conditions.SetSetPieces(rec, n)
    if not rec then return end
    n = tonumber(n)
    n = n and math.max(1, math.min(SET_SLOTS, math.floor(n))) or nil
    if rec.c.setPieces == n then return end
    rec.c.setPieces = n
    Store.Dirty("load", rec.id)
end

-- Old "hide when" keys are folded into Fade when by Store.Normalize itself
-- (FoldHideWhen), so that migration never depends on this file having loaded.

-- Shape checks for the rec.c keys this module owns. Store.Normalize calls
-- this after its folds.
function Conditions.Normalize(rec)
    local c = rec.c
    for _, list in ipairs(LISTS) do
        local set = c[list]
        if set ~= nil then
            if type(set) ~= "table" then
                c[list] = nil
            else
                for k, v in pairs(set) do
                    if type(k) ~= "string" or v ~= true then set[k] = nil end
                end
                if next(set) == nil then c[list] = nil end
            end
        end
    end
    if c.loadWhenAll ~= nil and c.loadWhenAll ~= true then c.loadWhenAll = nil end
    if c.showWhenAll ~= nil and c.showWhenAll ~= true then c.showWhenAll = nil end
    if c.fadeWhenAll ~= nil and c.fadeWhenAll ~= true then c.fadeWhenAll = nil end
    for k, dflt in pairs(FADE_DEFAULT) do
        if c[k] ~= nil then
            local v = tonumber(c[k])
            if not v then
                c[k] = nil
            else
                if v < 0 then v = 0 elseif v > FADE_MAX[k] then v = FADE_MAX[k] end
                c[k] = (v ~= dflt) and v or nil
            end
        end
    end
    if c.rangeMode ~= nil and c.rangeMode ~= "in" and c.rangeMode ~= "out" then c.rangeMode = nil end
    if c.rangeSpell ~= nil then
        local id = tonumber(c.rangeSpell)
        c.rangeSpell = (id and id > 0) and math.floor(id) or nil
    end
    -- the set-pieces rule's keys are kept in shape on both flavors (a Forever
    -- save carries a retail record's rule back)
    if c.setID ~= nil then
        local id = tonumber(c.setID)
        c.setID = (id and id > 0) and math.floor(id) or nil
    end
    if c.setPieces ~= nil then
        local n = tonumber(c.setPieces)
        c.setPieces = n and math.max(1, math.min(SET_SLOTS, math.floor(n))) or nil
    end
    if NS.LoadRules then NS.LoadRules.Normalize(c) end
    -- an item's Fade when becomes a While trigger (Core\AD_ExtTriggers.lua)
    if NS.ExtTriggers and NS.ExtTriggers.FoldFade then NS.ExtTriggers.FoldFade(rec) end
    -- An empty faction set is legal: it means "nowhere", like classes.
    if c.factions ~= nil then
        if type(c.factions) ~= "table" then
            c.factions = nil
        else
            for k, v in pairs(c.factions) do
                if type(k) ~= "string" or v ~= true then c.factions[k] = nil end
            end
        end
    end
end

-- Init, called from the layout engine's Init

-- What the Cooldown Manager re-reads its learned answers on (its data provider's
-- events), and how long after one the answers are read a second time.
Conditions.KNOWN_EVENTS = { "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "TRAIT_CONFIG_UPDATED",
    "PLAYER_PVP_TALENT_UPDATE", "COOLDOWN_VIEWER_TABLE_HOTFIXED" }
Conditions.KNOWN_RECHECK = 1

-- The bare IsEncounterInProgress is a deprecated alias on retail.
local function EncounterNow()
    local IE = C_InstanceEncounter
    local f = (IE and IE.IsEncounterInProgress) or IsEncounterInProgress
    return f ~= nil and f() == true
end

function Conditions.Init()
    inCombat = (InCombatLockdown and InCombatLockdown()) == true
        or Plain("combatInit", UnitAffectingCombat and UnitAffectingCombat("player"))
    encounterActive = EncounterNow()
    Events.On("PLAYER_REGEN_DISABLED", "adcond_base", function()
        inCombat = true
        Conditions.Queue()
    end)
    Events.On("PLAYER_REGEN_ENABLED", "adcond_base", function()
        inCombat = false
        Conditions.Queue()
    end)
    Events.On("ENCOUNTER_START", "adcond_base", function()
        encounterActive = true
        Conditions.Queue()
    end)
    Events.On("ENCOUNTER_END", "adcond_base", function()
        encounterActive = false
        Conditions.Queue()
    end)
    Events.On("PLAYER_ENTERING_WORLD", "adcond_base", function()
        encounterActive = EncounterNow()
        Conditions.Queue()
    end)
    -- A ready check: open from its start to its end. The time it gives (or
    -- READY_CHECK_MAX while that reads secret) closes one whose end never came.
    if EventValid("READY_CHECK") then
        Events.On("READY_CHECK", "adcond_base", function(_, _, left)
            readyCheckNo = readyCheckNo + 1
            local no = readyCheckNo
            readyCheck = true
            local t = Conditions.READY_CHECK_MAX
            if not IsSecret(left) and type(left) == "number" and left > 0 then t = math.min(left, 60) end
            C_Timer.After(t + 1, function()
                if readyCheck and readyCheckNo == no then
                    readyCheck = false
                    Conditions.Queue()
                end
            end)
            Conditions.Queue()
        end)
    end
    for _, e in ipairs({ "READY_CHECK_FINISHED", "GROUP_LEFT" }) do
        if EventValid(e) then
            Events.On(e, "adcond_base", function()
                if not readyCheck then return end
                readyCheck = false
                Conditions.Queue()
            end)
        end
    end
    -- The one way faction changes mid-session (a Pandaren choosing). It is a
    -- "who" condition, so this is a full load pass.
    if EventValid("NEUTRAL_FACTION_SELECT_RESULT") then
        Events.On("NEUTRAL_FACTION_SELECT_RESULT", "adcond_base", function()
            factionTag = nil
            Store.Dirty("load")
        end)
    end
    -- A spell learned (or unlearned): "Only load once learned" is a "who"
    -- gate too, so a changed answer is a full load pass. The Cooldown Manager
    -- re-reads what it counts as learned on gear (a set bonus, a trinket),
    -- talent and data changes as well, a beat after the event: asked again then.
    if Store.KnownChanged then
        local again = false
        local function Recheck()
            if Store.KnownChanged() then Store.Dirty("load") end
            if again or not (C_Timer and C_Timer.After) then return end
            again = true
            C_Timer.After(Conditions.KNOWN_RECHECK, function()
                again = false
                if Store.KnownChanged() then Store.Dirty("load") end
            end)
        end
        for _, e in ipairs(Conditions.KNOWN_EVENTS) do
            if EventValid(e) then Events.On(e, "adcond_known", Recheck) end
        end
    end
end
