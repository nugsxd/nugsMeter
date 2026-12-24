--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Breakdown.lua
-- Click a player, see every one of their spells. (Pointing at them shows the top few
-- and their targets: Hover.lua, which draws with the row functions made here.)
--
-- One breakdown window, tied to the meter it was opened from: change that meter's
-- view or fight and the breakdown follows, for the same player. It draws with the
-- meter's own style so it reads as part of it.
--
-- Mid-fight the game only lets an addon ask for a breakdown by a plain GUID. Your
-- own is always plain, so your spells are live. Anybody else's appear the moment
-- the fight ends, without having to click again - the window says so meanwhile.
--
-- On the damage views the enemies they hit hardest sit under the spells. The window
-- is made taller for them, so the spell list keeps its room, and they stay put while
-- it scrolls.
--
-- On the Deaths view the breakdown is the death recap instead: the last hits
-- taken, newest first, each with the health left after it.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local W, H = 300, 330
local HEADER_H = 34
local HEADING_H = 22        -- "Top targets"
local TARGET_COLOR = { 0.72, 0.24, 0.22 }
local ANY_ICON = {}         -- stands in for a view: the enemies view has no icons, its attackers do

local bd            -- the window
local rows = {}
local targetRows = {}
local state = {}    -- { meter, who }

local function Edge(f, a, b, horizontal)
    local t = f:CreateTexture(nil, "BORDER")
    t:SetPoint(a); t:SetPoint(b)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
    t:SetColorTexture(0, 0, 0, 1)
    return t
end

local function Style()
    return state.meter and state.meter:Style() or NM.db.style
end

-- One spell line: icon, bar, name and value. The hover card uses the same ones.
function NM.CreateDetailRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT")
    row.icon:SetPoint("BOTTOMLEFT")
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 1, 0)
    row.bar:SetPoint("BOTTOMRIGHT")
    row.track = row:CreateTexture(nil, "BACKGROUND")
    row.track:SetAllPoints(row.bar)
    row.value = row.bar:CreateFontString(nil, "OVERLAY")
    row.value:SetPoint("RIGHT", -4, 0)
    row.value:SetJustifyH("RIGHT")
    row.name = row.bar:CreateFontString(nil, "OVERLAY")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    return row
end

function NM.StyleDetailRow(row, style)
    row:SetHeight(style.barHeight)
    row.icon:SetWidth(style.barHeight)
    row.bar:SetStatusBarTexture(NM.TexturePath(style.barTexture))
    local tc = style.trackColor
    row.track:SetColorTexture(tc[1], tc[2], tc[3], tc[4] or 1)
    NM.ApplyFont(row.name, style)
    NM.ApplyFont(row.value, style)
end

local function CreateRow()
    local row = NM.CreateDetailRow(bd.body)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) NM.ScrollBreakdown(delta) end)
    return row
end

local function StyleRows()
    local style = Style()
    for _, row in ipairs(rows) do NM.StyleDetailRow(row, style) end
    for _, row in ipairs(targetRows) do NM.StyleDetailRow(row, style) end
end

-- How much of the window the targets take: none on a view that has none.
local function TargetsHeight(style, view)
    if not view.targets then return 0 end
    return HEADING_H + NM.db.hoverTargets * (style.barHeight + style.barSpacing)
end

local function VisibleRows()
    local style = Style()
    local h = (bd.body:GetHeight() or 0)
    if h <= 0 then h = H - HEADER_H - 8 end
    return math.max(1, math.floor((h + style.barSpacing) / (style.barHeight + style.barSpacing)))
end

local function LayoutRows()
    local style = Style()
    local n = VisibleRows()
    for i = #rows + 1, n do rows[i] = CreateRow() end
    StyleRows()
    local step = style.barHeight + style.barSpacing
    for i, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", bd.body, "TOPLEFT", 0, -(i - 1) * step)
        row:SetPoint("TOPRIGHT", bd.body, "TOPRIGHT", 0, -(i - 1) * step)
        if i > n then row:Hide() end
    end
    return n
end

