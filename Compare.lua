--------------------------------------------------------------------------------
-- nugsMeter
-- Copyright (c) 2026 nugs. All Rights Reserved.
-- Unauthorized copying, distribution, or modification is prohibited. See LICENSE.
--------------------------------------------------------------------------------
-- nugsMeter  -  Compare.lua
-- The large window: everybody's damage on the left, and on the right one player's
-- abilities and every target they hit, or two players of the same class side by side.
--
-- Clicking a target narrows the whole window to it: the list on the left becomes who
-- did how much to it, and the abilities become the ones used on it, as far as the
-- game's data can say (Data.AbilitiesOn explains how far that is).
--
-- Every list here needs names matched and numbers added up, which the game refuses
-- during a fight. So the window will not open in combat and closes when a pull starts.
--------------------------------------------------------------------------------
local ADDON_NAME, NM = ...

local W, H = 920, 580
local HEADER_H = 34
local BAR_H = 24            -- the strip with the two choices
local PLAYERS_W = 250
local PAD = 6
local TITLE_H = 20
local NOTE_H = 44
local REDRAW = 1            -- seconds between redraws while the data keeps changing

local DAMAGE = (Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone) or 0

local win
local lists = {}            -- every list, for restyling
local st = {}               -- { seg, a, b, target } - players by name

--------------------------------------------------------------------------------
-- The look: the shared style, with every number on whatever the bars show. This
-- window is for reading numbers off.
--------------------------------------------------------------------------------
local shown = { showTotal = true, showPerSecond = true, showPercent = true }
local look = setmetatable({}, { __index = function(_, key)
    if shown[key] ~= nil then return shown[key] end
    return NM.db.style[key]
end })

--------------------------------------------------------------------------------
-- A scrolling list of bars. Each item is { fill = function(row), click =, on = }.
--------------------------------------------------------------------------------
local function DrawList(list)
    local step = look.barHeight + look.barSpacing
    local height = (list:GetHeight() or 0) - TITLE_H - (list.noteText and NOTE_H or 0)
    local n = math.max(0, math.floor((height + look.barSpacing) / step))
    local count = #list.items
    list.offset = math.max(0, math.min(list.offset, count - n))
    for i = 1, math.max(n, #list.rows) do
        local item = i <= n and list.items[list.offset + i]
        local row = list.rows[i]
        if item and not row then row = list:NewRow(i) end
        if item then
            row.item = item
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -TITLE_H - (i - 1) * step)
            row:SetPoint("TOPRIGHT", -5, -TITLE_H - (i - 1) * step)
            item.fill(row)
            row.on:SetShown(item.on and true or false)
            row:EnableMouse(item.click ~= nil)
        elseif row then
            row.item = nil
            row:Hide()
        end
    end
    if count > n and n > 0 then
        local track = n * step
        local size = math.max(14, track * n / count)
        list.thumb:ClearAllPoints()
        list.thumb:SetPoint("TOPRIGHT", 0, -TITLE_H - (track - size) * list.offset / (count - n))
        list.thumb:SetHeight(size)
        list.thumb:Show()
    else
        list.thumb:Hide()
    end
end

