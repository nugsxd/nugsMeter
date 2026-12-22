--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Data.lua
-- Everything that touches C_DamageMeter, plus the sample fight the settings
-- preview draws.
--
-- A segment is "current", "overall", or a sessionID from GetAvailableCombatSessions.
-- Every read is pcall'd: the session getters refuse a secret ARGUMENT from addon
-- code (SecretArguments = AllowedWhenUntainted), and an id that the game has
-- since dropped must read as "no data", not as an error on every redraw.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local Data = {}
NM.Data = Data

local ST = (Enum and Enum.DamageMeterSessionType) or {}
local OVERALL = ST.Overall or 0
local CURRENT = ST.Current or 1

local function API() return _G.C_DamageMeter end

function Data.Available()
    local api = API()
    if not (api and api.GetCombatSessionFromType) then
        return false, "This client has no damage meter."
    end
    if api.IsDamageMeterAvailable then
        local ok, available, reason = pcall(api.IsDamageMeterAvailable)
        if ok and available == false then
            return false, (type(reason) == "string" and reason ~= "") and reason
                          or "The damage meter is not available right now."
        end
    end
    return true
end

-- Past fights, newest first.
function Data.Sessions()
    local api = API()
    local out = {}
    if not (api and api.GetAvailableCombatSessions) then return out end
    local ok, list = pcall(api.GetAvailableCombatSessions)
    if not ok or type(list) ~= "table" then return out end
    for i = #list, 1, -1 do
        out[#out + 1] = list[i]
    end
    return out
end

local function SessionEntry(id)
    for _, s in ipairs(Data.Sessions()) do
        if s.sessionID == id then return s end
    end
end

function Data.SegmentExists(seg)
    if seg == "current" or seg == "overall" then return true end
    return SessionEntry(seg) ~= nil
end

local function FightName(s)
    local name = s and s.name
    if type(name) ~= "string" or name == "" or NM.IsSecret(name) then
        return "Fight " .. tostring(s and s.sessionID or "?")
    end
    return name
end

function Data.SegmentLabel(seg)
    if seg == "current" then return "Current" end
    if seg == "overall" then return "Overall" end
    local s = SessionEntry(seg)
    return s and FightName(s) or "Old fight"
end

-- The order the mouse wheel walks: Current, then fights newest to oldest, then
-- Overall at the far end.
function Data.SegmentOrder()
    local order = { "current" }
    for _, s in ipairs(Data.Sessions()) do order[#order + 1] = s.sessionID end
    order[#order + 1] = "overall"
    return order
end

function Data.SegmentMenu()
    local items = {
        { key = "current", label = "Current fight" },
        { key = "overall", label = "Overall" },
    }
    local sessions = Data.Sessions()
    if #sessions > 0 then items[#items + 1] = { divider = true } end
    for _, s in ipairs(sessions) do
        local d = NM.Plain(s.durationSeconds)
        items[#items + 1] = {
            key = s.sessionID,
            label = FightName(s) .. (d and ("  |cff888888" .. Data.Clock(d) .. "|r") or ""),
        }
    end
    return items
end

function Data.Clock(seconds)
    seconds = math.floor((seconds or 0) + 0.5)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return ("%d:%02d:%02d"):format(h, m, s)
    end
    return ("%d:%02d"):format(m, s)
end

--------------------------------------------------------------------------------
-- The leftover fight after a login
--
-- The game saves its fights to disk, so after a login "Current" is still the last
-- fight from before the logout, with its clock counting the time spent offline and
-- its per-second numbers divided by that. Until a new fight begins, Current
-- therefore reads as empty. Nothing is deleted: this only changes what is shown.
--
-- The new fight is recognised by its clock: shorter than the leftover's. The combat
-- event alone is too early, the game may not have started the new fight yet, so
-- after it the clock gets ROLL_WAIT seconds before Current is shown regardless.
--------------------------------------------------------------------------------
local ROLL_WAIT = 2
local held, heldClock, heldUntil = false, nil, nil

local function CurrentClock()
    local api = API()
    if not (api and api.GetSessionDurationSeconds) then return nil end
    local ok, d = pcall(api.GetSessionDurationSeconds, CURRENT)
    return ok and NM.Plain(d) or nil
end

function Data.HoldCurrent()
    held, heldClock, heldUntil = true, CurrentClock(), nil
end

function Data.ReleaseCurrent()
    held, heldClock, heldUntil = false, nil, nil
end

function Data.OnCombatStart()
    if held then heldUntil = GetTime() + ROLL_WAIT end
end

local function CurrentIsLeftover()
    if not held then return false end
    local d = CurrentClock()
    if (d and heldClock and d < heldClock) or (heldUntil and GetTime() >= heldUntil) then
        Data.ReleaseCurrent()
        return false
    end
    heldClock = d or heldClock
    return true
end

-- Plain seconds or nil. The duration getter takes only a session TYPE, so a past
-- fight's length comes from the session list.
function Data.Duration(seg)
    local api = API()
    if not api then return nil end
    if seg == "current" and CurrentIsLeftover() then return nil end
    if seg == "current" or seg == "overall" then
        if not api.GetSessionDurationSeconds then return nil end
        local ok, d = pcall(api.GetSessionDurationSeconds, seg == "current" and CURRENT or OVERALL)
        return ok and NM.Plain(d) or nil
    end
    local s = SessionEntry(seg)
    return s and NM.Plain(s.durationSeconds) or nil
end

-- The session table for a segment and view, or nil.
function Data.Read(seg, viewType)
    local api = API()
    if not api then return nil end
    if seg == "current" and CurrentIsLeftover() then return nil end
    local ok, session
    if seg == "current" then
        ok, session = pcall(api.GetCombatSessionFromType, CURRENT, viewType)
    elseif seg == "overall" then
        ok, session = pcall(api.GetCombatSessionFromType, OVERALL, viewType)
    elseif type(seg) == "number" and api.GetCombatSessionFromID then
        ok, session = pcall(api.GetCombatSessionFromID, seg, viewType)
    end
    if ok and type(session) == "table" then return session end
    return nil
end

-- True when this session's numbers may be computed with (percentages, sorting).
-- The game flips every value at once, so one source answers for all of them.
function Data.IsPlain(session)
    if not session then return false end
    if session.sample then return true end
    if NM.IsSecret(session.totalAmount) then return false end
    local src = session.combatSources and session.combatSources[1]
    if src and (NM.IsSecret(src.totalAmount) or NM.IsSecret(src.name)) then return false end
    return true
end

function Data.ValuesArePlain()
    local s = Data.Read("current", 0)
    if not s or not s.combatSources or #s.combatSources == 0 then return true end
    return Data.IsPlain(s)
end

--------------------------------------------------------------------------------
-- Who a row is, in a form that survives the next read.
--
-- The breakdown getter needs a GUID (or a creature id) it is allowed to pass in,
-- i.e. a plain one. Mid-fight the GUID can be secret, and then there are two ways
-- left: your own row (UnitGUID("player") is always plain), or the row's position,
-- which is good enough to pick the same player back out once the fight ends and
-- everything turns plain again.
--------------------------------------------------------------------------------
function Data.Identify(src, index)
    local who = {
        index    = index,
        isLocal  = NM.Plain(src.isLocalPlayer) and true or false,
        class    = NM.Plain(src.classFilename),
        name     = src.name,                 -- may be secret; display only
        recap    = NM.Plain(src.deathRecapID),
    }
    local guid = NM.Plain(src.sourceGUID)
    if guid and guid ~= "" then who.guid = guid end
    local cid = NM.Plain(src.sourceCreatureID)
    if cid and cid ~= 0 then who.creatureID = cid end
    if who.isLocal and not who.guid then who.guid = UnitGUID("player") end
    return who
end

-- Re-reads the session and returns the current row for `who`, if it can be found.
function Data.Find(session, who)
    local sources = session and session.combatSources
    if not sources then return nil end
    for i, src in ipairs(sources) do
        if who.isLocal and NM.Plain(src.isLocalPlayer) then return src, i end
        local guid = NM.Plain(src.sourceGUID)
        if who.guid and guid and guid == who.guid then return src, i end
    end
    local src = who.index and sources[who.index]
    if src and Data.IsPlain(session) then
        -- Only trusted when the class still matches; otherwise the order moved.
        if not who.class or NM.Plain(src.classFilename) == who.class then
            return src, who.index
        end
    end
    return nil
end

-- Spell breakdown for one row. Returns the source table, or nil and the reason.
function Data.Breakdown(seg, viewType, who)
    local api = API()
    if not (api and api.GetCombatSessionSourceFromType) then
        return nil, "This client has no spell breakdown."
    end
    if seg == "current" and CurrentIsLeftover() then return nil, "Waiting for combat" end

    local guid, cid = who.guid, who.creatureID
    if not guid and not cid then
        -- Look the row up again: once the fight is over its GUID is plain.
        local session = Data.Read(seg, viewType)
        if session and Data.IsPlain(session) then
            local src = Data.Find(session, who)
            if src then
                guid = NM.Plain(src.sourceGUID)
                cid = NM.Plain(src.sourceCreatureID)
                if guid == "" then guid = nil end
                if cid == 0 then cid = nil end
                who.guid, who.creatureID = guid, cid
                who.name = src.name
            end
        end
    end
    if not guid and not cid then
        return nil, InCombatLockdown() and "Spells for other players show as soon as combat ends."
                    or "No spell detail for this row."
    end

    local ok, result
    if seg == "current" then
        ok, result = pcall(api.GetCombatSessionSourceFromType, CURRENT, viewType, guid, cid)
    elseif seg == "overall" then
        ok, result = pcall(api.GetCombatSessionSourceFromType, OVERALL, viewType, guid, cid)
    elseif type(seg) == "number" and api.GetCombatSessionSourceFromID then
        ok, result = pcall(api.GetCombatSessionSourceFromID, seg, viewType, guid, cid)
    end
    if ok and type(result) == "table" then return result end
    return nil, "No spell detail for this fight."
end

--------------------------------------------------------------------------------
-- Sample fight for the settings preview. Plain values, so the preview shows the
-- percentages too: what you are styling is the after-the-pull look, which is the
-- one people read.
--------------------------------------------------------------------------------
local SAMPLE = {
    { "Thraxis",   "DEMONHUNTER", 1247 * 1000 * 2.1 },
    { "Ellowyn",   "MAGE",        1247 * 1000 * 1.92 },
    { "Brannoc",   "WARRIOR",     1247 * 1000 * 1.71 },
    { "Seyra",     "HUNTER",      1247 * 1000 * 1.55 },
    { "Moonpetal", "DRUID",       1247 * 1000 * 1.38 },
    { "Kazdrin",   "SHAMAN",      1247 * 1000 * 1.21 },
    { "Velithra",  "PRIEST",      1247 * 1000 * 0.84 },
    { "Oswin",     "PALADIN",     1247 * 1000 * 0.62 },
    { "Nyx",       "ROGUE",       1247 * 1000 * 0.55 },
    { "Gorrim",    "DEATHKNIGHT", 1247 * 1000 * 0.41 },
}

local SAMPLE_SECONDS = 214

function Data.Sample(viewType)
    local view = NM.ViewInfo(viewType)
    local sources, total = {}, 0
    local myClass = select(2, UnitClass("player"))
    for i, s in ipairs(SAMPLE) do
        local amount = view.deaths and 1
                       or (view.noPerSecond and (12 - i)) or math.floor(s[3])
        local src = {
            name = s[1], classFilename = s[2],
            totalAmount = amount,
            amountPerSecond = view.noPerSecond and 0 or amount / SAMPLE_SECONDS,
            isLocalPlayer = (i == 4),
            deathTimeSeconds = view.deaths and (30 + i * 17) or -1,
            specIconID = 0,
        }
        if i == 4 and myClass then
            src.name = UnitName("player") or src.name
            src.classFilename = myClass
        end
        sources[#sources + 1] = src
        total = total + amount
    end
    if view.deaths then
        while #sources > 3 do table.remove(sources) end
        total = 3
    end
    return {
        sample = true,
        combatSources = sources,
        maxAmount = sources[1].totalAmount,
        totalAmount = total,
        durationSeconds = SAMPLE_SECONDS,
    }
end
