-- Option schema: every setting is declared once, and the store resolver,
-- Normalize, the serializer and the options panel derive from it.
-- A value resolves from the record, its layout, newDefaults, dk[kind], then d.
-- Sections with push = true get Push to All and Save as Default.
-- noDefault = true: what makes an item itself (its art, its custom text
-- words, pin targets, tick lists); never saved as a default, and the Defaults
-- page shows it only to reset an old saved one.
-- adv = "<word>": a fine-tuning field; the editor draws it last in its block,
-- behind a "More <word> options" fold (UI\AD_EditorTabs.lua).

local ADDON, NS = ...
local Schema = {}
NS.Schema = Schema

Schema.VERSION = 1

-- Fields the store folds into others and then drops (Store.Normalize): a
-- string from before still carries them, a shipped layout pack too, so they
-- are known, never kept as they are.
Schema.RETIRED = { states = { waitForNoCharges = true, rechargeAlphaEnabled = true } }

-- An aura engine without the per-type art style (CustomAsset): options that
-- need it hide there.
NS.OldAuraEngine = NS.IsForever ~= true and Enum ~= nil
    and Enum.CustomAuraButtonDispelTypeTextureStyle ~= nil
    and Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset == nil
-- Live 12.1.0 has the art style but not the rest of 12.1.5's engine: no
-- applications window, the spell filter skipped on a unit's "wrong" side, no
-- re-read when a unit changes side, dispel textures removed by index, no
-- sound throttle. It keys on the build (12.1.5 = 120105), so it lifts itself.
do
    local toc = GetBuildInfo and select(4, GetBuildInfo()) or 0
    NS.AuraEngine1210 = NS.IsForever ~= true and toc >= 120000 and toc < 120105
end
NS.AuraAppWindow = not NS.AuraEngine1210

-- Takes one dispel texture off an engine button: 12.1.0 removes by index.
function NS.RemoveDispelTexture(b, t)
    local n = NS.AuraEngine1210 and b.GetDispelTypeTextureCount and b:GetDispelTypeTextureCount()
    if type(n) ~= "number" then
        b:RemoveDispelTypeTexture(t)
        return
    end
    for i = n, 1, -1 do
        if b:GetDispelTypeTexture(i) == t then b:RemoveDispelTypeTexture(i) end
    end
end

Schema.ICON_KINDS = { "spell", "item", "trinket", "timer", "totem", "aura", "ammo", "enchant", "special", "groupbuff",
    "stance" }
-- A reminder group (Drivers\AD_DriverReminders.lua) is a pulse window: its
-- members are reminder records, never icons.
Schema.GROUP_KINDS = { "cooldown", "aura", "reminder", "bar", "aurabar", "trinket" }
-- Creatable bar kinds; cooldown and aura bars carry rec.barMode ("duration" or
-- "stack"). The create UI hides swing where C_SwingTimer is missing, but the
-- kind stays valid everywhere, so sync never rewrites a record. Legacy "timer"
-- and "stack" (power) bars stay legal but cannot be created.
Schema.BAR_KINDS = { "cooldown", "aura", "swing", "resource", "health", "cast", "enchant", "range", "text", "texture",
    "wheel", "special", "sound", "cdmbar", "totembar" }
-- A text element's sources (rec.driver.source, Bars\AD_TextElement.lua): each
-- reads plain in combat or reaches the screen through a text sink only.
Schema.TEXT_SOURCES = { "static", "power", "health", "absorb", "name", "combo", "ammo", "petMood", "range", "clock",
    "spellCd", "spellCharges", "auraTime", "auraStacks", "rules", "custom", "spellText", "auraText", "proc" }
Schema.TEXT_SOURCE_LABELS = { static = "Words you type", power = "Your power", health = "Health",
    absorb = "Absorb shields", name = "Name",
    combo = "Combo points", ammo = "Ammo count", petMood = "Pet happiness", range = "Target range band",
    clock = "Time of day", spellCd = "A spell's cooldown", spellCharges = "A spell's charges",
    auraTime = "An aura's time left", auraStacks = "An aura's stacks", rules = "Custom rules",
    custom = "A Custom Icon or Bar's value", spellText = "A spell's custom text",
    auraText = "An aura's custom text", proc = "An Arc Proc's count" }
-- A text is for a spell or an aura: its value, or custom words shown on one
-- of its states, the states its icon glows on (rec.driver.when).
Schema.TEXT_SPELL_SOURCES = { "spellCd", "spellCharges", "spellText" }
Schema.TEXT_AURA_SOURCES = { "auraTime", "auraStacks", "auraText" }
Schema.TEXT_SPELL_WHEN = { "ready", "cooldown", "usable", "proc", "always" }
Schema.TEXT_SPELL_WHEN_LABELS = { ready = "When ready", cooldown = "While on cooldown", usable = "When usable",
    proc = "While its proc is up", always = "Always" }
Schema.TEXT_AURA_WHEN = { "up", "time", "missing", "always" }
Schema.TEXT_AURA_WHEN_LABELS = { up = "While the aura is up", time = "When little time is left",
    missing = "While the aura is missing", always = "Always" }
-- What a numeric source shows (power, health): the value, its maximum or the
-- percent; a rule-driven one: the stacks, the time left or both.
Schema.TEXT_SHOWS = { "current", "max", "percent" }
Schema.TEXT_SHOW_LABELS = { current = "Current value", max = "Maximum", percent = "Percent" }
Schema.TEXT_READOUTS = { "stacks", "left", "both" }
Schema.TEXT_READOUT_LABELS = { stacks = "The stacks", left = "The time left", both = "Both: stacks (time left)" }
-- A texture's sources (rec.driver.source, Bars\AD_TextureElement.lua): what
-- makes the picture active, and what a fill runs with. An aura's picture is
-- drawn by the game's aura engine, so it follows the aura in combat.
Schema.TEXTURE_SOURCES = { "aura", "spellCd", "rules", "power", "health" }
Schema.TEXTURE_SOURCE_LABELS = { aura = "An aura", spellCd = "A spell's cooldown", rules = "Custom triggers",
    power = "Your power", health = "Health" }
-- What a texture's rows offer, from its source and its look (Bars\AD_TextureElement.lua).
-- A proxy for several items, a layout or a default has no driver: it answers as an aura picture.
function Schema.TexR(rec, s, f)
    local S = NS.Store
    return S and S.Resolve(rec, s, f)
end
function Schema.TexSource(rec)
    local d = rec and rec.driver
    local s = d and d.source
    for _, v in ipairs(Schema.TEXTURE_SOURCES) do
        if v == s then return s end
    end
    return "aura"
end
function Schema.TexAura(rec) return Schema.TexSource(rec) == "aura" end
-- a value's picture: your power or a unit's health, as a fill or shown by a value
function Schema.TexValue(rec)
    local s = Schema.TexSource(rec)
    return s == "power" or s == "health"
end
function Schema.TexValueGate(rec)
    return Schema.TexValue(rec) and (Schema.TexR(rec, "texstate", "valShow") or "any") ~= "any"
end
function Schema.TexMode(rec) return Schema.TexR(rec, "texlook", "mode") or "show" end
function Schema.TexFills(rec)
    local m = Schema.TexMode(rec)
    return m == "fill" or m == "ring"
end
function Schema.TexByStacks(rec)
    return Schema.TexFills(rec) and Schema.TexStacked(rec) and Schema.TexR(rec, "texlook", "fillBy") == "stacks"
end
-- a source with a stack count: an aura's, or a custom item's own (its rules)
function Schema.TexStacked(rec)
    return Schema.TexAura(rec) or Schema.TexSource(rec) == "rules"
end
-- a cooldown on a spell with charges (the game's plain most, read now)
function Schema.TexChargeSpell(rec)
    local St = NS.Store
    local sid = St and rec and rec.driver and St.RecordSpellID(rec.driver)
    local ch = sid and C_Spell and C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(sid)
    local n = ch and ch.maxCharges
    return type(n) == "number" and not (issecretvalue and issecretvalue(n)) and n > 1
end
-- the count gate: an aura's stacks (a stack fill keeps "at least" through the
-- engine's own window, Forever and 12.1.5), or a cooldown's charges
function Schema.TexStackGate(rec)
    if Schema.TexAura(rec) then return not Schema.TexByStacks(rec) or NS.AuraAppWindow == true end
    -- a custom item's count is plain: any window, with or without a stack fill
    if Schema.TexSource(rec) == "rules" then return true end
    return Schema.TexSource(rec) == "spellCd" and rec and rec.driver and rec.driver.cdActive == "charges"
end
function Schema.TexStackBands(rec) return Schema.TexStacked(rec) and Schema.TexMode(rec) == "show" end
function Schema.TexBand(rec, k)
    return Schema.TexStackBands(rec) and (tonumber(Schema.TexR(rec, "texstate", "stackBands")) or 0) >= k
end
-- the time-left look: an aura's whole picture (its one duration binding is
-- free), or any look of a cooldown or a rule (our own frames)
function Schema.TexTimeLook(rec)
    if Schema.TexAura(rec) then return Schema.TexMode(rec) == "show" end
    return not Schema.TexValue(rec)
end
-- the time text's colours by the time left: every source with a time
function Schema.TexTimeText(rec) return not Schema.TexValue(rec) end
-- time step i of those is in use
function Schema.TexTimeStep(rec, i)
    return Schema.TexTimeText(rec) and Schema.TexR(rec, "texstate", "timeTextOn") == true
        and (tonumber(Schema.TexR(rec, "texstate", "timeTextCount")) or 1) >= i
end
-- a text on the picture is switched on (the stack count only on an aura's)
function Schema.TexAnyText(rec)
    if Schema.TexR(rec, "pictext", "ptTimeShow") == true and not Schema.TexValue(rec) then return true end
    return Schema.TexAura(rec) and Schema.TexR(rec, "pictext", "ptStkShow") == true
end
function Schema.TexMotion(rec)
    local m = Schema.TexR(rec, "texlook", "motion")
    return (m and m ~= "none") and m or nil
end
function Schema.TexMotionWords(rec)
    local m = Schema.TexMotion(rec)
    if m == "flash" then return "Flash down to opacity (%)" end
    if m == "bounce" then return "Bounce height (pixels)" end
    if m == "wobble" then return "Wobble (degrees)" end
    return "Motion size"
end
-- a cooldown picture's active state (rec.driver.cdActive, nil = ready)
Schema.TEXTURE_CD_ACTIVE = { "ready", "cooldown", "charges" }
Schema.TEXTURE_CD_ACTIVE_LABELS = { ready = "While it is ready", cooldown = "While it is on cooldown",
    charges = "At a charge count" }
-- a texture's count gate (texstate.stackShow): an aura's stacks or a
-- cooldown's charges, compared with the typed counts
Schema.TEXTURE_COUNT_OPS = { "from", "more", "exactly", "upto", "less", "between" }
Schema.TEXTURE_COUNT_OP_LABELS = { from = "at least", more = "more than", exactly = "exactly", upto = "at most",
    less = "less than", between = "between" }
-- Units a castbar can follow (rec.driver.unit): the three that fire cast events
-- and a change event of their own.
Schema.CAST_UNITS = { "player", "target", "focus" }
-- Units a health bar can follow (rec.driver.unit). Validity is schema-level,
-- like the kinds: a synced record keeps its unit, and the Add window offers
-- only the units this client has. No target-of-target: compound units fire no
-- health events, so a bar for one would have to poll.
Schema.HEALTH_UNITS = { "player", "target", "focus", "pet",
    "party1", "party2", "party3", "party4" }
-- A range bar's own bands (rec.driver.bands): the distances a check may use,
-- each read plain in combat on hostile targets (Bars\AD_RangeBar.lua maps them to
-- an item or an interact index), and how many bands and checks a bar keeps.
Schema.RANGE_YARDS = { 5, 10, 20, 28, 35, 40 }
Schema.RANGE_MAX_BANDS = 8
Schema.RANGE_MAX_CHECKS = 4
-- A swing bar's ability colours (rec.driver.swingColors): how many rules a bar
-- keeps, and the colour a new rule starts with.
Schema.SWING_COLOR_MAX = 8
Schema.SWING_COLOR_DEFAULT = { 1, 0.55, 0.15, 1 }
-- A resource bar's state rows (Bars\AD_ResColors.lua, Conditions > By State):
-- how many rows a bar keeps, how many spells one row names, how many aura
-- rows colour the fill (each holds an engine lane on its own rung), and the
-- colour a new row starts with.
Schema.RES_STATE_MAX = 12
Schema.RES_STATE_SPELLS = 8
Schema.RES_AURA_FILL_MAX = 4
Schema.RES_COLOR_DEFAULT = { 0.66, 0.42, 1, 1 }
-- a row's glow, sparse: its key -> the bar glow field that gives its default and range
Schema.RES_GLOW_KEYS = { speed = "barGlowSpeed", lines = "barGlowLines", th = "barGlowThickness",
    len = "barGlowLength", parts = "barGlowParticles", scale = "barGlowScale",
    intensity = "barGlowIntensity", xo = "barGlowXOffset", yo = "barGlowYOffset" }
-- A main-hand swing bar's next-swing abilities (rec.driver.swingAbilIDs and
-- their rank picks, swingAbilRanks): how many the editor's list adds, and the
-- highest rank a pick can name.
Schema.SWING_ABIL_MAX = 8
Schema.SWING_ABIL_MAX_RANK = 20
-- A reminder's triggers (rec.triggers on a reminder record, Store.CleanTriggers),
-- ArcUI v1's Cooldown Reminder list: when each fires, and the looks it can pick.
-- Every trigger reads a value that stays plain in combat (a cooldown shadow's
-- IsShown, your own cast's spell ID, a proc overlay's spell ID, a weapon
-- enchant's time left and charges, C_Spell.IsSpellUsable).
Schema.REMINDER_MAX_TRIGGERS = 5
Schema.REMINDER_TRIGGERS = { "on_use", "when_ready", "on_proc", "after_ready", "into_cooldown", "when_usable" }
-- Types only a spell reminder has: an item's use has no usable state to read.
Schema.REMINDER_SPELL_ONLY = { when_usable = true }
-- A weapon enchant reminder's own list (kind "enchant").
Schema.REMINDER_ENCHANT_TRIGGERS = { "enchant_missing", "enchant_expiring", "enchant_charges" }
Schema.REMINDER_TRIGGER_LABELS = { on_use = "On use (when cast)", when_ready = "When ready (cooldown done)",
    on_proc = "On proc (proc glow turns on)", after_ready = "N seconds after ready",
    into_cooldown = "N seconds after cast", enchant_missing = "When it's missing (falls off, or none is on)",
    enchant_expiring = "N seconds before it runs out", enchant_charges = "When N charges are left",
    when_usable = "When usable (can be cast now)" }
Schema.REMINDER_ANIMS = { "default", "fade", "no_fade", "flash", "zoom" }
Schema.REMINDER_ANIM_LABELS = { default = "Default (the reminder's)", fade = "Fade",
    no_fade = "No Fade (snap off)", flash = "Flash (urgent)", zoom = "Zoom (pop in + fade)" }
Schema.REMINDER_GLOWS = { "none", "pixel", "autocast", "button", "proc", "ants" }
Schema.REMINDER_GLOW_LABELS = { none = "None", pixel = "Pixel (marching dots)",
    autocast = "Autocast (sparkles)", button = "Button (action bar)", proc = "Proc (Blizzard)",
    ants = "Ants (border crawl)" }
Schema.REMINDER_GLOW_COLOR = { 0, 0.8, 1, 1 }
-- A reminder's own look (its Appearance tab): the per-pulse fields of the
-- group's `pulse` section. The overlap, the icon switch and the marker stay the
-- group's: they are about the whole window.
Schema.REMINDER_LOOK = { "cancelOnCast", "holdUntilCast", "pulseDuration", "size", "iconOpacity", "animStyle",
    "animFadeSmoothing", "animFlashSpeed", "animZoomStart", "animZoomPeak", "animZoomPopTime",
    "animZoomSettleTime" }

-- Custom Icons and Custom Bars (the `timer` icon kind and bar kind): rules on
-- rec.driver.rules (Store.CleanRules), run by Drivers\AD_DriverCustom.lua. Each
-- rule is WHEN (a trigger) -> only if (guards) -> THEN (an action). Every
-- trigger is an event the game keeps plain in combat: UNIT_COMBAT on you and
-- your pet, COMBAT_TEXT_UPDATE's type, your own casts, cooldown and usable
-- edges read off shadow Cooldowns, proc overlays, combat, target and totem
-- events, a condition's edge (r.cond, a Conditions key) and the item's own end.
Schema.CUSTOM_MAX_RULES = 8
-- a rule's spells: its trigger spell and up to 12 more (rule.spellIDs, the
-- trigger spell first, set only when there are two or more)
Schema.CUSTOM_RULE_MAX_SPELLS = 13
-- a timer's longest run, in seconds
Schema.CUSTOM_MAX_SECONDS = 7200
Schema.CUSTOM_SHOW_WHILE = { "timer", "stacks", "either", "always" }
Schema.CUSTOM_SHOW_WHILE_LABELS = { timer = "The timer runs", stacks = "Stacks are above 0",
    either = "The timer runs or stacks are above 0", always = "Always" }
-- a Custom Icon's Active while (Tracking > Timer and active)
Schema.CUSTOM_ACTIVE_WHILE_LABELS = { timer = "The timer runs", stacks = "It has stacks",
    either = "The timer runs or it has stacks", deck = "Its deck has a proc left", always = "Always" }
-- Deck mode (a Custom Icon's Tracking > Deck): a deck of cards holding some
-- procs, as the game deals some procs; its rules draw a card and count a proc,
-- and its Active while may follow the procs left (CUSTOM_DECK_SHOW_WHILE).
Schema.CUSTOM_DECK_ACTIONS = { "draw", "proc" }
Schema.CUSTOM_DECK_SHOW_WHILE = "deck"
Schema.CUSTOM_DECK_MAX_CARDS = 1000
-- Trigger groups, in the dropdown's order; each trigger lists in one group.
Schema.CUSTOM_TRIGGER_GROUPS = {
    { key = "spell", label = "Spells",
        list = { "cast", "cast_except", "cd_start", "cd_end", "spell_update", "usable_on", "usable_off", "proc_on", "proc_off" } },
    { key = "you", label = "You, in melee",
        list = { "dodge", "parry", "block", "miss", "hit", "crit", "absorb", "resist", "immune", "avoided" } },
    { key = "pet", label = "Your pet",
        list = { "pet_dodge", "pet_parry", "pet_block", "pet_hit", "pet_crit" } },
    { key = "text", label = "From the game's combat text",
        list = { "extra_attacks", "reactive", "health_low", "mana_low", "combo_points", "interrupted",
            "energize", "healed", "heal_crit" } },
    { key = "other", label = "Other",
        list = { "combat_start", "combat_end", "target_changed", "target_died", "totem_placed", "totem_gone", "ended", "chain" } },
    { key = "cond", label = "Conditions", list = { "cond_on", "cond_off" } },
}
-- Your attacks on the target (UNIT_COMBAT on "target"); listed while the
-- engine's CUSTOM_TARGET_FEEDBACK switch is on.
Schema.CUSTOM_TARGET_TRIGGERS = { "target_dodge", "target_parry", "target_block", "target_miss",
    "target_hit", "target_crit" }
Schema.CUSTOM_TRIGGER_LABELS = {
    cast = "You cast a spell", cast_except = "You cast any spell but these",
    cd_start = "A spell's cooldown started", cd_end = "A spell's cooldown ended",
    spell_update = "The game sent a spell update",
    usable_on = "A spell became usable", usable_off = "A spell stopped being usable",
    proc_on = "A proc glow started", proc_off = "A proc glow ended",
    dodge = "You dodged", parry = "You parried", block = "You blocked", miss = "An attack missed you",
    hit = "You were hit", crit = "You took a critical hit", absorb = "You absorbed an attack",
    resist = "You resisted a spell", immune = "You were immune", avoided = "You evaded, deflected or reflected",
    pet_dodge = "Your pet dodged", pet_parry = "Your pet parried", pet_block = "Your pet blocked",
    pet_hit = "Your pet was hit", pet_crit = "Your pet took a critical hit",
    extra_attacks = "You gained extra attacks", reactive = "A reactive ability lit up",
    health_low = "Your health is low", mana_low = "Your mana is low", combo_points = "Your combo points changed",
    interrupted = "Your cast was interrupted", energize = "You gained a resource",
    healed = "You were healed", heal_crit = "You took a critical heal",
    combat_start = "You entered combat", combat_end = "You left combat", target_changed = "Your target changed",
    target_died = "Your target died",
    totem_placed = "A totem was placed", totem_gone = "A totem is gone",
    ended = "This timer ended", chain = "Another Custom item's timer ended",
    target_dodge = "Your attack was dodged", target_parry = "Your attack was parried",
    target_block = "Your attack was blocked", target_miss = "Your attack missed",
    target_hit = "You hit the target", target_crit = "You crit the target",
    cond_on = "A condition turns on", cond_off = "A condition turns off",
    aura_gain = "An aura appears", aura_stack = "An aura gains a stack", aura_lost = "An aura drops",
}
Schema.CUSTOM_ACTIONS = { "start", "stop", "add", "remove", "set", "reset", "sound", "speak" }
Schema.CUSTOM_ACTION_LABELS = { start = "Start the timer", stop = "Stop the timer", add = "Add stacks",
    remove = "Remove stacks", set = "Set stacks", reset = "Reset the timer and stacks",
    sound = "Play a sound", speak = "Speak text", draw = "Draw a card", proc = "Count a proc" }
Schema.CUSTOM_START_MODES = { "restart", "extend", "idle" }
Schema.CUSTOM_START_MODE_LABELS = { restart = "Restart it", extend = "Extend it by the seconds",
    idle = "Only if it is not running" }
-- A set duration on an icon also ends on a cast while it runs (a toggle); a Custom
-- item's start keeps the three above, its own Stop action ends it.
Schema.OVERLAY_RECAST_MODES = { "restart", "extend", "idle", "end" }
Schema.OVERLAY_RECAST_LABELS = { restart = "Restart it", extend = "Extend it by the seconds",
    idle = "Only if it is not running", ["end"] = "End it" }
Schema.CUSTOM_COMBAT = { "any", "in", "out" }
Schema.CUSTOM_COMBAT_LABELS = { any = "In or out of combat", ["in"] = "In combat", out = "Out of combat" }
Schema.CUSTOM_TIMER_STATES = { "any", "running", "idle" }
Schema.CUSTOM_TIMER_STATE_LABELS = { any = "Running or not", running = "The timer is running",
    idle = "The timer is not running" }
-- The Sound item (bar kind "sound", Bars\AD_SoundItem.lua): rules on the same
-- engine whose only actions are a sound or a spoken line. Its triggers are the
-- Custom ones plus an aura's moments, which the game plays itself (r.unit,
-- r.auraIDs; Drivers\AD_AuraSounds.lua).
Schema.SOUND_TRIGGER_GROUPS = (function()
    local out = {}
    for _, g in ipairs(Schema.CUSTOM_TRIGGER_GROUPS) do
        -- it has no timer of its own to end
        local list = {}
        for _, k in ipairs(g.list) do
            if k ~= "ended" then list[#list + 1] = k end
        end
        out[#out + 1] = { key = g.key, label = g.label, list = list }
    end
    out[#out + 1] = { key = "aura", label = "Auras", list = { "aura_gain", "aura_stack", "aura_lost" } }
    return out
end)()
Schema.SOUND_ACTIONS = { "sound", "speak" }
Schema.SOUND_AURA_UNITS = { "player", "target", "focus", "pet" }
Schema.SOUND_AURA_UNIT_LABELS = { player = "You", target = "Your target", focus = "Your focus", pet = "Your pet" }

-- enchant: a weapon enchant, timed on the swipe; its sounds say applied and
-- fell off (NS.DriverEnchant).
-- special: a Special Aura (Core\AD_SpecialIcon.lua over NS.Special, retail
-- only): a deck's position on the stack text, its procs and chance on the
-- labels, "all procs used" or a running internal cooldown as the cooldown look.
-- stance: the stance you are in, or one stance lit while you are in it
-- (Drivers\AD_DriverStance.lua): in it is the ready look, not in it the
-- cooldown look. It has no swipe, sounds, count or timer.
local CD  = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true }
-- the ready look's grey out, both state tints and the ready glow: the
-- cooldown kinds and a stance icon (In the stance / Not in it)
local CDST = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true,
    stance = true }
-- the ready look's grey and tint, also an ammo icon's In stock
local READYLK = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true,
    stance = true, ammo = true }
-- the cooldown-driven sounds; a special icon's own pair is the proc edge
local USE_CD = { spell = true, item = true, trinket = true, timer = true, enchant = true, totem = true, stance = true }
local USE = { spell = true, item = true, trinket = true, timer = true, enchant = true, special = true }
local SP  = { spell = true }
-- the charges state's rows: a spell's charges, an Any totem icon's totems out
local SPT = { spell = true, totem = true }
-- the Can't use it look and the usable glow: spells, and items (while the
-- game says you can't use the item now, as Blizzard's buttons tint it)
local SPI = { spell = true, item = true }
-- what shows over a cooldown ("On this icon": an aura, a totem, a set
-- duration): spells, items, trinkets and a Custom Icon's aura; with aura
-- icons, the aura's look
local SPX = { spell = true, item = true, trinket = true, timer = true }
local AAX = { spell = true, aura = true, item = true, trinket = true, timer = true }
local AU  = { aura = true }
local TOT = { totem = true }
local AA  = { spell = true, aura = true }
local SPC = { special = true }
-- A tracker with a time when nothing can proc (def.noProcWindow) offers what its chance shows
-- then: on its icon, its bar and a text item showing it.
Schema.NOPROC_LABELS = { own = "0%, own color", same = "0%, same color", next = "The next chance" }
Schema.NoProcShows = function(rec)
    local SI = NS.SpecialIcon
    local def = rec and SI and SI.Def and SI.Def(rec)
    if not (def and def.noProcWindow == true) then return false end
    -- a text item shows one thing: only the one holding the chance
    if rec.barKind ~= "text" then return true end
    local t = rec.driver and rec.driver.template
    return type(t) == "string" and t:find("{chance}", 1, true) ~= nil
end
local TIM = { timer = true }
-- the aura's appear sound: aura icons, and a Custom Icon showing an aura
local AU_TIM = { aura = true, timer = true }
-- Every kind but aura: holder-only options (keep bright) mean nothing on an
-- engine-drawn aura button.
local NA  = { spell = true, item = true, trinket = true, timer = true, totem = true, ammo = true,
    enchant = true, special = true, stance = true }
-- Stack text: only kinds something writes a count for (spell charges, item and
-- ammo bag counts, aura applications, timer stacks, enchant charges, a deck's
-- position, a group buff's have / total, an Any totem icon's totems out).
-- Trinkets have none.
local STK = { spell = true, item = true, timer = true, aura = true, ammo = true, enchant = true, special = true,
    groupbuff = true, totem = true }
-- The two-state dim: the cooldown kinds, a group buff (someone lacks it /
-- everyone has it, Drivers\AD_DriverGroupBuff.lua) and a stance icon.
local CDGB = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true,
    groupbuff = true, stance = true }
-- The duration text: kinds with a time to count down (not ammo, not a group
-- buff: their text is a count).
local DUR = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true,
    aura = true }
-- The "while on cooldown" glow: the kinds with a cooldown bucket (a totem's
-- or enchant's is "missing", a stance icon's "not in it", worded apart).
local CDG = { spell = true, item = true, trinket = true, timer = true, special = true, totem = true, enchant = true,
    stance = true }
-- An ammo count: the ammo icon's stack text, a spell icon's ammo text.
local AMMO_CT = { ammo = true, spell = true }
-- The kinds whose custom texts follow their two states (the first two rows
-- of their Conditions table: ready / on cooldown, active / missing, ...).
local TWO = { spell = true, item = true, trinket = true, timer = true, totem = true, ammo = true,
    enchant = true, special = true, groupbuff = true, stance = true }
-- "Minutes and seconds" cutoffs in seconds, for icons and bars alike.
local ABBREV_VALUES = { 0, 120, 300, 600, 3600 }
local ABBREV_LABELS = { [0] = "Off", [120] = "Under 2 minutes", [300] = "Under 5 minutes",
    [600] = "Under 10 minutes", [3600] = "Under 1 hour" }
-- How the GCD and the wand's lock draw on a spell icon. Neither ever counts as
-- a real cooldown, so these are looks only.
local GCD_LOOKS = { "hidden", "edge", "swipe", "both" }
local GCD_LOOK_LABELS = { hidden = "Hidden", edge = "Edge only", swipe = "Swipe", both = "Swipe and edge" }
local GCD_SWIPE_DRAWN = { swipe = true, both = true }
-- Where a text sits (Core\AD_TextAnchor.lua): its own spot, or riding a named
-- frame, the action button holding a spell, or a Cooldown Manager icon (by
-- spell or by cooldown ID). The frame name, spells or "cd:<id>" ride in the
-- text's PinTarget field.
Schema.PIN_TO = { "own", "frame", "action", "cdm", "item" }
-- A resource bar's own look per power (a druid's forms), per spec, or with and
-- without a talent (Core\AD_Looks.lua). Its place, size and rules are the
-- bar's in every look.
Schema.LOOK_MODES = { "power", "spec", "talent" }
Schema.LOOK_SKIP = { size = true, frame = true, anchor = true, behavior = true, mouse = true }
Schema.PIN_LABELS = { own = "Its own spot", frame = "A named frame", action = "An action button",
    cdm = "A Cooldown Manager icon", item = "An Arc Auras icon or bar" }
-- An icon's own looks (Core\AD_OwnLooks.lua, rec.ownLooks): per kind, the
-- states one can take over and what each state has: a opacity, g grey out,
-- t tint, glow its glow switches in the states section (the first one shows
-- when a look turns the glow on and none is). An aura's Active look is drawn
-- by the game's button, which can't be restyled in combat, so an aura offers
-- only Missing; its "missing" glow is the Missing glows, which a look can only
-- turn off. The conditions are ones the game lets us read in combat.
Schema.OWN_LOOK_CONDITIONS = { "inCombat", "outOfCombat", "hasTarget", "noTarget", "targetHostile",
    "targetDead", "solo", "raid", "instance", "encounter", "mounted", "stealthed" }
Schema.OWN_LOOK_MAX = 30
-- The spell's states a look of a spell, item or trinket icon can also wait
-- for (combined triggers: "Ready and out of range"), read off the icon's own
-- state, never the game.
Schema.OWN_LOOK_STATE_PARTS = { "ready", "recharge", "cooldown", "unusable", "nomana", "range" }
Schema.OWN_LOOK_STATE_KINDS = { spell = true, item = true, trinket = true }
do
    local function St(glow, a, g, t) return { a = a ~= false, g = g ~= false, t = t ~= false, glow = glow } end
    local READY = St({ "readyGlow", "usableGlow" })
    local COOLDOWN = St({ "cooldownGlow" })
    local PLAIN = St(nil)
    Schema.OWN_LOOK_STATES = {
        spell = { ready = READY, recharge = St({ "rechargeGlow" }), cooldown = COOLDOWN, unusable = St({ "unusableGlow" }),
            nomana = St({ "nomanaGlow" }), range = St({ "rangeGlow" }), toggle = St({ "toggleGlow" }) },
        item = { ready = READY, cooldown = COOLDOWN, unusable = St({ "unusableGlow" }), out = St({ "outGlow" }) },
        trinket = { ready = READY, cooldown = COOLDOWN, out = St({ "outGlow" }) },
        ammo = { ready = St({ "stockGlow" }, true, false, false), out = St({ "outGlow" }) },
        timer = { active = St({ "readyGlow" }), inactive = COOLDOWN, idle = St({ "idleGlow" }) },
        totem = { active = St({ "readyGlow" }), missing = COOLDOWN },
        enchant = { active = St({ "readyGlow" }), missing = COOLDOWN, noweapon = St({ "noWeaponGlow" }) },
        special = { ready = St({ "readyGlow" }), cooldown = COOLDOWN },
        groupbuff = { lacking = St(nil, true, false, false), covered = St(nil, true, true, false) },
        stance = { active = St({ "readyGlow" }), inactive = COOLDOWN },
        aura = { missing = St({ "missing" }) },
    }
end
-- The classes that shoot a wand; the wand rows show only there.
local WAND_CLASSES = { PRIEST = true, MAGE = true, WARLOCK = true }

local GK_CD = { cooldown = true }
local GK_AU = { aura = true }
local GK_RM = { reminder = true }

local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

-- What an icon override's number is. Spell, item and icon file IDs overlap, so
-- each `<x>Icon` has an `<x>IconFrom` beside it and nothing is guessed. Icon ID
-- is the default: the tooltip shows icon IDs, and any art has one.
local ICON_FROM = { "icon", "spell", "item" }
local ICON_FROM_LABELS = { icon = "Icon ID", spell = "Spell ID", item = "Item ID" }

-- Glow styles for all four glows (ready, proc, usable, aura active): procloop
-- is the proc glow without its opening burst, ants Blizzard's marching ants,
-- flash the Cooldown Manager's flash, redflash the action bar's blinking red
-- (white keeps its own red); barcheck the bars' gold frame while a button is
-- on (queued, attacking, repeating), barattack that frame with the red frame
-- blinking, as Attack and Auto Shot show. The attack blink and the bars'
-- frames run at Blizzard's fixed pace, so Speed shows only for
-- GLOW_SPEED_STYLES; ants and proc keep Blizzard's pace at their default
-- speed (Factory.GlowLoopTime).
local GLOW_STYLES = { "button", "pixel", "autocast", "proc", "procloop", "ants", "flash", "redflash",
    "barcheck", "barattack", "pandemic" }
local PROC_GLOW_STYLES = { "proc", "procloop", "button", "pixel", "autocast", "ants", "flash", "redflash",
    "barcheck", "barattack", "pandemic" }
-- The aura active glow never opens with a burst, so Proc already draws the loop
-- alone there and its twin would only repeat it.
local AURA_GLOW_STYLES = { "button", "pixel", "autocast", "proc", "ants", "flash", "redflash", "barcheck", "barattack",
    "pandemic" }
local GLOW_STYLE_LABELS = { button = "Button", pixel = "Pixel", autocast = "Autocast",
    proc = "Proc", procloop = "Proc loop (no burst)", ants = "Marching ants",
    flash = "Cooldown Manager flash", redflash = "Action bar red flash",
    barcheck = "Action bar yellow", barattack = "Action bar red and yellow", pandemic = "Pandemic border" }
local GLOW_SPEED_STYLES = { button = true, pixel = true, autocast = true, flash = true, redflash = true,
    ants = true, proc = true, procloop = true }
-- The styles a glow's size reaches: autocast's particles, and the button and
-- proc glows scaled whole (Factory StartLane).
local GLOW_SIZE_STYLES = { autocast = true, button = true, proc = true, procloop = true }
Schema.GLOW_SIZE_STYLES = GLOW_SIZE_STYLES

-- What lights the warning glow (Drivers\AD_DriverWarn.lua). Ammo counts and pet
-- happiness are plain in combat; pet health is secret, so a curve sets that
-- glow's opacity instead of a comparison.
Schema.WARN_WHEN = { "ammo", "petHealth", "petMood" }
Schema.WARN_WHEN_LABELS = { ammo = "Ammo is low", petHealth = "Pet health is low",
    petMood = "Pet is not happy" }
-- The warning chip shows for the classes with ammo or a pet to warn about; on
-- retail the three classes with a lasting pet (a death knight's is Unholy's).
Schema.WARN_CLASSES = NS.IsForever == true and { HUNTER = true, WARLOCK = true }
    or { HUNTER = true, WARLOCK = true, DEATHKNIGHT = true }
-- Retail has no ammo or pet happiness: only pet health warns there.
local function ForeverWarn() return NS.IsForever == true end
Schema.WARN_WHEN_IF = { ammo = ForeverWarn, petMood = ForeverWarn }

-- The toggle glow's rows show on a spell icon whose spell toggles: Shoot,
-- Auto Shot, melee Attack or a pet spell that can autocast
-- (Drivers\AD_DriverToggle.lua).
local function ToggleShows(rec)
    local DT = NS.DriverToggle
    return DT ~= nil and DT.IsToggle ~= nil and DT.IsToggle(rec)
end

-- The game's Assisted Combat suggestion (retail; Drivers\AD_DriverAssist.lua).
local function AssistShows()
    return NS.IsForever ~= true and C_AssistedCombat ~= nil
end

-- A next-swing ability (Heroic Strike, Cleave, Maul, Raptor Strike; WoW Forever).
local function QueueShows(rec)
    local DT = NS.DriverToggle
    return DT ~= nil and DT.Kind ~= nil and DT.Kind(rec) == "queue"
end
Schema.QueueShows = QueueShows

-- The Recharging rows show on a spell icon whose spell has charges
-- (Drivers\AD_DriverCooldown.lua IsCharge).
local function ChargeShows(rec)
    local D = NS.DriverCooldown
    return D ~= nil and D.IsCharge ~= nil and D.IsCharge(rec)
end

-- A Custom Icon showing a spell's cooldown while its timer is idle: its Ready
-- state (Drivers\AD_DriverCustom.lua).
local function CdShows(rec)
    return rec ~= nil and rec.kind == "timer" and type(rec.driver) == "table" and rec.driver.cdOn == true
end
Schema.CustomCdShows = CdShows

-- An aura icon's appear sound, and a Custom Icon's while it shows an aura.
local function AuraSoundShows(rec)
    if rec == nil or rec.kind == "aura" then return true end
    local ov = type(rec.driver) == "table" and rec.driver.overlay
    if rec.kind == "timer" then return type(ov) == "table" and ov.on == true end
    -- a cooldown icon's aura on the icon (DriverAura ButtonOver)
    local DA = NS.DriverAura
    return DA ~= nil and DA.ButtonOver ~= nil and DA.ButtonOver(rec) == true
end
-- a cooldown icon's aura also gains stacks and drops (a Custom Icon's only appears)
local AU_CD = { aura = true, spell = true, item = true, trinket = true }
-- a cooldown icon that can carry an aura, and the rows that need one on it
local CD_AURA = { spell = true, item = true, trinket = true }
local function ButtonOverShows(rec)
    if rec == nil or rec._adDefaults then return true end
    local DA = NS.DriverAura
    return DA ~= nil and DA.ButtonOver ~= nil and DA.ButtonOver(rec) == true
end

-- The switch the time text's style rows wait for: Duration text, or on a
-- cooldown icon with an aura on it Aura time left, which wears the same style.
local DURATION_ON = { field = "durationText", orShows = function(rec)
    return rec ~= nil and SPX[rec.kind] == true and ButtonOverShows(rec)
        and NS.Store.Resolve(rec, "text", "auraTime") ~= false
end }
-- ... and the stack text's: Stack text, or Aura stacks on a cooldown icon with an aura on it.
local STACK_ON = { field = "stackText", orShows = function(rec)
    return rec ~= nil and SPX[rec.kind] == true and ButtonOverShows(rec)
        and NS.Store.Resolve(rec, "text", "auraStacks") ~= false
end }
-- The rows only an aura's own count has: an aura icon, or any icon with an aura on it.
local function AuraCountShows(rec)
    return rec == nil or rec.kind == "aura" or ButtonOverShows(rec)
end
-- A trinket has a count only from an aura on it.
local STK_LOOK = { trinket = true }
for k in pairs(STK) do STK_LOOK[k] = true end
local function StackLookShows(rec)
    return rec == nil or rec.kind ~= "trinket" or ButtonOverShows(rec)
end
-- The shared size, colour and place draw nothing once the aura's text has its
-- own look and the icon's own number has a spot apart: their rows go.
local function DurationSpotShows(rec)
    if rec == nil or rec._adDefaults or SPX[rec.kind] ~= true then return true end
    local F = NS.Factory
    return not (NS.Store.Resolve(rec, "text", "auraTimeOwn") == true and F ~= nil and F.CdNumOn ~= nil and F.CdNumOn(rec))
end
local function StackSpotShows(rec)
    if not StackLookShows(rec) then return false end
    if rec == nil or rec._adDefaults or rec.kind ~= "spell" then return true end
    local R = NS.Store.Resolve
    return not (R(rec, "text", "auraStacksOwn") == true and R(rec, "text", "chargeTextOwn") == true and ButtonOverShows(rec))
end

-- A cooldown icon's own look while its aura is down: only while the aura's
-- look covers it (not Only its glows, not at 0%).
local function AuraCovers(rec)
    local F = NS.Factory
    return rec == nil or (F ~= nil and F.AuraCovers ~= nil and F.AuraCovers(rec) == true)
end

-- "Show only when little time is left" needs the icon's own button.
local function TimeGateShows(rec)
    local DA = NS.DriverAura
    return DA ~= nil and DA.TimeGateOK ~= nil and DA.TimeGateOK(rec)
end

-- The stacks state: the same icons as the time gate (DriverAura.CountGateOK).
local function CountGateShows(rec)
    local DA = NS.DriverAura
    return DA ~= nil and DA.CountGateOK ~= nil and DA.CountGateOK(rec)
end

-- The charges state: spell icons whose spell has charges (DriverAura.ChargeGateOK).
local function ChargeCountShows(rec)
    local DA = NS.DriverAura
    return DA ~= nil and DA.ChargeGateOK ~= nil and DA.ChargeGateOK(rec)
end
Schema.ChargeCountShows = ChargeCountShows
Schema.CountGateShows = CountGateShows

-- What a count state's look leaves showing at opacity 0. The texts alone: not
-- on a cooldown icon an aura draws over, its countdown sits under the aura.
Schema.COUNT_KEEP_LABELS = { none = "Nothing", labels = "Custom texts", texts = "All texts", rest = "All but the art" }
Schema.COUNT_KEEP_IF = { texts = function(rec)
    local DA = NS.DriverAura
    return not (DA ~= nil and DA.ButtonOver ~= nil and DA.ButtonOver(rec) == true)
end }

-- Hide swipe and countdown on count state `pre` (sec, n its slot): offered where
-- it can be drawn (DriverAura.SwipeHideOK / StackSwipeOK) and the state leaves a
-- swipe or a countdown to hide.
function Schema.CountSwipeGate(sec, pre, n)
    local stacks = sec == "auraActive"
    return function(rec)
        if not (stacks and CountGateShows or ChargeCountShows)(rec) then return false end
        local DA, Store = NS.DriverAura, NS.Store
        local ok
        if stacks then ok = DA.StackSwipeOK(rec, n) else ok = DA.SwipeHideOK(rec) end
        if not ok then return false end
        if (tonumber(Store.Resolve(rec, sec, pre .. "Alpha")) or 1) > 0 then return true end
        local keep = Store.Resolve(rec, sec, pre .. "Keep")
        return keep == "rest" or keep == "texts"
    end
end

-- A count state's rule: when it holds.
Schema.COUNT_RULES = { "any", "least", "most", "exactly", "between" }
Schema.COUNT_RULE_LABELS = { any = "Any count", least = "At least", most = "At most", exactly = "Exactly",
    between = "Between" }

-- A bar in a Bar Group: its size and direction are the group's.
function Schema.NotInBarGroup(rec)
    local Store = NS.Store
    return not (rec and rec.type == "bar" and rec.id and Store and Store.BarGroupOf and Store.BarGroupOf(rec.id))
end

-- The ammo count's own threshold colours show with the text that carries the
-- count: the ammo icon's stack text, a spell icon's ammo text.
function Schema.AmmoCountShown(rec)
    local Store = NS.Store
    if not (rec and Store) then return false end
    if rec.kind == "ammo" then return Store.Resolve(rec, "text", "stackText") ~= false end
    return NS.IsForever == true and Store.Resolve(rec, "text", "ammoText") == true
        and (Store.Resolve(rec, "text", "countSource") or "ammo") == "ammo"
end

-- An item worn in a slot (a trinket, a ring): its instant info names the slot.
function Schema.Wearable(iid)
    local GI = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (iid and GI) then return false end
    local loc = select(4, GI(iid))
    if type(loc) ~= "string" or (issecretvalue and issecretvalue(loc)) then return false end
    return loc ~= "" and loc ~= "INVTYPE_NON_EQUIP" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

-- While equipped joins an item's Show pick when the item is worn in a slot,
-- and on a page for many items (defaults, a selection), where it reaches the
-- worn ones only. Never on a several-item icon.
function Schema.WornPick(rec)
    if not (rec and rec.kind == "item") then return false end
    local d = rec.driver or {}
    if type(d.itemIDs) == "table" or d.category ~= nil then return false end
    if d.itemID == nil then return true end
    return Schema.Wearable(d.itemID)
end

-- A text's own strata (Core\AD_TextAnchor.lua TA.Strata): "inherit" draws it
-- with the other texts. Never on a text the game's aura button draws.
Schema.TEXT_STRATA = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }

-- Hidden while the text is pinned to another frame (it draws over that one),
-- and for `under` (a spell's countdown) while an aura overlay's button covers
-- the spell's look.
-- "Icon while the aura is up": an item's or trinket's aura always wears the
-- aura's own picture, so there it only picks the picture of a set duration or totem time.
function Schema.OverlayArtShows(rec)
    if not (rec and (rec.kind == "item" or rec.kind == "trinket")) then return true end
    local ov = type(rec.driver) == "table" and rec.driver.overlay
    if type(ov) ~= "table" then return false end
    return ov.source == "cast" or ov.source == "totem" or ov.totem == true
end

function Schema.TextStrataShows(rec, sec, pinKey, under)
    local Store, TA, D = NS.Store, NS.TextAnchor, NS.DriverAura
    if not (rec and Store) then return true end
    if under and D and D.ButtonOver and D.ButtonOver(rec) == true then return false end
    if pinKey and TA and TA.Pinned(Store.Resolve(rec, sec, pinKey)) then return false end
    return true
end

-- An aura icon's custom text takes a strata only on its holder: one on the
-- live button or with the missing look keeps that place.
function Schema.LabelStrataShows(rec, suf)
    if not Schema.TextStrataShows(rec, "label", "labelPinTo" .. suf) then return false end
    local F = NS.Factory
    if rec and rec.kind == "aura" and F and F.LabelOnButton then
        return not (F.LabelOnButton(rec, suf) or F.LabelWithMissing(rec, suf))
    end
    return true
end

-- A totem icon set to one totem by its spell: it has one buff to be out of
-- range of. A slot icon holds whatever lands in its slot.
-- A totem bar that counts its totems out: by spell, Which one: Any (a First /
-- Second pick times one totem and has no count).
function Schema.TotemBarCounts(rec)
    local d = rec and rec.barKind == "totembar" and type(rec.driver) == "table" and rec.driver
    if not (d and tonumber(d.spellID)) then return false end
    local w = tonumber(d.which)
    return not (w and w >= 1 and w <= 4)
end

function Schema.TotemBySpell(rec)
    if not (rec and rec.kind == "totem" and type(rec.driver) == "table") then return false end
    return tonumber(rec.driver.spellID) ~= nil
end

-- A slot icon (a totem or guardian slot, no spell), whose empty slot shows
-- its Empty slot art.
function Schema.TotemSlotArt(rec)
    return rec ~= nil and rec.kind == "totem" and type(rec.driver) == "table" and not Schema.TotemBySpell(rec)
end

-- The Out of range look: a totem by its spell, or on Forever a shaman's slot
-- icon (it watches whichever totem is in its slot, Drivers\AD_TotemRange.lua).
function Schema.TotemRangeable(rec)
    if Schema.TotemBySpell(rec) then return true end
    if not (NS.IsForever == true and rec and rec.kind == "totem" and type(rec.driver) == "table") then return false end
    local _, cls = UnitClass("player")
    return cls == "SHAMAN"
end

-- Icon shapes: width over height. Picking one sets both sizes (whole units,
-- the layout snaps them to pixels) and crops the picture to them.
Schema.SHAPES = { square = 1, cropped = 1.25, wide = 1.5, strip = 2, tall = 2 / 3, column = 0.5 }
Schema.SHAPE_KEYS = { "custom", "square", "cropped", "wide", "strip", "tall", "column" }
Schema.SHAPE_LABELS = { custom = "Custom", square = "Square (1:1)", cropped = "Cropped (5:4)",
    wide = "Wide (3:2)", strip = "Strip (2:1)", tall = "Tall (2:3)", column = "Column (1:2)" }

-- section: "position" (an icon's own size) or "arrangement" (a group's icons).
-- The long side stays, so a pick never grows the icon: a tall shape keeps it
-- as the height, any other as the width.
function Schema.PickShape(rec, section, v)
    local S, ratio = NS.Store, Schema.SHAPES[v]
    if not (S and ratio) then return end
    local w = tonumber(S.Resolve(rec, section, "iconWidth")) or 0
    if w <= 0 then w = 36 end
    local h = tonumber(S.Resolve(rec, section, "iconHeight")) or 0
    if h <= 0 then h = w end
    local long = math.max(w, h)
    if ratio >= 1 then
        w, h = long, math.max(8, math.floor(long / ratio + 0.5))
    else
        w, h = math.max(8, math.floor(long * ratio + 0.5)), long
    end
    S.SetOverride(rec, section, "iconWidth", w)
    S.SetOverride(rec, section, "iconHeight", h)
    if section == "arrangement" then
        S.SetOverride(rec, "arrangement", "cropIcons", true)
    else
        S.SetOverride(rec, "appearance", "cropToShape", true)
    end
end

-- A width typed under a shape keeps it: the height follows.
function Schema.ShapeWidth(rec, section, v)
    local S = NS.Store
    local ratio = S and Schema.SHAPES[S.Resolve(rec, section, "iconShape")]
    v = tonumber(v) or 0
    if not ratio or v <= 0 then return end
    -- a tall shape's height can pass the slider's end: it stops there
    local fam = (section == "arrangement") and Schema.iconGroup or Schema.icon
    local hdef = fam and fam[section] and fam[section].fields.iconHeight
    local h = math.max(8, math.floor(v / ratio + 0.5))
    if hdef and hdef.max and h > hdef.max then h = hdef.max end
    S.SetOverride(rec, section, "iconHeight", h)
end

-- A height of its own is no named shape.
function Schema.ShapeCustom(rec, section)
    local S = NS.Store
    if S and S.Resolve(rec, section, "iconShape") ~= "custom" then
        S.SetOverride(rec, section, "iconShape", "custom")
    end
end

-- Which edges a crop cuts: "wide" (top and bottom), "tall" (the sides) or
-- nil (square, or no crop of this record's own). section "arrangement": a
-- group's icons; else the icon's own crop, which the group's replaces while
-- it crops with the group (Factory.CropFocus).
function Schema.CropAxis(rec, section)
    local S, F = NS.Store, NS.Factory
    if not (rec and S) then return nil end
    local src, sec
    if section == "arrangement" then
        if S.Resolve(rec, "arrangement", "cropIcons") ~= true then return nil end
        src, sec = rec, "arrangement"
    elseif S.Resolve(rec, "appearance", "cropToShape") == true then
        local g = rec.groupId and S.Get and S.Get(rec.groupId)
        if g and S.Resolve(rec, "position", "useGroupScale") ~= false then
            src, sec = g, "arrangement"
        else
            src, sec = rec, "position"
        end
    else
        if F and F.CropsToShape and F.CropsToShape(rec) then return nil end
        local ar = tonumber(S.Resolve(rec, "appearance", "aspectRatio")) or 1
        return (ar > 1 and "wide") or (ar < 1 and "tall") or nil
    end
    -- 0 is the base size
    local w = tonumber(S.Resolve(src, sec, "iconWidth")) or 0
    local h = tonumber(S.Resolve(src, sec, "iconHeight")) or 0
    if w <= 0 then w = 36 end
    if h <= 0 then h = 36 end
    return (w > h and "wide") or (h > w and "tall") or nil
end

-- The part of the picture a crop keeps, worded for the edges it cuts.
Schema.FOCUS_KEYS = { "start", "middle", "end" }
Schema.FOCUS_LABELS = {
    wide = { start = "Top", middle = "Middle", ["end"] = "Bottom" },
    tall = { start = "Left", middle = "Middle", ["end"] = "Right" },
}
local function FocusLabels(section)
    return function(rec) return Schema.FOCUS_LABELS[Schema.CropAxis(rec, section) or "wide"] end
end
local function FocusShows(section)
    return function(rec) return Schema.CropAxis(rec, section) ~= nil end
end

-- Shapes an icon can be cut to (Factory.MaskOf: its own, else its group's).
Schema.MASK_KEYS = { "none", "rounded", "circle", "diamond", "hexagon" }
Schema.MASK_LABELS = { none = "Square", rounded = "Rounded square", circle = "Circle", diamond = "Diamond",
    hexagon = "Hexagon" }

-- one tooltip for the row on every tier and the Settings switch
local PING_DESC = "A ping on a spell, item or trinket icon tells your group how its cooldown stands. Off: the ping goes to the world behind it."

-- Hide lower glows on trigger pre's glow: offered only where every glow under
-- it can be told apart in combat (Drivers\AD_GlowOrder.lua).
function Schema.HideLowerGate(pre, also)
    return function(rec)
        if also and not also(rec) then return false end
        local GO = NS.GlowOrder
        return GO == nil or GO.BlockedKey(rec, pre) == nil
    end
end

Schema.icon = {
    appearance = { push = true, inherit = true, fields = {
        -- skin: a Masque skin draws it (Core\AD_Skins.lua); its row steps aside
        zoom  = { d = 0.08, t = "num", min = 0, max = 0.4, label = "Icon zoom", skin = true },
        -- On: the picture is cropped from the icon's own width and height
        -- (Factory IconTexCoords), so no size stretches it; the hand crop goes.
        cropToShape = { d = false, t = "bool", label = "Crop the picture to the icon's shape",
            desc = "The picture keeps its shape at any width and height: its edges are cropped, never stretched." },
        aspectRatio = { d = 1, t = "num", min = 0.25, max = 2.5, label = "Aspect ratio",
            dep = { field = "cropToShape", value = false } },
        cropFocus = { d = "middle", t = "enum", values = Schema.FOCUS_KEYS, labels = Schema.FOCUS_LABELS.wide,
            labelsFn = FocusLabels("appearance"), showIf = FocusShows("appearance"),
            label = "Part of the picture shown", desc = "Which part of the picture stays when its edges are cropped." },
        -- the Cooldown Manager's own art round the picture (Core\AD_Skins.lua
        -- CDM_PLAN): it takes the place of our shape, padding, border and shadow
        cdmLook = { d = false, t = "bool", label = "Cooldown Manager look",
            desc = "The icon as the game's Cooldown Manager draws it: its rounded corners, its border and shadow, and its swipe." },
        iconMask = { d = "none", t = "enum", values = Schema.MASK_KEYS, labels = Schema.MASK_LABELS,
            label = "Cut the icon to", skin = true,
            desc = "The picture, border, swipe, shadow and glows follow the shape." },
        alpha = { d = 1.0,  t = "num", min = 0.1, max = 1, label = "Base alpha" },
        -- Shrinks the art inside the frame; border and swipe insets follow it.
        padding = { d = 0, t = "int", min = 0, max = 20, label = "Icon padding", skin = true },
        -- dep: the options panel hides the row unless the named field resolves
        -- to the wanted value (default true). In a list every entry must pass;
        -- nonempty gates on a non-empty text.
        borderEnabled = { d = true, t = "bool", label = "Border", skin = true },
        borderColor = { d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Border color", dep = { field = "borderEnabled" },
            skin = true },
        borderThickness = { d = 2, t = "int", min = 1, max = 20, label = "Border thickness", dep = { field = "borderEnabled" },
            skin = true },
        borderInset = { d = 0, t = "int", min = -20, max = 20, label = "Border offset", dep = { field = "borderEnabled" },
            skin = true },
        -- Aura icons: the engine colours the border through the button's own
        -- dispel-type textures. No Lua reads the type, so it works in combat.
        dispelBorder = { d = false, t = "bool", kinds = AU, newAuraEngine = true, label = "Border colour by dispel type",
            desc = "While the aura is up, its border takes the game's color for its type: Magic, Curse, Disease or Poison. Others keep the border color." },
        -- the engine draws either: our strips in the type's colour, or its own
        -- debuff border art for the type
        dispelBorderStyle = { d = "arc", t = "enum", values = { "arc", "game" }, kinds = AU, newAuraEngine = true,
            labels = { arc = "Arc Auras border", game = "The game's debuff border" },
            label = "Dispel border look", dep = { field = "dispelBorder" } },
        borderClassColor = { d = false, t = "bool", label = "Border in your class color", dep = { field = "borderEnabled" },
            skin = true },
        -- the border's colour turns grey whenever the art is desaturated
        borderFollowsGrey = { d = false, t = "bool", label = "Border greys with the icon", dep = { field = "borderEnabled" },
            skin = true },
        shadowEnabled = { d = false, t = "bool", label = "Icon shadow", skin = true,
            desc = "The Cooldown Manager's soft shadow frame around the icon art." },
        shadowSize = { d = 1, t = "num", min = 0.1, max = 3, step = 0.05, fmt = "%g",
            label = "Shadow size", dep = { field = "shadowEnabled" }, skin = true },
        forceHideIcon = { noDefault = true, inherit = false, d = false, t = "bool", label = "Hide icon art" },
        customIconFrom = { noDefault = true, inherit = false, d = "icon", t = "enum", values = ICON_FROM, labels = ICON_FROM_LABELS,
            label = "Custom icon from" },
        customIcon = { noDefault = true, inherit = false, d = 0, t = "id", label = "Custom icon ID" },
        -- an empty slot icon's art: the totem icon, your own, or on Forever
        -- the totem bar's element squares or a Call spell's icon per element
        -- (retail slots hold any guardian, not an element)
        totemEmptyArt = { noDefault = true, inherit = false, d = "totem", t = "enum",
            values = { "totem", "squares", "calls", "custom" },
            labels = { totem = "Totem icon", squares = "Totem bar squares", calls = "Call spells", custom = "Custom" },
            valueIf = { squares = function() return NS.IsForever == true end, calls = function() return NS.IsForever == true end },
            label = "Empty slot art", showIf = function(rec) return Schema.TotemSlotArt(rec) end },
        totemEmptyIcon = { noDefault = true, inherit = false, d = 0, t = "id", label = "Empty slot icon ID",
            dep = { field = "totemEmptyArt", value = "custom" }, showIf = function(rec) return Schema.TotemSlotArt(rec) end },
        -- Toggled spells (aspects, stances, ranked-realm auras): the icon
        -- copies the art of the action button holding the spell, such as the
        -- active swirl or Auto Shot's bow, so no list of toggles is needed. Off
        -- pins the spell's own art. On by default, unlike most options.
        activeArt = { inherit = false, d = true, t = "bool", kinds = SP, label = "Show active art while toggled on" },
        keepBright = { inherit = false, d = false, t = "bool", kinds = NA, label = "Keep bright" },
        keepBrightAllowDesat = { inherit = false, d = false, t = "bool", kinds = NA, label = "Keep bright: allow desaturation", dep = { field = "keepBright" } },
    } },
    -- A nudge and size that never change the icon's grid cell or drop math: the
    -- frame is offset around its slot center. Size 0 = auto (cell / 36).
    position = { push = true, fields = {
        offsetX = { d = 0, t = "int", min = -50, max = 50, label = "Offset X" },
        offsetY = { d = 0, t = "int", min = -50, max = 50, label = "Offset Y" },
        -- A group member follows its group's icon scale and size until Use
        -- group scale is off; then, and on free icons, these apply (0 = base
        -- size, times the scale). groupOnly: the switch shows only in a group;
        -- unlessFree: the rest always show on a free icon. Shown under
        -- Appearance > Size.
        useGroupScale = { d = true, t = "bool", groupOnly = true, label = "Use group scale" },
        iconScale = { d = 1, t = "num", min = 0.25, max = 4, label = "Icon scale",
            dep = { field = "useGroupScale", value = false, unlessFree = true } },
        -- Shape: width and height in one pick, the picture cropped to them
        -- (Schema.PickShape); width then keeps the shape, height makes it Custom.
        iconShape = { inherit = false, d = "custom", t = "enum", values = Schema.SHAPE_KEYS, labels = Schema.SHAPE_LABELS,
            label = "Shape", desc = "Sets width and height together and crops the picture to fit.",
            dep = { field = "useGroupScale", value = false, unlessFree = true },
            onSet = function(rec, v) Schema.PickShape(rec, "position", v) end },
        iconWidth = { d = 0, t = "int", min = 0, max = 200, label = "Width (0 = the group's size)",
            labelFn = function(r) return (r and not r.groupId) and "Width (0 = 36)" or nil end,
            dep = { field = "useGroupScale", value = false, unlessFree = true },
            onSet = function(rec, v) Schema.ShapeWidth(rec, "position", v) end },
        iconHeight = { d = 0, t = "int", min = 0, max = 200, label = "Height (0 = the group's size)",
            labelFn = function(r) return (r and not r.groupId) and "Height (0 = 36)" or nil end,
            dep = { field = "useGroupScale", value = false, unlessFree = true },
            onSet = function(rec) Schema.ShapeCustom(rec, "position") end },
        strata = { adv = "frame", d = "AUTO", t = "enum",
            values = { "AUTO", "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" },
            label = "Frame strata" },
        frameLevel = { adv = "frame", d = 0, t = "int", min = 0, max = 50, label = "Frame level bump" },
    } },
    states = { push = true, inherit = true, fields = {
        readyAlpha    = { d = 1.0,  t = "num", min = 0, max = 1, label = "Ready alpha" },
        -- Not on ammo icons: they never have a cooldown. A group buff's is
        -- "everyone has it", hidden until the user shows it; a stance icon's
        -- is "not in it", dimmed and greyed so the stance you are in stands out.
        cooldownAlpha = { d = 1.0, dk = { groupbuff = 0, stance = 0.6 }, t = "num", min = 0, max = 1, kinds = CDGB,
            label = "On cooldown alpha" },
        -- On cooldown's opacity can wait for the last seconds: a step curve on
        -- the cooldown's own duration object (Factory.SetState), so no length.
        cooldownAlphaTimed = { d = false, t = "bool", kinds = SP, label = "On cooldown opacity starts near the end",
            desc = "On cooldown's opacity waits until little time is left; before that the icon takes Before that's opacity." },
        cooldownAlphaSec = { d = 3, t = "num", min = 0.5, max = 600, step = 0.5, fmt = "%g", kinds = SP,
            label = "On cooldown starts with this many seconds left", dep = { field = "cooldownAlphaTimed" } },
        cooldownAlphaBefore = { d = 0, t = "num", min = 0, max = 1, kinds = SP, label = "Before that (on cooldown)",
            desc = "How visible the icon is on cooldown until On cooldown's opacity starts.",
            dep = { field = "cooldownAlphaTimed" } },
        cooldownDesaturate = { d = true, t = "bool", kinds = CDGB, label = "Desaturate on cooldown" },
        -- the ready look (a Custom Icon's Active) can grey out too
        readyDesaturate = { d = false, t = "bool", kinds = READYLK, label = "Desaturate when ready" },
        -- On: duration, stack and label texts stay bright while the icon dims.
        -- Off: they follow the state alpha.
        preserveDurationText = { d = true, t = "bool", label = "Keep texts bright while dimmed" },
        -- On: the cooldown swipe and its edge keep their own opacity while the
        -- icon dims; a hidden icon still hides them.
        preserveSwipe = { adv = "text", d = false, t = "bool", label = "Keep the swipe bright while dimmed",
            desc = "The cooldown swipe keeps its own opacity while the icon dims, so only the art fades." },
        procOverride = { d = false, t = "bool", kinds = SP, label = "Proc overrides dim" },
        -- A lit proc takes the states' grey and their tint off. Out of range,
        -- no resource and can't use keep theirs: they say why a press fails.
        procFullColor = { d = false, t = "bool", kinds = SP, label = "Proc shows full color",
            desc = "The grey and the tint go while the proc is up. Out of range and not enough resource still tint it." },
        -- With the ready alpha at 0, a reactive ability shows only while
        -- usable. Out of range counts as usable; the range tint marks it.
        usableOverride = { d = false, t = "bool", kinds = SP, label = "Usable overrides dim" },
        -- A charge spell that locks itself after each cast (Zenith): its main
        -- cooldown with a charge in hand reads as recharging, unless the cast
        -- spent the last of two (Drivers\AD_DriverCooldown.lua ShadowState).
        ignoreHardICD = { d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Ignore the lock after each cast",
            desc = "For a charge spell that also locks for a while after each cast: show its charges and recharge, not that lock." },
        -- The same lock when it is short (Shimmer's 0.5 s): for its first
        -- second after a cast it reads as recharging (ShadowState). Off by
        -- default: only a few spells (Shimmer) have such a lock.
        skipShortLocks = { d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Skip short locks",
            desc = "The brief lock some charge spells have after each cast never greys the icon. Longer locks still show." },
        -- Which state a proc's full opacity covers; recharging counts as on cooldown.
        procOverrideWhen = { d = "always", t = "enum", values = { "always", "ready", "cooldown" }, kinds = SP,
            labels = { always = "Ready or on cooldown", ready = "Only while ready", cooldown = "Only while on cooldown" },
            label = "When a proc lifts it", dep = { field = "procOverride", orShows = function(rec)
                local St = NS.Store
                return rec ~= nil and St ~= nil and St.Resolve(rec, "states", "procFullColor") == true
            end }, desc = "A charge spell getting a charge back counts as on cooldown." },
        -- Which state the kept-bright texts cover.
        preserveTextWhen = { adv = "text", d = "always", t = "enum", values = { "always", "ready", "cooldown" }, kinds = CDGB,
            labels = { always = "Ready or on cooldown", ready = "Only while ready", cooldown = "Only while on cooldown" },
            label = "When texts stay bright", dep = { field = "preserveDurationText" } },
        -- Custom texts out of every dim, the state's and the timed one's (a
        -- hidden icon still hides them).
        labelsFullOpacity = { adv = "text", d = false, t = "bool", kinds = CDGB, label = "Custom texts keep full opacity",
            desc = "Custom texts stay at full opacity while the icon dims, whatever Keep texts bright says." },
        -- The usability looks' reach (Factory.SetState): the colors on a
        -- cooling spell too, as the game's buttons show them; the looks only
        -- while ready; their opacity replacing the state's; Ready's grey
        -- waiting for them.
        usabilityOnCooldown = { adv = "usability", d = false, t = "bool", kinds = SP, label = "Usability colors while on cooldown",
            desc = "Out of range, not enough resource and can't use tint it while it cools down too, as the game's buttons do." },
        usabilityReadyOnly = { adv = "usability", d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Usability looks only while ready",
            desc = "While a charge comes back it keeps Recharging's look: can't use, not enough resource and out of range wait until it is ready." },
        -- on a spell, item or trinket the Effects list's order says it instead
        -- (over the state: replaces; under it: the lower of the two)
        usabilityAlphaReplaces = { adv = "usability", d = false, t = "bool", kinds = SPI, label = "Usability opacity replaces the state's",
            showIf = function(rec) return not (rec.kind == "spell" or rec.kind == "item" or rec.kind == "trinket") end,
            desc = "Can't use and not enough resource set the opacity, instead of the lower of theirs and the state's." },
        readyGreyUsable = { adv = "usability", d = false, t = "bool", kinds = SP, label = "Ready grey only while usable",
            desc = "Ready's and Recharging's grey wait while it is out of range, lacks the resource or can't be used; their own grey applies then.",
            dep = { field = "readyDesaturate" } },
        readyGlow = { d = false, t = "bool", kinds = CDST, label = "Glow when ready" },
        readyGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = CDST, label = "Glow style", dep = { field = "readyGlow" } },
        readyGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", kinds = CDST, label = "Glow color", dep = { field = "readyGlow" } },
        readyGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = CDST, label = "Glow speed",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", anyOf = GLOW_SPEED_STYLES } } },
        readyGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = CDST, label = "Glow lines",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", value = "pixel" } } },
        readyGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = CDST, label = "Glow thickness",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", value = "pixel" } } },
        readyGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = CDST, label = "Glow line length (0 = auto)",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", value = "pixel" } } },
        readyGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = CDST, label = "Glow particles",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", value = "autocast" } } },
        readyGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = CDST, label = "Glow intensity",
            dep = { field = "readyGlow" } },
        readyGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = CDST, label = "Glow size",
            dep = { { field = "readyGlow" }, { field = "readyGlowType", anyOf = GLOW_SIZE_STYLES } } },
        readyGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDST, label = "Glow X offset",
            dep = { field = "readyGlow" } },
        readyGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDST, label = "Glow Y offset",
            dep = { field = "readyGlow" } },
        -- Move shifts the glow without resizing it; the X/Y offsets above grow
        -- or shrink it.
        readyGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDST, label = "Glow move X",
            dep = { field = "readyGlow" } },
        readyGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDST, label = "Glow move Y",
            dep = { field = "readyGlow" } },
        readyGlowCombatOnly = { d = false, t = "bool", kinds = CDST, label = "Glow only in combat",
            dep = { field = "readyGlow" } },
        -- A weapon enchant's time left reads plain, so its glow can wait for the last seconds.
        readyGlowWhen = { d = "always", t = "enum", values = { "always", "time" },
            labels = { always = "While the weapon has it", time = "When little time is left" },
            kinds = { enchant = true }, label = "Glow when", dep = { field = "readyGlow" } },
        readyGlowTimeSec = { d = 60, t = "int", min = 5, max = 3600, input = true, kinds = { enchant = true },
            label = "Glow under this many seconds left",
            dep = { { field = "readyGlow" }, { field = "readyGlowWhen", value = "time" } } },
        readyGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = CDST, label = "Glow strata",
            dep = { field = "readyGlow" } },
        readyGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = CDST, label = "Glow frame level",
            dep = { field = "readyGlow" } },
        -- Glows while the real cooldown runs (the GCD never counts: the
        -- driver's dim state ignores it); a special icon's "all procs used"
        -- or running internal cooldown is that state too.
        cooldownGlow = { d = false, t = "bool", kinds = CDG, label = "Glow while on cooldown" },
        cooldownGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = CDG, label = "Cooldown glow style", dep = { field = "cooldownGlow" } },
        cooldownGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", kinds = CDG, label = "Cooldown glow color", dep = { field = "cooldownGlow" } },
        cooldownGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = CDG, label = "Cooldown glow speed",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", anyOf = GLOW_SPEED_STYLES } } },
        cooldownGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = CDG, label = "Cooldown glow lines",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", value = "pixel" } } },
        cooldownGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = CDG, label = "Cooldown glow thickness",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", value = "pixel" } } },
        cooldownGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = CDG, label = "Cooldown glow line length (0 = auto)",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", value = "pixel" } } },
        cooldownGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = CDG, label = "Cooldown glow particles",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", value = "autocast" } } },
        cooldownGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = CDG, label = "Cooldown glow intensity",
            dep = { field = "cooldownGlow" } },
        cooldownGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = CDG, label = "Cooldown glow size",
            dep = { { field = "cooldownGlow" }, { field = "cooldownGlowType", anyOf = GLOW_SIZE_STYLES } } },
        cooldownGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDG, label = "Cooldown glow X offset",
            dep = { field = "cooldownGlow" } },
        cooldownGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDG, label = "Cooldown glow Y offset",
            dep = { field = "cooldownGlow" } },
        cooldownGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDG, label = "Cooldown glow move X",
            dep = { field = "cooldownGlow" } },
        cooldownGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = CDG, label = "Cooldown glow move Y",
            dep = { field = "cooldownGlow" } },
        cooldownGlowCombatOnly = { d = false, t = "bool", kinds = CDG, label = "Cooldown glow only in combat",
            dep = { field = "cooldownGlow" } },
        cooldownGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = CDG, label = "Cooldown glow strata",
            dep = { field = "cooldownGlow" } },
        cooldownGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = CDG, label = "Cooldown glow frame level",
            dep = { field = "cooldownGlow" } },
        readyTintEnabled = { d = false, t = "bool", kinds = READYLK, label = "Ready tint" },
        readyTintColor = { d = { 1, 1, 1, 1 }, t = "color", kinds = READYLK, label = "Ready tint color", dep = { field = "readyTintEnabled" } },
        cooldownTintEnabled = { d = false, t = "bool", kinds = CDST, label = "Cooldown tint" },
        cooldownTintColor = { d = { 0.5, 0.5, 0.5, 1 }, t = "color", kinds = CDST, label = "Cooldown tint color", dep = { field = "cooldownTintEnabled" } },
        -- On by default, mirroring Blizzard's own proc overlay.
        procGlow = { d = true, t = "bool", kinds = SP, label = "Proc glow" },
        -- The game keeps some procs lit through the cooldown (an execute's).
        procGlowWhen = { d = "always", t = "enum", values = { "always", "ready", "cooldown" }, kinds = SP,
            labels = { always = "Ready or on cooldown", ready = "Only while ready", cooldown = "Only while on cooldown" },
            label = "When the proc glow shows", dep = { field = "procGlow" },
            desc = "A charge left counts as ready." },
        procGlowType = { d = "proc", t = "enum", values = PROC_GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SP, label = "Proc glow style", dep = { field = "procGlow" } },
        procGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", kinds = SP, label = "Proc glow color", dep = { field = "procGlow" } },
        procGlowSpeed = { adv = "glow", d = 0.4, t = "num", min = 0.05, max = 1, kinds = SP, label = "Proc glow speed",
            dep = { { field = "procGlow" }, { field = "procGlowType", anyOf = GLOW_SPEED_STYLES } } },
        procGlowLines = { adv = "glow", d = 10, t = "int", min = 1, max = 16, kinds = SP, label = "Proc glow lines",
            dep = { { field = "procGlow" }, { field = "procGlowType", value = "pixel" } } },
        procGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SP, label = "Proc glow thickness",
            dep = { { field = "procGlow" }, { field = "procGlowType", value = "pixel" } } },
        procGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SP, label = "Proc glow line length (0 = auto)",
            dep = { { field = "procGlow" }, { field = "procGlowType", value = "pixel" } } },
        procGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SP, label = "Proc glow particles",
            dep = { { field = "procGlow" }, { field = "procGlowType", value = "autocast" } } },
        procGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SP, label = "Proc glow size",
            dep = { { field = "procGlow" }, { field = "procGlowType", anyOf = GLOW_SIZE_STYLES } } },
        procGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SP, label = "Proc glow intensity",
            dep = { field = "procGlow" } },
        procGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Proc glow X offset",
            dep = { field = "procGlow" } },
        procGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Proc glow Y offset",
            dep = { field = "procGlow" } },
        procGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Proc glow move X",
            dep = { field = "procGlow" } },
        procGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Proc glow move Y",
            dep = { field = "procGlow" } },
        procGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = SP, label = "Proc glow strata",
            dep = { field = "procGlow" } },
        procGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SP, label = "Proc glow frame level",
            dep = { field = "procGlow" } },
        -- On by default, like Blizzard's action buttons.
        resourceTintEnabled = { d = true, t = "bool", kinds = SP, label = "No-resource tint" },
        resourceTintColor = { d = { 0.35, 0.45, 1, 1 }, t = "color", kinds = SP, label = "No-resource tint color", dep = { field = "resourceTintEnabled" } },
        resourceDesaturate = { d = false, t = "bool", kinds = SP, label = "Desaturate on no resource" },
        unusableTintEnabled = { d = true, t = "bool", kinds = SPI, label = "Unusable tint" },
        unusableTintColor = { d = { 0.45, 0.45, 0.45, 1 }, t = "color", kinds = SPI, label = "Unusable tint color", dep = { field = "unusableTintEnabled" } },
        unusableDesaturate = { d = false, t = "bool", kinds = SPI, label = "Desaturate while unusable" },
        -- A reactive ability is ready nearly always but usable only briefly; at
        -- 0 it shows only while it can be pressed. Applies as the lower of this
        -- and the ready alpha; out of range never dims. The usability flags are
        -- plain on every client (no Secret annotation; action buttons test them
        -- in combat).
        unusableAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SPI, label = "Unusable alpha" },
        resourceAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SP, label = "No-resource alpha" },
        -- Glows while the spell can be cast now: resources available and no
        -- real cooldown. The GCD does not count: the shadow is fed ignoreGCD.
        -- An item: ready, in stock and not marked can't use.
        usableGlow = { d = false, t = "bool", kinds = SPI, label = "Glow when usable" },
        usableGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SPI, label = "Usable glow style", dep = { field = "usableGlow" } },
        usableGlowColor = { d = { 0.48, 0.85, 0.56, 1 }, t = "color", kinds = SPI, label = "Usable glow color", dep = { field = "usableGlow" } },
        usableGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = SPI, label = "Usable glow speed",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", anyOf = GLOW_SPEED_STYLES } } },
        usableGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = SPI, label = "Usable glow lines",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", value = "pixel" } } },
        usableGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SPI, label = "Usable glow thickness",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", value = "pixel" } } },
        usableGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SPI, label = "Usable glow line length (0 = auto)",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", value = "pixel" } } },
        usableGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SPI, label = "Usable glow particles",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", value = "autocast" } } },
        usableGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SPI, label = "Usable glow size",
            dep = { { field = "usableGlow" }, { field = "usableGlowType", anyOf = GLOW_SIZE_STYLES } } },
        usableGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SPI, label = "Usable glow intensity",
            dep = { field = "usableGlow" } },
        usableGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SPI, label = "Usable glow X offset",
            dep = { field = "usableGlow" } },
        usableGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SPI, label = "Usable glow Y offset",
            dep = { field = "usableGlow" } },
        usableGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SPI, label = "Usable glow move X",
            dep = { field = "usableGlow" } },
        usableGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SPI, label = "Usable glow move Y",
            dep = { field = "usableGlow" } },
        usableGlowCombatOnly = { d = false, t = "bool", kinds = SPI, label = "Usable glow only in combat",
            dep = { field = "usableGlow" } },
        usableGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = SPI, label = "Usable glow strata",
            dep = { field = "usableGlow" } },
        usableGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SPI, label = "Usable glow frame level",
            dep = { field = "usableGlow" } },
        -- Glows while the ammo runs low, the pet's health is low or the pet is
        -- not happy (Drivers\AD_DriverWarn.lua), whatever the icon's own state.
        warnGlow = { d = false, t = "bool", kinds = NA, classOnly = Schema.WARN_CLASSES, label = "Warning glow" },
        warnGlowWhen = { d = NS.IsForever == true and "ammo" or "petHealth", t = "enum", values = Schema.WARN_WHEN,
            labels = Schema.WARN_WHEN_LABELS, valueIf = Schema.WARN_WHEN_IF,
            kinds = NA, classOnly = Schema.WARN_CLASSES, label = "Warn when" },
        warnAmmoBelow = { d = 400, t = "int", min = 1, max = 2000, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Ammo at or below", dep = { field = "warnGlowWhen", value = "ammo" } },
        warnPetHealth = { d = 50, t = "int", min = 1, max = 99, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Pet health at or below (%)",
            dep = { field = "warnGlowWhen", value = "petHealth" } },
        warnPetMood = { d = "notHappy", t = "enum", values = { "notHappy", "unhappy" },
            labels = { notHappy = "Content or unhappy", unhappy = "Unhappy" },
            kinds = NA, classOnly = Schema.WARN_CLASSES, label = "Warn while the pet is",
            dep = { field = "warnGlowWhen", value = "petMood" } },
        warnGlowType = { d = "flash", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = NA,
            classOnly = Schema.WARN_CLASSES, label = "Warning glow style", dep = { field = "warnGlow" } },
        warnGlowColor = { d = { 1, 0.3, 0.2, 1 }, t = "color", kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow color", dep = { field = "warnGlow" } },
        warnGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow speed",
            dep = { { field = "warnGlow" }, { field = "warnGlowType", anyOf = GLOW_SPEED_STYLES } } },
        warnGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow lines", dep = { { field = "warnGlow" }, { field = "warnGlowType", value = "pixel" } } },
        warnGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow thickness", dep = { { field = "warnGlow" }, { field = "warnGlowType", value = "pixel" } } },
        warnGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow line length (0 = auto)",
            dep = { { field = "warnGlow" }, { field = "warnGlowType", value = "pixel" } } },
        warnGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow particles", dep = { { field = "warnGlow" }, { field = "warnGlowType", value = "autocast" } } },
        warnGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow size", dep = { { field = "warnGlow" }, { field = "warnGlowType", anyOf = GLOW_SIZE_STYLES } } },
        warnGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow intensity", dep = { field = "warnGlow" } },
        warnGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow X offset", dep = { field = "warnGlow" } },
        warnGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow Y offset", dep = { field = "warnGlow" } },
        warnGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow move X", dep = { field = "warnGlow" } },
        warnGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow move Y", dep = { field = "warnGlow" } },
        warnGlowCombatOnly = { d = false, t = "bool", kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow only in combat", dep = { field = "warnGlow" } },
        warnGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = NA,
            classOnly = Schema.WARN_CLASSES, label = "Warning glow strata", dep = { field = "warnGlow" } },
        warnGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = NA, classOnly = Schema.WARN_CLASSES,
            label = "Warning glow frame level", dep = { field = "warnGlow" } },
        -- Glows while the spell's toggle is on, as the action bar shows it:
        -- Shoot or Auto Shot repeating, melee Attack swinging, a pet spell on
        -- autocast. White keeps the red flash's own red.
        toggleGlow = { d = false, t = "bool", kinds = SP, showIf = ToggleShows, label = "Glow while toggled on",
            desc = "Glows while Shoot, Auto Shot or melee Attack is on, or while a pet ability is set to autocast." },
        toggleGlowType = { d = "redflash", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SP,
            showIf = ToggleShows, label = "Toggle glow style", dep = { field = "toggleGlow" } },
        toggleGlowColor = { d = { 1, 1, 1, 1 }, t = "color", kinds = SP, showIf = ToggleShows,
            label = "Toggle glow color", dep = { field = "toggleGlow" } },
        toggleGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow speed",
            dep = { { field = "toggleGlow" }, { field = "toggleGlowType", anyOf = GLOW_SPEED_STYLES } } },
        toggleGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow lines", dep = { { field = "toggleGlow" }, { field = "toggleGlowType", value = "pixel" } } },
        toggleGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow thickness", dep = { { field = "toggleGlow" }, { field = "toggleGlowType", value = "pixel" } } },
        toggleGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow line length (0 = auto)",
            dep = { { field = "toggleGlow" }, { field = "toggleGlowType", value = "pixel" } } },
        toggleGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow particles", dep = { { field = "toggleGlow" }, { field = "toggleGlowType", value = "autocast" } } },
        toggleGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow size", dep = { { field = "toggleGlow" }, { field = "toggleGlowType", anyOf = GLOW_SIZE_STYLES } } },
        toggleGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow intensity", dep = { field = "toggleGlow" } },
        toggleGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow X offset", dep = { field = "toggleGlow" } },
        toggleGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow Y offset", dep = { field = "toggleGlow" } },
        toggleGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow move X", dep = { field = "toggleGlow" } },
        toggleGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow move Y", dep = { field = "toggleGlow" } },
        toggleGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" },
            kinds = SP, showIf = ToggleShows, label = "Toggle glow strata", dep = { field = "toggleGlow" } },
        toggleGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SP, showIf = ToggleShows,
            label = "Toggle glow frame level", dep = { field = "toggleGlow" } },
        -- Glows while the game's Assisted Highlight suggests the spell next (retail;
        -- Drivers\AD_DriverAssist.lua follows the game's own change event).
        assistGlow = { d = false, t = "bool", kinds = SP, showIf = AssistShows,
            label = "Glow while suggested", desc = "Glows while the game's Assisted Highlight suggests this spell next. Turn that highlight on in the game's options." },
        assistGlowType = { d = "ants", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SP, showIf = AssistShows,
            label = "Suggested glow style", dep = { field = "assistGlow" } },
        assistGlowColor = { d = { 1, 1, 1, 1 }, t = "color", kinds = SP, showIf = AssistShows,
            label = "Suggested glow color", dep = { field = "assistGlow" } },
        assistGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = SP, showIf = AssistShows,
            label = "Suggested glow speed", dep = { { field = "assistGlow" }, { field = "assistGlowType", anyOf = GLOW_SPEED_STYLES } } },
        assistGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = SP, showIf = AssistShows,
            label = "Suggested glow lines", dep = { { field = "assistGlow" }, { field = "assistGlowType", value = "pixel" } } },
        assistGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SP, showIf = AssistShows,
            label = "Suggested glow thickness", dep = { { field = "assistGlow" }, { field = "assistGlowType", value = "pixel" } } },
        assistGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SP, showIf = AssistShows,
            label = "Suggested glow line length (0 = auto)", dep = { { field = "assistGlow" }, { field = "assistGlowType", value = "pixel" } } },
        assistGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SP, showIf = AssistShows,
            label = "Suggested glow particles", dep = { { field = "assistGlow" }, { field = "assistGlowType", value = "autocast" } } },
        assistGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SP, showIf = AssistShows,
            label = "Suggested glow size", dep = { { field = "assistGlow" }, { field = "assistGlowType", anyOf = GLOW_SIZE_STYLES } } },
        assistGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SP, showIf = AssistShows,
            label = "Suggested glow intensity", dep = { field = "assistGlow" } },
        assistGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = AssistShows,
            label = "Suggested glow X offset", dep = { field = "assistGlow" } },
        assistGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = AssistShows,
            label = "Suggested glow Y offset", dep = { field = "assistGlow" } },
        assistGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = AssistShows,
            label = "Suggested glow move X", dep = { field = "assistGlow" } },
        assistGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = AssistShows,
            label = "Suggested glow move Y", dep = { field = "assistGlow" } },
        assistGlowCombatOnly = { d = false, t = "bool", kinds = SP, showIf = AssistShows,
            label = "Suggested glow only in combat", dep = { field = "assistGlow" } },
        assistGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, kinds = SP, showIf = AssistShows,
            label = "Suggested glow strata", dep = { field = "assistGlow" } },
        assistGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SP, showIf = AssistShows,
            label = "Suggested glow frame level", dep = { field = "assistGlow" } },
        -- Toggled on as a state of its own: Shoot, Auto Shot or Attack on, a
        -- pet spell on autocast.
        toggleAlphaEnabled = { d = false, t = "bool", kinds = SP, showIf = ToggleShows, label = "Toggled-on alpha" },
        toggleAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SP, showIf = ToggleShows, label = "Toggled-on alpha value",
            dep = { field = "toggleAlphaEnabled" } },
        toggleDesaturate = { d = false, t = "bool", kinds = SP, showIf = ToggleShows, label = "Desaturate while toggled on" },
        toggleTintEnabled = { d = false, t = "bool", kinds = SP, showIf = ToggleShows, label = "Toggled-on tint" },
        toggleTintColor = { d = { 1, 0.35, 0.35, 1 }, t = "color", kinds = SP, showIf = ToggleShows,
            label = "Toggled-on tint color", dep = { field = "toggleTintEnabled" } },
        -- a next-swing ability's Queued look (its toggle row): the action bar's check
        queueCheck = { d = false, t = "bool", kinds = SP, showIf = QueueShows, label = "Checkmark while queued",
            desc = "The action bar's yellow check on the icon while it waits for your next swing." },
        -- queued while the game says it lacks the rage or mana (usability's
        -- no-resource answer, plain on WoW Forever): the swing lands plain
        queueShort = { d = false, t = "bool", kinds = SP, showIf = QueueShows, label = "Tint while short of its cost",
            desc = "While it is queued without the rage or mana to pay for it, the icon takes this color: that swing lands as a plain hit." },
        queueShortColor = { d = { 1, 0.1, 0.1, 1 }, t = "color", kinds = SP, showIf = QueueShows,
            label = "Short-of-cost tint", dep = { field = "queueShort" } },
        rangeTint = { d = false, t = "bool", kinds = SP, label = "Out-of-range tint" },
        rangeTintColor = { d = { 0.85, 0.2, 0.2, 1 }, t = "color", kinds = SP, label = "Out-of-range color", dep = { field = "rangeTint" } },
        -- Out of range as a full state: its own alpha (full by default, so a
        -- ready spell still never dims for range alone), grey out and glow.
        rangeAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SP, label = "Out-of-range alpha" },
        rangeDesaturate = { d = false, t = "bool", kinds = SP, label = "Desaturate while out of range" },
        -- the Cooldown Manager's dark out-of-range overlay over the art, at its
        -- half opacity, grown around the art by its size
        rangeShadow = { d = false, t = "bool", kinds = SP, label = "Out-of-range shadow" },
        rangeShadowSize = { d = 1, t = "num", min = 0.5, max = 1.5, step = 0.05, fmt = "%g", kinds = SP,
            label = "Out-of-range shadow size", dep = { field = "rangeShadow" } },
        rangeGlow = { d = false, t = "bool", kinds = SP, label = "Glow while out of range" },
        rangeGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SP,
            label = "Out-of-range glow style", dep = { field = "rangeGlow" } },
        rangeGlowColor = { d = { 0.85, 0.2, 0.2, 1 }, t = "color", kinds = SP, label = "Out-of-range glow color",
            dep = { field = "rangeGlow" } },
        rangeGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = SP, label = "Out-of-range glow speed",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", anyOf = GLOW_SPEED_STYLES } } },
        rangeGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = SP, label = "Out-of-range glow lines",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", value = "pixel" } } },
        rangeGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SP, label = "Out-of-range glow thickness",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", value = "pixel" } } },
        rangeGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SP,
            label = "Out-of-range glow line length (0 = auto)",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", value = "pixel" } } },
        rangeGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SP, label = "Out-of-range glow particles",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", value = "autocast" } } },
        rangeGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SP, label = "Out-of-range glow size",
            dep = { { field = "rangeGlow" }, { field = "rangeGlowType", anyOf = GLOW_SIZE_STYLES } } },
        rangeGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SP, label = "Out-of-range glow intensity",
            dep = { field = "rangeGlow" } },
        rangeGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Out-of-range glow X offset",
            dep = { field = "rangeGlow" } },
        rangeGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Out-of-range glow Y offset",
            dep = { field = "rangeGlow" } },
        rangeGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Out-of-range glow move X",
            dep = { field = "rangeGlow" } },
        rangeGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, label = "Out-of-range glow move Y",
            dep = { field = "rangeGlow" } },
        rangeGlowCombatOnly = { d = false, t = "bool", kinds = SP, label = "Out-of-range glow only in combat",
            dep = { field = "rangeGlow" } },
        rangeGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" },
            kinds = SP, label = "Out-of-range glow strata", dep = { field = "rangeGlow" } },
        rangeGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SP, label = "Out-of-range glow frame level",
            dep = { field = "rangeGlow" } },
        -- The charges state: holds while the spell has a count of charges (the
        -- rule); its look applies only then. The count is secret in combat, so
        -- it only feeds a bar (DriverAura.ChargeGate). Opacity 0 cuts the
        -- whole look away; under 1, grey and tint redraw the art and border at
        -- that count, the swipe and texts over them; its glow shows only then.
        -- In a Dynamic group the icon keeps its place: a count can't move it.
        chargesRule = { d = "any", t = "enum", values = Schema.COUNT_RULES, labels = Schema.COUNT_RULE_LABELS,
            kinds = SPT, showIf = ChargeCountShows, label = "Charges",
            desc = "Holds while the spell has this many charges. Its effects apply only then; in a Dynamic group it keeps its place." },
        chargesA = { d = 2, t = "int", min = 0, max = 99, input = true, kinds = SPT, showIf = ChargeCountShows,
            label = "Charge count", dep = { field = "chargesRule", notValue = "any" } },
        chargesB = { d = 3, t = "int", min = 0, max = 99, input = true, kinds = SPT, showIf = ChargeCountShows,
            label = "Up to charges", dep = { field = "chargesRule", value = "between" } },
        chargesAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SPT, showIf = ChargeCountShows,
            label = "Opacity at that count", dep = { field = "chargesRule", notValue = "any" },
            desc = "Art and border at this opacity while it holds; texts and the swipe stay bright. 0% hides all but what Keep bright names." },
        chargesDesaturate = { d = false, t = "bool", kinds = SPT, showIf = ChargeCountShows,
            label = "Desaturate at that count", dep = { field = "chargesRule", notValue = "any" } },
        chargesTintEnabled = { d = false, t = "bool", kinds = SPT, showIf = ChargeCountShows,
            label = "Tint at that count", dep = { field = "chargesRule", notValue = "any" } },
        chargesTintColor = { d = { 1, 0.3, 0.3, 1 }, t = "color", kinds = SPT, showIf = ChargeCountShows,
            label = "Tint color at that count",
            dep = { { field = "chargesRule", notValue = "any" }, { field = "chargesTintEnabled" } } },
        chargesKeep = { d = "none", t = "enum", values = { "none", "labels", "texts", "rest" }, labels = Schema.COUNT_KEEP_LABELS,
            valueIf = Schema.COUNT_KEEP_IF, kinds = SPT, showIf = ChargeCountShows, label = "Keep bright at that count",
            desc = "What still shows at 0%. All but the art: the swipe, the texts and the glows stay.",
            dep = { { field = "chargesRule", notValue = "any" }, { field = "chargesAlpha", value = 0 } } },
        -- at any opacity; its showIf comes with the slots (Schema.CountSwipeGate)
        chargesHideSwipe = { d = false, t = "bool", kinds = SPT, label = "Hide swipe and countdown",
            desc = "No swipe, edge or countdown at this count. The art, the count, custom texts and glows stay.",
            dep = { field = "chargesRule", notValue = "any" } },
        -- Recharging: a charge spell with a charge left and another on its way,
        -- a state with its own look (a save from before keeps what it showed:
        -- Store.KeepRechargeLook).
        rechargeAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = SP, showIf = ChargeShows,
            label = "Recharging alpha" },
        rechargeDesaturate = { d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Desaturate while recharging" },
        rechargeTintEnabled = { d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Recharging tint" },
        rechargeTintColor = { d = { 1, 0.85, 0.4, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Recharging tint color", dep = { field = "rechargeTintEnabled" } },
        rechargeGlow = { d = false, t = "bool", kinds = SP, showIf = ChargeShows, label = "Glow while recharging" },
        rechargeGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = SP,
            showIf = ChargeShows, label = "Recharging glow style", dep = { field = "rechargeGlow" } },
        rechargeGlowColor = { d = { 1, 0.85, 0.4, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Recharging glow color", dep = { field = "rechargeGlow" } },
        rechargeGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow speed",
            dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", anyOf = GLOW_SPEED_STYLES } } },
        rechargeGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow lines", dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", value = "pixel" } } },
        rechargeGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow thickness",
            dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", value = "pixel" } } },
        rechargeGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow line length (0 = auto)",
            dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", value = "pixel" } } },
        rechargeGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow particles",
            dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", value = "autocast" } } },
        rechargeGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow size",
            dep = { { field = "rechargeGlow" }, { field = "rechargeGlowType", anyOf = GLOW_SIZE_STYLES } } },
        rechargeGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow intensity", dep = { field = "rechargeGlow" } },
        rechargeGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow X offset", dep = { field = "rechargeGlow" } },
        rechargeGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow Y offset", dep = { field = "rechargeGlow" } },
        rechargeGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow move X", dep = { field = "rechargeGlow" } },
        rechargeGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow move Y", dep = { field = "rechargeGlow" } },
        rechargeGlowCombatOnly = { d = false, t = "bool", kinds = SP, showIf = ChargeShows,
            label = "Recharging glow only in combat", dep = { field = "rechargeGlow" } },
        rechargeGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" },
            kinds = SP, showIf = ChargeShows, label = "Recharging glow strata", dep = { field = "rechargeGlow" } },
        rechargeGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = SP, showIf = ChargeShows,
            label = "Recharging glow frame level", dep = { field = "rechargeGlow" } },
        -- A Custom Icon with a cooldown on it: Ready, its timer idle and that
        -- spell off cooldown, a look of its own.
        idleAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = TIM, showIf = CdShows, label = "Ready opacity" },
        idleDesaturate = { d = false, t = "bool", kinds = TIM, showIf = CdShows, label = "Desaturate while ready" },
        idleTintEnabled = { d = false, t = "bool", kinds = TIM, showIf = CdShows, label = "Ready tint" },
        idleTintColor = { d = { 1, 1, 1, 1 }, t = "color", kinds = TIM, showIf = CdShows,
            label = "Ready tint color", dep = { field = "idleTintEnabled" } },
        idleGlow = { d = false, t = "bool", kinds = TIM, showIf = CdShows, label = "Glow while ready" },
        idleGlowType = { d = "button", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = TIM,
            showIf = CdShows, label = "Ready glow style", dep = { field = "idleGlow" } },
        idleGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", kinds = TIM, showIf = CdShows,
            label = "Ready glow color", dep = { field = "idleGlow" } },
        idleGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = TIM, showIf = CdShows,
            label = "Ready glow speed",
            dep = { { field = "idleGlow" }, { field = "idleGlowType", anyOf = GLOW_SPEED_STYLES } } },
        idleGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = TIM, showIf = CdShows,
            label = "Ready glow lines", dep = { { field = "idleGlow" }, { field = "idleGlowType", value = "pixel" } } },
        idleGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = TIM, showIf = CdShows,
            label = "Ready glow thickness",
            dep = { { field = "idleGlow" }, { field = "idleGlowType", value = "pixel" } } },
        idleGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = TIM, showIf = CdShows,
            label = "Ready glow line length (0 = auto)",
            dep = { { field = "idleGlow" }, { field = "idleGlowType", value = "pixel" } } },
        idleGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = TIM, showIf = CdShows,
            label = "Ready glow particles",
            dep = { { field = "idleGlow" }, { field = "idleGlowType", value = "autocast" } } },
        idleGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = TIM, showIf = CdShows,
            label = "Ready glow size",
            dep = { { field = "idleGlow" }, { field = "idleGlowType", anyOf = GLOW_SIZE_STYLES } } },
        idleGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = TIM, showIf = CdShows,
            label = "Ready glow intensity", dep = { field = "idleGlow" } },
        idleGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TIM, showIf = CdShows,
            label = "Ready glow X offset", dep = { field = "idleGlow" } },
        idleGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TIM, showIf = CdShows,
            label = "Ready glow Y offset", dep = { field = "idleGlow" } },
        idleGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TIM, showIf = CdShows,
            label = "Ready glow move X", dep = { field = "idleGlow" } },
        idleGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TIM, showIf = CdShows,
            label = "Ready glow move Y", dep = { field = "idleGlow" } },
        idleGlowCombatOnly = { d = false, t = "bool", kinds = TIM, showIf = CdShows,
            label = "Ready glow only in combat", dep = { field = "idleGlow" } },
        idleGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" },
            kinds = TIM, showIf = CdShows, label = "Ready glow strata", dep = { field = "idleGlow" } },
        idleGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, kinds = TIM, showIf = CdShows,
            label = "Ready glow frame level", dep = { field = "idleGlow" } },
        -- A weapon enchant icon whose hand holds no weapon (a two-hander's off
        -- hand, a shield, bare hands): a state of its own, out of sight unless
        -- raised. Gear only changes out of combat or by a plain swap.
        noWeaponAlpha = { d = 0, t = "num", min = 0, max = 1, kinds = { enchant = true },
            label = "No weapon opacity" },
        noWeaponDesaturate = { d = false, t = "bool", kinds = { enchant = true }, label = "No weapon grey out" },
        noWeaponTintEnabled = { d = false, t = "bool", kinds = { enchant = true }, label = "No weapon tint" },
        noWeaponTintColor = { d = { 0.5, 0.5, 0.5, 1 }, t = "color", kinds = { enchant = true },
            label = "No weapon tint color", dep = { field = "noWeaponTintEnabled" } },
        -- A totem's Out of range look: while the totem is out and its buff is
        -- not on you (Drivers\AD_TotemRange.lua). The game draws it, so it
        -- holds in combat.
        totemRangeDesaturate = { d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Grey out while out of totem range" },
        totemRangeTint = { d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Out of totem range tint" },
        totemRangeTintColor = { d = { 0.85, 0.2, 0.2, 1 }, t = "color", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Out of totem range tint color", dep = { field = "totemRangeTint" } },
        totemRangeGlow = { d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Glow while out of totem range" },
        totemRangeGlowType = { d = "flash", t = "enum", values = GLOW_STYLES, labels = GLOW_STYLE_LABELS, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow style", dep = { field = "totemRangeGlow" } },
        totemRangeGlowColor = { d = { 1, 0.3, 0.2, 1 }, t = "color", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Out of range glow color", dep = { field = "totemRangeGlow" } },
        totemRangeGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow speed",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", anyOf = GLOW_SPEED_STYLES } } },
        totemRangeGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow lines",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", value = "pixel" } } },
        totemRangeGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow thickness",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", value = "pixel" } } },
        totemRangeGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow line length (0 = auto)",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", value = "pixel" } } },
        totemRangeGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow particles",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", value = "autocast" } } },
        totemRangeGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow size",
            dep = { { field = "totemRangeGlow" }, { field = "totemRangeGlowType", anyOf = GLOW_SIZE_STYLES } } },
        totemRangeGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow intensity", dep = { field = "totemRangeGlow" } },
        totemRangeGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow X offset", dep = { field = "totemRangeGlow" } },
        totemRangeGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow Y offset", dep = { field = "totemRangeGlow" } },
        totemRangeGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow move X", dep = { field = "totemRangeGlow" } },
        totemRangeGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, kinds = TOT,
            showIf = Schema.TotemRangeable, label = "Out of range glow move Y", dep = { field = "totemRangeGlow" } },
    } },
    -- Up to three custom texts per icon, each shown or hidden by state.
    label = { push = true, inherit = true, fields = {
        labelText = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text" },
        -- Custom text 1's font; texts 2 and 3 use it until they pick their own.
        labelFont = { d = "", t = "text", font = true, label = "Custom text font",
            dep = { field = "labelText", nonempty = true } },
        -- every custom text's outline
        labelOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            label = "Custom text outline", dep = { field = "labelText", nonempty = true } },
        labelFont2 = { d = "", t = "text", font = true, label = "Custom text 2 font",
            dep = { field = "labelText2", nonempty = true } },
        labelFont3 = { d = "", t = "text", font = true, label = "Custom text 3 font",
            dep = { field = "labelText3", nonempty = true } },
        -- Each text may ride another frame (Schema.PIN_TO); its offsets then
        -- count from that frame's anchor point.
        labelPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Custom text pinned to", dep = { field = "labelText", nonempty = true } },
        labelPinTarget = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text pin target",
            dep = { field = "labelText", nonempty = true } },
        labelPinTo2 = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Custom text 2 pinned to", dep = { field = "labelText2", nonempty = true } },
        labelPinTarget2 = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text 2 pin target",
            dep = { field = "labelText2", nonempty = true } },
        labelPinTo3 = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Custom text 3 pinned to", dep = { field = "labelText3", nonempty = true } },
        labelPinTarget3 = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text 3 pin target",
            dep = { field = "labelText3", nonempty = true } },
        labelSize = { d = 12, t = "int", min = 6, max = 32, label = "Custom text size", dep = { field = "labelText", nonempty = true } },
        labelColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Custom text color", dep = { field = "labelText", nonempty = true } },
        labelAnchor = { d = "CENTER", t = "enum",
            values = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "LEFT", "RIGHT" },
            label = "Custom text anchor", dep = { field = "labelText", nonempty = true } },
        labelX = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text X", dep = { field = "labelText", nonempty = true } },
        labelY = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text Y", dep = { field = "labelText", nonempty = true } },
        labelShadow = { adv = "text", d = false, t = "bool", label = "Custom text shadow", short = "Shadow",
            dep = { field = "labelText", nonempty = true } },
        labelShadowColor = { adv = "text", d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Custom text shadow color", short = "Shadow color",
            dep = { { field = "labelText", nonempty = true }, { field = "labelShadow" } } },
        labelShadowX = { adv = "text", d = 1, t = "int", min = -5, max = 5, label = "Custom text shadow X", short = "Shadow X",
            dep = { { field = "labelText", nonempty = true }, { field = "labelShadow" } } },
        labelShadowY = { adv = "text", d = -1, t = "int", min = -5, max = 5, label = "Custom text shadow Y", short = "Shadow Y",
            dep = { { field = "labelText", nonempty = true }, { field = "labelShadow" } } },
        labelStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Custom text strata",
            showIf = function(r) return Schema.LabelStrataShows(r, "") end,
            dep = { field = "labelText", nonempty = true } },
        -- The two-state kinds: one dropdown in the kind's own state words writes
        -- both (statePick, UI\AD_Options.lua); both on = always.
        labelShowReady = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text",
            statePick = "labelShowCooldown", rangePick = "labelShowRange", dep = { field = "labelText", nonempty = true } },
        labelShowCooldown = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text on cooldown",
            pickedBy = "labelShowReady", dep = { field = "labelText", nonempty = true } },
        -- A totem set to one totem: shown only while out of its range, in the
        -- Out of range look (Drivers\AD_TotemRange.lua); the same dropdown
        -- writes it (rangePick).
        labelShowRange = { inherit = false, d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Show custom text only while out of totem range", pickedBy = "labelShowReady",
            dep = { field = "labelText", nonempty = true } },
        -- Drawn on the engine button, so it holds in combat. One dropdown writes both (showPick).
        labelActiveOnly = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text",
            showPick = "labelMissingOnly", dep = { field = "labelText", nonempty = true } },
        labelMissingOnly = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text only while the aura is missing",
            pickedBy = "labelActiveOnly", dep = { field = "labelText", nonempty = true } },
        labelText2 = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text 2" },
        labelSize2 = { d = 12, t = "int", min = 6, max = 32, label = "Custom text 2 size", dep = { field = "labelText2", nonempty = true } },
        labelColor2 = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Custom text 2 color", dep = { field = "labelText2", nonempty = true } },
        labelAnchor2 = { d = "TOP", t = "enum",
            values = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "LEFT", "RIGHT" },
            label = "Custom text 2 anchor", dep = { field = "labelText2", nonempty = true } },
        labelX2 = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text 2 X", dep = { field = "labelText2", nonempty = true } },
        labelY2 = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text 2 Y", dep = { field = "labelText2", nonempty = true } },
        labelShadow2 = { adv = "text", d = false, t = "bool", label = "Custom text 2 shadow", short = "Shadow",
            dep = { field = "labelText2", nonempty = true } },
        labelShadowColor2 = { adv = "text", d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Custom text 2 shadow color", short = "Shadow color",
            dep = { { field = "labelText2", nonempty = true }, { field = "labelShadow2" } } },
        labelShadowX2 = { adv = "text", d = 1, t = "int", min = -5, max = 5, label = "Custom text 2 shadow X", short = "Shadow X",
            dep = { { field = "labelText2", nonempty = true }, { field = "labelShadow2" } } },
        labelShadowY2 = { adv = "text", d = -1, t = "int", min = -5, max = 5, label = "Custom text 2 shadow Y", short = "Shadow Y",
            dep = { { field = "labelText2", nonempty = true }, { field = "labelShadow2" } } },
        labelStrata2 = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Custom text 2 strata",
            showIf = function(r) return Schema.LabelStrataShows(r, "2") end,
            dep = { field = "labelText2", nonempty = true } },
        labelShowReady2 = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text 2",
            statePick = "labelShowCooldown2", rangePick = "labelShowRange2", dep = { field = "labelText2", nonempty = true } },
        labelShowCooldown2 = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text 2 on cooldown",
            pickedBy = "labelShowReady2", dep = { field = "labelText2", nonempty = true } },
        labelShowRange2 = { inherit = false, d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Show custom text 2 only while out of totem range", pickedBy = "labelShowReady2",
            dep = { field = "labelText2", nonempty = true } },
        labelActiveOnly2 = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text 2",
            showPick = "labelMissingOnly2", dep = { field = "labelText2", nonempty = true } },
        labelMissingOnly2 = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text 2 only while the aura is missing",
            pickedBy = "labelActiveOnly2", dep = { field = "labelText2", nonempty = true } },
        labelText3 = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom text 3" },
        labelSize3 = { d = 12, t = "int", min = 6, max = 32, label = "Custom text 3 size", dep = { field = "labelText3", nonempty = true } },
        labelColor3 = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Custom text 3 color", dep = { field = "labelText3", nonempty = true } },
        labelAnchor3 = { d = "BOTTOM", t = "enum",
            values = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "LEFT", "RIGHT" },
            label = "Custom text 3 anchor", dep = { field = "labelText3", nonempty = true } },
        labelX3 = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text 3 X", dep = { field = "labelText3", nonempty = true } },
        labelY3 = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Custom text 3 Y", dep = { field = "labelText3", nonempty = true } },
        labelShadow3 = { adv = "text", d = false, t = "bool", label = "Custom text 3 shadow", short = "Shadow",
            dep = { field = "labelText3", nonempty = true } },
        labelShadowColor3 = { adv = "text", d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Custom text 3 shadow color", short = "Shadow color",
            dep = { { field = "labelText3", nonempty = true }, { field = "labelShadow3" } } },
        labelShadowX3 = { adv = "text", d = 1, t = "int", min = -5, max = 5, label = "Custom text 3 shadow X", short = "Shadow X",
            dep = { { field = "labelText3", nonempty = true }, { field = "labelShadow3" } } },
        labelShadowY3 = { adv = "text", d = -1, t = "int", min = -5, max = 5, label = "Custom text 3 shadow Y", short = "Shadow Y",
            dep = { { field = "labelText3", nonempty = true }, { field = "labelShadow3" } } },
        labelStrata3 = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Custom text 3 strata",
            showIf = function(r) return Schema.LabelStrataShows(r, "3") end,
            dep = { field = "labelText3", nonempty = true } },
        labelShowReady3 = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text 3",
            statePick = "labelShowCooldown3", rangePick = "labelShowRange3", dep = { field = "labelText3", nonempty = true } },
        labelShowCooldown3 = { inherit = false, d = true, t = "bool", kinds = TWO, label = "Show custom text 3 on cooldown",
            pickedBy = "labelShowReady3", dep = { field = "labelText3", nonempty = true } },
        labelShowRange3 = { inherit = false, d = false, t = "bool", kinds = TOT, showIf = Schema.TotemRangeable,
            label = "Show custom text 3 only while out of totem range", pickedBy = "labelShowReady3",
            dep = { field = "labelText3", nonempty = true } },
        labelActiveOnly3 = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text 3",
            showPick = "labelMissingOnly3", dep = { field = "labelText3", nonempty = true } },
        labelMissingOnly3 = { inherit = false, d = false, t = "bool", kinds = AU, label = "Show custom text 3 only while the aura is missing",
            pickedBy = "labelActiveOnly3", dep = { field = "labelText3", nonempty = true } },
    } },
    -- Transition sounds. A sound cannot be unplayed, so the driver fires only
    -- on verified transitions. Each trigger is a toggle plus a t = "sound"
    -- field: a name from NS.Sounds, or "" for none, and on the moments Lua sees
    -- (not an aura's, which the game plays) words to speak with it.
    alerts = { push = true, kinds = { spell = true, item = true, trinket = true, timer = true, enchant = true,
        special = true, aura = true, totem = true, stance = true, ammo = true }, fields = {
        soundChannel = { d = "Master", t = "enum", values = { "Master", "SFX", "Music", "Ambience", "Dialog" },
            -- the values are the game's channel keys; another language names
            -- them with the game's own volume slider words, English keeps these
            labels = (function()
                local t = { Master = "Master (ignores the other sliders)", SFX = "Sound Effects", Music = "Music",
                    Ambience = "Ambience", Dialog = "Dialog" }
                local loc = GetLocale and GetLocale()
                if loc == nil or loc == "enUS" or loc == "enGB" then return t end
                local words = { Master = MASTER_VOLUME, SFX = FX_VOLUME, Music = MUSIC_VOLUME,
                    Ambience = AMBIENCE_VOLUME, Dialog = DIALOG_VOLUME }
                for k, w in pairs(words) do
                    if type(w) == "string" and w ~= "" then t[k] = w end
                end
                return t
            end)(),
            label = "Sound channel",
            desc = "Which of the game's volume sliders the sounds follow. Spoken words use WoW's text to speech volume." },
        readySoundEnabled = { d = false, t = "bool", kinds = USE_CD, label = "Play a sound when ready" },
        readySound = { d = "", t = "sound", kinds = USE_CD, label = "Ready sound", dep = { field = "readySoundEnabled" } },
        readySpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = USE_CD, label = "Say when ready",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "readySoundEnabled" } },
        -- From shadow edges, never secret numbers: cooldown start, recharge
        -- start, and a charge returning while the spell stays castable.
        cooldownSoundEnabled = { d = false, t = "bool", kinds = USE_CD, label = "Play a sound when the cooldown starts" },
        cooldownSound = { d = "", t = "sound", kinds = USE_CD, label = "Cooldown-start sound", dep = { field = "cooldownSoundEnabled" } },
        cooldownSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = USE_CD, label = "Say when the cooldown starts",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "cooldownSoundEnabled" } },
        -- a Custom Icon's Ready: its timer idle and its cooldown spell ready
        idleSoundEnabled = { d = false, t = "bool", kinds = TIM, showIf = CdShows, label = "Play a sound when ready" },
        idleSound = { d = "", t = "sound", kinds = TIM, showIf = CdShows, label = "Ready sound",
            dep = { field = "idleSoundEnabled" } },
        idleSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = TIM, showIf = CdShows,
            label = "Say when ready",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "idleSoundEnabled" } },
        -- A special icon's moments: the tracker's proc edge (NS.Special.Proc),
        -- and the draw its chance reads as 100%.
        procSoundEnabled = { d = false, t = "bool", kinds = SPC, label = "Play a sound on proc" },
        procSound = { d = "", t = "sound", kinds = SPC, label = "Proc sound", dep = { field = "procSoundEnabled" } },
        procSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = SPC, label = "Say on proc",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "procSoundEnabled" } },
        sureSoundEnabled = { d = false, t = "bool", kinds = SPC, label = "Play a sound when the next draw is guaranteed" },
        sureSound = { d = "", t = "sound", kinds = SPC, label = "Guaranteed sound", dep = { field = "sureSoundEnabled" } },
        sureSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = SPC, label = "Say when the next draw is guaranteed",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "sureSoundEnabled" } },
        rechargeSoundEnabled = { d = false, t = "bool", kinds = SP, label = "Play a sound when recharging starts" },
        rechargeSound = { d = "", t = "sound", kinds = SP, label = "Recharge-start sound", dep = { field = "rechargeSoundEnabled" } },
        rechargeSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = SP, label = "Say when recharging starts",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "rechargeSoundEnabled" } },
        chargeGainedSoundEnabled = { d = false, t = "bool", kinds = SP, label = "Play a sound when a charge returns" },
        chargeGainedSound = { d = "", t = "sound", kinds = SP, label = "Charge-gained sound", dep = { field = "chargeGainedSoundEnabled" } },
        chargeGainedSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = SP, label = "Say when a charge returns",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "chargeGainedSoundEnabled" } },
        -- The moment it can be pressed: usable (IsSpellUsable, plain) and off
        -- its real cooldown. A reactive spell (Mongoose Bite) rings on the dodge.
        usableSoundEnabled = { d = false, t = "bool", kinds = SP, label = "Play a sound when usable" },
        usableSound = { d = "", t = "sound", kinds = SP, label = "Usable sound", dep = { field = "usableSoundEnabled" } },
        usableSpeech = { noDefault = true, inherit = false, d = "", t = "text", kinds = SP, label = "Say when usable",
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = "usableSoundEnabled" } },
        -- An aura icon's moments, played by the game (Drivers\AD_AuraSounds.lua):
        -- in combat too, for any caster's copy; `files`: a sound file, no kit.
        auraGainSoundEnabled = { d = false, t = "bool", kinds = AAX, showIf = AuraSoundShows, label = "Play a sound when the aura appears" },
        auraGainSound = { d = "", t = "sound", files = true, kinds = AAX, showIf = AuraSoundShows, label = "Appear sound",
            dep = { field = "auraGainSoundEnabled" } },
        auraStackSoundEnabled = { d = false, t = "bool", kinds = AU_CD, showIf = AuraSoundShows, label = "Play a sound when it gains a stack" },
        auraStackSound = { d = "", t = "sound", files = true, kinds = AU_CD, showIf = AuraSoundShows, label = "Stack sound",
            dep = { field = "auraStackSoundEnabled" } },
        auraLostSoundEnabled = { d = false, t = "bool", kinds = AU_CD, showIf = AuraSoundShows, label = "Play a sound when the aura drops" },
        auraLostSound = { d = "", t = "sound", files = true, kinds = AU_CD, showIf = AuraSoundShows, label = "Drop sound",
            dep = { field = "auraLostSoundEnabled" } },
    } },
    -- The key bound to the spell's action button, found by walking the bars.
    -- Factory.KeybindEnabled shows it when this switch or the group's is on.
    -- An item, trinket or totem shows its key by its own switch only, so a
    -- group's Show keybinds keeps to the spells it always covered.
    keybind = { push = true, inherit = true, kinds = { spell = true, timer = true, item = true, trinket = true, totem = true },
        fields = {
        keybindEnabled = { d = false, t = "bool", label = "Show keybind" },
        -- Ranked realms: the bar often holds another rank of the tracked spell,
        -- an unrelated ID with the same name, so bindings match by name too. On
        -- by default on Forever; retail has no ranks and hides the row.
        keybindByName = { d = NS.IsForever == true, t = "bool", foreverOnly = true,
            kinds = { spell = true, timer = true, totem = true },
            label = "Match by spell name (ranks)", dep = { field = "keybindEnabled" } },
        -- How a key is written: lower-case modifiers in the binding's order
        -- (cs2, m4, mwu), or upper-case S, C, A first (SC2, M4, WU, N1, PU).
        keybindStyle = { d = "arc", t = "enum", values = { "arc", "upper" },
            labels = { arc = "Lower case (cs2, m4)", upper = "Upper case (SC2, M4)" },
            label = "Keybind style", dep = { field = "keybindEnabled" } },
        -- FIND=REPL pairs applied to the key's own words before it is shortened
        keybindReplace = { adv = "text", d = "", t = "text", label = "Keybind replacements",
            desc = "Pairs like META=M, NUMPAD=N, applied before the key is shortened.",
            dep = { field = "keybindEnabled" } },
        keybindOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            label = "Keybind outline", dep = { field = "keybindEnabled" } },
        keybindSize = { d = 12, t = "int", min = 6, max = 32, label = "Keybind size", dep = { field = "keybindEnabled" } },
        keybindFont = { d = "", t = "text", font = true, label = "Keybind font", dep = { field = "keybindEnabled" } },
        keybindColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Keybind color", dep = { field = "keybindEnabled" } },
        keybindAnchor = { d = "TOPLEFT", t = "enum",
            values = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
            label = "Keybind anchor", dep = { field = "keybindEnabled" } },
        keybindX = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Keybind X", dep = { field = "keybindEnabled" } },
        keybindY = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Keybind Y", dep = { field = "keybindEnabled" } },
        keybindStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Keybind strata",
            showIf = function(r) return Schema.TextStrataShows(r, "keybind", "keybindPinTo") end,
            dep = { field = "keybindEnabled" } },
        keybindPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Keybind pinned to", dep = { field = "keybindEnabled" } },
        keybindPinTarget = { noDefault = true, inherit = false, d = "", t = "text", label = "Keybind pin target",
            dep = { field = "keybindEnabled" } },
    } },
    -- Things that run out: an item's bag count, the quiver. Counts are compared
    -- only when plain; a secret count keeps the last known state.
    outOfStock = { push = true, inherit = true, kinds = { item = true, trinket = true, ammo = true }, fields = {
        -- a trinket's is its empty slot: off by default, so its look is unchanged
        outDesaturate = { d = true, dk = { trinket = false }, t = "bool", kinds = { item = true, ammo = true, trinket = true },
            label = "Desaturate when out of stock" },
        outAlphaEnabled = { d = false, t = "bool", kinds = { item = true, ammo = true, trinket = true }, label = "Out-of-stock alpha" },
        outAlpha = { d = 0.4, t = "num", min = 0, max = 1, kinds = { item = true, ammo = true, trinket = true }, label = "Out-of-stock alpha value", dep = { field = "outAlphaEnabled" } },
        outTintEnabled = { d = false, t = "bool", kinds = { item = true, ammo = true, trinket = true }, label = "Out-of-stock tint" },
        outTintColor = { d = { 0.5, 0.5, 0.5, 1 }, t = "color", kinds = { item = true, ammo = true, trinket = true }, label = "Out-of-stock tint color",
            dep = { field = "outTintEnabled" } },
        -- Show: Always, while in stock (hidden while missing) or only when out
        -- (its partner). An item is missing when its guarded bag count is
        -- empty, a trinket when nothing is equipped in its slot. An item worn
        -- in a slot adds While equipped (wornPick).
        hideWhenMissing = { d = false, t = "bool", label = "Show", showPick = "showOnlyWhenOut",
            wornPick = "showWhileWorn",
            pickWords = function(rec)
                if rec and rec.kind == "trinket" then return { up = "While equipped" } end
                return { up = "While in stock", missing = "Only when out of stock",
                    worn = Schema.WornPick(rec) and "While equipped" or nil }
            end },
        showOnlyWhenOut = { d = false, t = "bool", kinds = { item = true, ammo = true },
            label = "Only when out of stock", pickedBy = "hideWhenMissing" },
        showWhileWorn = { d = false, t = "bool", kinds = { item = true },
            label = "While equipped", pickedBy = "hideWhenMissing" },
    } },
    -- A trinket slot that shows only on-use trinkets: a passive one (no use
    -- spell) hides and gives up its cell in a dynamic group, as a missing one.
    trinket = { push = true, kinds = { trinket = true }, fields = {
        onlyOnUse = { d = false, t = "bool", label = "Only on-use trinkets (hide passive ones)" },
    } },
    -- A group buff (Drivers\AD_DriverGroupBuff.lua): counted between pulls; in combat
    -- only a buff the game leaves readable.
    groupBuff = { push = true, kinds = { groupbuff = true }, fields = {
        -- a buff the whole group needs, or one kept on one member
        remind = { d = "lacks", t = "enum", values = { "lacks", "nobody" },
            labels = { lacks = "Anyone lacks it", nobody = "Nobody has it" }, label = "Remind while",
            desc = "Anyone lacks it: a buff the whole group needs. Nobody has it: a buff kept on one member, like Beacon of Light or Earth Shield." },
        combatShow = { d = false, t = "bool", label = "Show in combat",
            desc = NS.IsForever == true
                and "In combat the game hides buffs, so the count stops; this shows the icon, without a count, while it reminds, drawn by the game."
                or "Keeps the icon in combat. Raid buffs like Fortitude keep their count. Other buffs show with no number while it reminds." },
        -- who counts: class tags joined by commas, "" every class (the class icons row writes it)
        trackClasses = { noDefault = true, d = "", t = "text", hidden = true, label = "Track classes",
            desc = "Only members of the picked classes count. None picked: every class." },
        includeSelf = { noDefault = true, d = false, t = "bool", label = "Always include yourself",
            desc = "You count even when your class is not picked.",
            dep = { field = "trackClasses", nonempty = true } },
        -- the icon takes clicks while on (Factory.MouseTips)
        announce = { d = false, t = "bool", label = "Click to announce",
            desc = "Click the icon out of combat to tell your raid or party who is missing it. While on, the icon takes clicks." },
        -- the count text's words: have / total, how many lack it, or have
        countShows = { d = "haveTotal", t = "enum", values = { "haveTotal", "missing", "have" },
            labels = { haveTotal = "Have / total (3/5)", missing = "Missing (2)", have = "Have (3)" },
            label = "Count shows", dep = { section = "text", field = "stackText" } },
    } },
    -- A stance icon (Drivers\AD_DriverStance.lua): the stance you are in, or
    -- one stance (rec.driver.spellID) lit while you are in it. Per icon.
    stance = { kinds = { stance = true }, fields = {
        shows = { d = "current", t = "enum", values = { "current", "one" },
            labels = { current = "Your current stance", one = "One stance" }, label = "Shows",
            desc = "Your current stance: the stance, form or aura you are in, greyed while in none. One stance: that one, lit while you are in it." },
    } },
    -- A totem's pulse: a bar under the art that refills at every pulse,
    -- counted from when the totem went down (NS.DriverTotem).
    pulse = { push = true, inherit = true, kinds = { totem = true }, fields = {
        pulseShow = { d = false, t = "bool", label = "Show the pulse timer" },
        -- 0 takes the totem's own pulse, for the totems that pulse.
        pulseInterval = { d = 0, t = "num", min = 0, max = 10, step = 0.5, fmt = "%.1f",
            label = "Seconds between pulses (0 = the totem's own)", dep = { field = "pulseShow" } },
        pulseColor = { d = { 1, 0.82, 0.2, 1 }, t = "color", alpha = true, label = "Pulse bar color",
            dep = { field = "pulseShow" } },
        pulseHeight = { d = 3, t = "int", min = 2, max = 10, label = "Pulse bar height",
            dep = { field = "pulseShow" } },
    } },
    -- Mouse tiers: icon, group, layout, then the addon settings. "inherit"
    -- defers to the tier above; "on" and "off" override it.
    mouse = { push = true, fields = {
        clickThrough = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            label = "Click-through" },
        -- the kinds with a cooldown the game can ping (Core\AD_IconPings.lua)
        pingable = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            kinds = { spell = true, item = true, trinket = true }, label = "Pingable", desc = PING_DESC },
        showTooltip = { d = "inherit", t = "enum", values = { "inherit", "on", "off", "edit" },
            labels = { inherit = "Inherit", on = "On", off = "Off", edit = "Only while this window is open" },
            label = "Show tooltip" },
    } },
    -- Anchoring (Core\AD_Anchor.lua), free icons only: a group member's cell
    -- places it. The target fields are hidden: the Anchor tab draws its own
    -- rows. Matching a target's width would stretch the icon, so those rows
    -- are hidden too.
    anchor = { fields = {
        anchorEnabled = { d = false, t = "bool", hidden = true, label = "Anchor this icon" },
        anchorTargetKind = { d = "group", t = "enum", values = { "group", "bar", "icon", "layout", "frame", "mouse" },
            hidden = true, label = "Anchor to", dep = { field = "anchorEnabled" } },
        anchorTargetId = { d = 0, t = "id", hidden = true, label = "Anchor target id" },
        anchorTargetFrame = { d = "", t = "text", hidden = true, label = "Anchor frame name" },
        -- anchors 2 to 4, tried in order after the first pick, before the own
        -- position: a pick value ("bar:12", "frame") and a frame's name
        -- (Core\AD_Anchor.lua Effective; rows: Options.AnchorListRows)
        anchorBackup1 = { d = "", t = "text", hidden = true, label = "Anchor 2" },
        anchorBackup1Frame = { d = "", t = "text", hidden = true, label = "Anchor 2 frame name" },
        anchorBackup2 = { d = "", t = "text", hidden = true, label = "Anchor 3" },
        anchorBackup2Frame = { d = "", t = "text", hidden = true, label = "Anchor 3 frame name" },
        anchorBackup3 = { d = "", t = "text", hidden = true, label = "Anchor 4" },
        anchorBackup3Frame = { d = "", t = "text", hidden = true, label = "Anchor 4 frame name" },
        anchorSrcPoint = { d = "TOP", t = "enum", values = POINTS,
            label = "My point", dep = { field = "anchorEnabled" } },
        -- The cursor is a point, so there is no target point to pick.
        anchorDstPoint = { d = "BOTTOM", t = "enum", values = POINTS,
            label = "Target point",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorOffsetX = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset X", dep = { field = "anchorEnabled" } },
        anchorOffsetY = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset Y", dep = { field = "anchorEnabled" } },
        anchorMatchWidth = { d = false, t = "bool", hidden = true, label = "Match target width" },
        anchorMatchWidthAdjust = { d = 0, t = "int", min = -200, max = 200, hidden = true,
            label = "Match width adjust" },
    } },
    swipe = { push = true, inherit = true, kinds = CD, fields = {
        showSwipe = { d = true,  t = "bool", label = "Cooldown swipe" },
        gcdSwipe = { d = "hidden", t = "enum", values = GCD_LOOKS, labels = GCD_LOOK_LABELS,
            kinds = { spell = true }, label = "GCD" },
        gcdSwipeColor = { d = { 0, 0, 0, 0.5 }, t = "color", alpha = true, kinds = { spell = true },
            label = "GCD swipe color", dep = { field = "gcdSwipe", anyOf = GCD_SWIPE_DRAWN } },
        -- a wand shot exists on WoW Forever only
        wandSwipe = { foreverOnly = true, d = "hidden", t = "enum", values = GCD_LOOKS, labels = GCD_LOOK_LABELS,
            kinds = { spell = true }, classOnly = WAND_CLASSES, label = "Wand GCD" },
        wandSwipeColor = { foreverOnly = true, d = { 0, 0, 0, 0.5 }, t = "color", alpha = true, kinds = { spell = true },
            classOnly = WAND_CLASSES, label = "Wand swipe color",
            dep = { field = "wandSwipe", anyOf = GCD_SWIPE_DRAWN } },
        -- a charge on its way back: the GCD (or the wand's lock) over the recharge
        gcdOnRecharge = { d = false, t = "bool", kinds = { spell = true }, showIf = ChargeShows, label = "GCD while recharging",
            desc = "Shows the GCD over the recharge, like the game's action bars.",
            dep = { field = "gcdSwipe", notValue = "hidden", orShows = function(rec)
                return NS.IsForever == true and NS.Store.Resolve(rec, "swipe", "wandSwipe") ~= "hidden"
            end } },
        -- While a charge spell still has a charge (recharging), these two hold
        -- back the dark fill or the edge until every charge is spent.
        swipeWaitForNoCharges = { d = false, t = "bool", kinds = { spell = true }, label = "Swipe only when no charges", dep = { field = "showSwipe" } },
        showEdge  = { d = true,  t = "bool", label = "Swipe edge" },
        edgeWaitForNoCharges = { d = false, t = "bool", kinds = { spell = true }, label = "Edge only when no charges", dep = { field = "showEdge" } },
        showBling = { d = true,  t = "bool", label = "Finish flash" },
        reverse   = { d = false, t = "bool", label = "Reverse swipe", dep = { field = "showSwipe" } },
        swipeColor = { d = { 0, 0, 0, 0.8 }, t = "color", alpha = true, label = "Swipe color", dep = { field = "showSwipe" } },
        -- 1.8 matches the Cooldown Manager's edge. CooldownFrameTemplate's own
        -- 1.0 draws a stubby line that stops short of the icon corner.
        edgeScale = { d = 1.8, t = "num", min = 0.1, max = 6, label = "Edge scale", dep = { field = "showEdge" } },
        edgeColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Edge color", dep = { field = "showEdge" } },
        swipeInset = { d = 0, t = "int", min = -20, max = 40, label = "Swipe inset", skin = true,
            dep = { { field = "showSwipe" }, { field = "separateInsets", value = false } } },
        separateInsets = { d = false, t = "bool", label = "Separate inset W/H", dep = { field = "showSwipe" }, skin = true },
        swipeInsetX = { adv = "inset", d = 0, t = "int", min = -20, max = 40, label = "Swipe inset W", skin = true,
            dep = { { field = "showSwipe" }, { field = "separateInsets" } } },
        swipeInsetY = { adv = "inset", d = 0, t = "int", min = -20, max = 40, label = "Swipe inset H", skin = true,
            dep = { { field = "showSwipe" }, { field = "separateInsets" } } },
    } },
    auraMissing = { push = true, inherit = true, kinds = AU, fields = {
        -- dyn: a Dynamic aura group packs what shows, so there it starts off,
        -- unless the icon is set up for its missing state (Store.MissingSetUp)
        showWhileMissing = { d = true, dyn = false, t = "bool", label = "Show while missing",
            dynUnless = function(rec) return NS.Store.MissingSetUp(rec) end },
        -- Art while missing: 0 falls back to Appearance's Custom icon, then the
        -- first tracked spell's art.
        missingIconFrom = { noDefault = true, inherit = false, d = "icon", t = "enum", values = ICON_FROM, labels = ICON_FROM_LABELS,
            label = "Missing icon from", dep = { field = "showWhileMissing" } },
        missingIcon = { noDefault = true, inherit = false, d = 0, t = "id", label = "Missing icon ID", dep = { field = "showWhileMissing" } },
        missingDesaturate = { d = true, t = "bool", label = "Desaturate while missing", dep = { field = "showWhileMissing" } },
        -- The default missing look is the desaturated art at full opacity.
        missingAlpha = { d = 1, t = "num", min = 0, max = 1, label = "Missing alpha", dep = { field = "showWhileMissing" } },
        missingTintEnabled = { d = false, t = "bool", label = "Missing tint", dep = { field = "showWhileMissing" } },
        missingTintColor = { d = { 0.5, 0.5, 0.5, 1 }, t = "color", label = "Missing tint color",
            dep = { { field = "showWhileMissing" }, { field = "missingTintEnabled" } } },
        -- the missing look's border: the game's button covers it while the aura is up
        missingBorderOn = { d = false, t = "bool", label = "Missing border", dep = { field = "showWhileMissing" } },
        missingBorderColor = { d = { 1, 0.35, 0.35, 1 }, t = "color", alpha = true, label = "Missing border color",
            dep = { { field = "showWhileMissing" }, { field = "missingBorderOn" } } },
        -- The aura twin of states.preserveDurationText (aura icons have no
        -- States tab). On by default: the missing dim touches only the art.
        missingPreserveText = { d = true, t = "bool", label = "Keep texts bright while missing", dep = { field = "showWhileMissing" } },
    } },
    -- The look while the aura is up, drawn on the engine button the game shows
    -- exactly then, so it works in combat with no presence read. That button is
    -- locked in combat (and in instances): the glow is textures and engine
    -- animations, and a glow gate moves it onto a button of its own (DriverAura).
    -- A spell icon with "Aura on this icon" on draws this on its own button.
    auraActive = { push = true, inherit = true, kinds = AAX, fields = {
        -- On a spell, item or trinket icon the button wears the aura's own art by
        -- default: the icon turns into the aura while it is up. "Its own icon"
        -- keeps the cooldown's picture; Active icon below overrides both.
        -- drawn as a switch (on = the aura's picture, off = the icon's own)
        overlayArt = { d = "aura", t = "enum", values = { "spell", "aura" }, kinds = SPX,
            labels = { spell = "Its own icon", aura = "The aura's icon" }, switch = { on = "aura", off = "spell" },
            label = "Show the aura's icon", showIf = function(r) return Schema.OverlayArtShows(r) end,
            desc = "Off: the icon keeps its own picture while the aura is up, with the aura's time and stacks on it." },
        -- Greys the cooldown under a spell icon's aura button for good. The
        -- button covers it while the aura is up, so it reads grey exactly while
        -- the aura is down. It wins over every other desaturation.
        overlayDesatInactive = { d = false, t = "bool", kinds = SPX,
            label = "Desaturate while the aura is down" },
        -- The same way, its art, border and swipe at an opacity and a tint of
        -- their own; the texts keep theirs (they show over the aura too).
        overlayAlphaInactive = { d = 1, t = "num", min = 0, max = 1, kinds = SPX, showIf = AuraCovers,
            label = "Opacity while the aura is down" },
        overlayTintInactiveOn = { d = false, t = "bool", kinds = SPX, showIf = AuraCovers,
            label = "Tint while the aura is down" },
        overlayTintInactiveColor = { d = { 1, 0.35, 0.35, 1 }, t = "color", kinds = SPX, showIf = AuraCovers,
            label = "Tint color while the aura is down", dep = { field = "overlayTintInactiveOn" } },
        -- its border and art while the aura is down, under the aura's button the same way
        overlayBorderInactiveOn = { d = false, t = "bool", kinds = SPX, showIf = AuraCovers,
            label = "Border while the aura is down" },
        overlayBorderInactiveColor = { d = { 1, 0.35, 0.35, 1 }, t = "color", alpha = true, kinds = SPX,
            showIf = AuraCovers, label = "Border color while the aura is down", dep = { field = "overlayBorderInactiveOn" } },
        overlayIconInactiveFrom = { noDefault = true, inherit = false, d = "icon", t = "enum", values = ICON_FROM,
            labels = ICON_FROM_LABELS, kinds = SPX, showIf = AuraCovers, label = "Icon from while the aura is down" },
        overlayIconInactive = { noDefault = true, inherit = false, d = 0, t = "id", kinds = SPX, showIf = AuraCovers,
            label = "Icon ID while the aura is down" },
        -- 0 falls back to Appearance's Custom icon, then the aura's art. It is
        -- our texture on the engine button, so it holds in combat.
        activeIconFrom = { noDefault = true, inherit = false, d = "icon", t = "enum", values = ICON_FROM, labels = ICON_FROM_LABELS,
            label = "Active icon from" },
        activeIcon = { noDefault = true, inherit = false, d = 0, t = "id", label = "Active icon ID" },
        activeAlpha = { d = 1.0, t = "num", min = 0, max = 1, label = "Active alpha" },
        -- The twin of auraMissing.missingPreserveText: a dimmed (not hidden)
        -- active look keeps its texts bright. A spell icon's aura phase follows
        -- the spell's own states.preserveDurationText instead.
        activePreserveText = { d = true, t = "bool", kinds = AU, label = "Keep texts bright while active" },
        -- the old pick, read once on load into overlayCover and the parts
        -- (Store.FoldAuraParts); no row of its own
        activeShows = { d = "aura", t = "enum", values = { "aura", "glows" }, labels = { "The aura", "Only its glows" },
            kinds = SPX, hidden = true, label = "While the aura is up, show" },
        -- a cooldown icon's aura over its cooldown: its picture covers the
        -- cooldown's swipe and time while up; off, the cooldown stays seen and the
        -- aura adds only its parts (time, stacks, swipe, glow)
        overlayCover = { d = true, t = "bool", kinds = SPX, showIf = ButtonOverShows,
            label = "Hide the cooldown while the aura is up",
            desc = "The aura's picture covers the cooldown's swipe and time while it is up. Off: the cooldown stays seen under the aura's parts." },
        -- the Effects tab list's order on such an icon, top first (higher wins;
        -- DriverAura.OrderMarks): its arrows write it, no row of its own
        lookOrder = { d = "", t = "text", kinds = SPX, noDefault = true, inherit = false,
            label = "Effects order" },
        -- The twin of states.preserveSwipe on the live button's own swipe.
        activePreserveSwipe = { d = false, t = "bool", kinds = AU, label = "Keep the swipe bright while active",
            desc = "The swipe keeps its own opacity while Active opacity dims the icon, so only the art fades." },
        -- Custom texts out of the active dim, whatever Keep texts bright says
        -- (a hidden active look still hides them).
        activeLabelsBright = { d = false, t = "bool", kinds = AU, label = "Custom texts keep full opacity",
            desc = "Custom texts stay at full opacity while the active look dims, whatever Keep texts bright says." },
        activeDesaturate = { d = false, t = "bool", label = "Desaturate while active" },
        activeTintEnabled = { d = false, t = "bool", label = "Active tint" },
        activeTintColor = { d = { 1, 1, 1, 1 }, t = "color", label = "Active tint color", dep = { field = "activeTintEnabled" } },
        -- The live look's border, or a skin's, on the game's button: set at its
        -- styling, so it holds in combat with nothing read.
        activeBorderOn = { d = false, t = "bool", label = "Active border",
            desc = "While the aura is up, the border takes its own color. A skin's border takes it too." },
        activeBorderColor = { d = { 1, 0.82, 0, 1 }, t = "color", alpha = true, label = "Active border color",
            dep = { field = "activeBorderOn" } },
        -- Engine-driven like the glow's time gate (DriverAura.TimeGateFrac):
        -- not in a Dynamic group, nor on a "you, then your target" icon.
        activeTimeOnly = { d = false, t = "bool", kinds = AU, showIf = TimeGateShows,
            label = "Active opacity starts near the end",
            desc = "Active's opacity waits until little time is left on the aura; before that the icon takes Before that's opacity." },
        -- 0: hidden until then. Above 0 the button keeps its swipe and texts
        -- and a copy of its art and border shows at this opacity until then.
        activeTimeBefore = { d = 0, t = "num", min = 0, max = 1, kinds = AU, showIf = TimeGateShows,
            label = "Before that (active)", desc = "How visible the icon is while the aura is up, until Active's opacity starts.",
            dep = { field = "activeTimeOnly" } },
        activeTimeUnit = { d = "pct", t = "enum", values = { "pct", "sec" }, kinds = AU, showIf = TimeGateShows,
            labels = { pct = "Percent of the aura", sec = "Seconds" },
            label = "Time left in", dep = { field = "activeTimeOnly" },
            onSet = function(rec) Schema.FillTimeLength(rec) end },
        activeTimePct = { d = 30, t = "int", min = 1, max = 99, kinds = AU, showIf = TimeGateShows,
            label = "Show under this % left",
            dep = { { field = "activeTimeOnly" }, { field = "activeTimeUnit", value = "pct" } } },
        activeTimeSec = { d = 3, t = "num", min = 0.5, max = 3600, step = 0.5, fmt = "%g", kinds = AU,
            showIf = TimeGateShows, label = "Show under this many seconds left",
            dep = { { field = "activeTimeOnly" }, { field = "activeTimeUnit", value = "sec" } } },
        activeTimeLen = { d = 0, t = "int", min = 0, max = 3600, kinds = AU, showIf = TimeGateShows,
            label = "Full length of the aura (sec)",
            desc = "How long the aura lasts from a fresh cast, such as 24. Picking Seconds fills it from the spell's tooltip. Empty: always shown.",
            dep = { { field = "activeTimeOnly" }, { field = "activeTimeUnit", value = "sec" } } },
        -- The stacks state: holds while the aura is up at a count (the rule);
        -- its look applies only then. Engine-driven like the time gate
        -- (DriverAura.CountGate): the game fills a bar by the stacks. Opacity
        -- 0 cuts the whole look away; under 1, grey and tint redraw the art and
        -- border at that count, the swipe and texts over them; its glow shows only then.
        stacksRule = { d = "any", t = "enum", values = Schema.COUNT_RULES, labels = Schema.COUNT_RULE_LABELS,
            kinds = AAX, showIf = CountGateShows, label = "Stacks",
            desc = "Holds while the aura is up at this many stacks. Its effects apply only then." },
        stacksA = { d = 3, t = "int", min = 1, max = 99, input = true, kinds = AAX, showIf = CountGateShows,
            label = "Stack count", dep = { field = "stacksRule", notValue = "any" } },
        stacksB = { d = 5, t = "int", min = 1, max = 99, input = true, kinds = AAX, showIf = CountGateShows,
            label = "Up to stacks", dep = { field = "stacksRule", value = "between" } },
        stacksAlpha = { d = 1, t = "num", min = 0, max = 1, kinds = AAX, showIf = CountGateShows,
            label = "Opacity at that count", dep = { field = "stacksRule", notValue = "any" },
            desc = "Art and border at this opacity while it holds; texts and the swipe stay bright. 0% hides all but what Keep bright names." },
        stacksDesaturate = { d = false, t = "bool", kinds = AAX, showIf = CountGateShows,
            label = "Desaturate at that count", dep = { field = "stacksRule", notValue = "any" } },
        stacksTintEnabled = { d = false, t = "bool", kinds = AAX, showIf = CountGateShows,
            label = "Tint at that count", dep = { field = "stacksRule", notValue = "any" } },
        stacksTintColor = { d = { 1, 0.3, 0.3, 1 }, t = "color", kinds = AAX, showIf = CountGateShows,
            label = "Tint color at that count",
            dep = { { field = "stacksRule", notValue = "any" }, { field = "stacksTintEnabled" } } },
        stacksKeep = { d = "none", t = "enum", values = { "none", "texts", "rest" }, labels = Schema.COUNT_KEEP_LABELS,
            kinds = AAX, showIf = CountGateShows, label = "Keep bright at that count",
            desc = "What still shows at 0%. All but the art: the swipe, the texts and the glows stay.",
            dep = { { field = "stacksRule", notValue = "any" }, { field = "stacksAlpha", value = 0 } } },
        stacksHideSwipe = { d = false, t = "bool", kinds = AU, label = "Hide swipe and countdown",
            desc = "No swipe, edge or countdown at this count. The art, the count, custom texts and glows stay.",
            dep = { field = "stacksRule", notValue = "any" } },
        -- Only its glows draws no art: this draws the icon at the count
        stacksShowArt = { d = false, t = "bool", kinds = SPX, label = "Show the icon",
            showIf = function(rec)
                local F = NS.Factory
                return CountGateShows(rec) and F ~= nil and F.AuraGlowOnly ~= nil and F.AuraGlowOnly(rec)
            end,
            dep = { field = "stacksRule", notValue = "any" },
            desc = "Draws the icon at this count, for an aura set to show only its glows." },
        activeGlow = { d = false, t = "bool", label = "Glow while active" },
        -- The gates ride a lane: the icon's own (DriverAura) or its Dynamic
        -- row's (AD_DriverAuraRows). The pick is one of the icon's spells, its
        -- ranks by name; 0 = any of them.
        -- A cooldown icon's aura in list order has it too: each listed aura's
        -- own button draws the glows set for it (DriverAura RankOpts).
        activeGlowFor = { noDefault = true, inherit = false, d = 0, t = "id", auraSpellPick = true,
            kinds = AAX, label = "Glow for",
            showIf = function(rec)
                local DA = NS.DriverAura
                if DA == nil then return false end
                if rec.kind ~= "aura" then
                    local sh = DA.ShapeFor(rec)
                    return sh ~= nil and DA.ListRanks(sh) ~= nil and #DA.GlowSpellGroups(sh) > 1
                end
                return DA.GlowGateOK(rec) and #DA.GlowSpellGroups(rec.driver) > 1
            end,
            desc = "Any of the icon's spells, or only one of them (its ranks together). Works in combat.",
            dep = { { field = "activeGlow" }, { field = "activeGlowWhen", notValue = "missing" },
                { field = "activeGlowWhen", notValue = "both" } } },
        -- on a spell icon, its aura overlay's glow (a lane of its own)
        activeGlowCombatOnly = { d = false, t = "bool", kinds = AAX,
            label = "Glow only in combat",
            showIf = function(rec)
                local DA = NS.DriverAura
                return DA ~= nil and (DA.GlowGateOK(rec) or DA.OverlayGlowLaneOK(rec))
            end,
            desc = "The glow waits for combat; out of combat the icon shows without it.",
            dep = { field = "activeGlow" } },
        -- (an aura that covers the icon hides them as it is)
        activeGlowHideLower = { d = false, t = "bool", kinds = SPX, label = "Aura glow hides the glows under it",
            showIf = Schema.HideLowerGate("overlay", function(rec)
                return not (NS.Factory and NS.Factory.AuraCovers and NS.Factory.AuraCovers(rec))
            end),
            desc = "While this glow shows, no trigger lower in the list glows.",
            dep = { { field = "activeGlow" }, { field = "activeGlowWhen", value = "always" } } },
        -- A combined trigger on a cooldown icon's aura glow ("Ready and aura
        -- missing"): the spell's states and the conditions the glow also waits
        -- for, comma lists. The Effects tab's WHEN row writes them.
        activeGlowState = { d = "", t = "text", kinds = SPX, noDefault = true, inherit = false,
            label = "Glow waits for the spell's state" },
        activeGlowAnd = { d = "", t = "text", kinds = SPX, noDefault = true, inherit = false,
            label = "Glow waits for conditions" },
        -- a combined trigger's look on the spell's own art, which the aura's
        -- button covers while the aura is up (its Aura missing part)
        -- Any of: any one part is enough (the trigger's own state is one of them)
        activeGlowAny = { d = false, t = "bool", kinds = SPX, noDefault = true, inherit = false,
            label = "Any of its parts" },
        activeGlowGrey = { d = false, t = "bool", kinds = SPX, noDefault = true, inherit = false,
            label = "Grey out" },
        activeGlowTint = { d = false, t = "bool", kinds = SPX, noDefault = true, inherit = false,
            label = "Tint" },
        activeGlowTintColor = { d = { 1, 0.35, 0.35, 1 }, t = "color", kinds = SPX, noDefault = true, inherit = false,
            label = "Tint color" },
        -- Engine-driven, no reads. Forever opens no pandemic window: "pandemic"
        -- draws the last 30% there and is never offered.
        activeGlowWhen = { d = "always", t = "enum", values = { "always", "pandemic", "time", "missing", "both", "parts" },
            labels = { always = "While the aura is up", pandemic = NS.IsForever == true and "In the last 30%" or "In the pandemic window",
                time = "When little time is left", missing = "While the aura is missing", both = "Always",
                parts = "While its parts hold" },
            -- parts: a combined trigger with no aura part (UI\AD_CombinedTriggers.lua), never picked here
            valueIf = { pandemic = function(r)
                    if NS.IsForever == true then return false end
                    -- the game's window is the aura's: not a totem's time or a set duration's
                    local DA = NS.DriverAura
                    return r == nil or r.kind == "aura" or (DA ~= nil and DA.ShapeFor ~= nil and DA.ShapeFor(r) ~= nil)
                end,
                parts = function() return false end,
                missing = function(r)
                    local DA = NS.DriverAura
                    return DA ~= nil and DA.MissingGlowOK ~= nil and DA.MissingGlowOK(r)
                end,
                both = function(r)
                    local DA = NS.DriverAura
                    return DA ~= nil and DA.HolderGlowOK ~= nil and DA.HolderGlowOK(r)
                end },
            desc = NS.IsForever == true
                and "While the aura is up, only once little time is left, only while the aura is missing, or always. Works in combat."
                or "The pandemic window is when a recast wastes no time, right on extended DoTs too. Auras without one never glow with it.",
            label = "Glow when", dep = { { field = "activeGlow" }, { field = "activeGlowState", empty = true },
                { field = "activeGlowAnd", empty = true } },
            onSetSlot = function(rec, _, suf) Schema.FillGlowLength(rec, suf) end },
        -- Both count what is really left; seconds need the aura's length only
        -- where Schema.GlowLengthShows says so.
        activeGlowTimeUnit = { d = "pct", t = "enum", values = { "pct", "sec" },
            labels = { pct = "Percent of the aura", sec = "Seconds" },
            label = "Time left in", dep = { { field = "activeGlow" }, { field = "activeGlowWhen", value = "time" } },
            onSetSlot = function(rec, _, suf) Schema.FillGlowLength(rec, suf) end },
        activeGlowTimePct = { d = 30, t = "int", min = 1, max = 99, label = "Glow under this % left",
            dep = { { field = "activeGlow" }, { field = "activeGlowWhen", value = "time" },
                { field = "activeGlowTimeUnit", value = "pct" } } },
        activeGlowTimeSec = { d = 5, t = "num", min = 0.5, max = 3600, step = 0.5, fmt = "%g",
            label = "Glow under this many seconds left",
            dep = { { field = "activeGlow" }, { field = "activeGlowWhen", value = "time" },
                { field = "activeGlowTimeUnit", value = "sec" } } },
        activeGlowAuraLength = { d = 0, t = "int", min = 0, max = 3600, label = "Full length of the aura (sec)",
            desc = "Needed while the countdown's colors are in percent: how long a fresh cast lasts, such as 24. Empty: it glows all the time.",
            showIf = function(rec) return Schema.GlowLengthShows(rec, "") end,
            dep = { { field = "activeGlow" }, { field = "activeGlowWhen", value = "time" },
                { field = "activeGlowTimeUnit", value = "sec" } } },
        activeGlowType = { d = "button", t = "enum", values = AURA_GLOW_STYLES, labels = GLOW_STYLE_LABELS, label = "Active glow style", dep = { field = "activeGlow" } },
        activeGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", label = "Active glow color", dep = { field = "activeGlow" } },
        activeGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, label = "Active glow speed",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", anyOf = GLOW_SPEED_STYLES } } },
        activeGlowLines = { adv = "glow", d = 8, t = "int", min = 1, max = 16, label = "Active glow lines",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", value = "pixel" } } },
        activeGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, label = "Active glow thickness",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", value = "pixel" } } },
        -- On the live button this picks one of the dash texture's 8 bands.
        activeGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, label = "Active glow line length (0 = auto)",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", value = "pixel" } } },
        activeGlowParticles = { adv = "glow", d = 4, t = "int", min = 1, max = 16, label = "Active glow particles",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", value = "autocast" } } },
        activeGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, label = "Active glow intensity",
            dep = { field = "activeGlow" } },
        activeGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, label = "Active glow size",
            dep = { { field = "activeGlow" }, { field = "activeGlowType", anyOf = GLOW_SIZE_STYLES } } },
        activeGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Active glow X offset",
            dep = { field = "activeGlow" } },
        activeGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Active glow Y offset",
            dep = { field = "activeGlow" } },
        activeGlowMoveX = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Active glow move X",
            dep = { field = "activeGlow" } },
        activeGlowMoveY = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Active glow move Y",
            dep = { field = "activeGlow" } },
        -- a Missing glow takes them on a layer of its own (DriverAura MG),
        -- which a Dynamic group's rows do not have
        activeGlowStrata = { adv = "glow", d = "inherit", t = "enum", values = { "inherit", "LOW", "MEDIUM", "HIGH", "DIALOG" }, label = "Active glow strata",
            showIf = function(rec) return Schema.GlowLayerOK(rec, "") end,
            dep = { field = "activeGlow" } },
        activeGlowLevel = { adv = "glow", d = 7, t = "int", min = 1, max = 30, label = "Active glow frame level",
            showIf = function(rec) return Schema.GlowLayerOK(rec, "") end,
            dep = { field = "activeGlow" } },
    } },
    -- The engine button's swipe is our own Cooldown widget, so its look is
    -- plain writes; spell icons with the aura overlay use it too.
    auraSwipe = { push = true, inherit = true, kinds = AAX, fields = {
        swipeShow = { d = true, t = "bool", label = "Aura swipe" },
        -- Colour and direction default per kind (two fields, one label): aura
        -- icons get the reversed dark swipe, a spell's aura phase the Cooldown
        -- Manager's unreversed gold (CooldownViewerConstants.ITEM_AURA_COLOR).
        swipeColor = { d = { 0, 0, 0, 0.8 }, t = "color", alpha = true, kinds = AU, label = "Aura swipe color", dep = { field = "swipeShow" } },
        overlaySwipeColor = { d = { 1, 0.95, 0.57, 0.7 }, t = "color", alpha = true, kinds = SPX, label = "Aura swipe color",
            dep = { field = "swipeShow" } },
        swipeReverse = { d = true, t = "bool", kinds = AU, label = "Reverse aura swipe", dep = { field = "swipeShow" } },
        overlaySwipeReverse = { d = false, t = "bool", kinds = SPX, label = "Reverse aura swipe",
            dep = { field = "swipeShow" } },
        swipeEdge = { d = false, t = "bool", label = "Aura swipe edge" },
        -- As on the cooldown swipe: 1.8 is the Cooldown Manager's edge length.
        edgeColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Aura edge color", dep = { field = "swipeEdge" } },
        edgeScale = { d = 1.8, t = "num", min = 0.1, max = 6, label = "Aura edge scale", dep = { field = "swipeEdge" } },
        swipeBling = { d = false, t = "bool", label = "Aura finish flash" },
        -- the aura swipe pulled in from the button's edges (positive shrinks)
        swipeInset = { d = 0, t = "int", min = -20, max = 40, label = "Aura swipe inset",
            dep = { { field = "swipeShow" }, { field = "separateInsets", value = false } } },
        separateInsets = { d = false, t = "bool", label = "Separate aura swipe inset W/H", dep = { field = "swipeShow" } },
        swipeInsetX = { adv = "inset", d = 0, t = "int", min = -20, max = 40, label = "Aura swipe inset W",
            dep = { { field = "swipeShow" }, { field = "separateInsets" } } },
        swipeInsetY = { adv = "inset", d = 0, t = "int", min = -20, max = 40, label = "Aura swipe inset H",
            dep = { { field = "swipeShow" }, { field = "separateInsets" } } },
    } },
    text = { push = true, inherit = true, fields = {
        durationText = { kinds = DUR, d = true, t = "bool", label = "Duration text", short = "Show" },
        -- "global" follows its group's, then Settings > Timers.
        durationRounding = { kinds = DUR, d = "global", t = "enum", values = { "global", "up", "down" },
            labels = { global = "Same as group or Settings", up = "Round up", down = "Round down" },
            label = "Round timer numbers", dep = DURATION_ON },
        -- spaces between the number and its unit; empty follows Settings > Timers
        durationUnitGap = { kinds = DUR, d = "", t = "text", label = "Space before units",
            desc = "Spaces between the number and its unit: 0 reads 3m, 1 reads 3 m. Empty: as in Settings.",
            hintFn = function() return "Same as Settings" end, dep = DURATION_ON },
        durationSize = { kinds = DUR, showIf = DurationSpotShows, d = 14, t = "int", min = 6, max = 32, label = "Duration text size", short = "Size", dep = DURATION_ON },
        -- every text on the icon: on (as shipped), sizes are for a 36 px icon and follow its height
        textScale = { kinds = DUR, d = true, t = "bool", label = "Scale text with icon size",
            desc = "On: sizes are for a 36 px icon and follow its height. Off: every text on this icon draws at the size you set." },
        durationColor = { kinds = DUR, showIf = DurationSpotShows, d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Duration text color", short = "Color", dep = DURATION_ON },
        -- A baked NumericRuleFormatter renders the countdown from the real
        -- remaining time, so it works on secret durations with no ticker. M:SS
        -- ("1:30") from 60 s up to this many seconds, "12 m" above; 0 = off.
        durationAbbrev = { kinds = DUR, d = 600, t = "enum", values = ABBREV_VALUES, labels = ABBREV_LABELS,
            label = "Minutes and seconds (1:30)", dep = DURATION_ON },
        durationShadow = { kinds = DUR, adv = "text", d = false, t = "bool", label = "Duration text shadow", short = "Shadow", dep = DURATION_ON },
        durationShadowColor = { kinds = DUR, adv = "text", d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Duration shadow color", short = "Shadow color",
            dep = { DURATION_ON, { field = "durationShadow" } } },
        durationShadowX = { kinds = DUR, adv = "text", d = 1, t = "int", min = -5, max = 5, label = "Duration shadow X", short = "Shadow X",
            dep = { DURATION_ON, { field = "durationShadow" } } },
        durationShadowY = { kinds = DUR, adv = "text", d = -1, t = "int", min = -5, max = 5, label = "Duration shadow Y", short = "Shadow Y",
            dep = { DURATION_ON, { field = "durationShadow" } } },
        durationDecimals = { kinds = DUR, d = false, t = "bool", label = "Decimal seconds", dep = DURATION_ON },
        durationDecimalThreshold = { kinds = DUR, d = 10, t = "int", min = 2, max = 60, label = "Decimals under (seconds)",
            dep = { DURATION_ON, { field = "durationDecimals" } } },
        -- A blank breakpoint from these seconds up: the countdown waits, with
        -- no ticker, until little time is left. 0 = always shown.
        durationShowBelow = { kinds = DUR, d = 0, t = "int", min = 0, max = 3600, label = "Show under (seconds, 0 = always)",
            desc = "The countdown stays hidden until this many seconds are left.", dep = DURATION_ON },
        durationOutline = { kinds = DUR, adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            label = "Duration text outline", short = "Outline", dep = DURATION_ON },
        durationFont = { kinds = DUR, d = "", t = "text", font = true, label = "Duration text font", short = "Font", dep = DURATION_ON },
        durationAnchor = { kinds = DUR, showIf = DurationSpotShows, d = "CENTER", t = "enum",
            values = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "LEFT", "RIGHT" },
            label = "Duration text anchor", short = "Anchor", dep = DURATION_ON },
        durationX = { kinds = DUR, showIf = DurationSpotShows, adv = "text", d = 0, t = "int", min = -50, max = 50, label = "Duration text X", short = "Offset X", dep = DURATION_ON },
        durationY = { kinds = DUR, showIf = DurationSpotShows, adv = "text", d = 0, t = "int", min = -50, max = 50, label = "Duration text Y", short = "Offset Y", dep = DURATION_ON },
        -- not an aura's: the game's button draws it
        durationStrata = { kinds = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true,
            special = true }, adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Duration text strata", short = "Strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "durationPinTo", true) end, dep = { field = "durationText" } },
        -- the swipe's own countdown rides its carrier under the swipe, so it
        -- still hides with it; under an aura overlay it stays on the swipe
        durationPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            kinds = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true },
            label = "Duration text pinned to", short = "Pinned to", dep = { field = "durationText" } },
        durationPinTarget = { noDefault = true, inherit = false, d = "", t = "text",
            kinds = { spell = true, item = true, trinket = true, timer = true, totem = true, enchant = true, special = true },
            label = "Duration text pin target", short = "Pin target", dep = { field = "durationText" } },
        -- Whether a charge is left comes from the shadow.
        hideDurWithCharges = { d = false, t = "bool", kinds = SP, label = "Hide duration while charges remain",
            dep = { field = "durationText" } },
        -- A cooldown icon's own countdown over its aura, at a spot of its own
        -- (Factory CdNum, a bound copy on the text host); the rows above then
        -- style the aura's number alone. Font and outline as above.
        cdTextOwn = { d = false, t = "bool", kinds = CD_AURA, showIf = ButtonOverShows,
            label = "Cooldown text always shows",
            desc = "The cooldown's number shows over the aura too, at its own spot. The rows above then style the aura's number.",
            dep = { field = "durationText" } },
        -- the aura's own countdown and stack count on a cooldown icon, each its
        -- own part; the duration and stack rows style them
        auraTime = { d = true, t = "bool", kinds = SPX, showIf = ButtonOverShows, label = "Aura time left", short = "Show" },
        auraStacks = { d = true, t = "bool", kinds = SPX, showIf = ButtonOverShows, label = "Aura stacks", short = "Show" },
        -- each in a look of its own; off, both wear the rows above. Their
        -- fields are made from the shared ones (Schema.AURA_OWN_TEXT). A
        -- trinket has no count of its own, so its stack rows are the aura's.
        auraTimeOwn = { d = false, t = "bool", kinds = SPX, showIf = ButtonOverShows, label = "Aura time has its own look",
            short = "Own look", desc = "Its own font, size, color and place. Off: the same as the icon's duration text.",
            dep = { field = "auraTime" }, onSet = function(rec, v) if v then Schema.SeedOwnText(rec, "auraTime") end end },
        auraStacksOwn = { d = false, t = "bool", kinds = { spell = true, item = true, timer = true }, showIf = ButtonOverShows,
            label = "Aura stacks have their own look", short = "Own look",
            desc = "Their own font, size, color and place. Off: the same as the icon's stack text.",
            dep = { field = "auraStacks" }, onSet = function(rec, v) if v then Schema.SeedOwnText(rec, "auraStacks") end end },
        cdTextAnchor = { d = "TOP", t = "enum", kinds = CD_AURA, showIf = ButtonOverShows,
            values = { "CENTER", "TOP", "BOTTOM", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "LEFT", "RIGHT" },
            label = "Cooldown text anchor", short = "Anchor", dep = { { field = "durationText" }, { field = "cdTextOwn" } } },
        cdTextX = { d = 0, t = "int", min = -50, max = 50, kinds = CD_AURA, showIf = ButtonOverShows,
            label = "Cooldown text X", short = "Offset X", dep = { { field = "durationText" }, { field = "cdTextOwn" } } },
        cdTextY = { d = 0, t = "int", min = -50, max = 50, kinds = CD_AURA, showIf = ButtonOverShows,
            label = "Cooldown text Y", short = "Offset Y", dep = { { field = "durationText" }, { field = "cdTextOwn" } } },
        cdTextSize = { d = 12, t = "int", min = 6, max = 32, kinds = CD_AURA, showIf = ButtonOverShows,
            label = "Cooldown text size", short = "Size", dep = { { field = "durationText" }, { field = "cdTextOwn" } } },
        cdTextColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = CD_AURA, showIf = ButtonOverShows,
            label = "Cooldown text color", short = "Color", dep = { { field = "durationText" }, { field = "cdTextOwn" } } },
        -- Bands bake into the countdown formatter as color escapes, so the
        -- engine colors the text from the real remaining time. A band colors
        -- values under its seconds (0 = off); above them, the plain color.
        -- durBandCount bands are in play: one when switched on, "+ Add band"
        -- for more (Schema.OLD_BANDS keeps the looks from before the count).
        durationColorBands = { kinds = DUR, d = false, t = "bool", label = "Color by remaining time",
            dep = DURATION_ON },
        durBand1Sec = { kinds = DUR, d = 5, t = "int", min = 0, max = 3600, label = "Band 1: under (seconds)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent", notValue = true } } },
        durBand1Color = { kinds = DUR, d = { 0.9, 0.15, 0.15, 1 }, t = "color", label = "Band 1 color",
            dep = { DURATION_ON, { field = "durationColorBands" } } },
        durBand2Sec = { kinds = DUR, d = 60, t = "int", min = 0, max = 3600, label = "Band 2: under (seconds)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent", notValue = true }, { field = "durBandCount", min = 2 } } },
        durBand2Color = { kinds = DUR, d = { 0.95, 0.75, 0.2, 1 }, t = "color", label = "Band 2 color",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durBandCount", min = 2 } } },
        durBand3Sec = { kinds = DUR, d = 10, t = "int", min = 0, max = 3600, label = "Band 3: under (seconds)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent", notValue = true }, { field = "durBandCount", min = 3 } } },
        durBand3Color = { kinds = DUR, d = { 1, 0.5, 0.1, 1 }, t = "color", label = "Band 3 color",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durBandCount", min = 3 } } },
        durBand4Sec = { kinds = DUR, d = 120, t = "int", min = 0, max = 3600, label = "Band 4: under (seconds)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent", notValue = true }, { field = "durBandCount", min = 4 } } },
        durBand4Color = { kinds = DUR, d = { 0.48, 0.85, 0.56, 1 }, t = "color", label = "Band 4 color",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durBandCount", min = 4 } } },
        durBand5Sec = { kinds = DUR, d = 300, t = "int", min = 0, max = 3600, label = "Band 5: under (seconds)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent", notValue = true }, { field = "durBandCount", min = 5 } } },
        durBand5Color = { kinds = DUR, d = { 0.4, 0.7, 1, 1 }, t = "color", label = "Band 5 color",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durBandCount", min = 5 } } },
        -- The bands in percent of the duration: the engine colours a bound copy
        -- of the countdown by the time left's share through a step curve, so
        -- it needs no ticker (Factory's Pct).
        durationBandsPercent = { kinds = DUR, d = false, t = "bool", label = "Bands in percent of the duration",
            desc = "Each band colors the countdown under its share of the whole time.",
            dep = { DURATION_ON, { field = "durationColorBands" } } },
        durBand1Pct = { kinds = DUR, d = 10, t = "int", min = 1, max = 99, label = "Band 1: under (percent)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent" } } },
        durBand2Pct = { kinds = DUR, d = 25, t = "int", min = 1, max = 99, label = "Band 2: under (percent)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent" }, { field = "durBandCount", min = 2 } } },
        durBand3Pct = { kinds = DUR, d = 50, t = "int", min = 1, max = 99, label = "Band 3: under (percent)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent" }, { field = "durBandCount", min = 3 } } },
        durBand4Pct = { kinds = DUR, d = 75, t = "int", min = 1, max = 99, label = "Band 4: under (percent)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent" }, { field = "durBandCount", min = 4 } } },
        durBand5Pct = { kinds = DUR, d = 90, t = "int", min = 1, max = 99, label = "Band 5: under (percent)",
            dep = { DURATION_ON, { field = "durationColorBands" }, { field = "durationBandsPercent" }, { field = "durBandCount", min = 5 } } },
        durBandCount = { kinds = DUR, d = 1, t = "int", min = 1, max = 5, adds = "band", label = "Number of time bands",
            dep = { DURATION_ON, { field = "durationColorBands" } } },
        stackText = { d = true, t = "bool", kinds = STK, label = "Stack text", short = "Show" },
        stackSize = { d = 14, t = "int", min = 6, max = 32, kinds = STK_LOOK, showIf = StackSpotShows, label = "Stack text size", short = "Size", dep = STACK_ON },
        stackColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = STK_LOOK, showIf = StackSpotShows, label = "Stack text color", short = "Color", dep = STACK_ON },
        stackOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = STK_LOOK, showIf = StackLookShows, label = "Stack text outline", short = "Outline", dep = STACK_ON },
        stackFont = { d = "", t = "text", font = true, kinds = STK_LOOK, showIf = StackLookShows, label = "Stack text font", short = "Font", dep = STACK_ON },
        stackAnchor = { d = "BOTTOMRIGHT", dk = { groupbuff = "CENTER" }, t = "enum",
            values = { "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT", "TOP", "BOTTOM", "CENTER", "LEFT", "RIGHT" },
            kinds = STK_LOOK, showIf = StackSpotShows, label = "Stack text anchor", short = "Anchor", dep = STACK_ON },
        stackX = { adv = "text", d = 0, t = "int", min = -200, max = 200, kinds = STK_LOOK, showIf = StackSpotShows, label = "Stack text X", short = "Offset X", dep = STACK_ON },
        stackY = { adv = "text", d = 0, t = "int", min = -200, max = 200, kinds = STK_LOOK, showIf = StackSpotShows, label = "Stack text Y", short = "Offset Y", dep = STACK_ON },
        -- A charge spell's count apart from its aura's stack count, which keeps
        -- the rows above (Factory.StyleChargeSpot).
        chargeTextOwn = { d = false, t = "bool", kinds = SP, showIf = ButtonOverShows,
            label = "Charges at their own spot",
            desc = "The charge count takes a spot of its own. The rows above then style the aura's stack count.",
            dep = { field = "stackText" } },
        chargeAnchor = { d = "BOTTOMLEFT", t = "enum", kinds = SP, showIf = ButtonOverShows,
            values = { "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT", "TOP", "BOTTOM", "CENTER", "LEFT", "RIGHT" },
            label = "Charge text anchor", short = "Anchor", dep = { { field = "stackText" }, { field = "chargeTextOwn" } } },
        chargeX = { d = 0, t = "int", min = -200, max = 200, kinds = SP, showIf = ButtonOverShows,
            label = "Charge text X", short = "Offset X", dep = { { field = "stackText" }, { field = "chargeTextOwn" } } },
        chargeY = { d = 0, t = "int", min = -200, max = 200, kinds = SP, showIf = ButtonOverShows,
            label = "Charge text Y", short = "Offset Y", dep = { { field = "stackText" }, { field = "chargeTextOwn" } } },
        chargeSize = { d = 14, t = "int", min = 6, max = 32, kinds = SP, showIf = ButtonOverShows,
            label = "Charge text size", short = "Size", dep = { { field = "stackText" }, { field = "chargeTextOwn" } } },
        chargeColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = SP, showIf = ButtonOverShows,
            label = "Charge text color", short = "Color", dep = { { field = "stackText" }, { field = "chargeTextOwn" } } },
        stackStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = { spell = true, item = true, timer = true,
            ammo = true, enchant = true, special = true, groupbuff = true }, label = "Stack text strata", short = "Strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "stackPinTo") end, dep = { field = "stackText" } },
        stackShadow = { adv = "text", d = false, t = "bool", kinds = STK, label = "Stack text shadow", short = "Shadow", dep = STACK_ON },
        stackShadowColor = { adv = "text", d = { 0, 0, 0, 1 }, t = "color", alpha = true, kinds = STK, label = "Stack shadow color", short = "Shadow color",
            dep = { STACK_ON, { field = "stackShadow" } } },
        stackShadowX = { adv = "text", d = 1, t = "int", min = -5, max = 5, kinds = STK, label = "Stack shadow X", short = "Shadow X",
            dep = { STACK_ON, { field = "stackShadow" } } },
        stackShadowY = { adv = "text", d = -1, t = "int", min = -5, max = 5, kinds = STK, label = "Stack shadow Y", short = "Shadow Y",
            dep = { STACK_ON, { field = "stackShadow" } } },
        -- not an aura's: the game's button draws that count, and it cannot move in combat
        stackPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            kinds = { spell = true, item = true, timer = true, ammo = true, enchant = true, special = true, groupbuff = true },
            label = "Stack text pinned to", short = "Pinned to", dep = { field = "stackText" } },
        stackPinTarget = { noDefault = true, inherit = false, d = "", t = "text",
            kinds = { spell = true, item = true, timer = true, ammo = true, enchant = true, special = true, groupbuff = true },
            label = "Stack text pin target", short = "Pin target", dep = { field = "stackText" } },
        hideChargeAtZero = { d = false, t = "bool", kinds = SP, label = "Hide charge count at zero", dep = { field = "stackText" } },
        -- a Custom icon's count at no stacks: blank, or a "0"; an aura icon's
        -- "0" shows with its Missing look
        stackShowZero = { d = false, t = "bool", kinds = { timer = true, aura = true }, label = "Show count at 0 stacks",
            dep = { field = "stackText" } },
        -- The engine prints an aura's count only above 1 unless it is handed a
        -- NumericRuleFormatter. The same formatter carries a color escape per
        -- breakpoint, so the count stays secret and the engine colors it.
        stackShowSingle = { d = false, t = "bool", kinds = AAX, showIf = AuraCountShows, label = "Show count at 1 stack", dep = STACK_ON },
        -- stkBandCount bands are in play: one when switched on (from 3
        -- stacks, green), "+ Add band" for more.
        stackColorBands = { inherit = false, d = false, t = "bool", kinds = AAX, showIf = AuraCountShows,
            label = "Color by stack count", dep = STACK_ON },
        stkBand1Min = { inherit = false, d = 3, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 1: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" } } },
        stkBand1Color = { inherit = false, d = { 0.48, 0.85, 0.56, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 1 color",
            dep = { STACK_ON, { field = "stackColorBands" } } },
        stkBand2Min = { inherit = false, d = 6, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 2: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 2 } } },
        stkBand2Color = { inherit = false, d = { 0.95, 0.75, 0.2, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 2 color",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 2 } } },
        stkBand3Min = { inherit = false, d = 10, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 3: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 3 } } },
        stkBand3Color = { inherit = false, d = { 0.9, 0.15, 0.15, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 3 color",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 3 } } },
        stkBand4Min = { inherit = false, d = 15, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 4: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 4 } } },
        stkBand4Color = { inherit = false, d = { 0.4, 0.7, 1, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 4 color",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 4 } } },
        stkBand5Min = { inherit = false, d = 20, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 5: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 5 } } },
        stkBand5Color = { inherit = false, d = { 0.75, 0.45, 1, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 5 color",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 5 } } },
        stkBand6Min = { inherit = false, d = 30, t = "int", min = 1, max = 999, kinds = AAX, showIf = AuraCountShows, label = "Band 6: from (stacks)",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 6 } } },
        stkBand6Color = { inherit = false, d = { 1, 1, 1, 1 }, t = "color", kinds = AAX, showIf = AuraCountShows, label = "Band 6 color",
            dep = { STACK_ON, { field = "stackColorBands" }, { field = "stkBandCount", min = 6 } } },
        stkBandCount = { inherit = false, d = 1, t = "int", min = 1, max = 6, kinds = AAX, showIf = AuraCountShows, adds = "band",
            label = "Number of stack bands", dep = { STACK_ON, { field = "stackColorBands" } } },
        -- A charge spell's count colored by its charges (Factory.ApplyChargeBands):
        -- chgBandCount bands in play, drawn in the order of their counts. One
        -- when switched on (from 2, green); each added band reaches lower.
        chargeColorBands = { inherit = false, d = false, t = "bool", kinds = SP, showIf = ChargeShows,
            label = "Color by charges", desc = "The charge count changes color with the charges you have.",
            dep = { field = "stackText" } },
        chgBand1Min = { inherit = false, d = 2, t = "int", min = 0, max = 99, input = true, kinds = SP, showIf = ChargeShows,
            label = "Band 1: from (charges)", dep = { { field = "stackText" }, { field = "chargeColorBands" } } },
        chgBand1Color = { inherit = false, d = { 0.48, 0.85, 0.56, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Band 1 color", dep = { { field = "stackText" }, { field = "chargeColorBands" } } },
        chgBand2Min = { inherit = false, d = 1, t = "int", min = 0, max = 99, input = true, kinds = SP, showIf = ChargeShows,
            label = "Band 2: from (charges)",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 2 } } },
        chgBand2Color = { inherit = false, d = { 0.95, 0.75, 0.2, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Band 2 color",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 2 } } },
        chgBand3Min = { inherit = false, d = 0, t = "int", min = 0, max = 99, input = true, kinds = SP, showIf = ChargeShows,
            label = "Band 3: from (charges)",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 3 } } },
        chgBand3Color = { inherit = false, d = { 0.9, 0.15, 0.15, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Band 3 color",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 3 } } },
        chgBand4Min = { inherit = false, d = 3, t = "int", min = 0, max = 99, input = true, kinds = SP, showIf = ChargeShows,
            label = "Band 4: from (charges)",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 4 } } },
        chgBand4Color = { inherit = false, d = { 0.4, 0.7, 1, 1 }, t = "color", kinds = SP, showIf = ChargeShows,
            label = "Band 4 color",
            dep = { { field = "stackText" }, { field = "chargeColorBands" }, { field = "chgBandCount", min = 4 } } },
        chgBandCount = { inherit = false, d = 1, t = "int", min = 1, max = 4, kinds = SP, showIf = ChargeShows, adds = "band",
            label = "Number of charge bands", dep = { { field = "stackText" }, { field = "chargeColorBands" } } },
        -- A count on a spell icon, styled apart from the stack text: a charge
        -- spell can show both, hence the opposite corner. countSource picks
        -- it: the equipped ammo (WoW Forever only; plain in combat), the casts
        -- the spell's reagents allow (may be secret: set as text, never
        -- compared) or one item's count by ID. The ammo* fields keep their
        -- names so saves from before the choice still show ammo.
        ammoText = { d = false, t = "bool", kinds = SP, label = "Count text" },
        countSource = { inherit = false, noDefault = true, d = NS.IsForever == true and "ammo" or "reagent", t = "enum",
            values = NS.IsForever == true and { "ammo", "reagent", "item" } or { "reagent", "item" },
            labels = { ammo = "Ammo", reagent = "Reagents (casts left)", item = "An item" },
            kinds = SP, label = "Count", dep = { field = "ammoText" } },
        countItem = { inherit = false, noDefault = true, d = "", t = "text", kinds = SP, label = "Item ID",
            dep = { { field = "ammoText" }, { field = "countSource", value = "item" } } },
        ammoSize = { d = 14, t = "int", min = 6, max = 32, kinds = SP, label = "Count text size", dep = { field = "ammoText" } },
        ammoColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = SP, label = "Count text color", dep = { field = "ammoText" } },
        ammoOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = SP, label = "Count text outline", dep = { field = "ammoText" } },
        ammoFont = { d = "", t = "text", font = true, kinds = SP, label = "Count text font", dep = { field = "ammoText" } },
        ammoAnchor = { d = "BOTTOMLEFT", t = "enum",
            values = { "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT", "TOP", "BOTTOM", "CENTER", "LEFT", "RIGHT" },
            kinds = SP, label = "Count text anchor", dep = { field = "ammoText" } },
        ammoX = { adv = "text", d = 0, t = "int", min = -50, max = 50, kinds = SP, label = "Count text X", dep = { field = "ammoText" } },
        ammoY = { adv = "text", d = 0, t = "int", min = -50, max = 50, kinds = SP, label = "Count text Y", dep = { field = "ammoText" } },
        ammoStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = SP, label = "Count text strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "ammoPinTo") end, dep = { field = "ammoText" } },
        ammoPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            kinds = SP, label = "Count text pinned to", dep = { field = "ammoText" } },
        ammoPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = SP,
            label = "Count text pin target", dep = { field = "ammoText" } },
        ammoShadow = { adv = "text", d = false, t = "bool", kinds = SP, label = "Count text shadow", dep = { field = "ammoText" } },
        -- Threshold colours for the ammo count (Factory.AmmoCountColor). The
        -- count is plain in combat, so Lua compares it; the lowest threshold
        -- it is at or below wins.
        ammoCountColors = { foreverOnly = true, d = false, t = "bool", kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "Color by ammo count" },
        ammoCountSteps = { foreverOnly = true, d = 1, t = "int", min = 1, max = 3, kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            adds = "threshold", label = "Number of ammo thresholds", dep = { field = "ammoCountColors" } },
        ammoCount1 = { foreverOnly = true, d = 400, t = "int", min = 1, max = 2000, kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "First ammo threshold (at or below)", dep = { field = "ammoCountColors" } },
        ammoCount1Color = { foreverOnly = true, d = { 1, 0.55, 0.1, 1 }, t = "color", kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "First ammo threshold color", dep = { field = "ammoCountColors" } },
        ammoCount2 = { foreverOnly = true, d = 200, t = "int", min = 1, max = 2000, kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "Second ammo threshold (at or below)",
            dep = { { field = "ammoCountColors" }, { field = "ammoCountSteps", min = 2 } } },
        ammoCount2Color = { foreverOnly = true, d = { 1, 0.15, 0.15, 1 }, t = "color", kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "Second ammo threshold color",
            dep = { { field = "ammoCountColors" }, { field = "ammoCountSteps", min = 2 } } },
        ammoCount3 = { foreverOnly = true, d = 100, t = "int", min = 1, max = 2000, kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "Third ammo threshold (at or below)",
            dep = { { field = "ammoCountColors" }, { field = "ammoCountSteps", min = 3 } } },
        ammoCount3Color = { foreverOnly = true, d = { 0.65, 0, 0, 1 }, t = "color", kinds = AMMO_CT, showIf = Schema.AmmoCountShown,
            label = "Third ammo threshold color",
            dep = { { field = "ammoCountColors" }, { field = "ammoCountSteps", min = 3 } } },
    } },
    -- A Special Aura's texts (Core\AD_SpecialIcon.lua): the stack text and the
    -- labels are templates over the tracker's tokens; the label holding the
    -- proc count and the one holding the chance take these colours. The
    -- defaults are ProcTracker's, which the migration bridge fills.
    special = { push = true, kinds = SPC, fields = {
        stackTemplate = { inherit = false, d = "", t = "text", label = "Stack text template",
            desc = "What the stack text shows. Tokens: {left} {drawn} {size} {procs} {procsLeft} {max} {chance} {viol} {count}. Empty: the Arc Proc's own.",
            hint = "The Arc Proc's own" },
        procColorMode = { d = "state", t = "enum", values = { "state", "fixed" },
            labels = { state = "By procs used", fixed = "The label's own color" }, label = "Proc count color" },
        procEmptyColor = { d = { 0, 1, 0, 1 }, t = "color", label = "Proc count color: none used",
            dep = { field = "procColorMode", value = "state" } },
        procHalfColor = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Proc count color: some used",
            dep = { field = "procColorMode", value = "state" } },
        procFullColor = { d = { 1, 0, 0, 1 }, t = "color", label = "Proc count color: all used",
            dep = { field = "procColorMode", value = "state" } },
        chanceDecimals = { d = true, t = "bool", label = "Chance with a decimal under 10%" },
        chanceColorMode = { d = "fixed", t = "enum", values = { "fixed", "procs", "chance" },
            labels = { fixed = "The label's own color", procs = "By procs left", chance = "By the chance" },
            label = "Chance color" },
        chanceLowPct = { d = 3, t = "int", min = 0, max = 100, label = "Cold below (%)",
            dep = { field = "chanceColorMode", value = "chance" } },
        chanceHighPct = { d = 10, t = "int", min = 0, max = 100, label = "Hot from (%)",
            dep = { field = "chanceColorMode", value = "chance" } },
        chanceColdColor = { d = { 0.6, 0.6, 0.6, 1 }, t = "color", label = "Cold chance color",
            dep = { field = "chanceColorMode", value = "chance" } },
        chanceMidColor = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Mid chance color",
            dep = { field = "chanceColorMode", value = "chance" } },
        chanceHotColor = { d = { 0, 1, 0, 1 }, t = "color", label = "Hot chance color",
            dep = { field = "chanceColorMode", value = "chance" } },
        -- what the chance shows while nothing can proc (Schema.NoProcShows)
        noProcShow = { d = "own", t = "enum", values = { "own", "same", "next" }, labels = Schema.NOPROC_LABELS,
            label = "During Doom Winds", showIf = Schema.NoProcShows,
            desc = "No spender can proc Doom Winds while it or Ascendance is up. The next chance is for your first spender after it." },
        noProcColor = { d = { 1, 0, 0, 1 }, t = "color", label = "Color during Doom Winds", showIf = Schema.NoProcShows,
            dep = { field = "noProcShow", value = "own" } },
        -- By procs left: green with every proc left, red at none, gold between,
        -- unless a colour per count is chosen (decks hold at most five).
        chanceLeftCustom = { d = false, t = "bool", label = "Custom color per procs left",
            dep = { field = "chanceColorMode", value = "procs" } },
        chanceLeft0Color = { d = { 1, 0, 0, 1 }, t = "color", label = "Chance color at 0 procs left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
        chanceLeft1Color = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Chance color at 1 proc left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
        chanceLeft2Color = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Chance color at 2 procs left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
        chanceLeft3Color = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Chance color at 3 procs left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
        chanceLeft4Color = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Chance color at 4 procs left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
        chanceLeft5Color = { d = { 1, 0.82, 0, 1 }, t = "color", label = "Chance color at 5 procs left",
            dep = { { field = "chanceColorMode", value = "procs" }, { field = "chanceLeftCustom" } } },
    } },
    -- Not schema sections: the driver (rec.driver, validated per kind by the
    -- driver module; retargeting re-keys it, never the record id) and
    -- conditions (rec.c, Core\AD_Conditions.lua). Neither is pushable.
}

-- Glows 2 to 4 on an aura icon: glow 1's fields again, numbered and per icon
-- (a layout's looks carry glow 1 only). Each rides its own glow lane
-- (DriverAura); in a Dynamic aura group the row's button draws them.
-- Every icon glow lane gets two look switches: the game's own colour on a
-- button or proc glow (its gold art untinted, so the lane's colour steps
-- aside) and the pixel glow's dark backing line, plus the button glow's fade
-- out. Its offsets and moves reach 50 and its frame level 100.
Schema.GLOW_NATIVE_STYLES = { button = true, proc = true, procloop = true, pandemic = true }
Schema.GLOW_NATIVE_GATED = {}
function Schema.NativeGlowOn(sec, native, typeField)
    return function(rec)
        local S = NS.Store
        return S ~= nil and rec ~= nil and S.Resolve(rec, sec, native) == true
            and Schema.GLOW_NATIVE_STYLES[S.Resolve(rec, sec, typeField)] == true
    end
end
-- Each glow lane's own name, the words its rows' labels start with; a label
-- is one whole line per pattern (Schema.LANE_LABELS), never built from
-- another label's words.
Schema.GLOW_LANE_WORDS = { ready = "Glow", cooldown = "Cooldown glow", proc = "Proc glow",
    usable = "Usable glow", warn = "Warning glow", toggle = "Toggle glow", assist = "Suggested glow",
    range = "Out-of-range glow", recharge = "Recharging glow", totemRange = "Out of range glow",
    idle = "Ready glow", active = "Active glow" }
-- the state glows that can hide the ones under them; the aura's, the counts' and
-- a totem's out of range are drawn by the game's own buttons
Schema.GLOW_HIDES = { ready = true, cooldown = true, proc = true, usable = true, warn = true, toggle = true,
    assist = true, range = true, recharge = true, idle = true, unusable = true, nomana = true, out = true,
    stock = true, noWeapon = true }
Schema.LANE_LABELS = { native = "%s in the game's own color", backing = "%s dark backing line",
    fade = "%s fade out (seconds)", hide = "%s hides the glows under it" }
-- the count glows' rows read as a state's own glow rows ("Glow style", "Glow in the game's own color")
Schema.GLOW_LANE_WORDS.stacks = "Glow"
Schema.GLOW_LANE_WORDS.charges = "Glow"

-- A count state's glow (the stacks and the charges state): the Recharging
-- glow's rows, drawn by our own builders (Factory.SetAuraButtonGlow) and shown
-- only while the count meets the rule. No combat-only switch or strata: the
-- stacks glow rides the aura's button, the charges glow the icon's stage.
Schema.COUNT_GLOW_PARTS = { "Glow", "GlowType", "GlowColor", "GlowSpeed", "GlowLines", "GlowThickness",
    "GlowLength", "GlowParticles", "GlowScale", "GlowIntensity", "GlowXOffset", "GlowYOffset",
    "GlowMoveX", "GlowMoveY", "GlowLevel" }
Schema.COUNT_GLOW_LABELS = { Glow = "Glow at that count", GlowType = "Glow style", GlowColor = "Glow color",
    GlowSpeed = "Glow speed", GlowLines = "Glow lines", GlowThickness = "Glow thickness",
    GlowLength = "Glow line length (0 = auto)", GlowParticles = "Glow particles", GlowScale = "Glow size",
    GlowIntensity = "Glow intensity", GlowXOffset = "Glow X offset", GlowYOffset = "Glow Y offset",
    GlowMoveX = "Glow move X", GlowMoveY = "Glow move Y", GlowLevel = "Glow frame level" }
-- Several stacks states on one icon (dim at 1 to 4, glow at 5): slot 1 is
-- stacks*, the others stacks2* to stacks6*, each the same rows as slot 1. The
-- charges states the same way: charges*, charges2* to charges6*.
Schema.STACK_SLOTS = 6
Schema.STACK_LOOK_PARTS = { "Rule", "A", "B", "Alpha", "Desaturate", "TintEnabled", "TintColor", "Keep", "HideSwipe",
    "ShowArt" }
function Schema.StackPre(n) return (n and n > 1) and ("stacks" .. n) or "stacks" end
Schema.CHARGE_SLOTS = 6
Schema.CHARGE_LOOK_PARTS = { "Rule", "A", "B", "Alpha", "Desaturate", "TintEnabled", "TintColor", "Keep", "HideSwipe" }
function Schema.ChargePre(n) return (n and n > 1) and ("charges" .. n) or "charges" end
do
    local function copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = copy(x) end
        return t
    end
    local function Slot(fields, base, pre, parts)
        for _, part in ipairs(parts) do
            local from = fields[base .. part]
            local def = {}
            for k, v in pairs(from) do def[k] = v end
            def.d = copy(from.d)
            if from.dep then
                def.dep = copy(from.dep)
                for _, d in ipairs(def.dep.field and { def.dep } or def.dep) do d.field = d.field:gsub("^" .. base, pre) end
            end
            fields[pre .. part] = def
        end
    end
    for n = 2, Schema.STACK_SLOTS do
        Slot(Schema.icon.auraActive.fields, "stacks", Schema.StackPre(n), Schema.STACK_LOOK_PARTS)
    end
    for n = 2, Schema.CHARGE_SLOTS do
        Slot(Schema.icon.states.fields, "charges", Schema.ChargePre(n), Schema.CHARGE_LOOK_PARTS)
    end
    for n = 1, Schema.STACK_SLOTS do
        local pre = Schema.StackPre(n)
        local fields = Schema.icon.auraActive.fields
        fields[pre .. "HideSwipe"].showIf = Schema.CountSwipeGate("auraActive", pre, n)
        -- the two cannot both be drawn on one icon (DriverAura.StackSwipeOK)
        fields[pre .. "Keep"].valueIf = { texts = function(rec)
            local DA = NS.DriverAura
            return DA == nil or DA.StackTextsOK == nil or DA.StackTextsOK(rec, n)
        end }
    end
    for n = 1, Schema.CHARGE_SLOTS do
        local pre = Schema.ChargePre(n)
        Schema.icon.states.fields[pre .. "HideSwipe"].showIf = Schema.CountSwipeGate("states", pre, n)
    end
end
do
    local src = Schema.icon.states.fields
    local function copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = copy(x) end
        return t
    end
    local counts = {}
    for n = 1, Schema.STACK_SLOTS do counts[#counts + 1] = { "auraActive", Schema.StackPre(n), AAX, CountGateShows } end
    for n = 1, Schema.CHARGE_SLOTS do counts[#counts + 1] = { "states", Schema.ChargePre(n), SPT, ChargeCountShows } end
    for _, st in ipairs(counts) do
        local fields, pre = Schema.icon[st[1]].fields, st[2]
        local rule = { field = pre .. "Rule", notValue = "any" }
        for _, part in ipairs(Schema.COUNT_GLOW_PARTS) do
            local from = src["recharge" .. part]
            local def = {}
            for k, v in pairs(from) do def[k] = v end
            def.d = copy(from.d)
            def.kinds, def.showIf, def.label = st[3], st[4], Schema.COUNT_GLOW_LABELS[part]
            -- every dep names this state's own glow, and the rule comes first
            local deps = { rule }
            if from.dep then
                for _, d in ipairs(from.dep.field and { from.dep } or from.dep) do
                    local t = copy(d)
                    t.field = t.field:gsub("^recharge", pre)
                    deps[#deps + 1] = t
                end
            end
            def.dep = deps
            fields[pre .. part] = def
        end
    end
end
-- The states that had a look and no glow or sound (Core\AD_StateFx.lua draws
-- and plays them): each glow the Recharging glow's rows, each sound the
-- three rows every moment has. Every state is a plain read in combat.
Schema.STATE_GLOWS = {
    { pre = "unusable", word = "Can't use it", kinds = SPI, label = "Glow while you can't use it", color = { 0.6, 0.6, 0.6, 1 } },
    { pre = "nomana", word = "Not enough resource", kinds = SP, label = "Glow while you lack the resource", color = { 0.3, 0.5, 1, 1 } },
    { pre = "out", word = "Out of stock", kinds = { item = true, ammo = true, trinket = true },
        label = "Glow while out of stock",
        color = { 0.85, 0.2, 0.2, 1 } },
    { pre = "stock", word = "In stock", kinds = { ammo = true }, label = "Glow while in stock", color = { 0.95, 0.95, 0.32, 1 } },
    { pre = "noWeapon", word = "No weapon", kinds = { enchant = true }, label = "Glow while the hand holds no weapon",
        color = { 0.85, 0.2, 0.2, 1 } },
}
Schema.STATE_SOUNDS = {
    { pre = "unusable", kinds = SPI, label = "Play a sound when you can't use it", sound = "Can't use it: Sound",
        say = "Say when you can't use it" },
    { pre = "nomana", kinds = SP, label = "Play a sound when you lack the resource", sound = "Not enough resource: Sound",
        say = "Say when you lack the resource" },
    { pre = "range", kinds = SP, label = "Play a sound when out of range", sound = "Out of range: Sound",
        say = "Say when out of range" },
    { pre = "toggle", kinds = SP, label = "Play a sound when toggled on", sound = "Toggled on: Sound",
        say = "Say when toggled on" },
    { pre = "assist", kinds = SP, label = "Play a sound when suggested", sound = "Suggested: Sound",
        say = "Say when suggested" },
    { pre = "out", kinds = { item = true, ammo = true, trinket = true }, label = "Play a sound when out of stock",
        sound = "Out of stock: Sound", say = "Say when out of stock" },
    { pre = "stock", kinds = { ammo = true }, label = "Play a sound when restocked", sound = "In stock: Sound",
        say = "Say when restocked" },
    { pre = "noWeapon", kinds = { enchant = true }, label = "Play a sound when the hand holds no weapon",
        sound = "No weapon: Sound", say = "Say when the hand holds no weapon" },
    -- a pet's health is drawn by the game, never read: no sound for it
    { pre = "warn", kinds = NA, classOnly = Schema.WARN_CLASSES, label = "Play a sound on a warning",
        sound = "Warning: Sound", say = "Say on a warning",
        showIf = function(rec)
            local S = NS.Store
            return not (rec and S and S.Resolve) or S.Resolve(rec, "states", "warnGlowWhen") ~= "petHealth"
        end },
}
-- Triggers on another spell, an aura or a condition (Core\AD_ExtTriggers.lua):
-- numbered slots on the icon itself, each its source, its state and its look;
-- its glow and sound are the state glow and sound rows. xtOrder lists the
-- slots in use, top first (higher wins).
Schema.EXT_SLOTS = 6
do
    local f = Schema.icon.states.fields
    local function P(t)
        t.kinds, t.noDefault, t.inherit = NA, true, false
        return t
    end
    f.xtOrder = P({ d = "", t = "text", hidden = true, label = "Triggers order" })
    for k = 1, Schema.EXT_SLOTS do
        local pre = "xt" .. k
        f[pre .. "Kind"] = P({ d = "none", t = "enum", values = { "none", "spell", "aura", "while" }, hidden = true,
            label = "Trigger source" })
        f[pre .. "Spell"] = P({ d = 0, t = "id", hidden = true, label = "Trigger spell" })
        f[pre .. "Follow"] = P({ d = true, t = "bool", hidden = true, label = "Follow my rank" })
        f[pre .. "State"] = P({ d = "ready", t = "enum", hidden = true,
            values = { "ready", "recharge", "nocharges", "cooldown", "active", "missing" }, label = "Trigger state" })
        f[pre .. "Unit"] = P({ d = "player", t = "enum", hidden = true, values = { "player", "target", "focus", "pet" },
            label = "Trigger unit" })
        -- a While trigger's conditions (the conditions module's keys, comma
        -- separated) and whether every one must hold
        f[pre .. "Conds"] = P({ d = "", t = "text", hidden = true, label = "Trigger conditions" })
        f[pre .. "All"] = P({ d = false, t = "bool", hidden = true, label = "Every condition" })
        f[pre .. "AlphaOn"] = P({ d = false, t = "bool", label = "Trigger opacity" })
        f[pre .. "Alpha"] = P({ d = 0, t = "num", min = 0, max = 1, label = "Trigger opacity value" })
        f[pre .. "Desaturate"] = P({ d = false, t = "bool", label = "Grey out while it holds" })
        f[pre .. "TintEnabled"] = P({ d = false, t = "bool", label = "Trigger tint" })
        f[pre .. "TintColor"] = P({ d = { 0.85, 0.2, 0.2, 1 }, t = "color", label = "Trigger tint color",
            dep = { field = pre .. "TintEnabled" } })
        Schema.STATE_GLOWS[#Schema.STATE_GLOWS + 1] = { pre = pre, word = "Trigger", kinds = NA, ext = k,
            label = "Glow while it holds", color = { 0.95, 0.85, 0.3, 1 } }
        Schema.STATE_SOUNDS[#Schema.STATE_SOUNDS + 1] = { pre = pre, kinds = NA, ext = k,
            label = "Play a sound when it starts", sound = "Trigger: Sound", say = "Say when it starts" }
    end
end
-- What stays bright while a trigger's look dims the icon, each look for itself:
-- KEEP[look][part] is its field, KEEP_OF[opacity field] its look. A field reads
-- the shared answer (preserveDurationText and its two kin) until it is set
-- (`like`). at: the state the look holds in, for "When texts stay bright".
Schema.KEEP, Schema.KEEP_OF = {}, {}
Schema.KEEP_PARTS = { "Text", "Swipe", "Labels" }
Schema.KEEP_SHARED = { Text = "preserveDurationText", Swipe = "preserveSwipe", Labels = "labelsFullOpacity" }
do
    local f = Schema.icon.states.fields
    -- the kinds that have both the look and the shared setting (an aura icon's
    -- looks have their own)
    local function Kinds(look, shared)
        local t = {}
        for _, k in ipairs(Schema.ICON_KINDS) do
            if k ~= "aura" and (not look or look[k]) and (not shared or shared[k]) then t[k] = true end
        end
        return t
    end
    local function Add(look, alpha, at, parts, section)
        local K = { at = at }
        local own = Schema.icon[section or "states"].fields[alpha].kinds
        for _, part in ipairs(parts or Schema.KEEP_PARTS) do
            local shared = Schema.KEEP_SHARED[part]
            local src, name = f[shared], look .. "Keep" .. part
            K[part] = name
            f[name] = { t = "bool", kinds = Kinds(own, src.kinds), label = src.label, desc = src.desc, noDefault = true, inherit = false,
                like = function(rec)
                    local R = NS.Store.Resolve
                    local v = R(rec, "states", shared) == true
                    if v and part == "Text" and at then
                        local when = R(rec, "states", "preserveTextWhen")
                        if when == "ready" or when == "cooldown" then return when == at end
                    end
                    return v
                end }
        end
        Schema.KEEP[look], Schema.KEEP_OF[alpha] = K, look
    end
    Add("ready", "readyAlpha", "ready")
    Add("cooldown", "cooldownAlpha", "cooldown")
    Add("recharge", "rechargeAlpha", "cooldown")
    Add("idle", "idleAlpha", "cooldown")
    -- these can hold in either state (Factory.KeepBright asks which)
    for _, w in ipairs({ { "unusable", "unusableAlpha" }, { "resource", "resourceAlpha" }, { "range", "rangeAlpha" },
        { "toggle", "toggleAlpha" }, { "noWeapon", "noWeaponAlpha" }, { "out", "outAlpha", "outOfStock" } }) do
        Add(w[1], w[2], nil, nil, w[3])
        Schema.KEEP[w[1]].either = true
    end
    for k = 1, Schema.EXT_SLOTS do
        Add("xt" .. k, "xt" .. k .. "Alpha")
        Schema.KEEP["xt" .. k].either = true
    end
    -- the aura on a cooldown icon: up, and down (which never dims the texts)
    Add("overlay", "activeAlpha", nil, nil, "auraActive")
    Add("under", "overlayAlphaInactive", nil, { "Swipe" }, "auraActive")
end
do
    local src = Schema.icon.states.fields
    local function copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = copy(x) end
        return t
    end
    local parts = { "Glow", "GlowType", "GlowColor", "GlowSpeed", "GlowLines", "GlowThickness", "GlowLength",
        "GlowParticles", "GlowScale", "GlowIntensity", "GlowXOffset", "GlowYOffset", "GlowMoveX", "GlowMoveY",
        "GlowCombatOnly", "GlowStrata", "GlowLevel" }
    for _, g in ipairs(Schema.STATE_GLOWS) do
        local pre = g.pre
        for _, part in ipairs(parts) do
            local from = src["recharge" .. part]
            local def = {}
            for k, v in pairs(from) do def[k] = v end
            def.d = copy(from.d)
            def.kinds, def.showIf = g.kinds, nil
            def.label = part == "Glow" and g.label or (Schema.COUNT_GLOW_LABELS[part]
                or (part == "GlowCombatOnly" and "Glow only in combat") or (part == "GlowStrata" and "Glow strata"))
            if part == "GlowColor" then def.d = copy(g.color) end
            if from.dep then
                def.dep = copy(from.dep)
                for _, d in ipairs(def.dep.field and { def.dep } or def.dep) do d.field = d.field:gsub("^recharge", pre) end
            end
            -- a trigger's glow is the icon's own, never a default
            if g.ext then def.noDefault, def.inherit = true, false end
            src[pre .. part] = def
        end
        Schema.GLOW_LANE_WORDS[pre] = "Glow"
    end
    local alerts = Schema.icon.alerts.fields
    for _, s in ipairs(Schema.STATE_SOUNDS) do
        local en, snd, say = s.pre .. "SoundEnabled", s.pre .. "Sound", s.pre .. "Speech"
        alerts[en] = { d = false, t = "bool", kinds = s.kinds, classOnly = s.classOnly, showIf = s.showIf, label = s.label }
        alerts[snd] = { d = "", t = "sound", kinds = s.kinds, classOnly = s.classOnly, showIf = s.showIf, label = s.sound,
            dep = { field = en } }
        alerts[say] = { noDefault = true, inherit = false, d = "", t = "text", kinds = s.kinds, classOnly = s.classOnly,
            showIf = s.showIf, label = s.say,
            desc = "Spoken by WoW's text to speech at its own speech volume, not on the sound channel. Empty says nothing.",
            dep = { field = en } }
        -- a trigger's sound is the icon's own, never a default
        if s.ext then
            for _, k in ipairs({ en, snd, say }) do alerts[k].noDefault, alerts[k].inherit = true, false end
        end
    end
    -- a special icon's cooldown start: every proc used, or its timer running
    local CDS = { special = true }
    for k in pairs(USE_CD) do CDS[k] = true end
    for _, f in ipairs({ "cooldownSoundEnabled", "cooldownSound", "cooldownSpeech" }) do alerts[f].kinds = CDS end
    -- a spell's proc plays the special icon's proc sound rows
    for _, f in ipairs({ "procSoundEnabled", "procSound", "procSpeech" }) do
        alerts[f].kinds = { special = true, spell = true }
    end
end
do
    local lanes = { { "states", "ready" }, { "states", "cooldown" }, { "states", "proc" }, { "states", "usable" },
        { "states", "warn" }, { "states", "toggle" }, { "states", "assist" }, { "states", "range" },
        { "states", "recharge" }, { "states", "totemRange" }, { "states", "idle" }, { "auraActive", "active" },
        { "states", "unusable" }, { "states", "nomana" }, { "states", "out" }, { "states", "stock" },
        { "states", "noWeapon" } }
    for n = 1, Schema.STACK_SLOTS do lanes[#lanes + 1] = { "auraActive", Schema.StackPre(n) } end
    for n = 1, Schema.CHARGE_SLOTS do lanes[#lanes + 1] = { "states", Schema.ChargePre(n) } end
    for k = 1, Schema.EXT_SLOTS do lanes[#lanes + 1] = { "states", "xt" .. k } end
    for _, ln in ipairs(lanes) do
        local sec, pre = ln[1], ln[2]
        local fields = Schema.icon[sec].fields
        local sw, ty = pre .. "Glow", pre .. "GlowType"
        local tdef = fields[ty]
        if tdef and fields[sw] then
            local word = Schema.GLOW_LANE_WORDS[pre] or ((tdef.label or "Glow style"):gsub("%s*style$", ""))
            local function Lane(t)
                for _, k in ipairs({ "kinds", "showIf", "classOnly", "foreverOnly", "retailOnly", "noDefault", "inherit" }) do
                    if t[k] == nil then t[k] = tdef[k] end
                end
                return t
            end
            fields[pre .. "GlowNative"] = Lane({ d = false, t = "bool", label = Schema.LANE_LABELS.native:format(word),
                desc = "The game's own gold art, untinted, so the color steps aside. Intensity still applies.",
                dep = { { field = sw }, { field = ty, anyOf = Schema.GLOW_NATIVE_STYLES } } })
            fields[pre .. "GlowBacking"] = Lane({ adv = "glow", d = false, t = "bool", label = Schema.LANE_LABELS.backing:format(word),
                desc = "A dim dark line along the edge, under the moving lines.",
                dep = { { field = sw }, { field = ty, value = "pixel" } } })
            -- the aura's Active glow and the count glows draw their own art, which has no fade
            if pre ~= "active" and not pre:find("^stacks") and not pre:find("^charges") then
                fields[pre .. "GlowFadeOut"] = Lane({ adv = "glow", d = 0, t = "num", min = 0, max = 1, step = 0.05,
                    fmt = "%g", label = Schema.LANE_LABELS.fade:format(word),
                    desc = "How long the button glow takes to fade when it stops. 0: it goes at once.",
                    dep = { { field = sw }, { field = ty, value = "button" } } })
            end
            -- a trigger that hides the glows under it (Drivers\AD_GlowOrder.lua)
            if Schema.GLOW_HIDES[pre] or pre:find("^xt") then
                fields[pre .. "GlowHideLower"] = Lane({ d = false, t = "bool", label = Schema.LANE_LABELS.hide:format(word),
                    desc = "While this glow shows, no trigger lower in the list glows.",
                    dep = { field = sw } })
                fields[pre .. "GlowHideLower"].showIf = Schema.HideLowerGate(pre, tdef.showIf)
            end
            local on = Schema.NativeGlowOn(sec, pre .. "GlowNative", ty)
            local cdef = fields[pre .. "GlowColor"]
            if cdef then
                local prev = cdef.showIf
                cdef.showIf = function(rec)
                    if on(rec) then return false end
                    return prev == nil or prev(rec)
                end
                -- the aura glow copies build this gate for their own slot
                Schema.GLOW_NATIVE_GATED[pre .. "GlowColor"] = { sec = sec, pre = pre }
            end
            for _, part in ipairs({ "GlowXOffset", "GlowYOffset", "GlowMoveX", "GlowMoveY" }) do
                local odef = fields[pre .. part]
                if odef then odef.min, odef.max = -50, 50 end
            end
            local ldef = fields[pre .. "GlowLevel"]
            if ldef then ldef.max = 100 end
        end
    end
end

-- every row of a state's new glow carries its state's name ("Can't use it:
-- Glow speed"), so the search tells it from Ready's own "Glow speed"
do
    local fields = Schema.icon.states.fields
    for _, g in ipairs(Schema.STATE_GLOWS) do
        for k, def in pairs(fields) do
            if k ~= g.pre .. "Glow" and k:sub(1, #g.pre + 4) == g.pre .. "Glow" and def.label then
                def.label = g.word .. ": " .. def.label
            end
        end
        -- the lane's word, as its rows now read ("Can't use it: Glow")
        Schema.GLOW_LANE_WORDS[g.pre] = (fields[g.pre .. "GlowType"].label:gsub("%s*style$", ""))
    end
end

-- A glow's Strata and Level rows. A Missing glow takes them on a layer of its
-- own, which needs the icon's own button (not a Dynamic group's rows).
function Schema.GlowLayerOK(rec, suf)
    local S = NS.Store
    if not (rec and S and S.Resolve) then return true end
    if S.Resolve(rec, "auraActive", "activeGlowWhen" .. (suf or "")) ~= "missing" then return true end
    local DA = NS.DriverAura
    -- a cooldown icon's Missing glow always has a layer of its own
    return DA ~= nil and DA.GlowLaneOK ~= nil and (rec.kind ~= "aura" or DA.GlowLaneOK(rec) == true)
        and DA.MissingGlowOK ~= nil and DA.MissingGlowOK(rec) == true
end

-- The aura a record's time gates count over: an aura icon's own, a cooldown
-- icon's aura on it.
local function GateAura(rec)
    local d = rec and rec.driver
    if type(d) ~= "table" then return nil end
    if rec.kind == "aura" then return d end
    return type(d.overlay) == "table" and d.overlay or nil
end

-- Seconds count by the button's one text, which a countdown colored in percent
-- holds: a glow on that same button goes by the aura's typed length.
function Schema.GlowLengthShows(rec, suf)
    local F, DA = NS.Factory, NS.DriverAura
    if not (rec and F and F.PercentTimeText and DA and DA.GlowIDs) then return false end
    if not F.PercentTimeText(rec) then return false end
    local slot = tonumber(suf) or 1
    if DA.GlowIDs(rec, slot) ~= nil then return false end
    return rec.kind ~= "aura" or DA.GlowLaneOK(rec) or DA.RowGlowIDs(rec, slot) == nil
end

-- Seconds picked with no length yet: the length from the spell's tooltip.
function Schema.FillGlowLength(rec, suf)
    local S = NS.Store
    local d = GateAura(rec)
    if not (S and S.FillAuraLength and d) then return end
    suf = suf or ""
    local function R(k) return S.Resolve(rec, "auraActive", k .. suf) end
    if R("activeGlowWhen") ~= "time" or R("activeGlowTimeUnit") ~= "sec" then return end
    S.FillAuraLength(d, function() return R("activeGlowAuraLength") end, function(v, late)
        S.SetOverride(rec, "auraActive", "activeGlowAuraLength" .. suf, math.min(3600, v))
        -- filled after the tooltip loaded: the open page shows it
        local O = late and NS.Options
        if O and O.RefreshAll then O.RefreshAll() end
    end)
end

function Schema.FillTimeLength(rec)
    local S = NS.Store
    local d = GateAura(rec)
    if not (S and S.FillAuraLength and d) then return end
    local function R(k) return S.Resolve(rec, "auraActive", k) end
    if R("activeTimeOnly") ~= true or R("activeTimeUnit") ~= "sec" then return end
    S.FillAuraLength(d, function() return R("activeTimeLen") end, function(v, late)
        S.SetOverride(rec, "auraActive", "activeTimeLen", math.min(3600, v))
        -- filled after the tooltip loaded: the open page shows it
        local O = late and NS.Options
        if O and O.RefreshAll then O.RefreshAll() end
    end)
end

do
    local f = Schema.icon.auraActive.fields
    for _, name in ipairs({ "activeGlowWhen", "activeGlowTimeUnit" }) do
        local fn = f[name].onSetSlot
        f[name].onSet = function(rec, v) fn(rec, v, "") end
    end
end

-- A cooldown icon's aura time and stacks in a look of their own: `on` is the
-- switch, `map` names the field that stands in for each shared one on the
-- aura's button (Factory.TextReader). Shadow, rounding, decimals and the stack
-- colours stay as they are: shared, or the aura's alone already.
Schema.AURA_OWN_TEXT = {
    auraTime = { on = "auraTimeOwn", word = "Aura time", map = {}, fields = {
        "durationFont", "durationSize", "durationColor", "durationOutline", "durationAnchor", "durationX", "durationY",
        "durationColorBands", "durationBandsPercent",
        "durBand1Sec", "durBand1Pct", "durBand1Color", "durBand2Sec", "durBand2Pct", "durBand2Color",
        "durBand3Sec", "durBand3Pct", "durBand3Color", "durBand4Sec", "durBand4Pct", "durBand4Color",
        "durBand5Sec", "durBand5Pct", "durBand5Color", "durBandCount" } },
    auraStacks = { on = "auraStacksOwn", word = "Aura stacks", map = {}, fields = {
        "stackFont", "stackSize", "stackColor", "stackOutline", "stackAnchor", "stackX", "stackY" } },
}
do
    local fields = Schema.icon.text.fields
    for part, o in pairs(Schema.AURA_OWN_TEXT) do
        for _, name in ipairs(o.fields) do
            o.map[name] = name:gsub("^durBand", part .. "Band"):gsub("^duration", part):gsub("^stack", part)
        end
        o.own = {}
        for i, name in ipairs(o.fields) do
            local src, def = fields[name], {}
            for k, v in pairs(src) do def[k] = v end
            if type(src.d) == "table" then def.d = { src.d[1], src.d[2], src.d[3], src.d[4] } end
            def.dk = nil
            def.kinds, def.showIf = fields[o.on].kinds, ButtonOverShows
            -- a bare "Font" gets the text's name in front; a band's words stand as they are
            local word = src.short and src.label:match("^%a+ text (.+)$")
            if word then def.label = o.word .. " " .. word end
            local dep = { { field = part }, { field = o.on } }
            for _, d in ipairs(src.dep.field and {} or src.dep) do
                if not d.orShows then
                    local c = {}
                    for k, v in pairs(d) do c[k] = v end
                    c.field = o.map[d.field] or d.field
                    dep[#dep + 1] = c
                end
            end
            def.dep = dep
            fields[o.map[name]] = def
            o.own[i] = o.map[name]
        end
    end
end

-- Switched on, a text's own look starts as the shared one reads, so nothing
-- moves; one that was set before comes back as it was.
function Schema.SeedOwnText(rec, part)
    local S, o = NS.Store, Schema.AURA_OWN_TEXT[part]
    if not (S and rec and o) then return end
    if rec._adMulti then
        for _, id in ipairs(rec._adIds or {}) do
            local r = S.Get(id)
            if r and Schema.Applies(Schema.icon.text.fields[o.on], Schema.icon.text, r.kind) and ButtonOverShows(r) then
                Schema.SeedOwnText(r, part)
            end
        end
        return
    end
    local function Same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return a == b end
        for i = 1, 4 do if (a[i] or 1) ~= (b[i] or 1) then return false end end
        return true
    end
    local from = {}
    for i, own in ipairs(o.own) do
        if not Same(S.Resolve(rec, "text", own), Schema.icon.text.fields[own].d) then return end
        from[i] = S.Resolve(rec, "text", o.fields[i])
    end
    for i, own in ipairs(o.own) do
        local v = from[i]
        if not Same(v, S.Resolve(rec, "text", own)) then
            if type(v) == "table" then v = { v[1], v[2], v[3], v[4] } end
            S.SetOverride(rec, "text", own, v)
        end
    end
end

Schema.AURA_GLOW_SLOTS = 4
Schema.AURA_GLOW_FIELDS = {
    "activeGlow", "activeGlowFor", "activeGlowCombatOnly", "activeGlowState", "activeGlowAnd",
    "activeGlowAny", "activeGlowGrey", "activeGlowTint", "activeGlowTintColor",
    "activeGlowWhen", "activeGlowTimeUnit", "activeGlowTimePct",
    "activeGlowTimeSec", "activeGlowAuraLength",
    "activeGlowType", "activeGlowNative", "activeGlowColor", "activeGlowSpeed",
    "activeGlowLines", "activeGlowThickness", "activeGlowLength", "activeGlowBacking", "activeGlowParticles",
    "activeGlowIntensity", "activeGlowScale",
    "activeGlowXOffset", "activeGlowYOffset", "activeGlowMoveX", "activeGlowMoveY",
    "activeGlowStrata", "activeGlowLevel",
}
do
    local fields = Schema.icon.auraActive.fields
    local isGlow = {}
    for _, name in ipairs(Schema.AURA_GLOW_FIELDS) do isGlow[name] = true end
    local function glowOK(rec)
        local DA = NS.DriverAura
        return DA ~= nil and DA.HolderGlowOK(rec)
    end
    local function copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = copy(x) end
        return t
    end
    for k = 2, Schema.AURA_GLOW_SLOTS do
        local suf = tostring(k)
        -- a dep names this glow's own field
        local function own(d)
            local t = copy(d)
            if isGlow[t.field] then t.field = t.field .. suf end
            return t
        end
        for _, name in ipairs(Schema.AURA_GLOW_FIELDS) do
            local src = fields[name]
            local def = {}
            for key, v in pairs(src) do def[key] = v end
            def.d = copy(src.d)
            if src.onSetSlot then
                local fn = src.onSetSlot
                def.onSet = function(rec, v) fn(rec, v, suf) end
            end
            def.inherit = false
            -- a cooldown icon's aura has them in list order (Schema.RankGlowShows)
            def.kinds = AAX
            local lbl = src.label or name
            local numbered = lbl:gsub("^Active glow", "Glow " .. suf, 1)
            if numbered == lbl then numbered = lbl:gsub("^Glow ", "Glow " .. suf .. " ", 1) end
            def.label = numbered
            if src.dep and src.dep.field then
                def.dep = own(src.dep)
            elseif src.dep then
                def.dep = {}
                for i, d in ipairs(src.dep) do def.dep[i] = own(d) end
            end
            def.showIf = src.showIf or glowOK
            if name == "activeGlowAuraLength" then
                def.showIf = function(rec) return glowOK(rec) and Schema.GlowLengthShows(rec, suf) end
            end
            if name == "activeGlowStrata" or name == "activeGlowLevel" then
                def.showIf = function(rec) return glowOK(rec) and Schema.GlowLayerOK(rec, suf) end
            end
            -- the game's own colour hides this slot's colour
            local nl = Schema.GLOW_NATIVE_GATED[name]
            if nl then
                local on = Schema.NativeGlowOn(nl.sec, nl.pre .. "GlowNative" .. suf, nl.pre .. "GlowType" .. suf)
                def.showIf = function(rec) return not on(rec) and glowOK(rec) end
            end
            local auraShows = def.showIf
            def.showIf = function(rec)
                if rec and rec.kind ~= "aura" then return Schema.RankGlowShows(rec, name, src, suf) end
                return auraShows(rec)
            end
            fields[name .. suf] = def
        end
    end
end

-- Glows 2-4 on a cooldown icon's aura (DriverAura ButtonOver): each drawn on
-- the aura's own buttons, so no lane of its own (no Glow only in combat,
-- strata or level), save a Missing one, which has a layer of its own (MG);
-- and only the fields glow 1 shows there. One on plain parts alone (Any of) is
-- drawn on the icon, so it needs no aura there.
local RANK_SLOT_SKIP = { activeGlowCombatOnly = true, activeGlowStrata = true, activeGlowLevel = true }
function Schema.RankGlowShows(rec, name, src, suf)
    if src.kinds and not src.kinds[rec.kind] then return false end
    local DA = NS.DriverAura
    local S = NS.Store
    local parts = S ~= nil and S.Resolve(rec, "auraActive", "activeGlowWhen" .. suf) == "parts"
    if not (parts or (DA and DA.ButtonOver and DA.ButtonOver(rec) == true)) then return false end
    if parts and name == "activeGlowCombatOnly" then return true end
    if RANK_SLOT_SKIP[name] then
        if not (S and S.Resolve(rec, "auraActive", "activeGlowWhen" .. suf) == "missing") then return false end
        return name == "activeGlowCombatOnly" or Schema.GlowLayerOK(rec, suf)
    end
    if name == "activeGlowFor" and src.showIf then return src.showIf(rec) end
    if name == "activeGlowAuraLength" then return Schema.GlowLengthShows(rec, suf) end
    local gate = Schema.GLOW_NATIVE_GATED[name]
    if gate then
        return not Schema.NativeGlowOn(gate.sec, gate.pre .. "GlowNative" .. suf, gate.pre .. "GlowType" .. suf)(rec)
    end
    return true
end

-- A special icon's own texts (Core\AD_SpecialIcon.lua): label slots 4 to 6,
-- the proc count (a counter's count), the chance and the violations, so its
-- three custom texts stay free. Custom text 2's fields again, numbered and
-- worded; special icons only, never a layout's look.
Schema.SPECIAL_TEXTS = {
    { suf = "4", word = "Proc count text", anchor = "CENTER" },
    { suf = "5", word = "Proc chance text", anchor = "TOP" },
    { suf = "6", word = "Violations text", anchor = "BOTTOM" },
}
do
    local fields = Schema.icon.label.fields
    local BASES = { "labelText", "labelFont", "labelPinTo", "labelPinTarget", "labelSize", "labelColor",
        "labelAnchor", "labelX", "labelY", "labelStrata", "labelShowReady", "labelShowCooldown",
        "labelShadow", "labelShadowColor", "labelShadowX", "labelShadowY" }
    for _, t in ipairs(Schema.SPECIAL_TEXTS) do
        local suf = t.suf
        for _, base in ipairs(BASES) do
            local src = fields[base .. "2"]
            local def = {}
            for k, v in pairs(src) do def[k] = v end
            if type(src.d) == "table" then
                def.d = {}
                for i, v in ipairs(src.d) do def.d[i] = v end
            end
            def.inherit = false
            def.kinds = SPC
            local lbl = (src.label or base):gsub("^Custom text 2", t.word, 1)
            def.label = (lbl:gsub("custom text 2", t.word:lower(), 1))
            if src.dep then
                def.dep = { field = "labelText" .. suf, nonempty = true }
                if src.dep[2] then def.dep = { def.dep, { field = "labelShadow" .. suf } } end
            end
            if base == "labelAnchor" then def.d = t.anchor end
            if base == "labelStrata" then def.showIf = function(r) return Schema.LabelStrataShows(r, suf) end end
            if base == "labelShowReady" then
                def.statePick, def.rangePick = "labelShowCooldown" .. suf, nil
            end
            if base == "labelShowCooldown" then def.pickedBy = "labelShowReady" .. suf end
            fields[base .. suf] = def
        end
    end
end

-- An aura group showing every aura on one unit (Drivers\AD_DriverUnitAuras.lua)
-- shows at most this many per half: Rows by Columns, clamped. The game makes
-- buttons in batches of 10 as auras need them, each dressed as it is made.
Schema.UNIT_AURA_MAX = 40
-- Enemy nameplates get one container per plate token; the game numbers up to 40.
Schema.UNIT_AURA_PLATES = 40

-- The game hides an aura by spell ID only for buffs on you or your pet and
-- debuffs on a unit you cannot assist (a target, a focus, an enemy plate);
-- elsewhere an exclude list is skipped, so the hidden aura would still show.
-- Buffs on group members are honoured too, debuffs on them never.
Schema.UNIT_AURA_GROUP = { partyme = true, party = true, party1 = true, party2 = true, party3 = true, party4 = true,
    raid = true }
-- Any member: one container per token, wrap blocks to a line. tokens: each
-- container's unit in order, else prefix .. i. byGuid: a raid's frames show
-- raid tokens, so a member with no frame of its own token takes the frame
-- showing the same character.
Schema.UNIT_AURA_MEMBERS = { party = { prefix = "party", count = 4, wrap = 1 },
    partyme = { tokens = { "player", "party1", "party2", "party3", "party4" }, count = 5, wrap = 1, byGuid = true },
    raid = { prefix = "raid", count = 40, wrap = 5 } }
function Schema.UnitAuraHideOK(unit, harmful)
    if harmful then return unit == "target" or unit == "focus" or unit == "nameplate" end
    return unit == "player" or unit == "pet" or Schema.UNIT_AURA_GROUP[unit] == true
end

-- The unit and type a show-all group reads, and whether it shows both
-- halves: enemy nameplates carry debuffs only, whatever Aura type a group set
-- before it moved to them.
function Schema.UnitAuraShape(rec)
    local Store = NS.Store
    local unit = Store.Resolve(rec, "unitAuras", "unit")
    if unit == "nameplate" then return unit, true, false end
    local t = Store.Resolve(rec, "unitAuras", "auraType")
    -- one container per member, each with one half
    if Schema.UNIT_AURA_MEMBERS[unit] then return unit, t ~= "buff", false end
    return unit, t == "debuff", t == "both"
end

-- With both halves, the list is offered when the game honours it for one.
function Schema.UnitAuraHideShown(rec)
    local Store = NS.Store
    if not (rec and Store) then return false end
    local unit, harmful, both = Schema.UnitAuraShape(rec)
    if both then return Schema.UnitAuraHideOK(unit, false) or Schema.UnitAuraHideOK(unit, true) end
    return Schema.UnitAuraHideOK(unit, harmful)
end

function Schema.UnitAuraOffPlates(rec)
    return NS.Store.Resolve(rec, "unitAuras", "unit") ~= "nameplate"
end

function Schema.UnitAuraBothOK(rec)
    return Schema.UnitAuraOffPlates(rec)
        and not Schema.UNIT_AURA_MEMBERS[NS.Store.Resolve(rec, "unitAuras", "unit")]
end

-- Friendly dispels of both games: the list offers those this character has,
-- named by the game. Saved as "s<id>", so one group can travel between classes.
Schema.DISPEL_SPELLS = { 527, 528, 552, 1152, 4987, 2782, 8946, 2893, 526, 2870, 475,
    213634, 213644, 88423, 77130, 51886, 115450, 218164, 360823, 365585, 374251 }
Schema.CLICK_VALUES, Schema.CLICK_IF = { "none", "target" }, {}
for _, id in ipairs(Schema.DISPEL_SPELLS) do
    local key = "s" .. id
    Schema.CLICK_VALUES[#Schema.CLICK_VALUES + 1] = key
    Schema.CLICK_IF[key] = function() return NS.Store.KnowsSpell(id) ~= false end
end
Schema.CLICK_LABELS = setmetatable({ none = "Nothing", target = "Target them" }, { __index = function(_, key)
    local id = type(key) == "string" and tonumber(key:match("^s(%d+)$"))
    return id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or key -- raw-id: a fixed dispel from the list above
end })

-- Max shown, retired for Rows by Columns: a saved cap under one line becomes
-- that many columns, so the box and the cap stay as they were; a longer one
-- becomes the rows it filled. Before the strip drops the key.
function Schema.FoldUnitAuraCap(rec)
    local u = rec.type == "group" and rec.o and rec.o.unitAuras
    local ms = u and tonumber(u.maxShown)
    if not ms then return end
    u.maxShown = nil
    if u.rows ~= nil then return end
    ms = math.max(1, math.floor(ms))
    local a = rec.o.arrangement
    local cols = math.max(1, math.floor(tonumber(a and a.cols) or Schema.iconGroup.arrangement.fields.cols.d))
    if ms < cols then
        rec.o.arrangement = a or {}
        rec.o.arrangement.cols = ms
        u.rows = 1
    else
        u.rows = math.min(math.ceil(ms / cols), Schema.iconGroup.unitAuras.fields.rows.max)
    end
end

Schema.iconGroup = {
    -- The grid kinds only: a reminder group has no cells.
    arrangement = { push = true, inherit = true, kinds = { cooldown = true, aura = true }, fields = {
        rows = { inherit = false, d = 1, t = "int", min = 1, max = 20, label = "Rows",
            desc = "At least this many rows: icons that do not fit add more.",
            showIf = function(rec) return not (NS.Store.ShowsAll and NS.Store.ShowsAll(rec)) end },
        cols = { inherit = false, d = 6, t = "int", min = 1, max = 20, label = "Columns" },
        -- iconSize is a scale in 36ths (36 = 100%) over the base width/height.
        iconSize = { d = 36, t = "int", min = 16, max = 128, label = "Icon scale" },
        iconShape = { inherit = false, d = "custom", t = "enum", values = Schema.SHAPE_KEYS, labels = Schema.SHAPE_LABELS,
            label = "Icon shape", desc = "Sets icon width and height together and crops the pictures to fit.",
            onSet = function(rec, v) Schema.PickShape(rec, "arrangement", v) end },
        iconWidth = { d = 36, t = "int", min = 8, max = 128, label = "Icon width",
            onSet = function(rec, v) Schema.ShapeWidth(rec, "arrangement", v) end },
        iconHeight = { d = 36, t = "int", min = 8, max = 128, label = "Icon height",
            onSet = function(rec) Schema.ShapeCustom(rec, "arrangement") end },
        -- the icons that use the group's size crop their pictures to it
        cropIcons = { d = false, t = "bool", label = "Crop the pictures to the icons' shape",
            desc = "Icons that use this group's size keep their picture's shape: its edges are cropped, never stretched." },
        cropFocus = { d = "middle", t = "enum", values = Schema.FOCUS_KEYS, labels = Schema.FOCUS_LABELS.wide,
            labelsFn = FocusLabels("arrangement"), showIf = FocusShows("arrangement"),
            label = "Part of the pictures shown", desc = "Which part of each picture stays when its edges are cropped." },
        -- a show-all group draws the unit's auras with its own look, not its members'
        iconMask = { d = "none", t = "enum", values = Schema.MASK_KEYS, labels = Schema.MASK_LABELS,
            label = "Cut the icons to", desc = "Icons with no shape of their own take this one.", skin = true,
            showIf = function(rec) return not (NS.Store.ShowsAll and NS.Store.ShowsAll(rec)) end },
        cdmLook = { d = false, t = "bool", label = "Cooldown Manager look",
            desc = "Every icon in the group as the game's Cooldown Manager draws it: rounded corners, border, shadow and swipe.",
            showIf = function(rec) return not (NS.Store.ShowsAll and NS.Store.ShowsAll(rec)) end },
        spacing = { d = 2, t = "int", min = -20, max = 50, label = "Spacing" },
        separateSpacing = { d = false, t = "bool", label = "Separate X/Y spacing" },
        spacingX = { d = 2, t = "int", min = -20, max = 50, label = "Spacing X" },
        spacingY = { d = 2, t = "int", min = -20, max = 50, label = "Spacing Y" },
        growthH = { d = "RIGHT", t = "enum", values = { "RIGHT", "LEFT" }, label = "Fill direction" },
        growthV = { d = "DOWN", t = "enum", values = { "DOWN", "UP" }, label = "Row growth" },
        lockGridSize = { inherit = false, d = false, t = "bool", kinds = GK_CD, label = "Lock grid size" },
        containerPadding = { d = 0, t = "int", min = -6, max = 12, label = "Container padding" },
        -- Panel closed, a dynamic group compacts; open, each icon returns to
        -- its cell for dragging (gpos is its identity). On an aura group it
        -- switches live view: on packs the engine rows with auras that are up,
        -- off keeps a static grid. The other dynamic fields are cooldown-only.
        dynamicLayout = { inherit = false, d = false, t = "bool", label = "Close gaps",
            desc = "Empty spots close up while you play: a spot with no icon, or with an icon that is not loaded." },
        -- A Dynamic aura group's direction (Drivers\AD_DriverAuraRows.lua):
        -- Horizontal packs each grid row sideways (Left / Center / Right),
        -- Vertical each column (Up / Center / Down). The alignment value is
        -- read per direction (AR.Pack).
        dynamicAxis = { inherit = false, d = "horizontal", t = "enum", kinds = GK_AU,
            values = { "horizontal", "vertical" },
            labels = { horizontal = "Horizontal", vertical = "Vertical" },
            label = "Pack direction",
            desc = "Horizontal packs each row sideways; Vertical packs each column up or down." },
        -- Time left: one engine aura group per unit holds every member's
        -- spells and the game sorts it (AR.PlaceFlows), so it sorts in combat
        -- with nothing read; the members share one look and only auras that
        -- are up show. Only where the game has the aura engine.
        dynamicSort = { inherit = false, d = "editor", t = "enum", kinds = GK_AU,
            values = { "editor", "time" },
            labels = { editor = "Editor's order", time = "Time left" },
            label = "Order", dep = { field = "dynamicLayout" },
            showIf = function() return NS.DriverAuraGroups ~= nil and NS.DriverAuraGroups.IsAvailable() end,
            desc = "Editor's order keeps your order. Time left puts the aura closest to running out first; auras that never end come last." },
        -- Shape-aware: one row offers left/center/right, one column
        -- top/center/bottom, a grid six gravity modes. Remapped per shape at
        -- read time (LayoutEngine.EffectiveAlignment); hidden, since a bespoke
        -- dropdown draws it.
        alignment = { inherit = false, d = "center", t = "enum", hidden = true,
            values = { "left", "center", "right", "top", "bottom", "center_h", "center_v" },
            label = "Alignment" },
        -- Which icons give up their cells with the panel closed: ready ones (a
        -- totem shows only while down), ones on cooldown, or ones at state
        -- opacity 0. Aura icons stay: their presence cannot be read in combat.
        dynamicCollapse = { inherit = false, d = "none", t = "enum", kinds = GK_CD,
            values = { "none", "ready", "cooldown", "hidden" },
            labels = { none = "Nothing else", ready = "Ready icons",
                cooldown = "Icons on cooldown", hidden = "Icons at opacity 0" },
            label = "Also count as empty", dep = { field = "dynamicLayout" },
            desc = "Icons in this state give up their spot too, and take one again when it ends." },
        dynamicOrder = { inherit = false, d = "priority", t = "enum", values = { "priority", "fcfs" }, kinds = GK_CD,
            labels = { priority = "Takes its spot back", fcfs = "Joins the end" },
            label = "A returning icon", dep = { { field = "dynamicLayout" },
                { field = "dynamicCollapse", notValue = "none" } },
            desc = "Where an icon goes when it shows again. Only for a single row or column." },
        dynamicShrink = { d = false, t = "bool", kinds = GK_CD,
            label = "Shrink the group to fit", dep = { field = "dynamicLayout" },
            desc = "The group's box hugs the icons that are showing; anything anchored to it moves with it." },
        smoothMovement = { d = false, t = "bool", kinds = GK_CD,
            label = "Slide into place", dep = { field = "dynamicLayout" },
            desc = "Icons glide to their new spot instead of jumping." },
        -- Seconds. fmt keeps the generic slider from showing 0..1 as a percent.
        smoothDuration = { d = 0.18, t = "num", min = 0.05, max = 0.4, kinds = GK_CD,
            label = "Slide time (s)", fmt = "%.2f",
            dep = { { field = "dynamicLayout" }, { field = "smoothMovement" } } },
    } },
    -- A Bar Group (Drivers\AD_BarGroups.lua): its bars in a line, toward
    -- Grow's start; Close gaps packs the ones showing, in combat too, from
    -- plain flags only (a bar's own hide rule, cooldown running, its fade).
    -- an Aura Bar Group packs through the game's aura groups, so it has Close gaps and
    -- Alignment only (Drivers\AD_AuraBarRows.lua)
    barStack = { push = true, inherit = true, kinds = { bar = true, aurabar = true }, fields = {
        grow = { d = "down", t = "enum", values = { "down", "up", "right", "left" },
            labels = { down = "Down", up = "Up", right = "Right", left = "Left" }, label = "Grow",
            desc = "Where the bars go from the first one; Close gaps packs them toward it." },
        spacing = { d = 2, t = "int", min = -20, max = 50, label = "Spacing" },
        padding = { d = 0, t = "int", min = -6, max = 12, label = "Container padding" },
        closeGaps = { inherit = false, d = false, t = "bool", label = "Close gaps",
            desc = "Empty spots close up while you play: a bar that is not loaded, hidden by its own setting, or whose aura is not up." },
        align = { inherit = false, d = "start", t = "enum", values = { "start", "center", "end" },
            labelsFn = function(r)
                local g = NS.Store and NS.Store.Resolve(r, "barStack", "grow")
                if g == "right" or g == "left" then return { start = "Left", center = "Center", ["end"] = "Right" } end
                return { start = "Top", center = "Center", ["end"] = "Bottom" }
            end,
            labels = { start = "Top", center = "Center", ["end"] = "Bottom" },
            label = "Alignment", dep = { field = "closeGaps" } },
        collapse = { inherit = false, d = "none", t = "enum", values = { "none", "ready", "cooldown", "hidden" },
            labels = { none = "Nothing else", ready = "Ready bars", cooldown = "Bars on cooldown",
                hidden = "Bars at opacity 0" },
            label = "Also count as empty", dep = { field = "closeGaps" }, kinds = { bar = true },
            desc = "Bars in this state give up their spot too, and take one again when it ends." },
        order = { inherit = false, d = "priority", t = "enum", values = { "priority", "fcfs" },
            labels = { priority = "Takes its spot back", fcfs = "Joins the end" },
            label = "A returning bar", dep = { { field = "closeGaps" }, { field = "collapse", notValue = "none" } }, kinds = { bar = true },
            desc = "Where a bar goes when it shows again." },
        shrink = { d = false, t = "bool", label = "Shrink the group to fit", dep = { field = "closeGaps" }, kinds = { bar = true },
            desc = "The group's box hugs the bars that are showing; anything anchored to it moves with it." },
        slide = { d = false, t = "bool", label = "Slide into place", dep = { field = "closeGaps" }, kinds = { bar = true },
            desc = "Bars glide to their new spot instead of jumping." },
        slideTime = { d = 0.18, t = "num", min = 0.05, max = 0.4, label = "Slide time (s)", fmt = "%.2f",
            dep = { { field = "closeGaps" }, { field = "slide" } }, kinds = { bar = true } },
        -- the group's bars all take this size and direction; a standing bar
        -- is as long as the width and as thick as the height, and fills upward
        barDir = { d = "horizontal", t = "enum", values = { "horizontal", "vertical" },
            labels = { horizontal = "Horizontal", vertical = "Vertical" }, label = "Bar direction" },
        barW = { d = 220, t = "int", min = 20, max = 600, label = "Bar width",
            labelFn = function(r)
                return NS.Store and NS.Store.Resolve(r, "barStack", "barDir") == "vertical" and "Bar length" or nil
            end },
        barH = { d = 16, t = "int", min = 2, max = 60, label = "Bar height",
            labelFn = function(r)
                return NS.Store and NS.Store.Resolve(r, "barStack", "barDir") == "vertical" and "Bar thickness" or nil
            end },
    } },
    -- A Trinket Group (Drivers\AD_TrinketGroup.lua): the two worn trinket slots,
    -- and beside them the bag trinkets it tracks; what it tracks lives on rec.trinket.
    trinketGroup = { push = true, inherit = true, kinds = { trinket = true }, fields = {
        onScreen = { d = "icons", t = "enum", values = { "icons", "none" },
            labels = { icons = "Icons", none = "Nothing, it only swaps" }, label = "On screen",
            desc = "Nothing: no icons at all while this window is shut. It still swaps your gear." },
        wornShow ={ d = "both", t = "enum", values = { "both", "slot13", "slot14" },
            labels = { both = "Both slots", slot13 = "Slot 1 only", slot14 = "Slot 2 only" }, label = "Worn slots" },
        bagShow = { d = "always", t = "enum", values = { "always", "cd", "ready", "never" },
            labels = { always = "Always", cd = "While on cooldown", ready = "While ready", never = "Never" },
            label = "Bag trinkets", desc = "When the trinkets you track show while they are in your bags." },
        bagPlace = { d = "above", t = "enum", values = { "slot", "above", "below", "left", "right" },
            labels = { slot = "Over its slot", above = "Above the slots", below = "Below the slots",
                left = "Left of the slots", right = "Right of the slots" }, label = "Bag trinkets sit",
            desc = "Over its slot: each one over the slot it swaps into (beside it while the slots go down)." },
        dir = { d = "across", t = "enum", values = { "across", "down" },
            labels = { across = "Across", down = "Down" }, label = "Direction" },
        bagOffX = { d = 0, t = "int", min = -200, max = 200, label = "Bag trinkets offset X" },
        bagOffY = { d = 0, t = "int", min = -200, max = 200, label = "Bag trinkets offset Y" },
        size = { d = 36, t = "int", min = 16, max = 80, label = "Slot icon size" },
        bagSize = { d = 28, t = "int", min = 12, max = 80, label = "Bag icon size" },
        spacing = { d = 4, t = "int", min = 0, max = 30, label = "Spacing" },
        slotBadge = { d = true, t = "bool", label = "Slot numbers", desc = "A small 1 or 2 on the worn slots." },
        notes = { d = true, t = "bool", label = "Notes under the icons",
            desc = "What happens next: Queued for Slot 1, Back in 5:30, Swaps in now." },
        -- how each slot's sequence shows on screen (the Display tab)
        style = { d = "bags", t = "enum", values = { "bags", "corner", "row" },
            labels = { bags = "Slots and bag row", corner = "Next in the corner", row = "Sequence row" }, label = "Style" },
        cornerAt = { d = "tr", t = "enum", values = { "tr", "tl", "br", "bl" },
            labels = { tr = "Top right", tl = "Top left", br = "Bottom right", bl = "Bottom left" }, label = "Corner" },
        cornerSize = { d = 40, t = "enum", values = { 30, 40, 50 }, labels = { [30] = "30 %", [40] = "40 %", [50] = "50 %" },
            label = "Size", desc = "Of the slot's icon." },
        rowDir = { d = "out", t = "enum", values = { "out", "down", "up", "right", "left" },
            labels = { out = "Outward", down = "Down", up = "Up", right = "To the right", left = "To the left" }, label = "Grows" },
        rowShow = { d = "all", t = "enum", values = { "all", "next2", "next1" },
            labels = { all = "The whole sequence", next2 = "The next two", next1 = "The next one" }, label = "Shows" },
        rowSize = { d = 70, t = "enum", values = { 60, 70, 80 }, labels = { [60] = "60 %", [70] = "70 %", [80] = "80 %" },
            label = "Size of the rest", desc = "Of the slot's icon." },
        rowPassive = { d = true, t = "bool", label = "Passive ones", desc = "The sequence's passive trinkets show in the row too." },
        rowMark = { d = true, t = "bool", label = "Mark the next one", desc = "A yellow edge on the trinket that goes on next." },
        bagBadge = { d = false, t = "bool", label = "Bag badge", desc = "A small bag on each trinket waiting in your bags." },
    } },
    trinketSwap = { kinds = { trinket = true }, fields = {
        auto = { d = false, t = "bool", label = "Swap trinkets on their own", hidden = true,
            desc = "Out of combat only: the game allows no trinket swap in combat." },
        readyAt = { d = 30, t = "enum", values = { 0, 15, 30, 60 },
            labels = { [0] = "No time left", [15] = "15 s or less left", [30] = "30 s or less left",
                [60] = "60 s or less left" },
            label = "Counts as ready with", dep = { field = "auto" }, hidden = true,
            desc = "Putting a use trinket on locks it for 30 s, so one that is nearly ready loses nothing." },
        waitBuff = { d = true, t = "bool", label = "Wait for its buff to end", dep = { field = "auto" }, hidden = true,
            desc = "A trinket you just used stays on until its buff is gone." },
        notDead = { d = true, t = "bool", label = "Not while dead", dep = { field = "auto" }, hidden = true },
        notCasting = { d = true, t = "bool", label = "Not while casting", dep = { field = "auto" }, hidden = true },
    } },
    look = { push = true, inherit = true, kinds = { cooldown = true, aura = true, reminder = true, bar = true, trinket = true }, fields = {
        showBorder = { d = false, t = "bool", label = "Container border" },
        showBackground = { d = false, t = "bool", label = "Container background" },
        borderColor = { d = { 0.11, 0.16, 0.25, 1 }, t = "color", alpha = true, label = "Border color" },
        -- past 1, snapped to whole pixels; 1 stays the one-unit edge it always was
        borderSize = { d = 1, t = "int", min = 1, max = 20, label = "Border thickness", dep = { field = "showBorder" } },
        bgColor = { d = { 0, 0, 0, 0.6 }, t = "color", alpha = true, label = "Background color" },
        -- The fill inside the green outline while the window is open. A
        -- Reminder group's is clear, so its dim marker is all that shows.
        editFill = { d = { 0, 0, 0, 0.5 }, dk = { reminder = { 0, 0, 0, 0 } }, t = "color", alpha = true,
            label = "Background while editing",
            desc = "The fill behind this group while the options window is open; opacity 0 means none." },
    } },
    -- Keybind text on every member, ORed with each icon's own switch (styling
    -- stays on the icon). Cooldown groups only: auras have no binding.
    keybind = { push = true, inherit = true, kinds = GK_CD, fields = {
        showKeybinds = { d = false, t = "bool", label = "Show keybinds on all icons" },
    } },
    -- What an aura group shows: its own aura icons by spell ID, or every aura on
    -- one unit, drawn by the game (Store.ShowsAll). What the group is, so no
    -- push bar and no layout look.
    unitAuras = { kinds = GK_AU, fields = {
        -- only where the game has the aura engine
        shows = { d = "tracked", t = "enum", values = { "tracked", "unit" },
            labels = { tracked = "Tracked auras", unit = "All auras on a unit" }, label = "Shows",
            showIf = function() return NS.DriverAuraGroups ~= nil and NS.DriverAuraGroups.IsAvailable() end,
            desc = "Tracked auras: the aura icons you add, matched by spell ID. All auras on a unit: every buff or debuff on a unit, no icons to add." },
        unit = { d = "player", t = "enum", values = { "player", "pet", "target", "focus",
                "partyme", "party", "party1", "party2", "party3", "party4", "raid", "nameplate" },
            labels = { player = "Player", pet = "Pet", target = "Target", focus = "Focus",
                partyme = "Me and my party", party = "Any party member", party1 = "Party 1", party2 = "Party 2", party3 = "Party 3",
                party4 = "Party 4", raid = "Any raid member", nameplate = "Enemy nameplates" }, label = "Unit",
            valueIf = { focus = function()
                return not (C_EventUtils and C_EventUtils.IsEventValid)
                    or C_EventUtils.IsEventValid("PLAYER_FOCUS_CHANGED")
            end },
            dep = { field = "shows", value = "unit" } },
        -- enemy nameplates show debuffs only in this version; both halves share
        -- the unit's container as two aura groups
        auraType = { d = "buff", t = "enum", values = { "buff", "debuff", "both" },
            labels = { buff = "Buffs", debuff = "Debuffs", both = "Buffs and debuffs" }, label = "Aura type",
            valueIf = { buff = Schema.UnitAuraOffPlates, both = Schema.UnitAuraBothOK },
            dep = { field = "shows", value = "unit" } },
        caster = { d = "any", t = "enum", values = { "any", "mine", "others" },
            labels = { any = "Anyone", mine = "Me (or my pet)", others = "Anyone but me" }, label = "Cast by",
            dep = { field = "shows", value = "unit" } },
        -- The grid: Rows by the arrangement's Columns is the cap, per half.
        rows = { d = 1, t = "int", min = 1, max = 10, label = "Rows",
            desc = "How many rows of auras show, each Columns wide; up to 40 auras. The rest show as others end.",
            dep = { field = "shows", value = "unit" } },
        fill = { d = "across", t = "enum", values = { "across", "down" },
            labels = { across = "Fill across first", down = "Fill down first" }, label = "Fill order",
            desc = "Across fills a row, then starts the next. Down fills a column, then starts the next.",
            dep = { { field = "shows", value = "unit" }, { field = "unit", notValue = "nameplate" } } },
        debuffLine = { d = true, t = "bool", label = "Debuffs start a new line",
            desc = "On: the debuffs start on the line after the buffs. Off: they follow straight on.",
            dep = { { field = "shows", value = "unit" }, { field = "auraType", value = "both" },
                { field = "unit", notValue = "nameplate" }, { field = "unit", notValue = "party" },
                { field = "unit", notValue = "partyme" }, { field = "unit", notValue = "raid" } } },
        showAt = { d = "group", t = "enum", values = { "group", "frames" },
            labels = { group = "In the group's place", frames = "On each party frame" }, label = "Show at",
            dep = { field = "shows", value = "unit" } },
        frameEdge = { d = "right", t = "enum", values = { "top", "bottom", "left", "right" },
            labels = { top = "Top", bottom = "Bottom", left = "Left", right = "Right" }, label = "Attach to the frame",
            dep = { { field = "shows", value = "unit" }, { field = "showAt", value = "frames" } } },
        frameX = { d = 4, t = "int", min = -200, max = 200, label = "Offset X",
            dep = { { field = "shows", value = "unit" }, { field = "showAt", value = "frames" } } },
        frameY = { d = 0, t = "int", min = -200, max = 200, label = "Offset Y",
            dep = { { field = "shows", value = "unit" }, { field = "showAt", value = "frames" } } },
        clicks = { d = false, t = "bool", label = "Click the icons",
            dep = { field = "shows", value = "unit" } },
        clickLeft = { d = "target", t = "enum", values = Schema.CLICK_VALUES, labels = Schema.CLICK_LABELS,
            valueIf = Schema.CLICK_IF, label = "Left click",
            dep = { { field = "shows", value = "unit" }, { field = "clicks" } } },
        clickRight = { d = "none", t = "enum", values = Schema.CLICK_VALUES, labels = Schema.CLICK_LABELS,
            valueIf = Schema.CLICK_IF, label = "Right click",
            dep = { { field = "shows", value = "unit" }, { field = "clicks" } } },
        order = { d = "default", t = "enum", values = { "default", "time" },
            labels = { default = "Game default", time = "Time left" }, label = "Order",
            desc = "Game default puts your own auras first. Time left puts the aura closest to running out first; auras that never end come last.",
            dep = { field = "shows", value = "unit" } },
        -- offered only where the game honours it (Schema.UnitAuraHideOK)
        hideSpells = { d = "", t = "text", label = "Hide these spells", hint = "Spell IDs, comma separated",
            desc = "Spell IDs to leave out of this group, separated by commas or spaces.",
            showIf = Schema.UnitAuraHideShown, dep = { field = "shows", value = "unit" } },
        -- The game's own dispel-type filter (the container's includeDispelTypes):
        -- any unit, enemies too, in combat; none ticked = every aura.
        dispelMagic = { d = false, t = "bool", label = "Magic", dep = { field = "shows", value = "unit" },
            desc = "Show Magic auras. Tick any dispel types to show only those; none ticked shows every aura." },
        dispelCurse = { d = false, t = "bool", label = "Curse", dep = { field = "shows", value = "unit" },
            desc = "Show Curse auras. Tick any dispel types to show only those; none ticked shows every aura." },
        dispelDisease = { d = false, t = "bool", label = "Disease", dep = { field = "shows", value = "unit" },
            desc = "Show Disease auras. Tick any dispel types to show only those; none ticked shows every aura." },
        dispelPoison = { d = false, t = "bool", label = "Poison", dep = { field = "shows", value = "unit" },
            desc = "Show Poison auras. Tick any dispel types to show only those; none ticked shows every aura." },
        -- Enemy nameplates: a row per plate, on the plate's edge. The pool of
        -- plate rows is Nameplates covered deep, grown out of combat.
        plateCount = { d = 20, t = "int", min = 1, max = Schema.UNIT_AURA_PLATES, label = "Nameplates covered",
            desc = "How many nameplates get a row, in the order the game numbers them. Each one keeps a set of frames ready.",
            dep = { { field = "shows", value = "unit" }, { field = "unit", value = "nameplate" } } },
        plateEdge = { d = "top", t = "enum", values = { "top", "bottom" },
            labels = { top = "Top", bottom = "Bottom" }, label = "Attach to the plate",
            dep = { { field = "shows", value = "unit" }, { field = "unit", value = "nameplate" } } },
        plateX = { d = 0, t = "int", min = -200, max = 200, label = "Offset X",
            dep = { { field = "shows", value = "unit" }, { field = "unit", value = "nameplate" } } },
        plateY = { d = 0, t = "int", min = -200, max = 200, label = "Offset Y",
            dep = { { field = "shows", value = "unit" }, { field = "unit", value = "nameplate" } } },
    } },
    -- Debuff type looks on a group showing every aura on a unit: parts the game
    -- shows on its buttons only for the dispel types given them
    -- (Drivers\AD_TypeLooks.lua), and with a full look per type one engine
    -- aura group per type (Drivers\AD_DriverUnitAuras.lua). Per group: no
    -- layout look, no push. Each type's own fields are added after this table
    -- from Schema.TYPE_LOOKS; a type's full look lives in rec.fullLooks.
    typeLook = { kinds = GK_AU, fields = {
        looks = { d = "off", t = "enum", values = { "off", "parts", "full" }, newAuraEngine = true,
            labels = { off = "Off", parts = "Colors and badges", full = "Full look per type" },
            -- kept in the list while picked, so the box never shows a bare key
            valueIf = { full = function(rec)
                return Schema.TypeFullOK(rec) or NS.Store.Resolve(rec, "typeLook", "looks") == "full"
            end },
            label = "Debuff type looks",
            desc = "Colors and badges keeps the game's order. Full look per type adds size, swipe, text and glow per type, in your order.",
            dep = { section = "unitAuras", field = "shows", value = "unit" } },
        washAlpha = { d = 0.3, t = "num", min = 0.05, max = 1, step = 0.05, label = "Color wash strength",
            dep = { { field = "looks", anyOf = { parts = true, full = true } },
                { section = "unitAuras", field = "shows", value = "unit" } } },
        labelSize = { d = 12, t = "int", min = 6, max = 32, label = "Label size",
            dep = { { field = "looks", anyOf = { parts = true, full = true } },
                { section = "unitAuras", field = "shows", value = "unit" } } },
        labelAnchor = { d = "BOTTOMRIGHT", t = "enum", values = POINTS,
            labels = { TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right", LEFT = "Left", CENTER = "Center",
                RIGHT = "Right", BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right" },
            label = "Label position",
            dep = { { field = "looks", anyOf = { parts = true, full = true } },
                { section = "unitAuras", field = "shows", value = "unit" } } },
        glowSize = { d = 1.4, t = "num", min = 1, max = 2.5, step = 0.05, fmt = "%.2f", label = "Glow size",
            desc = "How far the glow reaches past the icon: 1 sits on its edge.",
            dep = { { field = "looks", anyOf = { parts = true, full = true } },
                { section = "unitAuras", field = "shows", value = "unit" } } },
        ownLine = { d = false, t = "bool", label = "Each type on its own line",
            desc = "Each type starts a new line. Off: the types follow straight on, with no gap between them.",
            showIf = function(rec) return Schema.TypeFullOK(rec) end,
            dep = { { field = "looks", value = "full" }, { section = "unitAuras", field = "shows", value = "unit" } } },
        -- The types' keys in the order they show, comma separated; "" or a
        -- short list reads as the strip's order (TL.Order). A bespoke row
        -- moves the picked type (UI\AD_UnitAuraOptions.lua).
        order = { d = "", t = "text", hidden = true, label = "Type order",
            showIf = function(rec) return Schema.TypeFullOK(rec) end,
            dep = { { field = "looks", value = "full" }, { section = "unitAuras", field = "shows", value = "unit" } } },
    } },
    -- A reminder group's pulse (Drivers\AD_DriverReminders.lua), ArcUI v1's
    -- Cooldown Reminder window: each reminder that fires pulses at the group's
    -- spot, and one already up is replaced, queued or stacked beside it. The
    -- keys and ranges are v1's. Per group, so no layout look.
    pulse = { push = true, kinds = GK_RM, fields = {
        iconEnabled = { d = true, t = "bool", label = "Show pulse icon" },
        -- On by default, as in v1: an approved exception to new switches
        -- starting off.
        cancelOnCast = { d = true, t = "bool", label = "Cancel pulse on cast" },
        -- The pulse holds at full, no fade, until the cast or its trigger's
        -- "Clear when" ends it (RM.HOLD_MAX as a backstop). An "On use"
        -- pulse keeps its time: its cast is the reminder.
        holdUntilCast = { d = false, t = "bool", label = "Stay until cast",
            desc = "The pulse stays at full, with no fade, until you cast the spell or use the item, or its trigger's Clear when ends it." },
        hideMarker = { d = false, t = "bool", label = "Hide preview icon while editing",
            desc = "While this window is open, a dim copy of the first reminder's icon marks where pulses land. On shows only the outline and name tab." },
        queueMode = { d = "queue", t = "enum", values = { "replace", "queue", "stack" },
            labels = { replace = "Replace", queue = "Queue", stack = "Stack (side-by-side)" },
            label = "Overlap Behavior" },
        stackDirection = { d = "right", t = "enum", values = { "left", "right" },
            labels = { left = "Left", right = "Right" }, label = "Stack Direction",
            dep = { field = "queueMode", value = "stack" } },
        stackSpacing = { d = 4, t = "int", min = -32, max = 96, label = "Stack Spacing",
            dep = { field = "queueMode", value = "stack" } },
        replaceGuard = { d = 0.4, t = "num", min = 0, max = 2, step = 0.05, fmt = "%.2f",
            label = "Replace Guard (seconds)", dep = { field = "queueMode", value = "replace" } },
        queueMaxLen = { d = 3, t = "int", min = 1, max = 10, label = "Queue Max Length",
            dep = { field = "queueMode", value = "queue" } },
        queueInterDelay = { d = 0, t = "num", min = 0, max = 2, step = 0.05, fmt = "%.2f",
            label = "Queue Gap (seconds)", dep = { field = "queueMode", value = "queue" } },
        -- input: typed, not slid, so a pulse can run long
        pulseDuration = { d = 2, t = "num", min = 0.1, max = 600, step = 0.05, fmt = "%.2f", input = true,
            label = "Pulse Duration (seconds)" },
        size = { d = 80, t = "int", min = 32, max = 256, label = "Icon Size" },
        iconOpacity = { d = 1, t = "num", min = 0.1, max = 1, step = 0.05, label = "Icon Opacity" },
        animStyle = { d = "fade", t = "enum", values = { "fade", "no_fade", "flash", "zoom" },
            labels = { fade = "Fade", no_fade = "No Fade (snap off)", flash = "Flash (urgent)",
                zoom = "Zoom (pop in + fade)" },
            label = "Default Animation" },
        animFadeSmoothing = { d = "OUT", t = "enum", values = { "NONE", "OUT", "IN", "IN_OUT" },
            labels = { NONE = "Linear", OUT = "Ease Out", IN = "Ease In", IN_OUT = "Ease In/Out" },
            label = "Fade Curve", dep = { field = "animStyle", value = "fade" } },
        animFlashSpeed = { d = 0.10, t = "num", min = 0.03, max = 0.30, step = 0.01, fmt = "%.2f",
            label = "Flash Step Speed", dep = { field = "animStyle", value = "flash" } },
        animZoomStart = { d = 0.70, t = "num", min = 0.30, max = 1, step = 0.05, fmt = "%.2f",
            label = "Zoom Start Scale", dep = { field = "animStyle", value = "zoom" } },
        animZoomPeak = { d = 1.15, t = "num", min = 1, max = 1.50, step = 0.05, fmt = "%.2f",
            label = "Zoom Peak Scale", dep = { field = "animStyle", value = "zoom" } },
        animZoomPopTime = { d = 0.12, t = "num", min = 0.04, max = 0.40, step = 0.01, fmt = "%.2f",
            label = "Zoom Pop Speed", dep = { field = "animStyle", value = "zoom" } },
        animZoomSettleTime = { d = 0.08, t = "num", min = 0.02, max = 0.30, step = 0.01, fmt = "%.2f",
            label = "Zoom Settle Speed", dep = { field = "animStyle", value = "zoom" } },
        -- Aura reminders (aura icons made for the group) sit in a row beside
        -- the pulse area, each shown by the game while its aura is missing;
        -- the pulse keeps its own spot. The spacing also parts row and pulse.
        auraSide = { d = "below", t = "enum", values = { "below", "above", "left", "right" },
            labels = { below = "Below the pulse", above = "Above the pulse", left = "Left of the pulse",
                right = "Right of the pulse" },
            label = "Aura reminders sit" },
        auraSize = { d = 40, t = "int", min = 16, max = 128, label = "Aura reminder size" },
        auraSpacing = { d = 4, t = "int", min = 0, max = 40, label = "Aura reminder spacing" },
    } },
    -- A reminder group's sounds and speech. The default sound is v1's Default
    -- (the Drumroll Ding kit); a trigger plays it only once its sound is on.
    audio = { push = true, kinds = GK_RM, fields = {
        soundEnabled = { d = true, t = "bool", label = "Enable sound" },
        -- values and labels: the alerts channel's, set below the table
        soundChannel = { d = "Master", t = "enum", label = "Sound Channel" },
        soundName = { d = "kit:12867", t = "sound", label = "Default Alert Sound" },
        cutoffPreviousSound = { d = false, t = "bool", label = "Cut off previous sound" },
        cutoffFadeTime = { d = 0.1, t = "num", min = 0, max = 0.5, step = 0.05, fmt = "%.2f",
            label = "Cutoff fade-out (seconds)", dep = { field = "cutoffPreviousSound" } },
        ttsVoiceOverride = { d = "default", t = "enum", values = { "default", "male", "female" },
            labels = { default = "Default (WoW setting)", male = "Male", female = "Female" },
            label = "Voice" },
        ttsRateOverride = { d = false, t = "bool", label = "Override speech rate" },
        ttsRate = { d = 0, t = "int", min = -10, max = 10, label = "Speech Rate",
            dep = { field = "ttsRateOverride" } },
    } },
    frame = { fields = {
        strata = { adv = "frame", d = "MEDIUM", t = "enum",
            values = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }, label = "Frame strata" },
        level = { adv = "frame", d = 1, t = "int", min = 1, max = 100, label = "Frame level" },
    } },
    -- Anchoring (Core\AD_Anchor.lua). Dragging an anchored group edits the
    -- offsets; pos is never written while anchored. The target fields are
    -- hidden: the Anchoring tab draws its own rows.
    anchor = { fields = {
        anchorEnabled = { d = false, t = "bool", hidden = true, label = "Anchor this group" },
        anchorTargetKind = { d = "group", t = "enum", values = { "group", "bar", "icon", "layout", "frame", "mouse" },
            hidden = true, label = "Anchor to", dep = { field = "anchorEnabled" } },
        anchorTargetId = { d = 0, t = "id", hidden = true, label = "Anchor target id" },
        anchorTargetFrame = { d = "", t = "text", hidden = true, label = "Anchor frame name" },
        -- anchors 2 to 4, tried in order after the first pick, before the own
        -- position: a pick value ("bar:12", "frame") and a frame's name
        -- (Core\AD_Anchor.lua Effective; rows: Options.AnchorListRows)
        anchorBackup1 = { d = "", t = "text", hidden = true, label = "Anchor 2" },
        anchorBackup1Frame = { d = "", t = "text", hidden = true, label = "Anchor 2 frame name" },
        anchorBackup2 = { d = "", t = "text", hidden = true, label = "Anchor 3" },
        anchorBackup2Frame = { d = "", t = "text", hidden = true, label = "Anchor 3 frame name" },
        anchorBackup3 = { d = "", t = "text", hidden = true, label = "Anchor 4" },
        anchorBackup3Frame = { d = "", t = "text", hidden = true, label = "Anchor 4 frame name" },
        anchorSrcPoint = { d = "TOP", t = "enum", values = POINTS,
            label = "My point", dep = { field = "anchorEnabled" } },
        -- The cursor is a point, so there is no target point to pick.
        anchorDstPoint = { d = "BOTTOM", t = "enum", values = POINTS,
            label = "Target point",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorOffsetX = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset X", dep = { field = "anchorEnabled" } },
        anchorOffsetY = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset Y", dep = { field = "anchorEnabled" } },
        anchorMatchWidth = { d = false, t = "bool", label = "Match target width",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorMatchWidthAdjust = { d = 0, t = "int", min = -200, max = 200,
            label = "Match width adjust",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "mouse" },
                { field = "anchorMatchWidth" } } },
    } },
    -- Mouse tier for the group's icons ("inherit": the layout, then Settings).
    -- A reminder group's pulses never take the mouse; a Smart Gear Group's
    -- icons have clicks and tooltips of their own, and take pings.
    mouse = { push = true, kinds = { cooldown = true, aura = true, trinket = true }, fields = {
        clickThrough = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            kinds = { cooldown = true, aura = true }, label = "Click-through" },
        pingable = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            kinds = { cooldown = true, trinket = true }, label = "Pingable", desc = PING_DESC },
        showTooltip = { d = "inherit", t = "enum", values = { "inherit", "on", "off", "edit" },
            kinds = { cooldown = true, aura = true },
            labels = { inherit = "Inherit", on = "On", off = "Off", edit = "Only while this window is open" },
            label = "Show tooltips" },
    } },
    -- How its icons' countdowns round; an icon's own choice wins, "global"
    -- follows Settings > Timers (Factory.IconRounding).
    timers = { push = true, kinds = { cooldown = true, aura = true }, fields = {
        rounding = { d = "global", t = "enum", values = { "global", "up", "down" },
            labels = { global = "Same as Settings", up = "Round up", down = "Round down" },
            label = "Round timer numbers" },
    } },
}

-- The dispel types a group's type looks know, in the strip's order, with the
-- game's own colours (Blizzard's debuff type colours). "None" is an aura with
-- no type; it has no badge art.
Schema.TYPE_LOOKS = {
    { key = "Magic", label = "Magic", color = { 0.2, 0.6, 1, 1 } },
    { key = "Curse", label = "Curse", color = { 0.6, 0, 1, 1 } },
    { key = "Disease", label = "Disease", color = { 0.6, 0.4, 0, 1 } },
    { key = "Poison", label = "Poison", color = { 0, 0.6, 0, 1 } },
    { key = "None", label = "No type", color = { 0.8, 0, 0, 1 }, noBadge = true },
}
-- a type's row labels: one whole line per pattern around the type's name
Schema.TYPE_LABELS = { border = "%s border", color = "%s color", wash = "%s color wash", label = "%s label",
    glow = "%s glow", hint = "A short word, like %s" }
do
    local fields = Schema.iconGroup.typeLook.fields
    local dep = { { field = "looks", anyOf = { parts = true, full = true } },
        { section = "unitAuras", field = "shows", value = "unit" } }
    local never = function() return false end
    for _, t in ipairs(Schema.TYPE_LOOKS) do
        local k, name = t.key, t.label
        fields["border" .. k] = { d = t.noBadge and "normal" or "color", t = "enum",
            values = { "normal", "color", "blizzard", "blizzardBadge", "badge" },
            labels = { normal = "Normal look", color = "Your color", blizzard = "Blizzard border",
                blizzardBadge = "Blizzard border with badge", badge = "Badge only" },
            valueIf = t.noBadge and { blizzardBadge = never, badge = never } or nil,
            label = Schema.TYPE_LABELS.border:format(name),
            desc = "Normal look keeps the group's border. Your color uses this type's color below. The Blizzard ones are the game's own debuff borders.",
            dep = dep }
        fields["color" .. k] = { d = { t.color[1], t.color[2], t.color[3], 1 }, t = "color", label = Schema.TYPE_LABELS.color:format(name),
            desc = "This type's border, color wash, label and glow use it.", dep = dep }
        fields["wash" .. k] = { d = false, t = "bool", label = Schema.TYPE_LABELS.wash:format(name),
            desc = "Tints the icon in this type's color. Color wash strength is under All.", dep = dep }
        fields["label" .. k] = { d = "", t = "text", label = Schema.TYPE_LABELS.label:format(name),
            hint = Schema.TYPE_LABELS.hint:format(name:sub(1, 1)),
            desc = "A word on the icon in this type's color. Size and position are under All.", dep = dep }
        fields["glow" .. k] = { d = false, t = "bool", label = Schema.TYPE_LABELS.glow:format(name),
            desc = "A soft glow around the icon in this type's color. Glow size is under All.", dep = dep }
    end
end
Schema.TYPE_KEYS = {}
for _, t in ipairs(Schema.TYPE_LOOKS) do Schema.TYPE_KEYS[t.key] = true end

-- A full look per type splits one half into an engine aura group per type:
-- Buffs or Debuffs alone (a group per type cannot start the debuffs on a new
-- line once its first type is empty), off the plates and any-member units (a
-- group per type on every row is too many frames). Elsewhere the types show
-- Colors and badges.
function Schema.TypeFullOK(rec)
    local unit, _, both = Schema.UnitAuraShape(rec)
    return unit ~= "nameplate" and not Schema.UNIT_AURA_MEMBERS[unit] and both ~= true
end

-- What a type's full look may set: the icon look rows a show-all group's
-- buttons honour (Factory.StyleAuraButton), by block, in the order the type's
-- rows show them (UI\AD_UnitAuraOptions.lua). Glows add every numbered glow's
-- fields but Glow for and only in combat, which need a lane of the icon's own.
Schema.TYPE_FULL_BLOCKS = {
    -- worded apart from the group's own Icon scale on the same sub-tab
    { tab = "Icon", title = "Size", section = "position",
        fields = { "useGroupScale", "iconScale", "iconWidth", "iconHeight" },
        labels = { useGroupScale = "Use the group's size", iconScale = "This type's scale",
            iconWidth = "This type's width (0 = the group's size)", iconHeight = "This type's height (0 = the group's size)" } },
    { tab = "Icon", title = "Look", section = "appearance", fields = { "cropToShape", "zoom", "aspectRatio", "cropFocus", "padding" } },
    { tab = "Icon", title = "Art", section = "appearance", fields = { "forceHideIcon", "customIconFrom", "customIcon" } },
    { tab = "Icon", title = "Border", section = "appearance",
        fields = { "borderEnabled", "borderColor", "borderThickness", "borderInset", "dispelBorder" } },
    { tab = "Icon", title = "Shadow", section = "appearance", fields = { "shadowEnabled", "shadowSize" } },
    { tab = "Icon", title = "Swipe", section = "auraSwipe",
        fields = { "swipeShow", "swipeColor", "swipeReverse", "swipeEdge", "edgeColor", "edgeScale", "swipeBling" } },
    { tab = "Icon", title = "While the aura is up", section = "auraActive",
        fields = { "activeAlpha", "activeDesaturate", "activeTintEnabled", "activeTintColor", "activePreserveText", "activePreserveSwipe" } },
    { tab = "Glows", glows = true, section = "auraActive" },
    { tab = "Text", title = "Duration text", section = "text",
        fields = { "durationText", "durationRounding", "durationUnitGap", "durationFont", "durationSize", "durationColor",
            "durationOutline", "durationShadow", "durationShadowColor", "durationShadowX", "durationShadowY",
            "durationAnchor", "durationX", "durationY" } },
    { tab = "Text", title = "Format", section = "text",
        fields = { "durationAbbrev", "durationDecimals", "durationDecimalThreshold", "durationShowBelow" } },
    { tab = "Text", title = "Color by time left", section = "text",
        fields = { "durationColorBands", "durBand1Sec", "durBand1Color", "durBand2Sec", "durBand2Color",
            "durBand3Sec", "durBand3Color", "durBand4Sec", "durBand4Color", "durBand5Sec", "durBand5Color",
            "durationBandsPercent", "durBand1Pct", "durBand2Pct", "durBand3Pct", "durBand4Pct", "durBand5Pct", "durBandCount" } },
    { tab = "Text", title = "Stacks", section = "text",
        fields = { "stackText", "stackFont", "stackSize", "stackColor", "stackOutline", "stackShadow",
            "stackShadowColor", "stackShadowX", "stackShadowY", "stackAnchor", "stackX", "stackY", "stackShowSingle" } },
    { tab = "Text", title = "Color by count", section = "text",
        fields = { "stackColorBands", "stkBand1Min", "stkBand1Color", "stkBand2Min", "stkBand2Color",
            "stkBand3Min", "stkBand3Color", "stkBand4Min", "stkBand4Color", "stkBand5Min", "stkBand5Color",
            "stkBand6Min", "stkBand6Color", "stkBandCount" } },
}
Schema.TYPE_FULL_GLOW_SKIP = { activeGlowFor = true, activeGlowCombatOnly = true }

-- [section] = { [field] = true }: the fields a type's full look keeps
-- (Store.CleanTypeLooks drops the rest).
Schema.TYPE_FULL_FIELDS = {}
do
    local out = Schema.TYPE_FULL_FIELDS
    local function Add(section, field)
        local sec = Schema.icon[section]
        if not (sec and sec.fields[field]) then return end
        out[section] = out[section] or {}
        out[section][field] = true
    end
    for _, b in ipairs(Schema.TYPE_FULL_BLOCKS) do
        if b.glows then
            for k = 1, Schema.AURA_GLOW_SLOTS or 1 do
                local suf = (k > 1) and tostring(k) or ""
                for _, name in ipairs(Schema.AURA_GLOW_FIELDS) do
                    if not Schema.TYPE_FULL_GLOW_SKIP[name] then Add(b.section, name .. suf) end
                end
            end
        else
            for _, f in ipairs(b.fields) do Add(b.section, f) end
        end
    end
end

-- A reminder group plays on the same channels as the alerts, its spoken lines
-- on none (its default sound always needs the row, so no showIf).
do
    local from = Schema.icon.alerts.fields.soundChannel
    local to = Schema.iconGroup.audio.fields.soundChannel
    to.values, to.labels, to.desc = from.values, from.labels, from.desc
end

-- A reminder record (a Reminder group's member) keeps its triggers as a list
-- (rec.triggers, Store.CleanTriggers), not as schema rows. Its `pulse` section
-- is its own look, the group's field definitions shared; a field it leaves
-- unset reads its group's value (Store.Resolve).
Schema.reminder = { pulse = { fields = {} } }
for _, k in ipairs(Schema.REMINDER_LOOK) do
    Schema.reminder.pulse.fields[k] = Schema.iconGroup.pulse.fields[k]
end

-- Bars: layout children with a free position, never group members. A bar joins
-- a group by anchoring to it, so the group is an anchor field, not a parent.
-- This table is the only source of bar defaults.

local BK_CD   = { cooldown = true }
local BK_CDTM = { cooldown = true, timer = true }
-- Plus aura duration bars (the section's kindModes keeps aura stack bars out).
local BK_CDTMA = { cooldown = true, timer = true, aura = true }
-- Text runs go only to kinds something writes them for (checked against the
-- writers in Bars\AD_Bars.lua). Duration: cooldown (its Cooldown widget), aura
-- (engine SetDurationText), timer and swing (RunTimedFill). Stack: cooldown
-- (charges), aura (engine SetApplicationCount), stack (the power).
-- Enchant bars (Bars\AD_EnchantBar.lua) draw the countdown C-side like a
-- cooldown bar and write their charges as the stack text; totem bars
-- (Bars\AD_TotemBar.lua) draw theirs the same way.
local BK_DUR  = { cooldown = true, aura = true, timer = true, swing = true, enchant = true, totembar = true }
-- Cast bars share the duration text's look (the castbar runtime writes the time
-- left with SetFormattedText; it is secret for a target in combat) but not the
-- rounding or the decimals threshold: both would compare that time.
local BK_CAST = { cast = true }
-- A Cooldown Manager bar (Bars\AD_CDMBar.lua) copies a time that may be secret
-- the same way, so it takes the castbar's share of the duration rows.
local BK_DURC = { cooldown = true, aura = true, timer = true, swing = true, cast = true, enchant = true, cdmbar = true,
    totembar = true }
local BK_RES  = { resource = true }
local BK_HP   = { health = true }
-- the powers that rest full; the others rest empty
Schema.REST_FULL = { [0] = true, [2] = true, [3] = true, [5] = true, [19] = true }
-- a health threshold's gradient end until it is set: the bar's own
function Schema.BarEnd(rec) return NS.Store.Resolve(rec, "fill", "gradientColor") end

-- A resource bar's chosen power (nil: Automatic, or not a resource bar), and
-- the gates its power-specific rows read.
function Schema.ResPower(rec)
    if not rec or rec.barKind ~= "resource" then return nil end
    local pt = rec.driver and tonumber(rec.driver.powerType)
    if pt == nil or pt < 0 then return nil end
    return pt
end
-- runes and essence come back one point at a time
function Schema.Recharges(rec)
    local pt = Schema.ResPower(rec)
    return pt == 5 or pt == 19
end
-- Powers that fold in half: all but those whose cells run timers (runes,
-- essence) or fill in tenths (shards); of the counts we read ourselves, the
-- point ones (Maelstrom Weapon, soul fragments), never stagger.
function Schema.FoldsPower(pt)
    if pt == nil or pt == 5 or pt == 19 or pt == 7 then return false end
    local RP = NS.Bars and NS.Bars.ResPowers
    if RP and RP.Pseudo(pt) then return RP.IsPoint(pt) == true end
    return true
end
-- Colour rules colour one continuous fill: never pips, nor the rune and
-- essence slots that draw each point on its own.
function Schema.ResColorsOK(rec)
    if not rec or rec.barKind ~= "resource" then return false end
    local S = NS.Store
    if S and S.Resolve and S.Resolve(rec, "resource", "style") == "pips" then return false end
    return not Schema.Recharges(rec)
end
-- an Automatic bar offers it: the power it shows decides (ResCells.Folded)
function Schema.Foldable(rec)
    if not rec or rec.barKind ~= "resource" then return false end
    local raw = rec.driver and tonumber(rec.driver.powerType)
    if raw == nil or raw < 0 then return true end
    return Schema.FoldsPower(raw)
end
-- a stack bar drawn as one fill: an aura's or a custom bar's
Schema.RING_FOLD = 40
function Schema.StackFoldable(rec)
    if not rec or rec.barMode ~= "stack" or (rec.barKind ~= "aura" and rec.barKind ~= "timer") then return false end
    if NS.Store.Resolve(rec, "stacklook", "style") ~= "bar" then return false end
    -- a custom bar with no Max stacks has no middle
    if rec.barKind == "timer" then return (tonumber(rec.driver and rec.driver.maxStacks) or 0) >= 2 end
    if NS.AuraAppWindow ~= true then return false end
    -- an aura ring's second half is an arc per stack, twenty at most
    local B = NS.Bars
    return not Schema.BarRing(rec) or B == nil or B.MaxStacksFor == nil
        or (tonumber(B.MaxStacksFor(rec)) or 5) <= Schema.RING_FOLD
end
function Schema.HasBlizzardBar(rec)
    local pt = Schema.ResPower(rec)
    local RC = NS.Bars and NS.Bars.ResCells
    return pt ~= nil and RC ~= nil and RC.HasBlizzardBar(pt)
end
-- Timer (custom) bars write their rule-driven stacks as the stack text.
-- A totem bar set to Which one: Any writes how many of its totems are out.
local BK_CST  = { cooldown = true, stack = true, aura = true, enchant = true, timer = true, totembar = true }
-- Hide-at-zero needs our own writer to pass the count through the secret-safe
-- truncator; the engine writes an aura bar's stack text, so its "0" is a piece
-- of ours that shows while the aura is missing.
local BK_STKZ = { cooldown = true, stack = true, timer = true, aura = true }
local BK_TMSW = { timer = true, swing = true, aura = true, enchant = true, cdmbar = true, totembar = true }
-- Aura bars too: SetDurationBar takes direction and interpolation from the
-- caller, so fillMode and smoothing work on aura duration bars.
local BK_FILL = { cooldown = true, timer = true, swing = true, aura = true, enchant = true, special = true, totembar = true }
-- Smoothing also reaches resource and health bars (StatusBar:SetValue takes an
-- interpolation on 12.x). Timer and swing fills are per-frame GetTime math with
-- nothing to interpolate, so they are left out.
local BK_SMOOTH = { cooldown = true, aura = true, resource = true, health = true }
-- A cooldown bar whose fill is a still block (fillMode "solid", duration mode).
function Schema.CdSolid(rec)
    local S = NS.Store
    return type(rec) == "table" and rec.barKind == "cooldown" and (rec.barMode or "duration") == "duration"
        and S ~= nil and S.Resolve ~= nil and S.Resolve(rec, "fill", "fillMode") == "solid"
end
-- The bars that can be a ring (fill.shape): cooldown, charge, aura, custom,
-- totem and resource bars.
Schema.RING_KINDS = { cooldown = true, aura = true, timer = true, totembar = true, resource = true }
function Schema.CanRing(kind)
    return Schema.RING_KINDS[kind] == true
end
function Schema.BarRing(rec)
    local S = NS.Store
    return type(rec) == "table" and Schema.CanRing(rec.barKind)
        and S ~= nil and S.Resolve ~= nil and S.Resolve(rec, "fill", "shape") == "ring"
end
-- a straight bar's rows (border, orientation, gradient, padding): gone on a ring
function Schema.NotRing(rec) return not Schema.BarRing(rec) end
Schema.RING_SIDES = { TOP = "Outside the ring", BOTTOM = "Inside the ring", CENTER = "On the ring" }
-- A fill a game-driven aura piece may colour: one straight fill (the piece is
-- cut along the fill's edge, and a ring's edge turns).
function Schema.ResAuraFillOK(rec) return Schema.ResColorsOK(rec) and Schema.NotRing(rec) end
-- A stack bar whose segments each wear their own border: no one fill to pad or mark
function Schema.EachSegment(rec)
    local S = NS.Store
    return rec ~= nil and rec.barMode == "stack" and (rec.barKind == "aura" or rec.barKind == "timer")
        and S.Resolve(rec, "stacklook", "style") == "segmented" and not Schema.SegWhole(rec)
end
-- one background and border around the row of segments: picked, or segments
-- that overlap (a gap under 0), which have no room for a border each
function Schema.SegWhole(rec)
    local S = NS.Store
    return S.Resolve(rec, "stacklook", "segFrame") == "whole" or Schema.SegOverlap(rec)
end
function Schema.SegOverlap(rec)
    return (tonumber(NS.Store.Resolve(rec, "stacklook", "segGap")) or 2) < 0
end
-- a castbar of your own casts: the only one whose spell ID reads plain in combat
function Schema.PlayerCast(rec)
    return type(rec) == "table" and rec.barKind == "cast"
        and ((rec.driver and rec.driver.unit) or "player") == "player"
end
-- a castbar showing your target's or focus's casts
function Schema.OtherCast(rec)
    local u = type(rec) == "table" and rec.barKind == "cast" and rec.driver and rec.driver.unit
    return u == "target" or u == "focus"
end
-- a castbar; with several bars picked at once, every one of them
function Schema.AllCast(rec)
    if type(rec) ~= "table" or rec.barKind ~= "cast" then return false end
    for _, id in ipairs(rec._adIds or {}) do
        local r = NS.Store.Get(id)
        if not (r and r.barKind == "cast") then return false end
    end
    return true
end
-- Casts the game marks as important: retail only.
Schema.IMPORTANT_KINDS = NS.IsForever == true and {} or BK_CAST
-- Every kind but range bars, whose plate is always full in its band's colour: no
-- fill colour, fill direction or tick marks there.
local BK_NOTRANGE = { cooldown = true, aura = true, timer = true, stack = true, swing = true,
    resource = true, health = true, cast = true, enchant = true, special = true }
-- The fill colour and direction reach a Cooldown Manager bar and a totem bar
-- too; tick marks do not, since nothing plain gives their timer a length to mark.
local BK_TINT = { cdmbar = true, totembar = true }
for k in pairs(BK_NOTRANGE) do BK_TINT[k] = true end
-- The kinds whose tick marks follow the tick mode; a deck bar's marks are its
-- procs (Bars\AD_SpecialBar.lua), so it has no mode to pick.
local BK_TICKMODE = { cooldown = true, aura = true, timer = true, stack = true, swing = true,
    resource = true, health = true, cast = true, enchant = true }
-- Every kind that draws a bar: a text element (Bars\AD_TextElement.lua) is one
-- string in a box, with no fill, chrome or text runs of the bar's.
local BK_DRAWN = { cooldown = true, aura = true, timer = true, stack = true, swing = true,
    resource = true, health = true, cast = true, enchant = true, range = true, special = true, cdmbar = true,
    totembar = true }

local BAR_ANCHORS ={ "LEFT", "CENTER", "RIGHT", "TOPLEFT", "TOP", "TOPRIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
Schema.BAR_ANCHORS = BAR_ANCHORS
-- Bar text anchors: the frame points plus OUTER* positions outside the bar.
local TEXT_ANCHORS = { "LEFT", "CENTER", "RIGHT", "TOPLEFT", "TOP", "TOPRIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT", "OUTERTOP", "OUTERBOTTOM", "OUTERLEFT", "OUTERRIGHT",
    -- Outer corners: text off the top or bottom edge from the left or right
    -- end. The name defaults to OUTERTOPLEFT so it never meets the stack text.
    "OUTERTOPLEFT", "OUTERTOPRIGHT", "OUTERBOTTOMLEFT", "OUTERBOTTOMRIGHT" }
Schema.TEXT_ANCHORS = TEXT_ANCHORS
local TEXT_ANCHOR_LABELS = {
    LEFT = "Left", CENTER = "Center", RIGHT = "Right",
    TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right",
    BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right",
    OUTERTOP = "Above", OUTERBOTTOM = "Below",
    OUTERLEFT = "Left of the bar", OUTERRIGHT = "Right of the bar",
    OUTERTOPLEFT = "Above, left", OUTERTOPRIGHT = "Above, right",
    OUTERBOTTOMLEFT = "Below, left", OUTERBOTTOMRIGHT = "Below, right",
}
Schema.TEXT_ANCHOR_LABELS = TEXT_ANCHOR_LABELS

-- The Ready text's offset until one is set: the duration text's while both hang
-- on the same spot, none once it has a spot of its own.
function Schema.ReadyOffset(rec, field)
    local S = NS.Store
    return S.Resolve(rec, "text", "readyAnchor") == S.Resolve(rec, "text", "durAnchor") and S.Resolve(rec, "text", field) or 0
end

-- Every position offset defaults to 0: 0 means on the anchor point, nothing
-- hidden. These were the old defaults, which a record from before keeps
-- (Store.KeepOldOffsets): { section, field, old, the anchor an X runs along
-- (an outer top or bottom anchor drops it), a switch that must be on }.
Schema.OLD_OFFSETS = {
    icon = {
        { "keybind", "keybindX", 2 }, { "keybind", "keybindY", -2 },
        { "text", "stackX", -2 }, { "text", "stackY", 2 },
        { "text", "ammoX", 2 }, { "text", "ammoY", 2 },
    },
    bar = {
        { "text", "durOffsetX", -3, "durAnchor" }, { "text", "stkOffsetX", 3, "stkAnchor" },
        { "text", "res2OffsetX", -3, "res2Anchor" }, { "text", "res3OffsetX", 3, "res3Anchor" },
        { "text", "hpOffsetX", -3, "hpAnchor" }, { "text", "hp2OffsetX", 3, "hp2Anchor" },
        { "text", "nameOffsetY", 1 },
        { "anchor", "anchorOffsetY", -2, nil, "anchorEnabled" },
    },
}

-- The color band sets that became a count (one band when switched on, "+ Add
-- band" for more) and the looks they had before, for
-- Store.KeepOldBands: the count field, the old count when it had a default
-- (oldCount), else the old per-band values and colors (value / color name a
-- band's fields, %d its number) - a band counted when its value was above 0.
Schema.OLD_BANDS = {
    icon = {
        { section = "text", toggle = "durationColorBands", count = "durBandCount",
            value = "durBand%dSec", color = "durBand%dColor",
            vals = { 5, 60, 0 }, cols = { { 0.9, 0.15, 0.15, 1 }, { 0.95, 0.75, 0.2, 1 }, { 1, 1, 1, 1 } } },
        { section = "text", toggle = "stackColorBands", count = "stkBandCount",
            value = "stkBand%dMin", color = "stkBand%dColor",
            vals = { 1, 3, 6 }, cols = { { 1, 1, 1, 1 }, { 0.48, 0.85, 0.56, 1 }, { 0.9, 0.15, 0.15, 1 } } },
    },
    bar = {
        { section = "thresholds", toggle = "threshEnabled", count = "threshCount", oldCount = 2 },
    },
}

-- Live slider bounds: a field may carry minFn / maxFn (record -> number), which
-- the editor's number rows re-read on every sync. The stack threshold sliders
-- use this one to run up to the bar's own maximum.
Schema.MaxStacksFn = function(rec)
    local B = NS.Bars
    return (B and B.MaxStacksFor and B.MaxStacksFor(rec)) or 5
end

-- How far down two charges go: touching, or with a border each, sharing it as
-- one line. A power-stack bar's dividers keep a pixel.
Schema.SpacingMinFn = function(rec)
    local S = NS.Store
    if S.KindOf(rec) == "stack" then return 1 end
    if S.Resolve(rec, "segments", "chargeBorderOn") ~= true then return 0 end
    return -math.max(1, math.floor((tonumber(S.Resolve(rec, "segments", "chargeBorderThickness")) or 1) + 0.5))
end

-- An aura bar's max-stacks fill needs the applications window 12.1.0 lacks;
-- a resource bar draws its own and keeps it.
Schema.NewEngineFill = function(rec)
    return not (NS.AuraAppWindow ~= true and NS.Store and NS.Store.KindOf(rec) == "aura")
end

-- A text element's format rows show by its source (a count, an amount, a time):
-- the runtime classifies (Bars\AD_TextElement.lua); without it every row shows.
local function TextSourceIs(what)
    return function(rec)
        local T = NS.TextElements
        if not (T and T[what]) then return true end
        return T[what](rec) == true
    end
end
Schema.TextNumeric = TextSourceIs("NumericSource")
Schema.TextCounted = TextSourceIs("CountedSource")
Schema.TextTimed = TextSourceIs("TimedSource")
Schema.TextValue = TextSourceIs("ValueSource")

local READOUT_VALUES = { "value", "abbreviated", "valuemax", "percent", "pctnum", "none" }
local READOUT_LABELS = { value = "Value", abbreviated = "Short value (5.2k)", valuemax = "Value / max",
    percent = "Percent", pctnum = "Percent, no sign", none = "Nothing" }

-- A deck bar's fill wears its procs' colours while Color by procs used is on,
-- so its own Fill color shows only with that off (Bars\AD_SpecialBar.lua);
-- a resource bar's only while Color by is Fill color, else it is a dead row.
Schema.DeckFillColorShows = function(rec)
    if rec and rec.barKind == "resource" then
        return NS.Store ~= nil and NS.Store.Resolve(rec, "resource", "usePowerColor") == false
    end
    if not (rec and rec.barKind == "special") then return true end
    return NS.Store ~= nil and NS.Store.Resolve(rec, "deck", "stateFill") == false
end
-- What an empty deck text template shows: the tracker's own words.
Schema.DeckTemplateHint = function(which)
    return function(rec)
        local SBm = NS.SpecialBars
        return SBm and SBm.TemplateHint(rec, which) or ""
    end
end
-- The numbers of a custom tick list in the order typed: one parse for the
-- marks (Bars\AD_Bars.lua TickFractions) and the panel's colour rows, so
-- Color each tick's "Tick n color" is always the nth number drawn.
function Schema.TickValues(s)
    local out = {}
    for v in tostring(s or ""):gmatch("[%d%.]+") do
        local n = tonumber(v)
        if n then out[#out + 1] = n end
    end
    return out
end
-- A castbar's stage colors list while the stages fill in them or the
-- dividers wear them.
Schema.StageColorsShow = function(rec)
    local S = NS.Store
    if not (S and rec) then return false end
    return S.Resolve(rec, "fill", "castStageColors") == true
        or (S.Resolve(rec, "ticks", "castStageMarks") == true and S.Resolve(rec, "ticks", "castStageMarkColors") == true)
end
-- Stack colours: up to this many steps after the fill colour; a bar's own
-- colour per stack covers the most cells a bar draws.
Schema.STACK_COLORS, Schema.STACK_CELLS = 5, 20
-- the rows of step n: the switch, that many steps, colouring by steps
local function StepDep(n)
    local by = { field = "scBy", notValue = "each" }
    if n < 2 then return { { field = "scEnabled" }, by } end
    return { { field = "scEnabled" }, { field = "scCount", min = n }, by }
end
-- a bar that draws a coloured cell per stack: an aura bar's segments, a custom
-- bar's pips and segments, a resource bar's points
function Schema.EachStack(rec)
    local S = NS.Store
    if not (rec and S and S.Resolve) then return false end
    if rec.barKind == "resource" then return S.Resolve(rec, "resource", "style") == "pips" end
    if (rec.barKind ~= "aura" and rec.barKind ~= "timer") or rec.barMode ~= "stack" then return false end
    local style = S.Resolve(rec, "stacklook", "style")
    return style == "segmented" or (style == "pips" and rec.barKind == "timer")
end
function Schema.EachStackOn(rec)
    return Schema.EachStack(rec) and NS.Store.Resolve(rec, "stackcolors", "scBy") == "each"
end
-- The saved colours of a bar's stacks: [i] = { r, g, b, a }, a stack never
-- picked left out. The last lists read are kept, so a repaint parses nothing.
local stackLists, stackListN = {}, 0
function Schema.StackList(s)
    s = type(s) == "string" and s or ""
    local out = stackLists[s]
    if out then return out end
    out = {}
    for i = 1, math.min(Schema.STACK_CELLS, math.floor(#s / 8)) do
        local hex = s:sub(i * 8 - 7, i * 8)
        if hex:find("^%x%x%x%x%x%x%x%x$") then
            local c = {}
            for k = 1, 4 do c[k] = tonumber(hex:sub(k * 2 - 1, k * 2), 16) / 255 end
            out[i] = c
        end
    end
    if stackListN > 40 then stackLists, stackListN = {}, 0 end
    stackLists[s], stackListN = out, stackListN + 1
    return out
end
-- the saved text of a list, holes kept; list = [i] = colour
function Schema.StackListText(list)
    local top = 0
    for i in pairs(list) do if i > top then top = i end end
    local out = {}
    for i = 1, math.min(top, Schema.STACK_CELLS) do
        local c = list[i]
        if c then
            local h = {}
            for k = 1, 4 do
                h[k] = string.format("%02x", math.floor(math.max(0, math.min(1, c[k] or 1)) * 255 + 0.5))
            end
            out[i] = table.concat(h)
        else
            out[i] = "--------"
        end
    end
    return table.concat(out)
end

-- Color each tick's rows past the first: one per number in the list.
local function EachTickDep(n)
    return { { field = "tickColorEach" }, { field = "ticksShow" }, { field = "tickMode", value = "custom" },
        { field = "tickValues", listMin = n } }
end

-- Bar glows (Bars\AD_BarGlow.lua, UI\AD_BarGlowOptions.lua) are one module
-- for every kind that draws a bar: a kind gets them with one entry here, and
-- where kinds differ it is this data, never a branch in a bar file.
--   own   = the thing of its own Track offers first: "aura" (the bar's aura)
--           or "spell" (the bar's spell); none = An aura / A spell's cooldown
--   ownOff = a behavior switch that takes the own spell away (GCD tracker mode)
--   marks = the lowest Bars.LADDER rung of the kind's own markers and texts;
--           the glow's rung sits under every one of them
--   rows  = its glows are its state rows' (Conditions > By State), so the
--           glows section and its sub-tab are not its
Schema.BAR_GLOW_KINDS = {
    cooldown = { own = "spell", ownOff = "gcdMode", marks = "overlay" },
    aura = { own = "aura", marks = "overlay" },
    -- recharge countdowns on runes and essence
    resource = { marks = "marks", rows = true },
    health = { marks = "overlay" },
    -- the off-hand's mark and label
    swing = { marks = "marks" },
    cast = { marks = "overlay" },
    enchant = { marks = "overlay" },
    range = { marks = "overlay" },
    special = { marks = "overlay" },
    cdmbar = { marks = "overlay" },
    totembar = { marks = "overlay" },
    timer = { marks = "overlay" },
    stack = { marks = "overlay" },
}
-- the glows section's kinds, read off the table above (a function, so its
-- loop's locals stay out of this file's main chunk)
function Schema.BarGlowKindSet()
    local set = {}
    for kind, d in pairs(Schema.BAR_GLOW_KINDS) do
        if not d.rows then set[kind] = true end
    end
    return set
end
Schema.BAR_GLOW_KIND_SET = Schema.BarGlowKindSet()

Schema.bar = {
    size = { push = true, fields = {
        -- Both run to 600 because a standing bar is thin and tall, and down to
        -- 1 because a one-pixel line is a legal bar (the renderers clamp their
        -- own insets, never this size).
        -- a bar in a Bar Group takes the group's size and direction instead
        width   = { d = 193, t = "int", min = 1, max = 600, label = "Bar width", showIf = function(r) return Schema.NotInBarGroup(r) end },
        height  = { d = 24, t = "int", min = 1, max = 600, label = "Bar height", showIf = function(r) return Schema.NotInBarGroup(r) end },
        -- Multiplies width and height rather than calling SetScale.
        scale   = { d = 1, t = "num", min = 0.25, max = 4, label = "Bar scale", showIf = function(r) return Schema.NotInBarGroup(r) end },
        -- on: every part between marks, slots or dividers the same width, the
        -- bar a few pixels short; off: the exact length, parts a pixel apart
        evenParts = { d = true, t = "bool", label = "Equal parts",
            desc = "Every part the same width. The bar may draw a few pixels shorter than its width.",
            showIf = function(r) return NS.Bars ~= nil and NS.Bars.CanEvenParts ~= nil and NS.Bars.CanEvenParts(r) end },
        opacity = { d = 1, t = "num", min = 0.1, max = 1, label = "Opacity" },
    } },
    fill = { push = true, inherit = true, kinds = BK_DRAWN, fields = {
        -- Health bars. Health is secret on Forever: the gradient goes through
        -- UnitHealthPercent and a colour curve, class vs reaction through
        -- SetVertexColorFromBoolean (a creature has no class colour).
        colorMode = { inherit = false, d = "fill", t = "enum", values = { "fill", "class", "reaction", "gradient" },
            labels = { fill = "Fill color", class = "Class color (reaction for creatures)",
                reaction = "Reaction color", gradient = "Health gradient" },
            kinds = BK_HP, label = "Color by" },
        -- Only used while colorMode is "fill"; every other bar kind resolves
        -- colorMode to that default.
        color       = { inherit = false, d = { 0.247, 0.788, 0.949, 1 }, t = "color", alpha = true, label = "Fill color",
            kinds = BK_TINT, dep = { field = "colorMode", value = "fill" }, showIf = Schema.DeckFillColorShows },
        gradLowColor = { d = { 1, 0.15, 0.15, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Empty health color",
            dep = { field = "colorMode", value = "gradient" } },
        gradMidColor = { d = { 1, 0.82, 0.1, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Half health color",
            dep = { field = "colorMode", value = "gradient" } },
        gradHighColor = { d = { 0.2, 0.85, 0.3, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Full health color",
            dep = { field = "colorMode", value = "gradient" } },
        -- Cast bars: channels and uninterruptible casts can have their own
        -- colour; SetVertexColorFromBoolean applies it, since whether a cast
        -- can be interrupted is secret for a target or focus in combat.
        castChannelOn = { d = false, t = "bool", kinds = BK_CAST, label = "Own color for channels" },
        castChannelColor = { d = { 0.36, 0.85, 0.46, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Channel color",
            dep = { field = "castChannelOn" } },
        castLockOn = { d = false, t = "bool", kinds = BK_CAST, label = "Own color when it can't be interrupted",
            desc = "Casts you cannot interrupt take this color. The game hides this from addons in combat, so it can only change the bar's look." },
        castLockColor = { d = { 0.62, 0.64, 0.68, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Can't be interrupted color",
            dep = { field = "castLockOn" } },
        -- The Effects tab's cards on Can't be interrupted: the card is the
        -- switch. The fill is on by default, so every bar keeps its look.
        castLockFill = { d = true, t = "bool", noDefault = true, inherit = false, kinds = BK_CAST, label = "Fill color",
            dep = { field = "castLockOn" } },
        castLockBorder = { d = false, t = "bool", kinds = BK_CAST, label = "Border color when it can't be interrupted",
            dep = { field = "castLockOn" } },
        castLockBorderColor = { d = { 0.3, 0.3, 0.5, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Can't be interrupted border color",
            dep = { { field = "castLockOn" }, { field = "castLockBorder" } } },
        -- A target's or focus's cast while your own interrupt is on cooldown
        -- (Bars\AD_CastUnit.lua); which spell that is comes from Core\AD_Interrupts.lua.
        castKickOn = { d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Own color while your interrupt is on cooldown",
            desc = "The bar takes this color while you can't interrupt the cast yet, and goes back once your interrupt is ready." },
        castKickColor = { d = { 0.55, 0.55, 0.55, 1 }, t = "color", alpha = true, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Interrupt on cooldown color", dep = { field = "castKickOn" } },
        -- A cast the game marks as important. The answer is secret, so it only
        -- ever reaches the color and alpha setters.
        castImpOn = { d = false, t = "bool", kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast, label = "Own color for important casts",
            desc = "Casts the game marks as important take this color." },
        castImpFill = { d = true, t = "bool", noDefault = true, inherit = false, kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast,
            label = "Fill color", dep = { field = "castImpOn" } },
        castImpColor = { d = { 1, 0.3, 0.3, 1 }, t = "color", alpha = true, kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast,
            label = "Important cast color", dep = { field = "castImpOn" } },
        castImpGlow = { d = false, t = "bool", kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast, label = "Glow on important casts",
            dep = { field = "castImpOn" } },
        castImpGlowType = { d = "pixel", t = "enum", values = { "pixel", "autocast" }, labels = GLOW_STYLE_LABELS,
            kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast, label = "Glow style",
            dep = { { field = "castImpOn" }, { field = "castImpGlow" } } },
        castImpGlowColor = { d = { 1, 0.2, 0.2, 1 }, t = "color", alpha = true, kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast,
            label = "Glow color", dep = { { field = "castImpOn" }, { field = "castImpGlow" } } },
        -- An empowered cast: each stage, from the start to the first divider
        -- and on to the hold, in its own color. The count is how many colors
        -- the editor lists and the edit sample shows; a cast uses its own
        -- stage count (a stage past eight wears the eighth).
        castStageColors = { d = false, t = "bool", kinds = BK_CAST, label = "Color stage segments",
            desc = "Each stage of an empowered cast fills in its own color." },
        castStageColor1 = { d = { 0.6, 0.2, 1, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 1 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 1 } },
        castStageColor2 = { d = { 0.9, 0.1, 0.6, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 2 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 2 } },
        castStageColor3 = { d = { 1, 0.3, 0.1, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 3 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 3 } },
        castStageColor4 = { d = { 1, 0.7, 0.1, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 4 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 4 } },
        castStageColor5 = { d = { 0.1, 0.9, 0.3, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 5 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 5 } },
        castStageColor6 = { d = { 0.1, 0.7, 1, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 6 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 6 } },
        castStageColor7 = { d = { 1, 1, 0.2, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 7 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 7 } },
        castStageColor8 = { d = { 0.8, 0.8, 0.8, 1 }, t = "color", alpha = true, kinds = BK_CAST, label = "Stage 8 color",
            showIf = Schema.StageColorsShow, dep = { field = "castStageCount", min = 8 } },
        castStageCount = { d = 4, t = "int", min = 1, max = 8, kinds = BK_CAST, adds = "stage color", label = "Stage colors",
            desc = "How many stage colors to list and show while editing; set it to your spell's stages.",
            showIf = Schema.StageColorsShow },
        -- the Effects tab's trigger order on this bar, top first (higher wins;
        -- Store.BarFxSeq): its arrows write it, no row of its own
        fxOrder = { d = "", t = "text", noDefault = true, inherit = false, label = "Effects order" },
        -- Cooldown stack bars draw charge slots, never the fill, so they lack
        -- orientation and reverse; aura stack bars keep them. onSet runs after
        -- the editor writes: Horizontal lays a standing bar down.
        -- A ring: the game fills a ring picture radially (StatusBar Radial mode)
        -- with the same timer; the straight bar's border, orientation,
        -- gradient, padding and texture rows go (Schema.NotRing). onSet sizes
        -- it square and centres its time (Store.SetBarShape).
        shape = { inherit = false, d = "bar", t = "enum", values = { "bar", "ring" },
            labels = { bar = "A straight bar", ring = "A ring" }, kinds = Schema.RING_KINDS, label = "Shape",
            showIf = function() return Enum ~= nil and Enum.StatusBarRenderMode ~= nil end,
            onSet = function(rec, v)
                if NS.Store and NS.Store.SetBarShape then NS.Store.SetBarShape(rec, v, true) end
            end },
        ringThick = { inherit = false, d = "medium", t = "enum",
            values = { "xthin", "thin", "slim", "narrow", "medium", "bold", "thick" },
            labels = { xthin = "Extra thin", thin = "Thin", slim = "Slim", narrow = "Narrow", medium = "Medium",
                bold = "Bold", thick = "Thick" }, kinds = Schema.RING_KINDS,
            label = "Ring thickness", dep = { field = "shape", value = "ring" } },
        ringStart = { inherit = false, d = 0, t = "int", min = 0, max = 359, kinds = Schema.RING_KINDS,
            label = "Ring starts at (degrees from the top)",
            dep = { field = "shape", value = "ring" } },
        ringDir = { inherit = false, d = "cw", t = "enum", values = { "cw", "ccw" },
            labels = { cw = "Clockwise", ccw = "Counterclockwise" }, kinds = Schema.RING_KINDS,
            label = "Ring runs", dep = { field = "shape", value = "ring" } },
        orientation = { inherit = false, d = "HORIZONTAL", t = "enum", values = { "HORIZONTAL", "VERTICAL" }, label = "Orientation",
            labels = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" },
            kindModes = { cooldown = { duration = true } },
            showIf = function(r) return Schema.NotRing(r) and Schema.NotInBarGroup(r) end,
            onSet = function(rec, v)
                if v ~= "VERTICAL" and NS.Store and NS.Store.SetBarStanding then
                    NS.Store.SetBarStanding(rec, false)
                end
            end },
        reverseFill = { d = false, t = "bool", label = "Reverse fill", kinds = BK_TINT,
            kindModes = { cooldown = { duration = true } },
            showIf = function(rec) return not Schema.CdSolid(rec) and not Schema.BarRing(rec) end },
        -- What the time does to a castbar's fill; Reverse fill turns the bar
        -- around instead.
        castFill = { d = "fill", t = "enum", values = { "fill", "drain" }, kinds = BK_CAST, label = "Fill direction",
            labels = { fill = "Casts fill, channels drain", drain = "Casts drain, channels fill" } },
        -- Cooldowns drain toward ready; swing bars fill (dk: per-kind
        -- defaults). Duration mode only: a stack fill is a count, not a timer.
        -- "solid", cooldown bars only: a still full block while on cooldown,
        -- empty when ready. Left on another kind by a push it reads as "fill".
        fillMode    = { d = "drain", dk = { swing = "fill" }, t = "enum", values = { "drain", "fill", "solid" }, kinds = BK_FILL,
            modes = { duration = true }, label = "Fill mode", labels = { solid = "Solid while on cooldown" },
            valueIf = { solid = function(r) return r.barKind == "cooldown" end } },
        -- On: the fill empties whenever nothing is running (a swing bar between
        -- swings, a cooldown bar while ready). Timer and aura bars empty on
        -- their own; stack bars show charges, so they are left out. A solid
        -- fill is always empty when ready.
        idleEmpty   = { d = false, dk = { swing = true }, t = "bool", kinds = { cooldown = true, swing = true },
            kindModes = { cooldown = { duration = true } }, label = "Empty fill when idle",
            dep = { field = "fillMode", notValue = "solid" } },
        -- Main-hand swing bars: the off-hand's swing as a second track on the
        -- same bar (Bars\AD_SwingOffhand.lua). Hidden: Tracking draws its switch,
        -- each bar's own (noDefault), so the Defaults page shows the off-hand's look.
        swingOffhand      = { d = false, t = "bool", inherit = false, hidden = true, noDefault = true, kinds = { swing = true },
            label = "Show the off-hand on this bar" },
        swingOffhandStyle = { d = "thin", t = "enum", values = { "thin", "thick", "half", "mark" },
            labels = { thin = "Thin line", thick = "Thick line", half = "Half of the bar", mark = "Moving mark" },
            kinds = { swing = true }, dep = { field = "swingOffhand" }, label = "Off-hand style" },
        swingOffhandColor = { d = { 1, 0.75, 0.3, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { field = "swingOffhand" }, label = "Off-hand color" },
        -- A label riding the off-hand's moving edge while it swings, so the
        -- off-hand reads at a glance on a shared bar.
        swingOffhandLabel = { d = false, t = "bool", kinds = { swing = true },
            dep = { field = "swingOffhand" }, label = "Label on the off-hand's edge" },
        swingOffhandLabelText = { d = "OH", t = "text", kinds = { swing = true },
            dep = { { field = "swingOffhand" }, { field = "swingOffhandLabel" } }, label = "Off-hand label text" },
        -- On a standing bar, above is its left side and below its right.
        swingOffhandLabelPos = { d = "on", t = "enum", values = { "on", "above", "below" },
            labels = { on = "On the bar", above = "Above the bar", below = "Below the bar" },
            kinds = { swing = true }, dep = { { field = "swingOffhand" }, { field = "swingOffhandLabel" } },
            label = "Off-hand label position" },
        swingOffhandLabelSize = { d = 10, t = "int", min = 6, max = 24, kinds = { swing = true },
            dep = { { field = "swingOffhand" }, { field = "swingOffhandLabel" } }, label = "Off-hand label size" },
        swingOffhandLabelColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingOffhand" }, { field = "swingOffhandLabel" } }, label = "Off-hand label color" },
        swingOffhandLabelStrata = { d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = { swing = true },
            dep = { { field = "swingOffhand" }, { field = "swingOffhandLabel" } }, label = "Off-hand label strata" },
        -- Swing bars: two halves that close in and meet as the swing lands, and
        -- ticks where a set time is left (Bars\AD_SwingClosing.lua). The
        -- off-hand track splits the fill its own way, so the two never show together.
        swingClosing = { d = false, t = "bool", kinds = { swing = true },
            dep = { field = "swingOffhand", value = false }, label = "Fill closes in from both ends" },
        -- Ranged swing bars: the last half second is Auto Shot's windup, which
        -- fills only while the player stands still (Bars\AD_SwingWindup.lua).
        -- Hidden: Tracking draws its switch beside Swing type. On by default:
        -- a ranged bar without it shows a shot that is not coming yet.
        swingWindup = { d = true, t = "bool", inherit = false, hidden = true, noDefault = true, kinds = { swing = true },
            label = "Show the Auto Shot windup" },
        swingWindupColor = { d = { 0.95, 0.79, 0.3, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { field = "swingWindup" }, label = "Windup color",
            desc = "The windup as it fills, and a faint outline of its spot while you reload." },
        swingWaitColor = { d = { 0.91, 0.34, 0.35, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { field = "swingWindup" }, label = "Waiting color",
            desc = "The bar when the reload is done but you are moving: the shot waits for you to stop." },
        -- The panel draws the tick rows under the custom ticks (Appearance >
        -- Ticks), so their words say swing and never repeat a custom tick row's.
        swingTicks = { d = false, t = "bool", kinds = { swing = true }, label = "Tick before the swing lands" },
        swingTickTime = { d = 0.5, t = "num", min = 0.1, max = 1.5, step = 0.05, fmt = "%g",
            kinds = { swing = true }, dep = { field = "swingTicks" }, label = "Time before it lands (s)" },
        swingTickColor = { d = { 1, 1, 1, 0.9 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { field = "swingTicks" }, label = "Swing tick color" },
        -- Up to three ticks: tick 1 is the pair above, so saved bars read the
        -- same; ticks 2 and 3 default to a GCD line and a seal-twist line.
        swingTickCount = { d = 1, t = "enum", values = { 1, 2, 3 }, labels = { "1 tick", "2 ticks", "3 ticks" },
            kinds = { swing = true }, dep = { field = "swingTicks" }, label = "Number of swing ticks" },
        swingTick2Time = { d = 1.5, t = "num", min = 0.1, max = 1.5, step = 0.05, fmt = "%g", kinds = { swing = true },
            dep = { { field = "swingTicks" }, { field = "swingTickCount", min = 2 } },
            label = "Swing tick 2 time before it lands (s)" },
        swingTick2Color = { d = { 0.4, 1, 0.4, 0.9 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingTicks" }, { field = "swingTickCount", min = 2 } }, label = "Swing tick 2 color" },
        swingTick3Time = { d = 0.4, t = "num", min = 0.1, max = 1.5, step = 0.05, fmt = "%g", kinds = { swing = true },
            dep = { { field = "swingTicks" }, { field = "swingTickCount", min = 3 } },
            label = "Swing tick 3 time before it lands (s)" },
        swingTick3Color = { d = { 1, 0.45, 0.9, 0.9 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingTicks" }, { field = "swingTickCount", min = 3 } }, label = "Swing tick 3 color" },
        -- Swing and timer bars: a bright line on the fill's moving edge while
        -- it runs (Bars\AD_BarSpark.lua), on each half with the closing fill.
        edgeSpark = { d = false, t = "bool", kinds = { swing = true, timer = true }, showIf = Schema.NotRing,
            kindModes = { timer = { duration = true } }, label = "Spark" },
        edgeSparkColor = { d = { 1, 1, 1, 0.9 }, t = "color", alpha = true, kinds = { swing = true, timer = true },
            kindModes = { timer = { duration = true } }, dep = { field = "edgeSpark" }, showIf = Schema.NotRing,
            label = "Spark color" },
        edgeSparkWidth = { d = 3, t = "int", min = 2, max = 16, kinds = { swing = true, timer = true },
            kindModes = { timer = { duration = true } }, dep = { field = "edgeSpark" }, showIf = Schema.NotRing,
            label = "Spark width" },
        -- Main-hand swing bars: each next-swing ability marked where it comes off
        -- cooldown (Bars\AD_SwingAbilities.lua). The spell IDs live on the driver
        -- (rec.driver.swingAbilIDs), so the editor draws that row itself.
        swingAbilities = { d = false, t = "bool", kinds = { swing = true }, label = "Show next-swing abilities" },
        -- Which markers show (all of them unless switched off) and what each
        -- looks like; a colour's opacity reaches its tick, icon and count.
        swingAbilCD = { d = true, t = "bool", kinds = { swing = true }, dep = { field = "swingAbilities" },
            label = "Cooldown markers",
            desc = "Where an ability comes off cooldown: this swing, or a later one marked +1, +2." },
        swingAbilBadge = { d = true, t = "bool", kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilCD" } }, label = "Swing count (+1, +2)",
            desc = "The number beside a marker that comes back in a later swing." },
        swingAbilFar = { d = true, t = "bool", kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilCD" } }, label = "Further out marker",
            desc = "At the end of the swing while an ability comes back later than the swings you look ahead." },
        swingAbilReady = { d = true, t = "bool", kinds = { swing = true }, dep = { field = "swingAbilities" },
            label = "Ready marker", desc = "Once an ability is off cooldown." },
        swingAbilQueued = { d = true, t = "bool", kinds = { swing = true }, dep = { field = "swingAbilities" },
            label = "Queued marker", desc = "While an ability waits to go off with your next swing." },
        swingAbilPlace = { d = "stay", t = "enum", values = { "stay", "jump", "follow" },
            labels = { stay = "Stays where it came back", jump = "Jumps to where the swing lands",
                follow = "Queued rides the swing" },
            kinds = { swing = true }, dep = { field = "swingAbilities" }, label = "Ready and queued place" },
        -- The swing a queued marker rides; asked only with the off-hand track on.
        swingAbilFollow = { d = "mh", t = "enum", values = { "mh", "oh", "first" },
            labels = { mh = "Main hand", oh = "Off hand", first = "Whichever lands first" },
            kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilPlace", value = "follow" },
                { field = "swingOffhand" } },
            label = "Queued rides" },
        swingAbilAhead = { d = 4, t = "enum", values = { 1, 2, 3, 4, 5, 6 },
            labels = { "1 swing", "2 swings", "3 swings", "4 swings", "5 swings", "6 swings" },
            kinds = { swing = true }, dep = { { field = "swingAbilities" }, { field = "swingAbilCD" } },
            label = "Swings to look ahead" },
        swingAbilIconSize = { d = 25, t = "int", min = 8, max = 48, kinds = { swing = true },
            dep = { field = "swingAbilities" }, label = "Ability icon size" },
        swingAbilTint = { d = "state", t = "enum", values = { "state", "own" },
            labels = { state = "Marker color", own = "Spell's own colors" },
            kinds = { swing = true }, dep = { field = "swingAbilities" }, label = "Icon color",
            desc = "Marker color tints the icon. Spell's own colors keeps the real icon, with the marker color as its outline." },
        swingAbilColorNow = { d = { 1, 0.82, 0.2, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilCD" } }, label = "This swing color" },
        swingAbilColorLater = { d = { 1, 0.55, 0.15, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilCD" } }, label = "Later swings color" },
        swingAbilColorFar = { d = { 0.9, 0.25, 0.25, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilCD" }, { field = "swingAbilFar" } },
            label = "Further out color" },
        swingAbilColorReady = { d = { 0.3, 0.95, 0.35, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilReady" } }, label = "Ready color" },
        swingAbilColorQueued = { d = { 0.247, 0.788, 0.949, 1 }, t = "color", alpha = true, kinds = { swing = true },
            dep = { { field = "swingAbilities" }, { field = "swingAbilQueued" } }, label = "Queued color" },
        -- Stack bars use this for the slot recharge animation too. A solid
        -- cooldown fill never moves, so it has nothing to smooth.
        smoothing   = { d = true, t = "bool", kinds = BK_SMOOTH, label = "Smooth fill",
            showIf = function(rec) return not Schema.CdSolid(rec) end },
        useGradient = { d = true, t = "bool", label = "Gradient fill", showIf = Schema.NotRing },
        -- VERTICAL fades toward the bottom, HORIZONTAL toward the far end.
        gradientDir = { d = "VERTICAL", t = "enum", values = { "VERTICAL", "HORIZONTAL" },
            label = "Gradient direction", dep = { field = "useGradient" }, showIf = Schema.NotRing },
        gradientColor = { d = { 0, 0, 0, 0.45 }, t = "color", alpha = true, label = "Gradient end color",
            dep = { field = "useGradient" }, showIf = Schema.NotRing },
        fillInset   = { d = 0, t = "int", min = 0, max = 12, label = "Fill padding",
            showIf = function(r) return Schema.NotRing(r) and not Schema.EachSegment(r) end },
        -- A built-in key, or a LibSharedMedia key when an LSM addon is loaded
        -- (never bundled). Hidden: the bar editor draws its own dropdown.
        texture = { d = "", t = "text", hidden = true, media = "statusbar", label = "Bar texture" },
        rotateTexture = { d = false, t = "bool", label = "Rotate texture", showIf = Schema.NotRing },
    } },
    -- One section, two editor blocks: Background and Border.
    look = { push = true, inherit = true, kinds = BK_DRAWN, fields = {
        bgShow          = { d = true, t = "bool", label = "Background" },
        -- "" = the fill's own texture, dimmed; else a built-in or
        -- LibSharedMedia texture. Hidden: the editor draws its own dropdown.
        bgTexture       = { d = "", t = "text", hidden = true, media = "statusbar", label = "Background texture" },
        -- Light, so the black ticks and dividers stay visible against it.
        bgColor         = { d = { 0.40, 0.42, 0.46, 0.90 }, t = "color", label = "Background color", dep = { field = "bgShow" } },
        -- The background's only opacity; the colour's alpha is ignored (the
        -- picker cannot show it). 0.9 keeps the look bars had when the colour
        -- above carried it.
        bgAlpha         = { d = 0.9, t = "num", min = 0, max = 1, label = "Background opacity", dep = { field = "bgShow" } },
        -- A ring's border is a ring edge on both its sides (always flat).
        borderEnabled   = { d = true, t = "bool", label = "Border" },
        -- "" = flat pixel strips, else a Blizzard or LSM backdrop edge at the
        -- thickness. Hidden: the editor draws its own dropdown.
        borderStyle     = { d = "", t = "text", hidden = true, media = "border", label = "Border style" },
        -- Black, 5 px: bars read as solid objects rather than tinted panels.
        borderColor     = { d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Border color", dep = { field = "borderEnabled" } },
        borderThickness = { d = 5, t = "int", min = 1, max = 20, label = "Border thickness", dep = { field = "borderEnabled" } },
        useClassColorBorder = { d = false, t = "bool", label = "Class color border", dep = { field = "borderEnabled" } },
    } },
    -- Charge slots on cooldown stack bars, dividers on legacy power-stack bars
    -- (no barMode, so the stack-mode gate passes them). Resource and aura stack
    -- bars use Ticks in "Every point" mode instead.
    -- A custom bar's stacks: one bar, or cells - a row of pips, a row of icons,
    -- or the bar split into segments (Bars\AD_Bars.lua LayoutPips draws them all,
    -- the resource pips' renderer). Sizes in pixel units, as the pips'.
    -- An aura stack bar: one bar or segments, each segment its own fill the game
    -- lights from its stack window (Bars.AuraSegmented), never a count read.
    stacklook = { push = true, inherit = true, kinds = { timer = true, aura = true }, modes = { stack = true }, fields = {
        -- Banded (aura bars): one bar, each stack's stretch keeps its stack colour.
        -- Bar on an aura bar stores scPosition false, so an inherited "keep" never wins.
        style = { inherit = false, d = "bar", t = "enum", values = { "bar", "banded", "pips", "icons", "segmented" },
            labels = { bar = "Bar", banded = "Banded bar", pips = "Pips (one per stack)", icons = "Icons (one per stack)",
                segmented = "Segmented bar" }, label = "Style",
            onSet = function(rec, v)
                if rec.barKind == "aura" and v == "bar" then NS.Store.SetOverride(rec, "stackcolors", "scPosition", false) end
            end },
        cellShape = { d = "square", t = "enum", values = { "square", "circle", "diamond" }, label = "Shape",
            dep = { field = "style", anyOf = { pips = true, icons = true } } },
        cellWidth = { d = 28, t = "int", min = 4, max = 128, label = "Cell width",
            dep = { field = "style", anyOf = { pips = true, icons = true } } },
        cellHeight = { d = 28, t = "int", min = 4, max = 128, label = "Cell height",
            dep = { field = "style", anyOf = { pips = true, icons = true } } },
        cellSpacing = { d = 4, t = "int", min = 0, max = 20, label = "Cell spacing",
            dep = { field = "style", anyOf = { pips = true, icons = true } } },
        -- the fill colour showing faintly through an unlit pip, as the pips'
        cellEmptyTint = { d = 0, t = "num", min = 0, max = 1, label = "Empty pip tint",
            dep = { field = "style", value = "pips" } },
        -- "" = the bar's icon (Icon block's override, else its art spell)
        iconArt = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Icon picture",
            dep = { field = "style", value = "icons" } },
        iconDim = { d = 0.25, t = "num", min = 0, max = 1, label = "Unlit icon opacity",
            dep = { field = "style", value = "icons" } },
        iconColorUnlit = { d = false, t = "bool", label = "Unlit icons in color",
            desc = "Off: an icon not yet reached is greyed out.", dep = { field = "style", value = "icons" } },
        segGap = { d = 2, t = "int", min = -20, max = 20, label = "Gap between segments",
            desc = "Below 0 the segments overlap, each one over the one before.",
            dep = { field = "style", value = "segmented" } },
        -- Half the stacks across the bar, the second half filling again over the
        -- first in its own colour, as a resource bar's fold.
        foldOn = { d = false, t = "bool", label = "Fold in half",
            desc = "The bar shows half the stacks; past the middle it fills again in the second half color.",
            showIf = function(rec) return Schema.StackFoldable(rec) end },
        foldColor = { d = { 1, 0.5, 0, 1 }, t = "color", alpha = true, label = "Second half color",
            dep = { field = "foldOn" }, showIf = function(rec) return Schema.StackFoldable(rec) end },
        -- each: every segment is a small bar of its own, the gaps see-through.
        -- whole: one background and one border, the segments side by side inside.
        segFrame = { d = "each", t = "enum", values = { "each", "whole" },
            labels = { each = "Around each segment", whole = "Around the whole bar" }, label = "Border and background",
            showIf = function(rec) return not Schema.SegOverlap(rec) end,
            dep = { field = "style", value = "segmented" } },
    } },
    segments = { push = true, inherit = true, kinds = { cooldown = true, stack = true }, modes = { stack = true }, fields = {
        segmentsShow = { inherit = false, d = true, t = "bool", label = "Segments" },
        -- 0 = from the driver (maxCharges or UnitPowerMax).
        segmentCount = { inherit = false, d = 0, t = "int", min = 0, max = 20, label = "Segment count (0 = auto)", dep = { field = "segmentsShow" } },
        -- Charge-slot bars use gaps, so only power-stack bars draw dividers.
        dividerColor = { d = { 0.039, 0.067, 0.125, 1 }, t = "color", alpha = true, kinds = { stack = true },
            label = "Divider color", dep = { field = "segmentsShow" } },
        -- Physical pixels: the gap between charge slots, or a power-stack bar's
        -- divider width (dk: 2 there, the width its dividers draw by default).
        -- Under 0 two charges share their border.
        segmentSpacing = { d = 1, dk = { stack = 2 }, t = "int", min = -10, max = 10, minFn = Schema.SpacingMinFn, label = "Segment spacing", dep = { field = "segmentsShow" } },
        -- Keyed off the ready state, which is not secret; never a count read.
        fullColorEnabled = { d = false, t = "bool", kinds = BK_CD, label = "Full charges color" },
        fullColor = { d = { 0.482, 0.847, 0.561, 1 }, t = "color", alpha = true, kinds = BK_CD, label = "Full charges color value", dep = { field = "fullColorEnabled" } },
        -- Recharge overlay tint; off uses the fill color.
        rechargeColorEnabled = { d = false, t = "bool", kinds = BK_CD, label = "Recharge color" },
        rechargeColor = { d = { 0.247, 0.788, 0.949, 0.55 }, t = "color", alpha = true, kinds = BK_CD, label = "Recharge color value", dep = { field = "rechargeColorEnabled" } },
        -- Each charge its own colour, eight hex digits a charge (Schema.StackList);
        -- the two colours above still win where they are on.
        chargeColorsOn = { noDefault = true, inherit = false, d = false, t = "bool", kinds = BK_CD, label = "Color for each charge" },
        chargeColors = { hidden = true, noDefault = true, inherit = false, d = "", t = "text", maxLen = 160, kinds = BK_CD,
            label = "Color of each charge" },
        -- drawn inside each charge, over its fill
        chargeBorderOn = { d = false, t = "bool", kinds = BK_CD, label = "Border around each charge",
            desc = "Take Segment spacing below 0 and neighbors share one line." },
        chargeBorderColor = { d = { 0, 0, 0, 1 }, t = "color", alpha = true, kinds = BK_CD, label = "Charge border color",
            dep = { field = "chargeBorderOn" } },
        chargeBorderThickness = { d = 1, t = "int", min = 1, max = 10, kinds = BK_CD, label = "Charge border thickness",
            dep = { field = "chargeBorderOn" } },
    } },
    -- Resource bars (mana, rage, energy...), run by Bars\AD_Bars.lua. They have
    -- no barMode: neither a duration fill nor a stack.
    resource = { push = true, inherit = true, kinds = { resource = true }, fields = {
        usePowerColor = { d = true, t = "bool", label = "Use power color" },
        -- Pips: up to 20 cells, each a mini-bar in the bar's Background, Border
        -- and Fill texture. Each lights with no compares: its own StatusBar, range
        -- (i-0.5, i), is fed the possibly secret value and fills once the point is
        -- reached.
        style = { inherit = false, d = "bar", t = "enum", values = { "bar", "pips" }, label = "Style",
            labels = { bar = "Bar", pips = "Pips (one per point)" } },
        -- On a ring each point is an arc of it: no shape, width or height.
        pipShape = { d = "square", t = "enum", values = { "square", "circle", "diamond" }, label = "Pip shape",
            showIf = Schema.NotRing, dep = { field = "style", value = "pips" } },
        -- Each pip is pipWidth x pipHeight pixel units and the bar frame fits
        -- the row; Bar Size's scale and opacity still apply.
        pipWidth = { d = 28, t = "int", min = 4, max = 128, label = "Pip width", showIf = Schema.NotRing,
            dep = { field = "style", value = "pips" } },
        pipHeight = { d = 28, t = "int", min = 4, max = 128, label = "Pip height", showIf = Schema.NotRing,
            dep = { field = "style", value = "pips" } },
        -- Gap between cells, in pixel units; 0 = touching.
        pipSpacing = { d = 4, t = "int", min = 0, max = 20, label = "Pip spacing",
            dep = { field = "style", value = "pips" } },
        -- A lit point's colour when the power colour is off (the bar style uses
        -- fill.color). Stack Colors bands override it per position.
        pointColor = { d = { 0.247, 0.788, 0.949, 1 }, t = "color", alpha = true, label = "Point color",
            dep = { { field = "style", value = "pips" }, { field = "usePowerColor", value = false } } },
        -- The point colour showing faintly through an empty cell; 0, the
        -- default, leaves the Background colour reading as itself.
        pipEmptyTint = { d = 0, t = "num", min = 0, max = 1, label = "Empty pip tint",
            dep = { field = "style", value = "pips" } },
        -- Runes: Blizzard's order (ready first, then the soonest back) or rune
        -- i in cell i.
        runeOrder = { d = "ready", t = "enum", values = { "ready", "fixed" },
            labels = { ready = "Ready runes first", fixed = "Rune 1 to 6" }, label = "Rune order",
            showIf = function(rec) return Schema.ResPower(rec) == 5 end },
        -- A recharging rune or the essence point that is filling, in either
        -- style: how it fills, which way, and its colour (off = the point's
        -- own colour at half brightness).
        rechargeFill = { d = "up", t = "enum", values = { "up", "down" },
            labels = { up = "Fills up", down = "Empties" }, label = "Recharge fill",
            showIf = function(rec) return Schema.Recharges(rec) end },
        rechargeDir = { d = "bar", t = "enum", values = { "bar", "right", "left", "up", "down" },
            labels = { bar = "With the bar", right = "Left to right", left = "Right to left",
                up = "Bottom to top", down = "Top to bottom" }, label = "Recharge direction",
            showIf = function(rec) return Schema.Recharges(rec) and Schema.NotRing(rec) end },
        rechargeColorEnabled = { d = false, t = "bool", label = "Recharge color",
            desc = "Off: a recharging point is its own color at half brightness.",
            showIf = function(rec) return Schema.Recharges(rec) end },
        rechargeColor = { d = { 0.4, 0.4, 0.4, 1 }, t = "color", alpha = true, label = "Recharge color value",
            dep = { field = "rechargeColorEnabled" },
            showIf = function(rec) return Schema.Recharges(rec) end },
        -- Rogue charged combo points: lit in this colour, and at half
        -- brightness while not yet reached.
        chargedShow = { d = false, t = "bool", label = "Charged points",
            showIf = function(rec) return Schema.ResPower(rec) == 4 and NS.IsForever ~= true end },
        chargedColor = { d = { 0.169, 0.733, 0.992, 1 }, t = "color", alpha = true, label = "Charged color",
            dep = { field = "chargedShow" },
            showIf = function(rec) return Schema.ResPower(rec) == 4 and NS.IsForever ~= true end },
        -- Half the points (or half the power), the second half lit over the
        -- first in its own colour (Maelstrom Weapon's 5 + 5, 100 energy as 50 + 50).
        foldOn = { d = false, t = "bool", label = "Fold in half",
            desc = "The bar shows half the power; past the middle it fills again in the second half color.",
            showIf = function(rec) return Schema.Foldable(rec) end },
        foldColor = { d = { 1, 0.5, 0, 1 }, t = "color", alpha = true, label = "Second half color",
            dep = { field = "foldOn" }, showIf = function(rec) return Schema.Foldable(rec) end },
        -- Blizzard's own class bar under the player frame, faded out while
        -- this bar is loaded.
        hideBlizzard = { inherit = false, d = false, t = "bool", label = "Hide Blizzard's class bar",
            desc = "Fades out the game's own bar for this resource while this bar is loaded.",
            showIf = function(rec) return Schema.HasBlizzardBar(rec) end },
    } },
    -- Side icon. On a cast bar it shows the spell being cast, on a deck bar its
    -- tracker's art.
    icon = { push = true, inherit = true, kinds = { cooldown = true, aura = true, cast = true, enchant = true, timer = true,
        special = true, cdmbar = true, totembar = true }, fields = {
        iconShow = { d = false, t = "bool", label = "Icon" },
        -- Off: the icon keeps its own size; on: it follows the bar's thickness.
        iconFollowBar = { d = false, t = "bool", label = "Match the bar's size", dep = { field = "iconShow" } },
        iconSize = { d = 24, t = "int", min = 8, max = 128, label = "Icon size",
            dep = { { field = "iconShow" }, { field = "iconFollowBar", value = false } } },
        iconSide = { d = "LEFT", t = "enum", values = { "LEFT", "RIGHT", "TOP", "BOTTOM" }, label = "Icon side", dep = { field = "iconShow" } },
        iconSpacing = { d = 2, t = "int", min = -20, max = 40, label = "Icon spacing", dep = { field = "iconShow" } },
        iconOffsetX = { d = 0, t = "int", min = -100, max = 100, label = "Icon offset X", dep = { field = "iconShow" } },
        iconOffsetY = { d = 0, t = "int", min = -100, max = 100, label = "Icon offset Y", dep = { field = "iconShow" } },
        iconBorderEnabled = { d = true, t = "bool", label = "Icon border", dep = { field = "iconShow" } },
        iconBorderColor = { d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Icon border color",
            dep = { { field = "iconShow" }, { field = "iconBorderEnabled" } } },
        iconBorderThickness = { d = 1, t = "int", min = 1, max = 10, label = "Icon border thickness",
            dep = { { field = "iconShow" }, { field = "iconBorderEnabled" } } },
        -- Not on cast bars: their icon is whatever is being cast.
        iconOverride = { noDefault = true, inherit = false, d = 0, t = "id", kinds = { cooldown = true, aura = true, timer = true, special = true },
            label = "Icon override (spell/texture ID)", dep = { field = "iconShow" } },
        -- Cast bars: a shield on the icon (or the bar's start without one) for
        -- casts that cannot be interrupted. The flag is secret for a target in
        -- combat, so it goes through SetAlphaFromBoolean.
        iconShield = { d = false, t = "bool", kinds = BK_CAST, label = "Shield on casts that can't be interrupted" },
        iconShieldSize = { d = 0, t = "int", min = 0, max = 96, kinds = BK_CAST,
            label = "Shield size (0 = automatic)", dep = { field = "iconShield" } },
        -- A target's or focus's raid marker beside its castbar (Bars\AD_CastUnit.lua).
        markerShow = { d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Raid marker",
            desc = "The caster's raid marker beside the bar while it casts." },
        markerSize = { d = 32, t = "int", min = 8, max = 96, kinds = BK_CAST, showIf = Schema.OtherCast, label = "Marker size",
            dep = { field = "markerShow" } },
        markerSide = { d = "LEFT", t = "enum", values = { "LEFT", "RIGHT", "TOP", "BOTTOM", "CENTER" }, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Marker side", dep = { field = "markerShow" } },
        markerOffsetX = { d = 0, t = "int", min = -200, max = 200, kinds = BK_CAST, showIf = Schema.OtherCast, label = "Marker offset X",
            dep = { field = "markerShow" } },
        markerOffsetY = { d = 0, t = "int", min = -200, max = 200, kinds = BK_CAST, showIf = Schema.OtherCast, label = "Marker offset Y",
            dep = { field = "markerShow" } },
        -- Cast bars: between casts the empty icon box wears the bar's own
        -- background, so the idle bar and its box read as one block.
        iconIdleBg = { d = false, t = "bool", kinds = BK_CAST, label = "Idle icon shows the bar's background",
            desc = "Between casts the icon box takes the bar's background instead of staying empty. Seen when Hidden opacity is above 0.",
            dep = { field = "iconShow" } },
    } },
    -- Each text is a flat-prefixed run (dur, stk, res, hp, name, ready) so the
    -- generic rows cluster them. Changing an anchor zeroes that text's offsets.
    text = { push = true, inherit = true, kinds = BK_DRAWN, fields = {
        -- One font per bar: a built-in or LibSharedMedia font; "" = the game's
        -- default. Hidden: the bar editor draws its own dropdown.
        font = { d = "", t = "text", hidden = true, font = true, label = "Font" },
        durShow = { d = true, t = "bool", kinds = BK_DURC, label = "Duration text", short = "Show" },
        -- "global" follows Settings > Timers.
        durRounding = { d = "global", t = "enum", values = { "global", "up", "down" },
            labels = { global = "Same as Settings", up = "Round up", down = "Round down" },
            kinds = BK_DUR, label = "Round timer numbers", dep = { field = "durShow" } },
        durSize = { d = 12, t = "int", min = 6, max = 32, kinds = BK_DURC, label = "Duration text size", short = "Size" },
        durAnchor = { d = "RIGHT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_DURC, label = "Duration anchor", short = "Anchor" },
        durOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_DURC, label = "Duration offset X", short = "Offset X" },
        durOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_DURC, label = "Duration offset Y", short = "Offset Y" },
        -- the anchor is then a spot on the charge that refills, not on the bar
        durOnCharge = { d = false, t = "bool", kinds = BK_CD, modes = { stack = true }, label = "Duration text on the refilling charge",
            short = "On the refilling charge", dep = { field = "durPinTo", value = "own" } },
        durPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_DURC, label = "Duration text pinned to", short = "Pinned to" },
        durPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_DURC, label = "Duration text pin target", short = "Pin target" },
        durColor = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_DURC, label = "Duration color", short = "Color" },
        -- Decimals: cooldown bars render C-side from the real remaining time
        -- (the shared CooldownFormatter); timer and swing bars use plain math.
        durDecimalsEnabled = { d = false, t = "bool", kinds = BK_DURC, label = "Duration decimals", short = "Decimals",
            dep = { field = "durShow" } },
        castTime = { d = "left", t = "enum", values = { "left", "spent", "total" }, kinds = BK_CAST, label = "Time shows",
            labels = { left = "Time left", spent = "Time spent", total = "Spent of total" }, dep = { field = "durShow" } },
        durDecimalThreshold = { d = 10, t = "int", min = 2, max = 60, kinds = BK_DUR, label = "Decimals below (s)",
            dep = { { field = "durShow" }, { field = "durDecimalsEnabled" } } },
        -- The icons' durationAbbrev for bars: cooldown and aura bars through
        -- the shared formatter, timer and swing bars through FormatCountdown.
        durAbbrev = { d = 600, t = "enum", values = ABBREV_VALUES, labels = ABBREV_LABELS, kinds = BK_DUR,
            label = "Minutes and seconds (1:30)", dep = { field = "durShow" } },
        stkShow = { d = true, t = "bool", kinds = BK_CST, label = "Stack text", short = "Show" },
        stkSize = { d = 12, t = "int", min = 6, max = 32, kinds = BK_CST, label = "Stack text size", short = "Size" },
        stkAnchor = { d = "LEFT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_CST, label = "Stack anchor", short = "Anchor" },
        stkOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CST, label = "Stack offset X", short = "Offset X" },
        stkOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CST, label = "Stack offset Y", short = "Offset Y" },
        stkPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_CST, label = "Stack text pinned to", short = "Pinned to" },
        stkPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_CST, label = "Stack text pin target", short = "Pin target" },
        stkColor = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_CST, label = "Stack color", short = "Color" },
        -- a charge bar only: no other stack text has a spell to ask
        stkUnusable = { d = false, t = "bool", kinds = BK_CD, label = "Stack color while unusable", short = "Color while unusable",
            desc = "A color of its own while the spell can't be used, for example with too little power.", dep = { field = "stkShow" } },
        stkUnusableColor = { d = { 1, 0.4, 0.4, 1 }, t = "color", alpha = true, kinds = BK_CD, label = "Unusable color",
            dep = { { field = "stkShow" }, { field = "stkUnusable" } } },
        stkHideAtZero = { d = true, t = "bool", kinds = BK_STKZ, label = "Stack hides at zero", short = "Hides at zero" },
        -- The "/max" suffix, built by the stack-mode slot pass. maxCharges is
        -- not secret; the count is never read.
        stkShowMax = { d = false, t = "bool", kinds = BK_CD, label = "Stack shows max", short = "Shows max",
            kindModes = { cooldown = { stack = true } } },
        -- Resource bars: the power value; resFormat picks what it shows.
        resShow = { d = true, t = "bool", kinds = BK_RES, label = "Resource text", short = "Show" },
        resSize = { d = 12, t = "int", min = 6, max = 32, kinds = BK_RES, label = "Resource text size", short = "Size" },
        resOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_RES, label = "Resource outline", short = "Outline" },
        resColor = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Resource color", short = "Color" },
        resAnchor = { d = "CENTER", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_RES, label = "Resource anchor", short = "Anchor" },
        resOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Resource offset X", short = "Offset X" },
        resOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Resource offset Y", short = "Offset Y" },
        resPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_RES, label = "Resource text pinned to", short = "Pinned to" },
        resPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_RES, label = "Resource text pin target", short = "Pin target" },
        -- What text 1 says. abbreviated takes secrets; percent runs a 0..100
        -- curve and a rule formatter; valuemax formats the value against the
        -- plain max. All of it works in combat.
        resFormat = { d = "value", t = "enum", values = READOUT_VALUES, labels = READOUT_LABELS,
            kinds = BK_RES, label = "Resource text shows", short = "Shows", dep = { field = "resShow" } },
        -- What the cast under way takes or adds, beside text 1's value: that change is plain
        -- while the value may not be, so the two are joined and never added up.
        resChange = { d = false, t = "bool", kinds = BK_RES, label = "Show the change while casting",
            desc = "3 (-2) for a cost, 3 (+1) for what a cast will add. Gains are learned from your own casts.", dep = { field = "resShow" } },
        resCostColor = { d = { 1, 0.3, 0.3, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Text color for a cost", short = "Cost color",
            dep = { { field = "resShow" }, { field = "resChange" } } },
        resGainColor = { d = { 0.3, 1, 0.3, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Text color for a gain", short = "Gain color",
            dep = { { field = "resShow" }, { field = "resChange" } } },
        -- Texts 2 and 3 have their own format, size, colour and place; outline
        -- and shadow come from text 1.
        resCount = { inherit = false, d = 1, t = "int", min = 1, max = 3, kinds = BK_RES, adds = "resource text",
            label = "Number of resource texts", dep = { field = "resShow" } },
        res2Format = { d = "percent", t = "enum", values = READOUT_VALUES, labels = READOUT_LABELS,
            kinds = BK_RES, label = "Text 2 shows", short = "Shows", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res2Size = { d = 12, t = "int", min = 6, max = 32, kinds = BK_RES, label = "Text 2 size", short = "Size", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res2Color = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Text 2 color", short = "Color", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res2Anchor = { d = "RIGHT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            kinds = BK_RES, label = "Text 2 anchor", short = "Anchor", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res2OffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Text 2 offset X", short = "Offset X", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res2OffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Text 2 offset Y", short = "Offset Y", dep = { { field = "resShow" }, { field = "resCount", min = 2 } } },
        res3Format = { d = "valuemax", t = "enum", values = READOUT_VALUES, labels = READOUT_LABELS,
            kinds = BK_RES, label = "Text 3 shows", short = "Shows", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        res3Size = { d = 12, t = "int", min = 6, max = 32, kinds = BK_RES, label = "Text 3 size", short = "Size", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        res3Color = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Text 3 color", short = "Color", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        res3Anchor = { d = "LEFT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            kinds = BK_RES, label = "Text 3 anchor", short = "Anchor", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        res3OffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Text 3 offset X", short = "Offset X", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        res3OffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Text 3 offset Y", short = "Offset Y", dep = { { field = "resShow" }, { field = "resCount", min = 3 } } },
        -- Destruction reads its shards in tenths (3.4); this keeps whole shards.
        resWholeShards = { d = false, t = "bool", kinds = BK_RES, label = "Whole shards only",
            showIf = function(rec) return Schema.ResPower(rec) == 7 end },
        -- Runes and essence: each recharging point counts down on its own cell
        -- (pips) or its stretch of the bar, rendered C-side from the same timer
        -- that fills it.
        rcShow = { d = false, t = "bool", kinds = BK_RES, label = "Recharge text", short = "Show",
            showIf = function(rec) return Schema.Recharges(rec) end },
        rcSize = { d = 12, t = "int", min = 6, max = 32, kinds = BK_RES, label = "Recharge text size", short = "Size",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_RES,
            label = "Recharge outline", short = "Outline", dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcShadow = { adv = "text", d = false, t = "bool", kinds = BK_RES, label = "Recharge shadow", short = "Shadow",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = BK_RES, label = "Recharge text color", short = "Color",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcAnchor = { d = "CENTER", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_RES,
            label = "Recharge text anchor", short = "Anchor", dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Recharge offset X", short = "Offset X",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_RES, label = "Recharge offset Y", short = "Offset Y",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = BK_RES, label = "Recharge strata", short = "Strata",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcDecimalsEnabled = { d = false, t = "bool", kinds = BK_RES, label = "Recharge decimals", short = "Decimals",
            dep = { field = "rcShow" }, showIf = function(rec) return Schema.Recharges(rec) end },
        rcDecimalThreshold = { d = 3, t = "int", min = 2, max = 60, kinds = BK_RES, label = "Decimals below (s)",
            dep = { { field = "rcShow" }, { field = "rcDecimalsEnabled" } },
            showIf = function(rec) return Schema.Recharges(rec) end },
        -- Health bars. Health is secret: only SetText, SetFormattedText and
        -- AbbreviateNumbers handle it, never Lua maths.
        hpShow = { d = true, t = "bool", kinds = BK_HP, label = "Health text", short = "Show" },
        hpFormat = { d = "value", t = "enum",
            values = { "value", "abbreviated", "valuemax", "percent", "pctnum", "none" },
            labels = { value = "Value", abbreviated = "Short value (5.2k)", valuemax = "Value / max",
                percent = "Percent", pctnum = "Percent, no sign", none = "Nothing" },
            kinds = BK_HP, label = "Health text shows", short = "Shows", dep = { field = "hpShow" } },
        hpSize = { d = 12, t = "int", min = 6, max = 32, kinds = BK_HP, label = "Health text size", short = "Size" },
        hpOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_HP, label = "Health outline", short = "Outline" },
        hpColor = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Health text color", short = "Color" },
        hpAnchor = { d = "RIGHT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_HP, label = "Health anchor", short = "Anchor" },
        hpOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Health offset X", short = "Offset X" },
        hpOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Health offset Y", short = "Offset Y" },
        hpPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_HP, label = "Health text pinned to", short = "Pinned to" },
        hpPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_HP, label = "Health text pin target", short = "Pin target" },
        hpShadow = { adv = "text", d = false, t = "bool", kinds = BK_HP, label = "Health shadow", short = "Shadow" },
        -- Texts 2 and 3, as on resource bars.
        hpCount = { inherit = false, d = 1, t = "int", min = 1, max = 3, kinds = BK_HP, adds = "health text",
            label = "Number of health texts", dep = { field = "hpShow" } },
        hp2Format = { d = "percent", t = "enum", values = READOUT_VALUES, labels = READOUT_LABELS,
            kinds = BK_HP, label = "Text 2 shows", short = "Shows", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp2Size = { d = 12, t = "int", min = 6, max = 32, kinds = BK_HP, label = "Text 2 size", short = "Size", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp2Color = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Text 2 color", short = "Color", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp2Anchor = { d = "LEFT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            kinds = BK_HP, label = "Text 2 anchor", short = "Anchor", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp2OffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Text 2 offset X", short = "Offset X", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp2OffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Text 2 offset Y", short = "Offset Y", dep = { { field = "hpShow" }, { field = "hpCount", min = 2 } } },
        hp3Format = { d = "valuemax", t = "enum", values = READOUT_VALUES, labels = READOUT_LABELS,
            kinds = BK_HP, label = "Text 3 shows", short = "Shows", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        hp3Size = { d = 12, t = "int", min = 6, max = 32, kinds = BK_HP, label = "Text 3 size", short = "Size", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        hp3Color = { d = { 0.95, 0.97, 1, 1 }, t = "color", alpha = true, kinds = BK_HP, label = "Text 3 color", short = "Color", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        hp3Anchor = { d = "CENTER", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            kinds = BK_HP, label = "Text 3 anchor", short = "Anchor", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        hp3OffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Text 3 offset X", short = "Offset X", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        hp3OffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_HP, label = "Text 3 offset Y", short = "Offset Y", dep = { { field = "hpShow" }, { field = "hpCount", min = 3 } } },
        nameShow = { d = false, t = "bool", label = "Name text", short = "Show" },
        -- Health bars: the unit's live name (secret in instances; SetText takes
        -- it as is) or the bar's own name.
        nameSource = { inherit = false, d = "unit", t = "enum", values = { "unit", "bar" },
            labels = { unit = "The unit's name", bar = "This bar's name" },
            kinds = BK_HP, label = "Name text shows", short = "Shows", dep = { field = "nameShow" } },
        -- Any text in place of the name, on every bar kind; empty = the default
        -- name. Per bar: the editor keeps it out of the Name block's copy and
        -- save list. hintFn fills the empty field; desc is the tooltip.
        nameText = { noDefault = true, inherit = false, d = "", t = "text", label = "Custom name text", dep = { field = "nameShow" },
            desc = "Any text you like in place of the name. Leave it empty to show the default name.",
            hintFn = function(rec)
                if rec.barKind == "health" and ((NS.Store and NS.Store.Resolve(rec, "text", "nameSource")) or "unit") == "unit" then
                    return "the unit's name"
                end
                if rec.barKind == "cast" then return "the spell's name" end
                if rec.barKind == "range" then return "the band's name" end
                -- the bar's own name, as the player typed it
                return rec.name or "", true
            end },
        -- The game cuts a longer name, one it keeps secret too.
        nameWidth = { d = 0, t = "int", min = 0, max = 600, kinds = BK_CAST, label = "Name width (0 = no limit)",
            dep = { field = "nameShow" }, desc = "A longer name is cut off with dots." },
        nameSize = { d = 11, t = "int", min = 6, max = 32, label = "Name text size", short = "Size" },
        -- Above the bar at its left end, so it never collides with the stack
        -- text on the bar's left edge.
        nameAnchor = { d = "OUTERTOPLEFT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, label = "Name anchor", short = "Anchor" },
        nameOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, label = "Name offset X", short = "Offset X" },
        nameOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, label = "Name offset Y", short = "Offset Y" },
        namePinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, label = "Name text pinned to", short = "Pinned to" },
        namePinTarget = { noDefault = true, inherit = false, d = "", t = "text", label = "Name text pin target", short = "Pin target" },
        nameColor = { d = { 0.7, 0.78, 0.88, 1 }, t = "color", alpha = true, label = "Name color", short = "Color" },
        -- A target's or focus's castbar: who casts, and who it casts at. Both
        -- names are secret in instances; SetText takes them as they are.
        casterShow = { d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster name text", short = "Show" },
        casterSize = { d = 10, t = "int", min = 6, max = 32, kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster name size", short = "Size",
            dep = { field = "casterShow" } },
        casterAnchor = { d = "OUTERBOTTOMLEFT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster name anchor", short = "Anchor", dep = { field = "casterShow" } },
        casterOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster name offset X", short = "Offset X", dep = { field = "casterShow" } },
        casterOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster name offset Y", short = "Offset Y", dep = { field = "casterShow" } },
        casterPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster name text pinned to", short = "Pinned to" },
        casterPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster name text pin target", short = "Pin target" },
        casterColor = { d = { 1, 0.82, 0, 1 }, t = "color", alpha = true, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster name color", short = "Color", dep = { field = "casterShow" } },
        castAtShow = { d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster's target text", short = "Show" },
        castAtSize = { d = 10, t = "int", min = 6, max = 32, kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster's target size", short = "Size",
            dep = { field = "castAtShow" } },
        castAtAnchor = { d = "OUTERBOTTOMRIGHT", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster's target anchor", short = "Anchor", dep = { field = "castAtShow" } },
        castAtOffsetX = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster's target offset X", short = "Offset X", dep = { field = "castAtShow" } },
        castAtOffsetY = { adv = "text", d = 0, t = "int", min = -100, max = 100, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster's target offset Y", short = "Offset Y", dep = { field = "castAtShow" } },
        castAtPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster's target text pinned to", short = "Pinned to" },
        castAtPinTarget = { noDefault = true, inherit = false, d = "", t = "text", kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster's target text pin target", short = "Pin target" },
        castAtColor = { d = { 0.6, 0.8, 1, 1 }, t = "color", alpha = true, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Caster's target color", short = "Color", dep = { field = "castAtShow" } },
        readyShow = { d = false, t = "bool", kinds = BK_CD, label = "Ready text" },
        -- trDefault: the shipped "Ready" shows translated in its box, as the
        -- HUD draws it (Bars.ReadyWords); typed words stay as typed
        readyText = { inherit = false, d = "Ready", t = "text", kinds = BK_CD, label = "Ready text string", dep = { field = "readyShow" },
            trDefault = true },
        readyColor = { d = { 0.482, 0.847, 0.561, 1 }, t = "color", alpha = true, kinds = BK_CD, label = "Ready color", dep = { field = "readyShow" } },
        -- its place is the duration text's until one is picked
        readyAnchor = { d = "RIGHT", like = function(rec) return NS.Store.Resolve(rec, "text", "durAnchor") end, pushUnset = true, t = "enum",
            values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS, kinds = BK_CD, label = "Ready anchor", short = "Anchor", dep = { field = "readyShow" } },
        readyOffsetX = { adv = "text", d = 0, like = function(rec) return Schema.ReadyOffset(rec, "durOffsetX") end, pushUnset = true, t = "int",
            min = -100, max = 100, kinds = BK_CD, label = "Ready offset X", short = "Offset X", dep = { field = "readyShow" } },
        readyOffsetY = { adv = "text", d = 0, like = function(rec) return Schema.ReadyOffset(rec, "durOffsetY") end, pushUnset = true, t = "int",
            min = -100, max = 100, kinds = BK_CD, label = "Ready offset Y", short = "Offset Y", dep = { field = "readyShow" } },
        -- Per-text outlines; the ready text takes the duration text's styling.
        durOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_DURC, label = "Duration outline", short = "Outline" },
        stkOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_CST, label = "Stack outline", short = "Outline" },
        nameOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, label = "Name outline", short = "Outline" },
        casterOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster name outline", short = "Outline", dep = { field = "casterShow" } },
        castAtOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" }, kinds = BK_CAST,
            showIf = Schema.OtherCast, label = "Caster's target outline", short = "Outline", dep = { field = "castAtShow" } },
        -- Per-text drop shadow (black, 1px down and right); ready follows dur.
        durShadow = { adv = "text", d = false, t = "bool", kinds = BK_DURC, label = "Duration shadow", short = "Shadow" },
        stkShadow = { adv = "text", d = false, t = "bool", kinds = BK_CST, label = "Stack shadow", short = "Shadow" },
        resShadow = { adv = "text", d = false, t = "bool", kinds = BK_RES, label = "Resource shadow", short = "Shadow" },
        nameShadow = { adv = "text", d = false, t = "bool", label = "Name shadow", short = "Shadow" },
        casterShadow = { adv = "text", d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster name shadow",
            short = "Shadow", dep = { field = "casterShow" } },
        castAtShadow = { adv = "text", d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Caster's target shadow",
            short = "Shadow", dep = { field = "castAtShow" } },
        -- A text's own strata (Core\AD_TextAnchor.lua TA.Strata); the ready
        -- text and texts 2 and 3 take their first's. Not an aura bar's duration
        -- or stack: the game's button draws them.
        durStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = { cooldown = true, timer = true, swing = true, cast = true,
            enchant = true, cdmbar = true, totembar = true }, label = "Duration strata", short = "Strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "durPinTo") end },
        stkStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = { cooldown = true, stack = true, enchant = true, timer = true },
            label = "Stack strata", short = "Strata", showIf = function(r) return Schema.TextStrataShows(r, "text", "stkPinTo") end },
        resStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = BK_RES, label = "Resource strata", short = "Strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "resPinTo") end },
        hpStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = BK_HP, label = "Health strata", short = "Strata",
            showIf = function(r) return Schema.TextStrataShows(r, "text", "hpPinTo") end },
        -- an aura bar hidden while inactive draws its name on the game's button
        nameStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Name strata", short = "Strata",
            showIf = function(r)
                local Store = NS.Store
                if r and r.barKind == "aura" and Store and Store.Resolve(r, "behavior", "hideWhenInactive") == true then
                    return false
                end
                return Schema.TextStrataShows(r, "text", "namePinTo")
            end },
        casterStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = BK_CAST, label = "Caster name strata",
            short = "Strata", dep = { field = "casterShow" },
            showIf = function(r) return Schema.OtherCast(r) and Schema.TextStrataShows(r, "text", "casterPinTo") end },
        castAtStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, kinds = BK_CAST, label = "Caster's target strata",
            short = "Strata", dep = { field = "castAtShow" },
            showIf = function(r) return Schema.OtherCast(r) and Schema.TextStrataShows(r, "text", "castAtPinTo") end },
    } },
    -- Cooldown bars evaluate durObj curves (useChargeDur fixed at setup); timer
    -- and swing bars compare plain seconds in the GetTime loop; aura duration
    -- bars get engine-driven colour layers, so their time never reaches Lua; a
    -- castbar's steps are a layer of its own (Bars\AD_Castbar.lua).
    thresholds = { push = true, kinds = { cooldown = true, timer = true, aura = true, swing = true, cast = true },
        kindModes = { aura = { duration = true, stack = true }, timer = { duration = true } }, fields = {
        threshEnabled = { d = false, t = "bool", label = "Threshold colors" },
        -- Bands in play (of three); the others hide and the runtime skips them.
        -- adds: the panel grows the count with an "Add threshold" button. One
        -- to start (it was two: Schema.OLD_BANDS keeps those).
        threshCount = { d = 1, t = "int", min = 1, max = 3, adds = "threshold", label = "Number of thresholds", dep = { field = "threshEnabled" } },
        threshAsSeconds = { d = true, t = "bool", label = "Thresholds in seconds", dep = { field = "threshEnabled" } },
        -- Seconds mode places its points as a fraction of the cooldown, so it
        -- needs the length: this field when set, else the client's
        -- base-cooldown API, else the last plain duration seen.
        threshCdSeconds = { d = 0, t = "int", min = 0, max = 3600, kinds = BK_CD, label = "Cooldown length (s, 0 = auto)",
            desc = "How long the full cooldown is, so a time in seconds lands at the right spot. Set it only if the colors change at the wrong time.",
            dep = { { field = "threshEnabled" } } },
        -- Aura bars only: the engine never gives an aura's full length, so
        -- seconds thresholds and the text bands convert against this. Percent
        -- thresholds need it only for the text.
        threshRef = { d = 30, t = "int", min = 1, max = 3600, kinds = { aura = true }, label = "Aura duration (s)", dep = { field = "threshEnabled" } },
        -- Tenths (step 0.1) for swing zones such as the last half second; swing
        -- and cast bars default to 1 and 0.5 s.
        thresh2Value = { d = 10, dk = { swing = 1, cast = 1 }, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g",
            label = "Threshold 2 value", dep = { field = "threshEnabled" } },
        thresh2Color = { d = { 0.95, 0.76, 0.31, 1 }, t = "color", alpha = true, label = "Threshold 2 color", dep = { field = "threshEnabled" } },
        -- the time text's own colour under a step; unset, the step's fill colour
        -- (solid: the game's countdown text takes no opacity with a colour)
        thresh2Text = { d = { 1, 1, 1, 1 }, like = function(rec) return NS.Store.Resolve(rec, "thresholds", "thresh2Color") end,
            pushUnset = true, t = "color", label = "Threshold 2 text color",
            dep = { { field = "threshEnabled" }, { field = "threshText" } } },
        thresh3Value = { d = 5, dk = { swing = 0.5, cast = 0.5 }, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g",
            label = "Threshold 3 value",
            dep = { { field = "threshEnabled" }, { field = "threshCount", min = 2 } } },
        thresh3Color = { d = { 0.95, 0.40, 0.40, 1 }, t = "color", alpha = true, label = "Threshold 3 color",
            dep = { { field = "threshEnabled" }, { field = "threshCount", min = 2 } } },
        thresh3Text = { d = { 1, 1, 1, 1 }, like = function(rec) return NS.Store.Resolve(rec, "thresholds", "thresh3Color") end,
            pushUnset = true, t = "color", label = "Threshold 3 text color",
            dep = { { field = "threshEnabled" }, { field = "threshText" }, { field = "threshCount", min = 2 } } },
        thresh4Value = { d = 0, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g",
            label = "Threshold 4 value",
            dep = { { field = "threshEnabled" }, { field = "threshCount", min = 3 } } },
        thresh4Color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Threshold 4 color",
            dep = { { field = "threshEnabled" }, { field = "threshCount", min = 3 } } },
        thresh4Text = { d = { 1, 1, 1, 1 }, like = function(rec) return NS.Store.Resolve(rec, "thresholds", "thresh4Color") end,
            pushUnset = true, t = "color", label = "Threshold 4 text color",
            dep = { { field = "threshEnabled" }, { field = "threshText" }, { field = "threshCount", min = 3 } } },
        -- The countdown text takes the same bands (C-side formatter on cooldown
        -- and aura bars, plain math on timer bars).
        threshText = { d = false, t = "bool", label = "Color duration text too", dep = { field = "threshEnabled" } },
        -- Not on aura bars: the game keeps an aura's time, and draws its
        -- steps as layers of their own.
        threshBlend = { d = false, t = "bool", kinds = { cooldown = true, timer = true, swing = true, cast = true },
            label = "Blend between steps",
            desc = "The color fades from one step's to the next as the time runs down, instead of switching at each step.",
            dep = { field = "threshEnabled" } },
        -- The Effects tab's Fill color on Time left: its card is the switch,
        -- no row of its own. On by default, so every bar keeps its look.
        threshFill = { d = true, t = "bool", noDefault = true, inherit = false, label = "Fill color",
            dep = { field = "threshEnabled" } },
        -- An aura bar's glow under a time left (Bars\AD_BarGlow.lua), in seconds
        -- or percent as the thresholds are.
        threshGlow = { d = false, t = "bool", kinds = { aura = true }, label = "Glow under a time left",
            dep = { field = "threshEnabled" } },
        threshGlowAt = { d = 5, t = "num", min = 0.5, max = 3600, step = 0.5, fmt = "%g", input = true, kinds = { aura = true },
            label = "Glow under this time left",
            labelFn = function(r)
                local S = NS.Store
                if not (r and S) then return nil end
                return S.Resolve(r, "thresholds", "threshAsSeconds") == true and "Glow under this many seconds left"
                    or "Glow under this % left"
            end,
            dep = { { field = "threshEnabled" }, { field = "threshGlow" } } },
        threshGlowType = { d = "pixel", t = "enum", values = { "pixel", "autocast" }, labels = GLOW_STYLE_LABELS,
            kinds = { aura = true }, label = "Glow style", dep = { { field = "threshEnabled" }, { field = "threshGlow" } } },
        threshGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", alpha = true, kinds = { aura = true },
            label = "Glow color", dep = { { field = "threshEnabled" }, { field = "threshGlow" } } },
    } },
    -- Swing bars: the fill wears an ability's colour while it is queued on the
    -- next swing, or from its cast until that swing lands, over the threshold
    -- and fill colours (Bars\AD_SwingColors.lua). The rules are the bar's own
    -- (rec.driver.swingColors), so the editor draws them; per bar, no push.
    abilcolors = { kinds = { swing = true }, fields = {
        abilColorsOn = { d = false, t = "bool", label = "Color the bar by ability" },
    } },
    -- Resource bars: the fill, the texts, cost marks and glows by state, in one
    -- ordered list of rows (Conditions > By State, Bars\AD_ResColors.lua). The
    -- rows are the bar's own (rec.driver.resColors, a look's own in
    -- rec.looks), so the editor draws them; per bar, no push. The one field:
    -- the texts wear whatever colour the fill wears.
    rescolors = { kinds = BK_RES, fields = {
        resTextFill = { d = false, t = "bool", label = "Texts take the bar's color",
            desc = "The resource texts wear the fill's color, the bar's own or a row's. A row's own text color wins." },
    } },
    -- Colour by stack count on aura stack bars, by position on pips resource
    -- bars (the editor shows it for pips only). A continuous bar flips the
    -- whole fill, a segmented one colours its cells, all as extra engine-driven
    -- fills shown by count, which is never read.
    stackcolors = { push = true, kinds = { aura = true, resource = true, timer = true, totembar = true }, modes = { stack = true }, fields = {
        -- On: each cell keeps its band's colour by position. Off (default): the
        -- whole fill takes a band's colour once the count reaches it.
        -- Style > Banded bar since 3.4.3 (Store.FoldBanded); still read, no row
        scPosition = { hidden = true, d = false, t = "bool", kinds = { aura = true }, appWindow = true,
            label = "Keep each stack's own color (segmented)" },
        scEnabled = { d = false, t = "bool", label = "Color by stack count" },
        -- Colour 1 is the fill colour; each extra colour takes over from a
        -- stack count, on a slider from 2 to the bar's maximum (maxFn).
        scCount = { d = 2, t = "int", min = 1, max = Schema.STACK_COLORS, adds = "color",
            label = "Extra colors (after the fill color)", dep = StepDep(1) },
        sc2Value = { d = 3, t = "int", min = 2, max = 99, maxFn = Schema.MaxStacksFn, label = "Color 2 from stack", dep = StepDep(1) },
        sc2Color = { d = { 1, 1, 0, 1 }, t = "color", alpha = true, label = "Color 2", dep = StepDep(1) },
        sc3Value = { d = 5, t = "int", min = 2, max = 99, maxFn = Schema.MaxStacksFn, label = "Color 3 from stack", dep = StepDep(2) },
        sc3Color = { d = { 1, 0.5, 0, 1 }, t = "color", alpha = true, label = "Color 3", dep = StepDep(2) },
        sc4Value = { d = 7, t = "int", min = 2, max = 99, maxFn = Schema.MaxStacksFn, label = "Color 4 from stack", dep = StepDep(3) },
        sc4Color = { d = { 0, 1, 0, 1 }, t = "color", alpha = true, label = "Color 4", dep = StepDep(3) },
        sc5Value = { d = 9, t = "int", min = 2, max = 99, maxFn = Schema.MaxStacksFn, label = "Color 5 from stack", dep = StepDep(4) },
        sc5Color = { d = { 0.25, 0.8, 1, 1 }, t = "color", alpha = true, label = "Color 5", dep = StepDep(4) },
        sc6Value = { d = 11, t = "int", min = 2, max = 99, maxFn = Schema.MaxStacksFn, label = "Color 6 from stack", dep = StepDep(5) },
        sc6Color = { d = { 1, 0.4, 0.9, 1 }, t = "color", alpha = true, label = "Color 6", dep = StepDep(5) },
        -- Where a stack has a cell of its own: by the steps above, or every
        -- stack its own colour (scEachColors, eight hex digits a stack).
        scBy = { noDefault = true, inherit = false, d = "steps", t = "enum", values = { "steps", "each" },
            labels = { steps = "Steps", each = "Each stack" }, label = "Color by", dep = { field = "scEnabled" },
            showIf = function(rec) return Schema.EachStack(rec) end },
        scEachColors = { hidden = true, noDefault = true, inherit = false, d = "", t = "text", maxLen = 160,
            label = "Color of each stack" },
        -- What the steps paint, the Effects tab's cards on Stacks: the card is
        -- the switch. The fill is on by default, so every bar keeps its look.
        scFill = { d = true, t = "bool", noDefault = true, inherit = false, label = "Fill color",
            kinds = { aura = true, timer = true, totembar = true } },
        scText = { d = false, t = "bool", label = "Color stack text too",
            kinds = { aura = true, timer = true, totembar = true } },
        -- a glow from a stack count on (Bars\AD_BarGlow.lua)
        scGlow = { d = false, t = "bool", label = "Glow at a stack count",
            kinds = { aura = true, timer = true, totembar = true } },
        scGlowFrom = { d = 5, t = "int", min = 1, max = 99, input = true, label = "Glow from this many stacks",
            kinds = { aura = true, timer = true, totembar = true }, dep = { field = "scGlow" } },
        scGlowType = { d = "pixel", t = "enum", values = { "pixel", "autocast" }, labels = GLOW_STYLE_LABELS,
            kinds = { aura = true, timer = true, totembar = true }, label = "Glow style", dep = { field = "scGlow" } },
        scGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", alpha = true, label = "Glow color",
            kinds = { aura = true, timer = true, totembar = true }, dep = { field = "scGlow" } },
        maxColorEnabled = { d = false, t = "bool", showIf = Schema.NewEngineFill, label = "Max stacks color" },
        maxColor = { d = { 0, 1, 0, 1 }, t = "color", alpha = true, showIf = Schema.NewEngineFill,
            label = "Max stacks color value", dep = { field = "maxColorEnabled" } },
    } },
    -- Power Colors and Text Colors, before they became power rows of the
    -- States table: known so a saved or shared value converts once
    -- (Store.ConvertResStates), hidden: no row of their own anywhere.
    powerthresholds = { push = true, kinds = BK_RES, fields = {
        pthEnabled = { hidden = true, d = false, t = "bool", label = "Threshold colors" },
        -- Bands in play, one by default; the runtime reads only these.
        pthCount = { hidden = true, d = 1, t = "int", min = 1, max = 4, adds = "threshold", label = "Number of thresholds", dep = { field = "pthEnabled" } },
        -- Values in power units instead of percent (45 energy, 2000 mana): the
        -- plain cached max converts them, so the same percent curve serves both
        -- and the secret value never reaches Lua.
        pthAbsolute = { hidden = true, d = false, t = "bool", label = "Thresholds in power units", dep = { field = "pthEnabled" } },
        pthDirection = { hidden = true, d = "below", t = "enum", values = { "below", "above" }, label = "Color when power is", dep = { field = "pthEnabled" } },
        pth2Value = { hidden = true, d = 50, t = "int", min = 0, max = 20000, label = "Threshold 2 value", dep = { field = "pthEnabled" } },
        pth2Color = { hidden = true, d = { 1, 1, 0, 1 }, t = "color", alpha = true, label = "Threshold 2 color", dep = { field = "pthEnabled" } },
        pth3Value = { hidden = true, d = 25, t = "int", min = 0, max = 20000, label = "Threshold 3 value",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 2 } } },
        pth3Color = { hidden = true, d = { 1, 0.5, 0, 1 }, t = "color", alpha = true, label = "Threshold 3 color",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 2 } } },
        pth4Value = { hidden = true, d = 10, t = "int", min = 0, max = 20000, label = "Threshold 4 value",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 3 } } },
        pth4Color = { hidden = true, d = { 1, 0, 0, 1 }, t = "color", alpha = true, label = "Threshold 4 color",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 3 } } },
        pth5Value = { hidden = true, d = 5, t = "int", min = 0, max = 20000, label = "Threshold 5 value",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 4 } } },
        pth5Color = { hidden = true, d = { 0.6, 0, 0, 1 }, t = "color", alpha = true, label = "Threshold 5 color",
            dep = { { field = "pthEnabled" }, { field = "pthCount", min = 4 } } },
        pthFullEnabled = { hidden = true, d = false, t = "bool", label = "Full power color" },
        pthFullColor = { hidden = true, d = { 0, 1, 0, 1 }, t = "color", alpha = true, label = "Full power color value", dep = { field = "pthFullEnabled" } },
        pthText = { hidden = true, d = false, t = "bool", label = "Color the text too", dep = { field = "pthEnabled" } },
    } },
    ptextcolors = { push = true, kinds = BK_RES, fields = {
        ptxEnabled = { hidden = true, d = false, t = "bool", label = "Text threshold colors",
            desc = "The resource texts change color at their own power values, apart from the bar's colors." },
        ptxCount = { hidden = true, d = 1, t = "int", min = 1, max = 4, adds = "threshold", label = "Number of text thresholds", dep = { field = "ptxEnabled" } },
        ptxAbsolute = { hidden = true, d = false, t = "bool", label = "Text thresholds in power units", dep = { field = "ptxEnabled" } },
        ptxDirection = { hidden = true, d = "below", t = "enum", values = { "below", "above" }, label = "Color the text when power is", dep = { field = "ptxEnabled" } },
        ptxBaseColor = { hidden = true, d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Text color outside the thresholds", dep = { field = "ptxEnabled" } },
        ptx2Value = { hidden = true, d = 50, t = "int", min = 0, max = 20000, label = "Text threshold 2 value", dep = { field = "ptxEnabled" } },
        ptx2Color = { hidden = true, d = { 1, 1, 0, 1 }, t = "color", alpha = true, label = "Text threshold 2 color", dep = { field = "ptxEnabled" } },
        ptx3Value = { hidden = true, d = 25, t = "int", min = 0, max = 20000, label = "Text threshold 3 value",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 2 } } },
        ptx3Color = { hidden = true, d = { 1, 0.5, 0, 1 }, t = "color", alpha = true, label = "Text threshold 3 color",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 2 } } },
        ptx4Value = { hidden = true, d = 10, t = "int", min = 0, max = 20000, label = "Text threshold 4 value",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 3 } } },
        ptx4Color = { hidden = true, d = { 1, 0, 0, 1 }, t = "color", alpha = true, label = "Text threshold 4 color",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 3 } } },
        ptx5Value = { hidden = true, d = 5, t = "int", min = 0, max = 20000, label = "Text threshold 5 value",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 4 } } },
        ptx5Color = { hidden = true, d = { 0.6, 0, 0, 1 }, t = "color", alpha = true, label = "Text threshold 5 color",
            dep = { { field = "ptxEnabled" }, { field = "ptxCount", min = 4 } } },
    } },
    -- Health bars: colour by health percent (execute range, low-health
    -- warning). UnitHealthPercent evaluates the colour curve C-side from the
    -- secret value: no compare, one call per health event.
    healththresholds = { push = true, kinds = BK_HP, fields = {
        hpthEnabled = { d = false, t = "bool", label = "Threshold colors" },
        hpthCount = { d = 1, t = "int", min = 1, max = 3, adds = "threshold", label = "Number of thresholds", dep = { field = "hpthEnabled" } },
        hpthDirection = { d = "below", t = "enum", values = { "below", "above" },
            labels = { below = "At or below the value", above = "At or above the value" },
            label = "Color when health is", dep = { field = "hpthEnabled" } },
        hpth2Value = { d = 35, t = "int", min = 1, max = 99, label = "First threshold (%)", dep = { field = "hpthEnabled" } },
        hpth2Color = { d = { 1, 0.55, 0.1, 1 }, t = "color", alpha = true, label = "First threshold color", dep = { field = "hpthEnabled" } },
        hpth2End = { d = { 0, 0, 0, 0.45 }, like = Schema.BarEnd, pushUnset = true, t = "color", alpha = true,
            label = "First threshold gradient end",
            dep = { { field = "hpthEnabled" }, { section = "fill", field = "useGradient" } } },
        hpth3Value = { d = 20, t = "int", min = 1, max = 99, label = "Second threshold (%)",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 2 } } },
        hpth3Color = { d = { 1, 0.15, 0.15, 1 }, t = "color", alpha = true, label = "Second threshold color",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 2 } } },
        hpth3End = { d = { 0, 0, 0, 0.45 }, like = Schema.BarEnd, pushUnset = true, t = "color", alpha = true,
            label = "Second threshold gradient end",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 2 }, { section = "fill", field = "useGradient" } } },
        hpth4Value = { d = 10, t = "int", min = 1, max = 99, label = "Third threshold (%)",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 3 } } },
        hpth4Color = { d = { 0.65, 0, 0, 1 }, t = "color", alpha = true, label = "Third threshold color",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 3 } } },
        hpth4End = { d = { 0, 0, 0, 0.45 }, like = Schema.BarEnd, pushUnset = true, t = "color", alpha = true,
            label = "Third threshold gradient end",
            dep = { { field = "hpthEnabled" }, { field = "hpthCount", min = 3 }, { section = "fill", field = "useGradient" } } },
        hpthText = { d = false, t = "bool", label = "Color the health text too", dep = { field = "hpthEnabled" } },
        -- The last threshold's band pulses. Health is secret, so the pulse
        -- sits in a frame whose alpha a step curve sets (HB.PaintPulse).
        hpthPulse = { d = false, t = "bool", label = "Pulse at the last threshold", dep = { field = "hpthEnabled" } },
    } },
    -- Tick marks, laid out on size or setting changes, never per update. "all":
    -- one per unit while the bar's max is a small integer (stacks, small power
    -- maxes, seconds up to 60), else percent. "percent": every N%. "custom": a
    -- typed list in the bar's unit or in percent, plus cost ticks on resource
    -- bars. "pertick": one per tick, player castbars only. Cooldown stack bars
    -- have none: their slot gaps are the marks.
    ticks = { push = true, inherit = true, kinds = BK_NOTRANGE, kindModes = { cooldown = { duration = true } }, fields = {
        ticksShow = { inherit = false, d = false, t = "bool", label = "Tick marks" },
        -- A deck bar's marks are its procs: the mode and its values are not its.
        tickMode = { inherit = false, kinds = BK_TICKMODE, d = "percent", t = "enum", values = { "all", "percent", "custom", "pertick" }, label = "Tick mode", dep = { field = "ticksShow" },
            labels = { all = "Every point", percent = "Every X percent", custom = "Custom values", pertick = "One per tick" },
            -- valueIf (record -> bool) hides a value from the editor's list. A target's or
            -- focus's channel is secret in combat, so only a player castbar can mark ticks.
            valueIf = { pertick = function(r) return r.barKind == "cast" and ((r.driver and r.driver.unit) or "player") == "player" end } },
        tickPercent = { inherit = false, kinds = BK_TICKMODE, d = 25, t = "int", min = 5, max = 50, label = "Tick every (%)",
            dep = { { field = "ticksShow" }, { field = "tickMode", value = "percent" } } },
        -- labelFn (record -> words or nil): on a swing bar the list says where
        -- it counts from, the fill's start: the swing's start, or its landing
        -- on a drain bar. The swing ticks always count back from the landing.
        tickValues = { noDefault = true, inherit = false, kinds = BK_TICKMODE, d = "", t = "text", label = "Custom ticks (comma list)",
            labelFn = function(r)
                local S = NS.Store
                if not (S and r and r.barKind == "swing") then return nil end
                local unit = S.Resolve(r, "ticks", "tickAsPercent") == true and "percent" or "seconds"
                if S.Resolve(r, "fill", "fillMode") == "drain" then
                    return "Custom ticks, " .. unit .. " before the swing lands"
                end
                return "Custom ticks, " .. unit .. " from the swing's start"
            end,
            dep = { { field = "ticksShow" }, { field = "tickMode", value = "custom" } } },
        tickAsPercent = { inherit = false, kinds = BK_TICKMODE, d = false, t = "bool", label = "Custom ticks are percent",
            dep = { { field = "ticksShow" }, { field = "tickMode", value = "custom" } } },
        tickScale = { inherit = false, kinds = BK_TICKMODE, d = 0, t = "int", min = 0, max = 3600, label = "Custom tick scale (0 = auto)",
            dep = { { field = "ticksShow" }, { field = "tickMode", value = "custom" } } },
        -- before the States table's cost marks (converted, Store.ConvertResStates)
        tickSpells = { hidden = true, noDefault = true, inherit = false, d = "", t = "text", kinds = BK_RES, label = "Cost ticks from spell IDs", dep = { field = "ticksShow" } },
        -- Cost marks (a States row's COST MARK) show their spell's icon at the
        -- mark, optionally dimmed below the cost: a 1px detector StatusBar fed
        -- the possibly secret value pipes its texture width into SetAlpha, so
        -- nothing is compared.
        tickSpellIcons = { d = false, t = "bool", kinds = BK_RES, label = "Spell icons on cost ticks",
            showIf = function(rec) return Schema.HasCostMarks(rec) end, dep = { field = "ticksShow" } },
        -- Item marks with Show its icon on wear this size and side too.
        tickIconSize = { d = 0, t = "int", min = 0, max = 64, kinds = BK_RES, label = "Cost icon size (0 = bar height)",
            dep = { { field = "ticksShow" }, { field = "tickSpellIcons", orShows = function(r) return Schema.ItemMarkIconOn(r) end } } },
        tickIconSide = { d = "TOP", t = "enum", values = { "TOP", "BOTTOM", "CENTER" }, kinds = BK_RES, label = "Cost icon side",
            labelsFn = function(rec) return Schema.BarRing(rec) and Schema.RING_SIDES or nil end,
            dep = { { field = "ticksShow" }, { field = "tickSpellIcons", orShows = function(r) return Schema.ItemMarkIconOn(r) end } } },
        -- A nudge off the spot, snapped to whole pixels: +X right, +Y up whichever way the bar runs.
        tickIconX = { d = 0, t = "int", min = -50, max = 50, kinds = BK_RES, label = "Cost icon X offset",
            dep = { { field = "ticksShow" }, { field = "tickSpellIcons", orShows = function(r) return Schema.ItemMarkIconOn(r) end } } },
        tickIconY = { d = 0, t = "int", min = -50, max = 50, kinds = BK_RES, label = "Cost icon Y offset",
            dep = { { field = "ticksShow" }, { field = "tickSpellIcons", orShows = function(r) return Schema.ItemMarkIconOn(r) end } } },
        tickIconDim = { d = false, t = "bool", kinds = BK_RES, label = "Dim icons you cannot afford",
            dep = { { field = "ticksShow" }, { field = "tickSpellIcons" } } },
        tickChannelOnly = { inherit = false, d = false, t = "bool", kinds = BK_CAST, label = "Tick marks on channels only",
            dep = { field = "ticksShow" } },
        -- On by default: the game's own castbar always shows its stages.
        castStageMarks = { d = true, t = "bool", kinds = BK_CAST, label = "Stage dividers",
            desc = "A divider where each stage of an empowered cast begins, in the tick look. Shows with tick marks off too." },
        castStageMarkColors = { d = false, t = "bool", kinds = BK_CAST, label = "Color per divider",
            desc = "Each divider wears the color of the stage it closes (Fill & Colors > Empowered stages).",
            dep = { field = "castStageMarks" } },
        -- Where your interrupt is ready again within the cast (Bars\AD_CastUnit.lua).
        castKickMark = { d = false, t = "bool", kinds = BK_CAST, showIf = Schema.OtherCast, label = "Mark where your interrupt is ready",
            desc = "While your interrupt is on cooldown, a mark where it comes back during the cast. Shows with tick marks off too." },
        castKickMarkColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, kinds = BK_CAST, showIf = Schema.OtherCast,
            label = "Interrupt mark color", dep = { field = "castKickMark" } },
        tickColor = { d = { 0, 0, 0, 1 }, t = "color", alpha = true, label = "Tick color", dep = { field = "ticksShow" } },
        -- Custom values only: the nth number typed wears tick colour n (the
        -- Tick color is the first; numbers past six wear the sixth). Per bar
        -- like the list it numbers, and off by default, so a saved bar keeps
        -- its one colour.
        tickColorEach = { inherit = false, kinds = BK_TICKMODE, d = false, t = "bool", label = "Color each tick",
            desc = "Each number in the custom list wears its own colour, in the order you typed them; the Tick color is the first.",
            dep = { { field = "ticksShow" }, { field = "tickMode", value = "custom" } } },
        tickColor2 = { inherit = false, kinds = BK_TICKMODE, d = { 0.4, 1, 0.4, 1 }, t = "color", alpha = true,
            label = "Tick 2 color", dep = EachTickDep(2) },
        tickColor3 = { inherit = false, kinds = BK_TICKMODE, d = { 1, 0.45, 0.9, 1 }, t = "color", alpha = true,
            label = "Tick 3 color", dep = EachTickDep(3) },
        tickColor4 = { inherit = false, kinds = BK_TICKMODE, d = { 1, 0.82, 0, 1 }, t = "color", alpha = true,
            label = "Tick 4 color", dep = EachTickDep(4) },
        tickColor5 = { inherit = false, kinds = BK_TICKMODE, d = { 0.25, 0.8, 1, 1 }, t = "color", alpha = true,
            label = "Tick 5 color", dep = EachTickDep(5) },
        tickColor6 = { inherit = false, kinds = BK_TICKMODE, d = { 1, 0.4, 0.2, 1 }, t = "color", alpha = true,
            label = "Tick 6 color", dep = EachTickDep(6) },
        -- Physical pixels, down to one: LayoutTicks puts every edge on a whole pixel.
        tickThickness = { d = 2, t = "int", min = 1, max = 10, label = "Tick thickness", dep = { field = "ticksShow" } },
        tickHeight = { d = 100, t = "int", min = 10, max = 100, label = "Tick height (%)", dep = { field = "ticksShow" } },
        tickHeightAnchor = { d = "center", t = "enum", values = { "center", "start", "end" }, label = "Tick height anchor", dep = { field = "ticksShow" } },
        -- Along the fill: a thick mark centred on its value, or wholly past it
        -- or before it, so a cost mark can end exactly where the cost is met.
        tickThicknessAnchor = { d = "center", t = "enum", values = { "center", "start", "end" }, kinds = { resource = true, cast = true },
            labels = { center = "Centered on the value", start = "Starts at the value", ["end"] = "Ends at the value" },
            label = "Tick thickness anchor", dep = { field = "ticksShow" } },
        -- Item marks (Bars\AD_ItemTicks.lua): a tick where an item's gain just
        -- fits under the max, while one of its items is in the bags and ready.
        -- Mark 1's fields; Schema.NumberItemMarks copies them for 2 to 4.
        itemMarkItems = { inherit = false, noDefault = true, d = "", t = "text", kinds = BK_RES,
            showIf = function(r) return Schema.ItemMarkShown(r, 1) end,
            label = "Item mark 1 (item IDs)", dep = { field = "ticksShow" },
            desc = "Items that share one cooldown, as a comma list. The mark shows while one is in your bags and ready." },
        itemMarkAmount = { inherit = false, noDefault = true, d = 0, t = "int", min = 0, max = 9999999, input = true,
            kinds = BK_RES, showIf = function(r) return Schema.ItemMarkShown(r, 1) end,
            label = "Power it gives", dep = { field = "ticksShow" },
            desc = "The mark sits this far below the max, where using the item fills the bar without going over." },
        itemMarkIcon = { inherit = false, noDefault = true, d = false, t = "bool", kinds = BK_RES,
            showIf = function(r) return Schema.ItemMarkShown(r, 1) end,
            label = "Show its icon", dep = { field = "ticksShow" },
            desc = "The item's icon sits at its mark: dim until using it wastes nothing. Its size and side are under Spell costs." },
        -- Lit means use it now, grey means not now: the mark stays put either way.
        itemMarkAlways = { inherit = false, noDefault = true, d = false, t = "bool", kinds = BK_RES,
            showIf = function(r) return Schema.ItemMarkShown(r, 1) end,
            label = "Always show", dep = { field = "ticksShow" },
            desc = "Shows with none in your bags or on cooldown too; its icon stays grey until it is ready." },
        itemMarkCount = { inherit = false, noDefault = true, d = 0, t = "int", min = 0, max = 4, kinds = BK_RES,
            adds = "item mark", label = "Number of item marks", dep = { field = "ticksShow" } },
    } },
    -- Deck bars (Bars\AD_SpecialBar.lua): a Special Aura tracker's deck. The fill
    -- colour by procs used, a mark where each proc landed, and two texts (the
    -- deck position and the proc count), each with its own font, place and
    -- colours. "state" colours: none used / some used / all used. An empty
    -- template shows the tracker's own text.
    deck = { push = true, kinds = { special = true }, fields = {
        stateFill = { d = true, t = "bool", label = "Color by procs used",
            desc = "The fill shows how many of this deck's procs are used: none, some or all. Off: the Fill color." },
        emptyColor = { d = { 0, 1, 0, 1 }, t = "color", alpha = true, label = "No procs used color", dep = { field = "stateFill" } },
        halfColor = { d = { 1, 0.82, 0, 1 }, t = "color", alpha = true, label = "Some procs used color", dep = { field = "stateFill" } },
        fullColor = { d = { 1, 0, 0, 1 }, t = "color", alpha = true, label = "All procs used color", dep = { field = "stateFill" } },
        texEmptyEnabled = { d = false, t = "bool", label = "Dim fill while no procs used", dep = { field = "stateFill" } },
        texEmptyColor = { d = { 0.15, 0.15, 0.15, 0.6 }, t = "color", alpha = true, label = "Dim fill color",
            dep = { { field = "stateFill" }, { field = "texEmptyEnabled" } } },
        procTicks = { d = true, t = "bool", label = "Mark each proc",
            desc = "A tick where each proc of this deck landed. A new deck clears them.",
            dep = { section = "ticks", field = "ticksShow" } },
        posShow = { d = false, t = "bool", label = "Deck position text" },
        posTemplate = { inherit = false, d = "", t = "text", label = "Deck position shows", dep = { field = "posShow" },
            hintFn = Schema.DeckTemplateHint("pos"),
            desc = "Tokens: {left} {drawn} {size} {procs} {procsLeft} {max} {chance} {viol} {count}. Empty: the Arc Proc's own." },
        posFont = { d = "", t = "text", font = true, label = "Deck position font", dep = { field = "posShow" } },
        posSize = { d = 14, t = "int", min = 6, max = 64, label = "Deck position size", dep = { field = "posShow" } },
        posOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            labels = { OUTLINE = "Outline", THICKOUTLINE = "Thick outline", NONE = "None" },
            label = "Deck position outline", dep = { field = "posShow" } },
        posShadow = { adv = "text", d = false, t = "bool", label = "Deck position shadow", dep = { field = "posShow" } },
        posAnchor = { d = "CENTER", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            label = "Deck position anchor", dep = { field = "posShow" } },
        posOffsetX = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Deck position offset X",
            dep = { field = "posShow" } },
        posOffsetY = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Deck position offset Y",
            dep = { field = "posShow" } },
        posStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Deck position strata", dep = { field = "posShow" },
            showIf = function(r) return Schema.TextStrataShows(r, "deck", "posPinTo") end },
        posPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Deck position pinned to", dep = { field = "posShow" } },
        posPinTarget = { noDefault = true, inherit = false, d = "", t = "text", label = "Deck position pin target", dep = { field = "posShow" } },
        posColorMode = { d = "fixed", t = "enum", values = { "fixed", "state" },
            labels = { fixed = "One color", state = "Procs used" }, label = "Deck position color by",
            dep = { field = "posShow" } },
        posColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Deck position color",
            dep = { { field = "posShow" }, { field = "posColorMode", value = "fixed" } } },
        posEmptyColor = { d = { 0, 1, 0, 1 }, t = "color", alpha = true, label = "Deck position, no procs used",
            dep = { { field = "posShow" }, { field = "posColorMode", value = "state" } } },
        posHalfColor = { d = { 1, 0.82, 0, 1 }, t = "color", alpha = true, label = "Deck position, some procs used",
            dep = { { field = "posShow" }, { field = "posColorMode", value = "state" } } },
        posFullColor = { d = { 1, 0, 0, 1 }, t = "color", alpha = true, label = "Deck position, all procs used",
            dep = { { field = "posShow" }, { field = "posColorMode", value = "state" } } },
        -- what the chance shows while nothing can proc (Schema.NoProcShows)
        noProcShow = { d = "own", t = "enum", values = { "own", "same", "next" }, labels = Schema.NOPROC_LABELS,
            label = "During Doom Winds", showIf = Schema.NoProcShows, dep = { field = "posShow" },
            desc = "No spender can proc Doom Winds while it or Ascendance is up. The next chance is for your first spender after it." },
        noProcColor = { d = { 1, 0, 0, 1 }, t = "color", label = "Color during Doom Winds", showIf = Schema.NoProcShows,
            dep = { { field = "posShow" }, { field = "noProcShow", value = "own" } } },
        procShow = { d = true, t = "bool", label = "Proc count text" },
        procTemplate = { inherit = false, d = "", t = "text", label = "Proc count shows", dep = { field = "procShow" },
            hintFn = Schema.DeckTemplateHint("proc"),
            desc = "Tokens: {left} {drawn} {size} {procs} {procsLeft} {max} {chance} {viol} {count}. Empty: the Arc Proc's own." },
        procFont = { d = "", t = "text", font = true, label = "Proc count font", dep = { field = "procShow" } },
        procSize = { d = 14, t = "int", min = 6, max = 64, label = "Proc count size", dep = { field = "procShow" } },
        procOutline = { adv = "text", d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            labels = { OUTLINE = "Outline", THICKOUTLINE = "Thick outline", NONE = "None" },
            label = "Proc count outline", dep = { field = "procShow" } },
        procShadow = { adv = "text", d = false, t = "bool", label = "Proc count shadow", dep = { field = "procShow" } },
        procAnchor = { d = "TOP", t = "enum", values = TEXT_ANCHORS, labels = TEXT_ANCHOR_LABELS,
            label = "Proc count anchor", dep = { field = "procShow" } },
        procOffsetX = { adv = "text", d = 0, t = "int", min = -200, max = 200, label = "Proc count offset X",
            dep = { field = "procShow" } },
        procOffsetY = { adv = "text", d = 2, t = "int", min = -200, max = 200, label = "Proc count offset Y",
            dep = { field = "procShow" } },
        procStrata = { adv = "text", d = "inherit", t = "enum", values = Schema.TEXT_STRATA, label = "Proc count strata", dep = { field = "procShow" },
            showIf = function(r) return Schema.TextStrataShows(r, "deck", "procPinTo") end },
        procPinTo = { inherit = false, d = "own", t = "enum", values = Schema.PIN_TO, labels = Schema.PIN_LABELS,
            label = "Proc count pinned to", dep = { field = "procShow" } },
        procPinTarget = { noDefault = true, inherit = false, d = "", t = "text", label = "Proc count pin target", dep = { field = "procShow" } },
        procColorMode = { d = "state", t = "enum", values = { "fixed", "state" },
            labels = { fixed = "One color", state = "Procs used" }, label = "Proc count color by",
            dep = { field = "procShow" } },
        procColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Proc count color",
            dep = { { field = "procShow" }, { field = "procColorMode", value = "fixed" } } },
        procEmptyColor = { d = { 0, 1, 0, 1 }, t = "color", alpha = true, label = "Proc count, no procs used",
            dep = { { field = "procShow" }, { field = "procColorMode", value = "state" } } },
        procHalfColor = { d = { 1, 0.82, 0, 1 }, t = "color", alpha = true, label = "Proc count, some procs used",
            dep = { { field = "procShow" }, { field = "procColorMode", value = "state" } } },
        procFullColor = { d = { 1, 0, 0, 1 }, t = "color", alpha = true, label = "Proc count, all procs used",
            dep = { { field = "procShow" }, { field = "procColorMode", value = "state" } } },
    } },
    -- Primary resource bars: the cost of the spell being cast, anchored to the
    -- fill's edge rather than computed from the secret value.
    predict = { push = true, inherit = true, kinds = BK_RES, fields = {
        -- From the fill's edge: on a ring that edge is the angle of a power no one may read.
        predictEnabled = { d = false, t = "bool", label = "Show spell cost while casting", showIf = Schema.NotRing },
        -- Heroic Strike, Cleave, Maul, Raptor Strike wait for the swing, never cast
        predictQueued = { foreverOnly = true, d = false, t = "bool", label = "Also while an ability is queued for your swing",
            desc = "Heroic Strike, Cleave, Maul or Raptor Strike: its cost shows from the moment it is queued until the swing lands.",
            showIf = Schema.NotRing, dep = { field = "predictEnabled" } },
        predictColor = { d = { 1, 1, 1, 1 }, t = "color", label = "Cost color", showIf = Schema.NotRing, dep = { field = "predictEnabled" } },
        predictAlpha = { d = 0.5, t = "num", min = 0.1, max = 1, label = "Cost opacity", showIf = Schema.NotRing,
            dep = { field = "predictEnabled" } },
        -- what a cast will add, learned from your own casts (Bars.GainFor)
        predictGain = { d = false, t = "bool", label = "Show what a cast will add", showIf = Schema.NotRing,
            desc = "Learned from your own casts: the first cast of a spell teaches it. Shows while you cast." },
        predictGainColor = { d = { 0.48, 0.85, 0.56, 1 }, t = "color", label = "Gain color", showIf = Schema.NotRing,
            dep = { field = "predictGain" } },
        predictGainAlpha = { d = 0.5, t = "num", min = 0.1, max = 1, label = "Gain opacity", showIf = Schema.NotRing,
            dep = { field = "predictGain" } },
    } },
    -- Mana bars: the five-second rule, a spark crossing the bar while spirit
    -- regen waits after a spell that costs mana (Bars\AD_ManaRegen.lua). WoW
    -- Forever only: retail mana regen neither pauses nor ticks.
    regen = { push = true, inherit = true, kinds = BK_RES, fields = {
        fsrOn = { foreverOnly = true, d = false, t = "bool", label = "Five-second rule",
            desc = "After a spell that costs mana, a spark crosses the bar for the 5 seconds before spirit regen resumes." },
        fsrShow = { foreverOnly = true, d = "always", t = "enum", values = { "always", "ooc" },
            labels = { always = "Always", ooc = "Only out of combat" }, label = "Show", dep = { field = "fsrOn" } },
        fsrColor = { foreverOnly = true, d = { 1, 0.82, 0.25, 0.95 }, t = "color", alpha = true, label = "Spark color", dep = { field = "fsrOn" } },
        fsrWidth = { foreverOnly = true, d = 2, t = "int", min = 1, max = 12, label = "Spark width", dep = { field = "fsrOn" } },
        fsrDir = { foreverOnly = true, d = "down", t = "enum", values = { "down", "up" },
            labels = { down = "Counting down", up = "Counting up" }, label = "Spark moves",
            desc = "Counting down: the spark starts at the bar's full end and moves back. Counting up: the other way.",
            dep = { field = "fsrOn" } },
        fsrSound = { foreverOnly = true, d = "", t = "sound", label = "Sound when regen resumes", dep = { field = "fsrOn" } },
        fsrText = { foreverOnly = true, d = false, t = "bool", label = "Countdown text", dep = { field = "fsrOn" } },
        fsrTextPos = { foreverOnly = true, d = "right", t = "enum", values = { "left", "center", "right" },
            labels = { left = "Left", center = "Center", right = "Right" }, label = "Countdown position",
            dep = { { field = "fsrOn" }, { field = "fsrText" } } },
        fsrTextSize = { foreverOnly = true, d = 11, t = "int", min = 6, max = 24, label = "Countdown size",
            dep = { { field = "fsrOn" }, { field = "fsrText" } } },
        fsrTextStrata = { foreverOnly = true, d = "inherit", t = "enum", values = Schema.TEXT_STRATA,
            label = "Countdown strata", showIf = function(r) return Schema.TextStrataShows(r, "regen", "fsrTextPinTo") end,
            dep = { { field = "fsrOn" }, { field = "fsrText" } } },
        -- pinned, the position picks the target's side it sits on
        fsrTextPinTo = { foreverOnly = true, inherit = false, d = "own", t = "enum", values = Schema.PIN_TO,
            labels = Schema.PIN_LABELS, label = "Countdown pinned to", dep = { { field = "fsrOn" }, { field = "fsrText" } } },
        fsrTextPinTarget = { foreverOnly = true, noDefault = true, inherit = false, d = "", t = "text",
            label = "Countdown pin target", dep = { { field = "fsrOn" }, { field = "fsrText" } } },
        -- The regen ticks, every 2 s: found from mana events away from your
        -- casts; the next tick's mana comes from GetManaRegen, fed unread.
        tickSpark = { foreverOnly = true, d = false, t = "bool", label = "Tick spark",
            desc = "A spark crosses the bar every 2 seconds and lands on each mana tick." },
        tickSparkColor = { foreverOnly = true, d = { 0.9, 0.95, 1, 0.9 }, t = "color", alpha = true, label = "Tick spark color",
            dep = { field = "tickSpark" } },
        tickSparkWidth = { foreverOnly = true, d = 2, t = "int", min = 1, max = 12, label = "Tick spark width", dep = { field = "tickSpark" } },
        -- Past the fill's edge: on a ring that edge is the angle of a power no one may read.
        incoming = { foreverOnly = true, d = false, t = "bool", label = "Incoming mana", showIf = Schema.NotRing,
            desc = "The mana the next tick adds glows past the fill, brightens as the tick nears, then lands. Empty while the five-second rule runs." },
        incomingColor = { foreverOnly = true, d = { 0.52, 0.72, 0.92, 0.85 }, t = "color", alpha = true, label = "Incoming color",
            showIf = Schema.NotRing, dep = { field = "incoming" } },
        incomingFlash = { foreverOnly = true, d = false, t = "bool", label = "Flash when a tick lands",
            showIf = Schema.NotRing, dep = { field = "incoming" } },
    } },
    -- Health bars: heals, shields and heal absorbs at the health edge. Every
    -- amount is secret, so each overlay is a StatusBar with the health bar's
    -- range, anchored to the fill's edge and fed the amount; Lua never reads
    -- it. The colour picker has no alpha, so each overlay has its own opacity.
    healpred = { push = true, inherit = true, kinds = BK_HP, fields = {
        healShow = { d = false, t = "bool", label = "Incoming heals" },
        healMyColor = { d = { 0.35, 1, 0.55, 1 }, t = "color", label = "Your heals color", dep = { field = "healShow" } },
        healOtherColor = { d = { 0.1, 0.75, 0.4, 1 }, t = "color", label = "Other heals color", dep = { field = "healShow" } },
        healAlpha = { d = 0.6, t = "num", min = 0.1, max = 1, label = "Heals opacity", dep = { field = "healShow" } },
        absorbShow = { d = false, t = "bool", label = "Absorb shields" },
        -- stripes: Blizzard's shield art, tiled, never stretched. bar: the
        -- bar's own texture in the shield color.
        absorbStyle = { d = "stripes", t = "enum", values = { "stripes", "bar" },
            labels = { stripes = "Striped shield", bar = "Bar texture" }, label = "Shield look",
            dep = { field = "absorbShow" } },
        absorbColor = { d = { 0.8, 0.93, 1, 1 }, t = "color", label = "Shield color", dep = { field = "absorbShow" } },
        absorbAlpha = { d = 0.55, t = "num", min = 0.1, max = 1, label = "Shield opacity", dep = { field = "absorbShow" } },
        -- The calculator's clamped flag is secret: it goes straight into
        -- SetAlphaFromBoolean, never into an `if`.
        absorbOverflow = { d = false, t = "bool", label = "Glow when shields pass full health",
            dep = { field = "absorbShow" } },
        -- The whole shield from the bar's far end, clipped to the health fill:
        -- only the part past full health shows, drawn by the game, no maths.
        -- On by default, unlike other new switches: a shield on a full-health
        -- unit is otherwise invisible. Works with the glow.
        absorbOver = { d = true, t = "bool", label = "Show over-shield inside the bar",
            dep = { field = "absorbShow" },
            desc = "The part of a shield that doesn't fit past full health draws over the end of the health, so a shield on a full-health unit still shows." },
        healAbsorbShow = { d = false, t = "bool", label = "Heal absorbs" },
        healAbsorbColor = { d = { 0.55, 0.05, 0.2, 1 }, t = "color", label = "Heal absorb color", dep = { field = "healAbsorbShow" } },
        healAbsorbAlpha = { d = 0.7, t = "num", min = 0.1, max = 1, label = "Heal absorb opacity", dep = { field = "healAbsorbShow" } },
    } },
    -- Cast bars (Bars\AD_Castbar.lua). Name, time, icon and colours live in the
    -- shared blocks. What a target's or focus's cast hides in combat (its time,
    -- whether it can be interrupted) reaches only secret-safe sinks.
    cast = { push = true, inherit = true, kinds = BK_CAST, fields = {
        sparkOn = { d = false, t = "bool", label = "Spark" },
        sparkColor = { d = { 1, 1, 1, 0.9 }, t = "color", alpha = true, label = "Spark color", dep = { field = "sparkOn" } },
        sparkWidth = { d = 3, t = "int", min = 1, max = 16, label = "Spark width", dep = { field = "sparkOn" } },
        holdOn = { d = false, t = "bool", label = "Hold interrupted and failed casts",
            desc = "An interrupted or failed cast stays up for a moment in its color, with the reason as its name. A finished cast always goes at once." },
        holdTime = { d = 0.6, t = "num", min = 0.1, max = 3, step = 0.1, fmt = "%g", label = "Hold for (s)",
            dep = { field = "holdOn" } },
        holdFailColor = { d = { 1, 0.55, 0.1, 1 }, t = "color", alpha = true, label = "Failed color", dep = { field = "holdOn" } },
        holdIntColor = { d = { 0.9, 0.2, 0.2, 1 }, t = "color", alpha = true, label = "Interrupted color", dep = { field = "holdOn" } },
        fadeOut = { d = 0, t = "num", min = 0, max = 2, step = 0.1, fmt = "%g", label = "Fade out (s)",
            desc = "How long the bar takes to fade away when a cast ends (after the hold, when that is on). 0 = it goes at once." },
        -- Which casts show
        hideChannels = { inherit = false, d = false, t = "bool", label = "Hide channels" },
        lockHide = { inherit = false, d = false, t = "bool", label = "Hide casts that can't be interrupted",
            desc = "Hides casts you cannot interrupt. In combat the game hides that from addons, so it cannot drive sounds or alerts." },
        importantOnly = { inherit = false, d = false, t = "bool", kinds = Schema.IMPORTANT_KINDS, showIf = Schema.OtherCast,
            label = "Only important casts", desc = "Shows only the casts the game marks as important." },
        -- Your casts only: the editor offers these on a player castbar.
        latencyOn = { d = false, t = "bool", label = "Latency zone",
            desc = "The end of your cast that your connection's delay covers: start the next cast once the fill reaches it." },
        latencyMs = { d = 0, t = "int", min = 0, max = 1000, label = "Latency (ms, 0 = your connection)", dep = { field = "latencyOn" } },
        latencyColor = { d = { 1, 0.25, 0.2, 0.55 }, t = "color", alpha = true, label = "Latency color", dep = { field = "latencyOn" } },
        -- Where the game's spell queue window opens (the SpellQueueWindow
        -- setting before the cast ends); never on channels.
        queueTickOn = { d = false, t = "bool", label = "Spell queue tick",
            desc = "A mark where your next spell can be queued: press it past the mark and it goes off as soon as this cast ends." },
        queueTickColor = { d = { 0.35, 0.85, 1, 1 }, t = "color", alpha = true, label = "Queue tick color",
            dep = { field = "queueTickOn" } },
        -- physical pixels, down to one, like the tick marks
        queueTickWidth = { d = 2, t = "int", min = 1, max = 8, label = "Queue tick width",
            dep = { field = "queueTickOn" } },
        hideBlizzard = { inherit = false, d = false, t = "bool", label = "Hide Blizzard's castbar",
            desc = "Hides the game's castbar under your character while this castbar is loaded. Turn off to bring it back on your next cast." },
        -- Per Spell (your casts only: their spell ID reads plain in combat).
        -- Spell 1's fields; Schema.NumberCastSpells copies them for 2 to 6.
        castSpell = { inherit = false, noDefault = true, d = false, t = "bool", showIf = Schema.PlayerCast,
            label = "Spell 1" },
        castSpellID = { inherit = false, noDefault = true, d = 0, t = "int", min = 0, max = 9999999, input = true,
            showIf = Schema.PlayerCast, label = "Spell ID", dep = { field = "castSpell" } },
        castSpellColorOn = { inherit = false, noDefault = true, d = false, t = "bool", showIf = Schema.PlayerCast,
            label = "Own color", dep = { field = "castSpell" },
            desc = "This spell's casts wear their own fill color, over the channel and can't-interrupt colors." },
        castSpellColor = { inherit = false, noDefault = true, d = { 1, 0.82, 0.2, 1 }, t = "color", alpha = true,
            showIf = Schema.PlayerCast, label = "Color", dep = { field = "castSpellColorOn" } },
        castSpellTex = { inherit = false, noDefault = true, d = "", t = "text", media = "statusbar",
            showIf = Schema.PlayerCast, label = "Texture", dep = { field = "castSpell" } },
        castSpellTicks = { inherit = false, noDefault = true, d = "bar", t = "enum", values = { "bar", "even", "custom" },
            labels = { bar = "The bar's own", even = "Evenly spaced", custom = "At these percents" },
            showIf = Schema.PlayerCast, label = "Ticks", dep = { field = "castSpell" } },
        castSpellTickCount = { inherit = false, noDefault = true, d = 3, t = "int", min = 2, max = 20, input = true,
            showIf = Schema.PlayerCast, label = "Ticks in the cast",
            dep = { field = "castSpellTicks", value = "even" },
            desc = "The cast is split into this many even parts: 3 marks two spots." },
        castSpellTickPos = { inherit = false, noDefault = true, d = "", t = "text", showIf = Schema.PlayerCast,
            label = "Tick percents (comma list)", dep = { field = "castSpellTicks", value = "custom" } },
        castSpellCount = { inherit = false, noDefault = true, d = 1, t = "int", min = 1, max = 6, adds = "spell",
            showIf = Schema.PlayerCast, label = "Number of spells" },
    } },
    -- Range bars (Bars\AD_RangeBar.lua): how the bands draw. The bands themselves
    -- (a preset's, or the bar's own list of text, colour, switch and checks) are
    -- the bar's own (rec.driver), edited on the Range tab.
    range = { push = true, kinds = { range = true }, fields = {
        style = { d = "plate", t = "enum", values = { "plate", "segmented" },
            labels = { plate = "Plate", segmented = "Segmented" }, label = "Style" },
        plateShow = { d = true, t = "bool", label = "Show plate", dep = { field = "style", value = "plate" } },
        textBandColor = { d = false, t = "bool", label = "Text in the band's color",
            dep = { field = "style", value = "plate" } },
        cellGap = { d = 2, t = "int", min = 0, max = 10, label = "Gap between cells",
            dep = { field = "style", value = "segmented" } },
        cellDim = { d = 0.25, t = "num", min = 0, max = 1, label = "Unlit cell opacity",
            dep = { field = "style", value = "segmented" } },
    } },
    -- Text elements (Bars\AD_TextElement.lua): one string in a box. The value
    -- comes from the source on Tracking (rec.driver); every read the game
    -- keeps secret goes straight into a text sink.
    textel = { push = true, inherit = true, kinds = { text = true }, fields = {
        -- "" = the game's default face; a built-in or a LibSharedMedia font.
        font = { d = "", t = "text", font = true, label = "Font" },
        size = { d = 14, t = "int", min = 6, max = 64, label = "Text size" },
        outline = { d = "OUTLINE", t = "enum", values = { "OUTLINE", "THICKOUTLINE", "NONE" },
            labels = { OUTLINE = "Outline", THICKOUTLINE = "Thick outline", NONE = "None" }, label = "Outline" },
        shadow = { d = false, t = "bool", label = "Shadow" },
        color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Text color" },
        -- what the chance shows while nothing can proc (Schema.NoProcShows)
        noProcShow = { noDefault = true, inherit = false, d = "own", t = "enum", values = { "own", "same", "next" }, labels = Schema.NOPROC_LABELS,
            label = "During Doom Winds", showIf = Schema.NoProcShows,
            desc = "No spender can proc Doom Winds while it or Ascendance is up. The next chance is for your first spender after it." },
        noProcColor = { noDefault = true, inherit = false, d = { 1, 0, 0, 1 }, t = "color", label = "Color during Doom Winds", showIf = Schema.NoProcShows,
            dep = { field = "noProcShow", value = "own" } },
        justifyH = { d = "CENTER", t = "enum", values = { "LEFT", "CENTER", "RIGHT" },
            labels = { LEFT = "Left", CENTER = "Center", RIGHT = "Right" }, label = "Align" },
        justifyV = { d = "MIDDLE", t = "enum", values = { "TOP", "MIDDLE", "BOTTOM" },
            labels = { TOP = "Top", MIDDLE = "Middle", BOTTOM = "Bottom" }, label = "Vertical align" },
        bgShow = { d = false, t = "bool", label = "Box background" },
        bgColor = { d = { 0, 0, 0, 0.5 }, t = "color", alpha = true, label = "Box background color",
            dep = { field = "bgShow" } },
        -- The words around the value: this element's own, never a layout look.
        -- A countdown the game draws itself (a spell's or an aura's time) has none.
        prefix = { noDefault = true, inherit = false, d = "", t = "text", label = "Prefix", showIf = Schema.TextValue,
            desc = "Words before the value. Not on a countdown the game draws (a spell's time left, an aura's)." },
        suffix = { noDefault = true, inherit = false, d = "", t = "text", label = "Suffix", showIf = Schema.TextValue,
            desc = "Words after the value. Not on a countdown the game draws (a spell's time left, an aura's)." },
        numFormat = { d = "plain", t = "enum", values = { "plain", "abbreviated" },
            labels = { plain = "As is", abbreviated = "Short (5.2k)" }, label = "Number format",
            showIf = Schema.TextNumeric },
        blankAtZero = { d = false, t = "bool", label = "Blank at zero", showIf = Schema.TextCounted,
            desc = "Show nothing while the count is 0 (charges, combo points, ammo, stacks)." },
        decimals = { d = false, t = "bool", label = "Show tenths", showIf = Schema.TextTimed },
        decimalsBelow = { d = 10, t = "int", min = 2, max = 60, label = "Tenths below (seconds)",
            dep = { field = "decimals" }, showIf = Schema.TextTimed },
        abbrev = { d = 600, t = "enum", values = ABBREV_VALUES, labels = ABBREV_LABELS,
            label = "Show minutes (1:30)", showIf = Schema.TextTimed },
        rounding = { d = "global", t = "enum", values = { "global", "up", "down" },
            labels = { global = "Same as Settings", up = "Round up", down = "Round down" },
            label = "Rounding", showIf = Schema.TextTimed },
    } },
    -- A texture's picture (Bars\AD_TextureElement.lua): the whole picture while
    -- it is active, or a fill that runs like a bar. Turning and zoom reach the
    -- whole picture only; flipping reaches a fill too (never a ring).
    texlook = { push = true, inherit = true, kinds = { texture = true }, fields = {
        -- "" = the tracked spell's icon; else a FileDataID or a file path
        image = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Picture" },
        color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Picture color" },
        blend = { d = "BLEND", t = "enum", values = { "BLEND", "ADD" },
            labels = { BLEND = "Normal", ADD = "Glow (no black background)" }, label = "Picture blend",
            desc = "Glow adds the picture's light to what is behind it: black turns see-through. Picking art made for it sets it." },
        desat = { d = false, t = "bool", label = "Grey out the picture" },
        desatAmount = { d = 100, t = "int", min = 5, max = 100, label = "Picture grey (%)", dep = { field = "desat" } },
        -- drawn on Tracking, How it shows, with what a fill follows: each
        -- texture's own (noDefault), so the Defaults page shows every way's look
        mode = { noDefault = true, d = "show", t = "enum", values = { "show", "fill", "ring" },
            labels = { show = "The whole picture", fill = "A fill, like a bar", ring = "A ring, like a cooldown" },
            label = "Shows as" },
        -- what a fill or a ring runs by: the time (every timed source) or an
        -- aura's stack count, full at fillMax stacks (0 = the game's most)
        -- an aura's time left or stacks; a charge spell's next charge
        -- (its time left) or its whole cooldown
        fillBy = { d = "time", t = "enum", values = { "time", "stacks", "cooldown" },
            labels = { time = "The time left", stacks = "The stack count", cooldown = "The whole cooldown" },
            label = "Fill follows",
            valueIf = { stacks = function(r) return Schema.TexStacked(r) end,
                cooldown = function(r) return Schema.TexSource(r) == "spellCd" end },
            showIf = function(rec)
                if not Schema.TexFills(rec) then return false end
                return Schema.TexStacked(rec) or (Schema.TexSource(rec) == "spellCd" and Schema.TexChargeSpell(rec))
            end },
        fillMax = { d = 0, t = "int", min = 0, max = 99, input = true, label = "Full at (stacks)",
            desc = "The stack count that fills it. 0 = the aura's most, or the custom item's Max stacks.",
            showIf = function(rec) return Schema.TexByStacks(rec) end },
        fillDir = { d = "RIGHT", t = "enum", values = { "RIGHT", "LEFT", "UP", "DOWN" },
            labels = { RIGHT = "Left to right", LEFT = "Right to left", UP = "Bottom to top", DOWN = "Top to bottom" },
            label = "Fill direction of the picture", dep = { field = "mode", value = "fill" } },
        fillMode = { d = "drain", t = "enum", values = { "drain", "fill" },
            labels = { drain = "Drain: the time left", fill = "Fill up: the time passed" },
            label = "Picture fill follows",
            -- a time's fill only (a value's fill is its value)
            showIf = function(rec)
                return Schema.TexFills(rec) and not Schema.TexByStacks(rec) and not Schema.TexValue(rec)
            end },
        -- the edges of the picture a fill leaves alone: the part between them
        -- runs, the rest stands as long as the picture shows
        fillInsetL = { d = 0, t = "int", min = 0, max = 49, label = "Keep the left edge full (%)", dep = { field = "mode", value = "fill" } },
        fillInsetR = { d = 0, t = "int", min = 0, max = 49, label = "Keep the right edge full (%)", dep = { field = "mode", value = "fill" } },
        fillInsetT = { d = 0, t = "int", min = 0, max = 49, label = "Keep the top edge full (%)", dep = { field = "mode", value = "fill" } },
        fillInsetB = { d = 0, t = "int", min = 0, max = 49, label = "Keep the bottom edge full (%)", dep = { field = "mode", value = "fill" } },
        -- a ring: where it starts (degrees clockwise from the top) and its way round
        ringStart = { d = 0, t = "int", min = 0, max = 359, label = "Ring starts at (degrees from the top)",
            dep = { field = "mode", value = "ring" } },
        ringDir = { d = "cw", t = "enum", values = { "cw", "ccw" },
            labels = { cw = "Clockwise", ccw = "Counterclockwise" }, label = "Ring runs",
            dep = { field = "mode", value = "ring" } },
        -- the whole picture repeated across and down, each copy whole
        tileX = { d = 1, t = "int", min = 1, max = 10, label = "Repeat across", dep = { field = "mode", value = "show" } },
        tileY = { d = 1, t = "int", min = 1, max = 10, label = "Repeat down", dep = { field = "mode", value = "show" } },
        -- motion that runs on its own, in combat too, beside the pulse
        motion = { d = "none", t = "enum", values = { "none", "spin", "spinBack", "flash", "bounce", "wobble" },
            labels = { none = "None", spin = "Spin clockwise", spinBack = "Spin counterclockwise",
                flash = "Flash", bounce = "Bounce", wobble = "Wobble" }, label = "Motion",
            -- a turn needs the whole picture (a fill's bar cannot turn)
            valueIf = { spin = function(r) return Schema.TexMode(r) == "show" end,
                spinBack = function(r) return Schema.TexMode(r) == "show" end,
                wobble = function(r) return Schema.TexMode(r) == "show" end } },
        motionTime = { d = 2, t = "num", min = 0.2, max = 10, step = 0.1, fmt = "%.1f", label = "One motion (seconds)",
            showIf = function(rec) return Schema.TexMotion(rec) end },
        motionSize = { d = 20, t = "int", min = 1, max = 100, label = "Motion size",
            labelFn = function(rec) return Schema.TexMotionWords(rec) end,
            showIf = function(rec)
                local m = Schema.TexMotion(rec)
                return m == "flash" or m == "bounce" or m == "wobble"
            end },
        -- an animated picture: a sheet of frames played in order (the
        -- picture is the sheet), in the whole-picture look only
        flipOn = { d = false, t = "bool", label = "Animated picture (a sheet of frames)",
            desc = "The picture is a sheet of frames, played in order over and over.",
            dep = { field = "mode", value = "show" } },
        flipRows = { d = 4, t = "int", min = 1, max = 32, label = "Rows of frames",
            dep = { { field = "mode", value = "show" }, { field = "flipOn" } } },
        flipCols = { d = 4, t = "int", min = 1, max = 32, label = "Columns of frames",
            dep = { { field = "mode", value = "show" }, { field = "flipOn" } } },
        flipFrames = { d = 16, t = "int", min = 1, max = 1024, label = "Frames",
            dep = { { field = "mode", value = "show" }, { field = "flipOn" } } },
        flipTime = { d = 1, t = "num", min = 0.1, max = 10, step = 0.1, fmt = "%.1f", label = "One run (seconds)",
            dep = { { field = "mode", value = "show" }, { field = "flipOn" } } },
        bgShow = { d = false, t = "bool", label = "Dim copy behind",
            desc = "The picture again, dimmed, behind it: the empty part of a fill. It hides with the picture." },
        -- off: the dim copy shows only with the picture (an aura's rides the
        -- engine's button, so it hides with the aura in combat)
        bgInactive = { d = false, t = "bool", label = "Keep the dim copy while not active",
            desc = "The dim copy stays when the picture hides: no aura, no timer, a cooldown not ready.",
            dep = { field = "bgShow" } },
        bgAlpha = { d = 0.3, t = "num", min = 0, max = 1, label = "Dim copy opacity", dep = { field = "bgShow" } },
        -- off: the dim copy wears the picture's colour
        bgTint = { d = false, t = "bool", label = "Tint the dim copy", dep = { field = "bgShow" } },
        bgColor = { d = { 1, 1, 1 }, t = "color", label = "Dim copy tint",
            dep = { { field = "bgShow" }, { field = "bgTint" } } },
        bgDesat = { d = false, t = "bool", label = "Grey the dim copy", dep = { field = "bgShow" } },
        bgDesatAmount = { d = 100, t = "int", min = 5, max = 100, label = "Dim copy grey (%)",
            dep = { { field = "bgShow" }, { field = "bgDesat" } } },
        rotation = { d = 0, t = "int", min = -180, max = 180, label = "Turn the picture (degrees)",
            dep = { field = "mode", value = "show" } },
        flipH = { d = false, t = "bool", label = "Flip the picture left to right",
            dep = { field = "mode", anyOf = { show = true, fill = true } } },
        flipV = { d = false, t = "bool", label = "Flip the picture upside down",
            dep = { field = "mode", anyOf = { show = true, fill = true } } },
        zoom = { d = 0, t = "int", min = 0, max = 45, label = "Picture zoom (%)", dep = { field = "mode", value = "show" } },
        -- Crop cuts an edge off where it is: the rest keeps its size and place.
        cropL = { d = 0, t = "int", min = 0, max = 90, label = "Crop the left edge (%)", dep = { field = "mode", value = "show" } },
        cropR = { d = 0, t = "int", min = 0, max = 90, label = "Crop the right edge (%)", dep = { field = "mode", value = "show" } },
        cropT = { d = 0, t = "int", min = 0, max = 90, label = "Crop the top edge (%)", dep = { field = "mode", value = "show" } },
        cropB = { d = 0, t = "int", min = 0, max = 90, label = "Crop the bottom edge (%)", dep = { field = "mode", value = "show" } },
        pulse = { d = false, t = "bool", label = "Pulse while it shows",
            desc = "The picture grows and shrinks gently, in combat too." },
        pulseSize = { d = 15, t = "int", min = 2, max = 60, label = "Pulse size (%)", dep = { field = "pulse" } },
        pulseTime = { d = 1, t = "num", min = 0.2, max = 4, step = 0.1, fmt = "%.1f", label = "One pulse (seconds)",
            dep = { field = "pulse" } },
    } },
    -- A texture's states (Conditions > By State): which stack counts show its
    -- picture, more pictures for higher stack counts, and a look of its own
    -- under a time left. The engine judges every one in combat
    -- (Bars\AD_TextureElement.lua); per item, like its picture.
    texstate = { kinds = { texture = true }, fields = {
        -- the count gate (an aura's stacks, a cooldown's charges at "At a
        -- charge count"): drawn on Tracking, When it shows, as one row of a
        -- comparison and typed counts, so hidden here
        stackShow = { d = "any", t = "enum", hidden = true,
            values = { "any", "from", "more", "exactly", "upto", "less", "between" },
            labels = { any = "At any count", from = "at least", more = "more than", exactly = "exactly",
                upto = "at most", less = "less than", between = "between" },
            label = "Picture shows", showIf = function(rec) return Schema.TexStackGate(rec) end },
        stackLo = { d = 2, t = "int", min = 0, max = 99, hidden = true, label = "Stack count",
            showIf = function(rec)
                return Schema.TexStackGate(rec) and NS.Store.Resolve(rec, "texstate", "stackShow") ~= "any"
            end },
        stackHi = { d = 5, t = "int", min = 0, max = 99, hidden = true, label = "Stack count, up to",
            showIf = function(rec)
                return Schema.TexStackGate(rec) and NS.Store.Resolve(rec, "texstate", "stackShow") == "between"
            end },
        -- up to four more pictures, each from its stack count until the next one's
        stackBands = { d = 0, t = "int", min = 0, max = 4, adds = "stack picture", label = "Pictures by stack count",
            showIf = function(rec) return Schema.TexStackBands(rec) end },
        -- band k: from its stack count, its picture ("" = the main one) and colour
        sb1From = { d = 3, t = "int", min = 1, max = 99, input = true, label = "Stack picture 1 from stacks", showIf = function(r) return Schema.TexBand(r, 1) end },
        sb1Image = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Stack picture 1",
            showIf = function(r) return Schema.TexBand(r, 1) end },
        sb1Color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Stack picture 1 color", showIf = function(r) return Schema.TexBand(r, 1) end },
        sb2From = { d = 5, t = "int", min = 1, max = 99, input = true, label = "Stack picture 2 from stacks", showIf = function(r) return Schema.TexBand(r, 2) end },
        sb2Image = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Stack picture 2",
            showIf = function(r) return Schema.TexBand(r, 2) end },
        sb2Color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Stack picture 2 color", showIf = function(r) return Schema.TexBand(r, 2) end },
        sb3From = { d = 7, t = "int", min = 1, max = 99, input = true, label = "Stack picture 3 from stacks", showIf = function(r) return Schema.TexBand(r, 3) end },
        sb3Image = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Stack picture 3",
            showIf = function(r) return Schema.TexBand(r, 3) end },
        sb3Color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Stack picture 3 color", showIf = function(r) return Schema.TexBand(r, 3) end },
        sb4From = { d = 9, t = "int", min = 1, max = 99, input = true, label = "Stack picture 4 from stacks", showIf = function(r) return Schema.TexBand(r, 4) end },
        sb4Image = { noDefault = true, inherit = false, d = "", t = "text", picture = true, label = "Stack picture 4",
            showIf = function(r) return Schema.TexBand(r, 4) end },
        sb4Color = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Stack picture 4 color", showIf = function(r) return Schema.TexBand(r, 4) end },
        -- a value's picture: shown at or above a value, or below it (a razor
        -- bar the engine fills decides, so a secret value works in combat)
        valShow = { d = "any", t = "enum", values = { "any", "above", "below" },
            labels = { any = "At any value", above = "At or above a value", below = "Below a value" },
            label = "Show", showIf = function(rec) return Schema.TexValue(rec) end },
        valUnit = { d = "pct", t = "enum", values = { "pct", "points" },
            labels = { pct = "Percent of the most", points = "Points" }, label = "Value in",
            showIf = function(rec) return Schema.TexValueGate(rec) and Schema.TexSource(rec) == "power" end },
        valPct = { d = 35, t = "int", min = 1, max = 99, label = "Percent",
            showIf = function(rec)
                return Schema.TexValueGate(rec) and (Schema.TexSource(rec) == "health"
                    or (Schema.TexR(rec, "texstate", "valUnit") or "pct") == "pct")
            end },
        valPts = { d = 50, t = "int", min = 1, max = 1000000, label = "Points",
            showIf = function(rec)
                return Schema.TexValueGate(rec) and Schema.TexSource(rec) == "power"
                    and Schema.TexR(rec, "texstate", "valUnit") == "points"
            end },
        timeOn = { d = false, t = "bool", label = "A look of its own under a time left",
            desc = "Under the time left you set, the picture takes this color and opacity.",
            showIf = function(rec) return Schema.TexTimeLook(rec) end },
        timeUnit = { d = "pct", t = "enum", values = { "pct", "sec" },
            labels = { pct = "A share of the time", sec = "Seconds" }, label = "Time left in",
            dep = { field = "timeOn" }, showIf = function(rec) return Schema.TexTimeLook(rec) end },
        timePct = { d = 30, t = "int", min = 1, max = 99, label = "Under this % left",
            dep = { { field = "timeOn" }, { field = "timeUnit", value = "pct" } },
            showIf = function(rec) return Schema.TexTimeLook(rec) end },
        timeSec = { d = 3, t = "num", min = 0.5, max = 60, step = 0.5, fmt = "%.1f", label = "Under this many seconds left",
            dep = { { field = "timeOn" }, { field = "timeUnit", value = "sec" } },
            showIf = function(rec) return Schema.TexTimeLook(rec) end },
        timeLen = { d = 0, t = "int", min = 0, max = 3600,
            labelFn = function(rec)
                local d = rec and rec.driver
                return (d and d.source == "spellCd") and "Full length of the cooldown (sec)" or "Full length of the aura (sec)"
            end, label = "It lasts (seconds)",
            desc = "Seconds need the full length, which the game does not tell addons.",
            dep = { { field = "timeOn" }, { field = "timeUnit", value = "sec" } },
            showIf = function(rec) return Schema.TexTimeLook(rec) and rec.driver and rec.driver.source ~= "rules" end },
        timeColor = { d = { 1, 0.25, 0.25, 1 }, t = "color", alpha = true, label = "Color under it",
            dep = { field = "timeOn" }, showIf = function(rec) return Schema.TexTimeLook(rec) end },
        -- the time text's own colour under up to four times left, in seconds: the
        -- countdown's formatter wears them, so no time and no length is read
        -- (solid: a colour inside a countdown text has no opacity)
        timeTextOn = { d = false, t = "bool", label = "Color the time text by time left", showIf = Schema.TexTimeText },
        timeText2Value = { d = 10, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g", label = "Threshold 2 value",
            showIf = function(r) return Schema.TexTimeStep(r, 1) end },
        timeText2Color = { d = { 0.95, 0.76, 0.31, 1 }, t = "color", label = "Threshold 2 text color",
            showIf = function(r) return Schema.TexTimeStep(r, 1) end },
        timeText3Value = { d = 5, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g", label = "Threshold 3 value",
            showIf = function(r) return Schema.TexTimeStep(r, 2) end },
        timeText3Color = { d = { 0.95, 0.40, 0.40, 1 }, t = "color", label = "Threshold 3 text color",
            showIf = function(r) return Schema.TexTimeStep(r, 2) end },
        timeText4Value = { d = 3, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g", label = "Threshold 4 value",
            showIf = function(r) return Schema.TexTimeStep(r, 3) end },
        timeText4Color = { d = { 1, 0.3, 0, 1 }, t = "color", label = "Threshold 4 text color",
            showIf = function(r) return Schema.TexTimeStep(r, 3) end },
        timeText5Value = { d = 1, t = "num", min = 0, max = 600, step = 0.1, fmt = "%g", label = "Threshold 5 value",
            showIf = function(r) return Schema.TexTimeStep(r, 4) end },
        timeText5Color = { d = { 1, 0, 0, 1 }, t = "color", label = "Threshold 5 text color",
            showIf = function(r) return Schema.TexTimeStep(r, 4) end },
        timeTextCount = { d = 1, t = "int", min = 1, max = 4, adds = "threshold", label = "Number of thresholds",
            showIf = function(r) return Schema.TexTimeStep(r, 1) end },
    } },
    -- A texture's texts on its picture: the aura's stack count and the time
    -- left (an aura's from its engine, a cooldown's and a rule's from a countdown).
    pictext = { push = true, inherit = true, kinds = { texture = true }, fields = {
        ptStkShow = { d = false, t = "bool", label = "Stack count text",
            showIf = function(rec) return Schema.TexAura(rec) end },
        ptStkSize = { d = 14, t = "int", min = 6, max = 48, label = "Stack text size", dep = { field = "ptStkShow" },
            showIf = function(rec) return Schema.TexAura(rec) end },
        ptStkColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Stack text color", dep = { field = "ptStkShow" },
            showIf = function(rec) return Schema.TexAura(rec) end },
        ptStkAnchor = { d = "BOTTOMRIGHT", t = "enum", values = POINTS, label = "Stack text position",
            dep = { field = "ptStkShow" }, showIf = function(rec) return Schema.TexAura(rec) end },
        ptStkX = { d = 0, t = "int", min = -100, max = 100, label = "Stack text X offset", dep = { field = "ptStkShow" },
            showIf = function(rec) return Schema.TexAura(rec) end },
        ptStkY = { d = 0, t = "int", min = -100, max = 100, label = "Stack text Y offset", dep = { field = "ptStkShow" },
            showIf = function(rec) return Schema.TexAura(rec) end },
        ptTimeShow = { d = false, t = "bool", label = "Time left text",
            showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeSize = { d = 16, t = "int", min = 6, max = 48, label = "Time text size", dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeColor = { d = { 1, 1, 1, 1 }, t = "color", alpha = true, label = "Time text color", dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeAnchor = { d = "CENTER", t = "enum", values = POINTS, label = "Time text position",
            dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeX = { d = 0, t = "int", min = -100, max = 100, label = "Time text X offset", dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeY = { d = 0, t = "int", min = -100, max = 100, label = "Time text Y offset", dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeDecimals = { d = false, t = "bool", label = "Tenths near the end", dep = { field = "ptTimeShow" }, showIf = function(rec) return not Schema.TexValue(rec) end },
        ptTimeDecTo = { d = 5, t = "int", min = 2, max = 60, label = "Tenths under (seconds)",
            dep = { { field = "ptTimeShow" }, { field = "ptTimeDecimals" } }, showIf = function(rec) return not Schema.TexValue(rec) end },
        -- both texts' face: the game's default when empty
        ptFont = { d = "", t = "text", font = true, label = "Text font", showIf = function(rec) return Schema.TexAnyText(rec) end },
        ptOutline = { d = "OUTLINE", t = "enum", values = { "NONE", "OUTLINE", "THICKOUTLINE" },
            labels = { NONE = "None", OUTLINE = "Outline", THICKOUTLINE = "Thick outline" }, label = "Text outline",
            showIf = function(rec) return Schema.TexAnyText(rec) end },
        ptShadow = { d = false, t = "bool", label = "Text shadow", showIf = function(rec) return Schema.TexAnyText(rec) end },
    } },
    -- A wheel's look (Bars\AD_Wheel.lua): it opens at the cursor, so it has no
    -- place, bar size or chrome of its own.
    wheel = { push = true, kinds = { wheel = true }, fields = {
        size = { d = 100, t = "int", min = 60, max = 160, step = 5, label = "Wheel size (%)" },
        names = { d = true, t = "bool", label = "Show names",
            desc = "Each spell's or item's name beside its icon." },
        cooldowns = { d = true, t = "bool", label = "Show cooldowns",
            desc = "A swipe over each icon while it is on cooldown." },
        counts = { d = true, t = "bool", label = "Show item counts",
            desc = "How many you carry, on items that stack, such as potions." },
    } },
    -- Bar glows (Bars\AD_BarGlow.lua): up to three, drawn around the bar. The
    -- aura or spell each one watches is the bar's own record
    -- (rec.driver.glows[k]), like Tracking; these are the look and the state.
    -- What it tracks is read off Glow when (an aura state or a spell state).
    -- Glows 2 and 3 are copies (Schema.BAR_GLOW_FIELDS). The kinds are
    -- Schema.BAR_GLOW_KINDS', every kind that draws a bar.
    glows = { push = true, inherit = false, kinds = Schema.BAR_GLOW_KIND_SET, fields = {
        barGlow = { d = false, t = "bool", label = "Glow",
            desc = "A glow around the bar, with a trigger of its own. Works in combat." },
        -- valueIf: Schema.BarGlowWhenIf, per glow (below)
        barGlowWhen = { d = "up", dk = { cooldown = "ready" }, t = "enum",
            values = { "casting", "up", "missing", "stacks", "ready", "recharging", "cooldown" },
            labels = { casting = "While casting", up = "While the aura is up", missing = "While the aura is missing",
                stacks = "At a stack count", ready = "Ready", recharging = "Recharging", cooldown = "On cooldown" },
            desc = "What lights it: an aura up, missing or at a stack count, or a spell Ready, Recharging or On cooldown.",
            label = "Glow when", dep = { field = "barGlow" } },
        barGlowStacks = { d = 2, t = "int", min = 1, max = 99, input = true, label = "From this many stacks",
            desc = "It glows while the aura has at least this many stacks.",
            dep = { { field = "barGlow" }, { field = "barGlowWhen", value = "stacks" } } },
        barGlowType = { d = "pixel", t = "enum", values = { "pixel", "autocast" }, labels = GLOW_STYLE_LABELS,
            label = "Glow style", dep = { field = "barGlow" } },
        barGlowColor = { d = { 0.95, 0.95, 0.32, 1 }, t = "color", alpha = true, label = "Glow color",
            dep = { field = "barGlow" } },
        barGlowCombatOnly = { d = false, t = "bool", label = "Glow only in combat",
            desc = "The glow waits for combat; out of combat the bar shows without it.",
            dep = { field = "barGlow" } },
        barGlowSpeed = { adv = "glow", d = 0.25, t = "num", min = 0.05, max = 1, label = "Glow speed",
            dep = { field = "barGlow" } },
        barGlowLines = { adv = "glow", d = 12, t = "int", min = 1, max = 40, label = "Glow lines",
            dep = { { field = "barGlow" }, { field = "barGlowType", value = "pixel" } } },
        barGlowThickness = { adv = "glow", d = 2, t = "int", min = 1, max = 20, label = "Glow thickness",
            desc = "In whole screen pixels.",
            dep = { { field = "barGlow" }, { field = "barGlowType", value = "pixel" } } },
        barGlowLength = { adv = "glow", d = 0, t = "int", min = 0, max = 40, label = "Glow line length (0 = auto)",
            dep = { { field = "barGlow" }, { field = "barGlowType", value = "pixel" } } },
        barGlowParticles = { adv = "glow", d = 8, t = "int", min = 1, max = 40, label = "Glow particles",
            dep = { { field = "barGlow" }, { field = "barGlowType", value = "autocast" } } },
        barGlowScale = { adv = "glow", d = 1, t = "num", min = 0.5, max = 2, label = "Glow size",
            dep = { { field = "barGlow" }, { field = "barGlowType", value = "autocast" } } },
        barGlowIntensity = { adv = "glow", d = 1, t = "num", min = 0.1, max = 1, label = "Glow intensity",
            dep = { field = "barGlow" } },
        barGlowXOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Glow X offset",
            desc = "Grows the glow past the bar's sides (below 0: inside), in screen pixels.",
            dep = { field = "barGlow" } },
        barGlowYOffset = { adv = "glow", d = 0, t = "int", min = -20, max = 20, label = "Glow Y offset",
            desc = "Grows the glow past the bar's top and bottom (below 0: inside), in screen pixels.",
            dep = { field = "barGlow" } },
        barGlowCount = { d = 1, t = "int", min = 1, max = 3, adds = "glow", label = "Number of glows" },
    } },
    -- Not pushable, like conditions. hiddenAlpha is the opacity for the state
    -- hides below; every kind it lists must honor it.
    behavior = { fields = {
        hideWhenReady = { d = false, t = "bool", kinds = BK_CD, label = "Hide when ready" },
        hideWhenFullCharges = { d = false, t = "bool", kinds = BK_CD, label = "Hide at full charges" },
        hideWhenInactive = { d = false, t = "bool", kinds = BK_TMSW, label = "Hide when inactive" },
        -- Swing bars: dim while the target is out of range of the bar's own
        -- spell, else its hand's usual one (Bars\AD_SwingRange.lua; the typed
        -- spell is rec.driver.rangeSpell).
        rangeDim = { d = false, t = "bool", kinds = { swing = true }, label = "Dim when out of range" },
        -- Only kinds with a state hide (ready, full charges, inactive); aura
        -- bars have none, as the engine hides the whole bar with the aura. On a
        -- cast bar, above 0 leaves the empty bar faintly visible between casts.
        hiddenAlpha = { d = 0, t = "num", min = 0, max = 1, kinds = { cooldown = true, timer = true, swing = true, cast = true, enchant = true, cdmbar = true, totembar = true }, label = "Hidden opacity" },
        -- Spell 61304 (the GCD), inverted readiness, exempt from the debounce.
        gcdMode = { d = false, t = "bool", kinds = BK_CD, label = "GCD tracker mode" },
        -- Resource bars: faded while the power sits where it rests, full or empty
        -- (Bars\AD_RestFade.lua).
        restFade = { d = false, t = "bool", kinds = BK_RES, label = "Fade when at rest" },
        restWhen = { d = "auto", t = "enum", values = { "auto", "full", "empty" }, kinds = BK_RES,
            labels = { auto = "Automatic", full = "Full", empty = "Empty" }, label = "At rest means",
            desc = "Automatic: full for mana, energy, focus, runes and essence, empty for the others.",
            dep = { field = "restFade" } },
        restAlpha = { d = 0.3, t = "num", min = 0, max = 1, kinds = BK_RES, label = "Opacity at rest",
            dep = { field = "restFade" } },
        restCombat = { d = false, t = "bool", kinds = BK_RES, label = "Fade in combat too", dep = { field = "restFade" } },
        -- A health bar's click area: a secure unit button over the bar that
        -- targets the unit, opens its menu and takes click-cast bindings, in
        -- combat too (Bars\AD_ClickUnit.lua). A party member's bar is a unit
        -- frame, so it starts on, unlike other new switches.
        clickable = { d = false, du = { party1 = true, party2 = true, party3 = true, party4 = true },
            t = "bool", kinds = BK_HP, label = "Clickable (target on click)" },
    } },
    frame = { fields = {
        strata = { adv = "frame", d = "MEDIUM", t = "enum",
            values = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }, label = "Frame strata" },
        level = { adv = "frame", d = 10, t = "int", min = 1, max = 100, label = "Frame level" },
    } },
    -- Anchoring (Core\AD_Anchor.lua). These field names are shared by every
    -- anchorable family: don't rename them here or add a second set.
    anchor = { fields = {
        anchorEnabled = { d = false, t = "bool", hidden = true, label = "Anchor this bar" },
        -- "nameplate" is the current target's nameplate; "action" / "cdm" the
        -- action bar button or Cooldown Manager icon holding the spell typed in
        -- anchorTargetFrame (bars only).
        anchorTargetKind = { d = "group", t = "enum", values = { "group", "bar", "icon", "layout", "frame", "nameplate", "mouse",
            "action", "cdm" },
            labels = { group = "Group", bar = "Bar", icon = "Icon", layout = "Layout", frame = "Named frame",
                nameplate = "Target's nameplate", mouse = "Mouse cursor", action = "Action bar button",
                cdm = "Cooldown Manager icon" },
            hidden = true, label = "Anchor to", dep = { field = "anchorEnabled" } },
        anchorTargetId = { d = 0, t = "id", hidden = true, label = "Anchor target" },
        anchorTargetFrame = { d = "", t = "text", hidden = true, label = "Anchor frame name" },
        -- anchors 2 to 4, tried in order after the first pick, before the own
        -- position: a pick value ("bar:12", "frame") and a frame's name
        -- (Core\AD_Anchor.lua Effective; rows: Options.AnchorListRows)
        anchorBackup1 = { d = "", t = "text", hidden = true, label = "Anchor 2" },
        anchorBackup1Frame = { d = "", t = "text", hidden = true, label = "Anchor 2 frame name" },
        anchorBackup2 = { d = "", t = "text", hidden = true, label = "Anchor 3" },
        anchorBackup2Frame = { d = "", t = "text", hidden = true, label = "Anchor 3 frame name" },
        anchorBackup3 = { d = "", t = "text", hidden = true, label = "Anchor 4" },
        anchorBackup3Frame = { d = "", t = "text", hidden = true, label = "Anchor 4 frame name" },
        anchorSrcPoint = { d = "TOP", t = "enum", values = BAR_ANCHORS,
            label = "My point", dep = { field = "anchorEnabled" } },
        -- The cursor is a point, so there is no target point to pick.
        anchorDstPoint = { d = "BOTTOM", t = "enum", values = BAR_ANCHORS,
            label = "Target point",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorOffsetX = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset X", dep = { field = "anchorEnabled" } },
        anchorOffsetY = { d = 0, t = "int", min = -2000, max = 2000,
            label = "Anchor offset Y", dep = { field = "anchorEnabled" } },
        -- A standing bar matches the target's height, its long side. Not on a
        -- nameplate: its size can be secret, and a resize would lay the bar out
        -- on a rect it may not read.
        anchorMatchWidth = { d = false, t = "bool", label = "Match target width (height if standing)",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "nameplate" },
                { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorMatchWidthAdjust = { d = 0, t = "int", min = -200, max = 200,
            label = "Match width adjust",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "nameplate" },
                { field = "anchorTargetKind", notValue = "mouse" }, { field = "anchorMatchWidth" } } },
        -- The short side, as width is the long one; same rules as above.
        anchorMatchHeight = { d = false, t = "bool", label = "Match target height (width if standing)",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "nameplate" },
                { field = "anchorTargetKind", notValue = "mouse" } } },
        anchorMatchHeightAdjust = { d = 0, t = "int", min = -200, max = 200,
            label = "Match height adjust",
            dep = { { field = "anchorEnabled" }, { field = "anchorTargetKind", notValue = "nameplate" },
                { field = "anchorTargetKind", notValue = "mouse" }, { field = "anchorMatchHeight" } } },
        -- Where a matched group starts and ends: its frame (which can shrink to
        -- the icons showing), or its icons' slots, outer edge to outer edge
        -- (Engine.IconsArea), the same whatever shows.
        anchorMeasure = { d = "frame", t = "enum", values = { "frame", "icons" },
            labels = { frame = "Its frame", icons = "Its icons" },
            labelsFn = function(rec)
                local g = NS.Store.Get(NS.Store.Resolve(rec, "anchor", "anchorTargetId") or 0)
                if g and NS.Store.IsBarGroup(g) then return { frame = "Its frame", icons = "Its bars" } end
            end,
            label = "Measure the group by",
            desc = "Its icons: this bar ends where the first and last icon end, and keeps that size while icons come and go.",
            dep = { { field = "anchorEnabled" },
                { field = "anchorTargetKind", value = "group", orShows = function(rec)
                    -- a backup may be the group
                    for i = 1, 3 do
                        local b = NS.Store.Resolve(rec, "anchor", "anchorBackup" .. i)
                        if type(b) == "string" and b:find("^group:") then return true end
                    end
                end },
                { field = "anchorMatchWidth", orShows = function(rec)
                    return NS.Store.Resolve(rec, "anchor", "anchorMatchHeight") == true
                end } } },
    } },
}

-- A bar's triggers on another spell or an aura (Bars\AD_BarTriggers.lua): the
-- icons' numbered slots (Core\AD_ExtTriggers.lua), each with an opacity, a
-- fill colour and a glow. Every field the bar's own: no default, no layout
-- value; the trigger's panel draws them (UI\AD_BarTriggersUI.lua).
do
    local f = {}
    local function P(t)
        t.noDefault, t.inherit, t.hidden, t.kinds = true, false, true, Schema.BAR_GLOW_KIND_SET
        return t
    end
    f.xtOrder = P({ d = "", t = "text", label = "Triggers order" })
    for k = 1, Schema.EXT_SLOTS do
        local pre = "xt" .. k
        f[pre .. "Kind"] = P({ d = "none", t = "enum", values = { "none", "spell", "aura", "while" }, label = "Trigger source" })
        f[pre .. "Spell"] = P({ d = 0, t = "id", label = "Trigger spell" })
        f[pre .. "Follow"] = P({ d = true, t = "bool", label = "Follow my rank" })
        f[pre .. "State"] = P({ d = "ready", t = "enum",
            values = { "ready", "recharge", "nocharges", "cooldown", "active", "missing" }, label = "Trigger state" })
        f[pre .. "Unit"] = P({ d = "player", t = "enum", values = { "player", "target", "focus", "pet" },
            label = "Trigger unit" })
        f[pre .. "Conds"] = P({ d = "", t = "text", label = "Trigger conditions" })
        f[pre .. "All"] = P({ d = false, t = "bool", label = "Every condition" })
        f[pre .. "AlphaOn"] = P({ d = false, t = "bool", label = "Opacity while it holds" })
        f[pre .. "Alpha"] = P({ d = 0, t = "num", min = 0, max = 1, label = "Opacity" })
        f[pre .. "FillOn"] = P({ d = false, t = "bool", label = "Fill color while it holds" })
        f[pre .. "FillColor"] = P({ d = { 0.85, 0.2, 0.2, 1 }, t = "color", alpha = true, label = "Fill color" })
        f[pre .. "Glow"] = P({ d = false, t = "bool", label = "Glow while it holds" })
        f[pre .. "GlowType"] = P({ d = "pixel", t = "enum", values = { "pixel", "autocast" }, label = "Glow style" })
        f[pre .. "GlowColor"] = P({ d = { 0.95, 0.95, 0.32, 1 }, t = "color", alpha = true, label = "Glow color" })
    end
    Schema.bar.states = { inherit = false, kinds = Schema.BAR_GLOW_KIND_SET, fields = f }
end

-- Glow when's choices for glow k: the states of what it tracks (the kind of
-- thing its Glow when holds; Track switches it). Aura states need the aura
-- engine (missing: also the one that shows a look only while an aura is gone);
-- Recharging needs a spell with charges, or is the saved pick (the card notes it).
-- While casting is a castbar's own.
function Schema.BarGlowWhenIf(k)
    local suf = (k > 1) and tostring(k) or ""
    local function Spell(r)
        local Store = NS.Store
        local w = Store and Store.Resolve(r, "glows", "barGlowWhen" .. suf) or "up"
        return w == "ready" or w == "recharging" or w == "cooldown", w
    end
    return {
        casting = function(r) return not Spell(r) and Schema.AllCast(r) end,
        up = function(r) return not Spell(r) and Schema.BarGlowAuraOK(false) end,
        missing = function(r) return not Spell(r) and Schema.BarGlowAuraOK(true) end,
        stacks = function(r) return not Spell(r) and Schema.BarGlowAuraOK(true) end,
        ready = function(r) return Spell(r) and Schema.BarGlowCdOK(r, false, k) end,
        recharging = function(r)
            local spell, w = Spell(r)
            return spell and (w == "recharging" or Schema.BarGlowCdOK(r, true, k))
        end,
        cooldown = function(r) return Spell(r) and Schema.BarGlowCdOK(r, false, k) end,
    }
end
Schema.bar.glows.fields.barGlowWhen.valueIf = Schema.BarGlowWhenIf(1)

-- Bar glows 2 and 3: glow 1's fields again, numbered, shown once the bar has
-- that many (barGlowCount, the "+ Add glow" row).
Schema.BAR_GLOW_SLOTS = 3
Schema.BAR_GLOW_FIELDS = {
    "barGlow", "barGlowWhen", "barGlowStacks", "barGlowType", "barGlowColor", "barGlowCombatOnly",
    "barGlowSpeed", "barGlowLines", "barGlowThickness", "barGlowLength", "barGlowParticles",
    "barGlowScale", "barGlowIntensity", "barGlowXOffset", "barGlowYOffset",
}
-- a function, so its working locals stay out of this file's main chunk
function Schema.NumberBarGlows()
    local fields = Schema.bar.glows.fields
    local isGlow = {}
    for _, name in ipairs(Schema.BAR_GLOW_FIELDS) do isGlow[name] = true end
    local function copy(v)
        if type(v) ~= "table" then return v end
        local t = {}
        for k, x in pairs(v) do t[k] = copy(x) end
        return t
    end
    for k = 2, Schema.BAR_GLOW_SLOTS do
        local suf = tostring(k)
        local function own(d)
            local t = copy(d)
            if isGlow[t.field] then t.field = t.field .. suf end
            return t
        end
        local function shown(rec)
            local Store = NS.Store
            return Store ~= nil and (Store.Resolve(rec, "glows", "barGlowCount") or 1) >= k
        end
        for _, name in ipairs(Schema.BAR_GLOW_FIELDS) do
            local src = fields[name]
            local def = {}
            for key, v in pairs(src) do def[key] = v end
            def.d = copy(src.d)
            def.dk = copy(src.dk)
            local lbl = src.label or name
            def.label = (lbl == "Glow") and ("Glow " .. suf) or lbl:gsub("^Glow ", "Glow " .. suf .. " ", 1)
            if src.dep and src.dep.field then
                def.dep = own(src.dep)
            elseif src.dep then
                def.dep = {}
                for i, d in ipairs(src.dep) do def.dep[i] = own(d) end
            end
            def.showIf = shown
            if name == "barGlowWhen" then def.valueIf = Schema.BarGlowWhenIf(k) end
            fields[name .. suf] = def
        end
    end
end
Schema.NumberBarGlows()

-- An aura stack bar takes Bar, Banded or Segmented: pips and icons need a count
-- it cannot read; banded and segments need the stack window (not on 12.1.0,
-- where every stack bar is banded already). Banded is an aura bar's only. A
-- ring is one fill or segments: pips and icons stand in a row.
do
    local st = Schema.bar.stacklook.fields.style
    st.valueIf = {
        pips = function(r) return r == nil or (r.barKind ~= "aura" and Schema.NotRing(r)) end,
        icons = function(r) return r == nil or (r.barKind ~= "aura" and Schema.NotRing(r)) end,
        banded = function(r) return r == nil or (r.barKind == "aura" and NS.AuraAppWindow == true) end,
        segmented = function(r) return r == nil or r.barKind ~= "aura" or NS.AuraAppWindow == true end,
    }
end

-- Per Spell looks 2 to 6: spell 1's fields again, numbered, shown once the
-- castbar has that many (castSpellCount, the "+ Add spell" row).
Schema.CAST_SPELL_SLOTS = 6
Schema.CAST_SPELL_FIELDS = { "castSpell", "castSpellID", "castSpellColorOn", "castSpellColor", "castSpellTex",
    "castSpellTicks", "castSpellTickCount", "castSpellTickPos" }
function Schema.NumberCastSpells()
    local fields = Schema.bar.cast.fields
    local own = {}
    for _, name in ipairs(Schema.CAST_SPELL_FIELDS) do own[name] = true end
    for k = 2, Schema.CAST_SPELL_SLOTS do
        local suf = tostring(k)
        local function shown(rec)
            local Store = NS.Store
            return Schema.PlayerCast(rec) and Store ~= nil
                and (Store.Resolve(rec, "cast", "castSpellCount") or 1) >= k
        end
        for _, name in ipairs(Schema.CAST_SPELL_FIELDS) do
            local src, def = fields[name], {}
            for key, v in pairs(src) do def[key] = v end
            if type(src.d) == "table" then
                def.d = {}
                for i, x in ipairs(src.d) do def.d[i] = x end
            end
            if name == "castSpell" then def.label = "Spell " .. suf end
            if src.dep then
                def.dep = {}
                for key, v in pairs(src.dep) do def.dep[key] = v end
                if own[def.dep.field] then def.dep.field = def.dep.field .. suf end
            end
            def.showIf = shown
            fields[name .. suf] = def
        end
    end
end
Schema.NumberCastSpells()

-- Item marks 2 to 4: mark 1's fields again, numbered, shown once the resource
-- bar has that many (itemMarkCount, the "+ Add item mark" row).
Schema.ITEM_MARK_SLOTS = 4
Schema.ITEM_MARK_FIELDS = { "itemMarkItems", "itemMarkAmount", "itemMarkIcon", "itemMarkAlways" }
function Schema.ItemMarkShown(rec, k)
    local Store = NS.Store
    if not (rec and Store and rec.barKind == "resource") then return false end
    return (tonumber(Store.Resolve(rec, "ticks", "itemMarkCount")) or 0) >= k
end
-- An added item mark shows its icon: the cost icons' size and side apply.
function Schema.ItemMarkIconOn(rec)
    local Store = NS.Store
    for k = 1, Schema.ITEM_MARK_SLOTS do
        if not Schema.ItemMarkShown(rec, k) then return false end
        if Store.Resolve(rec, "ticks", "itemMarkIcon" .. ((k == 1) and "" or tostring(k))) == true then return true end
    end
    return false
end
function Schema.NumberItemMarks()
    local fields = Schema.bar.ticks.fields
    for k = 2, Schema.ITEM_MARK_SLOTS do
        local suf = tostring(k)
        for _, name in ipairs(Schema.ITEM_MARK_FIELDS) do
            local src, def = fields[name], {}
            for key, v in pairs(src) do def[key] = v end
            if name == "itemMarkItems" then def.label = "Item mark " .. suf .. " (item IDs)" end
            def.showIf = function(r) return Schema.ItemMarkShown(r, k) end
            fields[name .. suf] = def
        end
    end
end
Schema.NumberItemMarks()


-- A resource bar with a States row that marks its spells' cost.
function Schema.HasCostMarks(rec)
    local CRm = NS.Bars and NS.Bars.ResColor
    return CRm ~= nil and CRm.HasMarks ~= nil and CRm.HasMarks(rec) == true
end

-- The gates behind Glow when's choices. Aura states need the aura engine
-- (missing: also the one that can show a look only while an aura is gone).
-- Spell states run on every glow bar for any spell (a cooldown bar's own, or
-- one picked); Recharging needs glow k's spell to have charges.
function Schema.BarGlowAuraOK(missing)
    local DA = NS.DriverAura
    if not (DA and DA.IsAvailable and DA.IsAvailable() == true) then return false end
    if missing then return DA.EraserAvailable ~= nil and DA.EraserAvailable() == true end
    return true
end
function Schema.BarGlowCdOK(rec, charges, k)
    if not (rec and Schema.bar.glows.kinds[rec.barKind]) then return false end
    if not charges then return true end
    local G = NS.Bars and NS.Bars.Glow
    return G ~= nil and G.SpellHasCharges ~= nil and G.SpellHasCharges(rec, k or 1) == true
end

Schema.layout = {
    -- Conditions live on rec.c; pos and members are store-level identity. Mouse
    -- tier for the layout's icons ("inherit" defers to Settings).
    mouse = { fields = {
        clickThrough = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            label = "Click-through" },
        pingable = { d = "inherit", t = "enum", values = { "inherit", "on", "off" },
            label = "Pingable", desc = PING_DESC },
        showTooltip = { d = "inherit", t = "enum", values = { "inherit", "on", "off", "edit" },
            labels = { inherit = "Inherit", on = "On", off = "Off", edit = "Only while this window is open" },
            label = "Show tooltips" },
    } },
}

-- Iterates (section, key, def) over a family, sorted so the order is stable.
function Schema.Fields(family)
    local fam = Schema[family]
    local secs = {}
    for name in pairs(fam) do secs[#secs + 1] = name end
    table.sort(secs)
    local si, keys, ki, cur = 0, nil, 0, nil
    return function()
        while true do
            if cur and keys and ki < #keys then
                ki = ki + 1
                return cur, keys[ki], fam[cur].fields[keys[ki]]
            end
            si = si + 1
            cur = secs[si]
            if not cur then return nil end
            keys, ki = {}, 0
            for k in pairs(fam[cur].fields or {}) do keys[#keys + 1] = k end
            table.sort(keys)
        end
    end
end

-- Layout tier: may a field take its layout's value when the record has none? A
-- section opts in with inherit = true; a field's own inherit flag overrides its
-- section's either way. Store.Resolve asks this, and the layout editor lists
-- every field that answers true, so a new look joins by setting the flag.
function Schema.Inherits(def, sectionDef)
    if def == nil then return false end
    if def.inherit ~= nil then return def.inherit == true end
    return sectionDef ~= nil and sectionDef.inherit == true
end

function Schema.Applies(def, sectionDef, kind, mode)
    local k = (def and def.kinds) or (sectionDef and sectionDef.kinds)
    if k and not (kind ~= nil and k[kind] == true) then return false end
    local m = (def and def.modes) or (sectionDef and sectionDef.modes)
    if m and mode ~= nil and m[mode] ~= true then return false end
    -- A nil mode passes the modes gate (icons, groups, legacy bar kinds and
    -- PushToAll targets have none). kindModes limits one kind to some modes and
    -- leaves the others alone, e.g. aura thresholds in duration mode only.
    local km = (def and def.kindModes) or (sectionDef and sectionDef.kindModes)
    if km and kind ~= nil and mode ~= nil and km[kind] and km[kind][mode] ~= true then
        return false
    end
    return true
end

-- A glow's Speed puts itself back in one click (the editor's Default button):
-- resetTo is its default, the game's own pace for the game's glows. Every
-- Intensity row says what it does to a Button glow (Factory.GlowSolid).
do
    local solid = { desc = "A Button glow is solid at 100%. Any lower and the icon shows through it." }
    for _, sec in pairs(Schema.icon) do
        if type(sec) == "table" and type(sec.fields) == "table" then
            for name, def in pairs(sec.fields) do
                if type(def) == "table" and type(name) == "string" and name:find("GlowSpeed", 1, true)
                    and type(def.d) == "number" then
                    def.resetTo = def.d
                end
                if type(def) == "table" and type(name) == "string" and name:find("GlowIntensity", 1, true) then
                    def.desc = solid.desc
                end
            end
        end
    end
end