local function NewList(parent)
    local list = CreateFrame("Frame", nil, parent)
    list.rows, list.items, list.offset = {}, {}, 0
    list.title = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    list.title:SetPoint("TOPLEFT", 2, -3)
    list.title:SetPoint("TOPRIGHT", -2, -3)
    list.title:SetJustifyH("LEFT")
    list.title:SetWordWrap(false)
    list.note = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    list.note:SetPoint("BOTTOMLEFT", 2, 2)
    list.note:SetPoint("BOTTOMRIGHT", -2, 2)
    list.note:SetJustifyH("LEFT")
    list.note:SetWordWrap(true)
    list.thumb = list:CreateTexture(nil, "ARTWORK")
    list.thumb:SetWidth(3)
    list.thumb:SetColorTexture(1, 1, 1, 0.25)

    local function Wheel(_, delta)
        list.offset = math.max(0, list.offset - delta * (IsShiftKeyDown() and 5 or 1))
        DrawList(list)
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", Wheel)

    function list:NewRow(i)
        local row = NM.CreateDetailRow(self)
        NM.StyleDetailRow(row, look)
        row.on = row:CreateTexture(nil, "BORDER")
        row.on:SetPoint("TOPLEFT", -2, 1)
        row.on:SetPoint("BOTTOMRIGHT", 2, -1)
        row.on:SetColorTexture(1, 0.84, 0.42, 0.55)
        row.hl = row.bar:CreateTexture(nil, "OVERLAY")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.10)
        row.hl:Hide()
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", Wheel)
        row:SetScript("OnEnter", function(r) r.hl:Show() end)
        row:SetScript("OnLeave", function(r) r.hl:Hide() end)
        row:SetScript("OnMouseUp", function(r, button)
            if button == "LeftButton" and r.item and r.item.click then r.item.click() end
        end)
        self.rows[i] = row
        return row
    end

    -- `note` is a sentence under the list, or nil.
    function list:Set(title, items, note)
        self.title:SetText(title)
        self.items, self.noteText = items, note
        self.note:SetText(note or "")
        DrawList(self)
    end
    lists[#lists + 1] = list
    return list
end

local function ChoiceButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0.08)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(1, 1, 1, 0.16) end)
    b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(1, 1, 1, 0.08) end)
    b:SetScript("OnClick", onClick)
    return b
end

--------------------------------------------------------------------------------
-- The players
--------------------------------------------------------------------------------
local function PlayerNamed(session, name)
    for _, src in ipairs(name and session.combatSources or {}) do
        if src.name == name then return src end
    end
end

local function SpecText(src)
    local spec = NM.SpecName(NM.SpecOf(src.sourceGUID))
    if spec then return spec end
    return NM.SPECS and "spec not known" or nil
end

-- Who `a` can be put beside: the same class, leaving out anybody known to play
-- another spec. Somebody whose spec cannot be read is offered, and labelled.
local function Rivals(session, a)
    local out = {}
    local mine = NM.SpecOf(a.sourceGUID)
    for _, src in ipairs(session.combatSources) do
        if src.name ~= a.name and src.classFilename ~= "" and src.classFilename == a.classFilename then
            local theirs = NM.SpecOf(src.sourceGUID)
            if not mine or not theirs or mine == theirs then out[#out + 1] = src end
        end
    end
    return out
end

local function RivalMenu(owner)
    local session = NM.Data.Read(st.seg, DAMAGE)
    local a = NM.Data.IsPlain(session) and PlayerNamed(session, st.a)
    if not a then return end
    local items = { { text = "Nobody", checked = st.b == nil, func = function() st.b = nil; NM.RefreshCompare(true) end } }
    local rivals = Rivals(session, a)
    if #rivals > 0 then
        items[#items + 1] = { divider = true }
        for _, src in ipairs(rivals) do
            local spec = SpecText(src)
            items[#items + 1] = {
                text = NM.DisplayName(look, src.name) .. (spec and "  |cff888888" .. spec .. "|r" or ""),
                checked = st.b == src.name,
                func = function() st.b = src.name; NM.RefreshCompare(true) end,
            }
        end
    else
        items[#items + 1] = { text = NM.SPECS and "Nobody else here has that class and spec"
                                      or "Nobody else here has that class", disabled = true }
    end
    NM.Menu.Open(owner, items)
end

local function FightMenu(owner)
    local items = {}
    for _, e in ipairs(NM.Data.SegmentMenu()) do
        items[#items + 1] = e.divider and { divider = true } or {
            text = e.label, checked = st.seg == e.key,
            func = function() st.seg = e.key; NM.RefreshCompare(true) end,
        }
    end
    NM.Menu.Open(owner, items)
end

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------
local function Build()
    win = CreateFrame("Frame", "nugsMeterCompare", UIParent)
    win:SetSize(W, H)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetPoint("CENTER")
    win.bg = win:CreateTexture(nil, "BACKGROUND")
    win.bg:SetAllPoints()
    win.edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = win:CreateTexture(nil, "BORDER")
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        win.edges[i] = edge
    end
    tinsert(UISpecialFrames, "nugsMeterCompare")

    local header = CreateFrame("Frame", nil, win)
    header.bg = header:CreateTexture(nil, "BACKGROUND")
    header.bg:SetAllPoints()
    header.accent = header:CreateTexture(nil, "BORDER")
    header.accent:SetPoint("BOTTOMLEFT")
    header.accent:SetPoint("BOTTOMRIGHT")
    header.accent:SetHeight(1)
    header.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.title:SetPoint("LEFT", 10, 0)
    header.title:SetText("Compare")
    header.hint = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    header.hint:SetPoint("LEFT", header.title, "RIGHT", 12, 0)
    header.hint:SetText("Click a player to see them. Click a target to see only what was done to it.")
    local close = CreateFrame("Button", nil, header)
    close:SetSize(22, 22)
    close:SetPoint("RIGHT", -6, 0)
    close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    close.text:SetPoint("CENTER")
    close.text:SetText("x")
    close:SetScript("OnClick", function() win:Hide() end)
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 0.4, 0.4) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1) end)
    win.header = header

    win.fight = ChoiceButton(win, FightMenu)
    win.rival = ChoiceButton(win, RivalMenu)
    win.back = ChoiceButton(win, function() st.target = nil; NM.RefreshCompare(true) end)
    win.back.text:SetText("Show every target")

    win.players = NewList(win)
    win.cols = {}
    for i = 1, 2 do
        local col = CreateFrame("Frame", nil, win)
        col.value = col:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        col.value:SetPoint("TOPRIGHT", -4, -4)
        col.name = col:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        col.name:SetPoint("TOPLEFT", 2, -4)
        col.name:SetPoint("TOPRIGHT", col.value, "TOPLEFT", -6, 0)
        col.name:SetJustifyH("LEFT")
        col.name:SetWordWrap(false)
        col.abilities = NewList(col)
        col.targets = NewList(col)
        win.cols[i] = col
    end
    win.message = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    win.message:SetPoint("CENTER")

    win:SetScript("OnUpdate", function(_, elapsed)
        st.since = (st.since or 0) + elapsed
        if st.due and st.since >= REDRAW then NM.RefreshCompare(true) end
        NM.AskSpecs()
    end)
    -- After the OnUpdate above, which it chains onto.
    NM.InstallMove(win, { label = "the compare window", handle = header })
    win:Hide()
