--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Hover.lua
-- Point at a player, see what they did: their total, their top spells and, on the
-- damage views, the enemies they hit hardest.
--
-- The card belongs to the line under the mouse, not to a player: when the ranking
-- moves mid-fight it follows whoever is now on that line. It takes no mouse input, so
-- it can never sit between the mouse and the line it describes.
--
-- What the views show: the damage views list spells and then targets, Enemy Damage
-- Taken lists the players who hit that enemy, Deaths lists the last hits taken, and
-- everything else lists spells.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local W = 290
local PAD = 4
local TITLE_H = 34
local LABEL_H = 18
local GAP = 6

local card
local rows, usedRows = {}, 0
local labels, usedLabels = {}, 0
local current = {}      -- { m, row }
local y = 0             -- how far down the card the next thing goes

local function Build()
    card = CreateFrame("Frame", "nugsMeterHover", UIParent)
    card:SetSize(W, 100)
    card:SetFrameStrata("TOOLTIP")
    card:SetClampedToScreen(true)
    card:EnableMouse(false)
    card.bg = card:CreateTexture(nil, "BACKGROUND")
    card.bg:SetAllPoints()
    card.edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = card:CreateTexture(nil, "BORDER")
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        card.edges[i] = edge
    end

    card.head = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    card.accent = card:CreateTexture(nil, "BORDER")
    card.accent:SetPoint("BOTTOMLEFT", card.head, "BOTTOMLEFT")
    card.accent:SetPoint("BOTTOMRIGHT", card.head, "BOTTOMRIGHT")
    card.accent:SetHeight(1)

    card.value = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.value:SetPoint("TOPRIGHT", card.head, "TOPRIGHT", -8, -5)
    card.value:SetJustifyH("RIGHT")
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.title:SetPoint("TOPLEFT", card.head, "TOPLEFT", 8, -5)
    card.title:SetPoint("TOPRIGHT", card.value, "TOPLEFT", -6, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(false)
    card.sub = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.sub:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -2)
    card.sub:SetJustifyH("LEFT")
    card:Hide()
end

-- The meter's own look. Done when the card opens, not on every redraw.
local function ApplyLook(m)
    local style = m:Style()
    local b = NM.BorderSize(style)
    local c, hc, a = style.bgColor, style.headerColor, style.accent
    -- More opaque than the meter: it lies over whatever is on the screen there.
    card.bg:SetColorTexture(c[1], c[2], c[3], math.max(c[4] or 1, 0.94))
    NM.ApplyBorder(card.edges, style)
    card.head:ClearAllPoints()
    card.head:SetPoint("TOPLEFT", b, -b)
    card.head:SetPoint("TOPRIGHT", -b, -b)
    card.head:SetHeight(TITLE_H)
    card.head:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 1)
    card.accent:SetColorTexture(a[1], a[2], a[3], 0.9)
    NM.ApplyFont(card.title, style, (style.headerFontSize or 11) + 1, style.headerFont)
    NM.ApplyFont(card.value, style, style.headerFontSize, style.headerFont)
    for _, row in ipairs(rows) do NM.StyleDetailRow(row, style) end
    for _, label in ipairs(labels) do NM.ApplyFont(label, style) end
    card:SetScale(m:GetScale() or 1)
end

-- Beside the line, on whichever side of its meter has the room.
local function PlaceCard(m, row)
    card:ClearAllPoints()
    local left = m:GetLeft()
    if left and left > W + 12 then
        card:SetPoint("TOPRIGHT", row, "TOPLEFT", -PAD, 0)
    else
        card:SetPoint("TOPLEFT", row, "TOPRIGHT", PAD, 0)
    end
end

--------------------------------------------------------------------------------
-- Stacking lines down the card
--------------------------------------------------------------------------------
local function Stack(region, inset, height)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", card, "TOPLEFT", inset, -y)
    region:SetPoint("TOPRIGHT", card, "TOPRIGHT", -inset, -y)
    region:Show()
    y = y + height
end

local function AddLabel(style, text, r, g, b)
    usedLabels = usedLabels + 1
    local label = labels[usedLabels]
    if not label then
        label = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetJustifyH("LEFT")
        NM.ApplyFont(label, style)
        labels[usedLabels] = label
    end
    label:SetText(text)
    label:SetTextColor(r, g, b)
    Stack(label, NM.BorderSize(style) + PAD + 4, math.max(LABEL_H, (style.fontSize or 11) + 6))
    return label
end

local function AddHeading(style, text)
    y = y + GAP
    AddLabel(style, text, 1, 0.84, 0.42):SetWordWrap(false)
end

