-- AD_IconPings: a ping on a spell, item or trinket icon pings what it shows,
-- as on the game's own Cooldown Manager.
-- The game looks for frames with the "ping-receiver" attribute under the
-- cursor and never asks about the mouse, so a click-through icon takes pings
-- too. A receiver that says it is not pingable blocks the ping; one without the
-- attribute lets it through to the world. So an icon that takes no pings, or
-- that nobody can see, carries no attribute.
-- Called from AD_Factory: Sync by ApplyMouse, Refresh by the two opacity writers.

local ADDON, NS = ...
local Store = NS.Store

local IP = {}
NS.IconPings = IP

IP.ATTR = "ping-receiver"

local function Yes() return true end
-- the game reads the ping's type off the cooldown itself: no wheel to pick from
local function No() return false end

-- What the icon shows at the moment of the ping: the rank or override its
-- driver tracks, the item it holds, the trinket worn in its slot.
local function TargetInfo(self)
    local info = {}
    local rec = Store.Get(self._adRecId)
    if not rec then return info end
    if rec.kind == "spell" then
        info.spellID = self._adEffSid or Store.RecordSpellID(rec.driver)
    elseif NS.DriverCooldown then
        info.itemID = NS.DriverCooldown.HeldItem(rec)
    end
    return info
end

local function Wire(f)
    f._adPingWired = true
    Mixin(f, PingableTypeMixin)
    f.GetIsPingable = Yes
    f.GetAllowRadialWheel = No
    f.GetTargetInfo = TargetInfo
end

-- Whether the icon's own settings let it take pings.
function IP.Wants(rec)
    return PingableTypeMixin ~= nil and rec ~= nil
        and NS.Schema.icon.mouse.fields.pingable.kinds[rec.kind] == true
        and Store.Resolve(rec, "appearance", "forceHideIcon") ~= true
        and Store.MouseOn(rec, "pingable")
end

-- The attribute follows what is on screen: gone while a state, its stock or a
-- condition draws the icon at nothing, written only when that turns.
function IP.Refresh(f)
    local on = f._adPingOn == true and not f._adFadedOut and (f._adArtAlpha or 1) > 0
    if (f._adPingLive == true) == on then return end
    f._adPingLive = on
    if on then
        f:SetAttribute(IP.ATTR, true)
    else
        f:ClearAttribute(IP.ATTR)
    end
end

function IP.Sync(f, rec)
    f._adPingOn = not f._adCondBlocked and IP.Wants(rec)
    if f._adPingOn and not f._adPingWired then Wire(f) end
    IP.Refresh(f)
end

-- A released icon's frame waits hidden for its record to come back.
function IP.Drop(f)
    f._adPingOn = false
    IP.Refresh(f)
end