end

local function ApplyLook()
    local b = NM.BorderSize(look)
    local c, hc, a = look.bgColor, look.headerColor, look.accent
    win.bg:SetColorTexture(c[1], c[2], c[3], math.max(c[4] or 1, 0.94))
    NM.ApplyBorder(win.edges, look)
    win.header:ClearAllPoints()
    win.header:SetPoint("TOPLEFT", b, -b)
    win.header:SetPoint("TOPRIGHT", -b, -b)
    win.header:SetHeight(HEADER_H)
    win.header.bg:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 1)
    win.header.accent:SetColorTexture(a[1], a[2], a[3], 0.9)
    NM.ApplyFont(win.header.title, look, 14, look.headerFont)
    win.header.title:SetTextColor(1, 0.84, 0.42)
    for _, col in ipairs(win.cols) do
        NM.ApplyFont(col.name, look, 13, look.headerFont)
        NM.ApplyFont(col.value, look, 13, look.headerFont)
    end
    for _, list in ipairs(lists) do
        NM.ApplyFont(list.title, look, 11, look.headerFont)
        list.title:SetTextColor(1, 0.84, 0.42)
        for _, row in ipairs(list.rows) do NM.StyleDetailRow(row, look) end
    end
end

-- One player: abilities and targets next to each other. Two: a column each, with the
-- targets under the abilities.
local function Arrange(pair)
    local b = NM.BorderSize(look)
    local top = b + HEADER_H + PAD
    local bodyTop = top + BAR_H + PAD
    local bodyH = H - bodyTop - b - PAD
    local left = b + PAD
    local function Put(f, parent, x, y, w, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        f:SetSize(w, h)
    end
    Put(win.fight, win, left, top, PLAYERS_W, 18)
    Put(win.rival, win, left + PLAYERS_W + PAD * 2, top, 300, 18)
    Put(win.back, win, W - left - 130, top, 130, 18)
    Put(win.players, win, left, bodyTop, PLAYERS_W, bodyH)

    local x = left + PLAYERS_W + PAD * 2
    local all = W - x - left
    local half = (all - PAD * 2) / 2
    local listsH = bodyH - 24
    for i, col in ipairs(win.cols) do
        if pair then
            local abilitiesH = math.floor(listsH * 0.55)
            Put(col, win, x + (i - 1) * (half + PAD * 2), bodyTop, half, bodyH)
            Put(col.abilities, col, 0, 24, half, abilitiesH)
            Put(col.targets, col, 0, 24 + abilitiesH + PAD, half, listsH - abilitiesH - PAD)
        else
            Put(col, win, x, bodyTop, all, bodyH)
            Put(col.abilities, col, 0, 24, half, listsH)
            Put(col.targets, col, half + PAD * 2, 24, half, listsH)
        end
    end
end

--------------------------------------------------------------------------------
-- Filling it in
--------------------------------------------------------------------------------
local function PlayerItems(session, view)
    local entries, biggest, total = {}, session.maxAmount, session.totalAmount
    for _, src in ipairs(session.combatSources) do
        if not st.target then
            entries[#entries + 1] = { src = src, unit = src }
        else
            local hit = NM.Data.TargetOf(st.seg, src.name, st.target)
            if hit then
                entries[#entries + 1] = { src = src, unit = {
                    name = src.name, classFilename = src.classFilename, specIconID = src.specIconID,
                    totalAmount = hit.totalAmount, amountPerSecond = hit.amountPerSecond } }
            end
        end
    end
    if st.target then
        table.sort(entries, function(x, y) return x.unit.totalAmount > y.unit.totalAmount end)
        biggest, total = entries[1] and entries[1].unit.totalAmount or 1, 0
        for _, e in ipairs(entries) do total = total + e.unit.totalAmount end
    end
    local items = {}
    for i, e in ipairs(entries) do
        items[i] = {
            on = e.src.name == st.a or e.src.name == st.b,
            fill = function(row) NM.FillUnitRow(row, e.unit, biggest, total, view, look) end,
            click = function()
                st.a = e.src.name
                if st.b == st.a then st.b = nil end
                NM.RefreshCompare(true)
            end,
        }
    end
    return items
end

local NOT_SPLIT = "The game gives one total for each target, not one for each ability. " ..
                  "Abilities can only be shown for a target that was the only one hit in a fight."

-- What one column shows, gathered before drawing so two columns can share a scale.
local function Gather(src)
    local data = { src = src, targets = NM.Data.Targets(st.seg, src.name) or {} }
    local source = NM.Data.DamageSource(st.seg, src.name)
    data.total = source and NM.SourceTotal(source) or src.totalAmount
    if st.target then
        data.hit = NM.Data.TargetOf(st.seg, src.name, st.target)
        local covered
        data.spells, covered = NM.Data.AbilitiesOn(st.seg, src.name, st.target)
        data.spellTotal = covered
        if not data.hit then
            data.note = "Did no damage to this target."
        elseif covered == 0 then
            data.note = NOT_SPLIT
        elseif covered < data.hit.totalAmount * 0.99 then
            data.note = ("Covers %s of %s: the fights where this was the only target. The game does not split the rest by ability.")
                :format(NM.FormatNumber(look, covered), NM.FormatNumber(look, data.hit.totalAmount))
        end
    else
        data.spells = source and source.combatSpells or {}
        data.spellTotal = data.total
    end
    data.topSpell = data.spells[1] and data.spells[1].totalAmount or 0
    data.topTarget = data.targets[1] and data.targets[1].totalAmount or 0
    return data
end

local function FillColumn(col, data, topSpell, topTarget, view)
    local src = data.src
    local r, g, b = NM.ClassColor(src.classFilename)
    local spec = NM.SpecName(NM.SpecOf(src.sourceGUID))
    col.name:SetTextColor(r, g, b)
    col.name:SetText(NM.DisplayName(look, src.name) .. (spec and "  |cff9a9a9a" .. spec .. "|r" or ""))
    if not st.target then
        NM.SetValueText(col.value, look, view, src, nil)
    elseif data.hit then
        NM.SetValueText(col.value, look, view, data.hit, data.total)
    else
        col.value:SetText("0")
    end

    local spells = {}
    local scale = { maxAmount = topSpell }
    for i, spell in ipairs(data.spells) do
        spells[i] = { fill = function(row)
            NM.FillSpellRow(row, spell, scale, view, look, data.spellTotal, src.classFilename)
        end }
    end
    col.abilities:Set(st.target and ("Abilities on " .. st.target) or "Abilities", spells, data.note)

    local targets = {}
    for i, target in ipairs(data.targets) do
        targets[i] = {
            on = target.name == st.target,
            fill = function(row) NM.FillUnitRow(row, target, topTarget, data.total, view, look) end,
            click = function()
                st.target = target.name ~= st.target and target.name or nil
                NM.RefreshCompare(true)
            end,
        }
    end
    col.targets:Set(("Targets (%d)"):format(#targets), targets)
end

local function ShowMessage(text)
    win.message:SetText(text or "")
    local on = text == nil
    win.players:SetShown(on)
    win.rival:SetShown(on)
    win.back:SetShown(on and st.target ~= nil)
    for _, col in ipairs(win.cols) do col:SetShown(on) end
end

local function Render()
    if type(st.seg) == "number" and not NM.Data.SegmentExists(st.seg) then st.seg = "current" end
    win.fight.text:SetText("Fight: " .. NM.Data.SegmentLabel(st.seg))

    local session = NM.Data.Read(st.seg, DAMAGE)
    if not session or #(session.combatSources or {}) == 0 then
        return ShowMessage("Nothing recorded for this fight.")
    end
    if not NM.Data.IsPlain(session) then
        st.due = true       -- the numbers open up a moment after the fight does
        return ShowMessage("Waiting for the game to release this fight's numbers.")
    end

    local a = PlayerNamed(session, st.a)
    if not a then
        for _, src in ipairs(session.combatSources) do
            if src.isLocalPlayer then a = src break end
        end
        a = a or session.combatSources[1]
        st.a = a.name
    end
    local b = PlayerNamed(session, st.b)
    if b and (b == a or b.classFilename ~= a.classFilename) then b = nil end
    st.b = b and b.name or nil
    if st.target and not (NM.Data.TargetOf(st.seg, a.name, st.target) or (b and NM.Data.TargetOf(st.seg, b.name, st.target))) then
        st.target = nil
    end

    local guids = {}
    for _, src in ipairs(session.combatSources) do
        if src.classFilename == a.classFilename and src.sourceGUID then guids[#guids + 1] = src.sourceGUID end
    end
    NM.WantSpecs(guids)

    ShowMessage(nil)
    Arrange(b ~= nil)
    win.rival.text:SetText("Compare with: " .. (b and NM.DisplayName(look, b.name) or "Nobody"))
    local view = NM.ViewInfo(DAMAGE)
    win.players:Set(st.target and ("Damage to " .. st.target) or "Everyone's damage", PlayerItems(session, view))

    local left, right = Gather(a), b and Gather(b)
    local topSpell = math.max(left.topSpell, right and right.topSpell or 0)
    local topTarget = math.max(left.topTarget, right and right.topTarget or 0)
    FillColumn(win.cols[1], left, topSpell, topTarget, view)
    win.cols[2]:SetShown(right and true or false)
    if right then FillColumn(win.cols[2], right, topSpell, topTarget, view) end
end

--------------------------------------------------------------------------------
-- Opening and closing
--------------------------------------------------------------------------------
-- `who` is the row it was opened from, if any: that player is shown first.
function NM.OpenCompare(seg, who)
    if InCombatLockdown() then
        NM.Print("the compare window opens once the fight is over.")
        return
    end
    if not win then Build() end
    st.seg, st.target, st.b = seg, nil, nil
    st.a = who and NM.Plain(who.name) or nil
    NM.ForgetSpecs()
    ApplyLook()
    win:Show()
    NM.RefreshCompare(true)
end

function NM.CloseCompare()
    if win then win:Hide() end
end

-- New data can arrive many times a second while others are fighting: without `now` it
-- is only marked, and drawn at most every REDRAW seconds.
function NM.RefreshCompare(now)
    if not (win and win:IsShown()) then return end
    if not now then st.due = true return end
    st.due, st.since = false, 0
    Render()
end

function NM.StyleCompare()
    if not (win and win:IsShown()) then return end
    ApplyLook()
    NM.RefreshCompare(true)
end
