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

-- One source's table for a segment and view, or nil. The ids must be plain.
local function ReadSource(seg, viewType, guid, cid)
    local api = API()
    if not guid and not cid then return nil end
    local ok, result
    if seg == "current" then
        ok, result = pcall(api.GetCombatSessionSourceFromType, CURRENT, viewType, guid, cid)
    elseif seg == "overall" then
        ok, result = pcall(api.GetCombatSessionSourceFromType, OVERALL, viewType, guid, cid)
    elseif type(seg) == "number" and api.GetCombatSessionSourceFromID then
        ok, result = pcall(api.GetCombatSessionSourceFromID, seg, viewType, guid, cid)
    end
    return ok and type(result) == "table" and result or nil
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

    local result = ReadSource(seg, viewType, guid, cid)
    if result then return result end
    return nil, "No spell detail for this fight."
end

--------------------------------------------------------------------------------
-- Who hit what
--
-- The game keeps no list of targets per player. It does keep, for every enemy, who
-- damaged it (the Enemy Damage Taken view), so a player's targets are that table
-- turned round: every enemy is read once and its damage filed under each attacker.
--
-- That is matching names and adding numbers up, which a secret value refuses, so
-- targets exist only once the fight is over. Nothing built from secret data is kept.
--
-- The turned-round table is built for everybody at once, so moving down the list of
-- players costs nothing after the first. While other people's fights keep the data
-- changing it is rebuilt at most every TARGET_REUSE seconds.
--
-- WHICH ABILITIES. For each enemy the game gives one line per attacker, holding the
-- whole of their damage to it, with a spell id of 0 (measured on Forever by another
-- author, and what the other meters read on retail). So "which abilities did I use on
-- this one" is not in the data. AbilitiesOn answers it only where it follows from what
-- is: in a fight where a player hit a single enemy, everything they did was to it. If
-- the lines ever do carry spell ids, those are used instead.
--------------------------------------------------------------------------------
local T = (Enum and Enum.DamageMeterType) or {}
local DAMAGE_DONE = T.DamageDone or 0
local ENEMY_TAKEN = T.EnemyDamageTaken or 10
local TARGET_REUSE = 1
local maps = {}     -- segment -> { map, at, stale }

-- New data: rebuild when next asked. `drop` forgets everything, for a fight starting
-- or ending and for a reset. `sessionID` is the past fight that changed, 0 for none of
-- them; without it any of them may have.
function Data.TargetsChanged(drop, sessionID)
    if drop then wipe(maps) return end
    for seg, m in pairs(maps) do
        if type(seg) ~= "number" or sessionID == nil or seg == sessionID then m.stale = true end
    end
end