local function Build()
    bd = CreateFrame("Frame", "nugsMeterBreakdown", UIParent)
    bd:SetSize(W, H)
    bd:SetFrameStrata("MEDIUM")
    bd:SetClampedToScreen(true)
    bd:SetPoint("CENTER", UIParent, "CENTER", -200, 0)
    local bg = bd:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bd.bg = bg
    bd.edges = {
        Edge(bd, "TOPLEFT", "TOPRIGHT", true), Edge(bd, "BOTTOMLEFT", "BOTTOMRIGHT", true),
        Edge(bd, "TOPLEFT", "BOTTOMLEFT", false), Edge(bd, "TOPRIGHT", "BOTTOMRIGHT", false),
    }
    tinsert(UISpecialFrames, "nugsMeterBreakdown")

    local header = CreateFrame("Frame", nil, bd)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_H)
    header.bg = header:CreateTexture(nil, "BACKGROUND")
    header.bg:SetAllPoints()
    header.accent = header:CreateTexture(nil, "BORDER")
    header.accent:SetPoint("BOTTOMLEFT")
    header.accent:SetPoint("BOTTOMRIGHT")
    header.accent:SetHeight(1)
    bd.header = header

    bd.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bd.title:SetPoint("TOPLEFT", 8, -5)
    bd.title:SetPoint("RIGHT", -28, 0)
    bd.title:SetJustifyH("LEFT")
    bd.title:SetWordWrap(false)
    bd.sub = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bd.sub:SetPoint("TOPLEFT", bd.title, "BOTTOMLEFT", 0, -2)
    bd.sub:SetJustifyH("LEFT")

    local close = CreateFrame("Button", nil, header)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -5, -5)
    close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    close.text:SetPoint("CENTER")
    close.text:SetText("x")
    close:SetScript("OnClick", function() bd:Hide() end)
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 0.4, 0.4) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1) end)

    bd.body = CreateFrame("Frame", nil, bd)
    bd.body:SetPoint("TOPLEFT", 4, -(HEADER_H + 4))
    bd.body:SetPoint("BOTTOMRIGHT", -4, 4)
    bd.body:EnableMouseWheel(true)
    bd.body:SetScript("OnMouseWheel", function(_, delta) NM.ScrollBreakdown(delta) end)
    bd.message = bd.body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bd.message:SetPoint("TOPLEFT", 10, -16)
    bd.message:SetPoint("TOPRIGHT", -10, -16)
    bd.message:SetJustifyH("CENTER")

    bd.targets = CreateFrame("Frame", nil, bd)
    bd.targets.heading = bd.targets:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bd.targets.heading:SetPoint("TOPLEFT", 4, -5)
    bd.targets.heading:SetText("Top targets")
    bd.targets.note = bd.targets:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bd.targets.note:SetPoint("TOPLEFT", 4, -HEADING_H - 2)

    NM.InstallMove(bd, { label = "the breakdown window", handle = header })
    -- HookScript, never SetScript: nugsMove has already hooked OnHide to end a move
    -- left running, and a SetScript here would silently throw that away.
    bd:HookScript("OnHide", function() state.meter, state.who = nil, nil end)

    bd:Hide()
end

local function ApplyChrome(view)
    local style = Style()
    local th = TargetsHeight(style, view)
    local c = style.bgColor
    -- A touch more opaque than the meter: this window holds a lot of small text.
    bd.bg:SetColorTexture(c[1], c[2], c[3], math.max(c[4] or 1, 0.88))
    NM.ApplyBorder(bd.edges, style)
    local b = NM.BorderSize(style)
    bd.header:ClearAllPoints()
    bd.header:SetPoint("TOPLEFT", b, -b)
    bd.header:SetPoint("TOPRIGHT", -b, -b)
    bd.body:ClearAllPoints()
    bd.body:SetPoint("TOPLEFT", 4 + b, -(HEADER_H + 4 + b))
    bd.body:SetPoint("BOTTOMRIGHT", -4 - b, 4 + b + th)
    bd:SetHeight(H + th)
    bd.targets:SetShown(th > 0)
    bd.targets:ClearAllPoints()
    bd.targets:SetPoint("BOTTOMLEFT", 4 + b, 4 + b)
    bd.targets:SetPoint("BOTTOMRIGHT", -4 - b, 4 + b)
    bd.targets:SetHeight(math.max(th, 1))
    NM.ApplyFont(bd.targets.heading, style)
    bd.targets.heading:SetTextColor(1, 0.84, 0.42)
    NM.ApplyFont(bd.title, style, (style.headerFontSize or 11) + 1, style.headerFont)
    bd.title:SetTextColor(1, 0.84, 0.42)
    local hc = style.headerColor
    bd.header.bg:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 1)
    local a = style.accent
    bd.header.accent:SetColorTexture(a[1], a[2], a[3], 0.9)
end

local function Message(text)
    for _, row in ipairs(rows) do row:Hide() end
    bd.message:SetText(text)
    bd.message:Show()
end

-- Who the hit was about, on the views where that is somebody else: the attacker on
-- Damage Taken, the player on Enemy Damage Taken. nil when the game does not say.
local function OtherUnit(spell)
    local by = spell.combatSpellDetails
    local unit = by and by.unitName
    if unit ~= nil and (NM.IsSecret(unit) or unit ~= "") then return unit end
    return spell.creatureName
end

