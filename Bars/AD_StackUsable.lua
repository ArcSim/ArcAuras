-- AD_StackUsable: a charge bar's stack text in a color of its own while its spell can't be used.
-- Whether a spell can be used is plain in combat; an answer the game hides goes into its own picker.
-- Bars\AD_Bars.lua calls SU.Styled each time it styled the texts, and SU.Release.
local ADDON, NS = ...
local Bars = NS.Bars
local K = Bars and Bars.Kit
if not K then return end
local R = K.R
local Events = NS.Events

local SU = {}
Bars.StackUsable = SU

SU.KEY = "adstackusable"
-- while power moves out of combat, at most this often
SU.GAP = 0.25
SU.EVENTS = { SPELL_UPDATE_USABLE = false, SPELL_UPDATE_CHARGES = false, PLAYER_TARGET_CHANGED = true }
SU.on = {}    -- [barId] = the entry of each bar that asks

function SU.Wants(e)
    return e.kind == "cooldown" and e.isCharge == true and not e.isPreview
        and R(e.rec, "text", "stkUnusable") == true and R(e.rec, "text", "stkShow") ~= false
end

local function Write(e, r, g, b, a)
    local t = e.shell.texts
    if t.stk then t.stk:SetTextColor(r, g, b, a) end
    if t.stkMax then t.stkMax:SetTextColor(r, g, b, a) end
end

function SU.Paint(e)
    local sid = NS.Store.RecordSpellID(e.rec.driver)
    if not sid then return end
    local usable = C_Spell.IsSpellUsable(sid)
    if issecretvalue and issecretvalue(usable) then
        e.suLast = nil
        if NS.Caps.OK(usable, "Toggle") then
            Write(e, C_CurveUtil.EvaluateColorFromBoolean(usable, e.suYes, e.suNo):GetRGBA())
        end
        return
    end
    usable = usable == true
    if e.suLast == usable then return end
    e.suLast = usable
    Write(e, (usable and e.suYes or e.suNo):GetRGBA())
end

function SU.PaintAll()
    for _, e in pairs(SU.on) do SU.Paint(e) end
end

function SU.SyncEvents()
    local want = next(SU.on) ~= nil
    if want == (SU.armed == true) then return end
    SU.armed = want
    for ev, urgent in pairs(SU.EVENTS) do
        if want then
            Events.On(ev, SU.KEY, function() Events.CoalesceCapped(SU.KEY, SU.PaintAll, SU.GAP, urgent) end)
        else
            Events.Off(ev, SU.KEY)
        end
    end
end

-- The texts were just styled in the stack color.
function SU.Styled(e)
    if not SU.Wants(e) then return SU.Release(e) end
    local c = R(e.rec, "text", "stkColor") or { 0.95, 0.97, 1, 1 }
    local n = R(e.rec, "text", "stkUnusableColor") or { 1, 0.4, 0.4, 1 }
    e.suYes, e.suNo = CreateColor(c[1], c[2], c[3], c[4] or 1), CreateColor(n[1], n[2], n[3], n[4] or 1)
    e.suLast = nil
    SU.on[e.rec.id] = e
    SU.SyncEvents()
    SU.Paint(e)
end

function SU.Release(e)
    if SU.on[e.rec.id] ~= e then return end
    SU.on[e.rec.id] = nil
    SU.SyncEvents()
end
