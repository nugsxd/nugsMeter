--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Specs.lua
-- Which spec somebody plays, for the compare window.
--
-- The meter's own data carries a spec icon, but it is always a secret: it can be put
-- on the screen, never read. So a spec is known only for you and for group members the
-- game lets us inspect, which means nearby and out of combat. Anyone else's stays
-- unknown, and the window says so.
--
-- Nothing is asked unless the compare window is open, and then only about the players
-- it needs, one at a time.
--
-- WoW Forever has one spec per class as far as inspecting goes, so there it is off
-- (NM.SPECS false) and players are matched by class.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

NM.SPECS = NM.ClientFolder() ~= "_forever_"

local ASK_EVERY = 0.6       -- seconds between questions
local GIVE_UP   = 2         -- and how long one may go unanswered
local TRIES     = 3

local known = {}            -- guid -> spec id
local tries = {}
local wanted = {}           -- guid -> true
local asking, askedAt = nil, 0

local info = _G.C_SpecializationInfo or {}
local GetSpec     = info.GetSpecialization or _G.GetSpecialization
local GetInfo     = info.GetSpecializationInfo or _G.GetSpecializationInfo
local GetInfoByID = info.GetSpecializationInfoByID or _G.GetSpecializationInfoByID
local GetInspect  = info.GetInspectSpecialization or _G.GetInspectSpecialization

local function Mine()
    if not (GetSpec and GetInfo) then return nil end
    local ok, index = pcall(GetSpec)
    if not ok or not index then return nil end
    local okID, id = pcall(GetInfo, index)
    id = okID and NM.Plain(id) or nil
    return id ~= 0 and id or nil
end

-- A spec id, or nil when it is not known.
function NM.SpecOf(guid)
    if not NM.SPECS or not guid then return nil end
    if guid == UnitGUID("player") then return Mine() end
    return known[guid]
end

function NM.SpecName(id)
    if not id or not GetInfoByID then return nil end
    local ok, _, name = pcall(GetInfoByID, id)
    return ok and name or nil
end

local function UnitFor(guid)
    local prefix, count = "party", 4
    if IsInRaid() then prefix, count = "raid", 40 end
    for i = 1, count do
        if NM.Plain(UnitGUID(prefix .. i)) == guid then return prefix .. i end
    end
end

-- `guids` is a list. Replaces whoever was wanted before.
function NM.WantSpecs(guids)
    wipe(wanted)
    if not NM.SPECS then return end
    local me = UnitGUID("player")
    for _, guid in ipairs(guids) do
        if guid ~= me and not known[guid] then wanted[guid] = true end
    end
end

-- The window was opened: ask afresh, since people change spec between fights.
function NM.ForgetSpecs()
    wipe(tries)
    wipe(known)
end

-- Called while the compare window is open. Asks about the next player, if it is time.
function NM.AskSpecs()
    if not next(wanted) or InCombatLockdown() or not (NotifyInspect and CanInspect) then return end
    -- The player's own inspect window uses the same single answer; leave it alone.
    if InspectFrame and InspectFrame:IsShown() then return end
    local now = GetTime()
    if now - askedAt < (asking and GIVE_UP or ASK_EVERY) then return end
    asking = nil
    for guid in pairs(wanted) do
        local unit = (tries[guid] or 0) < TRIES and UnitFor(guid)
        if unit and CanInspect(unit) then
            tries[guid] = (tries[guid] or 0) + 1
            asking, askedAt = guid, now
            NotifyInspect(unit)
            return
        end
    end
    askedAt = now
end

if NM.SPECS then
    local events = CreateFrame("Frame")
    events:RegisterEvent("INSPECT_READY")
    events:SetScript("OnEvent", function(_, _, arg1)
        -- Answers to anybody's question are worth keeping, not only to ours.
        local guid = NM.Plain(arg1)
        local unit = guid and GetInspect and UnitFor(guid)
        if not unit then return end
        local ok, id = pcall(GetInspect, unit)
        id = ok and NM.Plain(id) or nil
        if id and id > 0 then
            known[guid] = id
            wanted[guid] = nil
        end
        if asking == guid then asking = nil end
        NM.RefreshCompare()
    end)
end