local function File(list, name, spell, class, icon)
    local e = list[name]
    if not e then
        e = { name = name, classFilename = class, specIconID = icon, totalAmount = 0, amountPerSecond = 0 }
        list[name] = e
        list[#list + 1] = e
    end
    e.totalAmount = e.totalAmount + (NM.Plain(spell.totalAmount) or 0)
    e.amountPerSecond = e.amountPerSecond + (NM.Plain(spell.amountPerSecond) or 0)
    return e
end

-- One line per ability, a pet's kept apart from its owner's.
local function FileSpell(list, spell)
    local id, pet = NM.Plain(spell.spellID), NM.Plain(spell.creatureName) or ""
    if not id then return end
    local e = File(list, id .. ":" .. pet, spell)
    e.spellID, e.creatureName = id, pet
end

local function BiggestFirst(a, b)
    if a.totalAmount ~= b.totalAmount then return a.totalAmount > b.totalAmount end
    return a.name < b.name
end

local function PlainName(v)
    v = NM.Plain(v)
    return v ~= "" and v or nil
end

-- pet name -> its owner's name, from the pet names on everybody's own spells. A name
-- two players' pets share belongs to neither: better left out than given to the
-- wrong one.
local function PetOwners(seg, session)
    local owners = {}
    for _, src in ipairs(session and session.combatSources or {}) do
        local source = ReadSource(seg, DAMAGE_DONE, PlainName(src.sourceGUID), NM.Plain(src.sourceCreatureID))
        for _, spell in ipairs(source and source.combatSpells or {}) do
            local pet = PlainName(spell.creatureName)
            if pet then
                if owners[pet] == nil then owners[pet] = src.name
                elseif owners[pet] ~= src.name then owners[pet] = false end
            end
        end
    end
    return owners
end

local function BuildTargets(seg)
    local enemies = Data.Read(seg, ENEMY_TAKEN)
    local damage = Data.Read(seg, DAMAGE_DONE)
    if not (Data.IsPlain(enemies) and Data.IsPlain(damage)) then return nil end

    local map, owners = {}, nil
    for _, src in ipairs(damage.combatSources or {}) do
        local name = PlainName(src.name)
        if name then map[name] = {} end
    end
    -- What the rows looked like, for /nmeter probe: how many named a player, how many
    -- a pet, and how many nobody could be found for.
    local seen = { player = 0, pet = 0, unknown = 0 }
    for _, enemy in ipairs(enemies.combatSources or {}) do
        local enemyName = PlainName(enemy.name)
        local source = enemyName and ReadSource(seg, ENEMY_TAKEN, PlainName(enemy.sourceGUID),
                                                NM.Plain(enemy.sourceCreatureID))
        for _, spell in ipairs(source and source.combatSpells or {}) do
            local by = spell.combatSpellDetails
            local name = by and PlainName(by.unitName)
            if name then
                local kind = "player"
                if not map[name] then
                    owners = owners or PetOwners(seg, damage)
                    name = owners[name] or nil
                    kind = name and "pet" or "unknown"
                end
                seen[kind] = seen[kind] + 1
                if name and map[name] then
                    local target = File(map[name], enemyName, spell)
                    local id = NM.Plain(spell.spellID)
                    if id and id ~= 0 then
                        target.spells = target.spells or {}
                        FileSpell(target.spells, spell)
                        seen.spellIDs = (seen.spellIDs or 0) + 1
                    end
                end
            end
        end
    end
    for _, list in pairs(map) do table.sort(list, BiggestFirst) end
    if NM.db.probe then NM.db.probe.targets = seen end
    return map
end

-- player name -> their targets, for one segment; nil while the game hides names.
local function TargetMap(seg)
    local m, now = maps[seg], GetTime()
    if not m or (m.stale and now - m.at >= TARGET_REUSE) then
        local map = BuildTargets(seg)
        m = map and { map = map, at = now } or nil
        maps[seg] = m
    end
    return m and m.map
end

-- One player's targets, biggest first (possibly none), or nil and the reason.
function Data.Targets(seg, playerName)
    local name = NM.Plain(playerName)
    if not name then return nil, "Shows as soon as the fight ends." end
    local map = TargetMap(seg)
    if not map then return nil, "Shows as soon as the fight ends." end
    return map[name] or {}
end

-- One player's line for one enemy, or nil.
function Data.TargetOf(seg, playerName, targetName)
    for _, target in ipairs(Data.Targets(seg, playerName) or {}) do
        if target.name == targetName then return target end
    end
end

-- A player's damage table, by name.
function Data.DamageSource(seg, playerName)
    local session = Data.Read(seg, DAMAGE_DONE)
    for _, src in ipairs(session and session.combatSources or {}) do
        if NM.Plain(src.name) == playerName then
            return ReadSource(seg, DAMAGE_DONE, PlainName(src.sourceGUID), NM.Plain(src.sourceCreatureID))
        end
    end
end

-- What a player used on one enemy, biggest first, and how much of their damage to it
-- that accounts for: 0 when nothing can be said. See WHICH ABILITIES above.
function Data.AbilitiesOn(seg, playerName, targetName)
    local target = Data.TargetOf(seg, playerName, targetName)
    if not target then return {}, 0 end
    local list, covered = {}, 0
    if target.spells then
        for i, spell in ipairs(target.spells) do list[i] = spell end
        table.sort(list, BiggestFirst)
        return list, target.totalAmount
    end

    local function AddFight(fight)
        local map = TargetMap(fight)
        local hit = map and map[playerName]
        if not hit or #hit ~= 1 or hit[1].name ~= targetName then return end
        local source = Data.DamageSource(fight, playerName)
        local total = source and NM.Plain(source.totalAmount)
        -- The enemy must account for all of it: damage to something the game does not
        -- list as an enemy would otherwise be passed off as damage to this one.
        if not total or total <= 0 or math.abs(total - hit[1].totalAmount) > total * 0.01 then return end
        for _, spell in ipairs(source.combatSpells or {}) do FileSpell(list, spell) end
        covered = covered + hit[1].totalAmount
    end
    AddFight(seg)
    if covered == 0 and seg == "overall" then
        for _, s in ipairs(Data.Sessions()) do AddFight(s.sessionID) end
    end
    table.sort(list, BiggestFirst)
    return list, math.min(covered, target.totalAmount)
end

-- The players who hit one enemy, biggest first, from that enemy's own breakdown.
function Data.Attackers(source)
    local list = {}
    for _, spell in ipairs(source.combatSpells or {}) do
        local by = spell.combatSpellDetails
        local name = by and PlainName(by.unitName)
        if name then File(list, name, spell, NM.Plain(by.unitClassFilename), by.specIconID) end
    end
    table.sort(list, BiggestFirst)
    return list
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