local function SpellLine(row, spell, namesOther)
    local id = spell.spellID
    local tex = id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    if tex then row.icon:SetTexture(tex) else row.icon:SetTexture(134400) end  -- question mark
    local name = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if not name then name = "Melee" end
    -- Everywhere else the only name worth adding is a pet's, on its own abilities.
    -- Not while it is secret: an empty one cannot be told from a real one.
    local other
    if namesOther then other = OtherUnit(spell) else other = NM.Plain(spell.creatureName) end
    if other ~= nil and (NM.IsSecret(other) or other ~= "") then
        row.name:SetFormattedText("%s |cff9a9a9a- %s|r", name, other)
    else
        row.name:SetText(name)
    end
end

function NM.FillSpellRow(row, spell, source, view, style, plainTotal, class)
    SpellLine(row, spell, view.namesOther)
    if style.barColorMode == "custom" then
        local c = style.barColor
        row.bar:SetStatusBarColor(c[1], c[2], c[3], style.barAlpha)
    else
        local r, g, b = NM.ClassColor(class)
        row.bar:SetStatusBarColor(r, g, b, style.barAlpha)
    end
    NM.SetBar(row.bar, false, source.maxAmount, spell.totalAmount)
    NM.SetValueText(row.value, style, view, spell, plainTotal)
    row.name:SetTextColor(1, 1, 1)
    row:Show()
end

-- What percentages are worked out against, or nil while they cannot be.
function NM.SourceTotal(source)
    if NM.IsSecret(source.maxAmount) then return nil end
    return NM.Plain(source.totalAmount)
end

-- An enemy a player hit, or a player who hit an enemy: a name, a bar against the
-- biggest one, and the share of `total`.
function NM.FillUnitRow(row, unit, biggest, total, view, style)
    local class = unit.classFilename
    if class == "" then class = nil end
    local hasIcon = class and NM.SetIcon(row.icon, style.icon, unit, ANY_ICON)
    row.icon:SetShown(hasIcon)
    row.icon:SetWidth(hasIcon and style.barHeight or 0.001)
    if class then
        local r, g, b = NM.ClassColor(class)
        row.bar:SetStatusBarColor(r, g, b, style.barAlpha)
    else
        row.bar:SetStatusBarColor(TARGET_COLOR[1], TARGET_COLOR[2], TARGET_COLOR[3], style.barAlpha)
    end
    NM.SetBar(row.bar, false, biggest, unit.totalAmount)
    NM.SetValueText(row.value, style, view, unit, total)
    row.name:SetText(NM.DisplayName(style, unit.name))
    row.name:SetTextColor(1, 1, 1)
    row:Show()
end

local function RenderTargets(source, view)
    local style = Style()
    local who, seg = state.who, state.meter.cfg.segment
    -- Opened mid-fight, the name is still the hidden one. Look it up again: targets
    -- are found by name.
    if NM.IsSecret(who.name) then
        local session = NM.Data.Read(seg, state.meter.cfg.view)
        local src = session and NM.Data.Find(session, who)
        if src then who.name = src.name end
    end
    local list, reason = NM.Data.Targets(seg, who.name)
    if list and #list == 0 then reason = "None recorded." end
    bd.targets.note:SetText(reason or "")

    local step = style.barHeight + style.barSpacing
    local total = source and NM.SourceTotal(source) or nil
    for i = 1, math.max(NM.db.hoverTargets, #targetRows) do
        local unit = list and i <= NM.db.hoverTargets and list[i]
        local row = targetRows[i]
        if unit then
            if not row then
                row = NM.CreateDetailRow(bd.targets)
                NM.StyleDetailRow(row, style)
                targetRows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -HEADING_H - (i - 1) * step)
            row:SetPoint("TOPRIGHT", 0, -HEADING_H - (i - 1) * step)
            NM.FillUnitRow(row, unit, list[1].totalAmount, total, view, style)
        elseif row then
            row:Hide()
        end
    end
end