local function AddNote(style, text)
    y = y + 3
    local top = y
    local label = AddLabel(style, text, 0.62, 0.62, 0.62)
    label:SetWordWrap(true)    -- a sentence, which a big font can push onto two lines
    y = math.max(y, top + (label:GetStringHeight() or 0) + 4)
end

local function AddRow(style, hasIcon)
    usedRows = usedRows + 1
    local row = rows[usedRows]
    if not row then
        row = NM.CreateDetailRow(card)
        NM.StyleDetailRow(row, style)
        rows[usedRows] = row
    end
    row.icon:SetShown(hasIcon)
    row.icon:SetWidth(hasIcon and style.barHeight or 0.001)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)    -- a class icon may have been here
    Stack(row, NM.BorderSize(style) + PAD, style.barHeight + style.barSpacing)
    return row
end

--------------------------------------------------------------------------------
-- What goes on it
--------------------------------------------------------------------------------
local function AddSpells(source, view, style, who)
    local spells = source.combatSpells or {}
    if #spells == 0 then return AddNote(style, "No spells recorded.") end
    local plainTotal = NM.SourceTotal(source)
    for i = 1, math.min(#spells, NM.db.hoverSpells) do
        NM.FillSpellRow(AddRow(style, true), spells[i], source, view, style, plainTotal, who.class)
    end
end

local function AddUnits(list, count, total, view, style)
    for i = 1, math.min(#list, count) do
        NM.FillUnitRow(AddRow(style, false), list[i], list[1].totalAmount, total, view, style)
    end
end

local function AddDeath(src, style)
    local events, maxHP = NM.DeathRecap(NM.Plain(src.deathRecapID))
    if not events then return AddNote(style, maxHP) end
    for i = 1, math.min(#events, NM.db.hoverSpells) do
        NM.FillRecapRow(AddRow(style, true), events[i], i == 1, maxHP, style)
    end
end

local function AddDetails(m, row, view, style)
    local who, src = row.who, row.src
    if view.deaths then return AddDeath(src, style) end

    local source, reason = NM.Data.Breakdown(m.cfg.segment, m.cfg.view, who)
    if not source then
        -- One line for both halves, rather than the same sentence twice.
        if view.targets and InCombatLockdown() then reason = "Spells and targets show when the fight ends." end
        return AddNote(style, reason)
    end
    if view.enemies then
        local attackers = NM.Data.Attackers(source)
        if #attackers > 0 then
            return AddUnits(attackers, NM.db.hoverSpells, NM.SourceTotal(source), view, style)
        end
    end
    AddSpells(source, view, style, who)

    if view.targets then
        AddHeading(style, "Top targets")
        local targets, why = NM.Data.Targets(m.cfg.segment, src.name)
        if not targets then
            AddNote(style, why)
        elseif #targets == 0 then
            AddNote(style, "None recorded.")
        else
            AddUnits(targets, NM.db.hoverTargets, NM.SourceTotal(source), view, style)
        end
    end
end

local function Render()
    local m, row = current.m, current.row
    local style = m:Style()
    local view = NM.ViewInfo(m.cfg.view)
    local who, src = row.who, row.src

    local r, g, b = NM.ClassColor(who.class)
    card.title:SetTextColor(r, g, b)
    card.title:SetText(NM.DisplayName(style, src.name))
    NM.SetValueText(card.value, style, view, src, row.plainTotal)
    card.sub:SetFormattedText("%s  |cff666666-|r  %s", view.label, NM.Data.SegmentLabel(m.cfg.segment))

    usedRows, usedLabels = 0, 0
    y = NM.BorderSize(style) + TITLE_H + PAD
    AddDetails(m, row, view, style)
    for i = usedRows + 1, #rows do rows[i]:Hide() end
    for i = usedLabels + 1, #labels do labels[i]:Hide() end
    card:SetHeight(y + PAD + NM.BorderSize(style))
end

--------------------------------------------------------------------------------
-- Opening, following and closing
--------------------------------------------------------------------------------
local function Draw()
    -- A player the click window is already open on needs no card as well.
    if NM.BreakdownShows(current.m, current.row.who) then return card:Hide() end
    Render()
    card:Show()
end

function NM.ShowHover(m, row)
    if not row.who then return end
    if not card then Build() end
    current.m, current.row = m, row
    ApplyLook(m)
    PlaceCard(m, row)
    Draw()
end

-- A meter redrew: the line under the mouse may hold new numbers, or somebody else.
function NM.RefreshHover(m)
    if current.m ~= m then return end
    local row = current.row
    if not row.who or not row:IsVisible() then return NM.HideHover() end
    Draw()
end

-- With a row: only if the card is that row's. The mouse can reach the next line
-- before the last one is told it has left.
function NM.HideHover(row)
    if not current.m or (row and current.row ~= row) then return end
    current.m, current.row = nil, nil
    card:Hide()
end