local function RenderSpells(source, view)
    local style = Style()
    local spells = source.combatSpells or {}
    if #spells == 0 then return Message("No spells recorded.") end
    bd.message:Hide()

    local n = LayoutRows()
    state.offset = math.max(0, math.min(state.offset or 0, #spells - n))
    local plainTotal = NM.SourceTotal(source)

    for i, row in ipairs(rows) do
        local spell = (i <= n) and spells[state.offset + i]
        if spell then
            NM.FillSpellRow(row, spell, source, view, style, plainTotal, state.who and state.who.class)
        else
            row:Hide()
        end
    end
end

-- The death recap: newest hit first, the bar showing health left after it.
-- Returns the hits and the full health, or nil and the reason.
function NM.DeathRecap(recapID)
    local api = _G.C_DeathRecap
    if not (api and api.GetRecapEvents and recapID and recapID ~= 0) then
        return nil, "No death recap for this one."
    end
    local ok, events = pcall(api.GetRecapEvents, recapID)
    if not ok or type(events) ~= "table" or #events == 0 then
        return nil, "The death recap is not available yet."
    end
    local okMax, maxHP = pcall(api.GetRecapMaxHealth, recapID)
    return events, okMax and maxHP or nil
end

function NM.FillRecapRow(row, e, isKillingHit, maxHP, style)
    SpellLine(row, { spellID = e.spellId, creatureName = e.sourceName }, true)
    if isKillingHit then
        row.bar:SetStatusBarColor(0.85, 0.15, 0.15, style.barAlpha)
    else
        row.bar:SetStatusBarColor(0.55, 0.20, 0.20, style.barAlpha)
    end
    NM.SetBar(row.bar, false, maxHP or 1, e.currentHP or 0)
    if e.amount ~= nil then
        row.value:SetFormattedText("-%s", NM.FormatNumber(style, e.amount))
    else
        row.value:SetText("")
    end
    row.name:SetTextColor(1, 1, 1)
    row:Show()
end

local function RenderRecap(recapID)
    local style = Style()
    local events, maxHP = NM.DeathRecap(recapID)
    if not events then return Message(maxHP) end
    bd.message:Hide()

    local n = LayoutRows()
    state.offset = math.max(0, math.min(state.offset or 0, #events - n))
    for i, row in ipairs(rows) do
        local e = (i <= n) and events[state.offset + i]
        if e then
            NM.FillRecapRow(row, e, (state.offset + i) == 1, maxHP, style)
        else
            row:Hide()
        end
    end
end

function NM.RefreshBreakdown()
    if not (bd and bd:IsShown() and state.meter and state.who) then return end
    local m, who = state.meter, state.who
    local view = NM.ViewInfo(m.cfg.view)

    ApplyChrome(view)
    local cr, cg, cb = NM.ClassColor(who.class)
    bd.title:SetTextColor(cr, cg, cb)
    bd.title:SetText(who.name or "?")
    bd.sub:SetFormattedText("%s  |cff666666-|r  %s", view.label, NM.Data.SegmentLabel(m.cfg.segment))

    if view.deaths then
        if not who.recap then
            local session = NM.Data.Read(m.cfg.segment, m.cfg.view)
            local src = session and NM.Data.Find(session, who)
            who.recap = src and NM.Plain(src.deathRecapID) or nil
        end
        return RenderRecap(who.recap)
    end

    local source, reason = NM.Data.Breakdown(m.cfg.segment, m.cfg.view, who)
    if view.targets then RenderTargets(source, view) end
    if not source then return Message(reason) end
    bd.title:SetText(who.name or "?")
    RenderSpells(source, view)
end

function NM.ScrollBreakdown(delta)
    state.offset = math.max(0, (state.offset or 0) - delta * (IsShiftKeyDown() and 5 or 1))
    NM.RefreshBreakdown()
end

-- Whether the window is open on this player, from this meter.
function NM.BreakdownShows(m, who)
    return bd ~= nil and bd:IsShown() and state.meter == m and state.who ~= nil and who ~= nil
       and state.who.index == who.index and state.who.guid == who.guid
end

function NM.OpenBreakdown(m, who)
    if not bd then Build() end
    -- Clicking the player already shown closes it, like any toggle.
    if NM.BreakdownShows(m, who) then
        bd:Hide()
        return
    end
    state.meter, state.who, state.offset = m, who, 0
    if not bd.placed then
        bd.placed = true
        bd:ClearAllPoints()
        local left = m:GetLeft()
        if left and left * m:GetEffectiveScale() > W + 20 then
            bd:SetPoint("TOPRIGHT", m, "TOPLEFT", -6, 0)
        else
            bd:SetPoint("TOPLEFT", m, "TOPRIGHT", 6, 0)
        end
        -- Re-anchored to the screen so it does not drag along with the meter.
        local l, t = bd:GetLeft(), bd:GetTop()
        if l and t then
            bd:ClearAllPoints()
            bd:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        end
    end
    bd:Show()
    LayoutRows()
    NM.RefreshBreakdown()
end

function NM.RefreshBreakdownFor(m)
    if bd and bd:IsShown() and state.meter == m then
        state.offset = 0
        -- Another fight, another death: the recap is looked up again.
        if state.who then state.who.recap = nil end
        NM.RefreshBreakdown()
    end
end

function NM.CloseBreakdownFor(m)
    if bd and state.meter == m then bd:Hide() end
end

function NM.HideBreakdown()
    if bd then bd:Hide() end
end

function NM.StyleBreakdown()
    if bd and bd:IsShown() then
        LayoutRows()
        NM.RefreshBreakdown()
    end
end
